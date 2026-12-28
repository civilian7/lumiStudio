unit Net.Backend.Windows;

{ The only unit that knows Windows: Winsock and the completion port. Net.Backend.Linux is to offer the same names.

  What the units above rely on, whatever the OS:
  - A link is touched only by the owner of its protocol lane, a listener only under its listen point's lock.
    Closing a socket and using it can therefore never overlap, and nobody else sees a socket value.
  - Reading: LinkRead never waits. LinkWaitRead says boWait (one bkReadable will come), boDone (try again now) or
    boFailed. No buffer is held while a link is silent: here a receive of zero bytes, on Linux nothing at all.
    A link with an early buffer waits with that: Windows throws away what nobody has fetched when a reset comes, so
    the last words of a peer that resets are only heard if they had a place to go to. On Linux they stay readable.
  - Writing: LinkWrite never waits and may take a part. LinkWaitWrite is given the bytes that did not go: boWait
    means one bkWritten will come and the bytes must stay where they are until then; LinkWriteDone then says how many
    of them went (here all, on Linux none - the caller writes the rest itself in either case).
  - Events may be spurious (they will be on Linux); LinkIdle tells when no event can come any more. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  Net.Types;
{$ENDREGION}

type
  TBackendQueue = NativeUInt;
  TBackendSocket = NativeUInt;
  TBackendGate = NativeUInt;

  /// <summary>묻고 있는 이름 하나. 묻는 스레드의 스택에 둔다.</summary>
  TBackendLookup = record
    Host: array[0..1023] of WideChar;
    Found: Pointer;
    Failure: Integer;
  end;

const
  BadSocket = TBackendSocket(not NativeUInt(0));

type
  TBackendKind = (bkPosted, bkReadable, bkWritten, bkConnected, bkAccepted, bkDeadline);
  TBackendAnswer = (boDone, boWait, boEnd, boFailed);

  TBackendEvent = record
    Kind: TBackendKind;
    /// <summary>우편으로 보낸 일의 번호(bkPosted).</summary>
    Code: Integer;
    Count: Cardinal;
    Error: Integer;
    Owner: Pointer;
    Operation: Pointer;
    Tag: Int64;
  end;

  { OVERLAPPED of the Windows API }
  TOverlappedBlock = record
    Internal: NativeUInt;
    InternalHigh: NativeUInt;
    Offset: Cardinal;
    OffsetHigh: Cardinal;
    Event: NativeUInt;
  end;

  PBackendOperation = ^TBackendOperation;
  TBackendOperation = record
    { first, so that the address the port returns is the address of this record }
    Overlapped: TOverlappedBlock;
    Owner: Pointer;
    Kind: TBackendKind;
    Pending: Boolean;
  end;

  TBackendLink = record
    Socket: TBackendSocket;
    ReadOperation: TBackendOperation;
    WriteOperation: TBackendOperation;
    LastError: Integer;
    { set by the user of the link while nothing is pending; nil: none }
    Early: PByte;
    EarlySize: Integer;
    { bytes in it that LinkRead has not handed out }
    EarlyCount: Integer;
  end;

  TBackendAccept = record
    Operation: TBackendOperation;
    Socket: TBackendSocket;
    { two addresses of 28 bytes at most, and the 16 bytes more that AcceptEx wants for each }
    Addresses: array[0..95] of Byte;
  end;

  TBackendListener = record
    Socket: TBackendSocket;
    Family: TNetFamily;
    Pending: Integer;
    Accepts: array of TBackendAccept;
  end;

function BackendStart: TNetError;
function BackendError(ACode: Integer; const AWhat: string): TNetError;

function QueueOpen: TBackendQueue;
procedure QueueClose(AQueue: TBackendQueue);
/// <summary>사건 하나를 기다린다. 묶어서 꺼내지 않는다: 처리기가 막히면 함께 꺼낸 남의 사건도 막힌다.</summary>
procedure QueueWait(AQueue: TBackendQueue; out AEvent: TBackendEvent);
function QueuePost(AQueue: TBackendQueue; ACode: Integer; AOwner: Pointer): Boolean;

/// <summary>이름을 푸는 세 걸음. NameBegin 이 이름을 받아 두고, NameAsk 가 부른 스레드를 막고 묻는다. NameAsk 는 우리 힙을 건드리지
/// 않는다: 프로그램이 끝날 때 그 안에 있는 스레드는 기다릴 수 없다. NameTake 가 답을 가져오고 치운다. 순서는 OS 가 준 대로이고 포트는 모두
/// APort.</summary>
procedure NameBegin(out ALookup: TBackendLookup; const AHost: string);
procedure NameAsk(var ALookup: TBackendLookup);
function NameTake(var ALookup: TBackendLookup; APort: Word; out AAddresses: TArray<TNetAddress>): Integer;

{ For the end of the program (Net.Threads). Waiting at a gate must touch no memory of the run-time library: it lasts
  longer than that. }

type
  /// <summary>한 번 열면 모두 지나간다, 하나만 지나간다, 연 수만큼 지나간다.</summary>
  TBackendGateKind = (bgForAll, bgForOne, bgCounting);

/// <summary>처음에는 닫혀 있다. 없애지 않는다.</summary>
function GateMake(AKind: TBackendGateKind): TBackendGate;
/// <summary>bgCounting 은 GateOpenAndWait 로만 연다.</summary>
procedure GateOpen(AGate: TBackendGate);
/// <summary>ALimitMs 가 음수면 열릴 때까지. 거짓이면 시한이 지났다.</summary>
function GateWait(AGate: TBackendGate; ALimitMs: Integer): Boolean;
/// <summary>하나를 열고 다른 것을 열릴 때까지 기다린다. AOpened 를 지난 쪽은 부른 스레드가 이미 OS 안에 있다고 믿어도 된다: 그
/// 스레드가 지나온 코드는 메모리에서 없어져도 된다.</summary>
procedure GateOpenAndWait(AOpened, AGate: TBackendGate);
/// <summary>사건이 켜지거나 문이 열릴 때까지. 참이면 사건이다: 둘 다면 사건이 먼저다.</summary>
function EventOrGate(AEvent: TEvent; AGate: TBackendGate): Boolean;
/// <summary>스레드가 끝나거나 문이 열릴 때까지. 참이면 끝났다.</summary>
function ThreadOrGate(AThread: NativeUInt; AGate: TBackendGate): Boolean;
/// <summary>스레드가 OS 에서도 끝났는가.</summary>
function ThreadGone(AThread: NativeUInt): Boolean;
/// <summary>프로세스를 끝낼 때 OS 가 쓰는 잠금(프로세스 힙, ALoader 면 DLL 로더도)이 풀려 있어야 돌아온다. 로더 잠금을 쥔 스레드는
/// ALoader 로 부르지 않는다.</summary>
procedure SystemTryout(ALoader: Boolean);
/// <summary>어디에 있든 멈춘다. 돌아왔을 때 이미 멈춰 있다.</summary>
procedure ThreadFreeze(AThread: NativeUInt);
procedure ThreadThaw(AThread: NativeUInt);

procedure SocketClose(ASocket: TBackendSocket);
/// <summary>0 이면 연결된 TCP 소켓이고 AAddress 가 상대다. 아니면 OS 의 번호.</summary>
function SocketPeer(ASocket: TBackendSocket; out AAddress: TNetAddress): Integer;

procedure LinkInit(var ALink: TBackendLink; AOwner: Pointer);
/// <summary>이미 연결된 소켓을 맡는다. 실패해도 소켓은 이 링크의 것이다. 답은 OS 의 번호(0 이면 성공).</summary>
function LinkAttach(var ALink: TBackendLink; ASocket: TBackendSocket; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): Integer;
function LinkConnect(var ALink: TBackendLink; const AAddress: TNetAddress; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): TBackendAnswer;
/// <summary>bkConnected 를 받은 뒤. 0 이면 연결됐다.</summary>
function LinkConnectDone(var ALink: TBackendLink): Integer;
function LinkRead(var ALink: TBackendLink; ABuffer: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
function LinkWaitRead(var ALink: TBackendLink): TBackendAnswer;
/// <summary>bkReadable 을 받은 뒤.</summary>
procedure LinkReadDone(var ALink: TBackendLink; const AEvent: TBackendEvent);
function LinkWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
function LinkWaitWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer): TBackendAnswer;
/// <summary>bkWritten 을 받은 뒤. 나간 바이트 수, 실패면 -1.</summary>
function LinkWriteDone(var ALink: TBackendLink; const AEvent: TBackendEvent): Integer;
function LinkPeer(var ALink: TBackendLink): TNetAddress;
/// <summary>보내는 쪽만 끝낸다(FIN).</summary>
procedure LinkFinish(var ALink: TBackendLink);
procedure LinkClose(var ALink: TBackendLink);
function LinkIdle(var ALink: TBackendLink): Boolean;
/// <summary>이 사건이 자리의 앞선 소켓의 것인가. bkPosted 에는 늘 거짓. 여기서는 언제나 거짓이다: 자리는 걸어 둔 일이 모두 끝난 뒤에만
/// 다시 쓰인다.</summary>
function LinkLate(var ALink: TBackendLink; const AEvent: TBackendEvent): Boolean;
function LinkReading(var ALink: TBackendLink): Boolean;
function LinkWriting(var ALink: TBackendLink): Boolean;

/// <summary>듣기 시작한다. 포트가 0 이면 받은 포트를 AAddress 에 적는다. 실패하면 남는 것이 없다.</summary>
function ListenerOpen(var AListener: TBackendListener; var AAddress: TNetAddress; AOwner: Pointer;
  AQueue: TBackendQueue; ADepth: Integer): Integer;
/// <summary>받을 준비를 채운다. 답은 채우지 못한 수.</summary>
function ListenerRefill(var AListener: TBackendListener): Integer;
/// <summary>받을 준비가 하나라도 되어 있는가. 아니면 아무도 붙지 못한다.</summary>
function ListenerArmed(var AListener: TBackendListener): Boolean;
/// <summary>bkAccepted 하나의 결과. 참이면 받은 소켓이 있고 이제 부른 쪽의 것이다.</summary>
function ListenerTake(var AListener: TBackendListener; const AEvent: TBackendEvent;
  out ASocket: TBackendSocket): Boolean;
procedure ListenerClose(var AListener: TBackendListener);
function ListenerIdle(var AListener: TBackendListener): Boolean;

implementation

{$IFDEF NETFAULTS}
{$REGION 'uses'}
uses
  Net.Faults;
{$ENDREGION}
{$ENDIF}

const
  Ws2 = 'ws2_32.dll';
  Kernel = 'kernel32.dll';

  AF_INET = 2;
  AF_INET6 = 23;
  SOCK_STREAM = 1;
  IPPROTO_TCP = 6;
  IPPROTO_IPV6 = 41;
  SOL_SOCKET = $FFFF;
  SO_KEEPALIVE = 8;
  SO_EXCLUSIVEADDRUSE = -5;
  SO_PROTOCOL_INFOW = $2005;
  SO_REUSE_UNICASTPORT = $3007;
  SO_UPDATE_ACCEPT_CONTEXT = $700B;
  SO_UPDATE_CONNECT_CONTEXT = $7010;
  TCP_NODELAY = 1;
  TCP_KEEPIDLE = 3;
  TCP_KEEPCNT = 16;
  TCP_KEEPINTVL = 17;
  IPV6_V6ONLY = 27;
  SOMAXCONN = $7FFFFFFF;
  SD_SEND = 1;
  FIONBIO = Integer($8004667E);
  WSA_FLAG_OVERLAPPED = 1;
  WSA_FLAG_NO_HANDLE_INHERIT = $80;
  XP1_IFS_HANDLES = $20000;
  SIO_GET_EXTENSION_FUNCTION_POINTER = Cardinal($C8000006);
  SIO_TCP_INITIAL_RTO = Cardinal($98000011);
  FILE_SKIP_COMPLETION_PORT_ON_SUCCESS = 1;
  FILE_SKIP_SET_EVENT_ON_HANDLE = 2;

  WAIT_FOREVER = Cardinal($FFFFFFFF);
  ERROR_SEM_TIMEOUT = 121;
  ERROR_OPERATION_ABORTED = 995;
  WSA_IO_PENDING = 997;
  ERROR_CONNECTION_REFUSED = 1225;
  ERROR_NETWORK_UNREACHABLE = 1231;
  ERROR_HOST_UNREACHABLE = 1232;
  WSAEACCES = 10013;
  WSAEWOULDBLOCK = 10035;
  WSAEADDRINUSE = 10048;
  WSAENETUNREACH = 10051;
  {$IFDEF NETFAULTS}
  WSAECONNRESET = 10054;
  {$ENDIF}
  WSAETIMEDOUT = 10060;
  WSAECONNREFUSED = 10061;
  WSAEHOSTUNREACH = 10065;
  WSAESOCKTNOSUPPORT = 10044;
  SO_TYPE = $1008;
  WSAHOST_NOT_FOUND = 11001;
  WSANO_DATA = 11004;

  { an address and the 16 bytes AcceptEx keeps for itself, rounded to 8 }
  AcceptAddressSize = 48;

  WSAID_ACCEPTEX: TGUID = '{B5367DF1-CBAC-11CF-95CA-00805F48A192}';
  WSAID_CONNECTEX: TGUID = '{25A207B9-DDF3-4660-8EE9-76E58C74063E}';

type
  TSockAddrBlock = packed record
    Family: Word;
    Port: Word;
    { IPv4: the address. IPv6: the flow label }
    First: array[0..3] of Byte;
    Second: array[0..15] of Byte;
    Scope: Cardinal;
  end;

  TWsaBuf = record
    Len: Cardinal;
    Buf: Pointer;
  end;

  { ADDRINFOW }
  PAddressInfo = ^TAddressInfo;
  TAddressInfo = record
    Flags: Integer;
    Family: Integer;
    Kind: Integer;
    Protocol: Integer;
    AddressSize: NativeUInt;
    CanonName: Pointer;
    Address: ^TSockAddrBlock;
    Next: PAddressInfo;
  end;

  TInitialRto = packed record
    Rtt: Word;
    MaxSynRetransmissions: Byte;
    Padding: Byte;
  end;

  TAcceptEx = function(AListen, AAccept: TBackendSocket; ABuffer: Pointer; AData, ALocal, ARemote: Cardinal;
    out AReceived: Cardinal; AOverlapped: Pointer): LongBool; stdcall;
  TConnectEx = function(ASocket: TBackendSocket; AName: Pointer; ANameLen: Integer; ASendBuffer: Pointer;
    ASendLen: Cardinal; ASent: Pointer; AOverlapped: Pointer): LongBool; stdcall;

function WSAStartup(AVersion: Word; AData: Pointer): Integer; stdcall; external Ws2;
function WSAGetLastError: Integer; stdcall; external Ws2;
function WSASocketW(AFamily, AKind, AProtocol: Integer; AInfo: Pointer; AGroup, AFlags: Cardinal): TBackendSocket;
  stdcall; external Ws2;
function WSAIoctl(ASocket: TBackendSocket; ACode: Cardinal; AIn: Pointer; AInSize: Cardinal; AOut: Pointer;
  AOutSize: Cardinal; out AReturned: Cardinal; AOverlapped, ARoutine: Pointer): Integer; stdcall; external Ws2;
function WSARecv(ASocket: TBackendSocket; ABuffers: Pointer; ACount: Cardinal; AReceived: Pointer;
  var AFlags: Cardinal; AOverlapped, ARoutine: Pointer): Integer; stdcall; external Ws2;
function WSASend(ASocket: TBackendSocket; ABuffers: Pointer; ACount: Cardinal; ASent: Pointer; AFlags: Cardinal;
  AOverlapped, ARoutine: Pointer): Integer; stdcall; external Ws2;
function WSAGetOverlappedResult(ASocket: TBackendSocket; AOverlapped: Pointer; out ACount: Cardinal; AWait: LongBool;
  out AFlags: Cardinal): LongBool; stdcall; external Ws2;
function ws_bind(ASocket: TBackendSocket; AName: Pointer; ANameLen: Integer): Integer; stdcall;
  external Ws2 name 'bind';
function ws_listen(ASocket: TBackendSocket; ABacklog: Integer): Integer; stdcall; external Ws2 name 'listen';
function ws_recv(ASocket: TBackendSocket; ABuffer: Pointer; ASize, AFlags: Integer): Integer; stdcall;
  external Ws2 name 'recv';
function ws_send(ASocket: TBackendSocket; ABuffer: Pointer; ASize, AFlags: Integer): Integer; stdcall;
  external Ws2 name 'send';
function ws_shutdown(ASocket: TBackendSocket; AHow: Integer): Integer; stdcall; external Ws2 name 'shutdown';
function closesocket(ASocket: TBackendSocket): Integer; stdcall; external Ws2;
function setsockopt(ASocket: TBackendSocket; ALevel, AOption: Integer; AValue: Pointer; ASize: Integer): Integer;
  stdcall; external Ws2;
function getsockopt(ASocket: TBackendSocket; ALevel, AOption: Integer; AValue: Pointer; var ASize: Integer): Integer;
  stdcall; external Ws2;
function getsockname(ASocket: TBackendSocket; AName: Pointer; var ASize: Integer): Integer; stdcall; external Ws2;
function getpeername(ASocket: TBackendSocket; AName: Pointer; var ASize: Integer): Integer; stdcall; external Ws2;
function ioctlsocket(ASocket: TBackendSocket; ACommand: Integer; var AValue: Cardinal): Integer; stdcall; external Ws2;

function GetAddrInfoW(ANode, AService: PWideChar; AHints: Pointer; out AResult: PAddressInfo): Integer; stdcall;
  external Ws2;
procedure FreeAddrInfoW(AInfo: PAddressInfo); stdcall; external Ws2;

function CreateIoCompletionPort(AFile, APort, AKey: NativeUInt; AThreads: Cardinal): NativeUInt; stdcall;
  external Kernel;
function GetQueuedCompletionStatus(APort: NativeUInt; out ACount: Cardinal; out AKey: NativeUInt;
  out AOverlapped: Pointer; ATimeout: Cardinal): LongBool; stdcall; external Kernel;
function PostQueuedCompletionStatus(APort: NativeUInt; ACount: Cardinal; AKey: NativeUInt;
  AOverlapped: Pointer): LongBool; stdcall; external Kernel;
function SetFileCompletionNotificationModes(AFile: NativeUInt; AFlags: Byte): LongBool; stdcall; external Kernel;
function CloseHandle(AHandle: NativeUInt): LongBool; stdcall; external Kernel;
function CreateEventW(ASecurity: Pointer; AManual, AOpen: LongBool; AName: PWideChar): NativeUInt; stdcall; external Kernel;
function CreateSemaphoreW(ASecurity: Pointer; AFirst, AMost: Integer; AName: PWideChar): NativeUInt; stdcall; external Kernel;
function SignalObjectAndWait(AOpened, AWaited: NativeUInt; ALimitMs: Cardinal; AAlertable: LongBool): Cardinal; stdcall;
  external Kernel;
function SetEvent(AEvent: NativeUInt): LongBool; stdcall; external Kernel;
function WaitForSingleObject(AHandle: NativeUInt; ALimitMs: Cardinal): Cardinal; stdcall; external Kernel;
function WaitForMultipleObjects(ACount: Cardinal; AHandles: PNativeUInt; AAll: LongBool; ALimitMs: Cardinal): Cardinal; stdcall;
  external Kernel;
function GetProcessHeap: NativeUInt; stdcall; external Kernel;
function HeapLock(AHeap: NativeUInt): LongBool; stdcall; external Kernel;
function HeapUnlock(AHeap: NativeUInt): LongBool; stdcall; external Kernel;
function CreateThread(ASecurity: Pointer; AStack: NativeUInt; AStart, AParameter: Pointer; AFlags: Cardinal;
  AId: PCardinal): NativeUInt; stdcall; external Kernel;
function SuspendThread(AThread: NativeUInt): Cardinal; stdcall; external Kernel;
function GetThreadContext(AThread: NativeUInt; AContext: Pointer): LongBool; stdcall; external Kernel;
function ResumeThread(AThread: NativeUInt): Cardinal; stdcall; external Kernel;
function GetLastError: Cardinal; stdcall; external Kernel;

var
  { 0 not yet, 1 being done, 2 done, 3 failed }
  StartState: Integer;
  StartFailure: Integer;
  AcceptEx: TAcceptEx;
  ConnectEx: TConnectEx;
  { an operation that succeeds at once leaves no packet in the port; not so with an old layered provider }
  SkipsPacket: Boolean;

function Swap16(AValue: Word): Word; inline;
begin
  Result := Word((AValue shl 8) or (AValue shr 8));
end;

function NativeFamily(AFamily: TNetFamily): Integer;
begin
  if AFamily = nfaIpv6 then
    Result := AF_INET6
  else
    Result := AF_INET;
end;

function PackAddress(const AAddress: TNetAddress; out ABlock: TSockAddrBlock): Integer;
begin
  FillChar(ABlock, SizeOf(ABlock), 0);
  ABlock.Family := Word(NativeFamily(AAddress.Family));
  ABlock.Port := Swap16(AAddress.Port);
  if AAddress.Family = nfaIpv6 then
  begin
    Move(AAddress.Bytes[0], ABlock.Second[0], 16);
    ABlock.Scope := AAddress.Scope;
    Result := 28;
  end
  else
  begin
    Move(AAddress.Bytes[0], ABlock.First[0], 4);
    Result := 16;
  end;
end;

function UnpackAddress(const ABlock: TSockAddrBlock): TNetAddress;
begin
  if ABlock.Family = AF_INET6 then
  begin
    Result := TNetAddress.Any(nfaIpv6, Swap16(ABlock.Port));
    Move(ABlock.Second[0], Result.Bytes[0], 16);
    Result.Scope := ABlock.Scope;
  end
  else if ABlock.Family = AF_INET then
  begin
    Result := TNetAddress.Any(nfaIpv4, Swap16(ABlock.Port));
    Move(ABlock.First[0], Result.Bytes[0], 4);
  end
  else
    Result := TNetAddress.Any(nfaNone, 0);
end;

function OpenSocket(AFamily: TNetFamily): TBackendSocket;
begin
  Result := WSASocketW(NativeFamily(AFamily), SOCK_STREAM, IPPROTO_TCP, nil, 0,
    WSA_FLAG_OVERLAPPED or WSA_FLAG_NO_HANDLE_INHERIT);
end;

function SetOption(ASocket: TBackendSocket; ALevel, AOption, AValue: Integer): Boolean;
begin
  Result := setsockopt(ASocket, ALevel, AOption, @AValue, SizeOf(AValue)) = 0;
end;

function FindExtension(ASocket: TBackendSocket; const AId: TGUID; out AEntry: Pointer): Boolean;
var
  Returned: Cardinal;
begin
  AEntry := nil;
  Result := (WSAIoctl(ASocket, SIO_GET_EXTENSION_FUNCTION_POINTER, @AId, SizeOf(AId), @AEntry, SizeOf(AEntry),
    Returned, nil, nil) = 0) and (AEntry <> nil);
end;

function StartWinsock: Integer;
var
  Data: array[0..511] of Byte;
  { WSAPROTOCOL_INFOW is 628 bytes long and begins with dwServiceFlags1 }
  Info: array[0..199] of Cardinal;
  Entry: Pointer;
begin
  Result := WSAStartup($0202, @Data[0]);
  if Result <> 0 then
    Exit;

  var Probe := OpenSocket(nfaIpv4);
  if Probe = BadSocket then
    Exit(WSAGetLastError);

  if FindExtension(Probe, WSAID_ACCEPTEX, Entry) then
    AcceptEx := TAcceptEx(Entry);
  if FindExtension(Probe, WSAID_CONNECTEX, Entry) then
    ConnectEx := TConnectEx(Entry);
  if not Assigned(AcceptEx) or not Assigned(ConnectEx) then
    Result := WSAGetLastError;

  var Size: Integer := SizeOf(Info);
  SkipsPacket := (getsockopt(Probe, SOL_SOCKET, SO_PROTOCOL_INFOW, @Info[0], Size) = 0)
    and (Info[0] and XP1_IFS_HANDLES <> 0);
  closesocket(Probe);
end;

function BackendStart: TNetError;
begin
  if TInterlocked.CompareExchange(StartState, 1, 0) = 0 then
  begin
    StartFailure := StartWinsock;
    if StartFailure = 0 then
      TInterlocked.Exchange(StartState, 2)
    else
      TInterlocked.Exchange(StartState, 3);
  end;

  while TInterlocked.CompareExchange(StartState, 0, 0) = 1 do
    Sleep(1);

  if StartState = 2 then
    Result := TNetError.None
  else
    Result := BackendError(StartFailure, 'start Winsock');
end;

function BackendError(ACode: Integer; const AWhat: string): TNetError;
var
  Kind: TNetFailure;
begin
  { a completion carries the number of the kernel, a direct call the one of Winsock }
  case ACode of
    WSAECONNREFUSED, ERROR_CONNECTION_REFUSED:
      Kind := nfRefused;
    WSAENETUNREACH, WSAEHOSTUNREACH, ERROR_NETWORK_UNREACHABLE, ERROR_HOST_UNREACHABLE:
      Kind := nfUnreachable;
    WSAETIMEDOUT, ERROR_SEM_TIMEOUT:
      Kind := nfTimeout;
    WSAEADDRINUSE, WSAEACCES:
      Kind := nfBusy;
    ERROR_OPERATION_ABORTED:
      Kind := nfCancelled;
    WSAHOST_NOT_FOUND..WSANO_DATA:
      Kind := nfDns;
  else
    Kind := nfClosed;
  end;
  Result := TNetError.Make(Kind, Format('%s: %s (%d)', [AWhat, Trim(SysErrorMessage(ACode)), ACode]), ACode);
end;

{ the queue }

function QueueOpen: TBackendQueue;
begin
  Result := CreateIoCompletionPort(NativeUInt(-1), 0, 0, 0);
end;

procedure QueueClose(AQueue: TBackendQueue);
begin
  CloseHandle(AQueue);
end;

procedure QueueWait(AQueue: TBackendQueue; out AEvent: TBackendEvent);
var
  Count: Cardinal;
  Key: NativeUInt;
  Block: Pointer;
begin
  while True do
  begin
    var Good := GetQueuedCompletionStatus(AQueue, Count, Key, Block, WAIT_FOREVER);
    AEvent.Error := 0;
    AEvent.Tag := 0;
    AEvent.Count := Count;
    if not Good then
    begin
      AEvent.Error := Integer(GetLastError);
      { nothing was taken from the port }
      if Block = nil then
      begin
        Sleep(1);
        Continue;
      end;
    end;

    { sockets are attached with key 0; a posted packet carries its code there and the owner in place of a block }
    if Key <> 0 then
    begin
      AEvent.Kind := bkPosted;
      AEvent.Code := Integer(Key);
      AEvent.Owner := Block;
      AEvent.Operation := nil;
    end
    else
    begin
      AEvent.Kind := PBackendOperation(Block)^.Kind;
      AEvent.Code := 0;
      AEvent.Owner := PBackendOperation(Block)^.Owner;
      AEvent.Operation := Block;
    end;
    Exit;
  end;
end;

function QueuePost(AQueue: TBackendQueue; ACode: Integer; AOwner: Pointer): Boolean;
begin
  Result := PostQueuedCompletionStatus(AQueue, 0, NativeUInt(ACode), AOwner);
end;

procedure NameBegin(out ALookup: TBackendLookup; const AHost: string);
begin
  ALookup.Found := nil;
  ALookup.Failure := 0;
  if Length(AHost) <= High(ALookup.Host) then
    Move(PWideChar(AHost)^, ALookup.Host[0], (Length(AHost) + 1) * SizeOf(WideChar))
  else
    { no name is that long }
    ALookup.Failure := WSAHOST_NOT_FOUND;
end;

procedure NameAsk(var ALookup: TBackendLookup);
var
  Hints: TAddressInfo;
begin
  if ALookup.Failure <> 0 then
    Exit;
  {$IFDEF NETFAULTS}
  DelayResolve;
  if Length(FixedAddresses) > 0 then
    Exit;
  {$ENDIF}
  FillChar(Hints, SizeOf(Hints), 0);
  Hints.Kind := SOCK_STREAM;
  Hints.Protocol := IPPROTO_TCP;
  ALookup.Failure := GetAddrInfoW(@ALookup.Host[0], nil, @Hints, PAddressInfo(ALookup.Found));
end;

function NameTake(var ALookup: TBackendLookup; APort: Word; out AAddresses: TArray<TNetAddress>): Integer;
begin
  AAddresses := nil;
  Result := ALookup.Failure;
  if Result <> 0 then
    Exit;
  {$IFDEF NETFAULTS}
  if ALookup.Found = nil then
  begin
    AAddresses := FixedAddresses;
    Exit;
  end;
  {$ENDIF}

  var Info := PAddressInfo(ALookup.Found);
  while Info <> nil do
  begin
    if (Info^.Family = AF_INET) or (Info^.Family = AF_INET6) then
    begin
      { an IPv4 address block is shorter than ours }
      var Block: TSockAddrBlock;
      FillChar(Block, SizeOf(Block), 0);
      var Size := SizeOf(Block);
      if Info^.AddressSize < NativeUInt(Size) then
        Size := Integer(Info^.AddressSize);
      Move(Info^.Address^, Block, Size);
      var Address := UnpackAddress(Block);
      Address.Port := APort;
      AAddresses := AAddresses + [Address];
    end;
    Info := Info^.Next;
  end;
  FreeAddrInfoW(PAddressInfo(ALookup.Found));
  ALookup.Found := nil;
  if Length(AAddresses) = 0 then
    Result := WSANO_DATA;
end;

{ the end of the program }

function GateMake(AKind: TBackendGateKind): TBackendGate;
begin
  Result := if AKind = bgCounting then CreateSemaphoreW(nil, 0, MaxInt, nil)
    else CreateEventW(nil, AKind = bgForAll, False, nil);
end;

procedure GateOpen(AGate: TBackendGate);
begin
  SetEvent(AGate);
end;

function GateWait(AGate: TBackendGate; ALimitMs: Integer): Boolean;
begin
  if ALimitMs >= 0 then
    Exit(WaitForSingleObject(AGate, Cardinal(ALimitMs)) = 0);
  if WaitForSingleObject(AGate, WAIT_FOREVER) <> 0 then
    { there was no memory for the gate }
    Sleep(WAIT_FOREVER);
  Result := True;
end;

function FirstOfTwo(AFirst: NativeUInt; AGate: TBackendGate): Boolean;
var
  Both: array[0..1] of NativeUInt;
begin
  Both[0] := AFirst;
  Both[1] := AGate;
  { the lowest index counts when both are signalled; an auto-reset event is taken only then }
  Result := WaitForMultipleObjects(2, @Both[0], False, WAIT_FOREVER) = 0;
end;

function EventOrGate(AEvent: TEvent; AGate: TBackendGate): Boolean;
begin
  Result := FirstOfTwo(NativeUInt(AEvent.Handle), AGate);
end;

function ThreadOrGate(AThread: NativeUInt; AGate: TBackendGate): Boolean;
begin
  Result := FirstOfTwo(AThread, AGate);
end;

procedure GateOpenAndWait(AOpened, AGate: TBackendGate);
begin
  if SignalObjectAndWait(AOpened, AGate, WAIT_FOREVER, False) <> 0 then
    Sleep(WAIT_FOREVER);
end;

function ThreadGone(AThread: NativeUInt): Boolean;
begin
  Result := WaitForSingleObject(AThread, 0) = 0;
end;

function TryoutThread(AParameter: Pointer): Cardinal; stdcall;
begin
  Result := 0;
end;

procedure SystemTryout(ALoader: Boolean);
begin
  var Heap := GetProcessHeap;
  if HeapLock(Heap) then
    HeapUnlock(Heap);
  if not ALoader then
    Exit;
  { a thread begins and ends only when no library is being loaded }
  var Thread := CreateThread(nil, 65536, @TryoutThread, nil, 0, nil);
  if Thread = 0 then
    Exit;
  WaitForSingleObject(Thread, WAIT_FOREVER);
  CloseHandle(Thread);
end;

procedure ThreadFreeze(AThread: NativeUInt);
const
  { CONTEXT of x64 }
  ContextSize = $4D0;
  ContextFlagsAt = $30;
  CONTEXT_CONTROL = $100001;
var
  Buffer: array[0..ContextSize + 15] of Byte;
begin
  if SuspendThread(AThread) = Cardinal(-1) then
    Exit;
  { SuspendThread only asks for it; the registers can be had when it has happened }
  FillChar(Buffer, SizeOf(Buffer), 0);
  var Context := PByte((NativeUInt(@Buffer[0]) + 15) and not NativeUInt(15));
  PCardinal(Context + ContextFlagsAt)^ := CONTEXT_CONTROL;
  GetThreadContext(AThread, Context);
end;

procedure ThreadThaw(AThread: NativeUInt);
begin
  ResumeThread(AThread);
end;

procedure SocketClose(ASocket: TBackendSocket);
begin
  closesocket(ASocket);
end;

{ links }

procedure PrepareOperation(var AOperation: TBackendOperation; AKind: TBackendKind);
begin
  FillChar(AOperation.Overlapped, SizeOf(AOperation.Overlapped), 0);
  AOperation.Kind := AKind;
  AOperation.Pending := True;
end;

{ the answer of an overlapped call: ASucceeded as it returned, or the last error }
function Started(var ALink: TBackendLink; var AOperation: TBackendOperation; ASucceeded: Boolean): TBackendAnswer;
begin
  if ASucceeded then
  begin
    if not SkipsPacket then
      Exit(boWait);
    AOperation.Pending := False;
    Exit(boDone);
  end;

  ALink.LastError := WSAGetLastError;
  if ALink.LastError = WSA_IO_PENDING then
    Exit(boWait);

  AOperation.Pending := False;
  Result := boFailed;
end;

function SocketPeer(ASocket: TBackendSocket; out AAddress: TNetAddress): Integer;
var
  Block: TSockAddrBlock;
  Kind: Integer;
begin
  AAddress := TNetAddress.Any(nfaNone, 0);
  var Size: Integer := SizeOf(Kind);
  if getsockopt(ASocket, SOL_SOCKET, SO_TYPE, @Kind, Size) <> 0 then
    Exit(WSAGetLastError);
  if Kind <> SOCK_STREAM then
    Exit(WSAESOCKTNOSUPPORT);

  FillChar(Block, SizeOf(Block), 0);
  Size := SizeOf(Block);
  if getpeername(ASocket, @Block, Size) <> 0 then
    Exit(WSAGetLastError);
  AAddress := UnpackAddress(Block);
  Result := 0;
end;

procedure LinkInit(var ALink: TBackendLink; AOwner: Pointer);
begin
  FillChar(ALink, SizeOf(ALink), 0);
  ALink.Socket := BadSocket;
  ALink.ReadOperation.Owner := AOwner;
  ALink.WriteOperation.Owner := AOwner;
end;

function LinkAttach(var ALink: TBackendLink; ASocket: TBackendSocket; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): Integer;
begin
  ALink.Socket := ASocket;
  ALink.LastError := 0;
  var NonBlocking: Cardinal := 1;
  if ioctlsocket(ASocket, FIONBIO, NonBlocking) <> 0 then
    Exit(WSAGetLastError);
  if CreateIoCompletionPort(ASocket, AQueue, 0, 0) = 0 then
    Exit(Integer(GetLastError));
  if SkipsPacket and not SetFileCompletionNotificationModes(ASocket,
    FILE_SKIP_COMPLETION_PORT_ON_SUCCESS or FILE_SKIP_SET_EVENT_ON_HANDLE) then
    Exit(Integer(GetLastError));

  { these are wishes: a connection without them still works }
  if ANoDelay then
    SetOption(ASocket, IPPROTO_TCP, TCP_NODELAY, 1);
  if AKeepAliveMs > 0 then
  begin
    SetOption(ASocket, SOL_SOCKET, SO_KEEPALIVE, 1);
    SetOption(ASocket, IPPROTO_TCP, TCP_KEEPIDLE, (AKeepAliveMs + 999) div 1000);
    SetOption(ASocket, IPPROTO_TCP, TCP_KEEPINTVL, 5);
    SetOption(ASocket, IPPROTO_TCP, TCP_KEEPCNT, 10);
  end;
  Result := 0;
end;

function LinkConnect(var ALink: TBackendLink; const AAddress: TNetAddress; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): TBackendAnswer;
var
  Block: TSockAddrBlock;
  Rto: TInitialRto;
  Returned: Cardinal;
begin
  Result := boFailed;
  {$IFDEF NETFAULTS}
  if (FailConnectTo <> 0) and (AAddress.Port = FailConnectTo) then
  begin
    ALink.LastError := WSAEADDRINUSE;
    Exit;
  end;
  {$ENDIF}
  var Socket := OpenSocket(AAddress.Family);
  if Socket = BadSocket then
  begin
    ALink.LastError := WSAGetLastError;
    Exit;
  end;

  var Failure := LinkAttach(ALink, Socket, AQueue, ANoDelay, AKeepAliveMs);
  if Failure <> 0 then
  begin
    ALink.LastError := Failure;
    Exit;
  end;

  { Windows repeats a SYN that was refused; on loopback that only turns an instant answer into two seconds }
  if AAddress.IsLoopback then
  begin
    Rto.Rtt := $FFFF;
    Rto.MaxSynRetransmissions := $FE;
    Rto.Padding := 0;
    WSAIoctl(Socket, SIO_TCP_INITIAL_RTO, @Rto, SizeOf(Rto), nil, 0, Returned, nil, nil);
  end;

  { ConnectEx wants a bound socket. With this option its port is chosen when it connects and may be shared by
    connections to other peers; a port taken here would have to be free for all, and 16,384 in TIME_WAIT are all }
  SetOption(Socket, SOL_SOCKET, SO_REUSE_UNICASTPORT, 1);
  var Size := PackAddress(TNetAddress.Any(AAddress.Family, 0), Block);
  if ws_bind(Socket, @Block, Size) <> 0 then
  begin
    ALink.LastError := WSAGetLastError;
    Exit;
  end;

  Size := PackAddress(AAddress, Block);
  PrepareOperation(ALink.WriteOperation, bkConnected);
  Result := Started(ALink, ALink.WriteOperation,
    ConnectEx(Socket, @Block, Size, nil, 0, nil, @ALink.WriteOperation.Overlapped));
end;

function LinkConnectDone(var ALink: TBackendLink): Integer;
var
  Count, Flags: Cardinal;
begin
  ALink.WriteOperation.Pending := False;
  if ALink.Socket = BadSocket then
    Exit(ERROR_OPERATION_ABORTED);

  if not WSAGetOverlappedResult(ALink.Socket, @ALink.WriteOperation.Overlapped, Count, False, Flags) then
    Exit(WSAGetLastError);

  { without it shutdown and getpeername fail on this socket }
  if setsockopt(ALink.Socket, SOL_SOCKET, SO_UPDATE_CONNECT_CONTEXT, nil, 0) <> 0 then
    Exit(WSAGetLastError);
  Result := 0;
end;

function LinkRead(var ALink: TBackendLink; ABuffer: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
begin
  if ALink.EarlyCount > 0 then
  begin
    { the buffer of the caller is the larger one }
    Move(ALink.Early^, ABuffer^, ALink.EarlyCount);
    ACount := ALink.EarlyCount;
    ALink.EarlyCount := 0;
    if ACount = ALink.EarlySize then
    begin
      { probably there is more. The end and errors are told by the next call }
      var More := ws_recv(ALink.Socket, PByte(ABuffer) + ACount, ASize - ACount, 0);
      if More > 0 then
        Inc(ACount, More);
    end;
    Exit(boDone);
  end;

  ACount := ws_recv(ALink.Socket, ABuffer, ASize, 0);
  if ACount > 0 then
    Exit(boDone);
  if ACount = 0 then
    Exit(boEnd);

  ACount := 0;
  ALink.LastError := WSAGetLastError;
  if ALink.LastError = WSAEWOULDBLOCK then
    Result := boWait
  else
    Result := boFailed;
end;

function LinkWaitRead(var ALink: TBackendLink): TBackendAnswer;
var
  Buffer: TWsaBuf;
begin
  if ALink.EarlyCount > 0 then
    Exit(boDone);

  { zero bytes: completes when there is something to read (or the end, or an error) and pins no memory till then }
  Buffer.Len := Cardinal(ALink.EarlySize);
  Buffer.Buf := ALink.Early;
  var Flags: Cardinal := 0;
  var Count: Cardinal := 0;
  PrepareOperation(ALink.ReadOperation, bkReadable);
  Result := Started(ALink, ALink.ReadOperation,
    WSARecv(ALink.Socket, @Buffer, 1, @Count, Flags, @ALink.ReadOperation.Overlapped, nil) = 0);
  if Result = boDone then
    ALink.EarlyCount := Integer(Count);
end;

procedure LinkReadDone(var ALink: TBackendLink; const AEvent: TBackendEvent);
begin
  ALink.ReadOperation.Pending := False;
  ALink.EarlyCount := if (AEvent.Error = 0) and (ALink.Socket <> BadSocket) then Integer(AEvent.Count) else 0;
end;

function LinkWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
begin
  {$IFDEF NETFAULTS}
  TInterlocked.Increment(SocketWrites);
  if (FailSendOf <> 0) and (ASize > 0) and (PByte(AData)^ = FailSendOf) then
  begin
    ACount := 0;
    ALink.LastError := WSAECONNRESET;
    Exit(boFailed);
  end;
  {$ENDIF}
  ACount := ws_send(ALink.Socket, AData, ASize, 0);
  if ACount >= 0 then
    Exit(boDone);

  ACount := 0;
  ALink.LastError := WSAGetLastError;
  if ALink.LastError = WSAEWOULDBLOCK then
    Result := boWait
  else
    Result := boFailed;
end;

function LinkWaitWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer): TBackendAnswer;
var
  Buffer: TWsaBuf;
begin
  Buffer.Len := Cardinal(ASize);
  Buffer.Buf := AData;
  PrepareOperation(ALink.WriteOperation, bkWritten);
  Result := Started(ALink, ALink.WriteOperation,
    WSASend(ALink.Socket, @Buffer, 1, nil, 0, @ALink.WriteOperation.Overlapped, nil) = 0);
end;

function LinkWriteDone(var ALink: TBackendLink; const AEvent: TBackendEvent): Integer;
begin
  ALink.WriteOperation.Pending := False;
  if AEvent.Error = 0 then
    Exit(Integer(AEvent.Count));

  ALink.LastError := AEvent.Error;
  Result := -1;
end;

function LinkPeer(var ALink: TBackendLink): TNetAddress;
var
  Block: TSockAddrBlock;
begin
  FillChar(Block, SizeOf(Block), 0);
  var Size: Integer := SizeOf(Block);
  if getpeername(ALink.Socket, @Block, Size) <> 0 then
    Block.Family := 0;
  Result := UnpackAddress(Block);
end;

procedure LinkFinish(var ALink: TBackendLink);
begin
  if ALink.Socket <> BadSocket then
    ws_shutdown(ALink.Socket, SD_SEND);
end;

procedure LinkClose(var ALink: TBackendLink);
begin
  if ALink.Socket = BadSocket then
    Exit;

  { FIN first: what the system has taken still reaches the peer }
  ws_shutdown(ALink.Socket, SD_SEND);
  closesocket(ALink.Socket);
  ALink.Socket := BadSocket;
  ALink.EarlyCount := 0;
end;

function LinkIdle(var ALink: TBackendLink): Boolean;
begin
  Result := not ALink.ReadOperation.Pending and not ALink.WriteOperation.Pending;
end;

function LinkLate(var ALink: TBackendLink; const AEvent: TBackendEvent): Boolean;
begin
  Result := False;
end;

function LinkReading(var ALink: TBackendLink): Boolean;
begin
  Result := ALink.ReadOperation.Pending;
end;

function LinkWriting(var ALink: TBackendLink): Boolean;
begin
  Result := ALink.WriteOperation.Pending;
end;

{ listeners }

function ListenerOpen(var AListener: TBackendListener; var AAddress: TNetAddress; AOwner: Pointer;
  AQueue: TBackendQueue; ADepth: Integer): Integer;
var
  Block: TSockAddrBlock;
begin
  {$IFDEF NETLOOPBACKONLY}
  { test builds: listening on anything else makes Windows ask the user about the firewall. Before there is a socket }
  if not AAddress.IsLoopback then
  begin
    AListener.Socket := BadSocket;
    Exit(WSAEACCES);
  end;
  {$ENDIF}
  AListener.Socket := OpenSocket(AAddress.Family);
  if AListener.Socket = BadSocket then
    Exit(WSAGetLastError);

  var Size := PackAddress(AAddress, Block);
  var Good := SetOption(AListener.Socket, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, 1);
  if Good and (AAddress.Family = nfaIpv6) then
    Good := SetOption(AListener.Socket, IPPROTO_IPV6, IPV6_V6ONLY, 1);
  Good := Good and (ws_bind(AListener.Socket, @Block, Size) = 0) and (ws_listen(AListener.Socket, SOMAXCONN) = 0);
  if Good then
  begin
    Size := SizeOf(Block);
    Good := getsockname(AListener.Socket, @Block, Size) = 0;
  end;
  Result := 0;
  if not Good then
    Result := WSAGetLastError
  else if CreateIoCompletionPort(AListener.Socket, AQueue, 0, 0) = 0 then
    Result := Integer(GetLastError);
  if Result <> 0 then
  begin
    closesocket(AListener.Socket);
    AListener.Socket := BadSocket;
    Exit;
  end;

  AAddress := UnpackAddress(Block);
  AListener.Family := AAddress.Family;
  AListener.Pending := 0;
  { never resized: the system writes into these blocks }
  SetLength(AListener.Accepts, ADepth);
  for var I := 0 to ADepth - 1 do
  begin
    AListener.Accepts[I].Operation.Owner := AOwner;
    AListener.Accepts[I].Socket := BadSocket;
  end;
end;

function StartAccept(var AListener: TBackendListener; var AAccept: TBackendAccept): Boolean;
var
  Received: Cardinal;
begin
  {$IFDEF NETFAULTS}
  if AcceptFails then
    Exit(False);
  {$ENDIF}
  AAccept.Socket := OpenSocket(AListener.Family);
  if AAccept.Socket = BadSocket then
    Exit(False);

  { the listening socket does not skip packets, so an accept that succeeds at once is reported like any other.
    WSAECONNRESET here means a peer that was gone already: the next try takes the next one }
  for var I := 1 to 8 do
  begin
    PrepareOperation(AAccept.Operation, bkAccepted);
    if AcceptEx(AListener.Socket, AAccept.Socket, @AAccept.Addresses[0], 0, AcceptAddressSize, AcceptAddressSize,
      Received, @AAccept.Operation.Overlapped) or (WSAGetLastError = WSA_IO_PENDING) then
    begin
      Inc(AListener.Pending);
      Exit(True);
    end;
  end;

  AAccept.Operation.Pending := False;
  closesocket(AAccept.Socket);
  AAccept.Socket := BadSocket;
  Result := False;
end;

function ListenerRefill(var AListener: TBackendListener): Integer;
begin
  Result := Length(AListener.Accepts) - AListener.Pending;
  if AListener.Socket = BadSocket then
    Exit(0);

  for var I := 0 to High(AListener.Accepts) do
  begin
    if Result = 0 then
      Break;
    if not AListener.Accepts[I].Operation.Pending then
    begin
      { short of sockets or memory: trying the others now would fail the same way }
      if not StartAccept(AListener, AListener.Accepts[I]) then
        Break;
      Dec(Result);
    end;
  end;
end;

function ListenerArmed(var AListener: TBackendListener): Boolean;
begin
  Result := AListener.Pending > 0;
end;

function ListenerTake(var AListener: TBackendListener; const AEvent: TBackendEvent;
  out ASocket: TBackendSocket): Boolean;
type
  PBackendAccept = ^TBackendAccept;
begin
  { the operation is the first field of its accept block }
  var Accept := PBackendAccept(AEvent.Operation);
  Accept^.Operation.Pending := False;
  Dec(AListener.Pending);
  ASocket := Accept^.Socket;
  Accept^.Socket := BadSocket;

  Result := (AEvent.Error = 0) and (AListener.Socket <> BadSocket)
    and (setsockopt(ASocket, SOL_SOCKET, SO_UPDATE_ACCEPT_CONTEXT, @AListener.Socket, SizeOf(AListener.Socket)) = 0);
  if not Result then
  begin
    closesocket(ASocket);
    ASocket := BadSocket;
  end;
end;

procedure ListenerClose(var AListener: TBackendListener);
begin
  if AListener.Socket <> BadSocket then
  begin
    closesocket(AListener.Socket);
    AListener.Socket := BadSocket;
  end;
end;

function ListenerIdle(var AListener: TBackendListener): Boolean;
begin
  Result := AListener.Pending = 0;
end;

end.
