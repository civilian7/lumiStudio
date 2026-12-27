unit Vcl.Graphics;

{ The graphic types SC is written around, for MoonCompiler (FPC). Not a VCL:
  SC's controls draw with Direct2D; these are the data and raster types its
  code passes around.

  - TColor and friends from System.UITypes (Delphi's encoding: $00BBGGRR, a
    system color is clSystemColor or COLOR_xxx, clNone, clDefault), the cl*
    constants, ColorToRGB and the color names;
  - TFont: name, size or height, style, color and the scale it is measured
    at, with OnChange. SC turns it into DirectWrite formats; a GDI canvas
    makes an HFONT of it;
  - TBitmap: a GDI DIB section (bottom-up as Delphi's: ScanLine[0] is the
    top row, rows step back in memory) used as a pixel buffer, with a GDI
    TCanvas (Font, Brush, Pen, text, rectangles, lines, ellipses, Draw). }

interface

uses
  Winapi.Windows, Classes, SysUtils, Math, export System.UITypes;

const
  clSystemColor = TColor($FF000000);

  clScrollBar = TColor(clSystemColor or COLOR_SCROLLBAR);
  clBackground = TColor(clSystemColor or COLOR_BACKGROUND);
  clActiveCaption = TColor(clSystemColor or COLOR_ACTIVECAPTION);
  clInactiveCaption = TColor(clSystemColor or COLOR_INACTIVECAPTION);
  clMenu = TColor(clSystemColor or COLOR_MENU);
  clWindow = TColor(clSystemColor or COLOR_WINDOW);
  clWindowFrame = TColor(clSystemColor or COLOR_WINDOWFRAME);
  clMenuText = TColor(clSystemColor or COLOR_MENUTEXT);
  clWindowText = TColor(clSystemColor or COLOR_WINDOWTEXT);
  clCaptionText = TColor(clSystemColor or COLOR_CAPTIONTEXT);
  clActiveBorder = TColor(clSystemColor or COLOR_ACTIVEBORDER);
  clInactiveBorder = TColor(clSystemColor or COLOR_INACTIVEBORDER);
  clAppWorkSpace = TColor(clSystemColor or COLOR_APPWORKSPACE);
  clHighlight = TColor(clSystemColor or COLOR_HIGHLIGHT);
  clHighlightText = TColor(clSystemColor or COLOR_HIGHLIGHTTEXT);
  clBtnFace = TColor(clSystemColor or COLOR_BTNFACE);
  clBtnShadow = TColor(clSystemColor or COLOR_BTNSHADOW);
  clGrayText = TColor(clSystemColor or COLOR_GRAYTEXT);
  clBtnText = TColor(clSystemColor or COLOR_BTNTEXT);
  clInactiveCaptionText = TColor(clSystemColor or COLOR_INACTIVECAPTIONTEXT);
  clBtnHighlight = TColor(clSystemColor or COLOR_BTNHIGHLIGHT);
  cl3DDkShadow = TColor(clSystemColor or COLOR_3DDKSHADOW);
  cl3DLight = TColor(clSystemColor or COLOR_3DLIGHT);
  clInfoText = TColor(clSystemColor or COLOR_INFOTEXT);
  clInfoBk = TColor(clSystemColor or COLOR_INFOBK);
  clHotLight = TColor(clSystemColor or COLOR_HOTLIGHT);
  clGradientActiveCaption = TColor(clSystemColor or COLOR_GRADIENTACTIVECAPTION);
  clGradientInactiveCaption = TColor(clSystemColor or COLOR_GRADIENTINACTIVECAPTION);
  clMenuHighlight = TColor(clSystemColor or COLOR_MENUHILIGHT);
  clMenuBar = TColor(clSystemColor or COLOR_MENUBAR);

  clBlack = TColor($000000);
  clMaroon = TColor($000080);
  clGreen = TColor($008000);
  clOlive = TColor($008080);
  clNavy = TColor($800000);
  clPurple = TColor($800080);
  clTeal = TColor($808000);
  clGray = TColor($808080);
  clSilver = TColor($C0C0C0);
  clRed = TColor($0000FF);
  clLime = TColor($00FF00);
  clYellow = TColor($00FFFF);
  clBlue = TColor($FF0000);
  clFuchsia = TColor($FF00FF);
  clAqua = TColor($FFFF00);
  clLtGray = TColor($C0C0C0);
  clDkGray = TColor($808080);
  clWhite = TColor($FFFFFF);
  clMoneyGreen = TColor($C0DCC0);
  clSkyBlue = TColor($F0CAA6);
  clCream = TColor($F0FBFF);
  clMedGray = TColor($A4A0A0);
  clNone = TColor($1FFFFFFF);
  clDefault = TColor($20000000);

type
  TFontName = type string;
  { TCanvas.TextRect's layout (DrawText's DT_ flags) }
  TTextFormats = (tfBottom, tfCalcRect, tfCenter, tfEditControl, tfEndEllipsis, tfPathEllipsis,
    tfExpandTabs, tfExternalLeading, tfLeft, tfModifyString, tfNoClip, tfNoPrefix, tfRight, tfRtlReading,
    tfSingleLine, tfTop, tfVerticalCenter, tfWordBreak, tfHidePrefix, tfNoFullWidthCharBreak,
    tfPrefixOnly, tfTabStop, tfWordEllipsis, tfComposited);
  TTextFormat = set of TTextFormats;
  TPixelFormat = (pfDevice, pf1bit, pf4bit, pf8bit, pf15bit, pf16bit, pf24bit, pf32bit, pfCustom);
  TPenStyle = (psSolid, psDash, psDot, psDashDot, psDashDotDot, psClear, psInsideFrame, psUserStyle, psAlternate);
  TPenMode = (pmBlack, pmWhite, pmNop, pmNot, pmCopy, pmNotCopy, pmMergePenNot, pmMaskPenNot, pmMergeNotPen,
    pmMaskNotPen, pmMerge, pmNotMerge, pmMask, pmNotMask, pmXor, pmNotXor);
  TBrushStyle = (bsSolid, bsClear, bsHorizontal, bsVertical, bsFDiagonal, bsBDiagonal, bsCross, bsDiagCross);
  { Delphi's: where TCanvas.FloodFill stops - at the end of the color it starts on, or at a border of the color given }
  TFillStyle = (fsSurface, fsBorder);
  { Delphi's: the raster operation of TCanvas.CopyRect and of a bitmap drawn on a canvas (cmSrcCopy ...) }
  TCopyMode = Longint;
  { Delphi's: which color of a transparent bitmap is seen through - its lowest left point's (tmAuto), or
    TransparentColor as it was set (tmFixed) }
  TTransparentMode = (tmAuto, tmFixed);
  { Delphi's: what a bitmap's handle is. Here a bitmap is a DIB section, a monochrome one a device bitmap: the
    value is kept and changes nothing }
  TBitmapHandleType = (bmDIB, bmDDB);

const
  cmBlackness = $00000042;
  cmDstInvert = $00550009;
  cmMergeCopy = $00C000CA;
  cmMergePaint = $00BB0226;
  cmNotSrcCopy = $00330008;
  cmNotSrcErase = $001100A6;
  cmPatCopy = $00F00021;
  cmPatInvert = $005A0049;
  cmPatPaint = $00FB0A09;
  cmSrcAnd = $008800C6;
  cmSrcCopy = $00CC0020;
  cmSrcErase = $00440328;
  cmSrcInvert = $00660046;
  cmSrcPaint = $00EE0086;
  cmWhiteness = $00FF0062;

type

  TFont = class(TPersistent)
  private
    FName: TFontName;
    FSize: Integer;
    FStyle: TFontStyles;
    FColor: TColor;
    FCharset: TFontCharset;
    FPitch: TFontPitch;
    FQuality: TFontQuality;
    FOrientation: Integer;
    FPixelsPerInch: Integer;
    FUpdateCount: Integer;
    FOnChange, FOnColorKept: TNotifyEvent;
    FHandle: HFONT;
    function GetHandle: HFONT;
    procedure SetHandle(AValue: HFONT);
    function GetHeight: Integer;
    procedure SetHeight(AValue: Integer);
    procedure SetName(const AValue: TFontName);
    procedure SetSize(AValue: Integer);
    procedure SetStyle(AValue: TFontStyles);
    procedure SetColor(AValue: TColor);
    procedure SetCharset(AValue: TFontCharset);
    procedure SetPitch(AValue: TFontPitch);
    procedure SetQuality(AValue: TFontQuality);
    procedure SetOrientation(AValue: Integer);
    procedure SetPixelsPerInch(AValue: Integer);
  protected
    procedure Changed; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure BeginUpdate;
    procedure EndUpdate;
    { measure at ANewPPI from now on (Delphi 11+): Size keeps its points }
    procedure ScaleForDPI(ANewPPI: Integer);
    property PixelsPerInch: Integer read FPixelsPerInch write SetPixelsPerInch;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { Color was set to the color it has, which OnChange does not tell }
    property OnColorKept: TNotifyEvent read FOnColorKept write FOnColorKept;
    { a GDI font of these properties, made on first use and again after a change. Written (Delphi's): the font
      is the handle's from then on - its name, height, style, character set and angle are read from it, and it is
      deleted when the font changes or goes }
    property Handle: HFONT read GetHandle write SetHandle;
  published
    property Charset: TFontCharset read FCharset write SetCharset default DEFAULT_CHARSET;
    property Color: TColor read FColor write SetColor default clWindowText;
    { pixels at PixelsPerInch; negative: the character height (as LOGFONT) }
    property Height: Integer read GetHeight write SetHeight stored False;
    property Name: TFontName read FName write SetName;
    property Orientation: Integer read FOrientation write SetOrientation default 0;
    property Pitch: TFontPitch read FPitch write SetPitch default fpDefault;
    property Quality: TFontQuality read FQuality write SetQuality default fqDefault;
    property Size: Integer read FSize write SetSize;
    property Style: TFontStyles read FStyle write SetStyle default [];
  end;

  TAlphaFormat = (afIgnored, afDefined, afPremultiplied);
  { Delphi's (Vcl.GraphUtil), for code that names it: no routine here takes it }
  TGradientDirection = (gdHorizontal, gdVertical);
  EInvalidGraphic = class(Exception);
  TBitmap = class;

  TBrush = class(TPersistent)
  private
    FBitmap: TBitmap;
    FColor: TColor;
    FStyle: TBrushStyle;
    FHandle: HBRUSH;
    { the handle was given and is a pattern: it is the brush until something else is set }
    FIsPatternHandle: Boolean;
    FOnChange: TNotifyEvent;
    procedure SetColor(AValue: TColor);
    procedure SetStyle(AValue: TBrushStyle);
    function GetHandle: HBRUSH;
    procedure SetHandle(AValue: HBRUSH);
    procedure Changed;
    procedure SetBitmap(AValue: TBitmap);
    { Bitmap is this one from now on, and it knows that the brush uses it; nothing else changes }
    procedure UseBitmap(AValue: TBitmap);
    { the GDI brush goes; the next use makes it again }
    procedure DropHandle;
    { what a new brush is, but for ABitmap: solid and white }
    procedure Reset(ABitmap: TBitmap);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    { Delphi's: the brush fills with this picture, repeated in both directions from the canvas' upper left corner
      (whatever its size). It is the caller's: the brush only points at it. A bitmap freed while a brush uses it is
      nil here from then on. The picture is taken when the brush is next used after the bitmap changed; what is
      written through ScanLine is seen when Bitmap is set again. An empty bitmap fills white.
      One brush is one thing (Delphi): setting Bitmap makes Color clWhite and Style bsSolid, nil too, and another
      Color or Style ends the pattern. A monochrome one is drawn in the font's color and white }
    property Bitmap: TBitmap read FBitmap write SetBitmap;
    { written (Delphi's): the brush is the handle's from then on (Color and Style are read from it; a pattern
      brush stays what it is), deleted when the brush changes or goes }
    property Handle: HBRUSH read GetHandle write SetHandle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    { Delphi's: a clear brush has no color, it reads clWhite; a color set on it, also that one, makes it solid. So in
      a form Color stands before Style, as the designer writes them }
    property Color: TColor read FColor write SetColor;
    { bsClear forgets Color: bsSolid after it is white }
    property Style: TBrushStyle read FStyle write SetStyle default bsSolid;
  end;

  TPen = class(TPersistent)
  private
    FColor: TColor;
    FWidth: Integer;
    FStyle: TPenStyle;
    FMode: TPenMode;
    FHandle: HPEN;
    FOnChange: TNotifyEvent;
    procedure SetColor(AValue: TColor);
    procedure SetWidth(AValue: Integer);
    procedure SetStyle(AValue: TPenStyle);
    procedure SetMode(AValue: TPenMode);
    function GetHandle: HPEN;
    procedure SetHandle(AValue: HPEN);
    procedure Changed;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    { written (Delphi's): the pen is the handle's from then on (Color, Width and Style are read from it), deleted
      when the pen changes or goes }
    property Handle: HPEN read GetHandle write SetHandle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Color: TColor read FColor write SetColor default clBlack;
    { how what the pen draws, and the inside a shape fills, joins the points that are there: a second pmNotXor takes
      the first away }
    property Mode: TPenMode read FMode write SetMode default pmCopy;
    property Style: TPenStyle read FStyle write SetStyle default psSolid;
    property Width: Integer read FWidth write SetWidth default 1;
  end;

  TGraphic = class;

  TCanvas = class;

  { who has something for a canvas to draw on when it draws (a control's: what its form's frame shows there). A canvas
    without one draws on its device context as it is }
  TCanvasGround = class
  protected
    { before ACanvas draws, and before its Handle is given out }
    procedure Prepare(ACanvas: TCanvas); virtual; abstract;
    { before ACanvas puts its font, brush and pen on the device context, which others may share }
    procedure Take(ACanvas: TCanvas); virtual; abstract;
    { ACanvas comes back to its own device context after another one (Handle := 0): as a new one }
    procedure Renew(ACanvas: TCanvas); virtual; abstract;
  end;

  { what a canvas was on before TCanvas.BeginContext }
  TCanvasContext = record
    Handle: HDC;
    OwnContext: HDC;
  end;

  { a GDI device context with Delphi's drawing methods }
  TCanvas = class(TPersistent)
  private
    FHandle: HDC;
    FOwnContext: HDC;
    FGround: TCanvasGround;
    FFont: TFont;
    FBrush: TBrush;
    FPen: TPen;
    FFontHandle: HFONT;
    { whether the device context has Font, Brush and Pen as they are now. Each is put on once after a change: an object
      the caller selects itself stays until then }
    FFontIsOn: Boolean;
    FBrushIsOn: Boolean;
    FPenIsOn: Boolean;
    FPenPos: TPoint;
    FCopyMode: TCopyMode;
    FOnChange: TNotifyEvent;
    function GetHandle: HDC;
    procedure SetHandle(AValue: HDC);
    procedure SetOwnContext(AValue: HDC);
    { CreateHandle, or the canvas's own device context again }
    procedure NeedContext;
    procedure ObjectChanged(Sender: TObject);
    procedure SetFont(AValue: TFont);
    procedure SetBrush(AValue: TBrush);
    procedure SetPen(AValue: TPen);
    function GetClipRect: TRect;
    function GetPixel(X, Y: Integer): TColor;
    procedure SetPixel(X, Y: Integer; AValue: TColor);
  protected
    { Delphi's: a canvas without a device context is asked for one when it is first needed (a TControlCanvas
      makes its own); the base has none to give }
    procedure CreateHandle; virtual;
    { to draw: Ground is ready, and Font, Brush and Pen are on the device context }
    procedure RequiredState;
    { the latter alone: to measure }
    procedure SelectObjects;
    { Font, Brush and Pen off the device context, and to be put on again }
    procedure ReleaseObjects;
    procedure ReleaseFont;
    { off the device context, before their GDI objects go }
    procedure TakeBrushOff;
    procedure TakePenOff;
    { the device context as it is, without Font, Brush and Pen put on it: for who swaps it, compares it or copies
      pictures }
    function DeviceContext: HDC;
    { the same, Ground being ready: to draw on or to read from }
    function DrawnContext: HDC;
    property Ground: TCanvasGround read FGround write FGround;
    { Handle, for who made the canvas: also what it is on again after a program gave it another device context and then
      0 ("none given") }
    property OwnContext: HDC read FOwnContext write SetOwnContext;
    { the canvas has no device context of its own any more; one a program gave it stays }
    procedure LoseContext;
    { the canvas draws on ADC until EndContext, also after a Handle := 0 in between }
    function BeginContext(ADC: HDC): TCanvasContext;
    procedure EndContext(const ABefore: TCanvasContext);
    { something was drawn (Delphi): a bitmap tells who holds it, through its own OnChange }
    procedure Changed; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    procedure &Lock;
    procedure Unlock;
    { Delphi's: the font, brush and pen are taken off the device context (its stock ones are back); the next
      drawing puts them on again }
    procedure Refresh;
    procedure MoveTo(X, Y: Integer);
    procedure LineTo(X, Y: Integer);
    procedure Rectangle(X1, Y1, X2, Y2: Integer); overload;
    procedure Rectangle(const ARect: TRect); overload;
    procedure Ellipse(X1, Y1, X2, Y2: Integer); overload;
    procedure Ellipse(const ARect: TRect); overload;
    procedure RoundRect(X1, Y1, X2, Y2, X3, Y3: Integer);
    { parts of the ellipse in X1, Y1, X2, Y2: from where the line from its middle through X3, Y3 cuts it, against the
      clock, to the one through X4, Y4; the whole ellipse when those are the same. Arc is the line alone, Chord closed
      straight and Pie through the middle, both filled with the brush }
    procedure Arc(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
    procedure Chord(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
    procedure Pie(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
    { a line from PenPos to the arc's start and the arc; PenPos is its end then }
    procedure ArcTo(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
    { a line from PenPos to the arc and the arc, on the circle around X, Y: from StartAngle on, SweepAngle further, in
      degrees against the clock from the right }
    procedure AngleArc(X, Y: Integer; Radius: Cardinal; StartAngle, SweepAngle: Single);
    { the closed shape through the points, drawn with the pen and filled with the brush }
    procedure Polygon(const Points: array of TPoint);
    { the line through the points, with the pen }
    procedure Polyline(const Points: array of TPoint);
    { the area around X, Y filled with the brush: all of the color Color that touches the point (fsSurface), or
      everything up to a border of that color (fsBorder) }
    procedure FloodFill(X, Y: Integer; Color: TColor; FillStyle: TFillStyle);
    { Source of Bitmap put into Dest, with the brush where the bitmap has Color (a clear brush: what was there
      stays) }
    procedure BrushCopy(const Dest: TRect; Bitmap: TBitmap; const Source: TRect; Color: TColor);
    procedure FillRect(const ARect: TRect);
    procedure FrameRect(const ARect: TRect);
    { the dotted frame of the focus, put on by exclusive or: drawn a second time in the same place it is gone }
    procedure DrawFocusRect(const ARect: TRect);
    procedure TextOut(X, Y: Integer; const AText: string);
    procedure TextRect(ARect: TRect; X, Y: Integer; const AText: string); overload;
    { VCL: Text laid out in Rect as TextFormat says (tfCalcRect: Rect becomes the size it needs) }
    procedure TextRect(var Rect: TRect; var Text: string; TextFormat: TTextFormat = []); overload;
    function TextExtent(const AText: string): TSize;
    function TextWidth(const AText: string): Integer;
    function TextHeight(const AText: string): Integer;
    procedure Draw(X, Y: Integer; AGraphic: TGraphic);
    procedure StretchDraw(const ARect: TRect; AGraphic: TGraphic);
    procedure CopyRect(const ADest: TRect; ASource: TCanvas; const ASourceRect: TRect);
    { reading it puts Font, Brush and Pen on the device context if they changed, as Delphi does: for code that calls
      DrawText(Canvas.Handle, ...) }
    property Handle: HDC read GetHandle write SetHandle;
    function HandleAllocated: Boolean;
    { the raster operation CopyRect uses, and a bitmap drawn here that is neither transparent nor has alpha }
    property CopyMode: TCopyMode read FCopyMode write FCopyMode default cmSrcCopy;
    property ClipRect: TRect read GetClipRect;
    property PenPos: TPoint read FPenPos write FPenPos;
    property Pixels[X, Y: Integer]: TColor read GetPixel write SetPixel;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Font: TFont read FFont write SetFont;
    property Brush: TBrush read FBrush write SetBrush;
    property Pen: TPen read FPen write SetPen;
  end;

  TGraphic = class(TPersistent)
  private
    FOnChange: TNotifyEvent;
    FTransparent: Boolean;
  protected
    { Transparent's: a class that is always seen through, or never, answers for itself }
    function GetTransparent: Boolean; virtual;
    procedure SetTransparent(AValue: Boolean); virtual;
    procedure Changed(Sender: TObject); virtual;
    function GetWidth: Integer; virtual; abstract;
    function GetHeight: Integer; virtual; abstract;
    procedure SetWidth(AValue: Integer); virtual; abstract;
    procedure SetHeight(AValue: Integer); virtual; abstract;
    function GetEmpty: Boolean; virtual;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); virtual; abstract;
    { Delphi's: the colors of a graphic that has a color table (none: 0); a class that has one overrides them }
    function GetPalette: HPALETTE; virtual;
    procedure SetPalette(AValue: HPALETTE); virtual;
    { Delphi's: the graphic as a form's stream holds it. The base reads and writes what LoadFromStream and
      SaveToStream do; a bitmap puts its size before it. (A .form names a picture's file: nothing here calls them.) }
    procedure ReadData(Stream: TStream); virtual;
    procedure WriteData(Stream: TStream); virtual;
  public
    { Delphi's: virtual, so that a class reference (TPicture's registered formats) makes the graphic it names }
    constructor Create; virtual;
    { Delphi's: whether the stream (at its position, which is kept) holds this class's format; the base says no }
    class function CanLoadFromStream(AStream: TStream): Boolean; virtual;
    procedure LoadFromStream(AStream: TStream); virtual; abstract;
    procedure SaveToStream(AStream: TStream); virtual; abstract;
    procedure LoadFromFile(const AFileName: string); virtual;
    procedure SaveToFile(const AFileName: string); virtual;
    { a clipboard format's data (the base takes none) }
    procedure LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE); virtual;
    procedure SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE); virtual;
    procedure SetSize(AWidth, AHeight: Integer); virtual;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
    property Empty: Boolean read GetEmpty;
    property Palette: HPALETTE read GetPalette write SetPalette;
    { what is under the graphic shows through it. A bitmap has the choice (its TransparentColor is not drawn); an icon, a
      PNG with alpha and an SVG always do, a JPEG never, whatever is written (as Delphi's icons). A class of one's
      own reads it in its Draw }
    property Transparent: Boolean read GetTransparent write SetTransparent;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;
  TGraphicClass = class of TGraphic;

  { a bottom-up DIB section (as Delphi's: ScanLine[0] is the top row); pf1bit (Monochrome) is a device bitmap of
    one bit a point, which GDI draws on and from as it does in Delphi - it has no ScanLine }
  TBitmap = class(TGraphic)
  private
    FWidth, FHeight: Integer;
    FPixelFormat: TPixelFormat;
    FAlphaFormat: TAlphaFormat;
    FDIB: HBITMAP;
    FBits: Pointer;
    FDC: HDC;
    FOldBitmap: HGDIOBJ;
    FCanvas: TCanvas;
    FTransparentColor: TColor;
    FTransparentMode: TTransparentMode;
    FPalette: HPALETTE;
    FHandleType: TBitmapHandleType;
    { the white of a new image has the fourth byte 255; what GDI draws on it has 0 }
    FHasOpaqueGround: Boolean;
    FIsDrawnOn: Boolean;
    { the brushes that fill with this bitmap (TBrush.Bitmap); under BrushesLock }
    FBrushes: array of TBrush;
    { the picture is another one: the brushes make their GDI brush again }
    procedure RenewBrushes;
    { reads and frees it }
    procedure LoadFromResource(Resource: TResourceStream);
    { the bitmap goes: no brush points at it any more }
    procedure LeaveBrushes;
    { AFills False: the caller writes every point itself }
    procedure Rebuild(AFills: Boolean = True);
    procedure FillNew(AOldWidth, AOldHeight: Integer);
    procedure FreeImage;
    function GetCanvas: TCanvas;
    function GetScanLine(ARow: Integer): Pointer;
    procedure SetPixelFormat(AValue: TPixelFormat);
    function GetHandle: HBITMAP;
    procedure SetHandle(AValue: HBITMAP);
    function GetMonochrome: Boolean;
    procedure SetMonochrome(AValue: Boolean);
    function GetTransparentColor: TColor;
    procedure SetTransparentColor(AValue: TColor);
    procedure SetTransparentMode(AValue: TTransparentMode);
    function BytesPerPixel: Integer;
    function Stride: Integer;
    { the bits of a monochrome bitmap as a file has them (rows of 32 bits, the lowest first) }
    function MonochromeBits: TBytes;
  protected
    procedure Changed(Sender: TObject); override;
    function GetWidth: Integer; override;
    function GetHeight: Integer; override;
    procedure SetWidth(AValue: Integer); override;
    procedure SetHeight(AValue: Integer); override;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
    function GetPalette: HPALETTE; override;
    procedure SetPalette(AValue: HPALETTE); override;
    procedure ReadData(Stream: TStream); override;
    procedure WriteData(Stream: TStream); override;
    { fourth bytes of 0 and 255 tell what GDI drew on the ground of a new image, not what is clear }
    function HasDrawnGround: Boolean;
  public
    constructor Create; overload; override;
    constructor Create(AWidth, AHeight: Integer); overload;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure SetSize(AWidth, AHeight: Integer); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    { Delphi's: a BITMAP resource of a module, by name (24 and 32 bit, as LoadFromStream) }
    { a bitmap of the program's or a package's resources. AInstance is the module that has it: HInstance is the
      program's in a package too, FindClassHInstance(ClassType) the one a class is in }
    procedure LoadFromResourceName(AInstance: THandle; const AResName: string);
    procedure LoadFromResourceID(AInstance: THandle; AResID: Integer);
    property Canvas: TCanvas read GetCanvas;
    { written (Delphi's): the bitmap is the handle's image from then on and owns it. A bottom-up DIB section of 24
      or 32 bits is kept as it is; of anything else the picture is taken over into the bitmap's own image and the
      handle deleted (Handle is then another one) }
    property Handle: HBITMAP read GetHandle write SetHandle;
    function HandleAllocated: Boolean;
    { Delphi's: the handle given up to the caller, who deletes it; the bitmap is empty after }
    function ReleaseHandle: HBITMAP;
    property HandleType: TBitmapHandleType read FHandleType write FHandleType;
    property PixelFormat: TPixelFormat read FPixelFormat write SetPixelFormat;
    property AlphaFormat: TAlphaFormat read FAlphaFormat write FAlphaFormat;
    property ScanLine[ARow: Integer]: Pointer read GetScanLine;
    { Delphi's: one bit a point (PixelFormat = pf1bit). What is in the bitmap, and what is drawn on it from then
      on, becomes black and white as GDI makes it: the points of the source's background color white, the others
      black. Drawn on a canvas, its white is the canvas' brush color and its black the font's }
    property Monochrome: Boolean read GetMonochrome write SetMonochrome;
    { drawn on a canvas without the points of TransparentColor (a bitmap that has alpha is drawn by its alpha) }
    property Transparent;
    { Delphi's: the color seen through. Read while TransparentMode is tmAuto it is the lowest left point's; set, the
      mode becomes tmFixed (clDefault: tmAuto again). As in Delphi the value read has the palette bit ($02000000) }
    property TransparentColor: TColor read GetTransparentColor write SetTransparentColor;
    property TransparentMode: TTransparentMode read FTransparentMode write SetTransparentMode default tmAuto;
  end;

  { a Windows icon (HICON); the object owns its handle }
  TIcon = class(TGraphic)
  private
    FHandle: HICON;
    FWidth, FHeight: Integer;
    procedure SetHandle(AValue: HICON);
    procedure ReadSize;
  protected
    function GetWidth: Integer; override;
    function GetHeight: Integer; override;
    procedure SetWidth(AValue: Integer); override;
    procedure SetHeight(AValue: Integer); override;
    function GetEmpty: Boolean; override;
    function GetTransparent: Boolean; override;
    procedure SetTransparent(AValue: Boolean); override;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
  public
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    procedure LoadFromFile(const AFileName: string); override;
    { an icon of a module's resources, as large as LoadIcon's }
    procedure LoadFromResourceName(AInstance: THandle; const AResName: string);
    procedure LoadFromResourceID(AInstance: THandle; AResID: Integer);
    { the handle passes to the caller (the icon is empty after) }
    function ReleaseHandle: HICON;
    property Handle: HICON read FHandle write SetHandle;
  end;

  { holds one graphic of any registered class; files pick the class by their
    extension (RegisterFileFormat) }
  TPicture = class(TPersistent)
  private
    FGraphic: TGraphic;
    FOnChange: TNotifyEvent;
    procedure SetGraphic(AValue: TGraphic);
    function GetBitmap: TBitmap;
    function GetIcon: TIcon;
    function GetWidth: Integer;
    function GetHeight: Integer;
    procedure GraphicChanged(Sender: TObject);
    procedure ForceType(AClass: TGraphicClass);
  public
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure LoadFromFile(const AFileName: string);
    procedure SaveToFile(const AFileName: string);
    procedure LoadFromStream(AStream: TStream);
    procedure SaveToStream(AStream: TStream);
    class procedure RegisterFileFormat(const AExtension, ADescription: string; AGraphicClass: TGraphicClass);
    class procedure UnregisterGraphicClass(AGraphicClass: TGraphicClass);
    { the class registered for an extension ('png' or '.png'), or nil }
    class function GraphicClassOf(const AExtension: string): TGraphicClass;
    { "Description (*.ext)|*.ext|..." for file dialogs }
    class function FileFilter: string;
    property Graphic: TGraphic read FGraphic write SetGraphic;
    property Bitmap: TBitmap read GetBitmap;
    property Icon: TIcon read GetIcon;
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ Delphi's color names (clRed, clBtnFace ...) and $00BBGGRR hex }
function ColorToString(AColor: TColor): string;
function StringToColor(const S: string): TColor;
function TryStringToColor(const S: string; out AColor: TColor): Boolean;
function ColorToIdent(AColor: Longint; out AIdent: string): Boolean;
function IdentToColor(const AIdent: string; out AColor: Longint): Boolean;
{ every color name (clBlack ...) to AProc, as Delphi's }
procedure GetColorValues(AProc: TGetStrProc);
{ "Description (*.ext)|*.ext" of the formats registered for a graphic class (and its descendants) }
function GraphicFilter(GraphicClass: TGraphicClass): string;
{ the first registered extension of a graphic class, without the dot }
function GraphicExtension(GraphicClass: TGraphicClass): string;

{ TTextFormat as DrawText's DT_ flags }
function TextFormatFlags(AFormat: TTextFormat): Cardinal;
{ A system color (clBtnFace ...) as its current RGB; other colors unchanged. }
function ColorToRGB(AColor: TColor): Longint;

{ Delphi's: a part of SrcDC stretched onto DstDC through a mask: a black (0) point of MaskDC lets the source's be drawn,
  a white (1) one leaves what DstDC has. The mask's part begins at MaskX, MaskY and is SrcW by SrcH. False: a size
  is 0, or GDI could not do it }
function TransparentStretchBlt(DstDC: HDC; DstX, DstY, DstW, DstH: Integer; SrcDC: HDC; SrcX, SrcY, SrcW, SrcH: Integer;
  MaskDC: HDC; MaskX, MaskY: Integer): Boolean;

{ Delphi's: the bytes a row of a bitmap takes, rounded up to Alignment bits (32 in a file) }
function BytesPerScanline(PixelsPerScanline, BitsPerPixel, Alignment: Longint): Longint;
{ Delphi's: the sizes GetDIB's buffers must have for a bitmap - the header with its color table, and the bits.
  A DIB section keeps its own format; another bitmap the depth of its points. }
procedure GetDIBSizes(Bitmap: HBITMAP; var InfoHeaderSize: DWORD; var ImageSize: DWORD);
{ Delphi's: a bitmap as a device independent one - its header (and color table) into BitmapInfo, its bits into
  Bits, both as large as GetDIBSizes says. Palette (0: none) gives the colors of a bitmap that has a color table.
  The bitmap must not be selected into a device context. }
function GetDIB(Bitmap: HBITMAP; Palette: HPALETTE; var BitmapInfo; var Bits): Boolean;

{ the windowless platform's frame a control's Canvas.Handle stands for while it
  paints: code that binds its own Direct2D canvas to that DC (BeginDraw(Canvas.Handle,
  ...)) draws on the frame instead. The control surface registers the pair for the
  length of a paint; ATarget is the frame's ID2D1RenderTarget. }
procedure SetPaintFrame(ADC: HDC; const ATarget: IUnknown);
function PaintFrameNow(out ADC: HDC): IUnknown;
function PaintFrameFor(ADC: HDC; out ATarget: IUnknown): Boolean;

var
  { how many controls' canvases have drawn something with GDI that is not on the frame yet (Vcl.CanvasFrame). Who draws
    on a frame with Direct2D has it put there first, when this is not 0: SettleCanvasFrames(Pointer(Target)), Target
    being the ID2D1RenderTarget }
  CanvasFramesPending: Integer = 0;
  SettleCanvasFrames: procedure(ATarget: Pointer) = nil;
  { how many Direct2D layers are open: in one, a target whose alpha is ignored has alpha }
  LayersOpen: Integer = 0;

implementation

uses
  Vcl.CanvasWalk,
  Vcl.FormFile,
  { a TColor property as JSON ("#RRGGBB"): registered with whatever has one }
  Vcl.ObjectJsonTypes;

var
  { TBitmap.FBrushes: a bitmap and the brushes that use it may belong to different threads' canvases (zero is an open
    lock) }
  BrushesLock: SRWLOCK;
  { the font every canvas begins with, one for all: a program holds many bitmaps, and a process may have 10,000 GDI
    objects }
  FirstFontHandle: HFONT;

threadvar
  PaintFrameDC: HDC;
  PaintFrameTarget: Pointer;

procedure SetPaintFrame(ADC: HDC; const ATarget: IUnknown);
begin
  PaintFrameDC := ADC;
  PaintFrameTarget := Pointer(ATarget);
end;

function PaintFrameNow(out ADC: HDC): IUnknown;
begin
  ADC := PaintFrameDC;
  Result := IUnknown(PaintFrameTarget);
end;

function PaintFrameFor(ADC: HDC; out ATarget: IUnknown): Boolean;
begin
  Result := (ADC <> 0) and (ADC = PaintFrameDC) and (PaintFrameTarget <> nil);
  ATarget := if Result then IUnknown(PaintFrameTarget) else nil;
  FrameTouched := True;
end;

function GdiAlphaBlend(hdcDest: HDC; xoriginDest, yoriginDest, wDest, hDest: Integer; hdcSrc: HDC;
  xoriginSrc, yoriginSrc, wSrc, hSrc: Integer; ftn: TBlendFunction): BOOL; stdcall; external 'gdi32.dll' name 'GdiAlphaBlend';
function GdiTransparentBlt(hdcDest: HDC; xoriginDest, yoriginDest, wDest, hDest: Integer; hdcSrc: HDC;
  xoriginSrc, yoriginSrc, wSrc, hSrc: Integer; crTransparent: UINT): BOOL; stdcall; external 'gdi32.dll' name 'GdiTransparentBlt';

type
  TColorName = record
    Value: TColor;
    Name: string;
  end;

const
  ColorNames: array[0..51] of TColorName = (
    (Value: clBlack; Name: 'clBlack'),
    (Value: clMaroon; Name: 'clMaroon'),
    (Value: clGreen; Name: 'clGreen'),
    (Value: clOlive; Name: 'clOlive'),
    (Value: clNavy; Name: 'clNavy'),
    (Value: clPurple; Name: 'clPurple'),
    (Value: clTeal; Name: 'clTeal'),
    (Value: clGray; Name: 'clGray'),
    (Value: clSilver; Name: 'clSilver'),
    (Value: clRed; Name: 'clRed'),
    (Value: clLime; Name: 'clLime'),
    (Value: clYellow; Name: 'clYellow'),
    (Value: clBlue; Name: 'clBlue'),
    (Value: clFuchsia; Name: 'clFuchsia'),
    (Value: clAqua; Name: 'clAqua'),
    (Value: clWhite; Name: 'clWhite'),
    (Value: clMoneyGreen; Name: 'clMoneyGreen'),
    (Value: clSkyBlue; Name: 'clSkyBlue'),
    (Value: clCream; Name: 'clCream'),
    (Value: clMedGray; Name: 'clMedGray'),
    (Value: clActiveBorder; Name: 'clActiveBorder'),
    (Value: clActiveCaption; Name: 'clActiveCaption'),
    (Value: clAppWorkSpace; Name: 'clAppWorkSpace'),
    (Value: clBackground; Name: 'clBackground'),
    (Value: clBtnFace; Name: 'clBtnFace'),
    (Value: clBtnHighlight; Name: 'clBtnHighlight'),
    (Value: clBtnShadow; Name: 'clBtnShadow'),
    (Value: clBtnText; Name: 'clBtnText'),
    (Value: clCaptionText; Name: 'clCaptionText'),
    (Value: clDefault; Name: 'clDefault'),
    (Value: clGradientActiveCaption; Name: 'clGradientActiveCaption'),
    (Value: clGradientInactiveCaption; Name: 'clGradientInactiveCaption'),
    (Value: clGrayText; Name: 'clGrayText'),
    (Value: clHighlight; Name: 'clHighlight'),
    (Value: clHighlightText; Name: 'clHighlightText'),
    (Value: clHotLight; Name: 'clHotLight'),
    (Value: clInactiveBorder; Name: 'clInactiveBorder'),
    (Value: clInactiveCaption; Name: 'clInactiveCaption'),
    (Value: clInactiveCaptionText; Name: 'clInactiveCaptionText'),
    (Value: clInfoBk; Name: 'clInfoBk'),
    (Value: clInfoText; Name: 'clInfoText'),
    (Value: clMenu; Name: 'clMenu'),
    (Value: clMenuBar; Name: 'clMenuBar'),
    (Value: clMenuHighlight; Name: 'clMenuHighlight'),
    (Value: clMenuText; Name: 'clMenuText'),
    (Value: clNone; Name: 'clNone'),
    (Value: clScrollBar; Name: 'clScrollBar'),
    (Value: cl3DDkShadow; Name: 'cl3DDkShadow'),
    (Value: cl3DLight; Name: 'cl3DLight'),
    (Value: clWindow; Name: 'clWindow'),
    (Value: clWindowFrame; Name: 'clWindowFrame'),
    (Value: clWindowText; Name: 'clWindowText')
  );

procedure GetColorValues(AProc: TGetStrProc);
begin
  for var Entry in ColorNames do
    AProc(Entry.Name);
end;

function ColorToIdent(AColor: Longint; out AIdent: string): Boolean;
begin
  for var Entry in ColorNames do
    if Entry.Value = AColor then
    begin
      AIdent := Entry.Name;
      Exit(True);
    end;
  Result := False;
end;

function IdentToColor(const AIdent: string; out AColor: Longint): Boolean;
begin
  for var Entry in ColorNames do
    if SameText(Entry.Name, AIdent) then
    begin
      AColor := Entry.Value;
      Exit(True);
    end;
  Result := False;
end;

function ColorToString(AColor: TColor): string;
begin
  if not ColorToIdent(AColor, Result) then
    Result := '$' + IntToHex(Cardinal(AColor), 8);
end;

function TryStringToColor(const S: string; out AColor: TColor): Boolean;
var
  Ident: Longint;
  Value: Int64;
begin
  Result := IdentToColor(S, Ident);
  if Result then
    AColor := Ident
  else
  begin
    Result := TryStrToInt64(S, Value);
    if Result then
      AColor := TColor(Value);
  end;
end;

function StringToColor(const S: string): TColor;
begin
  if not TryStringToColor(S, Result) then
    raise EConvertError.CreateFmt('''%s'' is not a valid color', [S]);
end;
function TransparentStretchBlt(DstDC: HDC; DstX, DstY, DstW, DstH: Integer; SrcDC: HDC; SrcX, SrcY, SrcW, SrcH: Integer;
  MaskDC: HDC; MaskX, MaskY: Integer): Boolean;
const
  { the destination without the points that are white in the source: D and not S }
  DESTINATION_AND_NOT_SOURCE = $00220326;
begin
  Result := False;
  { a negative size turns the picture over: only at the end, onto DstDC }
  var Wide := Abs(DstW);
  var High := Abs(DstH);
  if (Wide = 0) or (High = 0) or (SrcW = 0) or (SrcH = 0) then
    Exit;
  var Picture := CreateCompatibleBitmap(DstDC, Wide, High);
  if Picture = 0 then
    Exit;
  var PictureDC := CreateCompatibleDC(DstDC);
  var OldPicture := SelectObject(PictureDC, Picture);
  { rows left out, not mixed: a mask's points stay black or white }
  var OldMode := SetStretchBltMode(DstDC, COLORONCOLOR);
  SetStretchBltMode(PictureDC, COLORONCOLOR);
  { a mask of one bit a point gets these colors: 0 the text's, 1 the background's }
  var OldText := SetTextColor(DstDC, 0);
  var OldBack := SetBkColor(DstDC, $FFFFFF);
  SetTextColor(PictureDC, 0);
  SetBkColor(PictureDC, $FFFFFF);
  try
    Result := StretchBlt(PictureDC, 0, 0, Wide, High, SrcDC, SrcX, SrcY, SrcW, SrcH, SRCCOPY) and
      StretchBlt(PictureDC, 0, 0, Wide, High, MaskDC, MaskX, MaskY, SrcW, SrcH, DESTINATION_AND_NOT_SOURCE) and
      StretchBlt(DstDC, DstX, DstY, DstW, DstH, MaskDC, MaskX, MaskY, SrcW, SrcH, SRCAND) and
      StretchBlt(DstDC, DstX, DstY, DstW, DstH, PictureDC, 0, 0, Wide, High, SRCPAINT);
  finally
    SetBkColor(DstDC, OldBack);
    SetTextColor(DstDC, OldText);
    SetStretchBltMode(DstDC, OldMode);
    SelectObject(PictureDC, OldPicture);
    DeleteDC(PictureDC);
    DeleteObject(Picture);
  end;
end;

function ColorToRGB(AColor: TColor): Longint;
begin
  if AColor < 0 then
    Result := Longint(GetSysColor(AColor and $000000FF))
  else
    Result := AColor;
end;

function BytesPerScanline(PixelsPerScanline, BitsPerPixel, Alignment: Longint): Longint;
begin
  Dec(Alignment);
  Result := ((PixelsPerScanline * BitsPerPixel) + Alignment) and not Alignment;
  Result := Result div 8;
end;

{ the header GetDIB fills for a bitmap: a DIB section's own, another bitmap's from its size and depth }
function DIBHeaderOf(ABitmap: HBITMAP; out AHeader: TBitmapInfoHeader): Boolean;
var
  Section: TDIBSection;
begin
  Section := Default(TDIBSection);
  AHeader := Default(TBitmapInfoHeader);
  var Got := GetObject(ABitmap, SizeOf(Section), @Section);
  Result := Got >= SizeOf(Section.dsBm);
  if not Result then
    Exit;
  if (Got = SizeOf(Section)) and (Section.dsBmih.biSize >= SizeOf(AHeader)) then
    AHeader := Section.dsBmih
  else
  begin
    AHeader.biWidth := Section.dsBm.bmWidth;
    AHeader.biHeight := Section.dsBm.bmHeight;
    AHeader.biBitCount := Section.dsBm.bmBitsPixel * Section.dsBm.bmPlanes;
  end;
  AHeader.biSize := SizeOf(AHeader);
  AHeader.biPlanes := 1;
  if AHeader.biClrImportant > AHeader.biClrUsed then
    AHeader.biClrImportant := AHeader.biClrUsed;
  if AHeader.biSizeImage = 0 then
    AHeader.biSizeImage := BytesPerScanline(AHeader.biWidth, AHeader.biBitCount, 32) * Abs(AHeader.biHeight);
end;

procedure GetDIBSizes(Bitmap: HBITMAP; var InfoHeaderSize: DWORD; var ImageSize: DWORD);
var
  Header: TBitmapInfoHeader;
begin
  InfoHeaderSize := 0;
  ImageSize := 0;
  if not DIBHeaderOf(Bitmap, Header) then
    raise EInvalidGraphic.Create('Not a bitmap');
  InfoHeaderSize := SizeOf(Header);
  if Header.biBitCount > 8 then
  begin
    { the three masks of a bitmap that names its colors' places }
    if Header.biCompression = BI_BITFIELDS then
      Inc(InfoHeaderSize, 3 * SizeOf(DWORD));
  end
  else if Header.biClrUsed = 0 then
    Inc(InfoHeaderSize, SizeOf(TRGBQuad) * (1 shl Header.biBitCount))
  else
    Inc(InfoHeaderSize, SizeOf(TRGBQuad) * Header.biClrUsed);
  ImageSize := Header.biSizeImage;
end;

function GetDIB(Bitmap: HBITMAP; Palette: HPALETTE; var BitmapInfo; var Bits): Boolean;
var
  Header: TBitmapInfoHeader;
begin
  Result := DIBHeaderOf(Bitmap, Header);
  if not Result then
    Exit;
  PBitmapInfoHeader(@BitmapInfo)^ := Header;
  var DC := CreateCompatibleDC(0);
  try
    var Before: HPALETTE := 0;
    if Palette <> 0 then
    begin
      Before := SelectPalette(DC, Palette, False);
      RealizePalette(DC);
    end;
    Result := GetDIBits(DC, Bitmap, 0, Abs(Header.biHeight), @Bits, PBitmapInfo(@BitmapInfo), DIB_RGB_COLORS) <> 0;
    if Before <> 0 then
      SelectPalette(DC, Before, False);
  finally
    DeleteDC(DC);
  end;
end;

constructor TFont.Create;
begin
  inherited Create;
  FName := 'Segoe UI';
  FSize := 9;
  FColor := clWindowText;
  FCharset := DEFAULT_CHARSET;
  FPixelsPerInch := 96;
end;

procedure TFont.Assign(Source: TPersistent);
begin
  if Source is TFont then
  begin
    BeginUpdate;
    try
      var Other := TFont(Source);
      FName := Other.FName;
      FSize := Other.FSize;
      FStyle := Other.FStyle;
      FColor := Other.FColor;
      FCharset := Other.FCharset;
      FPitch := Other.FPitch;
      FQuality := Other.FQuality;
      FOrientation := Other.FOrientation;
      { the size is points; the scale stays this font's own (as in Delphi) }
    finally
      EndUpdate;
    end;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TFont.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TFont.EndUpdate;
begin
  if FUpdateCount > 0 then
    Dec(FUpdateCount);
end;

destructor TFont.Destroy;
begin
  if FHandle <> 0 then
    DeleteObject(FHandle);
  inherited Destroy;
end;

function TFont.GetHandle: HFONT;
var
  LogFont: TLogFontW;
begin
  if FHandle = 0 then
  begin
    LogFont := Default(TLogFontW);
    LogFont.lfHeight := GetHeight;
    LogFont.lfWeight := if fsBold in FStyle then FW_BOLD else FW_NORMAL;
    LogFont.lfItalic := Ord(fsItalic in FStyle);
    LogFont.lfUnderline := Ord(fsUnderline in FStyle);
    LogFont.lfStrikeOut := Ord(fsStrikeOut in FStyle);
    LogFont.lfCharSet := FCharset;
    LogFont.lfQuality := 5;   { CLEARTYPE_QUALITY }
    LogFont.lfEscapement := FOrientation;
    LogFont.lfOrientation := FOrientation;
    var Name := WideString(FName);
    Move(PWideChar(Name)^, LogFont.lfFaceName, Min(Length(Name), High(LogFont.lfFaceName)) * SizeOf(WideChar));
    FHandle := CreateFontIndirectW(LogFont);
  end;
  Result := FHandle;
end;

{ the font is what the handle says; the handle stays the font's until the next change }
procedure TFont.SetHandle(AValue: HFONT);
var
  LogFont: TLogFontW;
begin
  if AValue = FHandle then
    Exit;
  if FHandle <> 0 then
    DeleteObject(FHandle);
  FHandle := AValue;
  if (AValue <> 0) and (GetObject(AValue, SizeOf(LogFont), @LogFont) > 0) then
  begin
    FName := PWideChar(@LogFont.lfFaceName[0]);
    FSize := -MulDiv(LogFont.lfHeight, 72, FPixelsPerInch);
    FStyle := [];
    if LogFont.lfWeight >= FW_BOLD then
      Include(FStyle, fsBold);
    if LogFont.lfItalic <> 0 then
      Include(FStyle, fsItalic);
    if LogFont.lfUnderline <> 0 then
      Include(FStyle, fsUnderline);
    if LogFont.lfStrikeOut <> 0 then
      Include(FStyle, fsStrikeOut);
    FCharset := LogFont.lfCharSet;
    FOrientation := LogFont.lfEscapement;
  end;
  if (FUpdateCount = 0) and Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TFont.Changed;
begin
  if FHandle <> 0 then
  begin
    DeleteObject(FHandle);
    FHandle := 0;
  end;
  if (FUpdateCount = 0) and Assigned(FOnChange) then
    FOnChange(Self);
end;

function TFont.GetHeight: Integer;
begin
  Result := -MulDiv(FSize, FPixelsPerInch, 72);
end;

procedure TFont.SetHeight(AValue: Integer);
begin
  SetSize(-MulDiv(AValue, 72, FPixelsPerInch));
end;

procedure TFont.SetName(const AValue: TFontName);
begin
  if (AValue <> '') and (FName <> AValue) then
  begin
    FName := AValue;
    Changed;
  end;
end;

procedure TFont.SetSize(AValue: Integer);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    Changed;
  end;
end;

procedure TFont.SetStyle(AValue: TFontStyles);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed;
  end;
end;

procedure TFont.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end
  else if Assigned(FOnColorKept) then
    FOnColorKept(Self);
end;

procedure TFont.SetCharset(AValue: TFontCharset);
begin
  if FCharset <> AValue then
  begin
    FCharset := AValue;
    Changed;
  end;
end;

procedure TFont.SetPitch(AValue: TFontPitch);
begin
  if FPitch <> AValue then
  begin
    FPitch := AValue;
    Changed;
  end;
end;

procedure TFont.SetQuality(AValue: TFontQuality);
begin
  if FQuality <> AValue then
  begin
    FQuality := AValue;
    Changed;
  end;
end;

procedure TFont.SetOrientation(AValue: Integer);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Changed;
  end;
end;

procedure TFont.SetPixelsPerInch(AValue: Integer);
begin
  if (AValue > 0) and (FPixelsPerInch <> AValue) then
  begin
    FPixelsPerInch := AValue;
    Changed;
  end;
end;

procedure TFont.ScaleForDPI(ANewPPI: Integer);
begin
  { the size is points: it stays; the height in pixels follows the new scale }
  SetPixelsPerInch(ANewPPI);
end;

{ ---- TBrush ---- }

constructor TBrush.Create;
begin
  inherited Create;
  FColor := clWhite;
end;

destructor TBrush.Destroy;
begin
  UseBitmap(nil);
  DropHandle;
  inherited Destroy;
end;

procedure TBrush.DropHandle;
begin
  if FHandle <> 0 then
  begin
    DeleteObject(FHandle);
    FHandle := 0;
  end;
end;

{ the canvas, told, takes the old brush off its device context: only then may it go }
procedure TBrush.Changed;
begin
  var Before := FHandle;
  FHandle := 0;
  if Assigned(FOnChange) then
    FOnChange(Self);
  if Before <> 0 then
    DeleteObject(Before);
end;

procedure TBrush.Reset(ABitmap: TBitmap);
begin
  UseBitmap(ABitmap);
  FIsPatternHandle := False;
  FColor := clWhite;
  FStyle := bsSolid;
end;

procedure TBrush.SetColor(AValue: TColor);
begin
  if (FColor <> AValue) or (FStyle = bsClear) then
  begin
    UseBitmap(nil);
    FIsPatternHandle := False;
    FColor := AValue;
    if FStyle = bsClear then
      FStyle := bsSolid;
    Changed;
  end;
end;

procedure TBrush.SetStyle(AValue: TBrushStyle);
begin
  if (FStyle <> AValue) or FIsPatternHandle then
  begin
    { a clear brush has no color, and neither has a pattern }
    if (AValue = bsClear) or FIsPatternHandle then
      Reset(nil)
    else
      UseBitmap(nil);
    FStyle := AValue;
    Changed;
  end;
end;

procedure TBrush.UseBitmap(AValue: TBitmap);
begin
  if FBitmap = AValue then
    Exit;
  AcquireSRWLockExclusive(BrushesLock);
  try
    if Assigned(FBitmap) then
      for var I := High(FBitmap.FBrushes) downto 0 do
        if FBitmap.FBrushes[I] = Self then
          Delete(FBitmap.FBrushes, I, 1);
    FBitmap := AValue;
    if Assigned(AValue) then
      AValue.FBrushes := AValue.FBrushes + [Self];
  finally
    ReleaseSRWLockExclusive(BrushesLock);
  end;
end;

{ also with the bitmap it has: its picture is read again }
procedure TBrush.SetBitmap(AValue: TBitmap);
begin
  if (AValue = nil) and (FBitmap = nil) and (FStyle = bsSolid) and (FColor = clWhite) and not FIsPatternHandle then
    Exit;
  Reset(AValue);
  Changed;
end;

function TBrush.GetHandle: HBRUSH;
const
  Hatches: array[bsHorizontal..bsDiagCross] of Integer = (HS_HORIZONTAL, HS_VERTICAL, HS_FDIAGONAL,
    HS_BDIAGONAL, HS_CROSS, HS_DIAGCROSS);
begin
  if (FHandle = 0) and Assigned(FBitmap) and not FBitmap.Empty and (FStyle <> bsClear) then
    FHandle := CreatePatternBrush(FBitmap.Handle);
  if FHandle = 0 then
    FHandle := case FStyle of
      bsClear: GetStockObject(NULL_BRUSH);
      { white is what a canvas begins with: no object for each }
      bsSolid: if ColorToRGB(FColor) = clWhite then GetStockObject(WHITE_BRUSH) else CreateSolidBrush(ColorToRGB(FColor));
      else CreateHatchBrush(Hatches[FStyle], ColorToRGB(FColor));
  Result := FHandle;
end;

procedure TBrush.SetHandle(AValue: HBRUSH);
var
  Info: TLogBrush;
begin
  { none: the brush a new one is }
  if AValue = 0 then
  begin
    SetBitmap(nil);
    Exit;
  end;

  if AValue = FHandle then
    Exit;
  UseBitmap(nil);
  FIsPatternHandle := False;
  var Before := FHandle;
  FHandle := AValue;
  if GetObject(AValue, SizeOf(Info), @Info) = SizeOf(Info) then
    case Info.lbStyle of
      BS_SOLID:
        begin
          FStyle := bsSolid;
          FColor := TColor(Info.lbColor);
        end;
      BS_NULL:
        begin
          FStyle := bsClear;
          FColor := clBlack;
        end;
      BS_HATCHED:
        begin
          FColor := TColor(Info.lbColor);
          case Info.lbHatch of
            HS_HORIZONTAL: FStyle := bsHorizontal;
            HS_VERTICAL: FStyle := bsVertical;
            HS_FDIAGONAL: FStyle := bsFDiagonal;
            HS_BDIAGONAL: FStyle := bsBDiagonal;
            HS_CROSS: FStyle := bsCross;
            HS_DIAGCROSS: FStyle := bsDiagCross;
          end;
        end;
    else
      { a pattern: the handle is the brush, Color and Style say nothing of it }
      FStyle := bsSolid;
      FColor := clBlack;
      FIsPatternHandle := True;
    end;
  if Assigned(FOnChange) then
    FOnChange(Self);
  if Before <> 0 then
    DeleteObject(Before);
end;

procedure TBrush.Assign(Source: TPersistent);
begin
  if Source is TBrush then
  begin
    var Other := TBrush(Source);
    if (Other = Self) or ((FColor = Other.FColor) and (FStyle = Other.FStyle) and (FBitmap = Other.FBitmap) and
      not FIsPatternHandle and not Other.FIsPatternHandle) then
      Exit;
    if Other.FIsPatternHandle then
      { the handle stays the other's: there is no copy of it }
      Reset(nil)
    else
    begin
      Reset(Other.FBitmap);
      FColor := Other.FColor;
      FStyle := Other.FStyle;
    end;
    Changed;
  end
  else
    inherited Assign(Source);
end;

{ ---- TPen ---- }

constructor TPen.Create;
begin
  inherited Create;
  FColor := clBlack;
  FWidth := 1;
  FMode := pmCopy;
end;

destructor TPen.Destroy;
begin
  if FHandle <> 0 then
    DeleteObject(FHandle);
  inherited Destroy;
end;

procedure TPen.Changed;
begin
  var Before := FHandle;
  FHandle := 0;
  if Assigned(FOnChange) then
    FOnChange(Self);
  if Before <> 0 then
    DeleteObject(Before);
end;

procedure TPen.SetMode(AValue: TPenMode);
begin
  if FMode <> AValue then
  begin
    FMode := AValue;
    Changed;
  end;
end;

procedure TPen.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TPen.SetWidth(AValue: Integer);
begin
  { less than 0 is no width (Delphi) }
  if (AValue >= 0) and (FWidth <> AValue) then
  begin
    FWidth := AValue;
    Changed;
  end;
end;

procedure TPen.SetStyle(AValue: TPenStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed;
  end;
end;

function TPen.GetHandle: HPEN;
const
  Styles: array[TPenStyle] of Integer = (PS_SOLID, PS_DASH, PS_DOT, PS_DASHDOT, PS_DASHDOTDOT, PS_NULL,
    PS_INSIDEFRAME, PS_USERSTYLE, PS_ALTERNATE);
begin
  { the thin black one is what a canvas begins with: no object for each }
  if (FHandle = 0) and (FStyle = psSolid) and (FWidth in [0, 1]) and (ColorToRGB(FColor) = clBlack) then
    FHandle := GetStockObject(BLACK_PEN);
  if FHandle = 0 then
    FHandle := CreatePen(Styles[FStyle], FWidth, ColorToRGB(FColor));
  Result := FHandle;
end;

procedure TPen.SetHandle(AValue: HPEN);
const
  Styles: array[0..8] of TPenStyle = (psSolid, psDash, psDot, psDashDot, psDashDotDot, psClear, psInsideFrame,
    psUserStyle, psAlternate);
var
  Info: TLogPen;
begin
  if AValue = FHandle then
    Exit;
  var Before := FHandle;
  FHandle := AValue;
  { a cosmetic pen; a geometric one (ExtCreatePen) is kept as the handle has it }
  if (AValue <> 0) and (GetObject(AValue, SizeOf(Info), @Info) = SizeOf(Info)) then
  begin
    FColor := TColor(Info.lopnColor);
    FWidth := Max(Info.lopnWidth.X, 1);
    if (Info.lopnStyle and $F) <= High(Styles) then
      FStyle := Styles[Info.lopnStyle and $F];
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
  if Before <> 0 then
    DeleteObject(Before);
end;

procedure TPen.Assign(Source: TPersistent);
begin
  if Source is TPen then
  begin
    var Other := TPen(Source);
    if (FColor = Other.FColor) and (FWidth = Other.FWidth) and (FStyle = Other.FStyle) and (FMode = Other.FMode) then
      Exit;
    FColor := Other.FColor;
    FWidth := Other.FWidth;
    FStyle := Other.FStyle;
    FMode := Other.FMode;
    Changed;
  end
  else
    inherited Assign(Source);
end;

{ ---- TCanvas ---- }

constructor TCanvas.Create;
begin
  inherited Create;
  FFont := TFont.Create;
  FFont.OnChange := ObjectChanged;
  FBrush := TBrush.Create;
  FBrush.OnChange := ObjectChanged;
  FPen := TPen.Create;
  FPen.OnChange := ObjectChanged;
  FCopyMode := cmSrcCopy;
end;

destructor TCanvas.Destroy;
begin
  SetHandle(0);
  FPen.Free;
  FBrush.Free;
  FFont.Free;
  inherited Destroy;
end;

procedure TCanvas.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCanvas.ReleaseFont;
begin
  FFontIsOn := False;
  if FFontHandle <> 0 then
  begin
    if FHandle <> 0 then
      SelectObject(FHandle, GetStockObject(DEFAULT_GUI_FONT));
    if FFontHandle <> FirstFontHandle then
      DeleteObject(FFontHandle);
    FFontHandle := 0;
  end;
end;

procedure TCanvas.TakeBrushOff;
begin
  if FBrushIsOn and (FHandle <> 0) then
    SelectObject(FHandle, GetStockObject(WHITE_BRUSH));
  FBrushIsOn := False;
end;

procedure TCanvas.TakePenOff;
begin
  if FPenIsOn and (FHandle <> 0) then
    SelectObject(FHandle, GetStockObject(BLACK_PEN));
  FPenIsOn := False;
end;

procedure TCanvas.SetHandle(AValue: HDC);
begin
  if FHandle <> AValue then
  begin
    ReleaseObjects;
    FHandle := AValue;
  end;
end;

procedure TCanvas.ReleaseObjects;
begin
  ReleaseFont;
  TakeBrushOff;
  TakePenOff;
end;

procedure TCanvas.CreateHandle;
begin
end;

procedure TCanvas.SetOwnContext(AValue: HDC);
begin
  FOwnContext := AValue;
  SetHandle(AValue);
end;

procedure TCanvas.LoseContext;
begin
  FOwnContext := 0;
end;

function TCanvas.BeginContext(ADC: HDC): TCanvasContext;
begin
  Result.Handle := FHandle;
  Result.OwnContext := FOwnContext;
  OwnContext := ADC;
end;

procedure TCanvas.EndContext(const ABefore: TCanvasContext);
begin
  FOwnContext := ABefore.OwnContext;
  SetHandle(ABefore.Handle);
end;

procedure TCanvas.NeedContext;
begin
  if FHandle <> 0 then
    Exit;
  if FOwnContext = 0 then
  begin
    CreateHandle;
    Exit;
  end;
  FHandle := FOwnContext;
  if Assigned(FGround) then
    FGround.Renew(Self);
end;

function TCanvas.DeviceContext: HDC;
begin
  NeedContext;
  Result := FHandle;
end;

function TCanvas.DrawnContext: HDC;
begin
  NeedContext;
  if Assigned(FGround) then
    FGround.Prepare(Self);
  Result := DeviceContext;
end;

function TCanvas.GetHandle: HDC;
begin
  RequiredState;
  Result := FHandle;
end;

function TCanvas.HandleAllocated: Boolean;
begin
  Result := FHandle <> 0;
end;

procedure TCanvas.ObjectChanged(Sender: TObject);
begin
  if Sender = FFont then
    ReleaseFont
  else if Sender = FBrush then
    TakeBrushOff
  else
    TakePenOff;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCanvas.SetFont(AValue: TFont);
begin
  FFont.Assign(AValue);
end;

procedure TCanvas.SetBrush(AValue: TBrush);
begin
  FBrush.Assign(AValue);
end;

procedure TCanvas.SetPen(AValue: TPen);
begin
  FPen.Assign(AValue);
end;

procedure TCanvas.RequiredState;
begin
  { making the device context may bring a ground }
  NeedContext;
  if Assigned(FGround) then
    FGround.Prepare(Self);
  SelectObjects;
end;

{ the GDI objects of Font, Brush and Pen selected into the DC: those that changed }
procedure TCanvas.SelectObjects;
const
  Modes: array[TPenMode] of Integer = (R2_BLACK, R2_WHITE, R2_NOP, R2_NOT, R2_COPYPEN, R2_NOTCOPYPEN, R2_MERGEPENNOT,
    R2_MASKPENNOT, R2_MERGENOTPEN, R2_MASKNOTPEN, R2_MERGEPEN, R2_NOTMERGEPEN, R2_MASKPEN, R2_NOTMASKPEN, R2_XORPEN,
    R2_NOTXORPEN);
var
  LogFont: TLogFontW;
begin
  NeedContext;
  if Assigned(FGround) then
    FGround.Take(Self);
  if FHandle = 0 then
    Exit;
  if (FFontHandle = 0) and (FFont.Height = -12) and (FFont.Style = []) and (FFont.Charset = DEFAULT_CHARSET) and
    (FFont.Orientation = 0) and (FFont.Name = 'Segoe UI') then
    FFontHandle := FirstFontHandle;
  if FFontHandle = 0 then
  begin
    LogFont := Default(TLogFontW);
    LogFont.lfHeight := FFont.Height;
    LogFont.lfWeight := if fsBold in FFont.Style then FW_BOLD else FW_NORMAL;
    LogFont.lfItalic := Ord(fsItalic in FFont.Style);
    LogFont.lfUnderline := Ord(fsUnderline in FFont.Style);
    LogFont.lfStrikeOut := Ord(fsStrikeOut in FFont.Style);
    LogFont.lfCharSet := FFont.Charset;
    LogFont.lfQuality := 5;   { CLEARTYPE_QUALITY }
    LogFont.lfEscapement := FFont.Orientation;
    LogFont.lfOrientation := FFont.Orientation;
    var Name := WideString(FFont.Name);
    Move(PWideChar(Name)^, LogFont.lfFaceName, Min(Length(Name), High(LogFont.lfFaceName)) * SizeOf(WideChar));
    FFontHandle := CreateFontIndirectW(LogFont);
  end;
  if not FFontIsOn then
  begin
    SelectObject(FHandle, FFontHandle);
    SetTextColor(FHandle, ColorToRGB(FFont.Color));
    FFontIsOn := True;
  end;
  { a bitmap that changed drops the brush made of it, and the canvas is not told }
  if not FBrushIsOn or (FBrush.FHandle = 0) then
  begin
    SelectObject(FHandle, FBrush.Handle);
    if FBrush.Style = bsClear then
      SetBkMode(FHandle, TRANSPARENT)
    else
    begin
      SetBkMode(FHandle, OPAQUE);
      SetBkColor(FHandle, ColorToRGB(FBrush.Color));
    end;
    FBrushIsOn := True;
  end;
  if not FPenIsOn then
  begin
    SelectObject(FHandle, FPen.Handle);
    SetROP2(FHandle, Modes[FPen.Mode]);
    FPenIsOn := True;
  end;
end;

procedure TCanvas.Lock;
begin
end;

procedure TCanvas.Unlock;
begin
end;

procedure TCanvas.Refresh;
begin
  if FHandle = 0 then
    Exit;
  ReleaseFont;
  TakeBrushOff;
  TakePenOff;
  SelectObject(FHandle, GetStockObject(SYSTEM_FONT));
  SelectObject(FHandle, GetStockObject(HOLLOW_BRUSH));
  SelectObject(FHandle, GetStockObject(BLACK_PEN));
end;

procedure TCanvas.MoveTo(X, Y: Integer);
begin
  if DeviceContext <> 0 then
    MoveToEx(FHandle, X, Y, nil);
  FPenPos := Point(X, Y);
end;

procedure TCanvas.LineTo(X, Y: Integer);
begin
  RequiredState;
  if FHandle <> 0 then
    Winapi.Windows.LineTo(FHandle, X, Y);
  FPenPos := Point(X, Y);
  Changed;
end;

procedure TCanvas.Rectangle(X1, Y1, X2, Y2: Integer);
begin
  RequiredState;
  Winapi.Windows.Rectangle(FHandle, X1, Y1, X2, Y2);
  Changed;
end;

procedure TCanvas.Rectangle(const ARect: TRect);
begin
  Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
end;

procedure TCanvas.Ellipse(X1, Y1, X2, Y2: Integer);
begin
  RequiredState;
  Winapi.Windows.Ellipse(FHandle, X1, Y1, X2, Y2);
  Changed;
end;

procedure TCanvas.Ellipse(const ARect: TRect);
begin
  Ellipse(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
end;

procedure TCanvas.RoundRect(X1, Y1, X2, Y2, X3, Y3: Integer);
begin
  RequiredState;
  Winapi.Windows.RoundRect(FHandle, X1, Y1, X2, Y2, X3, Y3);
  Changed;
end;

procedure TCanvas.Arc(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
begin
  RequiredState;
  Winapi.Windows.Arc(FHandle, X1, Y1, X2, Y2, X3, Y3, X4, Y4);
  Changed;
end;

procedure TCanvas.Chord(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
begin
  RequiredState;
  Winapi.Windows.Chord(FHandle, X1, Y1, X2, Y2, X3, Y3, X4, Y4);
  Changed;
end;

procedure TCanvas.Pie(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
begin
  RequiredState;
  Winapi.Windows.Pie(FHandle, X1, Y1, X2, Y2, X3, Y3, X4, Y4);
  Changed;
end;

procedure TCanvas.ArcTo(X1, Y1, X2, Y2, X3, Y3, X4, Y4: Integer);
begin
  RequiredState;
  if Winapi.Windows.ArcTo(FHandle, X1, Y1, X2, Y2, X3, Y3, X4, Y4) then
    GetCurrentPositionEx(FHandle, @FPenPos);
  Changed;
end;

procedure TCanvas.AngleArc(X, Y: Integer; Radius: Cardinal; StartAngle, SweepAngle: Single);
begin
  RequiredState;
  if Winapi.Windows.AngleArc(FHandle, X, Y, Radius, StartAngle, SweepAngle) then
    GetCurrentPositionEx(FHandle, @FPenPos);
  Changed;
end;

procedure TCanvas.Polygon(const Points: array of TPoint);
begin
  RequiredState;
  if (FHandle <> 0) and (Length(Points) > 0) then
    Winapi.Windows.Polygon(FHandle, PPoint(@Points[0]), Length(Points));
  Changed;
end;

procedure TCanvas.Polyline(const Points: array of TPoint);
begin
  RequiredState;
  if (FHandle <> 0) and (Length(Points) > 0) then
    Winapi.Windows.Polyline(FHandle, PPoint(@Points[0]), Length(Points));
  Changed;
end;

procedure TCanvas.FloodFill(X, Y: Integer; Color: TColor; FillStyle: TFillStyle);
begin
  RequiredState;
  if FHandle <> 0 then
    ExtFloodFill(FHandle, X, Y, ColorToRGB(Color) and $FFFFFF,
      if FillStyle = fsSurface then FLOODFILLSURFACE else FLOODFILLBORDER);
  Changed;
end;

{ the brush first, then the bitmap's part without its points of Color: those show the brush. The part goes
  through a 24 bit copy - the comparison is with whole points, and a 32 bit one's fourth byte is not a color }
procedure TCanvas.BrushCopy(const Dest: TRect; Bitmap: TBitmap; const Source: TRect; Color: TColor);
begin
  if not Assigned(Bitmap) or (Source.Width <= 0) or (Source.Height <= 0) or (Dest.Width <= 0) or (Dest.Height <= 0) then
    Exit;
  RequiredState;
  if FHandle = 0 then
    Exit;
  var Part := TBitmap.Create;
  try
    Part.PixelFormat := pf24bit;
    Part.SetSize(Source.Width, Source.Height);
    BitBlt(Part.FDC, 0, 0, Source.Width, Source.Height, Bitmap.FDC, Source.Left, Source.Top, SRCCOPY);
    if FBrush.Style <> bsClear then
      Winapi.Windows.FillRect(FHandle, Dest, FBrush.Handle);
    GdiTransparentBlt(FHandle, Dest.Left, Dest.Top, Dest.Width, Dest.Height, Part.FDC, 0, 0,
      Source.Width, Source.Height, UINT(ColorToRGB(Color) and $FFFFFF));
  finally
    Part.Free;
  end;
  Changed;
end;

procedure TCanvas.FillRect(const ARect: TRect);
begin
  RequiredState;
  Winapi.Windows.FillRect(FHandle, ARect, FBrush.Handle);
  Changed;
end;

procedure TCanvas.FrameRect(const ARect: TRect);
begin
  RequiredState;
  Winapi.Windows.FrameRect(FHandle, ARect, FBrush.Handle);
  Changed;
end;

procedure TCanvas.DrawFocusRect(const ARect: TRect);
begin
  RequiredState;
  Winapi.Windows.DrawFocusRect(FHandle, ARect);
  Changed;
end;

procedure TCanvas.TextOut(X, Y: Integer; const AText: string);
begin
  RequiredState;
  Winapi.Windows.TextOutW(FHandle, X, Y, PWideChar(AText), Length(AText));
  FPenPos := Point(X + TextWidth(AText), Y);
  Changed;
end;

procedure TCanvas.TextRect(ARect: TRect; X, Y: Integer; const AText: string);
begin
  RequiredState;
  var Options: UINT := ETO_CLIPPED;
  if FBrush.Style <> bsClear then
    Options := Options or ETO_OPAQUE;
  Winapi.Windows.ExtTextOutW(FHandle, X, Y, Options, @ARect, PWideChar(AText), Length(AText), nil);
  Changed;
end;

function TextFormatFlags(AFormat: TTextFormat): Cardinal;
const
  Flags: array[TTextFormats] of UINT = (DT_BOTTOM, DT_CALCRECT, DT_CENTER, DT_EDITCONTROL,
    DT_END_ELLIPSIS, DT_PATH_ELLIPSIS, DT_EXPANDTABS, DT_EXTERNALLEADING, DT_LEFT, 0 { tfModifyString },
    DT_NOCLIP, DT_NOPREFIX, DT_RIGHT, DT_RTLREADING, DT_SINGLELINE, DT_TOP, DT_VCENTER, DT_WORDBREAK,
    DT_HIDEPREFIX, $00080000 { DT_NOFULLWIDTHCHARBREAK }, DT_PREFIXONLY, DT_TABSTOP, DT_WORD_ELLIPSIS, 0 { tfComposited });
begin
  Result := 0;
  for var Item in AFormat do
    Result := Result or Flags[Item];
end;

procedure TCanvas.TextRect(var Rect: TRect; var Text: string; TextFormat: TTextFormat);
begin
  RequiredState;
  if FHandle = 0 then
    Exit;
  var Format := TextFormatFlags(TextFormat);
  var OldMode := Winapi.Windows.SetBkMode(FHandle, if FBrush.Style = bsClear then TRANSPARENT else OPAQUE);
  Winapi.Windows.DrawTextW(FHandle, PWideChar(UnicodeString(Text)), Length(Text), Rect, Format);
  Winapi.Windows.SetBkMode(FHandle, OldMode);
  Changed;
end;

function TCanvas.TextExtent(const AText: string): TSize;
begin
  Result := Default(TSize);
  SelectObjects;
  if FHandle <> 0 then
    Winapi.Windows.GetTextExtentPoint32W(FHandle, PWideChar(AText), Length(AText), Result);
end;

function TCanvas.TextWidth(const AText: string): Integer;
begin
  Result := TextExtent(AText).cx;
end;

function TCanvas.TextHeight(const AText: string): Integer;
begin
  Result := TextExtent(AText).cy;
end;

procedure TCanvas.Draw(X, Y: Integer; AGraphic: TGraphic);
begin
  if Assigned(AGraphic) and not AGraphic.Empty then
    AGraphic.Draw(Self, Bounds(X, Y, AGraphic.Width, AGraphic.Height));
  Changed;
end;

procedure TCanvas.StretchDraw(const ARect: TRect; AGraphic: TGraphic);
begin
  if Assigned(AGraphic) and not AGraphic.Empty then
    AGraphic.Draw(Self, ARect);
  Changed;
end;

procedure TCanvas.CopyRect(const ADest: TRect; ASource: TCanvas; const ASourceRect: TRect);
begin
  Winapi.Windows.StretchBlt(DrawnContext, ADest.Left, ADest.Top, ADest.Width, ADest.Height,
    ASource.DrawnContext, ASourceRect.Left, ASourceRect.Top, ASourceRect.Width, ASourceRect.Height, DWORD(FCopyMode));
  Changed;
end;

function TCanvas.GetClipRect: TRect;
begin
  Result := Default(TRect);
  if DrawnContext <> 0 then
    GetClipBox(FHandle, Result);
end;

function TCanvas.GetPixel(X, Y: Integer): TColor;
begin
  Result := TColor(Winapi.Windows.GetPixel(DrawnContext, X, Y));
end;

procedure TCanvas.SetPixel(X, Y: Integer; AValue: TColor);
begin
  Winapi.Windows.SetPixel(DrawnContext, X, Y, ColorToRGB(AValue));
  Changed;
end;

{ ---- TGraphic ---- }

constructor TGraphic.Create;
begin
  inherited Create;
end;

class function TGraphic.CanLoadFromStream(AStream: TStream): Boolean;
begin
  Result := False;
end;

procedure TGraphic.Changed(Sender: TObject);
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TGraphic.GetTransparent: Boolean;
begin
  Result := FTransparent;
end;

procedure TGraphic.SetTransparent(AValue: Boolean);
begin
  if FTransparent <> AValue then
  begin
    FTransparent := AValue;
    Changed(Self);
  end;
end;

function TGraphic.GetEmpty: Boolean;
begin
  Result := (Width <= 0) or (Height <= 0);
end;

procedure TGraphic.LoadFromFile(const AFileName: string);
begin
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TGraphic.SaveToFile(const AFileName: string);
begin
  var Stream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TGraphic.LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE);
begin
  raise EInvalidGraphic.CreateFmt('%s cannot read clipboard format %d', [ClassName, AFormat]);
end;

procedure TGraphic.SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE);
begin
  raise EInvalidGraphic.CreateFmt('%s cannot write to the clipboard', [ClassName]);
end;

procedure TGraphic.SetSize(AWidth, AHeight: Integer);
begin
  Width := AWidth;
  Height := AHeight;
end;

function TGraphic.GetPalette: HPALETTE;
begin
  Result := 0;
end;

procedure TGraphic.SetPalette(AValue: HPALETTE);
begin
end;

procedure TGraphic.ReadData(Stream: TStream);
begin
  LoadFromStream(Stream);
end;

procedure TGraphic.WriteData(Stream: TStream);
begin
  SaveToStream(Stream);
end;

{ ---- TBitmap ---- }

constructor TBitmap.Create;
begin
  inherited Create;
  FPixelFormat := pfDevice;
  FTransparentColor := clDefault;
end;

constructor TBitmap.Create(AWidth, AHeight: Integer);
begin
  Create;
  SetSize(AWidth, AHeight);
end;

destructor TBitmap.Destroy;
begin
  LeaveBrushes;
  FreeImage;
  FCanvas.Free;
  if FPalette <> 0 then
    DeleteObject(FPalette);
  inherited Destroy;
end;

procedure TBitmap.RenewBrushes;
begin
  if FBrushes = nil then
    Exit;
  AcquireSRWLockExclusive(BrushesLock);
  try
    { their OnChange is not called: a bitmap that is the pattern of its own canvas would change for ever }
    for var Brush in FBrushes do
      Brush.DropHandle;
  finally
    ReleaseSRWLockExclusive(BrushesLock);
  end;
end;

procedure TBitmap.LeaveBrushes;
begin
  if FBrushes = nil then
    Exit;
  AcquireSRWLockExclusive(BrushesLock);
  try
    for var Brush in FBrushes do
    begin
      Brush.DropHandle;
      Brush.FBitmap := nil;
    end;
    FBrushes := nil;
  finally
    ReleaseSRWLockExclusive(BrushesLock);
  end;
end;

procedure TBitmap.Changed(Sender: TObject);
begin
  RenewBrushes;
  inherited Changed(Sender);
end;

function TBitmap.BytesPerPixel: Integer;
begin
  Result := if FPixelFormat = pf24bit then 3 else 4;
end;

function TBitmap.Stride: Integer;
begin
  Result := ((FWidth * BytesPerPixel) + 3) and not 3;
end;

procedure TBitmap.FreeImage;
begin
  if FDC <> 0 then
  begin
    if Assigned(FCanvas) then
      FCanvas.OwnContext := 0;
    SelectObject(FDC, FOldBitmap);
    DeleteDC(FDC);
    FDC := 0;
  end;
  if FDIB <> 0 then
  begin
    DeleteObject(FDIB);
    FDIB := 0;
  end;
  FBits := nil;
  FHasOpaqueGround := False;
end;

function TBitmap.HasDrawnGround: Boolean;
begin
  Result := FHasOpaqueGround and FIsDrawnOn;
end;

{ what a new or a larger image shows (measured with Delphi 13): the brush of Canvas, and white when the bitmap has no
  canvas yet. White has all bits set then, of a brush's color the fourth byte is 0; bsClear leaves 0 }
procedure TBitmap.FillNew(AOldWidth, AOldHeight: Integer);
begin
  var Kept := Rect(0, 0, Min(AOldWidth, FWidth), Min(AOldHeight, FHeight));
  if (Kept.Right = FWidth) and (Kept.Bottom = FHeight) then
    Exit;
  if Kept.IsEmpty then
    Kept := Rect(0, 0, 0, 0);
  if FCanvas = nil then
    FHasOpaqueGround := True;

  if (FCanvas = nil) and Kept.IsEmpty and (FBits <> nil) then
  begin
    FillChar(FBits^, NativeInt(Stride) * FHeight, $FF);
    Exit;
  end;

  for var Below := False to True do
  begin
    var Area := if Below then Rect(0, Kept.Bottom, FWidth, FHeight) else Rect(Kept.Right, 0, FWidth, Kept.Bottom);
    if Area.IsEmpty then
      Continue;
    if FCanvas = nil then
      PatBlt(FDC, Area.Left, Area.Top, Area.Width, Area.Height, WHITENESS)
    else
      Winapi.Windows.FillRect(FDC, Area, FCanvas.Brush.Handle);
  end;
end;

{ a new DIB section for the current size and format, the old pixels kept
  where they overlap }
procedure TBitmap.Rebuild(AFills: Boolean);
var
  Info: TBitmapInfo;
  Bits: Pointer;
begin
  var OldDIB := FDIB;
  var OldDC := FDC;
  var OldBitmap := FOldBitmap;
  var OldBits := PCardinal(FBits);
  FDIB := 0;
  FDC := 0;
  FBits := nil;
  if (FWidth > 0) and (FHeight > 0) then
  begin
    Info := Default(TBitmapInfo);
    Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
    Info.bmiHeader.biWidth := FWidth;
    Info.bmiHeader.biHeight := FHeight;   { positive: bottom-up, as Delphi's }
    Info.bmiHeader.biPlanes := 1;
    Info.bmiHeader.biBitCount := BytesPerPixel * 8;
    Info.bmiHeader.biCompression := BI_RGB;
    if FPixelFormat = pf1bit then
      { a device bitmap, not a DIB section with two colors: GDI turns colors into its bits by the source's
        background color (the mask of a picture is made so), a DIB section by the nearest of its two }
      FDIB := CreateBitmap(FWidth, FHeight, 1, 1, nil)
    else
    begin
      FDIB := CreateDIBSection(0, Info, DIB_RGB_COLORS, Bits, 0, 0);
      FBits := Bits;
    end;
    FDC := CreateCompatibleDC(0);
    FOldBitmap := SelectObject(FDC, FDIB);
    var Old := Default(BITMAP);
    if OldDC <> 0 then
    begin
      GetObject(OldDIB, SizeOf(Old), @Old);
      { GDI looks for the source's background color with whole points, and a fourth byte is not a color: white would
        come out black. The old image goes after this }
      if (FPixelFormat = pf1bit) and (Old.bmBitsPixel = 32) and (OldBits <> nil) then
      begin
        GdiFlush;
        for var I := 1 to NativeInt(Old.bmWidth) * Old.bmHeight do
        begin
          OldBits^ := OldBits^ and $FFFFFF;
          Inc(OldBits);
        end;
      end;
      BitBlt(FDC, 0, 0, FWidth, FHeight, OldDC, 0, 0, SRCCOPY);
    end;
    if AFills then
      FillNew(Old.bmWidth, Old.bmHeight);
    { the points may be written through ScanLine next }
    GdiFlush;
  end
  else
    FHasOpaqueGround := False;
  if OldDC <> 0 then
  begin
    SelectObject(OldDC, OldBitmap);
    DeleteDC(OldDC);
  end;
  if OldDIB <> 0 then
    DeleteObject(OldDIB);
  if Assigned(FCanvas) then
    FCanvas.OwnContext := FDC;
  { not every change of the format tells it with Changed }
  RenewBrushes;
end;

function TBitmap.GetCanvas: TCanvas;
begin
  if not Assigned(FCanvas) then
  begin
    FCanvas := TCanvas.Create;
    FCanvas.OwnContext := FDC;
    FIsDrawnOn := True;
    { drawing on it changes the bitmap: a TPicture that holds it, and the control that shows that, hear of it }
    FCanvas.OnChange := Changed;
  end;
  Result := FCanvas;
end;

function TBitmap.GetScanLine(ARow: Integer): Pointer;
begin
  if (FBits = nil) or (ARow < 0) or (ARow >= FHeight) then
    raise EInvalidOperation.CreateFmt('Scan line %d out of range', [ARow]);
  { bottom-up: the top row is the last in memory }
  Result := PByte(FBits) + (FHeight - 1 - ARow) * Stride;
end;

procedure TBitmap.SetPixelFormat(AValue: TPixelFormat);
begin
  if FPixelFormat <> AValue then
  begin
    FPixelFormat := AValue;
    Rebuild;
  end;
end;

function TBitmap.GetHandle: HBITMAP;
begin
  Result := FDIB;
end;

function TBitmap.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TBitmap.GetHeight: Integer;
begin
  Result := FHeight;
end;

procedure TBitmap.SetWidth(AValue: Integer);
begin
  SetSize(AValue, FHeight);
end;

procedure TBitmap.SetHeight(AValue: Integer);
begin
  SetSize(FWidth, AValue);
end;

procedure TBitmap.SetSize(AWidth, AHeight: Integer);
begin
  if (AWidth <> FWidth) or (AHeight <> FHeight) then
  begin
    FWidth := Max(AWidth, 0);
    FHeight := Max(AHeight, 0);
    Rebuild;
    Changed(Self);
  end;
end;

procedure TBitmap.Draw(ACanvas: TCanvas; const ARect: TRect);
var
  Blend: TBlendFunction;
begin
  if (FDC = 0) or (ACanvas.DrawnContext = 0) then
    Exit;
  if FPixelFormat = pf1bit then
  begin
    { GDI gives the bits the canvas' colors: 1 the background (the brush), 0 the text (the font) }
    ACanvas.RequiredState;
    SetBkColor(ACanvas.DeviceContext, ColorToRGB(ACanvas.Brush.Color));
    StretchBlt(ACanvas.DeviceContext, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0, FWidth, FHeight,
      DWORD(ACanvas.CopyMode));
  end
  else if FTransparent and ((FPixelFormat = pf24bit) or (FAlphaFormat = afIgnored)) then
  begin
    { the comparison is with whole points: a 32 bit one's fourth byte is not a color, so through a 24 bit copy }
    var Key := UINT(GetTransparentColor and $FFFFFF);
    if FPixelFormat = pf24bit then
      GdiTransparentBlt(ACanvas.DeviceContext, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0, FWidth, FHeight, Key)
    else
    begin
      var Plain := TBitmap.Create;
      try
        Plain.PixelFormat := pf24bit;
        Plain.SetSize(FWidth, FHeight);
        BitBlt(Plain.FDC, 0, 0, FWidth, FHeight, FDC, 0, 0, SRCCOPY);
        GdiTransparentBlt(ACanvas.DeviceContext, ARect.Left, ARect.Top, ARect.Width, ARect.Height, Plain.FDC, 0, 0,
          FWidth, FHeight, Key);
      finally
        Plain.Free;
      end;
    end;
  end
  else if (FPixelFormat <> pf24bit) and (FAlphaFormat <> afIgnored) then
  begin
    Blend.BlendOp := AC_SRC_OVER;
    Blend.BlendFlags := 0;
    Blend.SourceConstantAlpha := 255;
    Blend.AlphaFormat := AC_SRC_ALPHA;
    GdiAlphaBlend(ACanvas.DeviceContext, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0,
      FWidth, FHeight, Blend);
  end
  else
    StretchBlt(ACanvas.DeviceContext, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0, FWidth, FHeight,
      DWORD(ACanvas.CopyMode));
end;

function TBitmap.GetPalette: HPALETTE;
begin
  Result := FPalette;
end;

{ the bitmap owns the palette it is given (Delphi's). Its points hold their colors themselves - there is no color
  table here - so they stay as they are }
procedure TBitmap.SetPalette(AValue: HPALETTE);
begin
  if AValue = FPalette then
    Exit;
  if FPalette <> 0 then
    DeleteObject(FPalette);
  FPalette := AValue;
  Changed(Self);
end;

{ Delphi's form of a bitmap in a stream of properties: the size of the file, then the file }
procedure TBitmap.ReadData(Stream: TStream);
var
  Size: Longint;
begin
  Stream.ReadBuffer(Size, SizeOf(Size));
  if Size <= 0 then
  begin
    SetSize(0, 0);
    Exit;
  end;
  var Image := TMemoryStream.Create;
  try
    Image.CopyFrom(Stream, Size);
    Image.Position := 0;
    LoadFromStream(Image);
  finally
    Image.Free;
  end;
end;

procedure TBitmap.WriteData(Stream: TStream);
begin
  var Image := TMemoryStream.Create;
  try
    if not Empty then
      SaveToStream(Image);
    var Size := Longint(Image.Size);
    Stream.WriteBuffer(Size, SizeOf(Size));
    if Size > 0 then
      Stream.WriteBuffer(Image.Memory^, Size);
  finally
    Image.Free;
  end;
end;

function TBitmap.HandleAllocated: Boolean;
begin
  Result := FDIB <> 0;
end;

function TBitmap.ReleaseHandle: HBITMAP;
begin
  Result := FDIB;
  if FDC <> 0 then
  begin
    if Assigned(FCanvas) then
      FCanvas.OwnContext := 0;
    SelectObject(FDC, FOldBitmap);
    DeleteDC(FDC);
    FDC := 0;
  end;
  FDIB := 0;
  FBits := nil;
  FWidth := 0;
  FHeight := 0;
  Changed(Self);
end;

procedure TBitmap.SetHandle(AValue: HBITMAP);
var
  Section: TDIBSection;
begin
  if AValue = FDIB then
    Exit;
  FreeImage;
  FWidth := 0;
  FHeight := 0;
  Section := Default(TDIBSection);
  var Got := if AValue <> 0 then GetObject(AValue, SizeOf(Section), @Section) else 0;
  if Got >= SizeOf(Section.dsBm) then
  begin
    var Depth := Section.dsBm.bmBitsPixel * Section.dsBm.bmPlanes;
    FWidth := Section.dsBm.bmWidth;
    FHeight := Abs(Section.dsBm.bmHeight);
    FPixelFormat := case Depth of
      1: pf1bit;
      24: pf24bit;
      else pf32bit;
    if (Got = SizeOf(Section)) and (Section.dsBm.bmBits <> nil) and (Depth in [24, 32]) and
      (Section.dsBmih.biHeight > 0) and (Section.dsBmih.biCompression = BI_RGB) then
    begin
      { a DIB section laid out as the bitmap's own: it is the image }
      FDIB := AValue;
      FBits := Section.dsBm.bmBits;
      FDC := CreateCompatibleDC(0);
      FOldBitmap := SelectObject(FDC, FDIB);
      if Assigned(FCanvas) then
        FCanvas.OwnContext := FDC;
    end
    else
    begin
      Rebuild(False);
      var Source := CreateCompatibleDC(0);
      var Before := SelectObject(Source, AValue);
      if FDC <> 0 then
        BitBlt(FDC, 0, 0, FWidth, FHeight, Source, 0, 0, SRCCOPY);
      SelectObject(Source, Before);
      DeleteDC(Source);
      DeleteObject(AValue);
    end;
  end;
  Changed(Self);
end;

function TBitmap.GetMonochrome: Boolean;
begin
  Result := FPixelFormat = pf1bit;
end;

procedure TBitmap.SetMonochrome(AValue: Boolean);
begin
  if AValue <> GetMonochrome then
    SetPixelFormat(if AValue then pf1bit else pfDevice);
end;

function TBitmap.GetTransparentColor: TColor;
begin
  if FTransparentColor <> clDefault then
    Result := ColorToRGB(FTransparentColor)
  else if FPixelFormat = pf1bit then
    Result := clWhite
  else if (FDC <> 0) and (FHeight > 0) then
    Result := TColor(Winapi.Windows.GetPixel(FDC, 0, FHeight - 1))
  else
    Result := clBlack;
  Result := TColor(Cardinal(Result) and $FFFFFF or $02000000);
end;

procedure TBitmap.SetTransparentColor(AValue: TColor);
begin
  if FTransparentColor <> AValue then
  begin
    FTransparentColor := AValue;
    FTransparentMode := if AValue = clDefault then tmAuto else tmFixed;
    Changed(Self);
  end;
end;

procedure TBitmap.SetTransparentMode(AValue: TTransparentMode);
begin
  if FTransparentMode <> AValue then
    { tmFixed: the color it has now, kept; tmAuto: the lowest left point's, whatever is drawn there }
    SetTransparentColor(if AValue = tmAuto then clDefault else TColor(Cardinal(GetTransparentColor) and $FFFFFF));
end;

function TBitmap.MonochromeBits: TBytes;
var
  Info: record
    Header: TBitmapInfoHeader;
    Colors: array[0..1] of TRGBQuad;
  end;
begin
  FillChar(Info, SizeOf(Info), 0);
  Info.Header.biSize := SizeOf(Info.Header);
  Info.Header.biWidth := FWidth;
  Info.Header.biHeight := FHeight;
  Info.Header.biPlanes := 1;
  Info.Header.biBitCount := 1;
  Info.Header.biCompression := BI_RGB;
  SetLength(Result, BytesPerScanline(FWidth, 1, 32) * FHeight);
  if (FDC = 0) or (Length(Result) = 0) then
    Exit;
  { GetDIBits wants the bitmap out of its device context }
  SelectObject(FDC, FOldBitmap);
  try
    GetDIBits(FDC, FDIB, 0, FHeight, @Result[0], PBitmapInfo(@Info), DIB_RGB_COLORS);
  finally
    SelectObject(FDC, FDIB);
  end;
end;

procedure TBitmap.Assign(Source: TPersistent);
begin
  if Source is TBitmap then
  begin
    var Other := TBitmap(Source);
    FPixelFormat := Other.FPixelFormat;
    FAlphaFormat := Other.FAlphaFormat;
    FTransparent := Other.FTransparent;
    FTransparentColor := Other.FTransparentColor;
    FTransparentMode := Other.FTransparentMode;
    FHandleType := Other.FHandleType;
    FreeImage;
    FWidth := Other.FWidth;
    FHeight := Other.FHeight;
    Rebuild(False);
    FHasOpaqueGround := Other.FHasOpaqueGround;
    FIsDrawnOn := Other.FIsDrawnOn or Assigned(FCanvas);
    if (FBits <> nil) and (Other.FBits <> nil) then
      Move(Other.FBits^, FBits^, Stride * FHeight)
    else if (FDC <> 0) and (Other.FDC <> 0) then
      BitBlt(FDC, 0, 0, FWidth, FHeight, Other.FDC, 0, 0, SRCCOPY);
    { as Delphi's: Button.Glyph.Assign(Bitmap) tells the button, which draws again }
    Changed(Self);
  end
  else if Source = nil then
    SetSize(0, 0)
  else
    inherited Assign(Source);
end;

procedure TBitmap.LoadFromStream(AStream: TStream);
var
  FileHeader: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
begin
  AStream.ReadBuffer(FileHeader, SizeOf(FileHeader));
  if FileHeader.bfType <> $4D42 then
    raise EInvalidGraphic.Create('Not a bitmap');
  AStream.ReadBuffer(Info, SizeOf(Info));
  { a screen shot on the clipboard names its colours' places: masks after the header, or in it when it is a longer
    one. They are the usual ones, or this is not read }
  var MasksSize := 0;
  var HasUsualMasks := False;
  if (Info.biCompression = BI_BITFIELDS) and (Info.biBitCount = 32) then
  begin
    var Masks: array[0..2] of DWORD;
    AStream.ReadBuffer(Masks, SizeOf(Masks));
    MasksSize := SizeOf(Masks);
    HasUsualMasks := (Masks[0] = $FF0000) and (Masks[1] = $FF00) and (Masks[2] = $FF);
  end;
  { one bit a point: as it was saved here (a monochrome bitmap) }
  var OneBit := (Info.biBitCount = 1) and (Info.biCompression = BI_RGB) and (Info.biSize >= SizeOf(Info));
  if not (OneBit or (Info.biBitCount in [24, 32])) or not ((Info.biCompression = BI_RGB) or HasUsualMasks) then
    raise EInvalidGraphic.Create('Only 1, 24 and 32 bit uncompressed bitmaps');
  { the header is what the file says: a size the rest of the stream cannot hold is not allocated, and no bits are
    read into an image that could not be made (60000 x 60000 in a 54 byte file wrote to nil) }
  var RowBytes: Int64 := ((Int64(Info.biWidth) * Info.biBitCount + 31) div 32) * 4;
  if (Info.biWidth <= 0) or (Info.biHeight = 0) or (Info.biHeight = Low(Integer)) or
    (RowBytes * Abs(Info.biHeight) > AStream.Size - (AStream.Position - MasksSize - SizeOf(Info) - SizeOf(FileHeader))) then
    raise EInvalidGraphic.Create('The bitmap is larger than its file');
  FPixelFormat := case Info.biBitCount of
    1: pf1bit;
    24: pf24bit;
    else pf32bit;
  FreeImage;
  FWidth := Info.biWidth;
  FHeight := Abs(Info.biHeight);
  Rebuild(False);
  if OneBit then
  begin
    if FDIB = 0 then
      raise EInvalidGraphic.Create('The bitmap could not be made');
    var Table: record
      Header: TBitmapInfoHeader;
      Colors: array[0..1] of TRGBQuad;
    end;
    FillChar(Table, SizeOf(Table), 0);
    Table.Header := Info;
    Table.Header.biSize := SizeOf(Table.Header);
    Table.Header.biClrUsed := 0;
    { the two colors follow the header, whatever its length }
    AStream.Position := AStream.Position - SizeOf(Info) + Info.biSize;
    AStream.ReadBuffer(Table.Colors, SizeOf(Table.Colors));
    AStream.Position := AStream.Position - SizeOf(Table.Colors) - Info.biSize - SizeOf(FileHeader) + FileHeader.bfOffBits;
    var Rows: TBytes;
    SetLength(Rows, RowBytes * FHeight);
    AStream.ReadBuffer(Rows[0], Length(Rows));
    SelectObject(FDC, FOldBitmap);
    try
      SetDIBits(FDC, FDIB, 0, FHeight, @Rows[0], PBitmapInfo(@Table), DIB_RGB_COLORS);
    finally
      SelectObject(FDC, FDIB);
    end;
    Changed(Self);
    Exit;
  end;
  if FBits = nil then
    raise EInvalidGraphic.Create('The bitmap could not be made');
  AStream.Position := AStream.Position - MasksSize - SizeOf(Info) - SizeOf(FileHeader) + FileHeader.bfOffBits;
  if Info.biHeight > 0 then
    AStream.ReadBuffer(FBits^, Stride * FHeight)
  else
    for var Row := 0 to FHeight - 1 do
      AStream.ReadBuffer(GetScanLine(Row)^, Stride);
  Changed(Self);
end;

{ a BITMAP resource is a .bmp file without its file header: the header is put before it }
procedure TBitmap.LoadFromResourceName(AInstance: THandle; const AResName: string);
begin
  LoadFromResource(TResourceStream.Create(AInstance, AResName, PChar(NativeUInt(2)) { RT_BITMAP }));
end;

procedure TBitmap.LoadFromResourceID(AInstance: THandle; AResID: Integer);
begin
  LoadFromResource(TResourceStream.CreateFromID(AInstance, AResID, PChar(NativeUInt(2)) { RT_BITMAP }));
end;

procedure TBitmap.LoadFromResource(Resource: TResourceStream);
var
  FileHeader: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
begin
  try
    if Resource.Size < SizeOf(Info) then
      raise EInvalidGraphic.Create('Not a bitmap');
    Resource.ReadBuffer(Info, SizeOf(Info));
    Resource.Position := 0;

    FileHeader := Default(TBitmapFileHeader);
    FileHeader.bfType := $4D42;
    FileHeader.bfSize := SizeOf(FileHeader) + Resource.Size;
    FileHeader.bfOffBits := SizeOf(FileHeader) + Info.biSize;
    if (Info.biCompression = BI_BITFIELDS) and (Info.biSize = SizeOf(Info)) then
      Inc(FileHeader.bfOffBits, 3 * SizeOf(DWORD));
    { a color table (a one bit bitmap's two colors) comes before the bits }
    if Info.biBitCount <= 8 then
      Inc(FileHeader.bfOffBits, SizeOf(DWORD) * (if Info.biClrUsed <> 0 then Info.biClrUsed else DWORD(1) shl Info.biBitCount));

    var Whole := TMemoryStream.Create;
    try
      Whole.WriteBuffer(FileHeader, SizeOf(FileHeader));
      Whole.CopyFrom(Resource, Resource.Size);
      Whole.Position := 0;
      LoadFromStream(Whole);
    finally
      Whole.Free;
    end;
  finally
    Resource.Free;
  end;
end;

procedure TBitmap.SaveToStream(AStream: TStream);
const
  { black and white: the table of a one bit bitmap }
  TwoColors: array[0..1] of DWORD = ($00000000, $00FFFFFF);
var
  FileHeader: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
begin
  Info := Default(TBitmapInfoHeader);
  Info.biSize := SizeOf(Info);
  Info.biWidth := FWidth;
  Info.biHeight := FHeight;
  Info.biPlanes := 1;
  Info.biBitCount := BytesPerPixel * 8;
  Info.biCompression := BI_RGB;
  FileHeader := Default(TBitmapFileHeader);
  FileHeader.bfType := $4D42;
  if FPixelFormat = pf1bit then
  begin
    var Rows := MonochromeBits;
    Info.biBitCount := 1;
    FileHeader.bfOffBits := SizeOf(FileHeader) + SizeOf(Info) + SizeOf(TwoColors);
    FileHeader.bfSize := FileHeader.bfOffBits + DWORD(Length(Rows));
    AStream.WriteBuffer(FileHeader, SizeOf(FileHeader));
    AStream.WriteBuffer(Info, SizeOf(Info));
    AStream.WriteBuffer(TwoColors, SizeOf(TwoColors));
    if Length(Rows) > 0 then
      AStream.WriteBuffer(Rows[0], Length(Rows));
    Exit;
  end;
  FileHeader.bfOffBits := SizeOf(FileHeader) + SizeOf(Info);
  FileHeader.bfSize := FileHeader.bfOffBits + DWORD(Stride * FHeight);
  AStream.WriteBuffer(FileHeader, SizeOf(FileHeader));
  AStream.WriteBuffer(Info, SizeOf(Info));
  if FBits <> nil then
    AStream.WriteBuffer(FBits^, Stride * FHeight);
end;

{ ---- TIcon ---- }

function TIcon.GetTransparent: Boolean;
begin
  Result := True;
end;

procedure TIcon.SetTransparent(AValue: Boolean);
begin
end;

destructor TIcon.Destroy;
begin
  SetHandle(0);
  inherited Destroy;
end;

procedure TIcon.SetHandle(AValue: HICON);
begin
  if FHandle = AValue then
    Exit;
  if FHandle <> 0 then
    DestroyIcon(FHandle);
  FHandle := AValue;
  ReadSize;
  Changed(Self);
end;

procedure TIcon.ReadSize;
var
  Info: TIconInfo;
  Bits: Winapi.Windows.BITMAP;
begin
  FWidth := 0;
  FHeight := 0;
  if (FHandle = 0) or not GetIconInfo(FHandle, Info) then
    Exit;
  try
    if GetObject(Info.hbmColor, SizeOf(Bits), @Bits) <> 0 then
    begin
      FWidth := Bits.bmWidth;
      FHeight := Bits.bmHeight;
    end
    else if GetObject(Info.hbmMask, SizeOf(Bits), @Bits) <> 0 then
    begin
      { a monochrome icon: the mask holds both halves }
      FWidth := Bits.bmWidth;
      FHeight := Bits.bmHeight div 2;
    end;
  finally
    if Info.hbmColor <> 0 then
      DeleteObject(Info.hbmColor);
    if Info.hbmMask <> 0 then
      DeleteObject(Info.hbmMask);
  end;
end;

function TIcon.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TIcon.GetHeight: Integer;
begin
  Result := FHeight;
end;

procedure TIcon.SetWidth(AValue: Integer);
begin
  FWidth := AValue;
end;

procedure TIcon.SetHeight(AValue: Integer);
begin
  FHeight := AValue;
end;

function TIcon.GetEmpty: Boolean;
begin
  Result := FHandle = 0;
end;

procedure TIcon.Draw(ACanvas: TCanvas; const ARect: TRect);
begin
  if (FHandle <> 0) and (ACanvas.DrawnContext <> 0) then
    DrawIconEx(ACanvas.DeviceContext, ARect.Left, ARect.Top, FHandle, ARect.Width, ARect.Height, 0, 0, DI_NORMAL);
end;

procedure TIcon.Assign(Source: TPersistent);
begin
  if Source is TIcon then
    SetHandle(if TIcon(Source).FHandle <> 0 then CopyIcon(TIcon(Source).FHandle) else 0)
  else if Source = nil then
    SetHandle(0)
  else
    inherited Assign(Source);
end;

function TIcon.ReleaseHandle: HICON;
begin
  Result := FHandle;
  FHandle := 0;
  FWidth := 0;
  FHeight := 0;
end;

procedure TIcon.LoadFromResourceName(AInstance: THandle; const AResName: string);
begin
  var Loaded := HICON(LoadImageW(AInstance, PWideChar(AResName), IMAGE_ICON, 0, 0, LR_DEFAULTSIZE));
  if Loaded = 0 then
    raise EResNotFound.CreateFmt('Resource "%s" not found', [AResName]);
  Handle := Loaded;
end;

procedure TIcon.LoadFromResourceID(AInstance: THandle; AResID: Integer);
begin
  LoadFromResourceName(AInstance, '#' + IntToStr(AResID));
end;

procedure TIcon.LoadFromFile(const AFileName: string);
begin
  SetHandle(LoadImageW(0, PWideChar(AFileName), IMAGE_ICON, 0, 0, LR_LOADFROMFILE or LR_DEFAULTSIZE));
  if FHandle = 0 then
    raise EInvalidGraphic.CreateFmt('Cannot load the icon %s', [AFileName]);
end;

{ an .ico file's best image for the default icon size }
procedure TIcon.LoadFromStream(AStream: TStream);
begin
  var Bytes: TBytes;
  SetLength(Bytes, AStream.Size - AStream.Position);
  if Length(Bytes) > 0 then
    AStream.ReadBuffer(Bytes[0], Length(Bytes));
  if Length(Bytes) < 6 + 16 then
    raise EInvalidGraphic.Create('Not an icon');
  var Offset := LookupIconIdFromDirectoryEx(@Bytes[0], True, 0, 0, LR_DEFAULTCOLOR);
  if Offset <= 0 then
    raise EInvalidGraphic.Create('Not an icon');
  { the directory entry's size of that image: bytes 8..11 of its 16-byte entry }
  var ImageSize := Length(Bytes) - Offset;
  SetHandle(CreateIconFromResourceEx(@Bytes[Offset], ImageSize, True, $00030000, 0, 0, LR_DEFAULTCOLOR));
end;

procedure TIcon.SaveToStream(AStream: TStream);
begin
  raise EInvalidGraphic.Create('Saving icons is not supported');
end;

{ ---- TPicture ---- }

type
  TFileFormat = record
    Extension: string;
    Description: string;
    GraphicClass: TGraphicClass;
  end;

var
  FileFormats: array of TFileFormat;

class procedure TPicture.RegisterFileFormat(const AExtension, ADescription: string; AGraphicClass: TGraphicClass);
begin
  var Entry: TFileFormat;
  Entry.Extension := LowerCase(AExtension.TrimLeft(['.']));
  Entry.Description := ADescription;
  Entry.GraphicClass := AGraphicClass;
  FileFormats := FileFormats + [Entry];
end;

class procedure TPicture.UnregisterGraphicClass(AGraphicClass: TGraphicClass);
begin
  for var Index := High(FileFormats) downto 0 do
    if FileFormats[Index].GraphicClass.InheritsFrom(AGraphicClass) then
      Delete(FileFormats, Index, 1);
end;

class function TPicture.GraphicClassOf(const AExtension: string): TGraphicClass;
begin
  var Wanted := LowerCase(AExtension.TrimLeft(['.']));
  { the last registered first, as Delphi's }
  for var Index := High(FileFormats) downto 0 do
    if FileFormats[Index].Extension = Wanted then
      Exit(FileFormats[Index].GraphicClass);
  Result := nil;
end;

class function TPicture.FileFilter: string;
begin
  Result := '';
  for var Index := 0 to High(FileFormats) do
  begin
    var Entry := FileFormats[Index];
    { another class took the extension over: once in the list }
    if GraphicClassOf(Entry.Extension) <> Entry.GraphicClass then
      Continue;
    if Result <> '' then
      Result := Result + '|';
    Result := Result + Format('%s (*.%s)|*.%1:s', [Entry.Description, Entry.Extension]);
  end;
end;

destructor TPicture.Destroy;
begin
  FGraphic.Free;
  inherited Destroy;
end;

procedure TPicture.GraphicChanged(Sender: TObject);
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TPicture.SetGraphic(AValue: TGraphic);
begin
  if AValue = FGraphic then
    Exit;
  var NewGraphic: TGraphic := nil;
  if Assigned(AValue) then
  begin
    NewGraphic := TGraphicClass(AValue.ClassType).Create;
    NewGraphic.Assign(AValue);
    NewGraphic.OnChange := GraphicChanged;
  end;
  FGraphic.Free;
  FGraphic := NewGraphic;
  GraphicChanged(Self);
end;

procedure TPicture.ForceType(AClass: TGraphicClass);
begin
  if not (FGraphic is AClass) then
  begin
    FGraphic.Free;
    FGraphic := AClass.Create;
    FGraphic.OnChange := GraphicChanged;
  end;
end;

function TPicture.GetBitmap: TBitmap;
begin
  ForceType(TBitmap);
  Result := TBitmap(FGraphic);
end;

function TPicture.GetIcon: TIcon;
begin
  ForceType(TIcon);
  Result := TIcon(FGraphic);
end;

function TPicture.GetWidth: Integer;
begin
  Result := if Assigned(FGraphic) then FGraphic.Width else 0;
end;

function TPicture.GetHeight: Integer;
begin
  Result := if Assigned(FGraphic) then FGraphic.Height else 0;
end;

procedure TPicture.Assign(Source: TPersistent);
begin
  if Source is TPicture then
    SetGraphic(TPicture(Source).FGraphic)
  else if Source is TGraphic then
    SetGraphic(TGraphic(Source))
  else if Source = nil then
    SetGraphic(nil)
  else
    inherited Assign(Source);
end;

function GraphicFilter(GraphicClass: TGraphicClass): string;
begin
  Result := '';
  var Masks := '';
  for var Entry in FileFormats do
    if Entry.GraphicClass.InheritsFrom(GraphicClass) and
      ((TPicture.GraphicClassOf(Entry.Extension) = Entry.GraphicClass) or
       not TPicture.GraphicClassOf(Entry.Extension).InheritsFrom(GraphicClass)) then
    begin
      if Result <> '' then
        Result := Result + '|';
      Result := Result + Format('%s (*.%s)|*.%1:s', [Entry.Description, Entry.Extension]);
      Masks := Masks + (if Masks = '' then '*.' + Entry.Extension else ';*.' + Entry.Extension);
    end;
  { several formats: an "All" entry first, as Delphi's }
  if Pos(';', Masks) > 0 then
    Result := 'All (' + Masks + ')|' + Masks + '|' + Result;
end;

function GraphicExtension(GraphicClass: TGraphicClass): string;
begin
  for var Entry in FileFormats do
    if Entry.GraphicClass.InheritsFrom(GraphicClass) then
      Exit(Entry.Extension);
  Result := '';
end;

procedure TPicture.LoadFromFile(const AFileName: string);
begin
  var GraphicClass := GraphicClassOf(ExtractFileExt(AFileName));
  if not Assigned(GraphicClass) then
    raise EInvalidGraphic.CreateFmt('Unknown picture file extension (%s)', [ExtractFileExt(AFileName)]);
  var NewGraphic := GraphicClass.Create;
  try
    NewGraphic.LoadFromFile(AFileName);
  except
    NewGraphic.Free;
    raise;
  end;
  FGraphic.Free;
  FGraphic := NewGraphic;
  FGraphic.OnChange := GraphicChanged;
  GraphicChanged(Self);
end;

procedure TPicture.SaveToFile(const AFileName: string);
begin
  if Assigned(FGraphic) then
    FGraphic.SaveToFile(AFileName);
end;

{ a stream holds a bitmap here (Delphi reads the class from a .dfm's header) }
procedure TPicture.LoadFromStream(AStream: TStream);
begin
  { Delphi's: the registered class that says it reads the stream; a bitmap otherwise }
  for var Index := High(FileFormats) downto 0 do
    if FileFormats[Index].GraphicClass.CanLoadFromStream(AStream) then
    begin
      var NewGraphic := FileFormats[Index].GraphicClass.Create;
      try
        NewGraphic.LoadFromStream(AStream);
      except
        NewGraphic.Free;
        raise;
      end;
      FGraphic.Free;
      FGraphic := NewGraphic;
      FGraphic.OnChange := GraphicChanged;
      GraphicChanged(Self);
      Exit;
    end;
  GetBitmap.LoadFromStream(AStream);
end;

procedure TPicture.SaveToStream(AStream: TStream);
begin
  if Assigned(FGraphic) then
    FGraphic.SaveToStream(AStream);
end;

{ a form file's file("a.png") for a property of this TPicture (a Delphi component's Picture) }
procedure LoadPictureFileValue(AObject: TObject; const ABytes: TBytes; const AName: string);
begin
  var Stream := TBytesStream.Create(ABytes);
  try
    TPicture(AObject).LoadFromStream(Stream);
  finally
    Stream.Free;
  end;
end;

{ a form file's file("a.bmp") for a TBitmap property (a Delphi button's Glyph). A 32 bit file that carries an alpha
  is drawn with it; one whose fourth bytes are all 0 has none (it would be invisible) and is drawn opaque }
procedure LoadBitmapFileValue(AObject: TObject; const ABytes: TBytes; const AName: string);
begin
  var Target := TBitmap(AObject);
  var Stream := TBytesStream.Create(ABytes);
  try
    Target.LoadFromStream(Stream);
  finally
    Stream.Free;
  end;

  Target.AlphaFormat := afIgnored;
  if Target.PixelFormat = pf32bit then
    for var Row := 0 to Target.Height - 1 do
    begin
      var Line := PByte(Target.ScanLine[Row]);
      for var Column := 0 to Target.Width - 1 do
        if Line[Column * 4 + 3] <> 0 then
        begin
          Target.AlphaFormat := afDefined;
          Exit;
        end;
    end;
end;

initialization
  RegisterFileValueClass(TPicture, @LoadPictureFileValue);
  RegisterFileValueClass(TBitmap, @LoadBitmapFileValue);
  TPicture.RegisterFileFormat('bmp', 'Bitmaps', TBitmap);
  TPicture.RegisterFileFormat('ico', 'Icons', TIcon);
  { System.UITypes leaves the system color lookup to a graphics unit (Delphi's Vcl.Graphics) }
  TColorRec.ColorToRGB := @ColorToRGB;
  { TCanvas.RequiredState's of a new canvas }
  FirstFontHandle := CreateFont(-12, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
    CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, 'Segoe UI');

end.
