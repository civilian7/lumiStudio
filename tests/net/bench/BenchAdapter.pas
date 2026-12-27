unit BenchAdapter;

{ The one unit of the benchmark that knows the network library's own types: what to start, not how to measure.
  When the library is rewritten this unit alone is written again - docs\design\net-rewrite\baseline.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Tls,
  Net.Tls.Link,
  Net.Http.Server,
  TestSocket;
{$ENDREGION}

type
  /// <summary>루프백의 빈 포트에서 듣는 HTTP 서버. GET /ping 에 "pong" 으로 답한다.</summary>
  TBenchHttpServer = class
  strict private
    FTls: TTlsAcceptor;
    FServer: THttpServer;
  public
    /// <param name="ATls">참이면 TLS 로 듣는다(시험용 자체 서명 인증서).</param>
    /// <param name="ACloseEach">참이면 응답마다 연결을 닫는다.</param>
    constructor Create(AIoThreads: Integer; ATls, ACloseEach: Boolean);
    destructor Destroy; override;
    function Port: Word;
    function ConnectionCount: Integer;
  end;

  /// <summary>받은 메시지를 그대로 돌려주는 WebSocket 서버(압축 없음).</summary>
  TBenchWsServer = class
  strict private
    FServer: THttpServer;
  public
    constructor Create(AIoThreads: Integer);
    destructor Destroy; override;
    function Port: Word;
  end;

  /// <summary>부하 쪽의 TLS 연결 하나: 막는 소켓과 라이브러리의 세션.</summary>
  TBenchTlsConnection = class
  strict private
    FSocket: TTestSocket;
    FSession: TTlsSession;
    FBuffer: TBytes;
    procedure Send(const AStep: TTlsStep);
  public
    constructor Create(APort: Word);
    destructor Destroy; override;
    /// <summary>GET /ping 하나와 그 답. 연결을 이어 쓴다.</summary>
    function Ping: Boolean;
    /// <summary>서버가 끝낼 때까지 읽고, 포트가 남지 않게 끊는다.</summary>
    procedure Finish;
    /// <summary>세션을 버리고 소켓만 붙들고 있는다. 메모리를 잴 때 이쪽의 몫을 뺀다.</summary>
    procedure ForgetSession;
  end;

  /// <summary>요청마다 새 연결, 곧 핸드셰이크 하나.</summary>
  TBenchHttpsClient = class
  public
    /// <summary>GET 하나를 보내고 상태 코드를 돌려준다(실패하면 0).</summary>
    function Get(const AUrl: string): Integer;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Http.Exchange,
  Net.WebSocket.Links,
  Net.WebSocket.Server,
  TestCertificates;
{$ENDREGION}

var
  { trusts the tests' authority alone }
  ClientSettings: TTlsClientSettings;

{ TBenchHttpServer }

constructor TBenchHttpServer.Create(AIoThreads: Integer; ATls, ACloseEach: Boolean);
begin
  inherited Create;
  FServer := THttpServer.Create(AIoThreads);
  if ATls then
  begin
    FTls := NewTestAcceptor;
    FServer.OnLowerProtocol := FTls.NewProtocol;
    if ClientSettings = nil then
      ClientSettings := NewTestTrust;
  end;
  FServer.Router.Get('/ping',
    procedure(AContext: THttpContext)
    begin
      if ACloseEach then
        AContext.Reply.Headers['Connection'] := 'close';
      AContext.Reply.ContentType := 'text/plain';
      AContext.Reply.Text('pong');
    end);

  var Failure := FServer.Start('127.0.0.1', 0);
  if not Failure.Ok then
    raise ENetError.Create(Failure.Text);
end;

destructor TBenchHttpServer.Destroy;
begin
  FServer.Free;
  FTls.Free;
  inherited;
end;

function TBenchHttpServer.Port: Word;
begin
  Result := FServer.Port;
end;

function TBenchHttpServer.ConnectionCount: Integer;
begin
  Result := FServer.ConnectionCount;
end;

{ TBenchWsServer }

constructor TBenchWsServer.Create(AIoThreads: Integer);
begin
  inherited Create;
  var Setup := TWebSocketSetup.Default;
  Setup.Handlers.OnMessage :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      ALink.Send(AMessage);
    end;

  FServer := THttpServer.Create(AIoThreads);
  FServer.Router.Get('/echo', WebSocketRoute(Setup));
  var Failure := FServer.Start('127.0.0.1', 0);
  if not Failure.Ok then
    raise ENetError.Create(Failure.Text);
end;

destructor TBenchWsServer.Destroy;
begin
  FServer.Free;
  inherited;
end;

function TBenchWsServer.Port: Word;
begin
  Result := FServer.Port;
end;

{ TBenchHttpsClient }

function TBenchHttpsClient.Get(const AUrl: string): Integer;
begin
  var Port := AUrl.Substring(AUrl.LastIndexOf(':') + 1).Split(['/'])[0];
  var Connection := TBenchTlsConnection.Create(Port.ToInteger);
  try
    Result := if Connection.Ping then 200 else 0;
    Connection.Finish;
  finally
    Connection.Free;
  end;
end;

{ TBenchTlsConnection }

constructor TBenchTlsConnection.Create(APort: Word);
begin
  inherited Create;
  FSocket := TTestSocket.Dial(APort);
  FSession := ClientSettings.NewSession('localhost');
  SetLength(FBuffer, 32768);
  Send(FSession.Start);
  var Secured := False;
  while not Secured do
  begin
    var Count := FSocket.Read(FBuffer);
    if Count <= 0 then
      raise Exception.Create('the handshake was cut');
    var Step := FSession.Received(@FBuffer[0], Count);
    Send(Step);
    if not Step.Failure.Ok then
      raise Exception.Create(Step.Failure.Text);
    Secured := Step.Secured;
  end;
end;

destructor TBenchTlsConnection.Destroy;
begin
  FSession.Free;
  { no port is to stay in TIME_WAIT for the next run }
  if FSocket <> nil then
    FSocket.Reset;
  FSocket.Free;
  inherited;
end;

procedure TBenchTlsConnection.Send(const AStep: TTlsStep);
begin
  for var Block in AStep.Output do
    FSocket.SendAll(Block);
end;

const
  PingText: RawByteString = 'GET /ping HTTP/1.1'#13#10'Host: 127.0.0.1'#13#10#13#10;

function TBenchTlsConnection.Ping: Boolean;
begin
  Send(FSession.Sending(BytesOf(PingText)));
  { the reply is short and ends with its body }
  var Tail: Cardinal := 0;
  while Tail <> $706F6E67 do
  begin
    var Count := FSocket.Read(FBuffer);
    if Count <= 0 then
      Exit(False);
    var Step := FSession.Received(@FBuffer[0], Count);
    if not Step.Failure.Ok then
      Exit(False);
    for var Block in Step.Plain do
      for var Value in Block do
        Tail := (Tail shl 8) or Value;
  end;
  Result := True;
end;

procedure TBenchTlsConnection.Finish;
begin
  while FSocket.Read(FBuffer) > 0 do;
  FSocket.Reset;
end;

procedure TBenchTlsConnection.ForgetSession;
begin
  FreeAndNil(FSession);
  FBuffer := nil;
end;

initialization

finalization
  ClientSettings.Free;

end.
