unit Vcl.Svg;

{ merged (tools\vclport\merge_units.py): SCSvgBuilder, SCSvg, SCSvgCanvas, SCSvgGraphic }
{******************************************************************************
  TSvgBuilder — SVG file generator
  Add SVG elements in code and output them as a string or file.

  The Add* methods return the builder itself, so method chaining (Fluent Interface) is possible.

  Usage example:
    var LSvg := TSvgBuilder.Create(800, 600);
    try
      LSvg
        .AddRect(10, 10, 200, 100, '#FF0000')
        .AddCircle(300, 300, 50, '#00FF00')
        .AddPath(TSvgPath.New.MoveTo(4, 4).LineTo(20, 20).Close, '#0000FF')
        .AddText(100, 50, 'Hello', 24);
      LSvg.SaveToFile('output.svg');
    finally
      LSvg.Free;
    end;
******************************************************************************}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.D2D1,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Color,
  System.ZLib,
  System.NetEncoding,
  Vcl.Graphics;
{$ENDREGION}

{ ---- SCSvgBuilder ---- }


type
  /// <summary>How line ends are finished: flat, round or square.</summary>
  TSvgLineCap = (lcButt, lcRound, lcSquare);
  /// <summary>How corners where segments meet are joined: sharp, round or beveled.</summary>
  TSvgLineJoin = (ljMiter, ljRound, ljBevel);
  /// <summary>How the start, middle or end of text is aligned to the given X coordinate.</summary>
  TSvgTextAnchor = (taStart, taMiddle, taEnd);
  /// <summary>Setting to show text in normal weight or bold.</summary>
  TSvgFontWeight = (fwNormal, fwBold);
  /// <summary>Setting to show text upright or italic.</summary>
  TSvgFontStyle = (sfsNormal, sfsItalic);
  /// <summary>Rule deciding a path's interior by the sum of crossing directions or the parity of the crossing
/// count.</summary>
  TSvgFillRule = (frNonZero, frEvenOdd);
  /// <summary>Vertical text baseline. <c>sbTextBeforeEdge</c> takes the given Y as the top of the glyphs.
  ///   Warning: browsers follow it but Excel and Word ignore it: <c>TSvgCanvas</c> does not use it and computes and
  ///   writes the baseline position instead.</summary>
  TSvgBaseline = (
    sbAuto,
    sbTextBeforeEdge,
    sbCentral,
    sbTextAfterEdge
  );

/// <summary>Stringifies SVG numbers locale independently ('.' decimal point) with variable precision.</summary>
function SvgNum(AValue: Single): string;

/// <summary>Makes a transform="translate(tx ty)" value.</summary>
function SvgTranslate(ATX, ATY: Single): string;
/// <summary>Makes a transform="rotate(deg)" value.</summary>
function SvgRotate(ADegrees: Single): string; overload;
/// <summary>transform="rotate(deg cx cy)": rotation about the given center.</summary>
function SvgRotate(ADegrees, ACX, ACY: Single): string; overload;
/// <summary>Makes a transform="scale(s)" value.</summary>
function SvgScale(AScale: Single): string; overload;
/// <summary>Makes a transform="scale(sx sy)" value.</summary>
function SvgScale(ASX, ASY: Single): string; overload;
/// <summary>Makes a transform="matrix(a b c d e f)" value.</summary>
function SvgMatrix(AA, AB, AC, AD, AE, AF: Single): string;

type
  /// <summary>
  ///   SVG stroke/fill style
  /// </summary>
  TSvgStyle = record
    Fill: string;
    FillOpacity: Single;
    FillRule: TSvgFillRule;
    Stroke: string;
    StrokeOpacity: Single;
    StrokeWidth: Single;
    StrokeDashArray: string;   // e.g. '4 2' (solid if empty)
    LineCap: TSvgLineCap;
    LineJoin: TSvgLineJoin;
    Opacity: Single;
    /// <summary>Returns a style with no fill and no outline, opacity 1.</summary>
    class function Default: TSvgStyle; static;
    /// <summary>Converts the fill, outline and opacity settings into an SVG attribute string.</summary>
    /// <remarks>Warning: if the outline color is empty, all outline attributes are omitted; if the width is 0 or
    /// less, SVG's default width may apply.</remarks>
    function ToAttr: string;
  end;

  /// <summary>
  ///   SVG gradient stop
  /// </summary>
  TSvgGradientStop = record
    Offset: Single;
    Color: string;
    Opacity: Single;
    constructor Create(AOffset: Single; const AColor: string; AOpacity: Single = 1.0);
  end;

  /// <summary>
  ///   Fluent SVG path (d attribute) builder. Assembles a path by chaining absolute and relative commands.
  ///   E.g. TSvgPath.New.MoveTo(4, 4).LineTo(20, 4).LineTo(12, 20).Close.ToString
  /// </summary>
  TSvgPath = record
  private
    FData: string;
    procedure AppendCmd(const ACmd: string);
  public
    /// <summary>Makes an empty path.</summary>
    class function New: TSvgPath; static;
    /// <summary>Absolute move (M x y).</summary>
    function MoveTo(AX, AY: Single): TSvgPath;
    /// <summary>Relative move (m dx dy).</summary>
    function MoveBy(ADX, ADY: Single): TSvgPath;
    /// <summary>Absolute line (L x y).</summary>
    function LineTo(AX, AY: Single): TSvgPath;
    /// <summary>Relative line (l dx dy).</summary>
    function LineBy(ADX, ADY: Single): TSvgPath;
    /// <summary>Horizontal line (H x).</summary>
    function HLineTo(AX: Single): TSvgPath;
    /// <summary>Vertical line (V y).</summary>
    function VLineTo(AY: Single): TSvgPath;
    /// <summary>Cubic Bezier (C x1 y1 x2 y2 x y).</summary>
    function CurveTo(AX1, AY1, AX2, AY2, AX, AY: Single): TSvgPath;
    /// <summary>Smooth cubic Bezier (S x2 y2 x y).</summary>
    function SmoothCurveTo(AX2, AY2, AX, AY: Single): TSvgPath;
    /// <summary>Quadratic Bezier (Q x1 y1 x y).</summary>
    function QuadTo(AX1, AY1, AX, AY: Single): TSvgPath;
    /// <summary>Arc (A rx ry xRot largeArc sweep x y).</summary>
    function ArcTo(ARX, ARY, AXRotDeg: Single; ALargeArc, ASweep: Boolean; AX, AY: Single): TSvgPath;
    /// <summary>Close path (Z).</summary>
    function Close: TSvgPath;
    /// <summary>Returns the finished d attribute string.</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   SVG document builder
  /// </summary>
  TSvgBuilder = class
  private
    FDefs: TStringBuilder;
    FElements: TStringBuilder;
    FGradientCount: Integer;
    FHeight: Single;
    FViewBox: string;
    FWidth: Single;

    function EscapeXml(const AText: string): string;
    function FloatStr(AValue: Single): string;
    function PointsToStr(const APoints: array of Single): string;
  public
    constructor Create(AWidth, AHeight: Single); overload;
    constructor Create(AWidth, AHeight: Single; const AViewBox: string); overload;
    destructor Destroy; override;

    { Basic shapes }

    /// <summary>
    ///   Add circle
    /// </summary>
    function AddCircle(ACX, ACY, AR: Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds a circle by center and radius, with fill color and outline.</summary>
    function AddCircle(ACX, ACY, AR: Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add ellipse
    /// </summary>
    function AddEllipse(ACX, ACY, ARX, ARY: Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds an ellipse by center and horizontal and vertical radii, with fill color and outline.</summary>
    function AddEllipse(ACX, ACY, ARX, ARY: Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add an image reference (Base64 or URL)
    /// </summary>
    /// <param name="AHref">
    ///   Image URL or data:image/png;base64,... form
    /// </param>
    function AddImage(AX, AY, AWidth, AHeight: Single; const AHref: string): TSvgBuilder;

    /// <summary>
    ///   Add line segment
    /// </summary>
    function AddLine(AX1, AY1, AX2, AY2: Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds a segment joining two points with the given outline color and width.</summary>
    function AddLine(AX1, AY1, AX2, AY2: Single; const AStroke: string;
      AStrokeWidth: Single = 1): TSvgBuilder; overload;

    /// <summary>
    ///   Add SVG path data
    /// </summary>
    function AddPath(const AData: string; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Puts an SVG path command string into the <c>d</c> attribute, with fill color and outline.</summary>
    /// <remarks>Warning: <c>AData</c> is inserted without XML escaping, so quotes and the like can break the
    /// SVG.</remarks>
    function AddPath(const AData: string; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>Adds a path made with the fluent builder.</summary>
    function AddPath(const APath: TSvgPath; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Puts the commands made by the path builder into the <c>d</c> attribute, with fill color and
/// outline.</summary>
    function AddPath(const APath: TSvgPath; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add polygon (closed automatically)
    /// </summary>
    function AddPolygon(const APoints: array of Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds a polygon joining X,Y pairs and connecting the last point to the first, with the given fill color
/// and outline.</summary>
    /// <remarks>Warning: if the number of coordinate values is odd, the last is ignored.</remarks>
    function AddPolygon(const APoints: array of Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add polyline (open shape)
    /// </summary>
    function AddPolyline(const APoints: array of Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds an open polyline joining X,Y pairs in order, with the given fill color and outline.</summary>
    /// <remarks>Warning: if the number of coordinate values is odd, the last is ignored.</remarks>
    function AddPolyline(const APoints: array of Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add raw SVG XML directly
    /// </summary>
    function AddRaw(const ASvgXml: string): TSvgBuilder;

    /// <summary>
    ///   Add rectangle
    /// </summary>
    function AddRect(AX, AY, AWidth, AHeight: Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds a rectangle by top-left coordinates, width and height, with fill color and outline.</summary>
    function AddRect(AX, AY, AWidth, AHeight: Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add rounded rectangle
    /// </summary>
    function AddRoundRect(AX, AY, AWidth, AHeight, ARX, ARY: Single; const AStyle: TSvgStyle): TSvgBuilder; overload;
    /// <summary>Adds a rectangle with horizontal and vertical corner radii, with fill color and outline.</summary>
    function AddRoundRect(AX, AY, AWidth, AHeight, ARX, ARY: Single; const AFill: string = 'none'; const AStroke: string = ''; AStrokeWidth: Single = 0): TSvgBuilder; overload;

    /// <summary>
    ///   Add text
    /// </summary>
    /// <param name="ABaseline">How the Y coordinate is interpreted. Default <c>sbAuto</c> is the SVG default
    /// (baseline).</param>
    /// <param name="ATransform">Value of the transform attribute. Rotated text is made with
    /// <c>SvgRotate(deg, cx, cy)</c>.</param>
    /// <param name="ATextLength">If greater than 0, the viewer fits the text width to this value
    /// (<c>textLength</c>, glyphs and spacing together).</param>
    function AddText(AX, AY: Single; const AText: string; AFontSize: Single;
      const AStyle: TSvgStyle; const AFontFamily: string = 'sans-serif';
      AAnchor: TSvgTextAnchor = taStart; AWeight: TSvgFontWeight = fwNormal;
      AFontStyle: TSvgFontStyle = sfsNormal; ABaseline: TSvgBaseline = sbAuto;
      const ATransform: string = ''; ATextLength: Single = 0): TSvgBuilder; overload;
    /// <summary>Adds text at the given baseline coordinate with size, fill color, font and horizontal
/// alignment.</summary>
    function AddText(AX, AY: Single; const AText: string;
      AFontSize: Single = 16; const AFill: string = '#000000';
      const AFontFamily: string = 'sans-serif';
      AAnchor: TSvgTextAnchor = taStart): TSvgBuilder; overload;

    { Gradients }

    /// <summary>
    ///   Add a linear gradient definition. Use the returned ID as url(#id) in fill
    /// </summary>
    function AddLinearGradient(AX1, AY1, AX2, AY2: Single; const AStops: array of TSvgGradientStop): string;

    /// <summary>
    ///   Add a radial gradient definition
    /// </summary>
    function AddRadialGradient(ACX, ACY, AR: Single; const AStops: array of TSvgGradientStop): string;

    { Groups }

    /// <summary>
    ///   Start a group (attributes such as transform may be given)
    /// </summary>
    function BeginGroup(const ATransform: string = ''; const AId: string = ''; AOpacity: Single = 1.0): TSvgBuilder;
    /// <summary>
    ///   End a group
    /// </summary>
    function EndGroup: TSvgBuilder;

    { Direct defs addition }

    /// <summary>
    ///   Add raw XML to the defs section
    /// </summary>
    function AddDef(const ADefXml: string): TSvgBuilder;

    { Output }

    /// <summary>
    ///   Save to a file (UTF-8)
    /// </summary>
    procedure SaveToFile(const APath: string);
    /// <summary>
    ///   Save to a stream
    /// </summary>
    procedure SaveToStream(AStream: TStream);
    /// <summary>
    ///   Return the SVG string
    /// </summary>
    function ToString: string; override;
  end;


{ ---- SCSvg ---- }


const
  /// <summary>Standard thickness of line-drawn icons (on a 24 grid).</summary>
  /// <remarks>
  ///   Warning: do not hard-code a number at each registration. Writing numbers everywhere makes thickness
  ///   differ per icon (two icons standing side by side differed by up to six times).
  ///   Deciding it in one place lets "thick/thin" be adjusted in one line and keeps them from diverging again.
  ///   Warning: it is 1.25. The usual weight of 24 grid icons is 1.5~2, but this product's toolbar draws icons
  ///   at 24px (<c>TOOLBAR_ICON_SIZE</c>), and glyphs with dense lines, like relationship glyphs, looked heavy.
  /// </remarks>
  SVG_ICON_STROKE = 1.25;

  /// <summary>Opacity multiplied onto icons drawn in their own colors (full SVG) when disabled.</summary>
  /// <remarks>
  ///   A monochrome icon dims because the caller passes the disabled color, but a full SVG has its own colors and no
  ///   such path, so it is drawn faintly as a whole.
  ///   Warning: do not hard-code a number per caller: use <see cref="TSvgIcon.DrawState"/> (or
  ///   <c>StateAlpha</c>).
  ///   It is the same value as the disabled pictures of menus and GDI drawing of <c>TImageList</c> (40 %).
  /// </remarks>
  SVG_DISABLED_ALPHA = 0.4;

type
  /// <summary>
  ///   A single SVG icon. Path data is drawn by the canvas itself, and a complete SVG is drawn with Direct2D
  ///   (RenderSvgToBuffer).
  /// </summary>
  TSvgIcon = class
  private
    FBufferCache: TDictionary<UInt64, TArray<Cardinal>>;
    { Geometry of the path icon. Not tied to a device, so once made it is used on any canvas.
      FGeometryTried means "tried making it": an unreadable path is not reread on every draw. }
    FGeometry: ID2D1PathGeometry;
    FGeometryTried: Boolean;
    FPathData: string;
    FStrokeWidth: Single;
    FSvgXml: string;
    { Right after the root <svg of a full SVG (1-based): where to insert the color attribute that decides currentColor.
      0: does not follow AColor (no currentColor, or the root set its own color). }
    FColorAt: Integer;
    FViewBoxH: Single;
    FViewBoxW: Single;

    { Puts the pixel buffer onto the canvas with AAlpha. }
    procedure DrawBuffer(AD2D: TCanvasBase; AX, AY, ASize: Integer; const ABuffer: TArray<Cardinal>; AAlpha: Single);
    function  GetFollowsColor: Boolean;
    function  GetIsColored: Boolean;
    function  PathGeometry: ID2D1PathGeometry;
    { Disabled color icon: own colors with SVG_DISABLED_ALPHA, currentColor parts with AColor as is. }
    function  RenderDisabledBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;
    procedure TrimBufferCache;
    function  RenderPathBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;
    procedure SetPathData(const AValue: string);
    procedure SetStrokeWidth(const AValue: Single);
    procedure SetViewBoxH(const AValue: Single);
    procedure SetViewBoxW(const AValue: Single);
  public
    constructor Create(const APathData: string; AViewBoxW: Single = 24; AViewBoxH: Single = 24; AStrokeWidth: Single = 0);
    /// <summary>Creates an icon from full SVG XML (rendered in its own colors: for multicolor and file
/// icons).</summary>
    /// <remarks>Only where fill, stroke and stop-color are <c>currentColor</c> is AColor of <c>Draw</c> used
    ///   (<see cref="FollowsColor"/>).</remarks>
    constructor CreateFromSvg(const ASvgXml: string);
    destructor Destroy; override;

    /// <summary>
    ///   Draws the icon on a D2D canvas.
    /// </summary>
    /// <param name="AD2D">Target D2D canvas</param>
    /// <param name="AX">Left coordinate (pixels)</param>
    /// <param name="AY">Top coordinate (pixels)</param>
    /// <param name="ASize">Icon size (pixels, square)</param>
    /// <param name="AColor">Fill color</param>
    procedure Draw(AD2D: TCanvasBase; AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0); overload;

    /// <summary>
    ///   Draws the icon fitted to a rectangle.
    /// </summary>
    procedure Draw(AD2D: TCanvasBase; const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0); overload;

    /// <summary>
    ///   Draws according to enabled state: the one place that draws disabled icons.
    /// </summary>
    /// <param name="AColor">Text color of that state (the active color if enabled, the disabled color if not): as
    /// passed to <c>Draw</c> until now.</param>
    /// <param name="AEnabled">If False and the icon is drawn in its own colors (<see cref="IsColored"/>),
    ///   the own-color parts are drawn faintly by multiplying <c>SVG_DISABLED_ALPHA</c>. Monochrome icons and
    ///   <c>currentColor</c> parts stay as they are because AColor is already the disabled color.</param>
    procedure DrawState(AD2D: TCanvasBase; AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean;
      AAlpha: Single = 1.0);

    /// <summary>Opacity used by <see cref="DrawState"/>: lets places calling <c>Draw</c> directly (image lists, places
    ///   with their own alpha) use the same rule. AAlpha as is if enabled or a monochrome icon.</summary>
    /// <remarks>A value multiplied over the whole, so <c>currentColor</c> parts dim too: to keep those parts in the
    ///   text color use <see cref="DrawState"/>.</remarks>
    function StateAlpha(AEnabled: Boolean; AAlpha: Single = 1.0): Single;

    /// <summary>
    ///   Renders into an ASize×ASize ARGB8888 (premul, BGRA) buffer. Used for thumbnails and design-time preview
    ///   without a D2D canvas. True on success (ABuffer = ASize*ASize). AColor is used for the whole of a path icon
    ///   and for <c>currentColor</c> of a full SVG (<see cref="FollowsColor"/>).
    /// </summary>
    function RenderBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;

    /// <summary>Draws a path icon straight onto a Direct2D render target (a canvas that is not TCanvasBase: the form
/// designer).</summary>
    procedure DrawOn(const ATarget: ID2D1RenderTarget; const ARect: D2D_RECT_F; const AColor: D2D1_COLOR_F);

    /// <summary>Whether it is an icon drawn in its own colors (full SVG: <c>AddSvg</c>, file). Path icons
/// (monochrome) are False.</summary>
    property IsColored: Boolean read GetIsColored;
    /// <summary>Whether AColor of <c>Draw</c> is used in the picture: path icons are always True; full SVGs when they
    /// have <c>currentColor</c> and the root did not set its own <c>color</c>.</summary>
    /// <remarks>An icon that is False looks and caches the same when drawn with another color (one buffer per
    /// size).</remarks>
    property FollowsColor: Boolean read GetFollowsColor;
    /// <summary>d attribute value of the SVG &lt;path&gt; used for path rendering.</summary>
    property PathData: string read FPathData write SetPathData;
    /// <summary>
    ///   0 renders fill, >0 renders stroke (outline).
    /// </summary>
    property StrokeWidth: Single read FStrokeWidth write SetStrokeWidth;
    /// <summary>Width of the SVG coordinate area used for path rendering.</summary>
    property ViewBoxW: Single read FViewBoxW write SetViewBoxW;
    /// <summary>Height of the SVG coordinate area used for path rendering.</summary>
    property ViewBoxH: Single read FViewBoxH write SetViewBoxH;
  end;

  /// <summary>
  ///   Registry of SVG icons managed by name. Global static: call directly by class name without an Instance.
  ///   (e.g. TSvgIconRegistry.Draw('add', ...) or SvgIcons.Draw('add', ...))
  /// </summary>
  TSvgIconRegistry = class
  strict private
    class var FIcons: TObjectDictionary<string, TSvgIcon>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Registers an icon with path data (monochrome, recolorable).</summary>
    class procedure Add(const AName, APathData: string; AViewBoxW: Single = 24; AViewBoxH: Single = 24; AStrokeWidth: Single = 0); overload; static;

    /// <summary>Registers an icon with a path made by the fluent builder (TSvgPath) (monochrome,
/// recolorable).</summary>
    class procedure Add(const AName: string; const APath: TSvgPath; AViewBoxW: Single = 24; AViewBoxH: Single = 24; AStrokeWidth: Single = 0); overload; static;

    /// <summary>Registers a full SVG string as AName: drawn in its own colors, and only <c>currentColor</c> follows
/// the color at draw time.</summary>
    /// <param name="AName">Registry name. Overwrites if it already exists.</param>
    /// <param name="ASvgXml">Whole &lt;svg&gt; document. Ignored if empty.</param>
    /// <remarks>Warning: for pictures with several fixed colors, like brand logos. Monochrome icons that must
    ///   follow theme colors use the path <see cref="Add"/>: a full SVG keeps its colors in dark themes too.
    ///   <para>An outline that must follow the theme writes <c>fill</c>, <c>stroke</c> (attribute or inside
    ///   <c>style</c>) and <c>stop-color</c> as <c>currentColor</c>: only that part is drawn with the color of
    ///   <c>Draw</c>. By SVG rules an ancestor <c>g</c> with <c>color</c> wins, and if the root sets
    ///   <c>color</c>, that SVG does not follow the color at draw time.</para></remarks>
    class procedure AddSvg(const AName, ASvgXml: string); static;

    /// <summary>Registers a .svg file (full SVG) as AName. Ignored if the file is missing.</summary>
    class procedure RegisterFromFile(const AName, AFileName: string); static;

    /// <summary>Registers all *.svg in a folder. Name = file name without extension. ARecursive = include
/// subfolders.</summary>
    class procedure RegisterFromFolder(const AFolder: string; ARecursive: Boolean = False); static;

    /// <summary>Returns the icon. nil if none.</summary>
    /// <remarks>Prefixed with <c>segoe:</c>, as in <c>segoe:Save</c>, it is from the Windows icon font
    /// (<c>Vcl.SystemIcons</c>).</remarks>
    class function Get(const AName: string): TSvgIcon; static;

    /// <summary>Draws the icon on a D2D canvas.</summary>
    class procedure Draw(const AName: string; AD2D: TCanvasBase; AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0); static;

    /// <summary>Draws the icon according to enabled state (<see cref="TSvgIcon.DrawState"/>): disabled color icons
/// faintly.</summary>
    class procedure DrawState(const AName: string; AD2D: TCanvasBase; AX, AY, ASize: Integer; AColor: TColor;
      AEnabled: Boolean; AAlpha: Single = 1.0); static;

    /// <summary>Whether the icon exists.</summary>
    class function Contains(const AName: string): Boolean; static;

    /// <summary>Returns all registered icon names sorted. (For the design-time property editor)</summary>
    class function Names: TArray<string>; static;
  end;

  /// <summary>TSvgIconRegistry metaclass: the SvgIcons accessor returns it for calling static methods.</summary>
  TSvgIconRegistryClass = class of TSvgIconRegistry;

/// <summary>
///   Returns the global SVG icon registry (class). Used as SvgIcons.Draw('add', ...).
/// </summary>
function SvgIcons: TSvgIconRegistryClass;


{ ---- SCSvgCanvas ---- }


type
  /// <summary>
  ///   <c>TCanvasBase</c> implementation accumulating SVG markup, so that the same rendering code can produce both
  ///   the screen (D2D) and a vector file.
  ///
  ///   <para>The markup is not made directly but delegated to <see cref="TSvgBuilder"/>, so that number
  ///   formatting (locale independent decimal point), XML escaping and <c>&lt;defs&gt;</c> assembly rules do not
  ///   split into two sets.</para>
  ///
  ///   <para>Text measurement is DirectWrite (<c>TD2DCanvas.MeasureText</c>). Using the same engine as
  ///   the raster backend instead of a GDI approximation, glyph widths on screen and in SVG do not diverge: label
  ///   alignment and overlap avoidance give the same result in both outputs. Measurement needs no render target, so
  ///   it works without a DC binding.</para>
  /// </summary>
  TSvgCanvas = class(TCanvasBase)
  private type
    { Registered pictures: unmultiplied RGBA32. How much to enlarge is decided when drawing, so they are held as pixels. }
    TRegisteredImage = record
      Width: Integer;
      Height: Integer;
      Pixels: TBytes;
    end;
  private
    FBuilder: TSvgBuilder;
    FImages: TList<TRegisteredImage>;
    { id of the picture now placed in the document }
    FWrittenImages: TStringList;
    { For each open group, the scale at which what is drawn inside is placed in the document. FClipDepth is the count. }
    FGroupScales: TArray<TPointF>;
    FClipDepth: Integer;
    FClipCounter: Integer;
    FGlowCounter: Integer;
    FFitTextLength: Boolean;
    FFontBold: Boolean;
    FFontFamily: string;
    FFontItalic: Boolean;
    FFontSize: Single;
    FHeight: Integer;
    { D2D canvas only for text measurement: uses only DirectWrite layout without a render target (see the class comment). }
    FMeasurer: TD2DCanvas;
    FPath: TStringBuilder;
    FWidth: Integer;

    { The current path as a d attribute string. Empty string if empty (the caller skips drawing). }
    function  PathData: string;
    { Style holding ARGB → SVG color and opacity. Made separately for fill and stroke. }
    function  FillStyle(const AColor: TColorArgb): TSvgStyle;
    function  StrokeStyle(const AColor: TColorArgb; AWidth: Single;
      const ADashArray: string = ''): TSvgStyle;
    function  ColorText(const AColor: TColorArgb): string;
    { Registers a two-color linear gradient in defs and returns 'url(#id)'. }
    function  GradientRef(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
      AVertical: Boolean): string;
    { Appends one PathArc piece to the d buffer. }
    procedure AppendArc(ACx, ACy, AR, AStart, ASweep: Single);
    function  CurrentScale: TPointF;
    procedure GroupOpened(AScaleX, AScaleY: Single);
    { Font size in pt to px em height: the same 96/72 conversion as the D2D backend. }
    function  FontPx: Single;
  protected
    { Writes the glow as <filter> (feGaussianBlur). In programs not knowing filters it becomes glyphs in the same place,
  hidden under the glyphs above. }
    procedure DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment; AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean; AUnderline, AStrikeOut: Boolean); override;
  public
    /// <summary>Makes a fixed size SVG surface. The caller defines the coordinate unit (usually 96DPI logical
/// px).</summary>
    /// <param name="AWidth">Document width (viewBox basis).</param>
    /// <param name="AHeight">Document height (viewBox basis).</param>
    constructor Create(AWidth, AHeight: Integer);
    destructor Destroy; override;

    /// <summary>Empties the accumulation buffer and starts a new document. SVG has no resource that can fail, so
/// always True.</summary>
    function  BeginDraw: Boolean; override;
    /// <summary>Closes all unmatched <c>PushClip</c> groups at the end of the document.</summary>
    procedure EndDraw; override;
    /// <summary>Draws a rectangle of document size over it in the given color.</summary>
    /// <remarks>Warning: shapes already accumulated remain in the buffer.</remarks>
    procedure Clear(const AColor: TColorArgb); override;

    /// <summary>Fills the inside of the given rectangle with color and alpha.</summary>
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); override;
    /// <summary>Draws only the border of a rectangle with the given color and thickness.</summary>
    procedure StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>Joins two coordinates with a line segment of the given color and thickness.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>Fills the inside of the circle defined by center and radius with the given color.</summary>
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); override;
    /// <summary>Fills a rectangle with a two-color linear gradient, taking the gradient axis from the rectangle's
/// boundary coordinates.</summary>
    /// <param name="AVertical">True takes the axis top to bottom, False left to right.</param>
    procedure FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb; AVertical: Boolean = True); override;
    /// <summary>Fills the current path with a two-color linear gradient. The gradient axis coordinates come from
/// <c>ABounds</c>.</summary>
    procedure FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean = True); override;
    /// <summary>Empties the accumulated path commands and starts a new path.</summary>
    procedure BeginPath; override;
    /// <summary>Starts a new subpath at the given coordinate without drawing a line.</summary>
    procedure MoveTo(AX, AY: Single); override;
    /// <summary>Adds a straight segment from the current path end to the given coordinate.</summary>
    procedure LineTo(AX, AY: Single); override;
    /// <summary>Adds a cubic Bezier curve defined by two control points from the current path end to the given
/// coordinate.</summary>
    procedure BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single); override;
    /// <summary>Adds an arc given in radians to the path. In a path in progress it is joined by a straight line to the
/// arc start.</summary>
    /// <remarks>A sweep close to or over a full turn is expressed as two half circles in the same
    /// direction.</remarks>
    procedure PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single); override;
    /// <summary>Closes the current subpath by joining its end and start points.</summary>
    procedure ClosePath; override;
    /// <summary>Fills the inside with the given color if the current path is not empty. The path remains in the
/// buffer.</summary>
    procedure FillPath(const AColor: TColorArgb); override;
    /// <summary>Draws only the lines of the current path as a solid line of the given color and thickness.</summary>
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>Draws the lines of the current path with a two-color linear gradient. The gradient axis coordinates
/// come from <c>ABounds</c>.</summary>
    procedure StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean; AWidth: Single); override;
    /// <summary>Draws a fixed length dotted or dashed line on the current path.</summary>
    /// <param name="ADotted">True applies line/gap 1·3, False 6·4, in SVG user units.</param>
    procedure StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean); override;
    /// <summary>Stores the font name, size (pt), bold and italic settings used for later text output and
/// measurement.</summary>
    procedure SetFont(const AFamily: string; ASize: Single; ABold: Boolean = False; AItalic: Boolean = False); override;

    { Warning: must be overridden. The base implementation returns '' / 0, so the resident font
      (<c>Font.Name</c>, <c>PushState</c>/<c>PopState</c>) silently disappears in this backend.
      Using <c>Font.Size := x</c> to change only the size runs the setter as <c>SetFont(GetName, x, …)</c>, and since
      <c>GetName</c> is '' the font name is lost (see the same spot in SCPdfVectorCanvas). }
    /// <summary>Returns the font family name specified for text output and measurement.</summary>
    function  FontFamily: string; override;
    /// <summary>Returns the current font size in pt.</summary>
    function  FontSize: Single; override;
    /// <summary>Returns True if bold is set for the current text.</summary>
    function  FontBold: Boolean; override;
    /// <summary>Returns True if italic is set for the current text.</summary>
    function  FontItalic: Boolean; override;

    /// <summary>Measures and returns the width and height of text with the current font settings using
/// DirectWrite.</summary>
    function  MeasureText(const AText: string): TSizeF; override;
    function  GetFontMetrics: TFontMetrics; override;
    function  LeadingAbove(const AText: string): Single; override;
    procedure SetBoldWeight(AWeight: Integer); override;
    /// <summary>Draws text with the current font. <c>AX</c> is the horizontal alignment reference, <c>AY</c> the top
/// of the text.</summary>
    /// <param name="AAngle">Clockwise rotation angle (degrees) about the alignment reference <c>(AX, AY)</c>.</param>
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment = taLeftJustify; AAngle: Single = 0); override;
    /// <summary>Opens an SVG group that limits later drawing to the given rectangle.</summary>
    procedure PushClip(const ARect: TRectF); override;
    /// <summary>Opens an SVG group that limits later drawing to the current path.</summary>
    /// <remarks>If the path is empty, a group that does not clip is opened. It too is closed with
    /// <c>PopClip</c>.</remarks>
    procedure PushClipPath; override;
    /// <summary>Closes the innermost SVG group if one is open.</summary>
    procedure PopClip; override;
    /// <summary>Applies to the current path a dash pattern given in multiples of line thickness. An empty pattern
/// draws solid.</summary>
    /// <remarks>Warning: dash offset, line cap and join shapes and miter limit are not applied.</remarks>
    procedure StrokePathEx(const AColor: TColorArgb; AWidth: Single;
      const AStroke: TStrokeStyle); override;
    /// <summary>Opens an SVG group applying the given affine transform to later drawing.</summary>
    /// <remarks>Warning: clips and transforms use the same group stack, so close them in reverse order of
    /// opening.</remarks>
    procedure PushTransform(const AMatrix: TMatrix); overload; override;
    /// <summary>Like <c>PopClip</c>, closes the innermost SVG group and ends that group's scope.</summary>
    procedure PopTransform; override;

    /// <summary>Registers pixels and returns a handle. It is put into the document as PNG when first drawn.</summary>
    function  CreateImage(AWidth, AHeight: Integer; APixels: PByte; AStride: Integer;
      AFormat: TCanvasPixelFormat): TCanvasImage; override;
    /// <summary>Releases the pixels of a registered picture. What was already drawn into the document remains, and a
/// released handle is not drawn any more.</summary>
    procedure ReleaseImage(AImage: TCanvasImage); override;
    /// <summary>Inserts a registered picture fitted to the width and height of the given rectangle. Out-of-range
/// handles are skipped.</summary>
    /// <param name="ASmooth">False keeps pixel boundaries: sets SVG <c>image-rendering</c> to <c>pixelated</c>, and
    ///   when enlarging puts in a picture enlarged that much. True leaves it <c>auto</c>.</param>
    procedure DrawImage(AImage: TCanvasImage; const ARect: TRectF;
      AOpacity: Single = 1.0; ASmooth: Boolean = True); override;
    /// <summary>Draws a pixel grid received row-major fitted to the target rectangle. Colors are premultiplied
/// alpha.</summary>
    /// <remarks>With few visible cells a <c>&lt;rect&gt;</c> per cell is written; with many or <c>ASmooth</c>, one
    ///   <c>&lt;image&gt;</c> holding a PNG. Fully transparent cells are not written.
    ///   Nothing is drawn if the grid or rectangle size is not positive or the color array is shorter than the cell
    ///   count.</remarks>
    procedure DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>; AGridW, AGridH: Integer; ASmooth: Boolean); override;

    /// <summary>Assembles the accumulated markup into one <c>&lt;svg&gt;</c> document string and returns it.</summary>
    function  AsSvg: string;
    /// <summary>Saves the <c>AsSvg</c> result as UTF-8. It is an atomic save (write to a temporary file, then
    ///   replace), so even if writing fails midway the existing file is not left truncated.</summary>
    /// <param name="APath">File path to save.</param>
    procedure SaveToFile(const APath: string);

    /// <summary>
    ///   If True, writes the measured width of each text piece as <c>textLength</c>. Even if the viewer's (browser's)
    ///   font differs from the measured one, text does not overlap neighbors or leave gaps. Default False.
    /// </summary>
    property FitTextLength: Boolean read FFitTextLength write FFitTextLength;
    /// <summary>Document height (given at creation).</summary>
    property Height: Integer read FHeight;
    /// <summary>Document width (given at creation).</summary>
    property Width: Integer read FWidth;
  end;


{ ---- SCSvgGraphic ---- }


type
  /// <summary>TGraphic implementation that holds SVG XML and renders it as vectors fitted to the display
/// size.</summary>
  TSvgGraphic = class(TGraphic)
  strict private
    FSvg: AnsiString;    // SVG XML (UTF-8)
    FWidth: Integer;
    FHeight: Integer;
    FCacheBmp: TBitmap;  // cache of the last render result (skips re-rendering on a request of the same size)
    FCacheW: Integer;    // cached render width (px)
    FCacheH: Integer;    // cached render height (px)

    procedure InvalidateCache;
    procedure ParseSize;
  protected
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
    function  GetEmpty: Boolean; override;
    function  GetTransparent: Boolean; override;
    procedure SetTransparent(AValue: Boolean); override;
    function  GetWidth: Integer; override;
    function  GetHeight: Integer; override;
    procedure SetWidth(AValue: Integer); override;
    procedure SetHeight(AValue: Integer); override;
  public
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Reads SVG XML from the stream's current position to the end, removes the UTF-8 BOM and recomputes
/// width and height.</summary>
    procedure LoadFromStream(AStream: TStream); override;
    /// <summary>Writes the held SVG XML bytes at the stream's current position.</summary>
    procedure SaveToStream(AStream: TStream); override;
    /// <summary>Ignores clipboard input and keeps the current SVG.</summary>
    procedure LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE); override;
    /// <summary>Saving to the clipboard is not supported: leaves the format value as is and sets the data and palette
/// handles to 0.</summary>
    procedure SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE); override;

    /// <summary>The held SVG XML (UTF-8).</summary>
    property SvgText: AnsiString read FSvg;
  end;


/// <summary>Icon gathering all paths of the SVG text into one (follows viewBox and line thickness). nil if there
/// is no path.</summary>
function SvgIconOf(const ASvg: string): TSvgIcon;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.AtomicFile,
  Vcl.SystemIcons;
{$ENDREGION}

{ ---- SCSvgBuilder ---- }


const
  LINE_CAP_NAMES: array[TSvgLineCap] of string = ('butt', 'round', 'square');
  LINE_JOIN_NAMES: array[TSvgLineJoin] of string = ('miter', 'round', 'bevel');
  TEXT_ANCHOR_NAMES: array[TSvgTextAnchor] of string = ('start', 'middle', 'end');

var
  { SVG 숫자 출력은 로케일 무관 '.' 소수점이어야 한다 — 콤마 로케일에서 "1,5" 같은 malformed SVG 방지. }
  GSvgFmt: TFormatSettings;

{ 유닛 헬퍼 }

function SvgNum(AValue: Single): string;
begin
  Result := FormatFloat('0.####', AValue, GSvgFmt);
end;

function SvgTranslate(ATX, ATY: Single): string;
begin
  Result := Format('translate(%s %s)', [SvgNum(ATX), SvgNum(ATY)]);
end;

function SvgRotate(ADegrees: Single): string;
begin
  Result := Format('rotate(%s)', [SvgNum(ADegrees)]);
end;

function SvgRotate(ADegrees, ACX, ACY: Single): string;
begin
  Result := Format('rotate(%s %s %s)', [SvgNum(ADegrees), SvgNum(ACX), SvgNum(ACY)]);
end;

function SvgScale(AScale: Single): string;
begin
  Result := Format('scale(%s)', [SvgNum(AScale)]);
end;

function SvgScale(ASX, ASY: Single): string;
begin
  Result := Format('scale(%s %s)', [SvgNum(ASX), SvgNum(ASY)]);
end;

function SvgMatrix(AA, AB, AC, AD, AE, AF: Single): string;
begin
  Result := Format('matrix(%s %s %s %s %s %s)',
    [SvgNum(AA), SvgNum(AB), SvgNum(AC), SvgNum(AD), SvgNum(AE), SvgNum(AF)]);
end;

{$REGION 'TSvgPath'}
class function TSvgPath.New: TSvgPath;
begin
  Result.FData := '';
end;

procedure TSvgPath.AppendCmd(const ACmd: string);
begin
  if FData <> '' then
  begin
    FData := FData + ' ';
  end;

  FData := FData + ACmd;
end;

function TSvgPath.MoveTo(AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('M %s %s', [SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.MoveBy(ADX, ADY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('m %s %s', [SvgNum(ADX), SvgNum(ADY)]));
end;

function TSvgPath.LineTo(AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('L %s %s', [SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.LineBy(ADX, ADY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('l %s %s', [SvgNum(ADX), SvgNum(ADY)]));
end;

function TSvgPath.HLineTo(AX: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('H %s', [SvgNum(AX)]));
end;

function TSvgPath.VLineTo(AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('V %s', [SvgNum(AY)]));
end;

function TSvgPath.CurveTo(AX1, AY1, AX2, AY2, AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('C %s %s %s %s %s %s',
    [SvgNum(AX1), SvgNum(AY1), SvgNum(AX2), SvgNum(AY2), SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.SmoothCurveTo(AX2, AY2, AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('S %s %s %s %s', [SvgNum(AX2), SvgNum(AY2), SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.QuadTo(AX1, AY1, AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('Q %s %s %s %s', [SvgNum(AX1), SvgNum(AY1), SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.ArcTo(ARX, ARY, AXRotDeg: Single; ALargeArc, ASweep: Boolean; AX, AY: Single): TSvgPath;
begin
  Result := Self;
  Result.AppendCmd(Format('A %s %s %s %d %d %s %s',
    [SvgNum(ARX), SvgNum(ARY), SvgNum(AXRotDeg), Ord(ALargeArc), Ord(ASweep), SvgNum(AX), SvgNum(AY)]));
end;

function TSvgPath.Close: TSvgPath;
begin
  Result := Self;
  Result.AppendCmd('Z');
end;

function TSvgPath.ToString: string;
begin
  Result := FData;
end;
{$ENDREGION}

{$REGION 'TSvgStyle'}
class function TSvgStyle.Default: TSvgStyle;
begin
  Result.Fill := 'none';
  Result.FillOpacity := 1.0;
  Result.FillRule := frNonZero;
  Result.Stroke := '';
  Result.StrokeOpacity := 1.0;
  Result.StrokeWidth := 0;
  Result.StrokeDashArray := '';
  Result.LineCap := lcButt;
  Result.LineJoin := ljMiter;
  Result.Opacity := 1.0;
end;

function TSvgStyle.ToAttr: string;
begin
  var LSb := TStringBuilder.Create;
  try
    if Fill <> '' then
      LSb.AppendFormat(' fill="%s"', [Fill]);
    if (FillOpacity < 1.0) and (FillOpacity >= 0) then
      LSb.Append(Format(' fill-opacity="%.2f"', [FillOpacity], GSvgFmt));
    if FillRule = frEvenOdd then
      LSb.Append(' fill-rule="evenodd"');
    if Stroke <> '' then
    begin
      LSb.AppendFormat(' stroke="%s"', [Stroke]);
      if StrokeWidth > 0 then
        LSb.Append(Format(' stroke-width="%.4g"', [StrokeWidth], GSvgFmt));
      if StrokeOpacity < 1.0 then
        LSb.Append(Format(' stroke-opacity="%.2f"', [StrokeOpacity], GSvgFmt));
      if StrokeDashArray <> '' then
        LSb.AppendFormat(' stroke-dasharray="%s"', [StrokeDashArray]);
      if LineCap <> lcButt then
        LSb.AppendFormat(' stroke-linecap="%s"', [LINE_CAP_NAMES[LineCap]]);
      if LineJoin <> ljMiter then
        LSb.AppendFormat(' stroke-linejoin="%s"', [LINE_JOIN_NAMES[LineJoin]]);
    end;

    if (Opacity < 1.0) and (Opacity >= 0) then
      LSb.Append(Format(' opacity="%.2f"', [Opacity], GSvgFmt));
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

{ TSvgGradientStop }

{$ENDREGION}

{$REGION 'TSvgGradientStop'}
constructor TSvgGradientStop.Create(AOffset: Single; const AColor: string; AOpacity: Single);
begin
  Offset := AOffset;
  Color := AColor;
  Opacity := AOpacity;
end;

{ TSvgBuilder }

{$ENDREGION}

{$REGION 'TSvgBuilder'}
constructor TSvgBuilder.Create(AWidth, AHeight: Single);
begin
  inherited Create;
  FWidth := AWidth;
  FHeight := AHeight;
  FDefs := TStringBuilder.Create;
  FElements := TStringBuilder.Create;
end;

constructor TSvgBuilder.Create(AWidth, AHeight: Single; const AViewBox: string);
begin
  Create(AWidth, AHeight);
  FViewBox := AViewBox;
end;

destructor TSvgBuilder.Destroy;
begin
  FDefs.Free;
  FElements.Free;
  inherited;
end;

function TSvgBuilder.EscapeXml(const AText: string): string;
begin
  { 주의: XML 1.0 에 쓸 수 없는 제어 문자(탭·줄바꿈 말고 #0~#31)는 뺀다 — 라벨·셀 값에 하나만 섞여도 브라우저·편집기가
    문서 전체를 파싱 오류로 거부했다. 엔티티(&#11;)로도 쓸 수 없는 문자들이다. }
  Result := AText;
  for var I := Length(Result) downto 1 do
  begin
    if (Result[I] < #32) and not CharInSet(Result[I], [#9, #10, #13]) then
    begin
      Delete(Result, I, 1);
    end;
  end;

  Result := Result.Replace('&', '&amp;');
  Result := Result.Replace('<', '&lt;');
  Result := Result.Replace('>', '&gt;');
  Result := Result.Replace('"', '&quot;');
  Result := Result.Replace('''', '&apos;');
end;

function TSvgBuilder.FloatStr(AValue: Single): string;
begin
  Result := FormatFloat('0.####', AValue, GSvgFmt);
end;

{ 기본 도형 }

function TSvgBuilder.AddCircle(ACX, ACY, AR: Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <circle cx="%s" cy="%s" r="%s"%s/>'#10,
    [FloatStr(ACX), FloatStr(ACY), FloatStr(AR), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddCircle(ACX, ACY, AR: Single; const AFill, AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddCircle(ACX, ACY, AR, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddEllipse(ACX, ACY, ARX, ARY: Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <ellipse cx="%s" cy="%s" rx="%s" ry="%s"%s/>'#10,
    [FloatStr(ACX), FloatStr(ACY), FloatStr(ARX), FloatStr(ARY), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddEllipse(ACX, ACY, ARX, ARY: Single; const AFill, AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddEllipse(ACX, ACY, ARX, ARY, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddImage(AX, AY, AWidth, AHeight: Single; const AHref: string): TSvgBuilder;
begin
  FElements.AppendFormat('  <image x="%s" y="%s" width="%s" height="%s" href="%s"/>'#10,
    [FloatStr(AX), FloatStr(AY), FloatStr(AWidth), FloatStr(AHeight), EscapeXml(AHref)]);
  Result := Self;
end;

function TSvgBuilder.AddLine(AX1, AY1, AX2, AY2: Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <line x1="%s" y1="%s" x2="%s" y2="%s"%s/>'#10,
    [FloatStr(AX1), FloatStr(AY1), FloatStr(AX2), FloatStr(AY2), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddLine(AX1, AY1, AX2, AY2: Single; const AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  LStyle.Stroke := AStroke;
  LStyle.StrokeWidth := AStrokeWidth;
  AddLine(AX1, AY1, AX2, AY2, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddPath(const AData: string; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <path d="%s"%s/>'#10, [AData, AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddPath(const AData, AFill, AStroke: string; AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddPath(AData, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddPath(const APath: TSvgPath; const AStyle: TSvgStyle): TSvgBuilder;
begin
  AddPath(APath.ToString, AStyle);
  Result := Self;
end;

function TSvgBuilder.AddPath(const APath: TSvgPath; const AFill, AStroke: string; AStrokeWidth: Single): TSvgBuilder;
begin
  AddPath(APath.ToString, AFill, AStroke, AStrokeWidth);
  Result := Self;
end;

function TSvgBuilder.PointsToStr(const APoints: array of Single): string;
var
  LSb: TStringBuilder;
begin
  LSb := TStringBuilder.Create;
  try
    var I := 0;
    while I < Length(APoints) - 1 do
    begin
      if I > 0 then
      begin
        LSb.Append(' ');
      end;

      LSb.AppendFormat('%s,%s', [FloatStr(APoints[I]), FloatStr(APoints[I + 1])]);
      Inc(I, 2);
    end;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TSvgBuilder.AddPolygon(const APoints: array of Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <polygon points="%s"%s/>'#10, [PointsToStr(APoints), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddPolygon(const APoints: array of Single; const AFill, AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddPolygon(APoints, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddPolyline(const APoints: array of Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <polyline points="%s"%s/>'#10, [PointsToStr(APoints), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddPolyline(const APoints: array of Single; const AFill, AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddPolyline(APoints, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddRaw(const ASvgXml: string): TSvgBuilder;
begin
  FElements.AppendLine(ASvgXml);
  Result := Self;
end;

function TSvgBuilder.AddRect(AX, AY, AWidth, AHeight: Single; const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <rect x="%s" y="%s" width="%s" height="%s"%s/>'#10,
    [FloatStr(AX), FloatStr(AY), FloatStr(AWidth), FloatStr(AHeight), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddRect(AX, AY, AWidth, AHeight: Single; const AFill, AStroke: string;
  AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddRect(AX, AY, AWidth, AHeight, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddRoundRect(AX, AY, AWidth, AHeight, ARX, ARY: Single;
  const AStyle: TSvgStyle): TSvgBuilder;
begin
  FElements.AppendFormat('  <rect x="%s" y="%s" width="%s" height="%s" rx="%s" ry="%s"%s/>'#10,
    [FloatStr(AX), FloatStr(AY), FloatStr(AWidth), FloatStr(AHeight),
     FloatStr(ARX), FloatStr(ARY), AStyle.ToAttr]);
  Result := Self;
end;

function TSvgBuilder.AddRoundRect(AX, AY, AWidth, AHeight, ARX, ARY: Single;
  const AFill, AStroke: string; AStrokeWidth: Single): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  if AFill <> '' then
  begin
    LStyle.Fill := AFill;
  end;

  if AStroke <> '' then
  begin
    LStyle.Stroke := AStroke;
    LStyle.StrokeWidth := AStrokeWidth;
  end;
  AddRoundRect(AX, AY, AWidth, AHeight, ARX, ARY, LStyle);
  Result := Self;
end;

function TSvgBuilder.AddText(AX, AY: Single; const AText: string; AFontSize: Single;
  const AStyle: TSvgStyle; const AFontFamily: string; AAnchor: TSvgTextAnchor;
  AWeight: TSvgFontWeight; AFontStyle: TSvgFontStyle; ABaseline: TSvgBaseline;
  const ATransform: string; ATextLength: Single): TSvgBuilder;
const
  BASELINE_NAMES: array[TSvgBaseline] of string =
    ('', 'text-before-edge', 'central', 'text-after-edge');
begin
  var LAttr := AStyle.ToAttr;
  LAttr := LAttr + Format(' font-size="%.4g"', [AFontSize], GSvgFmt);
  if AFontFamily <> '' then
    LAttr := LAttr + Format(' font-family="%s"', [EscapeXml(AFontFamily)]);
  if AAnchor <> taStart then
    LAttr := LAttr + Format(' text-anchor="%s"', [TEXT_ANCHOR_NAMES[AAnchor]]);
  if AWeight = fwBold then
    LAttr := LAttr + ' font-weight="bold"';
  if AFontStyle = sfsItalic then
    LAttr := LAttr + ' font-style="italic"';
  if ABaseline <> sbAuto then
    LAttr := LAttr + Format(' dominant-baseline="%s"', [BASELINE_NAMES[ABaseline]]);
  if ATextLength > 0 then
    LAttr := LAttr + Format(' textLength="%s" lengthAdjust="spacingAndGlyphs"', [FloatStr(ATextLength)]);
  if ATransform <> '' then
    LAttr := LAttr + Format(' transform="%s"', [ATransform]);

  FElements.AppendFormat('  <text x="%s" y="%s"%s>%s</text>'#10,
    [FloatStr(AX), FloatStr(AY), LAttr, EscapeXml(AText)]);
  Result := Self;
end;

function TSvgBuilder.AddText(AX, AY: Single; const AText: string;
  AFontSize: Single; const AFill, AFontFamily: string; AAnchor: TSvgTextAnchor): TSvgBuilder;
begin
  var LStyle := TSvgStyle.Default;
  LStyle.Fill := AFill;
  AddText(AX, AY, AText, AFontSize, LStyle, AFontFamily, AAnchor);
  Result := Self;
end;

{ 그래디언트 }

function TSvgBuilder.AddLinearGradient(AX1, AY1, AX2, AY2: Single;
  const AStops: array of TSvgGradientStop): string;
begin
  Inc(FGradientCount);
  Result := Format('grad%d', [FGradientCount]);

  FDefs.AppendFormat('    <linearGradient id="%s" x1="%s" y1="%s" x2="%s" y2="%s">'#10,
    [Result, FloatStr(AX1), FloatStr(AY1), FloatStr(AX2), FloatStr(AY2)]);
  for var LStop in AStops do
  begin
    FDefs.Append(Format('      <stop offset="%.2f" stop-color="%s"', [LStop.Offset, LStop.Color], GSvgFmt));
    if LStop.Opacity < 1.0 then
      FDefs.Append(Format(' stop-opacity="%.2f"', [LStop.Opacity], GSvgFmt));
    FDefs.Append('/>'#10);
  end;
  FDefs.AppendLine('    </linearGradient>');

  Result := Format('url(#%s)', [Result]);
end;

function TSvgBuilder.AddRadialGradient(ACX, ACY, AR: Single;
  const AStops: array of TSvgGradientStop): string;
begin
  Inc(FGradientCount);
  Result := Format('grad%d', [FGradientCount]);

  FDefs.AppendFormat('    <radialGradient id="%s" cx="%s" cy="%s" r="%s">'#10,
    [Result, FloatStr(ACX), FloatStr(ACY), FloatStr(AR)]);
  for var LStop in AStops do
  begin
    FDefs.Append(Format('      <stop offset="%.2f" stop-color="%s"', [LStop.Offset, LStop.Color], GSvgFmt));
    if LStop.Opacity < 1.0 then
      FDefs.Append(Format(' stop-opacity="%.2f"', [LStop.Opacity], GSvgFmt));
    FDefs.Append('/>'#10);
  end;
  FDefs.AppendLine('    </radialGradient>');

  Result := Format('url(#%s)', [Result]);
end;

{ 그룹 }

function TSvgBuilder.BeginGroup(const ATransform, AId: string; AOpacity: Single): TSvgBuilder;
begin
  var LAttr := '';
  if AId <> '' then
    LAttr := LAttr + Format(' id="%s"', [EscapeXml(AId)]);
  if ATransform <> '' then
    LAttr := LAttr + Format(' transform="%s"', [ATransform]);
  if AOpacity < 1.0 then
    LAttr := LAttr + Format(' opacity="%.2f"', [AOpacity], GSvgFmt);
  FElements.AppendFormat('  <g%s>'#10, [LAttr]);
  Result := Self;
end;

function TSvgBuilder.EndGroup: TSvgBuilder;
begin
  FElements.AppendLine('  </g>');
  Result := Self;
end;

function TSvgBuilder.AddDef(const ADefXml: string): TSvgBuilder;
begin
  FDefs.AppendLine('    ' + ADefXml);
  Result := Self;
end;

{ 출력 }

function TSvgBuilder.ToString: string;
begin
  var LSb := TStringBuilder.Create;
  try
    LSb.Append('<?xml version="1.0" encoding="UTF-8"?>'#10);
    { xlink 는 SVG 1.1 소비자(옛 Inkscape·librsvg·Batik·Qt SVG)가 <use>·<image> 의 참조를 읽는 이름공간이다. }
    LSb.AppendFormat('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%s" height="%s"',
      [FloatStr(FWidth), FloatStr(FHeight)]);
    if FViewBox <> '' then
      LSb.AppendFormat(' viewBox="%s"', [FViewBox]);
    LSb.Append('>'#10);

    if FDefs.Length > 0 then
    begin
      LSb.AppendLine('  <defs>');
      LSb.Append(FDefs.ToString);
      LSb.AppendLine('  </defs>');
    end;

    LSb.Append(FElements.ToString);
    LSb.Append('</svg>'#10);
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

procedure TSvgBuilder.SaveToStream(AStream: TStream);
begin
  var LBytes := TEncoding.UTF8.GetBytes(ToString);
  AStream.WriteBuffer(LBytes[0], Length(LBytes));
end;

procedure TSvgBuilder.SaveToFile(const APath: string);
begin
  TFile.WriteAllText(APath, ToString, TEncoding.UTF8);
end;

{$ENDREGION}


{ ---- SCSvg ---- }


function SvgIcons: TSvgIconRegistryClass;
begin
  Result := TSvgIconRegistry;
end;

{ ================================================================ }
{ SVG 래핑 헬퍼                                                      }
{ ================================================================ }

function WrapPathAsSvg(const APath: string; AViewBoxW, AViewBoxH, AStrokeWidth: Single; AColor: TColor): AnsiString;
var
  LHex: string;
begin
  // TColor(0x00BBGGRR) → '#RRGGBB'
  LHex := Format('#%.2x%.2x%.2x', [GetRValue(AColor), GetGValue(AColor), GetBValue(AColor)]);
  // SVG 숫자 출력은 로케일 무관 '.' 소수점이어야 한다 — 콤마 로케일에서 "1,5" 같은 malformed SVG 방지.
  if AStrokeWidth > 0 then
    Result := AnsiString(Format(
      '<svg viewBox="0 0 %g %g"><path d="%s" fill="none" stroke="%s" stroke-width="%g"/></svg>',
      [AViewBoxW, AViewBoxH, APath, LHex, AStrokeWidth], TFormatSettings.Invariant))
  else
    Result := AnsiString(Format(
      '<svg viewBox="0 0 %g %g"><path d="%s" fill="%s"/></svg>',
      [AViewBoxW, AViewBoxH, APath, LHex], TFormatSettings.Invariant));
end;

{ ================================================================ }
{ TSvgIcon                                                        }
{ ================================================================ }

const
  { 주의: <b>작은 아이콘은 키워서 그린 뒤 줄인다</b>. 24 뷰박스에 굵기 1.25 인 선을 <b>16px</b> 로 그리면 실제 굵기가
    <b>0.83px</b> — 1픽셀이 안 된다. 그런 선은 좌표가 픽셀 격자의 어디에 떨어지느냐에 따라
    <b>한 줄에 진하게</b>(예: y=8 → 5.33px, 거의 한 줄) 또는 <b>두 줄에 옅게</b>(y=12 → 8.0px,
    정확히 경계) 나뉜다. 그래서 <b>같은 굵기로 등록해 두어도</b> 아이콘마다 무게가 달라
    보인다 — 가로·세로선이 많은 것은 진하고 사선·곡선이 많은 것은 흐리다.
    주의: <b>3배로 그린 뒤 평균</b>내면 그 갈림이 사라진다. 모든 선이 제 덮개율만큼 고르게
    회색이 되어, 진하고 흐린 차이가 <b>좌표가 아니라 실제 굵기</b>만 따르게 된다.
    주의: <b>값은 처음 한 번만</b> 치른다 — 버퍼가 크기별로 캐시되기 때문이다.
    주의: 큰 아이콘은 선이 이미 1픽셀을 넘어 갈림이 없다. 괜히 3배로 그리면 <b>부드러워지기만</b>
    하므로 문턱을 둔다. }
  SVG_SS_FACTOR = 3;
  SVG_SS_MAX_SIZE = 48;

{ 3×3(또는 N×N) 상자 평균으로 줄인다.
  주의: <b>알파를 곱해 둔 값(premultiplied)</b>이라 채널을 그냥 평균해도 맞는다 — D2D 비트맵이
  그 형식을 요구하므로 원본이 이미 그렇다. 곱하지 않은 값이었다면 색이 가장자리에서 번진다. }
function BoxDownsample(const ASrc: TArray<Cardinal>; ADest, AScale: Integer): TArray<Cardinal>;
begin
  SetLength(Result, ADest * ADest);

  var LSrcW := ADest * AScale;
  var LCount := AScale * AScale;

  for var Y := 0 to ADest - 1 do
  begin
    for var X := 0 to ADest - 1 do
    begin
      var LA := 0;
      var LR := 0;
      var LG := 0;
      var LB := 0;

      for var SY := 0 to AScale - 1 do
      begin
        for var SX := 0 to AScale - 1 do
        begin
          var LPixel := ASrc[(Y * AScale + SY) * LSrcW + (X * AScale + SX)];

          Inc(LB, LPixel and $FF);
          Inc(LG, (LPixel shr 8) and $FF);
          Inc(LR, (LPixel shr 16) and $FF);
          Inc(LA, (LPixel shr 24) and $FF);
        end;
      end;

      Result[Y * ADest + X] := (Cardinal(LA div LCount) shl 24)
        or (Cardinal(LR div LCount) shl 16)
        or (Cardinal(LG div LCount) shl 8)
        or Cardinal(LB div LCount);
    end;
  end;
end;

constructor TSvgIcon.Create(const APathData: string;
  AViewBoxW, AViewBoxH, AStrokeWidth: Single);
begin
  inherited Create;
  FPathData := APathData;
  FViewBoxW := AViewBoxW;
  FViewBoxH := AViewBoxH;
  FStrokeWidth := AStrokeWidth;
  FBufferCache := TDictionary<UInt64, TArray<Cardinal>>.Create;
end;

{ 풀 SVG 에서 currentColor 를 정할 color 속성을 끼울 자리 — 루트 <svg 바로 뒤(1부터). 0: 그릴 때의 색을 따르지 않는다.
  주의: <b>글자를 색으로 바꿔 넣지 않는다</b> — 루트에 color 만 주면 Direct2D 가 SVG 규칙대로 푼다(fill·stroke·style 안·
    stop-color, 조상 g 의 color 가 이김). 글자를 바꾸면 조상의 color 를 무시하게 된다.
  주의: <b>루트가 제 color 를 정했으면 0</b> 이다. 그 SVG 의 currentColor 는 그 색이라 그릴 때의 색이 쓰일 곳이 없다 —
    따른다고 하면 같은 그림이 색마다 캐시에 쌓인다. }
function SvgColorPlace(const ASvg: string): Integer;

  { 루트 태그 안에 color 가 정해졌는가 — color="…" 속성이나 style 안의 color:… (stop-color·flood-color 는 아니다) }
  function TagSetsColor(const ATag: string): Boolean;
  begin
    Result := False;
    var LAt := 1;
    repeat
      LAt := Pos('color', ATag, LAt);
      if LAt = 0 then
      begin
        Exit;
      end;

      var LBefore: Char := ATag[LAt - 1];
      var LAfter := LAt + Length('color');
      while (LAfter <= Length(ATag)) and (ATag[LAfter] <= ' ') do
      begin
        Inc(LAfter);
      end;

      { 앞이 이름의 일부(stop-color, xcolor)면 다른 낱말이다. 속성은 '=', style 안의 선언은 ':' 가 따른다. }
      if (LAfter <= Length(ATag)) and not CharInSet(LBefore, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) and
        CharInSet(ATag[LAfter], ['=', ':']) then
      begin
        Exit(True);
      end;

      Inc(LAt);
    until False;
  end;

begin
  Result := 0;
  if Pos('currentcolor', LowerCase(ASvg)) = 0 then
  begin
    Exit;
  end;

  { 루트 앞의 선언·주석·DOCTYPE 을 건너뛴다. }
  var LAt := 1;
  var LLength := Length(ASvg);
  while LAt <= LLength do
  begin
    LAt := Pos('<', ASvg, LAt);
    if LAt = 0 then
    begin
      Exit;
    end;

    if Copy(ASvg, LAt, 4) = '<!--' then
    begin
      LAt := Pos('-->', ASvg, LAt);
    end
    else if (LAt < LLength) and CharInSet(ASvg[LAt + 1], ['?', '!']) then
    begin
      LAt := Pos('>', ASvg, LAt);
    end
    else
    begin
      Break;
    end;

    if LAt = 0 then
    begin
      Exit;
    end;
  end;

  if (Copy(ASvg, LAt, 4) <> '<svg') or (LAt + 4 > LLength) or not CharInSet(ASvg[LAt + 4], [#9, #10, #13, ' ', '>', '/']) then
  begin
    Exit;
  end;

  var LTagEnd := Pos('>', ASvg, LAt);
  if (LTagEnd = 0) or TagSetsColor(Copy(ASvg, LAt, LTagEnd - LAt)) then
  begin
    Exit;
  end;

  Result := LAt + 4;
end;

constructor TSvgIcon.CreateFromSvg(const ASvgXml: string);
begin
  inherited Create;
  FSvgXml := ASvgXml;
  FColorAt := SvgColorPlace(ASvgXml);
  FBufferCache := TDictionary<UInt64, TArray<Cardinal>>.Create;
end;

destructor TSvgIcon.Destroy;
begin
  FBufferCache.Free;
  inherited;
end;

function TSvgIcon.RenderBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;
begin
  Result := False;
  if ASize <= 0 then
  begin
    Exit;
  end;

  if (FSvgXml = '') and (FPathData = '') then
  begin
    Exit;
  end;

  // 캐시 키: 색을 따르는 아이콘(path, currentColor 가 있는 풀 SVG) = (크기<<32 | 색), 그 밖의 풀 SVG = 크기만(색 무시).
  // 시스템 색(clWhite 등) 은 ColorToRGB 로 실제 RGB 변환(GetRValue 인덱스비트 추출 오류 방지).
  { 주의: 색을 따르지 않는 풀 SVG 의 키에 색을 넣지 말 것 — 같은 그림이 색마다 쌓인다. }
  var LKey: UInt64;
  if (FSvgXml <> '') and (FColorAt = 0) then
  begin
    LKey := UInt64(ASize);
  end
  else
  begin
    LKey := (UInt64(ASize) shl 32) or (Cardinal(ColorToRGB(AColor)) and $FFFFFF);
  end;

  if not FBufferCache.TryGetValue(LKey, ABuffer) then
  begin
    var LSvg: AnsiString;
    if FSvgXml <> '' then
    begin
      // 풀 SVG — 제 색 그대로. currentColor 가 있으면 루트에 color 를 주어 그릴 때의 색을 따르게 한다(SvgColorPlace).
      if FColorAt > 0 then
      begin
        var LRgb := ColorToRGB(AColor);
        LSvg := UTF8Encode(Copy(FSvgXml, 1, FColorAt - 1) + Format(' color="#%.2x%.2x%.2x"',
          [GetRValue(LRgb), GetGValue(LRgb), GetBValue(LRgb)]) + Copy(FSvgXml, FColorAt, MaxInt));
      end
      else
      begin
        LSvg := UTF8Encode(FSvgXml);
      end;
    end
    else
    begin
      // 경로 아이콘은 캔버스가 직접 굽는다(외부 DLL 없이). 그 길이 막혔을 때만 아래 엔진으로 간다.
      if RenderPathBuffer(ASize, AColor, ABuffer) then
      begin
        TrimBufferCache;
        FBufferCache.Add(LKey, ABuffer);

        Exit(True);
      end;

      LSvg := WrapPathAsSvg(FPathData, FViewBoxW, FViewBoxH, FStrokeWidth, ColorToRGB(AColor));
    end;

    { 주의: 작은 아이콘은 키워 그린 뒤 줄인다 — 까닭은 SVG_SS_FACTOR 참조. }
    if ASize > SVG_SS_MAX_SIZE then
    begin
      if not RenderSvgToBuffer(LSvg, ASize, ASize, ABuffer) then
      begin
        Exit;
      end;
    end
    else
    begin
      var LBig: TArray<Cardinal>;
      var LBigSize := ASize * SVG_SS_FACTOR;

      if not RenderSvgToBuffer(LSvg, LBigSize, LBigSize, LBig) then
      begin
        Exit;
      end;

      ABuffer := BoxDownsample(LBig, ASize, SVG_SS_FACTOR);
    end;

    TrimBufferCache;
    FBufferCache.Add(LKey, ABuffer);
  end;

  Result := True;
end;

function TSvgIcon.RenderDisabledBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;
const
  { 색은 24비트다 — 그 위의 비트로 활성 버퍼와 가른다. }
  DISABLED_KEY = $1000000;
begin
  var LRgb := Cardinal(ColorToRGB(AColor)) and $FFFFFF;
  var LKey := (UInt64(ASize) shl 32) or DISABLED_KEY or LRgb;

  if FBufferCache.TryGetValue(LKey, ABuffer) then
  begin
    Exit(True);
  end;

  { 화소마다 currentColor 가 차지하는 몫을 안다: 검정으로 그린 것과 흰색으로 그린 것의 차이가 그 몫이다(알파를 곱한 값이라
    검정은 0, 흰색은 몫 그대로 더해진다). 가려진 순서·가장자리·그라데이션까지 그대로 맞는다. }
  var LOnBlack, LOnWhite: TArray<Cardinal>;
  if not RenderBuffer(ASize, clBlack, LOnBlack) or not RenderBuffer(ASize, clWhite, LOnWhite) then
  begin
    Exit(False);
  end;

  { BGRA 의 차례 }
  var LColor: array[0..2] of Integer;
  LColor[0] := GetBValue(LRgb);
  LColor[1] := GetGValue(LRgb);
  LColor[2] := GetRValue(LRgb);

  SetLength(ABuffer, Length(LOnBlack));
  for var I := 0 to High(ABuffer) do
  begin
    var LOwn := LOnBlack[I];
    var LAlpha := Integer(LOwn shr 24);
    var LShare := EnsureRange(Integer((LOnWhite[I] shr 8) and $FF) - Integer((LOwn shr 8) and $FF), 0, LAlpha);

    var LPixel := Cardinal(Min(255, Round((LAlpha - LShare) * SVG_DISABLED_ALPHA) + LShare)) shl 24;
    for var J := 0 to 2 do
    begin
      var LChannel := Integer((LOwn shr (J * 8)) and $FF);
      var LMixed := Round(LChannel * SVG_DISABLED_ALPHA + LShare * LColor[J] / 255);
      LPixel := LPixel or (Cardinal(Min(LMixed, Integer(LPixel shr 24))) shl (J * 8));
    end;

    ABuffer[I] := LPixel;
  end;

  TrimBufferCache;
  FBufferCache.Add(LKey, ABuffer);

  Result := True;
end;

procedure TSvgIcon.TrimBufferCache;
const
  MAX_BUFFERS = 24;
begin
  { 주의: (크기, 색)마다 버퍼를 하나씩 든다. 색이 연속으로 바뀌는 그리기(상태 전환의 중간색)는 호출마다 새 색이라
    버퍼가 끝없이 는다 — 아이콘은 프로세스가 끝날 때까지 살아 있다. 넘으면 통째로 비운다. }
  if FBufferCache.Count >= MAX_BUFFERS then
  begin
    FBufferCache.Clear;
  end;
end;

function TSvgIcon.GetFollowsColor: Boolean;
begin
  Result := (FSvgXml = '') or (FColorAt > 0);
end;

function TSvgIcon.GetIsColored: Boolean;
begin
  Result := FSvgXml <> '';
end;

function TSvgIcon.PathGeometry: ID2D1PathGeometry;
begin
  if not FGeometryTried then
  begin
    FGeometryTried := True;
    FGeometry := TD2DCanvas.CreateSvgPathGeometry(FPathData);
  end;

  Result := FGeometry;
end;

function TSvgIcon.RenderPathBuffer(ASize: Integer; AColor: TColor; out ABuffer: TArray<Cardinal>): Boolean;
begin
  Result := False;
  ABuffer := nil;

  var LGeometry := PathGeometry;
  if (LGeometry = nil) or (ASize <= 0) then
  begin
    Exit;
  end;

  // 화면 밖 비트맵에 벡터로 그린 뒤 화소를 꺼낸다(알파를 곱해 둔 BGRA — 엔진이 내던 버퍼와 같은 형식).
  var LCanvas := TD2DBitmapCanvas.Create(ASize, ASize);
  try
    if not LCanvas.BeginDraw then
    begin
      Exit;
    end;

    try
      LCanvas.Clear(TColorArgb.Transparent);
      LCanvas.DrawSvgPathGeometry(LGeometry, TRectF.Create(0, 0, ASize, ASize),
        FViewBoxW, FViewBoxH, FStrokeWidth, ColorToRGB(AColor), 1.0);
    finally
      LCanvas.EndDraw;
    end;

    SetLength(ABuffer, ASize * ASize);
    Result := LCanvas.CopyPixelsTo(PByte(ABuffer), ASize * 4);
    if not Result then
    begin
      ABuffer := nil;
    end;
  finally
    LCanvas.Free;
  end;
end;

procedure TSvgIcon.Draw(AD2D: TCanvasBase; AX, AY, ASize: Integer;
  AColor: TColor; AAlpha: Single);
var
  LBuf: TArray<Cardinal>;
begin
  if AD2D = nil then
  begin
    Exit;
  end;

  // ARGB 버퍼 계산(캐시). 손잡이는 발급한 캔버스에 종속이라 캐시하지 않고 매 Draw 마다
  // 현재 캔버스로 만든다 — 캔버스가 바뀌면 남의 손잡이가 된다. 버퍼는 캔버스 독립이다.
  { 주의: 경로 아이콘은 <b>굽지 않고</b> D2D 지오메트리로 바로 그린다 — 외부 DLL 이 필요 없고, 어느 크기·배율에서나
    선명하다. 기본 컨트롤의 아이콘(닫기·화살표·펼치기 표시)이 전부 이 길이라, 여기가 DLL 에 기대면 DLL 을 싣지 않은
    앱은 아이콘이 전부 빈다. D2D 가 아닌 캔버스(PDF·SVG 내보내기)는 아래의 버퍼 경로로 간다. }
  if (FSvgXml = '') and (AD2D is TD2DCanvas) then
  begin
    var LGeometry := PathGeometry;
    if LGeometry <> nil then
    begin
      TD2DCanvas(AD2D).DrawSvgPathGeometry(LGeometry, TRectF.Create(AX, AY, AX + ASize, AY + ASize),
        FViewBoxW, FViewBoxH, FStrokeWidth, AColor, AAlpha);

      Exit;
    end;
  end;

  if RenderBuffer(ASize, AColor, LBuf) then
  begin
    DrawBuffer(AD2D, AX, AY, ASize, LBuf, AAlpha);
  end;
end;

procedure TSvgIcon.DrawBuffer(AD2D: TCanvasBase; AX, AY, ASize: Integer; const ABuffer: TArray<Cardinal>;
  AAlpha: Single);
begin
  { 주의: <b>ID2D1Bitmap 을 거치지 않는다</b> — 그것은 D2D 면에만 쓸 수 있어,
    이 아이콘을 PDF·SVG 로 내보내면 <b>통째로 빠진다</b>. 화소는 어차피 RenderBuffer 가
    만들므로, 손잡이로 올리면 어느 캔버스에나 나간다. }
  var LImage := AD2D.CreateImage(ASize, ASize, PByte(ABuffer), ASize * 4, scpfPBgra32);
  if LImage = 0 then
  begin
    Exit;
  end;

  try
    AD2D.DrawImage(LImage, TRectF(Rect(AX, AY, AX + ASize, AY + ASize)), AAlpha);
  finally
    AD2D.ReleaseImage(LImage);
  end;
end;

procedure TSvgIcon.Draw(AD2D: TCanvasBase; const ARect: TRect;
  AColor: TColor; AAlpha: Single);
begin
  Draw(AD2D, ARect.Left, ARect.Top, Min(ARect.Width, ARect.Height), AColor, AAlpha);
end;

function TSvgIcon.StateAlpha(AEnabled: Boolean; AAlpha: Single): Single;
begin
  Result := AAlpha;
  if not AEnabled and IsColored then
  begin
    Result := AAlpha * SVG_DISABLED_ALPHA;
  end;
end;

procedure TSvgIcon.DrawState(AD2D: TCanvasBase; AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean;
  AAlpha: Single);
begin
  { currentColor 부분은 AColor 가 이미 비활성 색이다 — 통째로 옅게 하면 두 번 흐려져 거의 보이지 않는다. }
  var LBuf: TArray<Cardinal>;
  if (AD2D <> nil) and not AEnabled and IsColored and FollowsColor and RenderDisabledBuffer(ASize, AColor, LBuf) then
  begin
    DrawBuffer(AD2D, AX, AY, ASize, LBuf, AAlpha);
    Exit;
  end;

  Draw(AD2D, AX, AY, ASize, AColor, StateAlpha(AEnabled, AAlpha));
end;

function SvgIconOf(const ASvg: string): TSvgIcon;

  function Attribute(const AName: string; AFrom: Integer; out AValue: string): Integer;
  begin
    Result := Pos(AName + '="', ASvg, AFrom);
    if Result = 0 then
      Exit;
    var Start := Result + Length(AName) + 2;
    var Stop := Pos('"', ASvg, Start);
    AValue := Copy(ASvg, Start, Stop - Start);
    Result := Stop;
  end;

begin
  Result := nil;
  var PathData := '';
  var At := 1;
  var Value: string;
  repeat
    At := Attribute(' d', At, Value);
    if At > 0 then
      PathData := PathData + ' ' + Value;
  until At = 0;
  if Trim(PathData) = '' then
    Exit;
  var ViewW: Single := 24;
  var ViewH: Single := 24;
  if Attribute('viewBox', 1, Value) > 0 then
  begin
    var Parts := Value.Split([' '], TStringSplitOptions.ExcludeEmpty);
    if Length(Parts) = 4 then
    begin
      ViewW := StrToFloatDef(Parts[2], 24, TFormatSettings.Invariant);
      ViewH := StrToFloatDef(Parts[3], 24, TFormatSettings.Invariant);
    end;
  end;
  { a line icon (fill none): drawn as strokes }
  var Stroke: Single := 0;
  if Pos('fill="none"', ASvg) > 0 then
    Stroke := if Attribute('stroke-width', 1, Value) > 0 then StrToFloatDef(Value, 1.5, TFormatSettings.Invariant) else 1.5;
  Result := TSvgIcon.Create(Trim(PathData), ViewW, ViewH, Stroke);
end;

procedure TSvgIcon.DrawOn(const ATarget: ID2D1RenderTarget; const ARect: D2D_RECT_F; const AColor: D2D1_COLOR_F);
begin
  var LGeometry := PathGeometry;
  if (ATarget = nil) or (LGeometry = nil) or (FViewBoxW <= 0) or (FViewBoxH <= 0) then
  begin
    Exit;
  end;

  var LBrush: ID2D1SolidColorBrush;
  if ATarget.CreateSolidColorBrush(AColor, nil, LBrush) < 0 then
  begin
    Exit;
  end;

  // 뷰박스 → 대상 사각형, 그 위에 타깃이 이미 가진 변환.
  var LKept: D2D_MATRIX_3X2_F;
  ATarget.GetTransform(LKept);
  var LScaleX := (ARect.right - ARect.left) / FViewBoxW;
  var LScaleY := (ARect.bottom - ARect.top) / FViewBoxH;
  var LMatrix: D2D_MATRIX_3X2_F;
  LMatrix._11 := LScaleX * LKept._11;
  LMatrix._12 := LScaleX * LKept._12;
  LMatrix._21 := LScaleY * LKept._21;
  LMatrix._22 := LScaleY * LKept._22;
  LMatrix._31 := ARect.left * LKept._11 + ARect.top * LKept._21 + LKept._31;
  LMatrix._32 := ARect.left * LKept._12 + ARect.top * LKept._22 + LKept._32;
  ATarget.SetTransform(LMatrix);
  try
    if FStrokeWidth > 0 then
    begin
      ATarget.DrawGeometry(LGeometry, LBrush, FStrokeWidth);
    end
    else
    begin
      ATarget.FillGeometry(LGeometry, LBrush);
    end;
  finally
    ATarget.SetTransform(LKept);
  end;
end;

procedure TSvgIcon.SetPathData(const AValue: string);
begin
  if FPathData = AValue then
  begin
    Exit;
  end;

  FPathData := AValue;
  FBufferCache.Clear;   // 렌더 입력 변경 — 비트맵 캐시 무효화
  FGeometry := nil;
  FGeometryTried := False;
end;

procedure TSvgIcon.SetStrokeWidth(const AValue: Single);
begin
  if SameValue(FStrokeWidth, AValue) then
  begin
    Exit;
  end;

  FStrokeWidth := AValue;
  FBufferCache.Clear;   // 렌더 입력 변경 — 비트맵 캐시 무효화
end;

procedure TSvgIcon.SetViewBoxH(const AValue: Single);
begin
  if SameValue(FViewBoxH, AValue) then
  begin
    Exit;
  end;

  FViewBoxH := AValue;
  FBufferCache.Clear;   // 렌더 입력 변경 — 비트맵 캐시 무효화
end;

procedure TSvgIcon.SetViewBoxW(const AValue: Single);
begin
  if SameValue(FViewBoxW, AValue) then
  begin
    Exit;
  end;

  FViewBoxW := AValue;
  FBufferCache.Clear;   // 렌더 입력 변경 — 비트맵 캐시 무효화
end;

{ ================================================================ }
{ TSvgIconRegistry                                                }
{ ================================================================ }

class procedure TSvgIconRegistry.Add(const AName, APathData: string;
  AViewBoxW, AViewBoxH, AStrokeWidth: Single);
begin
  FIcons.AddOrSetValue(AName, TSvgIcon.Create(APathData, AViewBoxW, AViewBoxH, AStrokeWidth));
end;

class procedure TSvgIconRegistry.Add(const AName: string; const APath: TSvgPath;
  AViewBoxW, AViewBoxH, AStrokeWidth: Single);
begin
  Add(AName, APath.ToString, AViewBoxW, AViewBoxH, AStrokeWidth);
end;

class procedure TSvgIconRegistry.AddSvg(const AName, ASvgXml: string);
begin
  if ASvgXml = '' then
  begin
    Exit;
  end;

  FIcons.AddOrSetValue(AName, TSvgIcon.CreateFromSvg(ASvgXml));
end;

class procedure TSvgIconRegistry.RegisterFromFile(const AName, AFileName: string);
begin
  if not TFile.Exists(AFileName) then
  begin
    Exit;
  end;

  var LSvg := TFile.ReadAllText(AFileName, TEncoding.UTF8);
  if LSvg = '' then
  begin
    Exit;
  end;

  FIcons.AddOrSetValue(AName, TSvgIcon.CreateFromSvg(LSvg));
end;

class procedure TSvgIconRegistry.RegisterFromFolder(const AFolder: string; ARecursive: Boolean);
var
  LOption: TSearchOption;
begin
  if not TDirectory.Exists(AFolder) then
  begin
    Exit;
  end;

  if ARecursive then
  begin
    LOption := TSearchOption.soAllDirectories;
  end
  else
  begin
    LOption := TSearchOption.soTopDirectoryOnly;
  end;

  for var LFile in TDirectory.GetFiles(AFolder, '*.svg', LOption) do
  begin
    RegisterFromFile(TPath.GetFileNameWithoutExtension(LFile), LFile);
  end;
end;

class function TSvgIconRegistry.Get(const AName: string): TSvgIcon;
begin
  if FIcons.TryGetValue(AName, Result) then
  begin
    Exit;
  end;

  { segoe:<name> - an icon of Windows' icon font: its outline is registered the first time it is asked for }
  var LPathData: string;
  if TSystemIcons.PathOf(AName, LPathData) then
  begin
    Result := TSvgIcon.Create(LPathData, TSystemIcons.ViewBox, TSystemIcons.ViewBox, 0);
    FIcons.Add(AName, Result);
  end
  else
  begin
    Result := nil;
  end;
end;

class function TSvgIconRegistry.Contains(const AName: string): Boolean;
begin
  Result := Get(AName) <> nil;
end;

class function TSvgIconRegistry.Names: TArray<string>;
begin
  Result := FIcons.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

class procedure TSvgIconRegistry.Draw(const AName: string; AD2D: TCanvasBase;
  AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single);
var
  LIcon: TSvgIcon;
begin
  LIcon := Get(AName);
  if LIcon <> nil then
  begin
    LIcon.Draw(AD2D, AX, AY, ASize, AColor, AAlpha);
  end;
end;

class procedure TSvgIconRegistry.DrawState(const AName: string; AD2D: TCanvasBase;
  AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean; AAlpha: Single);
begin
  var LIcon := Get(AName);
  if LIcon <> nil then
  begin
    LIcon.DrawState(AD2D, AX, AY, ASize, AColor, AEnabled, AAlpha);
  end;
end;

{ ================================================================ }
{ 기본 아이콘 등록                                                   }
{ ================================================================ }

{ 모서리 둥근 <b>네모 박스 안에 숫자를 파낸</b> 경로를 만든다. <c>ASegments</c> 는 일곱 마디 중 켤 것을
  <c>'ABCDEFG'</c> 로 적은 것이다(A=위, B=오른위, C=오른아래, D=아래, E=왼아래, F=왼위, G=가운데).

  주의: <b>파냄은 <u>반대 방향</u>으로 그린 하위 경로다.</b> 바깥 박스가 시계 방향이므로 숫자
    마디는 <b>반시계</b>(<c>v…h…V…z</c>)로 적어야 구멍이 된다 — 같은 방향으로 적으면 메워져
    <b>아무것도 보이지 않는다</b>. 아래 상수들이 전부 그 차례로 적혀 있다.

  주의: <b>파낼 조각끼리 <u>겹치면 안 된다</u>.</b> 겹친 자리는 <b>두 채움 규칙 어느 쪽에서도</b>
    되메워진다 — even-odd 면 두 번 건너 다시 안쪽이 되고, nonzero 면 감김이 -2 가 되어 역시
    0 이 아니다. 그래서 가로 마디는 <b>안쪽 칸만</b>, 세로 마디는 <b>바깥 칸만</b> 쓴다(모서리에서
    맞닿기만 하고 포개지지 않는다). 처음 판은 A 와 F, B 와 C 가 포개져 있었다 — 숫자 한가운데에
    <b>메워진 자국</b>이 남는 결함이고, 켜는 마디가 그 짝인 숫자에서만 나므로 눈으로 훑어서는
    못 찾는다.

  주의: <b>비례 숫자 대신 마디로 그리는 까닭</b>: <c>heading-1</c>~<c>-6</c> 처럼 손으로 그리면
    열 개 중 어느 하나가 16px 에서 뭉개져도 알아채기 어렵다. 마디는 열 개가 <b>같은 규칙</b>이라
    한 번 맞으면 전부 맞는다.

  주의: <c>'1'</c> 만 마디를 가운데로 옮긴다 — 오른쪽 둘(B·C)만 켜면 숫자가 깃발 오른쪽 끝에
    붙어 <b>치우쳐</b> 보인다. }
function BookmarkDigitPath(const ASegments: string): string;
const
  { 주의: <b>깃발이 아니라 <u>네모 박스</u>다</b>. 깃발 모양으로는 숫자가
    들어갈 자리가 모자란다 — 아래로 갈수록 좁아지는 꼬리가 세로를 먹고, 폭도 12 밖에 안 된다.
    모서리만 둥근 사각은 <b>안쪽이 온전히 네모</b>라 같은 24 안에서 숫자를 12×13 까지 키울 수
    있다(깃발로는 10×10). }
  BOX = 'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z';
  { 가로 마디는 <b>안쪽 칸</b>(x 8.4~15.6), 세로 마디는 <b>바깥 칸</b>(x 6~8.4 · 15.6~18)만
    쓴다 — 아래 주의: 겹침 주의. 세로는 y 12 에서 위아래로 갈린다. }
  SEG_A = 'M8.4 5.5v2.4h7.2V5.5z';
  SEG_B = 'M15.6 5.5v6.5h2.4V5.5z';
  SEG_C = 'M15.6 12v6.5h2.4V12z';
  SEG_D = 'M8.4 16.1v2.4h7.2v-2.4z';
  SEG_E = 'M6 12v6.5h2.4V12z';
  SEG_F = 'M6 5.5v6.5h2.4V5.5z';
  SEG_G = 'M8.4 10.8v2.4h7.2v-2.4z';
  { '1' 전용 — 가운데로 옮긴 세로 마디 둘. }
  SEG_B1 = 'M10.8 5.5v6.5h2.4V5.5z';
  SEG_C1 = 'M10.8 12v6.5h2.4V12z';
begin
  Result := BOX;

  var LOne := ASegments = 'BC';

  for var LSeg in ASegments do
  begin
    case LSeg of
      'A': Result := Result + SEG_A;
      'B':
        begin
          if LOne then
          begin
            Result := Result + SEG_B1;
          end
          else
          begin
            Result := Result + SEG_B;
          end;
        end;
      'C':
        begin
          if LOne then
          begin
            Result := Result + SEG_C1;
          end
          else
          begin
            Result := Result + SEG_C;
          end;
        end;
      'D': Result := Result + SEG_D;
      'E': Result := Result + SEG_E;
      'F': Result := Result + SEG_F;
      'G': Result := Result + SEG_G;
    end;
  end;
end;

procedure RegisterDefaultIcons;
begin

  { Material Design Icons (24x24 viewBox) }
  { 주의: 채우는 그림에서 안쪽 부경로는 바깥과 <b>반대로</b> 돌아야 구멍이 된다(nonzero). 선만 있는 그림은 SVG_ICON_STROKE 를
    준다. 구멍이 막힌 그림은 tests\vcl\svg 의 Icons_KeepTheirHoles 가 찾는다.
    여기서 새로 그린 것(Material 이 아님): field-checkbox, field-date, field-number, field-email, field-label,
    field-select, field-radio, paragraph. }

  { 주의: <b>파일·편집 아이콘은 <u>선</u>으로 그린다</b>. 이 레지스트리는 대부분
    <b>채움</b>(<c>AStrokeWidth</c> 기본값 0)인데, 채움판에서 선처럼 보이는 것은 path 에 두께가
    박힌 <b>채운 막대</b>라 그 두께가 아이콘마다 흩어지기 쉽다(나란히 서면 여섯 배까지 차이 난다).
    주의: 기준: <b>24 격자 · 광학 상자 20×20(여백 2) · 선 굵기 2</b>. 제노그램·앱이 나중에
    등록한 26종이 이미 이 규칙이라 그쪽에 맞춘다.
    주의: <b>채움을 의도한 것은 그대로 둔다</b>(사람 실루엣·핀·별표) — 선으로 바꾸면 뜻이 달라진다. }

  { 파일 }
  { SQL 문서 — 파일 + 'S' 글자 }
  { JS 스크립트 문서 — 파일 + 중괄호 }
  TSvgIconRegistry.Add('file-script',
    'M14 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V8l-6-6z' +
    'M6 4h7v5h5v11H6V4zM13 4l5 5h-5V4z' +
    'M10 12.5c0-.3-.1-.5-.4-.6l-.6-.2v-.4l.6-.2c.3-.1.4-.3.4-.6v-.7c0-.5.3-.8.8-.8h.2v.6h-.1c-.2 0-.3.1-.3.3v.7c0 .4-.2.6-.5.7v.1c.3.1.5.4.5.7v.7c0 .2.1.3.3.3h.1v.6h-.2c-.5 0-.8-.3-.8-.8v-.7z' +
    'M14 12.5c0 .5.3.8.8.8h.2v-.6h-.1c-.2 0-.3-.1-.3-.3v-.7c0-.4-.2-.6-.5-.7v-.1c.3-.1.5-.4.5-.7v-.7c0-.2-.1-.3-.3-.3h-.1v-.6h.2c.5 0 .8.3.8.8v.7c0 .3.1.5.4.6l.6.2v.4l-.6.2c-.3.1-.4.3-.4.6v.7z');
  TSvgIconRegistry.Add('file-open',
    'M3 19V5h6l2 2h10v12z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('file-save',
    'M4 4h13l3 3v13H4z M8 4v5h7V4 M7 13h10v7H7z', 24, 24, SVG_ICON_STROKE);

  { 모두 저장 — 앞 플로피(file-save 를 +2,+2 이동) + 뒤 시트의 상단/좌측 모서리(L).
    뒤 모서리가 좌상단으로 삐져나와 '여러 개' 를 표현. 두 모서리 rect 는
    겹치지 않게 배치(even-odd 상쇄 회피). }

  { 편집 }
  TSvgIconRegistry.Add('edit-undo',
    'M12.5 8c-2.65 0-5.05 1-6.9 2.6L2 7v9h9l-3.62-3.62c1.39-1.16 3.16-1.88 5.12-1.88' +
    'c3.54 0 6.55 2.31 7.6 5.5l2.37-.78C21.08 11.03 17.15 8 12.5 8z');
  TSvgIconRegistry.Add('edit-redo',
    'M18.4 10.6C16.55 9 14.15 8 11.5 8c-4.65 0-8.58 3.03-9.96 7.22L3.9 16c1.05-3.19' +
    ' 4.05-5.5 7.6-5.5 1.95 0 3.73.72 5.12 1.88L13 16h9V7l-3.6 3.6z');
  TSvgIconRegistry.Add('edit-cut',
    'M9.64 7.64c.23-.5.36-1.05.36-1.64 0-2.21-1.79-4-4-4S2 3.79 2 6s1.79 4 4 4c.59 0' +
    ' 1.14-.13 1.64-.36L10 12l-2.36 2.36C7.14 14.13 6.59 14 6 14c-2.21 0-4 1.79-4 4s1.79' +
    ' 4 4 4 4-1.79 4-4c0-.59-.13-1.14-.36-1.64L12 14l7 7h3v-1L9.64 7.64z' +
    'M6 8c-1.1 0-2-.89-2-2s.9-2 2-2 2 .89 2 2-.9 2-2 2zm0 12c-1.1 0-2-.89-2-2s.9-2 2-2' +
    ' 2 .89 2 2-.9 2-2 2z' +
    'M19 3l-6 6 2 2 7-7V3z');
  TSvgIconRegistry.Add('edit-copy',
    'M16 1H4c-1.1 0-2 .9-2 2v14h2V3h12V1z' +
    'M19 5H8c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2V7c0-1.1-.9-2-2-2zm0 16H8V7h11v14z');
  TSvgIconRegistry.Add('edit-paste',
    'M19 2h-4.18C14.4.84 13.3 0 12 0c-1.3 0-2.4.84-2.82 2H5c-1.1 0-2 .9-2 2v16c0 1.1.9' +
    ' 2 2 2h14c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zm-7 0c.55 0 1 .45 1 1s-.45 1-1 1-1-.45-1-1' +
    ' .45-1 1-1zm7 18H5V4h2v3h10V4h2v16z');

  { 검색 — 돋보기.

    주의: <b>손잡이는 원에 <u>닿아야</u> 한다</b>. 사이가 조금이라도 뜨면 16px 로 줄었을 때
    「동그라미 하나와 따로 떨어진 짧은 선」으로 보여 돋보기로 읽히지 않는다.
    주의: 비율은 VS Code·Lucide·Fluent 와 같게 — 반지름 8, 손잡이는 21,21 에서 원에 닿는 16.65 까지. }
  TSvgIconRegistry.Add('search',
    'M11 3a8 8 0 1 0 0 16 8 8 0 0 0 0-16 M21 21L16.65 16.65', 24, 24, SVG_ICON_STROKE);

  { 확대 — 돋보기 + 가운데 십자. 문서·이미지 뷰어에서 쓴다.
    주의: 돋보기는 <c>search</c> 와 <b>같은 모양</b>이어야 한다 — 한 화면에 나란히 서는 일이 잦다. }
  TSvgIconRegistry.Add('zoom-in',
    'M11 3a8 8 0 1 0 0 16 8 8 0 0 0 0-16 M21 21L16.65 16.65 M11 7v8 M7 11h8', 24, 24, SVG_ICON_STROKE);

  { 축소 — 돋보기 + 가운데 빼기 }
  TSvgIconRegistry.Add('zoom-out',
    'M11 3a8 8 0 1 0 0 16 8 8 0 0 0 0-16 M21 21L16.65 16.65 M7 11h8', 24, 24, SVG_ICON_STROKE);

  { 실제 크기(100%) — 돋보기 + 가운데 「1」. zoom-in/zoom-out 과 같은 돋보기·같은 획 두께로
    한 식구임을 보인다. 주의: 레지스트리에 「실제 크기」 뜻의 아이콘이 없어 여기서 만든다
    (미리보기 툴바의 그 단추는 글자 「100%」만 있어 아이콘 자리가 비어 보였다). }

  { 실행 }
  TSvgIconRegistry.Add('stop',
    'M6 6h12v12H6zM8 8v8h8V8H8z');
  { 녹화 — 빨간 원이 컨셉이지만 단색 PathGeometry 라 단순 솔리드 원 }
  TSvgIconRegistry.Add('record',
    'M12 6c3.31 0 6 2.69 6 6s-2.69 6-6 6-6-2.69-6-6 2.69-6 6-6z');

  { 보기 }
  TSvgIconRegistry.Add('sidebar',
    'M3 5v14h18V5H3zm16 12H9V7h10v10zM5 7h2v10H5V7z');
  TSvgIconRegistry.Add('minimap',
    'M3 3h18v18H3V3zm16 16V5H5v14h14z' +
    'M7 7h4v4H7V7zm0 6h4v4H7v-4zm6-6h4v10h-4V7z');
  TSvgIconRegistry.Add('wrap',
    'M4 19h6v-2H4v2zM20 5H4v2h16V5zm-3 6H4v2h13.25c1.1 0 2 .9 2 2s-.9 2-2 2H15v-2l-3 3' +
    ' 3 3v-2h2c2.21 0 4-1.79 4-4s-1.79-4-4-4z');

  { 테마 }
  TSvgIconRegistry.Add('theme-light',
    'M12 7c-2.76 0-5 2.24-5 5s2.24 5 5 5 5-2.24 5-5-2.24-5-5-5z' +
    'M2 13h2c.55 0 1-.45 1-1s-.45-1-1-1H2c-.55 0-1 .45-1 1s.45 1 1 1z' +
    'M20 13h2c.55 0 1-.45 1-1s-.45-1-1-1h-2c-.55 0-1 .45-1 1s.45 1 1 1z' +
    'M11 2v2c0 .55.45 1 1 1s1-.45 1-1V2c0-.55-.45-1-1-1s-1 .45-1 1z' +
    'M11 20v2c0 .55.45 1 1 1s1-.45 1-1v-2c0-.55-.45-1-1-1s-1 .45-1 1z' +
    'M5.99 4.58c-.39-.39-1.03-.39-1.41 0-.39.39-.39 1.03 0 1.41l1.06 1.06' +
    'c.39.39 1.03.39 1.41 0s.39-1.03 0-1.41L5.99 4.58z' +
    'M18.36 16.95c-.39-.39-1.03-.39-1.41 0-.39.39-.39 1.03 0 1.41l1.06 1.06' +
    'c.39.39 1.03.39 1.41 0 .39-.39.39-1.03 0-1.41l-1.06-1.06z' +
    'M19.42 5.99c.39-.39.39-1.03 0-1.41-.39-.39-1.03-.39-1.41 0l-1.06 1.06' +
    'c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06z' +
    'M7.05 18.36c.39-.39.39-1.03 0-1.41-.39-.39-1.03-.39-1.41 0l-1.06 1.06' +
    'c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06z');
  TSvgIconRegistry.Add('theme-dark',
    'M12 3c-4.97 0-9 4.03-9 9s4.03 9 9 9 9-4.03 9-9c0-.46-.04-.92-.1-1.36' +
    '-.98 1.37-2.58 2.26-4.4 2.26-2.98 0-5.4-2.42-5.4-5.4 0-1.81.89-3.42' +
    ' 2.26-4.4C12.92 3.04 12.46 3 12 3z');

  { 윈도우 컨트롤 }
  TSvgIconRegistry.Add('window-close',
    'M6 6l12 12 M18 6L6 18', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('window-minimize',
    'M6 19h12v2H6z');
  // 주의: 창 단추 넷은 <같은 12단위 폭>을 쓴다 — 하나만 크게 그리면 캡션바에서
  //   그 단추만 떠 보이고, 최대화↔복원으로 바뀔 때 크기가 출렁인다.
  TSvgIconRegistry.Add('window-maximize',
    'M6 6h12v12H6z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('window-restore',
    'M9 6h9v9 M6 9h9v9H6z', 24, 24, SVG_ICON_STROKE);
  // 지도·좌표
  TSvgIconRegistry.Add('crosshair',
    'M12 3v4 M12 17v4 M3 12h4 M17 12h4 M12 8a4 4 0 1 1 0 8 4 4 0 0 1 0-8z', 24, 24, SVG_ICON_STROKE);
  { 주의: <b>압정</b>이지 지도 표식이 아니다 — 「고정」의 아이콘으로 map-pin 을 쓰면 위치를 뜻하는
    물방울이 나온다. 머리·목·챙·바늘의 옆모습이고, <c>TD2DCanvas.DrawPin</c> 이 그리는
    실루엣과 <b>같은 비율</b>이다(탭에 그린 것과 메뉴에 뜨는 것이 달라 보이면 안 된다). }
  TSvgIconRegistry.Add('pin',
    'M5 2 h14 v3 h-3 v8 h5 v3 h-8 l-1 6 l-1 -6 h-8 v-3 h5 v-8 h-3 z', 24, 24, SVG_ICON_STROKE);
  { 「다른 탭 닫기」 — 남는 탭 하나를 <b>가운데</b>에 두고 양옆을 ×로 지운다.
    주의: 가운데에 두는 것이 핵심이다. 한쪽에 몰면 아래의 tab-close-right 와 구분되지 않는다. }
  { 「오른쪽 탭 닫기」 — 남는 탭은 <b>왼쪽 끝</b>, 그 오른쪽을 큰 ×로 지운다. }

  // 모서리 화살표는 <전체화면·맞춤>의 모티프다. 창 최대화와 뜻이 달라 따로 둔다.
  TSvgIconRegistry.Add('expand',
    'M4 9V4h5 M20 9V4h-5 M4 15v5h5 M20 15v5h-5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('collapse',
    'M9 4v5H4 M15 4v5h5 M9 20v-5H4 M15 20v-5h5', 24, 24, SVG_ICON_STROKE);

  { 추가 }
  { 트리를 모두 접기 / 모두 펼치기 — 겹꺾쇠.

    주의: <c>collapse</c>·<c>expand</c>(네 귀퉁이 화살표)와 <b>다른 일</b>이다. 그 둘은 「판을 넓히고
    좁힌다」는 뜻이라 트리의 가지를 접는 자리에 쓰면 무엇이 일어날지 읽히지 않는다.
    겹꺾쇠는 탐색기·파일 목록이 오래 써 온 모양이다. }
  { 주의: <b>박스 한가운데에 놓는다</b>. 24 박스의 가운데는 12 이므로 꺾쇠 둘을
    5~19 로 잡아 위아래 여백을 같게 한다(가로는 6~18 로 이미 가운데다). 2px 만 치우쳐도 보인다. }
  TSvgIconRegistry.Add('collapse-all',
    'M6 11l6-6 6 6 M6 19l6-6 6 6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('expand-all',
    'M6 5l6 6 6-6 M6 13l6 6 6-6', 24, 24, SVG_ICON_STROKE);

  TSvgIconRegistry.Add('add',
    'M12 5v14 M5 12h14', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('trash',
    'M4 7h16 M9 7V4h6v3 M6 7l1 13h10l1-13 M10 11v5 M14 11v5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('eraser',
    { a slanted eraser with its sleeve, on the line it rubs }
    'M8 20l-4.5-4.5a1.5 1.5 0 0 1 0-2.1L13 4a1.5 1.5 0 0 1 2.1 0L20 8.9a1.5 1.5 0 0 1 0 2.1L11 20' +
    ' M8.5 8.5l7 7 M5 20h16', 24, 24, SVG_ICON_STROKE);
  { 주의: <b>채움이 아니라 선으로 그린다</b>. <b>채운 덩어리와 가는 윤곽선이 한 줄에 섞이면</b>
    굵기가 달라 보인다 — 채움판은 같은 크기라도 훨씬 무겁게 보인다.
    주의: 목록 위·아래 이동 단추라는 뜻은 <b>자루가 있는 화살표</b>가 삼각형보다 잘 전한다. }
  { 다른 이름으로 저장 — 플로피 + 오른쪽 아래 별표(새 이름). 별표는 <b>선</b>이라
    같은 굵기로 그려진다(채움으로 그리면 별이 덩어리로 뭉친다). }
  TSvgIconRegistry.Add('file-saveas',
    'M4 4h11l3 3v7 M4 4v16h8 M8 4v4h6V4 M17 15v6 M14 18h6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('comment',
    'M20 2H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h14l4 4V4c0-1.1-.9-2-2-2zM4 4h16v12.17L18.83 14H4V4z' +
    'M6 8h12v2H6V8z');
  TSvgIconRegistry.Add('columns',
    'M3 3h8v18H3V3zm2 2v14h4V5H5zM13 3h8v18h-8V3zm2 2v14h4V5h-4z');
  TSvgIconRegistry.Add('book',
    'M5 4a1 1 0 0 1 1-1h13v18H6a1 1 0 0 1-1-1z M9 3v7l2.5-1.5L14 10V3', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('globe',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M4 12c0-1.95.7-3.74 1.87-5.18C7.1 8.58 9.36 10 12 10s4.9-1.42 6.13-3.18' +
    'A7.96 7.96 0 0120 12c0 4.42-3.58 8-8 8s-8-3.58-8-8z');
  TSvgIconRegistry.Add('markdown',
    'M2 4h20v16H2V4zm2 2v12h16V6H4z' +
    'M7 15V9h2l2 2.5L13 9h2v6h-2v-3.5l-2 2.5-2-2.5V15H7z');
  TSvgIconRegistry.Add('diff',
    'M9 3H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h4V3zM5 5h2v14H5V5z' +
    'M15 3h4c1.1 0 2 .9 2 2v14c0 1.1-.9 2-2 2h-4V3zm2 2v14h2V5h-2z' +
    'M11 8h2v2h-2V8zm0 4h2v2h-2v-2zm0 4h2v2h-2v-2z');
  TSvgIconRegistry.Add('chart',
    'M5 20h14v2H5v-2zM5 9h3v9H5V9zm5-5h3v14h-3V4zm5 7h3v7h-3v-7z');
  TSvgIconRegistry.Add('chart-plotly',
    'M3 3h2v18H3V3zm16 16H5v2h16v-2h-2zM8 17l4-4 3 3 5-6 1.5 1.5L15 18l-3-3-4 4z' +
    'M9 8a2 2 0 110 4 2 2 0 010-4zm6-3a2 2 0 110 4 2 2 0 010-4z');
  { 보고서 — 파일 + 가로 선 + 작은 차트 막대 }
  TSvgIconRegistry.Add('report',
    'M14 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V8l-6-6z' +
    'M6 4h7v5h5v11H6V4z' +
    'M8 11h8v1H8v-1z' +
    'M8 14h2v4H8v-4z' +
    'M11 13h2v5h-2v-5z' +
    'M14 12h2v6h-2v-6z');
  TSvgIconRegistry.Add('about',
    'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18 M12 8h.01 M11 12h1v5h1', 24, 24, SVG_ICON_STROKE);
  { 주의: <b>물음표는 <c>about</c>(ⓘ)와 다른 뜻</b>이다 — 「이게 무엇인가」가 아니라
    「어떻게 하는가」다. 도움말 링크 앞에 ⓘ 를 두면 <b>정보 탭</b>으로 가는 것처럼 읽힌다.
    주의: 같은 원 안에 그려 <c>about</c> 와 <b>한 벌</b>로 보이게 한다(지름·선 굵기 동일). }
  TSvgIconRegistry.Add('help',
    'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18' +
    ' M9.1 9a3 3 0 0 1 5.8 1c0 2-3 2.5-3 4.5' +
    ' M12 17h.01', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('close',
    'M6 6l12 12 M18 6L6 18', 24, 24, SVG_ICON_STROKE);
  // 주의: 선으로 그린다. 위 arrow-up/down 과 같은 이유다.
  TSvgIconRegistry.Add('refresh',
    'M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8 M21 3v5h-5' +
    ' M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16 M3 21v-5h5',
    24, 24, SVG_ICON_STROKE);
  { 주의: <b>톱니를 성기게 그린다</b>. 12각 다각형으로
    둘레를 두르면 꼭짓점 간격이 1.5단위 남짓이라, 선 굵기 1.25 에서 이웃한 톱니가 <b>서로
    붙어 덩어리</b>가 된다.
    주의: <b>둘레를 잇지 않고 톱니 8개를 따로 긋는다</b> — 조각 사이가 2.4단위 이상 떨어져
    24px 에서도 갈라져 보인다. 톱니바퀴는 「둥근 몸통 + 방사형 돌기」로 읽히므로 둘레선이
    없어도 뜻이 살아 있다. }
  TSvgIconRegistry.Add('settings',
    'M12 9.2a2.8 2.8 0 1 0 0 5.6 2.8 2.8 0 0 0 0-5.6 '
    + 'M12 4v2.4 M12 17.6V20 M20 12h-2.4 M6.4 12H4 '
    + 'M17.7 6.3l-1.7 1.7 M8 16l-1.7 1.7 M17.7 17.7L16 16 M8 8L6.3 6.3',
    24, 24, SVG_ICON_STROKE);

  { 결과 패널 }
  TSvgIconRegistry.Add('select-all',
    'M3 5h2V3c-1.1 0-2 .9-2 2zm0 8h2v-2H3v2zm4 8h2v-2H7v2zM3 9h2V7H3v2zm10-6h-2v2h2V3zm6 0v2h2c0-1.1-.9-2-2-2z' +
    'M5 21v-2H3c0 1.1.9 2 2 2zm-2-4h2v-2H3v2zM9 3H7v2h2V3zm2 18h2v-2h-2v2zm8-8h2v-2h-2v2zm0 8c1.1 0 2-.9 2-2h-2v2z' +
    'M19 9h2V7h-2v2zm0 8h2v-2h-2v2zm-4 4h2v-2h-2v2zM13 3h-2v2h2V3zm-2 8h10V3H11v8zm2-6h6v4h-6V5z');
  TSvgIconRegistry.Add('export',
    'M12 3v12 M8 7l4-4 4 4 M4 15v6h16v-6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('erd',
    'M4 4h6v4H4V4zm10 0h6v4h-6V4zM4 16h6v4H4v-4zm10 0h6v4h-6v-4zM10 6h4v2h-4V6zm0 12h4v2h-4v-2zM7 8v8H5V8h2zm12 0v8h-2V8h2z');
  { 트리 — 뿌리 하나에서 가지 둘이 갈라져 자식 둘에 닿는다.
    주의: <c>list-bullet</c> 과 짝을 이룬다(트리로 보기 / 목록으로 보기) — 그래서 <b>들여쓴 줄</b>이
    아니라 <b>갈라짐</b>을 그린다. 계단만 그리면 작은 크기에서 목록 아이콘과 구별되지 않는다.
    주의: <b>선으로 그린다</b>(<c>SVG_ICON_STROKE</c>) — 채우면 16px 에서 <b>까만 덩어리</b>가
    되어 옆의 가는 선 아이콘들(폴더·목록·새로 고침) 사이에서 혼자 튄다. }
  TSvgIconRegistry.Add('tree',
    'M4 4h6v4H4z M7 8v11 M7 12h4 M7 18h4 M11 10h9v4h-9z M11 16h9v4h-9z',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('header-toggle',
    'M3 3h18v18H3V3zm2 2v4h14V5H5zm0 6v8h14v-8H5z');
  TSvgIconRegistry.Add('footer-toggle',
    'M3 3h18v18H3V3zm2 2v8h14V5H5zm0 10v4h14v-4H5z');
  TSvgIconRegistry.Add('chevron-up',
    'M12 8l-6 6 1.41 1.41L12 10.83l4.59 4.58L18 14z');
  TSvgIconRegistry.Add('chevron-down',
    'M16.59 8.59L12 13.17 7.41 8.59 6 10l6 6 6-6z');
  { 툴바가 넘칠 때 나머지를 펼치는 단추(⋯) — Material 의 more_horiz. }
  TSvgIconRegistry.Add('more-horizontal',
    'M6 10c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm12 0c-1.1 0-2 .9-2 2s.9 2 2 2 ' +
    '2-.9 2-2-.9-2-2-2zm-6 0c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z');
  TSvgIconRegistry.Add('chevron-left',
    'M15.41 7.41L14 6l-6 6 6 6 1.41-1.41L10.83 12z');
  TSvgIconRegistry.Add('chevron-right',
    'M10 6L8.59 7.41 13.17 12l-4.58 4.59L10 18l6-6z');

  { DB/쿼리 관련 }
  TSvgIconRegistry.Add('database',
    'M12 4c4 0 8 1.2 8 3s-4 3-8 3-8-1.2-8-3 4-3 8-3z M4 7v10c0 1.8 4 3 8 3s8-1.2 8-3V7 M4 12c0 1.8 4 3 8 3s8-1.2 8-3', 24, 24, SVG_ICON_STROKE);
  { SQLite 로고 — 새의 깃털 심볼 (간략화) }
  TSvgIconRegistry.Add('sqlite',
    'M19.2 3.6c-1.2-.8-2.8-.4-4.2.8-1.8 1.6-3.6 4.4-4.8 7.2' +
    'C9 14.4 8.2 17 8 18.8c-.2 1.6.2 2.6.8 3 .4.2.8.2 1.2.2' +
    ' 1.2 0 2.8-1 4.2-2.8 1.6-2 3-5 3.8-8.2.8-2.8.8-5.2.2-6.6' +
    '-.2-.4-.4-.6-.6-.8z' +
    'M6 16c-.4-1.2-1.6-2-3-2-.4 0-.6 0-1 .2.4 1.4 1.2 2.6 2.4 3.4.4-.4.8-1 1.2-1.6z', 24);
  { MySQL 돌고래 심볼 (간략화) }
  TSvgIconRegistry.Add('mysql',
    'M16.5 2.5c-1.5 0-2.8.6-3.8 1.8C11.8 5.5 11 7.2 11 9c0 .6.1 1.2.2 1.8' +
    'L5.5 16.5c-.3.3-.5.7-.5 1.1 0 .8.7 1.5 1.5 1.5.4 0 .8-.2 1.1-.5' +
    'l5.7-5.7c.6.2 1.2.2 1.8.2 1.8 0 3.5-.8 4.6-1.9 1.2-1.1 1.8-2.4 1.8-3.8' +
    ' 0-1-.3-1.8-.8-2.5l-2 2c-.3.3-.7.5-1.1.5-.8 0-1.5-.7-1.5-1.5 0-.4.2-.8.5-1.1' +
    'l2-2c-.7-.5-1.5-.8-2.5-.8z', 24);
  { MariaDB 심볼 (간략화) }
  TSvgIconRegistry.Add('mariadb',
    'M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10 10-4.5 10-10S17.5 2 12 2z' +
    'M12 4c2.2 0 4.2.9 5.7 2.3-1 .7-2.2 1.2-3.5 1.5-.8-1-2-1.5-3.2-1.5' +
    '-1.5 0-2.8.8-3.5 2C6 8 5 7.2 4.3 6.3 5.8 4.9 7.8 4 10 4h2z' +
    'M8 12c0-2.2 1.8-4 4-4s4 1.8 4 4-1.8 4-4 4-4-1.8-4-4z', 24);
  { PostgreSQL 코끼리 심볼 (간략화) }
  TSvgIconRegistry.Add('postgresql',
    'M17.2 3.2C15.8 2.4 14.2 2 12.5 2 9.5 2 7 3.5 5.5 5.8c-1 1.5-1.5 3.2-1.5 5' +
    ' 0 2.5.8 4.8 2 6.5l-.8 3.7h2.5l.5-2.5c.8.2 1.5.3 2.3.3.5 0 1-.1 1.5-.1' +
    'l.5 2.3h2.5l-.8-3.5c1.8-1.5 3-3.8 3-6.5 0-1-.2-2-.5-2.8' +
    ' 1-.5 1.8-1.5 2-2.8.2-1.5-.5-2.7-1.5-3.2z' +
    'M12.5 16c-1 0-1.8-.2-2.5-.5.5-1.5.8-3 .8-4.5 0-1.5-.3-3-.8-4' +
    ' 1-.5 2.2-.8 3.5-.5 1 .3 2 .8 2.8 1.5-.2 1-.3 2-.3 3 0 2 .5 3.8 1.5 5' +
    '-.8.3-1.5.5-2.5.5z' +
    'M10 9.5c-.5 0-1 .5-1 1s.5 1 1 1 1-.5 1-1-.5-1-1-1z', 24);
  { MSSQL / SQL Server 심볼 (간략화) }
  TSvgIconRegistry.Add('mssql',
    'M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10 10-4.5 10-10S17.5 2 12 2z' +
    'M17 14.5c0 1.4-2.2 2.5-5 2.5s-5-1.1-5-2.5V9.5c0-1.4 2.2-2.5 5-2.5s5 1.1 5 2.5v5z' +
    'M12 8c-2.2 0-4 .7-4 1.5S9.8 11 12 11s4-.7 4-1.5S14.2 8 12 8z' +
    'M8 12c0 .8 1.8 1.5 4 1.5s4-.7 4-1.5' +
    'M8 14.5c0 .8 1.8 1.5 4 1.5s4-.7 4-1.5', 24);
  TSvgIconRegistry.Add('table',
    'M3 3h18v18H3V3zm2 2v4h6V5H5zm8 0v4h6V5h-6zM5 11v4h6v-4H5zm8 0v4h6v-4h-4zm-8 6v4h6v-4H5zm8 0v4h6v-4h-6z');

  { 표 행·열 조작 — 왼쪽에 표, 오른쪽에 무엇을 하는지(↑↓←→✕).

    주의: <b>행 판과 열 판은 줄 방향으로만 구별된다</b>(행 판은 가로줄 셋, 열 판은 세로줄 셋).
    Word·LibreOffice 가 쓰는 관례를 따른 것이고, 24px 에서 그 이상을 그려 넣으면 뭉갠다 —
    「행 삭제」와 「열 삭제」는 그림이 거의 같으므로 <b>힌트가 반드시 있어야</b> 한다.
    주의: 채움이 아니라 <b>선</b>으로 그린다(SVG_ICON_STROKE). 채움으로 표를 그리면
    'field-checkbox' 처럼 안쪽 사각이 구멍이 되지 않아 까만 네모가 된다 — 같은 방향으로
    그린 부경로는 nonzero 규칙에서 구멍을 뚫지 않는다. }

  TSvgIconRegistry.Add('format',
    'M3 21h18v-2H3v2zm0-4h18v-2H3v2zm0-4h18v-2H3v2zm0-4h18V7H3v2zm0-6v2h18V3H3z');

  { 메뉴 }
  TSvgIconRegistry.Add('menu',
    'M3 18h18v-2H3v2zm0-5h18v-2H3v2zm0-7v2h18V6H3z');

  { 북마크 (깃발) }
  { 태그(라벨) — 모서리가 잘린 사각 + 구멍 }
  TSvgIconRegistry.Add('tag',
    'M3 3h8l10 10-8 8L3 11z M7.5 7.5h.01', 24, 24, SVG_ICON_STROKE);


  { 북마크 슬롯 열 — <b>네모 박스</b> 안에 번호를 파낸다. 까닭과 마디
    규칙은 <see cref="BookmarkDigitPath"/> 에.
    주의: <b>깃발이 아닌 까닭</b>: 깃발은 아래로 갈수록 좁아져 숫자가 들어갈 자리가 모자란다.
    주의: 이름은 여전히 <c>bookmark-0</c>~<c>-9</c> 다 — 모양은 박스지만 <b>쓰이는 자리</b>가
    북마크 슬롯이고, 앱의 슬롯 라벨(1…9, 0)과 글자가 같아야 어긋날 자리가 없다. }

  { 메시지 다이얼로그 아이콘 }
  TSvgIconRegistry.Add('msg-info',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M13 17h-2v-6h2v6zm0-8h-2V7h2v2z');
  TSvgIconRegistry.Add('msg-warning',
    'M1 21h22L12 2 1 21zm12-3h-2v-2h2v2zm0-4h-2v-4h2v4z');
  TSvgIconRegistry.Add('msg-error',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M13 17h-2v-2h2v2zm0-4h-2V7h2v6z');
  TSvgIconRegistry.Add('msg-confirm',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M13 19h-2v-2h2v2zm0-4h-2c0-3.25 3-3 3-5 0-1.1-.9-2-2-2s-2 .9-2 2H8c0-2.21 1.79-4 4-4s4 1.79 4 4c0 2.5-3 2.75-3 5z');

  { 방패 — TaskDialog 의 보안/권한 상승 아이콘(TD_SHIELD_ICON) 대응 }
  TSvgIconRegistry.Add('shield',
    'M12 1L3 5v6c0 5.55 3.84 10.74 9 12 5.16-1.26 9-6.45 9-12V5l-9-4z' +
    'M12 11.99h7c-.53 4.12-3.28 7.79-7 8.94V12H5V6.3l7-3.11v8.8z');

  { 추가 아이콘 }
  TSvgIconRegistry.Add('replace',
    'M11 6c1.38 0 2.63.56 3.54 1.46L12 10h6V4l-2.05 2.05A6.976 6.976 0 0012 4c-3.53 0-6.43 2.61-6.92 6H7.1A5.002 5.002 0 0112 6z' +
    'M12 18c-1.38 0-2.63-.56-3.54-1.46L11 14H5v6l2.05-2.05A6.976 6.976 0 0012 20c3.53 0 6.43-2.61 6.92-6H16.9A5.002 5.002 0 0112 18z');
  { 모두 바꾸기 — 바꾸기 글리프에 줄 셋을 겹쳐 「여러 군데」를 말한다.
    주의: <c>replace</c> 와 <b>같은 아이콘을 쓰면 안 된다</b>: 찾기 도구모음에서 두 단추가 나란히
    서므로, 같은 그림이면 캡션을 읽기 전에는 갈라지지 않는다. }
  TSvgIconRegistry.Add('replace-all',
    'M11 4c1.38 0 2.63.56 3.54 1.46L12 8h6V2l-2.05 2.05A6.976 6.976 0 0012 2c-3.53 0-6.43 2.61-6.92 6H7.1A5.002 5.002 0 0112 4z' +
    'M12 14c-1.38 0-2.63-.56-3.54-1.46L11 10H5v6l2.05-2.05A6.976 6.976 0 0012 16c3.53 0 6.43-2.61 6.92-6H16.9A5.002 5.002 0 0112 14z' +
    'M4 19h16v2H4z');
  TSvgIconRegistry.Add('terminal',
    'M20 4H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V6c0-1.1-.9-2-2-2z' +
    'M7.5 16.5L6 15l3-3-3-3 1.5-1.5L12 12z' +
    'M13 14h5v2h-5z');
  TSvgIconRegistry.Add('history',
    'M13 3a9 9 0 00-9 9H1l3.89 3.89.07.14L9 12H6c0-3.87 3.13-7 7-7s7 3.13 7 7-3.13 7-7 7c-1.93 0-3.68-.79-4.94-2.06l-1.42 1.42A8.954 8.954 0 0013 21a9 9 0 000-18z' +
    'M12 8v5l4.28 2.54.72-1.21-3.5-2.08V8H12z');
  TSvgIconRegistry.Add('view',
    'M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5z' +
    'M12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5z' +
    'M12 9c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z');
  TSvgIconRegistry.Add('trigger',
    'M7 2v11h3v9l7-12h-4l4-8z');
  TSvgIconRegistry.Add('index',
    'M4 7h1.5 M4 12h1.5 M4 17h1.5 M9 7h11 M9 12h11 M9 17h11', 24, 24, SVG_ICON_STROKE);
  { 함수 — Material 'functions' (Σ 합산 기호 형상). 컴퓨팅된 값을 반환하는 호출 단위. }
  TSvgIconRegistry.Add('function',
    'M18 4H6v2l6.5 6L6 18v2h12v-3h-7l5-5-5-5h7V4z');
  { 프로시저 — Material 'code' ( </> 형상). 실행 가능한 저장 명령. }
  { 시퀀스 — Material 'format_list_numbered' (1. 2. 3. 형상). 자동 증가 카운터. }
  TSvgIconRegistry.Add('key',
    'M9 15a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M13 11h8 M18 11v3 M21 11v3', 24, 24, SVG_ICON_STROKE);
  { 자판 — 글쇠 배치(키맵)를 가리킨다. 주의: <c>key</c>(열쇠)와 <b>뜻이 다르다</b>: 그쪽은
    잠금·비밀번호 자리라, 단축키 표시에 쓰면 보안 설정으로 읽힌다. }
  TSvgIconRegistry.Add('keyboard',
    'M2 6h20v12H2z M6 10h.01 M10 10h.01 M14 10h.01 M18 10h.01 M7 14h10', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('info',
    'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18 M12 8h.01 M11 12h1v5h1', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('message',
    'M4 5h16v11H8l-4 4V5z M8 9h8 M8 12h5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('update',
    'M21 10.12h-6.78l2.74-2.82c-2.73-2.7-7.15-2.8-9.88-.1-2.73 2.71-2.73 7.08 0 9.79s7.15 2.71 9.88 0A6.884 6.884 0 0019 12.53h2c0 2.59-1.08 5.17-3.07 7.11-3.98 3.88-10.43 3.88-14.42 0-3.98-3.88-3.98-10.34 0-14.22 3.98-3.87 10.43-3.87 14.42 0l2.85-2.92V10.12z');
  TSvgIconRegistry.Add('check',
    'M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41L9 16.17z');
  { 사람 여럿 — "주인별로 나눠 본다"는 뜻(스케줄러 리소스 뷰). 기존 'group' 은 도형
    그룹 아이콘이라 사람과는 무관하다. }
  { 주의: <b>등록이 없는 이름은 그 자리를 통째로 비운다</b> — 컴파일도 게이트도 통과하므로
    눈에 띄지 않는다. 갤러리의 빵부스러기·내비게이션·탭·마법사가 <c>'home'</c>·<c>'user'</c>
    를 적는다. <c>users</c>(여럿)와 <c>user</c>(한 사람)는 따로다. 빠진 이름은
    <c>tools/icon-scan.py</c> 가 찾는다. }
  { 탭 컨텍스트 메뉴 — <c>TPageControl</c> 이 <b>직접 그린다</b>. 카탈로그로
    내리지 않는다: 라이브러리가 그리는 것은 앱이 고를 수 없다. }
  TSvgIconRegistry.Add('close-all',
    'M8 8l8 8 M16 8l-8 8 M3 4v16 M21 4v16', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('tab-close-others',
    'M9 7h6v10H9z M2 9.5l5 5 M7 9.5l-5 5 M17 9.5l5 5 M22 9.5l-5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('tab-close-right',
    'M3 7h6v10H3z M13 8.5l7 7 M20 8.5l-7 7', 24, 24, SVG_ICON_STROKE);
  { 주의: <b>앱이 쓰는 그림들</b>. 저장소 안에서는 아무도 안 쓰는 것처럼 보이지만
    <c>PROJECTS</c> 의 앱들이 쓴다 — 옵트인 카탈로그로 내리지 않는다.
    주의: <b>라이브러리의 아이콘은 라이브러리 밖에서 쓰인다</b> — 사용을 재려면 앱까지
      봐야 한다. <c>tools/icon-scan.py</c> 가 그렇게 한다. }
  TSvgIconRegistry.Add('align-justify',
    'M3 21h18v-2H3v2zm0-4h18v-2H3v2zm0-4h18v-2H3v2zm0-4h18V7H3v2zm0-6v2h18V3H3z');
  { 주의: <b>글 정렬은 다섯이 한 식구다</b> — <c>text-align-left</c>/<c>-center</c>/<c>-right</c>
    (아래쪽에 이미 있다) + <c>align-justify</c> + 이 <c>align-distribute</c>. 같은
    y(3·7·11·15·19), 같은 굵기(2), 같은 폭(3..21)이고 짧은 줄이 어디 붙는지로만 갈린다.
    주의: <c>align-left</c>/<c>-right</c>/<c>-center-h</c> 와 <b>섞어 쓰지 말 것</b> — 그쪽은
      <b>개체</b> 정렬(레일+막대)이라 결이 다르다. 툴바에 섞이면 다섯 단추가 두 집안으로
      보인다. 글 정렬에는 text-align-* 를 쓴다. }
  TSvgIconRegistry.Add('align-distribute',
    'M3 3h1v18H3z M20 3h1v18h-1z M6 5h12v2H6z M6 9h12v2H6z M6 13h12v2H6z M6 17h12v2H6z');
  TSvgIconRegistry.Add('indent-increase',
    'M3 3h18v2H3z M11 7h10v2H11z M11 11h10v2H11z M11 15h10v2H11z M3 19h18v2H3z M3 8l5 4-5 4V8z');
  TSvgIconRegistry.Add('indent-decrease',
    'M3 3h18v2H3z M11 7h10v2H11z M11 11h10v2H11z M11 15h10v2H11z M3 19h18v2H3z M8 8l-5 4 5 4V8z');
  { 맞쪽(대칭) 여백 — 펼침면 두 장의 <b>안쪽</b> 여백이 서로 마주보며 넓다.
    주의: 속을 비우는 조각은 바깥과 <b>반대 방향</b>으로 돈다(border-outer 와 같은 방식).
    주의: <b>페이지를 넓게 잡았다</b> — 좁게 그리면 16px 툴바에서 속이 1px 도 안 남아
      <b>검은 막대 두 개</b>로 보인다. 구멍이 있는 글리프는 <b>가장 작은 크기에서</b>
      재야 한다(96px 로는 멀쩡해 보인다). }
  TSvgIconRegistry.Add('page-margins-mirror',
    'M1 3h10v18H1V3zm1 2v14h5V5z M13 3h10v18H13V3zm4 2v14h5V5z');
  TSvgIconRegistry.Add('border-outer',
    'M4 4h16v16H4V4zm3 3v10h10V7H7z');
  TSvgIconRegistry.Add('border-style',
    'M3 5h18v2H3V5z M3 11h4v2H3v-2z M9 11h4v2H9v-2z M15 11h4v2h-4v-2z'
    + 'M3 17h2v2H3v-2z M8 17h2v2H8v-2z M13 17h2v2h-2v-2z M18 17h2v2h-2v-2z');
  TSvgIconRegistry.Add('center-horizontal',
    'M11.25 2h1.5v20h-1.5z M7 9h10v6H7z');
  TSvgIconRegistry.Add('center-vertical',
    'M2 11.25h20v1.5H2z M9 7h6v10H9z');
  TSvgIconRegistry.Add('chart-outline',
    'M4 20h16 M7 20v-7 M12 20V6 M17 20v-10', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('check-outline',
    'M4 12.5l5 5L20 6.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('code-block-outline',
    'M4 5h16v14H4z M10.5 10l-2 2 2 2 M13.5 10l2 2-2 2', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('code-outline',
    'M9 7l-5 5 5 5 M15 7l5 5-5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-label',
    'M3 6h14l4 6-4 6H3z M6 9l3 3-3 3 M11 9l3 3-3 3', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-memo',
    'M3 5h18v2H3V5z M3 9h18v2H3V9z M3 13h18v2H3v-2z M3 17h12v2H3v-2z');
  TSvgIconRegistry.Add('field-radio',
    'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16z M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-section',
    'M3 11h18v2H3v-2z M3 7h6v2H3V7z');
  TSvgIconRegistry.Add('field-select',
    'M3 7h18v10H3z M14 11l2.5 2.5L19 11', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('fill-color-pick',
    'M16.56 8.94L7.62 0 6.21 1.41l2.38 2.38-5.15 5.15c-.59.59-.59 1.54 0 2.12l5.5 5.5'
    + 'c.29.29.68.44 1.06.44s.77-.15 1.06-.44l5.5-5.5c.59-.58.59-1.53 0-2.12z'
    + 'M5.21 10L10 5.21 14.79 10H5.21z M18.4 17h1.4v5.6h-1.4z M16.6 18.4h5.6v1.4h-5.6z');
  TSvgIconRegistry.Add('gender-female',
    'M12 3a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11 M12 14v7 M9 18h6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('gender-male',
    'M10 14a5 5 0 1 0 0-10 5 5 0 0 0 0 10 M14 10l6-6 M15 4h5v5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('globe-outline',
    'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18 M3 12h18' +
    ' M12 3c2.5 2.4 3.8 5.4 3.8 9s-1.3 6.6-3.8 9c-2.5-2.4-3.8-5.4-3.8-9s1.3-6.6 3.8-9',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('goto-line',
    'M5 4v2h14V4H5zm0 14h14v2H5v-2zM11 11H5v2h6v3l4-4-4-4v3z');
  TSvgIconRegistry.Add('hand',
    'M9 11V5.5a1.5 1.5 0 0 1 3 0V11 M12 11V4.5a1.5 1.5 0 0 1 3 0V11 '
    + 'M15 11V6.5a1.5 1.5 0 0 1 3 0V15a6 6 0 0 1-6 6h-1a6 6 0 0 1-5.2-3L4 14.5'
    + 'a1.5 1.5 0 0 1 2.4-1.8L9 15V11z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('heading-1',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M17 9h2v8h-2v-6h-2V9.6L17 9z');
  TSvgIconRegistry.Add('heading-2',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M15 11c0-1.1.9-2 2-2h1c1.1 0 2 .9 2 2 0 .6-.3 1.1-.7 1.5L16.8 15H20v2h-5v-1.6l3-2.9'
    + 'c.2-.2.3-.4.3-.6 0-.3-.2-.5-.5-.5h-.6c-.3 0-.5.2-.5.5H15z');
  TSvgIconRegistry.Add('heading-3',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M15 10.5c0-.8.7-1.5 1.5-1.5h2c.8 0 1.5.7 1.5 1.5 0 .6-.3 1.1-.8 1.4.5.3.8.8.8 1.4v.7'
    + 'c0 .8-.7 1.5-1.5 1.5h-2c-.8 0-1.5-.7-1.5-1.5h1.7c0 .2.1.3.3.3h1.4c.2 0 .3-.1.3-.3v-.5'
    + 'c0-.2-.1-.3-.3-.3H16v-1.4h1.4c.2 0 .3-.1.3-.3v-.4c0-.2-.1-.3-.3-.3H16c-.2 0-.3.1-.3.3H15z');
  TSvgIconRegistry.Add('heading-4',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M18.4 9h1.6v5H21v1.6h-1v1.4h-1.6v-1.4H15v-1.5L18.4 9z'
    + 'M18.4 11.6L16.8 14h1.6v-2.4z');
  TSvgIconRegistry.Add('heading-5',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M15.2 9H20v1.6h-3.3v1.3h1.6c1.1 0 2 .9 2 2v.6c0 1.1-.9 2-2 2h-1.5c-1 0-1.8-.7-2-1.6'
    + 'h1.7c.1.1.2.2.3.2h1.5c.2 0 .4-.2.4-.4v-.6c0-.2-.2-.4-.4-.4h-3.1V9z');
  TSvgIconRegistry.Add('heading-6',
    'M3 5h2v5h5V5h2v12h-2v-5H5v5H3V5z'
    + 'M17.3 9h1.9l-1.4 2.2h.5c1.1 0 2 .9 2 2v1.3c0 1.1-.9 2-2 2h-1.5c-1.1 0-2-.9-2-2v-2.1'
    + 'c0-.4.1-.8.3-1.1L17.3 9z'
    + 'M16.4 13.2v1.3c0 .2.2.4.4.4h1.5c.2 0 .4-.2.4-.4v-1.3c0-.2-.2-.4-.4-.4h-1.5'
    + 'c-.2 0-.4.2-.4.4z');
  TSvgIconRegistry.Add('horizontal-rule-outline',
    'M4 6h14 M3 12h18 M4 18h11', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('intersect',
    'M3 3h12v12H3V3zm2 2v8h8V5H5z M9 9h12v12H9V9zm2 2v8h8v-8h-8z M9 9h6v6H9z');
  TSvgIconRegistry.Add('link-outline',
    'M10 13a4 4 0 0 0 5.66 0l3-3a4 4 0 0 0-5.66-5.66l-1.5 1.5' +
    ' M14 11a4 4 0 0 0-5.66 0l-3 3a4 4 0 0 0 5.66 5.66l1.5-1.5',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('list-bullet-outline',
    'M9 6h11 M9 12h11 M9 18h11 M3.6 6h1.4 M3.6 12h1.4 M3.6 18h1.4',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('list-ordered',
    'M3 6h1V3H2v1h1v2zM2 9h2v.5H3v1h1v.5H2v1h3V8H2v1z'
    + 'M2 14h2v.6l-1.4 1.6V17h3v-1H3.6L5 14.4V13H2v1z'
    + 'M9 4h11v2H9V4zm0 6h11v2H9v-2zm0 6h11v2H9v-2z');
  TSvgIconRegistry.Add('list-ordered-outline',
    'M9 6h11 M9 12h11 M9 18h11' +
    ' M3.5 4.6l1-.8v4' +
    ' M3.4 10.8a1 1 0 0 1 1.9.3c0 .9-1.9 1.7-1.9 2.9h2' +
    ' M3.4 16.4h2l-1.2 1.4a1.1 1.1 0 1 1-.8 1.9',
    24, 24, SVG_ICON_STROKE);
  { 연산자 — 「±」 형상. SQL 레퍼런스 목록의 연산자 항목(+ · -> · || …). }
  TSvgIconRegistry.Add('operator',
    'M11 3h2v5h5v2h-5v5h-2v-5H6V8h5V3z M6 18h12v2H6z');
  TSvgIconRegistry.Add('play-all',
    'M4 18l8.5-6L4 6v12zM6 9l4.5 3L6 15V9zm7-3v12l8.5-6L13 6zm2 3l4.5 3-4.5 3V9z');
  TSvgIconRegistry.Add('plugin',
    'M20.5 11H19V7c0-1.1-.9-2-2-2h-4V3.5C13 2.12 11.88 1 10.5 1S8 2.12 8 3.5V5H4c-1.1 0-2 .9-2 2v3.8h1.5c1.52 0 2.75 1.23 2.75 2.75S5.02 16.3 3.5 16.3H2V20c0 1.1.9 2 2 2h3.8v-1.5c0-1.52 1.23-2.75 2.75-2.75s2.75 1.23 2.75 2.75V22H17c1.1 0 2-.9 2-2v-4h1.5c1.38 0 2.5-1.12 2.5-2.5S21.88 11 20.5 11z');
  TSvgIconRegistry.Add('procedure',
    'M9.4 16.6L4.8 12l4.6-4.6L8 6l-6 6 6 6 1.4-1.4z' +
    'M14.6 16.6l4.6-4.6-4.6-4.6L16 6l6 6-6 6-1.4-1.4z');
  TSvgIconRegistry.Add('python',
    'M4 4h6v2H4V4zm0 4h10v2H4V8zm0 4h8v2H4v-2zm0 4h10v2H4v-2z' +
    'M16 10l4 4-4 4v-3h-4v-2h4v-3z');
  TSvgIconRegistry.Add('quote-outline',
    'M4 5v14 M9 7h11 M9 12h11 M9 17h7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('replace-outline',
    'M4 7h11 M12 4l3 3-3 3 M20 17H9 M12 14l-3 3 3 3', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('select-all-outline',
    'M4 4h3 M10.5 4h3 M17 4h3 M20 7v3 M20 13.5v3 M20 20h-3 M13.5 20h-3 M7 20H4 M4 17v-3 M4 10.5v-3' +
    ' M8 8h8v8H8z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('sequence',
    'M7 13h14v-2H7v2zm0 6h14v-2H7v2zM7 5v2h14V5H7zM3 8h1.5V4H2v1h1v3zm-1 9h2.5v-1H3v-1h1.5v-1H2v3zm0-5h1.65L2 14.65V15h2.5v-1h-1l1.5-1.85V11H2v1z');
  TSvgIconRegistry.Add('sidebar-outline',
    'M3 5h18v14H3z M9 5v14', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('sidebar-right-outline',
    'M3 5h18v14H3z M15 5v14', 24, 24, SVG_ICON_STROKE);  { 표 — 바깥 틀 + 가로 두 줄 + 세로 두 줄 }
  TSvgIconRegistry.Add('space-vertical',
    'M3 2h18v3H3V2z M3 10.5h18v3H3v-3z M3 19h18v3H3v-3z');
  TSvgIconRegistry.Add('tab-next',
    'M4 12h14 M13 7l5 5-5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('tab-prev',
    'M20 12H6 M11 7l-5 5 5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-column-delete',
    'M2 5h13v14H2z M6.3 5v14 M10.7 5v14 M17.5 10l4.5 5 M22 10l-4.5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-column-left',
    'M2 5h13v14H2z M6.3 5v14 M10.7 5v14 M22 12.5h-5 M19.5 10L17 12.5l2.5 2.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-column-right',
    'M2 5h13v14H2z M6.3 5v14 M10.7 5v14 M17 12.5h5 M19.5 10l2.5 2.5-2.5 2.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-outline',
    'M3 5h18v14H3z M3 9.7h18 M3 14.3h18 M9 5v14 M15 5v14', 24, 24, SVG_ICON_STROKE);

  { 칸 병합 — 표 테두리 + 가운데 세로줄이 <b>끊긴</b> 자리에 좌우로 모으는 화살표.
    주의: 「합친다」는 <b>가운데 선이 사라지는</b> 것이라 그 선을 점선처럼 끊어 그린다. }
  TSvgIconRegistry.Add('table-merge',
    'M3 5h18v14H3z M3 10h18 M12 5v2 M12 17v2 M8 13.5l2-1.5-2-1.5 M16 13.5l-2-1.5 2-1.5',
    24, 24, SVG_ICON_STROKE);

  { 병합 해제 — 같은 표에 가운데 세로줄이 <b>이어져</b> 있고 화살표가 밖으로 갈라진다. }
  TSvgIconRegistry.Add('table-unmerge',
    'M3 5h18v14H3z M3 10h18 M12 5v14 M7 13.5l-2-1.5 2-1.5 M17 13.5l2-1.5-2-1.5',
    24, 24, SVG_ICON_STROKE);

  { 순서도 — 상자 둘과 그 둘을 잇는 꺾인 선(노드·연결). 표와 나란히 서는 자리라 같은 획 두께다. }
  TSvgIconRegistry.Add('flowchart',
    'M4 3h7v5H4z M13 16h7v5h-7z M7.5 8v4h9v4', 24, 24, SVG_ICON_STROKE);

  { 조각글 — 대괄호 사이의 글 두 줄. <b>저장해 둔 글 토막</b>을 끼운다는 뜻이다. }
  TSvgIconRegistry.Add('snippet',
    'M9 4H5v16h4 M15 4h4v16h-4 M9 10h6 M9 14h4', 24, 24, SVG_ICON_STROKE);

  { 조각그림 — 도형 셋(네모·동그라미·세모). 사진(<c>image</c>)과 <b>다른 것</b>임을 그림으로 가른다. }
  TSvgIconRegistry.Add('clipart',
    'M4 4h6v6H4z M17.5 4a3 3 0 1 0 0 6 3 3 0 0 0 0-6 M8 20l4-7 4 7z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-row-above',
    'M2 5h13v14H2z M2 9.7h13 M2 14.3h13 M19.5 17V8 M17 10.5L19.5 8l2.5 2.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-row-below',
    'M2 5h13v14H2z M2 9.7h13 M2 14.3h13 M19.5 8v9 M17 14.5l2.5 2.5 2.5-2.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('table-row-delete',
    'M2 5h13v14H2z M2 9.7h13 M2 14.3h13 M17.5 10l4.5 5 M22 10l-4.5 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('text-align-center',
    'M3 3h18v2H3V3zm3 4h12v2H6V7zm-3 4h18v2H3v-2zm3 4h12v2H6v-2zm-3 4h18v2H3v-2z');
  TSvgIconRegistry.Add('text-align-left',
    'M3 3h18v2H3V3zm0 4h12v2H3V7zm0 4h18v2H3v-2zm0 4h12v2H3v-2zm0 4h18v2H3v-2z');
  TSvgIconRegistry.Add('text-align-right',
    'M3 3h18v2H3V3zm6 4h12v2H9V7zm-6 4h18v2H3v-2zm6 4h12v2H9v-2zm-6 4h18v2H3v-2z');
  TSvgIconRegistry.Add('toggle-off',
    'M17 7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h10c2.76 0 5-2.24 5-5s-2.24-5-5-5z' +
    'M17 15H7c-1.66 0-3-1.34-3-3s1.34-3 3-3h10c1.66 0 3 1.34 3 3s-1.34 3-3 3z' +
    'M7 10a2 2 0 100 4 2 2 0 000-4z');
  TSvgIconRegistry.Add('toggle-on',
    'M17 7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h10c2.76 0 5-2.24 5-5s-2.24-5-5-5z' +
    'M17 15H7c-1.66 0-3-1.34-3-3s1.34-3 3-3h10c1.66 0 3 1.34 3 3s-1.34 3-3 3z' +
    'M17 10a2 2 0 100 4 2 2 0 000-4z');
  { 주의: <b>여기가 아이콘이 사는 <u>한 곳</u>이다</b>.
    「이 트리만 쓴다」·「아무도 안 쓴다」는 <b>저장소 안에서만</b> 재면 틀린다 —
    <c>PROJECTS</c> 의 앱들이 쓴다(새 문서 <c>file-new</c> 는 넷이 쓴다).
    주의: <b>라이브러리의 아이콘은 라이브러리 밖에서 쓰인다.</b> 쪼개려면 그 밖을 먼저
      센다 — <c>python tools/icon-scan.py --unused</c> 가 앱까지 본다. }
  TSvgIconRegistry.Add('arrow-down',
    'M12 5v14 M19 12l-7 7-7-7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('arrow-up',
    'M12 19V5 M5 12l7-7 7 7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('bookmark',
    'M6 2h12v16l-6-3-6 3V2z');
  TSvgIconRegistry.Add('border-all',
    'M4 4h16v16H4V4zm1.5 1.5v13h13V5.5H5.5z M11.25 4h1.5v16h-1.5z M4 11.25h16v1.5H4z');
  TSvgIconRegistry.Add('border-bottom',
    'M4 4h16v16H4V4zm1.5 1.5v13h13V5.5H5.5z M4 17h16v3H4z');
  TSvgIconRegistry.Add('border-left',
    'M4 4h16v16H4V4zm1.5 1.5v13h13V5.5H5.5z M4 4h3v16H4z');
  TSvgIconRegistry.Add('border-none',
    'M4 4h5v1.5H4z M15 4h5v1.5h-5z M4 18.5h5v1.5H4z M15 18.5h5v1.5h-5z'
    + 'M4 4h1.5v5H4z M4 15h1.5v5H4z M18.5 4h1.5v5h-1.5z M18.5 15h1.5v5h-1.5z');
  TSvgIconRegistry.Add('border-right',
    'M4 4h16v16H4V4zm1.5 1.5v13h13V5.5H5.5z M17 4h3v16h-3z');
  TSvgIconRegistry.Add('border-top',
    'M4 4h16v16H4V4zm1.5 1.5v13h13V5.5H5.5z M4 4h16v3H4z');
  TSvgIconRegistry.Add('bug',
    'M20 8h-2.81a5.985 5.985 0 00-1.82-1.96L17 4.41 15.59 3l-2.17 2.17C12.96 5.06 12.49 5 12 5s-.96.06-1.41.17L8.41 3 7 4.41l1.62 1.63C7.88 6.55 7.26 7.22 6.81 8H4v2h2.09c-.05.33-.09.66-.09 1v1H4v2h2v1c0 .34.04.67.09 1H4v2h2.81c1.04 1.79 2.97 3 5.19 3s4.15-1.21 5.19-3H20v-2h-2.09c.05-.33.09-.66.09-1v-1h2v-2h-2v-1c0-.34-.04-.67-.09-1H20V8z' +
    'M14 16h-4v-2h4v2zm0-4h-4v-2h4v2z');
  { 새 파일 — 쪽 + 더하기 배지.

    주의: <b>쪽만 그리면 「파일」이지 「새 파일」이 아니다</b>. VS Code·
    탐색기·Office 가 모두 <b>더하기 배지</b>로 「새로 만든다」를 말한다 — 배지가 없으면 옆의
    「열기」·「문서」 단추와 그림이 같아 무엇이 만드는 것인지 알 수 없다.
    주의: 배지는 쪽 <b>바깥</b>(오른쪽 아래)에 둔다 — 겹치면 16px 에서 선이 뭉친다. }
  TSvgIconRegistry.Add('file-new',
    'M5 3h8l4 4v8H5z M13 3v4h4 M19 16v6 M16 19h6', 24, 24, SVG_ICON_STROKE);

  { 새 폴더 — 폴더 + 더하기 배지. <c>file-new</c> 와 같은 자리·같은 크기의 배지라 나란히 섰을
    때 한 식구로 읽힌다(탐색기 머리줄이 그렇게 쓴다). }
  TSvgIconRegistry.Add('folder-new',
    'M3 6h6l2 2h4v8H3z M19 16v6 M16 19h6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('font-color',
    'M11 3L5.5 17h2.25l1.12-3h6.25l1.12 3h2.25L13 3h-2zm-1.38 8L12 5.67 14.38 11H9.62z'
    + 'M4 20.5h16v2.5H4z');
  { 일시정지 — 다른 툴바 아이콘(외곽선, 24 격자에서 높이 14)과 같은 크기로 보이게 막대 둘. }
  TSvgIconRegistry.Add('pause',
    'M8 5h3v14H8z M13 5h3v14h-3z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('play',
    'M8 5v14l11-7zM10 8.5l6 3.5-6 3.5v-7z');
  TSvgIconRegistry.Add('save-all',
    'M4 4h10l2 2v10 M8 8h9l3 3v9H8z M12 8v4h5 M11 17h6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('zoom-actual',
    'M11 3a8 8 0 1 0 0 16 8 8 0 0 0 0-16 M21 21L16.65 16.65 M9.4 8.6L11 7.4v7.2', 24, 24, SVG_ICON_STROKE);
  { 문서에서 찾기 — 쪽 + 돋보기.

    주의: <b>돋보기 하나로는 두 찾기를 가를 수 없다</b>. 「파일에서 찾기」와
    「문서에서 찾기」가 나란히 서는 자리에서는 <b>무엇을 뒤지는지</b>가 그림에 있어야 한다 —
    문서 쪽을 <c>file</c> 로 두면 「새 파일」로 읽힌다.
    주의: 돋보기는 쪽의 <b>바깥</b>에 둔다 — 겹치면 선이 엉켜 작은 크기에서 뭉친다. }
  TSvgIconRegistry.Add('file-search',
    'M4 3h8l4 4v6H4z M12 3v4h4 M17 13.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7 M22 22L19.5 19.5',
    24, 24, SVG_ICON_STROKE);

  TSvgIconRegistry.Add('file-template',
    'M5 3h9l5 5v13H5z M14 3v5h5 M8 13h8 M8 17h5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('flip-horizontal',
    'M11.25 3h1.5v18h-1.5z M9 6v12H3l6-12z M15 6l6 12h-6V6z');
  TSvgIconRegistry.Add('board',
    'M3 3h18v13H3z M5 5v9h14V5H5z M11 16h2v3h4v2H7v-2h4z');
  TSvgIconRegistry.Add('sparkles',
    'M12 2l2.4 7.2L22 12l-7.6 2.8L12 22l-2.4-7.2L2 12l7.6-2.8z');
  { Lucide 「bot」 — AI 도우미 머리 줄의 공급자·모델 선택기 아이콘. }
  TSvgIconRegistry.Add('bot',
    'M12 8V4H8 M6 8h12a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2z ' +
    'M2 14h2 M20 14h2 M15 13v2 M9 13v2',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('map-pin',
    'M12 21s7-6.2 7-11a7 7 0 1 0-14 0c0 4.8 7 11 7 11z M12 8a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('bookmark-0', BookmarkDigitPath('ABCDEF'));
  TSvgIconRegistry.Add('bookmark-1', BookmarkDigitPath('BC'));
  TSvgIconRegistry.Add('bookmark-2', BookmarkDigitPath('ABGED'));
  TSvgIconRegistry.Add('bookmark-3', BookmarkDigitPath('ABGCD'));
  TSvgIconRegistry.Add('bookmark-4', BookmarkDigitPath('FGBC'));
  TSvgIconRegistry.Add('bookmark-5', BookmarkDigitPath('AFGCD'));
  TSvgIconRegistry.Add('bookmark-6', BookmarkDigitPath('AFGECD'));
  TSvgIconRegistry.Add('bookmark-7', BookmarkDigitPath('ABC'));
  TSvgIconRegistry.Add('bookmark-8', BookmarkDigitPath('ABCDEFG'));
  TSvgIconRegistry.Add('bookmark-9', BookmarkDigitPath('ABCDFG'));
  TSvgIconRegistry.Add('database-add',
    { 실린더 (오른쪽 하단 여유 확보) }
    'M12 3C7.6 3 4 4.3 4 6s3.6 3 8 3 8-1.3 8-3-3.6-3-8-3z' +
    'M4 6v12c0 1.7 3.6 3 8 3' +
    'M20 6v6' +
    'M4 10c0 1.7 3.6 3 8 3s8-1.3 8-3' +
    'M4 14c0 1.7 3.6 3 8 3' +
    { + 기호 (크게) }
    'M19 13v8M15 17h8',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('explain',
    'M4 4h16v2H4V4zm0 6h10v2H4v-2zm0 6h16v2H4v-2z' +
    'M18 9l4 3-4 3V9z');
  TSvgIconRegistry.Add('field-email',
    'M3 6h18v12H3z M3 6l9 7 9-7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('file-sql',
    'M14 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V8l-6-6z' +
    'M6 4h7v5h5v11H6V4zM13 4l5 5h-5V4z' +
    'M9.2 17.2c-.4 0-.7-.1-1-.2l.3-.8c.3.1.5.2.7.2.3 0 .5-.1.5-.3 0-.3-.2-.3-.5-.4-.6-.2-.9-.5-.9-1 0-.6.5-1 1.2-1 .3 0 .6.1.8.2l-.3.7c-.2-.1-.4-.1-.5-.1-.3 0-.4.1-.4.3 0 .2.2.3.5.4.6.2.9.5.9 1 0 .6-.5 1.1-1.3 1z');
  TSvgIconRegistry.Add('flip-vertical',
    'M3 11.25h18v1.5H3z M6 9h12L12 3 6 9z M6 15h12l-6 6-6-6z');
  TSvgIconRegistry.Add('lightbulb',
    'M9 21c0 .55.45 1 1 1h4c.55 0 1-.45 1-1v-1H9v1zm3-19C8.14 2 5 5.14 5 9c0 2.38 1.19 4.47 3 5.74V17c0 .55.45 1 1 1h6c.55 0 1-.45 1-1v-2.26c1.81-1.27 3-3.36 3-5.74 0-3.86-3.14-7-7-7z');
  TSvgIconRegistry.Add('lock-outline',
    'M5 11h14v10H5z M8 11V7.5a4 4 0 0 1 8 0V11', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('rotate-left',
    'M8.45 5.55L13 1v3.07c3.94.49 7 3.85 7 7.93s-3.05 7.44-7 7.93v-2.02'
    + 'c2.84-.48 5-2.94 5-5.91s-2.16-5.43-5-5.91V10L8.45 5.55z'
    + 'M4.07 11c.17-1.39.72-2.73 1.62-3.89l1.42 1.42c-.54.75-.88 1.6-1.02 2.47H4.07z'
    + 'M11 17.9v2.02c-1.39-.17-2.74-.71-3.9-1.61l1.44-1.44c.75.54 1.59.89 2.46 1.03z'
    + 'M7.11 15.48l-1.42 1.41c-.9-1.16-1.45-2.5-1.62-3.89h2.02c.14.87.48 1.72 1.02 2.48z');
  TSvgIconRegistry.Add('stop-circle',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M12 4c4.41 0 8 3.59 8 8s-3.59 8-8 8-8-3.59-8-8 3.59-8 8-8z' +
    'M8 8h8v8H8z');
  TSvgIconRegistry.Add('home',
    'M4 11.5L12 5l8 6.5 M6.5 10.5V19h11v-8.5 M10 19v-5h4v5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('user',
    'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M4.5 20v-1.5a5 5 0 0 1 5-5h5a5 5 0 0 1 5 5V20',
    24, 24, SVG_ICON_STROKE);
  { 정렬 — 줄이 짧아지는 세 줄. 오름/내림은 호출부가 뜻을 정한다. }
  TSvgIconRegistry.Add('sort',
    'M4 6.5h14 M4 12h9 M4 17.5h5', 24, 24, SVG_ICON_STROKE);

  TSvgIconRegistry.Add('users',
    'M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M3 21v-2a5 5 0 0 1 5-5h2a5 5 0 0 1 5 5v2 M17 4a3.5 3.5 0 0 1 0 7 M21 21v-2a4 4 0 0 0-3-3.8', 24, 24, SVG_ICON_STROKE);

  { 성별 — 금성·화성 기호다. <b>사람 모양으로는 남녀를 가릴 수 없어</b>(옷·머리로
    그리면 그 자체가 편견이 된다) 만국 공통의 기호를 쓴다. 목소리 목록처럼 열 줄이
    모두 이름뿐일 때, 글자를 더 붙이지 않고 갈래를 보이게 해 준다. }


  { 시계 — 좁은 칸에서 글자 대신 "여기 일정이 있다"만 알릴 때 쓴다(스케줄러). }
  TSvgIconRegistry.Add('clock',
    'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2z' +
    'M12 20c-4.41 0-8-3.59-8-8s3.59-8 8-8 8 3.59 8 8-3.59 8-8 8z' +
    'M12.5 7H11v6l5.25 3.15.75-1.23-4.5-2.67z');
  { 계산기 — 테두리, 화면, 단추 두 줄. 14~16px 에서 뭉개지지 않게 단추는 여섯 개만 둔다. }
  TSvgIconRegistry.Add('calculator',
    'M6 2h12c1.1 0 2 .9 2 2v16c0 1.1-.9 2-2 2H6c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2z M8 6.5h8' +
    'M7.25 12.5h1.5M11.25 12.5h1.5M15.25 12.5h1.5M7.25 17h1.5M11.25 17h1.5M15.25 17h1.5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('filter',
    'M10 18h4v-2h-4v2zM3 6v2h18V6H3zm3 7h12v-2H6v2z');
  TSvgIconRegistry.Add('folder',
    'M10 4H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V8c0-1.1-.9-2-2-2h-8l-2-2z');
  TSvgIconRegistry.Add('star',
    'M12 17.27L18.18 21l-1.64-7.03L22 9.24l-7.19-.61L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21z');
  { 하트 — Material 'favorite'(채움). 별표와 같은 결이다: 후원·즐겨찾기처럼 뜻이 면에 있다. }
  TSvgIconRegistry.Add('heart',
    'M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09' +
    'C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z');
  TSvgIconRegistry.Add('database',
    'M12 3C7.58 3 4 4.79 4 7s3.58 4 8 4 8-1.79 8-4-3.58-4-8-4zM4 9v3c0 2.21 3.58 4 8 4s8-1.79 8-4V9c0 2.21-3.58 4-8 4S4 11.21 4 9zm0 5v3c0 2.21 3.58 4 8 4s8-1.79 8-4v-3c0 2.21-3.58 4-8 4s-8-1.79-8-4z');
  { DataChat 앱 아이콘 — DB 실린더 + 말풍선 꼬리 (.ico 와 동일 모티프, 좌하단 꼬리) }
  TSvgIconRegistry.Add('datachat',
    'M12 3C7.58 3 4 4.79 4 7s3.58 4 8 4 8-1.79 8-4-3.58-4-8-4zM4 9v3c0 2.21 3.58 4 8 4s8-1.79 8-4V9c0 2.21-3.58 4-8 4S4 11.21 4 9zm0 5v3c0 2.21 3.58 4 8 4s8-1.79 8-4v-3c0 2.21-3.58 4-8 4s-8-1.79-8-4zM4.5 18L3.5 24L13 20Z');
  { 주의: 선으로 그리고 <b>실제로 열린 폴더</b> 모양이다 — 'folder' 와 같은 그림이면
    「가져오기」와 「폴더」가 구별되지 않는다. }
  TSvgIconRegistry.Add('folder-open',
    'M6 14l1.45-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.55 6' +
    'a2 2 0 0 1-1.94 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2' +
    'a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('file',
    'M14 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V8l-6-6zM6 20V4h7v5h5v11H6z');
  TSvgIconRegistry.Add('file-xlsx',
    'M14 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V8l-6-6z' +
    'M13 3.5L18.5 9H13V3.5z' +
    'M8 12h2l1 1.7 1-1.7h2l-1.5 2.5L14 17h-2l-1-1.7-1 1.7H8l1.5-2.5z');
  TSvgIconRegistry.Add('eye',
    'M2 12s4-7 10-7 10 7 10 7-4 7-10 7-10-7-10-7z M12 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('layout',
    'M3 3h18v18H3V3zm2 2v14h4V5H5zm6 0v14h8V5h-8z' +
    'M5 7h2v2H5V7zm0 4h2v2H5v-2zm0 4h2v2H5v-2z');
  TSvgIconRegistry.Add('git-branch',
    'M6 3a2.5 2.5 0 100 5 2.5 2.5 0 000-5zM6 16a2.5 2.5 0 100 5 2.5 2.5 0 000-5zM18 5a2.5 2.5 0 100 5 2.5 2.5 0 000-5z' +
    'M6 8v8M18 10c0 4-12 2-12 6', 24, 24, 1.6);
  TSvgIconRegistry.Add('commit',
    'M17 3H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V7l-4-4z' +
    'M5 5h10v4H5V5zM5 19V11h14v8H5z' +
    'M12 13a2 2 0 100 4 2 2 0 000-4z');
  TSvgIconRegistry.Add('eye-off',
    'M12 7c2.76 0 5 2.24 5 5 0 .65-.13 1.26-.36 1.83l2.92 2.92c1.51-1.26 2.7-2.89 3.43-4.75'
    + ' -1.73-4.39-6-7.5-11-7.5-1.4 0-2.74.25-3.98.7l2.16 2.16C10.74 7.13 11.35 7 12 7z '
    + 'M2 4.27l2.28 2.28.46.46A11.8 11.8 0 001 12c1.73 4.39 6 7.5 11 7.5 1.55 0 3.03-.3 4.38-.84'
    + 'l.42.42L19.73 22 21 20.73 3.27 3 2 4.27z '
    + 'M7.53 9.8l1.55 1.55c-.05.21-.08.43-.08.65 0 1.66 1.34 3 3 3 .22 0 .44-.03.65-.08'
    + 'l1.55 1.55c-.67.33-1.41.53-2.2.53-2.76 0-5-2.24-5-5 0-.79.2-1.53.53-2.2z '
    + 'M11.84 9.02l3.15 3.15.02-.16c0-1.66-1.34-3-3-3l-.17.01z');
  { 탐색 — 처음/이전/다음/마지막 }
  TSvgIconRegistry.Add('first',
    'M17 5l-7 7 7 7 M7 5v14', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('prev',
    'M15 5l-7 7 7 7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('next',
    'M9 5l7 7-7 7', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('last',
    'M7 5l7 7-7 7 M17 5v14', 24, 24, SVG_ICON_STROKE);
  { 복사 (행 복사) }
  { 주의: 선 전용 경로다. 채움판처럼 서브패스로 <b>속을 파내는</b> 경로를 선으로 그으면
    앞장의 테두리가 두 겹으로 그려진다. }
  TSvgIconRegistry.Add('copy',
    'M10 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H10a2 2 0 0 1-2-2V10a2 2 0 0 1 2-2z' +
    ' M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2',
    24, 24, SVG_ICON_STROKE);
  { 낮/밤·표정·경고 — 토글 스위치가 상태를 글자 없이 알릴 때 쓴다(TSwitch 아이콘). }
  TSvgIconRegistry.Add('moon',
    'M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('sun',
    'M12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10 M12 1v3 M12 20v3 M1 12h3 M20 12h3'
    + ' M4.2 4.2l2.1 2.1 M17.7 17.7l2.1 2.1 M4.2 19.8l2.1-2.1 M17.7 6.3l2.1-2.1',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('smile',
    'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20 M8 14c1 1.6 2.3 2.4 4 2.4s3-.8 4-2.4'
    + ' M9 9.5v.01 M15 9.5v.01',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('frown',
    'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20 M8 16.4c1-1.6 2.3-2.4 4-2.4s3 .8 4 2.4'
    + ' M9 9.5v.01 M15 9.5v.01',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('alert',
    'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20 M12 7v6 M12 16.5v.01',
    24, 24, SVG_ICON_STROKE);
  { 잠금 (Material Design lock outlined) }
  TSvgIconRegistry.Add('lock',
    'M12 2C9.24 2 7 4.24 7 7v3H6c-1.1 0-2 .9-2 2v8c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2v-8'
    + 'c0-1.1-.9-2-2-2h-1V7c0-2.76-2.24-5-5-5z '
    + 'M9 7c0-1.66 1.34-3 3-3s3 1.34 3 3v3H9V7z '
    + 'M6 12h12v8H6v-8z '
    + 'M12 14c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z');
  { 잠금 해제 — 편집 가능 상태 }
  TSvgIconRegistry.Add('unlock',
    'M12 2C9.24 2 7 4.24 7 7h2c0-1.66 1.34-3 3-3s3 1.34 3 3v3H6c-1.1 0-2 .9-2 2v8'
    + 'c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2v-8c0-1.1-.9-2-2-2h-2V7c0-2.76-2.24-5-5-5z '
    + 'M6 12h12v8H6v-8z '
    + 'M12 14c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z');

  { 폼 디자이너 — 정렬 아이콘 (왼쪽/오른쪽/위/아래/가로중앙/세로중앙 정렬, 같은 너비/높이) }
  TSvgIconRegistry.Add('align-left',
    'M3 3v18h2V3H3z M7 6h10v3H7V6z M7 14h14v3H7v-3z');
  TSvgIconRegistry.Add('align-right',
    'M19 3v18h2V3h-2z M7 6h10v3H7V6z M3 14h14v3H3v-3z');
  TSvgIconRegistry.Add('align-top',
    'M3 3h18v2H3V3z M6 7h3v10H6V7z M14 7h3v14h-3V7z');
  TSvgIconRegistry.Add('align-bottom',
    'M3 19h18v2H3v-2z M6 7h3v10H6V7z M14 3h3v14h-3V3z');
  TSvgIconRegistry.Add('align-center-h',
    'M11 2h2v20h-2V2z M5 6h6v3H5V6z M13 6h6v3h-6V6z M3 14h8v3H3v-3z M13 14h8v3h-8v-3z');
  TSvgIconRegistry.Add('align-center-v',
    'M2 11h20v2H2v-2z M6 5h3v6H6V5z M6 13h3v6H6v-6z M14 3h3v8h-3V3z M14 13h3v8h-3v-8z');
  TSvgIconRegistry.Add('same-width',
    'M4 5v14 M20 5v14 M7 12h10 M10 9l-3 3 3 3 M14 9l3 3-3 3', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('same-height',
    'M5 3h14v2H5V3z M5 19h14v2H5v-2z M8 7v10h3V7H8z M13 7v10h3V7h-3z');

  { z-order — 단일/이중 화살표 }
  TSvgIconRegistry.Add('arrow-double-up',
    'M6 11l6-6 6 6 M6 18l6-6 6 6', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('arrow-double-down',
    'M6 6l6 6 6-6 M6 13l6 6 6-6', 24, 24, SVG_ICON_STROKE);
  { down to the last line: a log that follows its end }
  TSvgIconRegistry.Add('arrow-to-bottom',
    'M12 3v13 M6 10.5l6 6 6-6 M5 21h14', 24, 24, SVG_ICON_STROKE);

  { 격자 토글 }
  TSvgIconRegistry.Add('grid',
    'M4 4h7v7H4z M13 4h7v7h-7z M4 13h7v7H4z M13 13h7v7h-7z', 24, 24, SVG_ICON_STROKE);

  { 사각형 — 폼 자체 선택 }
  TSvgIconRegistry.Add('rect',
    'M3 5v14h18V5H3z M5 7h14v10H5V7z');

  { 인쇄 }
  TSvgIconRegistry.Add('printer',
    'M7 8V4h10v4 M4 8h16v8h-3 M7 16H4 M7 14h10v6H7z', 24, 24, SVG_ICON_STROKE);

  { 판서 도구 — 전자칠판/주석 툴바용. 형광펜은 'highlight', 사각형은 'rect' 를 그대로 쓴다.
    주의: 속이 빈 도형(ellipse/board)은 <b>바깥과 안쪽 서브패스의 감김 방향을 반대로</b> 두어
      nonzero 규칙에서 구멍이 뚫리게 한다 — 'rect' 가 쓰는 방식과 같다. }
  { 주의: 선 전용 경로다. 채움판 경로를 그대로 선으로 그으면 몸통과 촉의 <b>맞닿은 변이
    두 겹</b>으로 그려져 연필 한가운데 줄이 생긴다. }
  TSvgIconRegistry.Add('pen',
    'M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83' +
    'l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z' +
    ' M15 5l4 4', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('line',
    'M20.7 4.7l-1.4-1.4L3.3 19.3l1.4 1.4z M2 18h4v4H2z M18 2h4v4h-4z');
  TSvgIconRegistry.Add('ellipse',
    'M12 5c4.97 0 9 3.13 9 7s-4.03 7-9 7-9-3.13-9-7 4.03-7 9-7z'
    + 'M12 7c-3.87 0-7 2.24-7 5s3.13 5 7 5 7-2.24 7-5-3.13-5-7-5z');
  { 주의: 선으로 그린다. 닫힌 윤곽 하나라 <b>긋기만 해도</b> 화살촉이 나온다
    (위 pen·copy 는 서브패스가 겹쳐 선 전용 경로를 따로 둔다). }
  TSvgIconRegistry.Add('cursor',
    'M7 2l12 11.2-5.8.5 3.3 7.3-2.2 1-3.2-7.4-4.1 4.1z', 24, 24, SVG_ICON_STROKE);
  { 화면을 끌어 옮기는 「손」 도구. 손바닥 + 손가락 넷을 선으로만 긋는다 —
    주의: 위 cursor 와 짝이라 같은 선 두께로 맞춘다(둘이 나란히 놓이는 자리가 있다). }

  { 폼 디자이너 — 컴포넌트 팔레트 아이콘 }
  TSvgIconRegistry.Add('field-text',
    'M4 9h16 M4 15h11', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-password',
    'M6 8c-1.1 0-2 .9-2 2v8c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2v-8c0-1.1-.9-2-2-2H6z '
    + 'M9 8V6c0-1.66 1.34-3 3-3s3 1.34 3 3v2H9z '
    + 'M10 14c0-1.1.9-2 2-2s2 .9 2 2-.9 2-2 2-2-.9-2-2z');
  TSvgIconRegistry.Add('field-number',
    'M9 4L7 20 M17 4l-2 16 M4 9h16 M3 15h16', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-date',
    'M5 4h14v16H5z M5 8h14 M8 2v4 M16 2v4 M8 12h2 M14 12h2 M8 16h2 M14 16h2', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('field-checkbox',
    'M4 5h16v14H4z M8 12l3 3 5-6', 24, 24, SVG_ICON_STROKE);

  { undo / redo (alias) — toolbar 에서 단축 명칭 사용 시 대비.
    주의: <b>거울상이다</b> — 두 아이콘이 나란히 서므로 굽은 정도·화살촉 크기가 같아야 한다.
    곡선 반경이 미세하게만 달라도 한쪽이 더 둥글어 보인다. }
  TSvgIconRegistry.Add('undo',
    'M4 9h11a5 5 0 0 1 0 10H8 M8 5L4 9l4 4', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('redo',
    'M20 9H9a5 5 0 0 0 0 10h7 M16 5l4 4-4 4', 24, 24, SVG_ICON_STROKE);

  { 주의: <b>면 계열의 선 짝.</b> 레지스트리에는 같은 뜻의 아이콘이 <b>채움</b>(Material 글리프)과
    <b>선</b> 두 계열로 있는데, 한 툴바에 섞이면 굵기가 제각각으로 보인다. 여기 있는 것들은 채움판만 있던 아이콘의
    선 짝이다 — <b>기존 이름은 그대로 두므로</b> 지금 그것을 쓰는 앱은 달라지지 않는다.
    주의: 이름 규칙: <c>edit-</c> 접두어가 붙은 채움판의 짝은 <b>접두어 없는 이름</b>
    (<c>edit-copy</c>→<c>copy</c> 와 같은 기존 관례), 그 밖에는 <c>-outline</c> 을 붙인다. }
  TSvgIconRegistry.Add('cut',
    'M6 4l12 12 M18 4L6 16 M7.5 18.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5' +
    ' M16.5 18.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('paste',
    'M9 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V6a2 2 0 0 0-2-2h-3' +
    ' M9 2.5h6v3H9z', 24, 24, SVG_ICON_STROKE);
  { 지구 — 바깥 원 + 세로 타원 + 가로 지름. 채움판은 원이 통째로 칠해져 검은 점으로 보였다. }
  { 막대 그래프 — 바닥선 + 막대 셋 }
  { 사이드바 — 바깥 틀 + 칸 구분선. 구분선이 <b>어느 쪽에 있는지가 곧 뜻</b>이다:
    왼쪽 판(탐색기)과 오른쪽 판(목차)은 아이콘으로 구분돼야 한다. }
  { 링크 — 사슬 두 마디 }
  { 코드 — 꺾쇠 두 개 }
  { 코드 <b>블록</b> — 상자 안에 꺾쇠. 주의: <c>code-outline</c>(꺾쇠만)과 <b>테두리 유무</b>로 갈린다:
    하나는 글줄 <b>안</b>의 코드이고 이것은 <b>덩어리</b>라, 그 차이가 상자다. }
  { 수평선 — 가운데 줄만 <b>폭 끝까지</b> 긋고 위아래는 글줄로 줄인다.
    주의: <b>위아래 글줄은 <u>왼쪽 맞춤</u>이어야 한다</b>. 길이가 다른 줄 셋이 가운데로
      모이면 그것이 바로 <c>text-align-center</c> 의 그림이다.
      왼쪽에서 시작해 <b>끝이 들쭉날쭉</b>하면 정렬이 아니라 「글」로 읽힌다.
    주의: 가운데를 <b>더 길게</b> 두는 것도 뜻이다 — 글과 글 사이를 가르는 줄이라 글보다 넓다. }
  { 자물쇠 — 몸통 + 고리 }
  { 인용 — 세로 막대 + 글줄 셋 }
  { 글머리 목록 — 점 셋 + 글줄 셋.
    주의: <b>길이 0 인 획으로 점을 찍지 않는다</b>(<c>M4.2 6h.01</c> 류) — 이 렌더러는 그것을
    <b>아무것도 그리지 않는다</b>(점이 사라지고 줄 셋만 남는다). 둥근 캡이
    있는 렌더러에서만 통하는 수법이라 기대면 안 된다. 짧은 획으로 긋는다. }
  { 번호 목록 — 1·2·3 + 글줄 셋. 16px 에서도 숫자로 읽히도록 획을 최소로 줄였다. }
  { 모두 선택 — 점선 테두리 + 안쪽 채움 자리 }
  { 바꾸기 — 아래위 화살표 두 줄 }
  { 체크 — 획 하나 }
  { 텍스트 서식 — 굵게/기울임/밑줄/양쪽정렬 (Material 서식 글리프 형상) }
  TSvgIconRegistry.Add('format-bold',
    'M15.6 10.79c.97-.67 1.65-1.77 1.65-2.79 0-2.26-1.75-4-4-4H7v14h7.04'
    + 'c2.09 0 3.71-1.7 3.71-3.79 0-1.52-.86-2.82-2.15-3.42z'
    + 'M10 6.5h3c.83 0 1.5.67 1.5 1.5s-.67 1.5-1.5 1.5h-3v-3z'
    + 'M10 15v-3h3.5c.83 0 1.5.67 1.5 1.5s-.67 1.5-1.5 1.5H10z');
  TSvgIconRegistry.Add('format-italic',
    'M10 4v3h2.21l-3.42 8H6v3h8v-3h-2.21l3.42-8H18V4z');
  TSvgIconRegistry.Add('format-underline',
    'M12 17c3.31 0 6-2.69 6-6V3h-2.5v8c0 1.93-1.57 3.5-3.5 3.5S8.5 12.93 8.5 11V3H6v8'
    + 'c0 3.31 2.69 6 6 6z M5 19h14v2H5z');
  { 취소선/위첨자/아래첨자 — TFontStyleGroup 이 6종을 모두 요구하는데 앞의 셋만 있었다.
    셋이 빠져 있으면 그 버튼들이 캡션도 아이콘도 없어 <b>빈칸</b>으로 그려진다. }
  TSvgIconRegistry.Add('format-strikethrough',
    'M10 19h4v-3h-4v3zM5 4v3h5v3h4V7h5V4H5zM3 14h18v-2H3v2z');
  TSvgIconRegistry.Add('format-superscript',
    'M22 7h-2v1h3v1h-4V7c0-.55.45-1 1-1h2V5h-3V4h3c.55 0 1 .45 1 1v1c0 .55-.45 1-1 1z'
    + 'M5.88 20h2.66l3.4-5.42h.12l3.4 5.42h2.66l-4.65-7.27L17.81 6h-2.68l-3.07 4.99h-.12'
    + 'L8.85 6H6.19l4.32 6.73L5.88 20z');
  TSvgIconRegistry.Add('format-subscript',
    'M22 18h-2v1h3v1h-4v-2c0-.55.45-1 1-1h2v-1h-3v-1h3c.55 0 1 .45 1 1v1c0 .55-.45 1-1 1z'
    + 'M5.88 18h2.66l3.4-5.42h.12l3.4 5.42h2.66l-4.65-7.27L17.81 4h-2.68l-3.07 4.99h-.12'
    + 'L8.85 4H6.19l4.32 6.73L5.88 18z');

  { 마크다운·리치텍스트 편집기가 요구하는 서식 아이콘(제목·목록·링크·코드·인용).
    주의: 하나라도 빠지면 그것을 쓰는 메뉴가 아이콘 없이 그려진다.
    주의: 제목 셋은 'H' 한 글자에 숫자를 붙인 모양이다 — 24×24 안에서 숫자가 뭉개지지 않게
    획을 굵게(폭 2) 두고 숫자는 오른쪽 아래에 붙인다. }

  { 주의: 넷부터 여섯도 <b>있어야 한다</b> — 마크다운의 제목은 여섯 수준이고, 「수준별 접기」처럼
    여섯을 나란히 늘어놓는 자리에서 셋만 그림이고 나머지가 맨몸이면 줄이 들쭉날쭉해진다
    'H' 는 위 셋과 같은 획을 그대로 쓴다. }

  { 본문 — <b>필크로(¶)</b>. 제목 여섯과 <b>같은 줄에 서는</b> 일곱째라 채움 아이콘으로 둔다.
    주의: <b>글자로 두면 안 되는 까닭</b>: 제목은 <c>H1</c>~<c>H6</c> 처럼
      숫자라 어느 말로도 같지만 「본문」은 <b>낱말</b>이다 — 영문판을 내면 툴바에서 <b>그 한
      칸만</b> 한글로 남는다. 그림에는 말이 없다.
    주의: 필크로를 고른 까닭: 워드·구글 문서가 같은 뜻(단락)에 쓰는 기호라 새로 배울 것이 없다. }
  TSvgIconRegistry.Add('paragraph',
    'M10 4a5 5 0 0 0 0 10h1v6h2V6h2v14h2V6h2V4z');

  { 목록 — 표식(점/숫자)과 줄을 함께 그린다. 주의: 줄만 그리면 align-* 아이콘과 구별되지 않는다. }
  TSvgIconRegistry.Add('list-bullet',
    'M4 5.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z'
    + 'M4 10.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z'
    + 'M4 15.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z'
    + 'M9 6h11v2H9V6zm0 5h11v2H9v-2zm0 5h11v2H9v-2z');

  { 링크 — 사슬 두 고리. 주의: 가로로 눕혀야 작은 크기에서 「연결」로 읽힌다. }
  TSvgIconRegistry.Add('link',
    'M9 13a5 5 0 0 0 7.07 0l2.83-2.83a5 5 0 0 0-7.07-7.07L10.2 4.73l1.42 1.42 1.63-1.63'
    + 'a3 3 0 0 1 4.24 4.24l-2.83 2.83a3 3 0 0 1-4.24 0L9 13z'
    + 'M15 11a5 5 0 0 0-7.07 0L5.1 13.83a5 5 0 0 0 7.07 7.07l1.63-1.63-1.42-1.42-1.63 1.63'
    + 'a3 3 0 0 1-4.24-4.24l2.83-2.83a3 3 0 0 1 4.24 0L15 11z');

  { 인라인 코드 — 꺾쇠 한 쌍. 주의: file-script·terminal 과 뜻이 다르다(그 둘은 파일·셸이다). }
  TSvgIconRegistry.Add('code',
    'M8.7 16.3L4.4 12l4.3-4.3-1.4-1.4L1.6 12l5.7 5.7 1.4-1.4z'
    + 'M15.3 7.7l4.3 4.3-4.3 4.3 1.4 1.4L22.4 12l-5.7-5.7-1.4 1.4z');

  { 인용 블록 — 왼쪽 세로 막대 + 줄. 주의: 따옴표 글리프로 그리면 「인용 부호 넣기」로 읽혀
    블록 인용과 뜻이 어긋난다. }
  TSvgIconRegistry.Add('quote',
    'M4 5h2.5v14H4V5z'
    + 'M9 6h11v2H9V6zm0 5h11v2H9v-2zm0 5h8v2H9v-2z');


  { 글자 정렬 — 왼쪽/가운데/오른쪽. 주의: 위쪽의 <c>align-left</c> 무리와 <b>다른 것</b>이다:
    저것은 폼 디자이너가 <b>개체</b>를 줄 세우는 그림이고, 이것은 <b>글줄</b>의 정렬이다.
    이름을 섞으면 표 정렬 메뉴에 개체 정렬 그림이 붙는다. }

  { 색상 서식 — 글자색(A+색바)/형광펜/채움버킷/채움편집/선색. 색 바는 정적(현재 색 미표시). }
  TSvgIconRegistry.Add('highlight',
    'M15 4l5 5-9 9H6v-5z M4 21h16', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('fill-color',
    'M16.56 8.94L7.62 0 6.21 1.41l2.38 2.38-5.15 5.15c-.59.59-.59 1.54 0 2.12l5.5 5.5'
    + 'c.29.29.68.44 1.06.44s.77-.15 1.06-.44l5.5-5.5c.59-.58.59-1.53 0-2.12z'
    + 'M5.21 10L10 5.21 14.79 10H5.21z M4 21h16v2.5H4z');
  TSvgIconRegistry.Add('border-color',
    'M4 4h16v13H4V4zm2 2v9h12V6H6z M4 20h16v2.5H4z');

  { 회전 (Material rotate_right — 시계방향 화살표) }
  TSvgIconRegistry.Add('rotate',
    'M15.55 5.55L11 1v3.07C7.06 4.56 4 7.92 4 12s3.05 7.44 7 7.93v-2.02'
    + 'c-2.84-.48-5-2.94-5-5.91s2.16-5.43 5-5.91V10l4.55-4.45z'
    + 'M19.93 11c-.17-1.39-.72-2.73-1.62-3.89l-1.42 1.42c.54.75.88 1.6 1.02 2.47h2.02z'
    + 'M13 17.9v2.02c1.39-.17 2.74-.71 3.9-1.61l-1.44-1.44c-.75.54-1.59.89-2.46 1.03z'
    + 'M16.89 15.48l1.42 1.41c.9-1.16 1.45-2.5 1.62-3.89h-2.02c-.14.87-.48 1.72-1.02 2.48z');

  { 반시계 회전 — 'rotate'(시계) 를 좌우로 뒤집은 모양 }

  { 좌우 뒤집기 — 가운데 축(점선 대신 얇은 막대) + 양쪽 삼각 }

  { 위아래 뒤집기 }

  { 자르기 — 겹친 두 개의 ㄱ 자 프레임 }
  { 사진·이미지를 뜻하는 아이콘. 규격대로 선(24 격자 · 광학 상자
    20x20 · 굵기 2)으로 그린다 — 액자 + 해 + 산. }
  TSvgIconRegistry.Add('image',
    'M4 5h16v14H4z M4 16l4-4 3 3 4-5 5 6 M8.5 9.5a1.5 1.5 0 1 0 0.01 0z',
    24, 24, 2);

  TSvgIconRegistry.Add('crop',
    'M7 2v15h15 M2 7h15v15', 24, 24, SVG_ICON_STROKE);

  { 테두리 — 방향(상/하/좌/우)은 얇은 사각 프레임 + 굵은 활성 모서리. 전체=격자, 외곽=굵은
    둘레, 없음=점선 프레임, 선종=실선/파선/점선 3줄. }

  { 그룹/그룹해제/교차 — 선택 핸들 코너 + 오브젝트. 교차는 두 사각 겹침부 채움. }
  TSvgIconRegistry.Add('group',
    'M4 7V4h3 M17 4h3v3 M7 20H4v-3 M20 17v3h-3 M9 9h6v6H9z', 24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('ungroup',
    'M2 3h3v3H2z M13 3h3v3h-3z M2 14h3v3H2z M13 14h3v3h-3z'
    + 'M7 8h4v4H7z M18 12h4v4h-4z');

  { 슬라이더 — 트랙 위의 노브. 주의: 'space-horizontal'(세로 3바)을 쓰고 있었는데 그것은
    「간격 균등」 정렬 도구 아이콘이라 슬라이더로 읽히지 않았다. }
  TSvgIconRegistry.Add('slider',
    'M3 8h18 M3 16h18 M9 5a3 3 0 1 0 0 6 3 3 0 0 0 0-6 M15 13a3 3 0 1 0 0 6 3 3 0 0 0 0-6',
    24, 24, SVG_ICON_STROKE);
  { 물결 — 사인파 두 겹. 진행률이 아니라 <b>출렁임</b>을 뜻하는 자리에 쓴다
    (TWaveProgressBar). 'space-horizontal' 을 돌려쓰면 진행바와 구별되지 않는다. }
  TSvgIconRegistry.Add('wave',
    'M2 9c2.5-3 5-3 7.5 0s5 3 7.5 0 5-3 5 0 M2 16c2.5-3 5-3 7.5 0s5 3 7.5 0 5-3 5 0',
    24, 24, SVG_ICON_STROKE);
  { 노브 — 원 + 왼쪽 위를 가리키는 바늘 + 위아래 눈금. 'slider' 를 돌려쓰면 갤러리
    목록에서 슬라이더와 구별되지 않는다. }
  TSvgIconRegistry.Add('knob',
    'M12 5a7 7 0 1 0 0 14 7 7 0 0 0 0-14 M12 12l-3.5-3.5 M12 2v2 M12 20v2 M4 12H2 M22 12h-2',
    24, 24, SVG_ICON_STROKE);
  TSvgIconRegistry.Add('slider-range',
    'M3 12h18 M8 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6 M16 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6',
    24, 24, SVG_ICON_STROKE);

  { 정렬/배치 — 균등 간격(가로/세로 3바) + 페이지 중앙(단일 박스 + 중심축). }
  TSvgIconRegistry.Add('space-horizontal',
    'M2 3h3v18H2V3z M10.5 3h3v18h-3V3z M19 3h3v18h-3V3z');
end;

class constructor TSvgIconRegistry.Create;
begin
  FIcons := TObjectDictionary<string, TSvgIcon>.Create([doOwnsValues]);
  RegisterDefaultIcons;
end;

class destructor TSvgIconRegistry.Destroy;
begin
  FreeAndNil(FIcons);
end;


{ ---- SCSvgCanvas ---- }


{$REGION 'TSvgCanvas'}

constructor TSvgCanvas.Create(AWidth, AHeight: Integer);
begin
  inherited Create;

  FWidth := AWidth;
  FHeight := AHeight;
  FPath := TStringBuilder.Create;
  FImages := TList<TRegisteredImage>.Create;
  FWrittenImages := TStringList.Create;
  FBuilder := TSvgBuilder.Create(AWidth, AHeight, Format('0 0 %d %d', [AWidth, AHeight]));
  FMeasurer := TD2DCanvas.Create;
  FFontFamily := 'Segoe UI';
  FFontSize := 9;
end;

destructor TSvgCanvas.Destroy;
begin
  FreeAndNil(FMeasurer);
  FreeAndNil(FBuilder);
  FreeAndNil(FWrittenImages);
  FreeAndNil(FImages);
  FreeAndNil(FPath);

  inherited;
end;

procedure TSvgCanvas.AppendArc(ACx, ACy, AR, AStart, ASweep: Single);
begin
  var LSx := ACx + AR * Cos(AStart);
  var LSy := ACy + AR * Sin(AStart);
  var LEx := ACx + AR * Cos(AStart + ASweep);
  var LEy := ACy + AR * Sin(AStart + ASweep);

  { 경로가 비어 있으면 새 서브패스를 시작하고(M), 진행 중이면 시작점까지 직선으로 잇는다(L) —
    D2D 백엔드의 pckArc 처리와 같은 규약이다. }
  if FPath.Length = 0 then
  begin
    FPath.Append('M ').Append(SvgNum(LSx)).Append(' ').Append(SvgNum(LSy)).Append(' ');
  end
  else
  begin
    FPath.Append('L ').Append(SvgNum(LSx)).Append(' ').Append(SvgNum(LSy)).Append(' ');
  end;

  var LLargeArc := 0;
  if Abs(ASweep) > Pi then
  begin
    LLargeArc := 1;
  end;

  var LSweepFlag := 0;
  if ASweep > 0 then
  begin
    LSweepFlag := 1;
  end;

  FPath
    .Append('A ')
    .Append(SvgNum(AR))
    .Append(' ')
    .Append(SvgNum(AR))
    .Append(' 0 ')
    .Append(LLargeArc)
    .Append(' ')
    .Append(LSweepFlag)
    .Append(' ')
    .Append(SvgNum(LEx))
    .Append(' ')
    .Append(SvgNum(LEy))
    .Append(' ');
end;

function TSvgCanvas.AsSvg: string;
begin
  Result := FBuilder.ToString;
end;

function TSvgCanvas.BeginDraw: Boolean;
begin
  { 빌더에는 비우기 연산이 없으므로 새로 만든다 — 프레임마다 문서 하나. }
  FreeAndNil(FBuilder);
  FBuilder := TSvgBuilder.Create(FWidth, FHeight, Format('0 0 %d %d', [FWidth, FHeight]));
  FPath.Clear;

  // 새 문서에는 그림 정의가 아직 없다 — 처음 그릴 때 다시 싣는다(DrawImage 참조).
  FWrittenImages.Clear;
  FClipDepth := 0;
  FClipCounter := 0;
  FGlowCounter := 0;
  Result := True;
end;

procedure TSvgCanvas.BeginPath;
begin
  FPath.Clear;
end;

procedure TSvgCanvas.BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single);
begin
  FPath
    .Append('C ')
    .Append(SvgNum(ACX1))
    .Append(' ')
    .Append(SvgNum(ACY1))
    .Append(' ')
    .Append(SvgNum(ACX2))
    .Append(' ')
    .Append(SvgNum(ACY2))
    .Append(' ')
    .Append(SvgNum(AX))
    .Append(' ')
    .Append(SvgNum(AY))
    .Append(' ');
end;

procedure TSvgCanvas.Clear(const AColor: TColorArgb);
begin
  FillRect(RectF(0, 0, FWidth, FHeight), AColor);
end;

procedure TSvgCanvas.ClosePath;
begin
  FPath.Append('Z ');
end;

function TSvgCanvas.ColorText(const AColor: TColorArgb): string;
begin
  Result := Format('rgb(%d,%d,%d)', [AColor.R, AColor.G, AColor.B]);
end;

procedure TSvgCanvas.DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single);
begin
  FBuilder.AddLine(AX1, AY1, AX2, AY2, StrokeStyle(AColor, AWidth));
end;

{ ---- PNG 로 굽기 ----

  주의: <b>SVG 에 그림을 넣으려면 바이트가 필요하다.</b> 셀마다 사각형을 내는 방식은
  칸이 적은 열지도에는 맞지만 사진에 쓰면 도형이 수백만 개가 된다.
  그래서 <c>&lt;image&gt;</c> 와 data URI 를 쓴다.

  주의: <b>인코더를 끌어오지 않고 직접 쓴다.</b> <c>Vcl.Imaging</c> 을 물면 controls 패키지에
  vclimg 의존이 붙는데, PNG 는 <c>System.ZLib</c> 만 있으면 여기서 60줄이면 된다.
  BMP 가 더 짧지만 알파를 제대로 담지 못한다. }

function SvgCrc32(const AData: TBytes; AStart, ALen: Integer): Cardinal;
begin
  Result := $FFFFFFFF;

  for var I := AStart to AStart + ALen - 1 do
  begin
    Result := Result xor AData[I];

    for var B := 0 to 7 do
    begin
      if (Result and 1) <> 0 then
      begin
        Result := (Result shr 1) xor $EDB88320;
      end
      else
      begin
        Result := Result shr 1;
      end;
    end;
  end;

  Result := Result xor $FFFFFFFF;
end;

procedure SvgPutBE32(AStream: TStream; AValue: Cardinal);
begin
  var LB: array[0 .. 3] of Byte;
  LB[0] := Byte(AValue shr 24);
  LB[1] := Byte(AValue shr 16);
  LB[2] := Byte(AValue shr 8);
  LB[3] := Byte(AValue);
  AStream.WriteBuffer(LB[0], 4);
end;

{ 청크 하나 — 길이 · 종류 · 내용 · CRC(종류+내용). }
procedure SvgPngChunk(AStream: TStream; const AKind: AnsiString; const ABody: TBytes);
begin
  SvgPutBE32(AStream, Length(ABody));

  var LAll: TBytes;
  SetLength(LAll, 4 + Length(ABody));
  Move(AKind[1], LAll[0], 4);
  if Length(ABody) > 0 then
  begin
    Move(ABody[0], LAll[4], Length(ABody));
  end;

  AStream.WriteBuffer(LAll[0], Length(LAll));
  SvgPutBE32(AStream, SvgCrc32(LAll, 0, Length(LAll)));
end;

{ RGBA32(곱하지 않은 알파) 화소를 PNG 바이트로. }
function SvgPngEncode(AWidth, AHeight: Integer; const ARgba: TBytes): TBytes;
const
  CSIG: array[0 .. 7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);
begin
  var LOut := TMemoryStream.Create;
  try
    LOut.WriteBuffer(CSIG[0], 8);

    var LHdr: TBytes;
    SetLength(LHdr, 13);
    LHdr[0] := Byte(AWidth shr 24);  LHdr[1] := Byte(AWidth shr 16);
    LHdr[2] := Byte(AWidth shr 8);   LHdr[3] := Byte(AWidth);
    LHdr[4] := Byte(AHeight shr 24); LHdr[5] := Byte(AHeight shr 16);
    LHdr[6] := Byte(AHeight shr 8);  LHdr[7] := Byte(AHeight);
    LHdr[8] := 8;    { 채널당 8비트 }
    LHdr[9] := 6;    { 색 유형 6 = RGBA }
    LHdr[10] := 0;   { 압축 = deflate }
    LHdr[11] := 0;   { 필터 방식 }
    LHdr[12] := 0;   { 인터레이스 없음 }
    SvgPngChunk(LOut, 'IHDR', LHdr);

    { 주의: 행마다 <b>필터 바이트</b>가 앞에 붙는다. 빠뜨리면 그림이 비스듬히 밀린 것처럼 나온다.
      0(없음)을 쓰되, 윗행과 똑같은 행은 2(윗행과의 차)로 적어 0 만 남긴다 — 키워 구운 그림의
      되풀이되는 행이 거의 자리를 차지하지 않는다. }
    var LRaw: TBytes;
    SetLength(LRaw, AHeight * (1 + AWidth * 4));
    for var Y := 0 to AHeight - 1 do
    begin
      var LDst := Y * (1 + AWidth * 4);
      if (Y > 0) and CompareMem(@ARgba[Y * AWidth * 4], @ARgba[(Y - 1) * AWidth * 4], AWidth * 4) then
      begin
        // SetLength 가 0 으로 채워 두었다.
        LRaw[LDst] := 2;
        Continue;
      end;

      LRaw[LDst] := 0;
      Move(ARgba[Y * AWidth * 4], LRaw[LDst + 1], AWidth * 4);
    end;

    var LZip: TBytes;
    ZCompress(LRaw, LZip);
    SvgPngChunk(LOut, 'IDAT', LZip);
    SvgPngChunk(LOut, 'IEND', nil);

    SetLength(Result, LOut.Size);
    LOut.Position := 0;
    LOut.ReadBuffer(Result[0], Length(Result));
  finally
    LOut.Free;
  end;
end;

{ 화소 경계를 지키는 그림의 화소 하나를 가로·세로 몇 개로 늘려 구울지. ACellW·ACellH 는 화소 하나가 문서에 놓이는 크기.
  주의: image-rendering 을 무시하고 늘 보간해 늘이는 뷰어가 있다(Direct2D 의 SVG 문서에는 보간을 정하는 길이 없다).
  놓일 크기만큼 미리 키워 구우면 뷰어가 늘일 일이 없어 경계가 번지지 않는다. }
procedure SvgPixelRepeats(AWidth, AHeight: Integer; ACellW, ACellH: Double; out ARepeatX, ARepeatY: Integer);
const
  { 키운 뒤의 화소 수 한도. 넘으면 덜 키운다. }
  MAX_ENLARGED_PIXELS = 4 * 1024 * 1024;
begin
  // 크기가 음수거나 NaN 인 것까지 키우지 않는 쪽으로 보낸다.
  ARepeatX := 1;
  if ACellW > 1 then
  begin
    ARepeatX := Ceil(Min(ACellW, 4096) - 0.01);
  end;

  ARepeatY := 1;
  if ACellH > 1 then
  begin
    ARepeatY := Ceil(Min(ACellH, 4096) - 0.01);
  end;

  while (Int64(AWidth) * AHeight * ARepeatX * ARepeatY > MAX_ENLARGED_PIXELS) and (ARepeatX * ARepeatY > 1) do
  begin
    if ARepeatX >= ARepeatY then
    begin
      Dec(ARepeatX);
    end
    else
    begin
      Dec(ARepeatY);
    end;
  end;
end;

{ RGBA32(곱하지 않은 알파) 화소를, 화소마다 ARepeatX x ARepeatY 개로 늘려 PNG data URI 로. }
function SvgPngDataUri(AWidth, AHeight: Integer; const APixels: TBytes; ARepeatX, ARepeatY: Integer): string;
begin
  var LPixels := APixels;
  if (ARepeatX > 1) or (ARepeatY > 1) then
  begin
    var LRowBytes := AWidth * ARepeatX * 4;
    LPixels := nil;
    SetLength(LPixels, NativeInt(LRowBytes) * AHeight * ARepeatY);

    var LSource := PCardinal(APixels);
    for var Y := 0 to AHeight - 1 do
    begin
      var LRowStart := PByte(LPixels) + NativeInt(Y) * ARepeatY * LRowBytes;
      var LTarget := PCardinal(LRowStart);
      for var X := 0 to AWidth - 1 do
      begin
        for var I := 1 to ARepeatX do
        begin
          LTarget^ := LSource^;
          Inc(LTarget);
        end;

        Inc(LSource);
      end;

      for var I := 1 to ARepeatY - 1 do
      begin
        Move(LRowStart^, (LRowStart + NativeInt(I) * LRowBytes)^, LRowBytes);
      end;
    end;
  end;

  Result := 'data:image/png;base64,' +
    TNetEncoding.Base64String.EncodeBytesToString(SvgPngEncode(AWidth * ARepeatX, AHeight * ARepeatY, LPixels));
end;

function TSvgCanvas.CreateImage(AWidth, AHeight: Integer; APixels: PByte;
  AStride: Integer; AFormat: TCanvasPixelFormat): TCanvasImage;
begin
  Result := 0;

  if (AWidth <= 0) or (AHeight <= 0) or (APixels = nil) then
  begin
    Exit;
  end;

  { 어떤 형식으로 받든 RGBA32(곱하지 않은 알파)로 맞춘다 — PNG 가 그 순서다. }
  var LRgba: TBytes;
  SetLength(LRgba, AWidth * AHeight * 4);

  for var Y := 0 to AHeight - 1 do
  begin
    var LSrc := APixels;
    Inc(LSrc, NativeInt(AStride) * Y);

    var LDst := Y * AWidth * 4;

    for var X := 0 to AWidth - 1 do
    begin
      var LR: Byte := 0;
      var LG: Byte := 0;
      var LB: Byte := 0;
      var LA: Byte := 255;

      case AFormat of
        scpfBgra32, scpfPBgra32:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
            LA := LSrc^; Inc(LSrc);
          end;
        scpfRgba32:
          begin
            LR := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LB := LSrc^; Inc(LSrc);
            LA := LSrc^; Inc(LSrc);
          end;
        scpfBgr24:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
          end;
        scpfRgb24:
          begin
            LR := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LB := LSrc^; Inc(LSrc);
          end;
        scpfGray8:
          begin
            LR := LSrc^;
            LG := LR;
            LB := LR;
            Inc(LSrc);
          end;
        { 넷째 바이트는 알파가 아니라 버리는 칸이다 — 읽지 않고 불투명으로 둔다. }
        scpfBgrx32:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
            Inc(LSrc);
          end;
      end;

      { 주의: PNG 는 <b>곱하지 않은</b> 알파다 — 곱해져 온 것은 되돌린다. }
      if (AFormat = scpfPBgra32) and (LA <> 0) and (LA <> 255) then
      begin
        LR := Byte(Min(255, LR * 255 div LA));
        LG := Byte(Min(255, LG * 255 div LA));
        LB := Byte(Min(255, LB * 255 div LA));
      end;

      LRgba[LDst] := LR;
      LRgba[LDst + 1] := LG;
      LRgba[LDst + 2] := LB;
      LRgba[LDst + 3] := LA;
      Inc(LDst, 4);
    end;
  end;

  var LImage: TRegisteredImage;
  LImage.Width := AWidth;
  LImage.Height := AHeight;
  LImage.Pixels := LRgba;
  FImages.Add(LImage);

  { 손잡이는 1부터 — 0 이 「없음」이다. }
  Result := FImages.Count;
end;

procedure TSvgCanvas.ReleaseImage(AImage: TCanvasImage);
begin
  if (AImage <= 0) or (AImage > FImages.Count) then
  begin
    Exit;
  end;

  { 주의: 칸을 지우지 않고 비운다 — 지우면 뒤 손잡이가 밀려 다른 그림을 가리킨다(TD2DCanvas 와 같다). }
  FImages[AImage - 1] := Default(TRegisteredImage);
end;

{ 지금 열린 그룹 안에서 그리는 것이 문서에 놓이는 배율. }
function TSvgCanvas.CurrentScale: TPointF;
begin
  Result := TPointF.Create(1, 1);
  if FClipDepth > 0 then
  begin
    Result := FGroupScales[FClipDepth - 1];
  end;
end;

{ <g> 를 연 뒤에 부른다. 배율은 바깥 그룹의 것에 곱한다. }
procedure TSvgCanvas.GroupOpened(AScaleX, AScaleY: Single);
begin
  var LScale := CurrentScale;
  if FClipDepth >= Length(FGroupScales) then
  begin
    SetLength(FGroupScales, FClipDepth + 8);
  end;

  FGroupScales[FClipDepth] := TPointF.Create(LScale.X * AScaleX, LScale.Y * AScaleY);
  Inc(FClipDepth);
end;

procedure TSvgCanvas.DrawImage(AImage: TCanvasImage; const ARect: TRectF;
  AOpacity: Single; ASmooth: Boolean);
begin
  if (AImage <= 0) or (AImage > FImages.Count) then
  begin
    Exit;
  end;

  var LImage := FImages[AImage - 1];
  if Length(LImage.Pixels) = 0 then
  begin
    Exit;
  end;

  { 주의: <c>preserveAspectRatio="none"</c> — 사각형에 맞추라는 계약이다. 빼면 뷰어가
    비율을 지키느라 <b>여백을 넣거나 잘라</b> 다른 백엔드와 그림이 달라진다. }
  var LRender := 'auto';
  if not ASmooth then
  begin
    LRender := 'pixelated';
  end;

  var LOpacity := '';
  if AOpacity < 0.999 then
  begin
    LOpacity := Format(' opacity="%.3f"', [AOpacity], TFormatSettings.Invariant);
  end;

  { 주의: 그림 데이터는 처음 그릴 때 한 번만 싣고(1x1 단위 <image>), 그 뒤로는 <use> 로 늘려 놓는다 — 그릴 때마다
    base64 를 다시 실으면 한 번 등록해 여러 번 그리는 타일 채우기에서 200KB 그림 50장이 13MB SVG 가 됐다.
    데이터는 xlink:href 로 한 번만 적는다 — 1.1 소비자도 브라우저도 읽고, href 와 둘 다 적으면 두 배가 된다. 짧은
    <use> 의 참조는 SVG 2(href)와 1.1(xlink:href)을 함께 적는다 — 1.1 소비자는 href 만 있으면 그림을 조용히 뺀다.
    화소 경계를 지키며 확대할 때는 배율마다 한 벌씩 싣는다(SvgPixelRepeats 참조). }
  var LRepeatX := 1;
  var LRepeatY := 1;
  if not ASmooth then
  begin
    var LScale := CurrentScale;
    SvgPixelRepeats(LImage.Width, LImage.Height, ARect.Width * LScale.X / LImage.Width,
      ARect.Height * LScale.Y / LImage.Height, LRepeatX, LRepeatY);
  end;

  var LId := 'scimg' + IntToStr(AImage);
  if (LRepeatX > 1) or (LRepeatY > 1) then
  begin
    LId := LId + Format('x%dx%d', [LRepeatX, LRepeatY]);
  end;

  if FWrittenImages.IndexOf(LId) < 0 then
  begin
    FBuilder.AddRaw('<defs><image id="' + LId + '" width="1" height="1" preserveAspectRatio="none" xlink:href="' +
      SvgPngDataUri(LImage.Width, LImage.Height, LImage.Pixels, LRepeatX, LRepeatY) + '"/></defs>');
    FWrittenImages.Add(LId);
  end;

  FBuilder.AddRaw(Format(
    '<use transform="matrix(%.3f 0 0 %.3f %.3f %.3f)" image-rendering="%s"%s href="#%s" xlink:href="#%s"/>',
    [ARect.Width, ARect.Height, ARect.Left, ARect.Top, LRender, LOpacity, LId, LId], TFormatSettings.Invariant));
end;

{ 미리 곱한 색을 곱하지 않은 색으로 되돌린다 — SVG 의 fill-opacity 도 PNG 도 곱하지 않은 색을 받는다. }
function UnpremultipliedColor(const AColor: TColorArgb): TColorArgb;
begin
  var LAlpha: Integer := AColor.A;
  if LAlpha = 255 then
  begin
    Exit(AColor);
  end;
  if LAlpha = 0 then
  begin
    Exit(argbNone);
  end;

  var LHalf := LAlpha div 2;
  Result := TColorArgb.FromARGB(LAlpha,
    Min(255, (AColor.R * 255 + LHalf) div LAlpha),
    Min(255, (AColor.G * 255 + LHalf) div LAlpha),
    Min(255, (AColor.B * 255 + LHalf) div LAlpha));
end;

procedure TSvgCanvas.DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>; AGridW, AGridH: Integer; ASmooth: Boolean);
const
  { 이보다 많은 칸은 사각형 대신 그림 한 장으로 쓴다. 사각형 하나가 90자쯤이라 이 수에서 400KB 안팎이다. }
  MAX_CELL_RECTS = 4096;
begin
  if (AGridW <= 0) or (AGridH <= 0) or (Length(ARgba) < AGridW * AGridH) then
  begin
    Exit;
  end;

  if not (ARect.Width > 0) or not (ARect.Height > 0) then
  begin
    Exit;
  end;

  { 완전히 투명한 칸은 세지도 쓰지도 않는다 — 점 구름은 거의 모든 칸이 투명하다. }
  var LCellCount := AGridW * AGridH;
  var LVisibleCount := 0;
  for var I := 0 to LCellCount - 1 do
  begin
    if ARgba[I].A <> 0 then
    begin
      Inc(LVisibleCount);
    end;
  end;

  if LVisibleCount = 0 then
  begin
    Exit;
  end;

  { 칸이 적은 격자(열지도)는 벡터로 둔다 — image-rendering 을 모르는 뷰어에서도 칸 경계가 또렷하다.
    보간(ASmooth)은 사각형으로 나타낼 수 없으므로 칸 수와 상관없이 그림으로 쓴다. }
  var LCellW := ARect.Width / AGridW;
  var LCellH := ARect.Height / AGridH;
  if not ASmooth and (LVisibleCount <= MAX_CELL_RECTS) then
  begin
    for var I := 0 to LCellCount - 1 do
    begin
      if ARgba[I].A <> 0 then
      begin
        FBuilder.AddRect(ARect.Left + I mod AGridW * LCellW, ARect.Top + I div AGridW * LCellH, LCellW, LCellH,
          FillStyle(UnpremultipliedColor(ARgba[I])));
      end;
    end;

    Exit;
  end;

  var LPixels: TBytes;
  SetLength(LPixels, LCellCount * 4);
  for var I := 0 to LCellCount - 1 do
  begin
    var LColor := UnpremultipliedColor(ARgba[I]);
    LPixels[I * 4] := LColor.R;
    LPixels[I * 4 + 1] := LColor.G;
    LPixels[I * 4 + 2] := LColor.B;
    LPixels[I * 4 + 3] := LColor.A;
  end;

  var LRender := 'auto';
  var LRepeatX := 1;
  var LRepeatY := 1;
  if not ASmooth then
  begin
    LRender := 'pixelated';
    var LScale := CurrentScale;
    SvgPixelRepeats(AGridW, AGridH, LCellW * LScale.X, LCellH * LScale.Y, LRepeatX, LRepeatY);
  end;

  { 주의: CreateImage 로 등록하지 않는다 — 한 번 그리고 마는 화소라, 등록하면 다시 그릴 때마다 FImages 에 쌓인다.
    참조는 xlink:href 하나만 적는다. 1.1 소비자도 브라우저도 읽고, 둘 다 적으면 그림 데이터가 두 번 실린다. }
  FBuilder.AddRaw(
    '  <image x="' + SvgNum(ARect.Left) + '" y="' + SvgNum(ARect.Top) +
    '" width="' + SvgNum(ARect.Width) + '" height="' + SvgNum(ARect.Height) +
    '" preserveAspectRatio="none" image-rendering="' + LRender + '" xlink:href="' +
    SvgPngDataUri(AGridW, AGridH, LPixels, LRepeatX, LRepeatY) + '"/>');
end;

procedure TSvgCanvas.DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment; AAngle: Single);
const
  ANCHORS: array[TAlignment] of TSvgTextAnchor = (taStart, taEnd, taMiddle);
begin
  var LWeight := fwNormal;
  if FFontBold then
  begin
    LWeight := fwBold;
  end;

  var LStyle := sfsNormal;
  if FFontItalic then
  begin
    LStyle := sfsItalic;
  end;

  var LTransform := '';
  if AAngle <> 0 then
  begin
    { D2D 백엔드와 같이 (AX, AY) 를 고정점으로 회전한다 — SVG rotate 도 시계방향 도(degree). }
    LTransform := SvgRotate(AAngle, AX, AY);
  end;

  { 주의: 베이스 규약은 AY 가 상단(top)이고 SVG 의 y 는 베이스라인이다. dominant-baseline 에 맡기지 않고 자리를
    계산해 적는다 — 엑셀·워드는 그 속성을 무시해 모든 글이 한 줄만큼 위로 올라간다. }
  FMeasurer.SetFont(FFontFamily, FFontSize, FFontBold, FFontItalic);
  var LLineHeight, LBaseline: Single;
  FMeasurer.MeasureTextLine(LLineHeight, LBaseline, AText);
  var LLength: Single := 0;
  if FFitTextLength then
  begin
    LLength := FMeasurer.MeasureText(AText).Width;
  end;

  FBuilder.AddText(AX, AY + LBaseline, AText, FontPx, FillStyle(AColor), FFontFamily, ANCHORS[AAlign], LWeight, LStyle, sbAuto,
    LTransform, LLength);
end;

procedure TSvgCanvas.DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
  AUnderline, AStrikeOut: Boolean);
begin
  if ARect.IsEmpty then
  begin
    Exit;
  end;

  { 글자는 DrawTextRect 가 ARect 로 자르므로 빛은 그 둘레 세 배까지다. 필터의 기본 영역(+10%)은 빛을 자른다. }
  var LReach := ABlur * 3;
  var LFilter := Format('<filter id="glow%d" filterUnits="userSpaceOnUse" x="%s" y="%s" width="%s" height="%s" ' +
    'color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="%s" result="light"/>',
    [FGlowCounter, SvgNum(ARect.Left - LReach), SvgNum(ARect.Top - LReach), SvgNum(ARect.Width + LReach * 2),
     SvgNum(ARect.Height + LReach * 2), SvgNum(ABlur)]);

  { 세기: 정수 몫만큼 겹치고 나머지는 옅은 한 겹 — D2D 와 같은 합성이다. }
  LFilter := LFilter + '<feComponentTransfer in="light" result="rest"><feFuncA type="linear" slope="' +
    SvgNum(Frac(AIntensity)) + '"/></feComponentTransfer><feMerge>';
  for var I := 1 to Trunc(AIntensity) do
  begin
    LFilter := LFilter + '<feMergeNode in="light"/>';
  end;
  FBuilder.AddDef(LFilter + '<feMergeNode in="rest"/></feMerge></filter>');

  FBuilder.AddRaw(Format('  <g filter="url(#glow%d)">', [FGlowCounter]));
  Inc(FGlowCounter);
  GroupOpened(1, 1);
  try
    DrawTextRect(ARect, AText, AAlignment, AGlowColor, AAlpha, APadding, ATrimming, AUnderline, AStrikeOut);
  finally
    PopClip;
  end;
end;

procedure TSvgCanvas.EndDraw;
begin
  { D2D 의 클립 스택 방어와 같은 취지 — 짝이 안 맞는 PushClip 을 문서 끝에서 강제로 닫는다.
    닫지 않으면 <g> 가 열린 채 남아 문서 자체가 깨진다. }
  while FClipDepth > 0 do
  begin
    FBuilder.EndGroup;
    Dec(FClipDepth);
  end;
end;

procedure TSvgCanvas.FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb);
begin
  FBuilder.AddCircle(ACX, ACY, AR, FillStyle(AColor));
end;

procedure TSvgCanvas.FillPath(const AColor: TColorArgb);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  FBuilder.AddPath(LData, FillStyle(AColor));
end;

procedure TSvgCanvas.FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  var LStyle := TSvgStyle.Default;
  LStyle.Fill := GradientRef(AColor1, AColor2, ABounds, AVertical);
  FBuilder.AddPath(LData, LStyle);
end;

procedure TSvgCanvas.FillRect(const ARect: TRectF; const AColor: TColorArgb);
begin
  FBuilder.AddRect(ARect.Left, ARect.Top, ARect.Width, ARect.Height, FillStyle(AColor));
end;

procedure TSvgCanvas.FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb; AVertical: Boolean);
begin
  var LStyle := TSvgStyle.Default;
  LStyle.Fill := GradientRef(AColor1, AColor2, ARect, AVertical);
  FBuilder.AddRect(ARect.Left, ARect.Top, ARect.Width, ARect.Height, LStyle);
end;

function TSvgCanvas.FillStyle(const AColor: TColorArgb): TSvgStyle;
begin
  Result := TSvgStyle.Default;
  Result.Fill := ColorText(AColor);
  Result.FillOpacity := AColor.AlphaF;
  Result.Stroke := '';
end;

function TSvgCanvas.FontPx: Single;
begin
  { pt → px em 높이. D2D 백엔드가 IDWriteTextFormat 에 넘기는 환산과 같아야 글자 크기가 맞는다. }
  Result := FFontSize * 96 / 72;
end;

function TSvgCanvas.GradientRef(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean): string;
begin
  var LX1 := ABounds.Left;
  var LY1 := ABounds.Top;
  var LX2 := ABounds.Left;
  var LY2 := ABounds.Bottom;
  if not AVertical then
  begin
    LX2 := ABounds.Right;
    LY2 := ABounds.Top;
  end;

  { AddLinearGradient 는 id 가 아니라 이미 'url(#id)' 형태의 참조를 돌려준다 — 여기서 다시
    감싸면 url(#url(#id)) 가 되어 뷰어가 그라디언트를 못 찾고 도형이 검게 칠해진다. }
  Result := FBuilder
    .AddLinearGradient(LX1, LY1, LX2, LY2, [
      TSvgGradientStop.Create(0, ColorText(AColor1), AColor1.AlphaF),
      TSvgGradientStop.Create(1, ColorText(AColor2), AColor2.AlphaF)]
    );
end;

procedure TSvgCanvas.LineTo(AX, AY: Single);
begin
  FPath.Append('L ').Append(SvgNum(AX)).Append(' ').Append(SvgNum(AY)).Append(' ');
end;

procedure TSvgCanvas.SetBoldWeight(AWeight: Integer);
begin
  inherited;
  FMeasurer.BoldWeight := BoldWeight;
end;

function TSvgCanvas.GetFontMetrics: TFontMetrics;
begin
  FMeasurer.SetFont(FFontFamily, FFontSize, FFontBold, FFontItalic);
  Result := FMeasurer.GetFontMetrics;
end;

function TSvgCanvas.LeadingAbove(const AText: string): Single;
begin
  FMeasurer.SetFont(FFontFamily, FFontSize, FFontBold, FFontItalic);
  Result := FMeasurer.LeadingAbove(AText);
end;

function TSvgCanvas.MeasureText(const AText: string): TSizeF;
begin
  { 래스터 백엔드와 같은 DirectWrite 엔진 — 렌더타깃 없이 레이아웃만 만든다(클래스 주석 참조). }
  FMeasurer.SetFont(FFontFamily, FFontSize, FFontBold, FFontItalic);
  Result := FMeasurer.MeasureText(AText);
end;

procedure TSvgCanvas.MoveTo(AX, AY: Single);
begin
  FPath.Append('M ').Append(SvgNum(AX)).Append(' ').Append(SvgNum(AY)).Append(' ');
end;

procedure TSvgCanvas.PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single);
begin
  { 완전한 원(|sweep|≥2π)은 SVG 호 1개로 표현할 수 없다(시작점=끝점이라 축퇴) — 반원 2개로 나눈다. }
  if Abs(ASweepRad) >= 2 * Pi - 1E-4 then
  begin
    var LHalf := Pi;
    if ASweepRad < 0 then
    begin
      LHalf := -Pi;
    end;

    AppendArc(ACx, ACy, AR, AStartRad, LHalf);
    AppendArc(ACx, ACy, AR, AStartRad + LHalf, LHalf);
    Exit;
  end;

  AppendArc(ACx, ACy, AR, AStartRad, ASweepRad);
end;

function TSvgCanvas.PathData: string;
begin
  Result := FPath.ToString;
end;

procedure TSvgCanvas.PopClip;
begin
  if FClipDepth <= 0 then
  begin
    Exit;
  end;

  FBuilder.EndGroup;
  Dec(FClipDepth);
end;

procedure TSvgCanvas.PushClip(const ARect: TRectF);
begin
  var LId := Format('clip%d', [FClipCounter]);
  Inc(FClipCounter);

  FBuilder.AddDef(Format('<clipPath id="%s"><rect x="%s" y="%s" width="%s" height="%s"/></clipPath>',
    [LId, SvgNum(ARect.Left), SvgNum(ARect.Top), SvgNum(ARect.Width), SvgNum(ARect.Height)]));

  { BeginGroup 은 transform/id/opacity 만 다루므로 clip-path 속성은 직접 넣는다. }
  FBuilder.AddRaw(Format('  <g clip-path="url(#%s)">', [LId]));
  GroupOpened(1, 1);
end;

procedure TSvgCanvas.PushClipPath;
begin
  var LData := PathData;

  { 주의: 경로가 비어도 그룹은 연다 — 뒤따르는 PopClip 이 남의 그룹을 닫으면 그 뒤로
    클립이 통째로 한 칸씩 밀린다. 짝 맞추기는 성공 여부와 무관하다.
    clip-path 를 안 붙인 <g> 는 아무것도 자르지 않으므로 그림은 그대로다. }
  if LData = '' then
  begin
    FBuilder.AddRaw('  <g>');
    GroupOpened(1, 1);
    Exit;
  end;

  var LId := Format('clip%d', [FClipCounter]);
  Inc(FClipCounter);

  FBuilder.AddDef(Format('<clipPath id="%s"><path d="%s"/></clipPath>', [LId, LData]));

  { BeginGroup 은 transform/id/opacity 만 다루므로 clip-path 속성은 직접 넣는다. }
  FBuilder.AddRaw(Format('  <g clip-path="url(#%s)">', [LId]));
  GroupOpened(1, 1);
end;

{ 주의: SVG 는 Y 가 아래로 가는 화면 좌표계라 PDF 와 달리 <b>켤레(뒤집기)가 필요 없다</b> —
  matrix(a,b,c,d,e,f) 의 성분 순서도 TMatrix 와 그대로 같다.
  주의: 클립과 같은 <g> 스택을 쓴다(계약: 연 순서의 역순으로 닫을 것). }
procedure TSvgCanvas.PushTransform(const AMatrix: TMatrix);
begin
  FBuilder.AddRaw(Format('  <g transform="matrix(%s,%s,%s,%s,%s,%s)">',
    [SvgNum(AMatrix.M11), SvgNum(AMatrix.M12), SvgNum(AMatrix.M21),
     SvgNum(AMatrix.M22), SvgNum(AMatrix.DX), SvgNum(AMatrix.DY)]));
  GroupOpened(Hypot(AMatrix.M11, AMatrix.M12), Hypot(AMatrix.M21, AMatrix.M22));
end;

procedure TSvgCanvas.PopTransform;
begin
  PopClip;
end;

procedure TSvgCanvas.SaveToFile(const APath: string);
begin
  TAtomicFile.WriteAllText(APath, AsSvg, True);
end;

procedure TSvgCanvas.SetFont(const AFamily: string; ASize: Single; ABold: Boolean; AItalic: Boolean);
begin
  FFontFamily := AFamily;
  FFontSize := ASize;
  FFontBold := ABold;
  FFontItalic := AItalic;
end;

function TSvgCanvas.FontFamily: string;
begin
  Result := FFontFamily;
end;

function TSvgCanvas.FontSize: Single;
begin
  Result := FFontSize;
end;

function TSvgCanvas.FontBold: Boolean;
begin
  Result := FFontBold;
end;

function TSvgCanvas.FontItalic: Boolean;
begin
  Result := FFontItalic;
end;

procedure TSvgCanvas.StrokePath(const AColor: TColorArgb; AWidth: Single);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  FBuilder.AddPath(LData, StrokeStyle(AColor, AWidth));
end;

procedure TSvgCanvas.StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  var LDashes := '6 4';
  if ADotted then
  begin
    LDashes := '1 3';
  end;

  FBuilder.AddPath(LData, StrokeStyle(AColor, AWidth, LDashes));
end;

procedure TSvgCanvas.StrokePathEx(const AColor: TColorArgb; AWidth: Single;
  const AStroke: TStrokeStyle);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  if Length(AStroke.DashPattern) = 0 then
  begin
    FBuilder.AddPath(LData, StrokeStyle(AColor, AWidth));
    Exit;
  end;

  { 주의: DashPattern 은 <b>선 굵기의 배수</b>이고 stroke-dasharray 는 <b>사용자 단위</b>다 —
    굵기를 곱하지 않으면 굵은 선에서 대시가 촘촘해져 실선처럼 보인다. }
  var LDashes := '';
  for var I := 0 to High(AStroke.DashPattern) do
  begin
    if LDashes <> '' then
    begin
      LDashes := LDashes + ' ';
    end;

    LDashes := LDashes + SvgNum(AStroke.DashPattern[I] * AWidth);
  end;

  FBuilder.AddPath(LData, StrokeStyle(AColor, AWidth, LDashes));
end;

procedure TSvgCanvas.StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean; AWidth: Single);
begin
  var LData := PathData;
  if LData = '' then
  begin
    Exit;
  end;

  var LStyle := TSvgStyle.Default;
  LStyle.Fill := 'none';
  LStyle.Stroke := GradientRef(AColor1, AColor2, ABounds, AVertical);
  LStyle.StrokeWidth := AWidth;
  FBuilder.AddPath(LData, LStyle);
end;

procedure TSvgCanvas.StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
begin
  FBuilder.AddRect(ARect.Left, ARect.Top, ARect.Width, ARect.Height,
    StrokeStyle(AColor, AWidth));
end;

function TSvgCanvas.StrokeStyle(const AColor: TColorArgb; AWidth: Single; const ADashArray: string): TSvgStyle;
begin
  Result := TSvgStyle.Default;
  Result.Fill := 'none';
  Result.Stroke := ColorText(AColor);
  Result.StrokeOpacity := AColor.AlphaF;
  Result.StrokeWidth := AWidth;
  Result.StrokeDashArray := ADashArray;
end;
{$ENDREGION}


{ ---- SCSvgGraphic ---- }


destructor TSvgGraphic.Destroy;
begin
  FreeAndNil(FCacheBmp);
  inherited;
end;

function TSvgGraphic.GetTransparent: Boolean;
begin
  Result := True;
end;

procedure TSvgGraphic.SetTransparent(AValue: Boolean);
begin
end;

procedure TSvgGraphic.InvalidateCache;
begin
  FreeAndNil(FCacheBmp);
  FCacheW := 0;
  FCacheH := 0;
end;

procedure TSvgGraphic.ParseSize;
begin
  SvgNaturalSize(string(FSvg), FWidth, FHeight);
end;

procedure TSvgGraphic.Draw(ACanvas: TCanvas; const ARect: TRect);
const
  MAX_RENDER_DIM = 4096;   // 렌더 버퍼 각 변 상한(px) — 무제한 요청 시 메모리 폭주 방지(8000×8000=256MB 급)
begin
  if FSvg = '' then
  begin
    Exit;
  end;

  var LW := ARect.Width;
  var LH := ARect.Height;
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  { 렌더 치수를 상한으로 클램프(종횡비 유지) — 초과분은 렌더 후 StretchDraw 로 확대 }
  var LRenderW := LW;
  var LRenderH := LH;
  if LRenderW > MAX_RENDER_DIM then
  begin
    LRenderH := MulDiv(LRenderH, MAX_RENDER_DIM, LRenderW);
    LRenderW := MAX_RENDER_DIM;
  end;

  if LRenderH > MAX_RENDER_DIM then
  begin
    LRenderW := MulDiv(LRenderW, MAX_RENDER_DIM, LRenderH);
    LRenderH := MAX_RENDER_DIM;
  end;

  if LRenderW < 1 then
  begin
    LRenderW := 1;
  end;

  if LRenderH < 1 then
  begin
    LRenderH := 1;
  end;

  { 같은 크기 재요청이면 캐시 재사용 — 매 Paint 풀 벡터 렌더 회피. SVG 변경 시 InvalidateCache 로 무효화 }
  if not Assigned(FCacheBmp) or (FCacheW <> LRenderW) or (FCacheH <> LRenderH) then
  begin
    var LBuf: TArray<Cardinal>;
    if not RenderSvgToBuffer(FSvg, LRenderW, LRenderH, LBuf) then
    begin
      Exit;
    end;

    if not Assigned(FCacheBmp) then
    begin
      FCacheBmp := TBitmap.Create;
    end;

    FCacheBmp.PixelFormat := pf32bit;
    FCacheBmp.SetSize(LRenderW, LRenderH);
    FCacheBmp.AlphaFormat := afPremultiplied;   // 버퍼는 BGRA premultiplied(D2D 동일) → 알파 블렌딩
    for var Y := 0 to LRenderH - 1 do
    begin
      Move(LBuf[Y * LRenderW], PCardinal(FCacheBmp.ScanLine[Y])^, LRenderW * SizeOf(Cardinal));
    end;

    FCacheW := LRenderW;
    FCacheH := LRenderH;
  end;

  if (LRenderW = LW) and (LRenderH = LH) then
  begin
    ACanvas.Draw(ARect.Left, ARect.Top, FCacheBmp);
  end
  else
  begin
    ACanvas.StretchDraw(ARect, FCacheBmp);   // 클램프된 버퍼를 요청 크기로 확대
  end;
end;

function TSvgGraphic.GetEmpty: Boolean;
begin
  Result := FSvg = '';
end;

function TSvgGraphic.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TSvgGraphic.GetHeight: Integer;
begin
  Result := FHeight;
end;

procedure TSvgGraphic.SetWidth(AValue: Integer);
begin
  if AValue > 0 then
  begin
    FWidth := AValue;
  end;
end;

procedure TSvgGraphic.SetHeight(AValue: Integer);
begin
  if AValue > 0 then
  begin
    FHeight := AValue;
  end;
end;

procedure TSvgGraphic.Assign(ASource: TPersistent);
begin
  if ASource is TSvgGraphic then
  begin
    FSvg := TSvgGraphic(ASource).FSvg;
    FWidth := TSvgGraphic(ASource).FWidth;
    FHeight := TSvgGraphic(ASource).FHeight;
    InvalidateCache;   // SVG 데이터가 바뀌었으므로 렌더 캐시 무효화
    Changed(Self);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TSvgGraphic.LoadFromStream(AStream: TStream);
begin
  var LSize := AStream.Size - AStream.Position;
  SetLength(FSvg, LSize);
  if LSize > 0 then
  begin
    AStream.ReadBuffer(FSvg[1], LSize);
  end;

  { UTF-8 BOM 제거 }
  if (LSize >= 3) and (Byte(FSvg[1]) = $EF) and (Byte(FSvg[2]) = $BB) and (Byte(FSvg[3]) = $BF) then
  begin
    Delete(FSvg, 1, 3);
  end;

  ParseSize;
  InvalidateCache;   // SVG 데이터가 바뀌었으므로 렌더 캐시 무효화
  Changed(Self);
end;

procedure TSvgGraphic.SaveToStream(AStream: TStream);
begin
  if FSvg <> '' then
  begin
    AStream.WriteBuffer(FSvg[1], Length(FSvg));
  end;
end;

procedure TSvgGraphic.LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE);
begin
  // SVG 는 표준 클립보드 포맷이 없어 미지원(무시).
end;

procedure TSvgGraphic.SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE);
begin
  // 미지원.
  AData := 0;
  APalette := 0;
end;


initialization
  { Vcl.Svg }

  GSvgFmt := TFormatSettings.Invariant;   // '.' 소수점 고정 — SVG 숫자 로케일 독립

  { Vcl.Svg }

  TPicture.RegisterFileFormat('svg', 'SVG 이미지', TSvgGraphic);


finalization
  { Vcl.Svg }

  TPicture.UnregisterGraphicClass(TSvgGraphic);


end.
