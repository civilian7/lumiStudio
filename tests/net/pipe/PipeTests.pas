unit PipeTests;

{ TIpcPipeServer: its name stays while it runs, whatever the clients do. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TPipeTests = class(TTestCase)
  published
    procedure Name_StaysWhileClientsLeaveAtOnce;
    procedure Stop_EndsAWaitingServer;
    procedure Client_LetsTheServerSeeButNotActAsIt;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Winapi.Windows,
  Win32.System.Pipes,
  Win32.Security,
  System.Ipc.Pipe;
{$ENDREGION}

const
  CLIENTS = 6;
  RUN_MS = 3000;

{ The server of a pipe can take the client's identity (ImpersonateNamedPipeClient). A client opened without saying
  otherwise lets it act as the client - whoever made the name first, for a client with more rights than it. Ours
  lets it be identified only: the token the server gets is of the identification level. }
procedure TPipeTests.Client_LetsTheServerSeeButNotActAsIt;
begin
  var Name := 'lumi.test.sqos.' + GetCurrentProcessId.ToString;
  var Pipe := CreateNamedPipeW(PWideChar('\\.\pipe\' + Name), PIPE_ACCESS_DUPLEX,
    PIPE_TYPE_MESSAGE or PIPE_READMODE_MESSAGE or PIPE_WAIT, 1, 4096, 4096, 0, nil);
  AssertTrue('a pipe of the test''s own', Pipe <> INVALID_HANDLE_VALUE);
  var Client := TIpcPipeClient.Create(Name);
  try
    AssertTrue('the client connects: ' + Client.LastError, Client.Connect(2000));
    AssertTrue('and sends', Client.Send('hello'));

    { the identity is taken after something was read }
    var Buffer: array[0..255] of Byte;
    var Got: Cardinal := 0;
    AssertTrue('the server reads', ReadFile(Pipe, Buffer, SizeOf(Buffer), Got, nil));
    AssertTrue('and takes the identity it is given', ImpersonateNamedPipeClient(Pipe));
    var Level: Cardinal := High(Cardinal);
    try
      var Token: THandle;
      if OpenThreadToken(GetCurrentThread, TOKEN_QUERY, True, Token) then
      begin
        var Size: Cardinal := 0;
        GetTokenInformation(Token, TokenImpersonationLevel, @Level, SizeOf(Level), Size);
        CloseHandle(Token);
      end;
    finally
      RevertToSelf;
    end;
    { SecurityIdentification = 1 (SecurityImpersonation = 2 is what a client gives by default) }
    AssertEquals('the identification level', 1, Integer(Level));
  finally
    Client.Free;
    CloseHandle(Pipe);
  end;
end;

procedure TPipeTests.Name_StaysWhileClientsLeaveAtOnce;
var
  Opened: Integer;
  Gone: Integer;
  Errors: Integer;
begin
  Opened := 0;
  Gone := 0;
  Errors := 0;
  var Server := TIpcPipeServer.Create('lumi.test.pipe.' + GetCurrentProcessId.ToString);
  try
    Server.OnError := procedure(const AContext: string; const AErrorCode: Cardinal; const AText: string)
      begin
        if AContext <> 'ReadFile' then
          TInterlocked.Increment(Errors);
      end;
    Server.OnMessage := procedure(const AConnId: UInt64; const AData: TBytes)
      begin
        Server.Send(AConnId, 'back: ' + IpcBytesToText(AData));
      end;
    Server.Start;

    var Ends := GetTickCount64 + RUN_MS;
    var Visitors: TArray<TThread> := nil;
    for var I := 1 to CLIENTS do
    begin
      var Visitor := TThread.CreateAnonymousThread(procedure
        begin
          while GetTickCount64 < Ends do
          begin
            var Pipe := CreateFile(PChar(Server.FullName), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
            if Pipe <> INVALID_HANDLE_VALUE then
            begin
              TInterlocked.Increment(Opened);
              CloseHandle(Pipe);
            end
            else
            if GetLastError = ERROR_FILE_NOT_FOUND then
              TInterlocked.Increment(Gone);
          end;
        end);
      Visitor.FreeOnTerminate := False;
      Visitors := Visitors + [Visitor];
      Visitor.Start;
    end;

    for var Visitor in Visitors do
    begin
      Visitor.WaitFor;
      Visitor.Free;
    end;

    AssertEquals('the name was gone', 0, Gone);
    AssertTrue('visits: ' + Opened.ToString, Opened > 200);
    AssertEquals('errors: ' + Server.LastError, 0, Errors);

    { and it still serves }
    var Answer := '';
    var Answered := TEvent.Create;
    var Client := TIpcPipeClient.Create(Server.PipeName);
    try
      Client.OnMessage := procedure(const AData: TBytes)
        begin
          Answer := IpcBytesToText(AData);
          Answered.SetEvent;
        end;
      AssertTrue('connects', Client.Connect(5000));
      AssertTrue('sends', Client.Send('hello'));
      AssertTrue('is answered', Answered.WaitFor(5000) = wrSignaled);
      AssertEquals('back: hello', Answer);
    finally
      Client.Free;
      Answered.Free;
    end;
  finally
    Server.Free;
  end;
end;

procedure TPipeTests.Stop_EndsAWaitingServer;
begin
  var Server := TIpcPipeServer.Create('lumi.test.stop.' + GetCurrentProcessId.ToString);
  try
    { twice: the last one's instances are all closed, or the name could not be the first again }
    for var I := 1 to 2 do
    begin
      Server.Start;
      var Pipe := CreateFile(PChar(Server.FullName), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
      AssertTrue('opens', Pipe <> INVALID_HANDLE_VALUE);
      CloseHandle(Pipe);
      Server.Stop;
      AssertFalse('the name is gone', WaitNamedPipe(PChar(Server.FullName), 1));
      AssertEquals('gone', ERROR_FILE_NOT_FOUND, Integer(GetLastError));
    end;
  finally
    Server.Free;
  end;
end;

initialization
  RegisterTest(TPipeTests);
end.
