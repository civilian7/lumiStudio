{ Enter through a form: fields one after the other, a key held down, and what a field does as it is left done before OK. }
unit FormKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.DbNumberEdit,
  Vcl.DataControls,
  Vcl.Samples.Spin,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  TFormKeyTests = class(TKeyTestCase)
  private
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FRefused: string;
    FExits: Integer;
    procedure NoteRefused(Sender: TObject; E: Exception);
    function  Edit(ARow: Integer): TEdit;
    procedure UseData;
    procedure Exited(Sender: TObject);
  published
    { EnterMovesFocus }
    procedure Moves_FromACheckBox;
    procedure Moves_PastARadioGroup;
    procedure Moves_BackPastARadioGroup;
    procedure Moves_FromARadioGroupControl;
    procedure Moves_ButtonIsPressed;
    procedure NotMoving_CheckBoxGoesToOk;
    { a key held down }
    procedure Held_DefaultButtonOnce;
    procedure Held_FocusedButtonOnce;
    procedure Held_FlatButtonOnce;
    procedure Held_DoesNotRunIntoOk;
    procedure Held_NewDialogStays;
    procedure Held_MemoStillRepeats;
    procedure Space_StillPresses;
    { the field's own finish, before OK }
    procedure Ok_NumberIsClamped;
    procedure Ok_SpinHasItsValue;
    procedure Ok_BlanksAreTrimmed;
    procedure Ok_OnExitIsNotCalled;
    procedure Ok_AccessKeyToo;
    procedure Cancel_CommitsNothing;
    procedure Ok_FieldHasTheText;
    procedure Ok_FieldHasTheNumber;
    procedure Ok_FieldHasTheMemo;
    procedure Ok_RefusedFieldIsNotSaved;
    { a memo }
    procedure Memo_EnterIsALine;
    procedure Memo_WantReturnsOffGoesToOk;
    procedure Memo_WantReturnsOffCtrlEnterIsALine;
    procedure Memo_WantReturnsOffMoves;
    procedure Memo_EscCancels;
  end;

implementation

function TFormKeyTests.Edit(ARow: Integer): TEdit;
begin
  Result := TEdit.Create(Form);
  Place(Result, ARow);
end;

procedure TFormKeyTests.Exited(Sender: TObject);
begin
  Inc(FExits);
end;

procedure TFormKeyTests.UseData;
begin
  FData := TMemoryDataSet.Create(Form);
  FData.AddField('Name', ftString, 20);
  FData.AddField('Amount', ftInteger);
  FData.AddField('Note', ftString, 200);
  FData.Open;
  FData.AppendRecord(['a', 1, 'n']);
  FSource := TDataSource.Create(Form);
  FSource.DataSet := FData;
end;

procedure TFormKeyTests.Moves_FromACheckBox;
begin
  Form.EnterMovesFocus := True;
  var Check := TCheckBox.Create(Form);
  Place(Check, 0);
  var Next := Edit(1);
  Form.Show;
  Check.SetFocus;
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Next.Focused);
  Chk.IsFalse(Check.Checked, 'Enter does not check it');
end;

procedure TFormKeyTests.Moves_PastARadioGroup;
begin
  Form.EnterMovesFocus := True;
  var Group := TPanel.Create(Form);
  Group.Parent := Form;
  Group.SetBounds(0, 0, 300, 100);
  var First := TRadioButton.Create(Form);
  Place(First, 0, Group);
  var Second := TRadioButton.Create(Form);
  Place(Second, 1, Group);
  var Next := Edit(4);
  Form.Show;
  First.SetFocus;
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Next.Focused, 'none chosen: past the group');
  Second.Checked := True;
  Second.SetFocus;
  Press(VK_RETURN);
  Chk.IsTrue(Next.Focused, 'one chosen');
end;

procedure TFormKeyTests.Moves_BackPastARadioGroup;
begin
  Form.EnterMovesFocus := True;
  var Before := Edit(0);
  var First := TRadioButton.Create(Form);
  Place(First, 1);
  var Second := TRadioButton.Create(Form);
  Place(Second, 2);
  var Other := TRadioButton.Create(Form);
  Other.GroupIndex := 1;
  Place(Other, 3);
  Form.Show;
  Before.SetFocus;
  Press(VK_RETURN);
  Chk.IsTrue(First.Focused);
  Press(VK_RETURN);
  Chk.IsTrue(Other.Focused, 'another group is another stop');
end;

procedure TFormKeyTests.Moves_FromARadioGroupControl;
begin
  Form.EnterMovesFocus := True;
  var Group := TRadioGroup.Create(Form);
  Group.Parent := Form;
  Group.SetBounds(0, 0, 200, 100);
  Group.Items.Add('a');
  Group.Items.Add('b');
  var Next := Edit(4);
  Form.Show;
  Group.SetFocus;
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(Next.Focused);
end;

procedure TFormKeyTests.Moves_ButtonIsPressed;
begin
  Form.EnterMovesFocus := True;
  Form.Show;
  Ok.SetFocus;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TFormKeyTests.NotMoving_CheckBoxGoesToOk;
begin
  var Check := TCheckBox.Create(Form);
  Place(Check, 0);
  Form.Show;
  Check.SetFocus;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TFormKeyTests.Held_DefaultButtonOnce;
begin
  var Field := Edit(0);
  Form.Show;
  Field.SetFocus;
  Press(VK_RETURN, 5);
  Chk.AreEqual(1, Oks);
  Press(VK_RETURN);
  Chk.AreEqual(2, Oks, 'let go and pressed again');
end;

procedure TFormKeyTests.Held_FocusedButtonOnce;
begin
  var Other := TButton.Create(Form);
  Other.OnClick := CountChange;
  Place(Other, 0);
  Form.Show;
  Other.SetFocus;
  Press(VK_RETURN, 5);
  Chk.AreEqual(1, Changes);
  Chk.AreEqual(0, Oks);
end;

procedure TFormKeyTests.Held_FlatButtonOnce;
begin
  Ok.Default := False;
  var Field := Edit(0);
  var Flat := TFlatButton.Create(Form);
  Flat.TabStop := True;
  Flat.OnClick := CountChange;
  Place(Flat, 1);
  Form.Show;
  Flat.SetFocus;
  Press(VK_RETURN, 5);
  Chk.AreEqual(1, Changes);
  Field.SetFocus;
  Hold(VK_RETURN, 1);
  Flat.SetFocus;
  PostMessage(Form.Handle, WM_KEYDOWN, VK_RETURN, 1 or (1 shl 30));
  Pump;
  LetGo(VK_RETURN);
  Chk.AreEqual(1, Changes, 'held since the field before');
end;

procedure TFormKeyTests.Held_DoesNotRunIntoOk;
begin
  Form.EnterMovesFocus := True;
  Ok.TabOrder := 5;
  var First := Edit(0);
  First.TabOrder := 0;
  var Second := Edit(1);
  Second.TabOrder := 1;
  Form.Show;
  First.SetFocus;
  Press(VK_RETURN, 8);
  Chk.AreEqual(0, Oks);
  Chk.AreEqual(0, Cancels);
end;

procedure TFormKeyTests.Held_NewDialogStays;
begin
  { the key that opened it is still down: the new form's default button }
  var Field := Edit(0);
  Form.Show;
  Field.SetFocus;
  Hold(VK_RETURN, 0);
  Chk.AreEqual(1, Oks);
  var First := Form;
  var Second := TForm.CreateNew(nil);
  try
    var Yes := TButton.Create(Second);
    Yes.Parent := Second;
    Yes.Default := True;
    Yes.OnClick := CountChange;
    Second.Show;
    Yes.SetFocus;
    PostMessage(Second.Handle, WM_KEYDOWN, VK_RETURN, 1 or (1 shl 30));
    Pump;
    Form := Second;
    LetGo(VK_RETURN);
    Chk.AreEqual(0, Changes, 'not answered by the same key');
    Press(VK_RETURN);
    Chk.AreEqual(1, Changes);
  finally
    Form := First;
    Second.Free;
  end;
end;

procedure TFormKeyTests.Held_MemoStillRepeats;
begin
  var Memo := TMemo.Create(Form);
  Place(Memo, 0);
  Form.Show;
  Memo.SetFocus;
  Press(VK_RETURN, 3);
  Chk.AreEqual(5, Memo.Lines.Count);
end;

procedure TFormKeyTests.Space_StillPresses;
begin
  Form.Show;
  Ok.SetFocus;
  Press(VK_SPACE, 3);
  Chk.AreEqual(1, Oks);
end;

procedure TFormKeyTests.Ok_NumberIsClamped;
begin
  var Number := TNumberEdit.Create(Form);
  Number.MaxValue := '100';
  Number.RangeAction := raClamp;
  Place(Number, 0);
  Form.Show;
  Number.SetFocus;
  Number.SelectAll;
  var Seen := '';
  WhenOk := procedure begin Seen := Number.Text; end;
  Say('250');
  Press(VK_RETURN);
  Chk.AreEqual('100', Seen);
end;

procedure TFormKeyTests.Ok_SpinHasItsValue;
begin
  var Spin := TSpinEdit.Create(Form);
  Spin.Max := 100;
  Spin.OnChange := CountChange;
  Place(Spin, 0);
  Form.Show;
  Spin.SetFocus;
  Spin.SelectAll;
  Changes := 0;
  var Seen := '';
  WhenOk := procedure begin Seen := Spin.Text + '/' + FloatToStr(Spin.Value) + '/' + IntToStr(Changes); end;
  Say('250');
  Press(VK_RETURN);
  Chk.AreEqual('', Seen, 'outside its range: the button is held back');
  Chk.AreEqual('250', Spin.Text);
  Spin.SelectAll;
  Changes := 0;
  Say('25');
  Press(VK_RETURN);
  Chk.AreEqual('25/25/1', Seen, 'text, value, told');
end;

procedure TFormKeyTests.Ok_BlanksAreTrimmed;
begin
  var Field := Edit(0);
  Field.TrimMode := etrAll;
  Form.Show;
  Field.SetFocus;
  var Seen := '';
  WhenOk := procedure begin Seen := Field.Text; end;
  Say(' kim ');
  Press(VK_RETURN);
  Chk.AreEqual('kim', Seen);
end;

procedure TFormKeyTests.Ok_OnExitIsNotCalled;
begin
  FExits := 0;
  var Field := Edit(0);
  Field.OnExit := Exited;
  Form.Show;
  Field.SetFocus;
  Say('a');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual(0, FExits, 'the field is not left');
  Chk.IsTrue(Field.Focused);
end;

procedure TFormKeyTests.Ok_AccessKeyToo;
begin
  var Field := Edit(0);
  Field.TrimMode := etrAll;
  Ok.Caption := '&Save';
  Form.Show;
  Field.SetFocus;
  var Seen := '';
  WhenOk := procedure begin Seen := Field.Text; end;
  Say(' kim ');
  Ok.Perform(CM_DIALOGCHAR, Ord('S'), 0);
  Chk.AreEqual('kim', Seen);
end;

procedure TFormKeyTests.Cancel_CommitsNothing;
begin
  UseData;
  var Field := TDBEdit.Create(Form);
  Place(Field, 0);
  Field.DataSource := FSource;
  Field.DataField := 'Name';
  Form.Show;
  Field.SetFocus;
  Say('b');
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
  Chk.AreEqual('a', FData.FieldByName('Name').AsString);
end;

procedure TFormKeyTests.Ok_FieldHasTheText;
begin
  UseData;
  var Field := TDBEdit.Create(Form);
  Field.TrimMode := etrAll;
  Place(Field, 0);
  Field.DataSource := FSource;
  Field.DataField := 'Name';
  Form.Show;
  Field.SetFocus;
  Field.SelectAll;
  var Seen := '';
  WhenOk := procedure begin Seen := FData.FieldByName('Name').AsString; end;
  Say('lee ');
  Press(VK_RETURN);
  Chk.AreEqual('lee', Seen);
  Chk.IsTrue(FData.State = dsEdit, 'not posted');
end;

procedure TFormKeyTests.Ok_FieldHasTheNumber;
begin
  UseData;
  var Field := TDBNumberEdit.Create(Form);
  Field.MaxValue := '100';
  Field.RangeAction := raClamp;
  Place(Field, 0);
  Field.DataSource := FSource;
  Field.DataField := 'Amount';
  Form.Show;
  Field.SetFocus;
  Field.SelectAll;
  var Seen := '';
  WhenOk := procedure begin Seen := FData.FieldByName('Amount').AsString; end;
  Say('250');
  Press(VK_RETURN);
  Chk.AreEqual('100', Seen);
end;

procedure TFormKeyTests.Ok_FieldHasTheMemo;
begin
  UseData;
  var Field := TDBMemo.Create(Form);
  Field.WantReturns := False;
  Place(Field, 0);
  Field.DataSource := FSource;
  Field.DataField := 'Note';
  Form.Show;
  Field.SetFocus;
  var Seen := '';
  WhenOk := procedure begin Seen := FData.FieldByName('Note').AsString; end;
  Say('x');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.IsTrue(Seen.Contains('x'), Seen);
end;

{ a value the field does not take: said, and nothing is saved }
procedure TFormKeyTests.NoteRefused(Sender: TObject; E: Exception);
begin
  FRefused := E.ClassName;
end;

procedure TFormKeyTests.Ok_RefusedFieldIsNotSaved;
begin
  UseData;
  var Field := TDBEdit.Create(Form);
  Place(Field, 0);
  Field.DataSource := FSource;
  Field.DataField := 'Amount';
  Form.Show;
  Field.SetFocus;
  Field.SelectAll;
  Field.SelText := 'abc';

  { the application shows what the field says of it }
  FRefused := '';
  Application.OnException := NoteRefused;
  try
    SendMessage(Form.Handle, WM_KEYDOWN, VK_RETURN, 1);
  finally
    Application.OnException := nil;
  end;

  Chk.AreEqual('EDatabaseError', FRefused);
  Chk.AreEqual(0, Oks);
  Chk.IsTrue(FData.State = dsEdit);
  Chk.IsTrue(Field.Focused);
end;

procedure TFormKeyTests.Memo_EnterIsALine;
begin
  var Memo := TMemo.Create(Form);
  Place(Memo, 0);
  Form.Show;
  Memo.SetFocus;
  Say('a');
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks);
  Chk.AreEqual(2, Memo.Lines.Count);
end;

procedure TFormKeyTests.Memo_WantReturnsOffGoesToOk;
begin
  var Memo := TMemo.Create(Form);
  Memo.WantReturns := False;
  Place(Memo, 0);
  Form.Show;
  Memo.SetFocus;
  Say('a');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('a', Memo.Text);
end;

procedure TFormKeyTests.Memo_WantReturnsOffCtrlEnterIsALine;
begin
  var Memo := TMemo.Create(Form);
  Memo.WantReturns := False;
  Place(Memo, 0);
  Form.Show;
  Memo.SetFocus;
  Say('a');
  var Before, WithCtrl: TKeyboardState;
  GetKeyboardState(Before);
  WithCtrl := Before;
  WithCtrl[VK_CONTROL] := $80;
  SetKeyboardState(WithCtrl);
  try
    SendMessage(Form.Handle, WM_KEYDOWN, VK_RETURN, 1);
  finally
    SetKeyboardState(Before);
  end;
  Chk.AreEqual(0, Oks);
  Chk.AreEqual(2, Memo.Lines.Count);
end;

procedure TFormKeyTests.Memo_WantReturnsOffMoves;
begin
  Form.EnterMovesFocus := True;
  var Memo := TMemo.Create(Form);
  Memo.WantReturns := False;
  Place(Memo, 0);
  var Next := Edit(1);
  Form.Show;
  Memo.SetFocus;
  Press(VK_RETURN);
  Chk.IsTrue(Next.Focused);
end;

procedure TFormKeyTests.Memo_EscCancels;
begin
  var Memo := TMemo.Create(Form);
  Place(Memo, 0);
  Form.Show;
  Memo.SetFocus;
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

initialization
  RegisterTest(TFormKeyTests);

end.
