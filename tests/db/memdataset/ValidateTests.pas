/// <summary>TField.OnValidate: a new value is asked about before it is in the record.</summary>
unit ValidateTests;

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
  TestChk,
  Data.MemoryDataSet,
  Data.JsonDataSet;
{$ENDREGION}

type
  TValidateTests = class(TTestCase)
  private
    FRows: TMemoryDataSet;
    FEvents: string;
    FIsRefused: Boolean;
    procedure Validate(Sender: TField);
    procedure Change(Sender: TField);
    procedure TrimIt(Sender: TField);
    procedure CancelIt(Sender: TField);
    procedure SetOther(Sender: TField);
    procedure Watch(ADataSet: TDataSet);
    { the message of the error, or '' }
    function Told(const AWork: TProc): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Order_AndTheNewValue;
    procedure EveryType_SeesItsNewValue;
    procedure Refused_KeepsTheValue;
    procedure Refused_NewRow_StaysUnset;
    procedure Refused_LeavesModified;
    procedure Clear_IsAsked;
    procedure Memo_And_Blob;
    procedure Memo_EmptyTextAndClear;
    procedure InternalCalc_IsAsked;
    procedure Calculated_IsNot;
    procedure SearchKey_IsNot;
    procedure ControlsDisabled_IsAsked;
    procedure Defaults_AreNot;
    procedure Loading_IsNot;
    procedure SetsItselfAndOthers;
    procedure CancelsTheRow;
    procedure LongText_FitsTheField;
    procedure Json_Rows;
  end;

implementation

procedure TValidateTests.SetUp;
begin
  FEvents := '';
  FIsRefused := False;
  FRows := TMemoryDataSet.Create(nil);
  FRows.AddField('id', ftInteger);
  FRows.AddField('name', ftString, 10);
  FRows.AddField('price', ftCurrency);
  FRows.AddField('rate', ftFloat);
  FRows.AddField('exact', ftFMTBcd);
  FRows.AddField('big', ftLargeint);
  FRows.AddField('used', ftBoolean);
  FRows.AddField('day', ftDate);
  FRows.AddField('hour', ftTime);
  FRows.AddField('made', ftDateTime);
  FRows.AddField('note', ftMemo);
  FRows.AddField('picture', ftBlob);
  FRows.Open;
  FRows.AppendRecord([1, 'pen', 1.5]);
  FRows.FieldByName('note').DataSet.Edit;
  FRows.FieldByName('note').AsString := 'old';
  FRows.FieldByName('picture').AsBytes := [1, 2];
  FRows.Post;
  FRows.MergeChangeLog;
  Watch(FRows);
end;

procedure TValidateTests.TearDown;
begin
  FreeAndNil(FRows);
end;

procedure TValidateTests.Watch(ADataSet: TDataSet);
begin
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    ADataSet.Fields[I].OnValidate := Validate;
    ADataSet.Fields[I].OnChange := Change;
  end;
end;

procedure TValidateTests.Validate(Sender: TField);
begin
  var Shown := if Sender.IsNull then 'NULL' else if Sender.DataType = ftBlob then IntToStr(Length(Sender.AsBytes)) else Sender.AsString;
  FEvents := FEvents + Format('?%s=%s ', [Sender.FieldName, Shown]);
  if FIsRefused then
    raise EDatabaseError.Create('refused');
end;

procedure TValidateTests.Change(Sender: TField);
begin
  FEvents := FEvents + '!' + Sender.FieldName + ' ';
end;

procedure TValidateTests.TrimIt(Sender: TField);
begin
  FEvents := FEvents + '?' + Sender.AsString + ' ';
  Sender.AsString := Sender.AsString.Trim;
end;

procedure TValidateTests.SetOther(Sender: TField);
begin
  Sender.DataSet.FieldByName('name').AsString := 'n' + Sender.AsString;
end;

procedure TValidateTests.CancelIt(Sender: TField);
begin
  Sender.DataSet.Cancel;
end;

function TValidateTests.Told(const AWork: TProc): string;
begin
  Result := '';
  try
    AWork();
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TValidateTests.Order_AndTheNewValue;
begin
  FRows.Edit;
  FRows.FieldByName('name').AsString := 'ink';
  Chk.AreEqual('?name=ink !name ', FEvents);
  FEvents := '';
  FRows.FieldByName('id').Value := 5;
  Chk.AreEqual('?id=5 !id ', FEvents);
  FEvents := '';
  FRows.Post;
  FRows.First;
  FRows.Last;
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.EveryType_SeesItsNewValue;
begin
  FRows.Edit;
  FRows.FieldByName('price').AsCurrency := 123456789012345.6789;
  FRows.FieldByName('rate').AsFloat := 2.5;
  FRows.FieldByName('exact').AsBCD := StrToBcd('12345678901234567890.12', TFormatSettings.Invariant);
  FRows.FieldByName('big').AsLargeInt := 9007199254740993;
  Chk.IsTrue(FEvents.Contains('?price=' + FRows.FieldByName('price').AsString + ' '), FEvents);
  Chk.IsTrue(FEvents.Contains('?rate=2.5 '), FEvents);
  Chk.IsTrue(FEvents.Contains('?exact=12345678901234567890.12 '), FEvents);
  Chk.IsTrue(FEvents.Contains('?big=9007199254740993 '), FEvents);

  FEvents := '';
  FRows.FieldByName('used').AsBoolean := True;
  FRows.FieldByName('day').AsDateTime := EncodeDate(2026, 12, 27);
  FRows.FieldByName('hour').AsDateTime := EncodeTime(9, 30, 0, 0);
  FRows.FieldByName('made').AsDateTime := EncodeDate(2026, 12, 27) + EncodeTime(9, 30, 0, 0);
  for var Name in ['used', 'day', 'hour', 'made'] do
    Chk.IsTrue(FEvents.Contains('?' + Name + '=' + FRows.FieldByName(Name).AsString + ' !' + Name + ' '), FEvents);
end;

procedure TValidateTests.Refused_KeepsTheValue;
begin
  FRows.Edit;
  FRows.FieldByName('price').AsCurrency := 2.5;
  FIsRefused := True;
  FEvents := '';
  Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('name').AsString := 'ink' end));
  Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('price').AsCurrency := 123456789012345.6789 end));
  Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('id').Clear end));
  Chk.IsFalse(FEvents.Contains('!'), FEvents);
  Chk.IsTrue(FRows.State = dsEdit);
  Chk.AreEqual('pen', FRows.FieldByName('name').AsString);
  Chk.IsTrue(FRows.FieldByName('price').AsCurrency = 2.5);
  FRows.Post;
  Chk.AreEqual(1, FRows.FieldByName('id').AsInteger);
  Chk.AreEqual('pen', FRows.FieldByName('name').AsString);
end;

procedure TValidateTests.Refused_NewRow_StaysUnset;
begin
  FRows.Append;
  FIsRefused := True;
  Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('name').AsString := 'ink' end));
  Chk.IsFalse(FRows.Modified);
  Chk.IsTrue(FRows.FieldByName('name').IsNull);
  FIsRefused := False;
  FRows.FieldByName('id').AsInteger := 2;
  FRows.Post;
  var Delta := FRows.BuildDelta;
  Chk.AreEqual(1, Length(Delta));
  Chk.IsFalse(Delta[0].UnsetFields[0]);
  Chk.IsTrue(Delta[0].UnsetFields[1]);
end;

procedure TValidateTests.Refused_LeavesModified;
begin
  FRows.Edit;
  FIsRefused := True;
  Told(procedure begin FRows.FieldByName('name').AsString := 'ink' end);
  Chk.IsFalse(FRows.Modified);
end;

procedure TValidateTests.Clear_IsAsked;
begin
  FRows.Edit;
  FRows.FieldByName('name').Clear;
  FRows.FieldByName('id').Value := Null;
  Chk.AreEqual('?name=NULL !name ?id=NULL !id ', FEvents);
end;

procedure TValidateTests.Memo_And_Blob;
begin
  FRows.Edit;
  FRows.FieldByName('note').AsString := 'new';
  FRows.FieldByName('picture').AsBytes := [1, 2, 3];
  Chk.AreEqual('?note=new !note ?picture=3 !picture ', FEvents);
  FRows.Post;

  FRows.Edit;
  FIsRefused := True;
  FEvents := '';
  for var I := 1 to 3 do
  begin
    Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('note').AsString := 'other' end));
    Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('picture').AsBytes := [9] end));
    Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('picture').Clear end));
  end;
  Chk.AreEqual('new', FRows.FieldByName('note').AsString);
  Chk.AreEqual(3, Length(FRows.FieldByName('picture').AsBytes));
  Chk.IsFalse(FRows.Modified);
  { reading asks nothing }
  FEvents := '';
  FRows.CreateBlobStream(FRows.FieldByName('note'), bmRead).Free;
  FRows.CreateBlobStream(FRows.FieldByName('note'), bmReadWrite).Free;
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.Memo_EmptyTextAndClear;
begin
  FRows.Edit;
  FRows.FieldByName('note').AsString := '';
  FRows.FieldByName('picture').Clear;
  FRows.Post;
  Chk.AreEqual('', FRows.FieldByName('note').AsString);
  Chk.IsTrue(FRows.FieldByName('picture').IsNull);
end;

procedure TValidateTests.InternalCalc_IsAsked;
begin
  var Rows := autofree TMemoryDataSet.Create(nil);
  Rows.AddField('id', ftInteger);
  Rows.AddField('total', ftInteger);
  Rows.FieldDefs.Update;
  var Id := TIntegerField.Create(Rows);
  Id.FieldName := 'id';
  Id.DataSet := Rows;
  var Total := TIntegerField.Create(Rows);
  Total.FieldName := 'total';
  Total.FieldKind := fkInternalCalc;
  Total.DataSet := Rows;
  Rows.Open;
  Rows.AppendRecord([1]);
  Rows.Edit;
  Total.AsInteger := 3;
  Total.OnValidate := Validate;
  Total.AsInteger := 4;
  Chk.AreEqual('?total=4 ', FEvents);
  FIsRefused := True;
  Chk.AreEqual('refused', Told(procedure begin Total.AsInteger := 5 end));
  Chk.AreEqual(4, Total.AsInteger);
end;

procedure TValidateTests.Calculated_IsNot;
begin
  var Rows := autofree TMemoryDataSet.Create(nil);
  Rows.AddField('id', ftInteger);
  Rows.FieldDefs.Update;
  var Id := TIntegerField.Create(Rows);
  Id.FieldName := 'id';
  Id.DataSet := Rows;
  var Twice := TIntegerField.Create(Rows);
  Twice.FieldName := 'twice';
  Twice.FieldKind := fkCalculated;
  Twice.DataSet := Rows;
  Twice.OnValidate := Validate;
  Rows.Open;
  Rows.AppendRecord([1]);
  Rows.Edit;
  Id.AsInteger := 2;
  Rows.Post;
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.SearchKey_IsNot;
begin
  FRows.IndexFieldNames := 'id';
  FRows.SetKey;
  FRows.FieldByName('id').AsInteger := 1;
  Chk.IsTrue(FRows.GotoKey);
  Chk.IsTrue(FRows.Locate('id', 1, []));
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.ControlsDisabled_IsAsked;
begin
  FIsRefused := True;
  FRows.DisableControls;
  try
    FRows.Edit;
    Chk.AreEqual('refused', Told(procedure begin FRows.FieldByName('id').AsInteger := 3 end));
  finally
    FRows.EnableControls;
  end;
  Chk.AreEqual(1, FRows.FieldByName('id').AsInteger);
end;

procedure TValidateTests.Defaults_AreNot;
begin
  FIsRefused := True;
  FRows.FieldByName('name').DefaultExpression := '''new''';
  FRows.Append;
  Chk.AreEqual('new', FRows.FieldByName('name').AsString);
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.Loading_IsNot;
begin
  FIsRefused := True;
  var Source := autofree TMemoryDataSet.Create(nil);
  Source.Data := FRows.Data;
  Source.Open;
  Source.Edit;
  Source.FieldByName('name').AsString := 'ink';
  Source.Post;
  FRows.Data := Source.Data;
  Watch(FRows);
  Chk.AreEqual('ink', FRows.FieldByName('name').AsString);
  FRows.CancelUpdates;

  FRows.CaptureDesignData(Source);
  FRows.FillFromDesignData(FRows);
  Chk.AreEqual(2, FRows.RecordCount);
  Chk.IsFalse(FEvents.Contains('?'), FEvents);
  Chk.IsTrue(Assigned(FRows.FieldByName('name').OnValidate));

  { rows a program copies are values it puts in }
  FEvents := '';
  FIsRefused := False;
  FRows.AppendRowsFrom(Source, 'id');
  Chk.AreEqual('?id=1 !id ', FEvents);
end;

procedure TValidateTests.SetsItselfAndOthers;
begin
  FRows.FieldByName('name').OnValidate := TrimIt;
  FRows.FieldByName('name').OnChange := nil;
  FRows.Edit;
  FRows.FieldByName('name').AsString := ' ink ';
  Chk.AreEqual('ink', FRows.FieldByName('name').AsString);
  Chk.AreEqual('? ink  ', FEvents);

  FRows.FieldByName('id').OnValidate := SetOther;
  FRows.FieldByName('id').AsInteger := 7;
  Chk.AreEqual('n7', FRows.FieldByName('name').AsString);
end;

procedure TValidateTests.CancelsTheRow;
begin
  FRows.FieldByName('name').OnValidate := CancelIt;
  FRows.Edit;
  FRows.FieldByName('name').AsString := 'ink';
  Chk.IsTrue(FRows.State = dsBrowse);
  Chk.IsFalse(FRows.Modified);
  Chk.AreEqual('pen', FRows.FieldByName('name').AsString);
  Chk.AreEqual('', FEvents);
end;

procedure TValidateTests.LongText_FitsTheField;
begin
  var Rows := autofree TMemoryDataSet.Create(nil);
  Rows.AddField('short', ftWideString, 5);
  Rows.AddField('long', ftWideString, 20000);
  Rows.Open;
  Rows.Append;
  Rows.Fields[0].AsString := StringOfChar('a', 10000);
  Rows.Fields[1].AsString := StringOfChar('b', 20000);
  Rows.Post;
  Chk.AreEqual('aaaaa', Rows.Fields[0].AsString);
  Chk.IsTrue(Rows.Fields[1].AsString = StringOfChar('b', 20000), IntToStr(Length(Rows.Fields[1].AsString)));
end;

procedure TValidateTests.Json_Rows;
begin
  var Rows := autofree TJsonDataSet.Create(nil);
  Rows.AttachJson('[{"id":1,"name":"pen","price":2.5}]');
  Rows.Open;
  Watch(Rows);
  Rows.Edit;
  Rows.FieldByName('name').AsString := 'ink';
  Chk.AreEqual('?name=ink !name ', FEvents);
  FIsRefused := True;
  Chk.AreEqual('refused', Told(procedure begin Rows.FieldByName('name').AsString := 'cup' end));
  Chk.AreEqual('refused', Told(procedure begin Rows.FieldByName('id').Clear end));
  Chk.AreEqual('refused', Told(procedure begin Rows.FieldByName('price').Value := 3.5 end));
  Chk.AreEqual('ink', Rows.FieldByName('name').AsString);
  Chk.AreEqual(1, Rows.FieldByName('id').AsInteger);
  Rows.Post;
  Chk.AreEqual('ink', Rows.FieldByName('name').AsString);
  Chk.IsTrue(Rows.FieldByName('price').AsFloat = 2.5);

  Rows.Append;
  Chk.AreEqual('refused', Told(procedure begin Rows.FieldByName('name').AsString := 'cup' end));
  Chk.IsFalse(Rows.Modified);
  Chk.IsTrue(Rows.FieldByName('name').IsNull);
end;

initialization
  RegisterTest(TValidateTests);

end.
