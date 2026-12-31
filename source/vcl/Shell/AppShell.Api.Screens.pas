/// <summary>
///   Screen registry: with one screen code, finds native, web and external screens and package screens not yet loaded.
/// </summary>
/// <remarks>
///   <para>Lookup order (<c>Resolve</c>): (1) what was registered in this registry (a later registration wins) → (2)
///   the built-in registrations of <c>AppShell.Screens</c> → (3) catalog (code → package ID, not yet loaded) → (4)
///   unknown.</para>
///   <para>A registration carries a <b>module</b>. Registering by class gives the BPL containing that class;
///   registering by factory, the BPL containing the factory object (or the module <c>IModuleOwned</c> reports). When
///   that BPL is unloaded, the registration drops out by itself, and if there was an earlier registration with the same
///   code, it becomes visible again.</para>
///   <para>Warning: does not use VCL: native screens are passed only as opaque <c>IScreenInstance</c>. The factory
///   that makes them as controls is <c>TViewFactory</c> of <c>AppShell.Api.Vcl</c>.</para>
///   <para>Warning: main thread only: there is no locking.</para>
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
  /// <summary>SSO method of a web screen.</summary>
  TWebSso = (
    /// <summary>One-time ticket → the web server exchanges it for an HttpOnly session cookie (default).</summary>
    swsTicket,
    /// <summary>Puts a Bearer header on requests to allowed origins (only for SPAs that call just APIs of the same
/// company).</summary>
    swsBearer,
    /// <summary>No authentication.</summary>
    swsNone
  );

  /// <summary>Web screen definition.</summary>
  TWebScreenDef = record
    /// <summary>Screen code (permission and registry key).</summary>
    Code: string;
    /// <summary>URL template (placeholders such as <c>{user.dept}</c> and <c>{locale}</c> are percent-encoded and filled
/// in).</summary>
    Url: string;
    /// <summary>Allowed origin: the bridge is enabled and the ticket handed over only on an exact match.</summary>
    Origins: TArray<string>;
    /// <summary>SSO method.</summary>
    Sso: TWebSso;
    /// <summary>Whether to enable the native bridge (<c>window.sc</c>).</summary>
    Bridge: Boolean;
    /// <summary>Tab title.</summary>
    Title: string;
    /// <summary>SVG icon name.</summary>
    Icon: string;
    /// <summary>Permission keys specific to the screen (<c>approve</c> …).</summary>
    Actions: TArray<string>;
    /// <summary>Creates a definition with ticket SSO and the bridge on.</summary>
    class function Make(const ACode, AUrl: string; const AOrigins: TArray<string>;
      const ATitle: string = ''): TWebScreenDef; static;
  end;

  /// <summary>External program screen definition: points only by allow list key (does not write the path
/// directly).</summary>
  TExternalScreenDef = record
    /// <summary>Screen code.</summary>
    Code: string;
    /// <summary>Allow list key.</summary>
    App: string;
    /// <summary>Arguments (quoted element by element).</summary>
    Args: TArray<string>;
    /// <summary>Display name.</summary>
    Title: string;
    /// <summary>SVG icon name.</summary>
    Icon: string;
    /// <summary>Creates a definition.</summary>
    class function Make(const ACode, AApp: string; const AArgs: TArray<string>;
      const ATitle: string = ''): TExternalScreenDef; static;
  end;

  /// <summary>
  ///   One created native screen: only the shell looks inside (the VCL shell handles <c>Instance</c> as a control).
  /// </summary>
  /// <remarks>Warning: this token does not own the object. The lifetime of the screen object is the responsibility of
  /// the host that carries it.</remarks>
  IScreenInstance = interface
    ['{7679BDC2-7C23-43DC-97D9-C0FB2BB2ACBE}']
    /// <summary>Screen code used when opening.</summary>
    function  Code: string;
    /// <summary>Screen object (form, frame, control).</summary>
    function  Instance: TObject;
  end;

  /// <summary>Factory that creates a native screen.</summary>
  INativeScreenFactory = interface
    ['{683C0283-B3F5-4DCA-976D-758493DA90AA}']
    /// <summary>Creates the screen. Created without owner and parent, and the host places it. Raises an exception if it
/// cannot be created.</summary>
    /// <param name="ACode">Screen code used when opening (the same class can be used with several codes).</param>
    /// <param name="AParams">Open parameters. nil if none.</param>
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
  end;

  /// <summary>
  ///   (Optional) Reports the module the registration really belongs to: when the factory object is in the API BPL and
  ///   the class to create is in the add-on BPL.
  /// </summary>
  IModuleOwned = interface
    ['{C04FF6F2-8F5C-4C50-BA4F-35835A7257E5}']
    /// <summary>The module (BPL or exe handle) whose unload must remove this registration.</summary>
    function  OwnerModule: HMODULE;
  end;

  /// <summary>Screen catalog: knows the screen codes provided by packages not yet loaded.</summary>
  IScreenCatalog = interface
    ['{0B14A45E-56AB-4B8A-960F-DF1054EA9BB9}']
    /// <summary>Package ID that provides that code. False if unknown.</summary>
    function  PackageOf(const ACode: string; out APackageId: string): Boolean;
  end;

  /// <summary>Kind of thing a screen code points to.</summary>
  TScreenSourceKind = (
    /// <summary>Nobody knows it.</summary>
    sskUnknown,
    /// <summary>Native screen: created with <c>Factory</c>.</summary>
    sskNative,
    /// <summary>Web screen: opened with the <c>Web</c> definition.</summary>
    sskWeb,
    /// <summary>External program: launched with the <c>External</c> definition.</summary>
    sskExternal,
    /// <summary>Screen of a package the catalog knows: <c>PackageId</c> must be loaded first.</summary>
    sskPackageUnloaded
  );

  /// <summary>Result of <c>Resolve</c>.</summary>
  TScreenSource = record
    /// <summary>Found code (normalized value).</summary>
    Code: string;
    /// <summary>Kind.</summary>
    Kind: TScreenSourceKind;
    /// <summary>Factory if native.</summary>
    Factory: INativeScreenFactory;
    /// <summary>Definition if web.</summary>
    Web: TWebScreenDef;
    /// <summary>Definition if external.</summary>
    External: TExternalScreenDef;
    /// <summary>Package ID (as the catalog reported).</summary>
    PackageId: string;
    /// <summary>Registering module. May be 0 for built-in, catalog or host registrations.</summary>
    Module: HMODULE;
    /// <summary>Whether it came from the built-in registrations of <c>AppShell.Screens</c>.</summary>
    BuiltIn: Boolean;
    /// <summary>Whether it is not unknown.</summary>
    function IsKnown: Boolean;
  end;

  /// <summary>Screen registry contract.</summary>
  IScreenRegistry = interface
    ['{AE773A1C-597D-44AF-956B-5570187E6388}']
    /// <summary>Registers a native screen with a factory.</summary>
    /// <param name="ACode">Screen code (case-insensitive).</param>
    /// <param name="AFactory">Factory.</param>
    /// <param name="AModule">Module that decides when to remove it. If 0, found out from the factory.</param>
    function  RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
      AModule: HMODULE = 0): IContribution; overload;
    /// <summary>Registers a native screen by class: created with <c>AClass.Create(nil)</c>, and the module is that class's
/// BPL.</summary>
    function  RegisterNative(const ACode: string; AClass: TComponentClass): IContribution; overload;
    /// <summary>Registers a web screen.</summary>
    /// <param name="ADef">Definition.</param>
    /// <param name="AModule">If an add-on BPL registers it, its <c>HInstance</c>. 0 if unrelated to any module (server
    /// menu or host).</param>
    function  RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE = 0): IContribution;
    /// <summary>Registers an external program screen. <c>AModule</c> is as in <c>RegisterWeb</c>.</summary>
    function  RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE = 0): IContribution;
    /// <summary>Removes all registrations of that code (built-in and catalog ones stay).</summary>
    procedure Unregister(const ACode: string);
    /// <summary>Finds what the code points to.</summary>
    function  Resolve(const ACode: string): TScreenSource;
    /// <summary>Registered codes and built-in codes (excluding the catalog). Normalized and sorted values.</summary>
    function  Codes: TArray<string>;
    /// <summary>Attaches a catalog. nil detaches.</summary>
    procedure SetCatalog(const ACatalog: IScreenCatalog);
    /// <summary>Removes all registrations of that module and returns how many (called automatically when a BPL is
/// unloaded).</summary>
    function  PurgeModule(AModule: HMODULE): Integer;
  end;

  /// <summary>
  ///   Entry point screen BPLs call in <c>initialization</c>: forwards to the one registry of the process.
  /// </summary>
  /// <example>
  ///   <code>initialization
  ///   TScreenRegistry.RegisterNative('OR0100', TfrmOrder);</code>
  /// </example>
  TScreenRegistry = class sealed
  public
    /// <summary>The one registry of the process.</summary>
    class function  Instance: IScreenRegistry; static;
    /// <summary>
    ///   A new independent registry (for tests and isolation). Warning: only <c>Instance</c> is cleared automatically
    ///   when a BPL is unloaded.
    /// </summary>
    class function  CreateIsolated: IScreenRegistry; static;
    /// <summary><c>Instance.RegisterNative</c> (class).</summary>
    class function  RegisterNative(const ACode: string; AClass: TComponentClass): IContribution; overload; static;
    /// <summary><c>Instance.RegisterNative</c> (factory).</summary>
    class function  RegisterNative(const ACode: string; const AFactory: INativeScreenFactory;
      AModule: HMODULE = 0): IContribution; overload; static;
    /// <summary><c>Instance.RegisterWeb</c>.</summary>
    class function  RegisterWeb(const ADef: TWebScreenDef; AModule: HMODULE = 0): IContribution; static;
    /// <summary><c>Instance.RegisterExternal</c>.</summary>
    class function  RegisterExternal(const ADef: TExternalScreenDef; AModule: HMODULE = 0): IContribution; static;
    /// <summary><c>Instance.Resolve</c>.</summary>
    class function  Resolve(const ACode: string): TScreenSource; static;
  end;

  /// <summary>Default <c>IScreenInstance</c>: just holds the code and object.</summary>
  TScreenInstance = class(TInterfacedObject, IScreenInstance)
  strict private
    FCode: string;
    FInstance: TObject;
  public
    /// <summary>Creates the token. Does not own the object.</summary>
    constructor Create(const ACode: string; AInstance: TObject);
    /// <summary>Screen code used when opening.</summary>
    function  Code: string;
    /// <summary>Screen object.</summary>
    function  Instance: TObject;
  end;

/// <summary>
///   The module containing an interface implementation object: gives that of <c>IModuleOwned</c> if it has one,
///   otherwise the module of the object's class.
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
