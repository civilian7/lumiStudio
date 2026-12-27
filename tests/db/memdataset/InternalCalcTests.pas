/// <summary>fkInternalCalc: calculated by OnCalcFields with State = dsInternalCalc, kept with the rows, never sent.</summary>
unit InternalCalcTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.Sql.Components;
{$ENDREGION}

type
  TInternalCalcTests = class(TTestCase)
  private
    FRows: TCustomMemoryDataSet;
    FDatabase: TDatabase;
    FCalls: Integer;
    FEvents: string;
    { total := price * quantity in dsInternalCalc, shown := total + 1 in dsCalcFields }
    procedure Calc(ADataSet: TDataSet);
    { the same without a look at State }
    procedure CalcAlways(ADataSet: TDataSet);
    procedure CalcEveryType(ADataSet: TDataSet);
    procedure Exec(const ASQL: string);
    procedure Changed(Sender: TField);
    procedure CancelRow(Sender: TField);
    procedure AddField(ADataSet: TDataSet; AClass: TFieldClass; const AName: string; AKind: TFieldKind = fkData; ASize: Integer = 0);
    { the fields total (in the middle), shown, and what the table has }
    procedure AddFields(ADataSet: TDataSet);
    function Memory: TMemoryDataSet;
    function Query: TQuery;
    function Total: Variant;
    function Totals: string;
    function Names(const ANames: TArray<string>): string;
    function Asked(const ASQL: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Calculated_WhenAFieldChanges;
    procedure Calculated_ForANewRow;
    procedure Calculated_AlsoAnOrdinaryCalcField;
    procedure Calculated_WhateverTheState;
    procedure Calculated_TellsItsChange;
    procedure Cancel_TakesItBack;
    procedure HandlerThatCancels_IsFine;
    procedure LoadedRows_AreCalculatedOnce;
    procedure Sorted_Filtered_Summed;
    procedure Undo_And_CancelUpdates;
    procedure EveryType_IsKept;
    procedure Delta_HasItNot;
    procedure Delta_Applied_IsCalculatedThere;
    procedure Snapshot_KeepsIt;
    procedure OldChanges_MoveWithTheColumn;
    procedure Clone_SeesIt;
    procedure Query_Post_DoesNotSendIt;
    procedure Query_Cached_DoesNotSendIt;
    procedure Query_ServerValues_AreInIt;
    procedure Query_Refresh_CalculatesAgain;
    procedure Query_ColumnOfThatName_IsNotSent;
    procedure Query_WhereAll_LeavesItOut;
    procedure NoHandler_IsAnOrdinaryField;
  end;

implementation

procedure TInternalCalcTests.SetUp;
begin
  FRows := nil;
  FDatabase := nil;
  FCalls := 0;
  FEvents := '';
end;

procedure TInternalCalcTests.TearDown;
begin
  FreeAndNil(FRows);
  FreeAndNil(FDatabase);
end;

procedure TInternalCalcTests.Calc(ADataSet: TDataSet);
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

procedure TInternalCalcTests.CalcAlways(ADataSet: TDataSet);
begin
  ADataSet.FieldByName('total').AsCurrency := ADataSet.FieldByName('price').AsCurrency * ADataSet.FieldByName('quantity').AsInteger;
  ADataSet.FieldByName('shown').AsCurrency := ADataSet.FieldByName('total').AsCurrency + 1;
end;

procedure TInternalCalcTests.Exec(const ASQL: string);
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := ASQL;
  Query.ExecSQL;
end;

procedure TInternalCalcTests.Changed(Sender: TField);
begin
  FEvents := FEvents + Sender.FieldName + '=' + Sender.AsString + ' ';
end;

procedure TInternalCalcTests.CancelRow(Sender: TField);
begin
  Sender.DataSet.Cancel;
end;

procedure TInternalCalcTests.AddField(ADataSet: TDataSet; AClass: TFieldClass; const AName: string; AKind: TFieldKind; ASize: Integer);
begin
  var Field := AClass.Create(ADataSet);
  Field.FieldName := AName;
  Field.FieldKind := AKind;
  if ASize > 0 then
    Field.Size := ASize;
  Field.DataSet := ADataSet;
end;

procedure TInternalCalcTests.AddFields(ADataSet: TDataSet);
begin
  AddField(ADataSet, TLargeintField, 'id');
  AddField(ADataSet, TCurrencyField, 'total', fkInternalCalc);
  AddField(ADataSet, TCurrencyField, 'shown', fkCalculated);
end;

function TInternalCalcTests.Memory: TMemoryDataSet;
begin
  Result := TMemoryDataSet.Create(nil);
  FRows := Result;
  AddFields(Result);
  AddField(Result, TCurrencyField, 'price');
  AddField(Result, TIntegerField, 'quantity');
  Result.OnCalcFields := Calc;
  Result.CreateDataSet;
end;

function TInternalCalcTests.Query: TQuery;
begin
  if FDatabase = nil then
  begin
    FDatabase := TDatabase.Create(nil);
    FDatabase.Driver := dbSQLite;
    FDatabase.DatabaseName := ':memory:';
    FDatabase.Pooling.Enabled := False;
    Exec('CREATE TABLE sale(id INTEGER PRIMARY KEY, price DECIMAL(12,2), quantity INTEGER NOT NULL DEFAULT 2)');
    Exec('INSERT INTO sale VALUES(1, 10, 3), (2, 5, 1), (3, 2, 9)');
  end;

  Result := TQuery.Create(nil);
  FRows := Result;
  Result.Database := FDatabase;
  Result.SQL.Text := 'SELECT id, price, quantity FROM sale ORDER BY id';
  Result.TableName := 'sale';
  Result.KeyFields := 'id';
  AddFields(Result);
  AddField(Result, TFMTBCDField, 'price', fkData, 2);
  AddField(Result, TLargeintField, 'quantity');
  Result.OnCalcFields := Calc;
end;

function TInternalCalcTests.Total: Variant;
begin
  Result := FRows.FieldByName('total').Value;
end;

function TInternalCalcTests.Totals: string;
begin
  Result := '';
  FRows.First;
  while not FRows.Eof do
  begin
    Result := Result + FRows.FieldByName('id').AsString + ':' + FRows.FieldByName('total').AsString + ' ';
    FRows.Next;
  end;
end;

function TInternalCalcTests.Names(const ANames: TArray<string>): string;
begin
  Result := string.Join(',', ANames);
end;

function TInternalCalcTests.Asked(const ASQL: string): string;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := FDatabase;
  Query.SQL.Text := ASQL;
  Query.Open;
  Result := Query.Fields[0].AsString;
end;

procedure TInternalCalcTests.Calculated_WhenAFieldChanges;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Chk.AreEqual('30', VarToStr(Total), 'posted');
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Chk.AreEqual('40', VarToStr(Total), 'at once');
  Rows.FieldByName('price').AsCurrency := 2;
  Rows.Post;
  Chk.AreEqual('8', VarToStr(Total), 'stored');
  Rows.Edit;
  Rows.FieldByName('price').Clear;
  Chk.IsTrue(VarIsNull(Total), 'none');
  Rows.Cancel;
end;

procedure TInternalCalcTests.Calculated_ForANewRow;
begin
  var Rows := Memory;
  Rows.FieldByName('price').DefaultExpression := '7';
  Rows.FieldByName('quantity').DefaultExpression := '2';
  Rows.Append;
  Chk.AreEqual('14', VarToStr(Total), 'of the defaults');
  Rows.FieldByName('id').AsInteger := 1;
  Rows.Post;
  Chk.AreEqual('14', VarToStr(Total));
end;

procedure TInternalCalcTests.Calculated_AlsoAnOrdinaryCalcField;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 5;
  Chk.AreEqual('51', Rows.FieldByName('shown').AsString, 'while typing');
  Rows.Post;
  Chk.AreEqual('51', Rows.FieldByName('shown').AsString, 'posted');
end;

procedure TInternalCalcTests.Calculated_WhateverTheState;
begin
  var Rows := Memory;
  Rows.OnCalcFields := CalcAlways;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.AppendRecord([2, nil, nil, 10, 4]);
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 5;
  Chk.AreEqual('50 51', Rows.FieldByName('total').AsString + ' ' + Rows.FieldByName('shown').AsString);
  Rows.Post;
  Rows.First;
  Chk.IsFalse(Rows.Modified, 'reading a row changes nothing');
  Chk.AreEqual('30 31', Rows.FieldByName('total').AsString + ' ' + Rows.FieldByName('shown').AsString);
end;

procedure TInternalCalcTests.Calculated_TellsItsChange;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.FieldByName('total').OnChange := Changed;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.FieldByName('id').AsInteger := 8;   // the total stays
  Chk.AreEqual('total=40 ', FEvents);
  Rows.Post;
end;

procedure TInternalCalcTests.Cancel_TakesItBack;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Cancel;
  Chk.AreEqual('30', VarToStr(Total));
end;

procedure TInternalCalcTests.HandlerThatCancels_IsFine;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.FieldByName('total').OnChange := CancelRow;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Chk.IsTrue(Rows.State = dsBrowse);
  Chk.AreEqual('30', VarToStr(Total));
end;

procedure TInternalCalcTests.LoadedRows_AreCalculatedOnce;
begin
  var Rows := Memory;
  Rows.Close;
  Rows.AppendRow([1, 10, 3, Null]);
  Rows.AppendRow([2, 5, 1]);
  Rows.Open;
  Chk.AreEqual('1:30 2:5 ', Totals, 'open');
  Chk.AreEqual(2, FCalls, 'each row once');
  Rows.AppendRow([3, 7, 7]);
  Chk.AreEqual('1:30 2:5 3:49 ', Totals, 'one more');
  Chk.AreEqual(0, Rows.ChangeCount, 'no change');
  Rows.Close;
  Rows.Open;
  Chk.AreEqual(3, FCalls, 'what is stored is not calculated again');
end;

procedure TInternalCalcTests.Sorted_Filtered_Summed;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.AppendRecord([2, nil, nil, 5, 1]);
  Rows.AppendRecord([3, nil, nil, 2, 9]);
  Rows.IndexFieldNames := 'total';
  Chk.AreEqual('2:5 3:18 1:30 ', Totals, 'sorted');
  Rows.First;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 5;   // 25
  Rows.Post;
  Chk.AreEqual('3:18 2:25 1:30 ', Totals, 'the row went to its place');
  Rows.Filter := 'total > 20';
  Rows.Filtered := True;
  Chk.AreEqual('2:25 1:30 ', Totals, 'filtered');
  Rows.Filtered := False;
  var Sum := Rows.Aggregates.Add;
  Sum.Expression := 'SUM(total)';
  Sum.Active := True;
  Rows.AggregatesActive := True;
  Chk.AreEqual('73', VarToStr(Sum.Value), 'summed');
end;

procedure TInternalCalcTests.Undo_And_CancelUpdates;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.MergeChangeLog;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 5;
  Rows.Post;
  Chk.AreEqual('50', VarToStr(Total));
  Rows.UndoLastChange(True);
  Chk.AreEqual('40', VarToStr(Total), 'undone');
  Rows.CancelUpdates;
  Chk.AreEqual('30', VarToStr(Total), 'cancelled');
end;

procedure TInternalCalcTests.CalcEveryType(ADataSet: TDataSet);
begin
  var Id := ADataSet.FieldByName('id').AsInteger;
  ADataSet.FieldByName('text').AsString := '글' + Id.ToString;
  ADataSet.FieldByName('memo').AsString := string.Create('긴', 500) + Id.ToString;
  ADataSet.FieldByName('blob').AsBytes := [Id, 2, 3];
  ADataSet.FieldByName('moment').AsDateTime := 40000 + Id;
  ADataSet.FieldByName('flag').AsBoolean := Odd(Id);
  ADataSet.FieldByName('exact').AsString := '12345678901234567.0001';
  ADataSet.FieldByName('rough').AsFloat := Id / 4;
end;

procedure TInternalCalcTests.EveryType_IsKept;
begin
  var Rows := TMemoryDataSet.Create(nil);
  FRows := Rows;
  AddField(Rows, TIntegerField, 'id');
  AddField(Rows, TWideStringField, 'text', fkInternalCalc, 40);
  AddField(Rows, TWideMemoField, 'memo', fkInternalCalc);
  AddField(Rows, TBlobField, 'blob', fkInternalCalc);
  AddField(Rows, TDateTimeField, 'moment', fkInternalCalc);
  AddField(Rows, TBooleanField, 'flag', fkInternalCalc);
  AddField(Rows, TFMTBCDField, 'exact', fkInternalCalc, 4);
  AddField(Rows, TFloatField, 'rough', fkInternalCalc);
  Rows.OnCalcFields := CalcEveryType;
  Rows.CreateDataSet;
  Rows.AppendRecord([1]);
  Rows.AppendRecord([2]);
  Rows.First;
  Rows.Edit;
  Rows.FieldByName('id').AsInteger := 3;
  Rows.Post;
  Chk.AreEqual('글3', Rows.FieldByName('text').AsString);
  Chk.AreEqual(501, Length(Rows.FieldByName('memo').AsString));
  Chk.AreEqual(3, Rows.FieldByName('blob').AsBytes[0]);
  Chk.AreEqual(3, Length(Rows.FieldByName('blob').AsBytes));
  Chk.IsTrue(Rows.FieldByName('moment').AsDateTime = 40003);
  Chk.IsTrue(Rows.FieldByName('flag').AsBoolean);
  Chk.AreEqual('12345678901234567.0001', Rows.FieldByName('exact').AsString);
  Chk.IsTrue(Rows.FieldByName('rough').AsFloat = 0.75);
end;

procedure TInternalCalcTests.Delta_HasItNot;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.MergeChangeLog;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Rows.AppendRecord([2, nil, nil, 5, 1]);
  var Delta := Rows.BuildDelta;
  Chk.AreEqual('id,price,quantity', Names(Delta[0].FieldNames));
  Chk.AreEqual(3, Length(Delta[0].OriginalValues));
  Chk.AreEqual(3, Length(Delta[1].CurrentValues));
  Chk.IsTrue(Pos('total', Rows.DeltaToJSON) = 0, 'the JSON');

  var Taken := autofree TMemoryDataSet.Create(nil);
  Taken.Data := Rows.Delta;
  Taken.Open;
  Chk.IsTrue(Taken.FindField('total') = nil, 'the packet');
  Chk.AreEqual(3, Taken.FieldCount);
end;

procedure TInternalCalcTests.Delta_Applied_IsCalculatedThere;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  Rows.MergeChangeLog;

  var Other := autofree TMemoryDataSet.Create(nil);
  Other.AddField('id', ftLargeint);
  Other.AddField('price', ftCurrency);
  Other.AddField('quantity', ftInteger);
  Other.AddField('total', ftCurrency);
  Other.AppendRow([1, 10, 3, 999]);
  Other.Open;
  Other.Edit;
  Other.FieldByName('quantity').AsInteger := 6;
  Other.Post;
  Other.AppendRecord([2, 5, 5, 999]);
  Rows.IndexDefs.Add('PK', 'id', [ixPrimary, ixUnique]);
  Chk.AreEqual(0, Rows.ApplyDelta(Other), 'applied');
  Chk.AreEqual('1:60 2:25 ', Totals, 'by the handler here, not what the other says');
end;

procedure TInternalCalcTests.Snapshot_KeepsIt;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  var Copied := autofree TMemoryDataSet.Create(nil);
  Copied.Data := Rows.Data;
  Copied.Open;
  Chk.AreEqual('30', Copied.FieldByName('total').AsString);
end;

procedure TInternalCalcTests.OldChanges_MoveWithTheColumn;
begin
  // total stands in the middle, there are changes, and then the field becomes one that is calculated
  var Rows := TMemoryDataSet.Create(nil);
  FRows := Rows;
  Rows.AddField('id', ftLargeint);
  Rows.AddField('total', ftCurrency);
  Rows.AddField('price', ftCurrency);
  Rows.AddField('quantity', ftInteger);
  Rows.AppendRow([1, 30, 10, 3]);
  Rows.IndexFieldNames := 'price';
  Rows.Open;
  Rows.Edit;
  Rows.FieldByName('price').AsCurrency := 20;
  Rows.Post;
  Rows.Close;
  AddFields(Rows);
  AddField(Rows, TCurrencyField, 'price');
  AddField(Rows, TIntegerField, 'quantity');
  Rows.OnCalcFields := Calc;
  Rows.Open;
  Chk.AreEqual('30', VarToStr(Total), 'a stored value stays');
  Chk.IsTrue(Rows.FieldByName('price').OldValue = 10, 'the old price');
  var Delta := Rows.BuildDelta;
  Chk.AreEqual('id,price,quantity', Names(Delta[0].FieldNames));
  Chk.AreEqual('10 20', VarToStr(Delta[0].OriginalValues[1]) + ' ' + VarToStr(Delta[0].CurrentValues[1]));
  Rows.AppendRecord([2, nil, nil, 5, 1]);
  Rows.First;
  Chk.AreEqual(2, Rows.FieldByName('id').AsInteger, 'still sorted by price');
  Rows.UndoLastChange(False);
  Rows.UndoLastChange(False);
  Chk.AreEqual('10', Rows.FieldByName('price').AsString, 'undone');
  Chk.AreEqual('3', Rows.FieldByName('quantity').AsString);
end;

procedure TInternalCalcTests.Clone_SeesIt;
begin
  var Rows := Memory;
  Rows.AppendRecord([1, nil, nil, 10, 3]);
  var Clone := autofree TMemoryDataSet.Create(nil);
  Clone.CloneCursor(Rows, True);
  Clone.Open;
  Chk.AreEqual('30', Clone.FieldByName('total').AsString);
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Clone.First;
  Chk.AreEqual('40', Clone.FieldByName('total').AsString);
  Chk.AreEqual('id,price,quantity', Names(Clone.BuildDelta[0].FieldNames));
end;

procedure TInternalCalcTests.Query_Post_DoesNotSendIt;
begin
  Query.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Totals, 'read');
  FRows.First;
  FRows.Edit;
  FRows.FieldByName('quantity').AsInteger := 4;
  FRows.Post;
  Chk.AreEqual('40', VarToStr(Total));
  Chk.AreEqual('4', Asked('SELECT quantity FROM sale WHERE id = 1'), 'saved');
  FRows.Append;
  FRows.FieldByName('id').AsInteger := 9;
  FRows.FieldByName('price').AsInteger := 6;
  FRows.FieldByName('quantity').AsInteger := 6;
  FRows.Post;
  Chk.AreEqual('36', VarToStr(Total));
  Chk.AreEqual('6', Asked('SELECT price FROM sale WHERE id = 9'), 'inserted');
  FRows.Delete;
  Chk.AreEqual('0', Asked('SELECT COUNT(*) FROM sale WHERE id = 9'), 'deleted');
end;

procedure TInternalCalcTests.Query_Cached_DoesNotSendIt;
begin
  var Rows := Query;
  Rows.CachedUpdates := True;
  Rows.Open;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Rows.Append;
  Rows.FieldByName('price').AsInteger := 6;
  Rows.Post;
  Chk.AreEqual(0, Rows.ApplyUpdates(0), 'no error');
  Chk.AreEqual('4 4', Asked('SELECT quantity FROM sale WHERE id = 1') + ' ' + Asked('SELECT COUNT(*) FROM sale'));
  Rows.Last;
  Chk.AreEqual('4 2', Rows.FieldByName('id').AsString + ' ' + Rows.FieldByName('quantity').AsString, 'what the server gave');
  Chk.AreEqual('12', VarToStr(Total), 'is in the total');
end;

procedure TInternalCalcTests.Query_ServerValues_AreInIt;
begin
  Query.Open;
  FRows.Append;
  FRows.FieldByName('price').AsInteger := 6;
  FRows.Post;
  Chk.AreEqual('2', FRows.FieldByName('quantity').AsString, 'the default of the column');
  Chk.AreEqual('12', VarToStr(Total));
end;

procedure TInternalCalcTests.Query_Refresh_CalculatesAgain;
begin
  Query.Open;
  Exec('UPDATE sale SET quantity = 100 WHERE id = 1');
  TQuery(FRows).RefreshRecord;
  Chk.AreEqual('1000', VarToStr(Total), 'one row');
  Exec('UPDATE sale SET quantity = 1');
  FRows.Refresh;
  Chk.AreEqual('1:10 2:5 3:2 ', Totals, 'all rows');
end;

procedure TInternalCalcTests.Query_ColumnOfThatName_IsNotSent;
begin
  // what the server calculates gives way to the handler, whose value changes with the row
  var Rows := Query;
  Rows.SQL.Text := 'SELECT id, price * quantity + 0.5 AS total, price, quantity FROM sale ORDER BY id';
  Rows.Open;
  Chk.AreEqual('1:30 2:5 3:18 ', Totals, 'read');
  Rows.First;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Chk.AreEqual('40', VarToStr(Total));
  Rows.Refresh;
  Chk.AreEqual('1:40 2:5 3:18 ', Totals, 'read again');
  Rows.First;
  Chk.AreEqual('10', Rows.FieldByName('price').AsString, 'each in its column');
end;

procedure TInternalCalcTests.Query_WhereAll_LeavesItOut;
begin
  var Rows := Query;
  Rows.UpdateMode := upWhereAll;
  Rows.Open;
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Chk.AreEqual('4', Asked('SELECT quantity FROM sale WHERE id = 1'));
end;

procedure TInternalCalcTests.NoHandler_IsAnOrdinaryField;
begin
  var Rows := Memory;
  Rows.OnCalcFields := nil;
  Rows.AppendRecord([1, 77, nil, 10, 3]);
  Rows.Edit;
  Rows.FieldByName('quantity').AsInteger := 4;
  Rows.Post;
  Chk.AreEqual('77', VarToStr(Total));
end;

initialization
  RegisterTest(TInternalCalcTests);

end.
