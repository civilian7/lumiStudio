{ What used to need the mouse: the buttons in a field, a period from the calendar, the list of a grid's cell, the way out
  of a grid, and the keys a program gives a meaning to (Vcl.FieldKeys). }
unit KeyMouselessTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.FieldKeys,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ShortCuts,
  Vcl.ActionList,
  Vcl.Edit,
  Vcl.ButtonEdit,
  Vcl.Calculator,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.DateRangePicker,
  Vcl.DateTimePicker,
  Vcl.DropDownButton,
  Vcl.Grid,
  Vcl.GridEditorAdapters,
  Vcl.Memo,
  Vcl.NumberEdit,
  Vcl.PopupControl,
  Vcl.Bar.Popup,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyMouselessTests = class(TKeyTestCase)
  private
    FBefore, FAfter: TEdit;
    FField: TButtonEdit;
    FRange: TDateRangePicker;
    FGrid: TGrid;
    FPressed: string;
    FWasOpen: Boolean;
    FTakesKey: Boolean;
    procedure Around(AControl: TCustomControl);
    procedure UseField;
    procedure UseRange(AHasOne: Boolean = True);
    procedure UseGrid(AKind: TEditorKind);
    procedure NotePress(Sender: TObject);
    procedure TakeKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Refuse(Sender: TObject; ACol, ADataRow: Integer; const AValue: string; var AErrorText: string;
      var AAccept: Boolean);
    procedure LookIfOpen;
    procedure PressAlt(AKey: Word);
    procedure CheckRange(AFrom, ATo: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the buttons in a field }
    procedure Button_F4;
    procedure Button_AltDown;
    procedure Button_ItsOwnKey;
    procedure Button_TheProgramFirst;
    procedure Button_TurnedOff;
    procedure Button_HeldDownOnce;
    procedure Button_PasswordStaysHidden;
    procedure Button_ListKeepsItsF4;
    procedure Opens_Calculator;
    procedure Opens_Color;
    procedure Opens_DropDownButton;
    { a period }
    procedure Range_StartEnterEndEnter;
    procedure Range_OneDay;
    procedure Range_ShiftThenEnter;
    procedure Range_OpenAndCloseKeepsIt;
    procedure Range_EscDropsWhatWasMoved;
    procedure Range_EscAsBeforeWhenOff;
    procedure Range_TabTakes;
    procedure Range_Today;
    { a grid }
    procedure Grid_F4OpensTheList;
    procedure Grid_AltDownOpensTheList;
    procedure Grid_F4OpensTheCalendar;
    procedure Grid_F4OnTextIsNothing;
    procedure Grid_TabPastTheEnd;
    procedure Grid_TabPastTheEndFromTheEditor;
    procedure Grid_ShiftTabBeforeTheStart;
    procedure Grid_TabStaysWhenOff;
    procedure Grid_CtrlTabLeaves;
    procedure Grid_CopyFromAbove;
    procedure Memo_CtrlTabLeaves;
    { the program's own keys }
    procedure Keys_InAField;
    procedure Keys_OnlyWhereTheyApply;
    procedure Keys_PassedOn;
    procedure Keys_FormBeforeProgram;
    procedure Keys_NotOnAButton;
    procedure Keys_TheGridOfACell;
    procedure Keys_NotWhileAListIsOpen;
    procedure Keys_BeforeAnAction;
    procedure Keys_HeldDownOnce;
  end;

implementation

procedure TKeyMouselessTests.SetUp;
begin
  inherited;
  FPressed := '';
  FWasOpen := False;
  FTakesKey := False;
  Form.KeyEntry := keOn;
  Application.Unattended := False;
end;

procedure TKeyMouselessTests.TearDown;
begin
  HoldKey(VK_CONTROL, False);
  HoldKey(VK_MENU, False);
  Application.FieldKeys.Clear;
  inherited;
end;

procedure TKeyMouselessTests.Around(AControl: TCustomControl);
begin
  FBefore := TEdit.Create(Form);
  Place(FBefore, 0);
  if AControl is TGrid then
  begin
    AControl.Parent := Form;
    AControl.SetBounds(10, 50, 400, 150);
  end
  else
    Place(AControl, 1);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 7);
  FBefore.TabOrder := 0;
  AControl.TabOrder := 1;
  FAfter.TabOrder := 2;
  Ok.TabOrder := 100;
  Cancel.TabOrder := 101;
  Form.Show;
  AControl.SetFocus;
  Pump;
end;

procedure TKeyMouselessTests.NotePress(Sender: TObject);
begin
  FPressed := FPressed + (if Sender is TButtonEditItem then TButtonEditItem(Sender).IconName else 'x') + ';';
end;

procedure TKeyMouselessTests.TakeKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if FTakesKey then
    Key := 0;
end;

procedure TKeyMouselessTests.LookIfOpen;
begin
  FWasOpen := HasActivePopupControl or HasActivePopup;
end;

procedure TKeyMouselessTests.PressAlt(AKey: Word);
begin
  HoldKey(VK_MENU, True);
  PostMessage(Form.Handle, WM_SYSKEYDOWN, AKey, 1 or (1 shl 29));
  Pump;
  HoldKey(VK_MENU, False);
end;

{ ---- the buttons in a field ---- }

procedure TKeyMouselessTests.UseField;
begin
  FField := TButtonEdit.Create(Form);
  FField.OnKeyDown := TakeKey;
  FField.Buttons.Add('left', bpLeft).OnClick := NotePress;
  FField.Buttons.Add('search', bpRight).OnClick := NotePress;
  FField.Buttons.Add('clear', bpRight).OnClick := NotePress;
  Around(FField);
end;

procedure TKeyMouselessTests.Button_F4;
begin
  UseField;
  Press(VK_F4);
  Chk.AreEqual('search;', FPressed, 'the first at the right');
  Chk.IsTrue(FField.Focused);
end;

procedure TKeyMouselessTests.Button_AltDown;
begin
  UseField;
  PressAlt(VK_DOWN);
  Chk.AreEqual('search;', FPressed);
end;

procedure TKeyMouselessTests.Button_ItsOwnKey;
begin
  UseField;
  FField.Buttons[2].ShortCut := ShortCut(VK_F6, []);
  FField.Buttons[0].ShortCut := ShortCut(VK_F4, []);
  Press(VK_F6);
  Press(VK_F4);
  Chk.AreEqual('clear;left;', FPressed, 'one that was said wins over F4''s own');
end;

procedure TKeyMouselessTests.Button_TheProgramFirst;
begin
  UseField;
  FTakesKey := True;
  Press(VK_F4);
  Chk.AreEqual('', FPressed);
end;

procedure TKeyMouselessTests.Button_TurnedOff;
begin
  UseField;
  FField.Buttons[1].Enabled := False;
  FField.Buttons[2].Visible := False;
  Press(VK_F4);
  Chk.AreEqual('left;', FPressed);
end;

procedure TKeyMouselessTests.Button_HeldDownOnce;
begin
  UseField;
  Press(VK_F4, 5);
  Chk.AreEqual('search;', FPressed);
end;

procedure TKeyMouselessTests.Button_PasswordStaysHidden;
begin
  var Secret := TPasswordEdit.Create(Form);
  Around(Secret);
  Say('ab');
  var Shown := Secret.Text;
  Press(VK_F4);
  PressAlt(VK_DOWN);
  Chk.AreEqual(Shown, Secret.Text);
end;

procedure TKeyMouselessTests.Button_ListKeepsItsF4;
begin
  var Combo := TComboBox.Create(Form);
  Combo.Items.CommaText := 'a,b';
  Combo.Buttons.Add('search', bpRight).OnClick := NotePress;
  Around(Combo);
  Drive('{F4}{DOWN}{ENTER}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  Chk.AreEqual('', FPressed);
  Chk.AreEqual('a', Combo.Text);
end;

procedure TKeyMouselessTests.Opens_Calculator;
begin
  var Calc := TCalcEdit.Create(Form);
  Around(Calc);
  Drive('{F4}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  Chk.AreEqual(0, Cancels);
  Drive('{F4}1+2={RIGHT}');
  Chk.IsTrue(Abs(Calc.Value - 3) < 0.001);
  Chk.IsTrue(Calc.Focused);
end;

procedure TKeyMouselessTests.Opens_Color;
begin
  Around(TColorButton.Create(Form));
  Drive('{F4}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  FWasOpen := False;
  Drive('{ALT+DOWN}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
end;

procedure TKeyMouselessTests.Opens_DropDownButton;
begin
  var Choice := TDropDownButton.Create(Form);
  Choice.Items.Add('one');
  Choice.OnClick := NotePress;
  Around(Choice);
  Drive('{F4}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
end;

{ ---- a period ---- }

procedure TKeyMouselessTests.UseRange(AHasOne: Boolean);
begin
  FRange := TDateRangePicker.Create(Form);
  if AHasOne then
    FRange.SetRange(EncodeDate(2026, 3, 10), EncodeDate(2026, 3, 12));
  Around(FRange);
end;

procedure TKeyMouselessTests.CheckRange(AFrom, ATo: Integer);
begin
  Chk.AreEqual(Format('2026-03-%.2d 2026-03-%.2d', [AFrom, ATo]),
    FormatDateTime('yyyy-mm-dd', FRange.StartDate) + ' ' + FormatDateTime('yyyy-mm-dd', FRange.EndDate));
end;

procedure TKeyMouselessTests.Range_StartEnterEndEnter;
begin
  UseRange;
  Drive('{F4}{RIGHT}{ENTER}{RIGHT}{RIGHT}{ENTER}');
  CheckRange(11, 13);
  Chk.IsTrue(FRange.Focused);
end;

procedure TKeyMouselessTests.Range_OneDay;
begin
  UseRange;
  Drive('{F4}{RIGHT}{ENTER}{ENTER}');
  CheckRange(11, 11);
end;

procedure TKeyMouselessTests.Range_ShiftThenEnter;
begin
  UseRange;
  Drive('{F4}{RIGHT}{SHIFT+RIGHT}{SHIFT+RIGHT}{ENTER}');
  CheckRange(11, 13);
end;

procedure TKeyMouselessTests.Range_OpenAndCloseKeepsIt;
begin
  UseRange;
  Drive('{F4}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  CheckRange(10, 12);
  Drive('{F4}{ENTER}');
  CheckRange(10, 12);
  Form.KeyEntry := keOff;
  Drive('{F4}{ESC}');
  CheckRange(10, 12);
end;

procedure TKeyMouselessTests.Range_EscDropsWhatWasMoved;
begin
  UseRange;
  Drive('{F4}{RIGHT}{SHIFT+RIGHT}{ESC}');
  CheckRange(10, 12);
  Drive('{F4}{T}{ESC}');
  CheckRange(10, 12);
  Chk.AreEqual(0, Cancels);
end;

procedure TKeyMouselessTests.Range_EscAsBeforeWhenOff;
begin
  UseRange;
  Form.KeyEntry := keOff;
  Drive('{F4}{RIGHT}{SHIFT+RIGHT}{ESC}');
  CheckRange(11, 12);
end;

procedure TKeyMouselessTests.Range_TabTakes;
begin
  UseRange;
  Drive('{F4}{RIGHT}{ENTER}{RIGHT}{TAB}');
  CheckRange(11, 12);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyMouselessTests.Range_Today;
begin
  UseRange(False);
  Drive('{F4}{T}{ENTER}{ENTER}');
  Chk.AreEqual(FormatDateTime('yyyy-mm-dd', Date), FormatDateTime('yyyy-mm-dd', FRange.StartDate));
  Chk.AreEqual(FormatDateTime('yyyy-mm-dd', Date), FormatDateTime('yyyy-mm-dd', FRange.EndDate));
end;

{ ---- a grid ---- }

procedure TKeyMouselessTests.UseGrid(AKind: TEditorKind);
begin
  FGrid := TGrid.Create(Form);
  for var I := 0 to 1 do
  begin
    FGrid.Columns.Add.Width := 150;
    FGrid.Columns[I].EditorKind := AKind;
    FGrid.Columns[I].PickList.CommaText := 'a,b';
  end;
  FGrid.Options := FGrid.Options - [goReadOnly];
  FGrid.RowCount := 3;
  Around(FGrid);
  FGrid.Col := 0;
  FGrid.Row := 0;
end;

procedure TKeyMouselessTests.Refuse(Sender: TObject; ACol, ADataRow: Integer; const AValue: string; var AErrorText: string;
  var AAccept: Boolean);
begin
  AAccept := False;
end;

procedure TKeyMouselessTests.Grid_F4OpensTheList;
begin
  UseGrid(ekDropDown);
  Drive('{F4}{DOWN}{ENTER}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  Pump;
  FGrid.EditorMode := False;
  Chk.AreEqual('a', FGrid.Cells[0, 0]);
end;

procedure TKeyMouselessTests.Grid_AltDownOpensTheList;
begin
  UseGrid(ekDropDown);
  Drive('{ALT+DOWN}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  Chk.AreEqual(0, FGrid.Row, 'not a row down');
end;

procedure TKeyMouselessTests.Grid_F4OpensTheCalendar;
begin
  UseGrid(ekDate);
  FGrid.Cells[0, 0] := '2026-03-10';
  Drive('{F4}{RIGHT}{ENTER}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  FGrid.EditorMode := False;
  Chk.AreEqual('2026-03-11', FGrid.Cells[0, 0]);
end;

procedure TKeyMouselessTests.Grid_F4OnTextIsNothing;
begin
  UseGrid(ekText);
  Press(VK_F4);
  Chk.IsFalse(FGrid.EditorMode);
  PressAlt(VK_DOWN);
  Chk.IsFalse(FGrid.EditorMode);
end;

procedure TKeyMouselessTests.Grid_TabPastTheEnd;
begin
  UseGrid(ekText);
  Press(VK_TAB);
  Chk.AreEqual(1, FGrid.Col);
  Press(VK_TAB);
  Chk.AreEqual(1, FGrid.Row, 'the next row');
  FGrid.Row := 2;
  FGrid.Col := 1;
  Press(VK_TAB);
  Chk.IsTrue(FAfter.Focused, 'and from the last cell the next field');
end;

procedure TKeyMouselessTests.Grid_TabPastTheEndFromTheEditor;
begin
  UseGrid(ekText);
  FGrid.Row := 2;
  FGrid.Col := 1;
  FGrid.EditorMode := True;
  Pump;
  Say('7');
  Press(VK_TAB);
  Chk.AreEqual('7', FGrid.Cells[1, 2]);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyMouselessTests.Grid_ShiftTabBeforeTheStart;
begin
  UseGrid(ekText);
  HoldKey(VK_SHIFT, True);
  Press(VK_TAB);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(FBefore.Focused);
end;

procedure TKeyMouselessTests.Grid_TabStaysWhenOff;
begin
  UseGrid(ekText);
  Form.KeyEntry := keOff;
  FGrid.Row := 2;
  FGrid.Col := 1;
  Press(VK_TAB);
  Chk.IsTrue(FGrid.Focused);
  Chk.AreEqual(1, FGrid.Col);
end;

procedure TKeyMouselessTests.Grid_CtrlTabLeaves;
begin
  UseGrid(ekText);
  Form.KeyEntry := keOff;
  HoldKey(VK_CONTROL, True);
  Press(VK_TAB);
  Chk.IsTrue(FAfter.Focused, 'on any form');
  FGrid.SetFocus;
  HoldKey(VK_CONTROL, False);
  FGrid.EditorMode := True;
  Pump;
  Say('7');
  HoldKey(VK_CONTROL, True);
  HoldKey(VK_SHIFT, True);
  Press(VK_TAB);
  HoldKey(VK_SHIFT, False);
  HoldKey(VK_CONTROL, False);
  Chk.IsTrue(FBefore.Focused, 'from the editor too');
  Chk.AreEqual('7', FGrid.Cells[0, 0]);
end;

procedure TKeyMouselessTests.Grid_CopyFromAbove;
begin
  UseGrid(ekText);
  FGrid.Cells[0, 0] := 'kim';
  Chk.IsFalse(FGrid.CopyFromAbove, 'nothing above');
  FGrid.Row := 1;
  Chk.IsTrue(FGrid.CopyFromAbove);
  Chk.AreEqual('kim', FGrid.Cells[0, 1]);
  FGrid.Undo;
  Chk.AreEqual('', FGrid.Cells[0, 1]);
  FGrid.EditorMode := True;
  Pump;
  Say('x');
  Chk.IsTrue(FGrid.CopyFromAbove, 'while it is typed into');
  Chk.AreEqual('kim', FGrid.Cells[0, 1]);
  FGrid.Row := 2;
  FGrid.OnValidateEdit := Refuse;
  Chk.IsFalse(FGrid.CopyFromAbove);
  Chk.AreEqual('', FGrid.Cells[0, 2]);
  FGrid.OnValidateEdit := nil;
  FGrid.Options := FGrid.Options + [goReadOnly];
  Chk.IsFalse(FGrid.CopyFromAbove);
  Chk.AreEqual('', FGrid.Cells[0, 2]);
end;

procedure TKeyMouselessTests.Memo_CtrlTabLeaves;
begin
  var Notes := TMemo.Create(Form);
  Notes.WantTabs := True;
  Around(Notes);
  Press(VK_TAB);
  Chk.AreEqual(#9, Notes.Text);
  HoldKey(VK_CONTROL, True);
  Press(VK_TAB);
  HoldKey(VK_CONTROL, False);
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual(#9, Notes.Text);
end;

{ ---- the program's own keys ---- }

procedure TKeyMouselessTests.Keys_InAField;
begin
  UseField;
  Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + AField.ClassName + ';';
      (AField as TEdit).Text := '0101';
    end);
  FAfter.SetFocus;
  Press(VK_F2);
  Chk.AreEqual('TEdit;', FPressed);
  Chk.AreEqual('0101', FAfter.Text);
end;

procedure TKeyMouselessTests.Keys_OnlyWhereTheyApply;
begin
  UseField;
  Application.FieldKeys.Add(ShortCut(VK_F4, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'mine;';
    end,
    function(AField: TControl): Boolean
    begin
      Result := AField = FAfter;
    end);
  Press(VK_F4);
  FAfter.SetFocus;
  Press(VK_F4);
  Chk.AreEqual('search;mine;', FPressed);
end;

procedure TKeyMouselessTests.Keys_PassedOn;
begin
  UseField;
  Application.FieldKeys.Add(ShortCut(VK_F4, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'no;';
      AHandled := False;
    end);
  Press(VK_F4);
  Chk.AreEqual('no;search;', FPressed);
end;

procedure TKeyMouselessTests.Keys_FormBeforeProgram;
begin
  UseField;
  var Its := Form.FieldKeys.Add(ShortCut(VK_F2, []), 'Form',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'form;';
    end);
  Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Program',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'program;';
    end);
  Press(VK_F2);
  Form.FieldKeys.Remove(Its);
  Press(VK_F2);
  Chk.AreEqual('form;program;', FPressed);
end;

procedure TKeyMouselessTests.Keys_NotOnAButton;
begin
  UseField;
  Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'x;';
    end);
  Ok.SetFocus;
  Press(VK_F2);
  Chk.AreEqual('', FPressed);
end;

procedure TKeyMouselessTests.Keys_TheGridOfACell;
begin
  UseGrid(ekText);
  FGrid.Cells[0, 0] := 'kim';
  FGrid.Row := 1;
  Application.FieldKeys.Add(ShortCut(VK_F8, []), 'Above',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      AHandled := (AField is TCustomGrid) and TCustomGrid(AField).CopyFromAbove;
    end);
  FGrid.EditorMode := True;
  Pump;
  Say('x');
  Press(VK_F8);
  Chk.AreEqual('kim', FGrid.Cells[0, 1]);
end;

procedure TKeyMouselessTests.Keys_NotWhileAListIsOpen;
begin
  var Combo := TComboBox.Create(Form);
  Combo.Items.CommaText := 'a,b';
  Around(Combo);
  Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'x;';
    end);
  Drive('{F4}{F2}{ESC}', LookIfOpen);
  Chk.IsTrue(FWasOpen);
  Chk.AreEqual('', FPressed);
end;

procedure TKeyMouselessTests.Keys_BeforeAnAction;
begin
  UseField;
  var List := TActionList.Create(Form);
  var Everywhere := TAction.Create(Form);
  Everywhere.ActionList := List;
  Everywhere.ShortCut := ShortCut(VK_F2, []);
  Everywhere.OnExecute := NotePress;
  var Key := Form.FieldKeys.Add(ShortCut(VK_F2, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'field;';
    end);
  Press(VK_F2);
  Chk.AreEqual('field;', FPressed, 'the narrower meaning');
  Form.FieldKeys.Remove(Key);
  Press(VK_F2);
  Chk.AreEqual('field;x;', FPressed);
end;

procedure TKeyMouselessTests.Keys_HeldDownOnce;
begin
  UseField;
  Application.FieldKeys.Add(ShortCut(VK_F4, []), 'Help',
    procedure(AField: TControl; var AHandled: Boolean)
    begin
      FPressed := FPressed + 'x;';
    end);
  Press(VK_F4, 4);
  Chk.AreEqual('x;', FPressed);
end;

initialization
  RegisterTest(TKeyMouselessTests);

end.
