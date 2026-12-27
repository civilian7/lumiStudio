{ KeyPreview: the form's OnKeyDown, OnKeyPress and OnKeyUp before the control's, and what an old program does with them -
  Enter goes to the next field - moving one field and pressing nothing else. }
unit KeyPreviewTests;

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
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.ComboBox,
  Vcl.Grid,
  Vcl.TextEditor,
  Vcl.Timers,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  { how FormKeyPress goes on to the next field }
  TMoving = (movNot, movSelectNext, movDialogMessage);

  TKeyPreviewTests = class(TKeyTestCase)
  private
    { every handler called, in order: 'form down 13 ' }
    FLog: string;
    FMoving: TMoving;
    { characters and keys the form's handlers make 0 }
    FTaken: set of Byte;
    FTakenKeys: set of Byte;
    FUpperCase: Boolean;
    FNext: TEdit;
    FTimer: TTimer;
    FDialog: TForm;
    FAfterEscape: Integer;
    function  Edit(ARow: Integer; AParent: TWinControl = nil): TEdit;
    function  NameOf(Sender: TObject): string;
    procedure Watch(AForm: TCustomForm);
    procedure WatchControl(AControl: TEdit);
    procedure KeyDowns(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure KeyUps(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure KeyPresses(Sender: TObject; var Key: Char);
    procedure GoesOn(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure NoButtons;
    procedure ShowDialog(AInside: Boolean; AKeys: TNotifyEvent);
    procedure EscapeInDialog(Sender: TObject);
    procedure LetterInDialog(Sender: TObject);
    procedure Post(AMessage: Cardinal; AParam: WPARAM; AData: LPARAM);
  published
    procedure All_FormFirst;
    procedure Off_ControlOnly;
    procedure Default_IsOff;
    procedure Press_TakenStaysOut;
    procedure Press_ChangedGoesOn;
    procedure Down_TakenStaysOut;
    procedure Enter_SelectNextIsOneField;
    procedure Enter_DialogMessageIsOneField;
    procedure Enter_NotTakenIsOneFieldToo;
    procedure Enter_TabOrderNotCreationOrder;
    procedure Enter_DefaultButtonOnly;
    procedure Enter_WithKeyEntryIsOneField;
    procedure Enter_MovedByKeyDownIsNotTheNextOnes;
    procedure Enter_NewDialogDoesNotGetIt;
    procedure Tab_IsNoKey;
    procedure Memo_EnterMoves;
    procedure Editor_AsksTheFormOnce;
    procedure Alt_FormSeesIt;
    procedure Alt_TakenIsNoAccelerator;
    procedure Alt_LeftIsAnAccelerator;
    procedure Nothing_Focused;
    procedure Nothing_FocusedEnterIsTheButtons;
    procedure Modal_EscEndsIt;
    procedure Modal_EscTakenByKeyDown;
    procedure Modal_EscTakenByKeyPress;
    procedure Inside_DialogsOwn;
    procedure Mdi_ChildsOwn;
    procedure Mdi_NothingFocusedInTheChild;
    procedure Embedded_OuterFirst;
    procedure Grid_CellEnterIsTheGrids;
    procedure Grid_FirstLetterOnce;
    procedure Combo_EscClosesTheListOnly;
    procedure Combo_EnterChoosesFirst;
    procedure Grid_LeftByTheForm;
    procedure Korean_CharacterOnce;
    procedure Surrogates_BothHalves;
    procedure Message_NextAndBack;
  end;

implementation

const
  ONCE = 1;
  ALT_DOWN = 1 shl 29;

function TKeyPreviewTests.Edit(ARow: Integer; AParent: TWinControl): TEdit;
begin
  Result := TEdit.Create(if Assigned(AParent) then AParent else Form);
  Place(Result, ARow, AParent);
end;

function TKeyPreviewTests.NameOf(Sender: TObject): string;
begin
  Result := TComponent(Sender).Name;
  if Result = '' then
    Result := if Sender is TCustomForm then 'form' else 'field';
end;

procedure TKeyPreviewTests.Watch(AForm: TCustomForm);
begin
  FLog := '';
  FMoving := movNot;
  FTaken := [];
  FTakenKeys := [];
  FUpperCase := False;
  AForm.KeyPreview := True;
  AForm.OnKeyDown := KeyDowns;
  AForm.OnKeyPress := KeyPresses;
  AForm.OnKeyUp := KeyUps;
end;

procedure TKeyPreviewTests.WatchControl(AControl: TEdit);
begin
  AControl.OnKeyDown := KeyDowns;
  AControl.OnKeyPress := KeyPresses;
  AControl.OnKeyUp := KeyUps;
end;

procedure TKeyPreviewTests.KeyDowns(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FLog := FLog + NameOf(Sender) + ' down ' + (if ssAlt in Shift then 'alt+' else '') + IntToStr(Key) + ' ';
  if (Sender is TCustomForm) and (Byte(Key) in FTakenKeys) then
    Key := 0;
end;

procedure TKeyPreviewTests.KeyUps(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FLog := FLog + NameOf(Sender) + ' up ' + IntToStr(Key) + ' ';
end;

procedure TKeyPreviewTests.KeyPresses(Sender: TObject; var Key: Char);
begin
  FLog := FLog + NameOf(Sender) + ' press ' + IntToStr(Ord(Key)) + ' ';
  if not (Sender is TCustomForm) then
    Exit;
  if FUpperCase then
    Key := UpCase(Key);
  if Key = #13 then
    case FMoving of
      movSelectNext:
        TCustomForm(Sender).SelectNext(TCustomForm(Sender).ActiveControl, True, True);
      movDialogMessage:
        TCustomForm(Sender).Perform(WM_NEXTDLGCTL, 0, 0);
    end;
  if (Ord(Key) < 256) and (Byte(Ord(Key)) in FTaken) then
    Key := #0;
end;

procedure TKeyPreviewTests.GoesOn(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
    FNext.SetFocus;
end;

procedure TKeyPreviewTests.NoButtons;
begin
  Ok.Default := False;
  Cancel.Cancel := False;
end;

procedure TKeyPreviewTests.Post(AMessage: Cardinal; AParam: WPARAM; AData: LPARAM);
begin
  PostMessage(Form.Handle, AMessage, AParam, AData);
  Pump;
end;

procedure TKeyPreviewTests.All_FormFirst;
begin
  var One := Edit(0);
  WatchControl(One);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Press(Ord('1'));
  Chk.AreEqual('form down 49 field down 49 form press 49 field press 49 form up 49 field up 49 ', FLog);
  Chk.AreEqual('1', One.Text);
end;

procedure TKeyPreviewTests.Off_ControlOnly;
begin
  var One := Edit(0);
  WatchControl(One);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Form.KeyPreview := False;
  Press(Ord('1'));
  Chk.AreEqual('field down 49 field press 49 field up 49 ', FLog);
end;

procedure TKeyPreviewTests.Default_IsOff;
begin
  Chk.IsFalse(Form.KeyPreview, 'as the form file has it when it says nothing');
end;

procedure TKeyPreviewTests.Press_TakenStaysOut;
begin
  var One := Edit(0);
  WatchControl(One);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FTaken := [Ord('1')];
  Press(Ord('1'));
  Press(Ord('2'));
  Chk.AreEqual('2', One.Text);
  Chk.IsTrue(Pos('field press 49', FLog) = 0, FLog);
end;

procedure TKeyPreviewTests.Press_ChangedGoesOn;
begin
  var One := Edit(0);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FUpperCase := True;
  Say('abc');
  Chk.AreEqual('ABC', One.Text);
end;

procedure TKeyPreviewTests.Down_TakenStaysOut;
begin
  var One := Edit(0);
  WatchControl(One);
  One.Text := 'x';
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FTakenKeys := [VK_DELETE];
  Press(VK_DELETE);
  Chk.AreEqual('form down 46 form up 46 field up 46 ', FLog);
  Chk.AreEqual('x', One.Text);
end;

procedure TKeyPreviewTests.Enter_SelectNextIsOneField;
begin
  NoButtons;
  var One := Edit(0);
  var Two := Edit(1);
  var Three := Edit(2);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused, 'one field on');
  Press(VK_RETURN);
  Chk.IsTrue(Three.Focused, 'and one more');
end;

procedure TKeyPreviewTests.Enter_DialogMessageIsOneField;
begin
  NoButtons;
  var One := Edit(0);
  var Two := Edit(1);
  Edit(2);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movDialogMessage;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused);
end;

procedure TKeyPreviewTests.Enter_NotTakenIsOneFieldToo;
begin
  NoButtons;
  var One := Edit(0);
  var Two := Edit(1);
  WatchControl(Two);
  Edit(2);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused, 'Key := #0 forgotten');
  Chk.IsTrue(Pos('field press', FLog) = 0, 'the next field has no Enter: ' + FLog);
end;

procedure TKeyPreviewTests.Enter_TabOrderNotCreationOrder;
begin
  NoButtons;
  var One := Edit(0);
  var Last := Edit(1);
  var Second := Edit(2);
  One.TabOrder := 0;
  Second.TabOrder := 1;
  Last.TabOrder := 2;
  Ok.TabOrder := 3;
  Cancel.TabOrder := 4;
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Second.Focused, 'where Tab would go');
  Press(VK_RETURN);
  Chk.IsTrue(Last.Focused);
  Form.SelectNext(Last, False, True);
  Chk.IsTrue(Second.Focused, 'back');
end;

procedure TKeyPreviewTests.Enter_DefaultButtonOnly;
begin
  var One := Edit(0);
  Edit(1);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks, 'the button');
  Chk.IsTrue(One.Focused, 'and nothing else');
  Chk.AreEqual('', FLog, 'the Enter was the button''s, let go too');
end;

procedure TKeyPreviewTests.Enter_WithKeyEntryIsOneField;
begin
  var One := Edit(0);
  var Two := Edit(1);
  Edit(2);
  Form.KeyEntry := keOn;
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused, 'one, though both would move');
  Chk.AreEqual(0, Oks);
end;

procedure TKeyPreviewTests.Enter_MovedByKeyDownIsNotTheNextOnes;
begin
  NoButtons;
  var One := Edit(0);
  var Two := Edit(1);
  WatchControl(Two);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Form.OnKeyDown := nil;
  FNext := Two;
  One.OnKeyDown := GoesOn;
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused);
  Chk.IsTrue(Pos('press', FLog) = 0, 'no second Enter: ' + FLog);
end;

procedure TKeyPreviewTests.Enter_NewDialogDoesNotGetIt;
begin
  var One := Edit(0);
  WatchControl(One);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  { the loop of a dialog the button shows }
  WhenOk :=
    procedure
    begin
      Pump;
    end;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.IsTrue(Pos('press', FLog) = 0, FLog);
end;

procedure TKeyPreviewTests.Tab_IsNoKey;
begin
  var One := Edit(0);
  var Two := Edit(1);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Press(VK_TAB);
  Chk.IsTrue(Two.Focused);
  Chk.AreEqual('', FLog);
end;

procedure TKeyPreviewTests.Memo_EnterMoves;
begin
  var Notes := TMemo.Create(Form);
  Place(Notes, 0);
  var Two := Edit(1);
  Form.Show;
  Notes.SetFocus;
  Watch(Form);
  Press(VK_RETURN);
  Chk.AreEqual(2, Notes.Lines.Count, 'a line, the button is not pressed');
  FMoving := movDialogMessage;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Two.Focused);
  Chk.AreEqual(2, Notes.Lines.Count, 'no line more');
end;

procedure TKeyPreviewTests.Editor_AsksTheFormOnce;
begin
  var Code := TTextEditor.Create(Form);
  Code.Parent := Form;
  Code.SetBounds(0, 0, 200, 100);
  Form.Show;
  Code.SetFocus;
  Watch(Form);
  Say('a');
  Chk.AreEqual('form press 97 ', FLog, 'it asked the form by itself before');
end;

procedure TKeyPreviewTests.Alt_FormSeesIt;
begin
  var One := Edit(0);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  { sent: a posted one is made a letter without the Alt that nobody holds }
  SendMessage(Form.Handle, WM_SYSKEYDOWN, Ord('Q'), ONCE or ALT_DOWN);
  Post(WM_SYSKEYUP, Ord('Q'), ONCE or ALT_DOWN or (LPARAM(3) shl 30));
  Post(WM_SYSKEYDOWN, VK_F10, ONCE);
  Chk.AreEqual('form down alt+81 form up 81 form down 121 ', FLog);
  Post(WM_CANCELMODE, 0, 0);
end;

procedure TKeyPreviewTests.Alt_TakenIsNoAccelerator;
begin
  var One := Edit(0);
  Ok.Caption := '&Save';
  Form.Show;
  One.SetFocus;
  Watch(Form);
  FTakenKeys := [Ord('S')];
  PostMessage(Form.Handle, WM_SYSKEYDOWN, Ord('S'), ONCE or ALT_DOWN);
  Post(WM_SYSCHAR, Ord('s'), ONCE or ALT_DOWN);
  Chk.AreEqual(0, Oks, 'the form did it');
end;

procedure TKeyPreviewTests.Alt_LeftIsAnAccelerator;
begin
  var One := Edit(0);
  Ok.Caption := '&Save';
  Form.Show;
  One.SetFocus;
  Watch(Form);
  SendMessage(Form.Handle, WM_SYSKEYDOWN, Ord('S'), ONCE or ALT_DOWN);
  Post(WM_SYSCHAR, Ord('s'), ONCE or ALT_DOWN);
  Chk.AreEqual(1, Oks);
  Chk.IsTrue(Pos('press', FLog) = 0, 'no OnKeyPress with Alt');
end;

procedure TKeyPreviewTests.Nothing_Focused;
begin
  NoButtons;
  Form.Show;
  Form.ActiveControl := nil;
  Watch(Form);
  Form.KeyPreview := False;
  Press(Ord('1'));
  Chk.AreEqual('form down 49 form press 49 form up 49 ', FLog, 'once, KeyPreview or not');
  Form.KeyPreview := True;
  FLog := '';
  Press(Ord('1'));
  Chk.AreEqual('form down 49 form press 49 form up 49 ', FLog);
end;

procedure TKeyPreviewTests.Nothing_FocusedEnterIsTheButtons;
begin
  Form.Show;
  Form.ActiveControl := nil;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

{ a modal form with a field, keys posted to it from a timer; FAfterEscape counts the beats it stayed open }
procedure TKeyPreviewTests.ShowDialog(AInside: Boolean; AKeys: TNotifyEvent);
begin
  FDialog := TForm.CreateNew(nil);
  try
    FDialog.SetBounds(0, 0, 200, 120);
    FDialog.Name := 'dialog';
    if AInside then
      FDialog.ModalInside := miInside;
    Edit(0, FDialog);
    var KeysBefore := FTakenKeys;
    var CharactersBefore := FTaken;
    Watch(FDialog);
    FTakenKeys := KeysBefore;
    FTaken := CharactersBefore;
    FAfterEscape := 0;
    FTimer := TTimer.Create(nil);
    try
      FTimer.Interval := 30;
      FTimer.OnTimer := AKeys;
      FTimer.Enabled := True;
      FDialog.ShowModal;
    finally
      FreeAndNil(FTimer);
    end;
  finally
    FreeAndNil(FDialog);
  end;
end;

procedure TKeyPreviewTests.EscapeInDialog(Sender: TObject);
begin
  if FAfterEscape = 0 then
    PostMessage(if FDialog.Handle <> 0 then FDialog.WindowControl.Handle else Form.Handle, WM_KEYDOWN, VK_ESCAPE, ONCE);
  Inc(FAfterEscape);
  if FAfterEscape = 6 then
    FDialog.ModalResult := mrOk;
end;

procedure TKeyPreviewTests.LetterInDialog(Sender: TObject);
begin
  if FAfterEscape = 0 then
    PostMessage(Form.Handle, WM_KEYDOWN, Ord('1'), ONCE);
  Inc(FAfterEscape);
  if FAfterEscape = 4 then
    FDialog.ModalResult := mrOk;
end;

procedure TKeyPreviewTests.Modal_EscEndsIt;
begin
  Form.Show;
  ShowDialog(False, EscapeInDialog);
  Chk.IsTrue(FAfterEscape < 6, 'closed by it');
  Chk.AreEqual('dialog down 27 dialog press 27 ', FLog, 'after its handlers');
end;

procedure TKeyPreviewTests.Modal_EscTakenByKeyDown;
begin
  Form.Show;
  FTakenKeys := [VK_ESCAPE];
  ShowDialog(False, EscapeInDialog);
  Chk.AreEqual(6, FAfterEscape, 'stayed open');
end;

procedure TKeyPreviewTests.Modal_EscTakenByKeyPress;
begin
  Form.Show;
  FTaken := [27];
  ShowDialog(False, EscapeInDialog);
  Chk.AreEqual(6, FAfterEscape, 'stayed open');
end;

procedure TKeyPreviewTests.Inside_DialogsOwn;
begin
  Form.SetBounds(0, 0, 700, 600);
  var One := Edit(0);
  Form.Show;
  One.SetFocus;
  SetActiveWindow(Form.Handle);
  Watch(Form);
  ShowDialog(True, LetterInDialog);
  Chk.AreEqual('dialog down 49 dialog press 49 ', FLog, 'not the form around it');
  Chk.AreEqual('', One.Text);
end;

procedure TKeyPreviewTests.Mdi_ChildsOwn;
begin
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Form.Show;
  Pump;
  var Child := TForm.CreateNew(Form);
  Child.Name := 'child';
  Child.SetBounds(0, 0, 300, 200);
  var First := Edit(0, Child);
  var Second := Edit(1, Child);
  Child.FormStyle := fsMDIChild;
  Pump;
  First.SetFocus;
  Watch(Form);
  Watch(Child);
  FMoving := movDialogMessage;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsTrue(Second.Focused);
  Chk.IsTrue(Pos('form', FLog) = 0, 'the main form does not see a child''s keys: ' + FLog);
  Chk.IsTrue(Pos('child press 13', FLog) > 0, FLog);
end;

procedure TKeyPreviewTests.Mdi_NothingFocusedInTheChild;
begin
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Form.Show;
  Pump;
  var Child := TForm.CreateNew(Form);
  Child.Name := 'child';
  Child.SetBounds(0, 0, 300, 200);
  Child.FormStyle := fsMDIChild;
  Pump;
  Form.ActiveControl := nil;
  Watch(Form);
  Watch(Child);
  Press(Ord('1'));
  Chk.AreEqual('child down 49 child press 49 child up 49 ', FLog);
end;

procedure TKeyPreviewTests.Embedded_OuterFirst;
begin
  var Page := TForm.CreateNew(Form);
  Page.Name := 'page';
  Page.BorderStyle := bsNone;
  Page.Parent := Form;
  Page.SetBounds(0, 0, 300, 200);
  Page.Visible := True;
  var One := Edit(0, Page);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Watch(Page);
  Post(WM_CHAR, Ord('a'), ONCE);
  Chk.AreEqual('form press 97 page press 97 ', FLog);
  Chk.AreEqual('a', One.Text);
end;

procedure TKeyPreviewTests.Grid_CellEnterIsTheGrids;
begin
  NoButtons;
  var Cells := TGrid.Create(Form);
  Cells.Parent := Form;
  Cells.SetBounds(0, 0, 400, 200);
  Cells.Columns.Add.Width := 150;
  Cells.Columns[0].EditorKind := ekText;
  Cells.Options := Cells.Options - [goReadOnly];
  Cells.RowCount := 3;
  Form.Show;
  Cells.SetFocus;
  Cells.Col := 0;
  Cells.Row := 0;
  Cells.EditorMode := True;
  Pump;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  Say('x');
  Press(VK_RETURN);
  Chk.AreEqual('x', Cells.Cells[0, 0]);
  Chk.AreEqual(1, Cells.Row, 'the next cell');
  Chk.IsFalse(Ok.Focused, 'not out of the grid as well');
  Chk.IsTrue(Pos('press 13', FLog) = 0, FLog);
end;

procedure TKeyPreviewTests.Grid_FirstLetterOnce;
begin
  var Cells := TGrid.Create(Form);
  Cells.Parent := Form;
  Cells.SetBounds(0, 0, 400, 200);
  Cells.Columns.Add.Width := 150;
  Cells.Columns[0].EditorKind := ekText;
  Cells.Options := Cells.Options - [goReadOnly];
  Cells.RowCount := 3;
  Form.Show;
  Cells.SetFocus;
  Cells.Col := 0;
  Cells.Row := 0;
  Watch(Form);
  Say('x');
  Say('y');
  Press(VK_RETURN);
  Chk.AreEqual('xy', Cells.Cells[0, 0]);
  Chk.AreEqual(1, (Length(FLog) - Length(FLog.Replace('press 120', ''))) div 9, 'x: ' + FLog);
  Chk.AreEqual(1, (Length(FLog) - Length(FLog.Replace('press 121', ''))) div 9, 'y: ' + FLog);
end;

procedure TKeyPreviewTests.Combo_EscClosesTheListOnly;
begin
  var Choices := TComboBox.Create(Form);
  Place(Choices, 0);
  Choices.Items.Add('one');
  Choices.Items.Add('two');
  Form.Show;
  Choices.SetFocus;
  Watch(Form);
  Drive('{F4}{ESC}');
  Chk.IsFalse(Choices.DroppedDown, 'closed');
  Chk.AreEqual(0, Cancels, 'not the form');
  Chk.IsTrue(Pos('press 27', FLog) = 0, 'nor a FormKeyPress that closes it: ' + FLog);
end;

procedure TKeyPreviewTests.Combo_EnterChoosesFirst;
begin
  NoButtons;
  var Choices := TComboBox.Create(Form);
  Place(Choices, 0);
  Choices.Items.Add('one');
  Choices.Items.Add('two');
  Choices.ItemIndex := 0;
  var Two := Edit(1);
  Edit(2);
  Form.Show;
  Choices.SetFocus;
  Watch(Form);
  FMoving := movSelectNext;
  FTaken := [13];
  for var Key in [VK_F4, VK_DOWN, VK_RETURN] do
    PostMessage(Form.Handle, WM_KEYDOWN, Key, ONCE);
  Pump;
  Chk.IsFalse(Choices.DroppedDown);
  Chk.AreEqual(1, Choices.ItemIndex, 'the list first');
  Chk.IsTrue(Two.Focused, 'then on, one field, as in Delphi: ' + FLog);
end;

{ not being edited: OnKeyPress of the form comes before the grid does anything }
procedure TKeyPreviewTests.Grid_LeftByTheForm;
begin
  NoButtons;
  var Cells := TGrid.Create(Form);
  Cells.Parent := Form;
  Cells.SetBounds(0, 0, 400, 200);
  Cells.Columns.Add.Width := 150;
  Cells.Options := Cells.Options - [goReadOnly];
  Cells.RowCount := 3;
  Form.Show;
  Cells.SetFocus;
  Cells.Col := 0;
  Cells.Row := 0;
  Watch(Form);
  Cells.OnKeyDown := KeyDowns;
  FMoving := movSelectNext;
  FTaken := [13];
  Press(VK_RETURN);
  Chk.IsFalse(Cells.Focused);
  Chk.AreEqual(0, Cells.Row, 'and the grid did nothing');
  Cells.SetFocus;
  FLog := '';
  FMoving := movNot;
  FTaken := [];
  Press(VK_RETURN);
  Chk.IsTrue(Pos('form down 13 form press 13 field down 13 ', FLog) = 1, 'left to the grid: ' + FLog);
  Chk.AreEqual(1, Length(FLog.Split(['form press 13'])) - 1, 'told once');
end;

procedure TKeyPreviewTests.Korean_CharacterOnce;
begin
  var One := Edit(0);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  { a letter that goes into the composition is VK_PROCESSKEY; a finished one the control was not told of itself }
  Post(WM_KEYDOWN, VK_PROCESSKEY, ONCE);
  Post(WM_IME_CHAR, $AC00, ONCE);
  Chk.AreEqual('form down 229 form press 44032 ', FLog);
  Chk.AreEqual(#$AC00, One.Text);
end;

procedure TKeyPreviewTests.Surrogates_BothHalves;
begin
  var One := Edit(0);
  Form.Show;
  One.SetFocus;
  Watch(Form);
  Post(WM_CHAR, $D83D, ONCE);
  Post(WM_CHAR, $DE00, ONCE);
  Chk.AreEqual('form press 55357 form press 56832 ', FLog);
  Chk.AreEqual(#$D83D#$DE00, One.Text);
end;

procedure TKeyPreviewTests.Message_NextAndBack;
begin
  var One := Edit(0);
  var Two := Edit(1);
  var Three := Edit(2);
  Form.Show;
  One.SetFocus;
  Form.Perform(WM_NEXTDLGCTL, 0, 0);
  Chk.IsTrue(Two.Focused, 'next');
  Form.Perform(WM_NEXTDLGCTL, 1, 0);
  Chk.IsTrue(One.Focused, 'back');
  Form.Perform(WM_NEXTDLGCTL, WPARAM(Three.Handle), 1);
  Chk.IsTrue(Three.Focused, 'the one named');
end;

initialization
  RegisterTest(TKeyPreviewTests);

end.
