{ A list, a calculator or a calendar open over a field: what Enter takes, and that Tab and Alt+letter close it and go on. }
unit PopupKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.PopupControl,
  Vcl.Base.Forms,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  Vcl.NumberEdit,
  Vcl.Edit,
  Vcl.Timers,
  Vcl.Labels,
  Vcl.Forms;
{$ENDREGION}

type
  TPopupKeyTests = class(TKeyTestCase)
  private
    FBefore, FAfter: TEdit;
    FCombo: TComboBox;
    FNumber: TNumberEdit;
    FDate: TDateTimePicker;
    FOpen, FInside: Boolean;
    FSeen: string;
    FTick: TProc;
    procedure Ticked(Sender: TObject);
    { one field over and one under what is tested; ASmall: a form too small to show anything open inside it }
    procedure Around(AControl: TCustomControl; ASmall: Boolean = False);
    procedure UseCombo(AStyle: TComboStyle = cbsDropDown; ASmall: Boolean = False);
    procedure UseNumber(ASmall: Boolean = False);
    procedure UseDate(ASmall: Boolean = False);
    procedure GoAfter(Sender: TObject);
    procedure Changed(Sender: TObject);
    procedure Look;
    { opens what has the focus by F4 and, while it is open, does AWhat }
    procedure WhileOpen(const AWhat: TProc; const AName: string);
    procedure CheckClosed;
    procedure CheckFocus(AControl: TCustomControl; const AWhat: string);
  published
    procedure Combo_OneLeft_StaysAsTyped;
    procedure Combo_Exact_IsTheItem;
    procedure Combo_OtherCase_StaysAsTyped;
    procedure Combo_ArrowAndEnter_TakesTheLine;
    procedure Combo_Esc_KeepsTheText;
    procedure Combo_Tab_KeepsTheTextAndGoesOn;
    procedure Combo_ArrowAndTab_TakesTheLineAndGoesOn;
    procedure Combo_ShiftTab_GoesBack;
    procedure Combo_AltLetter_GoesThere;
    procedure Combo_AltLetterOfAButton_FindsTheLine;
    procedure ListCombo_ArrowAndTab_TakesTheLine;
    procedure OwnWindow_Combo_KeepsEveryLetter;
    procedure OwnWindow_Combo_ArrowAndTab;
    procedure Calculator_Tab_TakesTheResult;
    procedure Calculator_NothingTyped_StaysEmpty;
    procedure Calculator_NoResult_Stays;
    procedure OwnWindow_Calculator_Tab;
    procedure Calendar_MovedAndTab_TakesTheDay;
    procedure Calendar_NotMoved_StaysEmpty;
    procedure Calendar_ShiftTab_GoesBack;
    procedure Calendar_AltLetter_GoesThere;
    procedure OwnWindow_Calendar_MovedAndTab;
    procedure OwnWindow_Calendar_AltLetter;
    procedure Combo_OpenedFromElsewhere_HasTheKeys;
    procedure Combo_PickMovesTheFocus_ItStaysThere;
    procedure Combo_Freed_ListGoes;
    procedure Combo_FormClosed_ListGoes;
    procedure Combo_FormFreed_ListGoes;
    procedure Calculator_FormFreed_Goes;
    procedure Combo_PageHidden_ListGoes;
    procedure AltF4_ClosesTheWindow;
    procedure AltF4_ClosesTheWindow_Combo;
    procedure AltF4_ClosesTheWindow_OwnWindowCombo;
    procedure AltF4_ClosesTheWindow_Calculator;
    procedure AltF4_ClosesTheWindow_Calendar;
    procedure AltF4_ClosesTheWindow_OwnWindowCalendar;
    procedure AltF4_ClosesTheWindow_OwnWindowCalculator;
  end;

implementation

procedure TPopupKeyTests.Around(AControl: TCustomControl; ASmall: Boolean);
begin
  FSeen := '';
  if ASmall then
  begin
    { an unattended form gives the foreground back after a moment, also what a popup's own window took; here nobody is
      disturbed, the desktop is the test's own }
    Application.Unattended := False;
    Form.SetBounds(0, 0, 500, 130);
  end;
  FBefore := TEdit.Create(Form);
  Place(FBefore, 0);
  Place(AControl, 1);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 2);
  var Caption := TLabel.Create(Form);
  Caption.Caption := '&After';
  Caption.FocusControl := FAfter;
  Caption.Parent := Form;
  Caption.SetBounds(250, 74, 100, 20);
  { the buttons are made before the fields: last in the order here }
  Ok.TabOrder := 100;
  Cancel.TabOrder := 101;
  FBefore.TabOrder := 0;
  AControl.TabOrder := 1;
  FAfter.TabOrder := 2;
  Form.Show;
  AControl.SetFocus;
  Pump;
end;

procedure TPopupKeyTests.UseCombo(AStyle: TComboStyle; ASmall: Boolean);
begin
  FCombo := TComboBox.Create(Form);
  FCombo.Style := AStyle;
  FCombo.Items.Add('Kim');
  FCombo.Items.Add('Kimchi');
  FCombo.Items.Add('Lee');
  { more lines than a small form has room for }
  if ASmall then
    for var I := 1 to 8 do
    begin
      FCombo.Items.Add('Kim ' + IntToStr(I));
      FCombo.Items.Add('Lee ' + IntToStr(I));
    end;
  FCombo.OnChange := Changed;
  Around(FCombo, ASmall);
end;

procedure TPopupKeyTests.UseNumber(ASmall: Boolean);
begin
  FNumber := TNumberEdit.Create(Form);
  FNumber.AllowCalculator := True;
  Around(FNumber, ASmall);
end;

procedure TPopupKeyTests.UseDate(ASmall: Boolean);
begin
  FDate := TDateTimePicker.Create(Form);
  FDate.Date := EncodeDate(2026, 3, 10);
  Around(FDate, ASmall);
end;

procedure TPopupKeyTests.Changed(Sender: TObject);
begin
  FSeen := FSeen + FCombo.Text + ';';
end;

procedure TPopupKeyTests.Look;
begin
  FOpen := HasActivePopupControl;
  FInside := PopupControlsShownInside;
end;

procedure TPopupKeyTests.CheckFocus(AControl: TCustomControl; const AWhat: string);
begin
  Chk.IsTrue(FOpen, 'it was open');
  Chk.IsFalse(HasActivePopupControl, 'it is closed');
  var Focused := Form.FocusedControl;
  Chk.IsTrue(AControl.Focused, AWhat + '; the focus is in ' + (if Assigned(Focused) then Focused.ClassName +
    ' at ' + IntToStr(Focused.Top) else 'nothing'));
end;

procedure TPopupKeyTests.WhileOpen(const AWhat: TProc; const AName: string);
begin
  var Turns := 0;
  var Stayed := False;
  var Timer := TTimer.Create(nil);
  try
    Timer.Interval := 30;
    FTick :=
      procedure
      begin
        Inc(Turns);
        case Turns of
          1: PostMessage(Form.Handle, WM_KEYDOWN, VK_F4, 1);
          5:
            begin
              Look;
              AWhat();
            end;
          12:
            begin
              Stayed := HasActivePopupControl;
              CloseUnrelatedPopups(nil);
            end;
          16: Timer.Enabled := False;
        end;
      end;
    Timer.OnTimer := Ticked;
    Timer.Enabled := True;
    while Timer.Enabled do
    begin
      Application.ProcessMessages;
      Sleep(5);
    end;
  finally
    Timer.Free;
    FTick := nil;
  end;
  Chk.IsTrue(FOpen, AName + ': it was open');
  Chk.IsFalse(Stayed, AName + ': it is closed by itself');
end;

procedure TPopupKeyTests.Ticked(Sender: TObject);
begin
  if Assigned(FTick) then
    FTick();
end;

{ a list in a window of its own stayed on the screen, its loop running, when the program freed the box or closed the form }
procedure TPopupKeyTests.Combo_Freed_ListGoes;
begin
  for var Small in [False, True] do
  begin
    UseCombo(cbsDropDownList, Small);
    WhileOpen(procedure begin FreeAndNil(FCombo); end, if Small then 'own window' else 'inside');
    TearDown;
    SetUp;
  end;
end;

procedure TPopupKeyTests.Combo_FormClosed_ListGoes;
begin
  for var Small in [False, True] do
  begin
    UseCombo(cbsDropDownList, Small);
    WhileOpen(procedure begin Form.Close; end, if Small then 'own window' else 'inside');
    Chk.IsFalse(Form.Visible);
    TearDown;
    SetUp;
  end;
end;

procedure TPopupKeyTests.Combo_FormFreed_ListGoes;
begin
  for var Small in [False, True] do
  begin
    UseCombo(cbsDropDownList, Small);
    WhileOpen(procedure begin FreeAndNil(Form); end, if Small then 'own window' else 'inside');
    SetUp;
  end;
end;

{ the calculator is told that its field is gone, and is freed with the field }
procedure TPopupKeyTests.Calculator_FormFreed_Goes;
begin
  for var Small in [False, True] do
  begin
    UseNumber(Small);
    WhileOpen(procedure begin FreeAndNil(Form); end, if Small then 'own window' else 'inside');
    SetUp;
  end;
end;

procedure TPopupKeyTests.Combo_PageHidden_ListGoes;
begin
  UseCombo(cbsDropDownList, True);
  WhileOpen(procedure begin FCombo.Visible := False; end, 'hidden');
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow;
begin
  UseDate;
  Drive('{ALT+F4}');
  Pump;
  Chk.IsFalse(Form.Visible, 'nothing open');
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_Combo;
begin
  UseCombo;
  Drive('le{DOWN}{ALT+F4}', Look);
  CheckClosed;
  Chk.AreEqual('le', FCombo.Text, 'the line under the arrow is not taken');
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_OwnWindowCombo;
begin
  UseCombo(cbsDropDownList, True);
  Drive('{F4}{DOWN}{ALT+F4}', Look);
  CheckClosed;
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_Calculator;
begin
  UseNumber;
  Drive('{F4}{ALT+F4}', Look);
  CheckClosed;
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_Calendar;
begin
  UseDate;
  Drive('{F4}{ALT+F4}', Look);
  CheckClosed;
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_OwnWindowCalendar;
begin
  UseDate(True);
  Drive('{F4}{DOWN}{ALT+F4}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  CheckClosed;
  Chk.IsTrue(FDate.Date = EncodeDate(2026, 3, 10), 'the day under the arrow is not taken');
end;

procedure TPopupKeyTests.AltF4_ClosesTheWindow_OwnWindowCalculator;
begin
  UseNumber(True);
  Drive('{F4}{ALT+F4}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  CheckClosed;
end;

procedure TPopupKeyTests.CheckClosed;
begin
  Pump;
  Chk.IsTrue(FOpen, 'it was open');
  Chk.IsFalse(HasActivePopupControl, 'it is closed');
  Chk.IsFalse(Form.Visible, 'and so is the window');
end;

procedure TPopupKeyTests.Combo_OneLeft_StaysAsTyped;
begin
  UseCombo;
  Drive('le{ENTER}', Look);
  Chk.AreEqual('le', FCombo.Text);
  Chk.AreEqual('l;le;', FSeen);
  Chk.AreEqual(-1, FCombo.ItemIndex);
  Chk.AreEqual(0, Oks, 'that Enter closed the list');
  CheckFocus(FCombo, 'still in the combo');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks, 'the list closed: the default button');
end;

procedure TPopupKeyTests.Combo_Exact_IsTheItem;
begin
  UseCombo;
  Drive('Kim{ENTER}', Look);
  Chk.AreEqual('Kim', FCombo.Text);
  Chk.AreEqual(0, FCombo.ItemIndex);
end;

procedure TPopupKeyTests.Combo_OtherCase_StaysAsTyped;
begin
  UseCombo;
  Drive('kim{ENTER}', Look);
  Chk.AreEqual('kim', FCombo.Text);
end;

procedure TPopupKeyTests.Combo_ArrowAndEnter_TakesTheLine;
begin
  UseCombo;
  Drive('le{DOWN}{ENTER}', Look);
  Chk.AreEqual('Lee', FCombo.Text);
  Chk.AreEqual('l;le;Lee;', FSeen);
  Chk.AreEqual(2, FCombo.ItemIndex);
end;

procedure TPopupKeyTests.Combo_Esc_KeepsTheText;
begin
  UseCombo;
  Drive('le{DOWN}{ESC}', Look);
  Chk.AreEqual('le', FCombo.Text);
  Chk.AreEqual(0, Cancels);
end;

procedure TPopupKeyTests.Combo_Tab_KeepsTheTextAndGoesOn;
begin
  UseCombo;
  Drive('le{TAB}', Look);
  Chk.IsTrue(FInside, 'inside the form');
  Chk.AreEqual('le', FCombo.Text);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Combo_ArrowAndTab_TakesTheLineAndGoesOn;
begin
  UseCombo;
  Drive('ki{DOWN}{DOWN}{TAB}', Look);
  Chk.AreEqual('Kimchi', FCombo.Text);
  Chk.AreEqual('k;ki;Kimchi;', FSeen);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Combo_ShiftTab_GoesBack;
begin
  UseCombo;
  Drive('le{SHIFT+TAB}', Look);
  Chk.AreEqual('le', FCombo.Text);
  CheckFocus(FBefore, 'back in the field before');
end;

procedure TPopupKeyTests.Combo_AltLetter_GoesThere;
begin
  UseCombo;
  Drive('le{DOWN}{ALT+A}', Look);
  Chk.AreEqual('Lee', FCombo.Text);
  CheckFocus(FAfter, 'where the letter goes');
end;

procedure TPopupKeyTests.Combo_AltLetterOfAButton_FindsTheLine;
begin
  UseCombo;
  Ok.Caption := '&Save';
  var Found := '';
  var Opened := True;
  WhenOk :=
    procedure
    begin
      Found := FCombo.Text;
      Opened := FCombo.DroppedDown;
    end;
  Drive('le{DOWN}{ALT+S}', Look);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('Lee', Found);
  Chk.IsFalse(Opened, 'closed before the button does its work');
end;

procedure TPopupKeyTests.ListCombo_ArrowAndTab_TakesTheLine;
begin
  UseCombo(cbsDropDownList);
  Drive('{F4}{DOWN}{DOWN}{TAB}', Look);
  Chk.AreEqual('Kimchi', FCombo.Text);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.OwnWindow_Combo_KeepsEveryLetter;
begin
  UseCombo(cbsDropDown, True);
  Drive('lee {TAB}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  Chk.AreEqual('lee ', FCombo.Text);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.OwnWindow_Combo_ArrowAndTab;
begin
  UseCombo(cbsDropDown, True);
  Drive('ki{DOWN}{DOWN}{TAB}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  Chk.AreEqual('Kimchi', FCombo.Text);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calculator_Tab_TakesTheResult;
begin
  UseNumber;
  Drive('{F4}1200*3{TAB}', Look);
  Chk.AreEqual('3600', FNumber.ValueText);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calculator_NothingTyped_StaysEmpty;
begin
  UseNumber;
  Drive('{F4}{TAB}', Look);
  Chk.IsTrue(FNumber.IsEmpty, 'nothing put in');
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calculator_NoResult_Stays;
begin
  UseNumber;
  Drive('{F4}5/0{TAB}{ESC}', Look);
  Chk.IsTrue(FNumber.IsEmpty, 'nothing put in');
  CheckFocus(FNumber, 'the Tab did not leave');
end;

procedure TPopupKeyTests.OwnWindow_Calculator_Tab;
begin
  UseNumber(True);
  Drive('{F4}1200*3{TAB}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  Chk.AreEqual('3600', FNumber.ValueText);
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calendar_MovedAndTab_TakesTheDay;
begin
  UseDate;
  Drive('{F4}{RIGHT}{TAB}', Look);
  Chk.AreEqual('2026-03-11', FormatDateTime('yyyy-mm-dd', FDate.Date));
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calendar_NotMoved_StaysEmpty;
begin
  UseDate;
  FDate.AllowEmpty := True;
  FDate.Clear;
  Drive('{F4}{TAB}', Look);
  Chk.IsTrue(FDate.IsEmpty, 'nothing put in');
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.Calendar_ShiftTab_GoesBack;
begin
  UseDate;
  Drive('{F4}{SHIFT+TAB}', Look);
  CheckFocus(FBefore, 'back in the field before');
end;

procedure TPopupKeyTests.Calendar_AltLetter_GoesThere;
begin
  UseDate;
  Drive('{F4}{RIGHT}{ALT+A}', Look);
  Chk.AreEqual('2026-03-11', FormatDateTime('yyyy-mm-dd', FDate.Date));
  CheckFocus(FAfter, 'where the letter goes');
end;

procedure TPopupKeyTests.OwnWindow_Calendar_MovedAndTab;
begin
  UseDate(True);
  Drive('{F4}{RIGHT}{TAB}', Look);
  Chk.IsFalse(FInside, 'in a window of its own');
  Chk.AreEqual('2026-03-11', FormatDateTime('yyyy-mm-dd', FDate.Date));
  CheckFocus(FAfter, 'on in the next field');
end;

procedure TPopupKeyTests.OwnWindow_Calendar_AltLetter;
begin
  UseDate(True);
  Drive('{F4}{RIGHT}{ALT+A}', Look);
  Chk.AreEqual('2026-03-11', FormatDateTime('yyyy-mm-dd', FDate.Date));
  CheckFocus(FAfter, 'where the letter goes');
end;

{ ShowDropdown by the program while another field has the focus: the arrows and Esc are the list's }
procedure TPopupKeyTests.Combo_OpenedFromElsewhere_HasTheKeys;
begin
  UseCombo(cbsDropDownList);
  FCombo.ItemIndex := 0;
  FAfter.SetFocus;
  Vcl.Base.Forms.Queue(
    procedure
    begin
      FCombo.ShowDropdown;
    end);
  Drive('{DOWN}{ENTER}');
  Chk.AreEqual(1, FCombo.ItemIndex);
  Chk.IsTrue(FCombo.Focused);
  FAfter.SetFocus;
  Vcl.Base.Forms.Queue(
    procedure
    begin
      FCombo.ShowDropdown;
    end);
  Drive('{DOWN}{ESC}');
  Chk.AreEqual(1, FCombo.ItemIndex);
  Chk.AreEqual(0, Cancels, 'Esc is the list''s');
end;

procedure TPopupKeyTests.GoAfter(Sender: TObject);
begin
  FAfter.SetFocus;
end;

{ a list of places: what is picked is gone to, and the focus is not brought back }
procedure TPopupKeyTests.Combo_PickMovesTheFocus_ItStaysThere;
begin
  UseCombo(cbsDropDownList);
  FCombo.OnChange := GoAfter;
  Drive('{F4}{DOWN}{ENTER}');
  Chk.IsTrue(FAfter.Focused);
end;

initialization
  RegisterTest(TPopupKeyTests);

end.
