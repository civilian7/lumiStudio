/// <summary>Amounts through fields, parameters and the data sets kept in memory: none goes through a Double.</summary>
unit MoneyDataSetTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  Data.DB,
  Data.FmtBcd,
  fpcunit,
  testregistry,
  MoneySamples,
  System.Json,
  Data.JsonDataSet,
  Data.MemoryDataSet;
{$ENDREGION}

type
  TMoneyDataSetTests = class(TTestCase)
  private
    procedure CheckMoney(const AText: string; const AActual: Currency; const AWhere: string);
    procedure FieldRoundTrip(AType: TFieldType; ASize: Integer);
    procedure FillAmounts(ADataSet: TMemoryDataSet);
    procedure CheckAmounts(ADataSet: TDataSet; const AWhere: string);
  published
    procedure Param_KeepsCurrency;
    procedure Memory_CurrencyField;
    procedure Memory_BcdField;
    procedure Memory_FmtBcdField;
    procedure Memory_FloatField;
    procedure Memory_StringField;
    procedure Memory_VariantValue;
    procedure Memory_SumsAmounts;
    procedure Memory_JsonFile;
    procedure Memory_CsvFile;
    procedure Json_ReadsText;
    procedure Json_CurrencyFieldPosts;
    procedure Json_UnchangedNumbersKeepTheirText;
    procedure FieldAsFloat_Unchanged;
  end;

implementation

procedure TMoneyDataSetTests.CheckMoney(const AText: string; const AActual: Currency; const AWhere: string);
begin
  AssertEquals(AWhere + ' ' + AText, RawOf(MoneyOf(AText)), RawOf(AActual));
end;

procedure TMoneyDataSetTests.FieldRoundTrip(AType: TFieldType; ASize: Integer);
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Amount', AType, ASize);
    Table.Open;
    var Amount := Table.FieldByName('Amount');
    for var Text in MoneyTexts do
    begin
      Table.Append;
      Amount.AsCurrency := MoneyOf(Text);
      CheckMoney(Text, Amount.AsCurrency, 'while editing');
      Table.Post;
      CheckMoney(Text, Amount.AsCurrency, 'posted');
    end;

    { the first row again, over the last: what was kept for one row is not read in another }
    Table.First;
    for var Text in MoneyTexts do
    begin
      CheckMoney(Text, Amount.AsCurrency, 'read back');
      Table.Next;
    end;
  finally
    Table.Free;
  end;
end;

procedure TMoneyDataSetTests.Param_KeepsCurrency;
begin
  var Params := TParams.Create(nil);
  try
    var Param := Params.CreateParam(ftCurrency, 'Amount', ptInput);
    for var Text in MoneyTexts do
    begin
      Param.AsCurrency := MoneyOf(Text);
      CheckMoney(Text, Param.AsCurrency, 'AsCurrency');
      Param.Value := MoneyOf(Text);
      CheckMoney(Text, Param.AsCurrency, 'Value');
      Param.AsFMTBCD := CurrToBCD(MoneyOf(Text));
      CheckMoney(Text, Param.AsCurrency, 'AsFMTBCD');
    end;
  finally
    Params.Free;
  end;
end;

procedure TMoneyDataSetTests.Memory_CurrencyField;
begin
  FieldRoundTrip(ftCurrency, 0);
end;

procedure TMoneyDataSetTests.Memory_BcdField;
begin
  FieldRoundTrip(ftBCD, 4);
end;

procedure TMoneyDataSetTests.Memory_FmtBcdField;
begin
  FieldRoundTrip(ftFMTBcd, 4);
end;

{ a NUMERIC column is read as ftFloat }
procedure TMoneyDataSetTests.Memory_FloatField;
begin
  FieldRoundTrip(ftFloat, 0);
end;

procedure TMoneyDataSetTests.Memory_StringField;
begin
  FieldRoundTrip(ftWideString, 40);
end;

procedure TMoneyDataSetTests.Memory_VariantValue;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Amount', ftCurrency);
    Table.Open;
    for var Text in MoneyTexts do
    begin
      var Boxed: Variant := MoneyOf(Text);
      Table.AppendRow([Boxed]);
      Table.Last;
      CheckMoney(Text, Table.FieldByName('Amount').AsCurrency, 'AppendRow');
    end;
  finally
    Table.Free;
  end;
end;

procedure TMoneyDataSetTests.FillAmounts(ADataSet: TMemoryDataSet);
begin
  ADataSet.AddField('Amount', ftCurrency);
  ADataSet.AddField('Price', ftBCD, 4);
  ADataSet.Open;
  for var Text in MoneyTexts do
  begin
    ADataSet.Append;
    ADataSet.FieldByName('Amount').AsCurrency := MoneyOf(Text);
    ADataSet.FieldByName('Price').AsCurrency := MoneyOf(Text);
    ADataSet.Post;
  end;
end;

procedure TMoneyDataSetTests.CheckAmounts(ADataSet: TDataSet; const AWhere: string);
begin
  ADataSet.First;
  for var Text in MoneyTexts do
  begin
    CheckMoney(Text, ADataSet.FieldByName('Amount').AsCurrency, AWhere + ' Amount');
    CheckMoney(Text, ADataSet.FieldByName('Price').AsCurrency, AWhere + ' Price');
    ADataSet.Next;
  end;
end;

procedure TMoneyDataSetTests.Memory_SumsAmounts;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Amount', ftCurrency);
    Table.Open;
    for var Text in ['900719925474.0993', '0.0001', '14411518807587', '0.1'] do
      Table.AppendRow([Variant(MoneyOf(Text))]);

    var Total: Currency := Table.Aggregate(akSum, 'Amount');
    CheckMoney('15312238733061.1994', Total, 'sum');
    var Largest: Currency := Table.Aggregate(akMax, 'Amount');
    CheckMoney('14411518807587', Largest, 'max');
  finally
    Table.Free;
  end;
end;

procedure TMoneyDataSetTests.Memory_JsonFile;
begin
  var Source := TMemoryDataSet.Create(nil);
  var Target := TMemoryDataSet.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    FillAmounts(Source);
    Source.SaveToJSONStream(Stream);
    Stream.Position := 0;
    Target.LoadFromJSONStream(Stream);
    Target.Open;
    CheckAmounts(Target, 'JSON');
  finally
    Stream.Free;
    Target.Free;
    Source.Free;
  end;
end;

procedure TMoneyDataSetTests.Memory_CsvFile;
begin
  var Source := TMemoryDataSet.Create(nil);
  var Target := TMemoryDataSet.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    FillAmounts(Source);
    Source.SaveToCSVStream(Stream);
    Stream.Position := 0;
    Target.AddField('Amount', ftCurrency);
    Target.AddField('Price', ftBCD, 4);
    Target.Open;
    Target.LoadFromCSVStream(Stream);
    Target.Open;
    CheckAmounts(Target, 'CSV');
  finally
    Stream.Free;
    Target.Free;
    Source.Free;
  end;
end;

function RowsText(AQuote: Boolean): string;
begin
  Result := '';
  for var Text in MoneyTexts do
  begin
    if Result <> '' then
      Result := Result + ',';
    if AQuote then
      Result := Result + '{"Amount":"' + Text + '"}'
    else
      Result := Result + '{"Amount":' + Text + '}';
  end;
  Result := '[' + Result + ']';
end;

procedure TMoneyDataSetTests.Json_ReadsText;
begin
  for var FieldType in [ftCurrency, ftBCD, ftFMTBcd, ftFloat] do
    for var Quoted := False to True do
    begin
      var Table := TJsonDataSet.Create(nil);
      try
        var Definition := Table.FieldDefs.AddFieldDef;
        Definition.Name := 'Amount';
        Definition.DataType := FieldType;
        if FieldType in [ftBCD, ftFMTBcd] then
        begin
          Definition.Precision := 19;
          Definition.Size := 4;
        end;
        Table.AttachJson(RowsText(Quoted));
        Table.Open;
        for var Text in MoneyTexts do
        begin
          CheckMoney(Text, Table.FieldByName('Amount').AsCurrency,
            FieldTypeNames[FieldType] + (if Quoted then ' text' else ' number'));
          Table.Next;
        end;
      finally
        Table.Free;
      end;
    end;
end;

procedure TMoneyDataSetTests.Json_CurrencyFieldPosts;
begin
  for var FieldType in [ftCurrency, ftFloat] do
  begin
    var Rows := TJsonArray.Create;
    var Table := TJsonDataSet.Create(nil);
    try
      Table.FieldDefs.Add('Amount', FieldType);
      Table.AttachArray(Rows, False);
      Table.Open;
      for var Text in MoneyTexts do
      begin
        Table.Append;
        Table.FieldByName('Amount').AsCurrency := MoneyOf(Text);
        Table.Post;
        CheckMoney(Text, Table.FieldByName('Amount').AsCurrency, 'posted');
      end;

      { what is sent, read again }
      var Sent := TJsonBaseObject.Parse(Rows.ToJSON(True));
      var Second := TJsonDataSet.Create(nil);
      try
        Second.FieldDefs.Add('Amount', ftCurrency);
        Second.AttachArray(TJsonArray(Sent), False);
        Second.Open;
        for var Text in MoneyTexts do
        begin
          CheckMoney(Text, Second.FieldByName('Amount').AsCurrency, 'sent');
          Second.Next;
        end;
      finally
        Second.Free;
        Sent.Free;
      end;
    finally
      Table.Free;
      Rows.Free;
    end;
  end;
end;

procedure TMoneyDataSetTests.Json_UnchangedNumbersKeepTheirText;
begin
  var Root := TJsonBaseObject.Parse('[900719925474.0993,922337203685477.5807,1500,0.5]');
  try
    AssertEquals('[900719925474.0993,922337203685477.5807,1500,0.5]', Root.ToJSON(True));
    AssertTrue('still a number', TJsonArray(Root).Types[0] = jdtFloat);
  finally
    Root.Free;
  end;
end;

{ AsFloat and the field's type stay what they were }
procedure TMoneyDataSetTests.FieldAsFloat_Unchanged;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Amount', ftFloat);
    Table.Open;
    Table.Append;
    Table.FieldByName('Amount').AsFloat := 1234.56789;
    Table.Post;
    { Double(): a bare constant has 80 bits where Extended has them }
    AssertTrue('a Double is not cut', Table.FieldByName('Amount').AsFloat = Double(1234.56789));
    AssertTrue('type', Table.FieldByName('Amount').DataType = ftFloat);
    CheckMoney('1234.5679', Table.FieldByName('Amount').AsCurrency, 'rounded');

    Table.Edit;
    Table.FieldByName('Amount').AsCurrency := MoneyOf('900719925474.0993');
    Table.Post;
    var Expected: Double := 900719925474.0993;
    AssertTrue('the nearest Double', Table.FieldByName('Amount').AsFloat = Expected);

    Table.Edit;
    Table.FieldByName('Amount').AsFloat := 2.5;
    Table.Post;
    CheckMoney('2.5', Table.FieldByName('Amount').AsCurrency, 'the amount kept before is gone');

    Table.Edit;
    Table.FieldByName('Amount').Clear;
    Table.Post;
    AssertTrue('null', Table.FieldByName('Amount').IsNull);
    CheckMoney('0', Table.FieldByName('Amount').AsCurrency, 'null');
  finally
    Table.Free;
  end;
end;

initialization
  RegisterTest(TMoneyDataSetTests);

end.
