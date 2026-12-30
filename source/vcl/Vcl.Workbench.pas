unit Vcl.Workbench;

// "Panel places" of the common app shell — three dock hosts (left, right, bottom) and the central document area.
//
// Panels are added by code (AddPanel) or by .dfm — a panel placed as a child of the workbench in a .dfm is picked
// up by Loaded with AdoptPanel. In the designer the dock manager is not run; only a static preview that lines the
// panels up as tabs per area is shown (so as not to touch the dock tree, commands and settings inside the IDE).
// Dimensions are 96 dpi logical values. The workbench itself holds no pixel fields — widths are held by the hosts'
// ExpandedExtent (logical values), so no ChangeScale override is needed.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.Bar,
  Vcl.CommandManager,
  Vcl.Dock.Panel,
  Vcl.Dock.Manager,
  Vcl.Dock.Host;
{$ENDREGION}

resourcestring
  SWorkbenchCmdHideAll = '모든 패널 숨기기';
  SWorkbenchCmdLayoutLock = '레이아웃 잠금';
  SWorkbenchCmdLayoutReset = '기본 배치로 되돌리기';
  SWorkbenchPanelIdEmpty = '패널 ID 가 비어 있습니다.';
  SWorkbenchPanelIdDuplicate = '같은 ID 의 패널이 이미 있습니다: %s';
  SWorkbenchPanelIdUnknown = '등록되지 않은 패널 ID 입니다: %s';
  SWorkbenchCommandNameTaken = '같은 이름의 명령이 이미 있습니다: %s';
  SWorkbenchLayoutLoadFailed = '저장된 배치를 읽지 못해 기본 배치로 엽니다: %s';
  SWorkbenchPanelRegistered = '이미 등록된 패널입니다 — ID·기본 영역은 등록 뒤 바꿀 수 없습니다: %s';

const
  WB_CMD_HIDE_ALL = 'view.layout.hideAll';
  WB_CMD_LAYOUT_LOCK = 'view.layout.lock';
  WB_CMD_LAYOUT_RESET = 'view.layout.reset';
  WB_CMD_PANEL_PREFIX = 'view.panel.';
  WB_SETTINGS_KEY = 'workbench';
  // 96 dpi logical values — R7
  WB_DEFAULT_LEFT = 240;
  WB_DEFAULT_RIGHT = 280;
  WB_DEFAULT_BOTTOM = 200;

type
  /// <summary>Panel place of the workbench: the three edges around the document area.</summary>
  TWorkbenchArea = (
    waLeft,
    waRight,
    waBottom
  );

  /// <summary>Converts a <see cref="TWorkbenchArea"/> to a string for saving.</summary>
  TWorkbenchAreaHelper = record helper for TWorkbenchArea
    /// <summary>String used in saved layouts and dock group names.</summary>
    /// <returns><c>'left'</c> / <c>'right'</c> / <c>'bottom'</c>.</returns>
    function  ToString: string;
  end;

  /// <summary>Set of panel places. Used to decide the areas a panel may attach to.</summary>
  TWorkbenchAreas = set of TWorkbenchArea;

  TWorkbenchPanel = class;
  TWorkbench = class;

  /// <summary>When a panel actually starts showing on screen or gets covered.</summary>
  TWorkbenchShownEvent = procedure(ASender: TWorkbenchPanel; AShown: Boolean) of object;
  /// <summary>Chance to carry over old settings when there is no saved layout.</summary>
  TWorkbenchLegacyEvent = procedure(ASender: TWorkbench) of object;

  /// <summary>Workbench usage error (empty ID, duplicate ID and so on).</summary>
  EWorkbenchError = class(Exception);

  /// <summary>
  ///   One panel of the workbench. It is born inside a dock panel, and the app puts its own screen on this control.
  /// </summary>
  /// <remarks>
  ///   Create it with <see cref="TWorkbench.AddPanel"/>, or place it in a <c>.dfm</c> as a child of the workbench
  ///   (<see cref="TWorkbench.Loaded"/> picks it up with <see cref="TWorkbench.AdoptPanel"/>).
  ///   This object stays the same even if the panel is moved to another area or floated — the reference the app
  ///   holds stays valid to the end.
  ///   Warning: <see cref="PanelId"/> and <see cref="DefaultArea"/> can be changed only before registration (.dfm
  ///   reading, designer, after creating by code and before <c>AdoptPanel</c>). Changing them on a registered panel
  ///   raises <c>EWorkbenchError</c> — saved layouts and command names are bound to the ID, so silently ignoring it
  ///   would send the layout to the wrong panel.
  ///   Warning: position and size (<c>Left</c>, <c>Top</c>, <c>Width</c>, <c>Height</c>) are not stored in the
  ///   <c>.dfm</c> — the dock decides them.
  /// </remarks>
  TWorkbenchPanel = class(TCustomControl)
  private
    FAllowedAreas: TWorkbenchAreas;
    FClosable: Boolean;
    FDefaultArea: TWorkbenchArea;
    FDockPanel: TDockPanel;
    FIconName: string;
    FMovable: Boolean;
    FPanelId: string;
    FStacked: Boolean;
    FWorkbench: TWorkbench;

    FOnShownChanged: TWorkbenchShownEvent;
    /// <summary>Carries the allowed areas over to the allowed groups of the dock panel.</summary>
    procedure ApplyAllowedAreas;
    /// <summary>Blocks if the panel is registered — called by the setters that change the ID and default
/// area.</summary>
    procedure CheckNotRegistered;
    /// <summary>Makes the designer preview repaint.</summary>
    procedure DesignChanged;
    function  GetClosable: Boolean;
    function  GetMovable: Boolean;
    procedure HandleDockShownChanged(ASender: TDockPanel; AShown: Boolean);
    procedure SetAllowedAreas(AValue: TWorkbenchAreas);
    procedure SetClosable(AValue: Boolean);
    procedure SetDefaultArea(AValue: TWorkbenchArea);
    procedure SetIconName(const AValue: string);
    procedure SetMovable(AValue: Boolean);
    procedure SetPanelId(const AValue: string);
  protected
    procedure CaptionChanged; override;
    /// <summary>Visibility change notification. Calls <see cref="OnShownChanged"/>.</summary>
    /// <param name="AShown">True if actually visible now.</param>
    procedure DoShownChanged(AShown: Boolean); virtual;
    /// <summary>Paints the ground — so that empty space does not show black when the content does not cover the whole
/// panel.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>Creates a panel. All three areas are allowed; dragging and closing are on.</summary>
    /// <param name="AOwner">Lifetime owner. In a <c>.dfm</c> it is the form.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Streaming parent — the workbench, not the dock panel, once registered.</summary>
    /// <returns>Workbench. <c>Parent</c> if not registered yet.</returns>
    function  GetParentComponent: TComponent; override;

    /// <summary>Dock panel holding this panel. It takes care of caption, closing and dragging. <c>nil</c> during
/// design.</summary>
    property DockPanel: TDockPanel read FDockPanel;
    /// <summary>Workbench that registered this panel. <c>nil</c> before registration.</summary>
    property Workbench: TWorkbench read FWorkbench;
  published
    /// <summary>
    ///   Areas this panel may attach to. All three by default. When dragging, no guide appears on disallowed areas,
    ///   and if a saved layout put it in a disallowed area it is returned to the default area on loading.
    /// </summary>
    /// <remarks>
    ///   A panel that looks right only when wide (find results and the like) gets <c>[waBottom]</c>, a narrow tall
    ///   panel <c>[waLeft, waRight]</c>. <see cref="DefaultArea"/> is always included — even if you try to remove
    ///   it, it is put back (the default layout would have nowhere to go). Floating is unrelated to this value.
    /// </remarks>
    property AllowedAreas: TWorkbenchAreas read FAllowedAreas write SetAllowedAreas
      default [waLeft, waRight, waBottom];
    /// <summary>Panel title. Changing it changes the dock panel caption too.</summary>
    property Caption;
    /// <summary>Whether to show the close button of the caption (default True). Menus and commands
/// (<c>view.panel.&lt;ID&gt;</c>) close it even if False.</summary>
    property Closable: Boolean read GetClosable write SetClosable default True;
    /// <summary>Area where it is placed at first (default layout). A panel newly added by an app update also attaches
/// to this area.</summary>
    /// <remarks>Warning: cannot be changed after registration (see the class description).</remarks>
    property DefaultArea: TWorkbenchArea read FDefaultArea write SetDefaultArea default waLeft;
    /// <summary>Height — decided by the dock, so not stored in the <c>.dfm</c>.</summary>
    property Height stored False;
    /// <summary>SVG registry name of the icon representing the panel. Not used for menu check items.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Left — decided by the dock, so not stored in the <c>.dfm</c>.</summary>
    property Left stored False;
    /// <summary>
    ///   If False, blocks tearing off by drag, floating, pinning and moving to another area. Closing and resizing
    ///   work.
    /// </summary>
    property Movable: Boolean read GetMovable write SetMovable default True;
    /// <summary>Panel ID. The key of saved layouts and command names (<c>view.panel.&lt;ID&gt;</c>).</summary>
    /// <remarks>Warning: cannot be changed after registration (see the class description). In the designer,
    ///   duplicates within the same workbench are blocked on the spot.</remarks>
    property PanelId: string read FPanelId write SetPanelId;
    /// <summary>
    ///   If True, in the default layout it is stacked below the preceding panel of the same area — not merged as a
    ///   tab, so both are visible together. The default is False (tab).
    /// </summary>
    /// <remarks>
    ///   Example: structure (top) and properties (bottom). Used only when attaching panels missing from the default
    ///   layout or a saved one — a layout a person moved follows the saved one.
    /// </remarks>
    property Stacked: Boolean read FStacked write FStacked default False;
    /// <summary>Tab order — there is only one panel per dock panel, so it has no meaning and is not stored in the
/// <c>.dfm</c>.</summary>
    property TabOrder stored False;
    /// <summary>Top — decided by the dock, so not stored in the <c>.dfm</c>.</summary>
    property Top stored False;
    /// <summary>Width — decided by the dock, so not stored in the <c>.dfm</c>.</summary>
    property Width stored False;
    /// <summary>When the panel actually starts showing on screen or gets covered (including tab switching, hiding the
/// area and closing).</summary>
    property OnShownChanged: TWorkbenchShownEvent read FOnShownChanged write FOnShownChanged;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>
  ///   Panel places of the common app shell — left, right and bottom dock hosts and the central document area.
  /// </summary>
  /// <remarks>
  ///   Panels are added with <see cref="AddPanel"/> or placed as children in a <c>.dfm</c>
  ///   (<see cref="AdoptPanel"/>), and the layout is decided by <see cref="LoadLayout"/> (saved one → default if
  ///   none) or <see cref="ResetLayout"/>. Panel toggle, hide all, lock and restore are registered as commands too
  ///   (<c>view.panel.*</c>, <c>view.layout.*</c>),
  ///   and go into the form's <c>Commands</c> if the form is a <c>TCustomForm</c>, otherwise into the global scope.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TWorkbench = class(TCustomControl)
  private type
    TWorkbenchAreaIds = array[TWorkbenchArea] of TArray<string>;
    TWorkbenchAreaRects = array[TWorkbenchArea] of TRect;
  private
    FCenter: TPanel;
    FCommandNames: TList<string>;
    FCommands: TCommandManager;
    /// <summary>Panel shown in front in each area of the designer preview. If nil, the first panel of that
/// area.</summary>
    FDesignActive: array[TWorkbenchArea] of TWorkbenchPanel;
    FDesignLayouting: Boolean;
    FDocumentArea: TPanel;
    /// <summary>Whether "hide all panels" is in effect — the area visibility before hiding is in
/// <see cref="FHiddenAreas"/>.</summary>
    FHiddenAll: Boolean;
    FHiddenAreas: array[TWorkbenchArea] of Boolean;
    FHosts: array[TWorkbenchArea] of TDockHost;
    FLayoutChangePending: Boolean;
    FLayoutLocked: Boolean;
    FLayoutUpdateDepth: Integer;
    FPanels: TList<TWorkbenchPanel>;
    FSettingsSection: string;
    FTabPosition: TTabPosition;

    FOnLayoutChanged: TNotifyEvent;
    FOnLegacyLayout: TWorkbenchLegacyEvent;
    procedure AddCommand(const AName, ACaption: string; const AOnExecute: TProc;
      const AOnUpdate: TCommandUpdateProc);
    procedure AddCommandItem(AParent: TMenuItem; const AName: string);
    procedure ApplyGroups(const AGroups: TWorkbenchAreaIds);
    function  AreaOf(const AId: string; out AArea: TWorkbenchArea): Boolean;
    /// <summary>Common back part of AddPanel and AdoptPanel — puts it in a dock panel and registers it with the manager
/// and commands.</summary>
    procedure AttachPanel(APanel: TWorkbenchPanel; ADockPanel: TDockPanel);
    /// <summary>Gathers layout change notifications — the paired EndLayoutUpdate raises just once at the end.</summary>
    procedure BeginLayoutUpdate;
    /// <summary>Checks a new panel ID — empty ID, duplicate, command name collision. Call before creating
/// anything.</summary>
    procedure CheckNewPanelId(const AId: string);
    procedure CMControlChange(var AMessage: TCMControlChange); message CM_CONTROLCHANGE;
    /// <summary>Front panel of that area in the designer preview.</summary>
    function  DesignActivePanel(AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>Area rectangles and central document rectangle of the designer preview. An area without panels has
/// width 0.</summary>
    function  DesignAreaRects(out ADocument: TRect): TWorkbenchAreaRects;
    /// <summary>One panel changed in the designer (ID, area, title) — the preview is rebuilt.</summary>
    procedure DesignPanelChanged;
    /// <summary>Tab row inside an area rectangle.</summary>
    function  DesignTabStrip(const AArea: TRect): TRect;
    /// <summary>Tab rectangle of a panel. An empty rectangle if it is not in the preview.</summary>
    function  DesignTabRect(APanel: TWorkbenchPanel): TRect;
    /// <summary>Attaches a panel beside a reference panel in the default way — as a tab (center), or below if
/// <c>Stacked</c>.</summary>
    procedure DockByDefault(AManager: TDockManager; const AAnchor, AId: string);
    procedure DockUnknownPanels(const AKnown: TArray<string>);
    procedure EndLayoutUpdate;
    procedure EnforceAllowedAreas;
    procedure EnsureCommands;
    procedure FallBackToDefault(const AReason: string);
    function  GetAreaExtent(AArea: TWorkbenchArea): Integer;
    function  GetAreaVisible(AArea: TWorkbenchArea): Boolean;
    function  GetManagers: TArray<TDockManager>;
    function  GetPanel(AIndex: Integer): TWorkbenchPanel;
    function  GetPanelCount: Integer;
    procedure HandleManagerLayoutChanged(ASender: TDockManager);
    /// <summary>Designer preview — places the document area and panels in the area rectangles. Panels that are not in
/// front are moved off screen.</summary>
    procedure LayoutDesignPreview;
    /// <summary>Creates the dock panel for a panel ID in that area's host (not registered yet).</summary>
    function  NewDockPanel(const AId, ACaption: string; AArea: TWorkbenchArea): TDockPanel;
    procedure NotifyLayoutChanged;
    /// <summary>Draws the tab row of the designer preview.</summary>
    procedure PaintDesignPreview;
    /// <summary>Puts a panel that came in as a child in the designer on the list — dock and commands are not
/// touched.</summary>
    procedure RegisterDesignPanel(APanel: TWorkbenchPanel);
    procedure RegisterPanelCommand(const AId, ACaption: string);
    /// <summary>Body of LoadLayout — runs inside notification gathering.</summary>
    procedure RestoreLayout;
    procedure SetAreaExtent(AArea: TWorkbenchArea; AValue: Integer);
    procedure SetAreaVisible(AArea: TWorkbenchArea; AValue: Boolean);
    procedure SetHiddenAll(AValue: Boolean);
    procedure SetLayoutLocked(AValue: Boolean);
    procedure SetTabPosition(AValue: TTabPosition);
    function  GetAutoHideStrips(AArea: TWorkbenchArea): Boolean;
    procedure SetAutoHideStrips(AArea: TWorkbenchArea; AValue: Boolean);
    procedure SetupHost(AHost: TDockHost; AEdge: TDockEdge; AArea: TWorkbenchArea);
    /// <summary>Removes a panel from the list — when the panel is released (notification) or moved to another parent in
/// the designer.</summary>
    procedure UnregisterPanel(APanel: TWorkbenchPanel);
  protected
    /// <summary>In the designer, places the preview again after alignment.</summary>
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    /// <summary>In the designer, dragging a tab onto another tab moves it to that spot (that area).</summary>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); override;
    /// <summary>In the designer, clicking a tab brings that panel to the front.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>Panel the tab at that point indicates in the designer.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Rectangle of a panel tab in the designer.</summary>
    function  DesignItemRect(AItem: TPersistent): TRect; override;
    /// <summary>Reports that the layout changed. Calls <see cref="OnLayoutChanged"/>.</summary>
    procedure DoLayoutChanged; virtual;
    /// <summary>Called once when there is no saved layout. Calls <see cref="OnLegacyLayout"/>.</summary>
    procedure DoLegacyLayout; virtual;
    /// <summary>
    ///   Picks up the panels read as children from the <c>.dfm</c> — at run time, the default layout after
    ///   <see cref="AdoptPanel"/> (without notification); in the designer, only puts them on the list and places
    ///   the preview.
    /// </summary>
    procedure Loaded; override;
    /// <summary>If a panel owned by the form is released first, removes it from the list and from the <c>Content</c> of
/// the dock panel.</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>In the designer draws the tab row of the preview. At run time it is as inherited.</summary>
    procedure Paint; override;
  public
    /// <summary>Creates the three hosts and the central document area. There are no panels.</summary>
    /// <param name="AOwner">Lifetime owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Removes all registered commands, then frees.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   Adds one panel. Creates a dock panel owned by that area's host, puts the panel in it, registers it with the
    ///   manager, and registers the <c>view.panel.&lt;ID&gt;</c> command.
    /// </summary>
    /// <remarks>
    ///   Does no layout — <see cref="LoadLayout"/> or <see cref="ResetLayout"/> decides it.
    ///   The first call registers the area, lock and restore commands too, so call it after <c>Parent</c> is set on
    ///   the workbench for them to go into the form's command scope.
    /// </remarks>
    /// <param name="AId">Panel ID. Must not be empty and must be unique within the workbench.</param>
    /// <param name="ACaption">Panel title (dock caption, menu item).</param>
    /// <param name="AIcon">Icon name. May be empty.</param>
    /// <param name="AArea">Default area.</param>
    /// <returns>The created panel. The app puts its own screen on it.</returns>
    /// <exception cref="EWorkbenchError">If the ID is empty or already exists.</exception>
    function  AddPanel(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>
    ///   Registers an already created panel — takes the same path as <see cref="AddPanel"/> (dock panel, manager,
    ///   <c>view.panel.&lt;ID&gt;</c> command). Panels read from a <c>.dfm</c> are picked up by <see cref="Loaded"/>
    ///   with this.
    /// </summary>
    /// <remarks>
    ///   Uses the panel's <c>PanelId</c>, <c>DefaultArea</c>, <c>Caption</c>, <c>IconName</c>,
    ///   <c>AllowedAreas</c>, <c>Movable</c> and <c>Closable</c> as is. The panel's <c>Parent</c> changes to the
    ///   dock panel and <c>Owner</c> stays.
    ///   Does no layout (same as <see cref="AddPanel"/>). In the designer only puts it on the list.
    /// </remarks>
    /// <param name="APanel">Panel to register. Does nothing if nil.</param>
    /// <exception cref="EWorkbenchError">If the ID is empty or already exists, or the panel is already
    ///   registered.</exception>
    procedure AdoptPanel(APanel: TWorkbenchPanel);
    /// <summary>Gives the panels in registration order — panels at run time are inside dock panels and are not caught by
/// <c>Controls</c>.</summary>
    /// <param name="Proc">Callback to call for each child.</param>
    /// <param name="Root">Streaming root. Only the panels and children it owns are given.</param>
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    /// <summary>
    ///   [for verification] Area the panel is in now.
    /// </summary>
    /// <param name="AId">Panel ID.</param>
    /// <returns>Area of the host that holds the panel.</returns>
    /// <exception cref="EWorkbenchError">If there is no such panel.</exception>
    function  AreaOfForTest(const AId: string): TWorkbenchArea;
    /// <summary>
    ///   Fills the "panel" items into a menu — one per panel (registration order, check) · separator · hide all
    ///   panels (check) · separator · lock (check) · restore.
    /// </summary>
    /// <remarks>
    ///   Each item is bound to a command (caption and check follow the command). Call it after adding panels —
    ///   panels added later appear only when the menu is rebuilt.
    ///   Warning: there are no area (left, right, bottom) items. Panels are dragged between areas, so turning areas
    ///   on and off separately would only create a mismatch of two axes, such as "the panel is on but the area is
    ///   off so it is not visible". Only panels are chosen, and an empty area is collapsed by the host itself
    ///   (<c>CollapseWhenEmpty</c>). The check of a panel is whether it is visible on screen.
    /// </remarks>
    /// <param name="AParent">Menu to attach the items to. Does nothing if nil.</param>
    procedure BuildPanelMenu(AParent: TMenuItem);
    /// <summary>Finds a panel by ID (case ignored).</summary>
    /// <param name="AId">Panel ID.</param>
    /// <returns>Panel. nil if none.</returns>
    function  FindPanel(const AId: string): TWorkbenchPanel;
    /// <summary>Closes a panel (removes it from the dock). Reopening returns it to its last place.</summary>
    /// <param name="AId">Panel ID. Does nothing if there is none.</param>
    procedure HidePanel(const AId: string);
    /// <summary>
    ///   Removes a panel — removes it from every place and return memory of the dock manager, deletes the
    ///   <c>view.panel.&lt;ID&gt;</c> command, and releases the panel and dock panel. Used to undo a panel added by
    ///   an extension.
    /// </summary>
    /// <remarks>
    ///   Rereading does not break even if the ID remains in the saved layout — missing panels are skipped. The same
    ///   ID can be used with <see cref="AddPanel"/> again.
    /// </remarks>
    /// <param name="AId">Panel ID.</param>
    /// <returns>True if the panel existed.</returns>
    function  RemovePanel(const AId: string): Boolean;
    /// <summary>[for verification] Area host holding the panels.</summary>
    /// <param name="AArea">Area.</param>
    /// <returns>Dock host of that area.</returns>
    function  HostForTest(AArea: TWorkbenchArea): TDockHost;
    /// <summary>[for verification] Whether the panel is not closed (one of docked, floating, auto-hidden).</summary>
    /// <param name="AId">Panel ID.</param>
    /// <returns>True if it has a place somewhere.</returns>
    function  IsPanelOpenForTest(const AId: string): Boolean;
    /// <summary>Whether the panel is actually visible on screen now (active tab and all ancestors visible).</summary>
    /// <param name="AId">Panel ID.</param>
    /// <returns>True if visible. False for a missing ID.</returns>
    function  IsPanelShown(const AId: string): Boolean;
    /// <summary>
    ///   Restores the saved layout. If there is none, after the default layout calls
    ///   <see cref="OnLegacyLayout"/> once and saves right away.
    /// </summary>
    /// <remarks>
    ///   Lays the default layout as the floor, then puts the saved one on it. A panel not in the saved one (newly
    ///   added by an app update) is attached as a tab next to the first panel of its default area. Then area
    ///   visibility, widths and lock are applied.
    ///   If the saved value is broken, it leaves a warning log without an error window and opens with the default
    ///   layout.
    ///   An empty <see cref="SettingsSection"/> is the same as having no saved layout. Does nothing in the designer.
    /// </remarks>
    procedure LoadLayout;
    /// <summary>
    ///   [for verification] Moves a panel to another area — regroups the current panels of each area into one tab.
    /// </summary>
    /// <param name="AId">ID of the panel to move.</param>
    /// <param name="AArea">Area to move to. It attaches at the end of that area's tab row.</param>
    procedure MovePanelForTest(const AId: string; AArea: TWorkbenchArea);
    /// <summary>
    ///   Measures the actual visibility of all panels again. Changed panels receive
    ///   <see cref="TWorkbenchPanel.OnShownChanged"/>.
    /// </summary>
    /// <remarks>
    ///   It must be called after the form is first shown and after it is shown again for the actual visibility of
    ///   panels to be right. VCL announces visibility from the children and the form's own visibility is set after
    ///   that, so a panel measured in between stays "not visible".
    ///   <c>TMainForm</c> calls it itself. If the workbench is placed directly on another form, call it after that
    ///   form's <c>CM_SHOWINGCHANGED</c> (after <c>inherited</c>) or after <c>DoShow</c>.
    /// </remarks>
    procedure RecheckShown;
    /// <summary>
    ///   Restores the default layout — takes all panels back to their default areas (ending floating and
    ///   auto-hide), groups them per area into one tab in registration order and makes the first panel active. Left
    ///   and right are shown and bottom hidden, and the widths are 240, 280, 200 (logical values).
    /// </summary>
    /// <remarks>Does not touch the lock. Does nothing in the designer.</remarks>
    procedure ResetLayout;
    /// <summary>
    ///   Puts the current layout as JSON into the settings (<see cref="SettingsSection"/> · <c>workbench</c>).
    /// </summary>
    /// <remarks>
    ///   Does nothing if <see cref="SettingsSection"/> is empty. When it is written to the settings file follows the
    ///   app's settings saving.
    /// </remarks>
    procedure SaveLayout;
    /// <summary>
    ///   Whether to show auto-hidden panels of an area as a vertical tab strip at the edge (default True). An area
    ///   with the shell's icon strip has the strip turn it off — so that the same panel is not shown twice as icon
    ///   and tab.
    /// </summary>
    property AutoHideStrips[AArea: TWorkbenchArea]: Boolean read GetAutoHideStrips write SetAutoHideStrips;
    /// <summary>
    ///   Shows a panel — if its area is hidden, shows the area, and brings it forward keeping the panel's state
    ///   (docked, auto-hidden, floating, closed).
    /// </summary>
    /// <param name="AId">Panel ID. Does nothing if there is none.</param>
    procedure ShowPanel(const AId: string);
    /// <summary>Closes the panel if visible, otherwise shows it.</summary>
    /// <param name="AId">Panel ID.</param>
    procedure TogglePanel(const AId: string);

    /// <summary>Expanded width (left and right) or height (bottom) of an area, 96 dpi logical value.</summary>
    /// <remarks>Reads and writes the size to expand to next even when the area is empty and collapsed.</remarks>
    property AreaExtent[AArea: TWorkbenchArea]: Integer read GetAreaExtent write SetAreaExtent;
    /// <summary>Visibility of an area (host). The tree is not touched, and floated panels are not affected.</summary>
    /// <remarks>Not put in menus (<see cref="BuildPanelMenu"/>) — used when an app handles a whole area, such as
    ///   "collapse the find panel".</remarks>
    property AreaVisible[AArea: TWorkbenchArea]: Boolean read GetAreaVisible write SetAreaVisible;
    /// <summary>
    ///   "Hide all panels" — True hides the three areas, and False returns to the visibility before hiding.
    ///   Floated panels stay as they are.
    /// </summary>
    /// <remarks>Showing one panel while hidden (<see cref="ShowPanel"/>) restores the layout first. The saved layout
    ///   keeps the visibility before hiding.</remarks>
    property HiddenAll: Boolean read FHiddenAll write SetHiddenAll;
    /// <summary>Central document area. The app puts the editor and document tabs here.</summary>
    property DocumentArea: TPanel read FDocumentArea;
    /// <summary>Number of registered panels.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>Registered panels (registration order).</summary>
    property Panels[AIndex: Integer]: TWorkbenchPanel read GetPanel;
  published
    /// <summary>
    ///   Layout lock. Passed down to all three hosts to block tearing off by drag, pinning and moving to another
    ///   area. Closing, resizing and reordering within the same tab row still work.
    /// </summary>
    property LayoutLocked: Boolean read FLayoutLocked write SetLayoutLocked default False;
    /// <summary>Name of the settings section where the layout is saved. If empty, it is not saved.</summary>
    property SettingsSection: string read FSettingsSection write FSettingsSection;
    /// <summary>
    ///   Position of the tab row of panels grouped as tabs (common to the three hosts). Default bottom — at the top
    ///   stands the header of the active panel (title, pin, ✕) (the same as Visual Studio tool window groups).
    /// </summary>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpBottom;
    /// <summary>When the layout (panel places, area visibility, widths, lock) changes. The app takes the save timing
/// here.</summary>
    property OnLayoutChanged: TNotifyEvent read FOnLayoutChanged write FOnLayoutChanged;
    /// <summary><see cref="LoadLayout"/> calls it once when there is no saved layout — the place to carry over old
/// settings.</summary>
    property OnLegacyLayout: TWorkbenchLegacyEvent read FOnLegacyLayout write FOnLegacyLayout;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  Vcl.WinForms,
  Vcl.Graphics,
  System.Json,
  System.JsonHelpers,
  System.Lang,
  System.Log,
  System.Settings,
  Vcl.Forms,
  Vcl.Themes,
  Vcl.Dock.Types,
  Vcl.Dock.Layout;
{$ENDREGION}

const
  WB_LAYOUT_VERSION = 1;
  WB_LOG_TAG = 'Workbench';

  AREA_NAMES: array[TWorkbenchArea] of string = (
    'left',
    'right',
    'bottom'
  );

  // 96dpi 논리값 — R7
  AREA_DEFAULT_EXTENTS: array[TWorkbenchArea] of Integer = (
    WB_DEFAULT_LEFT,
    WB_DEFAULT_RIGHT,
    WB_DEFAULT_BOTTOM
  );

  AREA_DEFAULT_VISIBLE: array[TWorkbenchArea] of Boolean = (
    True,
    True,
    False
  );

  // 디자이너 미리보기의 탭 줄 높이 — 96dpi 논리값
  DESIGN_TAB_HEIGHT = 24;
  // 앞 판이 아닌 판을 내보낼 자리 — 크기는 그대로 두어 자식의 앵커가 흔들리지 않게 한다.
  DESIGN_PARK = -30000;

  ALL_AREAS = [Low(TWorkbenchArea)..High(TWorkbenchArea)];

// 판 ID 는 'md.explorer' 처럼 점을 품는다 — 컴포넌트 이름(UIA AutomationId)이 될 수 있게 고른다.
function ComponentSafeName(const AId: string): string;
begin
  var LBuilder := TStringBuilder.Create(Length(AId));
  try
    for var LChar in AId do
    begin
      if CharInSet(LChar, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      begin
        LBuilder.Append(LChar);
      end
      else
      begin
        LBuilder.Append('_');
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

// 'a.b' 와 'a_b' 는 같은 이름으로 정리된다 — 겹치면 번호를 붙인다(EComponentError 로 새지 않게).
function UniqueChildName(AOwner: TComponent; const ABase: string): string;
begin
  Result := ABase;
  var LSerial := 2;
  while Assigned(AOwner.FindComponent(Result)) do
  begin
    Result := ABase + '_' + IntToStr(LSerial);
    Inc(LSerial);
  end;
end;

{$REGION 'TWorkbenchAreaHelper'}

function TWorkbenchAreaHelper.ToString: string;
begin
  Result := AREA_NAMES[Self];
end;

{$ENDREGION}

{$REGION 'TWorkbenchPanel'}

constructor TWorkbenchPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 디자이너에서 판 위에 컨트롤을 놓을 수 있어야 한다.
  ControlStyle := ControlStyle + [csAcceptsControls];
  FAllowedAreas := ALL_AREAS;
  FClosable := True;
  FMovable := True;
end;

procedure TWorkbenchPanel.ApplyAllowedAreas;
begin
  if not Assigned(FDockPanel) then
  begin
    Exit;
  end;

  // 셋 다면 제한을 두지 않는다 — 워크벤치 밖 도크(이름 없는 그룹)로도 갈 수 있게.
  if FAllowedAreas = ALL_AREAS then
  begin
    FDockPanel.AllowedGroups := '';
    Exit;
  end;

  var LGroups := '';
  for var LArea in FAllowedAreas do
  begin
    if LGroups <> '' then
    begin
      LGroups := LGroups + ',';
    end;

    LGroups := LGroups + LArea.ToString;
  end;

  FDockPanel.AllowedGroups := LGroups;
end;

procedure TWorkbenchPanel.CheckNotRegistered;
begin
  if Assigned(FDockPanel) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelRegistered, [FPanelId]));
  end;
end;

procedure TWorkbenchPanel.CaptionChanged;
begin
  inherited;

  if Assigned(FDockPanel) then
  begin
    FDockPanel.Title := Caption;
  end;

  DesignChanged;
end;

procedure TWorkbenchPanel.DesignChanged;
begin
  if Assigned(FWorkbench) and not Assigned(FDockPanel) then
  begin
    FWorkbench.DesignPanelChanged;
  end;
end;

procedure TWorkbenchPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('bg'));
end;

procedure TWorkbenchPanel.DoShownChanged(AShown: Boolean);
begin
  if Assigned(FOnShownChanged) then
  begin
    FOnShownChanged(Self, AShown);
  end;
end;

function TWorkbenchPanel.GetClosable: Boolean;
begin
  if Assigned(FDockPanel) then
  begin
    Exit(FDockPanel.ShowCloseButton);
  end;

  Result := FClosable;
end;

function TWorkbenchPanel.GetMovable: Boolean;
begin
  if Assigned(FDockPanel) then
  begin
    Exit(FDockPanel.Movable);
  end;

  Result := FMovable;
end;

function TWorkbenchPanel.GetParentComponent: TComponent;
begin
  if Assigned(FWorkbench) then
  begin
    Exit(FWorkbench);
  end;

  Result := inherited GetParentComponent;
end;

procedure TWorkbenchPanel.HandleDockShownChanged(ASender: TDockPanel; AShown: Boolean);
begin
  DoShownChanged(AShown);
end;

procedure TWorkbenchPanel.SetAllowedAreas(AValue: TWorkbenchAreas);
begin
  // 주의: 읽는 중에는 합치지 않는다 — DefaultArea 가 아직 안 읽혔을 수 있어, 여기서 합치면 다시 쓸 때 값이 달라진다.
  //   기본 영역 합치기는 등록(AttachPanel)이 한다.
  if csLoading in ComponentState then
  begin
    FAllowedAreas := AValue;
    Exit;
  end;

  FAllowedAreas := AValue + [FDefaultArea];
  ApplyAllowedAreas;
end;

procedure TWorkbenchPanel.SetClosable(AValue: Boolean);
begin
  FClosable := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.ShowCloseButton := AValue;
  end;
end;

procedure TWorkbenchPanel.SetDefaultArea(AValue: TWorkbenchArea);
begin
  if FDefaultArea = AValue then
  begin
    Exit;
  end;

  CheckNotRegistered;
  FDefaultArea := AValue;
  if not (csLoading in ComponentState) then
  begin
    FAllowedAreas := FAllowedAreas + [AValue];

    // 디자이너에서 영역을 옮긴 판은 그 영역의 앞에 낸다 — 옮기자마자 안 보이면 옮겨졌는지 알 수 없다.
    if Assigned(FWorkbench) then
    begin
      FWorkbench.FDesignActive[AValue] := Self;
    end;
  end;

  DesignChanged;
end;

procedure TWorkbenchPanel.SetIconName(const AValue: string);
begin
  FIconName := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.IconName := AValue;
  end;
end;

procedure TWorkbenchPanel.SetMovable(AValue: Boolean);
begin
  FMovable := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.Movable := AValue;
  end;
end;

procedure TWorkbenchPanel.SetPanelId(const AValue: string);
begin
  if FPanelId = AValue then
  begin
    Exit;
  end;

  CheckNotRegistered;

  // 디자이너에서 겹침을 그 자리에서 막는다 — 실행할 때 AdoptPanel 에서 터지면 원인 자리가 멀다.
  //   읽는 중(붙여넣기 포함)에는 막지 않는다 — 막으면 붙여넣기가 반쯤 된 채 끊긴다.
  if Assigned(FWorkbench) and (AValue <> '') and not (csLoading in ComponentState) then
  begin
    var LOther := FWorkbench.FindPanel(AValue);
    if Assigned(LOther) and (LOther <> Self) then
    begin
      raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdDuplicate, [AValue]));
    end;
  end;

  FPanelId := AValue;
  DesignChanged;
end;

{$ENDREGION}

{$REGION 'TWorkbench'}

constructor TWorkbench.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPanels := TList<TWorkbenchPanel>.Create;
  FCommandNames := TList<string>.Create;
  FTabPosition := tpBottom;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 640;
  Height := 400;

  // 주의: 좌·우 호스트를 가운데 기둥보다 먼저 만든다 — alClient 가 남은 자리를 차지해야 한다.
  FHosts[waLeft] := AddControl<TDockHost>('hostLeft', '', alLeft);
  SetupHost(FHosts[waLeft], deLeft, waLeft);
  FHosts[waRight] := AddControl<TDockHost>('hostRight', '', alRight);
  SetupHost(FHosts[waRight], deRight, waRight);

  FCenter := AddControl<TPanel>('pnlCenter', '', alClient);
  FHosts[waBottom] := FCenter.AddControl<TDockHost>('hostBottom', '', alBottom);
  SetupHost(FHosts[waBottom], deBottom, waBottom);
  FDocumentArea := FCenter.AddControl<TPanel>('pnlDocument', '', alClient);

  // 디자이너에서는 미리보기가 판 사이의 남은 자리에 가운데 기둥을 놓는다(LayoutDesignPreview).
  if csDesigning in ComponentState then
  begin
    FCenter.Align := alNone;
  end;
end;

destructor TWorkbench.Destroy;
begin
  // 주의: 명령의 클로저가 Self 를 잡고 있다 — 남겨 두면 메뉴·단축키가 해제된 워크벤치를 부른다.
  //   폼의 명령 매니저는 폼 소멸자 끝에서 풀리므로 대개 살아 있지만, 전역 스코프·남의 폼일 수 있어 묻는다.
  if Assigned(FCommands) and TCommandManager.IsAlive(FCommands) then
  begin
    for var LName in FCommandNames do
    begin
      FCommands.Remove(LName);
    end;
  end;

  FCommands := nil;
  FreeAndNil(FCommandNames);
  inherited;
  FreeAndNil(FPanels);
end;

procedure TWorkbench.AddCommand(const AName, ACaption: string; const AOnExecute: TProc;
  const AOnUpdate: TCommandUpdateProc);
begin
  var LCmd := FCommands.Add(AName, '', '', AOnExecute, False);
  LCmd.Caption := ACaption;
  LCmd.OnUpdate := AOnUpdate;
  FCommandNames.Add(AName);
end;

procedure TWorkbench.AddCommandItem(AParent: TMenuItem; const AName: string);
var
  LManager: TCommandManager;
begin
  var LCmd := FCommands.Get(AName);
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  // 주의: Command 만 묶으면 눌러도 아무 일이 없다 — TMenuItem.DoClick 은 OnClick·AddItem 의 람다만 본다.
  //   클로저는 워크벤치가 아니라 매니저와 이름을 잡는다 — 워크벤치가 먼저 사라져도 메뉴가 안전하다.
  LManager := FCommands;
  var LItem := AParent.AddItem(LCmd.Caption,
    procedure(ASender: TObject)
    begin
      if TCommandManager.IsAlive(LManager) then
      begin
        LManager.Execute(AName);
      end;
    end);
  LItem.Command := LCmd;
end;

function TWorkbench.AddPanel(const AId, ACaption, AIcon: string;
  AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  CheckNewPanelId(AId);

  var LDockPanel := NewDockPanel(AId, ACaption, AArea);
  try
    // 도크 패널마다 새 Owner 라 이름이 겹치지 않는다.
    Result := LDockPanel.AddControl<TWorkbenchPanel>('wbp_' + ComponentSafeName(AId), '', alNone);
  except
    LDockPanel.Free;
    raise;
  end;

  Result.FDefaultArea := AArea;
  Result.FIconName := AIcon;
  Result.FPanelId := AId;
  Result.Caption := ACaption;

  AttachPanel(Result, LDockPanel);
end;

procedure TWorkbench.AdoptPanel(APanel: TWorkbenchPanel);
begin
  if not Assigned(APanel) then
  begin
    Exit;
  end;

  if csDesigning in ComponentState then
  begin
    RegisterDesignPanel(APanel);
    Exit;
  end;

  if Assigned(APanel.FDockPanel) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelRegistered, [APanel.PanelId]));
  end;

  CheckNewPanelId(APanel.PanelId);
  AttachPanel(APanel, NewDockPanel(APanel.PanelId, APanel.Caption, APanel.DefaultArea));
end;

procedure TWorkbench.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited;

  // 주의: 생성자의 크기 대입도 여기를 지난다 — 우리 폼 디자이너에서는 그때 이미 디자인 중이라, 자리들이 서기 전이면 건너뛴다.
  if Assigned(FDocumentArea) and (ComponentState * [csDesigning, csLoading, csDestroying] = [csDesigning]) then
  begin
    LayoutDesignPreview;
  end;
end;

procedure TWorkbench.ApplyGroups(const AGroups: TWorkbenchAreaIds);
begin
  // ① 판마다 소속을 맞추고 지금 자리(트리·띄운 창·자동 숨김)에서 거둔다. 둘 다 프로그램 경로라
  //   잠금·Movable 과 무관하다 — 잠근 채로 되돌려도 띄운 창이 남지 않는다.
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LTarget := FHosts[LArea].Docking;
    for var LId in AGroups[LArea] do
    begin
      var LFrom: TWorkbenchArea;
      if not AreaOf(LId, LFrom) then
      begin
        Continue;
      end;

      if LFrom = LArea then
      begin
        LTarget.UndockPanel(LId);
      end
      else
      begin
        FHosts[LFrom].Docking.MovePanelTo(LId, LTarget);
      end;
    end;
  end;

  // ② 영역마다 첫 판을 놓고 나머지를 같은 탭 줄에 붙인 뒤 첫 판을 활성으로 둔다.
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LIds := AGroups[LArea];
    if Length(LIds) = 0 then
    begin
      Continue;
    end;

    var LManager := FHosts[LArea].Docking;
    LManager.AddFirstPanel(LIds[0]);
    for var I := 1 to High(LIds) do
    begin
      DockByDefault(LManager, LIds[0], LIds[I]);
    end;

    LManager.ShowPanel(LIds[0]);
  end;
end;

function TWorkbench.AreaOf(const AId: string; out AArea: TWorkbenchArea): Boolean;
begin
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if Assigned(FHosts[LArea].Docking.FindPanel(AId)) then
    begin
      AArea := LArea;
      Exit(True);
    end;
  end;

  AArea := waLeft;
  Result := False;
end;

procedure TWorkbench.AttachPanel(APanel: TWorkbenchPanel; ADockPanel: TDockPanel);
begin
  APanel.FAllowedAreas := APanel.FAllowedAreas + [APanel.FDefaultArea];
  APanel.FWorkbench := Self;
  APanel.FDockPanel := ADockPanel;

  ADockPanel.Title := APanel.Caption;
  ADockPanel.IconName := APanel.FIconName;
  ADockPanel.Movable := APanel.FMovable;
  ADockPanel.ShowCloseButton := APanel.FClosable;
  APanel.ApplyAllowedAreas;

  ADockPanel.Content := APanel;
  ADockPanel.OnShownChanged := APanel.HandleDockShownChanged;
  FHosts[APanel.FDefaultArea].Docking.RegisterPanel(ADockPanel);
  FPanels.Add(APanel);

  // 주의: 폼이 소유한 판(.dfm·AdoptPanel)은 워크벤치보다 먼저 풀릴 수 있다 — 도크 패널은 Content 의 해제를
  //   통지받지 않으므로 우리가 받아 끊는다. 안 그러면 다음 배치가 해제된 판의 크기를 잡는다.
  if APanel.Owner <> ADockPanel then
  begin
    APanel.FreeNotification(Self);
  end;

  RegisterPanelCommand(APanel.FPanelId, APanel.Caption);
end;

function TWorkbench.AreaOfForTest(const AId: string): TWorkbenchArea;
begin
  if not AreaOf(AId, Result) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdUnknown, [AId]));
  end;
end;

procedure TWorkbench.BuildPanelMenu(AParent: TMenuItem);
begin
  if not Assigned(AParent) then
  begin
    Exit;
  end;

  EnsureCommands;

  for var LPanel in FPanels do
  begin
    AddCommandItem(AParent, WB_CMD_PANEL_PREFIX + LPanel.PanelId);
  end;

  AParent.AddSeparator;
  AddCommandItem(AParent, WB_CMD_HIDE_ALL);
  AParent.AddSeparator;
  AddCommandItem(AParent, WB_CMD_LAYOUT_LOCK);
  AddCommandItem(AParent, WB_CMD_LAYOUT_RESET);
end;

procedure TWorkbench.BeginLayoutUpdate;
begin
  Inc(FLayoutUpdateDepth);
end;

procedure TWorkbench.CheckNewPanelId(const AId: string);
begin
  if AId = '' then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdEmpty));
  end;

  if Assigned(FindPanel(AId)) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdDuplicate, [AId]));
  end;

  EnsureCommands;

  // 무엇이든 만들기 전에 묻는다 — 판을 다 지은 뒤 명령에서 막히면 반쯤 된 판이 남는다.
  if Assigned(FCommands.Get(WB_CMD_PANEL_PREFIX + AId)) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchCommandNameTaken, [WB_CMD_PANEL_PREFIX + AId]));
  end;
end;

procedure TWorkbench.CMControlChange(var AMessage: TCMControlChange);
begin
  inherited;

  // 읽는 중에 들어온 판은 Loaded 가 한꺼번에 거둔다. 여기는 디자이너의 붙여넣기·판 추가 verb·잘라내기 자리다.
  if not (csDesigning in ComponentState) or (csLoading in ComponentState) or
    not (AMessage.Control is TWorkbenchPanel) then
  begin
    Exit;
  end;

  var LPanel := TWorkbenchPanel(AMessage.Control);
  if AMessage.Inserting then
  begin
    RegisterDesignPanel(LPanel);
    // 새로 들어온 판을 앞에 낸다 — 붙이자마자 다른 판 뒤에 숨으면 붙었는지 알 수 없다.
    FDesignActive[LPanel.DefaultArea] := LPanel;
  end
  else
  begin
    LPanel.RemoveFreeNotification(Self);
    UnregisterPanel(LPanel);
  end;

  DesignPanelChanged;
end;

function TWorkbench.DesignActivePanel(AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  var LActive := FDesignActive[AArea];
  if Assigned(LActive) and (LActive.DefaultArea = AArea) and FPanels.Contains(LActive) then
  begin
    Exit(LActive);
  end;

  for var LPanel in FPanels do
  begin
    if LPanel.DefaultArea = AArea then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

function TWorkbench.DesignAreaRects(out ADocument: TRect): TWorkbenchAreaRects;
begin
  var LUsed: array[TWorkbenchArea] of Boolean;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    LUsed[LArea] := False;
  end;

  for var LPanel in FPanels do
  begin
    LUsed[LPanel.DefaultArea] := True;
  end;

  var LW := ClientWidth;
  var LH := ClientHeight;
  var LLeft := 0;
  var LRight := 0;
  var LBottom := 0;
  // 작은 디자인 폼에서도 문서 영역이 남게 가장자리마다 한도를 둔다.
  if LUsed[waLeft] then
  begin
    LLeft := Min(Sc(AREA_DEFAULT_EXTENTS[waLeft]), LW div 3);
  end;

  if LUsed[waRight] then
  begin
    LRight := Min(Sc(AREA_DEFAULT_EXTENTS[waRight]), LW div 3);
  end;

  if LUsed[waBottom] then
  begin
    LBottom := Min(Sc(AREA_DEFAULT_EXTENTS[waBottom]), LH div 2);
  end;

  Result[waLeft] := Rect(0, 0, LLeft, LH);
  Result[waRight] := Rect(LW - LRight, 0, LW, LH);
  Result[waBottom] := Rect(LLeft, LH - LBottom, LW - LRight, LH);
  ADocument := Rect(LLeft, 0, LW - LRight, LH - LBottom);
end;

function TWorkbench.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
  for var LPanel in FPanels do
  begin
    if DesignTabRect(LPanel).Contains(Point(AX, AY)) then
    begin
      Exit(LPanel);
    end;
  end;
end;

procedure TWorkbench.DesignItemClick(AItem: TPersistent);
begin
  if not (AItem is TWorkbenchPanel) then
  begin
    Exit;
  end;

  var LPanel := TWorkbenchPanel(AItem);
  FDesignActive[LPanel.DefaultArea] := LPanel;
  DesignPanelChanged;
end;

function TWorkbench.DesignItemRect(AItem: TPersistent): TRect;
begin
  if AItem is TWorkbenchPanel then
  begin
    Exit(DesignTabRect(TWorkbenchPanel(AItem)));
  end;

  Result := TRect.Empty;
end;

procedure TWorkbench.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  if not (AItem is TWorkbenchPanel) or not (ATarget is TWorkbenchPanel) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := TWorkbenchPanel(AItem);
  var LTo := TWorkbenchPanel(ATarget);
  // 다른 영역의 탭 위에 놓으면 그 영역으로 옮긴다 — 기본 영역을 고르는 가장 손쉬운 길이다.
  LFrom.DefaultArea := LTo.DefaultArea;
  FPanels.Move(FPanels.IndexOf(LFrom), FPanels.IndexOf(LTo));
  FDesignActive[LFrom.DefaultArea] := LFrom;

  DesignPanelChanged;
  DesignModified(Self);
  DesignSelect(Self, LFrom);
end;

procedure TWorkbench.DesignPanelChanged;
begin
  if not (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  LayoutDesignPreview;
  Invalidate;
end;

function TWorkbench.DesignTabRect(APanel: TWorkbenchPanel): TRect;
begin
  Result := TRect.Empty;
  var LDoc: TRect;
  var LStrip := DesignTabStrip(DesignAreaRects(LDoc)[APanel.DefaultArea]);
  if LStrip.IsEmpty then
  begin
    Exit;
  end;

  var LCount := 0;
  var LIndex := -1;
  for var LPanel in FPanels do
  begin
    if LPanel.DefaultArea <> APanel.DefaultArea then
    begin
      Continue;
    end;

    if LPanel = APanel then
    begin
      LIndex := LCount;
    end;

    Inc(LCount);
  end;

  if LIndex < 0 then
  begin
    Exit;
  end;

  var LTabW := LStrip.Width div LCount;
  Result := Rect(LStrip.Left + LIndex * LTabW, LStrip.Top, LStrip.Left + (LIndex + 1) * LTabW, LStrip.Bottom);
  if LIndex = LCount - 1 then
  begin
    Result.Right := LStrip.Right;
  end;
end;

function TWorkbench.DesignTabStrip(const AArea: TRect): TRect;
begin
  if AArea.IsEmpty then
  begin
    Exit(TRect.Empty);
  end;

  var LTabH := Min(Sc(DESIGN_TAB_HEIGHT), AArea.Height);
  // 실행 중과 같은 쪽에 둔다 — 위가 아니면 아래다(세로 탭 줄은 미리보기에서 아래로 그린다).
  if FTabPosition = tpTop then
  begin
    Result := Rect(AArea.Left, AArea.Top, AArea.Right, AArea.Top + LTabH);
  end
  else
  begin
    Result := Rect(AArea.Left, AArea.Bottom - LTabH, AArea.Right, AArea.Bottom);
  end;
end;

procedure TWorkbench.DockByDefault(AManager: TDockManager; const AAnchor, AId: string);
begin
  var LPanel := FindPanel(AId);
  if Assigned(LPanel) and LPanel.FStacked then
  begin
    AManager.DockPanel(AAnchor, daBottom, AId);
  end
  else
  begin
    AManager.DockPanel(AAnchor, daCenter, AId);
  end;
end;

procedure TWorkbench.DockUnknownPanels(const AKnown: TArray<string>);
begin
  for var LPanel in FPanels do
  begin
    var LId := LPanel.PanelId;
    if IndexText(LId, AKnown) >= 0 then
    begin
      Continue;
    end;

    // 저장본이 모르는 판은 바닥(ResetLayout)이 기본 영역 호스트에 두었고, LoadLayouts 는 저장본에
    //   적힌 판만 옮기므로 지금도 그 호스트에 있다. 트리에서만 빠졌다(「닫힘」).
    var LArea: TWorkbenchArea;
    if not AreaOf(LId, LArea) then
    begin
      Continue;
    end;

    var LManager := FHosts[LArea].Docking;
    if LManager.IsPanelVisible(LId) or LManager.IsHidden(LId) then
    begin
      Continue;
    end;

    var LAnchors := LManager.Layout.AllPanels;
    if Length(LAnchors) = 0 then
    begin
      LManager.AddFirstPanel(LId);
    end
    else
    begin
      DockByDefault(LManager, LAnchors[0], LId);
    end;
  end;
end;

procedure TWorkbench.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

procedure TWorkbench.DoLegacyLayout;
begin
  if Assigned(FOnLegacyLayout) then
  begin
    FOnLegacyLayout(Self);
  end;
end;

procedure TWorkbench.EndLayoutUpdate;
begin
  Dec(FLayoutUpdateDepth);
  if (FLayoutUpdateDepth = 0) and FLayoutChangePending then
  begin
    FLayoutChangePending := False;
    DoLayoutChanged;
  end;
end;

procedure TWorkbench.EnforceAllowedAreas;
begin
  // 저장본은 허용 영역이 생기기 전(또는 앱이 그 값을 바꾸기 전)에 만들어졌을 수 있다.
  //   LoadLayouts 는 프로그램 경로라 AllowedGroups 를 보지 않으므로 여기서 기본 영역으로 되돌린다.
  for var LPanel in FPanels do
  begin
    var LId := LPanel.PanelId;
    var LFrom: TWorkbenchArea;
    if not AreaOf(LId, LFrom) or (LFrom in LPanel.AllowedAreas) then
    begin
      Continue;
    end;

    var LSource := FHosts[LFrom].Docking;
    var LWasOpen := LSource.IsPanelVisible(LId) or LSource.IsHidden(LId);
    var LTarget := FHosts[LPanel.DefaultArea].Docking;
    LSource.MovePanelTo(LId, LTarget);

    // 닫혀 있던 판은 소속만 옮긴다 — 다시 열 때 기본 영역에서 열린다.
    if not LWasOpen then
    begin
      Continue;
    end;

    var LAnchors := LTarget.Layout.AllPanels;
    if Length(LAnchors) = 0 then
    begin
      LTarget.AddFirstPanel(LId);
    end
    else
    begin
      DockByDefault(LTarget, LAnchors[0], LId);
    end;
  end;
end;

procedure TWorkbench.EnsureCommands;
begin
  if Assigned(FCommands) then
  begin
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  if LForm is TCustomForm then
  begin
    FCommands := TCustomForm(LForm).Commands;
  end;

  if not Assigned(FCommands) then
  begin
    FCommands := TCommandManager.Instance;
  end;

  AddCommand(WB_CMD_HIDE_ALL, SRes(@SWorkbenchCmdHideAll),
    procedure
    begin
      HiddenAll := not HiddenAll;
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := HiddenAll;
    end);

  AddCommand(WB_CMD_LAYOUT_LOCK, SRes(@SWorkbenchCmdLayoutLock),
    procedure
    begin
      LayoutLocked := not LayoutLocked;
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := LayoutLocked;
    end);

  AddCommand(WB_CMD_LAYOUT_RESET, SRes(@SWorkbenchCmdLayoutReset),
    procedure
    begin
      ResetLayout;
    end,
    nil);
end;

procedure TWorkbench.FallBackToDefault(const AReason: string);
begin
  TLog.Instance.Warn(SRes(@SWorkbenchLayoutLoadFailed, [AReason]), WB_LOG_TAG);
  ResetLayout;
end;

function TWorkbench.FindPanel(const AId: string): TWorkbenchPanel;
begin
  for var LPanel in FPanels do
  begin
    if SameText(LPanel.PanelId, AId) then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

function TWorkbench.GetAreaExtent(AArea: TWorkbenchArea): Integer;
begin
  Result := FHosts[AArea].ExpandedExtent;
end;

function TWorkbench.GetAreaVisible(AArea: TWorkbenchArea): Boolean;
begin
  Result := FHosts[AArea].Visible;
end;

function TWorkbench.GetManagers: TArray<TDockManager>;
begin
  Result := [FHosts[waLeft].Docking, FHosts[waRight].Docking, FHosts[waBottom].Docking];
end;

procedure TWorkbench.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  for var LPanel in FPanels do
  begin
    if LPanel.Owner = Root then
    begin
      Proc(LPanel);
    end;
  end;

  for var I := 0 to ControlCount - 1 do
  begin
    var LControl := Controls[I];
    if (LControl.Owner = Root) and
      not ((LControl is TWorkbenchPanel) and FPanels.Contains(TWorkbenchPanel(LControl))) then
    begin
      Proc(LControl);
    end;
  end;
end;

function TWorkbench.GetPanel(AIndex: Integer): TWorkbenchPanel;
begin
  Result := FPanels[AIndex];
end;

function TWorkbench.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

procedure TWorkbench.HandleManagerLayoutChanged(ASender: TDockManager);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  NotifyLayoutChanged;
end;

procedure TWorkbench.HidePanel(const AId: string);
begin
  var LArea: TWorkbenchArea;
  if AreaOf(AId, LArea) then
  begin
    FHosts[LArea].Docking.UndockPanel(AId);
  end;
end;

function TWorkbench.HostForTest(AArea: TWorkbenchArea): TDockHost;
begin
  Result := FHosts[AArea];
end;

function TWorkbench.IsPanelOpenForTest(const AId: string): Boolean;
begin
  var LArea: TWorkbenchArea;
  if not AreaOf(AId, LArea) then
  begin
    Exit(False);
  end;

  var LManager := FHosts[LArea].Docking;
  Result := LManager.IsPanelVisible(AId) or LManager.IsHidden(AId);
end;

function TWorkbench.IsPanelShown(const AId: string): Boolean;
begin
  var LPanel := FindPanel(AId);
  Result := Assigned(LPanel) and Assigned(LPanel.DockPanel) and LPanel.DockPanel.Shown;
end;

procedure TWorkbench.LayoutDesignPreview;
begin
  if FDesignLayouting then
  begin
    Exit;
  end;

  FDesignLayouting := True;
  try
    var LDoc: TRect;
    var LRects := DesignAreaRects(LDoc);
    FCenter.BoundsRect := LDoc;

    for var LPanel in FPanels do
    begin
      var LArea := LRects[LPanel.DefaultArea];
      var LStrip := DesignTabStrip(LArea);
      var LBody := LArea;
      if FTabPosition = tpTop then
      begin
        LBody.Top := LStrip.Bottom;
      end
      else
      begin
        LBody.Bottom := LStrip.Top;
      end;

      if LPanel = DesignActivePanel(LPanel.DefaultArea) then
      begin
        LPanel.BoundsRect := LBody;
      end
      else
      begin
        // 주의: 감추지 않고 화면 밖으로 뺀다 — 디자이너는 Visible = False 인 컨트롤도 그리고, 크기를 0 으로
        //   줄이면 판 위 컨트롤의 앵커가 따라 줄어 .dfm 에 엉뚱한 크기가 실린다.
        LPanel.SetBounds(DESIGN_PARK, DESIGN_PARK, LBody.Width, LBody.Height);
      end;
    end;
  finally
    FDesignLayouting := False;
  end;
end;

procedure TWorkbench.Loaded;
begin
  inherited;

  var LFound: TArray<TWorkbenchPanel> := [];
  for var I := 0 to ControlCount - 1 do
  begin
    if (Controls[I] is TWorkbenchPanel) and not FPanels.Contains(TWorkbenchPanel(Controls[I])) then
    begin
      LFound := LFound + [TWorkbenchPanel(Controls[I])];
    end;
  end;

  if csDesigning in ComponentState then
  begin
    for var LPanel in LFound do
    begin
      RegisterDesignPanel(LPanel);
    end;

    DesignPanelChanged;
    Exit;
  end;

  if Length(LFound) = 0 then
  begin
    Exit;
  end;

  for var LPanel in LFound do
  begin
    AdoptPanel(LPanel);
  end;

  // 거둔 판을 기본 배치로 놓아 코드 없이도 보이게 한다. 주의: 통지는 내지 않는다 — OnLayoutChanged 에서
  //   저장하는 앱이 있으면 저장본이 기본 배치로 덮인다. 저장본은 앱이 LoadLayout 으로 얹는다.
  BeginLayoutUpdate;
  try
    ResetLayout;
  finally
    FLayoutChangePending := False;
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.LoadLayout;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  // 바닥 깔기·복원·영역 적용이 저마다 통지를 쏜다 — 앱이 그때마다 저장하지 않게 끝에 한 번만.
  BeginLayoutUpdate;
  try
    RestoreLayout;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.MovePanelForTest(const AId: string; AArea: TWorkbenchArea);
begin
  var LGroups: TWorkbenchAreaIds;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LManager := FHosts[LArea].Docking;
    for var I := 0 to LManager.PanelCount - 1 do
    begin
      var LId := LManager.Panels[I].PanelId;
      if not SameText(LId, AId) then
      begin
        LGroups[LArea] := LGroups[LArea] + [LId];
      end;
    end;
  end;

  LGroups[AArea] := LGroups[AArea] + [AId];

  BeginLayoutUpdate;
  try
    ApplyGroups(LGroups);
  finally
    EndLayoutUpdate;
  end;
end;

function TWorkbench.NewDockPanel(const AId, ACaption: string; AArea: TWorkbenchArea): TDockPanel;
begin
  var LHost := FHosts[AArea];

  // 도크 패널의 Parent 는 매니저가 배치할 때 정한다 — 그래서 AddControl 로 호스트에 얹지 않는다.
  Result := TDockPanel.Create(LHost);
  try
    Result.Name := UniqueChildName(LHost, 'dock_' + ComponentSafeName(AId));
    Result.PanelId := AId;
    Result.Title := ACaption;
  except
    Result.Free;
    raise;
  end;
end;

procedure TWorkbench.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent is TWorkbenchPanel) then
  begin
    UnregisterPanel(TWorkbenchPanel(AComponent));
  end;
end;

procedure TWorkbench.NotifyLayoutChanged;
begin
  if FLayoutUpdateDepth > 0 then
  begin
    FLayoutChangePending := True;
    Exit;
  end;

  DoLayoutChanged;
end;

procedure TWorkbench.Paint;
begin
  if not (csDesigning in ComponentState) then
  begin
    inherited;
    Exit;
  end;

  PaintDesignPreview;
end;

procedure TWorkbench.PaintDesignPreview;
begin
  var LCanvas := Canvas;
  LCanvas.Brush.Style := bsSolid;
  LCanvas.Brush.Color := Theme('bg.secondary');
  LCanvas.FillRect(ClientRect);
  LCanvas.Font := Font;

  var LDoc: TRect;
  var LRects := DesignAreaRects(LDoc);
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LStrip := DesignTabStrip(LRects[LArea]);
    if LStrip.IsEmpty then
    begin
      Continue;
    end;

    LCanvas.Brush.Color := Theme('tab.bar');
    LCanvas.FillRect(LStrip);

    var LActive := DesignActivePanel(LArea);
    for var LPanel in FPanels do
    begin
      if LPanel.DefaultArea <> LArea then
      begin
        Continue;
      end;

      var LTab := DesignTabRect(LPanel);
      if LPanel = LActive then
      begin
        LCanvas.Brush.Color := Theme('bg');
        LCanvas.FillRect(LTab);
        LCanvas.Font.Color := Theme('text');
      end
      else
      begin
        LCanvas.Font.Color := Theme('text.secondary');
      end;

      LCanvas.Pen.Color := Theme('border');
      LCanvas.MoveTo(LTab.Right - 1, LTab.Top);
      LCanvas.LineTo(LTab.Right - 1, LTab.Bottom);

      // 제목이 비었으면 ID 를 보인다 — 어느 판인지 알아볼 길이 그것뿐이다.
      var LText: string := LPanel.Caption;
      if LText = '' then
      begin
        LText := LPanel.PanelId;
      end;

      var LTextRect := LTab;
      LCanvas.Brush.Style := bsClear;
      LCanvas.TextRect(LTextRect, LText, [Vcl.Graphics.tfCenter, Vcl.Graphics.tfVerticalCenter,
        Vcl.Graphics.tfSingleLine, Vcl.Graphics.tfEndEllipsis]);
      LCanvas.Brush.Style := bsSolid;
    end;
  end;
end;

procedure TWorkbench.RecheckShown;
begin
  for var LPanel in FPanels do
  begin
    if Assigned(LPanel.DockPanel) then
    begin
      LPanel.DockPanel.CheckShown;
    end;
  end;
end;

procedure TWorkbench.RegisterDesignPanel(APanel: TWorkbenchPanel);
begin
  if FPanels.Contains(APanel) then
  begin
    Exit;
  end;

  APanel.FWorkbench := Self;
  APanel.FreeNotification(Self);
  FPanels.Add(APanel);
end;

procedure TWorkbench.RegisterPanelCommand(const AId, ACaption: string);
begin
  AddCommand(WB_CMD_PANEL_PREFIX + AId, ACaption,
    procedure
    begin
      TogglePanel(AId);
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := IsPanelShown(AId);

      // 판 제목이 바뀌면(언어 전환 등) 메뉴 캡션도 따라가게 명령이 판을 읽는다.
      var LPanel := FindPanel(AId);
      if Assigned(LPanel) then
      begin
        ACmd.Caption := LPanel.Caption;
      end;
    end);
end;

procedure TWorkbench.ResetLayout;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LGroups: TWorkbenchAreaIds;
  for var LPanel in FPanels do
  begin
    LGroups[LPanel.DefaultArea] := LGroups[LPanel.DefaultArea] + [LPanel.PanelId];
  end;

  BeginLayoutUpdate;
  try
    FHiddenAll := False;
    ApplyGroups(LGroups);

    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      AreaExtent[LArea] := AREA_DEFAULT_EXTENTS[LArea];
      AreaVisible[LArea] := AREA_DEFAULT_VISIBLE[LArea];
    end;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.RestoreLayout;
begin
  var LText := '';
  if FSettingsSection <> '' then
  begin
    LText := TAppConfig.Default.ReadString(FSettingsSection + '.' + WB_SETTINGS_KEY, '');
  end;

  if LText = '' then
  begin
    ResetLayout;
    DoLegacyLayout;
    // 곧바로 저장해 둔다 — 다음 기동부터는 저장본이 있어 옛 설정을 다시 옮기지 않는다.
    SaveLayout;
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(LText);
  if not Assigned(LRoot) then
  begin
    FallBackToDefault(SRes(@SDockLayoutsParseFailed));
    Exit;
  end;

  try
    try
      ResetLayout;

      // 주의: 잠금은 맨 끝에 건다 — 잠근 채로 되돌리면 띄운 판이 FloatPanel 에서 거절된다.
      SetLayoutLocked(False);
      TDockManager.LoadLayouts(GetManagers, LRoot.Str('dock'));

      var LKnown: TArray<string> := [];
      var LKnownArr := LRoot.PathArr('known');
      if Assigned(LKnownArr) then
      begin
        for var I := 0 to LKnownArr.Count - 1 do
        begin
          if LKnownArr.Types[I] = jdtString then
          begin
            LKnown := LKnown + [LKnownArr.S[I]];
          end;
        end;
      end;

      DockUnknownPanels(LKnown);
      EnforceAllowedAreas;

      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        var LItem := LRoot.PathObj('areas.' + LArea.ToString);
        if not Assigned(LItem) then
        begin
          Continue;
        end;

        var LExtent := LItem.Int('extent', AREA_DEFAULT_EXTENTS[LArea]);
        if LExtent > 0 then
        begin
          AreaExtent[LArea] := LExtent;
        end;

        AreaVisible[LArea] := LItem.Bool('visible', AREA_DEFAULT_VISIBLE[LArea]);
      end;

      LayoutLocked := LRoot.Bool('locked', False);
    except
      on E: EDockError do
      begin
        FallBackToDefault(E.Message);
      end;
      on E: EJsonException do
      begin
        FallBackToDefault(E.Message);
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TWorkbench.SaveLayout;
begin
  if FSettingsSection = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := WB_LAYOUT_VERSION;
    LRoot.B['locked'] := FLayoutLocked;

    var LAreas := LRoot.O['areas'];
    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      var LItem := LAreas.O[LArea.ToString];
      // 모두 숨긴 채 끝내도 다음 기동은 숨기기 전 배치로 연다 — 숨기기는 그 자리의 임시 상태다.
      if FHiddenAll then
      begin
        LItem.B['visible'] := FHiddenAreas[LArea];
      end
      else
      begin
        LItem.B['visible'] := AreaVisible[LArea];
      end;
      LItem.I['extent'] := AreaExtent[LArea];
    end;

    // 저장 당시 있던 판 목록 — 다음 복원에서 「앱 갱신으로 새로 생긴 판」을 가려내는 근거다.
    var LKnown := LRoot.A['known'];
    for var LPanel in FPanels do
    begin
      LKnown.Add(LPanel.PanelId);
    end;

    LRoot.S['dock'] := TDockManager.SaveLayouts(GetManagers);
    TAppConfig.Default.WriteString(FSettingsSection + '.' + WB_SETTINGS_KEY, LRoot.ToJSON);
  finally
    LRoot.Free;
  end;
end;

procedure TWorkbench.SetAreaExtent(AArea: TWorkbenchArea; AValue: Integer);
begin
  if FHosts[AArea].ExpandedExtent = AValue then
  begin
    Exit;
  end;

  FHosts[AArea].ExpandedExtent := AValue;
  NotifyLayoutChanged;
end;

procedure TWorkbench.SetAreaVisible(AArea: TWorkbenchArea; AValue: Boolean);
begin
  // 주의: 호스트의 Visible 이어야 한다 — 판의 보임 알림은 호스트의 CM_SHOWINGCHANGED 가 메운다.
  //   더 위 조상(워크벤치·가운데 기둥)을 감추면 판에 알림이 가지 않는다.
  if FHosts[AArea].Visible = AValue then
  begin
    Exit;
  end;

  // 숨긴 동안 앱이 영역 하나를 열면 숨기기는 끝난 것이다 — 체크가 「숨김」으로 남으면 메뉴가 거짓말을 한다.
  { 주의: 숨기기를 끝낼 때는 다른 영역도 숨기기 전대로 되돌린다 — 이 영역만 열면 나머지가 숨은 채 저장되어, 사용자가
    숨긴 적 없는 영역이 다음 기동에도 숨어 있었다. }
  if AValue and FHiddenAll then
  begin
    BeginLayoutUpdate;
    try
      SetHiddenAll(False);
      FHosts[AArea].Visible := True;
    finally
      EndLayoutUpdate;
    end;

    NotifyLayoutChanged;
    Exit;
  end;

  FHosts[AArea].Visible := AValue;
  NotifyLayoutChanged;
end;

procedure TWorkbench.SetHiddenAll(AValue: Boolean);
begin
  if FHiddenAll = AValue then
  begin
    Exit;
  end;

  BeginLayoutUpdate;
  try
    if AValue then
    begin
      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        FHiddenAreas[LArea] := AreaVisible[LArea];
        AreaVisible[LArea] := False;
      end;

      FHiddenAll := True;
    end
    else
    begin
      FHiddenAll := False;

      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        AreaVisible[LArea] := FHiddenAreas[LArea];
      end;
    end;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.SetLayoutLocked(AValue: Boolean);
begin
  if FLayoutLocked = AValue then
  begin
    Exit;
  end;

  FLayoutLocked := AValue;
  for var LManager in GetManagers do
  begin
    LManager.LayoutLocked := AValue;
  end;

  NotifyLayoutChanged;
end;

procedure TWorkbench.SetTabPosition(AValue: TTabPosition);
begin
  FTabPosition := AValue;
  for var LManager in GetManagers do
  begin
    LManager.TabPosition := AValue;
  end;
end;

function TWorkbench.GetAutoHideStrips(AArea: TWorkbenchArea): Boolean;
begin
  Result := not Assigned(FHosts[AArea]) or FHosts[AArea].Docking.ShowAutoHideStrips;
end;

procedure TWorkbench.SetAutoHideStrips(AArea: TWorkbenchArea; AValue: Boolean);
begin
  if Assigned(FHosts[AArea]) then
  begin
    FHosts[AArea].Docking.ShowAutoHideStrips := AValue;
  end;
end;

procedure TWorkbench.SetupHost(AHost: TDockHost; AEdge: TDockEdge; AArea: TWorkbenchArea);
begin
  AHost.DockEdge := AEdge;
  AHost.DockGroup := AArea.ToString;
  AHost.CollapseWhenEmpty := True;
  AHost.Docking.TabPosition := FTabPosition;
  AHost.Docking.OnLayoutChanged := HandleManagerLayoutChanged;
end;

procedure TWorkbench.ShowPanel(const AId: string);
begin
  var LArea: TWorkbenchArea;
  if not AreaOf(AId, LArea) then
  begin
    Exit;
  end;

  var LManager := FHosts[LArea].Docking;

  // 모두 숨긴 동안 판을 부르면 숨기기 전 배치로 먼저 되돌린다 — 그 판만 홀로 나오면 나머지를 하나씩 다시 켜야 한다.
  if FHiddenAll and not LManager.IsFloating(AId) then
  begin
    HiddenAll := False;
  end;

  // 띄운 판은 영역과 무관하게 보인다 — 그때 감춘 영역까지 펼치면 사람이 고른 배치가 풀린다.
  if not LManager.IsFloating(AId) and not AreaVisible[LArea] then
  begin
    AreaVisible[LArea] := True;
  end;

  LManager.ShowPanel(AId);
end;

function TWorkbench.RemovePanel(const AId: string): Boolean;
begin
  var LPanel := FindPanel(AId);
  Result := Assigned(LPanel);
  if not Result then
  begin
    Exit;
  end;

  var LId := LPanel.PanelId;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if Assigned(FHosts[LArea]) and Assigned(FHosts[LArea].Docking.FindPanel(LId)) then
    begin
      FHosts[LArea].Docking.UnregisterPanel(LId);
    end;
  end;

  // 목록에서 먼저 뺀다 — 판을 풀 때 오는 통지가 반쯤 걷힌 판을 다시 만지지 않게.
  UnregisterPanel(LPanel);
  LPanel.RemoveFreeNotification(Self);

  var LName := WB_CMD_PANEL_PREFIX + LId;
  if Assigned(FCommands) and TCommandManager.IsAlive(FCommands) then
  begin
    FCommands.Remove(LName);
  end;

  if Assigned(FCommandNames) then
  begin
    FCommandNames.Remove(LName);
  end;

  var LDockPanel := LPanel.FDockPanel;
  LPanel.FDockPanel := nil;
  if Assigned(LDockPanel) then
  begin
    LDockPanel.OnShownChanged := nil;
    LDockPanel.Content := nil;
  end;

  // 판은 도크 패널이 소유하거나(AddPanel) 폼이 소유한다(.dfm·AdoptPanel) — 어느 쪽이든 여기서 푼다.
  if not Assigned(LDockPanel) or (LPanel.Owner <> LDockPanel) then
  begin
    LPanel.Free;
  end;

  LDockPanel.Free;
  NotifyLayoutChanged;
end;

procedure TWorkbench.UnregisterPanel(APanel: TWorkbenchPanel);
begin
  if not Assigned(FPanels) or (FPanels.IndexOf(APanel) < 0) then
  begin
    Exit;
  end;

  FPanels.Remove(APanel);
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if FDesignActive[LArea] = APanel then
    begin
      FDesignActive[LArea] := nil;
    end;
  end;

  // 빈 도크 패널은 그대로 둔다(명령도) — 판이 풀리는 것은 대개 폼이 닫히는 길이고, 그때 도크 트리를 고치면
  //   통지가 해제 중인 앱 코드로 간다. 명령은 판을 찾지 못하면 아무 일도 하지 않는다.
  var LDockPanel := APanel.FDockPanel;
  if Assigned(LDockPanel) and not (csDestroying in LDockPanel.ComponentState) and (LDockPanel.Content = APanel) then
  begin
    LDockPanel.Content := nil;
  end;

  APanel.FWorkbench := nil;
end;

procedure TWorkbench.TogglePanel(const AId: string);
begin
  if IsPanelShown(AId) then
  begin
    HidePanel(AId);
  end
  else
  begin
    ShowPanel(AId);
  end;
end;

{$ENDREGION}

function TWorkbench.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

function TWorkbenchPanel.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

var
  WorkbenchResStrings: array[0..8] of TResStringItem;

initialization
  WorkbenchResStrings[0].Res := @SWorkbenchCmdHideAll; WorkbenchResStrings[0].Name := 'SWorkbenchCmdHideAll';
  WorkbenchResStrings[1].Res := @SWorkbenchCmdLayoutLock; WorkbenchResStrings[1].Name := 'SWorkbenchCmdLayoutLock';
  WorkbenchResStrings[2].Res := @SWorkbenchCmdLayoutReset; WorkbenchResStrings[2].Name := 'SWorkbenchCmdLayoutReset';
  WorkbenchResStrings[3].Res := @SWorkbenchPanelIdEmpty; WorkbenchResStrings[3].Name := 'SWorkbenchPanelIdEmpty';
  WorkbenchResStrings[4].Res := @SWorkbenchPanelIdDuplicate; WorkbenchResStrings[4].Name := 'SWorkbenchPanelIdDuplicate';
  WorkbenchResStrings[5].Res := @SWorkbenchPanelIdUnknown; WorkbenchResStrings[5].Name := 'SWorkbenchPanelIdUnknown';
  WorkbenchResStrings[6].Res := @SWorkbenchCommandNameTaken; WorkbenchResStrings[6].Name := 'SWorkbenchCommandNameTaken';
  WorkbenchResStrings[7].Res := @SWorkbenchLayoutLoadFailed; WorkbenchResStrings[7].Name := 'SWorkbenchLayoutLoadFailed';
  WorkbenchResStrings[8].Res := @SWorkbenchPanelRegistered; WorkbenchResStrings[8].Name := 'SWorkbenchPanelRegistered';
  RegisterLangStrings('Vcl.Workbench', WorkbenchResStrings);
  // 폼 필드가 없는 판(코드로 읽는 .dfm 조각)도 읽을 때 클래스를 찾게 둔다.
  RegisterClass(TWorkbenchPanel);

finalization
  UnregisterLangStrings(WorkbenchResStrings);

end.
