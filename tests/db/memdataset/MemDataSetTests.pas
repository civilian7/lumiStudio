/// <summary>What the memory data set does: editing, order, range, filter, bookmarks, change log, files, master-detail,
/// calculated and lookup fields.</summary>
unit MemDataSetTests;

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
  Data.MemoryDataSet;
{$ENDREGION}

type
  TMemDataSetTestCase = class(TTestCase)
  protected
    FTable: TMemoryDataSet;
    /// <summary>Id, Name, Amount (currency), Big (large integer) — opened, empty.</summary>
    procedure SetUp; override;
    procedure TearDown; override;
    procedure Add(AId: Integer; const AName: string; const AAmount: Currency; ABig: Int64 = 0);
    /// <summary>Four rows as a loaded table: 3 cherry 30, 1 Apple 10, 2 banana 20, 4 (null) 40.</summary>
    procedure Fill;
    /// <summary>The Id values from the first record to the last, "3,1,2,4".</summary>
    function Ids(ATable: TDataSet = nil): string;
  end;

  TMemEditTests = class(TMemDataSetTestCase)
  private
    FSeen: string;
    procedure SeeId(DataSet: TDataSet);
  published
    procedure AfterPost_ReadsTheNewRow;
    procedure AppendRecord_OneLetter;
    procedure AutoInc_DeletedNumberIsNotReused;
    procedure Locate_LargeNumbers;
    procedure Required_IgnoresAutoInc;
    procedure Empty_ReadsNull;
    procedure Edit_Post_Keeps;
    procedure Edit_Cancel_Restores;
    procedure Insert_Cancel_LeavesNothing;
    procedure Append_StaysOnTheNewRow;
    procedure Append_InOrder_StaysOnTheNewRow;
    procedure Insert_Filtered_StaysOnTheNewRow;
    procedure Delete_MovesToTheNextRow;
    procedure Scroll_PostsTheEdit;
    procedure Required_FieldStopsThePost;
    procedure AutoInc_FollowsAGivenValue;
    procedure AutoInc_AfterAFile;
    procedure RecNo_Moves;
    procedure RecNo_IsTheCurrentRecord;
    procedure Locate_FindsAndStaysWhenMissing;
    procedure Locate_NullIsNotEmptyText;
    procedure Lookup_ReturnsValues;
  end;

  TMemOrderTests = class(TMemDataSetTestCase)
  published
    procedure Sort_AscendingAndDescending;
    procedure Sort_NullFirst;
    procedure Sort_CaseInsensitive;
    procedure Sort_EqualKeysKeepTheRowOrder;
    procedure Sort_LargeIntegers;
    procedure Sort_LargeAmounts;
    procedure Sort_MovesAnEditedLargeKey;
    procedure Sort_BadFieldKeepsTheOldOrder;
    procedure View_IsTheSameAsOneMadeAnew;
    procedure IndexName_UsesTheDefinition;
    procedure Range_Keeps;
    procedure Range_PartialKey;
    procedure Range_LargeIntegers;
    procedure Range_MixedNumbers;
    procedure Range_Cancel;
  end;

  TMemFilterTests = class(TMemDataSetTestCase)
  private
    procedure OnlyTens(DataSet: TDataSet; var Accept: Boolean);
    procedure OnlyLargeTotal(DataSet: TDataSet; var Accept: Boolean);
    procedure CalcTotal(DataSet: TDataSet);
    function IdsFor(const AFilter: string): string;
  published
    procedure Filter_Compares;
    procedure Filter_AndOrNot;
    procedure Filter_Like;
    procedure Filter_Null;
    procedure Filter_CaseInsensitive;
    procedure Filter_LargeIntegers;
    procedure Filter_LargeAmounts;
    procedure Filter_MixedNumbers;
    procedure Filter_Date;
    procedure Filter_BadTextRaises;
    procedure Filter_FieldToField;
    procedure Filter_InAndBetween;
    procedure Filter_InLongList;
    procedure Filter_Arithmetic;
    procedure Filter_MinusSign;
    procedure Filter_ExactNumbers;
    procedure Filter_LargeNumbersInExpressions;
    procedure Filter_TextFunctions;
    procedure Filter_DateFunctions;
    procedure Filter_NullInExpressions;
    procedure Filter_NamesLikeKeywords;
    procedure Filter_MeaninglessRaises;
    procedure Filter_Event;
    procedure Filter_EventReadsCalculatedFields;
    procedure Filter_EditedRowLeaves;
  end;

  TMemBookmarkTests = class(TMemDataSetTestCase)
  published
    procedure Bookmark_ReturnsAfterASort;
    procedure Bookmark_NotValidWhenDeleted;
    procedure Bookmark_NotValidWhenFilteredOut;
  end;

  TMemChangeTests = class(TMemDataSetTestCase)
  published
    procedure Status_EveryMove;
    procedure Delta_KnowsEachKind;
    procedure Delta_InsertedAndDeletedIsNothing;
    procedure CancelUpdates_Restores;
    procedure Merge_Commits;
    procedure Undo_StepsBack;
    procedure Undo_AfterAnAppendRow;
    procedure SavePoint_RollsBack;
    procedure Revert_ModifiedRow;
    procedure Revert_InsertedRow;
    procedure Revert_DeletedRow;
    procedure Undo_AfterARevertedInsert;
    procedure StatusFilter_ShowsDeleted;
    procedure MergeWhileEditing_KeepsTheEdit;
    procedure LogOff_RecordsNothing;
  end;

  TMemFileTests = class(TMemDataSetTestCase)
  private
    procedure CheckLoaded(ATable: TMemoryDataSet);
  published
    procedure Binary_RoundTrip;
    procedure Binary_WithDelta;
    procedure Xml_RoundTrip;
    procedure Json_RoundTrip;
    procedure Csv_RoundTrip;
    procedure DataSet_Copy;
    procedure DataSet_AppendMatchesByName;
    procedure Append_KeepsTheChanges;
    procedure Append_AsInserted;
    procedure Append_AsInsertedNeedsALog;
    procedure Save_HiddenRowsToo;
    procedure Save_OnlyWhatIsSeen;
    procedure Save_DetailRowsOfAllMasters;
    procedure Reload_KeepsNoOldOrder;
  end;

  TMemDetailTests = class(TMemDataSetTestCase)
  private
    FDetail: TMemoryDataSet;
    FSource: TDataSource;
    procedure GiveOtherKey(DataSet: TDataSet);
    function DetailNos: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Detail_Follows;
    procedure Detail_NewRowGetsTheMasterKey;
    procedure Detail_OnNewRecordHasTheLastWord;
    procedure Detail_Released;
  end;

  TMemCalcTests = class(TMemDataSetTestCase)
  private
    FNames: TMemoryDataSet;
    procedure CalcDouble(DataSet: TDataSet);
    procedure AddPersistent(AClass: TFieldClass; const AName: string; AKind: TFieldKind; ASize: Integer = 0);
  protected
    procedure TearDown; override;
  published
    procedure Calc_EachRow;
    procedure Calc_WhileEditing;
    procedure Calc_WhileInserting;
    procedure Lookup_EachRow;
  end;

  TMemSumTests = class(TMemDataSetTestCase)
  published
    procedure Sum_Amounts;
    procedure Sum_LargeIntegers;
    procedure Sum_Decimals;
    procedure Sum_DecimalsBeyondAnAmount;
    procedure MinMax_LargeIntegers;
    procedure Groups_AddAmounts;
  end;

  TMemCloneTests = class(TMemDataSetTestCase)
  published
    procedure Clone_SeesTheEdit;
    procedure Clone_HasItsOwnOrder;
    procedure Clone_OutlivesTheSource;
  end;

implementation

{ TMemDataSetTestCase }

procedure TMemDataSetTestCase.SetUp;
begin
  FTable := TMemoryDataSet.Create(nil);
  FTable.AddField('Id', ftInteger);
  FTable.AddField('Name', ftWideString, 20);
  FTable.AddField('Amount', ftCurrency);
  FTable.AddField('Big', ftLargeint);
  FTable.Open;
end;

procedure TMemDataSetTestCase.TearDown;
begin
  FreeAndNil(FTable);
end;

procedure TMemDataSetTestCase.Add(AId: Integer; const AName: string; const AAmount: Currency; ABig: Int64);
begin
  if AName = '' then
    FTable.AppendRow([AId, Null, AAmount, ABig])
  else
    FTable.AppendRow([AId, AName, AAmount, ABig]);
end;

procedure TMemDataSetTestCase.Fill;
begin
  Add(3, 'cherry', 30);
  Add(1, 'Apple', 10);
  Add(2, 'banana', 20);
  Add(4, '', 40);
  FTable.First;
end;

function TMemDataSetTestCase.Ids(ATable: TDataSet): string;
begin
  if ATable = nil then
    ATable := FTable;

  Result := '';
  ATable.First;
  while not ATable.Eof do
  begin
    if Result <> '' then
      Result := Result + ',';

    Result := Result + ATable.FieldByName('Id').AsString;
    ATable.Next;
  end;
end;

{ TMemEditTests }

procedure TMemEditTests.AppendRecord_OneLetter;
begin
  FTable.AppendRecord([1, '가', 10, 0]);
  Chk.AreEqual('가', FTable.FieldByName('Name').AsString);
  var Letter: PWideChar := 'pw';
  FTable.AppendRecord([2, Letter, 10, 0]);
  Chk.AreEqual('pw', FTable.FieldByName('Name').AsString);
  FTable.AppendRecord([3, Letter[1], 10, 0]);
  Chk.AreEqual('w', FTable.FieldByName('Name').AsString);
end;

procedure TMemEditTests.Edit_Post_Keeps;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Next;
  FTable.Prior;
  Chk.AreEqual('plum', FTable.FieldByName('Name').AsString);
  Chk.AreEqual(1, FTable.ChangeCount);
end;

procedure TMemEditTests.Edit_Cancel_Restores;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Cancel;
  Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemEditTests.Insert_Cancel_LeavesNothing;
begin
  Fill;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 9;
  FTable.Cancel;
  Chk.AreEqual('3,1,2,4', Ids);
end;

procedure TMemEditTests.Append_StaysOnTheNewRow;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  Chk.AreEqual(9, FTable.FieldByName('Id').AsInteger);
  FTable.First;
  FTable.Insert;
  FTable.FieldByName('Id').AsInteger := 8;
  FTable.Post;
  Chk.AreEqual(8, FTable.FieldByName('Id').AsInteger, 'Insert');
end;

procedure TMemEditTests.Append_InOrder_StaysOnTheNewRow;
begin
  Fill;
  FTable.IndexFieldNames := 'Name';
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 5;
  FTable.FieldByName('Name').AsString := 'avocado';
  FTable.Post;
  Chk.AreEqual(5, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual('4,1,5,2,3', Ids);
end;

procedure TMemEditTests.Insert_Filtered_StaysOnTheNewRow;
begin
  Fill;
  FTable.Filter := 'Amount >= 20';
  FTable.Filtered := True;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 5;
  FTable.FieldByName('Amount').AsCurrency := 50;
  FTable.Post;
  Chk.AreEqual(5, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual('3,2,4,5', Ids);
end;

procedure TMemEditTests.Delete_MovesToTheNextRow;
begin
  Fill;
  FTable.Next;
  FTable.Delete;
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  FTable.Last;
  FTable.Delete;
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger, 'after the last');
  Chk.AreEqual('3,2', Ids);
end;

procedure TMemEditTests.Scroll_PostsTheEdit;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Next;
  FTable.First;
  Chk.AreEqual('plum', FTable.FieldByName('Name').AsString);
end;

procedure TMemEditTests.Required_FieldStopsThePost;
begin
  Fill;
  FTable.FieldByName('Name').Required := True;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 9;
  Chk.WillRaise(procedure begin FTable.Post; end, EDatabaseError);
  Chk.IsTrue(FTable.State = dsInsert);
  FTable.Cancel;
  Chk.AreEqual(4, FTable.RecordCount);
end;

procedure TMemEditTests.AutoInc_FollowsAGivenValue;
begin
  FTable.Close;
  FTable.AddField('No', ftAutoInc);
  FTable.Open;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 1;
  FTable.Post;
  Chk.AreEqual(1, FTable.FieldByName('No').AsInteger);
  FTable.AppendRow([2, 'given', 0, 0, 2]);
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 3;
  FTable.Post;
  Chk.AreEqual(3, FTable.FieldByName('No').AsInteger, 'must not repeat a given number');
end;

procedure TMemEditTests.AutoInc_AfterAFile;
begin
  FTable.Close;
  FTable.AddField('No', ftAutoInc);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0, 0, 7]);

  for var Kind := 0 to 3 do
  begin
    var Stream := TMemoryStream.Create;
    var Copied := TMemoryDataSet.Create(nil);
    try
      case Kind of
        0: FTable.SaveToStream(Stream);
        1: FTable.SaveToXMLStream(Stream);
        2: FTable.SaveToJSONStream(Stream);
      else
        FTable.SaveToCSVStream(Stream);
        Copied.LoadFromDataSet(FTable, [loStructure]);
      end;

      Stream.Position := 0;
      case Kind of
        0: Copied.LoadFromStream(Stream);
        1: Copied.LoadFromXMLStream(Stream);
        2: Copied.LoadFromJSONStream(Stream);
      else
        Copied.LoadFromCSVStream(Stream);
      end;

      Copied.Open;
      Copied.Append;
      Copied.FieldByName('Id').AsInteger := 2;
      Copied.Post;
      Chk.AreEqual(8, Copied.FieldByName('No').AsInteger, 'file kind ' + IntToStr(Kind));
    finally
      Copied.Free;
      Stream.Free;
    end;
  end;
end;

{ the buffers are read ahead of the current record }
procedure TMemEditTests.RecNo_IsTheCurrentRecord;
begin
  Fill;
  FTable.Close;
  FTable.Open;
  Chk.AreEqual(1, FTable.RecNo, 'opened');
  FTable.Last;
  Chk.AreEqual(FTable.RecordCount, FTable.RecNo, 'last');
  FTable.First;
  Chk.AreEqual(1, FTable.RecNo, 'first');
  FTable.Next;
  Chk.AreEqual(2, FTable.RecNo, 'next');
  FTable.Prior;
  Chk.AreEqual(1, FTable.RecNo, 'prior');
end;

procedure TMemEditTests.RecNo_Moves;
begin
  Fill;
  FTable.RecNo := 3;
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual(3, FTable.RecNo);
end;

procedure TMemEditTests.Locate_FindsAndStaysWhenMissing;
begin
  Fill;
  Chk.IsTrue(FTable.Locate('Name', 'BAN', [loCaseInsensitive, loPartialKey]));
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.IsFalse(FTable.Locate('Id', 99, []));
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.IsTrue(FTable.Locate('Id;Name', VarArrayOf([1, 'Apple']), []));
  Chk.AreEqual(1, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemEditTests.Locate_NullIsNotEmptyText;
begin
  Fill;
  Chk.IsFalse(FTable.Locate('Name', '', []), 'empty text');
  Chk.IsTrue(FTable.Locate('Name', Null, []), 'null');
  Chk.AreEqual(4, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemEditTests.Lookup_ReturnsValues;
begin
  Fill;
  Chk.AreEqual('banana', VarToStr(FTable.Lookup('Id', 2, 'Name')));
  var Values := FTable.Lookup('Id', 2, 'Name;Amount');
  Chk.AreEqual('banana', VarToStr(Values[0]));
  Chk.IsTrue(VarIsNull(FTable.Lookup('Id', 99, 'Name')));
end;

procedure TMemEditTests.SeeId(DataSet: TDataSet);
begin
  FSeen := FSeen + DataSet.FieldByName('Id').AsString + ' ';
end;

procedure TMemEditTests.AfterPost_ReadsTheNewRow;
begin
  Fill;
  FTable.AfterPost := SeeId;
  FTable.Insert;
  FTable.FieldByName('Id').AsInteger := 7;
  FTable.Post;
  FTable.IndexFieldNames := 'Id DESC';
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 5;
  FTable.Post;
  Chk.AreEqual('7 5 ', FSeen);
end;

procedure TMemEditTests.AutoInc_DeletedNumberIsNotReused;
begin
  FTable.Close;
  FTable.AddField('No', ftAutoInc);
  FTable.Open;
  for var I := 1 to 2 do
  begin
    FTable.Append;
    FTable.FieldByName('Id').AsInteger := I;
    FTable.Post;
  end;

  FTable.Delete;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 3;
  FTable.Post;
  Chk.AreEqual(3, FTable.FieldByName('No').AsInteger);
end;

procedure TMemEditTests.Locate_LargeNumbers;
begin
  Add(1, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant), 9007199254740992);
  Add(2, 'x', StrToCurr('900719925474099.2502', TFormatSettings.Invariant), 9007199254740993);
  Chk.IsTrue(FTable.Locate('Big', Int64(9007199254740993), []));
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.IsTrue(FTable.Locate('Amount', StrToCurr('900719925474099.2501', TFormatSettings.Invariant), []));
  Chk.AreEqual(1, FTable.FieldByName('Id').AsInteger);
  Chk.IsFalse(FTable.Locate('Big', Int64(9007199254740994), []));
end;

procedure TMemEditTests.Required_IgnoresAutoInc;
begin
  FTable.Close;
  FTable.AddField('No', ftAutoInc);
  FTable.Open;
  FTable.FieldByName('No').Required := True;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 1;
  FTable.Post;
  Chk.AreEqual(1, FTable.FieldByName('No').AsInteger);
end;

procedure TMemEditTests.Empty_ReadsNull;
begin
  Fill;
  FTable.Filter := 'Id = 99';
  FTable.Filtered := True;
  Chk.IsTrue(FTable.IsEmpty);
  Chk.IsTrue(FTable.FieldByName('Id').IsNull, 'filtered to nothing');
  FTable.Filtered := False;
  FTable.Close;
  FTable.Filtered := True;
  FTable.Open;
  Chk.IsTrue(FTable.FieldByName('Id').IsNull, 'opened with nothing');
end;

{ TMemOrderTests }

procedure TMemOrderTests.Sort_AscendingAndDescending;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  Chk.AreEqual('1,2,3,4', Ids);
  FTable.IndexFieldNames := 'Id DESC';
  Chk.AreEqual('4,3,2,1', Ids);
  FTable.IndexFieldNames := '';
  Chk.AreEqual('3,1,2,4', Ids);
end;

procedure TMemOrderTests.Sort_NullFirst;
begin
  Fill;
  FTable.IndexFieldNames := 'Name CIS';
  Chk.AreEqual('4,1,2,3', Ids);
  FTable.IndexFieldNames := 'Name DESC CIS';
  Chk.AreEqual('3,2,1,4', Ids);
end;

procedure TMemOrderTests.Sort_CaseInsensitive;
begin
  Add(1, 'b', 0);
  Add(2, 'A', 0);
  Add(3, 'B', 0);
  Add(4, 'a', 0);
  FTable.IndexFieldNames := 'Name CIS;Id';
  Chk.AreEqual('2,4,1,3', Ids);
end;

procedure TMemOrderTests.Sort_EqualKeysKeepTheRowOrder;
begin
  FTable.BeginAppendBatch;
  for var I := 1 to 200 do
    Add(I, 'same', I mod 2);

  FTable.EndAppendBatch;
  FTable.IndexFieldNames := 'Amount';
  FTable.First;
  var Last := 0;
  for var I := 1 to 100 do
  begin
    Chk.IsTrue(FTable.FieldByName('Id').AsInteger > Last, 'row ' + IntToStr(I));
    Last := FTable.FieldByName('Id').AsInteger;
    FTable.Next;
  end;
end;

procedure TMemOrderTests.Sort_LargeIntegers;
begin
  Add(1, 'x', 0, 9007199254740995);
  Add(2, 'x', 0, 9007199254740993);
  Add(3, 'x', 0, 9007199254740994);
  Add(4, 'x', 0, 9007199254740992);
  FTable.IndexFieldNames := 'Big';
  Chk.AreEqual('4,2,3,1', Ids);
end;

procedure TMemOrderTests.Sort_LargeAmounts;
begin
  Add(1, 'x', StrToCurr('900719925474099.3', TFormatSettings.Invariant));
  Add(2, 'x', StrToCurr('900719925474099.2503', TFormatSettings.Invariant));
  Add(3, 'x', StrToCurr('900719925474099.2502', TFormatSettings.Invariant));
  Add(4, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant));
  FTable.IndexFieldNames := 'Amount';
  Chk.AreEqual('4,3,2,1', Ids);
end;

procedure TMemOrderTests.Sort_MovesAnEditedLargeKey;
begin
  Add(1, 'x', 0, 9007199254740992);
  Add(2, 'x', 0, 9007199254740994);
  Add(3, 'x', 0, 9007199254740996);
  FTable.IndexFieldNames := 'Big';
  FTable.Last;
  FTable.Edit;
  FTable.FieldByName('Big').AsLargeInt := 9007199254740993;
  FTable.Post;
  Chk.AreEqual('1,3,2', Ids);
end;

procedure TMemOrderTests.Sort_BadFieldKeepsTheOldOrder;
begin
  Fill;
  FTable.AddIndex('ByName', 'Name', []);
  FTable.IndexName := 'ByName';
  Chk.WillRaise(procedure begin FTable.IndexFieldNames := 'Nothing'; end, EDatabaseError);
  Chk.AreEqual('ByName', FTable.IndexName);
end;

procedure TMemOrderTests.IndexName_UsesTheDefinition;
begin
  Fill;
  FTable.AddIndex('ByAmount', 'Amount', [ixDescending]);
  FTable.IndexName := 'ByAmount';
  Chk.AreEqual('4,3,2,1', Ids);
  FTable.DeleteIndex('ByAmount');
  Chk.AreEqual('3,1,2,4', Ids);
end;

procedure TMemOrderTests.Range_Keeps;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.SetRange([2], [3]);
  Chk.AreEqual('2,3', Ids);
  FTable.IndexFieldNames := 'Id DESC';
  Chk.AreEqual('4,3,2,1', Ids, 'a new order drops the range');
end;

procedure TMemOrderTests.Range_PartialKey;
begin
  Add(1, 'a', 10);
  Add(2, 'a', 20);
  Add(3, 'b', 5);
  FTable.IndexFieldNames := 'Name;Amount';
  FTable.SetRange(['a'], ['a']);
  Chk.AreEqual('1,2', Ids);
  FTable.SetRange(['a', 15], ['a', 99]);
  Chk.AreEqual('2', Ids);
end;

procedure TMemOrderTests.Range_LargeIntegers;
begin
  Add(1, 'x', 0, 9007199254740992);
  Add(2, 'x', 0, 9007199254740993);
  Add(3, 'x', 0, 9007199254740994);
  FTable.IndexFieldNames := 'Big';
  FTable.SetRange([Int64(9007199254740993)], [Int64(9007199254740993)]);
  Chk.AreEqual('2', Ids);
end;

{ one row is put in its place after each change; the whole view made again must not differ }
procedure TMemOrderTests.View_IsTheSameAsOneMadeAnew;

  procedure Check(const ACase: string);
  begin
    var Id := FTable.FieldByName('Id').AsString;
    var Shown := Ids;
    if FTable.Filtered then
    begin
      FTable.Filtered := False;
      FTable.Filtered := True;
    end
    else
    begin
      var Order := FTable.IndexFieldNames;
      FTable.IndexFieldNames := '';
      FTable.IndexFieldNames := Order;
    end;

    Chk.AreEqual(Ids, Shown, ACase);
    if Id <> '' then
      FTable.Locate('Id', Id, []);
  end;

begin
  RandSeed := 20261227;
  for var Tracked in [True, False] do
    for var Order in ['', 'Name', 'Name CIS;Amount DESC', 'Amount DESC'] do
      for var Text in ['', 'Amount > 3'] do
      begin
        TearDown;
        SetUp;
        FTable.LogChanges := Tracked;
        FTable.IndexFieldNames := Order;
        FTable.Filter := Text;
        FTable.Filtered := Text <> '';
        for var I := 1 to 150 do
        begin
          var What := Format('tracked %s, order "%s", filter "%s", step %d', [BoolToStr(Tracked, True), Order, Text, I]);
          if not FTable.IsEmpty then
            FTable.RecNo := 1 + Random(FTable.RecordCount);

          if FTable.IsEmpty or (Random(10) < 5) then
          begin
            FTable.Append;
            FTable.FieldByName('Id').AsInteger := I;
          end
          else
          if Random(10) < 6 then
            FTable.Edit
          else
          begin
            FTable.Delete;
            Check(What + ', delete');
            Continue;
          end;

          if Random(8) > 0 then
            FTable.FieldByName('Name').AsString := Chr(Ord('a') + Random(4) - 32 * Random(2));
          FTable.FieldByName('Amount').AsCurrency := Random(8);

          var Id := FTable.FieldByName('Id').AsInteger;
          var Seen := (Text = '') or (FTable.FieldByName('Amount').AsCurrency > 3);
          FTable.Post;
          if Seen then
            Chk.AreEqual(Id, FTable.FieldByName('Id').AsInteger, What + ', stays on the row');

          Check(What);
        end;
      end;
end;

procedure TMemOrderTests.Range_MixedNumbers;
begin
  Add(1, 'x', 10.1, 9007199254740992);
  Add(2, 'x', 10.2, 9007199254740993);
  FTable.IndexFieldNames := 'Amount';
  FTable.SetRange([10.1], [10.1]);
  Chk.AreEqual('1', Ids, 'an amount and a real number');
  FTable.SetRange([10], [11]);
  Chk.AreEqual('1,2', Ids, 'an amount and an integer');
  FTable.IndexFieldNames := 'Big';
  FTable.SetRange([9007199254740992.0], [9007199254740992.0]);
  Chk.AreEqual('1', Ids, 'an integer and a real number');
  FTable.SetRange(['9007199254740993'], ['9007199254740993']);
  Chk.AreEqual('2', Ids, 'an integer and text');
end;

procedure TMemOrderTests.Range_Cancel;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.SetRange([2], [3]);
  FTable.CancelRange;
  Chk.AreEqual('1,2,3,4', Ids);
end;

{ TMemFilterTests }

procedure TMemFilterTests.OnlyTens(DataSet: TDataSet; var Accept: Boolean);
begin
  Accept := DataSet.FieldByName('Amount').AsCurrency = 10;
end;

procedure TMemFilterTests.OnlyLargeTotal(DataSet: TDataSet; var Accept: Boolean);
begin
  Accept := DataSet.FieldByName('Total').AsCurrency >= 60;
end;

procedure TMemFilterTests.CalcTotal(DataSet: TDataSet);
begin
  DataSet.FieldByName('Total').AsCurrency := DataSet.FieldByName('Amount').AsCurrency * 2;
end;

function TMemFilterTests.IdsFor(const AFilter: string): string;
begin
  FTable.Filter := AFilter;
  FTable.Filtered := True;
  Result := Ids;
end;

procedure TMemFilterTests.Filter_Compares;
begin
  Fill;
  Chk.AreEqual('3,2,4', IdsFor('Amount >= 20'));
  Chk.AreEqual('1', IdsFor('20 > Amount'));
  Chk.AreEqual('1', IdsFor('Name = ''Apple'''));
  Chk.AreEqual('3,2', IdsFor('Name <> ''Apple'''), 'null is not compared');
  Chk.AreEqual('2', IdsFor('[Name] = ''ban*'''));
  FTable.Filtered := False;
  Chk.AreEqual('3,1,2,4', Ids);
end;

procedure TMemFilterTests.Filter_AndOrNot;
begin
  Fill;
  Chk.AreEqual('3,1', IdsFor('Id = 1 or Id > 2 and Name <> ''x'''));
  Chk.AreEqual('2,4', IdsFor('not (Id = 1 or Id = 3)'));
end;

procedure TMemFilterTests.Filter_Like;
begin
  Fill;
  Chk.AreEqual('2', IdsFor('Name like ''%nan%'''));
  Chk.AreEqual('3,1', IdsFor('Name not like ''b%'''));
end;

procedure TMemFilterTests.Filter_Null;
begin
  Fill;
  Chk.AreEqual('4', IdsFor('Name is null'));
  Chk.AreEqual('3,1,2', IdsFor('Name is not null'));
  Chk.AreEqual('4', IdsFor('Name = null'));
end;

procedure TMemFilterTests.Filter_CaseInsensitive;
begin
  Fill;
  Chk.AreEqual('', IdsFor('Name = ''APPLE'''));
  FTable.FilterOptions := [foCaseInsensitive];
  Chk.AreEqual('1', Ids);
end;

procedure TMemFilterTests.Filter_LargeIntegers;
begin
  Add(1, 'x', 0, 9007199254740992);
  Add(2, 'x', 0, 9007199254740993);
  Chk.AreEqual('2', IdsFor('Big = 9007199254740993'));
end;

procedure TMemFilterTests.Filter_LargeAmounts;
begin
  Add(1, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant));
  Add(2, 'x', StrToCurr('900719925474099.2502', TFormatSettings.Invariant));
  Chk.AreEqual('2', IdsFor('Amount = 900719925474099.2502'));
  Chk.AreEqual('2', IdsFor('Amount > 900719925474099.2501'));
end;

procedure TMemFilterTests.Filter_MixedNumbers;
begin
  Fill;
  Chk.AreEqual('3,2,4', IdsFor('Id > 1.5'));
  Chk.AreEqual('3,4', IdsFor('Amount > 20.00001'));
  Chk.AreEqual('2', IdsFor('Amount = ''20'''));
  Chk.AreEqual('', IdsFor('Amount = ''abc'''));
end;

procedure TMemFilterTests.Filter_Date;
begin
  FTable.Close;
  FTable.AddField('Day', ftDateTime);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0, 0, EncodeDate(2026, 1, 31)]);
  FTable.AppendRow([2, 'b', 0, 0, EncodeDate(2026, 2, 1)]);
  Chk.AreEqual('2', IdsFor('Day >= ''2026-02-01'''));
end;

procedure TMemFilterTests.Filter_BadTextRaises;
begin
  Fill;
  Chk.WillRaise(procedure begin IdsFor('Nothing = 1'); end, EDatabaseError);
  FTable.Filtered := False;
  Chk.WillRaise(procedure begin IdsFor('Id = '); end, EDatabaseError);
end;

procedure TMemFilterTests.Filter_FieldToField;
begin
  Add(1, 'a', 10, 10);
  Add(2, 'b', 10.5, 10);
  Add(3, 'c', 9, 10);
  Chk.AreEqual('1', IdsFor('Amount = Big'));
  Chk.AreEqual('2', IdsFor('Amount > Big'));
  Chk.AreEqual('1,3', IdsFor('Big >= [Amount]'));
  Chk.AreEqual('1,2,3', IdsFor('Name = Name'));
end;

procedure TMemFilterTests.Filter_InAndBetween;
begin
  Fill;
  Chk.AreEqual('1,4', IdsFor('Id in (1, 4, 9)'));
  Chk.AreEqual('3,2', IdsFor('Id not in (1, 4)'));
  Chk.AreEqual('3,1', IdsFor('Name IN (''cherry'', ''Apple'')'));
  Chk.AreEqual('2', IdsFor('Name NOT IN (''cherry'', ''Apple'')'), 'null is in neither');
  Chk.AreEqual('3,2', IdsFor('Amount between 20 and 30'));
  Chk.AreEqual('1,4', IdsFor('Amount not between 20 and 30'));
  Chk.AreEqual('3', IdsFor('Amount between 20 and 30 and Id > 2'));
  Chk.AreEqual('3,1,2,4', IdsFor('Amount in (Id * 10, 0)'));
end;

procedure TMemFilterTests.Filter_InLongList;
begin
  Fill;
  var List := '1';
  for var I := 100 to 5000 do
    List := List + ',' + IntToStr(I);

  Chk.AreEqual('1', IdsFor('Id in (' + List + ')'));
end;

procedure TMemFilterTests.Filter_Arithmetic;
begin
  Fill;
  Chk.AreEqual('3,1,2,4', IdsFor('Amount = Id * 10'));
  Chk.AreEqual('2', IdsFor('Id + 2 * 3 = 8'));
  Chk.AreEqual('4', IdsFor('(Id + 2) * 3 = 18'));
  Chk.AreEqual('3', IdsFor('((Id - 1) = 2)'));
  Chk.AreEqual('1', IdsFor('Id / 2 = 0.5'));
  Chk.AreEqual('3', IdsFor('9 / Id = 3'));
  Chk.AreEqual('', IdsFor('Amount / (Id - Id) > 0'), 'division by zero is null');
  Chk.AreEqual('3,1,2,4', IdsFor('Amount / (Id - Id) is null'));
end;

procedure TMemFilterTests.Filter_MinusSign;
begin
  Add(-1, 'a', 5, Low(Int64));
  Add(4, 'b', -5, 3);
  Chk.AreEqual('-1', IdsFor('Id = -1'));
  Chk.AreEqual('-1', IdsFor('Big = -9223372036854775808'));
  Chk.AreEqual('4', IdsFor('Id -1 = 3'));
  Chk.AreEqual('4', IdsFor('Id-1=Big'));
  Chk.AreEqual('-1', IdsFor('-Id = 1'));
  Chk.AreEqual('4', IdsFor('-(Amount) = +5'));
end;

{ what a Double cannot hold }
procedure TMemFilterTests.Filter_ExactNumbers;
begin
  FTable.Close;
  FTable.AddField('Rate', ftFloat);
  FTable.AddField('Exact', ftFmtBCD, 10);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0.3, 0, 0.1, '0.1000000001']);
  FTable.AppendRow([2, 'b', 0.3, 0, 0.2, '0.1000000002']);
  Chk.AreEqual('1', IdsFor('Rate + 0.2 = 0.3'));
  Chk.AreEqual('1', IdsFor('Rate * 3 = Amount'));
  Chk.AreEqual('2', IdsFor('Rate + 0.1 = Amount'));
  Chk.AreEqual('1', IdsFor('Exact = 0.1000000001'));
  Chk.AreEqual('2', IdsFor('Exact - 0.1000000001 = 0.0000000001'));
end;

procedure TMemFilterTests.Filter_LargeNumbersInExpressions;
begin
  Add(1, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant), 9007199254740992);
  Add(2, 'x', StrToCurr('900719925474099.2502', TFormatSettings.Invariant), 9007199254740993);
  Chk.AreEqual('2', IdsFor('Amount + 0.0001 = 900719925474099.2503'));
  Chk.AreEqual('2', IdsFor('Big + 0 = 9007199254740993'));
  Chk.AreEqual('2', IdsFor('Big * 4000 = 36028797018963972000'));
  Chk.AreEqual('1,2', IdsFor('Big < 99999999999999999999'));
end;

procedure TMemFilterTests.Filter_TextFunctions;
begin
  Fill;
  Add(5, ' pear ', 0);
  Chk.AreEqual('1', IdsFor('upper(Name) = ''APPLE'''));
  Chk.AreEqual('1', IdsFor('Lower(Name) like ''app%'''));
  Chk.AreEqual('5', IdsFor('TRIM(Name) = ''pear'''));
  Chk.AreEqual('5', IdsFor('TRIMLEFT(Name) = ''pear '' and TRIMRIGHT(Name) = '' pear'''));
  Chk.AreEqual('2', IdsFor('SUBSTRING(Name, 1, 3) = ''ban'''));
  Chk.AreEqual('3', IdsFor('SUBSTRING(Name, 3) = ''erry'''));
  Chk.AreEqual('', IdsFor('SUBSTRING(Name, 99) <> '''''));
  Chk.AreEqual('1', IdsFor('LENGTH(Name) = 5'));
  Chk.AreEqual('3', IdsFor('Name + ''!'' = ''cherry!'''));
  Chk.AreEqual('2', IdsFor('UPPER(Name) = ''BAN*'''), 'the leading part, as with a field');
  Chk.AreEqual('4', IdsFor('UPPER(Name) is null'));
end;

procedure TMemFilterTests.Filter_DateFunctions;
begin
  FTable.Close;
  FTable.AddField('Day', ftDateTime);
  FTable.AddField('Due', ftDate);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0, 0, EncodeDate(2026, 1, 31) + EncodeTime(13, 5, 9, 0), EncodeDate(2026, 2, 28)]);
  FTable.AppendRow([2, 'b', 0, 0, EncodeDate(2025, 2, 1), EncodeDate(2025, 1, 1)]);
  FTable.AppendRow([3, 'c', 0, 0, Date + 1, Null]);
  Chk.AreEqual('1', IdsFor('YEAR(Day) = 2026 and Month(Day) = 1 and DAY(Day) = 31'));
  Chk.AreEqual('1', IdsFor('hour(Day) = 13 and minute(Day) = 5 and second(Day) = 9'));
  Chk.AreEqual('1', IdsFor('DATE(Day) = ''2026-01-31'''));
  Chk.AreEqual('1', IdsFor('Day < Due'));
  Chk.AreEqual('1', IdsFor('Due - DATE(Day) = 28'));
  Chk.AreEqual('1', IdsFor('DATE(Day) + 28 = Due'));
  Chk.AreEqual('3', IdsFor('Day > GETDATE()'));
  Chk.AreEqual('3', IdsFor('Day > getdate'));
  Chk.AreEqual('2', IdsFor('Day between ''2025-01-01'' and ''2025-12-31'''));
end;

procedure TMemFilterTests.Filter_NullInExpressions;
begin
  Fill;
  Chk.AreEqual('3,1,2', IdsFor('UPPER(Name) <> ''x'''));
  Chk.AreEqual('3,1,2', IdsFor('not (UPPER(Name) = null)'));
  Chk.AreEqual('4', IdsFor('UPPER(Name) = null'));
end;

procedure TMemFilterTests.Filter_NamesLikeKeywords;
begin
  FTable.Close;
  FTable.AddField('In', ftInteger);
  FTable.AddField('Year', ftInteger);
  FTable.AddField('Not', ftInteger);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0, 0, 5, 2025, 1]);
  FTable.AppendRow([2, 'b', 0, 0, 6, 2026, 2]);
  Chk.AreEqual('2', IdsFor('Year = 2026'));
  Chk.AreEqual('1', IdsFor('In = 5'));
  Chk.AreEqual('1', IdsFor('In in (5)'));
  Chk.AreEqual('2', IdsFor('[Not] = 2'));
end;

procedure TMemFilterTests.Filter_MeaninglessRaises;
const
  Texts: array[0..18] of string = ('Name + 1 = 2', 'Amount = Name', 'Id * ''x'' = 1', 'NOSUCH(Id) = 1', 'UPPER(Id) = ''1''',
    'UPPER(Name, 1) = ''A''', 'SUBSTRING(Name) = ''A''', 'Id in ()', 'Id in (1', 'Id in 1', 'Id in (1, null)', 'Id between 1', 'Id not 1',
    'Id', 'Id + 1', '1 = 1', '(Id = 1) + 1 = 2', 'Id = 1 Id', 'not Id');
begin
  Fill;
  for var Text in Texts do
  begin
    FTable.Filtered := False;
    Chk.WillRaise(procedure begin IdsFor(Text); end, EDatabaseError, Text);
  end;
end;

procedure TMemFilterTests.Filter_Event;
begin
  Fill;
  FTable.OnFilterRecord := OnlyTens;
  FTable.Filtered := True;
  Chk.AreEqual('1', Ids);
end;

procedure TMemFilterTests.Filter_EventReadsCalculatedFields;
begin
  Fill;
  FTable.Close;
  for var Name in ['Id', 'Name', 'Amount', 'Big'] do
    FTable.FieldDefs.Find(Name).CreateField(FTable);

  var Total := TCurrencyField.Create(FTable);
  Total.FieldName := 'Total';
  Total.FieldKind := fkCalculated;
  Total.DataSet := FTable;
  FTable.OnCalcFields := CalcTotal;
  FTable.Open;
  FTable.OnFilterRecord := OnlyLargeTotal;
  FTable.Filtered := True;
  Chk.AreEqual('3,4', Ids);
  FTable.Filter := 'Id = 99';
  Chk.IsTrue(FTable.FieldByName('Total').IsNull, 'no row');
end;

procedure TMemFilterTests.Filter_EditedRowLeaves;
begin
  Fill;
  Chk.AreEqual('3,2,4', IdsFor('Amount >= 20'));
  FTable.First;
  FTable.Edit;
  FTable.FieldByName('Amount').AsCurrency := 1;
  FTable.Post;
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual('2,4', Ids);
end;

{ TMemBookmarkTests }

procedure TMemBookmarkTests.Bookmark_ReturnsAfterASort;
begin
  Fill;
  FTable.Locate('Id', 2, []);
  var Mark := FTable.GetBookmark;
  FTable.IndexFieldNames := 'Id';
  FTable.Last;
  FTable.GotoBookmark(Mark);
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemBookmarkTests.Bookmark_NotValidWhenDeleted;
begin
  Fill;
  FTable.Locate('Id', 2, []);
  var Mark := FTable.GetBookmark;
  FTable.Delete;
  Chk.IsFalse(FTable.BookmarkValid(Mark));
end;

procedure TMemBookmarkTests.Bookmark_NotValidWhenFilteredOut;
begin
  Fill;
  FTable.Locate('Id', 1, []);
  var Mark := FTable.GetBookmark;
  FTable.Filter := 'Id > 1';
  FTable.Filtered := True;
  Chk.IsFalse(FTable.BookmarkValid(Mark));
end;

{ TMemChangeTests }

{ The row's status after each move. '-' is a row that is gone and that the server never hears of.
    from \ move   edit      delete    revert    merge     cancel updates
    unmodified    modified  deleted   as it is  as it is  as it is
    modified      modified  deleted   original  kept      original
    inserted      inserted  -         -         kept      -
    deleted       refused   refused   original  gone      original }
procedure TMemChangeTests.Status_EveryMove;

  procedure Make(AStatus: TRowUpdateStatus);
  begin
    TearDown;
    SetUp;
    Fill;
    case AStatus of
      susModified:
        begin
          FTable.Edit;
          FTable.FieldByName('Name').AsString := 'plum';
          FTable.Post;
        end;
      susInserted:
        FTable.AppendRecord([9, 'fig', 90, 0]);
      susDeleted:
        begin
          FTable.Delete;
          FTable.StatusFilter := [susDeleted];
        end;
    end;
  end;

  { rows, changes, and what the delta sends }
  function Outcome: string;
  begin
    if FTable.State in dsEditModes then
      FTable.Post;

    FTable.StatusFilter := [];
    Result := Ids + ' ' + IntToStr(FTable.ChangeCount);
    for var Change in FTable.BuildDelta do
      case Change.Status of
        susModified: Result := Result + ' M';
        susInserted: Result := Result + ' I';
        susDeleted: Result := Result + ' D';
      end;
  end;

  procedure Edit;
  begin
    FTable.Edit;
    FTable.FieldByName('Name').AsString := 'kiwi';
  end;

begin
  Make(susUnmodified); Edit; Chk.AreEqual('3,1,2,4 1 M', Outcome, 'unmodified, edit');
  Make(susUnmodified); FTable.Delete; Chk.AreEqual('1,2,4 1 D', Outcome, 'unmodified, delete');
  Make(susUnmodified); FTable.RevertCurrentRecord; Chk.AreEqual('3,1,2,4 0', Outcome, 'unmodified, revert');

  Make(susModified); Edit; Chk.AreEqual('3,1,2,4 1 M', Outcome, 'modified, edit');
  Make(susModified); FTable.Delete; Chk.AreEqual('1,2,4 1 D', Outcome, 'modified, delete');
  Make(susModified); FTable.RevertCurrentRecord; Chk.AreEqual('3,1,2,4 0', Outcome, 'modified, revert');
  Make(susModified); FTable.MergeChangeLog; Chk.AreEqual('3,1,2,4 0', Outcome, 'modified, merge');
  Make(susModified); FTable.CancelUpdates; Chk.AreEqual('3,1,2,4 0', Outcome, 'modified, cancel');

  Make(susInserted); Edit; Chk.AreEqual('3,1,2,4,9 1 I', Outcome, 'inserted, edit');
  Make(susInserted); FTable.Delete; Chk.AreEqual('3,1,2,4 0', Outcome, 'inserted, delete');
  Make(susInserted); FTable.RevertCurrentRecord; Chk.AreEqual('3,1,2,4 0', Outcome, 'inserted, revert');
  Make(susInserted); FTable.MergeChangeLog; Chk.AreEqual('3,1,2,4,9 0', Outcome, 'inserted, merge');
  Make(susInserted); FTable.CancelUpdates; Chk.AreEqual('3,1,2,4 0', Outcome, 'inserted, cancel');

  Make(susDeleted); FTable.RevertCurrentRecord; Chk.AreEqual('3,1,2,4 0', Outcome, 'deleted, revert');
  Make(susDeleted); FTable.MergeChangeLog; Chk.AreEqual('1,2,4 0', Outcome, 'deleted, merge');
  Make(susDeleted); FTable.CancelUpdates; Chk.AreEqual('3,1,2,4 0', Outcome, 'deleted, cancel');
end;

procedure TMemChangeTests.Delta_KnowsEachKind;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Next;
  FTable.Delete;
  FTable.AppendRecord([9, 'fig', 90, 0]);

  var Delta := FTable.BuildDelta;
  Chk.AreEqual(3, Length(Delta));
  Chk.IsTrue(Delta[0].Status = susModified);
  Chk.AreEqual('cherry', VarToStr(Delta[0].OriginalValues[1]));
  Chk.AreEqual('plum', VarToStr(Delta[0].CurrentValues[1]));
  Chk.IsTrue(Delta[1].Status = susDeleted);
  Chk.AreEqual('Apple', VarToStr(Delta[1].OriginalValues[1]));
  Chk.IsTrue(Delta[2].Status = susInserted);
end;

procedure TMemChangeTests.Delta_InsertedAndDeletedIsNothing;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  FTable.Delete;
  Chk.AreEqual(0, FTable.ChangeCount);
  Chk.AreEqual(0, Length(FTable.BuildDelta));
end;

procedure TMemChangeTests.CancelUpdates_Restores;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Next;
  FTable.Delete;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  FTable.CancelUpdates;
  Chk.AreEqual('3,1,2,4', Ids);
  FTable.First;
  Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.Merge_Commits;
begin
  Fill;
  FTable.Delete;
  FTable.MergeChangeLog;
  FTable.CancelUpdates;
  Chk.AreEqual('1,2,4', Ids);
end;

procedure TMemChangeTests.Undo_StepsBack;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Delete;
  FTable.UndoLastChange(True);
  Chk.AreEqual('plum', FTable.FieldByName('Name').AsString);
  FTable.UndoLastChange(True);
  Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.Undo_AfterAnAppendRow;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  Add(10, 'loaded', 100);
  FTable.UndoLastChange(True);
  Chk.AreEqual('3,1,2,4,10', Ids);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.SavePoint_RollsBack;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  var Point := FTable.SavePoint;
  FTable.Delete;
  FTable.AppendRecord([10, 'kiwi', 100, 0]);
  FTable.SavePoint := Point;
  Chk.AreEqual('3,1,2,4,9', Ids);
  Chk.AreEqual(1, FTable.ChangeCount);
end;

procedure TMemChangeTests.Revert_ModifiedRow;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.RevertCurrentRecord;
  Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.Revert_InsertedRow;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  FTable.RevertCurrentRecord;
  Chk.AreEqual('3,1,2,4', Ids);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.Revert_DeletedRow;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Delete;
  FTable.StatusFilter := [susDeleted];
  FTable.RevertCurrentRecord;
  FTable.StatusFilter := [];
  Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
end;

procedure TMemChangeTests.Undo_AfterARevertedInsert;
begin
  Fill;
  FTable.AppendRecord([9, 'fig', 90, 0]);
  FTable.RevertCurrentRecord;
  FTable.AppendRecord([10, 'kiwi', 100, 0]);
  FTable.UndoLastChange;
  Chk.AreEqual('3,1,2,4', Ids);
  FTable.UndoLastChange;
  Chk.AreEqual('3,1,2,4,9', Ids);
  Chk.AreEqual(1, FTable.ChangeCount);
  FTable.UndoLastChange;
  Chk.AreEqual('3,1,2,4', Ids);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemChangeTests.StatusFilter_ShowsDeleted;
begin
  Fill;
  FTable.Delete;
  FTable.StatusFilter := [susDeleted];
  Chk.AreEqual('3', Ids);
  Chk.WillRaise(procedure begin FTable.Edit; end, EDatabaseError);
  FTable.StatusFilter := [];
  Chk.AreEqual('1,2,4', Ids);
end;

procedure TMemChangeTests.MergeWhileEditing_KeepsTheEdit;
begin
  Fill;
  FTable.Delete;
  FTable.Locate('Id', 2, []);
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.MergeChangeLog;
  if FTable.State = dsEdit then
    FTable.Post;

  Chk.AreEqual('1,2,4', Ids);
  Chk.AreEqual('plum', VarToStr(FTable.Lookup('Id', 2, 'Name')));
  Chk.AreEqual('Apple', VarToStr(FTable.Lookup('Id', 1, 'Name')));
end;

procedure TMemChangeTests.LogOff_RecordsNothing;
begin
  Fill;
  FTable.LogChanges := False;
  FTable.Delete;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  Chk.AreEqual(0, FTable.ChangeCount);
  Chk.AreEqual('1,2,4', Ids);
end;

{ TMemFileTests }

procedure TMemFileTests.CheckLoaded(ATable: TMemoryDataSet);
begin
  ATable.Open;
  Chk.AreEqual('3,1,2,4', Ids(ATable));
  ATable.First;
  Chk.AreEqual('cherry', ATable.FieldByName('Name').AsString);
  Chk.IsTrue(ATable.FieldByName('Amount').AsCurrency = 30);
  Chk.IsTrue(ATable.FieldByName('Amount').DataType = ftCurrency);
  ATable.Last;
  Chk.IsTrue(ATable.FieldByName('Name').IsNull);
  Chk.AreEqual(0, ATable.ChangeCount);
end;

procedure TMemFileTests.Binary_RoundTrip;
begin
  Fill;
  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    FTable.SaveToStream(Stream);
    Stream.Position := 0;
    Copied.LoadFromStream(Stream);
    CheckLoaded(Copied);
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.Binary_WithDelta;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Next;
  FTable.Delete;

  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    FTable.SaveToStream(Stream, True);
    Stream.Position := 0;
    Copied.LoadFromStream(Stream);
    Copied.Open;
    Chk.AreEqual('3,2,4', Ids(Copied));
    Chk.AreEqual(2, Copied.ChangeCount);
    Copied.CancelUpdates;
    CheckLoaded(Copied);
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.Xml_RoundTrip;
begin
  Fill;
  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    FTable.SaveToXMLStream(Stream);
    Stream.Position := 0;
    Copied.LoadFromXMLStream(Stream);
    CheckLoaded(Copied);
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.Json_RoundTrip;
begin
  Fill;
  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    FTable.SaveToJSONStream(Stream);
    Stream.Position := 0;
    Copied.LoadFromJSONStream(Stream);
    CheckLoaded(Copied);
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.Csv_RoundTrip;
begin
  Fill;
  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    FTable.SaveToCSVStream(Stream);
    Stream.Position := 0;
    Copied.LoadFromDataSet(FTable, [loStructure]);
    Copied.LoadFromCSVStream(Stream);
    CheckLoaded(Copied);
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.DataSet_Copy;
begin
  Fill;
  var Copied := TMemoryDataSet.Create(nil);
  try
    Copied.LoadFromDataSet(FTable);
    CheckLoaded(Copied);
  finally
    Copied.Free;
  end;
end;

procedure TMemFileTests.DataSet_AppendMatchesByName;
begin
  Fill;
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Note', ftWideString, 10);
    Other.AddField('Name', ftWideString, 20);
    Other.AddField('Id', ftInteger);
    Other.Open;
    Other.AppendRow(['n', 'fig', 9]);
    FTable.LoadFromDataSet(Other, [loData, loAppend]);
    Chk.AreEqual('3,1,2,4,9', Ids);
    FTable.Last;
    Chk.AreEqual('fig', FTable.FieldByName('Name').AsString);
    Chk.IsTrue(FTable.FieldByName('Amount').IsNull);
  finally
    Other.Free;
  end;
end;

procedure TMemFileTests.Append_KeepsTheChanges;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.Next;
  FTable.Delete;

  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Id', ftInteger);
    Other.Open;
    Other.AppendRow([9]);
    FTable.LoadFromDataSet(Other, [loData, loAppend]);
    Chk.AreEqual('3,2,4,9', Ids);
    Chk.AreEqual(2, FTable.ChangeCount, 'the changes are still there, the row is not one');
    FTable.CancelUpdates;
    Chk.AreEqual('3,1,2,4,9', Ids);
    FTable.First;
    Chk.AreEqual('cherry', FTable.FieldByName('Name').AsString);
  finally
    Other.Free;
  end;
end;

procedure TMemFileTests.Append_AsInserted;
begin
  Fill;
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Id', ftInteger);
    Other.Open;
    Other.AppendRow([8]);
    Other.AppendRow([9]);
    FTable.LoadFromDataSet(Other, [loData, loAppend, loAsInserted]);
    Chk.AreEqual(2, FTable.ChangeCount);
    Chk.IsTrue(FTable.BuildDelta[1].Status = susInserted);
    FTable.UndoLastChange;
    Chk.AreEqual('3,1,2,4,8', Ids);
    FTable.CancelUpdates;
    Chk.AreEqual('3,1,2,4', Ids);
  finally
    Other.Free;
  end;
end;

procedure TMemFileTests.Append_AsInsertedNeedsALog;
begin
  Fill;
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Id', ftInteger);
    Other.Open;
    Chk.WillRaise(procedure begin FTable.LoadFromDataSet(Other, [loData, loAsInserted]); end, EDatabaseError);
    FTable.LogChanges := False;
    Chk.WillRaise(procedure begin FTable.LoadFromDataSet(Other, [loData, loAppend, loAsInserted]); end, EDatabaseError);
    Chk.AreEqual('3,1,2,4', Ids);
  finally
    Other.Free;
  end;
end;

{ 0 binary, 1 XML, 2 JSON, 3 CSV }
function SavedIds(ATable: TMemoryDataSet; AKind: Integer; ARows: TSaveRows): string;
begin
  var Stream := TMemoryStream.Create;
  var Copied := TMemoryDataSet.Create(nil);
  try
    case AKind of
      0: ATable.SaveToStream(Stream, ARows);
      1: ATable.SaveToXMLStream(Stream, ARows);
      2: ATable.SaveToJSONStream(Stream, ARows);
    else
      ATable.SaveToCSVStream(Stream, ARows);
    end;

    Stream.Position := 0;
    case AKind of
      0: Copied.LoadFromStream(Stream);
      1: Copied.LoadFromXMLStream(Stream);
      2: Copied.LoadFromJSONStream(Stream);
    else
      Copied.LoadFromCSVStream(Stream);
    end;

    Copied.Open;
    Result := '';
    while not Copied.Eof do
    begin
      Result := Result + Copied.Fields[0].AsString + ' ';
      Copied.Next;
    end;
  finally
    Copied.Free;
    Stream.Free;
  end;
end;

procedure TMemFileTests.Save_HiddenRowsToo;
begin
  Fill;
  FTable.Locate('Id', 2, []);
  FTable.Delete;
  FTable.Filter := 'Id = 1';
  FTable.Filtered := True;
  for var I := 0 to 3 do
    Chk.AreEqual('3 1 4 ', SavedIds(FTable, I, srAll), 'filter ' + IntToStr(I));

  FTable.Filtered := False;
  FTable.IndexFieldNames := 'Id';
  FTable.SetRange([3], [3]);
  for var I := 0 to 3 do
    Chk.AreEqual('1 3 4 ', SavedIds(FTable, I, srAll), 'range, in order ' + IntToStr(I));

  FTable.StatusFilter := [susDeleted];
  for var I := 0 to 3 do
    Chk.AreEqual('1 3 4 ', SavedIds(FTable, I, srAll), 'a deleted row is not saved ' + IntToStr(I));
end;

procedure TMemFileTests.Save_OnlyWhatIsSeen;
begin
  Fill;
  FTable.Filter := 'Id > 2';
  FTable.Filtered := True;
  for var I := 0 to 3 do
    Chk.AreEqual('3 4 ', SavedIds(FTable, I, srVisible), IntToStr(I));
end;

procedure TMemFileTests.Save_DetailRowsOfAllMasters;
begin
  Fill;
  var Source := TDataSource.Create(nil);
  var Detail := TMemoryDataSet.Create(nil);
  try
    Source.DataSet := FTable;
    Detail.AddField('Id', ftInteger);
    Detail.AppendRow([1]);
    Detail.AppendRow([3]);
    Detail.MasterSource := Source;
    Detail.MasterFields := 'Id';
    Detail.Open;
    Chk.AreEqual(1, Detail.RecordCount);
    Chk.AreEqual('1 3 ', SavedIds(Detail, 0, srAll));
  finally
    Detail.Free;
    Source.Free;
  end;
end;

procedure TMemFileTests.Reload_KeepsNoOldOrder;
begin
  Fill;
  var Stream := TMemoryStream.Create;
  try
    FTable.SaveToStream(Stream);
    FTable.IndexFieldNames := 'Id';
    Stream.Position := 0;
    FTable.LoadFromStream(Stream);
    Chk.AreEqual('', FTable.IndexFieldNames);
    CheckLoaded(FTable);
  finally
    Stream.Free;
  end;
end;

{ TMemDetailTests }

procedure TMemDetailTests.SetUp;
begin
  inherited;
  Fill;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FTable;
  FDetail := TMemoryDataSet.Create(nil);
  FDetail.AddField('Id', ftInteger);
  FDetail.AddField('No', ftInteger);
  FDetail.AppendRow([1, 11]);
  FDetail.AppendRow([1, 12]);
  FDetail.AppendRow([2, 21]);
  FDetail.MasterSource := FSource;
  FDetail.MasterFields := 'Id';
  FDetail.Open;
end;

procedure TMemDetailTests.TearDown;
begin
  FreeAndNil(FDetail);
  FreeAndNil(FSource);
  inherited;
end;

function TMemDetailTests.DetailNos: string;
begin
  Result := '';
  FDetail.First;
  while not FDetail.Eof do
  begin
    Result := Result + FDetail.FieldByName('No').AsString + ' ';
    FDetail.Next;
  end;
end;

procedure TMemDetailTests.Detail_Follows;
begin
  Chk.AreEqual('', DetailNos);
  FTable.Next;
  Chk.AreEqual('11 12 ', DetailNos);
  FTable.Next;
  Chk.AreEqual('21 ', DetailNos);
end;

procedure TMemDetailTests.Detail_NewRowGetsTheMasterKey;
begin
  FTable.Locate('Id', 2, []);
  FDetail.Append;
  Chk.AreEqual(2, FDetail.FieldByName('Id').AsInteger);
  FDetail.FieldByName('No').AsInteger := 22;
  FDetail.Post;
  Chk.AreEqual('21 22 ', DetailNos);
end;

procedure TMemDetailTests.GiveOtherKey(DataSet: TDataSet);
begin
  Chk.AreEqual(2, DataSet.FieldByName('Id').AsInteger, 'the key is there first');
  DataSet.FieldByName('Id').AsInteger := 1;
end;

procedure TMemDetailTests.Detail_OnNewRecordHasTheLastWord;
begin
  FTable.Locate('Id', 2, []);
  FDetail.OnNewRecord := GiveOtherKey;
  FDetail.Append;
  Chk.AreEqual(1, FDetail.FieldByName('Id').AsInteger);
  FDetail.Cancel;
end;

procedure TMemDetailTests.Detail_Released;
begin
  FDetail.MasterSource := nil;
  Chk.AreEqual('11 12 21 ', DetailNos);
end;

{ TMemCalcTests }

procedure TMemCalcTests.TearDown;
begin
  inherited;
  FreeAndNil(FNames);
end;

procedure TMemCalcTests.CalcDouble(DataSet: TDataSet);
begin
  DataSet.FieldByName('Total').AsCurrency := DataSet.FieldByName('Amount').AsCurrency * 2;
end;

procedure TMemCalcTests.AddPersistent(AClass: TFieldClass; const AName: string; AKind: TFieldKind; ASize: Integer);
begin
  var Field := AClass.Create(FTable);
  Field.FieldName := AName;
  Field.FieldKind := AKind;
  if ASize > 0 then
    Field.Size := ASize;

  Field.DataSet := FTable;
end;

procedure TMemCalcTests.Calc_EachRow;
begin
  Fill;
  FTable.Close;
  AddPersistent(TIntegerField, 'Id', fkData);
  AddPersistent(TCurrencyField, 'Amount', fkData);
  AddPersistent(TCurrencyField, 'Total', fkCalculated);
  FTable.OnCalcFields := CalcDouble;
  FTable.Open;
  while not FTable.Eof do
  begin
    Chk.IsTrue(FTable.FieldByName('Total').AsCurrency = FTable.FieldByName('Amount').AsCurrency * 2);
    FTable.Next;
  end;
end;

procedure TMemCalcTests.Calc_WhileEditing;
begin
  Calc_EachRow;
  FTable.First;
  FTable.Edit;
  FTable.FieldByName('Amount').AsCurrency := 7;
  Chk.AreEqual(14, FTable.FieldByName('Total').AsInteger, 'before the post');
  FTable.Post;
  Chk.AreEqual(14, FTable.FieldByName('Total').AsInteger, 'after the post');
end;

procedure TMemCalcTests.Calc_WhileInserting;
begin
  Calc_EachRow;
  FTable.Append;
  FTable.FieldByName('Amount').AsCurrency := 7;
  Chk.AreEqual(14, FTable.FieldByName('Total').AsInteger, 'before the post');
  FTable.Post;
  Chk.AreEqual(14, FTable.FieldByName('Total').AsInteger, 'after the post');
end;

procedure TMemCalcTests.Lookup_EachRow;
begin
  Fill;
  FNames := TMemoryDataSet.Create(nil);
  FNames.AddField('Code', ftInteger);
  FNames.AddField('Title', ftWideString, 20);
  FNames.Open;
  FNames.AppendRow([1, 'one']);
  FNames.AppendRow([3, 'three']);

  FTable.Close;
  AddPersistent(TIntegerField, 'Id', fkData);
  AddPersistent(TWideStringField, 'Title', fkLookup, 20);
  var Title := FTable.FieldByName('Title');
  Title.LookupDataSet := FNames;
  Title.LookupKeyFields := 'Code';
  Title.LookupResultField := 'Title';
  Title.KeyFields := 'Id';
  FTable.Open;
  Chk.AreEqual('three', Title.AsString);
  FTable.Next;
  Chk.AreEqual('one', Title.AsString);
  FTable.Next;
  Chk.IsTrue(Title.IsNull);

  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 3;
  Chk.AreEqual('three', Title.AsString, 'while editing');
  FTable.Post;
end;

{ TMemSumTests }

procedure TMemSumTests.Sum_Amounts;
begin
  Add(1, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant));
  Add(2, 'x', StrToCurr('0.0001', TFormatSettings.Invariant));
  Add(3, 'x', StrToCurr('0.0001', TFormatSettings.Invariant));
  var Total: Currency := FTable.Aggregate(akSum, 'Amount');
  Chk.AreEqual('900719925474099.2503', CurrToStr(Total, TFormatSettings.Invariant));
end;

procedure TMemSumTests.Sum_LargeIntegers;
begin
  Add(1, 'x', 0, 9007199254740992);
  Add(2, 'x', 0, 1);
  Add(3, 'x', 0, 1);
  Add(4, 'x', 0, 1);
  Chk.AreEqual(Int64(9007199254740995), Int64(FTable.Aggregate(akSum, 'Big')));
end;

procedure TMemSumTests.Sum_Decimals;
begin
  FTable.Close;
  FTable.AddField('Price', ftFMTBcd, 4);
  FTable.Open;
  FTable.AppendRow([1, 'x', 0, 0, '123456789012345.67']);
  for var I := 1 to 10 do
    FTable.AppendRow([I, 'x', 0, 0, '0.01']);

  var Total: Currency := FTable.Aggregate(akSum, 'Price');
  Chk.AreEqual('123456789012345.77', CurrToStr(Total, TFormatSettings.Invariant));
end;

procedure TMemSumTests.Sum_DecimalsBeyondAnAmount;
begin
  FTable.Close;
  FTable.AddField('Price', ftFMTBcd, 6);
  FTable.Open;
  FTable.AppendRow([1, 'x', 0, 0, '12345678901234567890.123456']);
  FTable.AppendRow([2, 'x', 0, 0, '0.000001']);
  Chk.AreEqual('12345678901234567890.123457', VarToStr(FTable.Aggregate(akSum, 'Price')));
end;

procedure TMemSumTests.MinMax_LargeIntegers;
begin
  Add(1, 'x', 0, 9007199254740993);
  Add(2, 'x', 0, 9007199254740992);
  Add(3, 'x', 0, 9007199254740994);
  Chk.AreEqual(Int64(9007199254740992), Int64(FTable.Aggregate(akMin, 'Big')));
  Chk.AreEqual(Int64(9007199254740994), Int64(FTable.Aggregate(akMax, 'Big')));
end;

procedure TMemSumTests.Groups_AddAmounts;
begin
  Add(1, 'a', StrToCurr('900719925474099.2501', TFormatSettings.Invariant));
  Add(2, 'b', 5);
  Add(3, 'a', StrToCurr('0.0001', TFormatSettings.Invariant));
  FTable.IndexFieldNames := 'Name';
  var Item := FTable.Aggregates.Add;
  Item.Name := 'Total';
  Item.FieldName := 'Amount';
  Item.Kind := akSum;
  Item.GroupingLevel := 1;
  FTable.AggregatesActive := True;
  FTable.First;
  var Total: Currency := FTable.AggregateValue('Total');
  Chk.AreEqual('900719925474099.2502', CurrToStr(Total, TFormatSettings.Invariant));
end;

{ TMemCloneTests }

procedure TMemCloneTests.Clone_SeesTheEdit;
begin
  Fill;
  var Second := FTable.CloneCursor;
  try
    FTable.Edit;
    FTable.FieldByName('Name').AsString := 'plum';
    FTable.Post;
    Second.First;
    Chk.AreEqual('plum', Second.FieldByName('Name').AsString);
    Second.Delete;
    Chk.AreEqual('1,2,4', Ids);
  finally
    Second.Free;
  end;
end;

procedure TMemCloneTests.Clone_HasItsOwnOrder;
begin
  Fill;
  var Second := FTable.CloneCursor;
  try
    Second.IndexFieldNames := 'Id';
    Chk.AreEqual('1,2,3,4', Ids(Second));
    Chk.AreEqual('3,1,2,4', Ids);
  finally
    Second.Free;
  end;
end;

procedure TMemCloneTests.Clone_OutlivesTheSource;
begin
  Fill;
  var Second := FTable.CloneCursor;
  try
    FreeAndNil(FTable);
    Chk.IsFalse(Second.Active);
    Chk.AreEqual(0, Second.RecordCount);
  finally
    Second.Free;
  end;
end;

initialization
  RegisterTests([TMemEditTests, TMemOrderTests, TMemFilterTests, TMemBookmarkTests, TMemChangeTests, TMemFileTests,
    TMemDetailTests, TMemCalcTests, TMemSumTests, TMemCloneTests]);

end.
