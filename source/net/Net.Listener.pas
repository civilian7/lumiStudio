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
  /// <summary>A place listening on one address. TTcpListener creates and destroys it.</summary>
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
    /// <summary>0 means listening. Otherwise the OS error number, and this object can just be destroyed.</summary>
    function Open(var AAddress: TNetAddress; ADepth: Integer): Integer;
    /// <summary>Ends listening. Does not wait.</summary>
    procedure Close;
  end;

  TListenAddresses = TArray<TNetAddress>;

  /// <summary>Base of a TCP server. Attach handlers and limits to Links. The creator frees it.</summary>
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
    /// <param name="AThreads">If 0, the thread pool the process shares, otherwise the number of threads of its own pool.</param>
    constructor Create(AThreads: Integer = 0);
    procedure BeforeDestruction; override;
    /// <summary>Cuts everything and returns after running notifications finish. Raises if called inside its own
/// notification.</summary>
    destructor Destroy; override;
    /// <summary>Starts listening. An empty address is all of IPv4 and IPv6; 'localhost' is the loopback of both address
    /// families, both on the same port. If the environment variable LUMI_LOCAL_ONLY is 1, it listens on loopback instead
    /// of all addresses (visible in Addresses). If it cannot listen on any, it returns the reason. If only one address
    /// family listens, it is a success, and the reason for the other is in Failures.</summary>
    function Start(const AHost: string; APort: Word): TNetError;
    /// <summary>Ends only listening. Existing connections stay.</summary>
    procedure StopListening;
    /// <summary>Ends listening and cuts all connections. Does not wait.</summary>
    procedure Stop;
    property Links: TLinkGroup read FLinks;
    property Port: Word read FPort;
    property Listening: Boolean read FListening;
    /// <summary>Addresses that came to be listened on in the last Start.</summary>
    property Addresses: TArray<TNetAddress> read FAddresses;
    /// <summary>One per address that could not be listened on in the last Start. The text contains the address.</summary>
    property Failures: TArray<TNetError> read FFailures;
  end;

/// <summary>Addresses Start will listen on. Empty if it is not a numeric address, '' or 'localhost'. Does not listen.
/// With ALocalOnly, all-addresses (0.0.0.0, ::) are changed to the loopback of that family. Other addresses
/// stay.</summary>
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
