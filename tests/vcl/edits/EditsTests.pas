/// <summary>The messages of Win32's edit control, sent to one and to ours; and the members the VCL's edits have.</summary>
unit EditsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.IOUtils,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  TestPictures,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Samples.Spin;
{$ENDREGION}

type
  TEditsTests = class(TTestCase)
  private
    FHost: TForm;
    FEdit: TEdit;
    FMemo: TMemo;
    FNative: HWND;
    FOurs: HWND;
    FIsMemo: Boolean;
    FChanges: Integer;
    procedure Changed(ASender: TObject);
    procedure MakeNative(AStyle: Cardinal);
    function State(AWindow: HWND): string;
    procedure Same(const AName: string; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; AWithAnswer: Boolean = True);
    procedure SameLine(ALine: Integer);
    procedure CommonMessages(const AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TextHintWhenFocused_ShowsWhileEmpty;
    procedure Edit_AnswersAsWin32;
    procedure Memo_AnswersAsWin32;
    procedure Memo_WrappedRowsAreLines;
    procedure Places_GoThereAndBack;
    procedure SelText_ReplacesTheSelection;
    procedure Methods_DoWhatTheMessagesDo;
    procedure ReadOnly_StopsThePersonOnly;
    procedure Password_IsReadByItsOwnThread;
    procedure Combo_TakesAnItemsName;
    procedure Memo_TextComesBackAsGiven;
    procedure Memo_ReplacingIsOneUndo;
    procedure Memo_EnterIsForTheDialog;
    procedure Text_SetByCodeIsAChange;
    procedure Combo_TextSetByCodeIsNoChange;
    procedure Spin_ValueIsOneChange;
    procedure AutoSelect_IsForTheKeyboard;
    procedure DoubleClick_SelectsTheWord;
    procedure OwnColors_AreDrawn;
  end;

implementation

procedure TEditsTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 300);
  FEdit := TEdit.Create(FHost);
  FEdit.Parent := FHost;
  FEdit.SetBounds(10, 10, 200, 26);
  FEdit.OnChange := Changed;
  FMemo := TMemo.Create(FHost);
  FMemo.Parent := FHost;
  FMemo.SetBounds(10, 50, 200, 60);
  FMemo.OnChange := Changed;
  FChanges := 0;
end;

procedure TEditsTests.TearDown;
begin
  if FNative <> 0 then
    DestroyWindow(FNative);
  FNative := 0;
  FreeAndNil(FHost);
end;

procedure TEditsTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure TEditsTests.MakeNative(AStyle: Cardinal);
begin
  FNative := CreateWindowExW(0, 'EDIT', nil, WS_POPUP or AStyle, 0, 0, 200, 60, 0, 0, HInstance, nil);
  FIsMemo := AStyle and ES_MULTILINE <> 0;
  FOurs := if FIsMemo then FMemo.Handle else FEdit.Handle;
end;

{ ours by its properties, so that the messages are not checked by themselves }
function TEditsTests.State(AWindow: HWND): string;
begin
  var Text := '';
  var First := 0;
  var Last := 0;
  if AWindow = FNative then
  begin
    var Buffer: array[0..511] of Char;
    GetWindowText(FNative, Buffer, Length(Buffer));
    Text := string(PChar(@Buffer[0]));
    SendMessage(FNative, EM_GETSEL, WPARAM(@First), LPARAM(@Last));
    Dec(Last, First);
  end
  else
  if FIsMemo then
  begin
    Text := FMemo.Text;
    First := FMemo.SelStart;
    Last := FMemo.SelLength;
  end
  else
  begin
    Text := FEdit.Text;
    First := FEdit.SelStart;
    Last := FEdit.SelLength;
  end;
  Result := Format('[%s] %d+%d', [Text, First, Last]);
end;

procedure TEditsTests.Same(const AName: string; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; AWithAnswer: Boolean);

  function Send(AWindow: HWND): string;
  begin
    var Answer := Integer(SendMessage(AWindow, AMsg, AWParam, ALParam));
    Result := State(AWindow);
    if AWithAnswer then
      Result := IntToStr(Answer) + ' ' + Result;
  end;

begin
  var Expected := Send(FNative);
  Chk.AreEqual(Expected, Send(FOurs), AName);
end;

procedure TEditsTests.SameLine(ALine: Integer);

  function Line(AWindow: HWND): string;
  begin
    var Buffer: array[0..63] of Char;
    PWord(@Buffer)^ := Length(Buffer);
    var Count := SendMessage(AWindow, EM_GETLINE, ALine, LPARAM(@Buffer));
    SetString(Result, PChar(@Buffer[0]), Count);
  end;

begin
  var Expected := Line(FNative);
  Chk.AreEqual(Expected, Line(FOurs), 'EM_GETLINE ' + IntToStr(ALine));
end;

procedure TEditsTests.CommonMessages(const AText: string);
begin
  Same('WM_SETTEXT', WM_SETTEXT, 0, LPARAM(PChar(AText)), False);
  Same('WM_GETTEXTLENGTH', WM_GETTEXTLENGTH, 0, 0);
  Same('EM_SETSEL 2,5', EM_SETSEL, 2, 5, False);
  Same('EM_GETSEL', EM_GETSEL, 0, 0);
  Same('EM_REPLACESEL', EM_REPLACESEL, 1, LPARAM(PChar('XY')), False);
  Same('EM_GETMODIFY', EM_GETMODIFY, 0, 0);
  Same('EM_CANUNDO', EM_CANUNDO, 0, 0);
  Same('EM_UNDO', EM_UNDO, 0, 0);
  Same('EM_EMPTYUNDOBUFFER', EM_EMPTYUNDOBUFFER, 0, 0, False);
  Same('EM_CANUNDO, emptied', EM_CANUNDO, 0, 0);
  Same('EM_SETMODIFY', EM_SETMODIFY, 0, 0, False);
  Same('EM_GETMODIFY, reset', EM_GETMODIFY, 0, 0);
  Same('EM_SETSEL, all', EM_SETSEL, 0, -1, False);
  Same('EM_SETSEL, none', EM_SETSEL, WPARAM(-1), 0, False);
  Same('EM_SETSEL, the end first', EM_SETSEL, 5, 2, False);
  Same('EM_SETSEL 1,3', EM_SETSEL, 1, 3, False);
  Same('WM_CLEAR', WM_CLEAR, 0, 0, False);
  Same('WM_UNDO', WM_UNDO, 0, 0, False);
  Same('WM_CHAR', WM_CHAR, Ord('q'), 1, False);
  Same('WM_CHAR, backspace', WM_CHAR, 8, 1, False);
  Same('End', WM_KEYDOWN, VK_END, 1, False);
  Same('Left', WM_KEYDOWN, VK_LEFT, 1, False);
  Same('Delete', WM_KEYDOWN, VK_DELETE, 1, False);
  Same('Home', WM_KEYDOWN, VK_HOME, 1, False);
  Same('EM_LIMITTEXT', EM_LIMITTEXT, 50, 0, False);
  Same('EM_GETLIMITTEXT', EM_GETLIMITTEXT, 0, 0);
  Same('EM_GETLINECOUNT', EM_GETLINECOUNT, 0, 0);
  Same('EM_LINELENGTH', EM_LINELENGTH, 0, 0);
  SameLine(0);
  Same('EM_SETMARGINS', EM_SETMARGINS, 3, MakeLong(7, 9), False);
  Same('EM_GETMARGINS', EM_GETMARGINS, 0, 0);
  Same('EM_POSFROMCHAR, past the text', EM_POSFROMCHAR, 400, 0);
end;

procedure TEditsTests.Edit_AnswersAsWin32;
begin
  MakeNative(ES_AUTOHSCROLL);
  CommonMessages('Hello world');
  Same('EM_SETPASSWORDCHAR', EM_SETPASSWORDCHAR, Ord('*'), 0, False);
  Same('EM_GETPASSWORDCHAR', EM_GETPASSWORDCHAR, 0, 0);
  Same('EM_SETPASSWORDCHAR 0', EM_SETPASSWORDCHAR, 0, 0, False);
  Same('EM_SETREADONLY', EM_SETREADONLY, 1, 0);
  Same('WM_CHAR, read-only', WM_CHAR, Ord('q'), 1, False);
  Same('EM_REPLACESEL, read-only', EM_REPLACESEL, 1, LPARAM(PChar('Z')), False);
end;

procedure TEditsTests.Memo_AnswersAsWin32;
begin
  FMemo.WordWrap := False;
  MakeNative(ES_AUTOHSCROLL or ES_MULTILINE or ES_AUTOVSCROLL);
  CommonMessages('Hello'#13#10'world of text'#13#10'three'#13#10'four'#13#10'five'#13#10'six');
  for var I := -1 to 7 do
    Same('EM_LINEINDEX ' + IntToStr(I), EM_LINEINDEX, WPARAM(I), 0);
  for var I := 0 to 12 do
    Same('EM_LINEFROMCHAR ' + IntToStr(I), EM_LINEFROMCHAR, I, 0);
  SameLine(1);
  Same('EM_LINELENGTH 9', EM_LINELENGTH, 9, 0);
  Same('Down', WM_KEYDOWN, VK_DOWN, 1, False);
  Same('EM_LINESCROLL', EM_LINESCROLL, 0, 1);
  Same('EM_GETFIRSTVISIBLELINE', EM_GETFIRSTVISIBLELINE, 0, 0);
  Same('EM_SETREADONLY', EM_SETREADONLY, 1, 0);
  Same('WM_CHAR, read-only', WM_CHAR, Ord('q'), 1, False);
  Same('EM_REPLACESEL, read-only', EM_REPLACESEL, 1, LPARAM(PChar('Z')), False);
end;

{ the widths are ours, so the rows are checked against each other }
procedure TEditsTests.Memo_WrappedRowsAreLines;
begin
  FMemo.WordWrap := True;
  FMemo.Text := StringOfChar('a', 30) + ' ' + StringOfChar('b', 30) + ' ' + StringOfChar('c', 30);
  var Count := SendMessage(FMemo.Handle, EM_GETLINECOUNT, 0, 0);
  Chk.IsTrue(Count > 1, 'the line is wrapped');
  Chk.AreEqual(1, FMemo.Lines.Count, 'and is one of Lines');
  var Total := 0;
  for var I := 0 to Count - 1 do
  begin
    var Start := SendMessage(FMemo.Handle, EM_LINEINDEX, I, 0);
    Chk.AreEqual(I, Integer(SendMessage(FMemo.Handle, EM_LINEFROMCHAR, Start, 0)), 'the row its start is in');
    Inc(Total, SendMessage(FMemo.Handle, EM_LINELENGTH, Start, 0));
  end;
  Chk.IsTrue((Total <= 92) and (Total >= 90), 'the rows are the whole line: ' + IntToStr(Total));
end;

procedure TEditsTests.Places_GoThereAndBack;
begin
  FMemo.WordWrap := False;
  FEdit.Text := 'Hello world';
  FMemo.Text := 'Hello'#13#10'world';
  for var Control in TArray<TCustomControl>.Create(FEdit, FMemo) do
    for var Offset in TArray<Integer>.Create(0, 3, 8) do
    begin
      var Place := SendMessage(Control.Handle, EM_POSFROMCHAR, Offset, 0);
      Chk.IsTrue(Place > 0, Control.ClassName + ': a place');
      { a little into its row }
      Place := MakeLong(LoWord(Place), HiWord(Place) + 4);
      Chk.AreEqual(Offset, Integer(LoWord(SendMessage(Control.Handle, EM_CHARFROMPOS, 0, Place))), Control.ClassName);
    end;
end;

procedure TEditsTests.SelText_ReplacesTheSelection;
begin
  FEdit.Text := 'one two three';
  FEdit.SelStart := 4;
  FEdit.SelLength := 3;
  FChanges := 0;
  FEdit.SelText := '2';
  Chk.AreEqual('one 2 three', FEdit.Text);
  Chk.AreEqual(5, FEdit.SelStart, 'the caret is after it');
  Chk.AreEqual(1, FChanges, 'one OnChange');
  FEdit.SelectAll;
  FEdit.ClearSelection;
  Chk.AreEqual('', FEdit.Text, 'ClearSelection takes the text out, as in the VCL');
  FEdit.Undo;
  Chk.AreEqual('one 2 three', FEdit.SelText, 'Undo selects it again');
  var Buffer: array[0..3] of Char;
  Chk.AreEqual(3, FEdit.GetSelTextBuf(Buffer, Length(Buffer)));
  Chk.AreEqual('one', string(PChar(@Buffer[0])));
end;

{ nothing here asks for a Handle }
procedure TEditsTests.Methods_DoWhatTheMessagesDo;
begin
  FEdit.Text := 'one two three';
  FEdit.SelectRange(4, 7);
  Chk.AreEqual('two', FEdit.SelText);
  FEdit.ReplaceSelection('2');
  Chk.AreEqual('one 2 three', FEdit.Text);
  Chk.AreEqual(3, FEdit.PointToOffset(FEdit.OffsetToPoint(3)));
  Chk.AreEqual(0, FEdit.FirstVisible);
  Chk.IsTrue(FEdit.TextArea.Width > 0);

  FMemo.WordWrap := False;
  FMemo.Text := 'one'#13#10'two'#13#10'three'#13#10'four'#13#10'five'#13#10'six'#13#10'seven'#13#10'eight';
  Chk.AreEqual(8, FMemo.RowCount);
  Chk.AreEqual(5, FMemo.RowStart(1));
  Chk.AreEqual(5, FMemo.RowLength(2));
  Chk.AreEqual('three', FMemo.RowText(2));
  Chk.AreEqual('', FMemo.RowText(8), 'past the last');
  FMemo.SelectRange(FMemo.RowStart(2), FMemo.RowStart(2) + FMemo.RowLength(2));
  Chk.AreEqual('three', FMemo.SelText, 'a whole row');
  Chk.AreEqual(2, FMemo.RowOfOffset(FMemo.SelStart));
  FMemo.ReplaceSelection('3');
  Chk.AreEqual('3', FMemo.RowText(2));
  Chk.AreEqual(6, FMemo.PointToOffset(FMemo.OffsetToPoint(6) + Point(0, 4)));
  FMemo.ScrollRows(0, 3);
  Chk.AreEqual(3, FMemo.FirstVisible);
  FMemo.SelectRange(0, 0);
  FMemo.ScrollCaretIntoView;
  Chk.AreEqual(0, FMemo.FirstVisible);
end;

procedure TEditsTests.ReadOnly_StopsThePersonOnly;
begin
  FEdit.Text := 'abc';
  FEdit.ReadOnly := True;
  FEdit.Perform(WM_CHAR, Ord('q'), 0);
  FEdit.SelectAll;
  FEdit.Perform(WM_CUT, 0, 0);
  Chk.AreEqual('abc', FEdit.Text);
  FEdit.SelText := 'new';
  Chk.AreEqual('new', FEdit.Text);
  Chk.IsTrue(FEdit.ReadOnly);
  FMemo.ReadOnly := True;
  FMemo.SelText := 'new';
  Chk.AreEqual('new', FMemo.Text);
end;

procedure TEditsTests.Password_IsReadByItsOwnThread;
begin
  var Password := TPasswordEdit.Create(FHost);
  Password.Parent := FHost;
  Password.Perform(WM_SETTEXT, 0, LPARAM(PChar('secret')));
  Chk.AreEqual('secret', Password.Text);
  Password.Perform(EM_SETSEL, 0, 1);
  Password.Perform(EM_REPLACESEL, 1, LPARAM(PChar('S')));
  Chk.AreEqual('Secret', Password.Text);
  var Buffer: array[0..15] of Char;
  Password.Perform(WM_GETTEXT, Length(Buffer), LPARAM(@Buffer));
  Chk.AreEqual('Secret', string(PChar(@Buffer[0])));

  { from another thread: the dots }
  var Window := Password.Handle;
  var Seen := '';
  var Reader := TThread.CreateAnonymousThread(
    procedure
    begin
      var Text: array[0..15] of Char;
      SendMessage(Window, WM_GETTEXT, Length(Text), LPARAM(@Text));
      Seen := string(PChar(@Text[0]));
    end);
  Reader.FreeOnTerminate := False;
  Reader.Start;
  try
    while not Reader.Finished do
    begin
      Application.ProcessMessages;
      Sleep(1);
    end;
  finally
    Reader.Free;
  end;
  Chk.AreEqual(6, Length(Seen));
  Chk.AreEqual(0, Pos('S', Seen), 'the password is not in it');
end;

procedure TEditsTests.Combo_TakesAnItemsName;
begin
  var Combo := TComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Items.Add('Apple');
  Combo.Items.Add('Pear');
  Combo.OnChange := Changed;
  Combo.Perform(WM_SETTEXT, 0, LPARAM(PChar('pear')));
  Chk.AreEqual(1, Combo.ItemIndex);
  Chk.AreEqual(1, FChanges);
  Combo.Perform(WM_SETTEXT, 0, LPARAM(PChar('Banana')));
  Chk.AreEqual('Pear', Combo.Text, 'only what is in the list');
  Combo.Perform(EM_REPLACESEL, 1, LPARAM(PChar('x')));
  Chk.AreEqual('Pear', Combo.Text);
end;

procedure TEditsTests.Memo_TextComesBackAsGiven;
begin
  for var Text in TArray<string>.Create('one', 'one'#13#10'two', 'one'#13#10, #13#10, 'one'#13#10#13#10, '') do
  begin
    FMemo.Text := Text;
    Chk.AreEqual(Text, FMemo.Text);
  end;
end;

procedure TEditsTests.Memo_ReplacingIsOneUndo;
begin
  FMemo.Text := 'one two';
  FMemo.SelStart := 0;
  FMemo.SelLength := 3;
  FMemo.Perform(WM_CHAR, Ord('1'), 0);
  Chk.AreEqual('1 two', FMemo.Text);
  FMemo.Undo;
  Chk.AreEqual('one two', FMemo.Text);
  Chk.AreEqual('one', FMemo.SelText);
  Chk.IsFalse(FMemo.CanUndo);
  FMemo.Redo;
  Chk.AreEqual('1 two', FMemo.Text);
end;

procedure TEditsTests.Memo_EnterIsForTheDialog;
begin
  FMemo.Text := 'ab';
  FMemo.SelStart := 1;
  FMemo.WantReturns := False;
  FMemo.Perform(WM_KEYDOWN, VK_RETURN, 0);
  Chk.AreEqual('ab', FMemo.Text);
  FMemo.WantReturns := True;
  FMemo.Perform(WM_KEYDOWN, VK_RETURN, 0);
  Chk.AreEqual('a'#13#10'b', FMemo.Text);
  FMemo.CharCase := ecUpperCase;
  FMemo.Perform(WM_CHAR, Ord('x'), 0);
  Chk.AreEqual('a'#13#10'Xb', FMemo.Text);
end;

procedure TEditsTests.Text_SetByCodeIsAChange;
begin
  FEdit.Text := 'one';
  Chk.AreEqual(1, FChanges);
  Chk.IsFalse(FEdit.Modified);
  FEdit.Text := 'one';
  Chk.AreEqual(1, FChanges);
  FEdit.Perform(WM_SETTEXT, 0, LPARAM(PChar('two')));
  Chk.AreEqual(2, FChanges);

  { the dots on the screen are not a change of their own }
  var Password := TPasswordEdit.Create(FHost);
  Password.Parent := FHost;
  Password.OnChange := Changed;
  FChanges := 0;
  Password.Text := 'secret';
  Chk.AreEqual(1, FChanges);
  Password.Text := 'secret';
  Chk.AreEqual(1, FChanges);
  Password.Perform(WM_SETTEXT, 0, LPARAM(PChar('other')));
  Chk.AreEqual(2, FChanges);
  Chk.AreEqual('other', Password.Text);
end;

procedure TEditsTests.Combo_TextSetByCodeIsNoChange;
begin
  var Combo := TComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.Style := cbsDropDown;
  Combo.Items.Add('one');
  Combo.OnChange := Changed;
  Combo.Text := 'two';
  Combo.ItemIndex := 0;
  Chk.AreEqual('one', Combo.Text);
  Chk.AreEqual(0, FChanges);
end;

procedure TEditsTests.Spin_ValueIsOneChange;
begin
  var Spin := TSpinEdit.Create(FHost);
  Spin.Parent := FHost;
  Spin.OnChange := Changed;
  Spin.Value := 5;
  Chk.AreEqual('5', Spin.Text);
  Chk.AreEqual(1, FChanges);
end;

procedure TEditsTests.AutoSelect_IsForTheKeyboard;
begin
  FHost.Show;
  FEdit.Text := 'one two';
  FMemo.SetFocus;
  Chk.IsTrue(FEdit.AutoSelect);
  FEdit.SetFocus;
  Chk.AreEqual('one two', FEdit.SelText);

  { what the program does after it stands }
  FMemo.SetFocus;
  FEdit.SetFocus;
  FEdit.SelStart := 3;
  Application.ProcessMessages;
  Chk.AreEqual(0, FEdit.SelLength);
  Chk.AreEqual(3, FEdit.SelStart);

  { a click puts the caret where it is }
  FMemo.SetFocus;
  var At := FEdit.ClientToScreen(Point(12, 12));
  Winapi.Windows.ScreenToClient(FHost.Handle, At);
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(At.X, At.Y));
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, MakeLParam(At.X, At.Y));
  Application.ProcessMessages;
  Chk.IsTrue(FEdit.Focused);
  Chk.AreEqual(0, FEdit.SelLength);

  FMemo.SetFocus;
  FEdit.AutoSelect := False;
  FEdit.SetFocus;
  Chk.AreEqual(0, FEdit.SelLength);
end;

procedure TEditsTests.DoubleClick_SelectsTheWord;
begin
  FHost.Show;
  FEdit.Text := 'one two';
  var At := FEdit.ClientToScreen(Point(12, 12));
  Winapi.Windows.ScreenToClient(FHost.Handle, At);
  var Place := MakeLParam(At.X, At.Y);
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
  SendMessage(FHost.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, Place);
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
  Chk.AreEqual('one', FEdit.SelText);

  { a password does not show where its words end }
  FEdit.PasswordChar := '*';
  FEdit.SelLength := 0;
  SendMessage(FHost.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, Place);
  Chk.AreEqual(7, FEdit.SelLength);
end;

procedure TEditsTests.OwnColors_AreDrawn;
begin
  FHost.SetBounds(-20000, 0, 500, 300);
  FEdit.Text := 'WWWWWW';
  FEdit.Color := clYellow;
  FEdit.Font.Color := clRed;
  var Combo := TComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.SetBounds(10, 130, 200, 26);
  Combo.Style := cbsDropDown;
  Combo.Text := 'WWWWWW';
  Combo.Color := clYellow;
  Combo.Font.Color := clRed;
  var Choice := TComboBox.Create(FHost);
  Choice.Parent := FHost;
  Choice.SetBounds(10, 170, 200, 26);
  Choice.Items.Add('WWWWWW');
  Choice.ItemIndex := 0;
  Choice.Color := clYellow;
  Choice.Font.Color := clRed;
  { nothing said, or Delphi's defaults: the theme's }
  var Plain := TEdit.Create(FHost);
  Plain.Parent := FHost;
  Plain.SetBounds(10, 210, 200, 26);
  Plain.Text := 'WWWWWW';
  Plain.Color := clWindow;
  FHost.Show;
  FMemo.SetFocus;
  Application.ProcessMessages;

  var Picture := PictureFile('colors.bmp');
  var Shot := TBitmap.Create;
  try
    FHost.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);
    var Factor := Shot.Width / FHost.ClientWidth;
    { how many pixels of the text's part of a box are AColor }
    var Count := function(ATop: Integer; AColor: TColor): Integer
      begin
        Result := 0;
        for var Y := Round((ATop + 5) * Factor) to Round((ATop + 21) * Factor) do
          for var X := Round(14 * Factor) to Round(100 * Factor) do
            if Shot.Canvas.Pixels[X, Y] = AColor then
              Inc(Result);
      end;
    for var Top in [10, 130, 170] do
    begin
      Chk.IsTrue(Count(Top, clYellow) > 200, Format('the box at %d: its background', [Top]));
      Chk.IsTrue(Count(Top, clRed) > 10, Format('the box at %d: its text', [Top]));
    end;
    Chk.AreEqual(0, Count(210, clYellow) + Count(210, clRed));
  finally
    Shot.Free;
    TFile.Delete(Picture);
  end;
end;

procedure TEditsTests.TextHintWhenFocused_ShowsWhileEmpty;
begin
  var Search := TEdit.Create(FHost);
  Search.Parent := FHost;
  Search.SetBounds(10, 250, 200, 26);
  Search.SearchIcon := True;
  Search.TextHint := 'WWWWWWWWWW';
  Chk.IsFalse(Search.TextHintWhenFocused, 'the default is Delphi''s');
  FHost.Show;
  Search.SetFocus;
  Application.ProcessMessages;
  Chk.IsTrue(Search.Focused);
  var Picture := PictureFile('hint.bmp');
  { how many pixels right of the caret's place are not the box's background }
  var Drawn := function: Integer
    begin
      Application.ProcessMessages;
      FHost.SaveScreenshot(Picture);
      var Shot := autofree TBitmap.Create;
      Shot.LoadFromFile(Picture);
      var Factor := Shot.Width / FHost.ClientWidth;
      var Background := Shot.Canvas.Pixels[Round(150 * Factor), Round(263 * Factor)];
      Result := 0;
      for var Y := Round(256 * Factor) to Round(270 * Factor) do
        for var X := Round(50 * Factor) to Round(110 * Factor) do
          if Shot.Canvas.Pixels[X, Y] <> Background then
            Inc(Result);
    end;
  try
    Chk.AreEqual(0, Drawn(), 'focused: no hint');
    Search.TextHintWhenFocused := True;
    Chk.IsTrue(Drawn() > 50, 'focused and empty: the hint');
    Search.Text := 'i';
    Chk.AreEqual(0, Drawn(), 'a text: no hint');
    Search.Text := '';
    Chk.IsTrue(Drawn() > 50, 'empty again');
  finally
    TFile.Delete(Picture);
  end;
end;

initialization
  RegisterTest(TEditsTests);
end.
