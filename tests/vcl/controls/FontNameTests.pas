{ A font by the name GDI has for it: "Arial Black" is the family Arial to DirectWrite, and was drawn in another font,
  thin (2026-12-26). The widths wanted are GDI's own. And how bold bold is, for what draws documents. }
unit FontNameTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Winapi.D2D1,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Base.Graphics,
  Vcl.Styles,
  Vcl.Printers,
  Vcl.PrintPdf;
{$ENDREGION}

type
  TFontNameTests = class(TTestCase)
  published
    procedure NamedWeight_IsThatFont;
    procedure NamedWeight_InALayoutToo;
    procedure NamedWeight_InAStyleSheet;
    procedure NamedWeight_BoldDoesNotThinIt;
    procedure LightName_BoldIsBolder;
    procedure FamilyNames_AreWhatTheyWere;
    procedure MissingName_IsNotInstalled;
    procedure BoldWeight_SixHundredUnlessChosen;
    procedure BoldWeight_InAPdf;
  end;

implementation

const
  Sample = 'Hamburg 0123';

{ 0: not installed }
function GdiWidth(const AFamily: string; ABold: Boolean): Integer;
begin
  Result := 0;
  var Surface := CreateCompatibleDC(0);
  var Font := CreateFont(-96, 0, 0, 0, if ABold then FW_BOLD else FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, 0, 0,
    PChar(AFamily));
  var Before := SelectObject(Surface, Font);
  try
    var Chosen: array[0..63] of Char;
    FillChar(Chosen, SizeOf(Chosen), 0);
    GetTextFace(Surface, 64, @Chosen[0]);
    var Extent: TSize;
    if SameText(PChar(@Chosen[0]), AFamily) and GetTextExtentPoint32(Surface, PChar(Sample), Length(Sample), Extent) then
      Result := Extent.cx;
  finally
    SelectObject(Surface, Before);
    DeleteObject(Font);
    DeleteDC(Surface);
  end;
end;

function CanvasWidth(const AFamily: string; ABold: Boolean = False; ABoldWeight: Integer = 0): Single;
begin
  var Canvas := TD2DBitmapCanvas.Create(8, 8);
  try
    if ABoldWeight > 0 then
      Canvas.BoldWeight := ABoldWeight;
    Canvas.SetFont(AFamily, 72, ABold);
    Result := Canvas.MeasureText(Sample).cx;
  finally
    Canvas.Free;
  end;
end;

function LayoutWidth(const AFamily: string; AWeight: Integer): Single;
begin
  var Layout := TD2DTextLayout.Create(Sample, AFamily, 72, AWeight, False);
  try
    Result := Layout.Size.cx;
  finally
    Layout.Free;
  end;
end;

procedure TFontNameTests.NamedWeight_IsThatFont;
begin
  var Compared := 0;
  for var Name in ['Arial Black', 'arial black', 'Arial Narrow', 'Segoe UI Black', 'Segoe UI Light', 'Segoe UI Semibold',
    '맑은 고딕 Semilight', 'Malgun Gothic Semilight', '나눔고딕 ExtraBold', '나눔고딕'] do
  begin
    var Wanted := GdiWidth(Name, False);
    if Wanted = 0 then
      Continue;
    Inc(Compared);
    Chk.AreEqual(Wanted, CanvasWidth(Name), Wanted * 0.015, Name);
  end;
  Chk.IsTrue(Compared >= 4, 'the fonts of Windows itself');
end;

procedure TFontNameTests.NamedWeight_InALayoutToo;
begin
  Chk.AreEqual(CanvasWidth('Arial Black'), LayoutWidth('Arial Black', 400), 0.5, 'a layout of its own');
  var Layout := TD2DTextLayout.Create(Sample, 'Arial', 72, 400, False);
  try
    Layout.SetRunFont(0, Length(Sample), 'Arial Black', 72, 400, False);
    Chk.AreEqual(CanvasWidth('Arial Black'), Layout.Size.cx, 0.5, 'a run');
  finally
    Layout.Free;
  end;
end;

procedure TFontNameTests.NamedWeight_InAStyleSheet;
begin
  var Style := Default(TStyle);
  Style.FontFamily := 'No Such Font 1234, Arial Black, Arial';
  Style.FontSize := 96;
  var Canvas := Vcl.Base.Graphics.TCanvas.Create;
  try
    Chk.AreEqual(CanvasWidth('Arial Black'), Canvas.TextWidth(Sample, Style), 1.5, 'the first that is installed');
  finally
    Canvas.Free;
  end;
end;

procedure TFontNameTests.NamedWeight_BoldDoesNotThinIt;
begin
  Chk.AreEqual(CanvasWidth('Arial Black'), CanvasWidth('Arial Black', True), 0.01, 'bold on black');
  Chk.IsTrue(CanvasWidth('Arial Black') > CanvasWidth('Arial', True), 'wider than Arial Bold');
  Chk.AreEqual(900, Ord(ChooseFace('Arial Black', 700, False).Weight), 'its own weight');
end;

procedure TFontNameTests.LightName_BoldIsBolder;
begin
  Chk.AreEqual(300, Ord(ChooseFace('Segoe UI Light', 400, False).Weight), 'light');
  Chk.AreEqual(700, Ord(ChooseFace('Segoe UI Light', 700, False).Weight), 'bold');
end;

procedure TFontNameTests.FamilyNames_AreWhatTheyWere;
begin
  for var Name in ['맑은 고딕', 'Malgun Gothic', 'Segoe UI', 'Arial', '굴림', 'Consolas'] do
  begin
    var Face := ChooseFace(Name, 400, False);
    Chk.AreEqual(Name, Face.Family);
    Chk.AreEqual(400, Ord(Face.Weight), Name);
    Chk.IsTrue(Face.Installed, Name);
    Chk.IsTrue(ChooseFace(Name, 600, True).Style = DWRITE_FONT_STYLE_ITALIC, Name);
  end;
end;

procedure TFontNameTests.MissingName_IsNotInstalled;
begin
  for var Name in ['No Such Font 1234', '', 'MS Shell Dlg', 'A name longer than GDI has room for, by far'] do
  begin
    var Face := ChooseFace(Name, 400, False);
    Chk.IsFalse(Face.Installed, Name);
    Chk.AreEqual(Name, Face.Family);
    Chk.AreEqual(400, Ord(Face.Weight), Name);
  end;
end;

{ Segoe UI has a Semibold of its own }
procedure TFontNameTests.BoldWeight_SixHundredUnlessChosen;
begin
  Chk.AreEqual(LayoutWidth('Segoe UI', 600), CanvasWidth('Segoe UI', True), 0.5, 'as before');
  Chk.AreEqual(LayoutWidth('Segoe UI', 700), CanvasWidth('Segoe UI', True, 700), 0.5, 'chosen');
  Chk.IsTrue(CanvasWidth('Segoe UI', True, 700) > CanvasWidth('Segoe UI', True) + 1, 'they differ');

  var Canvas := TD2DBitmapCanvas.Create(8, 8);
  try
    Canvas.SetFont('Segoe UI', 72, True);
    var Before := Canvas.MeasureText(Sample).cx;
    var Width := Canvas.TextWidth(Sample);
    Canvas.BoldWeight := 700;
    Chk.IsTrue(Canvas.MeasureText(Sample).cx > Before + 1, 'after the font was set');
    Chk.IsTrue(Canvas.TextWidth(Sample) > Width, 'the kept widths are apart');
    Canvas.BoldWeight := 600;
    Chk.AreEqual(Before, Canvas.MeasureText(Sample).cx, 0.01, 'back');
  finally
    Canvas.Free;
  end;
end;

type
  TBoldPage = class(TInterfacedObject, IPrintable)
    Weight: Integer;
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

function TBoldPage.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TBoldPage.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  if Weight > 0 then
    ACanvas.BoldWeight := Weight;
  ACanvas.SetFont('Segoe UI', 20, True);
  ACanvas.TextOut(100, 100, Sample);
  ACanvas.SetFont('Arial Black', 20, False);
  ACanvas.TextOut(100, 200, Sample);
end;

procedure TFontNameTests.BoldWeight_InAPdf;
begin
  for var Weight in [0, 700] do
  begin
    var Page := TBoldPage.Create;
    Page.Weight := Weight;
    var Document: IPrintable := Page;
    var Written := TBytesStream.Create;
    try
      TPrintPdf.SaveToStream(Document, Written, TPrintOptions.Default, TPrintPdfSettings.Default);
      var Latin: AnsiString;
      SetString(Latin, PAnsiChar(Written.Bytes), Written.Size);
      Chk.AreEqual(Weight = 0, Pos(AnsiString('SegoeUI-Semibold'), Latin) > 0, 'Semibold unless 700 is chosen');
      Chk.AreEqual(Weight = 700, Pos(AnsiString('SegoeUI-Bold'), Latin) > 0, 'Bold when it is');
      Chk.IsTrue(Pos(AnsiString('Arial-Black'), Latin) > 0, 'the font by its GDI name');
    finally
      Written.Free;
    end;
  end;
end;

initialization
  RegisterTest(TFontNameTests);

end.
