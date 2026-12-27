/// <summary>Number fields made in the designer or in code on a TQuery: the field's class need not be the one TQuery would take.</summary>
unit PersistentFieldTests;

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
  TPersistentFieldTests = class(TTestCase)
  private
    /// <summary>The value read, edited to ANew, posted, read again from the database and refreshed.</summary>
    procedure Keeps(AClass: TFieldClass; const AType, AValue, ANew: string);
  published
    procedure Bcd;
    procedure FmtBcd;
    procedure CurrencyAndFloat;
    procedure WholeNumbers;
    procedure Single_Real;
    procedure Null_StaysNull;
    /// <summary>A value the field cannot hold: which one, and the field class to use instead.</summary>
    procedure TooLarge_NamesTheFieldAndTheWay;
    procedure TheClassAdvised_ReadsIt;
  end;

implementation

procedure TPersistentFieldTests.Keeps(AClass: TFieldClass; const AType, AValue, ANew: string);
begin
  var Database := TDatabase.Create(nil);
  var Query := TQuery.Create(nil);
  try
    var Name := AClass.ClassName + ' on ' + AType;
    Database.DatabaseName := ':memory:';
    Database.Pooling.Enabled := False;
    Database.Connected := True;
    Database.Connection.Execute('create table t (id integer primary key, x ' + AType + ')');
    Database.Connection.Execute('insert into t values (1, ' + AValue + ')');
    Query.Database := Database;
    Query.TableName := 't';
    Query.KeyFields := 'id';
    Query.SQL.Text := 'select id, x from t';
    var Key := TIntegerField.Create(Query);
    Key.FieldName := 'id';
    Key.DataSet := Query;
    var Field := AClass.Create(Query);
    Field.FieldName := 'x';
    Field.DataSet := Query;

    Query.Open;
    Chk.AreEqual(AValue, Field.AsDecimal.ToString, Name + ' read');
    Query.Edit;
    Field.AsString := ANew;
    Query.Post;
    Chk.AreEqual(ANew, Field.AsDecimal.ToString, Name + ' posted');
    Query.Refresh;
    Chk.AreEqual(ANew, Field.AsDecimal.ToString, Name + ' refreshed');
    Query.RefreshRecord;
    Chk.AreEqual(ANew, Field.AsDecimal.ToString, Name + ' the record refreshed');
    Query.Close;
    Query.Open;
    Chk.AreEqual(ANew, Field.AsDecimal.ToString, Name + ' saved');
    { what the database has, not what the field makes of it }
    Chk.AreEqual(1, Database.Connection.QueryInt('select count(*) from t where x = ' + ANew), Name + ' in the database');
  finally
    Query.Free;
    Database.Free;
  end;
end;

procedure TPersistentFieldTests.Bcd;
begin
  Keeps(TBCDField, 'NUMERIC(12,2)', '-1.25', '7.5');
  Keeps(TBCDField, 'DECIMAL(15,4)', '12345678901.2345', '-0.0001');
  Keeps(TBCDField, 'INTEGER', '-1', '7');
  Keeps(TBCDField, 'BIGINT', '-1', '7');
end;

procedure TPersistentFieldTests.FmtBcd;
begin
  Keeps(TFMTBCDField, 'NUMERIC(12,2)', '-1.25', '7.5');
  { more than the 15 digits of a Double }
  Keeps(TFMTBCDField, 'NUMERIC(20,2)', '9999999999999999', '-9007199254740993');
  Keeps(TFMTBCDField, 'BIGINT', '-1', '9223372036854775807');
end;

procedure TPersistentFieldTests.CurrencyAndFloat;
begin
  Keeps(TCurrencyField, 'NUMERIC(12,2)', '-1.25', '7.5');
  Keeps(TCurrencyField, 'BIGINT', '-1', '7');
  Keeps(TFloatField, 'BIGINT', '-1', '7');
  Keeps(TFloatField, 'INTEGER', '-1', '7');
end;

procedure TPersistentFieldTests.WholeNumbers;
begin
  Keeps(TIntegerField, 'NUMERIC(12,0)', '-1', '7');
  Keeps(TLargeintField, 'NUMERIC(20,0)', '-1', '9999999999999999');
  Keeps(TLargeintField, 'INTEGER', '-1', '6000000000');
  Keeps(TIntegerField, 'BIGINT', '-1', '-7');
  Keeps(TSmallintField, 'INTEGER', '-1', '-7');
end;

procedure TPersistentFieldTests.Single_Real;
begin
  Keeps(TSingleField, 'REAL', '-1.5', '0.25');
end;

procedure TPersistentFieldTests.Null_StaysNull;
begin
  for var FieldClass in TArray<TFieldClass>.Create(TBCDField, TFMTBCDField, TLargeintField, TFloatField) do
  begin
    var Database := TDatabase.Create(nil);
    var Query := TQuery.Create(nil);
    try
      Database.DatabaseName := ':memory:';
      Database.Pooling.Enabled := False;
      Database.Connected := True;
      Database.Connection.Execute('create table t (x NUMERIC(12,2))');
      Database.Connection.Execute('insert into t values (null)');
      Query.Database := Database;
      Query.SQL.Text := 'select x from t';
      var Field := FieldClass.Create(Query);
      Field.FieldName := 'x';
      Field.DataSet := Query;
      Query.Open;
      Chk.IsTrue(Field.IsNull, FieldClass.ClassName);
    finally
      Query.Free;
      Database.Free;
    end;
  end;
end;

{ the message of opening a query with an AClass on a column x that holds AValue }
function OpenFailure(AClass: TFieldClass; const AType, AValue: string): string;
begin
  Result := '';
  var Database := TDatabase.Create(nil);
  var Query := TQuery.Create(nil);
  try
    Database.DatabaseName := ':memory:';
    Database.Pooling.Enabled := False;
    Database.Connected := True;
    Database.Connection.Execute('create table t (x ' + AType + ')');
    Database.Connection.Execute('insert into t values (' + AValue + ')');
    Query.Database := Database;
    Query.SQL.Text := 'select x from t';
    var Field := AClass.Create(Query);
    Field.FieldName := 'x';
    Field.DataSet := Query;
    try
      Query.Open;
      Result := 'opened: ' + Field.AsString;
    except
      on E: EDatabaseError do
        Result := E.Message;
    end;
  finally
    Query.Free;
    Database.Free;
  end;
end;

procedure TPersistentFieldTests.TooLarge_NamesTheFieldAndTheWay;

  procedure Tells(AClass: TFieldClass; const AType, AValue, AShown, AAdvised: string);
  begin
    var Message := OpenFailure(AClass, AType, AValue);
    Chk.IsTrue(Message.StartsWith('x: ') and Message.Contains(' ' + AShown + ' ') and Message.Contains(AClass.ClassName) and
      Message.Contains(AAdvised), AClass.ClassName + ': ' + Message);
  end;

begin
  Tells(TBCDField, 'NUMERIC(20,2)', '9999999999999999', '9999999999999999', 'TFMTBCDField');
  Tells(TBCDField, 'NUMERIC(20,2)', '-9999999999999999', '-9999999999999999', 'TFMTBCDField');
  Tells(TCurrencyField, 'NUMERIC(20,2)', '9999999999999999', '9999999999999999', 'TFMTBCDField');
  Tells(TIntegerField, 'NUMERIC(12,2)', '1.5', '1.5', 'TFMTBCDField');
  { these two read as another number, without a word }
  Tells(TIntegerField, 'BIGINT', '6000000000', '6000000000', 'TLargeintField');
  Tells(TSmallintField, 'INTEGER', '70000', '70000', 'TLargeintField');
  Tells(TIntegerField, 'NUMERIC(20,0)', '6000000000', '6000000000', 'TLargeintField');
end;

procedure TPersistentFieldTests.TheClassAdvised_ReadsIt;
begin
  Chk.AreEqual('opened: 9999999999999999', OpenFailure(TFMTBCDField, 'NUMERIC(20,2)', '9999999999999999'));
  Chk.AreEqual('opened: 1.5', OpenFailure(TFMTBCDField, 'BIGINT', '1.5'));
  Chk.AreEqual('opened: 6000000000', OpenFailure(TLargeintField, 'BIGINT', '6000000000'));
  Chk.AreEqual('opened: 2147483647', OpenFailure(TIntegerField, 'BIGINT', '2147483647'));
  Chk.AreEqual('opened: -2147483648', OpenFailure(TIntegerField, 'BIGINT', '-2147483648'));
end;

initialization
  RegisterTest(TPersistentFieldTests);

end.
