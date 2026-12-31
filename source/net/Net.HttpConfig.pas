{******************************************************************************}
{                                                                              }
{       HTTP server configuration file bootstrap (JSON)                                   }
{                                                                              }
{******************************************************************************}
unit Net.HttpConfig;

(*
  Configures an HTTP server in one go from a JSON configuration file.

  Schema (all fields optional):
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

  Usage:
    var Cfg := THttpServerConfig.LoadFromFile('config.json');
    var Srv := THttpServer.Create(Cfg.IoThreads);
    Cfg.ApplyTo(Srv, Guard, AccessLog);   // the caller keeps Guard/AccessLog (longer than the server)
    var Tls := Cfg.NewTlsAcceptor;        // nil unless ssl. Outlives the server
    if Tls <> nil then
      Srv.OnLowerProtocol := Tls.NewProtocol;
    Srv.Start(Cfg.Addr, Cfg.Port);

  If io_threads is 0, it is the thread pool the process shares. body_limit_bytes is a limit compared before the body is
  received, so it is combined with max_post_data_size and the smaller one is used. The url of static is
  '/prefix/:file' (one level) or '/prefix/*' (including subfolders).

  Note: slashes of file system paths are used as is, without OS-specific normalization.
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
  /// <summary>Exception raised when loading the configuration fails.</summary>
  EHttpConfig = class(Exception);

  /// <summary>Configuration of one static file route.</summary>
  TStaticRouteSpec = record
    UrlPattern: string;          // e.g. '/static/:file'
    LocalDir: string;
    FileParam: string;           // Wildcard parameter name (default 'file')
    Precompressed: Boolean;      // Use the .br/.gz fallback
  end;

  /// <summary>Default middleware configuration values.</summary>
  TMiddlewareSpec = record
    Cors: Boolean;
    SecurityHeaders: Boolean;
    Hsts: Boolean;
    NoCache: Boolean;
    AccessLogDir: string;
    BodyLimitBytes: Int64;       // 0=disabled
    RateLimitMax: Integer;       // 0=disabled
    RateLimitWindowSec: Integer;
    ETag: Boolean;
    ResponseTime: Boolean;
    RequestID: Boolean;
  end;

  /// <summary>Connection guard settings.</summary>
  TGuardSpec = record
    MaxPerIp: Integer;           // 0=disabled
  end;

  /// <summary>HTTP server settings. Read from JSON and applied to a server.</summary>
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
    /// <summary>Loads from a JSON string.</summary>
    class function LoadFromJson(const AJsonText: string): THttpServerConfig; static;
    /// <summary>Loads from a file (UTF-8).</summary>
    class function LoadFromFile(const APath: string): THttpServerConfig; static;

    /// <summary>
    ///   Applies the settings to a server. Call before starting the server. Address, port and TLS are not set here
    ///   (Start, NewTlsAcceptor). If AGuard is nil, one is created and returned in AGuard (the caller frees it). Same
    ///   for AAccessLog (created only when access_log_dir is set).
    /// </summary>
    procedure ApplyTo(const AServer: THttpServer;
      var AGuard: THttpGuard;
      var AAccessLog: THttpAccessLog);

    /// <summary>TLS built from cert_pem_file and key_pem_file. The caller frees it (after the server). nil unless ssl.</summary>
    /// <exception cref="ETlsSettings">The certificate or key could not be read, or they do not match.</exception>
    function NewTlsAcceptor: TTlsAcceptor;

    // Read-only properties
    /// <summary>Bind address. Default 0.0.0.0.</summary>
    property Addr: string read FAddr;
    /// <summary>Listen port. Default 8080.</summary>
    property Port: Word read FPort;
    /// <summary>Whether TLS is used.</summary>
    property Ssl: Boolean read FSsl;
    /// <summary>Path of the certificate PEM file.</summary>
    property CertPemFile: string read FCertPemFile;
    /// <summary>Path of the private key PEM file.</summary>
    property KeyPemFile: string read FKeyPemFile;
    /// <summary>Maximum number of concurrent connections. 0 means the server's default.</summary>
    property MaxConnections: Integer read FMaxConnections;
    /// <summary>Maximum request header size (bytes). Default 1MB.</summary>
    property MaxHeaderSize: Int64 read FMaxHeaderSize;
    /// <summary>Maximum request body size (bytes). Default 64MB.</summary>
    property MaxPostDataSize: Int64 read FMaxPostDataSize;
    /// <summary>Request read time limit (milliseconds). Default 30000.</summary>
    property RequestReadTimeoutMs: Int64 read FRequestReadTimeoutMs;
    /// <summary>Number of I/O threads.</summary>
    property IoThreads: Integer read FIoThreads;
    /// <summary>Connection guard settings.</summary>
    property Guard: TGuardSpec read FGuard;
    /// <summary>Default middleware settings.</summary>
    property Middleware: TMiddlewareSpec read FMiddleware;
    /// <summary>List of static file routes.</summary>
    property StaticRoutes: TArray<TStaticRouteSpec> read FStatic;
    /// <summary>If True, installs all registered modules on the server.</summary>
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
