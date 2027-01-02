/// <summary><c>AsDecimal</c> of fields and parameters: the digits written are the digits read, or an exception.</summary>
unit AsDecimalTests;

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
  Data.JsonDataSet,
  Data.MemoryDataSet;
{$ENDREGION}

type
  TAsDecimalTests = class(TTestCase)
  private
    /// <summary>Each number in a field of this type, while editing and posted.</summary>
    procedure Holds(AType: TFieldType; ASize: Integer; const ANumbers: array of string);
    /// <summary>Each number refused, the field left as it was.</summary>
    procedure Refuses(AType: TFieldType; ASize: Integer; const ANumbers: array of string);
  published
    procedure WholeNumberFields;
    procedure CurrencyFields;
    procedure FmtBcdField;
    procedure FloatField;
    procedure SingleField;
    procedure TextFields;
    procedure FieldsWithoutANumber;
    procedure Null_IsZero;
    procedure Text_ReadsBothWays;
    procedure DoubleField_OfASum;
    procedure CalculatedField;
    procedure JsonDataSet;
    procedure Param_KeepsEveryDigit;
    procedure Param_OfOtherTypes;
    procedure Param_ToAField;
    procedure Conversions;
    procedure LargeAmounts_AreWhatWasWritten;
  end;

implementation

function OneField(AType: TFieldType; ASize: Integer): TMemoryDataSet;
begin
  Result := TMemoryDataSet.Create(nil);
  Result.AddField('Amount', AType, ASize);
  Result.Open;
end;

procedure TAsDecimalTests.Holds(AType: TFieldType; ASize: Integer; const ANumbers: array of string);
begin
  var Table := OneField(AType, ASize);
  try
    var Amount := Table.FieldByName('Amount');
    for var Text in ANumbers do
    begin
      Table.Append;
      Amount.AsDecimal := TDecimal.Parse(Text);
      Chk.AreEqual(Text, Amount.AsDecimal.ToString, FieldTypeNames[AType] + ' while editing');
      Table.Post;
      Chk.AreEqual(Text, Amount.AsDecimal.ToString, FieldTypeNames[AType] + ' posted');
    end;
  finally
    Table.Free;
  end;
end;

procedure TAsDecimalTests.Refuses(AType: TFieldType; ASize: Integer; const ANumbers: array of string);
begin
  var Table := OneField(AType, ASize);
  try
    var Amount := Table.FieldByName('Amount');
    for var Text in ANumbers do
    begin
      Table.Append;
      var Answer := 'taken';
      try
        Amount.AsDecimal := TDecimal.Parse(Text);
      except
        on E: EDatabaseError do
          Answer := E.Message;
      end;
      Chk.IsTrue(Answer.Contains('Amount'), FieldTypeNames[AType] + ' ' + Text + ': ' + Answer);
      Chk.IsTrue(Amount.IsNull, FieldTypeNames[AType] + ' ' + Text + ' is not kept');
      Table.Cancel;
    end;
  finally
    Table.Free;
  end;
end;

procedure TAsDecimalTests.WholeNumberFields;
begin
  Holds(ftInteger, 0, ['0', '-2147483648', '2147483647']);
  Holds(ftLargeint, 0, ['9223372036854775807', '-9223372036854775808', '9999999999999999']);
  Holds(ftSmallint, 0, ['32767']);
  Refuses(ftInteger, 0, ['0.5', '2147483648', '99999999999999999999']);
  Refuses(ftLargeint, 0, ['2.5', '9223372036854775808']);
  Refuses(ftSmallint, 0, ['32768']);
end;

procedure TAsDecimalTests.CurrencyFields;
begin
  Holds(ftBCD, 4, ['0', '0.0001', '-12.5', '922337203685477.5807']);
  Holds(ftCurrency, 0, ['0.0001', '922337203685477.5807', '12345678901234.56']);
  Refuses(ftBCD, 4, ['0.00001', '922337203685477.5808']);
  Refuses(ftCurrency, 0, ['0.00001', '922337203685478']);
end;

procedure TAsDecimalTests.FmtBcdField;
begin
  Holds(ftFMTBcd, 10, ['0', '9999999999999999', '-0.0000000001', '12345678901234567890123456789012345678.0123456789']);
  Refuses(ftFMTBcd, 10, [StringOfChar('9', 65)]);
end;

{ what TQuery makes of a NUMERIC column }
procedure TAsDecimalTests.FloatField;
begin
  Holds(ftFloat, 0, ['0.1', '922337203685477.5807', '9007199254740991', '0.123456789012345', '1000000000000000000000']);
  Refuses(ftFloat, 0, ['9999999999999999', '1234567890123456.78', '0.12345678901234567']);
end;

procedure TAsDecimalTests.SingleField;
begin
  Holds(ftSingle, 0, ['0.1', '1234.567', '16777216']);
  Refuses(ftSingle, 0, ['12345678.9', '0.12345678']);
end;

procedure TAsDecimalTests.TextFields;
begin
  Holds(ftWideString, 40, ['1234.5', '12345678901234567890.123456789']);
  Holds(ftWideMemo, 0, ['12345678901234567890.123456789']);
  Refuses(ftWideString, 5, ['123456', '-1234.5']);
end;

procedure TAsDecimalTests.FieldsWithoutANumber;
begin
  Refuses(ftDateTime, 0, ['1']);
  Refuses(ftBoolean, 0, ['1']);
end;

procedure TAsDecimalTests.Null_IsZero;
begin
  for var FieldType in [ftInteger, ftLargeint, ftFloat, ftBCD, ftFMTBcd, ftCurrency, ftWideString] do
  begin
    var Table := OneField(FieldType, if FieldType = ftWideString then 20 else 0);
    try
      Table.Append;
      Chk.IsTrue(Table.Fields[0].AsDecimal.IsZero, FieldTypeNames[FieldType]);
    finally
      Table.Free;
    end;
  end;
end;

procedure TAsDecimalTests.Text_ReadsBothWays;
begin
  var Table := OneField(ftWideString, 20);
  try
    Table.Append;
    Table.Fields[0].AsString := '1,234.5';
    Chk.AreEqual('1234.5', Table.Fields[0].AsDecimal.ToString);
    Table.Fields[0].AsString := 'twelve';
    var Answer := '';
    try
      Table.Fields[0].AsDecimal;
    except
      on E: EConvertError do
        Answer := E.Message;
    end;
    Chk.IsTrue(Answer.Contains('Amount') and Answer.Contains('twelve'), Answer);
  finally
    Table.Free;
  end;
end;

procedure TAsDecimalTests.DoubleField_OfASum;
begin
  var Table := OneField(ftFloat, 0);
  try
    Table.Append;
    Table.Fields[0].AsFloat := 0.1 + 0.2;
    Chk.AreEqual('0.3', Table.Fields[0].AsDecimal.ToString);
  finally
    Table.Free;
  end;
end;

type
  TCalculating = class
    procedure Calculate(ADataSet: TDataSet);
  end;

procedure TCalculating.Calculate(ADataSet: TDataSet);
begin
  ADataSet.FieldByName('Tax').AsDecimal := (ADataSet.FieldByName('Amount').AsDecimal * TDecimal.Parse('0.1')).Round(2);
end;

procedure TAsDecimalTests.CalculatedField;
begin
  var Calculating := TCalculating.Create;
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Amount', ftBCD, 4);
    Table.FieldDefs.Update;
    var Amount := TBCDField.Create(Table);
    Amount.FieldName := 'Amount';
    Amount.DataSet := Table;
    var Tax := TBCDField.Create(Table);
    Tax.FieldName := 'Tax';
    Tax.FieldKind := fkCalculated;
    Tax.DataSet := Table;
    Table.OnCalcFields := Calculating.Calculate;
    Table.Open;
    Table.Append;
    Amount.AsDecimal := TDecimal.Parse('1234.55');
    Table.Post;
    Chk.AreEqual('123.46', Tax.AsDecimal.ToString);
  finally
    Table.Free;
    Calculating.Free;
  end;
end;

procedure TAsDecimalTests.JsonDataSet;
begin
  var Table := TJsonDataSet.Create(nil);
  try
    Table.AttachJson('[{"a": 12345678901234.56, "b": "12345678901234567890.12"}]');
    Table.Open;
    Chk.AreEqual('12345678901234.56', Table.FieldByName('a').AsDecimal.ToString);
    Chk.AreEqual('12345678901234567890.12', Table.FieldByName('b').AsDecimal.ToString);
    Table.Edit;
    Table.FieldByName('a').AsDecimal := TDecimal.Parse('92233720368547.58');
    Table.Post;
    Chk.AreEqual('92233720368547.58', Table.FieldByName('a').AsDecimal.ToString);
  finally
    Table.Free;
  end;
end;

procedure TAsDecimalTests.Param_KeepsEveryDigit;
begin
  var Params := TParams.Create(nil);
  try
    var Param := Params.CreateParam(ftUnknown, 'Amount', ptInput);
    Chk.IsTrue(Param.AsDecimal.IsZero, 'nothing is 0');
    for var Text in ['0', '0.00005', '9999999999999999', '-12345678901234567890123456789012345678.0123456789'] do
    begin
      Param.AsDecimal := TDecimal.Parse(Text);
      Chk.AreEqual(Text, Param.AsDecimal.ToString);
      Chk.IsTrue(Param.DataType = ftFMTBcd, 'an ftFMTBcd');
    end;

    var Refused := False;
    try
      Param.AsDecimal := TDecimal.Parse(StringOfChar('9', 65));
    except
      on ERangeError do
        Refused := True;
    end;
    Chk.IsTrue(Refused, '65 digits');
  finally
    Params.Free;
  end;
end;

procedure TAsDecimalTests.Param_OfOtherTypes;
begin
  var Params := TParams.Create(nil);
  try
    var Param := Params.CreateParam(ftUnknown, 'Amount', ptInput);
    Param.AsInteger := -12;
    Chk.AreEqual('-12', Param.AsDecimal.ToString);
    Param.AsLargeInt := High(Int64);
    Chk.AreEqual('9223372036854775807', Param.AsDecimal.ToString);
    Param.AsCurrency := 12345678901234.56;
    Chk.AreEqual('12345678901234.56', Param.AsDecimal.ToString);
    Param.AsFloat := 0.1 + 0.2;
    Chk.AreEqual('0.3', Param.AsDecimal.ToString);
    Param.AsString := '1234567890123456789.5';
    Chk.AreEqual('1234567890123456789.5', Param.AsDecimal.ToString);
  finally
    Params.Free;
  end;
end;

procedure TAsDecimalTests.Param_ToAField;
begin
  var Table := OneField(ftFMTBcd, 10);
  var Params := TParams.Create(nil);
  try
    var Param := Params.CreateParam(ftUnknown, 'Amount', ptInput);
    Param.AsDecimal := TDecimal.Parse('12345678901234567890.123456789');
    Table.Append;
    Param.AssignToField(Table.Fields[0]);
    Chk.AreEqual('12345678901234567890.123456789', Table.Fields[0].AsDecimal.ToString);
    Param.Clear;
    Param.AssignFromField(Table.Fields[0]);
    Chk.AreEqual('12345678901234567890.123456789', Param.AsDecimal.ToString);
  finally
    Params.Free;
    Table.Free;
  end;
end;

procedure TAsDecimalTests.Conversions;
begin
  Chk.AreEqual('922337203685.4775', FloatToDecimal(922337203685.4775).ToString, 'the Double of an amount');
  Chk.AreEqual('9007199254740991', FloatToDecimal(9007199254740991).ToString, 'a whole Double');
  Chk.AreEqual('0.3', FloatToDecimal(0.1 + 0.2).ToString);
  Chk.AreEqual('-12.5', BcdToDecimal(DecimalToBcd(TDecimal.Parse('-12.5'))).ToString);
  Chk.AreEqual('1.5', VarToDecimal('1.5').ToString);
  Chk.AreEqual('1.5', VarToDecimal(1.5).ToString);
end;

{ above 2^39 several amounts are one Double: it stands for the shortest }
procedure TAsDecimalTests.LargeAmounts_AreWhatWasWritten;

  function NumberOf(const AText: string): Double;
  begin
    Result := StrToFloat(AText, TFormatSettings.Invariant);
  end;

begin
  for var Text in ['8069863259336.4', '-8069863259336.4', '549755813888.1', '12345678901234.56', '123456789012345.67',
    '70000000000000.99', '922337203685.4775'] do
  begin
    Chk.AreEqual(Text, FloatToDecimal(NumberOf(Text)).ToString);
    Chk.AreEqual(Text, BcdToStr(DoubleToBCD(NumberOf(Text)), TFormatSettings.Invariant), 'a BCD');
    var Product: Variant := VarFMTBcdCreate(StrToBCD('1', TFormatSettings.Invariant)) * NumberOf(Text);
    Chk.AreEqual(Text, BcdToStr(VarToBCD(Product), TFormatSettings.Invariant), 'a factor of a BCD');

    for var Kind in [ftFloat, ftCurrency, ftBCD, ftFMTBcd] do
    begin
      var Table := OneField(Kind, 4);
      try
        Table.Append;
        var Field := Table.Fields[0];
        Field.AsFloat := NumberOf(Text);
        Chk.AreEqual(Text, CurrToStr(Field.AsCurrency, TFormatSettings.Invariant), FieldTypeNames[Kind] + ' AsCurrency');
        Chk.AreEqual(Text, Field.AsDecimal.ToString, FieldTypeNames[Kind] + ' AsDecimal');
        { an amount that is not the shortest keeps its digits }
        Field.AsCurrency := 8069863259336.4004;
        Table.Post;
        Chk.AreEqual('8069863259336.4004', CurrToStr(Field.AsCurrency, TFormatSettings.Invariant), FieldTypeNames[Kind] + ' posted');
      finally
        Table.Free;
      end;
    end;

    var Params := TParams.Create(nil);
    try
      var Param := Params.CreateParam(ftFloat, 'Amount', ptInput);
      Param.AsFloat := NumberOf(Text);
      Chk.AreEqual(Text, CurrToStr(Param.AsCurrency, TFormatSettings.Invariant), 'a parameter');
    finally
      Params.Free;
    end;
  end;

  { two decimals never become four }
  var Wrong := 0;
  for var I := 1 to 20000 do
  begin
    var Cents: Int64 := 10000000000000 + Int64(I) * 4503599627;
    var Text := (TDecimal(Cents) / 100).ToString;
    if FloatToDecimal(NumberOf(Text)).ToString <> Text then
      Inc(Wrong);
  end;
  Chk.AreEqual(0, Wrong);
end;

initialization
  RegisterTest(TAsDecimalTests);

end.
