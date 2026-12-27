unit BenchAdapter;

{ The one unit of the benchmark that knows the network library's own types: what to start, not how to measure.
  When the library is rewritten this unit alone is written again - docs\design\net-rewrite\baseline.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>루프백의 빈 포트에서 듣는 HTTP 서버. GET /ping 에 "pong" 으로 답한다.</summary>
  TBenchHttpServer = class
  strict private
    FServer: IInterface;
    FServerObject: TObject;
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
    FServer: IInterface;
  public
    constructor Create(AIoThreads: Integer);
    destructor Destroy; override;
    function Port: Word;
  end;

  /// <summary>라이브러리의 HTTP 클라이언트. 요청마다 새 연결(인증서 검증 없음).</summary>
  TBenchHttpsClient = class
  strict private
    FClient: IInterface;
  public
    constructor Create;
    /// <summary>GET 하나를 보내고 상태 코드를 돌려준다(실패하면 0).</summary>
    function Get(const AUrl: string): Integer;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Socket.Base,
  Net.HttpServer.Base,
  Net.HttpServer,
  Net.WebSocketParser,
  Net.WebSocketServer,
  Net.SslDemoCert,
  Net.HttpClient,
  Net.HttpRequest;
{$ENDREGION}

procedure WaitStarted(const AServer: IHttpServer);
begin
  for var I := 1 to 500 do
  begin
    if AServer.Active and (AServer.Port <> 0) then
      Exit;
    Sleep(10);
  end;
  raise Exception.Create('the server did not start');
end;

{ TBenchHttpServer }

constructor TBenchHttpServer.Create(AIoThreads: Integer; ATls, ACloseEach: Boolean);
begin
  inherited Create;
  var Server := THttpServer.Create(AIoThreads, ATls);
  FServerObject := Server;
  FServer := Server as IHttpServer;
  if ATls then
  begin
    Server.SetCertificate(SSL_SERVER_CERT);
    Server.SetPrivateKey(SSL_SERVER_PKEY);
  end;

  (FServer as IHttpServer).Route('GET', '/ping',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      if ACloseEach then
        AResponse.Header['Connection'] := 'close';
      AResponse.ContentType := 'text/plain';
      AResponse.Send('pong');
    end);

  (FServer as IHttpServer).Addr := '127.0.0.1';
  (FServer as IHttpServer).Port := 0;
  (FServer as IHttpServer).Start;
  WaitStarted(FServer as IHttpServer);
end;

destructor TBenchHttpServer.Destroy;
begin
  (FServer as IHttpServer).Stop;
  FServerObject := nil;
  FServer := nil;
  inherited;
end;

function TBenchHttpServer.Port: Word;
begin
  Result := (FServer as IHttpServer).Port;
end;

function TBenchHttpServer.ConnectionCount: Integer;
begin
  Result := THttpServer(FServerObject).ConnectionsCount;
end;

{ TBenchWsServer }

constructor TBenchWsServer.Create(AIoThreads: Integer);
begin
  inherited Create;
  var Server := TWebSocketServer.Create(AIoThreads, False);
  var Intf := Server as IWebSocketServer;
  FServer := Intf;
  Intf.PerMessageDeflate := False;
  Intf.OnMessage(
    procedure(const AConnection: IWebSocketConnection; const ARequestType: TWsMessageType; const ARequestData: TBytes)
    begin
      if ARequestType = wtText then
        AConnection.WsSend(TEncoding.UTF8.GetString(ARequestData))
      else
        AConnection.WsSend(ARequestData);
    end);
  Intf.Addr := '127.0.0.1';
  Intf.Port := 0;
  Intf.Start;
  for var I := 1 to 500 do
  begin
    if Intf.Active and (Intf.Port <> 0) then
      Exit;
    Sleep(10);
  end;
  raise Exception.Create('the WebSocket server did not start');
end;

destructor TBenchWsServer.Destroy;
begin
  (FServer as IWebSocketServer).Stop;
  FServer := nil;
  inherited;
end;

function TBenchWsServer.Port: Word;
begin
  Result := (FServer as IWebSocketServer).Port;
end;

{ TBenchHttpsClient }

constructor TBenchHttpsClient.Create;
begin
  inherited Create;
  var Client := THttpClient.Create(1);
  FClient := Client as IHttpClient;
  Client.TimeoutMs := 5000;
  (FClient as IHttpClient).VerifyCert := False;
  (FClient as IHttpClient).ReUseConnection := False;
end;

function TBenchHttpsClient.Get(const AUrl: string): Integer;
begin
  var Reply := THttpRequest.New('GET', AUrl, FClient as IHttpClient).Send;
  if Reply.Error <> '' then
    Exit(0);
  Result := Reply.StatusCode;
end;

end.
