/// <summary>TField.CalcExpression: calculated fields worked out from an expression instead of OnCalcFields.</summary>
unit CalcExpressionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Diagnostics,
  System.Json,
  Data.DB,
  Data.MemoryDataSet,
  Data.JsonDataSet,
  Data.Sql.Components,
  LumiTests;
{$ENDREGION}

type
  [Tests]
  TCalcExpressionTests = class
  private
    FRows: TDataSet;
    FDatabase: TDatabase;
    FEvents: string;
    function  AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind = fkData;
      const AExpression: string = ''; ASize: Integer = 0): TField;
    { price, quantity, note, day, and the fields a test added before }
    procedure OpenRows;
    procedure Put(APrice, AQuantity: Variant);
    { the message with which the rows do not open }
    function  Refused: string;
    procedure Changed(Sender: TField);
    procedure AddOne(ADataSet: TDataSet);
    procedure Nothing(ADataSet: TDataSet);
  public
    [TearDown] procedure TearDown;
    [Test] procedure FollowsItsFields;
    [Test] procedure Null_GivesNull;
    [Test] procedure Stored_IsSortedFilteredSummed;
    [Test] procedure Stored_CancelTakesItBack;
    [Test] procedure OfOtherCalculated_InAnyOrder;
    [Test] procedure RoundsToTheField;
    [Test] procedure Text_IsJoinedAndCut;
    [Test] procedure Dates;
    [Test] procedure Condition_HasThreeAnswers;
    [Test] procedure Handler_ComesAfter;
    [Test] procedure ReadOnly_GetsItToo;
    [Test] procedure Tells_ItsChange;
    [Test] procedure OfALookup;
    [Test] procedure Mistakes_AreToldOnOpen;
    [Test] procedure Corrected_Opens;
    [Test] procedure Open_RefusesAChange;
    [Test] procedure Closed_And_Opened;
    [Test] procedure OrdinaryStoredField_IsLeftAlone;
    [Test] procedure Query_IsNotSent;
    [Test] procedure Query_ServerColumn_IsReplaced;
    [Test] procedure Json_Rows;
    [Test] procedure Form_KeepsIt;
    [Test] procedure ManyRows;
  end;

implementation

procedure TCalcExpressionTests.TearDown;
begin
  FreeAndNil(FRows);
  FreeAndNil(FDatabase);
  FEvents := '';
end;

function TCalcExpressionTests.AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind;
  const AExpression: string; ASize: Integer): TField;
begin
  if FRows = nil then
    FRows := TMemoryDataSet.Create(nil);
  Result := AClass.Create(FRows);
  Result.FieldName := AName;
  Result.FieldKind := AKind;
  Result.CalcExpression := AExpression;
  if ASize > 0 then
    Result.Size := ASize;
  Result.DataSet := FRows;
end;

procedure TCalcExpressionTests.OpenRows;
begin
  if (FRows = nil) or (FRows.FindField('price') = nil) then
  begin
    AddField(TCurrencyField, 'price');
    AddField(TIntegerField, 'quantity');
    AddField(TWideStringField, 'note', fkData, '', 30);
    AddField(TDateField, 'day');
  end;
  TMemoryDataSet(FRows).CreateDataSet;
end;

procedure TCalcExpressionTests.Put(APrice, AQuantity: Variant);
begin
  FRows.Append;
  FRows['price'] := APrice;
  FRows['quantity'] := AQuantity;
  FRows.Post;
end;

function TCalcExpressionTests.Refused: string;
begin
  Result := '';
  try
    OpenRows;
  except
    on E: EDatabaseError do
      Result := E.Message;
  end;
  FreeAndNil(FRows);
end;

procedure TCalcExpressionTests.Changed(Sender: TField);
begin
  FEvents := FEvents + Sender.AsString + ' ';
end;

procedure TCalcExpressionTests.AddOne(ADataSet: TDataSet);
begin
  if ADataSet.State = dsCalcFields then
    ADataSet.FieldByName('total').AsCurrency := ADataSet.FieldByName('total').AsCurrency + 1;
end;

procedure TCalcExpressionTests.Nothing(ADataSet: TDataSet);
begin
end;

procedure TCalcExpressionTests.FollowsItsFields;
begin
  AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  OpenRows;
  Put(10, 3);
  Put(2.5, 2);
  Check.Equal('5', FRows.FieldByName('total').AsString);
  FRows.First;
  Check.Equal('30', FRows.FieldByName('total').AsString);

  FRows.Edit;
  FRows['quantity'] := 4;
  Check.Equal('40', FRows.FieldByName('total').AsString);
  FRows.Cancel;
  Check.Equal('30', FRows.FieldByName('total').AsString);
end;

procedure TCalcExpressionTests.Null_GivesNull;
begin
  AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  AddField(TCurrencyField, 'each', fkInternalCalc, 'price / quantity');
  OpenRows;
  Put(10, Null);
  Check.IsTrue(FRows.FieldByName('total').IsNull);
  Put(10, 0);
  Check.Equal('0', FRows.FieldByName('total').AsString);
  Check.IsTrue(FRows.FieldByName('each').IsNull);
end;

procedure TCalcExpressionTests.Stored_IsSortedFilteredSummed;
begin
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * quantity');
  OpenRows;
  Put(10, 3);
  Put(1, 1);
  Put(4, 5);
  var Rows := TMemoryDataSet(FRows);
  Rows.IndexFieldNames := 'total';
  Rows.First;
  Check.Equal('1', Rows.FieldByName('total').AsString);
  Rows.Last;
  Check.Equal('30', Rows.FieldByName('total').AsString);
  Rows.Filter := 'total > 5';
  Rows.Filtered := True;
  Check.Equal(2, Rows.RecordCount);
  Check.Equal('50', VarToStr(Rows.Aggregate(akSum, 'total')));
end;

procedure TCalcExpressionTests.Stored_CancelTakesItBack;
begin
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * quantity');
  OpenRows;
  Put(10, 3);
  FRows.Edit;
  FRows['price'] := 20;
  Check.Equal('60', FRows.FieldByName('total').AsString);
  FRows.Cancel;
  Check.Equal('30', FRows.FieldByName('total').AsString);
end;

procedure TCalcExpressionTests.OfOtherCalculated_InAnyOrder;
begin
  AddField(TCurrencyField, 'payable', fkCalculated, 'total + tax');
  AddField(TCurrencyField, 'tax', fkInternalCalc, 'total * 0.1');
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * quantity');
  OpenRows;
  Put(10, 3);
  Check.Equal('33', FRows.FieldByName('payable').AsString);
  FRows.Edit;
  FRows['quantity'] := 1;
  Check.Equal('11', FRows.FieldByName('payable').AsString);
end;

procedure TCalcExpressionTests.RoundsToTheField;
begin
  AddField(TCurrencyField, 'money', fkCalculated, 'price / 3');
  AddField(TFMTBCDField, 'exact', fkCalculated, 'price / 3', 2);
  AddField(TIntegerField, 'whole', fkCalculated, 'price / 4');
  AddField(TFloatField, 'real', fkCalculated, 'price / 3');
  OpenRows;
  Put(10, 1);
  Check.Equal('3.3333', FRows.FieldByName('money').AsString);
  Check.Equal('3.33', FRows.FieldByName('exact').AsString);
  Check.Equal(3, FRows.FieldByName('whole').AsInteger);
  Check.IsTrue(Abs(FRows.FieldByName('real').AsFloat - 10 / 3) < 1E-12);
end;

procedure TCalcExpressionTests.Text_IsJoinedAndCut;
begin
  AddField(TWideStringField, 'shown', fkCalculated, 'UPPER(note) + ''!''', 10);
  AddField(TWideStringField, 'short', fkInternalCalc, 'note', 2);
  AddField(TWideStringField, 'count', fkCalculated, 'quantity', 10);
  OpenRows;
  Put(1, 7);
  FRows.Edit;
  FRows['note'] := 'abc';
  FRows.Post;
  Check.Equal('ABC!', FRows.FieldByName('shown').AsString);
  Check.Equal('ab', FRows.FieldByName('short').AsString);
  Check.Equal('7', FRows.FieldByName('count').AsString);
end;

procedure TCalcExpressionTests.Dates;
begin
  AddField(TDateField, 'due', fkInternalCalc, 'day + 7');
  AddField(TIntegerField, 'month', fkCalculated, 'MONTH(due)');
  AddField(TIntegerField, 'age', fkCalculated, 'CURRENT_DATE - day');
  OpenRows;
  Put(1, 1);
  FRows.Edit;
  FRows['day'] := Date - 3;
  FRows.Post;
  Check.Equal(3, FRows.FieldByName('age').AsInteger);
  FRows.Edit;
  FRows['day'] := EncodeDate(2027, 1, 28);
  FRows.Post;
  Check.IsTrue(FRows.FieldByName('due').AsDateTime = EncodeDate(2027, 2, 4));
  Check.Equal(2, FRows.FieldByName('month').AsInteger);
end;

procedure TCalcExpressionTests.Condition_HasThreeAnswers;
begin
  AddField(TBooleanField, 'large', fkInternalCalc, 'quantity >= 10 OR price > 100');
  AddField(TBooleanField, 'small', fkCalculated, 'NOT (quantity >= 10)');
  AddField(TBooleanField, 'known', fkCalculated, 'quantity IS NOT NULL');
  AddField(TBooleanField, 'always', fkCalculated, '1');
  OpenRows;
  Put(1, 10);
  Check.Equal(True, FRows.FieldByName('large').AsBoolean);
  Check.Equal(False, FRows.FieldByName('small').AsBoolean);
  Check.Equal(True, FRows.FieldByName('always').AsBoolean);
  Put(1, 2);
  Check.Equal(False, FRows.FieldByName('large').AsBoolean);
  Check.Equal(True, FRows.FieldByName('small').AsBoolean);
  Check.Equal(True, FRows.FieldByName('always').AsBoolean);
  Put(1, Null);
  Check.IsTrue(FRows.FieldByName('large').IsNull);
  Check.IsTrue(FRows.FieldByName('small').IsNull);
  Check.Equal(False, FRows.FieldByName('known').AsBoolean);
  Put(101, Null);
  Check.Equal(True, FRows.FieldByName('large').AsBoolean);
end;

procedure TCalcExpressionTests.Handler_ComesAfter;
begin
  AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  FRows.OnCalcFields := AddOne;
  OpenRows;
  Put(10, 3);
  Check.Equal('31', FRows.FieldByName('total').AsString);
end;

procedure TCalcExpressionTests.ReadOnly_GetsItToo;
begin
  AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity').ReadOnly := True;
  AddField(TCurrencyField, 'kept', fkInternalCalc, 'price * quantity').ReadOnly := True;
  OpenRows;
  Put(10, 3);
  Check.Equal('30', FRows.FieldByName('total').AsString);
  Check.Equal('30', FRows.FieldByName('kept').AsString);
end;

procedure TCalcExpressionTests.Tells_ItsChange;
begin
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * quantity').OnChange := Changed;
  OpenRows;
  Put(10, 3);
  FEvents := '';
  FRows.Edit;
  FRows['price'] := 20;
  FRows['note'] := 'the same total';
  FRows.Post;
  Check.Equal('60 ', FEvents);
end;

procedure TCalcExpressionTests.OfALookup;
begin
  var Goods := autofree TMemoryDataSet.Create(nil);
  Goods.AddField('id', ftInteger);
  Goods.AddField('weight', ftInteger);
  Goods.Open;
  Goods.AppendRecord([3, 250]);

  var Weight := AddField(TIntegerField, 'weight', fkLookup);
  Weight.LookupDataSet := Goods;
  Weight.KeyFields := 'quantity';
  Weight.LookupKeyFields := 'id';
  Weight.LookupResultField := 'weight';
  AddField(TIntegerField, 'load', fkCalculated, 'weight * 2');
  OpenRows;
  Put(1, 3);
  Check.Equal(500, FRows.FieldByName('load').AsInteger);
  FreeAndNil(FRows);
end;

procedure TCalcExpressionTests.Mistakes_AreToldOnOpen;

  procedure Expect(const AKnown, AMessage: string);
  begin
    Check.IsTrue(AMessage.Contains('"total"'), 'names the field: ' + AMessage);
    Check.IsTrue(AMessage.Contains(AKnown), AMessage);
  end;

begin
  AddField(TCurrencyField, 'total', fkCalculated, 'price * amount');
  Expect('amount', Refused);
  AddField(TCurrencyField, 'total', fkCalculated, 'price *');
  Expect('price *', Refused);
  AddField(TCurrencyField, 'total', fkCalculated, 'note');
  Expect('note', Refused);
  AddField(TCurrencyField, 'total', fkCalculated, 'price > 1');
  Expect('price > 1', Refused);
  AddField(TWideStringField, 'total', fkCalculated, 'NEWGUID()', 38);
  Expect('NEWGUID', Refused);
  AddField(TCurrencyField, 'total', fkData, 'price * 2');
  Expect('fkInternalCalc', Refused);
  AddField(TCurrencyField, 'total', fkCalculated, 'total + 1');
  Expect('"total"', Refused);

  AddField(TCurrencyField, 'total', fkCalculated, 'tax * 2');
  AddField(TCurrencyField, 'tax', fkCalculated, 'total * 2');
  Check.IsTrue(Refused.Contains('"tax"'));

  AddField(TCurrencyField, 'total', fkInternalCalc, 'tax * 2');
  AddField(TCurrencyField, 'tax', fkCalculated, 'price * 2');
  Expect('"tax"', Refused);

  { only OnCalcFields would fill it, later }
  AddField(TCurrencyField, 'total', fkCalculated, 'tax * 2');
  AddField(TCurrencyField, 'tax', fkCalculated);
  Expect('"tax"', Refused);
  AddField(TCurrencyField, 'total', fkInternalCalc, 'tax * 2');
  AddField(TCurrencyField, 'tax', fkInternalCalc);
  FRows.OnCalcFields := Nothing;
  Expect('"tax"', Refused);
end;

procedure TCalcExpressionTests.Corrected_Opens;
begin
  var Total := AddField(TCurrencyField, 'total', fkInternalCalc, 'price * amount');
  Check.Raises(EDatabaseError, procedure begin OpenRows; end);
  Check.IsFalse(FRows.Active);
  Total.CalcExpression := 'price * quantity';
  FRows.Open;
  Put(2, 3);
  Check.Equal('6', Total.AsString);
end;

procedure TCalcExpressionTests.Open_RefusesAChange;
begin
  var Total := AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  OpenRows;
  Check.Raises(EDatabaseError, procedure begin Total.CalcExpression := 'price'; end);
  Check.Equal('price * quantity', Total.CalcExpression);
end;

procedure TCalcExpressionTests.Closed_And_Opened;
begin
  var Total := AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  OpenRows;
  Put(10, 3);
  FRows.Close;
  Total.CalcExpression := 'price + quantity';
  FRows.Open;
  FRows.First;
  Check.Equal('13', Total.AsString);
end;

procedure TCalcExpressionTests.OrdinaryStoredField_IsLeftAlone;
begin
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * rate');
  AddField(TCurrencyField, 'rate', fkInternalCalc);
  OpenRows;
  FRows.Append;
  FRows['price'] := 10;
  FRows['rate'] := 2;
  FRows.Post;
  Check.Equal('2', FRows.FieldByName('rate').AsString);
  FRows.Edit;
  FRows['price'] := 20;
  FRows.Post;
  Check.Equal('2', FRows.FieldByName('rate').AsString);
  Check.Equal('40', FRows.FieldByName('total').AsString);
end;

procedure TCalcExpressionTests.Query_IsNotSent;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.ExecSQL('CREATE TABLE sale(id INTEGER PRIMARY KEY, price DECIMAL(12,2), quantity INTEGER)');
  FDatabase.ExecSQL('INSERT INTO sale VALUES(1, 10, 3), (2, 5, 1)');

  var Query := TQuery.Create(nil);
  FRows := Query;
  Query.Database := FDatabase;
  Query.SQL.Text := 'SELECT id, price, quantity FROM sale ORDER BY id';
  Query.TableName := 'sale';
  Query.KeyFields := 'id';
  AddField(TLargeintField, 'id');
  AddField(TFMTBCDField, 'price', fkData, '', 2);
  AddField(TLargeintField, 'quantity');
  var Total := AddField(TFMTBCDField, 'total', fkInternalCalc, 'price * quantity', 2);
  var Tax := AddField(TFMTBCDField, 'tax', fkCalculated, 'total * 0.1', 2);
  Query.Open;
  Check.Equal('30', Total.AsString);
  Check.Equal('3', Tax.AsString);
  Query.Edit;
  Query['quantity'] := 5;
  Query.Post;
  Check.Equal('50', Total.AsString);
  Query.Refresh;
  Query.First;
  Check.Equal('50', Total.AsString);
  Check.Equal('5', VarToStr(FDatabase.ExecSQLScalar('SELECT quantity FROM sale WHERE id = 1')));
end;

procedure TCalcExpressionTests.Query_ServerColumn_IsReplaced;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;

  var Query := TQuery.Create(nil);
  FRows := Query;
  Query.Database := FDatabase;
  Query.SQL.Text := 'SELECT 7 AS price, 99 AS total';
  AddField(TLargeintField, 'price');
  AddField(TLargeintField, 'total', fkInternalCalc, 'price * 2');
  Query.Open;
  Check.Equal('14', Query.FieldByName('total').AsString);
end;

procedure TCalcExpressionTests.Json_Rows;
begin
  var Items := TJsonObject.Parse('[{"price":10,"quantity":3,"rate":2},{"price":1,"quantity":1,"rate":5}]') as TJsonArray;
  try
    var Rows := TJsonDataSet.Create(nil);
    FRows := Rows;
    AddField(TIntegerField, 'price');
    AddField(TIntegerField, 'quantity');
    AddField(TIntegerField, 'rate', fkInternalCalc);
    AddField(TIntegerField, 'total', fkInternalCalc, 'price * quantity');
    AddField(TIntegerField, 'shown', fkCalculated, 'total + rate');
    Rows.AttachArray(Items, False);
    Rows.Open;
    Check.Equal(30, Rows.FieldByName('total').AsInteger);
    Check.Equal(32, Rows.FieldByName('shown').AsInteger);
    Rows.Edit;
    Rows['quantity'] := 4;
    Check.Equal(42, Rows.FieldByName('shown').AsInteger);
    Rows.Post;
    Rows.IndexFieldNames := 'total';
    Rows.First;
    Check.Equal(1, Rows.FieldByName('total').AsInteger);
    Check.IsFalse(Items.ToString.Contains('total'));
    FreeAndNil(FRows);
  finally
    Items.Free;
  end;
end;

procedure TCalcExpressionTests.Form_KeepsIt;
begin
  var Total := AddField(TCurrencyField, 'total', fkCalculated, 'price * quantity');
  Total.Name := 'Total';
  var Stored := autofree TMemoryStream.Create;
  Stored.WriteComponent(Total);
  Stored.Position := 0;
  var Loaded := autofree TCurrencyField.Create(nil);
  Stored.ReadComponent(Loaded);
  Check.Equal('price * quantity', Loaded.CalcExpression);
end;

procedure TCalcExpressionTests.ManyRows;
begin
  AddField(TCurrencyField, 'total', fkInternalCalc, 'price * quantity');
  OpenRows;
  FRows.DisableControls;
  var Watch := TStopwatch.StartNew;
  for var I := 1 to 50000 do
    Put(I, 2);
  WriteLn('50,000 rows with a stored expression: ', Watch.ElapsedMilliseconds, ' ms');
  Check.Equal('100000', FRows.FieldByName('total').AsString);
  Check.IsTrue(Watch.ElapsedMilliseconds < 20000);
end;

initialization
  RegisterTests([TCalcExpressionTests]);

end.
