unit Vcl.EditMessages;

{ The messages of Win32's edit control for the edits that draw themselves: code written for the VCL sends EM_SETSEL,
  EM_REPLACESEL, WM_SETTEXT ... to an edit's Handle (or by Perform), and they do here what they do there. TCustomEdit and
  TCustomMemo hand the messages nobody took to HandleEditMessage (from DefaultHandler, so that a derived class's own
  message method comes first, as in the VCL, and inherited in it gets the answer) and answer IEditMessageTarget.

  Places are counted as Win32 counts them: characters from 0, a line break being two (CR, LF). A row is a line as it is
  shown - a wrapped line is several.

  What differs, on purpose: EM_REPLACESEL can always be undone (Win32: only with wParam <> 0), and Undo takes back one
  step at a time where Win32's second EM_UNDO redoes. Not answered: EM_SETRECT, EM_SETTABSTOPS, EM_FMTLINES,
  EM_SETWORDBREAKPROC, EM_SETHANDLE (they speak of an edit's insides). }

interface

{$REGION 'uses'}
uses
  System.Types,
  Winapi.Windows,
  Winapi.Messages;
{$ENDREGION}

type
  IEditMessageTarget = interface
    ['{7C0B7C52-0B9E-4A0D-9D5B-2E6B0C6F41A3}']
    { the text a message may read: a password's only from its own thread }
    function MessageText: string;
    procedure SetMessageText(const AValue: string);
    function GetSelStart: Integer;
    function GetSelLength: Integer;
    procedure SelectRange(AStart, AEnd: Integer);
    procedure ReplaceSelection(const AText: string);
    procedure ClearSelection;
    procedure CutToClipboard;
    procedure CopyToClipboard;
    procedure PasteFromClipboard;
    function CanUndo: Boolean;
    procedure Undo;
    procedure ClearUndo;
    function GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function GetMaxLength: Integer;
    procedure SetMaxLength(AValue: Integer);
    procedure SetReadOnly(AValue: Boolean);
    function GetPasswordChar: Char;
    procedure SetPasswordChar(AValue: Char);
    function GetTextHint: string;
    procedure SetTextHint(const AValue: string);
    { the margins, in pixels }
    function GetMargins: TPoint;
    procedure SetMargins(ALeft, ARight: Integer);
    function IsMultiLine: Boolean;
    function RowCount: Integer;
    function RowStart(ARow: Integer): Integer;
    function RowLength(ARow: Integer): Integer;
    function RowOfOffset(AOffset: Integer): Integer;
    { the first row in view; a single-line edit: its first character in view }
    function FirstVisible: Integer;
    procedure ScrollRows(AColumns, ARows: Integer);
    function RowsInView: Integer;
    procedure ScrollCaretIntoView;
    { in pixels, from the control's corner }
    function OffsetToPoint(AOffset: Integer): TPoint;
    function PointToOffset(const APoint: TPoint): Integer;
    function TextArea: TRect;
  end;

{ True: the message was one of an edit's and AMessage.Result is its answer. }
function HandleEditMessage(const ATarget: IEditMessageTarget; var AMessage: TMessage): Boolean;

implementation

const
  { CommCtrl.h: ECM_FIRST + 1, + 2 }
  EM_SETCUEBANNERW = $1501;
  EM_GETCUEBANNERW = $1502;
  { what an edit without a limit answers }
  NO_LIMIT = $7FFFFFFE;
  { EM_SETMARGINS }
  LEFT_MARGIN = 1;
  RIGHT_MARGIN = 2;
  MARGIN_OF_FONT = $FFFF;

function IsEditMessage(AMessage: Cardinal): Boolean;
begin
  case AMessage of
    WM_SETTEXT, WM_GETTEXT, WM_GETTEXTLENGTH, WM_CUT, WM_COPY, WM_PASTE, WM_CLEAR, WM_UNDO,
    EM_GETSEL..EM_CHARFROMPOS, EM_SETCUEBANNERW, EM_GETCUEBANNERW:
      Result := True;
  else
    Result := False;
  end;
end;

{ AText into a caller's buffer of ASize characters, the closing #0 among them; the characters copied. }
function CopyOut(const AText: string; ABuffer: PChar; ASize: NativeInt): Integer;
begin
  if (ABuffer = nil) or (ASize <= 0) then
    Exit(0);
  Result := Length(AText);
  if Result > ASize - 1 then
    Result := Integer(ASize) - 1;
  if Result > 0 then
    Move(PChar(AText)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure AnswerSelection(const ATarget: IEditMessageTarget; var AMessage: TMessage);
begin
  var First := ATarget.GetSelStart;
  var Last := First + ATarget.GetSelLength;
  if AMessage.WParam <> 0 then
    PCardinal(AMessage.WParam)^ := Cardinal(First);
  if AMessage.LParam <> 0 then
    PCardinal(AMessage.LParam)^ := Cardinal(Last);
  AMessage.Result := if Last > $FFFF then -1 else MakeLong(Word(First), Word(Last));
end;

procedure Select(const ATarget: IEditMessageTarget; AStart, AEnd: Integer);
begin
  { -1 as the start: nothing selected, the caret at the selection's end }
  if AStart = -1 then
  begin
    AStart := ATarget.GetSelStart + ATarget.GetSelLength;
    AEnd := AStart;
  end;
  var TextLength := Length(ATarget.MessageText);
  if (AEnd < 0) or (AEnd > TextLength) then
    AEnd := TextLength;
  if (AStart < 0) or (AStart > TextLength) then
    AStart := TextLength;
  if AStart <= AEnd then
    ATarget.SelectRange(AStart, AEnd)
  else
    ATarget.SelectRange(AEnd, AStart);
end;

{ the characters of the row the place is in; -1: those of the selected rows that are not selected }
function LineLengthAt(const ATarget: IEditMessageTarget; AOffset: Integer): Integer;
begin
  if not ATarget.IsMultiLine then
    Exit(Length(ATarget.MessageText));
  if AOffset >= 0 then
    Exit(if AOffset > Length(ATarget.MessageText) then 0 else ATarget.RowLength(ATarget.RowOfOffset(AOffset)));
  var First := ATarget.GetSelStart;
  var Last := First + ATarget.GetSelLength;
  var LastRow := ATarget.RowOfOffset(Last);
  Result := First - ATarget.RowStart(ATarget.RowOfOffset(First)) +
    ATarget.RowStart(LastRow) + ATarget.RowLength(LastRow) - Last;
end;

function LineText(const ATarget: IEditMessageTarget; ARow: Integer): string;
begin
  if not ATarget.IsMultiLine then
    Exit(ATarget.MessageText);
  if (ARow < 0) or (ARow >= ATarget.RowCount) then
    Exit('');
  Result := Copy(ATarget.MessageText, ATarget.RowStart(ARow) + 1, ATarget.RowLength(ARow));
end;

{ EM_GETLINE: the buffer's first word says its size, and no #0 is added }
function CopyLine(const ALine: string; ABuffer: PWord): Integer;
begin
  if ABuffer = nil then
    Exit(0);
  Result := Length(ALine);
  if Result > ABuffer^ then
    Result := ABuffer^;
  if Result > 0 then
    Move(PChar(ALine)^, ABuffer^, Result * SizeOf(Char));
end;

function ScrollBy(const ATarget: IEditMessageTarget; AWhat: Integer): Integer;
begin
  var Before := ATarget.FirstVisible;
  case AWhat of
    SB_LINEUP: ATarget.ScrollRows(0, -1);
    SB_LINEDOWN: ATarget.ScrollRows(0, 1);
    SB_PAGEUP: ATarget.ScrollRows(0, -ATarget.RowsInView);
    SB_PAGEDOWN: ATarget.ScrollRows(0, ATarget.RowsInView);
  else
    Exit(0);
  end;
  Result := MakeLong(Word(ATarget.FirstVisible - Before), 1);
end;

procedure ChangeMargins(const ATarget: IEditMessageTarget; AWhich, AValues: Cardinal);
begin
  var Margins := ATarget.GetMargins;
  if AWhich = MARGIN_OF_FONT then
    Margins := Point(0, 0)
  else
  begin
    if AWhich and LEFT_MARGIN <> 0 then
      Margins.X := if LoWord(AValues) = MARGIN_OF_FONT then 0 else LoWord(AValues);
    if AWhich and RIGHT_MARGIN <> 0 then
      Margins.Y := if HiWord(AValues) = MARGIN_OF_FONT then 0 else HiWord(AValues);
  end;
  ATarget.SetMargins(Margins.X, Margins.Y);
end;

function PointOf(const ATarget: IEditMessageTarget; AOffset: Integer): Integer;
begin
  if (AOffset < 0) or (AOffset >= Length(ATarget.MessageText)) then
    Exit(-1);
  var Place := ATarget.OffsetToPoint(AOffset);
  Result := MakeLong(Word(Place.X), Word(Place.Y));
end;

function CharacterAt(const ATarget: IEditMessageTarget; APlace: Cardinal): Integer;
begin
  var Offset := ATarget.PointToOffset(Point(SmallInt(LoWord(APlace)), SmallInt(HiWord(APlace))));
  Result := MakeLong(Word(Offset), Word(ATarget.RowOfOffset(Offset)));
end;

function HandleEditMessage(const ATarget: IEditMessageTarget; var AMessage: TMessage): Boolean;
begin
  if not IsEditMessage(AMessage.Msg) then
    Exit(False);
  Result := True;
  var Number := Integer(AMessage.WParam);
  AMessage.Result := 1;
  case AMessage.Msg of
    WM_SETTEXT: ATarget.SetMessageText(string(PChar(AMessage.LParam)));
    WM_GETTEXT: AMessage.Result := CopyOut(ATarget.MessageText, PChar(AMessage.LParam), NativeInt(AMessage.WParam));
    WM_GETTEXTLENGTH: AMessage.Result := Length(ATarget.MessageText);
    WM_CUT: ATarget.CutToClipboard;
    WM_COPY: ATarget.CopyToClipboard;
    WM_PASTE: ATarget.PasteFromClipboard;
    WM_CLEAR: ATarget.ClearSelection;
    WM_UNDO, EM_UNDO:
      if ATarget.CanUndo then
        ATarget.Undo
      else
        AMessage.Result := 0;
    EM_CANUNDO: AMessage.Result := Ord(ATarget.CanUndo);
    EM_EMPTYUNDOBUFFER: ATarget.ClearUndo;
    EM_GETSEL: AnswerSelection(ATarget, AMessage);
    EM_SETSEL: Select(ATarget, Number, Integer(AMessage.LParam));
    EM_REPLACESEL: ATarget.ReplaceSelection(string(PChar(AMessage.LParam)));
    EM_GETMODIFY: AMessage.Result := Ord(ATarget.GetModified);
    EM_SETMODIFY: ATarget.SetModified(AMessage.WParam <> 0);
    EM_LIMITTEXT: ATarget.SetMaxLength(if (Number < 0) or (Number = NO_LIMIT) then 0 else Number);
    EM_GETLIMITTEXT: AMessage.Result := if ATarget.GetMaxLength = 0 then NO_LIMIT else ATarget.GetMaxLength;
    EM_SETREADONLY: ATarget.SetReadOnly(AMessage.WParam <> 0);
    EM_SETPASSWORDCHAR: ATarget.SetPasswordChar(Char(AMessage.WParam));
    EM_GETPASSWORDCHAR: AMessage.Result := Ord(ATarget.GetPasswordChar);
    EM_SETCUEBANNERW: ATarget.SetTextHint(string(PChar(AMessage.LParam)));
    EM_GETCUEBANNERW: CopyOut(ATarget.GetTextHint, PChar(AMessage.WParam), AMessage.LParam);
    EM_SETMARGINS: ChangeMargins(ATarget, Cardinal(AMessage.WParam), Cardinal(AMessage.LParam));
    EM_GETMARGINS:
      begin
        var Margins := ATarget.GetMargins;
        AMessage.Result := MakeLong(Word(Margins.X), Word(Margins.Y));
      end;
    EM_GETLINECOUNT: AMessage.Result := ATarget.RowCount;
    EM_GETLINE: AMessage.Result := CopyLine(LineText(ATarget, Number), PWord(AMessage.LParam));
    EM_LINELENGTH: AMessage.Result := LineLengthAt(ATarget, Number);
    EM_LINEINDEX:
      begin
        var Row := if Number = -1 then ATarget.RowOfOffset(ATarget.GetSelStart) else Number;
        AMessage.Result := if (Row < 0) or (Row >= ATarget.RowCount) then -1 else ATarget.RowStart(Row);
      end;
    EM_LINEFROMCHAR:
      AMessage.Result := ATarget.RowOfOffset(if Number = -1 then ATarget.GetSelStart else Number);
    EM_GETFIRSTVISIBLELINE: AMessage.Result := ATarget.FirstVisible;
    EM_LINESCROLL:
      if ATarget.IsMultiLine then
        ATarget.ScrollRows(Number, Integer(AMessage.LParam))
      else
        AMessage.Result := 0;
    EM_SCROLL: AMessage.Result := if ATarget.IsMultiLine then ScrollBy(ATarget, Number) else 0;
    EM_SCROLLCARET: ATarget.ScrollCaretIntoView;
    EM_POSFROMCHAR: AMessage.Result := PointOf(ATarget, Number);
    EM_CHARFROMPOS: AMessage.Result := CharacterAt(ATarget, Cardinal(AMessage.LParam));
    EM_GETRECT:
      if AMessage.LParam <> 0 then
        PRect(AMessage.LParam)^ := ATarget.TextArea;
  else
    AMessage.Result := 0;
  end;
end;

end.
