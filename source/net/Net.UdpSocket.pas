{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       UDP / 멀티캐스트 소켓 (독립 IOCP 엔진, TCP 코어 무손상)                  }
{       - IUdpServer / IUdpClient / IMulticastSocket 인터페이스  }
{       - TUdpServer / TUdpClient / TMulticastSocket            }
{       - 다중 WSARecvFrom 완료 루프, 비동기 콜백 + 동기 옵션, IPv4/IPv6        }
{                                                                              }
{******************************************************************************}
unit Net.UdpSocket;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,

  Winapi.Windows,

  Net.Winsock2,
  Net.Wship6,
  Net.SocketAPI,

  System.SyncObjsExt;
{$ENDREGION}

const
  /// <summary>OnReceived 가 없을 때 ReceiveSync 용 큐에 쌓아 둘 데이터그램 수의 기본 상한.</summary>
  UDP_DEFAULT_MAX_QUEUED = 4096;

type
  TUdpDataProc     = reference to procedure(const APeerAddr: string; const APeerPort: Word; const AData: TBytes);
  TUdpSendCallback = reference to procedure(const ASuccess: Boolean);
  TUdpErrorProc    = reference to procedure(const AError: string);

  /// <summary>동기 수신 1건(데이터그램)</summary>
  TUdpDatagram = record
    PeerAddr: string;
    PeerPort: Word;
    Data: TBytes;
  end;

  TUdpBase = class;

  {$REGION 'Interfaces'}

  /// <summary>공통 UDP 소켓 인터페이스</summary>
  IUdpSocket = interface
    ['{4E9B1A20-3C7D-4F58-9A6E-2B1D7C8E5F31}']
    /// <summary>엔진 활성 여부.</summary>
    function GetActive: Boolean;
    /// <summary>내부 소켓 핸들.</summary>
    function GetSocket: TSocket;
    /// <summary>수신 콜백.</summary>
    function GetOnReceived: TUdpDataProc;
    /// <summary>수신 콜백 설정. nil 이면 데이터그램을 큐에 쌓는다.</summary>
    procedure SetOnReceived(const AValue: TUdpDataProc);
    /// <summary>오류 콜백.</summary>
    function GetOnError: TUdpErrorProc;
    /// <summary>오류 콜백 설정.</summary>
    procedure SetOnError(const AValue: TUdpErrorProc);

    /// <summary>지정 대상으로 데이터그램 송신. ACallback 은 성공 여부를 받는다.</summary>
    procedure SendTo(const AHost: string; const APort: Word; const AData: TBytes;
      const ACallback: TUdpSendCallback = nil);
    /// <summary>다음 데이터그램 1건을 기다린다. ATimeoutMs 가 0 이하면 무한 대기, 시간 초과 시 False. 주의: OnReceived 가 설정돼 있으면 큐에 쌓이지 않아 False 를 반환한다.</summary>
    function ReceiveSync(const ATimeoutMs: Integer; out ADatagram: TUdpDatagram): Boolean;
    /// <summary>엔진 종료. 소켓을 닫고 IO 스레드를 조인한 뒤 IOCP 를 닫는다.</summary>
    procedure Close;

    /// <summary>엔진 활성 여부(읽기 전용).</summary>
    property Active: Boolean read GetActive;
    /// <summary>내부 소켓 핸들(읽기 전용).</summary>
    property Socket: TSocket read GetSocket;
    /// <summary>수신 콜백. nil 이면 ReceiveSync 로 꺼낸다.</summary>
    property OnReceived: TUdpDataProc read GetOnReceived write SetOnReceived;
    /// <summary>오류 콜백.</summary>
    property OnError: TUdpErrorProc read GetOnError write SetOnError;
  end;

  /// <summary>UDP 서버 인터페이스</summary>
  IUdpServer = interface(IUdpSocket)
    ['{7A2C4D81-5E6F-4A09-8B3C-1D9E2F7A4C58}']
    /// <summary>AHost:APort 에 bind 하고 수신 시작. AHost='' 이면 와일드카드.</summary>
    function Start(const AHost: string; const APort: Word; const AFamily: Integer = AF_INET): Boolean;
  end;

  /// <summary>UDP 클라이언트 인터페이스</summary>
  IUdpClient = interface(IUdpSocket)
    ['{9C5E1B30-7A8D-4C29-A1F4-3B2E6D9C8A07}']
    /// <summary>대상으로 connected UDP 를 설정하고 수신 시작.</summary>
    function Connect(const AHost: string; const APort: Word): Boolean;
    /// <summary>connected 대상으로 송신. ACallback 은 성공 여부를 받는다.</summary>
    procedure Send(const AData: TBytes; const ACallback: TUdpSendCallback = nil);
    /// <summary>connected 대상으로 동기 송신. ATimeoutMs 는 쓰이지 않는다(호환용).</summary>
    function SendSync(const AData: TBytes; const ATimeoutMs: Integer = 0): Boolean;
  end;

  /// <summary>멀티캐스트 소켓 인터페이스</summary>
  IMulticastSocket = interface(IUdpSocket)
    ['{B1D7F340-9C2A-4E68-83A5-5F1C7B3D9E62}']
    /// <summary>APort 에 bind(SO_REUSEADDR) 하고 수신 시작.</summary>
    function Open(const APort: Word; const AFamily: Integer = AF_INET): Boolean;
    /// <summary>그룹 가입. AInterfaceAddr='' 이면 기본 인터페이스.</summary>
    function JoinGroup(const AGroupAddr: string; const AInterfaceAddr: string = ''): Boolean;
    /// <summary>그룹 탈퇴.</summary>
    function LeaveGroup(const AGroupAddr: string; const AInterfaceAddr: string = ''): Boolean;
    /// <summary>멀티캐스트 송신 TTL(홉 수) 설정.</summary>
    procedure SetMulticastTTL(const ATTL: Integer);
    /// <summary>자기가 보낸 멀티캐스트를 로컬에서 되받을지 설정.</summary>
    procedure SetMulticastLoop(const AEnable: Boolean);
    /// <summary>멀티캐스트 송신 인터페이스(IPv4 주소) 설정. 주의: 잘못된 주소 문자열이면 아무 일도 하지 않고 오류도 알리지 않는다. IPv6 소켓에서는 무시된다.</summary>
    procedure SetMulticastIF(const AInterfaceAddr: string);
    /// <summary>그룹 주소로 송신.</summary>
    procedure SendToGroup(const AGroupAddr: string; const APort: Word; const AData: TBytes;
      const ACallback: TUdpSendCallback = nil);
  end;

  {$ENDREGION}

  PUdpPerIoData = ^TUdpPerIoData;
  /// <summary>수신 1건(WSARecvFrom)의 IOCP 컨텍스트. 주의: Overlapped 는 반드시 첫 필드여야 완료 포인터를 이 레코드로 되돌릴 수 있다.</summary>
  TUdpPerIoData = record
    Overlapped: TWSAOverlapped;   // 반드시 첫 필드
    WsaBuf: TWSABUF;
    From: TSockAddrStorage;
    FromLen: Integer;
    Buffer: TBytes;               // 수신 버퍼(ARecvBufSize)
  end;

  /// <summary>IOCP 완료를 처리하는 IO 스레드. Execute 가 소유자의 ProcessIoEvent 를 반복 호출한다.</summary>
  TUdpIoThread = class(TThread)
  private
    FOwner: TUdpBase;
  protected
    procedure Execute; override;
  public
    constructor Create(const AOwner: TUdpBase);
  end;

  {$REGION 'Documentation'}
  /// <summary>독립 IOCP UDP 엔진(베이스). 직접 사용하지 말고 파생 클래스를 사용.</summary>
  {$ENDREGION}
  TUdpBase = class(TInterfacedObject, IUdpSocket)
  private
    FIocpHandle: THandle;
    FSocket: TSocket;
    FFamily: Integer;
    FIoThreadCount: Integer;
    FPendingRecvs: Integer;
    FRecvBufSize: Integer;
    FIoThreads: TArray<TUdpIoThread>;
    FPerIoCount: Integer;
    FActive: Boolean;
    FStopping: Boolean;
    FQueueLock: ILockable;
    FQueue: TQueue<TUdpDatagram>;
    FQueueEvent: TEvent;
    FMaxQueued: Integer;
    FSocketReceiveBuffer: Integer;
    FCloseLock: TObject;      // Close 를 한 번에 하나만(TMonitor)

    FOnReceived: TUdpDataProc;
    FOnError: TUdpErrorProc;

    function  _NewIo: PUdpPerIoData;
    procedure _FreeIo(const P: PUdpPerIoData);
    function  _PostRecv(const P: PUdpPerIoData): Boolean;
    procedure _HandleRecv(const P: PUdpPerIoData; const ABytes: Cardinal);
    procedure _DeliverDatagram(const APeerAddr: string; const APeerPort: Word; const AData: TBytes);
    procedure _Error(const AError: string);
    procedure _CloseLocked(const ASelfIo: TUdpIoThread);
    function  GetActive: Boolean;
    function  GetSocket: TSocket;
    function  GetOnReceived: TUdpDataProc;
    procedure SetOnReceived(const AValue: TUdpDataProc);
    function  GetOnError: TUdpErrorProc;
    procedure SetOnError(const AValue: TUdpErrorProc);
    procedure SetSocketReceiveBuffer(const AValue: Integer);
  protected
    /// <summary>소켓을 IOCP 에 연결하고 IO 스레드 시작 + N개 WSARecvFrom 게시. 파생이 소켓 준비 후 호출.</summary>
    /// <remarks>주의: 소켓의 소유권을 넘겨받는다. 실패하면 소켓까지 닫고 스레드·IOCP 를 모두 정리하므로
    ///   호출자는 실패 뒤에 그 소켓을 닫지 않는다(두 번 닫으면 그새 재사용된 남의 핸들을 닫는다).</remarks>
    function StartEngine(const ASocket: TSocket; const AFamily: Integer): Boolean;
    /// <summary>host:port 로 바인딩된 UDP 소켓 생성(AReuse=True 면 SO_REUSEADDR). AHost='' 이면 와일드카드.</summary>
    function CreateBoundSocket(const AHost: string; const APort: Word; const AFamily: Integer; const AReuse, AIsServer: Boolean; out ASocket: TSocket): Boolean;
    /// <summary>호스트:포트 문자열을 SOCKADDR_STORAGE 로 변환(getaddrinfo). 성공 시 ALen 설정.</summary>
    function ResolveAddr(const AHost: string; const APort: Word; out AAddr: TSockAddrStorage; out ALen: Integer): Boolean;
    /// <summary>IO 스레드 1회 완료 처리. False 면 스레드 종료.</summary>
    function ProcessIoEvent: Boolean;
  public
    constructor Create(const AIoThreads: Integer = 2; const APendingRecvs: Integer = 0; const ARecvBufSize: Integer = 65536);
    destructor Destroy; override;

    /// <summary>지정 대상으로 데이터그램 송신(동기 sendto). 콜백은 성공여부.</summary>
    procedure SendTo(const AHost: string; const APort: Word; const AData: TBytes; const ACallback: TUdpSendCallback = nil);
    /// <summary>동기 수신: 다음 데이터그램 1건. timeout(ms, 0=무한) 시 False.</summary>
    function ReceiveSync(const ATimeoutMs: Integer; out ADatagram: TUdpDatagram): Boolean;
    /// <summary>엔진 종료: 소켓 닫기 + 미완료 IO 정리 + IO 스레드 조인 + IOCP 닫기.</summary>
    procedure Close;

    /// <summary>엔진 활성 여부(읽기 전용).</summary>
    property Active: Boolean read GetActive;
    /// <summary>내부 소켓 핸들(읽기 전용).</summary>
    property Socket: TSocket read GetSocket;
    /// <summary>수신 콜백. nil 이면 ReceiveSync 로 꺼낸다.</summary>
    property OnReceived: TUdpDataProc read GetOnReceived write SetOnReceived;
    /// <summary>오류 콜백.</summary>
    property OnError: TUdpErrorProc read GetOnError write SetOnError;
    /// <summary>OnReceived 가 없을 때 큐에 쌓아 둘 데이터그램 수 상한. 기본 UDP_DEFAULT_MAX_QUEUED.</summary>
    /// <remarks>주의: 넘치면 <b>가장 오래된 데이터그램부터 버린다</b>(ReceiveSync 로 꺼내 가지 않아도
    ///   메모리가 끝없이 늘지 않게). 0 이하면 상한이 없다.</remarks>
    property MaxQueued: Integer read FMaxQueued write FMaxQueued;
    /// <summary>운영체제가 이 소켓에 쌓아 두는 수신 버퍼(SO_RCVBUF, 바이트). 0(기본)이면 운영체제 기본값.</summary>
    /// <remarks>한꺼번에 몰려오는 데이터그램은 이 버퍼가 차면 운영체제가 버린다 — 받는 쪽이 빨라도
    ///   소용없다. 폭주를 받아야 하면 몇 MB 로 키운다. 여는 중인 소켓에도 바로 적용된다.</remarks>
    property SocketReceiveBuffer: Integer read FSocketReceiveBuffer write SetSocketReceiveBuffer;
  end;

  {$REGION 'Documentation'}
  /// <summary>UDP 서버: 고정 포트 bind + 수신, peer 별 SendTo 응답.</summary>
  {$ENDREGION}
  TUdpServer = class(TUdpBase, IUdpServer)
  public
    /// <summary>AHost:APort 에 bind 하고 수신 시작. AHost='' 이면 와일드카드.</summary>
    function Start(const AHost: string; const APort: Word; const AFamily: Integer = AF_INET): Boolean;
  end;

  {$REGION 'Documentation'}
  /// <summary>UDP 클라이언트: 대상 송신 + 수신. (옵션) connected UDP.</summary>
  {$ENDREGION}
  TUdpClient = class(TUdpBase, IUdpClient)
  private
    FTargetAddr: TSockAddrStorage;
    FTargetLen: Integer;
    FConnected: Boolean;
  public
    /// <summary>대상 서버로 connected UDP 설정(ephemeral bind + connect) 후 수신 시작.</summary>
    function Connect(const AHost: string; const APort: Word): Boolean;
    /// <summary>connected 대상으로 송신.</summary>
    procedure Send(const AData: TBytes; const ACallback: TUdpSendCallback = nil);
    /// <summary>동기 송신(connected). timeout 은 호환용(sendto 는 즉시).</summary>
    function SendSync(const AData: TBytes; const ATimeoutMs: Integer = 0): Boolean;
  end;

  {$REGION 'Documentation'}
  /// <summary>멀티캐스트 소켓: 그룹 가입/탈퇴 + 그룹 송신 + 수신(대칭, IPv4/IPv6).</summary>
  {$ENDREGION}
  TMulticastSocket = class(TUdpBase, IMulticastSocket)
  public
    /// <summary>APort 에 bind(SO_REUSEADDR) 하고 수신 시작. AFamily=AF_INET 또는 AF_INET6.</summary>
    function Open(const APort: Word; const AFamily: Integer = AF_INET): Boolean;
    /// <summary>그룹 가입(다중 가능). AInterfaceAddr='' 이면 기본 인터페이스.</summary>
    function JoinGroup(const AGroupAddr: string; const AInterfaceAddr: string = ''): Boolean;
    /// <summary>그룹 탈퇴.</summary>
    function LeaveGroup(const AGroupAddr: string; const AInterfaceAddr: string = ''): Boolean;
    /// <summary>멀티캐스트 송신 TTL(홉 수) 설정.</summary>
    procedure SetMulticastTTL(const ATTL: Integer);
    /// <summary>자기가 보낸 멀티캐스트를 로컬에서 되받을지 설정.</summary>
    procedure SetMulticastLoop(const AEnable: Boolean);
    /// <summary>멀티캐스트 송신 인터페이스(IPv4 주소) 설정. 주의: 잘못된 주소 문자열이면 아무 일도 하지 않고 오류도 알리지 않는다. IPv6 소켓에서는 무시된다.</summary>
    procedure SetMulticastIF(const AInterfaceAddr: string);
    /// <summary>그룹 주소로 송신.</summary>
    procedure SendToGroup(const AGroupAddr: string; const APort: Word; const AData: TBytes; const ACallback: TUdpSendCallback = nil);
  end;

implementation

const
  SHUTDOWN_FLAG = ULONG_PTR(-1);

{$REGION 'TUdpIoThread'}

constructor TUdpIoThread.Create(const AOwner: TUdpBase);
begin
  inherited Create(False);

  FOwner := AOwner;
  FreeOnTerminate := False;
end;

procedure TUdpIoThread.Execute;
begin
  while FOwner.ProcessIoEvent do;
end;

{$ENDREGION}

{$REGION 'TUdpBase'}

procedure TUdpBase.SetSocketReceiveBuffer(const AValue: Integer);
begin
  FSocketReceiveBuffer := AValue;
  if (AValue > 0) and FActive and (FSocket <> INVALID_SOCKET) then
    TSocketAPI.SetRcvBuf(FSocket, AValue);
end;

constructor TUdpBase.Create(const AIoThreads, APendingRecvs, ARecvBufSize: Integer);
begin
  inherited Create;

  FSocket := INVALID_SOCKET;
  FIoThreadCount := AIoThreads;
  if (FIoThreadCount <= 0) then
    FIoThreadCount := 2;

  FRecvBufSize := ARecvBufSize;
  if (FRecvBufSize <= 0) then
    FRecvBufSize := 65536;

  FPendingRecvs := APendingRecvs;
  if (FPendingRecvs <= 0) then
    FPendingRecvs := FIoThreadCount * 2;

  FQueueLock := TSafeObject.Create;
  FQueue := TQueue<TUdpDatagram>.Create;
  FQueueEvent := TEvent.Create(nil, True, False, '');
  FMaxQueued := UDP_DEFAULT_MAX_QUEUED;
  FCloseLock := TObject.Create;
end;

destructor TUdpBase.Destroy;
begin
  Close;
  FreeAndNil(FQueue);
  FreeAndNil(FQueueEvent);
  FreeAndNil(FCloseLock);

  inherited Destroy;
end;

function TUdpBase._NewIo: PUdpPerIoData;
begin
  New(Result);
  FillChar(Result^, SizeOf(TUdpPerIoData), 0);
  SetLength(Result.Buffer, FRecvBufSize);
  AtomicIncrement(FPerIoCount);
end;

procedure TUdpBase._FreeIo(const P: PUdpPerIoData);
begin
  if (P = nil) then
    Exit;

  P.Buffer := nil;   // 관리형 finalize
  Dispose(P);
  AtomicDecrement(FPerIoCount);
end;

function TUdpBase._PostRecv(const P: PUdpPerIoData): Boolean;
var
  LBytes: DWORD;
  LFlags: DWORD;
  LSocket: TSocket;
begin
  // 주의: 한 번 읽은 핸들로만 게시한다 — Close 가 닫은 뒤의 번호는 다른 소켓이 받아 쓸 수 있다.
  LSocket := FSocket;
  if FStopping or (LSocket = INVALID_SOCKET) then
  begin
    Exit(False);
  end;
  FillChar(P.Overlapped, SizeOf(TWSAOverlapped), 0);
  P.FromLen := SizeOf(TSockAddrStorage);
  P.WsaBuf.buf := PAnsiChar(@P.Buffer[0]);
  P.WsaBuf.len := FRecvBufSize;

  LBytes := 0;
  LFlags := 0;

  // WSARecvFrom: var lpNumberOfBytesRecvd, var lpFlags
  if (WSARecvFrom(LSocket, @P.WsaBuf, 1, LBytes, LFlags, PSockAddr(@P.From), @P.FromLen,
        PWSAOverlapped(P), nil) = SOCKET_ERROR)
    and (WSAGetLastError <> WSA_IO_PENDING) then
    Exit(False);

  Result := True;
end;

function TUdpBase.StartEngine(const ASocket: TSocket; const AFamily: Integer): Boolean;
var
  I: Integer;
  LPerIo: PUdpPerIoData;
begin
  // 앞선 Close 가 세운 종료 표시를 내린다 — 남아 있으면 다시 시작한 엔진이 첫 완료부터 버린다.
  FStopping := False;
  FSocket := ASocket;
  FFamily := AFamily;

  FIocpHandle := CreateIoCompletionPort(INVALID_HANDLE_VALUE, 0, 0, 0);
  if (FIocpHandle = 0) then
  begin
    Close;
    Exit(False);
  end;

  if (CreateIoCompletionPort(FSocket, FIocpHandle, ULONG_PTR(FSocket), 0) = 0) then
  begin
    Close;
    Exit(False);
  end;

  SetLength(FIoThreads, FIoThreadCount);
  for I := 0 to FIoThreadCount - 1 do
    FIoThreads[I] := TUdpIoThread.Create(Self);

  // 다중 미해결 WSARecvFrom 게시. 최소 1개라도 성공해야 엔진이 수신 가능.
  // 전부 실패하면 FActive=True 로 만들어 봐야 수신 영원히 안 옴 → False 반환.
  var LPosted: Integer := 0;
  for I := 0 to FPendingRecvs - 1 do
  begin
    LPerIo := _NewIo;
    if _PostRecv(LPerIo) then
      Inc(LPosted)
    else
      _FreeIo(LPerIo);
  end;
  if (LPosted = 0) then
  begin
    // 소켓·IO 스레드·IOCP 를 모두 정리한다(호출자는 아무것도 닫지 않는다).
    Close;
    Exit(False);
  end;

  FActive := True;
  Result := True;
end;

function TUdpBase.CreateBoundSocket(const AHost: string; const APort: Word; const AFamily: Integer; const AReuse, AIsServer: Boolean; out ASocket: TSocket): Boolean;
var
  LAddr: TSockAddrStorage;
  LLen: Integer;
  LHost: string;
begin
  ASocket := TSocketAPI.NewSocket(AFamily, SOCK_DGRAM, IPPROTO_UDP);
  if (ASocket = INVALID_SOCKET) then Exit(False);

  if AReuse then
    TSocketAPI.SetSockOpt<Integer>(ASocket, SOL_SOCKET, SO_REUSEADDR, 1);

  if (FSocketReceiveBuffer > 0) then
    TSocketAPI.SetRcvBuf(ASocket, FSocketReceiveBuffer);

  // 와일드카드: IPv4='0.0.0.0', IPv6='::'
  LHost := AHost;
  if (LHost = '') then
  begin
    if (AFamily = AF_INET6) then
      LHost := '::'
    else
      LHost := '0.0.0.0';
  end;

  if not ResolveAddr(LHost, APort, LAddr, LLen) then
  begin
    TSocketAPI.CloseSocket(ASocket);
    ASocket := INVALID_SOCKET;
    Exit(False);
  end;

  // 서버만 LUMI_LOCAL_ONLY 를 따른다. 클라이언트는 밖으로 보내야 하고, 멀티캐스트는 모든 주소에 묶여야 받는다
  var LBound := if AIsServer then TSocketAPI.BindListener(ASocket, PSockAddr(@LAddr), LLen)
    else TSocketAPI.Bind(ASocket, PSockAddr(@LAddr), LLen);
  if (LBound <> 0) then
  begin
    TSocketAPI.CloseSocket(ASocket);
    ASocket := INVALID_SOCKET;
    Exit(False);
  end;

  Result := True;
end;

function TUdpBase.ResolveAddr(const AHost: string; const APort: Word; out AAddr: TSockAddrStorage; out ALen: Integer): Boolean;
var
  LHints: TRawAddrInfo;
  LAddrInfo: PRawAddrInfo;
begin
  FillChar(AAddr, SizeOf(AAddr), 0);
  ALen := 0;

  FillChar(LHints, SizeOf(TRawAddrInfo), 0);
  LHints.ai_family := FFamily;     // 엔진 패밀리 고정(서버/클라/멀티캐스트가 설정)
  LHints.ai_socktype := SOCK_DGRAM;
  LHints.ai_protocol := IPPROTO_UDP;

  LAddrInfo := TSocketAPI.GetAddrInfo(AHost, APort, LHints);
  if (LAddrInfo = nil) then Exit(False);
  try
    // ai_addrlen 은 size_t(NativeUInt) → Integer 로 캐스트
    ALen := Integer(LAddrInfo.ai_addrlen);
    Move(LAddrInfo.ai_addr^, AAddr, LAddrInfo.ai_addrlen);
    Result := True;
  finally
    TSocketAPI.FreeAddrInfo(LAddrInfo);
  end;
end;

procedure TUdpBase._DeliverDatagram(const APeerAddr: string; const APeerPort: Word; const AData: TBytes);
var
  LDatagram: TUdpDatagram;
begin
  if Assigned(FOnReceived) then
    FOnReceived(APeerAddr, APeerPort, AData)
  else
  begin
    LDatagram.PeerAddr := APeerAddr;
    LDatagram.PeerPort := APeerPort;
    LDatagram.Data := AData;

    FQueueLock.Enter;
    try
      // 상한을 넘으면 가장 오래된 것부터 버린다(MaxQueued 참조).
      while (FMaxQueued > 0) and (FQueue.Count >= FMaxQueued) do
      begin
        FQueue.Dequeue;
      end;

      FQueue.Enqueue(LDatagram);
      FQueueEvent.SetEvent;
    finally
      FQueueLock.Leave;
    end;
  end;
end;

procedure TUdpBase._HandleRecv(const P: PUdpPerIoData; const ABytes: Cardinal);
var
  LData: TBytes;
  LPeerAddr: string;
  LPeerPort: Word;
begin
  if (ABytes > 0) then
  begin
    SetLength(LData, ABytes);
    Move(P.Buffer[0], LData[0], ABytes);

    LPeerAddr := '';
    LPeerPort := 0;
    // ExtractAddrInfo 는 var 파라미터(AIP, APort)
    TSocketAPI.ExtractAddrInfo(PSockAddr(@P.From), P.FromLen, LPeerAddr, LPeerPort);

    _DeliverDatagram(LPeerAddr, LPeerPort, LData);
  end;
end;

procedure TUdpBase._Error(const AError: string);
begin
  if Assigned(FOnError) then
    FOnError(AError);
end;

function TUdpBase.GetActive: Boolean;
begin
  Result := FActive;
end;

function TUdpBase.GetSocket: TSocket;
begin
  Result := FSocket;
end;

function TUdpBase.GetOnReceived: TUdpDataProc;
begin
  Result := FOnReceived;
end;

procedure TUdpBase.SetOnReceived(const AValue: TUdpDataProc);
begin
  FOnReceived := AValue;
end;

function TUdpBase.GetOnError: TUdpErrorProc;
begin
  Result := FOnError;
end;

procedure TUdpBase.SetOnError(const AValue: TUdpErrorProc);
begin
  FOnError := AValue;
end;

function TUdpBase.ProcessIoEvent: Boolean;
var
  LBytes: Cardinal;
  LKey: ULONG_PTR;
  LPerIo: PUdpPerIoData;
  LOk: Boolean;
begin
  LBytes := 0;
  LKey := 0;
  LPerIo := nil;

  LOk := GetQueuedCompletionStatus(FIocpHandle, LBytes, LKey, POverlapped(LPerIo), INFINITE);

  // StopLoop 가 보낸 종료 신호
  if (LKey = SHUTDOWN_FLAG) then Exit(False);

  if (LPerIo = nil) then
  begin
    // 완료 데이터 없음: 핸들이 닫혔거나 일시 오류
    if not LOk then Exit(False);
    Exit(True);
  end;

  // 종료 중이거나 다시 시작한 엔진의 소켓이 아니면(완료 키가 옛 소켓) 재게시하지 않고 해제(미완료 IO drain)
  if FStopping or (LKey <> ULONG_PTR(FSocket)) then
  begin
    _FreeIo(LPerIo);
    Exit(True);
  end;

  if LOk then
  begin
    try
      _HandleRecv(LPerIo, LBytes);
    except
      on E: Exception do _Error(E.Message);
    end;

    // 같은 per-IO 즉시 재게시
    if not _PostRecv(LPerIo) then
      _FreeIo(LPerIo);
  end
  else
  begin
    // 이 데이터그램 수신은 실패(예: ICMP port unreachable on connected UDP). 재게시로 수신 지속.
    if not _PostRecv(LPerIo) then
      _FreeIo(LPerIo);
  end;

  Result := True;
end;

procedure TUdpBase.SendTo(const AHost: string; const APort: Word; const AData: TBytes; const ACallback: TUdpSendCallback);
var
  LAddr: TSockAddrStorage;
  LLen: Integer;
  LSent: Integer;
  LOk: Boolean;
begin
  LOk := False;
  try
    if (FSocket = INVALID_SOCKET) then Exit;
    if not ResolveAddr(AHost, APort, LAddr, LLen) then Exit;

    // SendTo 는 const Buf(untyped const) — 빈 페이로드 시 더미 변수로 안전 전달
    if (Length(AData) = 0) then
    begin
      var LDummy: Byte := 0;
      LSent := TSocketAPI.SendTo(FSocket, PSockAddr(@LAddr), LLen, LDummy, 0, 0);
    end
    else
    begin
      LSent := TSocketAPI.SendTo(FSocket, PSockAddr(@LAddr), LLen, AData[0], Length(AData), 0);
    end;

    LOk := (LSent >= 0);
  finally
    if Assigned(ACallback) then
      ACallback(LOk);
  end;
end;

function TUdpBase.ReceiveSync(const ATimeoutMs: Integer; out ADatagram: TUdpDatagram): Boolean;
var
  LWait: Cardinal;
begin
  FQueueLock.Enter;
  try
    if (FQueue.Count > 0) then
    begin
      ADatagram := FQueue.Dequeue;
      if (FQueue.Count = 0) then FQueueEvent.ResetEvent;
      Exit(True);
    end;

    if (FStopping) or (not FActive) then Exit(False);

    FQueueEvent.ResetEvent;
  finally
    FQueueLock.Leave;
  end;

  if (ATimeoutMs <= 0) then
    LWait := INFINITE
  else
    LWait := Cardinal(ATimeoutMs);

  FQueueEvent.WaitFor(LWait);

  FQueueLock.Enter;
  try
    if (FQueue.Count > 0) then
    begin
      ADatagram := FQueue.Dequeue;
      if (FQueue.Count = 0) and (not FStopping) then FQueueEvent.ResetEvent;
      Exit(True);
    end;

    Result := False;
  finally
    FQueueLock.Leave;
  end;
end;

procedure TUdpBase.Close;
var
  I: Integer;
  LSelfIo: TUdpIoThread;
begin
  // OnReceived 안에서(IO 스레드에서) 부른 Close 인가 — 그 스레드는 기다릴 수 없다(자기 자신을 기다린다).
  LSelfIo := nil;
  for I := 0 to Length(FIoThreads) - 1 do
  begin
    if (FIoThreads[I] <> nil) and (FIoThreads[I].ThreadID = TThread.CurrentThread.ThreadID) then
    begin
      LSelfIo := FIoThreads[I];
    end;
  end;

  // 주의: 두 스레드가 함께 닫으면 같은 핸들을 두 번 닫고 같은 스레드를 두 번 해제한다 — 하나씩.
  //   IO 스레드는 기다리지 않는다: 다른 스레드가 이미 닫는 중이면 그쪽이 이 스레드를 기다리고 있다.
  if (LSelfIo <> nil) then
  begin
    if not TMonitor.TryEnter(FCloseLock) then
    begin
      FStopping := True;
      Exit;
    end;
  end
  else
  begin
    TMonitor.Enter(FCloseLock);
  end;
  try
    _CloseLocked(LSelfIo);
  finally
    TMonitor.Exit(FCloseLock);
  end;
end;

procedure TUdpBase._CloseLocked(const ASelfIo: TUdpIoThread);
var
  I: Integer;
  LBytes: Cardinal;
  LKey: ULONG_PTR;
  LPerIo: PUdpPerIoData;
  LInFlight: Integer;
begin
  if (FIocpHandle = 0) and (FSocket = INVALID_SOCKET) then
    Exit;

  FStopping := True;
  FActive := False;

  // 동기 대기자 깨우기
  if (FQueueEvent <> nil) then
    FQueueEvent.SetEvent;

  // 소켓 닫기 → 미해결 WSARecvFrom 이 완료 큐에 오류로 들어와 IO 스레드가 _FreeIo 함
  var LSocket := FSocket;
  FSocket := INVALID_SOCKET;
  if (LSocket <> INVALID_SOCKET) then
  begin
    TSocketAPI.CloseSocket(LSocket);
  end;

  // 각 IO 스레드에 종료 신호
  if (FIocpHandle <> 0) then
  begin
    for I := 0 to Length(FIoThreads) - 1 do
      PostQueuedCompletionStatus(FIocpHandle, 0, SHUTDOWN_FLAG, nil);
  end;

  // IO 스레드 조인. 부른 IO 스레드 자신은 콜백에서 돌아간 뒤 스스로 끝나고 스스로 해제한다.
  for I := 0 to Length(FIoThreads) - 1 do
  begin
    if (FIoThreads[I] = ASelfIo) then
    begin
      if (ASelfIo <> nil) then
      begin
        ASelfIo.FreeOnTerminate := True;
      end;
    end
    else if (FIoThreads[I] <> nil) then
    begin
      FIoThreads[I].WaitFor;
      FIoThreads[I].Free;
    end;
  end;

  FIoThreads := nil;

  // 남은 미완료 IO drain(스레드 종료 후 메인에서). 부른 IO 스레드가 지금 쥔 하나는 그 스레드가 해제한다.
  if (ASelfIo <> nil) then
  begin
    LInFlight := 1;
  end
  else
  begin
    LInFlight := 0;
  end;
  if (FIocpHandle <> 0) then
  begin
    while (AtomicCmpExchange(FPerIoCount, 0, 0) > LInFlight) do
    begin
      LPerIo := nil;
      if not GetQueuedCompletionStatus(FIocpHandle, LBytes, LKey, POverlapped(LPerIo), 10) then
      begin
        if (LPerIo = nil) then Continue;
      end;

      if (LPerIo <> nil) then
        _FreeIo(LPerIo);
    end;

    CloseHandle(FIocpHandle);
    FIocpHandle := 0;
  end;
end;

{$ENDREGION}

{$REGION 'TUdpServer'}

function TUdpServer.Start(const AHost: string; const APort: Word; const AFamily: Integer): Boolean;
var
  LSocket: TSocket;
begin
  if FActive then
    Exit(False);

  FFamily := AFamily;
  if not CreateBoundSocket(AHost, APort, AFamily, False, True, LSocket) then
    Exit(False);

  Result := StartEngine(LSocket, AFamily);
end;

{$ENDREGION}

{$REGION 'TUdpClient'}

function TUdpClient.Connect(const AHost: string; const APort: Word): Boolean;
var
  LHints: TRawAddrInfo;
  LAddrInfo: PRawAddrInfo;
  LSocket: TSocket;
  LFamily: Integer;
begin
  if FActive then Exit(False);

  // 대상 주소 해석(AF 자동)
  FillChar(LHints, SizeOf(TRawAddrInfo), 0);
  LHints.ai_family := AF_UNSPEC;
  LHints.ai_socktype := SOCK_DGRAM;
  LHints.ai_protocol := IPPROTO_UDP;

  LAddrInfo := TSocketAPI.GetAddrInfo(AHost, APort, LHints);
  if (LAddrInfo = nil) then
    Exit(False);

  try
    LFamily := LAddrInfo.ai_family;
    FFamily := LFamily;
    FTargetLen := Integer(LAddrInfo.ai_addrlen);
    Move(LAddrInfo.ai_addr^, FTargetAddr, LAddrInfo.ai_addrlen);
  finally
    TSocketAPI.FreeAddrInfo(LAddrInfo);
  end;

  // ephemeral bind(port 0) + connect(대상)
  if not CreateBoundSocket('', 0, LFamily, False, False, LSocket) then
    Exit(False);

  if (TSocketAPI.Connect(LSocket, PSockAddr(@FTargetAddr), FTargetLen) <> 0) then
  begin
    TSocketAPI.CloseSocket(LSocket);
    Exit(False);
  end;

  FConnected := True;

  Result := StartEngine(LSocket, LFamily);
  if not Result then
  begin
    FConnected := False;
  end;
end;

procedure TUdpClient.Send(const AData: TBytes; const ACallback: TUdpSendCallback);
var
  LSent: Integer;
  LOk: Boolean;
begin
  LOk := False;
  try
    if (FSocket = INVALID_SOCKET) or (not FConnected) then Exit;

    // Send 는 const Buf(untyped const) — 빈 페이로드 시 더미 변수로 안전 전달
    if (Length(AData) = 0) then
    begin
      var LDummy: Byte := 0;
      LSent := TSocketAPI.Send(FSocket, LDummy, 0, 0);
    end
    else
    begin
      LSent := TSocketAPI.Send(FSocket, AData[0], Length(AData), 0);
    end;

    LOk := (LSent >= 0);
  finally
    if Assigned(ACallback) then
      ACallback(LOk);
  end;
end;

function TUdpClient.SendSync(const AData: TBytes; const ATimeoutMs: Integer): Boolean;
var
  LRes: Boolean;
begin
  LRes := False;
  Send(AData,
    procedure(const ASuccess: Boolean)
    begin
      LRes := ASuccess;
    end);
  Result := LRes;
end;

{$ENDREGION}

{$REGION 'TMulticastSocket'}

function TMulticastSocket.Open(const APort: Word; const AFamily: Integer): Boolean;
var
  LSocket: TSocket;
begin
  if FActive then
    Exit(False);

  FFamily := AFamily;
  // 멀티캐스트 수신은 SO_REUSEADDR 로 다중 가입자 허용
  if not CreateBoundSocket('', APort, AFamily, True, False, LSocket) then
    Exit(False);

  Result := StartEngine(LSocket, AFamily);
end;

function TMulticastSocket.JoinGroup(const AGroupAddr, AInterfaceAddr: string): Boolean;
var
  LMReq4: ip_mreq;
  LMReq6: ipv6_mreq;
begin
  if (FSocket = INVALID_SOCKET) then
    Exit(False);

  if (FFamily = AF_INET6) then
  begin
    FillChar(LMReq6, SizeOf(LMReq6), 0);
    if (inet_pton(AF_INET6, PChar(AGroupAddr), @LMReq6.ipv6mr_multiaddr) <> 1) then
      Exit(False);

    LMReq6.ipv6mr_interface := 0;  // 기본 인터페이스
    Result := TSocketAPI.SetSockOpt<ipv6_mreq>(FSocket, IPPROTO_IPV6, IPV6_JOIN_GROUP, LMReq6) = 0;
  end
  else
  begin
    FillChar(LMReq4, SizeOf(LMReq4), 0);
    if (inet_pton(AF_INET, PChar(AGroupAddr), @LMReq4.imr_multiaddr) <> 1) then
      Exit(False);

    if (AInterfaceAddr <> '') then
      inet_pton(AF_INET, PChar(AInterfaceAddr), @LMReq4.imr_interface)
    else
      LMReq4.imr_interface.S_addr := INADDR_ANY;

    Result := TSocketAPI.SetSockOpt<ip_mreq>(FSocket, IPPROTO_IP, IP_ADD_MEMBERSHIP, LMReq4) = 0;
  end;
end;

function TMulticastSocket.LeaveGroup(const AGroupAddr, AInterfaceAddr: string): Boolean;
var
  LMReq4: ip_mreq;
  LMReq6: ipv6_mreq;
begin
  if (FSocket = INVALID_SOCKET) then
    Exit(False);

  if (FFamily = AF_INET6) then
  begin
    FillChar(LMReq6, SizeOf(LMReq6), 0);
    if (inet_pton(AF_INET6, PChar(AGroupAddr), @LMReq6.ipv6mr_multiaddr) <> 1) then
      Exit(False);

    LMReq6.ipv6mr_interface := 0;
    Result := TSocketAPI.SetSockOpt<ipv6_mreq>(FSocket, IPPROTO_IPV6, IPV6_LEAVE_GROUP, LMReq6) = 0;
  end
  else
  begin
    FillChar(LMReq4, SizeOf(LMReq4), 0);
    if (inet_pton(AF_INET, PChar(AGroupAddr), @LMReq4.imr_multiaddr) <> 1) then
      Exit(False);

    if (AInterfaceAddr <> '') then
      inet_pton(AF_INET, PChar(AInterfaceAddr), @LMReq4.imr_interface)
    else
      LMReq4.imr_interface.S_addr := INADDR_ANY;

    Result := TSocketAPI.SetSockOpt<ip_mreq>(FSocket, IPPROTO_IP, IP_DROP_MEMBERSHIP, LMReq4) = 0;
  end;
end;

procedure TMulticastSocket.SetMulticastTTL(const ATTL: Integer);
begin
  if (FSocket = INVALID_SOCKET) then
    Exit;

  if (FFamily = AF_INET6) then
    TSocketAPI.SetSockOpt<Integer>(FSocket, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, ATTL)
  else
    TSocketAPI.SetSockOpt<Integer>(FSocket, IPPROTO_IP, IP_MULTICAST_TTL, ATTL);
end;

procedure TMulticastSocket.SetMulticastLoop(const AEnable: Boolean);
var
  LVal: Integer;
begin
  if (FSocket = INVALID_SOCKET) then
    Exit;

  LVal := Ord(AEnable);
  if (FFamily = AF_INET6) then
    TSocketAPI.SetSockOpt<Integer>(FSocket, IPPROTO_IPV6, IPV6_MULTICAST_LOOP, LVal)
  else
    TSocketAPI.SetSockOpt<Integer>(FSocket, IPPROTO_IP, IP_MULTICAST_LOOP, LVal);
end;

procedure TMulticastSocket.SetMulticastIF(const AInterfaceAddr: string);
var
  LAddr: TInAddr;
begin
  // IPv4 전용(인덱스 기반 IPv6 는 범위 밖)
  if (FSocket = INVALID_SOCKET) or (FFamily = AF_INET6) then
    Exit;

  FillChar(LAddr, SizeOf(LAddr), 0);
  if (inet_pton(AF_INET, PChar(AInterfaceAddr), @LAddr) = 1) then
    TSocketAPI.SetSockOpt<TInAddr>(FSocket, IPPROTO_IP, IP_MULTICAST_IF, LAddr);
end;

procedure TMulticastSocket.SendToGroup(const AGroupAddr: string; const APort: Word; const AData: TBytes; const ACallback: TUdpSendCallback);
begin
  SendTo(AGroupAddr, APort, AData, ACallback);
end;

{$ENDREGION}

end.
