/// <summary>Numbers a Double does not hold in SQLite: what is stored, beside what programs stored before.</summary>
unit SqliteNumberTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Decimals,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.Sql.Components;
{$ENDREGION}

type
  TSqliteNumberTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    /// <summary>The first field of the only row, as SQLite writes it.</summary>
    function Ask(const ASql: string; const AValue: string = ''): string;
    procedure Store(const AValue: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure WholeNumber_IsKept;
    procedure WholeNumber_InATextColumn;
    procedure OtherNumbers_AreStoredAsBefore;
    procedure Compares_WithWhatWasStored;
    procedure Sorts_WithWhatWasStored;
    procedure Adds_WithWhatWasStored;
    procedure ExpressionWithoutAColumn;
    procedure Query_WritesAndReads;
  end;

implementation

procedure TSqliteNumberTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE pay (id INTEGER PRIMARY KEY, amount NUMERIC(20,2), note TEXT, big BIGINT)');
end;

procedure TSqliteNumberTests.TearDown;
begin
  FreeAndNil(FDatabase);
end;

function TSqliteNumberTests.Ask(const ASql, AValue: string): string;
begin
  var Query := TQuery.Create(nil);
  try
    Query.Database := FDatabase;
    Query.SQL.Text := ASql;
    for var I := 0 to Query.Params.Count - 1 do
      Query.Params[I].AsDecimal := TDecimal.Parse(AValue);
    Query.Open;
    Result := if Query.Eof then 'no row' else Query.Fields[0].AsString;
  finally
    Query.Free;
  end;
end;

procedure TSqliteNumberTests.Store(const AValue: string);
begin
  var Query := TQuery.Create(nil);
  try
    Query.Database := FDatabase;
    Query.SQL.Text := 'insert into pay (amount, note, big) values (:a, :b, :c)';
    for var I := 0 to 2 do
      Query.Params[I].AsDecimal := TDecimal.Parse(AValue);
    Query.ExecSQL;
  finally
    Query.Free;
  end;
end;

procedure TSqliteNumberTests.WholeNumber_IsKept;
begin
  for var Text in ['9999999999999999', '-9999999999999999', '9007199254740993', '9223372036854775807', '-9223372036854775807'] do
  begin
    FDatabase.Connection.Execute('delete from pay');
    Store(Text);
    Chk.AreEqual('integer ' + Text, Ask('select typeof(amount) || '' '' || cast(amount as text) from pay'));
    Chk.AreEqual('integer ' + Text, Ask('select typeof(big) || '' '' || cast(big as text) from pay'));
    Chk.AreEqual('1', Ask('select count(*) from pay where amount = :a', Text), Text + ' is found');
  end;
end;

procedure TSqliteNumberTests.WholeNumber_InATextColumn;
begin
  Store('9999999999999999');
  Chk.AreEqual('9999999999999999', Ask('select note from pay'));
end;

{ the storage class decides how a value sorts, divides and prints: only the numbers that were wrong may change }
procedure TSqliteNumberTests.OtherNumbers_AreStoredAsBefore;
begin
  Chk.AreEqual('real', Ask('select typeof(:a)', '5'));
  Chk.AreEqual('2.5', Ask('select :a / 2', '5'));
  Chk.AreEqual('real', Ask('select typeof(:a)', '10000000000000000'));
  Chk.AreEqual('real', Ask('select typeof(:a)', '1234.5678'));
  Chk.AreEqual('real', Ask('select typeof(:a)', '99999999999999999999'));
  Store('1234.5');
  Chk.AreEqual('real 1234.5', Ask('select typeof(amount) || '' '' || amount from pay'));
  FDatabase.Connection.Execute('delete from pay');
  Store('5');
  Chk.AreEqual('integer 5', Ask('select typeof(amount) || '' '' || amount from pay'));
end;

procedure TSqliteNumberTests.Compares_WithWhatWasStored;
begin
  { the older programs' rows: integers, and reals in a column without a type }
  FDatabase.Connection.Execute('create table loose (x)');
  FDatabase.Connection.Execute('insert into loose values (1e16), (9999999999999998.0), (9999999999999999), (0.5)');
  Chk.AreEqual('1', Ask('select count(*) from loose where x > :a', '9999999999999999'), 'the real 1e16 is greater');
  Chk.AreEqual('1', Ask('select count(*) from loose where x = :a', '9999999999999999'));
  Chk.AreEqual('2', Ask('select count(*) from loose where x < :a', '9999999999999999'));
end;

procedure TSqliteNumberTests.Sorts_WithWhatWasStored;
begin
  FDatabase.Connection.Execute('insert into pay (amount) values (1e16), (0.5), (9999999999999998.0)');
  Store('9999999999999999');
  Chk.AreEqual('0.5,9999999999999998,9999999999999999,10000000000000000',
    Ask('select group_concat(cast(amount as text)) from (select amount from pay order by amount)'));
end;

procedure TSqliteNumberTests.Adds_WithWhatWasStored;
begin
  FDatabase.Connection.Execute('insert into pay (amount) values (1)');
  Store('9999999999999998');
  Store('9999999999999999');
  Chk.AreEqual('19999999999999998', Ask('select cast(sum(amount) as text) from pay'));
end;

{ a text would be greater than any sum }
procedure TSqliteNumberTests.ExpressionWithoutAColumn;
begin
  FDatabase.Connection.Execute('insert into pay (amount) values (9999999999999999), (2)');
  Chk.AreEqual('1', Ask('select count(*) from (select sum(amount) s from pay having sum(amount) > :a)', '9999999999999999'));
  Chk.AreEqual('10000000000000000', Ask('select cast(:a + 1 as text)', '9999999999999999'));
end;

procedure TSqliteNumberTests.Query_WritesAndReads;
begin
  Store('5');
  var Query := TQuery.Create(nil);
  try
    Query.Database := FDatabase;
    Query.SQL.Text := 'select id, amount, big from pay';
    Query.TableName := 'pay';
    Query.KeyFields := 'id';
    Query.Open;
    Query.Edit;
    Query.FieldByName('big').AsDecimal := TDecimal.Parse('9999999999999999');
    Query.FieldByName('amount').AsDecimal := TDecimal.Parse('922337203685477.58');
    Query.Post;
    Query.Close;
    Query.Open;
    Chk.AreEqual('9999999999999999', Query.FieldByName('big').AsDecimal.ToString);
  finally
    Query.Free;
  end;
end;

initialization
  RegisterTest(TSqliteNumberTests);

end.
