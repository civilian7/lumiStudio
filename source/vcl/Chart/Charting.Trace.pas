/// <summary>Trace model: Delphi representation of a Plotly trace (Phase 1 minimum: common fields of the scatter
/// family). Missing values are expressed as NaN and the renderer skips them (connectgaps=False by default).</summary>
unit Charting.Trace;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  Charting.Types,
  Charting.GeoJson;
{$ENDREGION}

type
  /// <summary>Display mode: a subset of the mode of Plotly scatter.</summary>
  TChartTraceMode = (
    cptmLines,
    cptmMarkers,
    cptmLinesMarkers
  );

  /// <summary>Bar/area direction: vertical (value=Y) or horizontal (value=X).</summary>
  TChartOrientation = (
    cpoVertical,
    cpoHorizontal
  );

  /// <summary>Horizontal axis choice of a trace: bottom (default) or top.</summary>
  TChartHAxis = (
    chaBottom,
    chaTop
  );

  /// <summary>Vertical axis choice of a trace: left (default) or right.</summary>
  TChartVAxis = (
    cvaLeft,
    cvaRight
  );

  /// <summary>funnel sorting: ECharts sort. Larger values on top (wider) = descending is the default.</summary>
  TChartFunnelSort = (
    cpfsDescending,
    cpfsAscending,
    cpfsNone
  );

  /// <summary>funnel horizontal alignment: where in the box the trapezoids are attached. ECharts funnelAlign.</summary>
  TChartFunnelAlign = (
    cpfaCenter,
    cpfaLeft,
    cpfaRight
  );

  /// <summary>Pie rose (Nightingale) mode: the slice angles are equal and the radius is mapped to the value.</summary>
  TChartRoseType = (
    crtNone,       // ordinary pie (angle proportional to value, uniform radius)
    crtRadius,     // radius ∝ value
    crtArea        // radius ∝ sqrt(value) (an area-proportional feel)
  );

  /// <summary>Pictogram bar symbol: fills a bar with a repeated symbol. pbsNone is an ordinary bar.</summary>
  TChartPictorialSymbol = (
    pbsNone,
    pbsCircle,
    pbsDiamond,
    pbsTriangle,
    pbsRoundRect
  );

  /// <summary>X interval color band: fills the domain interval [XMin, XMax] with Color.
  /// Corresponds to the pieces of ECharts visualMap(piecewise, dimension:0).</summary>
  TChartXBand = record
    XMin: Double;
    XMax: Double;
    Color: TChartColor;
  end;

  /// <summary>Marker symbol shape (ECharts symbol). none = no symbol.</summary>
  TChartSymbolShape = (
    cpssCircle,
    cpssRect,
    cpssRoundRect,
    cpssTriangle,
    cpssDiamond,
    cpssPin,
    cpssArrow,
    cpssNone
  );

  /// <summary>Line dash style (ECharts lineStyle.type).</summary>
  TChartLineDash = (
    cpldSolid,
    cpldDashed,
    cpldDotted
  );

  /// <summary>Stepped line (ECharts step): none/the value changes at start/middle/end.</summary>
  TChartStepMode = (
    cpsmNone,
    cpsmStart,
    cpsmMiddle,
    cpsmEnd
  );

  /// <summary>Marker style (owned by the trace).</summary>
  TChartMarkerStyle = class
  private
    FBorderColor: TChartColor;
    FBorderWidth: Double;
    FColor: TChartColor;
    FColorArray: TArray<TChartColor>;
    FShape: TChartSymbolShape;
    FSize: Double;
    FSizeArray: TArray<Double>;
  public
    constructor Create;

    /// <summary>Default marker color. If ColorArray is set, it takes priority.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>Per-point marker colors. When set it is a visualMap: takes priority over Color.</summary>
    property ColorArray: TArray<TChartColor> read FColorArray write FColorArray;
    /// <summary>Marker diameter (px): the single size when there is no SizeArray.</summary>
    property Size: Double read FSize write FSize;
    /// <summary>Per-point marker diameters (px). When set it is a bubble: takes priority over Size.</summary>
    property SizeArray: TArray<Double> read FSizeArray write FSizeArray;
    /// <summary>Symbol shape (circle by default). ECharts symbol.</summary>
    property Shape: TChartSymbolShape read FShape write FShape;
    /// <summary>Marker border color (ECharts itemStyle.borderColor).</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>Marker border thickness (px, 0 = none).</summary>
    property BorderWidth: Double read FBorderWidth write FBorderWidth;
  end;

  /// <summary>Line style (owned by the trace).</summary>
  TChartLineStyle = class
  private
    FColor: TChartColor;
    FColor2: TChartColor;
    FDash: TChartLineDash;
    FGradient: Boolean;
    FGradientHorizontal: Boolean;
    FWidth: Double;
  public
    constructor Create;

    /// <summary>Dash style (solid by default). ECharts lineStyle.type.</summary>
    property Dash: TChartLineDash read FDash write FDash;

    /// <summary>Line color. The gradient start color if Gradient=True.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>Gradient end color (when Gradient=True). Color = start, Color2 = end.</summary>
    property Color2: TChartColor read FColor2 write FColor2;
    /// <summary>If True, draws the line with a linear gradient Color→Color2 (ECharts lineStyle.color
/// LinearGradient).</summary>
    property Gradient: Boolean read FGradient write FGradient;
    /// <summary>Gradient direction: True = horizontal (x axis), False = vertical (y axis, default).</summary>
    property GradientHorizontal: Boolean read FGradientHorizontal write FGradientHorizontal;
    /// <summary>Line thickness (px).</summary>
    property Width: Double read FWidth write FWidth;
  end;

  /// <summary>Fill style (owned by the trace): used by bar, area and so on.</summary>
  TChartFillStyle = class
  private
    FColor: TChartColor;
    FGradient: Boolean;
    FColor2: TChartColor;
  public
    constructor Create;

    /// <summary>Fill color. The gradient top color if Gradient=True.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>If True, fills with a vertical linear gradient from Color (top) to Color2 (bottom).</summary>
    property Gradient: Boolean read FGradient write FGradient;
    /// <summary>Gradient bottom color (when Gradient=True).</summary>
    property Color2: TChartColor read FColor2 write FColor2;
  end;

  /// <summary>gauge color interval stop: draws the fraction interval [previous Stop..Stop] with Color.
  /// The ECharts axisLine.lineStyle.color item [fraction, color].</summary>
  TChartGaugeSegment = record
    /// <summary>End fraction of this interval, 0..1 (cumulative).</summary>
    Stop: Double;
    /// <summary>Interval color.</summary>
    Color: TChartColor;
  end;

  /// <summary>gauge style and settings: owned lazily by the 'gauge' trace. Corresponds to the ECharts gauge series
  /// fields. Angles are in degrees (°), ECharts convention (0° = 3 o'clock, counterclockwise positive). Values map
  /// from StartAngle→EndAngle.</summary>
  TChartGaugeStyle = class
  private
    FAxisWidth: Double;
    FCenterX01: Double;
    FCenterY01: Double;
    FDetailFormatter: string;
    FDetailOffX: Double;
    FDetailOffY: Double;
    FEndAngleDeg: Double;
    FHasItemColor: Boolean;
    FItemColor: TChartColor;
    FItemDetailOffX: TArray<Double>;
    FItemDetailOffY: TArray<Double>;
    FItemTitleOffX: TArray<Double>;
    FItemTitleOffY: TArray<Double>;
    FMax: Double;
    FMin: Double;
    FNames: TArray<string>;
    FProgressWidth: Double;
    FRadius01: Double;
    FRoundCap: Boolean;
    FSegments: TArray<TChartGaugeSegment>;
    FShowAxisLabel: Boolean;
    FShowAxisTick: Boolean;
    FShowDetail: Boolean;
    FShowPointer: Boolean;
    FShowProgress: Boolean;
    FShowSplitLine: Boolean;
    FShowTitle: Boolean;
    FSplitNumber: Integer;
    FStartAngleDeg: Double;
    FTickSplitNumber: Integer;
    FTitleOffX: Double;
    FTitleOffY: Double;
    FValues: TArray<Double>;
  public
    constructor Create;

    /// <summary>Thickness (px) of the axis line / color interval arc (0 = automatic = proportional to the
/// radius).</summary>
    property AxisWidth: Double read FAxisWidth write FAxisWidth;
    /// <summary>Center X (normalized 0..1 in the plot rect, default 0.5). ECharts center[0].</summary>
    property CenterX01: Double read FCenterX01 write FCenterX01;
    /// <summary>Center Y (normalized 0..1 in the plot rect, default 0.5). ECharts center[1].</summary>
    property CenterY01: Double read FCenterY01 write FCenterY01;
    /// <summary>Format of the center value text: '{value}' is replaced with the value. ECharts
/// detail.formatter.</summary>
    property DetailFormatter: string read FDetailFormatter write FDetailFormatter;
    /// <summary>X offset of the detail (value) position: fraction of the radius (from the center, + right). ECharts
/// detail.offsetCenter[0].</summary>
    property DetailOffX: Double read FDetailOffX write FDetailOffX;
    /// <summary>Y offset of the detail (value) position: fraction of the radius (from the center, + down). ECharts
/// detail.offsetCenter[1].</summary>
    property DetailOffY: Double read FDetailOffY write FDetailOffY;
    /// <summary>End angle (degrees, default -45 = bottom right). ECharts endAngle.</summary>
    property EndAngleDeg: Double read FEndAngleDeg write FEndAngleDeg;
    /// <summary>Whether ItemColor is set (itemStyle.color). If False, automatic (interval color/theme).</summary>
    property HasItemColor: Boolean read FHasItemColor write FHasItemColor;
    /// <summary>progress/pointer color (itemStyle.color). Only when HasItemColor=True.</summary>
    property ItemColor: TChartColor read FItemColor write FItemColor;
    /// <summary>Per-item detail X offset (radius fraction). Paired with Values. If empty, DetailOffX / spread for
/// several. ECharts data[i].detail.offsetCenter[0].</summary>
    property ItemDetailOffX: TArray<Double> read FItemDetailOffX write FItemDetailOffX;
    /// <summary>Per-item detail Y offset (radius fraction). ECharts data[i].detail.offsetCenter[1].</summary>
    property ItemDetailOffY: TArray<Double> read FItemDetailOffY write FItemDetailOffY;
    /// <summary>Per-item title X offset (radius fraction). ECharts data[i].title.offsetCenter[0].</summary>
    property ItemTitleOffX: TArray<Double> read FItemTitleOffX write FItemTitleOffX;
    /// <summary>Per-item title Y offset (radius fraction). ECharts data[i].title.offsetCenter[1].</summary>
    property ItemTitleOffY: TArray<Double> read FItemTitleOffY write FItemTitleOffY;
    /// <summary>Axis maximum (default 100). ECharts max.</summary>
    property Max: Double read FMax write FMax;
    /// <summary>Axis minimum (default 0). ECharts min.</summary>
    property Min: Double read FMin write FMin;
    /// <summary>Name (title) per data item. Paired with Values. ECharts data[i].name.</summary>
    property Names: TArray<string> read FNames write FNames;
    /// <summary>progress arc thickness (px, 0 = automatic = axis line thickness). ECharts progress.width.</summary>
    property ProgressWidth: Double read FProgressWidth write FProgressWidth;
    /// <summary>Radius: ratio to min(w,h)/2 (default 0.75). ECharts radius.</summary>
    property Radius01: Double read FRadius01 write FRadius01;
    /// <summary>Rounds the ends of the progress/axis line. ECharts roundCap.</summary>
    property RoundCap: Boolean read FRoundCap write FRoundCap;
    /// <summary>Color interval stops (cumulative fraction + color). If empty, a single-color background arc. ECharts
/// axisLine.lineStyle.color.</summary>
    property Segments: TArray<TChartGaugeSegment> read FSegments write FSegments;
    /// <summary>Show axis number labels (default True). ECharts axisLabel.show.</summary>
    property ShowAxisLabel: Boolean read FShowAxisLabel write FShowAxisLabel;
    /// <summary>Show minor ticks (default True). ECharts axisTick.show.</summary>
    property ShowAxisTick: Boolean read FShowAxisTick write FShowAxisTick;
    /// <summary>Show the center value (detail) (default True). ECharts detail.show.</summary>
    property ShowDetail: Boolean read FShowDetail write FShowDetail;
    /// <summary>Show the needle (pointer) (default True). ECharts pointer.show.</summary>
    property ShowPointer: Boolean read FShowPointer write FShowPointer;
    /// <summary>Show the progress value arc (default False). ECharts progress.show.</summary>
    property ShowProgress: Boolean read FShowProgress write FShowProgress;
    /// <summary>Show major split lines (default True). ECharts splitLine.show.</summary>
    property ShowSplitLine: Boolean read FShowSplitLine write FShowSplitLine;
    /// <summary>Show item names (title) (default True). ECharts title.show.</summary>
    property ShowTitle: Boolean read FShowTitle write FShowTitle;
    /// <summary>Number of major divisions (default 10). ECharts splitNumber.</summary>
    property SplitNumber: Integer read FSplitNumber write FSplitNumber;
    /// <summary>Start angle (degrees, default 225 = top left). ECharts startAngle.</summary>
    property StartAngleDeg: Double read FStartAngleDeg write FStartAngleDeg;
    /// <summary>Number of minor ticks between major ticks (default 5). ECharts axisTick.splitNumber.</summary>
    property TickSplitNumber: Integer read FTickSplitNumber write FTickSplitNumber;
    /// <summary>X offset of the title (name) position: fraction of the radius. ECharts title.offsetCenter[0].</summary>
    property TitleOffX: Double read FTitleOffX write FTitleOffX;
    /// <summary>Y offset of the title (name) position: fraction of the radius (+ down). ECharts
/// title.offsetCenter[1].</summary>
    property TitleOffY: Double read FTitleOffY write FTitleOffY;
    /// <summary>Value per data item. Multiple gauges. ECharts data[i].value.</summary>
    property Values: TArray<Double> read FValues write FValues;
  end;

  /// <summary>pie (pie/donut/rose) style: owned lazily by the 'pie' trace. Corresponds to the ECharts pie series
  /// fields. Angles are in degrees (°), ECharts convention (startAngle 90 = 12 o'clock, clockwise).</summary>
  TChartPieStyle = class
  private
    FBorderColor: TChartColor;
    FBorderRadius: Double;
    FBorderWidth: Double;
    FCenterX01: Double;
    FCenterY01: Double;
    FLabelFontSize: Single;
    FLabelInside: Boolean;
    FPadAngleDeg: Double;
    FRadiusInner: Double;
    FRadiusOuter: Double;
    FRoseType: TChartRoseType;
    FShowLabels: Boolean;
    FStartAngleDeg: Double;
    FSweepDeg: Double;
  public
    constructor Create;

    /// <summary>Slice border color. ECharts itemStyle.borderColor.</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>Slice corner radius (px). ECharts itemStyle.borderRadius.</summary>
    property BorderRadius: Double read FBorderRadius write FBorderRadius;
    /// <summary>Slice border thickness (px). ECharts itemStyle.borderWidth.</summary>
    property BorderWidth: Double read FBorderWidth write FBorderWidth;
    /// <summary>Center X position (normalized 0..1 in the plot rect, default 0.5). ECharts center[0].</summary>
    property CenterX01: Double read FCenterX01 write FCenterX01;
    /// <summary>Center Y position (normalized 0..1 in the plot rect, default 0.5). ECharts center[1].</summary>
    property CenterY01: Double read FCenterY01 write FCenterY01;
    /// <summary>Label font size (default 9). The line spacing and leader line positions follow, and if outside labels
    /// leave the plot, the outer radius given as a ratio is reduced accordingly.</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>Show labels inside the slices (without leader lines). ECharts label.position='inner'/'center'.</summary>
    property LabelInside: Boolean read FLabelInside write FLabelInside;
    /// <summary>Gap between slices (degrees). ECharts padAngle. Each slice is narrowed by this much, leaving a white
/// gap.</summary>
    property PadAngleDeg: Double read FPadAngleDeg write FPadAngleDeg;
    /// <summary>Inner radius: a ratio of (min/2) if ≤1, px if >1. 0 = a full pie. ECharts radius[0].</summary>
    property RadiusInner: Double read FRadiusInner write FRadiusInner;
    /// <summary>Outer radius: a ratio of (min/2) if ≤1 (default 0.75), px if >1. ECharts radius[1].</summary>
    property RadiusOuter: Double read FRadiusOuter write FRadiusOuter;
    /// <summary>Rose (Nightingale) mode: crtNone (default)/crtRadius/crtArea.</summary>
    property RoseType: TChartRoseType read FRoseType write FRoseType;
    /// <summary>Whether to show slice labels (leader line + name %) (default True). ECharts label.show.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>Start angle (degrees, ECharts startAngle default 90 = 12 o'clock). Clockwise.</summary>
    property StartAngleDeg: Double read FStartAngleDeg write FStartAngleDeg;
    /// <summary>Total sweep angle (degrees, default 360 = all). For a half donut and so on, startAngle-endAngle.
/// Negative = opposite direction.</summary>
    property SweepDeg: Double read FSweepDeg write FSweepDeg;
  end;

  /// <summary>treemap style: owned lazily by the 'treemap' trace.</summary>
  TChartTreemapStyle = class
  private
    FLabelFontSize: Single;
  public
    constructor Create;

    /// <summary>Font size of tile names (default 11). A name that does not fit in its tile is not written.</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
  end;

  /// <summary>funnel placement and alignment: owned lazily by the 'funnel' trace. Corresponds to the ECharts funnel
/// series fields.</summary>
  TChartFunnelStyle = class
  private
    FAlign: TChartFunnelAlign;
    FHeight01: Double;
    FLeft01: Double;
    FSort: TChartFunnelSort;
    FTop01: Double;
    FWidth01: Double;
  public
    constructor Create;

    /// <summary>Horizontal alignment: center (default)/left/right. ECharts funnelAlign.</summary>
    property Align: TChartFunnelAlign read FAlign write FAlign;
    /// <summary>Box height (normalized 0..1 of the plot, default 1). ECharts height.</summary>
    property Height01: Double read FHeight01 write FHeight01;
    /// <summary>Box left position (normalized 0..1 of the plot). ECharts left. 0 = unspecified → centered
/// automatically.</summary>
    property Left01: Double read FLeft01 write FLeft01;
    /// <summary>Segment sorting: descending (default)/ascending/source order. ECharts sort.</summary>
    property Sort: TChartFunnelSort read FSort write FSort;
    /// <summary>Box top position (normalized 0..1 of the plot). ECharts top.</summary>
    property Top01: Double read FTop01 write FTop01;
    /// <summary>Box width (normalized 0..1 of the plot). ECharts width. ≤0 = automatic (85% of the full width,
/// centered).</summary>
    property Width01: Double read FWidth01 write FWidth01;
  end;

  /// <summary>custom series specification (JS source, data, coordinate settings): owned lazily by the 'custom' trace.
  /// String defaults are empty (no setting): no separate constructor needed.</summary>
  TChartCustomSpec = class
  private
    FCalendarCfg: string;
    FCoordSys: string;
    FDataExpr: string;
    FDataJson: string;
    FEncode: string;
    FPolarCfg: string;
    FPreambleJS: string;
    FRenderItemJS: string;
    FVisualMap: string;
  public
    /// <summary>calendar coordinate setting JSON ({year,orient}). When CoordSys='calendar', api.coord(date string) returns
    /// the cell center pixel, and params.coordSys.cellWidth/cellHeight the cell size.</summary>
    property CalendarCfg: string read FCalendarCfg write FCalendarCfg;
    /// <summary>Coordinate system: with 'polar', api.coord returns polar coordinates ([x,y,r,angle]); with 'calendar',
/// date→cell. Empty = cartesian.</summary>
    property CoordSys: string read FCoordSys write FCoordSys;
    /// <summary>JS expression of data (preamble variable name/literal). The engine evaluates it and uses it as
/// DATA.</summary>
    property DataExpr: string read FDataExpr write FDataExpr;
    /// <summary>JSON source of the data array: injected when renderItem runs.</summary>
    property DataJson: string read FDataJson write FDataJson;
    /// <summary>encode JSON: injected as params.encode (if empty, the default {x:[0],y:[1..]}).</summary>
    property Encode: string read FEncode write FEncode;
    /// <summary>polar coordinate setting JSON ({sa:startAngle°,cw:clockwise,amin,amax,rmin,rmax}).
    /// dim0 = radius, dim1 = angle (ECharts convention). If empty or max=-1, automatic from the data.</summary>
    property PolarCfg: string read FPolarCfg write FPolarCfg;
    /// <summary>Helper/data generation JS eval'd at top level before renderItem.</summary>
    property PreambleJS: string read FPreambleJS write FPreambleJS;
    /// <summary>renderItem function source (JS). If empty, custom rendering is not done.</summary>
    property RenderItemJS: string read FRenderItemJS write FRenderItemJS;
    /// <summary>visualMap setting JSON ({min,max,dim,colors:[..]}): api.visual('color') maps the dim value of the datum
    /// to the colors gradient. If empty, a fixed color.</summary>
    property VisualMap: string read FVisualMap write FVisualMap;
  end;

  /// <summary>Financial (OHLC family) data: owned lazily by candlestick/ohlc/equivolume/renko/kagi/pnf.
  /// gantt reuses High as the end time (value storage contract).</summary>
  TChartFinanceData = class
  private
    FBoxSize: Double;
    FClose: TArray<Double>;
    FHigh: TArray<Double>;
    FLow: TArray<Double>;
    FOpen: TArray<Double>;
    FVolume: TArray<Double>;
  public
    /// <summary>Box/reversal size of the financial transforms (renko/kagi/pnf). 0 = automatic (range based).</summary>
    property BoxSize: Double read FBoxSize write FBoxSize;
    /// <summary>Closing price array: used for candlestick/ohlc bodies and ticks and to decide rise or fall.</summary>
    property Close: TArray<Double> read FClose write FClose;
    /// <summary>High price array: top of the wick or vertical line. gantt reuses it as the end time.</summary>
    property High: TArray<Double> read FHigh write FHigh;
    /// <summary>Low price array: bottom of the wick or vertical line.</summary>
    property Low: TArray<Double> read FLow write FLow;
    /// <summary>Opening price array: used for candlestick/ohlc bodies and ticks.</summary>
    property Open: TArray<Double> read FOpen write FOpen;
    /// <summary>Volume: used as the bar width in equivolume, and in other financial charts.</summary>
    property Volume: TArray<Double> read FVolume write FVolume;
  end;

  /// <summary>Map (geo) data: owned lazily by map/geosvg traces. Shapes is owned and freed by this object.</summary>
  TChartGeoData = class
  private
    FLines: TArray<Double>;
    FPtLat: TArray<Double>;
    FPtLon: TArray<Double>;
    FPtVal: TArray<Double>;
    FShapes: TChartGeoShapes;
    FSvgData: string;
  public
    destructor Destroy; override;

    /// <summary>Overlay line segments on a map: flat [lon1,lat1,lon2,lat2,...] (4 = 1 line).</summary>
    property Lines: TArray<Double> read FLines write FLines;
    /// <summary>Overlay scatter on a map: latitude (lat).</summary>
    property PtLat: TArray<Double> read FPtLat write FPtLat;
    /// <summary>Overlay scatter on a map: longitude (lon). Markers rendered with the same projection as the
/// map.</summary>
    property PtLon: TArray<Double> read FPtLon write FPtLon;
    /// <summary>Overlay scatter on a map: values (for color/size, optional).</summary>
    property PtVal: TArray<Double> read FPtVal write FPtVal;
    /// <summary>Geometry of a map trace (parsed GeoJSON). Owned and freed by this object.</summary>
    property Shapes: TChartGeoShapes read FShapes write FShapes;
    /// <summary>SVG XML of a geosvg trace: rasterized into the plot area with ThorVG.</summary>
    property SvgData: string read FSvgData write FSvgData;
  end;

  /// <summary>Polar bar (polarbar) settings: set by the adapter to sort all series, owned lazily.</summary>
  TChartPolarSpec = class
  private
    FPrimary: Boolean;
    FRMax: Double;
  public
    /// <summary>If True, this trace renders the polar axis decorations (circumference category labels, radius ticks, grid
    /// rings). True for only one of the polar series.</summary>
    property Primary: Boolean read FPrimary write FPrimary;
    /// <summary>Shared radius maximum. If 0, the trace's own Y maximum is used. Set by the adapter so that several polar
    /// series use the same scale.</summary>
    property RMax: Double read FRMax write FRMax;
  end;

  /// <summary>Position of bar value labels (ECharts label.position). Outside is beyond the side the value grew
/// to.</summary>
  TChartBarLabelPos = (
    blpInside,
    blpInsideTop,
    blpInsideBottom,
    blpInsideLeft,
    blpInsideRight,
    blpTop,
    blpBottom,
    blpLeft,
    blpRight,
    blpOutside
  );

  /// <summary>Extended bar style: background track and pictogram. Owned lazily by the 'bar' trace.</summary>
  TChartBarStyle = class
  private
    FBackgroundColor: TChartColor;
    FLabelColor: TChartColor;
    FLabelFontSize: Single;
    FLabelFormat: string;
    FLabelMask: string;
    FLabelPosition: TChartBarLabelPos;
    FLabelValues: TArray<Double>;
    FPictorialSymbol: TChartPictorialSymbol;
    FShowBackground: Boolean;
    FShowLabels: Boolean;
    FStackGroup: string;
    FWidthRatio: Double;
  public
    constructor Create;

    /// <summary>Background track color (when ShowBackground=True). ECharts backgroundStyle.color.</summary>
    property BackgroundColor: TChartColor read FBackgroundColor write FBackgroundColor;
    /// <summary>Pictogram symbol: pbsNone (default, ordinary bar)/circle, diamond, triangle, rounded square. Repeated
/// fill on vertical bars.</summary>
    property PictorialSymbol: TChartPictorialSymbol read FPictorialSymbol write FPictorialSymbol;
    /// <summary>Paints a background track of the full axis height (full width for horizontal bars) behind the bar.
/// ECharts showBackground.</summary>
    property ShowBackground: Boolean read FShowBackground write FShowBackground;
    /// <summary>Writes the value on each bar (default False). ECharts label.show.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>Position of the value label. By default the center inside the bar.</summary>
    property LabelPosition: TChartBarLabelPos read FLabelPosition write FLabelPosition;
    /// <summary>Text of the value label: {a}=trace name, {b}=category name, {c}=value. If empty, only the value. ECharts
/// label.formatter.</summary>
    property LabelFormat: string read FLabelFormat write FLabelFormat;
    /// <summary>Number format of the value (FormatFloat mask, e.g. '#,##0'). If empty, as it is.</summary>
    property LabelMask: string read FLabelMask write FLabelMask;
    /// <summary>Value label color. If 0 (default), inside text contrasts with the bar color and outside text uses the
/// layout's label color.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>Value label font size (default 9).</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>The value when the value to write differs from the bar length. If empty, the bar's value; not written on
/// NaN bars.</summary>
    property LabelValues: TArray<Double> read FLabelValues write FLabelValues;
    /// <summary>Group name of stacked bars (Base). Bars with the same name share one place, and stand side by side with
    ///   other groups and unstacked bars. If empty (default), a bar with Base uses the whole category width. ECharts
    ///   stack.</summary>
    property StackGroup: string read FStackGroup write FStackGroup;
    /// <summary>Fraction of the category width the bar takes (above 0 up to 1, default 0.8). It is the shared width when
    ///   several stand side by side, so give the bars of the same axis the same value.</summary>
    property WidthRatio: Double read FWidthRatio write FWidthRatio;
  end;

  /// <summary>
  ///   Base of all traces. The TraceType string ('scatter', 'bar', ...) is the renderer registry key.
  ///   X/Y are always Double arrays: dates and categories are encoded as Double too, keeping a single numeric path.
  ///   Warning: rule for new fields: do not add fields specific to one type directly here; group them into lazy
  ///   sub-objects (style classes) like Gauge/Pie/Funnel/Custom/Finance/Geo/Polar/Bar, which prevents the union of
  ///   all types from bloating (restrains a god class).
  /// </summary>
  TChartTrace = class
  private
    FBar: TChartBarStyle;
    FBase: TArray<Double>;
    FCells: TArray<TArray<string>>;
    FDecimate: Boolean;
    FSmooth: Boolean;
    FHAxis: TChartHAxis;
    FVAxis: TChartVAxis;
    FColorscale: string;
    FCustom: TChartCustomSpec;
    FErrorY: TArray<Double>;
    FFinance: TChartFinanceData;
    FHeaders: TArray<string>;
    FImage: TArray<TArray<TChartColor>>;
    FFill: TChartFillStyle;
    FGauge: TChartGaugeStyle;
    FGeo: TChartGeoData;
    FPolar: TChartPolarSpec;
    FTreeLayout: string;         // tree layout direction: ''/'LR' (default), 'RL', 'TB', 'BT', 'radial'
    FFunnel: TChartFunnelStyle;
    FHole: Double;
    FPie: TChartPieStyle;
    FU: TArray<Double>;
    FV: TArray<Double>;
    FW: TArray<Double>;
    FYGrid: TArray<TArray<Double>>;
    FZ: TArray<TArray<Double>>;
    FZValues: TArray<Double>;
    FLine: TChartLineStyle;
    FMarker: TChartMarkerStyle;
    FMode: TChartTraceMode;
    FName: string;
    FOrientation: TChartOrientation;
    FEndLabel: Boolean;
    FSegColors: TArray<TChartColor>;
    FStep: TChartStepMode;
    FTraceType: string;
    FTreemap: TChartTreemapStyle;
    FVisible: Boolean;
    FX: TArray<Double>;
    FXBands: TArray<TChartXBand>;
    FY: TArray<Double>;
    FGraphLayoutX: TArray<Double>;
    FGraphLayoutY: TArray<Double>;
    function GetBar: TChartBarStyle;
    function GetCustom: TChartCustomSpec;
    function GetFinance: TChartFinanceData;
    function GetFunnel: TChartFunnelStyle;
    function GetGauge: TChartGaugeStyle;
    function GetGeo: TChartGeoData;
    function GetPie: TChartPieStyle;
    function GetPolar: TChartPolarSpec;
    function GetTreemap: TChartTreemapStyle;
  public
    constructor Create(const ATraceType: string);
    destructor Destroy; override;

    /// <summary>Fill style (bar/area and so on). Owned and freed by the trace.</summary>
    property Fill: TChartFillStyle read FFill;
    /// <summary>Extended bar style (background track, pictogram): created lazily on first access. Owned and freed by the
/// trace.</summary>
    property Bar: TChartBarStyle read GetBar;
    /// <summary>custom series specification (JS, data, coordinates): created lazily on first access. Owned and freed by
/// the trace.</summary>
    property Custom: TChartCustomSpec read GetCustom;
    /// <summary>Financial (OHLC family) data: created lazily on first access. Owned and freed by the trace.</summary>
    property Finance: TChartFinanceData read GetFinance;
    /// <summary>funnel placement and alignment: created lazily on first access. Owned and freed by the trace.</summary>
    property Funnel: TChartFunnelStyle read GetFunnel;
    /// <summary>gauge style and settings: created lazily on first access. Owned and freed by the trace.</summary>
    property Gauge: TChartGaugeStyle read GetGauge;
    /// <summary>Map (geo) data: created lazily on first access. Owned and freed by the trace.</summary>
    property Geo: TChartGeoData read GetGeo;
    /// <summary>pie (pie/donut/rose) style: created lazily on first access. Owned and freed by the trace.</summary>
    property Pie: TChartPieStyle read GetPie;
    /// <summary>Polar bar settings: created lazily on first access. Owned and freed by the trace.</summary>
    property Polar: TChartPolarSpec read GetPolar;
    /// <summary>treemap style: created lazily on first access. Owned and freed by the trace.</summary>
    property Treemap: TChartTreemapStyle read GetTreemap;
    /// <summary>tree layout direction: ''/'LR' (left→right, default), 'RL', 'TB' (top→bottom), 'BT', 'radial'. ECharts
/// orient/layout.</summary>
    property TreeLayout: string read FTreeLayout write FTreeLayout;
    /// <summary>Donut hole ratio of a pie 0..1 (0 = full pie). Meaning depends on the type, such as bar width.</summary>
    property Hole: Double read FHole write FHole;
    /// <summary>Line style. Owned and freed by the trace.</summary>
    property Line: TChartLineStyle read FLine;
    /// <summary>Marker style. Owned and freed by the trace.</summary>
    property Marker: TChartMarkerStyle read FMarker;
    /// <summary>Display mode (lines, markers, lines+markers). Default cptmLines.</summary>
    property Mode: TChartTraceMode read FMode write FMode;
    /// <summary>Trace name.</summary>
    property Name: string read FName write FName;
    /// <summary>Bar/area direction (bar/area). If horizontal, X = value, Y = position.</summary>
    property Orientation: TChartOrientation read FOrientation write FOrientation;
    /// <summary>If True, the line is downsampled by pixel column min/max (FastLine): suited to large lines.</summary>
    property Decimate: Boolean read FDecimate write FDecimate;
    /// <summary>If True, the line is rendered as a Catmull-Rom spline (smooth curve). (ECharts smooth)</summary>
    property Smooth: Boolean read FSmooth write FSmooth;
    /// <summary>List of X interval color bands: fills area/line with a different color per interval (visualMap pieces).
    /// If empty, a single color (Fill/Line.Color).</summary>
    property XBands: TArray<TChartXBand> read FXBands write FXBands;
    /// <summary>Per-point line/marker colors (visualMap maps them by the Y value). When set, the line is drawn per color
/// run.</summary>
    property SegColors: TArray<TChartColor> read FSegColors write FSegColors;
    /// <summary>Shows a 'Name: value' label at the end of the line (ECharts endLabel). line-race and so on.</summary>
    property EndLabel: Boolean read FEndLabel write FEndLabel;
    /// <summary>Stepped line mode (ECharts step). cpsmNone = ordinary straight lines.</summary>
    property Step: TChartStepMode read FStep write FStep;
    /// <summary>Horizontal axis this trace uses: bottom (default)/top.</summary>
    property HAxis: TChartHAxis read FHAxis write FHAxis;
    /// <summary>Vertical axis this trace uses: left (default)/right.</summary>
    property VAxis: TChartVAxis read FVAxis write FVAxis;
    /// <summary>Trace kind string. Set by the constructor argument; read-only.</summary>
    property TraceType: string read FTraceType;
    /// <summary>Whether the trace is shown.</summary>
    property Visible: Boolean read FVisible write FVisible;
    /// <summary>Per-point symmetric Y error (half the error bar length). No error bar if empty.</summary>
    property ErrorY: TArray<Double> read FErrorY write FErrorY;
    /// <summary>Start values of stacked bars: baseline 0 if empty. Relative to the X axis if horizontal.</summary>
    property Base: TArray<Double> read FBase write FBase;
    /// <summary>X value array (domain units).</summary>
    property X: TArray<Double> read FX write FX;
    /// <summary>Y value array (domain units).</summary>
    property Y: TArray<Double> read FY write FY;

    // arrow/quiver vector components (domain units). In 3D, cone vectors (U,V,W) and mesh3d face indexes (U,V,W=i,j,k)
    /// <summary>Vector component U (arrow/quiver, 3D cone). In 3D mesh3d, face index i.</summary>
    property U: TArray<Double> read FU write FU;
    /// <summary>Vector component V (arrow/quiver, 3D cone). In 3D mesh3d, face index j.</summary>
    property V: TArray<Double> read FV write FV;
    /// <summary>Vector component W (arrow/quiver, 3D cone). In 3D mesh3d, face index k.</summary>
    property W: TArray<Double> read FW write FW;

    // heatmap/contour: Z[row][col] matrix, colorscale name
    /// <summary>Z matrix [row][column] (heatmap/contour).</summary>
    property Z: TArray<TArray<Double>> read FZ write FZ;
    /// <summary>Color scale name (heatmap/contour).</summary>
    property Colorscale: string read FColorscale write FColorscale;
    /// <summary>Per-point z values of scatter3d/line3d.</summary>
    property ZValues: TArray<Double> read FZValues write FZValues;
    /// <summary>carpet: Y Cartesian grid [a row][b column]. The X grid is stored in Z.</summary>
    property YGrid: TArray<TArray<Double>> read FYGrid write FYGrid;

    // image: pixel[row][col] colors
    /// <summary>Pixel color matrix [row][column] (image).</summary>
    property Image: TArray<TArray<TChartColor>> read FImage write FImage;
    // table: header + cells[row][col]
    /// <summary>Table header (table).</summary>
    property Headers: TArray<string> read FHeaders write FHeaders;
    /// <summary>graph force layout cache (normalized coordinates 0..1). Computed once and reused: prevents re-simulating
/// on every render.</summary>
    property GraphLayoutX: TArray<Double> read FGraphLayoutX write FGraphLayoutX;
    /// <summary>graph layout cache Y coordinates (paired with GraphLayoutX).</summary>
    property GraphLayoutY: TArray<Double> read FGraphLayoutY write FGraphLayoutY;
    /// <summary>Table cell strings [row][column] (table).</summary>
    property Cells: TArray<TArray<string>> read FCells write FCells;
  end;

const
  /// <summary>First color of the default colorway (Plotly muted blue).</summary>
  { function calls cannot be used in a const section, so it is written in record typed-constant form. }
  DEFAULT_SERIES_COLOR: TChartColor = (Value: $FF1F77B4);

implementation

{$REGION 'TChartMarkerStyle'}
constructor TChartMarkerStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
  FSize := 6;
end;
{$ENDREGION}

{$REGION 'TChartLineStyle'}
constructor TChartLineStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
  FWidth := 2;
end;
{$ENDREGION}

{$REGION 'TChartFillStyle'}
constructor TChartFillStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
end;
{$ENDREGION}

{$REGION 'TChartGeoData'}
destructor TChartGeoData.Destroy;
begin
  FreeAndNil(FShapes);
  inherited;
end;
{$ENDREGION}

{$REGION 'TChartBarStyle'}
constructor TChartBarStyle.Create;
begin
  inherited Create;
  FBackgroundColor := Argb($33B4B4B4);   // rgba(180,180,180,0.2) 기본
  FLabelFontSize := 9;
  FWidthRatio := 0.8;
end;
{$ENDREGION}

{$REGION 'TChartPieStyle'}
constructor TChartPieStyle.Create;
begin
  inherited Create;
  FCenterX01 := 0.5;
  FCenterY01 := 0.5;
  FLabelFontSize := 9;
  FRadiusInner := 0;
  FRadiusOuter := 0.75;
  FStartAngleDeg := 90;
  FSweepDeg := 360;
  FShowLabels := True;
end;
{$ENDREGION}

{$REGION 'TChartTreemapStyle'}
constructor TChartTreemapStyle.Create;
begin
  inherited Create;
  FLabelFontSize := 11;
end;
{$ENDREGION}

{$REGION 'TChartFunnelStyle'}
constructor TChartFunnelStyle.Create;
begin
  inherited Create;
  FSort := cpfsDescending;   // ECharts funnel 기본 정렬
  FAlign := cpfaCenter;
  FLeft01 := 0;
  FTop01 := 0;
  FWidth01 := 0;   // 0=자동(전체폭 85% 중앙)
  FHeight01 := 1;
end;
{$ENDREGION}

{$REGION 'TChartGaugeStyle'}
constructor TChartGaugeStyle.Create;
begin
  inherited Create;
  FStartAngleDeg := 225;
  FEndAngleDeg := -45;
  FMin := 0;
  FMax := 100;
  FSplitNumber := 10;
  FTickSplitNumber := 5;
  FAxisWidth := 0;
  FProgressWidth := 0;
  FRoundCap := False;
  FShowPointer := True;
  FShowProgress := False;
  FShowAxisTick := True;
  FShowSplitLine := True;
  FShowAxisLabel := True;
  FShowDetail := True;
  FShowTitle := True;
  FDetailFormatter := '{value}';
  FHasItemColor := False;
  FCenterX01 := 0.5;
  FCenterY01 := 0.5;
  FRadius01 := 0.75;
  FTitleOffX := 0;
  FTitleOffY := 0.42;
  FDetailOffX := 0;
  FDetailOffY := 0.60;
end;
{$ENDREGION}

{$REGION 'TChartTrace'}
constructor TChartTrace.Create(const ATraceType: string);
begin
  inherited Create;
  FTraceType := ATraceType;
  FMode := cptmLines;   // Plotly scatter 기본 모드
  FVisible := True;
  FFill := TChartFillStyle.Create;
  FLine := TChartLineStyle.Create;
  FMarker := TChartMarkerStyle.Create;
end;

destructor TChartTrace.Destroy;
begin
  FreeAndNil(FBar);
  FreeAndNil(FCustom);
  FreeAndNil(FFinance);
  FreeAndNil(FFunnel);
  FreeAndNil(FPie);
  FreeAndNil(FTreemap);
  FreeAndNil(FPolar);
  FreeAndNil(FGauge);
  FreeAndNil(FGeo);
  FreeAndNil(FMarker);
  FreeAndNil(FLine);
  FreeAndNil(FFill);
  inherited;
end;

function TChartTrace.GetBar: TChartBarStyle;
begin
  if not Assigned(FBar) then
  begin
    FBar := TChartBarStyle.Create;
  end;

  Result := FBar;
end;

function TChartTrace.GetCustom: TChartCustomSpec;
begin
  if not Assigned(FCustom) then
  begin
    FCustom := TChartCustomSpec.Create;
  end;

  Result := FCustom;
end;

function TChartTrace.GetFinance: TChartFinanceData;
begin
  if not Assigned(FFinance) then
  begin
    FFinance := TChartFinanceData.Create;
  end;

  Result := FFinance;
end;

function TChartTrace.GetFunnel: TChartFunnelStyle;
begin
  if not Assigned(FFunnel) then
  begin
    FFunnel := TChartFunnelStyle.Create;
  end;

  Result := FFunnel;
end;

function TChartTrace.GetGauge: TChartGaugeStyle;
begin
  if not Assigned(FGauge) then
  begin
    FGauge := TChartGaugeStyle.Create;
  end;

  Result := FGauge;
end;

function TChartTrace.GetGeo: TChartGeoData;
begin
  if not Assigned(FGeo) then
  begin
    FGeo := TChartGeoData.Create;
  end;

  Result := FGeo;
end;

function TChartTrace.GetPie: TChartPieStyle;
begin
  if not Assigned(FPie) then
  begin
    FPie := TChartPieStyle.Create;
  end;

  Result := FPie;
end;

function TChartTrace.GetPolar: TChartPolarSpec;
begin
  if not Assigned(FPolar) then
  begin
    FPolar := TChartPolarSpec.Create;
  end;

  Result := FPolar;
end;

function TChartTrace.GetTreemap: TChartTreemapStyle;
begin
  if not Assigned(FTreemap) then
  begin
    FTreemap := TChartTreemapStyle.Create;
  end;

  Result := FTreemap;
end;
{$ENDREGION}

end.
