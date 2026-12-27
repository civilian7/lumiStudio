/// <summary>
///   The item a NULL field shows in the list, the radio group and the combo box: the one given an empty value, no other. And what
///   choosing that item writes: an empty text, NULL where the field is a number or a date.
/// </summary>
unit NullItemTests;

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
  TNullItemTests = class(TTestCase)
  private
    FHost: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    FList: TDBListBox;
    FRadio: TDBRadioGroup;
    FCombo: TDBComboBox;
    procedure MakeTable(AType: TFieldType; ASize: Integer);
    procedure MakeControls;
    { an item in each of the three }
    procedure Add(const ACaption, AValue: string);
    procedure BindAll;
    procedure Shows(AIndex: Integer; const AWhat: string);
    procedure KeyUp(AControl: TWinControl);
    procedure GiveNull(Sender: TField; var AText: string; ADisplayText: Boolean);
    { the field has AValue, the item given an empty value is chosen in one control after another }
    procedure ChoosingWritesNull(AType: TFieldType; const AValue: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NullShowsTheItemGivenEmpty;
    procedure NothingWithoutSuchAnItem;
    procedure AnEmptyCaptionIsNotGiven;
    procedure ItemsAfterTheRecord;
    procedure ATextForNullIsLookedFor;
    procedure TypedComboStaysEmpty;
    procedure ChoosingInAText;
    procedure ChoosingInAnInteger;
    procedure ChoosingInANumber;
    procedure ChoosingInADate;
  end;

implementation

procedure TNullItemTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
end;

procedure TNullItemTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TNullItemTests.MakeTable(AType: TFieldType; ASize: Integer);
begin
  FTable := TMemoryDataSet.Create(FHost);
  FTable.FieldDefs.Add('Code', AType, ASize);
  FTable.FieldDefs.Add('Note', ftWideString, 10);
  FTable.CreateDataSet;
  FTable.AppendRecord([Null, 'first']);
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;
end;

procedure TNullItemTests.MakeControls;
begin
  FList := TDBListBox.Create(FHost);
  FList.Parent := FHost;
  FList.SetBounds(0, 0, 100, 200);
  FRadio := TDBRadioGroup.Create(FHost);
  FRadio.Parent := FHost;
  FRadio.SetBounds(120, 0, 100, 200);
  FCombo := TDBComboBox.Create(FHost);
  FCombo.Parent := FHost;
  FCombo.SetBounds(0, 210, 100, 24);
  FCombo.Style := cbsDropDownList;
end;

procedure TNullItemTests.Add(const ACaption, AValue: string);
begin
  FList.AddItem(ACaption, AValue);
  FRadio.Items.Add(ACaption).Value := AValue;
  FCombo.AddItem(ACaption, AValue);
end;

procedure TNullItemTests.BindAll;
begin
  FList.DataField := 'Code';
  FList.DataSource := FSource;
  FRadio.DataField := 'Code';
  FRadio.DataSource := FSource;
  FCombo.DataField := 'Code';
  FCombo.DataSource := FSource;
end;

procedure TNullItemTests.Shows(AIndex: Integer; const AWhat: string);
begin
  Chk.AreEqual(AIndex, FList.SelectedIndex, AWhat + ': list');
  Chk.AreEqual(AIndex, FRadio.ItemIndex, AWhat + ': radio group');
  Chk.AreEqual(AIndex, FCombo.ItemIndex, AWhat + ': combo box');
end;

procedure TNullItemTests.KeyUp(AControl: TWinControl);
begin
  SendMessage(AControl.Handle, WM_KEYDOWN, VK_UP, 0);
  SendMessage(AControl.Handle, WM_KEYUP, VK_UP, 0);
end;

procedure TNullItemTests.NullShowsTheItemGivenEmpty;
begin
  MakeTable(ftWideString, 10);
  MakeControls;
  Add('red', 'r');
  Add('none', '');
  BindAll;
  Shows(1, 'NULL');
  Chk.AreEqual('none', FCombo.Text);
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit begins');
  Chk.IsTrue(FTable.Fields[0].IsNull, 'only shown');

  FTable.AppendRecord(['r', '']);
  Shows(0, 'r');
  FTable.AppendRecord(['', '']);
  Shows(1, 'an empty text');
  FTable.AppendRecord(['x', '']);
  Shows(-1, 'no item for it');
  FTable.First;
  Shows(1, 'NULL again');

  FTable.Edit;
  FTable.Fields[1].AsString := 'changed';
  FTable.Post;
  Chk.IsTrue(FTable.Fields[0].IsNull, 'the record saved for another field');
end;

procedure TNullItemTests.NothingWithoutSuchAnItem;
begin
  MakeTable(ftWideString, 10);
  MakeControls;
  Add('red', 'r');
  Add('blue', 'b');
  BindAll;
  Shows(-1, 'NULL');
  Chk.AreEqual('', FCombo.Text);
end;

procedure TNullItemTests.AnEmptyCaptionIsNotGiven;
begin
  MakeTable(ftWideString, 10);
  MakeControls;
  FList.Items.Add('');
  FRadio.Items.Add('');
  BindAll;
  Shows(-1, 'the text is the value, none was given');
  FCombo.Items.Add('');
  Chk.AreEqual(-1, FCombo.IndexOfNullValue, 'combo box: an empty line looks the same as nothing chosen');
end;

procedure TNullItemTests.ItemsAfterTheRecord;
begin
  MakeTable(ftWideString, 10);
  MakeControls;
  BindAll;
  Shows(-1, 'no items yet');
  FRadio.Items.Add('none').Value := '';
  Chk.AreEqual(0, FRadio.ItemIndex, 'radio group');
  FCombo.LoadFromJson('[{"name":"none","value":""}]');
  Chk.AreEqual(0, FCombo.ItemIndex, 'combo box');
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit begins');
end;

procedure TNullItemTests.GiveNull(Sender: TField; var AText: string; ADisplayText: Boolean);
begin
  AText := if Sender.IsNull then 'r' else Sender.AsString;
end;

procedure TNullItemTests.ATextForNullIsLookedFor;
begin
  MakeTable(ftWideString, 10);
  FTable.Fields[0].OnGetText := GiveNull;
  MakeControls;
  Add('none', '');
  Add('red', 'r');
  BindAll;
  Shows(1, 'the program reads NULL as r');
end;

procedure TNullItemTests.TypedComboStaysEmpty;
begin
  MakeTable(ftWideString, 10);
  var Combo := TDBComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Style := cbsDropDown;
  Combo.AddItem('none', '');
  Combo.DataField := 'Code';
  Combo.DataSource := FSource;
  Chk.AreEqual(-1, Combo.ItemIndex);
  Chk.AreEqual('', Combo.Text, 'nothing was typed');
end;

procedure TNullItemTests.ChoosingWritesNull(AType: TFieldType; const AValue: string);
begin
  MakeTable(AType, 0);
  MakeControls;
  Add('none', '');
  Add('one', AValue);
  BindAll;
  Shows(0, 'NULL');
  FHost.Show;
  for var I := 0 to 2 do
  begin
    FTable.Edit;
    FTable.Fields[0].AsString := AValue;
    FTable.Post;
    Shows(1, AValue);

    var Control: TWinControl := if I = 0 then TWinControl(FList) else TWinControl(FCombo);
    if I < 2 then
    begin
      Control.SetFocus;
      KeyUp(Control);
    end
    else
    begin
      var Button := TRadioButton(FRadio.Controls[0]);
      Button.OnClick(Button);
    end;
    Chk.IsTrue(FTable.State = dsEdit, 'chosen: ' + IntToStr(I));
    FTable.Post;
    Chk.IsTrue(FTable.Fields[0].IsNull, 'NULL is written: ' + IntToStr(I));
    Shows(0, 'as chosen');
  end;
end;

procedure TNullItemTests.ChoosingInAText;
begin
  MakeTable(ftWideString, 10);
  MakeControls;
  Add('none', '');
  Add('red', 'r');
  BindAll;
  FHost.Show;
  for var I := 0 to 2 do
  begin
    FTable.Edit;
    FTable.Fields[0].AsString := 'r';
    FTable.Post;
    Shows(1, 'r');

    var Control: TWinControl := if I = 0 then TWinControl(FList) else TWinControl(FCombo);
    if I < 2 then
    begin
      Control.SetFocus;
      KeyUp(Control);
    end
    else
    begin
      var Button := TRadioButton(FRadio.Controls[0]);
      Button.OnClick(Button);
    end;
    FTable.Post;
    Chk.IsFalse(FTable.Fields[0].IsNull, 'a text keeps the empty value apart from NULL: ' + IntToStr(I));
    Chk.AreEqual('', FTable.Fields[0].AsString);
    Shows(0, 'as chosen');
  end;
end;

procedure TNullItemTests.ChoosingInAnInteger;
begin
  ChoosingWritesNull(ftInteger, '1');
end;

procedure TNullItemTests.ChoosingInANumber;
begin
  ChoosingWritesNull(ftFloat, '1');
end;

procedure TNullItemTests.ChoosingInADate;
begin
  ChoosingWritesNull(ftDate, DateToStr(EncodeDate(2026, 3, 15)));
end;

initialization
  RegisterTest(TNullItemTests);

end.
