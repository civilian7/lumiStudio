/// <summary>TChart: a VCL chart control that hosts a figure.
/// In Paint, binds the D2D DC canvas and runs the pipeline. Assigning Figure transfers ownership.
/// Supports mouse wheel zoom, drag pan and double-click reset (autorange) interaction.</summary>
unit Vcl.Chart;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Graphics,
  Vcl.Clipbrd,
  Charting.Types,
  Charting.Trace,
  Charting.Figure,
  Charting.Json,
  Charting.Interaction,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ChartControl,
  Vcl.Svg,
  Charting.Pipeline,
  Charting.Pipeline3D;
{$ENDREGION}

type
  /// <summary>
  ///   Chart control. Has an empty figure when created, and assigning Figure transfers ownership
  ///   (the existing figure is freed). If sharing is needed, the caller passes a clone.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  /// <summary>Parts of the picture that can be picked.</summary>
  TChartPart = (
    chpNone,
    /// <summary>A place that is nothing else: the background of the picture.</summary>
    chpPaper,
    chpTitle,
    chpSubtitle,
    chpLegend,
    /// <summary>An empty place in the plot area.</summary>
    chpPlot,
    /// <summary>The primary horizontal and vertical axes: Layout.XAxis and Layout.YAxis regardless of which side they are
/// on (Position).</summary>
    chpXAxis,
    chpYAxis,
    /// <summary>Secondary axes (Layout.XAxisTop, Layout.YAxisRight). Picked only when there is a series using the
/// axis.</summary>
    chpXAxisTop,
    chpYAxisRight,
    /// <summary>Series: the body of points, lines and bars.</summary>
    chpTrace);

  /// <summary>When a part of the picture is pressed.</summary>
  /// <param name="ATrace">The series for chpTrace; for chpLegend the series of the pressed item (nil outside the
  /// items); otherwise nil.</param>
  /// <param name="APoint">Number of the pressed point or bar; in the legend, the slice number. -1 if unknown.</param>
  TChartPartEvent = procedure(ASender: TObject; APart: TChartPart; ATrace: TChartTrace; APoint: Integer) of object;

  /// <summary>A chart: line, bar, area, range, candlestick and pie, drawn from Plotly JSON or from code.</summary>
  TChart = class(TChartControl, IAccessibleControl, IViewTarget, IEditTarget, IExportTarget)
  private
    FAnimPhase: Single;
    FAnimTimer: TTimer;
    FRevealPhase: Single;   // load reveal progress (1 = done)
    FFigure: TChartFigure;
    FEmphasisIdx: Integer;
    FHoverIdx: Integer;
    FHoverTrace: TChartTrace;
    FHitIndexes: TObjectDictionary<TChartTrace, TChartHitIndex>;
    FDragIdx: Integer;      // index of the point being dragged (-1 = none)
    FDragTrace: TChartTrace;   // trace being dragged
    { the trace a point was last added to in drawing mode, and the time: removes the point the first click of a double
  click added. }
    FDrawLastTrace: TChartTrace;
    FDrawLastTick: UInt64;
    FInteractive: Boolean;
    FLastInfo: TChartPlotInfo;
    FPanLast: TPoint;
    FPanning: Boolean;
    FSlideMode: Integer;    // 0=none 1=window move 2=left handle 3=right handle
    FSlideStartX: Integer;
    FSlideStartLo: Double;
    FSlideStartHi: Double;
    FShowTooltip: Boolean;
    FThemeColors: Boolean;
    FFigureJson: TStrings;
    FOnViewChanged: TNotifyEvent;
    FOnPartClick: TChartPartEvent;
    FSelectedTrace: TChartTrace;
    FSelectedPart: TChartPart;
    FPressAt: TPoint;
    procedure SetSelectedPart(AValue: TChartPart);
    function BarAt(AX, AY: Single; out APoint: Integer): TChartTrace;
    procedure SetSelectedTrace(AValue: TChartTrace);
    function ShownEmphasis: Integer;
    /// <summary>Maps the current Vcl.Themes colors to Figure.Layout. Called on creation, on theme change and when
    /// ThemeColors is turned on.</summary>
    /// <remarks>Warning: not called when Figure is swapped, so that the background and axis colors the new figure
    ///   brought (JSON <c>backgroundColor</c> and so on) are not erased. To apply theme colors, turn ThemeColors off
    ///   and on after assigning.</remarks>
    procedure ApplyThemeToLayout;
    /// <summary>Checks whether the trace that hover or drag points to is still in the figure, and if not clears that
/// state.</summary>
    procedure DropStaleTraceRefs;
    procedure SetThemeColors(AValue: Boolean);
    procedure DoViewChanged;
    procedure SetFigure(AValue: TChartFigure);
    procedure SetFigureJson(AValue: TStrings);
    procedure FigureJsonChanged(ASender: TObject);
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    function  DeviceToLogical(AValue: Integer): Integer;
    function  PixelToDomainX(APx: Single; ATopAxis: Boolean = False): Double;
    function  PixelToDomainY(APy: Single; ARightAxis: Boolean = False): Double;
    function  DomainToPixelX(AValue: Double; ATopAxis: Boolean = False): Single;
    function  DomainToPixelY(AValue: Double; ARightAxis: Boolean = False): Single;
    procedure ApplyRangeX(const ARange: TChartRange);
    procedure ApplyRangeY(const ARange: TChartRange);
    { finds points of traces. Discarded on redraw }
    function  HitIndex(ATrace: TChartTrace): TChartHitIndex;
    function  TraceXformX(ATrace: TChartTrace): TChartAxisXform;
    function  TraceXformY(ATrace: TChartTrace): TChartAxisXform;
    procedure UpdateHover(AX, AY: Integer);
    procedure UpdateEmphasis(AX, AY: Integer);
    procedure DrawTooltip(const ACanvas: TCanvasBase);
    procedure AnimTick(ASender: TObject);
    procedure UpdateAnimation;
    procedure RenderToCanvas(const ACanvas: TCanvasBase; ALogW, ALogH: Single);
  protected
    /// <summary>When the theme changes, remaps the Layout's surrounding colors (background, axes, grid, labels) and
    ///   redraws. The data series colors (Colorway) are not touched: telling series apart is data representation, not
    ///   theme.</summary>
    procedure ThemeChanged; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    procedure PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    function  HasOver: Boolean; override;
    function  HasPicture: Boolean; override;
    procedure Resize; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DblClick; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  public
    function SurfaceColor: TColor; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;


    { IAccessibleControl: in UIA a chart is an 'image'. A screen reader cannot read pixels, so the title and series
      composition are exposed as Name/Value to convey "what picture it is". The individual data points are not expanded
      as child elements, because with traces of thousands of points the UIA tree explodes and screen reader navigation
      becomes practically impossible. }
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

    /// <summary>Resets the current view to the whole data (restores autorange) and redraws.</summary>
    procedure ResetView;
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    // IEditTarget: copy only (read-only display). The rest are False, so those actions are grayed out.
    /// <summary>False: cannot cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is something to copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>False: cannot paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>False: cannot delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>False: there is no select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Does nothing.</summary>
    procedure EditPaste;
    /// <summary>Does nothing.</summary>
    procedure EditDelete;
    /// <summary>Does nothing.</summary>
    procedure EditSelectAll;

    /// <summary>
    ///   Sets the visible X range (viewport) to [AMin, AMax] (AutoRange=False) and redraws.
    ///   On a category axis it is clamped automatically to the data domain [-0.5, N-0.5].
    /// </summary>
    procedure SetViewRangeX(AMin, AMax: Double);
    /// <summary>Returns the X axis to AutoRange (show all) and redraws.</summary>
    procedure SetViewAutoX;
    /// <summary>The current visible X range. If AutoRange, returns the actual range of the last render.</summary>
    function ViewRangeX: TChartRange;
    /// <summary>Number of categories of the X category axis (0 if not a category axis).</summary>
    function CategoryCountX: Integer;

    /// <summary>Whether the figure contains 3D traces (is rendered with the 3D pipeline).</summary>
    function Is3DScene: Boolean;

    /// <summary>Saves the current figure as a PNG file. Animation, emphasis and reveal are rendered in the stopped
/// (finished) state.</summary>
    /// <param name="APath">Path of the PNG file to save.</param>
    /// <param name="AScale">Resolution factor (default 1.0): greater than 1 makes a higher-resolution PNG.</param>
    procedure SaveToPng(const APath: string; AScale: Single = 1.0);
    /// <summary>Renders the current figure to a bitmap and copies it to the clipboard. Animation, emphasis and reveal are
/// rendered in the stopped state.</summary>
    /// <param name="AScale">Resolution factor (default 1.0): greater than 1 renders at higher resolution before
    /// copying.</param>
    procedure CopyToClipboard(AScale: Single = 1.0);
    /// <summary>Saves the current figure as an SVG file (vector, resolution independent). Animation, emphasis and reveal
/// are rendered in the stopped state.</summary>
    /// <param name="APath">Path of the SVG file to save.</param>
    procedure SaveToSvg(const APath: string);
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);

    /// <summary>Chart specification (model object). On assignment ownership moves to the control and it redraws.
    /// Code only: not exposed in the DFM or Object Inspector (the SSOT is FigureJson).</summary>
    property Figure: TChartFigure read FFigure write SetFigure;
    /// <summary>The series at the control coordinates (AX, AY): looks at bar bodies, points, then lines. nil if none. The
/// legend is not looked at (PartAt looks at it).</summary>
    /// <param name="APoint">Number of the point or bar at that place. -1 if unknown.</param>
    /// <remarks>Warning: measured on the last drawn picture: nil before drawing or for a 3D picture.</remarks>
    function TraceAt(AX, AY: Integer; out APoint: Integer): TChartTrace;
    /// <summary>The picked series. The other series are dimmed so that this one stands out (when there are two or more
/// series). nil means nothing is picked.</summary>
    /// <remarks>Warning: becomes nil by itself when the figure is changed or the trace is removed from Data.</remarks>
    property SelectedTrace: TChartTrace read FSelectedTrace write SetSelectedTrace;
    /// <summary>The part at the control coordinates (AX, AY). Series come first, then title, subtitle, legend, plot and
/// axes, and the remaining places are the background.</summary>
    /// <remarks>Warning: measured on the last drawn picture: chpNone before drawing or for a 3D picture.</remarks>
    function PartAt(AX, AY: Integer; out ATrace: TChartTrace; out APoint: Integer): TChartPart;
    /// <summary>The place that part occupies (96DPI logical coordinates). Series and chpNone give an empty
/// rectangle.</summary>
    /// <remarks>The place of an axis is the strip between the plot and the outer margin: tick names and the axis title
    /// are inside it.</remarks>
    function PartRect(APart: TChartPart): TRectF;
    /// <summary>The picked part: a dashed outline is drawn around it (not in exported pictures). chpTrace is picked with
/// SelectedTrace.</summary>
    property SelectedPart: TChartPart read FSelectedPart write SetSelectedPart;

  published
    /// <summary>
    ///   Design-time Plotly/ECharts option JSON: when set, it is parsed and shown as the Figure (designer preview).
    ///   Only this JSON string is stored in the DFM (keeps the SSOT).
    /// </summary>
    property FigureJson: TStrings read FFigureJson write SetFigureJson;

    /// <summary>Enables wheel zoom, drag pan and double-click reset (default True).</summary>
    property Interactive: Boolean read FInteractive write FInteractive default True;
    /// <summary>On mouse hover, emphasizes the nearest point and shows a tooltip (default True).</summary>
    property ShowTooltip: Boolean read FShowTooltip write FShowTooltip default True;
    /// <summary>
    ///   Whether the colors surrounding the chart (background, axes, grid, labels, title, legend) are taken from the
    ///   current Vcl.Themes (default True). They are remapped automatically when the theme changes.
    ///   <para>Warning: leave it False when the figure brings its own colors: if True, applying the theme overwrites
    ///   those colors of the Layout, so values such as <c>paper_bgcolor</c> given by JSON or code disappear.
    ///   The data series colors (<c>Colorway</c>) are never touched regardless of this property.</para>
    /// </summary>
    property ThemeColors: Boolean read FThemeColors write SetThemeColors default True;

    // standard layout and appearance properties (exposed in the designer)
    property Align;
    property Anchors;
    property Color;
    property Constraints;
    property Cursor;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;

    /// <summary>Raised right after drag pan or wheel zoom changes the visible range (for scroll bar sync).</summary>
    property OnViewChanged: TNotifyEvent read FOnViewChanged write FOnViewChanged;
    /// <summary>
    ///   When the picture is pressed and released (without dragging), reports the part at that place: title, subtitle,
    ///   legend, axis, plot, series, background.
    ///   The selection mark is not made by itself: you must put it in <c>SelectedPart</c> (<c>SelectedTrace</c> for a
    ///   series).
    /// </summary>
    property OnPartClick: TChartPartEvent read FOnPartClick write FOnPartClick;

    // standard input events (exposed in the designer): all mouse/key overrides call inherited, so they are raised
    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnResize;
  end;

/// <summary>Wheel zoom that follows the axis type: a log axis keeps the pivot fixed and pulls and pushes in log10
/// space.</summary>
/// <remarks>Warning: zooming a log axis linearly drops the minimum to 0 or less after one zoom out, and the whole
/// picture disappears.</remarks>
function ZoomAxisRange(const ARange: TChartRange; APivot, AFactor: Double;
  AType: TChartAxisType): TChartRange;
/// <summary>Pan that follows the axis type: moves so that the value at AFrom goes to ATo (by ratio on a log
/// axis).</summary>
function PanAxisRange(const ARange: TChartRange; AFrom, ATo: Double;
  AType: TChartAxisType): TChartRange;
/// <summary>Dragging the dataZoom slider: the new window obtained by moving the start window [ALo, AHi] (%) by
/// ADeltaPct (AMode=1) or moving the left (2) or right (3) handle. The result is always within 0..100, and when
/// shrinking by a handle a width of 2% remains.</summary>
/// <remarks>Warning: even if the start window is already out of range (JSON start/end), it is folded into 0..100. If
///   a window narrower than 2% sits against an end, the handle limit is out of range, and clipping with EnsureRange
///   gives a negative start or an end beyond 100.</remarks>
function SlideZoomWindow(AMode: Integer; ALo, AHi, ADeltaPct: Double): TChartRange;

implementation

{$REGION 'uses'}
uses
  // the trace renderers register themselves in their initialization: a program that uses only TChart (a form
  // with one dropped on it) had none linked, and every figure drew empty
  // the other traces, and ECharts' options in FigureJson, are vclchartpro's: Charting.Pro registers them
  Charting.Stats,
  Charting.Traces.Scatter,
  Charting.Traces.Bar,
  Charting.Traces.Area,
  Charting.Traces.BarRange,
  Charting.Traces.AreaRange,
  Charting.Traces.Candlestick,
  Charting.Traces.OHLC,
  Charting.Traces.Pie;
{$ENDREGION}

{$REGION 'TChart'}
constructor TChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  Width := 400;
  Height := 300;
  FInteractive := True;
  FShowTooltip := True;
  FThemeColors := True;
  FHitIndexes := TObjectDictionary<TChartTrace, TChartHitIndex>.Create([doOwnsValues]);
  FHoverIdx := -1;
  FEmphasisIdx := -1;
  FDragIdx := -1;
  FRevealPhase := 1;
  FFigure := TChartFigure.Create;
  FFigureJson := TStringList.Create;
  TStringList(FFigureJson).OnChange := FigureJsonChanged;

  FAnimTimer := TTimer.Create(Self);
  FAnimTimer.Enabled := False;
  FAnimTimer.Interval := 33;   // ~30fps
  FAnimTimer.OnTimer := AnimTick;

  { 생성 직후 현재 테마를 반영한다 — 이후 변경은 IThemeObserver(ThemeChanged) 로 들어온다. }
  ApplyThemeToLayout;
end;

destructor TChart.Destroy;
begin
  FreeAndNil(FAnimTimer);
  FreeAndNil(FFigureJson);
  FreeAndNil(FHitIndexes);
  FreeAndNil(FFigure);
  inherited;
end;

// 애니메이션 트레이스(effectscatter 등) 존재 시 타이머 on
procedure TChart.UpdateAnimation;
begin
  var LCycle := False;   // effectScatter 등 순환 애니메이션
  if FFigure <> nil then
  begin
    for var LTrace in FFigure.Data do
    begin
      if TChartTraceRegistry.HasTrait(LTrace.TraceType, cptCycleAnimation) then
      begin
        LCycle := True;
        Break;
      end;
    end;
  end;

  // 순환 애니메이션이 있거나, 로드 reveal 이 진행 중이면 타이머를 돌린다.
  if Assigned(FAnimTimer) then
  begin
    FAnimTimer.Enabled := LCycle or (FRevealPhase < 1);
  end;
end;

{$REGION 'TChart — IAccessibleControl'}
function TChart.UIARole: TUIARole;
begin
  { 차트는 '그려진 정보'다 — UIA 표준도 차트를 Image 로 매핑하고 설명은 Name 에 싣는다. }
  Result := urImage;
end;

function TChart.UIAName: string;
begin
  if Assigned(FFigure) and (Trim(FFigure.Layout.Title) <> '') then
  begin
    Result := FFigure.Layout.Title;
  end
  else
  begin
    Result := Hint;
  end;

  if Trim(Result) = '' then
  begin
    Result := '차트';
  end;
end;

function TChart.UIAValue: string;
begin
  { 계열 구성 요약 — 스크린리더가 "무엇이 몇 개 그려져 있는지" 를 읽어줄 수 있게 한다. }
  Result := '';
  if not Assigned(FFigure) then
  begin
    Exit;
  end;

  var LNames := TStringList.Create;
  try
    for var I := 0 to FFigure.Data.Count - 1 do
    begin
      var LTrace := FFigure.Data[I];
      if not Assigned(LTrace) then
      begin
        Continue;
      end;

      var LName := Trim(LTrace.Name);
      if LName = '' then
      begin
        LName := Format('계열 %d', [I + 1]);
      end;

      LNames.Add(LName);
    end;

    if LNames.Count = 0 then
    begin
      Result := '데이터 없음';
      Exit;
    end;

    Result := Format('%d개 계열: %s', [LNames.Count, String.Join(', ', LNames.ToStringArray)]);
  finally
    LNames.Free;
  end;
end;

function TChart.UIAPatterns: TUIAPatterns;
begin
  { 읽기 전용 그림 — Invoke/Toggle/Value 편집 어느 것도 지원하지 않는다.
    휠 줌·드래그 팬은 마우스 전용 편의이지 UIA 패턴으로 노출할 의미 단위가 아니다. }
  Result := [];
end;

function TChart.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TChart.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TChart.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TChart.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TChart.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TChart.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TChart.UIAElements: TUIAElements;
begin
  { 데이터 점을 자식 요소로 펼치지 않는다(선언부 주석 참조). }
  Result := nil;
end;

procedure TChart.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TChart.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TChart.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음 — 무동작.
end;

function TChart.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TChart.UIASelectSelf;
begin
  // 선택 개념 없음 — 무동작.
end;

procedure TChart.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

function TChart.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TChart.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TChart.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TChart.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;
{$ENDREGION}

{ 차트의 바탕은 그림의 종이 색이다(테마 chart.paper.bg 또는 앱이 준 값) — Color 가 아니다. }
function TChart.SurfaceColor: TColor;
begin
  Result := inherited SurfaceColor;

  if Assigned(FFigure) then
  begin
    var LPaper: Cardinal := Cardinal(FFigure.Layout.PaperColor);

    if LPaper shr 24 = $FF then
    begin
      Result := TColor(((LPaper and $FF) shl 16) or (LPaper and $FF00) or ((LPaper shr 16) and $FF));
    end;
  end;
end;

procedure TChart.ApplyThemeToLayout;
begin
  if (not FThemeColors) or (not Assigned(FFigure)) then
  begin
    Exit;
  end;

  { TColor(테마) → TColorArgb(차트) 변환은 ToArgb 가 유일한 경계다 — 시스템 색 해석과
    바이트 순서 스왑을 여기서만 처리한다(Vcl.Canvas 의 색 모델 주석 참조). }
  var LLayout := FFigure.Layout;
  LLayout.PaperColor := ToArgb(Theme('chart.paper.bg'));
  LLayout.PlotColor := ToArgb(Theme('chart.plot.bg'));
  LLayout.AxisColor := ToArgb(Theme('chart.axis'));
  LLayout.GridColor := ToArgb(Theme('chart.grid'));
  LLayout.LabelColor := ToArgb(Theme('chart.label'));
  LLayout.TitleColor := ToArgb(Theme('chart.title'));
  LLayout.SubtitleColor := ToArgb(Theme('chart.subtitle'));
  LLayout.BorderColor := ToArgb(Theme('chart.border'));
  LLayout.LegendColor := ToArgb(Theme('chart.legend.fg'));
  LLayout.LegendBorderColor := ToArgb(Theme('chart.legend.border'));

  { 축마다의 색도 테마를 따른다 — 축은 제 색(격자·선·틱·이름표·제목)을 따로 가져서, 여기서 안 맞추면
    어두운 테마에서 밝은 테마의 기본색(밝은 격자, 어두운 글자)이 그대로 남는다. }
  for var LAxis in [LLayout.XAxis, LLayout.XAxisTop, LLayout.YAxis, LLayout.YAxisRight] do
  begin
    LAxis.GridColor := LLayout.GridColor;
    LAxis.LineColor := LLayout.AxisColor;
    LAxis.TickColor := LLayout.AxisColor;
    LAxis.LabelColor := LLayout.LabelColor;
    LAxis.TitleColor := LLayout.LabelColor;
  end;
end;

procedure TChart.SetThemeColors(AValue: Boolean);
begin
  if FThemeColors = AValue then
  begin
    Exit;
  end;

  FThemeColors := AValue;
  { True 로 켜는 순간에만 다시 매핑한다. False 로 끌 때는 이미 칠해진 색을 그대로 둔다 —
    끄는 행위가 색을 되돌린다는 뜻은 아니기 때문이다(원래 색을 알고 있지도 않다). }
  ApplyThemeToLayout;
  Invalidate;
end;

procedure TChart.ThemeChanged;
begin
  inherited;
  ApplyThemeToLayout;
  Invalidate;
end;

procedure TChart.AnimTick(ASender: TObject);
begin
  FAnimPhase := FAnimPhase + 0.025;
  if FAnimPhase >= 1 then
  begin
    FAnimPhase := FAnimPhase - 1;
  end;

  // 로드 reveal 진행(약 0.7초에 완료). 완료되면 타이머 중지 재평가.
  if FRevealPhase < 1 then
  begin
    FRevealPhase := FRevealPhase + 0.05;
    if FRevealPhase > 1 then
    begin
      FRevealPhase := 1;
    end;

    if FRevealPhase >= 1 then
    begin
      UpdateAnimation;   // reveal 완료 → 순환 애니메이션 없으면 타이머 off
    end;
  end;

  Invalidate;
end;

procedure TChart.SetFigureJson(AValue: TStrings);
begin
  FFigureJson.Assign(AValue);   // OnChange 가 FigureJsonChanged 호출
end;

procedure TChart.FigureJsonChanged(ASender: TObject);
begin
  var LText := Trim(FFigureJson.Text);
  if LText = '' then
  begin
    Exit;
  end;

  // 파싱 실패 시 기존 figure 유지 (디자이너에서 입력 중 깨진 JSON 방어)
  var LFig := TChartJson.FromJson(LText);
  if LFig.Data.Count > 0 then
  begin
    SetFigure(LFig);
  end
  else
  begin
    LFig.Free;
  end;
end;

procedure TChart.SetFigure(AValue: TChartFigure);
begin
  if AValue = FFigure then
  begin
    Exit;
  end;

  // 기존 figure(및 소유 트레이스) 해제 전에 이를 가리키는 상태를 반드시 리셋 —
  // 안 하면 다음 Paint 의 DrawTooltip/MouseMove 가 해제된 트레이스를 역참조(UAF).
  FHoverTrace := nil;
  FHoverIdx := -1;
  FEmphasisIdx := -1;
  FDragTrace := nil;
  FDragIdx := -1;
  FDrawLastTrace := nil;
  FLastInfo.Valid := False;
  { 누르고 있던 드래그(팬·슬라이더)도 접는다 — 남기면 손을 떼기 전 움직임이 새 figure 의 범위·DataZoom 을 바꾼다. }
  FPanning := False;
  FSlideMode := 0;

  FSelectedTrace := nil;
  FSelectedPart := chpNone;
  FHitIndexes.Clear;
  FreeAndNil(FFigure);
  FFigure := AValue;
  // 새 figure 로드 시 애니메이션이 켜져 있으면 reveal 을 처음부터 재생.
  if (FFigure <> nil) and FFigure.Layout.Animation then
  begin
    FRevealPhase := 0;
  end
  else
  begin
    FRevealPhase := 1;
  end;

  UpdateAnimation;
  Invalidate;
end;

function IsLogRange(const ARange: TChartRange; AType: TChartAxisType): Boolean;
begin
  Result := (AType = cpatLog) and (ARange.Min > 0) and (ARange.Max > 0);
end;

function ZoomAxisRange(const ARange: TChartRange; APivot, AFactor: Double;
  AType: TChartAxisType): TChartRange;
begin
  if not (IsLogRange(ARange, AType) and (APivot > 0)) then
  begin
    Exit(ZoomRange(ARange, APivot, AFactor));
  end;

  var LP := Log10(APivot);
  Result.Min := Power(10, LP + (Log10(ARange.Min) - LP) * AFactor);
  Result.Max := Power(10, LP + (Log10(ARange.Max) - LP) * AFactor);
end;

function PanAxisRange(const ARange: TChartRange; AFrom, ATo: Double;
  AType: TChartAxisType): TChartRange;
begin
  if not (IsLogRange(ARange, AType) and (AFrom > 0) and (ATo > 0)) then
  begin
    Exit(PanRange(ARange, AFrom - ATo));
  end;

  var LRatio := AFrom / ATo;
  Result.Min := ARange.Min * LRatio;
  Result.Max := ARange.Max * LRatio;
end;

function SlideZoomWindow(AMode: Integer; ALo, AHi, ADeltaPct: Double): TChartRange;
const
  MIN_WIDTH = 2;
begin
  var LLo := EnsureRange(Min(ALo, AHi), 0.0, 100.0);
  var LHi := EnsureRange(Max(ALo, AHi), 0.0, 100.0);
  case AMode of
    1:
      begin
        var LW := LHi - LLo;
        LLo := EnsureRange(LLo + ADeltaPct, 0.0, 100 - LW);
        LHi := LLo + LW;
      end;

    2:
      begin
        LLo := Max(0.0, Min(LLo + ADeltaPct, LHi - MIN_WIDTH));
      end;

    3:
      begin
        LHi := Min(100.0, Max(LHi + ADeltaPct, LLo + MIN_WIDTH));
      end;
  end;

  Result.Min := LLo;
  Result.Max := LHi;
end;

procedure TChart.DropStaleTraceRefs;
begin
  { 주의: 앱이 Figure 를 그대로 두고 Data 를 비우고 다시 채우면(스트리밍 갱신) 호버·드래그 포인터가
    해제된 트레이스를 가리킨다 — 쓰기 전에 아직 figure 에 있는지 본다. }
  if (FHoverTrace <> nil) and ((FFigure = nil) or (FFigure.Data.IndexOf(FHoverTrace) < 0)) then
  begin
    FHoverTrace := nil;
    FHoverIdx := -1;
  end;

  if (FSelectedTrace <> nil) and ((FFigure = nil) or (FFigure.Data.IndexOf(FSelectedTrace) < 0)) then
  begin
    FSelectedTrace := nil;
    FSelectedPart := chpNone;
  end;

  if (FDragTrace <> nil) and ((FFigure = nil) or (FFigure.Data.IndexOf(FDragTrace) < 0)) then
  begin
    FDragTrace := nil;
    FDragIdx := -1;
  end;
end;

function TChart.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TChart.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  DropStaleTraceRefs;
  inherited;
end;

function TChart.HasPicture: Boolean;
begin
  Result := FFigure <> nil;
end;

function TChart.HasOver: Boolean;
begin
  // 3D 는 2D 의 hover 와 zoom 을 쓰지 않는다
  Result := FLastInfo.Valid and ((FShowTooltip and (FHoverTrace <> nil) and (FHoverIdx >= 0)) or
    not (FSelectedPart in [chpNone, chpTrace]));
end;

{ 그림. FLastInfo(히트테스트)도 96DPI 의 자리가 된다. }
procedure TChart.PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  FHitIndexes.Clear;
  if TChartPipeline3D.HasSceneTraces(FFigure) then
  begin
    TChartPipeline3D.Render(FFigure, ACanvas, AWidth, AHeight);
    FLastInfo.Valid := False;
    Exit;
  end;

  FLastInfo := TChartPipeline.Render(FFigure, ACanvas, AWidth, AHeight, FAnimPhase, ShownEmphasis, FRevealPhase);
end;

procedure TChart.PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  // 고른 부분의 테두리
  var LPicked := PartRect(FSelectedPart);
  if not LPicked.IsEmpty then
  begin
    LPicked.Inflate(3, 2);
    // 바탕처럼 끝까지 닿는 것은 안쪽으로 들여야 테두리가 보인다
    LPicked := TRectF.Intersect(LPicked, TRectF.Create(2, 2, AWidth - 2, AHeight - 2));
    ACanvas.BeginPath;
    ACanvas.MoveTo(LPicked.Left, LPicked.Top);
    ACanvas.LineTo(LPicked.Right, LPicked.Top);
    ACanvas.LineTo(LPicked.Right, LPicked.Bottom);
    ACanvas.LineTo(LPicked.Left, LPicked.Bottom);
    ACanvas.ClosePath;
    ACanvas.StrokePathDashed(ToArgb(Theme('accent')), 1.5, False);
  end;

  if FShowTooltip and (FHoverTrace <> nil) and (FHoverIdx >= 0) then
  begin
    DrawTooltip(ACanvas);
  end;
end;

/// <summary>Paint 와 동일한 3D/2D 파이프라인 분기를 수행하되, export 용으로 정지 상태(애니메이션
/// 완료·강조 없음·reveal 완료)로 렌더한다. 툴팁은 export 대상이 아니므로 그리지 않는다.</summary>
procedure TChart.RenderToCanvas(const ACanvas: TCanvasBase; ALogW, ALogH: Single);
begin
  if TChartPipeline3D.HasSceneTraces(FFigure) then
  begin
    TChartPipeline3D.Render(FFigure, ACanvas, ALogW, ALogH);
  end
  else
  begin
    TChartPipeline.Render(FFigure, ACanvas, ALogW, ALogH, 0, -1, 1.0);
  end;
end;

/// <summary>현재 figure 를 PNG 파일로 저장한다.</summary>
procedure TChart.SaveToPng(const APath: string; AScale: Single);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;
  var LPxW := Round(ClientWidth * AScale);
  var LPxH := Round(ClientHeight * AScale);
  var LDpi := CurrentPPI * AScale;

  var LOff := TD2DBitmapCanvas.Create(LPxW, LPxH, LDpi);
  try
    LOff.BeginDraw;
    try
      RenderToCanvas(LOff, LLogW, LLogH);
    finally
      LOff.EndDraw;
    end;

    LOff.SaveToPng(APath);
  finally
    LOff.Free;
  end;
end;

/// <summary>현재 figure 를 비트맵으로 렌더해 클립보드에 복사한다.</summary>
procedure TChart.CopyToClipboard(AScale: Single);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;
  var LPxW := Round(ClientWidth * AScale);
  var LPxH := Round(ClientHeight * AScale);
  var LDpi := CurrentPPI * AScale;

  var LOff := TD2DBitmapCanvas.Create(LPxW, LPxH, LDpi);
  try
    LOff.BeginDraw;
    try
      RenderToCanvas(LOff, LLogW, LLogH);
    finally
      LOff.EndDraw;
    end;

    var LBmp := TBitmap.Create;
    try
      LBmp.PixelFormat := pf32bit;
      LBmp.SetSize(LPxW, LPxH);
      LOff.BlitToDC(LBmp.Canvas.Handle);
      Vcl.Clipbrd.Clipboard.Assign(LBmp);
    finally
      LBmp.Free;
    end;
  finally
    LOff.Free;
  end;
end;

/// <summary>현재 figure 를 SVG 파일로 저장한다(논리 96DPI 좌표 — 벡터, 해상도 독립).</summary>
procedure TChart.SaveToSvg(const APath: string);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;

  var LSvg := TSvgCanvas.Create(Round(LLogW), Round(LLogH));
  try
    LSvg.BeginDraw;
    try
      RenderToCanvas(LSvg, LLogW, LLogH);
    finally
      LSvg.EndDraw;
    end;

    LSvg.SaveToFile(APath);
  finally
    LSvg.Free;
  end;
end;

// 축 도메인+픽셀 구간 → 변환 레코드(로그면 Log10 을 여기서 1회만 계산)
function BuildXform(const ADom: TChartAxisDomain; APxBase, APxSpan: Single): TChartAxisXform;
begin
  Result.PxBase := APxBase;
  Result.PxSpan := APxSpan;
  Result.IsLog := (ADom.AxisType = cpatLog) and (ADom.Min > 0) and (ADom.Max > 0);

  var LSpan: Double;
  if Result.IsLog then
  begin
    Result.Base := Log10(ADom.Min);
    LSpan := Log10(ADom.Max) - Result.Base;
  end
  else
  begin
    Result.Base := ADom.Min;
    LSpan := ADom.Max - ADom.Min;
  end;

  if LSpan = 0 then
  begin
    Result.InvSpan := 0;
  end
  else
  begin
    Result.InvSpan := 1 / LSpan;
  end;
end;

// 0..1 분율 → 도메인 값(픽셀→도메인 역변환용). 로그축 비양수 도메인은 선형 폴백 —
// 줌/팬 range 계산에 NaN 이 유입되면 안 되므로 히트테스트(NaN 규약)와 달리 방어적.
function AxisLerp(AFrac, AMin, AMax: Double; AAxisType: TChartAxisType): Double;
begin
  if (AAxisType = cpatLog) and (AMin > 0) and (AMax > 0) then
  begin
    Exit(Power(10, Log10(AMin) + AFrac * (Log10(AMax) - Log10(AMin))));
  end;

  Result := AMin + AFrac * (AMax - AMin);
end;

// 단발 변환 — 핫루프는 BuildXform 을 직접 써서 트레이스당 1회만 구성할 것.
function TChart.DomainToPixelX(AValue: Double; ATopAxis: Boolean): Single;
begin
  Result := BuildXform(FLastInfo.DomainX(ATopAxis), FLastInfo.PlotRect.Left,
    FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left).Apply(AValue);
end;

function TChart.DomainToPixelY(AValue: Double; ARightAxis: Boolean): Single;
begin
  Result := BuildXform(FLastInfo.DomainY(ARightAxis), FLastInfo.PlotRect.Bottom,
    FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom).Apply(AValue);
end;

// cartesian 트레이스들에서 마우스 최근접 점 탐색
function TChart.HitIndex(ATrace: TChartTrace): TChartHitIndex;
begin
  if not FHitIndexes.TryGetValue(ATrace, Result) or not Result.IsOf(ATrace.X, ATrace.Y) then
  begin
    Result := TChartHitIndex.Create(ATrace.X, ATrace.Y);
    FHitIndexes.AddOrSetValue(ATrace, Result);
  end;
end;

function TChart.TraceXformX(ATrace: TChartTrace): TChartAxisXform;
begin
  Result := BuildXform(FLastInfo.DomainX(ATrace.HAxis = chaTop),
    FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
end;

function TChart.TraceXformY(ATrace: TChartTrace): TChartAxisXform;
begin
  Result := BuildXform(FLastInfo.DomainY(ATrace.VAxis = cvaRight),
    FLastInfo.PlotRect.Bottom, FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom);
end;

procedure TChart.UpdateHover(AX, AY: Integer);
begin
  var LOldTrace := FHoverTrace;
  var LOldIdx := FHoverIdx;
  var LOldEmph := FEmphasisIdx;
  FHoverTrace := nil;
  FHoverIdx := -1;
  FEmphasisIdx := -1;

  if (FFigure = nil) or (not FLastInfo.Valid) then
  begin
    Exit;
  end;

  var LBestD2: Single := 12 * 12;   // 12px 임계
  for var LTrace in FFigure.Data do
  begin
    if not LTrace.Visible then
    begin
      Continue;
    end;

    var LPoint := HitIndex(LTrace).FindPoint(TraceXformX(LTrace), TraceXformY(LTrace), AX, AY, LBestD2);
    if LPoint >= 0 then
    begin
      FHoverTrace := LTrace;
      FHoverIdx := LPoint;
    end;
  end;

  // 라인 근접 호버 — 점 근처가 아니어도 선(세그먼트)에 가까우면 그 선의 X-최근접 점을 툴팁 대상으로.
  if FHoverTrace = nil then
  begin
    var LSegBest: Single := 8 * 8;   // 8px 임계
    for var LTrace in FFigure.Data do
    begin
      if (not LTrace.Visible) or not (LTrace.Mode in [cptmLines, cptmLinesMarkers]) then
      begin
        Continue;
      end;

      var LXf := TraceXformX(LTrace);
      var LFrom := HitIndex(LTrace).FindSegment(LXf, TraceXformY(LTrace), AX, AY, LSegBest);
      if LFrom >= 0 then
      begin
        FHoverTrace := LTrace;
        FHoverIdx := if Abs(LXf.Apply(LTrace.X[LFrom]) - AX) <= Abs(LXf.Apply(LTrace.X[LFrom + 1]) - AX) then LFrom else LFrom + 1;
      end;
    end;
  end;

  // 막대/축 호버 — 점·선에 안 잡혀도(막대 몸통 등) axis-trigger 면 커서 X 가 속한 범주 슬롯의
  // 점을 툴팁 대상으로(ECharts axis trigger = 컬럼 전체). 플롯 안에서만.
  if (FHoverTrace = nil) and FFigure.Layout.AxisPointer and FLastInfo.Valid
    and (AX >= FLastInfo.PlotRect.Left) and (AX <= FLastInfo.PlotRect.Right)
    and (AY >= FLastInfo.PlotRect.Top) and (AY <= FLastInfo.PlotRect.Bottom) then
  begin
    var LColBest: Single := 1E30;
    for var LTrace in FFigure.Data do
    begin
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LPoint := HitIndex(LTrace).FindColumn(TraceXformX(LTrace), AX, LColBest);
      if LPoint >= 0 then
      begin
        FHoverTrace := LTrace;
        FHoverIdx := LPoint;
      end;
    end;
  end;

  // 강조 대상 시리즈 — 선분(연속 두 점) 근접으로 판정(점 사이에서도 안정적).
  // 시리즈가 2개 이상일 때만 활성(단일 시리즈는 흐림 대상이 없어 무의미).
  UpdateEmphasis(AX, AY);

  // 강조는 그림을 바꾸고(다른 선이 흐려진다), 툴팁은 그림 위에 놓일 뿐이다
  if FEmphasisIdx <> LOldEmph then
  begin
    Invalidate;
  end
  else if (FHoverTrace <> LOldTrace) or (FHoverIdx <> LOldIdx) then
  begin
    InvalidateOver;
  end;
end;

// 커서에 가장 가까운 시리즈(선분 근접)를 FEmphasisIdx 에 설정. 시리즈 2개 이상일 때만.
procedure TChart.UpdateEmphasis(AX, AY: Integer);
begin
  var LVisCount := 0;
  for var LT in FFigure.Data do
  begin
    if LT.Visible then
    begin
      Inc(LVisCount);
    end;
  end;

  if LVisCount < 2 then
  begin
    Exit;
  end;

  var LBest: Single := 10 * 10;   // 10px 임계(선분까지 거리)
  var LDataIdx := -1;
  for var LTrace in FFigure.Data do
  begin
    Inc(LDataIdx);
    if (not LTrace.Visible) or (Length(LTrace.X) = 0) or (Length(LTrace.Y) = 0) then
    begin
      Continue;
    end;

    var LN := Length(LTrace.X);
    if Length(LTrace.Y) < LN then
    begin
      LN := Length(LTrace.Y);
    end;

    if LN = 1 then
    begin
      var LPx := DomainToPixelX(LTrace.X[0], LTrace.HAxis = chaTop);
      var LPy := DomainToPixelY(LTrace.Y[0], LTrace.VAxis = cvaRight);
      var LD2 := Sqr(LPx - AX) + Sqr(LPy - AY);
      if LD2 <= LBest then
      begin
        LBest := LD2;
        FEmphasisIdx := LDataIdx;
      end;

      Continue;
    end;

    if HitIndex(LTrace).FindSegment(TraceXformX(LTrace), TraceXformY(LTrace), AX, AY, LBest) >= 0 then
    begin
      FEmphasisIdx := LDataIdx;
    end;
  end;
end;

procedure TChart.DrawTooltip(const ACanvas: TCanvasBase);
begin
  // 호버 인덱스는 UpdateHover 시점 기준 — 이후 앱이 트레이스 데이터를 축소했을 수 있어 재검증.
  if (FHoverIdx < 0) or (FHoverIdx >= Length(FHoverTrace.X)) or (FHoverIdx >= Length(FHoverTrace.Y)) then
  begin
    Exit;
  end;

  var LVx := FHoverTrace.X[FHoverIdx];
  var LVy := FHoverTrace.Y[FHoverIdx];
  var LPx := DomainToPixelX(LVx, FHoverTrace.HAxis = chaTop);
  var LPy := DomainToPixelY(LVy, FHoverTrace.VAxis = cvaRight);

  // axisPointer — hover X 에 세로 크로스헤어(점선) 또는 범주 너비 회색 밴드(shadow) + X축 범주 라벨
  if FFigure.Layout.AxisPointer then
  begin
    var LApTop := FLastInfo.PlotRect.Top;
    var LApBot := FLastInfo.PlotRect.Bottom;
    if FFigure.Layout.AxisPointerShadow then
    begin
      // shadow — 범주 [Vx-0.5, Vx+0.5] 너비의 옅은 회색 밴드(막대 뒤, 트레이스 이전이 아니라 여기선 위에 옅게)
      var LBandL := DomainToPixelX(LVx - 0.5, FHoverTrace.HAxis = chaTop);
      var LBandR := DomainToPixelX(LVx + 0.5, FHoverTrace.HAxis = chaTop);
      if LBandL < FLastInfo.PlotRect.Left then
      begin
        LBandL := FLastInfo.PlotRect.Left;
      end;

      if LBandR > FLastInfo.PlotRect.Right then
      begin
        LBandR := FLastInfo.PlotRect.Right;
      end;

      ACanvas.FillRect(TRectF.Create(LBandL, LApTop, LBandR, LApBot), Argb($30909090));
    end
    else
    begin
      var LApY := LApTop;
      while LApY < LApBot do
      begin
        ACanvas.DrawLine(LPx, LApY, LPx, Min(LApY + 4, LApBot), Argb($FF999999), 1);
        LApY := LApY + 7;
      end;
    end;

    var LCatTxt := '';
    if FFigure.Layout.XAxis.AxisType = cpatCategory then
    begin
      var LApIdx := Round(LVx);
      if (LApIdx >= 0) and (LApIdx < Length(FFigure.Layout.XAxis.Categories)) then
      begin
        LCatTxt := FFigure.Layout.XAxis.Categories[LApIdx];
      end;
    end
    else
    begin
      LCatTxt := Format('%g', [LVx]);
    end;

    if LCatTxt <> '' then
    begin
      ACanvas.SetFont(FFigure.Layout.XAxis.LabelFontName, 10);
      var LCatSz := ACanvas.MeasureText(LCatTxt);
      var LCbW := LCatSz.Width + 12;
      var LCbH := LCatSz.Height + 6;
      var LCbL := LPx - LCbW / 2;
      var LCbT := LApBot + 2;
      ACanvas.FillRect(TRectF.Create(LCbL, LCbT, LCbL + LCbW, LCbT + LCbH), Argb($FF7581BD));
      ACanvas.DrawText(LCatTxt, LCbL + 6, LCbT + 3, Argb($FFFFFFFF));
    end;
  end;

  // 강조 마커
  ACanvas.FillCircle(LPx, LPy, 5, Argb($FF333333));
  ACanvas.FillCircle(LPx, LPy, 3, Argb($FFFFFFFF));

  ACanvas.SetFont(FFigure.Layout.XAxis.LabelFontName, 11);
  var LPrefix := '';
  if FHoverTrace.Name <> '' then
  begin
    LPrefix := FHoverTrace.Name + ': ';
  end;

  var LText := Format('%s(%g, %g)', [LPrefix, LVx, LVy]);
  var LSize := ACanvas.MeasureText(LText);
  var LBoxW := LSize.Width + 12;
  var LBoxH := LSize.Height + 8;
  var LBoxL := LPx + 10;
  var LBoxT := LPy - LBoxH - 6;
  if LBoxL + LBoxW > FLastInfo.PlotRect.Right then
  begin
    LBoxL := LPx - LBoxW - 10;
  end;

  if LBoxT < FLastInfo.PlotRect.Top then
  begin
    LBoxT := LPy + 8;
  end;

  ACanvas.FillRect(TRectF.Create(LBoxL, LBoxT, LBoxL + LBoxW, LBoxT + LBoxH), Argb($F0333333));
  ACanvas.DrawText(LText, LBoxL + 6, LBoxT + 4, Argb($FFFFFFFF));
end;

function TChart.PixelToDomainX(APx: Single; ATopAxis: Boolean): Double;
begin
  var LDom := FLastInfo.DomainX(ATopAxis);
  var LW := FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left;
  if LW <= 0 then
  begin
    Exit(LDom.Min);
  end;

  // 축 종류 반영 역보간 — 로그축에서 줌 앵커가 커서 위치의 실제 도메인 값이 되게 한다
  Result := AxisLerp((APx - FLastInfo.PlotRect.Left) / LW, LDom.Min, LDom.Max, LDom.AxisType);
end;

function TChart.PixelToDomainY(APy: Single; ARightAxis: Boolean): Double;
begin
  var LDom := FLastInfo.DomainY(ARightAxis);
  var LH := FLastInfo.PlotRect.Bottom - FLastInfo.PlotRect.Top;
  if LH <= 0 then
  begin
    Exit(LDom.Min);
  end;

  // Y 픽셀 위(top)가 최댓값
  Result := AxisLerp(1 - (APy - FLastInfo.PlotRect.Top) / LH, LDom.Min, LDom.Max, LDom.AxisType);
end;

procedure TChart.ApplyRangeX(const ARange: TChartRange);
begin
  var LMin := ARange.Min;
  var LMax := ARange.Max;

  // 범주 축이면 가시 폭을 [최소 1 범주, 전체] 로 제한하고 데이터 도메인 [-0.5, N-0.5] 안으로
  // 평행이동한다. 줌아웃은 전체에서, 줌인은 1 범주에서 멈춘다(막대 하나가 영역보다 커지지 않게).
  if (FFigure.Layout.XAxis.AxisType = cpatCategory) then
  begin
    var LN := Length(FFigure.Layout.XAxis.Categories);
    if LN > 0 then
    begin
      var LMinVisible := 1.0;          // 줌인 하한: 최소 1 범주
      var LFullMin := -0.5;
      var LFullMax := LN - 0.5;
      var LFullW := LFullMax - LFullMin;
      var LW := LMax - LMin;

      if LW >= LFullW then
      begin
        // 줌아웃 상한: 전체보다 넓으면 전체로
        LMin := LFullMin;
        LMax := LFullMax;
      end
      else
      begin
        // 줌인 하한: 너무 좁으면 중심 기준 최소 폭으로 되돌린다
        if LW < LMinVisible then
        begin
          var LCenter := (LMin + LMax) * 0.5;
          LMin := LCenter - LMinVisible * 0.5;
          LMax := LCenter + LMinVisible * 0.5;
        end;

        // 도메인 밖이면 안으로 평행이동(폭 유지)
        if LMin < LFullMin then
        begin
          LMax := LMax + (LFullMin - LMin);
          LMin := LFullMin;
        end;

        if LMax > LFullMax then
        begin
          LMin := LMin - (LMax - LFullMax);
          LMax := LFullMax;
        end;
      end;
    end;
  end;

  FFigure.Layout.XAxis.SetRange(LMin, LMax);
end;

procedure TChart.ApplyRangeY(const ARange: TChartRange);
begin
  FFigure.Layout.YAxis.SetRange(ARange.Min, ARange.Max);
end;

function TChart.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result or (not FInteractive) or (FFigure = nil) then
  begin
    Exit;
  end;

  // 휠 위 = 확대(0.85), 아래 = 축소(1/0.85)
  var LFactor: Double := 0.85;
  if AWheelDelta < 0 then
  begin
    LFactor := 1 / 0.85;
  end;

  // 3D: 카메라 돌리(distance)
  if Is3DScene then
  begin
    var LSpec := FFigure.Layout.Scene3D;
    LSpec.Camera.Distance := DollyDistance(LSpec.Camera.Distance, LFactor);
    FFigure.Layout.Scene3D := LSpec;
    Invalidate;
    Exit(True);
  end;

  if not FLastInfo.Valid then
  begin
    Exit;
  end;

  var LP := ScreenToClient(AMousePos);
  // 논리(96DPI) 좌표로 — FLastInfo/PixelToDomain 과 동일 좌표계
  LP.X := DeviceToLogical(LP.X);
  LP.Y := DeviceToLogical(LP.Y);
  var LRx: TChartRange;
  LRx.Min := FLastInfo.XMin;
  LRx.Max := FLastInfo.XMax;
  ApplyRangeX(ZoomAxisRange(LRx, PixelToDomainX(LP.X), LFactor, FLastInfo.DomainX(False).AxisType));

  // 보조 상단 X 축도 같은 픽셀 앵커·배율로 줌(멀티축 동기화).
  if FLastInfo.HasXTop and (FLastInfo.PlotRect.Width > 0) then
  begin
    var LRtop: TChartRange;
    LRtop.Min := FLastInfo.XTopMin;
    LRtop.Max := FLastInfo.XTopMax;
    var LNewTop := ZoomAxisRange(LRtop, PixelToDomainX(LP.X, True), LFactor, FLastInfo.DomainX(True).AxisType);
    FFigure.Layout.XAxisTop.SetRange(LNewTop.Min, LNewTop.Max);
  end;

  { 범주 X 축은 X 만 줌하고 Y 는 AutoRange 유지 → Y 가 보이는 범주에 맞춰 자동 조정. }
  if FFigure.Layout.XAxis.AxisType <> cpatCategory then
  begin
    var LRy: TChartRange;
    LRy.Min := FLastInfo.YMin;
    LRy.Max := FLastInfo.YMax;
    ApplyRangeY(ZoomAxisRange(LRy, PixelToDomainY(LP.Y), LFactor, FLastInfo.DomainY(False).AxisType));

    // 보조 우측 Y 축도 같은 픽셀 앵커·배율로 줌.
    if FLastInfo.HasYRight and (FLastInfo.PlotRect.Height > 0) then
    begin
      var LRright: TChartRange;
      LRright.Min := FLastInfo.YRightMin;
      LRright.Max := FLastInfo.YRightMax;
      var LNewRight := ZoomAxisRange(LRright, PixelToDomainY(LP.Y, True), LFactor, FLastInfo.DomainY(True).AxisType);
      FFigure.Layout.YAxisRight.SetRange(LNewRight.Min, LNewRight.Max);
    end;
  end;

  Invalidate;
  DoViewChanged;
  Result := True;
end;

function TChart.Is3DScene: Boolean;
begin
  Result := (FFigure <> nil) and TChartPipeline3D.HasSceneTraces(FFigure);
end;

// 디바이스 픽셀(마우스) → 논리(96DPI) 좌표. FLastInfo/렌더가 논리 좌표계이므로
// 모든 히트테스트·픽셀↔도메인 변환 전에 마우스 좌표를 이걸로 통일한다. 96DPI 에선 항등.
function TChart.DeviceToLogical(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, 96, CurrentPPI);
end;

procedure TChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPressAt := TPoint.Create(AX, AY);
  // 이하 히트테스트는 전부 논리(96DPI) 좌표 — 렌더 정보(FLastInfo)와 동일 좌표계로 통일
  AX := DeviceToLogical(AX);
  AY := DeviceToLogical(AY);

  // dataZoom 슬라이더 히트테스트 — 창/핸들 드래그로 스크롤·줌.
  // Valid 필수: 3D 렌더/figure 교체는 Valid 만 False 로 만들므로, 검사 없이는 이전 2D
  // 차트의 스테일 SliderRect 가 히트되어 3D 궤도 드래그를 가로채고 DataZoom 을 변조한다.
  FSlideMode := 0;
  if FInteractive and (AButton = mbLeft) and FLastInfo.Valid and FLastInfo.HasSlider
    and (AY >= FLastInfo.SliderRect.Top - 5) and (AY <= FLastInfo.SliderRect.Bottom + 5)
    and (AX >= FLastInfo.SliderRect.Left - 8) and (AX <= FLastInfo.SliderRect.Right + 8) then
  begin
    if Abs(AX - FLastInfo.SliderWinL) <= 6 then
    begin
      FSlideMode := 2;   // 좌 핸들
    end
    else
    if Abs(AX - FLastInfo.SliderWinR) <= 6 then
    begin
      FSlideMode := 3;   // 우 핸들
    end
    else
    if (AX > FLastInfo.SliderWinL) and (AX < FLastInfo.SliderWinR) then
    begin
      FSlideMode := 1;   // 창 이동
    end;

    if FSlideMode <> 0 then
    begin
      FSlideStartX := AX;
      FSlideStartLo := FFigure.Layout.DataZoomStart;
      FSlideStartHi := FFigure.Layout.DataZoomEnd;
      Exit;
    end;
  end;

  // 그리기(펜) 모드 — 플롯 안 클릭 시 첫 라인 트레이스에 점 추가(팬 대신).
  if FInteractive and (AButton = mbLeft) and (FFigure <> nil)
    and FFigure.Layout.DrawMode and FLastInfo.Valid
    and (AX >= FLastInfo.PlotRect.Left) and (AX <= FLastInfo.PlotRect.Right)
    and (AY >= FLastInfo.PlotRect.Top) and (AY <= FLastInfo.PlotRect.Bottom) then
  begin
    var LDx := PixelToDomainX(AX);
    var LDy := PixelToDomainY(AY);
    for var LT in FFigure.Data do
    begin
      if LT.Visible and (LT.Mode in [cptmLines, cptmLinesMarkers]) then
      begin
        LT.X := LT.X + [LDx];
        LT.Y := LT.Y + [LDy];
        FDrawLastTrace := LT;
        FDrawLastTick := GetTickCount64;
        Break;
      end;
    end;

    Invalidate;
    Exit;
  end;

  // 데이터 점 드래그 모드 — 점 근처(히트 임계 15px)를 누르면 그 점을 끌기 시작(팬 대신).
  if FInteractive and (AButton = mbLeft) and (FFigure <> nil)
    and FFigure.Layout.Draggable and FLastInfo.Valid then
  begin
    var LBestD := 15.0;
    var LFoundT: TChartTrace := nil;
    var LFoundI := -1;
    for var LT in FFigure.Data do
    begin
      if not LT.Visible then
      begin
        Continue;
      end;

      var LN := Min(Length(LT.X), Length(LT.Y));
      for var I := 0 to LN - 1 do
      begin
        if IsNan(LT.X[I]) or IsNan(LT.Y[I]) then
        begin
          Continue;
        end;

        var LPx := DomainToPixelX(LT.X[I], LT.HAxis = chaTop);
        var LPy := DomainToPixelY(LT.Y[I], LT.VAxis = cvaRight);
        var LDist := Sqrt(Sqr(LPx - AX) + Sqr(LPy - AY));
        if LDist < LBestD then
        begin
          LBestD := LDist;
          LFoundT := LT;
          LFoundI := I;
        end;
      end;
    end;

    if LFoundT <> nil then
    begin
      FDragTrace := LFoundT;
      FDragIdx := LFoundI;
      Exit;
    end;
  end;

  // 3D 는 궤도 드래그, 2D 는 마지막 렌더 정보가 있을 때 팬
  if FInteractive and (AButton = mbLeft) and (Is3DScene or FLastInfo.Valid) then
  begin
    FPanning := True;
    FPanLast := Point(AX, AY);
  end;
end;

procedure TChart.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  // 이하 히트테스트/드래그는 전부 논리(96DPI) 좌표(MouseDown 과 동일 규약)
  AX := DeviceToLogical(AX);
  AY := DeviceToLogical(AY);

  // dataZoom 슬라이더 드래그 — 창 이동/핸들 리사이즈로 start/end(%) 갱신 후 재렌더.
  if (FSlideMode <> 0) and (FFigure <> nil) then
  begin
    var LSpanPx := FLastInfo.SliderRect.Right - FLastInfo.SliderRect.Left;
    if LSpanPx < 1 then
    begin
      LSpanPx := 1;
    end;

    var LDeltaPct := (AX - FSlideStartX) / LSpanPx * 100;
    var LWin := SlideZoomWindow(FSlideMode, FSlideStartLo, FSlideStartHi, LDeltaPct);
    FFigure.Layout.DataZoomStart := LWin.Min;
    FFigure.Layout.DataZoomEnd := LWin.Max;
    if FFigure.Layout.XAxis.AxisType <> cpatCategory then
    begin
      FFigure.Layout.XAxis.AutoRange := True;   // 휠·팬으로 정한 범위 대신 슬라이더를 따른다
    end;

    Invalidate;
    DoViewChanged;
    Exit;
  end;

  // 데이터 점 드래그 — 커서 위치로 X/Y 이동(축 범위 내 클램프) 후 재렌더.
  // 트레이스가 배정된 축(보조축 포함)의 도메인으로 변환·클램프.
  DropStaleTraceRefs;
  if (FDragIdx >= 0) and (FDragTrace <> nil)
    and (FDragIdx < Length(FDragTrace.X)) and (FDragIdx < Length(FDragTrace.Y)) then
  begin
    var LTop := FDragTrace.HAxis = chaTop;
    var LRight := FDragTrace.VAxis = cvaRight;
    var LDomX := FLastInfo.DomainX(LTop);
    var LDomY := FLastInfo.DomainY(LRight);
    // 주의: Inverse Y 축은 DomainY 의 Min > Max 다 — 정렬해 자른다(EnsureRange 는 AMin > AMax 면 늘 AMax 쪽으로 쏠린다).
    var LNx := EnsureRange(PixelToDomainX(AX, LTop), Min(LDomX.Min, LDomX.Max), Max(LDomX.Min, LDomX.Max));
    var LNy := EnsureRange(PixelToDomainY(AY, LRight), Min(LDomY.Min, LDomY.Max), Max(LDomY.Min, LDomY.Max));
    var LXArr := FDragTrace.X;
    var LYArr := FDragTrace.Y;
    LXArr[FDragIdx] := LNx;
    LYArr[FDragIdx] := LNy;
    FDragTrace.X := LXArr;
    FDragTrace.Y := LYArr;
    Invalidate;
    Exit;
  end;

  // 3D: Shift+드래그=평행이동(팬), 그냥 드래그=궤도 회전
  if FPanning and Is3DScene then
  begin
    var LSpec := FFigure.Layout.Scene3D;
    if ssShift in AShift then
    begin
      // 픽셀→월드 환산: 카메라 거리에 비례(줌인 시 더 느리게)
      var LScale := LSpec.Camera.Distance / Max(Height, 1);
      LSpec.Camera.Target := PanTarget(LSpec.Camera.Target,
        LSpec.Camera.Azimuth, LSpec.Camera.Elevation,
        AX - FPanLast.X, AY - FPanLast.Y, LScale);
    end
    else
    begin
      LSpec.Camera.Azimuth := OrbitAzimuth(LSpec.Camera.Azimuth, (AX - FPanLast.X) * 0.01);
      LSpec.Camera.Elevation := OrbitElevation(LSpec.Camera.Elevation, (AY - FPanLast.Y) * 0.01);
    end;

    FFigure.Layout.Scene3D := LSpec;
    FPanLast := Point(AX, AY);
    Invalidate;
    Exit;
  end;

  // 단추를 뗀 것을 못 받았으면(뗀 자리가 창 밖이거나 그 사이에 다른 창이 떴다) 끌기를 여기서 접는다
  if FPanning and not (ssLeft in AShift) then
  begin
    FPanning := False;
  end;

  if not (FPanning and FLastInfo.Valid) then
  begin
    // 팬 중이 아니면 hover 탐색(툴팁 표시 여부와 무관 — 시리즈 강조에도 사용).
    // 툴팁 렌더는 Paint 에서 FShowTooltip 으로 별도 게이트된다.
    UpdateHover(AX, AY);
    Exit;
  end;

  // 픽셀 이동 → 도메인 이동(반대 방향으로 끌기)
  var LRx: TChartRange;
  LRx.Min := FFigure.Layout.XAxis.RangeMin;
  LRx.Max := FFigure.Layout.XAxis.RangeMax;
  ApplyRangeX(PanAxisRange(LRx, PixelToDomainX(FPanLast.X), PixelToDomainX(AX), FLastInfo.DomainX(False).AxisType));

  // 보조 상단 X 축도 같은 픽셀 이동만큼 팬(멀티축 동기화).
  if FLastInfo.HasXTop and (FLastInfo.PlotRect.Width > 0) then
  begin
    var LRtop: TChartRange;
    LRtop.Min := FFigure.Layout.XAxisTop.RangeMin;
    LRtop.Max := FFigure.Layout.XAxisTop.RangeMax;
    var LNewTop := PanAxisRange(LRtop, PixelToDomainX(FPanLast.X, True), PixelToDomainX(AX, True),
      FLastInfo.DomainX(True).AxisType);
    FFigure.Layout.XAxisTop.SetRange(LNewTop.Min, LNewTop.Max);
  end;

  { 범주 X 축은 X 만 팬하고 Y 는 AutoRange 유지(가시 범주에 맞춰 자동). }
  if FFigure.Layout.XAxis.AxisType <> cpatCategory then
  begin
    var LRy: TChartRange;
    LRy.Min := FFigure.Layout.YAxis.RangeMin;
    LRy.Max := FFigure.Layout.YAxis.RangeMax;
    ApplyRangeY(PanAxisRange(LRy, PixelToDomainY(FPanLast.Y), PixelToDomainY(AY), FLastInfo.DomainY(False).AxisType));

    // 보조 우측 Y 축도 같은 픽셀 이동만큼 팬.
    if FLastInfo.HasYRight and (FLastInfo.PlotRect.Height > 0) then
    begin
      var LRright: TChartRange;
      LRright.Min := FFigure.Layout.YAxisRight.RangeMin;
      LRright.Max := FFigure.Layout.YAxisRight.RangeMax;
      var LNewRight := PanAxisRange(LRright, PixelToDomainY(FPanLast.Y, True), PixelToDomainY(AY, True),
        FLastInfo.DomainY(True).AxisType);
      FFigure.Layout.YAxisRight.SetRange(LNewRight.Min, LNewRight.Max);
    end;
  end;

  FPanLast := Point(AX, AY);
  Invalidate;
  DoViewChanged;
end;

{ 고른 시리즈는 마우스가 다른 시리즈 위에 있지 않은 동안 도드라져 보인다 }
function TChart.ShownEmphasis: Integer;
begin
  Result := FEmphasisIdx;
  if (Result < 0) and (FSelectedTrace <> nil) and (FFigure <> nil) then
  begin
    Result := FFigure.Data.IndexOf(FSelectedTrace);
    // 하나뿐이면 흐려질 다른 시리즈가 없다
    if FFigure.Data.Count < 2 then
    begin
      Result := -1;
    end;
  end;
end;

procedure TChart.SetSelectedTrace(AValue: TChartTrace);
begin
  if (FSelectedTrace <> AValue) or ((AValue <> nil) <> (FSelectedPart = chpTrace)) then
  begin
    FSelectedTrace := AValue;
    FSelectedPart := if AValue <> nil then chpTrace else chpNone;
    Invalidate;
  end;
end;

procedure TChart.SetSelectedPart(AValue: TChartPart);
begin
  // 시리즈는 어느 것인지가 있어야 한다: SelectedTrace 로 고른다
  if (AValue = chpTrace) or (FSelectedPart = AValue) then
  begin
    Exit;
  end;

  FSelectedPart := AValue;
  FSelectedTrace := nil;
  Invalidate;
end;

function TChart.PartRect(APart: TChartPart): TRectF;
begin
  Result := Default(TRectF);
  if (FFigure = nil) or not FLastInfo.Valid then
  begin
    Exit;
  end;

  var LWidth: Single := ClientWidth * 96 / CurrentPPI;
  var LHeight: Single := ClientHeight * 96 / CurrentPPI;
  var LLayout := FFigure.Layout;
  var LPlot := FLastInfo.PlotRect;
  var LLegend := Default(TRectF);
  for var LSpot in FLastInfo.Legend do
  begin
    LLegend := if LLegend.IsEmpty then LSpot.Rect else TRectF.Union(LLegend, LSpot.Rect);
  end;

  // 축이 놓인 띠: plot 과 바깥 여백 사이. 위쪽은 제목과 범례 아래부터다.
  var LBelow := TRectF.Create(LPlot.Left, LPlot.Bottom, LPlot.Right, LHeight - LLayout.OuterMargin.Bottom);
  var LLeft := TRectF.Create(LLayout.OuterMargin.Left, LPlot.Top, LPlot.Left, LPlot.Bottom);
  var LRight := TRectF.Create(LPlot.Right, LPlot.Top, LWidth - LLayout.OuterMargin.Right, LPlot.Bottom);
  var LAboveTop := Max(LLayout.OuterMargin.Top, Max(FLastInfo.TitleRect.Bottom, FLastInfo.SubtitleRect.Bottom));
  if not LLegend.IsEmpty and (LLegend.Bottom <= LPlot.Top) then
  begin
    LAboveTop := Max(LAboveTop, LLegend.Bottom);
  end;

  var LAbove := TRectF.Create(LPlot.Left, Min(LAboveTop, LPlot.Top), LPlot.Right, LPlot.Top);
  var LIsXTop := LLayout.XAxis.Position = cpapTop;
  var LIsYRight := LLayout.YAxis.Position = cpapRight;
  case APart of
    chpPaper: Result := TRectF.Create(0, 0, LWidth, LHeight);
    chpTitle: Result := FLastInfo.TitleRect;
    chpSubtitle: Result := FLastInfo.SubtitleRect;
    chpLegend: Result := LLegend;
    chpPlot: Result := LPlot;
    chpXAxis:
      if LLayout.ShowAxes then
      begin
        Result := if LIsXTop then LAbove else LBelow;
      end;
    chpYAxis:
      if LLayout.ShowAxes then
      begin
        Result := if LIsYRight then LRight else LLeft;
      end;
    chpXAxisTop:
      if LLayout.ShowAxes and FLastInfo.HasXTop and not LIsXTop then
      begin
        Result := LAbove;
      end;
    chpYAxisRight:
      if LLayout.ShowAxes and FLastInfo.HasYRight and not LIsYRight then
      begin
        Result := LRight;
      end;
  end;
end;

function TChart.PartAt(AX, AY: Integer; out ATrace: TChartTrace; out APoint: Integer): TChartPart;
begin
  ATrace := nil;
  APoint := -1;
  if (FFigure = nil) or not FLastInfo.Valid then
  begin
    Exit(chpNone);
  end;

  var LAt := TPointF.Create(DeviceToLogical(AX), DeviceToLogical(AY));
  // 범례가 plot 안에 놓였으면 그 아래의 시리즈보다 범례가 먼저다
  if PartRect(chpLegend).Contains(LAt) then
  begin
    for var LSpot in FLastInfo.Legend do
    begin
      if LSpot.Rect.Contains(LAt) and (LSpot.TraceIndex < FFigure.Data.Count) then
      begin
        ATrace := FFigure.Data[LSpot.TraceIndex];
        APoint := LSpot.ItemIndex;
      end;
    end;

    Exit(chpLegend);
  end;

  ATrace := TraceAt(AX, AY, APoint);
  if ATrace <> nil then
  begin
    Exit(chpTrace);
  end;

  for var LPart in [chpTitle, chpSubtitle, chpPlot, chpXAxis, chpYAxis, chpXAxisTop, chpYAxisRight] do
  begin
    var LRect := PartRect(LPart);
    if not LRect.IsEmpty and LRect.Contains(LAt) then
    begin
      Exit(LPart);
    end;
  end;

  Result := chpPaper;
end;

{ 막대의 몸통: 그릴 때와 같은 자리(범주 폭의 WidthRatio 를 묶음 수로 나눈 것)로 잰다 }
function TChart.BarAt(AX, AY: Single; out APoint: Integer): TChartTrace;
begin
  Result := nil;
  APoint := -1;
  for var LIndex := FFigure.Data.Count - 1 downto 0 do
  begin
    var LTrace := FFigure.Data[LIndex];
    var LCount := Min(Length(LTrace.X), Length(LTrace.Y));
    if not LTrace.Visible or (LTrace.TraceType <> 'bar') or (LCount = 0) or (LIndex > High(FLastInfo.BarSlots)) then
    begin
      Continue;
    end;

    var LIsAcross := LTrace.Orientation = cpoHorizontal;
    var LXf := BuildXform(FLastInfo.DomainX(LTrace.HAxis = chaTop),
      FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
    var LYf := BuildXform(FLastInfo.DomainY(LTrace.VAxis = cvaRight),
      FLastInfo.PlotRect.Bottom, FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom);
    var LPlaces := if LIsAcross then LTrace.Y else LTrace.X;
    var LSpacing := MinAdjacentSpacing(LPlaces, LCount);
    var LBand: Single := if LIsAcross then Abs(LYf.Apply(LSpacing) - LYf.Apply(0)) else Abs(LXf.Apply(LSpacing) - LXf.Apply(0));
    if IsNan(LBand) or (LBand <= 0) then
    begin
      Continue;
    end;

    var LSlots := Max(1, FLastInfo.BarSlotCounts[LIndex]);
    var LGroup := LBand * EnsureRange(LTrace.Bar.WidthRatio, 0.01, 1);
    var LHalf: Single := Max(1, if LSlots = 1 then LGroup * 0.5 else LGroup / LSlots * 0.46);
    var LOffset: Single := (FLastInfo.BarSlots[LIndex] - (LSlots - 1) / 2) * (LGroup / LSlots);
    for var I := 0 to LCount - 1 do
    begin
      if IsNan(LTrace.X[I]) or IsNan(LTrace.Y[I]) then
      begin
        Continue;
      end;

      var LBase := if Length(LTrace.Base) >= LCount then LTrace.Base[I] else 0.0;
      var LIsIn: Boolean;
      if LIsAcross then
      begin
        var LAt := LYf.Apply(LTrace.Y[I]) + LOffset;
        var LFrom := LXf.Apply(LBase);
        var LTo := LXf.Apply(LBase + LTrace.X[I]);
        LIsIn := (Abs(AY - LAt) <= LHalf) and (AX >= Min(LFrom, LTo) - 1) and (AX <= Max(LFrom, LTo) + 1);
      end
      else
      begin
        var LAt := LXf.Apply(LTrace.X[I]) + LOffset;
        var LFrom := LYf.Apply(LBase);
        var LTo := LYf.Apply(LBase + LTrace.Y[I]);
        LIsIn := (Abs(AX - LAt) <= LHalf) and (AY >= Min(LFrom, LTo) - 1) and (AY <= Max(LFrom, LTo) + 1);
      end;

      if LIsIn then
      begin
        APoint := I;
        Exit(LTrace);
      end;
    end;
  end;
end;

function TChart.TraceAt(AX, AY: Integer; out APoint: Integer): TChartTrace;
begin
  Result := nil;
  APoint := -1;
  if (FFigure = nil) or not FLastInfo.Valid then
  begin
    Exit;
  end;

  var LX := DeviceToLogical(AX);
  var LY := DeviceToLogical(AY);
  if not FLastInfo.PlotRect.Contains(TPointF.Create(LX, LY)) then
  begin
    Exit;
  end;

  // 막대는 몸통이 먼저다: 옆 막대의 꼭대기가 가깝다고 그쪽이 잡히면 안 된다
  Result := BarAt(LX, LY, APoint);
  if Result <> nil then
  begin
    Exit;
  end;

  // 점과 선은 툴팁과 같은 판정이다
  UpdateHover(LX, LY);
  if (FHoverTrace <> nil) and not FFigure.Layout.AxisPointer then
  begin
    APoint := FHoverIdx;
    Exit(FHoverTrace);
  end;

  if (FEmphasisIdx >= 0) and (FEmphasisIdx < FFigure.Data.Count) then
  begin
    Result := FFigure.Data[FEmphasisIdx];
    if FHoverTrace = Result then
    begin
      APoint := FHoverIdx;
    end;
  end;
end;

procedure TChart.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPanning := False;
  FSlideMode := 0;
  if FDragIdx >= 0 then
  begin
    FDragIdx := -1;
    FDragTrace := nil;
    DoViewChanged;
  end;

  // 끌지 않고 뗀 것만 누른 것으로 친다. 끌기 상태를 다 접은 뒤에 알린다 — 받는 쪽이 메시지를 돌리면
  // (창을 띄우거나 목록을 다시 짓는다) 그 사이의 마우스 움직임이 팬으로 읽힌다.
  if FInteractive and (AButton = mbLeft) and Assigned(FOnPartClick) and (FFigure <> nil) and
    not FFigure.Layout.DrawMode and (Abs(AX - FPressAt.X) <= 4) and (Abs(AY - FPressAt.Y) <= 4) then
  begin
    var LPoint: Integer;
    var LTrace: TChartTrace;
    var LPart := PartAt(AX, AY, LTrace, LPoint);
    if LPart <> chpNone then
    begin
      FOnPartClick(Self, LPart, LTrace, LPoint);
    end;
  end;
end;

// 커서가 컨트롤을 벗어나면 호버/강조 상태를 해제해 흐림·툴팁 잔상이 남지 않게 한다.
procedure TChart.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if (FHoverTrace <> nil) or (FEmphasisIdx >= 0) then
  begin
    FHoverTrace := nil;
    FHoverIdx := -1;
    FEmphasisIdx := -1;
    Invalidate;
  end;
end;

procedure TChart.DblClick;
begin
  inherited;
  if not FInteractive then
  begin
    Exit;
  end;

  // 그리기 모드면 더블클릭으로 해제, 아니면 뷰 리셋.
  if (FFigure <> nil) and FFigure.Layout.DrawMode then
  begin
    { 주의: VCL 은 더블클릭의 첫 클릭을 보통 MouseDown 으로 먼저 보낸다 — 그때 더한 점은 해제 동작의 일부라 걷어 낸다. }
    if (FDrawLastTrace <> nil) and (FFigure.Data.IndexOf(FDrawLastTrace) >= 0)
      and (GetTickCount64 - FDrawLastTick <= GetDoubleClickTime)
      and (Length(FDrawLastTrace.X) > 0) and (Length(FDrawLastTrace.X) = Length(FDrawLastTrace.Y)) then
    begin
      FDrawLastTrace.X := Copy(FDrawLastTrace.X, 0, Length(FDrawLastTrace.X) - 1);
      FDrawLastTrace.Y := Copy(FDrawLastTrace.Y, 0, Length(FDrawLastTrace.Y) - 1);
    end;

    FDrawLastTrace := nil;
    FFigure.Layout.DrawMode := False;
    Invalidate;
  end
  else
  begin
    ResetView;
  end;
end;

procedure TChart.ResetView;
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  FFigure.Layout.XAxis.AutoRange := True;
  FFigure.Layout.YAxis.AutoRange := True;
  // 보조축(상단 X / 우측 Y)도 함께 autorange 로 리셋 — 멀티축 동기화.
  FFigure.Layout.XAxisTop.AutoRange := True;
  FFigure.Layout.YAxisRight.AutoRange := True;
  Invalidate;
end;

procedure TChart.DoViewChanged;
begin
  if Assigned(FOnViewChanged) then
  begin
    FOnViewChanged(Self);
  end;
end;

function TChart.CategoryCountX: Integer;
begin
  Result := 0;
  if (FFigure <> nil) and (FFigure.Layout.XAxis.AxisType = cpatCategory) then
  begin
    Result := Length(FFigure.Layout.XAxis.Categories);
  end;
end;

procedure TChart.SetViewRangeX(AMin, AMax: Double);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  // 범주 축이면 데이터 도메인 [-0.5, N-0.5] 으로 클램프(폭 유지). ApplyRangeX 가 처리.
  ApplyRangeX(MakeChartRange(AMin, AMax));
  Invalidate;
end;

procedure TChart.SetViewAutoX;
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  FFigure.Layout.XAxis.AutoRange := True;
  Invalidate;
end;

function TChart.ViewRangeX: TChartRange;
begin
  if (FFigure <> nil) and (not FFigure.Layout.XAxis.AutoRange) then
  begin
    Result := MakeChartRange(FFigure.Layout.XAxis.RangeMin, FFigure.Layout.XAxis.RangeMax);
  end
  else
  begin
    Result := MakeChartRange(FLastInfo.XMin, FLastInfo.XMax);
  end;
end;

// 모니터 간 이동 등 DPI 변경 — 오프스크린을 새 PPI 로 재생성해 선명 스케일 유지(PerMonitorV2).
// 렌더 수치는 전부 96DPI 논리값이라 자체 메트릭 재계산은 없다(타겟 DPI 가 배율 담당).
procedure TChart.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  if isDpiChange then
  begin
    DropSurface;   // 다음에 그릴 때 CurrentPPI 로 다시 만든다
    Invalidate;
  end;
end;

procedure TChart.Resize;
begin
  inherited;
  Invalidate;
end;

procedure TChart.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  // 전면을 D2D 가 다시 그리므로 GDI 배경 지우기 생략 — 깜빡임 방지
  AMessage.Result := 1;
end;
{$ENDREGION}

{$REGION 'TChart (보기·복사)'}
function TChart.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwZoomReset, vwZoomFit];
end;

procedure TChart.ExecuteView(ACommand: TViewCommand);
begin
  if ACommand in [vwZoomReset, vwZoomFit] then
  begin
    ResetView;
  end;
end;

function TChart.CanCut: Boolean;
begin
  Result := False;
end;

function TChart.CanCopy: Boolean;
begin
  Result := True;
end;

function TChart.CanPaste: Boolean;
begin
  Result := False;
end;

function TChart.CanDelete: Boolean;
begin
  Result := False;
end;

function TChart.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TChart.EditCut;
begin
end;

procedure TChart.EditCopy;
begin
  CopyToClipboard;
end;

procedure TChart.EditPaste;
begin
end;

procedure TChart.EditDelete;
begin
end;

procedure TChart.EditSelectAll;
begin
end;
{$ENDREGION}

{$REGION 'TChart (IExportTarget)'}
function TChart.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exPng, exSvg];
end;

procedure TChart.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exPng:
      SaveToPng(AFileName);
    exSvg:
      SaveToSvg(AFileName);
  end;
end;
{$ENDREGION}

initialization
  { found by its class name in a form file (GetClass), as every component: see Vcl.Labels }
  RegisterClasses([TChart]);

end.
