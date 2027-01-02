/// <summary>The memory data set under TQuery, on SQLite in memory: what reaches the database, and what a post refuses.</summary>
unit QueryRowTests;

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
  TQueryRowTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    FQuery: TQuery;
    procedure CancelRow(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction);
    procedure RereadRow(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction);
    procedure OpenCached;
    procedure AddRow(const AName: string);
    /// <summary>The names in the table, in the order of the keys.</summary>
    function Saved: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RevertedInsert_IsNotSent;
    procedure RevertedInsert_LeavesTheOthers;
    procedure FailedInsert_IsNotKeptAsSaved;
    procedure NotNullColumn_WithADefaultPosts;
    procedure RequiredByTheProgram_Refuses;
    procedure GeneratedKey_Posts;
    procedure Insert_StaysOnTheNewRow;
    procedure LoadOverUnsentChanges_Refuses;
    procedure LoadedRows_AreSentAsInserted;
    procedure Refresh_StopsAtUnsentChanges;
    procedure Refresh_AfterSending;
    procedure Refresh_WithoutCachedUpdates;
    procedure Refresh_FromTheErrorEvent;
    procedure Close_AsksNothing;
    procedure Database_ExecSQL;
    procedure Database_ExecSQLIgnoringErrors;
    procedure Database_ExecSQLWithValues;
    procedure Database_ExecSQLScalar;
    procedure Query_OpenAStatement;
  end;

type
  { goods 1..3 as the master of parts, whose changes are kept until they are sent }
  TMasterMoveTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    FMaster: TQuery;
    FSource: TDataSource;
    FDetail: TQuery;
    procedure ChangePart;
    procedure CheckStays(const AMove: TProc; const AWhat: string);
    function Parts: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Moves_AreRefused;
    procedure Moves_GoOnWithoutChanges;
    procedure Moves_GoOnAfterSending;
    procedure Message_NamesTheDetail;
    procedure RowBeingEdited_IsPostedFirst;
    procedure SameRecord_IsNotAMove;
    procedure Filter_IsRefusedBeforeItChanges;
    procedure MasterValue_KeepsTheChanges;
    procedure MasterKey_IsFollowedAfterSending;
    procedure MasterKeyEdit_Cancelled;
    procedure HiddenMove_IsFollowedAfterCancelling;
    procedure MasterRefresh_KeepsTheChanges;
    procedure Close_DoesNotAsk;
    procedure Free_DoesNotAsk;
    procedure Scan_DoesNotAsk;
    procedure WithoutParameters_NothingIsAsked;
    procedure NotCached_MovesAsBefore;
    procedure ThirdLevel_IsAskedToo;
  end;

implementation

{ TMasterMoveTests }

procedure TMasterMoveTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO goods VALUES (1, ''one''), (2, ''two''), (3, ''three'')');
  FDatabase.Connection.Execute('CREATE TABLE parts (part INTEGER PRIMARY KEY, goods_id INTEGER, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO parts VALUES (11, 1, ''a''), (12, 1, ''b''), (21, 2, ''c''), (31, 3, ''d'')');

  FMaster := TQuery.Create(nil);
  FMaster.Database := FDatabase;
  FMaster.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  FMaster.TableName := 'goods';
  FMaster.KeyFields := 'id';
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FMaster;

  FDetail := TQuery.Create(nil);
  FDetail.Name := 'PartQuery';
  FDetail.Database := FDatabase;
  FDetail.SQL.Text := 'SELECT part, goods_id, name FROM parts WHERE goods_id = :id ORDER BY part';
  FDetail.TableName := 'parts';
  FDetail.KeyFields := 'part';
  FDetail.CachedUpdates := True;
  FDetail.MasterSource := FSource;
  FMaster.Open;
  FDetail.Open;
end;

procedure TMasterMoveTests.TearDown;
begin
  FreeAndNil(FDetail);
  FreeAndNil(FSource);
  FreeAndNil(FMaster);
  FreeAndNil(FDatabase);
end;

procedure TMasterMoveTests.ChangePart;
begin
  FDetail.Edit;
  FDetail.FieldByName('name').AsString := 'changed';
  FDetail.Post;
end;

function TMasterMoveTests.Parts: string;
begin
  Result := '';
  FDetail.First;
  while not FDetail.Eof do
  begin
    Result := Result + FDetail.FieldByName('part').AsString + FDetail.FieldByName('name').AsString + ' ';
    FDetail.Next;
  end;
end;

procedure TMasterMoveTests.CheckStays(const AMove: TProc; const AWhat: string);
begin
  var Place := FMaster.RecNo;
  Chk.WillRaise(procedure begin AMove(); end, EDatabaseError, AWhat);
  Chk.AreEqual(Place, FMaster.RecNo, AWhat);
  Chk.AreEqual(2, FMaster.FieldByName('id').AsInteger, AWhat);
  Chk.IsTrue(FMaster.State = dsBrowse, AWhat);
  Chk.AreEqual(3, FMaster.RecordCount, AWhat);
  Chk.AreEqual(1, FDetail.ChangeCount, AWhat);
  Chk.AreEqual('21changed ', Parts, AWhat);
end;

procedure TMasterMoveTests.Moves_AreRefused;
begin
  FMaster.Next;
  ChangePart;
  var Mark := FMaster.GetBookmark;
  FMaster.CheckBrowseMode;
  CheckStays(procedure begin FMaster.Next; end, 'Next');
  CheckStays(procedure begin FMaster.Prior; end, 'Prior');
  CheckStays(procedure begin FMaster.First; end, 'First');
  CheckStays(procedure begin FMaster.Last; end, 'Last');
  CheckStays(procedure begin FMaster.RecNo := 3; end, 'RecNo');
  CheckStays(procedure begin FMaster.Locate('id', 3, []); end, 'Locate');
  CheckStays(procedure begin FMaster.Append; end, 'Append');
  CheckStays(procedure begin FMaster.Insert; end, 'Insert');
  CheckStays(procedure begin FMaster.Delete; end, 'Delete');
  FMaster.GotoBookmark(Mark);
  FMaster.FreeBookmark(Mark);
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TMasterMoveTests.Moves_GoOnWithoutChanges;
begin
  Chk.AreEqual('11a 12b ', Parts);
  FMaster.Next;
  Chk.AreEqual('21c ', Parts);
  FMaster.Last;
  Chk.AreEqual('31d ', Parts);
  FMaster.Append;
  Chk.AreEqual('', Parts);
  FMaster.Cancel;
  Chk.AreEqual('31d ', Parts);
end;

procedure TMasterMoveTests.Moves_GoOnAfterSending;
begin
  ChangePart;
  Chk.AreEqual(0, FDetail.ApplyUpdates);
  FMaster.Next;
  Chk.AreEqual('21c ', Parts);
  ChangePart;
  FDetail.CancelUpdates;
  FMaster.Prior;
  Chk.AreEqual('11changed 12b ', Parts);
end;

procedure TMasterMoveTests.Message_NamesTheDetail;
begin
  ChangePart;
  var Text := '';
  try
    FMaster.Next;
  except
    on E: EDatabaseError do
      Text := E.Message;
  end;

  Chk.IsTrue(Text.Contains('PartQuery') and Text.Contains('ApplyUpdates') and Text.Contains('CancelUpdates'), Text);
end;

procedure TMasterMoveTests.RowBeingEdited_IsPostedFirst;
begin
  FDetail.Edit;
  FDetail.FieldByName('name').AsString := 'typing';
  Chk.WillRaise(procedure begin FMaster.Next; end, EDatabaseError);
  Chk.AreEqual(1, FMaster.FieldByName('id').AsInteger);
  Chk.AreEqual('11typing 12b ', Parts);
  FDetail.CancelUpdates;
  FDetail.Edit;   { nothing was typed }
  FMaster.Next;
  Chk.AreEqual('21c ', Parts);
end;

procedure TMasterMoveTests.SameRecord_IsNotAMove;
begin
  ChangePart;
  FMaster.RecNo := 1;
  Chk.IsTrue(FMaster.Locate('id', 1, []));
  FMaster.First;
  FMaster.MoveBy(0);
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TMasterMoveTests.Filter_IsRefusedBeforeItChanges;
begin
  ChangePart;
  FMaster.Filter := 'id = 3';
  Chk.WillRaise(procedure begin FMaster.Filtered := True; end, EDatabaseError);
  Chk.IsFalse(FMaster.Filtered);
  Chk.WillRaise(procedure begin FMaster.IndexFieldNames := 'name'; end, EDatabaseError);
  Chk.AreEqual('', FMaster.IndexFieldNames);
  Chk.AreEqual(3, FMaster.RecordCount);
  Chk.AreEqual(1, FMaster.FieldByName('id').AsInteger);
end;

procedure TMasterMoveTests.MasterValue_KeepsTheChanges;
begin
  ChangePart;
  FMaster.Edit;
  FMaster.FieldByName('name').AsString := 'renamed';
  FMaster.Post;
  Chk.AreEqual(1, FDetail.ChangeCount);
  Chk.AreEqual('11changed 12b ', Parts);
  FMaster.Edit;
  FMaster.FieldByName('name').AsString := 'again';
  FMaster.Cancel;
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TMasterMoveTests.MasterKey_IsFollowedAfterSending;
begin
  FDatabase.Connection.Execute('DELETE FROM goods WHERE id = 3');
  ChangePart;
  FMaster.Edit;
  FMaster.FieldByName('id').AsInteger := 3;
  FMaster.Post;
  Chk.AreEqual('11changed 12b ', Parts, 'kept');
  Chk.AreEqual(0, FDetail.ApplyUpdates);
  Chk.AreEqual('31d ', Parts);
end;

procedure TMasterMoveTests.MasterKeyEdit_Cancelled;
begin
  ChangePart;
  FMaster.Edit;
  FMaster.FieldByName('id').AsInteger := 3;
  FMaster.Cancel;
  Chk.AreEqual('11changed 12b ', Parts);
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TMasterMoveTests.HiddenMove_IsFollowedAfterCancelling;
begin
  ChangePart;
  FMaster.DisableControls;
  try
    FMaster.Last;
  finally
    FMaster.EnableControls;
  end;

  Chk.AreEqual('11changed 12b ', Parts, 'kept');
  FDetail.CancelUpdates;
  Chk.AreEqual('31d ', Parts);
end;

procedure TMasterMoveTests.MasterRefresh_KeepsTheChanges;
begin
  ChangePart;
  FMaster.Refresh;
  Chk.AreEqual(1, FDetail.ChangeCount);
  Chk.AreEqual('11changed 12b ', Parts);
end;

procedure TMasterMoveTests.Close_DoesNotAsk;
begin
  ChangePart;
  FMaster.Close;
  Chk.IsFalse(FMaster.Active);
  Chk.AreEqual(1, FDetail.ChangeCount);
  FMaster.Open;
  Chk.AreEqual(1, FDetail.ChangeCount);
  FDetail.Close;
  Chk.IsFalse(FDetail.Active);
end;

procedure TMasterMoveTests.Free_DoesNotAsk;
begin
  ChangePart;
  FreeAndNil(FMaster);
  Chk.AreEqual(1, FDetail.ChangeCount);
  FreeAndNil(FSource);
  FreeAndNil(FDetail);
end;

{ how a grid reads its rows: it goes over them and comes back }
procedure TMasterMoveTests.Scan_DoesNotAsk;
begin
  ChangePart;
  FMaster.DisableControls;
  try
    for var I := 1 to FMaster.RecordCount do
      FMaster.RecNo := I;

    FMaster.RecNo := 1;
  finally
    FMaster.EnableControls;
  end;

  Chk.AreEqual(1, FDetail.ChangeCount);
  Chk.AreEqual('11changed 12b ', Parts);
  FDetail.CancelUpdates;
  Chk.AreEqual('11a 12b ', Parts);
end;

procedure TMasterMoveTests.WithoutParameters_NothingIsAsked;
begin
  FDetail.Close;
  FDetail.SQL.Text := 'SELECT part, goods_id, name FROM parts ORDER BY part';
  FDetail.Open;
  ChangePart;
  FMaster.Next;
  Chk.AreEqual(2, FMaster.FieldByName('id').AsInteger);
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TMasterMoveTests.NotCached_MovesAsBefore;
begin
  FDetail.CachedUpdates := False;
  FDetail.Edit;
  FDetail.FieldByName('name').AsString := 'typed';
  FMaster.Next;
  Chk.AreEqual('21c ', Parts);
  FMaster.Prior;
  Chk.AreEqual('11typed 12b ', Parts);
end;

procedure TMasterMoveTests.ThirdLevel_IsAskedToo;
begin
  FDatabase.Connection.Execute('CREATE TABLE notes (note INTEGER PRIMARY KEY, part_id INTEGER, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO notes VALUES (1, 11, ''n'')');
  var Source := TDataSource.Create(nil);
  var Third := TQuery.Create(nil);
  try
    Source.DataSet := FDetail;
    Third.Database := FDatabase;
    Third.SQL.Text := 'SELECT note, part_id, name FROM notes WHERE part_id = :part';
    Third.CachedUpdates := True;
    Third.MasterSource := Source;
    Third.Open;
    Chk.AreEqual(1, Third.RecordCount);
    Third.Edit;
    Third.FieldByName('name').AsString := 'changed';
    Third.Post;
    Chk.WillRaise(procedure begin FMaster.Next; end, EDatabaseError);
    Chk.AreEqual(1, FMaster.FieldByName('id').AsInteger);
    Chk.AreEqual(1, Third.ChangeCount);
  finally
    Third.Free;
    Source.Free;
  end;
end;

procedure TQueryRowTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, ' +
    'kind TEXT NOT NULL DEFAULT ''plain'')');
  FDatabase.Connection.Execute('INSERT INTO goods (name) VALUES (''first'')');

  FQuery := TQuery.Create(nil);
  FQuery.Database := FDatabase;
  FQuery.SQL.Text := 'SELECT id, name, kind FROM goods ORDER BY id';
  FQuery.TableName := 'goods';
  FQuery.KeyFields := 'id';
end;

procedure TQueryRowTests.TearDown;
begin
  FreeAndNil(FQuery);
  FreeAndNil(FDatabase);
end;

procedure TQueryRowTests.Database_ExecSQL;
begin
  FDatabase.Connected := False;
  Chk.IsTrue(FDatabase.ExecSQL('create table part (id integer, name text)') <= 0);
  Chk.IsTrue(FDatabase.Connected, 'it opens the connection');
  Chk.AreEqual(Int64(2), FDatabase.ExecSQL('insert into part values (1, ''a''), (2, ''b'')'));
  Chk.AreEqual(Int64(2), FDatabase.ExecSQL('delete from part'));
end;

procedure TQueryRowTests.Database_ExecSQLIgnoringErrors;
begin
  Chk.AreEqual(Int64(0), FDatabase.ExecSQL('drop table nowhere', True));
  var Refused := False;
  try
    FDatabase.ExecSQL('drop table nowhere');
  except
    on EDatabaseError do
      Refused := True;
  end;
  Chk.IsTrue(Refused, 'without it the error is raised');
end;

procedure TQueryRowTests.Database_ExecSQLWithValues;
begin
  Chk.AreEqual(Int64(1), FDatabase.ExecSQL('insert into goods (name, kind) values (:name, :name || :kind)', ['tea', 'leaf']), 'a name used twice takes one value');
  Chk.AreEqual('tealeaf', string(FDatabase.ExecSQLScalar('select kind from goods where name = :name', ['tea'])));
  Chk.AreEqual(Int64(1), FDatabase.ExecSQL('update goods set kind = ''x:y'' where id = :id', [1]));
  Chk.AreEqual('x:y', string(FDatabase.ExecSQLScalar('select kind from goods where id = 1')));
  var Refused := False;
  try
    FDatabase.ExecSQL('delete from goods where id = :id', [1, 2]);
  except
    on EDatabaseError do
      Refused := True;
  end;
  Chk.IsTrue(Refused, 'one value too many');
  Chk.AreEqual(2, Integer(FDatabase.ExecSQLScalar('select count(*) from goods')), 'nothing was deleted');
end;

procedure TQueryRowTests.Database_ExecSQLScalar;
begin
  Chk.AreEqual(1, Integer(FDatabase.ExecSQLScalar('select count(*) from goods')));
  Chk.IsTrue(VarIsNull(FDatabase.ExecSQLScalar('select null')), 'a NULL');
  Chk.IsTrue(VarIsEmpty(FDatabase.ExecSQLScalar('select id from goods where id = :id', [99])), 'no row');
end;

procedure TQueryRowTests.Query_OpenAStatement;
begin
  FQuery.Open('select id, name from goods where name = :name', ['first']);
  Chk.AreEqual(1, FQuery.RecordCount);
  FQuery.Open('select id, name from goods where name = :name', ['none']);
  Chk.AreEqual(0, FQuery.RecordCount, 'open, with another value');
  FQuery.Open('select name from goods');
  Chk.AreEqual(1, FQuery.FieldCount);
  Chk.AreEqual(Int64(1), FQuery.ExecSQL('update goods set kind = :kind', ['k']));
  Chk.IsFalse(FQuery.Active);
end;

procedure TQueryRowTests.CancelRow(ASender: TObject; const ADelta: TDeltaRecord; const AError: string;
  var AAction: TReconcileAction);
begin
  AAction := raCancel;
end;

procedure TQueryRowTests.OpenCached;
begin
  FQuery.CachedUpdates := True;
  FQuery.Open;
end;

procedure TQueryRowTests.AddRow(const AName: string);
begin
  FQuery.Append;
  FQuery.FieldByName('name').AsString := AName;
  FQuery.FieldByName('kind').AsString := 'given';
  FQuery.Post;
end;

function TQueryRowTests.Saved: string;
begin
  Result := '';
  var Reader := TQuery.Create(nil);
  try
    Reader.Database := FDatabase;
    Reader.SQL.Text := 'SELECT name FROM goods ORDER BY id';
    Reader.Open;
    while not Reader.Eof do
    begin
      Result := Result + Reader.Fields[0].AsString + ' ';
      Reader.Next;
    end;
  finally
    Reader.Free;
  end;
end;

procedure TQueryRowTests.RevertedInsert_IsNotSent;
begin
  OpenCached;
  AddRow('second');
  FQuery.RevertCurrentRecord;
  Chk.AreEqual(1, FQuery.RecordCount);
  Chk.AreEqual(0, FQuery.ApplyUpdates);
  Chk.AreEqual(1, FQuery.RecordCount, 'what is shown is what is saved');
  Chk.AreEqual('first ', Saved);
end;

procedure TQueryRowTests.RevertedInsert_LeavesTheOthers;
begin
  OpenCached;
  AddRow('second');
  AddRow('third');
  FQuery.Prior;
  Chk.AreEqual('second', FQuery.FieldByName('name').AsString);
  FQuery.RevertCurrentRecord;
  Chk.AreEqual(1, FQuery.ChangeCount);
  Chk.AreEqual(0, FQuery.ApplyUpdates);
  Chk.AreEqual('first third ', Saved);
end;

procedure TQueryRowTests.FailedInsert_IsNotKeptAsSaved;
begin
  OpenCached;
  FQuery.OnReconcileError := CancelRow;
  AddRow('second');
  AddRow('first');
  Chk.AreEqual(1, FQuery.ApplyUpdates(10));
  Chk.AreEqual(2, FQuery.RecordCount);
  Chk.AreEqual(0, FQuery.ChangeCount);
  Chk.AreEqual('first second ', Saved);
end;

procedure TQueryRowTests.NotNullColumn_WithADefaultPosts;
begin
  FQuery.Open;
  Chk.IsFalse(FQuery.FieldByName('name').Required, 'NOT NULL is not Required');
  Chk.IsFalse(FQuery.FieldByName('kind').Required);
  Chk.IsFalse(FQuery.FieldByName('id').Required);
  OpenCached;
  FQuery.Append;
  FQuery.FieldByName('name').AsString := 'second';
  FQuery.Post;
  Chk.AreEqual(2, FQuery.RecordCount);
end;

procedure TQueryRowTests.RequiredByTheProgram_Refuses;
begin
  FQuery.Open;
  FQuery.FieldByName('name').Required := True;
  FQuery.Append;
  FQuery.FieldByName('kind').AsString := 'x';
  Chk.WillRaise(procedure begin FQuery.Post; end, EDatabaseError);
  FQuery.FieldByName('name').AsString := 'second';
  FQuery.Post;
  Chk.AreEqual('first second ', Saved);
end;

procedure TQueryRowTests.GeneratedKey_Posts;
begin
  FQuery.Open;
  AddRow('second');
  Chk.AreEqual('first second ', Saved);
  Chk.AreEqual(2, FQuery.FieldByName('id').AsInteger);
end;

procedure TQueryRowTests.Insert_StaysOnTheNewRow;
begin
  FQuery.Open;
  FQuery.Insert;
  FQuery.FieldByName('name').AsString := 'second';
  FQuery.FieldByName('kind').AsString := 'x';
  FQuery.Post;
  Chk.AreEqual('second', FQuery.FieldByName('name').AsString);
end;

procedure TQueryRowTests.LoadOverUnsentChanges_Refuses;
begin
  OpenCached;
  AddRow('second');
  var Other := TMemoryDataSet.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    Other.AddField('name', ftWideString, 20);
    Other.Open;
    Other.SaveToStream(Stream);
    Stream.Position := 0;
    Chk.WillRaise(procedure begin FQuery.LoadFromDataSet(Other); end, EDatabaseError);
    Chk.WillRaise(procedure begin FQuery.LoadFromStream(Stream); end, EDatabaseError);
    Chk.IsTrue(FQuery.Active);
    Chk.AreEqual(1, FQuery.ChangeCount);
    FQuery.CancelUpdates;
    FQuery.LoadFromDataSet(Other, [loData]);
    Chk.AreEqual(0, FQuery.RecordCount);
  finally
    Stream.Free;
    Other.Free;
  end;
end;

procedure TQueryRowTests.Refresh_StopsAtUnsentChanges;
begin
  OpenCached;
  AddRow('second');
  Chk.WillRaise(procedure begin FQuery.Refresh; end, EDatabaseError);
  Chk.IsTrue(FQuery.State = dsBrowse);
  Chk.AreEqual(2, FQuery.RecordCount);
  Chk.AreEqual(1, FQuery.ChangeCount);

  { the row being edited is posted first, and is unsent then }
  FQuery.CancelUpdates;
  FQuery.First;
  FQuery.Edit;
  FQuery.FieldByName('kind').AsString := 'edited';
  Chk.WillRaise(procedure begin FQuery.Refresh; end, EDatabaseError);
  Chk.AreEqual('edited', FQuery.FieldByName('kind').AsString);
  FQuery.CancelUpdates;
  FQuery.Refresh;
  Chk.AreEqual('plain', FQuery.FieldByName('kind').AsString);
end;

procedure TQueryRowTests.Refresh_AfterSending;
begin
  OpenCached;
  AddRow('second');
  Chk.AreEqual(0, FQuery.ApplyUpdates);
  FQuery.Refresh;
  Chk.AreEqual(2, FQuery.RecordCount);
  Chk.AreEqual(0, FQuery.ChangeCount);
end;

procedure TQueryRowTests.Refresh_WithoutCachedUpdates;
begin
  FQuery.Open;
  AddRow('second');
  FQuery.Refresh;
  Chk.AreEqual(2, FQuery.RecordCount);
end;

procedure TQueryRowTests.RereadRow(ASender: TObject; const ADelta: TDeltaRecord; const AError: string;
  var AAction: TReconcileAction);
begin
  AAction := raRefresh;
end;

{ part of the changes fail: the rows are read again, whatever is left unsent }
procedure TQueryRowTests.Refresh_FromTheErrorEvent;
begin
  FDatabase.Connection.Execute('INSERT INTO goods (name) VALUES (''other'')');
  OpenCached;
  FQuery.OnReconcileError := RereadRow;
  FQuery.First;
  FQuery.Edit;
  FQuery.FieldByName('name').AsString := 'other';
  FQuery.Post;
  AddRow('third');
  Chk.AreEqual(1, FQuery.ApplyUpdates(10));
  Chk.AreEqual(0, FQuery.ChangeCount);
  Chk.AreEqual('first other third ', Saved);
  FQuery.First;
  Chk.AreEqual('first', FQuery.FieldByName('name').AsString);
end;

procedure TQueryRowTests.Close_AsksNothing;
begin
  OpenCached;
  AddRow('second');
  FQuery.Close;
  Chk.IsFalse(FQuery.Active);
  FQuery.Open;
  Chk.AreEqual(1, FQuery.RecordCount);
  AddRow('second');
  FQuery.SQL.Text := 'SELECT id, name, kind FROM goods';
  FQuery.Open;
  AddRow('second');
end;

procedure TQueryRowTests.LoadedRows_AreSentAsInserted;
begin
  OpenCached;
  AddRow('second');
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('name', ftWideString, 20);
    Other.AddField('kind', ftWideString, 20);
    Other.Open;
    Other.AppendRow(['third', 'loaded']);
    FQuery.LoadFromDataSet(Other, [loData, loAppend, loAsInserted]);
  finally
    Other.Free;
  end;

  Chk.AreEqual(0, FQuery.ApplyUpdates);
  Chk.AreEqual('first second third ', Saved);
end;

initialization
  RegisterTests([TQueryRowTests, TMasterMoveTests]);

end.
