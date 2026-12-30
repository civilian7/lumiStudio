/// <summary>
///   Standard app shell form: connects menu bar, toolbar bands, workbench (sidebar), status bar and command list as the
///   real components of the <c>.dfm</c>, and implements and registers the shell services (<c>AppShell.Api*</c>).
/// </summary>
/// <remarks>
///   <para>The app's main form inherits <c>TShellForm</c>, places the parts in the <c>.dfm</c> and points to them with
///   the published links (<see cref="TShellForm.MenuBar"/>, <see cref="TShellForm.ToolBars"/>,
///   <see cref="TShellForm.Workbench"/>, <see cref="TShellForm.StatusBar"/>, <see cref="TShellForm.Commands"/>). Empty
///   links are built by code as in <c>TMainForm</c>.</para>
///   <para><c>BuildFrame</c> is called once after the constructor chain ends (<c>AfterConstruction</c>,
///   <see cref="TShellOptions.AutoBuild"/>). So do not call it directly in the constructor as in <c>TMainForm</c> apps:
///   even if called, it does not build twice.</para>
///   <para>Code assembly is done with <see cref="IShellBuilder2"/> in
///   <see cref="TShellForm.ConfigureShellEx"/>:</para>
///   <code>B.Sidebar(waLeft).Rail(True).Page('app.nav', SRes(@SNav), 'list-bullet', TNavFrame);
///B.Status.Standard([sspMessage, sspUser, sspServer, sspProgress, sspZoom]);
///B.Commands.Palette('Ctrl+Shift+P');</code>
///   <para>Warning: the layout (window position, workbench, bar bands, sidebar collapsing) is handled by
///   <c>TShellLayout</c> in one document: the ancestor's sidebar saving (<c>PersistSidebarLayout</c>) is turned off.
///   The workbench's <c>SettingsSection</c> is not used either.</para>
///   <para>The workspace (tabs, splits, tearing off, floating windows) is handled by
///   <see cref="TShellForm.Workspace"/>. It sets up the shell core and <c>IWorkspaceServices</c>, and when the app
///   closes asks <c>CanClose</c> of the screens of all hosts. If the layout is saved, floating windows and screens are
///   reopened after the first show of the next run.</para>
/// </remarks>
unit AppShell.Host;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Bar,
  Vcl.BarContainer,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.CommandList,
  Vcl.MainForm,
  Vcl.Panel,
  Vcl.StatusBar,
  Vcl.Workbench,
  AppShell.Api,
  AppShell.Api.Services,
  AppShell.Api.Vcl,
  AppShell.Host.Rail,
  AppShell.Host.Layout,
  AppShell.Host.Services,
  AppShell.Workspace,
  AppShell.Workspace.Window,
  AppShell.Api.AddOn,
  AppShell.Intf,
  AppShell.Api.Workspace;
{$ENDREGION}

const
  /// <summary>Command that opens the palette.</summary>
  SHELL_CMD_PALETTE = 'app.palette';
  /// <summary>Command that opens preferences (<c>OnCaptionSettings</c>).</summary>
  SHELL_CMD_SETTINGS = 'app.settings';
  /// <summary>Command that expands and collapses the left sidebar.</summary>
  SHELL_CMD_SIDEBAR_LEFT = 'view.sidebar.left';
  /// <summary>Command that expands and collapses the right sidebar.</summary>
  SHELL_CMD_SIDEBAR_RIGHT = 'view.sidebar.right';
  /// <summary>Command that expands and collapses the bottom pane.</summary>
  SHELL_CMD_SIDEBAR_BOTTOM = 'view.sidebar.bottom';
  /// <summary>Command that opens the user manual (F1).</summary>
  SHELL_CMD_HELP = 'help.contents';
  /// <summary>Command that moves focus to the next part (F6).</summary>
  SHELL_CMD_PART_NEXT = 'view.part.next';
  /// <summary>Command that moves focus to the previous part (Shift+F6).</summary>
  SHELL_CMD_PART_PREV = 'view.part.prev';
  /// <summary>Default palette shortcut.</summary>
  SHELL_PALETTE_SHORTCUT = 'Ctrl+Shift+P';
  /// <summary>Name of the main toolbar the shell makes when there is no link (band Key: the key of layout
/// saving).</summary>
  SHELL_MAIN_BAND = 'shellMainBar';

type
  /// <summary>Shell parts F6 cycles through: in this order.</summary>
  TShellPart = (
    sptMenuBar,
    sptToolBars,
    sptLeft,
    sptWorkspace,
    sptRight,
    sptBottom,
    sptStatusBar
  );

  /// <summary>Shell options. Set in the <c>.dfm</c>.</summary>
  TShellOptions = class(TPersistent)
  private
    FActivityRail: Boolean;
    FAutoBuild: Boolean;
    FCommandPalette: Boolean;
    FCommandPaletteShortcut: string;
    FKeyMenuActivatesMenuBar: Boolean;
    FLayoutSection: string;
    FMenuBarPlacement: TMenuBarPlacement;
    FPersistLayout: Boolean;
    FTabListButton: Boolean;
    FTabMarginStart: Integer;
    FTabMove: Boolean;
    FTearOff: Boolean;
    FWorkspaceMode: TWorkspaceMode;
    function  IsCommandPaletteShortcutStored: Boolean;
    function  IsLayoutSectionStored: Boolean;
  public
    /// <summary>Creates with default values.</summary>
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Whether to set up icon strips outside the left and right sidebars (default True). Not set up in areas
/// without panes.</summary>
    property ActivityRail: Boolean read FActivityRail write FActivityRail default True;
    /// <summary>
    ///   Whether to call <c>BuildFrame</c> by itself when the constructor chain ends (default True). If False, the app
    ///   calls it (when moving over a <c>TMainForm</c> app: leave the <c>BuildFrame</c> call in the app's constructor
    ///   as is).
    /// </summary>
    property AutoBuild: Boolean read FAutoBuild write FAutoBuild default True;
    /// <summary>Whether to have a command palette (default True). If False, no caption bar search box, palette command or
/// shortcut at all.</summary>
    property CommandPalette: Boolean read FCommandPalette write FCommandPalette default True;
    /// <summary>Command palette shortcut (default <c>Ctrl+Shift+P</c>). If empty, only the command without a
/// shortcut.</summary>
    property CommandPaletteShortcut: string read FCommandPaletteShortcut write FCommandPaletteShortcut
      stored IsCommandPaletteShortcutStored;
    /// <summary>Whether F10 and Alt open the menu bar instead of the system menu (default True).</summary>
    property KeyMenuActivatesMenuBar: Boolean read FKeyMenuActivatesMenuBar write FKeyMenuActivatesMenuBar default True;
    /// <summary>Settings section for writing the layout document (default <c>shell</c>).</summary>
    property LayoutSection: string read FLayoutSection write FLayoutSection stored IsLayoutSectionStored;
    /// <summary>Menu bar position: inside the caption bar (default <c>mbpCaption</c>) or one line below the caption bar
/// (<c>mbpBelowCaption</c>).</summary>
    property MenuBarPlacement: TMenuBarPlacement read FMenuBarPlacement write FMenuBarPlacement default mbpCaption;
    /// <summary>
    ///   Whether to read and write the layout (window position, workbench, bar bands, sidebar collapsing) (default
    ///   True). If False, neither reads nor writes.
    /// </summary>
    /// <remarks>Warning: must be set before <c>BuildFrame</c> to apply to reading too.</remarks>
    property PersistLayout: Boolean read FPersistLayout write FPersistLayout default True;
    /// <summary>Puts a drop-down button at the far left of the workspace tab strip for picking an open tab to go to
/// (default True).</summary>
    property TabListButton: Boolean read FTabListButton write FTabListButton default True;
    /// <summary>Margin before the first tab of the workspace (96DPI logical pixels, default 8).</summary>
    property TabMarginStart: Integer read FTabMarginStart write FTabMarginStart default 8;
    /// <summary>Whether the user can move tabs (default True): reordering within the strip, dragging to another group or
/// window, splitting.</summary>
    /// <remarks>
    ///   Tearing off is <see cref="TearOff"/>, and to block only splitting use <c>WorkspaceMode := wsmTabs</c>. Even
    ///   when off, <c>MoveScreen</c> in code and returning a torn-off window to the main one still work.
    /// </remarks>
    property TabMove: Boolean read FTabMove write FTabMove default True;
    /// <summary>Whether a tab can be torn off into a floating window (default True).</summary>
    property TearOff: Boolean read FTearOff write FTearOff default True;
    /// <summary>Workspace mode (default <c>wsmSplit</c>).</summary>
    property WorkspaceMode: TWorkspaceMode read FWorkspaceMode write FWorkspaceMode default wsmSplit;
  end;

  /// <summary>Builder that builds one sidebar area.</summary>
  IShellSidebarBuilder = interface
    ['{8B7D7C2E-55A1-4F7B-9C27-4F0E2A6B1D31}']
    /// <summary>Whether to set up an icon strip outside this area.</summary>
    function  Rail(AEnabled: Boolean): IShellSidebarBuilder;
    /// <summary>Adds a pane. The view is created when the pane is first shown.</summary>
    /// <param name="AId">Pane ID (key of layout saving and the <c>view.panel.&lt;ID&gt;</c> command).</param>
    /// <param name="ACaption">Pane title.</param>
    /// <param name="AIcon">SVG icon name (shown on the strip).</param>
    /// <param name="AViewClass">View to put on the pane (frame, form, control).</param>
    function  Page(const AId, ACaption, AIcon: string; AViewClass: TWinControlClass): IShellSidebarBuilder; overload;
    /// <summary>Adds a pane: with a view factory.</summary>
    function  Page(const AId, ACaption, AIcon: string; const AFactory: IViewFactory): IShellSidebarBuilder; overload;
  end;

  /// <summary>Status bar builder.</summary>
  IShellStatusBuilder = interface
    ['{2F7E3D86-0E7B-4D7F-8B52-6C1A9E0B4A77}']
    /// <summary>Standard panels to set up. If not called, all five are set up.</summary>
    function  Standard(APanels: TShellStandardPanels): IShellStatusBuilder;
  end;

  /// <summary>Command builder.</summary>
  IShellCommandsBuilder = interface
    ['{C3B0B0E5-7C3E-4C9D-A3D8-1C2B7F9E5D10}']
    /// <summary>Command palette shortcut. No shortcut if an empty string.</summary>
    function  Palette(const AShortcut: string): IShellCommandsBuilder;
  end;

  /// <summary>Workspace builder.</summary>
  IShellWorkspaceBuilder = interface
    ['{5E0C8A43-1B8D-4E2A-9F6C-77D3A2E1B8C4}']
    /// <summary>
    ///   Registers the class to use as the home tab: the shell makes a home tab that does not close at the very front
    ///   of the workspace (<c>TShellWorkspace.RegisterHome</c>). Opening screen code <c>home</c> goes there.
    /// </summary>
    function  Home(AViewClass: TWinControlClass; const ACaption: string = ''; const AIconName: string = ''): IShellWorkspaceBuilder;
    /// <summary>View shown when there is no screen at all. With a registered home tab it is never seen.</summary>
    function  Welcome(AViewClass: TWinControlClass): IShellWorkspaceBuilder;
    /// <summary>Workspace mode (overrides <c>ShellOptions.WorkspaceMode</c>).</summary>
    function  Mode(AMode: TWorkspaceMode): IShellWorkspaceBuilder;
    /// <summary>Turns tab moving on and off (overrides <c>ShellOptions.TabMove</c>).</summary>
    function  TabMove(AEnabled: Boolean): IShellWorkspaceBuilder;
    /// <summary>Turns tearing off on and off (overrides <c>ShellOptions.TearOff</c>).</summary>
    function  TearOff(AEnabled: Boolean): IShellWorkspaceBuilder;
  end;

  /// <summary>
  ///   Builder received by <see cref="TShellForm.ConfigureShellEx"/>: adds sidebar strips, standard status bar, commands
  ///   and workspace to <c>IShellBuilder</c> (caption buttons and panes).
  /// </summary>
  IShellBuilder2 = interface(IShellBuilder)
    ['{1A4F9B62-3D0E-4C17-B8A5-9E6D2C7F0B83}']
    /// <summary>Sidebar area.</summary>
    function  Sidebar(AArea: TWorkbenchArea): IShellSidebarBuilder;
    /// <summary>Status bar.</summary>
    function  Status: IShellStatusBuilder;
    /// <summary>Commands.</summary>
    function  Commands: IShellCommandsBuilder;
    /// <summary>Workspace.</summary>
    function  Workspace: IShellWorkspaceBuilder;
  end;

  TShellForm = class;

  /// <summary>
  ///   Contract by which a component placed on the shell form joins the shell's lifetime: called after building ends
  ///   and before withdrawal.
  /// </summary>
  /// <remarks>
  ///   <para>Only components owned by the form (placed in the <c>.dfm</c>) are called. Components made by code after
  ///   building connect themselves.</para>
  ///   <para>Warning: <c>ShellClosing</c> is <b>before</b> the workspace closes screens, while shell services are still
  ///   alive: remove here what was put into the service table.</para>
  /// </remarks>
  IShellFormPart = interface
    ['{7C1E5B92-4A3D-4F08-9B6E-2D8C0F1A7E54}']
    /// <summary>The shell is built: after the services are registered.</summary>
    procedure ShellBuilt(AForm: TShellForm);
    /// <summary>Right before the shell is withdrawn.</summary>
    procedure ShellClosing(AForm: TShellForm);
    /// <summary>
    ///   Whether to wait instead of restoring the saved workspace at first show: a shell that must open after login for
    ///   permissions to be right returns True, and calls <see cref="TShellForm.RestoreWorkspaces"/> when the time comes.
    /// </summary>
    function  ShellDefersRestore: Boolean;
  end;

  /// <summary>Standard app shell form. The app's main form inherits it (the class description is at the top of the
/// unit).</summary>
  TShellForm = class(TMainForm)
  private type
    TPendingPage = record
      Def: TPageDef;
      Factory: IViewFactory;
    end;
  private
    FBarsCreated: Boolean;
    FBuilding: Boolean;
    FBuilt: Boolean;
    FCommandsLink: TCommandList;
    FContext: TShellHostContext;
    FCurrentPart: TShellPart;
    /// Control that had focus after the last F6 (only compared).
    FCycleFocus: Pointer;
    FLayout: TShellLayout;
    FMenuBarLink: TMenuBar;
    FPaletteShortcut: string;
    FPaletteEnabled: Boolean;
    FPendingPages: TList<TPendingPage>;
    FPrevBarsChanged: TNotifyEvent;
    FPrevWorkbenchChanged: TNotifyEvent;
    FRailEnabled: array[TWorkbenchArea] of Boolean;
    FRails: array[TWorkbenchArea] of TShellRail;
    FServices: TShellServiceHost;
    FShellOptions: TShellOptions;
    FStandardPanels: TShellStandardPanels;
    FStatusBarLink: TStatusBar;
    FToolBarsLink: TBarContainer;
    FAddOnLinkIndex: Integer;
    FRestoreQueued: Boolean;
    FTabMove: Boolean;
    FTearOff: Boolean;
    FHomeCaption: string;
    FHomeClass: TWinControlClass;
    FHomeIcon: string;
    FWelcomeClass: TWinControlClass;
    FWorkbenchLink: TWorkbench;
    FWorkspaceLink: TShellWorkspace;
    FWorkspaceMode: TWorkspaceMode;
    procedure AddAreaCommand(AArea: TWorkbenchArea);
    procedure AddStandardCommands;
    procedure BarsLayoutChanged(ASender: TObject);
    procedure BuildRails;
    procedure BuildShell;
    function  FirstPanelOf(AArea: TWorkbenchArea): TWorkbenchPanel;
    function  GetMenuBar: TMenuBar;
    function  GetRail(AArea: TWorkbenchArea): TShellRail;
    function  GetServices: IShellServices;
    function  GetStatusBar: TStatusBar;
    function  GetWorkbench: TWorkbench;
    function  GetWorkspaceHost: TPanel;
    function  IsMenuBarStored: Boolean;
    function  IsStatusBarStored: Boolean;
    function  IsToolBarsStored: Boolean;
    function  IsWorkbenchStored: Boolean;
    function  IsWorkspaceStored: Boolean;
    function  PartOfControl(AControl: TControl; out APart: TShellPart): Boolean;
    procedure PanelsChanged;
    procedure RailCollapsedChanged(ASender: TObject);
    procedure RefreshRails;
    /// <summary>If a link is empty, finds the part placed on the form and connects it: the form designer does not know the
/// shell form's links.</summary>
    procedure LinkPlacedParts;
    procedure SetCommandsLink(AValue: TCommandList);
    procedure SetMenuBarLink(AValue: TMenuBar);
    procedure SetShellOptions(AValue: TShellOptions);
    procedure SetStatusBarLink(AValue: TStatusBar);
    procedure SetToolBarsLink(AValue: TBarContainer);
    procedure SetWorkbenchLink(AValue: TWorkbench);
    procedure SetWorkspaceLink(AValue: TShellWorkspace);
    procedure BuildWorkspace;
    procedure LinkAddOns;
    function  Parts: TArray<IShellFormPart>;
    procedure WorkspaceNotify(ASender: TObject; const AText: string; AKind: TNotifyKind);
    procedure WorkspacePalette(AWindow: TWorkspaceWindow; AMenuMode: Boolean);
    procedure WorkspaceStatusText(ASender: TObject; const AText: string);
    procedure WorkspaceWindowCreated(AWindow: TWorkspaceWindow);
    procedure WorkspaceWindowDestroying(AWindow: TWorkspaceWindow);
    procedure ShutdownShell;
    procedure WorkbenchLayoutChanged(ASender: TObject);
  protected
    /// <summary>If there is a link, moves that menu bar into the caption bar to use it; otherwise makes it as the ancestor
/// does.</summary>
    function  CreateMenuBar: TMenuBar; override;
    /// <summary>
    ///   If there is a link, attaches that band container below the caption bar and returns the toolbar of the first
    ///   band as the main toolbar. Otherwise makes a container and one band (<c>main</c>).
    /// </summary>
    function  CreateToolBars: TToolBar; override;
    /// <summary>If there is a link, uses that workbench filling the body; otherwise makes it as the ancestor does.</summary>
    function  CreateWorkbench: TWorkbench; override;
    /// <summary>If there is a link, uses that status bar; otherwise makes it as the ancestor does.</summary>
    function  CreateStatusBar: TStatusBar; override;
    /// <summary>The shell always sets up a workbench.</summary>
    function  UsesWorkbench: Boolean; override;
    /// <summary>Wraps the ancestor's builder as <see cref="IShellBuilder2"/> and calls
/// <see cref="ConfigureShellEx"/>.</summary>
    procedure ConfigureShell(const AShell: IShellBuilder); override;
    /// <summary>
    ///   Place to assemble the shell by code: the default implementation is empty. Called at the very start of
    ///   <c>BuildFrame</c> (before the parts are made).
    /// </summary>
    /// <param name="AShell">Builder. Valid only inside this call.</param>
    procedure ConfigureShellEx(const AShell: IShellBuilder2); virtual;
    /// <summary>Writes the layout when closing (<see cref="TShellOptions.PersistLayout"/>).</summary>
    procedure DoClose(var Action: TCloseAction); override;
    /// <summary>Reopens the saved workspace (floating windows and screens) when first shown: after the window is
/// up.</summary>
    procedure DoShow; override;
    /// <summary>Also tells the workspace of handled messages (activation, minimizing).</summary>
    procedure WndProc(var AMessage: TMessage); override;
    /// <summary>Creates the options: both the <c>Create</c> and <c>CreateNew</c> paths go through it.</summary>
    procedure InitializeNewForm; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>Sets the margins of the band container the same as the content panel.</summary>
    procedure UpdateFrameMargins; override;
  public
    /// <summary>Withdraws the shell services (undo contributions → unregister) and frees.</summary>
    destructor Destroy; override;
    /// <summary>Calls <c>BuildFrame</c> if <see cref="TShellOptions.AutoBuild"/>. Does not build at design time.</summary>
    procedure AfterConstruction; override;
    /// <summary>Asks whether the app may close: after the form's question, asks the screens of all hosts (including
/// floating windows).</summary>
    function  CloseQuery: Boolean; override;
    /// <summary>
    ///   Builds the shell: after the ancestor's menu, toolbar, status bar and workbench, connects strips, workspace
    ///   place, standard status panels, standard commands, services and layout, and registers the shell services at the
    ///   end. From the second call on, does nothing.
    /// </summary>
    procedure BuildFrame; override;

    /// <summary>
    ///   F6/Shift+F6: moves focus to the next (previous) part. Invisible parts are skipped.
    /// </summary>
    /// <param name="AForward">If True, next; if False, previous.</param>
    procedure CyclePart(AForward: Boolean);
    /// <summary>Gives focus to that part. False if it cannot be given (the turn still moves to that part).</summary>
    function  FocusPart(APart: TShellPart): Boolean;
    /// <summary>
    ///   The next (previous) part of that part: only those usable now are counted. <paramref name="AFrom"/> if there is
    ///   no usable part.
    /// </summary>
    function  NextPart(AFrom: TShellPart; AForward: Boolean): TShellPart;
    /// <summary>Whether that part is visible now and has contents.</summary>
    function  PartAvailable(APart: TShellPart): Boolean;
    /// <summary>Expands or collapses an area (same as the <c>view.sidebar.*</c> commands).</summary>
    procedure ToggleArea(AArea: TWorkbenchArea);
    /// <summary>Whether the area is expanded and visible (not collapsed and not in hide-all).</summary>
    function  AreaExpanded(AArea: TWorkbenchArea): Boolean;

    /// <summary>
    ///   Restores the saved workspace (floating windows and screens). Called by itself after the first show, and if a
    ///   part deferred it (<see cref="IShellFormPart.ShellDefersRestore"/>), that part calls it. Screens that could not
    ///   be opened are announced at once.
    /// </summary>
    procedure RestoreWorkspaces;
    /// <summary>Whether the shell is built.</summary>
    property Built: Boolean read FBuilt;
    /// <summary>
    ///   Context shared by the service implementations (parts, contribution list). The add-on manager removes one
    ///   add-on's contributions with <c>Contributions.RevokeOwner</c>. nil before <c>BuildFrame</c>.
    /// </summary>
    property Context: TShellHostContext read FContext;
    /// <summary>Part F6 went to last.</summary>
    property CurrentPart: TShellPart read FCurrentPart;
    /// <summary>Layout document. nil before <c>BuildFrame</c>.</summary>
    property Layout: TShellLayout read FLayout;
    /// <summary>Icon strip of an area. nil if none.</summary>
    property Rails[AArea: TWorkbenchArea]: TShellRail read GetRail;
    /// <summary>Shell service root. nil before <c>BuildFrame</c> and after withdrawal.</summary>
    property Services: IShellServices read GetServices;
    /// <summary>Service set (implementation). nil before <c>BuildFrame</c> and after withdrawal.</summary>
    property ServiceHost: TShellServiceHost read FServices;
    /// <summary>Workspace place: fills the workbench document area (the same control as
/// <see cref="Workspace"/>).</summary>
    property WorkspaceHost: TPanel read GetWorkspaceHost;
  published
    /// <summary>Command list. The commands go into this form's command scope.</summary>
    /// <remarks>Warning: hides the form's command manager (<c>TCustomForm.Commands</c>): get the manager with
    /// <c>CommandScope</c>.</remarks>
    property Commands: TCommandList read FCommandsLink write SetCommandsLink;
    /// <summary>Menu bar. Moved and attached to the caption bar. If empty, made by code.</summary>
    property MenuBar: TMenuBar read GetMenuBar write SetMenuBarLink stored IsMenuBarStored;
    /// <summary>Shell options.</summary>
    property ShellOptions: TShellOptions read FShellOptions write SetShellOptions;
    /// <summary>Status bar. If empty, made by code.</summary>
    property StatusBar: TStatusBar read GetStatusBar write SetStatusBarLink stored IsStatusBarStored;
    /// <summary>Toolbar band container. If empty, made by code (one band <c>main</c>).</summary>
    property ToolBars: TBarContainer read FToolBarsLink write SetToolBarsLink stored IsToolBarsStored;
    /// <summary>Workbench (left, right and bottom panes). If empty, made by code.</summary>
    property Workbench: TWorkbench read GetWorkbench write SetWorkbenchLink stored IsWorkbenchStored;
    /// <summary>Workspace (tabs, splits, floating windows). If empty, made by code. Fills the workbench document
/// area.</summary>
    property Workspace: TShellWorkspace read FWorkspaceLink write SetWorkspaceLink stored IsWorkspaceStored;
  end;

resourcestring
  SShellHostPalette = '명령 팔레트';
  SShellHostPalettePlaceholder = '명령 팔레트 (%s)';
  SShellHostSettings = '환경설정';
  SShellHostSidebarLeft = '왼쪽 사이드바';
  SShellHostSidebarRight = '오른쪽 사이드바';
  SShellHostSidebarBottom = '아래 패널';
  SShellHostLayoutReset = '배치 초기화';
  SShellHostHelp = '사용 설명서';
  SShellHostPartNext = '다음 영역으로';
  SShellHostPartPrev = '이전 영역으로';
  SShellHostCategoryView = '보기';
  SShellHostRestoreWarnings = '워크스페이스를 되살리지 못한 화면이 있습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Manual;
{$ENDREGION}

const
  // 96dpi 논리값
  RAIL_SIZE_96 = SHELL_RAIL_SIZE;

var
  GExitProcAdded: Boolean;

/// <summary>
///   <c>Application</c> 이 가진 셸 폼을 유닛 종료 처리 전에 푼다.
/// </summary>
/// <remarks>
///   <para><c>Application.Run</c> 을 거치면 VCL 이 같은 자리(<c>AddExitProc(DoneApplication)</c>)에서 폼을 먼저 푼다 —
///   그때는 이 프로시저가 할 일이 없다. <c>Run</c> 없이 끝나는 길(<c>--dump-ui</c> 처럼 폼만 만들고 나가는 앱)에서는
///   폼이 <c>Vcl.Forms</c> 의 finalization 에서야 풀리는데, 그때는 셸이 쓰는 유닛(<c>Lang</c>·서비스 표·알림 목록)이
///   이미 끝나 있어 소멸자가 해제된 전역을 만진다(실측: <c>TLang.Instance</c> 가 nil 이라 AV, 64비트에서는
///   0xC000041D 로 죽는다).</para>
///   <para>주의: 유닛 finalization 은 늦다 — 이 유닛을 쓰는 <c>Shell.AddOns</c> 가 이 유닛보다 먼저 끝나므로, 여기서
///   풀어야 확장 관리자까지 살아 있다.</para>
/// </remarks>
procedure ShellFormsExitProc;
begin
  if not Assigned(Application) then
  begin
    Exit;
  end;

  for var I := Application.ComponentCount - 1 downto 0 do
  begin
    // 주의: 폼 하나를 풀면 그것이 가진 다른 셸 폼까지 사라질 수 있다 — 매번 개수를 다시 본다.
    if (I < Application.ComponentCount) and (Application.Components[I] is TShellForm) then
    begin
      Application.Components[I].Free;
    end;
  end;
end;

type
  TShellSidebarBuilder = class(TInterfacedObject, IShellSidebarBuilder)
  private
    FArea: TWorkbenchArea;
    FForm: TShellForm;
  public
    constructor Create(AForm: TShellForm; AArea: TWorkbenchArea);
    function  Rail(AEnabled: Boolean): IShellSidebarBuilder;
    function  Page(const AId, ACaption, AIcon: string; AViewClass: TWinControlClass): IShellSidebarBuilder; overload;
    function  Page(const AId, ACaption, AIcon: string; const AFactory: IViewFactory): IShellSidebarBuilder; overload;
  end;

  TShellStatusBuilder = class(TInterfacedObject, IShellStatusBuilder)
  private
    FForm: TShellForm;
  public
    constructor Create(AForm: TShellForm);
    function  Standard(APanels: TShellStandardPanels): IShellStatusBuilder;
  end;

  TShellCommandsBuilder = class(TInterfacedObject, IShellCommandsBuilder)
  private
    FForm: TShellForm;
  public
    constructor Create(AForm: TShellForm);
    function  Palette(const AShortcut: string): IShellCommandsBuilder;
  end;

  TShellWorkspaceBuilder = class(TInterfacedObject, IShellWorkspaceBuilder)
  private
    FForm: TShellForm;
  public
    constructor Create(AForm: TShellForm);
    function  Home(AViewClass: TWinControlClass; const ACaption: string; const AIconName: string): IShellWorkspaceBuilder;
    function  Welcome(AViewClass: TWinControlClass): IShellWorkspaceBuilder;
    function  Mode(AMode: TWorkspaceMode): IShellWorkspaceBuilder;
    function  TabMove(AEnabled: Boolean): IShellWorkspaceBuilder;
    function  TearOff(AEnabled: Boolean): IShellWorkspaceBuilder;
  end;

  // 원시 포인터 — 빌더는 BuildFrame 안에서만 산다(조상의 빌더와 같은 규칙).
  TShellBuilder2 = class(TInterfacedObject, IShellBuilder, IShellBuilder2)
  private
    FForm: TShellForm;
    FInner: IShellBuilder;
  public
    constructor Create(AForm: TShellForm; const AInner: IShellBuilder);
    function  Caption: IShellCaption;
    function  Panels: IShellPanels;
    function  Sidebar(AArea: TWorkbenchArea): IShellSidebarBuilder;
    function  Status: IShellStatusBuilder;
    function  Commands: IShellCommandsBuilder;
    function  Workspace: IShellWorkspaceBuilder;
  end;

{$REGION 'TShellOptions'}
constructor TShellOptions.Create;
begin
  inherited Create;
  FActivityRail := True;
  FAutoBuild := True;
  FCommandPalette := True;
  FCommandPaletteShortcut := SHELL_PALETTE_SHORTCUT;
  FKeyMenuActivatesMenuBar := True;
  FLayoutSection := SHELL_LAYOUT_SECTION;
  FPersistLayout := True;
  FTabListButton := True;
  FTabMarginStart := 8;
  FTabMove := True;
  FTearOff := True;
  FWorkspaceMode := wsmSplit;
end;

procedure TShellOptions.Assign(ASource: TPersistent);
begin
  if ASource is TShellOptions then
  begin
    var LSource := TShellOptions(ASource);
    FActivityRail := LSource.FActivityRail;
    FAutoBuild := LSource.FAutoBuild;
    FCommandPalette := LSource.FCommandPalette;
    FCommandPaletteShortcut := LSource.FCommandPaletteShortcut;
    FKeyMenuActivatesMenuBar := LSource.FKeyMenuActivatesMenuBar;
    FLayoutSection := LSource.FLayoutSection;
    FMenuBarPlacement := LSource.FMenuBarPlacement;
    FPersistLayout := LSource.FPersistLayout;
    FTabListButton := LSource.FTabListButton;
    FTabMarginStart := LSource.FTabMarginStart;
    FTabMove := LSource.FTabMove;
    FTearOff := LSource.FTearOff;
    FWorkspaceMode := LSource.FWorkspaceMode;
    Exit;
  end;

  inherited;
end;

function TShellOptions.IsCommandPaletteShortcutStored: Boolean;
begin
  Result := FCommandPaletteShortcut <> SHELL_PALETTE_SHORTCUT;
end;

function TShellOptions.IsLayoutSectionStored: Boolean;
begin
  Result := FLayoutSection <> SHELL_LAYOUT_SECTION;
end;
{$ENDREGION}

{$REGION 'Builders'}
constructor TShellSidebarBuilder.Create(AForm: TShellForm; AArea: TWorkbenchArea);
begin
  inherited Create;
  FForm := AForm;
  FArea := AArea;
end;

function TShellSidebarBuilder.Rail(AEnabled: Boolean): IShellSidebarBuilder;
begin
  FForm.FRailEnabled[FArea] := AEnabled;
  Result := Self;
end;

function TShellSidebarBuilder.Page(const AId, ACaption, AIcon: string;
  AViewClass: TWinControlClass): IShellSidebarBuilder;
begin
  Result := Page(AId, ACaption, AIcon, TViewFactory.FromClass(AViewClass));
end;

function TShellSidebarBuilder.Page(const AId, ACaption, AIcon: string;
  const AFactory: IViewFactory): IShellSidebarBuilder;
var
  LPage: TShellForm.TPendingPage;
begin
  // 판은 셸 서비스가 선 뒤에 더한다 — 그래야 확장이 더한 판과 같은 길(줄·늦은 뷰·되돌림)을 탄다.
  LPage.Def := TPageDef.Make(AId, ACaption, AIcon, TPageArea(Ord(FArea)));
  LPage.Factory := AFactory;
  FForm.FPendingPages.Add(LPage);
  Result := Self;
end;

constructor TShellStatusBuilder.Create(AForm: TShellForm);
begin
  inherited Create;
  FForm := AForm;
end;

function TShellStatusBuilder.Standard(APanels: TShellStandardPanels): IShellStatusBuilder;
begin
  FForm.FStandardPanels := APanels;
  Result := Self;
end;

constructor TShellCommandsBuilder.Create(AForm: TShellForm);
begin
  inherited Create;
  FForm := AForm;
end;

function TShellCommandsBuilder.Palette(const AShortcut: string): IShellCommandsBuilder;
begin
  FForm.FPaletteShortcut := AShortcut;
  Result := Self;
end;

constructor TShellWorkspaceBuilder.Create(AForm: TShellForm);
begin
  inherited Create;
  FForm := AForm;
end;

function TShellWorkspaceBuilder.Home(AViewClass: TWinControlClass; const ACaption, AIconName: string): IShellWorkspaceBuilder;
begin
  FForm.FHomeClass := AViewClass;
  FForm.FHomeCaption := ACaption;
  FForm.FHomeIcon := AIconName;
  Result := Self;
end;

function TShellWorkspaceBuilder.Welcome(AViewClass: TWinControlClass): IShellWorkspaceBuilder;
begin
  FForm.FWelcomeClass := AViewClass;
  Result := Self;
end;

function TShellWorkspaceBuilder.Mode(AMode: TWorkspaceMode): IShellWorkspaceBuilder;
begin
  FForm.FWorkspaceMode := AMode;
  Result := Self;
end;

function TShellWorkspaceBuilder.TabMove(AEnabled: Boolean): IShellWorkspaceBuilder;
begin
  FForm.FTabMove := AEnabled;
  Result := Self;
end;

function TShellWorkspaceBuilder.TearOff(AEnabled: Boolean): IShellWorkspaceBuilder;
begin
  FForm.FTearOff := AEnabled;
  Result := Self;
end;

constructor TShellBuilder2.Create(AForm: TShellForm; const AInner: IShellBuilder);
begin
  inherited Create;
  FForm := AForm;
  FInner := AInner;
end;

function TShellBuilder2.Caption: IShellCaption;
begin
  Result := FInner.Caption;
end;

function TShellBuilder2.Panels: IShellPanels;
begin
  Result := FInner.Panels;
end;

function TShellBuilder2.Sidebar(AArea: TWorkbenchArea): IShellSidebarBuilder;
begin
  Result := TShellSidebarBuilder.Create(FForm, AArea);
end;

function TShellBuilder2.Status: IShellStatusBuilder;
begin
  Result := TShellStatusBuilder.Create(FForm);
end;

function TShellBuilder2.Commands: IShellCommandsBuilder;
begin
  Result := TShellCommandsBuilder.Create(FForm);
end;

function TShellBuilder2.Workspace: IShellWorkspaceBuilder;
begin
  Result := TShellWorkspaceBuilder.Create(FForm);
end;
{$ENDREGION}

{$REGION 'TShellForm'}
procedure TShellForm.InitializeNewForm;
begin
  inherited;
  FShellOptions := TShellOptions.Create;
  FPendingPages := TList<TPendingPage>.Create;
  FAddOnLinkIndex := -1;
end;

destructor TShellForm.Destroy;
begin
  ShutdownShell;
  inherited;
  FreeAndNil(FContext);
  FreeAndNil(FPendingPages);
  FreeAndNil(FShellOptions);
end;

procedure TShellForm.AfterConstruction;
begin
  inherited;

  // 주의: 디자이너가 여는 폼에서는 짓지 않는다 — 도크·서비스가 IDE 안에서 돌면 안 된다.
  if Assigned(FShellOptions) and FShellOptions.AutoBuild and not (csDesigning in ComponentState) then
  begin
    BuildFrame;
  end;
end;

procedure TShellForm.ShutdownShell;
begin
  // 주의: 차례가 계약이다 — 셸 부분이 자기 서비스를 거두고, 화면·떠 있는 창을 닫고(서비스가 살아 있을 때), 확장 기여를
  //   되돌린 뒤(부분이 살아 있을 때) 등록을 풀고, 그다음에 부분이 풀린다.
  if FBuilt then
  begin
    for var LPart in Parts do
    begin
      LPart.ShellClosing(Self);
    end;
  end;

  if FAddOnLinkIndex >= 0 then
  begin
    var LAddOns: IAddOnServices2;
    if Assigned(FServices) and FServices.Root.Supports(IAddOnServices2, LAddOns) then
    begin
      LAddOns.RemoveHostLink(FAddOnLinkIndex);
    end;

    FAddOnLinkIndex := -1;
  end;

  if Assigned(FWorkspaceLink) then
  begin
    FWorkspaceLink.Shutdown;
  end;

  if Assigned(FServices) then
  begin
    FServices.Shutdown;
    FreeAndNil(FServices);
  end;

  FreeAndNil(FLayout);

  if Assigned(FContext) then
  begin
    FContext.Alive := False;
    FContext.UnhookAll;
  end;

  if Assigned(Workbench) and (TMethod(Workbench.OnLayoutChanged).Data = Self) then
  begin
    Workbench.OnLayoutChanged := FPrevWorkbenchChanged;
  end;

  if Assigned(FToolBarsLink) and (TMethod(FToolBarsLink.OnLayoutChanged).Data = Self) then
  begin
    FToolBarsLink.OnLayoutChanged := FPrevBarsChanged;
  end;
end;

procedure TShellForm.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FMenuBarLink then
  begin
    FMenuBarLink := nil;
  end;

  if AComponent = FToolBarsLink then
  begin
    FToolBarsLink := nil;
  end;

  if AComponent = FWorkbenchLink then
  begin
    FWorkbenchLink := nil;
  end;

  if AComponent = FStatusBarLink then
  begin
    FStatusBarLink := nil;
  end;

  if AComponent = FCommandsLink then
  begin
    FCommandsLink := nil;
  end;

  if AComponent = FWorkspaceLink then
  begin
    FWorkspaceLink := nil;
  end;

  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if AComponent = FRails[LArea] then
    begin
      FRails[LArea] := nil;
    end;
  end;
end;

{$REGION 'links'}
function TShellForm.GetMenuBar: TMenuBar;
begin
  Result := FMenuBarLink;
  if not Assigned(Result) then
  begin
    Result := FMenuBar;
  end;
end;

function TShellForm.GetStatusBar: TStatusBar;
begin
  Result := FStatusBarLink;
  if not Assigned(Result) then
  begin
    Result := FStatusBar;
  end;
end;

function TShellForm.GetWorkbench: TWorkbench;
begin
  Result := FWorkbenchLink;
  if not Assigned(Result) then
  begin
    Result := inherited Workbench;
  end;
end;

function TShellForm.GetWorkspaceHost: TPanel;
begin
  Result := FWorkspaceLink;
end;

function TShellForm.IsWorkspaceStored: Boolean;
begin
  // 코드로 만든 워크스페이스는 .dfm 에 쓰지 않는다(다른 링크와 같은 까닭).
  Result := Assigned(FWorkspaceLink) and (FWorkspaceLink.Owner = Self) and (FWorkspaceLink.Name <> '');
end;

procedure TShellForm.SetWorkspaceLink(AValue: TShellWorkspace);
begin
  FWorkspaceLink := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

function TShellForm.GetRail(AArea: TWorkbenchArea): TShellRail;
begin
  Result := FRails[AArea];
end;

function TShellForm.GetServices: IShellServices;
begin
  Result := nil;
  if Assigned(FServices) then
  begin
    Result := FServices.Root;
  end;
end;

// 주의: 코드로 만든 부분은 .dfm 에 쓰지 않는다 — 링크로 적히면 다음에 읽을 때 같은 부분이 둘 생긴다.
function TShellForm.IsMenuBarStored: Boolean;
begin
  Result := Assigned(FMenuBarLink);
end;

function TShellForm.IsStatusBarStored: Boolean;
begin
  Result := Assigned(FStatusBarLink);
end;

function TShellForm.IsToolBarsStored: Boolean;
begin
  Result := Assigned(FToolBarsLink) and not FBarsCreated;
end;

function TShellForm.IsWorkbenchStored: Boolean;
begin
  Result := Assigned(FWorkbenchLink);
end;

procedure TShellForm.LinkPlacedParts;
begin
  for var I := 0 to ComponentCount - 1 do
  begin
    var LPart := Components[I];
    if (LPart is TMenuBar) and not Assigned(FMenuBarLink) and (TMenuBar(LPart).Parent = Self) then
    begin
      MenuBar := TMenuBar(LPart);
    end
    else
    if (LPart is TBarContainer) and not Assigned(FToolBarsLink) and (TBarContainer(LPart).Parent = Self) then
    begin
      ToolBars := TBarContainer(LPart);
    end
    else
    if (LPart is TWorkbench) and not Assigned(FWorkbenchLink) and (TWorkbench(LPart).Parent = Self) then
    begin
      Workbench := TWorkbench(LPart);
    end
    else
    if (LPart is TStatusBar) and not Assigned(FStatusBarLink) and (TStatusBar(LPart).Parent = Self) then
    begin
      StatusBar := TStatusBar(LPart);
    end
    else
    if (LPart is TCommandList) and not Assigned(FCommandsLink) then
    begin
      Commands := TCommandList(LPart);
    end;
  end;
end;

procedure TShellForm.SetCommandsLink(AValue: TCommandList);
begin
  FCommandsLink := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TShellForm.SetMenuBarLink(AValue: TMenuBar);
begin
  FMenuBarLink := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TShellForm.SetShellOptions(AValue: TShellOptions);
begin
  FShellOptions.Assign(AValue);
end;

procedure TShellForm.SetStatusBarLink(AValue: TStatusBar);
begin
  FStatusBarLink := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TShellForm.SetToolBarsLink(AValue: TBarContainer);
begin
  FToolBarsLink := AValue;
  FBarsCreated := False;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TShellForm.SetWorkbenchLink(AValue: TWorkbench);
begin
  FWorkbenchLink := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;
{$ENDREGION}

{$REGION 'factories'}
function TShellForm.CreateMenuBar: TMenuBar;
begin
  if not Assigned(FMenuBarLink) then
  begin
    Exit(inherited CreateMenuBar);
  end;

  Result := FMenuBarLink;
  Result.Align := alNone;
  if MenuBarPlacement = mbpBelowCaption then
  begin
    Result.Parent := Self;
  end
  else
  begin
    Result.Parent := CaptionBar;
  end;
end;

function TShellForm.CreateToolBars: TToolBar;
begin
  if not Assigned(FToolBarsLink) then
  begin
    FToolBarsLink := TBarContainer.Create(Self);
    FBarsCreated := True;
    FToolBarsLink.Parent := Self;
    var LMain := TToolBar.Create(Self);
    // 밴드 Key(배치 저장의 열쇠)는 툴바 이름이다.
    LMain.Name := SHELL_MAIN_BAND;
    FToolBarsLink.AddBand(LMain);
  end
  else
  begin
    FToolBarsLink.Parent := Self;
  end;

  // 주의: 캡션바 바로 아래에 둔다 — alTop 형제는 Top 차례로 서므로, .dfm 의 Top 이 0 이면 캡션바 위로 올라간다.
  FToolBarsLink.Align := alTop;
  FToolBarsLink.Top := CaptionBar.BoundsRect.Bottom + 1;
  FToolBarsLink.AlignWithMargins := True;

  Result := nil;
  for var I := 0 to FToolBarsLink.Bands.Count - 1 do
  begin
    if Assigned(FToolBarsLink.Bands[I].Bar) then
    begin
      Result := FToolBarsLink.Bands[I].Bar;
      Break;
    end;
  end;
end;

function TShellForm.CreateWorkbench: TWorkbench;
begin
  if not Assigned(FWorkbenchLink) then
  begin
    Exit(inherited CreateWorkbench);
  end;

  Result := FWorkbenchLink;
  Result.Parent := ContentPanel;
  Result.Align := alClient;
end;

function TShellForm.CreateStatusBar: TStatusBar;
begin
  if not Assigned(FStatusBarLink) then
  begin
    Exit(inherited CreateStatusBar);
  end;

  Result := FStatusBarLink;
  Result.Parent := Self;
  Result.Align := alBottom;
end;

function TShellForm.UsesWorkbench: Boolean;
begin
  Result := True;
end;

procedure TShellForm.UpdateFrameMargins;
begin
  inherited;

  if Assigned(FToolBarsLink) and Assigned(ContentPanel) then
  begin
    var LMargins := ContentPanel.Margins;
    FToolBarsLink.Margins.SetBounds(LMargins.Left, 0, LMargins.Right, 0);
  end;
end;

procedure TShellForm.ConfigureShell(const AShell: IShellBuilder);
begin
  inherited;
  ConfigureShellEx(TShellBuilder2.Create(Self, AShell));
end;

procedure TShellForm.ConfigureShellEx(const AShell: IShellBuilder2);
begin
  // 기본 빈 구현 — 하위 클래스가 재정의한다.
end;
{$ENDREGION}

{$REGION 'build'}
procedure TShellForm.BuildFrame;
begin
  if FBuilt or FBuilding or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  FBuilding := True;
  try
    LinkPlacedParts;

    // 배치는 TShellLayout 이 문서 하나로 맡는다 — 조상의 사이드바 저장은 끈다(유닛 머리 참조).
    PersistSidebarLayout := False;
    KeyMenuActivatesMenuBar := FShellOptions.KeyMenuActivatesMenuBar;
    MenuBarPlacement := FShellOptions.MenuBarPlacement;
    if not FShellOptions.PersistLayout then
    begin
      // 창 자리도 읽지 않고, 닫을 때 저절로 적지도 않는다.
      PositionKey := '';
    end;

    FStandardPanels := [Low(TShellStandardPanel)..High(TShellStandardPanel)];
    FWorkspaceMode := FShellOptions.WorkspaceMode;
    FTearOff := FShellOptions.TearOff;
    FTabMove := FShellOptions.TabMove;
    FPaletteShortcut := FShellOptions.CommandPaletteShortcut;
    FPaletteEnabled := FShellOptions.CommandPalette;
    FRailEnabled[waLeft] := FShellOptions.ActivityRail;
    FRailEnabled[waRight] := FShellOptions.ActivityRail;
    FRailEnabled[waBottom] := False;

    inherited BuildFrame;
    BuildShell;
    FBuilt := True;

    // 주의: 실행 중인 셸에서만 건다 — 종료 프로시저는 뺄 수 없어, 디자이너(IDE)에 올린 패키지가 걸면 패키지를 내린
    //   뒤 IDE 가 끝날 때 없는 코드를 부른다. 디자이너 폼은 위에서 이미 돌아갔다.
    if not GExitProcAdded then
    begin
      GExitProcAdded := True;
      AddExitProc(ShellFormsExitProc);
    end;
  finally
    FBuilding := False;
  end;
end;

procedure TShellForm.BuildShell;
begin
  var LBench := Workbench;

  FContext := TShellHostContext.Create(Self);
  FContext.Building := True;
  FContext.MenuBar := MenuBar;
  FContext.Bars := FToolBarsLink;
  FContext.Workbench := LBench;
  FContext.StatusBar := StatusBar;

  BuildWorkspace;

  for var I := 0 to LBench.PanelCount - 1 do
  begin
    FContext.HookPanel(LBench.Panels[I]);
  end;

  FServices := TShellServiceHost.Create(FContext, '');
  FServices.StatusImpl.EnsureStandard(FStandardPanels);
  FServices.Table.Add(IWorkspaceServices, FWorkspaceLink.Service);

  AddStandardCommands;

  // 빌더로 선언한 판 — 서비스로 더한다. 짓는 동안은 판마다 배치를 다시 놓지 않는다.
  for var LPage in FPendingPages do
  begin
    FServices.Sidebar.AddPage(LPage.Def, LPage.Factory);
  end;

  FPendingPages.Clear;
  BuildRails;

  FLayout := TShellLayout.Create(Self, LBench, FToolBarsLink);
  FLayout.Enabled := FShellOptions.PersistLayout;
  FLayout.Section := FShellOptions.LayoutSection;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    FLayout.Rails[LArea] := FRails[LArea];
  end;

  var LWorkspace := FWorkspaceLink;
  FLayout.OnSaveWorkspaces :=
    function: string
    begin
      Result := '';
      if Assigned(LWorkspace) and LWorkspace.Built then
      begin
        Result := LWorkspace.SaveLayout;
      end;
    end;
  FLayout.CaptureDefaults;
  LBench.ResetLayout;
  FLayout.Load;

  FPrevWorkbenchChanged := LBench.OnLayoutChanged;
  LBench.OnLayoutChanged := WorkbenchLayoutChanged;
  if Assigned(FToolBarsLink) then
  begin
    FPrevBarsChanged := FToolBarsLink.OnLayoutChanged;
    FToolBarsLink.OnLayoutChanged := BarsLayoutChanged;
  end;

  if not FPaletteEnabled then
  begin
    // 팔레트를 두지 않는다 — 검색 상자는 처음부터 숨어 있다.
  end
  else if FPaletteShortcut <> '' then
  begin
    FServices.PaletteImpl.Attach(SRes(@SShellHostPalettePlaceholder, [FPaletteShortcut]));
  end
  else
  begin
    FServices.PaletteImpl.Attach(SRes(@SShellHostPalette));
  end;

  FContext.OnPanelsChanged := PanelsChanged;
  FContext.Building := False;
  RefreshRails;

  FServices.Register;
  LinkAddOns;

  // 셸 부분(.dfm 에 놓인 컴포넌트)이 서비스를 더 꽂는다 — 확장 관리자를 세울 수도 있어 연결을 한 번 더 본다.
  for var LPart in Parts do
  begin
    LPart.ShellBuilt(Self);
  end;

  LinkAddOns;
end;

function TShellForm.Parts: TArray<IShellFormPart>;
var
  LPart: IShellFormPart;
begin
  Result := nil;
  for var I := 0 to ComponentCount - 1 do
  begin
    if Supports(Components[I], IShellFormPart, LPart) then
    begin
      Result := Result + [LPart];
    end;
  end;
end;

procedure TShellForm.BuildWorkspace;
begin
  if not Assigned(FWorkspaceLink) then
  begin
    FWorkspaceLink := TShellWorkspace.Create(Self);
    FWorkspaceLink.FreeNotification(Self);
  end;

  FWorkspaceLink.Parent := Workbench.DocumentArea;
  FWorkspaceLink.Align := alClient;
  FWorkspaceLink.Mode := FWorkspaceMode;
  FWorkspaceLink.TearOff := FTearOff;
  FWorkspaceLink.TabMove := FTabMove;
  FWorkspaceLink.TabListButton := FShellOptions.TabListButton;
  FWorkspaceLink.TabMarginStart := FShellOptions.TabMarginStart;
  FWorkspaceLink.OnNotify := WorkspaceNotify;
  FWorkspaceLink.OnStatusText := WorkspaceStatusText;
  FWorkspaceLink.OnPalette := WorkspacePalette;
  FWorkspaceLink.OnWindowCreated := WorkspaceWindowCreated;
  FWorkspaceLink.OnWindowDestroying := WorkspaceWindowDestroying;
  FContext.Workspace := FWorkspaceLink;
  FWorkspaceLink.Build(Self);
  if Assigned(FHomeClass) then
  begin
    FWorkspaceLink.RegisterHome(FHomeClass, FHomeCaption, FHomeIcon);
  end;

  if Assigned(FWelcomeClass) then
  begin
    FWorkspaceLink.SetWelcome(TViewFactory.FromClass(FWelcomeClass).CreateView(Self, nil));
  end;
end;

procedure TShellForm.WorkspaceNotify(ASender: TObject; const AText: string; AKind: TNotifyKind);
begin
  if Assigned(FServices) and Assigned(FServices.Notifications) then
  begin
    FServices.Notifications.Toast(AText, AKind);
  end;
end;

procedure TShellForm.WorkspaceStatusText(ASender: TObject; const AText: string);
begin
  if Assigned(FServices) and Assigned(FServices.StatusImpl) then
  begin
    FServices.StatusImpl.SetText(STATUS_MESSAGE, AText);
  end;
end;

procedure TShellForm.WorkspacePalette(AWindow: TWorkspaceWindow; AMenuMode: Boolean);
begin
  if FPaletteEnabled and Assigned(FServices) and Assigned(FServices.PaletteImpl) then
  begin
    FServices.PaletteImpl.ShowIn(AWindow.CaptionBar.SearchBox, '', AMenuMode);
  end;
end;

procedure TShellForm.WorkspaceWindowCreated(AWindow: TWorkspaceWindow);
begin
  if FPaletteEnabled and Assigned(FServices) and Assigned(FServices.PaletteImpl) then
  begin
    FServices.PaletteImpl.AttachBox(AWindow.CaptionBar.SearchBox, SRes(@SShellHostPalette));
    AWindow.PaletteBox := True;
  end;
end;

procedure TShellForm.WorkspaceWindowDestroying(AWindow: TWorkspaceWindow);
begin
  if Assigned(FServices) and Assigned(FServices.PaletteImpl) then
  begin
    FServices.PaletteImpl.DetachBox(AWindow.CaptionBar.SearchBox);
  end;
end;

procedure TShellForm.RestoreWorkspaces;
begin
  if Assigned(FWorkspaceLink) then
  begin
    FWorkspaceLink.EnsureHome;
  end;

  if not Assigned(FLayout) or not FShellOptions.PersistLayout or not Assigned(FWorkspaceLink) or
    (FLayout.Workspaces = '') then
  begin
    Exit;
  end;

  // 열지 못한 화면은 건너뛰고 경고는 모아 한 번만 알린다.
  var LWarnings := FWorkspaceLink.RestoreLayout(FLayout.Workspaces);
  if Length(LWarnings) > 0 then
  begin
    WorkspaceNotify(Self, SRes(@SShellHostRestoreWarnings, [string.Join('; ', LWarnings)]), nkWarning);
  end;
end;

procedure TShellForm.LinkAddOns;
var
  LAddOns: IAddOnServices2;
begin
  // 확장 관리자는 셸을 지은 뒤에 선다 — 짓기 끝과 첫 표시 때 찾아 한 번만 건다.
  if (FAddOnLinkIndex >= 0) or not Assigned(FServices) or not Assigned(FWorkspaceLink) or
    not FServices.Root.Supports(IAddOnServices2, LAddOns) then
  begin
    Exit;
  end;

  FAddOnLinkIndex := LAddOns.AddHostLink(FWorkspaceLink.AddOnLink);
end;

procedure TShellForm.DoShow;
begin
  inherited;

  LinkAddOns;

  var LDefer := False;
  for var LPart in Parts do
  begin
    LDefer := LDefer or LPart.ShellDefersRestore;
  end;

  if FBuilt and not FRestoreQueued and not LDefer then
  begin
    FRestoreQueued := True;
    // 주의: 미룬 사이 폼이 풀릴 수 있다 — 등록된 뿌리가 그대로일 때만 이 폼이 살아 있다.
    var LRoot := Services;
    var LSelf := Self;
    TThread.ForceQueue(nil,
      procedure
      begin
        if Assigned(LRoot) and (ShellServices = LRoot) then
        begin
          LSelf.RestoreWorkspaces;
        end;
      end);
  end;
end;

procedure TShellForm.WndProc(var AMessage: TMessage);
begin
  inherited;

  if Assigned(FWorkspaceLink) and ((AMessage.Msg = WM_ACTIVATE) or (AMessage.Msg = WM_SIZE)) then
  begin
    FWorkspaceLink.MainFormMessage(AMessage);
  end;
end;

function TShellForm.CloseQuery: Boolean;
begin
  Result := inherited CloseQuery;
  if Result and Assigned(FWorkspaceLink) then
  begin
    Result := FWorkspaceLink.CloseQueryAll;
  end;
end;

procedure TShellForm.BuildRails;
begin
  var LBench := Workbench;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if not FRailEnabled[LArea] then
    begin
      Continue;
    end;

    var LRail := TShellRail.Create(Self);
    LRail.Area := LArea;
    LRail.Parent := ContentPanel;
    LRail.Workbench := LBench;
    if LArea = waBottom then
    begin
      LRail.Height := Sc(RAIL_SIZE_96);
    end
    else
    begin
      LRail.Width := Sc(RAIL_SIZE_96);
    end;

    LRail.OnCollapsedChanged := RailCollapsedChanged;
    LRail.FreeNotification(Self);
    FRails[LArea] := LRail;
    FContext.Rails[LArea] := LRail;
  end;
end;

procedure TShellForm.RefreshRails;
begin
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LRail := FRails[LArea];
    if not Assigned(LRail) then
    begin
      Continue;
    end;

    // 판이 없는 영역의 줄은 자리만 차지한다 — 판이 생기면 다시 선다.
    LRail.Visible := Length(LRail.Items) > 0;
    LRail.SyncFromWorkbench;
  end;
end;

procedure TShellForm.PanelsChanged;
begin
  if Assigned(FLayout) then
  begin
    FLayout.Reapply;
    FLayout.ScheduleSave;
  end;

  for var I := 0 to Workbench.PanelCount - 1 do
  begin
    FContext.HookPanel(Workbench.Panels[I]);
  end;

  RefreshRails;
end;

procedure TShellForm.WorkbenchLayoutChanged(ASender: TObject);
begin
  if Assigned(FPrevWorkbenchChanged) then
  begin
    FPrevWorkbenchChanged(ASender);
  end;

  RefreshRails;
  if Assigned(FLayout) then
  begin
    FLayout.ScheduleSave;
  end;
end;

procedure TShellForm.BarsLayoutChanged(ASender: TObject);
begin
  if Assigned(FPrevBarsChanged) then
  begin
    FPrevBarsChanged(ASender);
  end;

  if Assigned(FLayout) then
  begin
    FLayout.ScheduleSave;
  end;
end;

procedure TShellForm.RailCollapsedChanged(ASender: TObject);
begin
  if Assigned(FLayout) then
  begin
    FLayout.ScheduleSave;
  end;
end;

procedure TShellForm.AddAreaCommand(AArea: TWorkbenchArea);
const
  AREA_COMMANDS: array[TWorkbenchArea] of string = (
    SHELL_CMD_SIDEBAR_LEFT,
    SHELL_CMD_SIDEBAR_RIGHT,
    SHELL_CMD_SIDEBAR_BOTTOM
  );
begin
  var LCaption := SRes(@SShellHostSidebarLeft);
  case AArea of
    waRight:
      begin
        LCaption := SRes(@SShellHostSidebarRight);
      end;
    waBottom:
      begin
        LCaption := SRes(@SShellHostSidebarBottom);
      end;
  end;

  // 주의: 클로저는 이 메서드의 지역(AArea)을 잡는다 — 고리 안에서 바로 만들면 세 명령이 모두 마지막 영역을 잡는다.
  var LSelf := Self;
  var LManager := CommandScope;
  var LCmd := LManager.Get(AREA_COMMANDS[AArea]);
  if not Assigned(LCmd) then
  begin
    LCmd := LManager.Add(AREA_COMMANDS[AArea], '', '', nil, False);
  end;

  LCmd.OnExecute :=
    procedure
    begin
      LSelf.ToggleArea(AArea);
    end;
  LCmd.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := LSelf.AreaExpanded(AArea);
    end;
  LCmd.Caption := LCaption;
  LCmd.Category := SRes(@SShellHostCategoryView);
end;

procedure TShellForm.AddStandardCommands;
var
  LManager: TCommandManager;

  function Ensure(const AName, AShortcut, ACaption: string; const AExecute: TProc): TCommand;
  begin
    // 워크벤치가 같은 이름(view.layout.reset)을 이미 올렸으면 그 명령의 동작을 셸의 것으로 바꾼다.
    Result := LManager.Get(AName);
    if not Assigned(Result) then
    begin
      Result := LManager.Add(AName, AShortcut, '', AExecute, AShortcut <> '');
    end
    else
    begin
      Result.OnExecute := AExecute;
    end;

    Result.Caption := ACaption;
    Result.Category := SRes(@SShellHostCategoryView);
  end;

begin
  LManager := CommandScope;
  var LSelf := Self;

  if FPaletteEnabled then
  begin
    Ensure(SHELL_CMD_PALETTE, FPaletteShortcut, SRes(@SShellHostPalette),
      procedure
      begin
        if Assigned(LSelf.FServices) then
        begin
          LSelf.FServices.PaletteImpl.Show('');
        end;
      end);
  end;

  var LSettings := Ensure(SHELL_CMD_SETTINGS, '', SRes(@SShellHostSettings),
    procedure
    begin
      if Assigned(LSelf.OnCaptionSettings) then
      begin
        LSelf.OnCaptionSettings(LSelf);
      end;
    end);
  LSettings.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(LSelf.OnCaptionSettings);
    end;

  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    AddAreaCommand(LArea);
  end;

  Ensure(WB_CMD_LAYOUT_RESET, '', SRes(@SShellHostLayoutReset),
    procedure
    begin
      if Assigned(LSelf.FLayout) then
      begin
        LSelf.FLayout.Reset;
        LSelf.RefreshRails;
      end;
    end);

  Ensure(SHELL_CMD_HELP, 'F1', SRes(@SShellHostHelp),
    procedure
    begin
      TManual.ShowForForm(LSelf);
    end);

  Ensure(SHELL_CMD_PART_NEXT, 'F6', SRes(@SShellHostPartNext),
    procedure
    begin
      LSelf.CyclePart(True);
    end);

  Ensure(SHELL_CMD_PART_PREV, 'Shift+F6', SRes(@SShellHostPartPrev),
    procedure
    begin
      LSelf.CyclePart(False);
    end);
end;
{$ENDREGION}

{$REGION 'areas and parts'}
function TShellForm.FirstPanelOf(AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  Result := nil;
  var LBench := Workbench;
  if not Assigned(LBench) or not Assigned(FContext) then
  begin
    Exit;
  end;

  for var I := 0 to LBench.PanelCount - 1 do
  begin
    var LPanel := LBench.Panels[I];
    if LPanel.DefaultArea = AArea then
    begin
      Exit(LPanel);
    end;
  end;
end;

function TShellForm.AreaExpanded(AArea: TWorkbenchArea): Boolean;
begin
  var LBench := Workbench;
  Result := Assigned(LBench) and LBench.AreaVisible[AArea] and not LBench.HiddenAll;
  if Result and Assigned(FRails[AArea]) then
  begin
    Result := not FRails[AArea].Collapsed;
  end;
end;

procedure TShellForm.ToggleArea(AArea: TWorkbenchArea);
begin
  var LBench := Workbench;
  if not Assigned(LBench) then
  begin
    Exit;
  end;

  if AreaExpanded(AArea) then
  begin
    if Assigned(FRails[AArea]) then
    begin
      FRails[AArea].Collapsed := True;
    end
    else
    begin
      LBench.AreaVisible[AArea] := False;
    end;
  end
  else
  begin
    if LBench.HiddenAll then
    begin
      LBench.HiddenAll := False;
    end;

    if Assigned(FRails[AArea]) then
    begin
      FRails[AArea].Collapsed := False;
    end;

    LBench.AreaVisible[AArea] := True;
    var LFirst := FirstPanelOf(AArea);
    if Assigned(LFirst) and not LBench.IsPanelShown(LFirst.PanelId) then
    begin
      LBench.ShowPanel(LFirst.PanelId);
    end;
  end;

  if Assigned(FLayout) then
  begin
    FLayout.ScheduleSave;
  end;
end;

function TShellForm.PartAvailable(APart: TShellPart): Boolean;

  function AreaPart(AArea: TWorkbenchArea): Boolean;
  begin
    Result := AreaExpanded(AArea) and Assigned(FirstPanelOf(AArea));
  end;

begin
  case APart of
    sptMenuBar:
      begin
        Result := Assigned(MenuBar) and MenuBar.Visible and (MenuBar.Items.Count > 0);
      end;
    sptToolBars:
      begin
        Result := False;
        if Assigned(FToolBarsLink) and FToolBarsLink.Visible then
        begin
          for var I := 0 to FToolBarsLink.Bands.Count - 1 do
          begin
            if FToolBarsLink.Bands[I].Visible and Assigned(FToolBarsLink.Bands[I].Bar) then
            begin
              Exit(True);
            end;
          end;
        end;
      end;
    sptLeft:
      begin
        Result := AreaPart(waLeft);
      end;
    sptWorkspace:
      begin
        Result := Assigned(FWorkspaceLink) and FWorkspaceLink.Visible;
      end;
    sptRight:
      begin
        Result := AreaPart(waRight);
      end;
    sptBottom:
      begin
        Result := AreaPart(waBottom);
      end;
  else
    Result := Assigned(StatusBar) and StatusBar.Visible;
  end;
end;

function TShellForm.NextPart(AFrom: TShellPart; AForward: Boolean): TShellPart;
const
  COUNT = Ord(High(TShellPart)) + 1;
begin
  var LIndex := Ord(AFrom);
  for var I := 1 to COUNT do
  begin
    if AForward then
    begin
      LIndex := (LIndex + 1) mod COUNT;
    end
    else
    begin
      LIndex := (LIndex + COUNT - 1) mod COUNT;
    end;

    if PartAvailable(TShellPart(LIndex)) then
    begin
      Exit(TShellPart(LIndex));
    end;
  end;

  Result := AFrom;
end;

function TShellForm.PartOfControl(AControl: TControl; out APart: TShellPart): Boolean;
begin
  Result := True;
  var LControl := AControl;
  while Assigned(LControl) and (LControl <> Self) do
  begin
    if LControl = MenuBar then
    begin
      APart := sptMenuBar;
      Exit;
    end;

    if LControl = FToolBarsLink then
    begin
      APart := sptToolBars;
      Exit;
    end;

    if LControl = FWorkspaceLink then
    begin
      APart := sptWorkspace;
      Exit;
    end;

    if LControl = StatusBar then
    begin
      APart := sptStatusBar;
      Exit;
    end;

    if LControl is TWorkbenchPanel then
    begin
      case TWorkbenchPanel(LControl).DefaultArea of
        waRight:
          begin
            APart := sptRight;
          end;
        waBottom:
          begin
            APart := sptBottom;
          end;
      else
        APart := sptLeft;
      end;

      Exit;
    end;

    LControl := LControl.Parent;
  end;

  Result := False;
end;

function TShellForm.FocusPart(APart: TShellPart): Boolean;

  function FocusInside(AHost: TWinControl): Boolean;
  begin
    Result := False;
    // 주의: 판의 CanFocus 를 묻지 않는다 — 판이 아니라 안의 컨트롤이 받는다.
    if not Assigned(AHost) or not AHost.Showing or not AHost.Enabled then
    begin
      Exit;
    end;

    // 안의 첫 포커스 자리로 — 판 자체는 입력을 받지 않는다.
    var LList := TList.Create;
    try
      AHost.GetTabOrderList(LList);
      for var I := 0 to LList.Count - 1 do
      begin
        var LControl := TWinControl(LList[I]);
        if LControl.TabStop and LControl.CanFocus then
        begin
          LControl.SetFocus;
          Exit(True);
        end;
      end;
    finally
      LList.Free;
    end;

    AHost.SetFocus;
    Result := True;
  end;

  function FocusArea(AArea: TWorkbenchArea): Boolean;
  begin
    Result := False;
    var LBench := Workbench;
    var LTarget: TWorkbenchPanel := nil;
    for var I := 0 to LBench.PanelCount - 1 do
    begin
      var LPanel := LBench.Panels[I];
      if (LPanel.DefaultArea = AArea) and LBench.IsPanelShown(LPanel.PanelId) then
      begin
        LTarget := LPanel;
        Break;
      end;
    end;

    if not Assigned(LTarget) then
    begin
      LTarget := FirstPanelOf(AArea);
      if Assigned(LTarget) then
      begin
        LBench.ShowPanel(LTarget.PanelId);
      end;
    end;

    if Assigned(LTarget) then
    begin
      Result := FocusInside(LTarget);
    end;
  end;

begin
  FCurrentPart := APart;
  Result := False;
  case APart of
    sptMenuBar:
      begin
        if Assigned(MenuBar) and MenuBar.Showing then
        begin
          MenuBar.ActivateKeyboard;
          Result := True;
        end;
      end;
    sptToolBars:
      begin
        if Assigned(FToolBarsLink) then
        begin
          for var I := 0 to FToolBarsLink.Bands.Count - 1 do
          begin
            var LBar := FToolBarsLink.Bands[I].Bar;
            if FToolBarsLink.Bands[I].Visible and Assigned(LBar) and LBar.TabStop and LBar.CanFocus then
            begin
              LBar.SetFocus;
              Exit(True);
            end;
          end;
        end;
      end;
    sptLeft:
      begin
        Result := FocusArea(waLeft);
      end;
    sptWorkspace:
      begin
        Result := FocusInside(FWorkspaceLink);
      end;
    sptRight:
      begin
        Result := FocusArea(waRight);
      end;
    sptBottom:
      begin
        Result := FocusArea(waBottom);
      end;
    sptStatusBar:
      begin
        if Assigned(StatusBar) and StatusBar.TabStop and StatusBar.CanFocus then
        begin
          StatusBar.SetFocus;
          Result := True;
        end;
      end;
  end;
end;

procedure TShellForm.CyclePart(AForward: Boolean);
var
  LFrom: TShellPart;
begin
  // 주의: 포커스를 가져가지 않는 부분(메뉴바, 입력 자리가 없는 판)이 있다 — 포커스가 그대로면 마지막으로 간 부분에서 센다.
  if (Pointer(ActiveControl) = FCycleFocus) or (FCurrentPart = sptMenuBar) or not PartOfControl(ActiveControl, LFrom) then
  begin
    LFrom := FCurrentPart;
  end;

  FocusPart(NextPart(LFrom, AForward));
  FCycleFocus := Pointer(ActiveControl);
end;
{$ENDREGION}

procedure TShellForm.DoClose(var Action: TCloseAction);
begin
  if Assigned(FLayout) and FShellOptions.PersistLayout then
  begin
    FLayout.Save;
  end;

  inherited;
end;
{$ENDREGION}

var
  HostResStrings: array[0..11] of TResStringItem;

initialization
  HostResStrings[0].Res := @SShellHostPalette; HostResStrings[0].Name := 'SShellHostPalette';
  HostResStrings[1].Res := @SShellHostPalettePlaceholder; HostResStrings[1].Name := 'SShellHostPalettePlaceholder';
  HostResStrings[2].Res := @SShellHostSettings; HostResStrings[2].Name := 'SShellHostSettings';
  HostResStrings[3].Res := @SShellHostSidebarLeft; HostResStrings[3].Name := 'SShellHostSidebarLeft';
  HostResStrings[4].Res := @SShellHostSidebarRight; HostResStrings[4].Name := 'SShellHostSidebarRight';
  HostResStrings[5].Res := @SShellHostSidebarBottom; HostResStrings[5].Name := 'SShellHostSidebarBottom';
  HostResStrings[6].Res := @SShellHostLayoutReset; HostResStrings[6].Name := 'SShellHostLayoutReset';
  HostResStrings[7].Res := @SShellHostHelp; HostResStrings[7].Name := 'SShellHostHelp';
  HostResStrings[8].Res := @SShellHostPartNext; HostResStrings[8].Name := 'SShellHostPartNext';
  HostResStrings[9].Res := @SShellHostPartPrev; HostResStrings[9].Name := 'SShellHostPartPrev';
  HostResStrings[10].Res := @SShellHostCategoryView; HostResStrings[10].Name := 'SShellHostCategoryView';
  HostResStrings[11].Res := @SShellHostRestoreWarnings; HostResStrings[11].Name := 'SShellHostRestoreWarnings';
  RegisterLangStrings('AppShell.Host', HostResStrings);

finalization
  UnregisterLangStrings(HostResStrings);

end.
