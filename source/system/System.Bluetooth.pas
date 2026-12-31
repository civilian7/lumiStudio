/// <summary>
///   Reads the Bluetooth radios of this PC and the paired devices. Does not discover or pair new devices.
/// </summary>
/// <remarks>
///   <code>
///   for var Device in TBluetooth.Devices do
///     if Device.Connected then
///       Memo1.Lines.Add(Device.Name);
///   </code>
///
///   <para>What does not appear. This Windows API gives classic Bluetooth (BR/EDR) devices. Devices that only use
///   low energy (LE) (many mice and sensors) do not appear.</para>
///   <para>Administrator rights are not needed. If there is no radio or it is off, or on Windows without Bluetooth
///   support (Server), <c>Radios</c> is empty. May be called from any thread.</para>
/// </remarks>
unit System.Bluetooth;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>The kind the device reports for itself.</summary>
  TBluetoothKind = (bkOther, bkComputer, bkPhone, bkNetwork, bkAudio, bkInput, bkImaging, bkWearable, bkToy, bkHealth);

  /// <summary>A radio of this PC.</summary>
  TBluetoothRadio = record
    /// <summary>Name visible to others nearby. Usually the PC's name.</summary>
    Name: string;
    /// <summary><c>A0:B1:C2:D3:E4:F5</c>.</summary>
    Address: string;
  end;

  /// <summary>A paired device.</summary>
  TBluetoothDevice = record
    Name: string;
    Address: string;
    Kind: TBluetoothKind;
    /// <summary>Whether it is connected now.</summary>
    Connected: Boolean;
    /// <summary>Whether it is authenticated and paired. If False this PC only remembers it.</summary>
    Paired: Boolean;
  end;

  /// <summary>Bluetooth query.</summary>
  TBluetooth = class
  public
    /// <summary>Radios that are on. Empty array if none.</summary>
    class function Radios: TArray<TBluetoothRadio>; static;
    /// <summary>Paired or remembered devices. Raises (<c>EOSError</c>) if there is no radio: different from having no paired devices.</summary>
    class function Devices: TArray<TBluetoothDevice>; static;
  end;

resourcestring
  SBluetoothFailed = '블루투스를 읽지 못했습니다: %s';
  SBluetoothNoRadio = '이 PC 에 블루투스가 없거나 꺼져 있습니다.';

implementation

{$REGION 'uses'}
uses
  System.DllLoader,
  System.Lang,
  Winapi.Windows,
  Win32.Devices.Bluetooth,
  Win32.Foundation;
{$ENDREGION}

procedure RaiseCode(const AText: string; ACode: Cardinal);
begin
  var Error := EOSError.Create(AText);
  Error.ErrorCode := ACode;
  raise Error;
end;

procedure RaiseLast(ACode: Cardinal);
begin
  RaiseCode(SRes(@SBluetoothFailed, [SysErrorMessage(Integer(ACode)).Trim]), ACode);
end;

{ Windows 는 낮은 바이트부터 담는다 }
function AddressText(const AAddress: BLUETOOTH_ADDRESS): string;
begin
  Result := '';
  for var I := 5 downto 0 do
  begin
    Result := Result + IntToHex(AAddress.rgBytes[I], 2);
    if I > 0 then
      Result := Result + ':';
  end;
end;

{ 블루투스 표준의 Class of Device: 8~12번 비트가 큰 갈래다 }
function KindOf(AClass: Cardinal): TBluetoothKind;
begin
  case (AClass shr 8) and $1F of
    1: Result := bkComputer;
    2: Result := bkPhone;
    3: Result := bkNetwork;
    4: Result := bkAudio;
    5: Result := bkInput;
    6: Result := bkImaging;
    7: Result := bkWearable;
    8: Result := bkToy;
    9: Result := bkHealth;
  else
    Result := bkOther;
  end;
end;

{$REGION 'TBluetooth'}
class function TBluetooth.Radios: TArray<TBluetoothRadio>;
begin
  Result := nil;
  { Windows Server 에는 없을 수 있다: 쓸 라디오가 없는 것과 같다 }
  if not TDllLoader.HasSystemLibrary('bluetoothapis.dll') then
    Exit;

  var Params: BLUETOOTH_FIND_RADIO_PARAMS;
  Params.dwSize := SizeOf(Params);
  var Radio: THandle := 0;
  var Find := BluetoothFindFirstRadio(Params, Radio);
  if Find = 0 then
  begin
    var Code := GetLastError;
    if Code <> ERROR_NO_MORE_ITEMS then
      RaiseLast(Code);
    Exit;
  end;

  try
    repeat
      var Info := Default(BLUETOOTH_RADIO_INFO);
      Info.dwSize := SizeOf(Info);
      var Code := BluetoothGetRadioInfo(Radio, Info);
      CloseHandle(Radio);
      if Code <> ERROR_SUCCESS then
        RaiseLast(Code);

      var Item: TBluetoothRadio;
      Item.Name := string(PWideChar(@Info.szName[0]));
      Item.Address := AddressText(Info.address);
      Result := Result + [Item];
    until not BluetoothFindNextRadio(Find, Radio);
  finally
    BluetoothFindRadioClose(Find);
  end;
end;

class function TBluetooth.Devices: TArray<TBluetoothDevice>;
begin
  Result := nil;
  if Radios = nil then
    RaiseCode(SRes(@SBluetoothNoRadio), ERROR_DEVICE_NOT_CONNECTED);

  { fIssueInquiry 를 켜지 않는다: 주변을 찾아 나서지 않고 아는 장치만 }
  var Params := Default(BLUETOOTH_DEVICE_SEARCH_PARAMS);
  Params.dwSize := SizeOf(Params);
  Params.fReturnAuthenticated := True;
  Params.fReturnRemembered := True;
  Params.fReturnConnected := True;
  var Info := Default(BLUETOOTH_DEVICE_INFO);
  Info.dwSize := SizeOf(Info);
  var Find := BluetoothFindFirstDevice(Params, Info);
  if Find = 0 then
  begin
    var Code := GetLastError;
    if Code <> ERROR_NO_MORE_ITEMS then
      RaiseLast(Code);
    Exit;
  end;

  try
    repeat
      var Item: TBluetoothDevice;
      Item.Name := string(PWideChar(@Info.szName[0]));
      Item.Address := AddressText(Info.Address);
      Item.Kind := KindOf(Info.ulClassofDevice);
      Item.Connected := Info.fConnected;
      Item.Paired := Info.fAuthenticated;
      Result := Result + [Item];
      Info := Default(BLUETOOTH_DEVICE_INFO);
      Info.dwSize := SizeOf(Info);
    until not BluetoothFindNextDevice(Find, Info);
  finally
    BluetoothFindDeviceClose(Find);
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  BluetoothResStrings: array[0..1] of TResStringItem;

initialization
  BluetoothResStrings[0].Res := @SBluetoothFailed; BluetoothResStrings[0].Name := 'SBluetoothFailed';
  BluetoothResStrings[1].Res := @SBluetoothNoRadio; BluetoothResStrings[1].Name := 'SBluetoothNoRadio';
  RegisterLangStrings('System.Bluetooth', BluetoothResStrings);

finalization
  UnregisterLangStrings(BluetoothResStrings);

end.
