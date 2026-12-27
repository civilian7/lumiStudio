/// <summary>TMemTable as a form file has it: which properties are written, that they are read in any state, and the
///   rows.</summary>
unit MemTableTests;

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
  Vcl.MemTable;
{$ENDREGION}

type
  { what a form is here: the owner whose components the file has }
  TTestModule = class(TDataModule)
  published
    Master: TMemTable;
    MasterSource: TDataSource;
    Detail: TMemTable;
  end;

  TMemTableTests = class(TTestCase)
  private
    FTable: TMemTable;
    procedure AddTotal(DataSet: TDataSet);
    function Ids(ATable: TDataSet = nil): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Form_DefaultsAreNotWritten;
    procedure Form_RoundTrip;
    procedure Form_NamedIndex;
    procedure Form_MasterDetail;
    procedure Index_ClosedIsLookedUpWhenOpened;
    procedure Index_WrongNameStopsTheOpening;
    procedure Index_StaysWhenTheFieldsChange;
    procedure Index_DefinitionChangedWhileClosed;
    procedure Filter_SetWhileClosed;
    procedure Aggregates_SetWhileClosed;
    procedure Aggregates_NewItemHasNoField;
    procedure ReadOnly_KeepsTheRowsOut;
    procedure Rows_AreNotChanges;
    procedure Rows_KeepTheirEmptyValues;
    procedure Rows_ChangedWhileOpen;
    procedure Rows_NotDoubledBehindAFilter;
    procedure Rows_DeletedStayDeleted;
    procedure Rows_StoreHiddenOnesToo;
    procedure Rows_SkipCalculatedFields;
    procedure Rows_WithAnInternallyCalculatedField;
    procedure Empty_ThenRowsAgain;
    procedure Delete_KeepsTheIndex;
    procedure Delete_ThenOtherFields;
  end;

implementation

function WrittenText(AComponent: TComponent): string;
begin
  var Binary := TMemoryStream.Create;
  var Words := TStringStream.Create('', TEncoding.UTF8);
  try
    Binary.WriteComponent(AComponent);
    Binary.Position := 0;
    ObjectBinaryToText(Binary, Words);
    Result := Words.DataString;
  finally
    Words.Free;
    Binary.Free;
  end;
end;

procedure ReadText(const AText: string; AComponent: TComponent);
begin
  var Binary := TMemoryStream.Create;
  var Words := TStringStream.Create(AText, TEncoding.UTF8);
  try
    ObjectTextToBinary(Words, Binary);
    Binary.Position := 0;
    Binary.ReadComponent(AComponent);
  finally
    Words.Free;
    Binary.Free;
  end;
end;

procedure TMemTableTests.SetUp;
begin
  FTable := TMemTable.Create(nil);
  FTable.FieldDefs.Add('Id', ftInteger);
  FTable.FieldDefs.Add('Name', ftWideString, 20);
  FTable.FieldDefs.Add('Amount', ftCurrency);
  FTable.Rows.Text := '3,cherry,30'#13#10'1,Apple,10'#13#10'2,banana,20';
end;

procedure TMemTableTests.TearDown;
begin
  FreeAndNil(FTable);
end;

procedure TMemTableTests.AddTotal(DataSet: TDataSet);
begin
  DataSet.FieldByName('Total').AsInteger := DataSet.FieldByName('Id').AsInteger * 100;
end;

function TMemTableTests.Ids(ATable: TDataSet): string;
begin
  if ATable = nil then
    ATable := FTable;

  Result := '';
  ATable.First;
  while not ATable.Eof do
  begin
    Result := Result + (if Result = '' then '' else ',') + ATable.FieldByName('Id').AsString;
    ATable.Next;
  end;
end;

procedure TMemTableTests.Form_DefaultsAreNotWritten;
begin
  var Text := WrittenText(FTable);
  for var Name in ['IndexDefs', 'IndexFieldNames', 'IndexName', 'Filter', 'FilterOptions', 'Filtered', 'MasterSource',
    'MasterFields', 'DetailFields', 'Aggregates', 'AggregatesActive', 'AutoCalcFields', 'ReadOnly', 'Active'] do
    Chk.IsFalse(Text.Contains('  ' + Name + ' ='), Name);

  Chk.IsTrue(Text.Contains('FieldDefs ='));
end;

procedure TMemTableTests.Form_RoundTrip;
begin
  FTable.IndexFieldNames := 'Name CIS;Id DESC';
  FTable.Filter := 'Id > 1';
  FTable.FilterOptions := [foCaseInsensitive];
  FTable.Filtered := True;
  FTable.ReadOnly := True;
  FTable.AutoCalcFields := False;
  var Text := WrittenText(FTable);

  var Copied := TMemTable.Create(nil);
  try
    ReadText(Text, Copied);
    Chk.AreEqual('Name CIS;Id DESC', Copied.IndexFieldNames);
    Chk.AreEqual('Id > 1', Copied.Filter);
    Chk.IsTrue(Copied.FilterOptions = [foCaseInsensitive]);
    Chk.IsTrue(Copied.Filtered and Copied.ReadOnly and not Copied.AutoCalcFields);
    Copied.Open;
    Chk.AreEqual('2,3', Ids(Copied));
    Chk.AreEqual(Text, WrittenText(FTable));
  finally
    Copied.Free;
  end;
end;

procedure TMemTableTests.Form_NamedIndex;
begin
  FTable.IndexDefs.Add('ByName', 'Name', [ixCaseInsensitive]);
  FTable.IndexDefs.Add('ByAmount', 'Amount', [ixDescending]);
  FTable.IndexName := 'ByName';
  var Text := WrittenText(FTable);
  var Copied := TMemTable.Create(nil);
  try
    ReadText(Text, Copied);
    Copied.Open;
    Chk.AreEqual('1,2,3', Ids(Copied));
    Copied.IndexName := 'ByAmount';
    Chk.AreEqual('3,2,1', Ids(Copied));
  finally
    Copied.Free;
  end;
end;

{ the detail is written, and read, before its master and the source; Active too }
procedure TMemTableTests.Form_MasterDetail;
const
  FormText =
    'object TestModule: TTestModule'#13#10 +
    '  object Detail: TMemTable'#13#10 +
    '    Active = True'#13#10 +
    '    DetailFields = ''Owner'''#13#10 +
    '    MasterFields = ''Id'''#13#10 +
    '    MasterSource = MasterSource'#13#10 +
    '    IndexFieldNames = ''Id DESC'''#13#10 +
    '    FieldDefs = <'#13#10 +
    '      item Name = ''Id'' DataType = ftInteger end'#13#10 +
    '      item Name = ''Owner'' DataType = ftInteger end>'#13#10 +
    '    Rows.Strings = (''11,1'' ''12,1'' ''21,2'')'#13#10 +
    '  end'#13#10 +
    '  object MasterSource: TDataSource'#13#10 +
    '    DataSet = Master'#13#10 +
    '  end'#13#10 +
    '  object Master: TMemTable'#13#10 +
    '    Active = True'#13#10 +
    '    FieldDefs = <item Name = ''Id'' DataType = ftInteger end>'#13#10 +
    '    Rows.Strings = (''1'' ''2'' ''3'')'#13#10 +
    '  end'#13#10 +
    'end'#13#10;
begin
  var Module := TTestModule.CreateNew(nil);
  try
    ReadText(FormText, Module);
    Chk.IsTrue(Module.Detail.Active);
    Chk.AreEqual('12,11', Ids(Module.Detail));
    Module.Master.Next;
    Chk.AreEqual('21', Ids(Module.Detail));
    Module.Detail.Append;
    Chk.AreEqual(2, Module.Detail.FieldByName('Owner').AsInteger);
    Chk.IsTrue(Module.Detail.FieldByName('Id').IsNull);
    Module.Detail.Cancel;
    Module.Master.Next;
    Chk.AreEqual('', Ids(Module.Detail));
  finally
    Module.Free;
  end;
end;

procedure TMemTableTests.Index_ClosedIsLookedUpWhenOpened;
begin
  FTable.IndexFieldNames := 'Id';
  Chk.AreEqual('Id', FTable.IndexFieldNames);
  FTable.Open;
  Chk.AreEqual('1,2,3', Ids);
  FTable.Close;
  FTable.IndexFieldNames := 'Amount DESC';
  FTable.Open;
  Chk.AreEqual('3,2,1', Ids);
  FTable.Close;
  FTable.IndexFieldNames := '';
  FTable.Open;
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Index_WrongNameStopsTheOpening;
begin
  FTable.IndexFieldNames := 'Nmae';
  Chk.WillRaise(procedure begin FTable.Open; end, EDatabaseError);
  Chk.IsFalse(FTable.Active);
  FTable.IndexFieldNames := '';
  FTable.IndexName := 'None';
  Chk.WillRaise(procedure begin FTable.Open; end, EDatabaseError);
  FTable.IndexName := '';
  FTable.Open;
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Index_StaysWhenTheFieldsChange;
begin
  FTable.IndexFieldNames := 'Id';
  FTable.Open;
  FTable.Close;
  FTable.FieldDefs.Add('Note', ftWideString, 10);
  FTable.IndexFieldNames := 'Id DESC;Note';
  FTable.Open;
  Chk.AreEqual('3,2,1', Ids);
end;

procedure TMemTableTests.Index_DefinitionChangedWhileClosed;
begin
  FTable.IndexDefs.Add('Main', 'Id', []);
  FTable.IndexName := 'Main';
  FTable.Open;
  Chk.AreEqual('1,2,3', Ids);
  FTable.Close;
  FTable.IndexDefs[0].Options := [ixDescending];
  FTable.Open;
  Chk.AreEqual('3,2,1', Ids);
end;

procedure TMemTableTests.Filter_SetWhileClosed;
begin
  FTable.Filter := 'Amount >= 20';
  FTable.Filtered := True;
  FTable.Open;
  Chk.AreEqual('3,2', Ids);
end;

procedure TMemTableTests.Aggregates_SetWhileClosed;
begin
  var Item := FTable.Aggregates.Add;
  Item.Name := 'Total';
  Item.FieldName := 'Amount';
  Item.Kind := akSum;
  FTable.AggregatesActive := True;
  FTable.Open;
  Chk.IsTrue(FTable.AggregateValue('Total') = 60);
  FTable.Delete;
  Chk.IsTrue(FTable.AggregateValue('Total') = 30);
end;

procedure TMemTableTests.Aggregates_NewItemHasNoField;
begin
  FTable.Open;
  FTable.AggregatesActive := True;
  var Item := FTable.Aggregates.Add;
  Item.Name := 'Total';
  Chk.IsTrue(VarIsNull(FTable.AggregateValue('Total')));
end;

procedure TMemTableTests.ReadOnly_KeepsTheRowsOut;
begin
  FTable.ReadOnly := True;
  FTable.Open;
  Chk.AreEqual('3,1,2', Ids);
  Chk.IsFalse(FTable.CanModify);
  Chk.WillRaise(procedure begin FTable.Edit; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.Append; end, EDatabaseError);
  Chk.WillRaise(procedure begin FTable.Delete; end, EDatabaseError);
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Rows_AreNotChanges;
begin
  FTable.Open;
  Chk.AreEqual(0, FTable.ChangeCount);
  FTable.CancelUpdates;
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Rows_KeepTheirEmptyValues;
begin
  FTable.Open;
  FTable.Fields[1].DefaultExpression := '''new''';
  FTable.Fields[2].DefaultExpression := '5';
  FTable.Rows.Text := '9,,1'#13#10'8,y';
  Chk.IsTrue(FTable.Locate(FTable.Fields[0].FieldName, 9, []));
  Chk.IsTrue(FTable.Fields[1].IsNull);
  Chk.IsTrue(FTable.Locate(FTable.Fields[0].FieldName, 8, []));
  Chk.IsTrue(FTable.Fields[2].IsNull);
  FTable.Append;
  Chk.AreEqual('new', FTable.Fields[1].AsString);
end;

procedure TMemTableTests.Rows_ChangedWhileOpen;
begin
  FTable.IndexFieldNames := 'Id';
  FTable.Open;
  FTable.Rows.Text := '9,x,1'#13#10'8,y,2';
  Chk.IsTrue(FTable.Active);
  Chk.AreEqual('8,9', Ids);
end;

procedure TMemTableTests.Rows_NotDoubledBehindAFilter;
begin
  FTable.Open;
  FTable.Close;
  FTable.Filter := 'Id = 99';
  FTable.Filtered := True;
  FTable.Open;
  FTable.Filtered := False;
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Rows_DeletedStayDeleted;
begin
  FTable.Open;
  while not FTable.IsEmpty do
    FTable.Delete;

  FTable.Close;
  FTable.Open;
  Chk.IsTrue(FTable.IsEmpty);
end;

procedure TMemTableTests.Rows_StoreHiddenOnesToo;
begin
  FTable.Open;
  FTable.Filter := 'Id = 1';
  FTable.Filtered := True;
  FTable.Edit;
  FTable.FieldByName('Name').AsString := 'a, b';
  FTable.StoreRows;
  Chk.AreEqual(3, FTable.Rows.Count);
  Chk.IsTrue(FTable.Rows[1].StartsWith('1,"a, b",10'), FTable.Rows[1]);
end;

procedure TMemTableTests.Rows_SkipCalculatedFields;
begin
  var Id := TIntegerField.Create(FTable);
  Id.FieldName := 'Id';
  var Total := TIntegerField.Create(FTable);
  Total.FieldName := 'Total';
  Total.FieldKind := fkCalculated;
  var Amount := TCurrencyField.Create(FTable);
  Amount.FieldName := 'Amount';
  var Name := TWideStringField.Create(FTable);
  Name.FieldName := 'Name';
  Name.Size := 20;
  for var Field in TArray<TField>.Create(Id, Total, Amount, Name) do
    Field.DataSet := FTable;

  FTable.OnCalcFields := AddTotal;
  FTable.Open;
  Chk.AreEqual('cherry', Name.AsString);
  Chk.AreEqual(300, Total.AsInteger);
  Chk.IsTrue(Amount.AsCurrency = 30);
  FTable.StoreRows;
  Chk.IsTrue(FTable.Rows[0].StartsWith('3,cherry,30'), FTable.Rows[0]);
end;

procedure TMemTableTests.Rows_WithAnInternallyCalculatedField;
begin
  var Id := TIntegerField.Create(FTable);
  Id.FieldName := 'Id';
  var Total := TIntegerField.Create(FTable);
  Total.FieldName := 'Total';
  Total.FieldKind := fkInternalCalc;
  var Amount := TCurrencyField.Create(FTable);
  Amount.FieldName := 'Amount';
  for var Field in TArray<TField>.Create(Id, Total, Amount) do
    Field.DataSet := FTable;

  FTable.OnCalcFields := AddTotal;
  FTable.Open;
  Chk.AreEqual(300, Total.AsInteger, 'of a row of the form');
  Chk.IsTrue(Amount.AsCurrency = 30, 'the other columns are where they were');
  FTable.IndexFieldNames := 'Total';
  Chk.AreEqual('1,2,3', Ids, 'sorted by it');
  Chk.AreEqual(0, FTable.ChangeCount);

  FTable.Last;
  FTable.Edit;
  Id.AsInteger := 7;
  FTable.Post;
  FTable.Close;
  FTable.Open;
  FTable.Last;
  Chk.AreEqual(700, Total.AsInteger, 'opened again');
  Chk.AreEqual(3, FTable.RecordCount);
end;

procedure TMemTableTests.Empty_ThenRowsAgain;
begin
  FTable.Open;
  FTable.EmptyTable;
  Chk.IsTrue(FTable.IsEmpty);
  FTable.Close;
  FTable.Open;
  Chk.AreEqual('3,1,2', Ids);
end;

procedure TMemTableTests.Delete_KeepsTheIndex;
begin
  FTable.IndexFieldNames := 'Id';
  FTable.Open;
  FTable.Close;
  FTable.DeleteTable;
  FTable.Open;
  Chk.AreEqual('1,2,3', Ids);
end;

procedure TMemTableTests.Delete_ThenOtherFields;
begin
  FTable.Open;
  FTable.DeleteTable;
  Chk.IsFalse(FTable.Active);
  Chk.WillRaise(procedure begin FTable.FieldDefs.Add('ID', ftInteger); end, EDatabaseError, 'the definitions stay');
  Chk.WillRaise(procedure begin FTable.FieldDefs.AddFieldDef.Name := 'Name'; end, EDatabaseError);
  FTable.FieldDefs.Clear;
  FTable.Rows.Clear;
  FTable.FieldDefs.Add('Id', ftInteger);
  FTable.CreateTable;
  FTable.Open;
  Chk.AreEqual(1, FTable.FieldCount);
  Chk.IsTrue(FTable.IsEmpty);
end;

initialization
  RegisterClasses([TMemTable, TDataSource]);
  RegisterTest(TMemTableTests);

end.
