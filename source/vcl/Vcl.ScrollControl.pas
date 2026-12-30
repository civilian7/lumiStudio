/// <summary>
///   Base of scrollable custom controls. Delegates to TScrollController to provide D2D overlay scroll bars. By
///   default (AutoHide) they show only when focused or when hovering over the scroll bar (track) area; with
///   AutoHide=False they always show when content overflows. Subclasses draw inside ContentRect.
/// </summary>
unit Vcl.ScrollControl;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  System.UITypes,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.HintWindow,
  Vcl.PropertyTypes,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollController,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>The unit by which scrolling moves.</summary>
  /// <remarks>
  ///   Warning: in lists with tall rows the two feel very different. Pixel units are smooth but stop with
  ///   rows half cut; row units always land on a row but jump at once.
  ///   Which is better depends on row height and content, so the user side chooses.
  ///   Warning: <c>suPixel</c> is the default; changing it would silently change screens already in use.
  /// </remarks>
  TScrollUnit = (
    suPixel,
    suRow
  );

  /// <summary>Scroll bar display options (re-exported from Vcl.ScrollController)</summary>
  TScrollBarVisible = Vcl.ScrollController.TScrollBarVisible;
  /// <summary>Cause of scrolling (re-exported from Vcl.ScrollController)</summary>
  TScrollCause = Vcl.ScrollController.TScrollCause;
  /// <summary>Scroll state bundle (re-exported from Vcl.ScrollController)</summary>
  TScrollEventInfo = Vcl.ScrollController.TScrollEventInfo;
  /// <summary>Scroll notification event (re-exported from Vcl.ScrollController)</summary>
  TScrollInfoEvent = Vcl.ScrollController.TScrollInfoEvent;
  /// <summary>Scroll hint request event (re-exported from Vcl.ScrollController)</summary>
  TScrollHintEvent = Vcl.ScrollController.TScrollHintEvent;

  TScrollBars = class;
  TSyncBarsEvent = procedure of object;
  TStripColorEvent = function: TColor of object;

  /// <summary>
  ///   Odd/even row background color setting of row list controls, defined once at the
  ///   <see cref="TScrollControl"/> level (list, check list and list view all derive from this base).
  ///   Warning: it gathers <c>TGrid</c>'s three pieces <c>goAlternateRows</c> + <c>AlternateRowInterval</c> +
  ///     <c>Colors.AltRow</c> into one sub-property.
  /// </summary>
  TAlternateRows = class(TProperty)
  strict private
    FColor: TColor;
    FEnabled: Boolean;
    FInterval: Integer;

    FOnChange: TNotifyEvent;

    procedure SetColor(const AValue: TColor);
    procedure SetEnabled(const AValue: Boolean);
    procedure SetInterval(const AValue: Integer);
  protected
    procedure Changed; override;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>Change notification (the owner control invalidates). Same convention as TBorder.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>
    ///   Returns the background color to apply to a row index. If off or not an odd span, returns
    ///   <paramref name="ADefault"/> unchanged, so the caller can use it without branching.
    /// </summary>
    /// <param name="AIndex">0-based row index.</param>
    /// <param name="ADefault">Default background color.</param>
    /// <param name="AFallback">Alternate row color used when Color is clNone (usually
    /// Theme('grid.row.alt.bg')).</param>
    function  ColorFor(AIndex: Integer; ADefault, AFallback: TColor): TColor;
  published
    /// <summary>Alternate row background color. With clNone (default) the theme fallback passed by the caller is
/// used.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Whether to use alternate backgrounds. Default False: unless turned on, rendering is as
/// before.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default False;
    /// <summary>
    ///   Alternation period (default 1 = every row). 2 paints in pairs of rows.
    ///   0 or less is corrected to 1 (prevents division by zero and all rows the same color).
    /// </summary>
    property Interval: Integer read FInterval write SetInterval default 1;
  end;

  /// <summary>
  ///   Internal control drawing one scroll bar (horizontal or vertical). Owned by the host.
  /// </summary>
  TScrollStrip = class(TCustomControl)
  private
    FBars: TScrollBars;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>Creates a strip dependent on the host. Owner and Parent are both the host.</summary>
    /// <param name="ABars">The set of bars holding the scroll state.</param>
    constructor CreateFor(ABars: TScrollBars); reintroduce;
  end;

  /// <summary>
  ///   Draws the two scroll bars of one control as dedicated children (<see cref="TScrollStrip"/>) and scrolls what
  ///   is inside into view. Shared by <see cref="TScrollControl"/> and self-scrolling forms.
  /// </summary>
  TScrollBars = class
  private
    FOwner: Vcl.Base.Controls.TControl;
    FController: TScrollController;
    FHStrip: TScrollStrip;
    FVStrip: TScrollStrip;
    FInner: Vcl.Base.Controls.TControl;
    FHasKept: Boolean;
    FPlacing: Boolean;
    FTakesRoom: Boolean;
    FOnSync: TSyncBarsEvent;
    FOnStripColor: TStripColorEvent;
    procedure PlaceOne(var AStrip: TScrollStrip; AVertical, AShown: Boolean);
  public
    constructor Create(AOwner: Vcl.Base.Controls.TControl; AController: TScrollController);
    /// <summary>Fits the viewport to the current size (<see cref="OnSync"/>).</summary>
    procedure Sync;
    /// <summary>Creates the strips, places them according to the scroll state and hides them.</summary>
    procedure Place;
    procedure Hide;
    /// <summary>Removes the strips. <see cref="Place"/> creates them again if needed.</summary>
    procedure Discard;
    procedure Invalidate;
    function  StripColor: TColor;
    /// <summary>Whether focus came to <paramref name="ATarget"/> because that cell was pressed with the mouse; then
/// no scrolling.</summary>
    function  PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;
    /// <summary>Scrolls just enough to make <paramref name="ATarget"/> visible, however deeply nested.</summary>
    /// <param name="ATarget">The control to show.</param>
    /// <param name="AWithGroups">
    ///   If True (when following focus), shows as a whole the outermost containing group that fits entirely on
    ///   screen, leaves things alone if already fully visible, and scrolls only in directions that use a bar. If
    ///   False, shows just the target.
    /// </param>
    /// <param name="AMarginX">Space to leave on the left and right.</param>
    /// <param name="AMarginY">Space to leave above and below.</param>
    procedure Reveal(ATarget: Vcl.Base.Controls.TControl; AWithGroups: Boolean; AMarginX: Integer = 0;
      AMarginY: Integer = 0);
    property Controller: TScrollController read FController;
    /// <summary>Panel holding the content and filling the owner (a dialog's <c>ContentPanel</c>). Used only in
/// forms.</summary>
    property Inner: Vcl.Base.Controls.TControl read FInner write FInner;
    /// <summary>Children with <c>KeepsPlace</c> do not scroll; in forms only.</summary>
    property HasKept: Boolean read FHasKept write FHasKept;
    /// <summary>Whether bars take space: if the controller's viewport includes their spot, the visible area is that
/// much narrower.</summary>
    property TakesRoom: Boolean read FTakesRoom write FTakesRoom;
    property OnSync: TSyncBarsEvent read FOnSync write FOnSync;
    property OnStripColor: TStripColorEvent read FOnStripColor write FOnStripColor;
  end;

  /// <summary>
  ///   Base of scrollable custom controls. Delegates to TScrollController internally.
  /// </summary>
  /// <remarks>
  ///   The UIA Scroll pattern is implemented only once, here. The 11 descendants (ScrollBox, Memo, ListBox,
  ///   ListView, TreeView, ListBox, HexViewer, HtmlView, ThumbList, CommandView, ThemeViewer) all use the same
  ///   scroll model (ContentHeight/ScrollTop), so implementing it in each would make 11 percent conversions, and
  ///   one mismatch would make automation scroll to the wrong place.
  ///   A descendant only needs to add <c>upScroll</c> to <c>UIAPatterns</c> (the provider attaches the Scroll
  ///   pattern only when both the pattern is advertised and the interface implemented, to avoid dead
  ///   patterns).
  /// </remarks>
  /// <remarks>
  ///   The base is TBorderedControl, so all descendants have the standard Border
  ///   (Visible/Color/Width/Shape/CornerRadius). Border.Visible defaults to False and BorderThickness returns 0 when
  ///   not shown, so descendants' client area and rendering are unaffected. To actually draw the border, call
  ///   DrawBorder from the descendant's Paint.
  /// </remarks>
  TScrollControl = class(TBorderedControl, IAccessibleScroll, IRevealHost)
  private
    FAlternateRows: TAlternateRows;
    procedure AlternateRowsChanged(ASender: TObject);
    procedure SetAlternateRows(const AValue: TAlternateRows);
  private
    FScroll: TScrollController;
    FBars: TScrollBars;
    FScrollBarWindowed: Boolean;
    FHintWnd: THintWindow;

    { Touch pan (drag to scroll): previous contact coordinates. GID_PAN gives absolute coordinates, so the amount
      moved is the difference from the previous value. }
    FPanActive: Boolean;
    FPanLastX: Integer;
    FPanLastY: Integer;
    FTouchScroll: Boolean;

    FOnScrollHint: TScrollHintEvent;
    FOnScrollInfo: TScrollInfoEvent;
    FScrollStep: Integer;
    FScrollUnit: TScrollUnit;
    function  GetOnMarkDraw: TScrollMarkDrawEvent;
    function  GetScrollMarks(AVertical: Boolean): TScrollMarks;
    procedure SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
    procedure SetScrollMarks(AVertical: Boolean; const AValue: TScrollMarks);
    procedure ScrollInfoNotify(ASender: TObject; const AInfo: TScrollEventInfo);
    procedure UpdateScrollHint(const AInfo: TScrollEventInfo);
    procedure InvalidateScrollStrips;
    procedure SetScrollBarWindowed(AValue: Boolean);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>When a gesture begins over this control: tells Windows which gestures it takes.</summary>
    procedure WMGestureNotify(var AMsg: TMessage); message WM_GESTURENOTIFY;
    /// <summary>Translates a pan gesture into scrolling.</summary>
    procedure WMGesture(var AMsg: TMessage); message WM_GESTURE;
    function  GetContentHeight: Integer;
    function  GetContentWidth: Integer;
    function  GetScrollBarAutoHide: Boolean;
    function  GetScrollBarVisible: TScrollBarVisible;
    function  GetScrollLeft: Integer;
    function  GetScrollTop: Integer;
    procedure SetScrollBarAutoHide(AValue: Boolean);
    procedure SetScrollBarVisible(AValue: TScrollBarVisible);
    procedure SetScrollLeft(AValue: Integer);
    procedure SetScrollTop(AValue: Integer);
    procedure ScrollNotify(Sender: TObject);
    procedure SyncViewport;
    { ScrollStripBgColor is virtual, so it cannot be hooked at creation }
    function  StripColor: TColor;
  protected
    FEmptyText: string;
    procedure SetEmptyText(const AValue: string);
    /// <summary>
    ///   Draws a guide text in the middle when there are no items. A descendant calls it when empty inside
    ///   <c>Paint</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: only the descendant knows whether it is empty (item count means different things for list, grid
    ///   and table), so the descendant decides and only the drawing is here.
    /// </remarks>
    procedure PaintEmptyText;
    procedure DoEnter; override;
    /// <summary>
    ///   Standard keyboard operation of scroll controls. Only keys a descendant did not handle arrive here
    ///   (every control that takes focus must be operable entirely by keyboard).
    /// </summary>
    /// <remarks>
    ///   Up/down and left/right = one step, PageUp/PageDown = one screen, Ctrl+Home/End = start/end.
    ///   Keys a descendant uses for its own meaning (item movement in a list etc.) do not get here if consumed with
    ///   <c>Key := 0</c> before <c>inherited</c>.
    /// </remarks>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;

    /// <summary>
    ///   Returns <c>True</c> for controls where the arrow keys move the selection.
    /// </summary>
    /// <remarks>
    ///   Warning: without this, arrow keys in a list are eaten by scrolling. The moment a descendant calls
    ///   <c>inherited</c> first, <c>Key := 0</c> happens here, and the code that moves the selection never
    ///   runs: the screen only scrolls and the chosen row stays.
    ///   Warning: the default is <c>False</c>: in controls with no concept of selection (document viewer etc.)
    ///   arrows mean scrolling.
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; virtual;

    /// <summary>
    ///   Height of one step when <c>suRow</c>. Default is <c>ScrollStep</c>.
    /// </summary>
    /// <remarks>Warning: only the descendant knows the row height; here it is only asked.</remarks>
    function  ScrollRowHeight: Integer; virtual;
    function  WantKeyDlgCode: Word; override;
    procedure DoExit; override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>Content area (= the whole client; an overlay, so no space is reserved for scroll bars).</summary>
    function ContentRect: TRect;
    function IsScrollBarHit(AX, AY: Integer): Boolean;
    function IsScrollDragging: Boolean;
    function CanDragFrom(X, Y: Integer): Boolean; override;

    /// <summary>Whether the vertical scroll bar is active now (content exceeds the viewport height).</summary>
    function HasVScroll: Boolean;
    /// <summary>Whether the horizontal scroll bar is active now (content exceeds the viewport width).</summary>
    function HasHScroll: Boolean;
    /// <summary>Scroll bar width at the current DPI (device px). Used to reserve child layout area and such.</summary>
    function EffectiveScrollBarWidth: Integer;

    /// <summary>Called when the scroll offset changes (mouse, wheel, drag, program). No-op by default.
    ///   A subclass holding windowed children overrides it and repositions them by the offset.</summary>
    procedure Scrolled; virtual;

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

    /// <summary>Viewport area passed to the scroll controller. ClientRect (all) by default. Subclasses excluding a
/// header or status bar override it.</summary>
    function ScrollViewportRect: TRect; virtual;

    /// <summary>Area where the scroll bars are drawn (inner edge of the control). Same as ScrollViewportRect by
    /// default. Controls that narrow the viewport by text padding while keeping the bar at the edge (memo etc.)
    /// override it.</summary>
    function ScrollBarBoundsRect: TRect; virtual;

    /// <summary>Draws the scroll bar overlay with D2D. Call at the end of the subclass Paint.</summary>
    /// <remarks>
    ///   If <c>ScrollBarWindowed</c> is on, a dedicated child window draws the scroll bars, so nothing is done here
    ///   (avoids double rendering).
    /// </remarks>
    procedure PaintScrollBars; overload;
    procedure PaintScrollBars(AD2D: TD2DCanvas); overload;

    /// <summary>
    ///   Background color of the scroll bar band. The strip window fills its area with it and then draws the bar.
    ///   <c>Theme('bg')</c> by default; descendants painting a different background override it.
    /// </summary>
    function  ScrollStripBgColor: TColor; virtual;
    /// <summary>Scroll state and its set of bars, used by the thing that scrolls content
/// (<c>Vcl.ScrollContent</c>).</summary>
    property ScrollBars: TScrollBars read FBars;
    /// <summary>Whether focus came to <paramref name="ATarget"/> because that cell was pressed with the mouse; then
/// no scrolling.</summary>
    function PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;

    /// <summary>
    ///   Updates creation, placement and visibility of the scroll bar strip windows to the current scroll state.
    ///   No-op if <c>ScrollBarWindowed</c> is off.
    /// </summary>
    procedure UpdateScrollStrips;

    /// <summary>
    ///   Whether to draw scroll bars as dedicated child windows. Default False (overlay on the host surface).
    /// </summary>
    /// <remarks>
    ///   Turned on only by containers holding windowed children (e.g. <c>TScrollBox</c>), so that a child straddling
    ///   the scroll bar band does not cover it. Controls that just draw their background (grid, list, tree etc.)
    ///   have no child to be covered by and no reason to turn it on.
    ///   For the background see <see cref="TScrollStrip"/>.
    /// </remarks>
    property ScrollBarWindowed: Boolean read FScrollBarWindowed write SetScrollBarWindowed;

    /// <summary>Sets the total content size.</summary>
    procedure SetContentSize(AWidth, AHeight: Integer);

    /// <summary>Scroll bar auto-hide policy. If True (default), shown only when focused or hovering over the scroll
    ///   bar (track) area; if False, always shown when content overflows.</summary>
    property ScrollBarAutoHide: Boolean read GetScrollBarAutoHide write SetScrollBarAutoHide;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Scrolls vertically to where <paramref name="AChild"/> is visible (<c>IRevealHost</c>). A validator calls it
    ///   before focusing a failed field outside the scroll. Does nothing if already visible.
    /// </summary>
    /// <param name="AChild">A direct child of this control.</param>
    procedure RevealChild(AChild: TControl);
    /// <summary>
    ///   Scrolls to make <paramref name="ATarget"/> visible, however deeply nested. Leaves it alone if already fully
    ///   visible.
    /// </summary>
    /// <remarks>
    ///   Shows as a whole the outermost group (panel, group box) holding the cell that fits on screen; if no group
    ///   fits, only the cell. A cell larger than the screen shows its top (left). Scrolls only in directions that
    ///   use a scroll bar.
    /// </remarks>
    procedure RevealInside(ATarget: Vcl.Base.Controls.TControl);

    /// <summary>
    ///   Guide text drawn instead, in the middle, when there are no items. If empty, nothing is drawn
    ///   (default).
    /// </summary>
    /// <remarks>
    ///   Warning: an empty list looks broken: facing a box with only a border, the user cannot tell what to
    ///   do. One line like "Drag items here" explains the spot.
    ///   <para>Lists, grids and tables all need it for the same reason, so it is in the base.</para>
    ///   <para>Descendants republish it with <c>published property EmptyText;</c>.</para>
    /// </remarks>
    property EmptyText: string read FEmptyText write SetEmptyText;

    /// <summary>
    ///   Odd/even row background color (common specification). <c>Enabled=False</c> by default, so rendering is as
    ///   before unless turned on. Descendants drawing row lists (<c>TListView</c>, <c>TListBox</c>,
    ///   <c>TListView</c> etc.) get the background color from <see cref="TAlternateRows.ColorFor"/>.
    /// </summary>
    property AlternateRows: TAlternateRows read FAlternateRows write SetAlternateRows;
    /// <summary>Total content height (px).</summary>
    property ContentHeight: Integer read GetContentHeight;
    /// <summary>Total content width (px).</summary>
    property ContentWidth: Integer read GetContentWidth;
    /// <summary>Current horizontal scroll offset (px). Assigning scrolls immediately.</summary>
    property ScrollLeft: Integer read GetScrollLeft write SetScrollLeft;
    /// <summary>Unit of scroll movement (pixel / row). Default <c>suPixel</c>.</summary>
    /// <remarks>
    ///   Warning: <c>suRow</c> only means something when <see cref="ScrollRowHeight"/> is greater than 0; without
    ///   knowing the row height it moves like pixels.
    /// </remarks>
    property ScrollUnit: TScrollUnit read FScrollUnit write FScrollUnit default suPixel;

    /// <summary>Current vertical scroll offset (px). Assigning scrolls immediately.</summary>
    property ScrollTop: Integer read GetScrollTop write SetScrollTop;
    /// <summary>Maximum possible horizontal offset (= ContentWidth - viewport width, at least 0).</summary>
    function  MaxScrollLeft: Integer;
    /// <summary>Maximum possible vertical offset (= ContentHeight - viewport height, at least 0).</summary>
    function  MaxScrollTop: Integer;

    /// <summary>Scrolls to the very start (offset 0).</summary>
    /// <param name="AVertical">True for vertical, False for horizontal.</param>
    procedure ScrollToHome(AVertical: Boolean = True);
    /// <summary>Scrolls to the very end.</summary>
    /// <param name="AVertical">True for vertical, False for horizontal.</param>
    procedure ScrollToEnd(AVertical: Boolean = True);
    /// <summary>Scrolls to the given offset. Clamped automatically if out of range.</summary>
    /// <param name="APos">Target offset (content coordinates).</param>
    /// <param name="AVertical">True for vertical, False for horizontal.</param>
    procedure ScrollToPos(APos: Integer; AVertical: Boolean = True);
    /// <summary>
    ///   Scrolls only as little as needed to bring the content span into view. Does nothing if already all
    ///   visible.
    /// </summary>
    /// <param name="AFrom">Start of the span (content coordinates).</param>
    /// <param name="ATo">End of the span (content coordinates).</param>
    /// <param name="AVertical">True for vertical, False for horizontal.</param>
    procedure ScrollIntoView(AFrom, ATo: Integer; AVertical: Boolean = True);

    /// <summary>
    ///   Position markers shown on the scroll bar track. An overview coordinate system (whole content maps to whole
    ///   track), so they need not be set again when scrolling.
    /// </summary>
    /// <param name="AVertical">True for the vertical scroll bar, False for the horizontal.</param>
    property ScrollMarks[AVertical: Boolean]: TScrollMarks read GetScrollMarks write SetScrollMarks;

    /// <summary>Callback giving a chance to draw on the scroll bar (two stages: before and after the thumb).</summary>
    property OnScrollBarDraw: TScrollMarkDrawEvent read GetOnMarkDraw write SetOnMarkDraw;
    /// <summary>
    ///   Shows the scroll hint window with the given text (beside the thumb). Hides it if the string is empty.
    ///   While dragging the thumb it is called automatically through <c>OnScrollHint</c>, so calling it directly is
    ///   for telling the position in other situations (search jumps etc.).
    /// </summary>
    /// <param name="AText">Text to show. Empty string hides the hint.</param>
    /// <param name="AVertical">The scroll bar to base it on (True if vertical).</param>
    procedure ShowScrollHint(const AText: string; AVertical: Boolean = True);
    /// <summary>Hides the scroll hint window. Does nothing if already hidden.</summary>
    procedure HideScrollHint;

    /// <summary>Called with the cause and position whenever scrolling occurs.</summary>
    property OnScrollInfo: TScrollInfoEvent read FOnScrollInfo write FOnScrollInfo;
    /// <summary>
    ///   Asks for the hint text of a scroll position. Called automatically while dragging the thumb; if the string is
    ///   not empty, a hint window is shown beside the thumb.
    /// </summary>
    property OnScrollHint: TScrollHintEvent read FOnScrollHint write FOnScrollHint;

    // IAccessibleScroll: the UIA Scroll pattern (IScrollProvider). Shared by all descendants.
    /// <summary>Reports the current scroll state (possibility, percent, view size) in the UIA convention
    /// (0 to 100).</summary>
    function  UIAScrollInfo: TUIAScrollInfo;
    /// <summary>Scrolls by the given increments.</summary>
    /// <param name="AHorz">Horizontal increment (saNoAmount = no change).</param>
    /// <param name="AVert">Vertical increment (saNoAmount = no change).</param>
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    /// <summary>Sets the scroll position by percent (0 to 100). Negative keeps that axis.</summary>
    /// <param name="AHorzPercent">Horizontal position (0 to 100); negative keeps it.</param>
    /// <param name="AVertPercent">Vertical position (0 to 100); negative keeps it.</param>
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    /// <summary>
    ///   Scrolls so the internal element is visible. The base has no concept of elements and is a no-op;
    ///   descendants with items (list, tree etc.) override it.
    /// </summary>
    /// <param name="AId">Id of the target element.</param>
    procedure UIAElementScrollIntoView(const AId: Integer); virtual;
    destructor Destroy; override;

    /// <summary>
    ///   Amount scrolled at once (logical px at 96 DPI). With <c>0</c> (default) the control decides.
    /// </summary>
    /// <remarks>
    ///   Corresponds to VCL's <c>TControlScrollBar.Increment</c>: in lists and inspectors that must scroll by rows,
    ///   put the row height. The value given is converted to the current DPI.
    /// </remarks>
    property ScrollStep: Integer read FScrollStep write FScrollStep default 0;
    /// <summary>When to show the scroll bars (always, only when needed, hidden).</summary>
    property ScrollBarVisible: TScrollBarVisible read GetScrollBarVisible write SetScrollBarVisible;
    /// <summary>
    ///   Lets content be scrolled by dragging with a finger on a touch screen (default True).
    /// </summary>
    /// <remarks>
    ///   Receives Windows' pan gesture (<c>GID_PAN</c>) and turns it into scrolling. Windows also produces and sends
    ///   inertia (gliding after lifting the finger) and the bounce at the boundaries.
    ///   <para>Warning: every control inheriting this (tree, list, viewers etc.) gets it; no need to turn it on per
    ///   control.</para>
    ///   <para>Warning: selecting by finger (tap) still arrives as mouse events. This switch intercepts only
    ///   the dragging.</para>
    /// </remarks>
    property TouchScroll: Boolean read FTouchScroll write FTouchScroll default True;
  end;

// re-exported so that enum members can be used without using Vcl.ScrollController directly in subclasses
const
  sbvNone       = Vcl.ScrollController.sbvNone;
  sbvVertical   = Vcl.ScrollController.sbvVertical;
  sbvHorizontal = Vcl.ScrollController.sbvHorizontal;
  sbvBoth       = Vcl.ScrollController.sbvBoth;

  { Warning: TScrollCause was re-exported as a type only, so its members could not be used:
    receiving OnScrollInfo and branching by cause required using Vcl.ScrollController directly.
    Lending a type requires lending its values too, to be usable. }
  sccProgram    = Vcl.ScrollController.sccProgram;
  sccWheel      = Vcl.ScrollController.sccWheel;
  sccArrow      = Vcl.ScrollController.sccArrow;
  sccTrackPage  = Vcl.ScrollController.sccTrackPage;
  sccThumbDrag  = Vcl.ScrollController.sccThumbDrag;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,    // Screen — 힌트 최대 폭 계산
  Vcl.Style,      // ResolveStyleColor — 시트 우선, 테마 폴백
  Vcl.Themes;      // Theme() — 스크롤바 스트립 배경색
{$ENDREGION}

const
  /// 스크롤 힌트 창과 스크롤바 사이 간격(px, 96DPI 기준).
  HINT_GAP = 6;
  /// 화살표 키 한 번의 스크롤 양(96DPI 논리 px). 휠 한 칸과 같은 감각으로 맞춘다.
  SCROLL_KEY_STEP = 40;

{$REGION 'TScrollStrip'}

constructor TScrollStrip.CreateFor(ABars: TScrollBars);
begin
  { Owner 를 호스트로 두어 수명은 호스트가 책임진다. Name 을 비워 두면 .dfm 스트리밍
    대상이 되지 않으므로(스트리밍은 이름 있는 컴포넌트만) 디자인타임에 새어 나가지 않는다. }
  inherited Create(ABars.FOwner);

  FBars := ABars;

  SetSubComponent(True);
  TabStop := False;

  { Parent 를 가장 먼저 지정한다 — 이후 SetBounds/Visible 이 핸들을 요구한다. }
  Parent := ABars.FOwner;
  Visible := False;
end;

procedure TScrollStrip.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FBars.FController) then
  begin
    FBars.FController.MouseEnter;
  end;
  Invalidate;
end;

procedure TScrollStrip.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FBars.FController) then
  begin
    FBars.FController.MouseLeave;
  end;
  Invalidate;
end;

function TScrollStrip.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  FBars.Sync;
  Result := FBars.FController.MouseWheel(AShift, AWheelDelta);
end;

procedure TScrollStrip.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 컨트롤러는 호스트 클라이언트 좌표로 계산하므로 스트립 원점만큼 되돌려 넘긴다.
    호스트의 MouseDown 이 아니라 컨트롤러로 곧장 보내는 이유는, 이 클릭이 호스트의
    항목 선택 같은 자체 로직까지 건드리면 안 되기 때문이다. }
  FBars.Sync;
  FBars.FController.MouseDown(AButton, AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  FBars.Sync;
  FBars.FController.MouseMove(AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBars.FController.MouseUp(AButton, AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 스트립은 불투명하다 — 띠에 걸친 자식은 여기서 잘려 보인다. 네이티브 스크롤바가
    논클라이언트 영역이라 자식이 잘려 보이던 것과 같은 결과다(의도한 동작). }
  D2D.FillRect(ClientRect, FBars.StripColor);

  { 호스트 클라이언트 좌표계로 옮겨 컨트롤러가 계산한 위치 그대로 그린다.
    반대쪽 바는 스트립 밖이라 윈도우 클리핑으로 잘린다. }
  D2D.TranslateBy(-Left, -Top);
  try
    FBars.Sync;
    FBars.FController.Paint(D2D);
  finally
    D2D.PopTransform;
  end;
end;

{$ENDREGION}

{$REGION 'TScrollBars'}

constructor TScrollBars.Create(AOwner: Vcl.Base.Controls.TControl; AController: TScrollController);
begin
  inherited Create;

  FOwner := AOwner;
  FController := AController;
end;

procedure TScrollBars.Sync;
begin
  if Assigned(FOnSync) then
  begin
    FOnSync();
  end;
end;

function TScrollBars.StripColor: TColor;
begin
  Result := if Assigned(FOnStripColor) then FOnStripColor() else Theme('bg');
end;

{ 바뀐 것이 있을 때만 옮기고 올린다. 주의: 그릴 때마다 불리는데 SetBounds·BringToFront 는 값이 같아도
  다시 그리기를 부른다 — 그냥 부르면 그리기가 끝없이 되풀이되고, 게시된 그리기에 밀려 마우스 입력이 오지 않는다. }
procedure PlaceStrip(AStrip: TControl; const ARect: TRect);
begin
  if AStrip.BoundsRect <> ARect then
  begin
    AStrip.SetBounds(ARect.Left, ARect.Top, ARect.Width, ARect.Height);
  end;

  AStrip.Visible := True;

  var LParent := AStrip.Parent;
  if Assigned(LParent) and (LParent.Controls[LParent.ControlCount - 1] <> AStrip) then
  begin
    { 띠가 둘이면 둘 다 맨 위일 수는 없다 — 위에 다른 띠만 있으면 그대로 둔다(번갈아 올리면 또 되풀이된다). }
    for var I := LParent.ControlCount - 1 downto 0 do
    begin
      if LParent.Controls[I] = AStrip then
      begin
        Exit;
      end;

      if not (LParent.Controls[I] is TScrollStrip) then
      begin
        Break;
      end;
    end;

    AStrip.BringToFront;
  end;
end;

procedure TScrollBars.PlaceOne(var AStrip: TScrollStrip; AVertical, AShown: Boolean);
begin
  if AShown then
  begin
    if not Assigned(AStrip) then
    begin
      AStrip := TScrollStrip.CreateFor(Self);
    end;

    { 띠 영역은 컨트롤러·렌더러에게 묻는다 — 모서리 겹침을 덜어 낸 자리이고, 확장(호버·끌기)
      중에는 안쪽으로 넓어진 자리다. 스트립은 제 창 밖에 그릴 수 없으므로 창 자체를 넓혀야
      넓어진 띠가 자식 위에 겹쳐 보인다. }
    PlaceStrip(AStrip, TScrollBarRenderer.ActiveBounds(FController.BarState(AVertical)));
  end
  else
  if Assigned(AStrip) then
  begin
    AStrip.Visible := False;
  end;
end;

procedure TScrollBars.Place;
begin
  { 스트립을 만들거나 옮기면 Parent 의 배치가 다시 돌고, 거기서 콘텐츠 크기를 재계산하며 여기로 되돌아온다 —
    재진입을 막는다. }
  if FPlacing or (csDestroying in FOwner.ComponentState) then
  begin
    Exit;
  end;

  FPlacing := True;
  try
    Sync;
    PlaceOne(FVStrip, True, FController.HasV);
    PlaceOne(FHStrip, False, FController.HasH);
  finally
    FPlacing := False;
  end;
end;

procedure TScrollBars.Hide;
begin
  if Assigned(FVStrip) then
  begin
    FVStrip.Visible := False;
  end;

  if Assigned(FHStrip) then
  begin
    FHStrip.Visible := False;
  end;
end;

procedure TScrollBars.Discard;
begin
  FreeAndNil(FVStrip);
  FreeAndNil(FHStrip);
end;

procedure TScrollBars.Invalidate;
begin
  if Assigned(FVStrip) and FVStrip.Visible then
  begin
    FVStrip.Invalidate;
  end;

  if Assigned(FHStrip) and FHStrip.Visible then
  begin
    FHStrip.Invalidate;
  end;
end;

function TScrollBars.PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;

  function Holds(AOuter, AInner: Vcl.Base.Controls.TControl): Boolean;
  begin
    while Assigned(AInner) and (AInner <> AOuter) do
    begin
      AInner := AInner.Parent;
    end;
    Result := Assigned(AInner);
  end;

begin
  var LPressed := FOwner.MouseTarget;
  { 바깥 상자를 누른 처리기가 칸으로 포커스를 옮긴 것은 누른 것이 아니다 }
  Result := Assigned(LPressed) and (LPressed <> FOwner) and Holds(FOwner, LPressed) and
    (Holds(ATarget, LPressed) or Holds(LPressed, ATarget));
end;

procedure TScrollBars.Reveal(ATarget: Vcl.Base.Controls.TControl; AWithGroups: Boolean; AMarginX, AMarginY: Integer);

  { 한 방향으로 얼마나 굴릴지. AStarts·AEnds 는 보일 것부터 바깥 묶음까지의 자리다 }
  function Delta(const AStarts, AEnds: TArray<Single>; AView, AMargin: Integer): Integer;
  begin
    { 포커스를 따라갈 때는 이미 다 보이면 그대로 둔다 }
    if AWithGroups and (AStarts[0] >= 0) and (AEnds[0] <= AView) then
    begin
      Exit(0);
    end;

    var LShown := 0;
    for var I := 1 to High(AStarts) do
    begin
      if AEnds[I] - AStarts[I] <= AView then
      begin
        LShown := I;
      end;
    end;

    { 끝이 보이는 만큼만 가되, 시작은 언제나 보인다 }
    var LStart := Floor(AStarts[LShown]) - AMargin;
    var LEnd := Ceil(AEnds[LShown]) + AMargin;
    Result := if LStart < 0 then LStart else Min(LStart, Max(0, LEnd - AView));
  end;

begin
  if not Assigned(ATarget) or (ATarget = FOwner) then
  begin
    Exit;
  end;

  Sync;

  { 막대의 자리는 보이는 곳이 아니다 }
  var LView := FController.ViewportRect;
  if FTakesRoom and FController.HasV then
  begin
    LView.Right := Min(LView.Right, FController.BarState(True).Bounds.Left);
  end;
  if FTakesRoom and FController.HasH then
  begin
    LView.Bottom := Min(LView.Bottom, FController.BarState(False).Bounds.Top);
  end;

  if LView.IsEmpty then
  begin
    { 아직 보이는 곳이 없다 — 크기를 모르고 굴리면 엉뚱한 데로 간다 }
    Exit;
  end;

  var LLefts, LTops, LRights, LBottoms: TArray<Single>;
  var LItem := ATarget;
  while Assigned(LItem) and (LItem <> FOwner) do
  begin
    var LHolder := LItem.Parent;

    if FHasKept and (LItem <> FInner) and ((LHolder = FInner) or (LHolder = FOwner)) and LItem.KeepsPlace then
    begin
      { 굴러가지 않는 것(메뉴 막대·상태 표시줄) 안의 것이다 }
      Exit;
    end;

    if (Length(LLefts) = 0) or (AWithGroups and (LItem <> FInner)) then
    begin
      LLefts := LLefts + [Single(0)];
      LTops := LTops + [Single(0)];
      LRights := LRights + [Single(LItem.Width)];
      LBottoms := LBottoms + [Single(LItem.Height)];
    end;

    { 안쪽 상자가 가린 데는 보일 수 없으니 자리로 치지 않는다 }
    for var I := 0 to High(LTops) do
    begin
      LLefts[I] := LLefts[I] + LItem.Left;
      LTops[I] := LTops[I] + LItem.Top;
      LRights[I] := LRights[I] + LItem.Left;
      LBottoms[I] := LBottoms[I] + LItem.Top;
      if (LHolder is TScrollControl) and (LHolder <> FOwner) then
      begin
        LLefts[I] := EnsureRange(LLefts[I], 0, LHolder.Width);
        LTops[I] := EnsureRange(LTops[I], 0, LHolder.Height);
        LRights[I] := EnsureRange(LRights[I], 0, LHolder.Width);
        LBottoms[I] := EnsureRange(LBottoms[I], 0, LHolder.Height);
      end;
    end;

    LItem := LHolder;
  end;

  if not Assigned(LItem) then
  begin
    Exit;
  end;

  for var I := 0 to High(LTops) do
  begin
    LLefts[I] := LLefts[I] - LView.Left;
    LTops[I] := LTops[I] - LView.Top;
    LRights[I] := LRights[I] - LView.Left;
    LBottoms[I] := LBottoms[I] - LView.Top;
  end;

  { 포커스를 따라갈 때는 막대를 쓰는 방향으로만 굴린다 }
  if not AWithGroups or (FController.ScrollBarVisible in [sbvVertical, sbvBoth]) then
  begin
    FController.OffsetY := FController.OffsetY + Delta(LTops, LBottoms, LView.Height, AMarginY);
  end;
  if not AWithGroups or (FController.ScrollBarVisible in [sbvHorizontal, sbvBoth]) then
  begin
    FController.OffsetX := FController.OffsetX + Delta(LLefts, LRights, LView.Width, AMarginX);
  end;
end;

{$ENDREGION}

{$REGION 'TScrollControl'}

/// <summary>
///   UIA 스크롤 퍼센트를 계산한다. 스크롤 여지(콘텐츠 - 뷰포트)가 없으면 -1
///   (UIA_ScrollPatternNoScroll)을 돌려 "이 축은 스크롤 불가"를 알린다.
/// </summary>
function ScrollPercentOf(AOffset, AContent, AViewport: Integer): Double;
begin
  var LMax := AContent - AViewport;
  if LMax <= 0 then
  begin
    Exit(-1);   // UIA_ScrollPatternNoScroll
  end;

  Result := EnsureRange(AOffset / LMax * 100, 0, 100);
end;

/// <summary>뷰포트가 콘텐츠에서 차지하는 비율(0~100). 콘텐츠가 뷰포트 이하면 100(전체가 보임).</summary>
function ViewSizeOf(AContent, AViewport: Integer): Double;
begin
  if (AContent <= 0) or (AViewport >= AContent) then
  begin
    Exit(100);
  end;

  Result := EnsureRange(AViewport / AContent * 100, 0, 100);
end;

/// <summary>UIA 스크롤 증분을 픽셀 델타로 환산한다. Large=뷰포트 1페이지, Small=그 1/8.</summary>
function ScrollDeltaOf(const AAmount: TUIAScrollAmount; AViewport: Integer): Integer;
begin
  var LLarge := Max(1, AViewport);
  var LSmall := Max(1, AViewport div 8);

  case AAmount of
    saSmallDecrement:
      Result := -LSmall;
    saLargeDecrement:
      Result := -LLarge;
    saSmallIncrement:
      Result := LSmall;
    saLargeIncrement:
      Result := LLarge;
  else
    Result := 0;   // saNoAmount
  end;
end;

procedure TScrollControl.SetEmptyText(const AValue: string);
begin
  if FEmptyText <> AValue then
  begin
    FEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TScrollControl.PaintEmptyText;
begin
  if (FEmptyText = '') or (D2D = nil) then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  D2D.DrawTextRect(ScrollViewportRect, FEmptyText, taCenter,
    Theme('text.secondary'), 1.0, MulDiv(6, CurrentPPI, 96), True);
end;

function TScrollControl.UIAScrollInfo: TUIAScrollInfo;
begin
  Result := Default(TUIAScrollInfo);

  var LView := ScrollViewportRect;

  Result.HorizontallyScrollable := ContentWidth > LView.Width;
  Result.VerticallyScrollable := ContentHeight > LView.Height;

  Result.HorizontalScrollPercent := ScrollPercentOf(ScrollLeft, ContentWidth, LView.Width);
  Result.VerticalScrollPercent := ScrollPercentOf(ScrollTop, ContentHeight, LView.Height);

  Result.HorizontalViewSize := ViewSizeOf(ContentWidth, LView.Width);
  Result.VerticalViewSize := ViewSizeOf(ContentHeight, LView.Height);
end;

procedure TScrollControl.UIAScroll(const AHorz, AVert: TUIAScrollAmount);
begin
  var LView := ScrollViewportRect;

  // SetScrollLeft/SetScrollTop 이 자체적으로 범위를 클램프한다.
  if AHorz <> saNoAmount then
  begin
    ScrollLeft := ScrollLeft + ScrollDeltaOf(AHorz, LView.Width);
  end;

  if AVert <> saNoAmount then
  begin
    ScrollTop := ScrollTop + ScrollDeltaOf(AVert, LView.Height);
  end;
end;

procedure TScrollControl.UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
begin
  var LView := ScrollViewportRect;

  // 음수(UIA_ScrollPatternNoScroll)는 해당 축 변경 없음.
  if AHorzPercent >= 0 then
  begin
    var LMax := Max(0, ContentWidth - LView.Width);
    ScrollLeft := Round(EnsureRange(AHorzPercent, 0, 100) / 100 * LMax);
  end;

  if AVertPercent >= 0 then
  begin
    var LMax := Max(0, ContentHeight - LView.Height);
    ScrollTop := Round(EnsureRange(AVertPercent, 0, 100) / 100 * LMax);
  end;
end;

procedure TScrollControl.UIAElementScrollIntoView(const AId: Integer);
begin
  // 베이스는 요소 개념이 없다 — 항목을 가진 파생(리스트·트리 등)이 오버라이드한다.
end;

constructor TScrollControl.Create(AOwner: TComponent);
begin
  inherited;


  FScroll := TScrollController.Create(Self);
  FScroll.OnScroll := ScrollNotify;
  FScroll.OnScrollInfo := ScrollInfoNotify;
  FBars := TScrollBars.Create(Self, FScroll);
  FBars.OnSync := SyncViewport;
  FBars.OnStripColor := StripColor;
  FScroll.MarkSender := Self;   // 이벤트 Sender 는 내부 컨트롤러가 아니라 이 컨트롤이어야 한다

  FAlternateRows := TAlternateRows.Create(Self);
  FAlternateRows.OnChange := AlternateRowsChanged;

  { 터치 끌기 스크롤은 기본으로 켠다 — 없던 동작이 생기는 것이라 기존 앱을 깨지 않는다. }
  FTouchScroll := True;
end;

procedure TScrollControl.WMGestureNotify(var AMsg: TMessage);
var
  LConfig: GESTURECONFIG;
begin
  inherited;

  if not FTouchScroll then
  begin
    Exit;
  end;

  { 주의: 이 메시지에 응답해 "무엇을 받겠다"고 알려야 팬이 온다 — 응답하지 않으면 윈도우가
    기본 구성(대개 팬 없음)을 쓰고, 손가락 끌기는 마우스 드래그로 변환돼 버린다.
    관성(GC_PAN_WITH_INERTIA)까지 켜면 손을 뗀 뒤 미끄러지는 것도 윈도우가 만들어 준다. }
  FillChar(LConfig, SizeOf(LConfig), 0);
  LConfig.dwID := GID_PAN;
  LConfig.dwWant := GC_PAN or GC_PAN_WITH_INERTIA or
    GC_PAN_WITH_SINGLE_FINGER_VERTICALLY or GC_PAN_WITH_SINGLE_FINGER_HORIZONTALLY;
  LConfig.dwBlock := GC_PAN_WITH_GUTTER;

  SetGestureConfig(Handle, 0, 1, @LConfig, SizeOf(GESTURECONFIG));

  AMsg.Result := 0;
end;

procedure TScrollControl.WMGesture(var AMsg: TMessage);
var
  LInfo: GESTUREINFO;
begin
  if not FTouchScroll then
  begin
    inherited;

    Exit;
  end;

  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(GESTUREINFO);

  if not GetGestureInfo(HGESTUREINFO(AMsg.LParam), LInfo) then
  begin
    inherited;

    Exit;
  end;

  { 주의: 넘긴 제스처의 핸들은 기본 처리(DefWindowProc)가 닫는다 — 여기서 또 닫으면 두 번 닫는다.
    그래서 넘기는 판단은 아래 try/finally <b>밖</b>에서 한다. }
  if LInfo.dwID <> GID_PAN then
  begin
    { 우리가 처리하지 않는 제스처는 기본 처리로 넘긴다(확대·회전 등). }
    inherited;

    Exit;
  end;

  try

    if (LInfo.dwFlags and GF_BEGIN) <> 0 then
    begin
      FPanActive := True;
      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end
    else
    if FPanActive then
    begin
      { 주의: 좌표는 <b>절대</b>값(스크린 기준)이다 — 이동량은 직전 값과의 차이로 낸다.
        손가락을 아래로 끌면 내용이 아래로 따라와야 하므로 스크롤 위치는 <b>반대</b>로 간다. }
      ScrollTop := ScrollTop - (LInfo.ptsLocation.y - FPanLastY);
      ScrollLeft := ScrollLeft - (LInfo.ptsLocation.x - FPanLastX);

      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end;

    if (LInfo.dwFlags and GF_END) <> 0 then
    begin
      FPanActive := False;
    end;

    AMsg.Result := 0;
  finally
    CloseGestureInfoHandle(HGESTUREINFO(AMsg.LParam));
  end;
end;

destructor TScrollControl.Destroy;
begin
  FreeAndNil(FHintWnd);
  FBars.FController := nil;
  FreeAndNil(FScroll);
  inherited;

  { 띠는 inherited 에서 풀린다 }
  FreeAndNil(FBars);

  { inherited 소멸 중 Paint 경로가 FAlternateRows 를 만질 수 있으므로 이후에 해제한다
    (TBorderedControl 의 FBorder 와 같은 순서). }
  FreeAndNil(FAlternateRows);
end;

procedure TScrollControl.AlternateRowsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TScrollControl.SetAlternateRows(const AValue: TAlternateRows);
begin
  FAlternateRows.Assign(AValue);
end;

{$REGION 'TAlternateRows'}
constructor TAlternateRows.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FColor := clNone;
  FEnabled := False;
  FInterval := 1;
end;

procedure TAlternateRows.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TAlternateRows.Assign(ASource: TPersistent);
begin
  if ASource is TAlternateRows then
  begin
    var LSrc := TAlternateRows(ASource);
    FColor := LSrc.FColor;
    FEnabled := LSrc.FEnabled;
    FInterval := LSrc.FInterval;
    Changed;
    Exit;
  end;

  inherited Assign(ASource);
end;

function TAlternateRows.ColorFor(AIndex: Integer; ADefault, AFallback: TColor): TColor;
begin
  Result := ADefault;

  if (not FEnabled) or (AIndex < 0) then
  begin
    Exit;
  end;

  { Interval 은 세터가 1 이상으로 보정하지만, dfm 스트리밍이 필드를 직접 채울 수 있어
    여기서도 방어한다(0 이면 div 0). }
  var LStep := FInterval;
  if LStep < 1 then
  begin
    LStep := 1;
  end;

  if (AIndex div LStep) mod 2 = 1 then
  begin
    if FColor <> clNone then
    begin
      Result := FColor;
    end
    else
    begin
      Result := AFallback;
    end;
  end;
end;

procedure TAlternateRows.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TAlternateRows.SetEnabled(const AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed;
  end;
end;

procedure TAlternateRows.SetInterval(const AValue: Integer);
begin
  var LNew := AValue;
  if LNew < 1 then
  begin
    LNew := 1;
  end;

  if FInterval <> LNew then
  begin
    FInterval := LNew;
    Changed;
  end;
end;
{$ENDREGION}

function TScrollControl.MaxScrollLeft: Integer;
begin
  SyncViewport;
  Result := FScroll.MaxOffsetX;
end;

function TScrollControl.MaxScrollTop: Integer;
begin
  SyncViewport;
  Result := FScroll.MaxOffsetY;
end;

procedure TScrollControl.ScrollToHome(AVertical: Boolean);
begin
  ScrollToPos(0, AVertical);
end;

procedure TScrollControl.ScrollToEnd(AVertical: Boolean);
begin
  SyncViewport;

  if AVertical then
  begin
    ScrollToPos(FScroll.MaxOffsetY, True);
  end
  else
  begin
    ScrollToPos(FScroll.MaxOffsetX, False);
  end;
end;

procedure TScrollControl.ScrollToPos(APos: Integer; AVertical: Boolean);
begin
  { 뷰포트를 먼저 맞춰야 클램프 기준(MaxOffset)이 현재 크기를 반영한다.
    범위를 벗어난 값은 컨트롤러가 알아서 자른다. }
  SyncViewport;

  if AVertical then
  begin
    FScroll.OffsetY := APos;
  end
  else
  begin
    FScroll.OffsetX := APos;
  end;
end;

procedure TScrollControl.ScrollIntoView(AFrom, ATo: Integer; AVertical: Boolean);
begin
  SyncViewport;

  if ATo < AFrom then
  begin
    var LSwap := AFrom;
    AFrom := ATo;
    ATo := LSwap;
  end;

  var LInfo := FScroll.ScrollInfo(AVertical);
  if LInfo.ViewSize <= 0 then
  begin
    Exit;
  end;

  { 이미 전부 보이면 그대로 둔다 — 불필요한 스크롤로 화면이 튀지 않게. }
  if (AFrom >= LInfo.Offset) and (ATo <= LInfo.Offset + LInfo.ViewSize) then
  begin
    Exit;
  end;

  { 위/왼쪽으로 벗어났으면 시작을 맞추고, 아래/오른쪽으로 벗어났으면 끝을 맞춘다.
    구간이 뷰포트보다 길면 시작을 맞추는 쪽이 쓸모 있다. }
  if (AFrom < LInfo.Offset) or (ATo - AFrom >= LInfo.ViewSize) then
  begin
    ScrollToPos(AFrom, AVertical);
  end
  else
  begin
    ScrollToPos(ATo - LInfo.ViewSize, AVertical);
  end;
end;

function TScrollControl.GetScrollMarks(AVertical: Boolean): TScrollMarks;
begin
  if AVertical then
  begin
    Result := FScroll.VMarks;
  end
  else
  begin
    Result := FScroll.HMarks;
  end;
end;

procedure TScrollControl.SetScrollMarks(AVertical: Boolean; const AValue: TScrollMarks);
begin
  if AVertical then
  begin
    FScroll.VMarks := AValue;
  end
  else
  begin
    FScroll.HMarks := AValue;
  end;

  Invalidate;
  InvalidateScrollStrips;
end;

function TScrollControl.GetOnMarkDraw: TScrollMarkDrawEvent;
begin
  Result := FScroll.OnMarkDraw;
end;

procedure TScrollControl.SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
begin
  FScroll.OnMarkDraw := AValue;
  Invalidate;
  InvalidateScrollStrips;
end;

{ 컨트롤러의 스크롤 알림을 그대로 올려 보내고, 드래그 중이면 힌트를 갱신한다. }
procedure TScrollControl.ScrollInfoNotify(ASender: TObject; const AInfo: TScrollEventInfo);
begin
  if Assigned(FOnScrollInfo) then
  begin
    FOnScrollInfo(Self, AInfo);
  end;

  if AInfo.Cause = sccThumbDrag then
  begin
    UpdateScrollHint(AInfo);
  end;
end;

procedure TScrollControl.UpdateScrollHint(const AInfo: TScrollEventInfo);
begin
  if not Assigned(FOnScrollHint) then
  begin
    Exit;
  end;

  var LText := '';
  FOnScrollHint(Self, AInfo, LText);
  ShowScrollHint(LText, AInfo.Vertical);
end;

procedure TScrollControl.ShowScrollHint(const AText: string; AVertical: Boolean);
begin
  if (AText = '') or (not HandleAllocated) then
  begin
    HideScrollHint;
    Exit;
  end;

  if not Assigned(FHintWnd) then
  begin
    FHintWnd := THintWindow.Create(Self);
  end;

  SyncViewport;

  var LRect := FHintWnd.CalcHintRect(Screen.Width div 3, AText, nil);
  var LThumb := FScroll.ThumbRect(AVertical);

  { 세로바는 <b>왼쪽</b>에, 가로바는 <b>위쪽</b>에 붙인다 — 스크롤바 자체와 마우스 커서를
    가리지 않는 쪽이다. }
  var LAnchor: TPoint;
  if AVertical then
  begin
    LAnchor := Point(ScrollBarBoundsRect.Right - EffectiveScrollBarWidth - LRect.Width - MulDiv(HINT_GAP, CurrentPPI, 96),
      (LThumb.Top + LThumb.Bottom) div 2 - LRect.Height div 2);
  end
  else
  begin
    LAnchor := Point((LThumb.Left + LThumb.Right) div 2 - LRect.Width div 2,
      ScrollBarBoundsRect.Bottom - EffectiveScrollBarWidth - LRect.Height - MulDiv(HINT_GAP, CurrentPPI, 96));
  end;

  LAnchor := ClientToScreen(LAnchor);
  LRect.SetLocation(LAnchor);

  FHintWnd.ActivateHint(LRect, AText);
end;

procedure TScrollControl.HideScrollHint;
begin
  if Assigned(FHintWnd) then
  begin
    FHintWnd.ReleaseHandle;
  end;
end;

function TScrollControl.ScrollStripBgColor: TColor;
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Result);
end;

function TScrollControl.StripColor: TColor;
begin
  Result := ScrollStripBgColor;
end;

procedure TScrollControl.SetScrollBarWindowed(AValue: Boolean);
begin
  if FScrollBarWindowed = AValue then
  begin
    Exit;
  end;

  FScrollBarWindowed := AValue;
  FBars.TakesRoom := AValue;

  if not FScrollBarWindowed then
  begin
    FBars.Discard;
  end;

  UpdateScrollStrips;
  Invalidate;
end;

procedure TScrollControl.UpdateScrollStrips;
begin
  if FScrollBarWindowed and HandleAllocated then
  begin
    FBars.Place;
  end;
end;

procedure TScrollControl.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 파괴 중(FreeAndNil(FScroll) 이후 inherited 가 핸들 소멸 시 발행하는 최종 CM_MOUSEENTER/LEAVE)
  // FScroll 이 nil 일 수 있으므로 가드한다.
  if Assigned(FScroll) then
    FScroll.MouseEnter;
end;

procedure TScrollControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
    FScroll.MouseLeave;
end;

function TScrollControl.ContentRect: TRect;
begin
  Result := ClientRect;
end;

function TScrollControl.ArrowKeysMoveSelection: Boolean;
begin
  Result := False;
end;

function TScrollControl.ScrollRowHeight: Integer;
begin
  Result := FScrollStep;
end;

procedure TScrollControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { AddKeyEvent 로 등록한 사용자 핸들러가 먼저다(베이스 KeyDown). 거기서 소비되면
    Key 가 0 이 되어 아래 표준 처리로 내려오지 않는다. }
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if Key = 0 then
  begin
    Exit;
  end;

  SyncViewport;

  { 지정한 값이 있으면 그것을, 없으면 기본 보폭을 쓴다. }
  var LStepBase := SCROLL_KEY_STEP;
  if FScrollStep > 0 then
  begin
    LStepBase := FScrollStep;
  end;

  var LStepY := MulDiv(LStepBase, CurrentPPI, 96);

  { 주의: <c>suRow</c> 면 한 걸음이 한 행이다 — 행 높이를 모르는 컨트롤은 그대로 픽셀이다. }
  if (FScrollUnit = suRow) and (ScrollRowHeight > 0) then
  begin
    LStepY := ScrollRowHeight;
  end;
  var LPageY := ScrollViewportRect.Height;
  var LHandled := True;

  { 주의: <b>방향키가 선택을 옮기는 컨트롤에서는 손대지 않는다</b> — 여기서 먹으면
    파생 클래스의 선택 이동이 <b>한 번도 돌지 않는다</b>(위 <c>ArrowKeysMoveSelection</c>
    주석 참조). <c>PageUp</c>·<c>Home</c> 등은 그대로 둔다 — 그쪽도 파생이 다루면
    <c>Key</c> 를 0 으로 만들어 두 번 처리되지 않는다. }
  if ArrowKeysMoveSelection and
     (Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT,
              VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) then
  begin
    Exit;
  end;

  case Key of
    VK_UP:
      begin
        ScrollTop := ScrollTop - LStepY;
      end;

    VK_DOWN:
      begin
        ScrollTop := ScrollTop + LStepY;
      end;

    VK_LEFT:
      begin
        ScrollLeft := ScrollLeft - LStepY;
      end;

    VK_RIGHT:
      begin
        ScrollLeft := ScrollLeft + LStepY;
      end;

    VK_PRIOR:
      begin
        ScrollTop := ScrollTop - LPageY;
      end;

    VK_NEXT:
      begin
        ScrollTop := ScrollTop + LPageY;
      end;

    VK_HOME:
      begin
        { Ctrl 조합만 처음/끝으로 — Home/End 단독은 파생(리스트·에디터)이 행 단위로
          쓰는 경우가 많아 가로채지 않는다. }
        if ssCtrl in Shift then
        begin
          ScrollTop := 0;
        end
        else
        begin
          LHandled := False;
        end;
      end;

    VK_END:
      begin
        if ssCtrl in Shift then
        begin
          ScrollTop := ContentHeight;
        end
        else
        begin
          LHandled := False;
        end;
      end;
  else
    begin
      LHandled := False;
    end;
  end;

  if LHandled then
  begin
    Key := 0;
  end;
end;

function TScrollControl.WantKeyDlgCode: Word;
begin
  { 화살표·PageUp/Down 을 폼의 포커스 네비게이션에 빼앗기지 않는다 — 그러지 않으면
    스크롤 컨트롤에서 위/아래 키가 다음 컨트롤로 포커스를 옮겨 버린다. }
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TScrollControl.DoEnter;
begin
  inherited;

  // 포커스를 얻으면 스크롤바를 표시한다(호버 없이도) — HasFocus setter 가 Invalidate 처리.
  FScroll.HasFocus := True;
end;

procedure TScrollControl.DoExit;
begin
  inherited;

  // 포커스를 잃으면 스크롤바영역 호버가 아닌 한 다시 숨긴다.
  FScroll.HasFocus := False;
end;

function TScrollControl.GetContentHeight: Integer;
begin
  Result := FScroll.ContentHeight;
end;

function TScrollControl.GetContentWidth: Integer;
begin
  Result := FScroll.ContentWidth;
end;

function TScrollControl.GetScrollBarAutoHide: Boolean;
begin
  Result := FScroll.AutoHide;
end;

function TScrollControl.GetScrollBarVisible: TScrollBarVisible;
begin
  Result := FScroll.ScrollBarVisible;
end;

function TScrollControl.GetScrollLeft: Integer;
begin
  Result := FScroll.OffsetX;
end;

function TScrollControl.GetScrollTop: Integer;
begin
  Result := FScroll.OffsetY;
end;

function TScrollControl.IsScrollBarHit(AX, AY: Integer): Boolean;
begin
  SyncViewport;
  Result := FScroll.IsScrollBarHit(AX, AY);
end;

function TScrollControl.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := not IsScrollBarHit(X, Y);
end;

function TScrollControl.IsScrollDragging: Boolean;
begin
  Result := FScroll.IsDragging;
end;

function TScrollControl.HasVScroll: Boolean;
begin
  Result := FScroll.HasV;
end;

function TScrollControl.HasHScroll: Boolean;
begin
  Result := FScroll.HasH;
end;

function TScrollControl.EffectiveScrollBarWidth: Integer;
begin
  if HandleAllocated then
  begin
    FScroll.PPI := CurrentPPI;
  end;

  Result := FScroll.EffectiveScrollBarWidth;
end;

procedure TScrollControl.InvalidateScrollStrips;
begin
  { 스트립 모드에서는 스크롤바가 호스트가 아니라 스트립 표면에 있으므로 별도로 무효화한다. }
  FBars.Invalidate;
end;

procedure TScrollControl.ScrollNotify(Sender: TObject);
begin
  { 주의: <b>스크롤됐으면 <u>다시 그린다</u>.</b> 이 줄이 없으면 오프셋은 바뀌는데
    화면이 그대로여서 <b>휠이 안 먹는 것처럼</b> 보인다.
    주의: <c>Scrolled</c> 는 <b>서브클래스의 추가 훅</b>이지 다시 그리는 자리가 아니다 —
      기본이 no-op 이라 그것을 재정의하지 않은 컨트롤(<c>THtmlViewer</c> 등)은
      거기에 기대면 <b>영영 다시 그려지지 않는다</b>.
    주의: 두 번 불러도 <c>Invalidate</c> 는 무효 영역을 표시할 뿐이라 <c>WM_PAINT</c> 는
      한 번만 온다 — 이미 <c>Scrolled</c> 에서 그리던 컨트롤에도 부담이 없다. }
  Invalidate;

  Scrolled;

  InvalidateScrollStrips;
end;

procedure TScrollControl.Scrolled;
begin
  { 서브클래스에서 오버라이드 — 기본 no-op }
end;

procedure TScrollControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  SyncViewport;
  FScroll.MouseDown(AButton, AShift, AX, AY);
end;

procedure TScrollControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  SyncViewport;
  FScroll.MouseMove(AShift, AX, AY);
end;

procedure TScrollControl.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  FScroll.MouseUp(AButton, AShift, AX, AY);

  { 화살표를 누르는 동안 캡처가 호스트에 걸려 있으므로, 스트립 대신 여기로 오는
    MouseUp 에서도 눌림 강조를 지워 준다. }
  InvalidateScrollStrips;

  { 드래그가 끝나면 스크롤 힌트를 거둔다. }
  HideScrollHint;
end;

procedure TScrollControl.PaintScrollBars;
begin
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  PaintScrollBars(D2D);
  D2D.EndDraw;
end;

procedure TScrollControl.PaintScrollBars(AD2D: TD2DCanvas);
begin
  SyncViewport;

  { 스트립 윈도우가 그리는 모드에서는 호스트 표면에 겹쳐 그리지 않는다. 어차피 자식에게
    가려질 그림이고, 스트립과 이중으로 그리면 알파가 두 번 먹어 색이 진해진다. }
  if FScrollBarWindowed then
  begin
    UpdateScrollStrips;
    Exit;
  end;

  FScroll.Paint(AD2D);
end;

procedure TScrollControl.SetContentSize(AWidth, AHeight: Integer);
begin
  SyncViewport;
  FScroll.SetContentSize(AWidth, AHeight);
end;

procedure TScrollControl.SetScrollBarAutoHide(AValue: Boolean);
begin
  FScroll.AutoHide := AValue;
  Invalidate;
end;

procedure TScrollControl.SetScrollBarVisible(AValue: TScrollBarVisible);
begin
  FScroll.ScrollBarVisible := AValue;
end;

procedure TScrollControl.SetScrollLeft(AValue: Integer);
begin
  FScroll.OffsetX := AValue;
end;

procedure TScrollControl.RevealChild(AChild: TControl);
begin
  RevealInside(AChild);
end;

function TScrollControl.PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;
begin
  Result := FBars.PressedByMouse(ATarget);
end;

procedure TScrollControl.RevealInside(ATarget: Vcl.Base.Controls.TControl);
begin
  { 창이 있어야 보이는 곳의 크기를 안다(SyncViewport) }
  HandleNeeded;
  FBars.Reveal(ATarget, True);
end;

procedure TScrollControl.SetScrollTop(AValue: Integer);
begin
  FScroll.OffsetY := AValue;
end;

function TScrollControl.ScrollViewportRect: TRect;
begin
  Result := ClientRect;
end;

function TScrollControl.ScrollBarBoundsRect: TRect;
begin
  // 기본: 뷰포트와 동일(바가 뷰포트 가장자리에 그려짐). 메모처럼 텍스트 패딩과
  // 분리해 가장자리에 붙이려는 컨트롤이 오버라이드한다.
  Result := ScrollViewportRect;
end;

procedure TScrollControl.SyncViewport;
begin
  { 핸들 없으면 ScrollViewportRect(ClientRect) 접근이 핸들을 강제 생성 → 부모 미설정 시
    "no parent window". 뷰포트는 Paint 에서 재동기되므로 핸들 있을 때만 동기화한다. }
  if HandleAllocated then
  begin
    { PPI 를 현재 DPI 로 갱신 — DPI 변경 시 ChangeScale 이 재렌더를 유발하고 Paint 가
      SyncViewport 를 호출하므로 별도 WM_DPICHANGED 처리 없이도 자동 갱신된다. }
    FScroll.PPI := CurrentPPI;
    FScroll.SetViewport(ScrollViewportRect);
    FScroll.SetBarBounds(ScrollBarBoundsRect);   // 바 영역(가장자리)을 별도 지정
  end;
end;

function TScrollControl.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 델파이 순서: 이벤트(OnMouseWheel, 이어서 OnMouseWheelDown·Up)가 먼저다 — 처리했다고 하면 굴리지 않는다.
    주의: 굴린 뒤에 물으면 처리기가 Handled 로 막을 수 없고, 굴릴 수 있는 동안에는 이벤트가 아예 오지 않는다. }
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if not Result then
  begin
    SyncViewport;
    Result := FScroll.MouseWheel(AShift, AWheelDelta);
  end;
end;
{$ENDREGION}


end.
