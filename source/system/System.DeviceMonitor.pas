/// <summary>
///   Device monitoring component. Reports USB devices, serial ports and drives being plugged in and removed.
/// </summary>
/// <remarks>
///   <code>
///   DeviceMonitor1.Kinds := [dkSerialPort];
///   DeviceMonitor1.Active := True;
///
///   procedure TMainForm.DeviceMonitor1Connect(Sender: TObject; const ADevice: TMonitoredDevice);
///   begin
///     if (ADevice.VendorId = $0403) and (ADevice.ProductId = $6001) then
///       OpenScale(ADevice.PortName);     // 'COM3'
///   end;
///   </code>
///
///   <para>One object can be several. Plugging in a USB serial converter arrives once as a USB device and once
///   as a serial port. A USB device with several functions may also arrive once per function. Leave only what you use
///   in <c>Kinds</c>, and tell whether it is the same object by <c>ContainerId</c>.</para>
///   <para>Drives are reported after waiting up to 3 seconds for a letter to be assigned. If there is still no
///   letter (a hidden partition), <c>Paths</c> is empty. Network drives and <c>subst</c> are not devices and do not
///   arrive, and inserting a card into a card reader may not either, depending on the reader.</para>
///   <para>Warning: the removal notice arrives after the device is already gone. A port or file in use may raise errors
///   before that.</para>
/// </remarks>
unit System.DeviceMonitor;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when devices cannot be listed or monitored. <c>ErrorCode</c> is the Windows error code.</summary>
  EDeviceMonitor = class(EOSError);

  /// <summary>Kind of device.</summary>
  TMonitoredDeviceKind = (
    /// <summary>Everything plugged into USB (except hubs).</summary>
    dkUsb,
    /// <summary>COM ports. USB serial converters, scales and terminals are included.</summary>
    dkSerialPort,
    /// <summary>A drive volume.</summary>
    dkDrive,
    /// <summary>Input devices (HID) such as keyboards, mice and barcode scanners that type like a keyboard.</summary>
    dkHid
  );
  TMonitoredDeviceKinds = set of TMonitoredDeviceKind;

  /// <summary>One device.</summary>
  TMonitoredDevice = record
    Kind: TMonitoredDeviceKind;
    /// <summary>Name to show.</summary>
    Name: string;
    Manufacturer: string;
    /// <summary>Name of the serial port: <c>COM3</c>.</summary>
    PortName: string;
    /// <summary>Places of the drive: <c>E:\</c>, or the folder if mounted in a folder.</summary>
    Paths: TArray<string>;
    /// <summary>USB vendor and product IDs. 0 if not USB or unknown.</summary>
    VendorId: Word;
    ProductId: Word;
    /// <summary>A name unique to each device. The same when replugged in the same port. A device with a serial number
///   keeps it even on another port.</summary>
    InstanceId: string;
    /// <summary>A value shared by the devices that come from one physical object.</summary>
    ContainerId: string;
    /// <summary>Path Windows uses to open this device.</summary>
    InterfacePath: string;
    /// <summary>Windows error code of why details could not be read. If not 0, empty values above mean "unknown", not
///   "none".</summary>
    DetailError: Cardinal;
  end;

  TMonitoredDeviceEvent = procedure(Sender: TObject; const ADevice: TMonitoredDevice) of object;
  TMonitoredDeviceProc = reference to procedure(const ADevice: TMonitoredDevice);
  TMonitoredDeviceReader = reference to function(AKind: TMonitoredDeviceKind; const AInterfacePath: string): TMonitoredDevice;

  /// <summary>Remembers plugged devices: a removed one cannot be queried, so what was read before removal is given.</summary>
  TMonitoredDeviceTable = class
  strict private
    type
      TWaiting = record
        Deadline: UInt64;
        Device: TMonitoredDevice;
      end;
    var
      FItems: TDictionary<string, TMonitoredDevice>;
      FReader: TMonitoredDeviceReader;
      { Drives waiting for a letter to be assigned }
      FWaiting: TDictionary<string, TWaiting>;
  public
    constructor Create(const AReader: TMonitoredDeviceReader);
    destructor Destroy; override;

    /// <summary>Remembers without notifying. Those already plugged in when turned on.</summary>
    procedure Add(const ADevice: TMonitoredDevice);
    /// <summary>Plugged in. Calls <c>AConnected</c> if it can be reported now. Just returns for a known device.</summary>
    procedure Arrived(AKind: TMonitoredDeviceKind; const AInterfacePath: string; ATick: UInt64; const AConnected: TMonitoredDeviceProc);
    /// <summary>Removed. Calls <c>ADisconnected</c> if its plugging in had been reported.</summary>
    procedure Removed(const AInterfacePath: string; const ADisconnected: TMonitoredDeviceProc);
    /// <summary>Looks at the waiting drives again. Returns time (ms) until the next look, or <c>INFINITE</c> if none.</summary>
    function  CheckWaiting(ATick: UInt64; const AConnected: TMonitoredDeviceProc): Cardinal;
  end;

  /// <summary>Device monitoring.</summary>
  TDeviceMonitor = class(TSystemMonitor)
  strict private
    FKinds: TMonitoredDeviceKinds;

    FOnConnect: TMonitoredDeviceEvent;
    FOnDisconnect: TMonitoredDeviceEvent;
    procedure SetKinds(AValue: TMonitoredDeviceKinds);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoConnect(const ADevice: TMonitoredDevice);
    procedure DoDisconnect(const ADevice: TMonitoredDevice);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Devices plugged in now. Monitoring need not be on.</summary>
    class function Devices(AKinds: TMonitoredDeviceKinds = [dkUsb, dkSerialPort, dkDrive]): TArray<TMonitoredDevice>; static;
  published
    /// <summary>Kinds to monitor.</summary>
    property Kinds: TMonitoredDeviceKinds read FKinds write SetKinds default [dkUsb, dkSerialPort, dkDrive];

    /// <summary>When plugged in. Those already plugged in when turned on do not arrive (<see cref="Devices"/>).</summary>
    property OnConnect: TMonitoredDeviceEvent read FOnConnect write FOnConnect;
    /// <summary>When removed. The device's content is what was read before removal.</summary>
    property OnDisconnect: TMonitoredDeviceEvent read FOnDisconnect write FOnDisconnect;
  end;

resourcestring
  SDevicesListFailed = '장치 목록을 읽지 못했습니다: %s';
  SDevicesWatchFailed = '장치를 감시하지 못했습니다: %s';
  SDevicesNothingToWatch = '감시할 장치의 종류를 정하지 않았습니다.';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.StrUtils,
  Winapi.Windows,
  Win32.Devices.DeviceAndDriverInstallation,
  Win32.Devices.HumanInterfaceDevice,
  Win32.Devices.Properties,
  Win32.Devices.Usb,
  Win32.Foundation,
  Win32.Storage.FileSystem,
  Win32.System.Ioctl,
  Win32.System.Registry;
{$ENDREGION}

const
  DRIVE_LETTER_WAIT_MS = 3000;
  DRIVE_LETTER_STEP_MS = 200;

  INTERFACE_CLASSES: array[TMonitoredDeviceKind] of TGUID = (
    '{A5DCBF10-6530-11D2-901F-00C04FB951ED}',   { GUID_DEVINTERFACE_USB_DEVICE }
    '{86E0D1E0-8089-11D0-9CE4-08003E301F73}',   { GUID_DEVINTERFACE_COMPORT }
    '{53F5630D-B6BF-11D0-94F2-00A0C91EFB8B}',   { GUID_DEVINTERFACE_VOLUME }
    '{4D1E55B2-F16F-11CF-88CB-001111000030}');  { GUID_DEVINTERFACE_HID }

  { devpkey.h. 메타데이터에는 있지만 상수로 만들지 못하는 꼴이라 여기에 적는다. }
  DEVPKEY_Device_InstanceId: DEVPROPKEY = (fmtid: '{78C34FC8-104A-4ACA-9EA4-524D52996E57}'; pid: 256);
  DEVPKEY_Device_ContainerId: DEVPROPKEY = (fmtid: '{8C7ED206-3F8A-4827-B3AB-AE9E1FAEFC6C}'; pid: 2);
  DEVPKEY_Device_DeviceDesc: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 2);
  DEVPKEY_Device_Manufacturer: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 13);
  DEVPKEY_Device_FriendlyName: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 14);
  DEVPKEY_Device_BusReportedDeviceDesc: DEVPROPKEY = (fmtid: '{540B947E-8B40-45BC-A8A2-6A0B894CBDA2}'; pid: 4);

type
  TDeviceNotice = record
    Arrival: Boolean;
    InterfacePath: string;
    Kind: TMonitoredDeviceKind;
  end;

  TDeviceSession = class;

  { 등록 하나. Windows 가 부를 때 종류를 안다. }
  TDeviceRegistration = class
  public
    Handle: HCMNOTIFICATION;
    Kind: TMonitoredDeviceKind;
    Session: TDeviceSession;
    destructor Destroy; override;
  end;

  TDeviceSession = class(TMonitorSession)
  strict private
    FKinds: TMonitoredDeviceKinds;
    FLock: TObject;
    FMonitor: TDeviceMonitor;
    FNotices: TQueue<TDeviceNotice>;
    FRegistrations: TObjectList<TDeviceRegistration>;
    FSignal: THandle;
    FTable: TMonitoredDeviceTable;
    procedure Connected(const ADevice: TMonitoredDevice);
    procedure Disconnected(const ADevice: TMonitoredDevice);
    procedure HandleNotices;
    function  TakeNotice(out ANotice: TDeviceNotice): Boolean;
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TDeviceMonitor);
    destructor Destroy; override;
    { Windows 의 스레드에서 }
    procedure Notice(AKind: TMonitoredDeviceKind; AArrival: Boolean; const AInterfacePath: string);
  end;

procedure RaiseDevice(AText: PResStringRec; ACode: Cardinal);
begin
  var Error := EDeviceMonitor.Create(SRes(AText, [SysErrorMessage(Integer(ACode))]));
  Error.ErrorCode := Integer(ACode);
  raise Error;
end;

function ErrorOf(AResult: CONFIGRET): Cardinal;
begin
  Result := CM_MapCrToWin32Err(AResult, ERROR_GEN_FAILURE);
end;

{$REGION '장치의 내용'}
function InterfaceText(const AInterfacePath: string; const AKey: DEVPROPKEY; out AText: string): CONFIGRET;
begin
  AText := '';
  var Buffer: array[0..1023] of WideChar;
  var Size: Cardinal := SizeOf(Buffer);
  var Kind: DEVPROPTYPE := 0;
  Result := CM_Get_Device_Interface_PropertyW(PWideChar(AInterfacePath), AKey, Kind, PByte(@Buffer[0]), @Size, 0);
  if (Result = CR_SUCCESS) and (Kind = DEVPROP_TYPE_STRING) then
    AText := string(PWideChar(@Buffer[0]));
end;

{ 없거나 읽지 못하면 빈 글: 장치마다 있는 것이 다르다 }
function NodeText(ANode: Cardinal; const AKey: DEVPROPKEY): string;
begin
  Result := '';
  var Buffer: array[0..1023] of WideChar;
  var Size: Cardinal := SizeOf(Buffer);
  var Kind: DEVPROPTYPE := 0;
  if (CM_Get_DevNode_PropertyW(ANode, AKey, Kind, PByte(@Buffer[0]), @Size, 0) = CR_SUCCESS) and (Kind = DEVPROP_TYPE_STRING) then
    Result := string(PWideChar(@Buffer[0]));
end;

function NodeContainer(ANode: Cardinal): string;
begin
  Result := '';
  var Id: TGUID;
  var Size: Cardinal := SizeOf(Id);
  var Kind: DEVPROPTYPE := 0;
  if (CM_Get_DevNode_PropertyW(ANode, DEVPKEY_Device_ContainerId, Kind, PByte(@Id), @Size, 0) = CR_SUCCESS) and (Kind = DEVPROP_TYPE_GUID) then
    Result := GUIDToString(Id);
end;

{ COM3: 드라이버가 장치의 레지스트리에 적는다 }
function NodePort(ANode: Cardinal): string;
begin
  Result := '';
  var Key: HKEY := 0;
  if CM_Open_DevNode_Key(ANode, KEY_QUERY_VALUE, 0, RegDisposition_OpenExisting, Key, CM_REGISTRY_HARDWARE) <> CR_SUCCESS then
    Exit;

  var Buffer: array[0..255] of WideChar;
  var Size: Cardinal := SizeOf(Buffer);
  if RegGetValueW(Key, nil, 'PortName', RRF_RT_REG_SZ, nil, @Buffer[0], @Size) = ERROR_SUCCESS then
    Result := string(PWideChar(@Buffer[0]));
  RegCloseKey(Key);
end;

{ USB\VID_0403&PID_6001\A50285BI, FTDIBUS\VID_0403+PID_6001+... }
function UsbNumber(const AInstanceId, ATag: string): Word;
begin
  Result := 0;
  var At := AInstanceId.ToUpper.IndexOf(ATag);
  if At >= 0 then
    Result := Word(StrToIntDef('$' + AInstanceId.Substring(At + ATag.Length, 4), 0));
end;

function VolumePaths(const AInterfacePath: string): TArray<string>;
begin
  Result := nil;
  var Mount := AInterfacePath + '\';
  var Volume: array[0..63] of WideChar;
  if not GetVolumeNameForVolumeMountPointW(PWideChar(Mount), @Volume[0], Length(Volume)) then
    Exit;

  var Buffer: TArray<WideChar>;
  SetLength(Buffer, 1024);
  var Needed: Cardinal := 0;
  if not GetVolumePathNamesForVolumeNameW(@Volume[0], @Buffer[0], Length(Buffer), Needed) then
  begin
    if GetLastError <> ERROR_MORE_DATA then
      Exit;
    SetLength(Buffer, Needed);
    if not GetVolumePathNamesForVolumeNameW(@Volume[0], @Buffer[0], Length(Buffer), Needed) then
      Exit;
  end;

  var Entry := PWideChar(@Buffer[0]);
  while Entry^ <> #0 do
  begin
    var Path := string(Entry);
    Result := Result + [Path];
    Inc(Entry, Path.Length + 1);
  end;
end;

function ReadDevice(AKind: TMonitoredDeviceKind; const AInterfacePath: string): TMonitoredDevice;
begin
  Result := Default(TMonitoredDevice);
  Result.Kind := AKind;
  Result.InterfacePath := AInterfacePath;
  if AKind = dkDrive then
    Result.Paths := VolumePaths(AInterfacePath);

  var Node: Cardinal := 0;
  var Code := InterfaceText(AInterfacePath, DEVPKEY_Device_InstanceId, Result.InstanceId);
  if Code = CR_SUCCESS then
    Code := CM_Locate_DevNodeW(Node, PWideChar(Result.InstanceId), CM_LOCATE_DEVNODE_NORMAL);
  if Code <> CR_SUCCESS then
  begin
    Result.DetailError := ErrorOf(Code);
    Exit;
  end;

  { USB 는 장치가 스스로 말한 이름이 쓸모 있다: Windows 의 이름은 "USB 복합 장치" 같은 것이다 }
  if AKind <> dkSerialPort then
    Result.Name := NodeText(Node, DEVPKEY_Device_BusReportedDeviceDesc);
  if Result.Name = '' then
    Result.Name := NodeText(Node, DEVPKEY_Device_FriendlyName);
  if Result.Name = '' then
    Result.Name := NodeText(Node, DEVPKEY_Device_DeviceDesc);
  Result.Manufacturer := NodeText(Node, DEVPKEY_Device_Manufacturer);
  Result.ContainerId := NodeContainer(Node);
  if AKind = dkSerialPort then
    Result.PortName := NodePort(Node);
  Result.VendorId := UsbNumber(Result.InstanceId, 'VID_');
  Result.ProductId := UsbNumber(Result.InstanceId, 'PID_');
end;

function InterfacePaths(AKind: TMonitoredDeviceKind): TArray<string>;
begin
  Result := nil;
  var Buffer: TArray<WideChar> := nil;
  var Code: CONFIGRET;
  repeat
    var Size: Cardinal := 0;
    Code := CM_Get_Device_Interface_List_SizeW(Size, INTERFACE_CLASSES[AKind], nil, CM_GET_DEVICE_INTERFACE_LIST_PRESENT);
    if Code <> CR_SUCCESS then
      Break;
    SetLength(Buffer, Size + 1);
    Code := CM_Get_Device_Interface_ListW(INTERFACE_CLASSES[AKind], nil, @Buffer[0], Size, CM_GET_DEVICE_INTERFACE_LIST_PRESENT);
    { 그 사이에 늘었으면 다시 }
  until Code <> CR_BUFFER_SMALL;
  if Code <> CR_SUCCESS then
    RaiseDevice(@SDevicesListFailed, ErrorOf(Code));

  var Entry := PWideChar(@Buffer[0]);
  while Entry^ <> #0 do
  begin
    var Path := string(Entry);
    Result := Result + [Path];
    Inc(Entry, Path.Length + 1);
  end;
end;
{$ENDREGION}

{$REGION 'TMonitoredDeviceTable'}
constructor TMonitoredDeviceTable.Create(const AReader: TMonitoredDeviceReader);
begin
  inherited Create;
  FReader := AReader;
  FItems := TDictionary<string, TMonitoredDevice>.Create;
  FWaiting := TDictionary<string, TWaiting>.Create;
end;

destructor TMonitoredDeviceTable.Destroy;
begin
  FWaiting.Free;
  FItems.Free;
  inherited;
end;

procedure TMonitoredDeviceTable.Add(const ADevice: TMonitoredDevice);
begin
  { 알림의 경로는 목록의 경로와 대소문자가 다르다 }
  FItems.AddOrSetValue(ADevice.InterfacePath.ToUpper, ADevice);
end;

procedure TMonitoredDeviceTable.Arrived(AKind: TMonitoredDeviceKind; const AInterfacePath: string; ATick: UInt64;
  const AConnected: TMonitoredDeviceProc);
begin
  var Key := AInterfacePath.ToUpper;
  if FItems.ContainsKey(Key) or FWaiting.ContainsKey(Key) then
    Exit;

  var Device := FReader(AKind, AInterfacePath);
  if (AKind = dkDrive) and (Device.Paths = nil) then
  begin
    var Item: TWaiting;
    Item.Device := Device;
    Item.Deadline := ATick + DRIVE_LETTER_WAIT_MS;
    FWaiting.Add(Key, Item);
    Exit;
  end;

  FItems.Add(Key, Device);
  AConnected(Device);
end;

function TMonitoredDeviceTable.CheckWaiting(ATick: UInt64; const AConnected: TMonitoredDeviceProc): Cardinal;
begin
  for var Key in FWaiting.Keys.ToArray do
  begin
    var Item := FWaiting[Key];
    var Device := FReader(Item.Device.Kind, Item.Device.InterfacePath);
    if (Device.Paths = nil) and (ATick < Item.Deadline) then
      Continue;

    FWaiting.Remove(Key);
    FItems.Add(Key, Device);
    AConnected(Device);
  end;

  Result := INFINITE;
  if FWaiting.Count > 0 then
    Result := DRIVE_LETTER_STEP_MS;
end;

procedure TMonitoredDeviceTable.Removed(const AInterfacePath: string; const ADisconnected: TMonitoredDeviceProc);
begin
  var Key := AInterfacePath.ToUpper;
  FWaiting.Remove(Key);

  var Device: TMonitoredDevice;
  if not FItems.TryGetValue(Key, Device) then
    Exit;
  FItems.Remove(Key);
  ADisconnected(Device);
end;
{$ENDREGION}

{ Windows 의 스레드에서 온다. 적어 두고 세션을 깨우기만 한다. }
function DeviceNotice(ANotify: HCMNOTIFICATION; AContext: Pointer; AAction: CM_NOTIFY_ACTION; AData: PCM_NOTIFY_EVENT_DATA;
  ADataSize: Cardinal): Cardinal; stdcall;
begin
  Result := ERROR_SUCCESS;
  if not (AAction in [CM_NOTIFY_ACTION_DEVICEINTERFACEARRIVAL, CM_NOTIFY_ACTION_DEVICEINTERFACEREMOVAL]) then
    Exit;
  var Registration := TDeviceRegistration(AContext);
  Registration.Session.Notice(Registration.Kind, AAction = CM_NOTIFY_ACTION_DEVICEINTERFACEARRIVAL,
    string(PWideChar(@AData.u.DeviceInterface.SymbolicLink[0])));
end;

{$REGION 'TDeviceRegistration'}
destructor TDeviceRegistration.Destroy;
begin
  { 도는 콜백이 끝날 때까지 기다린다 }
  if Handle <> 0 then
    CM_Unregister_Notification(Handle);
  inherited;
end;
{$ENDREGION}

{$REGION 'TDeviceSession'}
constructor TDeviceSession.Create(AMonitor: TDeviceMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FKinds := AMonitor.Kinds;
  FLock := TObject.Create;
  FNotices := TQueue<TDeviceNotice>.Create;
  FRegistrations := TObjectList<TDeviceRegistration>.Create(True);
  FTable := TMonitoredDeviceTable.Create(ReadDevice);
  FSignal := CreateEvent(nil, False, False, nil);
  if FSignal = 0 then
    RaiseLastOSError;
end;

destructor TDeviceSession.Destroy;
begin
  FRegistrations.Free;
  FTable.Free;
  FNotices.Free;
  FLock.Free;
  if FSignal <> 0 then
    CloseHandle(FSignal);
  inherited;
end;

procedure TDeviceSession.Close;
begin
  FRegistrations.Clear;
end;

procedure TDeviceSession.Connected(const ADevice: TMonitoredDevice);
begin
  var Monitor := FMonitor;
  var Device := ADevice;
  Post(
    procedure
    begin
      Monitor.DoConnect(Device);
    end);
end;

procedure TDeviceSession.Disconnected(const ADevice: TMonitoredDevice);
begin
  var Monitor := FMonitor;
  var Device := ADevice;
  Post(
    procedure
    begin
      Monitor.DoDisconnect(Device);
    end);
end;

procedure TDeviceSession.HandleNotices;
begin
  var Item: TDeviceNotice;
  while TakeNotice(Item) do
  begin
    if Item.Arrival then
      FTable.Arrived(Item.Kind, Item.InterfacePath, GetTickCount64, Connected)
    else
      FTable.Removed(Item.InterfacePath, Disconnected);
  end;
end;

procedure TDeviceSession.Notice(AKind: TMonitoredDeviceKind; AArrival: Boolean; const AInterfacePath: string);
begin
  var Item: TDeviceNotice;
  Item.Arrival := AArrival;
  Item.Kind := AKind;
  Item.InterfacePath := AInterfacePath;

  TMonitor.Enter(FLock);
  try
    FNotices.Enqueue(Item);
  finally
    TMonitor.Exit(FLock);
  end;
  SetEvent(FSignal);
end;

procedure TDeviceSession.Open;
begin
  if FKinds = [] then
    raise EDeviceMonitor.Create(SRes(@SDevicesNothingToWatch));

  { 등록하고 나서 나열한다: 그 사이에 꽂은 것을 놓치지 않는다. 그런 것은 이미 아는 장치가 되어 두 번 오지 않는다. }
  for var Kind in FKinds do
  begin
    var Registration := TDeviceRegistration.Create;
    FRegistrations.Add(Registration);
    Registration.Kind := Kind;
    Registration.Session := Self;

    var Filter := Default(CM_NOTIFY_FILTER);
    Filter.cbSize := SizeOf(Filter);
    Filter.FilterType := CM_NOTIFY_FILTER_TYPE_DEVICEINTERFACE;
    Filter.u.DeviceInterface.ClassGuid := INTERFACE_CLASSES[Kind];
    var Code := CM_Register_Notification(@Filter, Registration, @DeviceNotice, @Registration.Handle);
    if Code <> CR_SUCCESS then
      RaiseDevice(@SDevicesWatchFailed, ErrorOf(Code));
  end;

  for var Device in TDeviceMonitor.Devices(FKinds) do
    FTable.Add(Device);
end;

procedure TDeviceSession.Run;
begin
  var Timeout: Cardinal := INFINITE;
  var Ignored: Integer;
  while Wait([FSignal], Timeout, Ignored) <> mwStopped do
  begin
    HandleNotices;
    Timeout := FTable.CheckWaiting(GetTickCount64, Connected);
  end;
end;

function TDeviceSession.TakeNotice(out ANotice: TDeviceNotice): Boolean;
begin
  TMonitor.Enter(FLock);
  try
    Result := FNotices.Count > 0;
    if Result then
      ANotice := FNotices.Dequeue;
  finally
    TMonitor.Exit(FLock);
  end;
end;
{$ENDREGION}

{$REGION 'TDeviceMonitor'}
constructor TDeviceMonitor.Create(AOwner: TComponent);
begin
  inherited;
  FKinds := [dkUsb, dkSerialPort, dkDrive];
end;

function TDeviceMonitor.CreateSession: IMonitorSession;
begin
  Result := TDeviceSession.Create(Self);
end;

class function TDeviceMonitor.Devices(AKinds: TMonitoredDeviceKinds): TArray<TMonitoredDevice>;
begin
  Result := nil;
  for var Kind in AKinds do
  begin
    for var Path in InterfacePaths(Kind) do
      Result := Result + [ReadDevice(Kind, Path)];
  end;
end;

procedure TDeviceMonitor.DoConnect(const ADevice: TMonitoredDevice);
begin
  if Assigned(FOnConnect) then
    FOnConnect(Self, ADevice);
end;

procedure TDeviceMonitor.DoDisconnect(const ADevice: TMonitoredDevice);
begin
  if Assigned(FOnDisconnect) then
    FOnDisconnect(Self, ADevice);
end;

procedure TDeviceMonitor.SetKinds(AValue: TMonitoredDeviceKinds);
begin
  if FKinds = AValue then
    Exit;

  FKinds := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  DeviceMonitorResStrings: array[0..2] of TResStringItem;

initialization
  DeviceMonitorResStrings[0].Res := @SDevicesListFailed; DeviceMonitorResStrings[0].Name := 'SDevicesListFailed';
  DeviceMonitorResStrings[1].Res := @SDevicesWatchFailed; DeviceMonitorResStrings[1].Name := 'SDevicesWatchFailed';
  DeviceMonitorResStrings[2].Res := @SDevicesNothingToWatch; DeviceMonitorResStrings[2].Name := 'SDevicesNothingToWatch';
  RegisterLangStrings('System.DeviceMonitor', DeviceMonitorResStrings);

finalization
  UnregisterLangStrings(DeviceMonitorResStrings);

end.
