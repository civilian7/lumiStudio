unit AdoptTests;

{ THttpServer.Adopt and CloseIdleConnections against raw sockets: a listener of the test's own accepts, as a process that
  was handed the listening socket does. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  Net.SocketAPI,
  Net.HttpServer,
  TestChk;
{$ENDREGION}

type
  { the clean-up the server's timer runs every 5 seconds }
  TSweepServer = class(THttpServer)
  public
    procedure Sweep;
    procedure SweepHandshakes;
  end;

  TAdoptTests = class(TTestCase)
  strict private
    FServer: TSweepServer;
    FServerRef: IHttpServer;
    FListener: TSocket;
    FPort: Word;
    procedure NewServer(ASsl: Boolean);
    function Dial: TSocket;
    function AcceptOne: TSocket;
    function DialAdopted: TSocket;
    procedure SendText(ASocket: TSocket; const AText: string);
    function ReadResponse(ASocket: TSocket): string;
    function ClosedWithin(ASocket: TSocket; ATimeoutMs: Integer): Boolean;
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
    procedure UdpServer_StaysOnThisPcWhileTesting;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  Winapi.Windows,
  Net.Winsock2,
  Net.HttpServer.Base,
  Net.HttpClient,
  Net.HttpAccessLog,
  System.IOUtils,
  Net.UdpSocket,
  Net.SslDemoCert;
{$ENDREGION}

{ the address a listener that asked for AAddress is bound to: bound only, so nothing is asked of the firewall }
function BoundAddress(const AAddress: string): string;
begin
  var Hints := Default(TRawAddrInfo);
  Hints.ai_flags := AI_PASSIVE or AI_NUMERICHOST;
  Hints.ai_socktype := SOCK_STREAM;
  var Info := TSocketAPI.GetAddrInfo(AAddress, 0, Hints);
  if Info = nil then
    Exit('no address');
  var Handle := TSocketAPI.NewSocket(Info.ai_family, SOCK_STREAM, IPPROTO_TCP);
  try
    if TSocketAPI.BindListener(Handle, Info.ai_addr, Info.ai_addrlen) <> 0 then
      Exit('not bound');
    var Bound: TRawSockAddrIn;
    Bound.AddrLen := SizeOf(Bound.Addr6);
    TSocketAPI.GetSockName(Handle, @Bound.Addr, Bound.AddrLen);
    var Port: Word;
    TSocketAPI.ExtractAddrInfo(@Bound.Addr, Bound.AddrLen, Result, Port);
  finally
    TSocketAPI.CloseSocket(Handle);
    TSocketAPI.FreeAddrInfo(Info);
  end;
end;

procedure TAdoptTests.UdpServer_StaysOnThisPcWhileTesting;
begin
  var Server: IUdpServer := TUdpServer.Create(1);
  Chk.IsTrue(Server.Start('0.0.0.0', 0, AF_INET), 'started');
  try
    var Bound: TRawSockAddrIn;
    Bound.AddrLen := SizeOf(Bound.Addr6);
    TSocketAPI.GetSockName(Server.Socket, @Bound.Addr, Bound.AddrLen);
    var Address: string;
    var Port: Word;
    TSocketAPI.ExtractAddrInfo(@Bound.Addr, Bound.AddrLen, Address, Port);
    Chk.AreEqual('127.0.0.1', Address, 'all addresses of IPv4');
  finally
    Server.Close;
  end;
end;

procedure TAdoptTests.Listener_StaysOnThisPcWhileTesting;
begin
  { RunTests has set it }
  Chk.AreEqual('1', System.SysUtils.GetEnvironmentVariable('LUMI_LOCAL_ONLY'), 'set for every test');
  Chk.AreEqual('127.0.0.1', BoundAddress('0.0.0.0'), 'all addresses of IPv4');
  Chk.AreEqual('::1', BoundAddress('::'), 'all addresses of IPv6');
  Chk.AreEqual('127.0.0.1', BoundAddress('127.0.0.1'), 'an address of its own stays');

  Winapi.Windows.SetEnvironmentVariable('LUMI_LOCAL_ONLY', '0');
  try
    Chk.AreEqual('0.0.0.0', BoundAddress('0.0.0.0'), 'without the switch');
    Chk.AreEqual('::', BoundAddress('::'), 'without the switch, IPv6');
  finally
    Winapi.Windows.SetEnvironmentVariable('LUMI_LOCAL_ONLY', '1');
  end;
end;

const
  HelloRequest = 'GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10;

var
  SlowEntered: TEvent;
  SlowLeave: TEvent;

procedure TSweepServer.Sweep;
begin
  SweepReadTimeouts;
end;

procedure TSweepServer.SweepHandshakes;
begin
  SweepHandshakeTimeouts;
end;

procedure TAdoptTests.NewServer(ASsl: Boolean);
begin
  FServer := TSweepServer.Create(3, ASsl);
  FServerRef := FServer;
  if ASsl then
  begin
    FServer.SetCertificate(SSL_SERVER_CERT);
    FServer.SetPrivateKey(SSL_SERVER_PKEY);
  end;

  FServerRef.Get('/hello',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send('hello ' + ARequest.Connection.PeerAddr);
    end);

  FServerRef.Get('/big',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send(StringOfChar('a', 4000));
    end);

  FServerRef.Get('/slow',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      SlowEntered.SetEvent;
      SlowLeave.WaitFor(10000);
      AResponse.Send('slow done');
    end);
end;

procedure TAdoptTests.SetUp;
var
  Address: TSockAddrIn;
begin
  SlowEntered := TEvent.Create(nil, True, False, '');
  SlowLeave := TEvent.Create(nil, True, False, '');
  NewServer(False);

  FListener := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Chk.AreEqual(0, TSocketAPI.Bind(FListener, @Address, SizeOf(Address)), 'bind');
  Chk.AreEqual(0, TSocketAPI.Listen(FListener), 'listen');
  var Size: Integer := SizeOf(Address);
  TSocketAPI.GetSockName(FListener, @Address, Size);
  FPort := ntohs(Address.sin_port);
end;

procedure TAdoptTests.TearDown;
begin
  SlowLeave.SetEvent;
  TSocketAPI.CloseSocket(FListener);
  FServer := nil;
  FServerRef := nil;
  FreeAndNil(SlowEntered);
  FreeAndNil(SlowLeave);
end;

function TAdoptTests.Dial: TSocket;
var
  Address: TSockAddrIn;
begin
  Result := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Address.sin_port := htons(FPort);
  Chk.AreEqual(0, TSocketAPI.Connect(Result, @Address, SizeOf(Address)), 'connect');
end;

function TAdoptTests.AcceptOne: TSocket;
begin
  Chk.AreEqual(1, TSocketAPI.Readable(FListener, 5000), 'a connection to accept');
  Result := TSocketAPI.Accept(FListener, nil, nil);
  Chk.IsTrue(Result <> INVALID_SOCKET, 'accept');
end;

function TAdoptTests.DialAdopted: TSocket;
begin
  Result := Dial;
  FServer.Adopt(AcceptOne);
end;

procedure TAdoptTests.SendText(ASocket: TSocket; const AText: string);
begin
  var Bytes := TEncoding.ASCII.GetBytes(AText);
  Chk.AreEqual(Length(Bytes), TSocketAPI.Send(ASocket, Bytes[0], Length(Bytes)), 'send');
end;

{ one response, its body by Content-Length }
function TAdoptTests.ReadResponse(ASocket: TSocket): string;
begin
  Result := '';
  while TSocketAPI.Readable(ASocket, 5000) = 1 do
  begin
    var Bytes: TBytes;
    SetLength(Bytes, 4096);
    var Count := TSocketAPI.Recv(ASocket, Bytes[0], Length(Bytes));
    if Count <= 0 then
      Exit;

    Result := Result + TEncoding.ASCII.GetString(Bytes, 0, Count);
    var HeadEnd := Pos(#13#10#13#10, Result);
    var LengthAt := Pos('content-length:', LowerCase(Result));
    if (HeadEnd > 0) and (LengthAt > 0) then
    begin
      var Value := Copy(Result, LengthAt + 15, 12);
      Value := Trim(Copy(Value, 1, Pos(#13, Value) - 1));
      if Length(Result) >= HeadEnd + 3 + StrToInt(Value) then
        Exit;
    end;
  end;
end;

function TAdoptTests.ClosedWithin(ASocket: TSocket; ATimeoutMs: Integer): Boolean;
begin
  if TSocketAPI.Readable(ASocket, ATimeoutMs) <> 1 then
    Exit(False);

  var Data: Byte := 0;
  Result := TSocketAPI.Recv(ASocket, Data, 1) <= 0;
end;

procedure TAdoptTests.WaitConnections(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FServer.ConnectionsCount = ACount then
      Exit;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FServer.ConnectionsCount, 'connections of the server');
end;

procedure TAdoptTests.Adopt_ServesWithoutListening;
begin
  var Client := DialAdopted;
  for var I := 1 to 2 do
  begin
    SendText(Client, HelloRequest);
    var Answer := ReadResponse(Client);
    Chk.Contains(Answer, '200', 'status');
    Chk.Contains(Answer, 'hello 127.0.0.1', 'the peer address is known');
  end;
  Chk.AreEqual(0, FServer.ListensCount, 'no listener');

  { the request was there before the socket was handed over }
  var Early := Dial;
  SendText(Early, HelloRequest);
  Sleep(50);
  FServer.Adopt(AcceptOne);
  Chk.Contains(ReadResponse(Early), 'hello', 'a request already received');

  TSocketAPI.CloseSocket(Early);
  TSocketAPI.CloseSocket(Client);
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
    FServerRef.Use(Log.Middleware);
    var Client := DialAdopted;
    var Lines := 0;
    var Ask :=
      procedure
      begin
        SendText(Client, HelloRequest);
        Chk.Contains(ReadResponse(Client), '200', 'status');
        Inc(Lines);
        { the line is written after the response went out }
        Sleep(100);
        Log.Flush;
      end;
    Ask();
    var Files := TDirectory.GetFiles(Folder, '*-access.log');
    Chk.AreEqual(1, Length(Files), 'the day''s file');

    { a reader that does not let the file be renamed; from now on every flush is over the size }
    var Reader := TFileStream.Create(Files[0], fmOpenRead or fmShareDenyNone);
    try
      Log.MaxFileSize := 1;
      Ask();
      Ask();
      Ask();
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

    TSocketAPI.CloseSocket(Client);
    WaitConnections(0);
  finally
    FServer := nil;
    FServerRef := nil;
    Log.Free;
    TDirectory.Delete(Folder, True);
  end;
end;

{ a body in memory over MaxCompressBodySize goes as it is: there was no limit }
procedure TAdoptTests.Compression_StopsAtTheBodyLimit;
const
  BigRequest = 'GET /big HTTP/1.1'#13#10'Host: test'#13#10'Accept-Encoding: gzip'#13#10#13#10;
begin
  var Client := DialAdopted;
  SendText(Client, BigRequest);
  Chk.Contains(LowerCase(ReadResponse(Client)), 'content-encoding: gzip', 'compressed under the limit');

  FServer.MaxCompressBodySize := 1000;
  SendText(Client, BigRequest);
  var Plain := ReadResponse(Client);
  Chk.IsFalse(Pos('content-encoding', LowerCase(Plain)) > 0, 'not over it');
  Chk.Contains(Plain, StringOfChar('a', 4000), 'the body as it is');

  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TAdoptTests.Adopt_OverTheLimitIsClosed;
begin
  FServer.MaxConnections := 1;
  var First := DialAdopted;
  WaitConnections(1);
  var Second := DialAdopted;
  Chk.IsTrue(ClosedWithin(Second, 3000), 'the second is closed');

  SendText(First, HelloRequest);
  Chk.Contains(ReadResponse(First), 'hello', 'the first is served');
  TSocketAPI.CloseSocket(Second);
  TSocketAPI.CloseSocket(First);
end;

procedure TAdoptTests.Adopt_WithTls;
begin
  NewServer(True);
  var Url := Format('https://127.0.0.1:%d/hello', [FPort]);
  var Status := 0;
  var Body := '';
  var Fetch := TThread.CreateAnonymousThread(
    procedure
    begin
      var Client: IHttpClient := THttpClient.Create(1);
      Client.VerifyCert := False;
      var Response := Client.Get(Url);
      if Response <> nil then
      begin
        Status := Response.StatusCode;
        var Bytes: TBytes;
        SetLength(Bytes, Response.Content.Size);
        Response.Content.Position := 0;
        Response.Content.ReadBuffer(Bytes, Length(Bytes));
        Body := TEncoding.UTF8.GetString(Bytes);
      end;
    end);
  Fetch.FreeOnTerminate := False;
  Fetch.Start;
  try
    FServer.Adopt(AcceptOne);
    Fetch.WaitFor;
  finally
    Fetch.Free;
  end;
  Chk.AreEqual(200, Status, 'status over TLS');
  Chk.AreEqual('hello 127.0.0.1', Body, 'body over TLS');
end;

procedure TAdoptTests.Stop_ClosesAdopted;
begin
  var Client := DialAdopted;
  SendText(Client, HelloRequest);
  Chk.Contains(ReadResponse(Client), 'hello', 'served');

  FServer.Stop;
  Chk.IsTrue(ClosedWithin(Client, 3000), 'Stop closes it');
  Chk.AreEqual(0, FServer.ConnectionsCount, 'none left');

  var Late := DialAdopted;
  Chk.IsTrue(ClosedWithin(Late, 3000), 'a stopped server closes what it is given');
  TSocketAPI.CloseSocket(Late);
  TSocketAPI.CloseSocket(Client);
end;

procedure TAdoptTests.Stop_WhileAdopting;
const
  Count = 60;
var
  Clients, Accepted: array[0..Count - 1] of TSocket;
begin
  for var Round := 1 to 10 do
  begin
    NewServer(False);
    for var I := 0 to Count - 1 do
    begin
      Clients[I] := Dial;
      Accepted[I] := AcceptOne;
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
    FServer.Stop;
    Feeder.WaitFor;
    Feeder.Free;

    Chk.AreEqual(0, FServer.ConnectionsCount, 'none left in the server');
    for var I := 0 to Count - 1 do
    begin
      Chk.IsTrue(ClosedWithin(Clients[I], 3000), Format('round %d: client %d is closed', [Round, I]));
      TSocketAPI.CloseSocket(Clients[I]);
    end;
  end;
end;

procedure TAdoptTests.CloseIdle_ClosesOnlyWaiting;
begin
  var Idle := DialAdopted;
  SendText(Idle, HelloRequest);
  Chk.Contains(ReadResponse(Idle), 'hello', 'served');

  { half a request }
  var Sending := DialAdopted;
  SendText(Sending, HelloRequest);
  Chk.Contains(ReadResponse(Sending), 'hello', 'served');
  SendText(Sending, 'GET /hello HTTP/1.1'#13#10'Ho');

  { its handler runs }
  var Working := DialAdopted;
  SendText(Working, 'GET /slow HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.IsTrue(SlowEntered.WaitFor(5000) = wrSignaled, 'the handler runs');
  Sleep(100);

  FServer.CloseIdleConnections;
  Chk.IsTrue(ClosedWithin(Idle, 3000), 'the waiting one is closed');
  WaitConnections(2);

  SendText(Sending, 'st: test'#13#10#13#10);
  Chk.Contains(ReadResponse(Sending), 'hello', 'the request being received is answered');
  SlowLeave.SetEvent;
  Chk.Contains(ReadResponse(Working), 'slow done', 'the running one is answered');

  { both wait now }
  Sleep(50);
  FServer.CloseIdleConnections;
  Chk.IsTrue(ClosedWithin(Sending, 3000), 'closed when done');
  Chk.IsTrue(ClosedWithin(Working, 3000), 'closed when done');
  WaitConnections(0);
  TSocketAPI.CloseSocket(Idle);
  TSocketAPI.CloseSocket(Sending);
  TSocketAPI.CloseSocket(Working);
end;

procedure TAdoptTests.CloseIdle_LeavesANewConnectionAMoment;
begin
  var Fresh := DialAdopted;
  WaitConnections(1);
  FServer.CloseIdleConnections;
  Chk.IsFalse(ClosedWithin(Fresh, 200), 'its first request may be on the way');

  Sleep(1000);
  FServer.CloseIdleConnections;
  Chk.IsTrue(ClosedWithin(Fresh, 3000), 'closed when none came');
  TSocketAPI.CloseSocket(Fresh);
end;

{ the peer keeps its socket open in every case: the server's side must go all the same }
procedure TAdoptTests.Timeouts_DoNotWaitForThePeer;
begin
  FServer.IdleTimeoutMs := 0;
  FServer.RequestReadTimeoutMs := 0;
  FServer.ResponseLingerMs := 0;

  var Idle := DialAdopted;
  SendText(Idle, HelloRequest);
  Chk.Contains(ReadResponse(Idle), 'hello', 'served');
  Sleep(150);
  FServer.IdleTimeoutMs := 100;
  FServer.Sweep;
  Chk.IsTrue(ClosedWithin(Idle, 3000), 'idle: the peer sees the end');
  WaitConnections(0);
  FServer.IdleTimeoutMs := 0;

  var Slow := DialAdopted;
  SendText(Slow, 'GET /hello HTTP/1.1'#13#10'Ho');
  Sleep(250);
  FServer.RequestReadTimeoutMs := 100;
  FServer.Sweep;
  Chk.IsTrue(ClosedWithin(Slow, 3000), 'slow request: the peer sees the end');
  WaitConnections(0);
  FServer.RequestReadTimeoutMs := 0;

  var Lingering := DialAdopted;
  SendText(Lingering, 'GET /hello HTTP/1.1'#13#10'Host: test'#13#10'Connection: close'#13#10#13#10);
  Chk.Contains(ReadResponse(Lingering), 'hello', 'answered before the end');
  Sleep(250);
  FServer.ResponseLingerMs := 100;
  FServer.Sweep;
  WaitConnections(0);

  { ended by the server itself after its last data }
  var Ended := DialAdopted;
  WaitConnections(1);
  FServer.Connections[0].Disconnect;
  FServer.Sweep;
  Chk.AreEqual(1, FServer.ConnectionsCount, 'left a while for the data under way');
  Sleep(250);
  FServer.Sweep;
  WaitConnections(0);

  { a TLS handshake that never starts }
  NewServer(True);
  var Silent := DialAdopted;
  WaitConnections(1);
  Sleep(250);
  FServer.HandshakeTimeoutMs := 100;
  FServer.SweepHandshakes;
  WaitConnections(0);

  TSocketAPI.CloseSocket(Ended);
  TSocketAPI.CloseSocket(Silent);
  TSocketAPI.CloseSocket(Idle);
  TSocketAPI.CloseSocket(Slow);
  TSocketAPI.CloseSocket(Lingering);
end;

initialization
  RegisterTest(TAdoptTests);

end.
