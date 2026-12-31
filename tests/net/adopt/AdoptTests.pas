unit AdoptTests;

{ THttpServer.Adopt and CloseIdle against raw sockets: a listener of the test's own accepts, as a process that was handed
  the listening socket does. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  Net.Tls.Link,
  Net.Http.Server,
  ConfRawSocket,
  TestSocket,
  TestChk;
{$ENDREGION}

type
  TAdoptTests = class(TTestCase)
  strict private
    FServer: THttpServer;
    FTls: TTlsAcceptor;
    FListener: TTestSocket;
    { a server whose limits may still be changed: they are read when the first socket comes }
    procedure NewServer(ASecure: Boolean = False);
    function DialAdopted: TRawConnection;
    { one response on a connection that stays; '' none }
    function Ask(AClient: TRawConnection; const ARequest: string): string;
    procedure WaitConnections(ACount: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Adopt_ServesWithoutListening;
    procedure Adopt_OverTheLimitIsClosed;
    procedure Adopt_WithTls;
    procedure Stop_ClosesAdopted;
    procedure Stop_WhileAdopting;
    procedure CloseIdle_ClosesOnlyWaiting;
    procedure CloseIdle_LeavesANewConnectionAMoment;
    procedure Timeouts_DoNotWaitForThePeer;
    procedure Compression_StopsAtTheBodyLimit;
    procedure AccessLog_KeepsItsLinesWhenRotationFails;
    procedure Listener_StaysOnThisPcWhileTesting;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  Net.Http.Exchange,
  Net.Http.Client,
  Net.Http.Client.Tls,
  Net.HttpAccessLog,
  TestCertificates;
{$ENDREGION}

const
  HelloRequest = 'GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10;

var
  SlowEntered: TEvent;
  SlowLeave: TEvent;

function TrustTestAuthority: TClientTlsSettings;
begin
  Result := Default(TClientTlsSettings);
  Result.ExtraAuthorities := TestAuthority;
end;

procedure TAdoptTests.NewServer(ASecure: Boolean);
begin
  FreeAndNil(FServer);
  FreeAndNil(FTls);
  FServer := THttpServer.Create;
  if ASecure then
  begin
    FTls := NewTestAcceptor;
    FServer.OnLowerProtocol := FTls.NewProtocol;
  end;

  FServer.Router.Get('/hello',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('hello ' + AContext.Request.Peer.HostText);
    end);

  FServer.Router.Get('/big',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text(StringOfChar('a', 4000));
    end);

  FServer.Router.Get('/slow',
    procedure(AContext: THttpContext)
    begin
      SlowEntered.SetEvent;
      SlowLeave.WaitFor(10000);
      AContext.Reply.Text('slow done');
    end);
end;

procedure TAdoptTests.SetUp;
begin
  SlowEntered := TEvent.Create(nil, True, False, '');
  SlowLeave := TEvent.Create(nil, True, False, '');
  NewServer;
  FListener := TTestSocket.Listen(0);
end;

procedure TAdoptTests.TearDown;
begin
  SlowLeave.SetEvent;
  FreeAndNil(FListener);
  FreeAndNil(FServer);
  FreeAndNil(FTls);
  FreeAndNil(SlowEntered);
  FreeAndNil(SlowLeave);
end;

function TAdoptTests.DialAdopted: TRawConnection;
begin
  Result := TRawConnection.Dial(FListener.LocalPort);
  FServer.Adopt(FListener.AcceptSocket);
end;

function TAdoptTests.Ask(AClient: TRawConnection; const ARequest: string): string;
begin
  AClient.SendText(ARequest);
  var Response := ReadRawResponse(AClient);
  Result := Response.StatusLine + #13#10 + Response.HeaderText + #13#10 + Response.BodyText;
end;

procedure TAdoptTests.WaitConnections(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FServer.ConnectionCount = ACount then
      Exit;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FServer.ConnectionCount, 'connections of the server');
end;

procedure TAdoptTests.Listener_StaysOnThisPcWhileTesting;

  function Heard(const AHost: string): string;
  begin
    var Server := THttpServer.Create;
    try
      Chk.IsTrue(Server.Start(AHost, 0).Ok, 'started on ' + AHost);
      Result := '';
      for var Address in Server.Addresses do
        Result := Result + Address.HostText + ' ';
    finally
      Server.Free;
    end;
  end;

begin
  { RunTests has set it. Without it the addresses are not tried here: that would ask the firewall }
  Chk.AreEqual('1', System.SysUtils.GetEnvironmentVariable('LUMI_LOCAL_ONLY'), 'set for every test');
  Chk.AreEqual('127.0.0.1 ', Heard('0.0.0.0'), 'all addresses of IPv4');
  Chk.AreEqual('::1 ', Heard('::'), 'all addresses of IPv6');
  Chk.AreEqual('127.0.0.1 ::1 ', Heard(''), 'all addresses');
  Chk.AreEqual('127.0.0.1 ', Heard('127.0.0.1'), 'an address of its own stays');
end;

procedure TAdoptTests.Adopt_ServesWithoutListening;
begin
  var Client := DialAdopted;
  for var I := 1 to 2 do
  begin
    var Answer := Ask(Client, HelloRequest);
    Chk.Contains(Answer, '200', 'status');
    Chk.Contains(Answer, 'hello 127.0.0.1', 'the peer address is known');
  end;
  Chk.IsFalse(FServer.Listening, 'no listener');

  { the request was there before the socket was handed over }
  var Early := TRawConnection.Dial(FListener.LocalPort);
  Early.SendText(HelloRequest);
  Sleep(50);
  FServer.Adopt(FListener.AcceptSocket);
  Chk.Contains(ReadRawResponse(Early).BodyText, 'hello', 'a request already received');

  Early.Free;
  Client.Free;
  WaitConnections(0);
end;

{ A log file over its size is renamed and a new one begun. When the rename fails (another program has the file open)
  the file was created anew all the same - emptied: every line since midnight was gone. It is written on. }
procedure TAdoptTests.AccessLog_KeepsItsLinesWhenRotationFails;
begin
  var Folder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'accesslog');
  if TDirectory.Exists(Folder) then
    TDirectory.Delete(Folder, True);
  TDirectory.CreateDirectory(Folder);
  var Log := THttpAccessLog.Create(Folder);
  try
    FServer.Router.Use(Log.Middleware);
    var Client := DialAdopted;
    var Lines := 0;
    var AskOnce :=
      procedure
      begin
        Chk.Contains(Ask(Client, HelloRequest), '200', 'status');
        Inc(Lines);
        { the line is written after the response went out }
        Sleep(100);
        Log.Flush;
      end;
    AskOnce();
    var Files := TDirectory.GetFiles(Folder, '*-access.log');
    Chk.AreEqual(1, Length(Files), 'the day''s file');

    { a reader that does not let the file be renamed; from now on every flush is over the size }
{$IFDEF LINUX}
    { an open file can be renamed there: a folder is in the way instead }
    TDirectory.CreateDirectory(TPath.Combine(Files[0] + '.1', 'full'));
{$ENDIF}
    var Reader := TFileStream.Create(Files[0], fmOpenRead or fmShareDenyNone);
    try
      Log.MaxFileSize := 1;
      AskOnce();
      AskOnce();
      AskOnce();
    finally
      Reader.Free;
    end;
    Chk.IsFalse(TFile.Exists(Files[0] + '.1'), 'not renamed while it was open');
    { the log has it open for writing still }
    var Written := '';
    var Whole := TFileStream.Create(Files[0], fmOpenRead or fmShareDenyNone);
    try
      var Bytes: TBytes;
      SetLength(Bytes, Whole.Size);
      Whole.ReadBuffer(Bytes[0], Length(Bytes));
      Written := TEncoding.UTF8.GetString(Bytes);
    finally
      Whole.Free;
    end;
    Chk.AreEqual(Lines, Length(Written.Split(['GET /hello'])) - 1, 'every line is there still');

    Client.Free;
    WaitConnections(0);
  finally
    FreeAndNil(FServer);
    Log.Free;
    TDirectory.Delete(Folder, True);
  end;
end;

{ a body in memory over CompressMaxBytes goes as it is }
procedure TAdoptTests.Compression_StopsAtTheBodyLimit;
const
  BigRequest = 'GET /big HTTP/1.1'#13#10'Host: test'#13#10'Accept-Encoding: gzip'#13#10#13#10;
begin
  FServer.Options.Compress := True;
  var Client := DialAdopted;
  Chk.Contains(LowerCase(Ask(Client, BigRequest)), 'content-encoding: gzip', 'compressed under the limit');
  Client.Free;

  NewServer;
  FServer.Options.Compress := True;
  FServer.Options.CompressMaxBytes := 1000;
  Client := DialAdopted;
  var Plain := Ask(Client, BigRequest);
  Chk.IsFalse(Pos('content-encoding', LowerCase(Plain)) > 0, 'not over it');
  Chk.Contains(Plain, StringOfChar('a', 4000), 'the body as it is');

  Client.Free;
  WaitConnections(0);
end;

procedure TAdoptTests.Adopt_OverTheLimitIsClosed;
begin
  FServer.Options.MaxConnections := 1;
  var First := DialAdopted;
  WaitConnections(1);
  var Second := DialAdopted;
  Chk.IsTrue(Second.ClosedWithin(3000), 'the second is closed');
  Chk.AreEqual(1, FServer.RefusedConnections, 'and counted');

  Chk.Contains(Ask(First, HelloRequest), 'hello', 'the first is served');
  Second.Free;
  First.Free;
end;

procedure TAdoptTests.Adopt_WithTls;
begin
  NewServer(True);
  var Url := Format('https://127.0.0.1:%d/hello', [FListener.LocalPort]);
  var Status := 0;
  var Body := '';
  var Fetch := TThread.CreateAnonymousThread(
    procedure
    begin
      var Client := THttpClient.Create;
      try
        Client.TlsFactory := OpenSslTls;
        Client.Tls := TrustTestAuthority;
        var Reply := Client.Get(Url);
        Status := Reply.StatusCode;
        Body := Reply.Text + Reply.Failure.Text;
      finally
        Client.Free;
      end;
    end);
  Fetch.FreeOnTerminate := False;
  Fetch.Start;
  try
    FServer.Adopt(FListener.AcceptSocket);
    Fetch.WaitFor;
  finally
    Fetch.Free;
  end;
  Chk.AreEqual('hello 127.0.0.1', Body, 'body over TLS');
  Chk.AreEqual(200, Status, 'status over TLS');
end;

procedure TAdoptTests.Stop_ClosesAdopted;
begin
  var Client := DialAdopted;
  Chk.Contains(Ask(Client, HelloRequest), 'hello', 'served');

  FServer.Stop(1000);
  Chk.IsTrue(Client.ClosedWithin(3000), 'Stop closes it');
  Chk.AreEqual(0, FServer.ConnectionCount, 'none left');

  Client.Free;
end;

procedure TAdoptTests.Stop_WhileAdopting;
const
  Count = 60;
var
  Clients: array[0..Count - 1] of TRawConnection;
  Accepted: array[0..Count - 1] of NativeUInt;
begin
  for var Round := 1 to 10 do
  begin
    NewServer;
    for var I := 0 to Count - 1 do
    begin
      Clients[I] := TRawConnection.Dial(FListener.LocalPort);
      Accepted[I] := FListener.AcceptSocket;
    end;

    var Server := FServer;
    var Feeder := TThread.CreateAnonymousThread(
      procedure
      begin
        for var I := 0 to Count - 1 do
          Server.Adopt(Accepted[I]);
      end);
    Feeder.FreeOnTerminate := False;
    Feeder.Start;
    if Round > 5 then
      Sleep(1);
    FServer.Stop(1000);
    Feeder.WaitFor;
    Feeder.Free;
    { what came after the end of stopping }
    FServer.Stop;
    WaitConnections(0);

    for var I := 0 to Count - 1 do
    begin
      Chk.IsTrue(Clients[I].ClosedWithin(3000), Format('round %d: client %d is closed', [Round, I]));
      Clients[I].Free;
    end;
  end;
end;

procedure TAdoptTests.CloseIdle_ClosesOnlyWaiting;
begin
  var Idle := DialAdopted;
  Chk.Contains(Ask(Idle, HelloRequest), 'hello', 'served');

  { half a request }
  var Sending := DialAdopted;
  Chk.Contains(Ask(Sending, HelloRequest), 'hello', 'served');
  Sending.SendText('GET /hello HTTP/1.1'#13#10'Ho');

  { its handler runs }
  var Working := DialAdopted;
  Working.SendText('GET /slow HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.IsTrue(SlowEntered.WaitFor(5000) = wrSignaled, 'the handler runs');
  Sleep(100);

  FServer.CloseIdle;
  Chk.IsTrue(Idle.ClosedWithin(3000), 'the waiting one is closed');
  WaitConnections(2);

  Chk.Contains(Ask(Sending, 'st: test'#13#10#13#10), 'hello', 'the request being received is answered');
  SlowLeave.SetEvent;
  Chk.Contains(ReadRawResponse(Working).BodyText, 'slow done', 'the running one is answered');

  { both wait now }
  Sleep(50);
  FServer.CloseIdle;
  Chk.IsTrue(Sending.ClosedWithin(3000), 'closed when done');
  Chk.IsTrue(Working.ClosedWithin(3000), 'closed when done');
  WaitConnections(0);
  Idle.Free;
  Sending.Free;
  Working.Free;
end;

procedure TAdoptTests.CloseIdle_LeavesANewConnectionAMoment;
begin
  var Fresh := DialAdopted;
  WaitConnections(1);
  FServer.CloseIdle;
  Chk.IsFalse(Fresh.ClosedWithin(200), 'its first request may be on the way');

  Sleep(1000);
  FServer.CloseIdle;
  Chk.IsTrue(Fresh.ClosedWithin(3000), 'closed when none came');
  Fresh.Free;
end;

{ the peer keeps its socket open in every case: the server's side must go all the same }
procedure TAdoptTests.Timeouts_DoNotWaitForThePeer;
begin
  FServer.Options.IdleMs := 300;
  var Idle := DialAdopted;
  Chk.Contains(Ask(Idle, HelloRequest), 'hello', 'served');
  Chk.IsTrue(Idle.ClosedWithin(5000), 'idle: the peer sees the end');
  WaitConnections(0);
  Idle.Free;

  NewServer;
  FServer.Options.HeadMs := 300;
  var Slow := DialAdopted;
  Slow.SendText('GET /hello HTTP/1.1'#13#10'Ho');
  Chk.IsTrue(Slow.ClosedWithin(5000), 'slow request: the peer sees the end');
  WaitConnections(0);
  Slow.Free;

  NewServer;
  FServer.Options.LingerMs := 300;
  var Lingering := DialAdopted;
  Chk.Contains(Ask(Lingering, 'GET /hello HTTP/1.1'#13#10'Host: test'#13#10'Connection: close'#13#10#13#10), 'hello',
    'answered before the end');
  WaitConnections(0);
  Lingering.Free;

  { a TLS handshake that never starts }
  NewServer(True);
  FServer.Options.HandshakeMs := 300;
  var Silent := DialAdopted;
  Chk.IsTrue(Silent.ClosedWithin(5000), 'no handshake: the peer sees the end');
  WaitConnections(0);
  Silent.Free;
end;

initialization
  RegisterTest(TAdoptTests);

end.
