{ Vcl.BarcodeKeys: the decision, with keys and times as a test makes them. }
unit BarcodeKeysTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  Winapi.Windows,
  System.Barcode.Scan,
  Vcl.BarcodeKeys;
{$ENDREGION}

type
  TBarcodeKeysTests = class(TTestCase)
  strict private
    FJudge: TKeyScanJudge;
    FTime: Cardinal;
    FShift: Boolean;
    FComposing: Boolean;
    { what reached the control: the characters of the presses that passed or came back, '<' for Enter }
    FTyped: string;
    FScans: string;
    FLeft: Boolean;
    FReleases: Integer;
    procedure GivenBack(const AKeys: TArray<TKeyStroke>);
    procedure Scanned(const AText, ADevice: string; ALeftInField: Boolean);
    procedure Arrived(const AKey: TKeyStroke);
    procedure Stroke(AVirtualKey: Word; AUp: Boolean; ARepeat: Boolean = False);
    procedure TypeText(const AText: string; AGap: Cardinal);
    procedure AltStroke(AVirtualKey: Word; AUp: Boolean);
    procedure AltText(const ADigits: string);
    procedure Pause(AMilliseconds: Cardinal);
    procedure CheckSettled(const ATyped, AScans, AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Typing_PassesUntouched;
    procedure Prefix_ScanIsTaken;
    procedure Prefix_WithoutEndKey;
    procedure Prefix_ControlCharacterAndSeveral;
    procedure Prefix_TypedByAPersonComesBack;
    procedure Prefix_HeldDownIsNoScan;
    procedure Prefix_InOrderWhenLate;
    procedure Prefix_ShortIsNoScan;
    procedure Prefix_PersonAfterAScan;
    procedure Speed_OffByDefault;
    procedure Speed_FastIsAScan;
    procedure Speed_PersonIsNot;
    procedure Speed_WhileComposing;
    procedure Speed_LongWithoutEnd;
    procedure Kept_NothingAfterEveryKey;
    procedure Device_ReadsShiftAndControl;
    procedure Device_AltCodes;
    procedure Device_WithoutEndKey;
    procedure Device_KoreanInAQrCode;
    procedure Device_CarriageReturnAndLineFeed;
    procedure Device_SlowOne;
    procedure Device_TwoWhileBusy;
    procedure Layout_American;
    procedure Prefix_AltCodes;
    procedure Prefix_SlowOnceItIsCertain;
    procedure Prefix_LineFeedAfterEnter;
    procedure Prefix_AltOfAPersonPasses;
    procedure Learner_ScannerNotPerson;
    procedure Learner_PrefixAndAim;
    procedure Learner_KnownText;
    procedure Found_AsTextAndBack;
  end;

implementation

procedure TBarcodeKeysTests.SetUp;
begin
  FJudge := TKeyScanJudge.Create;
  FJudge.OnGiveBack := GivenBack;
  FJudge.OnScan := Scanned;
  FTime := $FFFFFF00;   { the clock turns over during the tests, as it does every 49 days }
  FShift := False;
  FComposing := False;
  FTyped := '';
  FScans := '';
  FLeft := False;
  FReleases := 0;
end;

procedure TBarcodeKeysTests.TearDown;
begin
  FreeAndNil(FJudge);
end;

procedure TBarcodeKeysTests.Arrived(const AKey: TKeyStroke);
begin
  if not AKey.IsDown then
  begin
    Inc(FReleases);
    Exit;
  end;
  case AKey.VirtualKey of
    VK_SHIFT, VK_CONTROL: ;
    VK_RETURN: FTyped := FTyped + '<';
  else
    FTyped := FTyped + CharOfKey(AKey.VirtualKey, AKey.ScanCode, AKey.Shift, AKey.Control, False);
  end;
end;

procedure TBarcodeKeysTests.GivenBack(const AKeys: TArray<TKeyStroke>);
begin
  for var Key in AKeys do
    Arrived(Key);
end;

procedure TBarcodeKeysTests.Scanned(const AText, ADevice: string; ALeftInField: Boolean);
begin
  FScans := FScans + '[' + AText + ']';
  FLeft := ALeftInField;
end;

procedure TBarcodeKeysTests.Stroke(AVirtualKey: Word; AUp, ARepeat: Boolean);
begin
  var Key := Default(TKeyStroke);
  Key.Message := if AUp then WM_KEYUP else WM_KEYDOWN;
  Key.VirtualKey := AVirtualKey;
  Key.Data := LPARAM(MapVirtualKeyW(AVirtualKey, MAPVK_VK_TO_VSC)) shl 16 or 1;
  if ARepeat or AUp then
    Key.Data := Key.Data or (1 shl 30);
  Key.Time := FTime;
  Key.Shift := FShift;
  Key.InputMethodOn := FComposing;
  if FJudge.Judge(Key) = kvPass then
    Arrived(Key);
end;

{ '<' is Enter; a capital comes with Shift, as a scanner and a person type it }
procedure TBarcodeKeysTests.TypeText(const AText: string; AGap: Cardinal);
begin
  for var I := 1 to Length(AText) do
  begin
    var Code := VkKeyScanW(AText[I]);
    var Shifted := (AText[I] <> '<') and (Hi(Word(Code)) and 1 <> 0);
    var Key: Word := if AText[I] = '<' then VK_RETURN else Lo(Word(Code));
    if Shifted then
    begin
      FShift := True;
      Stroke(VK_SHIFT, False);
    end;
    Stroke(Key, False);
    Stroke(Key, True);
    if Shifted then
    begin
      FShift := False;
      Stroke(VK_SHIFT, True);
    end;
    Inc(FTime, AGap);
  end;
end;

procedure TBarcodeKeysTests.Pause(AMilliseconds: Cardinal);
begin
  Inc(FTime, AMilliseconds);
  FJudge.Elapsed(FTime);
end;

procedure TBarcodeKeysTests.CheckSettled(const ATyped, AScans, AWhat: string);
begin
  Pause(1000);
  Chk.AreEqual(ATyped, FTyped, AWhat + ': in the control');
  Chk.AreEqual(AScans, FScans, AWhat + ': scanned');
  Chk.IsFalse(FJudge.Pending, AWhat + ': settled');
  Chk.IsTrue(FJudge.IsWiped, AWhat + ': nothing is kept');
end;

procedure TBarcodeKeysTests.Typing_PassesUntouched;
begin
  FJudge.Prefix := '~';
  TypeText('Hello World 123<', 5);
  Chk.AreEqual(16 + 2, FReleases, 'every release, and those of Shift');
  CheckSettled('Hello World 123<', '', 'typing');
end;

procedure TBarcodeKeysTests.Prefix_ScanIsTaken;
begin
  FJudge.Prefix := '~';
  TypeText('ab', 120);
  TypeText('~8801234567893<', 8);
  TypeText('~Lot-7a<', 8);
  TypeText('cd', 120);
  CheckSettled('abcd', '[8801234567893][Lot-7a]', 'a scan between typing');
end;

procedure TBarcodeKeysTests.Prefix_WithoutEndKey;
begin
  FJudge.Prefix := '~';
  TypeText('~880123', 8);
  Chk.AreEqual('', FScans, 'not yet');
  CheckSettled('', '[880123]', 'a pause ends it');
end;

procedure TBarcodeKeysTests.Prefix_ControlCharacterAndSeveral;
begin
  FJudge.Prefix := '~%';
  TypeText('~%12345<', 8);
  TypeText('~12345<', 8);
  CheckSettled('~12345<', '[12345]', 'both characters');
end;

procedure TBarcodeKeysTests.Prefix_TypedByAPersonComesBack;
begin
  FJudge.Prefix := '~';
  TypeText('a~', 5);
  Chk.AreEqual('a', FTyped, 'held for now');
  Pause(60);
  Chk.AreEqual('a~', FTyped, 'and given back');
  TypeText('/x<', 150);
  CheckSettled('a~/x<', '', 'a path');
end;

procedure TBarcodeKeysTests.Prefix_HeldDownIsNoScan;
begin
  FJudge.Prefix := '-';
  Stroke(VK_OEM_MINUS, False);
  for var I := 1 to 12 do
  begin
    Inc(FTime, 33);
    Stroke(VK_OEM_MINUS, False, True);
  end;
  Stroke(VK_OEM_MINUS, True);
  CheckSettled(StringOfChar('-', 13), '', 'a line of dashes');
end;

{ the program was busy: the next key comes before the clock was looked at }
procedure TBarcodeKeysTests.Prefix_InOrderWhenLate;
begin
  FJudge.Prefix := '~';
  TypeText('~ab', 200);
  CheckSettled('~ab', '', 'in order');
end;

procedure TBarcodeKeysTests.Prefix_ShortIsNoScan;
begin
  FJudge.Prefix := '~';
  TypeText('~12<', 8);
  CheckSettled('~12<', '', 'two characters');
end;

{ no Enter was sent, and the person goes on typing }
procedure TBarcodeKeysTests.Prefix_PersonAfterAScan;
begin
  FJudge.Prefix := '~';
  TypeText('~880123', 8);
  Inc(FTime, 300);
  TypeText('ok', 100);
  CheckSettled('ok', '[880123]', 'the next key is a person''s');
end;

procedure TBarcodeKeysTests.Speed_OffByDefault;
begin
  TypeText('8801234567893<', 8);
  CheckSettled('8801234567893<', '', 'no guess unless asked');
end;

procedure TBarcodeKeysTests.Speed_FastIsAScan;
begin
  FJudge.GuessBySpeed := True;
  TypeText('8801234567893<', 8);
  CheckSettled('', '[8801234567893]', 'by its speed');
end;

procedure TBarcodeKeysTests.Speed_PersonIsNot;
begin
  FJudge.GuessBySpeed := True;
  TypeText('Hello World<', 120);
  { a roll over three keys, and Enter after it }
  TypeText('the', 25);
  Inc(FTime, 90);
  TypeText('<', 100);
  CheckSettled('Hello World<the<', '', 'a person');
end;

procedure TBarcodeKeysTests.Speed_WhileComposing;
begin
  FJudge.GuessBySpeed := True;
  FComposing := True;
  TypeText('ABC12345<', 8);
  Chk.IsTrue(FLeft, 'said to be in the control');
  CheckSettled('ABC12345', '[ABC12345]', 'told of, its Enter taken');
end;

procedure TBarcodeKeysTests.Speed_LongWithoutEnd;
begin
  FJudge.GuessBySpeed := True;
  var Long := '01088012345678931726123110LOT4711';
  TypeText(Long, 8);
  CheckSettled('', '[' + Long + ']', 'longer than a person can');
end;

{ what is held is a scan that may be; when it is settled the memory is zeros. Passwords among them }
procedure TBarcodeKeysTests.Kept_NothingAfterEveryKey;
begin
  FJudge.Prefix := '~';
  for var Letter in 'pA5s-word!' do
  begin
    TypeText(Letter, 5);
    Chk.IsTrue(FJudge.IsWiped, 'after ' + Letter);
  end;
  TypeText('~1', 5);
  Chk.IsFalse(FJudge.IsWiped, 'held');
  Pause(60);
  Chk.IsTrue(FJudge.IsWiped, 'given back');

  FJudge.GuessBySpeed := True;
  TypeText('secret', 20);
  Chk.IsFalse(FJudge.IsWiped, 'held');
  Pause(60);
  Chk.IsTrue(FJudge.IsWiped, 'given back');
  TypeText('880123456789<', 8);
  Chk.IsTrue(FJudge.IsWiped, 'after a scan');
  CheckSettled('pA5s-word!~1secret', '[880123456789]', 'all of it');
end;

function Raw(AVirtualKey: Word; AUp: Boolean): TRawKey;
begin
  Result := Default(TRawKey);
  Result.VirtualKey := AVirtualKey;
  Result.ScanCode := MapVirtualKeyW(AVirtualKey, MAPVK_VK_TO_VSC);
  Result.IsUp := AUp;
end;

procedure TBarcodeKeysTests.Device_ReadsShiftAndControl;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    Device.Key(Raw(VK_SHIFT, False), 1);
    Device.Key(Raw(Ord('A'), False), 2);
    Device.Key(Raw(Ord('A'), True), 3);
    Device.Key(Raw(VK_SHIFT, True), 4);
    Device.Key(Raw(Ord('A'), False), 5);
    { Ctrl+] is GS, between the fields of a GS1 code }
    Device.Key(Raw(VK_CONTROL, False), 6);
    Device.Key(Raw(VK_OEM_6, False), 7);
    Device.Key(Raw(VK_CONTROL, True), 8);
    Device.Key(Raw(Ord('1'), False), 9);
    Chk.IsFalse(Device.IsWiped, 'under way');
    Device.Key(Raw(VK_RETURN, False), 10);
    Chk.AreEqual('[Aa'#29'1]', FScans, 'the text');
    Chk.IsTrue(Device.IsWiped, 'nothing is kept');
  finally
    Device.Free;
  end;
end;

procedure AltCode(ADevice: TDeviceScan; const ADigits: string);
begin
  ADevice.Key(Raw(VK_MENU, False), 1);
  for var Digit in ADigits do
    ADevice.Key(Raw(if Digit = '+' then VK_ADD else if Digit >= 'A' then Ord(Digit) else VK_NUMPAD0 + Ord(Digit) - Ord('0'),
      False), 1);
  ADevice.Key(Raw(VK_MENU, True), 1);
end;

procedure TBarcodeKeysTests.Device_AltCodes;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    AltCode(Device, '065');
    AltCode(Device, '0066');
    { the code page's two bytes of the letter GA, and its Unicode }
    AltCode(Device, '45217');
    AltCode(Device, '+AC00');
    Device.Key(Raw(VK_RETURN, False), 2);
    Chk.AreEqual('[AB가가]', FScans, 'by their codes');
  finally
    Device.Free;
  end;
end;

{ each byte as an Alt code of its own, as a scanner sends what it does not know }
procedure TBarcodeKeysTests.Device_KoreanInAQrCode;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    for var Code in TEncoding.UTF8.GetBytes('한글A') do
      AltCode(Device, '0' + IntToStr(Code));
    Device.Key(Raw(VK_RETURN, False), 2);
    for var Code in TBytes([$B0, $A1]) do
      AltCode(Device, IntToStr(Code));
    Device.Key(Raw(VK_RETURN, False), 2);
    { an accented letter alone is no byte of anything }
    AltCode(Device, '0233');
    Device.Key(Raw(Ord('A'), False), 2);
    Device.Key(Raw(VK_RETURN, False), 2);
    Chk.AreEqual('[한글A][가][' + #$E9 + 'a]', FScans, 'UTF-8, the Korean code page, neither');
  finally
    Device.Free;
  end;
end;

procedure TBarcodeKeysTests.Device_CarriageReturnAndLineFeed;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    for var I := 1 to 2 do
    begin
      Device.Key(Raw(Ord('7'), False), 1);
      Device.Key(Raw(VK_RETURN, False), 2);
      Device.Key(Raw(VK_CONTROL, False), 3);
      Device.Key(Raw(Ord('J'), False), 4);
      Device.Key(Raw(VK_CONTROL, True), 5);
    end;
    Chk.AreEqual('[7][7]', FScans, 'one end each');
  finally
    Device.Free;
  end;
end;

{ a wireless one that pauses in the middle }
procedure TBarcodeKeysTests.Device_SlowOne;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    var Time: Cardinal := 1000;
    for var I := 1 to 2 do
    begin
      for var Digit in '123' do
      begin
        Inc(Time, if I = 1 then 200 else 700);
        Device.Elapsed(Time);
        Device.Key(Raw(Ord(Digit), False), Time);
      end;
      Device.Key(Raw(VK_RETURN, False), Time + 10);
    end;
    Chk.AreEqual('[123][123]', FScans, 'one that is known to send Enter may take its time');
  finally
    Device.Free;
  end;
end;

{ no end key, and nobody looked at the clock between the two }
procedure TBarcodeKeysTests.Device_TwoWhileBusy;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    Device.Key(Raw(Ord('1'), False), 1000);
    Device.Key(Raw(Ord('2'), False), 1010);
    Device.Key(Raw(Ord('3'), False), 2000);
    Device.Elapsed(3000);
    Chk.AreEqual('[12][3]', FScans, 'by the times of the keys');
  finally
    Device.Free;
  end;
end;

procedure TBarcodeKeysTests.Layout_American;
begin
  { the virtual key of another keyboard for the same place }
  Chk.AreEqual('q', CharOfKey(Ord('A'), $10, False, False, False, slAmerican), 'a French A is an American Q');
  Chk.AreEqual('Q', CharOfKey(Ord('A'), $10, True, False, False, slAmerican), 'with Shift');
  Chk.AreEqual('q', CharOfKey(Ord('A'), $10, True, False, True, slAmerican), 'and Caps Lock');
  Chk.AreEqual('!', CharOfKey(Ord('1'), $02, True, False, True, slAmerican), 'no letter');
  Chk.AreEqual('|', CharOfKey(0, $2B, True, False, False, slAmerican), 'the key before Enter');
  Chk.AreEqual(#29, CharOfKey(0, $1B, False, True, False, slAmerican), 'GS');
  { where Windows' keyboard is the American one or the Korean one, both ways agree on every key }
  if Lo(Word(GetKeyboardLayout(0) shr 16)) in [$09, $12] then
    for var ScanCode := $02 to $35 do
      for var Shifted := False to True do
      begin
        var VirtualKey := MapVirtualKeyW(ScanCode, MAPVK_VSC_TO_VK);
        if CharOfKey(VirtualKey, ScanCode, Shifted, False, False, slWindows) >= ' ' then
          Chk.AreEqual(CharOfKey(VirtualKey, ScanCode, Shifted, False, False, slWindows),
            CharOfKey(VirtualKey, ScanCode, Shifted, False, False, slAmerican), 'scan code ' + IntToStr(ScanCode));
      end;
end;

procedure TBarcodeKeysTests.AltStroke(AVirtualKey: Word; AUp: Boolean);
begin
  var Key := Default(TKeyStroke);
  Key.Message := if AUp then WM_SYSKEYUP else WM_SYSKEYDOWN;
  Key.VirtualKey := AVirtualKey;
  Key.Data := LPARAM(MapVirtualKeyW(AVirtualKey, MAPVK_VK_TO_VSC)) shl 16 or 1;
  Key.Time := FTime;
  if FJudge.Judge(Key) = kvPass then
    Arrived(Key);
end;

procedure TBarcodeKeysTests.AltText(const ADigits: string);
begin
  AltStroke(VK_MENU, False);
  for var Digit in ADigits do
  begin
    AltStroke(VK_NUMPAD0 + Ord(Digit) - Ord('0'), False);
    AltStroke(VK_NUMPAD0 + Ord(Digit) - Ord('0'), True);
  end;
  { Windows ends a code with a plain release }
  Stroke(VK_MENU, True);
end;

procedure TBarcodeKeysTests.Prefix_AltCodes;
begin
  FJudge.Prefix := '~';
  TypeText('~', 5);
  AltText('065');
  AltText('45217');
  TypeText('12', 5);
  AltText('066');
  TypeText('<', 5);
  CheckSettled('', '[A가12B]', 'within a scan');
  Chk.AreEqual(0, FReleases, 'no Alt let go for a menu');
end;

procedure TBarcodeKeysTests.Prefix_SlowOnceItIsCertain;
begin
  FJudge.Prefix := '~';
  TypeText('~1234', 8);
  { it catches its breath }
  Inc(FTime, 180);
  FJudge.Elapsed(FTime);
  TypeText('56<', 8);
  CheckSettled('', '[123456]', 'nothing of its end in the control');
end;

procedure TBarcodeKeysTests.Prefix_LineFeedAfterEnter;
begin
  FJudge.Prefix := '~';
  TypeText('~1234<<', 8);
  Inc(FTime, 300);
  TypeText('<', 8);
  CheckSettled('<', '[1234]', 'the second is of the scan, the third a person''s');
end;

procedure TBarcodeKeysTests.Prefix_AltOfAPersonPasses;
begin
  FJudge.Prefix := '~';
  AltStroke(VK_MENU, False);
  Chk.IsFalse(FJudge.Pending, 'not held');
  AltStroke(Ord('F'), False);
  Chk.IsTrue(FJudge.IsWiped, 'nothing is kept');
end;

procedure TBarcodeKeysTests.Device_WithoutEndKey;
begin
  var Device := TDeviceScan.Create('scanner');
  try
    Device.OnScan := Scanned;
    Device.Key(Raw(Ord('7'), False), 100);
    Device.Elapsed(300);
    Chk.AreEqual('', FScans, 'it may go on');
    Device.Elapsed(351);
    Chk.AreEqual('[7]', FScans, 'a pause; one character is enough of a registered scanner');
  finally
    Device.Free;
  end;
end;

{ presses and releases, AGap between any two; '<' is Enter }
function Feed(ALearner: TKeyLearner; const ADevice, AText: string; AGap: Cardinal; var ATime: Cardinal): Boolean;
begin
  Result := False;
  for var Letter in AText do
  begin
    var IsControl := (Letter < ' ');
    var Key: Word := if Letter = '<' then VK_RETURN else if IsControl then Ord(Letter) + $40 else Lo(Word(VkKeyScanW(Letter)));
    var Shifted := not IsControl and (Letter <> '<') and (Hi(Word(VkKeyScanW(Letter))) and 1 <> 0);
    if IsControl or Shifted then
      Result := ALearner.Key(ADevice, Raw(if IsControl then VK_CONTROL else VK_SHIFT, False), ATime);
    for var Up := False to True do
    begin
      if ALearner.Key(ADevice, Raw(Key, Up), ATime) then
        Exit(True);
      Inc(ATime, AGap);
    end;
    if IsControl or Shifted then
      ALearner.Key(ADevice, Raw(if IsControl then VK_CONTROL else VK_SHIFT, True), ATime);
  end;
end;

procedure TBarcodeKeysTests.Learner_ScannerNotPerson;
begin
  var Learner := TKeyLearner.Create('');
  try
    var Time: Cardinal := 1000;
    Chk.IsFalse(Feed(Learner, 'keyboard', 'qwerty<', 65, Time), 'a person');
    Chk.IsTrue(Learner.IsWiped, 'whose keys are not kept');
    Chk.IsTrue(Feed(Learner, 'scanner', '8801<', 10, Time), 'a scanner');
    Chk.AreEqual('scanner', Learner.Found.Device, 'which');
    Chk.IsTrue(Learner.Found.EndKeys = [bekEnter], 'it sends Enter');
    Chk.AreEqual(10, Learner.Found.SlowestKey, 'its speed');
    Chk.AreEqual(50, Learner.Found.KeyInterval, 'no less than the usual');
    Chk.AreEqual('', Learner.Found.Prefix, 'nothing before');
  finally
    Learner.Free;
  end;

  Learner := TKeyLearner.Create('');
  try
    var Time: Cardinal := 1000;
    Chk.IsFalse(Feed(Learner, 'silent', '88012345', 10, Time), 'it may go on');
    Chk.IsFalse(Learner.Elapsed(Time + 100), 'it still may');
    Chk.IsTrue(Learner.Elapsed(Time + 300), 'one that sends no end key');
    Chk.IsTrue(Learner.Found.EndKeys = [], 'none');
    Chk.AreEqual('silent', Learner.Found.Device, 'which');
    Chk.IsTrue(Learner.IsWiped, 'the barcode is not kept');
  finally
    Learner.Free;
  end;
end;

procedure TBarcodeKeysTests.Learner_PrefixAndAim;
begin
  var Learner := TKeyLearner.Create('');
  try
    var Time: Cardinal := 1000;
    Chk.IsTrue(Feed(Learner, 'scanner', #2']E08801234567893'#3'<', 5, Time), 'a scanner');
    Chk.AreEqual(#2, Learner.Found.Prefix, 'STX before');
    Chk.AreEqual(#3, Learner.Found.Suffix, 'ETX after');
    Chk.IsTrue(Learner.Found.ReadAim, 'the AIM identifier');
  finally
    Learner.Free;
  end;
end;

procedure TBarcodeKeysTests.Learner_KnownText;
begin
  var Learner := TKeyLearner.Create('ABC123');
  try
    var Time: Cardinal := 1000;
    Chk.IsFalse(Feed(Learner, 'scanner', '8801234567893<', 5, Time), 'another barcode');
    { slower than a person: only the text says that it is a scanner }
    Chk.IsTrue(Feed(Learner, 'slow', '%ABC123z<', 60, Time), 'the one that was shown');
    Chk.AreEqual('%', Learner.Found.Prefix, 'before');
    Chk.AreEqual('z', Learner.Found.Suffix, 'after');
    Chk.AreEqual(120, Learner.Found.KeyInterval, 'room for its speed');
  finally
    Learner.Free;
  end;
end;

procedure TBarcodeKeysTests.Found_AsTextAndBack;
begin
  var Found := Default(TScannerKeys);
  Chk.AreEqual('', Found.AsText, 'nothing found, nothing to save');
  Found.Found := True;
  Found.Device := 'VID_0C2E&PID_0B61';
  Found.Prefix := #2;
  Found.Suffix := '"';
  Found.ReadAim := True;
  Found.EndKeys := [bekTab];
  Found.SlowestKey := 12;
  Found.KeyInterval := 60;
  var Back := TScannerKeys.FromText(Found.AsText);
  Chk.IsTrue(Back.Found, 'found');
  Chk.AreEqual(Found.Device, Back.Device, 'device');
  Chk.AreEqual(#2, Back.Prefix, 'prefix');
  Chk.AreEqual('"', Back.Suffix, 'suffix');
  Chk.IsTrue(Back.ReadAim, 'AIM');
  Chk.IsTrue(Back.EndKeys = [bekTab], 'end key');
  Chk.AreEqual(60, Back.KeyInterval, 'interval');
  Chk.IsFalse(TScannerKeys.FromText('').Found, 'empty');
  Chk.IsFalse(TScannerKeys.FromText('{"interval":').Found, 'broken');
  Chk.IsFalse(TScannerKeys.FromText('[1]').Found, 'something else');
end;

initialization
  RegisterTest(TBarcodeKeysTests);

end.
