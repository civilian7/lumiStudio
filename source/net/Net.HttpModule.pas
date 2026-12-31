unit Net.HttpModule;

{
  HTTP module system: packages routers/middleware as "self-contained installation units (IHttpModule)" which register
  themselves in the THttpModules registry (unit initialization), so features can be extended without modifying app
  code.

  - A module registers its own routes/middleware inside IHttpModule.Install(server).
  - Each feature unit registers itself in initialization with THttpModules.RegisterModule(factory).
  - The app calls THttpModules.InstallAll(server) once, and every registered module is installed in Priority order.
    (Adding a feature = adding its unit to uses, no app code)

  The registry follows the self-registration pattern of THttpContentCodecs in Net.HttpCompress.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Generics.Defaults,

  Net.Http.Exchange,
  Net.Http.Server,
  Net.Http.Files,
  Net.HttpFilters,
  Net.HttpAuth;
{$ENDREGION}

type
  /// <summary>
  ///   HTTP module: bundles routes/middleware into one unit that installs itself on a server.
  /// </summary>
  IHttpModule = interface
  ['{4B0E6D9C-6E2A-4E2D-9B7A-2C9F1B6A3D55}']
    /// <summary>Module name. The default implementation is the class name.</summary>
    function  GetName: string;
    /// <summary>Installation order. Smaller installs first (default 100).</summary>
    function  GetPriority: Integer;
    /// <summary>Installs this module's routes and middleware on the server.</summary>
    procedure Install(const AServer: THttpServer);

    /// <summary>Module name (for diagnostics/enumeration)</summary>
    property Name: string read GetName;
    /// <summary>Installation order. Smaller installs first (affects middleware execution order).</summary>
    property Priority: Integer read GetPriority;
  end;

  /// <summary>Factory that creates a module instance (used for self-registration in the registry).</summary>
  THttpModuleFactory = reference to function: IHttpModule;

  /// <summary>
  ///   Convenience base class for modules. Provides Name/Priority defaults; only Install needs implementing.
  /// </summary>
  THttpModule = class abstract(TInterfacedObject, IHttpModule)
  protected
    function  GetName: string; virtual;
    function  GetPriority: Integer; virtual;
    procedure Install(const AServer: THttpServer); virtual; abstract;
  end;

  /// <summary>
  ///   General adapter that wraps a middleware lambda (THttpHandler) as a module.
  /// </summary>
  TMiddlewareModule = class(THttpModule)
  private
    FName: string;
    FPriority: Integer;
    FPath: string;
    FProc: THttpHandler;
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  public
    /// <summary>Creates a middleware module</summary>
    /// <param name="AName">Module name</param>
    /// <param name="APriority">Installation order (smaller first)</param>
    /// <param name="APath">Path to apply to. All paths if an empty string (Use(proc))</param>
    /// <param name="AProc">Middleware lambda</param>
    constructor Create(const AName: string; const APriority: Integer; const APath: string; const AProc: THttpHandler);
  end;

  /// <summary>
  ///   General adapter that wraps a router lambda as a module.
  /// </summary>
  TRouteModule = class(THttpModule)
  private
    FName: string;
    FPriority: Integer;
    FMethod: string;
    FPath: string;
    FProc: THttpHandler;
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  public
    /// <summary>Creates a router module</summary>
    /// <param name="AName">Module name</param>
    /// <param name="APriority">Installation order</param>
    /// <param name="AMethod">Request method (GET/POST/* etc.)</param>
    /// <param name="APath">Request path</param>
    /// <param name="AProc">Router lambda</param>
    constructor Create(const AName: string; const APriority: Integer; const AMethod, APath: string; const AProc: THttpHandler);
  end;

  /// <summary>
  ///   Static file module (ServeFolder of Net.Http.Files expressed as a module).
  /// </summary>
  TStaticModule = class(THttpModule)
  private
    FName: string;
    FPriority: Integer;
    FUrlPath: string;
    FLocalDir: string;
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  public
    /// <summary>Creates a static file module</summary>
    /// <param name="AUrlPath">Request path</param>
    /// <param name="ALocalDir">Local static directory</param>
    /// <param name="APriority">Installation order (default: a large value, since static usually goes last)</param>
    constructor Create(const AUrlPath, ALocalDir: string; const APriority: Integer = 1000);
  end;

  /// <summary>
  ///   HTTP module registry. Modules register themselves and are installed on a server together.
  /// </summary>
  THttpModules = class
  strict private
    class var FFactories: TList<THttpModuleFactory>;
    class var FLock: TCriticalSection;
    /// Routers (keyed by Pointer) on which InstallAll has already been called, to guarantee idempotence.
    class var FInstalledRouters: TList<Pointer>;
    class constructor Create;
    class destructor Destroy;
  private
    class procedure Forget(ARouter: Pointer); static;
  public
    /// <summary>Registers a module factory in the registry (usually called in unit initialization).</summary>
    class procedure RegisterModule(const AFactory: THttpModuleFactory); static;
    /// <summary>Installs all registered modules on the server in Priority order.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>Number of registered module factories.</summary>
    class function Count: Integer; static;
    /// <summary>Clears all registrations (mainly for tests).</summary>
    class procedure Clear; static;
  end;

/// <summary>Helper that installs a single module on a server (in place of Server.Use(module)).</summary>
procedure InstallModule(const AServer: THttpServer; const AModule: IHttpModule);

{$REGION '빌트인 모듈 팩토리'}
/// <summary>CORS middleware module</summary>
function CorsModule(const APriority: Integer = 10): IHttpModule;
/// <summary>HSTS middleware module</summary>
function HstsModule(const APriority: Integer = 20): IHttpModule;
/// <summary>Cache-disabling middleware module</summary>
function NoCacheModule(const APriority: Integer = 30): IHttpModule;
/// <summary>HTTP Basic authentication middleware module</summary>
function BasicAuthModule(const APath: string; const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''; const APriority: Integer = 5): IHttpModule;
/// <summary>Common security header middleware module</summary>
function SecurityHeadersModule(const APriority: Integer = 25): IHttpModule;
/// <summary>Static file module</summary>
function StaticModule(const AUrlPath, ALocalDir: string; const APriority: Integer = 1000): IHttpModule;
{$ENDREGION}

implementation

{ THttpModule }

function THttpModule.GetName: string;
begin
  Result := ClassName;
end;

function THttpModule.GetPriority: Integer;
begin
  Result := 100;
end;

{ TMiddlewareModule }

constructor TMiddlewareModule.Create(const AName: string; const APriority: Integer; const APath: string; const AProc: THttpHandler);
begin
  inherited Create;

  FName := AName;
  FPriority := APriority;
  FPath := APath;
  FProc := AProc;
end;

function TMiddlewareModule.GetName: string;
begin
  Result := FName;
end;

function TMiddlewareModule.GetPriority: Integer;
begin
  Result := FPriority;
end;

procedure TMiddlewareModule.Install(const AServer: THttpServer);
begin
  if (FPath = '') then
    AServer.Router.Use(FProc)
  else
    AServer.Router.Use(FPath, FProc);
end;

{ TRouteModule }

constructor TRouteModule.Create(const AName: string; const APriority: Integer;
  const AMethod, APath: string; const AProc: THttpHandler);
begin
  inherited Create;

  FName := AName;
  FPriority := APriority;
  FMethod := AMethod;
  FPath := APath;
  FProc := AProc;
end;

function TRouteModule.GetName: string;
begin
  Result := FName;
end;

function TRouteModule.GetPriority: Integer;
begin
  Result := FPriority;
end;

procedure TRouteModule.Install(const AServer: THttpServer);
begin
  AServer.Router.Add(FMethod, FPath, FProc);
end;

{ TStaticModule }

constructor TStaticModule.Create(const AUrlPath, ALocalDir: string; const APriority: Integer);
begin
  inherited Create;

  FName := 'Static(' + AUrlPath + ')';
  FPriority := APriority;
  FUrlPath := AUrlPath;
  FLocalDir := ALocalDir;
end;

function TStaticModule.GetName: string;
begin
  Result := FName;
end;

function TStaticModule.GetPriority: Integer;
begin
  Result := FPriority;
end;

procedure TStaticModule.Install(const AServer: THttpServer);
begin
  ServeFolder(AServer.Router, FUrlPath, FLocalDir);
end;

type
  /// <summary>라우터에 걸려 그 라우터와 함께 사라지는 표식.</summary>
  /// <remarks>주의: 서버를 해제하면 같은 주소에 새 서버가 생길 수 있다. 표식이 목록에서 지우지 않으면 새 서버는 「이미 설치했다」로
  ///   보여 모듈 없이 돈다.</remarks>
  TInstalledMark = class(TInterfacedObject)
  strict private
    FRouter: Pointer;
  public
    constructor Create(ARouter: Pointer);
    destructor Destroy; override;
  end;

constructor TInstalledMark.Create(ARouter: Pointer);
begin
  inherited Create;
  FRouter := ARouter;
end;

destructor TInstalledMark.Destroy;
begin
  THttpModules.Forget(FRouter);
  inherited;
end;

{ THttpModules }

class constructor THttpModules.Create;
begin
  FFactories := TList<THttpModuleFactory>.Create;
  FInstalledRouters := TList<Pointer>.Create;
  FLock := TCriticalSection.Create;
end;

class destructor THttpModules.Destroy;
begin
  FreeAndNil(FFactories);
  FreeAndNil(FInstalledRouters);
  FreeAndNil(FLock);
end;

class procedure THttpModules.Forget(ARouter: Pointer);
begin
  { 프로그램이 끝날 때는 서버가 더 늦게 사라질 수 있다 }
  if FLock = nil then
    Exit;

  FLock.Enter;
  try
    FInstalledRouters.Remove(ARouter);
  finally
    FLock.Leave;
  end;
end;

class procedure THttpModules.RegisterModule(const AFactory: THttpModuleFactory);
begin
  if not Assigned(AFactory) then Exit;

  FLock.Enter;
  try
    FFactories.Add(AFactory);
  finally
    FLock.Leave;
  end;
end;

class procedure THttpModules.InstallAll(const AServer: THttpServer);
var
  LModules: TList<IHttpModule>;
  LFactory: THttpModuleFactory;
  LModule: IHttpModule;
  LRouterKey: Pointer;
begin
  if (AServer = nil) then
    Exit;

  LRouterKey := Pointer(AServer.Router);

  // 스냅샷(팩토리 호출은 락 밖에서) + 멱등성 가드: 같은 서버에 두 번 InstallAll 호출 시
  // 미들웨어 중복 등록(응답 헤더 중복/2번 실행) 차단.
  var LFactories: TArray<THttpModuleFactory>;
  FLock.Enter;
  try
    if FInstalledRouters.IndexOf(LRouterKey) >= 0 then
      Exit;

    FInstalledRouters.Add(LRouterKey);
    LFactories := FFactories.ToArray;
  finally
    FLock.Leave;
  end;

  var LMark: IInterface := TInstalledMark.Create(LRouterKey);
  AServer.Router.Use(
    procedure(AContext: THttpContext)
    begin
      { 하는 일은 없다. LMark 를 라우터가 있는 동안 쥐고 있을 뿐이다 }
      if LMark = nil then
        Exit;
    end);

  LModules := TList<IHttpModule>.Create;
  try
    for LFactory in LFactories do
    begin
      LModule := LFactory();
      if Assigned(LModule) then
        LModules.Add(LModule);
    end;

    // Priority 오름차순 정렬 후 설치(미들웨어 실행 순서 결정성 확보)
    LModules.Sort(TComparer<IHttpModule>.Construct(
      function(const L, R: IHttpModule): Integer
      begin
        Result := L.Priority - R.Priority;
      end)
    );

    for LModule in LModules do
      LModule.Install(AServer);
  finally
    LModules.Free;
  end;
end;

class function THttpModules.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FFactories.Count;
  finally
    FLock.Leave;
  end;
end;

class procedure THttpModules.Clear;
begin
  FLock.Enter;
  try
    FFactories.Clear;
  finally
    FLock.Leave;
  end;
end;

{ 헬퍼/팩토리 }

procedure InstallModule(const AServer: THttpServer; const AModule: IHttpModule);
begin
  if Assigned(AModule) then
    AModule.Install(AServer);
end;

function CorsModule(const APriority: Integer): IHttpModule;
begin
  Result := TMiddlewareModule.Create('CORS', APriority, '', THttpFilters.Cors());
end;

function HstsModule(const APriority: Integer): IHttpModule;
begin
  Result := TMiddlewareModule.Create('HSTS', APriority, '', THttpFilters.Hsts());
end;

function NoCacheModule(const APriority: Integer): IHttpModule;
begin
  Result := TMiddlewareModule.Create('NoCache', APriority, '', THttpFilters.NoCache());
end;

function BasicAuthModule(const APath: string; const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string; const APriority: Integer): IHttpModule;
begin
  Result := TMiddlewareModule.Create('BasicAuth', APriority, APath, THttpAuth.Basic(AAuthGetPasswordProc, ARealm));
end;

function SecurityHeadersModule(const APriority: Integer): IHttpModule;
begin
  Result := TMiddlewareModule.Create('SecurityHeaders', APriority, '', THttpFilters.SecurityHeaders());
end;

function StaticModule(const AUrlPath, ALocalDir: string; const APriority: Integer): IHttpModule;
begin
  Result := TStaticModule.Create(AUrlPath, ALocalDir, APriority);
end;

end.
