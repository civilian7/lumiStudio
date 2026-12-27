/// <summary>What a list, a radio group and a combo box bound to a field compare with it and write to it: Value, or the text of an item without one.</summary>
unit DbListValueTests;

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
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.DataControls;
{$ENDREGION}

type
  TDbListValueTests = class(TTestCase)
  private
    FHost: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    procedure Key(AControl: TWinControl; AKey: Word);
    function Field: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure List_TextStandsForTheValue;
    procedure List_ValuesAndTextsTogether;
    procedure List_EmptyValueIsAValue;
    procedure List_HeadersAreNoValues;
    procedure Radio_TextStandsForTheValue;
    procedure Combo_TextStandsForTheValue;
    procedure Combo_TypedTextIsWritten;
    procedure Form_KeepsAnEmptyValue;
  end;

implementation

procedure TDbListValueTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
  FTable := TMemoryDataSet.Create(FHost);
  FTable.FieldDefs.Add('Color', ftWideString, 20);
  FTable.CreateDataSet;
  for var Color in TArray<string>.Create('green', 'B', '', 'purple') do
    FTable.AppendRecord([Color]);
  FTable.First;
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;
end;

procedure TDbListValueTests.TearDown;
begin
  FreeAndNil(FHost);
end;

{ as a person presses it }
procedure TDbListValueTests.Key(AControl: TWinControl; AKey: Word);
begin
  SendMessage(AControl.Handle, WM_KEYDOWN, AKey, 0);
  SendMessage(AControl.Handle, WM_KEYUP, AKey, 0);
end;

function TDbListValueTests.Field: string;
begin
  Result := FTable.Fields[0].AsString;
end;

procedure TDbListValueTests.List_TextStandsForTheValue;
begin
  var List := TDbListBox.Create(FHost);
  List.Parent := FHost;
  List.SetBounds(0, 0, 100, 200);
  List.Strings.CommaText := 'red,green,blue';
  List.DataField := 'Color';
  List.DataSource := FSource;
  Chk.AreEqual(1, List.SelectedIndex, 'green');
  FHost.Show;
  List.SetFocus;
  Key(List, VK_DOWN);
  FTable.Post;
  Chk.AreEqual('blue', Field, 'the chosen text is written');
  FTable.Last;
  Chk.AreEqual(-1, List.SelectedIndex, 'purple is no item');
end;

procedure TDbListValueTests.List_ValuesAndTextsTogether;
begin
  var List := TDbListBox.Create(FHost);
  List.Parent := FHost;
  List.AddItem('blue', 'B');
  List.Items.Add('B');
  List.Items.Add('green');
  List.DataField := 'Color';
  List.DataSource := FSource;
  Chk.AreEqual(2, List.SelectedIndex, 'green, by its text');
  Chk.AreEqual('green', List.GetSelectedValue);
  FTable.Next;
  Chk.AreEqual(0, List.SelectedIndex, 'B, by the value');
  FTable.Next;
  Chk.AreEqual(-1, List.SelectedIndex, 'an empty field is no item without a value');
end;

procedure TDbListValueTests.List_EmptyValueIsAValue;
begin
  var List := TDbListBox.Create(FHost);
  List.Parent := FHost;
  List.SetBounds(0, 0, 100, 200);
  List.AddItem('(none)', '');
  List.Items.Add('green');
  Chk.IsTrue(List.Items[0].HasValue);
  Chk.IsFalse(List.Items[1].HasValue);
  List.DataField := 'Color';
  List.DataSource := FSource;
  Chk.AreEqual(1, List.SelectedIndex);
  FHost.Show;
  List.SetFocus;
  Key(List, VK_UP);
  FTable.Post;
  Chk.AreEqual('', Field, 'not "(none)"');
end;

procedure TDbListValueTests.List_HeadersAreNoValues;
begin
  var List := TDbListBox.Create(FHost);
  List.Parent := FHost;
  List.AddGroupHeader('green');
  List.AddSeparator;
  List.Items.Add('green');
  List.DataField := 'Color';
  List.DataSource := FSource;
  Chk.AreEqual(2, List.SelectedIndex);
end;

procedure TDbListValueTests.Radio_TextStandsForTheValue;
begin
  var Group := TDbRadioGroup.Create(FHost);
  Group.Parent := FHost;
  Group.Items.Add('red');
  Group.Items.Add('green');
  Group.Items.Add('blue').Value := 'B';
  Group.Items.Add('(none)').Value := '';
  Group.DataField := 'Color';
  Group.DataSource := FSource;
  Chk.AreEqual(1, Group.ItemIndex, 'by its text');
  FTable.Next;
  Chk.AreEqual(2, Group.ItemIndex, 'by its value');
  FTable.Next;
  Chk.AreEqual(3, Group.ItemIndex, 'by its empty value');
  FTable.First;
  { as a click on the first button }
  var Button := TRadioButton(Group.Controls[0]);
  Button.OnClick(Button);
  FTable.Post;
  Chk.AreEqual('red', Field);
end;

procedure TDbListValueTests.Combo_TextStandsForTheValue;
begin
  var Combo := TDbComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Items.Add('green');
  Combo.AddItem('blue', 'B');
  Combo.AddItem('(none)', '');
  Combo.DataField := 'Color';
  Combo.DataSource := FSource;
  Chk.AreEqual(0, Combo.ItemIndex);
  FTable.Next;
  Chk.AreEqual(1, Combo.ItemIndex);
  FTable.Next;
  Chk.AreEqual(2, Combo.ItemIndex);
  FTable.Next;
  Chk.AreEqual('', Combo.Text, 'only the list is for choosing: purple is not shown');
end;

procedure TDbListValueTests.Combo_TypedTextIsWritten;
begin
  var Combo := TDbComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Style := cbsDropDown;
  Combo.AutoFilter := False;
  Combo.Items.Add('green');
  Combo.AddItem('blue', 'B');
  Combo.DataField := 'Color';
  Combo.DataSource := FSource;
  FTable.Last;
  Chk.AreEqual('purple', Combo.Text, 'a value that is no item');
  SendMessage(Combo.Handle, EM_SETSEL, 0, -1);
  SendMessage(Combo.Handle, EM_REPLACESEL, 1, LPARAM(PChar('pink')));
  Chk.AreEqual('pink', Combo.Text, 'what was typed stays');
  FTable.Post;
  Chk.AreEqual('pink', Field);
  Chk.AreEqual('pink', Combo.Text);
  SendMessage(Combo.Handle, EM_SETSEL, 0, -1);
  SendMessage(Combo.Handle, EM_REPLACESEL, 1, LPARAM(PChar('blue')));
  FTable.Post;
  Chk.AreEqual('B', Field, 'the text of an item is the item');
end;

procedure TDbListValueTests.Form_KeepsAnEmptyValue;
begin
  var List := TDbListBox.Create(FHost);
  List.Parent := FHost;
  List.AddItem('(none)', '');
  List.AddItem('blue', 'B');
  List.Items.Add('green');
  var Group := TDbRadioGroup.Create(FHost);
  Group.Parent := FHost;
  Group.Items.Add('(none)').Value := '';
  Group.Items.Add('green');

  var Binary := autofree TMemoryStream.Create;
  var Text := autofree TStringStream.Create('');
  Binary.WriteComponent(List);
  Binary.Position := 0;
  ObjectBinaryToText(Binary, Text);
  Chk.AreEqual(1, Length(Text.DataString.Split(['HasValue = True'])) - 1, 'written where Value does not say it');

  Binary.Position := 0;
  var Copied := TDbListBox.Create(FHost);
  Copied.Parent := FHost;
  Binary.ReadComponent(Copied);
  Chk.AreEqual('', Copied.Items[0].StoredValue);
  Chk.AreEqual('B', Copied.Items[1].StoredValue);
  Chk.AreEqual('green', Copied.Items[2].StoredValue);

  Binary.Clear;
  Binary.WriteComponent(Group);
  Binary.Position := 0;
  var CopiedGroup := TDbRadioGroup.Create(FHost);
  CopiedGroup.Parent := FHost;
  Binary.ReadComponent(CopiedGroup);
  Chk.AreEqual('', CopiedGroup.Items[0].StoredValue);
  Chk.AreEqual('green', CopiedGroup.Items[1].StoredValue);
end;

initialization
  RegisterTests([TDbListValueTests]);

end.
