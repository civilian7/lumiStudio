unit BarcodePictures;

{ Pictures of barcodes for tests: drawn by lumibarcode.dll, turned, blurred, put on a page, as the bytes of a file. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Barcode.Api,
  System.Barcode.Types,
  TestChk;
{$ENDREGION}

type
  { a byte a pixel, 0 black }
  TGray = record
    Pixels: TBytes;
    Width, Height: Integer;
    procedure Fill(AWidth, AHeight: Integer);
    { as it is seen after a clockwise turn; the corners of the page are white }
    function Turned(ADegrees: Double): TGray;
    function Blurred(ASigma: Double): TGray;
    procedure Put(const AOther: TGray; ALeft, ATop: Integer);
    function AsBgra: TBytes;
    { a 32 bit bitmap file }
    function AsBitmapFile: TBytes;
  end;

{ the bars of a symbol as pixels, with white around it. AMode, AEci: zint's input mode (0 bytes as they are, 1 UTF-8) }
function Drawn(ASymbology: TBarcodeSymbology; const AData: TBytes; AModule: Integer = 3; AMode: Integer = 1): TGray;
function DrawnText(ASymbology: TBarcodeSymbology; const AData: string; AModule: Integer = 3): TGray;
function JpegOf(const ABgra: TBytes; AWidth, AHeight: Integer): TBytes;

implementation

{$REGION 'uses'}
uses
  System.Win.ComObj,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Wincodec;
{$ENDREGION}

procedure TGray.Fill(AWidth, AHeight: Integer);
begin
  Width := AWidth;
  Height := AHeight;
  SetLength(Pixels, 0);
  SetLength(Pixels, AWidth * AHeight);
  FillChar(Pixels[0], Length(Pixels), 255);
end;

function TGray.Turned(ADegrees: Double): TGray;
begin
  var Sine, Cosine: Extended;
  SinCos(DegToRad(ADegrees), Sine, Cosine);
  Result.Fill(Ceil(Width * Abs(Cosine) + Height * Abs(Sine)) + 2, Ceil(Width * Abs(Sine) + Height * Abs(Cosine)) + 2);
  for var Y := 0 to Result.Height - 1 do
    for var X := 0 to Result.Width - 1 do
    begin
      var FromX := (Width - 1) / 2 + (X - (Result.Width - 1) / 2) * Cosine + (Y - (Result.Height - 1) / 2) * Sine;
      var FromY := (Height - 1) / 2 - (X - (Result.Width - 1) / 2) * Sine + (Y - (Result.Height - 1) / 2) * Cosine;
      var Left := Floor(FromX);
      var Top := Floor(FromY);
      if (Left < 0) or (Top < 0) or (Left >= Width - 1) or (Top >= Height - 1) then
        Continue;
      var PartX := FromX - Left;
      var PartY := FromY - Top;
      var At := Top * Width + Left;
      Result.Pixels[Y * Result.Width + X] := Byte(Round(
        (Pixels[At] * (1 - PartX) + Pixels[At + 1] * PartX) * (1 - PartY)
        + (Pixels[At + Width] * (1 - PartX) + Pixels[At + Width + 1] * PartX) * PartY));
    end;
end;

function TGray.Blurred(ASigma: Double): TGray;
var
  Weights: array[-6..6] of Double;
begin
  var Total := Double(0);
  for var I := -6 to 6 do
  begin
    Weights[I] := Exp(-I * I / (2 * ASigma * ASigma));
    Total := Total + Weights[I];
  end;

  var Across: TArray<Double>;
  SetLength(Across, Length(Pixels));
  for var Y := 0 to Height - 1 do
    for var X := 0 to Width - 1 do
    begin
      var Sum := Double(0);
      for var I := -6 to 6 do
        Sum := Sum + Weights[I] * Pixels[Y * Width + EnsureRange(X + I, 0, Width - 1)];
      Across[Y * Width + X] := Sum / Total;
    end;

  Result.Fill(Width, Height);
  for var Y := 0 to Height - 1 do
    for var X := 0 to Width - 1 do
    begin
      var Sum := Double(0);
      for var I := -6 to 6 do
        Sum := Sum + Weights[I] * Across[EnsureRange(Y + I, 0, Height - 1) * Width + X];
      Result.Pixels[Y * Width + X] := Byte(Round(Sum / Total));
    end;
end;

procedure TGray.Put(const AOther: TGray; ALeft, ATop: Integer);
begin
  for var I := 0 to AOther.Height - 1 do
    Move(AOther.Pixels[I * AOther.Width], Pixels[(ATop + I) * Width + ALeft], AOther.Width);
end;

function TGray.AsBgra: TBytes;
begin
  SetLength(Result, Length(Pixels) * 4);
  for var I := 0 to High(Pixels) do
  begin
    Result[I * 4] := Pixels[I];
    Result[I * 4 + 1] := Pixels[I];
    Result[I * 4 + 2] := Pixels[I];
    Result[I * 4 + 3] := 255;
  end;
end;

function TGray.AsBitmapFile: TBytes;
var
  Head: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
begin
  var Rows := AsBgra;
  Head := Default(TBitmapFileHeader);
  Head.bfType := $4D42;
  Head.bfOffBits := SizeOf(Head) + SizeOf(Info);
  Head.bfSize := Head.bfOffBits + Cardinal(Length(Rows));
  Info := Default(TBitmapInfoHeader);
  Info.biSize := SizeOf(Info);
  Info.biWidth := Width;
  { the upper row first }
  Info.biHeight := -Height;
  Info.biPlanes := 1;
  Info.biBitCount := 32;
  SetLength(Result, Head.bfSize);
  Move(Head, Result[0], SizeOf(Head));
  Move(Info, Result[SizeOf(Head)], SizeOf(Info));
  Move(Rows[0], Result[Head.bfOffBits], Length(Rows));
end;

function Drawn(ASymbology: TBarcodeSymbology; const AData: TBytes; AModule: Integer = 3; AMode: Integer = 1): TGray;
var
  Encoded: PBcNativeResult;
  Options: TBcNativeOptions;
  Problem: array[0..255] of AnsiChar;
begin
  Chk.IsTrue(BarcodeApiAvailable, 'lumibarcode.dll: ' + BarcodeApiLoadError);
  Options := Default(TBcNativeOptions);
  Options.InputMode := AMode;
  Options.DotSize := -1;
  Options.GuardDescent := -1;
  Options.TextGap := -1;
  Encoded := nil;
  FillChar(Problem, SizeOf(Problem), 0);
  Chk.IsTrue(lumi_bc_encode(BARCODE_ZINT_ID[ASymbology], @AData[0], Length(AData), @Options, Encoded, @Problem[0],
    SizeOf(Problem)) < BC_ERROR, 'making ' + BarcodeName(ASymbology) + ': ' + UTF8ToString(RawByteString(PAnsiChar(@Problem[0]))));
  try
    var Margin := 12 * AModule;
    Result.Fill(Ceil(Encoded^.Width) * AModule + 2 * Margin, Ceil(Encoded^.Height) * AModule + 2 * Margin);
    for var I := 0 to Encoded^.RectCount - 1 do
    begin
      var Bar := PBcNativeRect(PByte(Encoded^.Rects) + I * SizeOf(TBcNativeRect));
      for var Y := Round(Bar^.Y * AModule) to Round((Bar^.Y + Bar^.H) * AModule) - 1 do
        FillChar(Result.Pixels[(Margin + Y) * Result.Width + Margin + Round(Bar^.X * AModule)], Round(Bar^.W * AModule), 0);
    end;
  finally
    lumi_bc_free(Encoded);
  end;
end;

function DrawnText(ASymbology: TBarcodeSymbology; const AData: string; AModule: Integer = 3): TGray;
begin
  Result := Drawn(ASymbology, TEncoding.UTF8.GetBytes(AData), AModule);
end;

function JpegOf(const ABgra: TBytes; AWidth, AHeight: Integer): TBytes;
begin
  Result := nil;
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  var Factory: IWICImagingFactory;
  OleCheck(CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER, IWICImagingFactory, Factory));
  var Source: IWICBitmap;
  OleCheck(Factory.CreateBitmapFromMemory(AWidth, AHeight, GUID_WICPixelFormat32bppBGR, AWidth * 4, Length(ABgra),
    @ABgra[0], Source));
  var Written := TMemoryStream.Create;
  try
    var Target := TStreamAdapter.Create(Written, soReference) as IStream;
    var Encoder: IWICBitmapEncoder;
    var Frame: IWICBitmapFrameEncode;
    var Options: IPropertyBag2;
    OleCheck(Factory.CreateEncoder(GUID_ContainerFormatJpeg, TGUID.Empty, Encoder));
    OleCheck(Encoder.Initialize(Target, WICBitmapEncoderNoCache));
    OleCheck(Encoder.CreateNewFrame(Frame, Options));
    OleCheck(Frame.Initialize(Options));
    OleCheck(Frame.WriteSource(Source, nil));
    OleCheck(Frame.Commit);
    OleCheck(Encoder.Commit);
    SetLength(Result, Written.Size);
    Move(Written.Memory^, Result[0], Length(Result));
  finally
    Written.Free;
  end;
end;

end.
