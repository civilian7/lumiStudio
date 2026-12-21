/// <summary>
///   동기화 기본 자료형 모음. 락을 고를 때의 기준은 아래 표를 따른다.
/// </summary>
/// <remarks>
///   <para>
///     <c>TLock</c> — <b>새 코드의 기본값</b>. SRWLOCK 기반 8바이트 값 타입이라 힙 할당도
///     생성/해제도 없고, 배타와 공유(읽기) 모드를 하나로 제공한다.
///   </para>
///   <para>
///     <c>TCriticalSection</c>(RTL) — <b>재진입이 필요할 때만</b>. <c>TLock</c> 은 비재귀라
///     같은 스레드가 중첩 획득하면 자기 자신에 데드락한다. 주의: 기존 <c>TCriticalSection</c> 코드를
///     <c>TLock</c> 으로 <b>기계적으로 치환하면 안 된다</b> — 사용처마다 중첩 획득이 없는지
///     확인해야 한다. 이 저장소에 <c>TCriticalSection</c> 사용처가 아직 남아 있는 이유다.
///   </para>
///   <para>
///     <c>System.TMonitor</c>(RTL) — 이미 존재하는 객체를 락으로 쓸 때. 아무 <c>TObject</c> 에나
///     걸 수 있으므로 <b>락 전용 객체를 따로 만들 필요가 없다</b>.
///   </para>
///   <para>
///     여러 스레드가 함께 쓰는 사전·리스트·집합은 직접 잠그지 말고 <c>System.Generics.Concurrent</c> 를 쓴다.
///   </para>
///   <para>
///     <c>TLightweightMREW</c>(RTL) — 읽기/쓰기 락이 필요하고 인터페이스가 필요 없을 때.
///     그 자체가 무할당 managed record 이므로 <c>TReadWriteLock</c> 으로 감싸지 말고 직접 쓴다.
///   </para>
///   <para>
///     <c>TSafeObject</c> / <c>TReadWriteLock</c> — 락을 <b>인터페이스로 주고받아야</b> 할 때만.
///     힙 할당과 참조 카운팅이 붙으므로 그 필요가 없으면 위의 값 타입을 쓴다.
///   </para>
/// </remarks>
unit System.SyncObjsExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs;
{$ENDREGION}

type
  /// <summary>동기화 자료형의 잘못된 사용(락 복사 등)에 발생합니다.</summary>
  ELockError = class(Exception);

  { [platform] the system's slim reader/writer lock itself (System.Internal.OsApi; an SRWLOCK on Windows, what the
    RTL's TLightweightMREW is on Win64). A
    lock in a run-time package must not need TLightweightMREW's Initialize operator: the compiler does
    not import a management operator it calls implicitly from another package (docs\compiler-backlog.md).
    Zero is the unlocked state: a class field or a zeroed record is ready. }
  TSlimLock = record
    Value: Pointer;
    procedure BeginRead; inline;
    procedure EndRead; inline;
    function TryBeginRead: Boolean; inline;
    procedure BeginWrite; inline;
    procedure EndWrite; inline;
    function TryBeginWrite: Boolean; inline;
  end;

  /// <summary>배타 락의 획득과 해제를 제공하는 인터페이스다.</summary>
  ILockable = interface
    ['{51A17E76-B81B-4BB6-B13E-E76625FD1956}']
    /// <summary>배타 락을 획득할 때까지 대기한다.</summary>
    procedure Enter;
    /// <summary>호출 스레드가 획득한 배타 락을 해제한다.</summary>
    procedure Leave;
    /// <summary>대기 없이 배타 락 획득을 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 획득할 수 없으면 False.</returns>
    function  TryEnter: Boolean;
  end;

  /// <summary>
  ///   다중 읽기 / 단일 쓰기 락 (readers-writers)
  /// </summary>
  IReadWriteLock = interface
    ['{7F3A2C19-5D4B-4E8A-9C1F-2B6E8A0D4F35}']
    /// <summary>공유 읽기 락을 획득할 때까지 대기한다. 여러 스레드가 동시에 보유할 수 있다.</summary>
    procedure BeginRead;
    /// <summary>다른 읽기와 쓰기가 끝날 때까지 대기한 뒤 쓰기 락을 배타적으로 획득한다.</summary>
    procedure BeginWrite;
    /// <summary>공유 읽기 락 획득 한 건을 해제한다.</summary>
    procedure EndRead;
    /// <summary>배타 쓰기 락을 해제해 대기 중인 읽기나 쓰기가 진행할 수 있게 한다.</summary>
    procedure EndWrite;
    /// <summary>대기 없이 공유 읽기 락 획득을 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 획득할 수 없으면 False.</returns>
    function  TryBeginRead: Boolean;
    /// <summary>대기 없이 배타 쓰기 락 획득을 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 획득할 수 없으면 False.</returns>
    function  TryBeginWrite: Boolean;
  end;

  /// <summary>
  ///   Delphi System.SyncObjs 의 TConditionVariableCS 대역(FPC 에는 없다). 시스템 조건 변수
  ///   (System.Internal.OsApi, Windows 는 SleepConditionVariableCS) 를 TRTLCriticalSection 과 함께 쓴다.
  /// </summary>
  TConditionVariableCS = class
  strict private
    FVariable: Pointer;   // CONDITION_VARIABLE
  public
    constructor Create;
    /// <summary>ACriticalSection 을 놓고 신호를 기다렸다가 다시 잡는다.</summary>
    function WaitFor(var ACriticalSection: TRTLCriticalSection; ATimeout: Cardinal = INFINITE): TWaitResult;
    /// <summary>기다리는 스레드 하나를 깨운다.</summary>
    procedure Release;
    /// <summary>기다리는 스레드를 모두 깨운다.</summary>
    procedure ReleaseAll;
  end;
  /// <summary>
  ///   Windows SRWLOCK 기반 경량 락(value type). 초기화/해제 불필요, 8바이트, 비재진입.
  ///   새 코드의 기본 락으로 사용한다.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     배타(Enter/Leave) 와 공유(EnterRead/LeaveRead) 모드를 모두 지원한다(같은 SRWLOCK).
  ///     managed record 라 스택 지역·필드·동적배열 어디서든 자동 초기화되며 생성/해제가 없다.
  ///   </para>
  ///   <para>
  ///     주의: <b>비재귀(non-recursive)</b>다. 같은 스레드가 배타 보유 중 다시 Enter/EnterRead 를
  ///     부르면 자기 자신에 데드락한다. 공유 모드도 재귀 획득이 안전하지 않다 — 두 번째 획득
  ///     사이에 쓰기 대기자가 끼면 교착한다(Windows SRWLOCK 규약). 재진입이 필요하면
  ///     <c>TCriticalSection</c> 을 쓴다.
  ///   </para>
  ///   <para>
  ///     주의: <b>값 복사 금지</b>. 잠긴 락이 복제되면 어느 쪽을 해제해도 미정의 동작이다.
  ///     <c>Assign</c> 연산자가 복사를 <b>예외로 막는다</b> — 문서로만 금지하면 조용히 컴파일된다.
  ///   </para>
  ///   <para>
  ///     DEBUG 빌드는 배타 락의 재진입·교차스레드 해제, 그리고 배타 보유 중 EnterRead 를
  ///     Assert 로 검출한다. <b>공유 보유자는 추적하지 않으므로</b> 공유 재귀는 못 잡는다.
  ///   </para>
  /// </remarks>
  TLock = record
  strict private
    { the RTL's slim reader/writer lock (an SRWLOCK on Windows, a pthread rwlock elsewhere) }
    FLock: TSlimLock;
  {$IFDEF DEBUG}
    FOwner: TThreadID;
  {$ENDIF}
  public
    class operator Initialize(out ADest: TLock);
    /// <summary>락 복사를 막습니다 — 항상 예외를 발생시킵니다.</summary>
    /// <exception cref="ELockError">언제나. 락은 복사할 수 있는 값이 아닙니다.</exception>
    class operator Assign(var ADest: TLock; const [ref] ASrc: TLock);

    /// <summary>배타 락을 획득한다. 다른 스레드의 배타/공유 보유가 모두 풀릴 때까지 대기한다.</summary>
    procedure Enter;
    /// <summary>배타 락을 해제한다. Enter 한 스레드에서만 호출해야 한다.</summary>
    procedure Leave;
    /// <summary>배타 락을 시도 획득한다.</summary>
    /// <returns>즉시 획득하면 True, 경합 시 즉시 False.</returns>
    function  TryEnter: Boolean;

    /// <summary>공유(읽기) 락을 획득한다. 쓰기 보유가 없으면 다중 스레드가 동시에 보유할 수 있다.</summary>
    procedure EnterRead;
    /// <summary>공유(읽기) 락을 해제한다.</summary>
    procedure LeaveRead;
    /// <summary>공유(읽기) 락을 시도 획득한다.</summary>
    /// <returns>즉시 획득하면 True, 경합 시 즉시 False.</returns>
    function  TryEnterRead: Boolean;
  end;

  /// <summary>
  ///   <c>ILockable</c> 로 주고받을 수 있는 힙 락 객체. <c>System.TMonitor</c> 기반이라 재진입 가능.
  /// </summary>
  /// <remarks>
  ///   락을 <b>인터페이스로 전달해야 할 때만</b> 쓴다. 그냥 락이 필요하면 <c>TLock</c>(값 타입,
  ///   무할당)이 낫고, 이미 있는 객체를 잠그려면 <c>System.TMonitor.Enter(그 객체)</c> 로 충분하다 —
  ///   <b>락 전용 객체를 따로 만들 필요가 없다</b>.
  /// </remarks>
  TSafeObject = class(TInterfacedObject, ILockable)
  public
    /// <summary>이 객체의 모니터를 획득할 때까지 대기한다. 이미 보유한 스레드도 다시 획득할 수 있다.</summary>
    procedure Enter; inline;
    /// <summary>호출 스레드의 모니터 획득 한 건을 해제한다. 마지막 획득을 해제해야 다른 스레드가 진입할 수 있다.</summary>
    procedure Leave; inline;
    /// <summary>이 객체의 모니터 획득을 대기 없이 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 다른 스레드가 보유 중이면 False.</returns>
    function  TryEnter: Boolean; inline;
  end;

  /// <summary>
  ///   다중 읽기 / 단일 쓰기 락
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     읽기는 다중 동시 허용, 쓰기는 모든 읽기가 끝날 때까지 대기 후 배타 획득.
  ///     내부적으로 RTL <c>TLightweightMREW</c>(Win64 = SRWLOCK)를 사용한다.
  ///     읽기 락은 동일 스레드에서 재귀 획득이 가능하지만, 쓰기 락은 재진입 불가(non-recursive).
  ///     따라서 쓰기 보유 중 같은 스레드에서 다시 BeginWrite/BeginRead 를 호출하면 데드락이 발생한다.
  ///   </para>
  ///   <para>
  ///     주의: <b>인터페이스가 꼭 필요할 때만 쓴다.</b> 감싸고 있는 <c>TLightweightMREW</c> 자체가
  ///     무할당 managed record 이므로, 필드에 그것을 직접 두면 힙 할당과 참조 카운팅이 사라진다.
  ///     이 래퍼는 <c>IReadWriteLock</c> 으로 주고받기 위한 것이다.
  ///   </para>
  /// </remarks>
  TReadWriteLock = class(TInterfacedObject, IReadWriteLock)
  protected
    FLock: TSlimLock;
  public
    /// <summary>공유 읽기 락을 획득할 때까지 대기한다. 여러 스레드가 동시에 보유할 수 있다.</summary>
    procedure BeginRead;
    /// <summary>다른 읽기와 쓰기가 끝날 때까지 대기한 뒤 쓰기 락을 배타적으로 획득한다.</summary>
    procedure BeginWrite;
    /// <summary>공유 읽기 락 획득 한 건을 해제한다.</summary>
    procedure EndRead;
    /// <summary>배타 쓰기 락을 해제해 대기 중인 읽기나 쓰기가 진행할 수 있게 한다.</summary>
    procedure EndWrite;
    /// <summary>대기 없이 공유 읽기 락 획득을 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 획득할 수 없으면 False.</returns>
    function  TryBeginRead: Boolean;
    /// <summary>대기 없이 배타 쓰기 락 획득을 시도한다.</summary>
    /// <returns>즉시 획득하면 True, 획득할 수 없으면 False.</returns>
    function  TryBeginWrite: Boolean;
  end;

resourcestring
  SSyncObjsLockReentrantAssert = 'TLock.Enter 재진입 — SRWLOCK 은 비재귀라 자기 자신에 데드락. TCriticalSection 을 사용하라.';
  SSyncObjsLockNotOwnedAssert = 'TLock.Leave 미보유/교차스레드 해제 — Enter 한 스레드에서만 Leave 해야 한다.';
  SSyncObjsLockReadWhileExclusiveAssert = 'TLock.EnterRead 를 배타 보유 중 호출 — SRWLOCK 은 비재귀라 자기 자신에 데드락.';
  SSyncObjsLockNoCopy = 'TLock 은 복사할 수 없습니다 — 잠긴 락이 복제되면 해제가 미정의 동작이 됩니다. 락을 담은 객체를 참조로 전달하십시오.';

implementation

{$REGION 'uses'}
uses
  System.Internal.OsApi,
  System.Lang;

procedure TSlimLock.BeginRead;
begin
  OsSlimLockShared(Value);
end;

procedure TSlimLock.EndRead;
begin
  OsSlimUnlockShared(Value);
end;

function TSlimLock.TryBeginRead: Boolean;
begin
  Result := OsSlimTryLockShared(Value);
end;

procedure TSlimLock.BeginWrite;
begin
  OsSlimLockExclusive(Value);
end;

procedure TSlimLock.EndWrite;
begin
  OsSlimUnlockExclusive(Value);
end;

function TSlimLock.TryBeginWrite: Boolean;
begin
  Result := OsSlimTryLockExclusive(Value);
end;
{$ENDREGION}

{$REGION 'TConditionVariableCS'}
constructor TConditionVariableCS.Create;
begin
  inherited Create;
  OsConditionInit(FVariable);
end;

function TConditionVariableCS.WaitFor(var ACriticalSection: TRTLCriticalSection; ATimeout: Cardinal): TWaitResult;
begin
  case OsConditionWait(FVariable, ACriticalSection, ATimeout) of
    oweSignaled:
      Result := wrSignaled;
    oweTimeout:
      Result := wrTimeout;
  else
    Result := wrError;
  end;
end;

procedure TConditionVariableCS.Release;
begin
  OsConditionWake(FVariable);
end;

procedure TConditionVariableCS.ReleaseAll;
begin
  OsConditionWakeAll(FVariable);
end;
{$ENDREGION}

{$REGION 'TLock'}
class operator TLock.Initialize(out ADest: TLock);
begin
  { the lock starts unlocked (SRWLOCK_INIT) }
  ADest.FLock.Value := nil;
  {$IFDEF DEBUG}
  ADest.FOwner := 0;
  {$ENDIF}
end;

class operator TLock.Assign(var ADest: TLock; const [ref] ASrc: TLock);
begin
  { 주의: 조용히 복사되면 잠긴 SRWLOCK 이 복제돼 어느 쪽을 해제해도 미정의 동작이 된다.
    "값 복사 금지" 를 문서로만 두면 컴파일러가 아무 말도 하지 않으므로 여기서 세운다.
    락을 옮겨야 한다면 락이 아니라 락을 소유한 객체를 참조로 넘겨야 한다. }
  raise ELockError.Create(SRes(@SSyncObjsLockNoCopy));
end;

procedure TLock.Enter;
begin
  {$IFDEF DEBUG}
  Assert(FOwner <> System.GetCurrentThreadId,
    SRes(@SSyncObjsLockReentrantAssert));
  {$ENDIF}

  FLock.BeginWrite;

  {$IFDEF DEBUG}
  FOwner := System.GetCurrentThreadId;
  {$ENDIF}
end;

procedure TLock.Leave;
begin
  {$IFDEF DEBUG}
  Assert(FOwner = System.GetCurrentThreadId,
    SRes(@SSyncObjsLockNotOwnedAssert));
  FOwner := 0;
  {$ENDIF}

  FLock.EndWrite;
end;

function TLock.TryEnter: Boolean;
begin
  Result := FLock.TryBeginWrite;

  {$IFDEF DEBUG}
  if Result then
  begin
    FOwner := System.GetCurrentThreadId;
  end;
  {$ENDIF}
end;

procedure TLock.EnterRead;
begin
  {$IFDEF DEBUG}
  { 배타 보유 중 공유 획득도 자기 자신에 데드락한다. 공유 보유자는 추적하지 않으므로
    공유→공유 재귀는 여기서 못 잡는다(그것도 안전하지 않다 — 타입 remarks 참조). }
  Assert(FOwner <> System.GetCurrentThreadId,
    SRes(@SSyncObjsLockReadWhileExclusiveAssert));
  {$ENDIF}

  FLock.BeginRead;
end;

procedure TLock.LeaveRead;
begin
  FLock.EndRead;
end;

function TLock.TryEnterRead: Boolean;
begin
  Result := FLock.TryBeginRead;
end;
{$ENDREGION}

{$REGION 'TSafeObject'}
{ 주의: 자기 자신을 모니터 대상으로 쓴다. TMonitor 는 아무 TObject 에나 걸 수 있으므로
  잠금용 더미 객체를 따로 만들 필요가 없다(인스턴스마다 힙 할당 하나를 아낀다). }
procedure TSafeObject.Enter;
begin
  System.TMonitor.Enter(Self);
end;

procedure TSafeObject.Leave;
begin
  System.TMonitor.Exit(Self);
end;

function TSafeObject.TryEnter: Boolean;
begin
  Result := System.TMonitor.TryEnter(Self);
end;
{$ENDREGION}

{$REGION 'TReadWriteLock'}
procedure TReadWriteLock.BeginRead;
begin
  FLock.BeginRead;
end;

function TReadWriteLock.TryBeginRead: Boolean;
begin
  Result := FLock.TryBeginRead;
end;

procedure TReadWriteLock.EndRead;
begin
  FLock.EndRead;
end;

procedure TReadWriteLock.BeginWrite;
begin
  FLock.BeginWrite;
end;

function TReadWriteLock.TryBeginWrite: Boolean;
begin
  Result := FLock.TryBeginWrite;
end;

procedure TReadWriteLock.EndWrite;
begin
  FLock.EndWrite;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  SyncObjsExtResStrings: array[0..3] of TResStringItem;

initialization
  SyncObjsExtResStrings[0].Res := @SSyncObjsLockReentrantAssert; SyncObjsExtResStrings[0].Name := 'SSyncObjsLockReentrantAssert';
  SyncObjsExtResStrings[1].Res := @SSyncObjsLockNotOwnedAssert; SyncObjsExtResStrings[1].Name := 'SSyncObjsLockNotOwnedAssert';
  SyncObjsExtResStrings[2].Res := @SSyncObjsLockReadWhileExclusiveAssert; SyncObjsExtResStrings[2].Name := 'SSyncObjsLockReadWhileExclusiveAssert';
  SyncObjsExtResStrings[3].Res := @SSyncObjsLockNoCopy; SyncObjsExtResStrings[3].Name := 'SSyncObjsLockNoCopy';
  SCRegisterResStrings('System.SyncObjsExt', SyncObjsExtResStrings);

finalization
  SCUnregisterResStrings(SyncObjsExtResStrings);

end.
