unit Net.Backend.Linux;

{ The only unit that knows Linux: sockets and epoll. It offers the names of Net.Backend.Windows; what the units above
  rely on is written there. How epoll, which says "ready", is made to look like that:

  - Every socket is in one epoll descriptor of its queue; a thread takes one event at a time.
  - A link is watched for reading all the time, edge triggered, and for writing only between LinkWaitWrite and
    LinkWriteDone (and while connecting). EPOLL_CTL_MOD looks at the socket again, so asking cannot miss an edge.
  - An edge may have been taken while nobody wanted to read, and a short read says nothing about an end that came with
    the bytes. So LinkWaitRead looks (a recv that takes nothing) instead of trusting that an event is to come.
  - An event that means both is given out as bkReadable, and the bkWritten goes back into the queue for another
    thread: the first one may block in a handler.
  - A closed socket leaves epoll, but a thread may hold an event of it already. Each event carries the serial of its
    registration, and LinkLate tells, in the protocol lane, whether it is of a connection that is gone.
  - LinkWaitWrite leaves nothing with the system: the bytes stay with the caller, LinkWriting keeps it from moving
    them until LinkWriteDone, and LinkIdle is always True. So LinkConnect may follow LinkClose at once.
  - There is no early buffer: what came before a reset stays readable.
  - A listener is one-shot: "pending" means armed, or an event on its way. ListenerClose shuts the socket down, which
    fires an armed one; the descriptor is closed when that event has come. So the object behind the event is there
    until nothing can point to it any more. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types;
{$ENDREGION}

type
  TBackendQueue = NativeUInt;
  TBackendSocket = NativeUInt;
  TBackendGate = NativeUInt;

  /// <summary>묻고 있는 이름 하나. 묻는 스레드의 스택에 둔다.</summary>
  TBackendLookup = record
    Host: array[0..1023] of AnsiChar;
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

  TBackendLink = record
    Socket: TBackendSocket;
    Queue: TBackendQueue;
    Owner: Pointer;
    { counts the registrations of this record; never reset }
    Serial: Cardinal;
    WriteWanted: Boolean;
    { from a connect that did not finish at once until LinkConnectDone }
    Connecting: Boolean;
    LastError: Integer;
    { the early buffer of the Windows backend; set by the user of the link and not used here }
    Early: PByte;
    EarlySize: Integer;
    EarlyCount: Integer;
  end;

  TBackendListener = record
    Socket: TBackendSocket;
    Queue: TBackendQueue;
    Owner: Pointer;
    Registered: Boolean;
    { armed, or its event not yet taken }
    Pending: Boolean;
    Closing: Boolean;
    { the last accept found no room: the next refill waits }
    Short: Boolean;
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
/// <summary>하나를 열고 다른 것을 열릴 때까지 기다린다.</summary>
procedure GateOpenAndWait(AOpened, AGate: TBackendGate);
/// <summary>사건이 켜지거나 문이 열릴 때까지. 참이면 사건이다: 둘 다면 사건이 먼저다.</summary>
function EventOrGate(AEvent: TEvent; AGate: TBackendGate): Boolean;
/// <summary>스레드가 끝나거나 문이 열릴 때까지. 참이면 끝났다.</summary>
function ThreadOrGate(AThread: NativeUInt; AGate: TBackendGate): Boolean;
/// <summary>스레드가 OS 에서도 끝났는가.</summary>
function ThreadGone(AThread: NativeUInt): Boolean;
/// <summary>프로세스를 끝낼 때 쓰이는 잠금(C 의 힙, ALoader 면 로더도)이 풀려 있어야 돌아온다.</summary>
procedure SystemTryout(ALoader: Boolean);
/// <summary>어디에 있든 멈춘다. 돌아왔을 때 이미 멈춰 있다(신호를 막은 스레드는 예외다).</summary>
procedure ThreadFreeze(AThread: NativeUInt);
procedure ThreadThaw(AThread: NativeUInt);
/// <summary>마무리 없이 곧바로 프로세스를 끝낸다(exit_group). 멈춰 세우지 못한 스레드가 있을 때만.</summary>
procedure ProcessEndNow(AExitCode: Integer);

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
/// <summary>이 사건이 자리의 앞선 소켓의 것인가. 프로토콜 줄에서 묻는다. bkPosted 에는 늘 거짓.</summary>
function LinkLate(var ALink: TBackendLink; const AEvent: TBackendEvent): Boolean;
function LinkPeer(var ALink: TBackendLink): TNetAddress;
/// <summary>보내는 쪽만 끝낸다(FIN).</summary>
procedure LinkFinish(var ALink: TBackendLink);
procedure LinkClose(var ALink: TBackendLink);
function LinkIdle(var ALink: TBackendLink): Boolean;
function LinkReading(var ALink: TBackendLink): Boolean;
function LinkWriting(var ALink: TBackendLink): Boolean;

/// <summary>듣기 시작한다. 포트가 0 이면 받은 포트를 AAddress 에 적는다. 실패하면 남는 것이 없다.</summary>
function ListenerOpen(var AListener: TBackendListener; var AAddress: TNetAddress; AOwner: Pointer;
  AQueue: TBackendQueue; ADepth: Integer): Integer;
/// <summary>받을 준비를 채운다. 답은 채우지 못한 수.</summary>
function ListenerRefill(var AListener: TBackendListener): Integer;
/// <summary>지금 누가 붙을 수 있는가. 받을 준비가 걸려 있지 않으면 거짓이고 부른 쪽은 곧 다시 시도한다.</summary>
function ListenerArmed(var AListener: TBackendListener): Boolean;
/// <summary>bkAccepted 하나의 결과. 참이면 받은 소켓이 있고 이제 부른 쪽의 것이다.</summary>
function ListenerTake(var AListener: TBackendListener; const AEvent: TBackendEvent;
  out ASocket: TBackendSocket): Boolean;
procedure ListenerClose(var AListener: TBackendListener);
function ListenerIdle(var AListener: TBackendListener): Boolean;

implementation

{$REGION 'uses'}
uses
  {$IFDEF NETFAULTS}
  Net.Faults,
  {$ENDIF}
  BaseUnix,
  Linux,
  Sockets,
  syscall;
{$ENDREGION}

const
  { the values of the x86-64 headers that the rtl units do not declare, or declare in one of several places }
  FamilyIpv4 = 2;
  FamilyIpv6 = 10;
  KindStream = 1;
  FlagNonBlocking = $800;
  FlagCloseOnExec = $80000;
  ProtocolTcp = 6;
  ProtocolIpv6 = 41;
  LevelSocket = 1;
  OptionReuseAddress = 2;
  OptionType = 3;
  OptionError = 4;
  OptionKeepAlive = 9;
  OptionNoDelay = 1;
  OptionKeepIdle = 4;
  OptionKeepInterval = 5;
  OptionKeepCount = 6;
  OptionV6Only = 26;
  SendNoSignal = $4000;
  CallPeek = 2;
  CallDontWait = $40;
  ShutWrite = 1;
  ShutBoth = 2;
  EventSemaphore = 1;

  WatchRead = Cardinal($01);
  WatchWrite = Cardinal($04);
  WatchError = Cardinal($08);
  WatchHang = Cardinal($10);
  WatchPeerHang = Cardinal($2000);
  WatchOnce = Cardinal($40000000);
  WatchEdge = Cardinal($80000000);

  ErrorInterrupted = 4;
  ErrorAccess = 13;
  ErrorFileTableFull = 23;
  ErrorTooManyFiles = 24;
  ErrorAgain = 11;
  ErrorNoMemory = 12;
  ErrorSocketType = 94;
  ErrorAddressInUse = 98;
  { a connect answers this when no local port is left }
  ErrorAddressNotAvailable = 99;
  ErrorNetworkUnreachable = 101;
  {$IFDEF NETFAULTS}
  ErrorReset = 104;
  {$ENDIF}
  ErrorNoBuffers = 105;
  ErrorTimedOut = 110;
  ErrorRefused = 111;
  ErrorHostUnreachable = 113;
  ErrorInProgress = 115;
  ErrorCancelled = 125;

  { of getaddrinfo, which counts its own errors below zero }
  LookupNoName = -2;
  LookupSystem = -11;

  { the data of an event: the owner's address (47 bits), the registration's serial, and what it is }
  AddressMask = UInt64($00007FFFFFFFFFFF);
  SerialShift = 47;
  SerialMask = Cardinal($7FFF);
  ConnectingBit = UInt64($4000000000000000);
  ListenerBit = UInt64($8000000000000000);

type
  PQueue = ^TQueue;
  TQueue = record
    Poll: cint;
    Signal: cint;
    Lock: TCriticalSection;
    Posted: System.Generics.Collections.TQueue<TBackendEvent>;
  end;

  TSockAddrBlock = packed record
    Family: Word;
    Port: Word;
    { IPv4: the address. IPv6: the flow label }
    First: array[0..3] of Byte;
    Second: array[0..15] of Byte;
    Scope: Cardinal;
  end;

  { struct addrinfo of glibc: unlike Windows the address comes before the name }
  PAddressInfo = ^TAddressInfo;
  TAddressInfo = record
    Flags: cint;
    Family: cint;
    Kind: cint;
    Protocol: cint;
    AddressSize: Cardinal;
    Address: ^TSockAddrBlock;
    CanonName: PAnsiChar;
    Next: PAddressInfo;
  end;

function getaddrinfo(ANode, AService: PAnsiChar; AHints: PAddressInfo; out AResult: PAddressInfo): cint; cdecl;
  external 'c';
procedure freeaddrinfo(AInfo: PAddressInfo); cdecl; external 'c';
function gai_strerror(ACode: cint): PAnsiChar; cdecl; external 'c';

{ for the end of the program. The C library's own calls: its errno is not a threadvar of ours, which may be gone }
function c_syscall(ANumber: NativeInt; A1, A2, A3, A4, A5, A6: NativeInt): NativeInt; cdecl; external 'c' name 'syscall';
function c_errno: PInteger; cdecl; external 'c' name '__errno_location';
function c_clock_gettime(AClock: cint; ATime: Pointer): cint; cdecl; external 'c' name 'clock_gettime';
function c_pthread_self: NativeUInt; cdecl; external 'c' name 'pthread_self';
function c_pthread_kill(AThread: NativeUInt; ASignal: cint): cint; cdecl; external 'c' name 'pthread_kill';
function c_pthread_getcpuclockid(AThread: NativeUInt; out AClock: cint): cint; cdecl; external 'c' name 'pthread_getcpuclockid';
function c_malloc(ASize: NativeUInt): Pointer; cdecl; external 'c' name 'malloc';
procedure c_free(ABlock: Pointer); cdecl; external 'c' name 'free';
function c_dlopen(AName: PAnsiChar; AFlags: cint): Pointer; cdecl; external 'c' name 'dlopen';
function c_dlclose(AModule: Pointer): cint; cdecl; external 'c' name 'dlclose';

function Swap16(AValue: Word): Word; inline;
begin
  Result := Word((AValue shl 8) or (AValue shr 8));
end;

function NativeFamily(AFamily: TNetFamily): Integer;
begin
  if AFamily = nfaIpv6 then
    Result := FamilyIpv6
  else
    Result := FamilyIpv4;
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
  if ABlock.Family = FamilyIpv6 then
  begin
    Result := TNetAddress.Any(nfaIpv6, Swap16(ABlock.Port));
    Move(ABlock.Second[0], Result.Bytes[0], 16);
    Result.Scope := ABlock.Scope;
  end
  else if ABlock.Family = FamilyIpv4 then
  begin
    Result := TNetAddress.Any(nfaIpv4, Swap16(ABlock.Port));
    Move(ABlock.First[0], Result.Bytes[0], 4);
  end
  else
    Result := TNetAddress.Any(nfaNone, 0);
end;

function OpenSocket(AFamily: TNetFamily): TBackendSocket;
begin
  var Handle := fpSocket(NativeFamily(AFamily), KindStream or FlagNonBlocking or FlagCloseOnExec, ProtocolTcp);
  if Handle < 0 then
    Result := BadSocket
  else
    Result := TBackendSocket(Handle);
end;

function SetOption(ASocket: TBackendSocket; ALevel, AOption, AValue: Integer): Boolean;
begin
  Result := fpSetSockOpt(cint(ASocket), ALevel, AOption, @AValue, SizeOf(AValue)) = 0;
end;

function BackendStart: TNetError;
begin
  { nothing to load; SIGPIPE is kept away call by call }
  Result := TNetError.None;
end;

function BackendError(ACode: Integer; const AWhat: string): TNetError;
var
  Kind: TNetFailure;
begin
  case ACode of
    ErrorRefused:
      Kind := nfRefused;
    ErrorNetworkUnreachable, ErrorHostUnreachable:
      Kind := nfUnreachable;
    ErrorTimedOut:
      Kind := nfTimeout;
    ErrorAddressInUse, ErrorAddressNotAvailable, ErrorAccess:
      Kind := nfBusy;
    ErrorCancelled:
      Kind := nfCancelled;
  else
    Kind := nfClosed;
  end;
  var Text: string;
  if ACode < 0 then
  begin
    Kind := nfDns;
    Text := UTF8ToString(gai_strerror(ACode));
  end
  else
    Text := Trim(SysErrorMessage(ACode));
  Result := TNetError.Make(Kind, Format('%s: %s (%d)', [AWhat, Text, ACode]), ACode);
end;

{ the queue }

function Control(APoll: cint; AOperation: cint; ADescriptor: TBackendSocket; AEvents: Cardinal; AData: UInt64): Boolean;
var
  Event: TEPoll_Event;
begin
  Event.Events := AEvents;
  Event.Data.u64 := AData;
  Result := epoll_ctl(APoll, AOperation, cint(ADescriptor), @Event) = 0;
end;

function QueueOpen: TBackendQueue;
begin
  Result := 0;
  var Poll := epoll_create1(FlagCloseOnExec);
  if Poll < 0 then
    Exit;
  var Signal := cint(do_syscall(syscall_nr_eventfd2, 0, EventSemaphore or FlagNonBlocking or FlagCloseOnExec));
  { level triggered: stays ready while posts are left, one count for each }
  if (Signal < 0) or not Control(Poll, EPOLL_CTL_ADD, TBackendSocket(Signal), WatchRead, 0) then
  begin
    if Signal >= 0 then
      fpClose(Signal);
    fpClose(Poll);
    Exit;
  end;

  var Queue: PQueue;
  New(Queue);
  Queue.Poll := Poll;
  Queue.Signal := Signal;
  Queue.Lock := TCriticalSection.Create;
  Queue.Posted := System.Generics.Collections.TQueue<TBackendEvent>.Create;
  Result := TBackendQueue(Queue);
end;

procedure QueueClose(AQueue: TBackendQueue);
begin
  var Queue := PQueue(AQueue);
  fpClose(Queue.Signal);
  fpClose(Queue.Poll);
  Queue.Posted.Free;
  Queue.Lock.Free;
  Dispose(Queue);
end;

function Push(AQueue: PQueue; const AEvent: TBackendEvent): Boolean;
var
  One: UInt64;
begin
  AQueue.Lock.Enter;
  AQueue.Posted.Enqueue(AEvent);
  AQueue.Lock.Leave;
  One := 1;
  Result := fpWrite(AQueue.Signal, One, SizeOf(One)) = SizeOf(One);
end;

procedure QueueWait(AQueue: TBackendQueue; out AEvent: TBackendEvent);
var
  Event: TEPoll_Event;
  Taken: UInt64;
begin
  var Queue := PQueue(AQueue);
  while True do
  begin
    { interrupted by a signal, or nothing }
    if epoll_wait(Queue.Poll, @Event, 1, -1) <> 1 then
      Continue;

    var Data := UInt64(Event.Data.u64);
    if Data = 0 then
    begin
      { another thread may have had this count }
      if fpRead(Queue.Signal, Taken, SizeOf(Taken)) <> SizeOf(Taken) then
        Continue;
      Queue.Lock.Enter;
      AEvent := Queue.Posted.Dequeue;
      Queue.Lock.Leave;
      Exit;
    end;

    AEvent := Default(TBackendEvent);
    AEvent.Owner := Pointer(NativeUInt(Data and AddressMask));
    if Data and ListenerBit <> 0 then
    begin
      AEvent.Kind := bkAccepted;
      Exit;
    end;
    AEvent.Tag := Int64((Data shr SerialShift) and SerialMask);

    var Events := Cardinal(Event.Events);
    if Data and ConnectingBit <> 0 then
    begin
      if Events and (WatchWrite or WatchError or WatchHang) = 0 then
        Continue;
      AEvent.Kind := bkConnected;
      Exit;
    end;

    var Readable := Events and (WatchRead or WatchPeerHang or WatchError or WatchHang) <> 0;
    { the write bit is only ever there when it was asked for }
    if Events and WatchWrite <> 0 then
    begin
      AEvent.Kind := bkWritten;
      if not Readable then
        Exit;
      Push(Queue, AEvent);
    end
    else if not Readable then
      Continue;
    AEvent.Kind := bkReadable;
    Exit;
  end;
end;

function QueuePost(AQueue: TBackendQueue; ACode: Integer; AOwner: Pointer): Boolean;
begin
  var Event := Default(TBackendEvent);
  Event.Kind := bkPosted;
  Event.Code := ACode;
  Event.Owner := AOwner;
  Result := Push(PQueue(AQueue), Event);
end;

procedure NameBegin(out ALookup: TBackendLookup; const AHost: string);
begin
  ALookup.Found := nil;
  ALookup.Failure := 0;
  var Host := UTF8Encode(AHost);
  if Length(Host) <= High(ALookup.Host) then
    Move(PAnsiChar(Host)^, ALookup.Host[0], Length(Host) + 1)
  else
    { no name is that long }
    ALookup.Failure := LookupNoName;
end;

{ nothing here may touch the heap or a threadvar of the run-time library }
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
  Hints.Kind := KindStream;
  Hints.Protocol := ProtocolTcp;
  ALookup.Failure := getaddrinfo(@ALookup.Host[0], nil, @Hints, PAddressInfo(ALookup.Found));
  if ALookup.Failure = LookupSystem then
    ALookup.Failure := c_errno^;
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
    if (Info^.Family = FamilyIpv4) or (Info^.Family = FamilyIpv6) then
    begin
      { an IPv4 address block is shorter than ours }
      var Block: TSockAddrBlock;
      FillChar(Block, SizeOf(Block), 0);
      var Size := Integer(SizeOf(Block));
      if Info^.AddressSize < Cardinal(Size) then
        Size := Integer(Info^.AddressSize);
      Move(Info^.Address^, Block, Size);
      var Address := UnpackAddress(Block);
      Address.Port := APort;
      AAddresses := AAddresses + [Address];
    end;
    Info := Info^.Next;
  end;
  freeaddrinfo(PAddressInfo(ALookup.Found));
  ALookup.Found := nil;
  if Length(AAddresses) = 0 then
    Result := LookupNoName;
end;

{ the end of the program. Gates are futex words in static memory }

procedure ProcessEndNow(AExitCode: Integer);
const
  ExitGroupCall = 231;
begin
  c_syscall(ExitGroupCall, AExitCode, 0, 0, 0, 0, 0);
end;

const
  FutexCall = 202;
  FutexWaitPrivate = 128;
  FutexWakePrivate = 129;
  ClockMonotonic = 1;
  { one of the real-time signals that neither the C library nor the run-time library takes }
  FreezeSignal = 44;
  RestartCalls = $10000000;
  { a thread that blocks the signal is not waited for longer }
  ArriveMs = 200;

type
  TGate = record
    Value: LongInt;
    Kind: TBackendGateKind;
  end;

  TFrozen = record
    Thread: NativeUInt;
    Arrived: LongInt;
    Go: LongInt;
  end;

  TTimeSpec = record
    Seconds: Int64;
    Nanoseconds: Int64;
  end;

var
  Gates: array[0..63] of TGate;
  GatesMade: LongInt;
  Frozen: array[0..127] of TFrozen;
  FreezeReady: Boolean;

procedure FutexWake(var AWord: LongInt; ACount: Integer);
begin
  c_syscall(FutexCall, NativeInt(@AWord), FutexWakePrivate, ACount, 0, 0, 0);
end;

{ back at once when the word is not AValue any more }
procedure FutexWait(var AWord: LongInt; AValue: LongInt; ATime: Pointer);
begin
  c_syscall(FutexCall, NativeInt(@AWord), FutexWaitPrivate, AValue, NativeInt(ATime), 0, 0);
end;

function ClockMs: Int64;
var
  Time: TTimeSpec;
begin
  c_clock_gettime(ClockMonotonic, @Time);
  Result := Time.Seconds * 1000 + Time.Nanoseconds div 1000000;
end;

{ waits until AWord is not 0; False: the time is up }
function WaitForWord(var AWord: LongInt; ALimitMs: Integer): Boolean;
var
  Time: TTimeSpec;
begin
  var EndAt: Int64 := 0;
  if ALimitMs >= 0 then
    EndAt := ClockMs + ALimitMs;
  while InterlockedCompareExchange(AWord, 0, 0) = 0 do
  begin
    if ALimitMs < 0 then
      FutexWait(AWord, 0, nil)
    else
    begin
      var Left := EndAt - ClockMs;
      if Left <= 0 then
        Exit(False);
      Time.Seconds := Left div 1000;
      Time.Nanoseconds := (Left mod 1000) * 1000000;
      FutexWait(AWord, 0, @Time);
    end;
  end;
  Result := True;
end;

function GateMake(AKind: TBackendGateKind): TBackendGate;
begin
  var Place := (InterlockedIncrement(GatesMade) - 1) mod Length(Gates);
  Gates[Place].Value := 0;
  Gates[Place].Kind := AKind;
  Result := TBackendGate(Place);
end;

procedure GateOpen(AGate: TBackendGate);
begin
  if Gates[AGate].Kind = bgCounting then
    InterlockedIncrement(Gates[AGate].Value)
  else
    InterlockedExchange(Gates[AGate].Value, 1);
  FutexWake(Gates[AGate].Value, if Gates[AGate].Kind = bgForAll then MaxInt else 1);
end;

{ passes the gate if it is open; what only one may pass is taken }
function Pass(var AGate: TGate): Boolean;
begin
  case AGate.Kind of
    bgForAll:
      Result := InterlockedCompareExchange(AGate.Value, 0, 0) <> 0;
    bgForOne:
      Result := InterlockedCompareExchange(AGate.Value, 0, 1) = 1;
  else
    var Seen := InterlockedCompareExchange(AGate.Value, 0, 0);
    while Seen > 0 do
    begin
      var Before := InterlockedCompareExchange(AGate.Value, Seen - 1, Seen);
      if Before = Seen then
        Exit(True);
      Seen := Before;
    end;
    Result := False;
  end;
end;

function GateWait(AGate: TBackendGate; ALimitMs: Integer): Boolean;
begin
  var EndAt: Int64 := 0;
  if ALimitMs >= 0 then
    EndAt := ClockMs + ALimitMs;
  while not Pass(Gates[AGate]) do
  begin
    var Left := -1;
    if ALimitMs >= 0 then
    begin
      Left := Integer(EndAt - ClockMs);
      if Left <= 0 then
        Exit(False);
    end;
    WaitForWord(Gates[AGate].Value, Left);
  end;
  Result := True;
end;

{ an event of the run-time library and a futex cannot be waited for together: in slices, with a look at the gate.
  The gates asked for here stay open for all once opened }
const
  SliceMs = 20;

function EventOrGate(AEvent: TEvent; AGate: TBackendGate): Boolean;
begin
  repeat
    var Opened := InterlockedCompareExchange(Gates[AGate].Value, 0, 0) <> 0;
    { the event first, when there are both }
    var Answer := AEvent.WaitFor(if Opened then 0 else SliceMs);
    if Answer <> TWaitResult.wrTimeout then
      Exit(True);
    if Opened then
      Exit(False);
  until False;
end;

function ThreadOrGate(AThread: NativeUInt; AGate: TBackendGate): Boolean;
begin
  while not ThreadGone(AThread) do
  begin
    if InterlockedCompareExchange(Gates[AGate].Value, 0, 0) <> 0 then
      Exit(False);
    { back at once when the gate is opened, else after the slice }
    var Time: TTimeSpec;
    Time.Seconds := 0;
    Time.Nanoseconds := SliceMs * 1000000;
    FutexWait(Gates[AGate].Value, 0, @Time);
  end;
  Result := True;
end;

{ two calls: a shared object's code does not leave the memory under a waiting thread here, packages are not unloaded }
procedure GateOpenAndWait(AOpened, AGate: TBackendGate);
begin
  GateOpen(AOpened);
  GateWait(AGate, -1);
end;

{ the C library answers ESRCH for a thread that has ended and is not joined yet }
function ThreadGone(AThread: NativeUInt): Boolean;
var
  Clock: cint;
begin
  Result := c_pthread_getcpuclockid(AThread, Clock) <> 0;
end;

procedure SystemTryout(ALoader: Boolean);
const
  Sizes: array[0..2] of Integer = (24, 9000, 3000000);
begin
  for var Size in Sizes do
    c_free(c_malloc(Size));
  if ALoader then
  begin
    { takes the loader's lock: unloading libssl at the end needs it }
    var Own := c_dlopen(nil, 2);
    if Own <> nil then
      c_dlclose(Own);
  end;
end;

{ runs in the thread that is being stopped, wherever it was: calls of the system only }
procedure Frozen_(ASignal: cint; AInfo: PSigInfo; AContext: Pointer); cdecl;
begin
  var Error := c_errno^;
  var Own := c_pthread_self;
  for var I := 0 to High(Frozen) do
    if (Frozen[I].Thread = Own) and (Frozen[I].Go = 0) then
    begin
      InterlockedExchange(Frozen[I].Arrived, 1);
      FutexWake(Frozen[I].Arrived, 1);
      WaitForWord(Frozen[I].Go, -1);
      Frozen[I].Thread := 0;
      Break;
    end;
  c_errno^ := Error;
end;

procedure ThreadFreeze(AThread: NativeUInt);
begin
  if not FreezeReady then
  begin
    var Action: SigactionRec;
    FillChar(Action, SizeOf(Action), 0);
    Action.sa_Handler := SigActionHandler(@Frozen_);
    Action.sa_Flags := SA_SIGINFO or RestartCalls;
    FreezeReady := fpSigAction(FreezeSignal, @Action, nil) = 0;
    if not FreezeReady then
      Exit;
  end;
  { only the thread that ends the program comes here }
  for var I := 0 to High(Frozen) do
    if Frozen[I].Thread = 0 then
    begin
      Frozen[I].Arrived := 0;
      Frozen[I].Go := 0;
      Frozen[I].Thread := AThread;
      if c_pthread_kill(AThread, FreezeSignal) <> 0 then
        Frozen[I].Thread := 0
      else
        WaitForWord(Frozen[I].Arrived, ArriveMs);
      Exit;
    end;
end;

procedure ThreadThaw(AThread: NativeUInt);
begin
  for var I := 0 to High(Frozen) do
    if (Frozen[I].Thread = AThread) and (Frozen[I].Go = 0) then
    begin
      InterlockedExchange(Frozen[I].Go, 1);
      FutexWake(Frozen[I].Go, 1);
      Exit;
    end;
end;

procedure SocketClose(ASocket: TBackendSocket);
begin
  fpClose(cint(ASocket));
end;

function SocketPeer(ASocket: TBackendSocket; out AAddress: TNetAddress): Integer;
var
  Block: TSockAddrBlock;
  Kind: cint;
begin
  AAddress := TNetAddress.Any(nfaNone, 0);
  var Size: TSockLen := SizeOf(Kind);
  if fpGetSockOpt(cint(ASocket), LevelSocket, OptionType, @Kind, @Size) <> 0 then
    Exit(socketerror);
  if Kind <> KindStream then
    Exit(ErrorSocketType);

  FillChar(Block, SizeOf(Block), 0);
  Size := SizeOf(Block);
  if fpGetPeerName(cint(ASocket), PSockAddr(@Block), @Size) <> 0 then
    Exit(socketerror);
  AAddress := UnpackAddress(Block);
  { a stream of another kind, a local socket for one }
  if AAddress.Family = nfaNone then
    Exit(ErrorSocketType);
  Result := 0;
end;

{ links }

function Watch(var ALink: TBackendLink; AOperation: cint; AConnecting: Boolean): Boolean;
begin
  var Events := WatchRead or WatchPeerHang or WatchEdge;
  if AConnecting or ALink.WriteWanted then
    Events := Events or WatchWrite;

  var Data := UInt64(NativeUInt(ALink.Owner)) or (UInt64(ALink.Serial and SerialMask) shl SerialShift);
  if AConnecting then
    Data := Data or ConnectingBit;

  Result := Control(PQueue(ALink.Queue).Poll, AOperation, ALink.Socket, Events, Data);
  if not Result then
    ALink.LastError := fpgeterrno;
end;

procedure LinkInit(var ALink: TBackendLink; AOwner: Pointer);
begin
  FillChar(ALink, SizeOf(ALink), 0);
  ALink.Socket := BadSocket;
  ALink.Owner := AOwner;
end;

{ wishes: a connection without them still works }
procedure SetWishes(ASocket: TBackendSocket; ANoDelay: Boolean; AKeepAliveMs: Integer);
begin
  if ANoDelay then
    SetOption(ASocket, ProtocolTcp, OptionNoDelay, 1);
  if AKeepAliveMs > 0 then
  begin
    SetOption(ASocket, LevelSocket, OptionKeepAlive, 1);
    SetOption(ASocket, ProtocolTcp, OptionKeepIdle, (AKeepAliveMs + 999) div 1000);
    SetOption(ASocket, ProtocolTcp, OptionKeepInterval, 5);
    SetOption(ASocket, ProtocolTcp, OptionKeepCount, 10);
  end;
end;

function LinkAttach(var ALink: TBackendLink; ASocket: TBackendSocket; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): Integer;
begin
  ALink.Socket := ASocket;
  ALink.Queue := AQueue;
  ALink.LastError := 0;
  ALink.WriteWanted := False;

  var Flags := fpFcntl(cint(ASocket), F_GETFL);
  if (Flags < 0) or (fpFcntl(cint(ASocket), F_SETFL, Flags or FlagNonBlocking) < 0) then
    Exit(fpgeterrno);

  SetWishes(ASocket, ANoDelay, AKeepAliveMs);
  if not Watch(ALink, EPOLL_CTL_ADD, False) then
    Exit(ALink.LastError);
  Result := 0;
end;

function LinkConnect(var ALink: TBackendLink; const AAddress: TNetAddress; AQueue: TBackendQueue; ANoDelay: Boolean;
  AKeepAliveMs: Integer): TBackendAnswer;
var
  Block: TSockAddrBlock;
begin
  {$IFDEF NETFAULTS}
  if (FailConnectTo <> 0) and (AAddress.Port = FailConnectTo) then
  begin
    ALink.LastError := ErrorAddressInUse;
    Exit(boFailed);
  end;
  {$ENDIF}
  var Socket := OpenSocket(AAddress.Family);
  if Socket = BadSocket then
  begin
    ALink.LastError := socketerror;
    Exit(boFailed);
  end;
  ALink.Socket := Socket;
  ALink.Queue := AQueue;
  ALink.LastError := 0;
  ALink.WriteWanted := False;
  ALink.Connecting := False;
  SetWishes(Socket, ANoDelay, AKeepAliveMs);

  var Size := PackAddress(AAddress, Block);
  var Connected := fpConnect(cint(Socket), PSockAddr(@Block), Size) = 0;
  if not Connected then
  begin
    ALink.LastError := socketerror;
    if ALink.LastError <> ErrorInProgress then
      Exit(boFailed);
  end;

  { added after connect: a socket that has not tried yet reports a hang-up at once }
  if not Watch(ALink, EPOLL_CTL_ADD, not Connected) then
    Exit(boFailed);
  if Connected then
    Exit(boDone);
  ALink.Connecting := True;
  Result := boWait;
end;

function LinkConnectDone(var ALink: TBackendLink): Integer;
var
  Failure: cint;
begin
  if ALink.Socket = BadSocket then
    Exit(ErrorCancelled);

  { epoll may say it twice. Asking for the error again would take away one that came in the meantime }
  if not ALink.Connecting then
    Exit(0);
  ALink.Connecting := False;

  Failure := 0;
  var Size: TSockLen := SizeOf(Failure);
  if fpGetSockOpt(cint(ALink.Socket), LevelSocket, OptionError, @Failure, @Size) <> 0 then
    Exit(socketerror);
  if Failure <> 0 then
    Exit(Failure);
  if not Watch(ALink, EPOLL_CTL_MOD, False) then
    Exit(ALink.LastError);
  Result := 0;
end;

function LinkRead(var ALink: TBackendLink; ABuffer: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
begin
  repeat
    ACount := Integer(fpRecv(cint(ALink.Socket), ABuffer, ASize, CallDontWait));
  until (ACount >= 0) or (socketerror <> ErrorInterrupted);
  if ACount > 0 then
    Exit(boDone);
  if ACount = 0 then
    Exit(boEnd);

  ACount := 0;
  ALink.LastError := socketerror;
  if ALink.LastError = ErrorAgain then
    Result := boWait
  else
    Result := boFailed;
end;

function LinkWaitRead(var ALink: TBackendLink): TBackendAnswer;
var
  First: Byte;
  Count: NativeInt;
begin
  repeat
    Count := fpRecv(cint(ALink.Socket), @First, 1, CallPeek or CallDontWait);
  until (Count >= 0) or (socketerror <> ErrorInterrupted);
  if Count >= 0 then
    Exit(boDone);

  ALink.LastError := socketerror;
  if ALink.LastError = ErrorAgain then
    Result := boWait
  else
    Result := boFailed;
end;

procedure LinkReadDone(var ALink: TBackendLink; const AEvent: TBackendEvent);
begin
end;

function LinkWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer; out ACount: Integer): TBackendAnswer;
begin
  {$IFDEF NETFAULTS}
  TInterlocked.Increment(SocketWrites);
  if (FailSendOf <> 0) and (ASize > 0) and (PByte(AData)^ = FailSendOf) then
  begin
    ACount := 0;
    ALink.LastError := ErrorReset;
    Exit(boFailed);
  end;
  {$ENDIF}
  repeat
    ACount := Integer(fpSend(cint(ALink.Socket), AData, ASize, SendNoSignal or CallDontWait));
  until (ACount >= 0) or (socketerror <> ErrorInterrupted);
  if ACount >= 0 then
    Exit(boDone);

  ACount := 0;
  ALink.LastError := socketerror;
  if ALink.LastError = ErrorAgain then
    Result := boWait
  else
    Result := boFailed;
end;

function LinkWaitWrite(var ALink: TBackendLink; AData: Pointer; ASize: Integer): TBackendAnswer;
begin
  ALink.WriteWanted := True;
  if Watch(ALink, EPOLL_CTL_MOD, False) then
    Exit(boWait);
  ALink.WriteWanted := False;
  Result := boFailed;
end;

function LinkWriteDone(var ALink: TBackendLink; const AEvent: TBackendEvent): Integer;
begin
  Result := 0;
  if not ALink.WriteWanted then
    Exit;
  ALink.WriteWanted := False;
  if (ALink.Socket <> BadSocket) and not Watch(ALink, EPOLL_CTL_MOD, False) then
    Result := -1;
end;

function LinkLate(var ALink: TBackendLink; const AEvent: TBackendEvent): Boolean;
begin
  { only what epoll itself reported carries a serial }
  Result := (AEvent.Kind in [bkReadable, bkWritten, bkConnected])
    and (Cardinal(AEvent.Tag) <> (ALink.Serial and SerialMask));
end;

function LinkPeer(var ALink: TBackendLink): TNetAddress;
var
  Block: TSockAddrBlock;
begin
  FillChar(Block, SizeOf(Block), 0);
  var Size: TSockLen := SizeOf(Block);
  if fpGetPeerName(cint(ALink.Socket), PSockAddr(@Block), @Size) <> 0 then
    Block.Family := 0;
  Result := UnpackAddress(Block);
end;

procedure LinkFinish(var ALink: TBackendLink);
begin
  if ALink.Socket <> BadSocket then
    fpShutdown(cint(ALink.Socket), ShutWrite);
end;

procedure LinkClose(var ALink: TBackendLink);
begin
  if ALink.Socket = BadSocket then
    Exit;

  { out of epoll first: the shutdown would wake a thread for a connection that is being closed }
  Control(PQueue(ALink.Queue).Poll, EPOLL_CTL_DEL, ALink.Socket, 0, 0);
  { FIN first: what the system has taken still reaches the peer }
  fpShutdown(cint(ALink.Socket), ShutWrite);
  fpClose(cint(ALink.Socket));
  ALink.Socket := BadSocket;
  ALink.WriteWanted := False;
  { events of this registration that a thread holds already are late from here on }
  ALink.Serial := ALink.Serial + 1;
end;

function LinkIdle(var ALink: TBackendLink): Boolean;
begin
  { nothing is ever with the system }
  Result := True;
end;

function LinkReading(var ALink: TBackendLink): Boolean;
begin
  Result := False;
end;

function LinkWriting(var ALink: TBackendLink): Boolean;
begin
  Result := ALink.WriteWanted;
end;

{ listeners }

function ListenerOpen(var AListener: TBackendListener; var AAddress: TNetAddress; AOwner: Pointer;
  AQueue: TBackendQueue; ADepth: Integer): Integer;
var
  Block: TSockAddrBlock;
begin
  FillChar(AListener, SizeOf(AListener), 0);
  {$IFDEF NETLOOPBACKONLY}
  { test builds listen on nothing else. Before there is a socket }
  if not AAddress.IsLoopback then
  begin
    AListener.Socket := BadSocket;
    Exit(ErrorAccess);
  end;
  {$ENDIF}
  AListener.Queue := AQueue;
  AListener.Owner := AOwner;
  AListener.Socket := OpenSocket(AAddress.Family);
  if AListener.Socket = BadSocket then
    Exit(socketerror);

  var Handle := cint(AListener.Socket);
  var Size := PackAddress(AAddress, Block);
  { lets a restart bind over connections in TIME_WAIT; a second listener is still refused }
  var Good := SetOption(AListener.Socket, LevelSocket, OptionReuseAddress, 1);
  if Good and (AAddress.Family = nfaIpv6) then
    Good := SetOption(AListener.Socket, ProtocolIpv6, OptionV6Only, 1);
  Good := Good and (fpBind(Handle, PSockAddr(@Block), Size) = 0) and (fpListen(Handle, MaxInt) = 0);
  if Good then
  begin
    var NameSize: TSockLen := SizeOf(Block);
    Good := fpGetSockName(Handle, PSockAddr(@Block), @NameSize) = 0;
  end;
  if not Good then
  begin
    Result := socketerror;
    fpClose(Handle);
    AListener.Socket := BadSocket;
    Exit;
  end;

  AAddress := UnpackAddress(Block);
  Result := 0;
end;

function ListenerRefill(var AListener: TBackendListener): Integer;
begin
  if (AListener.Socket = BadSocket) or AListener.Pending then
    Exit(0);
  { armed now it would fire at once and fail the same way }
  if AListener.Short then
  begin
    AListener.Short := False;
    Exit(1);
  end;

  var Operation: cint := EPOLL_CTL_MOD;
  if not AListener.Registered then
    Operation := EPOLL_CTL_ADD;
  { before the call: the event may be taken before it returns (the caller's lock keeps the taker waiting) }
  AListener.Pending := True;
  if not Control(PQueue(AListener.Queue).Poll, Operation, AListener.Socket, WatchRead or WatchOnce,
    UInt64(NativeUInt(AListener.Owner)) or ListenerBit) then
  begin
    AListener.Pending := False;
    Exit(1);
  end;
  AListener.Registered := True;
  Result := 0;
end;

function ListenerArmed(var AListener: TBackendListener): Boolean;
begin
  Result := AListener.Pending;
end;

function ListenerTake(var AListener: TBackendListener; const AEvent: TBackendEvent;
  out ASocket: TBackendSocket): Boolean;
begin
  AListener.Pending := False;
  ASocket := BadSocket;
  if AListener.Closing then
  begin
    fpClose(cint(AListener.Socket));
    AListener.Socket := BadSocket;
    Exit(False);
  end;

  var Handle := do_syscall(syscall_nr_accept4, cint(AListener.Socket), 0, 0, FlagNonBlocking or FlagCloseOnExec);
  if Handle >= 0 then
  begin
    ASocket := TBackendSocket(Handle);
    Exit(True);
  end;

  var Failure := fpgeterrno;
  AListener.Short := (Failure = ErrorTooManyFiles) or (Failure = ErrorFileTableFull) or (Failure = ErrorNoBuffers)
    or (Failure = ErrorNoMemory);
  Result := False;
end;

procedure ListenerClose(var AListener: TBackendListener);
begin
  if (AListener.Socket = BadSocket) or AListener.Closing then
    Exit;

  if AListener.Pending then
  begin
    { fires an armed listener; ListenerTake closes the descriptor }
    AListener.Closing := True;
    fpShutdown(cint(AListener.Socket), ShutBoth);
  end
  else
  begin
    fpClose(cint(AListener.Socket));
    AListener.Socket := BadSocket;
  end;
end;

function ListenerIdle(var AListener: TBackendListener): Boolean;
begin
  Result := not AListener.Pending;
end;

end.
