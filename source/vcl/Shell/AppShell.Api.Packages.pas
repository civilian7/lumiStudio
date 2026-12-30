/// <summary>
///   Contracts of the business screen package and add-on state services: bringing to the latest when opening, state of
///   loaded packages, list of loaded add-ons.
/// </summary>
/// <remarks>
///   <para>Packages are received as content-addressed blobs and a signed manifest, put in a version folder, and then
///   <c>current.json</c> is changed atomically. On top of that, this contract only asks "let me open this
///   screen".</para>
///   <para>Warning: unlike Delphi, two packages containing the same unit cannot be loaded: a loaded package must be
///   unloaded before the new version is loaded. So if there are open instances, <c>EnsureCurrent</c> asks the user or
///   defers with <c>spsPending</c>.</para>
///   <para>Warning: version rule: published GUIDs and method order are not changed. To extend, make <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Packages;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  AppShell.Api.Contrib;
{$ENDREGION}

type
  /// <summary>Update policy when opening.</summary>
  TUpdatePolicy = (
    /// <summary>If the new version arrives within the time budget, opens with it; otherwise with the installed one
/// (default).</summary>
    supBudget,
    /// <summary>Waits until the new version is received (<c>mandatory</c> or below <c>minVersion</c>).</summary>
    supWaitLatest,
    /// <summary>Opens with the installed one without checking (offline).</summary>
    supInstalledOnly
  );

  /// <summary>State of one package.</summary>
  TPackageState = (
    /// <summary>Not in the catalog.</summary>
    spsUnknown,
    /// <summary>In the catalog but not downloaded.</summary>
    spsNotInstalled,
    /// <summary>Downloaded and not loaded.</summary>
    spsInstalled,
    /// <summary>Loaded.</summary>
    spsLoaded,
    /// <summary>Being downloaded or replaced.</summary>
    spsUpdating,
    /// <summary>The new version applies at the next start.</summary>
    spsPending,
    /// <summary>The last attempt failed.</summary>
    spsFailed,
    /// <summary>The failed version is in the quarantine list.</summary>
    spsQuarantined
  );

  /// <summary>A package operation in progress.</summary>
  IPackageOperation = interface
    ['{E017915B-679C-4E4D-A951-6802979E03A7}']
    /// <summary>Package ID.</summary>
    function  PackageId: string;
    /// <summary>Progress (0~100). -1 if unknown.</summary>
    function  Progress: Integer;
    /// <summary>Whether it has finished (success, failure or cancel).</summary>
    function  Finished: Boolean;
    /// <summary>Cancels. Blobs already received remain.</summary>
    procedure Cancel;
  end;

  /// <summary>Receives that an operation has finished: called on the main thread.</summary>
  IPackageReady = interface
    ['{A56C69B0-F5B8-4A44-A7AB-DD8F1F1A2D71}']
    /// <summary>The operation has finished.</summary>
    /// <param name="AOperation">The finished operation.</param>
    /// <param name="ASucceeded">Whether the screen can now be opened.</param>
    /// <param name="AMessage">Reason for failure (text to show the user).</param>
    procedure PackageReady(const AOperation: IPackageOperation; ASucceeded: Boolean; const AMessage: string);
  end;

  /// <summary>Receives changes of package lifetime.</summary>
  IPackageNotifier = interface(INotifier)
    ['{1C972FF2-F049-4AF0-AC4D-F3AB15C0A212}']
    /// <summary>Right before replacing with the new version (before closing open instances).</summary>
    procedure BeforeUpdate(const APackageId: string);
    /// <summary>Replaced with the new version.</summary>
    procedure AfterUpdate(const APackageId, AVersion: string);
    /// <summary>Loaded.</summary>
    procedure PackageLoaded(const APackageId: string);
    /// <summary>Unloaded.</summary>
    procedure PackageUnloaded(const APackageId: string);
    /// <summary>Failed (after rolling back).</summary>
    procedure PackageFailed(const APackageId, AMessage: string);
  end;

  /// <summary>Where the manifest and blobs come from (HTTP distribution server or folder).</summary>
  IUpdateProvider = interface
    ['{135ABF2C-E6F8-482B-A2AC-A9B233A33870}']
    /// <summary>Provider name (for logs).</summary>
    function  Name: string;
    /// <summary>Gets the signed manifest.</summary>
    /// <param name="AETag">Previous ETag. If the same, it is not downloaded.</param>
    /// <param name="ANewETag">New ETag.</param>
    /// <param name="AManifest">Received manifest (signature envelope JSON). Empty if unchanged.</param>
    /// <returns>True if reached (even when unchanged). False if offline.</returns>
    function  FetchManifest(const AETag: string; out ANewETag, AManifest: string): Boolean;
    /// <summary>Downloads one blob to a file. The caller verifies the hash.</summary>
    function  FetchBlob(const ASha256, ADestFile: string): Boolean;
  end;

  /// <summary>Business screen packages.</summary>
  IPackageServices = interface
    ['{7ED0B986-2DD8-4DFA-88C7-64F3ABDB1FA7}']
    /// <summary>
    ///   Brings the package that provides the screen code up to date according to the policy and loads it. Downloaded
    ///   on a worker and loaded on the main thread.
    /// </summary>
    /// <param name="AScreenCode">Screen code to open.</param>
    /// <param name="APolicy">Policy.</param>
    /// <param name="ADone">Whom to call when finished. If nil, no notification.</param>
    /// <returns>The operation. A finished operation if already current and loaded.</returns>
    function  EnsureCurrent(const AScreenCode: string; APolicy: TUpdatePolicy;
      const ADone: IPackageReady): IPackageOperation;
    /// <summary>Package state.</summary>
    function  State(const APackageId: string): TPackageState;
    /// <summary>Installed version. An empty string if none.</summary>
    function  InstalledVersion(const APackageId: string): string;
    /// <summary>Current provider.</summary>
    function  Provider: IUpdateProvider;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IPackageNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>State of one add-on.</summary>
  TAddOnState = (
    /// <summary>Loaded and <c>Initialize</c> completed.</summary>
    sasLoaded,
    /// <summary>Failed while loading or in <c>Initialize</c> and was isolated.</summary>
    sasFailed,
    /// <summary>Turned off by the user.</summary>
    sasDisabled,
    /// <summary>Leftovers remain, so it is left out on the next run.</summary>
    sasPendingRemoval,
    /// <summary>On but not loaded now (not loaded yet or unloaded on request).</summary>
    sasUnloaded
  );

  /// <summary>Information of one loaded add-on.</summary>
  TAddOnInfo = record
    /// <summary>Add-on ID.</summary>
    Id: string;
    /// <summary>BPL path.</summary>
    ModulePath: string;
    /// <summary>Version.</summary>
    Version: string;
    /// <summary>State.</summary>
    State: TAddOnState;
    /// <summary>Reason for failure or hold.</summary>
    Message: string;
  end;

  /// <summary>Receives changes of add-on lifetime.</summary>
  IAddOnNotifier = interface(INotifier)
    ['{5324A882-CA9C-475C-A98E-D09A56FF9648}']
    /// <summary>The add-on was loaded and <c>Initialize</c> completed.</summary>
    procedure AddOnLoaded(const AId: string);
    /// <summary>The add-on was unloaded.</summary>
    procedure AddOnUnloaded(const AId: string);
    /// <summary>The add-on failed and was isolated.</summary>
    procedure AddOnFailed(const AId, AMessage: string);
  end;

  /// <summary>List and state of loaded add-ons.</summary>
  IAddOnServices = interface
    ['{B609F46D-4291-45A6-ADE1-2AFA31F522E8}']
    /// <summary>Number of known add-ons (including failed and held ones).</summary>
    function  Count: Integer;
    /// <summary>Information of the add-on of that number (from 0).</summary>
    function  Info(AIndex: Integer): TAddOnInfo;
    /// <summary>Finds by ID.</summary>
    function  Find(const AId: string; out AInfo: TAddOnInfo): Boolean;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IAddOnNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

implementation

end.
