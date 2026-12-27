/// <summary>TListBox.Columns: the items in columns side by side, scrolled sideways (LBS_MULTICOLUMN).</summary>
unit ListColumnsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListBox;
{$ENDREGION}

type
  TListColumnsTests = class(TTestCase)
  private
    FDrawn: TStringList;
    FForm: TForm;
    FList: TListBox;
    procedure DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
    procedure Paint;
    procedure Fill(ACount: Integer);
    procedure Key(AKey: Word);
    procedure Click(AX, AY: Integer);
    function Place(AIndex: Integer): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Usual_IsOneColumn;
    procedure Items_GoDownThenRight;
    procedure Hit_LooksAtX;
    procedure Click_PicksInItsColumn;
    procedure Keys_GoToTheColumnBeside;
    procedure Choosing_ScrollsSideways;
    procedure Wheel_ScrollsSideways;
    procedure TopIndex_IsAColumn;
    procedure CheckBox_OfTheSecondColumn;
    procedure OwnerDrawn_InTheirCells;
    procedure Variable_StaysInOneColumn;
    procedure BarBesideTheItems_TakesItsPlace;
    procedure WithoutAParent;
  end;

implementation

type
  TListAccess = class(TCustomListBox);

procedure TListColumnsTests.SetUp;
begin
  FDrawn := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FList := TListBox.Create(FForm);
  FList.Parent := FForm;
  { five lines of 20, two columns of 100 }
  FList.SetBounds(10, 10, 200, 105);
  FList.ItemHeight := 20;
  FList.Columns := 2;
  FForm.Show;
end;

procedure TListColumnsTests.TearDown;
begin
  FForm.Free;
  FDrawn.Free;
end;

procedure TListColumnsTests.Fill(ACount: Integer);
begin
  for var I := 0 to ACount - 1 do
    FList.Strings.Add('item ' + IntToStr(I));
end;

procedure TListColumnsTests.DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  FDrawn.Add(Format('%d:%d,%d,%d,%d', [Index, Rect.Left, Rect.Top, Rect.Right, Rect.Bottom]));
  var Target := (Control as TListBox).Canvas;
  Target.Brush.Color := if Index = 6 then clRed else clBlue;
  Target.FillRect(Rect);
end;

procedure TListColumnsTests.MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
begin
  Height := 20;
end;

procedure TListColumnsTests.Paint;
begin
  var Picture := Vcl.Graphics.TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FList.Width, FList.Height);
    FList.PaintTo(Picture.Canvas, 0, 0);
    if Assigned(FList.OnDrawItem) then
    begin
      AssertEquals('item 6 is in the second column', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[150, 30]));
      AssertEquals('item 1 in the first', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[50, 30]));
    end;
  finally
    Picture.Free;
  end;
end;

procedure TListColumnsTests.Key(AKey: Word);
begin
  TListAccess(TCustomListBox(FList)).KeyDown(AKey, []);
end;

procedure TListColumnsTests.Click(AX, AY: Integer);
begin
  TListAccess(TCustomListBox(FList)).MouseDown(mbLeft, [ssLeft], AX, AY);
  TListAccess(TCustomListBox(FList)).MouseUp(mbLeft, [], AX, AY);
end;

function TListColumnsTests.Place(AIndex: Integer): string;
begin
  var Cell := FList.ItemRect(AIndex);
  Result := Format('%d,%d,%d,%d', [Cell.Left, Cell.Top, Cell.Right, Cell.Bottom]);
end;

procedure TListColumnsTests.Usual_IsOneColumn;
begin
  AssertTrue('the inspector offers it', IsPublishedProp(FList, 'Columns'));
  FList.Columns := 0;
  AssertFalse('the usual is not written', IsStoredProp(FList, 'Columns') and (FList.Columns <> 0));
  Fill(8);
  AssertEquals('0,120,200,140', Place(6));
  FList.Columns := -3;
  AssertEquals(0, FList.Columns);
end;

procedure TListColumnsTests.Items_GoDownThenRight;
begin
  Fill(12);
  AssertEquals('0,0,100,20', Place(0));
  AssertEquals('0,80,100,100', Place(4));
  AssertEquals('100,0,200,20', Place(5));
  AssertEquals('200,20,300,40', Place(11));
end;

procedure TListColumnsTests.Hit_LooksAtX;
begin
  Fill(8);
  AssertEquals(1, FList.ItemAtPoint(50, 30));
  AssertEquals(6, FList.ItemAtPoint(150, 30));
  AssertEquals('no item there', -1, FList.ItemAtPoint(150, 90));
  AssertEquals('below the lines', -1, FList.ItemAtPoint(50, 102));
end;

procedure TListColumnsTests.Click_PicksInItsColumn;
begin
  Fill(8);
  Click(150, 30);
  AssertEquals(6, FList.ItemIndex);
end;

procedure TListColumnsTests.Keys_GoToTheColumnBeside;
begin
  Fill(12);
  FList.ItemIndex := 3;
  Key(VK_RIGHT);
  AssertEquals(8, FList.ItemIndex);
  Key(VK_RIGHT);
  AssertEquals('the last column is shorter', 11, FList.ItemIndex);
  Key(VK_RIGHT);
  AssertEquals('none beside', 11, FList.ItemIndex);
  Key(VK_LEFT);
  AssertEquals(6, FList.ItemIndex);
  Key(VK_DOWN);
  AssertEquals(7, FList.ItemIndex);
  Key(VK_HOME);
  Key(VK_LEFT);
  AssertEquals(0, FList.ItemIndex);
  Key(VK_NEXT);
  AssertEquals('as many as are seen', 10, FList.ItemIndex);
end;

procedure TListColumnsTests.Choosing_ScrollsSideways;
begin
  Fill(30);
  FList.ItemIndex := 29;
  AssertEquals('100,80,200,100', Place(29));
  AssertEquals(0, TListAccess(TCustomListBox(FList)).ScrollTop);
  FList.ItemIndex := 0;
  AssertEquals('0,0,100,20', Place(0));
end;

procedure TListColumnsTests.Wheel_ScrollsSideways;
begin
  Fill(30);
  AssertTrue(TListAccess(TCustomListBox(FList)).DoMouseWheel([], -120, Point(0, 0)));
  AssertTrue(TListAccess(TCustomListBox(FList)).ScrollLeft > 0);
end;

procedure TListColumnsTests.TopIndex_IsAColumn;
begin
  Fill(30);
  AssertEquals(0, FList.TopIndex);
  FList.TopIndex := 12;
  AssertEquals(10, FList.TopIndex);
  AssertEquals('0,0,100,20', Place(10));
end;

procedure TListColumnsTests.CheckBox_OfTheSecondColumn;
begin
  Fill(8);
  FList.ShowCheckBoxes := True;
  Click(112, 30);
  AssertTrue('its box', FList.Items[6].Checked);
  AssertFalse('not the one beside', FList.Items[1].Checked);
  Click(160, 30);
  AssertTrue('beside the box: chosen, not changed', FList.Items[6].Checked and (FList.ItemIndex = 6));
end;

procedure TListColumnsTests.OwnerDrawn_InTheirCells;
begin
  Fill(8);
  FList.Style := lbOwnerDrawFixed;
  FList.OnDrawItem := DrawItem;
  Paint;
  AssertEquals(8, FDrawn.Count);
  AssertEquals('6:101,20,199,40', FDrawn[6]);
end;

procedure TListColumnsTests.Variable_StaysInOneColumn;
begin
  Fill(8);
  FList.Style := lbOwnerDrawVariable;
  FList.OnMeasureItem := MeasureItem;
  AssertEquals('0,120,200,140', Place(6));
end;

procedure TListColumnsTests.BarBesideTheItems_TakesItsPlace;
begin
  FList.ScrollBarOverlay := False;
  Fill(8);
  AssertEquals('nothing to scroll: five lines', '100,0,200,20', Place(5));
  Fill(20);
  AssertEquals('the bar takes a line', '100,0,200,20', Place(4));
end;

procedure TListColumnsTests.WithoutAParent;
begin
  var Lone := TListBox.Create(nil);
  try
    Lone.Columns := 3;
    Lone.Strings.Add('one');
    Lone.ItemIndex := 0;
    AssertEquals(0, Lone.ItemIndex);
  finally
    Lone.Free;
  end;
end;

initialization
  RegisterTest(TListColumnsTests);

end.
