{ TBarcodeScanner on forms: posted key messages, and a registered scanner's Raw Input told by FeedRawKey. No real input
  is sent, and the tests that have a form run on a desktop of their own.

  What they cannot show: that Raw Input is there before the key's message, and what the Korean input method does with a
  key before the message loop gets it. Here it is given as Windows gives it, as VK_PROCESSKEY. }
unit BarcodeScannerTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  PipePort,
  TcpPeer,
  Winapi.Windows,
  Winapi.Messages,
  System.Barcode.Reader,
  System.Barcode.Scan,
  System.Barcode.Channel,
  System.Barcode.PosScanner,
  Vcl.Forms,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.BarcodeKeys,
  Vcl.BarcodeScanner;
{$ENDREGION}

type
  TBarcodeScannerTests = class(TTestCase)
  private
    FForm: TForm;
    FEdit: TEdit;
    FScanner: TBarcodeScanner;
    FScans: string;
    FLast: TBarcodeScan;
    FAccept: Boolean;
    FPressed: Integer;
    { what the form's OnKeyPress saw }
    FTyped: string;
    FFound: TScannerKeys;
    FStates: Integer;
    FTold: Integer;
    { the keys come from the registered scanner }
    FAsDevice: Boolean;
    { the input method is on: a letter's message is VK_PROCESSKEY }
    FComposing: Boolean;
    function  NewForm(out AEdit: TEdit; out AScanner: TBarcodeScanner): TForm;
    procedure DoScan(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
    procedure DoState(ASender: TObject; AConnection: TBarcodeScanSource);
    procedure WaitScans(const AExpected: string);
    procedure DoPress(ASender: TObject);
    procedure DoFormKeyPress(ASender: TObject; var AKey: Char);
    procedure DoLearned(AFound: TScannerKeys);
    procedure Register(const AId: string);
    procedure Stroke(AVirtualKey: Word; AUp: Boolean);
    procedure TypeText(const AText: string);
    { each key with its character before the next one, as the keyboard's messages come }
    procedure TypeSlowly(const AText: string);
    procedure Pump(AMilliseconds: Cardinal);
  protected
    procedure RunBare; override;
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Registered_ScanIsNotTyped;
    procedure Registered_WhileComposingKorean;
    procedure Preview_FormSeesNoScan;
    procedure Registered_AmongTyping;
    procedure Registered_MessageBoxIsNotAnswered;
    procedure Registered_IntoAPasswordIsStillAScan;
    procedure Prefix_ScanIsNotTyped;
    procedure Prefix_EnterPressesNoButton;
    procedure KeyEntry_ScanEnterDoesNotSave;
    procedure KeyEntry_KeysGivenBackStayInOrder;
    procedure Prefix_OfAPersonComesBack;
    procedure Prefix_PasswordIsLeftAlone;
    procedure Speed_PasswordIsLeftAlone;
    procedure Kept_NothingOfTyping;
    procedure Two_FrontFormHears;
    procedure Two_ModalFormHears;
    procedure DataModule_HearsWhenTheFormHasNone;
    procedure Inactive_IsPlainTyping;
    procedure Affixes_AreTakenOff;
    procedure Aim_GivesTheKind;
    procedure Learn_FindsAndUses;
    procedure Learn_EscapeEndsIt;
    procedure Designing_HearsNothing;
    procedure Serial_ScansCome;
    procedure Serial_SharedByForms;
    procedure Serial_ScannerMayGoWhileTelling;
    procedure Network_BothWays;
    procedure Network_AddressIsChecked;
    procedure Pos_KindAndDevice;
    procedure Pos_IsNotTakenUnasked;
    procedure Devices_AreListed;
    procedure Keyboard_NotPlugged;
  end;

implementation

const
  OnDesktop = 'Registered_ScanIsNotTyped,Registered_WhileComposingKorean,Registered_AmongTyping,' +
    'Registered_MessageBoxIsNotAnswered,Registered_IntoAPasswordIsStillAScan,Prefix_ScanIsNotTyped,' +
    'Prefix_EnterPressesNoButton,KeyEntry_ScanEnterDoesNotSave,' +
    'KeyEntry_KeysGivenBackStayInOrder,Prefix_OfAPersonComesBack,Prefix_PasswordIsLeftAlone,Speed_PasswordIsLeftAlone,' +
    'Kept_NothingOfTyping,Two_FrontFormHears,Two_ModalFormHears,DataModule_HearsWhenTheFormHasNone,' +
    'Inactive_IsPlainTyping,Learn_FindsAndUses,Learn_EscapeEndsIt,Serial_ScansCome,Serial_SharedByForms,' +
    'Serial_ScannerMayGoWhileTelling,Network_BothWays,Pos_KindAndDevice,Pos_IsNotTakenUnasked,Keyboard_NotPlugged';
  DeviceName = '\\?\HID#VID_0C2E&PID_0B61&MI_00#7&1a2b&0&0000#{884b96c3-56ef-11d1-bc8c-00a0c91405dd}';
  DeviceModel = 'VID_0C2E&PID_0B61&MI_00';

type
  TDesignedScanner = class(TBarcodeScanner)
  public
    procedure BeDesigned;
  end;

procedure TDesignedScanner.BeDesigned;
begin
  SetDesigning(True);
end;

procedure TBarcodeScannerTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, OnDesktop) then
    inherited RunBare;
end;

function TBarcodeScannerTests.NewForm(out AEdit: TEdit; out AScanner: TBarcodeScanner): TForm;
begin
  Result := TForm.CreateNew(nil);
  Result.SetBounds(50, 50, 400, 200);
  AEdit := TEdit.Create(Result);
  AEdit.Parent := Result;
  AEdit.SetBounds(10, 10, 300, 28);
  var Button := TButton.Create(Result);
  Button.Parent := Result;
  Button.SetBounds(10, 60, 100, 30);
  Button.Default := True;
  Button.OnClick := DoPress;
  AScanner := TBarcodeScanner.Create(Result);
  AScanner.RefuseSound := False;
  AScanner.OnScan := DoScan;
  Result.Show;
  AEdit.SetFocus;
end;

procedure TBarcodeScannerTests.SetUp;
begin
  FScans := '';
  FLast := Default(TBarcodeScan);
  FAccept := True;
  FPressed := 0;
  FAsDevice := False;
  FComposing := False;
  FFound := Default(TScannerKeys);
  FTold := 0;
  FForm := NewForm(FEdit, FScanner);
  Pump(30);
end;

procedure TBarcodeScannerTests.TearDown;
begin
  TBarcodeScanner.CancelLearn;
  TBarcodeScanner.KeyboardDevices := nil;
  FreeAndNil(FForm);
  ScannerPortClass := nil;
  PosScannerClass := nil;
  Pump(1);
end;

procedure TBarcodeScannerTests.DoScan(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
begin
  var Name := TComponent(ASender).Name;
  FScans := FScans + Name + '[' + AScan.Text + ']';
  FLast := AScan;
  AAccept := FAccept;
end;

procedure TBarcodeScannerTests.DoPress(ASender: TObject);
begin
  Inc(FPressed);
end;

procedure TBarcodeScannerTests.DoFormKeyPress(ASender: TObject; var AKey: Char);
begin
  FTyped := FTyped + (if AKey = #13 then '<' else AKey);
end;

procedure TBarcodeScannerTests.DoLearned(AFound: TScannerKeys);
begin
  FFound := AFound;
  Inc(FTold);
end;

procedure TBarcodeScannerTests.Register(const AId: string);
begin
  TBarcodeScanner.KeyboardDevices := [AId];
end;

procedure TBarcodeScannerTests.Pump(AMilliseconds: Cardinal);
begin
  var EndTime := GetTickCount64 + AMilliseconds;
  repeat
    Application.ProcessMessages;
    CheckSynchronize;
    Sleep(1);
  until GetTickCount64 > EndTime;
end;

procedure TBarcodeScannerTests.Stroke(AVirtualKey: Word; AUp: Boolean);
begin
  var ScanCode := MapVirtualKeyW(AVirtualKey, MAPVK_VK_TO_VSC);
  var Raw := Default(TRawKey);
  Raw.VirtualKey := AVirtualKey;
  Raw.ScanCode := ScanCode;
  Raw.IsUp := AUp;
  FeedRawKey(if FAsDevice then DeviceName else 'keyboard', Raw, GetTickCount);
  var Data := LPARAM(ScanCode) shl 16 or 1;
  if AUp then
    Data := Data or $C0000000;
  var Seen := if FComposing and not AUp and (AVirtualKey in [Ord('A')..Ord('Z')]) then VK_PROCESSKEY else AVirtualKey;
  PostMessageW(GetActiveWindow, if AUp then WM_KEYUP else WM_KEYDOWN, Seen, Data);
end;

{ lower case, digits and '<' for Enter: a posted Shift changes nothing }
procedure TBarcodeScannerTests.TypeText(const AText: string);
begin
  for var Letter in AText do
  begin
    var Key: Word := if Letter = '<' then VK_RETURN else if Letter = #2 then Ord('B') else Lo(Word(VkKeyScanW(Letter)));
    Stroke(Key, False);
    Stroke(Key, True);
  end;
end;

procedure TBarcodeScannerTests.TypeSlowly(const AText: string);
begin
  for var Letter in AText do
  begin
    TypeText(Letter);
    Application.ProcessMessages;
  end;
end;

procedure TBarcodeScannerTests.Registered_ScanIsNotTyped;
begin
  Register(DeviceModel);
  FAsDevice := True;
  TypeText('8801234567893<abc<');
  Pump(50);
  Chk.AreEqual('[8801234567893][abc]', FScans, 'two scans');
  Chk.AreEqual('', FEdit.Text, 'nothing in the control');
  Chk.AreEqual(0, FPressed, 'the default button');
  Chk.AreEqual(DeviceModel, FLast.Device, 'which scanner');
  Chk.IsTrue(ScannerKeepsNothing, 'nothing is kept');
end;

procedure TBarcodeScannerTests.Registered_WhileComposingKorean;
begin
  Register(DeviceModel);
  FAsDevice := True;
  FComposing := True;
  TypeText('lot47a<');
  Pump(50);
  Chk.AreEqual('[lot47a]', FScans, 'as the barcode has it');
  Chk.AreEqual('', FEdit.Text, 'no Korean letter in the control');
end;

{ KeyPreview: a scan the component takes is not typing to the form either; what it gives back comes once }
procedure TBarcodeScannerTests.Preview_FormSeesNoScan;
begin
  FTyped := '';
  FForm.KeyPreview := True;
  FForm.OnKeyPress := DoFormKeyPress;
  FScanner.Prefix := '`';
  TypeText('ab`8801234567893<');
  Pump(50);
  Chk.AreEqual('[8801234567893]', FScans, 'by the prefix');
  Chk.AreEqual('ab', FTyped, 'the typing only');
  TypeText('`c');
  Pump(150);
  Chk.AreEqual('ab`c', FTyped, 'given back, once');
  Chk.AreEqual('ab`c', FEdit.Text);

  Register(DeviceModel);
  FAsDevice := True;
  TypeText('880<');
  Pump(50);
  Chk.AreEqual('ab`c', FTyped, 'a registered scanner''s');
end;

procedure TBarcodeScannerTests.Registered_AmongTyping;
begin
  Register(DeviceModel);
  TypeText('ab');
  FAsDevice := True;
  TypeText('123');
  FAsDevice := False;
  { the person types on while the scanner sends }
  TypeText('c');
  FAsDevice := True;
  TypeText('45<');
  FAsDevice := False;
  TypeText('d');
  Pump(50);
  Chk.AreEqual('[12345]', FScans, 'the scan');
  Chk.AreEqual('abcd', FEdit.Text, 'the typing');
end;

var
  BoxTest: TBarcodeScannerTests;
  BoxTicks: Integer;

procedure ScanIntoTheBox(AWindow: HWND; AMessage: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  Inc(BoxTicks);
  if BoxTicks = 1 then
    BoxTest.TypeText('880<');
  if BoxTicks = 3 then
  begin
    KillTimer(AWindow, AId);
    PostMessageW(GetActiveWindow, WM_COMMAND, IDNO, 0);
  end;
end;

procedure TBarcodeScannerTests.Registered_MessageBoxIsNotAnswered;
begin
  Register(DeviceModel);
  FAsDevice := True;
  { the box has the keyboard before it, and is closed after it }
  BoxTest := Self;
  BoxTicks := 0;
  SetTimer(FForm.Handle, 77, 200, @ScanIntoTheBox);
  var Answer := MessageBoxW(FForm.Handle, 'Delete?', 'Scanned meanwhile', MB_YESNO);
  Pump(30);
  Chk.AreEqual(IDNO, Answer, 'by the test, not by the scan''s Enter');
  Chk.AreEqual('', FScans, 'nobody was there for it');
end;

procedure TBarcodeScannerTests.Registered_IntoAPasswordIsStillAScan;
begin
  Register(DeviceModel);
  FEdit.PasswordChar := '*';
  TypeText('pw1');
  FAsDevice := True;
  TypeText('880123<');
  Pump(50);
  Chk.AreEqual('[880123]', FScans, 'told');
  Chk.AreEqual('pw1', FEdit.Text, 'the password is as it was typed');
end;

procedure TBarcodeScannerTests.Prefix_ScanIsNotTyped;
begin
  FScanner.Prefix := '`';
  TypeText('ab`8801234567893<');
  Pump(50);
  Chk.AreEqual('[8801234567893]', FScans, 'the scan');
  Chk.AreEqual('ab', FEdit.Text, 'the typing');
  Chk.AreEqual('', FLast.Device, 'any keyboard can have sent it');
end;

procedure TBarcodeScannerTests.Prefix_EnterPressesNoButton;
begin
  FScanner.Prefix := '`';
  TypeText('`880123<<');
  Pump(200);
  Chk.AreEqual(0, FPressed, 'a scan''s Enter, and what comes right behind it');
  TypeText('<');
  Pump(50);
  Chk.AreEqual(1, FPressed, 'a person''s');
end;

procedure TBarcodeScannerTests.KeyEntry_ScanEnterDoesNotSave;
begin
  FForm.KeyEntry := keOn;
  FScanner.Prefix := '`';
  TypeText('`880123<<');
  Pump(200);
  Chk.AreEqual('[880123]', FScans);
  Chk.IsTrue(FEdit.Focused, 'a scan taken by the component moves nothing');
  Chk.AreEqual(0, FPressed);

  { a scanner that is not set up types into the only field }
  TypeSlowly('8801234567893<<');
  Chk.AreEqual('[880123]', FScans, 'no scan of the component''s');
  Chk.AreEqual('8801234567893', FEdit.Text);
  Chk.IsFalse(FEdit.Focused, 'on to the button');
  Chk.AreEqual(0, FPressed);

  { and the next scan, onto that button }
  Pump(200);
  TypeSlowly('8801234567893<');
  Chk.AreEqual(0, FPressed);
  Pump(200);
  TypeText('<');
  Pump(50);
  Chk.AreEqual(1, FPressed, 'a person''s');
end;

procedure TBarcodeScannerTests.KeyEntry_KeysGivenBackStayInOrder;
begin
  FForm.KeyEntry := keOn;
  FScanner.Prefix := '`';
  { too short for a scan: kept, then given back, with the Enter }
  TypeText('`ab<');
  Pump(300);
  Chk.AreEqual('', FScans);
  Chk.AreEqual('`ab', FEdit.Text, 'the letters before the Enter');
  Chk.IsFalse(FEdit.Focused, 'then the Enter');
  Chk.AreEqual(0, FPressed);
end;

procedure TBarcodeScannerTests.Prefix_OfAPersonComesBack;
begin
  FScanner.Prefix := '`';
  TypeText('a`');
  Pump(150);
  Chk.AreEqual('a`', FEdit.Text, 'given back');
  TypeText('`b1');
  Pump(150);
  Chk.AreEqual('a``b1', FEdit.Text, 'in order');
  Chk.AreEqual('', FScans, 'no scan');
  Chk.IsTrue(ScannerKeepsNothing, 'nothing is kept');
end;

procedure TBarcodeScannerTests.Prefix_PasswordIsLeftAlone;
begin
  FScanner.Prefix := '`';
  FEdit.PasswordChar := '*';
  TypeText('`12345');
  Pump(5);
  Chk.IsTrue(ScannerKeepsNothing, 'nothing held even for a moment');
  Pump(100);
  Chk.AreEqual('`12345', FEdit.Text, 'typed');
  Chk.AreEqual('', FScans, 'no scan');
end;

procedure TBarcodeScannerTests.Speed_PasswordIsLeftAlone;
begin
  FScanner.GuessBySpeed := True;
  FEdit.PasswordChar := '*';
  TypeText('12345678');
  Pump(5);
  Chk.IsTrue(ScannerKeepsNothing, 'nothing held even for a moment');
  Pump(100);
  Chk.AreEqual('12345678', FEdit.Text, 'typed');

  FEdit.Text := '';
  FEdit.PasswordChar := #0;
  TypeText('12345678<');
  Pump(100);
  Chk.AreEqual('[12345678]', FScans, 'elsewhere it is a scan');
  Chk.AreEqual('', FEdit.Text, 'and not in the control');
end;

procedure TBarcodeScannerTests.Kept_NothingOfTyping;
begin
  Register(DeviceModel);
  FScanner.Prefix := '`';
  for var Letter in 'secret12' do
  begin
    TypeText(Letter);
    Pump(1);
    Chk.IsTrue(ScannerKeepsNothing, 'after ' + Letter);
  end;
  Chk.AreEqual('secret12', FEdit.Text, 'typed');
end;

procedure TBarcodeScannerTests.Two_FrontFormHears;
begin
  FScanner.Name := 'First';
  var Edit: TEdit;
  var Scanner: TBarcodeScanner;
  var Other := NewForm(Edit, Scanner);
  try
    Scanner.Name := 'Second';
    Register(DeviceModel);
    FAsDevice := True;
    Pump(30);
    TypeText('111<');
    Pump(50);
    FForm.BringToFront;
    SetActiveWindow(FForm.Handle);
    Pump(30);
    TypeText('222<');
    Pump(50);
    Chk.AreEqual('Second[111]First[222]', FScans, 'the one in front');
  finally
    Other.Free;
  end;
end;

procedure TBarcodeScannerTests.Two_ModalFormHears;
begin
  FScanner.Name := 'First';
  var Edit: TEdit;
  var Scanner: TBarcodeScanner;
  var Other := NewForm(Edit, Scanner);
  try
    Scanner.Name := 'Second';
    Other.Hide;
    Register(DeviceModel);
    FAsDevice := True;
    TThread.CreateAnonymousThread(
      procedure
      begin
        Sleep(200);
        TThread.Queue(nil,
          procedure
          begin
            TypeText('333<');
          end);
        Sleep(200);
        TThread.Queue(nil,
          procedure
          begin
            Other.ModalResult := mrOk;
          end);
      end).Start;
    Other.ShowModal;
    Chk.AreEqual('Second[333]', FScans, 'the dialog');
  finally
    Other.Free;
  end;
end;

procedure TBarcodeScannerTests.DataModule_HearsWhenTheFormHasNone;
begin
  FScanner.Active := False;
  var Module := TDataModule.CreateNew(nil);
  try
    var Shared := TBarcodeScanner.Create(Module);
    Shared.Name := 'Shared';
    Shared.OnScan := DoScan;
    Register(DeviceModel);
    FAsDevice := True;
    TypeText('444<');
    Pump(50);
    FScanner.Active := True;
    TypeText('555<');
    Pump(50);
    Chk.AreEqual('Shared[444][555]', FScans, 'the form''s own comes first');
  finally
    Module.Free;
  end;
end;

procedure TBarcodeScannerTests.Inactive_IsPlainTyping;
begin
  FScanner.Prefix := '`';
  FScanner.Active := False;
  TypeText('`123');
  Pump(50);
  Chk.AreEqual('`123', FEdit.Text, 'typed');
  FScanner.Active := True;
  FScanner.Connections := [];
  TypeText('`4');
  Pump(50);
  Chk.AreEqual('`123`4', FEdit.Text, 'not of keyboards');
end;

function ScanOf(const AText, ADevice: string): TBarcodeScan;
begin
  Result := Default(TBarcodeScan);
  Result.Text := AText;
  Result.Device := ADevice;
end;

procedure TBarcodeScannerTests.Affixes_AreTakenOff;
begin
  FScanner.Prefix := #2;
  FScanner.Suffix := '*';
  var Reply: string;
  FAccept := False;
  Chk.IsFalse(FScanner.Scan(ScanOf(#2'123*', 'scanner'), Reply), 'refused');
  FAccept := True;
  Chk.IsTrue(FScanner.Scan(ScanOf(#2'45', ''), Reply), 'accepted');
  Chk.AreEqual('[123]['#2'45]', FScans, 'one told by its prefix has lost it before');
end;

procedure TBarcodeScannerTests.Aim_GivesTheKind;
begin
  FScanner.ReadAim := True;
  var Reply: string;
  FScanner.Scan(ScanOf(']E08801234567893', 'scanner'), Reply);
  Chk.IsTrue(FLast.Kind = bkEan13, 'EAN-13');
  FScanner.Scan(ScanOf(']C101088012345678', 'scanner'), Reply);
  Chk.IsTrue(FLast.Kind = bkCode128, 'GS1-128');
  Chk.AreEqual('[8801234567893][01088012345678]', FScans, 'without the identifier');
end;

procedure TBarcodeScannerTests.Learn_FindsAndUses;
begin
  TBarcodeScanner.Learn(DoLearned, '8801234567893');
  Chk.IsTrue(TBarcodeScanner.Learning, 'waiting');
  { somebody's own keyboard first }
  TypeText('x');
  FAsDevice := True;
  TypeText('`8801234567893z<');
  Pump(50);
  Chk.AreEqual(1, FTold, 'told once');
  Chk.IsTrue(FFound.Found, 'found');
  Chk.AreEqual(DeviceModel, FFound.Device, 'which');
  Chk.AreEqual('`', FFound.Prefix, 'before');
  Chk.AreEqual('z', FFound.Suffix, 'after');
  Chk.IsTrue(FFound.EndKeys = [bekEnter], 'Enter');
  Chk.IsFalse(FFound.AsText.Contains('880'), 'the barcode is not in what is saved');
  Chk.AreEqual('', FEdit.Text, 'nothing was typed');
  Chk.AreEqual(0, FPressed, 'and no button pressed');

  TBarcodeScanner.KeyboardDevices := nil;
  FScanner.UseKeys(TScannerKeys.FromText(FFound.AsText));
  TypeText('`777z<');
  Pump(50);
  Chk.AreEqual('[777]', FScans, 'by what was saved');
end;

procedure TBarcodeScannerTests.Learn_EscapeEndsIt;
begin
  TBarcodeScanner.Learn(DoLearned);
  Stroke(VK_ESCAPE, False);
  Stroke(VK_ESCAPE, True);
  Pump(50);
  Chk.AreEqual(1, FTold, 'told');
  Chk.IsFalse(FFound.Found, 'nothing');
  Chk.IsFalse(TBarcodeScanner.Learning, 'over');
  TypeText('ab');
  Pump(50);
  Chk.AreEqual('ab', FEdit.Text, 'the keyboard is back');
end;

procedure TBarcodeScannerTests.Designing_HearsNothing;
begin
  var Designed := TDesignedScanner.Create(nil);
  try
    Designed.BeDesigned;
    FreeAndNil(FForm);
    Chk.IsNull(TCustomBarcodeScanner.ReceiverOf(bssKeyboard), 'in the designer');
  finally
    Designed.Free;
  end;
end;

procedure TBarcodeScannerTests.DoState(ASender: TObject; AConnection: TBarcodeScanSource);
begin
  Inc(FStates);
end;

procedure TBarcodeScannerTests.WaitScans(const AExpected: string);
begin
  var EndTime := GetTickCount64 + 10000;
  while (FScans <> AExpected) and (GetTickCount64 < EndTime) do
    Pump(5);
  Chk.AreEqual(AExpected, FScans, 'scans');
end;

procedure TBarcodeScannerTests.Serial_ScansCome;
begin
  ScannerPortClass := TPipePort;
  var Device := TPipeDevice.Create('lumi-scan-' + IntToStr(GetCurrentProcessId));
  try
    FScanner.OnConnectionChange := DoState;
    FScanner.Port := 'lumi-scan-' + IntToStr(GetCurrentProcessId);
    Pump(100);
    Chk.IsTrue(FScanner.ConnectionState(bssSerial) = ccsWaiting, 'not plugged in');
    Chk.IsTrue(FScanner.ConnectionStateText(bssSerial) <> '', 'and why');
    Device.Plug;
    while not Device.Met do
      Pump(5);
    Device.Send('8801234567893'#13#10'abc');
    { the second has no end }
    WaitScans('[8801234567893][abc]');
    Chk.IsTrue(FLast.Source = bssSerial, 'from where');
    Chk.AreEqual(FScanner.Port, FLast.Device, 'which');
    { Korean of a QR code, in both codings }
    FScans := '';
    Device.Send(#$ED#$95#$9C#13);
    Device.Send(#$B0#$A1#13);
    WaitScans('[한][가]');
    Chk.AreEqual('', FEdit.Text, 'nothing is typed');

    Device.Unplug;
    Pump(200);
    Device.Plug;
    while not Device.Met do
      Pump(5);
    FScans := '';
    Device.Send('again'#13);
    WaitScans('[again]');
    Chk.IsTrue(FStates >= 3, 'told of the changes');
  finally
    FScanner.Port := '';
    Device.Free;
  end;
end;

procedure TBarcodeScannerTests.Serial_SharedByForms;
begin
  ScannerPortClass := TPipePort;
  var Name := 'lumi-share-' + IntToStr(GetCurrentProcessId);
  var Device := TPipeDevice.Create(Name);
  FScanner.Name := 'First';
  var Edit: TEdit;
  var Scanner: TBarcodeScanner;
  var Other := NewForm(Edit, Scanner);
  try
    Scanner.Name := 'Second';
    FScanner.Port := Name;
    Scanner.Port := Name;
    Device.Plug;
    while not Device.Met do
      Pump(5);
    Pump(30);
    Device.Send('1'#13);
    WaitScans('Second[1]');
    FreeAndNil(Other);
    Pump(50);
    Device.Send('2'#13);
    WaitScans('Second[1]First[2]');

    var Refused := False;
    var Third := TBarcodeScanner.Create(nil);
    try
      Third.Port := Name;
      try
        Third.BaudRate := 115200;
      except
        on EBarcodeScannerError do
          Refused := True;
      end;
    finally
      Third.Free;
    end;
    Chk.IsTrue(Refused, 'one port, one speed');
  finally
    Other.Free;
    FScanner.Port := '';
    Device.Free;
  end;
end;

type
  { OnScan closes the form, as a login by a card does }
  TClosing = class
    Form: TForm;
    procedure Scanned(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
  end;

procedure TClosing.Scanned(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
begin
  TBarcodeScanner(ASender).Port := '';
  Form.Hide;
end;

procedure TBarcodeScannerTests.Serial_ScannerMayGoWhileTelling;
begin
  ScannerPortClass := TPipePort;
  var Name := 'lumi-gone-' + IntToStr(GetCurrentProcessId);
  var Device := TPipeDevice.Create(Name);
  var Closing := TClosing.Create;
  try
    Closing.Form := FForm;
    FScanner.OnScan := Closing.Scanned;
    FScanner.Port := Name;
    Device.Plug;
    while not Device.Met do
      Pump(5);
    Device.Send('1'#13'2'#13'3'#13);
    Pump(200);
    Chk.IsTrue(FScanner.ConnectionState(bssSerial) = ccsClosed, 'closed by its own event');
    Chk.IsFalse(FForm.Visible, 'and the form with it');
  finally
    Closing.Free;
    Device.Free;
  end;
end;

procedure TBarcodeScannerTests.Network_BothWays;
begin
  var Peer := TTcpPeer.CreateListening;
  try
    FScanner.NetworkAddress := '127.0.0.1:' + IntToStr(Peer.Port);
    Chk.IsTrue(Peer.Met, 'connected');
    Peer.Send(#2'880'#3);
    WaitScans('[880]');
    Chk.IsTrue(FLast.Source = bssNetwork, 'from where');
    Chk.AreEqual('127.0.0.1', FLast.Device, 'which');
    FScanner.NetworkAddress := '';
    Chk.IsTrue(FScanner.ConnectionState(bssNetwork) = ccsClosed, 'closed');
  finally
    Peer.Free;
  end;

  { a port that is free now }
  Peer := TTcpPeer.CreateListening;
  var Port := Peer.Port;
  FreeAndNil(Peer);
  FScanner.NetworkListens := True;
  FScanner.NetworkAddress := '127.0.0.1:' + IntToStr(Port);
  Pump(100);
  Peer := TTcpPeer.CreateConnected(Port);
  try
    Peer.Send('881'#13);
    WaitScans('[880][881]');
  finally
    Peer.Free;
  end;
end;

procedure TBarcodeScannerTests.Network_AddressIsChecked;
begin
  var Refused := False;
  try
    FScanner.NetworkAddress := '192.168.0.50';
  except
    on EBarcodeScannerError do
      Refused := True;
  end;
  Chk.IsTrue(Refused, 'no port');
  Chk.AreEqual('', FScanner.NetworkAddress, 'as it was');
end;

var
  FakePos: TPosScannerChannel;

type
  { Windows' scanner without one }
  TFakePosChannel = class(TPosScannerChannel)
  protected
    procedure Listen; override;
  end;

procedure TFakePosChannel.Listen;
begin
  FakePos := Self;
  SetState(ccsReady);
  Stopped(INFINITE);
  FakePos := nil;
end;

procedure TBarcodeScannerTests.Pos_KindAndDevice;
begin
  PosScannerClass := TFakePosChannel;
  FScanner.Connections := FScanner.Connections + [bssPointOfService];
  Pump(100);
  Chk.IsTrue(Assigned(FakePos), 'opened');
  FakePos.Deliver('left', TEncoding.UTF8.GetBytes('8801234567893'), 107);
  { a line feed is of the text: the scanner says where it ends }
  FakePos.Deliver('right', TEncoding.UTF8.GetBytes('a'#10'b'), 168);
  WaitScans('[8801234567893][a'#10'b]');
  Chk.IsTrue(FLast.Kind = bkQRCode, 'its kind');
  Chk.AreEqual('right', FLast.Device, 'which of the two');
  FScanner.Connections := [bssKeyboard];
  Chk.IsNull(FakePos, 'closed');
end;

procedure TBarcodeScannerTests.Pos_IsNotTakenUnasked;
begin
  PosScannerClass := TFakePosChannel;
  Pump(50);
  Chk.IsNull(FakePos, 'another program may want it');
  Chk.IsTrue(FScanner.ConnectionState(bssPointOfService) = ccsClosed, 'not open');
end;

procedure TBarcodeScannerTests.Devices_AreListed;
begin
  { what there is depends on the PC: each has an id and a name }
  for var Device in TBarcodeScanner.Devices do
  begin
    Chk.IsTrue(Device.Id <> '', 'an id');
    Chk.IsTrue(Device.Name <> '', 'a name');
    Chk.IsTrue(Device.Connection in [bssKeyboard, bssSerial, bssPointOfService], 'a connection');
  end;
end;

procedure TBarcodeScannerTests.Keyboard_NotPlugged;
begin
  Chk.IsTrue(FScanner.ConnectionState(bssKeyboard) = ccsReady, 'any keyboard');
  Register('VID_FFFF&PID_FFFF');
  Chk.IsTrue(FScanner.ConnectionState(bssKeyboard) = ccsWaiting, 'the registered one is not there');
  Chk.IsTrue(FScanner.ConnectionStateText(bssKeyboard) <> '', 'and says so');
end;

initialization
  RegisterTest(TBarcodeScannerTests);

end.
