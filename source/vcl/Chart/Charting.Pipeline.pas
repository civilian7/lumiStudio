/// <summary>Rendering pipeline: orchestrates Prepare(autorange) → Scale → Render (Phase 1 minimum).
/// Trace renderers are registered in the registry as IChartTraceRenderer: extended without modifying the
/// core.</summary>
unit Charting.Pipeline;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Charting.Types,
  Charting.Scale,
  Charting.Trace,
  Charting.Figure,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Hook for computing the axis domain of a custom trace: evaluates the renderItem data (including preamble
  /// generation) and returns the x/y domain. The platform does not set it (it does not run the JavaScript of custom
  /// series). Autorange uses it to reflect the real value range of custom traces in the axes. False = cannot be
  /// computed (polar and so on).</summary>
  TChartCustomDomainProc = function(const ATrace: TChartTrace;
    out AMinX, AMaxX, AMinY, AMaxY: Double): Boolean;

var
  /// <summary>Custom domain computation hook. If nil (no engine loaded), the custom axis is a placeholder.</summary>
  GCustomDomainProc: TChartCustomDomainProc = nil;

type
  /// <summary>One text to write above the traces. Y is the top of the text.</summary>
  TChartTopText = record
    Text: string;
    X: Single;
    Y: Single;
    Color: TChartColor;
    Align: TChartTextAlign;
    FontSize: Single;
  end;

  /// <summary>Pipeline output: the context a trace renderer receives.
  /// The scale objects are created and freed by the pipeline (RenderPlot), and the context only holds references:
  /// a renderer must not free a scale or keep it after rendering.</summary>
  TChartRenderContext = class
  private
    FTopTexts: TArray<TChartTopText>;
    FXCategories: TArray<string>;
    FYCategories: TArray<string>;
    FAnimPhase: Single;
    FBarGroupCount: Integer;
    FBarGroupIndex: Integer;
    FLabelColor: TChartColor;
    FFontName: string;
    FRevealFrac: Single;
    FPlotRect: TRectF;
    FBaseRect: TRectF;
    FXScale: TChartScale;
    FXScaleTop: TChartScale;
    FXTicks: TArray<TChartTick>;
    FXTicksTop: TArray<TChartTick>;
    FYScale: TChartScale;
    FYScaleRight: TChartScale;
    FYTicks: TArray<TChartTick>;
    FYTicksRight: TArray<TChartTick>;
  public
    /// <summary>Animation phase cycling 0..1 (effectScatter and so on). 0 in static rendering.</summary>
    property AnimPhase: Single read FAnimPhase write FAnimPhase;
    /// <summary>Line/area drawing progress 0..1 (left-to-right reveal). 1 = fully drawn (default).</summary>
    property RevealFrac: Single read FRevealFrac write FRevealFrac;
    /// <summary>Grouped bars: number of places that stand side by side in one category (1 = no grouping). Stacked bars
/// take one place per stack.</summary>
    property BarGroupCount: Integer read FBarGroupCount write FBarGroupCount;
    /// <summary>Grouped bars: slot index of the current trace (0..BarGroupCount-1).</summary>
    property BarGroupIndex: Integer read FBarGroupIndex write FBarGroupIndex;
    /// <summary>Label text color (layout LabelColor). For text inside a trace such as pie slice labels.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>Label font family inside a trace (injected layout LabelFontName). Renderers use it instead of
/// hard-coding.</summary>
    property FontName: string read FFontName write FFontName;
    /// <summary>Plot area rectangle (pixels).</summary>
    property PlotRect: TRectF read FPlotRect write FPlotRect;
    /// <summary>Rectangle (pixels) this plot occupies together with its axes and title.</summary>
    property BaseRect: TRectF read FBaseRect write FBaseRect;
    /// <summary>Horizontal scale for the current trace (swapped in the render loop to match the trace's axis).</summary>
    property XScale: TChartScale read FXScale write FXScale;
    /// <summary>Horizontal axis tick list.</summary>
    property XTicks: TArray<TChartTick> read FXTicks write FXTicks;
    /// <summary>Vertical scale for the current trace.</summary>
    property YScale: TChartScale read FYScale write FYScale;
    /// <summary>Vertical axis tick list.</summary>
    property YTicks: TArray<TChartTick> read FYTicks write FYTicks;
    /// <summary>Top secondary axis scale/ticks (nil if unused).</summary>
    property XScaleTop: TChartScale read FXScaleTop write FXScaleTop;
    /// <summary>Top secondary axis tick list.</summary>
    property XTicksTop: TArray<TChartTick> read FXTicksTop write FXTicksTop;
    /// <summary>Right secondary axis scale/ticks (nil if unused).</summary>
    property YScaleRight: TChartScale read FYScaleRight write FYScaleRight;
    /// <summary>Right secondary axis tick list.</summary>
    property YTicksRight: TArray<TChartTick> read FYTicksRight write FYTicksRight;
    /// <summary>The category names if the X axis is a category axis, otherwise nil.</summary>
    property XCategories: TArray<string> read FXCategories write FXCategories;
    /// <summary>The category names if the Y axis is a category axis, otherwise nil.</summary>
    property YCategories: TArray<string> read FYCategories write FYCategories;

    /// <summary>Takes text to be written on top after all traces are drawn: later traces do not cover it, and it is not
    /// cut off by the plot.</summary>
    procedure AddTopText(const AText: TChartTopText);
    /// <summary>The texts taken.</summary>
    property TopTexts: TArray<TChartTopText> read FTopTexts;
  end;

  /// <summary>Trace renderer contract: one per type, registered in the registry.</summary>
  IChartTraceRenderer = interface
    ['{F3A9C7E1-52D4-4B68-8E0A-9C1F6D283B45}']
    /// <summary>Renders to the canvas after the scales are fixed.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

  /// <summary>Axis, legend and animation behavior of a trace type: declared together when the renderer is registered.
  /// The pipeline, legend and chart query these traits instead of hard-coding type strings
  /// (the contract by which a new renderer declares axis behavior without modifying the core).</summary>
  TChartTraceTrait = (
    /// <summary>Non-cartesian (pie/gauge/hierarchy/network/map): x/y values do not contribute to autorange.</summary>
    cptNonCartesian,
    /// <summary>Bar type: the value axis includes the 0 baseline, the position axis gets half-width padding, and if
/// vertical and not stacked a group slot is assigned.</summary>
    cptBarLike,
    /// <summary>The Z grid (rows×columns) is the coordinate domain (heatmap/contour): with X/Y, the axis range is widened
    /// by those coordinates, otherwise by indexes. The range is that of the grid points ([C0, C(N-1)]), and if
    /// cptGridCells is declared too, up to the outer edges of the cells.</summary>
    cptGridDomain,
    /// <summary>The grid of cptGridDomain is the cells it paints (heatmap): X/Y are cell centers (as many as there are
    /// cells) or boundaries (one more). The axis range includes half a cell of the outer cells.</summary>
    cptGridCells,
    /// <summary>The High/Low arrays contribute to the value (Y) axis domain (candlestick/ohlc/equivolume).</summary>
    cptHighLowDomain,
    /// <summary>The position axis X[i]±0.6 band + the value axis Z group values contribute to the domain
/// (box/violin/beeswarm).</summary>
    cptBandDomain,
    /// <summary>Y is an increment (waterfall): the value axis domain is not the increments but the start and end of the
/// running totals where the bars sit.</summary>
    cptCumulativeDomain,
    /// <summary>Base is the absolute position of the bottom of the band (area): without it, Y is taken as the length
/// stacked on Base (stacked bars).</summary>
    cptAbsoluteBase,
    /// <summary>If X/Y are empty, the domain is computed by the engine hook (GCustomDomainProc) (custom).</summary>
    cptCustomDomain,
    /// <summary>Legend swatch color = Fill.Color (bar/area types). Without it, the Marker/Line color depending on
/// Mode.</summary>
    cptFilledSwatch,
    /// <summary>Expands the legend per item (Headers) rather than per trace (pie/funnel slices).</summary>
    cptItemLegend,
    /// <summary>Needs a cyclic animation timer (effectscatter).</summary>
    cptCycleAnimation
  );
  /// <summary>Set of traits.</summary>
  TChartTraceTraits = set of TChartTraceTrait;

  /// <summary>TraceType string → renderer/trait mapping. Trace units self-register in initialization.</summary>
  TChartTraceRegistry = class
  strict private
    class var GRenderers: TDictionary<string, IChartTraceRenderer>;
    class var GTraits: TDictionary<string, TChartTraceTraits>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Renderer of the type. nil for an unregistered type.</summary>
    class function  Find(const ATraceType: string): IChartTraceRenderer;
    /// <summary>Whether the type declared the trait. False for an unregistered type (treated as default
/// cartesian).</summary>
    class function  HasTrait(const ATraceType: string; ATrait: TChartTraceTrait): Boolean;
    /// <summary>Registers a renderer and traits for a type. Registering the same type again replaces the renderer.
    /// Warning: if ATraits is omitted (or []), the already registered traits remain. To clear them, pass a new set
    /// explicitly.</summary>
    class procedure RegisterRenderer(const ATraceType: string; const ARenderer: IChartTraceRenderer;
      ATraits: TChartTraceTraits = []);
    /// <summary>Removes all renderers in AModule (a package). The registry is in this package, so other packages that
    /// registered renderers leave them behind after they are unloaded.</summary>
    class procedure UnregisterModule(AModule: HMODULE);
    /// <summary>Trait set of the type. [] for an unregistered type.</summary>
    class function  TraitsOf(const ATraceType: string): TChartTraceTraits;
    /// <summary>Reports an unregistered type with ChartWarn: once per type (so that it does not repeat every render
    /// frame). Makes visible that a trace silently disappears when a series unit is missing from uses.</summary>
    class procedure WarnUnregistered(const ATraceType: string);
  end;

  /// <summary>One axis domain: the result of choosing between TChartPlotInfo's primary and secondary axis (parameters
/// of the pixel↔domain transform).</summary>
  TChartAxisDomain = record
    Min: Double;
    Max: Double;
    AxisType: TChartAxisType;
  end;

  /// <summary>Place of one drawn legend item: used to pick a series by clicking.</summary>
  TChartLegendSpot = record
    Rect: TRectF;
    /// <summary>Data index of the trace the item refers to.</summary>
    TraceIndex: Integer;
    /// <summary>Number of the slice if a slice is the item, as in pie or funnel; -1 if a trace is the item.</summary>
    ItemIndex: Integer;
  end;

  /// <summary>Plot area and fixed ranges after rendering: used for the pixel↔domain transform of interaction.
  /// Includes the axis types (log interpolation) and the secondary axis (top X/right Y) domains, so that hover and
  /// zoom anchors use the same mapping as rendering on dual and log axes too.</summary>
  TChartPlotInfo = record
    PlotRect: TRectF;
    XMin: Double;
    XMax: Double;
    YMin: Double;
    YMax: Double;
    Valid: Boolean;
    // axis type: cpatLog needs log10 interpolation in the pixel↔domain transform (linear interpolation gets positions wrong)
    XAxisType: TChartAxisType;
    YAxisType: TChartAxisType;
    // Inverse Y axis (minimum at the top): DomainY returns Min/Max swapped, so the pixel↔domain transform has the same direction as rendering
    YInverse: Boolean;
    YRightInverse: Boolean;
    // secondary axis domain: for hit testing traces assigned to a secondary axis (HAxis=chaTop/VAxis=cvaRight)
    HasXTop: Boolean;
    XTopMin: Double;
    XTopMax: Double;
    XTopAxisType: TChartAxisType;
    HasYRight: Boolean;
    YRightMin: Double;
    YRightMax: Double;
    YRightAxisType: TChartAxisType;
    // dataZoom slider geometry: used by TChart for drag hit testing.
    HasSlider: Boolean;
    SliderRect: TRectF;
    SliderWinL: Single;   // pixel X of the left side of the selection window
    SliderWinR: Single;   // pixel X of the right side of the selection window
    // where bars stand (per Data index of the trace): for hit testing bar bodies. Values of non-bar traces are meaningless.
    BarSlots: TArray<Integer>;
    BarSlotCounts: TArray<Integer>;
    // drawn legend items. Empty if there is no legend.
    Legend: TArray<TChartLegendSpot>;
    // where the title and subtitle text is placed. An empty rectangle if none.
    TitleRect: TRectF;
    SubtitleRect: TRectF;

    /// <summary>Chooses the X axis domain: the top axis if ATopAxis=True and there is a secondary axis, otherwise the
    /// primary axis. Fixes the primary/secondary fallback rule in one place (avoids copy-paste at call sites).</summary>
    function DomainX(ATopAxis: Boolean): TChartAxisDomain;
    /// <summary>Chooses the Y axis domain: the right axis if ARightAxis=True and there is a secondary axis, otherwise the
/// primary axis.</summary>
    /// <remarks>Warning: on an Inverse axis <c>Min</c> is the domain maximum and <c>Max</c> the minimum: the result is
    ///   "value at the bottom of the plot → value at the top", so using bottom→top linear interpolation as it is gives
    ///   the same position as rendering. Sort it when using it as a range.</remarks>
    function DomainY(ARightAxis: Boolean): TChartAxisDomain;
  end;

  /// <summary>Entry point for rendering a figure to a canvas.</summary>
  TChartPipeline = class
  public
    /// <summary>
    ///   Renders a figure onto a (AWidth×AHeight) surface. The caller wraps it in BeginDraw/EndDraw.
    ///   AutoRange axes are computed from the data range and written back into the axis spec.
    ///   The return value is the plot area and the fixed X/Y ranges (for interaction).
    /// </summary>
    /// <param name="AEmphasisIndex">Data index of the trace to emphasize on hover (-1=none).
    ///   When given, that trace is drawn with a thick line and the others are dimmed with lower alpha (ECharts
    ///   focus:'series').</param>
    class function Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      AWidth, AHeight: Single; AAnimPhase: Single = 0;
      AEmphasisIndex: Integer = -1; AReveal: Single = 1.0): TChartPlotInfo;
    /// <summary>Draws one plot inside ABase. Does not clear the background and draws no title or legend.</summary>
    class function RenderAt(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF): TChartPlotInfo;
    /// <summary>Where RenderAt would place the plot and the axis ranges. Draws nothing.</summary>
    class function MeasureAt(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF): TChartPlotInfo;
  strict private
    /// <summary>Renders a single plot inside the ABase rectangle (pixels). Called for each subplot in a multi-grid.
    /// AClearBg = clear the background (first call only), ADrawDecor = draw title/legend (a multi-grid draws them
    /// separately, globally).</summary>
    class function RenderPlot(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      const ABase: TRectF; AClearBg, ADrawDecor: Boolean;
      AAnimPhase: Single; AEmphasisIndex: Integer; AReveal: Single; AMeasureOnly: Boolean = False): TChartPlotInfo;
    /// <summary>Multi-grid: renders each of the SubPlots into a vertical band + global title/legend.</summary>
    class function RenderMultiGrid(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      AWidth, AHeight: Single; AAnimPhase: Single): TChartPlotInfo;
  end;

implementation

{$REGION 'uses'}
uses
  Charting.TimeScale,
  Charting.Color,
  Charting.Stats,
  Charting.Traces.Common,  // IsFinite — 유한값 판정은 한 곳에 둔다(render·traces 공용)
  Charting.Axis,    // 인터페이스 순환 회피 — Charting.Axis 가 본 유닛의 타입을 interface 에서 사용
  Charting.Legend,
  Charting.Marks,
  Charting.Decor;
{$ENDREGION}

// 축의 틱: 정해 준 것(Ticks) 가운데 도메인 안의 것, 없으면 scale 이 고른 것
function TicksOf(AAxis: TChartAxisSpec; AScale: TChartScale; ATarget: Integer): TArray<TChartTick>;
begin
  if AAxis.Ticks = nil then
  begin
    Exit(AScale.Ticks(ATarget));
  end;

  Result := nil;
  for var LTick in AAxis.Ticks do
  begin
    if (LTick.Value >= AScale.DomainMin) and (LTick.Value <= AScale.DomainMax) then
    begin
      Result := Result + [LTick];
    end;
  end;
end;

// 숫자(선형) 축 틱 라벨 포맷. 모든 주틱에 같은 포맷을 일관 적용한다:
//  - 명시 포맷(TickFormat)이 있으면 그대로.
//  - 없으면 단위 적용 후 값에 소수부가 있으면 '#,##0.00', 정수면 '#,##0' (라벨 혼용 방지).
//  - cptuAuto 단위는 축 전체 최댓값으로 한 번만 정해 모든 틱에 동일 적용(900K/1M 혼용 방지).
procedure ApplyTickFormat(var ATicks: TArray<TChartTick>; AAxis: TChartAxisSpec);
begin
  // 직접 정한 틱은 글도 정한 것이다
  if (AAxis.AxisType <> cpatLinear) or (AAxis.Ticks <> nil) then
  begin
    Exit;
  end;

  // 1) 단위(자동이면 구체 단위로 확정)
  var LUnit := AAxis.TickUnit;
  if LUnit = cptuAuto then
  begin
    var LMax := 0.0;
    for var I := 0 to High(ATicks) do
    begin
      if (not ATicks[I].IsMinor) and (Abs(ATicks[I].Value) > LMax) then
      begin
        LMax := Abs(ATicks[I].Value);
      end;
    end;

    if LMax >= 1.0e9 then
    begin
      LUnit := cptuBillion;
    end
    else
    if LMax >= 1.0e6 then
    begin
      LUnit := cptuMillion;
    end
    else
    if LMax >= 1.0e3 then
    begin
      LUnit := cptuThousand;
    end
    else
    begin
      LUnit := cptuNone;
    end;
  end;

  var LDivisor := 1.0;
  case LUnit of
    cptuThousand:
      LDivisor := 1.0e3;
    cptuMillion:
      LDivisor := 1.0e6;
    cptuBillion:
      LDivisor := 1.0e9;
  end;

  // 2) 마스크 — 명시 없으면 소수 여부로 일관 결정(단위 적용 후 값 기준)
  var LMask := AAxis.TickFormat;
  if LMask = '' then
  begin
    var LFractional := False;
    for var I := 0 to High(ATicks) do
    begin
      if not ATicks[I].IsMinor then
      begin
        // 주의: Round 는 Int64 범위(약 9.2e18) 밖에서 예외 없이 Int64 최솟값을 낸다 — 그러면 아주 큰 정수 틱이
        //   「소수 있음」으로 판정돼 라벨에 .00 이 붙는다. 그 크기는 이미 정수다.
        var LScaled := ATicks[I].Value / LDivisor;
        if (Abs(LScaled) < 1.0e15) and (Abs(LScaled - Round(LScaled)) > 1.0e-9) then
        begin
          LFractional := True;
          Break;
        end;
      end;
    end;

    if LFractional then
    begin
      LMask := '#,##0.00';
    end
    else
    begin
      LMask := '#,##0';
    end;
  end;

  // 3) 모든 주틱에 동일 포맷 적용
  for var I := 0 to High(ATicks) do
  begin
    if not ATicks[I].IsMinor then
    begin
      ATicks[I].Text := FormatAxisValue(ATicks[I].Value, LMask, LUnit);
    end;
  end;
end;

procedure TChartRenderContext.AddTopText(const AText: TChartTopText);
begin
  FTopTexts := FTopTexts + [AText];
end;

// 값 라벨용 정수 표기. 주의: IntToStr(Round(x)) 는 2.5 를 2 로 적고, NaN·무한대·Int64 밖에서 예외 없이 Int64 최솟값
// (-9223372036854775808)을 라벨로 낸다 — 결측은 빈 글, 큰 값은 지수 표기로 적는다.
function FormatRounded(AValue: Double): string;
begin
  if IsNan(AValue) or IsInfinite(AValue) then
  begin
    Exit('');
  end;

  if Abs(AValue) < 1.0e15 then
  begin
    Exit(FormatFloat('0', AValue));
  end;

  Result := FormatFloat('0.###E+0', AValue);
end;

// 축 타입에 맞는 스케일 생성 (category 는 trace 라벨이 필요해 Phase 1 파이프라인 미지원 → linear)
function CreateScaleFor(AAxisType: TChartAxisType): TChartScale;
begin
  case AAxisType of
    cpatLog:
      begin
        Result := TChartLogScale.Create;
      end;

    cpatDate:
      begin
        Result := TChartDateScale.Create;
      end;

    cpatCategory:
      begin
        Result := TChartCategoryScale.Create;
      end;

  else
    begin
      Result := TChartLinearScale.Create;
    end;
  end;
end;

{$REGION 'TChartPlotInfo'}
function TChartPlotInfo.DomainX(ATopAxis: Boolean): TChartAxisDomain;
begin
  if ATopAxis and HasXTop then
  begin
    Result.Min := XTopMin;
    Result.Max := XTopMax;
    Result.AxisType := XTopAxisType;
  end
  else
  begin
    Result.Min := XMin;
    Result.Max := XMax;
    Result.AxisType := XAxisType;
  end;
end;

function TChartPlotInfo.DomainY(ARightAxis: Boolean): TChartAxisDomain;
begin
  var LInverse: Boolean;
  if ARightAxis and HasYRight then
  begin
    Result.Min := YRightMin;
    Result.Max := YRightMax;
    Result.AxisType := YRightAxisType;
    LInverse := YRightInverse;
  end
  else
  begin
    Result.Min := YMin;
    Result.Max := YMax;
    Result.AxisType := YAxisType;
    LInverse := YInverse;
  end;

  if LInverse then
  begin
    var LTmp := Result.Min;
    Result.Min := Result.Max;
    Result.Max := LTmp;
  end;
end;
{$ENDREGION}

{$REGION 'TChartTraceRegistry'}
class constructor TChartTraceRegistry.Create;
begin
  GRenderers := TDictionary<string, IChartTraceRenderer>.Create;
  GTraits := TDictionary<string, TChartTraceTraits>.Create;
end;

class destructor TChartTraceRegistry.Destroy;
begin
  FreeAndNil(GTraits);
  FreeAndNil(GRenderers);
end;

class function TChartTraceRegistry.Find(const ATraceType: string): IChartTraceRenderer;
begin
  if not GRenderers.TryGetValue(ATraceType, Result) then
  begin
    Result := nil;
  end;
end;

class function TChartTraceRegistry.HasTrait(const ATraceType: string;
  ATrait: TChartTraceTrait): Boolean;
begin
  Result := ATrait in TraitsOf(ATraceType);
end;

class procedure TChartTraceRegistry.RegisterRenderer(const ATraceType: string;
  const ARenderer: IChartTraceRenderer; ATraits: TChartTraceTraits);
begin
  GRenderers.AddOrSetValue(ATraceType, ARenderer);
  // 재등록(렌더러 교체) 시 trait 인자를 생략하면 기존 trait 를 유지한다 —
  // 기본값 [] 가 기존 축/범례 동작(cptBarLike 등)을 조용히 지우는 footgun 방지.
  // trait 를 실제로 비우려면 교체 렌더러 등록 시 명시적으로 전달할 새 집합을 설계하라.
  if (ATraits <> []) or (not GTraits.ContainsKey(ATraceType)) then
  begin
    GTraits.AddOrSetValue(ATraceType, ATraits);
  end;
end;

class procedure TChartTraceRegistry.UnregisterModule(AModule: HMODULE);
begin
  for var LType in GRenderers.Keys.ToArray do
  begin
    if FindClassHInstance((GRenderers[LType] as TObject).ClassType) = AModule then
    begin
      GRenderers.Remove(LType);
      GTraits.Remove(LType);
    end;
  end;
end;

class function TChartTraceRegistry.TraitsOf(const ATraceType: string): TChartTraceTraits;
begin
  if not GTraits.TryGetValue(ATraceType, Result) then
  begin
    Result := [];
  end;
end;

class procedure TChartTraceRegistry.WarnUnregistered(const ATraceType: string);
begin
  ChartWarnOnce('renderer2d:' + ATraceType,
    Format('렌더러 미등록 트레이스 타입 ''%s'' — 트레이스가 그려지지 않습니다(시리즈 유닛 uses 누락 여부 확인)', [ATraceType]));
end;
{$ENDREGION}

{$REGION 'TChartPipeline'}
// 트레이스가 (AUseX, ASecondary)로 지정된 축에 속하는지
function TraceOnAxis(ATrace: TChartTrace; AUseX, ASecondary: Boolean): Boolean;
begin
  // 비-cartesian(파이/게이지/레이더/계층/네트워크/지도)은 x/y 값축에 기여하지 않는다
  // — 이들의 값이 autorange 에 섞여 축이 부풀고 막대/선이 눌리는 것을 방지.
  // 판정은 렌더러가 등록 시 선언한 trait(cptNonCartesian)로 — 타입 문자열 하드코딩 금지.
  if TChartTraceRegistry.HasTrait(ATrace.TraceType, cptNonCartesian) then
  begin
    Result := False;
    Exit;
  end;

  if AUseX then
  begin
    Result := (ATrace.HAxis = chaTop) = ASecondary;
  end
  else
  begin
    Result := (ATrace.VAxis = cvaRight) = ASecondary;
  end;
end;

// AutoRange 축의 range 를 데이터 min/max + Nice 로 계산해 axis spec 에 되써넣는다 (AutoRange 플래그 유지).
// ASecondary=True 면 보조축(상단 X/우측 Y)에 배정된 트레이스만 집계.
procedure ResolveAutoRange(AFigure: TChartFigure; AAxis: TChartAxisSpec; AUseX, ASecondary: Boolean;
  AFilterXMin: Double; AFilterXMax: Double);
begin
  if not AAxis.AutoRange then
  begin
    Exit;
  end;

  var LMin := Infinity;
  var LMax := NegInfinity;
  var LMinPos := Infinity; // 양수 중 최솟값 — 로그 축의 하한 후보
  var LAllInt := True;     // 이 축 데이터가 전부 정수인가(정수 틱 판정)
  var LHadData := False;
  for var LTrace in AFigure.Data do
  begin
    if not LTrace.Visible then
    begin
      Continue;
    end;

    if not TraceOnAxis(LTrace, AUseX, ASecondary) then
    begin
      Continue;
    end;

    var LValues := LTrace.Y;
    if AUseX then
    begin
      LValues := LTrace.X;
    end;

    { Y 자동범위를 보이는 X 구간으로 한정(줌/팬 시 Y 가 가시 데이터에 맞춰짐). }
    var LXFilter := LTrace.X;

    // 누적막대: 이 축이 트레이스의 값축이면 Base 를 더한 상·하단을 범위에 반영
    var LValueAxis := AUseX = (LTrace.Orientation = cpoHorizontal);
    var LHasBase := LValueAxis and (Length(LTrace.Base) >= Length(LValues));
    var LAbsoluteBase := TChartTraceRegistry.HasTrait(LTrace.TraceType, cptAbsoluteBase);
    if LAbsoluteBase and AUseX then
    begin
      LHasBase := False;   // 가로 영역은 Base 를 그리지 않는다
    end;

    // 증분 트레이스: 화면 밖 막대도 누계에는 들어가므로 X 구간으로 거르기 전에 더한다.
    var LCumulative := (not AUseX) and TChartTraceRegistry.HasTrait(LTrace.TraceType, cptCumulativeDomain);
    var LRunning: Double := 0;

    for var I := 0 to High(LValues) do
    begin
      var LStartTotal := LRunning;
      if LCumulative then
      begin
        if (I > High(LXFilter)) or not (IsFinite(LXFilter[I]) and IsFinite(LValues[I])) then
        begin
          Continue;
        end;

        LRunning := LRunning + LValues[I];
      end;

      if (not AUseX) and (I < Length(LXFilter)) then
      begin
        if (LXFilter[I] < AFilterXMin) or (LXFilter[I] > AFilterXMax) then
          Continue;
      end;

      // 주의: 무한대도 결측처럼 버린다 — 하나만 섞여도 도메인이 무한대가 되어 Nice·틱 계산이 깨진다.
      var LValue := LValues[I];
      if not IsFinite(LValue) then
      begin
        Continue;
      end;

      if LCumulative then
      begin
        LMin := Min(LMin, LStartTotal);
        LMax := Max(LMax, LStartTotal);
        if LStartTotal > 0 then
        begin
          LMinPos := Min(LMinPos, LStartTotal);
        end;

        LValue := LRunning;
      end;

      if LHasBase and not IsFinite(LTrace.Base[I]) then
      begin
        Continue;
      end;

      if LHasBase then
      begin
        LMin := Min(LMin, LTrace.Base[I]);
        LMax := Max(LMax, LTrace.Base[I]);
        if LTrace.Base[I] > 0 then
        begin
          LMinPos := Min(LMinPos, LTrace.Base[I]);
        end;

        if not LAbsoluteBase then
        begin
          LValue := LTrace.Base[I] + LValue;
        end;
      end;

      LMin := Min(LMin, LValue);
      LMax := Max(LMax, LValue);
      if LValue > 0 then
      begin
        LMinPos := Min(LMinPos, LValue);
      end;

      LHadData := True;
      if Frac(LValue) <> 0 then
      begin
        LAllInt := False;
      end;
    end;
  end;

  // 타입별 좌표/값축 확장 — X/Y 배열에 없는 데이터(heatmap Z 차원, candle High/Low 등)
  if not ASecondary then
  begin
    for var LTrace in AFigure.Data do
    begin
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LTraits := TChartTraceRegistry.TraitsOf(LTrace.TraceType);
      if cptGridDomain in LTraits then
      begin
        // 렌더러와 같은 함수로 잰다 — 따로 재면 칸이 반 칸 어긋나거나 잘린다.
        var LRows := Length(LTrace.Z);
        var LCols := GridColumns(LTrace.Z);
        if (LRows > 0) and (LCols > 0) then
        begin
          var LLo: Double;
          var LHi: Double;
          if AUseX then
          begin
            GridAxisExtent(LTrace.X, LCols, cptGridCells in LTraits, LLo, LHi);
          end
          else
          begin
            GridAxisExtent(LTrace.Y, LRows, cptGridCells in LTraits, LLo, LHi);
          end;

          LMin := Min(LMin, Min(LLo, LHi));
          LMax := Max(LMax, Max(LLo, LHi));
          LHadData := True;
        end;
      end
      else
      if (not AUseX) and (cptHighLowDomain in LTraits) then
      begin
        for var I := 0 to High(LTrace.Finance.Low) do
        begin
          if IsFinite(LTrace.Finance.Low[I]) then
          begin
            LMin := Min(LMin, LTrace.Finance.Low[I]);
            if LTrace.Finance.Low[I] > 0 then
            begin
              LMinPos := Min(LMinPos, LTrace.Finance.Low[I]);
            end;

            LHadData := True;
          end;
        end;

        for var I := 0 to High(LTrace.Finance.High) do
        begin
          if IsFinite(LTrace.Finance.High[I]) then
          begin
            LMax := Max(LMax, LTrace.Finance.High[I]);
            LHadData := True;
          end;
        end;
      end
      else
      if cptBandDomain in LTraits then
      begin
        // 가로 박스는 값축=X·위치축=Y 로 뒤바뀐다. 이 축이 위치축이면 X[i]±0.6.
        var LBoxHoriz := LTrace.Orientation = cpoHorizontal;
        if AUseX <> LBoxHoriz then
        begin
          for var I := 0 to High(LTrace.X) do
          begin
            if not IsFinite(LTrace.X[I]) then
            begin
              Continue;
            end;

            LMin := Min(LMin, LTrace.X[I] - 0.6);
            LMax := Max(LMax, LTrace.X[I] + 0.6);
            LHadData := True;
          end;
        end
        else
        begin
          for var Gi := 0 to High(LTrace.Z) do
          begin
            for var Vj := 0 to High(LTrace.Z[Gi]) do
            begin
              if IsFinite(LTrace.Z[Gi][Vj]) then
              begin
                LMin := Min(LMin, LTrace.Z[Gi][Vj]);
                LMax := Max(LMax, LTrace.Z[Gi][Vj]);
                if LTrace.Z[Gi][Vj] > 0 then
                begin
                  LMinPos := Min(LMinPos, LTrace.Z[Gi][Vj]);
                end;

                LHadData := True;
              end;
            end;
          end;
        end;
      end
      else
      if (cptCustomDomain in LTraits) and (Length(LTrace.X) = 0)
        and Assigned(GCustomDomainProc) then
      begin
        // custom 트레이스는 renderItem 데이터가 preamble 에서 생성돼 X/Y 가 비어 있다.
        // 엔진 훅으로 실제 x/y 도메인을 계산해 축에 반영(비면 0~1 플레이스홀더가 됨).
        var LcMnX: Double;
        var LcMxX: Double;
        var LcMnY: Double;
        var LcMxY: Double;
        if GCustomDomainProc(LTrace, LcMnX, LcMxX, LcMnY, LcMxY) then
        begin
          if AUseX and (LcMxX > LcMnX) then
          begin
            LMin := Min(LMin, LcMnX);
            LMax := Max(LMax, LcMxX);
            LHadData := True;
          end
          else
          if (not AUseX) and (LcMxY > LcMnY) then
          begin
            LMin := Min(LMin, LcMnY);
            LMax := Max(LMax, LcMxY);
            LHadData := True;
          end;
        end;
      end;
    end;
  end;

  // 정수 데이터면 정수 간격 틱(0.5 간격 라벨이 정수부 반복으로 중복돼 보이는 문제 방지)
  AAxis.IntegerTicks := LHadData and LAllInt;

  if LMin > LMax then
  begin
    // 데이터 없음 — 기본 도메인
    LMin := 0;
    LMax := 1;
  end;

  // 주의: 로그 축은 0 이하를 그리지 못한다 — 도메인 하한이 0 이하면 로그 스케일이 무효가 되어 축·데이터가
  //   통째로 사라진다. 0 이하 값은 결측처럼 빼고, 넓힐 때도 덧셈 대신 곱셈으로 넓힌다.
  var LLog := AAxis.AxisType = cpatLog;
  if LLog then
  begin
    if (LMax <= 0) or IsInfinite(LMinPos) then
    begin
      LMin := 1;
      LMax := 10;
    end
    else
    if LMin <= 0 then
    begin
      LMin := LMinPos;
    end;
  end;

  if LMin = LMax then
  begin
    if LLog then
    begin
      LMin := LMin / Sqrt(10);
      LMax := LMax * Sqrt(10);
    end
    else
    begin
      LMin := LMin - 0.5;
      LMax := LMax + 0.5;
    end;
  end;

  // 막대 값축이면 0 기준선 포함 — 막대는 0 부터 그려지므로 축도 0 을 포함해야 한다.
  var LBarValueAxis := False;
  for var LTrace in AFigure.Data do
  begin
    if LTrace.Visible and TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike)
      and TraceOnAxis(LTrace, AUseX, ASecondary)
      and (AUseX = (LTrace.Orientation = cpoHorizontal)) then
    begin
      LBarValueAxis := True;
      Break;
    end;
  end;

  if LBarValueAxis and not LLog then
  begin
    if LMin > 0 then
    begin
      LMin := 0;
    end;

    if LMax < 0 then
    begin
      LMax := 0;
    end;
  end;

  // linear 만 Nice 경계 확장 — date/log 는 데이터 범위를 그대로 사용(Nice 는 날짜에 부적절)
  if AAxis.AxisType = cpatLinear then
  begin
    // 헤드룸(내부 여백) — 데이터가 plot 상/하단 경계·범례에 닿지 않게 범위를 살짝 넓힌다.
    // 막대 값축은 0 기준선을 유지(아래로는 안 넓힘), 위로만 여백.
    var LSpan := LMax - LMin;
    if LSpan > 0 then
    begin
      LMax := LMax + LSpan * 0.10;
      if (not LBarValueAxis) and (LMin < 0) then
      begin
        LMin := LMin - LSpan * 0.10;
      end;
    end;

    var LScale := TChartLinearScale.Create;
    try
      LScale.SetDomain(LMin, LMax);
      LScale.Nice(5);
      LMin := LScale.DomainMin;
      LMax := LScale.DomainMax;
    finally
      LScale.Free;
    end;
  end;

  // 막대: 이 축이 막대 위치축이면 반폭만큼 패딩 — 첫/마지막 막대가 plot 밖으로 잘리지 않게.
  // (Nice 이후에 적용해 깔끔한 틱은 유지하고 양끝만 살짝 넓힌다.)
  var LBarPad := 0.0;
  for var LTrace in AFigure.Data do
  begin
    if (not LTrace.Visible)
      or (not TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike)) then
    begin
      Continue;
    end;

    if not TraceOnAxis(LTrace, AUseX, ASecondary) then
    begin
      Continue;
    end;

    // 위치축: 세로막대=X, 가로막대=Y
    if AUseX <> (LTrace.Orientation = cpoVertical) then
    begin
      Continue;
    end;

    var LPos := LTrace.X;
    if LTrace.Orientation = cpoHorizontal then
    begin
      LPos := LTrace.Y;
    end;

    if LLog then
    begin
      // 로그 축은 위치 간격도 로그 공간에서 잰다(10 배 간격 = 1).
      var LLogPos: TArray<Double>;
      SetLength(LLogPos, Length(LPos));
      var LN := 0;
      for var LP in LPos do
      begin
        if IsFinite(LP) and (LP > 0) then
        begin
          LLogPos[LN] := Log10(LP);
          Inc(LN);
        end;
      end;

      LBarPad := Max(LBarPad, MinAdjacentSpacing(LLogPos, LN) * 0.5);
    end
    else
    begin
      // 막대 렌더러와 동일: 반폭 = 0.4 × 최소간격. 여기에 약간 여유.
      LBarPad := Max(LBarPad, MinAdjacentSpacing(LPos) * 0.5);
    end;
  end;

  if (LBarPad > 0) and LLog then
  begin
    LMin := LMin / Power(10, LBarPad);
    LMax := LMax * Power(10, LBarPad);
  end
  else
  if LBarPad > 0 then
  begin
    LMin := LMin - LBarPad;
    LMax := LMax + LBarPad;
  end;

  AAxis.RangeMin := LMin;
  AAxis.RangeMax := LMax;
end;

// 한 축이 차지하는 변(margin) 두께 — 라벨 + 바깥틱 + 간격 + 제목.
// AHorizontal(하단/상단)=라벨 높이, 수직(좌/우)=최대 라벨 폭.
function AxisExtent(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
  const ATicks: TArray<TChartTick>; AHorizontal: Boolean): Single;
begin
  var LLabel: Single := 0;
  if AHorizontal then
  begin
    LLabel := TChartAxisRenderer.LabelBandHeight(ACanvas, AAxis, ATicks);
  end
  else
  begin
    LLabel := TChartAxisRenderer.LabelBandWidth(ACanvas, AAxis, ATicks);
  end;

  var LTickLen: Single := 0;
  if AAxis.ShowTicks and not AAxis.TicksInner then
  begin
    LTickLen := AAxis.TickLength;
  end;

  Result := LLabel + 1 + LTickLen + 2 {LABEL_GAP} + 4;

  if AAxis.Title <> '' then
  begin
    ACanvas.SetFont(AAxis.TitleFontName, AAxis.TitleFontSize, AAxis.TitleBold);
    // 회전 제목(좌/우 축은 90/270°)의 실제 가로 footprint 는 '0' 글자 높이보다 크므로
    // 넉넉히 예약해 캔버스 가장자리에서 잘리지 않게 한다(제목 그리기 위치와 정합).
    Result := Result + ACanvas.MeasureText('0').Height + 12;
  end;
end;

{ dataZoom 창(%)을 X 축 범위로 옮긴다. 범주 축은 범주 번호로, 그 밖의 축은 자료의 처음~끝으로 잰다
  (로그 축은 로그 공간). 창의 끝이 0 %·100 % 면 그쪽은 자동 범위의 여백까지 보인다.
  범주가 아닌 축은 AutoRange 일 때만 — 휠·팬이나 SetRange 로 정한 범위는 그대로 둔다. }
function ApplyDataZoom(AFigure: TChartFigure; AAxis: TChartAxisSpec; AStart, AEnd: Double): Boolean;
begin
  if AAxis.AxisType = cpatCategory then
  begin
    var LCount := Length(AAxis.Categories);
    Result := LCount > 1;
    if Result then
    begin
      AAxis.RangeMin := (AStart / 100) * (LCount - 1);
      AAxis.RangeMax := (AEnd / 100) * (LCount - 1);
    end;

    Exit;
  end;

  Result := False;
  if (not AAxis.AutoRange) or not (AStart < AEnd) then
  begin
    Exit;
  end;

  var LLog := AAxis.AxisType = cpatLog;
  var LFirst := Infinity;
  var LLast := NegInfinity;
  for var LTrace in AFigure.Data do
  begin
    if LTrace.Visible and TraceOnAxis(LTrace, True, False) then
    begin
      for var LValue in LTrace.X do
      begin
        if IsFinite(LValue) and ((not LLog) or (LValue > 0)) then
        begin
          LFirst := Min(LFirst, LValue);
          LLast := Max(LLast, LValue);
        end;
      end;
    end;
  end;

  if not (LFirst < LLast) then
  begin
    Exit;
  end;

  ResolveAutoRange(AFigure, AAxis, True, False, NegInfinity, Infinity);
  var LAt := function(APercent: Double): Double
    begin
      Result := if LLog then LFirst * Power(LLast / LFirst, APercent / 100)
        else LFirst + (LLast - LFirst) * APercent / 100;
    end;

  if AStart > 0 then
  begin
    AAxis.RangeMin := LAt(AStart);
  end;

  if AEnd < 100 then
  begin
    AAxis.RangeMax := LAt(AEnd);
  end;

  Result := True;
end;

// dataZoom 슬라이더를 ARect 에 렌더(트랙+미니 프리뷰+선택 창+핸들). AInfo 에 지오메트리 기록.
procedure DrawSlider(const ACanvas: TCanvasBase; const ARect: TRectF;
  ATrace: TChartTrace; AStart, AEnd: Double; var AInfo: TChartPlotInfo);
begin
  ACanvas.FillRect(ARect, Argb($FFF6F6F6));
  ACanvas.StrokeRect(ARect, Argb($FFD8D8D8), 1);

  // 미니 프리뷰 — 트레이스 값 곡선을 채움 영역으로.
  // 주의: 결측(NaN)·무한대는 범위에도 경로에도 넣지 않는다 — Min/Max 가 NaN 을 퍼뜨려 경로 전체가 NaN 좌표가 된다.
  var LMinV := Infinity;
  var LMaxV := NegInfinity;
  if ATrace <> nil then
  begin
    for var LV in ATrace.Y do
    begin
      if IsFinite(LV) then
      begin
        LMinV := Min(LMinV, LV);
        LMaxV := Max(LMaxV, LV);
      end;
    end;
  end;

  if (LMinV <= LMaxV) and (Length(ATrace.Y) > 1) then
  begin
    var LNn := Length(ATrace.Y);
    if LMaxV <= LMinV then
    begin
      LMaxV := LMinV + 1;
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(ARect.Left, ARect.Bottom);
    for var I := 0 to LNn - 1 do
    begin
      if not IsFinite(ATrace.Y[I]) then
      begin
        Continue;
      end;

      var LPx := ARect.Left + (I / (LNn - 1)) * ARect.Width;
      var LPy := ARect.Bottom - ARect.Height * 0.08
        - ((ATrace.Y[I] - LMinV) / (LMaxV - LMinV)) * (ARect.Height * 0.78);
      ACanvas.LineTo(LPx, LPy);
    end;

    ACanvas.LineTo(ARect.Right, ARect.Bottom);
    ACanvas.ClosePath;
    ACanvas.FillPath(Argb($FFDCDCDC));
  end;

  // 선택 창
  var LWL := ARect.Left + (AStart / 100) * ARect.Width;
  var LWR := ARect.Left + (AEnd / 100) * ARect.Width;
  ACanvas.FillRect(TRectF.Create(LWL, ARect.Top, LWR, ARect.Bottom), Argb($334662D9));
  ACanvas.StrokeRect(TRectF.Create(LWL, ARect.Top, LWR, ARect.Bottom), Argb($FF8A9BE0), 1);

  // 좌우 핸들 — 트랙보다 약간 크고 둥근 바 + 그립 라인.
  for var LHx in [LWL, LWR] do
  begin
    var LHRect := TRectF.Create(LHx - 5, ARect.Top - 3, LHx + 5, ARect.Bottom + 3);
    ACanvas.FillRect(LHRect, Argb($FFEDEFF7));
    ACanvas.StrokeRect(LHRect, Argb($FF8A9BE0), 1);
    ACanvas.DrawLine(LHx - 1.5, ARect.Top + 4, LHx - 1.5, ARect.Bottom - 4, Argb($FF8A9BE0), 1);
    ACanvas.DrawLine(LHx + 1.5, ARect.Top + 4, LHx + 1.5, ARect.Bottom - 4, Argb($FF8A9BE0), 1);
  end;

  AInfo.HasSlider := True;
  AInfo.SliderRect := ARect;
  AInfo.SliderWinL := LWL;
  AInfo.SliderWinR := LWR;
end;

class function TChartPipeline.Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  AWidth, AHeight: Single; AAnimPhase: Single;
  AEmphasisIndex: Integer; AReveal: Single): TChartPlotInfo;
begin
  // 피겨-스코프 colorway 오버라이드 — 렌더 동안 범례·per-item 트레이스 색을 커스텀 팔레트로 순환.
  // 렌더 종료(예외 포함) 시 이전 값으로 복원한다.
  var LPrevColorway := GetColorwayOverride;
  if (AFigure <> nil) and (Length(AFigure.Layout.Colorway) > 0) then
  begin
    SetColorwayOverride(AFigure.Layout.Colorway);
  end;

  try
    if (AFigure <> nil) and (AFigure.SubPlots.Count > 0) then
    begin
      Result := RenderMultiGrid(AFigure, ACanvas, AWidth, AHeight, AAnimPhase);
      Exit;
    end;

    Result := RenderPlot(AFigure, ACanvas, TRectF.Create(0, 0, AWidth, AHeight),
      True, True, AAnimPhase, AEmphasisIndex, AReveal);
  finally
    SetColorwayOverride(LPrevColorway);
  end;
end;

// 멀티그리드 — 전역 배경/제목/범례 + 각 서브플롯을 세로 밴드에 렌더.
class function TChartPipeline.RenderMultiGrid(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  AWidth, AHeight: Single; AAnimPhase: Single): TChartPlotInfo;
begin
  Result := Default(TChartPlotInfo);
  var LLayout := AFigure.Layout;

  ACanvas.Clear(LLayout.PaperColor);

  // 제목 밴드 높이(전역 제목은 최상단)
  var LTitleH: Single := 0;
  if LLayout.Title <> '' then
  begin
    LTitleH := 24;
    if LLayout.Subtitle <> '' then
    begin
      LTitleH := LTitleH + 16;
    end;

    LTitleH := LTitleH + 8;
  end;

  // 범례 밴드(하단)
  var LLegendH: Single := 0;
  if LLayout.ShowLegend then
  begin
    LLegendH := 26;
  end;

  // dataZoom 슬라이더 밴드(범례 위)
  var LZoomH: Single := 0;
  if LLayout.ShowDataZoom then
  begin
    LZoomH := 40;
  end;

  // 각 서브플롯을 정규화 밴드(PanelRect01)에 매핑해 렌더. 배경/제목/범례는 그리지 않음.
  var LPlotSpan := AHeight - LTitleH - LLegendH - LZoomH;

  // matrix 스파크라인 표 구조 — 그리드선 + 열 헤더 + 행 라벨 + 코너 + Break 행(셀 뒤에 렌더).
  if LLayout.MatrixMode and (Length(LLayout.MatrixCols) > 0) and (Length(LLayout.MatrixRows) > 0) then
  begin
    var LMC := Length(LLayout.MatrixCols);
    var LMR := Length(LLayout.MatrixRows);
    var LMLabelW := 0.115 * AWidth;
    var LMHeaderH := 0.06 * LPlotSpan;
    var LMGridTop := LTitleH;
    var LMCellW := (AWidth - LMLabelW) / LMC;
    var LMCellH := (LPlotSpan - LMHeaderH) / LMR;
    var LMGrid := Argb($FFE0E0E0);

    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 10);

    // 세로 그리드선(라벨열 경계 + 각 데이터 열 경계)
    for var LGc := 0 to LMC do
    begin
      var LGx := LMLabelW + LGc * LMCellW;
      ACanvas.DrawLine(LGx, LMGridTop, LGx, LMGridTop + LPlotSpan, LMGrid, 1);
    end;

    ACanvas.DrawLine(0, LMGridTop, 0, LMGridTop + LPlotSpan, LMGrid, 1);

    // 가로 그리드선(헤더 밑 + 각 행 경계)
    ACanvas.DrawLine(0, LMGridTop, AWidth, LMGridTop, LMGrid, 1);
    ACanvas.DrawLine(0, LMGridTop + LMHeaderH, AWidth, LMGridTop + LMHeaderH, LMGrid, 1);
    for var LGr := 0 to LMR do
    begin
      var LGy := LMGridTop + LMHeaderH + LGr * LMCellH;
      ACanvas.DrawLine(0, LGy, AWidth, LGy, LMGrid, 1);
    end;

    // 코너 라벨
    if LLayout.MatrixCorner <> '' then
    begin
      ACanvas.DrawText(LLayout.MatrixCorner, LMLabelW * 0.5, LMGridTop + LMHeaderH * 0.5 - 7,
        LLayout.LabelColor, ctaCenter);
    end;

    // 열 헤더(상단)
    for var LHc := 0 to LMC - 1 do
    begin
      var LHx := LMLabelW + LHc * LMCellW + LMCellW * 0.5;
      ACanvas.DrawText(LLayout.MatrixCols[LHc], LHx, LMGridTop + LMHeaderH * 0.5 - 7,
        LLayout.LabelColor, ctaCenter);
    end;

    // 행 라벨(좌측) + Break 행 텍스트
    for var LLr := 0 to LMR - 1 do
    begin
      var LLy := LMGridTop + LMHeaderH + LLr * LMCellH + LMCellH * 0.5 - 7;
      ACanvas.DrawText(LLayout.MatrixRows[LLr], LMLabelW * 0.5, LLy, LLayout.LabelColor, ctaCenter);
      if LLr = LLayout.MatrixBreakRow then
      begin
        ACanvas.DrawText('Break', LMLabelW + (AWidth - LMLabelW) * 0.5, LLy,
          Argb($FF999999), ctaCenter);
      end;
    end;
  end;

  for var LSub in AFigure.SubPlots do
  begin
    // dataZoom 창을 X 범위로 적용(스크롤/줌).
    // 서브플롯 모델의 AutoRange 와 범위는 렌더 후 원복(렌더가 모델을 영구 변경하지 않게).
    var LSaveXAuto := LSub.Layout.XAxis.AutoRange;
    var LSaveXMin := LSub.Layout.XAxis.RangeMin;
    var LSaveXMax := LSub.Layout.XAxis.RangeMax;
    var LZoomApplied := LLayout.ShowDataZoom
      and ApplyDataZoom(LSub, LSub.Layout.XAxis, LLayout.DataZoomStart, LLayout.DataZoomEnd);
    if LZoomApplied then
    begin
      LSub.Layout.XAxis.AutoRange := False;
    end;

    var LR := LSub.PanelRect01;
    var LBase := TRectF.Create(
      LR.Left * AWidth,
      LTitleH + LR.Top * LPlotSpan,
      LR.Right * AWidth,
      LTitleH + LR.Bottom * LPlotSpan);
    try
      RenderPlot(LSub, ACanvas, LBase, False, False, AAnimPhase, -1, 1.0);
    finally
      if LZoomApplied then
      begin
        LSub.Layout.XAxis.AutoRange := LSaveXAuto;
        LSub.Layout.XAxis.RangeMin := LSaveXMin;
        LSub.Layout.XAxis.RangeMax := LSaveXMax;
      end;
    end;

    // 셀 제목 — 서브플롯 상단 중앙(RenderPlot 이 제목 밴드를 확보함).
    if LSub.Layout.Title <> '' then
    begin
      ACanvas.SetFont(LLayout.XAxis.LabelFontName, 9);
      ACanvas.DrawText(LSub.Layout.Title, (LBase.Left + LBase.Right) / 2, LBase.Top + 2,
        LLayout.LabelColor, ctaCenter);
    end;
  end;

  // matrix 셀별 y 최대/최소 라벨 — 각 셀 좌상단(max)·좌하단(min)에 표시(sparkline y 범위).
  if LLayout.MatrixMode then
  begin
    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 8);
    var LMLbl := Argb($FF888888);
    for var LSub in AFigure.SubPlots do
    begin
      if LSub.Data.Count = 0 then
      begin
        Continue;
      end;

      var LYs := LSub.Data[0].Y;
      if Length(LYs) = 0 then
      begin
        Continue;
      end;

      // 결측(NaN)은 건너뛴다 — 첫 값이 NaN 이면 비교가 전부 거짓이라 NaN 이 그대로 남는다.
      var LMax := NegInfinity;
      var LMin := Infinity;
      for var LYv in LYs do
      begin
        if IsNan(LYv) then
        begin
          Continue;
        end;

        if LYv > LMax then
        begin
          LMax := LYv;
        end;

        if LYv < LMin then
        begin
          LMin := LYv;
        end;
      end;

      if LMin > LMax then
      begin
        Continue;
      end;

      var LRc := LSub.PanelRect01;
      var LCx := LRc.Left * AWidth + 2;
      var LCTop := LTitleH + LRc.Top * LPlotSpan;
      var LCBot := LTitleH + LRc.Bottom * LPlotSpan;
      ACanvas.DrawText(FormatRounded(LMax), LCx, LCTop - 2, LMLbl, ctaLeft);
      ACanvas.DrawText(FormatRounded(LMin), LCx, LCBot - 12, LMLbl, ctaLeft);
    end;
  end;

  // dataZoom 슬라이더 — 미니 프리뷰(첫 트레이스) + 선택 창 + 핸들.
  if LLayout.ShowDataZoom then
  begin
    var LStripRect := TRectF.Create(60, AHeight - LLegendH - LZoomH + 6,
      AWidth - 50, AHeight - LLegendH - 6);
    var LPrevTrace: TChartTrace := nil;
    if (AFigure.SubPlots.Count > 0) and (AFigure.SubPlots[0].Data.Count > 0) then
    begin
      LPrevTrace := AFigure.SubPlots[0].Data[0];
    end;

    DrawSlider(ACanvas, LStripRect, LPrevTrace, LLayout.DataZoomStart, LLayout.DataZoomEnd, Result);
  end;

  // 전역 제목/부제
  if LLayout.Title <> '' then
  begin
    var LTX: Single := AWidth * 0.5;
    var LAlign := ctaCenter;
    case LLayout.TitleAlign of
      ctaLeft:
        begin
          LTX := 10;
          LAlign := ctaLeft;
        end;

      ctaRight:
        begin
          LTX := AWidth - 10;
          LAlign := ctaRight;
        end;
    end;

    ACanvas.SetFont(LLayout.TitleFontName, LLayout.TitleFontSize, LLayout.TitleBold);
    ACanvas.DrawText(LLayout.Title, LTX, 2, LLayout.TitleColor, LAlign);
    // 부제 Y 는 실제 제목 높이 아래로 — CSS 로 제목 글꼴이 커져도 겹치지 않게 측정값 사용.
    var LTitleTextH := ACanvas.MeasureText('0').Height;
    if LLayout.Subtitle <> '' then
    begin
      ACanvas.SetFont(LLayout.SubtitleFontName, LLayout.SubtitleFontSize, False);
      ACanvas.DrawText(LLayout.Subtitle, LTX, 2 + LTitleTextH + 2, LLayout.SubtitleColor, LAlign);
    end;
  end;

  // 전역 범례 — 모든 서브플롯의 이름 있는 트레이스. 하단 중앙에 가로 배치.
  if LLayout.ShowLegend then
  begin
    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 9);
    var LItems: TArray<TChartTrace> := nil;
    for var LSub in AFigure.SubPlots do
    begin
      for var LT in LSub.Data do
      begin
        if LT.Visible and (LT.Name <> '') then
        begin
          LItems := LItems + [LT];
        end;
      end;
    end;

    if Length(LItems) > 0 then
    begin
      // 전체 폭 측정 후 가운데 정렬
      var LTotalW: Single := 0;
      for var LT in LItems do
      begin
        LTotalW := LTotalW + 18 + ACanvas.MeasureText(LT.Name).Width + 16;
      end;

      var LX := (AWidth - LTotalW) / 2;
      var LY := AHeight - LLegendH + 6;
      for var LT in LItems do
      begin
        var LClr := LT.Line.Color;
        if LT.Mode = cptmMarkers then
        begin
          LClr := LT.Marker.Color;
        end;

        ACanvas.FillCircle(LX + 6, LY + 6, 5, LClr);
        ACanvas.DrawText(LT.Name, LX + 18, LY, LLayout.LabelColor, ctaLeft);
        LX := LX + 18 + ACanvas.MeasureText(LT.Name).Width + 16;
      end;
    end;
  end;

  Result.Valid := False;   // 멀티그리드는 hover 히트테스트 미지원(정적 렌더)
end;

{ 막대가 나란히 설 자리 - 트레이스마다 몇 번째인지(결과)와 모두 몇인지(ACounts). 가로와 세로는 따로 센다.
  쌓지 않은 막대는 저마다 한 자리, 쌓은 막대(Base)는 같은 StackGroup 끼리 한 자리다. StackGroup 없이 Base 만 있는
  막대(간트·워터폴)와 막대가 아닌 트레이스는 혼자 범주 폭 전체를 쓴다. }
function AssignBarSlots(AFigure: TChartFigure; out ACounts: TArray<Integer>): TArray<Integer>;
begin
  SetLength(Result, AFigure.Data.Count);
  SetLength(ACounts, AFigure.Data.Count);
  for var I := 0 to High(ACounts) do
  begin
    ACounts[I] := 1;
  end;

  for var LOrientation := Low(TChartOrientation) to High(TChartOrientation) do
  begin
    var LMembers: TArray<Integer>;
    var LGroups: TArray<string>;   // 자리마다 그 묶음의 이름('' = 쌓지 않은 막대)
    for var I := 0 to AFigure.Data.Count - 1 do
    begin
      var LTrace := AFigure.Data[I];
      if not LTrace.Visible or (LTrace.Orientation <> LOrientation)
        or not TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike) then
      begin
        Continue;
      end;

      var LGroup := '';
      if Length(LTrace.Base) > 0 then
      begin
        LGroup := LTrace.Bar.StackGroup;
        if LGroup = '' then
        begin
          Continue;
        end;
      end;

      var LSlot := if LGroup = '' then -1 else TArray.IndexOf<string>(LGroups, LGroup);
      if LSlot < 0 then
      begin
        LSlot := Length(LGroups);
        LGroups := LGroups + [LGroup];
      end;

      Result[I] := LSlot;
      LMembers := LMembers + [I];
    end;

    for var LMember in LMembers do
    begin
      ACounts[LMember] := Length(LGroups);
    end;
  end;
end;

type
  // plot 1개를 놓고 그리는 일 — 범위 → 스케일 → 틱 → 여백 → 자리 → 그리기 순서로, 단계마다 메서드 하나.
  // 앞 단계가 정한 것(스케일·여백·plot 자리)을 뒤 단계가 필드로 이어받으므로 순서를 바꾸면 안 된다.
  TPlotDrawing = class
  strict private
    FBase: TRectF;
    FCanvas: TCanvasBase;
    FContext: TChartRenderContext;
    FEmphasisIndex: Integer;
    FFigure: TChartFigure;
    FInfo: TChartPlotInfo;
    FLayout: TChartLayout;
    FMargin: TChartMargin;
    FPlotRect: TRectF;
    FReveal: Single;
    FTitleBandTop: Single;
    FTraceClip: TRectF;
    FUseRight: Boolean;
    FUseTop: Boolean;
    FXScale: TChartScale;
    FXScaleTop: TChartScale;
    FXWindowed: Boolean;
    FYScale: TChartScale;
    FYScaleRight: TChartScale;
    FZoomHeight: Single;
    procedure ResolveRanges;
    procedure CreateScales(AAnimPhase: Single);
    procedure SetDomains;
    procedure SetSecondDomains;
    procedure TakeTicks;
    procedure FitMargin;
    procedure PlacePlot;
    procedure SetScaleRanges;
    procedure ReportPlot;
    procedure DrawGround;
    procedure DrawSplitArea;
    procedure DrawTraces;
    procedure DrawTrace(const ARenderer: IChartTraceRenderer; ATrace: TChartTrace; AIndex: Integer);
    procedure DrawEndLabels;
    procedure DrawTopTexts;
    procedure DrawMarksAndAxes;
    procedure DrawZoomSlider;
    procedure DrawDecor;
    procedure DrawBorder;
  public
    constructor Create(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF;
      AEmphasisIndex: Integer; AReveal: Single);
    destructor Destroy; override;
    // plot 의 자리와 축의 범위를 정한다. 아무것도 그리지 않는다
    procedure Place(AAnimPhase: Single);
    // Place 가 정한 자리에 그린다. ADecor=제목·범례처럼 plot 바깥의 것도
    procedure Draw(AClearBg, ADecor: Boolean);
    property Info: TChartPlotInfo read FInfo;
  end;

constructor TPlotDrawing.Create(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF;
  AEmphasisIndex: Integer; AReveal: Single);
begin
  inherited Create;
  FFigure := AFigure;
  FCanvas := ACanvas;
  FBase := ABase;
  FEmphasisIndex := AEmphasisIndex;
  FReveal := AReveal;
  FLayout := AFigure.Layout;
end;

destructor TPlotDrawing.Destroy;
begin
  FContext.Free;
  FXScale.Free;
  FYScale.Free;
  FXScaleTop.Free;
  FYScaleRight.Free;
  inherited;
end;

procedure TPlotDrawing.Place(AAnimPhase: Single);
begin
  ResolveRanges;
  CreateScales(AAnimPhase);
  SetDomains;
  SetSecondDomains;

  FMargin := FLayout.Margin;
  if FLayout.ShowAxes then
  begin
    TakeTicks;
    if FLayout.AutoMargin then
    begin
      FitMargin;
    end;
  end;

  PlacePlot;
  SetScaleRanges;
  ReportPlot;
end;

procedure TPlotDrawing.Draw(AClearBg, ADecor: Boolean);
begin
  // 배경 → 격자 → 트레이스(클립) → 표시와 축 → 바깥 것
  if AClearBg then
  begin
    FCanvas.Clear(FLayout.PaperColor);
  end;

  DrawGround;
  DrawTraces;
  DrawEndLabels;

  // 축/범례는 기본축 스케일 기준
  FContext.XScale := FXScale;
  FContext.YScale := FYScale;
  DrawTopTexts;
  DrawMarksAndAxes;

  // visualMap piecewise 범례 — Charting.Decor
  if ADecor then
  begin
    DrawVisualMapPieces(FCanvas, FLayout, FBase, FTitleBandTop);
  end;

  if ADecor and FLayout.ShowLegend then
  begin
    FInfo.Legend := TChartLegendRenderer.Draw(FFigure, FContext, FCanvas);
  end;

  if FLayout.ShowDataZoom then
  begin
    DrawZoomSlider;
  end;

  if ADecor then
  begin
    DrawDecor;
  end;
end;

// 보이는 트레이스가 쓰는 축을 찾고, 축마다 제 트레이스로 범위를 정한다
procedure TPlotDrawing.ResolveRanges;
begin
  // 보조축(상단 X/우측 Y) 사용 여부 — 트레이스 배정으로 결정
  FUseTop := False;
  FUseRight := False;
  for var LTrace in FFigure.Data do
  begin
    if LTrace.Visible then
    begin
      if LTrace.HAxis = chaTop then
      begin
        FUseTop := True;
      end;

      if LTrace.VAxis = cvaRight then
      begin
        FUseRight := True;
      end;
    end;
  end;

  // 1) Prepare — 축별 autorange(배정 트레이스만 집계)
  ResolveAutoRange(FFigure, FLayout.XAxis, True, False, NegInfinity, Infinity);

  // dataZoom(단일 plot) — 선택 창을 이번 렌더의 X 범위로만 적용(스크롤/줌).
  // AutoRange 플래그는 보존(대신 FXWindowed) — 렌더가 모델 설정을 영구 변경하지 않는다.
  // RangeMin/Max 는 AutoRange 스크래치 규약(매 렌더 재계산)과 동일 취급이라 되써도 무해.
  FXWindowed := FLayout.ShowDataZoom
    and ApplyDataZoom(FFigure, FLayout.XAxis, FLayout.DataZoomStart, FLayout.DataZoomEnd);

  { Y 는 X 가 줌(dataZoom 창 또는 AutoRange=False)되어 있으면 보이는 X 구간 데이터에만 맞춘다. }
  var LYFilterMin := NegInfinity;
  var LYFilterMax := Infinity;
  if FXWindowed or (not FLayout.XAxis.AutoRange) then
  begin
    LYFilterMin := FLayout.XAxis.RangeMin;
    LYFilterMax := FLayout.XAxis.RangeMax;
  end;
  ResolveAutoRange(FFigure, FLayout.YAxis, False, False, LYFilterMin, LYFilterMax);

  if FUseTop then
  begin
    ResolveAutoRange(FFigure, FLayout.XAxisTop, True, True, NegInfinity, Infinity);
  end;

  if FUseRight then
  begin
    ResolveAutoRange(FFigure, FLayout.YAxisRight, False, True, NegInfinity, Infinity);
  end;
end;

procedure TPlotDrawing.CreateScales(AAnimPhase: Single);
begin
  FContext := TChartRenderContext.Create;
  FContext.AnimPhase := AAnimPhase;
  FContext.RevealFrac := FReveal;
  if FLayout.XAxis.AxisType = cpatCategory then
  begin
    FContext.XCategories := FLayout.XAxis.Categories;
  end;

  if FLayout.YAxis.AxisType = cpatCategory then
  begin
    FContext.YCategories := FLayout.YAxis.Categories;
  end;

  FXScale := CreateScaleFor(FLayout.XAxis.AxisType);
  FYScale := CreateScaleFor(FLayout.YAxis.AxisType);
  FXScale.IntegerTicks := FLayout.XAxis.IntegerTicks;
  FYScale.IntegerTicks := FLayout.YAxis.IntegerTicks;
end;

procedure TPlotDrawing.SetDomains;
begin
  // 2) Scale 도메인. 범주 축은 SetCategories 가 라벨 + 전체 도메인([-0.5,N-0.5])을 설정하되,
  //    줌/팬(AutoRange=False)이면 그 범위로 도메인을 덮어써 일부 범주만 보이게 한다.
  if (FLayout.XAxis.AxisType = cpatCategory) and (Length(FLayout.XAxis.Categories) > 0) then
  begin
    TChartCategoryScale(FXScale).SetCategories(FLayout.XAxis.Categories);
    TChartCategoryScale(FXScale).Stride := FLayout.XAxis.LabelInterval + 1;
    if FXWindowed or (not FLayout.XAxis.AutoRange) then
      FXScale.SetDomain(FLayout.XAxis.RangeMin, FLayout.XAxis.RangeMax);
  end
  else
    FXScale.SetDomain(FLayout.XAxis.RangeMin, FLayout.XAxis.RangeMax);

  if (FLayout.YAxis.AxisType = cpatCategory) and (Length(FLayout.YAxis.Categories) > 0) then
  begin
    TChartCategoryScale(FYScale).SetCategories(FLayout.YAxis.Categories);
    TChartCategoryScale(FYScale).Stride := FLayout.YAxis.LabelInterval + 1;
    if not FLayout.YAxis.AutoRange then
      FYScale.SetDomain(FLayout.YAxis.RangeMin, FLayout.YAxis.RangeMax);
  end
  else
    FYScale.SetDomain(FLayout.YAxis.RangeMin, FLayout.YAxis.RangeMax);
  FContext.XScale := FXScale;
  FContext.YScale := FYScale;
end;

// 보조축(상단 X/우측 Y)의 스케일
procedure TPlotDrawing.SetSecondDomains;
begin
  if FUseTop then
  begin
    FXScaleTop := CreateScaleFor(FLayout.XAxisTop.AxisType);
    FXScaleTop.IntegerTicks := FLayout.XAxisTop.IntegerTicks;
    if (FLayout.XAxisTop.AxisType = cpatCategory) and (Length(FLayout.XAxisTop.Categories) > 0) then
    begin
      TChartCategoryScale(FXScaleTop).SetCategories(FLayout.XAxisTop.Categories);
      TChartCategoryScale(FXScaleTop).Stride := FLayout.XAxisTop.LabelInterval + 1;
      if not FLayout.XAxisTop.AutoRange then
      begin
        FXScaleTop.SetDomain(FLayout.XAxisTop.RangeMin, FLayout.XAxisTop.RangeMax);
      end;
    end
    else
    begin
      FXScaleTop.SetDomain(FLayout.XAxisTop.RangeMin, FLayout.XAxisTop.RangeMax);
    end;

    FContext.XScaleTop := FXScaleTop;
  end;

  if FUseRight then
  begin
    FYScaleRight := CreateScaleFor(FLayout.YAxisRight.AxisType);
    FYScaleRight.IntegerTicks := FLayout.YAxisRight.IntegerTicks;
    FYScaleRight.SetDomain(FLayout.YAxisRight.RangeMin, FLayout.YAxisRight.RangeMax);
    FContext.YScaleRight := FYScaleRight;
  end;
end;

procedure TPlotDrawing.TakeTicks;
begin
  // X 틱 목표 개수: 범주 축은 실제 라벨 폭 기준(날짜 등 넓은 라벨 겹침 방지),
  // 그 외 축은 80px 기준.
  var LXTarget := Max(2, Round(FBase.Width / 80));
  if FLayout.XAxis.AxisType = cpatCategory then
  begin
    LXTarget := Max(2, Trunc(FBase.Width / TChartAxisRenderer.CategoryPitch(FCanvas, FLayout.XAxis, True)));
  end;

  FContext.XTicks := TicksOf(FLayout.XAxis, FXScale, LXTarget);

  // Y 는 50px 기준. 범주 축은 글자 높이로 잰다 — 겹치지 않는 한 이름을 모두 적는다.
  var LYTarget := Max(2, Round(FBase.Height / 50));
  if FLayout.YAxis.AxisType = cpatCategory then
  begin
    LYTarget := Max(2, Trunc(FBase.Height / TChartAxisRenderer.CategoryPitch(FCanvas, FLayout.YAxis, False)));
  end;

  FContext.YTicks := TicksOf(FLayout.YAxis, FYScale, LYTarget);

  // 숫자 축 틱 라벨에 사용자 포맷/단위 적용 (프로퍼티는 var 인자로 못 넘기므로 로컬 경유)
  var LXTicksF := FContext.XTicks;
  ApplyTickFormat(LXTicksF, FLayout.XAxis);
  FContext.XTicks := LXTicksF;

  var LYTicksF := FContext.YTicks;
  ApplyTickFormat(LYTicksF, FLayout.YAxis);
  FContext.YTicks := LYTicksF;
  if FUseTop then
  begin
    FContext.XTicksTop := TicksOf(FLayout.XAxisTop, FXScaleTop, Max(2, Round(FBase.Width / 80)));
  end;

  if FUseRight then
  begin
    FContext.YTicksRight := TicksOf(FLayout.YAxisRight, FYScaleRight, Max(2, Round(FBase.Height / 50)));
  end;
end;

// 자동 여백 — 4변 각각 축 라벨/틱/제목으로 산출
procedure TPlotDrawing.FitMargin;
begin
  var LXExtent := AxisExtent(FCanvas, FLayout.XAxis, FContext.XTicks, True);
  // 주 X축이 상단이면 보조 X축은 하단으로 간다.
  var LXOtherExtent: Single := 8;
  if FUseTop then
  begin
    LXOtherExtent := AxisExtent(FCanvas, FLayout.XAxisTop, FContext.XTicksTop, True);
  end;

  var LXMainAtTop := FLayout.XAxis.Position = cpapTop;
  FMargin.Top := if LXMainAtTop then LXExtent else LXOtherExtent;
  FMargin.Bottom := if LXMainAtTop then LXOtherExtent else LXExtent;

  // 주 Y축이 오른쪽이면 보조 Y축은 왼쪽으로 간다.
  var LMainExtent := AxisExtent(FCanvas, FLayout.YAxis, FContext.YTicks, False);
  var LOtherExtent: Single := 8;
  if FUseRight then
  begin
    LOtherExtent := AxisExtent(FCanvas, FLayout.YAxisRight, FContext.YTicksRight, False);
  end;

  var LMainAtRight := FLayout.YAxis.Position = cpapRight;
  FMargin.Left := if LMainAtRight then LOtherExtent else LMainExtent;
  FMargin.Right := if LMainAtRight then LMainExtent else LOtherExtent;

  // visualMap 우측 범례 공간 확보
  if Length(FLayout.VisualMapPieces) > 0 then
  begin
    FMargin.Right := Max(FMargin.Right, 92);
  end;

  // endLabel(라인 끝 라벨) 공간 확보 — 이름+값이 우측 여백에 들어가도록.
  for var LET in FFigure.Data do
  begin
    if LET.Visible and LET.EndLabel then
    begin
      FMargin.Right := Max(FMargin.Right, 130);
      Break;
    end;
  end;

  FMargin.Left := Max(FMargin.Left, FLayout.MinMargin.Left);
  FMargin.Top := Max(FMargin.Top, FLayout.MinMargin.Top);
  FMargin.Right := Max(FMargin.Right, FLayout.MinMargin.Right);
  FMargin.Bottom := Max(FMargin.Bottom, FLayout.MinMargin.Bottom);
end;

// 여백에 제목·범례·슬라이더의 자리를 더해 plot 의 자리를 정한다
procedure TPlotDrawing.PlacePlot;
begin
  // 외부마진(chart.margin) — 컨트롤 가장자리와 콘텐츠(제목·플롯·테두리) 사이 여백. 4변에 가산(기본 0=변화 없음).
  FMargin.Left := FMargin.Left + FLayout.OuterMargin.Left;
  FMargin.Right := FMargin.Right + FLayout.OuterMargin.Right;
  FMargin.Top := FMargin.Top + FLayout.OuterMargin.Top;
  FMargin.Bottom := FMargin.Bottom + FLayout.OuterMargin.Bottom;

  // 제목 밴드는 콘텐츠 최상단(외부마진 안쪽)에 그린다 — FMargin.Top 에 이미 들어간 상단 X축
  // 예약분을 더하지 않는다. (더하면 상단축은 plot 근처에 그려지는데 맨 위에 그 높이만큼 빈 공간이
  // 남는다.) 상단축은 plot.Top 기준으로 별도 렌더되고, 제목/범례는 그 위 밴드에 순서대로 놓인다.
  FTitleBandTop := FBase.Top + FLayout.OuterMargin.Top + FLayout.TitleTop;
  var LTitleH: Single := 0;
  if FLayout.Title <> '' then
  begin
    LTitleH := TitleBandHeight(FCanvas, FLayout);
    FMargin.Top := FMargin.Top + LTitleH + FLayout.TitleTop;
  end;

  // 상단 범례 공간 확보 — 제목 아래에 범례 밴드.
  if FLayout.ShowLegend then
  begin
    // 범례는 plot 폭 안에서 줄을 넘긴다 — 그릴 때와 같은 폭으로 재야 줄 수가 맞는다
    FMargin.Top := FMargin.Top + TChartLegendRenderer.ReservedTopHeight(FFigure, FCanvas,
      FBase.Width - FMargin.Left - FMargin.Right - 16);
  end;

  // dataZoom 슬라이더 밴드(하단) 공간 확보.
  FZoomHeight := 0;
  if FLayout.ShowDataZoom then
  begin
    FZoomHeight := 40;
    FMargin.Bottom := FMargin.Bottom + FZoomHeight;
  end;

  FPlotRect := TRectF.Create(FBase.Left + FMargin.Left, FBase.Top + FMargin.Top,
    FBase.Right - FMargin.Right, FBase.Bottom - FMargin.Bottom);
end;

procedure TPlotDrawing.SetScaleRanges;
begin
  FContext.PlotRect := FPlotRect;
  FContext.BaseRect := FBase;
  FContext.LabelColor := FLayout.LabelColor;
  // 트레이스 라벨 폰트 — 따로 정하지 않았으면 X 축 라벨과 같다
  FContext.FontName := if FLayout.LabelFontName <> '' then FLayout.LabelFontName else FLayout.XAxis.LabelFontName;
  FXScale.SetRange(FPlotRect.Left, FPlotRect.Right);
  // Y 는 기본적으로 (아래=최소, 위=최대). inverse 면 뒤집는다.
  if FLayout.YAxis.Inverse then
  begin
    FYScale.SetRange(FPlotRect.Top, FPlotRect.Bottom);
  end
  else
  begin
    FYScale.SetRange(FPlotRect.Bottom, FPlotRect.Top);
  end;
  if FUseTop then
  begin
    FXScaleTop.SetRange(FPlotRect.Left, FPlotRect.Right);
  end;

  if FUseRight then
  begin
    if FLayout.YAxisRight.Inverse then
    begin
      FYScaleRight.SetRange(FPlotRect.Top, FPlotRect.Bottom);
    end
    else
    begin
      FYScaleRight.SetRange(FPlotRect.Bottom, FPlotRect.Top);
    end;
  end;
end;

procedure TPlotDrawing.ReportPlot;
begin
  FInfo.PlotRect := FPlotRect;
  // hover 히트테스트가 렌더와 동일 매핑을 쓰도록 실제 스케일 도메인을 저장.
  // (category 축은 [-0.5, N-0.5] 라 Layout.RangeMin/Max 와 다름 → 툴팁 위치 어긋남 방지)
  FInfo.XMin := FXScale.DomainMin;
  FInfo.XMax := FXScale.DomainMax;
  FInfo.YMin := FYScale.DomainMin;
  FInfo.YMax := FYScale.DomainMax;
  // 축 종류(로그 보간)와 보조축 도메인 — 이중축·로그축 호버/줌 매핑용
  FInfo.XAxisType := FLayout.XAxis.AxisType;
  FInfo.YAxisType := FLayout.YAxis.AxisType;
  FInfo.YInverse := FLayout.YAxis.Inverse;
  FInfo.HasXTop := Assigned(FXScaleTop);
  if FInfo.HasXTop then
  begin
    FInfo.XTopMin := FXScaleTop.DomainMin;
    FInfo.XTopMax := FXScaleTop.DomainMax;
    FInfo.XTopAxisType := FLayout.XAxisTop.AxisType;
  end;

  FInfo.HasYRight := Assigned(FYScaleRight);
  if FInfo.HasYRight then
  begin
    FInfo.YRightMin := FYScaleRight.DomainMin;
    FInfo.YRightMax := FYScaleRight.DomainMax;
    FInfo.YRightAxisType := FLayout.YAxisRight.AxisType;
    FInfo.YRightInverse := FLayout.YAxisRight.Inverse;
  end;

  FInfo.Valid := True;
end;

procedure TPlotDrawing.DrawGround;
begin
  FCanvas.FillRect(FPlotRect, FLayout.PlotColor);
  // plot 영역 테두리(4변) — 차트 영역을 명확히 보이게 한다.
  FCanvas.StrokeRect(FPlotRect, FLayout.AxisColor, 1);

  if FLayout.SplitArea then
  begin
    DrawSplitArea;
  end;

  if FLayout.ShowAxes then
  begin
    TChartAxisRenderer.DrawGrid(FContext, FCanvas, FLayout);
  end;

  // 표시영역(markArea) — Charting.Marks
  DrawMarkAreas(FCanvas, FLayout, FXScale, FPlotRect);
end;

// splitArea — 교대 세로 배경 밴드(주 X 틱 사이). 홀수 밴드만 연한 색
procedure TPlotDrawing.DrawSplitArea;
begin
  var LEdges: TArray<Single> := [FPlotRect.Left];
  for var LT in FContext.XTicks do
  begin
    if not LT.IsMinor then
    begin
      var LEx := FXScale.Map(LT.Value);
      if (LEx > FPlotRect.Left + 0.5) and (LEx < FPlotRect.Right - 0.5) then
      begin
        LEdges := LEdges + [LEx];
      end;
    end;
  end;

  LEdges := LEdges + [FPlotRect.Right];
  for var I := 0 to High(LEdges) - 1 do
  begin
    if I mod 2 = 1 then
    begin
      FCanvas.FillRect(TRectF.Create(LEdges[I], FPlotRect.Top, LEdges[I + 1], FPlotRect.Bottom),
        Argb($14000000));
    end;
  end;
end;

procedure TPlotDrawing.DrawTraces;
begin
  var LBarSlotCounts: TArray<Integer>;
  var LBarSlots := AssignBarSlots(FFigure, LBarSlotCounts);
  FInfo.BarSlots := LBarSlots;
  FInfo.BarSlotCounts := LBarSlotCounts;

  // 트레이스 클립 — reveal(<1) 이면 왼쪽 진행률 만큼만 노출(라인이 왼→오 로 그려지는 효과).
  FTraceClip := FPlotRect;
  if FReveal < 1.0 then
  begin
    FTraceClip.Right := FPlotRect.Left + Max(0, FReveal) * FPlotRect.Width;
  end;

  FCanvas.PushClip(FTraceClip);
  try
    for var I := 0 to FFigure.Data.Count - 1 do
    begin
      var LTrace := FFigure.Data[I];
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LRenderer := TChartTraceRegistry.Find(LTrace.TraceType);
      if LRenderer = nil then
      begin
        // 미등록 타입 — 조용히 사라지면 uses 누락을 디버깅하기 어렵다. 타입당 1회 경고.
        TChartTraceRegistry.WarnUnregistered(LTrace.TraceType);
        Continue;
      end;

      FContext.BarGroupCount := LBarSlotCounts[I];
      FContext.BarGroupIndex := LBarSlots[I];
      DrawTrace(LRenderer, LTrace, I);
    end;
  finally
    FCanvas.PopClip;
  end;
end;

procedure TPlotDrawing.DrawTrace(const ARenderer: IChartTraceRenderer; ATrace: TChartTrace; AIndex: Integer);
begin
  // 트레이스가 배정한 축의 스케일로 교체 후 렌더
  if (ATrace.HAxis = chaTop) and (FXScaleTop <> nil) then
  begin
    FContext.XScale := FXScaleTop;
  end
  else
  begin
    FContext.XScale := FXScale;
  end;

  if (ATrace.VAxis = cvaRight) and (FYScaleRight <> nil) then
  begin
    FContext.YScale := FYScaleRight;
  end
  else
  begin
    FContext.YScale := FYScale;
  end;

  // 호버 강조(ECharts focus:'series'): 대상은 선 굵게, 나머지는 알파를 낮춰 흐리게.
  // 트레이스의 Line/Fill/Marker 색·폭을 일시 변경 후 렌더가 끝나면 원복한다.
  var LSaveLineColor := ATrace.Line.Color;
  var LSaveLineWidth := ATrace.Line.Width;
  var LSaveFillColor := ATrace.Fill.Color;
  var LSaveFillColor2 := ATrace.Fill.Color2;
  var LSaveMarkerColor := ATrace.Marker.Color;
  var LSaveMarkerArr := ATrace.Marker.ColorArray;
  if FEmphasisIndex >= 0 then
  begin
    if AIndex = FEmphasisIndex then
    begin
      if ATrace.Line.Width < 0.1 then
      begin
        ATrace.Line.Width := 2;
      end;

      ATrace.Line.Width := ATrace.Line.Width * 1.7;
    end
    else
    begin
      ATrace.Line.Color := DimAlpha(LSaveLineColor, 0.2);
      ATrace.Fill.Color := DimAlpha(LSaveFillColor, 0.2);
      ATrace.Fill.Color2 := DimAlpha(LSaveFillColor2, 0.2);
      ATrace.Marker.Color := DimAlpha(LSaveMarkerColor, 0.2);
      if Length(LSaveMarkerArr) > 0 then
      begin
        var LDimArr: TArray<TChartColor>;
        SetLength(LDimArr, Length(LSaveMarkerArr));
        for var K := 0 to High(LSaveMarkerArr) do
        begin
          LDimArr[K] := DimAlpha(LSaveMarkerArr[K], 0.2);
        end;

        ATrace.Marker.ColorArray := LDimArr;
      end;
    end;
  end;

  try
    ARenderer.Render(ATrace, FContext, FCanvas);
  finally
    if FEmphasisIndex >= 0 then
    begin
      ATrace.Line.Color := LSaveLineColor;
      ATrace.Line.Width := LSaveLineWidth;
      ATrace.Fill.Color := LSaveFillColor;
      ATrace.Fill.Color2 := LSaveFillColor2;
      ATrace.Marker.Color := LSaveMarkerColor;
      ATrace.Marker.ColorArray := LSaveMarkerArr;
    end;
  end;
end;

procedure TPlotDrawing.DrawEndLabels;
begin
  // endLabel — 라인 끝(reveal 팁)에 'Name: 값' 라벨. plot 우측 여백에 클립 없이 표시.
  var LHasEndLabel := False;
  for var LT in FFigure.Data do
  begin
    if LT.Visible and LT.EndLabel then
    begin
      LHasEndLabel := True;
      Break;
    end;
  end;

  if LHasEndLabel then
  begin
    FCanvas.SetFont(FLayout.XAxis.LabelFontName, 9);
    var LClipX := FPlotRect.Left + Max(0, Min(1, FReveal)) * FPlotRect.Width;
    for var LT in FFigure.Data do
    begin
      if (not LT.Visible) or (not LT.EndLabel) then
      begin
        Continue;
      end;

      var LEN := Min(Length(LT.X), Length(LT.Y));
      if LEN = 0 then
      begin
        Continue;
      end;

      var LXs := FXScale;
      if (LT.HAxis = chaTop) and (FXScaleTop <> nil) then
      begin
        LXs := FXScaleTop;
      end;

      var LYs := FYScale;
      if (LT.VAxis = cvaRight) and (FYScaleRight <> nil) then
      begin
        LYs := FYScaleRight;
      end;

      // 팁 인덱스 — reveal 클립 경계 안의 마지막 유효점
      var LTip := -1;
      for var I := 0 to LEN - 1 do
      begin
        if IsNan(LT.X[I]) or IsNan(LT.Y[I]) then
        begin
          Continue;
        end;

        if LXs.Map(LT.X[I]) <= LClipX + 0.5 then
        begin
          LTip := I;
        end;
      end;

      if LTip < 0 then
      begin
        Continue;
      end;

      var LEPx := LXs.Map(LT.X[LTip]);
      var LEPy := LYs.Map(LT.Y[LTip]);
      var LTxt := LT.Name + ': ' + FormatRounded(LT.Y[LTip]);
      FCanvas.DrawText(LTxt, LEPx + 6, LEPy - 7, LT.Line.Color, ctaLeft);
    end;
  end;
end;

procedure TPlotDrawing.DrawTopTexts;
begin
  // 트레이스가 맡긴 글(막대 값) — 모든 트레이스 위에. reveal 중이면 드러난 데까지만
  for var LTopText in FContext.TopTexts do
  begin
    if LTopText.X <= FTraceClip.Right + 0.5 then
    begin
      FCanvas.SetFont(FContext.FontName, LTopText.FontSize);
      FCanvas.DrawText(LTopText.Text, LTopText.X, Max(FBase.Top, LTopText.Y), LTopText.Color, LTopText.Align);
    end;
  end;
end;

procedure TPlotDrawing.DrawMarksAndAxes;
begin
  // 기준선(markLine) — Charting.Marks 로 이동(순수 분리)
  DrawMarkLines(FCanvas, FLayout, FXScale, FYScale, FPlotRect, FBase);

  // 표시점(markPoint) — Charting.Marks 로 이동(순수 분리)
  DrawMarkPoints(FCanvas, FLayout, FXScale, FYScale);

  if FLayout.ShowAxes then
  begin
    TChartAxisRenderer.DrawAxes(FContext, FCanvas, FLayout);
  end;
end;

// dataZoom 슬라이더(단일 plot) — 하단 밴드
procedure TPlotDrawing.DrawZoomSlider;
begin
  var LSliderRect := TRectF.Create(FPlotRect.Left, FBase.Bottom - FZoomHeight + 6,
    FPlotRect.Right, FBase.Bottom - 6);
  var LPrevTr: TChartTrace := nil;
  if FFigure.Data.Count > 0 then
  begin
    LPrevTr := FFigure.Data[0];
  end;

  DrawSlider(FCanvas, LSliderRect, LPrevTr, FLayout.DataZoomStart, FLayout.DataZoomEnd, FInfo);
end;

// 제목·toolbox 아이콘·graphic 요소 — Charting.Decor. 테두리는 맨 위에
procedure TPlotDrawing.DrawDecor;
begin
  DrawTitle(FCanvas, FLayout, FBase, FMargin.Left, FTitleBandTop, FInfo.TitleRect, FInfo.SubtitleRect);
  DrawToolbox(FCanvas, FLayout, FBase, FMargin.Right, FTitleBandTop);
  DrawGraphics(FCanvas, FLayout, FBase);
  if FLayout.ShowBorder and (FLayout.BorderWidth > 0) then
  begin
    DrawBorder;
  end;
end;

// 차트 테두리(chart.borderWidth) — 외부마진 안쪽 콘텐츠 사각형
procedure TPlotDrawing.DrawBorder;
begin
  var LBorderRect := TRectF.Create(
    FBase.Left + FLayout.OuterMargin.Left,
    FBase.Top + FLayout.OuterMargin.Top,
    FBase.Right - FLayout.OuterMargin.Right,
    FBase.Bottom - FLayout.OuterMargin.Bottom);
  FCanvas.StrokeRect(LBorderRect, FLayout.BorderColor, FLayout.BorderWidth);
end;

class function TChartPipeline.RenderAt(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF): TChartPlotInfo;
begin
  Result := RenderPlot(AFigure, ACanvas, ABase, False, False, 0, -1, 1.0);
end;

class function TChartPipeline.MeasureAt(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF): TChartPlotInfo;
begin
  Result := RenderPlot(AFigure, ACanvas, ABase, False, False, 0, -1, 1.0, True);
end;

class function TChartPipeline.RenderPlot(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF; AClearBg, ADrawDecor: Boolean;
  AAnimPhase: Single; AEmphasisIndex: Integer; AReveal: Single; AMeasureOnly: Boolean): TChartPlotInfo;
begin
  Result := Default(TChartPlotInfo);
  if (AFigure = nil) or (ACanvas = nil) then
  begin
    Exit;
  end;

  var LPlot := TPlotDrawing.Create(AFigure, ACanvas, ABase, AEmphasisIndex, AReveal);
  try
    LPlot.Place(AAnimPhase);
    if not AMeasureOnly then
    begin
      LPlot.Draw(AClearBg, ADrawDecor);
    end;

    Result := LPlot.Info;
  finally
    LPlot.Free;
  end;
end;
{$ENDREGION}

end.