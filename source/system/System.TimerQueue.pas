/// <summary>
///   Lightweight timer based on the Win32 TimerQueue. A singleton, usable just by declaring it.
/// </summary>
/// <remarks>
///   The callback runs on a Win32 thread pool thread.
///   If VCL access is needed, use TThread.Queue inside the callback.
///
///   Warning: this unit turns on <c>System.IsMultiThread</c> the moment it is loaded. Those thread pool threads do
///   not go through <c>BeginThread</c>, so the RTL does not set the flag for them, while the callback body touches the
///   Delphi heap. With the flag off, FastMM skips locking and hands out the same block to the main thread at the same
///   time: the heap gets corrupted. The user of the unit has nothing to do.
///
///   var LTimer := TTimerQueue.New(1000,
///     procedure begin TThread.Queue(nil, procedure begin DoUIWork; end); end);
///   ...
///   TTimerQueue.Remove(LTimer);
/// </remarks>
unit System.TimerQueue;

interface

{$IFDEF MSWINDOWS}

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  TTimerProc = reference to procedure;
  TTimerMethod = procedure of object;

  PTimer = ^TQueuedTimer;
  /// <summary>Record that holds the Win32 handle, unique identifier, repeat interval and callback of one
/// timer.</summary>
  TQueuedTimer = record
    Handle: THandle;
    Id: Int64;            { unique identifier: prevents removing the wrong timer when an address is reused (ABA) }
    Interval: Cardinal;
    Proc: TTimerProc;
    Method: TTimerMethod;
  end;

  /// <summary>
  ///   Win32 TimerQueue wrapper. Used directly through class methods.
  /// </summary>
  TTimerQueue = class
  strict private
    type
      TTimerList = class(TList<PTimer>)
      protected
        procedure Notify(const Item: PTimer; Action: TCollectionNotification); override;
      end;

    class var
      FHandle: THandle;
      FLock: TCriticalSection;
      FTimers: TTimerList;
      FNextId: Int64;

    class constructor Create;
    class destructor Destroy;

    class function DoNew(ATimer: PTimer; ADueTime: Cardinal): PTimer;
  public
    { internal (one-shot auto-remove): removes only when address and Id both match (ABA defense). }
    /// <summary>Removes the timer only when both the registered timer's address and identifier match (for automatic
/// cleanup of one-shot timers).</summary>
    /// <remarks>If the timer handle is not set yet, the removal is retried on the main thread.</remarks>
    class procedure RemoveIfId(ATimer: PTimer; AId: Int64);
    /// <summary>
    ///   Creates a repeating timer (anonymous method).
    /// </summary>
    /// <param name="AInterval">
    ///   Repeat interval (ms)
    /// </param>
    /// <param name="ADueTime">
    ///   Wait before the first run (ms, 0 means immediately)
    /// </param>
    class function New(AInterval: Cardinal; AProc: TTimerProc; ADueTime: Cardinal = 0): PTimer; overload;

    /// <summary>
    ///   Creates a repeating timer (of object method).
    /// </summary>
    class function New(AInterval: Cardinal; AMethod: TTimerMethod; ADueTime: Cardinal = 0): PTimer; overload;

    /// <summary>
    ///   One-shot timer (runs once after ADelay ms).
    /// </summary>
    class function Once(ADelay: Cardinal; AProc: TTimerProc): PTimer;

    /// <summary>Number of registered timers (finished one-shot timers are reclaimed and drop out).</summary>
    class function Count: Integer;

    /// <summary>
    ///   Removes a timer. Waits until a running callback finishes.
    /// </summary>
    class procedure Remove(var ATimer: PTimer);

    /// <summary>
    ///   Changes the timer interval.
    /// </summary>
    class procedure SetInterval(ATimer: PTimer; AInterval: Cardinal);

    /// <summary>Handle of the Win32 timer queue shared by all timers.</summary>
    class property Handle: THandle read FHandle;
  end;

{$ELSE}

{ 리눅스: 스케줄러 스레드 하나가 때를 재고, 콜백은 스레드 풀에서 돈다. 계약은 Windows 판과 같다. }
uses
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections;

type
  TTimerProc = reference to procedure;
  TTimerMethod = procedure of object;

  PTimer = ^TQueuedTimer;
  TQueuedTimer = record
    Id: Int64;
    Interval: Cardinal;
    Proc: TTimerProc;
    Method: TTimerMethod;
    Due: UInt64;          { GetTickCount64 of the next firing }
    Refs: Integer;        { the list, each callback on its way, a waiting Remove: the last one frees }
    Running: Integer;
    Removed: Boolean;
  end;

  TTimerQueue = class
  strict private
    class var
      FLock: TCriticalSection;
      FTimers: TList<PTimer>;
      FWake: TEvent;
      FScheduler: TThread;
      FStopping: Boolean;
      FNextId: Int64;

    class constructor Create;
    class destructor Destroy;

    class function  Add(AInterval: Cardinal; AProc: TTimerProc; AMethod: TTimerMethod; ADueTime: Cardinal): PTimer;
    class procedure Fire(ATimer: PTimer);
    class procedure Post(ATimer: PTimer);
    class procedure Release(ATimer: PTimer);
    class procedure Schedule;
  public
    class function New(AInterval: Cardinal; AProc: TTimerProc; ADueTime: Cardinal = 0): PTimer; overload;
    class function New(AInterval: Cardinal; AMethod: TTimerMethod; ADueTime: Cardinal = 0): PTimer; overload;
    class function Once(ADelay: Cardinal; AProc: TTimerProc): PTimer;
    class function Count: Integer;
    class procedure Remove(var ATimer: PTimer);
    class procedure SetInterval(ATimer: PTimer; AInterval: Cardinal);
  end;

{$ENDIF}

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  System.Async,
  System.Utils;
{$ELSE}
  System.Threading;
{$ENDIF}
{$ENDREGION}

{$IFDEF MSWINDOWS}

{ ---- Win32 콜백 (스레드풀 스레드에서 호출) ---- }

{ 일회성 타이머의 회수 — 시스템 스레드 풀에서 돈다.
  주의: 전에는 메인 스레드에 맡겼다(TThread.ForceQueue). 메인 스레드가 그 큐를 비우지 않는 프로그램(서비스·콘솔
  서버)에서는 일회성 타이머마다 레코드·Win32 타이머·클로저가 남았다 — 소켓의 보내기 속도 제한이 보낼 때마다
  하나씩 만든다. 콜백 스레드 자신은 못 한다(자기 콜백이 끝나기를 기다리는 삭제라 교착). }
type
  PTimerReclaim = ^TTimerReclaim;
  TTimerReclaim = record
    Timer: PTimer;
    Id: Int64;
  end;

function ReclaimTimer(AContext: Pointer): Cardinal; stdcall;
begin
  Result := 0;
  var LReclaim := PTimerReclaim(AContext);
  try
    TTimerQueue.RemoveIfId(LReclaim.Timer, LReclaim.Id);
  except
    on E: Exception do
      ODS('[TimerQueue] reclaim error: %s', [E.Message]);
  end;

  Dispose(LReclaim);
end;

procedure PostReclaim(ATimer: PTimer; AId: Int64);
begin
  var LReclaim: PTimerReclaim;
  New(LReclaim);
  LReclaim.Timer := ATimer;
  LReclaim.Id := AId;
  if not QueueUserWorkItem(@ReclaimTimer, LReclaim, WT_EXECUTEDEFAULT) then
    Dispose(LReclaim);
end;

procedure TimerCallback(ATimer: PTimer; ATimerOrWaitFired: ByteBool); stdcall;
begin
  if not Assigned(ATimer) then
    Exit;

  try
    if Assigned(ATimer.Proc) then
      ATimer.Proc()
    else
    if Assigned(ATimer.Method) then
      ATimer.Method();
  except
    on E: Exception do
      ODS('[TimerQueue] timer proc error: %s', [E.Message]);
  end;

  { 일회성(Interval=0) 타이머는 fire 후 자동 정리 — 그렇지 않으면 PTimer 와
    캡처된 클로저가 프로세스 수명만큼 누수된다. 콜백 스레드에서 직접 Remove 하면
    DeleteTimerQueueTimer(INVALID_HANDLE_VALUE) 가 자기 콜백 완료를 기다려
    데드락이므로, 메인 스레드로 마샬링해 제거한다. }
  if ATimer.Interval = 0 then
  begin
    { post 시점 Id 캡처 — 실행 시 주소 재사용(ABA)이면 Id 불일치로 스킵 }
    PostReclaim(ATimer, ATimer.Id);
  end;
end;

{$REGION 'TTimerQueue'}

procedure TTimerQueue.TTimerList.Notify(const Item: PTimer; Action: TCollectionNotification);
begin
  inherited;

  if (Action = cnRemoved) and Assigned(Item) then
  begin
    Item.Proc := nil;
    Item.Method := nil;
    Dispose(Item);
  end;
end;

class constructor TTimerQueue.Create;
begin
  FHandle := CreateTimerQueue;
  FTimers := TTimerList.Create;
  FLock := TCriticalSection.Create;
end;

class destructor TTimerQueue.Destroy;
begin
  { INVALID_HANDLE_VALUE: 모든 콜백 완료까지 블로킹 대기 → 댕글링 방지 }
  if FHandle <> 0 then
    DeleteTimerQueueEx(FHandle, INVALID_HANDLE_VALUE);

  FHandle := 0;

  FreeAndNil(FTimers);
  FreeAndNil(FLock);
end;

class function TTimerQueue.Count: Integer;
begin
  Result := 0;
  if FLock = nil then
    Exit;

  FLock.Enter;
  try
    Result := FTimers.Count;
  finally
    FLock.Leave;
  end;
end;

class function TTimerQueue.DoNew(ATimer: PTimer; ADueTime: Cardinal): PTimer;
begin
  if not Assigned(ATimer) then
    Exit(nil);

  ATimer.Id := TInterlocked.Increment(FNextId);   { ABA 방어용 고유 식별자 }

  { 타이머 생성 전에 먼저 등록한다 — 0-due 일회성 타이머는 CreateTimerQueueTimer 반환 전/직후
    콜백이 발화해 auto-remove(RemoveIfId)를 큐잉하는데, 그때 아직 미등록이면 Contains=False 로
    회수 실패 → PTimer·OS 타이머 누수(Q-2). 생성 실패 시 되돌린다. }
  FLock.Enter;
  try
    FTimers.Add(ATimer);
  finally
    FLock.Leave;
  end;

  if CreateTimerQueueTimer(ATimer.Handle, FHandle, @TimerCallback, ATimer, ADueTime, ATimer.Interval, 0) then
  begin
    Result := ATimer;
  end
  else
  begin
    FLock.Enter;
    try
      FTimers.Extract(ATimer);   { cnExtracted — Notify 의 Dispose 회피(아래서 직접 해제) }
    finally
      FLock.Leave;
    end;
    Dispose(ATimer);
    Result := nil;
  end;
end;

class function TTimerQueue.New(AInterval: Cardinal; AProc: TTimerProc; ADueTime: Cardinal): PTimer;
var
  LTimer: PTimer;
begin
  System.New(LTimer);
  LTimer.Handle := 0;
  LTimer.Interval := AInterval;
  LTimer.Proc := AProc;
  LTimer.Method := nil;
  Result := DoNew(LTimer, ADueTime);
end;

class function TTimerQueue.New(AInterval: Cardinal; AMethod: TTimerMethod; ADueTime: Cardinal): PTimer;
var
  LTimer: PTimer;
begin
  System.New(LTimer);
  LTimer.Handle := 0;
  LTimer.Interval := AInterval;
  LTimer.Proc := nil;
  LTimer.Method := AMethod;
  Result := DoNew(LTimer, ADueTime);
end;

class function TTimerQueue.Once(ADelay: Cardinal; AProc: TTimerProc): PTimer;
var
  LTimer: PTimer;
begin
  System.New(LTimer);
  LTimer.Handle := 0;
  LTimer.Interval := 0; { Period=0: 일회성 }
  LTimer.Proc := AProc;
  LTimer.Method := nil;
  Result := DoNew(LTimer, ADelay);
end;

class procedure TTimerQueue.Remove(var ATimer: PTimer);
var
  LHandle: THandle;
  LFound: Boolean;
begin
  // LFound=False 면 아래에서 조기 Exit 하므로 이 초기값은 실제로 사용되지 않음(W1036 억제).
  LHandle := 0;

  if not Assigned(ATimer) then
    Exit;

  { 종료 후 방어 — 클래스 소멸자가 FLock/FTimers 를 해제한 뒤 지연 실행되는 posted Remove 가
    nil 역참조하지 않게(Q-3). }
  if FLock = nil then
    Exit;

  { 멱등성 보장 — 일회성 타이머의 자동 제거(TimerCallback)와 호출자의 명시적
    Remove 가 같은 PTimer 를 두고 경합할 수 있다. 락 안에서 FTimers 에 아직
    존재하는지 확인하고, 존재할 때만(레코드가 살아있음이 보장될 때만) Handle 을
    읽는다 — 해제된 레코드 역참조를 차단. }
  { 단일 승자 claim — 락 안에서 Extract 로 리스트에서 즉시 뺀다(Extract 는 cnExtracted 라 Dispose
    안 됨). 두 번째 remover(일회성 auto-remove 등)는 Contains=False 를 보고 물러난다. 이로써
    긴 블로킹 DeleteTimerQueueTimer 대기 창에서 같은 핸들을 이중 삭제하는 문제를 닫는다. }
  FLock.Enter;
  try
    LFound := FTimers.Contains(ATimer);
    if LFound then
    begin
      LHandle := ATimer.Handle;
      FTimers.Extract(ATimer);
    end;
  finally
    FLock.Leave;
  end;

  if not LFound then
  begin
    ATimer := nil;
    Exit;
  end;

  { 콜백 완료 대기는 Lock 밖에서 — Lock 안 블로킹 시 콜백 내 재진입으로 데드락. }
  DeleteTimerQueueTimer(FHandle, LHandle, INVALID_HANDLE_VALUE);

  ATimer.Proc := nil;
  ATimer.Method := nil;
  Dispose(ATimer);   { Extract 로 뺐으므로 여기서 직접 해제 }
  ATimer := nil;
end;

class procedure TTimerQueue.RemoveIfId(ATimer: PTimer; AId: Int64);
begin
  { 일회성 auto-remove 전용 — 주소가 재사용됐을 수 있어(ABA), 리스트에 있고 Id 가 일치할 때만
    제거한다. Id 불일치면 다른(재사용된) 타이머이므로 건드리지 않는다. }
  if not Assigned(ATimer) then
    Exit;

  var LHandle: THandle := 0;
  var LMatch := False;
  var LPending := False;
  if FLock = nil then
    Exit;

  FLock.Enter;
  try
    if FTimers.Contains(ATimer) and (ATimer.Id = AId) then
    begin
      { 0-due 일회성 타이머 선등록 창(T1): CreateTimerQueueTimer 가 out-param(Handle)을 기록하기
        전에 콜백이 발화해 이 auto-remove 가 앞질러 도착할 수 있다. Handle=0 이면 아직 생성 중이므로
        여기서 Extract/Dispose 하면, 곧이어 API 가 해제된 레코드에 Handle 을 기록해 힙이 손상된다.
        제거를 보류하고 재큐잉해, 등록 스레드가 Handle 을 기록한 뒤 정상 회수하도록 물러난다. }
      if ATimer.Handle = 0 then
      begin
        LPending := True;
      end
      else
      begin
        LHandle := ATimer.Handle;
        FTimers.Extract(ATimer);
        LMatch := True;
      end;
    end;
  finally
    FLock.Leave;
  end;

  if LPending then
  begin
    { Handle 기록 후 재시도 — 생성 성공 시 Handle<>0, 생성 실패 시 등록 스레드가 이미 Extract 하여
      Contains=False 로 물러나므로(무한 재큐잉 없음) 회수는 유한하다. }
    Sleep(0);
    PostReclaim(ATimer, AId);
    Exit;
  end;

  if not LMatch then
    Exit;

  DeleteTimerQueueTimer(FHandle, LHandle, INVALID_HANDLE_VALUE);
  ATimer.Proc := nil;
  ATimer.Method := nil;
  Dispose(ATimer);
end;

class procedure TTimerQueue.SetInterval(ATimer: PTimer; AInterval: Cardinal);
begin
  if not Assigned(ATimer) then
    Exit;

  { 종료 후 방어 — 클래스 소멸자가 FLock/FTimers 를 해제한 뒤 지연 호출되면 nil 역참조가 되므로,
    Remove/RemoveIfId 와 동일한 가드를 둔다(비대칭 제거). }
  if FLock = nil then
    Exit;

  FLock.Enter;
  try
    { Remove 와 동일하게 FTimers 에 아직 존재할 때만 Handle 을 역참조 — 다른 스레드가 이미
      Remove/Dispose 한 dangling PTimer 를 역참조하는 UAF 를 방지. }
    if FTimers.Contains(ATimer) then
    begin
      ChangeTimerQueueTimer(FHandle, ATimer.Handle, 0, AInterval);
      ATimer.Interval := AInterval;
    end;
  finally
    FLock.Leave;
  end;
end;

{$ELSE}

{ System.Utils' ODS needs Windows units: its trace, in debug builds only as there, on stderr }
procedure ODS(const AFmt: string; const AArgs: array of const);
begin
{$IFDEF DEBUG}
  WriteLn(ErrOutput, Format(AFmt, AArgs));
{$ENDIF}
end;

{ the timer whose callback this thread is in: its Remove must not wait for itself }
threadvar
  CurrentTimer: Pointer;

{$REGION 'TTimerQueue'}

class constructor TTimerQueue.Create;
begin
  FLock := TCriticalSection.Create;
  FTimers := TList<PTimer>.Create;
  FWake := TEvent.Create(nil, False, False, '');
end;

class destructor TTimerQueue.Destroy;
begin
  if Assigned(FScheduler) then
  begin
    FStopping := True;
    FWake.SetEvent;
    FScheduler.WaitFor;
    FreeAndNil(FScheduler);
  end;
  while Count > 0 do
  begin
    var LTimer := FTimers[0];
    Remove(LTimer);
  end;
  FreeAndNil(FTimers);
  FreeAndNil(FWake);
  FreeAndNil(FLock);
end;

class function TTimerQueue.Add(AInterval: Cardinal; AProc: TTimerProc; AMethod: TTimerMethod; ADueTime: Cardinal): PTimer;
begin
  System.New(Result);
  Result.Interval := AInterval;
  Result.Proc := AProc;
  Result.Method := AMethod;
  Result.Due := GetTickCount64 + ADueTime;
  Result.Refs := 1;
  Result.Running := 0;
  Result.Removed := False;
  FLock.Enter;
  try
    Inc(FNextId);
    Result.Id := FNextId;
    FTimers.Add(Result);
    if FScheduler = nil then
    begin
      FScheduler := TThread.CreateAnonymousThread(procedure begin Schedule; end);
      FScheduler.FreeOnTerminate := False;
      FScheduler.Start;
    end;
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

class procedure TTimerQueue.Schedule;
begin
  while not FStopping do
  begin
    var LWait: Cardinal := INFINITE;
    FLock.Enter;
    try
      var LNow := GetTickCount64;
      for var I := FTimers.Count - 1 downto 0 do
      begin
        var LTimer := FTimers[I];
        { a one-shot that fired stays in the list until its callback is done }
        if LTimer.Due = High(UInt64) then
          Continue;
        if LTimer.Due <= LNow then
        begin
          Inc(LTimer.Refs);
          Post(LTimer);
          if LTimer.Interval = 0 then
            LTimer.Due := High(UInt64)
          else
            LTimer.Due := LNow + LTimer.Interval;
        end;
        if (LTimer.Due <> High(UInt64)) and (LTimer.Due - LNow < LWait) then
          LWait := LTimer.Due - LNow;
      end;
    finally
      FLock.Leave;
    end;
    FWake.WaitFor(LWait);
  end;
end;

class procedure TTimerQueue.Post(ATimer: PTimer);
begin
  { a method of its own: each callback captures its own timer, not the loop's variable }
  TTask.Run(procedure begin Fire(ATimer); end);
end;

class procedure TTimerQueue.Fire(ATimer: PTimer);
begin
  var LRun: Boolean;
  FLock.Enter;
  try
    LRun := not ATimer.Removed;
    if LRun then
      Inc(ATimer.Running);
  finally
    FLock.Leave;
  end;

  if LRun then
  begin
    var LOuter := CurrentTimer;
    CurrentTimer := ATimer;
    try
      try
        if Assigned(ATimer.Proc) then
          ATimer.Proc()
        else if Assigned(ATimer.Method) then
          ATimer.Method();
      except
        on E: Exception do
          ODS('[TimerQueue] timer proc error: %s', [E.Message]);
      end;
    finally
      CurrentTimer := LOuter;
    end;
  end;

  FLock.Enter;
  try
    if LRun then
      Dec(ATimer.Running);
    { a one-shot is gone once it has fired }
    if (ATimer.Interval = 0) and not ATimer.Removed then
    begin
      ATimer.Removed := True;
      FTimers.Remove(ATimer);
      Release(ATimer);
    end;
    Release(ATimer);
  finally
    FLock.Leave;
  end;
end;

{ under FLock }
class procedure TTimerQueue.Release(ATimer: PTimer);
begin
  Dec(ATimer.Refs);
  if ATimer.Refs = 0 then
    Dispose(ATimer);
end;

class function TTimerQueue.New(AInterval: Cardinal; AProc: TTimerProc; ADueTime: Cardinal): PTimer;
begin
  Result := Add(AInterval, AProc, nil, ADueTime);
end;

class function TTimerQueue.New(AInterval: Cardinal; AMethod: TTimerMethod; ADueTime: Cardinal): PTimer;
begin
  Result := Add(AInterval, nil, AMethod, ADueTime);
end;

class function TTimerQueue.Once(ADelay: Cardinal; AProc: TTimerProc): PTimer;
begin
  Result := Add(0, AProc, nil, ADelay);
end;

class function TTimerQueue.Count: Integer;
begin
  Result := 0;
  if FLock = nil then
    Exit;
  FLock.Enter;
  try
    Result := FTimers.Count;
  finally
    FLock.Leave;
  end;
end;

class procedure TTimerQueue.Remove(var ATimer: PTimer);
begin
  var LTimer := ATimer;
  ATimer := nil;
  if (LTimer = nil) or (FLock = nil) then
    Exit;
  FLock.Enter;
  try
    { gone already (a one-shot that fired): the pointer is not read }
    if not FTimers.Contains(LTimer) then
      Exit;
    FTimers.Remove(LTimer);
    LTimer.Removed := True;
    { the list's reference is now this caller's }
  finally
    FLock.Leave;
  end;

  if CurrentTimer <> LTimer then
    while TInterlocked.CompareExchange(LTimer.Running, 0, 0) > 0 do
      Sleep(1);

  FLock.Enter;
  try
    Release(LTimer);
  finally
    FLock.Leave;
  end;
end;

class procedure TTimerQueue.SetInterval(ATimer: PTimer; AInterval: Cardinal);
begin
  if (ATimer = nil) or (FLock = nil) then
    Exit;
  FLock.Enter;
  try
    if FTimers.Contains(ATimer) then
    begin
      ATimer.Interval := AInterval;
      ATimer.Due := GetTickCount64;
    end;
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

{$ENDIF}

{$ENDREGION}

{$IFDEF MSWINDOWS}
initialization
  { 주의: TimerCallback 은 <b>Win32 스레드풀 스레드</b>에서 온다(CreateTimerQueueTimer 가
    그렇게 부른다). 그 스레드는 BeginThread/TThread 를 거치지 않으므로 RTL 이
    IsMultiThread 를 세워 주지 않는다 — 그런데 콜백은 앱이 건 클로저/메서드를 그 스레드에서
    그대로 부르고, 일회성 타이머는 TAsync.Post 에 넘길 <b>익명 메서드 캡처 레코드</b>를
    델파이 힙에서 할당한다.
    IsMultiThread 가 False 면 FastMM 이 잠금을 통째로 건너뛰므로, 메인 스레드와 이 스레드가
    같은 블록을 동시에 받아 힙이 깨진다. 증상은 원인에서 멀리 떨어져 나온다
    (SysGetMem 안의 AV · CheckSynchronize 의 EInvalidPointer · VMT 가 0 인 갓 만든 객체).
    주의: 타이머 하나만 쓰려고 이 유닛을 들이는 앱은 스스로 스레드를 만들지 않아 플래그가
    <b>꺼진 채</b>일 가능성이 가장 높다 — 그래서 여기서 세운다
    (SCUia.Events·System.ThreadPoolExt 이 같은 까닭으로 같은 일을 한다). }
  System.IsMultiThread := True;
{$ENDIF}

end.
