/// <summary>Calculated, lookup and stored calculated fields over a JSON array: the rules of TMemoryDataSet, and none of
///   them in the array or in what is sent.</summary>
unit JsonCalcFieldTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Json,
  Data.DB,
  Data.FmtBcd,
  Data.JsonDataSet,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TJsonCalcFieldTests = class(TTestCase)
  private
    FRows: TJsonDataSet;
    FKinds: TMemoryDataSet;
    FItems: TJsonArray;
    FCalls: Integer;
    FEvents: string;
    { total := price * quantity in dsInternalCalc, shown := total + 1 in dsCalcFields }
    procedure Calc(ADataSet: TDataSet);
    { writes everything whatever the state: only what is being calculated is kept }
    procedure CalcAlways(ADataSet: TDataSet);
    procedure Changed(Sender: TField);
    procedure OnlyLarge(ADataSet: TDataSet; var AAccept: Boolean);
    procedure OnlyShown(ADataSet: TDataSet; var AAccept: Boolean);
    procedure AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind = fkData; ASize: Integer = 0);
    function  Attached(const AText: string): TJsonDataSet;
    function  Sales: TJsonDataSet;
    function  Seen(const AField: string): string;
    function  Changes: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Opened_IsCalculated;
    procedure Edited_AtOnce;
    procedure Edited_TellsItsChange;
    procedure Cancelled_IsTakenBack;
    procedure NewRow_WithDefaults;
    procedure Batch_IsCalculated;
    procedure WhateverTheState;
    procedure Lookup_FollowsItsKey;
    procedure Sorted;
    procedure Sorted_MovesAfterAnEdit;
    procedure Sorted_ByCalculated_IsRefused;
    procedure Filtered_ByEither;
    procedure Located;
    procedure Array_HasItNot;
    procedure Changes_HaveItNot;
    procedure ColumnOfThatName_IsNotSent;
    procedure OnlyItself_IsNoChange;
    procedure Reopened_Detached_Attached;
    procedure ServerValues_AreInIt;
    procedure CancelUpdates_CalculatesAgain;
    procedure Deleted_And_Reindexed;
    procedure NoHandler_IsAnOrdinaryField;
    procedure EveryType_IsKept;
    procedure FieldDefs_StayTheProgrammers;
  end;

implementation

type
  TOpenRows = class(TJsonDataSet);

const
  SalesJson = '[{"id":1,"price":10,"quantity":3,"kind":2},{"id":2,"price":5,"quantity":1,"kind":1},' +
    '{"id":3,"price":2,"quantity":9,"kind":2}]';

procedure TJsonCalcFieldTests.SetUp;
begin
  FRows := nil;
  FKinds := nil;
  FItems := nil;
  FCalls := 0;
  FEvents := '';
end;

procedure TJsonCalcFieldTests.TearDown;
begin
  FreeAndNil(FRows);
  FreeAndNil(FKinds);
  FreeAndNil(FItems);
end;

procedure TJsonCalcFieldTests.Calc(ADataSet: TDataSet);
begin
  if ADataSet.State = dsInternalCalc then
  begin
    Inc(FCalls);
    if ADataSet.FieldByName('price').IsNull or ADataSet.FieldByName('quantity').IsNull then
      ADataSet.FieldByName('total').Clear
    else
      ADataSet.FieldByName('total').AsCurrency := ADataSet.FieldByName('price').AsCurrency * ADataSet.FieldByName('quantity').AsInteger;
  end
  else
    ADataSet.FieldByName('shown').AsCurrency := ADataSet.FieldByName('total').AsCurrency + 1;
end;

procedure TJsonCalcFieldTests.CalcAlways(ADataSet: TDataSet);
begin
  ADataSet.FieldByName('total').AsCurrency := ADataSet.FieldByName('price').AsCurrency * ADataSet.FieldByName('quantity').AsInteger;
  ADataSet.FieldByName('shown').AsCurrency := ADataSet.FieldByName('total').AsCurrency + 1;
end;

procedure TJsonCalcFieldTests.Changed(Sender: TField);
begin
  FEvents := FEvents + Sender.FieldName + '=' + Sender.AsString + ' ';
end;

procedure TJsonCalcFieldTests.OnlyLarge(ADataSet: TDataSet; var AAccept: Boolean);
begin
  AAccept := ADataSet.FieldByName('total').AsCurrency > 10;
end;

procedure TJsonCalcFieldTests.OnlyShown(ADataSet: TDataSet; var AAccept: Boolean);
begin
  AAccept := ADataSet.FieldByName('shown').AsCurrency = 19;
end;

procedure TJsonCalcFieldTests.AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind; ASize: Integer);
begin
  var Field := AClass.Create(FRows);
  Field.FieldName := AName;
  Field.FieldKind := AKind;
  if ASize > 0 then
    Field.Size := ASize;
  Field.DataSet := FRows;
end;

function TJsonCalcFieldTests.Attached(const AText: string): TJsonDataSet;
begin
  FRows := TJsonDataSet.Create(nil);
  Result := FRows;
  AddField(TLargeintField, 'id');
  AddField(TCurrencyField, 'total', fkInternalCalc);
  AddField(TCurrencyField, 'shown', fkCalculated);
  AddField(TLargeintField, 'price');
  AddField(TLargeintField, 'quantity');
  AddField(TLargeintField, 'kind');
  Result.OnCalcFields := Calc;
  FItems := TJsonObject.Parse(AText) as TJsonArray;
  Result.AttachArray(FItems, False);
end;

function TJsonCalcFieldTests.Sales: TJsonDataSet;
begin
  Result := Attached(SalesJson);
  Result.Open;
end;

function TJsonCalcFieldTests.Seen(const AField: string): string;
begin
  Result := '';
  FRows.First;
  while not FRows.Eof do
  begin
    Result := Result + FRows.FieldByName('id').AsString + ':' + FRows.FieldByName(AField).AsString + ' ';
    FRows.Next;
  end;
end;

function TJsonCalcFieldTests.Changes: string;
begin
  var Sent := FRows.ChangesToJson;
  try
    Result := Sent.ToJSON;
  finally
    Sent.Free;
  end;
end;

procedure TJsonCalcFieldTests.Opened_IsCalculated;
begin
  Sales;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'));
  Chk.AreEqual('1:31 2:6 3:19 ', Seen('shown'));
  Chk.AreEqual(3, FCalls, 'each row once');
end;

procedure TJsonCalcFieldTests.Edited_AtOnce;
begin
  Sales;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  Chk.AreEqual('40', FRows.FieldByName('total').AsString);
  Chk.AreEqual('41', FRows.FieldByName('shown').AsString);
  FRows.FieldByName('price').AsInteger := 2;
  FRows.Post;
  Chk.AreEqual('8', FRows.FieldByName('total').AsString, 'posted');
  FRows.Edit;
  FRows.FieldByName('price').Clear;
  Chk.IsTrue(FRows.FieldByName('total').IsNull);
  FRows.Post;
  Chk.IsTrue(FRows.FieldByName('total').IsNull, 'posted: none');
  Chk.AreEqual('1: 2:5 3:18 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.Edited_TellsItsChange;
begin
  Sales;
  FRows.FieldByName('total').OnChange := Changed;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.FieldByName('kind').AsInteger := 1;   // the total stays
  Chk.AreEqual('total=40 ', FEvents);
  FRows.Post;
end;

procedure TJsonCalcFieldTests.Cancelled_IsTakenBack;
begin
  Sales;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Cancel;
  Chk.AreEqual('30', FRows.FieldByName('total').AsString);
  Chk.AreEqual('31', FRows.FieldByName('shown').AsString);
end;

procedure TJsonCalcFieldTests.NewRow_WithDefaults;
begin
  Attached(SalesJson);
  FRows.FieldByName('price').DefaultExpression := '7';
  FRows.FieldByName('quantity').DefaultExpression := '2';
  FRows.Open;
  FRows.Append;
  Chk.AreEqual('14', FRows.FieldByName('total').AsString, 'at once');
  Chk.AreEqual('15', FRows.FieldByName('shown').AsString, 'at once');
  FRows.FieldByName('id').AsInteger := 4;
  FRows.FieldByName('price').AsInteger := 1;
  FRows.Post;
  Chk.AreEqual('1:30 2:5 3:18 4:2 ', Seen('total'));
  Chk.AreEqual('1:31 2:6 3:19 4:3 ', Seen('shown'));
end;

procedure TJsonCalcFieldTests.Batch_IsCalculated;
begin
  Sales;
  FRows.IndexFieldNames := 'total';
  FRows.BeginAppendBatch;
  try
    for var I := 4 to 6 do
    begin
      FRows.Append;
      FRows.FieldByName('id').AsInteger := I;
      FRows.FieldByName('price').AsInteger := I;
      FRows.FieldByName('quantity').AsInteger := I;
      FRows.Post;
    end;
  finally
    FRows.EndAppendBatch;
  end;
  Chk.AreEqual('2:5 4:16 3:18 5:25 1:30 6:36 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.WhateverTheState;
begin
  Attached(SalesJson);
  FRows.OnCalcFields := CalcAlways;
  FRows.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'));
  Chk.AreEqual('1:31 2:6 3:19 ', Seen('shown'));
  Chk.AreEqual(0, FRows.ChangeCount);
end;

procedure TJsonCalcFieldTests.Lookup_FollowsItsKey;
begin
  FKinds := TMemoryDataSet.Create(nil);
  FKinds.AddField('code', ftLargeint, 0);
  FKinds.AddField('name', ftWideString, 20);
  FKinds.Open;
  FKinds.AppendRecord([1, 'one']);
  FKinds.AppendRecord([2, 'two']);
  Attached(SalesJson);
  AddField(TWideStringField, 'kindName', fkLookup, 20);
  var Named := FRows.FieldByName('kindName');
  Named.LookupDataSet := FKinds;
  Named.KeyFields := 'kind';
  Named.LookupKeyFields := 'code';
  Named.LookupResultField := 'name';
  FRows.Open;
  Chk.AreEqual('1:two 2:one 3:two ', Seen('kindName'));
  FRows.First;
  FRows.Edit;
  FRows.FieldByName('kind').AsInteger := 1;
  Chk.AreEqual('one', Named.AsString, 'at once');
  FRows.Post;
  Chk.AreEqual('1:one 2:one 3:two ', Seen('kindName'));
  Chk.IsFalse(Changes.Contains('kindName'), Changes);
end;

procedure TJsonCalcFieldTests.Sorted;
begin
  Attached(SalesJson);
  FRows.IndexFieldNames := 'total DESC';
  FRows.Open;
  Chk.AreEqual('1:30 3:18 2:5 ', Seen('total'));
  Chk.AreEqual('1:31 3:19 2:6 ', Seen('shown'));
  FRows.IndexFieldNames := 'kind;total';
  Chk.AreEqual('2:5 3:18 1:30 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.Sorted_MovesAfterAnEdit;
begin
  Sales;
  FRows.IndexFieldNames := 'total';
  FRows.First;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  Chk.AreEqual('2', FRows.FieldByName('id').AsString, 'the same row');
  Chk.AreEqual('3:18 2:20 1:30 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.Sorted_ByCalculated_IsRefused;
begin
  { it has no value but the one shown }
  Sales;
  Chk.WillRaise(procedure begin FRows.IndexFieldNames := 'shown'; end, EDatabaseError);
end;

procedure TJsonCalcFieldTests.Filtered_ByEither;
begin
  Attached(SalesJson);
  FRows.OnFilterRecord := OnlyLarge;
  FRows.Filtered := True;
  FRows.Open;
  Chk.AreEqual('1:30 3:18 ', Seen('total'));
  FRows.OnFilterRecord := OnlyShown;
  Chk.AreEqual('3:18 ', Seen('total'), 'one that is only shown');
  FRows.First;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 1;
  FRows.Post;
  Chk.IsTrue(FRows.IsEmpty, 'it does not pass now');
  Chk.IsTrue(FRows.FieldByName('shown').IsNull, 'no row, no value');
  FRows.Filtered := False;
  Chk.AreEqual('1:30 2:5 3:2 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.Located;
begin
  Sales;
  Chk.IsTrue(FRows.Locate('total', 18, []));
  Chk.AreEqual('3', FRows.FieldByName('id').AsString);
  Chk.AreEqual('5', VarToStr(FRows.Lookup('id', 2, 'total')));
end;

procedure TJsonCalcFieldTests.Array_HasItNot;
begin
  Sales;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 4;
  FRows.Post;
  var Text := FItems.ToJSON;
  Chk.IsFalse(Text.Contains('total'), Text);
  Chk.IsFalse(Text.Contains('shown'), Text);
end;

procedure TJsonCalcFieldTests.Changes_HaveItNot;
begin
  Sales;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 4;
  FRows.Post;
  FRows.First;
  FRows.Next;
  FRows.Delete;
  Chk.AreEqual(3, FRows.ChangeCount);
  Chk.IsFalse(Changes.Contains('total'), Changes);
  Chk.IsFalse(Changes.Contains('shown'), Changes);
end;

procedure TJsonCalcFieldTests.ColumnOfThatName_IsNotSent;
begin
  { the server sends a column of the same name: the program's value is the one there is, and none goes back }
  Attached('[{"id":1,"price":10,"quantity":3,"kind":1,"total":999,"shown":998}]');
  FRows.Open;
  Chk.AreEqual('1:30 ', Seen('total'));
  Chk.AreEqual('1:31 ', Seen('shown'));
  FRows.First;
  FRows.Edit;
  FRows.FieldByName('quantity').Clear;
  Chk.IsTrue(FRows.FieldByName('total').IsNull, 'not the server''s');
  FRows.Post;
  Chk.IsTrue(FRows.FieldByName('total').IsNull, 'nor after Post');
  Chk.IsFalse(Changes.Contains('total'), Changes);
  Chk.IsFalse(Changes.Contains('shown'), Changes);
end;

procedure TJsonCalcFieldTests.OnlyItself_IsNoChange;
begin
  Attached(SalesJson);
  FRows.OnCalcFields := nil;
  FRows.Open;
  FRows.Edit;
  FRows.FieldByName('total').AsCurrency := 12;
  FRows.Post;
  Chk.AreEqual('12', FRows.FieldByName('total').AsString);
  Chk.AreEqual(0, FRows.ChangeCount, 'nothing to send');
end;

procedure TJsonCalcFieldTests.Reopened_Detached_Attached;
begin
  Sales;
  FRows.Close;
  FRows.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'), 'opened again');
  FRows.Close;
  FRows.AttachJson('[{"id":7,"price":6,"quantity":7,"kind":1}]');
  FRows.Open;
  Chk.AreEqual('7:42 ', Seen('total'), 'other rows');
  Chk.AreEqual('7:43 ', Seen('shown'), 'other rows');
end;

procedure TJsonCalcFieldTests.ServerValues_AreInIt;
begin
  Sales;
  var Answer := autofree TJsonObject.Create;
  Answer.I['price'] := 100;
  Answer.I['total'] := 1;
  TOpenRows(FRows).ReplaceCurrentRowValues(Answer);
  Chk.AreEqual('300', FRows.FieldByName('total').AsString);
  Chk.AreEqual('301', FRows.FieldByName('shown').AsString);
  Chk.AreEqual(0, FRows.ChangeCount);
end;

procedure TJsonCalcFieldTests.CancelUpdates_CalculatesAgain;
begin
  Sales;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 4;
  FRows.Post;
  FRows.CancelUpdates;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'));
end;

procedure TJsonCalcFieldTests.Deleted_And_Reindexed;
begin
  { the values belong to the rows, not to their numbers }
  Sales;
  FRows.First;
  FRows.Delete;
  Chk.AreEqual('2:5 3:18 ', Seen('total'));
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 4;
  FRows.FieldByName('price').AsInteger := 4;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  FRows.Delete;
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 5;
  FRows.Post;
  Chk.AreEqual('2:5 3:18 5: ', Seen('total'));
end;

procedure TJsonCalcFieldTests.NoHandler_IsAnOrdinaryField;
begin
  Attached(SalesJson);
  FRows.OnCalcFields := nil;
  FRows.Open;
  Chk.IsTrue(FRows.FieldByName('total').IsNull);
  Chk.IsTrue(FRows.FieldByName('shown').IsNull);
  FRows.Edit;
  FRows.FieldByName('total').AsCurrency := 12.5;
  FRows.Post;
  FRows.Next;
  FRows.Prior;
  Chk.AreEqual('12.5', FRows.FieldByName('total').AsString);
  FRows.IndexFieldNames := 'total DESC';
  FRows.First;
  Chk.AreEqual('1', FRows.FieldByName('id').AsString);
  Chk.IsFalse(FItems.ToJSON.Contains('total'));
end;

type
  TEveryType = class
    class procedure Calc(ADataSet: TDataSet);
  end;

class procedure TEveryType.Calc(ADataSet: TDataSet);
begin
  if ADataSet.State = dsInternalCalc then
  begin
    ADataSet.FieldByName('words').AsString := 'ab ' + ADataSet.FieldByName('id').AsString;
    ADataSet.FieldByName('memo').AsString := 'long ' + ADataSet.FieldByName('id').AsString;
    ADataSet.FieldByName('day').AsDateTime := EncodeDate(2026, 3, 10) + ADataSet.FieldByName('id').AsInteger;
    ADataSet.FieldByName('yes').AsBoolean := ADataSet.FieldByName('id').AsInteger = 1;
    ADataSet.FieldByName('float').AsFloat := 0.1 + ADataSet.FieldByName('id').AsInteger;
    ADataSet.FieldByName('decimal').AsBCD := StrToBcd('1234567890123456789.25', TFormatSettings.Invariant);
  end;
end;

procedure TJsonCalcFieldTests.EveryType_IsKept;
begin
  FRows := TJsonDataSet.Create(nil);
  AddField(TLargeintField, 'id');
  AddField(TWideStringField, 'words', fkInternalCalc, 20);
  AddField(TWideMemoField, 'memo', fkInternalCalc);
  AddField(TDateTimeField, 'day', fkInternalCalc);
  AddField(TBooleanField, 'yes', fkInternalCalc);
  AddField(TFloatField, 'float', fkInternalCalc);
  AddField(TFMTBCDField, 'decimal', fkInternalCalc, 4);
  FRows.OnCalcFields := TEveryType.Calc;
  FRows.AttachJson('[{"id":1},{"id":2}]');
  FRows.Open;
  FRows.Next;
  Chk.AreEqual('ab 2', FRows.FieldByName('words').AsString);
  Chk.AreEqual('long 2', FRows.FieldByName('memo').AsString);
  Chk.AreEqual('2026-03-12', FormatDateTime('yyyy-mm-dd', FRows.FieldByName('day').AsDateTime));
  Chk.IsFalse(FRows.FieldByName('yes').AsBoolean);
  Chk.IsTrue(Abs(FRows.FieldByName('float').AsFloat - 2.1) < 1E-12);
  Chk.AreEqual('1234567890123456789.25', FRows.FieldByName('decimal').AsString, 'more digits than a JSON number keeps');
  FRows.Edit;
  FRows.FieldByName('id').AsInteger := 1;
  Chk.AreEqual('ab 1', FRows.FieldByName('words').AsString);
  Chk.AreEqual('long 1', FRows.FieldByName('memo').AsString);
  Chk.IsTrue(FRows.FieldByName('yes').AsBoolean);
  FRows.Post;
  Chk.AreEqual('long 1', FRows.FieldByName('memo').AsString);
  Chk.AreEqual('1234567890123456789.25', FRows.FieldByName('decimal').AsString);
end;

procedure TJsonCalcFieldTests.FieldDefs_StayTheProgrammers;
begin
  { what a form saves is what was put there }
  Attached(SalesJson);
  FRows.FieldDefs.Add('id', ftLargeint);
  FRows.FieldDefs.Add('price', ftLargeint);
  FRows.FieldDefs.Add('quantity', ftLargeint);
  FRows.FieldDefs.Add('kind', ftLargeint);
  FRows.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'));
  FRows.Close;
  Chk.AreEqual(4, FRows.FieldDefs.Count);
  FRows.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Seen('total'));
end;

initialization
  RegisterTest(TJsonCalcFieldTests);

end.
