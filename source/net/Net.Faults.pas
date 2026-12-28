unit Net.Faults;

{ Faults on demand, for builds with the define NETFAULTS only (tests\faults). Without the define nothing uses this
  unit. The numbers are set by tests before the thing they are to disturb. }

interface

{$REGION 'uses'}
uses
  Net.Types;
{$ENDREGION}

var
  /// <summary>받을 준비가 앞으로 이만큼 실패한다.</summary>
  FailAccepts: Integer;
  /// <summary>0 이 아니면 받을 준비가 이 수에 한 번꼴로 실패한다.</summary>
  FailAcceptOneIn: Integer;
  /// <summary>이름 풀기가 이만큼 늦는다(밀리초).</summary>
  ResolveDelayMs: Integer;
  /// <summary>비어 있지 않으면 모든 이름이 이 주소들이 된다(포트 포함).</summary>
  FixedAddresses: TArray<TNetAddress>;
  /// <summary>0 이 아니면 이 바이트로 시작하는 보내기가 실패한다. 연결은 멀쩡해서 상대가 보낸 것은 읽힌다.</summary>
  FailSendOf: Byte;
  /// <summary>0 이 아니면 이 포트로 가는 연결은 이 PC 에 남은 포트가 없을 때처럼 실패한다.</summary>
  FailConnectTo: Word;
  /// <summary>실제로 일어난 실패의 수.</summary>
  AcceptFaults: Integer;
  /// <summary>소켓에 쓴 횟수.</summary>
  SocketWrites: Integer;
  /// <summary>연결이 자리를 돌려준 뒤 그 스레드가 이만큼 쉰다(밀리초). 그 뒤에 남은 일이 있으면 드러난다.</summary>
  AfterRecycleMs: Integer;
  /// <summary>지금 있는 일감의 수.</summary>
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
