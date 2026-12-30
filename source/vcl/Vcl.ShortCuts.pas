unit Vcl.ShortCuts;

{ Shortcut values and their text ("Ctrl+S"), and the '&' hotkey of a caption. Vcl.Menus passes these
  on under Delphi's unit name, with the menus (Vcl.Bar's); this unit is for what the menus themselves are built on. }

interface

uses
  Winapi.Windows, SysUtils, Classes;

type
  TShortCut = Classes.TShortCut;

const
  scShift = $2000;
  scCtrl = $4000;
  scAlt = $8000;
  scNone = 0;
  cHotkeyPrefix = '&';
  cLineCaption = '-';

function ShortCut(Key: Word; Shift: TShiftState): TShortCut;
procedure ShortCutToKey(ShortCut: TShortCut; var Key: Word; var Shift: TShiftState);
function ShortCutToText(ShortCut: TShortCut): string;
function TextToShortCut(Text: string): TShortCut;
{ Text without the marks of its hotkeys, as Delphi on a Korean Windows: "&File" is File, "A && B" is A & B, and a mark in
  brackets goes with them ("파일(&F)..." is "파일..."). What a menu or a button shows is not this: the letter stays there. }
function StripHotkey(const Text: string): string;
function GetHotkey(const Text: string): string;

implementation

{ ---- shortcuts ---- }

function ShortCut(Key: Word; Shift: TShiftState): TShortCut;
begin
  Result := 0;
  if Hi(Key) <> 0 then
    Exit;
  Result := Key;
  if ssShift in Shift then Inc(Result, scShift);
  if ssCtrl in Shift then Inc(Result, scCtrl);
  if ssAlt in Shift then Inc(Result, scAlt);
end;

procedure ShortCutToKey(ShortCut: TShortCut; var Key: Word; var Shift: TShiftState);
begin
  Key := ShortCut and not (scShift + scCtrl + scAlt);
  Shift := [];
  if ShortCut and scShift <> 0 then Include(Shift, ssShift);
  if ShortCut and scCtrl <> 0 then Include(Shift, ssCtrl);
  if ShortCut and scAlt <> 0 then Include(Shift, ssAlt);
end;

type
  TKeyName = record
    Key: Word;
    Name: string;
  end;

const
  { the English names Delphi writes (its unlocalized resource strings); Pause and ScrollLock as TKeyCaptureEdit does }
  KeyNames: array[0..26] of TKeyName = (
    (Key: VK_BACK; Name: 'BkSp'), (Key: VK_TAB; Name: 'Tab'), (Key: VK_RETURN; Name: 'Enter'),
    (Key: VK_ESCAPE; Name: 'Esc'), (Key: VK_SPACE; Name: 'Space'), (Key: VK_PRIOR; Name: 'PgUp'),
    (Key: VK_NEXT; Name: 'PgDn'), (Key: VK_END; Name: 'End'), (Key: VK_HOME; Name: 'Home'),
    (Key: VK_LEFT; Name: 'Left'), (Key: VK_UP; Name: 'Up'), (Key: VK_RIGHT; Name: 'Right'),
    (Key: VK_DOWN; Name: 'Down'), (Key: VK_INSERT; Name: 'Ins'), (Key: VK_DELETE; Name: 'Del'),
    (Key: VK_ADD; Name: 'Num +'), (Key: VK_SUBTRACT; Name: 'Num -'), (Key: VK_MULTIPLY; Name: 'Num *'),
    (Key: VK_DIVIDE; Name: 'Num /'), (Key: VK_OEM_PLUS; Name: '+'), (Key: VK_OEM_MINUS; Name: '-'),
    (Key: VK_OEM_COMMA; Name: ','), (Key: VK_OEM_PERIOD; Name: '.'), (Key: VK_OEM_2; Name: '/'),
    (Key: VK_OEM_1; Name: ';'), (Key: VK_PAUSE; Name: 'Pause'), (Key: VK_SCROLL; Name: 'ScrollLock'));

function KeyText(AKey: Word): string;
begin
  for var Entry in KeyNames do
    if Entry.Key = AKey then
      Exit(Entry.Name);
  case AKey of
    Ord('0')..Ord('9'), Ord('A')..Ord('Z'): Result := Char(AKey);
    VK_F1..VK_F24: Result := 'F' + IntToStr(AKey - VK_F1 + 1);
    VK_NUMPAD0..VK_NUMPAD9: Result := 'Num ' + IntToStr(AKey - VK_NUMPAD0);
  else
    Result := '';
  end;
end;

function ShortCutToText(ShortCut: TShortCut): string;
begin
  var Name := KeyText(ShortCut and $FF);
  if Name = '' then
    Exit('');
  Result := '';
  if ShortCut and scShift <> 0 then Result := Result + 'Shift+';
  if ShortCut and scCtrl <> 0 then Result := Result + 'Ctrl+';
  if ShortCut and scAlt <> 0 then Result := Result + 'Alt+';
  Result := Result + Name;
end;

function TextToShortCut(Text: string): TShortCut;

  function TakePrefix(const APrefix: string): Boolean;
  begin
    Result := SameText(Copy(Text, 1, Length(APrefix)), APrefix);
    if Result then
      System.Delete(Text, 1, Length(APrefix));
  end;

begin
  Result := 0;
  var Modifiers: TShortCut := 0;
  Text := Trim(Text);
  while True do
    if TakePrefix('Shift+') then Modifiers := Modifiers or scShift
    else if TakePrefix('Ctrl+') then Modifiers := Modifiers or scCtrl
    else if TakePrefix('Alt+') then Modifiers := Modifiers or scAlt
    else Break;
  if Text = '' then
    Exit;
  for var Key: Word := 1 to 255 do
    if SameText(KeyText(Key), Text) then
      Exit(Key or Modifiers);
end;

function StripHotkey(const Text: string): string;
begin
  Result := '';
  var Index := 1;
  while Index <= Length(Text) do
  begin
    if Text[Index] <> cHotkeyPrefix then
      Result := Result + Text[Index]
    else
    begin
      Inc(Index);
      if (Length(Text) > Index) and (Text[Index + 1] = ')') and Result.EndsWith('(') then
      begin
        SetLength(Result, Length(Result) - 1);
        Inc(Index);
      end
      else if Index <= Length(Text) then
        Result := Result + Text[Index];
    end;
    Inc(Index);
  end;
end;

function GetHotkey(const Text: string): string;
begin
  Result := '';
  for var Index := 1 to Length(Text) - 1 do
    if (Text[Index] = cHotkeyPrefix) and (Text[Index + 1] <> cHotkeyPrefix) then
      Exit(AnsiUpperCase(Text[Index + 1]));
end;

end.
