/// <summary>
///   D2D tab control (TTabControl): a single-class unit of tab header + single client area (replaces
///   TTabControl).
/// </summary>
unit Vcl.TabControl;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Bar,
  Vcl.Direct2D,
  Vcl.Items,
  Vcl.TabMessages,      { TCM_HITTEST }
  Vcl.TabStyleRenderer,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>When the user presses a tab's close glyph.</summary>
  /// <param name="ASender">Tab control.</param>
  /// <param name="AIndex">Tab asked to be closed (0-based).</param>
  /// <remarks>Warning: the control does not delete tabs itself: what to close and whether it may be closed is
  ///   known by the user (rules like the first tab cannot be closed). The handler calls <c>Tabs.Delete</c>.</remarks>
  TTabCloseEvent = procedure(ASender: TObject; AIndex: Integer) of object;
  /// <summary>A tab went to another place. <c>AFromIndex</c>: where it was, <c>AToIndex</c>: where it is now; the tabs
  ///   between moved by one, so a list of the application's follows with <c>Documents.Move(AFromIndex,
  ///   AToIndex)</c>.</summary>
  TTabMovedEvent = procedure(ASender: TObject; AFromIndex, AToIndex: Integer) of object;
  /// <summary>Delphi <c>Vcl.ComCtrls.TTabGetImageEvent</c>: ported code uses it by name (<c>OnGetImageIndex</c>,
/// value only stored).</summary>
  TTabGetImageEvent = procedure(Sender: TObject; TabIndex: Integer; var ImageIndex: Integer) of object;

  TCustomTabControl = class;

  /// <summary>The app draws one tab (<see cref="TCustomTabControl.OwnerDraw"/>): inside <c>Rect</c> of
/// <c>Control.Canvas</c>.</summary>
  TDrawTabEvent = procedure(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean) of object;

  /// <summary>One tab. Inherits caption, icon, color, enabled state and tag from <c>TItem</c>.</summary>
  /// <remarks>
  ///   Warning: the tab list is an item collection, not <c>TStrings</c>, so that icon, disabled state and
  ///   closability can be given per tab, and the workaround of using <c>TStrings.Objects[]</c> as tag storage
  ///   (<c>Tabs.AddObject</c>) is unnecessary. An object of the application (its document) goes in <c>Tag</c>
  ///   (<c>Tab.Tag := NativeInt(Document)</c>): it stays with the tab when the tab is moved. The tab does not free it.
  /// </remarks>
  TTabItem = class(TItem)
  private
    FCanClose: Boolean;
    FHint: string;
    FVisible: Boolean;
    procedure SetCanClose(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Whether this tab shows the close glyph. If <c>False</c>, this tab cannot be closed even when the
    ///   control's <see cref="TTabControl.ShowCloseButton"/> is on.</summary>
    /// <remarks>Warning: rules like "the first tab cannot be closed" can be expressed as data instead of
    ///   being blocked in an event.</remarks>
    property CanClose: Boolean read FCanClose write SetCanClose default True;
    /// <summary>Help shown while hovering over this tab. Not shown if empty.</summary>
    property Hint: string read FHint write FHint;
    /// <summary>Whether this tab is shown on the tab bar.</summary>
    /// <remarks>
    ///   Warning: a hidden tab takes no space: no blank cell remains.
    ///   Warning: indexes do not change. <c>Tabs[2]</c> is still the same tab even if the second tab is hidden, and
    ///   <see cref="TTabControl.TabIndex"/> is based on the whole too. To count or walk only visible ones use
    ///   <see cref="TTabControl.VisibleCount"/> and <see cref="TTabControl.VisibleTabs"/>.
    /// </remarks>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>List of tabs.</summary>
  TTabItems = class(TItems)
  private
    function  GetItem(AIndex: Integer): TTabItem;
  public
    /// <summary>Adds a tab.</summary>
    /// <param name="ACaption">Text to show on the tab.</param>
    /// <param name="AIconName">SVG icon name (a <c>SvgIcons</c> registered name). No icon if empty.</param>
    /// <returns>The added tab.</returns>
    function  Add(const ACaption: string; const AIconName: string = ''): TTabItem; reintroduce;
    /// <summary>The tab at that position (read-only).</summary>
    property  Items[AIndex: Integer]: TTabItem read GetItem; default;
  end;

  { The buttons of the tab row beside the tabs: scroll back, scroll on, add }
  TTabRowButton = (trbNone, trbBack, trbNext, trbAdd);

  { Where everything of the tab row is, in tab row coordinates. An empty rectangle: not there }
  TTabRow = record
    { by index; a hidden tab is empty, one scrolled away lies outside Area }
    Tabs: TArray<TRect>;
    { where the tabs are seen and pressed }
    Area: TRect;
    { the tabs need more room than Area: only Area is painted }
    Clipped: Boolean;
    Back, Next, Add: TRect;
    { how far the tabs can be scrolled }
    MaxScroll: Integer;
  end;

  /// <summary>
  ///   D2D tab control. Tab header + single client area (replaces TTabControl).
  /// </summary>
  /// <remarks>
  ///   It is also the ancestor of <c>TPageControl</c> (as in Delphi): <c>OnDrawTab</c> handlers read it as
  ///   <c>Control as TPageControl</c>. The tabs of a page control are its sheets, so <c>Tabs</c> here is always
  ///   empty, and it draws its own tab row.
  /// </remarks>
  TCustomTabControl = class(TBorderedControl, IAccessibleControl, ITabMessageTarget)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    { normal height (96DPI) }
    const TAB_HEIGHT = 28;
  private
    FCloseHoverIndex: Integer;
    FHoverIndex: Integer;
    FShowActiveAccent: Boolean;
    FShowCloseButton: Boolean;
    FShowFocusRect: Boolean;
    FTabHeight: Integer;
    FTabIndex: Integer;
    FTabPosition: TTabPosition;
    FTabStyle: TTabStyle;
    FTabs: TTabItems;
    FTabWidth: Integer;
    { Delphi compatibility: only stores the value (see the declaration comments) }
    FHotTrack: Boolean;
    FMultiLine: Boolean;
    FRaggedRight: Boolean;
    FScrollOpposite: Boolean;
    FOnGetImageIndex: TTabGetImageEvent;
    FOwnerDraw: Boolean;
    FOnDrawTab: TDrawTabEvent;

    FOnChange: TNotifyEvent;
    FOnChanging: TTabChangingEvent;
    FOnCloseTab: TTabCloseEvent;

    { what TTabControl publishes, off unless asked for. TPageControl has its own }
    FAddButtonEnabled: Boolean;
    FAllowTabDrag: Boolean;
    FAllowTabScroll: Boolean;
    FCloseOnMiddleClick: Boolean;
    FScrollAutoRepeat: Boolean;
    FScrollButtonMode: TTabScrollButtonMode;
    FShowAddButton: Boolean;
    FShowContextMenu: Boolean;
    FTabMaxWidth: Integer;
    FTabMinWidth: Integer;
    FOnAddTabClick: TNotifyEvent;
    FOnBeforeTabClose: TBeforeTabCloseEvent;
    FOnTabMoved: TTabMovedEvent;

    { how far the tabs are scrolled, and the room, width of all tabs and selected tab it was last set right for }
    FScroll: Integer;
    FScrolledRoom: Integer;
    FScrolledTotal: Integer;
    FScrolledIndex: Integer;
    FHotButton: TTabRowButton;
    FPressedButton: TTabRowButton;
    { the mouse was last seen outside the tab row, over the body: the wheel is not for the tabs }
    FPointerInBody: Boolean;
    { the running timer: a scroll button held down, or a tab held at an end of the row. -1 back, 1 on, 0 none }
    FRepeatDir: Integer;
    FRepeatBegun: Boolean;
    { the pressed tab (TCollectionItem.ID, -1 none), where it was taken and where the mouse is (tab row x) }
    FDragId: Integer;
    FDragging: Boolean;
    FDragStart: Integer;
    FDragGrab: Integer;
    FDragAt: Integer;
    FMovingTab: Boolean;
    FTabMenu: TPopupMenu;
    FMenuClose: TMenuItem;
    FMenuCloseOthers: TMenuItem;
    FMenuCloseRight: TMenuItem;
    FMenuCloseAll: TMenuItem;
    FMenuTabId: Integer;
    procedure SetAddButtonEnabled(AValue: Boolean);
    procedure SetAllowTabScroll(AValue: Boolean);
    procedure SetScrollButtonMode(AValue: TTabScrollButtonMode);
    procedure SetShowAddButton(AValue: Boolean);
    procedure SetTabMaxWidth(AValue: Integer);
    procedure SetTabMinWidth(AValue: Integer);

    { the width a tab needs for its whole caption and close glyph }
    function  FullTabWidth(AIndex: Integer): Integer;
    { the caption does not fit a tab this wide because of TabMinWidth or TabMaxWidth }
    function  CaptionCut(AIndex, AWidth: Integer): Boolean;
    { Lays the row out: the one source of every position. Brings the selected tab into view when the selection or the
      widths changed since the last time }
    function  TabRow: TTabRow;
    { AWidths (0: hidden) cut down evenly from the widest until they are ARoom together, none below TabMinWidth }
    procedure ShrinkTabs(var AWidths: TArray<Integer>; ARoom: Integer);
    function  RowButtonAt(const ABar: TPoint): TTabRowButton;
    procedure PaintRowButtons(ACanvas: TD2DCanvas; const ARow: TTabRow);
    { False when it was at that end }
    function  ScrollRow(ADelta: Integer): Boolean;
    procedure StartRepeat(ADirection: Integer);
    procedure StopRepeat;
    procedure ClearHover;
    procedure RowChanged;

    { -1 when the tab is gone }
    function  IndexOfTabId(AId: Integer): Integer;
    { the next visible tab in that direction, -1 none }
    function  VisibleNeighbour(AIndex, ADelta: Integer): Integer;
    procedure MoveItem(AFrom, ATo: Integer);
    { the place of the dragged tab: under the mouse, inside the row }
    function  DraggedRect(const ARow: TTabRow; AIndex: Integer): TRect;
    { the dragged tab changes places with the neighbours its middle has passed }
    procedure FollowDrag;
    procedure EndDrag;

    { asks OnBeforeTabClose, then tells OnCloseTab: every way to close a tab }
    procedure AskClose(AIndex: Integer);
    { from the last to the first, found again each time: the handler deletes tabs, or refuses }
    procedure AskCloseFrom(AFirst, AKeep: Integer);
    procedure AddPressed;

    function  GetTabMenu: TPopupMenu;
    function  GetContextTabIndex: Integer;
    procedure ShowTabMenu(AIndex: Integer; const AAt: TPoint);
    procedure TabMenuClick(ASender: TObject);
    { an item of the tab menu, when the menu has closed }
    procedure WMTabMenuAction(var AMessage: TMessage); message WM_USER + 210;
    procedure WMTimer(var AMessage: TWMTimer); message WM_TIMER;
    procedure SetShowCloseButton(AValue: Boolean);
    procedure SetShowActiveAccent(AValue: Boolean);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetTabHeight(AValue: Integer);
    procedure SetTabWidth(AValue: Integer);
    procedure SetOwnerDraw(AValue: Boolean);
    { the tabs the application draws, over the bar: with GDI, in the control's coordinates (not turned) }
    procedure PaintOwnerTabs;
    procedure CNDrawItem(var AMsg: TWMDrawItem); message CN_DRAWITEM;

    /// <summary>Whether this tab gets a close glyph (control setting and the tab's own permission).</summary>
    function  TabHasClose(AIndex: Integer): Boolean;
    /// <summary>Whether this tab can be selected (must be visible and enabled).</summary>
    function  IsSelectable(AIndex: Integer): Boolean;
    function  GetVisibleCount: Integer;
    function  GetVisibleTab(AIndex: Integer): TTabItem;
    /// <summary>Finds a visible, selectable tab from <c>AFrom</c> in direction <c>ADelta</c>.</summary>
    /// <returns>The found overall index. <c>AFrom</c> as is if none.</returns>
    function  NextSelectable(AFrom, ADelta: Integer): Integer;
    /// <summary>Side of the close glyph (device px).</summary>
    function  CloseBoxSize: Integer;
    /// <summary>Width of one tab (device px), counting text, margins and the close area, before <see cref="TabRow"/>
    ///   shrinks the tabs to the room.</summary>
    function  TabItemWidth(AIndex: Integer): Integer;
    /// <summary>Rectangle where the close glyph is drawn (tab row coordinates). Empty if closing is
/// off.</summary>
    function  CloseRect(AIndex: Integer): TRect;
    { the same for a tab that stands at ATab }
    function  CloseRectIn(AIndex: Integer; const ATab: TRect): TRect;
    /// <summary>Rectangle where the close glyph is pressed (tab row coordinates). Differs from
/// <see cref="CloseRect"/> only on a left band.</summary>
    /// <remarks>Warning: a left band draws each tab flipped in place (see TTabStyleRenderer.BarMatrix): the glyph at
    ///   the right end inside the tab appears at the left end in tab row coordinates. Hit testing must look there
    ///   too.</remarks>
    function  CloseHitRect(AIndex: Integer): TRect;
    /// <summary>Which tab's close glyph the coordinates (tab row) are over. -1 if none.</summary>
    function  CloseAt(AX, AY: Integer): Integer;

    /// <summary>Which tab the tab row coordinate x is over. -1 if none.</summary>
    function  TabAtX(AX: Integer): Integer;
    /// <summary>Whether the tab line is a vertical strip on the left or right.</summary>
    function  IsVerticalBar: Boolean;
    /// <summary>Length (px) along the tab row: <c>Width</c> if top or bottom, <c>Height</c> if a vertical
/// band.</summary>
    function  BarLength: Integer;
    /// <summary>Top edge of the tab row in tab row coordinates: <c>Height − height</c> if bottom, else 0.</summary>
    function  BarTop: Integer;
    /// <summary>Rectangle of one tab (tab row coordinates). Empty rectangle for a hidden tab.</summary>
    function  BarTabRect(AIndex: Integer): TRect;
    /// <summary>Whether a client point is inside the tab row band. If so, gives tab row coordinates in <paramref
/// name="ABar"/>.</summary>
    function  HitBar(AX, AY: Integer; out ABar: TPoint): Boolean;
    /// <summary>Draws the whole tab row in tab row coordinates. For a vertical band, <see cref="DoPaintD2D"/> calls it
/// with a transform applied.</summary>
    procedure PaintTabBar(ACanvas: TD2DCanvas);
    procedure SetTabIndex(AValue: Integer);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetTabStyle(AValue: TTabStyle);
    procedure SetTabs(AValue: TTabItems);
    procedure TabsChanged(Sender: TObject; AItem: TCollectionItem);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsTabsStored: Boolean;
  protected
    /// <summary>The tab at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Clicking a tab during design switches to it.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Moves between tabs with the left/right arrows, Home and End.</summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>Takes arrow keys directly instead of passing them to the dialog.</summary>
    function  WantKeyDlgCode: Word; override;
    { ---- Names of Delphi's TTabControl: ported code republishes them with <c>property X;</c> ---- }
    /// <summary>Fixed width of one tab (96DPI logical px). 0 (default) fits the text: Delphi's
/// <c>TabWidth</c>.</summary>
    property TabWidth: Integer read FTabWidth write SetTabWidth default 0;
    /// <summary>Value only stored: tabs are always highlighted under the mouse.</summary>
    property HotTrack: Boolean read FHotTrack write FHotTrack default False;
    /// <summary>Value only stored: the tab row is a single line.</summary>
    property MultiLine: Boolean read FMultiLine write FMultiLine default False;
    /// <summary>Value only stored: a setting for multi-line tabs.</summary>
    property RaggedRight: Boolean read FRaggedRight write FRaggedRight default False;
    property ScrollOpposite: Boolean read FScrollOpposite write FScrollOpposite default False;
    /// <summary>Value only stored: the tab picture is decided by the item's <c>IconName</c>, not asked through this
/// event.</summary>
    property OnGetImageIndex: TTabGetImageEvent read FOnGetImageIndex write FOnGetImageIndex;

    /// <summary>The app draws tabs. <see cref="OnDrawTab"/> is called per tab.</summary>
    /// <remarks>Warning: the tab text and close button are all the app's job. Even when the tab row is vertical, text
    /// is not rotated for you (as in Delphi).</remarks>
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;
    property OnDrawTab: TDrawTabEvent read FOnDrawTab write FOnDrawTab;
    /// <summary>The user wants to select another tab: by default it asks <see cref="OnChanging"/>. False does not
/// move.</summary>
    function  CanChange: Boolean; virtual;
    /// <summary>The tab changed: by default it calls <see cref="OnChange"/>.</summary>
    procedure Change; virtual;
    /// <summary>Draws one tab. By default calls <see cref="OnDrawTab"/>, and without it only paints the
/// background.</summary>
    procedure DrawTab(TabIndex: Integer; const Rect: TRect; Active: Boolean); virtual;
    /// <summary>Puts an app-drawn tab on the screen frame: through <c>CN_DRAWITEM</c> to <see
/// cref="DrawTab"/>.</summary>
    procedure DrawOwnerTab(AIndex: Integer; const ARect: TRect; AActive, AEnabled: Boolean);

    /// <summary>Intercepted to redraw the focus indicator.</summary>
    procedure DoEnter; override;
    /// <summary>Intercepted to erase the focus indicator.</summary>
    procedure DoExit; override;
    // IAccessibleControl: UIA tab list (Selection FragmentRoot + tab item fragments).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    procedure AdjustClientRect(var Rect: TRect); override;
    /// <summary>
    ///   Tab bar height converted to the current DPI (device px).
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="TabHeight"/> is a logical value at 96DPI. Using it as device px makes the tab bar
    ///   thin at scales other than 100% and also misaligns the area reserved for child controls.
    ///   Every use of the height goes through this function: looking at one place keeps rendering, layout and clicks
    ///   consistent.
    /// </remarks>
    function  EffectiveTabHeight: Integer; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    procedure CancelPointerTracking; override;
    /// <summary>Tooltip: hooks the <see cref="TTabItem.Hint"/> of the tab under the mouse to that tab's rectangle.
/// The control's own if none.</summary>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    { TCM_HITTEST, when no message method of a derived class took it }
    function StandsFor: TCommonControlKind; override;
    procedure DefaultHandler(var AMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Client coordinate rectangle of the given tab (tab header area basis). Empty if out of range.</summary>
    function  TabRect(AIndex: Integer): TRect; virtual;
    /// <summary>The tab at that point. -1 if none (TCM_HITTEST).</summary>
    function  TabAtPos(AX, AY: Integer): Integer; virtual;
    /// <summary>Selects a tab as if the user pressed it: <c>OnChanging</c> can block it and <c>OnChange</c> is
/// called.</summary>
    procedure ChooseTab(AIndex: Integer);
    /// <summary>Index of the next (previous) tab after the active one. Disabled tabs are skipped. -1 if none.</summary>
    /// <param name="AWraps">Continues from one end to the other.</param>
    function  NextTabIndex(AGoForward: Boolean; AWraps: Boolean = False): Integer;

  protected

    { Warning: declare Tabs before TabIndex. TabIndex is clamped to the tab count, so streamed before the tabs
      are filled it is always cut.
      Alphabetical order (TabHeight → TabIndex → TabStyle → Tabs) is wrong. }
    /// <summary>
    ///   Tab title list. One line is one tab.
    /// </summary>
    /// <remarks>
    ///   Warning: this control draws only the tab headers: to have a different screen per tab use
    ///   <c>TPageControl</c>.
    /// </remarks>
    property Tabs: TTabItems read FTabs write SetTabs stored IsTabsStored;
    /// <summary>Tab bar height (96DPI logical px, default 28). 0 means the default height (same as Delphi). Actual
/// rendering converts to the current DPI.</summary>
    property TabHeight: Integer read FTabHeight write SetTabHeight default TAB_HEIGHT;
    /// <summary>Selected tab index (0-based). -1 if there is no tab.</summary>
    property TabIndex: Integer read FTabIndex write SetTabIndex default -1;
    /// <summary>Which edge the tab row is on (default top). The same values as
/// <c>TPageControl.TabPosition</c>.</summary>
    /// <remarks>
    ///   Warning: left and right draw the top tab row rotated as is: left by −90 degrees (text bottom to top),
    ///   right by +90 (text top to bottom). Tabs run from top to bottom, and the keyboard accepts ↑↓ too.
    ///   The child control area (<c>AdjustClientRect</c>) also yields that edge.
    /// </remarks>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;
    /// <summary>
    ///   Tab shape. Uses the same style set as <c>Vcl.PageControl</c>
    ///   (tab shape the same as Vcl.PageControl). Default <c>tsLine</c>.
    /// </summary>
    property TabStyle: TTabStyle read FTabStyle write SetTabStyle default tsLine;
    /// <summary>Whether to draw the accent line of the selected tab, on its side next to the page. Default True.</summary>
    /// <remarks>Even off, the selected tab keeps its background and text color. The same as
    ///   <c>TPageControl.ShowActiveAccent</c>.</remarks>
    property ShowActiveAccent: Boolean read FShowActiveAccent write SetShowActiveAccent default True;

    /// <summary>Whether to draw a dotted border on the selected tab when this control has focus. Default
/// <c>False</c>.</summary>
    /// <remarks>
    ///   Warning: even when off, tabs can be moved with the keyboard: this property decides only the
    ///   drawing. Left/right arrows, Home/End and UIA exposure are unchanged.
    ///   <para>It is off by default because the active tab already has an accent mark and the dotted line over it
    ///   looks messy. Turn it on for keyboard-only screens or places where accessibility must be emphasized.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect
      write SetShowFocusRect default False;

    /// <summary>Occurs after the tab changes. <see cref="TabIndex"/> already holds the new value.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary><c>Just before</c> the user moves to another tab (mouse, keyboard, accessibility). Block with
/// <c>AAllowChange := False</c>.</summary>
    /// <remarks>The old tab is still selected: a good place to validate input. Does not fire when moving by code (same as
    /// Delphi).</remarks>
    property OnChanging: TTabChangingEvent read FOnChanging write FOnChanging;

  end;

  /// <summary>A row of tabs; the pages are the application's (<c>OnChange</c>).</summary>
  /// <remarks>
  ///   In a <c>TTitleBar</c> it takes the room between the icon and the window buttons with <c>Align = alClient</c>, and
  ///   where there is no tab or button the window is dragged:
  ///   <code>
  ///   TitleBar: TTitleBar {
  ///     Tabs: TTabControl {
  ///       Align = alClient
  ///       AlignWithMargins = true
  ///       Margins.Left = 0
  ///       Margins.Top = 6
  ///       Margins.Right = 0
  ///       Margins.Bottom = 0
  ///       TabStyle = tsRounded
  ///       TabHeight = 34
  ///       TabMinWidth = 90
  ///       TabMaxWidth = 220
  ///       AllowTabScroll = true
  ///       AllowTabDrag = true
  ///       ShowAddButton = true
  ///       ShowCloseButton = true
  ///       ShowContextMenu = true
  ///       ShowActiveAccent = false
  ///     }
  ///   }
  ///   </code>
  ///   CSS that joins the selected tab with what is below (the line under the row has the row's color). The bar's height
  ///   is CSS too; the tabs stand at its bottom when <c>TabHeight</c> and the top margin make it up:
  ///   <code>
  ///   TitleBar { height: 40px; background-color: var(--control-hover); }
  ///   TabControl::bar, TabControl::tab { background-color: var(--control-hover); border-color: var(--control-hover); }
  ///   TabControl::tab:selected { background-color: var(--face); border-color: var(--face); }
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTabControl = class(TCustomTabControl)
  public
    /// <summary>Number of currently visible (<c>Visible</c>) tabs.</summary>
    /// <remarks>Warning: <c>Tabs.Count</c> counts hidden ones too. This is how many are on screen.</remarks>
    property VisibleCount: Integer read GetVisibleCount;
    /// <summary>Walks only visible tabs. <c>AIndex</c> is the position among the visible ones.</summary>
    /// <param name="AIndex">0 to <see cref="VisibleCount"/>-1.</param>
    /// <returns>That tab. <c>nil</c> if out of range.</returns>
    /// <remarks>
    ///   Warning: the numbering differs from <c>Tabs[i]</c>. Hiding an earlier tab makes the same tab
    ///   <c>Tabs[2]</c> and <c>VisibleTabs[1]</c>. <see cref="TabIndex"/> is always based on <c>Tabs</c>, so do not
    ///   mix the two.
    /// </remarks>
    property VisibleTabs[AIndex: Integer]: TTabItem read GetVisibleTab;
    { the room beside the tabs and the buttons of the row }
    function  CaptionAt(X, Y: Single): Boolean; override;
    /// <summary>Moves a tab to another place and raises <see cref="OnTabMoved"/>. Does nothing when an index is out of
    ///   range. The selected tab stays selected (<see cref="TabIndex"/> follows it, without <see cref="OnChange"/>).
    /// </summary>
    procedure MoveTab(AFromIndex, AToIndex: Integer);
    /// <summary>Asks <see cref="OnBeforeTabClose"/>, then raises <see cref="OnCloseTab"/>, as the close glyph does.
    ///   Nothing for a tab whose <c>CanClose</c> is False.</summary>
    /// <remarks>Unlike TPageControl.CloseTab: the control does not delete the tab, the handler does.</remarks>
    procedure CloseTab(AIndex: Integer);
    /// <summary><see cref="CloseTab"/> for every tab but one, from the last. A refused tab stays, the others go on.</summary>
    procedure CloseOtherTabs(AKeepIndex: Integer);
    /// <summary><see cref="CloseTab"/> for the tabs after one, from the last.</summary>
    procedure CloseTabsToRight(AFromIndex: Integer);
    /// <summary><see cref="CloseTab"/> for every tab, from the last.</summary>
    procedure CloseAllTabs;
    /// <summary>Whether tabs are hidden at the left (<see cref="AllowTabScroll"/>).</summary>
    function  CanScrollLeft: Boolean;
    /// <summary>Whether tabs are hidden at the right (<see cref="AllowTabScroll"/>).</summary>
    function  CanScrollRight: Boolean;
    /// <summary>Scrolls the tabs one step, as the ‹ button. Nothing at the end.</summary>
    procedure ScrollTabsLeft;
    /// <summary>Scrolls the tabs one step, as the › button. Nothing at the end.</summary>
    procedure ScrollTabsRight;
    /// <summary>The menu of <see cref="ShowContextMenu"/>, made on first use. The application adds items of its own here
    ///   once; the tab it was opened for is <see cref="ContextTabIndex"/>. The control frees it.</summary>
    property TabMenu: TPopupMenu read GetTabMenu;
    /// <summary>The tab <see cref="TabMenu"/> was last opened for. -1 when there is none or it is gone.</summary>
    property ContextTabIndex: Integer read GetContextTabIndex;
  published
    { Order matters: Tabs comes before TabIndex (see the comment of TCustomTabControl). }
    property Tabs;
    property TabHeight;
    property TabWidth;
    property TabIndex;
    property TabPosition;
    property TabStyle;
    property ShowActiveAccent;
    /// <summary>Draws a close (×) glyph on the right of each tab (off by default).</summary>
    /// <remarks>
    ///   Warning: turning it on widens tabs by the glyph: width, drawing and hit testing all see the same
    ///   computation, so they do not misalign at other scales.
    ///
    ///   Warning: the control does not delete tabs. Pressing only raises <see cref="OnCloseTab"/>, and what to
    ///   close and how is decided by the user, because this control knows only the tab header and not what the
    ///   tab means.
    /// </remarks>
    property ShowCloseButton: Boolean read FShowCloseButton
      write SetShowCloseButton default False;
    property ShowFocusRect;
    property OnChange;
    property OnChanging;
    /// <summary>Occurs when a tab is to be closed: by its close glyph, the tab menu, a middle click or
    ///   <see cref="CloseTab"/>. The handler deletes the tab (<c>Tabs.Delete(AIndex)</c>).</summary>
    /// <remarks>Warning: after a delete <see cref="TabIndex"/> keeps its number, not its tab. Deleting a tab before the
    ///   selected one, set <c>TabIndex</c> one lower.</remarks>
    property OnCloseTab: TTabCloseEvent read FOnCloseTab write FOnCloseTab;
    /// <summary>Asks before each <see cref="OnCloseTab"/>, whichever way the tab is closed. <c>AAllow := False</c> keeps
    ///   the tab.</summary>
    property OnBeforeTabClose: TBeforeTabCloseEvent read FOnBeforeTabClose write FOnBeforeTabClose;
    /// <summary>The middle mouse button closes a tab that shows a close glyph (off by default).</summary>
    property CloseOnMiddleClick: Boolean read FCloseOnMiddleClick write FCloseOnMiddleClick default False;
    /// <summary>A tab can be dragged to another place in the row (off by default). Each place it passes raises
    ///   <see cref="OnTabMoved"/>.</summary>
    property AllowTabDrag: Boolean read FAllowTabDrag write FAllowTabDrag default False;
    /// <summary>Occurs after a tab was moved, by the mouse or <see cref="MoveTab"/>; <see cref="TabIndex"/> already
    ///   follows. A drag over several tabs raises it once for each.</summary>
    /// <remarks>Warning: do not add or delete tabs here, a drag may be going on.</remarks>
    property OnTabMoved: TTabMovedEvent read FOnTabMoved write FOnTabMoved;
    /// <summary>Scrolls the tabs when they need more room than there is: with the ‹ › buttons
    ///   (<see cref="ScrollButtonMode"/>) and the mouse wheel. A newly selected tab is brought into view. Off by default:
    ///   what does not fit is cut off.</summary>
    property AllowTabScroll: Boolean read FAllowTabScroll write SetAllowTabScroll default False;
    /// <summary>When the ‹ › buttons of <see cref="AllowTabScroll"/> are shown: <c>tsbAuto</c> (default) in the directions
    ///   that can be scrolled, <c>tsbAlways</c> both with the other dimmed, <c>tsbNever</c> none (the wheel
    ///   scrolls).</summary>
    /// <remarks>Unlike TPageControl.ScrollButtonMode: with <c>tsbAuto</c> each button keeps its place when the other goes,
    ///   so that repeated clicks stay on the same button.</remarks>
    property ScrollButtonMode: TTabScrollButtonMode read FScrollButtonMode write SetScrollButtonMode default tsbAuto;
    /// <summary>A scroll button held down goes on scrolling (on by default).</summary>
    property ScrollAutoRepeat: Boolean read FScrollAutoRepeat write FScrollAutoRepeat default True;
    /// <summary>The least width of a tab (96DPI logical px). Tabs that need more room than there is shrink down to it, the
    ///   widest first; then <see cref="AllowTabScroll"/> scrolls. 0 (default): tabs do not shrink.</summary>
    /// <remarks>Unlike TPageControl.TabMinWidth, which only widens short tabs, it also lets tabs shrink. With
    ///   <see cref="TabWidth"/> set all tabs have that width until they shrink together.</remarks>
    property TabMinWidth: Integer read FTabMinWidth write SetTabMinWidth default 0;
    /// <summary>The most a tab takes for a long caption (96DPI logical px); the caption then ends in an ellipsis and is
    ///   shown whole as the tab's hint. 0 (default): no limit. Not used with <see cref="TabWidth"/>.</summary>
    property TabMaxWidth: Integer read FTabMaxWidth write SetTabMaxWidth default 0;
    /// <summary>Shows a + button after the last tab, which raises <see cref="OnAddTabClick"/> (off by default).</summary>
    property ShowAddButton: Boolean read FShowAddButton write SetShowAddButton default False;
    /// <summary>Whether the + button can be pressed; otherwise it is dimmed.</summary>
    property AddButtonEnabled: Boolean read FAddButtonEnabled write SetAddButtonEnabled default True;
    /// <summary>Occurs when the + button is pressed. The handler adds the tab.</summary>
    property OnAddTabClick: TNotifyEvent read FOnAddTabClick write FOnAddTabClick;
    /// <summary>A right click on a tab, or the menu key, opens a menu: close, close others, close those to the right, close
    ///   all (off by default). Each asks <see cref="OnBeforeTabClose"/> and raises <see cref="OnCloseTab"/>.</summary>
    /// <remarks>Beside the tabs <c>PopupMenu</c> opens as before. More items: <see cref="TabMenu"/>.</remarks>
    property ShowContextMenu: Boolean read FShowContextMenu write FShowContextMenu default False;
    property OwnerDraw;
    property OnDrawTab;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  System.Math,
  Winapi.Windows,   { MulDiv — DPI 환산 }
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

const
  TC_TAB_PAD   = 12;
  TC_TAB_GAP   = 2;
  /// <summary>닫기 글리프가 차지할 정사각 한 변(96DPI 논리 px).</summary>
  TC_CLOSE_BOX = 14;
  /// <summary>글자와 닫기 글리프 사이 간격(96DPI 논리 px).</summary>
  TC_CLOSE_GAP = 4;
  { the buttons of the row, as TPageControl's (96DPI) }
  TC_BTN_DIAM = 20;
  TC_BTN_GAP = 6;
  TC_ADD_GAP = 4;
  TC_ADD_ROOM = TC_BTN_DIAM + TC_ADD_GAP;
  TC_SCROLL_ROOM = 2 * (TC_BTN_DIAM + TC_BTN_GAP);
  TC_SCROLL_STEP = 80;
  TC_DRAG_THRESHOLD = 5;
  { ms: a scroll button held down }
  TC_REPEAT_DELAY = 350;
  TC_REPEAT_INTERVAL = 70;
  TC_REPEAT_TIMER = 4201;
  { the add button among the UIA elements; the tabs have their index }
  TC_UIA_ADD = 200000;
  { WMTabMenuAction }
  TC_MENU_CLOSE = 0;
  TC_MENU_OTHERS = 1;
  TC_MENU_RIGHT = 2;
  TC_MENU_ALL = 3;

{$REGION 'TTabItem'}

constructor TTabItem.Create(ACollection: TCollection);
begin
  inherited;

  FCanClose := True;
  FVisible := True;
end;

procedure TTabItem.Assign(ASource: TPersistent);
begin
  inherited;

  if ASource is TTabItem then
  begin
    FCanClose := TTabItem(ASource).FCanClose;
    FHint := TTabItem(ASource).FHint;
    FVisible := TTabItem(ASource).FVisible;
    Changed(False);
  end;
end;

procedure TTabItem.SetCanClose(AValue: Boolean);
begin
  if FCanClose = AValue then
  begin
    Exit;
  end;

  FCanClose := AValue;
  { 닫기 글리프가 붙고 떨어지면 탭 폭이 달라진다 — 뒤 탭들이 밀린다. }
  Changed(False);
end;

procedure TTabItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TTabItems'}

function TTabItems.Add(const ACaption: string; const AIconName: string): TTabItem;
begin
  Result := TTabItem(inherited Add(ACaption, AIconName));
end;

function TTabItems.GetItem(AIndex: Integer): TTabItem;
begin
  Result := TTabItem(inherited Items[AIndex]);
end;

{$ENDREGION}

function TCustomTabControl.IsTabsStored: Boolean;
begin
  Result := Tabs.Count > 0;
end;

function TCustomTabControl.CloseBoxSize: Integer;
begin
  Result := MulDiv(TC_CLOSE_BOX, CurrentPPI, 96);
end;

function TCustomTabControl.TabItemWidth(AIndex: Integer): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  { 고정 폭(델파이 TabWidth) — 0 이면 글자에 맞춘다 }
  if FTabWidth > 0 then
  begin
    Exit(MulDiv(FTabWidth, CurrentPPI, 96));
  end;

  Result := FullTabWidth(AIndex);
  if FTabMaxWidth > 0 then
    Result := Min(Result, Sc(FTabMaxWidth));
  if FTabMinWidth > 0 then
    Result := Max(Result, Sc(FTabMinWidth));
end;

function TCustomTabControl.FullTabWidth(AIndex: Integer): Integer;
begin
  Result := MeasureTextWidth(FTabs[AIndex].Caption) + MulDiv(TC_TAB_PAD, CurrentPPI, 96) * 2;

  if TabHasClose(AIndex) then
  begin
    Inc(Result, MulDiv(TC_CLOSE_GAP, CurrentPPI, 96) + CloseBoxSize);
  end;
end;

function TCustomTabControl.CaptionCut(AIndex, AWidth: Integer): Boolean;
begin
  Result := ((FTabMinWidth > 0) or (FTabMaxWidth > 0)) and (FullTabWidth(AIndex) > AWidth);
end;

procedure TCustomTabControl.ShrinkTabs(var AWidths: TArray<Integer>; ARoom: Integer);

  function CutTo(ACap: Integer): Integer;
  begin
    Result := 0;
    for var I := 0 to High(AWidths) do
      Inc(Result, Min(AWidths[I], ACap));
  end;

begin
  { the largest cap with which they fit, or the least width }
  var Low := Sc(FTabMinWidth);
  var High := Low;
  for var I := 0 to System.High(AWidths) do
    High := Max(High, AWidths[I]);
  while Low < High do
  begin
    var Cap := (Low + High + 1) div 2;
    if CutTo(Cap) <= ARoom then
      Low := Cap
    else
      High := Cap - 1;
  end;

  { the pixels that do not divide go to the first ones }
  var Spare := Max(0, ARoom - CutTo(Low));
  for var I := 0 to System.High(AWidths) do
    if AWidths[I] > Low then
    begin
      AWidths[I] := Low + Min(Spare, 1);
      Spare := Max(0, Spare - 1);
    end;
end;

function TCustomTabControl.TabRow: TTabRow;
begin
  Result := Default(TTabRow);
  var Top := BarTop;
  var Bottom := Top + EffectiveTabHeight;
  var Gap := MulDiv(TC_TAB_GAP, CurrentPPI, 96);

  { a hidden tab takes neither width nor gap }
  var Widths: TArray<Integer>;
  SetLength(Widths, FTabs.Count);
  var Gaps := -Gap;
  var Total := 0;
  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I].Visible then
    begin
      Widths[I] := TabItemWidth(I);
      Inc(Total, Widths[I]);
      Inc(Gaps, Gap);
    end;
  Gaps := Max(0, Gaps);

  var Room := BarLength;
  if FShowAddButton then
    Dec(Room, Sc(TC_ADD_ROOM));
  var Buttons := FAllowTabScroll and (FScrollButtonMode = tsbAlways);
  if Buttons then
    Dec(Room, Sc(TC_SCROLL_ROOM));
  if (FTabMinWidth > 0) and (Total + Gaps > Room) then
  begin
    ShrinkTabs(Widths, Room - Gaps);
    Total := 0;
    for var I := 0 to High(Widths) do
      Inc(Total, Widths[I]);
  end;
  Inc(Total, Gaps);
  if FAllowTabScroll and not Buttons and (FScrollButtonMode = tsbAuto) and (Total > Room) then
  begin
    Buttons := True;
    Dec(Room, Sc(TC_SCROLL_ROOM));
  end;
  Room := Max(0, Room);
  if FAllowTabScroll then
    Result.MaxScroll := Max(0, Total - Room);

  Result.Clipped := (FAllowTabScroll or FShowAddButton) and (Total > Room);
  Result.Area := Rect(0, Top, if Result.Clipped then Room else Max(BarLength, Total), Bottom);

  { the selected tab is brought into view when it or the widths changed, not when the user scrolled away from it }
  if (FScrolledRoom <> Room) or (FScrolledTotal <> Total) or (FScrolledIndex <> FTabIndex) then
  begin
    FScrolledRoom := Room;
    FScrolledTotal := Total;
    FScrolledIndex := FTabIndex;
    if (FTabIndex >= 0) and (FTabIndex < FTabs.Count) and FTabs[FTabIndex].Visible then
    begin
      var Left := 0;
      for var I := 0 to FTabIndex - 1 do
        if FTabs[I].Visible then
          Inc(Left, Widths[I] + Gap);
      FScroll := Min(Left, Max(FScroll, Left + Widths[FTabIndex] - Room));
    end;
  end;
  FScroll := EnsureRange(FScroll, 0, Result.MaxScroll);

  SetLength(Result.Tabs, FTabs.Count);
  var X := -FScroll;
  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I].Visible then
    begin
      Result.Tabs[I] := Rect(X, Top, X + Widths[I], Bottom);
      Inc(X, Widths[I] + Gap);
    end;

  var ButtonTop := Top + (Bottom - Top - Sc(TC_BTN_DIAM)) div 2;
  if FShowAddButton then
  begin
    Result.Add := Bounds(Min(Total - FScroll + Sc(TC_ADD_GAP), Room + Sc(TC_ADD_GAP) div 2), ButtonTop,
      Sc(TC_BTN_DIAM), Sc(TC_BTN_DIAM));
  end;
  if Buttons then
  begin
    var Left := BarLength - Sc(TC_SCROLL_ROOM) + Sc(TC_BTN_GAP) div 2;
    Result.Back := Bounds(Left, ButtonTop, Sc(TC_BTN_DIAM), Sc(TC_BTN_DIAM));
    Result.Next := Bounds(Left + Sc(TC_BTN_DIAM + TC_BTN_GAP), ButtonTop, Sc(TC_BTN_DIAM), Sc(TC_BTN_DIAM));
    if FScrollButtonMode = tsbAuto then
    begin
      if FScroll = 0 then
        Result.Back := TRect.Empty;
      if FScroll = Result.MaxScroll then
        Result.Next := TRect.Empty;
    end;
  end;
end;

function TCustomTabControl.RowButtonAt(const ABar: TPoint): TTabRowButton;

  { pressed a little beside it too, up to halfway to its neighbour }
  function Hit(ARect: TRect): Boolean;
  begin
    if ARect.IsEmpty then
      Exit(False);
    ARect.Inflate(Sc(TC_BTN_GAP) div 2, Sc(TC_BTN_GAP) div 2);
    Result := ARect.Contains(ABar);
  end;

begin
  Result := trbNone;
  if not (FShowAddButton or FAllowTabScroll) then
    Exit;
  var Row := TabRow;
  if Hit(Row.Add) then
    Result := trbAdd
  else if Hit(Row.Back) then
    Result := trbBack
  else if Hit(Row.Next) then
    Result := trbNext;
end;

function TCustomTabControl.ScrollRow(ADelta: Integer): Boolean;
begin
  var Row := TabRow;
  var Before := FScroll;
  FScroll := EnsureRange(FScroll + ADelta, 0, Row.MaxScroll);

  { the selected tab may be scrolled away, but not left half in view: on in the same direction (as TPageControl) }
  if (FTabIndex >= 0) and (FTabIndex <= High(Row.Tabs)) and not Row.Tabs[FTabIndex].IsEmpty then
  begin
    var Left := Row.Tabs[FTabIndex].Left + Before;
    var Right := Row.Tabs[FTabIndex].Right + Before;
    var Room := Row.Area.Width;
    var CutLeft := (Left < FScroll) and (Right > FScroll);
    var CutRight := (Left < FScroll + Room) and (Right > FScroll + Room);
    if CutLeft and (ADelta > 0) then
      FScroll := Right
    else if CutRight and (ADelta > 0) then
      FScroll := Right - Room
    else if CutRight then
      FScroll := Left - Room
    else if CutLeft then
      FScroll := Left;
    FScroll := EnsureRange(FScroll, 0, Row.MaxScroll);
  end;

  Result := FScroll <> Before;
  if Result then
  begin
    { the tab under the mouse is another one now: known with its next move }
    ClearHover;
    Invalidate;
  end;
end;

procedure TCustomTabControl.StartRepeat(ADirection: Integer);
begin
  if FRepeatDir = ADirection then
    Exit;
  FRepeatDir := ADirection;
  FRepeatBegun := False;
  SetTimer(Handle, TC_REPEAT_TIMER, TC_REPEAT_DELAY, nil);
end;

procedure TCustomTabControl.StopRepeat;
begin
  if FRepeatDir = 0 then
    Exit;
  KillTimer(Handle, TC_REPEAT_TIMER);
  FRepeatDir := 0;
end;

procedure TCustomTabControl.WMTimer(var AMessage: TWMTimer);
begin
  if AMessage.TimerID <> TC_REPEAT_TIMER then
  begin
    inherited;
    Exit;
  end;

  { one that was already in the queue }
  if FRepeatDir = 0 then
    Exit;
  if not FRepeatBegun then
  begin
    FRepeatBegun := True;
    SetTimer(Handle, TC_REPEAT_TIMER, TC_REPEAT_INTERVAL, nil);
  end;

  if FDragging then
  begin
    HoldForEvent;
    try
      FollowDrag;
    finally
      EventDone;
    end;
  end
  else if not ScrollRow(FRepeatDir * Sc(TC_SCROLL_STEP)) then
    StopRepeat;
end;

procedure TCustomTabControl.ClearHover;
begin
  FCloseHoverIndex := -1;
  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
  end;
end;

procedure TCustomTabControl.RowChanged;
begin
  ClearHover;
  Invalidate;
end;

procedure TCustomTabControl.SetAddButtonEnabled(AValue: Boolean);
begin
  if FAddButtonEnabled = AValue then
    Exit;
  FAddButtonEnabled := AValue;
  Invalidate;
end;

procedure TCustomTabControl.SetAllowTabScroll(AValue: Boolean);
begin
  if FAllowTabScroll = AValue then
    Exit;
  FAllowTabScroll := AValue;
  { the selected tab is looked for again }
  FScrolledIndex := -2;
  RowChanged;
end;

procedure TCustomTabControl.SetScrollButtonMode(AValue: TTabScrollButtonMode);
begin
  if FScrollButtonMode = AValue then
    Exit;
  FScrollButtonMode := AValue;
  RowChanged;
end;

procedure TCustomTabControl.SetShowAddButton(AValue: Boolean);
begin
  if FShowAddButton = AValue then
    Exit;
  FShowAddButton := AValue;
  RowChanged;
end;

procedure TCustomTabControl.SetTabMaxWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabMaxWidth = AValue then
    Exit;
  FTabMaxWidth := AValue;
  RowChanged;
end;

procedure TCustomTabControl.SetTabMinWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabMinWidth = AValue then
    Exit;
  FTabMinWidth := AValue;
  RowChanged;
end;

function TCustomTabControl.IndexOfTabId(AId: Integer): Integer;
begin
  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I].ID = AId then
      Exit(I);
  Result := -1;
end;

function TCustomTabControl.VisibleNeighbour(AIndex, ADelta: Integer): Integer;
begin
  Result := AIndex + ADelta;
  while (Result >= 0) and (Result < FTabs.Count) do
  begin
    if FTabs[Result].Visible then
      Exit;
    Inc(Result, ADelta);
  end;
  Result := -1;
end;

procedure TCustomTabControl.MoveItem(AFrom, ATo: Integer);
begin
  if (AFrom < 0) or (AFrom >= FTabs.Count) or (ATo < 0) or (ATo >= FTabs.Count) or (AFrom = ATo) then
    Exit;

  var Selected: TTabItem := nil;
  if (FTabIndex >= 0) and (FTabIndex < FTabs.Count) then
    Selected := FTabs[FTabIndex];
  { TabsChanged would take the tab that is at TabIndex meanwhile for the selected one }
  FMovingTab := True;
  try
    FTabs[AFrom].Index := ATo;
    if Assigned(Selected) then
      FTabIndex := Selected.Index;
  finally
    FMovingTab := False;
  end;
  RowChanged;
  if Assigned(FOnTabMoved) then
    FOnTabMoved(Self, AFrom, ATo);
end;

function TCustomTabControl.DraggedRect(const ARow: TTabRow; AIndex: Integer): TRect;
begin
  Result := ARow.Tabs[AIndex];
  var Last := Min(ARow.Area.Right, BarLength) - Result.Width;
  Result.Offset(Max(ARow.Area.Left, Min(FDragAt - FDragGrab, Last)) - Result.Left, 0);
end;

procedure TCustomTabControl.FollowDrag;
begin
  while FDragging do
  begin
    var Index := IndexOfTabId(FDragId);
    if Index < 0 then
    begin
      EndDrag;
      Exit;
    end;

    { the middle of the tab as the mouse holds it, also beyond the end of the row }
    var Row := TabRow;
    var Middle := FDragAt - FDragGrab + Row.Tabs[Index].Width div 2;
    var Before := VisibleNeighbour(Index, -1);
    var After := VisibleNeighbour(Index, 1);
    var Scrolled := FScroll;
    if (Before >= 0) and (Middle < Row.Tabs[Before].CenterPoint.X) then
      MoveItem(Index, Before)
    else if (After >= 0) and (Middle > Row.Tabs[After].CenterPoint.X) then
      MoveItem(Index, After)
    else
      Exit;

    if FreedInEvent then
      Exit;
    { the row scrolled to keep it in view: the next place comes with the timer, not all at once }
    TabRow;
    if FScroll <> Scrolled then
      Exit;
  end;
end;

procedure TCustomTabControl.EndDrag;
begin
  StopRepeat;
  FDragId := -1;
  if FDragging then
  begin
    FDragging := False;
    { all of it in view where it was let go }
    FScrolledIndex := -2;
    Invalidate;
  end;
end;

procedure TCustomTabControl.CancelPointerTracking;
begin
  inherited;
  EndDrag;
  if FPressedButton <> trbNone then
  begin
    FPressedButton := trbNone;
    Invalidate;
  end;
end;

procedure TCustomTabControl.AskClose(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) or not FTabs[AIndex].CanClose then
    Exit;

  { a handler may free the control }
  HoldForEvent;
  try
    if Assigned(FOnBeforeTabClose) then
    begin
      var Id := FTabs[AIndex].ID;
      var Allow := True;
      FOnBeforeTabClose(Self, AIndex, Allow);
      if not Allow or FreedInEvent then
        Exit;
      { a question shown there may have let other tabs come and go }
      AIndex := IndexOfTabId(Id);
      if AIndex < 0 then
        Exit;
    end;
    if Assigned(FOnCloseTab) then
      FOnCloseTab(Self, AIndex);
  finally
    EventDone;
  end;
end;

procedure TCustomTabControl.AskCloseFrom(AFirst, AKeep: Integer);
begin
  var Ids: TArray<Integer>;
  for var I := FTabs.Count - 1 downto AFirst do
    if I <> AKeep then
      Ids := Ids + [FTabs[I].ID];

  HoldForEvent;
  try
    for var I := 0 to High(Ids) do
    begin
      AskClose(IndexOfTabId(Ids[I]));
      if FreedInEvent then
        Exit;
    end;
  finally
    EventDone;
  end;
end;

procedure TCustomTabControl.AddPressed;
begin
  if FAddButtonEnabled and Assigned(FOnAddTabClick) then
    FOnAddTabClick(Self);
end;

function TCustomTabControl.GetTabMenu: TPopupMenu;
begin
  if FTabMenu = nil then
  begin
    FTabMenu := TPopupMenu.Create(nil);
    FMenuClose := FTabMenu.AddItem('', TabMenuClick, '', 'close');
    FMenuCloseOthers := FTabMenu.AddItem('', TabMenuClick, '', 'tab-close-others');
    FMenuCloseRight := FTabMenu.AddItem('', TabMenuClick, '', 'tab-close-right');
    FTabMenu.AddSeparator;
    FMenuCloseAll := FTabMenu.AddItem('', TabMenuClick, '', 'close-all');
  end;
  { the language may have changed since }
  FMenuClose.Caption := SLangDef('tab.close', '닫기');
  FMenuCloseOthers.Caption := SLangDef('tab.close_others', '다른 탭 닫기');
  FMenuCloseRight.Caption := SLangDef('tab.close_right', '오른쪽 탭 닫기');
  FMenuCloseAll.Caption := SLangDef('tab.close_all', '모두 닫기');
  Result := FTabMenu;
end;

function TCustomTabControl.GetContextTabIndex: Integer;
begin
  Result := IndexOfTabId(FMenuTabId);
end;

procedure TCustomTabControl.ShowTabMenu(AIndex: Integer; const AAt: TPoint);
begin
  var Menu := GetTabMenu;
  FMenuTabId := FTabs[AIndex].ID;
  FMenuClose.Enabled := FTabs[AIndex].CanClose;
  FMenuCloseOthers.Enabled := False;
  FMenuCloseRight.Enabled := False;
  for var I := 0 to FTabs.Count - 1 do
    if (I <> AIndex) and FTabs[I].CanClose then
    begin
      FMenuCloseOthers.Enabled := True;
      if I > AIndex then
        FMenuCloseRight.Enabled := True;
    end;
  FMenuCloseAll.Enabled := FMenuClose.Enabled or FMenuCloseOthers.Enabled;

  var Place := ClientToScreen(AAt);
  Menu.Popup(Place.X, Place.Y);
end;

procedure TCustomTabControl.TabMenuClick(ASender: TObject);
begin
  var Action := TC_MENU_CLOSE;
  if ASender = FMenuCloseOthers then
    Action := TC_MENU_OTHERS
  else if ASender = FMenuCloseRight then
    Action := TC_MENU_RIGHT
  else if ASender = FMenuCloseAll then
    Action := TC_MENU_ALL;
  { a question of OnBeforeTabClose comes when the menu is gone }
  PostMessage(Handle, WM_USER + 210, Action, FMenuTabId);
end;

procedure TCustomTabControl.WMTabMenuAction(var AMessage: TMessage);
begin
  if AMessage.WParam = TC_MENU_ALL then
  begin
    AskCloseFrom(0, -1);
    Exit;
  end;

  var Index := IndexOfTabId(AMessage.LParam);
  if Index < 0 then
    Exit;
  case AMessage.WParam of
    TC_MENU_CLOSE: AskClose(Index);
    TC_MENU_OTHERS: AskCloseFrom(0, Index);
    TC_MENU_RIGHT: AskCloseFrom(Index + 1, -1);
  end;
end;

procedure TCustomTabControl.SetTabWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabWidth <> AValue then
  begin
    FTabWidth := AValue;
    Invalidate;
  end;
end;

function TCustomTabControl.TabHasClose(AIndex: Integer): Boolean;
begin
  Result := FShowCloseButton and (AIndex >= 0) and (AIndex < FTabs.Count)
    and FTabs[AIndex].CanClose;
end;

function TCustomTabControl.CloseRect(AIndex: Integer): TRect;
begin
  Result := CloseRectIn(AIndex, BarTabRect(AIndex));
end;

function TCustomTabControl.CloseRectIn(AIndex: Integer; const ATab: TRect): TRect;
begin
  Result := TRect.Empty;
  if not TabHasClose(AIndex) then
  begin
    Exit;
  end;

  if ATab.IsEmpty then
  begin
    Exit;
  end;

  { 탭 오른쪽 안쪽에 정사각으로 세로 가운데. 주의: 그리기도 판정도 <b>이 한 함수</b>를 본다 —
    자리를 두 번 계산하면 눌러도 안 닫히거나 엉뚱한 곳에서 닫힌다. }
  var LBox := CloseBoxSize;
  var LRight := ATab.Right - MulDiv(TC_TAB_PAD, CurrentPPI, 96) div 2;
  var LTop := ATab.Top + (ATab.Height - LBox) div 2;

  Result := Rect(LRight - LBox, LTop, LRight, LTop + LBox);
end;

function TCustomTabControl.CloseAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  if not FShowCloseButton then
  begin
    Exit;
  end;

  var LIdx := TabAtX(AX);
  if LIdx < 0 then
  begin
    Exit;
  end;

  if CloseHitRect(LIdx).Contains(Point(AX, AY)) then
  begin
    Result := LIdx;
  end;
end;

function TCustomTabControl.CloseHitRect(AIndex: Integer): TRect;
begin
  Result := CloseRect(AIndex);
  if (FTabPosition <> tpLeft) or Result.IsEmpty then
  begin
    Exit;
  end;

  var LTab := BarTabRect(AIndex);
  var LSum := LTab.Left + LTab.Right;
  Result := Rect(LSum - Result.Right, Result.Top, LSum - Result.Left, Result.Bottom);
end;

function TCustomTabControl.IsVerticalBar: Boolean;
begin
  Result := FTabPosition in [tpLeft, tpRight];
end;

function TCustomTabControl.BarLength: Integer;
begin
  if IsVerticalBar then
  begin
    Result := Height;
  end
  else
  begin
    Result := Width;
  end;
end;

function TCustomTabControl.BarTop: Integer;
begin
  Result := 0;
  if FTabPosition = tpBottom then
  begin
    Result := Height - EffectiveTabHeight;
  end;
end;

function TCustomTabControl.HitBar(AX, AY: Integer; out ABar: TPoint): Boolean;
begin
  ABar := TTabStyleRenderer.ClientToBar(FTabPosition, Width, TPoint.Create(AX, AY));

  { 주의: 위쪽은 y < 높이 만 본다 — 끌다가 위로 벗어난 좌표도 탭 줄로 친다. }
  if FTabPosition = tpTop then
  begin
    Result := ABar.Y < EffectiveTabHeight;
  end
  else
  begin
    Result := (ABar.Y >= BarTop) and (ABar.Y < BarTop + EffectiveTabHeight);
  end;
end;

procedure TCustomTabControl.SetTabPosition(AValue: TTabPosition);
begin
  if FTabPosition = AValue then
  begin
    Exit;
  end;

  FTabPosition := AValue;
  { 탭 줄이 다른 변으로 가면 자식 자리도 바뀐다. }
  Realign;
  Invalidate;
end;

procedure TCustomTabControl.SetShowActiveAccent(AValue: Boolean);
begin
  if FShowActiveAccent = AValue then
    Exit;
  FShowActiveAccent := AValue;
  Invalidate;
end;

procedure TCustomTabControl.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect = AValue then
  begin
    Exit;
  end;

  FShowFocusRect := AValue;
  Invalidate;
end;

procedure TCustomTabControl.SetShowCloseButton(AValue: Boolean);
begin
  if FShowCloseButton <> AValue then
  begin
    FShowCloseButton := AValue;
    { 탭 폭이 달라지므로 다시 그린다. }
    Invalidate;
  end;
end;

{$REGION 'TTabControl'}

procedure TCustomTabControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 주의: FTabHeight 는 <b>물리 픽셀</b>로 보관하므로 배율이 바뀌면 여기서 다시 잡아야 한다.
    안 하면 글자만 커지고 줄은 그대로여서 위아래가 잘린다 — 모니터 DPI 뿐 아니라
    앱 줌(ScaleBy)도 이 경로로 오므로 둘 다 여기서 처리된다.
    주의: 개발자가 지정한 값도 비율을 지켜 따라간다(상수로 되돌리지 않는다). }
  FTabHeight := MulDiv(FTabHeight, M, D);

  inherited;
end;

procedure TCustomTabControl.SetTabHeight(AValue: Integer);
begin
  if AValue <= 0 then
  begin
    AValue := TAB_HEIGHT;
  end;

  if FTabHeight <> AValue then
  begin
    FTabHeight := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

function TCustomTabControl.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TCustomTabControl.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];

  { 주의: 탭은 키보드로 갈 수 있어야 한다 — 켜지 않으면 마우스로만 바꿀 수 있고,
    스크린리더 사용자에게는 이 컨트롤이 없는 것과 같다. }
  TabStop := True;

  FTabs := TTabItems.Create(Self, TTabItem);
  FTabs.OnChange := TabsChanged;
  FTabIndex := -1;
  FTabPosition := tpTop;
  FTabHeight := TAB_HEIGHT;
  FShowActiveAccent := True;
  FTabStyle := tsLine;   { Vcl.PageControl 기본과 동일 — 리뷰 236 }
  FHoverIndex := -1;
  FCloseHoverIndex := -1;
  FAddButtonEnabled := True;
  FScrollAutoRepeat := True;
  FScrollButtonMode := tsbAuto;
  FScrolledIndex := -2;
  FDragId := -1;
  FMenuTabId := -1;
  Width := 300;
  Height := 200;
end;

destructor TCustomTabControl.Destroy;
begin
  FTabMenu.Free;
  FTabs.Free;

  inherited;
end;

function TCustomTabControl.EffectiveTabHeight: Integer;
begin
  Result := MulDiv(FTabHeight, CurrentPPI, 96);
end;

procedure TCustomTabControl.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  case FTabPosition of
    tpBottom:
      begin
        Dec(Rect.Bottom, EffectiveTabHeight);
      end;

    tpLeft:
      begin
        Inc(Rect.Left, EffectiveTabHeight);
      end;

    tpRight:
      begin
        Dec(Rect.Right, EffectiveTabHeight);
      end;
  else
    begin
      Inc(Rect.Top, EffectiveTabHeight);
    end;
  end;
end;

procedure TCustomTabControl.SetTabStyle(AValue: TTabStyle);
begin
  if FTabStyle = AValue then
  begin
    Exit;
  end;

  FTabStyle := AValue;
  Invalidate;
end;

{ the user's own change of tab: OnChanging may refuse it }
procedure TCustomTabControl.ChooseTab(AIndex: Integer);
begin
  if AIndex = FTabIndex then
    Exit;

  if CanChange then
    TabIndex := AIndex;
end;

function TCustomTabControl.CanChange: Boolean;
begin
  Result := True;
  if Assigned(FOnChanging) then
    FOnChanging(Self, Result);
end;

procedure TCustomTabControl.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCustomTabControl.SetTabIndex(AValue: Integer);
begin
  if AValue >= FTabs.Count then
    AValue := FTabs.Count - 1;

  if AValue < -1 then
    AValue := -1;

  { 주의: 숨었거나 꺼진 탭은 고를 수 없다 — 그대로 두면 선택 표시가 화면 어디에도 없어
    "눌렀는데 아무 일도 안 일어난" 것처럼 보인다. 가장 가까운 고를 수 있는 탭으로
    옮기고, 없으면 선택을 바꾸지 않는다. }
  if (AValue >= 0) and not IsSelectable(AValue) then
  begin
    var LNext := NextSelectable(AValue, 1);
    if LNext = AValue then
    begin
      LNext := NextSelectable(AValue, -1);
    end;

    if LNext = AValue then
    begin
      Exit;
    end;

    AValue := LNext;
  end;

  if FTabIndex <> AValue then
  begin
    FTabIndex := AValue;
    Invalidate;
    Change;
  end;
end;

procedure TCustomTabControl.SetTabs(AValue: TTabItems);
begin
  FTabs.Assign(AValue);
end;

procedure TCustomTabControl.TabsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  if FMovingTab then
    Exit;

  if FTabIndex >= FTabs.Count then
  begin
    FTabIndex := FTabs.Count - 1;
  end;

  { 주의: 고를 수 없게 된 탭이 선택돼 있으면 옮겨 준다 — 숨기거나 꺼 놓은 탭이
    선택된 채로 남으면 화면에 선택 표시가 <b>어디에도 없다</b>. }
  if (FTabIndex >= 0) and not IsSelectable(FTabIndex) then
  begin
    var LNext := NextSelectable(FTabIndex, 1);
    if LNext = FTabIndex then
    begin
      LNext := NextSelectable(FTabIndex, -1);
    end;

    if LNext <> FTabIndex then
    begin
      FTabIndex := LNext;
    end;
  end;

  Invalidate;
end;

function TCustomTabControl.IsSelectable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FTabs.Count)
    and FTabs[AIndex].Visible and FTabs[AIndex].Enabled;
end;

function TCustomTabControl.NextTabIndex(AGoForward, AWraps: Boolean): Integer;
begin
  var LStep := if AGoForward then 1 else -1;
  Result := NextSelectable(FTabIndex, LStep);
  if (Result = FTabIndex) and AWraps then
    Result := NextSelectable(if AGoForward then -1 else FTabs.Count, LStep);
  if (Result = FTabIndex) or (Result < 0) or (Result >= FTabs.Count) then
    Result := -1;
end;

function TCustomTabControl.NextSelectable(AFrom, ADelta: Integer): Integer;
begin
  Result := AFrom;

  var LIdx := AFrom + ADelta;
  while (LIdx >= 0) and (LIdx < FTabs.Count) do
  begin
    if IsSelectable(LIdx) then
    begin
      Exit(LIdx);
    end;

    Inc(LIdx, ADelta);
  end;
end;

function TCustomTabControl.GetVisibleCount: Integer;
begin
  Result := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomTabControl.GetVisibleTab(AIndex: Integer): TTabItem;
begin
  Result := nil;
  if AIndex < 0 then
  begin
    Exit;
  end;

  var LSeen := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if not FTabs[I].Visible then
    begin
      Continue;
    end;

    if LSeen = AIndex then
    begin
      Exit(FTabs[I]);
    end;

    Inc(LSeen);
  end;
end;

function TCustomTabControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LBar: TPoint;
  if not HitBar(AX, AY, LBar) then
  begin
    Exit;
  end;

  var LIdx := TabAtX(LBar.X);
  if (LIdx >= 0) and (LIdx < FTabs.Count) then
  begin
    Result := FTabs[LIdx];
  end;
end;

procedure TCustomTabControl.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := TCollectionItem(AItem).Index;
  if LIdx <> FTabIndex then
  begin
    TabIndex := LIdx;
    DesignModified(Self);
  end;
end;

function TCustomTabControl.TabAtX(AX: Integer): Integer;
begin
  Result := -1;

  { 주의: 자리 계산은 TabRect 하나만 한다 — 여기와 Paint 가 각자 누적하면 숨김·닫기버튼처럼
    폭에 영향을 주는 것이 생길 때마다 어긋난다. }
  var LRow := TabRow;
  if (AX < LRow.Area.Left) or (AX >= LRow.Area.Right) then
    Exit;

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LRect := LRow.Tabs[I];
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    if (AX >= LRect.Left) and (AX < LRect.Right) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TCustomTabControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 전체 배경 — 컨테이너(미지정 시 기존 Theme('bg') 폴백 = 회귀 0) }
  var LCtrlBg: TColor;
  if ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LCtrlBg) then
  begin
    ACanvas.Clear(LCtrlBg);
  end;

  { 주의: 세로 띠는 위쪽 탭 줄을 그대로 그리고 변환으로 돌려 얹는다 — TPageControl·자동 숨김 띠와 같은
    방식이다. 배치·판정도 같은 탭 줄 좌표(BarTabRect·HitBar)라 보이는 곳과 눌리는 곳이 갈리지 않는다. }
  var LRotated := IsVerticalBar;
  if LRotated then
  begin
    ACanvas.PushTransform(TTabStyleRenderer.BarMatrix(FTabPosition, Width));
  end;

  try
    PaintTabBar(ACanvas);
  finally
    if LRotated then
    begin
      ACanvas.PopTransform;
    end;
  end;

  if FOwnerDraw then
  begin
    PaintOwnerTabs;
  end;

  DrawBorder;
  DrawBorderEdges;
end;

procedure TCustomTabControl.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw <> AValue then
  begin
    FOwnerDraw := AValue;
    Invalidate;
  end;
end;

procedure TCustomTabControl.PaintOwnerTabs;
begin
  var Row := TabRow;
  if Row.Clipped then
    D2D.PushClip(TTabStyleRenderer.BarRectToClient(FTabPosition, Width, Row.Area));
  try
    for var I := 0 to FTabs.Count - 1 do
      if Row.Tabs[I].IntersectsWith(Row.Area) then
        DrawOwnerTab(I, TTabStyleRenderer.BarRectToClient(FTabPosition, Width, Row.Tabs[I]), I = FTabIndex,
          FTabs[I].Enabled);
  finally
    if Row.Clipped then
      D2D.PopClip;
  end;
end;

procedure TCustomTabControl.DrawOwnerTab(AIndex: Integer; const ARect: TRect; AActive, AEnabled: Boolean);
begin
  if ARect.IsEmpty then
    Exit;

  var Item := Default(TDrawItemStruct);
  Item.CtlType := ODT_TAB;
  Item.itemID := AIndex;
  Item.itemAction := ODA_DRAWENTIRE;
  Item.rcItem := ARect;
  if AActive then
    Item.itemState := ODS_SELECTED;
  if not AEnabled then
    Item.itemState := Item.itemState or ODS_DISABLED;

  DrawGdiOnFrame(PaintTarget, Canvas, ARect, False, procedure
    begin
      Canvas.Font := Font;
      Canvas.Font.Color := Theme('text');
      Canvas.Brush.Color := Theme('tab.bar');
      Canvas.FillRect(Item.rcItem);
      Item.hDC := Canvas.Handle;
      Perform(CN_DRAWITEM, 0, LPARAM(@Item));
    end);
end;

procedure TCustomTabControl.CNDrawItem(var AMsg: TWMDrawItem);
begin
  DrawTab(AMsg.DrawItemStruct^.itemID, AMsg.DrawItemStruct^.rcItem, AMsg.DrawItemStruct^.itemState and ODS_SELECTED <> 0);
  AMsg.Result := 1;
end;

procedure TCustomTabControl.DrawTab(TabIndex: Integer; const Rect: TRect; Active: Boolean);
begin
  if Assigned(FOnDrawTab) then
    FOnDrawTab(Self, TabIndex, Rect, Active);
end;

procedure TCustomTabControl.PaintTabBar(ACanvas: TD2DCanvas);
var
  LTabRect: TRect;
  LFg: TColor;
begin
  { 핫패스 — 활성/비활성 스타일은 루프 밖에서 각 1회만 해석(탭마다 Resolve 금지). }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 탭 바 높이는 한 번만 환산해 재사용한다(핫패스). }
  var LTabH := EffectiveTabHeight;
  var LLen := BarLength;
  var LTop := BarTop;
  var LAtBottom := FTabPosition = tpBottom;

  { 탭 바 배경(::bar 부분 — Vcl.PageControl 과 같은 부분 이름을 쓴다) }
  var LBarStyle := ResolvedPartStyle('bar', ssNormal);
  var LBarBg: TColor;
  ResolveStyleColor(LBarStyle.Bg, Theme('tab.bar'), LBarBg);
  ACanvas.FillRect(Rect(0, LTop, LLen, LTop + LTabH), LBarBg);

  { 탭 바와 내용 사이 구분선 — 아래쪽 탭 줄이면 줄의 윗변이 내용 쪽이다. }
  var LBarBorder: TColor;
  ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LBarBorder);
  if LAtBottom then
  begin
    ACanvas.DrawHLine(0, LLen, LTop, LBarBorder);
  end
  else
  begin
    ACanvas.DrawHLine(0, LLen, LTabH - 1, LBarBorder);
  end;

  var LShapePos := tbpTop;
  if LAtBottom then
  begin
    LShapePos := tbpBottom;
  end;

  { the tabs, where TabRow has them; a dragged one last, over the others, where the mouse holds it }
  var LRow := TabRow;
  var LDragged := if FDragging then IndexOfTabId(FDragId) else -1;
  if LRow.Clipped then
  begin
    ACanvas.PushClip(LRow.Area);
  end;

  for var Place := 0 to FTabs.Count - 1 do
  begin
    var I := Place;
    if LDragged >= 0 then
    begin
      if Place = FTabs.Count - 1 then
        I := LDragged
      else if Place >= LDragged then
        I := Place + 1;
    end;

    LTabRect := LRow.Tabs[I];
    if I = LDragged then
    begin
      LTabRect := DraggedRect(LRow, I);
    end;

    if not LTabRect.IntersectsWith(LRow.Area) then
    begin
      { a hidden tab, or one scrolled away }
      Continue;
    end;

    if FOwnerDraw then
    begin
      { PaintOwnerTabs 가 그린다. }
      Continue;
    end;

    { 주의: 왼쪽 띠는 탭 줄을 거울상으로 얹으므로 탭 하나를 제자리에서 다시 뒤집어 −90도 회전으로 되돌린다
      — 그래야 글자가 읽히고 닫기 글리프가 글자 끝(위)에 온다. 눌리는 자리는 CloseHitRect 가 맞춘다. }
    var LUnmirror := FTabPosition = tpLeft;
    if LUnmirror then
    begin
      ACanvas.PushTransform(TTabStyleRenderer.UnmirrorMatrix(LTabRect.Left, LTabRect.Right));
    end;

    { 글자색 폴백 산정(배경은 아래 공통 렌더러가 그린다) }
    var LActive := (I = FTabIndex);
    if LActive or (I = FHoverIndex) then
    begin
      LFg := Theme('text');
    end
    else
    begin
      LFg := Theme('text.secondary');
    end;

    { 주의: 배경 모양은 Vcl.TabStyleRenderer 가 단일 출처다 — Vcl.PageControl 과 같은 스타일 집합을
      쓴다. }
    var LShape := TTabStyleRenderer.DefaultParams(FTabStyle, LShapePos, Sc(1.0));
    { 배경색은 hover 진행률만큼 흐른다(모양은 즉시 바뀐다 — 반쯤 그려진 탭은 없다). }
    TTabStyleRenderer.PaintBackground(ACanvas, LTabRect, FTabStyle,
      LActive, I = FHoverIndex, LShape, HotPartStyle('tab', I, LActive));

    { 알약은 강조색 위에 글자가 놓인다. 기본 시트의 글자색(본문색)은 정한 색으로 보지 않는다. }
    var LOnPill := LActive and (FTabStyle = tsPill) and
      ((LStyleSelected.Fg = clNone) or (LStyleSelected.Fg = Theme('text')));
    if LOnPill then
    begin
      ResolveStyleColor(HotPartStyle('tab', I, True).Bg, Theme('accent'), LFg);
      LFg := TextColorOn(LFg);
    end;

    var LTabFg: TColor;
    if LActive then
    begin
      if LOnPill or not ResolveStyleColor(LStyleSelected.Fg, LFg, LTabFg) then
      begin
        LTabFg := LFg;
      end;
    end
    else
    begin
      if not ResolveStyleColor(LStyleNormal.Fg, LFg, LTabFg) then
      begin
        LTabFg := LFg;
      end;
    end;
    { 주의: 닫기가 켜져 있으면 글자는 그 자리를 <b>비켜</b> 가운데 정렬한다 — 안 그러면 긴 제목이
      글리프 밑으로 흘러 × 가 글자 위에 겹친다. }
    var LTextRect := LTabRect;
    if TabHasClose(I) then
    begin
      Dec(LTextRect.Right, CloseBoxSize + MulDiv(TC_CLOSE_GAP, CurrentPPI, 96));
    end;
    { a caption that fills the tab keeps off its rounded side }
    if CaptionCut(I, LTabRect.Width) then
    begin
      Inc(LTextRect.Left, MulDiv(TC_TAB_PAD, CurrentPPI, 96) div 2);
    end;

    { 꺼진 탭은 흐리게 — 누를 수 없다는 것을 색으로 알린다. }
    var LTextAlpha := 1.0;
    if not FTabs[I].Enabled then
    begin
      LTextAlpha := 0.4;
    end;

    ACanvas.DrawTextRect(LTextRect, FTabs[I].Caption, taCenter, LTabFg, LTextAlpha);

    if TabHasClose(I) then
    begin
      var LClose := CloseRectIn(I, LTabRect);
      { 마우스가 글리프 위면 또렷하게, 아니면 흐리게 — 누를 수 있다는 것을 보이되
        읽는 데 방해하지 않는다. }
      var LCloseFg := LTabFg;
      var LAlpha := 0.55;
      if I = FCloseHoverIndex then
      begin
        LAlpha := 1.0;
        ACanvas.FillRoundRect(LClose, MulDiv(3, CurrentPPI, 96), Theme('button.hover'));
      end;

      { 주의: DrawClose 는 <b>중심 좌표 + 전체 폭</b>을 받는다(사각형이 아니다).
        글리프는 상자보다 조금 작게 — 상자 가장자리에 닿으면 답답해 보인다. }
      ACanvas.DrawClose(LClose.CenterPoint.X, LClose.CenterPoint.Y,
        MulDiv(LClose.Width, 2, 3), LCloseFg, LAlpha);
    end;

    { the accent line of the selected tab, on the side next to the page: the top one of tabs at the bottom }
    if LActive and FShowActiveAccent then
    begin
      if LAtBottom then
      begin
        ACanvas.FillRect(Rect(LTabRect.Left, LTop, LTabRect.Right, LTop + Sc(2)), Theme('accent'));
      end
      else
      begin
        ACanvas.FillRect(Rect(LTabRect.Left, LTabH - Sc(2), LTabRect.Right, LTabH), Theme('accent'));
      end;
    end;

    { 켜 두면 키보드로 왔을 때 어느 탭에 있는지 점선으로 보여 준다. 기본은 끔 —
      활성 탭에 이미 악센트 표시가 있어 겹치면 지저분하다(ShowFocusRect 참조). }
    if FShowFocusRect and LActive and Focused then
    begin
      var LFocusRect := LTabRect;
      LFocusRect.Inflate(-MulDiv(2, CurrentPPI, 96), -MulDiv(2, CurrentPPI, 96));
      ACanvas.DrawFocusRect(LFocusRect, LTabFg);
    end;

    if LUnmirror then
    begin
      ACanvas.PopTransform;
    end;
  end;

  if LRow.Clipped then
  begin
    ACanvas.PopClip;
  end;

  PaintRowButtons(ACanvas, LRow);
end;

procedure TCustomTabControl.PaintRowButtons(ACanvas: TD2DCanvas; const ARow: TTabRow);

  procedure Back(const ARect: TRect; AButton: TTabRowButton; const AHover: TResolvedStyle);
  begin
    if (FHotButton <> AButton) and (FPressedButton <> AButton) then
      Exit;
    var Color: TColor;
    ResolveStyleColor(AHover.Bg, Theme('accent'), Color);
    ACanvas.FillCircle(ARect.CenterPoint.X, ARect.CenterPoint.Y, ARect.Width div 2, Color,
      if FPressedButton = AButton then 0.4 else 0.22);
  end;

  procedure Chevron(const ARect: TRect; AButton: TTabRowButton; const AIcon: string; ACan: Boolean;
    const ANormal, AHover: TResolvedStyle);
  begin
    if ARect.IsEmpty then
      Exit;
    if ACan then
      Back(ARect, AButton, AHover);
    var Color: TColor;
    ResolveStyleColor(ANormal.Fg, Theme('text'), Color);
    var Size := Sc(16);
    SvgIcons.Draw(AIcon, ACanvas, ARect.Left + (ARect.Width - Size) div 2, ARect.Top + (ARect.Height - Size) div 2, Size,
      Color, if ACan then 0.9 else 0.25);
  end;

begin
  if not (FShowAddButton or FAllowTabScroll) then
    Exit;

  { the part and the shades of TPageControl's buttons }
  var Normal := ResolvedPartStyle('button', ssNormal);
  var Hover := ResolvedPartStyle('button', ssHover);
  Chevron(ARow.Back, trbBack, 'chevron-left', FScroll > 0, Normal, Hover);
  Chevron(ARow.Next, trbNext, 'chevron-right', FScroll < ARow.MaxScroll, Normal, Hover);

  if ARow.Add.IsEmpty then
    Exit;
  var Color: TColor;
  var Alpha := 0.6;
  if not FAddButtonEnabled then
  begin
    ResolveStyleColor(ResolvedPartStyle('button', ssDisabled).Fg, Theme('text.secondary'), Color);
    Alpha := 0.2;
  end
  else if FHotButton = trbAdd then
  begin
    Back(ARow.Add, trbAdd, Hover);
    ResolveStyleColor(Hover.Fg, Theme('text'), Color);
    Alpha := 1;
  end
  else
    ResolveStyleColor(Normal.Fg, Theme('text.secondary'), Color);
  ACanvas.DrawPlus(ARow.Add.CenterPoint.X, ARow.Add.CenterPoint.Y, Sc(10), Color, Alpha, 1.5);
end;

function TCustomTabControl.WantKeyDlgCode: Word;
begin
  { 좌우 화살표를 대화상자가 포커스 이동에 쓰지 않고 이리로 넘기게 한다. }
  Result := DLGC_WANTARROWS;
end;

procedure TCustomTabControl.DoEnter;
begin
  inherited;

  { 포커스 표시는 그림이라 다시 그려야 나타난다. }
  Invalidate;
end;

procedure TCustomTabControl.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TCustomTabControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 숨었거나 꺼진 탭은 건너뛴다 — 방향키를 눌렀는데 아무 일도 안 일어나면
    사용자는 컨트롤이 죽은 줄 안다. 끝에서 되감지는 않는다. }
  var LNew: Integer;
  case Key of
    VK_LEFT:
      begin
        LNew := NextSelectable(FTabIndex, -1);
      end;

    VK_RIGHT:
      begin
        LNew := NextSelectable(FTabIndex, 1);
      end;

    { 세로 띠는 탭이 위에서 아래로 늘어서므로 ↑↓ 가 자연스러운 방향이다(←→ 도 그대로 둔다). }
    VK_UP:
      begin
        if not IsVerticalBar then
        begin
          Exit;
        end;

        LNew := NextSelectable(FTabIndex, -1);
      end;

    VK_DOWN:
      begin
        if not IsVerticalBar then
        begin
          Exit;
        end;

        LNew := NextSelectable(FTabIndex, 1);
      end;

    VK_HOME:
      begin
        LNew := NextSelectable(-1, 1);
      end;

    VK_END:
      begin
        LNew := NextSelectable(FTabs.Count, -1);
      end;
  else
    Exit;
  end;

  Key := 0;   // 먹은 키는 넘기지 않는다
  ChooseTab(LNew);
end;

procedure TCustomTabControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
  LBar: TPoint;
begin
  { 주의: 판정은 탭 줄 좌표로 한다 — 그리기와 같은 좌표라 세로 띠에서도 보이는 곳과 눌리는 곳이 같다. }
  if (AButton = mbMiddle) and FCloseOnMiddleClick and not (csDesigning in ComponentState) and HitBar(AX, AY, LBar) then
  begin
    LIdx := TabAtX(LBar.X);
    if TabHasClose(LIdx) then
    begin
      AskClose(LIdx);
      Exit;
    end;
  end;

  if (AButton = mbLeft) and HitBar(AX, AY, LBar) then
  begin
    EndDrag;
    var LButton := RowButtonAt(LBar);
    if LButton <> trbNone then
    begin
      if csDesigning in ComponentState then
        Exit;
      if LButton = trbAdd then
      begin
        AddPressed;
        Exit;
      end;

      FPressedButton := LButton;
      Invalidate;
      var LDirection := if LButton = trbBack then -1 else 1;
      if ScrollRow(LDirection * Sc(TC_SCROLL_STEP)) and FScrollAutoRepeat then
        StartRepeat(LDirection);
      Exit;
    end;

    { 주의: 닫기 글리프가 먼저다 — 아니면 닫으려 누른 것이 <b>탭 선택</b>으로 먹힌다. }
    LIdx := CloseAt(LBar.X, LBar.Y);
    if LIdx >= 0 then
    begin
      AskClose(LIdx);
      if not FreedInEvent then
        inherited;

      Exit;
    end;

    LIdx := TabAtX(LBar.X);
    if LIdx >= 0 then
    begin
      ChooseTab(LIdx);
      if FreedInEvent then
        Exit;
      { a tab that OnChanging did not let be selected is not taken either; selecting may have scrolled the row }
      if FAllowTabDrag and (FTabIndex = LIdx) and not (csDesigning in ComponentState) then
      begin
        FDragId := FTabs[LIdx].ID;
        FDragStart := LBar.X;
        FDragGrab := LBar.X - TabRow.Tabs[LIdx].Left;
      end;
    end;
  end;
  inherited;
end;

procedure TCustomTabControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    EndDrag;
    if FPressedButton <> trbNone then
    begin
      FPressedButton := trbNone;
      Invalidate;
    end;
  end;
  inherited;
end;

function TCustomTabControl.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if FAllowTabScroll and not FPointerInBody and (TabRow.MaxScroll > 0) then
  begin
    { at the end too: the page around it does not start to move }
    if not FDragging then
      ScrollRow(-Round(Sc(TC_SCROLL_STEP) * AWheelDelta / WHEEL_DELTA));
    Exit(True);
  end;
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TCustomTabControl.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  if FShowContextMenu and not (csDesigning in ComponentState) then
  begin
    { the menu key and Shift+F10: the selected tab's, below it }
    var Index: Integer;
    var At := AMousePos;
    if (AMousePos.X = -1) and (AMousePos.Y = -1) then
    begin
      FScrolledIndex := -2;
      Index := FTabIndex;
      var Place := TabRect(Index);
      At := Point(Place.Left, Place.Bottom);
    end
    else
      Index := TabAtPos(AMousePos.X, AMousePos.Y);

    if (Index >= 0) and (Index < FTabs.Count) then
    begin
      if Assigned(OnContextPopup) then
        OnContextPopup(Self, AMousePos, AHandled);
      if AHandled or FreedInEvent then
        Exit;
      AHandled := True;
      ShowTabMenu(Index, At);
      Exit;
    end;
  end;
  inherited;
end;

procedure TCustomTabControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LNew: Integer;
  LBar: TPoint;
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  var LInBar := HitBar(AX, AY, LBar);
  if FDragId >= 0 then
  begin
    if not (ssLeft in AShift) then
    begin
      EndDrag;
    end
    else if FDragging or not LInBar or (Abs(LBar.X - FDragStart) >= Sc(TC_DRAG_THRESHOLD)) then
    begin
      FDragging := True;
      ClearHover;
      FDragAt := LBar.X;
      FollowDrag;
      if FreedInEvent or not FDragging then
        Exit;
      { held at an end of a row that goes on there }
      var LRow := TabRow;
      if (LRow.MaxScroll > 0) and (FDragAt <= LRow.Area.Left) then
        StartRepeat(-1)
      else if (LRow.MaxScroll > 0) and (FDragAt >= LRow.Area.Right) then
        StartRepeat(1)
      else
        StopRepeat;
      Invalidate;
      Exit;
    end;
  end;

  FPointerInBody := not LInBar;
  var LButton := if LInBar then RowButtonAt(LBar) else trbNone;
  if LButton <> FHotButton then
  begin
    FHotButton := LButton;
    Invalidate;
  end;
  LInBar := LInBar and (LButton = trbNone);

  if LInBar then
    LNew := TabAtX(LBar.X)
  else
    LNew := -1;

  { 닫기 글리프 위인지도 함께 본다 — 그래야 눌러도 되는 자리인지 보인다. }
  var LNewClose := -1;
  if LInBar then
  begin
    LNewClose := CloseAt(LBar.X, LBar.Y);
  end;

  if LNewClose <> FCloseHoverIndex then
  begin
    FCloseHoverIndex := LNewClose;
    Invalidate;
  end;

  if LNew <> FHoverIndex then
  begin
    FHoverIndex := LNew;
    ChangeHotPart(LNew);   { 탭 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TCustomTabControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FPointerInBody := False;
  if FHotButton <> trbNone then
  begin
    FHotButton := trbNone;
    Invalidate;
  end;

  if FCloseHoverIndex >= 0 then
  begin
    FCloseHoverIndex := -1;
    Invalidate;
  end;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TCustomTabControl.ThemeChanged;
begin
  inherited;

  Invalidate;
end;

procedure TCustomTabControl.CMHintShow(var AMsg: TCMHintShow);
begin
  var LIndex := TabAtPos(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  { 페이지 컨트롤의 탭은 FTabs 에 없다 }
  var LHint := '';
  if (LIndex >= 0) and (LIndex < FTabs.Count) then
  begin
    LHint := GetShortHint(FTabs[LIndex].Hint);
    if (LHint = '') and CaptionCut(LIndex, BarTabRect(LIndex).Width) then
    begin
      LHint := FTabs[LIndex].Caption;
    end;
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, TabRect(LIndex));
end;

function TCustomTabControl.StandsFor: TCommonControlKind;
begin
  Result := cckTab;
end;

procedure TCustomTabControl.DefaultHandler(var AMessage);
begin
  if not HandleTabMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

function TCustomTabControl.TabAtPos(AX, AY: Integer): Integer;
begin
  var LBar: TPoint;
  Result := if HitBar(AX, AY, LBar) then TabAtX(LBar.X) else -1;
end;

function TCustomTabControl.TabRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  var LBarRect := BarTabRect(AIndex);
  if LBarRect.IsEmpty then
  begin
    Exit;
  end;

  Result := TTabStyleRenderer.BarRectToClient(FTabPosition, Width, LBarRect);
end;

function TCustomTabControl.BarTabRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  { empty for a hidden tab: painting and hit testing pass over it }
  Result := TabRow.Tabs[AIndex];
end;

function TCustomTabControl.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TCustomTabControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomTabControl.UIAValue: string;
begin
  // 탭 컨트롤 자체는 단일 Value 를 갖지 않는다(선택된 탭 캡션은 항목 프래그먼트의 Name).
  Result := '';
end;

function TCustomTabControl.UIASelectionKey: NativeInt;
begin
  Result := FTabIndex;
end;

function TCustomTabControl.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TCustomTabControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomTabControl.UIAInvoke;
begin
  // 탭 컨트롤 루트는 Invoke 대상 아님(no-op).
end;

function TCustomTabControl.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomTabControl.UIAToggle;
begin
  // no-op.
end;

function TCustomTabControl.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomTabControl.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomTabControl.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if (FTabs.Count = 0) and not FShowAddButton then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    var LRow := TabRow;
    for var I := 0 to FTabs.Count - 1 do
    begin
      { 주의: 숨은 탭은 보조기술에도 내보내지 않는다 — 화면에 없는 것을 읽어 주면
        사용자가 찾아갈 수 없는 항목을 좇게 된다. }
      if not FTabs[I].Visible then
      begin
        Continue;
      end;

      { the part in view: a tab scrolled away has an empty place, and selecting it brings it into view }
      var LClientRect := TTabStyleRenderer.BarRectToClient(FTabPosition, Width, TRect.Intersect(LRow.Tabs[I], LRow.Area));
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := FTabs[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FTabIndex);
      LElement.Enabled := FTabs[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    if FShowAddButton then
    begin
      var LPlace := TTabStyleRenderer.BarRectToClient(FTabPosition, Width, LRow.Add);
      var LAdd := Default(TUIAElement);
      LAdd.Id := TC_UIA_ADD;
      LAdd.Role := urButton;
      LAdd.Name := SLangDef('tab.add', '새 탭');
      LAdd.Bounds := TRect.Create(ClientToScreen(LPlace.TopLeft), ClientToScreen(LPlace.BottomRight));
      LAdd.Patterns := [upInvoke];
      LAdd.Row := -1;
      LAdd.Col := -1;
      LAdd.Enabled := FAddButtonEnabled;
      LAdd.Level := -1;
      LAdd.ParentId := -1;
      LList.Add(LAdd);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomTabControl.UIAElementInvoke(const AId: Integer);
begin
  if (AId = TC_UIA_ADD) and FShowAddButton then
  begin
    AddPressed;
    Exit;
  end;

  // 탭 활성화: 선택과 동일(탭은 클릭 즉시 전환).
  if (AId < 0) or (AId >= FTabs.Count) then
  begin
    Exit;
  end;

  ChooseTab(AId);
end;

procedure TCustomTabControl.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FTabs.Count) then
  begin
    Exit;
  end;

  ChooseTab(AId);
end;

procedure TCustomTabControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomTabControl.UIASelected: Boolean;
begin
  // 탭 컨트롤 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomTabControl.UIASelectSelf;
begin
  // no-op.
end;

procedure TCustomTabControl.UIAElementToggle(const AId: Integer);
begin
  // 탭 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomTabControl.UIARange: TUIARange;
begin
  // 탭 컨트롤은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomTabControl.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCustomTabControl.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomTabControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{ ---- TTabControl: what TPageControl has under the same names ---- }

function TTabControl.CaptionAt(X, Y: Single): Boolean;
begin
  Result := inherited CaptionAt(X, Y);
  if Result then
    Exit;
  var Bar: TPoint;
  Result := not HitBar(Trunc(X), Trunc(Y), Bar) or ((TabAtX(Bar.X) < 0) and (RowButtonAt(Bar) = trbNone));
end;

procedure TTabControl.MoveTab(AFromIndex, AToIndex: Integer);
begin
  MoveItem(AFromIndex, AToIndex);
end;

procedure TTabControl.CloseTab(AIndex: Integer);
begin
  AskClose(AIndex);
end;

procedure TTabControl.CloseOtherTabs(AKeepIndex: Integer);
begin
  if (AKeepIndex >= 0) and (AKeepIndex < Tabs.Count) then
    AskCloseFrom(0, AKeepIndex);
end;

procedure TTabControl.CloseTabsToRight(AFromIndex: Integer);
begin
  if (AFromIndex >= 0) and (AFromIndex < Tabs.Count) then
    AskCloseFrom(AFromIndex + 1, -1);
end;

procedure TTabControl.CloseAllTabs;
begin
  AskCloseFrom(0, -1);
end;

function TTabControl.CanScrollLeft: Boolean;
begin
  TabRow;
  Result := FScroll > 0;
end;

function TTabControl.CanScrollRight: Boolean;
begin
  { TabRow may set FScroll right }
  var Row := TabRow;
  Result := FScroll < Row.MaxScroll;
end;

procedure TTabControl.ScrollTabsLeft;
begin
  ScrollRow(-Sc(TC_SCROLL_STEP));
end;

procedure TTabControl.ScrollTabsRight;
begin
  ScrollRow(Sc(TC_SCROLL_STEP));
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TTabControl]);

end.
