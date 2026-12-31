unit Net.Faults;

{ Faults on demand, for builds with the define NETFAULTS only (tests\faults). Without the define nothing uses this
  unit. The numbers are set by tests before the thing they are to disturb. }

interface

{$REGION 'uses'}
uses
  Net.Types;
{$ENDREGION}

var
  /// <summary>This many of the upcoming accept preparations fail.</summary>
  FailAccepts: Integer;
  /// <summary>If not 0, about one in this many accept preparations fails.</summary>
  FailAcceptOneIn: Integer;
  /// <summary>Name resolution is delayed by this much (milliseconds).</summary>
  ResolveDelayMs: Integer;
  /// <summary>If not empty, every name resolves to these addresses (ports included).</summary>
  FixedAddresses: TArray<TNetAddress>;
  /// <summary>If not 0, a send starting with this byte fails. The connection stays fine, so what the peer sent can be
/// read.</summary>
  FailSendOf: Byte;
  /// <summary>If not 0, a connection to this port fails as when this PC has no ports left.</summary>
  FailConnectTo: Word;
  /// <summary>Number of failures that actually happened.</summary>
  AcceptFaults: Integer;
  /// <summary>Number of writes to sockets.</summary>
  SocketWrites: Integer;
  /// <summary>After a connection returns its slot, that thread sleeps this long (milliseconds). If work remains after
/// that, it shows up.</summary>
  AfterRecycleMs: Integer;
  /// <summary>Number of work items that exist now.</summary>
  LaneItems: Integer;

function AcceptFails: Boolean;
procedure DelayResolve;
procedure PauseAfterRecycle;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs;
{$ENDREGION}

var
  Turn: Integer;

function AcceptFails: Boolean;
begin
  Result := False;
  if FailAccepts > 0 then
    Result := TInterlocked.Decrement(FailAccepts) >= 0
  else if FailAcceptOneIn > 0 then
    { a multiplicative step spreads the hits without a shared generator }
    Result := (Cardinal(TInterlocked.Increment(Turn)) * 2654435761 shr 8) mod Cardinal(FailAcceptOneIn) = 0;
  if Result then
    TInterlocked.Increment(AcceptFaults);
end;

procedure DelayResolve;
begin
  if ResolveDelayMs > 0 then
    Sleep(ResolveDelayMs);
end;

procedure PauseAfterRecycle;
begin
  if AfterRecycleMs > 0 then
    Sleep(AfterRecycleMs);
end;

end.
