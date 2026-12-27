unit Vcl.BarcodeKeys;

{ Telling a scanner that types from a person who does: the decision alone, without a window, a hook or a clock. The key
  messages go in one by one, and each comes back passed on, held or taken. TBarcodeScanner (Vcl.BarcodeScanner) feeds it.

  What it may keep. A key a person typed could be of a password. TKeyScanJudge keeps characters and messages only
  while a scan may be under way - since the first character of a prefix, or a run of keys faster than a person's - and
  overwrites them with zeros the moment that is settled either way. Nothing is written anywhere, to a log, a file or
  the debugger. TDeviceScan sees the keys of a registered scanner only. TKeyLearner sees all, but only between
  "scan something now" and that scan, and keeps none of them after it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Barcode.Reader,
  System.Barcode.Scan,
  Winapi.Windows;
{$ENDREGION}

const
  { a QR code holds 7089 digits }
  MostScanChars = 8192;
  { so long a silence ends a scan that no end key ended. A wireless scanner pauses now and then, and one set to its long
    delay (40 ms a key) needs several keys for one character }
  ScanQuiet = 250;
  { the same, of a scanner that has always sent an end key: something is only slow }
  LongScanQuiet = 1000;

type
  TBarcodeEndKey = (bekEnter, bekTab);
  TBarcodeEndKeys = set of TBarcodeEndKey;

  { the keyboard a scanner is set to be }
  TScannerLayout = (
    { the one Windows has now }
    slWindows,
    { the American one, as scanners are when they come, whatever Windows has. The Korean one is the same }
    slAmerican);

  TKeyVerdict = (
    { nothing to do with a scan: goes on to the focused control }
    kvPass,
    { not settled: the message was kept and must not go on; it comes back by OnGiveBack, or was a scan's }
    kvHold,
    { a scan's }
    kvTake);

  { one key message }
  TKeyStroke = record
    Window: HWND;
    { WM_KEYDOWN, WM_KEYUP, WM_SYSKEYDOWN, WM_SYSKEYUP }
    Message: Cardinal;
    VirtualKey: Word;
    Data: LPARAM;
    Time: Cardinal;
    Shift, Control: Boolean;
    { the input method is composing (Korean, not English): it may take the key }
    InputMethodOn: Boolean;
    function IsDown: Boolean;
    { the key is held down: a scanner presses each once }
    function IsRepeat: Boolean;
    function ScanCode: Word;
  end;

  TGiveBack = procedure(const AKeys: TArray<TKeyStroke>) of object;
  { ADevice: '' from TKeyScanJudge }
  TScanned = procedure(const AText, ADevice: string; ALeftInField: Boolean) of object;

  { the characters of a scan, wiped when they are done with }
  TScanBuffer = class
  private
    FChars: array[0..MostScanChars - 1] of WideChar;
    FCount: Integer;
  public
    destructor Destroy; override;
    { False: full }
    function  Add(AChar: WideChar): Boolean;
    procedure Wipe;
    function  Text: string;
    { no character is left in its memory }
    function  IsWiped: Boolean;
    property  Count: Integer read FCount;
  end;

  { a character typed as Alt and digits of the number pad: a scanner's way for what the keyboard has no key for }
  TAltCode = record
  private
    FValue: Integer;
    FDigits: Integer;
    { Alt, + and hexadecimal digits: Unicode }
    FHex: Boolean;
  public
    procedure Clear;
    procedure Key(AVirtualKey, AScanCode: Word; AExtended: Boolean);
    { the character, #0 when none was typed; and clears }
    function  Take: WideChar;
  end;

  { by the first character, or by speed }
  TKeyScanJudge = class
  private const
    { a prefix and MinLength characters settle it: more are never held }
    MostHeld = 256;
    { so many at a scanner's speed are no person's, end key or not }
    CertainLength = 20;
  private type
    TPhase = (phIdle, phPrefix, phFast, phScan);
  private
    FPrefix: string;
    FKeyInterval: Cardinal;
    FMinLength: Integer;
    FEndKeys: TBarcodeEndKeys;
    FGuessBySpeed: Boolean;
    FIgnoreCapsLock: Boolean;
    FLayout: TScannerLayout;
    FPhase: TPhase;
    FBuffer: TScanBuffer;
    { and one more: the key that shows it is none }
    FHeld: array[0..MostHeld] of TKeyStroke;
    FHeldCount: Integer;
    FPrefixSeen: Integer;
    FLastTime: Cardinal;
    { a scan has just ended: what its scanner sends after the end key (Enter, then a line feed) is of it }
    FJustEnded: Boolean;
    { Alt is down within a scan }
    FAlt: Boolean;
    FAltCode: TAltCode;
    FLeftInField: Boolean;
    { keys whose press was taken: their release is too }
    FDown: array[0..511] of Boolean;
    FOnGiveBack: TGiveBack;
    FOnScan: TScanned;
    procedure Hold(const AKey: TKeyStroke);
    procedure WipeHeld;
    { the held keys are a scan's: their releases are still to come }
    procedure TakeHeld;
    function  GiveBackWith(const AKey: TKeyStroke): TKeyVerdict;
    procedure Finish;
    function  Begins(const AKey: TKeyStroke; AChar: WideChar): TKeyVerdict;
    function  Continues(const AKey: TKeyStroke; AChar: WideChar): TKeyVerdict;
    function  WithAlt(const AKey: TKeyStroke): TKeyVerdict;
    function  Quiet: Cardinal;
    procedure SettleWhenLong;
  public
    constructor Create;
    destructor Destroy; override;
    function  Judge(const AKey: TKeyStroke): TKeyVerdict;
    { ANow: as a message's time. What waited too long is settled }
    procedure Elapsed(ANow: Cardinal);
    { nothing under way: what is held goes back }
    procedure Reset;
    { something is under way: call Elapsed soon }
    function  Pending: Boolean;
    { no key of anyone is kept }
    function  IsWiped: Boolean;

    { '' looks for none }
    property Prefix: string read FPrefix write FPrefix;
    property KeyInterval: Cardinal read FKeyInterval write FKeyInterval;
    property MinLength: Integer read FMinLength write FMinLength;
    property EndKeys: TBarcodeEndKeys read FEndKeys write FEndKeys;
    property GuessBySpeed: Boolean read FGuessBySpeed write FGuessBySpeed;
    property IgnoreCapsLock: Boolean read FIgnoreCapsLock write FIgnoreCapsLock;
    property Layout: TScannerLayout read FLayout write FLayout;
    property OnGiveBack: TGiveBack read FOnGiveBack write FOnGiveBack;
    property OnScan: TScanned read FOnScan write FOnScan;
  end;

  { a key as Raw Input tells it }
  TRawKey = record
    VirtualKey: Word;
    ScanCode: Word;
    Extended: Boolean;
    IsUp: Boolean;
  end;

  { the text a registered scanner types, from its raw keys: whatever the keyboard's state and the input method are }
  TDeviceScan = class
  private
    FDevice: string;
    FBuffer: TScanBuffer;
    FShift, FControl, FAlt: Boolean;
    FAltCode: TAltCode;
    FLastTime: Cardinal;
    FEndKeys: TBarcodeEndKeys;
    FEndedBy: TBarcodeEndKeys;
    FIgnoreCapsLock: Boolean;
    FLayout: TScannerLayout;
    FOnScan: TScanned;
    procedure Finish(AEndedBy: TBarcodeEndKeys);
  public
    constructor Create(const ADevice: string);
    destructor Destroy; override;
    procedure Key(const AKey: TRawKey; ATime: Cardinal);
    { a scanner that sends no end key: a silence ends the scan }
    procedure Elapsed(ANow: Cardinal);
    function  Pending: Boolean;
    function  IsWiped: Boolean;
    { forgets what is under way }
    procedure Wipe;
    { how the last scan ended; []: by a silence }
    property EndedBy: TBarcodeEndKeys read FEndedBy;
    property Device: string read FDevice;
    property EndKeys: TBarcodeEndKeys read FEndKeys write FEndKeys;
    property IgnoreCapsLock: Boolean read FIgnoreCapsLock write FIgnoreCapsLock;
    property Layout: TScannerLayout read FLayout write FLayout;
    property OnScan: TScanned read FOnScan write FOnScan;
  end;

  { what one scan tells of a scanner that is a keyboard. Nothing of the barcode is in it }
  TScannerKeys = record
    { its id, as in TBarcodeScanner.KeyboardDevices; '': nothing was scanned, or devices cannot be told apart here (a
      remote desktop) }
    Device: string;
    { a scan was seen. False: the time was up, or Esc }
    Found: Boolean;
    { sent before and after the text }
    Prefix, Suffix: string;
    { it sends the AIM identifier (']E0') }
    ReadAim: Boolean;
    { []: none, a scan ends with a silence }
    EndKeys: TBarcodeEndKeys;
    { milliseconds: the longest between two keys, and the KeyInterval that leaves room for it }
    SlowestKey: Integer;
    KeyInterval: Integer;
    { a line for the program's settings, and back. A line that is none of these gives Found = False }
    function AsText: string;
    class function FromText(const AText: string): TScannerKeys; static;
  end;

  { "scan something to register the scanner": which keyboard types as only a scanner does, and how. Without a known text
    only what cannot be of the barcode itself is taken for a prefix: control characters and an AIM identifier. With one -
    the program shows a barcode and knows what it says - all that comes before and after it is, and a slow scanner is
    told from a person, too }
  TKeyLearner = class
  private
    FKnownText: string;
    FScan: TDeviceScan;
    FCount: Integer;
    { the longest silence between two keys of any kind, and between two characters }
    FSlowest, FSlowestPress: Cardinal;
    FLastTime, FLastPress: Cardinal;
    FFound: TScannerKeys;
    procedure Restart(const ADevice: string);
    procedure Scanned(const AText, ADevice: string; ALeftInField: Boolean);
  public
    constructor Create(const AKnownText: string);
    destructor Destroy; override;
    { True: Found tells of the scanner; its Device is ADevice }
    function Key(const ADevice: string; const AKey: TRawKey; ATime: Cardinal): Boolean;
    { the same, of one that sends no end key }
    function Elapsed(ANow: Cardinal): Boolean;
    function IsWiped: Boolean;
    property Found: TScannerKeys read FFound;
  end;

{ the character a key types, not the input method's: #0 when it types none }
function CharOfKey(AVirtualKey, AScanCode: Word; AShift, AControl, ACapsLock: Boolean;
  ALayout: TScannerLayout = slWindows): WideChar;

{ a text that came with Alt codes below 256: when these are bytes of UTF-8 or of the Korean code page, the text they mean }
function WithBytesRead(const AText: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Json;
{$ENDREGION}

const
  { ToUnicodeEx: the keyboard's state (a dead key) is left as it is }
  KeepKeyboardState = 4;

const
  { the American keyboard by scan codes: the rows from $02, $10, $1E and $2C on }
  AmericanRows: array[0..3] of record
    First: Word;
    Plain, Shifted: string;
  end = (
    (First: $02; Plain: '1234567890-='; Shifted: '!@#$%^&*()_+'),
    (First: $10; Plain: 'qwertyuiop[]'; Shifted: 'QWERTYUIOP{}'),
    (First: $1E; Plain: 'asdfghjkl;''`'; Shifted: 'ASDFGHJKL:"~'),
    (First: $2B; Plain: '\zxcvbnm,./'; Shifted: '|ZXCVBNM<>?'));

{ #0: not one of the keys that differ between keyboards }
function AmericanChar(AScanCode: Word; AShift, AControl, ACapsLock: Boolean): WideChar;
begin
  Result := #0;
  for var I := 0 to High(AmericanRows) do
  begin
    var Place := AScanCode - AmericanRows[I].First + 1;
    if (Place < 1) or (Place > Length(AmericanRows[I].Plain)) then
      Continue;
    Result := AmericanRows[I].Plain[Place];
    if AControl then
      Exit(if CharInSet(Result, ['a'..'z', '['..']']) then WideChar(Ord(Result) and $1F) else #0);
    var IsLetter := CharInSet(Result, ['a'..'z']);
    if AShift <> (ACapsLock and IsLetter) then
      Result := AmericanRows[I].Shifted[Place];
    Exit;
  end;
end;

function CharOfKey(AVirtualKey, AScanCode: Word; AShift, AControl, ACapsLock: Boolean;
  ALayout: TScannerLayout): WideChar;
begin
  if ALayout = slAmerican then
  begin
    Result := AmericanChar(AScanCode and $FF, AShift, AControl, ACapsLock);
    if Result <> #0 then
      Exit;
  end;

  { Ctrl+] is GS, which divides the fields of a GS1 code; ToUnicodeEx knows the letters' control characters }
  var State: array[0..255] of Byte;
  FillChar(State, SizeOf(State), 0);
  if AShift then
    State[VK_SHIFT] := $80;
  if AControl then
    State[VK_CONTROL] := $80;
  if ACapsLock then
    State[VK_CAPITAL] := 1;
  { the number pad types digits whatever Num Lock says }
  if AVirtualKey in [VK_NUMPAD0..VK_NUMPAD9] then
    State[VK_NUMLOCK] := 1;
  var Chars: array[0..7] of WideChar;
  var Count := ToUnicodeEx(AVirtualKey, AScanCode, @State[0], @Chars[0], Length(Chars), KeepKeyboardState,
    GetKeyboardLayout(0));
  Result := if Count = 1 then Chars[0] else #0;
end;

function IsModifier(AVirtualKey: Word): Boolean;
begin
  Result := AVirtualKey in [VK_SHIFT, VK_CONTROL, VK_MENU, VK_LSHIFT..VK_RMENU, VK_CAPITAL, VK_NUMLOCK, VK_LWIN, VK_RWIN];
end;

{ the end keys this key is one of: none or one. Some scanners send a carriage return as Ctrl+M and a line feed as Ctrl+J }
function EndOf(AVirtualKey: Word; AControl: Boolean; AEndKeys: TBarcodeEndKeys): TBarcodeEndKeys;
begin
  Result := [];
  if (AVirtualKey = VK_RETURN) or AControl and ((AVirtualKey = Ord('M')) or (AVirtualKey = Ord('J'))) then
    Result := [bekEnter]
  else if (AVirtualKey = VK_TAB) or AControl and (AVirtualKey = Ord('I')) then
    Result := [bekTab];
  Result := Result * AEndKeys;
end;

{ the bytes from AStart on are pairs of the 2350 letters' code page, not a stray accented character }
function IsKoreanPairs(const ABytes: TBytes): Boolean;
begin
  Result := True;
  var I := 0;
  while I < Length(ABytes) do
    if ABytes[I] < $80 then
      Inc(I)
    else if (ABytes[I] >= $A1) and (I < High(ABytes)) and (ABytes[I + 1] >= $A1) then
      Inc(I, 2)
    else
      Exit(False);
end;

function IsUtf8(const ABytes: TBytes): Boolean;
begin
  Result := MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, PAnsiChar(@ABytes[0]), Length(ABytes), nil, 0) > 0;
end;

function WithBytesRead(const AText: string): string;
begin
  Result := AText;
  var HasHigh := False;
  var Bytes: TBytes;
  SetLength(Bytes, Length(AText));
  for var I := 1 to Length(AText) do
  begin
    if Ord(AText[I]) > $FF then
      Exit;
    HasHigh := HasHigh or (Ord(AText[I]) >= $80);
    Bytes[I - 1] := Byte(Ord(AText[I]));
  end;
  if HasHigh and (IsUtf8(Bytes) or IsKoreanPairs(Bytes)) then
    Result := BarcodeTextOf(Bytes);
end;

{$REGION 'TKeyStroke, TScanBuffer'}

function TKeyStroke.IsDown: Boolean;
begin
  Result := (Message = WM_KEYDOWN) or (Message = WM_SYSKEYDOWN);
end;

function TKeyStroke.IsRepeat: Boolean;
begin
  Result := IsDown and (Data and (1 shl 30) <> 0);
end;

{ with the mark of an extended key as the ninth bit: an index of 0..511 }
function TKeyStroke.ScanCode: Word;
begin
  Result := (Data shr 16) and $1FF;
end;

destructor TScanBuffer.Destroy;
begin
  Wipe;
  inherited;
end;

function TScanBuffer.Add(AChar: WideChar): Boolean;
begin
  Result := FCount < MostScanChars;
  if Result then
  begin
    FChars[FCount] := AChar;
    Inc(FCount);
  end;
end;

procedure TScanBuffer.Wipe;
begin
  FillChar(FChars, FCount * SizeOf(WideChar), 0);
  FCount := 0;
end;

function TScanBuffer.Text: string;
begin
  SetString(Result, PWideChar(@FChars[0]), FCount);
end;

function TScanBuffer.IsWiped: Boolean;
begin
  Result := FCount = 0;
  for var I := 0 to High(FChars) do
    if FChars[I] <> #0 then
      Exit(False);
end;

{$ENDREGION}

{$REGION 'TAltCode'}

procedure TAltCode.Clear;
begin
  FValue := 0;
  FDigits := 0;
  FHex := False;
end;

procedure TAltCode.Key(AVirtualKey, AScanCode: Word; AExtended: Boolean);
begin
  { without Num Lock the digits come as the arrows: the scan code says which }
  var Digit := if AExtended then -1 else Pos(Char(AScanCode and $FF), #$52#$4F#$50#$51#$4B#$4C#$4D#$47#$48#$49) - 1;
  if (AVirtualKey = VK_ADD) and (FDigits = 0) then
  begin
    FHex := True;
    Exit;
  end;
  if FHex and (Digit < 0) and (AVirtualKey in [Ord('0')..Ord('9'), Ord('A')..Ord('F')]) then
    Digit := StrToInt('$' + Char(AVirtualKey));
  if (Digit < 0) or (FDigits >= 6) then
    Exit;
  FValue := FValue * (if FHex then 16 else 10) + Digit;
  Inc(FDigits);
end;

{ two bytes at once are the Korean code page's }
function TAltCode.Take: WideChar;
begin
  Result := if FDigits > 0 then WideChar(Word(FValue)) else #0;
  if not FHex and (FValue >= $8100) and (FValue <= $FEFE) then
  begin
    var Pair := BarcodeTextOf([Byte(FValue shr 8), Byte(FValue)]);
    if Length(Pair) = 1 then
      Result := Pair[1];
  end;
  Clear;
end;

{$ENDREGION}

{$REGION 'TKeyScanJudge'}

constructor TKeyScanJudge.Create;
begin
  inherited;
  FBuffer := TScanBuffer.Create;
  FKeyInterval := 50;
  FMinLength := 4;
  FEndKeys := [bekEnter, bekTab];
  FIgnoreCapsLock := True;
end;

destructor TKeyScanJudge.Destroy;
begin
  WipeHeld;
  FBuffer.Free;
  inherited;
end;

procedure TKeyScanJudge.Hold(const AKey: TKeyStroke);
begin
  FHeld[FHeldCount] := AKey;
  Inc(FHeldCount);
end;

procedure TKeyScanJudge.WipeHeld;
begin
  FillChar(FHeld, SizeOf(FHeld), 0);
  FHeldCount := 0;
end;

function TKeyScanJudge.Pending: Boolean;
begin
  Result := FPhase <> phIdle;
end;

function TKeyScanJudge.IsWiped: Boolean;
begin
  Result := (FHeldCount = 0) and FBuffer.IsWiped;
  var Bytes := PByte(@FHeld[0]);
  for var I := 0 to SizeOf(FHeld) - 1 do
    if Bytes[I] <> 0 then
      Exit(False);
end;

procedure TKeyScanJudge.Reset;
begin
  FPhase := phIdle;
  FBuffer.Wipe;
  FPrefixSeen := 0;
  FLeftInField := False;
  FAlt := False;
  FAltCode.Clear;
  if FHeldCount = 0 then
    Exit;

  var Back: TArray<TKeyStroke>;
  SetLength(Back, FHeldCount);
  Move(FHeld[0], Back[0], FHeldCount * SizeOf(TKeyStroke));
  WipeHeld;
  try
    if Assigned(FOnGiveBack) then
      FOnGiveBack(Back);
  finally
    FillChar(Back[0], Length(Back) * SizeOf(TKeyStroke), 0);
  end;
end;

procedure TKeyScanJudge.TakeHeld;
begin
  for var I := 0 to FHeldCount - 1 do
    FDown[FHeld[I].ScanCode] := FHeld[I].IsDown and not IsModifier(FHeld[I].VirtualKey);
  WipeHeld;
end;

{ no scan: the held keys go back, and AKey after them, in the order they were typed }
function TKeyScanJudge.GiveBackWith(const AKey: TKeyStroke): TKeyVerdict;
begin
  Result := if FHeldCount > 0 then kvHold else kvPass;
  if Result = kvHold then
    Hold(AKey);
  Reset;
end;

procedure TKeyScanJudge.Finish;
begin
  var Text := FBuffer.Text;
  var Left := FLeftInField;
  TakeHeld;
  Reset;
  FJustEnded := True;
  if Assigned(FOnScan) and (Text <> '') then
    FOnScan(WithBytesRead(Text), '', Left);
end;

{ a scan that is certain is given time: the rest of a slow one would go into the control, and its Enter with it }
function TKeyScanJudge.Quiet: Cardinal;
begin
  Result := if FPhase = phScan then Max(FKeyInterval, ScanQuiet) else FKeyInterval;
end;

procedure TKeyScanJudge.Elapsed(ANow: Cardinal);
begin
  if (FPhase = phIdle) or (Integer(ANow - FLastTime) <= Integer(Quiet)) then
    Exit;
  { settled as a scan, and no end key came: the scanner sends none }
  if FPhase = phScan then
    Finish
  else
    Reset;
end;

function TKeyScanJudge.Judge(const AKey: TKeyStroke): TKeyVerdict;
begin
  { by the messages' own times: a program that was busy sees them late, but as they were typed }
  var Late := Integer(AKey.Time - FLastTime) > Integer(Quiet);
  if (FPhase = phScan) and Late then
    Finish;

  if not AKey.IsDown and FDown[AKey.ScanCode] then
  begin
    FDown[AKey.ScanCode] := False;
    Exit(kvTake);
  end;

  if FJustEnded and AKey.IsDown and not IsModifier(AKey.VirtualKey) then
  begin
    FJustEnded := False;
    if (FPhase = phIdle) and not Late and (EndOf(AKey.VirtualKey, AKey.Control, [bekEnter, bekTab]) <> []) then
    begin
      FLastTime := AKey.Time;
      FJustEnded := True;
      FDown[AKey.ScanCode] := True;
      Exit(kvTake);
    end;
  end;

  if (AKey.Message = WM_SYSKEYDOWN) or (AKey.Message = WM_SYSKEYUP) or (AKey.VirtualKey = VK_MENU) then
    if FAlt or not Late and ((FPhase = phScan) or (FPhase = phPrefix) and (FPrefixSeen = Length(FPrefix))) then
      Exit(WithAlt(AKey))
    else
      { a menu's key, a person's }
      Exit(GiveBackWith(AKey));
  if (FPhase <> phIdle) and Late then
  begin
    { nothing was held: this key may begin another run }
    if FHeldCount > 0 then
      Exit(GiveBackWith(AKey));
    Reset;
  end;

  var Character: WideChar := #0;
  if AKey.IsDown and not IsModifier(AKey.VirtualKey) then
    Character := CharOfKey(AKey.VirtualKey, AKey.ScanCode and $FF, AKey.Shift, AKey.Control,
      not FIgnoreCapsLock and Odd(GetKeyState(VK_CAPITAL)), FLayout);

  Result := if FPhase = phIdle then Begins(AKey, Character) else Continues(AKey, Character);
end;

{ within a scan: Alt, the digits of a code, and Alt let go }
function TKeyScanJudge.WithAlt(const AKey: TKeyStroke): TKeyVerdict;
begin
  if (FPhase <> phScan) and (FHeldCount = MostHeld) then
    Exit(GiveBackWith(AKey));

  FLastTime := AKey.Time;
  var Character: WideChar := #0;
  if AKey.VirtualKey <> VK_MENU then
  begin
    if AKey.IsDown then
      FAltCode.Key(AKey.VirtualKey, AKey.ScanCode and $FF, AKey.ScanCode and $100 <> 0);
  end
  else if not AKey.IsDown then
  begin
    FAlt := False;
    Character := FAltCode.Take;
  end
  else if not FAlt then
  begin
    FAlt := True;
    FAltCode.Clear;
  end;

  if Character <> #0 then
    FBuffer.Add(Character);
  if FPhase = phScan then
    Exit(kvTake);
  Hold(AKey);
  Result := kvHold;
  { not with Alt down: its release would be somebody else's }
  if not FAlt then
    SettleWhenLong;
end;

procedure TKeyScanJudge.SettleWhenLong;
begin
  if FBuffer.Count >= (if FPhase = phPrefix then FMinLength else Max(FMinLength, CertainLength)) then
  begin
    TakeHeld;
    FPhase := phScan;
  end;
end;

function TKeyScanJudge.Begins(const AKey: TKeyStroke; AChar: WideChar): TKeyVerdict;
begin
  Result := kvPass;
  if (AChar = #0) or AKey.IsRepeat then
    Exit;

  if (FPrefix <> '') and (AChar = FPrefix[1]) then
  begin
    FPhase := phPrefix;
    FPrefixSeen := 1;
  end
  else if FGuessBySpeed and (AChar >= ' ') then
  begin
    FPhase := phFast;
    FBuffer.Add(AChar);
    { a key given back is a posted one, and the input method does not see those: Korean would come back as English. So
      while it is on, a run goes on into the control and is only counted }
    FLeftInField := AKey.InputMethodOn;
  end
  else
    Exit;

  FLastTime := AKey.Time;
  if not FLeftInField then
  begin
    Hold(AKey);
    Result := kvHold;
  end;
end;

function TKeyScanJudge.Continues(const AKey: TKeyStroke; AChar: WideChar): TKeyVerdict;
begin
  FLastTime := AKey.Time;

  { releases, and Shift: in their place among what is held. A scan's releases were taken before }
  if not AKey.IsDown or IsModifier(AKey.VirtualKey) then
  begin
    if (FPhase = phScan) or FLeftInField then
      Exit(kvPass);
    if FHeldCount = MostHeld then
      Exit(GiveBackWith(AKey));
    Hold(AKey);
    Exit(kvHold);
  end;

  if FPhase = phScan then
  begin
    FDown[AKey.ScanCode] := True;
    if EndOf(AKey.VirtualKey, AKey.Control, FEndKeys) <> [] then
      Finish
    else if (AChar <> #0) and not AKey.IsRepeat then
      { a longer text than any barcode holds is cut }
      FBuffer.Add(AChar);
    Exit(kvTake);
  end;

  if AKey.IsRepeat or (AChar = #0) or (FHeldCount = MostHeld) or
    (FPhase = phFast) and (AKey.InputMethodOn <> FLeftInField) then
    Exit(GiveBackWith(AKey));

  if FPrefixSeen < Length(FPrefix) * Ord(FPhase = phPrefix) then
  begin
    if AChar <> FPrefix[FPrefixSeen + 1] then
      Exit(GiveBackWith(AKey));
    Inc(FPrefixSeen);
  end
  else if EndOf(AKey.VirtualKey, AKey.Control, FEndKeys) <> [] then
  begin
    if FBuffer.Count < FMinLength then
      Exit(GiveBackWith(AKey));
    FDown[AKey.ScanCode] := True;
    Finish;
    Exit(kvTake);
  end
  else if (FPhase = phFast) and (AChar < ' ') then
    Exit(GiveBackWith(AKey))
  else
    FBuffer.Add(AChar);

  Result := kvPass;
  if not FLeftInField then
  begin
    Hold(AKey);
    Result := kvHold;
  end;

  { settled: the rest is taken as it comes }
  SettleWhenLong;
end;

{$ENDREGION}

{$REGION 'TDeviceScan'}

constructor TDeviceScan.Create(const ADevice: string);
begin
  inherited Create;
  FDevice := ADevice;
  FBuffer := TScanBuffer.Create;
  FEndKeys := [bekEnter, bekTab];
  FIgnoreCapsLock := True;
end;

destructor TDeviceScan.Destroy;
begin
  FBuffer.Free;
  inherited;
end;

function TDeviceScan.Pending: Boolean;
begin
  Result := FBuffer.Count > 0;
end;

function TDeviceScan.IsWiped: Boolean;
begin
  Result := FBuffer.IsWiped;
end;

procedure TDeviceScan.Wipe;
begin
  FBuffer.Wipe;
  FAltCode.Clear;
end;

procedure TDeviceScan.Finish(AEndedBy: TBarcodeEndKeys);
begin
  { a carriage return and a line feed: the second ends nothing }
  if FBuffer.Count = 0 then
    Exit;
  var Text := WithBytesRead(FBuffer.Text);
  Wipe;
  FEndedBy := AEndedBy;
  if Assigned(FOnScan) then
    FOnScan(Text, FDevice, False);
end;

procedure TDeviceScan.Elapsed(ANow: Cardinal);
begin
  if Pending and (Integer(ANow - FLastTime) > (if FEndedBy = [] then ScanQuiet else LongScanQuiet)) then
    Finish([]);
end;

procedure TDeviceScan.Key(const AKey: TRawKey; ATime: Cardinal);
begin
  { the program was busy, and the clock was not looked at between two scans }
  Elapsed(ATime);
  FLastTime := ATime;
  case AKey.VirtualKey of
    VK_SHIFT, VK_LSHIFT, VK_RSHIFT:
      begin
        { Raw Input tells a pressed arrow of the number pad with a Shift of its own (E0 2A): not a Shift }
        if not AKey.Extended then
          FShift := not AKey.IsUp;
        Exit;
      end;
    VK_CONTROL, VK_LCONTROL, VK_RCONTROL:
      begin
        FControl := not AKey.IsUp;
        Exit;
      end;
    VK_MENU, VK_LMENU, VK_RMENU:
      begin
        if FAlt and AKey.IsUp then
        begin
          var Coded := FAltCode.Take;
          if Coded <> #0 then
            FBuffer.Add(Coded);
        end;
        if not FAlt then
          FAltCode.Clear;
        FAlt := not AKey.IsUp;
        Exit;
      end;
  end;
  if AKey.IsUp then
    Exit;

  if FAlt then
  begin
    FAltCode.Key(AKey.VirtualKey, AKey.ScanCode, AKey.Extended);
    Exit;
  end;

  var Ending := EndOf(AKey.VirtualKey, FControl, FEndKeys);
  if Ending <> [] then
    Finish(Ending)
  else
  begin
    var Character := CharOfKey(AKey.VirtualKey, AKey.ScanCode, FShift, FControl,
      not FIgnoreCapsLock and Odd(GetKeyState(VK_CAPITAL)), FLayout);
    if Character <> #0 then
      FBuffer.Add(Character);
  end;
end;

{$ENDREGION}

{$REGION 'TScannerKeys, TKeyLearner'}

const
  EndKeyNames: array[TBarcodeEndKey] of string = ('enter', 'tab');

function TScannerKeys.AsText: string;
begin
  if not Found then
    Exit('');
  var Json := TJsonObject.Create;
  try
    Json.S['device'] := Device;
    Json.S['prefix'] := Prefix;
    Json.S['suffix'] := Suffix;
    Json.B['aim'] := ReadAim;
    for var EndKey := Low(TBarcodeEndKey) to High(TBarcodeEndKey) do
      if EndKey in EndKeys then
        Json.S['end'] := EndKeyNames[EndKey];
    Json.I['slowest'] := SlowestKey;
    Json.I['interval'] := KeyInterval;
    Result := Json.ToJSON;
  finally
    Json.Free;
  end;
end;

class function TScannerKeys.FromText(const AText: string): TScannerKeys;
begin
  Result := Default(TScannerKeys);
  if AText.Trim = '' then
    Exit;
  var Json: TJsonBaseObject := nil;
  try
    try
      Json := TJsonBaseObject.Parse(AText);
      if not (Json is TJsonObject) or not TJsonObject(Json).Contains('interval') then
        Exit;
      Result.Device := TJsonObject(Json).S['device'];
      Result.Prefix := TJsonObject(Json).S['prefix'];
      Result.Suffix := TJsonObject(Json).S['suffix'];
      Result.ReadAim := TJsonObject(Json).B['aim'];
      for var EndKey := Low(TBarcodeEndKey) to High(TBarcodeEndKey) do
        if TJsonObject(Json).S['end'] = EndKeyNames[EndKey] then
          Include(Result.EndKeys, EndKey);
      Result.SlowestKey := TJsonObject(Json).I['slowest'];
      Result.KeyInterval := TJsonObject(Json).I['interval'];
      Result.Found := True;
    finally
      Json.Free;
    end;
  except
    { a settings file somebody has changed: as if nothing had been learned }
    on EJsonException do
      Result := Default(TScannerKeys);
  end;
end;

const
  { no person types so many keys, one after another, so fast }
  FastKey = 50;
  FewestKeys = 4;
  { without an end key a few quick strokes of a person look the same: twice as many are asked for }
  FewestKeysWithoutEnd = 8;

constructor TKeyLearner.Create(const AKnownText: string);
begin
  inherited Create;
  FKnownText := AKnownText;
  FScan := TDeviceScan.Create('');
  FScan.OnScan := Scanned;
end;

destructor TKeyLearner.Destroy;
begin
  FScan.Free;
  inherited;
end;

function TKeyLearner.IsWiped: Boolean;
begin
  Result := FScan.IsWiped;
end;

procedure TKeyLearner.Restart(const ADevice: string);
begin
  { with whatever Shift was down on the other keyboard }
  FScan.Free;
  FScan := TDeviceScan.Create(ADevice);
  FScan.OnScan := Scanned;
  FCount := 0;
  FSlowest := 0;
  FSlowestPress := 0;
end;

function TKeyLearner.Key(const ADevice: string; const AKey: TRawKey; ATime: Cardinal): Boolean;
begin
  if (ADevice <> FScan.Device) or (Integer(ATime - FLastTime) > ScanQuiet) then
    Restart(ADevice)
  else if FCount > 0 then
    FSlowest := Max(FSlowest, ATime - FLastTime);
  FLastTime := ATime;

  if not AKey.IsUp and not IsModifier(AKey.VirtualKey) then
  begin
    if FCount > 0 then
      FSlowestPress := Max(FSlowestPress, ATime - FLastPress);
    FLastPress := ATime;
    Inc(FCount);
  end;
  FScan.Key(AKey, ATime);
  Result := FFound.Found;
end;

function TKeyLearner.Elapsed(ANow: Cardinal): Boolean;
begin
  FScan.Elapsed(ANow);
  Result := FFound.Found;
end;

procedure TKeyLearner.Scanned(const AText, ADevice: string; ALeftInField: Boolean);
begin
  var EndKeys := FScan.EndedBy;
  var Fewest := if EndKeys = [] then FewestKeysWithoutEnd else FewestKeys;
  var Before := '';
  var After := '';
  if FKnownText <> '' then
  begin
    var Place := Pos(FKnownText, AText);
    if Place = 0 then
      Exit;
    Before := Copy(AText, 1, Place - 1);
    After := Copy(AText, Place + Length(FKnownText), MaxInt);
  end
  else
  begin
    { a character may take several keys (Alt codes): it is those that are fast }
    if (Length(AText) < Fewest) or (FSlowestPress > FastKey) then
      Exit;
    var First := 1;
    while (First <= Length(AText)) and (AText[First] < ' ') do
      Inc(First);
    Before := Copy(AText, 1, First - 1);
    var Rest := Copy(AText, First, MaxInt);
    if TakeAimIdentifier(Rest) <> bkUnknown then
      Before := Before + Copy(AText, First, 3);
    var Last := Length(AText);
    while (Last > First) and (AText[Last] < ' ') do
      Dec(Last);
    After := Copy(AText, Last + 1, MaxInt);
  end;

  FFound := Default(TScannerKeys);
  FFound.Found := True;
  FFound.Device := ADevice;
  FFound.EndKeys := EndKeys;
  FFound.Suffix := After;
  if Length(Before) >= 3 then
  begin
    var Aim := Copy(Before, Length(Before) - 2, 3);
    if TakeAimIdentifier(Aim) <> bkUnknown then
    begin
      FFound.ReadAim := True;
      SetLength(Before, Length(Before) - 3);
    end;
  end;
  FFound.Prefix := Before;
  FFound.SlowestKey := FSlowest;
  FFound.KeyInterval := EnsureRange(2 * FSlowest, FastKey, 2 * ScanQuiet);
end;

{$ENDREGION}

end.
