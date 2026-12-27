{ Fewer keys for the same value: a date from a day or a month and a day, a choice by its code or its initials, a field
  that is full, and the program's own way through a grid. }
unit KeyFastTests;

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
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Mask,
  Vcl.NumberEdit,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  Vcl.Grid,
  Vcl.FontDialog,
  Vcl.Graphics,
  Vcl.Timers,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyFastTests = class(TKeyTestCase)
  private
    FBefore, FAfter: TEdit;
    FPicker: TDateTimePicker;
    FCombo: TComboBox;
    FGrid: TGrid;
    FAsked: string;
    FGoTo: Integer;
    FTicks: Integer;
    FSeen: string;
    procedure FontTick(Sender: TObject);
    procedure Around(AControl: TCustomControl);
    procedure UsePicker;
    procedure UseCombo(AStyle: TComboStyle);
    procedure UseGrid;
    function  UseNumber: TNumberEdit;
    procedure DateIs(AYear, AMonth, ADay: Word; const AWhy: string = '');
    procedure NextCell(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean; var ACol, ARow: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { dates }
    procedure Date_DayOnly;
    procedure Date_DayOnlyLeavingByTab;
    procedure Date_DayThatIsNot;
    procedure Date_MonthAndDay;
    procedure Date_MonthAndDayThatIsNot;
    procedure Date_SixDigits;
    procedure Date_SixDigitsLongAgo;
    procedure Date_EightDigits;
    procedure Date_Separators;
    procedure Date_PlusAndMinus;
    procedure Date_Today;
    procedure Date_EmptyStartsToday;
    procedure Date_ReadOnlyStays;
    procedure Date_AsBeforeWithoutKeyEntry;
    { combo boxes }
    procedure Combo_ByInitials;
    procedure Combo_ByCode;
    procedure Combo_CodeDigitsAreNotCycled;
    procedure Combo_CodeOnlyWhenAsked;
    procedure Combo_OpenListFollows;
    procedure Combo_TypedCodeOnEnter;
    procedure Combo_TypedCodeOnTab;
    procedure Combo_TypedCodeOfTwo;
    procedure Combo_TypedNameWins;
    { a code of digits only (NumbersOnly) }
    procedure Digits_Pasted;
    procedure Digits_PastedTooMany;
    procedure Digits_PointAndSignTyped;
    procedure Font_SizeWithAPoint;
    { a number: an expression in it }
    procedure Number_ExpressionGoesOn;
    procedure Number_WrongExpressionStays;
    procedure Number_ExpressionEsc;
    procedure Number_ExpressionThenOk;
    procedure Number_ExpressionWithoutKeyEntry;
    { full }
    procedure Full_Edit;
    procedure Full_OffAsBefore;
    procedure Full_InTheMiddle;
    procedure Full_LastFieldStays;
    procedure Full_Mask;
    procedure Full_Date;
    { grid }
    procedure Grid_TabInTheEditor;
    procedure Grid_NextCellIsTold;
    procedure Grid_NextCellAfterEditing;
    procedure Grid_NextCellLeaves;
  end;

implementation

procedure TKeyFastTests.SetUp;
begin
  inherited;
  FAsked := '';
  FGoTo := MaxInt;
  Form.KeyEntry := keOn;
end;

procedure TKeyFastTests.TearDown;
begin
  HoldKey(VK_CONTROL, False);
  HoldKey(VK_SHIFT, False);
  inherited;
end;

procedure TKeyFastTests.Around(AControl: TCustomControl);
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

{ ---- dates ---- }

procedure TKeyFastTests.UsePicker;
begin
  FPicker := TDateTimePicker.Create(Form);
  FPicker.DateTime := EncodeDate(2026, 5, 20);
  Around(FPicker);
end;

procedure TKeyFastTests.DateIs(AYear, AMonth, ADay: Word; const AWhy: string);
begin
  Chk.AreEqual(FormatDateTime('yyyy-mm-dd', EncodeDate(AYear, AMonth, ADay)),
    FormatDateTime('yyyy-mm-dd', FPicker.DateTime), AWhy);
end;

procedure TKeyFastTests.Date_DayOnly;
begin
  UsePicker;
  Say('5');
  Press(VK_RETURN);
  DateIs(2026, 5, 5);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyFastTests.Date_DayOnlyLeavingByTab;
begin
  UsePicker;
  FPicker.TabMovesSegments := False;
  Say('12');
  Press(VK_TAB);
  DateIs(2026, 5, 12);
end;

procedure TKeyFastTests.Date_DayThatIsNot;
begin
  UsePicker;
  Say('32');
  Press(VK_RETURN);
  DateIs(2026, 5, 20);
  Chk.IsTrue(FPicker.Focused, 'stays');
end;

procedure TKeyFastTests.Date_MonthAndDay;
begin
  UsePicker;
  Say('0315');
  DateIs(2026, 3, 15);
  Press(VK_RETURN);
  DateIs(2026, 3, 15);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyFastTests.Date_MonthAndDayThatIsNot;
begin
  UsePicker;
  Say('0231');
  DateIs(2026, 5, 20);
  Chk.IsTrue(FPicker.Focused);
end;

procedure TKeyFastTests.Date_SixDigits;
begin
  UsePicker;
  Say('270408');
  Press(VK_RETURN);
  DateIs(2027, 4, 8);
end;

procedure TKeyFastTests.Date_SixDigitsLongAgo;
begin
  UsePicker;
  Say('850408');
  Press(VK_RETURN);
  DateIs(1985, 4, 8);
end;

procedure TKeyFastTests.Date_EightDigits;
begin
  UsePicker;
  Say('20271108');
  Press(VK_RETURN);
  DateIs(2027, 11, 8);
end;

procedure TKeyFastTests.Date_Separators;
begin
  UsePicker;
  Say('3-7');
  Press(VK_RETURN);
  DateIs(2026, 3, 7);
  FPicker.SetFocus;
  Say('2027/4/9');
  Press(VK_RETURN);
  DateIs(2027, 4, 9);
end;

procedure TKeyFastTests.Date_PlusAndMinus;
begin
  UsePicker;
  Say('+');
  DateIs(2026, 5, 21);
  Say('--');
  DateIs(2026, 5, 19);
  FPicker.DateTime := EncodeDate(2026, 5, 31);
  Say('+');
  DateIs(2026, 6, 1, 'over the end of the month');
end;

procedure TKeyFastTests.Date_Today;
begin
  UsePicker;
  Say('t');
  Chk.IsTrue(SameDate(Date, FPicker.DateTime));
  FPicker.DateTime := EncodeDate(2026, 5, 20);
  HoldKey(VK_CONTROL, True);
  Press(VK_OEM_1);
  HoldKey(VK_CONTROL, False);
  Chk.IsTrue(SameDate(Date, FPicker.DateTime), 'Ctrl+;');
end;

procedure TKeyFastTests.Date_EmptyStartsToday;
begin
  UsePicker;
  FPicker.AllowEmpty := True;
  FPicker.Clear;
  Chk.IsTrue(FPicker.IsEmpty);
  Say('1');
  Press(VK_RETURN);
  Chk.IsFalse(FPicker.IsEmpty);
  Chk.IsTrue(SameDate(StartOfTheMonth(Date), FPicker.DateTime));
  FPicker.Clear;
  FPicker.SetFocus;
  Say('+');
  Chk.IsTrue(SameDate(Date, FPicker.DateTime));
end;

procedure TKeyFastTests.Date_ReadOnlyStays;
begin
  UsePicker;
  FPicker.ReadOnly := True;
  Say('+t0315');
  DateIs(2026, 5, 20);
end;

procedure TKeyFastTests.Date_AsBeforeWithoutKeyEntry;
begin
  UsePicker;
  Form.KeyEntry := keOff;
  Say('+t');
  DateIs(2026, 5, 20);
  Say('0315');
  Chk.AreNotEqual(FormatDateTime('yyyy-mm-dd', EncodeDate(2026, 3, 15)), FormatDateTime('yyyy-mm-dd', FPicker.DateTime));
end;

{ ---- combo boxes ---- }

procedure TKeyFastTests.UseCombo(AStyle: TComboStyle);
begin
  FCombo := TComboBox.Create(Form);
  FCombo.Style := AStyle;
  FCombo.LoadFromJson('[{"name":"현금","value":"101"},{"name":"보통예금","value":"103"},{"name":"비품","value":"212"},' +
    '{"name":"받을어음","value":"110"},{"name":"제품","value":"150"},{"name":"제품","value":"151"}]');
  Around(FCombo);
end;

procedure TKeyFastTests.Combo_ByInitials;
begin
  UseCombo(cbsDropDownList);
  Say('ㅂㅇ');
  Chk.AreEqual(3, FCombo.ItemIndex);
  Sleep(1100);
  Say('ㅂㅌㅇ');
  Chk.AreEqual(1, FCombo.ItemIndex);
  Sleep(1100);
  Say('ㅂㅍ');
  Chk.AreEqual(2, FCombo.ItemIndex);
end;

procedure TKeyFastTests.Combo_ByCode;
begin
  UseCombo(cbsDropDownList);
  FCombo.FindByValue := True;
  FCombo.OnChange := CountChange;
  Say('212');
  Chk.AreEqual(2, FCombo.ItemIndex);
  Chk.AreEqual(1, Changes, 'told once');
end;

procedure TKeyFastTests.Combo_CodeDigitsAreNotCycled;
begin
  UseCombo(cbsDropDownList);
  FCombo.FindByValue := True;
  Say('110');
  Chk.AreEqual(3, FCombo.ItemIndex);
end;

procedure TKeyFastTests.Combo_CodeOnlyWhenAsked;
begin
  UseCombo(cbsDropDownList);
  Say('212');
  Chk.AreEqual(-1, FCombo.ItemIndex);
end;

procedure TKeyFastTests.Combo_OpenListFollows;
begin
  UseCombo(cbsDropDownList);
  Drive('{F4}ㅎ{ENTER}');
  Chk.AreEqual(0, FCombo.ItemIndex);
end;

procedure TKeyFastTests.Combo_TypedCodeOnEnter;
begin
  UseCombo(cbsDropDown);
  FCombo.FindByValue := True;
  Drive('103{ENTER}');
  Chk.AreEqual('보통예금', FCombo.Text);
  Chk.AreEqual('103', FCombo.SelectedValue);
end;

procedure TKeyFastTests.Combo_TypedCodeOnTab;
begin
  UseCombo(cbsDropDown);
  FCombo.FindByValue := True;
  Drive('212{TAB}');
  Chk.AreEqual('비품', FCombo.Text);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyFastTests.Combo_TypedCodeOfTwo;
begin
  UseCombo(cbsDropDown);
  FCombo.FindByValue := True;
  FCombo.LoadFromJson('[{"name":"a","value":"7"},{"name":"b","value":"7"}]');
  Drive('7{TAB}');
  Chk.AreEqual('7', FCombo.Text, 'which one is not known');
end;

procedure TKeyFastTests.Combo_TypedNameWins;
begin
  UseCombo(cbsDropDown);
  FCombo.FindByValue := True;
  FCombo.LoadFromJson('[{"name":"a","value":"7"},{"name":"7","value":"9"}]');
  Drive('7{TAB}');
  Chk.AreEqual('9', FCombo.SelectedValue);
end;

{ ---- digits only ---- }

type
  TOpenEdit = class(TEdit)
  end;

procedure TKeyFastTests.Digits_Pasted;

  { what is in the field after AText is pasted into the middle of 12 }
  function Pasted(const AText: string): string;
  begin
    var Edit := TOpenEdit.Create(Form);
    try
      Place(Edit, 0);
      Edit.NumbersOnly := True;
      Edit.Text := '12';
      Edit.SelStart := 1;
      Edit.PasteText(AText);
      Result := Edit.Text;
    finally
      Edit.Free;
    end;
  end;

begin
  for var Text in ['345', ' 345'#13#10, '345.00', '3-4-5-0'] do
    Chk.AreEqual(if Text = '3-4-5-0' then '12' else '13452', Pasted(Text), Text);
  Chk.AreEqual('112342', Pasted('1,234'));
  { numbers one reads in groups }
  for var Text in ['010-1234-5678', '010 1234 5678', '010.1234.5678', '(010) 1234-5678', '010)1234-5678'] do
    Chk.AreEqual('1010123456782', Pasted(Text), Text);
  Chk.AreEqual('112345678902', Pasted('123-45-67890'));
  Chk.AreEqual('11350802', Pasted('135-080'));
  { what would be another number }
  for var Text in ['1234.50', '.5', '-5', '-123456', '(123456)', '123456-', '1.234,50', '1,5', '12-5', '1.2.5', '1E5', '12a',
    '1234567.50-1', '123'#9'456', '123'#13#10'456', '+82-10-1234-5678'] do
    Chk.AreEqual('12', Pasted(Text), Text);
end;

procedure TKeyFastTests.Digits_PastedTooMany;
begin
  var Edit := TOpenEdit.Create(Form);
  Place(Edit, 0);
  Edit.NumbersOnly := True;
  Edit.MaxLength := 5;
  Edit.PasteText('123456');
  Chk.AreEqual('', Edit.Text, 'not a part of it');
  Edit.PasteText('12-345-6');
  Chk.AreEqual('', Edit.Text);
  Edit.Text := '12345';
  Edit.SelectAll;
  Edit.PasteText('67890');
  Chk.AreEqual('67890', Edit.Text);
end;

procedure TKeyFastTests.Digits_PointAndSignTyped;
begin
  Around(TEdit.Create(Form));
  FBefore.NumbersOnly := True;
  FBefore.SetFocus;
  Say('1234.50');
  Chk.AreEqual('1234', FBefore.Text, 'not 123450');
  Press(VK_BACK);
  Say('56');
  Chk.AreEqual('12356', FBefore.Text, 'corrected and typed on');
  FBefore.SelectAll;
  Say('-7');
  Chk.AreEqual('12356', FBefore.Text, 'not 7');
  FBefore.SelectAll;
  Press(VK_BACK);
  Say('010-1234-5678');
  Chk.AreEqual('01012345678', FBefore.Text, 'the hyphens of a number one reads in groups');
end;

procedure TKeyFastTests.FontTick(Sender: TObject);
begin
  { Screen lists the forms the application owns; this dialog has no owner }
  var Active: TObject := InnermostModalForm;
  if not (Active is TFontDialog) or not TFontDialog(Active).Visible or (TFontDialog(Active).ModalResult <> mrNone) then
    Exit;
  Inc(FTicks);
  var Dialog := TFontDialog(Active);
  var Size: TNumberEdit := nil;
  for var I := 0 to Dialog.ComponentCount - 1 do
    if Dialog.Components[I] is TNumberEdit then
      Size := TNumberEdit(Dialog.Components[I]);
  case FTicks of
    1:
      begin
        Size.SetFocus;
        Size.SelectAll;
        for var Letter in '10.5' do
          SendMessage(Size.Handle, WM_CHAR, Ord(Letter), 1);
        PostMessage(Dialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
      end;
    3:
      begin
        FSeen := Size.Text + '|' + Size.ErrorText;
        Size.SelectAll;
        for var Letter in '14' do
          SendMessage(Size.Handle, WM_CHAR, Ord(Letter), 1);
        PostMessage(Dialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
      end;
    40:
      begin
        FSeen := FSeen + ' then ' + Size.Text + '|' + Size.ErrorText + '|' + BoolToStr(Size.Focused, True);
        Dialog.ModalResult := mrCancel;
      end;
  end;
end;

procedure TKeyFastTests.Font_SizeWithAPoint;
begin
  Form.Show;
  var Font := TFont.Create;
  var Timer := TTimer.Create(nil);
  try
    Font.Size := 9;
    FTicks := 0;
    FSeen := '';
    Timer.Interval := 60;
    Timer.OnTimer := FontTick;
    Timer.Enabled := True;
    var Taken := TFontDialog.Execute(Font);
    Chk.IsTrue(Taken, 'taken in the end: ' + FSeen);
    Chk.IsTrue(FSeen.StartsWith('10.5|') and (FSeen <> '10.5|'), 'as it was typed, and why: ' + FSeen);
    Chk.AreEqual(14, Font.Size);
  finally
    Timer.Free;
    Font.Free;
  end;
end;

{ ---- full ---- }

function TKeyFastTests.UseNumber: TNumberEdit;
begin
  Result := TNumberEdit.Create(Form);
  Result.Value := 70;
  Around(Result);
  Form.Show;
  FBefore.SetFocus;
  Result.SetFocus;
  Pump;
end;

procedure TKeyFastTests.Number_ExpressionGoesOn;
begin
  var Number := UseNumber;
  Say('=12*3');
  Press(VK_RETURN);
  Chk.AreEqual('36', Number.ValueText);
  Chk.IsTrue(FAfter.Focused, 'one Enter, as for a number');
  Number.SetFocus;
  Say('=12*4');
  Press(VK_TAB);
  Chk.AreEqual('48', Number.ValueText);
  Chk.IsTrue(FAfter.Focused);
  Number.SetFocus;
  Say('=12*5');
  Press(VK_DOWN);
  Chk.AreEqual('60', Number.ValueText);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyFastTests.Number_WrongExpressionStays;
begin
  var Number := UseNumber;
  Say('=12*');
  for var Key in [VK_RETURN, VK_TAB, VK_DOWN] do
  begin
    Press(Key);
    Chk.IsTrue(Number.Focused, IntToStr(Key));
    Chk.AreEqual('=12*', Number.Text);
    Chk.AreEqual('70', Number.ValueText);
    Chk.AreNotEqual('', Number.ErrorText);
  end;
  Number.EnterAction := eaButton;
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks, 'nothing is saved with it');
  Say('2');
  Press(VK_RETURN);
  Chk.AreEqual('24', Number.ValueText);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyFastTests.Number_ExpressionEsc;
begin
  var Number := UseNumber;
  Say('=12*');
  Press(VK_RETURN);
  Press(VK_ESCAPE);
  Chk.AreEqual('70', Number.Text);
  Chk.AreEqual(0, Cancels);
  Chk.AreEqual('', Number.ErrorText);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);

  { left wrong with the mouse, put right later: Esc still knows the number before }
  Say('=12*');
  FAfter.SetFocus;
  Number.SetFocus;
  Say('=1+1');
  Press(VK_DOWN);
  Number.SetFocus;
  Chk.AreEqual('2', Number.Text);
end;

procedure TKeyFastTests.Number_ExpressionThenOk;
begin
  var Number := UseNumber;
  var Found := '';
  WhenOk := procedure
    begin
      Found := Number.ValueText;
    end;
  Say('=12*3');
  HoldKey(VK_CONTROL, True);
  Press(VK_RETURN);
  HoldKey(VK_CONTROL, False);
  Chk.AreEqual('36', Found, 'Ctrl+Enter saves the value');
end;

procedure TKeyFastTests.Number_ExpressionWithoutKeyEntry;
begin
  Form.KeyEntry := keOff;
  var Number := UseNumber;
  Say('=12*3');
  Press(VK_RETURN);
  Chk.AreEqual('36', Number.Text);
  Chk.AreEqual(0, Oks, 'the value is seen first');
  Chk.IsTrue(Number.Focused);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Say('=12*');
  Press(VK_TAB);
  Chk.IsTrue(Number.Focused, 'a wrong one stays here too');
  Press(VK_ESCAPE);
  Chk.AreEqual('36', Number.Text);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
  Say('=5*2');
  Press(VK_TAB);
  Chk.AreEqual('10', Number.ValueText);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyFastTests.Full_Edit;
begin
  var Edit := TEdit.Create(Form);
  Edit.MaxLength := 3;
  Edit.AutoTab := True;
  Around(Edit);
  Say('ab');
  Chk.IsTrue(Edit.Focused);
  Say('c');
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual('abc', Edit.Text);
end;

procedure TKeyFastTests.Full_OffAsBefore;
begin
  var Edit := TEdit.Create(Form);
  Edit.MaxLength := 3;
  Around(Edit);
  Say('abc');
  Chk.IsTrue(Edit.Focused);
end;

procedure TKeyFastTests.Full_InTheMiddle;
begin
  var Edit := TEdit.Create(Form);
  Edit.MaxLength := 3;
  Edit.AutoTab := True;
  Edit.Text := 'bc';
  Around(Edit);
  Edit.SelStart := 0;
  Say('a');
  Chk.AreEqual('abc', Edit.Text);
  Chk.IsTrue(Edit.Focused, 'something is being put right');
end;

procedure TKeyFastTests.Full_LastFieldStays;
begin
  var Edit := TEdit.Create(Form);
  Around(Edit);
  FAfter.MaxLength := 2;
  FAfter.AutoTab := True;
  FAfter.SetFocus;
  Say('ab');
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyFastTests.Full_Mask;
begin
  var Edit := TMaskEdit.Create(Form);
  Edit.EditMask := '000-00;1;_';
  Edit.AutoTab := True;
  Around(Edit);
  Say('1234');
  Chk.IsTrue(Edit.Focused);
  Say('5');
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual('123-45', Edit.Text);
end;

procedure TKeyFastTests.Full_Date;
begin
  UsePicker;
  FPicker.AutoTab := True;
  Say('20271108');
  Chk.IsTrue(FAfter.Focused);
  DateIs(2027, 11, 8);
  FPicker.SetFocus;
  Say('0315');
  Chk.IsTrue(FAfter.Focused, 'a month and a day are a whole date');
  DateIs(2027, 3, 15);
end;

{ ---- grid ---- }

procedure TKeyFastTests.UseGrid;
begin
  FGrid := TGrid.Create(Form);
  for var I := 0 to 2 do
    FGrid.Columns.Add.Width := 100;
  FGrid.Options := FGrid.Options - [goReadOnly];
  FGrid.RowCount := 3;
  FGrid.TabNavigatesOut := False;
  Around(FGrid);
  FGrid.Col := 0;
  FGrid.Row := 0;
end;

procedure TKeyFastTests.NextCell(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean;
  var ACol, ARow: Integer);
begin
  FAsked := FAsked + Format('%d,%d>%d,%d%s;', [AFromCol, AFromRow, ACol, ARow, if ABackwards then '<' else '']);
  if FGoTo <> MaxInt then
    ACol := FGoTo;
end;

procedure TKeyFastTests.Grid_TabInTheEditor;
begin
  UseGrid;
  FGrid.EditorMode := True;
  Pump;
  Say('7');
  Press(VK_TAB);
  Chk.AreEqual('7', FGrid.Cells[0, 0]);
  Chk.AreEqual(1, FGrid.Col);
  Chk.IsTrue(FGrid.Focused, 'the next cell, not the next field');
end;

procedure TKeyFastTests.Grid_NextCellIsTold;
begin
  UseGrid;
  FGrid.OnNextCell := NextCell;
  Press(VK_TAB);
  FGoTo := 0;
  HoldKey(VK_SHIFT, True);
  Press(VK_TAB);
  HoldKey(VK_SHIFT, False);
  FGoTo := 2;
  Press(VK_TAB);
  Chk.AreEqual('0,0>1,0;1,0>0,0<;0,0>1,0;', FAsked);
  Chk.AreEqual(2, FGrid.Col, 'the program passed one over');
end;

procedure TKeyFastTests.Grid_NextCellAfterEditing;
begin
  UseGrid;
  FGrid.OnNextCell := NextCell;
  FGoTo := 2;
  FGrid.EditorMode := True;
  Pump;
  Say('7');
  Press(VK_TAB);
  Chk.AreEqual('7', FGrid.Cells[0, 0]);
  Chk.AreEqual(2, FGrid.Col);
  FGrid.Col := 0;
  FAsked := '';
  FGrid.EditorMode := True;
  Pump;
  Press(VK_RETURN);
  Chk.IsTrue(FAsked <> '', 'Enter asks too');
  Chk.AreEqual(2, FGrid.Col);
end;

procedure TKeyFastTests.Grid_NextCellLeaves;
begin
  UseGrid;
  FGrid.OnNextCell := NextCell;
  FGoTo := -1;
  Press(VK_TAB);
  Chk.IsTrue(FAfter.Focused);
end;

initialization
  RegisterTest(TKeyFastTests);

end.
