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
  Winapi.Windows,
  Winapi.Messages,
  System.Barcode.Reader,
  System.Barcode.Scan,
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
    FFound: TScannerKeys;
    FTold: Integer;
    { the keys come from the registered scanner }
    FAsDevice: Boolean;
    { the input method is on: a letter's message is VK_PROCESSKEY }
    FComposing: Boolean;
    function  NewForm(out AEdit: TEdit; out AScanner: TBarcodeScanner): TForm;
    procedure DoScan(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
    procedure DoPress(ASender: TObject);
    procedure DoLearned(AFound: TScannerKeys);
    procedure Register(const AId: string);
    procedure Stroke(AVirtualKey: Word; AUp: Boolean);
    procedure TypeText(const AText: string);
    procedure Pump(AMilliseconds: Cardinal);
  protected
    procedure RunBare; override;
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Registered_ScanIsNotTyped;
    procedure Registered_WhileComposingKorean;
    procedure Registered_AmongTyping;
    procedure Registered_MessageBoxIsNotAnswered;
    procedure Registered_IntoAPasswordIsStillAScan;
    procedure Prefix_ScanIsNotTyped;
    procedure Prefix_EnterPressesNoButton;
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
  end;

implementation

const
  OnDesktop = 'Registered_ScanIsNotTyped,Registered_WhileComposingKorean,Registered_AmongTyping,' +
    'Registered_MessageBoxIsNotAnswered,Registered_IntoAPasswordIsStillAScan,Prefix_ScanIsNotTyped,' +
    'Prefix_EnterPressesNoButton,Prefix_OfAPersonComesBack,Prefix_PasswordIsLeftAlone,Speed_PasswordIsLeftAlone,' +
    'Kept_NothingOfTyping,Two_FrontFormHears,Two_ModalFormHears,DataModule_HearsWhenTheFormHasNone,' +
    'Inactive_IsPlainTyping,Learn_FindsAndUses,Learn_EscapeEndsIt';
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

initialization
  RegisterTest(TBarcodeScannerTests);

end.
