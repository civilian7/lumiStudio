unit Net.WebSocketModule;

{
  WebSocket module system (symmetric to the HTTP modules Net.HttpModule).

  - A module registers its own WebSocket routes inside IWebSocketModule.Install(server). WebSocket is one route of the
    HTTP server (Net.WebSocket.Server): it uses the same port, middleware and TLS.
  - Self-registration in the TWebSocketModules registry in unit initialization → the app is done with one call of
    TWebSocketModules.InstallAll(server) (no individual wiring).
  - The module that attaches handlers to one path is TWsEndpointModule. To also set accepted Origins, limits and
    subprotocols, use the WebSocketEndpoint that takes a TWebSocketSetup.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Generics.Defaults,

  Net.Http.Server,
  Net.WebSocket.Links,
  Net.WebSocket.Server;
{$ENDREGION}

type
  /// <summary>
  ///   WebSocket module: installs a set of WS handlers on a server by itself.
  /// </summary>
  IWebSocketModule = interface
  ['{8C3D1F2A-7B6E-4A1C-9D5E-1F2A3B4C5D6E}']
    /// <summary>Module name. The default implementation is the class name.</summary>
    function  GetName: string;
    /// <summary>Installation order. Smaller installs first (default 100).</summary>
    function  GetPriority: Integer;
    /// <summary>Installs this module's WS handlers on the server.</summary>
    procedure Install(const AServer: THttpServer);

    /// <summary>Module name (for diagnostics/enumeration)</summary>
    property Name: string read GetName;
    /// <summary>Installation order. Smaller installs first.</summary>
    property Priority: Integer read GetPriority;
  end;

  /// <summary>Factory that creates a WS module instance (used for self-registration in the registry).</summary>
  TWebSocketModuleFactory = reference to function: IWebSocketModule;

  /// <summary>Convenience base for WS modules. Provides Name/Priority defaults; only Install is implemented.</summary>
  TWebSocketModule = class abstract(TInterfacedObject, IWebSocketModule)
  protected
    function  GetName: string; virtual;
    function  GetPriority: Integer; virtual;
    procedure Install(const AServer: THttpServer); virtual; abstract;
  end;

  /// <summary>
  ///   WebSocket endpoint module of one path. If two are attached to the same path, the one installed first receives.
  /// </summary>
  TWsEndpointModule = class(TWebSocketModule)
  private
    FName: string;
    FPriority: Integer;
    FPath: string;
    FSetup: TWebSocketSetup;
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  public
    /// <summary>Creates a path-scoped endpoint module</summary>
    /// <param name="APath">Handshake path. A router pattern (Net.Http.Router)</param>
    /// <param name="AOnMessage">Message received callback</param>
    /// <param name="AOnOpen">Connection callback (optional)</param>
    /// <param name="AOnClose">Close callback (optional)</param>
    /// <param name="APriority">Installation order</param>
    constructor Create(const APath: string; const AOnMessage: TWebSocketMessageEvent;
      const AOnOpen: TWebSocketEvent = nil; const AOnClose: TWebSocketEndEvent = nil;
      const APriority: Integer = 100); overload;
    /// <summary>Sets even the accepted Origins, limits, subprotocols and accept hook.</summary>
    constructor Create(const APath: string; const ASetup: TWebSocketSetup; const APriority: Integer = 100); overload;
  end;

  /// <summary>
  ///   WebSocket module registry. Modules register themselves and are installed on a server together.
  /// </summary>
  TWebSocketModules = class
  strict private
    class var FFactories: TList<TWebSocketModuleFactory>;
    class var FLock: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Registers a module factory (usually called in unit initialization).</summary>
    class procedure RegisterModule(const AFactory: TWebSocketModuleFactory); static;
    /// <summary>Installs all registered modules on the server in Priority order.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>Number of registered module factories.</summary>
    class function Count: Integer; static;
    /// <summary>Clears all registrations (mainly for tests).</summary>
    class procedure Clear; static;
  end;

/// <summary>Helper that installs a single WS module on a server.</summary>
procedure InstallWsModule(const AServer: THttpServer; const AModule: IWebSocketModule);

/// <summary>Factory of a path-scoped WebSocket endpoint module.</summary>
function WebSocketEndpoint(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent = nil; const AOnClose: TWebSocketEndEvent = nil;
  const APriority: Integer = 100): IWebSocketModule; overload;
/// <summary>Module of an endpoint with accepted Origins, limits, subprotocols and accept hook set.</summary>
function WebSocketEndpoint(const APath: string; const ASetup: TWebSocketSetup;
  const APriority: Integer = 100): IWebSocketModule; overload;

implementation

{ TWebSocketModule }

function TWebSocketModule.GetName: string;
begin
  Result := ClassName;
end;

function TWebSocketModule.GetPriority: Integer;
begin
  Result := 100;
end;

{ TWsEndpointModule }

constructor TWsEndpointModule.Create(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent; const AOnClose: TWebSocketEndEvent; const APriority: Integer);
begin
  var Setup := TWebSocketSetup.Default;
  Setup.Handlers.OnOpened := AOnOpen;
  Setup.Handlers.OnMessage := AOnMessage;
  Setup.Handlers.OnClosed := AOnClose;
  Create(APath, Setup, APriority);
end;

constructor TWsEndpointModule.Create(const APath: string; const ASetup: TWebSocketSetup; const APriority: Integer);
begin
  inherited Create;
  FName := 'WsEndpoint(' + APath + ')';
  FPriority := APriority;
  FPath := APath;
  FSetup := ASetup;
end;

function TWsEndpointModule.GetName: string;
begin
  Result := FName;
end;

function TWsEndpointModule.GetPriority: Integer;
begin
  Result := FPriority;
end;

procedure TWsEndpointModule.Install(const AServer: THttpServer);
begin
  // 라우트가 설정의 사본을 가지므로 모듈이 없어져도 된다.
  AServer.Router.Get(FPath, WebSocketRoute(FSetup));
end;

{ TWebSocketModules }

class constructor TWebSocketModules.Create;
begin
  FFactories := TList<TWebSocketModuleFactory>.Create;
  FLock := TCriticalSection.Create;
end;

class destructor TWebSocketModules.Destroy;
begin
  FreeAndNil(FFactories);
  FreeAndNil(FLock);
end;

class procedure TWebSocketModules.RegisterModule(const AFactory: TWebSocketModuleFactory);
begin
  if not Assigned(AFactory) then Exit;

  FLock.Enter;
  try
    FFactories.Add(AFactory);
  finally
    FLock.Leave;
  end;
end;

class procedure TWebSocketModules.InstallAll(const AServer: THttpServer);
var
  LFactories: TArray<TWebSocketModuleFactory>;
  LModules: TList<IWebSocketModule>;
  LFactory: TWebSocketModuleFactory;
  LModule: IWebSocketModule;
begin
  FLock.Enter;
  try
    LFactories := FFactories.ToArray;
  finally
    FLock.Leave;
  end;

  LModules := TList<IWebSocketModule>.Create;
  try
    for LFactory in LFactories do
    begin
      LModule := LFactory();
      if Assigned(LModule) then
        LModules.Add(LModule);
    end;

    LModules.Sort(TComparer<IWebSocketModule>.Construct(
      function(const L, R: IWebSocketModule): Integer
      begin
        Result := L.Priority - R.Priority;
      end));

    for LModule in LModules do
      LModule.Install(AServer);
  finally
    LModules.Free;
  end;
end;

class function TWebSocketModules.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FFactories.Count;
  finally
    FLock.Leave;
  end;
end;

class procedure TWebSocketModules.Clear;
begin
  FLock.Enter;
  try
    FFactories.Clear;
  finally
    FLock.Leave;
  end;
end;

{ 헬퍼/팩토리 }

procedure InstallWsModule(const AServer: THttpServer; const AModule: IWebSocketModule);
begin
  if Assigned(AModule) then
    AModule.Install(AServer);
end;

function WebSocketEndpoint(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent; const AOnClose: TWebSocketEndEvent;
  const APriority: Integer): IWebSocketModule;
begin
  Result := TWsEndpointModule.Create(APath, AOnMessage, AOnOpen, AOnClose, APriority);
end;

function WebSocketEndpoint(const APath: string; const ASetup: TWebSocketSetup;
  const APriority: Integer): IWebSocketModule;
begin
  Result := TWsEndpointModule.Create(APath, ASetup, APriority);
end;

end.
