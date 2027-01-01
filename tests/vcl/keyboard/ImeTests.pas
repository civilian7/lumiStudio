{ Input methods: the messages a Korean, a Japanese and a Chinese one send, with their strings in the window's own input
  context, to every control that takes text. }
unit ImeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.Mask,
  Vcl.Grid,
  Vcl.TextEditor,
  Vcl.Ime,
  Vcl.SheetGrid,
  Vcl.DBGrids,
  Vcl.VerticalGrid,
  Data.Sheet.Book,
  Vcl.DataControls,
  Data.DB,
  Vcl.MemTable,
  Vcl.Forms;
{$ENDREGION}

type
  { one kind of control that takes text }
  TTyped = record
    Name: string;
    Control: TWinControl;
    Read: TFunc<string>;
    Write: TProc<string>;
    SelectAll: TProc;
    CaretTo: TProc<Integer>;
    Undo: TProc;
    Lock: TProc<Boolean>;
  end;

  TImeTests = class(TKeyTestCase)
  private
    FPressed: string;
    FTakes: string;
    procedure KeyPresses(Sender: TObject; var Key: Char);
    { the strings as the input method leaves them, ACursor and ATarget (from, length) in the composition }
    procedure Keep(const AComposition, ADone: string; ACursor: Integer = -1; ATargetAt: Integer = 0; ATargetLength: Integer = 0);
    procedure Send(AMessage: Cardinal; AData: LPARAM = 0);
    procedure Starts;
    procedure Viet(const AKeys: string);
    procedure Composes(const AText: string; ACursor: Integer = -1; ATargetAt: Integer = 0; ATargetLength: Integer = 0);
    procedure Done(const AText: string; const ANext: string = '');
    procedure Ends;
    function  Each: TArray<TTyped>;
    procedure OpenMode(out AIsOpen: Boolean; out AConversion: DWORD);
    procedure Listen(AControl: TWinControl);
    { a grid of 3 rows, its columns of these kinds, with the focus in its first cell }
    function  MakeGrid(const AKinds: array of TEditorKind): TGrid;
    procedure RefuseAll(Sender: TObject; var Key: Char);
    function  HasContext: Boolean;
    procedure SetMode(AIsOpen: Boolean; AConversion: DWORD);
  published
    procedure Korean_WordAndNext;
    procedure Korean_EndBeforeResult;
    procedure Korean_BetweenCharacters;
    procedure Korean_ReplacesTheSelection;
    procedure Korean_ReadOnlyKeepsItsText;
    procedure Korean_LeavingKeepsTheLastSyllable;
    procedure Chinese_ResultOfTwoUnits;
    procedure Japanese_CancelledLeavesNothing;
    procedure Result_IsAskedOfOnKeyPress;
    procedure Result_TakenByOnKeyPress;
    procedure Result_FormSeesItFirst;
    procedure Password_HasNoInputMethod;
    procedure Japanese_CandidatesAtTheTarget;
    procedure Mode_KoreanAndEnglish;
    procedure Reconvert_GivesTheLine;
    procedure Grid_FirstSyllableOpensTheCell;
    procedure Sheet_FirstSyllableOpensTheCell;
    procedure NumberField_TakesNoKorean;
    procedure Editor_AllCarets;
    procedure Grid_ArrowsAndTabKeepTheSyllable;
    procedure Grid_MemoCellOpensByTyping;
    procedure Grid_DateCellOpensByTyping;
    procedure Grid_PlainCellsHaveNoInputMethod;
    procedure Grid_KeysOfTheInputMethodAreItsOwn;
    procedure Grid_EscapeKeepsTheCell;
    procedure Grid_RefusedLettersKeepTheCell;
    procedure Grid_WideSpaceChecksTheRow;
    procedure Grid_ChineseWord;
    procedure Grid_ProgramEndsTheEdit;
    procedure DBGrid_TextAndNumber;
    procedure Vertical_EndKeepsTheSyllable;
    procedure Vietnamese_Edits;
    procedure Vietnamese_Selection;
    procedure Vietnamese_PickCombo;
    procedure Vietnamese_GridSearch;
    procedure Vietnamese_ListView;
    procedure Vietnamese_ListBox;
    procedure Vietnamese_CompoundMarks;
    procedure Vietnamese_EmptyCharacter;
    procedure Vietnamese_ToneAfterTheWord;
    procedure Backspace_TakesWholeCharacters;
  end;

implementation

uses
  Win32.UI.Input.Ime;

procedure TImeTests.KeyPresses(Sender: TObject; var Key: Char);
begin
  FPressed := FPressed + (if Sender is TCustomForm then 'F' else '') + Key;
  if Pos(Key, FTakes) > 0 then
    Key := #0;
end;

procedure TImeTests.Keep(const AComposition, ADone: string; ACursor, ATargetAt, ATargetLength: Integer);
const
  ROOM = 400;
begin
  var Context := ImmGetContext(Form.Handle);
  Chk.IsTrue(Context <> 0, 'the window has an input context');
  var Input := ImmLockIMC(Context);
  var All := SizeOf(COMPOSITIONSTRING) + 3 * ROOM;
  Input^.hCompStr := ImmReSizeIMCC(Input^.hCompStr, All);
  var Kept: PByte := ImmLockIMCC(Input^.hCompStr);
  FillChar(Kept^, All, 0);
  var Head: COMPOSITIONSTRING := Default(COMPOSITIONSTRING);
  Head.dwSize := All;
  Head.dwCompStrLen := Length(AComposition);
  Head.dwCompStrOffset := SizeOf(Head);
  Head.dwCursorPos := if ACursor < 0 then Length(AComposition) else ACursor;
  Head.dwResultStrLen := Length(ADone);
  Head.dwResultStrOffset := SizeOf(Head) + ROOM;
  Head.dwCompAttrLen := Length(AComposition);
  Head.dwCompAttrOffset := SizeOf(Head) + 2 * ROOM;
  Move(Head, Kept^, SizeOf(Head));
  if AComposition <> '' then
    Move(AComposition[1], (Kept + Head.dwCompStrOffset)^, Length(AComposition) * 2);
  if ADone <> '' then
    Move(ADone[1], (Kept + Head.dwResultStrOffset)^, Length(ADone) * 2);
  for var I := 0 to Length(AComposition) - 1 do
    (Kept + Head.dwCompAttrOffset + I)^ :=
      if (I >= ATargetAt) and (I < ATargetAt + ATargetLength) then ATTR_TARGET_CONVERTED else ATTR_INPUT;
  ImmUnlockIMCC(Input^.hCompStr);
  ImmUnlockIMC(Context);
  ImmReleaseContext(Form.Handle, Context);
end;

procedure TImeTests.Send(AMessage: Cardinal; AData: LPARAM);
begin
  SendMessage(Form.Handle, AMessage, 0, AData);
end;

procedure TImeTests.Starts;
begin
  Keep('', '');
  Send(WM_IME_STARTCOMPOSITION);
end;

procedure TImeTests.Composes(const AText: string; ACursor, ATargetAt, ATargetLength: Integer);
begin
  Keep(AText, '', ACursor, ATargetAt, ATargetLength);
  Send(WM_IME_COMPOSITION, GCS_COMPSTR or GCS_COMPATTR or GCS_CURSORPOS);
end;

{ a finished text, and in the same message the start of the next as the Korean input method sends them }
procedure TImeTests.Done(const AText, ANext: string);
begin
  Keep(ANext, AText);
  Send(WM_IME_COMPOSITION, GCS_RESULTSTR or (if ANext = '' then 0 else GCS_COMPSTR));
  Pump;
end;

procedure TImeTests.Ends;
begin
  Keep('', '');
  Send(WM_IME_ENDCOMPOSITION);
  Pump;
end;

function TImeTests.Each: TArray<TTyped>;
begin
  Result := nil;
  var One: TTyped;
  var Edit := TEdit.Create(Form);
  var Combo := TComboBox.Create(Form);
  Combo.Style := cbsDropDown;
  var Mask := TMaskEdit.Create(Form);
  var Row := 0;
  for var Field: TCustomEdit in TArray<TCustomEdit>([Edit, Combo, Mask]) do
  begin
    var Box := Field;
    Place(Box, Row);
    Inc(Row);
    One.Name := Box.ClassName;
    One.Control := Box;
    One.Read := function: string begin Result := Box.Text; end;
    One.Write := procedure(AText: string) begin Box.Text := AText; end;
    One.SelectAll := procedure begin Box.SelectAll; end;
    One.CaretTo := procedure(APlace: Integer) begin Box.SelStart := APlace; Box.SelLength := 0; end;
    One.Undo := procedure begin Box.Undo; end;
    One.Lock := procedure(ALocked: Boolean) begin SetOrdProp(Box, 'ReadOnly', Ord(ALocked)); end;
    Result := Result + [One];
  end;
  var Memo := TMemo.Create(Form);
  Place(Memo, 4);
  One.Name := 'TMemo';
  One.Control := Memo;
  One.Read := function: string begin Result := Memo.Lines.Text.TrimRight([#13, #10]); end;
  One.Write := procedure(AText: string) begin Memo.Lines.Text := AText; end;
  One.SelectAll := procedure begin Memo.SelectAll; end;
  One.CaretTo := procedure(APlace: Integer) begin Memo.SelStart := APlace; Memo.SelLength := 0; end;
  One.Undo := procedure begin Memo.Undo; end;
  One.Lock := procedure(ALocked: Boolean) begin Memo.ReadOnly := ALocked; end;
  Result := Result + [One];
  var Editor := TTextEditor.Create(Form);
  Place(Editor, 6);
  One.Name := 'TTextEditor';
  One.Control := Editor;
  One.Read := function: string begin Result := Editor.Text.TrimRight([#13, #10]); end;
  One.Write := procedure(AText: string) begin Editor.Text := AText; end;
  One.SelectAll := procedure begin Editor.SelectAll; end;
  One.CaretTo := procedure(APlace: Integer)
    begin
      var Spot := Editor.TextPosition;
      Spot.Line := 0;
      Spot.Char := APlace + 1;
      Editor.TextPosition := Spot;
    end;
  One.Undo := procedure begin Editor.DoUndo; end;
  One.Lock := procedure(ALocked: Boolean) begin Editor.ReadOnly := ALocked; end;
  Result := Result + [One];
  Form.Show;
end;

procedure TImeTests.OpenMode(out AIsOpen: Boolean; out AConversion: DWORD);
begin
  var Context := ImmGetContext(Form.Handle);
  var Sentence: DWORD;
  AIsOpen := ImmGetOpenStatus(Context);
  Winapi.Imm.ImmGetConversionStatus(Context, AConversion, Sentence);
  ImmReleaseContext(Form.Handle, Context);
end;

procedure TImeTests.SetMode(AIsOpen: Boolean; AConversion: DWORD);
begin
  var Context := ImmGetContext(Form.Handle);
  ImmSetOpenStatus(Context, AIsOpen);
  Winapi.Imm.ImmSetConversionStatus(Context, AConversion, 0);
  ImmReleaseContext(Form.Handle, Context);
end;

function TImeTests.HasContext: Boolean;
begin
  var Context := ImmGetContext(Form.Handle);
  Result := Context <> 0;
  if Result then
    ImmReleaseContext(Form.Handle, Context);
end;

procedure TImeTests.Listen(AControl: TWinControl);
begin
  { an editor publishes one of its own }
  var Handler: TKeyPressEvent := KeyPresses;
  SetMethodProp(AControl, 'OnKeyPress', TMethod(Handler));
end;

procedure TImeTests.Korean_WordAndNext;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Starts;
    for var Part in ['ㅎ', '하', '한'] do
      Composes(Part);
    Done('한', 'ㄱ');
    Composes('글');
    Done('글');
    Ends;
    Chk.AreEqual('한글', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Korean_EndBeforeResult;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Starts;
    Composes('한');
    Ends;
    Done('한');
    Chk.AreEqual('한', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Korean_BetweenCharacters;
begin
  for var One in Each do
  begin
    One.Write('ab');
    One.Control.SetFocus;
    One.CaretTo(1);
    Starts;
    Composes('한');
    Done('한');
    Ends;
    Chk.AreEqual('a한b', One.Read(), One.Name);
    One.Undo();
    Chk.AreEqual('ab', One.Read(), One.Name + ': undone');
  end;
end;

procedure TImeTests.Korean_ReplacesTheSelection;
begin
  for var One in Each do
  begin
    One.Write('abc');
    One.Control.SetFocus;
    One.SelectAll();
    Starts;
    Composes('ㅎ');
    Composes('한');
    Done('한');
    Ends;
    Chk.AreEqual('한', One.Read(), One.Name);
    for var I := 1 to 3 do
      if One.Read() <> 'abc' then
        One.Undo();
    Chk.AreEqual('abc', One.Read(), One.Name + ': undone');
  end;
end;

procedure TImeTests.Korean_ReadOnlyKeepsItsText;
begin
  for var One in Each do
  begin
    One.Write('abc');
    One.Lock(True);
    One.Control.SetFocus;
    One.SelectAll();
    Starts;
    Composes('한');
    Chk.AreEqual('abc', One.Read(), One.Name + ': composing');
    Done('한');
    Ends;
    Chk.AreEqual('abc', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Korean_LeavingKeepsTheLastSyllable;
begin
  var All := Each;
  var Next := TEdit.Create(Form);
  Place(Next, 8);
  for var One in All do
  begin
    One.Control.SetFocus;
    Starts;
    Composes('한');
    Next.SetFocus;
    Ends;
    Chk.AreEqual('한', One.Read(), One.Name);
    Chk.AreEqual('', Next.Text, One.Name + ': not in the next field');
  end;
end;

procedure TImeTests.Chinese_ResultOfTwoUnits;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Starts;
    Composes('ji''ye');
    Done(#$D842#$DFB7'野');
    Ends;
    Chk.AreEqual(#$D842#$DFB7'野', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Japanese_CancelledLeavesNothing;
begin
  for var One in Each do
  begin
    One.Write('ab');
    One.Control.SetFocus;
    One.CaretTo(2);
    Starts;
    Composes('にほ');
    Composes('');
    Ends;
    Chk.AreEqual('ab', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Result_IsAskedOfOnKeyPress;
begin
  for var One in Each do
  begin
    Listen(One.Control);
    One.Control.SetFocus;
    FPressed := '';
    Starts;
    Composes('한글');
    Chk.AreEqual('', FPressed, One.Name + ': composing is not pressing');
    Done('한글');
    Ends;
    Chk.AreEqual('한글', FPressed, One.Name);
    Chk.AreEqual('한글', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Result_TakenByOnKeyPress;
begin
  FTakes := '글';
  for var One in Each do
  begin
    Listen(One.Control);
    One.Control.SetFocus;
    Starts;
    Composes('한글');
    Done('한글');
    Ends;
    Chk.AreEqual('한', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Result_FormSeesItFirst;
begin
  var All := Each;
  Form.KeyPreview := True;
  Form.OnKeyPress := KeyPresses;
  for var One in All do
  begin
    Listen(One.Control);
    One.Control.SetFocus;
    FPressed := '';
    Starts;
    Done('한');
    Ends;
    Chk.AreEqual('F한한', FPressed, One.Name);
  end;
end;

procedure TImeTests.Password_HasNoInputMethod;
begin
  var Secret := TEdit.Create(Form);
  Place(Secret, 0);
  Secret.PasswordChar := '*';
  var Other := TEdit.Create(Form);
  Place(Other, 1);
  Form.Show;
  Secret.SetFocus;
  Chk.IsFalse(HasContext, 'a password');
  Secret.PasswordChar := #0;
  Chk.IsTrue(HasContext, 'shown');
  Secret.PasswordChar := '*';
  Chk.IsFalse(HasContext, 'hidden again');
  Other.SetFocus;
  Chk.IsTrue(HasContext, 'the next field');
end;

{ the list of candidates belongs under the part being converted, not under the start of all that is composed }
procedure TImeTests.Japanese_CandidatesAtTheTarget;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Starts;
    var At := function: Integer
      begin
        var Context := ImmGetContext(Form.Handle);
        var Place: CANDIDATEFORM;
        ImmGetCandidateWindow(Context, 0, Place);
        ImmReleaseContext(Form.Handle, Context);
        Result := Place.ptCurrentPos.X;
      end;
    Composes('私の名前', 0, 0, 2);
    var First := At();
    Composes('私の名前', 2, 2, 2);
    Chk.IsTrue(At() > First + 10, Format('%s: %d, then %d', [One.Name, First, At()]));
    Composes('');
    Ends;
  end;
end;

procedure TImeTests.Mode_KoreanAndEnglish;
begin
  if GetKeyboardLayout(0) and $3FF <> LANG_KOREAN then
    Exit;
  var IsOpen: Boolean;
  var Conversion: DWORD;
  for var One in Each do
  begin
    Ok.SetFocus;
    SetMode(False, 0);
    SetOrdProp(One.Control, 'ImeMode', Ord(imHanguel));
    One.Control.SetFocus;
    OpenMode(IsOpen, Conversion);
    Chk.IsTrue(IsOpen and (Conversion and IME_CMODE_NATIVE <> 0), One.Name + ': Korean');
    SetOrdProp(One.Control, 'ImeMode', Ord(imAlpha));
    OpenMode(IsOpen, Conversion);
    Chk.IsTrue(not IsOpen and (Conversion and IME_CMODE_NATIVE = 0), One.Name + ': English');
    { by the user's own key: it stays until the field is come to again }
    SetMode(True, IME_CMODE_NATIVE);
    Ok.SetFocus;
    One.Control.SetFocus;
    OpenMode(IsOpen, Conversion);
    Chk.IsTrue(not IsOpen and (Conversion and IME_CMODE_NATIVE = 0), One.Name + ': English again');
  end;
end;

{ the Hanja key on a finished word: the input method asks for the line and says what it takes }
procedure TImeTests.Reconvert_GivesTheLine;
begin
  for var One in Each do
  begin
    One.Write('나는 학교');
    One.Control.SetFocus;
    One.CaretTo(5);
    var Needed := SendMessage(Form.Handle, WM_IME_REQUEST, IMR_RECONVERTSTRING, 0);
    Chk.IsTrue(Needed >= SizeOf(RECONVERTSTRING) + 10, One.Name + ': its size');
    var Kept: PByte := AllocMem(Needed);
    try
      var Asked := PRECONVERTSTRING(Kept);
      Asked^.dwSize := Needed;
      Chk.IsTrue(SendMessage(Form.Handle, WM_IME_REQUEST, IMR_RECONVERTSTRING, LPARAM(Kept)) <> 0, One.Name + ': given');
      var Line: string;
      SetString(Line, PChar(Kept + Asked^.dwStrOffset), Asked^.dwStrLen);
      Chk.AreEqual('나는 학교', Line, One.Name);
      Chk.AreEqual(10, Integer(Asked^.dwCompStrOffset), One.Name + ': the caret in bytes');
      Asked^.dwCompStrOffset := 6;
      Asked^.dwCompStrLen := 2;
      Asked^.dwTargetStrOffset := 6;
      Asked^.dwTargetStrLen := 2;
      Chk.IsTrue(SendMessage(Form.Handle, WM_IME_REQUEST, IMR_CONFIRMRECONVERTSTRING, LPARAM(Kept)) <> 0, One.Name + ': taken');
    finally
      FreeMem(Kept);
    end;
    Starts;
    Composes('학교');
    Done('學校');
    Ends;
    Chk.AreEqual('나는 學校', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Grid_FirstSyllableOpensTheCell;
begin
  var Cells := TGrid.Create(Form);
  Cells.Parent := Form;
  Cells.SetBounds(0, 0, 400, 200);
  Cells.Columns.Add.Width := 150;
  Cells.Columns[0].EditorKind := ekText;
  Cells.Options := Cells.Options - [goReadOnly];
  Cells.RowCount := 3;
  Cells.Cells[0, 0] := 'old';
  Form.Show;
  Cells.SetFocus;
  Cells.Col := 0;
  Cells.Row := 0;
  Starts;
  Composes('ㅎ');
  Composes('한');
  Done('한', 'ㄱ');
  Composes('글');
  { Enter with the last syllable still composed }
  Press(VK_RETURN);
  Ends;
  Chk.AreEqual('한글', Cells.Cells[0, 0]);
end;

procedure TImeTests.Sheet_FirstSyllableOpensTheCell;
begin
  var Sheet := TSheetGrid.Create(Form);
  Sheet.Parent := Form;
  Sheet.SetBounds(0, 0, 480, 300);
  var Book := TSheetBook.Create;
  if Book.SheetCount = 0 then
    Book.AddSheet;
  Sheet.ShowBook(Book);
  Form.Show;
  Sheet.SetFocus;
  Starts;
  Composes('한');
  Done('한', 'ㄱ');
  Composes('글');
  Press(VK_RETURN);
  Ends;
  Chk.AreEqual('한글', Sheet.Sheet.ShownText(0, 0));
  Sheet.Free;
  Book.Free;
end;

procedure TImeTests.NumberField_TakesNoKorean;
begin
  var Table := TMemTable.Create(Form);
  Table.FieldDefs.Add('Amount', ftInteger);
  Table.FieldDefs.Add('Name', ftWideString, 5);
  Table.CreateDataSet;
  Table.AppendRecord([1, 'one']);
  var Source := TDataSource.Create(Form);
  Source.DataSet := Table;
  var Amount := TDBEdit.Create(Form);
  Place(Amount, 0);
  Amount.DataSource := Source;
  Amount.DataField := 'Amount';
  Form.Show;
  Amount.SetFocus;
  Chk.IsFalse(HasContext, 'a number');
  Amount.DataField := 'Name';
  Ok.SetFocus;
  Chk.IsTrue(HasContext, 'a button');
  Amount.SetFocus;
  Chk.IsTrue(HasContext, 'a text');
  Chk.AreEqual('one', Amount.Text);
end;

procedure TImeTests.Editor_AllCarets;
begin
  var Editor := TTextEditor.Create(Form);
  Place(Editor, 0);
  Editor.Height := 200;
  Editor.Text := 'a'#13#10'b';
  Form.Show;
  Editor.SetFocus;
  Editor.Caret.MultiEdit.Active := True;
  Editor.AddCaretVertically(True);
  Starts;
  Composes('한');
  Done('한');
  Ends;
  Chk.AreEqual('한a'#13#10'한b', Editor.Text.TrimRight([#13, #10]));
end;

function TImeTests.MakeGrid(const AKinds: array of TEditorKind): TGrid;
begin
  Result := TGrid.Create(Form);
  Result.Parent := Form;
  Result.SetBounds(0, 0, 480, 240);
  for var Kind in AKinds do
  begin
    var Column := Result.Columns.Add;
    Column.Width := 90;
    Column.EditorKind := Kind;
  end;
  Result.Options := Result.Options - [goReadOnly];
  Result.RowCount := 3;
  Form.Show;
  Result.SetFocus;
  Result.Col := 0;
  Result.Row := 0;
end;

procedure TImeTests.RefuseAll(Sender: TObject; var Key: Char);
begin
  Key := #0;
end;

procedure TImeTests.Grid_ArrowsAndTabKeepTheSyllable;
begin
  var Cells := MakeGrid([ekText, ekText]);
  Starts;
  Composes('한');
  Press(VK_DOWN);
  Ends;
  Chk.AreEqual('한', Cells.Cells[0, 0], 'down');
  Chk.AreEqual(1, Cells.Row);
  Starts;
  Composes('글');
  Press(VK_UP);
  Ends;
  Chk.AreEqual('글', Cells.Cells[0, 1], 'up');
  Chk.AreEqual('한', Cells.Cells[0, 0]);
  Chk.AreEqual(0, Cells.Row);
  Starts;
  Composes('첫');
  Press(VK_TAB);
  Ends;
  Chk.AreEqual('첫', Cells.Cells[0, 0], 'Tab');
  Starts;
  Composes('둘');
  Press(VK_RETURN);
  Ends;
  Chk.AreEqual('둘', Cells.Cells[1, 0], 'the next cell');
end;

procedure TImeTests.Grid_MemoCellOpensByTyping;
begin
  var Cells := MakeGrid([ekMemo]);
  Cells.Cells[0, 0] := 'old';
  Cells.Cells[0, 1] := 'old';
  Starts;
  Composes('한');
  Done('한', 'ㄱ');
  Composes('글');
  Cells.Row := 1;
  Ends;
  Chk.AreEqual('한글', Cells.Cells[0, 0]);
  Say('x');
  Cells.Row := 2;
  Chk.AreEqual('x', Cells.Cells[0, 1], 'a letter');
end;

procedure TImeTests.Grid_DateCellOpensByTyping;
begin
  var Cells := MakeGrid([ekDate]);
  Cells.Cells[0, 0] := '2026-05-15';
  Say('20270811');
  Press(VK_RETURN);
  Chk.AreEqual('2027-08-11', Cells.Cells[0, 0]);
end;

procedure TImeTests.Grid_PlainCellsHaveNoInputMethod;
begin
  var Cells := MakeGrid([ekText, ekSpin, ekDate, ekCheckBox, ekText, ekCombo]);
  Cells.Columns[4].ColumnType := ctNumber;
  Chk.IsTrue(HasContext, 'text');
  Press(VK_RIGHT);
  Chk.IsFalse(HasContext, 'spin');
  Press(VK_RIGHT);
  Chk.IsFalse(HasContext, 'date');
  Press(VK_RIGHT);
  Chk.IsFalse(HasContext, 'check');
  Press(VK_RIGHT);
  Chk.IsFalse(HasContext, 'number');
  Say('1');
  Say('2');
  Chk.IsFalse(HasContext, 'its editor');
  Press(VK_RETURN);
  Chk.AreEqual('12', Cells.Cells[4, 0]);
  Chk.IsFalse(HasContext, 'after it');
  Cells.Col := 5;
  Chk.IsTrue(HasContext, 'combo');
  Cells.Col := 3;
  Chk.IsFalse(HasContext, 'set by the program');
  Ok.SetFocus;
  Chk.IsTrue(HasContext, 'a button after it');
  Cells.SetFocus;
  Chk.IsFalse(HasContext, 'back');
  Cells.Col := 0;
  Chk.IsTrue(HasContext, 'text again');
end;

procedure TImeTests.Grid_KeysOfTheInputMethodAreItsOwn;
begin
  { Enter, Esc, the arrows and Space choose what is composed: they come as VK_PROCESSKEY }
  var Cells := MakeGrid([ekText]);
  Press(VK_PROCESSKEY);
  Chk.IsFalse(Cells.EditorMode);
  Starts;
  Composes('にほんご');
  Press(VK_PROCESSKEY);
  Chk.IsTrue(Cells.EditorMode);
  Composes('日本語', 0, 0, 3);
  Press(VK_PROCESSKEY);
  Done('日本語');
  Ends;
  Chk.IsTrue(Cells.EditorMode, 'the Enter that ends the composition stays in the cell');
  Chk.AreEqual(0, Cells.Row);
  Press(VK_RETURN);
  Chk.AreEqual('日本語', Cells.Cells[0, 0]);
  Chk.IsFalse(Cells.EditorMode);
  Chk.AreEqual(1, Cells.Row);
end;

procedure TImeTests.Grid_EscapeKeepsTheCell;
begin
  var Cells := MakeGrid([ekText]);
  Cells.Cells[0, 0] := 'old';
  Starts;
  Composes('한');
  Press(VK_ESCAPE);
  Ends;
  Chk.AreEqual('old', Cells.Cells[0, 0]);
  Chk.IsFalse(Cells.EditorMode);
  Starts;
  Composes('글');
  Press(VK_RETURN);
  Ends;
  Chk.AreEqual('글', Cells.Cells[0, 0], 'nothing is left of the one given up');
end;

procedure TImeTests.Grid_RefusedLettersKeepTheCell;
begin
  var Cells := MakeGrid([ekText]);
  Cells.Cells[0, 0] := 'old';
  Cells.OnKeyPress := RefuseAll;
  Starts;
  Composes('한');
  Done('한');
  Ends;
  Press(VK_RETURN);
  Chk.AreEqual('old', Cells.Cells[0, 0]);
end;

procedure TImeTests.Grid_WideSpaceChecksTheRow;
begin
  { the space of a Japanese input method }
  var Cells := MakeGrid([ekText, ekCheckBox]);
  Cells.Columns[1].CheckOnSpace := True;
  Say(#$3000);
  Chk.IsFalse(Cells.EditorMode);
  Chk.AreNotEqual('', Cells.Cells[1, 0]);
end;

procedure TImeTests.Grid_ChineseWord;
begin
  var Cells := MakeGrid([ekText]);
  Starts;
  Composes('ni''hao');
  Press(VK_PROCESSKEY);
  Done('你好𠮷');
  Ends;
  Press(VK_DOWN);
  Chk.AreEqual('你好𠮷', Cells.Cells[0, 0]);
  Chk.AreEqual(1, Cells.Row);
end;

procedure TImeTests.Grid_ProgramEndsTheEdit;
begin
  var Cells := MakeGrid([ekText]);
  Starts;
  Composes('한');
  Ok.SetFocus;
  Pump;
  Chk.AreEqual('한', Cells.Cells[0, 0]);
end;

procedure TImeTests.DBGrid_TextAndNumber;
begin
  var Table := TMemTable.Create(Form);
  Table.FieldDefs.Add('Name', ftWideString, 20);
  Table.FieldDefs.Add('Amount', ftInteger);
  Table.CreateDataSet;
  Table.AppendRecord(['one', 1]);
  Table.AppendRecord(['two', 2]);
  Table.First;
  var Source := TDataSource.Create(Form);
  Source.DataSet := Table;
  var Rows := TDBGrid.Create(Form);
  Rows.Parent := Form;
  Rows.SetBounds(0, 0, 480, 240);
  Rows.DataSource := Source;
  Form.Show;
  Rows.SetFocus;
  Pump;
  Chk.IsTrue(HasContext, 'text');
  Starts;
  Composes('한');
  Done('한', 'ㄱ');
  Composes('글');
  Press(VK_RETURN);
  Ends;
  Table.CheckBrowseMode;
  Table.First;
  Chk.AreEqual('한글', Table.FieldByName('Name').AsString);
  Rows.Row := 0;
  Rows.Col := 1;
  Chk.IsFalse(HasContext, 'a number');
  Say('7');
  Press(VK_RETURN);
  Table.CheckBrowseMode;
  Table.First;
  Chk.AreEqual('7', Table.FieldByName('Amount').AsString);
end;

procedure TImeTests.Vertical_EndKeepsTheSyllable;
begin
  var Rows := TVerticalGrid.Create(Form);
  Rows.Parent := Form;
  Rows.SetBounds(0, 0, 480, 240);
  Rows.Rows.Add.Title := 'a';
  Rows.Rows.Add.Title := 'b';
  Form.Show;
  Rows.SetFocus;
  Chk.IsTrue(Rows.BeginEdit(0, 0));
  Starts;
  Composes('한');
  { a click on another row does this }
  Rows.BeginEdit(1, 0);
  Ends;
  Chk.AreEqual('한', Rows.Cells[0, 0]);
end;

{ UniKey and OpenKey. '<': the Backspace the program sends; other than ASCII comes as VK_PACKET }
procedure TImeTests.Viet(const AKeys: string);
begin
  for var Key in AKeys do
    if Key = '<' then
      Press(VK_BACK)
    else
    begin
      SendMessage(Form.Handle, WM_KEYDOWN, if Key < #128 then Ord(UpCase(Key)) else VK_PACKET, 1);
      PostMessage(Form.Handle, WM_CHAR, Ord(Key), 1);
      Pump;
      SendMessage(Form.Handle, WM_KEYUP, if Key < #128 then Ord(UpCase(Key)) else VK_PACKET, LPARAM($C0000001));
    end;
end;

procedure TImeTests.Vietnamese_Edits;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Viet('Vie<êt<<ệt Nam');
    Chk.AreEqual('Việt Nam', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Vietnamese_Selection;
begin
  for var One in Each do
  begin
    One.Write('old text');
    One.Control.SetFocus;
    One.SelectAll();
    Viet('a<â<ấ');
    Chk.AreEqual('ấ', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Vietnamese_PickCombo;
begin
  var Combo := TComboBox.Create(Form);
  Place(Combo, 0);
  Combo.Style := cbsDropDownList;
  Combo.Items.Add('an');
  Combo.Items.Add('đen');
  Combo.Items.Add('âm nhạc');
  Form.Show;
  Combo.SetFocus;
  Viet('a<âm');
  Chk.AreEqual('âm nhạc', Combo.Text);
end;

procedure TImeTests.Vietnamese_GridSearch;
begin
  var Cells := MakeGrid([ekText]);
  Cells.Options := Cells.Options + [goIncrementalSearch];
  Cells.Cells[0, 0] := 'x';
  Cells.Cells[0, 1] := 'an';
  Cells.Cells[0, 2] := 'âm';
  Viet('a<âm');
  Chk.AreEqual(2, Cells.Row);
end;

procedure TImeTests.Vietnamese_ListView;
begin
  var List := TListView.Create(Form);
  List.Parent := Form;
  List.SetBounds(0, 0, 300, 200);
  for var Name in TArray<string>(['x', 'an', 'âm']) do
    List.Items.Add.Caption := Name;
  Form.Show;
  List.SetFocus;
  Viet('a<âm');
  Chk.IsTrue(List.Selected <> nil, 'one is chosen');
  Chk.AreEqual('âm', List.Selected.Caption);
end;

procedure TImeTests.Vietnamese_ListBox;
begin
  var List := TListBox.Create(Form);
  List.Parent := Form;
  List.SetBounds(0, 0, 300, 200);
  for var Name in TArray<string>(['x', 'an', 'âm']) do
    List.Items.Add(Name);
  Form.Show;
  List.SetFocus;
  Viet('a<âm');
  Chk.AreEqual(2, List.ItemIndex);
end;

procedure TImeTests.Vietnamese_CompoundMarks;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Viet('xa<a'#$0301'<<a'#$0300'n');
    Chk.AreEqual('xa'#$0300'n', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Vietnamese_EmptyCharacter;
begin
  for var One in Each do
  begin
    One.Control.SetFocus;
    Viet('xa'#$202F'<<â');
    Chk.AreEqual('xâ', One.Read(), One.Name);
  end;
end;

procedure TImeTests.Vietnamese_ToneAfterTheWord;
begin
  { the letters that found nothing are taken back too }
  var Names: TArray<string> := ['x', 'an', 'thuế', 'nhà', 'tiếng'];
  var Combo := TComboBox.Create(Form);
  Place(Combo, 0);
  Combo.Style := cbsDropDownList;
  var List := TListBox.Create(Form);
  List.Parent := Form;
  List.SetBounds(0, 60, 200, 120);
  var View := TListView.Create(Form);
  View.Parent := Form;
  View.SetBounds(210, 60, 200, 120);
  for var Name in Names do
  begin
    Combo.Items.Add(Name);
    List.Items.Add(Name);
    View.Items.Add.Caption := Name;
  end;
  var Cells := MakeGrid([ekText]);
  Cells.Options := Cells.Options + [goIncrementalSearch];
  Cells.RowCount := Length(Names);
  for var I := 0 to High(Names) do
    Cells.Cells[0, I] := Names[I];
  Combo.SetFocus;
  Viet('tieng<<<ếng');
  Chk.AreEqual('tiếng', Combo.Text, 'combo');
  List.SetFocus;
  Viet('tieng<<<ếng');
  Chk.AreEqual(4, List.ItemIndex, 'list box');
  View.SetFocus;
  Viet('tieng<<<ếng');
  Chk.IsTrue(Assigned(View.Selected), 'list view');
  Chk.AreEqual('tiếng', View.Selected.Caption, 'list view');
  Cells.SetFocus;
  Viet('tieng<<<ếng');
  Chk.AreEqual(4, Cells.Row, 'grid');
end;

procedure TImeTests.Backspace_TakesWholeCharacters;
begin
  for var One in Each do
  begin
    if One.Name = 'TTextEditor' then
      Continue;
    { a flag with its variation selector, a pair, Hangul in parts, a Thai vowel over its letter }
    for var Text in TArray<string>([#$D83C#$DFF3#$FE0F, #$D83D#$DE00, #$1112#$1161#$11AB]) do
    begin
      One.Write('x' + Text);
      One.Control.SetFocus;
      One.CaretTo(1 + Length(Text));
      Press(VK_BACK);
      Chk.AreEqual('x', One.Read(), One.Name + ' ' + IntToStr(Length(Text)));
    end;
    One.Write(#$0E01#$0E35);
    One.CaretTo(2);
    Press(VK_BACK);
    Chk.AreEqual(#$0E01, One.Read(), One.Name + ' Thai');
  end;
end;

initialization
  RegisterTest(TImeTests);
end.
