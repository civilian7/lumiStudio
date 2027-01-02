/// <summary><c>RaiseOnDecimalLoss</c>: which writes raise, and above all which must not.</summary>
unit DecimalLossTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Decimals,
  Data.DB,
  Data.FmtBcd,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.Sql.Provider,
  Data.Sql.Components;
{$ENDREGION}

type
  TDecimalLossTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    FQuery: TQuery;
    FErrors: string;
    procedure OpenPay;
    /// <summary>The message of the EDecimalLoss, '' when none was raised.</summary>
    function Loss(const AWrite: TProc): string;
    function Ask(const ASql: string): string;
    procedure SkipFailed(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction);
    procedure Calculate(ADataSet: TDataSet);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure On_ByDefaultAndMayBeOff;
    procedure QueryField_EveryWayIn;
    procedure QueryField_Takes;
    procedure Arithmetic_OfDoublesIsRounded;
    procedure Arithmetic_RealDigitsRaise;
    procedure Arithmetic_OfSingles;
    procedure Arithmetic_InDeltasAndParams;
    procedure LargeDouble_IsSaved;
    procedure Message_SaysWhatToDo;
    procedure WholeNumberField;
    procedure ColumnDecimals_FromTheTable;
    procedure UnknownColumns_NeverRaise;
    procedure CalculatedField_NeverRaises;
    procedure ReadValues_NeverRaise;
    procedure PersistentFields;
    procedure MoreDigitsThanTheField;
    procedure MemoryDataSet_AsksItsSize;
    procedure ApplyUpdates_ChecksWhatItSaves;
    procedure CustomSql_ChecksNewValues;
    procedure Param_WithNumericScale;
    procedure Param_BeyondSqlite;
    procedure Select_IsNotChecked;
    procedure Reopened_WithOtherColumns;
  end;

implementation

function Dec(const AText: string): TDecimal;
begin
  Result := TDecimal.Parse(AText);
end;

procedure TDecimalLossTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.RaiseOnDecimalLoss := True;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE pay (id INTEGER PRIMARY KEY, amount NUMERIC(12,2), rate DECIMAL(8, 5), ' +
    'won DECIMAL(15), loose NUMERIC, weight REAL, days BIGINT)');
  FDatabase.Connection.Execute('INSERT INTO pay VALUES (1, 1.255, 0.5, 100, 0.123456, 0.1, 3)');

  FQuery := TQuery.Create(nil);
  FQuery.Database := FDatabase;
  FQuery.SQL.Text := 'SELECT id, amount, rate, won, loose, weight, days, amount * 1.1 AS taxed FROM pay ORDER BY id';
  FQuery.TableName := 'pay';
  FQuery.KeyFields := 'id';
end;

procedure TDecimalLossTests.TearDown;
begin
  FreeAndNil(FQuery);
  FreeAndNil(FDatabase);
end;

procedure TDecimalLossTests.OpenPay;
begin
  FQuery.Open;
  FQuery.Edit;
end;

function TDecimalLossTests.Loss(const AWrite: TProc): string;
begin
  Result := '';
  try
    AWrite();
  except
    on E: EDecimalLoss do
      Result := E.Message;
  end;
end;

function TDecimalLossTests.Ask(const ASql: string): string;
begin
  var Reader := TQuery.Create(nil);
  try
    Reader.Database := FDatabase;
    Reader.SQL.Text := ASql;
    Reader.Open;
    Result := Reader.Fields[0].AsString;
  finally
    Reader.Free;
  end;
end;

procedure TDecimalLossTests.SkipFailed(ASender: TObject; const ADelta: TDeltaRecord; const AError: string;
  var AAction: TReconcileAction);
begin
  FErrors := FErrors + AError;
  AAction := raSkip;
end;

procedure TDecimalLossTests.Calculate(ADataSet: TDataSet);
begin
  ADataSet.FieldByName('Tax').AsCurrency := 1.2345;
end;

procedure TDecimalLossTests.On_ByDefaultAndMayBeOff;
begin
  var Database := TDatabase.Create(nil);
  try
    Chk.IsTrue(Database.RaiseOnDecimalLoss);
  finally
    Database.Free;
  end;

  FDatabase.RaiseOnDecimalLoss := False;
  OpenPay;
  FQuery.FieldByName('amount').AsString := '1.234';
  FQuery.FieldByName('days').AsFloat := 2.6;
  FQuery.Post;
  Chk.AreEqual('1.234', Ask('select amount from pay'));
end;

procedure TDecimalLossTests.QueryField_EveryWayIn;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  Amount.AsDecimal := Dec('7.77');
  Chk.IsTrue(Loss(procedure begin Amount.AsDecimal := Dec('1.234'); end) <> '', 'AsDecimal');
  Chk.IsTrue(Loss(procedure begin Amount.AsCurrency := 1.234; end) <> '', 'AsCurrency');
  Chk.IsTrue(Loss(procedure begin Amount.AsFloat := 1.234; end) <> '', 'AsFloat');
  Chk.IsTrue(Loss(procedure begin Amount.AsString := '1.234'; end) <> '', 'AsString');
  Chk.IsTrue(Loss(procedure begin Amount.Text := '1.234'; end) <> '', 'Text');
  Chk.IsTrue(Loss(procedure begin Amount.AsBCD := StrToBCD('1.234', TFormatSettings.Invariant); end) <> '', 'AsBCD');
  Chk.IsTrue(Loss(procedure begin Amount.Value := 1.234; end) <> '', 'Value');
  Chk.IsTrue(Loss(procedure begin Amount.Value := VarFMTBcdCreate(StrToBCD('1.234', TFormatSettings.Invariant)); end) <> '', 'Value of a BCD');
  Chk.IsTrue(Loss(procedure begin FQuery['amount'] := 0.005; end) <> '', 'FieldValues');
  Chk.AreEqual('7.77', Amount.AsDecimal.ToString, 'the field keeps what it had');
end;

procedure TDecimalLossTests.QueryField_Takes;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  Amount.AsString := '12.500';
  Amount.AsDecimal := Dec('1.230000');
  Amount.AsInteger := 5;
  Amount.Clear;
  Amount.AsFloat := 0.1 + 0.2;
  Chk.AreEqual('0.3', Amount.AsDecimal.ToString);
  Amount.AsFloat := 1234.1 * 3;
  Amount.Value := 0.1 + 0.7;
  Amount.AsCurrency := 1234567890.12;
  Amount.AsString := '';
  Chk.IsTrue(Amount.IsNull);
  Amount.AsString := '1,234.50';
  FQuery.FieldByName('rate').AsFloat := 0.12345;
  FQuery.Post;
  Chk.AreEqual('1234.5', Ask('select amount from pay'));
end;

{ 0.1 added a thousand times: 99.9999999999986 }
function SumOfTenths: Double;
begin
  Result := 0;
  for var I := 1 to 1000 do
    Result := Result + 0.1;
end;

procedure TDecimalLossTests.Arithmetic_OfDoublesIsRounded;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  Amount.AsFloat := SumOfTenths;
  Chk.IsTrue(Amount.AsFloat = 100, 'AsFloat');
  Amount.Value := SumOfTenths;
  Chk.IsTrue(Amount.AsFloat = 100, 'Value');
  var Large: Double := 1000000.1;
  Amount.AsFloat := Large - 1000000;
  Chk.IsTrue(Amount.AsFloat = 0.1, 'a difference');
  Amount.AsFloat := 0.1 + 0.2;
  Chk.IsTrue(Amount.AsFloat = 0.3, 'the last digit of a Double');
  FQuery.FieldByName('days').AsFloat := SumOfTenths;
  Chk.AreEqual(100, FQuery.FieldByName('days').AsInteger, 'a whole number');
  FQuery.Post;
  Chk.AreEqual('0.3', Ask('select amount from pay'));
end;

procedure TDecimalLossTests.Arithmetic_RealDigitsRaise;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  for var Value in [1.234, 0.001, 1.2301, 1.23001, 99999999.999, 123456789.011, 12345678901.231] do
  begin
    var Number: Double := Value;
    Chk.IsTrue(Loss(procedure begin Amount.AsFloat := Number; end) <> '', FloatToStr(Number));
  end;
  { the same digits written as a decimal are meant }
  Chk.IsTrue(Loss(procedure begin Amount.AsDecimal := Dec('99.9999999999986'); end) <> '', 'AsDecimal');
  Chk.IsTrue(Loss(procedure begin Amount.AsString := '99.9999999999986'; end) <> '', 'AsString');
  Chk.IsTrue(Loss(procedure begin Amount.AsCurrency := 99.9999; end) <> '', 'AsCurrency');
  Chk.IsTrue(Loss(procedure begin FQuery.FieldByName('days').AsFloat := 99.999; end) <> '', 'a whole number');
end;

procedure TDecimalLossTests.Arithmetic_OfSingles;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  var Sum: Single := 0;
  for var I := 1 to 10 do
    Sum := Sum + 0.1;
  Amount.Value := VarAsType(Sum, varSingle);
  Chk.IsTrue(Amount.AsFloat = 1, 'a sum');
  Amount.Value := VarAsType(0.1, varSingle);
  Chk.IsTrue(Amount.AsFloat = 0.1, 'the number, not 0.100000001490116');
  Chk.IsTrue(Loss(procedure begin Amount.Value := VarAsType(1.234, varSingle); end) <> '');
end;

procedure TDecimalLossTests.Arithmetic_InDeltasAndParams;
begin
  FDatabase.RaiseOnDecimalLoss := False;
  FQuery.CachedUpdates := True;
  FQuery.OnReconcileError := SkipFailed;
  OpenPay;
  FQuery.FieldByName('amount').AsFloat := SumOfTenths;
  FQuery.Post;
  FDatabase.RaiseOnDecimalLoss := True;
  FQuery.ApplyUpdates;
  Chk.AreEqual('', FErrors);
  Chk.IsTrue(FDatabase.Connection.QueryInt('select count(*) from pay where amount = 100') = 1, 'a delta');

  FQuery.Close;
  FQuery.SQL.Text := 'update pay set amount = :a';
  FQuery.ParamByName('a').NumericScale := 2;
  var Large: Double := 1000000.1;
  FQuery.ParamByName('a').AsFloat := Large - 1000000;
  FQuery.ExecSQL;
  Chk.IsTrue(FDatabase.Connection.QueryInt('select count(*) from pay where amount = 0.1') = 1, 'a parameter');
end;

procedure TDecimalLossTests.LargeDouble_IsSaved;
begin
  OpenPay;
  var Amount := FQuery.FieldByName('amount');
  var Number: Double := 8069863259336.4;
  Amount.AsFloat := Number;
  Amount.Value := Number;
  Chk.AreEqual('8069863259336.4', Amount.AsDecimal.ToString);
  FQuery.Post;
  Chk.AreEqual('8069863259336.4', Ask('select amount from pay'));
end;

procedure TDecimalLossTests.Message_SaysWhatToDo;
begin
  OpenPay;
  var Text := Loss(procedure begin FQuery.FieldByName('amount').AsDecimal := Dec('1.2345'); end);
  Chk.Contains(Text, 'amount');
  Chk.Contains(Text, '1.2345');
  Chk.Contains(Text, '4');
  Chk.Contains(Text, 'Value.Round(2)');
end;

procedure TDecimalLossTests.WholeNumberField;
begin
  OpenPay;
  var Days := FQuery.FieldByName('days');
  Chk.IsTrue(Loss(procedure begin Days.AsFloat := 2.5; end) <> '', 'AsFloat');
  Chk.IsTrue(Loss(procedure begin Days.AsCurrency := 2.5; end) <> '', 'AsCurrency');
  Chk.IsTrue(Loss(procedure begin Days.Value := 2.5; end) <> '', 'Value');
  Chk.IsTrue(Loss(procedure begin Days.AsDecimal := Dec('2.5'); end) <> '', 'AsDecimal');
  Days.AsFloat := 3.0;
  Days.Value := 4;
  Chk.AreEqual(4, Days.AsInteger);
end;

procedure TDecimalLossTests.ColumnDecimals_FromTheTable;
begin
  FQuery.Open;
  Chk.AreEqual(2, FQuery.FieldByName('amount').ColumnDecimals);
  Chk.AreEqual(5, FQuery.FieldByName('rate').ColumnDecimals);
  Chk.AreEqual(0, FQuery.FieldByName('won').ColumnDecimals);
  Chk.AreEqual(-1, FQuery.FieldByName('loose').ColumnDecimals);
  Chk.AreEqual(-1, FQuery.FieldByName('weight').ColumnDecimals);
  Chk.AreEqual(-1, FQuery.FieldByName('taxed').ColumnDecimals);
end;

procedure TDecimalLossTests.UnknownColumns_NeverRaise;
begin
  OpenPay;
  FQuery.FieldByName('loose').AsString := '0.123456789';
  FQuery.FieldByName('weight').AsFloat := 1 / 3;
  FQuery.FieldByName('weight').AsString := '0.1234567890123456789';
  FQuery.Post;
  Chk.AreEqual('0.123456789', Ask('select loose from pay'));
end;

procedure TDecimalLossTests.CalculatedField_NeverRaises;
begin
  var Amount := TBCDField.Create(FQuery);
  Amount.FieldName := 'amount';
  Amount.DataSet := FQuery;
  var Tax := TBCDField.Create(FQuery);
  Tax.FieldName := 'Tax';
  Tax.Size := 2;
  Tax.FieldKind := fkCalculated;
  Tax.DataSet := FQuery;
  FQuery.OnCalcFields := Calculate;
  FQuery.Open;
  Chk.AreEqual('1.2345', Tax.AsDecimal.ToString);
  FQuery.Edit;
  Amount.AsCurrency := 5;
  Chk.AreEqual('1.2345', Tax.AsDecimal.ToString, 'while editing');
  FQuery.Post;
end;

{ SQLite keeps 1.255 in a NUMERIC(12,2): the row is read, changed elsewhere and saved }
procedure TDecimalLossTests.ReadValues_NeverRaise;
begin
  OpenPay;
  Chk.AreEqual('1.255', FQuery.FieldByName('amount').AsDecimal.ToString);
  FQuery.FieldByName('days').AsInteger := 9;
  FQuery.Post;
  Chk.AreEqual('9', Ask('select days from pay'));
end;

procedure TDecimalLossTests.PersistentFields;
begin
  var Amount := TFMTBCDField.Create(FQuery);
  Amount.FieldName := 'amount';
  Amount.Size := 8;
  Amount.DataSet := FQuery;
  var Rate := TBCDField.Create(FQuery);
  Rate.FieldName := 'rate';
  Rate.DataSet := FQuery;
  OpenPay;
  Chk.IsTrue(Loss(procedure begin Amount.AsString := '1.234'; end) <> '', 'the column keeps 2, not the field''s Size');
  Chk.IsTrue(Loss(procedure begin Amount.AsFloat := 1.234; end) <> '');
  Amount.AsFloat := 0.1 + 0.2;
  Chk.AreEqual('0.3', Amount.AsDecimal.ToString);
  { the column keeps five decimals, a Currency does not }
  var Refused := '';
  try
    Rate.AsDecimal := Dec('0.12345');
  except
    on E: EDatabaseError do
      Refused := E.Message;
  end;
  Chk.Contains(Refused, '0.12345');
end;

procedure TDecimalLossTests.MoreDigitsThanTheField;
begin
  OpenPay;
  var Refused := '';
  try
    FQuery.FieldByName('amount').AsString := '1234567890123456.78';
  except
    on E: EDatabaseError do
      Refused := E.Message;
  end;
  Chk.Contains(Refused, '1234567890123456.78');
end;

procedure TDecimalLossTests.MemoryDataSet_AsksItsSize;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Two', ftBCD, 2);
    Table.AddField('Six', ftFMTBcd, 6);
    Table.AddField('Loose', ftFMTBcd, 0);
    Table.AddField('Real', ftFloat, 0);
    Table.Open;
    Table.Append;
    Table.FieldByName('Two').AsCurrency := 1.234;
    Table.RaiseOnDecimalLoss := True;
    Chk.IsTrue(Loss(procedure begin Table.FieldByName('Two').AsCurrency := 1.234; end) <> '', 'ftBCD');
    Chk.IsTrue(Loss(procedure begin Table.FieldByName('Six').AsString := '0.1234567'; end) <> '', 'ftFMTBcd');
    Table.FieldByName('Two').AsCurrency := 1.23;
    Table.FieldByName('Six').AsString := '0.123456';
    Table.FieldByName('Loose').AsString := '0.123456789';
    Table.FieldByName('Real').AsFloat := 1 / 3;
    Table.Post;
  finally
    Table.Free;
  end;
end;

procedure TDecimalLossTests.ApplyUpdates_ChecksWhatItSaves;
begin
  FDatabase.RaiseOnDecimalLoss := False;
  FQuery.CachedUpdates := True;
  FQuery.OnReconcileError := SkipFailed;
  FQuery.SQL.Text := 'SELECT id, amount FROM pay ORDER BY id';
  OpenPay;
  FQuery.FieldByName('amount').AsString := '9.999';
  FQuery.Post;
  FQuery.Append;
  FQuery.FieldByName('id').AsInteger := 2;
  FQuery.FieldByName('amount').AsString := '9.99';
  FQuery.Post;
  FDatabase.RaiseOnDecimalLoss := True;
  FQuery.ApplyUpdates;
  Chk.Contains(FErrors, '9.999');
  Chk.AreEqual('1.255', Ask('select amount from pay where id = 1'), 'the update is refused');
  Chk.AreEqual('9.99', Ask('select amount from pay where id = 2'));
end;

procedure TDecimalLossTests.CustomSql_ChecksNewValues;
begin
  FQuery.SQLUpdate.Text := 'update pay set amount = :amount, days = :days where id = :OLD_id and amount = :OLD_amount';
  OpenPay;
  FQuery.FieldByName('days').AsInteger := 7;
  FQuery.Post;
  Chk.AreEqual('7', Ask('select days from pay'), 'an amount that was read is written back');
  FQuery.Edit;
  FQuery.FieldByName('amount').AsString := '2.5';
  FQuery.Post;
  Chk.AreEqual('2.5', Ask('select amount from pay'));
end;

procedure TDecimalLossTests.Param_WithNumericScale;
begin
  FQuery.SQL.Text := 'update pay set amount = :a';
  FQuery.ParamByName('a').AsDecimal := Dec('1.234');
  FQuery.ExecSQL;
  Chk.AreEqual('1.234', Ask('select amount from pay'), 'what the column keeps is not known');

  FQuery.ParamByName('a').NumericScale := 2;
  FQuery.ParamByName('a').AsDecimal := Dec('5.678');
  Chk.Contains(Loss(procedure begin FQuery.ExecSQL; end), '5.678');
  FQuery.ParamByName('a').AsFloat := 5.678;
  Chk.Contains(Loss(procedure begin FQuery.ExecSQL; end), '5.678');
  FQuery.ParamByName('a').AsFloat := 0.1 + 0.2;
  FQuery.ExecSQL;
  FQuery.ParamByName('a').AsDecimal := Dec('5.68');
  FQuery.ExecSQL;
  Chk.AreEqual('5.68', Ask('select amount from pay'));
end;

procedure TDecimalLossTests.Param_BeyondSqlite;
begin
  FQuery.SQL.Text := 'update pay set loose = :a';
  FQuery.ParamByName('a').AsDecimal := Dec('0.12345678901234567890');
  Chk.Contains(Loss(procedure begin FQuery.ExecSQL; end), 'SQLite');
  FQuery.ParamByName('a').AsDecimal := Dec('9999999999999999');
  FQuery.ExecSQL;
  FQuery.ParamByName('a').AsDecimal := Dec('0.123456789012345');
  FQuery.ExecSQL;
  FQuery.ParamByName('a').AsCurrency := 922337203685.4775;
  FQuery.ExecSQL;
end;

procedure TDecimalLossTests.Select_IsNotChecked;
begin
  FQuery.SQL.Text := 'select count(*) from pay where amount > :a';
  FQuery.ParamByName('a').AsDecimal := Dec('1') / Dec('3');
  FQuery.Open;
  Chk.AreEqual(1, FQuery.Fields[0].AsInteger);
end;

procedure TDecimalLossTests.Reopened_WithOtherColumns;
begin
  var Amount := TFloatField.Create(FQuery);
  Amount.FieldName := 'amount';
  Amount.DataSet := FQuery;
  FQuery.Open;
  Chk.AreEqual(2, Amount.ColumnDecimals);
  FQuery.Close;
  FQuery.SQL.Text := 'select id, loose as amount from pay';
  FQuery.Open;
  Chk.AreEqual(-1, Amount.ColumnDecimals);
end;

initialization
  RegisterTest(TDecimalLossTests);

end.
