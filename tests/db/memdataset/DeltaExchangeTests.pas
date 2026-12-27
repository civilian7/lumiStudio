/// <summary>The changes of a memory data set as JSON and as a file, and applied to another memory data set.</summary>
unit DeltaExchangeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.IOUtils,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet;
{$ENDREGION}

type
  TDeltaExchangeTests = class(TTestCase)
  private
    FRows: TMemoryDataSet;
    FTarget: TMemoryDataSet;
    procedure Fill(ADataSet: TMemoryDataSet);
    procedure Change(ADataSet: TMemoryDataSet; AId: Integer; const AField: string; const AValue: Variant);
    procedure Remove(ADataSet: TMemoryDataSet; AId: Integer);
    procedure Add(ADataSet: TMemoryDataSet; AId: Integer; const AName: string);
    function TextOf(ADataSet: TMemoryDataSet): string;
    /// <summary>What a data set that received the changes would save.</summary>
    function DeltaText(ADataSet: TMemoryDataSet): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Json_CarriesEveryKind;
    procedure Json_KeepsValuesExactly;
    procedure Json_NothingChanged;
    procedure Json_BadStatus_Raises;
    procedure Json_MissingBefore_Raises;
    procedure Files_AreReadBack;
    procedure Apply_EveryKind;
    procedure Apply_FromJson;
    procedure Apply_IsAChangeHereToo;
    procedure Apply_ConflictChangesNothing;
    procedure Apply_SkipsWhatFails;
    procedure Apply_TooManyErrors;
    procedure Apply_OtherFieldIsKept;
    procedure Apply_MissingRow;
    procedure Apply_InsertedTwice;
    procedure Apply_ChangedKey;
    procedure Apply_WithoutAKey_Raises;
    procedure Apply_WithoutALog;
    procedure Apply_WithoutALog_FailsWhole;
    procedure Apply_ManyRows;
    procedure Apply_FieldsByName;
    procedure Apply_HiddenRows;
  end;

implementation

procedure TDeltaExchangeTests.SetUp;
begin
  FRows := TMemoryDataSet.Create(nil);
  FTarget := TMemoryDataSet.Create(nil);
  Fill(FRows);
  Fill(FTarget);
  FTarget.AddIndex('main', 'id', [ixPrimary]);
end;

procedure TDeltaExchangeTests.TearDown;
begin
  FreeAndNil(FRows);
  FreeAndNil(FTarget);
end;

procedure TDeltaExchangeTests.Fill(ADataSet: TMemoryDataSet);
begin
  ADataSet.AddField('id', ftInteger);
  ADataSet.AddField('name', ftWideString, 20);
  ADataSet.AddField('price', ftCurrency);
  ADataSet.AddField('big', ftFMTBcd);
  ADataSet.AddField('made', ftDateTime);
  ADataSet.AddField('pic', ftBlob);
  ADataSet.Open;
  ADataSet.AppendRecord([1, 'one', 10.1]);
  ADataSet.AppendRecord([2, 'two', 20.2]);
  ADataSet.AppendRecord([3, 'three', 30.3]);
  ADataSet.MergeChangeLog;
end;

procedure TDeltaExchangeTests.Change(ADataSet: TMemoryDataSet; AId: Integer; const AField: string; const AValue: Variant);
begin
  Chk.IsTrue(ADataSet.Locate('id', AId, []), 'row ' + AId.ToString);
  ADataSet.Edit;
  ADataSet.FieldByName(AField).Value := AValue;
  ADataSet.Post;
end;

procedure TDeltaExchangeTests.Remove(ADataSet: TMemoryDataSet; AId: Integer);
begin
  Chk.IsTrue(ADataSet.Locate('id', AId, []), 'row ' + AId.ToString);
  ADataSet.Delete;
end;

procedure TDeltaExchangeTests.Add(ADataSet: TMemoryDataSet; AId: Integer; const AName: string);
begin
  ADataSet.AppendRecord([AId, AName]);
end;

function TDeltaExchangeTests.TextOf(ADataSet: TMemoryDataSet): string;
begin
  Result := '';
  ADataSet.First;
  while not ADataSet.Eof do
  begin
    Result := Result + ADataSet.FieldByName('id').AsString + ADataSet.FieldByName('name').AsString + ' ';
    ADataSet.Next;
  end;
  Result := Result.TrimRight;
end;

function TDeltaExchangeTests.DeltaText(ADataSet: TMemoryDataSet): string;
begin
  Result := '';
  for var Item in ADataSet.BuildDelta do
  begin
    Result := Result + 'umid'[Ord(Item.Status) + 1] + ':';
    for var I := 0 to 1 do
      if I < Length(Item.OriginalValues) then
        Result := Result + VarToStr(Item.OriginalValues[I]);
    Result := Result + '>';
    for var I := 0 to 1 do
      if I < Length(Item.CurrentValues) then
        Result := Result + VarToStr(Item.CurrentValues[I]);
    Result := Result + ' ';
  end;
  Result := Result.TrimRight;
end;

procedure TDeltaExchangeTests.Json_CarriesEveryKind;
begin
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  Add(FRows, 4, 'four');
  var Received := autofree TMemoryDataSet.Create(nil);
  Received.LoadFromJSONText(FRows.DeltaToJSON);
  Chk.IsFalse(Received.Active);
  Received.Open;
  Chk.AreEqual(3, Received.ChangeCount);
  Chk.AreEqual(DeltaText(FRows), DeltaText(Received));
  Chk.AreEqual('1one 1first 2two 4four', TextOf(Received), 'as Delta shows them');
  Received.First;
  Received.Next;
  Chk.IsTrue(Received.UpdateStatus = usModified);
  Chk.AreEqual('one', VarToStr(Received.FieldByName('name').OldValue));
  Chk.AreEqual(3, FRows.ChangeCount, 'reading them changes nothing');
end;

procedure TDeltaExchangeTests.Json_KeepsValuesExactly;
begin
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 9;
  FRows.FieldByName('name').AsString := '가"나\'#10;
  FRows.FieldByName('price').AsCurrency := 922337203685477.5807;
  FRows.FieldByName('big').AsString := '12345678901234567890.123456789';
  FRows.FieldByName('made').AsDateTime := EncodeDate(2026, 12, 27) + EncodeTime(1, 2, 3, 456);
  FRows.FieldByName('pic').AsBytes := [0, 1, 255];
  FRows.Post;
  var Received := autofree TMemoryDataSet.Create(nil);
  Received.LoadFromJSONText(FRows.DeltaToJSON);
  Received.Open;
  for var I := 0 to 4 do
    Chk.AreEqual(FRows.Fields[I].AsString, Received.Fields[I].AsString, FRows.Fields[I].FieldName);
  Chk.IsTrue(Received.FieldByName('price').AsCurrency = 922337203685477.5807);
  Chk.IsTrue(Abs(Received.FieldByName('made').AsDateTime - FRows.FieldByName('made').AsDateTime) < 0.5 / MSecsPerDay);
  Chk.AreEqual(3, Length(Received.FieldByName('pic').AsBytes));
  Chk.AreEqual(255, Received.FieldByName('pic').AsBytes[2]);
end;

procedure TDeltaExchangeTests.Json_NothingChanged;
begin
  var Received := autofree TMemoryDataSet.Create(nil);
  Received.LoadFromJSONText(FRows.DeltaToJSON);
  Received.Open;
  Chk.AreEqual(0, Received.RecordCount);
  Chk.AreEqual(0, Received.ChangeCount);
  Chk.AreEqual(6, Received.FieldCount);
end;

procedure TDeltaExchangeTests.Json_BadStatus_Raises;
begin
  Add(FRows, 4, 'four');
  var Text := FRows.DeltaToJSON.Replace('inserted', 'added');
  var Received := autofree TMemoryDataSet.Create(nil);
  Chk.WillRaise(procedure begin Received.LoadFromJSONText(Text); end, EDatabaseError);
  Chk.AreEqual(0, Received.VisibleRowCount);
end;

procedure TDeltaExchangeTests.Json_MissingBefore_Raises;
begin
  Add(FRows, 4, 'four');
  Add(FRows, 5, 'five');
  var Text := FRows.DeltaToJSON;
  var Last := Text.LastIndexOf('inserted');
  Text := Text.Substring(0, Last) + 'modified' + Text.Substring(Last + 8);
  var Received := autofree TMemoryDataSet.Create(nil);
  Chk.WillRaise(procedure begin Received.LoadFromJSONText(Text); end, EDatabaseError);
  Chk.AreEqual(0, Received.VisibleRowCount, 'nor is the row before it kept');
end;

procedure TDeltaExchangeTests.Files_AreReadBack;
begin
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'delta.tmp');
  try
    var Received := autofree TMemoryDataSet.Create(nil);
    FRows.SaveDeltaToFile(FileName);
    Received.LoadFromFile(FileName);
    Chk.AreEqual(DeltaText(FRows), DeltaText(Received));
    FRows.SaveDeltaToJSON(FileName);
    Received.CancelUpdates;
    Received.LoadFromJSON(FileName);
    Chk.AreEqual(DeltaText(FRows), DeltaText(Received));
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TDeltaExchangeTests.Apply_EveryKind;
begin
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  Add(FRows, 4, 'four');
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual('1first 3three 4four', TextOf(FTarget));
  Chk.AreEqual(0, FRows.ChangeCount);
end;

procedure TDeltaExchangeTests.Apply_FromJson;
begin
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  var Received := autofree TMemoryDataSet.Create(nil);
  Received.LoadFromJSONText(FRows.DeltaToJSON);
  Chk.AreEqual(0, FTarget.ApplyDelta(Received));
  Chk.AreEqual('1first 3three', TextOf(FTarget));
end;

procedure TDeltaExchangeTests.Apply_IsAChangeHereToo;
begin
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  Add(FRows, 4, 'four');
  var Sent := DeltaText(FRows);
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual(Sent, DeltaText(FTarget));
  FTarget.CancelUpdates;
  Chk.AreEqual('1one 2two 3three', TextOf(FTarget));
end;

procedure TDeltaExchangeTests.Apply_ConflictChangesNothing;
begin
  Change(FTarget, 2, 'name', 'zwei');
  FTarget.MergeChangeLog;
  Change(FRows, 1, 'name', 'first');
  Change(FRows, 2, 'name', 'deux');
  var Told := '';
  try
    FTarget.ApplyDelta(FRows);
  except
    on E: EDatabaseError do
      Told := E.Message;
  end;
  Chk.IsTrue(Told.Contains('id=2') and Told.Contains('zwei'), Told);
  Chk.AreEqual('1one 2zwei 3three', TextOf(FTarget));
  Chk.AreEqual(0, FTarget.ChangeCount);
  Chk.AreEqual(2, FRows.ChangeCount);

  FRows.UpdateMode := upWhereKeyOnly;
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual('1first 2deux 3three', TextOf(FTarget));
end;

procedure TDeltaExchangeTests.Apply_SkipsWhatFails;
begin
  Change(FTarget, 2, 'name', 'zwei');
  Change(FRows, 1, 'name', 'first');
  Change(FRows, 2, 'name', 'deux');
  Remove(FRows, 3);
  Chk.AreEqual(1, FTarget.ApplyDelta(FRows, 5));
  Chk.AreEqual('1first 2zwei', TextOf(FTarget));
  Chk.AreEqual('m:2two>2deux', DeltaText(FRows));
end;

procedure TDeltaExchangeTests.Apply_TooManyErrors;
begin
  Change(FTarget, 2, 'name', 'zwei');
  Change(FRows, 1, 'name', 'first');
  Change(FRows, 2, 'name', 'deux');
  Chk.AreEqual(1, FTarget.ApplyDelta(FRows, 0));
  Chk.AreEqual('1one 2zwei 3three', TextOf(FTarget));
  Chk.AreEqual(2, FRows.ChangeCount);
end;

procedure TDeltaExchangeTests.Apply_OtherFieldIsKept;
begin
  Change(FTarget, 1, 'price', 99);
  Change(FRows, 1, 'name', 'first');
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.IsTrue(FTarget.Locate('id', 1, []));
  Chk.AreEqual('first', FTarget.FieldByName('name').AsString);
  Chk.AreEqual('99', FTarget.FieldByName('price').AsString);
end;

procedure TDeltaExchangeTests.Apply_MissingRow;
begin
  Remove(FTarget, 2);
  Change(FRows, 2, 'name', 'deux');
  Chk.WillRaise(procedure begin FTarget.ApplyDelta(FRows); end, EDatabaseError);
  FRows.CancelUpdates;
  Remove(FRows, 2);
  Chk.WillRaise(procedure begin FTarget.ApplyDelta(FRows); end, EDatabaseError);
end;

procedure TDeltaExchangeTests.Apply_InsertedTwice;
begin
  Add(FTarget, 4, 'vier');
  Add(FRows, 4, 'four');
  Chk.WillRaise(procedure begin FTarget.ApplyDelta(FRows); end, EDatabaseError);
  Chk.AreEqual('1one 2two 3three 4vier', TextOf(FTarget));
end;

procedure TDeltaExchangeTests.Apply_ChangedKey;
begin
  Remove(FRows, 1);
  Add(FRows, 1, 'again');
  Change(FRows, 2, 'id', 7);
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  FTarget.IndexName := 'main';
  Chk.AreEqual('1again 3three 7two', TextOf(FTarget));
end;

procedure TDeltaExchangeTests.Apply_WithoutAKey_Raises;
begin
  Change(FTarget, 1, 'name', 'first');
  Chk.WillRaise(procedure begin FRows.ApplyDelta(FTarget); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTarget.ApplyDelta(FTarget); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTarget.ApplyDelta(nil); end, EDatabaseError);
end;

procedure TDeltaExchangeTests.Apply_WithoutALog;
begin
  FTarget.LogChanges := False;
  Change(FRows, 1, 'name', 'first');
  Remove(FRows, 2);
  Remove(FRows, 3);
  Add(FRows, 4, 'four');
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual('1first 4four', TextOf(FTarget));
  Chk.AreEqual(0, FTarget.ChangeCount);
end;

procedure TDeltaExchangeTests.Apply_WithoutALog_FailsWhole;
begin
  // the second unique index refuses the last row, when the first are already in
  FTarget.AddIndex('names', 'name', [ixUnique]);
  for var Logged in [True, False] do
  begin
    FTarget.LogChanges := Logged;
    FRows.CancelUpdates;
    Change(FRows, 1, 'name', 'first');
    Remove(FRows, 2);
    Add(FRows, 4, 'three');
    Chk.WillRaise(procedure begin FTarget.ApplyDelta(FRows); end, EDatabaseError);
    Chk.AreEqual('1one 2two 3three', TextOf(FTarget));
    Chk.AreEqual(0, FTarget.ChangeCount);
    Chk.AreEqual(3, FRows.ChangeCount);
    Chk.AreEqual(Logged, FTarget.LogChanges);
  end;
end;

procedure TDeltaExchangeTests.Apply_ManyRows;
begin
  for var I := 10 to 30009 do
    Add(FRows, I, 'n' + I.ToString);
  var Started := TThread.GetTickCount64;
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual(30003, FTarget.RecordCount);
  Chk.IsTrue(TThread.GetTickCount64 - Started < 10000, 'time');
end;

procedure TDeltaExchangeTests.Apply_FieldsByName;
begin
  var Few := autofree TMemoryDataSet.Create(nil);
  Few.AddField('name', ftWideString, 20);
  Few.AddField('id', ftInteger);
  Few.AddField('unknown', ftInteger);
  Few.Open;
  Few.AppendRecord(['one', 1, 5]);
  Few.MergeChangeLog;
  Few.Edit;
  Few.FieldByName('name').AsString := 'first';
  Few.Post;
  Few.AppendRecord(['four', 4, 6]);
  Chk.AreEqual(0, FTarget.ApplyDelta(Few));
  Chk.AreEqual('1first 2two 3three 4four', TextOf(FTarget));
  Chk.IsTrue(FTarget.Locate('id', 1, []));
  Chk.AreEqual('10.1', FTarget.FieldByName('price').AsString);
end;

procedure TDeltaExchangeTests.Apply_HiddenRows;
begin
  FTarget.Filter := 'id = 1';
  FTarget.Filtered := True;
  Change(FRows, 2, 'name', 'deux');
  Remove(FRows, 3);
  Chk.AreEqual(0, FTarget.ApplyDelta(FRows));
  Chk.AreEqual('1one', TextOf(FTarget));
  FTarget.Filtered := False;
  Chk.AreEqual('1one 2deux', TextOf(FTarget));
end;

initialization
  RegisterTest(TDeltaExchangeTests);

end.
