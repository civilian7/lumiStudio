/// <summary>
///   Contracts of the session, menu, run and permission services: logged-in user and token, server menu model, menu
///   execution, per-screen permissions and audit.
/// </summary>
/// <remarks>
///   <para>Warning: <b>client permission checks are UX.</b> The server judges every request again with the same
///   session: the contracts here only decide what to show and lock, and are not a security boundary.</para>
///   <para>Warning: tokens are not put in responses, logs or settings. Web screens are given only a one-time ticket
///   (<c>ExchangeTicket</c>).</para>
///   <para>Warning: version rule: published GUIDs and method order are not changed. To extend, make <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Session;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Value,
  AppShell.Permissions,
  AppShell.Api.Contrib;
{$ENDREGION}

const
  /// <summary>Run kind: business screen (registry → obtain package → open).</summary>
  LAUNCH_MODULE = 'module';
  /// <summary>Run kind: web screen.</summary>
  LAUNCH_WEB = 'web';
  /// <summary>Run kind: external program in the allow list.</summary>
  LAUNCH_EXEC = 'exec';
  /// <summary>Run kind: shell command.</summary>
  LAUNCH_COMMAND = 'command';
  /// <summary>Run kind: address opened in the system browser (http and https only).</summary>
  LAUNCH_URL = 'url';

type
  /// <summary>Logged-in user (minimum information for display and placeholders).</summary>
  TSessionUser = record
    /// <summary>User ID. Empty before login.</summary>
    Id: string;
    /// <summary>Display name.</summary>
    Name: string;
    /// <summary>Department code (<c>{user.dept}</c>).</summary>
    Dept: string;
    /// <summary>Role names.</summary>
    Roles: TArray<string>;
    /// <summary>Whether it is before login (ID empty).</summary>
    function IsEmpty: Boolean;
  end;

  /// <summary>
  ///   Token provider: part of the session provider. The access token is kept only in memory, and storing the refresh
  ///   token is up to the implementation.
  /// </summary>
  ITokenProvider = interface
    ['{388F17F8-D42F-45E7-A04B-7C0F8469BD93}']
    /// <summary>Access token for that audience. If close to expiry, it is renewed and then given. An empty string if
/// none.</summary>
    function  AccessTokenFor(const AAudience: string): string;
    /// <summary>Renews the token now. False on failure (login again needed).</summary>
    function  Refresh: Boolean;
    /// <summary>
    ///   Gets a one-time ticket (short-lived, bound to the origin) to pass to a web origin. An empty string on failure.
    /// </summary>
    /// <param name="AOrigin">Web origin the ticket will be used at (<c>https://bi.example</c>): must match
    /// exactly.</param>
    function  ExchangeTicket(const AOrigin: string): string;
    /// <summary>Discards the token (logout).</summary>
    procedure Revoke;
  end;

  /// <summary>Receives changes of the session.</summary>
  ISessionNotifier = interface(INotifier)
    ['{1D0E6134-06E7-4942-AAFB-979EE0782C1E}']
    /// <summary>Logged in (after receiving permissions and menu).</summary>
    procedure SignedIn(const AUser: TSessionUser);
    /// <summary>Right before logout: screens are still open.</summary>
    procedure SigningOut;
    /// <summary>Logged out (after clearing the context and server menu).</summary>
    procedure SignedOut;
    /// <summary>The token was renewed.</summary>
    procedure TokensRefreshed;
  end;

  /// <summary>What the login window gives the shell: ID, password and fields each business added.</summary>
  TLoginSubmission = record
    /// <summary>ID (value with leading and trailing spaces removed).</summary>
    UserId: string;
    /// <summary>Password. Warning: the shell erases it after use: the window does not keep it either.</summary>
    Password: string;
    /// <summary>
    ///   Fields each business added: a JSON object string (e.g. <c>{"site":"A병원","otp":"123456"}</c>). The session
    ///   provider merges it as is into the login body (for REST, the body of <c>POST /auth/login</c>). May be empty.
    /// </summary>
    Extra: string;
  end;

  /// <summary>
  ///   The check the shell hands to the login window. True if logged in. On failure, False and the text to show in the
  ///   window (the window's default text if empty).
  /// </summary>
  /// <remarks>Warning: the window is not closed on failure: it shows the text and takes input again. Only success and
  /// the user's cancel close the window.</remarks>
  TLoginSubmitFunc = reference to function(const ASubmission: TLoginSubmission; out AError: string): Boolean;

  /// <summary>Context the shell hands to the login window.</summary>
  TLoginContext = record
    /// <summary>App name (used in the window title and guidance).</summary>
    AppTitle: string;
    /// <summary>ID that last logged in. An empty string if unknown.</summary>
    LastUserId: string;
    /// <summary>Owner window handle. 0 before the main form is shown (right after application initialization).</summary>
    OwnerHandle: NativeUInt;
    /// <summary>Whether this is logging in again (after logout, user switch or session expiry). False the first
/// time.</summary>
    Relogin: Boolean;
  end;

  /// <summary>
  ///   Login window: its shape differs per business and place of use, so the shell calls it only through this
  ///   interface. The app implements it and swaps it in with <see cref="TLoginViews.Register"/>.
  /// </summary>
  /// <remarks>
  ///   <para>Contract: shows the window and calls <c>ASubmit</c> every time the user submits. If False, shows the text
  ///   and <b>keeps the window</b>. If True, closes and returns True. False if the user cancels.</para>
  ///   <para>Warning: fields taken besides ID and password (hospital choice, OTP, department and so on) go into
  ///   <c>Extra</c> as JSON: the shell does not know their meaning and passes them to the server as is.</para>
  ///   <para>Warning: show it modally. Before the main form there is no owner window (<c>OwnerHandle = 0</c>): the
  ///   window must appear on the taskbar.</para>
  ///   <para>Warning: give the password field a button to check what is being typed: the default window uses the eye
  ///   button of <c>TPasswordEdit</c>.</para>
  /// </remarks>
  ILoginView = interface
    ['{7C1E5B2A-4D93-4F0E-B8A6-2E9D41C7F350}']
    /// <summary>Shows the window and takes input until success or cancel. True if logged in.</summary>
    function  Execute(const AContext: TLoginContext; const ASubmit: TLoginSubmitFunc): Boolean;
  end;

  /// <summary>Login window registry: the window the app registered, or the default window if none (the business shell
/// attaches it).</summary>
  TLoginViews = class
  strict private
    class var FFactory: TFunc<ILoginView>;
    class var FDefaultFactory: TFunc<ILoginView>;
  public
    /// <summary>Registers the app's login window. nil goes back to the default window. Call before the login that comes
/// before the main form.</summary>
    class procedure Register(const AFactory: TFunc<ILoginView>); static;
    /// <summary>Attaches the default window (when the business shell package is loaded). Apps do not call it.</summary>
    class procedure RegisterDefault(const AFactory: TFunc<ILoginView>); static;
    /// <summary>Creates one window to use: the registered one, or the default window if none. nil if neither.</summary>
    class function  CreateView: ILoginView; static;
  end;

  /// <summary>Login session.</summary>
  ISessionServices = interface
    ['{EFF8827E-3BF2-4D96-93FE-9E2390292784}']
    /// <summary>Current user. An empty record before login.</summary>
    function  User: TSessionUser;
    /// <summary>Whether logged in.</summary>
    function  IsSignedIn: Boolean;
    /// <summary>Shows the login window and logs in. False on cancel or failure.</summary>
    function  SignIn: Boolean;
    /// <summary>Logs out (asks <c>CanClose</c> of open screens first).</summary>
    procedure SignOut;
    /// <summary>Gets permissions and menu from the server again. False on failure (keeps the current ones).</summary>
    function  Refresh: Boolean;
    /// <summary>Access token for that audience (same as <c>Tokens.AccessTokenFor</c>).</summary>
    function  AccessTokenFor(const AAudience: string): string;
    /// <summary>Token provider. nil before login.</summary>
    function  Tokens: ITokenProvider;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: ISessionNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>How a screen is opened (<c>open.mode</c> of a menu item).</summary>
  /// <remarks>Warning: do not change the order: stored values and add-ons may hold it by ordinal. New values are added
  /// at the end.</remarks>
  TOpenMode = (
    /// <summary>Placed as a tab on a workspace host (<c>tab</c>). The host is <see cref="TLaunchSpec.Host"/>, or the
/// active host if empty.</summary>
    somTab,
    /// <summary>A new floating workspace window (has tabs, so other screens can be dragged in,
/// <c>window</c>).</summary>
    somWindow,
    /// <summary>Modal window (<c>dialog</c>): blocks other windows until closed. Holds one screen without a tab
/// strip.</summary>
    somDialog,
    /// <summary>If already open, brings it forward; otherwise <c>somTab</c> (<c>singleton</c>).</summary>
    somSingleton,
    /// <summary>Ordinary window (<c>standalone</c>): an independent window holding one screen without a tab strip. Does
/// not accept other screens.</summary>
    somStandalone
  );

  /// <summary>What to run and how: the same content as <c>launch</c> and <c>open</c> of a menu item.</summary>
  TLaunchSpec = record
    /// <summary>Menu ID that produced this run. Empty when called directly from code.</summary>
    MenuId: string;
    /// <summary>Run kind (<c>LAUNCH_*</c> or a kind an add-on registered).</summary>
    Kind: string;
    /// <summary>Target: whichever of screen code, URL template, command ID or allow list key fits the kind.</summary>
    Target: string;
    /// <summary>Screen code used for permission and registry (when the target is a URL, as for web screens).</summary>
    Screen: string;
    /// <summary>Parameters. nil if none.</summary>
    Params: IValue;
    /// <summary>External run arguments (quoted element by element).</summary>
    Args: TArray<string>;
    /// <summary>Allowed origin of a web screen.</summary>
    Origins: TArray<string>;
    /// <summary>How to open.</summary>
    OpenMode: TOpenMode;
    /// <summary>Monitor (<c>main</c>, <c>cursor</c>, <c>last</c> or a number). If empty, the active host.</summary>
    Monitor: string;
    /// <summary>
    ///   Name of the host to place the tab on (<c>somTab</c>, <c>somSingleton</c>). If empty, the active host;
    ///   <c>main</c> is the main window; otherwise a host the app put on a sub form
    ///   (<c>TWorkspaceHostView.HostName</c>).
    /// </summary>
    Host: string;
    /// <summary>If the same screen is already open, brings it forward instead of opening a new one (looks at all
/// hosts).</summary>
    ActivateExisting: Boolean;
    /// <summary>Creates from kind and target.</summary>
    class function Make(const AKind, ATarget: string): TLaunchSpec; static;
    /// <summary>Opens a business screen.</summary>
    class function ForScreen(const AScreenCode: string; const AParams: IValue = nil): TLaunchSpec; static;
    /// <summary>Opens a web screen.</summary>
    class function ForWeb(const AScreenCode, AUrl: string; const AOrigins: TArray<string>): TLaunchSpec; static;
    /// <summary>Runs a shell command.</summary>
    class function ForCommand(const ACommandId: string; const AParams: IValue = nil): TLaunchSpec; static;
    /// <summary>Opens an address in the system browser.</summary>
    class function ForUrl(const AUrl: string): TLaunchSpec; static;
    /// <summary>Launches an external program in the allow list.</summary>
    class function ForExec(const AApp: string; const AArgs: TArray<string>): TLaunchSpec; static;
  end;

  /// <summary>Takes care of one run kind: implemented when an add-on adds its own kind.</summary>
  IMenuRunner = interface
    ['{875B4FB0-4B2A-4F71-802B-64E7A1CCCA54}']
    /// <summary>Runs. The shell has already done the permission check. False if it could not run.</summary>
    function  Run(const ASpec: TLaunchSpec): Boolean;
  end;

  /// <summary>Menu execution: dispatched to the runner of each kind.</summary>
  ILaunchServices = interface
    ['{A83CD646-53FD-4C19-9838-8F0924358D77}']
    /// <summary>Adds a runner for a run kind. If the same kind exists, the later one wins.</summary>
    function  RegisterRunner(const AKind: string; const ARunner: IMenuRunner): IContribution;
    /// <summary>Whether there is a runner of that kind (if not, menu items of that kind are locked).</summary>
    function  HasRunner(const AKind: string): Boolean;
    /// <summary>Runs by menu ID: looks at the current definition and permissions again. False if it could not
/// run.</summary>
    function  Launch(const AMenuId: string): Boolean; overload;
    /// <summary>Runs by run specification. False if it could not run.</summary>
    function  Launch(const ASpec: TLaunchSpec): Boolean; overload;
  end;

  /// <summary>Receives that permissions changed.</summary>
  IPermissionNotifier = interface(INotifier)
    ['{D9F66050-D282-460A-90FF-B2A9972DA6E9}']
    /// <summary>Permissions changed (login again, role switch, refresh).</summary>
    procedure PermissionsChanged(ARevision: Int64);
  end;

  /// <summary>
  ///   Permissions of one screen: the shell makes it with the <b>code used when opening</b> the screen (correct even
  ///   when the same form is opened under several codes).
  /// </summary>
  IScreenPermissions = interface
    ['{4E7515EA-234D-4235-902A-0C89F72B2864}']
    /// <summary>Screen code these permissions refer to.</summary>
    function  Screen: string;
    /// <summary>Whether a standard action is allowed.</summary>
    function  Can(AAction: TPermissionAction): Boolean;
    /// <summary>Whether a screen-specific key (<c>approve</c> and so on) is allowed.</summary>
    function  CanEx(const AKey: string): Boolean;
    /// <summary>Like <c>Can</c>, but leaves an audit record when denied.
/// <c>if not Perms.Require(paDelete) then Exit;</c></summary>
    function  Require(AAction: TPermissionAction): Boolean;
    /// <summary>Whether that name is in the server lock list.</summary>
    function  Locked(const AName: string): Boolean;
    /// <summary>Revision of the permission document.</summary>
    function  Revision: Int64;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IPermissionNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>Audit record categories: only denied attempts are recorded.</summary>
  TAuditKind = (
    /// <summary><c>Require</c> was denied.</summary>
    sakRequireDenied,
    /// <summary>Tried to run a blocked command.</summary>
    sakCommandBlocked,
    /// <summary>Menu execution was denied by permission.</summary>
    sakMenuDenied,
    /// <summary>External execution was denied by the allow list or signature check.</summary>
    sakExecDenied
  );

  /// <summary>One audit record.</summary>
  /// <remarks>Warning: mask personal information before putting it in (the <c>TContextKey.Pii</c> rule): the sinks
  /// send it to the server as is.</remarks>
  TAuditEntry = record
    /// <summary>Category.</summary>
    Kind: TAuditKind;
    /// <summary>User ID.</summary>
    UserId: string;
    /// <summary>Screen code (empty if none).</summary>
    Screen: string;
    /// <summary>Action name (<c>delete</c>, <c>approve</c>, command ID, allow list key).</summary>
    Action: string;
    /// <summary>Additional description.</summary>
    Detail: string;
    /// <summary>Time it happened (UTC).</summary>
    At: TDateTime;
    /// <summary>Creates a record with the current time.</summary>
    class function Make(AKind: TAuditKind; const AUserId, AScreen, AAction: string;
      const ADetail: string = ''): TAuditEntry; static;
  end;

  /// <summary>Receives audit records (the default is the log; sending to a server is plugged in by the app).</summary>
  IAuditSink = interface
    ['{19795735-C0ED-4C7D-AD99-0E8B27C57D42}']
    /// <summary>Receives one record. Even if it raises an exception, other sinks and the original action
/// continue.</summary>
    procedure Audit(const AEntry: TAuditEntry);
  end;

  /// <summary>Permission service: per-screen permissions, provider, audit.</summary>
  IPermissionServices = interface
    ['{B528883F-D95E-4309-9528-2C13183743D2}']
    /// <summary>Permissions of that screen code.</summary>
    function  ForScreen(const AScreenCode: string): IScreenPermissions;
    /// <summary>Current permission provider (same as <c>Permissions</c>).</summary>
    function  Provider: IPermissionProvider;
    /// <summary>Revision of the current permission document.</summary>
    function  Revision: Int64;
    /// <summary>Specific keys the screen declared (manifest and <c>DeclareScreenPermissions</c>).</summary>
    function  DeclaredActions(const AScreenCode: string): TArray<string>;
    /// <summary>Adds an audit sink.</summary>
    function  AddAuditSink(const ASink: IAuditSink): IContribution;
    /// <summary>Sends an audit record to all sinks.</summary>
    procedure Audit(const AEntry: TAuditEntry);
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IPermissionNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils;
{$ENDREGION}

function TSessionUser.IsEmpty: Boolean;
begin
  Result := Id = '';
end;

{$REGION 'TLoginViews'}

class procedure TLoginViews.Register(const AFactory: TFunc<ILoginView>);
begin
  FFactory := AFactory;
end;

class procedure TLoginViews.RegisterDefault(const AFactory: TFunc<ILoginView>);
begin
  FDefaultFactory := AFactory;
end;

class function TLoginViews.CreateView: ILoginView;
begin
  Result := nil;
  if Assigned(FFactory) then
  begin
    Result := FFactory();
  end;

  if not Assigned(Result) and Assigned(FDefaultFactory) then
  begin
    Result := FDefaultFactory();
  end;
end;

{$ENDREGION}

{$REGION 'TLaunchSpec'}

class function TLaunchSpec.Make(const AKind, ATarget: string): TLaunchSpec;
begin
  Result := Default(TLaunchSpec);
  Result.Kind := AKind;
  Result.Target := ATarget;
  Result.OpenMode := somTab;
end;

class function TLaunchSpec.ForScreen(const AScreenCode: string; const AParams: IValue): TLaunchSpec;
begin
  Result := Make(LAUNCH_MODULE, AScreenCode);
  Result.Screen := AScreenCode;
  Result.Params := AParams;
end;

class function TLaunchSpec.ForWeb(const AScreenCode, AUrl: string; const AOrigins: TArray<string>): TLaunchSpec;
begin
  Result := Make(LAUNCH_WEB, AUrl);
  Result.Screen := AScreenCode;
  Result.Origins := AOrigins;
end;

class function TLaunchSpec.ForCommand(const ACommandId: string; const AParams: IValue): TLaunchSpec;
begin
  Result := Make(LAUNCH_COMMAND, ACommandId);
  Result.Params := AParams;
end;

class function TLaunchSpec.ForUrl(const AUrl: string): TLaunchSpec;
begin
  Result := Make(LAUNCH_URL, AUrl);
end;

class function TLaunchSpec.ForExec(const AApp: string; const AArgs: TArray<string>): TLaunchSpec;
begin
  Result := Make(LAUNCH_EXEC, AApp);
  Result.Args := AArgs;
end;

{$ENDREGION}

class function TAuditEntry.Make(AKind: TAuditKind; const AUserId, AScreen, AAction,
  ADetail: string): TAuditEntry;
begin
  Result.Kind := AKind;
  Result.UserId := AUserId;
  Result.Screen := AScreen;
  Result.Action := AAction;
  Result.Detail := ADetail;
  Result.At := TTimeZone.Local.ToUniversalTime(Now);
end;

end.
