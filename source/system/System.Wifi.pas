/// <summary>
///   Wi-Fi 어댑터, 지금의 연결, 보이는 네트워크를 읽습니다. 연결을 바꾸거나 저장된 암호를 읽지 않습니다.
/// </summary>
/// <remarks>
///   <code>
///   for var Adapter in TWifi.Adapters do
///     if Adapter.State = wsConnected then
///       Memo1.Lines.Add(TWifi.Connection(Adapter.Id).Ssid);
///   </code>
///
///   <para><b>위치 권한.</b> 보이는 네트워크로 있는 곳을 알 수 있어, Windows 11 24H2 부터는 <c>Connection</c> 과 <c>Networks</c> 에 위치 권한이
///   있어야 한다. 처음 부를 때 Windows 가 사용자에게 물을 수 있으니, 사용자가 까닭을 알 수 있는 때(단추를 눌렀을 때)
///   부른다. 권한이 없으면 예외가 난다. <c>Adapters</c> 에는 필요 없다.</para>
///   <para>Wi-Fi 가 없는 PC 는 <c>Available</c> 이 False 이고, 다른 메서드는 예외(<c>EOSError</c>)가 난다. 어느 스레드에서 불러도
///   된다.</para>
/// </remarks>
unit System.Wifi;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>어댑터의 상태.</summary>
  TWifiState = (wsNotReady, wsDisconnected, wsConnecting, wsConnected, wsDisconnecting, wsAdHoc);

  /// <summary>네트워크의 보안 방식.</summary>
  TWifiSecurity = (
    /// <summary>모르는 방식.</summary>
    wcUnknown,
    /// <summary>암호가 없고 암호화도 하지 않는다.</summary>
    wcOpen,
    /// <summary>암호 없이 암호화한다(OWE).</summary>
    wcEnhancedOpen,
    /// <summary>안전하지 않은 옛 방식.</summary>
    wcWep,
    wcWpaPersonal,
    wcWpaEnterprise,
    wcWpa2Personal,
    wcWpa2Enterprise,
    wcWpa3Personal,
    wcWpa3Enterprise
  );

  /// <summary>어댑터.</summary>
  TWifiAdapter = record
    Id: TGUID;
    Description: string;
    State: TWifiState;
  end;

  /// <summary>지금의 연결.</summary>
  TWifiConnection = record
    /// <summary>연결되어 있는지. False 면 나머지는 비어 있다.</summary>
    Connected: Boolean;
    Ssid: string;
    /// <summary>저장된 프로필의 이름.</summary>
    ProfileName: string;
    /// <summary>공유기의 주소(BSSID).</summary>
    AccessPoint: string;
    /// <summary>신호 세기, 0~100.</summary>
    SignalPercent: Integer;
    ReceiveKbps: Cardinal;
    TransmitKbps: Cardinal;
    Security: TWifiSecurity;
  end;

  /// <summary>보이는 네트워크.</summary>
  TWifiNetwork = record
    /// <summary>이름. 숨긴 네트워크면 빈 글.</summary>
    Ssid: string;
    SignalPercent: Integer;
    Security: TWifiSecurity;
    /// <summary>지금 연결된 네트워크인지.</summary>
    Connected: Boolean;
    /// <summary>프로필이 저장되어 있는지.</summary>
    Saved: Boolean;
    /// <summary>같은 이름의 공유기 수.</summary>
    AccessPointCount: Integer;
  end;

  /// <summary>Wi-Fi 조회.</summary>
  TWifi = class
  public
    /// <summary>Wi-Fi 서비스가 돌고 어댑터가 있는지.</summary>
    class function Available: Boolean; static;
    class function Adapters: TArray<TWifiAdapter>; static;
    /// <summary>어댑터의 지금 연결. 위치 권한이 있어야 할 수 있다.</summary>
    class function Connection(const AAdapterId: TGUID): TWifiConnection; static;
    /// <summary>어댑터에서 보이는 네트워크, 신호가 센 것부터. Windows 가 마지막으로 찾은 것이다. 위치 권한이 있어야 할 수 있다.</summary>
    class function Networks(const AAdapterId: TGUID): TArray<TWifiNetwork>; static;
  end;

resourcestring
  SWifiFailed = 'Wi-Fi 를 읽지 못했습니다: %s';
  SWifiNotRunning = 'Wi-Fi 를 읽지 못했습니다. 이 PC 에 Wi-Fi 가 없거나 WLAN AutoConfig 서비스가 돌지 않습니다.';
  SWifiNoLocation = 'Wi-Fi 네트워크를 읽을 권한이 없습니다. Windows 설정의 개인 정보 및 보안 > 위치에서 데스크톱 앱의 위치 액세스를 켜십시오.';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Lang,
  Winapi.Windows,
  Win32.Foundation,
  Win32.NetworkManagement.WiFi;
{$ENDREGION}

const
  { Windows 10 이후 }
  CLIENT_VERSION = 2;

procedure Check(ACode: Cardinal);
begin
  if ACode = ERROR_SUCCESS then
    Exit;
  var Text: string;
  case ACode of
    ERROR_SERVICE_NOT_ACTIVE, ERROR_SERVICE_DISABLED, ERROR_SERVICE_DOES_NOT_EXIST, ERROR_MOD_NOT_FOUND: Text := SRes(@SWifiNotRunning);
    ERROR_ACCESS_DENIED: Text := SRes(@SWifiNoLocation);
  else
    Text := SRes(@SWifiFailed, [SysErrorMessage(Integer(ACode)).Trim]);
  end;
  var Error := EOSError.Create(Text);
  Error.ErrorCode := ACode;
  raise Error;
end;

function TryOpen(out AClient: THandle): Cardinal;
begin
  AClient := 0;
  { Windows Server 에는 무선 기능을 넣기 전까지 이 DLL 이 없다 }
  var Module := LoadLibraryExW('wlanapi.dll', 0, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if Module = 0 then
    Exit(ERROR_MOD_NOT_FOUND);
  var Version: Cardinal := 0;
  Result := WlanOpenHandle(CLIENT_VERSION, nil, Version, AClient);
end;

function OpenClient: THandle;
begin
  Check(TryOpen(Result));
end;

{ 이름은 바이트다. 표준은 글자 방식을 정하지 않지만 거의 모두 UTF-8 이다. }
function SsidText(const ASsid: DOT11_SSID): string;
begin
  var Raw: TBytes;
  var Count: Integer := ASsid.uSSIDLength;
  if Count > Length(ASsid.ucSSID) then
    Count := Length(ASsid.ucSSID);
  SetLength(Raw, Count);
  if Count > 0 then
    Move(ASsid.ucSSID[0], Raw[0], Count);
  Result := TEncoding.UTF8.GetString(Raw);
end;

function SecurityOf(AAuth: DOT11_AUTH_ALGORITHM; ACipher: DOT11_CIPHER_ALGORITHM): TWifiSecurity;
begin
  case AAuth of
    DOT11_AUTH_ALGO_80211_OPEN: Result := if ACipher = DOT11_CIPHER_ALGO_NONE then wcOpen else wcWep;
    DOT11_AUTH_ALGO_80211_SHARED_KEY: Result := wcWep;
    DOT11_AUTH_ALGO_WPA: Result := wcWpaEnterprise;
    DOT11_AUTH_ALGO_WPA_PSK: Result := wcWpaPersonal;
    DOT11_AUTH_ALGO_RSNA: Result := wcWpa2Enterprise;
    DOT11_AUTH_ALGO_RSNA_PSK: Result := wcWpa2Personal;
    DOT11_AUTH_ALGO_WPA3_ENT_192, DOT11_AUTH_ALGO_WPA3_ENT: Result := wcWpa3Enterprise;
    DOT11_AUTH_ALGO_WPA3_SAE: Result := wcWpa3Personal;
    DOT11_AUTH_ALGO_OWE: Result := wcEnhancedOpen;
  else
    Result := wcUnknown;
  end;
end;

function StateOf(AState: WLAN_INTERFACE_STATE): TWifiState;
begin
  case AState of
    wlan_interface_state_connected: Result := wsConnected;
    wlan_interface_state_ad_hoc_network_formed: Result := wsAdHoc;
    wlan_interface_state_disconnecting: Result := wsDisconnecting;
    wlan_interface_state_disconnected: Result := wsDisconnected;
    wlan_interface_state_associating, wlan_interface_state_discovering, wlan_interface_state_authenticating: Result := wsConnecting;
  else
    Result := wsNotReady;
  end;
end;

{$REGION 'TWifi'}
class function TWifi.Available: Boolean;
begin
  var Client: THandle;
  if TryOpen(Client) <> ERROR_SUCCESS then
    Exit(False);
  WlanCloseHandle(Client);
  Result := Length(Adapters) > 0;
end;

class function TWifi.Adapters: TArray<TWifiAdapter>;
begin
  Result := nil;
  var Client := OpenClient;
  var List: PWLAN_INTERFACE_INFO_LIST := nil;
  try
    Check(WlanEnumInterfaces(Client, nil, @List));
    var Entry: PWLAN_INTERFACE_INFO := @List^.InterfaceInfo[0];
    for var I := 1 to Integer(List^.dwNumberOfItems) do
    begin
      var Item: TWifiAdapter;
      Item.Id := Entry^.InterfaceGuid;
      Item.Description := string(PWideChar(@Entry^.strInterfaceDescription[0]));
      Item.State := StateOf(Entry^.isState);
      Result := Result + [Item];
      Inc(Entry);
    end;
  finally
    WlanFreeMemory(List);
    WlanCloseHandle(Client);
  end;
end;

class function TWifi.Connection(const AAdapterId: TGUID): TWifiConnection;
begin
  Result := Default(TWifiConnection);
  var Client := OpenClient;
  var Info: PWLAN_CONNECTION_ATTRIBUTES := nil;
  try
    var Size: Cardinal := 0;
    var Code := WlanQueryInterface(Client, AAdapterId, wlan_intf_opcode_current_connection, nil, Size, Info);
    { 연결되어 있지 않다 }
    if Code = ERROR_INVALID_STATE then
      Exit;
    Check(Code);
    if Info^.isState <> wlan_interface_state_connected then
      Exit;

    Result.Connected := True;
    Result.ProfileName := string(PWideChar(@Info^.strProfileName[0]));
    Result.Ssid := SsidText(Info^.wlanAssociationAttributes.dot11Ssid);
    Result.SignalPercent := Info^.wlanAssociationAttributes.wlanSignalQuality;
    Result.ReceiveKbps := Info^.wlanAssociationAttributes.ulRxRate;
    Result.TransmitKbps := Info^.wlanAssociationAttributes.ulTxRate;
    Result.Security := SecurityOf(Info^.wlanSecurityAttributes.dot11AuthAlgorithm, Info^.wlanSecurityAttributes.dot11CipherAlgorithm);
    for var I := 0 to 5 do
    begin
      if I > 0 then
        Result.AccessPoint := Result.AccessPoint + '-';
      Result.AccessPoint := Result.AccessPoint + IntToHex(Info^.wlanAssociationAttributes.dot11Bssid[I], 2);
    end;
  finally
    WlanFreeMemory(Info);
    WlanCloseHandle(Client);
  end;
end;

class function TWifi.Networks(const AAdapterId: TGUID): TArray<TWifiNetwork>;
begin
  Result := nil;
  var Client := OpenClient;
  var List: PWLAN_AVAILABLE_NETWORK_LIST_V2 := nil;
  try
    Check(WlanGetAvailableNetworkList2(Client, AAdapterId, 0, nil, @List));
    var Entry: PWLAN_AVAILABLE_NETWORK_V2 := @List^.Network[0];
    for var I := 1 to Integer(List^.dwNumberOfItems) do
    begin
      var Item: TWifiNetwork;
      Item.Ssid := SsidText(Entry^.dot11Ssid);
      Item.SignalPercent := Entry^.wlanSignalQuality;
      Item.Security := SecurityOf(Entry^.dot11DefaultAuthAlgorithm, Entry^.dot11DefaultCipherAlgorithm);
      Item.Connected := Entry^.dwFlags and WLAN_AVAILABLE_NETWORK_CONNECTED <> 0;
      Item.Saved := Entry^.dwFlags and WLAN_AVAILABLE_NETWORK_HAS_PROFILE <> 0;
      Item.AccessPointCount := Entry^.uNumberOfBssids;
      Result := Result + [Item];
      Inc(Entry);
    end;
  finally
    WlanFreeMemory(List);
    WlanCloseHandle(Client);
  end;

  TArray.Sort<TWifiNetwork>(Result, TComparer<TWifiNetwork>.Construct(
    function(const ALeft, ARight: TWifiNetwork): Integer
    begin
      Result := ARight.SignalPercent - ALeft.SignalPercent;
    end));
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  WifiResStrings: array[0..2] of TResStringItem;

initialization
  WifiResStrings[0].Res := @SWifiFailed; WifiResStrings[0].Name := 'SWifiFailed';
  WifiResStrings[1].Res := @SWifiNotRunning; WifiResStrings[1].Name := 'SWifiNotRunning';
  WifiResStrings[2].Res := @SWifiNoLocation; WifiResStrings[2].Name := 'SWifiNoLocation';
  RegisterLangStrings('System.Wifi', WifiResStrings);

finalization
  UnregisterLangStrings(WifiResStrings);

end.
