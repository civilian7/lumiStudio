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
    var Srv := THttpServer.Create(Cfg.IoThreads);
    Cfg.ApplyTo(Srv, Guard, AccessLog);   // Guard/AccessLog 는 호출자가 보관(서버보다 오래)
    var Tls := Cfg.NewTlsAcceptor;        // ssl 이 아니면 nil. 서버보다 오래 산다
    if Tls <> nil then
      Srv.OnLowerProtocol := Tls.NewProtocol;
    Srv.Start(Cfg.Addr, Cfg.Port);

  io_threads 가 0 이면 프로세스가 나눠 쓰는 스레드 묶음이다. body_limit_bytes 는 본문을 받기 전에 견주는 한도라서
  max_post_data_size 와 합쳐 작은 쪽을 쓴다. static 의 url 은 '/접두/:file'(한 단계)이나 '/접두/*'(하위 폴더까지)이다.

  비고: 파일 시스템 경로의 슬래시는 OS-별 정규화 없이 그대로 사용.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Math,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections,

  Net.Tls,
  Net.Tls.Link,
  Net.Http.Server,
  Net.Http.Files,
  Net.HttpFilters,
  Net.HttpAccessLog,
  Net.HttpGuard,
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
    ///   서버에 설정 적용. 서버를 시작하기 전에 부른다. 주소·포트와 TLS 는 여기서 걸지 않는다(Start, NewTlsAcceptor).
    ///   AGuard 가 nil 이면 자동 생성 후 AGuard 에 반환(호출자가 Free).
    ///   AAccessLog 도 동일(access_log_dir 가 설정된 경우만 생성).
    /// </summary>
    procedure ApplyTo(const AServer: THttpServer;
      var AGuard: THttpGuard;
      var AAccessLog: THttpAccessLog);

    /// <summary>cert_pem_file 과 key_pem_file 로 만든 TLS. 호출자가 Free 한다(서버보다 뒤에). ssl 이 아니면 nil.</summary>
    /// <exception cref="ETlsSettings">인증서나 키를 읽지 못했거나 짝이 아니다.</exception>
    function NewTlsAcceptor: TTlsAcceptor;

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
    /// <summary>최대 동시 연결 수. 0 이면 서버의 기본값.</summary>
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
  Net.Http.Exchange;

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

procedure THttpServerConfig.ApplyTo(const AServer: THttpServer;
  var AGuard: THttpGuard; var AAccessLog: THttpAccessLog);
var
  LSpec: TStaticRouteSpec;
begin
  if (AServer = nil) then
    raise EHttpConfig.Create('ApplyTo: server is nil');

  AServer.Options.MaxHeadBytes := Integer(EnsureRange(FMaxHeaderSize, 1024, MaxInt));
  AServer.Options.MaxBodyBytes := FMaxPostDataSize;
  if (FMiddleware.BodyLimitBytes > 0) and ((FMaxPostDataSize <= 0) or (FMiddleware.BodyLimitBytes < FMaxPostDataSize)) then
    AServer.Options.MaxBodyBytes := FMiddleware.BodyLimitBytes;
  AServer.Options.HeadMs := Integer(EnsureRange(FRequestReadTimeoutMs, 0, MaxInt));
  AServer.Options.BodyMs := AServer.Options.HeadMs;
  if (FMaxConnections > 0) then
    AServer.Options.MaxConnections := FMaxConnections;

  // Access log 가 맨 먼저: 뒤의 미들웨어가 답한 요청(429, 사전 요청의 204)도 남는다.
  if (FMiddleware.AccessLogDir <> '') then
  begin
    if (AAccessLog = nil) then
      AAccessLog := THttpAccessLog.Create(FMiddleware.AccessLogDir);
    AServer.Router.Use(AAccessLog.Middleware());
  end;

  // 미들웨어 등록 순서: 보안/관찰성 먼저, 기능 미들웨어 나중에.
  if FMiddleware.SecurityHeaders then
    AServer.Router.Use(THttpFilters.SecurityHeaders());
  if FMiddleware.Hsts then
    AServer.Router.Use(THttpFilters.Hsts());
  if FMiddleware.NoCache then
    AServer.Router.Use(THttpFilters.NoCache());
  if FMiddleware.Cors then
    AServer.Router.Use(THttpFilters.Cors());
  if FMiddleware.RateLimitMax > 0 then
    AServer.Router.Use(THttpFilters.RateLimit(FMiddleware.RateLimitMax,
      FMiddleware.RateLimitWindowSec));
  if FMiddleware.RequestID then
    AServer.Router.Use(THttpFilters.RequestID());
  if FMiddleware.ResponseTime then
    AServer.Router.Use(THttpFilters.ResponseTime());
  if FMiddleware.ETag then
    AServer.Router.Use(THttpFilters.ETag());

  // Guard(연결 보호기)
  if (FGuard.MaxPerIp > 0) then
  begin
    if (AGuard = nil) then
      AGuard := THttpGuard.Create;
    AGuard.MaxConnectionsPerIp := FGuard.MaxPerIp;
    AGuard.AttachTo(AServer);
  end;

  // 정적 라우트
  for LSpec in FStatic do
  begin
    if (LSpec.LocalDir = '') then Continue;
    { 접두: 파일 이름이 들어갈 마지막 조각의 앞까지 }
    var LSlash := LSpec.UrlPattern.LastIndexOf('/');
    var LPrefix := LSpec.UrlPattern.Substring(0, Max(LSlash, 0));
    var LRest := LSpec.UrlPattern.Substring(LSlash + 1);
    if (LSlash < 0) or LPrefix.Contains(':') or ((LRest <> '*') and (LRest <> ':' + LSpec.FileParam)
      and (LRest <> ':' + LSpec.FileParam + '(*)')) then
      raise EHttpConfig.CreateFmt('static: "%s" does not end in "/:%s" or "/*"', [LSpec.UrlPattern, LSpec.FileParam]);

    if LSpec.Precompressed then
      AServer.Router.Get(LSpec.UrlPattern, THttpFilters.PrecompressedStatic(LPrefix, LSpec.LocalDir));
    AServer.Router.Get(LSpec.UrlPattern, StaticFolder(LPrefix, LSpec.LocalDir));
  end;

  // 자동 등록된 모든 모듈 설치
  if FModulesInstallAll then
    THttpModules.InstallAll(AServer);
end;

function THttpServerConfig.NewTlsAcceptor: TTlsAcceptor;
begin
  if not FSsl then
    Exit(nil);

  var LOptions := TTlsServerOptions.Create;
  try
    LOptions.Identity := TTlsIdentity.FromFiles(FCertPemFile, FKeyPemFile);
    Result := TTlsAcceptor.Create(TTlsServerSettings.Create(LOptions));
  finally
    LOptions.Free;
  end;
end;

end.
