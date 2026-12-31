/// <summary>
///   Resilience and rate control policies: TRetry (retry + backoff), TCircuitBreaker, TRateLimiter (token bucket),
///     TDebouncer (trailing debounce), TThrottler (leading throttle).
///     They run synchronously: for background, the caller wraps them with System.Async/System.ThreadPoolExt.
/// </summary>
unit System.Resilience;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  System.TimerQueue;
{$ENDREGION}

resourcestring
  SRetryUnreachable = 'TRetry: 도달 불가';
  SCircuitBreakerOpen = 'TCircuitBreaker: Open 상태';

type
  /// <summary>Base class of exceptions raised directly by retry and circuit breaker policies.</summary>
  EResilienceError = class(Exception);
  /// <summary>Raised when execution is requested in the Open state before the reset wait has passed.</summary>
  ECircuitOpenError = class(EResilienceError);

  /// <summary>
  ///   Backoff strategy.
  /// </summary>
  TBackoff = (boFixed, boExponential);

  /// <summary>
  ///   Retry policy.
  /// </summary>
  TRetryPolicy = record
    MaxAttempts: Integer;     // Total attempts (including the first)
    BaseDelayMs: Cardinal;
    MaxDelayMs: Cardinal;
    Backoff: TBackoff;
    Jitter: Boolean;          // Randomize the delay to 50~100% (equal jitter)
    /// <summary>
    ///   Defaults: 3 times/100ms/30000ms/exponential/jitter on.
    /// </summary>
    class function Default: TRetryPolicy; static;
  end;

  /// <summary>
  ///   Callback right before a retry (for logging).
  /// </summary>
  TRetryEvent = reference to procedure(AAttempt: Integer; AException: Exception; ADelayMs: Cardinal);

  /// <summary>
  ///   Synchronous retry policy executor.
  /// </summary>
  TRetry = class
  private
    class function ComputeDelay(const APolicy: TRetryPolicy; AAttempt: Integer): Cardinal; static;
  public
    /// <summary>
    ///   Synchronous retry. If even the last attempt fails, the last exception is re-raised.
    /// </summary>
    class procedure Execute(const AAction: TProc; const APolicy: TRetryPolicy;
      const AShouldRetry: TFunc<Exception, Boolean> = nil;
      const AOnRetry: TRetryEvent = nil); overload; static;
    /// <summary>
    ///   Synchronous retry with a result.
    /// </summary>
    class function Execute<T>(const AAction: TFunc<T>; const APolicy: TRetryPolicy;
      const AShouldRetry: TFunc<Exception, Boolean> = nil;
      const AOnRetry: TRetryEvent = nil): T; overload; static;
  end;

  /// <summary>
  ///   Circuit state.
  /// </summary>
  TCircuitState = (csClosed, csOpen, csHalfOpen);

  /// <summary>
  ///   Circuit breaker. Opens on reaching the consecutive failure threshold, tries HalfOpen after ResetTimeout
  ///     (several probes possible with concurrent requests: Action runs outside the lock). Execute in the Open state
  ///     raises ECircuitOpenError. Thread safe.
  /// </summary>
  TCircuitBreaker = class
  strict private
    FFailureCount: Integer;
    FFailureThreshold: Integer;
    FLock: TRTLCriticalSection;
    FOpenedTick: UInt64;
    FResetTimeoutMs: Cardinal;
    FState: TCircuitState;
    { Increases by one each time it opens: marks old calls so that a late success does not close a breaker that opened in
  the meantime. }
    FOpenEpoch: Integer;
  public
    constructor Create(AFailureThreshold: Integer; AResetTimeoutMs: Cardinal);
    destructor Destroy; override;

    /// <summary>
    ///   Synchronous execution. ECircuitOpenError if Open. Opens when the failure threshold is reached.
    /// </summary>
    procedure Execute(const AAction: TProc); overload;
    /// <summary>ECircuitOpenError in the Open state before the reset wait passed. If allowed, runs AAction synchronously and returns the result.</summary>
    function  Execute<T>(const AAction: TFunc<T>): T; overload;
    /// <summary>
    ///   Manual return to Closed (failure count 0).
    /// </summary>
    procedure Reset;
    /// <summary>
    ///   Current state (snapshot).
    /// </summary>
    function  State: TCircuitState;
  end;

  /// <summary>
  ///   Token bucket rate limiter. Thread safe.
  ///     Works in tokens, not rentals: TryAcquire (immediate) / Acquire (block) / TryAcquire (timeout).
  /// </summary>
  TRateLimiter = class
  strict private
    FCapacity: Double;
    FLastTick: UInt64;
    FLock: TRTLCriticalSection;
    FRefillPerSec: Double;
    FTokens: Double;

    procedure Refill;   // Called while holding the lock
  public
    constructor Create(ACapacity: Integer; ARefillPerSec: Double);
    destructor Destroy; override;

    /// <summary>
    ///   Blocks until a token appears, then acquires.
    /// </summary>
    procedure Acquire(ATokens: Integer = 1);
    /// <summary>
    ///   Tries to acquire a token immediately (non-blocking). false if not enough.
    /// </summary>
    function  TryAcquire(ATokens: Integer = 1): Boolean; overload;
    /// <summary>
    ///   Tries to acquire within a timeout. If not enough, waits for refill and retries; false on expiry.
    /// </summary>
    function  TryAcquire(ATokens: Integer; ATimeoutMs: Cardinal): Boolean; overload;
  end;

  /// <summary>
  ///   Trailing debouncer. Merges consecutive Triggers and runs Action once after DelayMs of quiet since the last
  ///     Trigger (timer thread). Ensuring a stable state before release is the caller's responsibility.
  /// </summary>
  /// <remarks>
  ///   Call Trigger from a single thread: concurrent Triggers can over-schedule the timer and run Action twice. Remove
  ///     is called outside the lock (avoiding a deadlock from waiting synchronously on the callback).
  /// </remarks>
  TDebouncer = class
  strict private
    FAction: TProc;
    FDelayMs: Cardinal;
    FLock: TRTLCriticalSection;
    FTimer: PTimer;
    { Thread now running the callback (0 if none): release waits for the running callback. }
    FFiringThread: TThreadID;

    procedure Fire;
  public
    constructor Create(ADelayMs: Cardinal; const AAction: TProc);
    destructor Destroy; override;

    /// <summary>
    ///   Cancels a pending run.
    /// </summary>
    procedure Cancel;
    /// <summary>
    ///   If pending, runs Action at once (cancels the timer).
    /// </summary>
    procedure Flush;
    /// <summary>
    ///   Resets the timer. Runs Action if no further Trigger within DelayMs.
    /// </summary>
    procedure Trigger;
  end;

  /// <summary>
  ///   Leading edge throttler. The first Trigger runs Action at once (calling thread), then ignores for IntervalMs.
  /// </summary>
  TThrottler = class
  strict private
    FAction: TProc;
    FHasFired: Boolean;
    FIntervalMs: Cardinal;
    FLastTick: UInt64;
    FLock: TRTLCriticalSection;
  public
    constructor Create(AIntervalMs: Cardinal; const AAction: TProc);
    destructor Destroy; override;

    /// <summary>
    ///   Runs Action if it may fire, otherwise ignores.
    /// </summary>
    procedure Trigger;
  end;

implementation

{$REGION 'uses'}
uses
  System.RTLConsts,
  System.Lang;
{$ENDREGION}

{$IFNDEF MSWINDOWS}
procedure InitializeCriticalSection(out ALock: TRTLCriticalSection);
begin
  InitCriticalSection(ALock);
end;

procedure DeleteCriticalSection(var ALock: TRTLCriticalSection);
begin
  DoneCriticalSection(ALock);
end;
{$ENDIF}

const
  CRateLimiterPollCapMs = 50;   // RateLimiter 타임아웃 폴링 슬라이스 상한(ms)

{$REGION 'TRetryPolicy'}
class function TRetryPolicy.Default: TRetryPolicy;
begin
  Result.MaxAttempts := 3;
  Result.BaseDelayMs := 100;
  Result.MaxDelayMs := 30000;
  Result.Backoff := boExponential;
  Result.Jitter := True;
end;
{$ENDREGION}

{$REGION 'TRetry'}
class function TRetry.ComputeDelay(const APolicy: TRetryPolicy; AAttempt: Integer): Cardinal;
var
  LDelay: UInt64;
begin
  if APolicy.Backoff = boExponential then
  begin
    if AAttempt - 1 >= 31 then
      LDelay := APolicy.MaxDelayMs
    else
      LDelay := UInt64(APolicy.BaseDelayMs) shl (AAttempt - 1);
  end
  else
    LDelay := APolicy.BaseDelayMs;

  if LDelay > APolicy.MaxDelayMs then
    LDelay := APolicy.MaxDelayMs;

  Result := Cardinal(LDelay);
  if APolicy.Jitter and (Result > 1) then
    // Random 은 전역 RandSeed 비락 — 동시 호출 시 분포 편향 가능(jitter 품질엔 무관)
    Result := Result div 2 + Cardinal(Random(Integer(Result div 2) + 1));   // 50~100%
end;

class function TRetry.Execute<T>(const AAction: TFunc<T>; const APolicy: TRetryPolicy;
  const AShouldRetry: TFunc<Exception, Boolean>; const AOnRetry: TRetryEvent): T;
var
  LAttempts: Integer;
  LDelay: Cardinal;
begin
  LAttempts := APolicy.MaxAttempts;
  if LAttempts < 1 then
    LAttempts := 1;

  for var LAttempt := 1 to LAttempts do
  begin
    try
      Exit(AAction());
    except
      on E: Exception do
      begin
        if (LAttempt = LAttempts) or (Assigned(AShouldRetry) and (not AShouldRetry(E))) then
          raise;
        LDelay := ComputeDelay(APolicy, LAttempt);
        if Assigned(AOnRetry) then
          AOnRetry(LAttempt, E, LDelay);
        Sleep(LDelay);
      end;
    end;
  end;

  raise EResilienceError.Create(SRes(@SRetryUnreachable));   // 컴파일러 만족용(루프가 Exit/raise)
end;

class procedure TRetry.Execute(const AAction: TProc; const APolicy: TRetryPolicy;
  const AShouldRetry: TFunc<Exception, Boolean>; const AOnRetry: TRetryEvent);
begin
  Execute<Integer>(
    function: Integer
    begin
      AAction();
      Result := 0;
    end,
    APolicy, AShouldRetry, AOnRetry);
end;
{$ENDREGION}

{$REGION 'TCircuitBreaker'}
constructor TCircuitBreaker.Create(AFailureThreshold: Integer; AResetTimeoutMs: Cardinal);
begin
  inherited Create;

  InitializeCriticalSection(FLock);
  FState := csClosed;
  FFailureCount := 0;
  FFailureThreshold := AFailureThreshold;
  FResetTimeoutMs := AResetTimeoutMs;
  FOpenedTick := 0;
end;

destructor TCircuitBreaker.Destroy;
begin
  DeleteCriticalSection(FLock);
  inherited;
end;

function TCircuitBreaker.Execute<T>(const AAction: TFunc<T>): T;
var
  LEntryState: TCircuitState;
  LEntryEpoch: Integer;
begin
  // 1) 진입 판정
  EnterCriticalSection(FLock);
  try
    if FState = csOpen then
    begin
      if GetTickCount64 - FOpenedTick < FResetTimeoutMs then
        raise ECircuitOpenError.Create(SRes(@SCircuitBreakerOpen))
      else
        FState := csHalfOpen;
    end;

    LEntryState := FState;
    LEntryEpoch := FOpenEpoch;
  finally
    LeaveCriticalSection(FLock);
  end;

  // 2) 락 밖 실행
  try
    Result := AAction();
  except
    on E: Exception do
    begin
      EnterCriticalSection(FLock);
      try
        Inc(FFailureCount);
        if (FState = csHalfOpen) or (FFailureCount >= FFailureThreshold) then
        begin
          FState := csOpen;
          FOpenedTick := GetTickCount64;
          Inc(FOpenEpoch);
        end;
      finally
        LeaveCriticalSection(FLock);
      end;
      raise;
    end;
  end;

  // 3) 성공
  { 주의: 닫힌 채 들어온 호출의 성공은 그 사이 차단기가 열리지 않았을 때만 닫는다 — 느린 옛 호출 하나가 늦게 성공하며
    방금 열린 차단기를 닫아, 대기 시간을 무시하고 장애난 백엔드로 다시 보냈다. 반열림 시험 호출의 성공은 닫는다. }
  EnterCriticalSection(FLock);
  try
    if (LEntryState = csHalfOpen) or (FOpenEpoch = LEntryEpoch) then
    begin
      FFailureCount := 0;
      FState := csClosed;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TCircuitBreaker.Execute(const AAction: TProc);
begin
  Execute<Integer>(
    function: Integer
    begin
      AAction();
      Result := 0;
    end);
end;

function TCircuitBreaker.State: TCircuitState;
begin
  EnterCriticalSection(FLock);
  try
    Result := FState;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TCircuitBreaker.Reset;
begin
  EnterCriticalSection(FLock);
  try
    FState := csClosed;
    FFailureCount := 0;
  finally
    LeaveCriticalSection(FLock);
  end;
end;
{$ENDREGION}

{$REGION 'TRateLimiter'}
constructor TRateLimiter.Create(ACapacity: Integer; ARefillPerSec: Double);
begin
  inherited Create;

  InitializeCriticalSection(FLock);
  FCapacity := ACapacity;
  FTokens := ACapacity;
  FRefillPerSec := ARefillPerSec;
  FLastTick := GetTickCount64;
end;

destructor TRateLimiter.Destroy;
begin
  DeleteCriticalSection(FLock);
  inherited;
end;

procedure TRateLimiter.Refill;
begin
  var LNow := GetTickCount64;
  if LNow > FLastTick then
  begin
    FTokens := Min(FCapacity, FTokens + (LNow - FLastTick) / 1000.0 * FRefillPerSec);
    FLastTick := LNow;
  end;
end;

function TRateLimiter.TryAcquire(ATokens: Integer): Boolean;
begin
  if ATokens < 1 then
    ATokens := 1;

  EnterCriticalSection(FLock);
  try
    Refill;
    Result := FTokens >= ATokens;
    if Result then
      FTokens := FTokens - ATokens;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TRateLimiter.TryAcquire(ATokens: Integer; ATimeoutMs: Cardinal): Boolean;
begin
  if ATokens < 1 then
    ATokens := 1;

  { 주의: 통 크기보다 많은 토큰은 영영 모이지 않는다 — 기다리면 무한 대기 Acquire 가 끝나지 않았다. 바로 실패한다. }
  if ATokens > FCapacity then
    Exit(False);

  var LDeadline := GetTickCount64 + ATimeoutMs;
  if ATimeoutMs = INFINITE then
    LDeadline := High(UInt64);   // Acquire 무한 대기 — ~49일 가동 후 조기 타임아웃 방지
  repeat
    var LWaitMs: Int64;
    EnterCriticalSection(FLock);
    try
      Refill;
      if FTokens >= ATokens then
      begin
        FTokens := FTokens - ATokens;
        Exit(True);
      end;
      if FRefillPerSec > 0 then
        LWaitMs := Ceil((ATokens - FTokens) / FRefillPerSec * 1000)
      else
        LWaitMs := High(Integer);
    finally
      LeaveCriticalSection(FLock);
    end;

    var LNow := GetTickCount64;

    { INFINITE 대기 시 LDeadline=High(UInt64) 를 Int64 로 캐스트하면 -1 이 되어 LRemain 이 음수가 되고
      LWaitMs 가 1ms 로 클램프돼 busy-spin 이 된다 — 무한 대기에서는 데드라인 체크·LRemain 클램프를 건너뛴다. }
    if ATimeoutMs <> INFINITE then
    begin
      if LNow >= LDeadline then
        Exit(False);

      var LRemain: Int64 := Int64(LDeadline) - Int64(LNow);
      if LWaitMs > LRemain then
        LWaitMs := LRemain;
    end;

    if LWaitMs < 1 then
      LWaitMs := 1;

    if LWaitMs > CRateLimiterPollCapMs then
      LWaitMs := CRateLimiterPollCapMs;   // 폴링 상한(refill 추정 오차 보정)

    Sleep(Cardinal(LWaitMs));
  until False;
end;

procedure TRateLimiter.Acquire(ATokens: Integer);
begin
  // 통 크기를 넘는 요청은 받을 수 없다 — 받지 못한 채 돌아가면 호출자는 받은 줄 안다.
  if ATokens > FCapacity then
    raise EArgumentOutOfRangeException.Create(SArgumentOutOfRange);

  TryAcquire(ATokens, INFINITE);
end;
{$ENDREGION}

{$REGION 'TDebouncer'}
constructor TDebouncer.Create(ADelayMs: Cardinal; const AAction: TProc);
begin
  inherited Create;

  InitializeCriticalSection(FLock);
  FDelayMs := ADelayMs;
  FAction := AAction;
  FTimer := nil;
end;

destructor TDebouncer.Destroy;
begin
  Cancel;

  { 주의: 도는 콜백이 끝날 때까지 기다린다 — Fire 가 실행 전에 FTimer 를 비워 Cancel 의 Remove 가 기다리지 않으므로,
    액션이 도는 사이 해제하면 지운 임계 구역과 클로저를 콜백이 계속 썼다. 콜백 안에서 스스로 해제하면 기다리지 않는다. }
  while True do
  begin
    EnterCriticalSection(FLock);
    var LFiring := FFiringThread;
    LeaveCriticalSection(FLock);
    if (LFiring = 0) or (LFiring = GetCurrentThreadId) then
      Break;
    Sleep(1);
  end;

  DeleteCriticalSection(FLock);

  inherited;
end;

{ 주의: System.TimerQueue.Remove 는 DeleteTimerQueueTimer(INVALID_HANDLE_VALUE) 로 진행 중
  콜백을 동기 대기한다. 따라서 FLock 을 쥔 채 Remove 를 호출하면, 콜백(Fire)이 FLock 을
  기다리는 사이 Remove 가 콜백을 기다려 데드락. → FTimer 를 락 안에서 떼어내(LOld) 비운 뒤,
  Remove 는 반드시 락 밖에서 호출한다. Once(콜백 대기 없음)는 락 안 호출 무방. }

procedure TDebouncer.Fire;
begin
  EnterCriticalSection(FLock);
  try
    FTimer := nil;
    FFiringThread := GetCurrentThreadId;
  finally
    LeaveCriticalSection(FLock);
  end;

  try
    if Assigned(FAction) then
      FAction();
  finally
    EnterCriticalSection(FLock);
    try
      FFiringThread := 0;
    finally
      LeaveCriticalSection(FLock);
    end;
  end;
end;

procedure TDebouncer.Trigger;
var
  LOld: PTimer;
begin
  EnterCriticalSection(FLock);
  try
    LOld := FTimer;
    FTimer := nil;
  finally
    LeaveCriticalSection(FLock);
  end;

  if LOld <> nil then
    TTimerQueue.Remove(LOld);   // 락 밖 — 콜백 대기해도 데드락 없음

  EnterCriticalSection(FLock);
  try
    FTimer := TTimerQueue.Once(FDelayMs, procedure begin Fire; end);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TDebouncer.Cancel;
var
  LOld: PTimer;
begin
  EnterCriticalSection(FLock);
  try
    LOld := FTimer;
    FTimer := nil;
  finally
    LeaveCriticalSection(FLock);
  end;

  if LOld <> nil then
    TTimerQueue.Remove(LOld);   // 락 밖
end;

procedure TDebouncer.Flush;
var
  LOld: PTimer;
begin
  EnterCriticalSection(FLock);
  try
    LOld := FTimer;
    FTimer := nil;
  finally
    LeaveCriticalSection(FLock);
  end;

  if LOld <> nil then
  begin
    TTimerQueue.Remove(LOld);   // 락 밖
    if Assigned(FAction) then
      FAction();
  end;
end;
{$ENDREGION}

{$REGION 'TThrottler'}
constructor TThrottler.Create(AIntervalMs: Cardinal; const AAction: TProc);
begin
  inherited Create;

  InitializeCriticalSection(FLock);
  FIntervalMs := AIntervalMs;
  FAction := AAction;
  FLastTick := 0;
  FHasFired := False;
end;

destructor TThrottler.Destroy;
begin
  DeleteCriticalSection(FLock);

  inherited;
end;

procedure TThrottler.Trigger;
var
  LFire: Boolean;
begin
  EnterCriticalSection(FLock);
  try
    var LNow := GetTickCount64;
    LFire := (not FHasFired) or (LNow - FLastTick >= FIntervalMs);
    if LFire then
    begin
      FHasFired := True;
      FLastTick := LNow;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;

  if LFire and Assigned(FAction) then
    FAction();
end;
{$ENDREGION}


{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ResilienceResStrings: array[0..1] of TResStringItem;

initialization
  ResilienceResStrings[0].Res := @SRetryUnreachable; ResilienceResStrings[0].Name := 'SRetryUnreachable';
  ResilienceResStrings[1].Res := @SCircuitBreakerOpen; ResilienceResStrings[1].Name := 'SCircuitBreakerOpen';
  RegisterLangStrings('System.Resilience', ResilienceResStrings);
  IsMultiThread := True;   // 동시 사용 + Debounce 타이머 스레드 콜백 대비(Delphi MM 락 보장)

finalization
  UnregisterLangStrings(ResilienceResStrings);

end.
