/// <summary>
///   화면 레지스트리 — 화면 코드 하나로 네이티브·웹·외부 화면과 아직 실리지 않은 패키지 화면을 찾는다.
/// </summary>
/// <remarks>
///   <para>찾는 차례(<c>Resolve</c>): ① 이 레지스트리에 등록한 것(나중 등록이 이긴다) → ② <c>AppShell.Screens</c> 의
///   내장 등록 → ③ 카탈로그(코드 → 패키지 ID, 아직 실리지 않음) → ④ 모름.</para>
///   <para>등록에는 <b>모듈</b>이 붙는다. 클래스로 등록하면 그 클래스가 든 BPL, 팩토리로 등록하면 팩토리 객체가
///   든 BPL(또는 <c>IModuleOwned</c> 가 알려 주는 모듈)이다. 그 BPL 이 내려가면 등록이 저절로 빠지고, 같은 코드로
///   앞서 등록한 것이 있으면 그것이 다시 보인다.</para>
///   <para>주의: VCL 을 쓰지 않는다 — 네이티브 화면은 불투명한 <c>IScreenInstance</c> 로만 건넨다. 컨트롤로
///   만드는 팩토리는 <c>AppShell.Api.Vcl</c> 의 <c>TViewFactory</c> 다.</para>
///   <para>주의: 메인 스레드 전용이다 — 잠금이 없다.</para>
/// </remarks>
unit AppShell.Api.Screens;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Value,
  AppShell.Api.Contrib;
{$ENDREGION}

type
  /// <summary>웹 화면의 SSO 방식.</summary>
  TWebSso = (
    /// <summary>일회용 티켓 → 웹 서버가 HttpOnly 세션 쿠키로 바꾼다(기본).</summary>
    swsTicket,
    /// <summary>허용 출처 요청에 Bearer 헤더를 넣는다(같은 회사 API 만 부르는 SPA 한정).</summary>
    swsBearer,
    /// <summary>인증 없음.</summary>
    swsNone
  );

  /// <summary>웹 화면 정의.</summary>
  TWebScreenDef = record
    /// <summary>화면 코드(권한·레지스트리 키).</summary>
    Code: string;
    /// <summary>URL 템플릿(<c>{user.dept}</c>·<c>{locale}</c> 같은 자리 표시자는 퍼센트 인코딩해 채운다).</summary>
    Url: string;
    /// <summary>허용 출처 — 정확히 일치해야 브리지가 켜지고 티켓을 건넨다.</summary>
    Origins: TArray<string>;
    /// <summary>SSO 방식.</summary>
    Sso: TWebSso;
    /// <summary>네이티브 브리지(<c>window.sc</c>)를 켤지.</summary>
    Bridge: Boolean;
    /// <summary>탭 제목.</summary>
    Title: string;
    /// <summary>SVG 아이콘 이름.</summary>
    Icon: string;
    /// <summary>화면 고유 권한 키들(<c>approve</c> …).</summary>
    Actions: TArray<string>;
    /// <summary>티켓 SSO·브리지 켬으로 정의를 만든다.</summary>
    class function Make(const ACode, AUrl: string; const AOrigins: TArray<string>;
      const ATitle: string = ''): TWebScreenDef; static;
  end;

  /// <summary>외부 프로그램 화면 정의 — 허용 목록 키로만 가리킨다(경로를 직접 쓰지 않는다).</summary>
  TExternalScreenDef = record
    /// <summary>화면 코드.</summary>
    Code: string;
    /// <summary>허용 목록 키.</summary>
    App: string;
    /// <summary>인자(원소 단위로 인용한다).</summary>
    Args: TArray<string>;
    /// <summary>표시 이름.</summary>
    Title: string;
    /// <summary>SVG 아이콘 이름.</summary>
    Icon: string;
    /// <summary>정의를 만든다.</summary>
    class function Make(const ACode, AApp: string; const AArgs: TArray<string>;
      const ATitle: string = ''): TExternalScreenDef; static;
  end;

  /// <summary>
  ///   만들어진 네이티브 화면 하나 — 셸만 안을 본다(VCL 셸이 <c>Instance</c> 를 컨트롤로 다룬다).
  /// </summary>
  /// <remarks>주의: 이 표식은 객체를 소유하지 않는다. 화면 객체의 수명은 그것을 얹은 호스트가 진다.</remarks>
  IScreenInstance = interface
    ['{7679BDC2-7C23-43DC-97D9-C0FB2BB2ACBE}']
    /// <summary>열 때 쓴 화면 코드.</summary>
    function  Code: string;
    /// <summary>화면 객체(폼·프레임·컨트롤).</summary>
    function  Instance: TObject;
  end;

  /// <summary>네이티브 화면을 만드는 팩토리.</summary>
  INativeScreenFactory = interface
    ['{683C0283-B3F5-4DCA-976D-758493DA90AA}']
    /// <summary>화면을 만든다. 주인과 부모 없이 만들고 호스트가 얹는다. 만들지 못하면 예외.</summary>
    /// <param name="ACode">열 때 쓴 화면 코드(같은 클래스를 여러 코드로 쓸 수 있다).</param>
    /// <param name="AParams">여는 매개변수. 없으면 nil.</param>
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
  end;

  /// <summary>
  ///   (선택) 등록물이 실제로 속한 모듈을 알린다 — 팩토리 객체는 API BPL 에 있고 만들 클래스는 확장 BPL 에 있을 때.
  /// </summary>
  IModuleOwned = interface
    ['{C04FF6F2-8F5C-4C50-BA4F-35835A7257E5}']
    /// <summary>이 등록물을 내려야 하는 모듈(BPL·exe 핸들).</summary>
    function  OwnerModule: HMODULE;
  end;

  /// <summary>화면 카탈로그 — 아직 실리지 않은 패키지가 내놓는 화면 코드를 안다.</summary>
  IScreenCatalog = interface
    ['{0B14A45E-56AB-4B8A-960F-DF1054EA9BB9}']
    /// <summary>그 코드를 내놓는 패키지 ID. 모르면 False.</summary>
    function  PackageOf(const ACode: string; out APackageId: string): Boolean;
  end;

  /// <summary>화면 코드가 가리키는 것의 종류.</summary>
  TScreenSourceKind = (
    /// <summary>아무도 모른다.</summary>
    sskUnknown,
    /// <summary>네이티브 화면 — <c>Factory</c> 로 만든다.</summary>
    sskNative,
    /// <summary>웹 화면 — <c>Web</c> 정의로 연다.</summary>
    sskWeb,
    /// <summary>외부 프로그램 — <c>External</c> 정의로 띄운다.</summary>
    sskExternal,
    /// <summary>카탈로그가 아는 패키지의 화면 — <c>PackageId</c> 를 먼저 실어야 한다.</summary>
    sskPackageUnloaded
  );

  /// <summary><c>Resolve</c> 의 결과.</summary>
  TScreenSource = record
    /// <summary>찾은 코드(정규화한 값).</summary>
    Code: string;
    /// <summary>종류.</summary>
    Kind: TScreenSourceKind;
    /// <summary>네이티브면 팩토리.</summary>
    Factory: INativeScreenFactory;
    /// <summary>웹이면 정의.</summary>
    Web: TWebScreenDef;
    /// <summary>외부면 정의.</summary>
    External: TExternalScreenDef;
    /// <summary>패키지 ID(카탈로그가 알려 준 것).</summary>
    PackageId: string;
    /// <summary>등록한 모듈. 내장·카탈로그·호스트 등록이면 0 일 수 있다.</summary>
    Module: HMODULE;
    /// <summary><c>AppShell.Screens</c> 의 내장 등록에서 왔는가.</summary>
    BuiltIn: Boolean;
    /// <summary>모름이 아닌가.</summary>
    function IsKnown: Boolean;
  end;

  /// <summary>화면 레지스트리 계약.</summary>
  IScreenRegistry = interface
    ['{AE773A1C-597D-44AF-956B-5570187E6388}']
    /// <summary>네이티브 화면을 팩토리로 등록한다.</summary>
    /// <param name="ACode">화면 코드(대소문자 무시).</param>
    /// <param name="AFactory">팩토리.</param>
    /// <param name="AModule">내릴 때 기준이 될 모듈. 0 이면 팩토리에서 알아낸다.</param>
    function  RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
      AModule: HMODULE = 0): IContribution; overload;
    /// <summary>네이티브 화면을 클래스로 등록한다 — <c>AClass.Create(nil)</c> 로 만들고, 모듈은 그 클래스의 BPL.</summary>
    function  RegisterNative(const ACode: string; AClass: TComponentClass): IContribution; overload;
    /// <summary>웹 화면을 등록한다.</summary>
    /// <param name="ADef">정의.</param>
    /// <param name="AModule">확장 BPL 이 등록하면 그 <c>HInstance</c>. 0 이면 모듈과 무관(서버 메뉴·호스트).</param>
    function  RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE = 0): IContribution;
    /// <summary>외부 프로그램 화면을 등록한다. <c>AModule</c> 은 <c>RegisterWeb</c> 과 같다.</summary>
    function  RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE = 0): IContribution;
    /// <summary>그 코드의 등록을 모두 뺀다(내장·카탈로그는 그대로).</summary>
    procedure Unregister(const ACode: string);
    /// <summary>코드가 가리키는 것을 찾는다.</summary>
    function  Resolve(const ACode: string): TScreenSource;
    /// <summary>등록된 코드와 내장 코드(카탈로그는 빼고). 정규화·정렬한 값.</summary>
    function  Codes: TArray<string>;
    /// <summary>카탈로그를 건다. nil 이면 푼다.</summary>
    procedure SetCatalog(const ACatalog: IScreenCatalog);
    /// <summary>그 모듈의 등록을 모두 빼고 그 수를 돌려준다(BPL 을 내릴 때 저절로 불린다).</summary>
    function  PurgeModule(AModule: HMODULE): Integer;
  end;

  /// <summary>
  ///   화면 BPL 이 <c>initialization</c> 에서 부르는 입구 — 프로세스에 하나인 레지스트리로 보낸다.
  /// </summary>
  /// <example>
  ///   <code>initialization
  ///   TScreenRegistry.RegisterNative('OR0100', TfrmOrder);</code>
  /// </example>
  TScreenRegistry = class sealed
  public
    /// <summary>프로세스에 하나인 레지스트리.</summary>
    class function  Instance: IScreenRegistry; static;
    /// <summary>
    ///   따로 노는 새 레지스트리(시험·격리용). 주의: BPL 을 내릴 때 저절로 걷히는 것은 <c>Instance</c> 뿐이다.
    /// </summary>
    class function  CreateIsolated: IScreenRegistry; static;
    /// <summary><c>Instance.RegisterNative</c>(클래스).</summary>
    class function  RegisterNative(const ACode: string; AClass: TComponentClass): IContribution; overload; static;
    /// <summary><c>Instance.RegisterNative</c>(팩토리).</summary>
    class function  RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
      AModule: HMODULE = 0): IContribution; overload; static;
    /// <summary><c>Instance.RegisterWeb</c>.</summary>
    class function  RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE = 0): IContribution; static;
    /// <summary><c>Instance.RegisterExternal</c>.</summary>
    class function  RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE = 0): IContribution; static;
    /// <summary><c>Instance.Resolve</c>.</summary>
    class function  Resolve(const ACode: string): TScreenSource; static;
  end;

  /// <summary>기본 <c>IScreenInstance</c> — 코드와 객체를 들고만 있다.</summary>
  TScreenInstance = class(TInterfacedObject, IScreenInstance)
  strict private
    FCode: string;
    FInstance: TObject;
  public
    /// <summary>표식을 만든다. 객체를 소유하지 않는다.</summary>
    constructor Create(const ACode: string; AInstance: TObject);
    /// <summary>열 때 쓴 화면 코드.</summary>
    function  Code: string;
    /// <summary>화면 객체.</summary>
    function  Instance: TObject;
  end;

/// <summary>
///   인터페이스 구현 객체가 든 모듈 — <c>IModuleOwned</c> 가 있으면 그것을, 없으면 객체 클래스의 모듈을 준다.
/// </summary>
function ModuleOfInterface(const AIntf: IInterface): HMODULE;

resourcestring
  SShellApiScreensText1 = 'Shell: 내장 화면 %s 가 등록되어 있지 않다';
  SShellApiScreensText2 = 'Shell: 내장 화면 %s 의 팩토리가 nil 을 돌려줬다';
  SShellApiScreensText3 = 'Shell: 화면 코드와 팩토리가 필요하다';
  SShellApiScreensText4 = 'Shell: 화면 클래스가 nil 이다';
  SShellApiScreensText5 = 'Shell: 웹 화면에는 코드와 URL 이 필요하다';
  SShellApiScreensText6 = 'Shell: 외부 화면에는 코드와 허용 목록 키가 필요하다';

implementation

{$REGION 'uses'}
uses
  AppShell.Permissions,
  AppShell.Screens,
  System.Lang;
{$ENDREGION}

type
  TEntry = record
    Serial: Int64;
    Code: string;
    Kind: TScreenSourceKind;
    Factory: INativeScreenFactory;
    Web: TWebScreenDef;
    External: TExternalScreenDef;
    Module: HMODULE;
  end;

  TRegistry = class(TInterfacedObject, IScreenRegistry)
  strict private
    FCatalog: IScreenCatalog;
    FEntries: TList<TEntry>;
    FNextSerial: Int64;
    function  Add(var AEntry: TEntry): IContribution;
  public
    constructor Create;
    destructor Destroy; override;
    procedure RemoveSerial(ASerial: Int64);

    function  RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
      AModule: HMODULE = 0): IContribution; overload;
    function  RegisterNative(const ACode: string; AClass: TComponentClass): IContribution; overload;
    function  RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE = 0): IContribution;
    function  RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE = 0): IContribution;
    procedure Unregister(const ACode: string);
    function  Resolve(const ACode: string): TScreenSource;
    function  Codes: TArray<string>;
    procedure SetCatalog(const ACatalog: IScreenCatalog);
    function  PurgeModule(AModule: HMODULE): Integer;
  end;

  { 클래스 등록 — 만들 클래스의 모듈을 알린다(이 객체는 API BPL 에 있다). }
  TClassFactory = class(TInterfacedObject, INativeScreenFactory, IModuleOwned)
  strict private
    FClass: TComponentClass;
  public
    constructor Create(AClass: TComponentClass);
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
    function  OwnerModule: HMODULE;
  end;

  { AppShell.Screens 의 내장 등록을 이 계약으로 감싼다. }
  TBuiltInFactory = class(TInterfacedObject, INativeScreenFactory)
  public
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
  end;

var
  GRegistry: IScreenRegistry = nil;

function NormCode(const ACode: string): string;
begin
  // 주의: 규칙을 여기서 다시 쓰지 않는다 — 권한표와 키가 어긋나면 열 수 있는 화면이 권한 없음이 된다.
  Result := NormScreenCode(ACode);
end;

function ModuleOfInterface(const AIntf: IInterface): HMODULE;
var
  LOwned: IModuleOwned;
begin
  Result := 0;
  if AIntf = nil then
  begin
    Exit;
  end;

  if Supports(AIntf, IModuleOwned, LOwned) then
  begin
    Exit(LOwned.OwnerModule);
  end;

  var LObj := AIntf as TObject;
  if LObj <> nil then
  begin
    Result := FindClassHInstance(LObj.ClassType);
  end;
end;

procedure ScreenRegistryModuleUnload(AInstance: THandle);
begin
  if GRegistry <> nil then
  begin
    GRegistry.PurgeModule(HMODULE(AInstance));
  end;
end;

{$REGION 'records'}

class function TWebScreenDef.Make(const ACode, AUrl: string; const AOrigins: TArray<string>;
  const ATitle: string): TWebScreenDef;
begin
  Result := Default(TWebScreenDef);
  Result.Code := ACode;
  Result.Url := AUrl;
  Result.Origins := AOrigins;
  Result.Sso := swsTicket;
  Result.Bridge := True;
  Result.Title := ATitle;
end;

class function TExternalScreenDef.Make(const ACode, AApp: string; const AArgs: TArray<string>;
  const ATitle: string): TExternalScreenDef;
begin
  Result := Default(TExternalScreenDef);
  Result.Code := ACode;
  Result.App := AApp;
  Result.Args := AArgs;
  Result.Title := ATitle;
end;

function TScreenSource.IsKnown: Boolean;
begin
  Result := Kind <> sskUnknown;
end;

{$ENDREGION}

{$REGION 'TScreenInstance'}

constructor TScreenInstance.Create(const ACode: string; AInstance: TObject);
begin
  inherited Create;
  FCode := ACode;
  FInstance := AInstance;
end;

function TScreenInstance.Code: string;
begin
  Result := FCode;
end;

function TScreenInstance.Instance: TObject;
begin
  Result := FInstance;
end;

{$ENDREGION}

{$REGION 'factories'}

constructor TClassFactory.Create(AClass: TComponentClass);
begin
  inherited Create;
  FClass := AClass;
end;

function TClassFactory.CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
begin
  Result := TScreenInstance.Create(ACode, FClass.Create(nil));
end;

function TClassFactory.OwnerModule: HMODULE;
begin
  Result := FindClassHInstance(FClass);
end;

function TBuiltInFactory.CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
var
  LFactory: TScreenFactory;
begin
  if not TryScreenFactory(ACode, LFactory) then
  begin
    raise EArgumentException.CreateFmt(SRes(@SShellApiScreensText1), [ACode]);
  end;

  var LObj := LFactory();
  if LObj = nil then
  begin
    raise EArgumentException.CreateFmt(SRes(@SShellApiScreensText2), [ACode]);
  end;

  Result := TScreenInstance.Create(ACode, LObj);
end;

{$ENDREGION}

{$REGION 'TRegistry'}

constructor TRegistry.Create;
begin
  inherited Create;
  FEntries := TList<TEntry>.Create;
end;

destructor TRegistry.Destroy;
begin
  FEntries.Free;
  inherited;
end;

function TRegistry.Add(var AEntry: TEntry): IContribution;
var
  { 주의: 클로저가 캡처하므로 var 블록이다 — 인라인 변수를 캡처하면 컴파일 에러가 난다. }
  LKeep: IInterface;
  LSelf: TRegistry;
  LSerial: Int64;
  LRevoke: TProc;
begin
  Inc(FNextSerial);
  AEntry.Serial := FNextSerial;
  FEntries.Add(AEntry);

  { 표식이 레지스트리를 붙든다 — 레지스트리가 먼저 풀려도 Revoke 가 사라진 객체를 부르지 않게. }
  LKeep := Self;
  LSelf := Self;
  LSerial := AEntry.Serial;
  LRevoke :=
    procedure
    begin
      if LKeep <> nil then
      begin
        LSelf.RemoveSerial(LSerial);
      end;
    end;
  Result := TContribution.Create(LRevoke);
end;

procedure TRegistry.RemoveSerial(ASerial: Int64);
begin
  for var I := FEntries.Count - 1 downto 0 do
  begin
    if FEntries[I].Serial = ASerial then
    begin
      FEntries.Delete(I);
      Exit;
    end;
  end;
end;

function TRegistry.RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
  AModule: HMODULE): IContribution;
var
  LEntry: TEntry;
begin
  if (NormCode(ACode) = '') or (AFactory = nil) then
  begin
    raise EArgumentException.Create(SRes(@SShellApiScreensText3));
  end;

  LEntry := Default(TEntry);
  LEntry.Code := NormCode(ACode);
  LEntry.Kind := sskNative;
  LEntry.Factory := AFactory;
  LEntry.Module := AModule;
  if LEntry.Module = 0 then
  begin
    LEntry.Module := ModuleOfInterface(AFactory);
  end;

  Result := Add(LEntry);
end;

function TRegistry.RegisterNative(const ACode: string; AClass: TComponentClass): IContribution;
begin
  if AClass = nil then
  begin
    raise EArgumentException.Create(SRes(@SShellApiScreensText4));
  end;

  Result := RegisterNative(ACode, TClassFactory.Create(AClass), FindClassHInstance(AClass));
end;

function TRegistry.RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE): IContribution;
var
  LEntry: TEntry;
begin
  if (NormCode(ADef.Code) = '') or (ADef.Url = '') then
  begin
    raise EArgumentException.Create(SRes(@SShellApiScreensText5));
  end;

  LEntry := Default(TEntry);
  LEntry.Code := NormCode(ADef.Code);
  LEntry.Kind := sskWeb;
  LEntry.Web := ADef;
  LEntry.Module := AModule;
  Result := Add(LEntry);
end;

function TRegistry.RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE): IContribution;
var
  LEntry: TEntry;
begin
  if (NormCode(ADef.Code) = '') or (ADef.App = '') then
  begin
    raise EArgumentException.Create(SRes(@SShellApiScreensText6));
  end;

  LEntry := Default(TEntry);
  LEntry.Code := NormCode(ADef.Code);
  LEntry.Kind := sskExternal;
  LEntry.External := ADef;
  LEntry.Module := AModule;
  Result := Add(LEntry);
end;

procedure TRegistry.Unregister(const ACode: string);
begin
  var LCode := NormCode(ACode);
  for var I := FEntries.Count - 1 downto 0 do
  begin
    if FEntries[I].Code = LCode then
    begin
      FEntries.Delete(I);
    end;
  end;
end;

function TRegistry.Resolve(const ACode: string): TScreenSource;
begin
  Result := Default(TScreenSource);
  Result.Code := NormCode(ACode);
  if Result.Code = '' then
  begin
    Exit;
  end;

  for var I := FEntries.Count - 1 downto 0 do
  begin
    var LEntry := FEntries[I];
    if LEntry.Code = Result.Code then
    begin
      Result.Kind := LEntry.Kind;
      Result.Factory := LEntry.Factory;
      Result.Web := LEntry.Web;
      Result.External := LEntry.External;
      Result.Module := LEntry.Module;
      Exit;
    end;
  end;

  if ScreenRegistered(Result.Code) then
  begin
    Result.Kind := sskNative;
    Result.Factory := TBuiltInFactory.Create;
    Result.BuiltIn := True;
    Exit;
  end;

  var LPackage: string;
  if (FCatalog <> nil) and FCatalog.PackageOf(Result.Code, LPackage) then
  begin
    Result.Kind := sskPackageUnloaded;
    Result.PackageId := LPackage;
  end;
end;

function TRegistry.Codes: TArray<string>;
begin
  var LSet := TList<string>.Create;
  try
    for var LEntry in FEntries do
    begin
      if not LSet.Contains(LEntry.Code) then
      begin
        LSet.Add(LEntry.Code);
      end;
    end;

    for var LCode in ScreenCodes do
    begin
      if not LSet.Contains(LCode) then
      begin
        LSet.Add(LCode);
      end;
    end;

    LSet.Sort;
    Result := LSet.ToArray;
  finally
    LSet.Free;
  end;
end;

procedure TRegistry.SetCatalog(const ACatalog: IScreenCatalog);
begin
  FCatalog := ACatalog;
end;

function TRegistry.PurgeModule(AModule: HMODULE): Integer;
begin
  Result := 0;
  if AModule = 0 then
  begin
    Exit;
  end;

  for var I := FEntries.Count - 1 downto 0 do
  begin
    if FEntries[I].Module = AModule then
    begin
      FEntries.Delete(I);
      Inc(Result);
    end;
  end;

  // 카탈로그가 그 모듈에 있으면 함께 놓는다 — 내려간 BPL 의 객체를 부르지 않게.
  if (FCatalog <> nil) and (ModuleOfInterface(FCatalog) = AModule) then
  begin
    FCatalog := nil;
  end;
end;

{$ENDREGION}

{$REGION 'TScreenRegistry'}

class function TScreenRegistry.Instance: IScreenRegistry;
begin
  if GRegistry = nil then
  begin
    GRegistry := TRegistry.Create;
  end;

  Result := GRegistry;
end;

class function TScreenRegistry.CreateIsolated: IScreenRegistry;
begin
  Result := TRegistry.Create;
end;

class function TScreenRegistry.RegisterNative(const ACode: string; AClass: TComponentClass): IContribution;
begin
  Result := Instance.RegisterNative(ACode, AClass);
end;

class function TScreenRegistry.RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
  AModule: HMODULE): IContribution;
begin
  Result := Instance.RegisterNative(ACode, AFactory, AModule);
end;

class function TScreenRegistry.RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE): IContribution;
begin
  Result := Instance.RegisterWeb(ADef, AModule);
end;

class function TScreenRegistry.RegisterExternal(const ADef: TExternalScreenDef;
  AModule: HMODULE): IContribution;
begin
  Result := Instance.RegisterExternal(ADef, AModule);
end;

class function TScreenRegistry.Resolve(const ACode: string): TScreenSource;
begin
  Result := Instance.Resolve(ACode);
end;

{$ENDREGION}

var
  ApiScreensResStrings: array[0..5] of TResStringItem;

initialization
  ApiScreensResStrings[0].Res := @SShellApiScreensText1; ApiScreensResStrings[0].Name := 'SShellApiScreensText1';
  ApiScreensResStrings[1].Res := @SShellApiScreensText2; ApiScreensResStrings[1].Name := 'SShellApiScreensText2';
  ApiScreensResStrings[2].Res := @SShellApiScreensText3; ApiScreensResStrings[2].Name := 'SShellApiScreensText3';
  ApiScreensResStrings[3].Res := @SShellApiScreensText4; ApiScreensResStrings[3].Name := 'SShellApiScreensText4';
  ApiScreensResStrings[4].Res := @SShellApiScreensText5; ApiScreensResStrings[4].Name := 'SShellApiScreensText5';
  ApiScreensResStrings[5].Res := @SShellApiScreensText6; ApiScreensResStrings[5].Name := 'SShellApiScreensText6';
  RegisterLangStrings('AppShell.Api.Screens', ApiScreensResStrings);
  AddModuleUnloadProc(ScreenRegistryModuleUnload);

finalization
  UnregisterLangStrings(ApiScreensResStrings);
  RemoveModuleUnloadProc(ScreenRegistryModuleUnload);
  GRegistry := nil;

end.
