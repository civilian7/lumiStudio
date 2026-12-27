{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpModule;

{
  HTTP 모듈 시스템: 라우터/미들웨어를 "자기완결 설치 단위(IHttpModule)"로 패키징하고,
  THttpModules 레지스트리에 셀프 등록(unit initialization)하여 앱 코드 수정 없이 기능을
  확장할 수 있게 한다.

  - IHttpModule.Install(server) 안에서 모듈이 자신의 라우트/미들웨어를 등록한다.
  - 각 기능 유닛은 initialization 에서 THttpModules.RegisterModule(factory) 로 자기 등록.
  - 앱은 THttpModules.InstallAll(server) 한 번이면 등록된 모든 모듈이 Priority 순으로 설치된다.
    (기능 추가 = 해당 유닛을 uses 에 추가, 앱 코드 0)

  레지스트리는 Net.HttpCompress 의 THttpContentCodecs 셀프 등록 패턴을 그대로 따른다.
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
  ///   HTTP 모듈: 라우트/미들웨어를 한 단위로 묶어 서버에 스스로 설치한다.
  /// </summary>
  IHttpModule = interface
  ['{4B0E6D9C-6E2A-4E2D-9B7A-2C9F1B6A3D55}']
    /// <summary>모듈 이름. 기본 구현은 클래스 이름이다.</summary>
    function  GetName: string;
    /// <summary>설치 순서. 작을수록 먼저 설치된다(기본 100).</summary>
    function  GetPriority: Integer;
    /// <summary>서버에 이 모듈의 라우트·미들웨어를 설치한다.</summary>
    procedure Install(const AServer: THttpServer);

    /// <summary>모듈 이름(진단/열거용)</summary>
    property Name: string read GetName;
    /// <summary>설치 순서. 작을수록 먼저 설치된다(미들웨어 실행 순서에 영향).</summary>
    property Priority: Integer read GetPriority;
  end;

  /// <summary>모듈 인스턴스를 생성하는 팩토리(레지스트리 셀프 등록에 사용).</summary>
  THttpModuleFactory = reference to function: IHttpModule;

  /// <summary>
  ///   모듈 편의 베이스 클래스. Name/Priority 기본값을 제공하고 Install 만 구현하면 된다.
  /// </summary>
  THttpModule = class abstract(TInterfacedObject, IHttpModule)
  protected
    function  GetName: string; virtual;
    function  GetPriority: Integer; virtual;
    procedure Install(const AServer: THttpServer); virtual; abstract;
  end;

  /// <summary>
  ///   미들웨어 람다(THttpHandler)를 모듈로 감싸는 범용 어댑터.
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
    /// <summary>미들웨어 모듈 생성</summary>
    /// <param name="AName">모듈 이름</param>
    /// <param name="APriority">설치 순서(작을수록 먼저)</param>
    /// <param name="APath">적용 경로. 빈 문자열이면 전체 경로(Use(proc))</param>
    /// <param name="AProc">미들웨어 처리 람다</param>
    constructor Create(const AName: string; const APriority: Integer; const APath: string; const AProc: THttpHandler);
  end;

  /// <summary>
  ///   라우터 람다를 모듈로 감싸는 범용 어댑터.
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
    /// <summary>라우터 모듈 생성</summary>
    /// <param name="AName">모듈 이름</param>
    /// <param name="APriority">설치 순서</param>
    /// <param name="AMethod">요청 방식(GET/POST/* 등)</param>
    /// <param name="APath">요청 경로</param>
    /// <param name="AProc">라우터 처리 람다</param>
    constructor Create(const AName: string; const APriority: Integer; const AMethod, APath: string; const AProc: THttpHandler);
  end;

  /// <summary>
  ///   정적 파일 모듈(Net.Http.Files 의 ServeFolder 를 모듈로 표현).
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
    /// <summary>정적 파일 모듈 생성</summary>
    /// <param name="AUrlPath">요청 경로</param>
    /// <param name="ALocalDir">로컬 정적 디렉터리</param>
    /// <param name="APriority">설치 순서(기본: 정적은 보통 마지막에 두기 위해 큰 값)</param>
    constructor Create(const AUrlPath, ALocalDir: string; const APriority: Integer = 1000);
  end;

  /// <summary>
  ///   HTTP 모듈 레지스트리. 모듈을 셀프 등록하고 서버에 일괄 설치한다.
  /// </summary>
  THttpModules = class
  strict private
    class var FFactories: TList<THttpModuleFactory>;
    class var FLock: TCriticalSection;
    /// 이미 InstallAll 이 호출된 라우터(Pointer 키) — 멱등성 보장.
    class var FInstalledRouters: TList<Pointer>;
    class constructor Create;
    class destructor Destroy;
  private
    class procedure Forget(ARouter: Pointer); static;
  public
    /// <summary>모듈 팩토리를 레지스트리에 등록한다(보통 unit initialization 에서 호출).</summary>
    class procedure RegisterModule(const AFactory: THttpModuleFactory); static;
    /// <summary>등록된 모든 모듈을 Priority 순으로 서버에 설치한다.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>등록된 모듈 팩토리 개수.</summary>
    class function Count: Integer; static;
    /// <summary>등록을 모두 비운다(주로 테스트용).</summary>
    class procedure Clear; static;
  end;

/// <summary>단일 모듈을 서버에 설치하는 헬퍼(Server.Use(module) 대용).</summary>
procedure InstallModule(const AServer: THttpServer; const AModule: IHttpModule);

{$REGION '빌트인 모듈 팩토리'}
/// <summary>CORS 미들웨어 모듈</summary>
function CorsModule(const APriority: Integer = 10): IHttpModule;
/// <summary>HSTS 미들웨어 모듈</summary>
function HstsModule(const APriority: Integer = 20): IHttpModule;
/// <summary>캐시 비활성화 미들웨어 모듈</summary>
function NoCacheModule(const APriority: Integer = 30): IHttpModule;
/// <summary>HTTP Basic 인증 미들웨어 모듈</summary>
function BasicAuthModule(const APath: string; const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''; const APriority: Integer = 5): IHttpModule;
/// <summary>공통 보안 헤더 미들웨어 모듈</summary>
function SecurityHeadersModule(const APriority: Integer = 25): IHttpModule;
/// <summary>정적 파일 모듈</summary>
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
