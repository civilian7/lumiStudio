unit BarcodeReaderTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  fpcunit,
  testregistry,
  TestChk,
  System.Barcode.Types,
  System.Barcode.Api,
  System.Barcode.Reader;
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

  TBarcodeReaderTests = class(TTestCase)
  strict private
    FReader: TBarcodeReader;
    function Read(const APicture: TGray): TArray<TBarcodeFound>;
    { the only one there is, or a failure }
    function One(const APicture: TGray; const AWhat: string): TBarcodeFound;
    procedure CheckKind(ASymbology: TBarcodeSymbology; const AData, AExpected: string; AKind: TBarcodeKind);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Library_ReadsEveryKind;
    procedure Kinds_EachReadBack;
    procedure Kinds_OnlyThoseAsked;
    procedure UpcA_IsAnEan13WithZero;
    procedure Itf_ShortOnesAreNotReported;
    procedure Turned_EveryFiveDegrees;
    procedure Turned_CornersAreInThePicture;
    procedure Turned_SquareCodesTellTheAngle;
    procedure Tilted_CanBeLeftOut;
    procedure Several_InOnePicture;
    procedure Several_Tilted;
    procedure Blurred_Somewhat;
    procedure Korean_Utf8AndEucKr;
    procedure Korean_OtherTextStays;
    procedure Nothing_IsNoError;
    procedure Wrong_SaysWhy;
    procedure Files_AndRows;
    procedure Files_PhotoHeldSideways;
    procedure Threads_AtOnce;
    procedure Page_A4At300Dpi;
  end;

implementation

{$REGION 'uses'}
uses
  System.ImageFiles,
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

{ the bars of a symbol as pixels, with white around it. AMode, AEci: zint's input mode (0 bytes as they are, 1 UTF-8) }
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

procedure TBarcodeReaderTests.SetUp;
begin
  FReader := TBarcodeReader.Create(nil);
end;

procedure TBarcodeReaderTests.TearDown;
begin
  FreeAndNil(FReader);
end;

function TBarcodeReaderTests.Read(const APicture: TGray): TArray<TBarcodeFound>;
begin
  Result := FReader.ReadGray(@APicture.Pixels[0], APicture.Width, APicture.Height);
end;

function TBarcodeReaderTests.One(const APicture: TGray; const AWhat: string): TBarcodeFound;
begin
  var Found := Read(APicture);
  Chk.AreEqual(1, Integer(Length(Found)), AWhat + ': how many');
  Result := Found[0];
end;

procedure TBarcodeReaderTests.Library_ReadsEveryKind;
begin
  Chk.IsTrue(TBarcodeReader.IsAvailable, TBarcodeReader.UnavailableReason);
  Chk.AreEqual('', TBarcodeReader.UnavailableReason, 'no reason');
  Chk.AreEqual($1FFF, Integer(BarcodeReaderFormats), 'what the library knows');
  for var Kind := Succ(bkUnknown) to High(TBarcodeKind) do
    Chk.IsTrue(BarcodeKindName(Kind) <> '', 'a name');
end;

procedure TBarcodeReaderTests.CheckKind(ASymbology: TBarcodeSymbology; const AData, AExpected: string;
  AKind: TBarcodeKind);
begin
  FReader.Kinds := [AKind];
  var Found := One(DrawnText(ASymbology, AData), BarcodeKindName(AKind));
  Chk.AreEqual(BarcodeKindName(AKind), BarcodeKindName(Found.Kind), 'the kind');
  Chk.AreEqual(AExpected, Found.Text, BarcodeKindName(AKind));
  Chk.IsTrue(Length(Found.Content) > 0, 'its bytes');
end;

procedure TBarcodeReaderTests.Kinds_EachReadBack;
begin
  CheckKind(bcsQrcode, 'https://lumistudio.dev', 'https://lumistudio.dev', bkQRCode);
  CheckKind(bcsDatamatrix, 'LOT-20261227', 'LOT-20261227', bkDataMatrix);
  CheckKind(bcsAztec, 'TICKET 7', 'TICKET 7', bkAztec);
  CheckKind(bcsPdf417, 'PDF417 of some length', 'PDF417 of some length', bkPdf417);
  CheckKind(bcsCode128, 'ABC-1234', 'ABC-1234', bkCode128);
  CheckKind(bcsCode39, 'STOCK 42', 'STOCK 42', bkCode39);
  CheckKind(bcsEan13, '880123456789', '8801234567893', bkEan13);
  CheckKind(bcsEan8, '8801234', '88012346', bkEan8);
  CheckKind(bcsITF14, '1880123456789', '18801234567890', bkItf);
  CheckKind(bcsUpca, '03600029145', '036000291452', bkUpcA);
  CheckKind(bcsUpce, '0123456', '01234565', bkUpcE);
  CheckKind(bcsCode93, 'CODE93 TEST', 'CODE93 TEST', bkCode93);
  CheckKind(bcsCodabar, 'A12345678B', 'A12345678B', bkCodabar);
end;

procedure TBarcodeReaderTests.Kinds_OnlyThoseAsked;
begin
  var Picture := DrawnText(bcsCode93, 'NOT USUAL');
  Chk.AreEqual(0, Integer(Length(Read(Picture))), 'not of the usual kinds');
  FReader.Kinds := FReader.Kinds + [bkCode93, bkUnknown];
  Chk.IsFalse(bkUnknown in FReader.Kinds, 'bkUnknown is none to look for');
  Chk.AreEqual('NOT USUAL', One(Picture, 'asked for').Text, 'asked for');
end;

{ the same bars: the number a shop knows it by has 13 digits, unless UPC-A is asked for }
procedure TBarcodeReaderTests.UpcA_IsAnEan13WithZero;
begin
  var Picture := DrawnText(bcsUpca, '03600029145');
  var Found := One(Picture, 'the usual kinds');
  Chk.IsTrue(Found.Kind = bkEan13, 'an EAN-13');
  Chk.AreEqual('0036000291452', Found.Text, 'with its zero');
  FReader.Kinds := FReader.Kinds + [bkUpcA];
  Found := One(Picture, 'with UPC-A');
  Chk.IsTrue(Found.Kind = bkUpcA, 'an UPC-A');
  Chk.AreEqual('036000291452', Found.Text, 'without');
end;

procedure TBarcodeReaderTests.Itf_ShortOnesAreNotReported;
begin
  var Picture := DrawnText(bcsC25Inter, '12345678');
  Chk.AreEqual(0, Integer(Length(Read(Picture))), '8 digits, of 14');
  FReader.ItfMinLength := 8;
  Chk.AreEqual('12345678', One(Picture, '8 digits asked').Text, '8 digits');
end;

procedure TBarcodeReaderTests.Turned_EveryFiveDegrees;
const
  Turning: array[0..5] of TBarcodeSymbology = (bcsEan13, bcsCode128, bcsCode39, bcsITF14, bcsQrcode, bcsDatamatrix);
  Contents: array[0..5] of string = ('880123456789', 'ABC-1234', 'STOCK 42', '1880123456789', 'QR 2026', 'DM 2026');
  Answers: array[0..5] of string = ('8801234567893', 'ABC-1234', 'STOCK 42', '18801234567890', 'QR 2026', 'DM 2026');
begin
  var Missed := '';
  for var I := 0 to High(Turning) do
  begin
    var Straight := DrawnText(Turning[I], Contents[I]);
    for var Step := 0 to 36 do
    begin
      var Found := Read(Straight.Turned(Step * 5));
      if (Length(Found) <> 1) or (Found[0].Text <> Answers[I]) then
        Missed := Missed + Format(' %s at %d (%d);', [BarcodeName(Turning[I]), Step * 5, Length(Found)]);
    end;
  end;
  Chk.AreEqual('', Missed, 'every five degrees');
end;

procedure TBarcodeReaderTests.Turned_CornersAreInThePicture;
begin
  var Straight := DrawnText(bcsEan13, '880123456789');
  { an EAN-13 is 95 modules wide, of 3 pixels here }
  var Half := 95 * 3 / 2;
  for var Degrees in [0, 40, 60, 75, 120, 150] do
  begin
    var Picture := Straight.Turned(Degrees);
    var Found := One(Picture, IntToStr(Degrees) + ' degrees');
    var Leaning := Found.Angle - Degrees;
    if Leaning > 90 then
      Leaning := Leaning - 180
    else if Leaning < -90 then
      Leaning := Leaning + 180;
    { bars are read along level lines: how much they lean is known to some 20 degrees }
    Chk.IsTrue(Abs(Leaning) < 21, Format('%d degrees is said to be %.1f', [Degrees, Found.Angle]));

    { the left end and the right end of the bars, whichever way it was read }
    var Sine, Cosine: Extended;
    SinCos(DegToRad(Degrees), Sine, Cosine);
    var MiddleX := Double(0);
    var MiddleY := Double(0);
    for var I := 0 to 3 do
    begin
      MiddleX := MiddleX + Found.Corners[I].X / 4;
      MiddleY := MiddleY + Found.Corners[I].Y / 4;
    end;
    var Across := Hypot(Found.Corners[1].X - Found.Corners[0].X, Found.Corners[1].Y - Found.Corners[0].Y);
    Chk.IsTrue(Abs(Across - 2 * Half) < 14, Format('%d degrees: %.0f wide, not %.0f', [Degrees, Across, 2 * Half]));
    { the lines the engine read lie across the bars: the middle is somewhere along them }
    var Off := Abs((MiddleX - Picture.Width / 2) * Cosine + (MiddleY - Picture.Height / 2) * Sine);
    Chk.IsTrue(Off < 10, Format('%d degrees: the middle is off by %.0f', [Degrees, Off]));
    Chk.IsTrue(Rect(0, 0, Picture.Width, Picture.Height).Contains(Found.Bounds.CenterPoint), 'in the picture');
  end;
end;

procedure TBarcodeReaderTests.Turned_SquareCodesTellTheAngle;
begin
  var Straight := DrawnText(bcsQrcode, 'QR 2026');
  for var Degrees in [0, 17, 40, 75, 120, 150] do
  begin
    var Found := One(Straight.Turned(Degrees), IntToStr(Degrees) + ' degrees');
    Chk.IsTrue(Abs(Found.Angle - Degrees) < 3, Format('%d degrees is said to be %.1f', [Degrees, Found.Angle]));
  end;
end;

procedure TBarcodeReaderTests.Tilted_CanBeLeftOut;
begin
  var Picture := DrawnText(bcsEan13, '880123456789').Turned(45);
  Chk.AreEqual('8801234567893', One(Picture, '45 degrees').Text, '45 degrees');
  FReader.FindTilted := False;
  Chk.AreEqual(0, Integer(Length(Read(Picture))), 'not looked for');
end;

procedure TBarcodeReaderTests.Several_InOnePicture;
var
  Page: TGray;
begin
  Page.Fill(900, 1500);
  for var I := 0 to 9 do
    Page.Put(DrawnText(bcsCode128, 'ROW ' + IntToStr(I), 2), 40 + (I mod 2) * 420, 20 + (I div 2) * 290);
  FReader.MaxCount := 20;
  var Found := Read(Page);
  var Texts := TStringList.Create;
  try
    Texts.Sorted := True;
    for var Symbol in Found do
      Texts.Add(Symbol.Text);
    Chk.AreEqual('ROW 0,ROW 1,ROW 2,ROW 3,ROW 4,ROW 5,ROW 6,ROW 7,ROW 8,ROW 9', string.Join(',', Texts.ToStringArray),
      'ten of them');
  finally
    Texts.Free;
  end;
  FReader.MaxCount := 3;
  Chk.AreEqual(3, Integer(Length(Read(Page))), 'no more than asked');
end;

procedure TBarcodeReaderTests.Several_Tilted;
var
  Page: TGray;
begin
  Page.Fill(1400, 700);
  Page.Put(DrawnText(bcsEan13, '880123456789').Turned(30), 20, 20);
  Page.Put(DrawnText(bcsCode128, 'LEANS').Turned(60), 760, 20);
  var Found := Read(Page);
  Chk.AreEqual(2, Integer(Length(Found)), 'each once');
  Chk.IsTrue(Found[0].Text <> Found[1].Text, 'two different ones');
end;

procedure TBarcodeReaderTests.Blurred_Somewhat;
begin
  Chk.AreEqual('8801234567893', One(DrawnText(bcsEan13, '880123456789').Blurred(1.2), 'blurred').Text, 'blurred');
end;

procedure TBarcodeReaderTests.Korean_Utf8AndEucKr;
begin
  FReader.Kinds := [bkQRCode, bkDataMatrix];
  var Korean := TEncoding.GetEncoding(949);
  try
    { the last two letters are not in EUC-KR proper, only in Windows' extension of it }
    for var Text in ['삼다수 2L', '국세청 현금영수증 123-45-67890', '가', '뷁햏'] do
    begin
      Chk.AreEqual(Text, One(DrawnText(bcsQrcode, Text), 'as zint makes it').Text, 'UTF-8 that is said');
      Chk.AreEqual(Text, One(Drawn(bcsQrcode, TEncoding.UTF8.GetBytes(Text), 3, 0), 'UTF-8').Text, 'UTF-8, not said');
      Chk.AreEqual(Text, One(Drawn(bcsQrcode, Korean.GetBytes(Text), 3, 0), 'EUC-KR').Text, 'EUC-KR');
      Chk.AreEqual(Text, One(Drawn(bcsDatamatrix, Korean.GetBytes(Text), 4, 0), 'EUC-KR').Text, 'EUC-KR in a Data Matrix');
    end;
  finally
    Korean.Free;
  end;
end;

procedure TBarcodeReaderTests.Korean_OtherTextStays;
begin
  { the Kanji mode of a QR code is Japanese by itself }
  Chk.AreEqual('日本語', One(DrawnText(bcsQrcode, '日本語'), 'Japanese').Text, 'Japanese');
  Chk.AreEqual('Grüße', One(DrawnText(bcsQrcode, 'Grüße'), 'German').Text, 'German');
end;

procedure TBarcodeReaderTests.Nothing_IsNoError;
var
  Page: TGray;
begin
  Page.Fill(400, 300);
  Chk.AreEqual(0, Integer(Length(Read(Page))), 'a white page');
  RandSeed := 7;
  for var I := 0 to High(Page.Pixels) do
    Page.Pixels[I] := Byte(Random(256));
  Chk.AreEqual(0, Integer(Length(Read(Page))), 'noise');
  Page.Fill(1, 1);
  Chk.AreEqual(0, Integer(Length(Read(Page))), 'a point');
end;

procedure TBarcodeReaderTests.Wrong_SaysWhy;
begin
  Chk.WillRaise(
    procedure
    begin
      FReader.ReadImage(TEncoding.UTF8.GetBytes('this is no picture'));
    end, EBarcodeReaderError, 'no picture');
  Chk.WillRaise(
    procedure
    begin
      FReader.ReadImage(nil);
    end, EBarcodeReaderError, 'nothing');
  Chk.WillRaise(
    procedure
    begin
      FReader.ReadGray(nil, 10, 10);
    end, EBarcodeReaderError, 'no pixels');
  Chk.WillRaise(
    procedure
    begin
      FReader.ReadFile('no such file.png');
    end, EFOpenError, 'no file');
  FReader.Kinds := [];
  Chk.WillRaise(
    procedure
    begin
      Read(DrawnText(bcsQrcode, 'A'));
    end, EBarcodeReaderError, 'no kinds');
end;

procedure TBarcodeReaderTests.Files_AndRows;
begin
  var Picture := DrawnText(bcsEan13, '880123456789');
  var Found := FReader.ReadImage(Picture.AsBitmapFile);
  Chk.AreEqual(1, Integer(Length(Found)), 'a bitmap file');
  Chk.AreEqual('8801234567893', Found[0].Text, 'its text');

  var FileName := ExtractFilePath(ParamStr(0)) + 'barcode.bmp';
  var Stream := TBytesStream.Create(Picture.AsBitmapFile);
  try
    Stream.SaveToFile(FileName);
  finally
    Stream.Free;
  end;
  Found := FReader.ReadFile(FileName);
  System.SysUtils.DeleteFile(FileName);
  Chk.AreEqual(1, Integer(Length(Found)), 'from the disk');

  { rows that go up, as a bitmap's memory has them, and rows with something between them }
  var Rows := Picture.AsBgra;
  var RowSize := Picture.Width * 4;
  var Upward: TBytes;
  SetLength(Upward, Length(Rows));
  for var I := 0 to Picture.Height - 1 do
    Move(Rows[I * RowSize], Upward[(Picture.Height - 1 - I) * RowSize], RowSize);
  Found := FReader.ReadBgra(@Upward[(Picture.Height - 1) * RowSize], Picture.Width, Picture.Height, -RowSize);
  Chk.AreEqual(1, Integer(Length(Found)), 'the lowest row first');
  Chk.IsTrue(Abs(Found[0].Angle) < 2, 'and not upside down');

  { a drawing on nothing: black bars, what is around them transparent black }
  for var I := 0 to High(Picture.Pixels) do
  begin
    Rows[I * 4 + 3] := 255 - Picture.Pixels[I];
    Rows[I * 4] := 0;
    Rows[I * 4 + 1] := 0;
    Rows[I * 4 + 2] := 0;
  end;
  Found := FReader.ReadBgra(@Rows[0], Picture.Width, Picture.Height, 0, True);
  Chk.AreEqual(1, Integer(Length(Found)), 'transparent around the bars');
end;

{ a JPEG that says it was held sideways: made here with Windows' encoder }
procedure TBarcodeReaderTests.Files_PhotoHeldSideways;

  { SOI, then an EXIF segment with the one tag, then the rest of the file }
  function WithOrientation(const AJpeg: TBytes; AValue: Byte): TBytes;
  begin
    var Tag: TBytes := [$FF, $E1, 0, 34, Ord('E'), Ord('x'), Ord('i'), Ord('f'), 0, 0, Ord('I'), Ord('I'), 42, 0, 8, 0, 0, 0,
      1, 0, $12, $01, 3, 0, 1, 0, 0, 0, AValue, 0, 0, 0, 0, 0, 0, 0];
    Result := Copy(AJpeg, 0, 2) + Tag + Copy(AJpeg, 2, MaxInt);
  end;

begin
  { the stored picture is a turned one: shown upright, the code stands at the upper left }
  var Page: TGray;
  Page.Fill(800, 600);
  Page.Put(DrawnText(bcsEan13, '880123456789'), 20, 20);
  var Stored := Page.Turned(-90);
  var Jpeg := JpegOf(Stored.AsBgra, Stored.Width, Stored.Height);
  Chk.IsTrue(ImageFileKindOf(Jpeg) = ikJpeg, 'a JPEG');

  var Lying := FReader.ReadImage(Jpeg);
  Chk.AreEqual(1, Integer(Length(Lying)), 'as it is stored');
  Chk.IsTrue(Abs(Abs(Lying[0].Angle) - 90) < 3, Format('it lies on its side (%.0f)', [Lying[0].Angle]));

  var Shown := FReader.ReadImage(WithOrientation(Jpeg, 6));
  Chk.AreEqual(1, Integer(Length(Shown)), 'as it is shown');
  Chk.IsTrue(Abs(Shown[0].Angle) < 3, Format('it stands (%.0f)', [Shown[0].Angle]));
  Chk.IsTrue((Shown[0].Bounds.Left < 100) and (Shown[0].Bounds.Right < 400) and (Shown[0].Bounds.Bottom < 300),
    Format('at the upper left (%d, %d)', [Shown[0].Bounds.Left, Shown[0].Bounds.Top]));
end;

procedure TBarcodeReaderTests.Threads_AtOnce;
var
  Workers: array[0..7] of TThread;
  Right: Integer;
begin
  var Picture := DrawnText(bcsEan13, '880123456789').Turned(45);
  var Content := Picture.AsBitmapFile;
  Right := 0;
  for var I := 0 to High(Workers) do
  begin
    Workers[I] := TThread.CreateAnonymousThread(
      procedure
      begin
        for var Round := 1 to 5 do
        begin
          var Found := FReader.ReadImage(Content);
          if (Length(Found) = 1) and (Found[0].Text = '8801234567893') then
            AtomicIncrement(Right);
        end;
      end);
    Workers[I].FreeOnTerminate := False;
    Workers[I].Start;
  end;
  for var I := 0 to High(Workers) do
  begin
    Workers[I].WaitFor;
    Workers[I].Free;
  end;
  Chk.AreEqual(40, Right, 'one reader, eight threads');
end;

{ a scanned page: how long it takes is written out, not judged }
procedure TBarcodeReaderTests.Page_A4At300Dpi;
var
  Page: TGray;

  function Timed(const AWhat: string; ACount: Integer): string;
  begin
    var Start := GetTickCount64;
    var Found := Read(Page);
    Result := Format('%s %d ms', [AWhat, GetTickCount64 - Start]);
    Chk.AreEqual(ACount, Integer(Length(Found)), AWhat);
  end;

begin
  Page.Fill(2480, 3508);
  { something like lines of print }
  RandSeed := 11;
  for var Row := 0 to 79 do
    for var X := 200 to 2279 do
      if Random(5) > 2 then
        for var Y := 0 to 23 do
          if (X + Y) mod 7 < 3 then
            Page.Pixels[(400 + Row * 38 + Y) * Page.Width + X] := 30;
  var Line := Timed('nothing on it', 0);
  FReader.FindTilted := False;
  Line := Line + ', ' + Timed('without the tilted', 0);
  FReader.FindTilted := True;
  Page.Put(DrawnText(bcsEan13, '880123456789', 4), 1800, 40);
  Line := Line + ', ' + Timed('one', 1);
  Page.Fill(2480, 3508);
  Page.Put(DrawnText(bcsEan13, '880123456789', 4).Turned(45), 1200, 1200);
  Line := Line + ', ' + Timed('one that leans', 1);
  WriteLn('  A4 at 300 dpi: ', Line);
end;

initialization
  RegisterTest(TBarcodeReaderTests);

end.
