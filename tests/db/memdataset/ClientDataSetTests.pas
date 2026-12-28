/// <summary>What a program written for Delphi's TClientDataSet asks of the memory dataset.</summary>
unit ClientDataSetTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Diagnostics,
  Data.DB,
  Data.FmtBcd,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet;
{$ENDREGION}

type
  /// <summary>Sales: Id, Dept, Price (currency), Qty (integer), Rate (double).</summary>
  TSalesTestCase = class(TTestCase)
  protected
    FSales: TMemoryDataSet;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure Sell(AId: Integer; const ADept: string; const APrice, AQty: Variant);
    /// <summary>1 A 10.10 x 2, 2 B 5 x 3, 3 A 1.05 x 10, 4 B null x 7. In order of Dept.</summary>
    procedure FillSales;
    /// <summary>An aggregate of the expression, worked out by the dataset's order.</summary>
    function Total(const AExpression: string; ALevel: Integer = 0): TAggregate;
    procedure CheckMoney(const AExpected: string; const AValue: Variant; const AMsg: string = '');
  end;

  TAggregateExpressionTests = class(TSalesTestCase)
  private
    FUpdates: Integer;
    procedure SeeUpdate(Agg: TAggregate);
    procedure SeeDear(DataSet: TDataSet; var Accept: Boolean);
  published
    procedure Sum_OfAProduct;
    procedure Totals_InArithmetic;
    procedure Null_IsLeftOut;
    procedure Nothing_IsNull;
    procedure Count_Forms;
    procedure MinMaxAvg;
    procedure Money_IsExact;
    procedure LargeSum_DoesNotWrap;
    procedure Group_OfTheRowShown;
    procedure Group_NeedsItsIndex;
    procedure Group_WhileInserting;
    procedure Edit_Insert_Delete;
    procedure Edit_MovesToAnotherGroup;
    procedure Edit_TakesTheMaximumAway;
    procedure Filter_And_Range;
    procedure Cancel_And_Undo;
    procedure Detail_FollowsTheMaster;
    procedure Expression_WithAMistake;
    procedure Expression_FieldOutsideATotal;
    procedure Inactive_IsNull;
    procedure Find_IndexOf;
    procedure OnUpdate_IsCalled;
    procedure OneRow_DoesNotCountAll;
  end;

  TAggregateFieldTests = class(TSalesTestCase)
  private
    FTotal: TAggregateField;
    function AddField(const AName, AExpression: string; ALevel: Integer = 0; const AIndexName: string = ''): TAggregateField;
  published
    procedure Value_And_Text;
    procedure Text_OfADouble;
    procedure FormatBcd_Forms;
    procedure IsNotAmongTheFields;
    procedure FieldByName_FindsIt;
    procedure Group;
    procedure FollowsEdits;
    procedure Switch_Off;
    procedure Field_IsFreedFirst;
    procedure ActiveAggs_OfALevel;
  end;

  TRowStatusTests = class(TSalesTestCase)
  private
    FSeen: string;
    procedure SeeValues(DataSet: TDataSet);
  published
    procedure UpdateStatus_OfEachRow;
    procedure OldValue_BeforeAndAfterPost;
    procedure OldValue_OfNewRow;
    procedure OldValue_InBeforePost;
    procedure NewValue_CurValue;
    procedure RevertRecord_Restores;
    procedure UndoLastChange_SaysWhether;
    procedure StatusFilter_Deleted;
  end;

  TPacketTests = class(TSalesTestCase)
  private
    FOther: TMemoryDataSet;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Data_Copies;
    procedure Data_KeepsTheChanges;
    procedure Data_OfNothing_IsNull;
    procedure Data_Null_Empties;
    procedure Data_KeepsTheIndex;
    procedure Data_SomethingElse;
    procedure Data_CutShort;
    procedure Data_WrongSizes;
    procedure Delta_NothingChanged;
    procedure Delta_Modified_IsTwoRows;
    procedure Delta_InsertedAndDeleted;
    procedure AppendData_ByName;
  end;

  TCursorTests = class(TSalesTestCase)
  private
    FOther: TMemoryDataSet;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Clone_SeesTheSameRows;
    procedure Clone_TakesTheSettings;
    procedure Clone_Reset;
    procedure Clone_KeepSettings;
    procedure Clone_OfAClone;
    procedure Clone_Again;
    procedure Clone_OfItself;
    procedure Clone_FollowsCancelUpdates;
    procedure Clone_Data_IsACopy;
    procedure GotoCurrent_SameRow;
    procedure GotoCurrent_HiddenRow;
  end;

  TIndexRangeTests = class(TSalesTestCase)
  published
    procedure Range_BySetKeyState;
    procedure Range_EditOneSide;
    procedure Range_Exclusive;
    procedure Range_CancelledEdit;
    procedure Range_ArrayThenEdit;
    procedure Range_WhileTyping;
    procedure ApplyRange_WithNothing;
    procedure Ranged_Flag;
    procedure IndexNames_And_Fields;
    procedure GroupingLevel_OfTheIndex;
    procedure GroupState_Places;
    procedure GroupState_WrongLevel;
  end;

  TCreateTests = class(TTestCase)
  private
    FTable: TMemoryDataSet;
    function AddField(AClass: TFieldClass; const AName: string; ASize: Integer = 0): TField;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FromFieldDefs;
    procedure FromFields;
    procedure FromFields_ByOpen;
    procedure Twice_IsRefused;
    procedure EmptyDataSet_KeepsTheFields;
    procedure StringField_KeepsKorean;
    procedure MemoField_KeepsKorean;
    procedure EveryNumber_IsEdited;
  end;

implementation

function PacketOf(ATable: TMemoryDataSet): TBytes;
begin
  var Stream := TBytesStream.Create;
  try
    ATable.SaveToStream(Stream, True);
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
  end;
end;

/// <summary>Rows in the store, open or not.</summary>
function RowsOf(ATable: TMemoryDataSet): Integer;
begin
  if VarIsNull(ATable.Data) then
    Exit(0);

  ATable.Open;
  Result := ATable.RecordCount;
end;

{$REGION 'TSalesTestCase'}

procedure TSalesTestCase.SetUp;
begin
  FSales := TMemoryDataSet.Create(nil);
  FSales.AddField('Id', ftInteger);
  FSales.AddField('Dept', ftWideString, 20);
  FSales.AddField('Price', ftCurrency);
  FSales.AddField('Qty', ftInteger);
  FSales.AddField('Rate', ftFloat);
  FSales.AggregatesActive := True;
  FSales.Open;
end;

procedure TSalesTestCase.TearDown;
begin
  FreeAndNil(FSales);
end;

procedure TSalesTestCase.Sell(AId: Integer; const ADept: string; const APrice, AQty: Variant);
begin
  FSales.AppendRow([AId, ADept, APrice, AQty, Null]);
end;

procedure TSalesTestCase.FillSales;
begin
  var Money: Currency := 10.10;
  Sell(1, 'A', Money, 2);
  Money := 5;
  Sell(2, 'B', Money, 3);
  Money := 1.05;
  Sell(3, 'A', Money, 10);
  Sell(4, 'B', Null, 7);
  FSales.IndexFieldNames := 'Dept;Id';
  FSales.First;
end;

function TSalesTestCase.Total(const AExpression: string; ALevel: Integer): TAggregate;
begin
  Result := FSales.Aggregates.Add as TAggregate;
  Result.AggregateName := 'T' + FSales.Aggregates.Count.ToString;
  Result.Expression := AExpression;
  Result.GroupingLevel := ALevel;
  Result.Active := True;
end;

procedure TSalesTestCase.CheckMoney(const AExpected: string; const AValue: Variant; const AMsg: string);
begin
  Chk.IsFalse(VarIsNull(AValue) or VarIsEmpty(AValue), AMsg + ' no value');
  Chk.AreEqual(AExpected, CurrToStr(Currency(AValue)), AMsg);
end;

{$ENDREGION}

{$REGION 'TAggregateExpressionTests'}

procedure TAggregateExpressionTests.SeeUpdate(Agg: TAggregate);
begin
  Inc(FUpdates);
end;

procedure TAggregateExpressionTests.SeeDear(DataSet: TDataSet; var Accept: Boolean);
begin
  Accept := DataSet.FieldByName('Price').AsCurrency >= 5;
end;

procedure TAggregateExpressionTests.Sum_OfAProduct;
begin
  FillSales;
  CheckMoney('45.7', Total('SUM(Price * Qty)').Value);   // 20.20 + 15 + 10.50
end;

procedure TAggregateExpressionTests.Totals_InArithmetic;
begin
  FillSales;
  CheckMoney('38.15', Total('SUM(Price) + SUM(Qty)').Value);   // 16.15 + 22
  CheckMoney('32.3', Total('SUM(Price) * 2').Value);
end;

procedure TAggregateExpressionTests.Null_IsLeftOut;
begin
  FillSales;
  CheckMoney('16.15', Total('SUM(Price)').Value);
  Chk.AreEqual(3, Integer(Total('COUNT(Price)').Value));
end;

procedure TAggregateExpressionTests.Nothing_IsNull;
begin
  Chk.IsTrue(VarIsNull(Total('SUM(Price)').Value), 'no rows');
  Sell(1, 'A', Null, 1);
  Chk.IsTrue(VarIsNull(FSales.Aggregates[0].Value), 'only null');
end;

procedure TAggregateExpressionTests.Count_Forms;
begin
  FillSales;
  Chk.AreEqual(4, Integer(Total('COUNT(*)').Value));
  Chk.AreEqual(4, Integer(Total('Count(Id)').Value));
end;

procedure TAggregateExpressionTests.MinMaxAvg;
begin
  FillSales;
  CheckMoney('1.05', Total('MIN(Price)').Value);
  CheckMoney('10.1', Total('MAX(Price)').Value);
  Chk.AreEqual(5.5, Double(Total('AVG(Qty)').Value), 0.0000001);
  Chk.AreEqual('B', string(Total('MAX(Dept)').Value));
end;

procedure TAggregateExpressionTests.Money_IsExact;
begin
  var Sum := Total('SUM(Price)');
  var Money: Currency := 0.1;
  FSales.BeginAppendBatch;
  for var I := 1 to 10000 do
    Sell(I, 'A', Money, 1);
  FSales.EndAppendBatch;
  CheckMoney('1000', Sum.Value);

  Money := 922337203685476;
  Sell(10001, 'A', Money, 1);
  FSales.Last;
  FSales.Delete;
  CheckMoney('1000', Sum.Value, 'a large amount came and went');
end;

procedure TAggregateExpressionTests.LargeSum_DoesNotWrap;
begin
  FSales.Close;
  FSales.AddField('Big', ftLargeint);
  FSales.Open;
  for var I := 1 to 3 do
    FSales.AppendRow([I, 'A', Null, Null, Null, High(Int64)]);
  Chk.AreEqual('27670116110564327421', VarToStr(Total('SUM(Big)').Value));
end;

procedure TAggregateExpressionTests.Group_OfTheRowShown;
begin
  FillSales;
  var Sum := Total('SUM(Price * Qty)', 1);
  CheckMoney('30.7', Sum.Value, 'A');
  FSales.Last;
  CheckMoney('15', Sum.Value, 'B');
end;

procedure TAggregateExpressionTests.Group_NeedsItsIndex;
begin
  FillSales;
  FSales.AddIndex('ByDept', 'Dept', [], '', '', 1);
  var Sum := Total('SUM(Qty)', 1);
  Sum.IndexName := 'ByDept';
  Chk.IsTrue(VarIsNull(Sum.Value), 'another order');
  Chk.IsFalse(Sum.InUse);

  FSales.IndexName := 'ByDept';
  FSales.First;
  Chk.IsTrue(Sum.InUse);
  Chk.AreEqual(12, Integer(Sum.Value));
end;

procedure TAggregateExpressionTests.Group_WhileInserting;
begin
  FillSales;
  var Sum := Total('SUM(Qty)', 1);
  FSales.Append;
  Chk.IsTrue(VarIsNull(Sum.Value), 'the new row is in no group yet');
  FSales.Cancel;
end;

procedure TAggregateExpressionTests.Edit_Insert_Delete;
begin
  FillSales;
  var Sum := Total('SUM(Price * Qty)');
  CheckMoney('45.7', Sum.Value);

  FSales.Edit;
  FSales['Qty'] := 3;
  CheckMoney('45.7', Sum.Value, 'before Post');
  FSales.Post;
  CheckMoney('55.8', Sum.Value, 'after Post');

  FSales.Append;
  FSales['Id'] := 9;
  FSales['Dept'] := 'C';
  FSales['Price'] := 100;
  FSales['Qty'] := 1;
  FSales.Post;
  CheckMoney('155.8', Sum.Value, 'inserted');

  FSales.Delete;
  CheckMoney('55.8', Sum.Value, 'deleted');
end;

procedure TAggregateExpressionTests.Edit_MovesToAnotherGroup;
begin
  FillSales;
  var Sum := Total('SUM(Qty)', 1);
  Chk.AreEqual(12, Integer(Sum.Value));
  Chk.IsTrue(FSales.Locate('Id', 3, []));
  FSales.Edit;
  FSales['Dept'] := 'B';
  FSales.Post;
  Chk.AreEqual(20, Integer(Sum.Value), 'B');
  FSales.First;
  Chk.AreEqual(2, Integer(Sum.Value), 'A');
end;

procedure TAggregateExpressionTests.Edit_TakesTheMaximumAway;
begin
  FillSales;
  var Most := Total('MAX(Qty)');
  Chk.AreEqual(10, Integer(Most.Value));
  Chk.IsTrue(FSales.Locate('Id', 3, []));
  FSales.Edit;
  FSales['Qty'] := 1;
  FSales.Post;
  Chk.AreEqual(7, Integer(Most.Value));
end;

procedure TAggregateExpressionTests.Filter_And_Range;
begin
  FillSales;
  var Sum := Total('SUM(Qty)');
  FSales.Filter := 'Qty > 5';
  FSales.Filtered := True;
  Chk.AreEqual(17, Integer(Sum.Value), 'filter');

  // an edit that leaves the filter leaves the sum
  FSales.Edit;
  FSales['Qty'] := 1;
  FSales.Post;
  Chk.AreEqual(7, Integer(Sum.Value), 'edited out of the filter');

  FSales.Filtered := False;
  Chk.AreEqual(13, Integer(Sum.Value), 'all');
  FSales.Filter := '';
  FSales.OnFilterRecord := SeeDear;
  FSales.Filtered := True;
  Chk.AreEqual(5, Integer(Sum.Value), 'event');
  FSales.Filtered := False;

  FSales.SetRange(['B'], ['B']);
  Chk.AreEqual(10, Integer(Sum.Value), 'range');
  FSales.CancelRange;
  Chk.AreEqual(13, Integer(Sum.Value), 'range cancelled');
end;

procedure TAggregateExpressionTests.Cancel_And_Undo;
begin
  FillSales;
  FSales.MergeChangeLog;
  var Sum := Total('SUM(Qty)');
  FSales.Edit;
  FSales['Qty'] := 100;
  FSales.Cancel;
  Chk.AreEqual(22, Integer(Sum.Value), 'cancelled');

  FSales.Delete;
  Chk.AreEqual(20, Integer(Sum.Value), 'deleted');
  Chk.IsTrue(FSales.UndoLastChange(True));
  Chk.AreEqual(22, Integer(Sum.Value), 'undone');

  FSales.Delete;
  FSales.CancelUpdates;
  Chk.AreEqual(22, Integer(Sum.Value), 'all cancelled');
end;

procedure TAggregateExpressionTests.Detail_FollowsTheMaster;
begin
  FillSales;
  var Master := TMemoryDataSet.Create(nil);
  var Link := TDataSource.Create(nil);
  try
    Master.AddField('Code', ftWideString, 20);
    Master.Open;
    Master.AppendRow(['A']);
    Master.AppendRow(['B']);
    Master.First;
    Link.DataSet := Master;

    var Sum := Total('SUM(Qty)');
    FSales.IndexFieldNames := 'Dept;Id';
    FSales.MasterSource := Link;
    FSales.MasterFields := 'Code';   // no DetailFields: the fields of the order, as in Delphi
    Chk.AreEqual(12, Integer(Sum.Value), 'A');
    Master.Next;
    Chk.AreEqual(10, Integer(Sum.Value), 'B');
  finally
    FSales.MasterSource := nil;
    Link.Free;
    Master.Free;
  end;
end;

procedure TAggregateExpressionTests.Expression_WithAMistake;
begin
  FillSales;
  Chk.WillRaise(
    procedure
    begin
      var Seen := Total('SUM(Nothing)').Value;
    end, EDatabaseError);
end;

procedure TAggregateExpressionTests.Expression_FieldOutsideATotal;
begin
  FillSales;
  Chk.WillRaise(
    procedure
    begin
      var Seen := Total('SUM(Qty) + Price').Value;
    end, EDatabaseError);
end;

procedure TAggregateExpressionTests.Inactive_IsNull;
begin
  FillSales;
  var Sum := Total('SUM(Qty)');
  Sum.Active := False;
  Chk.IsTrue(VarIsNull(Sum.Value));
  Sum.Active := True;
  Chk.AreEqual(22, Integer(Sum.Value));
  FSales.AggregatesActive := False;
  Chk.IsTrue(VarIsNull(Sum.Value), 'AggregatesActive');
end;

procedure TAggregateExpressionTests.Find_IndexOf;
begin
  Total('SUM(Qty)').AggregateName := 'Pieces';
  Chk.IsNotNull(FSales.Aggregates.Find('pieces'));
  Chk.AreEqual(0, FSales.Aggregates.IndexOf('PIECES'));
  Chk.IsNull(FSales.Aggregates.Find('none'));
  Chk.AreEqual(-1, FSales.Aggregates.IndexOf('none'));
end;

procedure TAggregateExpressionTests.OnUpdate_IsCalled;
begin
  FillSales;
  Total('SUM(Qty)').OnUpdate := SeeUpdate;
  FUpdates := 0;
  FSales.Edit;
  FSales['Qty'] := 3;
  FSales.Post;
  Chk.IsTrue(FUpdates > 0);
end;

procedure TAggregateExpressionTests.OneRow_DoesNotCountAll;
const
  CRows = 100000;
  CEdits = 1000;
begin
  FSales.BeginAppendBatch;
  for var I := 1 to CRows do
    Sell(I, 'D' + (I mod 100).ToString, I, 2);
  FSales.EndAppendBatch;
  FSales.IndexFieldNames := 'Dept';
  var Whole := Total('SUM(Price * Qty)');
  var Group := Total('SUM(Price * Qty)', 1);
  CheckMoney('10000100000', Whole.Value);

  // counting 100,000 rows takes tens of milliseconds: a thousand times that would be minutes
  FSales.First;
  var Watch := TStopwatch.StartNew;
  for var I := 1 to CEdits do
  begin
    FSales.Edit;
    FSales['Price'] := FSales.FieldByName('Price').AsCurrency + 1;
    FSales.Post;
    CheckMoney(CurrToStr(10000100000 + 2 * I), Whole.Value);
    var Seen := Group.Value;
  end;

  Chk.IsTrue(Watch.ElapsedMilliseconds < 5000, Watch.ElapsedMilliseconds.ToString + ' ms');
end;

{$ENDREGION}

{$REGION 'TAggregateFieldTests'}

function TAggregateFieldTests.AddField(const AName, AExpression: string; ALevel: Integer; const AIndexName: string): TAggregateField;
begin
  Result := TAggregateField.Create(FSales);
  Result.FieldName := AName;
  Result.Expression := AExpression;
  Result.GroupingLevel := ALevel;
  Result.IndexName := AIndexName;
  Result.Active := True;
  Result.DataSet := FSales;
  FTotal := Result;
end;

procedure TAggregateFieldTests.Value_And_Text;
begin
  FillSales;
  AddField('Sales', 'SUM(Price * Qty)');
  FTotal.DisplayFormat := '#,##0.00';
  CheckMoney('45.7', FTotal.Value);
  Chk.AreEqual('45.70', FTotal.DisplayText);
  Chk.AreEqual(45.7, FTotal.AsFloat, 0.0000001);
end;

procedure TAggregateFieldTests.Text_OfADouble;
begin
  FillSales;
  { 50.894999999999996 is 50.895 with fifteen digits: a TBCD of it would be shown as 50.90 }
  AddField('Sales', 'MAX(Rate)');
  FTotal.DisplayFormat := '0.00';
  for var Value in [1.005, 50.894999999999996, -2.675] do
  begin
    FSales.First;
    while not FSales.Eof do
    begin
      FSales.Edit;
      FSales.FieldByName('Rate').AsFloat := Value;
      FSales.Post;
      FSales.Next;
    end;
    TFloatField(FSales.FieldByName('Rate')).DisplayFormat := '0.00';
    Chk.AreEqual(FSales.FieldByName('Rate').DisplayText, FTotal.DisplayText);
  end;
  Chk.AreEqual('-2.68', FTotal.DisplayText);
end;

procedure TAggregateFieldTests.FormatBcd_Forms;
begin
  // the format was read as bytes: '#,##0.00' showed 46 for 45.7, in a TFMTBCDField too
  Chk.AreEqual('45.70', FormatBCD('#,##0.00', StrToBcd('45.7')));
  Chk.AreEqual('1,234,568', FormatBCD('#,##0', StrToBcd('1234567.8')));
  Chk.AreEqual('-1,234.50', FormatBCD('#,##0.00', StrToBcd('-1234.5')));
  Chk.AreEqual('1,235원', FormatBCD('#,##0원', StrToBcd('1234.5')));
end;

procedure TAggregateFieldTests.IsNotAmongTheFields;
begin
  var Count := FSales.FieldCount;
  AddField('Sales', 'SUM(Price)');
  Chk.AreEqual(Count, FSales.FieldCount);
  Chk.AreEqual(1, FSales.AggFields.Count);
  Chk.IsTrue(FTotal.FieldKind = fkAggregate);
end;

procedure TAggregateFieldTests.FieldByName_FindsIt;
begin
  FillSales;
  AddField('Sales', 'SUM(Qty)');
  Chk.IsTrue(FSales.FieldByName('Sales') = FTotal);
  Chk.AreEqual(22, FSales.FieldByName('Sales').AsInteger);
end;

procedure TAggregateFieldTests.Group;
begin
  FillSales;
  FSales.AddIndex('ByDept', 'Dept', [], '', '', 1);
  FSales.IndexName := 'ByDept';
  AddField('InDept', 'SUM(Qty)', 1, 'ByDept');
  FSales.First;
  Chk.AreEqual(12, FTotal.AsInteger);
  FSales.Last;
  Chk.AreEqual(10, FTotal.AsInteger);
  FSales.IndexName := '';
  Chk.IsTrue(FTotal.IsNull, 'another order');
end;

procedure TAggregateFieldTests.FollowsEdits;
begin
  FillSales;
  AddField('Sales', 'SUM(Qty)');
  Chk.AreEqual(22, FTotal.AsInteger);
  FSales.Edit;
  FSales['Qty'] := 12;
  FSales.Post;
  Chk.AreEqual(32, FTotal.AsInteger);
  FTotal.Expression := 'COUNT(*)';
  Chk.AreEqual(4, FTotal.AsInteger, 'another expression');
end;

procedure TAggregateFieldTests.Switch_Off;
begin
  FillSales;
  AddField('Sales', 'SUM(Qty)');
  FTotal.Active := False;
  Chk.IsTrue(FTotal.IsNull);
end;

procedure TAggregateFieldTests.Field_IsFreedFirst;
begin
  FillSales;
  AddField('Sales', 'SUM(Qty)');
  Chk.AreEqual(22, FTotal.AsInteger);
  FreeAndNil(FTotal);
  Chk.AreEqual(0, FSales.AggFields.Count);
  FSales.Delete;
  Chk.AreEqual(3, FSales.RecordCount);
end;

procedure TAggregateFieldTests.ActiveAggs_OfALevel;
begin
  FillSales;
  Total('SUM(Qty)');
  Total('MAX(Qty)', 1);
  Total('MIN(Qty)', 1);
  Chk.AreEqual(1, FSales.ActiveAggs[0].Count);
  Chk.AreEqual(2, FSales.ActiveAggs[1].Count);
end;

{$ENDREGION}

{$REGION 'TRowStatusTests'}

procedure TRowStatusTests.SeeValues(DataSet: TDataSet);
begin
  FSeen := VarToStr(DataSet.FieldByName('Qty').OldValue) + '>' + VarToStr(DataSet.FieldByName('Qty').NewValue);
end;

procedure TRowStatusTests.UpdateStatus_OfEachRow;
begin
  FillSales;
  FSales.MergeChangeLog;
  Chk.IsTrue(FSales.UpdateStatus = usUnmodified);
  FSales.Edit;
  FSales['Qty'] := 5;
  FSales.Post;
  Chk.IsTrue(FSales.UpdateStatus = usModified);
  FSales.Append;
  Chk.IsTrue(FSales.UpdateStatus = usInserted, 'while typing');
  FSales['Id'] := 9;
  FSales.Post;
  Chk.IsTrue(FSales.UpdateStatus = usInserted);
end;

procedure TRowStatusTests.OldValue_BeforeAndAfterPost;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 5;
  Chk.AreEqual(2, Integer(FSales.FieldByName('Qty').OldValue), 'typing');
  FSales.Post;
  Chk.AreEqual(2, Integer(FSales.FieldByName('Qty').OldValue), 'posted');
  FSales.Edit;
  FSales['Qty'] := 6;
  FSales.Post;
  Chk.AreEqual(2, Integer(FSales.FieldByName('Qty').OldValue), 'the value the server knows');
  Chk.AreEqual('A', string(FSales.FieldByName('Dept').OldValue));
  FSales.MergeChangeLog;
  Chk.AreEqual(6, Integer(FSales.FieldByName('Qty').OldValue), 'merged');
end;

procedure TRowStatusTests.OldValue_OfNewRow;
begin
  FillSales;
  FSales.Append;
  FSales['Qty'] := 5;
  Chk.IsTrue(VarIsNull(FSales.FieldByName('Qty').OldValue), 'typing');
  FSales.Post;
  Chk.IsTrue(VarIsNull(FSales.FieldByName('Qty').OldValue), 'posted');
end;

procedure TRowStatusTests.OldValue_InBeforePost;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.BeforePost := SeeValues;
  FSales.Edit;
  FSales['Qty'] := 5;
  FSales.Post;
  Chk.AreEqual('2>5', FSeen);
end;

procedure TRowStatusTests.NewValue_CurValue;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 5;
  Chk.AreEqual(5, Integer(FSales.FieldByName('Qty').NewValue));
  Chk.AreEqual(2, Integer(FSales.FieldByName('Qty').CurValue));
  FSales.FieldByName('Qty').NewValue := 8;
  Chk.AreEqual(8, FSales.FieldByName('Qty').AsInteger);
  FSales.Cancel;
end;

procedure TRowStatusTests.RevertRecord_Restores;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 5;
  FSales.Post;
  FSales.RevertRecord;
  Chk.AreEqual(2, FSales.FieldByName('Qty').AsInteger);
  Chk.IsTrue(FSales.UpdateStatus = usUnmodified);
end;

procedure TRowStatusTests.UndoLastChange_SaysWhether;
begin
  FillSales;
  FSales.MergeChangeLog;
  Chk.IsFalse(FSales.UndoLastChange(True));
  FSales.Delete;
  Chk.IsTrue(FSales.UndoLastChange(True));
  Chk.AreEqual(4, FSales.RecordCount);
end;

procedure TRowStatusTests.StatusFilter_Deleted;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Delete;
  FSales.StatusFilter := [usDeleted];
  Chk.AreEqual(1, FSales.RecordCount);
  Chk.AreEqual(1, FSales.FieldByName('Id').AsInteger);
  Chk.IsTrue(FSales.UpdateStatus = usDeleted);
end;

{$ENDREGION}

{$REGION 'TPacketTests'}

procedure TPacketTests.SetUp;
begin
  inherited;
  FOther := TMemoryDataSet.Create(nil);
end;

procedure TPacketTests.TearDown;
begin
  FreeAndNil(FOther);
  inherited;
end;

procedure TPacketTests.Data_Copies;
begin
  FillSales;
  FOther.Data := FSales.Data;
  Chk.IsTrue(FOther.Active);
  Chk.AreEqual(4, FOther.RecordCount);
  FOther.Delete;
  Chk.AreEqual(4, FSales.RecordCount, 'a copy');
end;

procedure TPacketTests.Data_KeepsTheChanges;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 5;
  FSales.Post;
  FSales.Last;
  FSales.Delete;
  FOther.Data := FSales.Data;
  Chk.AreEqual(2, FOther.ChangeCount);
  FOther.CancelUpdates;
  Chk.AreEqual(4, FOther.RecordCount);
  Chk.IsTrue(FOther.Locate('Id', 1, []));
  Chk.AreEqual(2, FOther.FieldByName('Qty').AsInteger);
end;

procedure TPacketTests.Data_OfNothing_IsNull;
begin
  Chk.IsTrue(VarIsNull(FOther.Data));
end;

procedure TPacketTests.Data_Null_Empties;
begin
  FillSales;
  FSales.Data := Null;
  Chk.IsFalse(FSales.Active);
  FSales.Open;
  Chk.AreEqual(0, FSales.RecordCount);
end;

procedure TPacketTests.Data_KeepsTheIndex;
begin
  FillSales;
  var Packet: OleVariant := FSales.Data;
  FSales.AddIndex('ByQty', 'Qty', [ixDescending]);
  FSales.IndexName := 'ByQty';
  FSales.Data := Packet;
  Chk.AreEqual('ByQty', FSales.IndexName);
  Chk.AreEqual(3, FSales.FieldByName('Id').AsInteger);
  FSales.IndexFieldNames := 'Qty';
  FSales.Data := Packet;
  Chk.AreEqual(1, FSales.FieldByName('Id').AsInteger);
end;

procedure TPacketTests.Data_SomethingElse;
begin
  Chk.WillRaise(
    procedure
    begin
      FOther.Data := 'text';
    end, EDatabaseError);
end;

procedure TPacketTests.Data_CutShort;
begin
  FillSales;
  var Whole := PacketOf(FSales);
  var Lengths: TArray<Integer> := [0, 3, 10, 20, 40, Length(Whole) div 2, Length(Whole) - 1];
  for var Kept in Lengths do
  begin
    var Raised := False;
    var Stream := TBytesStream.Create(Copy(Whole, 0, Kept));
    try
      try
        FOther.LoadFromStream(Stream);
      except
        on Exception do
          Raised := True;
      end;
    finally
      Stream.Free;
    end;

    Chk.IsTrue(Raised, Kept.ToString);
    Chk.AreEqual(0, RowsOf(FOther), Kept.ToString + ' leaves no rows');
  end;
end;

procedure TPacketTests.Data_WrongSizes;
begin
  // every byte made large in turn: an error or a table, never a hang or gigabytes
  FillSales;
  var Whole := PacketOf(FSales);
  for var I := 4 to High(Whole) do
  begin
    var Bad := Copy(Whole);
    Bad[I] := $7F;
    var Stream := TBytesStream.Create(Bad);
    try
      try
        FOther.LoadFromStream(Stream);
        Chk.IsTrue(RowsOf(FOther) <= 8, I.ToString);
      except
        on EOutOfMemory do
          raise;
        on EAccessViolation do
          raise;
        on EAssertionFailedError do
          raise;
        on Exception do
          ;
      end;
    finally
      Stream.Free;
    end;
  end;
end;

procedure TPacketTests.Delta_NothingChanged;
begin
  FillSales;
  FSales.MergeChangeLog;
  Chk.IsTrue(VarIsNull(FSales.Delta));
end;

procedure TPacketTests.Delta_Modified_IsTwoRows;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 5;
  FSales.Post;
  FOther.Data := FSales.Delta;
  Chk.AreEqual(2, FOther.RecordCount);
  Chk.IsTrue(FOther.UpdateStatus = usUnmodified);
  Chk.AreEqual(2, FOther.FieldByName('Qty').AsInteger);
  FOther.Next;
  Chk.IsTrue(FOther.UpdateStatus = usModified);
  Chk.AreEqual(5, FOther.FieldByName('Qty').AsInteger);
  Chk.AreEqual(2, Integer(FOther.FieldByName('Qty').OldValue));
end;

procedure TPacketTests.Delta_InsertedAndDeleted;
begin
  FillSales;
  FSales.MergeChangeLog;
  FSales.Edit;
  FSales['Qty'] := 77;
  FSales.Post;
  FSales.Delete;
  FSales.AppendRecord([9, 'C', 1, 1, Null]);
  FOther.Data := FSales.Delta;
  Chk.AreEqual(2, FOther.RecordCount);
  Chk.IsTrue(FOther.UpdateStatus = usDeleted);
  Chk.AreEqual(2, FOther.FieldByName('Qty').AsInteger, 'the row as the server knows it');
  FOther.Next;
  Chk.IsTrue(FOther.UpdateStatus = usInserted);
  Chk.AreEqual(9, FOther.FieldByName('Id').AsInteger);
end;

procedure TPacketTests.AppendData_ByName;
begin
  FillSales;
  FOther.AddField('Qty', ftInteger);
  FOther.AddField('Id', ftInteger);
  FOther.Open;
  FOther.AppendRecord([1, 100]);
  FOther.MergeChangeLog;
  FOther.AppendData(FSales.Data, True);
  Chk.AreEqual(5, FOther.RecordCount);
  FOther.Last;
  Chk.AreEqual(4, FOther.FieldByName('Id').AsInteger);
  Chk.AreEqual(7, FOther.FieldByName('Qty').AsInteger);
  Chk.AreEqual(0, FOther.ChangeCount);
end;

{$ENDREGION}

{$REGION 'TCursorTests'}

procedure TCursorTests.SetUp;
begin
  inherited;
  FOther := TMemoryDataSet.Create(nil);
  FillSales;
end;

procedure TCursorTests.TearDown;
begin
  FreeAndNil(FOther);
  inherited;
end;

procedure TCursorTests.Clone_SeesTheSameRows;
begin
  FOther.CloneCursor(FSales, False);
  Chk.IsTrue(FOther.CloneSource = FSales);
  FOther.Edit;
  FOther['Qty'] := 55;
  FOther.Post;
  Chk.AreEqual(55, FSales.FieldByName('Qty').AsInteger);
  FSales.Last;
  FSales.Delete;
  Chk.AreEqual(3, FOther.RecordCount);
  Chk.AreEqual(1, FOther.FieldByName('Id').AsInteger, 'its own place');
end;

procedure TCursorTests.Clone_TakesTheSettings;
begin
  FSales.Filter := 'Qty > 5';
  FSales.Filtered := True;
  FOther.CloneCursor(FSales, False);
  Chk.AreEqual('Dept;Id', FOther.IndexFieldNames);
  Chk.AreEqual(2, FOther.RecordCount);
  Chk.AreEqual(3, FOther.FieldByName('Id').AsInteger);
end;

procedure TCursorTests.Clone_Reset;
begin
  FSales.Filter := 'Qty > 5';
  FSales.Filtered := True;
  FOther.CloneCursor(FSales, True);
  Chk.AreEqual('', FOther.IndexFieldNames);
  Chk.IsFalse(FOther.Filtered);
  Chk.AreEqual(4, FOther.RecordCount);
end;

procedure TCursorTests.Clone_KeepSettings;
begin
  FOther.IndexFieldNames := 'Qty';
  FOther.Filter := 'Qty < 5';
  FOther.Filtered := True;
  FOther.CloneCursor(FSales, False, True);
  Chk.AreEqual('Qty', FOther.IndexFieldNames);
  Chk.AreEqual(2, FOther.RecordCount);
  Chk.AreEqual(1, FOther.FieldByName('Id').AsInteger);
end;

procedure TCursorTests.Clone_OfAClone;
begin
  FOther.CloneCursor(FSales, True);
  var Third := TMemoryDataSet.Create(nil);
  try
    Third.CloneCursor(FOther, True);
    FreeAndNil(FOther);
    Chk.AreEqual(4, Third.RecordCount);
    Chk.IsTrue(Third.CloneSource = FSales);
  finally
    Third.Free;
  end;
end;

procedure TCursorTests.Clone_Again;
begin
  FOther.CloneCursor(FSales, True);
  FOther.CloneCursor(FSales, False);
  Chk.AreEqual(4, FOther.RecordCount);
  FSales.Delete;
  Chk.AreEqual(3, FOther.RecordCount);
end;

procedure TCursorTests.Clone_OfItself;
begin
  Chk.WillRaise(
    procedure
    begin
      FSales.CloneCursor(FSales, True);
    end, EDatabaseError);
  Chk.AreEqual(4, FSales.RecordCount);
end;

procedure TCursorTests.Clone_FollowsCancelUpdates;
begin
  FSales.MergeChangeLog;
  FOther.CloneCursor(FSales, True);
  FSales.Append;
  FSales['Id'] := 9;
  FSales.Post;
  Chk.AreEqual(5, FOther.RecordCount);
  FOther.Last;
  FSales.CancelUpdates;
  Chk.AreEqual(4, FOther.RecordCount);
  FOther.Last;
  Chk.AreEqual(4, FOther.FieldByName('Id').AsInteger);
end;

procedure TCursorTests.Clone_Data_IsACopy;
begin
  FOther.CloneCursor(FSales, True);
  var Third := TMemoryDataSet.Create(nil);
  try
    Third.Data := FOther.Data;
    FSales.Delete;
    Chk.AreEqual(4, Third.RecordCount);
  finally
    Third.Free;
  end;
end;

procedure TCursorTests.GotoCurrent_SameRow;
begin
  FOther.CloneCursor(FSales, True);
  Chk.IsTrue(FSales.Locate('Id', 3, []));
  FOther.GotoCurrent(FSales);
  Chk.AreEqual(3, FOther.FieldByName('Id').AsInteger);
end;

procedure TCursorTests.GotoCurrent_HiddenRow;
begin
  FOther.CloneCursor(FSales, True);
  FOther.Filter := 'Id = 1';
  FOther.Filtered := True;
  Chk.IsTrue(FSales.Locate('Id', 3, []));
  Chk.WillRaise(
    procedure
    begin
      FOther.GotoCurrent(FSales);
    end, EDatabaseError);
end;

{$ENDREGION}

{$REGION 'TIndexRangeTests'}

procedure TIndexRangeTests.Range_BySetKeyState;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.SetRangeStart;
  FSales['Id'] := 2;
  FSales.SetRangeEnd;
  FSales['Id'] := 3;
  FSales.ApplyRange;
  Chk.IsTrue(FSales.State = dsBrowse);
  Chk.AreEqual(2, FSales.RecordCount);
  Chk.AreEqual(2, FSales.FieldByName('Id').AsInteger);
end;

procedure TIndexRangeTests.Range_EditOneSide;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.SetRange([2], [3]);
  FSales.EditRangeEnd;
  Chk.AreEqual(3, FSales.FieldByName('Id').AsInteger, 'starts from the end it has');
  FSales['Id'] := 4;
  FSales.ApplyRange;
  Chk.AreEqual(3, FSales.RecordCount);
  FSales.EditRangeStart;
  FSales['Id'] := 4;
  FSales.ApplyRange;
  Chk.AreEqual(1, FSales.RecordCount);
end;

procedure TIndexRangeTests.Range_Exclusive;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.SetRangeStart;
  FSales.KeyExclusive := True;
  FSales['Id'] := 1;
  FSales.SetRangeEnd;
  FSales.KeyExclusive := True;
  FSales['Id'] := 4;
  FSales.ApplyRange;
  Chk.AreEqual(2, FSales.RecordCount);
  Chk.AreEqual(2, FSales.FieldByName('Id').AsInteger);
end;

procedure TIndexRangeTests.Range_CancelledEdit;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.SetRange([2], [3]);
  FSales.EditRangeStart;
  FSales['Id'] := 3;
  FSales.Cancel;
  FSales.ApplyRange;
  Chk.AreEqual(2, FSales.RecordCount);
end;

procedure TIndexRangeTests.Range_ArrayThenEdit;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.EditRangeStart([2]);
  Chk.AreEqual(3, FSales.RecordCount);
  FSales.EditRangeEnd([2]);
  Chk.AreEqual(1, FSales.RecordCount);
end;

procedure TIndexRangeTests.Range_WhileTyping;
begin
  FillSales;
  FSales.IndexFieldNames := 'Id';
  FSales.SetRangeStart;
  FSales['Id'] := 3;
  FSales.SetRange([1], [2]);
  Chk.IsTrue(FSales.State = dsBrowse);
  Chk.AreEqual(2, FSales.RecordCount);
end;

procedure TIndexRangeTests.ApplyRange_WithNothing;
begin
  FillSales;
  FSales.ApplyRange;
  Chk.IsFalse(FSales.Ranged);
  Chk.AreEqual(4, FSales.RecordCount);
end;

procedure TIndexRangeTests.Ranged_Flag;
begin
  FillSales;
  FSales.SetRange(['A'], ['A']);
  Chk.IsTrue(FSales.Ranged);
  FSales.CancelRange;
  Chk.IsFalse(FSales.Ranged);
end;

procedure TIndexRangeTests.IndexNames_And_Fields;
begin
  FillSales;
  FSales.AddIndex('One', 'Dept;Qty', []);
  FSales.AddIndex('Two', 'Id', []);
  var Names := TStringList.Create;
  try
    FSales.GetIndexNames(Names);
    Chk.AreEqual('One,Two', Names.CommaText);
  finally
    Names.Free;
  end;

  FSales.IndexName := 'One';
  Chk.AreEqual(2, FSales.IndexFieldCount);
  Chk.AreEqual('Qty', FSales.IndexFields[1].FieldName);
  Chk.WillRaise(
    procedure
    begin
      var Seen := FSales.IndexFields[2];
    end, EDatabaseError);
end;

procedure TIndexRangeTests.GroupingLevel_OfTheIndex;
begin
  FillSales;
  FSales.AddIndex('One', 'Dept;Qty', [], '', '', 1);
  FSales.IndexName := 'One';
  Chk.AreEqual(1, FSales.GroupingLevel);
  FSales.IndexFieldNames := 'Dept;Qty';
  Chk.AreEqual(2, FSales.GroupingLevel);
end;

procedure TIndexRangeTests.GroupState_Places;
begin
  FillSales;
  Sell(5, 'A', Null, 1);
  Sell(6, 'C', Null, 1);
  FSales.First;
  Chk.IsTrue(FSales.GetGroupState(1) = [gbFirst], 'A first');
  Chk.IsTrue(FSales.GetGroupState(2) = [gbFirst, gbLast], 'a group of one');
  Chk.IsTrue(FSales.GetGroupState(0) = [gbFirst], 'all rows');
  FSales.Next;
  Chk.IsTrue(FSales.GetGroupState(1) = [gbMiddle], 'A middle');
  FSales.Next;
  Chk.IsTrue(FSales.GetGroupState(1) = [gbLast], 'A last');
  FSales.Last;
  Chk.IsTrue(FSales.GetGroupState(1) = [gbFirst, gbLast], 'C');
end;

procedure TIndexRangeTests.GroupState_WrongLevel;
begin
  FillSales;
  Chk.WillRaise(
    procedure
    begin
      FSales.GetGroupState(3);
    end, EDatabaseError);
end;

{$ENDREGION}

{$REGION 'TCreateTests'}

procedure TCreateTests.SetUp;
begin
  FTable := TMemoryDataSet.Create(nil);
end;

procedure TCreateTests.TearDown;
begin
  FreeAndNil(FTable);
end;

function TCreateTests.AddField(AClass: TFieldClass; const AName: string; ASize: Integer): TField;
begin
  Result := AClass.Create(FTable);
  Result.FieldName := AName;
  if ASize > 0 then
    Result.Size := ASize;
  Result.DataSet := FTable;
end;

procedure TCreateTests.FromFieldDefs;
begin
  FTable.FieldDefs.Add('Id', ftInteger);
  FTable.FieldDefs.Add('Name', ftString, 10);
  FTable.CreateDataSet;
  Chk.IsTrue(FTable.Active);
  FTable.AppendRecord([1, '한글']);
  Chk.AreEqual('한글', FTable.FieldByName('Name').AsString);
end;

procedure TCreateTests.FromFields;
begin
  AddField(TIntegerField, 'Id');
  AddField(TWideStringField, 'Name', 10);
  AddField(TBCDField, 'Amount', 2);
  var Doubled := AddField(TIntegerField, 'Doubled');
  Doubled.FieldKind := fkCalculated;
  FTable.CreateDataSet;
  Chk.AreEqual(4, FTable.FieldCount);
  FTable.Append;
  FTable['Id'] := 1;
  FTable['Name'] := '이름';
  FTable['Amount'] := 1.25;
  FTable.Post;
  Chk.AreEqual('이름', FTable.FieldByName('Name').AsString);
  Chk.AreEqual('1.25', FTable.FieldByName('Amount').AsString);
end;

procedure TCreateTests.FromFields_ByOpen;
begin
  AddField(TIntegerField, 'Id');
  FTable.Open;
  FTable.AppendRecord([7]);
  Chk.AreEqual(7, FTable.FieldByName('Id').AsInteger);
end;

procedure TCreateTests.Twice_IsRefused;
begin
  AddField(TIntegerField, 'Id');
  FTable.CreateDataSet;
  Chk.WillRaise(
    procedure
    begin
      FTable.CreateDataSet;
    end, EDatabaseError);
end;

procedure TCreateTests.EmptyDataSet_KeepsTheFields;
begin
  FTable.FieldDefs.Add('Id', ftInteger);
  FTable.CreateDataSet;
  FTable.AppendRecord([1]);
  FTable.EmptyDataSet;
  Chk.IsTrue(FTable.Active);
  Chk.AreEqual(0, FTable.RecordCount);
  FTable.AppendRecord([2]);
  Chk.AreEqual(1, FTable.RecordCount);
end;

procedure TCreateTests.StringField_KeepsKorean;
begin
  // a form that came from Delphi has TStringField: bytes, while the rows keep wide text
  AddField(TStringField, 'Name', 6);
  FTable.CreateDataSet;
  FTable.AppendRecord(['가나다라마바']);
  FTable.AppendRecord(['abc']);
  FTable.AppendRecord([Null]);
  FTable.First;
  Chk.AreEqual('가나다라마바', FTable.FieldByName('Name').AsString);
  Chk.IsTrue(FTable.Locate('Name', 'abc', []));
  Chk.AreEqual('abc', FTable.FieldByName('Name').AsString);
  FTable.Last;
  Chk.IsTrue(FTable.FieldByName('Name').IsNull);
end;

procedure TCreateTests.MemoField_KeepsKorean;
begin
  AddField(TIntegerField, 'Id');
  AddField(TMemoField, 'Note');
  FTable.CreateDataSet;
  FTable.AppendRecord([1, '긴 글 abc']);
  Chk.AreEqual('긴 글 abc', FTable.FieldByName('Note').AsString);
end;

procedure TCreateTests.EveryNumber_IsEdited;
begin
  var Types: TArray<TFieldType> := [ftSmallint, ftInteger, ftWord, ftLargeint, ftByte, ftShortint, ftLongWord, ftFloat, ftSingle,
    ftCurrency, ftBCD, ftFMTBcd];
  for var I := 0 to High(Types) do
    FTable.FieldDefs.Add('F' + I.ToString, Types[I]);
  FTable.CreateDataSet;
  FTable.Append;
  for var I := 0 to FTable.FieldCount - 1 do
    FTable.Fields[I].AsFloat := 5;
  FTable.Post;
  FTable.Edit;
  for var I := 0 to FTable.FieldCount - 1 do
    FTable.Fields[I].Value := 7;
  FTable.Post;
  for var I := 0 to FTable.FieldCount - 1 do
    Chk.AreEqual('7', FTable.Fields[I].AsString, FTable.Fields[I].ClassName);
end;

{$ENDREGION}

initialization
  RegisterTests([TAggregateExpressionTests, TAggregateFieldTests, TRowStatusTests, TPacketTests, TCursorTests, TIndexRangeTests, TCreateTests]);
end.
