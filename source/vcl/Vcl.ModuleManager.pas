/// <summary>
///   Run-time package module loader. Loads .fpl packages and creates and shows forms by name.
///   When all created forms are closed, unloads the package safely (deferred).
/// </summary>
/// <remarks>
///   Form classes of a .fpl to be loaded must keep both sides of the contract in their own unit:
///   (1) RegisterClass(TfrmXxx) in initialization, so that GetClass can find it.
///   (2) UnregisterClass(TfrmXxx) in finalization, so that after package unload (UnloadPackage) no dangling class
///   reference pointing at freed code remains in the global class registry.
///   Even if (2) is missing, this manager defensively calls UnregisterClass on Destroy, but module authors must always
///   write the two hooks as a pair.
///
///   If the form is of the TCustomForm ([[Vcl.Forms]]) family, ShowModal can exchange Request/Response parameters
///   ([[System.Value]]).
///
///   <c>The host and packages must use the same runtime</c>: build the host program with <c>runtimePackages</c> (the
///   setting of <c>.lumiproj</c>). In a statically built host, the package loads another <c>vcl.fpl</c>, making two
///   runtimes, and loading dies with an access violation.
///
///   <c>Form lifetime = package lifetime</c>: when the last form is freed and there is no hold (<c>Hold</c>), the
///   package is unloaded in the message loop. A form made with <c>Open</c> is freed when closed (if the form set
///   <c>OnClose</c> itself, that decision is followed). Several of the same screen can be open (no owner), and before
///   unloading a package, <c>interface references</c> to its forms and classes must also be released: release is
///   package code (<c>_Release</c>), so releasing after unload is an access violation.
///
///   <c>Version management point</c>: <c>OnBeforeLoad</c> is called just before loading a package, so the path can be
///   changed (version folder, new release) or blocked.
///
///   This manager is for the VCL main thread only (do not call from worker threads). Package unload is always deferred
///   to the message loop: calling UnloadPackage at once while the just-closed form (that package's code) is still on
///   the call stack would free running code and crash.
/// </remarks>
unit Vcl.ModuleManager;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  Vcl.WinForms,
  Vcl.Forms,
  System.Value;
{$ENDREGION}

resourcestring
  SModulePackageNotFound = '모듈 패키지를 찾을 수 없습니다: %s';
  SModuleLoadCancelledFormat = '패키지 로드가 취소되었습니다: %s (%s)';
  SFormClassNotFound = '폼 클래스를 찾을 수 없습니다: T%s (패키지 %s)';
  SScreenIdNotRegistered = '등록되지 않은 화면 ID: %s';

type
  /// <summary>
  ///   Navigation guard. Setting <c>AAllow := False</c> <c>cancels</c> the navigation.
  /// </summary>
  /// <param name="AFrom">Current path (empty string if none).</param>
  /// <param name="ATo">Path to navigate to.</param>
  /// <param name="AAllow">Whether to allow. Default True.</param>
  TRouteGuard = reference to procedure(const AFrom, ATo: string; var AAllow: Boolean);

  /// <summary>Contract a screen form may optionally implement. Forms that do not implement it work through the TWinForm
/// path.</summary>
  IScreen = interface
    ['{9DEC7D7F-0F09-4806-9715-094F8022C10E}']
    /// <summary>Judges whether it can be closed (save confirmation etc.).</summary>
    /// <returns>True if it may close, False if it must be canceled.</returns>
    function  CanClose: Boolean;
    /// <summary>Returns the display title of the screen.</summary>
    /// <returns>Title string to show.</returns>
    function  GetCaption: string;
    /// <summary>Hook called right after the screen is shown.</summary>
    procedure ScreenActivated;
  end;

  /// <summary>Mapping from a logical screen ID to (package, form).</summary>
  TScreenInfo = record
    ScreenId: string;
    PackageName: string;
    FormName: string;
  end;

  /// <summary>
  ///   One loaded package (.fpl). Tracks the list of forms it created.
  /// </summary>
  TModulePackage = class(TComponent)
  strict private
    FClasses: TList<TPersistentClass>;
    FFileName: string;
    FForms: TList<TWinForm>;
    FHandle: HMODULE;
    FLastUsed: UInt64;
    FModuleName: string;
    FPinned: Boolean;
    FHolds: Integer;

    FOnEmpty: TProc;
    FOnResidents: TProc<TModulePackage, TArray<string>>;
    function  GetCount: Integer;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(const AModuleName, AFileName: string); reintroduce;
    destructor Destroy; override;

    /// <summary>
    ///   Finds the class 'T' + AFormName and creates the form (nil if none).
    ///   The created form <c>has no owner</c> and the package holds its lifetime: several of the same screen do not
    ///   collide on the form file's <c>Name</c> (with <c>Application</c> ownership the second would be a duplicate name
    ///   error), and remaining forms are freed by the package when it unloads. The form class found is recorded
    ///   internally and defensively UnregisterClass'ed on package unload.
    /// </summary>
    function CreateForm(const AFormName: string; AFreeOnClose: Boolean = True): TWinForm;

    /// <summary>Number of live forms now.</summary>
    property Count: Integer read GetCount;
    /// <summary>Number of non-form holds (<c>TFormManager.Hold</c>): service objects, callbacks etc. made by the business
/// package.</summary>
    property HoldCount: Integer read FHolds;
    /// <summary>There is at least one form or hold (not a target for unload).</summary>
    function InUse: Boolean;
    /// <summary>Increases the non-form hold count by one to prevent package unload, and updates the last used
/// time.</summary>
    procedure AddHold;
    /// <summary>Releases one hold and updates the last used time. Calls OnEmpty if there are neither forms nor
/// holds.</summary>
    /// <remarks>Warning: even if the hold count is already 0, the used time is updated and idle unload may be
    /// delayed.</remarks>
    procedure ReleaseHold;
    /// <summary>Path of the .fpl file passed to LoadPackage when loading the package.</summary>
    property FileName: string read FFileName;
    /// <summary>Windows module handle of the loaded package.</summary>
    property Handle: HMODULE read FHandle;
    /// <summary>Time (GetTickCount64) last used (CreateForm called). Used for LRU keep-alive decisions.</summary>
    property LastUsed: UInt64 read FLastUsed write FLastUsed;
    /// <summary>Name the manager uses to find a loaded package (case-insensitive).</summary>
    property ModuleName: string read FModuleName;
    /// <summary>If True, UnloadIdle does not unload it even when idle (Count=0).</summary>
    property Pinned: Boolean read FPinned write FPinned;

    /// <summary>
    ///   Called the moment the number of live forms becomes 0 (when the last form closes).
    ///   The manager queues a deferred idle unload in this callback (automatic cleanup for modeless).
    /// </summary>
    property OnEmpty: TProc read FOnEmpty write FOnEmpty;
    /// <summary>
    ///   Called, with the list of descriptions, when <c>untracked residue</c> (popups, data modules, frames etc.
    ///   created directly by business code) was freed just before unload (<c>TModuleResidents</c>).
    /// </summary>
    property OnResidents: TProc<TModulePackage, TArray<string>> read FOnResidents write FOnResidents;
  end;

  /// <summary>
  ///   Request <c>just before loading</c> a package: the version management point. The handler can change the file path
  ///   (pick a version folder, fetch a new release) or block loading with <see cref="Cancel"/>.
  /// </summary>
  TModuleLoadRequest = class
  private
    FCancelled: Boolean;
    FFileName: string;
    FPackageName: string;
    FReason: string;
  public
    constructor Create(const APackageName, AFileName: string);
    /// <summary>Blocks loading. <c>TFormManager</c> raises <see cref="EModuleLoadCancelled"/>.</summary>
    /// <param name="AReason">Reason (goes into the error text).</param>
    procedure Cancel(const AReason: string = '');
    /// <summary>Whether it was blocked.</summary>
    property Cancelled: Boolean read FCancelled;
    /// <summary>Full path of the package file to load. If the handler changes it, that file is loaded
/// (<c>EFileNotFoundException</c> if the file is missing).</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>Package name (without extension).</summary>
    property PackageName: string read FPackageName;
    /// <summary>Reason for blocking.</summary>
    property Reason: string read FReason;
  end;

  /// <summary>Handler called just before loading a package (<see cref="TFormManager.OnBeforeLoad"/>).</summary>
  TModuleBeforeLoadEvent = reference to procedure(const ARequest: TModuleLoadRequest);

  /// <summary>The handler blocked the package load.</summary>
  EModuleLoadCancelled = class(Exception);

  /// <summary>Package load/unload notification.</summary>
  TModuleEvent = reference to procedure(const APackage: TModulePackage);

  /// <summary>Notification of residue cleanup just before unload. <c>AFreed</c> is the descriptions of the freed
/// objects.</summary>
  TModuleResidentsEvent = reference to procedure(const APackage: TModulePackage;
    const AFreed: TArray<string>);

  /// <summary>
  ///   Module (form package) manager singleton. Loads packages + opens forms by name (Open/ShowModal).
  /// </summary>
  TFormManager = class
  strict private
    const
      DEFAULT_PACKAGE_EXT = '.fpl';
    class var
      FInstance: TFormManager;

    class destructor Destroy;
    class function GetInstance: TFormManager; static;
  strict private
    { Warning: the history is index-based: a stack could only go back, making Forward impossible.
      FHistoryIndex points at the current position, and a new navigation cuts off what follows and appends
      (the same behavior as a browser). }
    FHistory: TList<string>;
    FHistoryIndex: Integer;
    FGuards: TList<TRouteGuard>;
    FItems: TObjectDictionary<string, TModulePackage>;
    FKeepAlive: Integer;
    FIdleUnloadMs: Cardinal;
    FIdleTimer: TObject;   // Vcl.ExtCtrls.TTimer: comes back to look at packages whose idle time is up
    FModulePath: string;
    FPackageExtension: string;
    FScreens: TDictionary<string, TScreenInfo>;

    FOnBeforeLoad: TModuleBeforeLoadEvent;
    FOnLoad: TModuleEvent;
    FOnUnload: TModuleEvent;
    FOnResidents: TModuleResidentsEvent;
    FOnResolvePath: TFunc<string, string>;
    function  Load(const APackageName: string): TModulePackage;
    procedure SetPackageExtension(const AValue: string);
    function  MakeForm(const APackageName, AFormName: string; AFreeOnClose: Boolean): TWinForm;
    procedure QueueUnloadIdle;
    procedure IdleTimerTick(Sender: TObject);
    function  ResolveScreen(const AScreenId: string): TScreenInfo;
    /// <summary>
    ///   Finds a real path among the registered <c>path patterns</c> and returns the screen information and path
    ///   parameters.
    /// </summary>
    /// <param name="ARoute">Actual path (e.g. <c>order/1024</c>).</param>
    /// <param name="AInfo">Screen information found.</param>
    /// <param name="AParams">
    ///   Parameters pulled from the path (<c>:id</c> to <c>id</c>) are <c>filled in here</c>. If nil, a new one is made.
    ///   Warning: existing keys are not overwritten: values passed by the caller win, and path values act as defaults.
    /// </param>
    /// <returns>True if a matching pattern exists.</returns>
    function  MatchRoute(const ARoute: string; out AInfo: TScreenInfo;
      var AParams: IValue): Boolean;
    /// <summary>Asks the registered guards for permission to navigate. False if even one refuses.</summary>
    function  CanLeave(const ATo: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Moves one step <c>forward</c> in the history. nil if there is nothing ahead.</summary>
    /// <param name="AParams">Parameters passed as the screen's Request.</param>
    /// <returns>The screen's Response. nil if it did not navigate.</returns>
    function GoForward(const AParams: IValue = nil): IValue;
    /// <summary>Whether it can go back.</summary>
    function CanGoBack: Boolean;
    /// <summary>Whether it can go forward.</summary>
    function CanGoForward: Boolean;
    /// <summary>Path currently located at. Empty string if the history is empty.</summary>
    function CurrentRoute: string;

    /// <summary>
    ///   Adds a navigation guard. Called in registration order <c>before every navigation</c>; if even one sets
    ///   <c>AAllow := False</c>, the navigation is canceled.
    /// </summary>
    /// <remarks>
    ///   A device to avoid copy-pasting unsaved checks and permission checks per screen (design 3-3).
    ///   <c>Navigate</c>, <c>GoBack</c> and <c>GoForward</c> all go through this chain.
    ///   <code>
    ///   Router.AddGuard(
    ///     procedure(const AFrom, ATo: string; var AAllow: Boolean)
    ///     begin
    ///       if IsDirty then
    ///         AAllow := Confirm('저장하지 않은 변경이 있습니다. 이동할까요?');
    ///     end);
    ///   </code>
    /// </remarks>
    /// <param name="AGuard">Guard to add.</param>
    procedure AddGuard(AGuard: TRouteGuard);
    /// <summary>Removes all registered guards.</summary>
    procedure ClearGuards;
    /// <summary>Removes one guard attached with AddGuard. Pass the same anonymous function reference.</summary>
    /// <remarks>
    ///   Warning: if a screen closes and leaves its guard, the guard reads fields of a freed form: remove guards a
    ///   screen attached when it closes. When a package is unloaded, the manager removes guards made of that package's
    ///   code itself.
    /// </remarks>
    /// <param name="AGuard">Guard to remove.</param>
    procedure RemoveGuard(AGuard: TRouteGuard);
    /// <summary>If the navigation guards allow, moves one step <c>back</c> in the history and shows the previous screen
/// modally.</summary>
    /// <param name="AParams">Parameters passed as the screen's Request.</param>
    /// <returns>The screen's Response. nil if there is nothing to go back to or a guard refuses.</returns>
    function GoBack(const AParams: IValue = nil): IValue;
    /// <summary>Whether the package name (case-insensitive) is currently loaded.</summary>
    function IsLoaded(const APackageName: string): Boolean;
    /// <summary>
    ///   Navigates (modal display) to a screen ID and returns the Response. Recorded in the history, so GoBack can
    ///   return.
    /// </summary>
    /// <param name="AScreenId">Registered logical screen ID.</param>
    /// <param name="AParams">Parameters passed as the screen's Request.</param>
    /// <returns>The screen's Response parameters.</returns>
    /// <exception cref="EClassNotFound">Raised if AScreenId is not registered.</exception>
    function Navigate(const AScreenId: string; const AParams: IValue = nil): IValue;
    /// <summary>
    ///   Loads the package (if needed), creates the form and returns it (modeless). The caller shows and manages it.
    /// </summary>
    function Open(const APackageName, AFormName: string): TWinForm;
    /// <summary>
    ///   Creates the package's form, shows it <c>modally</c> and frees it when closed. Before showing, the form can be
    ///   adjusted with <paramref name="ABeforeShow"/> (filling values etc.). The return value is the modal result.
    /// </summary>
    function ShowModalForm(const APackageName, AFormName: string; const ABeforeShow: TProc<TWinForm>): Integer;
    /// <summary>Package and form the registered screen ID points to (exception if none).</summary>
    function GetScreenInfo(const AScreenId: string): TScreenInfo;
    /// <summary>
    ///   Resolves a logical screen ID registered with RegisterScreen and calls Open. If the created form supports
    ///   IScreen, calls ScreenActivated before returning.
    /// </summary>
    /// <param name="AScreenId">Registered logical screen ID.</param>
    /// <returns>The created form (modeless). The caller shows and manages it.</returns>
    /// <exception cref="EClassNotFound">Raised if AScreenId is not registered.</exception>
    function OpenScreen(const AScreenId: string): TWinForm;
    /// <summary>
    ///   Loads the package (if needed) and pins it. A pinned package is not unloaded by UnloadIdle even when all forms
    ///   close and it is idle.
    /// </summary>
    /// <param name="APackageName">Package name to pin (case-insensitive).</param>
    procedure Pin(const APackageName: string);
    /// <summary>Registers a mapping of a logical screen ID to (package, form). An already registered ID is
/// overwritten.</summary>
    /// <param name="AScreenId">Logical screen ID (case-insensitive).</param>
    /// <param name="APackageName">Package the screen form belongs to.</param>
    /// <param name="AFormName">Screen form class name (without the 'T' prefix).</param>
    procedure RegisterScreen(const AScreenId, APackageName, AFormName: string);
    /// <summary>
    ///   Creates the form, shows it modally and frees it. AParams is passed as the form's Request.
    ///   If the form is not of the TCustomForm family, it works as an ordinary ShowModal.
    /// </summary>
    function ShowModal(const APackageName, AFormName: string; const AParams: IValue = nil): Integer; overload;
    /// <summary>
    ///   Returns the form's Response parameters after modal display. If the form is not of the TCustomForm family,
    ///   AResponse is nil. Response is read before the form is freed (IValue is an interface, so the reference stays
    ///   valid after the form is freed).
    /// </summary>
    function ShowModal(const APackageName, AFormName: string; const AParams: IValue; out AResponse: IValue): Integer; overload;
    /// <summary>
    ///   Resolves a logical screen ID registered with RegisterScreen and calls ShowModal(out AResponse).
    /// </summary>
    /// <param name="AScreenId">Registered logical screen ID.</param>
    /// <param name="AParams">Parameters passed as the form's Request.</param>
    /// <param name="AResponse">The form's Response parameters after the modal closes.</param>
    /// <returns>The form's ModalResult.</returns>
    /// <exception cref="EClassNotFound">Raised if AScreenId is not registered.</exception>
    function ShowModalScreen(const AScreenId: string; const AParams: IValue; out AResponse: IValue): Integer;
    { Resolves a path (patterns included) and shows that screen modally: path parameters are merged into Request. }
    function ShowRoute(const ARoute: string; const AParams: IValue; out AResponse: IValue): Integer;
    { Removes navigation guards made of this module's code (before unloading the package). }
    procedure DropGuardsOf(AModule: HMODULE);
    /// <summary>Unpins the package if it is loaded (does nothing if not loaded).</summary>
    /// <param name="APackageName">Package name to unpin (case-insensitive).</param>
    procedure Unpin(const APackageName: string);
    /// <summary>
    ///   Among packages with no live forms (Count=0) that are not pinned, keeps KeepAlive of them in order of recent
    ///   use (LastUsed) and unloads the rest.
    /// </summary>
    procedure UnloadIdle;

    /// <summary>Returns the shared form manager singleton. Creates it if it does not exist yet.</summary>
    class property Instance: TFormManager read GetInstance;

    /// <summary>
    ///   Maximum number of idle packages UnloadIdle keeps resident (LRU, most recently used first).
    ///   The default 0 is the backward compatible behavior (unload all unpinned idle packages).
    /// </summary>
    property KeepAlive: Integer read FKeepAlive write FKeepAlive;
    /// <summary>
    /// Idle time policy: unload only after this time (ms) has passed since the last form closed or the hold was
    /// released. 0 (default) means at once. Prevents repeated load and unload in flows that close the same business
    /// package and soon open it again (list, detail, list). When the time is up, a timer looks again.
    /// </summary>
    property IdleUnloadMs: Cardinal read FIdleUnloadMs write FIdleUnloadMs;
    /// <summary>
    /// Non-form hold: keeps the package from being unloaded while business package code (service objects, callbacks,
    /// threads) is in use. Releasing the returned token (nil, going out of scope) lifts it. The token remembers only the
    /// package name, so releasing it after the app ends is safe.
    /// </summary>
    function  Hold(const APackageName: string): IInterface;
    /// <summary>Number of holds on the package (0 if not loaded).</summary>
    function  HoldCount(const APackageName: string): Integer;
    /// <summary>Sum of live forms the package made and holds (0 if not loaded). Hot replacement counts them as "open
/// instances".</summary>
    function  UseCount(const APackageName: string): Integer;
    /// <summary>Loaded package. nil if none.</summary>
    function  Find(const APackageName: string): TModulePackage;
    /// <summary>
    ///   Loads a package from <c>AFileName</c> and registers it with the manager. If already loaded, returns that one
    ///   (the file is not looked at). Used when the update manager loads from a new release's version folder.
    /// </summary>
    function  LoadFrom(const APackageName, AFileName: string): TModulePackage;
    /// <summary>
    ///   Unloads that package now if there are no forms or holds (<c>OnUnload</c>, remove guards, clean residue,
    ///   UnloadPackage). True even if not loaded. If in use, does not unload and returns False.
    /// </summary>
    /// <remarks>Warning: call it only where that package's code is not on the call stack (from a place queued in the
    /// message loop).</remarks>
    function  UnloadNow(const APackageName: string): Boolean;
    /// <summary>Called when a hold token is released (internal: do not call directly).</summary>
    procedure ReleaseHold(const AKey: string);
    /// <summary>The singleton if it exists, otherwise nil (does not create it: used by hold tokens during
/// shutdown).</summary>
    class function InstanceIfAny: TFormManager; static;
    /// <summary>Directory to find package files. Default is the executable's folder (TAppInfo.Paths.ExeDir).</summary>
    property ModulePath: string read FModulePath write FModulePath;
    /// <summary>Extension of package files. Default <c>.fpl</c>. A dot is added if missing. Used only when finding files
/// with the <see cref="ModulePath"/> rule.</summary>
    property PackageExtension: string read FPackageExtension write SetPackageExtension;
    /// <summary>Called right after a package is newly loaded and registered with the manager.</summary>
    property OnLoad: TModuleEvent read FOnLoad write FOnLoad;
    /// <summary>
    ///   Called <c>just before loading</c> a package (by <c>Open</c> or <c>LoadFrom</c>; not for already loaded
    ///   packages). The <c>version management point</c>: the handler can change
    ///   <see cref="TModuleLoadRequest.FileName"/> to load another version, fetch a new release here if there is one to
    ///   get, or block with <see cref="TModuleLoadRequest.Cancel"/> if unsuitable. Called <c>after</c>
    ///   <see cref="OnResolvePath"/> decides the path and <c>before</c> the file is checked.
    /// </summary>
    property OnBeforeLoad: TModuleBeforeLoadEvent read FOnBeforeLoad write FOnBeforeLoad;
    /// <summary>Called just before UnloadIdle removes an idle package from the manager and unloads it.</summary>
    property OnUnload: TModuleEvent read FOnUnload write FOnUnload;
    /// <summary>
    ///   Called when objects of that package's classes remained just before unloading and were forcibly freed.
    ///   It means the business package did not close its screens or data modules, so development mode shows a warning.
    /// </summary>
    property OnResidents: TModuleResidentsEvent read FOnResidents write FOnResidents;
    /// <summary>
    ///   Package name to full package file path. Returning an empty string uses the <c>ModulePath</c> rule. The place to
    ///   plug in a resolver (<c>TPackageResolver</c>) that looks in the update engine's version folder and fetches a new
    ///   version just before opening.
    /// </summary>
    property OnResolvePath: TFunc<string, string> read FOnResolvePath write FOnResolvePath;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Math,
  Vcl.ExtCtrls,
  System.AppInfo,
  System.Lang,
  Vcl.ModuleResidents;
{$ENDREGION}

type
  { 닫으면 해제 — 매니저가 모달리스로 만든 폼의 OnClose. 핸들러 하나를 모든 폼이 나눠 쓴다(상태가 없다). }
  TFreeOnClose = class
  public
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
  end;

var
  GFreeOnClose: TFreeOnClose;

procedure TFreeOnClose.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

{$REGION 'TModuleLoadRequest'}
constructor TModuleLoadRequest.Create(const APackageName, AFileName: string);
begin
  inherited Create;
  FPackageName := APackageName;
  FFileName := AFileName;
end;

procedure TModuleLoadRequest.Cancel(const AReason: string);
begin
  FCancelled := True;
  FReason := AReason;
end;
{$ENDREGION}

{$REGION 'TModulePackage'}
constructor TModulePackage.Create(const AModuleName, AFileName: string);
begin
  inherited Create(nil);
  FModuleName := AModuleName;
  FFileName := AFileName;
  FForms := TList<TWinForm>.Create;
  FClasses := TList<TPersistentClass>.Create;
  FHandle := LoadPackage(AFileName);
end;

destructor TModulePackage.Destroy;
begin
  { 종료순서 UAF 방지(I-2): 언로드 전에 이 패키지가 만든(아직 살아있는) 폼을 먼저 해제한다.
    그렇지 않으면 앱 종료 시 본 매니저(싱글톤)가 Vcl.WinForms 보다 먼저 파이널라이즈되어
    Application 소유 폼을 나중에 해제할 때 이미 언로드된 패키지 코드를 실행하게 되어 AV 가 난다. }
  while FForms.Count > 0 do
  begin
    FForms[0].Free;   { Notification(opRemove) 이 FForms 에서 제거 }
  end;

  { 주의: 업무 코드가 <b>직접</b> 만든 것(팝업·데이터모듈·프레임)은 FForms 에 없다.
    그대로 내리면 Application 이 소유한 채 남았다가 종료 때 언로드된 VMT 를 타고 AV 가 난다.
    내리기 전에 그 모듈 클래스의 객체를 찾아 해제하고 알린다. }
  if FHandle <> 0 then
  begin
    var LFreed := TModuleResidents.FreeAll(FHandle);
    if (Length(LFreed) > 0) and Assigned(FOnResidents) then
    begin
      FOnResidents(Self, LFreed);
    end;
  end;

  { 방어적(I-1): 모듈이 finalization 에서 UnregisterClass 를 빠뜨렸어도
    댕글링 클래스 참조가 전역 레지스트리에 남지 않도록 제거한다. }
  for var LCls in FClasses do
  begin
    UnregisterClass(LCls);
  end;

  FreeAndNil(FClasses);
  FreeAndNil(FForms);

  if FHandle <> 0 then
  begin
    UnloadPackage(FHandle);
    FHandle := 0;
  end;

  inherited;
end;

function TModulePackage.CreateForm(const AFormName: string; AFreeOnClose: Boolean): TWinForm;
begin
  Result := nil;

  var LClass := GetClass('T' + AFormName);
  if (LClass = nil) or not LClass.InheritsFrom(TWinForm) then
  begin
    Exit;
  end;

  if FClasses.IndexOf(TPersistentClass(LClass)) < 0 then
  begin
    FClasses.Add(TPersistentClass(LClass));
  end;

  { 주의: 소유자를 <c>Application</c> 으로 두지 않는다 — 폼 파일이 이름(Name)을 정하므로 같은 화면을 두 번 만들면
    "같은 이름의 컴포넌트가 이미 있다"로 실패한다. 수명은 이 패키지가 쥔다(FForms, Destroy 에서 해제). }
  Result := TWinFormClass(LClass).Create(nil);

  { 닫으면 해제 — 닫기만 하고 살아 있는 폼도 「쓰는 곳」으로 세면 패키지가 영영 내려가지 않는다. 폼 파일이나 폼 클래스가
    <c>OnClose</c> 를 이미 정했으면 그 폼의 결정을 따른다(숨기기로 했다면 그 폼은 아직 쓰이는 것이다). 모달은 매니저가
    직접 해제하므로(ShowModal) 여기서 빠진다. }
  if AFreeOnClose and not Assigned(Result.OnClose) then
  begin
    Result.OnClose := GFreeOnClose.Closing;
  end;
  FForms.Add(Result);
  Result.FreeNotification(Self);
  FLastUsed := GetTickCount64;   // 사용 시점 갱신(LRU keep-alive 판단용)
end;

function TModulePackage.GetCount: Integer;
begin
  Result := FForms.Count;
end;

function TModulePackage.InUse: Boolean;
begin
  Result := (FForms.Count > 0) or (FHolds > 0);
end;

procedure TModulePackage.AddHold;
begin
  Inc(FHolds);
  FLastUsed := GetTickCount64;
end;

procedure TModulePackage.ReleaseHold;
begin
  if FHolds > 0 then
    Dec(FHolds);
  FLastUsed := GetTickCount64;   // 유휴 시간은 마지막 사용이 끝난 때부터
  if not InUse and Assigned(FOnEmpty) then
    FOnEmpty();
end;

procedure TModulePackage.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 주의: <b>소멸 중에도 들어온다.</b> Destroy 가 FForms 를 비운 뒤 inherited 로 내려가면
    TComponent.Destroy 가 아직 남은 free-notification 을 풀며 이 경로를 다시 탄다 —
    그때 FForms 는 이미 해제돼 있다(증상: 종료할 때 AV). FreeAndNil 과 이 가드는
    <b>둘 다</b> 있어야 한다. FreeAndNil 만으로는 nil 역참조이고, 가드만으로는 필드가
    쓰레기 값이다. }
  if not Assigned(FForms) then
  begin
    Exit;
  end;

  if (AOperation = opRemove) and (AComponent is TWinForm) then
  begin
    FForms.Remove(TWinForm(AComponent));

    if FForms.Count = 0 then
      FLastUsed := GetTickCount64;   // 유휴 시간은 마지막 폼이 닫힌 때부터
    if not InUse and Assigned(FOnEmpty) then
    begin
      FOnEmpty();
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TFormManager'}
class destructor TFormManager.Destroy;
begin
  FreeAndNil(FInstance);
end;

class function TFormManager.GetInstance: TFormManager;
begin
  if FInstance = nil then
    FInstance := TFormManager.Create;

  Result := FInstance;
end;

constructor TFormManager.Create;
begin
  inherited Create;
  FPackageExtension := DEFAULT_PACKAGE_EXT;
  FHistory := TList<string>.Create;
  FHistoryIndex := -1;
  FGuards := TList<TRouteGuard>.Create;
  FItems := TObjectDictionary<string, TModulePackage>.Create([doOwnsValues]);
  FScreens := TDictionary<string, TScreenInfo>.Create;
  FKeepAlive := 0;   // 기본 0: 유휴·미고정 패키지 전부 언로드(하위 호환)
  FIdleUnloadMs := 0;

  FModulePath := TAppInfo.Paths.ExeDir;
end;

destructor TFormManager.Destroy;
begin
  FreeAndNil(FIdleTimer);
  FScreens.Free;
  { 주의: 가드를 패키지보다 먼저 놓는다 — 업무 패키지 이 단 가드(익명 함수)를 놓을 때 그 패키지의 코드(_Release)를 부르므로,
    패키지를 내린 뒤에 놓으면 종료 때 AV 가 났다. }
  FGuards.Free;
  FItems.Free;
  FHistory.Free;
  inherited;
end;

procedure TFormManager.AddGuard(AGuard: TRouteGuard);
begin
  if Assigned(AGuard) then
  begin
    FGuards.Add(AGuard);
  end;
end;

procedure TFormManager.ClearGuards;
begin
  FGuards.Clear;
end;

procedure TFormManager.RemoveGuard(AGuard: TRouteGuard);
begin
  FGuards.Remove(AGuard);
end;

procedure TFormManager.DropGuardsOf(AModule: HMODULE);
begin
  { 주의: 패키지를 내리기 전에 그 패키지 코드로 된 가드를 뗀다 — 업무 화면이 문서대로 AddGuard 를 달고 닫히면 유휴 언로드가
    곧바로 패키지를 내리는데, 가드는 남아 다음 이동에서 내려간 코드를 불러 AV 가 났다. 익명 함수는 인터페이스라 그 Invoke
    (QueryInterface·_AddRef·_Release 다음 넷째 칸)가 어느 모듈에 있는지로 가린다. }
  if AModule = 0 then
  begin
    Exit;
  end;

  for var I := FGuards.Count - 1 downto 0 do
  begin
    var LGuard := FGuards[I];
    var LIntf := PPointer(@LGuard)^;
    if LIntf = nil then
    begin
      Continue;
    end;

    var LInvoke := PPointerArray(PPointer(LIntf)^)^[3];
    if FindHInstance(LInvoke) = AModule then
    begin
      FGuards.Delete(I);
    end;
  end;
end;

{ 등록된 가드를 모두 물어본다. 하나라도 거부하면 이동하지 않는다. }
function TFormManager.CanLeave(const ATo: string): Boolean;
begin
  Result := True;

  var LFrom := CurrentRoute;
  for var LGuard in FGuards do
  begin
    LGuard(LFrom, ATo, Result);
    if not Result then
    begin
      Exit;   // 첫 거부에서 멈춘다 — 뒤 가드가 다시 True 로 되돌리지 못하게
    end;
  end;
end;

function TFormManager.CurrentRoute: string;
begin
  if (FHistoryIndex >= 0) and (FHistoryIndex < FHistory.Count) then
  begin
    Result := FHistory[FHistoryIndex];
  end
  else
  begin
    Result := '';
  end;
end;

function TFormManager.CanGoBack: Boolean;
begin
  Result := FHistoryIndex > 0;
end;

function TFormManager.CanGoForward: Boolean;
begin
  Result := (FHistory.Count > 0) and (FHistoryIndex < FHistory.Count - 1);
end;

function TFormManager.GoForward(const AParams: IValue): IValue;
begin
  Result := nil;

  if not CanGoForward then
  begin
    Exit;
  end;

  // 주의: 앞으로 가기도 가드를 지난다(AddGuard 의 약속) — 빠져 있어 미저장 확인 없이 이동했다.
  if not CanLeave(FHistory[FHistoryIndex + 1]) then
  begin
    Exit;
  end;

  Inc(FHistoryIndex);
  ShowRoute(FHistory[FHistoryIndex], AParams, Result);
end;

function TFormManager.GoBack(const AParams: IValue): IValue;
begin
  Result := nil;

  if CanGoBack and CanLeave(FHistory[FHistoryIndex - 1]) then
  begin
    { 인덱스만 뒤로 옮기고 표시한다 — Navigate 를 부르면 히스토리가 다시 잘려
      Forward 가 불가능해진다. }
    Dec(FHistoryIndex);
    ShowRoute(FHistory[FHistoryIndex], AParams, Result);
  end;
end;

procedure TFormManager.SetPackageExtension(const AValue: string);
begin
  if (AValue <> '') and (AValue[1] <> '.') then
    FPackageExtension := '.' + AValue
  else
    FPackageExtension := AValue;
end;

function TFormManager.IsLoaded(const APackageName: string): Boolean;
begin
  Result := FItems.ContainsKey(APackageName.ToLower);
end;

function TFormManager.Load(const APackageName: string): TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, Result) then
  begin
    Exit;
  end;

  { 로드 전 해석: 업데이트 엔진의 버전 폴더처럼 패키지마다 위치가 다르면 훅이 경로를 정한다(그 자리에서
    「열기 직전 업데이트」도 한다 — TPackageResolver). 빈 문자열이면 ModulePath 규칙. }
  var LFileName := '';
  if Assigned(FOnResolvePath) then
    LFileName := FOnResolvePath(APackageName);
  if LFileName = '' then
    LFileName := TPath.Combine(FModulePath, APackageName + FPackageExtension);
  Result := LoadFrom(APackageName, LFileName);
end;

function TFormManager.Find(const APackageName: string): TModulePackage;
begin
  if not FItems.TryGetValue(APackageName.ToLower, Result) then
    Result := nil;
end;

function TFormManager.UseCount(const APackageName: string): Integer;
begin
  var LPkg := Find(APackageName);
  if LPkg = nil then
    Exit(0);
  Result := LPkg.Count + LPkg.HoldCount;
end;

function TFormManager.UnloadNow(const APackageName: string): Boolean;
begin
  var LPkg := Find(APackageName);
  if LPkg = nil then
    Exit(True);
  if LPkg.InUse then
    Exit(False);
  if Assigned(FOnUnload) then
    FOnUnload(LPkg);
  DropGuardsOf(LPkg.Handle);
  FItems.Remove(APackageName.ToLower);   { doOwnsValues — 패키지 해제(UnloadPackage) }
  Result := True;
end;

function TFormManager.LoadFrom(const APackageName, AFileName: string): TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, Result) then
  begin
    Exit;
  end;
  var LFileName := AFileName;

  { 버전 관리 지점 — 처리기가 경로를 바꾸거나 막는다. 파일 확인보다 먼저라, 처리기가 새 판을 받아 놓을 수도 있다. }
  if Assigned(FOnBeforeLoad) then
  begin
    var LRequest := TModuleLoadRequest.Create(APackageName, LFileName);
    try
      FOnBeforeLoad(LRequest);
      if LRequest.Cancelled then
      begin
        raise EModuleLoadCancelled.Create(SRes(@SModuleLoadCancelledFormat, [APackageName, LRequest.Reason]));
      end;

      LFileName := LRequest.FileName;
    finally
      LRequest.Free;
    end;
  end;

  if not TFile.Exists(LFileName) then
    raise EFileNotFoundException.Create(SRes(@SModulePackageNotFound, [LFileName]));
  Result := TModulePackage.Create(APackageName, LFileName);
  Result.OnEmpty := QueueUnloadIdle;
  Result.OnResidents :=
    procedure(APackage: TModulePackage; AFreed: TArray<string>)
    begin
      if Assigned(FOnResidents) then
      begin
        FOnResidents(APackage, AFreed);
      end;
    end;
  FItems.Add(APackageName.ToLower, Result);

  if Assigned(FOnLoad) then
    FOnLoad(Result);
end;

function TFormManager.Navigate(const AScreenId: string; const AParams: IValue): IValue;
begin
  { 경로 패턴을 쓰면 화면의 Request 에 경로 파라미터가 합쳐진다 —
    'order/:id' 로 등록하고 'order/1024' 로 이동하면 Request.S['id'] = '1024'. }
  Result := nil;

  if not CanLeave(AScreenId) then
  begin
    Exit;   // 가드가 거부 — 히스토리도 건드리지 않는다
  end;

  { 새 이동은 앞쪽(Forward) 기록을 잘라내고 덧붙인다 — 브라우저와 같은 동작.
    주의: 띄우기 <b>전에</b> 기록한다 — 모달이 끝난 뒤 기록하면 그 화면 안에서 다시 이동할 때 가드의 AFrom 이 그 이전 화면이
    되고 기록이 [안쪽, 바깥쪽] 순서로 쌓여 뒤로 가기가 엉뚱한 화면으로 갔다. }
  while FHistory.Count > FHistoryIndex + 1 do
  begin
    FHistory.Delete(FHistory.Count - 1);
  end;

  FHistory.Add(AScreenId);
  FHistoryIndex := FHistory.Count - 1;

  try
    ShowRoute(AScreenId, AParams, Result);
  except
    // 띄우지 못했으면(등록 없음 등) 기록을 되돌린다.
    var LAt := FHistory.LastIndexOf(AScreenId);
    if LAt >= 0 then
    begin
      FHistory.Delete(LAt);
    end;

    FHistoryIndex := System.Math.Min(FHistoryIndex, FHistory.Count - 1);
    raise;
  end;
end;

function TFormManager.Open(const APackageName, AFormName: string): TWinForm;
begin
  Result := MakeForm(APackageName, AFormName, True);
end;

function TFormManager.MakeForm(const APackageName, AFormName: string; AFreeOnClose: Boolean): TWinForm;
begin
  Result := Load(APackageName).CreateForm(AFormName, AFreeOnClose);
  if Result = nil then
    raise EClassNotFound.Create(SRes(@SFormClassNotFound, [AFormName, APackageName]));
end;

function TFormManager.OpenScreen(const AScreenId: string): TWinForm;
begin
  var LInfo := ResolveScreen(AScreenId);
  Result := Open(LInfo.PackageName, LInfo.FormName);

  var LScreen: IScreen;
  if Supports(Result, IScreen, LScreen) then
  begin
    LScreen.ScreenActivated;
  end;
end;

procedure TFormManager.Pin(const APackageName: string);
begin
  Load(APackageName).Pinned := True;
end;

function TFormManager.GetScreenInfo(const AScreenId: string): TScreenInfo;
begin
  Result := ResolveScreen(AScreenId);
end;

function TFormManager.ShowModalForm(const APackageName, AFormName: string;
  const ABeforeShow: TProc<TWinForm>): Integer;
begin
  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if Assigned(ABeforeShow) then
    begin
      ABeforeShow(LForm);
    end;

    Result := LForm.ShowModal;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

procedure TFormManager.QueueUnloadIdle;
begin
  { 폼 파괴 콜스택에서 즉시 언로드하면 그 폼 코드가 스택에 있어 위험하므로
    메시지 루프로 지연한다(M-1). }
  TThread.ForceQueue(nil,
    procedure
    begin
      if Assigned(FInstance) then
      begin
        FInstance.UnloadIdle;
      end;
    end);
end;

procedure TFormManager.RegisterScreen(const AScreenId, APackageName, AFormName: string);
begin
  var LInfo: TScreenInfo;
  LInfo.ScreenId := AScreenId;
  LInfo.PackageName := APackageName;
  LInfo.FormName := AFormName;
  FScreens.AddOrSetValue(AScreenId.ToLower, LInfo);
end;

function TFormManager.MatchRoute(const ARoute: string; out AInfo: TScreenInfo;
  var AParams: IValue): Boolean;
begin
  Result := False;

  { ① 정확히 일치하는 등록이 있으면 그것이 이긴다 — 기존 동작(패턴 없는 ScreenId)을
    빠른 경로로 유지하기 위해서다. }
  if FScreens.TryGetValue(ARoute.ToLower, AInfo) then
  begin
    Exit(True);
  end;

  { ② 패턴 매칭 — '/' 로 자른 뒤 세그먼트 수가 같은 것만 비교한다.
    ':' 로 시작하는 세그먼트는 무엇이든 받고 그 값을 파라미터로 뽑는다. }
  var LParts := ARoute.ToLower.Split(['/']);

  for var LPair in FScreens do
  begin
    if LPair.Key.IndexOf(':') < 0 then
    begin
      Continue;   // 패턴이 아닌 등록은 ① 에서 이미 걸러졌다
    end;

    var LPatParts := LPair.Key.Split(['/']);
    if Length(LPatParts) <> Length(LParts) then
    begin
      Continue;
    end;

    { 고정 세그먼트가 모두 맞는지 먼저 확인한다 — 확인 전에 파라미터를 채우면
      뒤에서 불일치가 나왔을 때 호출자의 IValue 가 오염된다. }
    var LOk := True;
    for var I := 0 to High(LPatParts) do
    begin
      if (not LPatParts[I].StartsWith(':')) and (LPatParts[I] <> LParts[I]) then
      begin
        LOk := False;
        Break;
      end;
    end;

    if not LOk then
    begin
      Continue;
    end;

    if not Assigned(AParams) then
    begin
      AParams := TValueObject.New;
    end;

    for var I := 0 to High(LPatParts) do
    begin
      if LPatParts[I].StartsWith(':') then
      begin
        var LName := LPatParts[I].Substring(1);
        { 호출자가 이미 넣은 값은 건드리지 않는다. }
        if not AParams.Exists(LName) then
        begin
          AParams.S[LName] := LParts[I];
        end;
      end;
    end;

    AInfo := FScreens[LPair.Key];
    Exit(True);
  end;
end;

function TFormManager.ResolveScreen(const AScreenId: string): TScreenInfo;
begin
  if not FScreens.TryGetValue(AScreenId.ToLower, Result) then
  begin
    raise EClassNotFound.Create(SRes(@SScreenIdNotRegistered, [AScreenId]));
  end;
end;

function TFormManager.ShowModal(const APackageName, AFormName: string;
  const AParams: IValue): Integer;
begin
  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if LForm is TCustomForm then
      Result := TCustomForm(LForm).ShowModalWithParams(AParams)
    else
      Result := LForm.ShowModal;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

function TFormManager.ShowModal(const APackageName, AFormName: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  AResponse := nil;

  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if LForm is TCustomForm then
    begin
      Result := TCustomForm(LForm).ShowModalWithParams(AParams);
      { Response 는 폼을 Free 하기 전에 읽는다 — IValue 는 인터페이스이므로
        폼 해제 후에도 이 참조는 유효하다(M-3). }
      AResponse := TCustomForm(LForm).Response;
    end
    else
    begin
      Result := LForm.ShowModal;
    end;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

function TFormManager.ShowModalScreen(const AScreenId: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  var LInfo := ResolveScreen(AScreenId);
  Result := ShowModal(LInfo.PackageName, LInfo.FormName, AParams, AResponse);
end;

function TFormManager.ShowRoute(const ARoute: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  { 주의: 찾은 등록(LInfo)으로 띄운다 — 화면 ID 로 다시 찾으면 정확히 일치하는 키만 보므로 'order/:id' 로 등록한 화면에
    'order/1024' 로 가면 늘 「등록되지 않은 화면」 예외였다. 뒤로·앞으로 가기도 이 길로 경로 파라미터를 되살린다. }
  var LInfo: TScreenInfo;
  var LParams := AParams;
  if not MatchRoute(ARoute, LInfo, LParams) then
  begin
    LInfo := ResolveScreen(ARoute);   // 없으면 같은 예외
  end;

  Result := ShowModal(LInfo.PackageName, LInfo.FormName, LParams, AResponse);
end;

type
  { 점유 토큰 — 패키지 객체가 아니라 이름을 쥔다(매니저·패키지가 먼저 사라져도 놓을 때 안전). }
  TModuleHold = class(TInterfacedObject)
  strict private
    FName: string;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
  end;

constructor TModuleHold.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

destructor TModuleHold.Destroy;
begin
  var LMgr := TFormManager.InstanceIfAny;
  if Assigned(LMgr) then
    LMgr.ReleaseHold(FName);
  inherited;
end;

class function TFormManager.InstanceIfAny: TFormManager;
begin
  Result := FInstance;
end;

function TFormManager.Hold(const APackageName: string): IInterface;
begin
  Load(APackageName).AddHold;
  Result := TModuleHold.Create(APackageName.ToLower);
end;

procedure TFormManager.ReleaseHold(const AKey: string);
var
  LPkg: TModulePackage;
begin
  if FItems.TryGetValue(AKey, LPkg) then
    LPkg.ReleaseHold;   // 비면 OnEmpty → QueueUnloadIdle
end;

function TFormManager.HoldCount(const APackageName: string): Integer;
var
  LPkg: TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, LPkg) then
    Result := LPkg.HoldCount
  else
    Result := 0;
end;

procedure TFormManager.IdleTimerTick(Sender: TObject);
begin
  TTimer(FIdleTimer).Enabled := False;
  UnloadIdle;
end;

procedure TFormManager.Unpin(const APackageName: string);
begin
  var LPackage: TModulePackage;
  if FItems.TryGetValue(APackageName.ToLower, LPackage) then
  begin
    LPackage.Pinned := False;
  end;
end;

procedure TFormManager.UnloadIdle;
begin
  // 언로드 후보: Count=0 & 미고정. 그 중 LastUsed 최신 FKeepAlive 개는 상주(thrash 방지).
  // FKeepAlive=0(기본) 이면 남기는 개수가 0 이므로 후보 전부가 언로드 대상 — 하위 호환.
  var LIdle := TList<TModulePackage>.Create;
  try
    var LNow := GetTickCount64;
    var LWait: UInt64 := 0;   // 아직 유휴 시간이 덜 찬 것 중 가장 빨리 차는 남은 시간
    for var LKey in FItems.Keys.ToArray do
    begin
      var LPkg := FItems[LKey];
      if LPkg.InUse or LPkg.Pinned then
        Continue;
      { 유휴 시간 정책 — 덜 찼으면 이번에는 남기고 타이머로 다시 본다. }
      if (FIdleUnloadMs > 0) and (LNow - LPkg.LastUsed < FIdleUnloadMs) then
      begin
        var LLeft := FIdleUnloadMs - (LNow - LPkg.LastUsed);
        if (LWait = 0) or (LLeft < LWait) then
          LWait := LLeft;
        Continue;
      end;
      LIdle.Add(LPkg);
    end;
    if LWait > 0 then
    begin
      if FIdleTimer = nil then
      begin
        FIdleTimer := TTimer.Create(nil);
        TTimer(FIdleTimer).OnTimer := IdleTimerTick;
      end;
      TTimer(FIdleTimer).Enabled := False;
      TTimer(FIdleTimer).Interval := Cardinal(LWait) + 10;
      TTimer(FIdleTimer).Enabled := True;
    end;

    LIdle.Sort(TComparer<TModulePackage>.Construct(
      function(const A, B: TModulePackage): Integer
      begin
        Result := -CompareValue(A.LastUsed, B.LastUsed);   // 최신 먼저
      end));

    // 앞 FKeepAlive 개는 남기고 나머지 언로드. 음수 KeepAlive 는 0 으로 클램프(LIdle[-1] 범위오류 방지).
    for var I := System.Math.Max(FKeepAlive, 0) to LIdle.Count - 1 do
    begin
      if Assigned(FOnUnload) then
      begin
        FOnUnload(LIdle[I]);
      end;

      DropGuardsOf(LIdle[I].Handle);
      FItems.Remove(LIdle[I].ModuleName.ToLower);   { doOwnsValues — 패키지 해제(UnloadPackage) }
    end;
  finally
    LIdle.Free;
  end;
end;
{$ENDREGION}

var
  ModuleManagerResStrings: array[0..2] of TResStringItem;

initialization
  ModuleManagerResStrings[0].Res := @SModulePackageNotFound; ModuleManagerResStrings[0].Name := 'SModulePackageNotFound';
  ModuleManagerResStrings[1].Res := @SFormClassNotFound; ModuleManagerResStrings[1].Name := 'SFormClassNotFound';
  ModuleManagerResStrings[2].Res := @SScreenIdNotRegistered; ModuleManagerResStrings[2].Name := 'SScreenIdNotRegistered';
  RegisterLangStrings('Vcl.ModuleManager', ModuleManagerResStrings);
  GFreeOnClose := TFreeOnClose.Create;

finalization
  FreeAndNil(GFreeOnClose);
  UnregisterLangStrings(ModuleManagerResStrings);

end.
