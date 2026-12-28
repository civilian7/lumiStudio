{ A whole number typed into a cell: only a limit the application gave holds it, and it is told, not cut. }
unit CellLimitTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Grid,
  Vcl.TreeList,
  Vcl.VerticalGrid,
  Vcl.DBGrids,
  Vcl.DataControls,
  Vcl.ValEdit,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Forms;
{$ENDREGION}

type
  { the ways out of a cell being edited }
  TWayOut = (woEnter, woTab, woShiftTab, woOtherCell, woOtherField, woButton, woFinish);

  TOpenGrid = class(TGrid);

  TCellLimitTests = class(TKeyTestCase)
  private
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FGrid: TGrid;
    FOther: TEdit;
    FSave: TSpeedButton;
    FTold: Integer;
    procedure Told(Sender: TObject; E: Exception);
    procedure Click(AControl: TControl; AX, AY: Integer);
    procedure UseData(AType: TFieldType; const AValue: Variant);
    procedure Around;
    { a grid with a whole number in its first cell; ABound: of a TDBGrid }
    procedure OpenGrid(ABound: Boolean; const AValue: Variant; AType: TFieldType = ftInteger);
    procedure Edit;
    function  Editor: TCustomEdit;
    function  Cell: string;
    procedure Leave(AWay: TWayOut);
    { what is in the cell after AText was typed over AValue and the cell was left, in every way; '' where it was as typed }
    function  Typed(ABound: Boolean; const AValue: Variant; const AText: string; AType: TFieldType = ftInteger): string;
    function  VerticalTyped(AGrid: TVerticalGrid; const AText: string): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NoLimit_Grid;
    procedure NoLimit_DataGrid;
    procedure NoLimit_Negative;
    procedure NoLimit_Pasted;
    procedure NoLimit_Buttons;
    procedure NoLimit_ManyDigits;
    procedure NoLimit_TreeList;
    procedure NoLimit_DataTreeList;
    procedure NoLimit_VerticalGrid;
    procedure NoLimit_DataVerticalGrid;
    procedure NoLimit_ValueList;
    procedure NoLimit_DataSpin;
    procedure Limit_IsTold;
    procedure Limit_EachSideOnItsOwn;
    procedure Limit_ButtonsStopAtIt;
    procedure Limit_LeftAloneStays;
    procedure Limit_OfTheField;
    procedure Limit_VerticalGrid;
    procedure Limit_InTheFormFile;
    procedure Erased_ShowsTheCellAgain;
  end;

implementation

procedure TCellLimitTests.SetUp;
begin
  inherited;

  Application.OnException := Told;
  FTold := 0;
end;

procedure TCellLimitTests.TearDown;
begin
  Application.OnException := nil;
  inherited;
  FreeAndNil(FSource);
  FreeAndNil(FData);
end;

procedure TCellLimitTests.Told(Sender: TObject; E: Exception);
begin
  Inc(FTold);
end;

procedure TCellLimitTests.Click(AControl: TControl; AX, AY: Integer);
begin
  var At := AControl.ClientToScreen(Point(AX, AY));
  Winapi.Windows.ScreenToClient(Form.Handle, At);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(At.X, At.Y));
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, MakeLParam(At.X, At.Y));
  Pump;
end;

procedure TCellLimitTests.UseData(AType: TFieldType; const AValue: Variant);
begin
  FreeAndNil(FSource);
  FreeAndNil(FData);
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', AType, 0);
  FData.AddField('Next', AType, 0);
  FData.Open;
  FData.AppendRecord([AValue, 1]);
  FData.AppendRecord([AValue, 1]);
  FData.First;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
end;

procedure TCellLimitTests.Around;
begin
  if FOther = nil then
  begin
    FOther := TEdit.Create(Form);
    Place(FOther, 7);
    { takes no focus }
    FSave := TSpeedButton.Create(Form);
    FSave.OnClick := CountOk;
    Place(FSave, 8);
  end;
  Form.Show;
  Pump;
end;

procedure TCellLimitTests.OpenGrid(ABound: Boolean; const AValue: Variant; AType: TFieldType);
begin
  FreeAndNil(FGrid);
  if ABound then
  begin
    UseData(AType, AValue);
    FGrid := TDBGrid.Create(Form);
  end
  else
    FGrid := TGrid.Create(Form);
  FGrid.Parent := Form;
  FGrid.SetBounds(10, 10, 400, 180);
  if ABound then
    TDBGrid(FGrid).DataSource := FSource
  else
  begin
    for var I := 1 to 2 do
      FGrid.Columns.Add.EditorKind := ekSpin;
    FGrid.Options := FGrid.Options - [goReadOnly];
    FGrid.RowCount := 2;
    FGrid.Cells[0, 0] := AValue;
    FGrid.Cells[0, 1] := AValue;
  end;
  Around;
end;

procedure TCellLimitTests.Edit;
begin
  FGrid.SetFocus;
  FGrid.Col := 0;
  FGrid.Row := 0;
  FGrid.EditorMode := True;
  Pump;
  Chk.IsTrue(FGrid.EditorMode, 'the cell is being edited');
end;

function TCellLimitTests.Editor: TCustomEdit;
begin
  Result := Form.ActiveControl as TCustomEdit;
end;

function TCellLimitTests.Cell: string;
begin
  Result := FGrid.Cells[0, 0];
end;

procedure TCellLimitTests.Leave(AWay: TWayOut);
begin
  case AWay of
    woEnter:
      Press(VK_RETURN);
    woTab:
      Press(VK_TAB);
    woShiftTab:
      begin
        HoldKey(VK_SHIFT, True);
        Press(VK_TAB);
        HoldKey(VK_SHIFT, False);
      end;
    woOtherCell:
      begin
        var Place := FGrid.CellRect(1, 1);
        Click(FGrid, Place.Left + 20, (Place.Top + Place.Bottom) div 2);
      end;
    woOtherField:
      begin
        FOther.SetFocus;
        Pump;
      end;
    woButton:
      Click(FSave, FSave.Width div 2, FSave.Height div 2);
    woFinish:
      FGrid.FinishEdit;
  end;
end;

function TCellLimitTests.Typed(ABound: Boolean; const AValue: Variant; const AText: string; AType: TFieldType): string;
const
  Names: array[TWayOut] of string = ('Enter', 'Tab', 'Shift+Tab', 'another cell', 'another field', 'a button', 'finished');
begin
  Result := '';
  for var Way := Low(TWayOut) to High(TWayOut) do
  begin
    OpenGrid(ABound, AValue, AType);
    Edit;
    Editor.SelectAll;
    Say(AText);
    Leave(Way);
    if Cell <> AText then
      Result := Result + Format('%s: %s; ', [Names[Way], Cell]);
  end;
end;

procedure TCellLimitTests.NoLimit_Grid;
begin
  Chk.AreEqual('', Typed(False, '25', '256'));
end;

procedure TCellLimitTests.NoLimit_DataGrid;
begin
  Chk.AreEqual('', Typed(True, 25, '256'));
  { as it was seen: one more digit after those that are there }
  OpenGrid(True, 25);
  Oks := 0;
  Edit;
  Press(VK_END);
  Say('6');
  Leave(woButton);
  Chk.AreEqual(256, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual(1, Oks);
end;

procedure TCellLimitTests.NoLimit_Negative;
begin
  Chk.AreEqual('', Typed(False, '25', '-7'), 'grid');
  Chk.AreEqual('', Typed(True, 25, '-700'), 'data');
  { typing opens it }
  OpenGrid(False, '25');
  FGrid.SetFocus;
  FGrid.Col := 0;
  FGrid.Row := 0;
  Say('-31');
  Press(VK_RETURN);
  Chk.AreEqual('-31', Cell, 'opened by the sign');
end;

procedure TCellLimitTests.NoLimit_Pasted;
begin
  for var Bound in [False, True] do
  begin
    OpenGrid(Bound, 25);
    Edit;
    Editor.SelectAll;
    Editor.InsertText('4096');
    Press(VK_RETURN);
    Chk.AreEqual('4096', Cell);
  end;
end;

procedure TCellLimitTests.NoLimit_Buttons;
begin
  for var Bound in [False, True] do
  begin
    OpenGrid(Bound, 100);
    Edit;
    Press(VK_UP);
    Chk.AreEqual('101', Editor.Text, 'the arrow');
    var Box := Editor;
    Click(Box, Box.Width - 5, 5);
    Chk.AreEqual('102', Box.Text, 'the button');
    Press(VK_RETURN);
    Chk.AreEqual('102', Cell);
    OpenGrid(Bound, 0);
    Edit;
    Press(VK_DOWN);
    Press(VK_RETURN);
    Chk.AreEqual('-1', Cell, 'below nought');
  end;
end;

{ more digits than a Double holds }
procedure TCellLimitTests.NoLimit_ManyDigits;
begin
  Chk.AreEqual('', Typed(True, 25, '1234567890123456789', ftLargeint));
  OpenGrid(True, Int64(1234567890123456789), ftLargeint);
  Edit;
  Chk.AreEqual('1234567890123456789', Editor.Text);
  Press(VK_UP);
  Press(VK_RETURN);
  Chk.AreEqual('1234567890123456790', Cell);
end;

procedure TCellLimitTests.NoLimit_TreeList;
begin
  var Tree := TTreeList.Create(Form);
  Tree.Parent := Form;
  Tree.SetBounds(10, 10, 400, 180);
  Tree.Columns.Add;
  Tree.Columns.Add.EditorKind := ekSpin;
  Tree.Options := Tree.Options - [goReadOnly];
  Tree.Nodes.Add(['one', '25']);
  Around;
  Tree.SetFocus;
  Tree.Row := 0;
  Tree.Col := 1;
  Tree.EditorMode := True;
  Pump;
  Editor.SelectAll;
  Say('256');
  Press(VK_RETURN);
  Chk.AreEqual('256', Tree.Cells[1, 0]);
end;

procedure TCellLimitTests.NoLimit_DataTreeList;
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Id', ftInteger);
  FData.AddField('Parent', ftInteger);
  FData.AddField('Item', ftInteger);
  FData.Open;
  FData.AppendRecord([1, Null, 25]);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
  var Tree := TDBTreeList.Create(Form);
  Tree.Parent := Form;
  Tree.SetBounds(10, 10, 400, 180);
  Tree.KeyField := 'Id';
  Tree.ParentField := 'Parent';
  Tree.DataSource := FSource;
  Tree.Options := Tree.Options - [goReadOnly];
  Around;
  Tree.SetFocus;
  Tree.Row := 0;
  for var I := 0 to Tree.Columns.Count - 1 do
    if SameText(Tree.Columns[I].DataField, 'Item') then
      Tree.Col := I;
  Tree.EditorMode := True;
  Pump;
  Editor.SelectAll;
  Say('-256');
  Press(VK_RETURN);
  Chk.AreEqual(-256, FData.FieldByName('Item').AsInteger);
end;

function TCellLimitTests.VerticalTyped(AGrid: TVerticalGrid; const AText: string): Boolean;
begin
  AGrid.SetFocus;
  Chk.IsTrue(AGrid.BeginEdit(0, 0));
  Pump;
  Editor.SelectAll;
  Say(AText);
  Press(VK_RETURN);
  Result := not AGrid.IsEditing;
end;

procedure TCellLimitTests.NoLimit_VerticalGrid;
begin
  var Grid := TVerticalGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 180);
  Grid.Rows.AddRow('Item').EditorKind := ekSpin;
  Grid.RecordCount := 1;
  Grid.Cells[0, 0] := '25';
  Around;
  for var Text in ['256', '-7'] do
  begin
    Chk.IsTrue(VerticalTyped(Grid, Text));
    Chk.AreEqual(Text, Grid.Cells[0, 0]);
  end;
end;

procedure TCellLimitTests.NoLimit_DataVerticalGrid;
begin
  UseData(ftInteger, 25);
  var Grid := TDBVerticalGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 180);
  Grid.DataSource := FSource;
  Around;
  for var Text in ['256', '-7'] do
  begin
    Chk.IsTrue(VerticalTyped(Grid, Text));
    Chk.AreEqual(Text, FData.FieldByName('Item').AsString);
  end;
end;

procedure TCellLimitTests.NoLimit_ValueList;
begin
  var List := TValueListEditor.Create(Form);
  List.Parent := Form;
  List.SetBounds(10, 10, 400, 180);
  List.Items.Add('Percent', '5').EditorKind := vekSpin;
  List.Items.Add('Port', '8080').EditorKind := vekSpin;
  List.SetItemEditor(0, vekSpin, '', 0, 10);
  Around;
  { the limits of the row before are not those of this one }
  Click(List, List.Width - 80, List.RowHeight + List.RowHeight div 2);
  Chk.AreEqual('5', Editor.Text);
  FOther.SetFocus;
  Pump;
  Click(List, List.Width - 80, 2 * List.RowHeight + List.RowHeight div 2);
  Chk.AreEqual('8080', Editor.Text);
  Editor.SelectAll;
  Say('9090');
  FOther.SetFocus;
  Pump;
  Chk.AreEqual('9090', List.Items[1].Value);
  Click(List, List.Width - 80, 2 * List.RowHeight + List.RowHeight div 2);
  Press(VK_UP);
  FOther.SetFocus;
  Pump;
  Chk.AreEqual('9091', List.Items[1].Value, 'the arrow');
end;

procedure TCellLimitTests.NoLimit_DataSpin;
begin
  UseData(ftLargeint, 25);
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.DataSource := FSource;
  Spin.DataField := 'Item';
  Around;
  for var Text in ['256', '-7'] do
  begin
    Spin.SetFocus;
    Spin.SelectAll;
    Say(Text);
    FOther.SetFocus;
    Pump;
    Chk.AreEqual(Text, FData.FieldByName('Item').AsString);
  end;
  Spin.SetFocus;
  Press(VK_DOWN);
  FOther.SetFocus;
  Pump;
  Chk.AreEqual('-8', FData.FieldByName('Item').AsString);

  { more digits than it holds: told }
  Spin.SetFocus;
  Spin.SelectAll;
  Say('1234567890123456789');
  Press(VK_TAB);
  Chk.IsTrue(Spin.Focused);
  Chk.AreEqual('1234567890123456789', Spin.Text);
  Chk.AreNotEqual('', Spin.ErrorText);
  Chk.AreEqual('-8', FData.FieldByName('Item').AsString);
end;

procedure TCellLimitTests.Limit_IsTold;
begin
  for var Bound in [False, True] do
    for var Way := Low(TWayOut) to High(TWayOut) do
    begin
      var What := Format('%d %d', [Ord(Bound), Ord(Way)]);
      OpenGrid(Bound, 25);
      { the numbers it shows before it is given any }
      FGrid.Columns[0].MinValue := 0;
      FGrid.Columns[0].MaxValue := 100;
      for var Text in ['256', '-7'] do
      begin
        Oks := 0;
        Edit;
        Editor.SelectAll;
        Say(Text);
        Leave(Way);
        Chk.IsTrue(FGrid.EditorMode, What);
        Chk.AreEqual('25', Cell, What);
        Chk.AreEqual(Text, Editor.Text, What);
        Chk.IsTrue(Pos('100', Editor.ErrorText) > 0, What);
        Chk.AreEqual(0, Oks, What);
        Press(VK_ESCAPE);
        Chk.IsFalse(FGrid.EditorMode, What);
        Edit;
        Chk.AreEqual('25', Editor.Text, 'nothing is left of it');
        Chk.AreEqual('', Editor.ErrorText);
        Press(VK_ESCAPE);
      end;
      Edit;
      Editor.SelectAll;
      Say('100');
      Leave(Way);
      Chk.AreEqual('100', Cell, What);
    end;
end;

procedure TCellLimitTests.Limit_EachSideOnItsOwn;
begin
  OpenGrid(False, '25');
  FGrid.Columns[0].MaxValue := 1000;
  Edit;
  Editor.SelectAll;
  Say('-7');
  Press(VK_RETURN);
  Chk.AreEqual('-7', Cell, 'no lowest one was given');
  Edit;
  Editor.SelectAll;
  Say('1001');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode);

  OpenGrid(False, '25');
  FGrid.Columns[0].MinValue := 10;
  Edit;
  Editor.SelectAll;
  Say('256');
  Press(VK_RETURN);
  Chk.AreEqual('256', Cell, 'no highest one was given');
  Edit;
  Editor.SelectAll;
  Say('9');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode);
  Press(VK_ESCAPE);

  { the same number twice is no range }
  FGrid.Columns[0].MinValue := 0;
  FGrid.Columns[0].MaxValue := 0;
  Edit;
  Editor.SelectAll;
  Say('9');
  Press(VK_RETURN);
  Chk.AreEqual('9', Cell);
end;

procedure TCellLimitTests.Limit_ButtonsStopAtIt;
begin
  OpenGrid(False, '99');
  FGrid.Columns[0].MaxValue := 100;
  Edit;
  Press(VK_UP);
  Press(VK_UP);
  Chk.AreEqual('100', Editor.Text);
  Press(VK_RETURN);
  Chk.AreEqual('100', Cell);
end;

procedure TCellLimitTests.Limit_LeftAloneStays;
begin
  OpenGrid(False, '250');
  FGrid.Columns[0].MaxValue := 100;
  Edit;
  Chk.AreEqual('250', Editor.Text);
  Press(VK_RETURN);
  Chk.IsFalse(FGrid.EditorMode);
  Chk.AreEqual('250', Cell);
end;

procedure TCellLimitTests.Limit_OfTheField;
begin
  OpenGrid(True, 25);
  (FData.FieldByName('Item') as TLongintField).MaxValue := 200;
  Edit;
  Editor.SelectAll;
  Say('256');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode);
  Chk.AreEqual('256', Editor.Text);
  Chk.IsTrue(Pos('200', Editor.ErrorText) > 0);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual(0, FTold, 'by the cell');
  { the column's own goes before it, but the field still refuses }
  Press(VK_ESCAPE);
  FGrid.Columns[0].MaxValue := 50;
  Edit;
  Editor.SelectAll;
  Say('51');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode);
  Chk.IsTrue(Pos('50', Editor.ErrorText) > 0);
end;

procedure TCellLimitTests.Limit_VerticalGrid;
begin
  var Grid := TVerticalGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 180);
  var Row := Grid.Rows.AddRow('Item');
  Row.EditorKind := ekSpin;
  Row.MaxValue := 100;
  Grid.RecordCount := 1;
  Grid.Cells[0, 0] := '25';
  Around;
  Chk.IsFalse(VerticalTyped(Grid, '256'));
  Chk.AreEqual('25', Grid.Cells[0, 0]);
  Chk.AreEqual('256', Editor.Text);
  Press(VK_ESCAPE);

  UseData(ftInteger, 25);
  (FData.FieldByName('Item') as TLongintField).MaxValue := 200;
  var Bound := TDBVerticalGrid.Create(Form);
  Bound.Parent := Form;
  Bound.SetBounds(10, 10, 400, 180);
  Bound.DataSource := FSource;
  Pump;
  Chk.IsFalse(VerticalTyped(Bound, '256'));
  Chk.AreEqual('256', Editor.Text);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
end;

{ given limits are written, those that are only shown are not }
procedure TCellLimitTests.Limit_InTheFormFile;
begin
  OpenGrid(False, '25');
  FGrid.Name := 'Numbers';
  Chk.AreEqual(100.0, FGrid.Columns[0].MaxValue, 0, 'what a progress bar goes to');
  var Free := SaveFormFile(Form);
  Chk.AreEqual(0, Pos('MaxValue', Free));
  Chk.AreEqual(0, Pos('MinValue', Free));
  FGrid.Columns[0].MinValue := 0;
  FGrid.Columns[0].MaxValue := 100;
  var Held := SaveFormFile(Form);
  Chk.IsTrue(Pos('MinValue = 0', Held) > 0, Held);
  Chk.IsTrue(Pos('MaxValue = 100', Held) > 0, Held);
  { a field's box: the same }
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 6);
  Chk.AreEqual(0, Pos(' Max = ', SaveFormFile(Form)));
  Spin.Max := 100;
  Chk.IsTrue(Pos(' Max = 100', SaveFormFile(Form)) > 0);
end;

procedure TCellLimitTests.Erased_ShowsTheCellAgain;
begin
  for var Bound in [False, True] do
  begin
    OpenGrid(Bound, 70);
    Edit;
    Editor.SelectAll;
    Say('25');
    Press(VK_BACK);
    Say(#8);
    Editor.SelectAll;
    Press(VK_DELETE);
    Press(VK_RETURN);
    Chk.AreEqual('70', Cell);
  end;
end;

initialization
  RegisterTest(TCellLimitTests);
end.
