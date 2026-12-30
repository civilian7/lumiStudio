{ What Delphi's programs rely on at a data control and around it: Esc brings the field's value back, a field takes no more
  than it can keep, a disabled field takes no keys, and a grid's OnKeyPress sees what is typed into its cells. }
unit DataFieldKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Data.DB,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.Controls,
  Vcl.MemTable,
  Vcl.DataControls,
  Vcl.DBGrids,
  Vcl.Edit,
  Vcl.UpDown,
  Vcl.ListBox;
{$ENDREGION}

type
  TListAccess = class(TListBox);

  TDataFieldKeyTests = class(TKeyTestCase)
  private
    FTable: TMemTable;
    FSource: TDataSource;
    FSeen: string;
    FRefuse: Char;
    FDataChanges, FScrolls: Integer;
    FPicked: Integer;
    procedure Pressed(Sender: TObject; var Key: Char);
    procedure DataChanged(Sender: TObject; Field: TField);
    procedure Scrolled(DataSet: TDataSet);
    procedure Checked(ASender: TObject; AIndex: Integer);
    function  Bound(const AField: string; ARow: Integer): TDBEdit;
    function  NewGrid: TDBGrid;
  protected
    procedure SetUp; override;
  published
    procedure Esc_BringsTheValueBack;
    procedure Esc_CancelButtonIsFirst;
    procedure Length_StopsAtTheField;
    procedure Length_OwnLimitStays;
    procedure Number_TakesNoLetters;
    procedure Disabled_TakesNoKeys;
    procedure Browsing_FieldRefusesAValue;
    procedure ReadOnly_FieldRefusesAValue;
    procedure ReadOnly_DefaultValueComes;
    procedure ReadOnly_KeyIsLookedFor;
    procedure NewRecordGivenUp_Scrolls;
    procedure Grid_KeyPressSeesTheCell;
    procedure Grid_KeyPressRefuses;
    procedure Grid_DrawingIsNoDataChange;
    procedure Grid_PageDownStopsAtARecord;
    procedure UpDown_FollowsWhatIsTyped;
    procedure UpDown_ArrowsOfItsField;
    procedure CheckBox_PicksItsLine;
  end;

implementation

procedure TDataFieldKeyTests.SetUp;
begin
  inherited;
  { without it Esc has nobody else }
  Cancel.Cancel := False;
  FSeen := '';
  FRefuse := #0;
  FTable := TMemTable.Create(Form);
  FTable.FieldDefs.Add('Name', ftWideString, 5);
  FTable.FieldDefs.Add('Amount', ftInteger);
  FTable.FieldDefs.Add('Note', ftWideMemo);
  FTable.FieldDefs.Add('Price', ftFloat);
  FTable.CreateDataSet;
  FTable.AppendRecord(['one', 1]);
  FTable.AppendRecord(['two', 2]);
  FTable.AppendRecord(['three', 3]);
  FTable.First;
  FSource := TDataSource.Create(Form);
  FSource.DataSet := FTable;
end;

procedure TDataFieldKeyTests.Pressed(Sender: TObject; var Key: Char);
begin
  FSeen := FSeen + Key;
  if Key = FRefuse then
    Key := #0;
end;

procedure TDataFieldKeyTests.DataChanged(Sender: TObject; Field: TField);
begin
  Inc(FDataChanges);
end;

procedure TDataFieldKeyTests.Scrolled(DataSet: TDataSet);
begin
  Inc(FScrolls);
end;

procedure TDataFieldKeyTests.Checked(ASender: TObject; AIndex: Integer);
begin
  FPicked := TListBox(ASender).ItemIndex;
end;

function TDataFieldKeyTests.Bound(const AField: string; ARow: Integer): TDBEdit;
begin
  Result := TDBEdit.Create(Form);
  Place(Result, ARow);
  Result.DataSource := FSource;
  Result.DataField := AField;
end;

function TDataFieldKeyTests.NewGrid: TDBGrid;
begin
  Result := TDBGrid.Create(Form);
  Place(Result, 0);
  Result.SetBounds(10, 10, 400, 250);
  Result.DataSource := FSource;
  Form.Show;
  Result.SetFocus;
  Pump;
end;

procedure TDataFieldKeyTests.Esc_BringsTheValueBack;
begin
  var Name := Bound('Name', 0);
  Form.Show;
  Name.SetFocus;
  Say('x');
  Chk.AreEqual('x', Name.Text);
  Press(VK_ESCAPE);
  Chk.AreEqual('one', Name.Text);
  FTable.Post;
  Chk.AreEqual('one', FTable.FieldByName('Name').AsString);
end;

procedure TDataFieldKeyTests.Esc_CancelButtonIsFirst;
begin
  Cancel.Cancel := True;
  var Name := Bound('Name', 0);
  Form.Show;
  Name.SetFocus;
  Say('x');
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TDataFieldKeyTests.Length_StopsAtTheField;
begin
  var Name := Bound('Name', 0);
  Form.Show;
  Name.SetFocus;
  Say('abcdefgh');
  Chk.AreEqual('abcde', Name.Text);
  { another field: its own size, or none }
  Name.DataField := 'Amount';
  Chk.AreEqual(0, Name.MaxLength);
end;

procedure TDataFieldKeyTests.Length_OwnLimitStays;
begin
  var Name := Bound('Name', 0);
  Name.MaxLength := 3;
  FTable.Next;
  Chk.AreEqual(3, Name.MaxLength);
end;

procedure TDataFieldKeyTests.Number_TakesNoLetters;
begin
  var Amount := Bound('Amount', 0);
  Form.Show;
  Amount.SetFocus;
  Say('a');
  Chk.AreEqual('1', Amount.Text);
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit begins');
  Say('27');
  Chk.AreEqual('27', Amount.Text);
end;

procedure TDataFieldKeyTests.Disabled_TakesNoKeys;
begin
  var Name := Bound('Name', 0);
  Form.Show;
  Name.SetFocus;
  Name.Enabled := False;
  Say('x');
  Press(VK_DELETE);
  Chk.AreEqual('one', Name.Text);
  Name.Enabled := True;
  Say('x');
  Chk.AreEqual('x', Name.Text, 'enabled again');
end;

procedure TDataFieldKeyTests.Browsing_FieldRefusesAValue;
begin
  Chk.WillRaise(procedure begin FTable.FieldByName('Name').AsString := 'x'; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Amount').Clear; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Note').AsString := 'x'; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Note').Clear; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Price').AsCurrency := 1; end, EDatabaseError);
  Chk.AreEqual('one', FTable.FieldByName('Name').AsString);
end;

procedure TDataFieldKeyTests.ReadOnly_FieldRefusesAValue;
begin
  for var Name in ['Name', 'Amount', 'Note', 'Price'] do
    FTable.FieldByName(Name).ReadOnly := True;
  FTable.Edit;
  Chk.WillRaise(procedure begin FTable.FieldByName('Name').AsString := 'x'; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Amount').Clear; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Note').AsString := 'x'; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FieldByName('Price').AsCurrency := 1; end, EDatabaseError);
  Chk.AreEqual('one', FTable.FieldByName('Name').AsString);
  FTable.FieldByName('Name').ReadOnly := False;
  FTable.FieldByName('Name').AsString := 'x';
  FTable.Post;
  Chk.AreEqual('x', FTable.FieldByName('Name').AsString);
end;

procedure TDataFieldKeyTests.ReadOnly_DefaultValueComes;
begin
  var Amount := FTable.FieldByName('Amount');
  Amount.DefaultExpression := '7';
  Amount.ReadOnly := True;
  FTable.Append;
  Chk.AreEqual(7, Amount.AsInteger);
  FTable.FieldByName('Name').AsString := 'four';
  FTable.Post;
  Chk.AreEqual(7, FTable.Lookup('Name', 'four', 'Amount'));
end;

procedure TDataFieldKeyTests.ReadOnly_KeyIsLookedFor;
begin
  var Amount := FTable.FieldByName('Amount');
  Amount.ReadOnly := True;
  FTable.IndexFieldNames := 'Amount';
  FTable.SetKey;
  Amount.AsInteger := 2;
  Chk.IsTrue(FTable.GotoKey);
  Chk.AreEqual('two', FTable.FieldByName('Name').AsString);
end;

procedure TDataFieldKeyTests.NewRecordGivenUp_Scrolls;
begin
  FTable.Append;
  FTable.AfterScroll := Scrolled;
  FScrolls := 0;
  FTable.Cancel;
  Chk.AreEqual(1, FScrolls, 'the record before is current again');
  FTable.Edit;
  FTable.Cancel;
  Chk.AreEqual(1, FScrolls, 'an edit given up stays where it is');
end;

procedure TDataFieldKeyTests.Grid_KeyPressSeesTheCell;
begin
  var Grid := NewGrid;
  Grid.OnKeyPress := Pressed;
  Say('abc');
  Chk.AreEqual('abc', FSeen, 'each once');
  Press(VK_RETURN);
  Chk.AreEqual('abc', FTable.Lookup('Amount', 1, 'Name'));
end;

procedure TDataFieldKeyTests.Grid_KeyPressRefuses;
begin
  var Grid := NewGrid;
  Grid.OnKeyPress := Pressed;
  FRefuse := 'a';
  Say('a');
  Chk.IsFalse(Grid.EditorMode, 'no editor opens');
  Say('bac');
  Press(VK_RETURN);
  Chk.AreEqual('bc', FTable.Lookup('Amount', 1, 'Name'));
end;

procedure TDataFieldKeyTests.Grid_DrawingIsNoDataChange;
begin
  var Grid := NewGrid;
  FSource.OnDataChange := DataChanged;
  FDataChanges := 0;
  FTable.Next;
  Grid.Repaint;
  Pump;
  Chk.AreEqual(1, FDataChanges);
end;

procedure TDataFieldKeyTests.Grid_PageDownStopsAtARecord;
begin
  var Grid := NewGrid;
  Press(VK_NEXT);
  Chk.AreEqual(3, FTable.RecNo);
  Chk.AreEqual(2, Grid.Row);
end;

procedure TDataFieldKeyTests.UpDown_FollowsWhatIsTyped;
begin
  var Field := TEdit.Create(Form);
  Place(Field, 0);
  var Steps := TUpDown.Create(Form);
  Place(Steps, 1);
  Steps.Associate := Field;
  Form.Show;
  Field.SetFocus;
  Field.SelectAll;
  Say('50');
  Chk.AreEqual(50, Steps.Position);
  Steps.Position := 0;
  Chk.AreEqual('0', Field.Text);
  Field.Text := '80';
  Steps.Max := 60;
  Chk.AreEqual('60', Field.Text);
end;

procedure TDataFieldKeyTests.UpDown_ArrowsOfItsField;
begin
  var Field := TEdit.Create(Form);
  Place(Field, 0);
  var Steps := TUpDown.Create(Form);
  Place(Steps, 1);
  Steps.Associate := Field;
  Form.Show;
  Field.SetFocus;
  Press(VK_UP);
  Press(VK_UP);
  Press(VK_DOWN);
  Chk.AreEqual('1', Field.Text);
  Steps.Free;
  Press(VK_UP);
  Chk.AreEqual('1', Field.Text, 'it is gone');
end;

procedure TDataFieldKeyTests.CheckBox_PicksItsLine;
begin
  var List := TListAccess(TListBox.Create(Form));
  Place(List, 0);
  List.SetBounds(10, 10, 200, 150);
  List.ShowCheckBoxes := True;
  List.Items.Add('a');
  List.Items.Add('b');
  List.OnCheckClick := Checked;
  Form.Show;
  Pump;
  FPicked := -2;
  List.MouseDown(mbLeft, [ssLeft], 8, List.ItemRect(1).Top + 6);
  Chk.AreEqual(1, FPicked);
  Chk.IsTrue(List.Items[1].Checked);
end;

initialization
  RegisterTest(TDataFieldKeyTests);

end.
