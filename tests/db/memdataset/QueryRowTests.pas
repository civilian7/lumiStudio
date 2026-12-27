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
    procedure MasterMoves_DetailIsReadAgain;
    procedure Close_AsksNothing;
  end;

implementation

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

procedure TQueryRowTests.MasterMoves_DetailIsReadAgain;
begin
  FDatabase.Connection.Execute('CREATE TABLE parts (id INTEGER PRIMARY KEY, goods_id INTEGER, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO goods (name) VALUES (''second'')');
  FDatabase.Connection.Execute('INSERT INTO parts VALUES (1, 1, ''a''), (2, 2, ''b'')');
  var Source := TDataSource.Create(nil);
  var Detail := TQuery.Create(nil);
  try
    Source.DataSet := FQuery;
    Detail.Database := FDatabase;
    Detail.SQL.Text := 'SELECT id, goods_id, name FROM parts WHERE goods_id = :id';
    Detail.CachedUpdates := True;
    Detail.MasterSource := Source;
    FQuery.Open;
    Detail.Open;
    Chk.AreEqual('a', Detail.FieldByName('name').AsString);
    Detail.Edit;
    Detail.FieldByName('name').AsString := 'changed';
    Detail.Post;
    FQuery.Next;
    Chk.AreEqual(2, FQuery.FieldByName('id').AsInteger);
    Chk.AreEqual('b', Detail.FieldByName('name').AsString);
    Chk.AreEqual(0, Detail.ChangeCount);
  finally
    Detail.Free;
    Source.Free;
  end;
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
  RegisterTest(TQueryRowTests);

end.
