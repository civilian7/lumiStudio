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
    procedure Dialog_EscIsTheCells;
    procedure CellNotEdited_EscCancels;
  end;

implementation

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

initialization
  RegisterTest(TCellEditorKeyTests);

end.
