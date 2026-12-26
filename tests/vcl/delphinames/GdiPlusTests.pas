/// <summary>GDI+ with Delphi's names (Winapi.GDIPAPI, GDIPOBJ, GDIPUTIL of source\ide\data\migrate): what is drawn is read back from the pixels, pictures go through files.</summary>
unit GdiPlusTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  TestChk,
  Winapi.GDIPAPI,
  Winapi.GDIPOBJ,
  Winapi.GDIPUTIL;
{$ENDREGION}

type
  TGdiPlusTests = class(TTestCase)
  private
    FFolder: string;
    function PixelOf(ABitmap: TGPBitmap; AX, AY: Integer): ARGB;
    function Filled(AColor: ARGB): TGPBitmap;
    procedure IsOk(AStatus: TStatus);
    procedure IsColour(AExpected, AColour: ARGB);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Colours_AreAlphaRedGreenBlue;
    procedure Records_HaveTheSizesOfC;
    procedure Pens_AndBrushesDraw;
    procedure Transforms_MoveWhatIsDrawn;
    procedure ImageAttributes_ChangeColours;
    procedure Png_ComesBackAsItWas;
    procedure Streams_HoldPictures;
    procedure Tiff_HoldsPages;
    procedure Text_IsMeasuredAndDrawn;
    procedure Text_RangesHaveRegions;
    procedure Paths_GiveTheirPoints;
    procedure PathBrush_TakesItsColours;
    procedure LastStatus_IsToldOnce;
    procedure Nil_IsAnInvalidParameter;
    procedure Clones_AreOfTheSameClass;
    procedure Metafiles_ArePlayed;
    procedure FlatFunctions_Draw;
    procedure Helpers_NameThings;
    procedure HighContrast_FlagsAreInWindows;
  end;

implementation

procedure TGdiPlusTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-gdiplus-' + IntToStr(GetCurrentProcessId)) + '\';
  ForceDirectories(FFolder);
end;

procedure TGdiPlusTests.TearDown;
begin
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

function TGdiPlusTests.PixelOf(ABitmap: TGPBitmap; AX, AY: Integer): ARGB;
begin
  IsOk(ABitmap.GetPixel(AX, AY, Result));
end;

procedure TGdiPlusTests.IsOk(AStatus: TStatus);
begin
  Chk.AreEqual('Ok', GetStatus(AStatus));
end;

procedure TGdiPlusTests.IsColour(AExpected, AColour: ARGB);
begin
  Chk.AreEqual(IntToHex(AExpected, 8), IntToHex(AColour, 8));
end;

function TGdiPlusTests.Filled(AColor: ARGB): TGPBitmap;
begin
  Result := TGPBitmap.Create(20, 10, PixelFormat32bppARGB);
  var Graphics := autofree TGPGraphics.Create(Result);
  Graphics.Clear(AColor);
end;

procedure TGdiPlusTests.Colours_AreAlphaRedGreenBlue;
begin
  IsColour($80010203, MakeColor($80, 1, 2, 3));
  IsColour($FF010203, MakeColor(1, 2, 3));
  IsColour($FF010203, ColorRefToARGB(RGB(1, 2, 3)));
  IsColour(RGB(1, 2, 3), ARGBToColorRef($80010203));
  Chk.AreEqual(1, Integer(GetRed($80010203)));
  Chk.AreEqual($80, Integer(GetAlpha($80010203)));

  { in memory: blue first }
  var Bitmap := autofree Filled(MakeColor(1, 2, 3));
  var Data: TBitmapData;
  IsOk(Bitmap.LockBits(MakeRect(0, 0, 20, 10), ImageLockModeRead, PixelFormat32bppARGB, Data));
  Chk.AreEqual(3, Integer(PByte(Data.Scan0)^));
  Chk.AreEqual(80, Abs(Data.Stride));
  IsOk(Bitmap.UnlockBits(Data));
end;

procedure TGdiPlusTests.Records_HaveTheSizesOfC;
begin
  Chk.AreEqual(4, SizeOf(TStatus));
  Chk.AreEqual(4, SizeOf(TUnit));
  Chk.AreEqual(1, SizeOf(TPathPointType));
  Chk.AreEqual(16, SizeOf(TGPRectF));
  Chk.AreEqual(32, SizeOf(TBitmapData));
  Chk.AreEqual(104, SizeOf(TImageCodecInfo));
  Chk.AreEqual(40, SizeOf(TEncoderParameters));
  Chk.AreEqual(24, SizeOf(TPropertyItem));
  Chk.AreEqual(22, SizeOf(TWmfPlaceableFileHeader));
  Chk.AreEqual(88, SizeOf(TENHMETAHEADER3));
  Chk.AreEqual(100, SizeOf(TColorMatrix));
  Chk.AreEqual($4008, Ord(EmfPlusRecordTypeObject));
  Chk.AreEqual($10201, Ord(WmfRecordTypeSetBkColor));
end;

procedure TGdiPlusTests.Pens_AndBrushesDraw;
begin
  var Bitmap := autofree Filled(aclWhite);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  var Pen := autofree TGPPen.Create(aclRed, 3);
  IsOk(Graphics.DrawLine(Pen, 0, 5, 19, 5));
  IsColour(aclRed, PixelOf(Bitmap, 10, 5));
  IsColour(aclRed, PixelOf(Bitmap, 10, 6));
  IsColour(aclWhite, PixelOf(Bitmap, 10, 8));

  Pen.SetDashStyle(DashStyleDash);
  Chk.AreEqual(Ord(DashStyleDash), Ord(Pen.GetDashStyle));
  IsOk(Pen.SetLineCap(LineCapRound, LineCapTriangle, DashCapRound));
  Chk.AreEqual(Ord(LineCapTriangle), Ord(Pen.GetEndCap));

  { half of the green over the white }
  var Brush := autofree TGPSolidBrush.Create(MakeColor(128, 0, 255, 0));
  IsOk(Graphics.FillRectangle(Brush, 0, 0, 4, 3));
  IsColour(MakeColor(127, 255, 127), PixelOf(Bitmap, 1, 1));

  var Gradient := autofree TGPLinearGradientBrush.Create(MakePoint(0, 0), MakePoint(20, 0), aclBlack, aclWhite);
  Graphics.FillRectangle(Gradient, 0, 0, 20, 10);
  Chk.IsTrue(GetRed(PixelOf(Bitmap, 2, 5)) < GetRed(PixelOf(Bitmap, 17, 5)));
  var First, Last: ARGB;
  IsOk(Gradient.GetLinearColors(First, Last));
  IsColour(aclWhite, Last);
end;

procedure TGdiPlusTests.Transforms_MoveWhatIsDrawn;
begin
  var Bitmap := autofree Filled(aclWhite);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  var Brush := autofree TGPSolidBrush.Create(aclBlue);
  var State := Graphics.Save;
  Graphics.TranslateTransform(10, 0);
  Graphics.ScaleTransform(2, 2);
  Graphics.FillRectangle(Brush, 0, 0, 2, 2);
  Graphics.Restore(State);
  IsColour(aclBlue, PixelOf(Bitmap, 13, 3));
  IsColour(aclWhite, PixelOf(Bitmap, 15, 3));
  IsColour(aclWhite, PixelOf(Bitmap, 2, 2));

  { a clip }
  IsOk(Graphics.SetClip(MakeRect(0, 0, 5, 5)));
  Chk.IsTrue(Graphics.IsVisible(2, 2));
  Chk.IsFalse(Graphics.IsVisible(7, 2));
  Graphics.FillRectangle(Brush, 0, 0, 20, 10);
  IsColour(aclWhite, PixelOf(Bitmap, 7, 2));

  var Matrix := autofree TGPMatrix.Create;
  Matrix.Translate(3, 4);
  Matrix.RotateAt(90, MakePoint(1.0, 2.0));
  var Point := MakePoint(5.0, 6.0);
  IsOk(Matrix.TransformPoints(PGPPointF(@Point)));
  Chk.AreEqual(0.0, Double(Point.X), 0.001);
  Chk.AreEqual(10.0, Double(Point.Y), 0.001);
end;

procedure TGdiPlusTests.ImageAttributes_ChangeColours;
begin
  var Source := autofree Filled(aclRed);
  var Target := autofree Filled(aclWhite);
  var Graphics := autofree TGPGraphics.Create(Target);
  var Attributes := autofree TGPImageAttributes.Create;
  { red becomes green }
  var Matrix := Default(TColorMatrix);
  Matrix[0, 1] := 1;
  Matrix[3, 3] := 1;
  Matrix[4, 4] := 1;
  IsOk(Attributes.SetColorMatrix(Matrix));
  IsOk(Graphics.DrawImage(Source, MakeRect(0, 0, 20, 10), 0, 0, 20, 10, UnitPixel, Attributes));
  IsColour(aclLime, PixelOf(Target, 10, 5));
end;

procedure TGdiPlusTests.Png_ComesBackAsItWas;
begin
  var Encoder: TGUID;
  Chk.IsTrue(GetEncoderClsid('image/png', Encoder) >= 0);
  Chk.AreEqual(-1, GetEncoderClsid('image/none', Encoder));
  GetEncoderClsid('image/png', Encoder);
  var Written := autofree Filled(MakeColor(100, 10, 20, 30));
  Written.SetPixel(3, 4, aclYellow);
  IsOk(Written.Save(FFolder + 'one.png', Encoder));

  var Picture := autofree TGPBitmap.Create(FFolder + 'one.png');
  IsOk(Picture.GetLastStatus);
  Chk.AreEqual(20, Integer(Picture.GetWidth));
  Chk.AreEqual(10, Integer(Picture.GetHeight));
  IsColour(aclYellow, PixelOf(Picture, 3, 4));
  Chk.AreEqual(100, Integer(GetAlpha(PixelOf(Picture, 5, 5))));
  var Kind: TGUID;
  Picture.GetRawFormat(Kind);
  Chk.IsTrue(IsEqualGUID(Kind, ImageFormatPNG));

  IsOk(Picture.RotateFlip(Rotate90FlipNone));
  Chk.AreEqual(10, Integer(Picture.GetWidth));
  IsColour(aclYellow, PixelOf(Picture, 5, 3));
end;

procedure TGdiPlusTests.Streams_HoldPictures;
begin
  var Encoder: TGUID;
  GetEncoderClsid('image/bmp', Encoder);
  var Memory := autofree TMemoryStream.Create;
  var Adapter: IStream := TStreamAdapter.Create(Memory);
  var Written := autofree Filled(aclTeal);
  IsOk(Written.Save(Adapter, Encoder));
  Chk.IsTrue(Memory.Size > 20 * 10 * 3);

  Memory.Position := 0;
  var Picture := autofree TGPBitmap.Create(Adapter);
  IsColour(aclTeal, PixelOf(Picture, 9, 9));
end;

procedure TGdiPlusTests.Tiff_HoldsPages;
begin
  var Encoder: TGUID;
  GetEncoderClsid('image/tiff', Encoder);
  var Flag := EncoderValueMultiFrame;
  var Parameters: TEncoderParameters;
  Parameters.Count := 1;
  Parameters.Parameter[0].Guid := EncoderSaveFlag;
  Parameters.Parameter[0].Type_ := EncoderParameterValueTypeLong;
  Parameters.Parameter[0].NumberOfValues := 1;
  Parameters.Parameter[0].Value := @Flag;

  var Colours: TArray<ARGB> := [aclRed, aclLime, aclBlue];
  var First := autofree Filled(Colours[0]);
  IsOk(First.Save(FFolder + 'pages.tif', Encoder, @Parameters));
  Flag := EncoderValueFrameDimensionPage;
  for var I := 1 to 2 do
  begin
    var Page := autofree Filled(Colours[I]);
    IsOk(First.SaveAdd(Page, @Parameters));
  end;
  Flag := EncoderValueFlush;
  IsOk(First.SaveAdd(@Parameters));

  var Picture := autofree TGPBitmap.Create(FFolder + 'pages.tif');
  Chk.AreEqual(3, Integer(Picture.GetFrameCount(FrameDimensionPage)));
  for var I := 2 downto 0 do
  begin
    IsOk(Picture.SelectActiveFrame(FrameDimensionPage, I));
    IsColour(Colours[I], PixelOf(Picture, 10, 5));
  end;
end;

procedure TGdiPlusTests.Text_IsMeasuredAndDrawn;
begin
  var Bitmap := autofree TGPBitmap.Create(200, 50);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  Graphics.Clear(aclWhite);
  var Font := autofree TGPFont.Create('Arial', 20, FontStyleBold, UnitPixel);
  var Short, Long: TGPRectF;
  IsOk(Graphics.MeasureString('ab', -1, Font, MakePoint(0.0, 0.0), Short));
  IsOk(Graphics.MeasureString('abab', -1, Font, MakePoint(0.0, 0.0), Long));
  Chk.IsTrue((Short.Width > 15) and (Long.Width > Short.Width + 15) and (Short.Height > 19));

  { two lines in a narrow box }
  var Fitted, LineCount: Integer;
  Graphics.MeasureString('abab abab', -1, Font, MakeRect(0.0, 0.0, Long.Width + 2, 100.0), nil, Short, @Fitted, @LineCount);
  Chk.AreEqual(2, LineCount);
  Chk.AreEqual(9, Fitted);

  var Brush := autofree TGPSolidBrush.Create(aclBlack);
  var Format := autofree TGPStringFormat.Create;
  Format.SetAlignment(StringAlignmentFar);
  IsOk(Graphics.DrawString('II', -1, Font, MakeRect(0.0, 0.0, 200.0, 50.0), Format, Brush));
  var DarkLeft := 0;
  var DarkRight := 0;
  for var I := 0 to 199 do
    if GetRed(PixelOf(Bitmap, I, 12)) < 128 then
      if I < 100 then
        Inc(DarkLeft)
      else
        Inc(DarkRight);
  Chk.AreEqual(0, DarkLeft);
  Chk.IsTrue(DarkRight > 1);

  var Family := autofree TGPFontFamily.Create;
  Chk.IsFalse(Family.IsAvailable);
  IsOk(Font.GetFamily(Family));
  var Name: string;
  IsOk(Family.GetFamilyName(Name));
  Chk.AreEqual('Arial', Name);

  { a font that is not there }
  var Other := autofree TGPFont.Create('No such font at all', 10);
  IsOk(Other.GetLastStatus);
  Chk.IsTrue(Other.IsAvailable);
end;

procedure TGdiPlusTests.Text_RangesHaveRegions;
begin
  var Bitmap := autofree TGPBitmap.Create(200, 50);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  var Font := autofree TGPFont.Create('Arial', 12);
  var Format := autofree TGPStringFormat.Create;
  var Ranges: array[0..1] of TCharacterRange;
  Ranges[0].First := 0;
  Ranges[0].Length := 3;
  Ranges[1].First := 5;
  Ranges[1].Length := 2;
  IsOk(Format.SetMeasurableCharacterRanges(2, @Ranges));
  var First := autofree TGPRegion.Create;
  var Second := autofree TGPRegion.Create;
  IsOk(Graphics.MeasureCharacterRanges('Measure me', -1, Font, MakeRect(0.0, 0.0, 200.0, 50.0), Format,
    2, [First, Second]));
  var Left, Right: TGPRectF;
  First.GetBounds(Left, Graphics);
  Second.GetBounds(Right, Graphics);
  Chk.IsTrue((Left.Width > 10) and (Right.X > Left.X + Left.Width));

  { more of them than objects given }
  Chk.AreEqual(Ord(InvalidParameter), Ord(Graphics.MeasureCharacterRanges('Measure me', -1, Font, MakeRect(0.0, 0.0, 200.0,
    50.0), Format, 2, [First])));

  var Fonts := autofree TGPInstalledFontCollection.Create;
  Chk.IsTrue(Fonts.GetFamilyCount > 5);
  var Family := autofree TGPFontFamily.Create;
  var Found: Integer;
  IsOk(Fonts.GetFamilies(1, [Family], Found));
  Chk.AreEqual(1, Found);
  Chk.IsTrue(Family.IsAvailable);
end;

procedure TGdiPlusTests.Paths_GiveTheirPoints;
begin
  var Path := autofree TGPGraphicsPath.Create;
  var Data := autofree TPathData.Create;
  IsOk(Path.GetPathData(Data));
  Chk.AreEqual(0, Data.Count);

  Path.AddRectangle(MakeRect(1, 2, 10, 20));
  Path.AddLine(30, 30, 40, 40);
  for var I := 1 to 2 do
    IsOk(Path.GetPathData(Data));
  Chk.AreEqual(6, Data.Count);
  Chk.AreEqual(1.0, Double(Data.Points^.X), 0.001);
  Chk.AreEqual(Ord(PathPointTypeStart), Integer(Data.Types^));
  Chk.IsTrue(Path.IsVisible(5, 5));
  Chk.IsFalse(Path.IsVisible(25, 5));

  var Steps := autofree TGPGraphicsPathIterator.Create(Path);
  var First, Last: Integer;
  var Closed: BOOL;
  Chk.AreEqual(4, Steps.NextSubpath(First, Last, Closed));
  Chk.IsTrue(Closed);
  var Kind: TPathPointType;
  Chk.AreEqual(4, Steps.NextPathType(Kind, First, Last));
  Chk.AreEqual(Ord(PathPointTypeLine), Ord(Kind));
end;

procedure TGdiPlusTests.PathBrush_TakesItsColours;
begin
  var Path := autofree TGPGraphicsPath.Create;
  Path.AddRectangle(MakeRect(0, 0, 20, 10));
  var Brush := autofree TGPPathGradientBrush.Create(Path);
  Brush.SetCenterColor(aclWhite);
  var Colours: array[0..3] of ARGB := (aclRed, aclLime, aclBlue, aclBlack);
  var Count := 4;
  IsOk(Brush.SetSurroundColors(@Colours, Count));

  { a buffer that is too small stays as it is }
  var Found: array[0..3] of ARGB;
  FillChar(Found, SizeOf(Found), 0);
  Count := 1;
  Chk.AreEqual(Ord(InsufficientBuffer), Ord(Brush.GetSurroundColors(@Found, Count)));
  IsColour(0, Found[0]);
  Count := 4;
  IsOk(Brush.GetSurroundColors(@Found, Count));
  IsColour(aclBlue, Found[2]);
  Count := 5;
  Chk.AreEqual(Ord(InvalidParameter), Ord(Brush.SetSurroundColors(@Colours, Count)));

  var Bitmap := autofree Filled(aclTransparent);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  Graphics.FillPath(Brush, Path);
  Chk.IsTrue(GetGreen(PixelOf(Bitmap, 10, 5)) > 200);
end;

procedure TGdiPlusTests.LastStatus_IsToldOnce;
begin
  var Bitmap := autofree Filled(aclWhite);
  Chk.AreEqual(Ord(InvalidParameter), Ord(Bitmap.SetPixel(100, 100, aclRed)));
  IsOk(Bitmap.SetPixel(1, 1, aclRed));
  Chk.AreEqual(Ord(InvalidParameter), Ord(Bitmap.GetLastStatus));
  IsOk(Bitmap.GetLastStatus);

  var Missing := autofree TGPBitmap.Create(FFolder + 'missing.png');
  Chk.AreEqual(Ord(InvalidParameter), Ord(Missing.GetLastStatus));
  Chk.AreEqual(0, Integer(Missing.GetWidth));
end;

procedure TGdiPlusTests.Nil_IsAnInvalidParameter;
begin
  var Bitmap := autofree Filled(aclWhite);
  var Graphics := autofree TGPGraphics.Create(Bitmap);
  var Picture: TGPImage := nil;
  Chk.AreEqual(Ord(InvalidParameter), Ord(Graphics.DrawImage(Picture, 1, 1)));
  Chk.AreEqual(Ord(InvalidParameter), Ord(Graphics.DrawString('a', -1, nil, MakePoint(1.0, 1.0), nil, nil)));
  Chk.AreEqual(Ord(InvalidParameter), Ord(Graphics.DrawLine(nil, 1, 1, 2, 2)));
  var None := autofree TGPGraphics.Create(Picture);
  Chk.AreEqual(Ord(InvalidParameter), Ord(None.GetLastStatus));
end;

procedure TGdiPlusTests.Clones_AreOfTheSameClass;
begin
  var Pen := autofree TGPPen.Create(aclRed, 2);
  var Copy := autofree Pen.Clone;
  Pen.SetWidth(5);
  Chk.AreEqual(2.0, Double(Copy.GetWidth), 0.001);
  var Fill := autofree Pen.GetBrush;
  Chk.IsTrue(Fill is TGPSolidBrush);

  var Hatch := autofree TGPHatchBrush.Create(HatchStyleCross, aclRed, aclBlue);
  var Same := autofree Hatch.Clone;
  Chk.IsTrue(Same is TGPHatchBrush);
  Chk.AreEqual(Ord(HatchStyleCross), Ord(TGPHatchBrush(Same).GetHatchStyle));

  var Bitmap := autofree Filled(aclNavy);
  var Part := autofree Bitmap.Clone(MakeRect(2, 2, 5, 5), PixelFormat24bppRGB);
  Chk.AreEqual(5, Integer(Part.GetWidth));
  IsColour(aclNavy, PixelOf(Part, 1, 1));
  Chk.IsNull(Bitmap.Clone(MakeRect(15, 2, 50, 5), PixelFormat24bppRGB));

  Chk.IsTrue(TGPStringFormat.GenericDefault = TGPStringFormat.GenericDefault);
  IsOk(TGPFontFamily.GenericMonospace.GetLastStatus);

  var Cap := autofree TGPAdjustableArrowCap.Create(4, 5);
  Pen.SetCustomEndCap(Cap);
  var Got := autofree TGPCustomLineCap.Create(nil, nil);
  IsOk(Pen.GetCustomEndCap(Got));
end;

procedure TGdiPlusTests.Metafiles_ArePlayed;
begin
  var Screen := CreateCompatibleDC(0);
  try
    begin
      var Metafile := autofree TGPMetafile.Create(FFolder + 'one.emf', Screen);
      var Graphics := autofree TGPGraphics.Create(Metafile);
      var Brush := autofree TGPSolidBrush.Create(aclRed);
      IsOk(Graphics.FillRectangle(Brush, 10, 10, 30, 20));
    end;

    var Metafile := autofree TGPMetafile.Create(FFolder + 'one.emf');
    var Header := autofree TMetafileHeader.Create;
    IsOk(Metafile.GetMetafileHeader(Header));
    Chk.AreEqual(Ord(MetafileTypeEmfPlusDual), Ord(Header.GetType));
    Chk.AreEqual(Header.Width, Integer(Metafile.GetWidth));
    Chk.IsTrue(Header.GetEmfHeader <> nil);
    IsColour(ENHMETA_SIGNATURE, Header.GetEmfHeader.dSignature);
    Chk.IsTrue(Header.GetWmfHeader = nil);

    var Bitmap := autofree Filled(aclWhite);
    var Graphics := autofree TGPGraphics.Create(Bitmap);
    IsOk(Graphics.DrawImage(Metafile, MakeRect(0, 0, 20, 10)));
    IsColour(aclRed, PixelOf(Bitmap, 10, 5));

    { a handle alone: a metafile is read, a device context recorded for }
    var Recording := CreateEnhMetaFile(Screen, nil, nil, nil);
    Rectangle(Recording, 1, 1, 20, 20);
    var Recorded := CloseEnhMetaFile(Recording);
    begin
      var ReadBack := autofree TGPMetafile.Create(Recorded);
      IsOk(ReadBack.GetLastStatus);
      Chk.IsTrue(ReadBack.GetWidth > 10);
      IsOk(ReadBack.GetMetafileHeader(Header));
      Chk.AreEqual(Ord(MetafileTypeEmf), Ord(Header.GetType));
    end;

    Chk.IsTrue(DeleteEnhMetaFile(Recorded), 'the metafile stays with the caller');
    var Recorder := autofree TGPMetafile.Create(Screen);
    IsOk(Recorder.GetLastStatus);
    var RecorderGraphics := autofree TGPGraphics.Create(Recorder);
    IsOk(RecorderGraphics.Clear(aclRed));
  finally
    DeleteDC(Screen);
  end;
end;

procedure TGdiPlusTests.FlatFunctions_Draw;
begin
  var Screen := CreateCompatibleDC(0);
  var Surface := CreateBitmap(40, 40, 1, 32, nil);
  var Before := SelectObject(Screen, Surface);
  try
    PatBlt(Screen, 0, 0, 40, 40, WHITENESS);
    var Graphics: GpGraphics;
    var Pen: GpPen;
    IsOk(GdipCreateFromHDC(Screen, Graphics));
    IsOk(GdipSetSmoothingMode(Graphics, SmoothingModeNone));
    IsOk(GdipCreatePen1(MakeColor(255, 0, 0), 1, UnitWorld, Pen));
    IsOk(GdipSetPenWidth(Pen, 5));
    IsOk(GdipSetPenDashStyle(Pen, DashStyleSolid));
    IsOk(GdipSetPenStartCap(Pen, LineCapRound));
    IsOk(GdipSetPenEndCap(Pen, LineCapTriangle));
    IsOk(GdipDrawLine(Graphics, Pen, 5, 5, 35, 5));
    IsOk(GdipDrawEllipse(Graphics, Pen, 5, 15, 20, 20));
    var Box := MakeRect(30.0, 20.0, 5.0, 5.0);
    IsOk(GdipDrawRectangles(Graphics, Pen, @Box, 1));
    GdipDeletePen(Pen);
    GdipDeleteGraphics(Graphics);
    IsColour(RGB(255, 0, 0), GetPixel(Screen, 20, 5));
    IsColour(RGB(255, 0, 0), GetPixel(Screen, 5, 25));
    IsColour(RGB(255, 255, 255), GetPixel(Screen, 15, 25));
  finally
    SelectObject(Screen, Before);
    DeleteObject(Surface);
    DeleteDC(Screen);
  end;
end;

procedure TGdiPlusTests.Helpers_NameThings;
begin
  Chk.AreEqual('InvalidParameter', GetStatus(InvalidParameter));
  Chk.AreEqual('PixelFormat24bppRGB', PixelFormatString(PixelFormat24bppRGB));
  Chk.AreEqual('<UnKnown>', PixelFormatString(123));
  Chk.AreEqual('PropertyTagDateTime', GetMetaDataIDString(PropertyTagDateTime));
  Chk.AreEqual('PropertyTagTypeASCII', ValueTypeFromULONG(PropertyTagTypeASCII));
  Chk.AreEqual(24, Integer(GetPixelFormatSize(PixelFormat24bppRGB)));
  Chk.IsTrue(IsAlphaPixelFormat(PixelFormat32bppPARGB));
end;

procedure TGdiPlusTests.HighContrast_FlagsAreInWindows;
begin
  var Contrast := Default(THighContrast);
  Contrast.cbSize := SizeOf(Contrast);
  Chk.IsTrue(SystemParametersInfo(SPI_GETHIGHCONTRAST, SizeOf(Contrast), @Contrast, 0));
  Chk.IsTrue(Contrast.dwFlags and HCF_AVAILABLE <> 0);
  Chk.AreEqual(127, HCF_HIGHCONTRASTON or HCF_AVAILABLE or HCF_HOTKEYACTIVE or HCF_CONFIRMHOTKEY or HCF_HOTKEYSOUND or
    HCF_INDICATOR or HCF_HOTKEYAVAILABLE);
end;

initialization
  RegisterTest(TGdiPlusTests);

end.
