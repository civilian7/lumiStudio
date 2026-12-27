{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpController;

{
  어트리뷰트 기반 컨트롤러: 메서드에 [HttpGet('/path')] 등을 달면 RTTI 스캔으로
  라우트가 자동 매핑된다. 컨트롤러 클래스는 unit initialization 에서
  THttpControllers.RegisterController(TMyController) 로 셀프 등록한다.

  컨트롤러 액션 시그니처(고정):
    procedure ActionName(AContext: THttpContext);

  사용 예:
    type
      [HttpController('/api')]
      TUserController = class(THttpController)
        [HttpGet('/users/:id')]
        procedure GetUser(AContext: THttpContext);
      end;
    ...
    initialization
      THttpControllers.RegisterController(TUserController);

  컨트롤러는 Net.HttpModule 의 레지스트리에 브리지 모듈로 연결되므로,
  앱이 THttpModules.InstallAll(server) 만 호출해도 컨트롤러까지 함께 설치된다.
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
  ///   클래스 레벨 라우트 접두어. 컨트롤러의 모든 액션 경로 앞에 붙는다.
  /// </summary>
  HttpControllerAttribute = class(TCustomAttribute)
  private
    FPath: string;
  public
    constructor Create(const APath: string);
    /// <summary>클래스 레벨 라우트 접두어.</summary>
    property Path: string read FPath;
  end;

  /// <summary>
  ///   액션 메서드에 라우트(메서드+경로)를 부여하는 어트리뷰트의 베이스.
  /// </summary>
  HttpMethodAttribute = class(TCustomAttribute)
  private
    FMethod: string;
    FPath: string;
  public
    constructor Create(const AMethod, APath: string);
    /// <summary>HTTP 메서드 이름(예: GET).</summary>
    property Method: string read FMethod;
    /// <summary>액션 경로. 클래스 접두어와 합쳐져 전체 경로가 된다.</summary>
    property Path: string read FPath;
  end;

  /// <summary>GET 라우트 어트리뷰트. 메서드는 GET 으로 고정된다.</summary>
  HttpGetAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>POST 라우트 어트리뷰트. 메서드는 POST 로 고정된다.</summary>
  HttpPostAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>PUT 라우트 어트리뷰트. 메서드는 PUT 으로 고정된다.</summary>
  HttpPutAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>DELETE 라우트 어트리뷰트. 메서드는 DELETE 로 고정된다.</summary>
  HttpDeleteAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>PATCH 라우트 어트리뷰트. 메서드는 PATCH 로 고정된다.</summary>
  HttpPatchAttribute = class(HttpMethodAttribute)
  public
    constructor Create(const APath: string);
  end;

  /// <summary>임의 메서드/경로 라우트. 예: [HttpRoute('GET', '/x')]</summary>
  HttpRouteAttribute = class(HttpMethodAttribute);

  /// <summary>컨트롤러 베이스 클래스. 가상 생성자로 RTTI 인스턴스화를 지원한다.</summary>
  THttpController = class
  public
    constructor Create; virtual;
  end;
  /// <summary>THttpController 파생 클래스를 가리키는 메타클래스 타입.</summary>
  THttpControllerClass = class of THttpController;

  /// <summary>
  ///   컨트롤러 레지스트리. 컨트롤러 클래스를 셀프 등록하고 RTTI 로 라우트를 매핑한다.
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
    /// <summary>컨트롤러 클래스를 등록한다(보통 unit initialization 에서 호출).</summary>
    class procedure RegisterController(const AClass: THttpControllerClass); static;
    /// <summary>등록된 모든 컨트롤러의 액션을 RTTI 로 스캔해 서버에 라우트로 등록한다.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>등록된 컨트롤러 클래스 개수.</summary>
    class function Count: Integer; static;
    /// <summary>등록된 컨트롤러 클래스 스냅샷(OpenAPI 등 RTTI 스캔용).</summary>
    class function RegisteredClasses: TArray<THttpControllerClass>; static;
    /// <summary>등록을 모두 비운다(주로 테스트용).</summary>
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
