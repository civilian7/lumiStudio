unit TaskWays;

{ Threads of the program that are inside the layer when the main thread ends. Somebody waits for each of them: the pool
  of the tasks when System.Threading is finalized, or a finalization of the program that runs after those of the layer
  (LateOwner). A call that does not come back is a program that does not end. }

interface

var
  /// <summary>다른 스레드가 끝내기 바로 앞에 부른다.</summary>
  BeforeHalt: procedure;

/// <summary>모르는 방법이면 거짓. 주 스레드는 돌아온 뒤 ADelayMs 를 더 기다렸다 끝난다.</summary>
function StartTaskWay(const AWay: string; APort, ADelayMs: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Threading,
  LateOwner,
  TestSocket,
  Net.Types,
  Net.Pool,
  Net.Http.Client,
  Net.Http.Server,
  Net.WebSocket.Wire,
  Net.WebSocket.Links,
  Net.WebSocket.Client;
{$ENDREGION}

type
  THaltThread = class(TThread)
  protected
    procedure Execute; override;
  end;

  TOwnThread = class(TThread)
  strict private
    FUrl: string;
  protected
    procedure Execute; override;
  public
    constructor Create(const AUrl: string);
  end;

var
  { nothing of this is freed }
  Client: THttpClient;
  { connections are made and nothing is ever answered }
  Silent: TTestSocket;
  Own: TOwnThread;
  { calls that were begun, and ends that were told }
  Begun: Integer;
  Told: Integer;
  { work that nobody does: the main thread, which should, has ended }
  Undone: TList<TProc>;

constructor TOwnThread.Create(const AUrl: string);
begin
  FUrl := AUrl;
  inherited Create(False);
end;

procedure TOwnThread.Execute;
begin
  Client.Get(FUrl);
end;

procedure THaltThread.Execute;
begin
  Sleep(30);
  BeforeHalt();
  Halt(7);
end;

{ how layers above wait: for an event of their own, without a limit, that only the end of the call sets }
function StartAndWait(const AUrl: string): TNetFailure;
begin
  var Over := TEvent.Create(nil, True, False, '');
  var Kind := nfNone;
  TInterlocked.Increment(Begun);
  Client.Start(TClientRequest.Make('GET', AUrl),
    procedure(const AReply: TClientReply)
    begin
      Kind := AReply.Failure.Kind;
      TInterlocked.Increment(Told);
      Over.SetEvent;
    end);
  Over.WaitFor(INFINITE);
  Result := Kind;
end;

procedure StartUntilCancelled(const AUrl: string);
begin
  while StartAndWait(AUrl) <> nfCancelled do;
end;

procedure KeepStarting(const AUrl: string);
begin
  Client.Start(TClientRequest.Make('GET', AUrl),
    procedure(const AReply: TClientReply)
    begin
      KeepStarting(AUrl);
    end);
end;

{ after the layer has stopped }
procedure CheckLate(const AUrl: string);
begin
  Client.Free;
  Client := THttpClient.Create;
  if StartAndWait(AUrl) <> nfCancelled then
    ExitCode := 3;
  if Begun <> Told then
    ExitCode := 4;
  { this one never stops by itself }
  KeepStarting(AUrl);
  Client.Free;
end;

procedure WaitForClose(const AUrl: string);
begin
  var Over := TEvent.Create(nil, True, False, '');
  var Ends := 0;
  var Socket := TWebSocketClient.Create(AUrl);
  Socket.Handlers.OnOpened := procedure(const ALink: TWebSocketLink) begin ALink.Send('word'); end;
  Socket.Handlers.OnClosed :=
    procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd)
    begin
      if (AEnd.Error.Kind <> nfCancelled) or (TInterlocked.Increment(Ends) <> 1) then
        ExitCode := 5;
      Over.SetEvent;
    end;
  if Socket.Open.Ok then
    Over.WaitFor(INFINITE);
end;

procedure RunTask(const AProc: TProc);
begin
  TTask.Run(AProc);
end;

procedure SendUntilCancelled(const AUrl: string);
begin
  while Client.Get(AUrl).Failure.Kind <> nfCancelled do;
end;

{ in Send, in Free and in the wait for the threads of a pool by turns }
procedure FreeUntilCancelled(const ASilentUrl, AUrl: string);
begin
  var Over := False;
  while not Over do
  begin
    var Pool := TNetPool.Create(2);
    var Passing := THttpClient.Create(Pool);
    Passing.Start(TClientRequest.Make('GET', ASilentUrl));
    Over := Passing.Get(AUrl).Failure.Kind = nfCancelled;
    Passing.Free;
    Pool.Free;
    { each round takes local ports }
    Sleep(3);
  end;
end;

procedure ServeUntilCancelled;
begin
  while True do
  begin
    var Server := THttpServer.Create;
    if not Server.Start('127.0.0.1', 0).Ok then
      Break;
    var Kind := Client.Get(Format('http://127.0.0.1:%d/', [Server.Port])).Failure.Kind;
    Server.Stop(2000);
    Server.Free;
    Sleep(3);
    if Kind = nfCancelled then
      Break;
  end;
end;

procedure TalkUntilCancelled(const AUrl: string);
begin
  while True do
  begin
    var Answered := TEvent.Create(nil, True, False, '');
    var Socket := TWebSocketClient.Create(AUrl);
    Socket.Handlers.OnOpened := procedure(const ALink: TWebSocketLink) begin ALink.Send('word'); end;
    Socket.Handlers.OnMessage :=
      procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
      begin
        Answered.SetEvent;
      end;
    var Opened := Socket.Open.Ok;
    { a wait of the program's own has to have an end of its own }
    var Came := Opened and (Answered.WaitFor(500) = wrSignaled);
    Socket.Free;
    Sleep(3);
    if not Came then
      Break;
  end;
end;

function StartTaskWay(const AWay: string; APort, ADelayMs: Integer): Boolean;
begin
  Result := True;
  var Hello := Format('http://127.0.0.1:%d/hello', [APort]);
  var Slow := Format('http://127.0.0.1:%d/slow', [APort]);
  var Words := Format('ws://127.0.0.1:%d/ws', [APort]);
  Silent := TTestSocket.Listen(0);
  var Never := Format('http://127.0.0.1:%d/', [Silent.LocalPort]);
  Client := THttpClient.Create;

  if AWay = 'task' then
    RunTask(procedure begin for var I := 1 to 20 do Client.Get(Hello); end)
  else if AWay = 'tasknever' then
    RunTask(procedure begin Client.Get(Never); end)
  else if AWay = 'tasks' then
  begin
    for var I := 1 to 3 do
    begin
      RunTask(procedure begin Client.Get(Never); end);
      RunTask(procedure begin Client.Get(Slow); end);
      RunTask(procedure begin SendUntilCancelled(Hello); end);
    end;
  end
  else if AWay = 'taskuntil' then
    RunTask(procedure begin SendUntilCancelled(Hello); end)
  else if AWay = 'taskws' then
    RunTask(procedure begin TalkUntilCancelled(Words); end)
  else if AWay = 'startnever' then
  begin
    for var I := 1 to 4 do
      RunTask(procedure begin StartAndWait(Never); end);
    LateWork := procedure begin CheckLate(Hello); end;
  end
  else if AWay = 'startuntil' then
  begin
    for var I := 1 to 4 do
      RunTask(procedure begin StartUntilCancelled(Hello); end);
    LateWork := procedure begin CheckLate(Hello); end;
  end
  else if AWay = 'startagain' then
    KeepStarting(Hello)
  else if AWay = 'delivered' then
  begin
    Undone := TList<TProc>.Create;
    Client.Deliver :=
      procedure(const AWork: TProc)
      begin
        TMonitor.Enter(Undone);
        Undone.Add(AWork);
        TMonitor.Exit(Undone);
      end;
    RunTask(procedure begin StartAndWait(Hello); end);
    RunTask(procedure begin StartAndWait(Never); end);
    { nothing happens twice }
    LateWork :=
      procedure
      begin
        for var Work in Undone do
          Work();
        CheckLate(Hello);
      end;
  end
  else if AWay = 'wsclosed' then
    for var I := 1 to 4 do
      RunTask(procedure begin WaitForClose(Words); end)
  else if AWay = 'taskfree' then
    RunTask(procedure begin FreeUntilCancelled(Never, Hello); end)
  else if AWay = 'taskserver' then
    RunTask(procedure begin ServeUntilCancelled; end)
  else if (AWay = 'joined') or (AWay = 'joinednever') then
  begin
    Own := TOwnThread.Create(if AWay = 'joined' then Slow else Never);
    LateWork := procedure begin Own.WaitFor; end;
  end
  else if AWay = 'mainwaitshalt' then
  begin
    { the main thread is the one that waits, and another ends the program }
    THaltThread.Create(False);
    Client.Get(Never);
    { it must not come back and end the program a second time }
    ExitCode := 9;
  end
  else
    Exit(False);
  Sleep(ADelayMs);
end;

end.
