/// <summary>
///   Which item a field's value is: the same value first, then one that differs in the spaces at its end (a CHAR column), then in the
///   case of its letters. One rule for the list, the radio group and the combo box, and nothing is written until a person chooses.
/// </summary>
unit StoredValueMatchTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Data.DB,
  Data.MemoryDataSet,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.DataControls;
{$ENDREGION}

type
  TStoredValueMatchTests = class(TTestCase)
  private
    FHost: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    FList: TDbListBox;
    FRadio: TDbRadioGroup;
    FCombo: TDbComboBox;
    procedure Bind(const AValues, ACodes: TArray<string>);
    { the item each of the three shows }
    procedure Shows(AIndex: Integer; const AWhat: string);
    procedure Key(AControl: TWinControl; AKey: Word);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SameLettersComeFirst;
    procedure TrailingSpaces;
    procedure SpacesBeforeCase;
    procedure SpacesInFrontCount;
    procedure ABlankCode;
    procedure NothingIsWrittenUntilChosen;
    procedure ChoosingWritesTheItemsValue;
    procedure TypedComboShowsTheFieldsLetters;
    procedure SelectByValue;
  end;

implementation

procedure TStoredValueMatchTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
end;

procedure TStoredValueMatchTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TStoredValueMatchTests.Key(AControl: TWinControl; AKey: Word);
begin
  SendMessage(AControl.Handle, WM_KEYDOWN, AKey, 0);
  SendMessage(AControl.Handle, WM_KEYUP, AKey, 0);
end;

procedure TStoredValueMatchTests.Bind(const AValues, ACodes: TArray<string>);
begin
  FTable := TMemoryDataSet.Create(FHost);
  FTable.FieldDefs.Add('Code', ftWideString, 10);
  FTable.FieldDefs.Add('Note', ftWideString, 10);
  FTable.CreateDataSet;
  for var Value in AValues do
    FTable.AppendRecord([Value, '']);
  FTable.First;
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;

  FList := TDbListBox.Create(FHost);
  FList.Parent := FHost;
  FList.SetBounds(0, 0, 100, 200);
  FRadio := TDbRadioGroup.Create(FHost);
  FRadio.Parent := FHost;
  FCombo := TDbComboBox.Create(FHost);
  FCombo.Parent := FHost;
  FCombo.SetBounds(0, 210, 100, 24);
  FCombo.Style := cbsDropDownList;
  for var I := 0 to High(ACodes) do
  begin
    FList.AddItem('item ' + IntToStr(I), ACodes[I]);
    FRadio.Items.Add('item ' + IntToStr(I)).Value := ACodes[I];
    FCombo.AddItem('item ' + IntToStr(I), ACodes[I]);
  end;
  FList.DataField := 'Code';
  FList.DataSource := FSource;
  FRadio.DataField := 'Code';
  FRadio.DataSource := FSource;
  FCombo.DataField := 'Code';
  FCombo.DataSource := FSource;
end;

procedure TStoredValueMatchTests.Shows(AIndex: Integer; const AWhat: string);
begin
  Chk.AreEqual(AIndex, FList.SelectedIndex, AWhat + ': list');
  Chk.AreEqual(AIndex, FRadio.ItemIndex, AWhat + ': radio group');
  Chk.AreEqual(AIndex, FCombo.ItemIndex, AWhat + ': combo box');
end;

procedure TStoredValueMatchTests.SameLettersComeFirst;
begin
  Bind(['a', 'A', 'B', 'x'], ['A', 'a', 'b']);
  Shows(1, 'a');
  FTable.Next;
  Shows(0, 'A');
  FTable.Next;
  Shows(2, 'B, no item but b');
  FTable.Next;
  Shows(-1, 'x');
end;

procedure TStoredValueMatchTests.TrailingSpaces;
begin
  Bind(['b    ', 'c'], ['a', 'b', 'c  ']);
  Chk.AreEqual('b    ', FTable.Fields[0].AsString, 'as a CHAR column comes');
  Shows(1, 'the field has them');
  FTable.Next;
  Shows(2, 'the item has them');
end;

procedure TStoredValueMatchTests.SpacesBeforeCase;
begin
  Bind(['a  ', 'B  '], ['A', 'a', 'b']);
  Shows(1, 'a and spaces is a, not A');
  FTable.Next;
  Shows(2, 'both differ');
end;

procedure TStoredValueMatchTests.SpacesInFrontCount;
begin
  Bind([' a'], ['a']);
  Shows(-1, 'another value');
end;

procedure TStoredValueMatchTests.ABlankCode;
begin
  Bind(['   '], ['a', '']);
  Shows(1, 'a CHAR column''s empty value');
end;

procedure TStoredValueMatchTests.NothingIsWrittenUntilChosen;
begin
  Bind(['B  ', 'a'], ['a', 'b']);
  Shows(1, 'B');
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit begins');
  FTable.Edit;
  FTable.Fields[1].AsString := 'x';
  FTable.Post;
  Chk.AreEqual('B  ', FTable.Fields[0].AsString, 'the record saved for another field');
  Chk.AreEqual('x', FTable.Fields[1].AsString);
  FTable.Next;
  FTable.Prior;
  Chk.AreEqual('B  ', FTable.Fields[0].AsString);
end;

procedure TStoredValueMatchTests.ChoosingWritesTheItemsValue;
begin
  Bind(['B'], ['a', 'b', 'c']);
  FHost.Show;
  FList.SetFocus;
  Key(FList, VK_DOWN);
  FTable.Post;
  Chk.AreEqual('c', FTable.Fields[0].AsString);
  Shows(2, 'c');
  Key(FList, VK_UP);
  FTable.Post;
  Chk.AreEqual('b', FTable.Fields[0].AsString, 'chosen: the item''s own letters');
end;

procedure TStoredValueMatchTests.TypedComboShowsTheFieldsLetters;
begin
  Bind(['Green', 'red  '], ['a']);
  var Combo := TDbComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Style := cbsDropDown;
  Combo.Items.CommaText := 'red,green';
  Combo.DataField := 'Code';
  Combo.DataSource := FSource;
  Chk.AreEqual('Green', Combo.Text, 'what the field holds');
  FTable.Next;
  Chk.AreEqual('red', Combo.Text);
  Chk.AreEqual(0, Combo.ItemIndex);
  Chk.IsTrue(FTable.State = dsBrowse);
end;

procedure TStoredValueMatchTests.SelectByValue;
begin
  var Combo := TComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Style := cbsDropDownList;
  Combo.AddItem('upper', 'A');
  Combo.AddItem('lower', 'a');
  Combo.AddItem('b', 'b');
  Chk.IsTrue(Combo.SelectByValue('a'));
  Chk.AreEqual(1, Combo.ItemIndex);
  Combo.SelectedValue := 'A';
  Chk.AreEqual(0, Combo.ItemIndex, 'from a to A');
  Combo.SelectedValue := 'B ';
  Chk.AreEqual(2, Combo.ItemIndex);
  Chk.IsFalse(Combo.SelectByValue('c'));
  Chk.AreEqual(2, Combo.ItemIndex, 'kept');
end;

initialization
  RegisterTests([TStoredValueMatchTests]);

end.
