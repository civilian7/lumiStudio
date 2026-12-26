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

  { A picture (PNG, JPEG, BMP, GIF, ICO, TIFF: what WIC decodes; and SVG) kept
    as its file's bytes, decoded on first use and drawn with Direct2D. A form
    file gives it with file("logo.png"). }
  TPicture = class(TPersistent)
  private
    FData: TBytes;
    FSourceName: string;
    FWidth, FHeight: Integer;
    FSource: IWICBitmapSource;
    FBitmap: ID2D1Bitmap;
    { what is drawn at less than half the picture's size: one of its halved steps, and that step's size }
    FReduced: ID2D1Bitmap;
    FReducedWidth, FReducedHeight: Integer;
    FBitmapTarget: Pointer;
    { with FBitmapTarget: a new target can have the address of the one before it }
    FBitmapGeneration: Cardinal;
    { no bitmap could be made for that target: not tried again at every paint }
    FBitmapFailed: Boolean;
    { an SVG's text; its bitmap is as large as it is drawn }
    FSvg: AnsiString;
    { the longer side of an SVG's bitmap }
    FSvgSide: Integer;
    FUnreadable: Boolean;
    FOnChange: TNotifyEvent;
    procedure Decode;
    function MakeBitmap(const ATarget: ID2D1RenderTarget): Boolean;
    function ReducedBitmap(const ATarget: ID2D1RenderTarget; APixelWidth, APixelHeight: Single): ID2D1Bitmap;
    function MakeSvgBitmap(const ATarget: ID2D1RenderTarget; ASide: Integer): Boolean;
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
    { it holds a picture that can be decoded (Width and Height do not raise then). What cannot be is logged once }
    function Readable: Boolean;
    { its bitmap for a render target, kept until the picture or the target changes; nil when it cannot be made.
      AGeneration tells targets apart that had the same address (TD2DCanvas.DeviceGeneration). APixelWidth,
      APixelHeight: how large it is drawn, in the target's pixels - an SVG is drawn into a bitmap that large, and of
      another picture drawn at less than half its size a reduced one is given. A picture larger than MaxBitmapSide
      is reduced: draw the bitmap to a rectangle, its own size says nothing }
    function BitmapFor(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; APixelWidth, APixelHeight: Single): ID2D1Bitmap;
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
    { another one for each target attached }
    FGeneration: Cardinal;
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
    { another number for each target (TPicture.BitmapFor's AGeneration) }
    property TargetGeneration: Cardinal read FGeneration;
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

{ how many pixels a unit is on a target now: its DPI and its transform's magnification }
procedure PixelsPerUnit(const ATarget: ID2D1RenderTarget; out AScaleX, AScaleY: Single);

const
  { the longest side of a picture's bitmap }
  MaxBitmapSide = 8192;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Log,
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

procedure PixelsPerUnit(const ATarget: ID2D1RenderTarget; out AScaleX, AScaleY: Single);
begin
  var DpiX, DpiY: Single;
  ATarget.GetDpi(DpiX, DpiY);
  var Transform: D2D_MATRIX_3X2_F;
  ATarget.GetTransform(Transform);
  AScaleX := DpiX / 96 * Hypot(Transform._11, Transform._12);
  AScaleY := DpiY / 96 * Hypot(Transform._21, Transform._22);
end;

{ the text of an SVG file ('' when the bytes are something else): a text that starts with a tag and has an svg one }
function SvgTextOf(const AData: TBytes): AnsiString;
begin
  Result := '';
  var Start := 0;
  if (Length(AData) >= 3) and (AData[0] = $EF) and (AData[1] = $BB) and (AData[2] = $BF) then
    Start := 3;
  var First := Start;
  while (First < Length(AData)) and (AData[First] in [9, 10, 13, 32]) do
    Inc(First);
  if (First >= Length(AData)) or (AData[First] <> Ord('<')) then
    Exit;
  var Text: AnsiString;
  SetString(Text, PAnsiChar(@AData[Start]), Length(AData) - Start);
  if Pos(AnsiString('<svg'), Text) > 0 then
    Result := Text;
end;

procedure TPicture.Decode;
begin
  if Assigned(FSource) or (FSvg <> '') or (Length(FData) = 0) then
    Exit;
  FSvg := SvgTextOf(FData);
  if FSvg <> '' then
  begin
    SvgNaturalSize(UTF8ToString(FSvg), FWidth, FHeight);
    Exit;
  end;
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

function TPicture.Readable: Boolean;
begin
  if Empty or FUnreadable then
    Exit(False);
  try
    Decode;
  except
    on E: Exception do
    begin
      FUnreadable := True;
      TLog.Instance.Warn(E.Message, 'Picture');
    end;
  end;
  Result := not FUnreadable and (FWidth > 0) and (FHeight > 0);
end;

function TPicture.MakeBitmap(const ATarget: ID2D1RenderTarget): Boolean;
begin
  var Source := FSource;
  var Limit := Min(Int64(ATarget.GetMaximumBitmapSize), Int64(MaxBitmapSide));
  if Max(FWidth, FHeight) > Limit then
  begin
    var Reduction := Limit / Max(FWidth, FHeight);
    var Scaler: IWICBitmapScaler;
    if Failed(WICFactory.CreateBitmapScaler(Scaler)) or
      Failed(Scaler.Initialize(FSource, Max(1, Trunc(FWidth * Reduction)), Max(1, Trunc(FHeight * Reduction)),
        WICBitmapInterpolationModeFant)) then
      Exit(False);
    Source := Scaler;
  end;
  Result := Succeeded(ATarget.CreateBitmapFromWicBitmap(Source, nil, FBitmap));
end;

{ nil: drawn at half its size or more, onto paper, or no smaller one can be made - the picture itself then.
  A linear sample reads four points: the ones between them, a thin line, would be lost }
function TPicture.ReducedBitmap(const ATarget: ID2D1RenderTarget; APixelWidth, APixelHeight: Single): ID2D1Bitmap;
begin
  Result := nil;
  var ScaleX, ScaleY: Single;
  PixelsPerUnit(ATarget, ScaleX, ScaleY);
  var NewWidth, NewHeight: Integer;
  if (ScaleX <= 0) or (ScaleY <= 0) or not ReducedSize(ATarget, FWidth, FHeight, APixelWidth / ScaleX,
    APixelHeight / ScaleY, True, NewWidth, NewHeight) or
    (Max(NewWidth, NewHeight) > Min(Int64(ATarget.GetMaximumBitmapSize), Int64(MaxBitmapSide))) then
    Exit;
  if (FReduced = nil) or (FReducedWidth <> NewWidth) or (FReducedHeight <> NewHeight) then
  begin
    FReduced := nil;
    var Scaler: IWICBitmapScaler;
    if Failed(WICFactory.CreateBitmapScaler(Scaler)) or
      Failed(Scaler.Initialize(FSource, NewWidth, NewHeight, WICBitmapInterpolationModeFant)) or
      Failed(ATarget.CreateBitmapFromWicBitmap(Scaler, nil, FReduced)) then
      Exit;
    FReducedWidth := NewWidth;
    FReducedHeight := NewHeight;
  end;
  Result := FReduced;
end;

{ ASide: the longer side. The picture keeps its shape - a form that stretches it stretches the bitmap }
function TPicture.MakeSvgBitmap(const ATarget: ID2D1RenderTarget; ASide: Integer): Boolean;
begin
  var Scale := ASide / Max(FWidth, FHeight);
  var Size: D2D_SIZE_U;
  Size.width := Max(1, Round(FWidth * Scale));
  Size.height := Max(1, Round(FHeight * Scale));
  var Pixels: TArray<Cardinal>;
  if not RenderSvgToBuffer(FSvg, Size.width, Size.height, Pixels) then
    Exit(False);
  var Props := Default(D2D1_BITMAP_PROPERTIES);
  Props.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  Props.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  Props.dpiX := 96;
  Props.dpiY := 96;
  Result := Succeeded(ATarget.CreateBitmap(Size, @Pixels[0], Size.width * 4, Props, FBitmap));
  FSvgSide := ASide;
end;

function TPicture.BitmapFor(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; APixelWidth, APixelHeight: Single): ID2D1Bitmap;
const
  { up to here an SVG (an icon) is made anew for every size: exactly as large as it is drawn }
  ExactSide = 512;
begin
  Result := nil;
  if (ATarget = nil) or Empty then
    Exit;
  Decode;
  if (FWidth <= 0) or (FHeight <= 0) or (APixelWidth <= 0) or (APixelHeight <= 0) then
    Exit;
  { a Direct2D bitmap belongs to one render target: made again for another }
  if (FBitmapTarget <> Pointer(ATarget)) or (FBitmapGeneration <> AGeneration) then
  begin
    FBitmap := nil;
    FReduced := nil;
    FBitmapFailed := False;
    FBitmapTarget := Pointer(ATarget);
    FBitmapGeneration := AGeneration;
  end;
  if FBitmapFailed then
    Exit;

  if FSvg = '' then
  begin
    var Reduced := ReducedBitmap(ATarget, APixelWidth, APixelHeight);
    if Reduced <> nil then
      Exit(Reduced);
    if FBitmap = nil then
      FBitmapFailed := not MakeBitmap(ATarget);
  end
  else
  begin
    var Limit := Min(Int64(ATarget.GetMaximumBitmapSize), Int64(MaxBitmapSide) div 2);
    var Side: Integer := Max(1, Ceil(Min(Limit, Max(FWidth, FHeight) * Max(APixelWidth / FWidth, APixelHeight / FHeight))));
    { a large one is kept while its size changes a little (a window being resized): drawn a bit smaller than it is.
      One that has to grow gets some room }
    var Fits := (FBitmap <> nil) and
      ((FSvgSide = Side) or ((Side > ExactSide) and (FSvgSide > Side) and (FSvgSide <= Side * 1.6)));
    if not Fits then
    begin
      if (Side > ExactSide) and (FBitmap <> nil) and (FSvgSide < Side) then
        Side := Min(Limit, Round(Side * 1.25));
      FBitmap := nil;
      FBitmapFailed := not MakeSvgBitmap(ATarget, Side);
    end;
  end;
  Result := FBitmap;
end;

procedure TPicture.Changed;
begin
  FSource := nil;
  FSvg := '';
  FUnreadable := False;
  FBitmap := nil;
  FReduced := nil;
  FBitmapTarget := nil;
  FBitmapFailed := False;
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
  var ScaleX, ScaleY: Single;
  PixelsPerUnit(FTarget, ScaleX, ScaleY);
  var Bitmap := APicture.BitmapFor(FTarget, FGeneration, W * ScaleX, H * ScaleY);
  if Bitmap = nil then
    Exit;
  var Destination := RectF(FOriginX + X, FOriginY + Y, FOriginX + X + W, FOriginY + Y + H);
  FTarget.DrawBitmap(Bitmap, @Destination, AOpacity, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, nil);
end;

var
  GTargetsAttached: Integer;

procedure TCanvas.Attach(const ATarget: ID2D1RenderTarget);
begin
  FTarget := ATarget;
  FGeneration := Cardinal(AtomicIncrement(GTargetsAttached));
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
