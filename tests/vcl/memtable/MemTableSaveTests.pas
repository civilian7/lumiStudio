/// <summary>TMemTable filled from a query and saved through it, as a form does.</summary>
unit MemTableSaveTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.Sql.Components,
  Vcl.MemTable;
{$ENDREGION}

type
  { what the form file names }
  TSaveModule = class(TDataModule)
  published
    Goods: TMemTable;
    GoodsQuery: TQuery;
  end;

  TMemTableSaveTests = class(TTestCase)
  private
    FModule: TSaveModule;
    FDatabase: TDatabase;
    function Saved: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FilledFromAQuery_IsSaved;
    procedure WithItsOwnDefinitions_IsSaved;
    procedure Conflict_KeepsTheChange;
    procedure Totals_FollowTheSave;
    procedure Form_WritesTheTarget;
  end;

implementation

procedure TMemTableSaveTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name VARCHAR(20), price NUMERIC(18,2))');
  FDatabase.Connection.Execute('INSERT INTO goods VALUES (1, ''one'', 10.5), (2, ''two'', 20)');

  FModule := TSaveModule.CreateNew(nil);
  FModule.GoodsQuery := TQuery.Create(FModule);
  FModule.GoodsQuery.Name := 'GoodsQuery';
  FModule.GoodsQuery.Database := FDatabase;
  FModule.GoodsQuery.SQL.Text := 'SELECT * FROM goods ORDER BY id';
  FModule.GoodsQuery.TableName := 'goods';
  FModule.GoodsQuery.KeyFields := 'id';
  FModule.Goods := TMemTable.Create(FModule);
  FModule.Goods.Name := 'Goods';
  FModule.Goods.UpdateDataSet := FModule.GoodsQuery;
end;

procedure TMemTableSaveTests.TearDown;
begin
  FreeAndNil(FModule);
  FreeAndNil(FDatabase);
end;

function TMemTableSaveTests.Saved: string;
begin
  FModule.GoodsQuery.Close;
  FModule.GoodsQuery.Open;
  Result := '';
  while not FModule.GoodsQuery.Eof do
  begin
    Result := Result + FModule.GoodsQuery.Fields[1].AsString + '=' + FModule.GoodsQuery.Fields[2].AsString + ' ';
    FModule.GoodsQuery.Next;
  end;
  Result := Result.TrimRight;
  FModule.GoodsQuery.Close;
end;

procedure TMemTableSaveTests.FilledFromAQuery_IsSaved;
begin
  FModule.GoodsQuery.Open;
  FModule.Goods.Data := FModule.GoodsQuery.Data;
  FModule.GoodsQuery.Close;
  Chk.AreEqual(2, FModule.Goods.RecordCount);
  FModule.Goods.Edit;
  FModule.Goods.FieldByName('price').AsFloat := 11.25;
  FModule.Goods.Post;
  FModule.Goods.AppendRecord([3, 'three', 30]);
  Chk.AreEqual(2, FModule.Goods.ChangeCount);
  Chk.AreEqual(0, FModule.Goods.ApplyUpdates);
  Chk.AreEqual(0, FModule.Goods.ChangeCount);
  Chk.AreEqual('one=11.25 two=20 three=30', Saved);
end;

procedure TMemTableSaveTests.WithItsOwnDefinitions_IsSaved;
begin
  FModule.Goods.FieldDefs.Add('id', ftInteger);
  FModule.Goods.FieldDefs.Add('name', ftWideString, 20);
  FModule.Goods.FieldDefs.Add('price', ftCurrency);
  FModule.Goods.CreateDataSet;
  FModule.GoodsQuery.Open;
  FModule.Goods.AppendData(FModule.GoodsQuery.Data, True);
  FModule.GoodsQuery.Close;
  Chk.AreEqual(0, FModule.Goods.ChangeCount, 'rows received are no changes');
  Chk.IsTrue(FModule.Goods.Locate('id', 2, []));
  FModule.Goods.Delete;
  Chk.IsTrue(FModule.Goods.Locate('id', 1, []));
  FModule.Goods.Edit;
  FModule.Goods.FieldByName('price').AsCurrency := 1.25;
  FModule.Goods.Post;
  Chk.AreEqual(0, FModule.Goods.ApplyUpdates);
  Chk.AreEqual('one=1.25', Saved);
end;

procedure TMemTableSaveTests.Conflict_KeepsTheChange;
begin
  FModule.GoodsQuery.Open;
  FModule.Goods.Data := FModule.GoodsQuery.Data;
  FModule.GoodsQuery.Close;
  FModule.Goods.Edit;
  FModule.Goods.FieldByName('name').AsString := 'mine';
  FModule.Goods.Post;
  FDatabase.Connection.Execute('UPDATE goods SET name = ''theirs'' WHERE id = 1');
  Chk.WillRaise(procedure begin FModule.Goods.ApplyUpdates; end, EUpdateConflict);
  Chk.AreEqual(1, FModule.Goods.ChangeCount);
  Chk.AreEqual('theirs=10.5 two=20', Saved);
  FModule.Goods.AppendRecord([3, 'three', 30]);
  Chk.AreEqual(1, FModule.Goods.ApplyUpdates(-1), 'no limit, as in Delphi');
  Chk.AreEqual(1, FModule.Goods.ChangeCount);
  Chk.AreEqual('theirs=10.5 two=20 three=30', Saved);
end;

procedure TMemTableSaveTests.Totals_FollowTheSave;
begin
  FModule.GoodsQuery.Open;
  FModule.Goods.Data := FModule.GoodsQuery.Data;
  FModule.GoodsQuery.Close;
  var Total := FModule.Goods.Aggregates.Add;
  Total.Expression := 'SUM(price)';
  FModule.Goods.AggregatesActive := True;
  FModule.Goods.Delete;
  Chk.IsTrue(Total.Value = 20);
  Chk.AreEqual(0, FModule.Goods.ApplyUpdates);
  Chk.IsTrue(Total.Value = 20);
end;

procedure TMemTableSaveTests.Form_WritesTheTarget;
begin
  FModule.Goods.UpdateMode := upWhereAll;
  var Binary := autofree TMemoryStream.Create;
  Binary.WriteComponent(FModule);
  Binary.Position := 0;
  var Text := autofree TStringStream.Create('', TEncoding.UTF8);
  ObjectBinaryToText(Binary, Text);
  Chk.IsTrue(Text.DataString.Contains('UpdateDataSet = GoodsQuery'), Text.DataString);
  Chk.IsTrue(Text.DataString.Contains('UpdateMode = upWhereAll'));

  FModule.Goods.UpdateMode := upWhereChanged;
  Binary.Clear;
  Binary.WriteComponent(FModule);
  Binary.Position := 0;
  Text.Size := 0;
  ObjectBinaryToText(Binary, Text);
  Chk.IsFalse(Text.DataString.Contains('UpdateMode'), 'neither default is written');
end;

initialization
  RegisterTest(TMemTableSaveTests);

end.
