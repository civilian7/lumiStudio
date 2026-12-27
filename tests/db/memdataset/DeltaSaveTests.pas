/// <summary>The changes of a memory data set saved into a table (ApplyUpdates), on SQLite in memory.</summary>
unit DeltaSaveTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.Sql.Components;
{$ENDREGION}

type
  TDeltaSaveTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    FTable: TQuery;
    FRows: TMemoryDataSet;
    FAction: TReconcileAction;
    FErrors: TStringList;
    procedure Failed(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction);
    /// <summary>What somebody else does meanwhile.</summary>
    procedure Exec(const ASQL: string);
    procedure Load;
    procedure Go(AId: Int64);
    procedure Change(AId: Int64; const AField: string; const AValue: Variant);
    procedure Add(AId: Int64; const AName: string);
    function Saved(const ASQL: string = 'SELECT id, name, price FROM goods ORDER BY id'): string;
    function ErrorOf(const ACall: TProc): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AllKinds_AreSaved;
    procedure RowBeingEdited_IsSaved;
    procedure NoTarget_Raises;
    procedure FreedTarget_IsForgotten;
    procedure ItselfAsTarget_Raises;
    procedure FirstError_KeepsEveryChange;
    procedure TooManyErrors_KeepEveryChange;
    procedure SavedInPart_KeepsOnlyTheFailed;
    procedure NoLimit_SavesWhatItCan;
    procedure SavedInPart_DeletedRowsGo;
    procedure Cancelled_TakesTheOldValues;
    procedure Cancelled_BringsBackTheDeleted;
    procedure ChangedByAnother_IsTold;
    procedure ChangedByAnother_OtherFieldIsKept;
    procedure ChangedByAnother_WhereAll;
    procedure ChangedByAnother_KeyOnlyOverwrites;
    procedure DeletedByAnother_IsTold;
    procedure DeletedByAnother_IsToldInEveryMode;
    procedure DeletedTwice_IsTold;
    procedure DeletedAfterAChange_WhereAll;
    procedure SameValues_AreNoConflict;
    procedure ChangedKey_IsSaved;
    procedure NullAndEmpty_AreNoConflict;
    procedure NullChangedByAnother_IsTold;
    procedure RealAndDate_CompareAsRead;
    procedure Int64_ComparesExactly;
    procedure GeneratedKeys_ComeBack;
    procedure GeneratedKeys_NotAfterARollback;
    procedure TwoTablesInOneTransaction;
    procedure InATransaction_AllOrNothing;
    procedure InATransaction_SkipsAndSaves;
    procedure Query_KeepsItsChangesWhenNothingIsSaved;
    procedure RolledBackByTheProgram_FromData;
    procedure ClosedTarget_SavesTypes;
    procedure DeltaFromElsewhere_IsSaved;
    procedure CustomSql_IsUsed;
    procedure CustomSql_FindingNoRow_IsTold;
    procedure RowsAffected_WithoutTheTriggers;
    procedure Query_TellsARowThatIsGone;
    procedure ManyRows_AreSaved;
    procedure MergeRows_KeepsTheOriginals;
    procedure RevertRow_OfADeletedRow;
  end;

implementation

procedure TDeltaSaveTests.SetUp;
begin
  FErrors := TStringList.Create;
  FAction := raSkip;
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  Exec('CREATE TABLE goods (id INTEGER PRIMARY KEY, name VARCHAR(20) UNIQUE, price NUMERIC(18,2), rate DOUBLE, made DATETIME, ' +
    'ok BOOLEAN, memo TEXT, pic BLOB)');
  Exec('INSERT INTO goods VALUES (1, ''one'', 10.10, 0.1, ''2026-12-27 10:11:12.345'', 1, ''a'', x''0102'')');
  Exec('INSERT INTO goods VALUES (2, ''two'', 20.20, 0.2, NULL, 0, NULL, NULL)');
  Exec('INSERT INTO goods VALUES (3, ''three'', 30.30, 0.3, NULL, NULL, '''', NULL)');

  FTable := TQuery.Create(nil);
  FTable.Database := FDatabase;
  FTable.TableName := 'goods';
  FTable.KeyFields := 'id';
  FRows := TMemoryDataSet.Create(nil);
  FRows.UpdateDataSet := FTable;
  Load;
end;

procedure TDeltaSaveTests.TearDown;
begin
  FreeAndNil(FRows);
  FreeAndNil(FTable);
  FreeAndNil(FDatabase);
  FreeAndNil(FErrors);
end;

procedure TDeltaSaveTests.Failed(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction);
begin
  FErrors.Add(AError);
  AAction := FAction;
end;

procedure TDeltaSaveTests.Exec(const ASQL: string);
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := ASQL;
  Query.ExecSQL;
end;

procedure TDeltaSaveTests.Load;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := 'SELECT * FROM goods ORDER BY id';
  Query.Open;
  FRows.Data := Query.Data;
  Chk.AreEqual(0, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.Go(AId: Int64);
begin
  Chk.IsTrue(FRows.Locate('id', AId, []), 'row ' + AId.ToString);
end;

procedure TDeltaSaveTests.Change(AId: Int64; const AField: string; const AValue: Variant);
begin
  Go(AId);
  FRows.Edit;
  FRows.FieldByName(AField).Value := AValue;
  FRows.Post;
end;

procedure TDeltaSaveTests.Add(AId: Int64; const AName: string);
begin
  FRows.Append;
  if AId > 0 then
    FRows.FieldByName('id').AsInteger := AId;
  FRows.FieldByName('name').AsString := AName;
  FRows.Post;
end;

function TDeltaSaveTests.Saved(const ASQL: string): string;
begin
  Result := '';
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := ASQL;
  Query.Open;
  while not Query.Eof do
  begin
    for var I := 0 to Query.FieldCount - 1 do
      Result := Result + (if I > 0 then ',' else '') + Query.Fields[I].AsString;
    Result := Result + ' ';
    Query.Next;
  end;
  Result := Result.TrimRight;
end;

function TDeltaSaveTests.ErrorOf(const ACall: TProc): string;
begin
  Result := '';
  try
    ACall();
  except
    on E: Exception do
      Result := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TDeltaSaveTests.AllKinds_AreSaved;
begin
  Change(1, 'name', 'first');
  Go(2);
  FRows.Delete;
  Add(4, 'four');
  Chk.AreEqual(3, FRows.ChangeCount);
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual(0, FRows.ChangeCount);
  Chk.AreEqual('1,first 3,three 4,four', Saved('SELECT id, name FROM goods ORDER BY id'));
  Chk.AreEqual(0, FRows.ApplyUpdates, 'nothing is left to save');
end;

procedure TDeltaSaveTests.RowBeingEdited_IsSaved;
begin
  Go(1);
  FRows.Edit;
  FRows.FieldByName('name').AsString := 'first';
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.IsTrue(FRows.State = dsBrowse);
  Chk.AreEqual('first', Saved('SELECT name FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.NoTarget_Raises;
begin
  Change(1, 'name', 'first');
  FRows.UpdateDataSet := nil;
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('UpdateDataSet'));
  var Other := autofree TMemoryDataSet.Create(nil);
  FRows.UpdateDataSet := Other;
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('TQuery'));
  Chk.AreEqual(1, FRows.ChangeCount);
  FRows.UpdateDataSet := nil;
end;

procedure TDeltaSaveTests.FreedTarget_IsForgotten;
begin
  FreeAndNil(FTable);
  Chk.IsTrue(FRows.UpdateDataSet = nil);
end;

procedure TDeltaSaveTests.ItselfAsTarget_Raises;
begin
  Chk.WillRaise(procedure begin FRows.UpdateDataSet := FRows; end, EDatabaseError);
end;

procedure TDeltaSaveTests.FirstError_KeepsEveryChange;
begin
  Change(1, 'name', 'first');
  Add(4, 'three');   // the name is there already
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end) <> '');
  Chk.AreEqual(2, FRows.ChangeCount);
  Chk.AreEqual('one two three', Saved('SELECT name FROM goods ORDER BY id'));

  Change(4, 'name', 'four');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('first two three four', Saved('SELECT name FROM goods ORDER BY id'));
end;

procedure TDeltaSaveTests.TooManyErrors_KeepEveryChange;
begin
  FTable.OnReconcileError := Failed;
  Change(1, 'name', 'first');
  Add(4, 'three');
  Chk.AreEqual(1, FRows.ApplyUpdates(0));
  Chk.AreEqual(1, FErrors.Count);
  Chk.AreEqual(2, FRows.ChangeCount);
  Chk.AreEqual('one two three', Saved('SELECT name FROM goods ORDER BY id'));
end;

procedure TDeltaSaveTests.NoLimit_SavesWhatItCan;
begin
  // -1 as Delphi means it: no error stops it, and nothing raises
  Change(1, 'name', 'mine');
  Change(2, 'name', 'mine too');
  Change(3, 'name', 'third');
  Exec('UPDATE goods SET name = ''theirs'' WHERE id = 1');
  Exec('DELETE FROM goods WHERE id = 2');
  Chk.AreEqual(2, FRows.ApplyUpdates(-1));
  Chk.AreEqual('1,theirs 3,third', Saved('SELECT id, name FROM goods ORDER BY id'));
  Chk.AreEqual(2, FRows.ChangeCount);
  Go(3);
  Chk.IsTrue(FRows.UpdateStatus = usUnmodified);
  Chk.AreEqual(2, FRows.ApplyUpdates(-1), 'the two are tried again');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'), 'without a number the first one raises');
end;

procedure TDeltaSaveTests.SavedInPart_KeepsOnlyTheFailed;
begin
  FTable.OnReconcileError := Failed;
  Change(1, 'name', 'first');
  Add(4, 'three');
  Add(5, 'five');
  Chk.AreEqual(1, FRows.ApplyUpdates(10));
  Chk.AreEqual('first two three five', Saved('SELECT name FROM goods ORDER BY id'));
  Chk.AreEqual(1, FRows.ChangeCount, 'the row that failed');
  Go(4);
  Chk.IsTrue(FRows.UpdateStatus = usInserted);

  Change(4, 'name', 'four');
  Chk.AreEqual(0, FRows.ApplyUpdates(10), 'the saved rows are not sent again');
  Chk.AreEqual('first two three four five', Saved('SELECT name FROM goods ORDER BY id'));
end;

procedure TDeltaSaveTests.SavedInPart_DeletedRowsGo;
begin
  FTable.OnReconcileError := Failed;
  Go(1);
  FRows.Delete;
  Change(3, 'name', 'two');    // refused: the name is there
  Change(2, 'price', 25);
  Chk.AreEqual(1, FRows.ApplyUpdates(10));
  Chk.AreEqual('2,two,25 3,three,30.3', Saved);
  Chk.AreEqual(1, FRows.ChangeCount);
  Go(3);
  Chk.IsTrue(FRows.UpdateStatus = usModified);
  Chk.AreEqual('three', VarToStr(FRows.FieldByName('name').OldValue));
  FRows.CancelUpdates;
  Go(3);
  Chk.AreEqual('three', FRows.FieldByName('name').AsString);
  Chk.AreEqual(2, FRows.RecordCount);
end;

procedure TDeltaSaveTests.Cancelled_TakesTheOldValues;
begin
  FTable.OnReconcileError := Failed;
  FAction := raCancel;
  Change(1, 'name', 'two');
  Add(4, 'three');
  Add(5, 'five');
  Chk.AreEqual(2, FRows.ApplyUpdates(10));
  Chk.AreEqual(0, FRows.ChangeCount);
  Go(1);
  Chk.AreEqual('one', FRows.FieldByName('name').AsString);
  Chk.IsFalse(FRows.Locate('id', 4, []));
  Chk.AreEqual(4, FRows.RecordCount);
end;

procedure TDeltaSaveTests.Cancelled_BringsBackTheDeleted;
begin
  Exec('CREATE TABLE sold (goods_id INTEGER REFERENCES goods(id))');
  Exec('PRAGMA foreign_keys = ON');
  Exec('INSERT INTO sold VALUES (2)');
  FTable.OnReconcileError := Failed;
  FAction := raCancel;
  Go(2);
  FRows.Delete;
  Chk.AreEqual(1, FRows.ApplyUpdates(10));
  Go(2);
  Chk.AreEqual(0, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.ChangedByAnother_IsTold;
begin
  Change(1, 'price', 11);
  Exec('UPDATE goods SET price = 99 WHERE id = 1');
  var Told := ErrorOf(procedure begin FRows.ApplyUpdates; end);
  Chk.IsTrue(Told.StartsWith('EUpdateConflict') and Told.Contains('id=1') and Told.Contains('price') and Told.Contains('99'), Told);
  Chk.AreEqual(1, FRows.ChangeCount);
  Chk.AreEqual('99', Saved('SELECT price FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.ChangedByAnother_OtherFieldIsKept;
begin
  Change(1, 'price', 11);
  Exec('UPDATE goods SET name = ''first'' WHERE id = 1');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('1,first,11', Saved('SELECT id, name, price FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.ChangedByAnother_WhereAll;
begin
  FRows.UpdateMode := upWhereAll;
  Change(1, 'price', 11);
  Change(2, 'price', 22);
  Change(3, 'price', 33);
  Chk.AreEqual(0, FRows.ApplyUpdates, 'every type compares as it was read');
  Load;
  Change(1, 'price', 12);
  Exec('UPDATE goods SET name = ''first'' WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('first'));
end;

procedure TDeltaSaveTests.ChangedByAnother_KeyOnlyOverwrites;
begin
  FRows.UpdateMode := upWhereKeyOnly;
  Change(1, 'price', 11);
  Exec('UPDATE goods SET price = 99 WHERE id = 1');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('11', Saved('SELECT price FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.DeletedByAnother_IsTold;
begin
  Change(1, 'price', 11);
  Exec('DELETE FROM goods WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
  Chk.AreEqual(1, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.DeletedByAnother_IsToldInEveryMode;
begin
  FRows.UpdateMode := upWhereKeyOnly;
  Change(1, 'price', 11);
  Exec('DELETE FROM goods WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
  Chk.AreEqual(1, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.DeletedTwice_IsTold;
begin
  Go(1);
  FRows.Delete;
  Exec('DELETE FROM goods WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
  Chk.AreEqual(1, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.DeletedAfterAChange_WhereAll;
begin
  Go(1);
  FRows.Delete;
  Exec('UPDATE goods SET price = 99 WHERE id = 1');
  FRows.UpdateMode := upWhereAll;
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('99'));
  Chk.AreEqual('3', Saved('SELECT COUNT(*) FROM goods'));
  FRows.UpdateMode := upWhereChanged;
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('2', Saved('SELECT COUNT(*) FROM goods'));
end;

{ a server that counts changed rows, not found ones, says 0 here; SQLite says 1 - the trigger below makes it 0 }
procedure TDeltaSaveTests.SameValues_AreNoConflict;
begin
  Exec('CREATE TRIGGER keeps BEFORE UPDATE ON goods BEGIN SELECT RAISE(IGNORE); END');
  for var Mode in [upWhereChanged, upWhereAll, upWhereKeyOnly] do
  begin
    FRows.UpdateMode := Mode;
    Change(1, 'price', 50 + Ord(Mode));
    Chk.AreEqual(0, FRows.ApplyUpdates, 'the row is there');
    Load;
  end;
end;

procedure TDeltaSaveTests.ChangedKey_IsSaved;
begin
  Change(1, 'id', 7);
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('2,two 3,three 7,one', Saved('SELECT id, name FROM goods ORDER BY id'));
  Change(7, 'id', 8);
  Exec('DELETE FROM goods WHERE id = 7');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
end;

procedure TDeltaSaveTests.NullAndEmpty_AreNoConflict;
begin
  Change(2, 'memo', 'x');
  Change(3, 'memo', 'y');
  Change(1, 'memo', Null);
  Change(1, 'made', Null);
  Change(2, 'ok', True);
  Change(1, 'rate', 0.7);
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('1, 2,x 3,y', Saved('SELECT id, memo FROM goods ORDER BY id'));
end;

procedure TDeltaSaveTests.NullChangedByAnother_IsTold;
begin
  Change(2, 'memo', 'mine');
  Exec('UPDATE goods SET memo = ''theirs'' WHERE id = 2');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('theirs'));
  Chk.AreEqual('theirs', Saved('SELECT memo FROM goods WHERE id = 2'));
  Exec('UPDATE goods SET memo = NULL WHERE id = 2');
  Chk.AreEqual(0, FRows.ApplyUpdates, 'and it is saved when it is as it was');

  Change(1, 'memo', 'mine');
  Exec('UPDATE goods SET memo = NULL WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
end;

procedure TDeltaSaveTests.RealAndDate_CompareAsRead;
begin
  Exec('UPDATE goods SET rate = 1.0 / 3, made = ''2026-12-27 23:59:59.999'' WHERE id = 1');
  Exec('UPDATE goods SET rate = 1e-300, made = ''2026-12-27'' WHERE id = 2');
  Load;
  for var Id := 1 to 2 do
  begin
    Change(Id, 'rate', 5.5);
    Change(Id, 'made', EncodeDate(2027, 1, 1));
  end;
  Chk.AreEqual(0, FRows.ApplyUpdates);

  Load;
  Change(1, 'rate', 6.5);
  Exec('UPDATE goods SET rate = 5.5000000001 WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('rate'));
  FRows.CancelUpdates;
  Change(2, 'made', EncodeDate(2027, 2, 2));
  Exec('UPDATE goods SET made = ''2027-01-01 00:00:01'' WHERE id = 2');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('made'));
end;

procedure TDeltaSaveTests.Int64_ComparesExactly;
begin
  // above 32 bits, and above 2^53, where a Double no longer tells two neighbours apart
  Exec('CREATE TABLE sales (id INTEGER PRIMARY KEY, amount INTEGER, note TEXT)');
  Exec('INSERT INTO sales VALUES (3000000001, 3000000000, NULL), (9007199254740993, 9007199254740993, NULL)');
  FTable.TableName := 'sales';
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := 'SELECT * FROM sales ORDER BY id';
  Query.Open;
  FRows.Data := Query.Data;
  FRows.UpdateMode := upWhereAll;
  Change(3000000001, 'amount', Int64(4000000000));
  Change(9007199254740993, 'note', 'big');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('3000000001,4000000000, 9007199254740993,9007199254740993,big', Saved('SELECT * FROM sales ORDER BY id'));

  Change(9007199254740993, 'amount', Int64(9007199254740995));
  Exec('UPDATE sales SET amount = 9007199254740992 WHERE id = 9007199254740993');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).Contains('9007199254740992'));
  Chk.AreEqual(1, FRows.ChangeCount);
  Exec('UPDATE sales SET amount = 9007199254740993 WHERE id = 9007199254740993');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('9007199254740995', Saved('SELECT amount FROM sales WHERE id = 9007199254740993'));
end;

procedure TDeltaSaveTests.GeneratedKeys_ComeBack;
begin
  Add(0, 'four');
  Add(0, 'five');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual(0, FRows.ChangeCount);
  Chk.IsTrue(FRows.Locate('name', 'four', []));
  Chk.AreEqual(4, FRows.FieldByName('id').AsInteger);
  Chk.IsTrue(FRows.Locate('name', 'five', []));
  Chk.AreEqual(5, FRows.FieldByName('id').AsInteger);
  Change(5, 'name', 'cinq');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('cinq', Saved('SELECT name FROM goods WHERE id = 5'));
end;

procedure TDeltaSaveTests.GeneratedKeys_NotAfterARollback;
begin
  Add(0, 'four');
  Add(0, 'three');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end) <> '');
  Chk.IsTrue(FRows.Locate('name', 'four', []));
  Chk.IsTrue(FRows.FieldByName('id').IsNull, 'the number was rolled back with the row');
end;

procedure TDeltaSaveTests.TwoTablesInOneTransaction;
begin
  Exec('CREATE TABLE sold (id INTEGER PRIMARY KEY, goods_id INTEGER, qty INTEGER)');
  var SoldTable := autofree TQuery.Create(nil);
  SoldTable.Database := FDatabase;
  SoldTable.TableName := 'sold';
  SoldTable.KeyFields := 'id';
  var Sold := autofree TMemoryDataSet.Create(nil);
  Sold.AddField('id', ftInteger);
  Sold.AddField('goods_id', ftInteger);
  Sold.AddField('qty', ftInteger);
  Sold.UpdateDataSet := SoldTable;
  Sold.Open;
  Sold.AppendRecord([1, 1, 5]);
  Change(1, 'price', 11);

  FDatabase.StartTransaction;
  Chk.AreEqual(0, FRows.ApplyUpdates + Sold.ApplyUpdates);
  FDatabase.Commit;
  Chk.AreEqual('1,1,5', Saved('SELECT * FROM sold'));
  Chk.AreEqual('11', Saved('SELECT price FROM goods WHERE id = 1'));
end;

{ the rows are merged when they are saved, before the program commits: what it needs to go back is in Data }
procedure TDeltaSaveTests.InATransaction_AllOrNothing;
begin
  // the first row is saved before the second fails: the program goes on and commits
  for var Limit in [-1, 0] do
  begin
    FRows.CancelUpdates;
    Change(1, 'price', 11);
    Change(2, 'name', 'one');
    FDatabase.StartTransaction;
    Exec('UPDATE goods SET price = price + 1 WHERE id = 3');
    if Limit < 0 then
      Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end) <> '')
    else
      Chk.AreEqual(1, FRows.ApplyUpdates(Limit));
    Chk.IsTrue(FDatabase.InTransaction);
    FDatabase.Commit;
    Chk.AreEqual('10.1 20.2', Saved('SELECT price FROM goods WHERE id < 3 ORDER BY id'));
    Chk.AreEqual(2, FRows.ChangeCount);
  end;
  Chk.AreEqual('32.3', Saved('SELECT price FROM goods WHERE id = 3'), 'what the program did itself stays');

  Change(2, 'name', 'zwei');
  FDatabase.StartTransaction;
  Chk.AreEqual(0, FRows.ApplyUpdates);
  FDatabase.Commit;
  Chk.AreEqual('1,one,11 2,zwei,20.2 3,three,32.3', Saved);
end;

procedure TDeltaSaveTests.InATransaction_SkipsAndSaves;
begin
  Change(1, 'price', 11);
  Change(2, 'name', 'one');
  Change(3, 'price', 33);
  FDatabase.StartTransaction;
  Chk.AreEqual(1, FRows.ApplyUpdates(-1));
  FDatabase.Commit;
  Chk.AreEqual('1,one,11 2,two,20.2 3,three,33', Saved);
  Chk.AreEqual(1, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.Query_KeepsItsChangesWhenNothingIsSaved;
begin
  FTable.SQL.Text := 'SELECT id, name, price FROM goods ORDER BY id';
  FTable.CachedUpdates := True;
  FTable.Open;
  FTable.Edit;
  FTable.FieldByName('price').AsFloat := 11;
  FTable.Post;
  FTable.Next;
  FTable.Edit;
  FTable.FieldByName('name').AsString := 'one';
  FTable.Post;
  Chk.AreEqual(1, FTable.ApplyUpdates(0));
  Chk.AreEqual(2, FTable.ChangeCount, 'they can be put right and sent again');
  FTable.Edit;
  FTable.FieldByName('name').AsString := 'zwei';
  FTable.Post;
  Chk.AreEqual(0, FTable.ApplyUpdates(0));
  FTable.Close;
  Chk.AreEqual('1,one,11 2,zwei,20.2 3,three,30.3', Saved);
end;

procedure TDeltaSaveTests.RolledBackByTheProgram_FromData;
begin
  Change(1, 'price', 11);
  var Before := FRows.Data;
  FDatabase.StartTransaction;
  Chk.AreEqual(0, FRows.ApplyUpdates);
  FDatabase.Rollback;
  FRows.Data := Before;
  Chk.AreEqual(1, FRows.ChangeCount);
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('11', Saved('SELECT price FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.ClosedTarget_SavesTypes;
begin
  Chk.IsFalse(FTable.Active);
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 4;
  FRows.FieldByName('name').AsString := '넷';
  FRows.FieldByName('price').AsCurrency := 12345.67;
  FRows.FieldByName('rate').AsFloat := 0.5;
  FRows.FieldByName('made').AsDateTime := EncodeDate(2026, 1, 2) + EncodeTime(3, 4, 5, 0);
  FRows.FieldByName('ok').AsBoolean := True;
  FRows.FieldByName('pic').AsBytes := [1, 2, 3];
  FRows.Post;
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('integer,text,real,real,blob,3',
    Saved('SELECT typeof(id), typeof(name), typeof(price), typeof(rate), typeof(pic), length(pic) FROM goods WHERE id = 4'));
  Load;
  Go(4);
  Chk.IsTrue(FRows.FieldByName('price').AsCurrency = 12345.67);
  Chk.IsTrue(Abs(FRows.FieldByName('made').AsDateTime - EncodeDate(2026, 1, 2) - EncodeTime(3, 4, 5, 0)) < 1 / SecsPerDay);
  Chk.IsTrue(FRows.FieldByName('ok').AsBoolean);
end;

{ the changes alone, sent to a program that has the database }
procedure TDeltaSaveTests.DeltaFromElsewhere_IsSaved;
begin
  Change(1, 'name', 'first');
  Go(2);
  FRows.Delete;
  Add(4, 'four');
  var Received := autofree TMemoryDataSet.Create(nil);
  Received.Data := FRows.Delta;
  Received.UpdateDataSet := FTable;
  Chk.AreEqual(3, Received.ChangeCount);
  Chk.AreEqual(0, Received.ApplyUpdates);
  Chk.AreEqual('1,first 3,three 4,four', Saved('SELECT id, name FROM goods ORDER BY id'));
end;

procedure TDeltaSaveTests.CustomSql_IsUsed;
begin
  FTable.SQLUpdate.Text := 'UPDATE goods SET name = :name || ''!'' WHERE id = :OLD_id';
  Change(1, 'name', 'first');
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('first!', Saved('SELECT name FROM goods WHERE id = 1'));
end;

procedure TDeltaSaveTests.CustomSql_FindingNoRow_IsTold;
begin
  FTable.SQLUpdate.Text := 'UPDATE goods SET price = :price WHERE id = :OLD_id AND price = :OLD_price';
  Change(1, 'price', 11);
  Exec('UPDATE goods SET price = 99 WHERE id = 1');
  Chk.IsTrue(ErrorOf(procedure begin FRows.ApplyUpdates; end).StartsWith('EUpdateConflict'));
  Chk.AreEqual(1, FRows.ChangeCount);
end;

procedure TDeltaSaveTests.RowsAffected_WithoutTheTriggers;
begin
  Exec('CREATE TABLE journal (what TEXT)');
  Exec('CREATE TRIGGER notes AFTER UPDATE ON goods BEGIN INSERT INTO journal VALUES (''a''), (''b''), (''c''); END');
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := 'UPDATE goods SET price = :price WHERE id <= 2';
  Query.ParamByName('price').AsInteger := 5;
  Query.ExecSQL;
  Chk.AreEqual(2, Query.RowsAffected);
  Query.SQL.Text := 'UPDATE goods SET price = 5 WHERE id = 99';
  Query.ExecSQL;
  Chk.AreEqual(0, Query.RowsAffected);
end;

procedure TDeltaSaveTests.Query_TellsARowThatIsGone;
begin
  FTable.SQL.Text := 'SELECT * FROM goods ORDER BY id';
  FTable.Open;
  Exec('DELETE FROM goods WHERE id = 1');
  FTable.Edit;
  FTable.FieldByName('name').AsString := 'first';
  Chk.IsTrue(ErrorOf(procedure begin FTable.Post; end).StartsWith('EUpdateConflict'));
  Chk.IsTrue(FTable.State = dsEdit);
  FTable.Cancel;

  FTable.UpdateMode := upWhereChanged;
  FTable.Next;
  Exec('UPDATE goods SET name = ''zwei'' WHERE id = 2');
  FTable.Edit;
  FTable.FieldByName('name').AsString := 'deux';
  Chk.IsTrue(ErrorOf(procedure begin FTable.Post; end).Contains('zwei'));
  FTable.Cancel;
end;

procedure TDeltaSaveTests.ManyRows_AreSaved;
begin
  FRows.DisableControls;
  for var I := 10 to 2009 do
    Add(I, 'row ' + I.ToString);
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('2003', Saved('SELECT COUNT(*) FROM goods'));
  FRows.First;
  while not FRows.Eof do
  begin
    FRows.Edit;
    FRows.FieldByName('price').AsInteger := FRows.FieldByName('id').AsInteger;
    FRows.Post;
    FRows.Next;
  end;
  Chk.AreEqual(0, FRows.ApplyUpdates);
  Chk.AreEqual('0', Saved('SELECT COUNT(*) FROM goods WHERE price <> id'));
end;

procedure TDeltaSaveTests.MergeRows_KeepsTheOriginals;
begin
  Go(1);
  FRows.Delete;
  Change(2, 'name', 'deux');
  Change(3, 'name', 'trois');
  FRows.MergeRows([0, 1]);   // the deleted row and the first of the two others
  Chk.AreEqual(1, FRows.ChangeCount);
  Go(3);
  Chk.AreEqual('three', VarToStr(FRows.FieldByName('name').OldValue));
  Go(2);
  Chk.IsTrue(FRows.UpdateStatus = usUnmodified);
  Chk.IsFalse(FRows.UndoLastChange(True), 'nothing before the save is undone');
  Chk.WillRaise(procedure begin FRows.MergeRows([99]); end, EDatabaseError);
end;

procedure TDeltaSaveTests.RevertRow_OfADeletedRow;
begin
  Go(1);
  FRows.Delete;
  Chk.AreEqual(2, FRows.RecordCount);
  FRows.RevertRow(FRows.BuildDelta[0].RawRowIdx);
  Chk.AreEqual(3, FRows.RecordCount);
  Chk.AreEqual(0, FRows.ChangeCount);
end;

initialization
  RegisterTest(TDeltaSaveTests);

end.
