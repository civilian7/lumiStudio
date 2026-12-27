{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.Socket.Iocp;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,

  System.TimerQueue,

  Net.Winsock2,
  Net.Wship6,
  Net.SocketAPI,
  Net.Socket.Base;

type
  /// <summary>IOCP 기반 리스닝 소켓(TListenBase 구현).</summary>
  TIocpListen = class(TListenBase)
  private
    // 걸어 두고 완료를 기다리는 AcceptEx 수. 게시 전에 +1 로 자리를 잡고, 게시 실패나 완료에 -1.
    FPendingAccepts: Integer;
  end;

  /// <summary>IOCP 기반 연결(TConnectionBase 구현).</summary>
  TIocpConnection = class(TConnectionBase)
  end;

  /// <summary>Windows IOCP 기반 소켓 구현(TSocketBase 구현).</summary>
  TIocpSocket = class(TSocketBase)
  private const
    SHUTDOWN_FLAG = ULONG_PTR(-1);
    SO_UPDATE_CONNECT_CONTEXT = $7010;
    IPV6_V6ONLY = 27;
    ERROR_ABANDONED_WAIT_0 = $02DF;
    // _WSAIOW(IOC_VENDOR, 17) — 연결 시 초기 RTO·SYN 재전송 횟수를 소켓별로 정한다(Windows 10+)
    SIO_TCP_INITIAL_RTO = $98000011;
    TCP_INITIAL_RTO_UNSPECIFIED_RTT = $FFFF;
    TCP_INITIAL_RTO_NO_SYN_RETRANSMISSIONS = $FE;
    // AcceptEx 게시가 실패해 리스너의 슬롯이 목표보다 모자랄 때 다시 채워 보는 간격.
    // 실패는 대개 소켓·메모리 고갈이라 바로 되풀이하면 고갈을 부추긴다 — 느린 주기로만 본다.
    ACCEPT_RETRY_MS = 500;
    // 읽기 완료 한 번에 Recv 를 이어 부르는 최대 횟수. 다 못 읽었으면 0바이트 읽기를 다시 걸어
    // 완료 포트 뒤로 줄을 선다 — 빠르게 보내는 연결 하나가 IO 스레드를 붙잡지 못하게 한다.
    MAX_READS_PER_EVENT = 8;
  private type
    TAddrUnion = record
      case Integer of
        0: (IPv4: TSockAddrIn);
        1: (IPv6: TSockAddrIn6);
    end;

    TAddrBuffer = record
      Addr: TAddrUnion;
      Extra: array [0..15] of Byte;
    end;

    TAcceptExBuffer = array[0..SizeOf(TAddrBuffer) * 2 - 1] of Byte;

    TPerIoBufUnion = record
      case Integer of
        0: (DataBuf: WSABUF);
        // 이 Buffer는 AcceptEx가 단말 주소 데이터를 저장하는 데만 사용되며, 크기는 주소 구조체의 2배
        1: (AcceptExBuffer: TAcceptExBuffer);
    end;

    TIocpAction = (ioAccept, ioConnect, ioRead, ioWrite, ioAdopt);

    // TCP_INITIAL_RTO_PARAMETERS (mstcpip.h) — USHORT + UCHAR, 자연 정렬로 4바이트
    TTcpInitialRtoParameters = record
      Rtt: Word;
      MaxSynRetransmissions: Byte;
    end;

    // getaddrinfo 결과 한 건의 사본. 비동기 연결이 실패하면 다음 후보로 넘어가야 하는데
    // addrinfo 목록은 _DoConnect 가 끝나면 해제되므로 필요한 것만 복사해 들고 다닌다.
    TConnectAddr = record
      Family: Integer;
      SockType: Integer;
      Protocol: Integer;
      Addr: TBytes;
    end;

    PPerIoData = ^TPerIoData;
    TPerIoData = record
      Overlapped: TWSAOverlapped;
      Buffer: TPerIoBufUnion;
      Action: TIocpAction;
      Socket: TSocket;
      Data: IData;
      Callback: TConnectionCallback;
      Host: string;   // Connect 대상(논리) 호스트(클라이언트 SNI/인증서 검증용, 프록시 터널 시 최종 타깃)
      Port: Word;     // Connect 대상(논리) 포트(프록시 CONNECT 터널의 타깃 포트)
      NextAddrs: TArray<TConnectAddr>;   // ioConnect 가 실패하면 이어서 시도할 주소들
    end;
  private
    FIocpHandle: THandle;
    FIoThreads: TArray<TIoEventThread>;
    FPerIoDataCount: NativeInt;

    FAcceptsPerListener: Integer;
    FTcpNoDelay: Boolean;
    FStopping: Integer;
    FTestAcceptFailures: Integer;

    // FConnecting·FAcceptRetryTimer 를 지킨다
    FStateLock: TObject;
    // 진행 중인 ConnectEx 의 소켓. 연결 목록에 들기 전이라 CloseAll 이 닿지 않으므로 StopLoop 가
    // 여기서 찾아 취소한다.
    FConnecting: TDictionary<TSocket, Boolean>;
    FAcceptRetryTimer: PTimer;
    FAcceptRetryNeeded: Integer;
    // Adopt 가 완료 포트에 올렸으나 아직 처리하지 않은 소켓 수. StopLoop 가 0 이 되기를 기다린다.
    FAdopting: Integer;

    function _NewIoData: PPerIoData; inline;
    procedure _FreeIoData(const P: PPerIoData); inline;

    function _AcceptTarget: Integer;
    // 리스너의 AcceptEx 를 목표 수까지 채운다. 게시가 실패하면 멈추고 느린 재시도를 건다.
    procedure _FillAccepts(const AListen: IListen);
    procedure _ScheduleAcceptRetry;
    procedure _RetryAccepts;

    procedure _TrackConnect(const ASocket: TSocket);
    procedure _UntrackConnect(const ASocket: TSocket);
    procedure _CancelConnects;
    function _IsStopping: Boolean; inline;

    // 처리기 안에서 난 예외를 기록하고 연결을 닫는다(읽기 재게시도 Close 도 건너뛴 채 남지 않게).
    procedure _HandlerFailed(const AWhere: string; const AConnection: IConnection;
      const AError: Exception);

    // TCP 접속 대상(ADialHost:ADialPort)과 논리 타깃(ALogicalHost:ALogicalPort)을 분리한
    // 공용 Connect 구현. 일반 연결은 둘이 같고, 프록시 CONNECT 터널은 다이얼=프록시, 논리=최종 타깃.
    procedure _DoConnect(const ADialHost: string; const ADialPort: Word;
      const ALogicalHost: string; const ALogicalPort: Word;
      const ACallback: TConnectionCallback);
    // AAddrs 를 앞에서부터 시도한다. 즉시 실패한 주소는 건너뛰고, ConnectEx 를 걸면 나머지를
    // PerIoData 에 실어 둔다(비동기 실패 시 _ConnectFailed 가 이어 받는다). 전부 실패하면
    // 콜백을 한 번만 부른다.
    procedure _ConnectAddrs(const AAddrs: TArray<TConnectAddr>;
      const ALogicalHost: string; const ALogicalPort: Word;
      const ACallback: TConnectionCallback);
    // 비동기 연결 실패 처리: 남은 주소가 있으면 이어서 시도하고, 없으면 콜백으로 실패를 알린다.
    procedure _ConnectFailed(const APerIoData: PPerIoData);

    function _NewAccept(const AListen: IListen): Boolean;
    function _NewReadZero(const AConnection: IConnection): Boolean;

    procedure _HandleAccept(const APerIoData: PPerIoData);
    procedure _HandleAdopt(const APerIoData: PPerIoData);
    // 수락을 마친 소켓을 완료 포트에 묶고 연결로 만든다. 실패하면 소켓을 닫는다.
    procedure _BeginAccepted(const AClientSocket: TSocket);
    procedure _HandleConnect(const APerIoData: PPerIoData);
    procedure _HandleRead(const APerIoData: PPerIoData);
    procedure _HandleWrite(const APerIoData: PPerIoData; const ABytes: Cardinal);
  protected
    function CreateListen(const AOwner: TSocketBase; const AListenSocket: TSocket;
      const AFamily, ASockType, AProtocol: Integer): IListen; override;
    function CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback): IConnection; override;

    procedure StartLoop; override;
    procedure StopLoop; override;

    procedure Listen(const AHost: string; const APort: Word;
      const ACallback: TListenCallback); overload; override;

    procedure Connect(const AHost: string; const APort: Word;
      const ACallback: TConnectionCallback = nil); override;

    procedure Send(const AConnection: IConnection; const ABuf: Pointer;
      const ALen: Integer; const ACallback: TConnectionCallback = nil); override;

    function ProcessIoEvent: Boolean; override;
  public
    constructor Create(const AIoThreads: Integer); override;
    destructor Destroy; override;

    procedure Adopt(const ASocket: TSocket); override;

    /// <summary>리스너마다 미리 걸어 두는 AcceptEx 수. 0 이면 Max(IoThreads, 32).</summary>
    /// <remarks>새 연결이 몰릴 때 미리 걸린 수만큼은 커널 대기열을 거치지 않고 곧바로 수락된다.
    ///   완료마다 다시 채우므로 수십 개면 충분하고, 하나마다 소켓 핸들 하나와 수백 바이트를 쓴다.
    ///   Listen 전에 정한다 — 바꾼 값은 다음 수락 완료부터 반영된다.</remarks>
    property AcceptsPerListener: Integer read FAcceptsPerListener write FAcceptsPerListener;
    /// <summary>수락·연결한 소켓에 TCP_NODELAY 를 켠다(기본 True).</summary>
    /// <remarks>요청-응답 프로토콜에서 Nagle 과 지연 ACK 가 겹쳐 응답마다 수십~200ms 가 붙는 것을 막는다.
    ///   작은 쓰기를 많이 내는 대량 전송만 하는 앱은 False 로 끌 수 있다.</remarks>
    property TcpNoDelay: Boolean read FTcpNoDelay write FTcpNoDelay;
    /// <summary>시험용: 다음 N번의 AcceptEx 게시를 실패로 만든다.</summary>
    property TestAcceptFailures: Integer read FTestAcceptFailures write FTestAcceptFailures;

    {$REGION 'Documentation'}
    /// <summary>
    ///   프록시 경유 연결. TCP 는 ADialHost:ADialPort(프록시)로 접속하지만, 연결의
    ///   논리 타깃(SNI/인증서 호스트명/CONNECT 터널 타깃)은 AHost:APort 로 설정된다.
    ///   ADialHost 가 빈 문자열이면 일반 Connect 와 동일하게 동작한다.
    /// </summary>
    {$ENDREGION}
    procedure ConnectVia(const AHost: string; const APort: Word;
      const ADialHost: string; const ADialPort: Word;
      const ACallback: TConnectionCallback = nil);
  end;

implementation

{ TIocpSocket }

function TIocpSocket._NewIoData: PPerIoData;
begin
  GetMem(Result, SizeOf(TPerIoData));
  FillChar(Result^, SizeOf(TPerIoData), 0);
  // GetMem 은 관리형 필드를 초기화하지 않는다. 0 채움으로도 지금은 충분하지만, 짝이 되는
  // Finalize 와 맞추어 두어야 관리형 필드가 늘어도 규칙이 한 곳에서 유지된다.
  System.Initialize(Result^);

  AtomicIncrement(FPerIoDataCount);
end;

procedure TIocpSocket._FreeIoData(const P: PPerIoData);
begin
  if (P = nil) then Exit;

  // 주의: FreeMem 은 관리형 필드(Data·Callback·Host·NextAddrs …)를 정리하지 않는다. 필드마다
  //   손으로 비우면 새 필드를 추가할 때 빠뜨려 새므로 레코드째 Finalize 한다.
  System.Finalize(P^);
  FreeMem(P, SizeOf(TPerIoData));

  AtomicDecrement(FPerIoDataCount);
end;

constructor TIocpSocket.Create(const AIoThreads: Integer);
begin
  FTcpNoDelay := True;
  FStateLock := TObject.Create;
  FConnecting := TDictionary<TSocket, Boolean>.Create;
  inherited Create(AIoThreads);
end;

destructor TIocpSocket.Destroy;
begin
  inherited;
  FreeAndNil(FConnecting);
  FreeAndNil(FStateLock);
end;

function TIocpSocket._IsStopping: Boolean;
begin
  Result := (AtomicCmpExchange(FStopping, 0, 0) <> 0);
end;

function TIocpSocket._AcceptTarget: Integer;
const
  MIN_ACCEPTS = 32;
begin
  Result := FAcceptsPerListener;
  if (Result <= 0) then
  begin
    Result := GetIoThreads;
    if (Result < MIN_ACCEPTS) then
    begin
      Result := MIN_ACCEPTS;
    end;
  end;
end;

procedure TIocpSocket._FillAccepts(const AListen: IListen);
var
  LListen: TIocpListen;
  LTarget: Integer;
begin
  if (AListen = nil) or AListen.IsClosed or _IsStopping then Exit;

  LListen := AListen as TIocpListen;
  LTarget := _AcceptTarget;
  while not AListen.IsClosed do
  begin
    // 자리를 먼저 잡고 게시한다 — 여러 IO 스레드가 동시에 채워도 목표를 넘지 않는다.
    if (AtomicIncrement(LListen.FPendingAccepts) > LTarget) then
    begin
      AtomicDecrement(LListen.FPendingAccepts);
      Break;
    end;

    if not _NewAccept(AListen) then
    begin
      AtomicDecrement(LListen.FPendingAccepts);
      _ScheduleAcceptRetry;
      Break;
    end;
  end;
end;

procedure TIocpSocket._ScheduleAcceptRetry;
begin
  AtomicExchange(FAcceptRetryNeeded, 1);

  TMonitor.Enter(FStateLock);
  try
    // 주의: 한 번 만든 타이머는 StopLoop 까지 둔다. 일회성 타이머는 실행 뒤 스스로 풀려 그 주소를
    //   StopLoop 에서 Remove 하면 남의 타이머를 지울 수 있다. 할 일이 없으면 콜백이 곧바로 돌아온다.
    if (FAcceptRetryTimer = nil) and not _IsStopping then
    begin
      FAcceptRetryTimer := TTimerQueue.New(ACCEPT_RETRY_MS, _RetryAccepts, ACCEPT_RETRY_MS);
    end;
  finally
    TMonitor.Exit(FStateLock);
  end;
end;

procedure TIocpSocket._RetryAccepts;
begin
  if (AtomicExchange(FAcceptRetryNeeded, 0) = 0) then Exit;

  // 다시 모자라면 _FillAccepts 가 깃발을 다시 세운다
  for var LListen in Listens do
  begin
    _FillAccepts(LListen);
  end;
end;

procedure TIocpSocket._TrackConnect(const ASocket: TSocket);
begin
  TMonitor.Enter(FStateLock);
  try
    FConnecting.AddOrSetValue(ASocket, True);
  finally
    TMonitor.Exit(FStateLock);
  end;
end;

procedure TIocpSocket._UntrackConnect(const ASocket: TSocket);
begin
  TMonitor.Enter(FStateLock);
  try
    FConnecting.Remove(ASocket);
  finally
    TMonitor.Exit(FStateLock);
  end;
end;

procedure TIocpSocket._CancelConnects;
begin
  // 주의: 닫지 않고 취소만 한다. 취소된 ConnectEx 는 ERROR_OPERATION_ABORTED 로 완료되고, 그 처리
  //   (_ConnectFailed)가 소켓을 닫고 콜백에 실패를 알린다. 여기서 닫으면 그 처리가 한 번 더 닫아
  //   그새 재사용된 남의 핸들을 닫을 수 있다. 완료 처리는 소켓을 닫기 전에 목록에서 빼므로
  //   락 안에서 본 소켓은 아직 열려 있다.
  TMonitor.Enter(FStateLock);
  try
    for var LSocket in FConnecting.Keys do
    begin
      CancelIoEx(THandle(LSocket), nil);
    end;
  finally
    TMonitor.Exit(FStateLock);
  end;
end;

procedure TIocpSocket._HandlerFailed(const AWhere: string; const AConnection: IConnection;
  const AError: Exception);
begin
  _Log('TIocpSocket.%s: handler raised %s: %s', [AWhere, AError.ClassName, AError.Message]);
  if (AConnection <> nil) then
  begin
    AConnection.Close;
  end;
end;

function TIocpSocket._NewAccept(const AListen: IListen): Boolean;
var
  LClientSocket: TSocket;
  LPerIoData: PPerIoData;
  LBytes: Cardinal;
begin
  if (AtomicCmpExchange(FTestAcceptFailures, 0, 0) > 0)
    and (AtomicDecrement(FTestAcceptFailures) >= 0) then
  begin
    Exit(False);
  end;

  LClientSocket := WSASocket(AListen.Family, AListen.SockType, AListen.Protocol,
    nil, 0, WSA_FLAG_OVERLAPPED);
  if (LClientSocket = INVALID_SOCKET) then
  begin
    // 소켓 고갈 등 자원 부족. 슬롯은 _FillAccepts 가 느린 재시도로 다시 채운다.
    // 슬롯 손실이 보이도록 DEBUG 여부와 무관하게 기록한다.
    _LogLastOsError('TIocpSocket._NewAccept.WSASocket, %s', [AListen.DebugInfo]);
    Exit(False);
  end;

  TSocketAPI.SetNonBlock(LClientSocket, True);

  // 리스너 핸들은 AcceptEx 를 거는 동안 빌린다 — 그 사이 리스너가 닫혀도 재사용된 남의 핸들에
  // 걸지 않는다. 이미 닫혔으면 걸 곳이 없다.
  var LListenSocket: TSocket;
  if not AListen.AcquireSocket(LListenSocket) then
  begin
    TSocketAPI.CloseSocket(LClientSocket);
    Exit(False);
  end;

  LPerIoData := _NewIoData;
  LPerIoData.Action := ioAccept;
  LPerIoData.Socket := LClientSocket;
  LPerIoData.Data := AListen;

  var LError := 0;
  try
    if not AcceptEx(LListenSocket, LClientSocket, @LPerIoData.Buffer.AcceptExBuffer, 0,
      SizeOf(TAddrBuffer), SizeOf(TAddrBuffer), LBytes, POverlapped(LPerIoData)) then
    begin
      LError := WSAGetLastError;
    end;
  finally
    AListen.ReleaseSocket;
  end;

  if (LError <> 0) and (LError <> WSA_IO_PENDING) then
  begin
    // 반납이 closesocket 을 불렀을 수 있어 기록 전에 되돌려 둔다
    SetLastError(LError);
    _LogLastOsError('TIocpSocket._NewAccept.AcceptEx, %s', [AListen.DebugInfo]);
    TSocketAPI.CloseSocket(LClientSocket);
    _FreeIoData(LPerIoData);
    Exit(False);
  end;

  Result := True;
end;

function TIocpSocket._NewReadZero(const AConnection: IConnection): Boolean;
var
  LPerIoData: PPerIoData;
  LBytes, LFlags: Cardinal;
begin
  // 주의: 핸들은 게시하는 동안 빌린다 — 연결됨을 확인한 뒤 다른 스레드가 Close 하면 읽어 둔 값이
  //   그새 재사용돼 남의 소켓에서 읽기를 걸 수 있다. 이미 닫혔으면 걸지 않는다.
  var LSocket: TSocket;
  if not AConnection.AcquireSocket(LSocket) then
  begin
    Exit(False);
  end;

  LPerIoData := _NewIoData;
  LPerIoData.Buffer.DataBuf.buf := nil;
  LPerIoData.Buffer.DataBuf.len := 0;
  LPerIoData.Action := ioRead;
  LPerIoData.Socket := LSocket;
  LPerIoData.Data := AConnection;

  LFlags := 0;
  LBytes := 0;
  var LError := 0;
  try
    if (WSARecv(LSocket, @LPerIoData.Buffer.DataBuf, 1, LBytes, LFlags, PWSAOverlapped(LPerIoData), nil) < 0) then
    begin
      LError := WSAGetLastError;
    end;
  finally
    AConnection.ReleaseSocket;
  end;

  if (LError <> 0) and (LError <> WSA_IO_PENDING) then
  begin
    {$IFDEF DEBUG}
    SetLastError(LError);
    _LogLastOsError('TIocpSocket._NewReadZero.WSARecv, %s', [AConnection.DebugInfo]);
    {$ENDIF}
    _FreeIoData(LPerIoData);
    Exit(False);
  end;

  Result := True;
end;

procedure TIocpSocket._HandleAccept(const APerIoData: PPerIoData);
var
  LListen: IListen;
  LClientSocket, LListenSocket: TSocket;
begin
  if (APerIoData.Data = nil) then Exit;

  LListen := APerIoData.Data as IListen;

  // accept 슬롯 재게시(상한 초과로 거부해도 계속 수락 가능하도록 먼저)
  AtomicDecrement((LListen as TIocpListen).FPendingAccepts);
  _FillAccepts(LListen);

  LClientSocket := APerIoData.Socket;

  // 동시 연결 상한 초과 시 즉시 닫음(연결 객체/WSARecv 생성 전 → accept 폭주 OOM/핸들 고갈 방어).
  // 슬롯은 위에서 이미 재게시했으므로 연결 수가 내려가면 다시 수락된다.
  if (MaxConnections > 0) and (ConnectionsCount >= MaxConnections) then
  begin
    TSocketAPI.CloseSocket(LClientSocket);
    Exit;
  end;

  // 리스너 핸들 값을 옵션 값으로 넘긴다 — 그새 닫혀 재사용된 값이면 남의 소켓 문맥을 물려받으므로
  // 빌려서 쓰고, 리스너가 이미 닫혔으면 이 수락은 버린다.
  if not LListen.AcquireSocket(LListenSocket) then
  begin
    TSocketAPI.CloseSocket(LClientSocket);
    Exit;
  end;

  var LUpdated: Integer;
  try
    // 이 파라미터를 설정하지 않으면 getpeername 호출이 실패함
    LUpdated := TSocketAPI.SetSockOpt<TSocket>(LClientSocket, SOL_SOCKET,
      SO_UPDATE_ACCEPT_CONTEXT, LListenSocket);
  finally
    LListen.ReleaseSocket;
  end;

  if (LUpdated < 0) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket._HandleAccept.SetSockOpt');
    {$ENDIF}
    TSocketAPI.CloseSocket(LClientSocket);
    Exit;
  end;

  _BeginAccepted(LClientSocket);
end;

procedure TIocpSocket._BeginAccepted(const AClientSocket: TSocket);
var
  LConnection: IConnection;
begin
  // 주의: keepalive 는 수락이 끝난 뒤에 건다. AcceptEx 에 넘기기 전 소켓에 건 SIO_KEEPALIVE_VALS 는
  //   SO_UPDATE_ACCEPT_CONTEXT 뒤에 남지 않아(실측: 유휴 7200초·간격 1초) 끊긴 상대를 2시간 넘게 못 알아챈다.
  SetKeepAlive(AClientSocket);

  if FTcpNoDelay then
  begin
    TSocketAPI.SetTcpNoDelay(AClientSocket, True);
  end;

  if (CreateIoCompletionPort(AClientSocket, FIocpHandle, ULONG_PTR(AClientSocket), 0) = 0) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket._BeginAccepted.CreateIoCompletionPort');
    {$ENDIF}
    TSocketAPI.CloseSocket(AClientSocket);
    Exit;
  end;

  LConnection := CreateConnection(Self, AClientSocket, ctAccept);
  try
    TriggerConnecting(LConnection);
    TriggerConnected(LConnection);
  except
    on E: Exception do
    begin
      _HandlerFailed('_BeginAccepted', LConnection, E);
      Exit;
    end;
  end;

  if not _NewReadZero(LConnection) then
    LConnection.Close;
end;

procedure TIocpSocket.Adopt(const ASocket: TSocket);
var
  LPerIoData: PPerIoData;
  LPosted: Boolean;
begin
  if (ASocket = INVALID_SOCKET) then Exit;

  // 처리는 IO 스레드에 맡긴다 — 부르는 스레드를 TLS 악수나 연결 이벤트로 붙잡지 않고, 수락과 같은 길을 탄다.
  // 주의: 잠금 안에서 멈춤을 보고 올린다. StopLoop 는 깃발을 세운 뒤 같은 잠금을 지나므로, 그 뒤로는
  //   아무도 완료 포트에 올리지 않고 앞서 올린 것은 FAdopting 이 0 이 될 때까지 기다린다.
  LPosted := False;
  TMonitor.Enter(FStateLock);
  try
    if not _IsStopping and (FIocpHandle <> 0) then
    begin
      LPerIoData := _NewIoData;
      LPerIoData.Action := ioAdopt;
      LPerIoData.Socket := ASocket;
      AtomicIncrement(FAdopting);
      LPosted := PostQueuedCompletionStatus(FIocpHandle, 0, 0, POverlapped(LPerIoData));
      if not LPosted then
      begin
        AtomicDecrement(FAdopting);
        _FreeIoData(LPerIoData);
      end;
    end;
  finally
    TMonitor.Exit(FStateLock);
  end;

  if not LPosted then
  begin
    TSocketAPI.CloseSocket(ASocket);
  end;
end;

procedure TIocpSocket._HandleAdopt(const APerIoData: PPerIoData);
begin
  try
    if _IsStopping or ((MaxConnections > 0) and (ConnectionsCount >= MaxConnections)) then
    begin
      TSocketAPI.CloseSocket(APerIoData.Socket);
      Exit;
    end;

    // 읽기 루프는 넌블로킹 소켓을 전제한다 — 밖에서 만든 소켓은 어느 쪽일지 모른다.
    if (TSocketAPI.SetNonBlock(APerIoData.Socket) < 0) then
    begin
      {$IFDEF DEBUG}
      _LogLastOsError('TIocpSocket._HandleAdopt.SetNonBlock');
      {$ENDIF}
      TSocketAPI.CloseSocket(APerIoData.Socket);
      Exit;
    end;

    _BeginAccepted(APerIoData.Socket);
  finally
    AtomicDecrement(FAdopting);
  end;
end;

procedure TIocpSocket._HandleConnect(const APerIoData: PPerIoData);
var
  LClientSocket: TSocket;
  LConnection: IConnection;

  procedure _Failed1;
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket._HandleConnect');
    {$ENDIF}

    if Assigned(APerIoData.Callback) then
      APerIoData.Callback(nil, False);

    TSocketAPI.CloseSocket(LClientSocket);
  end;
begin
  LClientSocket := APerIoData.Socket;
  _UntrackConnect(LClientSocket);

  if (TSocketAPI.GetError(LClientSocket) <> 0) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket._HandleConnect.GetError');
    {$ENDIF}
    // 이 주소로는 못 붙었다 — 남은 주소가 있으면 이어서 시도한다
    _ConnectFailed(APerIoData);
    Exit;
  end;

  // 이 파라미터를 설정하지 않으면 getpeername 호출이 실패함
  if (TSocketAPI.SetSockOpt<Integer>(LClientSocket, SOL_SOCKET,
    SO_UPDATE_CONNECT_CONTEXT, 1) < 0) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket._HandleConnect.SetSockOpt');
    {$ENDIF}
    _Failed1;
    Exit;
  end;

  if FTcpNoDelay then
  begin
    TSocketAPI.SetTcpNoDelay(LClientSocket, True);
  end;

  LConnection := CreateConnection(Self, LClientSocket, ctConnect, APerIoData.Callback);
  try
    // TLS 핸드셰이크(TriggerConnected) 전에 논리 타깃 호스트/포트를 전달
    // -> SNI / 인증서 호스트명 검증 / 프록시 CONNECT 터널 타깃
    (LConnection as TConnectionBase).SetConnectHost(APerIoData.Host);
    (LConnection as TConnectionBase).SetConnectPort(APerIoData.Port);
    TriggerConnecting(LConnection);
    TriggerConnected(LConnection);
  except
    on E: Exception do
    begin
      _HandlerFailed('_HandleConnect', LConnection, E);
      Exit;
    end;
  end;

  if not _NewReadZero(LConnection) then
    LConnection.Close;
end;

procedure TIocpSocket._HandleRead(const APerIoData: PPerIoData);
var
  LConnection: IConnection;
  LRcvd, LError: Integer;
begin
  if (APerIoData.Data = nil) then
  begin
    if Assigned(APerIoData.Callback) then
      APerIoData.Callback(nil, False);
    Exit;
  end;

  LConnection := APerIoData.Data as IConnection;

  // 다 못 읽고 끝나도 아래에서 0바이트 읽기를 다시 걸면 남은 데이터로 곧 다시 완료된다
  for var LRound := 1 to MAX_READS_PER_EVENT do
  begin
    // 주의: 핸들은 recv 하는 동안만 빌린다 — 값을 읽어 둔 채 다른 스레드가 Close 하면 그새 재사용된
    //   남의 소켓에서 데이터를 가로챈다. 닫혔으면 끊김 처리는 Close 가 이미 걸었다.
    var LSocket: TSocket;
    if not LConnection.AcquireSocket(LSocket) then
    begin
      Exit;
    end;

    LError := 0;
    try
      LRcvd := TSocketAPI.Recv(LSocket, FRecvBuf[0], RCV_BUF_SIZE);
      if (LRcvd < 0) then
      begin
        LError := GetLastError;
      end;
    finally
      LConnection.ReleaseSocket;
    end;

    // 상대방이 능동적으로 연결을 끊음
    if (LRcvd = 0) then
    begin
      _Log('Recv=0(Close), %s', [LConnection.DebugInfo]);
      LConnection.Close;
      Exit;
    end;

    if (LRcvd < 0) then
    begin
      // 시스템 시그널에 의해 중단됨, 다시 recv 가능
      if (LError = WSAEINTR) then
        Continue
      // 수신 버퍼의 데이터를 모두 가져옴
      else if (LError = WSAEWOULDBLOCK) or (LError = WSAEINPROGRESS) then
        Break
      // 수신 오류
      else
      begin
        SetLastError(LError);
        _LogLastOsError('Recv<0, %s', [LConnection.DebugInfo]);
        LConnection.Close;
        Exit;
      end;
    end;

    try
      TriggerReceived(LConnection, @FRecvBuf[0], LRcvd);
    except
      on E: Exception do
      begin
        _HandlerFailed('_HandleRead', LConnection, E);
        Exit;
      end;
    end;

    // 콜백이 연결을 닫았으면 즉시 종료. 닫힌 소켓에 다음 Recv 를 걸지 않음(루프 내 재확인).
    if (LConnection.ConnectStatus = csClosed) then Exit;

    if (LRcvd < RCV_BUF_SIZE) then Break;
  end;

  // [CORE-RACE-1] TriggerReceived 콜백 안에서 사용자 코드가 연결을 닫았을 수 있음.
  // 이미 닫힌 연결에 WSARecv 를 다시 게시하면 닫히거나 재활용된 핸들에 IO 를 거는 위험이
  // 있으므로, 닫힌 상태면 재게시하지 않고 종료함.
  if (LConnection.ConnectStatus = csClosed) then Exit;

  if not _NewReadZero(LConnection) then
    LConnection.Close;
end;

procedure TIocpSocket._HandleWrite(const APerIoData: PPerIoData; const ABytes: Cardinal);
var
  LConnection: IConnection;
  LSuccess: Boolean;
begin
  LConnection := APerIoData.Data as IConnection;
  // 스트림 소켓의 WSASend 는 다 보내거나 실패한다. 덜 보냈다고 완료되면 그 뒤 바이트가 빠진 채
  // 다음 송신이 이어지므로 성공으로 알리지 않고 연결을 닫는다.
  LSuccess := (ABytes = APerIoData.Buffer.DataBuf.len);
  if not LSuccess then
  begin
    _Log('TIocpSocket._HandleWrite: sent %d of %d bytes, closing',
      [ABytes, APerIoData.Buffer.DataBuf.len]);
  end;

  try
    if Assigned(APerIoData.Callback) then
      APerIoData.Callback(LConnection, LSuccess);
  except
    on E: Exception do
    begin
      _HandlerFailed('_HandleWrite', LConnection, E);
      Exit;
    end;
  end;

  if not LSuccess and (LConnection <> nil) then
  begin
    LConnection.Close;
  end;
end;

procedure TIocpSocket.StartLoop;
var
  I: Integer;
begin
  if (FIoThreads <> nil) then Exit;

  FIocpHandle := CreateIoCompletionPort(INVALID_HANDLE_VALUE, 0, 0, 0);
  // 완료 포트 생성 실패 시 IO 스레드를 시작하지 않고 즉시 예외 발생
  if (FIocpHandle = 0) then
    raise ESocket.CreateFmt('CreateIoCompletionPort 실패 (오류 코드: %d)', [GetLastError]);

  SetLength(FIoThreads, GetIoThreads);
  for I := 0 to Length(FIoThreads) - 1 do
    FIoThreads[I] := TIoEventThread.Create(Self);

  // 완료 포트가 선 뒤에 연다 — 먼저 열면 다른 스레드의 Adopt 가 닫힌 옛 포트에 올린다.
  AtomicExchange(FStopping, 0);
end;

procedure TIocpSocket.StopLoop;

  // IO 스레드는 SHUTDOWN_FLAG 표시를 받으면 종료됨
  // 그런데 이때 아직 완료되지 않은 일부 작업이 있을 수 있으며, 그에 대응하는 PerIoData 구조체를 해제할 수 없음
  // 여기서 완료 포트의 메시지를 다시 수신하기만 하면, 이 미완료 작업들이 타임아웃되거나 실패할 때까지 기다릴 수 있어
  // 그에 대응하는 PerIoData 구조체를 해제할 수 있음
  procedure _FreeMissingPerIoDatas;
  const
    // 이만큼 아무 완료도 오지 않으면 남은 것은 돌아오지 않는다고 보고 포기한다.
    // 닫힌 연결의 IO 는 즉시 중단 완료로 돌아오므로 정상 종료는 이 한도에 닿지 않는다.
    // 진행 중 ConnectEx 도 StopLoop 가 취소하므로 곧 돌아온다. 이 한도는 그래도 돌아오지 않는 IO 를 위한 마지막 방어다.
    IDLE_TIMEOUT_MS = 3000;
  var
    LBytes: Cardinal;
    LSocket: TSocket;
    LPerIoData: PPerIoData;
    LConnection: IConnection;
    LIdleSince: UInt64;
  begin
    LIdleSince := GetTickCount64;
    while (AtomicCmpExchange(FPerIoDataCount, 0, 0) > 0) do
    begin
      LPerIoData := nil;
      GetQueuedCompletionStatus(FIocpHandle, LBytes, ULONG_PTR(LSocket), POverlapped(LPerIoData), 10);

      // 주의: IO 스레드가 먼저 끝나 남은 종료 표시가 큐에 있을 수 있다 — PerIoData 가 아니다.
      if (ULONG_PTR(LPerIoData) = SHUTDOWN_FLAG) then
      begin
        Continue;
      end;

      if (LPerIoData = nil) then
      begin
        if (GetTickCount64 - LIdleSince >= IDLE_TIMEOUT_MS) then
        begin
          // 주의: 포기한 PerIoData 는 해제하지 않고 일부러 새게 둔다. 그 IO 가 나중에 끝나면 커널이
          //   OVERLAPPED 에 결과를 쓰는데, 해제했다면 남의 메모리를 덮는다(누수 쪽이 안전하다).
          //   완료 통지는 닫힌 완료 포트로 가므로 버려지고, 콜백도 불리지 않는다.
          var LAbandoned := AtomicCmpExchange(FPerIoDataCount, 0, 0);
          _Log('TIocpSocket.StopLoop: 완료되지 않은 IO %d건을 %dms 대기 후 포기(메모리 누수로 남김)',
            [LAbandoned, IDLE_TIMEOUT_MS]);
          // 다음 StartLoop/StopLoop 가 돌아오지 않을 것을 또 기다리지 않도록 셈에서 뺀다
          AtomicDecrement(FPerIoDataCount, LAbandoned);
          Break;
        end;

        Continue;
      end;

      LIdleSince := GetTickCount64;

      try
        if (LPerIoData.Action = ioConnect) then
        begin
          _UntrackConnect(LPerIoData.Socket);
        end;

        if Assigned(LPerIoData.Callback) then
        begin
          if (LPerIoData.Data <> nil)
            and (LPerIoData.Data is TIocpConnection) then
            LConnection := LPerIoData.Data as IConnection
          else
            LConnection := nil;

          try
            LPerIoData.Callback(LConnection, False);
          except
            on E: Exception do
            begin
              _Log('TIocpSocket.StopLoop: callback raised %s: %s', [E.ClassName, E.Message]);
            end;
          end;
        end;

        // AcceptEx 의 Socket 은 리스너(Data)와 별개인 미수락 클라이언트 소켓이라 따로 닫는다
        // (리스너만 닫으면 이 핸들이 샌다). Read/Write 의 Socket 은 연결 자신의 소켓이므로
        // Data.Close 에 맡긴다 — 여기서 또 닫으면 그새 재사용된 남의 핸들을 닫을 수 있다.
        if (LPerIoData.Action = ioAccept) and (LPerIoData.Socket <> 0) then
        begin
          TSocketAPI.CloseSocket(LPerIoData.Socket);
        end;

        if (LPerIoData.Data <> nil) then
          LPerIoData.Data.Close
        else
        if (LPerIoData.Action <> ioAccept) then
          TSocketAPI.CloseSocket(LPerIoData.Socket);
      finally
        _FreeIoData(LPerIoData);
      end;
    end;
  end;

var
  I: Integer;
  LCurrentThreadID: TThreadID;
  LTimer: PTimer;
begin
  if (FIoThreads = nil) then Exit;

  // 주의: 부수 효과보다 먼저 본다. IO 스레드(IO 콜백 안에서 마지막 참조를 놓아 해제로 온 경우 포함)는
  //   아래 대기에서 자기 자신이 끝나기를 기다리게 되어 영원히 돈다. 스레드 일부를 해제한 뒤에
  //   던지면 FIoThreads 에 nil 이 남는다.
  LCurrentThreadID := GetCurrentThreadId;
  for I := 0 to Length(FIoThreads) - 1 do
  begin
    if (FIoThreads[I].ThreadID = LCurrentThreadID) then
      raise ESocket.Create('IO 스레드에서 StopLoop를 실행할 수 없습니다!');
  end;

  AtomicExchange(FStopping, 1);

  TMonitor.Enter(FStateLock);
  try
    LTimer := FAcceptRetryTimer;
    FAcceptRetryTimer := nil;
  finally
    TMonitor.Exit(FStateLock);
  end;
  // 실행 중인 재시도 콜백이 끝날 때까지 기다린다
  TTimerQueue.Remove(LTimer);

  // 진행 중인 ConnectEx 는 연결 목록에 없어 CloseAll 이 닿지 않는다 — 취소해 콜백이 실패로 끝나게 한다.
  _CancelConnects;
  CloseAll;

  // 주의: Close 는 연결 락을 기다리지 않으므로 CloseAll 은 막히지 않는다. 콜백 안에 있던 연결의
  //   끊김 처리는 그 콜백이 끝날 때 보유 스레드가 이어받아 목록에서 빠지고, 이 대기가 끝난다.
  //   주의: 남는 한계: 콜백이 TThread.Synchronize 로 메인을 기다리는데 메인이 여기서 기다리면
  //   콜백이 끝나지 않아 영원히 돈다(앱 수준 교착). 여기서 CheckSynchronize 를 돌리면 풀리지만
  //   폼 파괴 중에 밀린 Queue 항목까지 실행해 해제된 객체를 만질 수 있어 하지 않는다 —
  //   Stop 을 부르는 쪽에서 콜백의 Synchronize 를 먼저 멈추거나 Queue 를 쓸 것.
  //   주의: CloseAll 은 그 순간의 목록만 닫는다. 그 뒤에 끝난 ConnectEx·AcceptEx 나 끊김 콜백 안의
  //   Connect 가 만든 연결은 아무도 닫지 않아 수가 0 이 되지 않는다 — 기다리는 동안 다시 닫는다.
  var LSpin := 0;
  while (AtomicCmpExchange(FAdopting, 0, 0) > 0) or (ListensCount > 0) or (ConnectionsCount > 0) do
  begin
    Sleep(1);
    Inc(LSpin);
    if (LSpin mod 20 = 0) then
    begin
      _CancelConnects;
      CloseAll;
    end;
  end;

  for I := 0 to Length(FIoThreads) - 1 do
    PostQueuedCompletionStatus(FIocpHandle, 0, 0, POverlapped(SHUTDOWN_FLAG));

  for I := 0 to Length(FIoThreads) - 1 do
  begin
    FIoThreads[I].WaitFor;
    FreeAndNil(FIoThreads[I]);
  end;
  FIoThreads := nil;

  _FreeMissingPerIoDatas;
  CloseHandle(FIocpHandle);
end;

procedure TIocpSocket._DoConnect(const ADialHost: string; const ADialPort: Word;
  const ALogicalHost: string; const ALogicalPort: Word;
  const ACallback: TConnectionCallback);
var
  LHints: TRawAddrInfo;
  LAddrInfo: PRawAddrInfo;
begin
  FillChar(LHints, SizeOf(TRawAddrInfo), 0);
  LHints.ai_family := AF_UNSPEC;
  LHints.ai_socktype := SOCK_STREAM;
  LHints.ai_protocol := IPPROTO_TCP;
  LAddrInfo := TSocketAPI.GetAddrInfo(ADialHost, ADialPort, LHints);
  if (LAddrInfo = nil) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket.Connect.GetAddrInfo');
    {$ENDIF}
    if Assigned(ACallback) then
    begin
      ACallback(nil, False);
    end;

    Exit;
  end;

  var LAddrs: TArray<TConnectAddr> := nil;
  try
    var LNode := LAddrInfo;
    while (LNode <> nil) do
    begin
      var LAddr: TConnectAddr;
      LAddr.Family := LNode.ai_family;
      LAddr.SockType := LNode.ai_socktype;
      LAddr.Protocol := LNode.ai_protocol;
      SetLength(LAddr.Addr, LNode.ai_addrlen);
      Move(LNode.ai_addr^, LAddr.Addr[0], LNode.ai_addrlen);
      LAddrs := LAddrs + [LAddr];
      LNode := PRawAddrInfo(LNode.ai_next);
    end;
  finally
    TSocketAPI.FreeAddrInfo(LAddrInfo);
  end;

  // 주의: localhost 는 IPv4 를 먼저 시도한다. Windows 는 ::1 을 앞에 주는데, IPv4 에서만 듣는
  //   개발 서버가 흔하고 거부된 연결은 SYN 재시도로 약 2초 뒤에야 실패가 나서 그만큼 첫 연결이
  //   늦었다(실측 2033ms → 폴백). 일반 도메인은 OS 가 정한 순서를 그대로 따른다.
  var LHost := ADialHost.Trim.ToLower;
  if (LHost = 'localhost') or LHost.EndsWith('.localhost') then
  begin
    var LOrdered: TArray<TConnectAddr> := nil;
    for var LAddr in LAddrs do
    begin
      if (LAddr.Family = AF_INET) then
      begin
        LOrdered := LOrdered + [LAddr];
      end;
    end;

    for var LAddr in LAddrs do
    begin
      if (LAddr.Family <> AF_INET) then
      begin
        LOrdered := LOrdered + [LAddr];
      end;
    end;

    LAddrs := LOrdered;
  end;

  _ConnectAddrs(LAddrs, ALogicalHost, ALogicalPort, ACallback);
end;

procedure TIocpSocket._ConnectAddrs(const AAddrs: TArray<TConnectAddr>;
  const ALogicalHost: string; const ALogicalPort: Word;
  const ACallback: TConnectionCallback);
begin
  // 주의: 즉시 실패한 주소는 콜백 없이 다음으로 넘어간다. 실패마다 콜백을 부르고 다음 주소를
  //   계속 시도하면, 뒤 주소가 붙을 때 같은 연결에 콜백이 두 번 간다.
  for var I := 0 to High(AAddrs) do
  begin
    // 멈추는 중에는 새 연결을 시작하지 않는다(아래에서 곧바로 실패를 알린다)
    if _IsStopping then
    begin
      Break;
    end;

    var LSocket := WSASocket(AAddrs[I].Family, AAddrs[I].SockType,
      AAddrs[I].Protocol, nil, 0, WSA_FLAG_OVERLAPPED);
    if (LSocket = INVALID_SOCKET) then
    begin
      {$IFDEF DEBUG}
      _LogLastOsError('TIocpSocket.Connect.WSASocket');
      {$ENDIF}
      Continue;
    end;

    TSocketAPI.SetNonBlock(LSocket, True);
    SetKeepAlive(LSocket);

    // 주의: 루프백 대상이면 SYN 재전송을 끈다. 루프백의 RST 는 확정적인데도 Windows 는 SYN 을
    //   두 번 더 보내고서야 거부로 판정해(약 2초) 다음 주소로의 폴백이 그만큼 늦었다
    //   (localhost → ::1 거부 → 127.0.0.1, 또는 그 반대). 원격 주소에는 적용하지 않는다 —
    //   실제 망에서는 재전송이 손실 복구 수단이다. 지원하지 않는 OS 에서는 실패해도 무시한다.
    var LLoopback := False;
    if (AAddrs[I].Family = AF_INET) and (Length(AAddrs[I].Addr) >= 8) then
    begin
      LLoopback := (AAddrs[I].Addr[4] = 127);
    end
    else
    if (AAddrs[I].Family = AF_INET6) and (Length(AAddrs[I].Addr) >= 24) then
    begin
      LLoopback := (AAddrs[I].Addr[23] = 1);
      for var K := 8 to 22 do
      begin
        if (AAddrs[I].Addr[K] <> 0) then
        begin
          LLoopback := False;
          Break;
        end;
      end;
    end;

    if LLoopback then
    begin
      var LRto: TTcpInitialRtoParameters;
      LRto.Rtt := TCP_INITIAL_RTO_UNSPECIFIED_RTT;
      LRto.MaxSynRetransmissions := TCP_INITIAL_RTO_NO_SYN_RETRANSMISSIONS;
      var LRtoBytes: DWORD := 0;
      WSAIoctl(LSocket, SIO_TCP_INITIAL_RTO, @LRto, SizeOf(LRto), nil, 0, @LRtoBytes, nil, nil);
    end;

    {$IFDEF DEBUG}
    _Log('TIocpSocket.Connect.WSASocket=%d', [LSocket]);
    {$ENDIF}

    // ConnectEx 는 바인드된 소켓을 요구한다 — 같은 주소군의 임의 주소·임의 포트로 묶는다.
    var LSockAddr: TRawSockAddrIn;
    FillChar(LSockAddr, SizeOf(TRawSockAddrIn), 0);
    LSockAddr.AddrLen := Length(AAddrs[I].Addr);
    Move(AAddrs[I].Addr[0], LSockAddr.Addr, Length(AAddrs[I].Addr));
    if (AAddrs[I].Family = AF_INET6) then
    begin
      LSockAddr.Addr6.sin6_addr := in6addr_any;
      LSockAddr.Addr6.sin6_port := 0;
    end
    else
    begin
      LSockAddr.Addr.sin_addr.S_addr := INADDR_ANY;
      LSockAddr.Addr.sin_port := 0;
    end;

    if (TSocketAPI.Bind(LSocket, @LSockAddr.Addr, LSockAddr.AddrLen) < 0) then
    begin
      {$IFDEF DEBUG}
      _LogLastOsError('TIocpSocket._Connect.Bind');
      {$ENDIF}
      TSocketAPI.CloseSocket(LSocket);
      Continue;
    end;

    if (CreateIoCompletionPort(LSocket, FIocpHandle, ULONG_PTR(LSocket), 0) = 0) then
    begin
      {$IFDEF DEBUG}
      _LogLastOsError('TIocpSocket._Connect.CreateIoCompletionPort');
      {$ENDIF}
      TSocketAPI.CloseSocket(LSocket);
      Continue;
    end;

    var LPerIoData := _NewIoData;
    LPerIoData.Action := ioConnect;
    LPerIoData.Socket := LSocket;
    LPerIoData.Callback := ACallback;
    LPerIoData.Host := ALogicalHost;   // 핸드셰이크 전에 연결에 전달(SNI/검증/터널 타깃)
    LPerIoData.Port := ALogicalPort;
    LPerIoData.NextAddrs := Copy(AAddrs, I + 1, Length(AAddrs) - I - 1);
    // 게시보다 먼저 올린다 — 완료가 게시 직후 다른 IO 스레드에서 와도 목록에서 빠지는 쪽이 나중이다.
    _TrackConnect(LSocket);
    var LBytes: Cardinal := 0;
    if not ConnectEx(LSocket, @AAddrs[I].Addr[0], Length(AAddrs[I].Addr), nil, 0, LBytes,
      PWSAOverlapped(LPerIoData)) and (WSAGetLastError <> WSA_IO_PENDING) then
    begin
      {$IFDEF DEBUG}
      _LogLastOsError('TIocpSocket._Connect.ConnectEx');
      {$ENDIF}
      _UntrackConnect(LSocket);
      _FreeIoData(LPerIoData);
      TSocketAPI.CloseSocket(LSocket);
      Continue;
    end;

    // 주의: 목록에 올린 뒤 게시하기 전에 StopLoop 가 취소를 돌렸으면 이 게시는 취소되지 않았다.
    //   StopLoop 는 취소 전에 멈춤 표시를 세우므로 여기서 그것을 보고 직접 취소한다.
    //   PerIoData 는 이미 완료를 기다리므로 여기서 건드리지 않는다.
    if _IsStopping then
    begin
      _CancelConnects;
    end;

    // 결과(성공·실패)는 IOCP 완료로 온다. 실패하면 _ConnectFailed 가 NextAddrs 로 이어 간다.
    Exit;
  end;

  {$IFDEF DEBUG}
  _LogLastOsError('TIocpSocket.Connect.AllAddressesFailed');
  {$ENDIF}
  if Assigned(ACallback) then
  begin
    ACallback(nil, False);
  end;
end;

procedure TIocpSocket._ConnectFailed(const APerIoData: PPerIoData);
begin
  if (APerIoData.Socket <> 0) then
  begin
    TSocketAPI.CloseSocket(APerIoData.Socket);
  end;

  // 주의: 다음 주소로 넘어간다. 첫 주소의 비동기 실패로 끝내면 'localhost' 가 ::1 로 먼저
  //   풀리는데 서버가 IPv4 에서만 들을 때 127.0.0.1 을 시도하지 않고 "Connect failed" 가 된다.
  if (Length(APerIoData.NextAddrs) > 0) and not _IsStopping then
  begin
    _ConnectAddrs(APerIoData.NextAddrs, APerIoData.Host, APerIoData.Port, APerIoData.Callback);
    Exit;
  end;

  if Assigned(APerIoData.Callback) then
  begin
    APerIoData.Callback(nil, False);
  end;
end;

procedure TIocpSocket.Connect(const AHost: string; const APort: Word;
  const ACallback: TConnectionCallback);
begin
  _DoConnect(AHost, APort, AHost, APort, ACallback);
end;

procedure TIocpSocket.ConnectVia(const AHost: string; const APort: Word;
  const ADialHost: string; const ADialPort: Word;
  const ACallback: TConnectionCallback);
begin
  if (ADialHost = '') then
    _DoConnect(AHost, APort, AHost, APort, ACallback)
  else
    // TCP 는 프록시로, 논리 타깃은 최종 호스트로
    _DoConnect(ADialHost, ADialPort, AHost, APort, ACallback);
end;

function TIocpSocket.CreateConnection(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback): IConnection;
begin
  Result := TIocpConnection.Create(AOwner, AClientSocket, AConnectType, AConnectCb);
end;

function TIocpSocket.CreateListen(const AOwner: TSocketBase;
  const AListenSocket: TSocket; const AFamily, ASockType, AProtocol: Integer): IListen;
begin
  Result := TIocpListen.Create(AOwner, AListenSocket, AFamily, ASockType, AProtocol);
end;

procedure TIocpSocket.Listen(const AHost: string; const APort: Word;
  const ACallback: TListenCallback);
var
  LHints: TRawAddrInfo;
  P, LAddrInfo: PRawAddrInfo;
  LListenSocket: TSocket;
  LListen: IListen;
  LSucceeded: Integer;

  // 주소 하나의 실패 정리. 콜백은 부르지 않는다 — 결과는 루프가 끝난 뒤 한 번에 알린다.
  // 주의: 실패는 전부 리스너 객체를 만들기 전에 나므로 원시 소켓을 직접 닫는다
  //   (LListen 이 nil 이라 여기서 닫지 않으면 핸들이 샌다).
  procedure _AbandonAddr;
  begin
    if (LListenSocket <> INVALID_SOCKET) then
    begin
      TSocketAPI.CloseSocket(LListenSocket);
    end;

    LListenSocket := INVALID_SOCKET;
  end;

  procedure _Failed;
  begin
    if Assigned(ACallback) then
      ACallback(nil, False);
  end;

  procedure _Success;
  begin
    TriggerListened(LListen);

    if Assigned(ACallback) then
      ACallback(LListen, True);
  end;
begin
  // 콜백 계약:
  //   - 리스너가 하나라도 서면 선 리스너마다 (그 리스너, True) 를 한 번씩 부른다(이중 스택이면 두 번).
  //   - 하나도 서지 못했을 때만 (nil, False) 를 정확히 한 번 부른다.
  //   주의: 같은 Listen 호출에 True 와 False 가 섞여 가지 않는다. 일부 주소만 실패하면 로그만 남긴다
  //     — IPv6 가 선 뒤 IPv4 가 실패해 True 다음에 False 가 가면, 부르는 쪽이
  //     실패로 판정하고도 리스너 하나가 살아 있게 된다.
  LListen := nil;
  LListenSocket := INVALID_SOCKET;
  LSucceeded := 0;
  FillChar(LHints, SizeOf(TRawAddrInfo), 0);

  LHints.ai_flags := AI_PASSIVE;
  LHints.ai_family := AF_UNSPEC;
  LHints.ai_socktype := SOCK_STREAM;
  LHints.ai_protocol := IPPROTO_TCP;
  LAddrInfo := TSocketAPI.GetAddrInfo(AHost, APort, LHints);
  if (LAddrInfo = nil) then
  begin
    {$IFDEF DEBUG}
    _LogLastOsError('TIocpSocket.Listen.GetAddrInfo');
    {$ENDIF}
    _Failed;
    Exit;
  end;

  P := LAddrInfo;
  try
    while (LAddrInfo <> nil) do
    begin
      LListen := nil;
      LListenSocket := WSASocket(LAddrInfo.ai_family, LAddrInfo.ai_socktype,
        LAddrInfo.ai_protocol, nil, 0, WSA_FLAG_OVERLAPPED);
      if (LListenSocket = INVALID_SOCKET) then
      begin
        _LogLastOsError('TIocpSocket.Listen.WSASocket(%s:%d)', [AHost, APort]);
        _AbandonAddr;
        LAddrInfo := PRawAddrInfo(LAddrInfo.ai_next);
        Continue;
      end;

      TSocketAPI.SetNonBlock(LListenSocket, True);
      { 주의: Windows 의 SO_REUSEADDR 는 「이미 리스닝 중인 포트에도 묶인다」는 뜻이다 — 다른 프로세스가 같은 포트를
        가로채고, 같은 프로세스의 두 번째 서버도 오류 없이 겹친다. 리스닝 소켓은 독점으로 묶는다. }
      TSocketAPI.SetSockOpt<Integer>(LListenSocket, SOL_SOCKET, Integer(SO_EXCLUSIVEADDRUSE), 1);

      if (LAddrInfo.ai_family = AF_INET6) then
        TSocketAPI.SetSockOpt<Integer>(LListenSocket, IPPROTO_IPV6, IPV6_V6ONLY, 1);

      if (TSocketAPI.BindListener(LListenSocket, LAddrInfo.ai_addr, LAddrInfo.ai_addrlen) < 0) then
      begin
        _LogLastOsError('TIocpSocket.Listen.Bind(%s:%d, family=%d)', [AHost, APort, LAddrInfo.ai_family]);
        _AbandonAddr;
        LAddrInfo := PRawAddrInfo(LAddrInfo.ai_next);
        Continue;
      end;

      if (TSocketAPI.Listen(LListenSocket) < 0) then
      begin
        _LogLastOsError('TIocpSocket.Listen.Listen(%s:%d, family=%d)', [AHost, APort, LAddrInfo.ai_family]);
        _AbandonAddr;
        LAddrInfo := PRawAddrInfo(LAddrInfo.ai_next);
        Continue;
      end;

      // 완료 포트 등록을 리스너 객체보다 먼저 한다 — 객체를 만든 뒤 실패하면 Close 가
      // OnListenEnd 를 쏘는데, 그 리스너는 OnListened 를 한 번도 쏜 적이 없다.
      if (CreateIoCompletionPort(LListenSocket, FIocpHandle, ULONG_PTR(LListenSocket), 0) = 0) then
      begin
        _LogLastOsError('TIocpSocket.Listen.CreateIoCompletionPort(%s:%d)', [AHost, APort]);
        _AbandonAddr;
        LAddrInfo := PRawAddrInfo(LAddrInfo.ai_next);
        Continue;
      end;

      LListen := CreateListen(Self, LListenSocket, LAddrInfo.ai_family,
        LAddrInfo.ai_socktype, LAddrInfo.ai_protocol);

      _FillAccepts(LListen);

      _Success;
      Inc(LSucceeded);

      // 포트로 0이 전달되면, 모든 주소가 처음 할당받은 포트를 통일하여 사용하도록 함
      // 주의: LocalPort 는 호스트 바이트 순서(getnameinfo 결과)이고 sin_port 는 네트워크 순서다.
      //   htons 없이 넣으면 IPv4 쪽이 바이트가 뒤집힌 엉뚱한 포트에 선다.
      //   sin6_port 도 같은 오프셋이라 다음 주소가 IPv6 여도 이 대입이 맞다.
      if (APort = 0) and (LAddrInfo.ai_next <> nil) then
        LAddrInfo.ai_next.ai_addr.sin_port := htons(LListen.LocalPort);

      LAddrInfo := PRawAddrInfo(LAddrInfo.ai_next);
    end;
  finally
    TSocketAPI.FreeAddrInfo(P);
  end;

  if (LSucceeded = 0) then
  begin
    _Failed;
  end;
end;

procedure TIocpSocket.Send(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer; const ACallback: TConnectionCallback);
var
  LPerIoData: PPerIoData;
  LBytes, LFlags: Cardinal;
begin
  // [CORE-RACE-2] 이미 닫힌(또는 재활용 직전인) 연결에 WSASend 를 게시하면 닫히거나
  // 재활용된 핸들에 IO 를 거는 위험이 있음. 닫힌 상태면 소켓을 건드리지 않고
  // 실패 콜백만 호출한 뒤 즉시 종료함.
  if (AConnection.ConnectStatus = csClosed) then
  begin
    if Assigned(ACallback) then
      ACallback(AConnection, False);
    Exit;
  end;

  // 길이 새너티: 음수/0 ALen 이 ULONG(WSABUF.len) 으로 변환되면 거대한 값이 되어
  // WSASend 가 잠그는 비페이지드 메모리가 폭증하거나 버퍼 밖을 읽음. 방어적으로 거부.
  if (ALen <= 0) or (ABuf = nil) then
  begin
    if Assigned(ACallback) then
      ACallback(AConnection, False);
    Exit;
  end;

  // 주의: 위의 상태 확인만으로는 부족하다 — 확인과 WSASend 사이에 다른 스레드가 Close 하면 OS 가 같은
  //   핸들 값을 새 연결에 내주고, 이 송신이 남의 연결로 나간다. 핸들은 게시하는 동안 빌린다.
  var LSocket: TSocket;
  if not AConnection.AcquireSocket(LSocket) then
  begin
    if Assigned(ACallback) then
      ACallback(AConnection, False);
    Exit;
  end;

  LPerIoData := _NewIoData;
  LPerIoData.Buffer.DataBuf.buf := ABuf;
  LPerIoData.Buffer.DataBuf.len := ALen;
  LPerIoData.Action := ioWrite;
  LPerIoData.Socket := LSocket;
  LPerIoData.Data := AConnection;
  LPerIoData.Callback := ACallback;

  LFlags := 0;
  LBytes := 0;
  // WSASend 는 부분 전송이 발생하지 않으며, 전부 실패하거나 전부 성공함
  // 따라서 kqueue 나 epoll 에서 send 를 호출한 후 실제로 얼마나 전송되었는지 확인할 필요가 없음
  // 유일하게 주의할 점은: WSASend 가 전송 대기 데이터를 비페이지드 메모리에 잠근다는 것이며, 비페이지드 메모리 자원은
  // 매우 부족하므로 WSASend 를 무절제하게 호출하지 말고, 한 묶음의 데이터 전송이 끝나면 콜백을 통해
  // 다음 묶음을 이어서 전송하는 것이 좋음
  var LError := 0;
  try
    if (WSASend(LSocket, @LPerIoData.Buffer.DataBuf, 1, LBytes, LFlags, PWSAOverlapped(LPerIoData), nil) < 0) then
    begin
      LError := WSAGetLastError;
    end;
  finally
    AConnection.ReleaseSocket;
  end;

  if (LError <> 0) and (LError <> WSA_IO_PENDING) then
  begin
    {$IFDEF DEBUG}
    SetLastError(LError);
    _LogLastOsError('WSASend, %s', [AConnection.DebugInfo]);
    {$ENDIF}

    // 오류는 대부분 WSAENOBUFS, 즉 게시된 WSASend 가 너무 많아 전송을 따라가지 못해
    // 비페이지드 메모리 자원이 전부 잠기는 경우임. 이를 피하려면 상위 계층의 전송 로직에서
    // Send 를 무절제하게 호출하여 대량의 데이터를 전송하지 않도록 보장해야 하며, 하나를 다 전송한 후
    // 다음을 이어가는 것이 좋음. 이 함수는 전송 결과 콜백 함수를 제공하며, 콜백 함수가 전송 성공을 보고한
    // 후에 다음 데이터 블록 전송을 이어갈 수 있음
    _FreeIoData(LPerIoData);

    if Assigned(ACallback) then
      ACallback(AConnection, False);

    if Assigned(AConnection) then
      AConnection.Close;
  end;
end;

function TIocpSocket.ProcessIoEvent: Boolean;
var
  LBytes: Cardinal;
  LSocket: TSocket;
  LPerIoData: PPerIoData;
  LConnection: IConnection;
  LErrNo: Cardinal;
begin
  if not GetQueuedCompletionStatus(FIocpHandle, LBytes, ULONG_PTR(LSocket), POverlapped(LPerIoData), INFINITE) then
  begin
    // 주의: GQCS 직후에 받아 둔다 — 아래에서 CloseSocket 등을 부르면 GetLastError 가 덮어쓰인다.
    LErrNo := GetLastError;
    {$IFDEF DEBUG}
    // 완료 포트가 닫힐 때 ERROR_INVALID_HANDLE 와 ERROR_ABANDONED_WAIT_0 가 트리거될 수 있음
    if (LErrNo <> ERROR_INVALID_HANDLE)
      and (LErrNo <> ERROR_ABANDONED_WAIT_0)
    then
      _LogLastOsError('TIocpSocket.ProcessIoEvent.GetQueuedCompletionStatus');
    {$ENDIF}

    // 오류가 발생했고 완료 데이터도 모두 비어 있음,
    // 이 경우 재시도해도 계속 오류가 날 것이므로 즉시 IO 스레드를 종료하는 것이 좋음
    if (LPerIoData = nil) then Exit(False);

    try
      // WSA_OPERATION_ABORTED, 995, 스레드 종료 또는 애플리케이션 요청으로 I/O 작업이 중단됨.
      // WSAENOTSOCK, 10038, 소켓이 아닌 대상에서 작업을 시도함.
      // WSAESHUTDOWN, 10058, 소켓이 이미 닫힘
      // ERROR_NETNAME_DELETED, 64, 지정된 네트워크 이름을 더 이상 사용할 수 없음
      // ERROR_CONNECTION_REFUSED, 1225, 원격 컴퓨터가 네트워크 연결을 거부함.
      if (LPerIoData.Data <> nil) then
      begin
        // AcceptEx 는 성공했으나 Socket 핸들이 고갈됨, AcceptEx 를 다시 게시
        if (LPerIoData.Action = ioAccept) then
        begin
          // 정상적으로는 여기까지 실행되면 Socket 할당이 실패했음을 의미함
          // 그러나 만일을 대비하여 여기서 한 번 더 판단하고 유효하지 않은 Socket 핸들을 해제함
          if (LPerIoData.Socket <> 0) then
            TSocketAPI.CloseSocket(LPerIoData.Socket);

          AtomicDecrement((LPerIoData.Data as TIocpListen).FPendingAccepts);
          // 리스닝을 닫은 후 이 오류가 트리거됨, 이 경우 게시를 계속하면 안 됨
          if (LErrNo <> WSA_OPERATION_ABORTED) then
            _FillAccepts(LPerIoData.Data as IListen);
        end else
        begin
          {$IFDEF DEBUG}
          _LogLastOsError(
            Format('TIocpSocket.ProcessIoEvent.GetQueuedCompletionStatus.DataNotNil(socket=%d, action=%d)',
              [LPerIoData.Socket, Ord(LPerIoData.Action)])
          );
          {$ENDIF}
          try
            if Assigned(LPerIoData.Callback) then
            begin
              if (LPerIoData.Data is TIocpConnection) then
                LConnection := LPerIoData.Data as IConnection
              else
                LConnection := nil;

              LPerIoData.Callback(LConnection, False);
            end;
          finally
            LPerIoData.Data.Close;
          end;
        end;
      end else
      begin
        {$IFDEF DEBUG}
        _LogLastOsError(
          Format('TIocpSocket.ProcessIoEvent.GetQueuedCompletionStatus.DataIsNil(socket=%d, action=%d)',
            [LPerIoData.Socket, Ord(LPerIoData.Action)])
        );
        {$ENDIF}
        // ConnectEx 의 비동기 실패(연결 거부 등)는 여기로 온다 — 남은 주소로 이어서 시도한다
        if (LPerIoData.Action = ioConnect) then
        begin
          _UntrackConnect(LPerIoData.Socket);
          _ConnectFailed(LPerIoData);
        end
        else
        begin
          if Assigned(LPerIoData.Callback) then
            LPerIoData.Callback(nil, False);

          if (LPerIoData.Socket <> 0) then
            TSocketAPI.CloseSocket(LPerIoData.Socket);
        end;
      end;
    finally
      _FreeIoData(LPerIoData);
    end;

    // 오류가 발생했으나 완료 데이터가 비어 있지 않음, 재시도 필요
    Exit(True);
  end;

  // StopLoop 가 능동적으로 호출됨
  if (LBytes = 0) and (ULONG_PTR(LPerIoData) = SHUTDOWN_FLAG) then Exit(False);

  // 알 수 없는 이유로 완료 데이터를 가져오지 못했으나 반환된 오류 코드는 정상인 경우
  // 이 경우 재시도해야 함(True 반환 후 IO 스레드가 ProcessIoEvent 를 다시 호출함)
  if (LPerIoData = nil) then Exit(True);

  try
    case LPerIoData.Action of
      ioAccept  : _HandleAccept(LPerIoData);
      ioConnect : _HandleConnect(LPerIoData);
      ioRead    : _HandleRead(LPerIoData);
      ioWrite   : _HandleWrite(LPerIoData, LBytes);
      ioAdopt   : _HandleAdopt(LPerIoData);
    end;
  finally
    _FreeIoData(LPerIoData);
  end;

  Result := True;
end;

end.
