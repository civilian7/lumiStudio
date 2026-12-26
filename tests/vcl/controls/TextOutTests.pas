{ TextOut puts the baseline Ascent below the place given, as GDI's does: the room a font wants between lines is not put
  above the only one (2026-12-26: a form's text in NanumGothic lost its feet in boxes as high as TextExtent said). }
unit TextOutTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Svg;
{$ENDREGION}

type
  TPainting = reference to procedure(ACanvas: TD2DBitmapCanvas);

  TTextOutTests = class(TTestCase)
  private
    function Painted(const APainting: TPainting): TBitmap;
    { the lowest dark row between two columns, plus one: where letters without a foot stand }
    function Foot(APicture: TBitmap; ALeft, ARight: Integer): Integer;
    { how low AText's first letter stands when it is written at 20 }
    function FootOf(const AFont: string; ASize: Integer; const AText: string; ABold: Boolean = False): Integer;
  published
    procedure Baseline_IsAscentBelow;
    procedure Baseline_StaysWithOtherFontsInTheLine;
    procedure Text_FitsTheExtent;
    procedure Underline_RunsUnderTheLetters;
    procedure NoGap_IsWhatDrawTextDraws;
    procedure MissingFont_IsMeasuredAsDrawn;
    procedure Svg_SameBaseline;
  end;

implementation

const
  { with a gap: NanumGothic a third of the size, HYGothic-Extra, Gulim, Batang a seventh, Arial a thirtieth. Those not
    installed are drawn in another font, and the rule is the same. }
  GapFonts: array[0..6] of string = ('나눔고딕', 'NanumGothic', 'HY견고딕', '굴림', '바탕', 'Arial', 'Times New Roman');
  PlainFonts: array[0..4] of string = ('맑은 고딕', 'Segoe UI', 'Consolas', 'Tahoma', 'D2Coding');

function TTextOutTests.Painted(const APainting: TPainting): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(400, 120);
  var Surface := TD2DBitmapCanvas.Create(400, 120);
  try
    Chk.IsTrue(Surface.BeginDraw, 'drawing');
    Surface.Clear(clWhite);
    APainting(Surface);
    Surface.EndDraw;
    Surface.BlitToDC(Result.Canvas.Handle);
  finally
    Surface.Free;
  end;
end;

function TTextOutTests.Foot(APicture: TBitmap; ALeft, ARight: Integer): Integer;
begin
  Result := -1;
  for var Y := 0 to APicture.Height - 1 do
    for var X := ALeft to ARight - 1 do
      if GetGValue(ColorToRGB(APicture.Canvas.Pixels[X, Y])) < 110 then
        Result := Y + 1;
end;

function TTextOutTests.FootOf(const AFont: string; ASize: Integer; const AText: string; ABold: Boolean): Integer;
begin
  var Width := 0;
  var Picture := Painted(
    procedure(ACanvas: TD2DBitmapCanvas)
    begin
      ACanvas.SetFont(AFont, ASize, ABold);
      ACanvas.Font.Color := clBlack;
      Width := ACanvas.TextWidth(AText[1]);
      ACanvas.TextOut(10, 20, AText);
    end);
  try
    Result := Foot(Picture, 10, 10 + Width);
  finally
    Picture.Free;
  end;
end;

function AscentOf(const AFont: string; ASize: Integer; ABold: Boolean = False): Single;
begin
  var Canvas := TD2DBitmapCanvas.Create(8, 8);
  try
    Canvas.SetFont(AFont, ASize, ABold);
    Result := Canvas.GetFontMetrics.Ascent;
  finally
    Canvas.Free;
  end;
end;

procedure TTextOutTests.Baseline_IsAscentBelow;
begin
  for var Name in GapFonts do
    for var Size in [10, 20, 36] do
      for var Bold := False to True do
        Chk.AreEqual(20 + AscentOf(Name, Size, Bold), FootOf(Name, Size, 'H', Bold), 1.5, Format('%s %d', [Name, Size]));
  for var Name in PlainFonts do
    Chk.AreEqual(20 + AscentOf(Name, 20), FootOf(Name, 20, 'H'), 1.0, Name);
end;

{ Hangul in a font without it, a picture letter: the line grows, the letters stay }
procedure TTextOutTests.Baseline_StaysWithOtherFontsInTheLine;
begin
  for var Name in GapFonts do
  begin
    var Alone := FootOf(Name, 20, 'H');
    Chk.AreEqual(Alone, FootOf(Name, 20, 'H 한글'), Name + ' with Hangul');
    Chk.AreEqual(Alone, FootOf(Name, 20, 'H 漢字かな'), Name + ' with Han');
    Chk.AreEqual(Alone, FootOf(Name, 20, 'H '#$D83D#$DE00), Name + ' with an emoji');
  end;
end;

procedure TTextOutTests.Text_FitsTheExtent;
begin
  for var Name in GapFonts do
  begin
    var Height := 0;
    var Picture := Painted(
      procedure(ACanvas: TD2DBitmapCanvas)
      begin
        ACanvas.SetFont(Name, 20, False);
        Height := ACanvas.TextExtent('처무의').cy;
        ACanvas.TextOut(10, 20, '처무의');
      end);
    try
      Chk.IsTrue(Foot(Picture, 0, 400) <= 20 + Height + 1, Format('%s: %d below 20 + %d', [Name, Foot(Picture, 0, 400), Height]));
    finally
      Picture.Free;
    end;
  end;
end;

procedure TTextOutTests.Underline_RunsUnderTheLetters;
begin
  for var Name in ['굴림', 'Arial', '나눔고딕'] do
  begin
    var Under := 0.0;
    var Picture := Painted(
      procedure(ACanvas: TD2DBitmapCanvas)
      begin
        ACanvas.SetFont(Name, 30, False);
        ACanvas.Font.Style := [fsUnderline];
        Under := ACanvas.GetFontMetrics.Ascent + ACanvas.GetFontMetrics.UnderlinePosition;
        ACanvas.TextOut(10, 20, 'HHHH');
      end);
    try
      Chk.IsTrue(Foot(Picture, 10, 60) >= Floor(20 + Under), Name + ': the line is drawn');
      Chk.IsTrue(FootOf(Name, 30, 'H') <= 20 + Round(Under) + 1, Name + ': below the letters, not through them');
    finally
      Picture.Free;
    end;
  end;
end;

procedure TTextOutTests.NoGap_IsWhatDrawTextDraws;
begin
  for var Name in PlainFonts do
    for var Size in [9, 10, 20] do
    begin
      var Written := Painted(
        procedure(ACanvas: TD2DBitmapCanvas)
        begin
          ACanvas.SetFont(Name, Size, False);
          ACanvas.TextOut(10, 20, 'Hamburg 123');
        end);
      var Drawn := Painted(
        procedure(ACanvas: TD2DBitmapCanvas)
        begin
          ACanvas.SetFont(Name, Size, False);
          ACanvas.DrawText('Hamburg 123', 10, 20, clBlack);
        end);
      try
        for var Y := 0 to Written.Height - 1 do
          Chk.IsTrue(CompareMem(Written.ScanLine[Y], Drawn.ScanLine[Y], Written.Width * 4), Format('%s %d, line %d', [Name, Size, Y]));
      finally
        Drawn.Free;
        Written.Free;
      end;
    end;
end;

procedure TTextOutTests.MissingFont_IsMeasuredAsDrawn;
begin
  var Canvas := TD2DBitmapCanvas.Create(8, 8);
  try
    Canvas.SetFont('No Such Font 1234', 20, False);
    var Height, Baseline: Single;
    Canvas.MeasureTextLine(Height, Baseline);
    Chk.AreEqual(Baseline, Canvas.GetFontMetrics.Ascent + Canvas.GetFontMetrics.LineGap, 0.05, 'the baseline');
    Chk.AreEqual(Height, Canvas.GetFontMetrics.LineHeight, 0.05, 'the line');
  finally
    Canvas.Free;
  end;
end;

procedure TTextOutTests.Svg_SameBaseline;
begin
  var Screen := AscentOf('굴림', 20);
  var Svg := TSvgCanvas.Create(400, 120);
  try
    Svg.SetFont('굴림', 20, False);
    Chk.AreEqual(Screen, Svg.GetFontMetrics.Ascent, 0.05, 'the same ascent');
    Chk.IsTrue(Svg.LeadingAbove('H') > 1, 'the gap is taken off');
  finally
    Svg.Free;
  end;
end;

initialization
  RegisterTest(TTextOutTests);

end.
