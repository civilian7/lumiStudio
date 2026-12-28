unit Net.Listener;

{ Accepting connections. A listener owns the group its connections belong to; the handlers are set there. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Deadlines,
  Net.Threads,
  Net.Pool,
  Net.Links,
  {$I Net.Backend.inc};
{$ENDREGION}

type
  /// <summary>한 주소에서 듣는 자리. TTcpListener 가 만들고 없앤다.</summary>
  TListenPoint = class
  strict private
    type
      TPointTarget = record
        Target: TPoolTarget;
        Point: TListenPoint;
      end;
    var
      FTarget: TPointTarget;
      FGroup: TLinkGroup;
      FLock: TCriticalSection;
      FListener: TBackendListener;
      FRetry: TDeadlineNode;
      FClosed: Boolean;
      FReleased: Boolean;
    class procedure PointEvent(AOwner: Pointer; const AEvent: TBackendEvent); static;
    procedure Accepted(const AEvent: TBackendEvent);
    procedure Retry;
    procedure Refill;
    function TakeEnd: Boolean;
  public
    constructor Create(AGroup: TLinkGroup);
    destructor Destroy; override;
    /// <summary>0 이면 듣고 있다. 아니면 OS 의 번호이고, 이 객체는 그냥 없애면 된다.</summary>
    function Open(var AAddress: TNetAddress; ADepth: Integer): Integer;
    /// <summary>듣기를 끝낸다. 기다리지 않는다.</summary>
    procedure Close;
  end;

  TListenAddresses = TArray<TNetAddress>;

  /// <summary>TCP 서버의 바탕. 처리기와 한도는 Links 에 건다. 만든 쪽이 Free 한다.</summary>
  TTcpListener = class
  strict private
    FOwnPool: TNetPool;
    FLinks: TLinkGroup;
    FPoints: TObjectList<TListenPoint>;
    FLock: TCriticalSection;
    FPort: Word;
    FListening: Boolean;
    FAddresses: TArray<TNetAddress>;
    FFailures: TArray<TNetError>;
    procedure OpenOne(AAddress: TNetAddress);
    procedure ClosePoints;
  public
    /// <param name="AThreads">0 이면 프로세스가 나눠 쓰는 스레드 묶음, 아니면 제 묶음의 스레드 수.</param>
    constructor Create(AThreads: Integer = 0);
    procedure BeforeDestruction; override;
    /// <summary>모두 끊고, 도는 통지가 끝난 뒤에 돌아온다. 자기 통지 안에서 부르면 예외.</summary>
    destructor Destroy; override;
    /// <summary>듣기 시작한다. 빈 주소는 IPv4 와 IPv6 전체, 'localhost' 는 두 주소군의
    /// 루프백이고 둘 다 같은 포트다. 환경 변수 LUMI_LOCAL_ONLY 가 1 이면
    /// 전체 주소 대신 루프백에서 듣는다(Addresses 에 보인다). 하나도 못 들으면 까닭을 돌려준다. 한 주소군만
    /// 듣게 되었으면 성공이고, 안 된 쪽의 까닭은 Failures 에 있다.</summary>
    function Start(const AHost: string; APort: Word): TNetError;
    /// <summary>듣기만 끝낸다. 있는 연결은 그대로다.</summary>
    procedure StopListening;
    /// <summary>듣기를 끝내고 연결을 모두 끊는다. 기다리지 않는다.</summary>
    procedure Stop;
    property Links: TLinkGroup read FLinks;
    property Port: Word read FPort;
    property Listening: Boolean read FListening;
    /// <summary>마지막 Start 에서 듣게 된 주소들.</summary>
    property Addresses: TArray<TNetAddress> read FAddresses;
    /// <summary>마지막 Start 에서 듣지 못한 주소마다 하나. 글에 주소가 있다.</summary>
    property Failures: TArray<TNetError> read FFailures;
  end;

/// <summary>Start 가 들을 주소들. 숫자 주소도 '' 도 'localhost' 도 아니면 비어 있다. 듣지 않는다.
/// ALocalOnly 면 전체 주소(0.0.0.0, ::)를 그 주소군의 루프백으로 바꾼다. 다른 주소는 그대로다.</summary>
function AddressesToListen(const AHost: string; APort: Word; ALocalOnly: Boolean): TListenAddresses;

implementation

const
  { accepts kept ready for each address }
  AcceptDepth = 32;
  RetryMs = 500;
  { with none ready the peers connect all the same (the system queues them) and then hear nothing, so be quick }
  UrgentRetryMs = 50;
  { how often to look for a port that is free in both families }
  PortTries = 10;

{ TListenPoint }

constructor TListenPoint.Create(AGroup: TLinkGroup);
begin
  inherited Create;
  FGroup := AGroup;
  FLock := TCriticalSection.Create;
  FTarget.Target.OnEvent := PointEvent;
  FTarget.Point := Self;
  FRetry.Owner := @FTarget;
end;

destructor TListenPoint.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TListenPoint.Open(var AAddress: TNetAddress; ADepth: Integer): Integer;
begin
  { under the lock from the start: the first connection may come in before this returns }
  FLock.Enter;
  try
    Result := ListenerOpen(FListener, AAddress, @FTarget, FGroup.Pool.Queue, ADepth);
    if Result <> 0 then
      Exit;
    FGroup.Hold;
    Refill;
  finally
    FLock.Leave;
  end;
end;

{ under the lock }
procedure TListenPoint.Refill;
begin
  { short of sockets or memory: the listener lives on and tries again. A retry on its way holds the group, since it
    will call this object }
  if (ListenerRefill(FListener) > 0) and (FRetry.Linker = nil) then
  begin
    var DelayMs := RetryMs;
    if not ListenerArmed(FListener) then
      DelayMs := UrgentRetryMs;
    FGroup.Hold;
    FGroup.Pool.Wheel.Schedule(@FRetry, TDeadlineWheel.Now + DelayMs, 0);
  end;
end;

{ under the lock: True once, when nothing of the system's points here any more }
function TListenPoint.TakeEnd: Boolean;
begin
  Result := FClosed and not FReleased and ListenerIdle(FListener);
  if Result then
    FReleased := True;
end;

class procedure TListenPoint.PointEvent(AOwner: Pointer; const AEvent: TBackendEvent);
type
  PPointTarget = ^TPointTarget;
begin
  var Point := PPointTarget(AOwner)^.Point;
  if AEvent.Kind = bkAccepted then
    Point.Accepted(AEvent)
  else if AEvent.Kind = bkDeadline then
    Point.Retry;
end;

procedure TListenPoint.Accepted(const AEvent: TBackendEvent);
var
  Socket: TBackendSocket;
begin
  { after Release this object may be gone }
  var Group := FGroup;
  FLock.Enter;
  var Taken := ListenerTake(FListener, AEvent, Socket);
  { as soon as the lock is free another thread can end this point; the group has to be there for the socket }
  if Taken then
    Group.Hold;
  if not FClosed then
    Refill;
  var Over := TakeEnd;
  FLock.Leave;

  if Over then
    Group.Release;
  if Taken then
    try
      Group.Accept(Socket);
    finally
      Group.Release;
    end;
end;

procedure TListenPoint.Retry;
begin
  var Group := FGroup;
  FLock.Enter;
  if not FClosed then
    Refill;
  FLock.Leave;
  Group.Release;
end;

procedure TListenPoint.Close;
begin
  var Group := FGroup;
  FLock.Enter;
  if FClosed then
  begin
    FLock.Leave;
    Exit;
  end;
  FClosed := True;
  ListenerClose(FListener);
  { not in the wheel means it never was, or Retry is running and lets go itself }
  var Cancelled := Group.Pool.Wheel.Cancel(@FRetry);
  var Over := TakeEnd;
  FLock.Leave;

  if Cancelled then
    Group.Release;
  if Over then
    Group.Release;
end;

function LoopbackOf(AFamily: TNetFamily; APort: Word): TNetAddress;
begin
  if AFamily = nfaIpv4 then
    TNetAddress.TryParse('127.0.0.1', APort, Result)
  else
    TNetAddress.TryParse('::1', APort, Result);
end;

function AddressesToListen(const AHost: string; APort: Word; ALocalOnly: Boolean): TListenAddresses;
var
  Address: TNetAddress;
begin
  Result := nil;
  if AHost = '' then
    Result := [TNetAddress.Any(nfaIpv4, APort), TNetAddress.Any(nfaIpv6, APort)]
  else if SameText(AHost, 'localhost') then
    { fixed, not looked up: the name must never lead to an address others can reach }
    Result := [LoopbackOf(nfaIpv4, APort), LoopbackOf(nfaIpv6, APort)]
  else if TNetAddress.TryParse(AHost, APort, Address) then
    Result := [Address];

  if ALocalOnly then
    for var I := 0 to High(Result) do
      if Result[I].HostText = TNetAddress.Any(Result[I].Family, 0).HostText then
        Result[I] := LoopbackOf(Result[I].Family, APort);
end;

{ TTcpListener }

constructor TTcpListener.Create(AThreads: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPoints := TObjectList<TListenPoint>.Create(True);
  if AThreads > 0 then
  begin
    FOwnPool := TNetPool.Create(AThreads);
    FLinks := TLinkGroup.Create(FOwnPool);
  end
  else
    FLinks := TLinkGroup.Create(TNetPool.Shared);
  FLinks.OnProgramEnd := ClosePoints;
end;

procedure TTcpListener.BeforeDestruction;
begin
  if (FLinks <> nil) and FLinks.InOwnNotice then
    raise ENetError.Create('a listener cannot be freed inside one of its own notices; call Stop there');
  inherited;
end;

destructor TTcpListener.Destroy;
begin
  var AllEnded := True;
  if FLinks <> nil then
  begin
    Stop;
    AllEnded := FLinks.WaitIdle;
  end;
  { at the end of the program the system may still write into them }
  if AllEnded then
    FPoints.Free;
  FLinks.Free;
  FOwnPool.Free;
  FLock.Free;
  inherited;
end;

procedure TTcpListener.OpenOne(AAddress: TNetAddress);
begin
  var Point := TListenPoint.Create(FLinks);
  var Failure := Point.Open(AAddress, AcceptDepth);
  if Failure = 0 then
  begin
    FPoints.Add(Point);
    FAddresses := FAddresses + [AAddress];
  end
  else
  begin
    Point.Free;
    FFailures := FFailures + [BackendError(Failure,
      Format('listen on %s port %d', [AAddress.HostText, AAddress.Port]))];
  end;
end;

function TTcpListener.Start(const AHost: string; APort: Word): TNetError;
begin
  if TNetThread.Refuses then
    Exit(TNetError.Make(nfCancelled, 'the program is ending'));
  Result := TNetError.None;
  FLock.Enter;
  try
    if FListening then
      Exit;
    if not FLinks.Resume then
      Exit(TNetError.Make(nfBusy, 'the last stop is not finished'));
    { closed ones of the last run, or of the attempts below }
    FPoints.Clear;
    FAddresses := nil;
    FFailures := nil;

    { set by test runners: a listener on all addresses makes Windows ask the user about the firewall }
    var LocalOnly := GetEnvironmentVariable('LUMI_LOCAL_ONLY') = '1';
    var Wanted := AddressesToListen(AHost, APort, LocalOnly);
    if Length(Wanted) = 0 then
      Exit(TNetError.Make(nfDns, 'not a numeric address: ' + AHost));
    if Length(Wanted) = 1 then
      OpenOne(Wanted[0])
    else
      for var Turn := 1 to PortTries do
      begin
        FAddresses := nil;
        FFailures := nil;
        OpenOne(Wanted[0]);
        { both families on the port the first one got }
        Wanted[1].Port := APort;
        if Length(FAddresses) > 0 then
          Wanted[1].Port := FAddresses[0].Port;
        OpenOne(Wanted[1]);

        { any port will do, but the one that was free for IPv4 is taken for IPv6: another one }
        var Again := (APort = 0) and (Turn < PortTries) and (Length(FAddresses) = 1) and (Length(FFailures) = 1)
          and (FFailures[0].Kind = nfBusy);
        if not Again then
          Break;
        FPoints.Last.Close;
      end;

    { a machine without IPv6 still serves IPv4 }
    FListening := Length(FAddresses) > 0;
    if FListening then
      FPort := FAddresses[0].Port
    else
      Result := FFailures[0];
  finally
    FLock.Leave;
  end;
end;

procedure TTcpListener.ClosePoints;
begin
  FLock.Enter;
  try
    FListening := False;
    for var Point in FPoints do
      Point.Close;
  finally
    FLock.Leave;
  end;
end;

procedure TTcpListener.StopListening;
begin
  ClosePoints;
end;

procedure TTcpListener.Stop;
begin
  ClosePoints;
  FLinks.Stop;
end;

end.
