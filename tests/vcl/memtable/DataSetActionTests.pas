{ TDataSetAction: the data set it is for (its DataSource, the focused data control's, the only one of the form), what is
  enabled in each state, and what each command does - on a table in a real database. }
unit DataSetActionTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Winapi.Windows,
  Data.DB,
  fpcunit,
  testregistry,
  OwnDesktop,
  Data.Sql.Components,
  Vcl.WinControls,
  Vcl.ActionList,
  Vcl.StdActns,
  Vcl.DBActns,
  Vcl.DataControls,
  Vcl.DbNavigator,
  Vcl.MemTable,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  TDataSetActionTests = class(TTestCase)
  private
    FForm: TForm;
    FList: TActionList;
    FDatabase: TDatabase;
    FQuery: TQuery;
    FSource, FOther: TDataSource;
    FTable: TMemTable;
    FName, FPrice, FOtherName: TDBEdit;
    FPlain: TEdit;
    function NewAction(ACommand: TDataSetCommand; ASource: TDataSource = nil): TDataSetAction;
    function NewDataEdit(ASource: TDataSource; const AField: string; ATop: Integer): TDBEdit;
    function Enabled(ACommand: TDataSetCommand; ASource: TDataSource): Boolean;
    function Stored: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure Moves;
    procedure States_AsTheNavigator;
    procedure EditPostCancel;
    procedure Closed_NothingIsEnabled;
    procedure Focused_ControlsSource;
    procedure OneSource_WithoutTheFocus;
    procedure TwoSources_NoneIsTaken;
    procedure Delete_NeedsAChosenOne;
    procedure SourceFreed_IsForgotten;
    procedure Cached_SavedTogether;
    procedure Cached_DroppedTogether;
    procedure WriteThrough_HasNothingToSave;
    procedure MemTable_SavesThroughItsQuery;
    procedure ButtonGetsTheWords;
  end;

implementation

procedure TDataSetActionTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'Moves,States_AsTheNavigator,EditPostCancel,Closed_NothingIsEnabled,Focused_ControlsSource,' +
    'OneSource_WithoutTheFocus,TwoSources_NoneIsTaken,Delete_NeedsAChosenOne,SourceFreed_IsForgotten,Cached_SavedTogether,' +
    'Cached_DroppedTogether,WriteThrough_HasNothingToSave,MemTable_SavesThroughItsQuery,ButtonGetsTheWords') then
    inherited RunBare;
end;

function TDataSetActionTests.NewDataEdit(ASource: TDataSource; const AField: string; ATop: Integer): TDBEdit;
begin
  Result := TDBEdit.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(10, ATop, 150, 26);
  Result.DataSource := ASource;
  Result.DataField := AField;
end;

procedure TDataSetActionTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name VARCHAR(20), price INTEGER)');
  FDatabase.Connection.Execute('INSERT INTO goods VALUES (1, ''one'', 10), (2, ''two'', 20), (3, ''three'', 30)');
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FList := TActionList.Create(FForm);
  FQuery := TQuery.Create(FForm);
  FQuery.Database := FDatabase;
  FQuery.SQL.Text := 'SELECT * FROM goods ORDER BY id';
  FQuery.TableName := 'goods';
  FQuery.KeyFields := 'id';
  FQuery.CachedUpdates := True;
  FQuery.Open;
  FTable := TMemTable.Create(FForm);
  FTable.FieldDefs.Add('name', ftString, 20);
  FTable.CreateTable;
  FTable.Open;
  FTable.AppendRecord(['a']);
  FTable.AppendRecord(['b']);
  FTable.First;
  FSource := TDataSource.Create(FForm);
  FSource.DataSet := FQuery;
  FOther := TDataSource.Create(FForm);
  FOther.DataSet := FTable;
  FName := NewDataEdit(FSource, 'name', 10);
  FPrice := NewDataEdit(FSource, 'price', 50);
  FPlain := TEdit.Create(FForm);
  FPlain.Parent := FForm;
  FPlain.SetBounds(10, 90, 150, 26);
  FForm.Show;
  SetActiveWindow(FForm.Handle);
end;

procedure TDataSetActionTests.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDatabase);
end;

function TDataSetActionTests.NewAction(ACommand: TDataSetCommand; ASource: TDataSource): TDataSetAction;
begin
  Result := TDataSetAction.Create(FForm);
  Result.ActionList := FList;
  Result.Command := ACommand;
  Result.DataSource := ASource;
  { nothing asks in a test }
  Result.Confirm := False;
end;

function TDataSetActionTests.Enabled(ACommand: TDataSetCommand; ASource: TDataSource): Boolean;
begin
  var Action := NewAction(ACommand, ASource);
  Action.Update;
  Result := Action.Enabled;
  Action.Free;
end;

function TDataSetActionTests.Stored: string;
begin
  Result := '';
  var Look := autofree TQuery.Create(nil);
  Look.Database := FDatabase;
  Look.SQL.Text := 'SELECT name FROM goods ORDER BY id';
  Look.Open;
  while not Look.Eof do
  begin
    Result := Result + Look.Fields[0].AsString + ' ';
    Look.Next;
  end;
end;

procedure TDataSetActionTests.Moves;
begin
  NewAction(daNext, FSource).Execute;
  AssertEquals('next', 2, FQuery.FieldByName('id').AsInteger);
  NewAction(daLast, FSource).Execute;
  AssertEquals('last', 3, FQuery.FieldByName('id').AsInteger);
  NewAction(daPrior, FSource).Execute;
  AssertEquals('prior', 2, FQuery.FieldByName('id').AsInteger);
  NewAction(daFirst, FSource).Execute;
  AssertEquals('first', 1, FQuery.FieldByName('id').AsInteger);
  AssertFalse('first of the first', Enabled(daPrior, FSource));
end;

procedure TDataSetActionTests.States_AsTheNavigator;
begin
  { browsing in the middle, editing, inserting }
  for var Stage := 0 to 2 do
  begin
    case Stage of
      0: FQuery.Next;
      1: FQuery.Edit;
      2: begin FQuery.Cancel; FQuery.Insert; end;
    end;
    var Seen := '';
    for var Command := daFirst to daCancelUpdates do
      Seen := Seen + (if Enabled(Command, FSource) then '1' else '0');
    var Expected := if Stage = 0 then '111111100100' else '111111011010';
    AssertEquals('stage ' + IntToStr(Stage), Expected.Substring(4), Seen.Substring(4));
  end;
end;

procedure TDataSetActionTests.EditPostCancel;
begin
  NewAction(daEdit, FSource).Execute;
  AssertTrue('editing', FQuery.State = dsEdit);
  FQuery.FieldByName('name').AsString := 'uno';
  NewAction(daCancel, FSource).Execute;
  AssertEquals('cancelled', 'one', FQuery.FieldByName('name').AsString);
  NewAction(daInsert, FSource).Execute;
  AssertTrue('inserting', FQuery.State = dsInsert);
  FQuery.FieldByName('id').AsInteger := 9;
  NewAction(daPost, FSource).Execute;
  AssertTrue('posted', FQuery.State = dsBrowse);
  AssertEquals('four', 4, FQuery.RecordCount);
end;

procedure TDataSetActionTests.Closed_NothingIsEnabled;
begin
  FQuery.Close;
  for var Command := daFirst to daCancelUpdates do
    AssertFalse(IntToStr(Ord(Command)), Enabled(Command, FSource));
  FSource.DataSet := nil;
  AssertFalse('no data set', Enabled(daInsert, FSource));
end;

procedure TDataSetActionTests.Focused_ControlsSource;
begin
  FOtherName := NewDataEdit(FOther, 'name', 130);
  FOtherName.SetFocus;
  NewAction(daNext).Execute;
  AssertEquals('the focused one''s', 'b', FTable.Fields[0].AsString);
  AssertEquals('not the other', 1, FQuery.FieldByName('id').AsInteger);
end;

procedure TDataSetActionTests.OneSource_WithoutTheFocus;
begin
  FPlain.SetFocus;
  AssertTrue('two controls of one source are one target', NewAction(daNext).Execute);
  AssertEquals('moved once', 2, FQuery.FieldByName('id').AsInteger);
end;

procedure TDataSetActionTests.TwoSources_NoneIsTaken;
begin
  FOtherName := NewDataEdit(FOther, 'name', 130);
  FPlain.SetFocus;
  AssertFalse('disabled', Enabled(daNext, nil));
  NewAction(daNext).Execute;
  AssertEquals('one stays', 1, FQuery.FieldByName('id').AsInteger);
  AssertEquals('so does the other', 'a', FTable.Fields[0].AsString);
end;

procedure TDataSetActionTests.Delete_NeedsAChosenOne;
begin
  FPlain.SetFocus;
  NewAction(daDelete).Execute;
  AssertEquals('not without the focus', 3, FQuery.RecordCount);
  FName.SetFocus;
  NewAction(daDelete).Execute;
  AssertEquals('with it', 2, FQuery.RecordCount);
end;

procedure TDataSetActionTests.SourceFreed_IsForgotten;
begin
  var Action := NewAction(daNext, FOther);
  FreeAndNil(FOther);
  AssertTrue('forgotten', Action.DataSource = nil);
end;

procedure TDataSetActionTests.Cached_SavedTogether;
begin
  AssertFalse('nothing yet', Enabled(daApplyUpdates, FSource));
  FQuery.Edit;
  FQuery.FieldByName('name').AsString := 'uno';
  FQuery.Post;
  FQuery.Next;
  FQuery.Edit;
  FQuery.FieldByName('name').AsString := 'dos';
  AssertEquals('kept back', 'one two three ', Stored);
  { the record still being typed goes with them }
  NewAction(daApplyUpdates, FSource).Execute;
  AssertEquals('saved', 'uno dos three ', Stored);
  AssertFalse('nothing left', Enabled(daApplyUpdates, FSource));
end;

procedure TDataSetActionTests.Cached_DroppedTogether;
begin
  FQuery.Edit;
  FQuery.FieldByName('name').AsString := 'uno';
  FQuery.Post;
  FQuery.Last;
  FQuery.Delete;
  NewAction(daCancelUpdates, FSource).Execute;
  AssertEquals('all there', 3, FQuery.RecordCount);
  FQuery.First;
  AssertEquals('as it was', 'one', FQuery.FieldByName('name').AsString);
  AssertFalse('nothing to drop', Enabled(daCancelUpdates, FSource));
end;

procedure TDataSetActionTests.WriteThrough_HasNothingToSave;
begin
  FQuery.CachedUpdates := False;
  FQuery.Edit;
  AssertFalse('while editing', Enabled(daApplyUpdates, FSource));
  FQuery.FieldByName('name').AsString := 'uno';
  FQuery.Post;
  AssertFalse('after the post', Enabled(daApplyUpdates, FSource));
  AssertFalse('nothing to drop', Enabled(daCancelUpdates, FSource));
  AssertEquals('stored at once', 'uno two three ', Stored);
end;

procedure TDataSetActionTests.MemTable_SavesThroughItsQuery;
begin
  var Table := TMemTable.Create(FForm);
  Table.Data := FQuery.Data;
  FOther.DataSet := Table;
  Table.First;
  Table.Edit;
  Table.FieldByName('name').AsString := 'uno';
  Table.Post;
  AssertFalse('nowhere to save', Enabled(daApplyUpdates, FOther));
  Table.UpdateDataSet := FQuery;
  AssertTrue('the query', Enabled(daApplyUpdates, FOther));
  NewAction(daApplyUpdates, FOther).Execute;
  AssertEquals('saved', 'uno two three ', Stored);
end;

procedure TDataSetActionTests.ButtonGetsTheWords;
begin
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  var Action := TDataSetAction.Bind(Button, FSource, daPost);
  AssertTrue('a caption', (Action.Caption <> '') and (Button.Caption = Action.Caption));
  AssertEquals('an icon', 'check', Action.ImageName);
  AssertTrue('it asks', Action.Confirm);
end;

initialization
  RegisterTest(TDataSetActionTests);

end.
