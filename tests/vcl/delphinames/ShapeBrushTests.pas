/// <summary>TShape's Brush and Pen are its FillColor, LineColor ..., and a form may name a color, a cursor or a character set.</summary>
unit ShapeBrushTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Shape,
  Vcl.Labels;
{$ENDREGION}

type
  { a form of its own: nothing is registered for it }
  TShapeForm = class(TForm)
  published
    Mark: TShape;
    Said: TLabel;
  end;

  TGlow = class(TComponent)
  private
    FColor: TAlphaColor;
  published
    property Color: TAlphaColor read FColor write FColor default 0;
  end;

  TGlowForm = class(TForm)
  published
    Glow: TGlow;
  end;

  TShapeBrushTests = class(TTestCase)
  private
    FForm: TShapeForm;
    FShape: TShape;
    { the shape as it is painted, 80 x 80 }
    function Shot: TBitmap;
    { how many of its points have AColor }
    function PointsOf(AColor: TColor): Integer;
    { a form file with ALines in Mark: what is wrong with it }
    function Wrong(const ALines: string): string;
    { the same, read, and written again }
    function ReadAndSaved(const ALines: string; const ALabelLines: string = ''): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Brush_IsTheFillColor;
    procedure Pen_IsTheLine;
    procedure HiddenLine_KeepsItsStyle;
    procedure Clear_FillsNothing;
    procedure Hatch_IsDrawn;
    procedure Bitmap_IsDrawn;
    procedure Dashes_OnEveryShape;
    procedure Form_HasOneOfTheNames;
    procedure Form_ReadsDelphisNames;
    procedure Form_ColorNames;
    procedure Form_CursorAndCharset;
    procedure Form_WrongName_IsTold;
    procedure Stream_ColorNames;
    procedure ColorNames_WebAndSystem;
    procedure AlphaColorNames;
  end;

implementation

procedure TShapeBrushTests.SetUp;
begin
  FForm := TShapeForm.CreateNew(nil);
  FForm.Color := clWhite;
  FShape := TShape.Create(FForm);
  FShape.Parent := FForm;
  FShape.SetBounds(0, 0, 80, 80);
end;

procedure TShapeBrushTests.TearDown;
begin
  FreeAndNil(FForm);
end;

function TShapeBrushTests.Shot: TBitmap;
begin
  FForm.HandleNeeded;
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(80, 80);
  FShape.PaintTo(Result.Canvas, 0, 0);
end;

function TShapeBrushTests.PointsOf(AColor: TColor): Integer;
begin
  Result := 0;
  var Picture := autofree Shot;
  for var Y := 0 to 79 do
    for var X := 0 to 79 do
      if Picture.Canvas.Pixels[X, Y] = AColor then
        Inc(Result);
end;

procedure TShapeBrushTests.Brush_IsTheFillColor;
begin
  AssertEquals('not set', Integer(clDefault), Integer(FShape.Brush.Color));
  FShape.Brush.Color := clRed;
  AssertEquals('FillColor follows', Integer(clRed), Integer(FShape.FillColor));
  AssertTrue('red', PointsOf(clRed) > 5000);
  FShape.FillColor := clLime;
  AssertEquals('Brush follows', Integer(clLime), Integer(FShape.Brush.Color));
  FShape.FillColor := clNone;
  AssertTrue('clNone is bsClear', FShape.Brush.Style = bsClear);
  FShape.Brush.Color := clRed;
  AssertEquals('a color fills again', Integer(clRed), Integer(FShape.FillColor));
end;

procedure TShapeBrushTests.Pen_IsTheLine;
begin
  FShape.Pen.Width := 2;
  FShape.Pen.Color := clBlue;
  FShape.Pen.Style := psDash;
  AssertEquals(2, FShape.LineWidth);
  AssertEquals(Integer(clBlue), Integer(FShape.LineColor));
  AssertTrue('dash', FShape.LineStyle = slsDash);
  FShape.LineWidth := 5;
  FShape.LineStyle := slsDashDotDot;
  FShape.LineColor := clRed;
  AssertEquals(5, FShape.Pen.Width);
  AssertEquals(Integer(clRed), Integer(FShape.Pen.Color));
  AssertTrue('dash dot dot', FShape.Pen.Style = psDashDotDot);
end;

procedure TShapeBrushTests.HiddenLine_KeepsItsStyle;
begin
  FShape.Pen.Style := psDot;
  FShape.Pen.Color := clRed;
  FShape.Pen.Style := psClear;
  AssertEquals('no line', Integer(clNone), Integer(FShape.LineColor));
  AssertEquals('nothing drawn', 0, PointsOf(clRed));
  FShape.Pen.Color := clBlue;
  AssertTrue('a color of the pen leaves it clear, as in Delphi', FShape.Pen.Style = psClear);
  FShape.LineColor := clRed;
  AssertTrue('LineColor shows it again', FShape.Pen.Style = psDot);
end;

procedure TShapeBrushTests.Clear_FillsNothing;
begin
  FShape.Pen.Style := psClear;
  FShape.Brush.Color := clRed;
  FShape.Brush.Style := bsClear;
  AssertEquals('the form is seen', 6400, PointsOf(clWhite));
end;

procedure TShapeBrushTests.Hatch_IsDrawn;
begin
  FShape.Pen.Style := psClear;
  FShape.Brush.Color := clRed;
  for var Style := bsHorizontal to bsDiagCross do
    for var Kind := Low(TShapeKind) to High(TShapeKind) do
    begin
      FShape.Shape := Kind;
      FShape.Brush.Style := Style;
      var Picture := Shot;
      try
        var Red := 0;
        for var Y := 0 to 79 do
          for var X := 0 to 79 do
            if Picture.Canvas.Pixels[X, Y] <> clWhite then
              Inc(Red);
        AssertTrue(Format('style %d of shape %d: %d', [Ord(Style), Ord(Kind), Red]), (Red > 100) and (Red < 4500));
      finally
        Picture.Free;
      end;
    end;
end;

procedure TShapeBrushTests.Bitmap_IsDrawn;
begin
  var Pattern := autofree TBitmap.Create;
  Pattern.SetSize(8, 8);
  Pattern.Canvas.Brush.Color := clLime;
  Pattern.Canvas.FillRect(Rect(0, 0, 8, 8));
  FShape.Pen.Style := psClear;
  FShape.Brush.Bitmap := Pattern;
  AssertTrue('tiled', PointsOf(clLime) > 6000);
  FShape.Shape := sckCircle;
  var Circle := autofree Shot;
  AssertEquals('inside the circle', Integer(clWhite), Integer(Circle.Canvas.Pixels[1, 1]));
  FShape.Brush.Color := clRed;
  AssertEquals('a color ends it', 0, PointsOf(clLime));
end;

procedure TShapeBrushTests.Dashes_OnEveryShape;
begin
  FShape.Brush.Style := bsClear;
  FShape.Pen.Color := clRed;
  FShape.Pen.Width := 3;
  for var Kind := Low(TShapeKind) to High(TShapeKind) do
  begin
    FShape.Shape := Kind;
    FShape.Pen.Style := psSolid;
    var Whole := PointsOf(clRed);
    FShape.Pen.Style := psDash;
    var Dashed := PointsOf(clRed);
    AssertTrue(Format('shape %d: %d of %d', [Ord(Kind), Dashed, Whole]), (Dashed > Whole div 4) and (Dashed < Whole * 9 div 10));
  end;
end;

function FormText(const ALines, ALabelLines: string): string;
begin
  Result := 'format 1' + #10 + 'form Host: TShapeForm {' + #10 + '  Mark: TShape {' + #10 + ALines + #10 + '  }' + #10 +
    '  Said: TLabel {' + #10 + ALabelLines + #10 + '  }' + #10 + '}';
end;

function TShapeBrushTests.Wrong(const ALines: string): string;
begin
  Result := '';
  for var Diagnostic in CheckFormText(TShapeForm, FormText(ALines, ''), 'shape.form') do
    Result := Result + Diagnostic.ToText + ';';
end;

function TShapeBrushTests.ReadAndSaved(const ALines: string; const ALabelLines: string): string;
begin
  FForm.Free;
  FForm := TShapeForm.CreateNew(nil);
  LoadFormText(FForm, FormText(ALines, ALabelLines), 'shape.form');
  FShape := FForm.FindComponent('Mark') as TShape;
  Result := SaveFormFile(FForm);
end;

procedure TShapeBrushTests.Form_HasOneOfTheNames;
begin
  FShape.Name := 'Mark';
  FShape.Brush.Color := clRed;
  FShape.Brush.Style := bsCross;
  FShape.Pen.Color := clBlue;
  FShape.Pen.Width := 2;
  FShape.Pen.Style := psDot;
  var Saved := SaveFormFile(FForm);
  Chk.IsTrue(Saved.Contains('FillColor = 255') and Saved.Contains('FillStyle = bsCross') and Saved.Contains('LineColor = 16711680') and
    Saved.Contains('LineWidth = 2') and Saved.Contains('LineStyle = slsDot'), Saved);
  Chk.IsFalse(Saved.Contains('Brush') or Saved.Contains('Pen'), Saved);

  Saved := ReadAndSaved('FillColor = 255' + #10 + 'FillStyle = bsCross' + #10 + 'LineColor = 536870911' + #10 + 'LineStyle = slsDot');
  AssertTrue('the hatch', (FShape.Brush.Style = bsCross) and (FShape.Brush.Color = clRed));
  AssertTrue('a hidden line stays hidden', FShape.Pen.Style = psClear);
  Chk.IsTrue(Saved.Contains('LineColor = 536870911') and Saved.Contains('LineStyle = slsDot'), Saved);

  Saved := ReadAndSaved('FillColor = 536870911');
  AssertTrue('no fill', FShape.Brush.Style = bsClear);
  Chk.IsTrue(Saved.Contains('FillColor = 536870911') and not Saved.Contains('FillStyle'), Saved);
end;

procedure TShapeBrushTests.Form_ReadsDelphisNames;
begin
  var Saved := ReadAndSaved('Brush.Color = clRed' + #10 + 'Brush.Style = bsClear' + #10 + 'Pen.Width = 4');
  AssertTrue('stays clear', FShape.Brush.Style = bsClear);
  AssertEquals(4, FShape.LineWidth);
  Chk.IsFalse(Saved.Contains('Brush') or Saved.Contains('Pen'), Saved);
end;

procedure TShapeBrushTests.Form_ColorNames;
begin
  var Saved := ReadAndSaved('FillColor = clWebOrange' + #10 + 'LineColor = clBtnFace');
  AssertEquals(Integer($00A5FF), Integer(FShape.FillColor));
  AssertEquals(Integer(clBtnFace), Integer(FShape.LineColor));
  Chk.IsTrue(Saved.Contains('FillColor = 42495'), 'saved as a number: ' + Saved);
  AssertEquals('', Wrong('FillColor = clRed'));
end;

procedure TShapeBrushTests.Form_CursorAndCharset;
begin
  ReadAndSaved('', 'Cursor = crHourGlass' + #10 + 'Font.Charset = HANGEUL_CHARSET');
  var Labelled := FForm.FindComponent('Said') as TLabel;
  AssertEquals(crHourGlass, Labelled.Cursor);
  AssertEquals(129, Labelled.Font.Charset);
end;

procedure TShapeBrushTests.Form_WrongName_IsTold;
begin
  var Told := Wrong('Width = 9' + #10 + 'FillColor = clRde');
  Chk.IsTrue(Told.Contains('shape.form(5,') and Told.Contains('LUMI1004') and Told.Contains('"clRde"'), Told);
  Told := Wrong('FillColor = crHourGlass');
  Chk.IsTrue(Told.Contains('LUMI1004'), 'a cursor is no color: ' + Told);
end;

procedure TShapeBrushTests.Stream_ColorNames;

  procedure ReadInto(const ALine: string);
  begin
    var Text := autofree TStringStream.Create('object TLabel' + sLineBreak + '  ' + ALine + sLineBreak + 'end' + sLineBreak);
    var Data := autofree TMemoryStream.Create;
    ObjectTextToBinary(Text, Data);
    Data.Position := 0;
    var Labelled := autofree TLabel.Create(nil);
    Data.ReadComponent(Labelled);
    AssertEquals(Integer(clRed), Integer(Labelled.Font.Color));

    { it is written as before: the number }
    Data.Clear;
    Data.WriteComponent(Labelled);
    Data.Position := 0;
    var Written := autofree TStringStream.Create('');
    ObjectBinaryToText(Data, Written);
    Chk.IsTrue(Written.DataString.Contains('Font.Color = 255'), Written.DataString);
  end;

begin
  ReadInto('Font.Color = clRed');
  var Told := '';
  try
    ReadInto('Font.Color = clRde');
  except
    on E: EReadError do
      Told := E.Message;
  end;
  Chk.IsTrue(Told.Contains('Font.Color') and Told.Contains('clRde'), 'which one: ' + Told);
end;

procedure TShapeBrushTests.ColorNames_WebAndSystem;
begin
  var Value: Longint;
  Chk.IsTrue(IdentToColor('clWebSkyBlue', Value));
  AssertEquals($EBCE87, Value);
  Chk.IsTrue(IdentToColor('clSkyBlue', Value));
  AssertEquals($F0CAA6, Value);
  AssertEquals('a value keeps its first name', 'clRed', ColorToString(clRed));
  AssertEquals('and a web color has none', '$0000A5FF', ColorToString(TColor($00A5FF)));
end;

procedure TShapeBrushTests.AlphaColorNames;

  function GlowText(const AColor: string): string;
  begin
    Result := 'format 1' + #10 + 'form Host: TGlowForm {' + #10 + '  Glow: TGlow {' + #10 + '    Color = ' + AColor + #10 + '  }' + #10 + '}';
  end;

begin
  var Host := autofree TGlowForm.CreateNew(nil);
  LoadFormText(Host, GlowText('claRed'), 'glow.form');
  var Glow := Host.FindComponent('Glow') as TGlow;
  AssertTrue('read', Glow.Color = TAlphaColor($FFFF0000));
  Chk.IsFalse(SaveFormFile(Host).Contains('claRed'), 'saved as a number');
  { with its sign as this library writes it, without as Delphi does }
  for var Number in ['-65536', '4294901760'] do
  begin
    var Again := autofree TGlowForm.CreateNew(nil);
    LoadFormText(Again, GlowText(Number), 'glow.form');
    AssertTrue(Number, (Again.FindComponent('Glow') as TGlow).Color = TAlphaColor($FFFF0000));
  end;

  var Told := '';
  for var WrongName in ['claRde', 'xRde', 'crHourGlass'] do
  begin
    Told := '';
    for var Diagnostic in CheckFormText(TGlowForm, GlowText(WrongName), 'glow.form') do
      Told := Told + Diagnostic.ToText;
    Chk.IsTrue(Told.Contains('glow.form(4,') and Told.Contains('LUMI1004'), WrongName + ': ' + Told);
  end;

  var Text := autofree TStringStream.Create('object TGlow' + sLineBreak + '  Color = claAliceblue' + sLineBreak + 'end' + sLineBreak);
  var Data := autofree TMemoryStream.Create;
  ObjectTextToBinary(Text, Data);
  Data.Position := 0;
  var Streamed := autofree TGlow.Create(nil);
  Data.ReadComponent(Streamed);
  AssertTrue('from a stream', Streamed.Color = TAlphaColor($FFF0F8FF));
end;

initialization
  RegisterTest(TShapeBrushTests);

end.
