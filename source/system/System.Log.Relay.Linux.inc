{ The UDP way of System.Log.Relay on Linux. The name of the host is asked of the C library, the rest of the kernel. }

const
  AF_INET = 2;
  SOCK_DGRAM = 2;
  SOCK_CLOEXEC = $80000;
  IPPROTO_UDP = 17;

type
  PAddressInfo = ^TAddressInfo;
  TAddressInfo = record
    Flags, Family, SocketType, Protocol: cint;
    AddressSize: Cardinal;
    Address: Pointer;
    CanonicalName: PAnsiChar;
    Next: PAddressInfo;
  end;

function getaddrinfo(AHost, AService: PAnsiChar; AHints: PAddressInfo; out AInfo: PAddressInfo): cint; cdecl; external 'c';
procedure freeaddrinfo(AInfo: PAddressInfo); cdecl; external 'c';

constructor TUdpTransport.Create(const AHost: string; APort: Word);
begin
  inherited Create;
  FHost := AHost;
  FPort := APort;
end;

destructor TUdpTransport.Destroy;
begin
  Disconnect;
  inherited;
end;

function TUdpTransport.Connected: Boolean;
begin
  Result := FSocket > 0;
end;

function TUdpTransport.Connect: Boolean;
var
  Hints: TAddressInfo;
  Info: PAddressInfo;
begin
  Result := Connected;
  if Result then
    Exit;
  FillChar(Hints, SizeOf(Hints), 0);
  Hints.Family := AF_INET;
  Hints.SocketType := SOCK_DGRAM;
  if (getaddrinfo(PAnsiChar(UTF8Encode(FHost)), PAnsiChar(UTF8Encode(IntToStr(FPort))), @Hints, Info) <> 0) or
    (Info = nil) then
    Exit;
  Result := Info.AddressSize = SizeOf(FAddr);
  if Result then
    Move(Info.Address^, FAddr, SizeOf(FAddr));
  freeaddrinfo(Info);
  if Result then
    FSocket := AboveStandard(do_syscall(syscall_nr_socket, AF_INET, SOCK_DGRAM or SOCK_CLOEXEC, IPPROTO_UDP));
  Result := Connected;
end;

function TUdpTransport.Send(const AText: string): Boolean;
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  Result := (Bytes <> nil) and (do_syscall(syscall_nr_sendto, FSocket, TSysParam(@Bytes[0]), Length(Bytes), 0,
    TSysParam(@FAddr), SizeOf(FAddr)) = Length(Bytes));
end;

procedure TUdpTransport.Disconnect;
begin
  CloseDescriptor(FSocket);
end;
