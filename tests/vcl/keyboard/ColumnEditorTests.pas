{ What a column of a grid says about editing: whether it can be edited, the control that edits it, and the input
  method's state in its cells. }
unit ColumnEditorTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.ButtonEdit,
  Vcl.NumberEdit,
  Vcl.Grid,
  Vcl.DBGrids,
  Vcl.GridDataBinder,
  Data.DB,
  Vcl.MemTable,
  Vcl.Forms;
{$ENDREGION}

type
  { a control of the program's own }
  TMyCodeEdit = class(TEdit)
  end;

  TColumnEditorTests = class(TKeyTestCase)
  private
    FSeen: TControl;
    FClicks: Integer;
    function MakeGrid(const AEditors: array of string): TGrid;
    function MakeTable: TDBGrid;
    procedure Prepared(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
    procedure ClosesIt(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
    procedure Clicked(Sender: TObject);
    procedure AddsHyphen(DataSet: TDataSet);
    function IsKorean: Boolean;
    procedure Switch(AKorean: Boolean);
    function HasContext: Boolean;
  published
    procedure EveryNameEdits;
    procedure ClassesOfTheGridsOwnEditors;
    procedure ANameOfTheProgram;
    procedure AnUnknownNameIsText;
    procedure KeysLeaveAWrappedControl;
    procedure Prepare_GivesTheControl;
    procedure Prepare_MayCloseIt;
    procedure Editable_FollowsGridAndColumn;
    procedure Editable_FollowsTheField;
    procedure ReadOnlyField_OpensNoEditor;
    procedure DataGrid_EditsWithTheControl;
    procedure Ime_StartsAsTheColumnSays;
    procedure Ime_KeepsTheUsersSwitchInTheEditor;
    procedure Ime_ColumnOverGrid;
    procedure Ime_NotWhereNothingIsTyped;
    procedure Ime_OffForOneOfTwoColumns;
    procedure Ime_DataGrid;
    procedure Column_KeepsItsSettings;
  end;

implementation

function TColumnEditorTests.MakeGrid(const AEditors: array of string): TGrid;
begin
  Result := TGrid.Create(Form);
  Result.Parent := Form;
  Result.SetBounds(0, 0, 600, 240);
  for var Name in AEditors do
  begin
    var Column := Result.Columns.Add;
    Column.Width := 110;
    Column.EditorName := Name;
  end;
  Result.Options := Result.Options - [goReadOnly];
  Result.RowCount := 3;
  Form.Show;
  Result.SetFocus;
  Result.Col := 0;
  Result.Row := 0;
end;

procedure TColumnEditorTests.Prepared(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
begin
  FSeen := AEditor;
  if AEditor.ClassType = TButtonEdit then
  begin
    if TButtonEdit(AEditor).Buttons.Count = 0 then
      TButtonEdit(AEditor).Buttons.Add('search');
    TButtonEdit(AEditor).Buttons[0].OnClick := Clicked;
  end;
end;

procedure TColumnEditorTests.ClosesIt(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
begin
  FSeen := AEditor;
  TGrid(Sender).EditorMode := False;
end;

procedure TColumnEditorTests.Clicked(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TColumnEditorTests.AddsHyphen(DataSet: TDataSet);
begin
  DataSet.FieldByName('Calc').AsString := '-';
end;

function TColumnEditorTests.IsKorean: Boolean;
begin
  var Context := ImmGetContext(Form.Handle);
  var Conversion, Sentence: DWORD;
  Conversion := 0;
  Winapi.Imm.ImmGetConversionStatus(Context, Conversion, Sentence);
  Result := ImmGetOpenStatus(Context) and (Conversion and IME_CMODE_NATIVE <> 0);
  ImmReleaseContext(Form.Handle, Context);
end;

procedure TColumnEditorTests.Switch(AKorean: Boolean);
begin
  var Context := ImmGetContext(Form.Handle);
  ImmSetOpenStatus(Context, AKorean);
  Winapi.Imm.ImmSetConversionStatus(Context, if AKorean then IME_CMODE_NATIVE else 0, 0);
  ImmReleaseContext(Form.Handle, Context);
end;

function TColumnEditorTests.HasContext: Boolean;
begin
  var Context := ImmGetContext(Form.Handle);
  Result := Context <> 0;
  if Result then
    ImmReleaseContext(Form.Handle, Context);
end;

procedure TColumnEditorTests.EveryNameEdits;
const
  TEXTS: array[0..13] of string = ('TEdit=abc', 'TMaskEdit=abc', 'TMemo=abc', 'TComboBox=abc', 'TSpinEdit=12',
    'TDateTimePicker=2026-03-04', 'TButtonEdit=abc', 'TFileEdit=C:\a.txt', 'TDirectoryEdit=C:\a', 'TIPEdit=10.0.0.1',
    'TNumberEdit=12.5', 'TColorButton=clRed', 'TFontComboBox=Arial', 'TFontSizeComboBox=12');
begin
  for var One in TEXTS do
  begin
    var Name := One.Substring(0, One.IndexOf('='));
    var Text := One.Substring(One.IndexOf('=') + 1);
    var Cells := MakeGrid([Name, 'TEdit']);
    Cells.OnPrepareEditor := Prepared;
    FSeen := nil;
    Cells.Cells[0, 0] := Text;
    Cells.EditorMode := True;
    Pump;
    Chk.IsTrue(Cells.EditorMode, Name + ' opens');
    var Kind: TClass := if Assigned(FSeen) then FSeen.ClassType else nil;
    { the grid's text box has a mask for both }
    var Expected := if Name = 'TEdit' then 'TMaskEdit' else Name;
    while Assigned(Kind) and not SameText(Kind.ClassName, Expected) do
      Kind := Kind.ClassParent;
    Chk.IsTrue(Assigned(Kind), Name + ' is the control: ' + (if Assigned(FSeen) then string(FSeen.ClassName) else 'none'));
    Cells.EditorMode := False;
    Chk.AreEqual(Text, Cells.Cells[0, 0], Name + ' gives back what it was given');
    Cells.Free;
  end;
  var Listed := string.Join(',', GridEditorNames);
  for var One in TEXTS do
    Chk.IsTrue((',' + Listed + ',').Contains(',' + One.Substring(0, One.IndexOf('=')) + ','), One + ' is listed in ' + Listed);
  Chk.IsFalse((',' + Listed + ',').Contains(',number,'), 'the short names are not listed');
end;

procedure TColumnEditorTests.ClassesOfTheGridsOwnEditors;
begin
  var Cells := MakeGrid(['TCheckBox', 'tspinedit', 'TEdit']);
  Press(VK_SPACE);
  Chk.AreNotEqual('', Cells.Cells[0, 0], 'a check by its class');
  Cells.Col := 1;
  Cells.Cells[1, 0] := '5';
  Press(VK_F2);
  Press(VK_UP);
  Chk.IsTrue(Cells.EditorMode, 'the arrow is the number box''s own');
  Press(VK_RETURN);
  Chk.AreEqual('6', Cells.Cells[1, 0]);
  Cells.Columns[2].ColumnType := ctBoolean;
  Cells.Row := 0;
  Cells.Col := 2;
  Press(VK_F2);
  Chk.IsTrue(Cells.EditorMode, 'TEdit asked for on a yes/no column');
end;

procedure TColumnEditorTests.ANameOfTheProgram;
begin
  RegisterClass(TMyCodeEdit);
  var Cells := MakeGrid(['TMyCodeEdit', 'TEdit']);
  Cells.OnPrepareEditor := Prepared;
  Say('a');
  Chk.IsTrue(FSeen is TMyCodeEdit);
  Say('bc');
  Press(VK_TAB);
  Chk.AreEqual('abc', Cells.Cells[0, 0]);
  Chk.AreEqual(1, Cells.Col);
end;

procedure TColumnEditorTests.AnUnknownNameIsText;
begin
  var Cells := MakeGrid(['TNoSuchEdit']);
  Say('ab');
  Press(VK_RETURN);
  Chk.AreEqual('ab', Cells.Cells[0, 0]);
end;

procedure TColumnEditorTests.KeysLeaveAWrappedControl;
begin
  for var Name in TArray<string>(['TButtonEdit', 'TFileEdit']) do
  begin
    var Cells := MakeGrid([Name, 'TEdit']);
    Cells.Cells[0, 0] := 'old';
    Say('ab');
    Press(VK_ESCAPE);
    Chk.AreEqual('old', Cells.Cells[0, 0], Name + ' Esc');
    Say('ab');
    Press(VK_RETURN);
    Chk.AreEqual('ab', Cells.Cells[0, 0], Name + ' Enter: the letters take the place of the old text');
    Chk.AreEqual(1, Cells.Row, Name);
    Say('cd');
    Press(VK_DOWN);
    Chk.AreEqual('cd', Cells.Cells[0, 1], Name + ' down');
    Chk.AreEqual(2, Cells.Row, Name);
    Say('ef');
    Ok.SetFocus;
    Chk.AreEqual('ef', Cells.Cells[0, 2], Name + ' another control');
    Cells.Free;
  end;
end;

procedure TColumnEditorTests.Prepare_GivesTheControl;
begin
  var Cells := MakeGrid(['TButtonEdit', '', 'TCheckBox']);
  Cells.OnPrepareEditor := Prepared;
  Press(VK_F2);
  Chk.IsTrue(FSeen is TButtonEdit);
  TButtonEdit(FSeen).Buttons[0].OnClick(FSeen);
  Chk.AreEqual(1, FClicks);
  Press(VK_TAB);
  FSeen := nil;
  Press(VK_F2);
  Chk.IsTrue(FSeen is TCustomEdit, 'the grid''s own text box');
  Press(VK_TAB);
  FSeen := nil;
  Press(VK_SPACE);
  Chk.IsTrue(FSeen = nil, 'a check opens nothing');
end;

procedure TColumnEditorTests.Prepare_MayCloseIt;
begin
  var Cells := MakeGrid(['TEdit']);
  Cells.Cells[0, 0] := 'old';
  Cells.OnPrepareEditor := ClosesIt;
  Press(VK_F2);
  Chk.IsTrue(Assigned(FSeen));
  Chk.IsFalse(Cells.EditorMode);
  Chk.AreEqual('old', Cells.Cells[0, 0]);
end;

procedure TColumnEditorTests.Editable_FollowsGridAndColumn;
begin
  var Cells := MakeGrid(['', '']);
  Chk.IsTrue(Cells.Columns[0].Editable);
  Cells.Columns[1].ReadOnly := True;
  Chk.IsFalse(Cells.Columns[1].Editable);
  Cells.Col := 1;
  Say('a');
  Chk.AreEqual('', Cells.Cells[1, 0]);
  Chk.IsFalse(Cells.EditorMode);
  Cells.Options := Cells.Options + [goReadOnly];
  Chk.IsFalse(Cells.Columns[0].Editable);
end;

function TColumnEditorTests.MakeTable: TDBGrid;
begin
  var Table := TMemTable.Create(Form);
  Table.Name := 'Table';
  for var Name in TArray<string>(['Name', 'Locked', 'Calc']) do
  begin
    var Field := TWideStringField.Create(Form);
    Field.FieldName := Name;
    Field.Size := 20;
    if Name = 'Calc' then
      Field.FieldKind := fkCalculated;
    Field.DataSet := Table;
  end;
  Table.OnCalcFields := AddsHyphen;
  Table.CreateDataSet;
  Table.AppendRecord(['one', 'two']);
  Table.FieldByName('Locked').ReadOnly := True;
  var Source := TDataSource.Create(Form);
  Source.DataSet := Table;
  Result := TDBGrid.Create(Form);
  Result.Parent := Form;
  Result.SetBounds(0, 0, 600, 240);
  { columns made by hand know nothing of the field }
  for var Name in TArray<string>(['Name', 'Locked', 'Calc']) do
  begin
    var Column := Result.Columns.Add;
    Column.DataField := Name;
    Column.Width := 100;
  end;
  Result.DataSource := Source;
  Form.Show;
  Result.SetFocus;
  Pump;
end;

procedure TColumnEditorTests.Editable_FollowsTheField;
begin
  var Rows := MakeTable;
  Chk.IsTrue(TColumn(Rows.Columns[0]).Editable);
  Chk.IsFalse(Rows.Columns[1].Editable, 'a read-only field');
  Chk.IsFalse(Rows.Columns[2].Editable, 'a calculated field');
  Rows.DbOptions := Rows.DbOptions - [dgEditing];
  Chk.IsFalse(Rows.Columns[0].Editable, 'dgEditing off');
end;

procedure TColumnEditorTests.ReadOnlyField_OpensNoEditor;
begin
  var Rows := MakeTable;
  for var Col := 1 to 2 do
  begin
    Rows.Col := Col;
    Say('x');
    Chk.IsFalse(Rows.EditorMode, IntToStr(Col) + ' a letter');
    Press(VK_F2);
    Chk.IsFalse(Rows.EditorMode, IntToStr(Col) + ' F2');
  end;
  Chk.IsTrue(Rows.DataSource.DataSet.State = dsBrowse);
end;

procedure TColumnEditorTests.DataGrid_EditsWithTheControl;
begin
  var Rows := MakeTable;
  Rows.Columns[0].EditorName := 'TButtonEdit';
  Rows.OnPrepareEditor := Prepared;
  Say('new');
  Chk.IsTrue(FSeen is TButtonEdit);
  Press(VK_RETURN);
  var Table := Rows.DataSource.DataSet;
  if Table.State in dsEditModes then
    Table.Post;
  Table.First;
  Chk.AreEqual('new', Table.FieldByName('Name').AsString);
end;

procedure TColumnEditorTests.Ime_StartsAsTheColumnSays;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  var Cells := MakeGrid(['', '', '', 'TButtonEdit']);
  Switch(False);
  Cells.Columns[1].ImeMode := imHanguel;
  Cells.Columns[2].ImeMode := imSAlpha;
  Cells.Columns[3].ImeMode := imHanguel;
  Chk.IsFalse(IsKorean, 'the first is left alone');
  Press(VK_RIGHT);
  Chk.IsTrue(IsKorean, 'name');
  Press(VK_RIGHT);
  Chk.IsFalse(IsKorean, 'code');
  Press(VK_RIGHT);
  Chk.IsTrue(IsKorean, 'a control of another class');
  Press(VK_F2);
  Chk.IsTrue(Cells.EditorMode);
  Chk.IsTrue(IsKorean, 'in it');
  Press(VK_ESCAPE);
  Cells.Col := 2;
  Chk.IsFalse(IsKorean, 'set by the program');
  Cells.Columns[2].ImeMode := imHanguel;
  Chk.IsTrue(IsKorean, 'changed in the focused cell');
end;

procedure TColumnEditorTests.Ime_KeepsTheUsersSwitchInTheEditor;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  for var Name in TArray<string>(['TEdit', 'TMemo', 'TComboBox', 'TButtonEdit']) do
  begin
    var Cells := MakeGrid([Name, '']);
    Cells.Columns[0].ImeMode := imHanguel;
    Chk.IsTrue(IsKorean, Name);
    { the user's own key, then the first letter }
    Switch(False);
    if Name <> 'TComboBox' then
      Say('a')
    else
      Press(VK_F2);
    Chk.IsTrue(Cells.EditorMode, Name);
    Chk.IsFalse(IsKorean, Name + ': the letter that opens the editor does not switch back');
    Press(VK_ESCAPE);
    Cells.Free;
  end;
end;

procedure TColumnEditorTests.Ime_ColumnOverGrid;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  var Cells := MakeTable;
  Cells.Columns.Add.DataField := 'Name';
  Cells.ImeMode := imHanguel;
  Cells.Columns[3].ImeMode := imSAlpha;
  Chk.IsTrue(IsKorean, 'the grid''s');
  Cells.Col := 3;
  Chk.IsFalse(IsKorean, 'the column''s');
  Cells.Col := 0;
  Chk.IsTrue(IsKorean, 'the grid''s again');
end;

procedure TColumnEditorTests.Ime_NotWhereNothingIsTyped;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  var Cells := MakeGrid(['', '', 'TNumberEdit', 'TCheckBox', 'TIPEdit']);
  for var I := 1 to 4 do
    Cells.Columns[I].ImeMode := imHanguel;
  Cells.Columns[1].ReadOnly := True;
  Switch(False);
  Cells.Col := 1;
  Chk.IsFalse(IsKorean, 'a read-only column');
  for var I := 2 to 4 do
  begin
    Cells.Col := I;
    Chk.IsFalse(HasContext, Cells.Columns[I].EditorName);
  end;
  Cells.Col := 0;
  Chk.IsTrue(HasContext);
end;

procedure TColumnEditorTests.Ime_OffForOneOfTwoColumns;
begin
  for var Name in TArray<string>(['TEdit', 'TMemo', 'TComboBox', 'TButtonEdit', 'TFontComboBox']) do
  begin
    { the two columns share the control }
    var Cells := MakeGrid([Name, Name]);
    Cells.Columns[1].ImeMode := imDisable;
    Cells.Col := 1;
    Chk.IsFalse(HasContext, Name + ': off in the cell');
    Press(VK_F2);
    Chk.IsTrue(Cells.EditorMode, Name);
    Chk.IsFalse(HasContext, Name + ': off in its editor');
    Press(VK_ESCAPE);
    Chk.IsFalse(HasContext, Name + ': off after it');
    Cells.Col := 0;
    Chk.IsTrue(HasContext, Name + ': on in the other column');
    Press(VK_F2);
    Chk.IsTrue(HasContext, Name + ': on in its editor');
    Press(VK_ESCAPE);
    Cells.Free;
  end;
end;

procedure TColumnEditorTests.Ime_DataGrid;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  var Rows := MakeTable;
  Switch(False);
  Rows.Columns[1].ImeMode := imHanguel;
  Rows.Col := 1;
  Chk.IsFalse(IsKorean, 'its field is read-only');
  Rows.Columns[0].ImeMode := imHanguel;
  Rows.Col := 0;
  Chk.IsTrue(IsKorean);
end;

procedure TColumnEditorTests.Column_KeepsItsSettings;
begin
  var Cells := MakeGrid(['TFileEdit', '']);
  Cells.Columns[0].ImeMode := imSAlpha;
  Cells.Columns[1].Assign(Cells.Columns[0]);
  Chk.AreEqual('TFileEdit', Cells.Columns[1].EditorName);
  Chk.IsTrue(Cells.Columns[1].ImeMode = imSAlpha);
end;

initialization
  RegisterTest(TColumnEditorTests);

end.
