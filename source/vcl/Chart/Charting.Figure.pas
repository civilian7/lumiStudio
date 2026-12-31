/// <summary>figure model: the declarative specification of one chart {data: traces, layout}.
/// Rendering, serialization and tests are all derived from this model (single source of truth).</summary>
unit Charting.Figure;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Math,
  System.Types,
  System.Generics.Collections,
  Charting.Types,
  Charting.Trace,
  Charting.Color,
  Charting.Finance,
  Charting.Camera3D;
{$ENDREGION}

type
  /// <summary>Grid/line style: solid, dashed, dotted.</summary>
  TChartGridStyle = (
    gsSolid,
    gsDash,
    gsDot
  );

  /// <summary>Axis position: bottom/top (horizontal), left/right (vertical).</summary>
  TChartAxisPosition = (
    cpapBottom,
    cpapTop,
    cpapLeft,
    cpapRight
  );

  /// <summary>Direction of a reference line (markLine): horizontal (y=value)/vertical (x=value)/segment (two
/// coordinates).</summary>
  TChartMarkLineDir = (
    cpmlHorizontal,
    cpmlVertical,
    cpmlSegment
  );

  /// <summary>markLine label position: ECharts label.position. start/middle/end + inside variants.</summary>
  TChartMarkLabelPos = (
    mlpEnd,
    mlpStart,
    mlpMiddle,
    mlpInsideStart,
    mlpInsideStartTop,
    mlpInsideStartBottom,
    mlpInsideMiddle,
    mlpInsideMiddleTop,
    mlpInsideMiddleBottom,
    mlpInsideEnd,
    mlpInsideEndTop,
    mlpInsideEndBottom
  );

  /// <summary>One reference line (markLine): a reference line across the plot + label (arrow at the end).
  /// Corresponds to ECharts series.markLine (average/max/min/yAxis/xAxis).</summary>
  TChartMarkLine = record
    Dir: TChartMarkLineDir;
    Value: Double;
    X1: Double;   // domain coordinates of a segment (cpmlSegment)
    Y1: Double;
    X2: Double;
    Y2: Double;
    Text: string;
    Color: TChartColor;
    LabelPos: TChartMarkLabelPos;
    Width: Single;          // line width (default 1)
    Dash: TChartLineDash;   // line style (default dashed)
    HasArrow: Boolean;      // end arrow (default True)
  end;

  /// <summary>One mark point (markPoint): a pin (teardrop) shaped marker + value label at data coordinates.
  /// Corresponds to ECharts series.markPoint(symbol:'pin') (max/min/explicit coordinates).</summary>
  TChartMarkPoint = record
    X: Double;        // domain X (the index for a category axis)
    Y: Double;        // domain Y
    Text: string;     // label to show inside the pin (usually the value)
    Color: TChartColor;  // pin fill color
  end;

  /// <summary>One mark area (markArea): shades the domain interval [XMin, XMax] vertically + a label at the top.
  /// Corresponds to ECharts series.markArea (xAxis interval highlight).</summary>
  TChartMarkArea = record
    XMin: Double;     // domain X start
    XMax: Double;     // domain X end
    Text: string;     // top center label
    Color: TChartColor;  // shading color (semi-transparent recommended)
  end;

  /// <summary>One visualMap piecewise legend item: color swatch + label (e.g. '200 - 300').</summary>
  TChartVisualMapPiece = record
    Color: TChartColor;
    Text: string;
  end;

  /// <summary>graphic element: a text block or ribbon at an arbitrary position (ECharts graphic text). X01/Y01 =
/// normalized anchor.</summary>
  TChartGraphic = record
    Text: string;
    X01: Double;
    Y01: Double;
    HAlign: TChartTextAlign;   // text alignment relative to the anchor
    RotationDeg: Double;    // rotation (degrees)
    Color: TChartColor;
    BgColor: TChartColor;
    BorderColor: TChartColor;
    HasBg: Boolean;
    Opacity: Double;        // overall opacity 0..1 (ECharts style.opacity). Multiplied into the color alpha.
    FontSize: Single;
    FontBold: Boolean;
  end;

  /// <summary>Axis label/value format callback. The renderer calls it for each tick to get the display string.
  /// Chart only defines the interface (independent of any particular engine such as JS), and the consumer (e.g.
  /// LumiChart's QuickJS bridge) implements and injects it. Used to call back JS formatter functions in the config at
  /// render time.</summary>
  IChartValueFormatter = interface
    ['{C7A3E2F1-4B8D-4E6A-9C1F-2D3E4F5A6B7C}']
    /// <summary>Converts the numeric value of a tick into a display string.</summary>
    /// <param name="AValue">Numeric value of the tick.</param>
    /// <param name="AIndex">Major tick index (0-based).</param>
    /// <param name="ADefault">Default label text computed by the engine: used as the fallback if formatting
    /// fails.</param>
    /// <returns>Label string to show.</returns>
    function FormatValue(AValue: Double; AIndex: Integer; const ADefault: string): string;
  end;

  /// <summary>Axis specification: range (AutoRange) + TeeChart-style axis style (line, ticks, grid, labels, title).
  /// If AutoRange=True, the range is computed from the data at render time and written back.</summary>
  TChartAxisSpec = class
  private
    FAutoRange: Boolean;
    FAxisType: TChartAxisType;
    FCategories: TArray<string>;
    FBreaks: TArray<Double>;
    FInverse: Boolean;
    FPosition: TChartAxisPosition;
    FRangeMax: Double;
    FRangeMin: Double;

    // axis line (pen)
    FLineColor: TChartColor;
    FLineWidth: Single;
    FShowLine: Boolean;

    // tick marks
    FMinorTickLength: Single;
    FShowMinorTicks: Boolean;
    FShowTicks: Boolean;
    FTickColor: TChartColor;
    FTickLength: Single;
    FTicksInner: Boolean;
    FTickWidth: Single;

    // grid lines
    FGridColor: TChartColor;
    FGridStyle: TChartGridStyle;
    FGridWidth: Single;
    FShowGrid: Boolean;
    FShowMinorGrid: Boolean;

    // labels
    FLabelAngle: Single;
    FLabelBold: Boolean;
    FLabelColor: TChartColor;
    FLabelFontName: string;
    FLabelFontSize: Single;
    FShowLabels: Boolean;
    FLabelsInside: Boolean;
    FIntegerTicks: Boolean;
    FLabelInterval: Integer;
    FLabelFormat: string;
    FTickFormat: string;
    FTickUnit: TChartTickUnit;

    // title
    FTitle: string;
    FTitleBold: Boolean;
    FTitleColor: TChartColor;
    FTitleFontName: string;
    FTitleFontSize: Single;

    // label format callback (optional): injected by the consumer. If nil, static text/LabelFormat is used.
    FLabelFormatter: IChartValueFormatter;
    FTicks: TArray<TChartTick>;
  public
    constructor Create;

    /// <summary>If True, the domain is computed automatically from the data. Calling SetRange makes it False.</summary>
    property AutoRange: Boolean read FAutoRange write FAutoRange;
    /// <summary>Axis type (linear, log, date, category).</summary>
    property AxisType: TChartAxisType read FAxisType write FAxisType;
    /// <summary>Category axis labels. When AxisType=cpatCategory, shown at the integer positions 0..N-1.</summary>
    property Categories: TArray<string> read FCategories write FCategories;
    /// <summary>Axis break mark positions (domain X). Draws a zigzag mark at gap boundaries (non-trading time and so
/// on) (ECharts xAxis.breaks).</summary>
    property Breaks: TArray<Double> read FBreaks write FBreaks;
    /// <summary>If True, reverses the axis direction (larger values on the opposite side). ECharts
/// yAxis.inverse.</summary>
    property Inverse: Boolean read FInverse write FInverse;
    /// <summary>Where the axis is drawn (bottom/top/left/right).</summary>
    property Position: TChartAxisPosition read FPosition write FPosition;
    /// <summary>Domain maximum given to SetRange.</summary>
    property RangeMax: Double read FRangeMax write FRangeMax;
    /// <summary>Domain minimum given to SetRange.</summary>
    property RangeMin: Double read FRangeMin write FRangeMin;

    /// <summary>Show the axis line.</summary>
    property ShowLine: Boolean read FShowLine write FShowLine;
    /// <summary>Axis line color.</summary>
    property LineColor: TChartColor read FLineColor write FLineColor;
    /// <summary>Axis line thickness (px).</summary>
    property LineWidth: Single read FLineWidth write FLineWidth;

    /// <summary>Show tick marks.</summary>
    property ShowTicks: Boolean read FShowTicks write FShowTicks;
    /// <summary>Tick mark color.</summary>
    property TickColor: TChartColor read FTickColor write FTickColor;
    /// <summary>Tick mark thickness (px).</summary>
    property TickWidth: Single read FTickWidth write FTickWidth;
    /// <summary>Major tick length (px).</summary>
    property TickLength: Single read FTickLength write FTickLength;
    /// <summary>If True, ticks point into the plot (InnerTick); if False, outward.</summary>
    property TicksInner: Boolean read FTicksInner write FTicksInner;
    /// <summary>Show minor ticks.</summary>
    property ShowMinorTicks: Boolean read FShowMinorTicks write FShowMinorTicks;
    /// <summary>Minor tick length (px).</summary>
    property MinorTickLength: Single read FMinorTickLength write FMinorTickLength;

    /// <summary>Show major grid lines.</summary>
    property ShowGrid: Boolean read FShowGrid write FShowGrid;
    /// <summary>Grid line color.</summary>
    property GridColor: TChartColor read FGridColor write FGridColor;
    /// <summary>Grid line thickness (px).</summary>
    property GridWidth: Single read FGridWidth write FGridWidth;
    /// <summary>Grid line style (solid/dashed/dotted).</summary>
    property GridStyle: TChartGridStyle read FGridStyle write FGridStyle;
    /// <summary>Show minor grid lines.</summary>
    property ShowMinorGrid: Boolean read FShowMinorGrid write FShowMinorGrid;

    /// <summary>Show tick labels.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>Whether to keep the name of the (vertical) value axis within the height of the plot (off by default). A
    ///   name that hangs over the end is pushed inward so that it does not overlap the names of areas stacked against
    ///   it above and below.</summary>
    property LabelsInside: Boolean read FLabelsInside write FLabelsInside;
    /// <summary>Label color.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>Label font name.</summary>
    property LabelFontName: string read FLabelFontName write FLabelFontName;
    /// <summary>Label font size (pt).</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>Bold labels.</summary>
    property LabelBold: Boolean read FLabelBold write FLabelBold;
    /// <summary>Label rotation angle (°). Useful when X axis labels overlap.</summary>
    property LabelAngle: Single read FLabelAngle write FLabelAngle;
    /// <summary>
    ///   Numeric tick label format (FormatFloat mask, e.g. '#,##0', '#,##0.00'). An empty string means the default
    ///   format. Not applied to category or date axes (numeric axes only).
    /// </summary>
    property TickFormat: string read FTickFormat write FTickFormat;
    /// <summary>Label template (ECharts axisLabel.formatter). Replaces '{value}' with the tick text (e.g. '{value}
/// km'). Empty = as it is.</summary>
    property LabelFormat: string read FLabelFormat write FLabelFormat;
    /// <summary>The string actually drawn at a tick: applies LabelFormat, and if there is a LabelFormatter its result
    /// takes priority. Drawing and margin measurement of all four axes use this function.</summary>
    /// <param name="AValue">Numeric value of the tick.</param>
    /// <param name="AIndex">Major tick index (0-based).</param>
    /// <param name="AText">Tick text made by the scale.</param>
    function LabelText(AValue: Double; AIndex: Integer; const AText: string): string;
    /// <summary>Unit abbreviation of numeric tick values (none/auto/K/M/B).</summary>
    property TickUnit: TChartTickUnit read FTickUnit write FTickUnit;
    /// <summary>If True, limits the tick interval to integers (≥1): prevents 0.5-step labels on an integer data
/// axis.</summary>
    property IntegerTicks: Boolean read FIntegerTicks write FIntegerTicks;
    /// <summary>Number of categories to skip between category labels (ECharts axisLabel.interval). 0=all, 1=every
    /// other, -1 (default)=automatic so that they do not overlap.</summary>
    property LabelInterval: Integer read FLabelInterval write FLabelInterval;

    /// <summary>Axis title (not shown if empty).</summary>
    property Title: string read FTitle write FTitle;
    /// <summary>Title color.</summary>
    property TitleColor: TChartColor read FTitleColor write FTitleColor;
    /// <summary>Title font name.</summary>
    property TitleFontName: string read FTitleFontName write FTitleFontName;
    /// <summary>Title font size (pt).</summary>
    property TitleFontSize: Single read FTitleFontSize write FTitleFontSize;
    /// <summary>Bold title.</summary>
    property TitleBold: Boolean read FTitleBold write FTitleBold;
    /// <summary>Label value format callback. When set, the renderer calls it for each major tick to get the display
    /// string (takes priority over the static LabelFormat). Unused if nil.</summary>
    property LabelFormatter: IChartValueFormatter read FLabelFormatter write FLabelFormatter;

    /// <summary>Sets the tick positions and texts directly. If empty (default), the axis chooses. Use it when positions
/// are uneven, like the dates of a bar-number axis.</summary>
    property Ticks: TArray<TChartTick> read FTicks write FTicks;

    /// <summary>Sets the range explicitly (turns off AutoRange).</summary>
    procedure SetRange(AMin, AMax: Double);
  end;

  /// <summary>Margin outside the plot area (px).</summary>
  TChartMargin = record
    Left: Single;
    Top: Single;
    Right: Single;
    Bottom: Single;
  end;

  /// <summary>layout: all presentation elements other than data (Phase 1 minimum).</summary>
  TChartLayout = class
  private
    FAutoMargin: Boolean;
    FAxisColor: TChartColor;
    FColorway: TArray<TChartColor>;
    FGridColor: TChartColor;
    FLabelColor: TChartColor;
    FLabelFontName: string;
    FMargin: TChartMargin;
    FPaperColor: TChartColor;
    FPlotColor: TChartColor;
    FOuterMargin: TChartMargin;
    FMinMargin: TChartMargin;
    FShowBorder: Boolean;
    FBorderColor: TChartColor;
    FBorderWidth: Single;
    FLegendOrientation: TChartLegendOrientation;
    FLegendPosition: TChartLegendPosition;
    FLegendColor: TChartColor;
    FLegendFontName: string;
    FLegendFontSize: Single;
    FLegendBorderColor: TChartColor;
    FLegendBorderWidth: Single;
    FAnimation: Boolean;
    FDrawMode: Boolean;
    FDraggable: Boolean;
    FDataZoomEnd: Double;
    FDataZoomStart: Double;
    FMarkAreas: TList<TChartMarkArea>;
    FMarkLines: TList<TChartMarkLine>;
    FMarkPoints: TList<TChartMarkPoint>;
    FScene3D: TChartScene3DSpec;
    FGraphics: TArray<TChartGraphic>;
    FShowDataZoom: Boolean;
    FSplitArea: Boolean;
    FToolboxTools: TArray<string>;
    FAxisPointer: Boolean;
    FAxisPointerShadow: Boolean;
    FMatrixMode: Boolean;
    FMatrixCorner: string;
    FMatrixBreakRow: Integer;
    FMatrixCols: TArray<string>;
    FMatrixRows: TArray<string>;
    FVisualMapPieces: TArray<TChartVisualMapPiece>;
    FShowAxes: Boolean;
    FShowLegend: Boolean;
    FTitle: string;
    FSubtitle: string;
    FTitleAlign: TChartTextAlign;
    FTitleColor: TChartColor;
    FTitleFontName: string;
    FTitleFontSize: Single;
    FTitleBold: Boolean;
    FTitleItemGap: Single;
    FTitleTop: Single;
    FSubtitleColor: TChartColor;
    FSubtitleFontName: string;
    FSubtitleFontSize: Single;
    FCss: string;
    FXAxis: TChartAxisSpec;
    FXAxisTop: TChartAxisSpec;
    FYAxis: TChartAxisSpec;
    FYAxisRight: TChartAxisSpec;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Adds a reference line (markLine): a reference line across the plot.</summary>
    procedure AddMarkLine(ADir: TChartMarkLineDir; AValue: Double; const AText: string; AColor: TChartColor;
      APos: TChartMarkLabelPos = mlpEnd);
    /// <summary>Adds a segment markLine: a dashed line + arrow + label between the domain coordinates (AX1,AY1) and
/// (AX2,AY2).</summary>
    procedure AddMarkSegment(AX1, AY1, AX2, AY2: Double; const AText: string; AColor: TChartColor;
      APos: TChartMarkLabelPos = mlpEnd);

    /// <summary>Adds a mark point (markPoint): a pin marker + label at the data coordinates (AX,AY).</summary>
    procedure AddMarkPoint(AX, AY: Double; const AText: string; AColor: TChartColor);

    /// <summary>Adds a mark area (markArea): shades the interval [AXMin,AXMax] + a label at the top.</summary>
    procedure AddMarkArea(AXMin, AXMax: Double; const AText: string; AColor: TChartColor);

    /// <summary>Reference line (markLine) list: rendered above the traces.</summary>
    property MarkLines: TList<TChartMarkLine> read FMarkLines;

    /// <summary>Mark point (markPoint) list: rendered as pins above the traces.</summary>
    property MarkPoints: TList<TChartMarkPoint> read FMarkPoints;

    /// <summary>Mark area (markArea) list: rendered as shading behind the traces.</summary>
    property MarkAreas: TList<TChartMarkArea> read FMarkAreas;

    /// <summary>Enables the animation that draws lines and areas from left to right on load (ECharts animation, default
/// True).</summary>
    property Animation: Boolean read FAnimation write FAnimation;
    /// <summary>Add-point-by-click (pen) mode: clicking the plot adds a point to the first line, double-click turns it
/// off.</summary>
    property DrawMode: Boolean read FDrawMode write FDrawMode;
    /// <summary>Data point drag mode: pressing near a point and dragging moves that point's X/Y to the cursor position
/// (ECharts draggable).</summary>
    property Draggable: Boolean read FDraggable write FDraggable;
    /// <summary>X axis splitArea: alternating vertical background bands (ECharts xAxis.splitArea.show).</summary>
    property SplitArea: Boolean read FSplitArea write FSplitArea;
    /// <summary>Whether to show the dataZoom slider at the bottom (ECharts dataZoom type:slider).</summary>
    property ShowDataZoom: Boolean read FShowDataZoom write FShowDataZoom;
    /// <summary>Start of the dataZoom selection window (0..100).</summary>
    property DataZoomStart: Double read FDataZoomStart write FDataZoomStart;
    /// <summary>End of the dataZoom selection window (0..100).</summary>
    property DataZoomEnd: Double read FDataZoomEnd write FDataZoomEnd;

    /// <summary>visualMap piecewise legend items (swatches on the right). Not shown if empty.</summary>
    property VisualMapPieces: TArray<TChartVisualMapPiece> read FVisualMapPieces write FVisualMapPieces;

    /// <summary>graphic elements (text/ribbons at arbitrary positions). ECharts graphic component.</summary>
    property Graphics: TArray<TChartGraphic> read FGraphics write FGraphics;

    /// <summary>List of toolbox tool icon names (dataZoom/restore/saveAsImage/dataView/magicType).
    /// Not shown if empty. Rendered as static icons at the top right of the plot (ECharts toolbox
    /// component).</summary>
    property ToolboxTools: TArray<string> read FToolboxTools write FToolboxTools;

    /// <summary>Axis pointer (axisPointer): on hover shows a vertical crosshair line + the X axis category label (ECharts
    /// tooltip.trigger='axis'/axisPointer). For interaction only (does not appear in static rendering).</summary>
    property AxisPointer: Boolean read FAxisPointer write FAxisPointer;
    /// <summary>axisPointer type='shadow': on hover a gray band of category width instead of a line (ECharts bar
/// default).</summary>
    property AxisPointerShadow: Boolean read FAxisPointerShadow write FAxisPointerShadow;

    /// <summary>matrix sparkline mode: places SubPlots in table cells and renders grid lines, headers, row labels and
/// the Break row.</summary>
    property MatrixMode: Boolean read FMatrixMode write FMatrixMode;
    /// <summary>Label of the top left corner of the matrix (e.g. 'Time').</summary>
    property MatrixCorner: string read FMatrixCorner write FMatrixCorner;
    /// <summary>Index of the merged Break row of the matrix (-1=none). That row is a 'Break' text span without
/// cells.</summary>
    property MatrixBreakRow: Integer read FMatrixBreakRow write FMatrixBreakRow;
    /// <summary>matrix column headers (e.g. Mon..Fri).</summary>
    property MatrixCols: TArray<string> read FMatrixCols write FMatrixCols;
    /// <summary>matrix row labels (e.g. time of day).</summary>
    property MatrixRows: TArray<string> read FMatrixRows write FMatrixRows;

    /// <summary>3D scene: camera and aspect ratio (applied only to 3D traces).</summary>
    property Scene3D: TChartScene3DSpec read FScene3D write FScene3D;

    /// <summary>If True (default), measures the tick label sizes and computes the margins automatically (only when
/// ShowAxes).</summary>
    property AutoMargin: Boolean read FAutoMargin write FAutoMargin;
    /// <summary>Color of axis lines and tick marks.</summary>
    property AxisColor: TChartColor read FAxisColor write FAxisColor;
    /// <summary>Override of the series cycle palette. If empty the default COLORWAY is used. Filled by the ECharts root
/// color array.</summary>
    property Colorway: TArray<TChartColor> read FColorway write FColorway;
    /// <summary>Grid line color.</summary>
    property GridColor: TChartColor read FGridColor write FGridColor;
    /// <summary>Tick label color.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>Font of the labels attached to data (bar values, pie, treemap and so on). If empty,
/// <c>XAxis.LabelFontName</c>.</summary>
    property LabelFontName: string read FLabelFontName write FLabelFontName;
    /// <summary>Margins outside the plot area (left, top, right, bottom).</summary>
    property Margin: TChartMargin read FMargin write FMargin;
    /// <summary>Color outside the plot area (the whole background).</summary>
    property PaperColor: TChartColor read FPaperColor write FPaperColor;
    /// <summary>Plot area background color.</summary>
    property PlotColor: TChartColor read FPlotColor write FPlotColor;
    /// <summary>Chart outer margin: space (px) between the control edge and the content (title, plot, border). Default
/// 0. chart.margin of ECharts/Highcharts.</summary>
    property OuterMargin: TChartMargin read FOuterMargin write FOuterMargin;
    /// <summary>Minimum (px) of the automatic margin (room for axis names and ticks). Default 0. Used to align the left
/// and right of plots stacked vertically (Charting.Panes).</summary>
    property MinMargin: TChartMargin read FMinMargin write FMinMargin;
    /// <summary>Whether to draw the chart border (the content rectangle inside the outer margin). Default
/// False.</summary>
    property ShowBorder: Boolean read FShowBorder write FShowBorder;
    /// <summary>Chart border color.</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>Chart border thickness (px, default 1).</summary>
    property BorderWidth: Single read FBorderWidth write FBorderWidth;
    /// <summary>Show axis lines, grid and tick labels (default True).</summary>
    property ShowAxes: Boolean read FShowAxes write FShowAxes;
    /// <summary>Show the legend (default True).</summary>
    property ShowLegend: Boolean read FShowLegend write FShowLegend;
    /// <summary>Chart title (not shown if empty): rendered in the top band.</summary>
    property Title: string read FTitle write FTitle;
    /// <summary>Chart subtitle (below the title, in small text).</summary>
    property Subtitle: string read FSubtitle write FSubtitle;
    /// <summary>Title alignment (centered by default). Maps ECharts title.left.</summary>
    property TitleAlign: TChartTextAlign read FTitleAlign write FTitleAlign;
    /// <summary>Title text color.</summary>
    property TitleColor: TChartColor read FTitleColor write FTitleColor;
    /// <summary>Title font name.</summary>
    property TitleFontName: string read FTitleFontName write FTitleFontName;
    /// <summary>Title font size (pt).</summary>
    property TitleFontSize: Single read FTitleFontSize write FTitleFontSize;
    /// <summary>Bold title.</summary>
    property TitleBold: Boolean read FTitleBold write FTitleBold;
    /// <summary>Vertical gap between title and subtitle (px, default 2). ECharts title.itemGap.</summary>
    property TitleItemGap: Single read FTitleItemGap write FTitleItemGap;
    /// <summary>Additional top offset of the title band (px, default 0). ECharts title.top (number). Pushes the band
/// down and the plot moves down by as much.</summary>
    property TitleTop: Single read FTitleTop write FTitleTop;
    /// <summary>Subtitle text color.</summary>
    property SubtitleColor: TChartColor read FSubtitleColor write FSubtitleColor;
    /// <summary>Subtitle font name.</summary>
    property SubtitleFontName: string read FSubtitleFontName write FSubtitleFontName;
    /// <summary>Subtitle font size (pt).</summary>
    property SubtitleFontSize: Single read FSubtitleFontSize write FSubtitleFontSize;
    /// <summary>Chart CSS stylesheet (selector based). After parsing, it is interpreted into element fields and applied
/// before rendering.</summary>
    property Css: string read FCss write FCss;
    /// <summary>Legend position (relative to a plot corner, default top left).</summary>
    property LegendPosition: TChartLegendPosition read FLegendPosition write FLegendPosition;
    /// <summary>Direction of the legend items (default horizontal).</summary>
    property LegendOrientation: TChartLegendOrientation read FLegendOrientation write FLegendOrientation;
    /// <summary>Legend text color. CSS <c>.legend { color }</c>.</summary>
    property LegendColor: TChartColor read FLegendColor write FLegendColor;
    /// <summary>Legend font name. CSS <c>.legend { font-family }</c>.</summary>
    property LegendFontName: string read FLegendFontName write FLegendFontName;
    /// <summary>Legend font size (pt, default 11). CSS <c>.legend { font-size }</c>.</summary>
    property LegendFontSize: Single read FLegendFontSize write FLegendFontSize;
    /// <summary>Legend border color. CSS <c>.legend { border-color }</c>.</summary>
    property LegendBorderColor: TChartColor read FLegendBorderColor write FLegendBorderColor;
    /// <summary>Legend border thickness (px, default 1). CSS <c>.legend { border-width }</c>.</summary>
    property LegendBorderWidth: Single read FLegendBorderWidth write FLegendBorderWidth;
    /// <summary>Horizontal axis (primary): at the top if Position=cpapTop.</summary>
    property XAxis: TChartAxisSpec read FXAxis;
    /// <summary>Secondary horizontal axis: used when a trace sets HAxis=chaTop. At the top, or at the bottom if the
/// primary axis is at the top.</summary>
    property XAxisTop: TChartAxisSpec read FXAxisTop;
    /// <summary>Left vertical axis (primary).</summary>
    property YAxis: TChartAxisSpec read FYAxis;
    /// <summary>Right vertical axis (secondary): used when a trace sets VAxis=cvaRight.</summary>
    property YAxisRight: TChartAxisSpec read FYAxisRight;
  end;

  /// <summary>Complete specification of one chart. Owns data (trace list) and layout.</summary>
  TChartFigure = class
  private
    FData: TObjectList<TChartTrace>;
    FLayout: TChartLayout;
    FPanelRect01: TRectF;
    FSubPlots: TObjectList<TChartFigure>;
    /// <summary>Common creation of low/high range traces (barrange/dumbbell): X+Finance.Low/High+position axis
/// padding.</summary>
    function MakeRangeTrace(const ATraceType: string; const AX, ALow, AHigh: TArray<Double>;
      const AName: string): TChartTrace;
    /// <summary>Redistributes a common maximum among the radar traces that have no scale set.</summary>
    procedure ShareRadarScale;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Helper that creates, adds and returns a scatter trace.</summary>
    function AddScatter(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>effectScatter: scatter with ripple animation. TChart cycles the phase with a timer.</summary>
    function AddEffectScatter(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>graph: node-link network (force layout). ASources/ATargets = node pairs of edges, ALabels = node
/// labels.</summary>
    function AddGraph(const ASources, ATargets: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>scatterGL: large scatter (CPU pixel buffer density rendering). Supports hundreds of thousands of
/// points.</summary>
    function AddScatterGL(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>linesGL: large line bundle. AX/AY are flat arrays of polylines separated by NaN.</summary>
    function AddLinesGL(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>graphGL: large network. ASources and ATargets are the numbers (from 0) of the start and end node of each
/// edge.</summary>
    function AddGraphGL(const ASources, ATargets: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>map: choropleth map. AGeoJson = GeoJSON, ANames/AValues = feature name → value, AColorscale =
/// colors.</summary>
    function AddMap(const AGeoJson: string; const ANames: TArray<string> = nil;
      const AValues: TArray<Double> = nil; const AColorscale: string = 'Viridis'): TChartTrace;
    /// <summary>FastLine: large line. lines mode + Decimate (pixel column min/max downsampling) on.</summary>
    function AddFastLine(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Helper that creates, adds and returns a bar trace.</summary>
    function AddBar(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Horizontal bar: APositions (categories, Y axis) × AValues (values, X axis).
/// Orientation=cpoHorizontal.</summary>
    function AddBarH(const APositions, AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Stacked bars: creates bar traces by stacking each series of ASeries over a common X. Horizontal if
    /// AHorizontal. Colors cycle through the colorway. Returns the array of created traces.</summary>
    function AddBarStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil; AHorizontal: Boolean = False): TArray<TChartTrace>;
    /// <summary>100% stacked bars: at each position the sum of the series is taken as 100 and stacked. The value axis is
/// 0~100 and the ticks get %.</summary>
    /// <remarks>Warning: a position whose sum is 0 or less is all 0 (there is nothing to divide). Negative values
    /// count as 0, because this is a picture about shares.</remarks>
    function AddBarStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil; AHorizontal: Boolean = False): TArray<TChartTrace>;
    /// <summary>Stacked areas: area traces stacking ASeries in order over a common X. Colors cycle through the
/// colorway.</summary>
    function AddAreaStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TArray<TChartTrace>;
    /// <summary>100% stacked areas: at each position the sum is taken as 100 and stacked. The Y axis is 0~100 and the
/// ticks get %.</summary>
    function AddAreaStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TArray<TChartTrace>;
    /// <summary>Helper that creates, adds and returns an area trace.</summary>
    function AddArea(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Horizontal area: APositions (Y axis) × AValues (X axis, baseline x=0).
/// Orientation=cpoHorizontal.</summary>
    function AddAreaH(const APositions, AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Helper that creates, adds and returns a bubble trace (scatter markers + per-point size).</summary>
    function AddBubble(const AX, AY, ASizes: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Helper that creates, adds and returns a pie trace (sectors proportional to values).</summary>
    function AddPie(const AValues: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>radar: multi-axis radar. AValues = value per axis, ALabels = axis names.</summary>
    /// <param name="AAxisMax">Maximum per axis. If given, all radar traces are drawn on the same axis scale
    /// (min..max).</param>
    /// <param name="AAxisMin">Minimum per axis (0 for missing axes). Used only when AAxisMax exists.</param>
    /// <remarks>
    ///   Warning: the axis scale is stored in the trace's <c>X</c> (maximum) and <c>Base</c> (minimum). Without
    ///   AAxisMax, all radar traces with no scale set (empty <c>Base</c>) share one common maximum (the maximum of all
    ///   values +15%), so that two series can be compared on one scale. It is refitted on each addition.
    /// </remarks>
    function AddRadar(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      const AAxisMax: TArray<Double> = nil; const AAxisMin: TArray<Double> = nil): TChartTrace;
    /// <summary>tree: node-link hierarchy diagram. AParents[i] = parent node index (-1=root), ALabels = node
/// labels.</summary>
    function AddTree(const AParents: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>themeRiver: stream graph. AX = time points, ASeries[i][j] = series value, ANames = series
/// names.</summary>
    function AddThemeRiver(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TChartTrace;
    /// <summary>histogram: bins AData into ABins intervals and creates, adds and returns a bar trace.</summary>
    function AddHistogram(const AData: TArray<Double>; ABins: Integer = 10;
      const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns an error bar trace (points + vertical Y error bars).</summary>
    function AddErrorBars(const AX, AY, AErrorY: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>barrange: a range bar ALow~AHigh at each X position (floating bar). Temperatures, ranges and so
/// on.</summary>
    function AddBarRange(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>lollipop: a stem line from each X position down to 0 + a circle at the end. An ink-saving alternative to
/// bars.</summary>
    function AddLollipop(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>equalizer: vertical bars filled in LED segments. X = position, AY = value.</summary>
    function AddEqualizer(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>wing: mirrored paired bars (population pyramid). APositions = categories (Y), ALeft/ARight = left and
/// right sizes.</summary>
    function AddWing(const APositions, ALeft, ARight: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bump: line of rank changes (Y axis reversed automatically). AX = time points, ARanks = ranks (1 on top).
/// Call repeatedly for several entities.</summary>
    function AddBump(const AX, ARanks: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>arearange: fills the band between ALow and AHigh along X (confidence interval, min and max).</summary>
    function AddAreaRange(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>dumbbell: ALow~AHigh at each X position as a connecting line + circles at both ends (before/after
/// comparison, gap).</summary>
    function AddDumbbell(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a candlestick trace (O/H/L/C).</summary>
    function AddCandlestick(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a polygon trace (closed polygon).</summary>
    function AddPolygon(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>geosvg trace: rasterizes an SVG map (XML) into the plot area with ThorVG.</summary>
    function AddGeoSvg(const ASvgData: string; const AName: string = ''): TChartTrace;
    /// <summary>custom trace: based on running renderItem (JS). AX/AY are for autorange (dim0/dim1),
    /// ARenderItemJS/ADataJson are run with SCQuickJS at render time.</summary>
    function AddCustom(const AX, AY: TArray<Double>; const ARenderItemJS, ADataJson, APreambleJS, ADataExpr: string;
      const ACoordSys: string = ''; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns an arrow/quiver trace (vector field).</summary>
    function AddArrows(const AX, AY, AU, AV: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a waterfall trace (increment bars).</summary>
    function AddWaterfall(const AX, ADeltas: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Sparkline: one line without axes, legend or margins. A small picture to put in a table cell or card. A
/// dot is drawn at the last value.</summary>
    /// <remarks>Warning: turns off the figure's axes and legend and removes margins: do not mix it with other traces
    /// in one figure.</remarks>
    function AddSparkline(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Radial bars: one round ring per value (the outermost is the first value). Turns clockwise from 12
/// o'clock by the value.</summary>
    /// <param name="AMax">Value of a full ring. If 0 or less (default), the largest of the values.</param>
    function AddRadialBar(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      AMax: Double = 0): TChartTrace;
    /// <summary>Creates, adds and returns a funnel trace (stack of horizontal bars proportional to values).</summary>
    function AddFunnel(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>gantt trace: horizontal task bars. AStarts/AEnds = start and end (X), ARows = row (Y).
    /// ALabels = label inside the bar (optional), AMids = split point of two-color segments (optional, within
    /// start~end). Y/X ranges are automatic.</summary>
    function AddGantt(const AStarts, AEnds, ARows: TArray<Double>; const AName: string = '';
      const ALabels: TArray<string> = nil; const AMids: TArray<Double> = nil): TChartTrace;
    /// <summary>Creates, adds and returns a heatmap trace (Z matrix + colorscale).</summary>
    function AddHeatmap(const AZ: TArray<TArray<Double>>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a box plot trace (raw data set per position).</summary>
    function AddBoxPlot(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a violin trace (raw data set per position, KDE shape).</summary>
    function AddViolin(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a polar/radar trace (angle °, radius).</summary>
    function AddPolar(const AThetaDeg, ARadius: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>polar bar trace: angle index, end radius values, start radius values (stack). Color assignment (alpha 0 =
/// transparent spacer, skipped in rendering).</summary>
    function AddPolarBar(const AAngleIdx, AValues, ABase: TArray<Double>;
      AColor: TChartColor; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a semicircular (180 degree) gauge trace (value, range).</summary>
    function AddGauge(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a circular (270 degree) gauge trace.</summary>
    function AddGaugeCircular(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a linear (horizontal bar) gauge trace.</summary>
    function AddGaugeLinear(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>bullet gauge: AMeasure value bar + ATarget target marker + [AMin,AMax] range.
    /// Qualitative bands are set with Gauge.Segments of the returned trace. For KPI dashboards.</summary>
    function AddBulletGauge(AMeasure, ATarget, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>indicator: single-number KPI widget (value + title). Creates, adds and returns it.</summary>
    function AddIndicator(AValue: Double; const ATitle: string = ''): TChartTrace;
    /// <summary>indicator + change: compares the value with a reference value (▲/▼). Creates, adds and returns
/// it.</summary>
    function AddIndicatorDelta(AValue, AReference: Double; const ATitle: string = ''): TChartTrace;
    /// <summary>carpet: Cartesian X/Y grid of the (a,b) grid ([a row][b column]). Renders constant a and b grid
/// lines.</summary>
    function AddCarpet(const AXGrid, AYGrid: TArray<TArray<Double>>;
      const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a ternary trace (three components a/b/c).</summary>
    function AddTernary(const AA, AB, AC: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a treemap trace (tiles proportional to values).</summary>
    function AddTreemap(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Hierarchical treemap: renders nested rectangles from parent indexes (-1=root) + values +
/// labels.</summary>
    function AddTreemapTree(const AParents, AValues: TArray<Double>;
      const ALabels: TArray<string>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a sunburst trace (ring segments proportional to values).</summary>
    function AddSunburst(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Hierarchical sunburst: renders nested rings from parent indexes (-1=root) + values + labels.</summary>
    function AddSunburstTree(const AParents, AValues: TArray<Double>;
      const ALabels: TArray<string>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns an icicle trace (horizontal split proportional to values).</summary>
    function AddIcicle(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a contour trace (contour lines of a Z grid).</summary>
    function AddContour(const AZ: TArray<TArray<Double>>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns an image trace (grid of pixel colors).</summary>
    function AddImage(const APixels: TArray<TArray<TChartColor>>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a table trace (header + cells).</summary>
    function AddTable(const AHeaders: TArray<string>;
      const ACells: TArray<TArray<string>>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a calendar heatmap trace (daily values).</summary>
    function AddCalendar(const AValues: TArray<Double>;
      const AColorscale: string = 'Greens'; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a beeswarm trace (raw data set per position).</summary>
    function AddBeeswarm(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>2D density (2D histogram): bins the (X,Y) points into a grid and creates, adds and returns a heatmap
/// trace.</summary>
    function AddDensity2D(const AX, AY: TArray<Double>; ABinsX: Integer = 20; ABinsY: Integer = 20;
      const AColorscale: string = 'Hot'; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns parallel coordinates from per-dimension value arrays
/// (ADims[d][record]).</summary>
    function AddParallelCoords(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a splom (scatter plot matrix) from per-dimension value arrays.</summary>
    function AddSplom(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a sankey from links (source/target node indexes, value) + node
/// labels.</summary>
    function AddSankey(const ASources, ATargets, AValues: TArray<Double>;
      const ANodeLabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns a smith chart from normalized impedance (AResistance=r,
/// AReactance=x).</summary>
    function AddSmith(const AResistance, AReactance: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>renko trace: closing price series + brick size. Sets the axis ranges automatically.</summary>
    function AddRenko(const APrices: TArray<Double>; ABoxSize: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>kagi trace: closing price series + reversal width. Sets the axis ranges automatically.</summary>
    function AddKagi(const APrices: TArray<Double>; AReversal: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>point&amp;figure trace: closing price series + box size. Sets the axis ranges automatically.</summary>
    function AddPointFigure(const APrices: TArray<Double>; ABoxSize: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>equivolume trace: O/H/L/C + volume (width). Sets the axis ranges automatically.</summary>
    function AddEquiVolume(const AOpen, AHigh, ALow, AClose, AVolume: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>darvas trace: closing price series (line + sideways boxes). Sets the axis ranges automatically.</summary>
    function AddDarvas(const APrices: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns an OHLC trace (bar-tick, O/H/L/C).</summary>
    function AddOHLC(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>Creates, adds and returns parallel categories from per-dimension category index arrays
/// (ADims[d][record]).</summary>
    /// <param name="ALabels">Dimension (axis) names.</param>
    /// <param name="ACategories">Category names per dimension (ACategories[d][category index]). Written next to the
    /// boxes.</param>
    function AddParallelCategories(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = '';
      const ACategories: TArray<TArray<string>> = nil): TChartTrace;
    /// <summary>Creates, adds and returns a surface 3D from a Z grid + optional X/Y axis coordinates +
/// colorscale.</summary>
    function AddSurface3D(const AZ: TArray<TArray<Double>>;
      const AX: TArray<Double> = nil; const AY: TArray<Double> = nil;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>scatter3d: creates, adds and returns an X/Y/Z point cloud.</summary>
    function AddScatter3D(const AX, AY, AZ: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>3D polyline: connects the points in order. Segments are sorted by depth. Uses the Line style.</summary>
    function AddLine3D(const AX, AY, AZ: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bubble3d: creates, adds and returns an X/Y/Z point cloud + per-point size.</summary>
    function AddBubble3D(const AX, AY, AZ, ASizes: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>mesh3d: creates, adds and returns vertices (X/Y/Z) + face indexes (I/J/K triangles).</summary>
    function AddMesh3D(const AX, AY, AZ, AFaceI, AFaceJ, AFaceK: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>cone: creates, adds and returns a 3D vector field (points X/Y/Z + vectors U/V/W).</summary>
    function AddCone3D(const AX, AY, AZ, AU, AV, AW: TArray<Double>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>bar3D: grid heights (AZ[row][col]) as 3D cube bars. Creates mesh3d boxes internally.</summary>
    function AddBar3D(const AZ: TArray<TArray<Double>>; const AName: string = ''): TChartTrace; overload;
    /// <summary>bar3D (stacked): the bottom of each cell starts at the offset ABaseZ[row][col] and stacks the height AZ
    /// (Stacked Bar3D). If ABaseZ is shorter than the cells, that cell is based at 0. The color is Fill.Color (single
    /// series color).</summary>
    function AddBar3D(const AZ, ABaseZ: TArray<TArray<Double>>; const AName: string = ''): TChartTrace; overload;
    /// <summary>bar3D (per-cell color): colors each cell individually with AColors[row][col] (image → bars). Base 0.
    /// Colors are stored in Marker.ColorArray (per vertex), and mesh3d applies them over colorscale or single
    /// color.</summary>
    function AddBar3D(const AZ: TArray<TArray<Double>>; const AColors: TArray<TArray<TChartColor>>;
      const AName: string = ''): TChartTrace; overload;
    /// <summary>bellcurve: creates a normal distribution curve as an area from the mean and standard deviation of AData
/// (source → curve automatically).</summary>
    function AddBellCurve(const AData: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>pareto: AValues as bars in descending order + cumulative % line (right axis). ALabels = categories.
/// Returns the bar trace.</summary>
    function AddPareto(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      const AName: string = ''): TChartTrace;
    /// <summary>trendline: adds the least squares regression line of (AX,AY) as a dashed line trace (scatter plot
/// overlay).</summary>
    function AddTrendline(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>wordcloud: places the AWords words in a spiral at sizes proportional to the AWeights weights. No
/// axes.</summary>
    function AddWordcloud(const AWords: TArray<string>; const AWeights: TArray<Double>;
      const AName: string = ''): TChartTrace;

    /// <summary>Trace list. Owned and freed by the Figure.</summary>
    property Data: TObjectList<TChartTrace> read FData;
    /// <summary>Presentation elements other than data (layout). Owned and freed by the Figure.</summary>
    property Layout: TChartLayout read FLayout;
    /// <summary>List of multi-grid subplots: if empty, a single plot (default). Each element is an independent
/// single-plot figure.</summary>
    property SubPlots: TObjectList<TChartFigure> read FSubPlots;
    /// <summary>When this figure is a subplot, the normalized (0..1) rectangle it occupies on the parent surface
/// (top/height and so on).</summary>
    property PanelRect01: TRectF read FPanelRect01 write FPanelRect01;
  end;

/// <summary>Computes the base values of each series of stacked bars: bases[s][i] = sum(series[0..s-1][i]).
/// The base of the first series is all 0. Negative values are accumulated as they are.</summary>
function StackBases(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
/// <summary>Shares with the sum of the series at each position taken as 100. Negatives count as 0, and a position
/// with sum 0 is all 0.
/// Rows of different lengths are fitted to the longest one (missing positions are 0).</summary>
function StackPercents(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;

implementation

{$REGION 'uses'}
uses
  Charting.GeoJson,
  Charting.Stats;
{$ENDREGION}

// NaN·±Inf 가 아니면 True
function IsFiniteValue(AValue: Double): Boolean; inline;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue));
end;

{$REGION 'TChartAxisSpec'}
constructor TChartAxisSpec.Create;
begin
  inherited Create;
  FAutoRange := True;
  FAxisType := cpatLinear;
  FPosition := cpapBottom;

  // 축선 — layout.AxisColor 기본과 같다
  FShowLine := True;
  FLineColor := Argb($FF444444);
  FLineWidth := 1;

  // 틱 — 길이 4, 바깥쪽
  FShowTicks := True;
  FTickColor := Argb($FF444444);
  FTickWidth := 1;
  FTickLength := 4;
  FTicksInner := False;
  FShowMinorTicks := False;
  FMinorTickLength := 2;

  // 격자 — layout.GridColor 기본과 같다
  FShowGrid := True;
  FGridColor := Argb($FFE5E5E5);
  FGridWidth := 1;
  FGridStyle := gsSolid;
  FShowMinorGrid := False;

  // 라벨 — 맑은 고딕 9, layout.LabelColor
  FShowLabels := True;
  FLabelColor := Argb($FF444444);
  FLabelFontName := DEFAULT_FONT_NAME;
  FLabelFontSize := DEFAULT_FONT_SIZE;
  FLabelBold := False;
  FLabelAngle := 0;
  FLabelInterval := -1;

  // 제목 — 기본 없음
  FTitle := '';
  FTitleColor := Argb($FF444444);
  FTitleFontName := DEFAULT_FONT_NAME;
  FTitleFontSize := 12;
  FTitleBold := False;
end;

function TChartAxisSpec.LabelText(AValue: Double; AIndex: Integer; const AText: string): string;
begin
  Result := AText;
  if FLabelFormat <> '' then
  begin
    Result := StringReplace(FLabelFormat, '{value}', AText, [rfReplaceAll]);
  end;

  if Assigned(FLabelFormatter) then
  begin
    Result := FLabelFormatter.FormatValue(AValue, AIndex, Result);
  end;
end;

procedure TChartAxisSpec.SetRange(AMin, AMax: Double);
begin
  FRangeMin := AMin;
  FRangeMax := AMax;
  FAutoRange := False;
end;
{$ENDREGION}

{$REGION 'TChartLayout'}
constructor TChartLayout.Create;
begin
  inherited Create;
  FAutoMargin := True;
  FAxisColor := Argb($FF444444);
  FGridColor := Argb($FFE5E5E5);
  FLabelColor := Argb($FF444444);
  FPaperColor := Argb($FFFFFFFF);
  FPlotColor := Argb($FFFFFFFF);
  FOuterMargin := Default(TChartMargin);   // 0,0,0,0
  FShowBorder := False;
  FBorderColor := Argb($FFCCCCCC);
  FBorderWidth := 1;
  FShowAxes := True;
  FShowLegend := True;
  FTitleAlign := ctaCenter;
  FTitleColor := Argb($FF222222);
  FTitleFontName := DEFAULT_FONT_NAME;
  FTitleFontSize := 15;
  FTitleBold := True;
  FTitleItemGap := 2;
  FTitleTop := 0;
  FSubtitleColor := Argb($FF888888);
  FSubtitleFontName := DEFAULT_FONT_NAME;
  FSubtitleFontSize := 10;
  FCss := '';
  FLegendPosition := cplpTopLeft;
  FLegendOrientation := cploHorizontal;
  FLegendColor := Argb($FF444444);        // LabelColor 기본과 같다
  FLegendFontName := DEFAULT_FONT_NAME;
  FLegendFontSize := 11;
  FLegendBorderColor := Argb($FFE5E5E5);  // GridColor 기본과 같다
  FLegendBorderWidth := 1;
  FScene3D := DefaultScene3DSpec;
  FMarkLines := TList<TChartMarkLine>.Create;
  FMarkPoints := TList<TChartMarkPoint>.Create;
  FMarkAreas := TList<TChartMarkArea>.Create;
  FShowDataZoom := False;
  FDataZoomStart := 0;
  FDataZoomEnd := 100;
  FToolboxTools := nil;
  FAxisPointer := False;
  FAxisPointerShadow := False;
  FDraggable := False;
  FMatrixMode := False;
  FMatrixCorner := '';
  FMatrixBreakRow := -1;
  FMatrixCols := nil;
  FMatrixRows := nil;
  FAnimation := False;   // 어댑터/앱이 명시적으로 켠다(정적 렌더 기본 off)

  FXAxis := TChartAxisSpec.Create;
  FXAxis.Position := cpapBottom;

  FYAxis := TChartAxisSpec.Create;
  FYAxis.Position := cpapLeft;

  // 보조축 — 트레이스가 지정할 때만 렌더(기본 미사용)
  FXAxisTop := TChartAxisSpec.Create;
  FXAxisTop.Position := cpapTop;

  FYAxisRight := TChartAxisSpec.Create;
  FYAxisRight.Position := cpapRight;
end;

destructor TChartLayout.Destroy;
begin
  FreeAndNil(FYAxisRight);
  FreeAndNil(FXAxisTop);
  FreeAndNil(FYAxis);
  FreeAndNil(FXAxis);
  FreeAndNil(FMarkAreas);
  FreeAndNil(FMarkPoints);
  FreeAndNil(FMarkLines);
  inherited;
end;

procedure TChartLayout.AddMarkLine(ADir: TChartMarkLineDir; AValue: Double; const AText: string; AColor: TChartColor;
  APos: TChartMarkLabelPos);
begin
  // 미대입 필드(X1..Y2 등)가 스택 가비지로 남지 않게 전체 초기화
  var LMark := Default(TChartMarkLine);
  LMark.Dir := ADir;
  LMark.Value := AValue;
  LMark.Text := AText;
  LMark.Color := AColor;
  LMark.LabelPos := APos;
  LMark.Width := 1;
  LMark.Dash := cpldDashed;
  LMark.HasArrow := True;
  FMarkLines.Add(LMark);
end;

procedure TChartLayout.AddMarkSegment(AX1, AY1, AX2, AY2: Double; const AText: string; AColor: TChartColor;
  APos: TChartMarkLabelPos);
begin
  var LMark := Default(TChartMarkLine);
  LMark.Dir := cpmlSegment;
  LMark.Value := 0;
  LMark.X1 := AX1;
  LMark.Y1 := AY1;
  LMark.X2 := AX2;
  LMark.Y2 := AY2;
  LMark.Text := AText;
  LMark.Color := AColor;
  LMark.LabelPos := APos;
  LMark.Width := 1;
  LMark.Dash := cpldDashed;
  LMark.HasArrow := True;
  FMarkLines.Add(LMark);
end;

procedure TChartLayout.AddMarkPoint(AX, AY: Double; const AText: string; AColor: TChartColor);
begin
  var LMP: TChartMarkPoint;
  LMP.X := AX;
  LMP.Y := AY;
  LMP.Text := AText;
  LMP.Color := AColor;
  FMarkPoints.Add(LMP);
end;

procedure TChartLayout.AddMarkArea(AXMin, AXMax: Double; const AText: string; AColor: TChartColor);
begin
  var LMA: TChartMarkArea;
  LMA.XMin := AXMin;
  LMA.XMax := AXMax;
  LMA.Text := AText;
  LMA.Color := AColor;
  FMarkAreas.Add(LMA);
end;
{$ENDREGION}

{$REGION 'TChartFigure'}
constructor TChartFigure.Create;
begin
  inherited Create;
  FData := TObjectList<TChartTrace>.Create(True);
  FLayout := TChartLayout.Create;
  FSubPlots := TObjectList<TChartFigure>.Create(True);
  FPanelRect01 := TRectF.Create(0, 0, 1, 1);
end;

destructor TChartFigure.Destroy;
begin
  FreeAndNil(FSubPlots);
  FreeAndNil(FLayout);
  FreeAndNil(FData);
  inherited;
end;

function TChartFigure.AddScatter(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddTrendline(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  var LSlope: Double;
  var LIntercept: Double;
  var LR2: Double;
  LinearRegression(AX, AY, LSlope, LIntercept, LR2);

  // 데이터 X 범위 [min, max] — NaN 제외
  var LMinX := Infinity;
  var LMaxX := NegInfinity;
  var LCount := Min(Length(AX), Length(AY));
  for var I := 0 to LCount - 1 do
  begin
    if (not IsNan(AX[I])) and (not IsNan(AY[I])) then
    begin
      LMinX := Min(LMinX, AX[I]);
      LMaxX := Max(LMaxX, AX[I]);
    end;
  end;

  if IsInfinite(LMinX) then
  begin
    // 유효 점 없음 — 빈 라인
    Result := TChartTrace.Create('scatter');
    Result.Name := AName;
    FData.Add(Result);
    Exit;
  end;

  // 2점 직선 — 파선(회귀선 관례).
  Result := TChartTrace.Create('scatter');
  Result.X := [LMinX, LMaxX];
  Result.Y := [LSlope * LMinX + LIntercept, LSlope * LMaxX + LIntercept];
  Result.Mode := cptmLines;
  Result.Line.Dash := cpldDashed;
  Result.Line.Width := 2;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddEffectScatter(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('effectscatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGraph(const ASources, ATargets: TArray<Double>;
  const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('graph');
  Result.X := Copy(ASources);        // 엣지 시작 노드 인덱스
  Result.Y := Copy(ATargets);        // 엣지 끝 노드 인덱스
  Result.Headers := Copy(ALabels);   // 노드 라벨(노드 수 결정)
  FData.Add(Result);
  // graph 는 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddScatterGL(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scattergl');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddLinesGL(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('linesgl');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGraphGL(const ASources, ATargets: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('graphgl');
  Result.X := Copy(ASources);        // 엣지 시작 노드 인덱스
  Result.Y := Copy(ATargets);        // 엣지 끝 노드 인덱스
  Result.Name := AName;
  FData.Add(Result);
  // 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddMap(const AGeoJson: string; const ANames: TArray<string>;
  const AValues: TArray<Double>; const AColorscale: string): TChartTrace;
begin
  Result := TChartTrace.Create('map');
  try
    Result.Geo.Shapes := TChartGeoShapes.Create(AGeoJson);   // 트레이스가 소유
  except
    // GeoJSON 파싱 예외 시 아직 FData 에 없는 트레이스가 누수되지 않게 정리 후 재발생.
    Result.Free;
    raise;
  end;

  Result.Headers := Copy(ANames);
  Result.Y := Copy(AValues);
  Result.Colorscale := AColorscale;
  FData.Add(Result);
  // map 은 자체 투영으로 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddFastLine(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  Result.Mode := cptmLines;
  Result.Decimate := True;
  FData.Add(Result);
end;

function TChartFigure.AddBar(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bar');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBarH(const APositions, AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bar');
  // 가로: 값은 X축, 위치(범주)는 Y축
  Result.X := Copy(AValues);
  Result.Y := Copy(APositions);
  Result.Orientation := cpoHorizontal;
  Result.Name := AName;
  FData.Add(Result);
end;

function StackBases(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
begin
  SetLength(Result, Length(ASeries));
  if Length(ASeries) = 0 then
  begin
    Exit;
  end;

  // ragged 입력 방어 — 첫 행이 아닌 최장 행 기준(짧은 행의 결측 슬롯은 누적 0 유지)
  var LN := 0;
  for var LRow in ASeries do
  begin
    if Length(LRow) > LN then
    begin
      LN := Length(LRow);
    end;
  end;
  // 누적합 — 첫 시리즈 base=0, 이후는 직전까지의 합
  var LRunning: TArray<Double>;
  SetLength(LRunning, LN);
  for var S := 0 to High(ASeries) do
  begin
    SetLength(Result[S], LN);
    for var I := 0 to LN - 1 do
    begin
      Result[S][I] := LRunning[I];
      if I < Length(ASeries[S]) then
      begin
        LRunning[I] := LRunning[I] + ASeries[S][I];
      end;
    end;
  end;
end;

function TChartFigure.AddBarStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>; AHorizontal: Boolean): TArray<TChartTrace>;
begin
  var LBases := StackBases(ASeries);
  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    var LTrace := TChartTrace.Create('bar');
    if AHorizontal then
    begin
      LTrace.X := Copy(ASeries[S]);
      LTrace.Y := Copy(AX);
      LTrace.Orientation := cpoHorizontal;
    end
    else
    begin
      LTrace.X := Copy(AX);
      LTrace.Y := Copy(ASeries[S]);
    end;

    LTrace.Base := Copy(LBases[S]);
    LTrace.Fill.Color := ColorwayAt(S);
    if S < Length(ANames) then
    begin
      LTrace.Name := ANames[S];
    end;

    FData.Add(LTrace);
    Result[S] := LTrace;
  end;
end;

function StackPercents(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
begin
  var LCount := 0;
  for var LRow in ASeries do
  begin
    LCount := Max(LCount, Length(LRow));
  end;

  var LTotals: TArray<Double>;
  SetLength(LTotals, LCount);
  for var LRow in ASeries do
  begin
    for var I := 0 to High(LRow) do
    begin
      { NaN 은 비교가 늘 거짓이라 여기서 빠진다 }
      if LRow[I] > 0 then
      begin
        LTotals[I] := LTotals[I] + LRow[I];
      end;
    end;
  end;

  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    SetLength(Result[S], LCount);
    for var I := 0 to High(ASeries[S]) do
    begin
      if (ASeries[S][I] > 0) and (LTotals[I] > 0) then
      begin
        Result[S][I] := ASeries[S][I] / LTotals[I] * 100;
      end;
    end;
  end;
end;

function TChartFigure.AddBarStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>; AHorizontal: Boolean): TArray<TChartTrace>;
begin
  Result := AddBarStacked(AX, StackPercents(ASeries), ANames, AHorizontal);

  var LAxis := if AHorizontal then FLayout.XAxis else FLayout.YAxis;
  LAxis.SetRange(0, 100);
  LAxis.LabelFormat := '{value}%';
end;

function TChartFigure.AddAreaStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TArray<TChartTrace>;
begin
  var LBases := StackBases(ASeries);
  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    { 영역의 Y 는 윗변이다 — 바닥에 제 값을 더한 것 }
    var LTops := Copy(LBases[S]);
    for var I := 0 to Min(High(LTops), High(ASeries[S])) do
    begin
      LTops[I] := LTops[I] + ASeries[S][I];
    end;

    var LTrace := TChartTrace.Create('area');
    LTrace.X := Copy(AX);
    LTrace.Y := LTops;
    LTrace.Base := Copy(LBases[S]);
    LTrace.Line.Color := ColorwayAt(S);
    LTrace.Fill.Color := ColorwayAt(S);
    if S < Length(ANames) then
    begin
      LTrace.Name := ANames[S];
    end;

    FData.Add(LTrace);
    Result[S] := LTrace;
  end;
end;

function TChartFigure.AddAreaStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TArray<TChartTrace>;
begin
  Result := AddAreaStacked(AX, StackPercents(ASeries), ANames);

  FLayout.YAxis.SetRange(0, 100);
  FLayout.YAxis.LabelFormat := '{value}%';
end;

function TChartFigure.AddArea(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('area');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWordcloud(const AWords: TArray<string>; const AWeights: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('wordcloud');
  Result.Headers := Copy(AWords);
  Result.Y := Copy(AWeights);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBellCurve(const AData: TArray<Double>; const AName: string): TChartTrace;
begin
  var LMean: Double;
  var LStd: Double;
  MeanStd(AData, LMean, LStd);
  if LStd <= 0 then
  begin
    LStd := 1;
  end;

  // μ±4σ 구간을 100 점 정규분포 PDF 곡선으로 — area 로 채운다(원본 데이터→곡선 자동 생성).
  const CN = 100;
  var LX: TArray<Double>;
  var LY: TArray<Double>;
  SetLength(LX, CN);
  SetLength(LY, CN);
  var LLo := LMean - 4 * LStd;
  var LHi := LMean + 4 * LStd;
  for var I := 0 to CN - 1 do
  begin
    LX[I] := LLo + (LHi - LLo) * I / (CN - 1);
    LY[I] := NormalPdf(LX[I], LMean, LStd);
  end;

  Result := TChartTrace.Create('area');
  Result.X := LX;
  Result.Y := LY;
  Result.Smooth := True;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPareto(const AValues: TArray<Double>; const ALabels: TArray<string>;
  const AName: string): TChartTrace;
begin
  var LN := Length(AValues);
  if LN = 0 then
  begin
    Result := AddBar([], [], AName);
    Exit;
  end;

  // 값 내림차순 정렬(라벨 동반) — 인덱스 정렬 후 재배열.
  var LIdx: TArray<Integer>;
  SetLength(LIdx, LN);
  for var I := 0 to LN - 1 do
  begin
    LIdx[I] := I;
  end;

  for var I := 1 to LN - 1 do
  begin
    var LTmp := LIdx[I];
    var J := I - 1;
    while (J >= 0) and (AValues[LIdx[J]] < AValues[LTmp]) do
    begin
      LIdx[J + 1] := LIdx[J];
      Dec(J);
    end;

    LIdx[J + 1] := LTmp;
  end;

  var LSortedV: TArray<Double>;
  var LSortedL: TArray<string>;
  var LX: TArray<Double>;
  SetLength(LSortedV, LN);
  SetLength(LSortedL, LN);
  SetLength(LX, LN);
  var LTotal: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    LSortedV[I] := AValues[LIdx[I]];
    LX[I] := I;
    if LIdx[I] < Length(ALabels) then
    begin
      LSortedL[I] := ALabels[LIdx[I]];
    end;

    if not IsNan(LSortedV[I]) then
    begin
      LTotal := LTotal + LSortedV[I];
    end;
  end;

  // 막대(내림차순 값)
  Result := AddBar(LX, LSortedV, AName);

  // 누적 % 라인(우측 축) — cumulative / total * 100
  var LCumPct: TArray<Double>;
  SetLength(LCumPct, LN);
  var LRunning: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    if not IsNan(LSortedV[I]) then
    begin
      LRunning := LRunning + LSortedV[I];
    end;

    if LTotal > 0 then
    begin
      LCumPct[I] := LRunning / LTotal * 100;
    end;
  end;

  var LLine := AddScatter(LX, LCumPct, '누적 %');
  LLine.Mode := cptmLinesMarkers;
  LLine.VAxis := cvaRight;
  LLine.Line.Color := Argb($FFEE6666);
  LLine.Marker.Color := Argb($FFEE6666);

  // 우측 축 0~100% 고정, 범주 라벨.
  FLayout.YAxisRight.SetRange(0, 105);
  if LN > 0 then
  begin
    FLayout.XAxis.AxisType := cpatCategory;
    FLayout.XAxis.Categories := LSortedL;
  end;
end;

function TChartFigure.AddAreaH(const APositions, AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('area');
  Result.X := Copy(AValues);
  Result.Y := Copy(APositions);
  Result.Orientation := cpoHorizontal;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBubble(const AX, AY, ASizes: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  Result.Mode := cptmMarkers;
  Result.Marker.SizeArray := Copy(ASizes);
  FData.Add(Result);
end;

function TChartFigure.AddPie(const AValues: TArray<Double>; const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('pie');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);   // 슬라이스 라벨(인입선 표시용)
  FData.Add(Result);
  // pie 는 축 미사용 — 호출자 편의로 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddRadar(const AValues: TArray<Double>; const ALabels: TArray<string>;
  const AAxisMax, AAxisMin: TArray<Double>): TChartTrace;
begin
  Result := TChartTrace.Create('radar');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);   // 축 이름
  if Length(AAxisMax) > 0 then
  begin
    // 축 눈금 — X 가 최댓값, Base 가 최솟값(빠진 축은 0). Base 가 차 있으면 「정한 눈금」이다.
    Result.X := Copy(AAxisMax);
    var LMin: TArray<Double>;
    SetLength(LMin, Length(AAxisMax));
    for var I := 0 to High(LMin) do
    begin
      if I < Length(AAxisMin) then
      begin
        LMin[I] := AAxisMin[I];
      end;
    end;

    Result.Base := LMin;
  end;

  FData.Add(Result);
  // radar 는 자체 그리드/스포크를 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;

  if Length(AAxisMax) = 0 then
  begin
    ShareRadarScale;
  end;
end;

procedure TChartFigure.ShareRadarScale;
begin
  var LMax: Double := 0;
  for var LTr in FData do
  begin
    if (LTr.TraceType = 'radar') and (Length(LTr.Base) = 0) then
    begin
      for var LV in LTr.Y do
      begin
        if not (IsNan(LV) or IsInfinite(LV)) and (LV > LMax) then
        begin
          LMax := LV;
        end;
      end;
    end;
  end;

  if LMax <= 0 then
  begin
    Exit;
  end;

  LMax := LMax * 1.15;
  for var LTr in FData do
  begin
    if (LTr.TraceType = 'radar') and (Length(LTr.Base) = 0) then
    begin
      var LAxes: TArray<Double>;
      SetLength(LAxes, Length(LTr.Y));
      for var I := 0 to High(LAxes) do
      begin
        LAxes[I] := LMax;
      end;

      LTr.X := LAxes;
    end;
  end;
end;

function TChartFigure.AddTree(const AParents: TArray<Double>; const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('tree');
  Result.X := Copy(AParents);        // 노드별 부모 인덱스(-1=루트)
  Result.Headers := Copy(ALabels);   // 노드 라벨
  FData.Add(Result);
  // tree 는 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddThemeRiver(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('themeriver');
  Result.X := Copy(AX);              // 시점
  Result.Z := Copy(ASeries);         // 시리즈 매트릭스 [i][j]
  Result.Headers := Copy(ANames);    // 시리즈 이름
  FData.Add(Result);
  // themeRiver 는 자체 중심정렬 스트림을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddHistogram(const AData: TArray<Double>; ABins: Integer;
  const AName: string): TChartTrace;
begin
  var LBins := Max(1, ABins);

  { 주의: 유한값만 센다. ±Inf 가 섞이면 폭이 Inf 가 되고 Inf/Inf = NaN 이 구간 번호를 망친다.
    주의: 계산은 <b>반폭(값×0.5)</b>으로 한다. 양끝이 ±1e308 이면 LMax - LMin 이 넘쳐 Inf 가
    된다(부동소수 예외를 켠 호스트에서는 EOverflow). 같은 값만 있을 때 LMin + 1 은
    2^53 이상에서 LMin 과 같아져 폭 0(0/0)이 되므로, 퇴화 폭은 값 크기에 비례해 벌린다. }
  var LMin := Infinity;
  var LMax := NegInfinity;
  for var LValue in AData do
  begin
    if IsFiniteValue(LValue) then
    begin
      LMin := Min(LMin, LValue);
      LMax := Max(LMax, LValue);
    end;
  end;

  if LMin > LMax then
  begin
    LMin := 0;
    LMax := 1;
  end;

  if LMin = LMax then
  begin
    LMax := LMin + Max(1.0, Abs(LMin) * 1e-9);
  end;

  var LHalfW := (LMax * 0.5 - LMin * 0.5) / LBins;
  if not (LHalfW > 0) then
  begin
    LHalfW := 1;   // 비정규 수 폭이 0 으로 꺼진 경우 — 0 나누기 대신 한 구간에 모은다
  end;

  var LCounts: TArray<Double> := nil;
  SetLength(LCounts, LBins);
  for var LValue in AData do
  begin
    if not IsFiniteValue(LValue) then
    begin
      Continue;
    end;

    var LRatio := EnsureRange((LValue * 0.5 - LMin * 0.5) / LHalfW, 0.0, LBins - 1.0);
    var LIdx := Trunc(LRatio);   // 최댓값은 마지막 구간
    LCounts[LIdx] := LCounts[LIdx] + 1;
  end;

  var LCenters: TArray<Double> := nil;
  SetLength(LCenters, LBins);
  for var I := 0 to LBins - 1 do
  begin
    LCenters[I] := (LMin * 0.5 + (I + 0.5) * LHalfW) * 2;
  end;

  Result := TChartTrace.Create('bar');
  Result.X := LCenters;
  Result.Y := LCounts;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddErrorBars(const AX, AY, AErrorY: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('errorbar');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ErrorY := Copy(AErrorY);
  Result.Name := AName;
  FData.Add(Result);
end;

// low/high 구간 계열 공통 — X + Finance.Low/High 저장(cptHighLowDomain 이 Y 축 자동 확장).
// 위치축 여백은 SetRange([-0.5, N-0.5])로 확보(양끝 막대/마커가 plot 밖으로 잘리지 않게).
function TChartFigure.MakeRangeTrace(const ATraceType: string; const AX, ALow, AHigh: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create(ATraceType);
  Result.X := Copy(AX);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.High := Copy(AHigh);
  Result.Name := AName;
  FData.Add(Result);

  if Length(AX) > 0 then
  begin
    FLayout.XAxis.SetRange(-0.5, Length(AX) - 0.5);
  end;
end;

function TChartFigure.AddBarRange(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := MakeRangeTrace('barrange', AX, ALow, AHigh, AName);
end;

function TChartFigure.AddAreaRange(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  // area 계열은 위치축을 데이터에 딱 맞춘다(밴드가 plot 좌우 가장자리까지) — 여백 없이 AutoRange.
  Result := TChartTrace.Create('arearange');
  Result.X := Copy(AX);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.High := Copy(AHigh);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddDumbbell(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := MakeRangeTrace('dumbbell', AX, ALow, AHigh, AName);
end;

function TChartFigure.AddLollipop(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('lollipop');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddEqualizer(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('equalizer');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWing(const APositions, ALeft, ARight: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('wing');
  Result.Y := Copy(APositions);
  Result.Finance.Low := Copy(ALeft);
  Result.Finance.High := Copy(ARight);
  Result.Name := AName;
  FData.Add(Result);

  // 위치축(Y) 여백 + 값축(X) 대칭 범위 — 좌우 최대 크기 기준.
  if Length(APositions) > 0 then
  begin
    FLayout.YAxis.SetRange(-0.5, Length(APositions) - 0.5);
  end;

  var LMax := 0.0;
  for var LV in ALeft do
  begin
    if (not IsNan(LV)) and (Abs(LV) > LMax) then
    begin
      LMax := Abs(LV);
    end;
  end;

  for var LV in ARight do
  begin
    if (not IsNan(LV)) and (Abs(LV) > LMax) then
    begin
      LMax := Abs(LV);
    end;
  end;

  if LMax > 0 then
  begin
    FLayout.XAxis.SetRange(-LMax * 1.1, LMax * 1.1);
  end;

  // 값축(X) 라벨은 좌/우 대칭이라 음수 표기가 혼란 — 숨긴다(피라미드 관례).
  FLayout.XAxis.ShowLabels := False;
end;

function TChartFigure.AddBump(const AX, ARanks: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bump');
  Result.X := Copy(AX);
  Result.Y := Copy(ARanks);
  Result.Name := AName;
  FData.Add(Result);

  // 순위축(Y) 반전 — 1 위(작은 값)가 위. 여러 bump 트레이스가 공유하는 layout 이라 1회 설정으로 충분.
  FLayout.YAxis.Inverse := True;
end;

function TChartFigure.AddCandlestick(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('candlestick');
  Result.X := Copy(AX);
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPolygon(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polygon');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGeoSvg(const ASvgData: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('geosvg');
  Result.Geo.SvgData := ASvgData;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCustom(const AX, AY: TArray<Double>; const ARenderItemJS, ADataJson, APreambleJS, ADataExpr: string;
  const ACoordSys: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('custom');
  Result.X := Copy(AX);              // autorange 용(dim0/dim1)
  Result.Y := Copy(AY);
  Result.Custom.RenderItemJS := ARenderItemJS;
  Result.Custom.DataJson := ADataJson;
  Result.Custom.PreambleJS := APreambleJS;
  Result.Custom.DataExpr := ADataExpr;
  Result.Custom.CoordSys := ACoordSys;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddArrows(const AX, AY, AU, AV: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('arrow');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.U := Copy(AU);
  Result.V := Copy(AV);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWaterfall(const AX, ADeltas: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('waterfall');
  Result.X := Copy(AX);
  Result.Y := Copy(ADeltas);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddSparkline(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  var LPositions: TArray<Double>;
  SetLength(LPositions, Length(AValues));
  for var I := 0 to High(LPositions) do
  begin
    LPositions[I] := I;
  end;

  Result := AddScatter(LPositions, AValues, AName);
  Result.Mode := cptmLinesMarkers;
  Result.Line.Width := 1.5;

  { 점은 마지막 값에만 }
  var LSizes: TArray<Double>;
  SetLength(LSizes, Length(AValues));
  if Length(LSizes) > 0 then
  begin
    LSizes[High(LSizes)] := 5;
  end;

  Result.Marker.SizeArray := LSizes;

  FLayout.ShowAxes := False;
  FLayout.ShowLegend := False;
  FLayout.AutoMargin := False;
  var LMargin := FLayout.Margin;
  LMargin.Left := 4;
  LMargin.Top := 4;
  LMargin.Right := 4;
  LMargin.Bottom := 4;
  FLayout.Margin := LMargin;
end;

function TChartFigure.AddRadialBar(const AValues: TArray<Double>; const ALabels: TArray<string>;
  AMax: Double): TChartTrace;
begin
  Result := TChartTrace.Create('radialbar');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);
  if AMax > 0 then
  begin
    Result.Base := [AMax];
  end;

  FData.Add(Result);
  FLayout.ShowAxes := False;
  FLayout.ShowLegend := False;
end;

function TChartFigure.AddFunnel(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('funnel');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGantt(const AStarts, AEnds, ARows: TArray<Double>; const AName: string;
  const ALabels: TArray<string>; const AMids: TArray<Double>): TChartTrace;
begin
  Result := TChartTrace.Create('gantt');
  Result.X := Copy(AStarts);
  Result.Finance.High := Copy(AEnds);
  Result.Y := Copy(ARows);
  Result.Headers := Copy(ALabels);
  Result.Finance.Low := Copy(AMids);
  Result.Name := AName;
  FData.Add(Result);
  // 축 범위는 호출자가 설정한다(명시 SetRange 를 덮어쓰지 않기 위해). 자동 범위가
  // 필요한 경로(어댑터)는 파서에서 SetRange 를 호출한다.
end;

function TChartFigure.AddHeatmap(const AZ: TArray<TArray<Double>>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('heatmap');
  Result.Z := AZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBoxPlot(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('box');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  Result.Line.Color := Argb($FF333333);   // 상자 테두리·중앙값·수염
  FData.Add(Result);
end;

function TChartFigure.AddViolin(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('violin');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPolar(const AThetaDeg, ARadius: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polar');
  Result.X := Copy(AThetaDeg);
  Result.Y := Copy(ARadius);
  Result.Name := AName;
  Result.Fill.Color := Argb($601F77B4);   // 반투명 채움 (격자가 비치게)
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddPolarBar(const AAngleIdx, AValues, ABase: TArray<Double>;
  AColor: TChartColor; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polarbar');
  Result.X := Copy(AAngleIdx);   // 각도 카테고리 인덱스
  Result.Y := Copy(AValues);     // 막대 끝 반지름값(스택 누적)
  Result.Base := Copy(ABase);    // 막대 시작 반지름값
  Result.Name := AName;
  Result.Fill.Color := AColor;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGauge(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gauge');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  // 직접 API 는 반원(180°→0°) — 이 API 를 쓰는 '반원 게이지' 화면이 그 모양을 전제한다. ECharts 기본 270° 는 어댑터가 설정.
  Result.Gauge.StartAngleDeg := 180;
  Result.Gauge.EndAngleDeg := 0;
  Result.Gauge.Min := AMin;
  Result.Gauge.Max := AMax;
  Result.Gauge.Values := [AValue];
  if AName <> '' then
  begin
    Result.Gauge.Names := [AName];
  end;

  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGaugeCircular(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugecircular');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGaugeLinear(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugelinear');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBulletGauge(AMeasure, ATarget, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugebullet');
  Result.X := [AMin, AMax];
  Result.Y := [AMeasure, ATarget];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIndicator(AValue: Double; const ATitle: string): TChartTrace;
begin
  Result := TChartTrace.Create('indicator');
  Result.Y := [AValue];
  Result.Name := ATitle;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIndicatorDelta(AValue, AReference: Double; const ATitle: string): TChartTrace;
begin
  Result := TChartTrace.Create('indicator');
  Result.Y := [AValue, AReference];
  Result.Name := ATitle;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCarpet(const AXGrid, AYGrid: TArray<TArray<Double>>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('carpet');
  Result.Z := AXGrid;       // X 격자
  Result.YGrid := AYGrid;   // Y 격자
  Result.Name := AName;
  // autorange 가 격자를 보도록 X/Y 에 평탄화해 채운다. 칸 수를 먼저 세어 한 번에 잡는다 —
  // 루프 안의 배열 연결은 칸 수의 제곱만큼 복사한다.
  var LTotal := 0;
  for var IA := 0 to High(AXGrid) do
  begin
    Inc(LTotal, Length(AXGrid[IA]));
  end;

  var LFlatX: TArray<Double>;
  var LFlatY: TArray<Double>;
  SetLength(LFlatX, LTotal);
  SetLength(LFlatY, LTotal);
  var LNx := 0;
  var LNy := 0;
  for var IA := 0 to High(AXGrid) do
  begin
    for var IB := 0 to High(AXGrid[IA]) do
    begin
      LFlatX[LNx] := AXGrid[IA][IB];
      Inc(LNx);
      if (IA <= High(AYGrid)) and (IB <= High(AYGrid[IA])) then
      begin
        LFlatY[LNy] := AYGrid[IA][IB];
        Inc(LNy);
      end;
    end;
  end;

  SetLength(LFlatY, LNy);
  Result.X := LFlatX;
  Result.Y := LFlatY;
  FData.Add(Result);
end;

function TChartFigure.AddTernary(const AA, AB, AC: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('ternary');
  Result.X := Copy(AA);
  Result.Y := Copy(AB);
  Result.U := Copy(AC);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTreemapTree(const AParents, AValues: TArray<Double>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('treemap');
  Result.X := Copy(AParents);   // 노드별 부모 인덱스(-1=루트) → 계층 렌더
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTreemap(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('treemap');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSunburst(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sunburst');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSunburstTree(const AParents, AValues: TArray<Double>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sunburst');
  Result.X := Copy(AParents);   // 노드별 부모 인덱스(-1=루트) → 계층 렌더
  Result.Y := Copy(AValues);    // 노드별 값(리프)
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIcicle(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('icicle');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddContour(const AZ: TArray<TArray<Double>>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('contour');
  Result.Z := AZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddImage(const APixels: TArray<TArray<TChartColor>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('image');
  Result.Image := APixels;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTable(const AHeaders: TArray<string>;
  const ACells: TArray<TArray<string>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('table');
  Result.Headers := Copy(AHeaders);
  Result.Cells := ACells;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCalendar(const AValues: TArray<Double>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('calendar');
  Result.Y := Copy(AValues);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBeeswarm(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('beeswarm');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddDensity2D(const AX, AY: TArray<Double>; ABinsX, ABinsY: Integer;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  var LNx := Max(1, ABinsX);
  var LNy := Max(1, ABinsY);
  var LCount := Min(Length(AX), Length(AY));

  // 주의: AddHistogram 과 같은 까닭으로 유한값만 보고, 폭은 반폭(값×0.5)으로 잰다.
  var LXMin := Infinity;
  var LXMax := NegInfinity;
  var LYMin := Infinity;
  var LYMax := NegInfinity;
  for var I := 0 to LCount - 1 do
  begin
    if not (IsFiniteValue(AX[I]) and IsFiniteValue(AY[I])) then
    begin
      Continue;
    end;

    LXMin := Min(LXMin, AX[I]);
    LXMax := Max(LXMax, AX[I]);
    LYMin := Min(LYMin, AY[I]);
    LYMax := Max(LYMax, AY[I]);
  end;

  if (LXMin > LXMax) or (LYMin > LYMax) then
  begin
    LXMin := 0;
    LXMax := 1;
    LYMin := 0;
    LYMax := 1;
  end;

  var LHx := (LXMax * 0.5 - LXMin * 0.5) / LNx;
  var LHy := (LYMax * 0.5 - LYMin * 0.5) / LNy;
  if not (LHx > 0) then
  begin
    LHx := 1;
  end;

  if not (LHy > 0) then
  begin
    LHy := 1;
  end;

  var LZ: TArray<TArray<Double>> := nil;
  SetLength(LZ, LNy);
  for var R := 0 to LNy - 1 do
  begin
    SetLength(LZ[R], LNx);
  end;

  for var I := 0 to LCount - 1 do
  begin
    if not (IsFiniteValue(AX[I]) and IsFiniteValue(AY[I])) then
    begin
      Continue;
    end;

    var LC := Trunc(EnsureRange((AX[I] * 0.5 - LXMin * 0.5) / LHx, 0.0, LNx - 1.0));
    var LR := Trunc(EnsureRange((AY[I] * 0.5 - LYMin * 0.5) / LHy, 0.0, LNy - 1.0));
    LZ[LR][LC] := LZ[LR][LC] + 1;
  end;

  Result := TChartTrace.Create('heatmap');
  Result.Z := LZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddParallelCoords(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('parcoords');
  Result.Z := ADims;
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSplom(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('splom');
  Result.Z := ADims;
  Result.Headers := Copy(ALabels);
  Result.Marker.Color := Argb($FF1F77B4);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSankey(const ASources, ATargets, AValues: TArray<Double>;
  const ANodeLabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sankey');
  Result.X := Copy(ASources);
  Result.Y := Copy(ATargets);
  Result.U := Copy(AValues);
  Result.Headers := Copy(ANodeLabels);
  Result.Name := AName;
  Result.Orientation := cpoHorizontal;   // 기본 좌→우 흐름(vertical 은 어댑터가 설정)
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSmith(const AResistance, AReactance: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('smith');
  Result.X := Copy(AResistance);
  Result.Y := Copy(AReactance);
  Result.Marker.Color := Argb($FFD62728);
  Result.Marker.Size := 8;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

// 가격 시계열의 min/max 에 패딩을 더한 Y range
procedure SetPriceRange(ALayout: TChartLayout; const APrices: TArray<Double>);
begin
  // ±Inf 가 섞이면 축 범위가 Inf 가 되어 축 전체가 사라진다 — 유한값만 본다.
  var LMin := Infinity;
  var LMax := NegInfinity;
  for var LV in APrices do
  begin
    if IsFiniteValue(LV) then
    begin
      LMin := Min(LMin, LV);
      LMax := Max(LMax, LV);
    end;
  end;

  if LMin > LMax then
  begin
    LMin := 0;
    LMax := 1;
  end;

  var LPad := (LMax - LMin) * 0.05;
  if LPad <= 0 then
  begin
    LPad := 1;
  end;

  ALayout.YAxis.SetRange(LMin - LPad, LMax + LPad);
end;

function TChartFigure.AddRenko(const APrices: TArray<Double>; ABoxSize: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('renko');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := ABoxSize;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(RenkoBricks(APrices, ABoxSize));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddKagi(const APrices: TArray<Double>; AReversal: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('kagi');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := AReversal;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(KagiLines(APrices, AReversal));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddPointFigure(const APrices: TArray<Double>; ABoxSize: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('pointfigure');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := ABoxSize;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(PointFigureColumns(APrices, ABoxSize));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddEquiVolume(const AOpen, AHigh, ALow, AClose, AVolume: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('equivolume');
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Finance.Volume := Copy(AVolume);
  Result.Name := AName;
  FData.Add(Result);

  SetPriceRange(FLayout, AHigh);
  var LMinL := Infinity;
  for var LV in ALow do
  begin
    if not IsNan(LV) then
    begin
      LMinL := Min(LMinL, LV);
    end;
  end;

  if not IsInfinite(LMinL) then
  begin
    FLayout.YAxis.SetRange(LMinL - 1, FLayout.YAxis.RangeMax);
  end;
end;

function TChartFigure.AddDarvas(const APrices: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('darvas');
  Result.Y := Copy(APrices);
  Result.Name := AName;
  FData.Add(Result);

  FLayout.XAxis.SetRange(-1, Length(APrices));
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddOHLC(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('ohlc');
  Result.X := Copy(AX);
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddParallelCategories(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string; const ACategories: TArray<TArray<string>>): TChartTrace;
begin
  Result := TChartTrace.Create('parcats');
  Result.Z := ADims;
  Result.Cells := Copy(ACategories);
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSurface3D(const AZ: TArray<TArray<Double>>;
  const AX, AY: TArray<Double>; const AColorscale, AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('surface');
  Result.Z := AZ;
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddScatter3D(const AX, AY, AZ: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBubble3D(const AX, AY, AZ, ASizes: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := AddScatter3D(AX, AY, AZ, AName);
  Result.Marker.SizeArray := Copy(ASizes);
end;

function TChartFigure.AddLine3D(const AX, AY, AZ: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('line3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddMesh3D(const AX, AY, AZ, AFaceI, AFaceJ, AFaceK: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('mesh3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.U := Copy(AFaceI);
  Result.V := Copy(AFaceJ);
  Result.W := Copy(AFaceK);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBar3D(const AZ: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  // 비스택 — 바닥 0 기준(base 없음).
  Result := AddBar3D(AZ, TArray<TArray<Double>>(nil), AName);
end;

function TChartFigure.AddBar3D(const AZ: TArray<TArray<Double>>;
  const AColors: TArray<TArray<TChartColor>>; const AName: string): TChartTrace;
begin
  Result := AddBar3D(AZ, TArray<TArray<Double>>(nil), AName);   // 지오메트리(바닥 0)
  // 정점별 색 — AddBar3D 와 동일 순회(유효 셀만, 셀당 8정점)로 정렬해 Marker.ColorArray 채움.
  var LVCol: TArray<TChartColor>;
  SetLength(LVCol, Length(Result.X));
  var LVn := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      if IsNan(AZ[R][C]) then
      begin
        Continue;
      end;

      var LClr := Argb(0);
      if (R <= High(AColors)) and (C <= High(AColors[R])) then
      begin
        LClr := AColors[R][C];
      end;

      for var VI := 0 to 7 do
      begin
        LVCol[LVn + VI] := LClr;
      end;

      Inc(LVn, 8);
    end;
  end;

  Result.Marker.ColorArray := LVCol;
end;

function TChartFigure.AddBar3D(const AZ, ABaseZ: TArray<TArray<Double>>; const AName: string): TChartTrace;
const
  LGap = 0.15;   // 셀 간 간격(반)
  // 큐브 삼각형 면(윗면+4측면, 바닥 제외). 음영은 양면이라 winding 무관.
  LFACES: array[0..29] of Integer = (
    4, 5, 6,  4, 6, 7,     // top
    0, 1, 5,  0, 5, 4,     // front (y0)
    1, 2, 6,  1, 6, 5,     // right (x1)
    2, 3, 7,  2, 7, 6,     // back  (y1)
    3, 0, 4,  3, 4, 7);    // left  (x0)
  // 큐브 8 꼭짓점의 x/y 단위 좌표(0=min, 1=max)
  LXS: array[0..7] of Double = (0, 1, 1, 0, 0, 1, 1, 0);
  LYS: array[0..7] of Double = (0, 0, 1, 1, 0, 0, 1, 1);
begin
  Result := TChartTrace.Create('mesh3d');

  // 유효 셀 수를 먼저 세서 정확히 선할당 — 루프 내 배열 연결(+)은 셀 수 제곱의 복사 비용.
  var LCells := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      if not IsNan(AZ[R][C]) then
      begin
        Inc(LCells);
      end;
    end;
  end;

  var LVx: TArray<Double>;
  var LVy: TArray<Double>;
  var LVz: TArray<Double>;
  var LFi: TArray<Double>;
  var LFj: TArray<Double>;
  var LFk: TArray<Double>;
  SetLength(LVx, LCells * 8);
  SetLength(LVy, LCells * 8);
  SetLength(LVz, LCells * 8);
  SetLength(LFi, LCells * 10);
  SetLength(LFj, LCells * 10);
  SetLength(LFk, LCells * 10);

  var LVn := 0;
  var LFn := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      var LH := AZ[R][C];
      if IsNan(LH) then
      begin
        Continue;
      end;

      var LX0 := C + LGap;
      var LX1 := C + 1 - LGap;
      var LY0 := R + LGap;
      var LY1 := R + 1 - LGap;
      var LBaseIdx := LVn;   // 이 큐브의 첫 정점 인덱스

      // 스택 바닥 오프셋 — ABaseZ[R][C](없거나 NaN 이면 0). 윗면 = 바닥 + 높이.
      var LZ0 := 0.0;
      if (R <= High(ABaseZ)) and (C <= High(ABaseZ[R])) and (not IsNan(ABaseZ[R][C])) then
      begin
        LZ0 := ABaseZ[R][C];
      end;

      var LZ1 := LZ0 + LH;

      // 8 꼭짓점: 바닥 0..3(z=LZ0), 윗면 4..7(z=LZ1)
      for var VI := 0 to 7 do
      begin
        LVx[LVn + VI] := LX0 + LXS[VI] * (LX1 - LX0);
        LVy[LVn + VI] := LY0 + LYS[VI] * (LY1 - LY0);
        if VI < 4 then
        begin
          LVz[LVn + VI] := LZ0;
        end
        else
        begin
          LVz[LVn + VI] := LZ1;
        end;
      end;

      Inc(LVn, 8);

      for var T := 0 to 9 do
      begin
        LFi[LFn] := LBaseIdx + LFACES[T * 3];
        LFj[LFn] := LBaseIdx + LFACES[T * 3 + 1];
        LFk[LFn] := LBaseIdx + LFACES[T * 3 + 2];
        Inc(LFn);
      end;
    end;
  end;

  Result.X := LVx;
  Result.Y := LVy;
  Result.ZValues := LVz;
  Result.U := LFi;
  Result.V := LFj;
  Result.W := LFk;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCone3D(const AX, AY, AZ, AU, AV, AW: TArray<Double>;
  const AColorscale, AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('cone');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.U := Copy(AU);
  Result.V := Copy(AV);
  Result.W := Copy(AW);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;
{$ENDREGION}

end.
