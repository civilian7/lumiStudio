{ Text that is no value for its field ("1234.5" where whole numbers go): the field's value is still the one before, so a
  button that accepts the form does not run until the person has seen it, however it is pressed. }
unit UnreadInputTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.ActionList,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.Samples.Spin,
  Vcl.Calculator,
  Vcl.DateTimePicker,
  Vcl.DateRangePicker,
  Vcl.Mask,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.GridEditors,
  Vcl.Grid,
  Vcl.VerticalGrid,
  Vcl.DBGrids,
  Vcl.DataControls,
  Vcl.DbNumberEdit,
  Vcl.DbValueCtrls,
  Vcl.DbNavigator,
  Vcl.DbExtraCtrls,
  Vcl.DbMoreCtrls,
  Vcl.DbMarkdownEditor,
  Vcl.TextEditor.DB,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.Buttons,
  Vcl.Validator,
  Vcl.InlineDialog,
  Vcl.ShortCuts,
  Vcl.ToolButton,
  Vcl.Bar,
  Vcl.Timers,
  Vcl.Frame,
  Vcl.Forms;
{$ENDREGION}

type
  TUnreadInputTests = class(TKeyTestCase)
  private
    FNumber: TNumberEdit;
    FOther: TEdit;
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FClosing: TModalResult;
    FTicks: Integer;
    FRefuses: Boolean;
    FTold: Integer;
    FWhenCancel: TProc;
    FCanClose: Boolean;
    FAsked: Integer;
    FAnswer: TProc;
    FBox: TDBNumberEdit;
    FKept: string;
    { the form's OnKeyPress of many older programs: Enter to the next field, by a message or by SelectNext }
    FBySelectNext: Boolean;
    { Enters it was asked for }
    FEnters: Integer;
    FPressed: TSpeedButton;
    procedure UseField(AField: TWinControl);
    function  Speed: TSpeedButton;
    procedure StartAgain;
    procedure PressByTimer(Sender: TObject);
    procedure PressByField(Sender: TField);
    { a whole number box with 1234.5 typed into it, and a text box after it }
    procedure Mistype(AParent: TWinControl = nil);
    procedure Show;
    { as with the mouse: the messages, not the mouse }
    procedure Click(AControl: TWinControl);
    procedure Refused(const AWhy: string);
    procedure UseData(AType: TFieldType; ASize: Integer = 0);
    procedure CloseTick(Sender: TObject);
    { cancels a modal form twice; it stays the first time }
    procedure GiveUpTick(Sender: TObject);
    procedure EnterGoesOn(Sender: TObject; var Key: Char);
    procedure EnterPressesOk(Sender: TObject; var Key: Char);
    { no default button, and EnterGoesOn for the form }
    procedure OldForm;
    { a field of a record that takes no value while FRefuses, and a text box after it; typed: 25 }
    function  RefusedBox: TDBNumberEdit;
    procedure RefuseIt(Sender: TField);
    procedure CancelPressed(Sender: TObject);
    procedure AskClose(Sender: TObject; var CanClose: Boolean);
    { nothing written: the field as it was, the record still being edited, the text and the focus where they were }
    procedure StillThere(ABox: TDBNumberEdit; const AWhy: string);
    procedure Failed(Sender: TObject; E: Exception);
    procedure FreeOnClose(Sender: TObject; var Action: TCloseAction);
    procedure Held(ABox: TDBNumberEdit; const AWhy: string);
    function  DateBox: TDateTimePicker;
    function  OpenCell: TGrid;
    function  ClosedWith(AResult: TModalResult): TModalResult;
  protected
    procedure TearDown; override;
  published
    { each way to press }
    procedure Press_Enter;
    procedure Press_EnterFromAnotherField;
    procedure Press_Letter;
    procedure Press_Mouse;
    procedure Press_MouseOnAButtonWithoutFocus;
    procedure Press_Code;
    procedure Press_Action;
    procedure Press_AfterCorrecting;
    { which buttons }
    procedure Button_Results;
    procedure Button_CancelIsNeverHeld;
    procedure Button_PlainAsksItself;
    procedure Form_ClosedByCode;
    procedure Form_Allows;
    procedure Form_MainFormFreed;
    { which fields }
    procedure Field_Expression;
    procedure Field_Spin;
    procedure Field_Calc;
    procedure Field_DateLeft;
    procedure Field_DateLeftIsMarked;
    procedure Field_DateWaitingIsFinished;
    procedure Field_MaskHalfTyped;
    procedure Field_DateRange;
    procedure Field_GridCell;
    procedure Field_VerticalGridCell;
    { where they are }
    procedure Place_OtherTab;
    procedure Place_TabThatIsNotThere;
    procedure Place_HiddenDisabledReadOnly;
    procedure Place_Frame;
    procedure Place_OnePanel;
    procedure Place_MdiChild;
    { data }
    procedure Data_PostStops;
    procedure Data_DateWaiting;
    procedure Data_DateThatIsNot;
    procedure Data_Mask;
    procedure Data_GridCell;
    { what a field's OnValidate or condition does not take }
    procedure Refused_Presses;
    procedure Refused_LeftBehind;
    procedure Refused_TrueByNow;
    procedure Refused_FinishInputs;
    procedure Refused_Cancel;
    procedure Refused_Condition;
    procedure Refused_GridCell;
    { given up: a cancel button, the closing of the window }
    procedure GiveUp_Buttons;
    procedure GiveUp_DataCancelled;
    procedure GiveUp_FocusMovedByTheHandler;
    procedure GiveUp_PostedByTheHandler;
    procedure GiveUp_NestedForm;
    procedure GiveUp_ModalKeptOpen;
    procedure GiveUp_Closed;
    procedure GiveUp_CloseKeptOpen;
    procedure GiveUp_MdiChild;
    procedure GiveUp_InlineDialog;
    procedure GiveUp_GoodValue;
    procedure GiveUp_GridCell;
    procedure GiveUp_GridNewRow;
    procedure GiveUp_TreeCell;
    procedure GiveUp_VerticalGridCell;
    procedure GiveUp_VerticalGridData;
    procedure GiveUp_ButtonsWithoutFocus;
    { a command that does not take the focus, on a form without KeyEntry }
    procedure Finish_LeavesCaretSelectionAndUndo;
    procedure Finish_UntouchedIsLeftAlone;
    procedure Finish_CellStaysOpen;
    procedure Finish_LeftOut;
    procedure Finish_PressedFromTheFieldsEvent;
    procedure SpeedButton_LeavesFocusAndSelection;
    { a form that moves on by its OnKeyPress }
    procedure OldForm_NumberStays;
    procedure OldForm_NumberLeftBySelectNext;
    procedure OldForm_NumberIsRight;
    procedure OldForm_DateThatIsNot;
    procedure OldForm_DateSaidOnce;
    procedure OldForm_DateCorrected;
    procedure OldForm_DateWaiting;
    procedure OldForm_GridCell;
    procedure OldForm_GridCellIsRight;
    procedure OldForm_GridCellLeftByCode;
    procedure OldForm_DefaultButtonFirst;
    procedure OldForm_KeyEntryFirst;
    procedure OldForm_EnterPressesTheButton;
    procedure OldForm_EscIsNeverHeld;
  end;

implementation

function TextOf(AField: TWinControl): string;
begin
  Result := if AField is TCustomMemo then TCustomMemo(AField).Text else
    if AField is TCustomComboBox then TCustomComboBox(AField).Text else
    if AField is TCustomEdit then TCustomEdit(AField).Text else
    if AField is TDBTextEditor then TDBTextEditor(AField).Text else
    if AField is TDBMarkdownEditor then TDBMarkdownEditor(AField).Text else
    if IsPublishedProp(AField, 'Text') then GetStrProp(AField, 'Text') else '?';
end;

procedure TUnreadInputTests.TearDown;
begin
  HoldKey(VK_MENU, False);
  inherited;
  FWhenCancel := nil;
  FAnswer := nil;
  FreeAndNil(FSource);
  FreeAndNil(FData);
end;

procedure TUnreadInputTests.Show;
begin
  Form.Show;
  Pump;
end;

procedure TUnreadInputTests.Mistype(AParent: TWinControl);
begin
  FNumber := TNumberEdit.Create(Form);
  FNumber.DecimalPlaces := 0;
  Place(FNumber, 0, AParent);
  FOther := TEdit.Create(Form);
  Place(FOther, 1);
  Show;
  FNumber.SetFocus;
  Say('1234.5');
  Chk.AreEqual('1,234.5', FNumber.Text);
end;

procedure TUnreadInputTests.Click(AControl: TWinControl);
begin
  var At := AControl.ClientToScreen(Point(AControl.Width div 2, AControl.Height div 2));
  Winapi.Windows.ScreenToClient(Form.Handle, At);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(At.X, At.Y));
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, MakeLParam(At.X, At.Y));
  Pump;
end;

procedure TUnreadInputTests.Refused(const AWhy: string);
begin
  Chk.AreEqual(0, Oks, AWhy);
  Chk.IsTrue(FNumber.Focused, AWhy + ': back in the field');
  Chk.AreEqual('1,234.5', FNumber.Text, AWhy);
  Chk.IsTrue(FNumber.ErrorText <> '', AWhy);
end;

procedure TUnreadInputTests.Press_Enter;
begin
  Mistype;
  Press(VK_RETURN);
  Refused('Enter');
end;

procedure TUnreadInputTests.Press_EnterFromAnotherField;
begin
  Mistype;
  FOther.SetFocus;
  Pump;
  Press(VK_RETURN);
  Refused('Enter in the next field');
end;

procedure TUnreadInputTests.Press_Letter;
begin
  Mistype;
  Ok.Default := False;
  Ok.ModalResult := mrOk;
  Ok.Caption := '&Save';
  FOther.SetFocus;
  Pump;
  Drive('{ALT+S}');
  Refused('Alt+S');
end;

procedure TUnreadInputTests.Press_Mouse;
begin
  Mistype;
  Click(Ok);
  Refused('mouse');
  FOther.SetFocus;
  Click(Ok);
  Refused('mouse, from another field');
end;

procedure TUnreadInputTests.Press_MouseOnAButtonWithoutFocus;
begin
  Mistype;
  Ok.TabStop := False;
  Click(Ok);
  Refused('a button that takes no focus');
end;

procedure TUnreadInputTests.Press_Code;
begin
  Mistype;
  Ok.Click;
  Refused('Click');
  FOther.SetFocus;
  Ok.Click;
  Refused('Click, from another field');
end;

procedure TUnreadInputTests.Press_Action;
begin
  var Actions := TActionList.Create(Form);
  var Save := TAction.Create(Form);
  Save.ActionList := Actions;
  Save.Caption := '&Save';
  Save.OnExecute := CountOk;
  Ok.OnClick := nil;
  Ok.Action := Save;
  Mistype;
  Click(Ok);
  Refused('a button of an action');
  Press(VK_RETURN);
  Refused('Enter for it');
  { a toolbar or a menu runs the action itself: nothing says that it saves }
  Chk.IsFalse(Form.FinishInputs);
  Save.Execute;
  Chk.AreEqual(1, Oks);
end;

procedure TUnreadInputTests.Press_AfterCorrecting;
begin
  Mistype;
  Click(Ok);
  FNumber.SelectAll;
  Say('12');
  Click(Ok);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('12', FNumber.ValueText);
  Chk.AreEqual('', FNumber.ErrorText);
end;

procedure TUnreadInputTests.Button_Results;
begin
  Mistype;
  Ok.Default := False;
  for var Accepting in [mrOk, mrYes, mrAll, mrYesToAll, mrContinue] do
  begin
    Ok.ModalResult := Accepting;
    Ok.Click;
    Chk.AreEqual(0, Oks, IntToStr(Accepting));
  end;
  { asked each time, also when it was told before }
  Ok.ModalResult := mrNone;
  Ok.Default := True;
  Ok.Click;
  Ok.Click;
  Chk.AreEqual(0, Oks);
end;

procedure TUnreadInputTests.Button_CancelIsNeverHeld;
begin
  Mistype;
  Click(Cancel);
  Chk.AreEqual(1, Cancels, 'mouse');
  FNumber.SetFocus;
  Press(VK_ESCAPE);
  Chk.AreEqual(2, Cancels, 'Esc');
  FNumber.SetFocus;
  Cancel.Cancel := False;
  { the default button of a question is often the one that refuses }
  Cancel.Default := True;
  for var Refusing in [mrCancel, mrClose, mrNo, mrNoToAll, mrAbort, mrIgnore] do
  begin
    Cancels := 0;
    Cancel.ModalResult := Refusing;
    Cancel.Click;
    Chk.AreEqual(1, Cancels, IntToStr(Refusing));
  end;
end;

procedure TUnreadInputTests.Button_PlainAsksItself;
begin
  Mistype;
  Ok.Default := False;
  Click(Ok);
  Chk.AreEqual(1, Oks, 'nothing says that this one saves');
  Chk.IsFalse(Form.FinishInputs);
  Chk.IsTrue(FNumber.Focused);
  FNumber.SelectAll;
  Say('7');
  Chk.IsTrue(Form.FinishInputs);
  Chk.IsTrue(FNumber.Focused, 'the focus stays');
end;

procedure TUnreadInputTests.CloseTick(Sender: TObject);
begin
  Inc(FTicks);
  if FTicks = 2 then
    Form.ModalResult := FClosing;
  if FTicks = 8 then
  begin
    TTimer(Sender).Enabled := False;
    Form.ModalResult := mrAbort;
  end;
end;

function TUnreadInputTests.ClosedWith(AResult: TModalResult): TModalResult;
begin
  FClosing := AResult;
  FTicks := 0;
  var Timer := TTimer.Create(nil);
  try
    Timer.Interval := 30;
    Timer.OnTimer := CloseTick;
    Result := Form.ShowModal;
  finally
    Timer.Free;
  end;
end;

procedure TUnreadInputTests.Form_ClosedByCode;
begin
  Mistype;
  Form.Hide;
  Chk.AreEqual(mrAbort, ClosedWith(mrOk), 'stays open');
  Chk.AreEqual(mrCancel, ClosedWith(mrCancel));
  Form.AllowsUnreadInput := True;
  Chk.AreEqual(mrOk, ClosedWith(mrOk));
end;

{ dialogs asked for the owner of a main form that was freed }
procedure TUnreadInputTests.Form_MainFormFreed;
begin
  Application.SetMainForm(Form);
  FreeAndNil(Form);
  Chk.IsTrue(Application.MainForm = nil);
end;

procedure TUnreadInputTests.Form_Allows;
begin
  Mistype;
  Form.AllowsUnreadInput := True;
  Click(Ok);
  Chk.AreEqual(1, Oks);
  Chk.IsFalse(Form.FinishInputs, 'asked for, it still answers');
end;

procedure TUnreadInputTests.Field_Expression;
begin
  Mistype;
  FNumber.SelectAll;
  Say('=12*');
  Click(Ok);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(FNumber.Focused);
  FNumber.SelectAll;
  Say('=12*2');
  Ok.Click;
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('24', FNumber.ValueText);
end;

procedure TUnreadInputTests.Field_Spin;
begin
  var Spin := TSpinEdit.Create(Form);
  Place(Spin, 0);
  Show;
  Spin.SetFocus;
  Spin.SelectAll;
  Say('12.5');
  Click(Ok);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Spin.Focused);
  Chk.AreEqual('12.5', Spin.Text);
end;

procedure TUnreadInputTests.Field_Calc;
begin
  var Calc := TCalcEdit.Create(Form);
  Place(Calc, 0);
  Show;
  Calc.SetFocus;
  Calc.SelectAll;
  Say('12-5');
  Click(Ok);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Calc.Focused);
end;

{ 31 in a month of 28 days: the digits are gone from the screen when the mouse leaves }
procedure TUnreadInputTests.Field_DateLeft;
begin
  var Date := TDateTimePicker.Create(Form);
  Date.DateTime := EncodeDate(2026, 2, 10);
  Place(Date, 0);
  Show;
  Date.SetFocus;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('0');
  Click(Ok);
  Chk.AreEqual(0, Oks, 'no day 0');
  Chk.IsTrue(Date.Focused);
  { it was said, and the date on the screen is the value }
  Click(Ok);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('2026-02-10', FormatDateTime('yyyy-mm-dd', Date.DateTime));
end;

procedure TUnreadInputTests.Field_DateLeftIsMarked;
begin
  var Date := TDateTimePicker.Create(Form);
  Date.DateTime := EncodeDate(2026, 2, 10);
  Date.Hint := 'its own';
  Place(Date, 0);
  var Other := TEdit.Create(Form);
  Place(Other, 1);
  Show;
  Date.SetFocus;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('0');
  Other.SetFocus;
  Pump;
  Chk.IsTrue((Date.Hint <> '') and (Date.Hint <> 'its own'), 'says why the date is the one before');
  Chk.AreEqual('', Date.ErrorText, 'what the app sets is the app''s');
  Date.SetFocus;
  Pump;
  Chk.AreEqual('its own', Date.Hint, 'seen');
end;

procedure TUnreadInputTests.Field_DateWaitingIsFinished;
begin
  var Date := TDateTimePicker.Create(Form);
  Date.DateTime := EncodeDate(2026, 2, 10);
  Place(Date, 0);
  Show;
  Date.SetFocus;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('3');
  Ok.Click;
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('2026-02-03', FormatDateTime('yyyy-mm-dd', Date.DateTime));
end;

procedure TUnreadInputTests.Field_MaskHalfTyped;
begin
  var Mask := TMaskEdit.Create(Form);
  Mask.EditMask := '000-0000;1;_';
  Place(Mask, 0);
  Show;
  Click(Ok);
  Chk.AreEqual(1, Oks, 'nothing typed');
  Mask.SetFocus;
  Say('12');
  Click(Ok);
  Chk.AreEqual(1, Oks);
  Chk.IsTrue(Mask.Focused);
  Mask.Text := '123-4567';
  Click(Ok);
  Chk.AreEqual(2, Oks);
end;

procedure TUnreadInputTests.Field_DateRange;
begin
  var Range := TDateRangePicker.Create(Form);
  Place(Range, 0);
  Show;
  Range.SetRange(EncodeDate(2026, 1, 1), EncodeDate(2026, 1, 31));
  Ok.Click;
  Chk.AreEqual(1, Oks);
  Range.ReadOnly := False;
  Range.SetFocus;
  Range.SelectAll;
  Say('2');
  Ok.Click;
  Chk.AreEqual(1, Oks, 'typed text becomes no range');
end;

procedure TUnreadInputTests.Field_GridCell;
begin
  var Grid := TGrid.Create(Form);
  Place(Grid, 0);
  Grid.SetBounds(10, 10, 400, 200);
  Grid.Columns.Add.EditorKind := ekSpin;
  Grid.RowCount := 2;
  Grid.Cells[0, 0] := '3';
  Show;
  Grid.SetFocus;
  Grid.EditorMode := True;
  Pump;
  Say('1.5');
  Click(Ok);
  Chk.AreEqual(0, Oks, 'mouse');
  Chk.IsTrue(Grid.EditorMode);
  Ok.Click;
  Chk.AreEqual(0, Oks, 'code');
  Chk.AreEqual('3', Grid.Cells[0, 0]);
  Press(VK_ESCAPE);
  Grid.EditorMode := True;
  Pump;
  Say('8');
  Ok.Click;
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('8', Grid.Cells[0, 0], 'the cell being typed into is taken');
end;

procedure TUnreadInputTests.Field_VerticalGridCell;
begin
  var Grid := TVerticalGrid.Create(Form);
  Place(Grid, 0);
  Grid.SetBounds(10, 10, 400, 200);
  Grid.Rows.AddRow('Item').EditorKind := ekSpin;
  Grid.RecordCount := 1;
  Grid.Cells[0, 0] := '3';
  Show;
  Grid.SetFocus;
  Chk.IsTrue(Grid.BeginEdit(0, 0));
  Pump;
  Say('1.5');
  Chk.IsTrue(Grid.IsEditing, 'typing');
  Click(Ok);
  Chk.AreEqual(0, Oks);
  Chk.AreEqual('3', Grid.Cells[0, 0]);
  Chk.IsTrue(Grid.IsEditing, 'what was typed is still there');
end;

procedure TUnreadInputTests.Place_OtherTab;
begin
  var Pages := TPageControl.Create(Form);
  Place(Pages, 0);
  Pages.SetBounds(10, 40, 400, 200);
  var First := Pages.AddTab('One');
  var Second := Pages.AddTab('Two');
  Pages.ActivePage := First;
  Mistype(First);
  Pages.ActivePage := Second;
  Pump;
  Ok.Click;
  Chk.IsTrue(Pages.ActivePage = First, 'the tab is opened');
  Refused('on another tab');
end;

procedure TUnreadInputTests.Place_TabThatIsNotThere;
begin
  var Pages := TPageControl.Create(Form);
  Place(Pages, 0);
  Pages.SetBounds(10, 40, 400, 200);
  var First := Pages.AddTab('One');
  var Second := Pages.AddTab('Two');
  Pages.ActivePage := First;
  Mistype(First);
  Pages.ActivePage := Second;
  First.TabVisible := False;
  Pump;
  Ok.Click;
  Chk.AreEqual(1, Oks, 'the person could not get there');
end;

procedure TUnreadInputTests.Place_HiddenDisabledReadOnly;
begin
  Mistype;
  FOther.SetFocus;
  FNumber.Visible := False;
  Ok.Click;
  Chk.AreEqual(1, Oks, 'hidden');
  FNumber.Visible := True;
  FNumber.Enabled := False;
  Ok.Click;
  Chk.AreEqual(2, Oks, 'disabled');
  FNumber.Enabled := True;
  FNumber.ReadOnly := True;
  Ok.Click;
  Chk.AreEqual(3, Oks, 'read only');
  FNumber.ReadOnly := False;
  Ok.Click;
  Chk.AreEqual(3, Oks, 'none of them');
end;

procedure TUnreadInputTests.Place_Frame;
begin
  var Frame := TFrame.Create(Form);
  Frame.Parent := Form;
  Frame.SetBounds(10, 40, 400, 200);
  Mistype(Frame);
  Click(Ok);
  Refused('in a frame');
end;

procedure TUnreadInputTests.Place_OnePanel;
begin
  var Panel := TPanel.Create(Form);
  Place(Panel, 4);
  Mistype;
  Chk.IsTrue(FinishInputsIn(Panel), 'another part of the form');
  Chk.IsFalse(FinishInputsIn(Form));
end;

procedure TUnreadInputTests.Place_MdiChild;
begin
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Show;
  var Child := TForm.CreateNew(Form);
  Child.SetBounds(0, 0, 300, 200);
  FNumber := TNumberEdit.Create(Child);
  FNumber.DecimalPlaces := 0;
  Place(FNumber, 0, Child);
  var Save := TButton.Create(Child);
  Save.ModalResult := mrOk;
  Save.OnClick := CountOk;
  Place(Save, 1, Child);
  Child.FormStyle := fsMDIChild;
  Pump;
  FNumber.SetFocus;
  Say('1234.5');
  Save.Click;
  Refused('in the child form');
  Chk.IsFalse(Child.FinishInputs);
  { the main form's own button is about the main form }
  Ok.Click;
  Chk.AreEqual(1, Oks);
end;

procedure TUnreadInputTests.UseData(AType: TFieldType; ASize: Integer);
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', AType, ASize);
  FData.Open;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
end;

procedure TUnreadInputTests.Data_PostStops;
begin
  UseData(ftInteger);
  FData.AppendRecord([70]);
  var Edit := TDBNumberEdit.Create(Form);
  Place(Edit, 0);
  Edit.DataSource := FSource;
  Edit.DataField := 'Item';
  Show;
  Edit.SetFocus;
  Edit.SelectAll;
  Say('1234.5');
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.WillRaise(procedure begin FData.Post; end, EDatabaseError);
  Chk.WillRaise(procedure begin FData.CheckBrowseMode; end, EDatabaseError, 'as before ApplyUpdates');
  Chk.AreEqual(70, FData.Fields[0].AsInteger);
  Edit.SelectAll;
  Say('80');
  FData.Post;
  Chk.AreEqual(80, FData.Fields[0].AsInteger);
end;

procedure TUnreadInputTests.Data_DateWaiting;
begin
  UseData(ftDate);
  FData.AppendRecord([EncodeDate(2026, 2, 10)]);
  var Edit := TDBDateTimePicker.Create(Form);
  Place(Edit, 0);
  Edit.DataSource := FSource;
  Edit.DataField := 'Item';
  Show;
  Edit.SetFocus;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('3');
  Chk.IsTrue(FData.State = dsEdit, 'a digit is a change');
  FData.Post;
  Chk.AreEqual('2026-02-03', FormatDateTime('yyyy-mm-dd', FData.Fields[0].AsDateTime));
end;

procedure TUnreadInputTests.Data_DateThatIsNot;
begin
  UseData(ftDate);
  FData.AppendRecord([EncodeDate(2026, 2, 10)]);
  var Edit := TDBDateTimePicker.Create(Form);
  Place(Edit, 0);
  Edit.DataSource := FSource;
  Edit.DataField := 'Item';
  Show;
  Edit.SetFocus;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('0');
  Chk.WillRaise(procedure begin FData.Post; end, EDatabaseError);
  Chk.AreEqual('2026-02-10', FormatDateTime('yyyy-mm-dd', FData.Fields[0].AsDateTime));
end;

procedure TUnreadInputTests.Data_Mask;
begin
  UseData(ftString, 20);
  FData.AppendRecord(['123-4567']);
  var Edit := TDBMaskEdit.Create(Form);
  Edit.EditMask := '000-0000;1;_';
  Place(Edit, 0);
  Edit.DataSource := FSource;
  Edit.DataField := 'Item';
  Show;
  Edit.SetFocus;
  Edit.SelectAll;
  Say('98');
  Chk.WillRaise(procedure begin FData.Post; end, EDatabaseError);
  Chk.AreEqual('123-4567', FData.Fields[0].AsString);
end;

procedure TUnreadInputTests.Data_GridCell;
begin
  UseData(ftInteger);
  FData.AppendRecord([70]);
  FData.AppendRecord([71]);
  FData.First;
  var Grid := TDBGrid.Create(Form);
  Place(Grid, 0);
  Grid.SetBounds(10, 10, 400, 200);
  Grid.DataSource := FSource;
  Show;
  Grid.Columns[0].EditorKind := ekSpin;
  Grid.SetFocus;
  FData.Edit;
  Grid.EditorMode := True;
  Pump;
  Say('8');
  { a toolbar's Save: the cell was not left }
  FData.Post;
  Chk.AreEqual(8, FData.Fields[0].AsInteger, 'typed and not left');
  FData.Edit;
  Grid.EditorMode := True;
  Pump;
  Say('1.5');
  Chk.WillRaise(procedure begin FData.Post; end, EDatabaseError);
  Chk.AreEqual(8, FData.Fields[0].AsInteger);
  Chk.IsTrue(FData.State = dsEdit);
end;

procedure TUnreadInputTests.EnterGoesOn(Sender: TObject; var Key: Char);
begin
  if Key <> #13 then
    Exit;
  Inc(FEnters);
  Key := #0;
  if FBySelectNext then
    Form.SelectNext(Form.ActiveControl, True, True)
  else
    Form.Perform(WM_NEXTDLGCTL, 0, 0);
end;

procedure TUnreadInputTests.EnterPressesOk(Sender: TObject; var Key: Char);
begin
  if Key <> #13 then
    Exit;
  Inc(FEnters);
  Key := #0;
  Ok.Click;
end;

procedure TUnreadInputTests.OldForm;
begin
  Ok.Default := False;
  Ok.ModalResult := mrOk;
  Form.KeyPreview := True;
  Form.OnKeyPress := EnterGoesOn;
end;

function TUnreadInputTests.DateBox: TDateTimePicker;
begin
  Result := TDateTimePicker.Create(Form);
  Result.DateTime := EncodeDate(2026, 2, 10);
  Place(Result, 0);
  FOther := TEdit.Create(Form);
  Place(FOther, 1);
  Show;
  Result.SetFocus;
  { to the day }
  Press(VK_RIGHT);
  Press(VK_RIGHT);
end;

function TUnreadInputTests.OpenCell: TGrid;
begin
  Result := TGrid.Create(Form);
  Result.Parent := Form;
  Result.SetBounds(10, 10, 400, 200);
  Result.Columns.Add.EditorKind := ekSpin;
  Result.Options := Result.Options - [goReadOnly];
  Result.RowCount := 2;
  Result.Cells[0, 0] := '3';
  FOther := TEdit.Create(Form);
  Place(FOther, 7);
  Show;
  Result.SetFocus;
  Result.Col := 0;
  Result.Row := 0;
  Result.EditorMode := True;
  Pump;
end;

procedure TUnreadInputTests.OldForm_NumberStays;
begin
  OldForm;
  Mistype;
  Press(VK_RETURN);
  Chk.AreEqual(1, FEnters);
  Refused('Enter stays, as Tab does');
  Click(Ok);
  Refused('and it is not saved');
end;

procedure TUnreadInputTests.OldForm_NumberLeftBySelectNext;
begin
  OldForm;
  FBySelectNext := True;
  Mistype;
  Press(VK_RETURN);
  Chk.IsTrue(FOther.Focused, 'code moves where it says');
  Chk.AreEqual('1,234.5', FNumber.Text, 'what was typed is still there');
  Chk.IsTrue(FNumber.ErrorText <> '', 'and marked');
  Click(Ok);
  Refused('not saved');
end;

procedure TUnreadInputTests.OldForm_NumberIsRight;
begin
  OldForm;
  Mistype;
  FNumber.SelectAll;
  Say('12');
  Press(VK_RETURN);
  Chk.IsTrue(FOther.Focused);
  Chk.AreEqual('12', FNumber.ValueText);
  Ok.Click;
  Chk.AreEqual(1, Oks);
end;

procedure TUnreadInputTests.OldForm_DateThatIsNot;
begin
  for var BySelectNext in [False, True] do
  begin
    FBySelectNext := BySelectNext;
    OldForm;
    var Date := DateBox;
    Say('0');
    Press(VK_RETURN);
    Click(Ok);
    Chk.AreEqual(0, Oks, 'no day 0');
    Chk.IsTrue(Date.Focused, 'back in the field');
    Chk.AreEqual('2026-02-10', FormatDateTime('yyyy-mm-dd', Date.DateTime));
    Date.Free;
    FreeAndNil(FOther);
  end;
end;

procedure TUnreadInputTests.OldForm_DateSaidOnce;
begin
  OldForm;
  var Date := DateBox;
  Say('0');
  Press(VK_RETURN);
  Chk.IsTrue(Date.Focused, 'Enter stays');
  { pressed without the focus leaving the date }
  Ok.Click;
  Chk.AreEqual(0, Oks);
  Ok.Click;
  Chk.AreEqual(1, Oks, 'it was said, and the date on the screen is the value');
end;

procedure TUnreadInputTests.OldForm_DateCorrected;
begin
  OldForm;
  var Date := DateBox;
  Say('0');
  Press(VK_RETURN);
  { the day it is }
  Say('10');
  Press(VK_RETURN);
  Chk.IsTrue(FOther.Focused);
  Ok.Click;
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('2026-02-10', FormatDateTime('yyyy-mm-dd', Date.DateTime));
end;

procedure TUnreadInputTests.OldForm_DateWaiting;
begin
  OldForm;
  var Date := DateBox;
  Say('3');
  Press(VK_RETURN);
  Chk.IsTrue(FOther.Focused);
  Chk.AreEqual('2026-02-03', FormatDateTime('yyyy-mm-dd', Date.DateTime));
  Ok.Click;
  Chk.AreEqual(1, Oks);
end;

procedure TUnreadInputTests.OldForm_GridCell;
begin
  OldForm;
  var Grid := OpenCell;
  Say('1.5');
  Press(VK_RETURN);
  Chk.IsTrue(Grid.EditorMode, 'the cell is still open');
  Chk.IsFalse(FOther.Focused);
  Chk.AreEqual('3', Grid.Cells[0, 0]);
  Click(Ok);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Grid.EditorMode);
end;

procedure TUnreadInputTests.OldForm_GridCellIsRight;
begin
  OldForm;
  var Grid := OpenCell;
  Say('8');
  Press(VK_RETURN);
  Chk.AreEqual('8', Grid.Cells[0, 0]);
  Chk.IsFalse(FOther.Focused, 'Enter in a cell is the grid''s');
  Chk.AreEqual(0, FEnters);
end;

procedure TUnreadInputTests.OldForm_GridCellLeftByCode;
begin
  OldForm;
  for var BySelectNext in [False, True] do
  begin
    var Grid := OpenCell;
    Say('1.5');
    if BySelectNext then
      Form.SelectNext(Form.ActiveControl, True, True)
    else
      Form.Perform(WM_NEXTDLGCTL, 0, 0);
    Pump;
    Chk.AreEqual('3', Grid.Cells[0, 0]);
    Click(Ok);
    Chk.AreEqual(0, Oks, 'not saved without it');
    Chk.IsTrue(Grid.EditorMode, 'what was typed is still there');
    Grid.Free;
    FreeAndNil(FOther);
  end;
end;

procedure TUnreadInputTests.OldForm_DefaultButtonFirst;
begin
  OldForm;
  Ok.Default := True;
  Mistype;
  Press(VK_RETURN);
  Refused('Enter is the default button''s');
  Chk.AreEqual(0, FEnters, 'and not the form''s too');
  FNumber.SelectAll;
  Say('12');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('12', FNumber.ValueText);
end;

procedure TUnreadInputTests.OldForm_KeyEntryFirst;
begin
  OldForm;
  Form.KeyEntry := keOn;
  Mistype;
  Press(VK_RETURN);
  Refused('Enter is KeyEntry''s');
  FNumber.SelectAll;
  Say('12');
  Press(VK_RETURN);
  Chk.IsTrue(FOther.Focused, 'one field on, not two');
  Chk.AreEqual(0, FEnters);
end;

procedure TUnreadInputTests.OldForm_EnterPressesTheButton;
begin
  OldForm;
  Form.OnKeyPress := EnterPressesOk;
  Mistype;
  Press(VK_RETURN);
  Chk.AreEqual(1, FEnters);
  Refused('a handler that saves');
end;

procedure TUnreadInputTests.OldForm_EscIsNeverHeld;
begin
  OldForm;
  Mistype;
  Press(VK_RETURN);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels, 'a number');
  FreeAndNil(FNumber);
  FreeAndNil(FOther);
  var Date := DateBox;
  Say('0');
  Press(VK_RETURN);
  Press(VK_ESCAPE);
  Chk.AreEqual(2, Cancels, 'a date');
  Date.Free;
  FreeAndNil(FOther);
  OpenCell;
  Say('1.5');
  Press(VK_RETURN);
  { the first ends the cell }
  Press(VK_ESCAPE);
  Press(VK_ESCAPE);
  Chk.AreEqual(3, Cancels, 'a cell');
end;

procedure TUnreadInputTests.RefuseIt(Sender: TField);
begin
  if FRefuses then
    DatabaseError('not that one');
end;

procedure TUnreadInputTests.Failed(Sender: TObject; E: Exception);
begin
  Inc(FTold);
  Chk.AreEqual('not that one', E.Message);
end;

function TUnreadInputTests.RefusedBox: TDBNumberEdit;
begin
  Application.OnException := Failed;
  FTold := 0;
  FRefuses := True;
  UseData(ftInteger);
  FData.AppendRecord([1]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
  Result := TDBNumberEdit.Create(Form);
  Result.DataSource := FSource;
  Result.DataField := 'Item';
  Place(Result, 0);
  FOther := TEdit.Create(Form);
  Place(FOther, 1);
  Show;
  Result.SetFocus;
  Result.SelectAll;
  Say('25');
end;

procedure TUnreadInputTests.Held(ABox: TDBNumberEdit; const AWhy: string);
begin
  Pump;
  Chk.AreEqual(0, Oks, AWhy);
  Chk.IsTrue(ABox.Focused, AWhy + ': the focus');
  Chk.AreEqual('25', ABox.Text, AWhy);
  Chk.IsTrue(FData.State in dsEditModes, AWhy + ': not saved');
end;

procedure TUnreadInputTests.Refused_Presses;
begin
  var Box := RefusedBox;
  Click(Ok);
  Held(Box, 'mouse');
  Chk.AreEqual(1, FTold, 'told once');
  Click(Ok);
  Held(Box, 'mouse again');
  Press(VK_RETURN);
  Held(Box, 'Enter');
  Ok.Caption := '&Save';
  Drive('{ALT+S}');
  Held(Box, 'Alt+S');
  FRefuses := False;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.Refused_LeftBehind;
begin
  { the program asked for the value itself and went on }
  var Box := RefusedBox;
  try
    Box.FinishEdit;
  except
    on EDatabaseError do;
  end;
  Box.OnExit := nil;
  var Reason: string;
  Chk.IsTrue(Box.ValueRefused(Reason));
  Chk.AreEqual('not that one', Reason);
  Chk.IsTrue(FindUnreadInput(Form, Reason) = Box);
  Chk.AreEqual(mrAbort, ClosedWith(mrOk), 'closed by code');
end;

procedure TUnreadInputTests.Refused_TrueByNow;
begin
  RefusedBox;
  Click(Ok);
  FRefuses := False;
  Click(Ok);
  Chk.AreEqual(1, Oks, 'asked again');
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual(1, FTold);
end;

procedure TUnreadInputTests.Refused_FinishInputs;
begin
  var Box := RefusedBox;
  Chk.IsFalse(Form.FinishInputs);
  Held(Box, 'FinishInputs');
  Chk.AreEqual(0, FTold, 'shown at the field, not by an exception');
  FRefuses := False;
  Chk.IsTrue(Form.FinishInputs);
end;

procedure TUnreadInputTests.Refused_Cancel;
begin
  { in Delphi the mouse cannot leave the field, so it does not reach the button }
  var Box := RefusedBox;
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  StillThere(Box, 'mouse');
  Press(VK_ESCAPE);
  Chk.AreEqual(2, Cancels, 'Esc is never held');
  StillThere(Box, 'Esc');
  Form.KeyEntry := keOn;
  Press(VK_ESCAPE);
  Chk.AreEqual(2, Cancels, 'the field''s first');
  Chk.AreEqual('1', Box.Text);
  Click(Cancel);
  Chk.AreEqual(3, Cancels);
end;

procedure TUnreadInputTests.CancelPressed(Sender: TObject);
begin
  Inc(Cancels);
  if Assigned(FWhenCancel) then
    FWhenCancel();
end;

procedure TUnreadInputTests.AskClose(Sender: TObject; var CanClose: Boolean);
begin
  Inc(FAsked);
  if Assigned(FAnswer) then
    FAnswer();
  CanClose := FCanClose;
end;

procedure TUnreadInputTests.StillThere(ABox: TDBNumberEdit; const AWhy: string);
begin
  Pump;
  Chk.AreEqual(0, FTold, AWhy + ': no question asked');
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger, AWhy + ': not written');
  Chk.IsTrue(FData.State in dsEditModes, AWhy + ': still being edited');
  Chk.AreEqual('25', ABox.Text, AWhy);
  Chk.IsTrue(ABox.Focused, AWhy + ': the focus');
  Chk.IsFalse(Form.FinishInputs, AWhy + ': the reason is still told');
  Chk.IsTrue(ABox.Focused, AWhy + ': the focus afterwards');
end;

procedure TUnreadInputTests.GiveUp_Buttons;
begin
  var Box := RefusedBox;
  Cancel.Cancel := False;
  for var Giving in [mrCancel, mrClose, mrAbort] do
  begin
    Cancels := 0;
    Cancel.ModalResult := Giving;
    Click(Cancel);
    Chk.AreEqual(1, Cancels, 'mouse ' + IntToStr(Giving));
    StillThere(Box, IntToStr(Giving));
    Cancel.Caption := '&Quit';
    Drive('{ALT+Q}');
    Chk.AreEqual(2, Cancels, 'Alt+Q ' + IntToStr(Giving));
    StillThere(Box, 'Alt+Q ' + IntToStr(Giving));
  end;
  { one that neither accepts nor cancels leaves the field as any other control does }
  Cancel.ModalResult := mrNone;
  Click(Cancel);
  Chk.AreEqual(2, Cancels);
  Chk.AreEqual(1, FTold);
  Chk.IsTrue(Box.Focused);
end;

procedure TUnreadInputTests.GiveUp_DataCancelled;
begin
  var Box := RefusedBox;
  Cancel.OnClick := CancelPressed;
  FWhenCancel := procedure begin FData.Cancel; end;
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  Chk.IsTrue(FData.State = dsBrowse);
  Chk.AreEqual('1', Box.Text);
  Chk.IsTrue(Form.FinishInputs, 'nothing waits');
  FOther.SetFocus;
  Pump;
  Chk.IsTrue(FData.State = dsBrowse, 'left');
  FData.Edit;
  FData.Post;
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual(0, FTold);
end;

procedure TUnreadInputTests.GiveUp_FocusMovedByTheHandler;
begin
  { the usual end of a cancel button: another control has the focus, then the record is let go }
  var Box := RefusedBox;
  Cancel.OnClick := CancelPressed;
  FWhenCancel := procedure
    begin
      FOther.SetFocus;
      FData.Cancel;
    end;
  Click(Cancel);
  Chk.AreEqual(0, FTold);
  Chk.IsTrue(FOther.Focused);
  Chk.IsTrue(FData.State = dsBrowse);
  Chk.AreEqual('1', Box.Text);

  { moved, and nothing else: what was typed is still to be seen, and still held against saving }
  Box.SetFocus;
  Box.SelectAll;
  Say('25');
  FWhenCancel := procedure begin FOther.SetFocus; end;
  Click(Cancel);
  Chk.AreEqual(0, FTold);
  Chk.IsTrue(FOther.Focused);
  Chk.AreEqual('25', Box.Text);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
  Chk.IsFalse(Form.FinishInputs);
  Chk.IsTrue(Box.Focused, 'shown where it is');
  { and the next time the field is left it is asked as before }
  Chk.WillRaise(procedure begin FOther.SetFocus; end, EDatabaseError);
end;

procedure TUnreadInputTests.GiveUp_PostedByTheHandler;
begin
  { "save it?" - yes: a handler that saves gets what was typed, also after it moved the focus }
  var Box := RefusedBox;
  FRefuses := False;
  Cancel.OnClick := CancelPressed;
  FWhenCancel := procedure
    begin
      FOther.SetFocus;
      Chk.AreEqual(1, FData.FieldByName('Item').AsInteger, 'not by leaving');
      FData.Post;
    end;
  Click(Cancel);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual('25', Box.Text);
end;

procedure TUnreadInputTests.GiveUp_NestedForm;
begin
  { the reason is asked for in a form of its own: its fields are written as always }
  var Box := RefusedBox;
  var Reasons := TMemoryDataSet.Create(nil);
  var Source := TDataSource.Create(nil);
  var Asking := TForm.CreateNew(nil);
  try
    Reasons.AddField('Why', ftInteger, 0);
    Reasons.Open;
    Reasons.AppendRecord([3]);
    Source.DataSet := Reasons;
    var Why := TDBNumberEdit.Create(Asking);
    Why.Parent := Asking;
    Why.DataSource := Source;
    Why.DataField := 'Why';
    var Next := TEdit.Create(Asking);
    Next.Parent := Asking;
    Next.SetBounds(0, 60, 80, 24);
    Cancel.OnClick := CancelPressed;
    FWhenCancel := procedure
      begin
        Asking.Show;
        Why.SetFocus;
        Why.SelectAll;
        PostMessage(Asking.Handle, WM_CHAR, Ord('7'), 1);
        Pump;
        Next.SetFocus;
        Pump;
        Asking.Hide;
      end;
    Click(Cancel);
    Chk.AreEqual(7, Reasons.FieldByName('Why').AsInteger);
    StillThere(Box, 'after it');
  finally
    Asking.Free;
    Source.Free;
    Reasons.Free;
  end;
end;

procedure TUnreadInputTests.GiveUpTick(Sender: TObject);
begin
  TTimer(Sender).Enabled := False;
  Inc(FTicks);
  case FTicks of
    1:
      begin
        FBox.SetFocus;
        FBox.SelectAll;
        Say('25');
        Click(Cancel);
      end;
    2:
      begin
        FKept := Format('asked %d, told %d, field %d, text %s, focus %s, %s', [FAsked, FTold,
          FData.FieldByName('Item').AsInteger, FBox.Text, BoolToStr(FBox.Focused, True),
          if FData.State = dsEdit then 'edit' else 'browse']);
        FCanClose := True;
        Click(Cancel);
      end;
  else
    Form.ModalResult := mrAbort;
  end;
  TTimer(Sender).Enabled := True;
end;

procedure TUnreadInputTests.GiveUp_ModalKeptOpen;
begin
  FBox := RefusedBox;
  FData.Cancel;
  Form.Hide;
  Form.OnCloseQuery := AskClose;
  FAnswer := procedure
    begin
      { a question moves the focus and gives it back }
      FOther.SetFocus;
      FBox.SetFocus;
    end;
  FCanClose := False;
  FAsked := 0;
  FTicks := 0;
  Cancel.ModalResult := mrCancel;
  var Timer := TTimer.Create(nil);
  try
    Timer.Interval := 50;
    Timer.OnTimer := GiveUpTick;
    Chk.AreEqual(mrCancel, Form.ShowModal);
  finally
    Timer.Free;
  end;
  Chk.AreEqual('asked 1, told 0, field 1, text 25, focus True, edit', FKept, 'the form stayed');
  Chk.AreEqual(2, FAsked);
  Chk.AreEqual(2, Cancels);
  Chk.AreEqual(0, FTold);
  { closed for good: a Post that comes later finds nothing of it }
  Chk.AreEqual('1', FBox.Text);
  FRefuses := False;
  FData.Post;
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.GiveUp_Closed;
begin
  var Box := RefusedBox;
  PostMessage(Form.Handle, WM_CLOSE, 0, 0);
  Pump;
  Chk.IsFalse(Form.Visible);
  Chk.AreEqual(0, FTold);
  Chk.AreEqual('1', Box.Text);
  FRefuses := False;
  Chk.IsTrue(FData.State in dsEditModes, 'the record is the program''s');
  FData.Post;
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger, 'nothing of it later');
end;

procedure TUnreadInputTests.GiveUp_CloseKeptOpen;
begin
  var Box := RefusedBox;
  Form.OnCloseQuery := AskClose;
  FCanClose := False;
  PostMessage(Form.Handle, WM_CLOSE, 0, 0);
  Pump;
  Chk.AreEqual(1, FAsked);
  Chk.IsTrue(Form.Visible);
  StillThere(Box, 'kept open');
  { "save it?" - yes }
  FRefuses := False;
  FCanClose := True;
  FAnswer := procedure begin FData.Post; end;
  PostMessage(Form.Handle, WM_CLOSE, 0, 0);
  Pump;
  Chk.IsFalse(Form.Visible);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.GiveUp_MdiChild;
begin
  Application.OnException := Failed;
  FTold := 0;
  FRefuses := True;
  UseData(ftInteger);
  FData.AppendRecord([1]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Show;
  var Child := TForm.CreateNew(Form);
  Child.FormStyle := fsMDIChild;
  Child.OnCloseQuery := AskClose;
  var Box := TDBNumberEdit.Create(Child);
  Box.DataSource := FSource;
  Box.DataField := 'Item';
  Box.Parent := Child;
  Box.SetBounds(10, 10, 100, 24);
  Child.Show;
  Pump;
  Box.SetFocus;
  Chk.IsTrue(Box.Focused, 'focused');
  Box.SelectAll;
  Say('25');
  Chk.AreEqual('25', Box.Text, 'typed');
  FCanClose := False;
  Child.Close;
  Pump;
  Chk.AreEqual(1, FAsked);
  Chk.AreEqual('25', Box.Text);
  Chk.IsTrue(Box.Focused);
  Child.OnClose := FreeOnClose;
  FCanClose := True;
  Child.Close;
  Pump;
  Chk.AreEqual(0, FTold);
  Chk.AreEqual(0, Form.MDIChildCount);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.FreeOnClose(Sender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;

procedure TUnreadInputTests.GiveUp_InlineDialog;
begin
  Application.OnException := Failed;
  FTold := 0;
  FRefuses := True;
  UseData(ftInteger);
  FData.AppendRecord([1]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
  FOther := TEdit.Create(Form);
  Place(FOther, 1);
  Show;
  FOther.SetFocus;
  var Dialog := TInlineDialog.Create(Form);
  Dialog.Parent := Form;
  Dialog.SetBounds(20, 20, 300, 200);
  var Box := TDBNumberEdit.Create(Form);
  Box.DataSource := FSource;
  Box.DataField := 'Item';
  Place(Box, 1, Dialog);
  var No := TButton.Create(Form);
  No.ModalResult := mrCancel;
  Place(No, 3, Dialog);
  var Ended := mrNone;
  Dialog.Open(procedure(AResult: TModalResult) begin Ended := AResult; end);
  Pump;
  Box.SetFocus;
  Box.SelectAll;
  Say('25');
  Click(No);
  Chk.AreEqual(mrCancel, Ended);
  Chk.AreEqual(0, FTold);
  Chk.IsTrue(FOther.Focused);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual('1', Box.Text);
end;

procedure TUnreadInputTests.GiveUp_GoodValue;
begin
  { a value the field would take is not written either }
  var Box := RefusedBox;
  FRefuses := False;
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
  Chk.AreEqual('25', Box.Text);
  Click(Ok);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.GiveUp_GridCell;
begin
  Application.OnException := Failed;
  FTold := 0;
  FRefuses := True;
  UseData(ftInteger);
  FData.AppendRecord([1]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
  FOther := TEdit.Create(Form);
  Place(FOther, 8);
  var Grid := TDBGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 300, 120);
  Grid.DataSource := FSource;
  Show;
  Cancel.OnClick := CancelPressed;
  for var Way in ['stays', 'moves', 'cancels', 'closes'] do
  begin
    Grid.SetFocus;
    Grid.Col := 0;
    Grid.EditorMode := True;
    Pump;
    Say('25');
    Cancels := 0;
    if Way = 'moves' then
      FWhenCancel := procedure begin FOther.SetFocus; end
    else
    if Way = 'cancels' then
      FWhenCancel := procedure begin FData.Cancel; end
    else
      FWhenCancel := nil;
    if Way = 'closes' then
    begin
      PostMessage(Form.Handle, WM_CLOSE, 0, 0);
      Pump;
      Chk.IsFalse(Form.Visible);
    end
    else
    begin
      Click(Cancel);
      Chk.AreEqual(1, Cancels, Way);
    end;
    Chk.AreEqual(0, FTold, Way);
    Chk.AreEqual(1, FData.FieldByName('Item').AsInteger, Way);
    Chk.IsTrue(Grid.EditorMode = ((Way = 'stays') or (Way = 'moves')), Way + ': the editor');
    if Way = 'moves' then
      Chk.IsFalse(Form.FinishInputs, 'held against saving');
    if FData.State <> dsBrowse then
      FData.Cancel;
    Pump;
  end;
end;

procedure TUnreadInputTests.GiveUp_GridNewRow;
begin
  { the row below the last one is a record only when its first cell is written }
  UseData(ftInteger);
  FData.AppendRecord([1]);
  var Grid := TDBGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 300, 120);
  Grid.DataSource := FSource;
  Show;
  Cancel.OnClick := CancelPressed;
  FWhenCancel := procedure begin FData.Cancel; end;
  Grid.SetFocus;
  Grid.Row := 1;
  Grid.Col := 0;
  Grid.EditorMode := True;
  Pump;
  Say('25');
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  Chk.IsFalse(Grid.EditorMode);
  Chk.IsTrue(FData.State = dsBrowse);
  Ok.SetFocus;
  Pump;
  Chk.AreEqual(1, FData.RecordCount);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.GiveUp_TreeCell;
begin
  Application.OnException := Failed;
  FTold := 0;
  UseData(ftInteger);
  FData.Close;
  FData.AddField('Id', ftInteger);
  FData.AddField('Parent', ftInteger);
  FData.Open;
  FData.AppendRecord([1, 1, Null]);
  FData.AppendRecord([2, 2, Null]);
  var Tree := TDBTreeList.Create(Form);
  Tree.Parent := Form;
  Tree.SetBounds(10, 10, 300, 120);
  Tree.KeyField := 'Id';
  Tree.ParentField := 'Parent';
  Tree.DataSource := FSource;
  Show;
  Cancel.OnClick := CancelPressed;
  var Item := FData.FieldByName('Item');
  { the record of the node being typed in need not be the current one }
  for var Refuses := False to True do
    for var Way in ['stays', 'cancels', 'posts', 'another'] do
    begin
      var What := Way + (if Refuses then ', refused' else '');
      if Refuses and (Way = 'posts') then
        Continue;
      FData.First;
      Tree.SetFocus;
      Tree.Row := 1;
      Tree.Col := 0;
      if Way = 'another' then
        FData.Edit;
      Tree.EditorMode := True;
      Pump;
      Chk.IsTrue(Tree.EditorMode, What + ': opened');
      FRefuses := Refuses;
      Item.OnValidate := RefuseIt;
      Say('25');
      Cancels := 0;
      if Way = 'stays' then
        FWhenCancel := nil
      else
      if Way = 'posts' then
        FWhenCancel := procedure begin FData.Post; end
      else
        FWhenCancel := procedure begin FData.Cancel; end;
      Click(Cancel);
      Chk.AreEqual(1, Cancels, What);
      Chk.AreEqual(0, FTold, What);
      { 'another': the record given up is not the one typed in }
      Chk.IsTrue(Tree.EditorMode = ((Way = 'stays') or (Way = 'another')), What + ': the editor');
      if Way <> 'stays' then
        Chk.IsTrue(FData.State = dsBrowse, What + ': the state');
      if Tree.EditorMode then
        Tree.CloseEdit(False);
      if FData.State <> dsBrowse then
        FData.Cancel;
      Ok.SetFocus;
      Pump;
      Item.OnValidate := nil;
      Chk.IsTrue(FData.Locate('Id', 2, []));
      Chk.AreEqual(Integer(if Way = 'posts' then 25 else 2), Item.AsInteger, What + ': the field');
      if Way = 'posts' then
      begin
        FData.Edit;
        Item.AsInteger := 2;
        FData.Post;
      end;
      Chk.IsTrue(FData.Locate('Id', 1, []));
      Chk.AreEqual(1, Item.AsInteger, What + ': the other record');
    end;

  { left without the cancel button, it is kept as before; posted by another's Post, it goes with it }
  Tree.SetFocus;
  Tree.Row := 1;
  Tree.Col := 0;
  Tree.EditorMode := True;
  Pump;
  Say('31');
  Ok.SetFocus;
  Pump;
  Chk.IsTrue(FData.Locate('Id', 2, []));
  Chk.AreEqual(31, Item.AsInteger, 'left');
  FData.Edit;
  Tree.SetFocus;
  Tree.Row := 1;
  Tree.EditorMode := True;
  Pump;
  Say('32');
  FData.Post;
  Chk.IsFalse(Tree.EditorMode, 'posted');
  Chk.AreEqual(32, Item.AsInteger, 'posted');
  Chk.IsTrue(FData.State = dsBrowse);
end;

procedure TUnreadInputTests.GiveUp_VerticalGridData;
begin
  UseData(ftInteger);
  FData.AppendRecord([1]);
  var Grid := TDBVerticalGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 300, 120);
  Grid.DataSource := FSource;
  Show;
  Cancel.OnClick := CancelPressed;
  FWhenCancel := procedure begin FData.Cancel; end;
  Grid.SetFocus;
  Chk.IsTrue(Grid.BeginEdit(0, 0));
  Pump;
  Say('25');
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  Chk.IsFalse(Grid.IsEditing);
  Chk.IsTrue(FData.State = dsBrowse);
  Ok.SetFocus;
  Pump;
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
end;

procedure TUnreadInputTests.GiveUp_VerticalGridCell;
begin
  var Grid := TVerticalGrid.Create(Form);
  Place(Grid, 0);
  Grid.SetBounds(10, 10, 400, 200);
  Grid.Rows.AddRow('Item');
  Grid.RecordCount := 1;
  Grid.Cells[0, 0] := '3';
  Show;
  Grid.SetFocus;
  Chk.IsTrue(Grid.BeginEdit(0, 0));
  Pump;
  Say('9');
  Click(Cancel);
  Chk.AreEqual(1, Cancels);
  Chk.IsTrue(Grid.IsEditing);
  Chk.AreEqual('3', Grid.Cells[0, 0]);
  Form.Close;
  Pump;
  Chk.IsFalse(Grid.IsEditing);
  Chk.AreEqual('3', Grid.Cells[0, 0]);
end;

procedure TUnreadInputTests.GiveUp_ButtonsWithoutFocus;
const
  { ran, the field, the focus still in it. A value the field takes, then one it does not }
  Expected: array[0..6, 0..2] of string = (
    ('TButton', '1 25 gone', '0 1 kept'),
    ('TButton, TabStop off', '1 25 kept', '0 1 kept'),
    ('TButton, TabStop off, mrCancel', '1 1 kept', '1 1 kept'),
    ('TSpeedButton, TabStop on', '1 25 gone', '0 1 kept'),
    ('TSpeedButton', '1 25 kept', '0 1 kept'),
    ('TToolButton', '1 25 kept', '0 1 kept'),
    ('shortcut', '1 25 kept', '0 1 kept'));
begin
  var Found := '';
  for var Entry in [False, True] do
    for var I := 0 to High(Expected) do
      for var Good in [True, False] do
      begin
        var Box := RefusedBox;
        FRefuses := not Good;
        Form.KeyEntry := if Entry then keOn else keOff;
        Cancel.OnClick := nil;
        var Told := Expected[I, 0];
        var Pressed: TWinControl := nil;
        if Told.StartsWith('TButton') then
        begin
          var Button := TButton.Create(Form);
          Button.OnClick := CountOk;
          Button.TabStop := not Told.Contains('off');
          if Told.Contains('mrCancel') then
            Button.ModalResult := mrCancel;
          Place(Button, 3);
          Pressed := Button;
        end
        else
        if Told.StartsWith('TSpeedButton') then
        begin
          var Flat := TSpeedButton.Create(Form);
          Flat.OnClick := CountOk;
          if Told.EndsWith('TabStop on') then
            Flat.TabStop := True;
          Place(Flat, 3);
          Pressed := Flat;
        end
        else
        if Told = 'TToolButton' then
        begin
          var Bar := TToolBar.Create(Form);
          Bar.Parent := Form;
          Bar.Align := alNone;
          Bar.SetBounds(10, 200, 200, 30);
          var Tool := TToolButton.Create(Form);
          Tool.Parent := Bar;
          Tool.OnClick := CountOk;
          Pressed := Tool;
        end
        else
        begin
          var Actions := TActionList.Create(Form);
          var Action := TAction.Create(Form);
          Action.ActionList := Actions;
          Action.ShortCut := ShortCut(Ord('S'), [ssCtrl]);
          Action.OnExecute := CountOk;
        end;
        Oks := 0;
        SetActiveWindow(Form.Handle);
        Pump;
        if Assigned(Pressed) then
          Click(Pressed)
        else
        begin
          HoldKey(VK_CONTROL, True);
          Press(Ord('S'));
          HoldKey(VK_CONTROL, False);
        end;
        var Seen := Format('%d %d %s', [Oks, FData.FieldByName('Item').AsInteger, if Box.Focused then 'kept' else 'gone']);
        var Wanted := Expected[I, if Good then 1 else 2];
        if Seen <> Wanted then
          Found := Found + Format('%s, key entry %s, %s: %s; ', [Told, BoolToStr(Entry, True), if Good then 'taken' else 'refused', Seen]);
        FRefuses := False;
        FData.Cancel;
        Form.Free;
        FreeAndNil(FSource);
        FreeAndNil(FData);
        SetUp;
      end;
  if Found <> '' then
    Fail(Found);
end;

procedure TUnreadInputTests.UseField(AField: TWinControl);
begin
  AField.Parent := Form;
  AField.SetBounds(10, 10, 300, 28);
  if IsPublishedProp(AField, 'DataSource') then
  begin
    SetObjectProp(AField, 'DataSource', FSource);
    if IsPublishedProp(AField, 'DataField') then
      SetStrProp(AField, 'DataField', 'Item');
  end;
end;

function TUnreadInputTests.Speed: TSpeedButton;
begin
  Result := TSpeedButton.Create(Form);
  Result.OnClick := CountOk;
  Place(Result, 6);
end;

procedure TUnreadInputTests.StartAgain;
begin
  Application.FinishBeforeCommands := True;
  FRefuses := False;
  FData.Cancel;
  FreeAndNil(Form);
  FreeAndNil(FSource);
  FreeAndNil(FData);
  SetUp;
end;

{ a format button of the program's own, pressed while a field is typed into: the field is finished, and what is typed next
  goes where it would have, over what was selected; Ctrl+Z takes back the same }
procedure TUnreadInputTests.Finish_LeavesCaretSelectionAndUndo;
begin
  var Found := '';
  for var FieldClass in TArray<TControlClass>([TEdit, TMemo, TDBEdit, TDBMemo, TDBButtonEdit, TDBMaskEdit, TDBComboEdit,
    TDBPasswordEdit, TDBFileEdit, TDBSpinEdit, TDBCalcEdit, TDBNumberEdit]) do
  begin
    var Seen: array[Boolean] of string;
    for var Finishes in [False, True] do
    begin
      UseData(ftString, 40);
      FData.AppendRecord(['5']);
      var Field := TWinControl(FieldClass.Create(Form));
      UseField(Field);
      var Format := Speed;
      Show;
      SetActiveWindow(Form.Handle);
      Field.SetFocus;
      Application.FinishBeforeCommands := Finishes;
      Say('12');
      HoldKey(VK_SHIFT, True);
      Press(VK_LEFT);
      HoldKey(VK_SHIFT, False);
      Oks := 0;
      Click(Format);
      Chk.AreEqual(1, Oks, FieldClass.ClassName);
      Chk.IsTrue(Field.HoldsControl(Form.FocusedControl), FieldClass.ClassName + ': the focus');
      if Finishes and IsPublishedProp(Field, 'DataSource') then
        Chk.IsTrue(FData.FieldByName('Item').AsString.Contains('12'), FieldClass.ClassName + ': the field');
      Say('6');
      Seen[Finishes] := TextOf(Field);
      { writing a number's text anew ends what can be taken back there }
      if not (Field is TCalcEdit) then
      begin
        HoldKey(VK_CONTROL, True);
        for var I := 1 to 3 do
        begin
          Press(Ord('Z'));
          Seen[Finishes] := Seen[Finishes] + ' ' + TextOf(Field);
        end;
        HoldKey(VK_CONTROL, False);
      end;
      StartAgain;
    end;
    if (Seen[True] <> Seen[False]) and not ((FieldClass = TDBCalcEdit) and Seen[True].StartsWith('16')) then
      Found := Found + Format('%s: %s, not finished: %s; ', [FieldClass.ClassName, Seen[True], Seen[False]]);
  end;
  if Found <> '' then
    Fail(Found);
end;

{ a field only looked at, holding what it would not have let be typed: the record does not go into edit }
procedure TUnreadInputTests.Finish_UntouchedIsLeftAlone;
begin
  var Found := '';
  for var FieldClass in TArray<TControlClass>([TDBEdit, TDBMemo, TDBButtonEdit, TDBMaskEdit, TDBComboEdit, TDBComboBox,
    TDBPasswordEdit, TDBFileEdit, TDBSpinEdit, TDBCalcEdit, TDBNumberEdit, TDBSearchBox, TDBTextEditor, TDBMarkdownEditor,
    TDBTagEdit, TDBDateTimePicker, TDBCheckBox, TDBGrid, TDBVerticalGrid]) do
  begin
    var Numbers := (FieldClass = TDBSpinEdit) or (FieldClass = TDBCalcEdit) or (FieldClass = TDBNumberEdit);
    var Dates := FieldClass = TDBDateTimePicker;
    var Kind := if Numbers then ftFloat else if Dates then ftDateTime else ftString;
    UseData(Kind, if Kind = ftString then 40 else 0);
    if Numbers then
      FData.AppendRecord([1234.567])
    else
    if Dates then
      FData.AppendRecord([EncodeDate(2026, 3, 10) + EncodeTime(1, 2, 3, 4)])
    else
      FData.AppendRecord([' five ']);
    var Kept := FData.FieldByName('Item').AsVariant;
    var Field := TWinControl(FieldClass.Create(Form));
    UseField(Field);
    if Field is TCustomEdit then
      SetOrdProp(Field, 'TrimMode', Ord(etrAll));
    if Field is TDBNumberEdit then
    begin
      TDBNumberEdit(Field).MaxValue := '100';
      TDBNumberEdit(Field).RangeAction := raClamp;
    end;
    var Save := Speed;
    Show;
    SetActiveWindow(Form.Handle);
    Field.SetFocus;
    if Field is TDBGrid then
      TDBGrid(Field).EditorMode := True;
    if Field is TDBVerticalGrid then
      TDBVerticalGrid(Field).BeginEdit(0, 0);
    Pump;
    Oks := 0;
    Click(Save);
    if (Oks <> 1) or (FData.State <> dsBrowse) or (FData.FieldByName('Item').AsVariant <> Kept) then
      Found := Found + Format('%s: %d %d %s; ', [FieldClass.ClassName, Oks, Ord(FData.State), FData.FieldByName('Item').AsString]);
    if (Field is TDBGrid) and not TDBGrid(Field).EditorMode then
      Found := Found + 'the cell was closed; ';
    StartAgain;
  end;
  if Found <> '' then
    Fail(Found);
end;

{ a cell being edited is written and goes on being edited; a value the field refuses keeps the button from running }
procedure TUnreadInputTests.Finish_CellStaysOpen;
begin
  Application.OnException := Failed;
  for var GridClass in TArray<TControlClass>([TDBGrid, TDBVerticalGrid]) do
    for var Taken in [True, False] do
    begin
      var Told := GridClass.ClassName + (if Taken then '' else ', refused');
      UseData(ftInteger);
      FData.AppendRecord([1]);
      FData.FieldByName('Item').OnValidate := RefuseIt;
      var Grid := TWinControl(GridClass.Create(Form));
      UseField(Grid);
      Grid.SetBounds(10, 10, 300, 120);
      var Save := Speed;
      Show;
      SetActiveWindow(Form.Handle);
      Grid.SetFocus;
      if Grid is TDBGrid then
        TDBGrid(Grid).EditorMode := True
      else
        TDBVerticalGrid(Grid).BeginEdit(0, 0);
      Pump;
      Say('2');
      var Editor := Form.FocusedControl;
      FRefuses := not Taken;
      FTold := 0;
      Oks := 0;
      Click(Save);
      Chk.AreEqual(if Taken then 1 else 0, Oks, Told);
      Chk.AreEqual(if Taken then 0 else 1, FTold, Told);
      Chk.AreEqual(if Taken then 2 else 1, FData.FieldByName('Item').AsInteger, Told);
      Chk.IsTrue(Form.FocusedControl = Editor, Told + ': still in the cell');
      if Taken then
      begin
        Say('5');
        Click(Save);
        Chk.AreEqual(25, FData.FieldByName('Item').AsInteger, Told + ': typed on');
        { saved by the button: the cell shows the record }
        WhenOk := procedure begin FData.Post; end;
        Press(VK_BACK);
        Say('7');
        Click(Save);
        Chk.AreEqual(27, FData.FieldByName('Item').AsInteger, Told + ': posted');
        Chk.IsTrue(FData.State = dsBrowse, Told);
      end;
      StartAgain;
    end;
end;

{ what gives up what was typed, or has nothing to do with it }
procedure TUnreadInputTests.Finish_LeftOut;
begin
  var Box := RefusedBox;
  SetActiveWindow(Form.Handle);
  var Undo := Speed;
  Undo.FinishesEdit := False;
  Oks := 0;
  Click(Undo);
  Chk.AreEqual(1, Oks, 'FinishesEdit off');
  Chk.AreEqual('25', Box.Text);
  Chk.AreEqual(0, FTold);
  Undo.FinishesEdit := True;
  Click(Undo);
  Chk.AreEqual(1, Oks, 'refused');
  Chk.AreEqual(1, FTold);
  { a timer presses it: the person is still typing }
  var Clock := TTimer.Create(Form);
  Clock.Interval := 10;
  FPressed := Undo;
  Clock.OnTimer := PressByTimer;
  Clock.Enabled := True;
  for var I := 1 to 100 do
    if Oks = 1 then
    begin
      Sleep(5);
      Pump;
    end;
  Chk.AreEqual(2, Oks, 'by a timer');
  Chk.AreEqual(1, FTold);
  Chk.AreEqual(1, FData.FieldByName('Item').AsInteger);
  { the navigator's Cancel: the last but one of its buttons }
  var Navigator := TDBNavigator.Create(Form);
  Navigator.VisibleButtons := [nbCancel];
  Navigator.DataSource := FSource;
  Place(Navigator, 7);
  Navigator.Width := 40;
  Pump;
  Box.SetFocus;
  Chk.IsTrue(FData.State = dsEdit);
  Click(Navigator);
  Chk.IsTrue(FData.State = dsBrowse, 'cancelled');
  Chk.AreEqual('1', Box.Text);
  Chk.AreEqual(1, FTold);
end;

{ a field's own event presses the button while the field is being finished }
procedure TUnreadInputTests.Finish_PressedFromTheFieldsEvent;
begin
  var Box := RefusedBox;
  SetActiveWindow(Form.Handle);
  FRefuses := False;
  FPressed := Speed;
  FData.FieldByName('Item').OnChange := PressByField;
  Oks := 0;
  Click(FPressed);
  Chk.AreEqual(2, Oks);
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
  Chk.IsTrue(Box.Focused);
end;

procedure TUnreadInputTests.PressByTimer(Sender: TObject);
begin
  TTimer(Sender).Enabled := False;
  FPressed.Click;
end;

procedure TUnreadInputTests.PressByField(Sender: TField);
begin
  FPressed.Click;
end;

procedure TUnreadInputTests.SpeedButton_LeavesFocusAndSelection;
begin
  FOther := TEdit.Create(Form);
  Place(FOther, 0);
  for var ButtonClass in TArray<TControlClass>([TSpeedButton, TToolButton]) do
  begin
    var Speed := autofree TCustomSpeedButton(ButtonClass.Create(Form));
    Speed.OnClick := CountOk;
    Place(Speed, 1);
    Show;
    FOther.Text := 'bold';
    FOther.SetFocus;
    FOther.SelStart := 1;
    FOther.SelLength := 2;
    Oks := 0;
    Click(Speed);
    Chk.AreEqual(1, Oks, 'clicked');
    Chk.IsTrue(FOther.Focused, 'the edit keeps the focus');
    Chk.AreEqual(2, FOther.SelLength, 'and its selection');
    Chk.IsFalse(Speed.TabStop);
    Chk.IsFalse(Speed.CanFocus);
    Speed.SetFocus;
    Chk.IsTrue(FOther.Focused, 'SetFocus gives it nothing');
    { for a program that wants it by the keyboard }
    Speed.TabStop := True;
    Click(Speed);
    Chk.IsTrue(Speed.Focused, 'TabStop on');
  end;
end;

procedure TUnreadInputTests.Refused_Condition;
begin
  var Box := RefusedBox;
  FData.FieldByName('Item').OnValidate := nil;
  FData.FieldByName('Item').CustomConstraint := 'x < 10';
  FData.FieldByName('Item').ConstraintErrorMessage := 'not that one';
  Click(Ok);
  Held(Box, 'a condition');
  Chk.AreEqual(1, FTold);
end;

procedure TUnreadInputTests.Refused_GridCell;
begin
  Application.OnException := Failed;
  FTold := 0;
  FRefuses := True;
  UseData(ftInteger);
  FData.AppendRecord([1]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
  var Grid := TDBGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 300, 120);
  Grid.DataSource := FSource;
  Show;
  Grid.SetFocus;
  Grid.Col := 0;
  Grid.EditorMode := True;
  Pump;
  Say('25');
  Chk.IsFalse(Form.FinishInputs);
  Chk.IsTrue(Grid.EditorMode, 'still open');
  Ok.Click;
  Chk.AreEqual(0, Oks);
  FRefuses := False;
  Ok.Click;
  Chk.AreEqual(1, Oks, 'asked again');
  Chk.AreEqual(25, FData.FieldByName('Item').AsInteger);
end;

initialization
  RegisterTest(TUnreadInputTests);

end.
