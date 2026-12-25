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
    FOnChange: TNotifyEvent;
    FHandle: HFONT;
    function GetHandle: HFONT;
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
    { a GDI font of these properties, made on first use and again after a change }
    property Handle: HFONT read GetHandle;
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

  TBrush = class(TPersistent)
  private
    FColor: TColor;
    FStyle: TBrushStyle;
    FHandle: HBRUSH;
    FOnChange: TNotifyEvent;
    procedure SetColor(AValue: TColor);
    procedure SetStyle(AValue: TBrushStyle);
    function GetHandle: HBRUSH;
    procedure Changed;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    property Handle: HBRUSH read GetHandle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Color: TColor read FColor write SetColor;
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
    function GetHandle: HPEN;
    procedure Changed;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    property Handle: HPEN read GetHandle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Color: TColor read FColor write SetColor default clBlack;
    property Mode: TPenMode read FMode write FMode default pmCopy;
    property Style: TPenStyle read FStyle write SetStyle default psSolid;
    property Width: Integer read FWidth write SetWidth default 1;
  end;

  TGraphic = class;

  { a GDI device context with Delphi's drawing methods }
  TCanvas = class(TPersistent)
  private
    FHandle: HDC;
    FFont: TFont;
    FBrush: TBrush;
    FPen: TPen;
    FFontHandle: HFONT;
    FPenPos: TPoint;
    FOnChange: TNotifyEvent;
    procedure SetHandle(AValue: HDC);
    procedure ObjectChanged(Sender: TObject);
    procedure SetFont(AValue: TFont);
    procedure SetBrush(AValue: TBrush);
    procedure SetPen(AValue: TPen);
    function GetClipRect: TRect;
    function GetPixel(X, Y: Integer): TColor;
    procedure SetPixel(X, Y: Integer; AValue: TColor);
  protected
    procedure RequiredState;
    procedure ReleaseFont;
    { something was drawn (Delphi): a bitmap tells who holds it, through its own OnChange }
    procedure Changed; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    procedure &Lock;
    procedure Unlock;
    procedure MoveTo(X, Y: Integer);
    procedure LineTo(X, Y: Integer);
    procedure Rectangle(X1, Y1, X2, Y2: Integer); overload;
    procedure Rectangle(const ARect: TRect); overload;
    procedure Ellipse(X1, Y1, X2, Y2: Integer); overload;
    procedure Ellipse(const ARect: TRect); overload;
    procedure RoundRect(X1, Y1, X2, Y2, X3, Y3: Integer);
    procedure FillRect(const ARect: TRect);
    procedure FrameRect(const ARect: TRect);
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
    property Handle: HDC read FHandle write SetHandle;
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
  protected
    procedure Changed(Sender: TObject); virtual;
    function GetWidth: Integer; virtual; abstract;
    function GetHeight: Integer; virtual; abstract;
    procedure SetWidth(AValue: Integer); virtual; abstract;
    procedure SetHeight(AValue: Integer); virtual; abstract;
    function GetEmpty: Boolean; virtual;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); virtual; abstract;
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
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;
  TGraphicClass = class of TGraphic;

  { a bottom-up DIB section (as Delphi's: ScanLine[0] is the top row) }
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
    FTransparent: Boolean;
    procedure Rebuild;
    procedure FreeImage;
    function GetCanvas: TCanvas;
    function GetScanLine(ARow: Integer): Pointer;
    procedure SetPixelFormat(AValue: TPixelFormat);
    function GetHandle: HBITMAP;
    function BytesPerPixel: Integer;
    function Stride: Integer;
  protected
    function GetWidth: Integer; override;
    function GetHeight: Integer; override;
    procedure SetWidth(AValue: Integer); override;
    procedure SetHeight(AValue: Integer); override;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
  public
    constructor Create; overload; override;
    constructor Create(AWidth, AHeight: Integer); overload;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure SetSize(AWidth, AHeight: Integer); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    { Delphi's: a BITMAP resource of a module, by name (24 and 32 bit, as LoadFromStream) }
    procedure LoadFromResourceName(AInstance: THandle; const AResName: string);
    property Canvas: TCanvas read GetCanvas;
    property Handle: HBITMAP read GetHandle;
    property PixelFormat: TPixelFormat read FPixelFormat write SetPixelFormat;
    property AlphaFormat: TAlphaFormat read FAlphaFormat write FAlphaFormat;
    property ScanLine[ARow: Integer]: Pointer read GetScanLine;
    property Transparent: Boolean read FTransparent write FTransparent;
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
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
  public
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    procedure LoadFromFile(const AFileName: string); override;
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

{ A system color (clBtnFace ...) as its current RGB; other colors unchanged. }
function ColorToRGB(AColor: TColor): Longint;

{ the windowless platform's frame a control's Canvas.Handle stands for while it
  paints: code that binds its own Direct2D canvas to that DC (BeginDraw(Canvas.Handle,
  ...)) draws on the frame instead. The control surface registers the pair for the
  length of a paint; ATarget is the frame's ID2D1RenderTarget. }
procedure SetPaintFrame(ADC: HDC; const ATarget: IUnknown);
function PaintFrameFor(ADC: HDC; out ATarget: IUnknown): Boolean;

implementation

uses
  Vcl.FormFile,
  { a TColor property as JSON ("#RRGGBB"): registered with whatever has one }
  Vcl.ObjectJsonTypes;

threadvar
  PaintFrameDC: HDC;
  PaintFrameTarget: Pointer;

procedure SetPaintFrame(ADC: HDC; const ATarget: IUnknown);
begin
  PaintFrameDC := ADC;
  PaintFrameTarget := Pointer(ATarget);
end;

function PaintFrameFor(ADC: HDC; out ATarget: IUnknown): Boolean;
begin
  Result := (ADC <> 0) and (ADC = PaintFrameDC) and (PaintFrameTarget <> nil);
  ATarget := if Result then IUnknown(PaintFrameTarget) else nil;
end;

function GdiAlphaBlend(hdcDest: HDC; xoriginDest, yoriginDest, wDest, hDest: Integer; hdcSrc: HDC;
  xoriginSrc, yoriginSrc, wSrc, hSrc: Integer; ftn: TBlendFunction): BOOL; stdcall; external 'gdi32.dll' name 'GdiAlphaBlend';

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
function ColorToRGB(AColor: TColor): Longint;
begin
  if AColor < 0 then
    Result := Longint(GetSysColor(AColor and $000000FF))
  else
    Result := AColor;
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
  end;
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
  if FHandle <> 0 then
    DeleteObject(FHandle);
  inherited Destroy;
end;

procedure TBrush.Changed;
begin
  if FHandle <> 0 then
  begin
    DeleteObject(FHandle);
    FHandle := 0;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TBrush.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TBrush.SetStyle(AValue: TBrushStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed;
  end;
end;

function TBrush.GetHandle: HBRUSH;
const
  Hatches: array[bsHorizontal..bsDiagCross] of Integer = (HS_HORIZONTAL, HS_VERTICAL, HS_FDIAGONAL,
    HS_BDIAGONAL, HS_CROSS, HS_DIAGCROSS);
begin
  if FHandle = 0 then
    FHandle := case FStyle of
      bsClear: GetStockObject(NULL_BRUSH);
      bsSolid: CreateSolidBrush(ColorToRGB(FColor));
      else CreateHatchBrush(Hatches[FStyle], ColorToRGB(FColor));
  Result := FHandle;
end;

procedure TBrush.Assign(Source: TPersistent);
begin
  if Source is TBrush then
  begin
    FColor := TBrush(Source).FColor;
    FStyle := TBrush(Source).FStyle;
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
  if FHandle <> 0 then
  begin
    DeleteObject(FHandle);
    FHandle := 0;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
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
  if FWidth <> AValue then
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
  if FHandle = 0 then
    FHandle := CreatePen(Styles[FStyle], FWidth, ColorToRGB(FColor));
  Result := FHandle;
end;

procedure TPen.Assign(Source: TPersistent);
begin
  if Source is TPen then
  begin
    FColor := TPen(Source).FColor;
    FWidth := TPen(Source).FWidth;
    FStyle := TPen(Source).FStyle;
    FMode := TPen(Source).FMode;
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
  if FFontHandle <> 0 then
  begin
    if FHandle <> 0 then
      SelectObject(FHandle, GetStockObject(DEFAULT_GUI_FONT));
    DeleteObject(FFontHandle);
    FFontHandle := 0;
  end;
end;

procedure TCanvas.SetHandle(AValue: HDC);
begin
  if FHandle <> AValue then
  begin
    ReleaseFont;
    FHandle := AValue;
  end;
end;

procedure TCanvas.ObjectChanged(Sender: TObject);
begin
  if Sender = FFont then
    ReleaseFont;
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

{ the GDI objects of Font, Brush and Pen selected into the DC }
procedure TCanvas.RequiredState;
var
  LogFont: TLogFontW;
begin
  if FHandle = 0 then
    Exit;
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
  SelectObject(FHandle, FFontHandle);
  SetTextColor(FHandle, ColorToRGB(FFont.Color));
  SelectObject(FHandle, FBrush.Handle);
  SelectObject(FHandle, FPen.Handle);
  if FBrush.Style = bsClear then
    SetBkMode(FHandle, TRANSPARENT)
  else
  begin
    SetBkMode(FHandle, OPAQUE);
    SetBkColor(FHandle, ColorToRGB(FBrush.Color));
  end;
end;

procedure TCanvas.Lock;
begin
end;

procedure TCanvas.Unlock;
begin
end;

procedure TCanvas.MoveTo(X, Y: Integer);
begin
  if FHandle <> 0 then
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

procedure TCanvas.TextRect(var Rect: TRect; var Text: string; TextFormat: TTextFormat);
const
  Flags: array[TTextFormats] of UINT = (DT_BOTTOM, DT_CALCRECT, DT_CENTER, DT_EDITCONTROL,
    DT_END_ELLIPSIS, DT_PATH_ELLIPSIS, DT_EXPANDTABS, DT_EXTERNALLEADING, DT_LEFT, 0 { tfModifyString },
    DT_NOCLIP, DT_NOPREFIX, DT_RIGHT, DT_RTLREADING, DT_SINGLELINE, DT_TOP, DT_VCENTER, DT_WORDBREAK,
    DT_HIDEPREFIX, $00080000 { DT_NOFULLWIDTHCHARBREAK }, DT_PREFIXONLY, DT_TABSTOP, DT_WORD_ELLIPSIS, 0 { tfComposited });
begin
  RequiredState;
  if FHandle = 0 then
    Exit;
  var Format: UINT := 0;
  for var Item in TextFormat do
    Format := Format or Flags[Item];
  var OldMode := Winapi.Windows.SetBkMode(FHandle, if FBrush.Style = bsClear then TRANSPARENT else OPAQUE);
  Winapi.Windows.DrawTextW(FHandle, PWideChar(UnicodeString(Text)), Length(Text), Rect, Format);
  Winapi.Windows.SetBkMode(FHandle, OldMode);
  Changed;
end;

function TCanvas.TextExtent(const AText: string): TSize;
begin
  Result := Default(TSize);
  RequiredState;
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
  Winapi.Windows.StretchBlt(FHandle, ADest.Left, ADest.Top, ADest.Width, ADest.Height, ASource.Handle,
    ASourceRect.Left, ASourceRect.Top, ASourceRect.Width, ASourceRect.Height, SRCCOPY);
  Changed;
end;

function TCanvas.GetClipRect: TRect;
begin
  Result := Default(TRect);
  if FHandle <> 0 then
    GetClipBox(FHandle, Result);
end;

function TCanvas.GetPixel(X, Y: Integer): TColor;
begin
  Result := TColor(Winapi.Windows.GetPixel(FHandle, X, Y));
end;

procedure TCanvas.SetPixel(X, Y: Integer; AValue: TColor);
begin
  Winapi.Windows.SetPixel(FHandle, X, Y, ColorToRGB(AValue));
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

{ ---- TBitmap ---- }

constructor TBitmap.Create;
begin
  inherited Create;
  FPixelFormat := pfDevice;
end;

constructor TBitmap.Create(AWidth, AHeight: Integer);
begin
  Create;
  SetSize(AWidth, AHeight);
end;

destructor TBitmap.Destroy;
begin
  FreeImage;
  FCanvas.Free;
  inherited Destroy;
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
      FCanvas.Handle := 0;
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
end;

{ a new DIB section for the current size and format, the old pixels kept
  where they overlap }
procedure TBitmap.Rebuild;
var
  Info: TBitmapInfo;
  Bits: Pointer;
begin
  var OldDIB := FDIB;
  var OldDC := FDC;
  var OldBitmap := FOldBitmap;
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
    FDIB := CreateDIBSection(0, Info, DIB_RGB_COLORS, Bits, 0, 0);
    FBits := Bits;
    FDC := CreateCompatibleDC(0);
    FOldBitmap := SelectObject(FDC, FDIB);
    if OldDC <> 0 then
      BitBlt(FDC, 0, 0, FWidth, FHeight, OldDC, 0, 0, SRCCOPY);
  end;
  if OldDC <> 0 then
  begin
    SelectObject(OldDC, OldBitmap);
    DeleteDC(OldDC);
  end;
  if OldDIB <> 0 then
    DeleteObject(OldDIB);
  if Assigned(FCanvas) then
    FCanvas.Handle := FDC;
end;

function TBitmap.GetCanvas: TCanvas;
begin
  if not Assigned(FCanvas) then
  begin
    FCanvas := TCanvas.Create;
    FCanvas.Handle := FDC;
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
  if (FDC = 0) or (ACanvas.Handle = 0) then
    Exit;
  if (FPixelFormat <> pf24bit) and (FAlphaFormat <> afIgnored) then
  begin
    Blend.BlendOp := AC_SRC_OVER;
    Blend.BlendFlags := 0;
    Blend.SourceConstantAlpha := 255;
    Blend.AlphaFormat := AC_SRC_ALPHA;
    GdiAlphaBlend(ACanvas.Handle, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0,
      FWidth, FHeight, Blend);
  end
  else
    StretchBlt(ACanvas.Handle, ARect.Left, ARect.Top, ARect.Width, ARect.Height, FDC, 0, 0, FWidth, FHeight, SRCCOPY);
end;

procedure TBitmap.Assign(Source: TPersistent);
begin
  if Source is TBitmap then
  begin
    var Other := TBitmap(Source);
    FPixelFormat := Other.FPixelFormat;
    FAlphaFormat := Other.FAlphaFormat;
    FTransparent := Other.FTransparent;
    FreeImage;
    FWidth := Other.FWidth;
    FHeight := Other.FHeight;
    Rebuild;
    if (FBits <> nil) and (Other.FBits <> nil) then
      Move(Other.FBits^, FBits^, Stride * FHeight);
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
  if not (Info.biBitCount in [24, 32]) or not ((Info.biCompression = BI_RGB) or HasUsualMasks) then
    raise EInvalidGraphic.Create('Only 24 and 32 bit uncompressed bitmaps');
  { the header is what the file says: a size the rest of the stream cannot hold is not allocated, and no bits are
    read into an image that could not be made (60000 x 60000 in a 54 byte file wrote to nil) }
  var RowBytes: Int64 := ((Int64(Info.biWidth) * Info.biBitCount + 31) div 32) * 4;
  if (Info.biWidth <= 0) or (Info.biHeight = 0) or (Info.biHeight = Low(Integer)) or
    (RowBytes * Abs(Info.biHeight) > AStream.Size - (AStream.Position - MasksSize - SizeOf(Info) - SizeOf(FileHeader))) then
    raise EInvalidGraphic.Create('The bitmap is larger than its file');
  FPixelFormat := if Info.biBitCount = 24 then pf24bit else pf32bit;
  FreeImage;
  FWidth := Info.biWidth;
  FHeight := Abs(Info.biHeight);
  Rebuild;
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
var
  FileHeader: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
begin
  var Resource := TResourceStream.Create(AInstance, AResName, PChar(NativeUInt(2)) { RT_BITMAP });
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
  FileHeader.bfOffBits := SizeOf(FileHeader) + SizeOf(Info);
  FileHeader.bfSize := FileHeader.bfOffBits + DWORD(Stride * FHeight);
  AStream.WriteBuffer(FileHeader, SizeOf(FileHeader));
  AStream.WriteBuffer(Info, SizeOf(Info));
  if FBits <> nil then
    AStream.WriteBuffer(FBits^, Stride * FHeight);
end;

{ ---- TIcon ---- }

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
  if (FHandle <> 0) and (ACanvas.Handle <> 0) then
    DrawIconEx(ACanvas.Handle, ARect.Left, ARect.Top, FHandle, ARect.Width, ARect.Height, 0, 0, DI_NORMAL);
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
  for var Entry in FileFormats do
    if Entry.Extension = Wanted then
      Exit(Entry.GraphicClass);
  Result := nil;
end;

class function TPicture.FileFilter: string;
begin
  Result := '';
  for var Entry in FileFormats do
  begin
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
    if Entry.GraphicClass.InheritsFrom(GraphicClass) then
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
  for var Format in FileFormats do
    if Format.GraphicClass.CanLoadFromStream(AStream) then
    begin
      var NewGraphic := Format.GraphicClass.Create;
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

end.
