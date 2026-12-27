unit Vcl.ItemMessages;

{ The messages of Win32's combo box for the combos that draw themselves: code written for the VCL sends CB_GETCURSEL,
  CB_ADDSTRING, CB_SETDROPPEDWIDTH ... to a combo's Handle (or by Perform), and they do here what they do there.
  TCustomComboBox hands the messages nobody took to HandleComboMessage (from DefaultHandler, so that a derived class's
  own message method comes first, as in the VCL) and answers IComboMessageTarget.

  Strings are the caller's: CB_GETLBTEXT writes CB_GETLBTEXTLEN's characters and a #0, as Win32 does - it is not told
  the size of the buffer. A program's messages raise no event but the list's opening, as in Win32.

  What differs, on purpose:
  - CB_SHOWDROPDOWN opens the list once the code that sent it is done (the list runs a loop of its own);
    CB_GETDROPPEDSTATE says True from the message on. OnDropDown comes with the opening.
  - CB_GETCURSEL finds the item whose text stands in the field, typed or not (ItemIndex does): an empty item when the
    field is empty. Win32 says CB_ERR.
  - CB_GETITEMDATA of an item without data is 0; an item added with a value or an icon (AddItem) keeps them.
  - A list as wide as the control or narrower (CB_SETDROPPEDWIDTH) still widens to its longest item.
  - An owner-drawn combo has its strings always (CBS_HASSTRINGS): lParam of CB_ADDSTRING is a text.

  Not answered (CB_ERR, and the control says so once - TCustomWinControl.DefaultHandler): CB_DIR, CB_SETEXTENDEDUI on,
  CB_SETLOCALE, CB_GETLOCALE, CB_GETTOPINDEX, CB_SETTOPINDEX, CB_SETHORIZONTALEXTENT, CB_MULTIPLEADDSTRING,
  CB_GETCOMBOBOXINFO, and CB_SETITEMHEIGHT where each line is asked its height (csOwnerDrawVariable). }

interface

{$REGION 'uses'}
uses
  System.Types,
  Winapi.Windows,
  Winapi.Messages;
{$ENDREGION}

type
  { what the items of a combo and of a list are to a message; the numbers are checked before they get here }
  IItemMessageTarget = interface
    ['{5D0B1B7E-3C0F-4E5B-8A56-0B7A1B0F2C11}']
    function MessageItemCount: Integer;
    function MessageItemText(AIndex: Integer): string;
    { False: the items are not the control's own to change (a virtual list) }
    function MessageItemsOwned: Boolean;
    { to its place when the control is sorted; the number it got }
    function AddMessageItem(const AText: string): Integer;
    { at that very place; the chosen item stays the chosen one }
    procedure InsertMessageItem(AIndex: Integer; const AText: string);
    { the chosen item deleted: nothing is chosen }
    procedure DeleteMessageItem(AIndex: Integer);
    procedure ClearMessageItems;
    function GetMessageItemData(AIndex: Integer): NativeInt;
    procedure SetMessageItemData(AIndex: Integer; AValue: NativeInt);
    function GetMessageItemIndex: Integer;
    { -1: nothing chosen }
    procedure SetMessageItemIndex(AValue: Integer);
  end;

  { the sizes are in pixels }
  IComboMessageTarget = interface(IItemMessageTarget)
    ['{A2E4C0F6-7B43-4C39-9D7D-51B0C2E6A9D4}']
    { typing is allowed (csDropDown) }
    function HasEditField: Boolean;
    function GetSelStart: Integer;
    function GetSelLength: Integer;
    procedure SelectRange(AStart, AEnd: Integer);
    function MessageText: string;
    procedure SetMaxLength(AValue: Integer);
    function GetTextHint: string;
    procedure SetTextHint(const AValue: string);
    function GetFieldHeight: Integer;
    procedure SetFieldHeight(AValue: Integer);
    { AIndex may be beyond the items: the height of a line then }
    function GetLineHeight(AIndex: Integer): Integer;
    procedure SetLineHeight(AValue: Integer);
    { every line has its own height, asked when the list opens }
    function LinesVary: Boolean;
    function GetListWidth: Integer;
    procedure SetListWidth(AValue: Integer);
    { on the screen: the control and its list below it }
    function DroppedRect: TRect;
    { open, or asked to open }
    function IsDropped: Boolean;
    procedure DropList(AOpen: Boolean);
    function GetLinesShown: Integer;
    procedure SetLinesShown(AValue: Integer);
  end;

{ True: the message was one of a combo's and AMessage.Result is its answer. }
function HandleComboMessage(const ATarget: IComboMessageTarget; var AMessage: TMessage): Boolean;
{ a combo's message HandleComboMessage did not answer: its Result says it failed (DefWindowProc's 0 would be item 0) }
procedure RefuseComboMessage(var AMessage: TMessage);

implementation

{$REGION 'uses'}
uses
  Vcl.ItemSearch;
{$ENDREGION}

const
  { CommCtrl.h: CBM_FIRST + 1 .. 4 }
  CB_SETMINVISIBLE = $1701;
  CB_GETMINVISIBLE = $1702;
  CB_SETCUEBANNER = $1703;
  CB_GETCUEBANNER = $1704;
  { a combo's messages end before it }
  CB_END = $0165;
  { the number that means the field, not a line (CB_SETITEMHEIGHT), or every item (CB_SETITEMDATA) }
  FIELD_OR_ALL = -1;

{ the message's number is an item's }
function IsItem(const ATarget: IItemMessageTarget; AIndex: NativeInt): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < ATarget.MessageItemCount);
end;

{ an empty text is found nowhere, as in Win32 (FindItemText: everywhere) }
function Find(const ATarget: IItemMessageTarget; const AMessage: TMessage; AExact: Boolean): Integer;
begin
  if (AMessage.LParam = 0) or (PChar(AMessage.LParam)^ = #0) then
    Exit(-1);
  Result := FindItemText(ATarget.MessageItemCount, Integer(AMessage.WParam), string(PChar(AMessage.LParam)), AExact,
    function(AIndex: Integer): string
    begin
      Result := ATarget.MessageItemText(AIndex);
    end);
end;

function Add(const ATarget: IItemMessageTarget; const AMessage: TMessage): Integer;
begin
  if (AMessage.LParam = 0) or not ATarget.MessageItemsOwned then
    Exit(-1);
  Result := ATarget.AddMessageItem(string(PChar(AMessage.LParam)));
end;

function Insert(const ATarget: IItemMessageTarget; const AMessage: TMessage): Integer;
begin
  Result := Integer(AMessage.WParam);
  { -1: at the end, sorted or not }
  if Result = -1 then
    Result := ATarget.MessageItemCount;
  if (AMessage.LParam = 0) or (Result < 0) or (Result > ATarget.MessageItemCount) or not ATarget.MessageItemsOwned then
    Exit(-1);
  ATarget.InsertMessageItem(Result, string(PChar(AMessage.LParam)));
end;

{ the items left }
function Delete(const ATarget: IItemMessageTarget; AIndex: Integer): Integer;
begin
  if not IsItem(ATarget, AIndex) or not ATarget.MessageItemsOwned then
    Exit(-1);
  ATarget.DeleteMessageItem(AIndex);
  Result := ATarget.MessageItemCount;
end;

function CopyItemText(const ATarget: IItemMessageTarget; const AMessage: TMessage): Integer;
begin
  if (AMessage.LParam = 0) or not IsItem(ATarget, Integer(AMessage.WParam)) then
    Exit(-1);
  var Text := ATarget.MessageItemText(Integer(AMessage.WParam));
  Result := Length(Text);
  { a string's own #0 goes with it }
  Move(PChar(Text)^, PChar(AMessage.LParam)^, (Result + 1) * SizeOf(Char));
end;

function SetItemData(const ATarget: IItemMessageTarget; AIndex: Integer; AValue: NativeInt): Integer;
begin
  if not ATarget.MessageItemsOwned then
    Exit(-1);
  Result := 1;
  if AIndex = FIELD_OR_ALL then
    for var I := 0 to ATarget.MessageItemCount - 1 do
      ATarget.SetMessageItemData(I, AValue)
  else
  if IsItem(ATarget, AIndex) then
    ATarget.SetMessageItemData(AIndex, AValue)
  else
    Result := -1;
end;

{ -1 as the start: nothing selected, the caret at the selection's end; -1 as the end: to the text's end }
procedure SelectInField(const ATarget: IComboMessageTarget; APlaces: Cardinal);
begin
  var First: Integer := SmallInt(LoWord(APlaces));
  var Last: Integer := SmallInt(HiWord(APlaces));
  if First < 0 then
  begin
    First := ATarget.GetSelStart + ATarget.GetSelLength;
    Last := First;
  end;
  var TextLength := Length(ATarget.MessageText);
  if (Last < 0) or (Last > TextLength) then
    Last := TextLength;
  if First > TextLength then
    First := TextLength;
  if First <= Last then
    ATarget.SelectRange(First, Last)
  else
    ATarget.SelectRange(Last, First);
end;

function SelectionInField(const ATarget: IComboMessageTarget; const AMessage: TMessage): Integer;
begin
  var First := ATarget.GetSelStart;
  var Last := First + ATarget.GetSelLength;
  if AMessage.WParam <> 0 then
    PCardinal(AMessage.WParam)^ := Cardinal(First);
  if AMessage.LParam <> 0 then
    PCardinal(AMessage.LParam)^ := Cardinal(Last);
  Result := if Last > $FFFF then -1 else MakeLong(Word(First), Word(Last));
end;

{ the characters of a caller's buffer of ASize, the closing #0 among them; False: no buffer }
function CopyHint(const AText: string; ABuffer: PChar; ASize: NativeInt): Boolean;
begin
  Result := (ABuffer <> nil) and (ASize > 0);
  if not Result then
    Exit;
  var Copied: NativeInt := Length(AText);
  if Copied > ASize - 1 then
    Copied := ASize - 1;
  Move(PChar(AText)^, ABuffer^, Copied * SizeOf(Char));
  ABuffer[Copied] := #0;
end;

function HandleComboMessage(const ATarget: IComboMessageTarget; var AMessage: TMessage): Boolean;
begin
  Result := True;
  var Number := Integer(AMessage.WParam);
  case AMessage.Msg of
    CB_GETCOUNT: AMessage.Result := ATarget.MessageItemCount;
    CB_GETCURSEL: AMessage.Result := ATarget.GetMessageItemIndex;
    CB_SETCURSEL:
      begin
        { a number beyond the items leaves the chosen one; -1 is an error in name only }
        AMessage.Result := if IsItem(ATarget, Number) then Number else CB_ERR;
        if (Number = -1) or IsItem(ATarget, Number) then
          ATarget.SetMessageItemIndex(Number);
      end;
    CB_ADDSTRING: AMessage.Result := Add(ATarget, AMessage);
    CB_INSERTSTRING: AMessage.Result := Insert(ATarget, AMessage);
    CB_DELETESTRING: AMessage.Result := Delete(ATarget, Number);
    CB_RESETCONTENT:
      begin
        ATarget.ClearMessageItems;
        AMessage.Result := CB_OKAY;
      end;
    CB_INITSTORAGE: AMessage.Result := ATarget.MessageItemCount + Number;
    CB_GETLBTEXT: AMessage.Result := CopyItemText(ATarget, AMessage);
    CB_GETLBTEXTLEN:
      AMessage.Result := if IsItem(ATarget, Number) then Length(ATarget.MessageItemText(Number)) else CB_ERR;
    CB_GETITEMDATA:
      AMessage.Result := if IsItem(ATarget, Number) then ATarget.GetMessageItemData(Number) else CB_ERR;
    CB_SETITEMDATA: AMessage.Result := SetItemData(ATarget, Number, AMessage.LParam);
    CB_FINDSTRING: AMessage.Result := Find(ATarget, AMessage, False);
    CB_FINDSTRINGEXACT: AMessage.Result := Find(ATarget, AMessage, True);
    CB_SELECTSTRING:
      begin
        AMessage.Result := Find(ATarget, AMessage, False);
        if AMessage.Result >= 0 then
          ATarget.SetMessageItemIndex(AMessage.Result);
      end;
    CB_GETEDITSEL: AMessage.Result := if ATarget.HasEditField then SelectionInField(ATarget, AMessage) else CB_ERR;
    CB_SETEDITSEL:
      begin
        AMessage.Result := if ATarget.HasEditField then 1 else CB_ERR;
        if ATarget.HasEditField then
          SelectInField(ATarget, Cardinal(AMessage.LParam));
      end;
    CB_LIMITTEXT:
      begin
        AMessage.Result := if ATarget.HasEditField then 1 else CB_ERR;
        if ATarget.HasEditField then
          ATarget.SetMaxLength(if Number < 0 then 0 else Number);
      end;
    CB_SHOWDROPDOWN:
      begin
        ATarget.DropList(AMessage.WParam <> 0);
        AMessage.Result := 1;
      end;
    CB_GETDROPPEDSTATE: AMessage.Result := Ord(ATarget.IsDropped);
    CB_GETDROPPEDCONTROLRECT:
      begin
        AMessage.Result := Ord(AMessage.LParam <> 0);
        if AMessage.LParam <> 0 then
          PRect(AMessage.LParam)^ := ATarget.DroppedRect;
      end;
    CB_GETDROPPEDWIDTH: AMessage.Result := ATarget.GetListWidth;
    CB_SETDROPPEDWIDTH:
      begin
        ATarget.SetListWidth(Number);
        AMessage.Result := ATarget.GetListWidth;
      end;
    CB_GETITEMHEIGHT:
      AMessage.Result := if Number = FIELD_OR_ALL then ATarget.GetFieldHeight else ATarget.GetLineHeight(Number);
    CB_SETITEMHEIGHT:
      begin
        AMessage.Result := CB_ERR;
        if (Number <> FIELD_OR_ALL) and ATarget.LinesVary then
          Exit(False);
        if AMessage.LParam <= 0 then
          Exit;
        AMessage.Result := CB_OKAY;
        if Number = FIELD_OR_ALL then
          ATarget.SetFieldHeight(Integer(AMessage.LParam))
        else
          ATarget.SetLineHeight(Integer(AMessage.LParam));
      end;
    CB_GETHORIZONTALEXTENT: AMessage.Result := 0;
    { F4 opens the list: never the extended interface }
    CB_GETEXTENDEDUI: AMessage.Result := 0;
    CB_SETEXTENDEDUI:
      begin
        AMessage.Result := CB_OKAY;
        Result := AMessage.WParam = 0;
      end;
    CB_GETMINVISIBLE: AMessage.Result := ATarget.GetLinesShown;
    CB_SETMINVISIBLE:
      begin
        AMessage.Result := Ord(Number > 0);
        if Number > 0 then
          ATarget.SetLinesShown(Number);
      end;
    CB_SETCUEBANNER:
      begin
        ATarget.SetTextHint(string(PChar(AMessage.LParam)));
        AMessage.Result := 1;
      end;
    CB_GETCUEBANNER:
      AMessage.Result := Ord(CopyHint(ATarget.GetTextHint, PChar(AMessage.WParam), AMessage.LParam));
  else
    Result := False;
  end;
end;

procedure RefuseComboMessage(var AMessage: TMessage);
begin
  { the failure of these two is 0 }
  if (AMessage.Msg >= CB_GETEDITSEL) and (AMessage.Msg < CB_END) and (AMessage.Msg <> CB_GETCOMBOBOXINFO) and
    (AMessage.Msg <> CB_SETHORIZONTALEXTENT) then
    AMessage.Result := CB_ERR;
end;

end.
