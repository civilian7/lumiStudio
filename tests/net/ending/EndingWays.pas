unit EndingWays;

{ The ways a program that uses the layer can end. }

interface

procedure RunWay;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ELSE}
  Linux,
  UnixType,
  {$ENDIF}
  LateOwner,
  TaskWays,
  TestCertificates,
  Net.Types,
  Net.Deadlines,
  Net.Pool,
  Net.Http.Client,
  Net.Http.Client.Tls,
  Net.Http.Exchange,
  Net.Http.Server,
  Net.Tls.Link,
  Net.WebSocket.Wire,
  Net.WebSocket.Links,
  Net.WebSocket.Client,
  Net.WebSocket.Server;
{$ENDREGION}

type
  TServers = class
  strict private
    FAcceptor: TTlsAcceptor;
    procedure Prepare(AServer: THttpServer);
  public
    Plain: THttpServer;
    Secure: THttpServer;
    constructor Create(ATls: Boolean);
    destructor Destroy; override;
  end;

var
  { left behind on purpose by some of the ways }
  KeptClient: THttpClient;
  KeptServers: TServers;
  KeptSocket: TWebSocketClient;
  HaltedBefore: Integer;
  MainRests: Boolean;

{ the script compares it with the time at which the process was gone }
procedure TellTime;
{$IFDEF MSWINDOWS}
var
  Moment: TFileTime;
begin
  GetSystemTimeAsFileTime(Moment);
  WriteLn((Int64(Moment.dwHighDateTime) shl 32) or Moment.dwLowDateTime);
end;
{$ELSE}
var
  Moment: TTimeSpec;
begin
  { hundreds of nanoseconds, from the start of 1970 }
  clock_gettime(CLOCK_REALTIME, @Moment);
  WriteLn(Int64(Moment.tv_sec) * 10000000 + Int64(Moment.tv_nsec) div 100);
end;

function dlopen(AName: PAnsiChar; AFlags: Integer): Pointer; cdecl; external 'c';
function dlclose(AModule: Pointer): Integer; cdecl; external 'c';
{$ENDIF}

procedure Fail;
begin
  ExitCode := 3;
end;

function Address(APort: Integer; const APath: string; const AScheme: string = 'http'): string;
begin
  Result := Format('%s://127.0.0.1:%d%s', [AScheme, APort, APath]);
end;

{ TServers }

constructor TServers.Create(ATls: Boolean);
begin
  inherited Create;
  Plain := THttpServer.Create;
  Prepare(Plain);
  if not ATls then
    Exit;
  FAcceptor := NewTestAcceptor;
  Secure := THttpServer.Create;
  Secure.OnLowerProtocol := FAcceptor.NewProtocol;
  Prepare(Secure);
end;

destructor TServers.Destroy;
begin
  Plain.Free;
  Secure.Free;
  FAcceptor.Free;
  inherited;
end;

procedure TServers.Prepare(AServer: THttpServer);
begin
  AServer.Router.Get('/hello',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('hello');
    end);
  AServer.Router.Get('/slow',
    procedure(AContext: THttpContext)
    begin
      Sleep(300);
      AContext.Reply.Text('slow');
    end);
  var Setup := TWebSocketSetup.Default;
  Setup.Handlers.OnMessage :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      ALink.Send(AMessage);
    end;
  AServer.Router.Get('/ws', WebSocketRoute(Setup));
  if not AServer.Start('127.0.0.1', 0).Ok then
    Fail;
end;

procedure Serve(const APortsFile: string; ASeconds: Integer);
begin
  var Servers := autofree TServers.Create(True);
  var Ports := autofree TStringList.Create;
  Ports.Add(IntToStr(Servers.Plain.Port));
  Ports.Add(IntToStr(Servers.Secure.Port));
  Ports.SaveToFile(APortsFile);
  { until the script takes the file away }
  var EndAt := TDeadlineWheel.Now + Int64(ASeconds) * 1000;
  while (TDeadlineWheel.Now < EndAt) and FileExists(APortsFile) do
    Sleep(200);
end;

procedure Fetch(AClient: THttpClient; const AUrl: string; ACount: Integer);
begin
  for var I := 1 to ACount do
    if AClient.Get(AUrl).Text <> 'hello' then
      Fail;
end;

{ several requests at once, so that there are several connections to close }
procedure FetchTogether(AClient: THttpClient; const AUrl: string; ACount: Integer);
begin
  var Left := ACount;
  for var I := 1 to ACount do
    AClient.Start(TClientRequest.Make('GET', AUrl),
      procedure(const AReply: TClientReply)
      begin
        if not AReply.Ok then
          Fail;
        TInterlocked.Decrement(Left);
      end);
  while TInterlocked.CompareExchange(Left, 0, 0) > 0 do
    Sleep(0);
end;

procedure RunSocket(APort: Integer; AKeep: Boolean);
begin
  var Answered := False;
  var Client := TWebSocketClient.Create(Address(APort, '/ws', 'ws'));
  Client.Handlers.OnOpened := procedure(const ALink: TWebSocketLink) begin ALink.Send('word'); end;
  Client.Handlers.OnMessage :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      Answered := True;
    end;
  if not Client.Open.Ok then
    Fail;
  var GiveUpAt := TDeadlineWheel.Now + 5000;
  while not Answered and (TDeadlineWheel.Now < GiveUpAt) do
    Sleep(0);
  if not Answered then
    Fail;
  if AKeep then
    KeptSocket := Client
  else
    Client.Free;
end;

{ the last thing before the end is that a client goes away inside its own callback }
procedure FreeInside(const AUrl: string);
begin
  var Client := THttpClient.Create;
  Fetch(Client, AUrl, 2);
  var Told := False;
  Client.Start(TClientRequest.Make('GET', AUrl),
    procedure(const AReply: TClientReply)
    begin
      Client.FreeLater;
      Told := True;
    end);
  while not Told do
    Sleep(0);
end;

{ the same with a WebSocket: nobody counts those that are still to go }
procedure FreeSocketInside(const AUrl: string);
begin
  var Told := False;
  var Client := TWebSocketClient.Create(AUrl);
  Client.Handlers.OnOpened := procedure(const ALink: TWebSocketLink) begin ALink.Send('word'); end;
  Client.Handlers.OnMessage :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      Client.FreeLater;
      Told := True;
    end;
  if not Client.Open.Ok then
    Fail;
  var GiveUpAt := TDeadlineWheel.Now + 5000;
  while not Told and (TDeadlineWheel.Now < GiveUpAt) do
    Sleep(0);
  if not Told then
    Fail;
end;

{ callbacks that go on when the program ends }
procedure LeaveWorking(const AUrl, AHow: string);
begin
  KeptClient := THttpClient.Create;
  var Begun := False;
  KeptClient.Start(TClientRequest.Make('GET', AUrl),
    procedure(const AReply: TClientReply)
    begin
      Begun := True;
      if AHow = 'stuck' then
        Sleep(60000);
      { most of the time with the loader's lock }
      while AHow = 'loading' do
        {$IFDEF MSWINDOWS}
        FreeLibrary(LoadLibrary('winhttp.dll'));
        {$ELSE}
        dlclose(dlopen('libz.so.1', 2));
        {$ENDIF}
      var Words := autofree TStringList.Create;
      while True do
      begin
        Words.Add(IntToStr(Words.Count) + ' words');
        if Words.Count > 1000 then
          Words.Clear;
      end;
    end);
  while not Begun do
    Sleep(0);
end;

{ Halt in a handler: the finalization runs on a thread of the pool }
procedure HaltInside(const AUrl: string);
begin
  KeptClient := THttpClient.Create;
  for var I := 1 to 4 do
    KeptClient.Start(TClientRequest.Make('GET', AUrl),
      procedure(const AReply: TClientReply)
      begin
        { the others as well: only the first ends the program }
        if TInterlocked.Exchange(HaltedBefore, 1) = 1 then
          Exit;
        { a thread of the program that runs on while it is ended is the program's own fault: the main one is here }
        while not MainRests do
          Sleep(0);
        Sleep(1);
        TellTime;
        Halt(7);
      end);
  MainRests := True;
  Sleep(INFINITE);
end;

{ freed after the layer has been stopped: it must neither wait nor touch what is gone }
procedure LeaveForLate(APort: Integer);
begin
  KeptServers := TServers.Create(False);
  KeptClient := THttpClient.Create;
  Fetch(KeptClient, Address(APort, '/hello'), 1);
  for var I := 1 to 4 do
    KeptClient.Start(TClientRequest.Make('GET', Address(KeptServers.Plain.Port, '/hello')));
  RunSocket(KeptServers.Plain.Port, True);
  LateWork :=
    procedure
    begin
      if KeptClient.Get(Address(APort, '/hello')).Failure.Kind <> nfCancelled then
        Fail;
      KeptClient.Start(TClientRequest.Make('GET', Address(APort, '/hello')));
      KeptServers.Plain.Stop(500);
      KeptSocket.Free;
      KeptClient.Free;
      KeptServers.Free;
      var Fresh := THttpClient.Create;
      if Fresh.Get(Address(APort, '/hello')).Failure.Kind <> nfCancelled then
        Fail;
      Fresh.Free;
    end;
end;

procedure RunWay;
begin
  var Way := ParamStr(1);
  if Way = 'serve' then
  begin
    Serve(ParamStr(2), StrToInt(ParamStr(3)));
    Exit;
  end;

  var Port := StrToInt(ParamStr(2));
  var SecurePort := StrToInt(ParamStr(3));
  THttpClient.DefaultTlsFactory := OpenSslTls;
  BeforeHalt := TellTime;
  var Hello := Address(Port, '/hello');

  if Way = 'none' then
    { the units are there and nothing is done with them }
  else if Way = 'pool' then
    { its threads are only just starting }
    TNetPool.Shared
  else if Way = 'names' then
  begin
    { lookups that are asked, answered and thrown away while the program ends }
    KeptClient := THttpClient.Create;
    for var I := 1 to 6 do
      KeptClient.Start(TClientRequest.Make('GET', Format('http://localhost:%d/hello', [Port])));
    KeptClient.FreeLater;
  end
  else if (Way = 'http') or (Way = 'halt') then
  begin
    var Client := THttpClient.Create;
    Fetch(Client, Hello, 5);
    Client.Free;
    if Way = 'halt' then
    begin
      TellTime;
      Halt(7);
    end;
  end
  else if Way = 'many' then
  begin
    var Client := THttpClient.Create;
    FetchTogether(Client, Hello, 8);
    Client.Free;
  end
  else if Way = 'idle' then
  begin
    KeptClient := THttpClient.Create;
    Fetch(KeptClient, Hello, 2);
    { everything has come to rest }
    Sleep(200);
  end
  else if Way = 'tls' then
  begin
    var Client := THttpClient.Create;
    var Trust := Client.Tls;
    Trust.AcceptAnyPeerReason := 'the end of the program is tested, not the certificate';
    Client.Tls := Trust;
    Fetch(Client, Address(SecurePort, '/hello', 'https'), 3);
    Client.Free;
  end
  else if Way = 'ws' then
    RunSocket(Port, False)
  else if Way = 'server' then
  begin
    var Servers := TServers.Create(False);
    var Client := THttpClient.Create;
    FetchTogether(Client, Address(Servers.Plain.Port, '/hello'), 4);
    Client.Free;
    Servers.Free;
  end
  else if Way = 'inside' then
    FreeInside(Hello)
  else if Way = 'wsinside' then
    FreeSocketInside(Address(Port, '/ws', 'ws'))
  else if (Way = 'underway') or (Way = 'underwayhalt') then
  begin
    KeptClient := THttpClient.Create;
    for var I := 1 to 4 do
      KeptClient.Start(TClientRequest.Make('GET', Address(Port, '/slow')));
    Fetch(KeptClient, Hello, 1);
    if Way = 'underwayhalt' then
    begin
      TellTime;
      Halt(7);
    end;
  end
  else if Way = 'kept' then
  begin
    { nothing is freed: server, client and socket are at work when the program ends }
    KeptServers := TServers.Create(False);
    KeptClient := THttpClient.Create;
    for var I := 1 to 4 do
      KeptClient.Start(TClientRequest.Make('GET', Address(KeptServers.Plain.Port, '/hello')));
    RunSocket(KeptServers.Plain.Port, True);
    for var I := 1 to 4 do
      KeptClient.Start(TClientRequest.Make('GET', Address(KeptServers.Plain.Port, '/hello')));
  end
  else if Way = 'late' then
    LeaveForLate(Port)
  else if Way = 'insidehalt' then
    HaltInside(Hello)
  else if Way = 'stuck' then
    LeaveWorking(Hello, Way)
  else if (Way = 'computing') or (Way = 'loading') then
    LeaveWorking(Hello, Way)
  else if not StartTaskWay(Way, Port, StrToIntDef(ParamStr(4), 0)) then
    ExitCode := 2;
  TellTime;
end;

end.
