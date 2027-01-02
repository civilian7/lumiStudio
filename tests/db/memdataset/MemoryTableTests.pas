/// <summary>TMemoryTable: the one memory table. Its fields come from FieldDefs, AddField or loaded data, and the rows
/// stay whichever of them it was.</summary>
unit MemoryTableTests;

interface

{$REGION 'uses'}
uses
  LumiTests,
  Data.MemoryDataSet;
{$ENDREGION}

type
  [Tests]
  TMemoryTableTests = class
  strict private
    FTable: TMemoryTable;
    procedure FillNames;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure AddField_KeepsRowsAfterReopening;
    [Test]
    procedure DeleteField_KeepsRowsAfterReopening;
    [Test]
    procedure AddField_FieldDefsFollow;
    [Test]
    procedure AddField_ToATableOfFieldDefs;
    [Test]
    procedure ChangedFieldDefs_MakeTheTableAgain;
    [Test]
    procedure SameFieldDefs_KeepTheRows;
    [Test]
    procedure TypeFieldDefsCannotSay_KeepsTheRows;
    [Test]
    procedure Decimals_Stay;
    [Test]
    procedure LoadedRows_StayOverOldFieldDefs;
    [Test]
    procedure Clone_ReopensOnTheSharedRows;
    [Test]
    procedure AddField_IsRefusedWithAClone;
    [Test]
    procedure Rows_FillAnEmptyTable;
    [Test]
    procedure DeleteTable_ThenOtherFields;
    [Test]
    procedure Index_SetWhileClosed;
    [Test]
    procedure OldNames_AreTheSameClass;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Data.FmtBcd,
  Vcl.MemTable;
{$ENDREGION}

procedure TMemoryTableTests.Setup;
begin
  FTable := TMemoryTable.Create(nil);
end;

procedure TMemoryTableTests.TearDown;
begin
  FTable.Free;
end;

procedure TMemoryTableTests.FillNames;
begin
  FTable.AddField('id', ftInteger);
  FTable.AddField('name', ftString, 20);
  FTable.Open;
  FTable.AppendRecord([1, 'Kim']);
  FTable.AppendRecord([2, 'Lee']);
  FTable.MergeChangeLog;
end;

procedure TMemoryTableTests.AddField_KeepsRowsAfterReopening;
begin
  FillNames;
  FTable.AddField('age', ftInteger);
  Check.Equal(2, FTable.RecordCount);
  FTable.Close;
  FTable.Open;
  Check.Equal(2, FTable.RecordCount);
  Check.Equal('Kim', FTable.FieldByName('name').AsString);
  Check.IsTrue(FTable.FieldByName('age').IsNull);
end;

procedure TMemoryTableTests.DeleteField_KeepsRowsAfterReopening;
begin
  FillNames;
  FTable.DeleteField('id');
  FTable.Close;
  FTable.Open;
  Check.Equal(1, FTable.FieldCount);
  Check.Equal(2, FTable.RecordCount);
  Check.Equal('Kim', FTable.FieldByName('name').AsString);
end;

procedure TMemoryTableTests.AddField_FieldDefsFollow;
begin
  FTable.AddField('id', ftInteger);
  FTable.AddField('name', ftString, 20);
  Check.Equal(2, FTable.FieldDefs.Count);
  FTable.DeleteField('id');
  Check.Equal(1, FTable.FieldDefs.Count);
  Check.Equal('name', FTable.FieldDefs[0].Name);
end;

procedure TMemoryTableTests.AddField_ToATableOfFieldDefs;
begin
  FTable.FieldDefs.Add('id', ftInteger);
  FTable.Open;
  FTable.AppendRecord([7]);
  FTable.MergeChangeLog;
  FTable.AddField('note', ftString, 10);
  FTable.Close;
  FTable.Open;
  Check.Equal(1, FTable.RecordCount);
  Check.Equal(7, FTable.FieldByName('id').AsInteger);
  Check.Equal(2, FTable.FieldCount);
end;

procedure TMemoryTableTests.ChangedFieldDefs_MakeTheTableAgain;
begin
  FillNames;
  FTable.Close;
  FTable.FieldDefs.Add('age', ftInteger);
  FTable.Open;
  Check.Equal(3, FTable.FieldCount);
  Check.Equal(0, FTable.RecordCount);
end;

procedure TMemoryTableTests.SameFieldDefs_KeepTheRows;
begin
  FillNames;
  FTable.Close;
  FTable.FieldDefs.Clear;
  FTable.FieldDefs.Add('id', ftInteger);
  FTable.FieldDefs.Add('name', ftString, 20);
  FTable.Open;
  Check.Equal(2, FTable.RecordCount);
end;

{ a type the definitions of a form file have no word for: nobody changed them, so the table is not made again }
procedure TMemoryTableTests.TypeFieldDefsCannotSay_KeepsTheRows;
begin
  FTable.SetSchema([TMemoryFieldDef.Make('id', ftInteger), TMemoryFieldDef.Make('lines', ftDataSet)]);
  FTable.Open;
  FTable.Append;
  FTable.FieldByName('id').AsInteger := 1;
  FTable.Post;
  FTable.Close;
  FTable.Open;
  Check.Equal(2, FTable.FieldCount);
  Check.Equal(1, FTable.RecordCount);
end;

procedure TMemoryTableTests.Decimals_Stay;
begin
  FTable.FieldDefs.Add('price', ftFMTBcd, 4);
  FTable.Open;
  FTable.Append;
  FTable.FieldByName('price').AsString := '12.3456';
  FTable.Post;
  FTable.Close;
  FTable.Open;
  Check.Equal(1, FTable.RecordCount);
  Check.Equal('12.3456', BcdToStr(FTable.FieldByName('price').AsBCD, TFormatSettings.Invariant));
end;

procedure TMemoryTableTests.LoadedRows_StayOverOldFieldDefs;
begin
  var Source := autofree TMemoryTable.Create(nil);
  Source.AddField('code', ftString, 5);
  Source.Open;
  Source.AppendRecord(['A']);

  FTable.FieldDefs.Add('id', ftInteger);
  FTable.Open;
  FTable.Close;
  FTable.Data := Source.Data;
  FTable.Close;
  FTable.Open;
  Check.Equal(1, FTable.RecordCount);
  Check.Equal('A', FTable.FieldByName('code').AsString);
end;

procedure TMemoryTableTests.Clone_ReopensOnTheSharedRows;
begin
  FillNames;
  var Other := autofree FTable.CloneCursor;
  Other.Open;
  Check.Equal(2, Other.RecordCount);
  Other.Close;
  Other.Open;
  Check.Equal(2, Other.RecordCount);
  Check.Equal(2, FTable.RecordCount);
end;

procedure TMemoryTableTests.AddField_IsRefusedWithAClone;
begin
  FillNames;
  var Other := autofree FTable.CloneCursor;
  Other.Open;
  Other.Close;
  var Refused := False;
  try
    FTable.AddField('age', ftInteger);
  except
    on E: EDatabaseError do
      Refused := True;
  end;
  Check.IsTrue(Refused, 'the rows are shared');
  Check.Equal(2, FTable.FieldDefs.Count);
  Check.Equal(2, FTable.RecordCount);
end;

procedure TMemoryTableTests.Rows_FillAnEmptyTable;
begin
  FTable.FieldDefs.Add('name', ftString, 20);
  FTable.FieldDefs.Add('age', ftInteger);
  FTable.Rows.Text := '"Kim, C",30'#13#10'Lee,';
  FTable.Open;
  Check.Equal(2, FTable.RecordCount);
  Check.Equal('Kim, C', FTable.FieldByName('name').AsString);
  FTable.Next;
  Check.IsTrue(FTable.FieldByName('age').IsNull);
  Check.Equal(0, FTable.ChangeCount);
end;

procedure TMemoryTableTests.DeleteTable_ThenOtherFields;
begin
  FillNames;
  FTable.DeleteTable;
  FTable.AddField('other', ftInteger);
  FTable.Open;
  Check.Equal(1, FTable.FieldCount);
  Check.IsTrue(FTable.IsEmpty);
end;

procedure TMemoryTableTests.Index_SetWhileClosed;
begin
  FillNames;
  FTable.Close;
  FTable.IndexFieldNames := 'name DESC';
  FTable.Open;
  Check.Equal('Lee', FTable.FieldByName('name').AsString);
end;

procedure TMemoryTableTests.OldNames_AreTheSameClass;
begin
  Check.IsTrue(TMemTable = TMemoryTable);
  Check.IsTrue(TMemoryDataSet = TMemoryTable);
  Check.IsTrue(GetClass('TMemTable') = TMemoryTable, 'a form file that says TMemTable');
  Check.IsTrue(GetClass('TMemoryDataSet') = TMemoryTable, 'a form file that says TMemoryDataSet');
  Check.Equal('TMemoryTable', string(FTable.ClassName));
end;

initialization
  RegisterTests([TMemoryTableTests]);

end.
