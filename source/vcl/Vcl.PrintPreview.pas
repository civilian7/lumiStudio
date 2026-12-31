/// <summary>
///   The library's shared print preview window. Anything that implements <see cref="IPrintable"/>, whether a grid,
///   a memo or a chart, is previewed and printed in the same window.
/// </summary>
/// <remarks>
///   Warning: preview and printing use the same render path (<c>TPrintJob.RenderPageToDC</c>). Redrawing
///   separately for the preview would let screen and paper diverge, and that does not show until the paper is
///   printed. The layout is the same because pagination and drawing are all done in 96 DPI logical units, and
///   resolution is used only for scaling the canvas.
///   <para>Warning: pages are drawn at exactly the size shown on screen. Rendering at printer resolution
///   (600 dpi) and shrinking to screen size is a 6:1 reduction, and D2D bitmap interpolation is <c>LINEAR</c>
///   (2x2 taps), so thin strokes drop out of sampling and text becomes rough. Drawing at screen size lets
///   DirectWrite anti-alias at that size, giving the same sharpness as screen rendering, and the bitmap shrinks
///   from 139 MB (A4 at 600 dpi) to a few MB.</para>
///   <para>In return, a change of zoom requires redrawing. Redrawing on every step of a continuous action (wheel
///   zoom, window resize) stutters, so requests are collected by a timer and drawn once; meanwhile the previous
///   bitmap is shown stretched, so the action is still immediate.</para>
/// </remarks>
unit Vcl.PrintPreview;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,   { TObjectList: thumbnail cache }
  Winapi.Windows,   { HWND: used in the placement argument. Warning: keep it before Vcl.Graphics:
                      the unit listed later wins, so placed after, Winapi's tagBITMAP
                      hides Vcl's TBitmap and FPageBmp breaks entirely. }
  Winapi.Messages,  { WM_KEYDOWN: keys are received at the window }
  Winapi.D2D1,      { ID2D1Bitmap: the rendered page is uploaded to the GPU once and reused }
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.ExtCtrls,
  Vcl.Controls,           { TBorderedControl: ancestor of the panel that holds the paper and thumbnails }
  Vcl.Bar,
  Vcl.Forms,
  Vcl.Direct2D,       { TD2DCanvas: the paper shadow is drawn directly }
  Vcl.Printers,
  Vcl.Panel,
  Vcl.RangeControls,  { TSlider: zoom bar in the status bar }
  Vcl.ScrollBox,
  Vcl.StatusBar,
  Vcl.UIAProvider;    { IAccessibleControl: accessibility contract }
{$ENDREGION}

type
  /// <summary>Preview zoom mode.</summary>
  TPreviewZoom = (
    /// <summary>Automatic so that the whole page fits in the window.</summary>
    pzFitPage,
    /// <summary>Automatic so that the page width matches the window width.</summary>
    pzFitWidth,
    /// <summary>Zoom chosen by the user.</summary>
    pzCustom
  );

  /// <summary>Where and at what size to show the preview window.</summary>
  /// <remarks>
  ///   Warning: each shell wants a different spot: some apps center it on the main window, some use the last
  ///   position, and MDI or docking shells need their own window as parent. Only the side that shows the window
  ///   knows, so the component does not decide but receives it.
  ///   Warning: <c>Maximized</c> beats <c>UseBounds</c>. Coordinates mean nothing when maximized, but
  ///   <c>Bounds</c> is still planted as the position to return to when the window is restored.
  /// </remarks>
  TPrintPreviewPlacement = record
    /// <summary>
    ///   Handle of the owner (popup parent) window. <c>0</c> uses the application default.
    /// </summary>
    /// <remarks>
    ///   Warning: it does not embed as a child; the parent of a modal dialog means its owner.
    ///   A handle that cannot be traced back to a VCL form (another process, non-VCL) is ignored.
    /// </remarks>
    ParentHandle: HWND;
    /// Position and size to show at (screen coordinates). Used only when <c>UseBounds</c> is True.
    Bounds: TRect;
    /// Whether to use <c>Bounds</c>. If False, shown centered on the main window at the default size.
    UseBounds: Boolean;
    /// Whether to show maximized.
    Maximized: Boolean;
    /// <summary>Whether to hide the minimize and maximize buttons. Default False (both shown).</summary>
    /// <remarks>
    ///   Warning: hiding a button blocks the action itself: the system menu item disappears too and double-click
    ///   maximize does not work. Used by shells that keep the window size fixed.
    ///   Warning: together with <c>Maximized</c> it means "open maximized and cannot be restored"; the caller
    ///   judges whether that combination is intended.
    /// </remarks>
    NoMinMax: Boolean;
    /// <summary>The default placement with nothing specified.</summary>
    class function Default: TPrintPreviewPlacement; static;
  end;

  /// <summary>A panel that only puts one already rendered bitmap on screen (preview only).</summary>
  /// <remarks>
  ///   Warning: why <c>TImageBox</c> is not used: it is a control that deals with file formats, so it drags the
  ///   native codec (<c>lumiimage.dll</c>) into the link. All the preview wants is to put pixels already in memory
  ///   on screen, yet doing it that way encoded the bitmap into a stream and immediately decoded it. Also, the
  ///   DLL is a delayed import, so nothing happens until the preview is opened, the classic "works on my
  ///   computer".
  ///   <para>Warning: it does not own the bitmap. The side that renders (the form) creates and frees it. If only
  ///   the content was changed and redrawn, notify with <see cref="BitmapChanged"/>.</para>
  ///   <para>Warning: it caches the GPU bitmap. Uploading the source every time means uploading a whole A4 page on
  ///   each scroll. It is recreated only when the source changes and when the device is lost; omitting the latter
  ///   makes just the picture disappear after a GPU reset.</para>
  /// </remarks>
  TPreviewSheet = class(TBorderedControl, IAccessibleControl)
  private
    FBitmap: TBitmap;
    FCache: ID2D1Bitmap;
    FCacheGen: Cardinal;
    FCacheStamp: Integer;
    FDescription: string;
    FStamp: Integer;
    function  EnsureCache: Boolean;
    procedure SetBitmap(const AValue: TBitmap);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Announces that the source's content changed (when the same object was drawn again).</summary>
    procedure BitmapChanged;

    { IAccessibleControl: a single picture. The only thing to read is <see cref="Description"/>. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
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

    /// <summary>The picture to show. Not owned; whoever created it frees it.</summary>
    property Bitmap: TBitmap read FBitmap write SetBitmap;
    /// <summary>Description read by screen readers; the side placing the picture writes it, like "3 / 12
/// pages".</summary>
    /// <remarks>
    ///   Warning: this panel does not know what it is showing; it only receives pixels.
    ///   If left empty, a screen reader sees a nameless picture, with no way to tell what page it is or what is
    ///   being previewed. Write it again whenever the page changes.
    /// </remarks>
    property Description: string read FDescription write FDescription;
  end;

  /// <summary>The shared print preview window.</summary>
  TPrintPreviewForm = class(TForm)
  private
    FDoc: IPrintable;
    FOptions: TPrintOptions;
    FPageInfo: TPrintPageInfo;
    FPageNo: Integer;
    FPageCount: Integer;
    FOnPageChanged: TNotifyEvent;
    FPageBmp: TBitmap;
    FDispW: Double;
    FDispH: Double;
    FRasterScale: Double;
    FZoom: Double;
    FZoomMode: TPreviewZoom;

    FToolBar: TToolBar;
    /// <summary>Page number between the navigation buttons (<c>1 / 12</c>).</summary>
    FPageText: TToolText;
    FScroll: TScrollBox;
    /// <summary>Scroll box holding the thumbnail strip on the left. Hidden by default.</summary>
    FThumbBox: TScrollBox;
    FHostPanel: TPanel;
    /// <summary>A single picture holding the whole thumbnail strip.</summary>
    /// <remarks>
    ///   Warning: there is no control per page. For a 200-page document, 200 controls make creation, layout and
    ///   drawing all 200 times heavier. With the strip merged into one image, scrolling and click detection work
    ///   with the existing code (the same structure as the main page).
    /// </remarks>
    FThumbView: TPreviewSheet;
    FThumbBmp: TBitmap;
    /// <summary>The original thumbnail per page. The highlight is not baked in here.</summary>
    /// <remarks>
    ///   Warning: baking the highlight into the original would require rendering everything again on every page
    ///   change. Leaving the original and adding the border only when composing makes a page move just a few
    ///   blits.
    /// </remarks>
    FThumbCache: TObjectList<TBitmap>;
    FThumbsVisible: Boolean;
    FPageView: TPreviewSheet;
    FStatus: TStatusBar;
    FRasterTimer: TTimer;
    /// <summary>Whether two pages are shown side by side.</summary>
    /// <remarks>
    ///   Warning: there are not two sheets; both are rendered into one bitmap. Doubling the paper surface would
    ///   double all the scroll, zoom and position math. In the current structure <c>FPageBmp</c> is the only
    ///   picture placed on screen, and drawing the left and right pages side by side inside it lets zoom, scroll
    ///   and fit work with the existing code.
    ///   Warning: with an odd page count the last right side is blank; a nonexistent page is not drawn.
    /// </remarks>
    FTwoPage: Boolean;
    /// <summary>The bar held by the zoom cell of the status bar. Borrowed: that side frees it.</summary>
    FZoomSlider: TSlider;
    /// Warning: whether the bar is being moved by code. Treating the OnChange that arrives then as feedback would
    /// make the zoom wobble by itself (bar -> zoom -> bar -> ...).
    FZoomSyncing: Boolean;
    /// Collected fraction of wheel turns beyond the paper's end; when a full notch accumulates, the page turns.
    FTurnWheel: Integer;
    FPlacement: TPrintPreviewPlacement;

    procedure BuildPage;
    /// <summary>Renders the page bitmap again at the resolution matching the current zoom.</summary>
    procedure BuildRaster;
    /// <summary>How many screen pixels one unit of logical coordinates is (reflects monitor DPI).</summary>
    function  DisplayScale: Double;
    procedure RasterTimerTick(ASender: TObject);
    /// <summary>Schedules re-rendering when the zoom changed (collects continuous actions and renders once).</summary>
    procedure ScheduleRaster;
    /// <summary>Returns the current zoom (computed from the window size in automatic modes).</summary>
    function  EffectiveZoom: Double;
    procedure DoCloseView;
    procedure DoFirst;
    procedure DoFitPage;
    procedure DoFitWidth;
    procedure DoLast;
    procedure DoNext;
    procedure SetPageNo(AValue: Integer);
    procedure DoPrev;
    /// <summary>Changes the page and shows the top (or bottom) end of it.</summary>
    procedure ShowPage(APageNo: Integer; AAtEnd: Boolean = False);
    /// <summary>Goes to the next (1) or previous (-1) page, by spread in two-page view. Nothing happens if there is
/// no page to turn to.</summary>
    procedure TurnPage(AStep: Integer; AAtEnd: Boolean);
    procedure DoPrint;
    /// <summary>Exports the document to a file with a registered filter.</summary>
    /// <remarks>
    ///   Warning: goes through <c>TPrintExport.Execute</c>; calling a filter directly would drop the output
    ///   permission check and the stamp entirely (that is why that path was made).
    /// </remarks>
    procedure DoExport;
    /// <summary>Opens and closes the thumbnail panel.</summary>
    procedure DoToggleThumbs;
    /// <summary>Renders a thumbnail for each page into the cache (expensive; only when the panel opens).</summary>
    procedure BuildThumbs;
    /// <summary>Composes one strip from the cache and the current page highlight and puts it on screen
/// (cheap).</summary>
    procedure ComposeThumbs;
    /// <summary>Renders again if the page count changed; otherwise only moves the highlight.</summary>
    procedure UpdateThumbs;
    procedure ClearThumbCache;
    /// <summary>Height of one thumbnail cell (picture + page number + gap). Actual screen pixels.</summary>
    function  ThumbCellHeight: Integer;
    { Number of pages placed in the thumbnail strip: the smaller of the rendering cap and the strip bitmap's height cap. }
    function  ThumbStripPages: Integer;
    /// <summary>Moves to the page whose thumbnail was clicked.</summary>
    /// <param name="ASender">The thumbnail image.</param>
    /// <param name="AButton">The button pressed.</param>
    /// <param name="AShift">Modifier keys.</param>
    /// <param name="AX">X within the image.</param>
    /// <param name="AY">Y within the image; this value determines the page.</param>
    procedure ThumbMouseDown(ASender: TObject; AButton: TMouseButton;
      AShift: TShiftState; AX, AY: Integer);
    /// <summary>Toggles between one-page and two-page view.</summary>
    procedure DoToggleTwoPage;
    /// <summary>Size (logical) of the paper surface placed on screen now. In two-page view, twice the width plus the
/// gap.</summary>
    /// <param name="AW">Surface width.</param>
    /// <param name="AH">Surface height.</param>
    procedure SheetSize(out AW, AH: Double);
    /// <summary>Number of the left page in two-page view (the odd page). <c>FPageNo</c> as is in one-page
/// view.</summary>
    function  LeftPageNo: Integer;
    procedure DoZoom100;
    procedure DoZoomIn;
    procedure DoZoomOut;
    procedure ScrollResize(ASender: TObject);
    /// <summary>Applies the received placement to the window (once, before <c>ShowModal</c>).</summary>
    procedure ApplyPlacement;
    /// <summary>Applies the zoom when the zoom bar is dragged.</summary>
    procedure ZoomSliderChange(ASender: TObject);
    /// <summary>Lays a shadow behind the paper so that it looks raised from the background.</summary>
    /// <param name="ASender">The scroll box being painted.</param>
    /// <param name="AD2D">The canvas to draw on.</param>
    procedure PaintPageShadow(ASender: TObject; AD2D: TD2DCanvas);
    procedure SetZoomMode(AMode: TPreviewZoom; AZoom: Double);
    /// <summary>Moves the scroll by a delta. Clamped to the range.</summary>
    /// <param name="ADelta">Amount to move (positive = down/right).</param>
    /// <param name="AVertical">True for vertical, False for horizontal.</param>
    procedure ScrollBy(ADelta: Integer; AVertical: Boolean);
    /// <summary>
    ///   Moves down (positive) or up (negative) within the paper. If already at that end, goes on to the top of the
    ///   next page or the bottom of the previous page.
    /// </summary>
    procedure ScrollOrTurn(ADelta: Integer);
    /// <summary>Wheel over the scroll box: follows the window's rules (page turn, zoom) before the box scrolls by
/// itself.</summary>
    procedure ScrollWheel(ASender: TObject; AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint;
      var AHandled: Boolean);
    procedure TurnWheel(AShift: TShiftState; AWheelDelta: Integer);
    /// <summary>True if the key was used to move the paper.</summary>
    function  PageKey(AKey: Word): Boolean;
    /// <summary>Fits the paper's size and position to the zoom.</summary>
    /// <param name="AAnchor">The point to keep in place when the size changes: from 0 (top left) through
    /// 0.5 (center) to 1 of the visible area.</param>
    procedure UpdatePageExtent(AAnchor: Double = 0);
    procedure UpdateStatus;
    procedure WMKeyDown(var AMessage: TWMKey); message WM_KEYDOWN;
  protected
    procedure CreateControls; override;

    /// <summary>
    ///   Wheel handling: scroll, <c>Shift</c>+wheel horizontally, <c>Ctrl</c>+wheel zooms. Turning further past
    ///   the paper's end turns the page.
    /// </summary>
    /// <param name="AShift">Modifier key state.</param>
    /// <param name="AWheelDelta">Wheel delta (120 per notch).</param>
    /// <param name="AMousePos">Mouse position in screen coordinates (unused).</param>
    /// <returns>True if handled.</returns>
    /// <remarks>
    ///   Warning: received at the form. Wheel messages go to the focused control, and in the preview a toolbar
    ///   button usually holds the focus, so they never reach the scroll box. Receiving at the form moves the paper
    ///   wherever the cursor is in the window.
    /// </remarks>
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
  public
    /// <summary>Stores the document to preview, the print options and the window placement, and resets to the first
/// page in whole-page fit mode.</summary>
    constructor CreateFor(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const APlacement: TPrintPreviewPlacement); reintroduce;
    destructor Destroy; override;

    /// <summary>Shows the preview window modally.</summary>
    /// <param name="ADoc">The document to preview. Does nothing if nil.</param>
    /// <param name="AOptions">Margins and title.</param>
    class procedure Execute(const ADoc: IPrintable; const AOptions: TPrintOptions); overload;

    /// <summary>Shows the preview window modally with position, size and parent specified.</summary>
    /// <param name="ADoc">The document to preview. Does nothing if nil.</param>
    /// <param name="AOptions">Margins and title.</param>
    /// <param name="APlacement">Position, size, maximized and parent handle.</param>
    class procedure Execute(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const APlacement: TPrintPreviewPlacement); overload;

    /// <summary>Shows the preview with only the title given and defaults for the rest.</summary>
    /// <param name="ADoc">The document to preview.</param>
    /// <param name="ATitle">Document title.</param>
    class procedure Execute(const ADoc: IPrintable; const ATitle: string = ''); overload;

    /// <summary>The toolbar; the host can append its own items.</summary>
    /// <remarks>Warning: use it inside <see cref="RegisterExtender"/>. Outside of it, it does not exist yet or is
    /// already gone.</remarks>
    property ToolBar: TToolBar read FToolBar;

    /// <summary>The status bar; the host can append its own cells.</summary>
    property StatusBar: TStatusBar read FStatus;

    /// <summary>The left spot where a host panel can be attached (empty with width 0 by default).</summary>
    /// <remarks>
    ///   Warning: put side panels such as an outline or thumbnails here. It shows when given a width and a child;
    ///   left empty it takes no space.
    /// </remarks>
    property HostPanel: TPanel read FHostPanel;

    /// <summary>The document to preview. Used by a host to get its own back.</summary>
    property Doc: IPrintable read FDoc;

    /// <summary>The page being viewed (from 1). Assigning a value goes to that page.</summary>
    /// <remarks>
    ///   Warning: without this in the extension contract, side panels are useless. Outlines, thumbnails and search
    ///   results all come down to "click to go to that page", and if a hook has no way to turn pages it can only
    ///   show a list and do nothing.
    ///   Warning: out-of-range values are clamped; better than breaking the window because the host computed
    ///   slightly wrong.
    /// </remarks>
    property PageNo: Integer read FPageNo write SetPageNo;

    /// <summary>Total page count, as returned by <c>PreparePrint</c>.</summary>
    property PageCount: Integer read FPageCount;

    /// <summary>Tells that the document changed, so it is recalculated and redrawn.</summary>
    /// <remarks>
    ///   <para>Warning: this is the last piece of the extension contract. A feature that changes the document from
    ///   a side panel or toolbar button (watermark, page setup, data refresh) needs a way to ask for
    ///   recalculation after the change. Without it the host changes the document while the screen stays old, and
    ///   to the user "nothing happens when pressed".</para>
    ///
    ///   <para>Warning: the thumbnail cache is discarded first; otherwise only the side thumbnails would show the
    ///   old pages. A mismatch between the body and the thumbnails is harder to notice than being simply
    ///   wrong.</para>
    ///
    ///   <para>Warning: the page being viewed is kept, but pulled into range if the page count shrank.</para>
    /// </remarks>
    procedure ReloadDoc;

    /// <summary>Called after the page changes or is recalculated.</summary>
    /// <remarks>
    ///   Warning: this is the only way a side panel learns the current page. There are four ways to change the
    ///   page (next, previous, <see cref="PageNo"/>, <see cref="ReloadDoc"/>) and a side panel knows only the ones
    ///   it called; it does not know about pages turned from the toolbar, so its display would silently drift.
    ///   Warning: it also reports when the window first appears. The extension hook is called before
    ///   <c>BuildPage</c>, when there is neither a page count nor a page plan, so filling the screen with values
    ///   read inside the hook always leaves it empty.
    ///   Warning: assign it inside <see cref="RegisterExtender"/>.
    /// </remarks>
    property OnPageChanged: TNotifyEvent read FOnPageChanged write FOnPageChanged;
  end;

type
  /// <summary>Extension hook called after the preview window has been fully built.</summary>
  /// <param name="AForm">The preview window just built.</param>
  TPrintPreviewExtender = reference to procedure(AForm: TPrintPreviewForm);

/// <summary>Registers a hook for adding host features to the preview window.</summary>
/// <param name="AExtender">Called right after the window is created. <c>nil</c> unregisters.</param>
/// <remarks>
///   <para>Warning: why a hook: the report preview is a superset with outline, thumbnails, find, tabs and in-place
///   editing, so the shared window cannot contain all of that. Conversely, if the report keeps using its own
///   window, the product is left with two previews. With a hook there is one shell and the features are brought by
///   whoever adds them, the way this repository already does it in the designer
///   (the SCRToolbarFactory family).</para>
///
///   <para>Warning: it is global and there is only one. No competition between several hosts is set up; if that is
///   ever needed, it becomes a list then. Nothing happens if none is registered.</para>
/// </remarks>
procedure RegisterPreviewExtender(const AExtender: TPrintPreviewExtender);

/// <summary>
///   Guesses the standard paper name from the physical size (mm). Empty string if not recognized.
/// </summary>
/// <param name="AWidthMM">Paper width (mm).</param>
/// <param name="AHeightMM">Paper height (mm).</param>
/// <returns>A standard name such as 'A4' or 'Letter', or an empty string.</returns>
/// <remarks>
///   Matching by size instead of digging out the driver's <c>dmPaperSize</c> gives an answer the same way even
///   without a printer (assumed paper). The ±3 mm tolerance absorbs drivers reporting slightly different
///   printable areas.
/// </remarks>
function PaperName(AWidthMM, AHeightMM: Double): string;

/// <summary>Asks for the file format and path with a save dialog and exports the document; shared by the preview
/// window's "To file" and the print action.</summary>
/// <remarks>If PDF export is registered, it is chosen as the default format. Shows a warning if there is no page
/// to export.</remarks>
/// <param name="ADoc">The document to export. Does nothing if nil.</param>
/// <param name="AOptions">Job settings such as margins and title.</param>
/// <param name="AOwner">Owner of the dialog. May be nil.</param>
/// <returns>Number of files written. 0 if canceled or there is no format.</returns>
function ExportPrintable(const ADoc: IPrintable; const AOptions: TPrintOptions;
  AOwner: TComponent = nil): Integer;

resourcestring
  SPrintPreviewExpandHookFailedFormat = '미리보기 확장 훅 실패: %s: %s';
  SPrintPreviewPageViewDescriptionFormat = '%d / %d 페이지 미리보기';
  SPrintPreviewThumbViewDescriptionFormat = '축소판 %d장, 지금 %d쪽';

implementation

{$R *.form}


{$REGION 'uses'}
uses
  System.Math,
  Vcl.Dialogs,      { ofOverwritePrompt — TOpenOption 값은 여기 있다 }
  Vcl.ScrollBarRenderer,   { BarThickness — 막대가 설 자리 }
  Vcl.ScrollController,    { sbvBoth }
  Vcl.BitmapRaster,   { FillBitmap32 — GDI 없이 DIB 단색 채우기 }
  Vcl.PrintExport,    { 내보내기가 지나는 단 하나의 통로 }
  Vcl.TaskDialog,     { ShowWarningMessage }
  System.Log,            { 확장 훅이 실패해도 창은 떠야 한다 — 사유는 로그로 }
  Vcl.Themes,          { BlendColor — 레일 바탕을 본문보다 어둡게 섞는다 }
  System.Lang;
{$ENDREGION}

var
  { 주의: 전역이고 하나뿐이다 — 여러 호스트가 경쟁하는 상황을 만들지 않는다. }
  GPreviewExtender: TPrintPreviewExtender = nil;

procedure RegisterPreviewExtender(const AExtender: TPrintPreviewExtender);
begin
  GPreviewExtender := AExtender;
end;

const
  CZoomMin = 0.1;
  CZoomMax = 4.0;
  CZoomStep = 1.25;
  CPagePad = 12;      { 종이 둘레 여백(96DPI 논리값 — 화면에서는 Sc 로 올린다. 두 장 사이 간격은 문서 단위로 쓴다) }
  { 축소판 — 전부 96DPI 논리값. }
  CThumbW = 96;          { 축소 그림 폭 — 세로 종이가 잘리지 않게 작게 잡는다 }
  CThumbGap = 10;        { 칸 사이 여백 }
  CThumbLabelH = 15;     { 쪽 번호 줄 }
  CThumbPanelW = 132;    { 패널 폭(그림 + 좌우 여백 + 스크롤바) }
  { 주의: 한 번에 구울 축소판 수의 상한. 넘는 쪽은 <b>번호만 적힌 빈 칸</b>으로 두어
    이동은 되게 한다 — 조용히 빠뜨리면 "뒤쪽이 사라졌다"로 보인다.
    500쪽 문서에서 축소판을 전부 구우면 수십 초가 걸리고 메모리도 그만큼 든다. }
  CThumbMaxPages = 100;
  { 내보내기 해상도(dpi). 주의: 화면용 150 이 아니라 <b>인쇄 원고</b> 기준으로 굽는다 —
    미리보기에서 내보내는 것은 대개 그대로 문서에 넣거나 인쇄하려는 것이다. }
  CExportDpi = 300;
  CLogicalPPI = 96;
  CWheelStep = 120;   { 휠 한 칸에 움직일 픽셀 }
  CKeyStep = 40;      { 화살표 글쇠 한 번에 움직일 픽셀(96DPI 논리값) — 스크롤 컨트롤들과 같다 }
  { 배율을 아주 크게 올리면 화면 크기 그대로 굽는 것도 커진다(4K·200% 에서 A4 4배면
    5천만 화소). 여기서 자르고 모자란 만큼은 늘려서 보여 준다 — 확대는 뭉개질 뿐
    거칠어지지 않으므로 축소와 달리 눈에 거슬리지 않는다. }
  CMaxRasterPx = 16 * 1024 * 1024;
  CRasterDelayMs = 120;   { 연속 조작을 모으는 시간 }

{ 주의: <b>축소판 레일은 본문 바탕보다 한 단 어둡다.</b> 같은 색이면 둘이 한 판으로 읽혀
  레일이 어디서 끝나는지 알 수 없고, 축소판이 <b>본문 위에 떠 있는</b> 것처럼 보인다.
  크롬·아크로뱃의 축소판 레일도 캔버스보다 어둡다.
  주의: <b>어두운 쪽이 아니라 밝은 쪽으로 가른다</b>. 어둡게 하면(0.45·0.2 모두) 너무 진해
    창에서 가장 어두운 덩어리가 <b>본문도 아닌 곁 패널</b>이 되어 시선이 그리로 끌린다. 밝히면 레일이 창 테두리 쪽 마감처럼 물러선다.
  주의: 흰 종이가 묻히지 않는 근거: 축소판마다 <c>clSilver</c> 테두리를 두르고 현재 쪽은
    <c>clHighlight</c> 로 굵게 긋는다 — 바탕이 밝아도 한 장 한 장의 경계가 남는다. }
function PreviewRailColor: TColor;
begin
  Result := BlendColor(clGrayText, clWhite, 0.35);
end;

function PaperName(AWidthMM, AHeightMM: Double): string;

  function Near(AValue, ARef: Double): Boolean;
  begin
    Result := Abs(AValue - ARef) <= 3;
  end;

  function Matches(AW, AH: Double): Boolean;
  begin
    { 가로/세로 어느 방향으로 놓였든 같은 용지다. }
    Result := (Near(AWidthMM, AW) and Near(AHeightMM, AH)) or
      (Near(AWidthMM, AH) and Near(AHeightMM, AW));
  end;

begin
  if Matches(210, 297) then
  begin
    Exit('A4');
  end;

  if Matches(297, 420) then
  begin
    Exit('A3');
  end;

  if Matches(148, 210) then
  begin
    Exit('A5');
  end;

  if Matches(216, 279) then
  begin
    Exit('Letter');
  end;

  if Matches(216, 356) then
  begin
    Exit('Legal');
  end;

  if Matches(176, 250) then
  begin
    Exit('B5');
  end;

  if Matches(250, 353) then
  begin
    Exit('B4');
  end;

  Result := '';
end;

{$REGION 'TPreviewSheet'}

constructor TPreviewSheet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 그림이 클라이언트를 남김없이 덮으므로 배경 지우기는 낭비다 — 그만큼 깜빡인다. }
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := False;
end;

procedure TPreviewSheet.BitmapChanged;
begin
  Inc(FStamp);

  Invalidate;
end;

function TPreviewSheet.EnsureCache: Boolean;
begin
  Result := False;

  if not Assigned(FBitmap) or (FBitmap.Width <= 0) or (FBitmap.Height <= 0) then
  begin
    FCache := nil;

    Exit;
  end;

  { 원본도 그대로고 디바이스도 그대로면 올려 둔 것을 다시 쓴다. }
  if Assigned(FCache) and (FCacheStamp = FStamp) and (FCacheGen = D2D.DeviceGeneration) then
  begin
    Exit(True);
  end;

  FCache := nil;

  { ScanLine 을 4바이트씩 읽으려면 32비트여야 한다. 미리보기가 굽는 것은 늘 pf32bit 이지만,
    아니면 그리지 않는 편이 낫다 — 색이 조용히 어긋나는 것보다 안 나오는 편이 낫다. }
  if FBitmap.PixelFormat <> pf32bit then
  begin
    Exit;
  end;

  var LW := FBitmap.Width;
  var LH := FBitmap.Height;

  var LPixels: TArray<Cardinal>;
  SetLength(LPixels, LW * LH);

  for var Y := 0 to LH - 1 do
  begin
    var LSrc := PCardinal(FBitmap.ScanLine[Y]);
    var LRow := Y * LW;

    for var X := 0 to LW - 1 do
    begin
      { 주의: 알파를 <b>채워 넣는다</b> — GDI 로 그린 픽셀의 네 번째 바이트는 0 으로 남는 일이
        흔한데, premultiplied 로 읽으면 그것이 「완전 투명」이라 종이가 통째로 사라진다. }
      LPixels[LRow + X] := (LSrc^ and $00FFFFFF) or $FF000000;

      Inc(LSrc);
    end;
  end;

  FCache := D2D.CreateBitmapFromBuffer(@LPixels[0], LW, LH);
  FCacheGen := D2D.DeviceGeneration;
  FCacheStamp := FStamp;

  Result := Assigned(FCache);
end;

procedure TPreviewSheet.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(clWhite);

  if EnsureCache then
  begin
    { 대상은 클라이언트 전체다 — 구운 크기와 달라도 늘려 놓는다. 다시 굽는 동안 조작이
      멈추지 않는 것이 이 구조의 요점이다. }
    D2D.DrawBitmap(FCache, ClientRect);
  end;

  DrawBorder;
end;

function TPreviewSheet.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TPreviewSheet.UIAName: string;
begin
  Result := FDescription;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPreviewSheet.UIAValue: string;
begin
  Result := '';
end;

function TPreviewSheet.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TPreviewSheet.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPreviewSheet.UIAInvoke;
begin
  // 그림은 누를 것이 아니다 — 쪽 이동은 툴바가 낸다.
end;

function TPreviewSheet.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPreviewSheet.UIAToggle;
begin
  // no-op.
end;

function TPreviewSheet.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPreviewSheet.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TPreviewSheet.UIAElements: TUIAElements;
begin
  { 한 장의 그림이라 쪼갤 것이 없다 — 축소판 띠도 <b>합쳐 구운 한 장</b>이다. }
  Result := nil;
end;

procedure TPreviewSheet.UIAElementInvoke(const AId: Integer);
begin
  // no-op.
end;

procedure TPreviewSheet.UIAElementSelect(const AId: Integer);
begin
  // no-op.
end;

procedure TPreviewSheet.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TPreviewSheet.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPreviewSheet.UIASelectSelf;
begin
  // no-op.
end;

procedure TPreviewSheet.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TPreviewSheet.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPreviewSheet.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TPreviewSheet.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPreviewSheet.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

procedure TPreviewSheet.SetBitmap(const AValue: TBitmap);
begin
  if FBitmap = AValue then
  begin
    Exit;
  end;

  FBitmap := AValue;

  BitmapChanged;
end;

{$ENDREGION}

{$REGION 'TPrintPreviewForm'}

destructor TPrintPreviewForm.Destroy;
begin
  { 주의: 판이 <b>원본을 가리키기만</b> 하므로, 비트맵을 지우기 전에 먼저 손을 뗀다 — 순서를
    뒤집으면 헐리는 도중에 오는 그리기가 이미 없어진 비트맵을 읽는다. }
  if Assigned(FThumbView) then
  begin
    FThumbView.Bitmap := nil;
  end;

  if Assigned(FPageView) then
  begin
    FPageView.Bitmap := nil;
  end;

  FThumbCache.Free;
  FThumbBmp.Free;
  { 주의: 타이머를 먼저 멈춘다 — 폼이 헐리는 도중에 틱이 들어오면 이미 없어진 것을 그린다. }
  if Assigned(FRasterTimer) then
  begin
    FRasterTimer.Enabled := False;
  end;

  FreeAndNil(FPageBmp);

  inherited;
end;

class function TPrintPreviewPlacement.Default: TPrintPreviewPlacement;
begin
  Result := System.Default(TPrintPreviewPlacement);
end;

class procedure TPrintPreviewForm.Execute(const ADoc: IPrintable;
  const AOptions: TPrintOptions);
begin
  Execute(ADoc, AOptions, TPrintPreviewPlacement.Default);
end;

class procedure TPrintPreviewForm.Execute(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const APlacement: TPrintPreviewPlacement);
begin
  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LForm := TPrintPreviewForm.CreateFor(ADoc, AOptions, APlacement);
  try
    { 주의: <b>호스트가 기능을 얹는 자리.</b> UI 가 다 만들어진 <b>뒤</b>, 자리를 잡기
      <b>전</b>에 부른다 — 훅이 곁 패널을 붙여 창 크기가 달라질 수 있으므로
      ApplyPlacement 가 그 결과를 보고 계산해야 한다.
      주의: 훅이 예외를 던져도 미리보기 자체는 떠야 한다 — 얹는 기능이 없는 것과
      창이 안 뜨는 것은 무게가 다르다. }
    if Assigned(GPreviewExtender) then
    begin
      try
        GPreviewExtender(LForm);
      except
        on E: Exception do
        begin
          TLog.Instance.Error(SRes(@SPrintPreviewExpandHookFailedFormat, [E.ClassName, E.Message]), 'Print');
        end;
      end;
    end;

    LForm.ApplyPlacement;
    LForm.BuildPage;
    LForm.ShowModal;
  finally
    { 주의: 인터페이스 참조를 먼저 끊는다 — 폼이 문서를 붙잡은 채 사라지면 소유 관계가
      모호해진다(문서가 컨트롤이면 컨트롤이 폼보다 오래 산다). }
    LForm.FDoc := nil;
    LForm.Free;
  end;
end;

class procedure TPrintPreviewForm.Execute(const ADoc: IPrintable; const ATitle: string);
begin
  var LOptions := TPrintOptions.Default;
  LOptions.Title := ATitle;

  Execute(ADoc, LOptions);
end;

constructor TPrintPreviewForm.CreateFor(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const APlacement: TPrintPreviewPlacement);
begin
  inherited Create(nil);

  FDoc := ADoc;
  FOptions := AOptions;
  FPlacement := APlacement;
  FZoom := 1.0;
  FZoomMode := pzFitPage;
  FPageNo := 1;
end;

procedure TPrintPreviewForm.CreateControls;
begin
  Caption := SLangDef('print.preview.caption', '인쇄 미리보기');
  // 주의: CreateControls 는 .dfm 로드가 폼을 현재 DPI 로 올린 <b>뒤</b>에 불린다 — 맨손 값은 물리 px 로 굳는다.
  Width := Sc(980);
  Height := Sc(760);
  Position := poMainFormCenter;

  { 도구 모음 — 아이콘은 뜻이 바로 읽히는 것으로 고른다(first/prev/next/last, 돋보기). }
  FToolBar := TToolBar.Create(Self);
  FToolBar.Parent := Self;        { Parent 를 가장 먼저 }
  FToolBar.Align := alTop;
  { 높이는 32, 단추는 28 — 기본(IconSize + 8 = 24)은 이 창에서 누르기에 좁다.
    주의: 단추를 키우려고 <c>IconSize</c> 를 올리지 않는다. <b>16 이 기본이고 그것을 쓴다</b>. 아이콘의 선 굵기는
    24 격자 안의 값(<c>SVG_ICON_STROKE</c> = 1.25)이라 <b>그린 크기에 비례해 굵어진다</b> —
    24px 로 그리면 1.25px, 16px 면 0.83px 다. 이 창만 24 로 키우면 <b>같은 아이콘이
    여기서만 굵게</b> 보인다(리포트 미리보기도 16 을 쓴다).
    선만 얇게 하려고 전역 상수를 내리면 <b>제품 전체</b>의 툴바가 함께 얇아진다. }
  FToolBar.IconSize := 16;
  FToolBar.Padding.Top := 2;
  FToolBar.Padding.Bottom := 2;
  FToolBar.Height := Sc(32);

  { 주의: <b>인쇄가 맨 앞이다.</b> 이 창에 온 이유가 그것이고, 페이지 넘기기·배율은 그
    전에 확인하는 수단이다. 목적을 수단 뒤에 두면 매번 눈으로 찾아야 한다. }
  { 주의: 아이콘은 <c>printer</c> 다 — <c>report</c> 는 보고서(문서) 아이콘이라 "인쇄" 로 읽히지 않는다. }
  FToolBar.AddButton('printer', DoPrint).Hint := SLangDef('print.preview.print', '인쇄');

  FToolBar.AddSeparator;

  FToolBar.AddButton('first', DoFirst).Hint := SLangDef('print.preview.first', '첫 페이지');
  FToolBar.AddButton('prev', DoPrev).Hint := SLangDef('print.preview.prev', '이전 페이지');
  FPageText := FToolBar.AddText('');
  FPageText.Align := taCenter;
  FToolBar.AddButton('next', DoNext).Hint := SLangDef('print.preview.next', '다음 페이지');
  FToolBar.AddButton('last', DoLast).Hint := SLangDef('print.preview.last', '마지막 페이지');

  FToolBar.AddSeparator;

  FToolBar.AddButton('zoom-out', DoZoomOut).Hint := SLangDef('print.preview.zoomout', '축소');
  FToolBar.AddButton('zoom-in', DoZoomIn).Hint := SLangDef('print.preview.zoomin', '확대');

  { 배율 프리셋은 아이콘으로 뜻을 전하기 어렵다 — 글자로 둔다. }
  var LBtn100 := FToolBar.AddButton('', DoZoom100);
  LBtn100.Caption := '100%';
  LBtn100.DisplayStyle := dsTextOnly;
  LBtn100.Hint := SLangDef('print.preview.zoom100', '실제 크기');

  { 주의: <b>딱 맞는 아이콘이 없다.</b> 레지스트리(SvgIcons)에 'fit-page'·'fit-width' 는
    없어서 뜻이 가장 가까운 것을 골랐다 — 페이지 맞춤은 <c>expand</c>(모서리 화살표),
    폭 맞춤은 <c>same-width</c>(폭을 맞춤)다. 그림만으로는 갈리지 않으므로 <b>힌트를
    반드시 둔다</b> — 아이콘만 있는 단추는 힌트가 없으면 스크린리더가 "버튼" 이라고만 읽는다. }
  FToolBar.AddButton('expand', DoFitPage).Hint :=
    SLangDef('print.preview.fitpage', '페이지 맞춤');
  { 주의: 위에 가로선을 둔다 — 없으면 도구모음과 캡션이 한 덩어리로 보인다(TopLine 은 기본 꺼짐). }
  FToolBar.TopLine := True;

  FToolBar.AddButton('same-width', DoFitWidth).Hint :=
    SLangDef('print.preview.fitwidth', '폭 맞춤');

  { 주의: 두 장 보기 — 펼친 책처럼 나란히 본다. 장 넘김이 잦은 문서에서 앞뒤 관계를 한눈에
    본다(인물 표가 붙은 문서가 그 예다). }
  FToolBar.AddButton('columns', DoToggleTwoPage).Hint :=
    SLangDef('print.preview.twopage', '두 장 보기');

  { 축소판 — 장수가 많은 문서에서 어디쯤인지 보이게 한다. }
  FToolBar.AddButton('sidebar', DoToggleThumbs).Hint :=
    SLangDef('print.preview.thumbs', '축소판');

  { 내보내기 — 등록된 필터가 하나도 없으면 단추 자체를 만들지 않는다. }
  if TPrintExport.Count > 0 then
  begin
    FToolBar.AddSeparator;
    FToolBar.AddButton('export', DoExport).Hint :=
      SLangDef('print.preview.export', '파일로 내보내기');
  end;

  FToolBar.AddSeparator;

  FToolBar.AddButton('close', DoCloseView).Hint := SLangDef('print.preview.close', '닫기');

  { 상태 표시줄 — 왼쪽은 메시지, 오른쪽은 페이지·용지·배율.
    주의: <b>메시지 칸이 남는 자리를 전부 갖는다.</b> 알림은 길이를 미리 알 수 없어서
    고정 폭을 주면 반드시 잘린다 — 잘린 알림은 알림이 아니다. 반대로 페이지·용지·배율은
    길이가 정해져 있으므로 그쪽을 고정하고 나머지를 메시지에 준다. }
  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;

  var LMsg := FStatus.Panels.Add('message');
  LMsg.Kind := spkMessage;
  LMsg.AutoWidth := True;
  LMsg.ShowSeparator := False;

  { 주의: 오른쪽 정렬 패널은 <b>나중에 넣은 것이 더 오른쪽</b>에 온다(레이아웃이 뒤에서부터
    자리를 잡는다). 그래서 보이는 순서대로 넣으면 된다. }
  var LPagePanel := FStatus.Panels.Add('page');
  LPagePanel.PanelAlign := spaRight;
  LPagePanel.Width := 110;

  var LPaperPanel := FStatus.Panels.Add('paper');
  LPaperPanel.PanelAlign := spaRight;
  LPaperPanel.Width := 150;

  { 배율 — 상태표시줄에 <b>들어 있는</b> 확대/축소 칸을 쓴다(<c>spkZoom</c>).
    주의: 패널 넷(−·막대·+·백분율)을 손으로 세워 같은 모양을 흉내 내지 않는다.
    그러면 슬라이더의 <b>크기·색·DPI</b> 를 이 창이 따로 관리하게 되어, 상태바가 그것을
    고칠 때마다 여기만 옛 모양으로 남는다.
    주의: 「100%」 되돌리기 단추와 끄는 동안의 숫자 말풍선도 그쪽이 갖고 있다. }
  var LZoomPanel := FStatus.Panels.Add('zoom');
  LZoomPanel.PanelAlign := spaRight;
  LZoomPanel.Kind := spkZoom;

  { 주의: <c>Kind</c> 를 준 <b>뒤</b>에 만진다 — 슬라이더는 그 세터가 만든다. }
  FZoomSlider := LZoomPanel.Zoom;

  if Assigned(FZoomSlider) then
  begin
    FZoomSlider.Min := Round(CZoomMin * 100);
    FZoomSlider.Max := Round(CZoomMax * 100);
    FZoomSlider.Position := 100;
    FZoomSlider.Hint := SLangDef('print.preview.zoomslider', '배율');
    FZoomSlider.ShowHint := True;

    // 「100%」 단추의 글자는 패널이 따로 맞춘다 — OnChange 는 이쪽 것이다.
    FZoomSlider.OnChange := ZoomSliderChange;
  end;

  { 축소판 패널 — 왼쪽에 붙는다. 주의: alClient 인 본문보다 <b>먼저</b> 만들어야 자리를
    먼저 가져간다. 기본은 감춰 두고 도구모음 단추로 연다. }
  FThumbBox := TScrollBox.Create(Self);
  FThumbBox.Parent := Self;
  FThumbBox.Align := alLeft;
  FThumbBox.Width := MulDiv(CThumbPanelW, CurrentPPI, 96);
  FThumbBox.BorderStyle := bsNone;
  FThumbBox.Background.Color := PreviewRailColor;
  FThumbBox.Visible := False;

  FThumbView := TPreviewSheet.Create(Self);
  FThumbView.Parent := FThumbBox;
  FThumbView.Border.Visible := False;   { 띠 자체가 배경색이라 두를 것이 없다 }
  FThumbView.OnMouseDown := ThumbMouseDown;

  FThumbBmp := TBitmap.Create;
  FThumbBmp.PixelFormat := pf32bit;
  FThumbView.Bitmap := FThumbBmp;
  { 주의: OwnsObjects — 캐시가 페이지 그림의 주인이다. }
  FThumbCache := TObjectList<TBitmap>.Create(True);

  { 확대하면 종이가 창보다 커지므로 스크롤이 필요하다. }
  FScroll := TScrollBox.Create(Self);
  FScroll.Parent := Self;
  FScroll.Align := alClient;
  FScroll.BorderStyle := bsNone;
  FScroll.Background.Color := clGrayText;   { 배경색은 Background 그룹이 갖는다 }
  FScroll.ScrollBarVisible := sbvBoth;
  FScroll.OnResize := ScrollResize;
  FScroll.OnMouseWheel := ScrollWheel;
  { 끝까지 스크롤해도 종이 둘레가 고르게 비도록 콘텐츠를 그만큼 넓힌다 — 이것이 없으면
    아래·오른쪽 끝에서 종이가 창에 딱 붙는다. }
  FScroll.ContentMargin := CPagePad;
  FScroll.OnPaintContent := PaintPageShadow;

  { 주의: 호스트가 곁 패널(개요·축소판 따위)을 붙일 자리. 기본은 <b>폭 0</b> 이라 아무것도
    차지하지 않는다 — 얹는 쪽이 폭을 주고 자식을 넣으면 그때 보인다.
    주의: <c>FScroll</c> <b>뒤에</b> 만들어야 왼쪽에 붙는다(alLeft 는 선언 순서가 아니라
    좌표를 따르지만, 나중에 만든 것이 남은 자리를 가른다). }
  FHostPanel := TPanel.Create(Self);
  FHostPanel.Parent := Self;
  FHostPanel.Align := alLeft;
  FHostPanel.Width := 0;

  { 종이 면 — 렌더한 페이지 비트맵을 컨트롤 크기에 맞춰 늘려 보여 준다. 배율은 SetBounds 가
    정한다: 다시 구워질 때까지는 직전 비트맵이 늘어난 채 보이므로 조작이 끊기지 않는다. }
  FPageView := TPreviewSheet.Create(Self);
  FPageView.Parent := FScroll;
  FPageView.Border.Visible := True;
  FPageView.Border.Color := clGray;   { 흰 종이가 배경에 묻히지 않게 }

  { 뜰 때 포커스는 종이에 둔다 — 도구 모음에 두면 ←·→ 가 종이가 아니라 단추 사이를 움직인다. }
  FScroll.TabStop := True;
  ActiveControl := FScroll;

  { 배율이 바뀔 때마다 굽지 않고 모아서 한 번만 굽는다(휠 확대·창 크기 조절). }
  FRasterTimer := TTimer.Create(Self);
  FRasterTimer.Enabled := False;
  FRasterTimer.Interval := CRasterDelayMs;
  FRasterTimer.OnTimer := RasterTimerTick;
end;

procedure TPrintPreviewForm.BuildPage;
begin
  if not Assigned(FDoc) then
  begin
    Exit;
  end;

  FPageInfo := TPrintJob.PageInfoForPrint(FDoc, FOptions);
  FPageInfo.Purpose := ppPreview;
  FPageCount := FDoc.PreparePrint(FPageInfo);
  FPageInfo.PageCount := FPageCount;

  FPageNo := Max(1, Min(FPageNo, Max(1, FPageCount)));
  { 두 쪽 보기에서는 두 장이 같은 틀에 놓인다 — 방향이 다른 쪽은 문서가 틀에 맞춰 줄여 그린다. }
  FPageInfo := if FTwoPage then FPageInfo else TPrintJob.PageInfoForPage(FDoc, FPageInfo, FPageNo);
  FPageInfo.PageIndex := FPageNo;

  { 100% 로 봤을 때 화면에서 차지할 크기. 종이 크기는 논리(96DPI) 단위이므로 모니터
    DPI 만 곱하면 된다 — 프린터 해상도는 여기에 관여하지 않는다. }
  var LSheetW: Double;
  var LSheetH: Double;
  SheetSize(LSheetW, LSheetH);

  FDispW := Max(1, LSheetW * DisplayScale);
  FDispH := Max(1, LSheetH * DisplayScale);

  UpdatePageExtent;
  UpdateStatus;
  BuildRaster;
  UpdateThumbs;

  { 주의: <b>확장 계약의 마지막 한 조각.</b> 곁 패널은 「지금 몇 쪽인가」를 늘 알아야 하는데,
    쪽이 바뀌는 길이 넷(다음·이전·<c>PageNo</c>·<c>ReloadDoc</c>)이고 <b>전부 여기로
    모인다</b> — 그래서 알림도 여기 하나면 된다.
    주의: 없으면 곁 패널이 <b>자기가 넘긴 쪽만</b> 안다. 툴바로 넘긴 쪽은 모르니 「지금 쪽」
    표시가 조용히 어긋나고, 창이 처음 뜰 때는 <b>쪽 수조차 없다</b> — 확장 훅은
    <c>BuildPage</c> 보다 <b>먼저</b> 불리기 때문이다. }
  if Assigned(FOnPageChanged) then
  begin
    FOnPageChanged(Self);
  end;
end;

procedure TPrintPreviewForm.BuildRaster;
begin
  if not Assigned(FDoc) or not Assigned(FPageView) then
  begin
    Exit;
  end;

  var LZoom := EffectiveZoom;

  { 화면에 놓일 크기가 목표 해상도다. 너무 커지면 잘라 낸다. }
  var LSheetW: Double;
  var LSheetH: Double;
  SheetSize(LSheetW, LSheetH);

  var LScale := DisplayScale * LZoom;
  var LPxW := Max(1, Round(LSheetW * LScale));
  var LPxH := Max(1, Round(LSheetH * LScale));

  if Int64(LPxW) * LPxH > CMaxRasterPx then
  begin
    var LShrink := Sqrt(CMaxRasterPx / (Int64(LPxW) * LPxH));
    LScale := LScale * LShrink;
    LPxW := Max(1, Round(LSheetW * LScale));
    LPxH := Max(1, Round(LSheetH * LScale));
  end;

  FRasterScale := LScale;

  if not Assigned(FPageBmp) then
  begin
    { 주의: 유닛을 한정한다 — implementation uses 의 다른 유닛이 같은 이름을 가릴 수 있다. }
    FPageBmp := Vcl.Graphics.TBitmap.Create;
  end;

  FPageBmp.PixelFormat := pf32bit;
  FPageBmp.SetSize(LPxW, LPxH);
  { 주의: D2D 렌더타깃을 열지 못해도 종이 바탕은 보장돼야 한다 — DIB 에 직접 쓴다(GDI 불필요). }
  FillBitmap32(FPageBmp, clWhite);

  if FPageCount > 0 then
  begin
    { 주의: 해상도만 다르게 준다 — APage 는 그대로다. 페이지네이션은 논리 단위로 하므로
      화면 해상도로 그려도 종이와 배치가 같다. }
    if FTwoPage then
    begin
      { 주의: <b>한 비트맵에 두 장을 나란히 굽는다.</b> RenderPageToDC 는 DC 원점(0,0)에
        blit 하므로, 오른쪽 장은 <b>DC 원점을 옮겨</b> 놓고 굽는다(SetWindowOrgEx 는
        반대 부호다 — 원점을 왼쪽으로 밀어야 그림이 오른쪽에 놓인다).
        주의: 없는 장은 그리지 않는다 — 홀수 장 문서의 오른쪽은 빈 자리로 둔다. }
      var LLeft := LeftPageNo;
      var LPageW := Max(1, Round(FPageInfo.PageRect.Width * LScale));

      var LInfo := FPageInfo;
      LInfo.PageIndex := LLeft;
      TPrintJob.RenderPageToDC(FDoc, LInfo, FPageBmp.Canvas.Handle,
        CLogicalPPI * LScale);

      if LLeft + 1 <= FPageCount then
      begin
        var LOrg: TPoint;
        Winapi.Windows.SetWindowOrgEx(FPageBmp.Canvas.Handle,
          -(LPageW + Round(CPagePad * LScale)), 0, @LOrg);
        try
          LInfo.PageIndex := LLeft + 1;
          TPrintJob.RenderPageToDC(FDoc, LInfo, FPageBmp.Canvas.Handle,
            CLogicalPPI * LScale);
        finally
          Winapi.Windows.SetWindowOrgEx(FPageBmp.Canvas.Handle, LOrg.X, LOrg.Y, nil);
        end;
      end;
    end
    else
    begin
      TPrintJob.RenderPageToDC(FDoc, FPageInfo, FPageBmp.Canvas.Handle,
        CLogicalPPI * LScale);
    end;
  end;

  { 판이 원본을 직접 들고 있으므로 「바뀌었다」만 알린다 — 그러면 다음 그리기에서 GPU
    비트맵을 한 번 다시 만든다. }
  FPageView.Bitmap := FPageBmp;
  FPageView.BitmapChanged;
end;

function TPrintPreviewForm.DisplayScale: Double;
begin
  Result := CurrentPPI / CLogicalPPI;

  if Result <= 0 then
  begin
    Result := 1.0;
  end;
end;

procedure TPrintPreviewForm.RasterTimerTick(ASender: TObject);
begin
  FRasterTimer.Enabled := False;
  BuildRaster;
end;

procedure TPrintPreviewForm.ScheduleRaster;
begin
  if not Assigned(FRasterTimer) then
  begin
    Exit;
  end;

  { 이미 그 배율로 구워져 있으면 다시 구울 것이 없다. 반올림 오차는 무시한다. }
  if SameValue(FRasterScale, DisplayScale * EffectiveZoom, 0.001) then
  begin
    Exit;
  end;

  { 다시 걸어 타이머를 뒤로 민다 — 연속 조작 중에는 굽지 않고 멈춘 뒤 한 번만 굽는다. }
  FRasterTimer.Enabled := False;
  FRasterTimer.Enabled := True;
end;

function TPrintPreviewForm.EffectiveZoom: Double;
begin
  if (FDispW <= 0) or (FDispH <= 0) then
  begin
    Exit(1.0);
  end;

  // 주의: ContentMargin 이 CPagePad 를 배율로 올려 두르므로 여기서도 같은 값으로 빼야 맞춤이 가로 스크롤바를 부르지 않는다.
  var LAvailW := FScroll.ClientWidth - Sc(CPagePad) * 2;
  var LAvailH := FScroll.ClientHeight - Sc(CPagePad) * 2;

  case FZoomMode of
    pzFitPage:
      begin
        if (LAvailW <= 0) or (LAvailH <= 0) then
        begin
          Exit(1.0);
        end;

        Result := Min(LAvailW / FDispW, LAvailH / FDispH);
      end;

    pzFitWidth:
      begin
        if LAvailW <= 0 then
        begin
          Exit(1.0);
        end;

        Result := LAvailW / FDispW;

        { 종이가 창보다 길면 세로 막대가 선다 — 그 자리를 빼야 막대가 종이의 오른쪽을 덮지 않는다. }
        if FDispH * Result > LAvailH then
        begin
          Result := Max(1, LAvailW - TScrollBarRenderer.BarThickness(CurrentPPI)) / FDispW;
        end;
      end;
  else
    Result := FZoom;
  end;

  Result := Min(CZoomMax, Max(CZoomMin, Result));
end;

procedure TPrintPreviewForm.UpdatePageExtent(AAnchor: Double);

  { 보이는 영역의 AView 에 있던 곳이 새 크기에서 어디인가(오프셋 0 의 자리). 종이 밖(둘레 여백)이면 가까운 변에서 잰
    거리를 지킨다 — 비율로 옮기면 맨 위를 보던 창이 여백만큼 밀린다. }
  function PlaceOf(AView, AOldStart, AOldSize, ANewStart, ANewSize: Double): Double;
  begin
    if AView <= AOldStart then
    begin
      Result := ANewStart - (AOldStart - AView);
    end
    else
    if AView >= AOldStart + AOldSize then
    begin
      Result := ANewStart + ANewSize + (AView - AOldStart - AOldSize);
    end
    else
    begin
      Result := ANewStart + (AView - AOldStart) / AOldSize * ANewSize;
    end;
  end;

begin
  var LZoom := EffectiveZoom;
  var LW := Max(1, Round(FDispW * LZoom));
  var LH := Max(1, Round(FDispH * LZoom));

  { 종이를 보이는 영역(막대가 서면 그 자리를 뺀) 가운데에 놓는다. 종이가 창보다 크면 둘레 여백만 두고 왼쪽·위에 붙인다. }
  var LPad := Sc(CPagePad);
  var LBar := TScrollBarRenderer.BarThickness(CurrentPPI);
  var LViewW := FScroll.ClientWidth;
  var LViewH := FScroll.ClientHeight;
  if LH + LPad * 2 > FScroll.ClientHeight then
  begin
    Dec(LViewW, LBar);
  end;
  if LW + LPad * 2 > FScroll.ClientWidth then
  begin
    Dec(LViewH, LBar);
  end;
  var LX := Max(LPad, (LViewW - LW) div 2);
  var LY := Max(LPad, (LViewH - LH) div 2);

  var LAnchorX := FScroll.ClientWidth * AAnchor;
  var LAnchorY := FScroll.ClientHeight * AAnchor;
  var LResized := (FPageView.Width <> LW) or (FPageView.Height <> LH);
  var LScrollX := PlaceOf(LAnchorX, FPageView.Left, FPageView.Width, LX, LW) - LAnchorX;
  var LScrollY := PlaceOf(LAnchorY, FPageView.Top, FPageView.Height, LY, LH) - LAnchorY;

  { 자식의 자리는 스크롤된 창 좌표다 — 오프셋을 빼지 않으면 스크롤한 만큼 종이가 밀리고 범위가 그만큼 늘어난다. }
  FPageView.SetBounds(LX - FScroll.ScrollLeft, LY - FScroll.ScrollTop, LW, LH);
  if LResized then
  begin
    FScroll.ScrollLeft := Round(LScrollX);
    FScroll.ScrollTop := Round(LScrollY);
  end;
end;

procedure TPrintPreviewForm.ApplyPlacement;
begin
  { 주의: <b><c>ParentWindow</c> 를 쓰면 안 된다.</b> 그것은 폼을 그 창의 <b>자식(WS_CHILD)</b>
    으로 심는 속성이라, 미리보기가 주 창 클라이언트 안에 박혀 테두리도 상태표시줄도 없이
    잘린 채 뜬다(이 자리에서 그렇게 깨졌다). 모달 대화상자에서 "부모" 는
    <b>소유자</b>를 뜻하고, VCL 에서 그것은 <c>PopupParent</c> 다.
    주의: 핸들을 폼으로 되짚는다 — 컴포넌트 인자를 <c>TCustomWinForm</c> 으로 받으면 셸이 폼을
    들고 있어야 하지만, 핸들은 어디서든 얻을 수 있다. 되짚지 못하는 창(다른 프로세스·
    비 VCL)은 <b>그냥 둔다</b> — 소유자를 못 걸어 Z-순서만 아쉬울 뿐, 창은 정상으로 뜬다. }
  if FPlacement.ParentHandle <> 0 then
  begin
    var LOwner := FindControl(FPlacement.ParentHandle);

    if LOwner is TCustomWinForm then
    begin
      PopupMode := pmExplicit;
      PopupParent := TCustomWinForm(LOwner);
    end;
  end;

  if FPlacement.UseBounds and not FPlacement.Bounds.IsEmpty then
  begin
    { 주의: Position 을 먼저 poDesigned 로 돌린다 — poMainFormCenter 인 채로 좌표를 주면
      VCL 이 창을 띄우면서 다시 가운데로 옮긴다. }
    Position := poDesigned;
    SetBounds(FPlacement.Bounds.Left, FPlacement.Bounds.Top,
      FPlacement.Bounds.Width, FPlacement.Bounds.Height);
  end;

  if FPlacement.Maximized then
  begin
    WindowState := wsMaximized;
  end;

  { 주의: 단추를 <b>빼서</b> 막는다 — 비활성으로 두면 눌리는데 아무 일도 안 나 고장으로 읽힌다. }
  if FPlacement.NoMinMax then
  begin
    BorderIcons := BorderIcons - [biMinimize, biMaximize];
  end;
end;

procedure TPrintPreviewForm.PaintPageShadow(ASender: TObject; AD2D: TD2DCanvas);
begin
  if not Assigned(FPageView) or not FPageView.Visible then
  begin
    Exit;
  end;

  { 주의: 종이 <b>뒤</b>에 깔린다 — 그림 컨트롤은 제 창이라 이 위를 덮으므로, 사각형을 그대로
    주어도 보이는 것은 삐져나온 테두리뿐이다. 아래로 살짝 치우쳐 종이가 떠 보이게 한다. }
  AD2D.DrawShadow(FPageView.BoundsRect, 0, MulDiv(8, CurrentPPI, 96),
    0, MulDiv(2, CurrentPPI, 96), clBlack, 0.45);
end;

procedure TPrintPreviewForm.DoToggleTwoPage;
begin
  FTwoPage := not FTwoPage;

  // 주의: 왼쪽이 홀수 쪽이 되도록 맞춘다 — 펼친 책과 같다. 짝수 쪽에서 켜면 그 장이
  // 오른쪽으로 가므로 왼쪽 짝을 함께 보여 준다.
  BuildPage;
end;

function TPrintPreviewForm.LeftPageNo: Integer;
begin
  Result := FPageNo;

  if not FTwoPage then
  begin
    Exit;
  end;

  // 1,2 / 3,4 / … 로 묶는다.
  if not Odd(Result) then
  begin
    Dec(Result);
  end;

  if Result < 1 then
  begin
    Result := 1;
  end;
end;

procedure TPrintPreviewForm.SheetSize(out AW, AH: Double);
begin
  AW := FPageInfo.PageRect.Width;
  AH := FPageInfo.PageRect.Height;

  if FTwoPage then
  begin
    AW := AW * 2 + CPagePad;
  end;
end;

procedure TPrintPreviewForm.ZoomSliderChange(ASender: TObject);
begin
  { 주의: 코드가 막대를 옮겨 놓고 온 알림이면 아무것도 하지 않는다 — 여기서 다시 배율을
    세우면 반올림 오차만큼 값이 스스로 흔들린다. }
  if FZoomSyncing then
  begin
    Exit;
  end;

  SetZoomMode(pzCustom, FZoomSlider.Position / 100);
end;

procedure TPrintPreviewForm.ScrollResize(ASender: TObject);
begin
  { the box is laid out while the window is still being made, before there is a page }
  if not Assigned(FPageView) then
  begin
    Exit;
  end;

  { 자동 배율은 창 크기에 매여 있으므로 크기가 바뀌면 다시 잡는다. }
  UpdatePageExtent;
  UpdateStatus;
  ScheduleRaster;
end;

procedure TPrintPreviewForm.UpdateStatus;
begin
  if not Assigned(FStatus) then
  begin
    Exit;
  end;

  var LPagePanel := FStatus.Panels.Find('page');
  if Assigned(LPagePanel) then
  begin
    LPagePanel.Caption := Format(SLangDef('print.preview.pageof', '%d / %d 페이지'),
      [FPageNo, Max(1, FPageCount)]);
  end;

  if Assigned(FPageText) then
  begin
    { 폭은 총 페이지의 자릿수로 정한다 — 글자 폭을 따르면 넘길 때마다 옆 단추가 움직인다. }
    var LTotal := IntToStr(Max(1, FPageCount));
    FPageText.Width := 32 + 16 * Length(LTotal);
    FPageText.Caption := Format('%d / %s', [FPageNo, LTotal]);
  end;

  { 주의: 종이 판은 제가 몇 쪽을 보이는지 모른다 — 쪽이 바뀌는 길 넷이 전부 여기로 모이므로
    낭독기용 설명도 여기서 함께 적는다(상태바와 <b>같은 글</b>이다). }
  if Assigned(FPageView) then
  begin
    FPageView.Description := SRes(@SPrintPreviewPageViewDescriptionFormat, [FPageNo, Max(1, FPageCount)]);
  end;

  if Assigned(FThumbView) then
  begin
    FThumbView.Description := SRes(@SPrintPreviewThumbViewDescriptionFormat, [Max(1, FPageCount), FPageNo]);
  end;

  var LZoom := EffectiveZoom;

  { 막대를 같은 값에 세운다 — 페이지 맞춤·휠 확대로 바뀐 배율이 막대에 반영되지 않으면
    한 화면의 두 곳이 서로 다른 말을 한다. 백분율 글자는 막대가 움직이면 상태바의
    「100%」 단추가 스스로 고쳐 적으므로 여기서 따로 쓰지 않는다. }
  if Assigned(FZoomSlider) then
  begin
    FZoomSyncing := True;
    try
      FZoomSlider.Position := Round(LZoom * 100);
    finally
      FZoomSyncing := False;
    end;
  end;

  var LPaperPanel := FStatus.Panels.Find('paper');
  if Assigned(LPaperPanel) then
  begin
    { 픽셀은 사용자에게 아무 뜻이 없다 — 물리 크기(mm)로 바꾸고, 알아볼 수 있는
      규격이면 이름을 앞에 붙인다. }
    { 주의: 프린터의 지면은 인쇄 가능 영역이라 종이보다 작다(A4 가 「203 x 289」 로 나와 이름이 붙지 않았다) — 실제 종이
      크기를 알면 그것을 쓴다. }
    var LMmW := FPageInfo.PageRect.Width / CLogicalPPI * 25.4;
    var LMmH := FPageInfo.PageRect.Height / CLogicalPPI * 25.4;
    if (FPageInfo.PaperWidthMM > 0) and (FPageInfo.PaperHeightMM > 0) then
    begin
      LMmW := FPageInfo.PaperWidthMM;
      LMmH := FPageInfo.PaperHeightMM;
    end;
    var LName := PaperName(LMmW, LMmH);

    if LName <> '' then
    begin
      LPaperPanel.Caption := Format('%s  %.0f x %.0f mm', [LName, LMmW, LMmH]);
    end
    else
    begin
      LPaperPanel.Caption := Format('%.0f x %.0f mm', [LMmW, LMmH]);
    end;
  end;
end;

procedure TPrintPreviewForm.SetZoomMode(AMode: TPreviewZoom; AZoom: Double);
begin
  FZoomMode := AMode;
  if AMode = pzCustom then
  begin
    FZoom := Min(CZoomMax, Max(CZoomMin, AZoom));
  end;

  { 보던 곳(가운데)을 그대로 두고 키우고 줄인다. }
  UpdatePageExtent(0.5);
  UpdateStatus;
  FPageView.Invalidate;
  { 새 배율에 맞는 해상도로 다시 굽는다. 구워질 때까지는 직전 비트맵이 늘어난 채 보인다. }
  ScheduleRaster;
end;

procedure TPrintPreviewForm.ScrollBy(ADelta: Integer; AVertical: Boolean);
begin
  if not Assigned(FScroll) then
  begin
    Exit;
  end;

  { 범위 밖 값은 세터가 스스로 자른다 — 여기서 다시 계산하면 보이는 영역 크기를
    어림해야 하고, 그 어림이 틀리면 끝에서 한 칸이 남는다. }
  if AVertical then
  begin
    FScroll.ScrollTop := FScroll.ScrollTop + ADelta;
  end
  else
  begin
    FScroll.ScrollLeft := FScroll.ScrollLeft + ADelta;
  end;
end;

procedure TPrintPreviewForm.ScrollOrTurn(ADelta: Integer);
begin
  if ADelta > 0 then
  begin
    if FScroll.ScrollTop < FScroll.MaxScrollTop then
    begin
      ScrollBy(ADelta, True);
    end
    else
    begin
      TurnPage(1, False);
    end;
  end
  else
  if FScroll.ScrollTop > 0 then
  begin
    ScrollBy(ADelta, True);
  end
  else
  begin
    TurnPage(-1, True);
  end;
end;

function TPrintPreviewForm.PageKey(AKey: Word): Boolean;
begin
  Result := True;
  { 한 화면을 넘길 때 앞 화면의 끝 줄이 조금 남아야 이어 읽는다. }
  var LView := FScroll.ClientHeight * 9 div 10;

  case AKey of
    VK_NEXT: ScrollOrTurn(LView);
    VK_PRIOR: ScrollOrTurn(-LView);
    VK_DOWN: ScrollOrTurn(Sc(CKeyStep));
    VK_UP: ScrollOrTurn(-Sc(CKeyStep));
    VK_RIGHT: ScrollBy(Sc(CKeyStep), False);
    VK_LEFT: ScrollBy(-Sc(CKeyStep), False);
    VK_HOME: ShowPage(1);
    VK_END: ShowPage(Max(1, FPageCount), True);
  else
    Result := False;
  end;
end;

procedure TPrintPreviewForm.WMKeyDown(var AMessage: TWMKey);

  function FocusIn(AControl: TControl): Boolean;
  begin
    var LFocused: Vcl.Base.Controls.TControl := FocusedControl;
    while Assigned(LFocused) and (LFocused <> AControl) do
    begin
      LFocused := LFocused.Parent;
    end;
    Result := Assigned(LFocused) and Assigned(AControl);
  end;

begin
  { 창에서 받는다 — 휠과 같은 까닭이다. 글쇠를 제가 쓰는 곳(배율 막대, 호스트가 얹은 패널의 찾기 칸·목록)과 도구 모음의
    단추 사이 이동(←·→)은 포커스가 거기 있는 동안 그쪽 것이다. 단추를 누르면 포커스가 도구 모음에 남으므로 Home·End 까지
    내주면 확대 단추를 누른 뒤에는 듣지 않는 글쇠가 된다. }
  var LTheirs := FocusIn(FHostPanel) or FocusIn(FStatus) or
    (FocusIn(FToolBar) and (AMessage.CharCode in [VK_LEFT, VK_RIGHT]));
  if Assigned(FDoc) and Assigned(FPageView) and not LTheirs and not Assigned(ModalScope) and
     (GetKeyState(VK_SHIFT) >= 0) and (GetKeyState(VK_MENU) >= 0) and PageKey(AMessage.CharCode) then
  begin
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

procedure TPrintPreviewForm.ScrollWheel(ASender: TObject; AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint; var AHandled: Boolean);
begin
  TurnWheel(AShift, AWheelDelta);
  AHandled := True;
end;

function TPrintPreviewForm.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result or not Assigned(FScroll) then
  begin
    Exit;
  end;

  TurnWheel(AShift, AWheelDelta);

  { 더 굴릴 곳이 없어도 소비한다 — 그러지 않으면 폼 뒤쪽으로 휠이 새어 나간다. }
  Result := True;
end;

procedure TPrintPreviewForm.TurnWheel(AShift: TShiftState; AWheelDelta: Integer);
begin
  { Ctrl+휠 = 확대/축소. 미리보기에서 가장 기대되는 조합이라 스크롤보다 먼저 본다. }
  if ssCtrl in AShift then
  begin
    if AWheelDelta > 0 then
    begin
      DoZoomIn;
    end
    else
    begin
      DoZoomOut;
    end;

    Exit;
  end;

  { 휠 한 칸(120) 당 CWheelStep 픽셀. 델타 부호를 뒤집는다 — 위로 굴리면 내용이 내려온다. }
  var LAmount := -Round(AWheelDelta / 120 * CWheelStep);

  if ssShift in AShift then
  begin
    ScrollBy(LAmount, False);
    Exit;
  end;

  var LAtEnd := if AWheelDelta < 0 then FScroll.ScrollTop >= FScroll.MaxScrollTop else FScroll.ScrollTop <= 0;
  if not LAtEnd then
  begin
    FTurnWheel := 0;
    ScrollBy(LAmount, True);
    Exit;
  end;

  { 종이 끝에서 더 굴렸다 — 잘게 오는 휠은 한 칸이 찰 때까지 모은다(조각마다 넘기면 여러 쪽이 지나간다). }
  if (FTurnWheel < 0) <> (AWheelDelta < 0) then
  begin
    FTurnWheel := 0;
  end;
  Inc(FTurnWheel, AWheelDelta);
  if Abs(FTurnWheel) >= WHEEL_DELTA then
  begin
    FTurnWheel := 0;
    ScrollOrTurn(LAmount);
  end;
end;

procedure TPrintPreviewForm.DoZoomIn;
begin
  { 자동 모드에서 확대를 누르면 지금 보이는 배율에서 이어 간다 — 100% 로 튀지 않게. }
  SetZoomMode(pzCustom, EffectiveZoom * CZoomStep);
end;

procedure TPrintPreviewForm.DoZoomOut;
begin
  SetZoomMode(pzCustom, EffectiveZoom / CZoomStep);
end;

procedure TPrintPreviewForm.DoZoom100;
begin
  SetZoomMode(pzCustom, 1.0);
end;

procedure TPrintPreviewForm.DoFitPage;
begin
  SetZoomMode(pzFitPage, 0);
end;

procedure TPrintPreviewForm.DoFitWidth;
begin
  SetZoomMode(pzFitWidth, 0);
end;

procedure TPrintPreviewForm.ShowPage(APageNo: Integer; AAtEnd: Boolean);
begin
  { 같은 쪽이면 다시 굽지 않고 끝으로만 간다. }
  if APageNo <> FPageNo then
  begin
    FPageNo := APageNo;
    BuildPage;
  end;

  FScroll.ScrollTop := if AAtEnd then FScroll.MaxScrollTop else 0;
end;

procedure TPrintPreviewForm.DoFirst;
begin
  ShowPage(1);
end;

procedure TPrintPreviewForm.DoLast;
begin
  ShowPage(Max(1, FPageCount));
end;

procedure TPrintPreviewForm.ReloadDoc;
begin
  { 주의: 축소판 캐시를 먼저 버린다 — 안 버리면 곁의 축소판만 옛 페이지를 보여 준다.
    본문과 축소판이 어긋나는 것은 그냥 틀린 것보다 알아채기 어렵다. }
  ClearThumbCache;

  { BuildPage 가 PreparePrint 를 다시 부르고 쪽 수를 새로 받는다. 보고 있던 쪽은
    지켜지되, 쪽 수가 줄었으면 그 안으로 당겨진다(BuildPage 의 Min/Max). }
  BuildPage;
end;

procedure TPrintPreviewForm.SetPageNo(AValue: Integer);
begin
  { 범위 밖은 잘라서 받는다 — 호스트가 계산을 조금 틀렸다고 창이 깨지면 안 된다. }
  var LNew := Max(1, Min(AValue, Max(1, FPageCount)));
  if LNew = FPageNo then
  begin
    Exit;
  end;

  ShowPage(LNew);
end;

procedure TPrintPreviewForm.TurnPage(AStep: Integer; AAtEnd: Boolean);
begin
  { 주의: 두 장 보기는 펼침면(1·2 / 3·4) 단위로 넘긴다 — 한 쪽만 올리면 LeftPageNo 가 짝수를 홀수로 내려 같은 펼침면이
    그대로 보이고, 상태줄 번호만 바뀌어 「다음」 을 두 번 눌러야 넘어갔다. }
  var LPage := if FTwoPage then LeftPageNo + AStep * 2 else FPageNo + AStep;

  if (LPage >= 1) and (LPage <= FPageCount) then
  begin
    ShowPage(LPage, AAtEnd);
  end;
end;

procedure TPrintPreviewForm.DoNext;
begin
  TurnPage(1, False);
end;

procedure TPrintPreviewForm.DoPrev;
begin
  TurnPage(-1, False);
end;

procedure TPrintPreviewForm.DoPrint;
begin
  { 주의: 어느 프린터로 보낼지는 <c>TPrintJob.Print</c> 가 묻는다(등록된 확인 훅) — 여기서
    직접 대화상자를 띄우지 않는다. 이 유닛은 FBControls 이고 인쇄 대화상자는 그보다 위
    (FBControls.Widgets)에 있어 <b>uses 할 수 없다</b>(E2200). 물어보는 자리를 잡 한 곳에
    두면 셸 메뉴·미리보기·그리드가 <b>저마다</b> 묻거나 아무도 안 묻는 일이 없다. }
  { 주의: 인쇄한 쪽이 있을 때만 닫는다 — 대화상자에서 취소하거나 프린터가 없으면 미리보기를 그대로 두어 다시 시도하게 한다.
    인쇄가 던지는 예외(프린터 없음·드라이버 오류)는 여기서 받아 알린다 — 툴바 처리기 밖으로 새면 앱의 전역 처리기로 간다. }
  var LPrinted := 0;
  try
    { 대화상자의 「현재 페이지」 — 지금 보고 있는 쪽이다. }
    var LOptions := FOptions;
    LOptions.CurrentPage := FPageNo;
    LPrinted := TPrintJob.Print(FDoc, LOptions);
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(E.ClassName + ': ' + E.Message, 'PRINT');
      ShowErrorMessage(E.Message, '', Self);

      Exit;
    end;
  end;

  if LPrinted > 0 then
  begin
    Close;
  end;
end;

procedure TPrintPreviewForm.DoExport;
begin
  ExportPrintable(FDoc, FOptions, Self);
end;

procedure TPrintPreviewForm.DoToggleThumbs;
begin
  FThumbsVisible := not FThumbsVisible;
  FThumbBox.Visible := FThumbsVisible;

  if FThumbsVisible then
  begin
    { 주의: 열 때 굽는다 — 안 볼 사람에게 렌더 비용을 물리지 않는다. }
    BuildThumbs;
  end
  else
  begin
    { 감출 때 비운다 — 100장 분량의 비트맵을 창이 닫힐 때까지 들고 있을 이유가 없다. }
    ClearThumbCache;
  end;

  { 본문이 차지할 폭이 달라졌다 — 페이지 맞춤 배율을 다시 잡는다. }
  UpdatePageExtent;
  ScheduleRaster;
end;

function TPrintPreviewForm.ThumbCellHeight: Integer;
begin
  var LW := MulDiv(CThumbW, CurrentPPI, 96);
  var LH := LW;

  if not FPageInfo.PageRect.IsEmpty and (FPageInfo.PageRect.Width > 0) then
  begin
    LH := Max(1, Round(LW * FPageInfo.PageRect.Height / FPageInfo.PageRect.Width));
  end;

  Result := LH + MulDiv(CThumbLabelH, CurrentPPI, 96) + MulDiv(CThumbGap, CurrentPPI, 96);
end;

function TPrintPreviewForm.ThumbStripPages: Integer;
const
  { D2D 가 한 장으로 받는 비트맵의 한 변 상한(대부분 장치 16384) — 여유를 둔다. }
  CMaxStripPx = 16000;
begin
  { 주의: 띠는 비트맵 한 장으로 굽는다 — 높이가 장치의 상한을 넘으면 비트맵을 만들지 못해 띠가 <b>통째로</b> 하얗게
    나왔다(A4 로 96DPI 에서 약 100쪽, 150% 에서 약 68쪽). 그 높이에 들어가는 쪽까지만 놓는다 — 넘는 쪽은 원래도 굽지 않고
    빈 종이로만 그렸고, 쪽 이동은 그대로 된다. }
  var LCellH := Max(1, ThumbCellHeight);
  Result := Min(Min(FPageCount, CThumbMaxPages), Max(1, (CMaxStripPx - MulDiv(CThumbGap, CurrentPPI, 96)) div LCellH));
  if FPageCount <= 0 then
  begin
    Result := 0;
  end;
end;

procedure TPrintPreviewForm.ClearThumbCache;
begin
  if Assigned(FThumbCache) then
  begin
    FThumbCache.Clear;
  end;
end;

procedure TPrintPreviewForm.BuildThumbs;
begin
  ClearThumbCache;

  if not Assigned(FDoc) or (FPageCount <= 0) then
  begin
    Exit;
  end;

  var LW := MulDiv(CThumbW, CurrentPPI, 96);
  var LScale := LW / Max(1.0, FPageInfo.PageRect.Width);
  var LH := Max(1, Round(FPageInfo.PageRect.Height * LScale));

  { 주의: 상한을 넘는 쪽은 굽지 않는다 — 캐시에 없으면 합칠 때 번호만 있는 빈 칸이 된다.
    이동은 그대로 되므로 기능이 사라지지는 않는다. }
  for var I := 1 to ThumbStripPages do
  begin
    var LBmp := TBitmap.Create;
    LBmp.PixelFormat := pf32bit;
    LBmp.SetSize(LW, LH);
    FillBitmap32(LBmp, clWhite);

    var LInfo := FPageInfo;
    LInfo.PageIndex := I;
    TPrintJob.RenderPageToDC(FDoc, LInfo, LBmp.Canvas.Handle, CLogicalPPI * LScale);

    FThumbCache.Add(LBmp);
  end;

  ComposeThumbs;
end;

procedure TPrintPreviewForm.ComposeThumbs;
begin
  if not Assigned(FThumbBmp) or not Assigned(FThumbView) or (FPageCount <= 0) then
  begin
    Exit;
  end;

  var LGap := MulDiv(CThumbGap, CurrentPPI, 96);
  var LLabelH := MulDiv(CThumbLabelH, CurrentPPI, 96);
  var LW := MulDiv(CThumbW, CurrentPPI, 96);
  var LCellH := ThumbCellHeight;
  var LImgH := LCellH - LLabelH - LGap;

  var LStripW := LW + LGap * 2;
  var LPages := ThumbStripPages;
  FThumbBmp.SetSize(LStripW, LPages * LCellH + LGap);

  { 주의: 띠를 <b>D2D 로</b> 그린다. 비트맵이 필요한 것과 그 안을 GDI 로 그리는 것은 다른
    문제다 — TD2DCanvas 는 ID2D1DCRenderTarget 기반이라 이 비트맵의 HDC 에 그대로
    바인딩된다(Vcl.Shell.Painter 와 같은 길). }
  var LD2D := TD2DCanvas.Create;
  try
    if not LD2D.BeginDraw(FThumbBmp.Canvas.Handle,
      Rect(0, 0, FThumbBmp.Width, FThumbBmp.Height)) then
    begin
      Exit;
    end;

    try
      LD2D.PPI := CurrentPPI;

      { 주의: 띠 그림의 바탕도 같은 색이어야 한다 — 레일만 어둡게 하면 그림이 덮은 자리에
        옛 색이 남아 <b>레일 안에 또 하나의 상자</b>가 생긴다. }
      LD2D.FillRect(Rect(0, 0, FThumbBmp.Width, FThumbBmp.Height), PreviewRailColor);

      { 11px(96DPI 기준) = 8.25pt. 주의: 크기를 pt 로 주면 배율은 PPI 가 알아서 먹인다 —
        Font.Height 를 MulDiv 로 직접 올리지 않는다. }
      LD2D.SetFont(Font.Name, 11 * 72 / 96);

      for var I := 1 to LPages do
      begin
        var LTop := LGap + (I - 1) * LCellH;
        var LCell := Rect(LGap, LTop, LGap + LW, LTop + LImgH);

        if I <= FThumbCache.Count then
        begin
          LD2D.DrawBitmap(FThumbCache[I - 1], LCell);
        end
        else
        begin
          { 상한을 넘어 굽지 않은 쪽 — 빈 종이로 둔다. }
          LD2D.FillRect(LCell, clWhite);
        end;

        { 테두리 — 지금 보고 있는 쪽만 굵고 진하게. }
        if I = FPageNo then
        begin
          LD2D.DrawRect(LCell, clHighlight, 1.0, Max(2, MulDiv(2, CurrentPPI, 96)));
        end
        else
        begin
          LD2D.DrawRect(LCell, clSilver);
        end;

        { 주의: 바탕을 밝게 바꾸면 <b>글자색도 같이 뒤집어야 한다</b> — 흰 번호가 밝은 회색 위에
          남으면 쪽 번호가 사실상 사라진다(바탕만 고치고 넘어가기 쉬운 자리다). }
        var LNo := IntToStr(I);
        var LTextW := LD2D.TextWidth(LNo);
        LD2D.DrawText(LNo, LGap + (LW - LTextW) div 2, LCell.Bottom + 1, clBlack);
      end;
    finally
      LD2D.EndDraw;
    end;
  finally
    LD2D.Free;
  end;

  FThumbView.SetBounds(-FThumbBox.ScrollLeft, -FThumbBox.ScrollTop, FThumbBmp.Width, FThumbBmp.Height);
  FThumbView.BitmapChanged;

  { 지금 쪽이 띠에서 벗어나 있으면 보이는 데까지 옮긴다. }
  if FPageNo <= LPages then
  begin
    FThumbBox.ScrollIntoView((FPageNo - 1) * LCellH, FPageNo * LCellH + LGap);
  end;
end;

procedure TPrintPreviewForm.UpdateThumbs;
begin
  if not FThumbsVisible then
  begin
    Exit;
  end;

  { 장수가 달라졌으면 다시 굽는다 — 두 장 보기 전환·문서 갱신에서 그렇다. }
  if FThumbCache.Count <> ThumbStripPages then
  begin
    BuildThumbs;

    Exit;
  end;

  ComposeThumbs;
end;

procedure TPrintPreviewForm.ThumbMouseDown(ASender: TObject; AButton: TMouseButton;
  AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton <> mbLeft) or (FPageCount <= 0) then
  begin
    Exit;
  end;

  var LCellH := ThumbCellHeight;
  if LCellH <= 0 then
  begin
    Exit;
  end;

  var LPage := (AY - MulDiv(CThumbGap, CurrentPPI, 96)) div LCellH + 1;
  LPage := Max(1, Min(LPage, FPageCount));

  if LPage = FPageNo then
  begin
    Exit;
  end;

  ShowPage(LPage);
end;

procedure TPrintPreviewForm.DoCloseView;
begin
  Close;
end;

{$ENDREGION}


function ExportPrintable(const ADoc: IPrintable; const AOptions: TPrintOptions;
  AOwner: TComponent): Integer;
begin
  Result := 0;
  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  { 이 문서를 받는 필터만 — 대화상자의 순서는 이 배열의 순서다 }
  var LFilters := TPrintExport.FiltersFor(ADoc);
  if LFilters = nil then
  begin
    Exit;
  end;

  var LDlg := TSaveDialog.Create(AOwner);
  try
    var LFilterText := '';
    for var LIndex in LFilters do
    begin
      LFilterText := LFilterText + (if LFilterText = '' then '' else '|') + TPrintExport.Filter(LIndex).DialogFilter;
    end;
    LDlg.Filter := LFilterText;
    LDlg.Options := LDlg.Options + [ofOverwritePrompt, ofPathMustExist];

    { 주의: <b>PDF 가 등록돼 있으면 그것을 기본으로 고른다.</b> 인쇄 미리보기에서 「파일로」는
      대개 PDF 를 뜻한다 — 화면 그림 한 장이 아니라 <b>문서</b>를 받으려는 것이다.
      그림 필터가 먼저 등록돼 있다는 이유로 PNG 가 기본이면, 여러 쪽을 내보내려던
      사람이 <b>쪽마다 갈라진 그림 파일</b>을 받게 된다.

      주의: 확장자 문자열로만 고른다 — 여기서 PDF 유닛을 <c>uses</c> 하면 controls 가
      pdf 에 의존하게 된다. 이 판정에는 그럴 필요가 없다. }
    var LPick := 0;
    for var I := 0 to High(LFilters) do
    begin
      var LF := TPrintExport.Filter(LFilters[I]);
      if Assigned(LF) and SameText(LF.Extension, '.pdf') then
      begin
        LPick := I;

        Break;
      end;
    end;

    LDlg.FilterIndex := LPick + 1;

    var LFirst := TPrintExport.Filter(LFilters[LPick]);
    if Assigned(LFirst) then
    begin
      LDlg.DefaultExt := Copy(LFirst.Extension, 2, MaxInt);   { 점을 뺀다 }
    end;

    if not LDlg.Execute then
    begin
      Exit;
    end;

    { 주의: 대화상자의 FilterIndex 는 1부터다 — 배열의 순서와 맞추려면 하나 뺀다. }
    var LChosen := TPrintExport.Filter(LFilters[EnsureRange(LDlg.FilterIndex - 1, 0, High(LFilters))]);
    var LAsking: IPrintExportAskFilter;
    if Supports(LChosen, IPrintExportAskFilter, LAsking) then
    begin
      LChosen := LAsking.Ask(AOwner);
      if not Assigned(LChosen) then
      begin
        Exit;
      end;
    end;
    Result := TPrintExport.Execute(LChosen, ADoc, AOptions, LDlg.FileName, CExportDpi);

    if Result = 0 then
    begin
      ShowWarningMessage(SLangDef('print.preview.export.empty', '내보낼 페이지가 없습니다.'));
    end;
  finally
    LDlg.Free;
  end;
end;

var
  PrintPreviewResStrings: array[0..2] of TResStringItem;

initialization
  PrintPreviewResStrings[0].Res := @SPrintPreviewExpandHookFailedFormat; PrintPreviewResStrings[0].Name := 'SPrintPreviewExpandHookFailedFormat';
  PrintPreviewResStrings[1].Res := @SPrintPreviewPageViewDescriptionFormat; PrintPreviewResStrings[1].Name := 'SPrintPreviewPageViewDescriptionFormat';
  PrintPreviewResStrings[2].Res := @SPrintPreviewThumbViewDescriptionFormat; PrintPreviewResStrings[2].Name := 'SPrintPreviewThumbViewDescriptionFormat';
  RegisterLangStrings('Vcl.PrintPreview', PrintPreviewResStrings);

finalization
  UnregisterLangStrings(PrintPreviewResStrings);

end.
