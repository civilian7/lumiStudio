/// <summary>
///   General-purpose thread pool: a wrapper over the Windows Thread Pool API (kernel32, Vista+).
///     Work items (Submit) / timers (Schedule) / handle waits (RegisterWait) / overlapped I/O (CreateIo).
///     A custom pool (min/max threads) or the process default pool (QueueWork). No external dependencies.
///     Callbacks are passed as anonymous methods, and exceptions are isolated in the pool thread.
///     Warning: free IPoolTimer/Wait/Io before the TThreadPoolExt they belong to.
/// </summary>
unit System.ThreadPoolExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows;
{$ENDREGION}

resourcestring
  SCreateThreadpoolFailed = 'CreateThreadpool 실패';
  STrySubmitThreadpoolCallbackFailed = 'TrySubmitThreadpoolCallback 실패';
  SCreateThreadpoolTimerFailed = 'CreateThreadpoolTimer 실패';
  SCreateThreadpoolWaitFailed = 'CreateThreadpoolWait 실패';
  SCreateThreadpoolIoFailed = 'CreateThreadpoolIo 실패';

type
  /// <summary>
  ///   Wait callback. ASignaled=True (handle signaled) / False (timeout).
  /// </summary>
  TWaitProc = reference to procedure(ASignaled: Boolean);
  /// <summary>
  ///   I/O completion callback. AOverlapped=OVERLAPPED*, AIoResult=Win32 error (0=success).
  /// </summary>
  TIoProc = reference to procedure(AOverlapped: Pointer; AIoResult: Cardinal; ABytes: NativeUInt);

  /// <summary>
  ///   Timer handle. Cancels automatically when released.
  /// </summary>
  IPoolTimer = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A01}']
    /// <summary>Stops the timer so that no new callback is scheduled.</summary>
    /// <remarks>Warning: a callback already queued may still run after the cancel.</remarks>
    procedure Cancel;
  end;
  // Warning: do not release the last reference to a timer, wait or IO handle inside its own callback: releasing waits
  //   for running callbacks (WaitForThreadpool*Callbacks), so the callback waits for itself and hangs. In the
  //   callback only call Cancel.

  /// <summary>
  ///   Wait handle.
  /// </summary>
  IPoolWait = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A02}']
    /// <summary>Cancels the wait for the handle signal or timeout.</summary>
    /// <remarks>Warning: a callback already queued may still run after the cancel.</remarks>
    procedure Cancel;
  end;

  /// <summary>
  ///   I/O binding handle. StartIo must be called before each overlapped I/O.
  /// </summary>
  IPoolIo = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A03}']
    /// <summary>Registers the completion notification with the thread pool right before each overlapped I/O
/// request.</summary>
    procedure StartIo;     // right before an overlapped ReadFile/WriteFile
    /// <summary>Cancels the StartIo registration of an overlapped I/O that will get no completion notification.</summary>
    /// <remarks>Warning: with ERROR_IO_PENDING the I/O is in progress, so keep the registration.</remarks>
    procedure CancelIo;    // cancel StartIo on synchronous failure
  end;

  /// <summary>
  ///   General-purpose thread pool.
  /// </summary>
  TThreadPoolExt = class
  strict private
    FEnviron: Pointer;     // ^TTpCallbackEnviron
    FIdle: THandle;        // manual-reset event (signaled when there are 0 work items)
    FLock: TRTLCriticalSection;
    FOutstanding: Integer;
    FPool: Pointer;
  private
    procedure DecOutstanding;
    procedure IncOutstanding;   // accessed from unit-level callbacks (non-strict)
  public
    /// <summary>
    ///   Creates a custom pool. 0 = system default.
    /// </summary>
    constructor Create(AMaxThreads: Integer = 0; AMinThreads: Integer = 0);
    destructor Destroy; override;

    /// <summary>
    ///   Binds an overlapped I/O handle to the pool. AOnComplete is called back on completion.
    /// </summary>
    function  CreateIo(AHandle: THandle; const AOnComplete: TIoProc): IPoolIo;
    /// <summary>
    ///   Posts work immediately to the process default pool (no pool object needed).
    /// </summary>
    class procedure QueueWork(const AWork: TProc); static;
    /// <summary>
    ///   Calls back once when AHandle is signaled (or on timeout). INFINITE = wait forever.
    /// </summary>
    function  RegisterWait(AHandle: THandle; const AProc: TWaitProc; ATimeoutMs: Cardinal = INFINITE): IPoolWait;
    /// <summary>
    ///   Timer. Runs after ADelayMs, and repeats periodically if APeriodMs>0. Cancel with the returned handle.
    /// </summary>
    /// <remarks>The returned IPoolTimer must be kept in a variable for the timer to live. If the result is discarded,
    ///   the reference count becomes 0 at once and TPoolTimer.Destroy cancels the timer immediately.</remarks>
    function  Schedule(const AWork: TProc; ADelayMs: Cardinal; APeriodMs: Cardinal = 0): IPoolTimer;
    /// <summary>
    ///   Posts a work item to the pool (fire-and-forget). Exceptions are isolated.
    /// </summary>
    procedure Submit(const AWork: TProc);
    /// <summary>
    ///   Waits until all currently submitted work items have finished (timers, waits and IO excluded).
    /// </summary>
    /// <remarks>Warning: calling it inside a work item of this pool waits for itself and hangs. Freeing the pool
    /// (Destroy) calls WaitAll too, so it is the same.</remarks>
    procedure WaitAll;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Utils;
{$ENDREGION}

{$REGION 'Windows Thread Pool API (kernel32)'}

type
  TTpCallbackEnviron = record
    Version: ULONG;
    Pool: Pointer;
    CleanupGroup: Pointer;
    CleanupGroupCancelCallback: Pointer;
    RaceDll: Pointer;
    ActivationContext: Pointer;
    FinalizationCallback: Pointer;
    Flags: ULONG;
    CallbackPriority: Integer;
    Size: ULONG;
  end;
  PTpCallbackEnviron = ^TTpCallbackEnviron;

const
  TP_CALLBACK_PRIORITY_NORMAL = 1;

procedure CancelThreadpoolIo(pio: Pointer); stdcall; external kernel32;
procedure CloseThreadpool(ptpp: Pointer); stdcall; external kernel32;
procedure CloseThreadpoolIo(pio: Pointer); stdcall; external kernel32;
procedure CloseThreadpoolTimer(pti: Pointer); stdcall; external kernel32;
procedure CloseThreadpoolWait(pwa: Pointer); stdcall; external kernel32;
function  CreateThreadpool(reserved: Pointer): Pointer; stdcall; external kernel32;
function  CreateThreadpoolIo(fl: THandle; pfnio, pv, pcbe: Pointer): Pointer; stdcall; external kernel32;
function  CreateThreadpoolTimer(pfnti, pv, pcbe: Pointer): Pointer; stdcall; external kernel32;
function  CreateThreadpoolWait(pfnwa, pv, pcbe: Pointer): Pointer; stdcall; external kernel32;
procedure SetThreadpoolThreadMaximum(ptpp: Pointer; cthrdMost: DWORD); stdcall; external kernel32;
function  SetThreadpoolThreadMinimum(ptpp: Pointer; cthrdMic: DWORD): BOOL; stdcall; external kernel32;
procedure StartThreadpoolIo(pio: Pointer); stdcall; external kernel32;
procedure SetThreadpoolTimer(pti: Pointer; pftDueTime: PFileTime; msPeriod, msWindowLength: DWORD); stdcall; external kernel32;
procedure SetThreadpoolWait(pwa: Pointer; h: THandle; pftTimeout: PFileTime); stdcall; external kernel32;
function  TrySubmitThreadpoolCallback(pfns, pv, pcbe: Pointer): BOOL; stdcall; external kernel32;
procedure WaitForThreadpoolIoCallbacks(pio: Pointer; fCancelPendingCallbacks: BOOL); stdcall; external kernel32;
procedure WaitForThreadpoolTimerCallbacks(pti: Pointer; fCancelPendingCallbacks: BOOL); stdcall; external kernel32;
procedure WaitForThreadpoolWaitCallbacks(pwa: Pointer; fCancelPendingCallbacks: BOOL); stdcall; external kernel32;

procedure InitEnviron(var AEnv: TTpCallbackEnviron; APool: Pointer);
begin
  FillChar(AEnv, SizeOf(AEnv), 0);
  AEnv.Version := 3;
  AEnv.Size := SizeOf(AEnv);
  AEnv.CallbackPriority := TP_CALLBACK_PRIORITY_NORMAL;
  AEnv.Pool := APool;
end;

{ ms → 음수 상대 FILETIME(100ns 단위). 0 이면 즉시. }
procedure MsToRelFileTime(AMs: Cardinal; out AFt: TFileTime);
begin
  var LDue: Int64 := -Int64(AMs) * 10000;
  AFt.dwLowDateTime := DWORD(LDue);
  AFt.dwHighDateTime := DWORD(LDue shr 32);
end;

{$ENDREGION}

{$REGION 'Context holders'}
type
  { 작업 항목 — 콜백에서 호출 후 자체 Free }
  TWorkItem = class
    Pool: TThreadPoolExt;
    Proc: TProc;
  end;

  { 타이머/대기/IO — 인터페이스 객체. 콜백 context=Self(raw). 해제 시 콜백 대기 후 Close. }
  TPoolTimer = class(TInterfacedObject, IPoolTimer)
  public
    Handle: Pointer;
    Proc: TProc;
    Pool: TThreadPoolExt;
    procedure Cancel;
    destructor Destroy; override;
  end;

  TPoolWait = class(TInterfacedObject, IPoolWait)
  public
    Handle: Pointer;     // TP_WAIT
    Target: THandle;     // 대기 핸들
    Proc: TWaitProc;
    destructor Destroy; override;

    procedure Cancel;
  end;

  TPoolIo = class(TInterfacedObject, IPoolIo)
  public
    Handle: Pointer;     // TP_IO
    Proc: TIoProc;
    destructor Destroy; override;

    procedure StartIo;
    procedure CancelIo;
  end;

{$ENDREGION}

{$REGION 'Callbacks (stdcall)'}

procedure WorkCallback(Instance, Context: Pointer); stdcall;
var
  LItem: TWorkItem;
begin
  LItem := TWorkItem(Context);
  try
    try
      if Assigned(LItem.Proc) then
        LItem.Proc();
    except
      on E: Exception do
        ODS('[System.ThreadPoolExt] work exception: %s: %s', [E.ClassName, E.Message]);
    end;
  finally
    if LItem.Pool <> nil then
      LItem.Pool.DecOutstanding;
    LItem.Free;
  end;
end;

procedure TimerCallback(Instance, Context, Timer: Pointer); stdcall;
var
  LT: TPoolTimer;
begin
  LT := TPoolTimer(Context);
  try
    if Assigned(LT.Proc) then
      LT.Proc();
  except
    on E: Exception do
      ODS('[System.ThreadPoolExt] timer exception: %s: %s', [E.ClassName, E.Message]);
  end;
end;

procedure WaitCallback(Instance, Context, Wait: Pointer; WaitResult: ULONG); stdcall;
var
  LW: TPoolWait;
begin
  LW := TPoolWait(Context);
  try
    if Assigned(LW.Proc) then
      LW.Proc(WaitResult = WAIT_OBJECT_0);
  except
    on E: Exception do
      ODS('[System.ThreadPoolExt] wait exception: %s: %s', [E.ClassName, E.Message]);
  end;
end;

procedure IoCallback(Instance, Context, Overlapped: Pointer; IoResult: ULONG; NumberOfBytesTransferred: UIntPtr; Io: Pointer); stdcall;
var
  LIo: TPoolIo;
begin
  LIo := TPoolIo(Context);
  try
    if Assigned(LIo.Proc) then
      LIo.Proc(Overlapped, IoResult, NumberOfBytesTransferred);
  except
    on E: Exception do
      ODS('[System.ThreadPoolExt] io exception: %s: %s', [E.ClassName, E.Message]);
  end;
end;

{$ENDREGION}

{$REGION 'TPoolTimer / TPoolWait / TPoolIo'}

procedure TPoolTimer.Cancel;
begin
  if Handle <> nil then
    SetThreadpoolTimer(Handle, nil, 0, 0);   // 추가 발화 중지
end;

destructor TPoolTimer.Destroy;
begin
  if Handle <> nil then
  begin
    SetThreadpoolTimer(Handle, nil, 0, 0);
    WaitForThreadpoolTimerCallbacks(Handle, True);   // 진행/대기 콜백 종료 후 Close
    CloseThreadpoolTimer(Handle);
    Handle := nil;
  end;

  inherited;
end;

destructor TPoolWait.Destroy;
begin
  if Handle <> nil then
  begin
    SetThreadpoolWait(Handle, 0, nil);
    WaitForThreadpoolWaitCallbacks(Handle, True);
    CloseThreadpoolWait(Handle);
    Handle := nil;
  end;

  inherited;
end;

procedure TPoolWait.Cancel;
begin
  if Handle <> nil then
    SetThreadpoolWait(Handle, 0, nil);
end;

procedure TPoolIo.StartIo;
begin
  if Handle <> nil then
  begin
    StartThreadpoolIo(Handle);
  end;

end;

procedure TPoolIo.CancelIo;
begin
  if Handle <> nil then
  begin
    CancelThreadpoolIo(Handle);
  end;

end;

destructor TPoolIo.Destroy;
begin
  if Handle <> nil then
  begin
    WaitForThreadpoolIoCallbacks(Handle, True);
    CloseThreadpoolIo(Handle);
    Handle := nil;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TThreadPoolExt'}

constructor TThreadPoolExt.Create(AMaxThreads, AMinThreads: Integer);
begin
  inherited Create;

  InitializeCriticalSection(FLock);
  FIdle := CreateEvent(nil, True, True, nil);   // manual-reset, 시작=시그널(작업0)
  FPool := CreateThreadpool(nil);
  if FPool = nil then
    raise Exception.Create(SRes(@SCreateThreadpoolFailed));

  if AMaxThreads > 0 then
    SetThreadpoolThreadMaximum(FPool, AMaxThreads);

  if AMinThreads > 0 then
    SetThreadpoolThreadMinimum(FPool, AMinThreads);

  GetMem(FEnviron, SizeOf(TTpCallbackEnviron));
  InitEnviron(PTpCallbackEnviron(FEnviron)^, FPool);
end;

destructor TThreadPoolExt.Destroy;
begin
  WaitAll;   // 미완 work 대기

  { 배리어 — WaitAll 반환 후에도 마지막 DecOutstanding 이 SetEvent 를 친 뒤 아직 LeaveCriticalSection
    을 못 마쳤을 수 있다. FLock 을 한 번 잡았다 놓아 그 Leave 완료를 보장한 뒤 DeleteCriticalSection
    한다(삭제된 CS 를 워커가 Leave 하는 signal-inside-lock 레이스 차단). }
  EnterCriticalSection(FLock);
  LeaveCriticalSection(FLock);

  if FPool <> nil then
    CloseThreadpool(FPool);      // (타이머/대기/IO 는 각 인터페이스 해제 시 정리)

  if FEnviron <> nil then
    FreeMem(FEnviron);

  if FIdle <> 0 then
    CloseHandle(FIdle);

  DeleteCriticalSection(FLock);

  inherited;
end;

procedure TThreadPoolExt.IncOutstanding;
begin
  EnterCriticalSection(FLock);
  try
    Inc(FOutstanding);
    if FOutstanding = 1 then
      ResetEvent(FIdle);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TThreadPoolExt.DecOutstanding;
begin
  EnterCriticalSection(FLock);
  try
    Dec(FOutstanding);

    if FOutstanding <= 0 then
    begin
      FOutstanding := 0;
      // SetEvent 을 반드시 락 안에서 — IncOutstanding 의 ResetEvent 와 카운터에 대해 원자적으로
      // 직렬화된다. 락 밖에서 신호하면 (Dec=0 → 락 나감 → 다른 스레드 Inc=1+Reset → 뒤늦은 SetEvent)
      // 순서 반전으로 FIdle 이 outstanding>0 인데 signaled 가 되어 WaitAll 이 조기 반환한다.
      SetEvent(FIdle);
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TThreadPoolExt.Submit(const AWork: TProc);
var
  LItem: TWorkItem;
begin
  LItem := TWorkItem.Create;
  LItem.Pool := Self;
  LItem.Proc := AWork;
  IncOutstanding;
  if not TrySubmitThreadpoolCallback(@WorkCallback, LItem, FEnviron) then
  begin
    DecOutstanding;
    LItem.Free;
    raise Exception.Create(SRes(@STrySubmitThreadpoolCallbackFailed));
  end;
end;

function TThreadPoolExt.Schedule(const AWork: TProc; ADelayMs, APeriodMs: Cardinal): IPoolTimer;
var
  LT: TPoolTimer;
  LFt: TFileTime;
begin
  LT := TPoolTimer.Create;
  LT.Pool := Self;
  LT.Proc := AWork;
  LT.Handle := CreateThreadpoolTimer(@TimerCallback, LT, FEnviron);
  if LT.Handle = nil then
  begin
    LT.Free;   // 아직 인터페이스로 넘기지 않아 참조 카운트가 0 이다 — 직접 풀지 않으면 샌다.
    raise Exception.Create(SRes(@SCreateThreadpoolTimerFailed));
  end;

  Result := LT;   // 인터페이스 ref 확보(콜백 동안 생존)
  MsToRelFileTime(ADelayMs, LFt);
  SetThreadpoolTimer(LT.Handle, @LFt, APeriodMs, 0);
end;

function TThreadPoolExt.RegisterWait(AHandle: THandle; const AProc: TWaitProc;
  ATimeoutMs: Cardinal): IPoolWait;
var
  LW: TPoolWait;
  LFt: TFileTime;
  LpFt: PFileTime;
begin
  LW := TPoolWait.Create;
  LW.Proc := AProc;
  LW.Target := AHandle;
  LW.Handle := CreateThreadpoolWait(@WaitCallback, LW, FEnviron);
  if LW.Handle = nil then
  begin
    LW.Free;   // 아직 인터페이스로 넘기지 않아 참조 카운트가 0 이다 — 직접 풀지 않으면 샌다.
    raise Exception.Create(SRes(@SCreateThreadpoolWaitFailed));
  end;

  Result := LW;
  if ATimeoutMs = INFINITE then
    LpFt := nil
  else
  begin
    MsToRelFileTime(ATimeoutMs, LFt);
    LpFt := @LFt;
  end;
  SetThreadpoolWait(LW.Handle, AHandle, LpFt);
end;

function TThreadPoolExt.CreateIo(AHandle: THandle; const AOnComplete: TIoProc): IPoolIo;
var
  LIo: TPoolIo;
begin
  LIo := TPoolIo.Create;
  LIo.Proc := AOnComplete;
  LIo.Handle := CreateThreadpoolIo(AHandle, @IoCallback, LIo, FEnviron);
  if LIo.Handle = nil then
  begin
    LIo.Free;   // 아직 인터페이스로 넘기지 않아 참조 카운트가 0 이다 — 직접 풀지 않으면 샌다.
    raise Exception.Create(SRes(@SCreateThreadpoolIoFailed));
  end;

  Result := LIo;
end;

procedure TThreadPoolExt.WaitAll;
begin
  WaitForSingleObject(FIdle, INFINITE);
end;

class procedure TThreadPoolExt.QueueWork(const AWork: TProc);
var
  LItem: TWorkItem;
begin
  LItem := TWorkItem.Create;
  LItem.Pool := nil;             // 기본 풀 — 카운터 추적 안 함
  LItem.Proc := AWork;
  if not TrySubmitThreadpoolCallback(@WorkCallback, LItem, nil) then
  begin
    LItem.Free;
    raise Exception.Create(SRes(@STrySubmitThreadpoolCallbackFailed));
  end;
end;
{$ENDREGION}


{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ThreadPoolExtResStrings: array[0..4] of TResStringItem;

initialization
  ThreadPoolExtResStrings[0].Res := @SCreateThreadpoolFailed; ThreadPoolExtResStrings[0].Name := 'SCreateThreadpoolFailed';
  ThreadPoolExtResStrings[1].Res := @STrySubmitThreadpoolCallbackFailed; ThreadPoolExtResStrings[1].Name := 'STrySubmitThreadpoolCallbackFailed';
  ThreadPoolExtResStrings[2].Res := @SCreateThreadpoolTimerFailed; ThreadPoolExtResStrings[2].Name := 'SCreateThreadpoolTimerFailed';
  ThreadPoolExtResStrings[3].Res := @SCreateThreadpoolWaitFailed; ThreadPoolExtResStrings[3].Name := 'SCreateThreadpoolWaitFailed';
  ThreadPoolExtResStrings[4].Res := @SCreateThreadpoolIoFailed; ThreadPoolExtResStrings[4].Name := 'SCreateThreadpoolIoFailed';
  RegisterLangStrings('System.ThreadPoolExt', ThreadPoolExtResStrings);
  // Windows Thread Pool 콜백 스레드는 BeginThread 를 우회하므로 Delphi MM 의
  // IsMultiThread 가 자동 설정되지 않는다. 이 유닛 로드 = 멀티스레드 확정이므로
  // 여기서 강제 활성화 → 콜백 내 힙 할당의 락을 보장(Create/QueueWork 양 경로 커버).
  IsMultiThread := True;

finalization
  UnregisterLangStrings(ThreadPoolExtResStrings);

end.
