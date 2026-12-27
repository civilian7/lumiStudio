/// <summary>What Color, Style, Bitmap and Handle of a brush and a pen do to each other: measured with Delphi 13.</summary>
unit BrushColorTests;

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
  Vcl.Graphics;
{$ENDREGION}

type
  { a component with a brush in its form }
  TBrushHolder = class(TComponent)
  private
    FBrush: TBrush;
    procedure SetBrush(AValue: TBrush);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Brush: TBrush read FBrush write SetBrush;
  end;

  TBrushColorTests = class(TTestCase)
  private
    FBrush: TBrush;
    FPen: TPen;
    FChanges: Integer;
    procedure Counted(ASender: TObject);
    { the brush is this now, and OnChange came AChanges times since the last check }
    procedure BrushIs(AStyle: TBrushStyle; AColor: TColor; AChanges: Integer; const AWhat: string);
    procedure PenIs(AStyle: TPenStyle; AColor: TColor; AWidth, AChanges: Integer; const AWhat: string);
    procedure ReadForm(const ALines: string; AStyle: TBrushStyle; AColor: TColor);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Clear_IsWhite;
    procedure Clear_AColorMakesItSolid;
    procedure Clear_AColorFillsAgain;
    procedure Hatch_KeepsItsStyle;
    procedure Bitmap_AndTheRest;
    procedure Handle_AndTheRest;
    procedure Assign_TellsOnce;
    procedure Pen_StaysClear;
    procedure Pen_HandleAndAssign;
    procedure Form_ColorBeforeStyle;
    procedure Form_IsWrittenThatWay;
  end;

implementation

constructor TBrushHolder.Create(AOwner: TComponent);
begin
  inherited;
  FBrush := TBrush.Create;
end;

destructor TBrushHolder.Destroy;
begin
  FBrush.Free;
  inherited;
end;

procedure TBrushHolder.SetBrush(AValue: TBrush);
begin
  FBrush.Assign(AValue);
end;

procedure TBrushColorTests.SetUp;
begin
  FBrush := TBrush.Create;
  FBrush.OnChange := Counted;
  FPen := TPen.Create;
  FPen.OnChange := Counted;
  FChanges := 0;
end;

procedure TBrushColorTests.TearDown;
begin
  FreeAndNil(FPen);
  FreeAndNil(FBrush);
end;

procedure TBrushColorTests.Counted(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure TBrushColorTests.BrushIs(AStyle: TBrushStyle; AColor: TColor; AChanges: Integer; const AWhat: string);
begin
  AssertEquals(AWhat + ': style', Ord(AStyle), Ord(FBrush.Style));
  AssertEquals(AWhat + ': color', Integer(AColor), Integer(FBrush.Color));
  AssertEquals(AWhat + ': told', AChanges, FChanges);
  FChanges := 0;
end;

procedure TBrushColorTests.PenIs(AStyle: TPenStyle; AColor: TColor; AWidth, AChanges: Integer; const AWhat: string);
begin
  AssertEquals(AWhat + ': style', Ord(AStyle), Ord(FPen.Style));
  AssertEquals(AWhat + ': color', Integer(AColor), Integer(FPen.Color));
  AssertEquals(AWhat + ': width', AWidth, FPen.Width);
  AssertEquals(AWhat + ': told', AChanges, FChanges);
  FChanges := 0;
end;

procedure TBrushColorTests.Clear_IsWhite;
begin
  FBrush.Color := clRed;
  BrushIs(bsSolid, clRed, 1, 'red');
  FBrush.Style := bsClear;
  BrushIs(bsClear, clWhite, 1, 'clear');
  FBrush.Style := bsClear;
  BrushIs(bsClear, clWhite, 0, 'clear again');
  FBrush.Style := bsSolid;
  BrushIs(bsSolid, clWhite, 1, 'the red is forgotten');
end;

procedure TBrushColorTests.Clear_AColorMakesItSolid;
begin
  FBrush.Style := bsClear;
  FChanges := 0;
  FBrush.Color := clRed;
  BrushIs(bsSolid, clRed, 1, 'another color');
  FBrush.Style := bsClear;
  FChanges := 0;
  FBrush.Color := FBrush.Color;
  BrushIs(bsSolid, clWhite, 1, 'the color it reads');
end;

procedure TBrushColorTests.Clear_AColorFillsAgain;
begin
  var Picture := TBitmap.Create;
  try
    Picture.SetSize(20, 20);
    Picture.Canvas.Brush.Color := clLime;
    Picture.Canvas.FillRect(Rect(0, 0, 20, 20));
    Picture.Canvas.Brush.Style := bsClear;
    Picture.Canvas.FillRect(Rect(0, 0, 20, 20));
    Chk.IsTrue(Picture.Canvas.Pixels[5, 5] = clLime, 'clear fills nothing');
    Picture.Canvas.Brush.Color := clRed;
    Picture.Canvas.FillRect(Rect(0, 0, 20, 20));
    Chk.IsTrue(Picture.Canvas.Pixels[5, 5] = clRed, 'filled');
    { the ground of a text follows }
    Picture.Canvas.TextOut(0, 0, ' ');
    Chk.IsTrue(Picture.Canvas.Pixels[1, 1] = clRed, 'behind a text');
  finally
    Picture.Free;
  end;
end;

procedure TBrushColorTests.Hatch_KeepsItsStyle;
begin
  FBrush.Style := bsCross;
  FChanges := 0;
  FBrush.Color := clBlue;
  BrushIs(bsCross, clBlue, 1, 'a color');
  FBrush.Color := clBlue;
  BrushIs(bsCross, clBlue, 0, 'the same');
end;

procedure TBrushColorTests.Bitmap_AndTheRest;
begin
  var Pattern := TBitmap.Create;
  try
    Pattern.SetSize(8, 8);
    FBrush.Color := clRed;
    FChanges := 0;
    FBrush.Bitmap := Pattern;
    BrushIs(bsSolid, clWhite, 1, 'a bitmap');
    FBrush.Color := clRed;
    BrushIs(bsSolid, clRed, 1, 'a color behind it');
    AssertTrue('ends it', FBrush.Bitmap = nil);

    FBrush.Bitmap := Pattern;
    FChanges := 0;
    FBrush.Style := bsCross;
    BrushIs(bsCross, clWhite, 1, 'a style behind it');
    AssertTrue('ends it', FBrush.Bitmap = nil);

    FBrush.Style := bsClear;
    FChanges := 0;
    FBrush.Bitmap := Pattern;
    BrushIs(bsSolid, clWhite, 1, 'on a clear one');
    FBrush.Color := clRed;
    FChanges := 0;
    FBrush.Bitmap := nil;
    BrushIs(bsSolid, clWhite, 1, 'nil: a new brush');
  finally
    Pattern.Free;
  end;
end;

procedure TBrushColorTests.Handle_AndTheRest;
begin
  FBrush.Handle := CreateSolidBrush(clLime);
  BrushIs(bsSolid, clLime, 1, 'solid');
  FBrush.Color := clRed;
  FChanges := 0;
  FBrush.Handle := GetStockObject(NULL_BRUSH);
  BrushIs(bsClear, clBlack, 1, 'none');
  FBrush.Color := clBlack;
  BrushIs(bsSolid, clBlack, 1, 'and a color');
  FBrush.Handle := CreateHatchBrush(HS_CROSS, clBlue);
  BrushIs(bsCross, clBlue, 1, 'a hatch');
  FBrush.Handle := 0;
  BrushIs(bsSolid, clWhite, 1, '0: a new brush');

  var Pattern := TBitmap.Create;
  try
    Pattern.SetSize(8, 8);
    FBrush.Handle := CreatePatternBrush(Pattern.Handle);
    BrushIs(bsSolid, clBlack, 1, 'a pattern');
    FBrush.Style := bsSolid;
    BrushIs(bsSolid, clWhite, 1, 'a style ends it');
  finally
    Pattern.Free;
  end;
end;

procedure TBrushColorTests.Assign_TellsOnce;
begin
  var Source := TBrush.Create;
  try
    FBrush.Assign(Source);
    BrushIs(bsSolid, clWhite, 0, 'an equal one');
    Source.Color := clRed;
    Source.Style := bsClear;
    FBrush.Color := clBlue;
    FChanges := 0;
    FBrush.Assign(Source);
    BrushIs(bsClear, clWhite, 1, 'a clear one');
    FBrush.Assign(Source);
    BrushIs(bsClear, clWhite, 0, 'again');
    FBrush.Color := clBlue;
    BrushIs(bsSolid, clBlue, 1, 'a color then');
    FBrush.Assign(FBrush);
    BrushIs(bsSolid, clBlue, 0, 'itself');
  finally
    Source.Free;
  end;
end;

procedure TBrushColorTests.Pen_StaysClear;
begin
  FPen.Color := clRed;
  FPen.Style := psClear;
  FChanges := 0;
  FPen.Color := clRed;
  PenIs(psClear, clRed, 1, 0, 'the same color');
  FPen.Color := clBlue;
  PenIs(psClear, clBlue, 1, 1, 'another');
  FPen.Width := 3;
  PenIs(psClear, clBlue, 3, 1, 'a width');
  FPen.Style := psSolid;
  PenIs(psSolid, clBlue, 3, 1, 'solid: as it was set');
  FPen.Width := 0;
  PenIs(psSolid, clBlue, 0, 1, 'width 0');
  FPen.Width := -1;
  PenIs(psSolid, clBlue, 0, 0, 'less is none');
end;

procedure TBrushColorTests.Pen_HandleAndAssign;
begin
  FPen.Color := clRed;
  FPen.Width := 3;
  FChanges := 0;
  FPen.Handle := GetStockObject(NULL_PEN);
  PenIs(psClear, clBlack, 1, 1, 'no pen');
  FPen.Color := clRed;
  PenIs(psClear, clRed, 1, 1, 'stays clear');

  var Source := TPen.Create;
  try
    Source.Color := clLime;
    Source.Style := psDot;
    FPen.Assign(Source);
    PenIs(psDot, clLime, 1, 1, 'assigned');
    FPen.Assign(Source);
    PenIs(psDot, clLime, 1, 0, 'again');
  finally
    Source.Free;
  end;
end;

procedure TBrushColorTests.ReadForm(const ALines: string; AStyle: TBrushStyle; AColor: TColor);
begin
  var Text := TStringStream.Create('object TBrushHolder' + sLineBreak + ALines + 'end' + sLineBreak);
  var Data := TMemoryStream.Create;
  var Holder := TBrushHolder.Create(nil);
  try
    ObjectTextToBinary(Text, Data);
    Data.Position := 0;
    Data.ReadComponent(Holder);
    AssertEquals('style', Ord(AStyle), Ord(Holder.Brush.Style));
    AssertEquals('color', Integer(AColor), Integer(Holder.Brush.Color));
  finally
    Holder.Free;
    Data.Free;
    Text.Free;
  end;
end;

procedure TBrushColorTests.Form_ColorBeforeStyle;
begin
  ReadForm('  Brush.Color = 255' + sLineBreak + '  Brush.Style = bsClear' + sLineBreak, bsClear, clWhite);
  ReadForm('  Brush.Style = bsClear' + sLineBreak, bsClear, clWhite);
  ReadForm('  Brush.Color = 255' + sLineBreak + '  Brush.Style = bsCross' + sLineBreak, bsCross, clRed);
end;

procedure TBrushColorTests.Form_IsWrittenThatWay;
begin
  var Holder := TBrushHolder.Create(nil);
  var Again := TBrushHolder.Create(nil);
  var Data := TMemoryStream.Create;
  try
    Holder.Brush.Color := clRed;
    Holder.Brush.Style := bsClear;
    Data.WriteComponent(Holder);
    Data.Position := 0;
    Data.ReadComponent(Again);
    AssertTrue('still clear', Again.Brush.Style = bsClear);
  finally
    Data.Free;
    Again.Free;
    Holder.Free;
  end;
end;

initialization
  RegisterTest(TBrushColorTests);

end.
