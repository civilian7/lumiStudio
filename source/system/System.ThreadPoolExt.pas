/// <summary>
///   범용 스레드 풀 — Windows Thread Pool API(kernel32, Vista+) 래퍼.
///     작업 항목(Submit) / 타이머(Schedule) / 핸들 대기(RegisterWait) / 겹친 I/O(CreateIo).
///     커스텀 풀(min/max 스레드) 또는 프로세스 기본 풀(QueueWork). 외부 의존 없음.
///     콜백은 익명 메서드로 전달되며 예외는 풀 스레드에서 격리됨.
///     주의: IPoolTimer/Wait/Io 는 해당 TThreadPoolExt 보다 먼저 해제(Free)할 것.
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
  ///   대기 콜백. ASignaled=True(핸들 시그널) / False(타임아웃).
  /// </summary>
  TWaitProc = reference to procedure(ASignaled: Boolean);
  /// <summary>
  ///   I/O 완료 콜백. AOverlapped=OVERLAPPED*, AIoResult=Win32 오류(0=성공).
  /// </summary>
  TIoProc = reference to procedure(AOverlapped: Pointer; AIoResult: Cardinal; ABytes: NativeUInt);

  /// <summary>
  ///   타이머 핸들. 해제 시 자동 취소.
  /// </summary>
  IPoolTimer = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A01}']
    /// <summary>타이머를 정지해 새 콜백 예약 중지.</summary>
    /// <remarks>주의: 이미 큐에 들어간 콜백은 취소 후에도 실행될 수 있음.</remarks>
    procedure Cancel;
  end;
  // 주의: 타이머·대기·IO 핸들의 마지막 참조를 그 콜백 안에서 놓지 않는다 — 해제가 진행 중인 콜백을 기다리므로
  //   (WaitForThreadpool*Callbacks) 콜백이 자기 자신을 기다려 멈춘다. 콜백에서는 Cancel 만 부른다.

  /// <summary>
  ///   대기 핸들.
  /// </summary>
  IPoolWait = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A02}']
    /// <summary>핸들 시그널 또는 타임아웃 대기 해제.</summary>
    /// <remarks>주의: 이미 큐에 들어간 콜백은 취소 후에도 실행될 수 있음.</remarks>
    procedure Cancel;
  end;

  /// <summary>
  ///   I/O 바인딩 핸들. 각 겹친 I/O 전에 StartIo 호출 필수.
  /// </summary>
  IPoolIo = interface
    ['{4F7B2A10-1C3D-4E55-9A21-7C0E5B9D1A03}']
    /// <summary>각 겹친 I/O 요청 직전에 스레드 풀에 완료 알림 등록.</summary>
    procedure StartIo;     // 겹친 ReadFile/WriteFile 직전
    /// <summary>완료 알림이 오지 않는 겹친 I/O의 StartIo 등록 취소.</summary>
    /// <remarks>주의: ERROR_IO_PENDING이면 I/O가 진행 중이므로 등록을 유지할 것.</remarks>
    procedure CancelIo;    // 동기 실패 시 StartIo 취소
  end;

  /// <summary>
  ///   범용 스레드 풀.
  /// </summary>
  TThreadPoolExt = class
  strict private
    FEnviron: Pointer;     // ^TTpCallbackEnviron
    FIdle: THandle;        // manual-reset event(작업 0이면 시그널)
    FLock: TRTLCriticalSection;
    FOutstanding: Integer;
    FPool: Pointer;
  private
    procedure DecOutstanding;
    procedure IncOutstanding;   // 유닛 레벨 콜백에서 접근(비-strict)
  public
    /// <summary>
    ///   커스텀 풀 생성. 0=시스템 기본값.
    /// </summary>
    constructor Create(AMaxThreads: Integer = 0; AMinThreads: Integer = 0);
    destructor Destroy; override;

    /// <summary>
    ///   겹친 I/O 핸들을 풀에 바인딩. 완료 시 AOnComplete 콜백.
    /// </summary>
    function  CreateIo(AHandle: THandle; const AOnComplete: TIoProc): IPoolIo;
    /// <summary>
    ///   프로세스 기본 풀에 즉시 작업 post(풀 객체 불요).
    /// </summary>
    class procedure QueueWork(const AWork: TProc); static;
    /// <summary>
    ///   AHandle 시그널(또는 타임아웃) 시 1회 콜백. INFINITE=무한대기.
    /// </summary>
    function  RegisterWait(AHandle: THandle; const AProc: TWaitProc; ATimeoutMs: Cardinal = INFINITE): IPoolWait;
    /// <summary>
    ///   타이머. ADelayMs 후 실행, APeriodMs>0 이면 주기 반복. 반환 핸들로 취소.
    /// </summary>
    /// <remarks>반환된 IPoolTimer 를 반드시 변수에 보관해야 타이머가 유지된다. 결과를 버리면
    ///   참조카운트가 즉시 0 이 되어 TPoolTimer.Destroy 가 타이머를 곧바로 취소한다.</remarks>
    function  Schedule(const AWork: TProc; ADelayMs: Cardinal; APeriodMs: Cardinal = 0): IPoolTimer;
    /// <summary>
    ///   작업 항목을 풀에 post(fire-and-forget). 예외는 격리.
    /// </summary>
    procedure Submit(const AWork: TProc);
    /// <summary>
    ///   현재 submit 된 작업 항목이 모두 끝날 때까지 대기(타이머/대기/IO 제외).
    /// </summary>
    /// <remarks>주의: 이 풀의 작업 항목 안에서 부르면 자기 자신을 기다려 멈춘다. 풀 해제(Destroy)도 WaitAll 을 부르므로 같다.</remarks>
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
