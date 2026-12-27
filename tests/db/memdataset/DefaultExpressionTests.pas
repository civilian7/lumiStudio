/// <summary>TField.DefaultExpression: the value a field of a new row begins with.</summary>
unit DefaultExpressionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.DateUtils,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.JsonDataSet;
{$ENDREGION}

type
  TDefaultExpressionTests = class(TTestCase)
  private
    FRows: TMemoryDataSet;
    FEvents: string;
    procedure SeeChange(Sender: TField);
    procedure SeeValidate(Sender: TField);
    procedure SeeNewRow(DataSet: TDataSet);
    procedure RefuseNewRow(DataSet: TDataSet);
    { the text of the field in a new row, or the message of the error }
    function InNewRow(const AField, AExpression: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Constants;
    procedure Now_And_Today;
    procedure Functions_And_Sums;
    procedure Guids_Differ;
    procedure Mistakes_NameTheField;
    procedure Mistake_LeavesNoNewRow;
    procedure ErrorInOnNewRecord_LeavesNoNewRow;
    procedure BeforeOnNewRecord_NoFieldEvents;
    procedure Untouched_IsDropped;
    procedure Given_IsNotUnset;
    procedure AppendRecord_NullClears;
    procedure ReadOnly_GetsItToo;
    procedure Detail_KeepsTheMasterKey;
    procedure Edit_IsLeftAlone;
    procedure CopiedRows_KeepTheirNulls;
    procedure Json_Rows;
    procedure Filter_KnowsToday;
  end;

implementation

procedure TDefaultExpressionTests.SetUp;
begin
  FEvents := '';
  FRows := TMemoryDataSet.Create(nil);
  FRows.AddField('id', ftInteger);
  FRows.AddField('name', ftString, 5);
  FRows.AddField('price', ftCurrency);
  FRows.AddField('rate', ftFloat);
  FRows.AddField('big', ftLargeint);
  FRows.AddField('used', ftBoolean);
  FRows.AddField('day', ftDate);
  FRows.AddField('hour', ftTime);
  FRows.AddField('made', ftDateTime);
  FRows.AddField('uuid', ftString, 38);
  FRows.AddField('picture', ftBlob);
  FRows.AddField('note', ftMemo);
  FRows.Open;
end;

procedure TDefaultExpressionTests.TearDown;
begin
  FreeAndNil(FRows);
end;

procedure TDefaultExpressionTests.SeeChange(Sender: TField);
begin
  FEvents := FEvents + 'change ';
end;

procedure TDefaultExpressionTests.SeeValidate(Sender: TField);
begin
  FEvents := FEvents + 'validate ';
end;

procedure TDefaultExpressionTests.SeeNewRow(DataSet: TDataSet);
begin
  FEvents := FEvents + 'new:' + DataSet.FieldByName('id').AsString + ' ';
  DataSet.FieldByName('id').AsInteger := 8;
end;

procedure TDefaultExpressionTests.RefuseNewRow(DataSet: TDataSet);
begin
  DataSet.FieldByName('id').AsInteger := 9;
  raise EDatabaseError.Create('no more');
end;

function TDefaultExpressionTests.InNewRow(const AField, AExpression: string): string;
begin
  var Field := FRows.FieldByName(AField);
  Field.DefaultExpression := AExpression;
  try
    try
      FRows.Append;
      Result := if Field.IsNull then 'NULL' else Field.AsString;
      FRows.Cancel;
    except
      on E: EDatabaseError do
        Result := E.Message;
    end;
  finally
    Field.DefaultExpression := '';
  end;
end;

procedure TDefaultExpressionTests.Constants;
begin
  Chk.AreEqual('7', InNewRow('id', '7'));
  Chk.AreEqual('-7', InNewRow('id', '-7'));
  Chk.AreEqual('7', InNewRow('id', '''7'''));
  Chk.AreEqual('new', InNewRow('name', '''new'''));
  Chk.AreEqual('it''s', InNewRow('name', '''it''''s'''));
  Chk.AreEqual('007', InNewRow('name', '007'));
  Chk.AreEqual('note', InNewRow('note', '''note'''));
  Chk.AreEqual('9007199254740993', InNewRow('big', '9007199254740993'));
  Chk.AreEqual('NULL', InNewRow('id', 'NULL'));
  Chk.AreEqual('NULL', InNewRow('id', ' '));

  FRows.FieldByName('price').DefaultExpression := '0.1';
  FRows.FieldByName('rate').DefaultExpression := '0.1';
  FRows.FieldByName('used').DefaultExpression := 'TRUE';
  FRows.FieldByName('hour').DefaultExpression := '''12:30:00''';
  FRows.Append;
  Chk.AreEqual('0.1', CurrToStr(FRows.FieldByName('price').AsCurrency, TFormatSettings.Invariant));
  Chk.AreEqual('0.1', FloatToStr(FRows.FieldByName('rate').AsFloat, TFormatSettings.Invariant));
  Chk.IsTrue(FRows.FieldByName('used').AsBoolean);
  Chk.AreEqual('12:30', FormatDateTime('hh:nn', FRows.FieldByName('hour').AsDateTime));
  FRows.Cancel;

  FRows.FieldByName('used').DefaultExpression := '0';
  FRows.Append;
  Chk.IsFalse(FRows.FieldByName('used').IsNull);
  Chk.IsFalse(FRows.FieldByName('used').AsBoolean);
end;

procedure TDefaultExpressionTests.Now_And_Today;
begin
  for var Text in ['NOW', 'now()', 'GETDATE', 'CURRENT_TIMESTAMP'] do
  begin
    for var Name in ['day', 'hour', 'made'] do
      FRows.FieldByName(Name).DefaultExpression := Text;
    var Before := Now;
    FRows.Append;
    Chk.IsTrue(Abs(FRows.FieldByName('made').AsDateTime - Before) < 1 / 24 / 60, Text);
    Chk.IsTrue(FRows.FieldByName('day').AsDateTime = DateOf(FRows.FieldByName('day').AsDateTime), Text);
    Chk.IsTrue(FRows.FieldByName('hour').AsDateTime < 1, Text);
    FRows.Cancel;
  end;

  for var Text in ['DATE', 'DATE()', 'CURDATE()', 'CURRENT_DATE', 'DATE(NOW)'] do
  begin
    FRows.FieldByName('made').DefaultExpression := Text;
    FRows.Append;
    Chk.IsTrue(FRows.FieldByName('made').AsDateTime = Date, Text);
    FRows.Cancel;
  end;
end;

procedure TDefaultExpressionTests.Functions_And_Sums;
begin
  Chk.AreEqual(YearOf(Now).ToString, InNewRow('id', 'YEAR(NOW)'));
  Chk.AreEqual('14', InNewRow('id', '2 * (3 + 4)'));
  Chk.AreEqual(DateToStr(Date + 7), InNewRow('day', 'CURRENT_DATE + 7'));
  Chk.AreEqual('ABC', InNewRow('name', 'UPPER(''abc'')'));
end;

procedure TDefaultExpressionTests.Guids_Differ;
begin
  var First := InNewRow('uuid', 'NEWGUID()');
  Chk.AreEqual(38, Length(First), First);
  Chk.IsTrue(First <> InNewRow('uuid', 'NEWGUID()'));
end;

procedure TDefaultExpressionTests.Mistakes_NameTheField;
begin
  for var Mistake in ['id|new', 'name|new', 'name|''new', 'name|''longer''', 'id|''abc''', 'id|1.5', 'id|3000000000', 'price|0.00001', 'id|TRUE',
    'id|1 +', 'id|1 2', 'day|5', 'day|''soon''', 'used|''maybe''', 'id|big', 'id|[big]', 'picture|''x''', 'id|NOTHING(1)'] do
  begin
    var Parts := Mistake.Split(['|']);
    var Told := InNewRow(Parts[0], Parts[1]);
    Chk.IsTrue(Told.Contains('"' + Parts[0] + '"') and Told.Contains(Parts[1]) and Told.Contains('DefaultExpression'), Mistake + ': ' + Told);
    Chk.IsTrue(FRows.State = dsBrowse, Mistake);
  end;
end;

procedure TDefaultExpressionTests.Mistake_LeavesNoNewRow;
begin
  FRows.AppendRecord([1, 'pen']);
  FRows.FieldByName('name').DefaultExpression := 'new';
  Chk.IsTrue(InNewRow('id', '1').Contains('"name"'));
  Chk.IsTrue(FRows.State = dsBrowse);
  Chk.AreEqual(1, FRows.RecordCount);
  Chk.AreEqual('pen', FRows.FieldByName('name').AsString);
end;

procedure TDefaultExpressionTests.ErrorInOnNewRecord_LeavesNoNewRow;

  procedure Refused(AInsert: Boolean; ARows, AId: Integer);
  begin
    var Told := '';
    try
      if AInsert then
        FRows.Insert
      else
        FRows.Append;
    except
      on E: EDatabaseError do
        Told := E.Message;
    end;
    Chk.AreEqual('no more', Told);
    Chk.IsTrue(FRows.State = dsBrowse);
    Chk.IsFalse(FRows.Modified);
    Chk.AreEqual(ARows, FRows.RecordCount);
    Chk.AreEqual(ARows = 0, FRows.IsEmpty);
    if ARows > 0 then
      Chk.AreEqual(AId, FRows.FieldByName('id').AsInteger);
  end;

begin
  FRows.OnNewRecord := RefuseNewRow;
  Refused(False, 0, 0);
  Refused(True, 0, 0);
  FRows.OnNewRecord := nil;
  FRows.AppendRecord([1]);
  FRows.AppendRecord([2]);
  FRows.AppendRecord([3]);
  FRows.OnNewRecord := RefuseNewRow;
  Refused(False, 3, 3);
  FRows.RecNo := 2;
  Refused(True, 3, 2);
  FRows.OnNewRecord := nil;
  FRows.AppendRecord([4]);
  Chk.AreEqual(4, FRows.RecordCount);
end;

procedure TDefaultExpressionTests.BeforeOnNewRecord_NoFieldEvents;
begin
  FRows.FieldByName('id').DefaultExpression := '7';
  FRows.FieldByName('name').DefaultExpression := '''new''';
  FRows.FieldByName('name').OnChange := SeeChange;
  FRows.FieldByName('name').OnValidate := SeeValidate;
  FRows.OnNewRecord := SeeNewRow;
  FRows.Append;
  Chk.AreEqual('new:7 ', FEvents);
  Chk.AreEqual(8, FRows.FieldByName('id').AsInteger);
  FRows.FieldByName('name').AsString := 'pen';
  Chk.IsTrue(FEvents.EndsWith('change '), FEvents);
end;

procedure TDefaultExpressionTests.Untouched_IsDropped;
begin
  FRows.AppendRecord([1, 'pen']);
  FRows.FieldByName('name').DefaultExpression := '''new''';
  FRows.Append;
  Chk.IsFalse(FRows.Modified);
  FRows.First;
  Chk.AreEqual(1, FRows.RecordCount);
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 2;
  FRows.First;
  Chk.AreEqual(2, FRows.RecordCount);
end;

procedure TDefaultExpressionTests.Given_IsNotUnset;
begin
  FRows.FieldByName('id').DefaultExpression := '7';
  FRows.FieldByName('price').DefaultExpression := 'NULL';
  FRows.Append;
  FRows.Post;
  var Delta := FRows.BuildDelta;
  Chk.AreEqual(1, Length(Delta));
  Chk.IsFalse(Delta[0].UnsetFields[0]);
  Chk.IsTrue(Delta[0].UnsetFields[1]);
  Chk.IsFalse(Delta[0].UnsetFields[2]);
end;

procedure TDefaultExpressionTests.AppendRecord_NullClears;
begin
  FRows.FieldByName('id').DefaultExpression := '7';
  FRows.FieldByName('name').DefaultExpression := '''new''';
  FRows.AppendRecord([Null]);
  Chk.IsTrue(FRows.FieldByName('id').IsNull);
  Chk.AreEqual('new', FRows.FieldByName('name').AsString);
end;

procedure TDefaultExpressionTests.ReadOnly_GetsItToo;
begin
  FRows.FieldByName('name').ReadOnly := True;
  Chk.AreEqual('new', InNewRow('name', '''new'''));
end;

procedure TDefaultExpressionTests.Detail_KeepsTheMasterKey;
begin
  var Heads := autofree TMemoryDataSet.Create(nil);
  Heads.AddField('id', ftInteger);
  Heads.Open;
  Heads.AppendRecord([5]);
  var Source := autofree TDataSource.Create(nil);
  Source.DataSet := Heads;
  FRows.MasterSource := Source;
  FRows.MasterFields := 'id';
  FRows.DetailFields := 'id';
  FRows.FieldByName('name').DefaultExpression := '''new''';
  Chk.AreEqual('5', InNewRow('id', '7'));
  FRows.MasterSource := nil;
end;

procedure TDefaultExpressionTests.Edit_IsLeftAlone;
begin
  FRows.AppendRecord([1]);
  FRows.FieldByName('name').DefaultExpression := '''new''';
  FRows.Edit;
  Chk.IsTrue(FRows.FieldByName('name').IsNull);
end;

procedure TDefaultExpressionTests.CopiedRows_KeepTheirNulls;
begin
  var Source := autofree TMemoryDataSet.Create(nil);
  Source.AddField('id', ftInteger);
  Source.AddField('name', ftString, 5);
  Source.Open;
  Source.AppendRecord([1, Null]);
  FRows.FieldByName('name').DefaultExpression := '''new''';
  Chk.AreEqual(1, FRows.AppendRowsFrom(Source));
  Chk.IsTrue(FRows.FieldByName('name').IsNull);
end;

procedure TDefaultExpressionTests.Json_Rows;
begin
  var Rows := autofree TJsonDataSet.Create(nil);
  Rows.AttachJson('[{"id":1,"name":"pen","qty":3}]');
  Rows.Open;
  Rows.FieldByName('qty').DefaultExpression := '5';
  Rows.FieldByName('name').DefaultExpression := '''new''';
  Rows.Append;
  Chk.IsFalse(Rows.Modified);
  Chk.AreEqual('new', Rows.FieldByName('name').AsString);
  Rows.FieldByName('id').AsInteger := 2;
  Rows.Post;
  Chk.AreEqual(5, Rows.FieldByName('qty').AsInteger);

  Rows.FieldByName('qty').DefaultExpression := 'five';
  var Told := '';
  try
    Rows.Append;
  except
    on E: EDatabaseError do
      Told := E.Message;
  end;
  Chk.IsTrue(Told.Contains('"qty"'), Told);
  Chk.IsTrue(Rows.State = dsBrowse);
  Chk.AreEqual(2, Rows.RecordCount);
end;

procedure TDefaultExpressionTests.Filter_KnowsToday;
begin
  FRows.Append;
  FRows.FieldByName('made').AsDateTime := Now;
  FRows.Post;
  FRows.Append;
  FRows.FieldByName('made').AsDateTime := Date - 1;
  FRows.Post;
  FRows.Filter := 'made >= CURRENT_DATE';
  FRows.Filtered := True;
  Chk.AreEqual(1, FRows.RecordCount);
  FRows.Filter := 'DATE(made) = DATE';
  Chk.AreEqual(1, FRows.RecordCount);
end;

initialization
  RegisterTest(TDefaultExpressionTests);

end.
