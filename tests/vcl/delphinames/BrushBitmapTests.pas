/// <summary>Delphi's TBrush.Bitmap: a picture as the pattern of what a canvas fills.</summary>
unit BrushBitmapTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms;
{$ENDREGION}

type
  { a control that paints with GDI on its Canvas; the frame is Direct2D's }
  TPatternControl = class(TCustomControl)
  protected
    function PaintsWithGdi: Boolean; override;
    procedure Paint; override;
  public
    Picture: TBitmap;
  end;

  TBrushBitmapTests = class(TTestCase)
  private
    FPattern, FDrawn: TBitmap;
    FChanges: Integer;
    procedure Counted(Sender: TObject);
    { every point of FDrawn is the pattern's, repeated from 0, 0 }
    procedure CheckTiled(const AWhat: string);
    procedure CheckPlain(AColor: TColor; const AWhat: string);
    procedure Fill;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Fills_FromTheCanvasOrigin;
    procedure Fills_FromAnyFormat;
    procedure Monochrome_TakesTheCanvasColors;
    procedure OtherShapes_AreFilled;
    procedure BitmapSetToNil;
    procedure BitmapFreedFirst;
    procedure BitmapEmpty;
    procedure BitmapChanged;
    procedure ScanLine_AfterSettingItAgain;
    procedure Assign_TakesTheBitmap;
    procedure ColorAndStyle_SetAfterIt;
    procedure Handle_IsAPatternBrush;
    procedure Handle_WrittenEndsIt;
    procedure OwnCanvas;
    procedure ChangeIsTold;
    { a brush that is selected into the canvas when its bitmap changes }
    procedure Handles_DoNotGrow;
    procedure Metafile;
    procedure ControlOnTheFrame;
  end;

implementation

const
  PatternWidth = 11;
  PatternHeight = 7;

function TPatternControl.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TPatternControl.Paint;
begin
  Canvas.Brush.Bitmap := Picture;
  Canvas.FillRect(ClientRect);
end;

procedure TBrushBitmapTests.SetUp;
begin
  FPattern := TBitmap.Create;
  FPattern.PixelFormat := pf24bit;
  FPattern.SetSize(PatternWidth, PatternHeight);
  for var Y := 0 to PatternHeight - 1 do
    for var X := 0 to PatternWidth - 1 do
      FPattern.Canvas.Pixels[X, Y] := TColor(RGB(X * 20, Y * 30, 200));

  FDrawn := TBitmap.Create;
  FDrawn.PixelFormat := pf24bit;
  FDrawn.SetSize(40, 30);
  FChanges := 0;
end;

procedure TBrushBitmapTests.TearDown;
begin
  FDrawn.Free;
  FPattern.Free;
end;

procedure TBrushBitmapTests.Counted(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TBrushBitmapTests.Fill;
begin
  FDrawn.Canvas.FillRect(Rect(0, 0, FDrawn.Width, FDrawn.Height));
end;

procedure TBrushBitmapTests.CheckTiled(const AWhat: string);
begin
  var Wrong := '';
  for var Y := 0 to FDrawn.Height - 1 do
    for var X := 0 to FDrawn.Width - 1 do
      if (Wrong = '') and (FDrawn.Canvas.Pixels[X, Y] <> FPattern.Canvas.Pixels[X mod FPattern.Width, Y mod FPattern.Height]) then
        Wrong := Format('%d, %d is %x', [X, Y, Integer(FDrawn.Canvas.Pixels[X, Y])]);
  Chk.AreEqual('', Wrong, AWhat);
end;

procedure TBrushBitmapTests.CheckPlain(AColor: TColor; const AWhat: string);
begin
  var Wrong := '';
  for var Y := 0 to FDrawn.Height - 1 do
    for var X := 0 to FDrawn.Width - 1 do
      if (Wrong = '') and (FDrawn.Canvas.Pixels[X, Y] <> AColor) then
        Wrong := Format('%d, %d is %x', [X, Y, Integer(FDrawn.Canvas.Pixels[X, Y])]);
  Chk.AreEqual('', Wrong, AWhat);
end;

procedure TBrushBitmapTests.Fills_FromTheCanvasOrigin;
begin
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = FPattern, 'the bitmap itself');
  Fill;
  CheckTiled('the whole');

  { a part of it: not from the rectangle's corner }
  FDrawn.Canvas.Brush.Bitmap := nil;
  Fill;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.FillRect(Rect(5, 4, 20, 20));
  Chk.IsTrue(FDrawn.Canvas.Pixels[5, 4] = FPattern.Canvas.Pixels[5, 4], 'the origin is the canvas''');
  Chk.IsTrue(FDrawn.Canvas.Pixels[4, 4] = clWhite, 'only the rectangle');
end;

procedure TBrushBitmapTests.Fills_FromAnyFormat;
begin
  for var Format in [pf24bit, pf32bit, pfDevice] do
  begin
    FPattern.PixelFormat := Format;
    FDrawn.Canvas.Brush.Bitmap := FPattern;
    Fill;
    CheckTiled('format ' + IntToStr(Ord(Format)));
  end;
end;

procedure TBrushBitmapTests.Monochrome_TakesTheCanvasColors;
begin
  FPattern.Canvas.Brush.Color := clWhite;
  FPattern.Canvas.FillRect(Rect(0, 0, PatternWidth, PatternHeight));
  FPattern.Monochrome := True;
  FPattern.Canvas.Pixels[1, 1] := clBlack;

  FDrawn.Canvas.Font.Color := clRed;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  Chk.IsTrue(FDrawn.Canvas.Pixels[1, 1] = clRed, 'black: the font''s color');
  Chk.IsTrue(FDrawn.Canvas.Pixels[1 + PatternWidth, 1] = clRed, 'and again');
  Chk.IsTrue(FDrawn.Canvas.Pixels[0, 0] = clWhite, 'white: the brush''s color, which is white with a bitmap');
end;

procedure TBrushBitmapTests.OtherShapes_AreFilled;
begin
  FDrawn.Canvas.Pen.Style := psClear;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.Ellipse(0, 0, 40, 30);
  Chk.IsTrue(FDrawn.Canvas.Pixels[20, 15] = FPattern.Canvas.Pixels[20 mod PatternWidth, 15 mod PatternHeight], 'an ellipse');
end;

procedure TBrushBitmapTests.BitmapSetToNil;
begin
  FDrawn.Canvas.Brush.Color := clLime;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.Brush.Bitmap := nil;
  Fill;
  CheckPlain(clWhite, 'a new brush, as Delphi''s');
end;

procedure TBrushBitmapTests.BitmapFreedFirst;
begin
  FDrawn.Canvas.Brush.Color := clLime;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  var Second := TBrush.Create;
  try
    Second.Bitmap := FPattern;
    FreeAndNil(FPattern);
    Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = nil, 'nil by itself');
    Chk.IsTrue(Second.Bitmap = nil, 'in every brush');
  finally
    Second.Free;
  end;
  Fill;
  CheckPlain(clWhite, 'a new brush');
end;

procedure TBrushBitmapTests.BitmapEmpty;
begin
  var Empty := TBitmap.Create;
  try
    FDrawn.Canvas.Brush.Color := clAqua;
    FDrawn.Canvas.Brush.Bitmap := Empty;
    Fill;
    CheckPlain(clWhite, 'an empty bitmap');

    { filled afterwards: the brush has it }
    Empty.Assign(FPattern);
    Fill;
    CheckTiled('no longer empty');
  finally
    Empty.Free;
  end;
end;

procedure TBrushBitmapTests.BitmapChanged;
begin
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  FPattern.Canvas.Brush.Color := clRed;
  FPattern.Canvas.FillRect(Rect(0, 0, 3, 3));
  Fill;
  CheckTiled('drawn on');

  FPattern.SetSize(5, 3);
  Fill;
  CheckTiled('another size');
end;

procedure TBrushBitmapTests.ScanLine_AfterSettingItAgain;
begin
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  PByte(FPattern.ScanLine[2])[0] := 77;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  CheckTiled('set again');
end;

procedure TBrushBitmapTests.Assign_TakesTheBitmap;
begin
  var Source := TBrush.Create;
  try
    Source.Bitmap := FPattern;
    FDrawn.Canvas.Brush := Source;
    Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = FPattern, 'the same bitmap');
    Source.Bitmap := nil;
    Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = FPattern, 'each has its own');
    Fill;
    CheckTiled('assigned');
    FDrawn.Canvas.Brush.Assign(Source);
    Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = nil, 'a brush without one');
  finally
    Source.Free;
  end;
end;

procedure TBrushBitmapTests.ColorAndStyle_SetAfterIt;
begin
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.Brush.Color := clWhite;
  FDrawn.Canvas.Brush.Style := bsSolid;
  Fill;
  CheckTiled('what it has already');
  FDrawn.Canvas.Brush.Color := clRed;
  Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = nil, 'another color ends it');
  Fill;
  CheckPlain(clRed, 'Color');

  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.Brush.Style := bsClear;
  Fill;
  CheckPlain(clRed, 'bsClear fills nothing');

  { set on a clear brush, as Delphi's }
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  Fill;
  CheckTiled('a clear brush');
end;

procedure TBrushBitmapTests.Handle_IsAPatternBrush;
begin
  var Brush := TBrush.Create;
  try
    Brush.Bitmap := FPattern;
    var Info := Default(TLogBrush);
    Chk.IsTrue(GetObject(Brush.Handle, SizeOf(Info), @Info) = SizeOf(Info), 'a brush');
    Chk.IsTrue((Info.lbStyle = BS_PATTERN) or (Info.lbStyle = BS_DIBPATTERN), 'a pattern');
  finally
    Brush.Free;
  end;
end;

procedure TBrushBitmapTests.Handle_WrittenEndsIt;
begin
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  FDrawn.Canvas.Brush.Handle := CreateSolidBrush($0000FF);
  Chk.IsTrue(FDrawn.Canvas.Brush.Bitmap = nil, 'the handle is the brush');
  Fill;
  CheckPlain(clRed, 'its color');
end;

{ drawing changes the bitmap, which is the pattern of the canvas that draws }
procedure TBrushBitmapTests.OwnCanvas;
begin
  FPattern.OnChange := Counted;
  FPattern.Canvas.Brush.Bitmap := FPattern;
  FPattern.Canvas.FillRect(Rect(0, 0, PatternWidth, PatternHeight));
  Chk.IsTrue(FChanges > 0, 'it ends');
  Chk.IsTrue(FPattern.Canvas.Pixels[2, 1] = TColor(RGB(40, 30, 200)), 'and is what it was');
  FreeAndNil(FPattern);
end;

procedure TBrushBitmapTests.ChangeIsTold;
begin
  var Brush := TBrush.Create;
  try
    Brush.OnChange := Counted;
    Brush.Bitmap := FPattern;
    Chk.AreEqual(1, FChanges, 'set');
    Brush.Bitmap := nil;
    Chk.AreEqual(2, FChanges, 'nil');
    Brush.Bitmap := nil;
    Chk.AreEqual(2, FChanges, 'nil again');
  finally
    Brush.Free;
  end;
end;

procedure TBrushBitmapTests.Handles_DoNotGrow;
const
  Rounds = 500;
begin
  var Before: Integer := 0;
  FDrawn.Canvas.Brush.Bitmap := FPattern;
  for var I := 1 to Rounds do
  begin
    FDrawn.Canvas.Ellipse(0, 0, 20, 20);
    FPattern.Canvas.Pixels[0, 0] := TColor(I);
    if I = 10 then
      Before := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  end;
  var After: Integer := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  Chk.IsTrue(After - Before < 20, Format('%d GDI objects, then %d', [Before, After]));
end;

procedure TBrushBitmapTests.Metafile;
begin
  var Recorded := TCanvas.Create;
  var Picture: HENHMETAFILE := 0;
  try
    Recorded.Handle := CreateEnhMetaFile(0, nil, nil, nil);
    Recorded.Brush.Bitmap := FPattern;
    Recorded.FillRect(Rect(0, 0, 40, 30));
    var Context := Recorded.Handle;
    Recorded.Handle := 0;
    Picture := CloseEnhMetaFile(Context);
  finally
    Recorded.Free;
  end;

  try
    { the metafile holds the pattern: the bitmap may be gone }
    var Header := Default(TEnhMetaHeader);
    GetEnhMetaFileHeader(Picture, SizeOf(Header), @Header);
    PlayEnhMetaFile(FDrawn.Canvas.Handle, Picture, Rect(0, 0, 40, 30));
    Chk.IsTrue(FDrawn.Canvas.Pixels[3, 2] <> clBlack, 'something is drawn');
    var Hits := 0;
    for var Y := 0 to FPattern.Height - 1 do
      for var X := 0 to FPattern.Width - 1 do
        if (FDrawn.Canvas.Pixels[X, Y] shr 16) and $FF = 200 then
          Inc(Hits);
    Chk.IsTrue(Hits > FPattern.Width * FPattern.Height div 2, 'the pattern: ' + IntToStr(Hits));
  finally
    DeleteEnhMetaFile(Picture);
  end;
end;

procedure TBrushBitmapTests.ControlOnTheFrame;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.SetBounds(0, 0, 300, 200);
    var Control := TPatternControl.Create(Form);
    Control.Parent := Form;
    Control.SetBounds(13, 9, FDrawn.Width, FDrawn.Height);
    Control.Picture := FPattern;
    Form.Show;
    Control.PaintTo(FDrawn.Canvas, 0, 0);
    CheckTiled('from the control''s corner');
    Control.Canvas.Brush.Bitmap := nil;
  finally
    Form.Free;
  end;
end;

initialization
  RegisterTest(TBrushBitmapTests);

end.
