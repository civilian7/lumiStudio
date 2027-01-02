/// <summary>Search by key in the current index, and emptying or deleting the table.</summary>
unit MemKeyTests;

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
  MemDataSetTests;
{$ENDREGION}

type
  TMemKeyTests = class(TMemDataSetTestCase)
  private
    procedure FillNames;
    { FindKey, then the row it stands on, or '-' }
    function Found(const AKey: array of const): string;
    { FindNearest, then the row it stands on }
    function Nearest(const AKey: array of const): string;
  published
    procedure FindKey_Integer;
    procedure FindKey_NotFoundStays;
    procedure FindKey_Descending;
    procedure FindKey_CaseAsTheIndexSays;
    procedure FindKey_Null;
    procedure FindKey_LeadingFieldsOnly;
    procedure FindKey_FirstOfEqualRows;
    procedure FindKey_LargeNumbers;
    procedure FindKey_WrongUse;
    procedure FindKey_InAFilteredView;
    procedure FindKey_PostsTheEditFirst;
    procedure FindNearest_Between;
    procedure FindNearest_Descending;
    procedure SetKey_GotoKey;
    procedure SetKey_OnlyWhatIsGiven;
    procedure SetKey_KeyFieldCount;
    procedure SetKey_OtherFieldRefused;
    procedure SetKey_CancelPutsBack;
    procedure SetKey_MoveEndsIt;
    procedure EditKey_KeepsTheValues;
    procedure GotoNearest_Exclusive;
    procedure FindKey_AgreesWithLocate;
    procedure Locate_AfterAnEditThatMovesTheRow;
  end;

  TMemUniqueTests = class(TMemDataSetTestCase)
  private
    { the message of the EDuplicateKey, '' when there is none }
    function Refused(const AAction: TProc): string;
    procedure MakeUnique(const AFields: string = 'Id'; AOptions: TIndexOptions = [ixUnique]);
  published
    procedure Append_IsRefusedAndStaysEditing;
    procedure Edit_IsRefused;
    procedure Edit_OwnValueIsNoDuplicate;
    procedure Message_NamesIndexAndValues;
    procedure SeveralFields;
    procedure Null_IsNotCompared;
    procedure CaseAsTheIndexSays;
    procedure Primary_IsUniqueToo;
    procedure Numbers_AreComparedByValue;
    procedure Deleted_FreesTheValue;
    procedure Hidden_IsCompared;
    procedure Undo_Revert_Cancel;
    procedure AddIndex_OverDuplicates;
    procedure Open_OverDuplicates;
    procedure Clone_IsRefusedToo;
    procedure Load_Replacing;
    procedure Load_Appending;
    procedure LoadStream;
    procedure DroppedIndex_IsForgotten;
    procedure ManyRows_AreFast;
  end;

  TMemCopyTests = class(TMemDataSetTestCase)
  private
    FSource: TMemoryDataSet;
    function Names: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Append_IsLikeTyping;
    procedure Append_OtherNames;
    procedure Append_SourceFilterAndPlaces;
    procedure Append_WrongUse;
    procedure Append_ValueThatDoesNotFit;
    procedure Append_ExactAmounts;
    procedure Append_StopsAtTheUniqueIndex;
    procedure Append_ManyRows;
    procedure Update_ChangesAndAppends;
    procedure Update_OnlyExisting;
    procedure Update_SameValuesAreLeftAlone;
    procedure Update_HiddenRows;
    procedure Update_AmbiguousChangesNothing;
    procedure Update_NullKey;
  end;

  TMemEmptyTests = class(TMemDataSetTestCase)
  published
    procedure Empty_KeepsTheRest;
    procedure Empty_ClearsTheLog;
    procedure Empty_NumbersGoOn;
    procedure Empty_WhileEditing;
    procedure Empty_HiddenRowsToo;
    procedure Empty_ClonesSeeIt;
    procedure Delete_ClosesIt;
    procedure Delete_LeavesTheDefinitions;
  end;

implementation

{ TMemKeyTests }

procedure TMemKeyTests.FillNames;
begin
  Add(1, 'b', 10);
  Add(2, 'a', 20);
  Add(3, 'B', 30);
  Add(4, 'b', 20);
  Add(5, 'd', 10);
  FTable.AppendRow([6, Null, 60, Null]);
end;

function TMemKeyTests.Found(const AKey: array of const): string;
begin
  Result := if FTable.FindKey(AKey) then FTable.FieldByName('Id').AsString else '-';
end;

function TMemKeyTests.Nearest(const AKey: array of const): string;
begin
  FTable.FindNearest(AKey);
  Result := FTable.FieldByName('Id').AsString;
end;

procedure TMemKeyTests.FindKey_Integer;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  Chk.AreEqual('3', Found([3]));
  Chk.AreEqual('1', Found([1]));
  Chk.AreEqual('4', Found(['4']), 'a number written as text');
  Chk.AreEqual('-', Found([0]));
  Chk.AreEqual('-', Found([5]));
  Chk.AreEqual('-', Found([2.5]));
end;

procedure TMemKeyTests.FindKey_NotFoundStays;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.Locate('Id', 2, []);
  Chk.AreEqual('-', Found([9]));
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.IsTrue(FTable.State = dsBrowse);
end;

procedure TMemKeyTests.FindKey_Descending;
begin
  Fill;
  FTable.IndexFieldNames := 'Id DESC';
  for var I := 1 to 4 do
    Chk.AreEqual(IntToStr(I), Found([I]));

  Chk.AreEqual('-', Found([5]));
end;

procedure TMemKeyTests.FindKey_CaseAsTheIndexSays;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name';
  Chk.AreEqual('3', Found(['B']));
  Chk.AreEqual('-', Found(['A']));
  FTable.IndexFieldNames := 'Name CIS';
  Chk.AreEqual('1', Found(['B']));
  Chk.AreEqual('2', Found(['A']));
end;

procedure TMemKeyTests.FindKey_Null;
begin
  FillNames;
  FTable.AppendRow([7, '', 70, Null]);
  FTable.IndexFieldNames := 'Name';
  Chk.AreEqual('6', Found([Null]));
  Chk.AreEqual('7', Found(['']), 'an empty text is not null');
  FTable.IndexFieldNames := 'Name DESC';
  Chk.AreEqual('6', Found([Null]));
end;

procedure TMemKeyTests.FindKey_LeadingFieldsOnly;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name;Amount DESC';
  Chk.AreEqual('4', Found(['b']));
  Chk.AreEqual('1', Found(['b', 10]));
  Chk.AreEqual('-', Found(['b', 15]));
  Chk.AreEqual('-', Found(['c']));
end;

procedure TMemKeyTests.FindKey_FirstOfEqualRows;
begin
  for var I := 1 to 50 do
    Add(I, 'same', I div 10);

  FTable.IndexFieldNames := 'Amount';
  Chk.AreEqual('20', Found([2]));
  FTable.IndexFieldNames := 'Name';
  Chk.AreEqual('1', Found(['same']));
end;

procedure TMemKeyTests.FindKey_LargeNumbers;
begin
  Add(1, 'x', StrToCurr('900719925474099.2501', TFormatSettings.Invariant), 9007199254740992);
  Add(2, 'x', StrToCurr('900719925474099.2502', TFormatSettings.Invariant), 9007199254740993);
  FTable.IndexFieldNames := 'Big';
  Chk.AreEqual('2', Found([Int64(9007199254740993)]));
  FTable.IndexFieldNames := 'Amount';
  Chk.AreEqual('2', Found([StrToCurr('900719925474099.2502', TFormatSettings.Invariant)]));
end;

procedure TMemKeyTests.FindKey_WrongUse;
begin
  Fill;
  Chk.WillRaise(procedure begin FTable.FindKey([1]); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.SetKey; end, EDatabaseError);
  FTable.IndexFieldNames := 'Id';
  Chk.WillRaise(procedure begin FTable.FindKey([1, 2]); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FindKey([]); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.FindNearest(['abc']); end, EVariantError);
  Chk.WillRaise(procedure begin FTable.GotoKey; end, EDatabaseError);
end;

procedure TMemKeyTests.FindKey_InAFilteredView;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.Filter := 'Id <> 2';
  FTable.Filtered := True;
  Chk.AreEqual('-', Found([2]));
  Chk.AreEqual('3', Nearest([2]));
  FTable.Filter := 'Id = 9';
  Chk.AreEqual('-', Found([2]));
  FTable.FindNearest([2]);
  Chk.IsTrue(FTable.IsEmpty);
end;

procedure TMemKeyTests.FindKey_PostsTheEditFirst;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.First;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 9;
  Chk.AreEqual('9', Found([9]));
  Chk.AreEqual('2,3,4,9', Ids);
end;

procedure TMemKeyTests.FindNearest_Between;
begin
  Fill;
  FTable.IndexFieldNames := 'Amount';
  Chk.AreEqual('1', Nearest([1]));
  Chk.AreEqual('2', Nearest([15]));
  Chk.AreEqual('2', Nearest([20]));
  Chk.AreEqual('4', Nearest([99]), 'past the end: the last row');
end;

procedure TMemKeyTests.FindNearest_Descending;
begin
  Fill;
  FTable.IndexFieldNames := 'Amount DESC';
  Chk.AreEqual('4', Nearest([99]));
  Chk.AreEqual('2', Nearest([25]));
  Chk.AreEqual('1', Nearest([1]), 'past the end: the last row');
end;

procedure TMemKeyTests.SetKey_GotoKey;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name;Amount';
  FTable.SetKey;
  Chk.IsTrue(FTable.State = dsSetKey);
  Chk.IsTrue(FTable.FieldByName('Name').IsNull);
  FTable.FieldByName('Name').AsString := 'b';
  FTable.FieldByName('Amount').AsCurrency := 20;
  Chk.AreEqual('b', FTable.FieldByName('Name').AsString);
  Chk.IsTrue(FTable.GotoKey);
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual(4, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemKeyTests.SetKey_OnlyWhatIsGiven;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name;Amount';
  FTable.SetKey;
  FTable.FieldByName('Name').AsString := 'b';
  Chk.IsTrue(FTable.GotoKey);
  Chk.AreEqual(1, FTable.FieldByName('Id').AsInteger);
  FTable.SetKey;
  FTable.FieldByName('Name').AsString := 'b';
  FTable.FieldByName('Amount').Clear;
  Chk.IsFalse(FTable.GotoKey, 'a null that was given is looked for');
end;

procedure TMemKeyTests.SetKey_KeyFieldCount;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name;Amount';
  FTable.SetKey;
  FTable.FieldByName('Name').AsString := 'b';
  FTable.FieldByName('Amount').AsCurrency := 99;
  Chk.IsFalse(FTable.GotoKey);
  FTable.KeyFieldCount := 1;
  Chk.IsTrue(FTable.GotoKey);
  Chk.AreEqual(1, FTable.FieldByName('Id').AsInteger);
  FTable.KeyFieldCount := 3;
  Chk.WillRaise(procedure begin FTable.GotoKey; end, EDatabaseError);
end;

procedure TMemKeyTests.SetKey_OtherFieldRefused;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.SetKey;
  Chk.WillRaise(procedure begin FTable.FieldByName('Name').AsString := 'x'; end, EDatabaseError);
  FTable.Cancel;
  Chk.IsFalse(FTable.FieldByName('Name').IsNull);
end;

procedure TMemKeyTests.SetKey_CancelPutsBack;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.SetKey;
  FTable.FieldByName('Id').AsInteger := 2;
  FTable.Post;
  Chk.IsTrue(FTable.State = dsBrowse);
  FTable.EditKey;
  FTable.FieldByName('Id').AsInteger := 3;
  FTable.Cancel;
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.IsTrue(FTable.GotoKey);
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemKeyTests.SetKey_MoveEndsIt;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.SetKey;
  FTable.FieldByName('Id').AsInteger := 2;
  FTable.Last;
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual(4, FTable.FieldByName('Id').AsInteger);
  FTable.SetKey;
  FTable.IndexFieldNames := 'Name';
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual('4,1,2,3', Ids);
end;

procedure TMemKeyTests.EditKey_KeepsTheValues;
begin
  FillNames;
  FTable.IndexFieldNames := 'Name;Amount';
  Chk.IsTrue(FTable.FindKey(['b', 10]));
  FTable.EditKey;
  Chk.AreEqual('b', FTable.FieldByName('Name').AsString);
  FTable.FieldByName('Amount').AsCurrency := 20;
  Chk.IsTrue(FTable.GotoKey);
  Chk.AreEqual(4, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemKeyTests.GotoNearest_Exclusive;
begin
  Fill;
  FTable.IndexFieldNames := 'Amount';
  FTable.SetKey;
  FTable.FieldByName('Amount').AsCurrency := 20;
  FTable.KeyExclusive := True;
  FTable.GotoNearest;
  Chk.AreEqual(3, FTable.FieldByName('Id').AsInteger);
  FTable.SetKey;
  FTable.FieldByName('Amount').AsCurrency := 20;
  FTable.GotoNearest;
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
end;

{ the same rows as a search through all of them, in every kind of index }
procedure TMemKeyTests.FindKey_AgreesWithLocate;
begin
  RandSeed := 7;
  for var I := 1 to 300 do
  begin
    var Name: Variant := if Random(9) = 0 then Null else string(Chr(Ord('a') + Random(6) - 32 * Random(2)));
    FTable.AppendRow([I, Name, Random(12), Null]);
  end;

  for var Order in ['Name;Amount', 'Name DESC;Amount', 'Amount;Name', 'Amount DESC;Name DESC'] do
  begin
    FTable.IndexFieldNames := Order;
    for var I := 1 to 200 do
    begin
      var Name: Variant := if Random(9) = 0 then Null else string(Chr(Ord('a') + Random(6) - 32 * Random(2)));
      var Amount := Random(12);
      var Expected := if FTable.Locate('Name;Amount', VarArrayOf([Name, Amount]), []) then FTable.FieldByName('Id').AsString else '-';
      var Actual := if Order.StartsWith('Name') then Found([Name, Amount]) else Found([Amount, Name]);
      Chk.AreEqual(Expected, Actual, Order + ': ' + VarToStr(Name) + ' ' + IntToStr(Amount));
    end;
  end;
end;

procedure TMemKeyTests.Locate_AfterAnEditThatMovesTheRow;
begin
  Fill;
  FTable.IndexFieldNames := 'Id';
  FTable.First;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 9;
  Chk.IsTrue(FTable.Locate('Id', 3, []));
  Chk.AreEqual(3, FTable.FieldByName('Id').AsInteger);
end;

{ TMemEmptyTests }

procedure TMemEmptyTests.Empty_KeepsTheRest;
begin
  Fill;
  FTable.AddIndex('ByName', 'Name', []);
  FTable.IndexName := 'ByName';
  FTable.Filter := 'Id > 1';
  FTable.Filtered := True;
  FTable.EmptyTable;
  Chk.IsTrue(FTable.Active);
  Chk.IsTrue(FTable.IsEmpty);
  Chk.IsTrue(FTable.Bof and FTable.Eof);
  Chk.AreEqual('ByName', FTable.IndexName);
  Chk.AreEqual(4, FTable.FieldCount);
  Add(3, 'b', 0);
  Add(1, 'a', 0);
  Add(2, 'a', 0);
  Chk.AreEqual('2,3', Ids);
end;

procedure TMemEmptyTests.Empty_ClearsTheLog;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.Post;
  FTable.EmptyTable;
  Chk.AreEqual(0, FTable.ChangeCount);
  Chk.AreEqual(0, Length(FTable.BuildDelta));
  FTable.CancelUpdates;
  Chk.IsTrue(FTable.IsEmpty, 'the rows do not come back');
  FTable.AppendRecord([9, 'new', 0, 0]);
  Chk.AreEqual(1, FTable.ChangeCount);
end;

procedure TMemEmptyTests.Empty_NumbersGoOn;
begin
  FTable.Close;
  FTable.AddField('No', ftAutoInc);
  FTable.Open;
  FTable.AppendRow([1, 'a', 0, 0, Null]);
  FTable.AppendRow([2, 'a', 0, 0, Null]);
  FTable.EmptyTable;
  FTable.AppendRow([3, 'a', 0, 0, Null]);
  Chk.AreEqual(3, FTable.FieldByName('No').AsInteger);
end;

procedure TMemEmptyTests.Empty_WhileEditing;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.EmptyTable;
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.IsTrue(FTable.IsEmpty);
end;

procedure TMemEmptyTests.Empty_HiddenRowsToo;
begin
  Fill;
  FTable.Filter := 'Id = 1';
  FTable.Filtered := True;
  FTable.EmptyTable;
  FTable.Filtered := False;
  Chk.IsTrue(FTable.IsEmpty);
end;

procedure TMemEmptyTests.Empty_ClonesSeeIt;
begin
  Fill;
  var Clone := FTable.CloneCursor;
  try
    Chk.AreEqual(4, Clone.RecordCount);
    FTable.EmptyTable;
    Chk.AreEqual(0, Clone.RecordCount);
    Chk.IsTrue(Clone.FieldByName('Id').IsNull);
  finally
    Clone.Free;
  end;
end;

procedure TMemEmptyTests.Delete_ClosesIt;
begin
  Fill;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'plum';
  FTable.DeleteTable;
  Chk.IsFalse(FTable.Active);
  Chk.AreEqual(0, FTable.ChangeCount);
  FTable.AddField('Other', ftInteger);
  FTable.Open;
  Chk.AreEqual(1, FTable.FieldCount);
  Chk.IsTrue(FTable.IsEmpty);
end;

procedure TMemEmptyTests.Delete_LeavesTheDefinitions;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.FieldDefs.Add('No', ftAutoInc);
    Table.FieldDefs.Add('Name', ftWideString, 20);
    Table.CreateTable;
    Table.Open;
    Table.AppendRow([Null, 'a']);
    Table.Close;
    Table.DeleteTable;
    Table.Open;
    Chk.IsTrue(Table.IsEmpty);
    Table.AppendRow([Null, 'b']);
    Chk.AreEqual('b', Table.FieldByName('Name').AsString);
    Chk.AreEqual(1, Table.FieldByName('No').AsInteger);
  finally
    Table.Free;
  end;
end;

{ TMemUniqueTests }

function TMemUniqueTests.Refused(const AAction: TProc): string;
begin
  Result := '';
  try
    AAction();
  except
    on E: EDuplicateKey do
      Result := E.Message;
  end;
end;

procedure TMemUniqueTests.MakeUnique(const AFields: string; AOptions: TIndexOptions);
begin
  FTable.AddIndex('ByKey', AFields, AOptions);
end;

procedure TMemUniqueTests.Append_IsRefusedAndStaysEditing;
begin
  Fill;
  MakeUnique;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 2;
  Chk.IsTrue(Refused(procedure begin FTable.Post; end) <> '');
  Chk.IsTrue(FTable.State = dsInsert);
  Chk.AreEqual(4, FTable.RecordCount);
  FTable.FieldByName('Id').AsInteger := 5;
  FTable.Post;
  Chk.AreEqual('3,1,2,4,5', Ids);
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([5, 'x', 0, 0]); end) <> '');
  Chk.AreEqual(5, FTable.RecordCount);
end;

procedure TMemUniqueTests.Edit_IsRefused;
begin
  Fill;
  MakeUnique;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 1;
  Chk.IsTrue(Refused(procedure begin FTable.Post; end) <> '');
  Chk.IsTrue(FTable.State = dsEdit);
  FTable.Cancel;
  Chk.AreEqual('3,1,2,4', Ids);
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemUniqueTests.Edit_OwnValueIsNoDuplicate;
begin
  Fill;
  MakeUnique;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 3;
  FTable.FieldByName('Name').AsString := 'x';
  FTable.Post;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 7;
  FTable.Post;
  FTable.AppendRow([3, 'freed', 0, 0]);
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([7, 'x', 0, 0]); end) <> '');
  Chk.AreEqual('7,1,2,4,3', Ids);
end;

procedure TMemUniqueTests.Message_NamesIndexAndValues;
begin
  Fill;
  MakeUnique('Name;Id');
  var Text := Refused(procedure begin FTable.AppendRow([1, 'Apple', 0, 0]); end);
  Chk.IsTrue(Text.Contains('ByKey') and Text.Contains('Name = Apple, Id = 1'), Text);
end;

procedure TMemUniqueTests.SeveralFields;
begin
  MakeUnique('Name;Id');
  Add(1, 'a', 0);
  Add(2, 'a', 0);
  Add(1, 'b', 0);
  { the values do not run into each other }
  Add(11, 'c', 0);
  Add(1, 'c1', 0);
  Chk.IsTrue(Refused(procedure begin Add(2, 'a', 9); end) <> '');
  Chk.AreEqual(5, FTable.RecordCount);
end;

procedure TMemUniqueTests.Null_IsNotCompared;
begin
  MakeUnique('Name');
  Add(1, '', 0);
  Add(2, '', 0);
  Add(3, 'a', 0);
  Chk.IsTrue(Refused(procedure begin Add(4, 'a', 0); end) <> '');
  Chk.AreEqual(3, FTable.RecordCount);
end;

procedure TMemUniqueTests.CaseAsTheIndexSays;
begin
  MakeUnique('Name');
  Add(1, 'a', 0);
  Add(2, 'A', 0);
  FTable.EmptyTable;
  FTable.IndexDefs.Clear;
  MakeUnique('Name', [ixUnique, ixCaseInsensitive]);
  Add(1, 'a', 0);
  Chk.IsTrue(Refused(procedure begin Add(2, 'A', 0); end) <> '');
end;

procedure TMemUniqueTests.Primary_IsUniqueToo;
begin
  MakeUnique('Id', [ixPrimary]);
  Add(1, 'a', 0);
  Chk.IsTrue(Refused(procedure begin Add(1, 'b', 0); end) <> '');
end;

procedure TMemUniqueTests.Numbers_AreComparedByValue;
begin
  FTable.Close;
  FTable.AddField('Rate', ftFloat);
  FTable.AddField('Exact', ftFmtBCD, 4);
  FTable.Open;
  FTable.AddIndex('ByRate', 'Rate', [ixUnique]);
  FTable.AddIndex('ByExact', 'Exact', [ixUnique]);
  var Tenth: Currency := 0.1;
  FTable.AppendRow([1, 'a', 0, 0, 0.1, '1.50']);
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([2, 'b', 0, 0, Tenth, '2']); end) <> '', 'rate');
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([2, 'b', 0, 0, 0.2, '1.5']); end) <> '', 'exact');
  FTable.AppendRow([2, 'b', 0, 0, 0.1 + 1E-12, '15']);
  Chk.AreEqual(2, FTable.RecordCount);
end;

procedure TMemUniqueTests.Deleted_FreesTheValue;
begin
  Fill;
  MakeUnique;
  FTable.Delete;
  FTable.AppendRow([3, 'again', 0, 0]);
  FTable.LogChanges := False;
  FTable.First;
  FTable.Delete;
  FTable.AppendRow([1, 'again', 0, 0]);
  Chk.AreEqual('2,4,3,1', Ids);
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([3, 'x', 0, 0]); end) <> '');
end;

procedure TMemUniqueTests.Hidden_IsCompared;
begin
  Fill;
  MakeUnique;
  FTable.Filter := 'Id = 1';
  FTable.Filtered := True;
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([2, 'x', 0, 0]); end) <> '');
end;

procedure TMemUniqueTests.Undo_Revert_Cancel;
begin
  Fill;
  MakeUnique;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 9;
  FTable.Post;
  FTable.UndoLastChange(True);
  Chk.IsTrue(Refused(procedure begin FTable.AppendRow([3, 'x', 0, 0]); end) <> '', 'undone');
  FTable.AppendRow([9, 'x', 0, 0]);

  FTable.First;
  FTable.Edit;
  FTable.FieldByName('Id').AsInteger := 10;
  FTable.Post;
  FTable.AppendRow([3, 'took its value', 0, 0]);
  FTable.First;
  Chk.IsTrue(Refused(procedure begin FTable.RevertCurrentRecord; end) <> '', 'reverted');
  Chk.AreEqual(10, FTable.FieldByName('Id').AsInteger);
end;

procedure TMemUniqueTests.AddIndex_OverDuplicates;
begin
  Fill;
  Add(2, 'twice', 0);
  var Text := Refused(procedure begin MakeUnique; end);
  Chk.IsTrue(Text.Contains('Id = 2'), Text);
  Chk.AreEqual(0, FTable.IndexDefs.Count);
  FTable.AddIndex('Plain', 'Id', []);
end;

procedure TMemUniqueTests.Open_OverDuplicates;
begin
  Fill;
  Add(2, 'twice', 0);
  FTable.Close;
  var Def := FTable.IndexDefs.AddIndexDef;
  Def.Name := 'ByKey';
  Def.Fields := 'Id';
  Def.Options := [ixUnique];
  Chk.IsTrue(Refused(procedure begin FTable.Open; end) <> '');
  Chk.IsFalse(FTable.Active);
  FTable.IndexDefs.Clear;
  FTable.Open;
  Chk.AreEqual(5, FTable.RecordCount);
end;

procedure TMemUniqueTests.Clone_IsRefusedToo;
begin
  Fill;
  MakeUnique;
  var Clone := FTable.CloneCursor;
  try
    Clone.Append;
    Clone.FieldByName('Id').AsInteger := 1;
    Chk.IsTrue(Refused(procedure begin Clone.Post; end) <> '');
    Clone.FieldByName('Id').AsInteger := 8;
    Clone.Post;
    Chk.IsTrue(Refused(procedure begin FTable.AppendRow([8, 'x', 0, 0]); end) <> '');
  finally
    Clone.Free;
  end;
end;

procedure TMemUniqueTests.Load_Replacing;
begin
  Fill;
  Add(1, 'twice', 0);
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Id', ftInteger);
    Other.AddField('Name', ftWideString, 20);
    Other.AddIndex('ByKey', 'Id', [ixUnique]);
    Other.Open;
    Other.AppendRow([77, 'before']);
    Chk.IsTrue(Refused(procedure begin Other.LoadFromDataSet(FTable, [loData]); end) <> '');
    Chk.AreEqual(0, Other.RecordCount);

    var Stream := TMemoryStream.Create;
    try
      FTable.SaveToJSONStream(Stream);
      Stream.Position := 0;
      Chk.IsTrue(Refused(procedure begin Other.LoadFromJSONStream(Stream); end) <> '', 'json');
      Other.Open;
      Chk.AreEqual(0, Other.RecordCount);
      Stream.Clear;
      FTable.SaveToCSVStream(Stream);
      Stream.Position := 0;
      Chk.IsTrue(Refused(procedure begin Other.LoadFromCSVStream(Stream); end) <> '', 'csv');
      Other.Open;
      Chk.AreEqual(0, Other.RecordCount);
    finally
      Stream.Free;
    end;
  finally
    Other.Free;
  end;
end;

procedure TMemUniqueTests.Load_Appending;
begin
  Fill;
  var Other := TMemoryDataSet.Create(nil);
  try
    Other.AddField('Id', ftInteger);
    Other.AddField('Name', ftWideString, 20);
    Other.AddIndex('ByKey', 'Id', [ixUnique]);
    Other.Open;
    Other.AppendRow([2, 'before']);
    Other.Edit;
    Other.FieldByName('Name').AsString := 'edited';
    Other.Post;
    Chk.IsTrue(Refused(procedure begin Other.LoadFromDataSet(FTable, [loData, loAppend, loAsInserted]); end) <> '');
    Chk.AreEqual('2', Ids(Other));
    Chk.AreEqual(1, Other.ChangeCount);
    Other.UndoLastChange(True);
    Chk.AreEqual('before', Other.FieldByName('Name').AsString);
    Other.Edit;
    Other.FieldByName('Id').AsInteger := 5;
    Other.Post;
    Other.LoadFromDataSet(FTable, [loData, loAppend]);
    Chk.AreEqual('5,3,1,2,4', Ids(Other));
  finally
    Other.Free;
  end;
end;

procedure TMemUniqueTests.LoadStream;
begin
  Fill;
  Add(1, 'twice', 0);
  var Other := TMemoryDataSet.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    FTable.SaveToStream(Stream);
    Stream.Position := 0;
    Other.AddField('Id', ftInteger);
    Other.AddIndex('ByKey', 'Id', [ixUnique]);
    Chk.IsTrue(Refused(procedure begin Other.LoadFromStream(Stream); end) <> '');
    Other.Open;
    Chk.AreEqual(0, Other.RecordCount);
  finally
    Stream.Free;
    Other.Free;
  end;
end;

procedure TMemUniqueTests.DroppedIndex_IsForgotten;
begin
  Fill;
  MakeUnique;
  FTable.AppendRow([5, 'x', 0, 0]);
  FTable.IndexDefs.Clear;
  FTable.AppendRow([5, 'y', 0, 0]);
  Chk.AreEqual(6, FTable.RecordCount);
end;

{ the rows are not read again for every row that is added }
procedure TMemUniqueTests.ManyRows_AreFast;
const
  RowCount = 50000;
begin
  MakeUnique;
  var Started := TThread.GetTickCount64;
  FTable.DisableControls;
  for var I := 1 to RowCount do
  begin
    FTable.Append;
    FTable.FieldByName('Id').AsInteger := I;
    FTable.Post;
  end;

  FTable.EnableControls;
  Chk.IsTrue(TThread.GetTickCount64 - Started < 5000, IntToStr(TThread.GetTickCount64 - Started) + ' ms');
end;

{ TMemCopyTests }

procedure TMemCopyTests.SetUp;
begin
  inherited;
  FSource := TMemoryDataSet.Create(nil);
  FSource.Name := 'Source';
  FSource.AddField('Name', ftWideString, 50);
  FSource.AddField('Id', ftLargeint);
  FSource.AddField('Price', ftFmtBCD, 8);
  FSource.Open;
  FSource.AppendRow(['two', 2, '20.5']);
  FSource.AppendRow(['five', 5, '50']);
  FSource.First;
end;

procedure TMemCopyTests.TearDown;
begin
  FreeAndNil(FSource);
  inherited;
end;

function TMemCopyTests.Names: string;
begin
  Result := '';
  FTable.First;
  while not FTable.Eof do
  begin
    Result := Result + FTable.FieldByName('Id').AsString + FTable.FieldByName('Name').AsString + ' ';
    FTable.Next;
  end;
end;

procedure TMemCopyTests.Append_IsLikeTyping;
begin
  Fill;
  FTable.AddField('No', ftAutoInc);
  Chk.AreEqual(2, FTable.AppendRowsFrom(FSource));
  Chk.AreEqual(2, FTable.ChangeCount);
  Chk.AreEqual('3cherry 1Apple 2banana 4 2two 5five ', Names);
  FTable.Last;
  Chk.IsTrue(FTable.FieldByName('Amount').IsNull);
  Chk.IsTrue(FTable.FieldByName('No').AsInteger > 0);
end;

procedure TMemCopyTests.Append_OtherNames;
begin
  Chk.AreEqual(2, FTable.AppendRowsFrom(FSource, 'Id; Amount = Price'));
  FTable.First;
  Chk.IsTrue(FTable.FieldByName('Name').IsNull);
  Chk.IsTrue(FTable.FieldByName('Amount').AsCurrency = 20.5);
end;

procedure TMemCopyTests.Append_SourceFilterAndPlaces;
begin
  Fill;
  FTable.Next;
  FTable.Filter := 'Id < 5';
  FTable.Filtered := True;
  FTable.Locate('Id', 2, []);
  FSource.Last;
  FSource.Filter := 'Id = 5';
  FSource.Filtered := True;
  Chk.AreEqual(1, FTable.AppendRowsFrom(FSource));
  Chk.AreEqual(2, FTable.FieldByName('Id').AsInteger);
  Chk.AreEqual(5, FSource.FieldByName('Id').AsInteger);
  Chk.AreEqual('3,1,2,4', Ids);
  FTable.Filtered := False;
  Chk.AreEqual('3,1,2,4,5', Ids);
end;

procedure TMemCopyTests.Append_WrongUse;
begin
  Fill;
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(nil); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FTable); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource, 'Id;Nothing'); end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.UpdateRowsFrom(FSource, ''); end, EDatabaseError);
  var Clone := FTable.CloneCursor;
  try
    Chk.WillRaise(procedure begin FTable.AppendRowsFrom(Clone); end, EDatabaseError);
  finally
    Clone.Free;
  end;

  Chk.AreEqual(4, FTable.RecordCount);
end;

procedure TMemCopyTests.Append_ValueThatDoesNotFit;
begin
  FSource.EmptyTable;
  FSource.AppendRow([StringOfChar('x', 21), 1, Null]);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource); end, EDatabaseError, 'text');
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource, 'Name'); end, EDatabaseError, 'text again');
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual(0, FTable.RecordCount);
  FSource.EmptyTable;
  FSource.AppendRow(['a', 1, '1.5']);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource, 'Big=Price'); end, EDatabaseError, 'decimals');
  FSource.EmptyTable;
  FSource.AppendRow(['a', 1, '1.00001']);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource, 'Amount=Price'); end, EDatabaseError, 'fifth decimal');
end;

procedure TMemCopyTests.Append_ExactAmounts;
begin
  FSource.EmptyTable;
  FSource.AppendRow(['a', 9007199254740993, '900719925474099.2501']);
  FTable.AppendRowsFrom(FSource, 'Name;Big=Id;Amount=Price');
  FTable.First;
  Chk.IsTrue(FTable.FieldByName('Big').AsLargeInt = 9007199254740993);
  Chk.IsTrue(FTable.FieldByName('Amount').AsCurrency = StrToCurr('900719925474099.2501', TFormatSettings.Invariant));
end;

procedure TMemCopyTests.Append_StopsAtTheUniqueIndex;
begin
  Fill;
  FTable.AddIndex('ByKey', 'Id', [ixUnique]);
  Chk.WillRaise(procedure begin FTable.AppendRowsFrom(FSource); end, EDuplicateKey);
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual('3,1,2,4', Ids);
end;

procedure TMemCopyTests.Append_ManyRows;
begin
  FSource.EmptyTable;
  FSource.LogChanges := False;
  for var I := 1 to 20000 do
    FSource.AppendRow(['n', I, Null]);

  FTable.Filter := 'Id > 10';
  FTable.Filtered := True;
  var Started := TThread.GetTickCount64;
  Chk.AreEqual(20000, FTable.AppendRowsFrom(FSource));
  Chk.AreEqual(0, FTable.UpdateRowsFrom(FSource, 'Id'));
  Chk.AreEqual(19990, FTable.RecordCount);
  Chk.IsTrue(TThread.GetTickCount64 - Started < 5000, IntToStr(TThread.GetTickCount64 - Started) + ' ms');
end;

procedure TMemCopyTests.Update_ChangesAndAppends;
begin
  Fill;
  Chk.AreEqual(2, FTable.UpdateRowsFrom(FSource, 'Id', 'Name'));
  Chk.AreEqual('3cherry 1Apple 2two 4 5five ', Names);
  Chk.AreEqual(2, FTable.ChangeCount);
  FTable.Locate('Id', 2, []);
  Chk.IsTrue(FTable.FieldByName('Amount').AsCurrency = 20, 'what is not copied stays');
end;

procedure TMemCopyTests.Update_OnlyExisting;
begin
  Fill;
  Chk.AreEqual(1, FTable.UpdateRowsFrom(FSource, 'Id', '', False));
  Chk.AreEqual('3cherry 1Apple 2two 4 ', Names);
end;

procedure TMemCopyTests.Update_SameValuesAreLeftAlone;
begin
  Fill;
  FTable.UpdateRowsFrom(FSource, 'Id');
  FTable.MergeChangeLog;
  Chk.AreEqual(0, FTable.UpdateRowsFrom(FSource, 'Id'));
  Chk.AreEqual(0, FTable.ChangeCount);
end;

procedure TMemCopyTests.Update_HiddenRows;
begin
  Fill;
  FTable.IndexFieldNames := 'Name';
  FTable.Filter := 'Id <> 2';
  FTable.Filtered := True;
  Chk.AreEqual(2, FTable.UpdateRowsFrom(FSource, 'Id'));
  Chk.AreEqual(4, FTable.RecordCount);
  FTable.Filtered := False;
  Chk.AreEqual('4 1Apple 3cherry 5five 2two ', Names);
end;

procedure TMemCopyTests.Update_AmbiguousChangesNothing;
begin
  Fill;
  Add(5, 'one', 0);
  Add(5, 'another', 0);
  Chk.WillRaise(procedure begin FTable.UpdateRowsFrom(FSource, 'Id'); end, EDatabaseError, 'target');
  Chk.AreEqual(0, FTable.ChangeCount);
  FTable.EmptyTable;
  FSource.AppendRow(['twice', 2, Null]);
  Chk.WillRaise(procedure begin FTable.UpdateRowsFrom(FSource, 'Id'); end, EDatabaseError, 'source');
  Chk.AreEqual(0, FTable.RecordCount);
end;

procedure TMemCopyTests.Update_NullKey;
begin
  Fill;
  FSource.EmptyTable;
  FSource.AppendRow([Null, 7, Null]);
  Chk.AreEqual(1, FTable.UpdateRowsFrom(FSource, 'Name'));
  Chk.AreEqual('3,1,2,4,7', Ids);
end;

initialization
  RegisterTests([TMemCopyTests, TMemUniqueTests, TMemKeyTests, TMemEmptyTests]);

end.
