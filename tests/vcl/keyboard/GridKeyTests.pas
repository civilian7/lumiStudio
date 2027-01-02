{ A grid tells OnKeyDown of a key once and before it does anything with it, as Delphi's: a handler that saves on Enter
  ran twice, and one that looked at the key found 0 for the keys the grid uses. }
unit GridKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.GridEditors,
  Vcl.Grid,
  Vcl.BandGrid,
  Vcl.VerticalGrid,
  Vcl.PivotGrid,
  Vcl.SheetGrid,
  Vcl.GridDataBinder,
  Vcl.DataSetBinding,
  System.DataBinding,
  Vcl.DBGrids,
  Vcl.Forms;
{$ENDREGION}

type
  TGridKeyTests = class(TKeyTestCase)
  private
    FGrid: TCustomGrid;
    FOther: TEdit;
    FData: TMemoryDataSet;
    FSource: TDataSource;
    { the keys the grid told of, each with the row it was on and 'e' while a cell was edited }
    FLog: string;
    FTaken: set of Byte;
    FLeaves: Boolean;
    procedure Told(Sender: TObject; var Key: Word; Shift: TShiftState);
    { AKey pressed: what was told of it }
    function  LogOf(AKey: Word; ARepeats: Integer = 0): string;
    function  Open(AGrid: TGrid): TGrid;
    procedure OpenData(AReadOnly: Boolean = False);
  protected
    procedure TearDown; override;
  published
    procedure Enter_OnceAndFirst;
    procedure Enter_Taken;
    procedure Enter_HandlerLeaves;
    procedure Enter_Held;
    procedure Enter_ReadOnly;
    procedure Enter_KeyEntry;
    procedure Enter_SaysWhatTheCellHolds;
    procedure Editor_KeysAreItsOwn;
    procedure Keys_EachOnce;
    procedure Keys_Taken;
    procedure Band_Same;
    procedure Data_OnceAndFirst;
    procedure Data_Taken;
    procedure Data_ReadOnly;
    procedure Data_ReadInParts;
    procedure Data_ReadAllAtOnce;
    procedure Data_SelectedField;
    procedure Data_ReadOnlyGrid;
    procedure Vertical_Same;
    procedure Pivot_Same;
    procedure Sheet_Once;
  end;

implementation

type
  TGridAccess = class(TCustomGrid);

  { 90 rows, 30 at a time }
  TPartDataSet = class(TMemoryDataSet, IRowFetcher)
  private
    FParts: Integer;
    procedure AddPart;
  public
    function  SourceEOF: Boolean;
    procedure FetchNext;
    procedure FetchAll;
  end;

procedure TPartDataSet.AddPart;
begin
  DisableControls;
  try
    var Row := RecNo;
    for var I := 1 to 30 do
      AppendRecord([FParts * 30 + I]);
    Inc(FParts);
    if Row > 0 then
      RecNo := Row;
  finally
    EnableControls;
  end;
end;

function TPartDataSet.SourceEOF: Boolean;
begin
  Result := FParts = 3;
end;

procedure TPartDataSet.FetchNext;
begin
  AddPart;
end;

procedure TPartDataSet.FetchAll;
begin
  while not SourceEOF do
    AddPart;
end;

procedure TGridKeyTests.TearDown;
begin
  inherited;
  FreeAndNil(FSource);
  FreeAndNil(FData);
end;

procedure TGridKeyTests.Told(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FLog := FLog + IntToStr(Key);
  if Assigned(FGrid) then
    FLog := FLog + '@' + IntToStr(FGrid.Row) + (if TGridAccess(FGrid).EditorMode then 'e' else '');
  FLog := FLog + ' ';
  if FLeaves then
    FOther.SetFocus;
  if Byte(Key) in FTaken then
    Key := 0;
end;

function TGridKeyTests.LogOf(AKey: Word; ARepeats: Integer): string;
begin
  FLog := '';
  Press(AKey, ARepeats);
  Pump;
  Result := FLog.Trim;
end;

function TGridKeyTests.Open(AGrid: TGrid): TGrid;
begin
  Result := AGrid;
  FGrid := AGrid;
  AGrid.Parent := Form;
  AGrid.SetBounds(10, 10, 400, 200);
  for var I := 0 to 1 do
    AGrid.Columns.Add.Width := 150;
  AGrid.Options := AGrid.Options - [goReadOnly];
  AGrid.RowCount := 5;
  AGrid.Cells[0, 0] := 'tea';
  AGrid.OnKeyDown := Told;
  FOther := TEdit.Create(Form);
  Place(FOther, 8);
  Form.Show;
  AGrid.SetFocus;
  AGrid.Col := 0;
  AGrid.Row := 0;
  Pump;
end;

procedure TGridKeyTests.Enter_OnceAndFirst;
begin
  var Grid := Open(TGrid.Create(Form));
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsTrue(Grid.EditorMode, 'then the grid opens the cell');
  Chk.AreEqual(0, Oks);
end;

procedure TGridKeyTests.Enter_Taken;
begin
  var Grid := Open(TGrid.Create(Form));
  FTaken := [VK_RETURN];
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsFalse(Grid.EditorMode, 'it ends there');
  Chk.AreEqual(0, Oks, 'nor the default button');
end;

procedure TGridKeyTests.Enter_HandlerLeaves;
begin
  var Grid := Open(TGrid.Create(Form));
  FLeaves := True;
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsFalse(Grid.EditorMode);
  Chk.IsTrue(FOther.Focused, 'the grid does not take the focus back');
end;

procedure TGridKeyTests.Enter_Held;
begin
  Open(TGrid.Create(Form));
  FTaken := [VK_RETURN];
  Chk.AreEqual('13@0 13@0 13@0', LogOf(VK_RETURN, 2), 'each repeat is a key');
end;

procedure TGridKeyTests.Enter_ReadOnly;
begin
  var Grid := Open(TGrid.Create(Form));
  Grid.Options := Grid.Options + [goReadOnly];
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsFalse(Grid.EditorMode);
end;

procedure TGridKeyTests.Enter_KeyEntry;
begin
  var Grid := Open(TGrid.Create(Form));
  Form.KeyEntry := keOn;
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsTrue(Grid.EditorMode);
end;

procedure TGridKeyTests.Enter_SaysWhatTheCellHolds;
begin
  var Grid := Open(TGrid.Create(Form));
  Grid.EditorMode := True;
  Pump;
  Say('7');
  { the cell takes the text; the next Enter is the program's }
  Chk.AreEqual('', LogOf(VK_RETURN));
  Chk.AreEqual('7', Grid.Cells[0, 0]);
  FTaken := [VK_RETURN];
  Chk.AreEqual('13@' + IntToStr(Grid.Row), LogOf(VK_RETURN));
end;

procedure TGridKeyTests.Editor_KeysAreItsOwn;
begin
  var Grid := Open(TGrid.Create(Form));
  Grid.EditorMode := True;
  Pump;
  Say('7');
  for var Key in [VK_LEFT, VK_DELETE, VK_F6, VK_ESCAPE] do
    Chk.AreEqual('', LogOf(Key), IntToStr(Key));
  Chk.IsFalse(Grid.EditorMode);
  Chk.AreEqual('tea', Grid.Cells[0, 0]);
end;

procedure TGridKeyTests.Keys_EachOnce;
begin
  var Grid := Open(TGrid.Create(Form));
  Chk.AreEqual('40@0', LogOf(VK_DOWN), 'told on the row it leaves');
  Chk.AreEqual(1, Grid.Row);
  Chk.AreEqual('38@1', LogOf(VK_UP));
  Chk.AreEqual(0, Grid.Row);
  Chk.AreEqual('46@0', LogOf(VK_DELETE));
  Chk.AreEqual('', Grid.Cells[0, 0]);
  Chk.AreEqual('117@0', LogOf(VK_F6), 'a key the grid has no use for');
  HoldKey(VK_CONTROL, True);
  Chk.AreEqual('65@0', LogOf(Ord('A')));
  HoldKey(VK_CONTROL, False);
  Chk.AreEqual('113@0', LogOf(VK_F2));
  Chk.IsTrue(Grid.EditorMode);
end;

procedure TGridKeyTests.Keys_Taken;
begin
  var Grid := Open(TGrid.Create(Form));
  FTaken := [VK_DOWN, VK_DELETE, VK_F2];
  Chk.AreEqual('40@0', LogOf(VK_DOWN));
  Chk.AreEqual(0, Grid.Row);
  Chk.AreEqual('46@0', LogOf(VK_DELETE));
  Chk.AreEqual('tea', Grid.Cells[0, 0]);
  Chk.AreEqual('113@0', LogOf(VK_F2));
  Chk.IsFalse(Grid.EditorMode);
end;

procedure TGridKeyTests.Band_Same;
begin
  var Grid := Open(TBandGrid.Create(Form));
  Chk.AreEqual('40@0', LogOf(VK_DOWN));
  Chk.AreEqual('13@1', LogOf(VK_RETURN));
  Chk.IsTrue(Grid.EditorMode);
end;

procedure TGridKeyTests.OpenData(AReadOnly: Boolean);
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', ftString, 20);
  FData.Open;
  FData.AppendRecord(['tea']);
  FData.AppendRecord(['rice']);
  FData.First;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
  var Grid := TDBGrid.Create(Form);
  FGrid := Grid;
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 200);
  Grid.DataSource := FSource;
  if AReadOnly then
    Grid.DbOptions := Grid.DbOptions - [dgEditing];
  Grid.OnKeyDown := Told;
  Form.Show;
  Grid.SetFocus;
  Pump;
end;

procedure TGridKeyTests.Data_OnceAndFirst;
begin
  OpenData;
  Chk.AreEqual('40@0', LogOf(VK_DOWN));
  Chk.AreEqual('rice', FData.Fields[0].AsString, 'the record goes with it');
  Chk.AreEqual('38@1', LogOf(VK_UP));
  Chk.AreEqual('tea', FData.Fields[0].AsString);
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsTrue(TGridAccess(FGrid).EditorMode);
  Press(VK_ESCAPE);
  FData.Cancel;
  { Esc is the cancel button's where there is one }
  Cancel.Cancel := False;
  Chk.AreEqual('45@0', LogOf(VK_INSERT), 'also the keys of the data');
  Chk.IsTrue(FData.State = dsInsert);
  FLog := '';
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Length(FLog.Trim.Split([' '])), 'Esc: ' + FLog);
  Chk.IsTrue(FData.State = dsBrowse);
end;

procedure TGridKeyTests.Data_Taken;
begin
  OpenData;
  FTaken := [VK_DOWN, VK_INSERT, VK_DELETE, VK_RETURN];
  LogOf(VK_DOWN);
  Chk.AreEqual('tea', FData.Fields[0].AsString);
  LogOf(VK_INSERT);
  Chk.IsTrue(FData.State = dsBrowse);
  HoldKey(VK_CONTROL, True);
  Chk.AreEqual('46@0', LogOf(VK_DELETE));
  HoldKey(VK_CONTROL, False);
  Chk.AreEqual(2, FData.RecordCount, 'a program that asks before it deletes');
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsFalse(TGridAccess(FGrid).EditorMode);
end;

procedure TGridKeyTests.Data_ReadOnly;
begin
  OpenData(True);
  Chk.AreEqual('13@0', LogOf(VK_RETURN));
  Chk.IsFalse(TGridAccess(FGrid).EditorMode);
end;

procedure TGridKeyTests.Data_ReadInParts;
begin
  var Table := TPartDataSet.Create(nil);
  FData := Table;
  Table.FieldDefs.Add('ID', ftInteger);
  Table.CreateDataSet;
  Table.AddPart;
  Table.First;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := Table;
  var Grid := TDBGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 200);
  Grid.DataSource := FSource;
  Grid.DbOptions := Grid.DbOptions - [dgEditing];  // no row for a new record
  Form.Show;
  Pump;
  Chk.AreEqual(30, Table.RecordCount, 'the end is not near');
  for var I := 1 to 20 do
  begin
    Table.Last;
    Pump;
  end;
  Chk.AreEqual(90, Table.RecordCount, 'every part was read');
  Chk.AreEqual(90, Grid.RowCount);
end;

procedure TGridKeyTests.Data_ReadAllAtOnce;
begin
  var Table := TPartDataSet.Create(nil);
  FData := Table;
  Table.FieldDefs.Add('ID', ftInteger);
  Table.CreateDataSet;
  Table.AddPart;
  Table.First;
  FetchAllRows(Table);
  Chk.AreEqual(90, Table.RecordCount);
  Chk.AreEqual(1, Table.RecNo);
end;

procedure TGridKeyTests.Data_SelectedField;
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', ftString, 20);
  FData.AddField('Price', ftInteger);
  FData.AddField('Note', ftString, 20);
  FData.Open;
  FData.AppendRecord(['tea', 3, 'n']);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
  var Grid := TDBGrid.Create(Form);
  FGrid := Grid;
  Grid.Parent := Form;
  Chk.IsTrue(Grid.SelectedField = nil, 'no data');
  Grid.DataSource := FSource;
  Form.Show;
  Pump;
  Grid.SelectedField := FData.FieldByName('Price');
  Chk.AreEqual('Price', Grid.SelectedField.FieldName);
  Press(VK_RIGHT);
  Grid.SelectedField := nil;
  Chk.IsTrue(Grid.SelectedField <> nil, 'nil moves nothing');
end;

procedure TGridKeyTests.Data_ReadOnlyGrid;
begin
  OpenData;
  var Grid := TDBGrid(FGrid);
  Chk.IsFalse(Grid.ReadOnly);
  Grid.ReadOnly := True;
  Chk.IsTrue(goReadOnly in Grid.Options);
  Press(VK_F2);
  Chk.IsFalse(TGridAccess(FGrid).EditorMode, 'no editor');
  Grid.Options := Grid.Options - [goReadOnly];
  Chk.IsFalse(Grid.ReadOnly);
  Press(VK_F2);
  Chk.IsTrue(TGridAccess(FGrid).EditorMode);
  Press(VK_ESCAPE);
end;

procedure TGridKeyTests.Vertical_Same;
begin
  { it leaves Enter to a default button }
  Ok.Default := False;
  var Grid := TVerticalGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 200);
  Grid.Rows.AddRow('One');
  Grid.Rows.AddRow('Two');
  Grid.RecordCount := 1;
  Grid.OnKeyDown := Told;
  Form.Show;
  Grid.SetFocus;
  Grid.Row := 0;
  Pump;
  Chk.AreEqual('40', LogOf(VK_DOWN));
  Chk.AreEqual(1, Grid.Row);
  FTaken := [VK_UP, VK_RETURN];
  Chk.AreEqual('38', LogOf(VK_UP));
  Chk.AreEqual(1, Grid.Row);
  Chk.AreEqual('13', LogOf(VK_RETURN));
  Chk.IsFalse(Grid.IsEditing);
  FTaken := [];
  Chk.AreEqual('13', LogOf(VK_RETURN));
  Chk.IsTrue(Grid.IsEditing);
end;

procedure TGridKeyTests.Pivot_Same;
begin
  Ok.Default := False;
  var Grid := TPivotGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 200);
  Grid.OnKeyDown := Told;
  Form.Show;
  Grid.SetFocus;
  Pump;
  Chk.AreEqual('40', LogOf(VK_DOWN));
  Chk.AreEqual('34', LogOf(VK_NEXT));
  Chk.AreEqual('13', LogOf(VK_RETURN));
end;

procedure TGridKeyTests.Sheet_Once;
begin
  var Grid := TSheetGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 400, 200);
  Grid.OnKeyDown := Told;
  Form.Show;
  Grid.SetFocus;
  Pump;
  FTaken := [VK_RETURN];
  Chk.AreEqual('13', LogOf(VK_RETURN));
end;

initialization
  RegisterTest(TGridKeyTests);

end.
