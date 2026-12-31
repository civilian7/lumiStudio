{ The interfaces on Linux: getifaddrs for the names, addresses and hardware addresses, /sys/class/net for the rest.
  What Windows calls differently: AdapterName and FriendlyName are both the interface's name (eth0), Description is
  the kernel driver's name ('' for one without a device), and the two speeds are the one the kernel knows (0 unknown). }

{$REGION 'uses'}
uses
  BaseUnix,
  UnixType;
{$ENDREGION}

const
  AF_INET = 2;
  AF_INET6 = 10;
  AF_PACKET = 17;
  IFF_UP = $1;
  IFF_LOOPBACK = $8;
  IFF_RUNNING = $40;
  NetFolder = '/sys/class/net/';

type
  PIfAddrs = ^TIfAddrs;
  TIfAddrs = record
    Next: PIfAddrs;
    Name: PAnsiChar;
    Flags: Cardinal;
    Address, Mask, Other, Data: Pointer;
  end;

  PLinkAddress = ^TLinkAddress;
  { sockaddr_ll }
  TLinkAddress = record
    Family, Protocol: Word;
    Index: Integer;
    Hardware: Word;
    PacketType, Size: Byte;
    Bytes: array[0..7] of Byte;
  end;

function getifaddrs(out AList: PIfAddrs): Integer; cdecl; external 'c';
procedure freeifaddrs(AList: PIfAddrs); cdecl; external 'c';

{ the text of /sys/class/net/AName/AWhat; '' when there is none (a down interface has no speed) }
function InterfaceFile(const AName, AWhat: string): string;
begin
  Result := '';
  var Descriptor := fpOpen(RawByteString(UTF8Encode(NetFolder + AName + '/' + AWhat)), O_RDONLY or $80000);
  if Descriptor < 0 then
    Exit;
  try
    var Buffer: array[0..255] of AnsiChar;
    var Count := fpRead(Descriptor, @Buffer[0], SizeOf(Buffer) - 1);
    if Count > 0 then
    begin
      Buffer[Count] := #0;
      Result := string(UTF8String(PAnsiChar(@Buffer[0]))).Trim;
    end;
  finally
    fpClose(Descriptor);
  end;
end;

function InterfaceHas(const AName, AWhat: string): Boolean;
begin
  Result := fpAccess(RawByteString(UTF8Encode(NetFolder + AName + '/' + AWhat)), F_OK) = 0;
end;

function InterfaceDriver(const AName: string): string;
begin
  var Buffer: array[0..1023] of AnsiChar;
  var Count := fpReadLink(PAnsiChar(UTF8Encode(NetFolder + AName + '/device/driver')), @Buffer[0], SizeOf(Buffer) - 1);
  if Count <= 0 then
    Exit('');
  Buffer[Count] := #0;
  Result := ExtractFileName(string(UTF8String(PAnsiChar(@Buffer[0]))));
end;

{ AHardware: ARPHRD_ of the kernel }
function KindOf(const AName: string; AHardware: Integer; AFlags: Cardinal): TNicType;
begin
  if (AFlags and IFF_LOOPBACK <> 0) or (AHardware = 772) then
    Exit(ntLoopback);
  if InterfaceHas(AName, 'wireless') or InterfaceHas(AName, 'phy80211') then
    Exit(ntWifi);
  if InterfaceFile(AName, 'uevent').Contains('DEVTYPE=wwan') then
    Exit(ntCellular);
  case AHardware of
    1:
      { a tap of a virtual machine or a VPN is Ethernet by its frames }
      Result := if InterfaceHas(AName, 'tun_flags') then ntTunnel else ntEthernet;
    512:
      Result := ntPpp;
    { IPv4 and IPv6 in IP, SIT, GRE, GRE over IPv6, none (tun, WireGuard) }
    768, 769, 776, 778, 823, 65534:
      Result := ntTunnel;
    801..803:
      Result := ntWifi;
  else
    Result := ntUnknown;
  end;
end;

function StateOf(const AName: string; AFlags: Cardinal): TNicStatus;
begin
  var State := InterfaceFile(AName, 'operstate');
  if State = 'up' then
    Result := nsUp
  else if State = 'down' then
    Result := nsDown
  else if State = 'testing' then
    Result := nsTesting
  else if State = 'dormant' then
    Result := nsDormant
  else if State = 'notpresent' then
    Result := nsNotPresent
  else if State = 'lowerlayerdown' then
    Result := nsLowerLayerDown
  { a driver that says nothing (the loopback, a tunnel): its flags do }
  else if AFlags and (IFF_UP or IFF_RUNNING) = IFF_UP or IFF_RUNNING then
    Result := nsUp
  else if AFlags and IFF_UP = 0 then
    Result := nsDown
  else
    Result := nsUnknown;
end;

{ in the form the Windows side gives: IPv6 as eight groups, none left out }
function AddressText(AAddress: PByte; AFamily: Word): string;
begin
  if AFamily = AF_INET then
    Exit(Format('%d.%d.%d.%d', [AAddress[4], AAddress[5], AAddress[6], AAddress[7]]));
  Result := '';
  for var I := 0 to 7 do
  begin
    if I > 0 then
      Result := Result + ':';
    Result := Result + Format('%x', [(Integer(AAddress[8 + I * 2]) shl 8) or AAddress[9 + I * 2]]);
  end;
end;

function BitsOf(AMask: PByte; AFamily: Word): Byte;
begin
  Result := 0;
  if AMask = nil then
    Exit;
  var Start := if AFamily = AF_INET then 4 else 8;
  var Count := if AFamily = AF_INET then 4 else 16;
  for var I := Start to Start + Count - 1 do
    Inc(Result, PopCnt(AMask[I]));
end;

function HardwareText(const ABytes: TBytes): string;
begin
  Result := '';
  for var I := 0 to High(ABytes) do
  begin
    if I > 0 then
      Result := Result + ':';
    Result := Result + IntToHex(ABytes[I], 2);
  end;
end;

function InterfaceOf(const AName: string; AFlags: Cardinal): TNetworkInterface;
begin
  Result := Default(TNetworkInterface);
  Result.AdapterName := AName;
  Result.FriendlyName := AName;
  Result.Description := InterfaceDriver(AName);
  Result.IfIndex := Cardinal(StrToIntDef(InterfaceFile(AName, 'ifindex'), 0));
  Result.Mtu := Cardinal(StrToIntDef(InterfaceFile(AName, 'mtu'), 0));
  { Mbit/s, -1 unknown }
  var Speed := StrToInt64Def(InterfaceFile(AName, 'speed'), 0);
  if Speed > 0 then
  begin
    Result.TransmitSpeed := UInt64(Speed) * 1000000;
    Result.ReceiveSpeed := Result.TransmitSpeed;
  end;
  Result.NicType := KindOf(AName, StrToIntDef(InterfaceFile(AName, 'type'), -1), AFlags);
  Result.Status := StateOf(AName, AFlags);
  Result.IsLoopback := Result.NicType = ntLoopback;
end;

{$REGION 'TNetworkInterfaces'}
class function TNetworkInterfaces.GetAll: TArray<TNetworkInterface>;
begin
  Result := nil;
  var List: PIfAddrs := nil;
  if getifaddrs(List) <> 0 then
    raise ENetworkInterface.CreateFmt('getifaddrs failed: %s', [SysErrorMessage(fpgeterrno)]);
  try
    var Item := List;
    while Item <> nil do
    begin
      var Name := string(UTF8String(Item^.Name));
      { an address with a label (eth0:1) belongs to the interface in front of the colon }
      var Colon := Name.IndexOf(':');
      if Colon > 0 then
        Name := Name.Substring(0, Colon);
      var Place := -1;
      for var I := 0 to High(Result) do
        if Result[I].AdapterName = Name then
        begin
          Place := I;
          Break;
        end;
      if Place < 0 then
      begin
        Place := Length(Result);
        Result := Result + [InterfaceOf(Name, Item^.Flags)];
      end;
      if Item^.Address <> nil then
        case PWord(Item^.Address)^ of
          AF_PACKET:
            begin
              var Link := PLinkAddress(Item^.Address);
              { as on Windows the loopback has none, here it would be 00:00:... }
              if (Link^.Size > 0) and (Link^.Size <= 8) and not Result[Place].IsLoopback then
              begin
                SetLength(Result[Place].MacBytes, Link^.Size);
                Move(Link^.Bytes[0], Result[Place].MacBytes[0], Link^.Size);
                Result[Place].MacAddress := HardwareText(Result[Place].MacBytes);
              end;
            end;
          AF_INET, AF_INET6:
            begin
              var Family := PWord(Item^.Address)^;
              var Address := Default(TNicUnicastAddress);
              Address.IsIPv4 := Family = AF_INET;
              Address.IpAddress := AddressText(Item^.Address, Family);
              Address.PrefixLength := BitsOf(Item^.Mask, Family);
              Result[Place].Unicast := Result[Place].Unicast + [Address];
            end;
        end;
      Item := Item^.Next;
    end;
  finally
    freeifaddrs(List);
  end;
end;
