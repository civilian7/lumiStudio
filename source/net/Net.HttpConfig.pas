{******************************************************************************}
{                                                                              }
{       HTTP 서버 설정 파일 부트스트랩 (JSON)                                   }
{                                                                              }
{******************************************************************************}
unit Net.HttpConfig;

(*
  JSON 설정 파일로 HTTP 서버를 한 번에 구성한다.

  스키마(모든 필드 선택):
  {
    "addr": "0.0.0.0",
    "port": 8080,
    "ssl": false,
    "cert_pem_file": "C:/certs/cert.pem",
    "key_pem_file": "C:/certs/key.pem",
    "max_connections": 0,
    "max_header_size": 1048576,
    "max_post_data_size": 67108864,
    "request_read_timeout_ms": 30000,
    "io_threads": 0,
    "guard": { "max_per_ip": 100 },
    "middleware": {
      "cors": true,
      "security_headers": true,
      "hsts": false,
      "no_cache": false,
      "access_log_dir": "C:/logs",
      "body_limit_bytes": 10485760,
      "rate_limit": { "max": 100, "window_sec": 60 },
      "etag": true,
      "response_time": true,
      "request_id": true
    },
    "static": [
      { "url": "/static/:file", "dir": "C:/www/static", "file_param": "file",
        "precompressed": true }
    ],
    "modules_install_all": true
  }

  사용:
    var Cfg := THttpServerConfig.LoadFromFile('config.json');
    var Srv := THttpServer.Create(Cfg.IoThreads, Cfg.Ssl);
    Cfg.ApplyTo(Srv, Guard, AccessLog);   // Guard/AccessLog 는 호출자가 보관
    Srv.Start(...);

  비고: 파일 시스템 경로의 슬래시는 OS-별 정규화 없이 그대로 사용.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections,

  Net.HttpServer.Base,
  Net.HttpServer,
  Net.HttpMiddleware,
  Net.HttpAccessLog,
  Net.HttpGuard,
  Net.HttpRouter,
  Net.HttpModule;
{$ENDREGION}

type
  /// <summary>설정 로드 실패 시 발생하는 예외.</summary>
  EHttpConfig = class(Exception);

  /// <summary>정적 파일 라우트 하나의 설정.</summary>
  TStaticRouteSpec = record
    UrlPattern: string;          // 예: '/static/:file'
    LocalDir: string;
    FileParam: string;           // 와일드카드 파라미터 이름(기본 'file')
    Precompressed: Boolean;      // .br/.gz fallback 사용
  end;

  /// <summary>기본 미들웨어 구성 값.</summary>
  TMiddlewareSpec = record
    Cors: Boolean;
    SecurityHeaders: Boolean;
    Hsts: Boolean;
    NoCache: Boolean;
    AccessLogDir: string;
    BodyLimitBytes: Int64;       // 0=비활성
    RateLimitMax: Integer;       // 0=비활성
    RateLimitWindowSec: Integer;
    ETag: Boolean;
    ResponseTime: Boolean;
    RequestID: Boolean;
  end;

  /// <summary>접속 가드 설정.</summary>
  TGuardSpec = record
    MaxPerIp: Integer;           // 0=비활성
  end;

  /// <summary>HTTP 서버 설정. JSON 에서 읽고 서버에 적용한다.</summary>
  THttpServerConfig = class
  strict private
    FAddr: string;
    FPort: Word;
    FSsl: Boolean;
    FCertPemFile: string;
    FKeyPemFile: string;
    FMaxConnections: Integer;
    FMaxHeaderSize: Int64;
    FMaxPostDataSize: Int64;
    FRequestReadTimeoutMs: Int64;
    FIoThreads: Integer;
    FGuard: TGuardSpec;
    FMiddleware: TMiddlewareSpec;
    FStatic: TArray<TStaticRouteSpec>;
    FModulesInstallAll: Boolean;
    procedure ParseJson(const AJson: TJsonObject);
  public
    constructor Create;
    /// <summary>JSON 문자열에서 로드.</summary>
    class function LoadFromJson(const AJsonText: string): THttpServerConfig; static;
    /// <summary>파일에서 로드(UTF-8).</summary>
    class function LoadFromFile(const APath: string): THttpServerConfig; static;

    /// <summary>
    ///   서버에 설정 적용.
    ///   AGuard 가 nil 이면 자동 생성 후 AGuard 에 반환(호출자가 Free).
    ///   AAccessLog 도 동일(access_log_dir 가 설정된 경우만 생성).
    /// </summary>
    procedure ApplyTo(const AServer: IHttpServer;
      var AGuard: THttpGuard;
      var AAccessLog: THttpAccessLog);

    // 읽기 전용 프로퍼티
    /// <summary>바인딩 주소. 기본 0.0.0.0.</summary>
    property Addr: string read FAddr;
    /// <summary>리슨 포트. 기본 8080.</summary>
    property Port: Word read FPort;
    /// <summary>TLS 사용 여부.</summary>
    property Ssl: Boolean read FSsl;
    /// <summary>인증서 PEM 파일 경로.</summary>
    property CertPemFile: string read FCertPemFile;
    /// <summary>개인 키 PEM 파일 경로.</summary>
    property KeyPemFile: string read FKeyPemFile;
    /// <summary>최대 동시 연결 수.</summary>
    property MaxConnections: Integer read FMaxConnections;
    /// <summary>요청 헤더 최대 크기(바이트). 기본 1MB.</summary>
    property MaxHeaderSize: Int64 read FMaxHeaderSize;
    /// <summary>요청 본문 최대 크기(바이트). 기본 64MB.</summary>
    property MaxPostDataSize: Int64 read FMaxPostDataSize;
    /// <summary>요청 읽기 제한 시간(밀리초). 기본 30000.</summary>
    property RequestReadTimeoutMs: Int64 read FRequestReadTimeoutMs;
    /// <summary>입출력 스레드 수.</summary>
    property IoThreads: Integer read FIoThreads;
    /// <summary>접속 가드 설정.</summary>
    property Guard: TGuardSpec read FGuard;
    /// <summary>기본 미들웨어 설정.</summary>
    property Middleware: TMiddlewareSpec read FMiddleware;
    /// <summary>정적 파일 라우트 목록.</summary>
    property StaticRoutes: TArray<TStaticRouteSpec> read FStatic;
    /// <summary>참이면 등록된 모듈을 모두 서버에 설치한다.</summary>
    property ModulesInstallAll: Boolean read FModulesInstallAll;
  end;

implementation

uses
  Net.Socket.Base;

{ THttpServerConfig }

constructor THttpServerConfig.Create;
begin
  inherited;
  FAddr := '0.0.0.0';
  FPort := 8080;
  FSsl := False;
  FMaxConnections := 0;
  FMaxHeaderSize := 1 * 1024 * 1024;
  FMaxPostDataSize := 64 * 1024 * 1024;
  FRequestReadTimeoutMs := 30000;
  FIoThreads := 0;
  FGuard.MaxPerIp := 0;
  FMiddleware := Default(TMiddlewareSpec);
  FModulesInstallAll := True;
end;

class function THttpServerConfig.LoadFromJson(const AJsonText: string): THttpServerConfig;
var
  LJson: TJsonObject;
begin
  Result := THttpServerConfig.Create;
  try
    LJson := TJsonHelper.TryParseObj(AJsonText);
    if (LJson = nil) then
      raise EHttpConfig.Create('Invalid JSON or root is not an object');
    try
      Result.ParseJson(LJson);
    finally
      LJson.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function THttpServerConfig.LoadFromFile(const APath: string): THttpServerConfig;
var
  LText: string;
begin
  if not TFile.Exists(APath) then
    raise EHttpConfig.CreateFmt('Config file not found: %s', [APath]);
  LText := TFile.ReadAllText(APath, TEncoding.UTF8);
  Result := LoadFromJson(LText);
end;

procedure THttpServerConfig.ParseJson(const AJson: TJsonObject);

  function _Str(const AObj: TJsonObject; const AKey, ADefault: string): string;
  begin
    if AObj.Contains(AKey) then
      Result := AObj.S[AKey]
    else
      Result := ADefault;
  end;
  function _Int(const AObj: TJsonObject; const AKey: string; const ADefault: Integer): Integer;
  begin
    if AObj.Contains(AKey) then
      Result := AObj.I[AKey]
    else
      Result := ADefault;
  end;
  function _Int64(const AObj: TJsonObject; const AKey: string; const ADefault: Int64): Int64;
  begin
    if AObj.Contains(AKey) then
      Result := AObj.L[AKey]
    else
      Result := ADefault;
  end;
  function _Bool(const AObj: TJsonObject; const AKey: string; const ADefault: Boolean): Boolean;
  begin
    if AObj.Contains(AKey) then
      Result := AObj.B[AKey]
    else
      Result := ADefault;
  end;

var
  LSub, LObj: TJsonObject;
  LArr: TJsonArray;
  LSpec: TStaticRouteSpec;
  I: Integer;
begin
  FAddr := _Str(AJson, 'addr', FAddr);
  FPort := _Int(AJson, 'port', FPort);
  FSsl := _Bool(AJson, 'ssl', FSsl);
  FCertPemFile := _Str(AJson, 'cert_pem_file', '');
  FKeyPemFile := _Str(AJson, 'key_pem_file', '');
  FMaxConnections := _Int(AJson, 'max_connections', FMaxConnections);
  FMaxHeaderSize := _Int64(AJson, 'max_header_size', FMaxHeaderSize);
  FMaxPostDataSize := _Int64(AJson, 'max_post_data_size', FMaxPostDataSize);
  FRequestReadTimeoutMs := _Int64(AJson, 'request_read_timeout_ms', FRequestReadTimeoutMs);
  FIoThreads := _Int(AJson, 'io_threads', FIoThreads);
  FModulesInstallAll := _Bool(AJson, 'modules_install_all', FModulesInstallAll);

  if AJson.PathObj('guard') <> nil then
  begin
    LSub := AJson.O['guard'];
    FGuard.MaxPerIp := _Int(LSub, 'max_per_ip', 0);
  end;

  if AJson.PathObj('middleware') <> nil then
  begin
    LSub := AJson.O['middleware'];
    FMiddleware.Cors := _Bool(LSub, 'cors', False);
    FMiddleware.SecurityHeaders := _Bool(LSub, 'security_headers', False);
    FMiddleware.Hsts := _Bool(LSub, 'hsts', False);
    FMiddleware.NoCache := _Bool(LSub, 'no_cache', False);
    FMiddleware.AccessLogDir := _Str(LSub, 'access_log_dir', '');
    FMiddleware.BodyLimitBytes := _Int64(LSub, 'body_limit_bytes', 0);
    FMiddleware.ETag := _Bool(LSub, 'etag', False);
    FMiddleware.ResponseTime := _Bool(LSub, 'response_time', False);
    FMiddleware.RequestID := _Bool(LSub, 'request_id', False);
    if LSub.PathObj('rate_limit') <> nil then
    begin
      LObj := LSub.O['rate_limit'];
      FMiddleware.RateLimitMax := _Int(LObj, 'max', 0);
      FMiddleware.RateLimitWindowSec := _Int(LObj, 'window_sec', 60);
    end;
  end;

  if AJson.PathArr('static') <> nil then
  begin
    LArr := AJson.A['static'];
    SetLength(FStatic, LArr.Count);
    for I := 0 to LArr.Count - 1 do
    begin
      LObj := LArr.O[I];
      LSpec := Default(TStaticRouteSpec);
      LSpec.UrlPattern := _Str(LObj, 'url', '/static/:file');
      LSpec.LocalDir := _Str(LObj, 'dir', '');
      LSpec.FileParam := _Str(LObj, 'file_param', 'file');
      LSpec.Precompressed := _Bool(LObj, 'precompressed', False);
      FStatic[I] := LSpec;
    end;
  end;
end;

procedure THttpServerConfig.ApplyTo(const AServer: IHttpServer;
  var AGuard: THttpGuard; var AAccessLog: THttpAccessLog);
var
  LSpec: TStaticRouteSpec;
begin
  if (AServer = nil) then
    raise EHttpConfig.Create('ApplyTo: server is nil');

  AServer.Addr := FAddr;
  AServer.Port := FPort;
  AServer.MaxHeaderSize := FMaxHeaderSize;
  AServer.MaxPostDataSize := FMaxPostDataSize;
  // MaxConnections/RequestReadTimeoutMs 는 TSocketBase/THttpServerBase 의 protected 인스턴스 프로퍼티.
  // 인터페이스에 노출되지 않는 경우 인스턴스 캐스트 필요.
  if (AServer is TSocketBase) then
  begin
    var LBase: TSocketBase := AServer as TSocketBase;
    LBase.MaxConnections := FMaxConnections;
  end;

  // TLS 인증서 (SSL=true 일 때만): 파일 → PEM 문자열 → SetCertificate(string)
  if FSsl and (FCertPemFile <> '') and TFile.Exists(FCertPemFile) then
    AServer.SetCertificate(TFile.ReadAllText(FCertPemFile, TEncoding.ASCII));
  if FSsl and (FKeyPemFile <> '') and TFile.Exists(FKeyPemFile) then
    AServer.SetPrivateKey(TFile.ReadAllText(FKeyPemFile, TEncoding.ASCII));

  // 미들웨어 등록 순서: 보안/관찰성 먼저, 기능 미들웨어 나중에.
  if FMiddleware.SecurityHeaders then
    AServer.Use(THttpMiddleware.SecurityHeaders());
  if FMiddleware.Hsts then
    AServer.Use(THttpMiddleware.Hsts());
  if FMiddleware.NoCache then
    AServer.Use(THttpMiddleware.NoCache());
  if FMiddleware.Cors then
    AServer.Use(THttpMiddleware.Cors());
  if FMiddleware.BodyLimitBytes > 0 then
    AServer.Use(THttpMiddleware.BodyLimit(FMiddleware.BodyLimitBytes));
  if FMiddleware.RateLimitMax > 0 then
    AServer.Use(THttpMiddleware.RateLimit(FMiddleware.RateLimitMax,
      FMiddleware.RateLimitWindowSec));
  if FMiddleware.RequestID then
    AServer.Use(THttpMiddleware.RequestID());
  if FMiddleware.ResponseTime then
    AServer.Use(THttpMiddleware.ResponseTime());
  if FMiddleware.ETag then
    AServer.Use(THttpMiddleware.ETag());

  // Access log
  if (FMiddleware.AccessLogDir <> '') then
  begin
    if (AAccessLog = nil) then
      AAccessLog := THttpAccessLog.Create(FMiddleware.AccessLogDir);
    var LAccessMw := AAccessLog.Middleware();   // 함수 호출 결과(THttpRouterProc)
    AServer.Use(LAccessMw);
  end;

  // Guard(연결 보호기) — server 가 TSocketBase 파생일 때만 attach.
  if (FGuard.MaxPerIp > 0) then
  begin
    if (AGuard = nil) then
      AGuard := THttpGuard.Create;
    AGuard.MaxConnectionsPerIp := FGuard.MaxPerIp;
    if (AServer is TSocketBase) then
      AGuard.AttachTo(AServer as TSocketBase);
  end;

  // 정적 라우트
  for LSpec in FStatic do
  begin
    if (LSpec.LocalDir = '') then Continue;
    if LSpec.Precompressed then
      AServer.Get(LSpec.UrlPattern,
        THttpMiddleware.PrecompressedStatic(LSpec.LocalDir, LSpec.FileParam));
    AServer.Get(LSpec.UrlPattern,
      TNetRouter.Static(LSpec.LocalDir, LSpec.FileParam));
  end;

  // 자동 등록된 모든 모듈 설치
  if FModulesInstallAll then
    THttpModules.InstallAll(AServer);
end;

end.
