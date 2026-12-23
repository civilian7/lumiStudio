unit Vcl.Base.Graphics;

{ Drawing: the canvas handed to TControl.Paint and the shared Direct2D and
  DirectWrite factories.

  What things look like is not decided here: colors, borders, radii and
  fonts come from CSS (Vcl.Styles) as a TStyle; the canvas draws a style's box
  and text. Coordinates are device independent pixels, relative to the
  control being painted. }

interface

uses
  SysUtils, Classes, Win32.Foundation, Win32.Graphics.Direct2D.Common, Win32.Graphics.Direct2D, Win32.Graphics.Dxgi.Common,
  Win32.Graphics.DirectWrite, Win32.Graphics.Imaging, Win32.System.Com, Win32.Macros, Vcl.Styles;

type
  { $RRGGBB }
  TColor = Cardinal;

  { A picture (PNG, JPEG, BMP, GIF, ICO, TIFF: what WIC decodes) kept as its
    file's bytes, decoded on first use and drawn with Direct2D. A form file
    gives it with file("logo.png"). }
  TPicture = class(TPersistent)
  private
    FData: TBytes;
    FSourceName: string;
    FWidth, FHeight: Integer;
    FSource: IWICBitmapSource;
    FBitmap: ID2D1Bitmap;
    FBitmapTarget: Pointer;
    FOnChange: TNotifyEvent;
    procedure Decode;
    procedure Changed;
    function GetWidth: Integer;
    function GetHeight: Integer;
  public
    procedure Assign(ASource: TPersistent); override;
    { ASourceName: the path the bytes came from (what a form file writes back) }
    procedure LoadFromBytes(const AData: TBytes; const ASourceName: string = '');
    procedure LoadFromFile(const AFileName: string);
    { a Windows icon's picture (its alpha kept); the icon stays the caller's }
    procedure LoadFromIcon(AIcon: THandle);
    procedure Clear;
    function Empty: Boolean;
    { the picture's size in pixels (0 when empty; raises when the bytes are not a picture) }
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
    property Data: TBytes read FData;
    property SourceName: string read FSourceName;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TCanvas = class
  private
    FTarget: ID2D1RenderTarget;
    FBrush: ID2D1SolidColorBrush;
    { FillDots' tile: a brush that repeats one dot, kept for its step and color }
    FDotBrush: ID2D1BitmapBrush;
    FDotStep: Integer;
    FDotColor: TStyleColor;
    FOriginX, FOriginY: Single;
    function Format(const S: TStyle): IDWriteTextFormat;
    function MeasureFormat(const S: TStyle): IDWriteTextFormat;
    procedure UseColor(const C: TStyleColor);
  public
    { Bind to a render target (creates the brush), or release it. }
    procedure Attach(const ATarget: ID2D1RenderTarget);
    procedure Detach;
    { Offset of the control being painted, in form coordinates. }
    procedure SetOrigin(X, Y: Single);
    { A style's box: background, then border, with its radius. }
    procedure PaintBox(X, Y, W, H: Single; const S: TStyle);
    procedure FillRect(X, Y, W, H: Single; const C: TStyleColor; ARadius: Single = 0);
    procedure FrameRect(X, Y, W, H: Single; const C: TStyleColor; AWidth: Single = 1; ARadius: Single = 0);
    { a straight line between two points }
    procedure DrawLine(X1, Y1, X2, Y2: Single; const C: TStyleColor; AWidth: Single = 1);
    { a one-unit dot every AStep units across the rectangle (a designer's grid): one tiled fill, not a
      rectangle per dot; the dots fall on multiples of AStep from (X, Y), (X, Y) itself left out }
    procedure FillDots(X, Y, W, H: Single; AStep: Integer; const C: TStyleColor);
    { Text in a style's color, font and alignment, centred vertically. }
    procedure DrawText(const AText: string; X, Y, W, H: Single; const S: TStyle);
    { Width of AText, and the x offset of the caret before character AIndex (0-based). }
    function TextWidth(const AText: string; const S: TStyle): Single;
    function CaretX(const AText: string; AIndex: Integer; const S: TStyle): Single;
    procedure PushClip(X, Y, W, H: Single);
    procedure PopClip;
    { A picture stretched to the rectangle (nothing when it is empty). }
    procedure DrawPicture(APicture: TPicture; X, Y, W, H: Single; AOpacity: Single = 1);
    property OriginX: Single read FOriginX;
    property OriginY: Single read FOriginY;
    { The render target being painted (nil outside a paint): for controls
      that draw with Direct2D themselves. Set its transform back when done. }
    property Target: ID2D1RenderTarget read FTarget;
  end;

{ where one line of text in this style, centred in AHeight as DrawText puts it, has its baseline (from the top) }
function TextBaselineIn(const S: TStyle; AHeight: Single): Single;

{ Release the WIC factory: before COM is shut down (Vcl.Base.Forms' finalization). }
procedure ReleaseImaging;

{ The process-wide factories, created on first use. }
function D2DFactory: ID2D1Factory;
function DWriteFactory: IDWriteFactory;

{ $RRGGBB (and alpha) as a Direct2D color, and a rectangle from its edges. }
function ColorF(ARgb: TColor; AAlpha: Single = 1.0): D2D1_COLOR_F;
function RectF(ALeft, ATop, ARight, ABottom: Single): D2D_RECT_F;

implementation

{$REGION 'uses'}
uses
  Vcl.Direct2D,
  Vcl.Wic;
{$ENDREGION}

type
  TFormatEntry = record
    Family: string;
    Size: Single;
    Weight: Integer;
    Format: IDWriteTextFormat;
  end;

var
  GDWFactory: IDWriteFactory;
  GFormats: array of TFormatEntry;

function ColorF(ARgb: TColor; AAlpha: Single): D2D1_COLOR_F;
begin
  Result.r := ((ARgb shr 16) and $FF) / 255;
  Result.g := ((ARgb shr 8) and $FF) / 255;
  Result.b := (ARgb and $FF) / 255;
  Result.a := AAlpha;
end;

function RectF(ALeft, ATop, ARight, ABottom: Single): D2D_RECT_F;
begin
  Result.left := ALeft;
  Result.top := ATop;
  Result.right := ARight;
  Result.bottom := ABottom;
end;

{ The process's one Direct2D factory, Vcl.Direct2D's (a D3D device per factory: two would start the graphics
  driver's threads twice) }
function D2DFactory: ID2D1Factory;
begin
  Result := TD2DCanvas.SharedFactory;
  if Result = nil then
    raise Exception.Create('D2D1CreateFactory failed');
end;

function DWriteFactory: IDWriteFactory;
begin
  if GDWFactory = nil then
    if Failed(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, IDWriteFactory, GDWFactory)) then
      raise Exception.Create('DWriteCreateFactory failed');
  Result := GDWFactory;
end;

{ TPicture }

var
  GWICFactory: IWICImagingFactory;

function WICFactory: IWICImagingFactory;
begin
  if GWICFactory = nil then
  begin
    var Status := CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER, IWICImagingFactory, GWICFactory);
    if Status = HRESULT($800401F0) then { CO_E_NOTINITIALIZED: a program without a form }
    begin
      CoInitializeEx(nil, Cardinal(COINIT_APARTMENTTHREADED));
      Status := CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER, IWICImagingFactory, GWICFactory);
    end;
    if Failed(Status) then
      raise Exception.CreateFmt('the WIC imaging factory could not be created ($%x)', [Cardinal(Status)]);
  end;
  Result := GWICFactory;
end;

procedure ReleaseImaging;
begin
  GWICFactory := nil;
end;

procedure TPicture.Decode;
begin
  if Assigned(FSource) or (Length(FData) = 0) then
    Exit;
  var Factory := WICFactory;
  var Stream: IWICStream;
  var Decoder: IWICBitmapDecoder;
  var Frame: IWICBitmapFrameDecode;
  var Converter: IWICFormatConverter;
  var NoVendor: TGUID := Default(TGUID);
  if Failed(Factory.CreateStream(Stream)) or Failed(Stream.InitializeFromMemory(@FData[0], Length(FData))) or
    Failed(Factory.CreateDecoderFromStream(Stream, NoVendor, WICDecodeMetadataCacheOnLoad, Decoder)) or
    Failed(Decoder.GetFrame(0, Frame)) or Failed(Factory.CreateFormatConverter(Converter)) or
    Failed(Converter.Initialize(TWic.Upright(Frame, TWic.OrientationOf(Frame)), GUID_WICPixelFormat32bppPBGRA, WICBitmapDitherTypeNone, nil, 0,
      WICBitmapPaletteTypeMedianCut)) then
    raise Exception.CreateFmt('%s is not a picture WIC can read', [if FSourceName <> '' then FSourceName else 'the data']);
  var PixelWidth, PixelHeight: Cardinal;
  Converter.GetSize(PixelWidth, PixelHeight);
  FWidth := PixelWidth;
  FHeight := PixelHeight;
  FSource := Converter;
end;

procedure TPicture.Changed;
begin
  FSource := nil;
  FBitmap := nil;
  FBitmapTarget := nil;
  FWidth := 0;
  FHeight := 0;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TPicture.GetWidth: Integer;
begin
  Decode;
  Result := FWidth;
end;

function TPicture.GetHeight: Integer;
begin
  Decode;
  Result := FHeight;
end;

procedure TPicture.Assign(ASource: TPersistent);
begin
  if ASource is TPicture then
    LoadFromBytes(Copy(TPicture(ASource).FData), TPicture(ASource).FSourceName)
  else if ASource = nil then
    Clear
  else
    inherited Assign(ASource);
end;

procedure TPicture.LoadFromBytes(const AData: TBytes; const ASourceName: string);
begin
  FData := Copy(AData);
  FSourceName := ASourceName;
  Changed;
end;

procedure TPicture.LoadFromFile(const AFileName: string);
begin
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    var Bytes: TBytes;
    SetLength(Bytes, Stream.Size);
    if Length(Bytes) > 0 then
      Stream.ReadBuffer(Bytes[0], Length(Bytes));
    LoadFromBytes(Bytes, AFileName);
  finally
    Stream.Free;
  end;
end;

procedure TPicture.Clear;
begin
  FData := nil;
  FSourceName := '';
  Changed;
end;

function TPicture.Empty: Boolean;
begin
  Result := (Length(FData) = 0) and (FSource = nil);
end;

procedure TPicture.LoadFromIcon(AIcon: THandle);
begin
  FData := nil;
  FSourceName := '';
  Changed;
  if AIcon = 0 then
    Exit;
  var Factory := WICFactory;
  var IconBitmap: IWICBitmap;
  var Converter: IWICFormatConverter;
  if Failed(Factory.CreateBitmapFromHICON(AIcon, IconBitmap)) or Failed(Factory.CreateFormatConverter(Converter)) or
    Failed(Converter.Initialize(IconBitmap, GUID_WICPixelFormat32bppPBGRA, WICBitmapDitherTypeNone, nil, 0,
      WICBitmapPaletteTypeMedianCut)) then
    Exit;
  var PixelWidth, PixelHeight: Cardinal;
  Converter.GetSize(PixelWidth, PixelHeight);
  FWidth := PixelWidth;
  FHeight := PixelHeight;
  FSource := Converter;
end;

{ TCanvas }

procedure TCanvas.DrawPicture(APicture: TPicture; X, Y, W, H: Single; AOpacity: Single);
begin
  if not Assigned(APicture) or APicture.Empty or (FTarget = nil) then
    Exit;
  APicture.Decode;
  { a Direct2D bitmap belongs to one render target: made again for another }
  if (APicture.FBitmap = nil) or (APicture.FBitmapTarget <> Pointer(FTarget)) then
  begin
    APicture.FBitmap := nil;
    if Failed(FTarget.CreateBitmapFromWicBitmap(APicture.FSource, nil, APicture.FBitmap)) then
      Exit;
    APicture.FBitmapTarget := Pointer(FTarget);
  end;
  var Destination := RectF(FOriginX + X, FOriginY + Y, FOriginX + X + W, FOriginY + Y + H);
  FTarget.DrawBitmap(APicture.FBitmap, @Destination, AOpacity, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, nil);
end;

procedure TCanvas.Attach(const ATarget: ID2D1RenderTarget);
begin
  FTarget := ATarget;
  FBrush := nil;
  FDotBrush := nil;
  FTarget.CreateSolidColorBrush(ColorF(0), nil, FBrush);
end;

procedure TCanvas.Detach;
begin
  { each let go on its own: a driver failing on one release (a lost device) leaves none of them behind to be
    released again }
  try FBrush := nil; except Pointer(FBrush) := nil; end;
  try FDotBrush := nil; except Pointer(FDotBrush) := nil; end;
  try FTarget := nil; except Pointer(FTarget) := nil; end;
end;

procedure TCanvas.SetOrigin(X, Y: Single);
begin
  FOriginX := X;
  FOriginY := Y;
end;

procedure TCanvas.UseColor(const C: TStyleColor);
begin
  FBrush.SetColor(ColorF(C.Rgb, C.A));
end;

{ The first family of a CSS list that is installed (or the last one). }
function InstalledFamily(const AList: string): string;
var
  Fonts: IDWriteFontCollection;
  Index: Cardinal;
  Exists: BOOL;
  F: string;
  U: UnicodeString;
begin
  Result := '';
  if Failed(DWriteFactory.GetSystemFontCollection(Fonts, False)) then
    Exit(Trim(AList.Split([','])[0]));
  for F in AList.Split([',']) do
  begin
    Result := Trim(F);
    U := Result;
    if Succeeded(Fonts.FindFamilyName(PWideChar(U), Index, Exists)) and Exists then
      Exit;
  end;
end;

{ One text format per family list, size and weight (UI thread: no lock). }
function TCanvas.Format(const S: TStyle): IDWriteTextFormat;
var
  I: Integer;
  U: UnicodeString;
begin
  for I := 0 to High(GFormats) do
    if (GFormats[I].Size = S.FontSize) and (GFormats[I].Weight = S.FontWeight) and (GFormats[I].Family = S.FontFamily) then
      Exit(GFormats[I].Format);
  U := InstalledFamily(S.FontFamily);
  { weight 0 (a style made with Default(TStyle)): DirectWrite takes 1..999 only - the normal one }
  if Failed(DWriteFactory.CreateTextFormat(PWideChar(U), nil, DWRITE_FONT_WEIGHT(if S.FontWeight <= 0 then 400 else S.FontWeight), DWRITE_FONT_STYLE_NORMAL,
    DWRITE_FONT_STRETCH_NORMAL, S.FontSize, 'ko-kr', Result)) then
    raise Exception.Create('CreateTextFormat failed for ' + S.FontFamily);
  Result.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  I := Length(GFormats);
  SetLength(GFormats, I + 1);
  GFormats[I].Family := S.FontFamily;
  GFormats[I].Size := S.FontSize;
  GFormats[I].Weight := S.FontWeight;
  GFormats[I].Format := Result;
end;

procedure TCanvas.FillRect(X, Y, W, H: Single; const C: TStyleColor; ARadius: Single);
var
  R: D2D1_ROUNDED_RECT;
begin
  if C.A <= 0 then
    Exit;
  UseColor(C);
  if ARadius > 0 then
  begin
    R.rect := RectF(FOriginX + X, FOriginY + Y, FOriginX + X + W, FOriginY + Y + H);
    R.radiusX := ARadius;
    R.radiusY := ARadius;
    FTarget.FillRoundedRectangle(R, FBrush);
  end
  else
    FTarget.FillRectangle(RectF(FOriginX + X, FOriginY + Y, FOriginX + X + W, FOriginY + Y + H), FBrush);
end;

procedure TCanvas.FrameRect(X, Y, W, H: Single; const C: TStyleColor; AWidth: Single; ARadius: Single);
var
  Half: Single;
  R: D2D1_ROUNDED_RECT;
begin
  if (C.A <= 0) or (AWidth <= 0) then
    Exit;
  Half := AWidth / 2;
  UseColor(C);
  R.rect := RectF(FOriginX + X + Half, FOriginY + Y + Half, FOriginX + X + W - Half, FOriginY + Y + H - Half);
  if ARadius > 0 then
  begin
    R.radiusX := ARadius;
    R.radiusY := ARadius;
    FTarget.DrawRoundedRectangle(R, FBrush, AWidth, nil);
  end
  else
    FTarget.DrawRectangle(R.rect, FBrush, AWidth, nil);
end;

procedure TCanvas.DrawLine(X1, Y1, X2, Y2: Single; const C: TStyleColor; AWidth: Single);
var
  P1, P2: D2D_POINT_2F;
begin
  if (C.A <= 0) or (AWidth <= 0) then
    Exit;
  UseColor(C);
  P1.x := FOriginX + X1;
  P1.y := FOriginY + Y1;
  P2.x := FOriginX + X2;
  P2.y := FOriginY + Y2;
  FTarget.DrawLine(P1, P2, FBrush, AWidth, nil);
end;

procedure TCanvas.FillDots(X, Y, W, H: Single; AStep: Integer; const C: TStyleColor);
begin
  if (AStep < 2) or (C.A <= 0) or (W <= AStep) or (H <= AStep) then
    Exit;
  if (FDotBrush = nil) or (FDotStep <> AStep) or (FDotColor.Rgb <> C.Rgb) or (FDotColor.A <> C.A) then
  begin
    FDotBrush := nil;
    { AStep x AStep pixels at 96 DPI (one unit each), the dot at the corner; premultiplied BGRA }
    var Pixels: TArray<Cardinal>;
    SetLength(Pixels, AStep * AStep);
    var Alpha := Round(C.A * 255);
    var Red := ((C.Rgb shr 16) and $FF) * Alpha div 255;
    var Green := ((C.Rgb shr 8) and $FF) * Alpha div 255;
    var Blue := (C.Rgb and $FF) * Alpha div 255;
    Pixels[0] := Cardinal(Alpha shl 24) or Cardinal(Red shl 16) or Cardinal(Green shl 8) or Cardinal(Blue);
    var Size: D2D_SIZE_U;
    Size.width := AStep;
    Size.height := AStep;
    var BitmapProps := Default(D2D1_BITMAP_PROPERTIES);
    BitmapProps.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
    BitmapProps.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
    BitmapProps.dpiX := 96;
    BitmapProps.dpiY := 96;
    var Bitmap: ID2D1Bitmap;
    if Failed(FTarget.CreateBitmap(Size, @Pixels[0], AStep * 4, BitmapProps, Bitmap)) then
      Exit;
    var BrushProps: D2D1_BITMAP_BRUSH_PROPERTIES;
    BrushProps.extendModeX := D2D1_EXTEND_MODE_WRAP;
    BrushProps.extendModeY := D2D1_EXTEND_MODE_WRAP;
    BrushProps.interpolationMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
    if Failed(FTarget.CreateBitmapBrush(Bitmap, @BrushProps, nil, FDotBrush)) then
    begin
      FDotBrush := nil;
      Exit;
    end;
    FDotStep := AStep;
    FDotColor := C;
  end;
  { the tile's corner on (X, Y): the dots on its multiples }
  var Shift := Default(D2D_MATRIX_3X2_F);
  Shift.m11 := 1;
  Shift.m22 := 1;
  Shift.dx := FOriginX + X;
  Shift.dy := FOriginY + Y;
  FDotBrush.SetTransform(Shift);
  var Half := AStep / 2;
  FTarget.FillRectangle(RectF(FOriginX + X + Half, FOriginY + Y + Half, FOriginX + X + W, FOriginY + Y + H), FDotBrush);
end;

procedure TCanvas.PaintBox(X, Y, W, H: Single; const S: TStyle);
begin
  FillRect(X, Y, W, H, S.Background, S.BorderRadius);
  FrameRect(X, Y, W, H, S.BorderColor, S.BorderWidth, S.BorderRadius);
end;

procedure TCanvas.DrawText(const AText: string; X, Y, W, H: Single; const S: TStyle);
const
  Aligns: array[TTextAlign] of DWRITE_TEXT_ALIGNMENT = (DWRITE_TEXT_ALIGNMENT_LEADING,
    DWRITE_TEXT_ALIGNMENT_CENTER, DWRITE_TEXT_ALIGNMENT_TRAILING);
var
  F: IDWriteTextFormat;
  U: UnicodeString;
begin
  if (AText = '') or (S.Color.A <= 0) then
    Exit;
  F := Format(S);
  F.SetTextAlignment(Aligns[S.TextAlign]);
  F.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  UseColor(S.Color);
  U := AText;
  FTarget.DrawText(PWideChar(U), Length(U), F, RectF(FOriginX + X, FOriginY + Y,
    FOriginX + X + W, FOriginY + Y + H), FBrush, D2D1_DRAW_TEXT_OPTIONS_CLIP,
    DWRITE_MEASURING_MODE_NATURAL);
end;

{ The shared text format, reset for measuring: DrawText leaves the alignment
  of its last call on it, and a trailing alignment in a 100000-wide layout
  puts every caret position near 100000. }
function TCanvas.MeasureFormat(const S: TStyle): IDWriteTextFormat;
begin
  Result := Format(S);
  Result.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
  Result.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_NEAR);
end;

function TextBaselineIn(const S: TStyle; AHeight: Single): Single;
var
  L: IDWriteTextLayout;
  Line: DWRITE_LINE_METRICS;
  Count: UINT32;
  U: UnicodeString;
begin
  Result := AHeight / 2;
  U := 'Ag';
  var Measure := TCanvas.Create;
  try
    if Failed(DWriteFactory.CreateTextLayout(PWideChar(U), Length(U), Measure.MeasureFormat(S), 100000, 1000, L)) then
      Exit;
  finally
    Measure.Free;
  end;
  Count := 0;
  if Failed(L.GetLineMetrics(@Line, 1, Count)) or (Count < 1) then
    Exit;
  Result := (AHeight - Line.height) / 2 + Line.baseline;
end;

function TCanvas.TextWidth(const AText: string; const S: TStyle): Single;
var
  L: IDWriteTextLayout;
  M: DWRITE_TEXT_METRICS;
  U: UnicodeString;
begin
  if AText = '' then
    Exit(0);
  U := AText;
  if Failed(DWriteFactory.CreateTextLayout(PWideChar(U), Length(U), MeasureFormat(S), 100000, 1000, L)) then
    Exit(0);
  L.GetMetrics(M);
  Result := M.widthIncludingTrailingWhitespace;
end;

function TCanvas.CaretX(const AText: string; AIndex: Integer; const S: TStyle): Single;
var
  L: IDWriteTextLayout;
  HM: DWRITE_HIT_TEST_METRICS;
  PX, PY: Single;
  U: UnicodeString;
begin
  if (AText = '') or (AIndex <= 0) then
    Exit(0);
  U := AText;
  if Failed(DWriteFactory.CreateTextLayout(PWideChar(U), Length(U), MeasureFormat(S), 100000, 1000, L)) then
    Exit(0);
  L.HitTestTextPosition(AIndex, False, PX, PY, HM);
  Result := PX;
end;

procedure TCanvas.PushClip(X, Y, W, H: Single);
begin
  FTarget.PushAxisAlignedClip(RectF(FOriginX + X, FOriginY + Y, FOriginX + X + W, FOriginY + Y + H),
    D2D1_ANTIALIAS_MODE_ALIASED);
end;

procedure TCanvas.PopClip;
begin
  FTarget.PopAxisAlignedClip;
end;

finalization
  GFormats := nil;
  GDWFactory := nil;

end.
