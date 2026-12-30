/// <summary>
///   Collection of synchronization primitives. Choose a lock by the table below.
/// </summary>
/// <remarks>
///   <para>
///     <c>TLock</c>: the default for new code. An 8-byte value type based on SRWLOCK, with no heap allocation or
///     create/free, providing both exclusive and shared (read) modes.
///   </para>
///   <para>
///     <c>TCriticalSection</c> (RTL): only when reentrancy is needed. <c>TLock</c> is non-recursive, so a nested
///     acquire on the same thread deadlocks against itself. Warning: do not mechanically replace existing
///     <c>TCriticalSection</c> code with <c>TLock</c>: check each use for nested acquires. That is why uses of
///     <c>TCriticalSection</c> still remain in this repository.
///   </para>
///   <para>
///     <c>System.TMonitor</c> (RTL): to use an already existing object as the lock. It works on any <c>TObject</c>,
///     so there is no need to create a separate lock object.
///   </para>
///   <para>
///     For dictionaries, lists and sets shared by several threads, do not lock them yourself; use
///     <c>System.Generics.Concurrent</c>.
///   </para>
///   <para>
///     <c>TLightweightMREW</c> (RTL): when a read/write lock is needed and no interface is. It is itself an
///     allocation-free managed record, so use it directly instead of wrapping it in <c>TReadWriteLock</c>.
///   </para>
///   <para>
///     <c>TSafeObject</c> / <c>TReadWriteLock</c>: only when the lock must be passed around as an interface.
///     They come with heap allocation and reference counting, so without that need use the value types above.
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
  /// <summary>Raised on wrong use of a synchronization type (such as copying a lock).</summary>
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

  /// <summary>Interface that provides acquiring and releasing an exclusive lock.</summary>
  ILockable = interface
    ['{51A17E76-B81B-4BB6-B13E-E76625FD1956}']
    /// <summary>Waits until the exclusive lock is acquired.</summary>
    procedure Enter;
    /// <summary>Releases the exclusive lock acquired by the calling thread.</summary>
    procedure Leave;
    /// <summary>Tries to acquire the exclusive lock without waiting.</summary>
    /// <returns>True if acquired immediately, False if it cannot be acquired.</returns>
    function  TryEnter: Boolean;
  end;

  /// <summary>
  ///   Multiple-reader / single-writer lock (readers-writers)
  /// </summary>
  IReadWriteLock = interface
    ['{7F3A2C19-5D4B-4E8A-9C1F-2B6E8A0D4F35}']
    /// <summary>Waits until a shared read lock is acquired. Several threads can hold it at once.</summary>
    procedure BeginRead;
    /// <summary>Waits for other reads and writes to finish, then acquires the write lock exclusively.</summary>
    procedure BeginWrite;
    /// <summary>Releases one shared read lock acquisition.</summary>
    procedure EndRead;
    /// <summary>Releases the exclusive write lock so that waiting readers or writers can proceed.</summary>
    procedure EndWrite;
    /// <summary>Tries to acquire a shared read lock without waiting.</summary>
    /// <returns>True if acquired immediately, False if it cannot be acquired.</returns>
    function  TryBeginRead: Boolean;
    /// <summary>Tries to acquire the exclusive write lock without waiting.</summary>
    /// <returns>True if acquired immediately, False if it cannot be acquired.</returns>
    function  TryBeginWrite: Boolean;
  end;

  /// <summary>
  ///   Stand-in for TConditionVariableCS of Delphi's System.SyncObjs (FPC does not have it). Uses the system condition
  ///   variable (System.Internal.OsApi; on Windows SleepConditionVariableCS) together with TRTLCriticalSection.
  /// </summary>
  TConditionVariableCS = class
  strict private
    FVariable: Pointer;   // CONDITION_VARIABLE
  public
    constructor Create;
    /// <summary>Releases ACriticalSection, waits for a signal, then acquires it again.</summary>
    function WaitFor(var ACriticalSection: TRTLCriticalSection; ATimeout: Cardinal = INFINITE): TWaitResult;
    /// <summary>Wakes one waiting thread.</summary>
    procedure Release;
    /// <summary>Wakes all waiting threads.</summary>
    procedure ReleaseAll;
  end;
  /// <summary>
  ///   Lightweight lock (value type) based on the Windows SRWLOCK. No initialization or release of the object needed,
  ///   8 bytes, non-reentrant. Use it as the default lock in new code.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     Supports both exclusive (Enter/Leave) and shared (EnterRead/LeaveRead) modes (same SRWLOCK).
  ///     Being a managed record, it is initialized automatically as a stack local, field or dynamic array element,
  ///     with no create/free.
  ///   </para>
  ///   <para>
  ///     Warning: it is non-recursive. Calling Enter/EnterRead again while the same thread holds it exclusively
  ///     deadlocks against itself. Recursive acquisition in shared mode is not safe either: if a waiting writer comes
  ///     between the two acquisitions, it deadlocks (Windows SRWLOCK rules). If reentrancy is needed, use
  ///     <c>TCriticalSection</c>.
  ///   </para>
  ///   <para>
  ///     Warning: do not copy the value. If a held lock is duplicated, releasing either one is undefined behavior.
  ///     The <c>Assign</c> operator blocks copying with an exception: a ban in documentation only would compile
  ///     silently.
  ///   </para>
  ///   <para>
  ///     A DEBUG build detects by Assert reentry and cross-thread release of the exclusive lock, and EnterRead while
  ///     holding it exclusively. Shared holders are not tracked, so shared recursion is not caught.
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
    /// <summary>Prevents copying a lock: always raises an exception.</summary>
    /// <exception cref="ELockError">Always. A lock is not a value that can be copied.</exception>
    class operator Assign(var ADest: TLock; const [ref] ASrc: TLock);

    /// <summary>Acquires the exclusive lock. Waits until all exclusive and shared holds of other threads are
/// released.</summary>
    procedure Enter;
    /// <summary>Releases the exclusive lock. Must be called only from the thread that called Enter.</summary>
    procedure Leave;
    /// <summary>Tries to acquire the exclusive lock.</summary>
    /// <returns>True if acquired immediately, False at once on contention.</returns>
    function  TryEnter: Boolean;

    /// <summary>Acquires a shared (read) lock. Several threads can hold it at once if there is no writer
/// holding.</summary>
    procedure EnterRead;
    /// <summary>Releases a shared (read) lock.</summary>
    procedure LeaveRead;
    /// <summary>Tries to acquire a shared (read) lock.</summary>
    /// <returns>True if acquired immediately, False at once on contention.</returns>
    function  TryEnterRead: Boolean;
  end;

  /// <summary>
  ///   Heap lock object that can be passed around as <c>ILockable</c>. Based on <c>System.TMonitor</c>, so reentrant.
  /// </summary>
  /// <remarks>
  ///   Use it only when the lock must be passed as an interface. If you just need a lock, <c>TLock</c> (value type,
  ///   no allocation) is better, and to lock an existing object <c>System.TMonitor.Enter(that object)</c> is enough:
  ///   there is no need to create a separate lock object.
  /// </remarks>
  TSafeObject = class(TInterfacedObject, ILockable)
  public
    /// <summary>Waits until this object's monitor is acquired. A thread that already holds it can acquire it
/// again.</summary>
    procedure Enter; inline;
    /// <summary>Releases one monitor acquisition of the calling thread. Other threads can enter only after the last
/// acquisition is released.</summary>
    procedure Leave; inline;
    /// <summary>Tries to acquire this object's monitor without waiting.</summary>
    /// <returns>True if acquired immediately, False if another thread holds it.</returns>
    function  TryEnter: Boolean; inline;
  end;

  /// <summary>
  ///   Multiple-reader / single-writer lock
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     Many reads may run at once; a write waits for all reads to finish and then acquires exclusively.
  ///     Uses the RTL <c>TLightweightMREW</c> (Win64 = SRWLOCK) internally.
  ///     The read lock can be acquired recursively on the same thread, but the write lock is not reentrant
  ///     (non-recursive). So calling BeginWrite/BeginRead again on the same thread while holding the write lock
  ///     deadlocks.
  ///   </para>
  ///   <para>
  ///     Warning: use it only when an interface is really needed. The wrapped <c>TLightweightMREW</c> is itself an
  ///     allocation-free managed record, so putting it directly in a field removes the heap allocation and reference
  ///     counting. This wrapper is for passing it around as <c>IReadWriteLock</c>.
  ///   </para>
  /// </remarks>
  TReadWriteLock = class(TInterfacedObject, IReadWriteLock)
  protected
    FLock: TSlimLock;
  public
    /// <summary>Waits until a shared read lock is acquired. Several threads can hold it at once.</summary>
    procedure BeginRead;
    /// <summary>Waits for other reads and writes to finish, then acquires the write lock exclusively.</summary>
    procedure BeginWrite;
    /// <summary>Releases one shared read lock acquisition.</summary>
    procedure EndRead;
    /// <summary>Releases the exclusive write lock so that waiting readers or writers can proceed.</summary>
    procedure EndWrite;
    /// <summary>Tries to acquire a shared read lock without waiting.</summary>
    /// <returns>True if acquired immediately, False if it cannot be acquired.</returns>
    function  TryBeginRead: Boolean;
    /// <summary>Tries to acquire the exclusive write lock without waiting.</summary>
    /// <returns>True if acquired immediately, False if it cannot be acquired.</returns>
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
  RegisterLangStrings('System.SyncObjsExt', SyncObjsExtResStrings);

finalization
  UnregisterLangStrings(SyncObjsExtResStrings);

end.
