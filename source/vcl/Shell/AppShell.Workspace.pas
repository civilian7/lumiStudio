/// <summary>
///   Shell workspace: hosts that hold screens (tabs) (main and floating windows) and their layout trees (groups and
///   splits), tab drag and drop and tearing off, window commands, saving and restoring the layout.
/// </summary>
/// <remarks>
///   <para><see cref="TShellWorkspace"/> is the view of the main host and the owner of the whole workspace. It holds one
///   shell core (<c>AppShell.Core</c>) and becomes its main UI (<c>IAppShellView</c>): the host ID is the core's work
///   window ID, and one tab is one screen instance. Opening screens, request routing and moving between windows go
///   through the core.</para>
///   <para>For each host, one <see cref="TWorkspaceHostView"/> reads the layout tree (<c>TLayoutTree</c>) and builds a
///   <c>TPageControl</c> per group (<see cref="TWorkspaceGroup"/>) and a <c>TDockSplitter</c> per split. The tree is
///   the single authority: controls are just placed following the tree.</para>
///   <para>Moving does not recreate the screen (<c>IScreenHostTransfer</c>). Instance ID, screen object, state and
///   subscriptions stay as they are. The focus position is remembered and restored, open popups are closed, and when
///   going to a host with a different scale, <c>ScaleForPPI</c> is done once when VCL changes the parent.</para>
///   <para>Warning: when the parent changes, VCL recreates the <b>window handles</b> of children (the objects stay).
///   Controls keep text and selection when recreating their handles, and for WebView the parking window (Park) of
///   <c>TWebView</c> keeps the controller alive. A screen that keeps state in the handle loses it after a move.</para>
///   <para>Warning: screens with a modal open are not moved: no drag starts, and commands and services raise
///   <c>EShellError</c>.</para>
///   <para>Warning: main thread only.</para>
/// </remarks>
unit AppShell.Workspace;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,
  System.Value,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.Dock.Types,
  Vcl.Dock.Splitter,
  Vcl.Dock.Guides,
  Vcl.Dock.DragGhost,
  AppShell.Intf,
  AppShell.Core,
  AppShell.Api.AddOn,
  AppShell.Api.Contrib,
  AppShell.Api.Screens,
  AppShell.Api.Session,
  AppShell.Api.Workspace,
  AppShell.LayoutTree,
  AppShell.Workspace.Model,
  AppShell.Workspace.Window;
{$ENDREGION}

const
  /// <summary>Name of the main window host (<c>open.host</c>, <c>TLaunchSpec.Host</c>).</summary>
  WORKSPACE_MAIN_HOST = 'main';
  /// <summary>Screen code of the home tab: in an app that registered it with <see cref="TShellWorkspace.RegisterHome"/>,
/// opening this code goes home.</summary>
  WORKSPACE_HOME = 'home';
  /// <summary>Active tab to a new floating window (Ctrl+Shift+N).</summary>
  WS_CMD_MOVE_TO_NEW_WINDOW = 'window.moveToNewWindow';
  /// <summary>Active tab to main (Ctrl+Shift+M).</summary>
  WS_CMD_MOVE_TO_MAIN = 'window.moveToMain';
  /// <summary>Active tab to the next host.</summary>
  WS_CMD_MOVE_TO_NEXT_WINDOW = 'window.moveToNextWindow';
  /// <summary>Focus to the next host (Ctrl+`).</summary>
  WS_CMD_FOCUS_NEXT_WINDOW = 'window.focusNextWindow';
  /// <summary>Focus to main.</summary>
  WS_CMD_FOCUS_MAIN = 'window.focusMain';
  /// <summary>All floating windows to main.</summary>
  WS_CMD_MERGE_ALL = 'window.mergeAll';
  /// <summary>Closes the active screen.</summary>
  WS_CMD_CLOSE = 'window.close';
  /// <summary>Closes the other screens of the active host.</summary>
  WS_CMD_CLOSE_OTHERS = 'window.closeOthers';
  /// <summary>Next screen (across all hosts, Ctrl+Tab).</summary>
  WS_CMD_NEXT = 'window.next';
  /// <summary>Previous screen (Ctrl+Shift+Tab).</summary>
  WS_CMD_PREV = 'window.prev';
  /// <summary>Active tab to a new group on the right.</summary>
  WS_CMD_SPLIT_RIGHT = 'workspace.split.right';
  /// <summary>Active tab to a new group below.</summary>
  WS_CMD_SPLIT_DOWN = 'workspace.split.down';
  /// <summary>Focus to the left group.</summary>
  WS_CMD_FOCUS_GROUP_LEFT = 'workspace.focusGroup.left';
  /// <summary>Focus to the right group.</summary>
  WS_CMD_FOCUS_GROUP_RIGHT = 'workspace.focusGroup.right';
  /// <summary>Focus to the group above.</summary>
  WS_CMD_FOCUS_GROUP_UP = 'workspace.focusGroup.up';
  /// <summary>Focus to the group below.</summary>
  WS_CMD_FOCUS_GROUP_DOWN = 'workspace.focusGroup.down';

type
  /// <summary>Workspace mode.</summary>
  TWorkspaceMode = (
    /// <summary>One screen: hides the tab strip and does not split.</summary>
    wsmSingle,
    /// <summary>One tab group per host: does not split.</summary>
    wsmTabs,
    /// <summary>Tab groups and splits (default).</summary>
    wsmSplit
  );

  TShellWorkspace = class;
  TWorkspaceHostView = class;
  TWorkspaceScreenHost = class;

  /// <summary>Tab sheet holding one screen.</summary>
  TWorkspaceSheet = class(TPageTabSheet)
  private
    FContent: TWinControl;
    FDesignSize: TSize;
    FHome: Boolean;
    FHost: TWorkspaceScreenHost;
    FInstanceId: Integer;
    FKey: string;
    FMenuId: string;
    FScreenId: string;
    FView: TWorkspaceHostView;
    procedure ReleaseContent;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    destructor Destroy; override;
    function  CanClose: Boolean; override;
    function  ShowsPin: Boolean; override;
    /// <summary>Whether it is the home tab: always at the very front of main and cannot be closed or moved.</summary>
    property Home: Boolean read FHome;
    /// <summary>The screen control held. nil if none.</summary>
    property Content: TWinControl read FContent;
    /// <summary>Design size of the screen (client size before placing, screen px). 0 if unknown.</summary>
    property DesignSize: TSize read FDesignSize;
    /// <summary>Screen instance ID (shell core). 0 before attaching.</summary>
    property InstanceId: Integer read FInstanceId;
    /// <summary>Tab key of the layout tree.</summary>
    property Key: string read FKey;
    /// <summary>Menu ID that opened the screen.</summary>
    property MenuId: string read FMenuId;
    /// <summary>Screen code.</summary>
    property ScreenId: string read FScreenId;
    /// <summary>Host view holding this sheet.</summary>
    property View: TWorkspaceHostView read FView;
  end;

  /// <summary>Tab group: drags tabs to another group, host or new window.</summary>
  TWorkspaceGroup = class(TPageControl)
  private
    FDragging: Boolean;
    FGroupId: Integer;
    FNormalStyle: TTabStyle;
    FPressPos: TPoint;
    FPressSheet: TWorkspaceSheet;
    FView: TWorkspaceHostView;
    function  BeyondThreshold(const AScreenPos: TPoint): Boolean;
    procedure DoBeforeTabClose(ASender: TObject; AIndex: Integer; var AAllow: Boolean);
    procedure DoTabChange(ASender: TObject; ANewIndex: Integer);
    procedure KeepOrder;
    function  InStrip(AX, AY: Integer): Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    /// <summary>Creates the group.</summary>
    constructor CreateGroup(AView: TWorkspaceHostView);
    /// <summary>The sheet whose tab of that number is active now. nil if none.</summary>
    function  ActiveSheet: TWorkspaceSheet;
    /// <summary>Tab strip (screen coordinates).</summary>
    function  StripScreenRect: TRect;
    /// <summary>Body (screen coordinates).</summary>
    function  BodyScreenRect: TRect;
    /// <summary>Rectangle of each tab (screen coordinates, in tab order).</summary>
    function  TabScreenRects: TArray<TRect>;
    /// <summary>Whether a tab is being dragged (workspace drag).</summary>
    property Dragging: Boolean read FDragging;
    /// <summary>Group number of the layout tree.</summary>
    property GroupId: Integer read FGroupId;
    /// <summary>Host view holding this group.</summary>
    property View: TWorkspaceHostView read FView;
  end;

  /// <summary>Screen container: the shell core receives one per screen.</summary>
  TWorkspaceScreenHost = class(TInterfacedObject, IScreenHost, IScreenHostTransfer)
  private
    FFocus: TWinControl;
    FHostId: Integer;
    FSheet: TWorkspaceSheet;
    FWorkspace: TShellWorkspace;
    procedure Detach;
  public
    constructor Create(AWorkspace: TShellWorkspace; AHostId: Integer; ASheet: TWorkspaceSheet);
    destructor Destroy; override;
    /// <summary>Places a screen control on the sheet. A form fills it without a border.</summary>
    procedure Embed(AControl: TWinControl);
    /// <summary>Sheet of the container. nil if closed.</summary>
    property Sheet: TWorkspaceSheet read FSheet;

    { IScreenHost }
    /// <summary>ID of the host holding this container.</summary>
    function  WindowId: Integer;
    /// <summary>Changes the tab title.</summary>
    procedure SetCaption(const ACaption: string);
    /// <summary>Brings the tab forward, and if it was moved in, restores the focus position.</summary>
    procedure Activate;
    /// <summary>Releases the screen and tab and removes it from the tree.</summary>
    procedure Close;
    { IScreenHostTransfer }
    /// <summary>Moves the screen to another container without recreating it. <c>EShellError</c> if a modal is
/// open.</summary>
    procedure TransferTo(const ATarget: IScreenHost);
  end;

  /// <summary>View of one host: builds the layout tree as group and split controls. Place it on a sub form and give it
/// <see cref="HostName"/> to make it that form's workspace.</summary>
  [ComponentPlatforms(pfidWindows)]
  TWorkspaceHostView = class(TPanel)
  private type
    TSplitLink = record
      Node: TLayoutNode;
      Index: Integer;
      Total: Integer;
    end;
  private
    FBody: TPanel;
    FExternal: Boolean;
    FGroups: TDictionary<Integer, TWorkspaceGroup>;
    FHostId: Integer;
    FHostName: string;
    FSingleScreen: Boolean;
    FSheets: TDictionary<string, TWorkspaceSheet>;
    FSplitLinks: TDictionary<TDockSplitter, TSplitLink>;
    FSplitters: TList<TDockSplitter>;
    FSyncing: Integer;
    FTree: TLayoutTree;
    FUsedSplitters: Integer;
    FWelcome: TWinControl;
    FWorkspace: TShellWorkspace;
    procedure BodyResize(ASender: TObject);
    procedure PlaceNode(ANode: TLayoutNode; const ARect: TRect);
    procedure SetSingleScreen(AValue: Boolean);
    procedure SplitterDrag(ASender: TDockSplitter; ADelta: Integer);
    function  TakeSplitter: TDockSplitter;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the view. The workspace attaches it (<see cref="Attach"/>).</summary>
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BeforeDestruction; override;
    /// <summary>Connects the workspace and host ID.</summary>
    procedure Attach(AWorkspace: TShellWorkspace; AHostId: Integer);

    /// <summary>Matches the group controls and tab order to the tree.</summary>
    procedure SyncFromTree;
    /// <summary>Repositions groups and splitters according to the ratios of the tree.</summary>
    procedure LayoutGroups;
    /// <summary>Hit data of the groups (screen coordinates).</summary>
    function  Geometry: TArray<TWsGroupGeometry>;
    /// <summary>Group control of that number. nil if none.</summary>
    function  Group(AGroupId: Integer): TWorkspaceGroup;
    /// <summary>Active sheet of the active group. nil if none.</summary>
    function  ActiveSheet: TWorkspaceSheet;
    /// <summary>Finds a sheet by key. nil if none.</summary>
    function  FindSheet(const AKey: string): TWorkspaceSheet;
    /// <summary>Sheets in tree order.</summary>
    function  Sheets: TArray<TWorkspaceSheet>;
    /// <summary>Removes the sheet from the tree and list and frees it (the contents must have been released
/// first).</summary>
    procedure RemoveSheet(ASheet: TWorkspaceSheet);
    /// <summary>Top-level form holding this view.</summary>
    function  HostForm: TCustomWinForm;
    /// <summary>View shown when there is no screen (the main welcome screen). Hidden if there are screens.</summary>
    procedure SetWelcome(AControl: TWinControl);

    /// <summary>Panel on which groups and splitters are placed.</summary>
    property Body: TPanel read FBody;
    /// <summary>Host ID.</summary>
    property HostId: Integer read FHostId;
    /// <summary>Layout tree.</summary>
    property Tree: TLayoutTree read FTree;
    /// <summary>Welcome view. nil if none.</summary>
    property Welcome: TWinControl read FWelcome;
    /// <summary>Workspace.</summary>
    property Workspace: TShellWorkspace read FWorkspace;
    /// <summary>Host holding just one screen (ordinary window or modal): has no tab strip and does not accept other
/// screens.</summary>
    property SingleScreen: Boolean read FSingleScreen write SetSingleScreen;
    /// <summary>Whether it is a host the app placed on a sub form and connected to the workspace
/// (<see cref="HostName"/>).</summary>
    property External: Boolean read FExternal;
  published
    /// <summary>
    ///   Name to use as the workspace of a sub form. Place this view on any form and give it a name, and when the form
    ///   is created it is connected to the shell workspace as a host: the menu's <c>open.host</c> and
    ///   <c>TLaunchSpec.Host</c> place screens by this name.
    /// </summary>
    /// <remarks>
    ///   Warning: when the form is freed, the screens inside are not closed but returned to the main window: what was
    ///   being typed is not lost.
    ///   Warning: it is not included in layout saving (<c>SaveLayout</c>): the lifetime of the sub form is decided by
    ///   the app.
    /// </remarks>
    property HostName: string read FHostName write FHostName;
    property Align;
    property Anchors;
    property Constraints;
    property Visible;
  end;

  /// <summary>Handler that checks menu ID and permission when reopening screens (layout restore). Setting
/// <c>AAllowed</c> to False skips it.</summary>
  TWorkspaceReopenEvent = procedure(ASender: TObject; const AMenuId: string; var ACode: string;
    var AAllowed: Boolean) of object;
  /// <summary>
  ///   Called before opening a screen of a package not yet loaded: if the package manager loads it and returns True,
  ///   the registry is looked at again.
  /// </summary>
  TWorkspaceEnsurePackageEvent = function(const ACode, APackageId: string): Boolean of object;
  /// <summary>Handler that shows notifications (the shell connects it to toasts).</summary>
  TWorkspaceNotifyEvent = procedure(ASender: TObject; const AText: string; AKind: TNotifyKind) of object;
  /// <summary>Handler that receives the status text of the main host (the shell connects it to the status bar message
/// panel).</summary>
  TWorkspaceStatusEvent = procedure(ASender: TObject; const AText: string) of object;
  /// <summary>Handler that opens the palette in a floating window. If <c>AMenuMode</c>, opens the menu tree.</summary>
  TWorkspacePaletteEvent = procedure(AWindow: TWorkspaceWindow; AMenuMode: Boolean) of object;
  /// <summary>When a floating window appears and disappears (the shell attaches and detaches the palette to that
/// window's search box).</summary>
  TWorkspaceWindowEvent = procedure(AWindow: TWorkspaceWindow) of object;
  /// <summary>
  ///   Handler that makes the control of a screen the registry says is not native (web screens and so on). Returning
  ///   nil means the screen cannot be opened.
  /// </summary>
  /// <remarks>The workspace places the control on a tab and wraps it: if the control is <c>IShellScreen</c>, the close
  /// question and commands are passed to it.</remarks>
  TWorkspaceCreateScreenEvent = function(const ASource: TScreenSource; const AParams: IValue): TWinControl of object;

  /// <summary>
  ///   Shell workspace: the view of the main host and owner of all hosts (see the top of the unit).
  /// </summary>
  /// <remarks>Warning: not built in the designer: the shell form calls <see cref="Build"/> in
  /// <c>BuildFrame</c>.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TShellWorkspace = class(TWorkspaceHostView, IAppShellView, IAppShellViewLayout)
  private type
    TPending = record
      Active: Boolean;
      HostId: Integer;
      Drop: TDropSpec;
      Key: string;
      MenuId: string;
    end;
  private
    FActiveHostId: Integer;
    FActiveInstance: Integer;
    FAuthorizer: TScreenAuthorizer;
    FBuilt: Boolean;
    FCommandsAdded: Boolean;
    FDragGhost: TDockDragGhost;
    FDragGuides: TDockGuides;
    FDragGuideHost: Integer;
    FDragSheet: TWorkspaceSheet;
    FDragSize: TSize;
    FDragTarget: TWsDropTarget;
    FDragTargetValid: Boolean;
    FFinalDoc: string;
    FFinalized: Boolean;
    FFloatingCloseReturnsScreens: Boolean;
    FFloatingFollowMain: Boolean;
    FFloatingStatusBar: Boolean;
    FHiddenForMain: TList<Integer>;
    FHomeCaption: string;
    FHomeClass: TWinControlClass;
    FHomeIcon: string;
    FHomeShown: string;            { the default title we put on }
    FOpeningHome: Boolean;
    FLangObserver: Integer;
    FMainForm: TCustomWinForm;
    FMode: TWorkspaceMode;
    FMonitorSource: TFunc<TArray<TWsMonitor>>;
    FModalRunner: TProc<TWorkspaceWindow>;
    FModalWindows: TList<TWorkspaceWindow>;
    FMoveHost: Integer;
    FPendingExternal: TWorkspaceHostView;
    FPendingViews: TList<TWorkspaceHostView>;
    FTransferring: Integer;
    FNextKey: Integer;
    FNotifiers: TNotifierList<IWorkspaceNotifier>;
    FPending: TPending;
    FRegistry: IScreenRegistry;
    FService: IWorkspaceServices;
    FServiceImpl: TObject;
    FAddOnLink: IAddOnHostLink;
    FShell: TAppShell;
    FShellIntf: IAppShell;
    FShowNewHosts: Boolean;
    FTearOff: Boolean;
    FTabListButton: Boolean;
    FTabMarginStart: Integer;
    FTabMove: Boolean;
    FViews: TObjectDictionary<Integer, TWorkspaceHostView>;
    FWindows: TDictionary<Integer, TWorkspaceWindow>;
    FOnCreateScreen: TWorkspaceCreateScreenEvent;
    FOnEnsurePackage: TWorkspaceEnsurePackageEvent;
    FOnNotify: TWorkspaceNotifyEvent;
    FOnPalette: TWorkspacePaletteEvent;
    FOnReopen: TWorkspaceReopenEvent;
    FOnStatusText: TWorkspaceStatusEvent;
    FOnWindowCreated: TWorkspaceWindowEvent;
    FOnWindowDestroying: TWorkspaceWindowEvent;
    function  HomeSheet: TWorkspaceSheet;
    function  IsHome(const ACode: string): Boolean;
    procedure SetTabListButton(AValue: Boolean);
    procedure SetTabMarginStart(AValue: Integer);
    procedure SetTabMove(AValue: Boolean);
    procedure StyleGroup(AGroup: TWorkspaceGroup);
    procedure StyleGroups;
    procedure AddCommands;
    procedure ApplyDrop(AView: TWorkspaceHostView; const AKey: string; const ADrop: TDropSpec);
    procedure ApplyLanguage;
    function  CurrentWorkAreas: TArray<TRect>;
    procedure DoNotify(const AProc: TNotifierList<IWorkspaceNotifier>.TNotifyProc);
    procedure DragUpdate(const APoint: TPoint);
    procedure EndDragVisuals;
    procedure FocusGroupDirection(ADX, ADY: Integer);
    procedure CloseExternalHost(AHostId: Integer);
    procedure FitSingleHost(AHostId, AInstanceId, AMonitor: Integer);
    procedure FitHostSize(AWindow: TWorkspaceWindow; AWidth, AHeight, AMonitor: Integer);
    procedure GrowNewHost(AHostId, AInstanceId, AMonitor: Integer);
    procedure FreeModalWindow(AWindow: TWorkspaceWindow);
    function  HostAtPoint(const APoint: TPoint; AExclude: HWND): Integer;
    function  HostByName(const AName: string): Integer;
    function  MonitorIndexOf(const AMonitor: string): Integer;
    function  NewHostEx(AMonitor: Integer; const ARect: TRect; AShow: Boolean): Integer;
    function  NewSingleHost(AMonitor: Integer; AModal: Boolean): Integer;
    procedure RunModalHost(AHostId: Integer);
    procedure MaybeCloseEmpty(AView: TWorkspaceHostView);
    function  NewKey(const AScreenId: string): string;
    procedure OpenRestored(AView: TWorkspaceHostView; const AEntry: TWsScreenEntry; AWarnings: TList<string>);
    function  ScreenOrder: TArray<TWorkspaceSheet>;
    procedure SetActive(AHostId, AInstanceId: Integer);
    function  SheetOfInstance(AInstanceId: Integer): TWorkspaceSheet;
    procedure ShowHost(AWindow: TWorkspaceWindow);
    function  Thumbnail(ASheet: TWorkspaceSheet): TBitmap;
    procedure WindowActivated(ASender: TObject);
    procedure WindowCloseRequest(ASender: TObject);
    procedure WindowKeyMenu(ASender: TObject);
    procedure WindowMoveEnd(ASender: TWorkspaceWindow; const ACursor: TPoint; ACancelled: Boolean);
    procedure WindowMoveToMain(ASender: TObject);
    procedure WindowMoving(ASender: TWorkspaceWindow; const ACursor: TPoint);
    function  WindowOfHost(AHostId: Integer): TWorkspaceWindow;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Sets up the shell core and becomes the main host. The shell form calls it inside <c>BuildFrame</c>. From the
    ///   second call on, does nothing.
    /// </summary>
    /// <param name="AMainForm">Main form (handles command scope and shortcuts of floating windows).</param>
    procedure Build(AMainForm: TCustomWinForm);
    /// <summary>Closes all screens and frees floating windows. The shell form calls it before withdrawing
/// services.</summary>
    procedure Shutdown;
    /// <summary>
    ///   Receives messages the main form handled: activation (tracking the active host) and minimize/restore
    ///   (<see cref="FloatingFollowMain"/>). The shell form calls it from <c>WndProc</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: does not swap the main form's <c>WindowProc</c>: if another component swaps it again afterwards, the
    ///   chain breaks when restoring and a freed workspace or empty handler gets called.
    /// </remarks>
    procedure MainFormMessage(const AMessage: TMessage);

    /// <summary>
    ///   Asks the screens of all hosts whether the app may close. If all allow, remembers the current layout
    ///   (<see cref="SaveLayout"/>), closes the screens and returns True.
    /// </summary>
    function  CloseQueryAll: Boolean;

    { screens and hosts }
    /// <summary>Opens a screen.</summary>
    /// <param name="ACode">Screen code (registry).</param>
    /// <param name="AParams">Parameters. nil if none.</param>
    /// <param name="AHostId">Host to open in. If 0, the active host.</param>
    /// <param name="AMenuId">Menu ID that opened it (written in layout saving).</param>
    /// <returns>Instance ID. <c>EShellError</c> if there is no permission or it cannot open.</returns>
    function  OpenScreen(const ACode: string; const AParams: IValue = nil; AHostId: Integer = 0;
      const AMenuId: string = ''): Integer;
    /// <summary>
    ///   Registers the class to use as the home tab. The workspace makes a home tab with it at the very front of main.
    /// </summary>
    /// <param name="AClass">The app's home screen (frame, form, control). If nil, no home tab.</param>
    /// <param name="ACaption">Tab title. If empty, the frame or form's <c>Caption</c>, and if that is also empty,
    /// "홈".</param>
    /// <param name="AIconName">Tab icon (SVG name). None if empty.</param>
    /// <remarks>
    ///   <para>The shell form registers it with <c>AShell.Workspace.Home(…)</c> in <c>ConfigureShellEx</c>. The tab is
    ///   opened before the saved screens after the first show (for a shell waiting for login, at
    ///   <c>RestoreWorkspaces</c>).</para>
    ///   <para>The home tab cannot be closed, torn off or moved, and is not saved in the layout. Its screen code is
    ///   <see cref="WORKSPACE_HOME"/>: opening that code goes home. It is not registered separately in the screen
    ///   registry.</para>
    /// </remarks>
    procedure RegisterHome(AClass: TWinControlClass; const ACaption: string = ''; const AIconName: string = '');
    /// <summary>Brings the home tab forward. Makes it if not there yet.</summary>
    /// <returns>Screen instance ID. 0 if no home is registered.</returns>
    function  OpenHome: Integer;
    /// <summary>Makes the home tab if it is missing, but if there is an already open screen, keeps that one in
/// front.</summary>
    procedure EnsureHome;
    /// <summary>Opens a screen according to the run specification (<c>IWorkspaceServices.Open</c>). 0 if it could not
/// open.</summary>
    function  Open(const ASpec: TLaunchSpec): Integer;
    /// <summary>Makes an empty floating host.</summary>
    /// <param name="AMonitor">Monitor number (order of the work area list). If -1, the monitor with the cursor.</param>
    /// <param name="ARect">Position (screen coordinates). If empty, the center of that monitor.</param>
    /// <returns>Host ID.</returns>
    function  NewHost(AMonitor: Integer; const ARect: TRect): Integer;
    /// <summary>
    ///   Connects a host view placed on a sub form as a workspace host. If the view has <c>HostName</c>, <c>Loaded</c>
    ///   calls it, so usually you do not call it directly (call it for a view made by code). If the workspace is not
    ///   built yet, it is connected when built.
    /// </summary>
    /// <returns>Host ID. 0 if deferred until built.</returns>
    function  RegisterHostView(AView: TWorkspaceHostView): Integer;
    /// <summary>Detaches the sub form host: the screens inside are returned to the main window. Called by the view itself
/// when freed.</summary>
    procedure UnregisterHostView(AView: TWorkspaceHostView);
    /// <summary>
    ///   Moves a screen without recreating it. If <c>ADrop.Kind = sdkNewHost</c>, <c>AHostId</c> is ignored and a new
    ///   floating window is made.
    /// </summary>
    /// <remarks>A screen with a modal open, or moving to a new window with tearing off turned off, raises
    /// <c>EShellError</c>.</remarks>
    procedure MoveScreen(AInstanceId, AHostId: Integer; const ADrop: TDropSpec);
    /// <summary>Attaches the whole layout tree of a floating host at a group place of another host. True if
/// attached.</summary>
    function  MergeHost(ASourceHostId, ATargetHostId, AGroupId: Integer; AZone: TLayoutDropZone): Boolean;
    /// <summary>
    ///   Closes a floating host. With <paramref name="AReturnScreens"/>, returns the screens to the main active group;
    ///   otherwise asks <c>CanClose</c> per screen (if any refuses, it is not closed). False for the main host.
    /// </summary>
    function  CloseHost(AHostId: Integer; AReturnScreens: Boolean): Boolean; overload;
    /// <summary>Closes a floating host with the default policy (<see cref="FloatingCloseReturnsScreens"/>).</summary>
    function  CloseHost(AHostId: Integer): Boolean; overload;
    /// <summary>Closes a screen (asks <c>CanClose</c>).</summary>
    function  CloseScreen(AInstanceId: Integer): Boolean;
    /// <summary>Brings a screen forward and activates its host.</summary>
    procedure ActivateScreen(AInstanceId: Integer);
    /// <summary>Brings a host forward (the main form for main).</summary>
    procedure ActivateHost(AHostId: Integer);
    /// <summary>Whether the screen has a modal open: True if a modal window owned by the host window holding the screen or
/// by the screen form is visible.</summary>
    function  ScreenHasModal(AInstanceId: Integer): Boolean;
    /// <summary>Host IDs (main first, the others in order of creation).</summary>
    function  HostIds: TArray<Integer>;
    /// <summary>View of a host. nil if none.</summary>
    function  ViewOf(AHostId: Integer): TWorkspaceHostView;
    /// <summary>Window of a floating host. nil for main or a missing host.</summary>
    function  WindowOf(AHostId: Integer): TWorkspaceWindow;
    /// <summary>Host holding the screen. 0 if none.</summary>
    function  HostOf(AInstanceId: Integer): Integer;
    /// <summary>Open screens (all hosts, tree order).</summary>
    function  AllScreens: TArray<Integer>;
    /// <summary>Number of screens open with that code (all hosts): the package manager counts before unloading.</summary>
    function  CountScreens(const ACode: string): Integer;
    /// <summary>Number of screens made with classes of that module (BPL) (all hosts, including floating windows).</summary>
    function  CountModuleScreens(AModule: HMODULE): Integer;
    /// <summary>
    ///   Closes the screens of that module in all hosts: first asks <c>CanClose</c> of all, and if any refuses, closes
    ///   nothing and returns False.
    /// </summary>
    function  CloseModuleScreens(AModule: HMODULE): Boolean;
    /// <summary>Roots of the leftover check: the main form and all floating windows.</summary>
    function  HostRoots: TArray<TComponent>;
    /// <summary>Top-level form holding the host (the main form for main).</summary>
    function  HostFormOf(AHostId: Integer): TCustomWinForm;
    /// <summary>Monitors: tests swap them with <see cref="MonitorSource"/>.</summary>
    function  Monitors: TArray<TWsMonitor>;

    { dragging: the groups call it }
    /// <summary>Starts dragging a tab. If a modal is open, refuses and returns False.</summary>
    function  BeginTabDrag(AGroup: TWorkspaceGroup; ASheet: TWorkspaceSheet; const AScreenPos: TPoint): Boolean;
    /// <summary>The cursor moved during dragging.</summary>
    procedure TabDragMove(const AScreenPos: TPoint);
    /// <summary>Dropped: moves to the judged place.</summary>
    procedure TabDragDrop(const AScreenPos: TPoint);
    /// <summary>Cancels the drag (Esc, or capture taken away).</summary>
    procedure TabDragCancel;
    /// <summary>The drop place judged now (for tests). HostId=-1 if not dragging.</summary>
    function  DragTarget: TWsDropTarget;

    { commands }
    /// <summary>Runs a window command (<c>window.*</c>, <c>workspace.*</c>). False for a command that does not
/// exist.</summary>
    function  ExecuteCommand(const AName: string): Boolean;

    { layout }
    /// <summary>The layout of all hosts and the screen list as a layout document (JSON).</summary>
    function  SaveLayout: string;
    /// <summary>
    ///   Restores the layout document: makes floating hosts to fit the current monitors and reopens screens with the
    ///   registry. Screens that could not be opened are skipped and returned as warnings.
    /// </summary>
    function  RestoreLayout(const AJson: string): TArray<string>;

    { notifications }
    /// <summary>Subscribes to notifications.</summary>
    function  AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
    /// <summary>Releases the subscription.</summary>
    procedure RemoveNotifier(AIndex: Integer);

    /// <summary>The last activated host.</summary>
    property ActiveHostId: Integer read FActiveHostId;
    /// <summary>The last activated screen. 0 if none.</summary>
    property ActiveInstance: Integer read FActiveInstance;
    /// <summary>Judges the permission to open a screen (passed to the shell core).</summary>
    property Authorizer: TScreenAuthorizer read FAuthorizer write FAuthorizer;
    /// <summary>Whether the shell is built.</summary>
    property Built: Boolean read FBuilt;
    /// <summary>Main form.</summary>
    property MainForm: TCustomWinForm read FMainForm;
    /// <summary>Handler that gives the monitor list (for tests). If empty, the real monitors.</summary>
    property MonitorSource: TFunc<TArray<TWsMonitor>> read FMonitorSource write FMonitorSource;
    /// <summary>Screen registry. If empty, <c>TScreenRegistry.Instance</c>.</summary>
    property Registry: IScreenRegistry read FRegistry write FRegistry;
    /// <summary>Workspace service (the shell puts it into the service table).</summary>
    property Service: IWorkspaceServices read FService;
    /// <summary>Link to attach to the add-on manager (<c>IAddOnServices2.AddHostLink</c>): closes the screens of all hosts
/// when unloading an add-on.</summary>
    property AddOnLink: IAddOnHostLink read FAddOnLink;
    /// <summary>Shell core. nil before <see cref="Build"/>.</summary>
    property Shell: TAppShell read FShell;
    /// <summary>
    ///   Whether to activate when showing a new floating window (default True). If False, shown with
    ///   <c>SW_SHOWNOACTIVATE</c> (tests).
    /// </summary>
    property ShowNewHostsActive: Boolean read FShowNewHosts write FShowNewHosts;
    /// <summary>
    ///   Handler that shows a modal window (<c>somDialog</c>). If empty, <c>ShowModal</c>. Tests plug it in to run the
    ///   close path without a modal loop (a test path for not stealing focus, like <see cref="ShowNewHostsActive"/>).
    /// </summary>
    property ModalRunner: TProc<TWorkspaceWindow> read FModalRunner write FModalRunner;
    /// <summary>Handler that makes non-native screens (web screens and so on). If empty, such screens cannot be
/// opened.</summary>
    property OnCreateScreen: TWorkspaceCreateScreenEvent read FOnCreateScreen write FOnCreateScreen;
  published
    property Align;
    /// <summary>Closing a floating window returns its screens to main (default True). If False, closes the screens with it
/// (asks <c>CanClose</c>).</summary>
    property FloatingCloseReturnsScreens: Boolean read FFloatingCloseReturnsScreens
      write FFloatingCloseReturnsScreens default True;
    /// <summary>Minimizing main also hides the floating windows, and restoring shows them together (default
/// False).</summary>
    property FloatingFollowMain: Boolean read FFloatingFollowMain write FFloatingFollowMain default False;
    /// <summary>Puts a one-line status line on floating windows (default True).</summary>
    property FloatingStatusBar: Boolean read FFloatingStatusBar write FFloatingStatusBar default True;
    /// <summary>Workspace mode (default <c>wsmSplit</c>).</summary>
    property Mode: TWorkspaceMode read FMode write FMode default wsmSplit;
    /// <summary>Puts a drop-down button at the far left of the tab strip for picking an open tab to go to (default
/// True).</summary>
    property TabListButton: Boolean read FTabListButton write SetTabListButton default True;
    /// <summary>Margin before the first tab (96DPI logical pixels, default 8).</summary>
    property TabMarginStart: Integer read FTabMarginStart write SetTabMarginStart default 8;
    /// <summary>Whether the user can move tabs (default True): reordering within the strip, dragging to another group or
/// window, splitting.</summary>
    /// <remarks>
    ///   Tearing off is <see cref="TearOff"/>, and to block only splitting use <c>Mode := wsmTabs</c>. Even when off,
    ///   <c>MoveScreen</c> in code and returning a torn-off window to the main one still work.
    /// </remarks>
    property TabMove: Boolean read FTabMove write SetTabMove default True;
    /// <summary>Whether a tab can be torn off into a floating window (default True).</summary>
    property TearOff: Boolean read FTearOff write FTearOff default True;
    /// <summary>Handler that loads package screens that could not be opened (package manager).</summary>
    property OnEnsurePackage: TWorkspaceEnsurePackageEvent read FOnEnsurePackage write FOnEnsurePackage;
    /// <summary>Handler that shows notifications.</summary>
    property OnNotify: TWorkspaceNotifyEvent read FOnNotify write FOnNotify;
    /// <summary>Handler that opens the palette in a floating window.</summary>
    property OnPalette: TWorkspacePaletteEvent read FOnPalette write FOnPalette;
    /// <summary>Handler that checks menu ID and permission when restoring the layout.</summary>
    property OnReopen: TWorkspaceReopenEvent read FOnReopen write FOnReopen;
    /// <summary>Handler that receives the status text of the main host.</summary>
    property OnStatusText: TWorkspaceStatusEvent read FOnStatusText write FOnStatusText;
    /// <summary>A floating window was created.</summary>
    property OnWindowCreated: TWorkspaceWindowEvent read FOnWindowCreated write FOnWindowCreated;
    /// <summary>A floating window is about to be freed.</summary>
    property OnWindowDestroying: TWorkspaceWindowEvent read FOnWindowDestroying write FOnWindowDestroying;

    { IAppShellView }
    /// <summary>Makes a work window (host). The first window is main, the following ones are invisible floating
/// windows.</summary>
    function  CreateWindow: Integer;
    /// <summary>Frees a floating window. Main is ignored.</summary>
    procedure CloseWindow(AWindowId: Integer);
    /// <summary>Sets up a sheet in that host and returns the container.</summary>
    function  CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
    /// <summary>Shows a notification (<see cref="OnNotify"/>). If there is no handler, as main status text.</summary>
    procedure ShowNotification(const AText: string; AKind: TNotifyKind);
    /// <summary>Changes the status text of a host.</summary>
    procedure SetStatusText(AWindowId: Integer; const AText: string);
    { IAppShellViewLayout }
    /// <summary>Position of a host window.</summary>
    function  GetPlacement(AWindowId: Integer): TShellWindowPlacement;
    /// <summary>Sets the position of a host window.</summary>
    procedure SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
    /// <summary>Monitor work areas (the primary monitor is [0]).</summary>
    function  MonitorWorkAreas: TArray<TRect>;
  end;

/// <summary>Current monitors (device name, work area, scale). The primary monitor comes first.</summary>
function WorkspaceSystemMonitors: TArray<TWsMonitor>;

resourcestring
  SWorkspaceCategory = '창';
  SWorkspaceMoveToNewWindow = '새 창으로 옮기기';
  SWorkspaceMoveToMain = '메인 창으로 옮기기';
  SWorkspaceMoveToNextWindow = '다음 창으로 옮기기';
  SWorkspaceFocusNextWindow = '다음 창으로';
  SWorkspaceFocusMain = '메인 창으로';
  SWorkspaceMergeAll = '모든 창을 메인으로 합치기';
  SWorkspaceClose = '화면 닫기';
  SWorkspaceCloseOthers = '다른 화면 닫기';
  SWorkspaceNext = '다음 화면';
  SWorkspacePrev = '이전 화면';
  SWorkspaceSplitRight = '오른쪽으로 나누기';
  SWorkspaceSplitDown = '아래로 나누기';
  SWorkspaceFocusLeft = '왼쪽 그룹으로';
  SWorkspaceFocusRight = '오른쪽 그룹으로';
  SWorkspaceFocusUp = '위 그룹으로';
  SWorkspaceFocusDown = '아래 그룹으로';
  SWorkspaceModalOpen = '대화상자가 열려 있는 화면은 옮길 수 없습니다';
  SWorkspaceNoTearOff = '떼어내기를 끈 워크스페이스입니다';
  SWorkspaceHome = '홈';
  SWorkspaceHomeFixed = '홈 탭은 옮길 수 없습니다';
  SWorkspaceUnknownHost = '호스트 %d 이(가) 없습니다';
  SWorkspaceUnknownHostName = '워크스페이스 호스트 「%s」을(를) 찾지 못했습니다';
  SWorkspaceUnknownScreen = '화면 인스턴스 %d 이(가) 없습니다';
  SWorkspaceUnknownCode = '화면 「%s」을(를) 찾지 못했습니다';
  SWorkspaceNotNative = '화면 「%s」은(는) 네이티브 화면이 아닙니다';
  SWorkspacePackage = '화면 「%s」의 패키지 「%s」을(를) 싣지 못했습니다';
  SWorkspaceNotBuilt = '워크스페이스를 아직 짓지 않았습니다';
  SWorkspaceRestoreBad = '워크스페이스 배치 문서를 읽지 못해 건너뜁니다';
  SWorkspaceRestoreDenied = '화면 「%s」을(를) 열 수 없어 건너뜁니다';
  SWorkspaceRestoreFailed = '화면 「%s」을(를) 다시 열지 못했습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.UITypes,
  Winapi.MultiMon,
  System.Embeddable,
  AppShell.Context,
  System.Lang,
  System.Log,
  Vcl.PopupControl,
  Vcl.Themes,
  AppShell.Api.Vcl;
{$ENDREGION}

const
  KEY_PREFIX = 's:';
  HOME_KEY = 'h:home';
  // 탭 줄 표시선 두께, 분할선 최소 몫(96dpi 논리값·비율)
  MARKER_W_96 = 3;
  MIN_RATIO = 0.08;
  // 끄는 유령 썸네일의 최대 폭(px)
  THUMB_MAX_W = 360;
  // 새 떠 있는 창의 기본 크기(96dpi 논리값)
  NEW_HOST_W_96 = 900;
  NEW_HOST_H_96 = 640;

type
  TWorkspaceScreen = class;

  { 화면 컨트롤이 해제되는 것을 TWorkspaceScreen 에 알린다. }
  TWorkspaceScreenWatch = class(TComponent)
  private
    FScreen: TWorkspaceScreen;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  end;

  { 화면 쪽이 IShellScreen 을 구현하지 않아도 셸 코어에 붙게 감싼다. 화면 ID 기록·닫기 물음도 여기서 한다.
    주의: 이 객체는 컨트롤보다 오래 살 수 있다(명령을 처리하다 스스로 닫히는 화면, 셸 밖에서 해제한 화면) — 컨트롤이
    해제될 때 FInner 를 놓는다. 나중에 놓으면 해제된 메모리를, 패키지까지 내려갔으면 사라진 코드를 부른다. }
  TWorkspaceScreen = class(TInterfacedObject, IShellScreen)
  private
    FControl: TWinControl;
    FHost: IScreenHost;
    FInner: IShellScreen;
    FWatch: TWorkspaceScreenWatch;
    FWorkspace: TShellWorkspace;
    procedure ControlGone;
  public
    constructor Create(AWorkspace: TShellWorkspace; AControl: TWinControl; const AHost: IScreenHost);
    destructor Destroy; override;
    function  DeclaredCommands: TArray<string>;
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    function  CanClose: Boolean;
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
  end;

  { 화면 레지스트리로 화면을 만든다. }
  TWorkspaceFactory = class(TInterfacedObject, IScreenFactory)
  private
    FWorkspace: TShellWorkspace;
  public
    constructor Create(AWorkspace: TShellWorkspace);
    function  CreateScreen(const AScreenId: string; const AHost: IScreenHost;
      const AParams: IValue): IShellScreen;
  end;

  { 호스트 하나를 가리키는 표식 — 호스트가 닫힌 뒤에도 부르면 안전하다. }
  TWorkspaceHostRef = class(TInterfacedObject, IWorkspaceHost)
  private
    FHostId: Integer;
    FWorkspace: TShellWorkspace;
  public
    constructor Create(AWorkspace: TShellWorkspace; AHostId: Integer);
    function  Id: Integer;
    function  IsMain: Boolean;
    function  Monitor: Integer;
    function  Screens: TArray<Integer>;
    procedure Activate;
    function  Close: Boolean;
  end;

  { IWorkspaceServices — 워크스페이스가 풀린 뒤에는 아무 일도 하지 않는다. }
  TWorkspaceService = class(TInterfacedObject, IWorkspaceServices)
  private
    FWorkspace: TShellWorkspace;
  public
    constructor Create(AWorkspace: TShellWorkspace);
    procedure Detach;
    function  Open(const ASpec: TLaunchSpec): Integer;
    function  ActiveScreen: Integer;
    function  ActiveHost: IWorkspaceHost;
    function  Screens(AAllHosts: Boolean = True): TArray<Integer>;
    function  HostCount: Integer;
    function  GetHost(AIndex: Integer): IWorkspaceHost;
    function  FindHost(AHostId: Integer): IWorkspaceHost;
    function  HostOf(AInstanceId: Integer): IWorkspaceHost;
    function  NewHost(AMonitor: Integer; const ARect: TRect): IWorkspaceHost;
    procedure MoveScreen(AInstanceId: Integer; const AHost: IWorkspaceHost; const ADrop: TDropSpec);
    function  SaveLayout: string;
    function  RestoreLayout(const AJson: string): TArray<string>;
    function  AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
    procedure RemoveNotifier(AIndex: Integer);
  end;

  { IAddOnHostLink — 워크스페이스가 풀린 뒤에는 아무 일도 하지 않는다. }
  TWorkspaceAddOnLink = class(TInterfacedObject, IAddOnHostLink)
  private
    FWorkspace: TShellWorkspace;
  public
    constructor Create(AWorkspace: TShellWorkspace);
    procedure Detach;
    function  CloseModuleScreens(AModule: HMODULE; const AAddOnId: string): Boolean;
    function  HostRoots: TArray<TComponent>;
  end;

  TWinControlAccess = class(TWinControl);
  TFormAccess = class(TCustomWinForm);

var
  // 대화상자 주인을 고르는 손을 갈아 끼운 워크스페이스. 하나뿐이다(메인 셸 폼이 하나라서).
  GHostWorkspace: TShellWorkspace = nil;
  GPrevHostWindow: TActiveHostWindowFunc = nil;
  // 풀기를 미룬 떠 있는 창 — 창 자기 메시지 처리 안에서 닫힐 수 있어 그 자리에서 풀지 않는다.
  GDoomed: TList<TObject> = nil;

{$REGION 'helpers'}
const
  PW_CLIENTONLY = 1;
  // 주의: Windows 8.1 부터 — 자식 창(WebView·D2D 대상)까지 그리게 한다.
  PW_RENDERFULLCONTENT = 2;

function PrintWindow(AWnd: HWND; ADC: HDC; AFlags: UINT): BOOL; stdcall; external user32 name 'PrintWindow';

{ 메시지가 풀린 뒤로 미룬다 — 창·탭 자기의 메시지 처리 안에서 그것을 풀지 않게. }
procedure PostDeferred(const AProc: TThreadProcedure);
begin
  TThread.ForceQueue(nil, AProc);
end;

function ZoneToArea(AZone: TLayoutDropZone): TDockArea;
begin
  case AZone of
    sdzCenter:
      begin
        Result := daCenter;
      end;
    sdzLeft:
      begin
        Result := daLeft;
      end;
    sdzRight:
      begin
        Result := daRight;
      end;
    sdzTop:
      begin
        Result := daTop;
      end;
    sdzBottom:
      begin
        Result := daBottom;
      end;
  else
    Result := daNone;
  end;
end;

function AreaToZone(AArea: TDockArea): TLayoutDropZone;
begin
  case AArea of
    daCenter:
      begin
        Result := sdzCenter;
      end;
    daLeft:
      begin
        Result := sdzLeft;
      end;
    daRight:
      begin
        Result := sdzRight;
      end;
    daTop:
      begin
        Result := sdzTop;
      end;
    daBottom:
      begin
        Result := sdzBottom;
      end;
  else
    Result := sdzNone;
  end;
end;

{ 폼이 놓인 모니터 — 창이 아직 없으면 폼의 사각형으로 고른다. }
function MonitorOf(AForm: TCustomWinForm): TMonitor;
begin
  if AForm.HandleAllocated then
  begin
    Result := Screen.MonitorFromWindow(AForm.Handle);
  end
  else
  begin
    Result := Screen.MonitorFromRect(AForm.BoundsRect);
  end;
end;

function MonitorDevice(AMonitor: HMONITOR; out AInfo: TMonitorInfoExW): Boolean;
begin
  FillChar(AInfo, SizeOf(AInfo), 0);
  AInfo.cbSize := SizeOf(AInfo);
  Result := GetMonitorInfo(AMonitor, @AInfo);
end;

function WorkspaceSystemMonitors: TArray<TWsMonitor>;
var
  LInfo: TMonitorInfoExW;
begin
  Result := nil;
  for var I := 0 to Screen.MonitorCount - 1 do
  begin
    var LMonitor := Screen.Monitors[I];
    var LId := Format('#%d', [I]);
    if MonitorDevice(LMonitor.Handle, LInfo) then
    begin
      LId := string(LInfo.szDevice);
    end;

    var LEntry := TWsMonitor.Make(LId, LMonitor.WorkareaRect, LMonitor.PixelsPerInch, LMonitor.Primary);
    if LMonitor.Primary then
    begin
      Result := [LEntry] + Result;
    end
    else
    begin
      Result := Result + [LEntry];
    end;
  end;
end;

{ 보이는 호스트인가 — 우리 폼은 띄우기 전에도 Visible 이 True 라 창 자체에 묻는다. }
function HostShown(AForm: TCustomWinForm): Boolean;
begin
  Result := AForm.HandleAllocated and IsWindowVisible(AForm.Handle);
end;

{ 폼의 크기를 물리 픽셀로 — 폼의 폭·높이는 배율 없는 값이다. }
function WindowPixels(AForm: TCustomWinForm): TSize;
begin
  var LScale := AForm.Scale;
  Result := TSize.Create(Round(AForm.Width * LScale), Round(AForm.Height * LScale));
end;

function WorkspaceActiveHostWindow: TCustomWinForm;
begin
  Result := nil;
  if Assigned(GHostWorkspace) then
  begin
    // 지금 활성 창이 호스트면 그것, 아니면 마지막으로 활성화된 호스트 — 대화상자가 사용자가 일하던 모니터에 뜬다.
    var LActive := Screen.ActiveWinForm;
    if Assigned(LActive) then
    begin
      LActive := Vcl.WinForms.GetParentForm(LActive, True);
    end;

    for var LId in GHostWorkspace.HostIds do
    begin
      var LForm := GHostWorkspace.HostFormOf(LId);
      if Assigned(LForm) and (LForm = LActive) and HostShown(LForm) then
      begin
        Exit(LForm);
      end;
    end;

    var LLast := GHostWorkspace.HostFormOf(GHostWorkspace.ActiveHostId);
    if Assigned(LLast) and HostShown(LLast) then
    begin
      Exit(LLast);
    end;
  end;

  if Assigned(GPrevHostWindow) then
  begin
    Result := GPrevHostWindow();
  end;
end;

procedure FreeDoomed(AWindow: TObject);
begin
  if Assigned(GDoomed) and GDoomed.Contains(AWindow) then
  begin
    GDoomed.Remove(AWindow);
    AWindow.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceSheet'}
function TWorkspaceSheet.CanClose: Boolean;
begin
  Result := not FHome and inherited CanClose;
end;

function TWorkspaceSheet.ShowsPin: Boolean;
begin
  Result := not FHome;
end;

destructor TWorkspaceSheet.Destroy;
begin
  if Assigned(FHost) then
  begin
    FHost.Detach;
  end;

  ReleaseContent;
  inherited;
end;

procedure TWorkspaceSheet.ReleaseContent;
begin
  if Assigned(FContent) then
  begin
    FContent.RemoveFreeNotification(Self);
    FContent := nil;
  end;
end;

procedure TWorkspaceSheet.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FContent) then
  begin
    // 화면이 스스로 풀렸다(사용자가 폼을 닫음) — 셸 코어에 알리고 시트는 메시지가 풀린 뒤 거둔다.
    FContent := nil;
    if Assigned(FView) and Assigned(FView.Workspace) and not (csDestroying in FView.ComponentState) then
    begin
      var LWorkspace := FView.Workspace;
      var LInstance := FInstanceId;
      var LKey := FKey;
      var LHostId := FView.HostId;
      if (LInstance > 0) and Assigned(LWorkspace.Shell) then
      begin
        LWorkspace.Shell.ScreenClosed(LInstance);
      end;

      PostDeferred(
        procedure
        begin
          if (GHostWorkspace <> LWorkspace) or not Assigned(LWorkspace) then
          begin
            Exit;
          end;

          var LView := LWorkspace.ViewOf(LHostId);
          if not Assigned(LView) then
          begin
            Exit;
          end;

          var LSheet := LView.FindSheet(LKey);
          if Assigned(LSheet) and not Assigned(LSheet.Content) then
          begin
            if Assigned(LSheet.FHost) then
            begin
              LSheet.FHost.Detach;
            end;

            LView.RemoveSheet(LSheet);
            LWorkspace.MaybeCloseEmpty(LView);
          end;
        end);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceGroup'}
constructor TWorkspaceGroup.CreateGroup(AView: TWorkspaceHostView);
begin
  inherited Create(AView);
  FView := AView;
  Options := [pcoAllowTabDrag];
  { 탭마다 닫기(활성·마우스가 올라간 탭) — 닫기는 DoBeforeTabClose 를 거쳐 화면의 CanClose 를 묻는다.
    탭 줄 왼쪽 끝의 목록 단추로 열린 탭을 고른다(StyleGroup). }
  TabCloseStyle := tcsActiveOrHover;
  FNormalStyle := TabStyle;
  if AView.SingleScreen then
  begin
    // 화면 하나만 담는 창 — 탭 줄 없이 본문만.
    TabStyle := tsNone;
  end;
  OnBeforeTabClose := DoBeforeTabClose;
  OnTabChange := DoTabChange;
end;

function TWorkspaceGroup.ActiveSheet: TWorkspaceSheet;
begin
  Result := nil;
  if (ActiveTabIndex >= 0) and (ActiveTabIndex < TabCount) and (Tabs[ActiveTabIndex] is TWorkspaceSheet) then
  begin
    Result := TWorkspaceSheet(Tabs[ActiveTabIndex]);
  end;
end;

function TWorkspaceGroup.StripScreenRect: TRect;
begin
  var LTop := ClientToScreen(Point(0, 0));
  Result := TRect.Create(LTop.X, LTop.Y, LTop.X + Width, LTop.Y + TabBarTotalHeight);
end;

function TWorkspaceGroup.BodyScreenRect: TRect;
begin
  var LTop := ClientToScreen(Point(0, 0));
  Result := TRect.Create(LTop.X, LTop.Y + TabBarTotalHeight, LTop.X + Width, LTop.Y + Height);
end;

function TWorkspaceGroup.TabScreenRects: TArray<TRect>;
begin
  Result := nil;
  for var I := 0 to TabCount - 1 do
  begin
    var LRect := TabScreenRect(I);
    var LTop := ClientToScreen(LRect.TopLeft);
    Result := Result + [TRect.Create(LTop.X, LTop.Y, LTop.X + LRect.Width, LTop.Y + LRect.Height)];
  end;
end;

function TWorkspaceGroup.InStrip(AX, AY: Integer): Boolean;
begin
  Result := (AX >= 0) and (AX < Width) and (AY >= 0) and (AY < TabBarTotalHeight);
end;

function TWorkspaceGroup.BeyondThreshold(const AScreenPos: TPoint): Boolean;
begin
  Result := (Abs(AScreenPos.X - FPressPos.X) > GetSystemMetrics(SM_CXDRAG)) or
    (Abs(AScreenPos.Y - FPressPos.Y) > GetSystemMetrics(SM_CYDRAG));
end;

procedure TWorkspaceGroup.DoBeforeTabClose(ASender: TObject; AIndex: Integer; var AAllow: Boolean);
begin
  // 닫기는 셸 코어를 탄다(CanClose·인스턴스 정리). 메시지가 풀린 뒤 닫는다 — 지금은 탭 단추 처리 한가운데다.
  AAllow := False;
  if (AIndex < 0) or (AIndex >= TabCount) or not (Tabs[AIndex] is TWorkspaceSheet) then
  begin
    Exit;
  end;

  var LInstance := TWorkspaceSheet(Tabs[AIndex]).InstanceId;
  var LWorkspace := FView.Workspace;
  PostDeferred(
    procedure
    begin
      if (GHostWorkspace = LWorkspace) and Assigned(LWorkspace) and (LWorkspace.HostOf(LInstance) <> 0) then
      begin
        LWorkspace.CloseScreen(LInstance);
      end;
    end);
end;

procedure TWorkspaceGroup.DoTabChange(ASender: TObject; ANewIndex: Integer);
begin
  if (FView.FSyncing > 0) or not Assigned(FView.Workspace) then
  begin
    Exit;
  end;

  var LSheet := ActiveSheet;
  if Assigned(LSheet) then
  begin
    FView.Tree.SetActive(LSheet.Key);
    FView.Workspace.SetActive(FView.HostId, LSheet.InstanceId);
  end;
end;

procedure TWorkspaceGroup.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FPressSheet := nil;
  if (AButton <> mbLeft) or FDragging or not InStrip(AX, AY) then
  begin
    Exit;
  end;

  var LIndex := TabAtPos(AX, AY);
  if (LIndex >= 0) and (Tabs[LIndex] is TWorkspaceSheet) then
  begin
    FPressSheet := TWorkspaceSheet(Tabs[LIndex]);
    FPressPos := ClientToScreen(Point(AX, AY));
  end;
end;

procedure TWorkspaceGroup.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LScreen := ClientToScreen(Point(AX, AY));
  if FDragging then
  begin
    FView.Workspace.TabDragMove(LScreen);
    Exit;
  end;

  // 탭 줄 안에서는 페이지 컨트롤이 자리 바꾸기를 한다. 줄을 벗어나 문턱을 넘으면 워크스페이스 끌기로 넘긴다.
  if Assigned(FPressSheet) and (ssLeft in AShift) and not InStrip(AX, AY) and BeyondThreshold(LScreen) and
    Assigned(FView.Workspace) and (FView.Workspace.Mode <> wsmSingle) then
  begin
    var LSheet := FPressSheet;
    FPressSheet := nil;
    var LLocal := ScreenToClient(FPressPos);
    // 페이지 컨트롤의 끌기를 줄 안에서 놓은 것으로 마친다 — 제 유령을 걷고 상태를 비운다.
    inherited MouseUp(mbLeft, [], LLocal.X, LLocal.Y);
    if FView.Workspace.BeginTabDrag(Self, LSheet, LScreen) then
    begin
      FDragging := True;
      MouseCapture := True;
    end;

    Exit;
  end;

  inherited;
end;

{ 줄 안에서 끌어 바꾼 차례를 나무에 적는다 — 안 적으면 다음에 나무를 따라 맞출 때 되돌아가고 배치에도 남지 않는다 }
procedure TWorkspaceGroup.KeepOrder;
begin
  if not Assigned(FView) or (FView.FSyncing > 0) or not Assigned(FView.Tree.FindGroup(FGroupId)) then
  begin
    Exit;
  end;

  var LKeys := FView.Tree.Tabs(FGroupId);
  if Length(LKeys) <> TabCount then
  begin
    Exit;
  end;

  var LChanged := False;
  for var I := 0 to TabCount - 1 do
  begin
    if not (Tabs[I] is TWorkspaceSheet) then
    begin
      Exit;
    end;
    LChanged := LChanged or (TWorkspaceSheet(Tabs[I]).Key <> LKeys[I]);
  end;

  if not LChanged then
  begin
    Exit;
  end;

  var LFront := FView.Tree.ActiveTab(FGroupId);
  var LActiveKey := FView.Tree.ActiveTab(FView.Tree.ActiveGroupId);
  for var I := 0 to TabCount - 1 do
  begin
    FView.Tree.Move(TWorkspaceSheet(Tabs[I]).Key, FGroupId, I);
  end;
  FView.Tree.SetActive(LFront);
  FView.Tree.SetActive(LActiveKey);
end;

procedure TWorkspaceGroup.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FPressSheet := nil;
  if FDragging and (AButton = mbLeft) then
  begin
    FDragging := False;
    MouseCapture := False;
    // 주의: 놓은 뒤 이 그룹이 풀릴 수 있다(마지막 탭을 떼어 냄) — 아래에서 Self 를 쓰지 않는다.
    FView.Workspace.TabDragDrop(ClientToScreen(Point(AX, AY)));
    Exit;
  end;

  inherited;
  if AButton = mbLeft then
  begin
    KeepOrder;
  end;
end;

procedure TWorkspaceGroup.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FDragging and (AKey = VK_ESCAPE) then
  begin
    FDragging := False;
    MouseCapture := False;
    FView.Workspace.TabDragCancel;
    AKey := 0;
    Exit;
  end;

  inherited;
end;

procedure TWorkspaceGroup.CancelPointerTracking;
begin
  inherited;

  if FDragging then
  begin
    FDragging := False;
    FView.Workspace.TabDragCancel;
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceScreenHost'}
constructor TWorkspaceScreenHost.Create(AWorkspace: TShellWorkspace; AHostId: Integer;
  ASheet: TWorkspaceSheet);
begin
  inherited Create;
  FWorkspace := AWorkspace;
  FHostId := AHostId;
  FSheet := ASheet;
  FSheet.FHost := Self;
end;

destructor TWorkspaceScreenHost.Destroy;
begin
  Detach;
  inherited;
end;

procedure TWorkspaceScreenHost.Detach;
begin
  if Assigned(FSheet) then
  begin
    FSheet.FHost := nil;
    FSheet := nil;
  end;
end;

procedure TWorkspaceScreenHost.Embed(AControl: TWinControl);
begin
  if not Assigned(FSheet) then
  begin
    raise EShellError.Create(SRes(@SWorkspaceNotBuilt));
  end;

  // 주의: 폼은 붙이기 전에 테두리를 없앤다 — 붙인 뒤 바꾸면 창 핸들을 다시 만든다.
  if (AControl is TCustomWinForm) and (TFormAccess(AControl).BorderStyle <> bsNone) then
  begin
    TFormAccess(AControl).BorderStyle := bsNone;
  end;

  { 일반 창·모달은 이 크기로 창을 맞춘다 — 얹으면 시트 크기로 늘어나 잃는다.
    주의: 처음 얹을 때(부모가 없을 때)만 읽는다. 옮길 때는 옛 시트의 값을 넘겨받는다(TransferTo) — 옮기는 중의 폼은 아직
      옛 자리에 붙어 있어, 크기를 물으면 사라지는 중인 부모 아래에 핸들을 지으려다 실패한다. }
  if Assigned(AControl.Parent) then
  begin
    // 넘겨받은 값을 그대로 둔다.
  end
  else
  if AControl is TCustomWinForm then
  begin
    FSheet.FDesignSize := TSize.Create(TCustomWinForm(AControl).ClientWidth, TCustomWinForm(AControl).ClientHeight);
  end
  else
  begin
    FSheet.FDesignSize := TSize.Create(AControl.Width, AControl.Height);
  end;

  // SC 폼은 얹힌 모드로 — 캡션·테두리 없는 그릇(BorderStyle 만으로는 SC 폼이 캡션을 다시 붙인다).
  var LEmbeddable: IEmbeddable;
  if Supports(AControl, IEmbeddable, LEmbeddable) then
  begin
    LEmbeddable.SetEmbedded(True);
  end;

  FSheet.FContent := AControl;
  AControl.FreeNotification(FSheet);
  AControl.Align := alClient;
  AControl.Parent := FSheet;
  AControl.Visible := True;
  // 화면이 정한 제목 — 프레임도 Caption 을 정하면 탭에 보인다. 없으면 화면 코드 그대로다.
  if (AControl is TCustomWinForm) and (TCustomWinForm(AControl).Caption <> '') then
  begin
    FSheet.Caption := TCustomWinForm(AControl).Caption;
  end
  else
  if (AControl is TCustomFrame) and (TCustomFrame(AControl).Caption <> '') then
  begin
    FSheet.Caption := TCustomFrame(AControl).Caption;
  end;
end;

function TWorkspaceScreenHost.WindowId: Integer;
begin
  Result := FHostId;
end;

procedure TWorkspaceScreenHost.SetCaption(const ACaption: string);
begin
  if Assigned(FSheet) then
  begin
    FSheet.Caption := ACaption;
  end;
end;

procedure TWorkspaceScreenHost.Activate;
begin
  if not Assigned(FSheet) or not Assigned(FSheet.View) then
  begin
    Exit;
  end;

  var LView := FSheet.View;
  LView.Tree.SetActive(FSheet.Key);
  LView.SyncFromTree;
  if Assigned(FWorkspace) then
  begin
    FWorkspace.SetActive(FHostId, FSheet.InstanceId);
  end;

  if Assigned(FFocus) then
  begin
    var LFocus := FFocus;
    FFocus := nil;
    var LForm := Vcl.WinForms.GetParentForm(FSheet, True);
    if Assigned(LForm) and FSheet.ContainsControl(LFocus) then
    begin
      // 창이 활성이면 바로 포커스를 주고, 아니면 활성화될 때 그 자리로 가게 적어 둔다.
      if LFocus.CanFocus then
      begin
        if LForm.Active then
        begin
          LFocus.SetFocus;
        end
        else
        begin
          LForm.ActiveControl := LFocus;
        end;
      end;
    end;
  end;
end;

procedure TWorkspaceScreenHost.Close;
begin
  var LSheet := FSheet;
  if not Assigned(LSheet) then
  begin
    Exit;
  end;

  Detach;
  var LContent := LSheet.Content;
  LSheet.ReleaseContent;
  LContent.Free;

  var LView := LSheet.View;
  LView.RemoveSheet(LSheet);
  if Assigned(FWorkspace) then
  begin
    FWorkspace.MaybeCloseEmpty(LView);
  end;
end;

procedure TWorkspaceScreenHost.TransferTo(const ATarget: IScreenHost);
begin
  var LTargetObject := ATarget as TObject;
  if not (LTargetObject is TWorkspaceScreenHost) or not Assigned(FSheet) or not Assigned(FSheet.Content) then
  begin
    raise EShellError.Create(SRes(@SWorkspaceNotBuilt));
  end;

  if Assigned(FWorkspace) and FWorkspace.ScreenHasModal(FSheet.InstanceId) then
  begin
    raise EShellError.Create(SRes(@SWorkspaceModalOpen));
  end;

  var LTarget := TWorkspaceScreenHost(LTargetObject);
  var LContent := FSheet.Content;

  // 포커스 자리를 기억한다 — 옮긴 뒤 새 호스트가 활성화되면 되돌린다.
  var LForm := Vcl.WinForms.GetParentForm(FSheet, True);
  if Assigned(LForm) and Assigned(LForm.ActiveControl) and LContent.ContainsControl(LForm.ActiveControl) then
  begin
    LTarget.FFocus := LForm.ActiveControl;
  end
  else
  if (LContent is TCustomWinForm) and Assigned(TCustomWinForm(LContent).ActiveControl) then
  begin
    LTarget.FFocus := TCustomWinForm(LContent).ActiveControl;
  end;

  // 화면이 띄운 드롭다운·팝업은 옛 자리에 매여 있다 — 닫는다.
  CloseUnrelatedPopups(nil);

  LTarget.FSheet.FInstanceId := FSheet.InstanceId;
  LTarget.FSheet.FMenuId := FSheet.MenuId;
  LTarget.FSheet.Caption := FSheet.Caption;
  LTarget.FSheet.FDesignSize := FSheet.FDesignSize;
  FSheet.ReleaseContent;
  LTarget.Embed(LContent);

  // VCL 은 부모를 바꿀 때 새 부모의 배율로 한 번 맞춘다. 맞지 않았으면(부모 핸들이 아직 없던 경우) 여기서 한 번 맞춘다.
  var LTargetPPI := LTarget.FSheet.CurrentPPI;
  if (LTargetPPI > 0) and (LContent.CurrentPPI <> LTargetPPI) then
  begin
    LContent.ScaleForPPI(LTargetPPI);
  end;

  // 옛 그릇은 내용 없이 닫는다. 주의: 비어 버린 옛 창을 여기서 닫지 않는다 — 코어가 아직 옮기는 중이라 그 창의
  //   화면(바로 이 화면)을 함께 닫아 버린다. 옮기기가 끝난 뒤에 닫는다.
  var LWorkspace := FWorkspace;
  var LHostId := FHostId;
  if Assigned(LWorkspace) then
  begin
    Inc(LWorkspace.FTransferring);
  end;

  try
    Close;
  finally
    if Assigned(LWorkspace) then
    begin
      Dec(LWorkspace.FTransferring);
    end;
  end;

  if Assigned(LWorkspace) then
  begin
    PostDeferred(
      procedure
      begin
        if GHostWorkspace = LWorkspace then
        begin
          LWorkspace.MaybeCloseEmpty(LWorkspace.ViewOf(LHostId));
        end;
      end);
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceHostView'}
constructor TWorkspaceHostView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTree := TLayoutTree.Create;
  FGroups := TDictionary<Integer, TWorkspaceGroup>.Create;
  FSheets := TDictionary<string, TWorkspaceSheet>.Create;
  FSplitters := TList<TDockSplitter>.Create;
  FSplitLinks := TDictionary<TDockSplitter, TSplitLink>.Create;

  FBody := TPanel.Create(Self);
  FBody.Parent := Self;
  FBody.Align := alClient;
  FBody.OnResize := BodyResize;
end;

destructor TWorkspaceHostView.Destroy;
begin
  // 주의: 자식이 풀리는 동안 시트·그룹이 이 목록을 부른다 — 목록을 먼저 비워 둔다.
  Inc(FSyncing);
  for var LSheet in FSheets.Values do
  begin
    LSheet.FView := nil;
  end;

  FSheets.Clear;
  FGroups.Clear;
  FSplitLinks.Clear;
  inherited;
  FSplitLinks.Free;
  FSplitters.Free;
  FSheets.Free;
  FGroups.Free;
  FTree.Free;
end;

procedure TWorkspaceHostView.Attach(AWorkspace: TShellWorkspace; AHostId: Integer);
begin
  FWorkspace := AWorkspace;
  FHostId := AHostId;
end;

procedure TWorkspaceHostView.Loaded;
begin
  inherited;

  // 서브 폼에 놓인 이름 붙은 호스트는 폼이 만들어질 때 셸 워크스페이스에 잇는다(메인 워크스페이스 자신은 빼고).
  if not (csDesigning in ComponentState) and (FHostName <> '') and not (Self is TShellWorkspace) and
    Assigned(GHostWorkspace) then
  begin
    GHostWorkspace.RegisterHostView(Self);
  end;
end;

procedure TWorkspaceHostView.BeforeDestruction;
begin
  // 주의: 자식(그룹·시트)이 풀리기 전에 뗀다 — 그 안의 화면을 메인으로 돌려보내려면 시트가 살아 있어야 한다.
  if FExternal and Assigned(FWorkspace) and (GHostWorkspace = FWorkspace) then
  begin
    FWorkspace.UnregisterHostView(Self);
  end;

  inherited;
end;

procedure TWorkspaceHostView.SetSingleScreen(AValue: Boolean);
begin
  FSingleScreen := AValue;
  for var LGroup in FGroups.Values do
  begin
    if AValue then
    begin
      LGroup.TabStyle := tsNone;
    end;
  end;
end;

procedure TWorkspaceHostView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FWelcome then
  begin
    FWelcome := nil;
  end;

  if (AComponent is TDockSplitter) and Assigned(FSplitters) then
  begin
    FSplitters.Remove(TDockSplitter(AComponent));
    FSplitLinks.Remove(TDockSplitter(AComponent));
  end;
end;

procedure TWorkspaceHostView.SetWelcome(AControl: TWinControl);
begin
  FWelcome := AControl;
  if Assigned(AControl) then
  begin
    AControl.FreeNotification(Self);
    AControl.Parent := FBody;
    AControl.Align := alClient;
  end;

  SyncFromTree;
end;

function TWorkspaceHostView.HostForm: TCustomWinForm;
begin
  Result := Vcl.WinForms.GetParentForm(Self, True);
end;

function TWorkspaceHostView.FindSheet(const AKey: string): TWorkspaceSheet;
begin
  if not FSheets.TryGetValue(AKey, Result) then
  begin
    Result := nil;
  end;
end;

function TWorkspaceHostView.Group(AGroupId: Integer): TWorkspaceGroup;
begin
  if not FGroups.TryGetValue(AGroupId, Result) then
  begin
    Result := nil;
  end;
end;

function TWorkspaceHostView.Sheets: TArray<TWorkspaceSheet>;
begin
  Result := nil;
  for var LKey in FTree.AllTabs do
  begin
    var LSheet := FindSheet(LKey);
    if Assigned(LSheet) then
    begin
      Result := Result + [LSheet];
    end;
  end;
end;

function TWorkspaceHostView.ActiveSheet: TWorkspaceSheet;
begin
  Result := FindSheet(FTree.ActiveTab(FTree.ActiveGroupId));
end;

procedure TWorkspaceHostView.RemoveSheet(ASheet: TWorkspaceSheet);
begin
  if not Assigned(ASheet) then
  begin
    Exit;
  end;

  FTree.Remove(ASheet.Key);
  FSheets.Remove(ASheet.Key);
  if Assigned(ASheet.PageControl) then
  begin
    ASheet.PageControl.ExtractTabSheet(ASheet);
  end;

  ASheet.FView := nil;
  ASheet.Free;
  SyncFromTree;
end;

procedure TWorkspaceHostView.SyncFromTree;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  Inc(FSyncing);
  try
    { 홈 탭은 늘 제 그룹의 맨 앞이다 — 앞자리에 놓은 탭이 있으면 되돌린다 }
    if FWorkspace = Self then
    begin
      var LHome := FWorkspace.HomeSheet;
      if Assigned(LHome) and (FTree.GroupOf(LHome.Key) <> 0) then
      begin
        var LHomeGroup := FTree.GroupOf(LHome.Key);
        if FTree.Tabs(LHomeGroup)[0] <> LHome.Key then
        begin
          var LFront := FTree.ActiveTab(LHomeGroup);
          var LActiveKey := FTree.ActiveTab(FTree.ActiveGroupId);
          FTree.Move(LHome.Key, LHomeGroup, 0);
          FTree.SetActive(LFront);
          FTree.SetActive(LActiveKey);
        end;
      end;
    end;

    var LIds := FTree.GroupIds;
    var LNew := TDictionary<Integer, TWorkspaceGroup>.Create;
    var LClaimed := TList<TWorkspaceGroup>.Create;
    try
      // 그룹 컨트롤을 고른다 — 그 그룹의 첫 탭이 이미 든 컨트롤을 먼저 쓴다(번호가 바뀌어도 탭이 옮겨 다니지 않게).
      for var LId in LIds do
      begin
        var LGroup: TWorkspaceGroup := nil;
        for var LKey in FTree.Tabs(LId) do
        begin
          var LSheet := FindSheet(LKey);
          if Assigned(LSheet) and (LSheet.PageControl is TWorkspaceGroup) and
            not LClaimed.Contains(TWorkspaceGroup(LSheet.PageControl)) and
            (TWorkspaceGroup(LSheet.PageControl).View = Self) then
          begin
            LGroup := TWorkspaceGroup(LSheet.PageControl);
            Break;
          end;
        end;

        if not Assigned(LGroup) and FGroups.TryGetValue(LId, LGroup) and LClaimed.Contains(LGroup) then
        begin
          LGroup := nil;
        end;

        if not Assigned(LGroup) then
        begin
          for var LOld in FGroups.Values do
          begin
            if not LClaimed.Contains(LOld) and (LOld.TabCount = 0) then
            begin
              LGroup := LOld;
              Break;
            end;
          end;
        end;

        if not Assigned(LGroup) then
        begin
          LGroup := TWorkspaceGroup.CreateGroup(Self);
          LGroup.Parent := FBody;
          if Assigned(FWorkspace) then
          begin
            FWorkspace.StyleGroup(LGroup);
          end;
        end;

        LGroup.FGroupId := LId;
        LClaimed.Add(LGroup);
        LNew.Add(LId, LGroup);
      end;

      // 탭 차례를 나무에 맞춘다.
      for var LId in LIds do
      begin
        var LGroup := LNew[LId];
        var LIndex := 0;
        for var LKey in FTree.Tabs(LId) do
        begin
          var LSheet := FindSheet(LKey);
          if not Assigned(LSheet) then
          begin
            Continue;
          end;

          if (LSheet.PageControl <> LGroup) or (LGroup.IndexOfTab(LSheet) <> LIndex) then
          begin
            LGroup.InsertTabSheet(LSheet, LIndex, False);
          end;

          Inc(LIndex);
        end;

        var LActive := FindSheet(FTree.ActiveTab(LId));
        if Assigned(LActive) and (LActive.PageControl = LGroup) and (LGroup.ActivePage <> LActive) then
        begin
          LGroup.ActivateTab(LActive);
        end;
      end;

      // 쓰이지 않은 그룹 컨트롤은 푼다 — 남은 탭이 있으면(나무에 없는 시트) 먼저 빼 둔다.
      for var LOld in FGroups.Values do
      begin
        if not LClaimed.Contains(LOld) then
        begin
          while LOld.TabCount > 0 do
          begin
            LOld.ExtractTabSheet(LOld.Tabs[0]);
          end;

          LOld.Free;
        end;
      end;

      FGroups.Clear;
      for var LPair in LNew do
      begin
        FGroups.Add(LPair.Key, LPair.Value);
      end;
    finally
      LClaimed.Free;
      LNew.Free;
    end;

    // 방식: 화면 하나면 탭 줄을 감춘다.
    var LSingle := Assigned(FWorkspace) and (FWorkspace.Mode = wsmSingle);
    for var LGroup in FGroups.Values do
    begin
      for var I := 0 to LGroup.TabCount - 1 do
      begin
        LGroup.Tabs[I].TabVisible := not LSingle;
      end;
    end;

    { 떼어 낸 떠 있는 창에 화면이 하나뿐이면 일반 폼처럼 — 탭 줄 없이 본문만 둔다(제목은 창 캡션바가 보인다). 다른 화면을
      끌어 넣어 둘 이상이 되면 탭 줄을 되살려 워크스페이스로 돈다. 메인·서브 폼의 호스트는 늘 탭 줄을 둔다.
      주의: TabVisible 이 아니라 TabStyle 로 감춘다 — 탭을 숨기면 그 시트가 활성 페이지에서 빠진다. }
    var LFloating := Assigned(FWorkspace) and (Self <> FWorkspace) and not FExternal;
    var LLone := LFloating and (FTree.TabCount = 1);
    for var LGroup in FGroups.Values do
    begin
      if FSingleScreen or LLone then
      begin
        LGroup.TabStyle := tsNone;
      end
      else
      if LGroup.TabStyle = tsNone then
      begin
        LGroup.TabStyle := LGroup.FNormalStyle;
      end;
    end;

    var LEmpty := FTree.TabCount = 0;
    if Assigned(FWelcome) then
    begin
      FWelcome.Visible := LEmpty;
      if LEmpty then
      begin
        FWelcome.BringToFront;
      end;
    end;

    for var LGroup in FGroups.Values do
    begin
      LGroup.Visible := not (LEmpty and Assigned(FWelcome));
    end;

    LayoutGroups;
  finally
    Dec(FSyncing);
  end;
end;

function TWorkspaceHostView.TakeSplitter: TDockSplitter;
begin
  if FUsedSplitters < FSplitters.Count then
  begin
    Result := FSplitters[FUsedSplitters];
  end
  else
  begin
    Result := TDockSplitter.Create(Self);
    Result.Parent := FBody;
    Result.OnSplitDrag := SplitterDrag;
    Result.FreeNotification(Self);
    FSplitters.Add(Result);
  end;

  Inc(FUsedSplitters);
  Result.Visible := True;
end;

procedure TWorkspaceHostView.PlaceNode(ANode: TLayoutNode; const ARect: TRect);
var
  LLink: TSplitLink;
begin
  if ANode.Kind = slnGroup then
  begin
    var LGroup := Group(ANode.GroupId);
    if Assigned(LGroup) then
    begin
      LGroup.SetBounds(ARect.Left, ARect.Top, Max(0, ARect.Width), Max(0, ARect.Height));
    end;

    Exit;
  end;

  var LHorizontal := ANode.Direction = sldHorizontal;
  var LCount := ANode.ChildCount;
  var LThick := Max(1, MulDiv(DOCK_SPLITTER_SIZE, CurrentPPI, 96));
  var LTotal := ARect.Height;
  if LHorizontal then
  begin
    LTotal := ARect.Width;
  end;

  var LAvail := Max(0, LTotal - LThick * (LCount - 1));
  var LPos := 0;
  if LHorizontal then
  begin
    LPos := ARect.Left;
  end
  else
  begin
    LPos := ARect.Top;
  end;

  var LUsed := 0;
  for var I := 0 to LCount - 1 do
  begin
    var LSize := Round(LAvail * ANode.Ratio(I));
    if I = LCount - 1 then
    begin
      LSize := LAvail - LUsed;
    end;

    LUsed := LUsed + LSize;
    var LChild: TRect;
    if LHorizontal then
    begin
      LChild := TRect.Create(LPos, ARect.Top, LPos + LSize, ARect.Bottom);
    end
    else
    begin
      LChild := TRect.Create(ARect.Left, LPos, ARect.Right, LPos + LSize);
    end;

    PlaceNode(ANode.Child(I), LChild);
    LPos := LPos + LSize;

    if I < LCount - 1 then
    begin
      var LSplitter := TakeSplitter;
      if LHorizontal then
      begin
        LSplitter.Orientation := doHorizontal;
        LSplitter.SetBounds(LPos, ARect.Top, LThick, ARect.Height);
      end
      else
      begin
        LSplitter.Orientation := doVertical;
        LSplitter.SetBounds(ARect.Left, LPos, ARect.Width, LThick);
      end;

      LSplitter.BringToFront;
      LLink.Node := ANode;
      LLink.Index := I;
      LLink.Total := LAvail;
      FSplitLinks.AddOrSetValue(LSplitter, LLink);
      LPos := LPos + LThick;
    end;
  end;
end;

procedure TWorkspaceHostView.LayoutGroups;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FUsedSplitters := 0;
  FSplitLinks.Clear;
  if not (Assigned(FWelcome) and (FTree.TabCount = 0)) then
  begin
    PlaceNode(FTree.Root, FBody.ClientRect);
  end;

  for var I := FUsedSplitters to FSplitters.Count - 1 do
  begin
    FSplitters[I].Visible := False;
  end;
end;

procedure TWorkspaceHostView.BodyResize(ASender: TObject);
begin
  if FSyncing = 0 then
  begin
    LayoutGroups;
  end;
end;

procedure TWorkspaceHostView.SplitterDrag(ASender: TDockSplitter; ADelta: Integer);
var
  LLink: TSplitLink;
begin
  if not FSplitLinks.TryGetValue(ASender, LLink) or (LLink.Total <= 0) then
  begin
    Exit;
  end;

  var LRatios: TArray<Double> := nil;
  for var I := 0 to LLink.Node.ChildCount - 1 do
  begin
    LRatios := LRatios + [LLink.Node.Ratio(I)];
  end;

  var LShift := ADelta / LLink.Total;
  var LLeft := LRatios[LLink.Index] + LShift;
  var LRight := LRatios[LLink.Index + 1] - LShift;
  if (LLeft < MIN_RATIO) or (LRight < MIN_RATIO) then
  begin
    Exit;
  end;

  LRatios[LLink.Index] := LLeft;
  LRatios[LLink.Index + 1] := LRight;
  FTree.SetRatios(LLink.Node, LRatios);
  LayoutGroups;
end;

function TWorkspaceHostView.Geometry: TArray<TWsGroupGeometry>;
begin
  Result := nil;
  for var LId in FTree.GroupIds do
  begin
    var LGroup := Group(LId);
    if Assigned(LGroup) and LGroup.Visible then
    begin
      Result := Result + [TWsGroupGeometry.Make(LId, LGroup.BodyScreenRect, LGroup.StripScreenRect,
        LGroup.TabScreenRects)];
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceScreen'}
procedure TWorkspaceScreenWatch.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FScreen.FControl) then
  begin
    FScreen.ControlGone;
  end;
end;

constructor TWorkspaceScreen.Create(AWorkspace: TShellWorkspace; AControl: TWinControl; const AHost: IScreenHost);
begin
  inherited Create;
  FWorkspace := AWorkspace;
  FControl := AControl;
  FHost := AHost;
  Supports(AControl, IShellScreen, FInner);
  FWatch := TWorkspaceScreenWatch.Create(nil);
  FWatch.FScreen := Self;
  AControl.FreeNotification(FWatch);
end;

destructor TWorkspaceScreen.Destroy;
begin
  FWatch.Free;
  inherited;
end;

procedure TWorkspaceScreen.ControlGone;
begin
  FInner := nil;
  FControl := nil;
end;

function TWorkspaceScreen.DeclaredCommands: TArray<string>;
begin
  Result := nil;
  if Assigned(FInner) then
  begin
    Result := FInner.DeclaredCommands;
  end;
end;

procedure TWorkspaceScreen.HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
begin
  if Assigned(FInner) then
  begin
    FInner.HandleCommand(ACommand, ARequest, AResponse);
  end;
end;

function TWorkspaceScreen.CanClose: Boolean;
begin
  if Assigned(FInner) then
  begin
    Exit(FInner.CanClose);
  end;

  Result := True;
  if FControl is TCustomWinForm then
  begin
    Result := TCustomWinForm(FControl).CloseQuery;
  end;
end;

procedure TWorkspaceScreen.ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
begin
  var LObject := FHost as TObject;
  if (LObject is TWorkspaceScreenHost) and Assigned(TWorkspaceScreenHost(LObject).Sheet) then
  begin
    TWorkspaceScreenHost(LObject).Sheet.FInstanceId := AInstanceId;
  end;

  // 그릇은 코어가 들고 있다 — 여기서 붙들면 순환이 된다.
  FHost := nil;
  if Assigned(FInner) then
  begin
    FInner.ScreenAttached(AShell, AInstanceId);
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceFactory'}
constructor TWorkspaceFactory.Create(AWorkspace: TShellWorkspace);
begin
  inherited Create;
  FWorkspace := AWorkspace;
end;

function TWorkspaceFactory.CreateScreen(const AScreenId: string; const AHost: IScreenHost;
  const AParams: IValue): IShellScreen;
begin
  if FWorkspace.IsHome(AScreenId) then
  begin
    var LHome := FWorkspace.FHomeClass.Create(nil);
    try
      TWorkspaceScreenHost(AHost as TObject).Embed(LHome);
    except
      LHome.Free;
      raise;
    end;
    Exit(TWorkspaceScreen.Create(FWorkspace, LHome, AHost));
  end;

  var LRegistry := FWorkspace.Registry;
  if not Assigned(LRegistry) then
  begin
    LRegistry := TScreenRegistry.Instance;
  end;

  var LSource := LRegistry.Resolve(AScreenId);
  if LSource.Kind = sskPackageUnloaded then
  begin
    // 패키지 관리자가 실어 주면 다시 찾는다(5장의 업데이트 경로를 여기서 탄다).
    if not Assigned(FWorkspace.OnEnsurePackage) or not FWorkspace.OnEnsurePackage(AScreenId, LSource.PackageId) then
    begin
      raise EShellError.CreateFmt(SRes(@SWorkspacePackage), [AScreenId, LSource.PackageId]);
    end;

    LSource := LRegistry.Resolve(AScreenId);
  end;

  if LSource.Kind = sskUnknown then
  begin
    raise EShellError.CreateFmt(SRes(@SWorkspaceUnknownCode), [AScreenId]);
  end;

  var LControl: TWinControl := nil;
  if LSource.Kind <> sskNative then
  begin
    if Assigned(FWorkspace.OnCreateScreen) then
    begin
      LControl := FWorkspace.OnCreateScreen(LSource, AParams);
    end;

    if not Assigned(LControl) then
    begin
      raise EShellError.CreateFmt(SRes(@SWorkspaceNotNative), [AScreenId]);
    end;
  end
  else
  begin
    if not Assigned(LSource.Factory) then
    begin
      raise EShellError.CreateFmt(SRes(@SWorkspaceNotNative), [AScreenId]);
    end;

    var LInstance := LSource.Factory.CreateInstance(AScreenId, AParams);
    LControl := ScreenControl(LInstance);
    if not Assigned(LControl) then
    begin
      if Assigned(LInstance) then
      begin
        LInstance.Instance.Free;
      end;

      raise EShellError.CreateFmt(SRes(@SWorkspaceNotNative), [AScreenId]);
    end;
  end;

  try
    TWorkspaceScreenHost(AHost as TObject).Embed(LControl);
  except
    LControl.Free;
    raise;
  end;

  Result := TWorkspaceScreen.Create(FWorkspace, LControl, AHost);
end;
{$ENDREGION}

{$REGION 'TWorkspaceHostRef'}
constructor TWorkspaceHostRef.Create(AWorkspace: TShellWorkspace; AHostId: Integer);
begin
  inherited Create;
  FWorkspace := AWorkspace;
  FHostId := AHostId;
end;

function TWorkspaceHostRef.Id: Integer;
begin
  Result := FHostId;
end;

function TWorkspaceHostRef.IsMain: Boolean;
begin
  Result := (GHostWorkspace = FWorkspace) and Assigned(FWorkspace) and (FWorkspace.HostId = FHostId);
end;

function TWorkspaceHostRef.Monitor: Integer;
begin
  Result := -1;
  if (GHostWorkspace <> FWorkspace) or not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  var LForm := FWorkspace.HostFormOf(FHostId);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  var LMonitor := MonitorOf(LForm);
  for var I := 0 to Screen.MonitorCount - 1 do
  begin
    if Screen.Monitors[I] = LMonitor then
    begin
      Exit(I);
    end;
  end;
end;

function TWorkspaceHostRef.Screens: TArray<Integer>;
begin
  Result := nil;
  if (GHostWorkspace <> FWorkspace) or not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  var LView := FWorkspace.ViewOf(FHostId);
  if Assigned(LView) then
  begin
    for var LSheet in LView.Sheets do
    begin
      Result := Result + [LSheet.InstanceId];
    end;
  end;
end;

procedure TWorkspaceHostRef.Activate;
begin
  if (GHostWorkspace = FWorkspace) and Assigned(FWorkspace) then
  begin
    FWorkspace.ActivateHost(FHostId);
  end;
end;

function TWorkspaceHostRef.Close: Boolean;
begin
  Result := False;
  if (GHostWorkspace <> FWorkspace) or not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  if IsMain then
  begin
    FWorkspace.MainForm.Close;
    Exit(True);
  end;

  Result := FWorkspace.CloseHost(FHostId);
end;
{$ENDREGION}

{$REGION 'TWorkspaceAddOnLink'}
constructor TWorkspaceAddOnLink.Create(AWorkspace: TShellWorkspace);
begin
  inherited Create;
  FWorkspace := AWorkspace;
end;

procedure TWorkspaceAddOnLink.Detach;
begin
  FWorkspace := nil;
end;

function TWorkspaceAddOnLink.CloseModuleScreens(AModule: HMODULE; const AAddOnId: string): Boolean;
begin
  Result := True;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.CloseModuleScreens(AModule);
  end;
end;

function TWorkspaceAddOnLink.HostRoots: TArray<TComponent>;
begin
  Result := nil;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.HostRoots;
  end;
end;
{$ENDREGION}

{$REGION 'TWorkspaceService'}
constructor TWorkspaceService.Create(AWorkspace: TShellWorkspace);
begin
  inherited Create;
  FWorkspace := AWorkspace;
end;

procedure TWorkspaceService.Detach;
begin
  FWorkspace := nil;
end;

function TWorkspaceService.Open(const ASpec: TLaunchSpec): Integer;
begin
  Result := 0;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.Open(ASpec);
  end;
end;

function TWorkspaceService.ActiveScreen: Integer;
begin
  Result := 0;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.ActiveInstance;
  end;
end;

function TWorkspaceService.ActiveHost: IWorkspaceHost;
begin
  Result := nil;
  if Assigned(FWorkspace) then
  begin
    Result := TWorkspaceHostRef.Create(FWorkspace, FWorkspace.ActiveHostId);
  end;
end;

function TWorkspaceService.Screens(AAllHosts: Boolean): TArray<Integer>;
begin
  Result := nil;
  if not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  if AAllHosts then
  begin
    Exit(FWorkspace.AllScreens);
  end;

  Result := TWorkspaceHostRef.Create(FWorkspace, FWorkspace.ActiveHostId).Screens;
end;

function TWorkspaceService.HostCount: Integer;
begin
  Result := 0;
  if Assigned(FWorkspace) then
  begin
    Result := Length(FWorkspace.HostIds);
  end;
end;

function TWorkspaceService.GetHost(AIndex: Integer): IWorkspaceHost;
begin
  Result := nil;
  if not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  var LIds := FWorkspace.HostIds;
  if (AIndex >= 0) and (AIndex < Length(LIds)) then
  begin
    Result := TWorkspaceHostRef.Create(FWorkspace, LIds[AIndex]);
  end;
end;

function TWorkspaceService.FindHost(AHostId: Integer): IWorkspaceHost;
begin
  Result := nil;
  if Assigned(FWorkspace) and Assigned(FWorkspace.ViewOf(AHostId)) then
  begin
    Result := TWorkspaceHostRef.Create(FWorkspace, AHostId);
  end;
end;

function TWorkspaceService.HostOf(AInstanceId: Integer): IWorkspaceHost;
begin
  Result := nil;
  if Assigned(FWorkspace) then
  begin
    Result := FindHost(FWorkspace.HostOf(AInstanceId));
  end;
end;

function TWorkspaceService.NewHost(AMonitor: Integer; const ARect: TRect): IWorkspaceHost;
begin
  Result := nil;
  if Assigned(FWorkspace) then
  begin
    Result := TWorkspaceHostRef.Create(FWorkspace, FWorkspace.NewHost(AMonitor, ARect));
  end;
end;

procedure TWorkspaceService.MoveScreen(AInstanceId: Integer; const AHost: IWorkspaceHost; const ADrop: TDropSpec);
begin
  if not Assigned(FWorkspace) then
  begin
    Exit;
  end;

  var LHostId := 0;
  if Assigned(AHost) then
  begin
    LHostId := AHost.Id;
  end;

  FWorkspace.MoveScreen(AInstanceId, LHostId, ADrop);
end;

function TWorkspaceService.SaveLayout: string;
begin
  Result := '';
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.SaveLayout;
  end;
end;

function TWorkspaceService.RestoreLayout(const AJson: string): TArray<string>;
begin
  Result := nil;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.RestoreLayout(AJson);
  end;
end;

function TWorkspaceService.AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
begin
  Result := -1;
  if Assigned(FWorkspace) then
  begin
    Result := FWorkspace.AddNotifier(ANotifier);
  end;
end;

procedure TWorkspaceService.RemoveNotifier(AIndex: Integer);
begin
  if Assigned(FWorkspace) then
  begin
    FWorkspace.RemoveNotifier(AIndex);
  end;
end;
{$ENDREGION}

{$REGION 'TShellWorkspace'}
constructor TShellWorkspace.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMode := wsmSplit;
  FTearOff := True;
  FTabListButton := True;
  FTabMarginStart := 8;
  FTabMove := True;
  FFloatingCloseReturnsScreens := True;
  FFloatingStatusBar := True;
  FShowNewHosts := True;
  FViews := TObjectDictionary<Integer, TWorkspaceHostView>.Create;
  FWindows := TDictionary<Integer, TWorkspaceWindow>.Create;
  FHiddenForMain := TList<Integer>.Create;
  FModalWindows := TList<TWorkspaceWindow>.Create;
  FPendingViews := TList<TWorkspaceHostView>.Create;
  FNotifiers := TNotifierList<IWorkspaceNotifier>.Create;
  FServiceImpl := TWorkspaceService.Create(Self);
  FService := TWorkspaceService(FServiceImpl);
  FAddOnLink := TWorkspaceAddOnLink.Create(Self);
  FDragTarget.HostId := -1;
end;

destructor TShellWorkspace.Destroy;
begin
  Shutdown;
  TWorkspaceService(FServiceImpl).Detach;
  FService := nil;
  TWorkspaceAddOnLink(FAddOnLink as TObject).Detach;
  FAddOnLink := nil;
  FNotifiers.Free;
  FHiddenForMain.Free;
  // 주의: nil 로 둔다 — 아래 inherited 가 자식을 풀며 Notification 을 부르고, 거기서 이 목록을 본다.
  FreeAndNil(FModalWindows);
  FreeAndNil(FPendingViews);
  FWindows.Free;
  FViews.Free;
  FreeAndNil(FDragGhost);
  FreeAndNil(FDragGuides);
  inherited;
end;

procedure TShellWorkspace.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FMainForm) then
  begin
    FMainForm := nil;
  end;

  if (AOperation = opRemove) and (AComponent is TWorkspaceHostView) and Assigned(FPendingViews) then
  begin
    FPendingViews.Remove(TWorkspaceHostView(AComponent));
  end;
end;

procedure TShellWorkspace.Build(AMainForm: TCustomWinForm);
begin
  if FBuilt then
  begin
    Exit;
  end;

  FMainForm := AMainForm;
  if Assigned(FMainForm) then
  begin
    FMainForm.FreeNotification(Self);
  end;

  // 셸 코어 — 생성자가 메인 호스트를 만든다(CreateWindow 첫 호출).
  FShell := TAppShell.Create(Self, TWorkspaceFactory.Create(Self));
  FShellIntf := FShell;
  FShell.Authorizer :=
    function(const AScreenId: string): Boolean
    begin
      Result := not Assigned(FAuthorizer) or IsHome(AScreenId) or FAuthorizer(AScreenId);
    end;

  FBuilt := True;
  FActiveHostId := HostId;
  AddCommands;

  // 셸보다 먼저 만들어진 서브 폼의 호스트를 잇는다.
  for var LView in FPendingViews.ToArray do
  begin
    FPendingViews.Remove(LView);
    RegisterHostView(LView);
  end;

  GPrevHostWindow := ActiveHostWindow;
  GHostWorkspace := Self;
  ActiveHostWindow := WorkspaceActiveHostWindow;
  FLangObserver := TLang.Instance.RegisterObserver(
    procedure
    begin
      ApplyLanguage;
    end);
end;

procedure TShellWorkspace.Shutdown;
begin
  if not FBuilt then
  begin
    Exit;
  end;

  TabDragCancel;
  // 주의: 유닛 종료 뒤에 풀리는 워크스페이스(주인이 Application 이 아닌 폼)는 언어 싱글턴이 이미 없다.
  if Assigned(TLang.Instance) then
  begin
    TLang.Instance.UnregisterObserver(FLangObserver);
  end;
  if GHostWorkspace = Self then
  begin
    ActiveHostWindow := GPrevHostWindow;
    GHostWorkspace := nil;
    GPrevHostWindow := nil;
  end;

  // 화면을 닫는다(묻지 않는다 — 앱이 끝나는 길이다. 물음은 CloseQueryAll 이 먼저 했다).
  if Assigned(FShell) then
  begin
    for var LId in AllScreens do
    begin
      var LSheet := SheetOfInstance(LId);
      if Assigned(LSheet) and Assigned(LSheet.FHost) then
      begin
        // 주의: 코어가 인스턴스를 잊으면 그릇의 마지막 참조가 풀린다 — 먼저 붙들어 둔다.
        var LHost: IScreenHost := LSheet.FHost;
        FShell.ScreenClosed(LId);
        LHost.Close;
      end;
    end;
  end;

  for var LWindow in FWindows.Values.ToArray do
  begin
    if Assigned(FOnWindowDestroying) then
    begin
      FOnWindowDestroying(LWindow);
    end;

    LWindow.Free;
  end;

  FWindows.Clear;
  FViews.Clear;
  if Assigned(GDoomed) then
  begin
    for var LObject in GDoomed.ToArray do
    begin
      FreeDoomed(LObject);
    end;
  end;

  FNotifiers.DestroyAll;
  FShellIntf := nil;
  FShell := nil;
  FBuilt := False;
end;

procedure TShellWorkspace.MainFormMessage(const AMessage: TMessage);
begin
  if not FBuilt then
  begin
    Exit;
  end;

  case AMessage.Msg of
    WM_ACTIVATE:
      begin
        if LoWord(AMessage.WParam) <> WA_INACTIVE then
        begin
          var LSheet := ActiveSheet;
          var LInstance := 0;
          if Assigned(LSheet) then
          begin
            LInstance := LSheet.InstanceId;
          end;

          SetActive(HostId, LInstance);
        end;
      end;
    WM_SIZE:
      begin
        if not FFloatingFollowMain then
        begin
          Exit;
        end;

        if AMessage.WParam = SIZE_MINIMIZED then
        begin
          for var LPair in FWindows do
          begin
            if HostShown(LPair.Value) then
            begin
              ShowWindow(LPair.Value.Handle, SW_HIDE);
              FHiddenForMain.Add(LPair.Key);
            end;
          end;
        end
        else
        if (AMessage.WParam = SIZE_RESTORED) or (AMessage.WParam = SIZE_MAXIMIZED) then
        begin
          for var LId in FHiddenForMain do
          begin
            var LWindow := WindowOfHost(LId);
            if Assigned(LWindow) then
            begin
              ShowWindow(LWindow.Handle, SW_SHOWNOACTIVATE);
            end;
          end;

          FHiddenForMain.Clear;
        end;
      end;
  end;
end;

procedure TShellWorkspace.ApplyLanguage;
begin
  { 앱이 준 제목은 앱이 바꾼다 — 우리 문구만 다시 쓴다 }
  var LHome := HomeSheet;
  if Assigned(LHome) and (FHomeCaption = '') and (LHome.Caption = FHomeShown) then
  begin
    FHomeShown := SRes(@SWorkspaceHome);
    LHome.Caption := FHomeShown;
  end;

  for var LWindow in FWindows.Values do
  begin
    LWindow.ApplyLanguage;
  end;

  if FCommandsAdded then
  begin
    FCommandsAdded := False;
    AddCommands;
  end;
end;

procedure TShellWorkspace.DoNotify(const AProc: TNotifierList<IWorkspaceNotifier>.TNotifyProc);
begin
  FNotifiers.Notify(AProc);
end;

function TShellWorkspace.AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
begin
  Result := FNotifiers.Add(ANotifier);
end;

procedure TShellWorkspace.RemoveNotifier(AIndex: Integer);
begin
  FNotifiers.Remove(AIndex);
end;

function TShellWorkspace.NewKey(const AScreenId: string): string;
begin
  Inc(FNextKey);
  Result := Format('%s%s#%d', [KEY_PREFIX, AScreenId, FNextKey]);
end;

function TShellWorkspace.Monitors: TArray<TWsMonitor>;
begin
  if Assigned(FMonitorSource) then
  begin
    Exit(FMonitorSource());
  end;

  Result := WorkspaceSystemMonitors;
end;

function TShellWorkspace.CurrentWorkAreas: TArray<TRect>;
begin
  Result := WorkspaceWorkAreas(Monitors);
end;

function TShellWorkspace.MonitorWorkAreas: TArray<TRect>;
begin
  Result := CurrentWorkAreas;
end;

function TShellWorkspace.HostIds: TArray<Integer>;
begin
  Result := nil;
  if not FBuilt then
  begin
    Exit;
  end;

  Result := [HostId];
  var LIds := FViews.Keys.ToArray;
  TArray.Sort<Integer>(LIds);
  for var LId in LIds do
  begin
    if LId <> HostId then
    begin
      Result := Result + [LId];
    end;
  end;
end;

function TShellWorkspace.ViewOf(AHostId: Integer): TWorkspaceHostView;
begin
  if FBuilt and (AHostId = HostId) then
  begin
    Exit(Self);
  end;

  if not FViews.TryGetValue(AHostId, Result) then
  begin
    Result := nil;
  end;
end;

function TShellWorkspace.WindowOfHost(AHostId: Integer): TWorkspaceWindow;
begin
  if not FWindows.TryGetValue(AHostId, Result) then
  begin
    Result := nil;
  end;
end;

function TShellWorkspace.WindowOf(AHostId: Integer): TWorkspaceWindow;
begin
  Result := WindowOfHost(AHostId);
end;

function TShellWorkspace.HostFormOf(AHostId: Integer): TCustomWinForm;
begin
  if FBuilt and (AHostId = HostId) then
  begin
    Result := FMainForm;
    if not Assigned(Result) then
    begin
      Result := Vcl.WinForms.GetParentForm(Self, True);
    end;

    Exit;
  end;

  var LView := ViewOf(AHostId);
  if Assigned(LView) and LView.External then
  begin
    // 서브 폼의 호스트 — 그 뷰를 담은 폼.
    Exit(Vcl.WinForms.GetParentForm(LView, True));
  end;

  Result := WindowOfHost(AHostId);
end;

function TShellWorkspace.SheetOfInstance(AInstanceId: Integer): TWorkspaceSheet;
begin
  Result := nil;
  if AInstanceId <= 0 then
  begin
    Exit;
  end;

  for var LId in HostIds do
  begin
    var LView := ViewOf(LId);
    for var LSheet in LView.FSheets.Values do
    begin
      if LSheet.InstanceId = AInstanceId then
      begin
        Exit(LSheet);
      end;
    end;
  end;
end;

function TShellWorkspace.HostOf(AInstanceId: Integer): Integer;
begin
  Result := 0;
  var LSheet := SheetOfInstance(AInstanceId);
  if Assigned(LSheet) and Assigned(LSheet.View) then
  begin
    Result := LSheet.View.HostId;
  end;
end;

function TShellWorkspace.ScreenOrder: TArray<TWorkspaceSheet>;
begin
  Result := nil;
  for var LId in HostIds do
  begin
    Result := Result + ViewOf(LId).Sheets;
  end;
end;

function TShellWorkspace.AllScreens: TArray<Integer>;
begin
  Result := nil;
  for var LSheet in ScreenOrder do
  begin
    if LSheet.InstanceId > 0 then
    begin
      Result := Result + [LSheet.InstanceId];
    end;
  end;
end;

function TShellWorkspace.CountScreens(const ACode: string): Integer;
begin
  Result := 0;
  for var LSheet in ScreenOrder do
  begin
    if SameText(LSheet.ScreenId, ACode) then
    begin
      Inc(Result);
    end;
  end;
end;

function TShellWorkspace.CountModuleScreens(AModule: HMODULE): Integer;
begin
  Result := 0;
  for var LSheet in ScreenOrder do
  begin
    if Assigned(LSheet.Content) and (FindClassHInstance(LSheet.Content.ClassType) = AModule) then
    begin
      Inc(Result);
    end;
  end;
end;

function TShellWorkspace.CloseModuleScreens(AModule: HMODULE): Boolean;
var
  LScreen: IShellScreen;
begin
  var LIds: TArray<Integer> := nil;
  for var LSheet in ScreenOrder do
  begin
    if Assigned(LSheet.Content) and (FindClassHInstance(LSheet.Content.ClassType) = AModule) then
    begin
      // 먼저 모두에게 묻는다 — 반쯤 닫힌 채 내리기를 멈추면 사용자는 화면 몇 개만 잃는다.
      if Supports(LSheet.Content, IShellScreen, LScreen) then
      begin
        if not LScreen.CanClose then
        begin
          Exit(False);
        end;
      end
      else
      if (LSheet.Content is TCustomWinForm) and not TCustomWinForm(LSheet.Content).CloseQuery then
      begin
        Exit(False);
      end;

      LIds := LIds + [LSheet.InstanceId];
    end;
  end;

  Result := True;
  if Assigned(FHomeClass) and (FindClassHInstance(FHomeClass) = AModule) then
  begin
    FHomeClass := nil;
  end;

  for var LId in LIds do
  begin
    var LSheet := SheetOfInstance(LId);
    if Assigned(LSheet) and Assigned(LSheet.FHost) then
    begin
      // 이미 물었다 — 다시 묻지 않고 닫는다.
      var LHost: IScreenHost := LSheet.FHost;
      FShell.ScreenClosed(LId);
      LHost.Close;
    end;
  end;
end;

function TShellWorkspace.HostRoots: TArray<TComponent>;
begin
  Result := nil;
  for var LId in HostIds do
  begin
    var LForm := HostFormOf(LId);
    if Assigned(LForm) then
    begin
      Result := Result + [LForm];
    end;
  end;
end;

procedure TShellWorkspace.SetActive(AHostId, AInstanceId: Integer);
begin
  var LChanged := (AInstanceId > 0) and (AInstanceId <> FActiveInstance);
  FActiveHostId := AHostId;
  if AInstanceId > 0 then
  begin
    FActiveInstance := AInstanceId;
  end;

  // 떠 있는 창의 제목은 활성 화면의 제목이다.
  var LWindow := WindowOfHost(AHostId);
  if Assigned(LWindow) then
  begin
    var LSheet := ViewOf(AHostId).ActiveSheet;
    if Assigned(LSheet) then
    begin
      LWindow.Caption := LSheet.Caption;
    end;
  end;

  if LChanged then
  begin
    var LInstance := AInstanceId;
    DoNotify(
      procedure(const ANotifier: IWorkspaceNotifier)
      begin
        ANotifier.ScreenActivated(LInstance);
      end);

    // 가려져 있는 동안 미뤄 둔 공유 컨텍스트 알림(coWhenVisible)을 지금 값으로 한 번 보낸다.
    var LActive := SheetOfInstance(AInstanceId);
    if Assigned(LActive) and Assigned(LActive.Content) then
    begin
      TShellContext.Current.Resume(LActive.Content);
    end;
  end;
end;

function TShellWorkspace.ScreenHasModal(AInstanceId: Integer): Boolean;
begin
  Result := False;
  var LSheet := SheetOfInstance(AInstanceId);
  if not Assigned(LSheet) or not Assigned(LSheet.View) then
  begin
    Exit;
  end;

  var LHostForm := LSheet.View.HostForm;
  for var I := 0 to Screen.WinFormCount - 1 do
  begin
    var LForm := Screen.WinForms[I];
    if not (fsModal in LForm.FormState) or not LForm.Visible or not LForm.HandleAllocated then
    begin
      Continue;
    end;

    // 모달의 주인 창 — 호스트 창이거나 화면 폼이면 그 화면에 매인 모달이다.
    var LOwner := GetWindow(LForm.Handle, GW_OWNER);
    if (LOwner = 0) or (Assigned(LHostForm) and LHostForm.HandleAllocated and (LOwner = LHostForm.Handle)) or
      (Assigned(LSheet.Content) and LSheet.Content.HandleAllocated and (LOwner = LSheet.Content.Handle)) or
      (Assigned(LForm.PopupParent) and (LForm.PopupParent = LHostForm)) then
    begin
      Exit(True);
    end;
  end;

  // VCL 폼이 아닌 모달(공용 대화상자·MessageBox)도 같은 모양이다 — 호스트 창이 꺼져 있고 그것이 주인인 창이 떠 있다.
  if not Assigned(LHostForm) or not LHostForm.HandleAllocated or IsWindowEnabled(LHostForm.Handle) then
  begin
    Exit;
  end;

  var LWnd := GetTopWindow(0);
  while LWnd <> 0 do
  begin
    if IsWindowVisible(LWnd) and (GetWindow(LWnd, GW_OWNER) = LHostForm.Handle) then
    begin
      Exit(True);
    end;

    LWnd := GetWindow(LWnd, GW_HWNDNEXT);
  end;
end;

{ ---- IAppShellView ---- }

function TShellWorkspace.CreateWindow: Integer;
begin
  if FViews.Count = 0 then
  begin
    // 첫 창은 메인 — 이 뷰 자신이다.
    // 목록에는 자리만 둔다 — ViewOf 가 메인 ID 에는 자신을 돌려준다.
    Attach(Self, 1);
    FViews.Add(1, nil);
    Exit(1);
  end;

  var LId := 1;
  for var LKey in FViews.Keys do
  begin
    LId := Max(LId, LKey);
  end;

  Inc(LId);
  if Assigned(FPendingExternal) then
  begin
    // 앱이 서브 폼에 놓은 호스트 — 창을 만들지 않고 그 뷰를 잇는다(RegisterHostView).
    var LExternal := FPendingExternal;
    LExternal.Attach(Self, LId);
    FViews.Add(LId, LExternal);
    LExternal.SyncFromTree;
    var LExternalHost: IWorkspaceHost := TWorkspaceHostRef.Create(Self, LId);
    DoNotify(
      procedure(const ANotifier: IWorkspaceNotifier)
      begin
        ANotifier.HostCreated(LExternalHost);
      end);
    Exit(LId);
  end;

  var LWindow := TWorkspaceWindow.CreateHost(LId, FMainForm);
  try
    LWindow.Width := MulDiv(NEW_HOST_W_96, LWindow.CurrentPPI, 96);
    LWindow.Height := MulDiv(NEW_HOST_H_96, LWindow.CurrentPPI, 96);
    LWindow.StatusVisible := FFloatingStatusBar;
    var LView := TWorkspaceHostView.Create(LWindow);
    LView.Parent := LWindow.ContentPanel;
    LView.Align := alClient;
    LView.Attach(Self, LId);
    LWindow.OnActivated := WindowActivated;
    LWindow.OnCloseRequest := WindowCloseRequest;
    LWindow.OnKeyMenu := WindowKeyMenu;
    LWindow.OnMoveToMain := WindowMoveToMain;
    LWindow.OnMoving := WindowMoving;
    LWindow.OnMoveEnd := WindowMoveEnd;
    FWindows.Add(LId, LWindow);
    FViews.Add(LId, LView);
    LView.SyncFromTree;
  except
    LWindow.Free;
    raise;
  end;

  if Assigned(FOnWindowCreated) then
  begin
    FOnWindowCreated(LWindow);
  end;

  var LHost: IWorkspaceHost := TWorkspaceHostRef.Create(Self, LId);
  DoNotify(
    procedure(const ANotifier: IWorkspaceNotifier)
    begin
      ANotifier.HostCreated(LHost);
    end);
  Result := LId;
end;

function TShellWorkspace.RegisterHostView(AView: TWorkspaceHostView): Integer;
begin
  Result := 0;
  if not Assigned(AView) or AView.FExternal then
  begin
    Exit;
  end;

  if not FBuilt then
  begin
    // 셸을 짓기 전에 만들어진 서브 폼 — 지을 때 잇는다.
    if not FPendingViews.Contains(AView) then
    begin
      FPendingViews.Add(AView);
      AView.FreeNotification(Self);
    end;

    Exit;
  end;

  AView.FExternal := True;
  FPendingExternal := AView;
  try
    Result := FShell.OpenWindow;
  finally
    FPendingExternal := nil;
  end;
end;

procedure TShellWorkspace.UnregisterHostView(AView: TWorkspaceHostView);
begin
  if not Assigned(AView) then
  begin
    Exit;
  end;

  FPendingViews.Remove(AView);
  if not AView.FExternal or not FBuilt or not Assigned(ViewOf(AView.HostId)) then
  begin
    AView.FExternal := False;
    Exit;
  end;

  { 화면은 닫지 않고 메인으로 돌려보낸다 — 서브 폼을 닫았다고 입력 중이던 것을 잃지 않는다.
    주의: CloseHost 를 거치지 않는다 — 알림의 거부(HostClosing)를 받으면 뷰가 풀린 뒤에도 화면이 그 안에 남는다. }
  var LId := AView.HostId;
  for var LSheet in AView.Sheets do
  begin
    MoveScreen(LSheet.InstanceId, HostId, TDropSpec.IntoGroup(0, -1));
  end;

  if Assigned(ViewOf(LId)) then
  begin
    FShell.CloseWindow(LId);
  end;

  CloseExternalHost(LId);

  AView.FExternal := False;
end;

procedure TShellWorkspace.CloseExternalHost(AHostId: Integer);
begin
  var LView := ViewOf(AHostId);
  if not Assigned(LView) or (LView = Self) or not LView.External then
  begin
    Exit;
  end;

  // 뷰는 앱의 서브 폼이 쥔다 — 목록에서만 뺀다.
  FViews.ExtractPair(AHostId);

  if FActiveHostId = AHostId then
  begin
    FActiveHostId := HostId;
  end;

  LView.FHostId := 0;
  var LId := AHostId;
  DoNotify(
    procedure(const ANotifier: IWorkspaceNotifier)
    begin
      ANotifier.HostClosed(LId);
    end);
end;

procedure TShellWorkspace.CloseWindow(AWindowId: Integer);
begin
  var LWindow := WindowOfHost(AWindowId);
  if not Assigned(LWindow) then
  begin
    CloseExternalHost(AWindowId);
    Exit;
  end;

  if FModalWindows.Contains(LWindow) then
  begin
    // 모달 — 목록에서만 빼고 고리를 끝낸다. 창은 RunModalHost 가 고리에서 나온 뒤 푼다.
    // 주의: 풀기 전 알림은 여기서 보낸다 — 팔레트가 그 창의 검색 상자를 놓지 않으면 풀린 상자를 쥔 채 남는다.
    if Assigned(FOnWindowDestroying) then
    begin
      FOnWindowDestroying(LWindow);
    end;

    FViews.ExtractPair(AWindowId);
    FWindows.Remove(AWindowId);
    if FActiveHostId = AWindowId then
    begin
      FActiveHostId := HostId;
    end;

    LWindow.OnActivated := nil;
    LWindow.OnCloseRequest := nil;
    LWindow.ModalResult := mrClose;
    var LClosedId := AWindowId;
    DoNotify(
      procedure(const ANotifier: IWorkspaceNotifier)
      begin
        ANotifier.HostClosed(LClosedId);
      end);
    Exit;
  end;

  if Assigned(FOnWindowDestroying) then
  begin
    FOnWindowDestroying(LWindow);
  end;

  // 뷰 목록은 소유하지 않는다 — 뷰는 창이 풀 때 함께 풀린다.
  FViews.ExtractPair(AWindowId);
  FWindows.Remove(AWindowId);
  FHiddenForMain.Remove(AWindowId);
  if FActiveHostId = AWindowId then
  begin
    FActiveHostId := HostId;
  end;

  // 주의: 그 자리에서 풀지 않는다 — 창 자기의 메시지 처리(닫기 단추·단축키) 안에서 불릴 수 있다.
  LWindow.OnActivated := nil;
  LWindow.OnCloseRequest := nil;
  LWindow.OnMoving := nil;
  LWindow.OnMoveEnd := nil;
  if LWindow.HandleAllocated then
  begin
    ShowWindow(LWindow.Handle, SW_HIDE);
  end;

  if not Assigned(GDoomed) then
  begin
    GDoomed := TList<TObject>.Create;
  end;

  GDoomed.Add(LWindow);
  var LObject: TObject := LWindow;
  PostDeferred(
    procedure
    begin
      FreeDoomed(LObject);
    end);

  var LId := AWindowId;
  DoNotify(
    procedure(const ANotifier: IWorkspaceNotifier)
    begin
      ANotifier.HostClosed(LId);
    end);
end;

procedure TShellWorkspace.ApplyDrop(AView: TWorkspaceHostView; const AKey: string; const ADrop: TDropSpec);
begin
  var LTree := AView.Tree;
  var LGroupId := ADrop.GroupId;
  if (LGroupId = 0) or not Assigned(LTree.FindGroup(LGroupId)) then
  begin
    LGroupId := LTree.ActiveGroupId;
  end;

  if LTree.GroupOf(AKey) = 0 then
  begin
    if ADrop.Kind = sdkSplitGroup then
    begin
      LTree.Insert(AKey, LGroupId, -1);
    end
    else
    begin
      LTree.Insert(AKey, LGroupId, ADrop.Index);
    end;
  end;

  if (ADrop.Kind = sdkSplitGroup) and (FMode = wsmSplit) then
  begin
    LTree.Split(LGroupId, ADrop.Side, AKey);
  end
  else
  if (ADrop.Kind = sdkIntoGroup) and (LTree.GroupOf(AKey) <> LGroupId) then
  begin
    LTree.Move(AKey, LGroupId, ADrop.Index);
  end;
end;

function TShellWorkspace.CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
begin
  var LView := ViewOf(AWindowId);
  if not Assigned(LView) then
  begin
    raise EShellError.CreateFmt(SRes(@SWorkspaceUnknownHost), [AWindowId]);
  end;

  var LKey := '';
  if FPending.Active and (FPending.HostId = AWindowId) and (FPending.Key <> '') and
    (LView.Tree.GroupOf(FPending.Key) <> 0) and not Assigned(LView.FindSheet(FPending.Key)) then
  begin
    // 나무에 자리를 먼저 잡아 둔 화면(합치기·복원) — 그 키를 쓴다.
    LKey := FPending.Key;
    LView.Tree.SetActive(LKey);
  end
  else
  begin
    LKey := if FOpeningHome then HOME_KEY else NewKey(AScreenId);
    if FPending.Active and (FPending.HostId = AWindowId) then
    begin
      ApplyDrop(LView, LKey, FPending.Drop);
    end
    else
    begin
      LView.Tree.Insert(LKey, 0, -1);
    end;
  end;

  var LSheet := TWorkspaceSheet.Create(LView);
  LSheet.FView := LView;
  LSheet.FKey := LKey;
  LSheet.FScreenId := AScreenId;
  if FPending.Active then
  begin
    LSheet.FMenuId := FPending.MenuId;
  end;

  { 바탕은 TPageControl.AddTab 이 주는 것과 같다 — 여기서는 시트를 직접 만들어 붙이므로 스스로 준다. }
  LSheet.Color := Theme('bg');
  LSheet.Caption := AScreenId;
  if FOpeningHome then
  begin
    { 홈의 생성자가 다른 화면을 열어도 그것은 홈이 아니다 }
    FOpeningHome := False;
    LSheet.FHome := True;
    LSheet.Pinned := True;
    LSheet.IconName := FHomeIcon;
    LSheet.Caption := '';
  end;
  LView.FSheets.Add(LKey, LSheet);
  Result := TWorkspaceScreenHost.Create(Self, AWindowId, LSheet);
  LView.SyncFromTree;
end;

procedure TShellWorkspace.StyleGroup(AGroup: TWorkspaceGroup);
begin
  AGroup.ShowTabListButton := FTabListButton;
  AGroup.TabMarginStart := FTabMarginStart;
  if FTabMove then
  begin
    AGroup.Options := AGroup.Options + [pcoAllowTabDrag];
  end
  else
  begin
    AGroup.Options := AGroup.Options - [pcoAllowTabDrag];
  end;
end;

procedure TShellWorkspace.StyleGroups;
begin
  { 메인은 목록에 자리만 있다(nil) — ViewOf 가 자신을 돌려준다 }
  for var LId in FViews.Keys do
  begin
    var LView := ViewOf(LId);
    if Assigned(LView) then
    begin
      for var LGroup in LView.FGroups.Values do
      begin
        StyleGroup(LGroup);
      end;
    end;
  end;
end;

function TShellWorkspace.IsHome(const ACode: string): Boolean;
begin
  Result := Assigned(FHomeClass) and SameText(ACode, WORKSPACE_HOME);
end;

function TShellWorkspace.HomeSheet: TWorkspaceSheet;
begin
  Result := FindSheet(HOME_KEY);
end;

procedure TShellWorkspace.RegisterHome(AClass: TWinControlClass; const ACaption, AIconName: string);
begin
  FHomeClass := AClass;
  FHomeCaption := ACaption;
  FHomeIcon := AIconName;
end;

procedure TShellWorkspace.EnsureHome;
begin
  if not FBuilt or not Assigned(FHomeClass) or Assigned(HomeSheet) then
  begin
    Exit;
  end;

  var LFront := ActiveSheet;
  var LGroupId := 0;
  if Tree.TabCount > 0 then
  begin
    LGroupId := Tree.GroupIds[0];
  end;

  FPending := Default(TPending);
  FPending.Active := True;
  FPending.HostId := HostId;
  FPending.Drop := TDropSpec.IntoGroup(LGroupId, 0);
  FOpeningHome := True;
  try
    FShell.OpenScreen(WORKSPACE_HOME, nil, HostId);
  finally
    FOpeningHome := False;
    FPending := Default(TPending);
  end;

  var LHome := HomeSheet;
  if FHomeCaption <> '' then
  begin
    LHome.Caption := FHomeCaption;
  end
  else
  if LHome.Caption = '' then
  begin
    FHomeShown := SRes(@SWorkspaceHome);
    LHome.Caption := FHomeShown;
  end;

  if Assigned(LFront) then
  begin
    Tree.SetActive(LFront.Key);
    SyncFromTree;
    SetActive(HostId, LFront.InstanceId);
  end;
end;

function TShellWorkspace.OpenHome: Integer;
begin
  EnsureHome;
  var LHome := HomeSheet;
  if not Assigned(LHome) then
  begin
    Exit(0);
  end;

  Result := LHome.InstanceId;
  ActivateScreen(Result);
end;

procedure TShellWorkspace.SetTabListButton(AValue: Boolean);
begin
  FTabListButton := AValue;
  StyleGroups;
end;

procedure TShellWorkspace.SetTabMove(AValue: Boolean);
begin
  FTabMove := AValue;
  StyleGroups;
end;

procedure TShellWorkspace.SetTabMarginStart(AValue: Integer);
begin
  FTabMarginStart := AValue;
  StyleGroups;
end;

procedure TShellWorkspace.ShowNotification(const AText: string; AKind: TNotifyKind);
begin
  if Assigned(FOnNotify) then
  begin
    FOnNotify(Self, AText, AKind);
  end
  else
  begin
    SetStatusText(HostId, AText);
  end;
end;

procedure TShellWorkspace.SetStatusText(AWindowId: Integer; const AText: string);
begin
  var LWindow := WindowOfHost(AWindowId);
  if Assigned(LWindow) then
  begin
    LWindow.SetStatusText(AText);
    Exit;
  end;

  if Assigned(FOnStatusText) then
  begin
    FOnStatusText(Self, AText);
  end;
end;

function TShellWorkspace.GetPlacement(AWindowId: Integer): TShellWindowPlacement;
begin
  var LForm := HostFormOf(AWindowId);
  if not Assigned(LForm) then
  begin
    raise EShellError.CreateFmt(SRes(@SWorkspaceUnknownHost), [AWindowId]);
  end;

  if LForm.WindowState = wsMaximized then
  begin
    var LRect := MonitorOf(LForm).WorkareaRect;
    Result := TShellWindowPlacement.Make(LRect.Left, LRect.Top, LRect.Width, LRect.Height, True);
  end
  else
  begin
    var LSize := WindowPixels(LForm);
    Result := TShellWindowPlacement.Make(LForm.Left, LForm.Top, LSize.cx, LSize.cy, False);
  end;
end;

procedure TShellWorkspace.SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
begin
  var LForm := HostFormOf(AWindowId);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  if LForm.WindowState <> wsNormal then
  begin
    LForm.WindowState := wsNormal;
  end;

  TFormAccess(LForm).Position := poDesigned;
  { 주의: 창을 먼저 짓는다 — 창이 생길 때 크기에 캡션 몫이 더해지고, 배율은 놓인 모니터의 창이라야 안다.
    자리와 배치는 물리 픽셀이고 폼의 폭·높이는 배율 없는 값이다. }
  LForm.HandleNeeded;
  LForm.SetBounds(APlacement.Left, APlacement.Top, LForm.Width, LForm.Height);
  var LScale := LForm.Scale;
  LForm.SetBounds(APlacement.Left, APlacement.Top, Round(APlacement.Width / LScale), Round(APlacement.Height / LScale));
  { 아직 뜨지 않은 창이면 뜰 때 최대화된다 }
  if APlacement.Maximized then
  begin
    LForm.WindowState := wsMaximized;
  end;
end;

{ ---- 호스트·화면 ---- }

procedure TShellWorkspace.ShowHost(AWindow: TWorkspaceWindow);
begin
  if FShowNewHosts then
  begin
    AWindow.Show;
    Exit;
  end;

  AWindow.ShowInactive;
end;

function TShellWorkspace.NewHost(AMonitor: Integer; const ARect: TRect): Integer;
begin
  Result := NewHostEx(AMonitor, ARect, True);
end;

function TShellWorkspace.NewHostEx(AMonitor: Integer; const ARect: TRect; AShow: Boolean): Integer;
begin
  if not FBuilt then
  begin
    raise EShellError.Create(SRes(@SWorkspaceNotBuilt));
  end;

  Result := FShell.OpenWindow;
  var LWindow := WindowOfHost(Result);
  var LAreas := CurrentWorkAreas;
  var LRect := ARect;
  if LRect.IsEmpty then
  begin
    var LIndex := AMonitor;
    if (LIndex < 0) or (LIndex >= Length(LAreas)) then
    begin
      LIndex := 0;
      var LCursor := Mouse.CursorPos;
      for var I := 0 to High(LAreas) do
      begin
        if LAreas[I].Contains(LCursor) then
        begin
          LIndex := I;
          Break;
        end;
      end;
    end;

    if Length(LAreas) > 0 then
    begin
      var LArea := LAreas[LIndex];
      var LSize := WindowPixels(LWindow);
      LRect := TRect.Create(LArea.Left + (LArea.Width - LSize.cx) div 2, LArea.Top + (LArea.Height - LSize.cy) div 2, 0, 0);
      LRect.Width := LSize.cx;
      LRect.Height := LSize.cy;
    end;
  end;

  if not LRect.IsEmpty then
  begin
    var LPlace := FitPlacement(TShellWindowPlacement.Make(LRect.Left, LRect.Top, LRect.Width, LRect.Height), LAreas);
    SetPlacement(Result, LPlace);
  end;

  if AShow then
  begin
    ShowHost(LWindow);
  end;
end;

function TShellWorkspace.OpenScreen(const ACode: string; const AParams: IValue; AHostId: Integer;
  const AMenuId: string): Integer;
begin
  if not FBuilt then
  begin
    raise EShellError.Create(SRes(@SWorkspaceNotBuilt));
  end;

  if IsHome(ACode) then
  begin
    Exit(OpenHome);
  end;

  var LHost := AHostId;
  if (LHost = 0) or not Assigned(ViewOf(LHost)) then
  begin
    LHost := FActiveHostId;
  end;

  if not Assigned(ViewOf(LHost)) then
  begin
    LHost := HostId;
  end;

  FPending := Default(TPending);
  FPending.Active := True;
  FPending.HostId := LHost;
  FPending.Drop := TDropSpec.IntoGroup(0, -1);
  FPending.MenuId := AMenuId;
  try
    Result := FShell.OpenScreen(ACode, AParams, LHost);
  finally
    FPending := Default(TPending);
  end;
end;

function TShellWorkspace.Open(const ASpec: TLaunchSpec): Integer;
begin
  Result := 0;
  var LCode := ASpec.Screen;
  if LCode = '' then
  begin
    LCode := ASpec.Target;
  end;

  if LCode = '' then
  begin
    Exit;
  end;

  // 홈은 하나뿐이고 제자리에 있다 — 어떤 방식으로 열라고 해도 그리로 간다.
  if IsHome(LCode) then
  begin
    Exit(OpenHome);
  end;

  // 이미 열린 같은 화면 — 모든 호스트(떠 있는 창·서브 폼의 호스트·일반 창)를 본다.
  if (ASpec.OpenMode = somSingleton) or ASpec.ActivateExisting then
  begin
    for var LId in AllScreens do
    begin
      var LSheet := SheetOfInstance(LId);
      if Assigned(LSheet) and SameText(LSheet.ScreenId, LCode) then
      begin
        ActivateScreen(LId);
        Exit(LId);
      end;
    end;
  end;

  var LHost := 0;
  var LMonitor := MonitorIndexOf(ASpec.Monitor);
  case ASpec.OpenMode of
    somWindow:
      begin
        if FTearOff then
        begin
          LHost := NewHost(LMonitor, TRect.Empty);
        end;
      end;

    somStandalone, somDialog:
      begin
        LHost := NewSingleHost(LMonitor, ASpec.OpenMode = somDialog);
      end;
  else
    begin
      LHost := HostByName(ASpec.Host);
      if LHost < 0 then
      begin
        TLog.Instance.Warn(SRes(@SWorkspaceUnknownHostName, [ASpec.Host]), 'WORKSPACE');
        ShowNotification(SRes(@SWorkspaceUnknownHostName, [ASpec.Host]), nkError);
        Exit(0);
      end;
    end;
  end;

  try
    Result := OpenScreen(LCode, ASpec.Params, LHost, ASpec.MenuId);
  except
    on E: EShellError do
    begin
      ShowNotification(E.Message, nkError);
      Result := 0;
    end;
  end;

  var LView := ViewOf(LHost);
  if (LHost = 0) or not Assigned(LView) or not LView.SingleScreen then
  begin
    if (Result = 0) and (LHost <> 0) then
    begin
      MaybeCloseEmpty(LView);
    end;

    Exit;
  end;

  // 화면 하나만 담는 창 — 못 열었으면 치우고, 열었으면 화면의 설계 크기에 맞춰 띄운다.
  var LWindow := WindowOfHost(LHost);
  if Result = 0 then
  begin
    FShell.CloseWindow(LHost);
    FreeModalWindow(LWindow);
    Exit;
  end;

  FitSingleHost(LHost, Result, LMonitor);
  if ASpec.OpenMode = somDialog then
  begin
    RunModalHost(LHost);
  end
  else
  begin
    ShowHost(LWindow);
  end;
end;

function TShellWorkspace.MonitorIndexOf(const AMonitor: string): Integer;
begin
  // cursor·last·빈 값은 커서가 있는 모니터(-1). main 은 메인 창이 있는 모니터. 숫자는 작업 영역 차례.
  Result := -1;
  if SameText(AMonitor, 'main') and Assigned(FMainForm) and FMainForm.HandleAllocated then
  begin
    var LRect: TRect;
    GetWindowRect(FMainForm.Handle, LRect);
    var LAreas := CurrentWorkAreas;
    for var I := 0 to High(LAreas) do
    begin
      if LAreas[I].Contains(LRect.CenterPoint) then
      begin
        Exit(I);
      end;
    end;

    Exit;
  end;

  Result := StrToIntDef(AMonitor, -1);
end;

function TShellWorkspace.HostByName(const AName: string): Integer;
begin
  // 빈 이름은 활성 호스트(0 — OpenScreen 이 고른다), main 은 메인. 그 밖에는 이름 붙은 호스트를 찾고, 없으면 -1.
  if AName = '' then
  begin
    Exit(0);
  end;

  if SameText(AName, WORKSPACE_MAIN_HOST) then
  begin
    Exit(HostId);
  end;

  Result := -1;
  for var LId in HostIds do
  begin
    var LView := ViewOf(LId);
    if Assigned(LView) and SameText(LView.HostName, AName) then
    begin
      Exit(LId);
    end;
  end;
end;

function TShellWorkspace.NewSingleHost(AMonitor: Integer; AModal: Boolean): Integer;
begin
  Result := NewHostEx(AMonitor, TRect.Empty, False);
  var LWindow := WindowOfHost(Result);
  LWindow.SingleScreen := True;
  LWindow.StatusVisible := False;
  ViewOf(Result).SingleScreen := True;
  if AModal then
  begin
    LWindow.ModalOwner := HostFormOf(ActiveHostId);
  end;
end;

procedure TShellWorkspace.FitSingleHost(AHostId, AInstanceId, AMonitor: Integer);
begin
  var LWindow := WindowOfHost(AHostId);
  var LView := ViewOf(AHostId);
  var LSheet := SheetOfInstance(AInstanceId);
  if not Assigned(LWindow) or not Assigned(LView) or not Assigned(LSheet) then
  begin
    Exit;
  end;

  LWindow.Caption := LSheet.Caption;
  if (LSheet.DesignSize.cx <= 0) or (LSheet.DesignSize.cy <= 0) then
  begin
    Exit;
  end;

  // 창 크기 = 화면의 설계 크기 + 창의 테두리·캡션바(지금 창과 본문 크기의 차이).
  FitHostSize(LWindow, LSheet.DesignSize.cx + (LWindow.Width - LView.Body.ClientWidth),
    LSheet.DesignSize.cy + (LWindow.Height - LView.Body.ClientHeight), AMonitor);
end;

{ 명령으로 새 창에 옮긴 화면 — 기본 크기로 모자라면 설계 크기가 다 보이게 넓힌다. 줄이지는 않는다. }
procedure TShellWorkspace.GrowNewHost(AHostId, AInstanceId, AMonitor: Integer);
begin
  var LWindow := WindowOfHost(AHostId);
  var LView := ViewOf(AHostId);
  var LSheet := SheetOfInstance(AInstanceId);
  if not Assigned(LWindow) or not Assigned(LView) or not Assigned(LSheet) then
  begin
    Exit;
  end;

  // 본문에는 탭 줄도 있다.
  var LGroup := LView.Group(LView.Tree.GroupOf(LSheet.Key));
  var LStrip := if Assigned(LGroup) then LGroup.TabBarTotalHeight else 0;
  var LWidth := Max(LWindow.Width, LSheet.DesignSize.cx + (LWindow.Width - LView.Body.ClientWidth));
  var LHeight := Max(LWindow.Height, LSheet.DesignSize.cy + LStrip + (LWindow.Height - LView.Body.ClientHeight));
  if (LWidth > LWindow.Width) or (LHeight > LWindow.Height) then
  begin
    FitHostSize(LWindow, LWidth, LHeight, AMonitor);
  end;
end;

{ 창을 그 크기로 모니터 가운데에 — 작업 영역보다 크면 줄인다 }
procedure TShellWorkspace.FitHostSize(AWindow: TWorkspaceWindow; AWidth, AHeight, AMonitor: Integer);
begin
  var LWindow := AWindow;
  var LWidth := AWidth;
  var LHeight := AHeight;
  var LAreas := CurrentWorkAreas;
  if Length(LAreas) = 0 then
  begin
    LWindow.SetBounds(LWindow.Left, LWindow.Top, LWidth, LHeight);
    Exit;
  end;

  var LIndex := AMonitor;
  if (LIndex < 0) or (LIndex > High(LAreas)) then
  begin
    LIndex := 0;
    var LOwner := HostFormOf(ActiveHostId);
    for var I := 0 to High(LAreas) do
    begin
      if Assigned(LOwner) and LAreas[I].Contains(LOwner.BoundsRect.CenterPoint) then
      begin
        LIndex := I;
        Break;
      end;
    end;
  end;

  // 여기부터 물리 픽셀이다(작업 영역과 같은 단위).
  LWidth := Round(LWidth * LWindow.Scale);
  LHeight := Round(LHeight * LWindow.Scale);
  var LArea := LAreas[LIndex];
  var LRect := TRect.Create(LArea.Left + (LArea.Width - LWidth) div 2, LArea.Top + (LArea.Height - LHeight) div 2, 0, 0);
  LRect.Width := LWidth;
  LRect.Height := LHeight;
  SetPlacement(LWindow.HostId, FitPlacement(TShellWindowPlacement.Make(LRect.Left, LRect.Top, LRect.Width, LRect.Height), LAreas));
end;

procedure TShellWorkspace.RunModalHost(AHostId: Integer);
begin
  var LWindow := WindowOfHost(AHostId);
  if not Assigned(LWindow) then
  begin
    Exit;
  end;

  { 주의: 창이 닫히면 CloseWindow 가 ModalResult 로 고리를 끝낸다. 창은 그 자리에서 풀지 않고 여기서 푼다 — 모달 고리가
    아직 그 창의 ShowModal 안에 있다. }
  FModalWindows.Add(LWindow);
  try
    if Assigned(FModalRunner) then
    begin
      FModalRunner(LWindow);
    end
    else
    begin
      LWindow.ShowModal;
    end;
  finally
    if Assigned(ViewOf(AHostId)) then
    begin
      // 고리가 다른 길로 끝났으면(ModalResult 를 화면이 직접 세운 경우) 화면을 닫는다.
      FShell.CloseWindow(AHostId);
    end;

    FreeModalWindow(LWindow);
  end;
end;

procedure TShellWorkspace.FreeModalWindow(AWindow: TWorkspaceWindow);
begin
  if Assigned(AWindow) and FModalWindows.Contains(AWindow) then
  begin
    FModalWindows.Remove(AWindow);
    AWindow.Free;
  end;
end;

procedure TShellWorkspace.MaybeCloseEmpty(AView: TWorkspaceHostView);
begin
  if not Assigned(AView) or (AView = Self) or (AView.Tree.TabCount > 0) or not Assigned(FShell) or
    (FTransferring > 0) then
  begin
    Exit;
  end;

  // 비어 버린 떠 있는 창은 닫는다.
  var LId := AView.HostId;
  if Assigned(WindowOfHost(LId)) and (TArray.IndexOf<Integer>(FShell.WindowIds, LId) >= 0) then
  begin
    FShell.CloseWindow(LId);
  end;
end;

procedure TShellWorkspace.MoveScreen(AInstanceId, AHostId: Integer; const ADrop: TDropSpec);
begin
  var LSheet := SheetOfInstance(AInstanceId);
  if not Assigned(LSheet) then
  begin
    raise EShellError.CreateFmt(SRes(@SWorkspaceUnknownScreen), [AInstanceId]);
  end;

  if LSheet.Home then
  begin
    raise EShellError.Create(SRes(@SWorkspaceHomeFixed));
  end;

  if ScreenHasModal(AInstanceId) then
  begin
    raise EShellError.Create(SRes(@SWorkspaceModalOpen));
  end;

  var LSource := LSheet.View;
  var LFrom := LSource.HostId;
  var LTarget := AHostId;
  var LDrop := ADrop;
  var LGrow := False;
  if LDrop.Kind = sdkNewHost then
  begin
    if not FTearOff then
    begin
      raise EShellError.Create(SRes(@SWorkspaceNoTearOff));
    end;

    LTarget := NewHost(LDrop.Monitor, LDrop.Bounds);
    LGrow := LDrop.Bounds.IsEmpty;
    LDrop := TDropSpec.IntoGroup(0, -1);
  end;

  var LTargetView := ViewOf(LTarget);
  if not Assigned(LTargetView) then
  begin
    raise EShellError.CreateFmt(SRes(@SWorkspaceUnknownHost), [AHostId]);
  end;

  if LTarget = LFrom then
  begin
    // 같은 호스트 안 — 나무만 바꾸고 시트를 그 그룹으로 옮긴다(그릇은 그대로).
    ApplyDrop(LSource, LSheet.Key, LDrop);
    LSource.SyncFromTree;
  end
  else
  begin
    FPending := Default(TPending);
    FPending.Active := True;
    FPending.HostId := LTarget;
    FPending.Drop := LDrop;
    FPending.MenuId := LSheet.MenuId;
    try
      FShell.MoveScreen(AInstanceId, LTarget);
    finally
      FPending := Default(TPending);
    end;

    if LGrow then
    begin
      GrowNewHost(LTarget, AInstanceId, ADrop.Monitor);
    end;

    // 옛 호스트가 비었으면 닫는다(그릇이 닫히며 이미 닫았을 수도 있다).
    MaybeCloseEmpty(ViewOf(LFrom));
  end;

  ActivateScreen(AInstanceId);
  var LId := AInstanceId;
  DoNotify(
    procedure(const ANotifier: IWorkspaceNotifier)
    begin
      ANotifier.ScreenMoved(LId, LFrom, LTarget);
    end);
end;

function TShellWorkspace.MergeHost(ASourceHostId, ATargetHostId, AGroupId: Integer; AZone: TLayoutDropZone): Boolean;
begin
  Result := False;
  var LSource := ViewOf(ASourceHostId);
  var LTarget := ViewOf(ATargetHostId);
  if not Assigned(LSource) or not Assigned(LTarget) or (LSource = LTarget) or (LSource = Self) then
  begin
    Exit;
  end;

  var LSheets := LSource.Sheets;
  for var LSheet in LSheets do
  begin
    if ScreenHasModal(LSheet.InstanceId) then
    begin
      raise EShellError.Create(SRes(@SWorkspaceModalOpen));
    end;
  end;

  var LGroupId := AGroupId;
  if not Assigned(LTarget.Tree.FindGroup(LGroupId)) then
  begin
    LGroupId := LTarget.Tree.ActiveGroupId;
  end;

  var LZone := AZone;
  if FMode <> wsmSplit then
  begin
    LZone := sdzCenter;
  end;

  // 나무를 먼저 붙이고(키 그대로), 화면을 하나씩 코어로 옮긴다 — 그릇은 붙여 둔 키 자리에 선다.
  var LCopy := TLayoutTree.Create;
  try
    if not LCopy.FromJson(LSource.Tree.ToJson) or not LTarget.Tree.Merge(LCopy, LGroupId, LZone) then
    begin
      Exit;
    end;
  finally
    LCopy.Free;
  end;

  for var LSheet in LSheets do
  begin
    FPending := Default(TPending);
    FPending.Active := True;
    FPending.HostId := ATargetHostId;
    FPending.Key := LSheet.Key;
    FPending.MenuId := LSheet.MenuId;
    var LInstance := LSheet.InstanceId;
    try
      FShell.MoveScreen(LInstance, ATargetHostId);
    finally
      FPending := Default(TPending);
    end;

    var LId := LInstance;
    DoNotify(
      procedure(const ANotifier: IWorkspaceNotifier)
      begin
        ANotifier.ScreenMoved(LId, ASourceHostId, ATargetHostId);
      end);
  end;

  LTarget.SyncFromTree;
  MaybeCloseEmpty(ViewOf(ASourceHostId));
  ActivateHost(ATargetHostId);
  Result := True;
end;

function TShellWorkspace.CloseHost(AHostId: Integer): Boolean;
begin
  // 일반 창·모달은 닫으면 화면도 닫는다 — 메인으로 돌려보내면 「창을 닫았는데 화면이 남는」 것이 된다.
  var LView := ViewOf(AHostId);
  Result := CloseHost(AHostId, FFloatingCloseReturnsScreens and not (Assigned(LView) and LView.SingleScreen));
end;

function TShellWorkspace.CloseHost(AHostId: Integer; AReturnScreens: Boolean): Boolean;
begin
  Result := False;
  var LView := ViewOf(AHostId);
  if not Assigned(LView) or (LView = Self) or not Assigned(FShell) then
  begin
    Exit;
  end;

  var LAllow := True;
  var LHost: IWorkspaceHost := TWorkspaceHostRef.Create(Self, AHostId);
  FNotifiers.Notify(
    procedure(const ANotifier: IWorkspaceNotifier)
    begin
      ANotifier.HostClosing(LHost, LAllow);
    end);
  if not LAllow then
  begin
    Exit;
  end;

  if AReturnScreens then
  begin
    for var LSheet in LView.Sheets do
    begin
      MoveScreen(LSheet.InstanceId, HostId, TDropSpec.IntoGroup(0, -1));
    end;

    // 다 돌려보냈으면 비어 버린 창은 MaybeCloseEmpty 가 이미 닫았다.
    Result := not Assigned(ViewOf(AHostId));
    if not Result and (LView.Tree.TabCount = 0) then
    begin
      Result := FShell.CloseWindow(AHostId);
    end;

    Exit;
  end;

  // 함께 닫기 — 코어가 화면마다 CanClose 를 묻고, 하나라도 거부하면 아무것도 닫지 않는다.
  Result := FShell.CloseWindow(AHostId);
end;

function TShellWorkspace.CloseScreen(AInstanceId: Integer): Boolean;
begin
  var LSheet := SheetOfInstance(AInstanceId);
  if Assigned(LSheet) and LSheet.Home then
  begin
    Exit(False);
  end;

  Result := Assigned(FShell) and FShell.CloseScreen(AInstanceId);
end;

procedure TShellWorkspace.ActivateHost(AHostId: Integer);
begin
  var LForm := HostFormOf(AHostId);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  if LForm.Visible and FShowNewHosts then
  begin
    if LForm.WindowState = wsMinimized then
    begin
      LForm.WindowState := wsNormal;
    end;

    LForm.BringToFront;
    if LForm.CanFocus then
    begin
      LForm.SetFocus;
    end;
  end;

  var LSheet := ViewOf(AHostId).ActiveSheet;
  var LInstance := 0;
  if Assigned(LSheet) then
  begin
    LInstance := LSheet.InstanceId;
  end;

  SetActive(AHostId, LInstance);
end;

procedure TShellWorkspace.ActivateScreen(AInstanceId: Integer);
begin
  var LSheet := SheetOfInstance(AInstanceId);
  if not Assigned(LSheet) or not Assigned(LSheet.FHost) then
  begin
    Exit;
  end;

  ActivateHost(LSheet.View.HostId);
  LSheet.FHost.Activate;
end;

{ ---- 떠 있는 창 사건 ---- }

procedure TShellWorkspace.WindowActivated(ASender: TObject);
begin
  var LWindow := TWorkspaceWindow(ASender);
  var LView := ViewOf(LWindow.HostId);
  if not Assigned(LView) then
  begin
    Exit;
  end;

  var LSheet := LView.ActiveSheet;
  var LInstance := 0;
  if Assigned(LSheet) then
  begin
    LInstance := LSheet.InstanceId;
  end;

  SetActive(LWindow.HostId, LInstance);
end;

procedure TShellWorkspace.WindowCloseRequest(ASender: TObject);
begin
  var LId := TWorkspaceWindow(ASender).HostId;
  var LSelf := Self;
  PostDeferred(
    procedure
    begin
      if (GHostWorkspace = LSelf) and Assigned(LSelf.ViewOf(LId)) then
      begin
        LSelf.CloseHost(LId);
      end;
    end);
end;

procedure TShellWorkspace.WindowKeyMenu(ASender: TObject);
begin
  if Assigned(FOnPalette) then
  begin
    FOnPalette(TWorkspaceWindow(ASender), True);
  end;
end;

procedure TShellWorkspace.WindowMoveToMain(ASender: TObject);
begin
  var LView := ViewOf(TWorkspaceWindow(ASender).HostId);
  if not Assigned(LView) then
  begin
    Exit;
  end;

  var LSheet := LView.ActiveSheet;
  if Assigned(LSheet) then
  begin
    MoveScreen(LSheet.InstanceId, HostId, TDropSpec.IntoGroup(0, -1));
  end;
end;

procedure TShellWorkspace.WindowMoving(ASender: TWorkspaceWindow; const ACursor: TPoint);
begin
  // 떠 있는 창을 다른 호스트 위로 끌면 가이드를 띄운다 — 다이아몬드 칸 위에서 놓을 때만 합친다.
  FMoveHost := ASender.HostId;
  var LHost := HostAtPoint(ACursor, ASender.Handle);
  var LView := ViewOf(LHost);
  if (LHost = 0) or not Assigned(LView) then
  begin
    FDragTargetValid := False;
    if Assigned(FDragGuides) then
    begin
      FDragGuides.EndSession;
    end;

    FDragGuideHost := 0;
    Exit;
  end;

  var LZone := sdzNone;
  if Assigned(FDragGuides) and FDragGuides.Active and (FDragGuideHost = LHost) then
  begin
    LZone := AreaToZone(FDragGuides.AreaAt(ACursor));
  end;

  FDragTarget := WorkspaceResolveDrop(LHost, LView.Geometry, LView.Tree.ActiveGroupId, ACursor, LZone,
    FMode = wsmSplit, 1, TSize.Create(0, 0), CurrentWorkAreas);
  FDragTargetValid := LZone <> sdzNone;

  if not Assigned(FDragGuides) then
  begin
    FDragGuides := TDockGuides.Create(nil);
  end;

  var LBody := FDragTarget.GuideBody;
  if LBody.IsEmpty then
  begin
    FDragGuides.EndSession;
    FDragGuideHost := 0;
    Exit;
  end;

  if FDragGuideHost <> LHost then
  begin
    FDragGuides.EndSession;
    var LForm := HostFormOf(LHost);
    FDragGuides.BeginSession(LForm.BoundsRect);
    FDragGuideHost := LHost;
  end;

  var LAllowed: TDockAreas := [daCenter];
  if FMode = wsmSplit then
  begin
    LAllowed := [daLeft, daRight, daTop, daBottom, daCenter];
  end;

  var LPreview := TRect.Empty;
  if FDragTargetValid then
  begin
    LPreview := FDragTarget.Preview;
  end;

  FDragGuides.Update(LBody, LPreview, ZoneToArea(LZone), LAllowed);
  FDragGuides.BringToFront;
end;

procedure TShellWorkspace.WindowMoveEnd(ASender: TWorkspaceWindow; const ACursor: TPoint; ACancelled: Boolean);
begin
  var LValid := FDragTargetValid and not ACancelled;
  var LTarget := FDragTarget;
  FDragTargetValid := False;
  if Assigned(FDragGuides) then
  begin
    FDragGuides.EndSession;
  end;

  FDragGuideHost := 0;
  FMoveHost := 0;
  if not LValid or (LTarget.HostId = 0) or (LTarget.HostId = ASender.HostId) then
  begin
    Exit;
  end;

  var LSource := ASender.HostId;
  var LSelf := Self;
  // 끌기 루프가 끝난 뒤 합친다 — 지금은 창의 WM_EXITSIZEMOVE 처리 안이다.
  PostDeferred(
    procedure
    begin
      if (GHostWorkspace = LSelf) and Assigned(LSelf.ViewOf(LSource)) then
      begin
        try
          LSelf.MergeHost(LSource, LTarget.HostId, LTarget.Spec.GroupId, LTarget.Zone);
        except
          on E: EShellError do
          begin
            LSelf.ShowNotification(E.Message, nkWarning);
          end;
        end;
      end;
    end);
end;

{ ---- 끌어 놓기 ---- }

function TShellWorkspace.HostAtPoint(const APoint: TPoint; AExclude: HWND): Integer;
begin
  Result := 0;
  // 창 차례(위에서 아래)로 걷는다 — WindowFromPoint 는 끌고 있는 창 자신을 돌려준다.
  var LWnd := GetTopWindow(0);
  while LWnd <> 0 do
  begin
    if (LWnd <> AExclude) and IsWindowVisible(LWnd) then
    begin
      var LRect: TRect;
      if GetWindowRect(LWnd, LRect) and LRect.Contains(APoint) then
      begin
        for var LId in HostIds do
        begin
          var LForm := HostFormOf(LId);
          if Assigned(LForm) and LForm.HandleAllocated and (LForm.Handle = LWnd) then
          begin
            var LTargetView := ViewOf(LId);
            // 화면 하나만 담는 창은 다른 화면을 받지 않는다. 서브 폼의 호스트는 폼의 다른 자리가 아니라 그 뷰 위여야 한다.
            if Assigned(LTargetView) and LTargetView.SingleScreen then
            begin
              Exit(0);
            end;

            if Assigned(LTargetView) and LTargetView.External and LTargetView.HandleAllocated then
            begin
              var LViewRect: TRect;
              GetWindowRect(LTargetView.Handle, LViewRect);
              if not LViewRect.Contains(APoint) then
              begin
                Continue;
              end;
            end;

            Exit(LId);
          end;
        end;

        // 투명한 덧그림(유령·가이드)은 건너뛰고, 다른 앱의 창이 덮고 있으면 거기서 멈춘다.
        if (GetWindowLong(LWnd, GWL_EXSTYLE) and WS_EX_TRANSPARENT) = 0 then
        begin
          Exit(0);
        end;
      end;
    end;

    LWnd := GetWindow(LWnd, GW_HWNDNEXT);
  end;
end;

function TShellWorkspace.Thumbnail(ASheet: TWorkspaceSheet): TBitmap;
begin
  Result := nil;
  if not Assigned(ASheet) or not ASheet.HandleAllocated or (ASheet.Width <= 0) or (ASheet.Height <= 0) then
  begin
    Exit;
  end;

  var LFull := TBitmap.Create;
  try
    LFull.PixelFormat := pf32bit;
    LFull.SetSize(ASheet.Width, ASheet.Height);
    // 주의: PrintWindow 는 자식 창(WebView·D2D 대상)까지 그린다 — 화면 갈무리(BitBlt)는 가려진 부분을 못 얻는다.
    if not PrintWindow(ASheet.Handle, LFull.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT) then
    begin
      Exit;
    end;

    var LScale := Min(1.0, THUMB_MAX_W / LFull.Width);
    Result := TBitmap.Create;
    Result.PixelFormat := pf32bit;
    Result.SetSize(Max(1, Round(LFull.Width * LScale)), Max(1, Round(LFull.Height * LScale)));
    SetStretchBltMode(Result.Canvas.Handle, HALFTONE);
    StretchBlt(Result.Canvas.Handle, 0, 0, Result.Width, Result.Height, LFull.Canvas.Handle, 0, 0,
      LFull.Width, LFull.Height, SRCCOPY);
  finally
    LFull.Free;
  end;
end;

function TShellWorkspace.BeginTabDrag(AGroup: TWorkspaceGroup; ASheet: TWorkspaceSheet;
  const AScreenPos: TPoint): Boolean;
begin
  Result := False;
  if not FBuilt or Assigned(FDragSheet) or not Assigned(ASheet) or ASheet.Home or (FMode = wsmSingle) or
    not (FTabMove or FTearOff) then
  begin
    Exit;
  end;

  // 모달이 떠 있는 화면은 끌기를 시작하지 않는다.
  if ScreenHasModal(ASheet.InstanceId) then
  begin
    Exit;
  end;

  FDragSheet := ASheet;
  FDragSize := TSize.Create(AGroup.Width, AGroup.Height);
  FDragTarget := Default(TWsDropTarget);
  FDragTarget.HostId := -1;
  FDragGuideHost := 0;

  if not Assigned(FDragGhost) then
  begin
    FDragGhost := TDockDragGhost.Create(nil);
  end;

  var LThumb := Thumbnail(ASheet);
  try
    FDragGhost.Thumbnail := LThumb;
  finally
    LThumb.Free;
  end;

  FDragGhost.Show(TSize.Create(Min(AGroup.Width, MulDiv(THUMB_MAX_W, CurrentPPI, 96)),
    Min(AGroup.Height, MulDiv(THUMB_MAX_W * 3 div 4, CurrentPPI, 96))), AScreenPos);
  DragUpdate(AScreenPos);
  Result := True;
end;

procedure TShellWorkspace.DragUpdate(const APoint: TPoint);
begin
  if not Assigned(FDragSheet) then
  begin
    Exit;
  end;

  var LHost := HostAtPoint(APoint, 0);
  var LView := ViewOf(LHost);
  if not Assigned(LView) then
  begin
    LHost := 0;
  end;

  var LZone := sdzNone;
  if Assigned(FDragGuides) and FDragGuides.Active and (FDragGuideHost = LHost) and (LHost <> 0) then
  begin
    LZone := AreaToZone(FDragGuides.AreaAt(APoint));
  end;

  var LGeometry: TArray<TWsGroupGeometry> := nil;
  var LActiveGroup := 0;
  if Assigned(LView) then
  begin
    LGeometry := LView.Geometry;
    LActiveGroup := LView.Tree.ActiveGroupId;
  end;

  FDragTarget := WorkspaceResolveDrop(LHost, LGeometry, LActiveGroup, APoint, LZone, FMode = wsmSplit,
    Max(2, MulDiv(MARKER_W_96, CurrentPPI, 96)), FDragSize, CurrentWorkAreas);
  // 떼어내기를 끈 워크스페이스는 바깥에 놓아도 아무 일도 하지 않는다.
  // 옮기기를 끈 워크스페이스는 창 밖(떼어내기)에만 놓을 수 있다.
  if ((FDragTarget.HostId = 0) and not FTearOff) or ((LHost <> 0) and not FTabMove) then
  begin
    FDragTarget.HostId := -1;
  end;

  if not Assigned(FDragGuides) then
  begin
    FDragGuides := TDockGuides.Create(nil);
  end;

  var LShow := (LHost <> 0) and FTabMove and (not FDragTarget.GuideBody.IsEmpty or not FDragTarget.Marker.IsEmpty);
  if not LShow then
  begin
    FDragGuides.EndSession;
    FDragGuideHost := 0;
  end
  else
  begin
    if FDragGuideHost <> LHost then
    begin
      FDragGuides.EndSession;
      FDragGuides.BeginSession(HostFormOf(LHost).BoundsRect);
      FDragGuideHost := LHost;
    end;

    if not FDragTarget.Marker.IsEmpty then
    begin
      FDragGuides.Update(TRect.Empty, FDragTarget.Marker, daNone, []);
    end
    else
    begin
      var LAllowed: TDockAreas := [daCenter];
      if FMode = wsmSplit then
      begin
        LAllowed := [daLeft, daRight, daTop, daBottom, daCenter];
      end;

      FDragGuides.Update(FDragTarget.GuideBody, FDragTarget.Preview, ZoneToArea(FDragTarget.Zone), LAllowed);
    end;

    FDragGuides.BringToFront;
  end;

  if Assigned(FDragGhost) then
  begin
    FDragGhost.MoveTo(APoint);
    FDragGhost.BringToFront;
  end;
end;

procedure TShellWorkspace.TabDragMove(const AScreenPos: TPoint);
begin
  DragUpdate(AScreenPos);
end;

procedure TShellWorkspace.EndDragVisuals;
begin
  if Assigned(FDragGhost) then
  begin
    FDragGhost.Hide;
    FDragGhost.Thumbnail := nil;
  end;

  if Assigned(FDragGuides) then
  begin
    FDragGuides.EndSession;
  end;

  FDragGuideHost := 0;
end;

procedure TShellWorkspace.TabDragDrop(const AScreenPos: TPoint);
begin
  if not Assigned(FDragSheet) then
  begin
    Exit;
  end;

  DragUpdate(AScreenPos);
  var LTarget := FDragTarget;
  var LInstance := FDragSheet.InstanceId;
  EndDragVisuals;
  FDragSheet := nil;
  FDragTarget := Default(TWsDropTarget);
  FDragTarget.HostId := -1;
  if LTarget.HostId < 0 then
  begin
    Exit;
  end;

  // 끌기를 낳은 그룹의 마우스 처리 안이다 — 그룹이 풀릴 수 있으니 메시지가 풀린 뒤 옮긴다.
  var LSelf := Self;
  PostDeferred(
    procedure
    begin
      if (GHostWorkspace <> LSelf) or (LSelf.HostOf(LInstance) = 0) then
      begin
        Exit;
      end;

      try
        LSelf.MoveScreen(LInstance, LTarget.HostId, LTarget.Spec);
      except
        on E: EShellError do
        begin
          LSelf.ShowNotification(E.Message, nkWarning);
        end;
      end;
    end);
end;

procedure TShellWorkspace.TabDragCancel;
begin
  EndDragVisuals;
  FDragSheet := nil;
  FDragTarget := Default(TWsDropTarget);
  FDragTarget.HostId := -1;
end;

function TShellWorkspace.DragTarget: TWsDropTarget;
begin
  Result := FDragTarget;
end;

{ ---- 명령 ---- }

procedure TShellWorkspace.AddCommands;
var
  LManager: TCommandManager;

  procedure Add(const AName, AShortcut, ACaption: string);
  begin
    var LSelf := Self;
    var LName := AName;
    var LCmd := LManager.Get(AName);
    if not Assigned(LCmd) then
    begin
      LCmd := LManager.Add(AName, AShortcut, '',
        procedure
        begin
          LSelf.ExecuteCommand(LName);
        end, AShortcut <> '');
    end;

    LCmd.Caption := ACaption;
    LCmd.Category := SRes(@SWorkspaceCategory);
  end;

begin
  if FCommandsAdded or not Assigned(FMainForm) or not Supports(FMainForm, ICommandScope) then
  begin
    Exit;
  end;

  LManager := (FMainForm as ICommandScope).CommandScope;
  if not Assigned(LManager) then
  begin
    Exit;
  end;

  FCommandsAdded := True;
  Add(WS_CMD_MOVE_TO_NEW_WINDOW, 'Ctrl+Shift+N', SRes(@SWorkspaceMoveToNewWindow));
  Add(WS_CMD_MOVE_TO_MAIN, 'Ctrl+Shift+M', SRes(@SWorkspaceMoveToMain));
  Add(WS_CMD_MOVE_TO_NEXT_WINDOW, '', SRes(@SWorkspaceMoveToNextWindow));
  Add(WS_CMD_FOCUS_NEXT_WINDOW, 'Ctrl+`', SRes(@SWorkspaceFocusNextWindow));
  Add(WS_CMD_FOCUS_MAIN, '', SRes(@SWorkspaceFocusMain));
  Add(WS_CMD_MERGE_ALL, '', SRes(@SWorkspaceMergeAll));
  Add(WS_CMD_CLOSE, 'Ctrl+F4', SRes(@SWorkspaceClose));
  Add(WS_CMD_CLOSE_OTHERS, '', SRes(@SWorkspaceCloseOthers));
  Add(WS_CMD_NEXT, 'Ctrl+Tab', SRes(@SWorkspaceNext));
  Add(WS_CMD_PREV, 'Ctrl+Shift+Tab', SRes(@SWorkspacePrev));
  Add(WS_CMD_SPLIT_RIGHT, '', SRes(@SWorkspaceSplitRight));
  Add(WS_CMD_SPLIT_DOWN, '', SRes(@SWorkspaceSplitDown));
  Add(WS_CMD_FOCUS_GROUP_LEFT, '', SRes(@SWorkspaceFocusLeft));
  Add(WS_CMD_FOCUS_GROUP_RIGHT, '', SRes(@SWorkspaceFocusRight));
  Add(WS_CMD_FOCUS_GROUP_UP, '', SRes(@SWorkspaceFocusUp));
  Add(WS_CMD_FOCUS_GROUP_DOWN, '', SRes(@SWorkspaceFocusDown));
end;

procedure TShellWorkspace.FocusGroupDirection(ADX, ADY: Integer);
begin
  var LView := ViewOf(FActiveHostId);
  if not Assigned(LView) then
  begin
    Exit;
  end;

  var LCurrent := LView.Group(LView.Tree.ActiveGroupId);
  if not Assigned(LCurrent) then
  begin
    Exit;
  end;

  // 그 쪽으로 가장 가까운 그룹 — 가운데끼리의 거리로 잰다.
  var LFrom := LCurrent.BoundsRect.CenterPoint;
  var LBest: TWorkspaceGroup := nil;
  var LBestDistance := MaxInt;
  for var LGroup in LView.FGroups.Values do
  begin
    if LGroup = LCurrent then
    begin
      Continue;
    end;

    var LTo := LGroup.BoundsRect.CenterPoint;
    var LDX := LTo.X - LFrom.X;
    var LDY := LTo.Y - LFrom.Y;
    if ((ADX <> 0) and (Sign(LDX) <> ADX)) or ((ADY <> 0) and (Sign(LDY) <> ADY)) then
    begin
      Continue;
    end;

    var LDistance := Abs(LDX) + Abs(LDY);
    if LDistance < LBestDistance then
    begin
      LBestDistance := LDistance;
      LBest := LGroup;
    end;
  end;

  if not Assigned(LBest) then
  begin
    Exit;
  end;

  var LSheet := LBest.ActiveSheet;
  if Assigned(LSheet) then
  begin
    ActivateScreen(LSheet.InstanceId);
    if Assigned(LSheet.Content) and LSheet.Content.TabStop and LSheet.Content.CanFocus then
    begin
      LSheet.Content.SetFocus;
    end;
  end;
end;

function TShellWorkspace.ExecuteCommand(const AName: string): Boolean;
begin
  Result := False;
  if not FBuilt then
  begin
    Exit;
  end;

  var LView := ViewOf(FActiveHostId);
  if not Assigned(LView) then
  begin
    LView := Self;
  end;

  var LSheet := LView.ActiveSheet;
  var LInstance := 0;
  if Assigned(LSheet) then
  begin
    LInstance := LSheet.InstanceId;
  end;

  var LHosts := HostIds;
  var LHostIndex := Max(0, TArray.IndexOf<Integer>(LHosts, LView.HostId));
  Result := True;
  try
    if SameText(AName, WS_CMD_MOVE_TO_NEW_WINDOW) then
    begin
      if LInstance > 0 then
      begin
        MoveScreen(LInstance, 0, TDropSpec.NewHost(-1));
      end;
    end
    else
    if SameText(AName, WS_CMD_MOVE_TO_MAIN) then
    begin
      if (LInstance > 0) and (LView <> Self) then
      begin
        MoveScreen(LInstance, HostId, TDropSpec.IntoGroup(0, -1));
      end;
    end
    else
    if SameText(AName, WS_CMD_MOVE_TO_NEXT_WINDOW) then
    begin
      if FTabMove and (LInstance > 0) and (Length(LHosts) > 1) then
      begin
        MoveScreen(LInstance, LHosts[(LHostIndex + 1) mod Length(LHosts)], TDropSpec.IntoGroup(0, -1));
      end;
    end
    else
    if SameText(AName, WS_CMD_FOCUS_NEXT_WINDOW) then
    begin
      ActivateHost(LHosts[(LHostIndex + 1) mod Length(LHosts)]);
    end
    else
    if SameText(AName, WS_CMD_FOCUS_MAIN) then
    begin
      ActivateHost(HostId);
    end
    else
    if SameText(AName, WS_CMD_MERGE_ALL) then
    begin
      for var LId in LHosts do
      begin
        if LId <> HostId then
        begin
          MergeHost(LId, HostId, Tree.ActiveGroupId, sdzCenter);
        end;
      end;
    end
    else
    if SameText(AName, WS_CMD_CLOSE) then
    begin
      if LInstance > 0 then
      begin
        CloseScreen(LInstance);
      end;
    end
    else
    if SameText(AName, WS_CMD_CLOSE_OTHERS) then
    begin
      for var LOther in LView.Sheets do
      begin
        if LOther.InstanceId <> LInstance then
        begin
          CloseScreen(LOther.InstanceId);
        end;
      end;
    end
    else
    if SameText(AName, WS_CMD_NEXT) or SameText(AName, WS_CMD_PREV) then
    begin
      var LOrder := ScreenOrder;
      if Length(LOrder) > 0 then
      begin
        var LIndex := 0;
        for var I := 0 to High(LOrder) do
        begin
          if LOrder[I].InstanceId = LInstance then
          begin
            LIndex := I;
            Break;
          end;
        end;

        if SameText(AName, WS_CMD_NEXT) then
        begin
          LIndex := (LIndex + 1) mod Length(LOrder);
        end
        else
        begin
          LIndex := (LIndex + Length(LOrder) - 1) mod Length(LOrder);
        end;

        ActivateScreen(LOrder[LIndex].InstanceId);
      end;
    end
    else
    if SameText(AName, WS_CMD_SPLIT_RIGHT) or SameText(AName, WS_CMD_SPLIT_DOWN) then
    begin
      if FTabMove and (LInstance > 0) and (FMode = wsmSplit) then
      begin
        var LSide := slsRight;
        if SameText(AName, WS_CMD_SPLIT_DOWN) then
        begin
          LSide := slsBottom;
        end;

        MoveScreen(LInstance, LView.HostId, TDropSpec.SplitGroup(LView.Tree.GroupOf(LSheet.Key), LSide));
      end;
    end
    else
    if SameText(AName, WS_CMD_FOCUS_GROUP_LEFT) then
    begin
      FocusGroupDirection(-1, 0);
    end
    else
    if SameText(AName, WS_CMD_FOCUS_GROUP_RIGHT) then
    begin
      FocusGroupDirection(1, 0);
    end
    else
    if SameText(AName, WS_CMD_FOCUS_GROUP_UP) then
    begin
      FocusGroupDirection(0, -1);
    end
    else
    if SameText(AName, WS_CMD_FOCUS_GROUP_DOWN) then
    begin
      FocusGroupDirection(0, 1);
    end
    else
    begin
      Result := False;
    end;
  except
    on E: EShellError do
    begin
      ShowNotification(E.Message, nkWarning);
    end;
  end;
end;

{ ---- 닫기 ---- }

function TShellWorkspace.CloseQueryAll: Boolean;
begin
  Result := True;
  if not FBuilt or FFinalized then
  begin
    Exit;
  end;

  // 묻기 전에 배치를 기억한다 — 화면을 닫고 나면 무엇이 열려 있었는지 잃는다.
  var LDoc := SaveLayout;
  if not FShell.Logout then
  begin
    Exit(False);
  end;

  FFinalDoc := LDoc;
  FFinalized := True;
end;

{ ---- 배치 ---- }

function TShellWorkspace.SaveLayout: string;
begin
  if FFinalized then
  begin
    Exit(FFinalDoc);
  end;

  var LDoc := TWorkspaceDocument.Create;
  try
    var LMonitors := Monitors;
    LDoc.Monitors.AddRange(LMonitors);
    for var LId in HostIds do
    begin
      var LView := ViewOf(LId);
      // 서브 폼의 호스트·일반 창·모달은 앱이 수명을 정한다 — 배치에 남기지 않는다.
      if LView.External or LView.SingleScreen then
      begin
        Continue;
      end;

      var LEntry := Default(TWsHostEntry);
      LEntry.Id := LId;
      LEntry.Main := LView = Self;
      LEntry.Tree := LView.Tree.ToJson;
      { 홈 탭은 앱이 등록한 것으로 늘 새로 만든다 }
      if LEntry.Main and Assigned(HomeSheet) then
      begin
        var LTree := TLayoutTree.Create;
        try
          LTree.FromJson(LEntry.Tree);
          LTree.Remove(HOME_KEY);
          LEntry.Tree := LTree.ToJson;
        finally
          LTree.Free;
        end;
      end;
      if not LEntry.Main then
      begin
        var LPlace := GetPlacement(LId);
        var LIndex := WorkspaceMonitorOf(LMonitors, LPlace.BoundsRect);
        if LIndex >= 0 then
        begin
          LEntry.Monitor := LMonitors[LIndex].Id;
          LEntry.Rect := WorkspaceToLogical(LPlace.BoundsRect, LMonitors[LIndex]);
        end
        else
        begin
          LEntry.Rect := TRect.Create(LPlace.Left, LPlace.Top, LPlace.Width, LPlace.Height);
        end;

        LEntry.Maximized := LPlace.Maximized;
      end;

      LDoc.Hosts.Add(LEntry);
      for var LSheet in LView.Sheets do
      begin
        if LSheet.Home then
        begin
          Continue;
        end;

        var LScreen := Default(TWsScreenEntry);
        LScreen.Key := LSheet.Key;
        LScreen.Code := LSheet.ScreenId;
        LScreen.MenuId := LSheet.MenuId;
        var LState: IScreenState;
        if Assigned(LSheet.Content) and Supports(LSheet.Content, IScreenState, LState) then
        begin
          LScreen.State := LState.SaveState;
        end;

        LDoc.Screens.Add(LScreen);
      end;
    end;

    Result := LDoc.ToJson;
  finally
    LDoc.Free;
  end;
end;

procedure TShellWorkspace.OpenRestored(AView: TWorkspaceHostView; const AEntry: TWsScreenEntry;
  AWarnings: TList<string>);
begin
  var LCode := AEntry.Code;
  var LAllowed := True;
  if Assigned(FOnReopen) then
  begin
    FOnReopen(Self, AEntry.MenuId, LCode, LAllowed);
  end;

  if LAllowed and Assigned(FAuthorizer) then
  begin
    LAllowed := FAuthorizer(LCode);
  end;

  if not LAllowed or (LCode = '') then
  begin
    AWarnings.Add(SRes(@SWorkspaceRestoreDenied, [AEntry.Code]));
    AView.Tree.Remove(AEntry.Key);
    Exit;
  end;

  FPending := Default(TPending);
  FPending.Active := True;
  FPending.HostId := AView.HostId;
  FPending.Key := AEntry.Key;
  FPending.MenuId := AEntry.MenuId;
  var LInstance := 0;
  try
    try
      LInstance := FShell.OpenScreen(LCode, nil, AView.HostId);
    except
      on E: Exception do
      begin
        AWarnings.Add(SRes(@SWorkspaceRestoreFailed, [AEntry.Code, E.Message]));
        AView.Tree.Remove(AEntry.Key);
        Exit;
      end;
    end;
  finally
    FPending := Default(TPending);
  end;

  var LState: IScreenState;
  var LSheet := SheetOfInstance(LInstance);
  if (AEntry.State <> '') and Assigned(LSheet) and Assigned(LSheet.Content) and
    Supports(LSheet.Content, IScreenState, LState) then
  begin
    try
      LState.RestoreState(AEntry.State);
    except
      on E: Exception do
      begin
        AWarnings.Add(SRes(@SWorkspaceRestoreFailed, [AEntry.Code, E.Message]));
      end;
    end;
  end;
end;

function TShellWorkspace.RestoreLayout(const AJson: string): TArray<string>;
var
  LEntry: TWsScreenEntry;
begin
  Result := nil;
  if not FBuilt then
  begin
    Exit;
  end;

  var LWarnings := TList<string>.Create;
  var LDoc := TWorkspaceDocument.Create;
  try
    if not LDoc.FromJson(AJson) then
    begin
      LWarnings.Add(SRes(@SWorkspaceRestoreBad));
      Exit(LWarnings.ToArray);
    end;

    var LMonitors := Monitors;
    for var LHost in LDoc.Hosts do
    begin
      var LTree := TLayoutTree.Create;
      try
        LTree.FromJson(LHost.Tree);
        if LTree.TabCount = 0 then
        begin
          Continue;
        end;

        var LView: TWorkspaceHostView;
        if LHost.Main then
        begin
          LView := Self;
        end
        else
        begin
          if not FTearOff then
          begin
            LView := Self;
          end
          else
          begin
            var LId := FShell.OpenWindow;
            LView := ViewOf(LId);
            SetPlacement(LId, WorkspacePlaceHost(LHost, LMonitors));
          end;
        end;

        // 열려 있던 화면은 그대로 둔다 — 비어 있으면 나무를 통째로 받고, 아니면 활성 그룹에 붙인다.
        var LKeys := LTree.AllTabs;
        // 그룹마다 앞에 있던 탭 — 화면을 하나씩 열면 연 것이 앞으로 오므로 다 연 뒤에 되돌린다. 활성 그룹의 것을 끝에 둔다.
        var LActiveKeys: TArray<string> := nil;
        for var LGroupId in LTree.GroupIds do
        begin
          if LGroupId <> LTree.ActiveGroupId then
          begin
            LActiveKeys := LActiveKeys + [LTree.ActiveTab(LGroupId)];
          end;
        end;

        LActiveKeys := LActiveKeys + [LTree.ActiveTab(LTree.ActiveGroupId)];
        var LTreeJson := LTree.ToJson;
        var LHome := LView.FindSheet(HOME_KEY);
        if (LView.Tree.TabCount = 0) or (Assigned(LHome) and (LView.Tree.TabCount = 1)) then
        begin
          LView.Tree.FromJson(LTreeJson);
          if Assigned(LHome) then
          begin
            LView.Tree.Insert(HOME_KEY, LView.Tree.GroupIds[0], 0);
          end;
        end
        else
        begin
          var LZone := sdzRight;
          if FMode <> wsmSplit then
          begin
            LZone := sdzCenter;
          end;

          LView.Tree.Merge(LTree, LView.Tree.ActiveGroupId, LZone);
        end;

        for var LKey in LKeys do
        begin
          { 앱이 홈을 등록하기 전에 저장한 배치 — 그때의 홈 화면은 홈 탭이 대신한다 }
          if LDoc.FindScreen(LKey, LEntry) and not IsHome(LEntry.Code) then
          begin
            OpenRestored(LView, LEntry, LWarnings);
          end
          else
          begin
            LView.Tree.Remove(LKey);
          end;
        end;

        // 시트가 서지 않은 키(열지 못한 화면)를 걷고 나무대로 맞춘다.
        for var LKey in LView.Tree.AllTabs do
        begin
          if not Assigned(LView.FindSheet(LKey)) then
          begin
            LView.Tree.Remove(LKey);
          end;
        end;

        var LFront: TWorkspaceSheet := nil;
        for var LKey in LActiveKeys do
        begin
          var LSheet := LView.FindSheet(LKey);
          if Assigned(LSheet) then
          begin
            LView.Tree.SetActive(LKey);
            LFront := LSheet;
          end;
        end;

        LView.SyncFromTree;
        if Assigned(LFront) then
        begin
          SetActive(LView.HostId, LFront.InstanceId);
        end;

        var LWindow := WindowOfHost(LView.HostId);
        if Assigned(LWindow) then
        begin
          if LView.Tree.TabCount = 0 then
          begin
            MaybeCloseEmpty(LView);
          end
          else
          begin
            ShowHost(LWindow);
            if LHost.Maximized then
            begin
              LWindow.WindowState := wsMaximized;
            end;
          end;
        end;
      finally
        LTree.Free;
      end;
    end;

    DoNotify(
      procedure(const ANotifier: IWorkspaceNotifier)
      begin
        ANotifier.LayoutRestored;
      end);
    Result := LWarnings.ToArray;
  finally
    LDoc.Free;
    LWarnings.Free;
  end;
end;
{$ENDREGION}

function ContextOwnerVisible(AOwner: TComponent): Boolean;
begin
  // 탭 뒤에 가려진 화면은 Showing 이 False 다 — 그 화면의 coWhenVisible 알림은 활성화 때로 미룬다.
  Result := not (AOwner is TWinControl) or TWinControl(AOwner).Showing;
end;

var
  WorkspaceResStrings: array[0..30] of TResStringItem;

initialization
  WorkspaceResStrings[0].Res := @SWorkspaceCategory; WorkspaceResStrings[0].Name := 'SWorkspaceCategory';
  WorkspaceResStrings[1].Res := @SWorkspaceMoveToNewWindow; WorkspaceResStrings[1].Name := 'SWorkspaceMoveToNewWindow';
  WorkspaceResStrings[2].Res := @SWorkspaceMoveToMain; WorkspaceResStrings[2].Name := 'SWorkspaceMoveToMain';
  WorkspaceResStrings[3].Res := @SWorkspaceMoveToNextWindow; WorkspaceResStrings[3].Name := 'SWorkspaceMoveToNextWindow';
  WorkspaceResStrings[4].Res := @SWorkspaceFocusNextWindow; WorkspaceResStrings[4].Name := 'SWorkspaceFocusNextWindow';
  WorkspaceResStrings[5].Res := @SWorkspaceFocusMain; WorkspaceResStrings[5].Name := 'SWorkspaceFocusMain';
  WorkspaceResStrings[6].Res := @SWorkspaceMergeAll; WorkspaceResStrings[6].Name := 'SWorkspaceMergeAll';
  WorkspaceResStrings[7].Res := @SWorkspaceClose; WorkspaceResStrings[7].Name := 'SWorkspaceClose';
  WorkspaceResStrings[8].Res := @SWorkspaceCloseOthers; WorkspaceResStrings[8].Name := 'SWorkspaceCloseOthers';
  WorkspaceResStrings[9].Res := @SWorkspaceNext; WorkspaceResStrings[9].Name := 'SWorkspaceNext';
  WorkspaceResStrings[10].Res := @SWorkspacePrev; WorkspaceResStrings[10].Name := 'SWorkspacePrev';
  WorkspaceResStrings[11].Res := @SWorkspaceSplitRight; WorkspaceResStrings[11].Name := 'SWorkspaceSplitRight';
  WorkspaceResStrings[12].Res := @SWorkspaceSplitDown; WorkspaceResStrings[12].Name := 'SWorkspaceSplitDown';
  WorkspaceResStrings[13].Res := @SWorkspaceFocusLeft; WorkspaceResStrings[13].Name := 'SWorkspaceFocusLeft';
  WorkspaceResStrings[14].Res := @SWorkspaceFocusRight; WorkspaceResStrings[14].Name := 'SWorkspaceFocusRight';
  WorkspaceResStrings[15].Res := @SWorkspaceFocusUp; WorkspaceResStrings[15].Name := 'SWorkspaceFocusUp';
  WorkspaceResStrings[16].Res := @SWorkspaceFocusDown; WorkspaceResStrings[16].Name := 'SWorkspaceFocusDown';
  WorkspaceResStrings[17].Res := @SWorkspaceModalOpen; WorkspaceResStrings[17].Name := 'SWorkspaceModalOpen';
  WorkspaceResStrings[18].Res := @SWorkspaceNoTearOff; WorkspaceResStrings[18].Name := 'SWorkspaceNoTearOff';
  WorkspaceResStrings[19].Res := @SWorkspaceUnknownHost; WorkspaceResStrings[19].Name := 'SWorkspaceUnknownHost';
  WorkspaceResStrings[20].Res := @SWorkspaceUnknownHostName; WorkspaceResStrings[20].Name := 'SWorkspaceUnknownHostName';
  WorkspaceResStrings[21].Res := @SWorkspaceUnknownScreen; WorkspaceResStrings[21].Name := 'SWorkspaceUnknownScreen';
  WorkspaceResStrings[22].Res := @SWorkspaceUnknownCode; WorkspaceResStrings[22].Name := 'SWorkspaceUnknownCode';
  WorkspaceResStrings[23].Res := @SWorkspaceNotNative; WorkspaceResStrings[23].Name := 'SWorkspaceNotNative';
  WorkspaceResStrings[24].Res := @SWorkspacePackage; WorkspaceResStrings[24].Name := 'SWorkspacePackage';
  WorkspaceResStrings[25].Res := @SWorkspaceNotBuilt; WorkspaceResStrings[25].Name := 'SWorkspaceNotBuilt';
  WorkspaceResStrings[26].Res := @SWorkspaceRestoreBad; WorkspaceResStrings[26].Name := 'SWorkspaceRestoreBad';
  WorkspaceResStrings[27].Res := @SWorkspaceRestoreDenied; WorkspaceResStrings[27].Name := 'SWorkspaceRestoreDenied';
  WorkspaceResStrings[28].Res := @SWorkspaceRestoreFailed; WorkspaceResStrings[28].Name := 'SWorkspaceRestoreFailed';
  WorkspaceResStrings[29].Res := @SWorkspaceHome; WorkspaceResStrings[29].Name := 'SWorkspaceHome';
  WorkspaceResStrings[30].Res := @SWorkspaceHomeFixed; WorkspaceResStrings[30].Name := 'SWorkspaceHomeFixed';
  RegisterLangStrings('AppShell.Workspace', WorkspaceResStrings);
  ContextOwnerVisibleHook :=
    function(AOwner: TComponent): Boolean
    begin
      Result := ContextOwnerVisible(AOwner);
    end;

finalization
  UnregisterLangStrings(WorkspaceResStrings);
  // 이 패키지가 내려가면 훅이 가리키는 코드도 사라진다.
  ContextOwnerVisibleHook := nil;

  FreeAndNil(GDoomed);

end.
