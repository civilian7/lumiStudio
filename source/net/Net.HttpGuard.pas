{******************************************************************************}
{                                                                              }
{       HTTP/socket server operation guard: per-IP connection limit, graceful shutdown        }
{                                                                              }
{******************************************************************************}
unit Net.HttpGuard;

(*
  Helper classes bundling protections commonly needed in production.

  THttpGuard:
    - Limits concurrent connections per IP (first defense against slowloris/DoS)
    - Connections over the threshold are closed as soon as the socket is accepted (THttpServer.OnAdmit); no TLS
      handshake either
    - Counted by the start and end of connections (OnConnectionOpened/OnConnectionClosed)

  Usage:
    var Guard := THttpGuard.Create;
    Guard.MaxConnectionsPerIp := 50;
    Guard.AttachTo(MyServer);      // before starting
    ...
    MyServer.Start(...);
    ...
    MyServer.Free;
    Guard.Free;                    // outlives the server

  Warning: AttachTo chains existing events (keeps them and calls them next).
  Attaching several Guards at once is safe too.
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
  /// <summary>Per-IP connection counter + automatic blocking over the threshold.</summary>
  THttpGuard = class
  strict private
    type
      /// <summary>Connections of one address.</summary>
      TPeerLinks = record
        /// <summary>Established connections.</summary>
        Open: Integer;
        /// <summary>Arrival times of connections accepted but not yet established (in TLS handshake). Oldest first.</summary>
        Waiting: TArray<Int64>;
      end;
    var
      FLock: TCriticalSection;
      FPeers: TDictionary<string, TPeerLinks>;
      FMaxPerIp: Integer;
      FAttached: Boolean;
      /// <summary>An accepted connection not established for longer than this is treated as nonexistent.</summary>
      FWaitLimitMs: Int64;
      FPrevAdmit: TLinkAdmitEvent;
      FPrevOpened: THttpPeerEvent;
      FPrevClosed: THttpPeerEndEvent;
      FPrevHandshakeFailed: TLinkEndEvent;
      FBlocked: Int64;             // Cumulative number blocked
      FShuttingDown: Integer;      // 0/1: graceful shutdown mode flag
    function  Admit(const APeer: TNetAddress): Boolean;
    procedure DropWaiting(var ALinks: TPeerLinks);
    procedure Settle(const AIp: string; const ALinks: TPeerLinks);
  public
    constructor Create;
    destructor  Destroy; override;

    /// <summary>Attaches to a server (existing event handlers are chained). Call before starting the server.</summary>
    procedure AttachTo(const AServer: THttpServer);
    /// <summary>Detaches (restores the existing handlers). Call only on a stopped server.</summary>
    procedure Detach(const AServer: THttpServer);

    /// <summary>Current number of concurrent connections of an IP.</summary>
    function  CountForIp(const AIp: string): Integer;
    /// <summary>Total number of distinct IPs (unique IPs connected now).</summary>
    function  IpCount: Integer;
    /// <summary>Cumulative number blocked.</summary>
    function  BlockedCount: Int64;

    /// <summary>Limit of concurrent connections per IP. Unlimited if 0 or negative.</summary>
    property MaxConnectionsPerIp: Integer read FMaxPerIp write FMaxPerIp;

    /// <summary>
    ///   Enters graceful shutdown mode. New connections from then on are closed as soon as they are accepted, so the
    ///   server takes no new traffic. Active connections are left to end naturally. Use with the GracefulShutdown
    ///   helper.
    /// </summary>
    procedure BeginShutdown;
    /// <summary>Leaves graceful shutdown mode (on cancel).</summary>
    procedure CancelShutdown;
    /// <summary>Whether in shutdown mode.</summary>
    function  ShuttingDown: Boolean;
  end;

/// <summary>
///   Graceful shutdown helper.
///   1) Blocks new connections with Guard.BeginShutdown
///   2) Waits until there are no connections (up to the deadline). Idle connections are closed, and connections with
///   something to answer are closed after answering
///   3) If AThenStop=True, stops the server (connections past the deadline are cut off)
///   Returns: True=drained normally, False=timeout (remaining connections force-stopped)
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
