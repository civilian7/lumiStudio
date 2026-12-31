{ Node-link graph view - takes points and lines, lays them out itself, and does zoom, pan, drag and highlight.

  Warning: it does not know what the graph is of. A point is only a key (<c>Id</c>) and a name, and pressing it only
  reports the key - whether a document graph, dependencies or a family tree, the caller gives it meaning. Layout is
  <see cref="TGraphLayout"/>'s job, and this control handles only screen coordinates and gestures.

  Warning: there are two coordinate systems. Layout is solved in logical coordinates (96 DPI pixels, independent of
  DPI), and at drawing they are multiplied by <c>zoom × scale</c>, translated and converted to device pixels. So the
  layout does not shake when moving monitors.

  Warning: until the user touches the view it always follows "fit all". If points scatter off screen while finding
  their places there is nothing to see. Once zoomed or panned, the user's viewpoint is kept from then on. }
unit Vcl.GraphView;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.GraphLayout;
{$ENDREGION}

type
  /// <summary>When to show point names.</summary>
  TGraphLabels = (
    glAuto,
    glAlways,
    glNever
  );

  /// <summary>Notification about one point.</summary>
  /// <param name="ASender">The graph view.</param>
  /// <param name="AId">Key of that point. Empty string if (hover) moved off a point.</param>
  TGraphNodeEvent = procedure(ASender: TObject; const AId: string) of object;

  /// <summary>Place hit on the floating zoom bar.</summary>
  TZoomBarHit = (
    zbhNone,
    zbhIn,
    zbhOut,
    zbhFit,
    zbhTrack,
    zbhActual
  );

  /// <summary>Conversion between logical coordinates (96 DPI) and screen coordinates, with the zoom and pan
/// values.</summary>
  /// <remarks>Warning: the origin is the client center - <c>screen = center + pan + logical × (zoom × scale)</c>.
  ///   The pan is in device px, so when DPI changes it must be moved by the same ratio with <see cref="Rescale"/> to
  ///   keep the place you were looking at.
  ///   <para>Shared by the graph view (<see cref="TGraphView"/>) and other zoom and pan screens (for example an app's
  ///   canvas).</para></remarks>
  TZoomViewport = record
    /// <summary>Zoom (1 = actual size).</summary>
    Zoom: Single;
    /// <summary>Horizontal pan (device px).</summary>
    PanX: Single;
    /// <summary>Vertical pan (device px).</summary>
    PanY: Single;

    /// <summary>Zoom 1, pan 0.</summary>
    class function Create: TZoomViewport; static;
    /// <summary>Screen point to logical point.</summary>
    /// <param name="AX">Screen (client) horizontal position.</param>
    /// <param name="AY">Screen (client) vertical position.</param>
    /// <param name="AClientW">Client width (device px).</param>
    /// <param name="AClientH">Client height (device px).</param>
    /// <param name="ADeviceScale">DPI scale (<c>CurrentPPI / 96</c>).</param>
    /// <returns>Logical coordinates.</returns>
    function  ToLogical(AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale: Single): TPointF;
    /// <summary>Logical point to screen point (inverse of <see cref="ToLogical"/>).</summary>
    /// <returns>Client coordinates (device px).</returns>
    function  ToScreen(AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale: Single): TPointF;
    /// <summary>Changes the zoom so that the logical point at screen position (AX, AY) stays in place.</summary>
    /// <param name="AZoom">New zoom - clamped to <paramref name="AMinZoom"/>~<paramref name="AMaxZoom"/>.</param>
    procedure ZoomAt(AZoom, AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale, AMinZoom, AMaxZoom: Single);
    /// <summary>Zooms and pans so the logical box fits on screen with margins.</summary>
    /// <param name="ABox">Logical box that must fit.</param>
    /// <param name="AMargin">Edge margin (96 DPI logical px).</param>
    /// <param name="AMaxFitZoom">Zoom not to exceed when fitting - prevents endless growth when the box is flat (the
    /// graph uses 1).</param>
    procedure FitBox(const ABox: TRectF; AClientW, AClientH: Integer; ADeviceScale, AMargin, AMinZoom, AMaxZoom,
      AMaxFitZoom: Single);
    /// <summary>Moves by the given screen px.</summary>
    procedure PanBy(ADX, ADY: Single);
    /// <summary>DPI changed to M/D - moves the pan by the same ratio (called from <c>ChangeScale</c>).</summary>
    procedure Rescale(M, D: Integer);
  end;

  /// <summary>One point entered in the designer - an item of <see cref="TGraphView.Nodes"/>.</summary>
  /// <remarks>Changing a value goes into the graph right away. The position is decided by the layout, so it is not
  /// held.</remarks>
  TGraphNodeItem = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FDim: Boolean;
    FGroup: Integer;
    FId: string;
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetDim(AValue: Boolean);
    procedure SetGroup(AValue: Integer);
    procedure SetId(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Point data to put into the graph.</summary>
    function  ToNode: TGraphNode;
  published
    /// <summary>Key of the point - lines point to points with this value. If empty it is not put into the graph.</summary>
    property Id: string read FId write SetId;
    /// <summary>Name shown next to the point.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Color group. The same value gets the same color.</summary>
    property Group: Integer read FGroup write SetGroup default 0;
    /// <summary>Whether to draw faintly.</summary>
    property Dim: Boolean read FDim write SetDim default False;
    /// <summary>Color of the point. <c>clNone</c> uses the group color.</summary>
    property Color: TColor read FColor write SetColor default clNone;
  end;

  /// <summary>One line entered in the designer - an item of <see cref="TGraphView.Edges"/>.</summary>
  TGraphEdgeItem = class(TCollectionItem)
  private
    FFromId: string;
    FToId: string;
    procedure SetFromId(const AValue: string);
    procedure SetToId(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Key of the point the line leaves.</summary>
    property FromId: string read FFromId write SetFromId;
    /// <summary>Key of the point the line enters. If it points to an unknown point or itself it is not put into the graph
/// (the item stays).</summary>
    property ToId: string read FToId write SetToId;
  end;

  /// <summary>Point list - <see cref="TGraphView.Nodes"/>.</summary>
  TGraphNodes = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGraphNodeItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds one item.</summary>
    function  Add: TGraphNodeItem;
    /// <summary>Gets an item by index.</summary>
    property Items[AIndex: Integer]: TGraphNodeItem read GetItem; default;
  end;

  /// <summary>Line list - <see cref="TGraphView.Edges"/>.</summary>
  TGraphEdges = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGraphEdgeItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds one item.</summary>
    function  Add: TGraphEdgeItem;
    /// <summary>Gets an item by index.</summary>
    property Items[AIndex: Integer]: TGraphEdgeItem read GetItem; default;
  end;

  /// <summary>Zoom bar floating at the right edge (zoom in, log scale slider, zoom out, fit window, actual size) -
/// drawing and hit testing.</summary>
  /// <remarks>Warning: it is not a control - the control using it calls <see cref="Paint"/> at the very end of its own
  ///   <c>DoPaintD2D</c> and <see cref="HitTest"/> at the very start of mouse handling. Drawing and hit testing use
  ///   the same formulas, so they do not diverge.
  ///   <para>Warning: <c>APPI</c> is the scale that enlarges sizes - a control using app zoom passes
  ///   <c>CurrentPPI × ZoomFactor</c>.</para></remarks>
  TZoomBar = class
  private
    FBottomRight: Boolean;
    FHover: TZoomBarHit;
    FMaxZoom: Single;
    FMinZoom: Single;
    FSliderDrag: Boolean;
    function  BarRect(const AClient: TRect; APPI: Integer): TRect;
    function  ThumbY(AZoom: Single; const AClient: TRect; APPI: Integer): Integer;
    function  TrackRect(const AClient: TRect; APPI: Integer): TRect;
  public
    /// <summary>Center of the slider handle (client coordinates) - at that zoom.</summary>
    function  ThumbPoint(AZoom: Single; const AClient: TRect; APPI: Integer): TPoint;
    /// <summary>Creates it.</summary>
    /// <param name="AMinZoom">Zoom at the bottom of the slider.</param>
    /// <param name="AMaxZoom">Zoom at the top of the slider.</param>
    constructor Create(AMinZoom, AMaxZoom: Single);

    /// <summary>Where on the bar that position is.</summary>
    /// <param name="AX">Client horizontal position.</param>
    /// <param name="AY">Client vertical position.</param>
    /// <param name="AClient">Client rectangle the bar floats over.</param>
    /// <param name="APPI">Size scale (96 = 100%).</param>
    /// <returns>The hit place. <c>zbhNone</c> outside the bar.</returns>
    function  HitTest(AX, AY: Integer; const AClient: TRect; APPI: Integer): TZoomBarHit;
    /// <summary>Draws the bar - the description of a hovered button is drawn directly left of the bar.</summary>
    /// <param name="ACanvas">Open D2D frame.</param>
    /// <param name="AFontName">Font name (usually the control's <c>Font.Name</c>).</param>
    /// <param name="AZoom">Current zoom - used for the handle position and the percent text.</param>
    procedure Paint(ACanvas: TD2DCanvas; const AFontName: string; AZoom: Single; const AClient: TRect; APPI: Integer);
    /// <summary>Slider vertical position to zoom (log scale) - does not change the zoom. The caller puts it into its
/// viewport.</summary>
    function  ZoomFromSlider(AY: Integer; const AClient: TRect; APPI: Integer): Single;

    /// <summary>Places it in the bottom right corner (default is the middle of the right edge).</summary>
    property BottomRight: Boolean read FBottomRight write FBottomRight;
    /// <summary>Place the mouse is over - used by drawing for highlight. The caller repaints when it changes.</summary>
    property Hover: TZoomBarHit read FHover write FHover;
    /// <summary>Zoom at the top of the slider.</summary>
    property MaxZoom: Single read FMaxZoom;
    /// <summary>Zoom at the bottom of the slider.</summary>
    property MinZoom: Single read FMinZoom;
    /// <summary>Whether the slider is being dragged.</summary>
    property SliderDrag: Boolean read FSliderDrag write FSliderDrag;
  end;

  /// <summary>Node-link graph view.</summary>
  [ComponentPlatforms(pfidWindows)]
  TGraphView = class(TCustomControl, IAccessibleControl, IViewTarget)
  private
    FDownAt: TPoint;
    FDragNode: Integer;
    FDragging: Boolean;
    FEdges: TGraphEdges;
    FFocusId: string;
    FHot: Integer;
    FLastAt: TPoint;
    FLayout: TGraphLayout;
    { The number of times code (AddNode and so on) changed the graph, and the version Nodes and Edges last matched with
      the graph.
      Warning: if the two differ, reading Nodes or Edges rebuilds them from the graph - so what is written to .dfm is
      always the current graph. }
    FModelVersion: Integer;
    FNodes: TGraphNodes;
    FPanning: Boolean;
    FSelected: Integer;
    FShowLabels: TGraphLabels;
    FShowZoomBar: Boolean;
    FSnapVersion: Integer;
    FSyncing: Boolean;
    FTimer: TTimer;
    FUpdateCount: Integer;
    FUserMoved: Boolean;
    FViewport: TZoomViewport;
    FZoomBar: TZoomBar;

    FOnNodeClick: TGraphNodeEvent;
    FOnNodeHover: TGraphNodeEvent;
    procedure CancelDrag;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure WMCancelMode(var AMsg: TMessage); message WM_CANCELMODE;
    function  DeviceScale: Single;
    procedure FitView;
    procedure ApplyModel;
    function  GetEdgeCount: Integer;
    function  GetEdges: TGraphEdges;
    function  GetNodeCount: Integer;
    function  GetNodes: TGraphNodes;
    function  IsEdgesStored: Boolean;
    function  IsNodesStored: Boolean;
    procedure ModelChanged;
    procedure SetEdges(AValue: TGraphEdges);
    procedure SetNodes(AValue: TGraphNodes);
    procedure SnapshotModel;
    function  NodeAt(AX, AY: Integer): Integer;
    function  NodeColor(const ANode: TGraphPlaced): TColor;
    function  NodeRadius(const ANode: TGraphPlaced): Single;
    function  OrderedIndexes: TArray<Integer>;
    procedure PaintGraph(ACanvas: TD2DCanvas);
    procedure SetFocusId(const AValue: string);
    procedure SetHot(AValue: Integer);
    procedure SetShowLabels(AValue: TGraphLabels);
    procedure SetShowZoomBar(AValue: Boolean);
    procedure SetZoomAt(AZoom, AX, AY: Single);
    procedure StartLayout;
    function  ToLogical(AX, AY: Single): TPointF;
    function  ToScreen(AX, AY: Single): TPointF;
    procedure Tick(ASender: TObject);
    function  ZoomBarPPI: Integer;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>A point was clicked - raises <see cref="OnNodeClick"/>.</summary>
    procedure DoNodeClick(const AId: string); virtual;
    /// <summary>The hovered point changed - raises <see cref="OnNodeHover"/>.</summary>
    procedure DoNodeHover(const AId: string); virtual;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    function  WantKeyDlgCode: Word; override;

    { IAccessibleControl }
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Starts putting points and lines in all at once - layout and drawing are deferred until
/// <see cref="EndUpdate"/>.</summary>
    procedure BeginUpdate;
    /// <summary>Ends putting in - places new points next to neighbors and runs the layout.</summary>
    procedure EndUpdate;
    /// <summary>Deletes all points and lines. Also forgets the user's viewpoint (the next layout follows fit all
/// again).</summary>
    procedure Clear;
    /// <summary>Deletes only all lines - points and positions remain. When putting all lines in again (inside
/// <see cref="BeginUpdate"/>).</summary>
    procedure ClearEdges;
    /// <summary>Adds a point. If the same <c>Id</c> exists, only name, group and faintness change and the position
/// stays.</summary>
    /// <param name="ANode">The point. <c>Id</c> cannot be empty (ignored if empty).</param>
    procedure AddNode(const ANode: TGraphNode);
    /// <summary>Adds a line. Unknown points, self loops and repeats in the same direction are ignored.</summary>
    procedure AddEdge(const AFrom, ATo: string);
    /// <summary>Deletes a point and the lines touching it.</summary>
    procedure RemoveNode(const AId: string);
    /// <summary>Deletes only the lines going out of that point - when putting one point's lines in again (inside
/// <see cref="BeginUpdate"/>).</summary>
    procedure RemoveEdgesFrom(const AId: string);
    /// <summary>Zooms and pans so that all points fit on screen. Keeps following as the layout moves afterwards.</summary>
    procedure FitAll;
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>Moves that point to the middle of the screen (zoom unchanged).</summary>
    procedure CenterOn(const AId: string);
    /// <summary>Whether there is a point with that key.</summary>
    function  HasNode(const AId: string): Boolean;

    /// <summary>Point to keep highlighted - when not hovering, this point and its neighbors are lit. Empty means
/// none.</summary>
    property FocusId: string read FFocusId write SetFocusId;
    /// <summary>Number of points.</summary>
    property NodeCount: Integer read GetNodeCount;
    /// <summary>Number of lines.</summary>
    property EdgeCount: Integer read GetEdgeCount;
  published
    property Align;
    property Anchors;
    /// <summary>Line list - lines entered in the designer. Reading gives the current lines of the graph (including those
/// added with <see cref="AddEdge"/>).</summary>
    /// <remarks>Warning: they may be put in before the points - all lines are put in again on every change.</remarks>
    property Edges: TGraphEdges read GetEdges write SetEdges stored IsEdgesStored;
    property Enabled;
    property Font;
    property Hint;
    /// <summary>Point list - points entered in the designer. Reading gives the current points of the graph (including
/// those added with <see cref="AddNode"/>).</summary>
    /// <remarks>Warning: reading this list after code changed the graph creates the items anew - items held before are
    /// gone.</remarks>
    property Nodes: TGraphNodes read GetNodes write SetNodes stored IsNodesStored;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    /// <summary>When to show point names - <c>glAuto</c> only when zoomed in enough or for highlighted points.</summary>
    property ShowLabels: TGraphLabels read FShowLabels write SetShowLabels default glAuto;
    /// <summary>Whether to show the zoom bar floating at the right edge (zoom in, slider, zoom out, fit window, actual
/// size).</summary>
    /// <remarks>Same look and place as the ERD viewer (<c>TErdViewer</c>) - the hand goes to the same spot moving
    /// between the two screens.</remarks>
    property ShowZoomBar: Boolean read FShowZoomBar write SetShowZoomBar default True;
    /// <summary>A point was clicked (released without dragging). Keyboard Enter too.</summary>
    property OnNodeClick: TGraphNodeEvent read FOnNodeClick write FOnNodeClick;
    /// <summary>The point under the mouse changed. Leaving a point arrives with an empty key.</summary>
    property OnNodeHover: TGraphNodeEvent read FOnNodeHover write FOnNodeHover;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  System.Lang,   { SLangDef — 확대 막대의 설명 }
  Vcl.Themes;
{$ENDREGION}

const
  /// <summary>확대의 한계.</summary>
  ZOOM_MIN = 0.1;
  ZOOM_MAX = 4.0;
  /// <summary>「전체 보기」의 가장자리 여백(96DPI 논리 px).</summary>
  FIT_MARGIN = 40;
  /// <summary>점 반지름 — 바닥과 연결 수에 따른 덧셈의 상한(96DPI 논리 px).</summary>
  NODE_R_MIN = 4.0;
  NODE_R_GROW = 9.0;
  /// <summary>점을 맞혔다고 치는 여유(장치 px 에 더함, 96DPI 논리 px).</summary>
  HIT_SLOP = 3;
  /// <summary>이름과 점 사이(96DPI 논리 px).</summary>
  LABEL_GAP = 2;
  /// <summary><c>glAuto</c> 에서 이름을 보이기 시작하는 확대.</summary>
  LABEL_ZOOM = 0.8;
  /// <summary><c>glAuto</c> 에서 점이 이만큼 적으면 확대와 상관없이 이름을 보인다.</summary>
  LABEL_FEW = 30;
  /// <summary>배치 한 틱(ms).</summary>
  TICK_MS = 16;
  /// <summary>한 틱에 쓸 계산량(점 쌍 수) — 점이 많으면 틱마다 걸음 수를 줄인다.</summary>
  TICK_BUDGET = 400000;
  /// <summary>설계 화면에서 한 번에 풀 틱 수.</summary>
  DESIGN_TICKS = 60;

  { 확대 막대(96DPI 논리값) — ERD 뷰어와 같은 치수. 주의: 그리기와 맞히기가 <b>같은 식</b>을 쓴다. }
  ZB_BTN = 26;
  ZB_MARGIN = 10;
  ZB_GAP = 6;
  ZB_TRACK = 100;
  ZB_THUMB_R = 7;
  /// <summary>「+」·「−」 한 번에 바뀌는 비율.</summary>
  ZB_STEP = 1.25;

  /// <summary>무리 색 — 밝은·어두운 테마 양쪽에서 읽히는 중간 채도. 0 번은 테마의 강조색을 쓴다.</summary>
  GROUP_COLORS: array[0..9] of TColor = (
    0,
    $00F48542,
    $003543EA,
    $0005BCFB,
    $0053A834,
    $00BC47AB,
    $00C1AC00,
    $004370FF,
    $0042B37C,
    $007A40EC
  );

{$REGION 'TZoomViewport'}

class function TZoomViewport.Create: TZoomViewport;
begin
  Result.Zoom := 1.0;
  Result.PanX := 0;
  Result.PanY := 0;
end;

procedure TZoomViewport.FitBox(const ABox: TRectF; AClientW, AClientH: Integer; ADeviceScale, AMargin, AMinZoom,
  AMaxZoom, AMaxFitZoom: Single);
begin
  var LMargin := AMargin * ADeviceScale;
  var LAvailW := Max(1.0, AClientW - 2 * LMargin);
  var LAvailH := Max(1.0, AClientH - 2 * LMargin);
  var LBoxW := Max(1.0, ABox.Width) * ADeviceScale;
  var LBoxH := Max(1.0, ABox.Height) * ADeviceScale;

  Zoom := EnsureRange(Min(Min(LAvailW / LBoxW, LAvailH / LBoxH), AMaxFitZoom), AMinZoom, AMaxZoom);

  var LScale := Zoom * ADeviceScale;
  PanX := -(ABox.Left + ABox.Width / 2) * LScale;
  PanY := -(ABox.Top + ABox.Height / 2) * LScale;
end;

procedure TZoomViewport.PanBy(ADX, ADY: Single);
begin
  PanX := PanX + ADX;
  PanY := PanY + ADY;
end;

procedure TZoomViewport.Rescale(M, D: Integer);
begin
  PanX := PanX * M / D;
  PanY := PanY * M / D;
end;

function TZoomViewport.ToLogical(AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale: Single): TPointF;
begin
  var LScale := Zoom * ADeviceScale;
  Result.X := (AX - AClientW / 2 - PanX) / LScale;
  Result.Y := (AY - AClientH / 2 - PanY) / LScale;
end;

function TZoomViewport.ToScreen(AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale: Single): TPointF;
begin
  var LScale := Zoom * ADeviceScale;
  Result.X := AClientW / 2 + PanX + AX * LScale;
  Result.Y := AClientH / 2 + PanY + AY * LScale;
end;

procedure TZoomViewport.ZoomAt(AZoom, AX, AY: Single; AClientW, AClientH: Integer; ADeviceScale, AMinZoom,
  AMaxZoom: Single);
begin
  var LBefore := ToLogical(AX, AY, AClientW, AClientH, ADeviceScale);
  Zoom := EnsureRange(AZoom, AMinZoom, AMaxZoom);

  var LScale := Zoom * ADeviceScale;
  PanX := AX - AClientW / 2 - LBefore.X * LScale;
  PanY := AY - AClientH / 2 - LBefore.Y * LScale;
end;

{$ENDREGION}

{$REGION 'TZoomBar'}

constructor TZoomBar.Create(AMinZoom, AMaxZoom: Single);
begin
  inherited Create;

  FMinZoom := AMinZoom;
  FMaxZoom := AMaxZoom;
  FHover := zbhNone;
end;

{ 오른쪽 가장자리, 세로 가운데 — ERD 뷰어와 같은 자리. }
function TZoomBar.BarRect(const AClient: TRect; APPI: Integer): TRect;
begin
  var LRight := AClient.Right - MulDiv(ZB_MARGIN, APPI, 96);
  var LHeight := MulDiv(ZB_BTN, APPI, 96) * 4 + MulDiv(ZB_TRACK, APPI, 96) + MulDiv(ZB_GAP, APPI, 96) * 4;
  Result.Left := LRight - MulDiv(ZB_BTN, APPI, 96);
  Result.Right := LRight;
  if FBottomRight then
    // 주의: 퍼센트 글이 마지막 단추 밑에 그려진다 — 그 자리를 남긴다.
    Result.Top := AClient.Bottom - MulDiv(ZB_MARGIN + 20, APPI, 96) - LHeight
  else
    Result.Top := AClient.Top + (AClient.Height - LHeight) div 2;
  Result.Bottom := Result.Top + LHeight;
end;

function TZoomBar.HitTest(AX, AY: Integer; const AClient: TRect; APPI: Integer): TZoomBarHit;
begin
  Result := zbhNone;

  var LBtn := MulDiv(ZB_BTN, APPI, 96);
  var LGap := MulDiv(ZB_GAP, APPI, 96);
  var LBar := BarRect(AClient, APPI);

  if (AX < LBar.Left - MulDiv(4, APPI, 96)) or (AX > LBar.Right + MulDiv(4, APPI, 96)) then
  begin
    Exit;
  end;

  if (AY >= LBar.Top) and (AY < LBar.Top + LBtn) then
  begin
    Exit(zbhIn);
  end;

  var LTrack := TrackRect(AClient, APPI);

  if (AY >= LTrack.Top) and (AY <= LTrack.Bottom) then
  begin
    Exit(zbhTrack);
  end;

  var LOutTop := LTrack.Bottom + LGap;

  if (AY >= LOutTop) and (AY < LOutTop + LBtn) then
  begin
    Exit(zbhOut);
  end;

  var LFitTop := LOutTop + LBtn + LGap;

  if (AY >= LFitTop) and (AY < LFitTop + LBtn) then
  begin
    Exit(zbhFit);
  end;

  var LActualTop := LFitTop + LBtn + LGap;

  if (AY >= LActualTop) and (AY < LActualTop + LBtn) then
  begin
    Exit(zbhActual);
  end;
end;

procedure TZoomBar.Paint(ACanvas: TD2DCanvas; const AFontName: string; AZoom: Single; const AClient: TRect;
  APPI: Integer);

  procedure DrawButton(ACX, ACY, ARadius: Integer; const ALabel: string; AFontSize: Integer; AHit: TZoomBarHit);
  begin
    var LHot := FHover = AHit;
    var LBg := Theme('button.bg');
    var LFg := Theme('text');
    var LAlpha: Single := 0.7;

    if LHot then
    begin
      LBg := Theme('accent');
      LFg := clWhite;
      LAlpha := 0.95;
    end;

    ACanvas.FillCircle(ACX, ACY, ARadius, LBg, LAlpha);
    ACanvas.SetFont(AFontName, AFontSize);

    // 기호(+ · − · ⤢)는 기준선 탓에 아래로 처져 보인다 — 한 점 올린다(ERD 뷰어와 같은 보정).
    ACanvas.DrawText(ALabel, ACX - ACanvas.TextWidth(ALabel) div 2,
      ACY - ACanvas.TextHeight(ALabel) div 2 - 1, LFg);
  end;

begin
  var LBtn := MulDiv(ZB_BTN, APPI, 96);
  var LGap := MulDiv(ZB_GAP, APPI, 96);
  var LBar := BarRect(AClient, APPI);
  var LTrack := TrackRect(AClient, APPI);
  var LRadius := LBtn div 2;
  var LCX := (LBar.Left + LBar.Right) div 2;
  var LPad := MulDiv(4, APPI, 96);

  // 반투명 알약 — 뒤의 그림이 비쳐 「떠 있다」로 읽힌다.
  ACanvas.FillRoundRect(Rect(LBar.Left - LPad, LBar.Top - LPad, LBar.Right + LPad, LBar.Bottom + LPad),
    LRadius + LPad, Theme('bg'), 0.5);

  DrawButton(LCX, LBar.Top + LRadius, LRadius, '+', 14, zbhIn);

  ACanvas.DrawLine(LCX, LTrack.Top + MulDiv(6, APPI, 96), LCX, LTrack.Bottom - MulDiv(6, APPI, 96), Theme('border'),
    0.3, MulDiv(2, APPI, 96));
  ACanvas.FillCircle(LCX, ThumbY(AZoom, AClient, APPI), MulDiv(ZB_THUMB_R, APPI, 96), Theme('accent'), 0.8);

  var LOutY := LTrack.Bottom + LGap + LRadius;
  var LFitY := LOutY + LBtn + LGap;
  var LActualY := LFitY + LBtn + LGap;

  DrawButton(LCX, LOutY, LRadius, '-', 14, zbhOut);
  DrawButton(LCX, LFitY, LRadius, '⤢', 13, zbhFit);
  DrawButton(LCX, LActualY, LRadius, '1:1', 7, zbhActual);

  ACanvas.SetFont(AFontName, 7);
  var LPercent := Format('%.0f%%', [AZoom * 100]);
  ACanvas.DrawText(LPercent, LCX - ACanvas.TextWidth(LPercent) div 2, LActualY + LRadius + MulDiv(4, APPI, 96),
    Theme('text.secondary'), 0.5);

  if FHover in [zbhIn, zbhOut, zbhFit, zbhActual] then
  begin
    var LTip: string;
    var LTipCY: Integer;

    case FHover of
      zbhIn:
      begin
        LTip := SLangDef('graph.zoom_in', '확대');
        LTipCY := LBar.Top + LRadius;
      end;
      zbhOut:
      begin
        LTip := SLangDef('graph.zoom_out', '축소');
        LTipCY := LOutY;
      end;
      zbhFit:
      begin
        LTip := SLangDef('graph.fit', '창에 맞춤');
        LTipCY := LFitY;
      end;
    else
      LTip := SLangDef('graph.zoom_actual', '실제 크기');
      LTipCY := LActualY;
    end;

    // 주의: 설명은 막대 <b>왼쪽</b>에 직접 그린다 — 막대는 한 컨트롤 안의 그림이라 단추마다 힌트를 걸 수 없다.
    ACanvas.SetFont(AFontName, 8);
    var LTipPad := MulDiv(6, APPI, 96);
    var LTipW := ACanvas.TextWidth(LTip);
    var LTipH := ACanvas.TextHeight(LTip);
    var LTipX := LBar.Left - LTipW - LTipPad * 2 - MulDiv(8, APPI, 96);
    var LTipY := LTipCY - (LTipH + LTipPad * 2) div 2;
    var LTipRect := Rect(LTipX, LTipY, LTipX + LTipW + LTipPad * 2, LTipY + LTipH + LTipPad * 2);

    ACanvas.FillRoundRect(LTipRect, MulDiv(4, APPI, 96), Theme('button.bg'), 0.9);
    ACanvas.DrawRoundRectOutline(LTipRect, MulDiv(4, APPI, 96), Theme('border'), 0.5, 1.0);
    ACanvas.DrawText(LTip, LTipX + LTipPad, LTipY + LTipPad, Theme('text'));
  end;
end;

function TZoomBar.ThumbY(AZoom: Single; const AClient: TRect; APPI: Integer): Integer;
begin
  var LTrack := TrackRect(AClient, APPI);
  var LRatio := (Ln(EnsureRange(AZoom, FMinZoom, FMaxZoom)) - Ln(FMinZoom)) / (Ln(FMaxZoom) - Ln(FMinZoom));
  Result := LTrack.Bottom - Round(LRatio * (LTrack.Bottom - LTrack.Top));
end;

function TZoomBar.ThumbPoint(AZoom: Single; const AClient: TRect; APPI: Integer): TPoint;
begin
  var LTrack := TrackRect(AClient, APPI);
  Result := Point((LTrack.Left + LTrack.Right) div 2, ThumbY(AZoom, AClient, APPI));
end;

function TZoomBar.TrackRect(const AClient: TRect; APPI: Integer): TRect;
begin
  var LBar := BarRect(AClient, APPI);
  var LTop := LBar.Top + MulDiv(ZB_BTN, APPI, 96) + MulDiv(ZB_GAP, APPI, 96);
  Result := Rect(LBar.Left, LTop, LBar.Right, LTop + MulDiv(ZB_TRACK, APPI, 96));
end;

{ 슬라이더는 <b>로그 눈금</b>이다 — 0.1~4 배를 고르게 펴야 1 배 둘레를 손으로 고를 수 있다. }
function TZoomBar.ZoomFromSlider(AY: Integer; const AClient: TRect; APPI: Integer): Single;
begin
  var LTrack := TrackRect(AClient, APPI);
  var LRatio := 1.0 - EnsureRange((AY - LTrack.Top) / Max(LTrack.Bottom - LTrack.Top, 1), 0.0, 1.0);
  Result := Exp(Ln(FMinZoom) + LRatio * (Ln(FMaxZoom) - Ln(FMinZoom)));
end;

{$ENDREGION}

{$REGION 'TGraphView'}

{ TGraphNodeItem }

constructor TGraphNodeItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
end;

procedure TGraphNodeItem.Assign(ASource: TPersistent);
begin
  if ASource is TGraphNodeItem then
  begin
    var LSource := TGraphNodeItem(ASource);
    FId := LSource.FId;
    FCaption := LSource.FCaption;
    FGroup := LSource.FGroup;
    FDim := LSource.FDim;
    FColor := LSource.FColor;
    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGraphNodeItem.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then
  begin
    Result := FId;
  end;

  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TGraphNodeItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TGraphNodeItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TGraphNodeItem.SetDim(AValue: Boolean);
begin
  if FDim <> AValue then
  begin
    FDim := AValue;
    Changed(False);
  end;
end;

procedure TGraphNodeItem.SetGroup(AValue: Integer);
begin
  if FGroup <> AValue then
  begin
    FGroup := AValue;
    Changed(False);
  end;
end;

procedure TGraphNodeItem.SetId(const AValue: string);
begin
  if FId <> AValue then
  begin
    FId := AValue;
    Changed(False);
  end;
end;

function TGraphNodeItem.ToNode: TGraphNode;
begin
  Result := Default(TGraphNode);
  Result.Id := FId;
  Result.Caption := FCaption;
  Result.Group := FGroup;
  Result.Dim := FDim;
  Result.UseColor := FColor <> clNone;
  Result.Color := FColor;
end;

{ TGraphEdgeItem }

procedure TGraphEdgeItem.Assign(ASource: TPersistent);
begin
  if ASource is TGraphEdgeItem then
  begin
    FFromId := TGraphEdgeItem(ASource).FFromId;
    FToId := TGraphEdgeItem(ASource).FToId;
    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGraphEdgeItem.GetDisplayName: string;
begin
  if (FFromId = '') and (FToId = '') then
  begin
    Exit(inherited GetDisplayName);
  end;

  Result := FFromId + ' -> ' + FToId;
end;

procedure TGraphEdgeItem.SetFromId(const AValue: string);
begin
  if FFromId <> AValue then
  begin
    FFromId := AValue;
    Changed(False);
  end;
end;

procedure TGraphEdgeItem.SetToId(const AValue: string);
begin
  if FToId <> AValue then
  begin
    FToId := AValue;
    Changed(False);
  end;
end;

{ TGraphNodes }

function TGraphNodes.Add: TGraphNodeItem;
begin
  Result := TGraphNodeItem(inherited Add);
end;

function TGraphNodes.GetItem(AIndex: Integer): TGraphNodeItem;
begin
  Result := TGraphNodeItem(inherited Items[AIndex]);
end;

procedure TGraphNodes.Update(AItem: TCollectionItem);
begin
  inherited;

  if GetOwner is TGraphView then
  begin
    TGraphView(GetOwner).ModelChanged;
  end;
end;

{ TGraphEdges }

function TGraphEdges.Add: TGraphEdgeItem;
begin
  Result := TGraphEdgeItem(inherited Add);
end;

function TGraphEdges.GetItem(AIndex: Integer): TGraphEdgeItem;
begin
  Result := TGraphEdgeItem(inherited Items[AIndex]);
end;

procedure TGraphEdges.Update(AItem: TCollectionItem);
begin
  inherited;

  if GetOwner is TGraphView then
  begin
    TGraphView(GetOwner).ModelChanged;
  end;
end;

{ TGraphView }

constructor TGraphView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csCaptureMouse, csOpaque];
  TabStop := True;
  Width := 320;
  Height := 240;

  FLayout := TGraphLayout.Create;
  FNodes := TGraphNodes.Create(Self, TGraphNodeItem);
  FEdges := TGraphEdges.Create(Self, TGraphEdgeItem);
  FViewport := TZoomViewport.Create;
  FZoomBar := TZoomBar.Create(ZOOM_MIN, ZOOM_MAX);
  FHot := -1;
  FSelected := -1;
  FDragNode := -1;
  FShowLabels := glAuto;
  FShowZoomBar := True;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := TICK_MS;
  FTimer.OnTimer := Tick;
end;

destructor TGraphView.Destroy;
begin
  // 주의: 타이머부터 — 해제 중에 틱이 와서 이미 내린 배치를 읽지 않게.
  FTimer.Enabled := False;
  // 끄는 중에 해제되면 조상의 포커스 이탈 처리가 CancelDrag 를 부른다 — 그때 배치는 이미 없다.
  FDragNode := -1;
  FreeAndNil(FZoomBar);
  // 목록이 그래프보다 먼저 — 목록이 내려가며 알리는 변경이 이미 내린 그래프를 만지지 않게.
  FreeAndNil(FEdges);
  FreeAndNil(FNodes);
  FreeAndNil(FLayout);

  inherited;
end;

procedure TGraphView.AddEdge(const AFrom, ATo: string);
begin
  FLayout.AddEdge(AFrom, ATo);
  Inc(FModelVersion);

  if FUpdateCount = 0 then
  begin
    StartLayout;
  end;
end;

procedure TGraphView.AddNode(const ANode: TGraphNode);
begin
  if ANode.Id = '' then
  begin
    Exit;
  end;

  FLayout.AddNode(ANode);
  Inc(FModelVersion);

  if FUpdateCount = 0 then
  begin
    FLayout.PlaceFresh;
    StartLayout;
  end;
end;

{ Nodes·Edges 를 그래프에 넣는다 — 목록에 없는 점은 빼고, 있는 점은 자리를 지킨 채 값만 바꾸고, 선은 모두 다시 넣는다. }
procedure TGraphView.ApplyModel;
begin
  if not Assigned(FLayout) or not Assigned(FNodes) or not Assigned(FEdges) then
  begin
    Exit;
  end;

  CancelDrag;
  FSyncing := True;
  try
    BeginUpdate;
    try
      var LKeep := TDictionary<string, Boolean>.Create;
      try
        for var I := 0 to FNodes.Count - 1 do
        begin
          if FNodes[I].Id <> '' then
          begin
            LKeep.AddOrSetValue(FNodes[I].Id, True);
          end;
        end;

        for var I := FLayout.Count - 1 downto 0 do
        begin
          var LId := FLayout.Node(I).Node.Id;
          if not LKeep.ContainsKey(LId) then
          begin
            FLayout.RemoveNode(LId);
          end;
        end;
      finally
        LKeep.Free;
      end;

      for var I := 0 to FNodes.Count - 1 do
      begin
        if FNodes[I].Id <> '' then
        begin
          FLayout.AddNode(FNodes[I].ToNode);
        end;
      end;

      FLayout.ClearEdges;
      for var I := 0 to FEdges.Count - 1 do
      begin
        FLayout.AddEdge(FEdges[I].FromId, FEdges[I].ToId);
      end;
    finally
      FHot := -1;
      FSelected := -1;
      EndUpdate;
    end;
  finally
    FSyncing := False;
    FSnapVersion := FModelVersion;
  end;
end;

procedure TGraphView.BeginUpdate;
begin
  Inc(FUpdateCount);
  FLayout.BeginBatch;
end;

{ 끌기·화면 이동을 접는다 — 마우스를 뗀 소식이 오지 않는 길(모달·Alt+Tab·점이 지워짐)에서 부른다.
  주의: <b>고정을 먼저 푼다</b> — 번호를 버린 뒤에는 어느 점을 고정해 두었는지 알 길이 없어, 그 점이 영영
  움직이지 않는다. }
procedure TGraphView.CancelDrag;
begin
  if (FDragNode >= 0) and Assigned(FLayout) and (FDragNode < FLayout.Count) then
  begin
    FLayout.SetPinned(FDragNode, False);
  end;

  FDragNode := -1;
  FPanning := False;
  FDragging := False;

  // 소멸자가 막대를 먼저 내린다 — 그 뒤 포커스가 빠지며(DoExit) 여기로 올 수 있다.
  if Assigned(FZoomBar) then
  begin
    FZoomBar.SliderDrag := False;
  end;
end;

procedure TGraphView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  // 이동값은 장치 px 다 — 배율이 바뀌면 같은 비율로 옮겨야 보던 자리가 그대로 남는다.
  FViewport.Rescale(M, D);
end;

procedure TGraphView.CenterOn(const AId: string);
begin
  var LIndex := FLayout.IndexOf(AId);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LNode := FLayout.Node(LIndex);
  var LScale := FViewport.Zoom * DeviceScale;
  FViewport.PanX := -LNode.X * LScale;
  FViewport.PanY := -LNode.Y * LScale;
  FUserMoved := True;
  Invalidate;
end;

procedure TGraphView.Clear;
begin
  CancelDrag;
  FLayout.Clear;
  Inc(FModelVersion);
  FHot := -1;
  FSelected := -1;
  FDragNode := -1;
  FUserMoved := False;
  FTimer.Enabled := False;
  Invalidate;
end;

procedure TGraphView.ClearEdges;
begin
  FLayout.ClearEdges;
  Inc(FModelVersion);

  if FUpdateCount = 0 then
  begin
    StartLayout;
  end;
end;

procedure TGraphView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FZoomBar) and (FZoomBar.Hover <> zbhNone) then
  begin
    FZoomBar.Hover := zbhNone;
    Invalidate;
  end;

  SetHot(-1);
end;

function TGraphView.DeviceScale: Single;
begin
  Result := CurrentPPI / 96;
end;

procedure TGraphView.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TGraphView.DoExit;
begin
  inherited;

  CancelDrag;
  Invalidate;
end;

function TGraphView.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;

  var LAt := ScreenToClient(AMousePos);
  SetZoomAt(FViewport.Zoom * Power(1.15, AWheelDelta / WHEEL_DELTA), LAt.X, LAt.Y);
end;

procedure TGraphView.DoNodeClick(const AId: string);
begin
  if Assigned(FOnNodeClick) then
  begin
    FOnNodeClick(Self, AId);
  end;
end;

procedure TGraphView.DoNodeHover(const AId: string);
begin
  if Assigned(FOnNodeHover) then
  begin
    FOnNodeHover(Self, AId);
  end;
end;

function TGraphView.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TGraphView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('bg'));
  PaintGraph(ACanvas);

  // 주의: 막대는 <b>맨 나중</b>에 — 점과 이름 위에 떠 있어야 한다.
  if FShowZoomBar then
  begin
    FZoomBar.Paint(ACanvas, Font.Name, FViewport.Zoom, ClientRect, ZoomBarPPI);
  end;
end;

procedure TGraphView.PaintGraph(ACanvas: TD2DCanvas);
begin

  var LCount := FLayout.Count;
  if LCount = 0 then
  begin
    Exit;
  end;

  // 강조할 점: 호버가 이기고, 없으면 고정 점, 없으면 키보드로 고른 점.
  var LActive := FHot;
  if LActive < 0 then
  begin
    LActive := FLayout.IndexOf(FFocusId);
  end;

  if (LActive < 0) and Focused then
  begin
    LActive := FSelected;
  end;

  var LLit: TArray<Boolean>;
  SetLength(LLit, LCount);
  if LActive >= 0 then
  begin
    LLit[LActive] := True;
    for var I := 0 to FLayout.EdgeCount - 1 do
    begin
      var LEdge := FLayout.Edge(I);
      if LEdge.A = LActive then
      begin
        LLit[LEdge.B] := True;
      end
      else
      if LEdge.B = LActive then
      begin
        LLit[LEdge.A] := True;
      end;
    end;
  end;

  var LPoints: TArray<TPointF>;
  SetLength(LPoints, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LNode := FLayout.Node(I);
    LPoints[I] := ToScreen(LNode.X, LNode.Y);
  end;

  var LLine := Theme('border');
  var LAccent := Theme('accent');
  var LText := Theme('text');
  var LDimText := Theme('text.secondary');
  var LWidth := Max(1.0, DeviceScale);

  for var I := 0 to FLayout.EdgeCount - 1 do
  begin
    var LEdge := FLayout.Edge(I);
    var LA := LPoints[LEdge.A];
    var LB := LPoints[LEdge.B];

    if (LActive >= 0) and ((LEdge.A = LActive) or (LEdge.B = LActive)) then
    begin
      ACanvas.DrawLine(Round(LA.X), Round(LA.Y), Round(LB.X), Round(LB.Y), LAccent, 0.9, LWidth * 1.5);
    end
    else
    begin
      var LAlpha: Single := 0.8;
      if LActive >= 0 then
      begin
        LAlpha := 0.25;
      end;

      ACanvas.DrawLine(Round(LA.X), Round(LA.Y), Round(LB.X), Round(LB.Y), LLine, LAlpha, LWidth);
    end;
  end;

  var LZoomScale := FViewport.Zoom * DeviceScale;

  for var I := 0 to LCount - 1 do
  begin
    var LNode := FLayout.Node(I);
    var LRadius := Max(2.0, NodeRadius(LNode) * LZoomScale);
    var LAlpha: Single := 1.0;

    if LNode.Node.Dim then
    begin
      LAlpha := 0.45;
    end;

    if (LActive >= 0) and not LLit[I] then
    begin
      LAlpha := LAlpha * 0.35;
    end;

    var LColor := NodeColor(LNode);
    if LNode.Node.Dim then
    begin
      LColor := LDimText;
    end;

    ACanvas.FillCircle(Round(LPoints[I].X), Round(LPoints[I].Y), Round(LRadius), LColor, LAlpha);

    if (I = LActive) or ((I = FSelected) and Focused) then
    begin
      var LRing := Round(LRadius + 3 * DeviceScale);
      ACanvas.DrawEllipse(Rect(Round(LPoints[I].X) - LRing, Round(LPoints[I].Y) - LRing,
        Round(LPoints[I].X) + LRing, Round(LPoints[I].Y) + LRing), LAccent, 1.0, 2 * DeviceScale);
    end;
  end;

  if FShowLabels = glNever then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, Font.Size);

  // 주의: 이름은 <b>점을 다 그린 뒤에</b> 쓴다 — 점 위에 글자가 와야 읽힌다.
  var LAll := (FShowLabels = glAlways) or (FViewport.Zoom >= LABEL_ZOOM) or (LCount <= LABEL_FEW);

  for var I := 0 to LCount - 1 do
  begin
    if not LAll and not LLit[I] then
    begin
      Continue;
    end;

    var LNode := FLayout.Node(I);
    var LCaption := LNode.Node.Caption;
    if LCaption = '' then
    begin
      Continue;
    end;

    var LRadius := Max(2.0, NodeRadius(LNode) * LZoomScale);
    var LTextW := ACanvas.TextWidth(LCaption);
    var LX := Round(LPoints[I].X) - LTextW div 2;
    var LY := Round(LPoints[I].Y + LRadius + LABEL_GAP * DeviceScale);

    if (LX > ClientWidth) or (LX + LTextW < 0) or (LY > ClientHeight) or (LY < -Round(30 * DeviceScale)) then
    begin
      Continue;
    end;

    var LColor := LText;
    var LAlpha: Single := 1.0;
    if LNode.Node.Dim then
    begin
      LColor := LDimText;
    end;

    if (LActive >= 0) and not LLit[I] then
    begin
      LAlpha := 0.35;
    end;

    ACanvas.DrawText(LCaption, LX, LY, LColor, LAlpha);
  end;
end;

procedure TGraphView.EndUpdate;
begin
  if FUpdateCount = 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);
  FLayout.EndBatch;

  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  FLayout.PlaceFresh;

  if FHot >= FLayout.Count then
  begin
    FHot := -1;
  end;

  if FSelected >= FLayout.Count then
  begin
    FSelected := -1;
  end;

  StartLayout;
  Invalidate;
end;

procedure TGraphView.FitAll;
begin
  FUserMoved := False;
  FitView;
  Invalidate;
end;

procedure TGraphView.FitView;
begin
  if FLayout.Count = 0 then
  begin
    FViewport := TZoomViewport.Create;

    Exit;
  end;

  { 주의: 핸들이 없으면 맞추지 않는다 — ClientWidth 가 핸들을 강제로 만들어, 부모가 아직 없으면
    「has no parent window」 로 터진다(코드로 만든 그래프에 부모를 붙이기 전에 점을 넣은 경우).
    자리를 받으면 Resize 와 배치 타이머가 다시 맞춘다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  // 주의: 점 하나·둘처럼 상자가 납작하면 끝없이 커진다 — 1 배를 넘겨 확대하지 않는다.
  FViewport.FitBox(FLayout.Bounds, ClientWidth, ClientHeight, DeviceScale, FIT_MARGIN, ZOOM_MIN, ZOOM_MAX, 1.0);
end;

function TGraphView.GetEdgeCount: Integer;
begin
  Result := FLayout.EdgeCount;
end;

function TGraphView.GetEdges: TGraphEdges;
begin
  if FSnapVersion <> FModelVersion then
  begin
    SnapshotModel;
  end;

  Result := FEdges;
end;

function TGraphView.GetNodeCount: Integer;
begin
  Result := FLayout.Count;
end;

function TGraphView.GetNodes: TGraphNodes;
begin
  if FSnapVersion <> FModelVersion then
  begin
    SnapshotModel;
  end;

  Result := FNodes;
end;

function TGraphView.IsEdgesStored: Boolean;
begin
  Result := GetEdges.Count > 0;
end;

function TGraphView.IsNodesStored: Boolean;
begin
  Result := GetNodes.Count > 0;
end;

procedure TGraphView.Loaded;
begin
  inherited;

  if (FNodes.Count > 0) or (FEdges.Count > 0) then
  begin
    ApplyModel;
  end;
end;

{ 목록 항목이 바뀌었다 — 그래프에 들인다. 읽는 중이면 Loaded 에서 한 번에. }
procedure TGraphView.ModelChanged;
begin
  if FSyncing or (csLoading in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  ApplyModel;
end;

procedure TGraphView.SetEdges(AValue: TGraphEdges);
begin
  FEdges.Assign(AValue);
end;

procedure TGraphView.SetNodes(AValue: TGraphNodes);
begin
  FNodes.Assign(AValue);
end;

{ 지금 그래프를 Nodes·Edges 로 뜬다 — 코드가 그래프를 바꾼 뒤 처음 읽을 때. }
procedure TGraphView.SnapshotModel;
begin
  FSyncing := True;
  FNodes.BeginUpdate;
  FEdges.BeginUpdate;
  try
    FNodes.Clear;
    FEdges.Clear;

    for var I := 0 to FLayout.Count - 1 do
    begin
      var LNode := FLayout.Node(I).Node;
      var LItem := FNodes.Add;
      LItem.FId := LNode.Id;
      LItem.FCaption := LNode.Caption;
      LItem.FGroup := LNode.Group;
      LItem.FDim := LNode.Dim;
      if LNode.UseColor then
      begin
        LItem.FColor := LNode.Color;
      end;
    end;

    for var I := 0 to FLayout.EdgeCount - 1 do
    begin
      var LEdge := FLayout.Edge(I);
      var LItem := FEdges.Add;
      LItem.FFromId := FLayout.Node(LEdge.A).Node.Id;
      LItem.FToId := FLayout.Node(LEdge.B).Node.Id;
    end;
  finally
    FEdges.EndUpdate;
    FNodes.EndUpdate;
    FSyncing := False;
    FSnapVersion := FModelVersion;
  end;
end;

function TGraphView.HasNode(const AId: string): Boolean;
begin
  Result := FLayout.IndexOf(AId) >= 0;
end;

procedure TGraphView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  var LOrder := OrderedIndexes;
  if Length(LOrder) = 0 then
  begin
    Exit;
  end;

  var LAt := -1;
  for var I := 0 to High(LOrder) do
  begin
    if LOrder[I] = FSelected then
    begin
      LAt := I;
    end;
  end;

  case Key of
    VK_RIGHT,
    VK_DOWN:
    begin
      LAt := (LAt + 1) mod Length(LOrder);
    end;
    VK_LEFT,
    VK_UP:
    begin
      if LAt <= 0 then
      begin
        LAt := High(LOrder);
      end
      else
      begin
        Dec(LAt);
      end;
    end;
    VK_HOME:
    begin
      LAt := 0;
    end;
    VK_END:
    begin
      LAt := High(LOrder);
    end;
    VK_RETURN:
    begin
      if FSelected >= 0 then
      begin
        DoNodeClick(FLayout.Node(FSelected).Node.Id);
      end;

      Key := 0;

      Exit;
    end;
  else
    Exit;
  end;

  Key := 0;
  FSelected := LOrder[LAt];

  // 고른 점이 화면 밖이면 데려온다 — 키보드로는 그 점을 볼 길이 이것뿐이다.
  var LNode := FLayout.Node(FSelected);
  var LPoint := ToScreen(LNode.X, LNode.Y);
  if (LPoint.X < 0) or (LPoint.Y < 0) or (LPoint.X > ClientWidth) or (LPoint.Y > ClientHeight) then
  begin
    CenterOn(LNode.Node.Id);
  end;

  NotifyUIAStructureChanged;
  Invalidate;
end;

procedure TGraphView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  // 주의: 막대가 점보다 먼저 — 막대 밑에 점이 있어도 막대를 눌렀다.
  if FShowZoomBar then
  begin
    case FZoomBar.HitTest(AX, AY, ClientRect, ZoomBarPPI) of
      zbhIn:
      begin
        SetZoomAt(FViewport.Zoom * ZB_STEP, ClientWidth / 2, ClientHeight / 2);

        Exit;
      end;
      zbhOut:
      begin
        SetZoomAt(FViewport.Zoom / ZB_STEP, ClientWidth / 2, ClientHeight / 2);

        Exit;
      end;
      zbhFit:
      begin
        FitAll;

        Exit;
      end;
      zbhActual:
      begin
        SetZoomAt(1.0, ClientWidth / 2, ClientHeight / 2);

        Exit;
      end;
      zbhTrack:
      begin
        FZoomBar.SliderDrag := True;
        SetZoomAt(FZoomBar.ZoomFromSlider(AY, ClientRect, ZoomBarPPI), ClientWidth / 2, ClientHeight / 2);

        Exit;
      end;
    end;
  end;

  FDownAt := Point(AX, AY);
  FLastAt := FDownAt;
  FDragging := False;
  FDragNode := NodeAt(AX, AY);
  FPanning := FDragNode < 0;

  if FDragNode >= 0 then
  begin
    FLayout.SetPinned(FDragNode, True);
  end;
end;

procedure TGraphView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FZoomBar.SliderDrag then
  begin
    SetZoomAt(FZoomBar.ZoomFromSlider(AY, ClientRect, ZoomBarPPI), ClientWidth / 2, ClientHeight / 2);

    Exit;
  end;

  if FShowZoomBar and (FDragNode < 0) and not FPanning then
  begin
    var LBarHit := FZoomBar.HitTest(AX, AY, ClientRect, ZoomBarPPI);
    if LBarHit <> FZoomBar.Hover then
    begin
      FZoomBar.Hover := LBarHit;
      Invalidate;
    end;

    // 막대 위에서는 점을 짚지 않는다 — 막대 밑의 점이 밝아지면 무엇을 누를지 헷갈린다.
    if LBarHit <> zbhNone then
    begin
      SetHot(-1);

      Exit;
    end;
  end;

  if (FDragNode >= 0) or FPanning then
  begin
    // 주의: 눌렀다 뗀 손떨림을 끌기로 보지 않는다 — 시스템 끌기 임계값을 넘어야 끌기다.
    if not FDragging and ((Abs(AX - FDownAt.X) > GetSystemMetrics(SM_CXDRAG)) or
      (Abs(AY - FDownAt.Y) > GetSystemMetrics(SM_CYDRAG))) then
    begin
      FDragging := True;
    end;

    if not FDragging then
    begin
      Exit;
    end;

    if FDragNode >= 0 then
    begin
      var LAt := ToLogical(AX, AY);
      FLayout.MoveTo(FDragNode, LAt.X, LAt.Y);
      FLayout.Heat(GRAPH_IDEAL * 0.3);
      FUserMoved := True;
      StartLayout;
    end
    else
    begin
      FViewport.PanBy(AX - FLastAt.X, AY - FLastAt.Y);
      FUserMoved := True;
    end;

    FLastAt := Point(AX, AY);
    Invalidate;

    Exit;
  end;

  SetHot(NodeAt(AX, AY));
end;

procedure TGraphView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if FZoomBar.SliderDrag then
  begin
    FZoomBar.SliderDrag := False;

    Exit;
  end;

  var LNode := FDragNode;
  var LDragged := FDragging;
  FDragNode := -1;
  FPanning := False;
  FDragging := False;

  if LNode < 0 then
  begin
    Exit;
  end;

  FLayout.SetPinned(LNode, False);

  if not LDragged then
  begin
    FSelected := LNode;
    Invalidate;
    DoNodeClick(FLayout.Node(LNode).Node.Id);
  end;
end;

function TGraphView.NodeAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LBest := MaxSingle;
  var LZoomScale := FViewport.Zoom * DeviceScale;

  // 주의: 뒤에 그린 점이 위에 있다 — 겹치면 뒤에서부터 맞힌다.
  for var I := FLayout.Count - 1 downto 0 do
  begin
    var LNode := FLayout.Node(I);
    var LPoint := ToScreen(LNode.X, LNode.Y);
    var LReach := Max(2.0, NodeRadius(LNode) * LZoomScale) + HIT_SLOP * DeviceScale;
    var LDist := Sqrt(Sqr(LPoint.X - AX) + Sqr(LPoint.Y - AY));

    if (LDist <= LReach) and (LDist < LBest) then
    begin
      LBest := LDist;
      Result := I;
    end;
  end;
end;

function TGraphView.NodeColor(const ANode: TGraphPlaced): TColor;
begin
  if ANode.Node.UseColor then
  begin
    Exit(ANode.Node.Color);
  end;

  var LSlot := ANode.Node.Group mod Length(GROUP_COLORS);
  if LSlot < 0 then
  begin
    LSlot := LSlot + Length(GROUP_COLORS);
  end;

  if LSlot = 0 then
  begin
    Result := Theme('accent');
  end
  else
  begin
    Result := GROUP_COLORS[LSlot];
  end;
end;

function TGraphView.NodeRadius(const ANode: TGraphPlaced): Single;
begin
  // 주의: 연결이 많을수록 크게 — 다만 제곱근으로 눌러 허브 하나가 화면을 덮지 않게.
  Result := NODE_R_MIN + Min(NODE_R_GROW, 2 * Sqrt(ANode.Degree));
end;

{ 키보드로 돌 차례 — 이름순. 자리 순서로 돌면 배치가 움직일 때마다 차례가 바뀐다. }
function TGraphView.OrderedIndexes: TArray<Integer>;
begin
  SetLength(Result, FLayout.Count);
  for var I := 0 to High(Result) do
  begin
    Result[I] := I;
  end;

  var LLayout := FLayout;
  TArray.Sort<Integer>(Result, TComparer<Integer>.Construct(
    function(const A, B: Integer): Integer
    begin
      Result := CompareText(LLayout.Node(A).Node.Caption, LLayout.Node(B).Node.Caption);
    end));
end;

procedure TGraphView.RemoveEdgesFrom(const AId: string);
begin
  FLayout.RemoveEdgesFrom(AId);
  Inc(FModelVersion);

  if FUpdateCount = 0 then
  begin
    StartLayout;
  end;
end;

procedure TGraphView.RemoveNode(const AId: string);
begin
  CancelDrag;
  FLayout.RemoveNode(AId);
  Inc(FModelVersion);

  // 번호가 당겨졌다 — 쥐고 있던 번호는 이제 다른 점이다.
  FHot := -1;
  FSelected := -1;

  if FUpdateCount = 0 then
  begin
    StartLayout;
  end;
end;

procedure TGraphView.Resize;
begin
  inherited;

  if not FUserMoved then
  begin
    FitView;
  end;
end;

procedure TGraphView.SetFocusId(const AValue: string);
begin
  if FFocusId = AValue then
  begin
    Exit;
  end;

  FFocusId := AValue;
  Invalidate;
end;

procedure TGraphView.SetHot(AValue: Integer);
begin
  if FHot = AValue then
  begin
    Exit;
  end;

  FHot := AValue;
  Invalidate;

  if AValue >= 0 then
  begin
    DoNodeHover(FLayout.Node(AValue).Node.Id);
  end
  else
  begin
    DoNodeHover('');
  end;
end;

procedure TGraphView.SetShowLabels(AValue: TGraphLabels);
begin
  if FShowLabels = AValue then
  begin
    Exit;
  end;

  FShowLabels := AValue;
  Invalidate;
end;

procedure TGraphView.SetShowZoomBar(AValue: Boolean);
begin
  if FShowZoomBar = AValue then
  begin
    Exit;
  end;

  FShowZoomBar := AValue;
  FZoomBar.Hover := zbhNone;
  Invalidate;
end;

{ 확대를 바꾸되 그 화면 자리(AX, AY)의 논리 점이 제자리에 남게 한다. }
procedure TGraphView.SetZoomAt(AZoom, AX, AY: Single);
begin
  FViewport.ZoomAt(AZoom, AX, AY, ClientWidth, ClientHeight, DeviceScale, ZOOM_MIN, ZOOM_MAX);
  FUserMoved := True;
  Invalidate;
end;

procedure TGraphView.StartLayout;
begin
  if not FLayout.Settled and not (csDesigning in ComponentState) then
  begin
    FTimer.Enabled := True;
  end;

  // 설계 화면에는 타이머를 돌리지 않는다 — 대신 몇 틱 분량을 한 번에 풀어, 점이 한곳에 겹쳐 보이지 않게 한다.
  if csDesigning in ComponentState then
  begin
    var LCount := Max(1, FLayout.Count);
    var LIters := EnsureRange(TICK_BUDGET div (LCount * LCount), 1, 8);
    for var I := 1 to DESIGN_TICKS do
    begin
      if FLayout.Settled then
      begin
        Break;
      end;

      FLayout.Step(LIters);
    end;
  end;

  if not FUserMoved then
  begin
    FitView;
  end;

  Invalidate;
end;

procedure TGraphView.ThemeChanged;
begin
  inherited;

  Invalidate;
end;

procedure TGraphView.Tick(ASender: TObject);
begin
  // 주의: 단추가 이미 떨어졌는데 끌기가 남아 있으면 접는다 — 뗀 소식을 놓친 길이 WM_CANCELMODE 말고도 있다.
  // 왼손잡이 설정이면 주 단추가 오른쪽이다.
  var LPrimary := VK_LBUTTON;
  if GetSystemMetrics(SM_SWAPBUTTON) <> 0 then
  begin
    LPrimary := VK_RBUTTON;
  end;

  if (FDragNode >= 0) and (GetAsyncKeyState(LPrimary) >= 0) then
  begin
    CancelDrag;
  end;

  var LCount := Max(1, FLayout.Count);
  var LIters := EnsureRange(TICK_BUDGET div (LCount * LCount), 1, 8);
  FLayout.Step(LIters);

  if not FUserMoved then
  begin
    FitView;
  end;

  if FLayout.Settled and (FDragNode < 0) then
  begin
    FTimer.Enabled := False;
  end;

  Invalidate;
end;

function TGraphView.ToLogical(AX, AY: Single): TPointF;
begin
  Result := FViewport.ToLogical(AX, AY, ClientWidth, ClientHeight, DeviceScale);
end;

function TGraphView.ToScreen(AX, AY: Single): TPointF;
begin
  Result := FViewport.ToScreen(AX, AY, ClientWidth, ClientHeight, DeviceScale);
end;

procedure TGraphView.WMCancelMode(var AMsg: TMessage);
begin
  inherited;

  CancelDrag;
end;

{ 막대 치수의 배율 — <c>Sc()</c> 처럼 앱 줌까지 반영한다(그래야 모양이 그대로다). }
function TGraphView.ZoomBarPPI: Integer;
begin
  Result := Round(CurrentPPI * ZoomFactor);
end;

function TGraphView.WantKeyDlgCode: Word;
begin
  // 주의: Tab 은 가로채지 않는다 — 가로채면 키보드 사용자가 이 컨트롤에서 빠져나갈 길이 없다. 점은 화살표로 돈다.
  Result := DLGC_WANTARROWS;
end;

{ IAccessibleControl }

function TGraphView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TGraphView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGraphView.UIAValue: string;
begin
  Result := '';
end;

function TGraphView.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TGraphView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGraphView.UIAInvoke;
begin
  // 그래프 전체는 누를 대상이 아니다 — 점(요소)을 누른다.
end;

function TGraphView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGraphView.UIAToggle;
begin
  // Toggle 패턴 미지원.
end;

function TGraphView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGraphView.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원.
end;

function TGraphView.UIAElements: TUIAElements;
begin
  Result := nil;

  var LZoomScale := FViewport.Zoom * DeviceScale;

  for var LIndex in OrderedIndexes do
  begin
    var LNode := FLayout.Node(LIndex);
    var LPoint := ToScreen(LNode.X, LNode.Y);
    var LRadius := Round(Max(2.0, NodeRadius(LNode) * LZoomScale));
    var LTopLeft := ClientToScreen(Point(Round(LPoint.X) - LRadius, Round(LPoint.Y) - LRadius));
    var LBottomRight := ClientToScreen(Point(Round(LPoint.X) + LRadius, Round(LPoint.Y) + LRadius));

    var LElement := Default(TUIAElement);
    // 주의: 0 을 피한다 — 요소 번호 0 은 「컨트롤 자신」과 헷갈리는 소비자가 있다.
    LElement.Id := LIndex + 1;
    LElement.Role := urListItem;
    LElement.Name := LNode.Node.Caption;
    LElement.Bounds := TRect.Create(LTopLeft, LBottomRight);
    LElement.Patterns := [upInvoke];
    LElement.Row := -1;
    LElement.Col := -1;
    LElement.Enabled := True;
    LElement.Selected := LIndex = FSelected;
    LElement.Focused := Focused and (LIndex = FSelected);
    LElement.Level := -1;
    LElement.ParentId := -1;
    Result := Result + [LElement];
  end;
end;

procedure TGraphView.UIAElementInvoke(const AId: Integer);
begin
  var LIndex := AId - 1;
  if (LIndex >= 0) and (LIndex < FLayout.Count) then
  begin
    DoNodeClick(FLayout.Node(LIndex).Node.Id);
  end;
end;

procedure TGraphView.UIAElementSelect(const AId: Integer);
begin
  var LIndex := AId - 1;
  if (LIndex >= 0) and (LIndex < FLayout.Count) then
  begin
    FSelected := LIndex;
    Invalidate;
  end;
end;

procedure TGraphView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 펼칠 것이 없다.
end;

function TGraphView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TGraphView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤이 아니다.
end;

procedure TGraphView.UIAElementToggle(const AId: Integer);
begin
  // 토글할 요소가 없다.
end;

function TGraphView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TGraphView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원.
end;

function TGraphView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGraphView.UIAExpandSelf(const AExpand: Boolean);
begin
  // 펼칠 것이 없다.
end;

{$ENDREGION}

{$REGION 'TGraphView (IViewTarget)'}
function TGraphView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand = vwZoomFit;
end;

procedure TGraphView.ExecuteView(ACommand: TViewCommand);
begin
  if ACommand = vwZoomFit then
  begin
    FitAll;
  end;
end;
{$ENDREGION}

end.
