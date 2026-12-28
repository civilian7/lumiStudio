{ KeyEntry: a form filled in with the keyboard alone. Enter, the arrows and Esc between the fields, what a command finds
  that was not given the focus, and a scanner that ends with Enter. }
unit KeyEntryTests;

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
  Vcl.ShortCuts,
  Vcl.ActionList,
  Vcl.CheckControls,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.NumberEdit,
  Vcl.DateTimePicker,
  Vcl.Samples.Spin,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.WinXCtrls,
  Vcl.BarBase,
  Vcl.Bar,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  { clicked without the mouse }
  TOpenToolBar = class(TToolBar)
  end;

  TKeyEntryTests = class(TKeyTestCase)
  private
    FRuns: Integer;
    FSeen: string;
    FFirst, FSecond: TEdit;
    FNumber: TNumberEdit;
    procedure Start(AControl: TCustomControl);
    procedure Settle;
    function  Edit(ARow: Integer): TEdit;
    function  Number(ARow: Integer): TNumberEdit;
    function  BadDate(ARow: Integer): TDateTimePicker;
    procedure SwallowDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Ran(Sender: TObject);
    function  Save: TAction;
    procedure PressSave;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Off_AsBefore;
    procedure App_FormsFollow;
    procedure App_FormSaysNo;
    procedure Inside_FollowsTheFormAround;
    procedure ReadyDialog_EnterConfirms;
    { Enter }
    procedure Enter_GoesOn;
    procedure Enter_PassesButtonsAndTabStopsThatArePressed;
    procedure Enter_ShiftGoesBack;
    procedure Enter_FirstShiftStays;
    procedure Enter_NoValueStays;
    procedure Enter_HeldDownMovesOnce;
    procedure Last_FocusesOkAndPressesNothing;
    procedure Last_SecondEnterPresses;
    procedure Last_DisabledOkStays;
    procedure Last_NoDefaultButtonStays;
    procedure Ctrl_PressesOkFromAnywhere;
    procedure Ctrl_FromAMemoToo;
    procedure Ctrl_DisabledOkMovesNothing;
    procedure Action_ButtonFromThisField;
    procedure Action_NextOnAFormThatIsOff;
    { up and down }
    procedure Arrows_GoByPlace;
    procedure Arrows_StopAtTheEnds;
    procedure Arrows_CheckBoxLeaves;
    procedure Arrows_NumberLeavesAndKeepsItsValue;
    procedure Arrows_AreTheirs;
    procedure Arrows_ProgramFirst;
    { Esc }
    procedure Esc_PutsBackThenCancels;
    procedure Esc_NotWhatTheProgramPutIn;
    procedure Esc_Number;
    procedure Esc_Spin;
    procedure Esc_Combo;
    procedure Esc_Date;
    procedure Esc_Memo;
    procedure Esc_SearchIsCleared;
    procedure Esc_AfterASaveIsTheSaved;
    { commands that do not take the focus }
    procedure Command_FindsTheValue;
    procedure Command_NoValueDoesNotRun;
    procedure Command_ActionLeftOut;
    procedure Command_AppTurnsItOff;
    procedure Command_OffFormToo;
    procedure Command_SpeedButton;
    procedure Command_ToolBar;
    procedure Command_ToolBarNoValue;
    procedure Command_Menu;
    { a scanner in keyboard mode, no component }
    procedure Scan_IntoTheLastFieldDoesNotSave;
    procedure Scan_TwoEntersDoNotSave;
    procedure Scan_OntoTheButtonDoesNotSave;
    procedure Scan_PersonsEnterAfterIt;
  end;

implementation

procedure TKeyEntryTests.SetUp;
begin
  inherited;
  FRuns := 0;
  FSeen := '';
  Form.KeyEntry := keOn;
  { an unattended form is never the active one, which shortcuts go by; the desktop is the test's own }
  Application.Unattended := False;
end;

procedure TKeyEntryTests.TearDown;
begin
  HoldKey(VK_SHIFT, False);
  HoldKey(VK_CONTROL, False);
  Application.KeyEntry := False;
  Application.FinishBeforeCommands := True;
  inherited;
end;

function TKeyEntryTests.Edit(ARow: Integer): TEdit;
begin
  Result := TEdit.Create(Form);
  Place(Result, ARow);
end;

function TKeyEntryTests.Number(ARow: Integer): TNumberEdit;
begin
  Result := TNumberEdit.Create(Form);
  Place(Result, ARow);
end;

{ with the focus and three digits of a year: no date }
function TKeyEntryTests.BadDate(ARow: Integer): TDateTimePicker;
begin
  Result := TDateTimePicker.Create(Form);
  Result.DateTime := EncodeDate(2026, 3, 10);
  Place(Result, ARow);
  Start(Result);
  Say('202');
end;

{ the buttons were made first; they come last here }
procedure TKeyEntryTests.Start(AControl: TCustomControl);
begin
  Ok.TabOrder := 100;
  Cancel.TabOrder := 101;
  Form.Show;
  AControl.SetFocus;
  Pump;
end;

{ longer than what follows an Enter by itself }
procedure TKeyEntryTests.Settle;
begin
  Sleep(150);
  Pump;
end;

procedure TKeyEntryTests.SwallowDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_DOWN then
    Key := 0;
end;

procedure TKeyEntryTests.Ran(Sender: TObject);
begin
  Inc(FRuns);
  if Assigned(FNumber) then
    FSeen := FNumber.ValueText;
end;

function TKeyEntryTests.Save: TAction;
begin
  var List := TActionList.Create(Form);
  Result := TAction.Create(Form);
  Result.ActionList := List;
  Result.ShortCut := ShortCut(Ord('S'), [ssCtrl]);
  Result.OnExecute := Ran;
end;

procedure TKeyEntryTests.PressSave;
begin
  HoldKey(VK_CONTROL, True);
  Press(Ord('S'));
  HoldKey(VK_CONTROL, False);
end;

procedure TKeyEntryTests.Off_AsBefore;
begin
  Form.KeyEntry := keApplication;
  FFirst := Edit(0);
  FSecond := Edit(1);
  Start(FFirst);
  Say('a');
  Press(VK_DOWN);
  Chk.IsTrue(FFirst.Focused, 'the arrow does nothing');
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
  Chk.AreEqual('a', FFirst.Text);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryTests.App_FormsFollow;
begin
  Form.KeyEntry := keApplication;
  Application.KeyEntry := True;
  Chk.IsTrue(Form.UsesKeyEntry);
  FFirst := Edit(0);
  FSecond := Edit(1);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FSecond.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.App_FormSaysNo;
begin
  Application.KeyEntry := True;
  Form.KeyEntry := keOff;
  FFirst := Edit(0);
  Edit(1);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryTests.Inside_FollowsTheFormAround;
begin
  var Inner := TForm.CreateNew(Form);
  Inner.Parent := Form;
  Chk.IsTrue(Inner.UsesKeyEntry);
  Form.KeyEntry := keOff;
  Application.KeyEntry := True;
  Chk.IsFalse(Inner.UsesKeyEntry);
  Inner.KeyEntry := keOn;
  Chk.IsTrue(Inner.UsesKeyEntry);
end;

procedure TKeyEntryTests.ReadyDialog_EnterConfirms;
begin
  Application.KeyEntry := True;
  var Dialog := autofree TReadyDialog.CreateNew(nil);
  Chk.IsFalse(Dialog.UsesKeyEntry);
end;

procedure TKeyEntryTests.Enter_GoesOn;
begin
  FFirst := Edit(0);
  FNumber := Number(1);
  FSecond := Edit(2);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FNumber.Focused);
  Press(VK_RETURN);
  Chk.IsTrue(FSecond.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Enter_PassesButtonsAndTabStopsThatArePressed;
begin
  FFirst := Edit(0);
  var Find := TButton.Create(Form);
  Place(Find, 1);
  FSecond := Edit(2);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FSecond.Focused, 'past the button beside the field');
  FFirst.SetFocus;
  Press(VK_TAB);
  Chk.IsTrue(Find.Focused, 'Tab still stops there');
end;

procedure TKeyEntryTests.Enter_ShiftGoesBack;
begin
  FFirst := Edit(0);
  FSecond := Edit(1);
  Start(FSecond);
  HoldKey(VK_SHIFT, True);
  Press(VK_RETURN);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(FFirst.Focused);
end;

procedure TKeyEntryTests.Enter_FirstShiftStays;
begin
  FFirst := Edit(0);
  Edit(1);
  Start(FFirst);
  HoldKey(VK_SHIFT, True);
  Press(VK_RETURN);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(FFirst.Focused, 'not round to the end');
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Enter_NoValueStays;
begin
  var Date := BadDate(0);
  FSecond := Edit(1);
  Press(VK_RETURN);
  Chk.IsTrue(Date.Focused, 'the date before is to be seen first');
  Press(VK_RETURN);
  Chk.IsTrue(FSecond.Focused, 'then on');
end;

procedure TKeyEntryTests.Enter_HeldDownMovesOnce;
begin
  FFirst := Edit(0);
  FSecond := Edit(1);
  Edit(2);
  Start(FFirst);
  Press(VK_RETURN, 5);
  Chk.IsTrue(FSecond.Focused);
end;

procedure TKeyEntryTests.Last_FocusesOkAndPressesNothing;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Press(VK_RETURN, 3);
  Chk.IsTrue(Ok.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Last_SecondEnterPresses;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Press(VK_RETURN);
  Settle;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryTests.Last_DisabledOkStays;
begin
  FFirst := Edit(0);
  Ok.Enabled := False;
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FFirst.Focused, 'not on Cancel');
end;

procedure TKeyEntryTests.Last_NoDefaultButtonStays;
begin
  FFirst := Edit(0);
  Ok.Default := False;
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FFirst.Focused);
end;

procedure TKeyEntryTests.Ctrl_PressesOkFromAnywhere;
begin
  FNumber := Number(0);
  FNumber.MaxValue := '100';
  FNumber.RangeAction := raClamp;
  WhenOk :=
    procedure
    begin
      FSeen := FNumber.ValueText;
    end;
  Edit(1);
  Start(FNumber);
  Say('500');
  HoldKey(VK_CONTROL, True);
  Press(VK_RETURN);
  HoldKey(VK_CONTROL, False);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('100', FSeen, 'finished first');
end;

procedure TKeyEntryTests.Ctrl_FromAMemoToo;
begin
  var Memo := TMemo.Create(Form);
  Place(Memo, 0);
  Start(Memo);
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Memo.Focused, 'Enter alone is a line');
  HoldKey(VK_CONTROL, True);
  Press(VK_RETURN);
  HoldKey(VK_CONTROL, False);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryTests.Ctrl_DisabledOkMovesNothing;
begin
  FFirst := Edit(0);
  Edit(1);
  Ok.Enabled := False;
  Start(FFirst);
  HoldKey(VK_CONTROL, True);
  Press(VK_RETURN);
  HoldKey(VK_CONTROL, False);
  Chk.IsTrue(FFirst.Focused);
  Chk.AreEqual(0, Oks + Cancels);
end;

procedure TKeyEntryTests.Action_ButtonFromThisField;
begin
  FFirst := Edit(0);
  FFirst.EnterAction := eaButton;
  Edit(1);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryTests.Action_NextOnAFormThatIsOff;
begin
  Form.KeyEntry := keOff;
  FFirst := Edit(0);
  FFirst.EnterAction := eaNext;
  FSecond := Edit(1);
  Start(FFirst);
  Press(VK_RETURN);
  Chk.IsTrue(FSecond.Focused);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks, 'the next one is as the form');
end;

procedure TKeyEntryTests.Arrows_GoByPlace;
begin
  FFirst := Edit(0);
  var Beside := TEdit.Create(Form);
  Beside.Parent := Form;
  Beside.SetBounds(250, 10, 200, 28);
  FSecond := Edit(1);
  var BesideBelow := TEdit.Create(Form);
  BesideBelow.Parent := Form;
  BesideBelow.SetBounds(250, 42, 200, 28);
  Start(FFirst);
  Press(VK_DOWN);
  Chk.IsTrue(FSecond.Focused, 'the one below, not the next in order');
  Beside.SetFocus;
  Press(VK_DOWN);
  Chk.IsTrue(BesideBelow.Focused);
  Press(VK_UP);
  Chk.IsTrue(Beside.Focused);
end;

procedure TKeyEntryTests.Arrows_StopAtTheEnds;
begin
  FFirst := Edit(0);
  FSecond := Edit(1);
  Start(FFirst);
  Press(VK_UP);
  Chk.IsTrue(FFirst.Focused);
  FSecond.SetFocus;
  Press(VK_DOWN);
  Chk.IsTrue(FSecond.Focused, 'not onto the buttons');
end;

procedure TKeyEntryTests.Arrows_CheckBoxLeaves;
begin
  var Check := TCheckBox.Create(Form);
  Place(Check, 0);
  FSecond := Edit(1);
  Start(Check);
  Press(VK_DOWN);
  Chk.IsTrue(FSecond.Focused);
  Press(VK_UP);
  Chk.IsTrue(Check.Focused);
end;

procedure TKeyEntryTests.Arrows_NumberLeavesAndKeepsItsValue;
begin
  FNumber := Number(0);
  FNumber.Value := 1200;
  FSecond := Edit(1);
  Start(FNumber);
  Press(VK_DOWN);
  Chk.IsTrue(FSecond.Focused);
  Chk.AreEqual('1200', FNumber.ValueText);
end;

procedure TKeyEntryTests.Arrows_AreTheirs;

  procedure Stays(AControl: TCustomControl; const AWhat: string);
  begin
    AControl.SetFocus;
    Pump;
    Press(VK_DOWN);
    Chk.IsTrue(AControl.Focused, AWhat);
  end;

begin
  FFirst := Edit(0);
  FNumber := Number(1);
  FNumber.ShowSpinButtons := True;
  FNumber.Value := 5;
  var Spin := TSpinEdit.Create(Form);
  Place(Spin, 2);
  var Combo := TComboBox.Create(Form);
  Combo.Items.Add('a');
  Combo.Items.Add('b');
  Place(Combo, 3);
  var Memo := TMemo.Create(Form);
  Place(Memo, 4);
  Edit(6);
  Start(FFirst);
  Stays(FNumber, 'spin buttons');
  Chk.AreEqual('4', FNumber.ValueText);
  Stays(Spin, 'spin edit');
  Stays(Combo, 'combo box');
  Stays(Memo, 'memo');
end;

procedure TKeyEntryTests.Arrows_ProgramFirst;
begin
  FFirst := Edit(0);
  FFirst.OnKeyDown := SwallowDown;
  Edit(1);
  Start(FFirst);
  Press(VK_DOWN);
  Chk.IsTrue(FFirst.Focused);
end;

procedure TKeyEntryTests.Esc_PutsBackThenCancels;
begin
  FFirst := Edit(0);
  FFirst.Text := 'kim';
  FFirst.OnChange := CountChange;
  Start(FFirst);
  Say('lee');
  Changes := 0;
  Press(VK_ESCAPE);
  Chk.AreEqual('kim', FFirst.Text);
  Chk.AreEqual(1, Changes, 'told once');
  Chk.IsFalse(FFirst.Modified);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_NotWhatTheProgramPutIn;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Say('x');
  FFirst.Text := 'found';
  Press(VK_ESCAPE);
  Chk.AreEqual('found', FFirst.Text);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_Number;
begin
  FNumber := Number(0);
  FNumber.DecimalPlaces := 0;
  FNumber.NumberKind := nkDecimal;
  FNumber.ValueText := '1200.75';
  Start(FNumber);
  Say('5');
  Press(VK_ESCAPE);
  Chk.AreEqual('1200.75', FNumber.ValueText, 'with the decimals that are not shown');
  Chk.AreEqual(0, Cancels);
end;

procedure TKeyEntryTests.Esc_Spin;
begin
  var Spin := TSpinEdit.Create(Form);
  Spin.Value := 7;
  Place(Spin, 0);
  Start(Spin);
  Press(VK_UP);
  Press(VK_UP);
  Chk.AreEqual(9.0, Spin.Value, 0.001);
  Press(VK_ESCAPE);
  Chk.AreEqual(7.0, Spin.Value, 0.001);
  Chk.AreEqual(0, Cancels);
end;

procedure TKeyEntryTests.Esc_Combo;
begin
  var Combo := TComboBox.Create(Form);
  Combo.Style := cbsDropDownList;
  for var Name in ['a', 'b', 'c'] do
    Combo.Items.Add(Name);
  Combo.ItemIndex := 0;
  Place(Combo, 0);
  Start(Combo);
  Press(VK_DOWN);
  Press(VK_DOWN);
  Chk.AreEqual(2, Combo.ItemIndex);
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Combo.ItemIndex);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_Date;
begin
  var Date := TDateTimePicker.Create(Form);
  Date.AllowEmpty := True;
  Date.Clear;
  Place(Date, 0);
  Start(Date);
  Say('20260310');
  Press(VK_ESCAPE);
  Chk.IsTrue(Date.IsEmpty, 'empty again');
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_Memo;
begin
  var Memo := TMemo.Create(Form);
  Place(Memo, 0);
  Memo.Text := 'one';
  Start(Memo);
  Say('x');
  Press(VK_RETURN);
  Press(VK_ESCAPE);
  Chk.AreEqual('one', Memo.Text);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_SearchIsCleared;
begin
  var Search := TSearchBox.Create(Form);
  Search.EscClears := True;
  Place(Search, 0);
  Start(Search);
  Chk.IsTrue(Search.Editing, 'open to type into');
  Chk.IsTrue(Form.FocusedControl is TEdit, 'the focus is inside');
  Say('kim');
  Chk.AreEqual('kim', Search.Text);
  Press(VK_ESCAPE);
  Chk.AreEqual('', Search.Text);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryTests.Esc_AfterASaveIsTheSaved;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Save;
  Say('new');
  PressSave;
  Chk.AreEqual(1, FRuns);
  Press(VK_ESCAPE);
  Chk.AreEqual('new', FFirst.Text);
end;

procedure TKeyEntryTests.Command_FindsTheValue;
begin
  FNumber := Number(0);
  FNumber.MaxValue := '100';
  FNumber.RangeAction := raClamp;
  Start(FNumber);
  Save;
  Say('500');
  PressSave;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('100', FSeen);
  Chk.IsTrue(FNumber.Focused);
end;

procedure TKeyEntryTests.Command_NoValueDoesNotRun;
begin
  BadDate(0);
  Save;
  PressSave;
  Chk.AreEqual(0, FRuns);
  PressSave;
  Chk.AreEqual(1, FRuns, 'the date before was seen');
end;

procedure TKeyEntryTests.Command_ActionLeftOut;
begin
  BadDate(0);
  Save.FinishesEdit := False;
  PressSave;
  Chk.AreEqual(1, FRuns);
end;

procedure TKeyEntryTests.Command_AppTurnsItOff;
begin
  Application.FinishBeforeCommands := False;
  BadDate(0);
  Save;
  PressSave;
  Chk.AreEqual(1, FRuns);
end;

procedure TKeyEntryTests.Command_OffFormToo;
begin
  Form.KeyEntry := keOff;
  BadDate(0);
  Save;
  PressSave;
  Chk.AreEqual(0, FRuns);
  PressSave;
  Chk.AreEqual(1, FRuns, 'the date before was seen');
end;

procedure TKeyEntryTests.Command_SpeedButton;
begin
  FNumber := Number(0);
  FNumber.MaxValue := '100';
  FNumber.RangeAction := raClamp;
  var Speed := TSpeedButton.Create(Form);
  Speed.OnClick := Ran;
  Place(Speed, 1);
  Start(FNumber);
  Say('500');
  Speed.Click;
  Chk.AreEqual('100', FSeen);
end;

procedure TKeyEntryTests.Command_ToolBar;
begin
  FNumber := Number(2);
  FNumber.MaxValue := '100';
  FNumber.RangeAction := raClamp;
  var Bar := TOpenToolBar.Create(Form);
  Bar.Parent := Form;
  var Item := TToolItem(Bar.Items.Add);
  Item.Action := Save;
  Start(FNumber);
  Say('500');
  Bar.DispatchClick(Item);
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('100', FSeen);
  Chk.IsTrue(FNumber.Focused);
end;

procedure TKeyEntryTests.Command_ToolBarNoValue;
begin
  var Bar := TOpenToolBar.Create(Form);
  Bar.Parent := Form;
  var Item := TToolItem(Bar.Items.Add);
  Item.OnClick := Ran;
  BadDate(2);
  Bar.DispatchClick(Item);
  Chk.AreEqual(0, FRuns);
end;

procedure TKeyEntryTests.Command_Menu;
begin
  FNumber := Number(0);
  FNumber.MaxValue := '100';
  FNumber.RangeAction := raClamp;
  var Menu := TPopupMenu.Create(Form);
  var Item := Menu.Items.Add as TMenuItem;
  Item.OnClick := Ran;
  Start(FNumber);
  Say('500');
  Item.DoClick(Item);
  Chk.AreEqual('100', FSeen);
end;

procedure TKeyEntryTests.Scan_IntoTheLastFieldDoesNotSave;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Say('8801234567893');
  Press(VK_RETURN);
  Chk.AreEqual('8801234567893', FFirst.Text);
  Chk.IsTrue(Ok.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Scan_TwoEntersDoNotSave;
begin
  FFirst := Edit(0);
  Start(FFirst);
  Say('8801234567893');
  Press(VK_RETURN);
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Scan_OntoTheButtonDoesNotSave;
begin
  FFirst := Edit(0);
  Start(Ok);
  Say('abc8801234567893');
  Press(VK_RETURN);
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryTests.Scan_PersonsEnterAfterIt;
begin
  FFirst := Edit(0);
  Start(Ok);
  Say('8801234567893');
  Press(VK_RETURN);
  Settle;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

initialization
  RegisterTest(TKeyEntryTests);

end.
