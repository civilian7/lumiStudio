/// <summary>
///   What TDBCheckGroup keeps in its field: the places of the checked items as bits, or their values (StoreValues). And the items
///   that come, go and move while a record is shown.
/// </summary>
unit CheckGroupStorageTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Forms,
  Vcl.FormFile,
  Vcl.FormFile.Check,
  Data.DB,
  Data.MemoryDataSet,
  Vcl.CheckGroup,
  Vcl.DbMoreCtrls;
{$ENDREGION}

type
  TCheckGroupStorageTests = class(TTestCase)
  private
    FHost: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    FGroup: TDBCheckGroup;
    procedure Bind(AStoreValues: Boolean);
    procedure AddItems(const ACodes: TArray<string>);
    { the captions of the checked items }
    function  Shown: string;
    procedure PutText(const AValue: string);
    procedure PostRefused(const APartOfMessage: string);
    function  Codes(const ABody: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Bits_AsBefore;
    procedure Bits_AnItemAfterTheRecord;
    procedure Values_AreWrittenInTheOrderOfTheItems;
    procedure Values_ReadByTheCommonRule;
    procedure Values_KeepTheirMeaningWhenItemsMove;
    procedure Values_NoneIsNull;
    procedure Values_OfNoItemStay;
    procedure Values_ItemsAfterTheRecord;
    procedure Values_AnItemWithoutOneStoresItsCaption;
    procedure Values_AnotherDelimiter;
    procedure Values_ThatCannotBeRead;
    procedure Values_TooLongForTheField;
    procedure Reading_WritesNothing;
    procedure ACheckNotYetWrittenStays;
    procedure FormCheck_SortedPlaces;
  end;

implementation

type
  { the form the check reads: nothing registers TDBCheckGroup, a form knows it by its fields }
  TStorageForm = class(TForm)
  published
    G: TDBCheckGroup;
    Plain: TCheckGroup;
  end;
  TLaterStorageForm = class(TStorageForm)
  end;

procedure TCheckGroupStorageTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
end;

procedure TCheckGroupStorageTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TCheckGroupStorageTests.Bind(AStoreValues: Boolean);
begin
  FTable := TMemoryDataSet.Create(FHost);
  FTable.FieldDefs.Add('Mask', ftInteger);
  FTable.FieldDefs.Add('Codes', ftWideString, 10);
  FTable.CreateDataSet;
  FTable.AppendRecord([5, 'C,A']);
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;
  FGroup := TDBCheckGroup.Create(FHost);
  FGroup.Parent := FHost;
  FGroup.StoreValues := AStoreValues;
  FGroup.DataField := if AStoreValues then 'Codes' else 'Mask';
  FGroup.DataSource := FSource;
end;

procedure TCheckGroupStorageTests.AddItems(const ACodes: TArray<string>);
begin
  for var Code in ACodes do
    FGroup.Items.Add('item ' + Code).Value := Code;
end;

function TCheckGroupStorageTests.Shown: string;
begin
  Result := string.Join('|', FGroup.CheckedItems);
end;

procedure TCheckGroupStorageTests.PutText(const AValue: string);
begin
  FTable.Edit;
  FTable.Fields[1].AsString := AValue;
  FTable.Post;
end;

procedure TCheckGroupStorageTests.PostRefused(const APartOfMessage: string);
begin
  var Told := '';
  try
    FTable.Post;
  except
    on E: EDatabaseError do
      Told := E.Message;
  end;
  Chk.IsTrue(Told.Contains(APartOfMessage), 'refused: ' + Told);
  FTable.Cancel;
end;

procedure TCheckGroupStorageTests.Bits_AsBefore;
begin
  Bind(False);
  AddItems(['A', 'B', 'C']);
  Chk.IsFalse(TDBCheckGroup.Create(FHost).StoreValues, 'the default');
  Chk.AreEqual('item A|item C', Shown);
  FGroup.Checked[1] := True;
  FTable.Post;
  Chk.AreEqual(7, FTable.Fields[0].AsInteger);
  FGroup.UncheckAll;
  FTable.Post;
  Chk.AreEqual(0, FTable.Fields[0].AsInteger);
  Chk.IsFalse(FTable.Fields[0].IsNull);
end;

procedure TCheckGroupStorageTests.Bits_AnItemAfterTheRecord;
begin
  Bind(False);
  AddItems(['A', 'B']);
  Chk.AreEqual('item A', Shown);
  AddItems(['C']);
  Chk.AreEqual('item A|item C', Shown, 'its bit was set');
  FGroup.Checked[0] := False;
  FTable.Post;
  Chk.AreEqual(4, FTable.Fields[0].AsInteger, 'and is not lost');
end;

procedure TCheckGroupStorageTests.Values_AreWrittenInTheOrderOfTheItems;
begin
  Bind(True);
  AddItems(['A', 'B', 'C']);
  Chk.AreEqual('item A|item C', Shown);
  FGroup.Checked[1] := True;
  FTable.Post;
  Chk.AreEqual('A,B,C', FTable.Fields[1].AsString);
  FGroup.Checked[0] := False;
  FTable.Post;
  Chk.AreEqual('B,C', FTable.Fields[1].AsString);
  Chk.AreEqual('item B|item C', Shown);
end;

procedure TCheckGroupStorageTests.Values_ReadByTheCommonRule;
begin
  Bind(True);
  AddItems(['a', 'A', 'B', 'C']);
  Chk.AreEqual('item A|item C', Shown, 'the same letters first');
  PutText('b, a ,');
  Chk.AreEqual('item a|item B', Shown);
end;

procedure TCheckGroupStorageTests.Values_KeepTheirMeaningWhenItemsMove;
begin
  Bind(True);
  AddItems(['C', 'B', 'A']);
  FGroup.Sorted := True;
  Chk.AreEqual('item A|item C', Shown);
  FGroup.Items.Add('a new one').Value := 'N';
  Chk.AreEqual('item A|item C', Shown, 'one in front of them');
  FGroup.Checked[0] := True;
  FTable.Post;
  Chk.AreEqual('N,A,C', FTable.Fields[1].AsString);
end;

procedure TCheckGroupStorageTests.Values_NoneIsNull;
begin
  Bind(True);
  AddItems(['A', 'B', 'C']);
  FGroup.UncheckAll;
  FTable.Post;
  Chk.IsTrue(FTable.Fields[1].IsNull);
  Chk.AreEqual('', Shown);
end;

procedure TCheckGroupStorageTests.Values_OfNoItemStay;
begin
  Bind(True);
  AddItems(['A', 'B']);
  Chk.AreEqual('item A', Shown);
  FGroup.Checked[1] := True;
  FTable.Post;
  Chk.AreEqual('A,B,C', FTable.Fields[1].AsString, 'C was not seen');
  FGroup.UncheckAll;
  FTable.Post;
  Chk.AreEqual('C', FTable.Fields[1].AsString);
end;

procedure TCheckGroupStorageTests.Values_ItemsAfterTheRecord;
begin
  Bind(True);
  Chk.AreEqual('', Shown);
  AddItems(['A', 'B', 'C']);
  Chk.AreEqual('item A|item C', Shown);
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit begins');
end;

procedure TCheckGroupStorageTests.Values_AnItemWithoutOneStoresItsCaption;
begin
  Bind(True);
  FGroup.Items.Add('red');
  AddItems(['A']);
  PutText('red');
  Chk.AreEqual('red', Shown);
  FGroup.Checked[1] := True;
  FTable.Post;
  Chk.AreEqual('red,A', FTable.Fields[1].AsString);
end;

procedure TCheckGroupStorageTests.Values_AnotherDelimiter;
begin
  Bind(True);
  AddItems(['A', 'B', 'C']);
  PutText('A;B');
  Chk.AreEqual('', Shown);
  FGroup.Delimiter := ';';
  Chk.AreEqual('item A|item B', Shown);
  FGroup.Checked[2] := True;
  FTable.Post;
  Chk.AreEqual('A;B;C', FTable.Fields[1].AsString);
end;

procedure TCheckGroupStorageTests.Values_ThatCannotBeRead;
begin
  Bind(True);
  AddItems(['A', 'x,y', '']);
  FGroup.Checked[1] := True;
  PostRefused('"x,y" of the item "item x,y"');
  Chk.AreEqual('C,A', FTable.Fields[1].AsString);
  FGroup.Checked[2] := True;
  PostRefused('"" of the item "item "');
end;

procedure TCheckGroupStorageTests.Values_TooLongForTheField;
begin
  Bind(True);
  AddItems(['long1', 'long2', 'A']);
  PutText('A');
  FGroup.Checked[0] := True;
  FTable.Post;
  Chk.AreEqual('long1,A', FTable.Fields[1].AsString);
  FGroup.Checked[1] := True;
  PostRefused('do not fit in the field Codes');
  Chk.AreEqual('long1,A', FTable.Fields[1].AsString, 'not cut');
end;

procedure TCheckGroupStorageTests.Reading_WritesNothing;
begin
  Bind(True);
  AddItems(['c', 'a']);
  FGroup.Sorted := True;
  Chk.AreEqual('item a|item c', Shown);
  FTable.Edit;
  FTable.Fields[0].AsInteger := 9;
  FTable.Post;
  Chk.AreEqual('C,A', FTable.Fields[1].AsString, 'the record saved for another field');
end;

procedure TCheckGroupStorageTests.ACheckNotYetWrittenStays;
begin
  Bind(True);
  AddItems(['A', 'B']);
  FGroup.Checked[1] := True;
  AddItems(['D']);
  Chk.AreEqual('item A|item B', Shown, 'an item more does not take it back');
  FTable.Cancel;
  Chk.AreEqual('item A', Shown);
end;

function TCheckGroupStorageTests.Codes(const ABody: string): string;
begin
  Result := '';
  for var Diagnostic in CheckFormStoredPlaces(TStorageForm, 'format 1 form StorageForm: TStorageForm {'#10 + ABody + #10'}',
    'Storage.form') do
    Result := Result + Diagnostic.Code + (if Diagnostic.Warning then 'w' else 'e') + IntToStr(Diagnostic.Line) + ';';
end;

procedure TCheckGroupStorageTests.FormCheck_SortedPlaces;
begin
  Chk.AreEqual('LUMI1025w2;', Codes('G: TDBCheckGroup { DataField = "Mask" Sorted = true }'));
  Chk.AreEqual('', Codes('G: TDBCheckGroup { DataField = "Codes" Sorted = true StoreValues = true }'));
  Chk.AreEqual('', Codes('G: TDBCheckGroup { DataField = "Mask" }'));
  Chk.AreEqual('', Codes('G: TDBCheckGroup { Sorted = true }'), 'on no field');
  Chk.AreEqual('', Codes('Plain: TCheckGroup { Sorted = true }'));

  RegisterFormText(TStorageForm, 'format 1 form StorageForm: TStorageForm {'#10'G: TDBCheckGroup { DataField = "Mask" }'#10'}',
    'Storage.form');
  var Found := CheckFormStoredPlaces(TLaterStorageForm,
    'format 1 form LaterStorageForm: TLaterStorageForm extends TStorageForm {'#10'inherited G { Sorted = true }'#10'}',
    'LaterStorage.form');
  Chk.AreEqual(1, Length(Found), 'sorted in a later form');
end;

initialization
  RegisterTest(TCheckGroupStorageTests);

end.
