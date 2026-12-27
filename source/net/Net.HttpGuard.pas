{******************************************************************************}
{                                                                              }
{       HTTP/소켓 서버 운영 보호기 — per-IP 연결 제한, graceful shutdown        }
{                                                                              }
{******************************************************************************}
unit Net.HttpGuard;

(*
  운영 환경에서 흔히 필요한 보호 장치를 묶은 보조 클래스.

  THttpGuard:
    - per-IP 동시 연결 제한 (slowloris/DoS 1차 방어)
    - 임계를 넘은 연결은 소켓을 받자마자 닫는다(THttpServer.OnAdmit) — TLS 핸드셰이크도 하지 않는다
    - 연결의 시작과 끝(OnConnectionOpened/OnConnectionClosed)으로 센다

  사용:
    var Guard := THttpGuard.Create;
    Guard.MaxConnectionsPerIp := 50;
    Guard.AttachTo(MyServer);      // 시작하기 전에
    ...
    MyServer.Start(...);
    ...
    MyServer.Free;
    Guard.Free;                    // 서버보다 오래 산다

  주의: AttachTo 는 기존 이벤트를 chain(보관 + 다음 호출).
  여러 Guard 를 동시에 attach 해도 안전.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.SyncObjs,
  System.Generics.Collections,

  Net.Types,
  Net.Links,
  Net.Http.Server;
{$ENDREGION}

type
  /// <summary>per-IP 연결 카운터 + 임계 초과 시 자동 차단.</summary>
  THttpGuard = class
  strict private
    type
      /// <summary>한 주소의 연결들.</summary>
      TPeerLinks = record
        /// <summary>맺어진 연결.</summary>
        Open: Integer;
        /// <summary>받아들였으나 아직 맺어지지 않은(TLS 핸드셰이크 중인) 연결이 온 때들. 오래된 것이 앞.</summary>
        Waiting: TArray<Int64>;
      end;
    var
      FLock: TCriticalSection;
      FPeers: TDictionary<string, TPeerLinks>;
      FMaxPerIp: Integer;
      FAttached: Boolean;
      /// <summary>받아들인 연결이 이보다 오래 맺어지지 않으면 없는 것으로 친다.</summary>
      FWaitLimitMs: Int64;
      FPrevAdmit: TLinkAdmitEvent;
      FPrevOpened: THttpPeerEvent;
      FPrevClosed: THttpPeerEndEvent;
      FPrevHandshakeFailed: TLinkEndEvent;
      FBlocked: Int64;             // 누적 차단 수
      FShuttingDown: Integer;      // 0/1 — Graceful shutdown 모드 플래그
    function  Admit(const APeer: TNetAddress): Boolean;
    procedure DropWaiting(var ALinks: TPeerLinks);
    procedure Settle(const AIp: string; const ALinks: TPeerLinks);
  public
    constructor Create;
    destructor  Destroy; override;

    /// <summary>서버에 부착(기존 이벤트 핸들러는 chain). 서버를 시작하기 전에 부른다.</summary>
    procedure AttachTo(const AServer: THttpServer);
    /// <summary>부착 해제(기존 핸들러 복원). 멈춘 서버에서만 부른다.</summary>
    procedure Detach(const AServer: THttpServer);

    /// <summary>현재 IP의 동시 연결 수.</summary>
    function  CountForIp(const AIp: string): Integer;
    /// <summary>총 IP 종류 수(현재 연결된 고유 IP).</summary>
    function  IpCount: Integer;
    /// <summary>누적 차단 수.</summary>
    function  BlockedCount: Int64;

    /// <summary>IP당 동시 연결 상한. 0 또는 음수면 무제한.</summary>
    property MaxConnectionsPerIp: Integer read FMaxPerIp write FMaxPerIp;

    /// <summary>
    ///   Graceful shutdown 모드 진입. 이후 신규 연결은 받자마자 닫혀
    ///   서버가 새 트래픽을 받지 않게 된다. 활성 연결은 자연 종료를 기다린다.
    ///   GracefulShutdown 헬퍼와 함께 사용.
    /// </summary>
    procedure BeginShutdown;
    /// <summary>Graceful shutdown 모드 해제(취소 시).</summary>
    procedure CancelShutdown;
    /// <summary>Shutdown 모드 여부.</summary>
    function  ShuttingDown: Boolean;
  end;

/// <summary>
///   Graceful shutdown 헬퍼.
///   1) Guard.BeginShutdown 로 신규 연결 차단
///   2) 연결이 하나도 없을 때까지 기다린다(deadline 까지). 쉬는 연결은 닫고, 답할 것이 있는 연결은 답한 뒤 닫는다
///   3) AThenStop=True 면 서버를 멈춘다(deadline 을 넘긴 연결은 끊는다)
///   반환: True=정상 drain, False=timeout(잔여 연결 강제 stop)
/// </summary>
function GracefulShutdown(const AServer: THttpServer; const AGuard: THttpGuard;
  const ATimeoutMs: Integer = 30000; const AThenStop: Boolean = True): Boolean;

implementation

{ THttpGuard }

constructor THttpGuard.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FPeers := TDictionary<string, TPeerLinks>.Create;
  FMaxPerIp := 100;   // 합리적 기본값
end;

destructor THttpGuard.Destroy;
begin
  FreeAndNil(FPeers);
  FreeAndNil(FLock);
  inherited;
end;

procedure THttpGuard.AttachTo(const AServer: THttpServer);
begin
  if (AServer = nil) then
    raise Exception.Create('THttpGuard.AttachTo: server is nil');
  if AServer.Listening then
    raise Exception.Create('THttpGuard: attach before the server starts');
  if FAttached then
    raise Exception.Create('THttpGuard already attached');

  FPrevAdmit := AServer.OnAdmit;
  FPrevOpened := AServer.OnConnectionOpened;
  FPrevClosed := AServer.OnConnectionClosed;
  FPrevHandshakeFailed := AServer.OnHandshakeFailed;
  FWaitLimitMs := (if AServer.Options.HandshakeMs > 0 then AServer.Options.HandshakeMs else 60000) + 1000;

  AServer.OnAdmit :=
    function(const APeer: TNetAddress): Boolean
    begin
      Result := (not Assigned(FPrevAdmit) or FPrevAdmit(APeer)) and Admit(APeer);
    end;

  AServer.OnConnectionOpened :=
    procedure(AConnectionId: Int64; const APeer: TNetAddress)
    begin
      var LIp := APeer.HostText;
      FLock.Enter;
      try
        var LLinks: TPeerLinks;
        if not FPeers.TryGetValue(LIp, LLinks) then
          LLinks := Default(TPeerLinks);
        Delete(LLinks.Waiting, 0, 1);
        Inc(LLinks.Open);
        Settle(LIp, LLinks);
      finally
        FLock.Leave;
      end;
      if Assigned(FPrevOpened) then
        FPrevOpened(AConnectionId, APeer);
    end;

  { 열린 연결마다 정확히 한 번 온다: 센 것만 내린다 }
  AServer.OnConnectionClosed :=
    procedure(AConnectionId: Int64; const APeer: TNetAddress; const AError: TNetError)
    begin
      var LIp := APeer.HostText;
      FLock.Enter;
      try
        var LLinks: TPeerLinks;
        if FPeers.TryGetValue(LIp, LLinks) then
        begin
          LLinks.Open := Max(LLinks.Open - 1, 0);
          Settle(LIp, LLinks);
        end;
      finally
        FLock.Leave;
      end;
      if Assigned(FPrevClosed) then
        FPrevClosed(AConnectionId, APeer, AError);
    end;

  AServer.OnHandshakeFailed :=
    procedure(ALink: TNetLink; const AError: TNetError)
    begin
      var LIp := ALink.Peer.HostText;
      FLock.Enter;
      try
        var LLinks: TPeerLinks;
        if FPeers.TryGetValue(LIp, LLinks) then
        begin
          Delete(LLinks.Waiting, 0, 1);
          Settle(LIp, LLinks);
        end;
      finally
        FLock.Leave;
      end;
      if Assigned(FPrevHandshakeFailed) then
        FPrevHandshakeFailed(ALink, AError);
    end;
  FAttached := True;
end;

procedure THttpGuard.Detach(const AServer: THttpServer);
begin
  if not FAttached then Exit;
  if (AServer <> nil) then
  begin
    if AServer.Listening then
      raise Exception.Create('THttpGuard: detach after the server has stopped');
    AServer.OnAdmit := FPrevAdmit;
    AServer.OnConnectionOpened := FPrevOpened;
    AServer.OnConnectionClosed := FPrevClosed;
    AServer.OnHandshakeFailed := FPrevHandshakeFailed;
  end;
  FAttached := False;
end;

{ 받아들인 뒤 아무 소식 없이 사라지는 연결도 있다(서버의 MaxConnections 를 넘어 닫힌 것). 그것이 자리를 영영 차지하지 않게
  시한이 지난 것을 버린다. }
procedure THttpGuard.DropWaiting(var ALinks: TPeerLinks);
begin
  var LNow := Int64(TThread.GetTickCount64);
  var LGone := 0;
  while (LGone < Length(ALinks.Waiting)) and (LNow - ALinks.Waiting[LGone] > FWaitLimitMs) do
    Inc(LGone);
  if LGone > 0 then
    Delete(ALinks.Waiting, 0, LGone);
end;

procedure THttpGuard.Settle(const AIp: string; const ALinks: TPeerLinks);
begin
  if (ALinks.Open = 0) and (Length(ALinks.Waiting) = 0) then
    FPeers.Remove(AIp)
  else
    FPeers.AddOrSetValue(AIp, ALinks);
end;

function THttpGuard.Admit(const APeer: TNetAddress): Boolean;
begin
  var LIp := APeer.HostText;
  FLock.Enter;
  try
    // Graceful shutdown 중이면 신규 연결 즉시 차단(통계: 차단 카운트에 합산).
    if ShuttingDown then
    begin
      Inc(FBlocked);
      Exit(False);
    end;

    var LLinks: TPeerLinks;
    if not FPeers.TryGetValue(LIp, LLinks) then
      LLinks := Default(TPeerLinks);
    DropWaiting(LLinks);
    Result := (FMaxPerIp <= 0) or (LLinks.Open + Length(LLinks.Waiting) < FMaxPerIp);
    if Result then
      LLinks.Waiting := LLinks.Waiting + [Int64(TThread.GetTickCount64)]
    else
      Inc(FBlocked);
    Settle(LIp, LLinks);
  finally
    FLock.Leave;
  end;
end;

procedure THttpGuard.BeginShutdown;
begin
  AtomicExchange(FShuttingDown, 1);
end;

procedure THttpGuard.CancelShutdown;
begin
  AtomicExchange(FShuttingDown, 0);
end;

function THttpGuard.ShuttingDown: Boolean;
begin
  Result := AtomicCmpExchange(FShuttingDown, 0, 0) <> 0;
end;

function THttpGuard.CountForIp(const AIp: string): Integer;
var
  LLinks: TPeerLinks;
begin
  FLock.Enter;
  try
    Result := if FPeers.TryGetValue(AIp, LLinks) then LLinks.Open else 0;
  finally
    FLock.Leave;
  end;
end;

function THttpGuard.IpCount: Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    for var LLinks in FPeers.Values do
      if LLinks.Open > 0 then
        Inc(Result);
  finally
    FLock.Leave;
  end;
end;

function THttpGuard.BlockedCount: Int64;
begin
  FLock.Enter;
  try
    Result := FBlocked;
  finally
    FLock.Leave;
  end;
end;

function GracefulShutdown(const AServer: THttpServer; const AGuard: THttpGuard;
  const ATimeoutMs: Integer; const AThenStop: Boolean): Boolean;
begin
  if (AServer = nil) or (AGuard = nil) then
    raise Exception.Create('GracefulShutdown: server/guard nil');

  AGuard.BeginShutdown;
  if AThenStop then
    Exit(AServer.Stop(ATimeoutMs));

  var LDeadline := Int64(TThread.GetTickCount64) + ATimeoutMs;
  while (AServer.ConnectionCount > 0) and (Int64(TThread.GetTickCount64) < LDeadline) do
  begin
    AServer.CloseIdle;
    Sleep(50);
  end;
  Result := AServer.ConnectionCount = 0;
end;

end.
