unit Vcl.BarcodeScanner;

{ TBarcodeScanner: a hand scanner on a form. OnScan comes wherever the focus is, and what was scanned is not typed into
  the control that has it.

    procedure TForm1.BarcodeScanner1Scan(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean;
      var AReply: string);
    begin
      AAccept := AddProduct(AScan.Text);   // False: the sound of refusal
    end;

  Most scanners are keyboards to Windows. In the order of how sure it is, a scan is told from typing by
    - the device: TBarcodeScanner.Learn and one scan register it. What the keyboard's language is (Korean or English),
      Caps Lock and the speed do not matter then. Which scanner a PC has is the PC's own, so the program keeps what
      Learn found in its settings, not in the form;
    - Prefix: a character the scanner is set to send first;
    - GuessBySpeed: keys faster than a person's. Off, as it is a guess.
  One on a serial port (Port), on the network (NetworkAddress) or known to Windows as a scanner (bssPointOfService in
  Connections) needs none of them, and what comes from it is no key at all (System.Barcode.Channel).

  Only this program's own keys are seen, on its main thread: no hook looks at another program's, and nothing is heard
  while another program is in front. Keys that turn out to be a person's are given back in order and forgotten; none
  is written anywhere (Vcl.BarcodeKeys). While a password is typed no key is held or looked at, but those of a
  registered scanner, which are no person's.

  With several scanners, one on each form, that of the form in front is told; one on a data module when the form has
  none. While a registered scanner's scan has nobody to go to - a message box is open - it is dropped with a sound: its
  Enter must not answer the question. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SerialPort,
  System.Barcode.Reader,
  System.Barcode.Scan,
  System.Barcode.Channel,
  System.Barcode.PosScanner,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.BarcodeKeys;
{$ENDREGION}

type
  EBarcodeScannerError = class(Exception);

  TBarcodeScanSources = set of TBarcodeScanSource;

  { what a scanner and a phone have in common: OnScan, and which of several components is told }
  TCustomBarcodeScanner = class(TComponent)
  private
    FActive: Boolean;
    FReadAim: Boolean;
    FRefuseSound: Boolean;
    FOnScan: TBarcodeScanEvent;
    procedure SetActive(AValue: Boolean);
    procedure SetReadAim(AValue: Boolean);
  protected
    procedure Loaded; override;
    { Active, and not in a designer or while a form is being read }
    function  Listening: Boolean;
    { Listening has changed }
    procedure ListeningChanged; virtual;
    { where scans may come from to this one now }
    function  Sources: TBarcodeScanSources; virtual; abstract;
    { takes off what is not of the text }
    procedure StripText(var AScan: TBarcodeScan); virtual;
    { The scan of ADevice is for this one, if its form is in front. ADevice of a channel: what it was opened with }
    function  Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { tells of a scan, as a device's: for a program that gets them another way, and for tests. False: it was refused }
    function Scan(const AScan: TBarcodeScan; out AReply: string): Boolean;
    { the one that is told of a scan now, or nil }
    class function ReceiverOf(ASource: TBarcodeScanSource; const ADevice: string = ''): TCustomBarcodeScanner; static;
  published
    property Active: Boolean read FActive write SetActive default True;
    { the scanner is set to send an AIM identifier (']E0') before the text: it is taken off and gives Kind }
    property ReadAim: Boolean read FReadAim write SetReadAim default False;
    { Windows' error sound for a scan that was not accepted }
    property RefuseSound: Boolean read FRefuseSound write FRefuseSound default True;
    property OnScan: TBarcodeScanEvent read FOnScan write FOnScan;
  end;

  { one that is plugged in, or a port one may be on }
  TScannerDevice = record
    Connection: TBarcodeScanSource;
    { for KeyboardDevices or Port, or the Device of a scan }
    Id: string;
    Name: string;
  end;

  TScannerConnectionEvent = procedure(ASender: TObject; AConnection: TBarcodeScanSource) of object;

  TBarcodeScanner = class(TCustomBarcodeScanner)
  private
    FConnections: TBarcodeScanSources;
    FPrefix: string;
    FKeyInterval: Integer;
    FMinLength: Integer;
    FEndKeys: TBarcodeEndKeys;
    FGuessBySpeed: Boolean;
    FIgnoreCapsLock: Boolean;
    FSuffix: string;
    FLayout: TScannerLayout;
    FPort: string;
    FBaudRate: Integer;
    FDataBits: Integer;
    FParity: TSerialParity;
    FStopBits: TSerialStopBits;
    FNetworkAddress: string;
    FNetworkListens: Boolean;
    { TSharedChannel }
    FChannels: array[TBarcodeScanSource] of TObject;
    FOnConnectionChange: TScannerConnectionEvent;
    procedure SetPort(const AValue: string);
    procedure SetBaudRate(AValue: Integer);
    procedure SetDataBits(AValue: Integer);
    procedure SetParity(AValue: TSerialParity);
    procedure SetStopBits(AValue: TSerialStopBits);
    procedure SetNetworkAddress(const AValue: string);
    procedure SetNetworkListens(AValue: Boolean);
    { what the channel of a connection is opened with; '' when it is not to be }
    function  ChannelKey(AConnection: TBarcodeScanSource): string;
    procedure UpdateChannels;
    procedure SetConnections(AValue: TBarcodeScanSources);
    procedure SetPrefix(const AValue: string);
    procedure SetKeyInterval(AValue: Integer);
    procedure SetMinLength(AValue: Integer);
    class function  GetKeyboardDevices: TArray<string>; static;
    class procedure SetKeyboardDevices(const AValue: TArray<string>); static;
    class function  GetLearning: Boolean; static;
  protected
    procedure ListeningChanged; override;
    function  Sources: TBarcodeScanSources; override;
    procedure StripText(var AScan: TBarcodeScan); override;
    function  Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Registers a scanner that is a keyboard: the next barcode scanned says which it is and how it sends. Until then,
      ATimeoutMs at most, no key reaches the program; Esc ends it. AOnDone gets what was found (Found = False: nothing),
      which its AsText makes a line for the program's settings; the device is in KeyboardDevices by then. Of the barcode
      itself nothing is kept.

      AKnownText is what the barcode says, when the program shows one to scan: then a prefix or suffix of any characters
      is found, and a scanner that is as slow as a person. Without it, control characters and an AIM identifier only.
      On a remote desktop all keyboards are one: Device stays '' }
    class procedure Learn(const AOnDone: TProc<TScannerKeys>; const AKnownText: string = '';
      ATimeoutMs: Cardinal = 30000); static;
    class procedure CancelLearn; static;
    class property  Learning: Boolean read GetLearning;
    { the registered scanners of this PC, for all the forms: to be kept in the program's settings. The id is the maker's
      and the model's ('VID_0C2E&PID_0B61&MI_00'), so that another USB socket or another scanner of the model will do; the
      whole name of the device when it has another keyboard of the same. Its keys go into no control of the program any more }
    class property  KeyboardDevices: TArray<string> read GetKeyboardDevices write SetKeyboardDevices;
    { the keyboards (a scanner is one of them), the serial ports and Windows' point of service scanners there are now.
      Waits for Windows, some tenths of a second }
    class function  Devices: TArray<TScannerDevice>; static;

    { ccsWaiting: the port or the scanner is not there, or not one of the registered keyboards; it is met again by
      itself. Of the keyboards no OnConnectionChange tells }
    function  ConnectionState(AConnection: TBarcodeScanSource): TScanChannelState;
    { why it is waiting }
    function  ConnectionStateText(AConnection: TBarcodeScanSource): string;

    { what Learn found, of this run or, from the settings (TScannerKeys.FromText), of an earlier one: sets Prefix,
      Suffix, KeyInterval, EndKeys and ReadAim, and registers the device }
    procedure UseKeys(const AKeys: TScannerKeys);
  published
    { Where scans may come from. bssSerial needs a Port and bssNetwork a NetworkAddress; bssPointOfService takes every
      scanner there is of that kind for this program, and so is off }
    property Connections: TBarcodeScanSources read FConnections write SetConnections
      default [bssKeyboard, bssSerial, bssNetwork];
    { What the scanner is set to send first; #2 (Ctrl+B) is the best one, as nobody types it. One that is typed - '~' -
      is held back for KeyInterval when a person types it. Is not part of the text of a scan }
    property Prefix: string read FPrefix write SetPrefix;
    { what it sends last, before the end key: taken off, too }
    property Suffix: string read FSuffix write FSuffix;
    { milliseconds between two characters, after Prefix and for GuessBySpeed: slower is a person }
    property KeyInterval: Integer read FKeyInterval write SetKeyInterval default 50;
    { shorter is no scan. Not for a registered scanner }
    property MinLength: Integer read FMinLength write SetMinLength default 4;
    property EndKeys: TBarcodeEndKeys read FEndKeys write FEndKeys default [bekEnter, bekTab];
    { Each key is held back for KeyInterval to see whether a scan follows. While Korean is being typed it cannot be: the
      scan is told of, but its characters are in the control too (TBarcodeScan.LeftInField) }
    property GuessBySpeed: Boolean read FGuessBySpeed write FGuessBySpeed default False;
    { off for a scanner that looks at Caps Lock itself }
    property IgnoreCapsLock: Boolean read FIgnoreCapsLock write FIgnoreCapsLock default True;
    { slAmerican when Windows has another keyboard (French, German) than the one the scanner is set to }
    property Layout: TScannerLayout read FLayout write FLayout default slWindows;

    { 'COM3'. A barcode ends with a carriage return, a line feed, ETX or a pause. Scanners that name the same port share
      it }
    property Port: string read FPort write SetPort;
    property BaudRate: Integer read FBaudRate write SetBaudRate default 9600;
    property DataBits: Integer read FDataBits write SetDataBits default 8;
    property Parity: TSerialParity read FParity write SetParity default spNone;
    property StopBits: TSerialStopBits read FStopBits write SetStopBits default ssbOne;

    { '192.168.0.50:2005': the scanner's, which is connected to. An address by numbers: a name that is not known can
      hold up closing for some seconds }
    property NetworkAddress: string read FNetworkAddress write SetNetworkAddress;
    { scanners connect to this PC instead: NetworkAddress is ':5000', or '192.168.0.2:5000' for one network card alone.
      Whoever reaches the port can send scans }
    property NetworkListens: Boolean read FNetworkListens write SetNetworkListens default False;

    { ConnectionState has changed }
    property OnConnectionChange: TScannerConnectionEvent read FOnConnectionChange write FOnConnectionChange;
  end;

{ --- for tests: a registered scanner's key without one, and what is kept of keys --- }

{ as Raw Input would tell it; the key messages are to be posted besides }
procedure FeedRawKey(const ADevice: string; const AKey: TRawKey; ATime: Cardinal);
{ no character and no key of anyone is in memory }
function ScannerKeepsNothing: Boolean;

var
  { what opens the ports, and what stands for Windows' scanners. nil: the real ones }
  ScannerPortClass: TSerialPortClass = nil;
  PosScannerClass: TPosScannerChannelClass = nil;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SyncObjs,
  System.DllLoader,
  System.Generics.Collections,
  System.Lang,
  System.TypInfo,
  Winapi.Messages,
  Winapi.Imm,
  Vcl.EditMessages,
  Vcl.Base.Forms,
  Vcl.Forms;
{$ENDREGION}

resourcestring
  SBarcodeScannerNoInput = '키보드 장치를 구별하는 입력을 켜지 못했습니다: %s';
  SBarcodeScannerPortDiffers = '%s 포트를 다른 바코드 스캐너 컴포넌트가 다른 통신 설정으로 쓰고 있습니다.';
  SBarcodeScannerAddress = '스캐너의 네트워크 주소가 아닙니다: %s (예: 192.168.0.50:2005)';
  SBarcodeScannerNotPlugged = '등록한 스캐너가 연결되어 있지 않습니다.';

var
  ScannerResStrings: array[0..3] of TResStringItem;

const
  { a key message comes right behind its Raw Input }
  PairTime = 500;
  { bits of a key message's lParam that Windows does not use: a key given back, and the Shift and Ctrl it was typed with }
  GivenBack = 1 shl 25;
  BackShift = 1 shl 26;
  BackControl = 1 shl 27;

  WM_SCANNED = WM_USER + 1;
  WM_NEXT_BACK = WM_USER + 2;
  WM_CHANNEL_DATA = WM_USER + 2;
  WM_CHANNEL_STATE = WM_USER + 3;
  TimerId = 1;

type
  { A key whose message is still to come. Of one that is not a registered scanner's only the time is kept, so that its
    message is not taken for a scanner's }
  TExpectedKey = record
    IsScanner: Boolean;
    ScanCode: Word;
    IsUp: Boolean;
    Time: Cardinal;
  end;

  TWaitingScan = record
    Text, Device: string;
    LeftInField: Boolean;
  end;

  { the keyboard side of all the scanners }
  TKeyWatch = class
  private
    FWindow: HWND;
    FHook: HHOOK;
    FEvents: TApplicationEvents;
    FJudge: TKeyScanJudge;
    FDevices: TObjectList<TDeviceScan>;
    FExpected: TList<TExpectedKey>;
    FScans: TQueue<TWaitingScan>;
    { keys on their way back, from FNextBack on }
    FBack: TArray<TKeyStroke>;
    FNextBack: Integer;
    FGivingBack: Boolean;
    FRawOn: Boolean;
    FLearner: TKeyLearner;
    FOnLearned: TProc<TScannerKeys>;
    FLearnEnd: UInt64;
    { messages of the scan that was learned from may still come }
    FLearnedKeys: Boolean;
    FLearnedTime: Cardinal;
    { the last message the hook saw, without which key it was }
    FSeenMessage, FSeenTime: Cardinal;
    FRestoreKeys: Boolean;
    FRestoreShift, FRestoreControl: Boolean;
    procedure WndProc(var AMessage: TMessage);
    procedure AppMessage(var AMsg: MSG; var AHandled: Boolean);
    procedure GiveBack(const AKeys: TArray<TKeyStroke>);
    procedure PostBack;
    procedure GiveNextBack;
    procedure Scanned(const AText, ADevice: string; ALeftInField: Boolean);
    procedure DeliverOne;
    procedure ReadRaw(AInput: HRAWINPUT; ATime: Cardinal);
    procedure FetchRaw;
    function  IsExpected(const AKey: TKeyStroke): Boolean;
    function  RouteKey(var AMsg: MSG): Boolean;
    procedure Tick;
    procedure UpdateTimer;
    procedure Learned(const AFound: TScannerKeys);
    function  SettingsOf: TBarcodeScanner;
  public
    constructor Create;
    destructor Destroy; override;
    { True: the message is not to go on }
    function  Route(var AMsg: MSG): Boolean;
    procedure RawKey(const ADevice: string; const AKey: TRawKey; ATime: Cardinal);
    procedure DevicesChanged;
    procedure UpdateRaw;
    procedure StopRaw;
    function  KeepsNothing: Boolean;
  end;

  TArrivedData = record
    Device: string;
    Data: TBytes;
    IsComplete: Boolean;
    Kind: TBarcodeKind;
    Time: Cardinal;
  end;

  { a channel and the components that use it }
  TSharedChannel = class
  private
    FSource: TBarcodeScanSource;
    { the port or address, and all it was opened with }
    FName, FKey: string;
    FChannel: TScanChannel;
    FUsers: TList<TBarcodeScanner>;
    FWindow: HWND;
    { from the channel's thread }
    FLock: TCriticalSection;
    FArrived: TArray<TArrivedData>;
    FLines: TScanLines;
    FWhole: TQueue<TArrivedData>;
    procedure WndProc(var AMessage: TMessage);
    procedure Received(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind);
    procedure TakeArrived;
    procedure TakeSilent;
    procedure IsWhole(const ADevice: string; const AData: TBytes; AKind: TBarcodeKind);
    procedure DeliverOne;
    procedure TellState;
  public
    constructor Create(AFirst: TBarcodeScanner; ASource: TBarcodeScanSource; const AKey: string);
    destructor Destroy; override;
  end;

var
  Scanners: TList<TCustomBarcodeScanner>;
  SharedChannels: TList<TSharedChannel>;
  KeyWatch: TKeyWatch;
  DeviceIds: TArray<string>;

procedure UpdateKeyWatch; forward;

{$REGION 'which component'}

{ the form or frame a component is on; nil on a data module }
function HostOf(AComponent: TComponent): Vcl.Base.Controls.TControl;
begin
  var Holder := AComponent.Owner;
  while Assigned(Holder) and not (Holder is Vcl.Base.Controls.TControl) do
    Holder := Holder.Owner;
  Result := Vcl.Base.Controls.TControl(Holder);
end;

function IsInside(AControl, AOuter: Vcl.Base.Controls.TControl): Boolean;
begin
  while Assigned(AControl) and (AControl <> AOuter) do
    AControl := AControl.Parent;
  Result := Assigned(AControl);
end;

function IsVisibleTo(AControl, AOuter: Vcl.Base.Controls.TControl): Boolean;
begin
  while Assigned(AControl) and (AControl <> AOuter) do
  begin
    if not AControl.Visible then
      Exit(False);
    AControl := AControl.Parent;
  end;
  Result := Assigned(AControl);
end;

function FirstUsable(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  Result := True;
  if IsWindowVisible(AWindow) and IsWindowEnabled(AWindow) and Assigned(FormOfWindow(AWindow)) then
  begin
    PHandle(AParam)^ := AWindow;
    Result := False;
  end;
end;

{ The form a scan is for. Another program in front (a phone or a serial port sends then too): this program's topmost one
  that can be used. nil: a message box or a file dialog is open }
function FrontForm: Vcl.Base.Forms.TForm;
begin
  var Window := GetActiveWindow;
  if Window = 0 then
    EnumThreadWindows(GetCurrentThreadId, @FirstUsable, LPARAM(@Window));
  Result := FormOfWindow(Window);
end;

class function TCustomBarcodeScanner.ReceiverOf(ASource: TBarcodeScanSource;
  const ADevice: string): TCustomBarcodeScanner;
begin
  Result := nil;
  if Scanners = nil then
    Exit;

  var Front := FrontForm;
  if Front = nil then
    Exit;

  { the part of the form that is in use: a dialog shown inside it, else all of it }
  var Scope: Vcl.Base.Controls.TControl := Front.ModalScope;
  if Scope = nil then
    Scope := Front;

  { from the focus outwards; without one in a multi document form, from the child in front }
  var Place := Front.FocusedControl;
  if (Place = nil) and (Front is TCustomForm) and Assigned(TCustomForm(Front).ActiveMDIChild) then
    Place := TCustomForm(Front).ActiveMDIChild;
  if IsInside(Place, Scope) then
    while Assigned(Place) do
    begin
      for var Candidate in Scanners do
        if (HostOf(Candidate) = Place) and Candidate.Hears(ASource, ADevice) then
          Exit(Candidate);
      if Place = Scope then
        Break;
      Place := Place.Parent;
    end;

  { on the form, but where the focus is not: when it is the only one }
  var Several := False;
  for var Candidate in Scanners do
  begin
    var Host := HostOf(Candidate);
    if (Host = nil) or not IsInside(Host, Scope) or not IsVisibleTo(Host, Scope) or not Candidate.Hears(ASource, ADevice) then
      Continue;
    if Assigned(Result) then
      Several := True
    else
      Result := Candidate;
  end;
  if Several then
    Result := nil;
  if Assigned(Result) then
    Exit;

  for var Candidate in Scanners do
    if (HostOf(Candidate) = nil) and Candidate.Hears(ASource, ADevice) then
      Exit(Candidate);
end;

{$ENDREGION}

{$REGION 'TCustomBarcodeScanner'}

constructor TCustomBarcodeScanner.Create(AOwner: TComponent);
begin
  inherited;
  FActive := True;
  FRefuseSound := True;
  if Scanners = nil then
    Scanners := TList<TCustomBarcodeScanner>.Create;
  Scanners.Add(Self);
end;

destructor TCustomBarcodeScanner.Destroy;
begin
  if Assigned(Scanners) then
  begin
    Scanners.Remove(Self);
    if Scanners.Count = 0 then
      FreeAndNil(Scanners);
  end;
  inherited;
end;

procedure TCustomBarcodeScanner.Loaded;
begin
  inherited;
  ListeningChanged;
end;

function TCustomBarcodeScanner.Listening: Boolean;
begin
  Result := FActive and (ComponentState * [csDesigning, csLoading, csReading, csDestroying] = []);
end;

procedure TCustomBarcodeScanner.ListeningChanged;
begin
end;

procedure TCustomBarcodeScanner.SetActive(AValue: Boolean);
begin
  if FActive = AValue then
    Exit;
  FActive := AValue;
  ListeningChanged;
end;

procedure TCustomBarcodeScanner.SetReadAim(AValue: Boolean);
begin
  FReadAim := AValue;
end;

function TCustomBarcodeScanner.Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean;
begin
  Result := Listening and (ASource in Sources);
end;

procedure TCustomBarcodeScanner.StripText(var AScan: TBarcodeScan);
begin
end;

function TCustomBarcodeScanner.Scan(const AScan: TBarcodeScan; out AReply: string): Boolean;
begin
  AReply := '';
  var Told := AScan;
  StripText(Told);
  if FReadAim and (Told.Kind = bkUnknown) then
    Told.Kind := TakeAimIdentifier(Told.Text);
  Result := True;
  if Assigned(FOnScan) then
    FOnScan(Self, Told, Result, AReply);
  if not Result and FRefuseSound and (Told.Source <> bssPhone) then
    MessageBeep(MB_ICONERROR);
end;

{$ENDREGION}

{$REGION 'keyboards by name'}

function IsRemoteSession: Boolean;
begin
  Result := GetSystemMetrics(SM_REMOTESESSION) <> 0;
end;

function DeviceName(ADevice: THandle): string;
begin
  Result := '';
  var Size: Cardinal := 0;
  if (ADevice = 0) or (GetRawInputDeviceInfoW(ADevice, RIDI_DEVICENAME, nil, @Size) <> 0) or (Size = 0) then
    Exit;
  var Buffer: TArray<Char>;
  SetLength(Buffer, Size + 1);
  if Integer(GetRawInputDeviceInfoW(ADevice, RIDI_DEVICENAME, @Buffer[0], @Size)) > 0 then
    Result := PWideChar(@Buffer[0]);
end;

{ '\\?\HID#VID_0C2E&PID_0B61&MI_00#7&1a...' -> 'VID_0C2E&PID_0B61&MI_00'; '' when it is not named so }
function ModelOf(const AName: string): string;
begin
  Result := '';
  var Start := Pos('VID', UpperCase(AName));
  if Start = 0 then
    Exit;
  var Rest := UpperCase(Copy(AName, Start, MaxInt));
  var Mark := Pos('#', Rest);
  Result := if Mark > 0 then Copy(Rest, 1, Mark - 1) else Rest;
end;

function KeyboardNames: TArray<string>;
begin
  Result := nil;
  var Count: Cardinal := 0;
  if (GetRawInputDeviceList(nil, @Count, SizeOf(RAWINPUTDEVICELIST)) <> 0) or (Count = 0) then
    Exit;
  var List: TArray<RAWINPUTDEVICELIST>;
  SetLength(List, Count);
  var Got := Integer(GetRawInputDeviceList(@List[0], @Count, SizeOf(RAWINPUTDEVICELIST)));
  for var I := 0 to Got - 1 do
    if List[I].dwType = RIM_TYPEKEYBOARD then
      Result := Result + [DeviceName(List[I].hDevice)];
end;

{ the id a device is registered by }
function IdOf(const AName: string): string;
begin
  Result := ModelOf(AName);
  if Result = '' then
    Exit(AName);
  var Same := 0;
  for var Name in KeyboardNames do
    if ModelOf(Name) = Result then
      Inc(Same);
  if Same > 1 then
    Result := AName;
end;

{ the registered id of a device's name, '' when it is none }
function RegisteredId(const AName: string): string;
begin
  Result := '';
  if (AName = '') or (DeviceIds = nil) then
    Exit;
  var Model := ModelOf(AName);
  for var Id in DeviceIds do
    if SameText(Id, AName) or (Model <> '') and SameText(Id, Model) then
      Exit(Id);
end;

{$ENDREGION}

{$REGION 'TKeyWatch'}

function KeyHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  var Hook: HHOOK := 0;
  if Assigned(KeyWatch) then
  begin
    Hook := KeyWatch.FHook;
    { a message that is only looked at (PM_NOREMOVE) comes again }
    if (ACode = HC_ACTION) and (AWParam = PM_REMOVE) then
      try
        var Message := PMsg(ALParam);
        if KeyWatch.Route(MSG(Message^)) then
          Message^.message := WM_NULL
        else if (Message^.message >= WM_KEYFIRST) and (Message^.message <= WM_KEYLAST) then
        begin
          KeyWatch.FSeenMessage := Message^.message;
          KeyWatch.FSeenTime := Message^.time;
        end;
      except
        { an exception must not leave through Windows' frames }
      end;
  end;
  Result := CallNextHookEx(Hook, ACode, AWParam, ALParam);
end;

constructor TKeyWatch.Create;
begin
  inherited;
  FJudge := TKeyScanJudge.Create;
  FJudge.OnGiveBack := GiveBack;
  FJudge.OnScan := Scanned;
  FDevices := TObjectList<TDeviceScan>.Create;
  FExpected := TList<TExpectedKey>.Create;
  FScans := TQueue<TWaitingScan>.Create;
  FWindow := AllocateHWnd(WndProc);
  { this thread's messages alone }
  FHook := SetWindowsHookEx(WH_GETMESSAGE, @KeyHookProc, 0, GetCurrentThreadId);
  { another hook of this thread that does not call the next one cuts ours off (Vcl.Bar has met it): the application's
    own loop is asked too }
  FEvents := TApplicationEvents.Create(nil);
  FEvents.OnMessage := AppMessage;
end;

destructor TKeyWatch.Destroy;
begin
  FEvents.Free;
  if FHook <> 0 then
    UnhookWindowsHookEx(FHook);
  FJudge.Reset;
  while FNextBack < Length(FBack) do
    PostBack;
  FreeAndNil(FLearner);
  StopRaw;
  if FWindow <> 0 then
    DeallocateHWnd(FWindow);
  FScans.Free;
  FExpected.Free;
  FDevices.Free;
  FJudge.Free;
  inherited;
end;

procedure TKeyWatch.AppMessage(var AMsg: MSG; var AHandled: Boolean);
begin
  if (AMsg.message = FSeenMessage) and (AMsg.time = FSeenTime) then
  begin
    FSeenMessage := WM_NULL;
    Exit;
  end;
  if (AMsg.message = WM_INPUT) and (FHook <> 0) then
    { read by the hook already, or not to be paired any more }
    Exit;
  if Route(AMsg) then
    AHandled := True;
end;

function TKeyWatch.KeepsNothing: Boolean;
begin
  Result := FJudge.IsWiped and (not Assigned(FLearner) or FLearner.IsWiped) and (FScans.Count = 0) and
    (Length(FBack) = 0);
  for var Expected in FExpected do
    Result := Result and not Expected.IsScanner;
  for var Device in FDevices do
    Result := Result and Device.IsWiped;
end;

{ the keyboard's state as this thread sees it, for Shift and Ctrl }
procedure SetModifiers(AShift, AControl: Boolean);
begin
  var State: array[0..255] of Byte;
  if not GetKeyboardState(@State[0]) then
    Exit;
  State[VK_SHIFT] := if AShift then $80 else 0;
  State[VK_LSHIFT] := State[VK_SHIFT];
  State[VK_RSHIFT] := 0;
  State[VK_CONTROL] := if AControl then $80 else 0;
  State[VK_LCONTROL] := State[VK_CONTROL];
  State[VK_RCONTROL] := 0;
  SetKeyboardState(@State[0]);
end;

{ posted messages are taken before what the keyboard has sent since: the order stays. One key at a time: the character of
  a key is posted when the key is taken, and posted all at once an Enter among them was there before the letters typed
  ahead of it - they came into the next field }
procedure TKeyWatch.GiveBack(const AKeys: TArray<TKeyStroke>);
begin
  if Length(AKeys) = 0 then
    Exit;
  { a copy: the judge wipes its own, and nil + AKeys would be that very array }
  FBack := FBack + Copy(AKeys);
  if not FGivingBack then
    GiveNextBack;
end;

procedure TKeyWatch.PostBack;
begin
  var Key := FBack[FNextBack];
  { nothing typed is kept longer than needed }
  FBack[FNextBack] := Default(TKeyStroke);
  Inc(FNextBack);
  var Data := Key.Data or GivenBack;
  if Key.Shift then
    Data := Data or BackShift;
  if Key.Control then
    Data := Data or BackControl;
  PostMessageW(Key.Window, Key.Message, Key.VirtualKey, Data);
end;

procedure TKeyWatch.GiveNextBack;
begin
  FGivingBack := FNextBack < Length(FBack);
  if not FGivingBack then
  begin
    FBack := nil;
    FNextBack := 0;
    Exit;
  end;
  PostBack;
  { behind the key, before its character: the next key is behind both }
  PostMessageW(FWindow, WM_NEXT_BACK, 0, 0);
end;

procedure TKeyWatch.Scanned(const AText, ADevice: string; ALeftInField: Boolean);
begin
  { not from inside the hook: OnScan may open a dialog }
  var Waiting := Default(TWaitingScan);
  Waiting.Text := AText;
  Waiting.Device := ADevice;
  Waiting.LeftInField := ALeftInField;
  FScans.Enqueue(Waiting);
  PostMessageW(FWindow, WM_SCANNED, 0, 0);
end;

procedure TKeyWatch.DeliverOne;
begin
  { after what was typed before it }
  if FGivingBack then
  begin
    PostMessageW(FWindow, WM_SCANNED, 0, 0);
    Exit;
  end;
  if FScans.Count = 0 then
    Exit;
  var Waiting := FScans.Dequeue;
  var Receiver := TCustomBarcodeScanner.ReceiverOf(bssKeyboard);
  if Receiver = nil then
  begin
    MessageBeep(MB_ICONERROR);
    Exit;
  end;
  var Told := Default(TBarcodeScan);
  Told.Text := Waiting.Text;
  Told.Source := bssKeyboard;
  Told.Device := Waiting.Device;
  Told.LeftInField := Waiting.LeftInField;
  var Reply: string;
  Receiver.Scan(Told, Reply);
end;

procedure TKeyWatch.WndProc(var AMessage: TMessage);
begin
  try
    case AMessage.Msg of
      WM_SCANNED: DeliverOne;
      WM_NEXT_BACK: GiveNextBack;
      WM_TIMER: Tick;
    else
      AMessage.Result := DefWindowProcW(FWindow, AMessage.Msg, AMessage.WParam, AMessage.LParam);
    end;
  except
    on E: Exception do
      if Assigned(Vcl.Base.Forms.Application) then
        Vcl.Base.Forms.Application.HandleException(E);
  end;
end;

procedure TKeyWatch.UpdateTimer;
begin
  var Needed := FJudge.Pending or Assigned(FLearner);
  for var Device in FDevices do
    Needed := Needed or Device.Pending;
  if Needed then
    SetTimer(FWindow, TimerId, 20, nil)
  else
    KillTimer(FWindow, TimerId);
end;

{ a timer's message comes after all the keys there are: none is overlooked }
procedure TKeyWatch.Tick;
begin
  var Now := GetTickCount;
  FJudge.Elapsed(Now);
  for var Device in FDevices do
    Device.Elapsed(Now);
  if Assigned(FLearner) then
  begin
    if FLearner.Elapsed(Now) then
      Learned(FLearner.Found)
    else if GetTickCount64 > FLearnEnd then
      Learned(Default(TScannerKeys));
  end;
  UpdateTimer;
end;

procedure TKeyWatch.Learned(const AFound: TScannerKeys);
begin
  var Found := AFound;
  FreeAndNil(FLearner);
  FLearnedKeys := Found.Found;
  FLearnedTime := GetTickCount;
  { on a remote desktop it would be the person's keyboard as well }
  if IsRemoteSession then
    Found.Device := '';
  if Found.Device <> '' then
  begin
    var Known := RegisteredId(Found.Device);
    if Known <> '' then
      Found.Device := Known
    else
    begin
      Found.Device := IdOf(Found.Device);
      DeviceIds := DeviceIds + [Found.Device];
      DevicesChanged;
    end;
  end;
  UpdateRaw;
  UpdateTimer;
  var OnDone := FOnLearned;
  FOnLearned := nil;
  TThread.ForceQueue(nil,
    procedure
    begin
      { it may have been there for the registering alone }
      UpdateKeyWatch;
      if Assigned(OnDone) then
        OnDone(Found);
    end);
end;

procedure TKeyWatch.DevicesChanged;
begin
  FDevices.Clear;
  FExpected.Clear;
end;

{ Raw Input says which keyboard a key came from. Without RIDEV_INPUTSINK: only while this program is in front }
procedure TKeyWatch.UpdateRaw;
begin
  var Wanted := Assigned(FLearner) or (DeviceIds <> nil);
  if Wanted = FRawOn then
    Exit;
  if not Wanted then
  begin
    StopRaw;
    Exit;
  end;

  { the program may have asked for the keyboards itself: its messages are seen here as well, and it stays so }
  var Count: Cardinal := 0;
  GetRegisteredRawInputDevices(nil, @Count, SizeOf(RAWINPUTDEVICE));
  if Count > 0 then
  begin
    var List: TArray<RAWINPUTDEVICE>;
    SetLength(List, Count);
    var Got := Integer(GetRegisteredRawInputDevices(@List[0], @Count, SizeOf(RAWINPUTDEVICE)));
    for var I := 0 to Got - 1 do
      if (List[I].usUsagePage = 1) and (List[I].usUsage = 6) then
        Exit;
  end;

  var Device := Default(RAWINPUTDEVICE);
  Device.usUsagePage := 1;
  Device.usUsage := 6;
  FRawOn := RegisterRawInputDevices(@Device, 1, SizeOf(Device));
  if not FRawOn then
    raise EBarcodeScannerError.Create(SRes(@SBarcodeScannerNoInput, [SysErrorMessage(GetLastError)]));
end;

procedure TKeyWatch.StopRaw;
begin
  if not FRawOn then
    Exit;
  var Device := Default(RAWINPUTDEVICE);
  Device.usUsagePage := 1;
  Device.usUsage := 6;
  Device.dwFlags := RIDEV_REMOVE;
  RegisterRawInputDevices(@Device, 1, SizeOf(Device));
  FRawOn := False;
end;

procedure TKeyWatch.ReadRaw(AInput: HRAWINPUT; ATime: Cardinal);
begin
  var Input := Default(RAWINPUT);
  var Size: Cardinal := SizeOf(Input);
  if (Integer(GetRawInputData(AInput, RID_INPUT, @Input, @Size, SizeOf(RAWINPUTHEADER))) <= 0) or
    (Input.header.dwType <> RIM_TYPEKEYBOARD) then
    Exit;
  var Name := DeviceName(Input.header.hDevice);
  var Key := Default(TRawKey);
  if Assigned(FLearner) or (RegisteredId(Name) <> '') then
  begin
    Key.VirtualKey := Input.data.keyboard.VKey;
    Key.ScanCode := Input.data.keyboard.MakeCode and $FF;
    Key.IsUp := Input.data.keyboard.Flags and 1 <> 0;
    Key.Extended := Input.data.keyboard.Flags and 2 <> 0;
  end;
  { a filler of an extended key: no key message follows }
  if Input.data.keyboard.VKey <> $FF then
    RawKey(Name, Key, ATime);
  { a person's key: not even on the stack }
  FillChar(Input, SizeOf(Input), 0);
end;

{ what the queue has of Raw Input, before the key message at hand is looked at }
procedure TKeyWatch.FetchRaw;
var
  Message: MSG;
begin
  if not Assigned(FLearner) and (DeviceIds = nil) then
    Exit;
  { the hook sees each as it is taken }
  while PeekMessageW(Message, 0, WM_INPUT, WM_INPUT, PM_REMOVE) do
    DispatchMessageW(Message);
end;

procedure TKeyWatch.RawKey(const ADevice: string; const AKey: TRawKey; ATime: Cardinal);
begin
  if Assigned(FLearner) then
  begin
    { sent by another program }
    if ADevice = '' then
      Exit;
    if not FLearner.Key(ADevice, AKey, ATime) then
      Exit;
    { this Enter's message is still to come: expected below, as the device is registered now }
    Learned(FLearner.Found);
    FLearnedTime := ATime;
  end;

  var Expected := Default(TExpectedKey);
  Expected.Time := ATime;
  var Id := RegisteredId(ADevice);
  if Id = '' then
  begin
    if DeviceIds <> nil then
      FExpected.Add(Expected);
    Exit;
  end;

  Expected.IsScanner := True;
  Expected.ScanCode := AKey.ScanCode or (Ord(AKey.Extended) shl 8);
  Expected.IsUp := AKey.IsUp;
  FExpected.Add(Expected);

  var Typing: TDeviceScan := nil;
  for var Device in FDevices do
    if Device.Device = Id then
      Typing := Device;
  if Typing = nil then
  begin
    Typing := TDeviceScan.Create(Id);
    Typing.OnScan := Scanned;
    FDevices.Add(Typing);
  end;
  if not Typing.Pending then
  begin
    var Settings := SettingsOf;
    if Assigned(Settings) then
    begin
      Typing.EndKeys := Settings.EndKeys;
      Typing.IgnoreCapsLock := Settings.IgnoreCapsLock;
      Typing.Layout := Settings.Layout;
    end;
  end;
  Typing.Key(AKey, ATime);
  UpdateTimer;
end;

{ Whose settings keys are looked at with: the one a scan would go to. While a message box is open there is none, but a
  scan must not answer its question: another's, and the scan is dropped }
function TKeyWatch.SettingsOf: TBarcodeScanner;
begin
  Result := nil;
  var Receiver := TCustomBarcodeScanner.ReceiverOf(bssKeyboard);
  if Receiver is TBarcodeScanner then
    Exit(TBarcodeScanner(Receiver));
  if Assigned(Scanners) and not Assigned(FrontForm) then
    for var Scanner in Scanners do
      if (Scanner is TBarcodeScanner) and Scanner.Hears(bssKeyboard, '') then
        Exit(TBarcodeScanner(Scanner));
end;

{ a password is being typed: into a control of the platform's or a plain one of Windows' }
function TypesSecret(AWindow: HWND): Boolean;
begin
  var Form := FormOfWindow(AWindow);
  if not Assigned(Form) then
  begin
    var ClassText: array[0..31] of WideChar;
    var Count := GetClassNameW(AWindow, @ClassText[0], Length(ClassText));
    Exit((Count > 0) and SameText(PWideChar(@ClassText[0]), 'Edit') and
      (GetWindowLongPtrW(AWindow, GWL_STYLE) and ES_PASSWORD <> 0));
  end;
  var Focused := Form.FocusedControl;
  if not Assigned(Focused) then
    Exit(False);
  var Edit: IEditMessageTarget;
  if Supports(Focused, IEditMessageTarget, Edit) then
    Exit(Edit.GetPasswordChar <> #0);
  Result := Assigned(GetPropInfo(Focused, 'PasswordChar')) and (GetOrdProp(Focused, 'PasswordChar') <> 0);
end;

{ The message of a key that Raw Input told of as a registered scanner's. Both come in the order of the keys, but some keys
  have no message (Alt+Tab, a hot key), so the times are looked at too: a person's 1 is not the scanner's next 1 }
function TKeyWatch.IsExpected(const AKey: TKeyStroke): Boolean;

  function Distance(AIndex: Integer): Integer;
  begin
    Result := Abs(Integer(AKey.Time - FExpected[AIndex].Time));
  end;

begin
  Result := False;
  while (FExpected.Count > 0) and (Distance(0) > PairTime) do
    FExpected.Delete(0);

  var Nearest := -1;
  for var I := 0 to FExpected.Count - 1 do
  begin
    var Expected := FExpected[I];
    var Fits := not Expected.IsScanner or (Expected.ScanCode = AKey.ScanCode) and (Expected.IsUp <> AKey.IsDown);
    if Fits and ((Nearest < 0) or (Distance(I) < Distance(Nearest))) then
      Nearest := I;
    if Fits and Expected.IsScanner then
      Break;
  end;
  if Nearest < 0 then
    Exit;
  Result := FExpected[Nearest].IsScanner;
  if Result then
    FExpected.DeleteRange(0, Nearest + 1)
  else
    FExpected.Delete(Nearest);
end;

function IsComposing(AWindow: HWND): Boolean;
begin
  Result := False;
  var Context := ImmGetContext(AWindow);
  if Context = 0 then
    Exit;
  var Conversion: DWORD := 0;
  var Sentence: DWORD := 0;
  Result := ImmGetOpenStatus(Context) and ImmGetConversionStatus(Context, Conversion, Sentence) and
    (Conversion and IME_CMODE_NATIVE <> 0);
  ImmReleaseContext(AWindow, Context);
end;

function TKeyWatch.RouteKey(var AMsg: MSG): Boolean;
begin
  if AMsg.lParam and GivenBack <> 0 then
  begin
    { its own Shift and Ctrl, which may have changed since; afterwards they are as they were }
    if not FRestoreKeys then
    begin
      FRestoreKeys := True;
      FRestoreShift := GetKeyState(VK_SHIFT) < 0;
      FRestoreControl := GetKeyState(VK_CONTROL) < 0;
    end;
    SetModifiers(AMsg.lParam and BackShift <> 0, AMsg.lParam and BackControl <> 0);
    AMsg.lParam := AMsg.lParam and not (GivenBack or BackShift or BackControl);
    Exit(False);
  end;
  if FRestoreKeys then
  begin
    FRestoreKeys := False;
    { a key that is one of them has set itself }
    var IsDown := (AMsg.message = WM_KEYDOWN) or (AMsg.message = WM_SYSKEYDOWN);
    SetModifiers(if AMsg.wParam = VK_SHIFT then IsDown else FRestoreShift,
      if AMsg.wParam = VK_CONTROL then IsDown else FRestoreControl);
  end;

  FetchRaw;

  var Key := Default(TKeyStroke);
  Key.Window := AMsg.hwnd;
  Key.Message := AMsg.message;
  Key.Data := AMsg.lParam;
  Key.Time := AMsg.time;
  Key.VirtualKey := Word(AMsg.wParam);
  { the input method has put itself in the key's place }
  if Key.VirtualKey = VK_PROCESSKEY then
    Key.VirtualKey := Word(MapVirtualKeyW(Key.ScanCode and $FF, MAPVK_VSC_TO_VK));

  if Assigned(FLearner) then
  begin
    if Key.VirtualKey = VK_ESCAPE then
      Learned(Default(TScannerKeys));
    { the releases of keys that were down before go their way }
    Exit(Key.IsDown);
  end;

  if IsExpected(Key) then
    Exit(True);
  if FLearnedKeys then
  begin
    { the program was busy: these are from before the scan's end. Windows' clock goes in steps of 16 }
    if Integer(Key.Time - FLearnedTime) <= 30 then
      Exit(Key.IsDown);
    FLearnedKeys := False;
  end;

  if not FJudge.Pending then
  begin
    var Chosen: TBarcodeScanner := nil;
    if not TypesSecret(AMsg.hwnd) then
      Chosen := SettingsOf;
    FJudge.Prefix := if Assigned(Chosen) then Chosen.Prefix else '';
    FJudge.GuessBySpeed := Assigned(Chosen) and Chosen.GuessBySpeed;
    if Assigned(Chosen) then
    begin
      FJudge.KeyInterval := Chosen.KeyInterval;
      FJudge.MinLength := Chosen.MinLength;
      FJudge.EndKeys := Chosen.EndKeys;
      FJudge.IgnoreCapsLock := Chosen.IgnoreCapsLock;
      FJudge.Layout := Chosen.Layout;
    end;
  end;
  Key.Shift := GetKeyState(VK_SHIFT) < 0;
  Key.Control := GetKeyState(VK_CONTROL) < 0;
  Key.InputMethodOn := FJudge.GuessBySpeed and IsComposing(AMsg.hwnd);
  Result := FJudge.Judge(Key) <> kvPass;
  FillChar(Key, SizeOf(Key), 0);
  UpdateTimer;
end;

function TKeyWatch.Route(var AMsg: MSG): Boolean;
begin
  Result := False;
  case AMsg.message of
    WM_INPUT:
      ReadRaw(HRAWINPUT(AMsg.lParam), AMsg.time);
    WM_KEYDOWN, WM_KEYUP, WM_SYSKEYDOWN, WM_SYSKEYUP:
      Result := RouteKey(AMsg);
  end;
end;

{ there as long as somebody listens to keyboards, or a scanner is being registered }
procedure UpdateKeyWatch;
begin
  var Wanted := Assigned(KeyWatch) and Assigned(KeyWatch.FLearner);
  if Assigned(Scanners) then
    for var Scanner in Scanners do
      Wanted := Wanted or Scanner.Hears(bssKeyboard, '');
  if Wanted and (KeyWatch = nil) then
  begin
    KeyWatch := TKeyWatch.Create;
    KeyWatch.UpdateRaw;
  end
  else if not Wanted then
    FreeAndNil(KeyWatch);
end;

procedure FeedRawKey(const ADevice: string; const AKey: TRawKey; ATime: Cardinal);
begin
  if Assigned(KeyWatch) then
    KeyWatch.RawKey(ADevice, AKey, ATime);
end;

function ScannerKeepsNothing: Boolean;
begin
  Result := (KeyWatch = nil) or KeyWatch.KeepsNothing;
end;

{$ENDREGION}

{$REGION 'TSharedChannel'}

constructor TSharedChannel.Create(AFirst: TBarcodeScanner; ASource: TBarcodeScanSource; const AKey: string);
begin
  inherited Create;
  FSource := ASource;
  FKey := AKey;
  FLock := TCriticalSection.Create;
  FUsers := TList<TBarcodeScanner>.Create;
  FLines := TScanLines.Create;
  FWhole := TQueue<TArrivedData>.Create;
  FWindow := AllocateHWnd(WndProc);
  case ASource of
    bssSerial:
      begin
        FName := AFirst.Port;
        var Port := if Assigned(ScannerPortClass) then ScannerPortClass.Create else TSerialPort.Create;
        Port.PortName := FName;
        Port.BaudRate := AFirst.BaudRate;
        Port.DataBits := AFirst.DataBits;
        Port.Parity := AFirst.Parity;
        Port.StopBits := AFirst.StopBits;
        FChannel := TSerialChannel.Create(Port);
      end;
    bssNetwork:
      begin
        FName := AFirst.NetworkAddress;
        FChannel := TNetworkChannel.Create(FName, AFirst.NetworkListens);
      end;
  else
    FChannel := if Assigned(PosScannerClass) then PosScannerClass.Create else TPosScannerChannel.Create;
  end;
  FChannel.OnData := Received;
  FChannel.OnStateChange :=
    procedure
    begin
      PostMessageW(FWindow, WM_CHANNEL_STATE, 0, 0);
    end;
  FChannel.Open;
end;

destructor TSharedChannel.Destroy;
begin
  { its thread is gone after this: nothing is posted any more }
  FChannel.Free;
  if FWindow <> 0 then
    DeallocateHWnd(FWindow);
  FWhole.Free;
  FLines.Free;
  FUsers.Free;
  FLock.Free;
  inherited;
end;

{ on the channel's thread }
procedure TSharedChannel.Received(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind);
begin
  var Came: TArrivedData;
  Came.Device := ADevice;
  Came.Data := AData;
  Came.IsComplete := AComplete;
  Came.Kind := AKind;
  Came.Time := GetTickCount;
  FLock.Enter;
  try
    FArrived := FArrived + [Came];
  finally
    FLock.Leave;
  end;
  PostMessageW(FWindow, WM_CHANNEL_DATA, 0, 0);
end;

procedure TSharedChannel.IsWhole(const ADevice: string; const AData: TBytes; AKind: TBarcodeKind);
begin
  var Whole := Default(TArrivedData);
  Whole.Device := ADevice;
  Whole.Data := AData;
  Whole.Kind := AKind;
  FWhole.Enqueue(Whole);
  { one a message: OnScan may take the channel away }
  PostMessageW(FWindow, WM_SCANNED, 0, 0);
end;

procedure TSharedChannel.TakeArrived;
begin
  var Pieces: TArray<TArrivedData>;
  FLock.Enter;
  try
    Pieces := FArrived;
    FArrived := nil;
  finally
    FLock.Leave;
  end;
  for var Piece in Pieces do
    if Piece.IsComplete then
      IsWhole(Piece.Device, Piece.Data, Piece.Kind)
    else
      for var Line in FLines.Add(Piece.Device, Piece.Data, Piece.Time) do
        IsWhole(Piece.Device, Line, bkUnknown);
  if FLines.Pending then
    SetTimer(FWindow, TimerId, 50, nil);
end;

procedure TSharedChannel.TakeSilent;
begin
  var Device: string;
  var Line: TBytes;
  while FLines.Silent(GetTickCount, Device, Line) do
    IsWhole(Device, Line, bkUnknown);
  if not FLines.Pending then
    KillTimer(FWindow, TimerId);
end;

procedure TSharedChannel.DeliverOne;
begin
  if FWhole.Count = 0 then
    Exit;
  var Whole := FWhole.Dequeue;
  var Told := Default(TBarcodeScan);
  Told.Text := BarcodeTextOf(Whole.Data);
  Told.Kind := Whole.Kind;
  Told.Source := FSource;
  Told.Device := Whole.Device;
  var Receiver := TCustomBarcodeScanner.ReceiverOf(FSource, FKey);
  if Receiver = nil then
  begin
    MessageBeep(MB_ICONERROR);
    Exit;
  end;
  var Reply: string;
  { nothing of this object after it }
  Receiver.Scan(Told, Reply);
end;

procedure TSharedChannel.TellState;
begin
  var Source := FSource;
  for var User in FUsers.ToArray do
    { one that another's event has freed }
    if Assigned(Scanners) and Scanners.Contains(User) and Assigned(User.FOnConnectionChange) then
      User.FOnConnectionChange(User, Source);
end;

procedure TSharedChannel.WndProc(var AMessage: TMessage);
begin
  try
    case AMessage.Msg of
      WM_CHANNEL_DATA: TakeArrived;
      WM_TIMER: TakeSilent;
      WM_SCANNED: DeliverOne;
      WM_CHANNEL_STATE: TellState;
    else
      AMessage.Result := DefWindowProcW(FWindow, AMessage.Msg, AMessage.WParam, AMessage.LParam);
    end;
  except
    on E: Exception do
      if Assigned(Vcl.Base.Forms.Application) then
        Vcl.Base.Forms.Application.HandleException(E);
  end;
end;

{$ENDREGION}

{$REGION 'TBarcodeScanner'}

constructor TBarcodeScanner.Create(AOwner: TComponent);
begin
  inherited;
  FConnections := [bssKeyboard, bssSerial, bssNetwork];
  FBaudRate := 9600;
  FDataBits := 8;
  FKeyInterval := 50;
  FMinLength := 4;
  FEndKeys := [bekEnter, bekTab];
  FIgnoreCapsLock := True;
  { Loaded comes only to one that is read from a form file }
  ListeningChanged;
end;

destructor TBarcodeScanner.Destroy;
begin
  FActive := False;
  ListeningChanged;
  inherited;
end;

procedure TBarcodeScanner.ListeningChanged;
begin
  inherited;
  UpdateKeyWatch;
  UpdateChannels;
end;

function TBarcodeScanner.Sources: TBarcodeScanSources;
begin
  Result := FConnections;
end;

procedure TBarcodeScanner.SetConnections(AValue: TBarcodeScanSources);
begin
  { a phone has a component of its own }
  FConnections := AValue - [bssPhone];
  ListeningChanged;
end;

{ a scan told by its prefix comes without it; a registered scanner sends it all the same }
procedure TBarcodeScanner.StripText(var AScan: TBarcodeScan);
begin
  if (FPrefix <> '') and ((AScan.Source <> bssKeyboard) or (AScan.Device <> '')) and AScan.Text.StartsWith(FPrefix) then
    Delete(AScan.Text, 1, Length(FPrefix));
  if (FSuffix <> '') and AScan.Text.EndsWith(FSuffix) then
    SetLength(AScan.Text, Length(AScan.Text) - Length(FSuffix));
end;

procedure TBarcodeScanner.SetPrefix(const AValue: string);
begin
  FPrefix := AValue;
end;

procedure TBarcodeScanner.SetKeyInterval(AValue: Integer);
begin
  { Windows' clock for messages goes in steps of 16 }
  FKeyInterval := EnsureRange(AValue, 20, 1000);
end;

procedure TBarcodeScanner.SetMinLength(AValue: Integer);
begin
  FMinLength := EnsureRange(AValue, 1, 50);
end;

function TBarcodeScanner.Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean;
begin
  Result := inherited;
  { of a channel: only from the one it has }
  if Result and (ASource in [bssSerial, bssNetwork, bssPointOfService]) then
    Result := Assigned(FChannels[ASource]) and (TSharedChannel(FChannels[ASource]).FKey = ADevice);
end;

function TBarcodeScanner.ChannelKey(AConnection: TBarcodeScanSource): string;
begin
  Result := '';
  if not Listening or not (AConnection in FConnections) then
    Exit;
  case AConnection of
    bssSerial:
      if FPort <> '' then
        Result := Format('serial %s %d %d %d %d', [UpperCase(FPort), FBaudRate, FDataBits, Ord(FParity), Ord(FStopBits)]);
    bssNetwork:
      if FNetworkAddress <> '' then
        Result := Format('network %s %d', [LowerCase(FNetworkAddress), Ord(FNetworkListens)]);
    bssPointOfService:
      Result := 'pos';
  end;
end;

procedure TBarcodeScanner.UpdateChannels;
begin
  for var Source := bssSerial to bssPointOfService do
  begin
    var Key := ChannelKey(Source);
    var Current := TSharedChannel(FChannels[Source]);
    if Assigned(Current) and (Current.FKey = Key) then
      Continue;

    if Assigned(Current) then
    begin
      FChannels[Source] := nil;
      Current.FUsers.Remove(Self);
      if Current.FUsers.Count = 0 then
      begin
        SharedChannels.Remove(Current);
        Current.Free;
        if SharedChannels.Count = 0 then
          FreeAndNil(SharedChannels);
      end;
    end;
    if Key = '' then
      Continue;

    if SharedChannels = nil then
      SharedChannels := TList<TSharedChannel>.Create;
    for var Shared in SharedChannels do
      if Shared.FKey = Key then
        FChannels[Source] := Shared
      { Windows opens a port once }
      else if (Source = bssSerial) and (Shared.FSource = bssSerial) and SameText(Shared.FName, FPort) then
        raise EBarcodeScannerError.Create(SRes(@SBarcodeScannerPortDiffers, [FPort]));
    if FChannels[Source] = nil then
    begin
      FChannels[Source] := TSharedChannel.Create(Self, Source, Key);
      SharedChannels.Add(TSharedChannel(FChannels[Source]));
    end;
    TSharedChannel(FChannels[Source]).FUsers.Add(Self);
  end;
end;

procedure TBarcodeScanner.SetPort(const AValue: string);
begin
  FPort := AValue.Trim;
  UpdateChannels;
end;

procedure TBarcodeScanner.SetBaudRate(AValue: Integer);
begin
  FBaudRate := AValue;
  UpdateChannels;
end;

procedure TBarcodeScanner.SetDataBits(AValue: Integer);
begin
  FDataBits := EnsureRange(AValue, 5, 8);
  UpdateChannels;
end;

procedure TBarcodeScanner.SetParity(AValue: TSerialParity);
begin
  FParity := AValue;
  UpdateChannels;
end;

procedure TBarcodeScanner.SetStopBits(AValue: TSerialStopBits);
begin
  FStopBits := AValue;
  UpdateChannels;
end;

procedure TBarcodeScanner.SetNetworkAddress(const AValue: string);
begin
  var Host, Port: string;
  { ':5000' is right only with NetworkListens, which may be set after it }
  if (AValue.Trim <> '') and not ReadScannerAddress(AValue, False, Host, Port) then
    raise EBarcodeScannerError.Create(SRes(@SBarcodeScannerAddress, [AValue]));
  FNetworkAddress := AValue.Trim;
  UpdateChannels;
end;

procedure TBarcodeScanner.SetNetworkListens(AValue: Boolean);
begin
  FNetworkListens := AValue;
  UpdateChannels;
end;

function TBarcodeScanner.ConnectionState(AConnection: TBarcodeScanSource): TScanChannelState;
begin
  Result := ccsClosed;
  if AConnection <> bssKeyboard then
  begin
    if Assigned(FChannels[AConnection]) then
      Result := TSharedChannel(FChannels[AConnection]).FChannel.State;
    Exit;
  end;
  if not Hears(bssKeyboard, '') then
    Exit;
  Result := ccsReady;
  if DeviceIds = nil then
    Exit;
  for var Name in KeyboardNames do
    if RegisteredId(Name) <> '' then
      Exit;
  Result := ccsWaiting;
end;

function TBarcodeScanner.ConnectionStateText(AConnection: TBarcodeScanSource): string;
begin
  Result := '';
  if Assigned(FChannels[AConnection]) then
    Result := TSharedChannel(FChannels[AConnection]).FChannel.StateText
  else if (AConnection = bssKeyboard) and (ConnectionState(bssKeyboard) = ccsWaiting) then
    Result := SRes(@SBarcodeScannerNotPlugged);
end;

class function TBarcodeScanner.GetKeyboardDevices: TArray<string>;
begin
  Result := Copy(DeviceIds);
end;

class procedure TBarcodeScanner.SetKeyboardDevices(const AValue: TArray<string>);
begin
  DeviceIds := nil;
  for var Id in AValue do
    if Id.Trim <> '' then
      DeviceIds := DeviceIds + [Id.Trim];
  if Assigned(KeyWatch) then
  begin
    KeyWatch.DevicesChanged;
    KeyWatch.UpdateRaw;
  end;
end;

class function TBarcodeScanner.GetLearning: Boolean;
begin
  Result := Assigned(KeyWatch) and Assigned(KeyWatch.FLearner);
end;

function HidD_GetProductString(ADevice: THandle; ABuffer: Pointer; ASize: Cardinal): Boolean; stdcall;
  external 'hid.dll' name 'HidD_GetProductString' delayed;

{ what the device calls itself; '' when it does not say (one of PS/2), or this Windows cannot be asked }
function ProductName(const ADevice: string): string;
begin
  Result := '';
  if not TDllLoader.HasSystemLibrary('hid.dll') then
    Exit;
  { without asking for reading: Windows keeps the keyboards to itself }
  var Device := CreateFileW(PWideChar(ADevice), 0, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
  if Device = INVALID_HANDLE_VALUE then
    Exit;
  var Text: array[0..127] of WideChar;
  FillChar(Text, SizeOf(Text), 0);
  if HidD_GetProductString(Device, @Text[0], SizeOf(Text) - SizeOf(WideChar)) then
    Result := string(PWideChar(@Text[0])).Trim;
  CloseHandle(Device);
end;

class function TBarcodeScanner.Devices: TArray<TScannerDevice>;
begin
  Result := nil;
  var Device: TScannerDevice;
  Device.Connection := bssKeyboard;
  for var Name in KeyboardNames do
    if Name <> '' then
    begin
      Device.Id := IdOf(Name);
      Device.Name := ProductName(Name);
      if Device.Name = '' then
        Device.Name := Device.Id;
      Result := Result + [Device];
    end;
  Device.Connection := bssSerial;
  for var Name in TSerialPort.PortNames do
  begin
    Device.Id := Name;
    Device.Name := Name;
    Result := Result + [Device];
  end;
  Device.Connection := bssPointOfService;
  for var Scanner in TPosScannerChannel.Scanners do
  begin
    Device.Id := Scanner.Id;
    Device.Name := Scanner.Name;
    Result := Result + [Device];
  end;
end;

procedure TBarcodeScanner.UseKeys(const AKeys: TScannerKeys);
begin
  if not AKeys.Found then
    Exit;
  Prefix := AKeys.Prefix;
  Suffix := AKeys.Suffix;
  KeyInterval := AKeys.KeyInterval;
  ReadAim := AKeys.ReadAim;
  { one that sends none: were it set to send one some day, that is no harm }
  EndKeys := if AKeys.EndKeys <> [] then AKeys.EndKeys else [bekEnter, bekTab];
  if (AKeys.Device <> '') and (RegisteredId(AKeys.Device) = '') then
    KeyboardDevices := KeyboardDevices + [AKeys.Device];
end;

class procedure TBarcodeScanner.Learn(const AOnDone: TProc<TScannerKeys>; const AKnownText: string; ATimeoutMs: Cardinal);
begin
  CancelLearn;
  if KeyWatch = nil then
    KeyWatch := TKeyWatch.Create;
  KeyWatch.FLearner := TKeyLearner.Create(AKnownText);
  KeyWatch.FOnLearned := AOnDone;
  KeyWatch.FLearnEnd := GetTickCount64 + ATimeoutMs;
  try
    KeyWatch.UpdateRaw;
  except
    FreeAndNil(KeyWatch.FLearner);
    KeyWatch.FOnLearned := nil;
    UpdateKeyWatch;
    raise;
  end;
  KeyWatch.UpdateTimer;
end;

class procedure TBarcodeScanner.CancelLearn;
begin
  if GetLearning then
    KeyWatch.Learned(Default(TScannerKeys));
end;

{$ENDREGION}

initialization
  ScannerResStrings[0].Res := @SBarcodeScannerNoInput; ScannerResStrings[0].Name := 'SBarcodeScannerNoInput';
  ScannerResStrings[1].Res := @SBarcodeScannerPortDiffers; ScannerResStrings[1].Name := 'SBarcodeScannerPortDiffers';
  ScannerResStrings[2].Res := @SBarcodeScannerAddress; ScannerResStrings[2].Name := 'SBarcodeScannerAddress';
  ScannerResStrings[3].Res := @SBarcodeScannerNotPlugged; ScannerResStrings[3].Name := 'SBarcodeScannerNotPlugged';
  RegisterLangStrings('Vcl.BarcodeScanner', ScannerResStrings);

finalization
  FreeAndNil(KeyWatch);
  UnregisterLangStrings(ScannerResStrings);

end.
