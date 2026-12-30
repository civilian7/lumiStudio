unit System.Barcode.Reader;

{ Barcodes read from a picture, without the screen (lumibarcode.dll: zxing-cpp).

    var Reader := TBarcodeReader.Create(nil);
    for var Found in Reader.ReadFile('C:\Scans\box.jpg') do
      Memo1.Lines.Add(BarcodeKindName(Found.Kind) + ': ' + Found.Text);

  A picture without a barcode is no error: the answer is empty. What cannot be done says why (EBarcodeReaderError): the
  library is not there or is an older one, or the file is no picture. Vcl.BarcodeReader adds bitmaps and the clipboard.

  The reading functions use the properties and change nothing: one reader serves several threads, as long as no thread
  sets a property meanwhile. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types;
{$ENDREGION}

type
  EBarcodeReaderError = class(Exception);

  { saved in form files by name; new ones go at the end }
  TBarcodeKind = (bkUnknown, bkQRCode, bkDataMatrix, bkAztec, bkPdf417, bkCode128, bkCode39, bkEan13, bkEan8, bkItf,
    bkUpcA, bkUpcE, bkCode93, bkCodabar);
  TBarcodeKinds = set of TBarcodeKind;

const
  { what business uses. All of them would be slower, and lines of print are read as codes of the weaker kinds }
  UsualBarcodeKinds = [bkQRCode, bkDataMatrix, bkCode128, bkCode39, bkEan13, bkEan8, bkItf];
  { an ITF symbol has no mark of its ends: a part of one reads as a shorter one. The code on a carton (ITF-14) has 14 }
  UsualItfLength = 14;

type
  TBarcodeFound = record
    Text: string;
    { what the symbol holds, before it is made a text }
    Content: TBytes;
    Kind: TBarcodeKind;
    { in pixels of the picture, top left, top right, bottom right, bottom left of the symbol (not of the picture, when it
      is turned). A photo that says how it was held counts as it is shown, upright }
    Corners: array[0..3] of TPoint;
    { degrees, clockwise. Of bars to some 20 degrees only: they are read along level lines, whatever they lean }
    Angle: Single;
    function Bounds: TRect;
  end;

  /// <summary>Reads barcodes and QR codes from a picture file, a bitmap or the clipboard.</summary>
  TBarcodeReader = class(TComponent)
  private
    FKinds: TBarcodeKinds;
    FMaxCount: Integer;
    FTryHarder: Boolean;
    FFindTilted: Boolean;
    FItfMinLength: Integer;
    procedure SetKinds(AValue: TBarcodeKinds);
    procedure SetMaxCount(AValue: Integer);
    procedure SetItfMinLength(AValue: Integer);
  public
    constructor Create(AOwner: TComponent); override;

    { False, and why, when nothing can be read on this PC. The other functions raise it }
    class function IsAvailable: Boolean; static;
    class function UnavailableReason: string; static;

    { a byte a pixel, 0 black; AStride bytes from one row to the next (0: AWidth) }
    function ReadGray(AData: PByte; AWidth, AHeight: Integer; AStride: Integer = 0): TArray<TBarcodeFound>;
    { blue, green, red, alpha, the upper row first; a negative AStride goes up from AData (a bitmap's rows). What is
      transparent counts as white when AUsesAlpha }
    function ReadBgra(AData: PByte; AWidth, AHeight: Integer; AStride: Integer = 0;
      AUsesAlpha: Boolean = False): TArray<TBarcodeFound>;
    { the bytes of a picture file: PNG, JPEG, BMP, GIF, TIFF, WebP and what else Windows has a codec for (its first
      picture) }
    function ReadImage(const AContent: TBytes): TArray<TBarcodeFound>;
    function ReadFile(const AFileName: string): TArray<TBarcodeFound>;
  published
    property Kinds: TBarcodeKinds read FKinds write SetKinds default UsualBarcodeKinds;
    { of one picture, 1..255 }
    property MaxCount: Integer read FMaxCount write SetMaxCount default 8;
    { turned by 90 degrees, white on black, blurred: slower, and what a photo needs }
    property TryHarder: Boolean read FTryHarder write FTryHarder default True;
    { when nothing is found, bars that lean more than some 20 degrees are looked for. A QR code is read at any angle
      without it }
    property FindTilted: Boolean read FFindTilted write FFindTilted default True;
    { an ITF symbol with fewer digits is not reported }
    property ItfMinLength: Integer read FItfMinLength write SetItfMinLength default UsualItfLength;
  end;

{ 'EAN-13'; '' of bkUnknown }
function BarcodeKindName(AKind: TBarcodeKind): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  System.ImageFiles,
  System.Barcode.Api,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Wincodec;
{$ENDREGION}

resourcestring
  SBarcodeReaderMissing = '바코드 읽기를 쓸 수 없습니다: %s';
  SBarcodeReaderOld = 'lumibarcode.dll 이 옛 버전이라 %s 바코드를 읽지 못합니다. 프로그램과 함께 배포된 파일로 바꾸세요.';
  SBarcodeReaderNoEntry = 'lumibarcode.dll 이 바코드 읽기가 없는 옛 버전입니다.';
  SBarcodeReaderNoKinds = '찾을 바코드 종류(Kinds)가 비어 있습니다.';
  SBarcodeReaderFailed = '바코드를 읽다가 실패했습니다: %s';
  SBarcodeReaderNoPicture = '열 수 없는 그림입니다.';
  SBarcodeReaderTooLarge = '그림이 너무 큽니다(%d x %d).';
  SBarcodeReaderBadPicture = '그림의 크기나 내용이 비어 있습니다.';

var
  ReaderResStrings: array[0..7] of TResStringItem;

const
  { a small file can say it is a huge picture }
  MostPixels = 100000000;

  KindBits: array[TBarcodeKind] of Cardinal = (0, BC_SYM_QRCODE, BC_SYM_DATAMATRIX, BC_SYM_AZTEC, BC_SYM_PDF417,
    BC_SYM_CODE128, BC_SYM_CODE39, BC_SYM_EAN13, BC_SYM_EAN8, BC_SYM_ITF, BC_SYM_UPCA, BC_SYM_UPCE, BC_SYM_CODE93,
    BC_SYM_CODABAR);

  KindNames: array[TBarcodeKind] of string = ('', 'QR Code', 'Data Matrix', 'Aztec', 'PDF417', 'Code 128', 'Code 39',
    'EAN-13', 'EAN-8', 'ITF', 'UPC-A', 'UPC-E', 'Code 93', 'Codabar');

function BarcodeKindName(AKind: TBarcodeKind): string;
begin
  Result := KindNames[AKind];
end;

function TBarcodeFound.Bounds: TRect;
begin
  Result := Rect(Corners[0].X, Corners[0].Y, Corners[0].X, Corners[0].Y);
  for var I := 1 to 3 do
  begin
    Result.Left := Min(Result.Left, Corners[I].X);
    Result.Top := Min(Result.Top, Corners[I].Y);
    Result.Right := Max(Result.Right, Corners[I].X);
    Result.Bottom := Max(Result.Bottom, Corners[I].Y);
  end;
end;

{$REGION 'the picture'}

type
  TGrayPicture = record
    Pixels: TBytes;
    Width, Height: Integer;
    { EXIF's 1..8 }
    Orientation: Integer;
  end;

procedure CheckSize(AWidth, AHeight: Int64);
begin
  if (AWidth <= 0) or (AHeight <= 0) then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderBadPicture));
  if AWidth * AHeight > MostPixels then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderTooLarge, [AWidth, AHeight]));
end;

{ one row; AUsesAlpha: over white }
procedure GrayRow(ASource, ATarget: PByte; AWidth: Integer; AUsesAlpha: Boolean);
begin
  for var I := 0 to AWidth - 1 do
  begin
    var Light := (ASource[0] * 29 + ASource[1] * 150 + ASource[2] * 77) shr 8;
    if AUsesAlpha then
      Light := (Light * ASource[3] + 255 * (255 - ASource[3])) div 255;
    ATarget[I] := Byte(Light);
    Inc(ASource, 4);
  end;
end;

function OrientationOf(const AFrame: IWICBitmapFrameDecode): Integer;
begin
  Result := 1;
  { no reader: the format has no metadata }
  var Metadata: IWICMetadataQueryReader;
  if AFrame.GetMetadataQueryReader(Metadata) <> S_OK then
    Exit;

  var Value := Default(PROPVARIANT);
  if Metadata.GetMetadataByName('System.Photo.Orientation', Value) <> S_OK then
    Exit;
  if (Value.vt = VT_UI2) and InRange(Value.uiVal, 1, 8) then
    Result := Value.uiVal;
  PropVariantClear(Value);
end;

{ the interfaces live here: gone before COM is closed. A band of rows at a time: a picture as a whole in 32 bits would
  take four times what is kept of it }
function Decode(const AContent: TBytes; out APicture: TGrayPicture): Boolean;
const
  BandRows = 64;
begin
  Result := False;
  APicture := Default(TGrayPicture);
  APicture.Orientation := 1;

  var Factory: IWICImagingFactory;
  if Failed(CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER, IWICImagingFactory, Factory)) then
    Exit;
  var Source: IWICStream;
  if Failed(Factory.CreateStream(Source)) or Failed(Source.InitializeFromMemory(@AContent[0], Length(AContent))) then
    Exit;
  var Decoder: IWICBitmapDecoder;
  if Failed(Factory.CreateDecoderFromStream(Source, TGUID.Empty, WICDecodeMetadataCacheOnDemand, Decoder)) then
    Exit;
  var Frame: IWICBitmapFrameDecode;
  var Converter: IWICFormatConverter;
  var PixelWidth, PixelHeight: UINT;
  if Failed(Decoder.GetFrame(0, Frame)) or Failed(Frame.GetSize(PixelWidth, PixelHeight)) then
    Exit;
  CheckSize(PixelWidth, PixelHeight);
  if Failed(Factory.CreateFormatConverter(Converter)) or Failed(Converter.Initialize(Frame,
    GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nil, 0, WICBitmapPaletteTypeCustom)) then
    Exit;

  APicture.Width := Integer(PixelWidth);
  APicture.Height := Integer(PixelHeight);
  { HEIF's codec turns the picture itself }
  if not (ImageFileKindOf(AContent) in [ikHeif, ikAvif]) then
    APicture.Orientation := OrientationOf(Frame);
  SetLength(APicture.Pixels, APicture.Width * APicture.Height);

  var RowSize := APicture.Width * 4;
  var Band: TBytes;
  SetLength(Band, RowSize * BandRows);
  var Top := 0;
  while Top < APicture.Height do
  begin
    var Part: WICRect;
    Part.X := 0;
    Part.Y := Top;
    Part.Width := APicture.Width;
    Part.Height := Min(BandRows, APicture.Height - Top);
    if Failed(Converter.CopyPixels(@Part, RowSize, Length(Band), @Band[0])) then
      Exit;
    for var I := 0 to Part.Height - 1 do
      GrayRow(@Band[I * RowSize], @APicture.Pixels[(Top + I) * APicture.Width], APicture.Width, True);
    Inc(Top, Part.Height);
  end;
  Result := True;
end;

function PictureOf(const AContent: TBytes): TGrayPicture;
begin
  if Length(AContent) = 0 then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderBadPicture));

  { a thread that has COM another way keeps it: WIC works in both }
  var IsOpened := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  try
    if not Decode(AContent, Result) then
      raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderNoPicture));
  finally
    if IsOpened then
      CoUninitialize;
  end;
end;

{ from the stored picture to the one that is shown }
procedure MakeUpright(var AFound: TBarcodeFound; const APicture: TGrayPicture);
begin
  var LastX := APicture.Width - 1;
  var LastY := APicture.Height - 1;
  for var I := 0 to 3 do
  begin
    var X := AFound.Corners[I].X;
    var Y := AFound.Corners[I].Y;
    case APicture.Orientation of
      2: AFound.Corners[I] := Point(LastX - X, Y);
      3: AFound.Corners[I] := Point(LastX - X, LastY - Y);
      4: AFound.Corners[I] := Point(X, LastY - Y);
      5: AFound.Corners[I] := Point(Y, X);
      6: AFound.Corners[I] := Point(LastY - Y, X);
      7: AFound.Corners[I] := Point(LastY - Y, LastX - X);
      8: AFound.Corners[I] := Point(Y, LastX - X);
    end;
  end;
  AFound.Angle := RadToDeg(ArcTan2(AFound.Corners[1].Y - AFound.Corners[0].Y,
    AFound.Corners[1].X - AFound.Corners[0].X));
end;

{$ENDREGION}

{$REGION 'TBarcodeReader'}

constructor TBarcodeReader.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FKinds := UsualBarcodeKinds;
  FMaxCount := 8;
  FTryHarder := True;
  FFindTilted := True;
  FItfMinLength := UsualItfLength;
end;

procedure TBarcodeReader.SetKinds(AValue: TBarcodeKinds);
begin
  FKinds := AValue - [bkUnknown];
end;

procedure TBarcodeReader.SetMaxCount(AValue: Integer);
begin
  FMaxCount := EnsureRange(AValue, 1, 255);
end;

procedure TBarcodeReader.SetItfMinLength(AValue: Integer);
begin
  FItfMinLength := Max(AValue, 0);
end;

class function TBarcodeReader.IsAvailable: Boolean;
begin
  Result := BarcodeApiAvailable and BarcodeReaderAvailable;
end;

class function TBarcodeReader.UnavailableReason: string;
begin
  if not BarcodeApiAvailable then
    Result := BarcodeApiLoadError
  else if not BarcodeReaderAvailable then
    Result := SRes(@SBarcodeReaderNoEntry)
  else
    Result := '';
end;

function TBarcodeReader.ReadGray(AData: PByte; AWidth, AHeight, AStride: Integer): TArray<TBarcodeFound>;
var
  Answer: PBcReadResult;
  Problem: array[0..BC_ERRMSG_LEN - 1] of AnsiChar;
begin
  Result := nil;
  if not IsAvailable then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderMissing, [UnavailableReason]));
  if FKinds = [] then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderNoKinds));
  CheckSize(AWidth, AHeight);
  if AData = nil then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderBadPicture));

  var Wanted := Cardinal(0);
  for var Kind in FKinds do
  begin
    { an older library takes a kind it does not know for none, and looks for Data Matrix }
    if KindBits[Kind] and not BarcodeReaderFormats <> 0 then
      raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderOld, [KindNames[Kind]]));
    Wanted := Wanted or KindBits[Kind];
  end;

  { several, whatever MaxCount: a part of an ITF symbol that is not reported must not take the place of a code }
  var Flags := BC_READ_MULTI or BC_READ_KOREAN or (Cardinal(Max(FMaxCount, 8)) shl BC_READ_MAX_SHIFT);
  if FTryHarder then
    Flags := Flags or BC_READ_TRY_HARDER;
  if FFindTilted then
    Flags := Flags or BC_READ_TRY_TILT;

  Answer := nil;
  FillChar(Problem, SizeOf(Problem), 0);
  if lumi_bc_read(AData, AWidth, AHeight, AStride, Wanted, Flags, Answer, @Problem[0], SizeOf(Problem)) <> 0 then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderFailed, [UTF8ToString(RawByteString(PAnsiChar(@Problem[0])))]));
  if Answer = nil then
    Exit;

  try
    for var I := 0 to Answer^.Count - 1 do
    begin
      var Symbol := PBcSymbol(PByte(Answer^.Symbols) + I * SizeOf(TBcSymbol));
      var Found := Default(TBarcodeFound);
      for var Kind := Low(TBarcodeKind) to High(TBarcodeKind) do
        if KindBits[Kind] = Symbol^.Symbology then
          Found.Kind := Kind;
      Found.Text := UTF8ToString(RawByteString(Symbol^.Text));
      if (Symbol^.Ok = 0) or ((Found.Kind = bkItf) and (Length(Found.Text) < FItfMinLength)) then
        Continue;

      SetLength(Found.Content, Symbol^.BytesLen);
      if Symbol^.BytesLen > 0 then
        Move(Symbol^.Bytes^, Found.Content[0], Symbol^.BytesLen);
      for var J := 0 to 3 do
        Found.Corners[J] := Point(Symbol^.CornerX[J], Symbol^.CornerY[J]);
      Found.Angle := Symbol^.Angle;
      Result := Result + [Found];
      if Length(Result) = FMaxCount then
        Break;
    end;
  finally
    lumi_bc_read_free(Answer);
  end;
end;

function TBarcodeReader.ReadBgra(AData: PByte; AWidth, AHeight, AStride: Integer;
  AUsesAlpha: Boolean): TArray<TBarcodeFound>;
begin
  CheckSize(AWidth, AHeight);
  if AData = nil then
    raise EBarcodeReaderError.Create(SRes(@SBarcodeReaderBadPicture));
  if AStride = 0 then
    AStride := AWidth * 4;

  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight);
  for var I := 0 to AHeight - 1 do
    GrayRow(AData + NativeInt(I) * AStride, @Pixels[I * AWidth], AWidth, AUsesAlpha);
  Result := ReadGray(@Pixels[0], AWidth, AHeight);
end;

function TBarcodeReader.ReadImage(const AContent: TBytes): TArray<TBarcodeFound>;
begin
  var Picture := PictureOf(AContent);
  Result := ReadGray(@Picture.Pixels[0], Picture.Width, Picture.Height);
  if Picture.Orientation <> 1 then
    for var I := 0 to High(Result) do
      MakeUpright(Result[I], Picture);
end;

function TBarcodeReader.ReadFile(const AFileName: string): TArray<TBarcodeFound>;
begin
  var Content: TBytes := nil;
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Content, Stream.Size);
    if Length(Content) > 0 then
      Stream.ReadBuffer(Content[0], Length(Content));
  finally
    Stream.Free;
  end;
  Result := ReadImage(Content);
end;

{$ENDREGION}

initialization
  ReaderResStrings[0].Res := @SBarcodeReaderMissing; ReaderResStrings[0].Name := 'SBarcodeReaderMissing';
  ReaderResStrings[1].Res := @SBarcodeReaderOld; ReaderResStrings[1].Name := 'SBarcodeReaderOld';
  ReaderResStrings[2].Res := @SBarcodeReaderNoEntry; ReaderResStrings[2].Name := 'SBarcodeReaderNoEntry';
  ReaderResStrings[3].Res := @SBarcodeReaderNoKinds; ReaderResStrings[3].Name := 'SBarcodeReaderNoKinds';
  ReaderResStrings[4].Res := @SBarcodeReaderFailed; ReaderResStrings[4].Name := 'SBarcodeReaderFailed';
  ReaderResStrings[5].Res := @SBarcodeReaderNoPicture; ReaderResStrings[5].Name := 'SBarcodeReaderNoPicture';
  ReaderResStrings[6].Res := @SBarcodeReaderTooLarge; ReaderResStrings[6].Name := 'SBarcodeReaderTooLarge';
  ReaderResStrings[7].Res := @SBarcodeReaderBadPicture; ReaderResStrings[7].Name := 'SBarcodeReaderBadPicture';
  RegisterLangStrings('System.Barcode.Reader', ReaderResStrings);

finalization
  UnregisterLangStrings(ReaderResStrings);

end.
