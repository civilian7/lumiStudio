unit Net.HttpController;

{
  Attribute-based controllers: put [HttpGet('/path')] and the like on methods, and an RTTI scan maps the routes
  automatically. A controller class registers itself in the unit initialization with
  THttpControllers.RegisterController(TMyController).

  Controller action signature (fixed):
    procedure ActionName(AContext: THttpContext);

  Example:
    type
      [HttpController('/api')]
      TUserController = class(THttpController)
        [HttpGet('/users/:id')]
        procedure GetUser(AContext: THttpContext);
      end;
    ...
    initialization
      THttpControllers.RegisterController(TUserController);

  Controllers are connected to the Net.HttpModule registry as a bridge module, so an app that only calls
  THttpModules.InstallAll(server) installs the controllers too.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.SyncObjs,
  System.Generics.Collections,

  Net.Http.Exchange,
  Net.Http.Server,
  Net.HttpModule;
{$ENDREGION}

type
  /// <summary>
  ///   Class-level route prefix. Put in front of every action path of the controller.
  /// </summary>
  HttpControllerAttribute = class(TCustomAttribute)
  private
    FPath: string;
  public
    constructor Create(const APath: string);
    /// <summary>Class-level route prefix.</summary>
    property Path: string read FPath;
  end;

  /// <summary>
  ///   Base of the attributes that give an action method a route (method + path).
  /// </summary>
  HttpMethodAttribute = class(TCustomAttribute)
  private
    FMethod: string;
    FPath: string;
  public
    constructor Create(const AMethod, APath: string);
    /// <summary>HTTP method name (e.g. GET).</summary>
    property Method: string read FMethod;
    /// <summary>Action path. Combined with the class prefix to form the full path.</summary>
    property Path: string read FPath;
  end;

  /// <summary>GET route attribute. The method is fixed to GET.</summary>
  HttpGetAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>POST route attribute. The method is fixed to POST.</summary>
  HttpPostAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>PUT route attribute. The method is fixed to PUT.</summary>
  HttpPutAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>DELETE route attribute. The method is fixed to DELETE.</summary>
  HttpDeleteAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>PATCH route attribute. The method is fixed to PATCH.</summary>
  HttpPatchAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>Route with an arbitrary method/path. E.g. [HttpRoute('GET', '/x')]</summary>
  HttpRouteAttribute = class(HttpMethodAttribute);

  /// <summary>Controller base class. A virtual constructor supports RTTI instantiation.</summary>
  THttpController = class
  public
    constructor Create; virtual;
  end;
  /// <summary>Metaclass type referring to classes derived from THttpController.</summary>
  THttpControllerClass = class of THttpController;

  /// <summary>
  ///   Controller registry. Controller classes register themselves and routes are mapped by RTTI.
  /// </summary>
  THttpControllers = class
  strict private
    class var FClasses: TList<THttpControllerClass>;
    class var FInstances: TObjectList<TObject>;
    class var FCtx: TRttiContext;
    class var FLock: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
    class function CombinePath(const APrefix, APath: string): string; static;
    class function MakeHandler(const AInstance: TObject;
      const AMethod: TRttiMethod): THttpHandler; static;
  public
    /// <summary>Registers a controller class (usually called in unit initialization).</summary>
    class procedure RegisterController(const AClass: THttpControllerClass); static;
    /// <summary>Scans the actions of all registered controllers by RTTI and registers them as routes on the server.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>Number of registered controller classes.</summary>
    class function Count: Integer; static;
    /// <summary>Snapshot of the registered controller classes (for RTTI scans such as OpenAPI).</summary>
    class function RegisteredClasses: TArray<THttpControllerClass>; static;
    /// <summary>Clears all registrations (mainly for tests).</summary>
    class procedure Clear; static;
  end;

implementation

{ HttpControllerAttribute }

constructor HttpControllerAttribute.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
end;

{ HttpMethodAttribute }

constructor HttpMethodAttribute.Create(const AMethod, APath: string);
begin
  inherited Create;
  FMethod := AMethod;
  FPath := APath;
end;

{ Http*Attribute }

constructor HttpGetAttribute.Create(const APath: string);
begin
  inherited Create('GET', APath);
end;

constructor HttpPostAttribute.Create(const APath: string);
begin
  inherited Create('POST', APath);
end;

constructor HttpPutAttribute.Create(const APath: string);
begin
  inherited Create('PUT', APath);
end;

constructor HttpDeleteAttribute.Create(const APath: string);
begin
  inherited Create('DELETE', APath);
end;

constructor HttpPatchAttribute.Create(const APath: string);
begin
  inherited Create('PATCH', APath);
end;

{ THttpController }

constructor THttpController.Create;
begin
  inherited Create;
end;

{ TControllersModule — 모듈 레지스트리와 컨트롤러를 잇는 브리지 }

type
  TControllersModule = class(THttpModule)
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  end;

function TControllersModule.GetName: string;
begin
  Result := 'Controllers';
end;

function TControllersModule.GetPriority: Integer;
begin
  // 미들웨어(작은 값) 다음, 정적(큰 값) 이전에 라우트 등록
  Result := 500;
end;

procedure TControllersModule.Install(const AServer: THttpServer);
begin
  THttpControllers.InstallAll(AServer);
end;

{ THttpControllers }

type
  // 컨트롤러 액션의 고정 시그니처. RTTI 로 찾은 메서드를 이 타입의 메서드 포인터로
  // 바인딩해 요청당 직접 호출한다(TRttiMethod.Invoke / TValue 마샬링 제거).
  THttpControllerAction = procedure(AContext: THttpContext) of object;

class constructor THttpControllers.Create;
begin
  FClasses := TList<THttpControllerClass>.Create;
  FInstances := TObjectList<TObject>.Create(True);
  FCtx := TRttiContext.Create;
  FLock := TCriticalSection.Create;
end;

class destructor THttpControllers.Destroy;
begin
  FreeAndNil(FClasses);
  FreeAndNil(FInstances);
  FCtx.Free;
  FreeAndNil(FLock);
end;

class function THttpControllers.CombinePath(const APrefix, APath: string): string;
begin
  if (APrefix = '') then
    Exit(APath);
  if (APath = '') then
    Exit(APrefix);

  if APrefix.EndsWith('/') and APath.StartsWith('/') then
    Result := APrefix + APath.Substring(1)
  else if (not APrefix.EndsWith('/')) and (not APath.StartsWith('/')) then
    Result := APrefix + '/' + APath
  else
    Result := APrefix + APath;
end;

{ 다른 모양의 메서드를 메서드 포인터로 부르면 스택이 깨진다: 등록할 때 막는다. }
function IsActionShape(AMethod: TRttiMethod): Boolean;
begin
  var LParameters := AMethod.GetParameters;
  Result := (Length(LParameters) = 1) and (LParameters[0].ParamType <> nil)
    and (LParameters[0].ParamType.Handle = TypeInfo(THttpContext))
    and (LParameters[0].Flags * [pfVar, pfOut] = []);
end;

class function THttpControllers.MakeHandler(const AInstance: TObject;
  const AMethod: TRttiMethod): THttpHandler;
var
  LBinding: TMethod;
  LAction: THttpControllerAction;
begin
  // RTTI 는 발견(스캔)에만 쓰고, 디스패치는 메서드 포인터 직접 호출로 1회 바인딩한다.
  // 요청당 TRttiMethod.Invoke(TValue 마샬링/힙 할당)를 제거 → 람다와 동일 속도.
  // (비가상 public 액션 기준. AInstance/LAction 을 지역으로 캡처해 루프 변수 캡처 회피)
  LBinding.Data := AInstance;
  LBinding.Code := AMethod.CodeAddress;
  LAction := THttpControllerAction(LBinding);

  Result :=
    procedure(AContext: THttpContext)
    begin
      LAction(AContext);
    end;
end;

class procedure THttpControllers.RegisterController(const AClass: THttpControllerClass);
begin
  if (AClass = nil) then Exit;

  FLock.Enter;
  try
    if (FClasses.IndexOf(AClass) < 0) then
      FClasses.Add(AClass);
  finally
    FLock.Leave;
  end;
end;

class procedure THttpControllers.InstallAll(const AServer: THttpServer);
var
  LClasses: TArray<THttpControllerClass>;
  LClass: THttpControllerClass;
  LType: TRttiType;
  LAttr: TCustomAttribute;
  LMethod: TRttiMethod;
  LPrefix: string;
  LFullPath: string;
  LInstance: TObject;
begin
  FLock.Enter;
  try
    LClasses := FClasses.ToArray;
  finally
    FLock.Leave;
  end;

  for LClass in LClasses do
  begin
    LType := FCtx.GetType(LClass);

    // 클래스 레벨 접두어
    LPrefix := '';
    for LAttr in LType.GetAttributes do
      if (LAttr is HttpControllerAttribute) then
        LPrefix := HttpControllerAttribute(LAttr).Path;

    // 컨트롤러 인스턴스 1개 생성(요청 간 공유 → 액션은 무상태/스레드안전이어야 함)
    LInstance := LClass.Create;
    FLock.Enter;
    try
      FInstances.Add(LInstance);
    finally
      FLock.Leave;
    end;

    // 액션 메서드 스캔
    for LMethod in LType.GetMethods do
    begin
      for LAttr in LMethod.GetAttributes do
      begin
        if (LAttr is HttpMethodAttribute) then
        begin
          if not IsActionShape(LMethod) then
            raise Exception.CreateFmt(
              '컨트롤러 액션 %s.%s 시그니처가 (AContext: THttpContext) 가 아닙니다',
              [LClass.ClassName, LMethod.Name]);

          LFullPath := CombinePath(LPrefix, HttpMethodAttribute(LAttr).Path);
          AServer.Router.Add(HttpMethodAttribute(LAttr).Method, LFullPath,
            MakeHandler(LInstance, LMethod));
        end;
      end;
    end;
  end;
end;

class function THttpControllers.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FClasses.Count;
  finally
    FLock.Leave;
  end;
end;

class function THttpControllers.RegisteredClasses: TArray<THttpControllerClass>;
begin
  FLock.Enter;
  try
    Result := FClasses.ToArray;
  finally
    FLock.Leave;
  end;
end;

class procedure THttpControllers.Clear;
begin
  FLock.Enter;
  try
    FClasses.Clear;
    FInstances.Clear;
  finally
    FLock.Leave;
  end;
end;

initialization
  // 컨트롤러를 모듈 레지스트리에 브리지 등록 → THttpModules.InstallAll 한 번으로 함께 설치
  THttpModules.RegisterModule(
    function: IHttpModule
    begin
      Result := TControllersModule.Create;
    end);

end.
