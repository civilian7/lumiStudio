unit Server.Sockets;

{ The listening sockets of a supervised server. The supervisor has them, so that a connection finds the address taken
  while one worker follows another; each worker gets duplicates and accepts for itself. The supervisor accepts nothing.

  A worker waits with select and accept: AcceptEx binds the socket to the completion port of one process, for whichever
  duplicate it is called. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  { the system's; the network's units stay inside }
  TSocketHandle = NativeUInt;

  TListenSockets = class
  strict private
    FAddress: string;
    FPort: Integer;
    { a name with addresses of IPv4 and IPv6 has one for each }
    FSockets: TArray<TSocketHandle>;
  public
    { APort 0: any that is free. Raises when no address can be taken }
    constructor Create(const AAddress: string; APort: Integer);
    destructor Destroy; override;
    { whether these are the ones of a configuration }
    function AreOf(const AAddress: string; APort: Integer): Boolean;
    property Port: Integer read FPort;
    { what a process makes its duplicates of (TAcceptThread); for that process alone, and once }
    function ShareWith(AProcessId: Cardinal): TArray<string>;
  end;

  { takes the connections of a socket another process listens on }
  TAcceptThread = class(TThread)
  strict private
    FOnAccepted: TProc<TSocketHandle>;
    FPort: Integer;
    FSocket: TSocketHandle;
  protected
    procedure Execute; override;
  public
    { AShared: of ShareWith. Who is told of a connection has to close it }
    constructor Create(const AShared: string; const AOnAccepted: TProc<TSocketHandle>);
    { no connection is taken after this }
    destructor Destroy; override;
    property Port: Integer read FPort;
  end;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  Net.Winsock2,
  Net.SocketAPI,
  Win32.Networking.WinSock;
{$ENDREGION}

const
  { how soon a thread that is to end notices }
  PollMs = 100;

function PortOf(ASocket: TSocketHandle): Integer;
begin
  var Storage: TRawSockAddrIn;
  Storage.AddrLen := SizeOf(Storage.Addr6);
  if TSocketAPI.GetSockName(ASocket, @Storage.Addr, Storage.AddrLen) <> 0 then
    RaiseLastOSError(WSAGetLastError);
  { at the same place for both families }
  Result := ntohs(Storage.Addr.sin_port);
end;

{ INVALID_SOCKET when the address cannot be taken }
function OpenListening(const AInfo: TRawAddrInfo; var AErrorCode: Integer): TSocketHandle;
begin
  { a worker must not inherit it: the address would stay taken as long as that one lives }
  Result := WSASocketW(AInfo.ai_family, AInfo.ai_socktype, AInfo.ai_protocol, nil, 0, WSA_FLAG_OVERLAPPED or
    WSA_FLAG_NO_HANDLE_INHERIT);
  if Result <> INVALID_SOCKET then
  begin
    { of several workers that see a connection one gets it: the others must not wait in accept }
    TSocketAPI.SetNonBlock(Result, True);
    { no other program may take the address as well }
    TSocketAPI.SetSockOpt<Integer>(Result, SOL_SOCKET, Integer(SO_EXCLUSIVEADDRUSE), 1);
    if AInfo.ai_family = AF_INET6 then
      TSocketAPI.SetSockOpt<Integer>(Result, IPPROTO_IPV6, IPV6_V6ONLY, 1);
    if (TSocketAPI.Bind(Result, AInfo.ai_addr, AInfo.ai_addrlen) = 0) and (TSocketAPI.Listen(Result) = 0) then
      Exit;
  end;
  AErrorCode := WSAGetLastError;
  if Result <> INVALID_SOCKET then
    TSocketAPI.CloseSocket(Result);
  Result := INVALID_SOCKET;
end;

{ TListenSockets }

constructor TListenSockets.Create(const AAddress: string; APort: Integer);
begin
  inherited Create;
  FAddress := AAddress;
  FPort := APort;
  var Hints := Default(TRawAddrInfo);
  Hints.ai_flags := AI_PASSIVE;
  Hints.ai_family := AF_UNSPEC;
  Hints.ai_socktype := SOCK_STREAM;
  Hints.ai_protocol := IPPROTO_TCP;
  var ErrorCode := WSAHOST_NOT_FOUND;
  var First := TSocketAPI.GetAddrInfo(AAddress, APort, Hints);
  try
    var Info := First;
    while Info <> nil do
    begin
      { every address on the port the first one got }
      if (APort = 0) and (Length(FSockets) > 0) then
        PSockAddrIn(Info^.ai_addr)^.sin_port := htons(PortOf(FSockets[0]));
      var Socket := OpenListening(Info^, ErrorCode);
      if Socket <> INVALID_SOCKET then
        FSockets := FSockets + [Socket];
      Info := PRawAddrInfo(Info^.ai_next);
    end;
  finally
    if First <> nil then
      TSocketAPI.FreeAddrInfo(First);
  end;
  if Length(FSockets) = 0 then
    raise EOSError.CreateFmt('%s:%d cannot be taken: %s', [AAddress, APort, SysErrorMessage(ErrorCode).Trim]);
end;

destructor TListenSockets.Destroy;
begin
  for var Socket in FSockets do
    TSocketAPI.CloseSocket(Socket);
  inherited Destroy;
end;

function TListenSockets.AreOf(const AAddress: string; APort: Integer): Boolean;
begin
  Result := SameText(FAddress, AAddress) and (FPort = APort);
end;

function TListenSockets.ShareWith(AProcessId: Cardinal): TArray<string>;
begin
  Result := nil;
  for var Socket in FSockets do
  begin
    var Info: Win32.Networking.WinSock.WSAPROTOCOL_INFOW;
    if WSADuplicateSocketW(Socket, AProcessId, Info) <> 0 then
      RaiseLastOSError(WSAGetLastError);
    Result := Result + [TNetEncoding.Base64.EncodeBytesToString(@Info, SizeOf(Info))];
  end;
end;

{ TAcceptThread }

constructor TAcceptThread.Create(const AShared: string; const AOnAccepted: TProc<TSocketHandle>);
begin
  inherited Create(True);
  FSocket := INVALID_SOCKET;
  FOnAccepted := AOnAccepted;
  var Data := TNetEncoding.Base64.DecodeStringToBytes(AShared);
  var Info: Win32.Networking.WinSock.WSAPROTOCOL_INFOW;
  if Length(Data) <> SizeOf(Info) then
    raise EArgumentException.Create('this is no socket of a supervisor');
  Move(Data[0], Info, SizeOf(Info));
  FSocket := WSASocketW(FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, @Info, 0, WSA_FLAG_OVERLAPPED or
    WSA_FLAG_NO_HANDLE_INHERIT);
  if FSocket = INVALID_SOCKET then
    RaiseLastOSError(WSAGetLastError);
  FPort := PortOf(FSocket);
  Start;
end;

destructor TAcceptThread.Destroy;
begin
  { terminates it and waits }
  inherited Destroy;
  if FSocket <> INVALID_SOCKET then
    TSocketAPI.CloseSocket(FSocket);
end;

procedure TAcceptThread.Execute;
begin
  while not Terminated do
  begin
    var Waiting := TSocketAPI.Readable(FSocket, PollMs);
    if Waiting = 0 then
      Continue;
    var Connection := if Waiting > 0 then TSocketAPI.Accept(FSocket, nil, nil) else INVALID_SOCKET;
    if Connection <> INVALID_SOCKET then
      FOnAccepted(Connection)
    { another worker was faster, or there is no room for a socket at the moment }
    else if WSAGetLastError <> WSAEWOULDBLOCK then
      Sleep(20);
  end;
end;

end.
