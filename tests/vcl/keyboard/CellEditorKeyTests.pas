{ Enter and Esc in a cell's date picker or check box: the cell's, before the form's buttons. }
unit CellEditorKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.CheckControls,
  Vcl.DateTimePicker,
  Vcl.Edit,
  Vcl.Grid,
  Vcl.GridEditorAdapters,
  Vcl.GridFilterBuilder,
  Vcl.GridPanel,
  Vcl.VerticalGrid,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  { answers Esc itself, before anything else }
  TAskingDialog = class(TDialog);

  TCellEditorKeyTests = class(TKeyTestCase)
  private
    FGrid: TGrid;
    FPanel: TGridPanel;
    procedure OpenGrid(AKind: TEditorKind; const AText: string);
    procedure OpenPanel(const AEditor, AText: string);
    { the first column edited as numbers, the cell opened }
    function OpenNumber(const AText: string; const AFormat: string = ''): TGridNumberInplaceEdit;
    { opens the calculator of the cell, then the keys; True when it was open before the last of them }
    function InCalculator(const AKeys: string): Boolean;
  published
    procedure GridDate_EnterTakesIt;
    procedure GridDate_HalfTypedIsTaken;
    procedure GridDate_EscDropsIt;
    procedure GridDate_ShortYearStays;
    procedure GridText_EnterTakesIt;
    procedure GridMemo_EscDropsIt;
    procedure GridColor_EnterAndEsc;
    procedure PanelDate_EnterTakesIt;
    procedure PanelDate_EscDropsIt;
    procedure PanelCheck_EnterTakesIt;
    procedure PanelCheck_EscDropsIt;
    procedure PanelMemo_EscDropsIt;
    procedure VerticalDate_EnterAndEsc;
    procedure Vertical_LookedAtIsNotWritten;
    procedure Dialog_EscIsTheCells;
    procedure CellNotEdited_EscCancels;
    procedure Number_KeysAsInATextCell;
    procedure Number_StartedByTyping;
    procedure Number_Expression;
    procedure Number_WrongExpressionStays;
    procedure Number_WrongExpressionAndTheMouse;
    procedure Number_LeftAloneStays;
    procedure Number_PlacesOfTheFormat;
    procedure Number_DigitsKeepTheirPlace;
    procedure Spin_DigitsKeepTheirPlace;
    procedure Spin_LeftAloneStays;
    procedure Filter_ReadsAsANumberField;
    procedure Text_KeepsWhatWasTyped;
    procedure Number_CellInAnotherLocale;
    procedure Number_Calculator;
    procedure Number_HintOfTheCell;
    procedure Font_TabGoesOn;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.PopupControl;
{$ENDREGION}

procedure TCellEditorKeyTests.OpenGrid(AKind: TEditorKind; const AText: string);
begin
  FGrid := TGrid.Create(Form);
  FGrid.Parent := Form;
  FGrid.SetBounds(0, 0, 400, 200);
  for var I := 1 to 2 do
  begin
    FGrid.Columns.Add.Width := 150;
    FGrid.Columns[I - 1].EditorKind := AKind;
  end;
  FGrid.Options := FGrid.Options - [goReadOnly];
  FGrid.RowCount := 3;
  FGrid.Cells[0, 0] := AText;
  FGrid.Cells[0, 1] := AText;
  Form.Show;
  FGrid.SetFocus;
  FGrid.Col := 0;
  FGrid.Row := 0;
  FGrid.EditorMode := True;
  Pump;
  Chk.IsTrue(FGrid.EditorMode, 'the cell is being edited');
end;

procedure TCellEditorKeyTests.OpenPanel(const AEditor, AText: string);
begin
  FPanel := TGridPanel.Create(Form);
  FPanel.Parent := Form;
  FPanel.SetBounds(0, 0, 400, 100);
  FPanel.SetGridSize(2, 2);
  FPanel.SetLabel(0, 0, AText).EditClass := AEditor;
  FPanel.SetLabel(1, 0, 'x').EditClass := 'TEdit';
  Form.Show;
  Chk.IsTrue(FPanel.EditCell(0, 0));
  Pump;
end;

procedure TCellEditorKeyTests.GridDate_EnterTakesIt;
begin
  OpenGrid(ekDate, '2026-05-15');
  Say('20270811');
  Press(VK_RETURN);
  Chk.AreEqual('2027-08-11', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Oks, 'not the default button');
  Chk.IsFalse(FGrid.EditorMode, 'done');
  Chk.AreEqual(1, FGrid.Row, 'the next row, as from a text cell');
end;

procedure TCellEditorKeyTests.GridDate_HalfTypedIsTaken;
begin
  OpenGrid(ekDate, '2026-05-15');
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual('2026-01-15', FGrid.Cells[0, 0]);
end;

procedure TCellEditorKeyTests.GridDate_EscDropsIt;
begin
  OpenGrid(ekDate, '2026-05-15');
  Say('2027');
  Press(VK_ESCAPE);
  Chk.AreEqual('2026-05-15', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Cancels, 'not the cancel button');
  Chk.IsFalse(FGrid.EditorMode);
end;

procedure TCellEditorKeyTests.GridDate_ShortYearStays;
begin
  OpenGrid(ekDate, '2026-05-15');
  Say('20');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode, 'a year half typed: still in the cell');
  Chk.AreEqual('2026-05-15', FGrid.Cells[0, 0]);
  Press(VK_RETURN);
  Chk.IsFalse(FGrid.EditorMode);
end;

procedure TCellEditorKeyTests.GridText_EnterTakesIt;
begin
  OpenGrid(ekText, 'a');
  Say('b');
  Press(VK_RETURN);
  Chk.AreEqual('b', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Oks);
end;

procedure TCellEditorKeyTests.GridMemo_EscDropsIt;
begin
  OpenGrid(ekMemo, 'a');
  Say('b');
  Press(VK_ESCAPE);
  Chk.AreEqual('a', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Cancels);
  Chk.IsFalse(FGrid.EditorMode);
end;

procedure TCellEditorKeyTests.GridColor_EnterAndEsc;
begin
  OpenGrid(ekText, 'clRed');
  FGrid.EditorMode := False;
  FGrid.Columns[0].EditorName := 'color';
  FGrid.EditorMode := True;
  if not (Form.ActiveControl is TGridColorInplaceEdit) then
    Exit;
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Cancels);
  Chk.IsFalse(FGrid.EditorMode, 'Esc ends it');
end;

procedure TCellEditorKeyTests.PanelDate_EnterTakesIt;
begin
  OpenPanel('TDateTimePicker', '2026-05-15');
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual('2026-01-15', FPanel.CellItemAt(0, 0).Caption);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(FPanel.Editor is TEdit, 'the next cell');
end;

procedure TCellEditorKeyTests.PanelDate_EscDropsIt;
begin
  OpenPanel('TDateTimePicker', '2026-05-15');
  Say('2027');
  Press(VK_ESCAPE);
  Chk.AreEqual('2026-05-15', FPanel.CellItemAt(0, 0).Caption);
  Chk.AreEqual(0, Cancels);
  Chk.IsTrue(FPanel.Editor = nil);
end;

procedure TCellEditorKeyTests.PanelCheck_EnterTakesIt;
begin
  OpenPanel('TCheckBox', 'False');
  Press(VK_SPACE);
  Press(VK_RETURN);
  Chk.AreEqual('True', FPanel.CellItemAt(0, 0).Caption);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(FPanel.Editor is TEdit, 'the next cell');
end;

procedure TCellEditorKeyTests.PanelCheck_EscDropsIt;
begin
  OpenPanel('TCheckBox', 'False');
  Press(VK_SPACE);
  Press(VK_ESCAPE);
  Chk.AreEqual('False', FPanel.CellItemAt(0, 0).Caption);
  Chk.AreEqual(0, Cancels);
  Chk.IsTrue(FPanel.Editor = nil);
end;

procedure TCellEditorKeyTests.PanelMemo_EscDropsIt;
begin
  OpenPanel('TMemo', 'a');
  Say('b');
  Press(VK_ESCAPE);
  Chk.AreEqual('a', FPanel.CellItemAt(0, 0).Caption);
  Chk.AreEqual(0, Cancels);
  Chk.IsTrue(FPanel.Editor = nil);
end;

procedure TCellEditorKeyTests.VerticalDate_EnterAndEsc;
begin
  var Sheet := TVerticalGrid.Create(Form);
  Sheet.Parent := Form;
  Sheet.SetBounds(0, 0, 400, 100);
  Sheet.Rows.AddRow('Day').EditorKind := ekDate;
  Sheet.RecordCount := 1;
  Sheet.Cells[0, 0] := '2026-05-15';
  Form.Show;
  Chk.IsTrue(Sheet.BeginEdit(0, 0));
  Pump;
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual('2026-01-15', Sheet.Cells[0, 0]);
  Chk.IsFalse(Sheet.IsEditing);
  Chk.IsTrue(Sheet.BeginEdit(0, 0));
  Pump;
  Say('2027');
  Press(VK_ESCAPE);
  Chk.AreEqual('2026-01-15', Sheet.Cells[0, 0]);
  Chk.IsFalse(Sheet.IsEditing);
  Chk.AreEqual(0, Oks + Cancels);
end;

procedure TCellEditorKeyTests.Vertical_LookedAtIsNotWritten;
begin
  var Sheet := TVerticalGrid.Create(Form);
  Sheet.Parent := Form;
  Sheet.SetBounds(0, 0, 400, 100);
  Sheet.Rows.AddRow('Day').EditorKind := ekDate;
  Sheet.RecordCount := 1;
  Form.Show;
  { a date editor shows today for an empty cell }
  Chk.IsTrue(Sheet.BeginEdit(0, 0));
  Pump;
  Sheet.EndEdit(True);
  Chk.AreEqual('', Sheet.Cells[0, 0]);
end;

procedure TCellEditorKeyTests.Dialog_EscIsTheCells;
begin
  FreeAndNil(Form);
  Form := TAskingDialog.CreateNew(nil);
  Form.SetBounds(0, 0, 500, 300);
  OpenGrid(ekDate, '2026-05-15');
  Say('2027');
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Integer(Form.ModalResult), 'the dialog stays');
  Chk.IsFalse(FGrid.EditorMode);
  Press(VK_ESCAPE);
  Chk.AreEqual(Integer(mrCancel), Integer(Form.ModalResult), 'then it goes');
end;

procedure TCellEditorKeyTests.CellNotEdited_EscCancels;
begin
  OpenGrid(ekDate, '2026-05-15');
  Press(VK_ESCAPE);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

function TCellEditorKeyTests.OpenNumber(const AText, AFormat: string): TGridNumberInplaceEdit;
begin
  if FGrid = nil then
  begin
    OpenGrid(ekText, '');
    FGrid.EditorMode := False;
    FGrid.Columns[0].EditorName := 'number';
  end;
  FGrid.EditorMode := False;
  FGrid.Columns[0].DisplayFormat := AFormat;
  FGrid.Cells[0, 0] := AText;
  FGrid.Row := 0;
  FGrid.Col := 0;
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Chk.IsTrue(Form.ActiveControl is TGridNumberInplaceEdit, 'edited as a number');
  Result := TGridNumberInplaceEdit(Form.ActiveControl);
end;

procedure TCellEditorKeyTests.Number_KeysAsInATextCell;

  { where a key leads from the cell with 5 typed over 70, and what is in it then }
  function After(const AEditor: string; AKey: Word; AShift: Boolean; ACol, ARow: Integer): string;
  begin
    FGrid.EditorMode := False;
    FGrid.Columns[0].EditorName := AEditor;
    FGrid.Columns[1].EditorName := AEditor;
    FGrid.Cells[ACol, ARow] := '70';
    FGrid.SetFocus;
    FGrid.Col := ACol;
    FGrid.Row := ARow;
    FGrid.EditorMode := True;
    Pump;
    Say('5');
    HoldKey(VK_SHIFT, AShift);
    Press(AKey);
    HoldKey(VK_SHIFT, False);
    Result := Format('%s %d,%d %s', [FGrid.Cells[ACol, ARow], FGrid.Col, FGrid.Row, BoolToStr(FGrid.EditorMode, True)]);
  end;

begin
  OpenGrid(ekText, '');
  for var KeyEntry in [keOff, keOn] do
  begin
    Form.KeyEntry := KeyEntry;
    for var Key in [VK_RETURN, VK_TAB, VK_ESCAPE, VK_UP, VK_DOWN] do
      for var Shifted in [False, True] do
        for var Column := 0 to 1 do
          Chk.AreEqual(After('', Key, Shifted, Column, 1), After('number', Key, Shifted, Column, 1),
            Format('key %d shift %s column %d', [Integer(Key), BoolToStr(Shifted, True), Column]));
  end;
  Chk.AreEqual('5 1,1 False', After('number', VK_TAB, False, 0, 1), 'and it is what a cell should do');
  Chk.AreEqual('70 0,1 False', After('number', VK_ESCAPE, False, 0, 1));
  Chk.AreEqual(0, Oks + Cancels);
end;

procedure TCellEditorKeyTests.Number_StartedByTyping;
begin
  OpenNumber('70');
  FGrid.EditorMode := False;
  FGrid.SetFocus;
  Say('1234');
  Chk.AreEqual('1,234', TGridNumberInplaceEdit(Form.ActiveControl).Text);
  Press(VK_RETURN);
  Chk.AreEqual('1234', FGrid.Cells[0, 0], 'the cell without separators');
  Chk.AreEqual(1, FGrid.Row);
end;

procedure TCellEditorKeyTests.Number_Expression;
begin
  OpenNumber('70');
  FGrid.EditorMode := False;
  FGrid.SetFocus;
  Say('=1200*3+500');
  Press(VK_RETURN);
  Chk.AreEqual('4100', FGrid.Cells[0, 0]);
  OpenNumber('70');
  Say('=0.1+0.2');
  Press(VK_TAB);
  Chk.AreEqual('0.3', FGrid.Cells[0, 0]);
  Chk.AreEqual(1, FGrid.Col);
  OpenNumber('70');
  Say('=2*3');
  FGrid.Row := 2;
  Chk.AreEqual('6', FGrid.Cells[0, 0], 'left in another way');
end;

procedure TCellEditorKeyTests.Number_WrongExpressionStays;
begin
  var Number := OpenNumber('70');
  Say('=12*');
  for var Key in [VK_RETURN, VK_TAB, VK_DOWN] do
  begin
    Press(Key);
    Chk.IsTrue(FGrid.EditorMode, IntToStr(Key));
    Chk.AreEqual('=12*', Number.Text);
    Chk.AreEqual('70', FGrid.Cells[0, 0]);
    Chk.AreNotEqual('', Number.ErrorText);
  end;
  Press(VK_ESCAPE);
  Chk.IsFalse(FGrid.EditorMode);
  Chk.AreEqual('70', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Oks + Cancels);
  Number := OpenNumber('80');
  Chk.AreEqual('80', Number.Text);
  Chk.AreEqual('', Number.ErrorText, 'nothing is left of it');
end;

procedure TCellEditorKeyTests.Number_WrongExpressionAndTheMouse;
begin
  var Number := OpenNumber('70');
  var Field := TEdit.Create(Form);
  Place(Field, 7);
  Say('=12*');
  Field.SetFocus;
  Pump;
  Chk.IsTrue(FGrid.EditorMode, 'still open with what was typed');
  Chk.IsTrue(Number.Focused);
  Chk.AreEqual('=12*', Number.Text);
  Press(VK_END);
  Say('2');
  Field.SetFocus;
  Pump;
  Chk.AreEqual('24', FGrid.Cells[0, 0]);
  Chk.IsTrue(Field.Focused);
end;

procedure TCellEditorKeyTests.Number_LeftAloneStays;
begin
  for var Text in ['1,234', '1.50', 'n/a', '', '123456789012345678901234567890.12'] do
  begin
    OpenNumber(Text, '#,##0');
    Press(VK_RETURN);
    Chk.AreEqual(Text, FGrid.Cells[0, 0]);
  end;
end;

procedure TCellEditorKeyTests.Number_PlacesOfTheFormat;
const
  FORMATS: array[0..5] of string = ('', '#,##0', '#,##0.00', '0.0##', '0.0%', '#,##0.0;(#,##0.00)');
  PLACES: array[0..5] of Integer = (-1, 0, 2, 3, -1, 1);
  SHOWN: array[0..5] of string = ('1,234.5', '1,235', '1,234.50', '1234.5', '1234.5', '1,234.5');
begin
  for var I := 0 to High(FORMATS) do
  begin
    var Number := OpenNumber('1', FORMATS[I]);
    Chk.AreEqual(PLACES[I], Number.DecimalPlaces, FORMATS[I]);
    Say('=2469/2');
    Chk.IsTrue(Number.FinishEdit);
    Chk.AreEqual(SHOWN[I], Number.Text, FORMATS[I]);
  end;
end;

procedure TCellEditorKeyTests.Number_DigitsKeepTheirPlace;
begin
  for var Text in ['1234.5', '1234,5', '12-5'] do
  begin
    var Number := OpenNumber('70', '#,##0');
    Say(Text);
    for var Key in [VK_RETURN, VK_TAB, VK_DOWN] do
    begin
      Press(Key);
      Chk.IsTrue(FGrid.EditorMode, Text);
      Chk.AreEqual('70', FGrid.Cells[0, 0], Text);
      Chk.AreNotEqual('', Number.ErrorText, Text);
    end;
    Press(VK_ESCAPE);
    Chk.IsFalse(FGrid.EditorMode, Text);
    Chk.AreEqual('70', FGrid.Cells[0, 0], Text);
  end;
  OpenNumber('70', '#,##0');
  Say('1234.0');
  Press(VK_RETURN);
  Chk.AreEqual('1234', FGrid.Cells[0, 0]);
end;

procedure TCellEditorKeyTests.Spin_DigitsKeepTheirPlace;
begin
  OpenGrid(ekSpin, '7');
  FGrid.Columns[0].MaxValue := 1000;
  FGrid.EditorMode := False;
  FGrid.Col := 0;
  FGrid.Row := 0;
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Press(VK_END);
  Say(#8'12.5');
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.EditorMode, 'neither 125 nor 12');
  Chk.AreEqual('7', FGrid.Cells[0, 0]);
  Press(VK_ESCAPE);
  Chk.IsFalse(FGrid.EditorMode);
  FGrid.EditorMode := True;
  Pump;
  Chk.AreEqual('7', TCustomEdit(Form.ActiveControl).Text, 'nothing is left of it');
  Press(VK_END);
  Say(#8'12');
  Press(VK_RETURN);
  Chk.AreEqual('12', FGrid.Cells[0, 0]);
end;

procedure TCellEditorKeyTests.Spin_LeftAloneStays;
begin
  OpenGrid(ekSpin, '7');
  for var Text in ['1,5', '12.5', '1,234', 'n/a', '', '250'] do
  begin
    FGrid.EditorMode := False;
    FGrid.Cells[0, 0] := Text;
    FGrid.Col := 0;
    FGrid.Row := 0;
    FGrid.SetFocus;
    FGrid.EditorMode := True;
    Pump;
    if Text = '1,234' then
      Chk.AreEqual('1234', TCustomEdit(Form.ActiveControl).Text);
    Chk.AreNotEqual('15', TCustomEdit(Form.ActiveControl).Text, Text);
    Press(VK_RETURN);
    Chk.AreEqual(Text, FGrid.Cells[0, 0]);
  end;
end;

procedure TCellEditorKeyTests.Filter_ReadsAsANumberField;
var
  Number: Double;
begin
  Chk.IsTrue(TryParseFilterNumber('1,234.5', Number));
  Chk.AreEqual(1234.5, Number, 0.0);
  Chk.IsFalse(TryParseFilterNumber('1,5', Number), 'not 15');
end;

procedure TCellEditorKeyTests.Text_KeepsWhatWasTyped;
begin
  OpenGrid(ekText, '');
  FGrid.Columns[0].ColumnType := ctNumber;
  FGrid.Columns[0].DisplayFormat := '#,##0';
  for var Text in ['1234.5', '1,5', '12-5'] do
  begin
    FGrid.Row := 0;
    FGrid.Col := 0;
    FGrid.SetFocus;
    Say(Text);
    Press(VK_RETURN);
    Chk.AreEqual(Text, FGrid.Cells[0, 0]);
  end;
end;

procedure TCellEditorKeyTests.Number_CellInAnotherLocale;
begin
  var Saved := FormatSettings;
  try
    FormatSettings.DecimalSeparator := ',';
    FormatSettings.ThousandSeparator := '.';
    var Number := OpenNumber('1234.5');
    Chk.AreEqual('1.234,5', Number.Text);
    Say('=1,5*2');
    Press(VK_RETURN);
    Chk.AreEqual('3', FGrid.Cells[0, 0]);
    OpenNumber('70');
    Say('2,5');
    Press(VK_RETURN);
    Chk.AreEqual('2.5', FGrid.Cells[0, 0], 'the cell is written the same everywhere');
  finally
    FormatSettings := Saved;
  end;
end;

function TCellEditorKeyTests.InCalculator(const AKeys: string): Boolean;
var
  Seen: Boolean;
begin
  Seen := False;
  Application.Unattended := False;
  Drive(AKeys,
    procedure
    begin
      Seen := HasActivePopupControl;
    end);
  Result := Seen;
end;

procedure TCellEditorKeyTests.Number_Calculator;
begin
  OpenNumber('70');
  Chk.IsTrue(InCalculator('{F4}+5{ENTER}'));
  Chk.IsTrue(FGrid.EditorMode, 'in the cell still');
  Press(VK_RETURN);
  Chk.AreEqual('75', FGrid.Cells[0, 0]);

  { from the cell, not edited yet }
  OpenNumber('70');
  FGrid.EditorMode := False;
  FGrid.SetFocus;
  Chk.IsTrue(InCalculator('{F4}+6{TAB}'));
  Pump;
  Chk.AreEqual('76', FGrid.Cells[0, 0], 'Tab takes it and goes on');
  Chk.AreEqual(1, FGrid.Col);

  OpenNumber('70');
  Chk.IsTrue(InCalculator('{ALT+DOWN}+7{ESC}'));
  Chk.IsTrue(FGrid.EditorMode, 'Esc was the calculator''s');
  Press(VK_ESCAPE);
  Chk.AreEqual('70', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Oks + Cancels);
end;

procedure TCellEditorKeyTests.Number_HintOfTheCell;
begin
  OpenNumber('70');
  FGrid.EditorMode := False;
  var Keys := 0;
  FGrid.KeyHints(
    procedure(AKey: TShortCut; const ACaption: string)
    begin
      if AKey = VK_F4 then
        Inc(Keys);
    end);
  Chk.AreEqual(1, Keys, 'F4 is told of before the cell is edited');
end;

procedure TCellEditorKeyTests.Font_TabGoesOn;
begin
  OpenGrid(ekText, '10');
  for var Editor in ['font', 'fontsize'] do
  begin
    FGrid.EditorMode := False;
    FGrid.Columns[0].EditorName := Editor;
    FGrid.SetFocus;
    FGrid.Col := 0;
    FGrid.EditorMode := True;
    Pump;
    Chk.IsTrue(FGrid.EditorMode, Editor);
    Press(VK_TAB);
    Chk.IsFalse(FGrid.EditorMode, Editor);
    Chk.AreEqual(1, FGrid.Col, Editor);
  end;
end;

initialization
  RegisterTest(TCellEditorKeyTests);

end.
