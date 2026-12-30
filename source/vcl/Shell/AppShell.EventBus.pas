/// <summary>
///   Type-based publish/subscribe event bus.
///     Subscribe to event type T with Subscribe&lt;T&gt; and publish synchronously with Publish&lt;T&gt;, and all
///     handlers of that type are called (channels isolated by type, TypeInfo key).
///     Subscribing returns an ISubscription token, released automatically by calling Cancel or when the token is
///     destroyed (RAII): prevents dangling in step with the subscriber's lifetime without separate weak-event
///     registration.
///     Thread-safe (critical section). Handlers are called outside the lock (snapshot), so subscribing, unsubscribing
///     and re-entry during publishing are safe.
/// </summary>
unit AppShell.EventBus;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  SEventBusSubscribeHandlerNil = 'Subscribe: 핸들러가 nil 입니다.';

type
  /// <summary>Exception raised when trying to subscribe to an event with a nil handler.</summary>
  EEventBusError = class(Exception);

  /// <summary>
  ///   Event receive callback (passed as const to avoid copying records).
  /// </summary>
  TEventProc<T> = reference to procedure(const AEvent: T);

  /// <summary>
  ///   Subscription token. Releasing it stops receiving events.
  /// </summary>
  ISubscription = interface
    ['{B6D2F1A0-9C3E-4D77-8E21-6A7B2C4D5E8F}']
    /// <summary>
    ///   Cancels the subscription (idempotent).
    /// </summary>
    procedure Cancel;
    /// <summary>
    ///   Whether the subscription is still valid (not released + bus alive).
    /// </summary>
    function  IsActive: Boolean;
  end;

  /// <summary>
  ///   Type-erased event handler (internal).
  /// </summary>
  IEventHandler = interface
    ['{2F8A6C14-7B3D-4E59-9A0C-1D5E7F2B4A63}']
    /// <summary>
    ///   Passes the event (pointer to T) to the handler.
    /// </summary>
    procedure Invoke(AEvent: Pointer);
  end;

  /// <summary>
  ///   Generic handler holder (internal): knows T, so it dereferences the pointer safely.
  ///     Declared in the interface to avoid E2506 (the generic method Subscribe&lt;T&gt; references it).
  /// </summary>
  TEventHandler<T> = class(TInterfacedObject, IEventHandler)
  public type
    PEvent = ^T;
  private
    FProc: TEventProc<T>;
  public
    constructor Create(const AProc: TEventProc<T>);

    /// <summary>Dereferences AEvent as a pointer to T and passes the event value to the registered callback.</summary>
    procedure Invoke(AEvent: Pointer);
  end;

  /// <summary>
  ///   Bus alive flag (shared so that a token does not touch a freed bus).
  /// </summary>
  /// <remarks>
  ///   Holds its own lock to bind the alive flag atomically with the actions depending on it (e.g. removing a
  ///   subscription from the bus). RunIfAlive rechecks aliveness while holding the lock and runs AProc only if alive,
  ///   and KillLocked is called while holding the same lock, so it is serialized with RunIfAlive (prevents
  ///   check-then-act UAF).
  /// </remarks>
  IAlive = interface
    ['{74C1E9B2-3A6F-4D08-B5E7-9C2A1F4D6B80}']
    /// <summary>Takes the lock, reads the current alive state of the bus and returns it.</summary>
    /// <remarks>Warning: the bus may be shut down right after returning, so use RunIfAlive to protect the bus access
    /// too.</remarks>
    function  Alive: Boolean;
    /// <summary>Acquires the lock that protects the bus alive state.</summary>
    procedure Enter;
    /// <summary>Sets the bus alive flag to False.</summary>
    /// <remarks>Warning: the caller must acquire the lock with Enter so that it does not overlap with the callback of
    /// RunIfAlive.</remarks>
    procedure KillLocked;
    /// <summary>Releases the alive state lock acquired with Enter.</summary>
    procedure Leave;
    /// <summary>While holding the lock, runs AProc only if the bus is alive and AProc is not nil.</summary>
    procedure RunIfAlive(const AProc: TProc);
  end;

  /// <summary>
  ///   Type-based publish/subscribe event bus.
  /// </summary>
  TEventBus = class
  strict private
    class var FInstance: TEventBus;

    class constructor Create;
    class destructor Destroy;
  private type
    TSubEntry = record
      Id: Int64;
      Handler: IEventHandler;
    end;

    { Identification of one dispatch in progress. Seq is a monotonic sequence number for barrier comparison, and ThreadId
      is the publishing thread identifier used to exclude 'own thread' entries while waiting, preventing a self-wait
      deadlock on re-entry (Cancel or Destroy inside a handler). }
    TActiveDispatch = record
      Seq: Int64;
      ThreadId: TThreadID;
    end;
  private
    FActiveDispatch: TList<TActiveDispatch>;   { list of dispatches in progress (protected by FLock): for barrier waiting }
    FAlive: IAlive;
    FChannels: TObjectDictionary<Pointer, TList<TSubEntry>>;
    FDispatchSeq: Int64;             { Monotonically increasing number given to each dispatch (protected by FLock) }
    FLock: TRTLCriticalSection;
    FNextId: Int64;

    function  CaptureDispatchBarrier: Int64;
    function  DoCount(AKey: Pointer): Integer;
    procedure DoPublish(AKey, AEvent: Pointer);
    function  DoSubscribe(AKey: Pointer; const AHandler: IEventHandler): Int64;
    function  HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
    function  NewSubscription(AKey: Pointer; AId: Int64): ISubscription;
    procedure Remove(AKey: Pointer; AId: Int64);
    procedure RemoveActiveDispatch(ASeq: Int64);
    procedure WaitDispatchBelow(ABarrier: Int64);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Clears the subscriptions of all channels.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   Publishes event type T synchronously to all subscribers.
    /// </summary>
    /// <remarks>Even if a handler raises an exception, all other handlers are called. After that the first exception is
    /// re-raised.</remarks>
    /// <param name="AEvent">
    ///   Event value to publish
    /// </param>
    procedure Publish<T>(const AEvent: T);
    /// <summary>
    ///   Subscribes to event type T.
    /// </summary>
    /// <param name="AHandler">
    ///   Event receive callback (nil not allowed)
    /// </param>
    /// <returns>
    ///   Subscription token (released on Cancel or destruction)
    /// </returns>
    function Subscribe<T>(const AHandler: TEventProc<T>): ISubscription;
    /// <summary>
    ///   Current number of subscribers of event type T.
    /// </summary>
    function SubscriberCount<T>: Integer;

    /// <summary>
    ///   Default bus shared by the process.
    /// </summary>
    class property Instance: TEventBus read FInstance;
  end;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.Lang;
{$ENDREGION}

type
  /// <summary>
  ///   버스 생존 플래그 구현.
  /// </summary>
  TAlive = class(TInterfacedObject, IAlive)
  private
    FAlive: Boolean;
    FLock: TRTLCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;

    function  Alive: Boolean;
    procedure Enter;
    procedure KillLocked;
    procedure Leave;
    procedure RunIfAlive(const AProc: TProc);
  end;

  /// <summary>
  ///   구독 토큰 구현.
  /// </summary>
  TSubscription = class(TInterfacedObject, ISubscription)
  private
    FAlive: IAlive;
    FBus: TEventBus;
    FCancelled: Boolean;
    FId: Int64;
    FKey: Pointer;
  public
    constructor Create(ABus: TEventBus; const AAlive: IAlive; AKey: Pointer; AId: Int64);
    destructor Destroy; override;

    procedure Cancel;
    function  IsActive: Boolean;
  end;

{$REGION 'TEventHandler<T>'}

constructor TEventHandler<T>.Create(const AProc: TEventProc<T>);
begin
  inherited Create;

  FProc := AProc;
end;

procedure TEventHandler<T>.Invoke(AEvent: Pointer);
begin
  FProc(PEvent(AEvent)^);
end;

{$ENDREGION}

{$REGION 'TAlive'}

constructor TAlive.Create;
begin
  inherited Create;

  FAlive := True;
  InitializeCriticalSection(FLock);
end;

destructor TAlive.Destroy;
begin
  DeleteCriticalSection(FLock);

  inherited;
end;

function TAlive.Alive: Boolean;
begin
  EnterCriticalSection(FLock);
  try
    Result := FAlive;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TAlive.Enter;
begin
  EnterCriticalSection(FLock);
end;

procedure TAlive.KillLocked;
begin
  // 호출자가 이미 Enter 로 락을 보유한 상태에서 호출해야 한다.
  FAlive := False;
end;

procedure TAlive.Leave;
begin
  LeaveCriticalSection(FLock);
end;

procedure TAlive.RunIfAlive(const AProc: TProc);
begin
  EnterCriticalSection(FLock);
  try
    if FAlive and Assigned(AProc) then
    begin
      AProc;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

{$ENDREGION}

{$REGION 'TSubscription'}
constructor TSubscription.Create(ABus: TEventBus; const AAlive: IAlive; AKey: Pointer; AId: Int64);
begin
  inherited Create;

  FBus := ABus;
  FAlive := AAlive;
  FKey := AKey;
  FId := AId;
end;

destructor TSubscription.Destroy;
begin
  Cancel;

  inherited;
end;

procedure TSubscription.Cancel;
var
  LBus: TEventBus;
  LKey: Pointer;
  LId: Int64;
  LBarrier: Int64;
  LRemoved: Boolean;
  LDrained: Boolean;
begin
  if FCancelled then
    Exit;

  FCancelled := True;
  if FAlive = nil then
    Exit;

  // 생존 확인과 Remove 를 alive 락 안에서 원자적으로 수행.
  // 버스 Destroy 는 동일 락을 보유한 채 KillLocked 를 수행하므로, Remove 실행 중에는
  // 버스가 kill 되지 않고(check-then-act UAF 방지), Kill 이 먼저 실행됐다면 이 클로저는 호출되지 않는다.
  // 여기서는 kill/제거·배리어 확정까지만 하고, 실제 정적화 대기는 alive 락 밖에서 수행한다
  // (락 보유 채 spin 하면 모든 버스 연산이 최대 대기시간만큼 스톨되므로).
  LBus := FBus;
  LKey := FKey;
  LId := FId;
  LBarrier := 0;
  LRemoved := False;
  FAlive.RunIfAlive(
    procedure
    begin
      LBus.Remove(LKey, LId);
      // 아직 alive 락 보유 중 — 이후 시작될 publish 는 이 배리어보다 큰 순번을 받으므로
      // 이 구독자를 스냅샷에 포함하지 않는다. 배리어 이하만 기다리면 충분하다.
      LBarrier := LBus.CaptureDispatchBarrier;
      LRemoved := True;
    end);

  // 버스가 이미 종료됐으면(RunIfAlive 미실행) Destroy 가 자체적으로 정적화를 책임지므로 대기 불필요.
  if not LRemoved then
    Exit;

  // Remove 이전에 스냅샷된 다른 스레드의 in-flight 디스패치가 이 구독자 핸들러를 아직 호출 중일 수 있다.
  // 배리어 이하 디스패치가 모두 끝날 때까지 대기해, 반환 후 호출자가 구독자 소유 객체를 안전 해제한다.
  // 버스 메모리(FLock/활성목록) 접근은 매 폴마다 RunIfAlive 로 감싸 Destroy(kill+해제)와 상호배제한다.
  // 버스가 종료되면 RunIfAlive 가 실행되지 않아(LDrained 유지) 대기를 종료한다(이후 정적화는 Destroy 책임).
  //
  // (E3) 콜백(디스패치) 내부에서의 Cancel 이어도 대기를 전면 생략하지 않는다 — 자기 스레드 디스패치는
  //   HasDispatchAtOrBelow 가 제외하므로 자기 자신을 기다리는 데드락은 없고, '타 스레드'의 in-flight
  //   디스패치는 여전히 기다려야 캡처된 구독자 객체가 Invoke 중 해제되는 UAF 를 막는다.
  // (E2) 상한 2000ms — 구독 핸들러가 TThread.Synchronize 로 메인에 마샬링 중인데 메인이 Cancel 하면
  //   양방향 영구 대기가 되므로, 데드라인 초과 시 격하 반환한다(영구 데드락보다 격하가 낫다).
  var LDeadline := GetTickCount64 + 2000;
  repeat
    LDrained := True;
    FAlive.RunIfAlive(
      procedure
      begin
        if LBus.HasDispatchAtOrBelow(LBarrier) then
        begin
          LDrained := False;
        end;
      end);

    if LDrained then
    begin
      Break;
    end;

    if GetTickCount64 >= LDeadline then
    begin
      Break;
    end;

    Sleep(1);
  until False;
end;

function TSubscription.IsActive: Boolean;
begin
  Result := (not FCancelled) and (FAlive <> nil) and FAlive.Alive;
end;

{$ENDREGION}

{$REGION 'TEventBus'}
class constructor TEventBus.Create;
begin
  FInstance := TEventBus.Create;
end;

class destructor TEventBus.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TEventBus.Create;
begin
  inherited Create;

  FAlive := TAlive.Create;
  FChannels := TObjectDictionary<Pointer, TList<TSubEntry>>.Create([doOwnsValues]);
  FActiveDispatch := TList<TActiveDispatch>.Create;
  InitializeCriticalSection(FLock);
end;

destructor TEventBus.Destroy;
var
  LBarrier: Int64;
begin
  if FAlive <> nil then
  begin
    // (E1) 순서가 핵심 — (1)배리어 확정 → (2)타 스레드 드레인 → (3)kill → (4)해제.
    //   발행 finally 의 부기(활성 목록에서 자기 순번 제거)가 alive 가드(RunIfAlive) 경유이므로,
    //   kill 이후엔 그 부기가 no-op 이 되어 드레인이 불가능하다. 따라서 반드시 kill '이전'에
    //   타 스레드 in-flight 디스패치를 드레인해야 한다(alive=true 인 동안 finally 가 seq 를 제거).
    LBarrier := CaptureDispatchBarrier;
    WaitDispatchBelow(LBarrier);

    // (3) 드레인 후 kill — 이후 시작되는 스냅샷/부기는 alive 가드에서 no-op 이 되어
    //   FLock/FChannels/FActiveDispatch 를 건드리지 않으므로 아래 (4) 해제가 안전하다.
    //   재진입(핸들러가 버스를 Free)이어도 자기 스레드 디스패치의 finally 는 RunIfAlive no-op 이 되어
    //   삭제된 FLock 진입·해제된 FActiveDispatch 접근 UB 가 발생하지 않는다.
    FAlive.Enter;
    try
      FAlive.KillLocked;
    finally
      FAlive.Leave;
    end;
  end;

  EnterCriticalSection(FLock);
  try
    FChannels.Free;
  finally
    LeaveCriticalSection(FLock);
  end;

  DeleteCriticalSection(FLock);
  FActiveDispatch.Free;

  inherited;
end;

procedure TEventBus.Clear;
begin
  FAlive.RunIfAlive(
    procedure
    begin
      EnterCriticalSection(FLock);
      try
        FChannels.Clear;
      finally
        LeaveCriticalSection(FLock);
      end;
    end);
end;

function TEventBus.DoCount(AKey: Pointer): Integer;
var
  LResult: Integer;
begin
  LResult := 0;
  FAlive.RunIfAlive(
    procedure
    var
      LList: TList<TSubEntry>;
    begin
      EnterCriticalSection(FLock);
      try
        if FChannels.TryGetValue(AKey, LList) then
          LResult := LList.Count;
      finally
        LeaveCriticalSection(FLock);
      end;
    end);
  Result := LResult;
end;

procedure TEventBus.DoPublish(AKey, AEvent: Pointer);
var
  LSnapshot: TArray<TSubEntry>;
  LIndex: Integer;
  LMarked: Boolean;
  LMySeq: Int64;
  LAlive: IAlive;
  LFirstError: TObject;
begin
  LMarked := False;
  LMySeq := 0;

  { alive 게이트를 로컬로 캡처 — 인터페이스 참조가 TAlive 인스턴스를 살려두므로, 핸들러 안에서
    버스가 Free 되어 Destroy 가 kill·FLock 삭제까지 마쳐도 아래 finally 의 RunIfAlive 는 안전하게
    호출되어(단지 alive=false 라 no-op) 삭제된 자원 접근을 원천 차단한다(E1). }
  LAlive := FAlive;

  { 스냅샷 채취를 alive-gate 안에서 — Destroy(kill 후 FChannels 해제·DeleteCriticalSection)
    와 직렬화해, 종료 중 publisher 가 삭제된 FLock 에 진입하거나 해제된 FChannels 를 읽는 UB 를 막는다.
    핸들러 Invoke 는 두 락 모두 밖에서(재진입/데드락 방지). }
  LAlive.RunIfAlive(
    procedure
    var
      LList: TList<TSubEntry>;
      LEntry: TActiveDispatch;
    begin
      EnterCriticalSection(FLock);
      try
        if FChannels.TryGetValue(AKey, LList) then
        begin
          LSnapshot := LList.ToArray;
          // 스냅샷과 같은 락 구간에서 이 디스패치에 순번·발행 스레드ID 를 부여하고 활성 목록에 등록 —
          // Cancel/Destroy 가 '타 스레드'의 이 디스패치(배리어 이하) 종료를 기다릴 수 있게 한다
          // (핸들러가 캡처한 구독자 객체가 Invoke 중 해제되는 UAF 방지).
          Inc(FDispatchSeq);
          LMySeq := FDispatchSeq;
          LEntry.Seq := LMySeq;
          LEntry.ThreadId := GetCurrentThreadId;
          FActiveDispatch.Add(LEntry);
          LMarked := True;
        end;
      finally
        LeaveCriticalSection(FLock);
      end;
    end);

  { 주의: 핸들러마다 따로 감싼다 — 앞 핸들러 하나가 던지면 뒤 구독자가 그 이벤트(로그아웃 등)를 받지 못해
    화면이 옛 상태로 남는다. 모두 부른 뒤 첫 예외를 다시 던져 부르는 쪽에는 실패를 알린다. }
  LFirstError := nil;
  try
    for LIndex := 0 to High(LSnapshot) do
    begin
      try
        LSnapshot[LIndex].Handler.Invoke(AEvent);
      except
        if LFirstError = nil then
          LFirstError := AcquireExceptionObject;
      end;
    end;
  finally
    if LMarked then
    begin
      // 부기(활성 목록에서 자기 순번 제거)를 alive 가드 경유로 — 핸들러 안에서 버스가 Free 되면
      // Destroy 가 kill 후 FLock/FActiveDispatch 를 해제하는데, 그 경우 RunIfAlive 가 no-op 이 되어
      // 삭제된 CS 진입·해제된 리스트 접근(UAF)을 원천 차단한다(E1).
      LAlive.RunIfAlive(
        procedure
        begin
          RemoveActiveDispatch(LMySeq);
        end);
    end;
  end;

  if LFirstError <> nil then
    raise LFirstError;
end;

function TEventBus.CaptureDispatchBarrier: Int64;
begin
  { 현재까지 발급된 마지막 디스패치 순번을 배리어로 확정. 호출 시점 이후 시작되는 디스패치는
    이 값보다 큰 순번을 받으므로, 배리어 이하만 기다리면 '지금 진행 중이던' 디스패치의 종료를 보장한다. }
  EnterCriticalSection(FLock);
  try
    Result := FDispatchSeq;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TEventBus.HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
begin
  { 배리어 이하 순번의 '타 스레드' 디스패치가 아직 활성인지 검사(FLock 보호). 자기 스레드 항목은
    제외 — 재진입(핸들러 내 Cancel/Destroy) 시 자기 자신을 기다리는 데드락을 방지한다(E3).
    자기 스레드는 지금 이 대기 코드를 실행 중이므로 자신의 디스패치를 동시에 Invoke 할 수 없어,
    제외해도 캡처 객체 UAF 위험이 없다. }
  Result := False;
  var LSelf := GetCurrentThreadId;
  EnterCriticalSection(FLock);
  try
    for var LItem in FActiveDispatch do
    begin
      if (LItem.ThreadId <> LSelf) and (LItem.Seq <= ABarrier) then
      begin
        Result := True;
        Break;
      end;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TEventBus.RemoveActiveDispatch(ASeq: Int64);
begin
  { 자기 디스패치 순번을 활성 목록에서 제거(FLock 보호). 발행 finally 에서 alive 가드(RunIfAlive)
    안으로만 호출된다 — 종료된 버스에서는 RunIfAlive 가 이 호출을 건너뛰어 삭제된 자원 접근을 막는다. }
  EnterCriticalSection(FLock);
  try
    for var LIndex := FActiveDispatch.Count - 1 downto 0 do
    begin
      if FActiveDispatch[LIndex].Seq = ASeq then
      begin
        FActiveDispatch.Delete(LIndex);
        Break;
      end;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TEventBus.WaitDispatchBelow(ABarrier: Int64);
begin
  { 타 스레드의 배리어 이하 in-flight 디스패치가 모두 끝날 때까지 대기(Destroy 전용, kill 이전에 호출).
    자기 스레드 항목은 HasDispatchAtOrBelow 가 제외하므로, 콜백 안에서의 Destroy(재진입)도 자기
    자신을 기다리지 않는다(E3 대응 — depth 전면 스킵 제거).
    (E2) 상한 2000ms — 구독 핸들러가 TThread.Synchronize 로 메인에 마샬링 중인데 메인이 Destroy 하면
    양방향 영구 대기가 되므로, 데드라인 초과 시 격하 반환한다. 격하되어도 발행 finally 부기가 alive
    가드 경유라 삭제된 자원 접근은 없고 좁은 레이스 창만 남는다. }
  var LDeadline := GetTickCount64 + 2000;
  while HasDispatchAtOrBelow(ABarrier) do
  begin
    if GetTickCount64 >= LDeadline then
    begin
      Break;
    end;

    Sleep(1);
  end;
end;

function TEventBus.DoSubscribe(AKey: Pointer; const AHandler: IEventHandler): Int64;
var
  LResult: Int64;
begin
  LResult := 0;
  { alive-gate — Destroy 와 직렬화(종료 중 FChannels 접근 UB 방지). 실패(버스 종료됨) 시 Id 0 반환. }
  FAlive.RunIfAlive(
    procedure
    var
      LList: TList<TSubEntry>;
      LEntry: TSubEntry;
    begin
      EnterCriticalSection(FLock);
      try
        if not FChannels.TryGetValue(AKey, LList) then
        begin
          LList := TList<TSubEntry>.Create;
          FChannels.Add(AKey, LList);
        end;

        Inc(FNextId);
        LResult := FNextId;
        LEntry.Id := LResult;
        LEntry.Handler := AHandler;
        LList.Add(LEntry);
      finally
        LeaveCriticalSection(FLock);
      end;
    end);
  Result := LResult;
end;

procedure TEventBus.Publish<T>(const AEvent: T);
var
  LEvent: T;
begin
  LEvent := AEvent;
  DoPublish(TypeInfo(T), @LEvent);
end;

function TEventBus.NewSubscription(AKey: Pointer; AId: Int64): ISubscription;
begin
  Result := TSubscription.Create(Self, FAlive, AKey, AId);
end;

procedure TEventBus.Remove(AKey: Pointer; AId: Int64);
var
  LList: TList<TSubEntry>;
  LIndex: Integer;
begin
  EnterCriticalSection(FLock);
  try
    if FChannels.TryGetValue(AKey, LList) then
    begin
      for LIndex := LList.Count - 1 downto 0 do
      begin
        if LList[LIndex].Id = AId then
        begin
          LList.Delete(LIndex);
          Break;
        end;
      end;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TEventBus.Subscribe<T>(const AHandler: TEventProc<T>): ISubscription;
var
  LKey: Pointer;
  LId: Int64;
begin
  if not Assigned(AHandler) then
    raise EEventBusError.Create(SRes(@SEventBusSubscribeHandlerNil));

  LKey := TypeInfo(T);
  LId := DoSubscribe(LKey, TEventHandler<T>.Create(AHandler));
  Result := NewSubscription(LKey, LId);
end;

function TEventBus.SubscriberCount<T>: Integer;
begin
  Result := DoCount(TypeInfo(T));
end;
{$ENDREGION}

var
  EventBusResStrings: array[0..0] of TResStringItem;

initialization
  EventBusResStrings[0].Res := @SEventBusSubscribeHandlerNil; EventBusResStrings[0].Name := 'SEventBusSubscribeHandlerNil';
  RegisterLangStrings('AppShell.EventBus', EventBusResStrings);

finalization
  UnregisterLangStrings(EventBusResStrings);

end.
