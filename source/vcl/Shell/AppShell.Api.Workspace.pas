/// <summary>
///   Contract of the workspace service: hosts that hold screens (main and floating windows), moving screens, saving and
///   restoring the layout.
/// </summary>
/// <remarks>
///   <para>All hosts are the same workspace. Each host has a layout tree (<c>AppShell.LayoutTree</c>), and one tab is
///   one screen instance. The host ID is the same as the shell core's work window ID
///   (<c>IAppShellWindows</c>).</para>
///   <para>Warning: moving a screen does not recreate it: instance ID, state and subscriptions stay as they are.
///   Work-window-scope context does not follow the screen; after a move it sees the new host's values.</para>
///   <para>Warning: this unit does not use VCL: the host window itself is made by the shell (the vclshell
///   package).</para>
///   <para>Warning: version rule: published GUIDs and method order are not changed. To extend, make <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Workspace;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  AppShell.Api.Contrib,
  AppShell.Api.Session,
  AppShell.LayoutTree;
{$ENDREGION}

type
  /// <summary>Kind of place to put a screen.</summary>
  TDropKind = (
    /// <summary>As a tab inside a group.</summary>
    sdkIntoGroup,
    /// <summary>By raising a new group beside a group.</summary>
    sdkSplitGroup,
    /// <summary>To a new floating host.</summary>
    sdkNewHost
  );

  /// <summary>Where to put a screen (used by drag and drop, keyboard commands and restore).</summary>
  TDropSpec = record
    /// <summary>Kind.</summary>
    Kind: TDropKind;
    /// <summary>Target group number (<c>sdkIntoGroup</c>, <c>sdkSplitGroup</c>). If 0, the active group.</summary>
    GroupId: Integer;
    /// <summary>Tab position (<c>sdkIntoGroup</c>). If -1, the end.</summary>
    Index: Integer;
    /// <summary>Side where the new group stands (<c>sdkSplitGroup</c>).</summary>
    Side: TLayoutSide;
    /// <summary>Monitor number (<c>sdkNewHost</c>). If -1, the monitor with the cursor.</summary>
    Monitor: Integer;
    /// <summary>Position of the new host (<c>sdkNewHost</c>, screen coordinates). If empty, at the cursor position with
/// the original group size.</summary>
    Bounds: TRect;
    /// <summary>Places it as a tab inside a group.</summary>
    class function IntoGroup(AGroupId: Integer = 0; AIndex: Integer = -1): TDropSpec; static;
    /// <summary>Places it by raising a new group beside a group.</summary>
    class function SplitGroup(AGroupId: Integer; ASide: TLayoutSide): TDropSpec; static;
    /// <summary>Places it on a new floating host.</summary>
    class function NewHost(AMonitor: Integer = -1): TDropSpec; overload; static;
    /// <summary>Makes a new floating host at that position and places it there.</summary>
    class function NewHost(AMonitor: Integer; const ABounds: TRect): TDropSpec; overload; static;
  end;

  /// <summary>One top-level window holding screens (main or floating window).</summary>
  IWorkspaceHost = interface
    ['{C4C966A1-DC30-424A-AEB7-9CCE9493DB34}']
    /// <summary>Host ID (= the shell core's work window ID).</summary>
    function  Id: Integer;
    /// <summary>Whether it is the main shell form.</summary>
    function  IsMain: Boolean;
    /// <summary>Number of the monitor it is on now.</summary>
    function  Monitor: Integer;
    /// <summary>Screen instance IDs it holds (in layout tree order).</summary>
    function  Screens: TArray<Integer>;
    /// <summary>Brings it forward and activates it.</summary>
    procedure Activate;
    /// <summary>
    ///   Closes it. A floating window returns its screens to the main one under the default policy. The main one tries
    ///   to end the app. False if a screen refuses to close.
    /// </summary>
    function  Close: Boolean;
  end;

  /// <summary>Receives changes of the workspace.</summary>
  IWorkspaceNotifier = interface(INotifier)
    ['{AEBD1F9C-53FA-45B5-BE98-DDE961074090}']
    /// <summary>A host was created.</summary>
    procedure HostCreated(const AHost: IWorkspaceHost);
    /// <summary>A host is about to close. Setting <c>ACanClose</c> to False blocks it.</summary>
    procedure HostClosing(const AHost: IWorkspaceHost; var ACanClose: Boolean);
    /// <summary>A host was closed.</summary>
    procedure HostClosed(AHostId: Integer);
    /// <summary>A screen was moved to another host (both IDs are the same for a move within one host).</summary>
    procedure ScreenMoved(AInstanceId, AFromHostId, AToHostId: Integer);
    /// <summary>A screen was activated (the last one across hosts).</summary>
    procedure ScreenActivated(AInstanceId: Integer);
    /// <summary>The layout was restored.</summary>
    procedure LayoutRestored;
  end;

  /// <summary>
  ///   (Optional) State the screen wants carried in the saved layout: implemented by the screen. When the same screen
  ///   is restored on the next run, the received text is given back.
  /// </summary>
  /// <remarks>Warning: do not put personal information or tokens in the text: the layout document stays in plain text
  /// in the settings file.</remarks>
  IScreenState = interface
    ['{F6DA2869-F075-4DE5-9F2D-3317439833E3}']
    /// <summary>Gives the state needed for restoring (selection, scroll position, chosen tab and so on) as text. An empty
/// string if none.</summary>
    function  SaveState: string;
    /// <summary>Restores the saved state. Silently ignores an unknown shape.</summary>
    procedure RestoreState(const AState: string);
  end;

  /// <summary>Workspace: opening screens, hosts, moving, layout.</summary>
  IWorkspaceServices = interface
    ['{084B640E-C50D-4624-BC43-2D5BCA4722DA}']
    /// <summary>Opens a screen according to the run specification and returns the instance ID. 0 if it could not
/// open.</summary>
    function  Open(const ASpec: TLaunchSpec): Integer;
    /// <summary>The last activated screen. 0 if none.</summary>
    function  ActiveScreen: Integer;
    /// <summary>The last activated host.</summary>
    function  ActiveHost: IWorkspaceHost;
    /// <summary>Open screens.</summary>
    /// <param name="AAllHosts">If True, all hosts; if False, only the active host.</param>
    function  Screens(AAllHosts: Boolean = True): TArray<Integer>;
    /// <summary>Number of hosts (including the main one).</summary>
    function  HostCount: Integer;
    /// <summary>The host of that number (0 is the main one).</summary>
    function  GetHost(AIndex: Integer): IWorkspaceHost;
    /// <summary>Finds a host by ID. nil if none.</summary>
    function  FindHost(AHostId: Integer): IWorkspaceHost;
    /// <summary>The host holding the screen. nil if none.</summary>
    function  HostOf(AInstanceId: Integer): IWorkspaceHost;
    /// <summary>Makes an empty floating host.</summary>
    /// <param name="AMonitor">Monitor number. If -1, the monitor with the cursor.</param>
    /// <param name="ARect">Position (screen coordinates). If empty, the center of that monitor.</param>
    function  NewHost(AMonitor: Integer; const ARect: TRect): IWorkspaceHost;
    /// <summary>Moves a screen without recreating it. <c>EShellError</c> for a screen with a modal open.</summary>
    /// <param name="AInstanceId">Screen to move.</param>
    /// <param name="AHost">Host to put it on. Ignored if <c>ADrop.Kind = sdkNewHost</c>.</param>
    /// <param name="ADrop">Place to put it.</param>
    procedure MoveScreen(AInstanceId: Integer; const AHost: IWorkspaceHost; const ADrop: TDropSpec);
    /// <summary>The layout of all hosts and the screen list as JSON. Personal information and tokens are not
/// included.</summary>
    function  SaveLayout: string;
    /// <summary>Restores the layout. Screens that could not be opened are skipped and returned as warnings.</summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);

    /// <summary>Hosts (0 is the main one).</summary>
    property Hosts[AIndex: Integer]: IWorkspaceHost read GetHost;
  end;

implementation

class function TDropSpec.IntoGroup(AGroupId, AIndex: Integer): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkIntoGroup;
  Result.GroupId := AGroupId;
  Result.Index := AIndex;
  Result.Monitor := -1;
end;

class function TDropSpec.SplitGroup(AGroupId: Integer; ASide: TLayoutSide): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkSplitGroup;
  Result.GroupId := AGroupId;
  Result.Index := -1;
  Result.Side := ASide;
  Result.Monitor := -1;
end;

class function TDropSpec.NewHost(AMonitor: Integer): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkNewHost;
  Result.Index := -1;
  Result.Monitor := AMonitor;
end;

class function TDropSpec.NewHost(AMonitor: Integer; const ABounds: TRect): TDropSpec;
begin
  Result := NewHost(AMonitor);
  Result.Bounds := ABounds;
end;

end.
