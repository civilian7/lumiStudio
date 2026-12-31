{******************************************************************************}
{                                                                              }
{       Delphi network library                                                   }
{                                                                              }
{       Local NIC enumeration: GetAdaptersAddresses wrapper                               }
{                                                                              }
{******************************************************************************}
unit Net.NetworkInterfaces;

{
  Windows GetAdaptersAddresses wrapper: NIC information (name/MAC/IP/status/MTU/speed).
  Used for ICE host candidate gathering, choosing the NIC to send WoL from, specifying the interface for multicast
  joins, and so on.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Exception raised while querying network interfaces.</summary>
  ENetworkInterface = class(Exception);

  /// <summary>Kind of NIC.</summary>
  TNicType = (ntUnknown, ntEthernet, ntWifi, ntLoopback, ntPpp, ntTunnel, ntCellular);
  /// <summary>Operational status of a NIC.</summary>
  TNicStatus = (nsUnknown, nsUp, nsDown, nsTesting, nsDormant, nsNotPresent, nsLowerLayerDown);

  /// <summary>One unicast address assigned to a NIC.</summary>
  TNicUnicastAddress = record
    IpAddress: string;          // "192.168.1.10" / "fe80::1"
    PrefixLength: Byte;
    IsIPv4: Boolean;
  end;

  /// <summary>Information of one network interface.</summary>
  TNetworkInterface = record
    AdapterName: string;        // GUID-like
    FriendlyName: string;       // 'Wi-Fi' / 'Ethernet'
    Description: string;        // Driver description
    MacAddress: string;         // 'AA:BB:CC:DD:EE:FF' (6B); '' if none
    MacBytes: TBytes;
    NicType: TNicType;
    Status: TNicStatus;
    Mtu: Cardinal;
    TransmitSpeed: UInt64;      // bps
    ReceiveSpeed: UInt64;
    IfIndex: Cardinal;
    Unicast: TArray<TNicUnicastAddress>;
    IsLoopback: Boolean;
  end;

  /// <summary>Helper that queries the list of network interfaces.</summary>
  TNetworkInterfaces = class
    /// <summary>Enumerates all NICs (IPv4+IPv6), including those whose status is not Up.</summary>
    class function GetAll: TArray<TNetworkInterface>; static;
    /// <summary>List of local host (IPv4) IPs, status=Up only.</summary>
    class function GetLocalIPv4Addresses: TArray<string>; static;
    /// <summary>Finds the first NIC by name (FriendlyName or partial Description).</summary>
    class function FindByName(const ANamePart: string;
      out ANic: TNetworkInterface): Boolean; static;
  end;

implementation

{$IFDEF LINUX}
{$I Net.NetworkInterfaces.Linux.inc}
{$ELSE}
uses
  Winapi.Windows,
  Winapi.IpTypes,
  Winapi.IpHlpApi,
  Winapi.Winsock2;

const
  AF_INET6 = 23;

function _NicTypeOf(const AIfType: ULONG): TNicType;
const
  IF_TYPE_OTHER = 1;
  IF_TYPE_ETHERNET_CSMACD = 6;
  IF_TYPE_PPP = 23;
  IF_TYPE_SOFTWARE_LOOPBACK = 24;
  IF_TYPE_TUNNEL = 131;
  IF_TYPE_IEEE80211 = 71;
  IF_TYPE_WWANPP = 243;
  IF_TYPE_WWANPP2 = 244;
begin
  case AIfType of
    IF_TYPE_ETHERNET_CSMACD: Result := ntEthernet;
    IF_TYPE_IEEE80211: Result := ntWifi;
    IF_TYPE_SOFTWARE_LOOPBACK: Result := ntLoopback;
    IF_TYPE_PPP: Result := ntPpp;
    IF_TYPE_TUNNEL: Result := ntTunnel;
    IF_TYPE_WWANPP, IF_TYPE_WWANPP2: Result := ntCellular;
  else
    Result := ntUnknown;
  end;
end;

function _StatusOf(const AStatus: Integer): TNicStatus;
begin
  case AStatus of
    1: Result := nsUp;
    2: Result := nsDown;
    3: Result := nsTesting;
    5: Result := nsDormant;
    6: Result := nsNotPresent;
    7: Result := nsLowerLayerDown;
  else
    Result := nsUnknown;
  end;
end;

function _SockAddrToIp(const ASockAddr: Pointer; out AIsIPv4: Boolean): string;
var
  LFamily: Word;
  LSa4: TSockAddrIn;
  LP: PByte;
  LV6: array[0..15] of Byte;
  LParts: array[0..7] of Word;
  I: Integer;
  Sb: TStringBuilder;
begin
  Result := '';
  LFamily := PWord(ASockAddr)^;
  AIsIPv4 := (LFamily = AF_INET);
  if (LFamily = AF_INET) then
  begin
    Move(ASockAddr^, LSa4, SizeOf(LSa4));
    Result := Format('%d.%d.%d.%d',
      [Byte(LSa4.sin_addr.S_un_b.s_b1), Byte(LSa4.sin_addr.S_un_b.s_b2),
       Byte(LSa4.sin_addr.S_un_b.s_b3), Byte(LSa4.sin_addr.S_un_b.s_b4)]);
  end
  else if (LFamily = AF_INET6) then
  begin
    // 직접 16B 추출(offset 8 부터 sin6_addr).
    LP := PByte(ASockAddr);
    Move(LP[8], LV6[0], 16);
    for I := 0 to 7 do
      LParts[I] := (Word(LV6[I * 2]) shl 8) or LV6[I * 2 + 1];
    Sb := TStringBuilder.Create;
    try
      for I := 0 to 7 do
      begin
        if (I > 0) then Sb.Append(':');
        Sb.AppendFormat('%x', [LParts[I]]);
      end;
      Result := Sb.ToString;
    finally Sb.Free; end;
  end;
end;

{$REGION 'TNetworkInterfaces'}
class function TNetworkInterfaces.GetAll: TArray<TNetworkInterface>;
const
  GAA_FLAG_SKIP_ANYCAST = $00000002;
  GAA_FLAG_SKIP_MULTICAST = $00000004;
  GAA_FLAG_SKIP_DNS_SERVER = $00000008;
  GAA_FLAG_INCLUDE_PREFIX = $00000010;
  AF_UNSPEC = 0;
var
  LSize: ULONG;
  LBuf: Pointer;
  LP: PIP_ADAPTER_ADDRESSES;
  LU: PIP_ADAPTER_UNICAST_ADDRESS;
  LNic: TNetworkInterface;
  LUni: TNicUnicastAddress;
  LErr: DWORD;
  I: Integer;
  LList: TList<TNetworkInterface>;
begin
  Result := nil;
  LSize := 15 * 1024;
  GetMem(LBuf, LSize);
  try
    LErr := GetAdaptersAddresses(AF_UNSPEC,
      GAA_FLAG_SKIP_ANYCAST or GAA_FLAG_SKIP_MULTICAST or GAA_FLAG_SKIP_DNS_SERVER,
      nil, LBuf, @LSize);
    if (LErr = ERROR_BUFFER_OVERFLOW) then
    begin
      FreeMem(LBuf);
      GetMem(LBuf, LSize);
      LErr := GetAdaptersAddresses(AF_UNSPEC,
        GAA_FLAG_SKIP_ANYCAST or GAA_FLAG_SKIP_MULTICAST or GAA_FLAG_SKIP_DNS_SERVER,
        nil, LBuf, @LSize);
    end;
    if (LErr <> NO_ERROR) then
      raise ENetworkInterface.CreateFmt('GetAdaptersAddresses failed: %d', [LErr]);

    LList := TList<TNetworkInterface>.Create;
    try
      LP := LBuf;
      while (LP <> nil) do
      begin
        LNic := Default(TNetworkInterface);
        LNic.AdapterName := string(AnsiString(LP^.AdapterName));
        if (LP^.FriendlyName <> nil) then LNic.FriendlyName := LP^.FriendlyName;
        if (LP^.Description <> nil) then LNic.Description := LP^.Description;
        LNic.Mtu := LP^.Mtu;
        LNic.TransmitSpeed := LP^.TransmitLinkSpeed;
        LNic.ReceiveSpeed := LP^.ReceiveLinkSpeed;
        LNic.IfIndex := LP^.IfIndex;
        LNic.NicType := _NicTypeOf(LP^.IfType);
        LNic.Status := _StatusOf(Integer(LP^.OperStatus));
        LNic.IsLoopback := (LNic.NicType = ntLoopback);

        // MAC
        if (LP^.PhysicalAddressLength > 0) and (LP^.PhysicalAddressLength <= 8) then
        begin
          SetLength(LNic.MacBytes, LP^.PhysicalAddressLength);
          Move(LP^.PhysicalAddress[0], LNic.MacBytes[0], LP^.PhysicalAddressLength);
          var Sb := TStringBuilder.Create;
          try
            for I := 0 to Integer(LP^.PhysicalAddressLength) - 1 do
            begin
              if (I > 0) then Sb.Append(':');
              Sb.AppendFormat('%.2X', [LP^.PhysicalAddress[I]]);
            end;
            LNic.MacAddress := Sb.ToString;
          finally Sb.Free; end;
        end;

        // unicast addresses
        LU := LP^.FirstUnicastAddress;
        while (LU <> nil) do
        begin
          LUni := Default(TNicUnicastAddress);
          LUni.IpAddress := _SockAddrToIp(LU^.Address.lpSockaddr, LUni.IsIPv4);
          LUni.PrefixLength := LU^.OnLinkPrefixLength;
          if (LUni.IpAddress <> '') then
          begin
            SetLength(LNic.Unicast, Length(LNic.Unicast) + 1);
            LNic.Unicast[High(LNic.Unicast)] := LUni;
          end;
          LU := LU^.Next;
        end;

        LList.Add(LNic);
        LP := LP^.Next;
      end;
      Result := LList.ToArray;
    finally LList.Free; end;
  finally
    FreeMem(LBuf);
  end;
end;

{$ENDIF}

class function TNetworkInterfaces.GetLocalIPv4Addresses: TArray<string>;
var
  LAll: TArray<TNetworkInterface>;
  N: TNetworkInterface;
  U: TNicUnicastAddress;
  LList: TList<string>;
begin
  LAll := GetAll;
  LList := TList<string>.Create;
  try
    for N in LAll do
    begin
      if (N.Status <> nsUp) or N.IsLoopback then Continue;
      for U in N.Unicast do
        if U.IsIPv4 then LList.Add(U.IpAddress);
    end;
    Result := LList.ToArray;
  finally LList.Free; end;
end;

class function TNetworkInterfaces.FindByName(const ANamePart: string;
  out ANic: TNetworkInterface): Boolean;
var N: TNetworkInterface;
begin
  Result := False;
  ANic := Default(TNetworkInterface);
  for N in GetAll do
    if N.FriendlyName.ToLower.Contains(ANamePart.ToLower) or
       N.Description.ToLower.Contains(ANamePart.ToLower) then
    begin
      ANic := N; Exit(True);
    end;
end;
{$ENDREGION}

end.
