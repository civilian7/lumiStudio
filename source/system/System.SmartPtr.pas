/// <summary>
///   Smart pointer / RAII primitives, filling in the deterministic lifetime management missing from the Delphi RTL.
///     TScopeGuard (finally as a value) / TOwned&lt;T&gt; (unique ownership, move semantics) /
///     IShared&lt;T&gt; (shared by refcount) / TLazy&lt;T&gt; (thread-safe lazy initialization).
///     ScopeGuard/Owned/Lazy = Custom Managed Record, Shared = interface (atomic refcount).
///     Contract: Owned/ScopeGuard move instead of copying (the source is emptied). Lazy owns nothing
///     (deferred computation only).
/// </summary>
unit System.SmartPtr;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>
  ///   RAII guard that runs the registered anonymous procedure when the scope ends (per routine).
  /// </summary>
  TScopeGuard = record
  private
    FProc: TProc;
  public
    class operator Assign(var ADest: TScopeGuard; const [ref] ASrc: TScopeGuard);
    class operator Finalize(var ADest: TScopeGuard);
    class operator Initialize(out ADest: TScopeGuard);

    /// <summary>
    ///   Creates the guard. AProc runs once when the scope ends (unless Dismiss was called).
    /// </summary>
    class function Create(const AProc: TProc): TScopeGuard; static;

    /// <summary>
    ///   Cancels the guard: nothing runs at the end.
    /// </summary>
    procedure Dismiss;
  end;

  /// <summary>
  ///   Single-owner smart pointer (unique_ptr). Frees automatically when the scope ends.
  ///     Copying has move semantics (B:=A empties A). Free by default, optional deleter.
  /// </summary>
  TOwned<T: class> = record
  private
    FObj: T;
    FDeleter: TProc<T>;

    procedure DoDispose;
  public
    class operator Initialize(out ADest: TOwned<T>);
    class operator Finalize(var ADest: TOwned<T>);
    class operator Assign(var ADest: TOwned<T>; const [ref] ASrc: TOwned<T>);
    class operator Implicit(const A: TOwned<T>): T;

    /// <summary>
    ///   Creates an Owned that owns the object (Free by default).
    /// </summary>
    class function Create(AObj: T): TOwned<T>; overload; static;
    /// <summary>
    ///   Creates an Owned that owns the object (custom deleter).
    /// </summary>
    class function Create(AObj: T; const ADeleter: TProc<T>): TOwned<T>; overload; static;
    /// <summary>
    ///   Gives up ownership: returns the object and empties itself (does not free it; a registered deleter is
    ///   discarded too). The caller is responsible from then on.
    /// </summary>
    function Release: T;
    /// <summary>
    ///   Frees the existing object, then takes over the new one.
    /// </summary>
    procedure Reset(AObj: T);

    /// <summary>Returns a reference to the currently owned object without transferring ownership (nil if empty).</summary>
    property Value: T read FObj;
  end;

  /// <summary>
  ///   Shared-ownership smart pointer (shared_ptr) interface. The object is freed when the last reference is released.
  /// </summary>
  IShared<T: class> = interface
    /// <summary>
    ///   The held object.
    /// </summary>
    function Value: T;
  end;

  /// <summary>
  ///   Backing implementation of IShared (TInterfacedObject provides the atomic refcount).
  /// </summary>
  TSharedObj<T: class> = class(TInterfacedObject, IShared<T>)
  private
    FObj: T;
    FDeleter: TProc<T>;
  public
    constructor Create(AObj: T; const ADeleter: TProc<T>);
    destructor Destroy; override;

    /// <summary>Returns a reference to the held object without adding shared ownership.</summary>
    function Value: T;
  end;

  /// <summary>
  ///   IShared factory (a record used only as a namespace; no instances).
  /// </summary>
  TShared<T: class> = record
    /// <summary>
    ///   Creates shared ownership (Free by default).
    /// </summary>
    class function Make(AObj: T): IShared<T>; overload; static;
    /// <summary>
    ///   Creates shared ownership (custom deleter).
    /// </summary>
    class function Make(AObj: T; const ADeleter: TProc<T>): IShared<T>; overload; static;
  end;

  /// <summary>
  ///   Thread-safe lazy initialization. Runs the factory only once, on the first access to Value.
  ///     Owns nothing (does not free a class T); for lazy ownership combine as TLazy&lt;IShared&lt;T&gt;&gt;.
  /// </summary>
  /// <remarks>
  ///   Hold it only by reference or as a field. If copied before initialization, each copy may run the factory
  ///   independently (copy semantics are undefined).
  /// </remarks>
  TLazy<T> = record
  private
    FState: Integer;            // 0 uninitialized / 1 initializing / 2 done
    FValue: T;
    FFactory: TFunc<T>;
    function GetValue: T;
  public
    /// <summary>
    ///   Creates the lazy object (the factory has not run yet).
    /// </summary>
    class function Create(const AFactory: TFunc<T>): TLazy<T>; static;
    /// <summary>
    ///   Whether it has already been initialized.
    /// </summary>
    function HasValue: Boolean;

    /// <summary>Runs the factory if not initialized. Stores a successful result and returns it on later accesses
/// too.</summary>
    property Value: T read GetValue;
  end;

implementation

{$REGION 'TScopeGuard'}
class operator TScopeGuard.Initialize(out ADest: TScopeGuard);
begin
  ADest.FProc := nil;
end;

class operator TScopeGuard.Finalize(var ADest: TScopeGuard);
begin
  if Assigned(ADest.FProc) then
    ADest.FProc();
end;

class operator TScopeGuard.Assign(var ADest: TScopeGuard; const [ref] ASrc: TScopeGuard);
begin
  if @ADest = @ASrc then
    Exit;

  // 이동(steal): Dest 기존 해제 → 소유권 이전(raw copy, AddRef 없음) → Src nil(Release 없음)
  // 주의: 덮이는 쪽의 정리는 지금 돌린다 — 버리면 그 정리(파일 닫기·잠금 풀기)가 영영 돌지 않았다.
  if Assigned(ADest.FProc) then
    ADest.FProc();
  ADest.FProc := nil;                          // 기존 Dest Release
  PPointer(@ADest.FProc)^ := PPointer(@ASrc.FProc)^;   // raw 이전
  PPointer(@ASrc.FProc)^ := nil;               // Src 비움(Release 없음)
end;

class function TScopeGuard.Create(const AProc: TProc): TScopeGuard;
begin
  { 주의: 컴파일러는 대입받을 변수를 Result 로 바로 넘긴다(Assign 연산자를 거치지 않는다) — 가드 변수에 새 가드를
    다시 대입하면서 쥐던 정리를 그대로 덮으면 앞의 정리가 영영 돌지 않았다. 지금 돌리고 바꾼다. }
  if Assigned(Result.FProc) then
    Result.FProc();
  Result.FProc := AProc;
end;

procedure TScopeGuard.Dismiss;
begin
  FProc := nil;
end;
{$ENDREGION}

{$REGION 'TOwned<T>'}
procedure TOwned<T>.DoDispose;
begin
  if FObj <> nil then
  begin
    if Assigned(FDeleter) then
      FDeleter(FObj)
    else
      FObj.Free;
    FObj := nil;
  end;
end;

class operator TOwned<T>.Initialize(out ADest: TOwned<T>);
begin
  ADest.FObj := nil;
  ADest.FDeleter := nil;
end;

class operator TOwned<T>.Finalize(var ADest: TOwned<T>);
begin
  ADest.DoDispose;
end;

class operator TOwned<T>.Assign(var ADest: TOwned<T>; const [ref] ASrc: TOwned<T>);
begin
  if @ADest = @ASrc then
    Exit;

  ADest.DoDispose;                       // Dest 기존 객체 해제(DoDispose 는 FObj 만 처리, FDeleter 는 미처리)
  // 이동(steal): FObj = class ref(무관리) raw 이전 / FDeleter = 관리형 TProc<T>
  PPointer(@ADest.FObj)^ := PPointer(@ASrc.FObj)^;         // raw 이전(class ref — 관리 없음)
  PPointer(@ASrc.FObj)^ := nil;                            // Src 비움
  ADest.FDeleter := nil;                                   // Dest 기존 FDeleter 관리해제(정상 nil 대입)
  PPointer(@ADest.FDeleter)^ := PPointer(@ASrc.FDeleter)^; // raw 이전(AddRef 없음)
  PPointer(@ASrc.FDeleter)^ := nil;                        // Src 비움(Release 없음)
end;

class operator TOwned<T>.Implicit(const A: TOwned<T>): T;
begin
  Result := A.FObj;
end;

class function TOwned<T>.Create(AObj: T): TOwned<T>;
begin
  { 주의: 대입받을 변수가 Result 로 바로 온다(Assign 을 거치지 않는다) — 쥐던 객체를 먼저 놓지 않으면
    X := Create(A); X := Create(B) 에서 A 가 샜다. 같은 객체를 다시 받으면 놓지 않는다. }
  if Result.FObj <> AObj then
    Result.DoDispose;
  Result.FObj := AObj;
  Result.FDeleter := nil;
end;

class function TOwned<T>.Create(AObj: T; const ADeleter: TProc<T>): TOwned<T>;
begin
  // 위와 같다.
  if Result.FObj <> AObj then
    Result.DoDispose;
  Result.FObj := AObj;
  Result.FDeleter := ADeleter;
end;

function TOwned<T>.Release: T;
begin
  Result := FObj;
  FObj := nil;
  FDeleter := nil;
end;

procedure TOwned<T>.Reset(AObj: T);
begin
  if AObj = FObj then
    Exit;

  DoDispose;
  // 새 객체는 맡긴 자리가 다르다 — 옛 삭제기를 남기면 평범한 객체가 그 삭제기로 지워졌다.
  FDeleter := nil;
  FObj := AObj;
end;
{$ENDREGION}

{$REGION 'TSharedObj<T> / TShared<T>'}
constructor TSharedObj<T>.Create(AObj: T; const ADeleter: TProc<T>);
begin
  inherited Create;

  FObj := AObj;
  FDeleter := ADeleter;
end;

destructor TSharedObj<T>.Destroy;
begin
  if FObj <> nil then
  begin
    if Assigned(FDeleter) then
      FDeleter(FObj)
    else
      FObj.Free;
    FObj := nil;
  end;

  inherited;
end;

function TSharedObj<T>.Value: T;
begin
  Result := FObj;
end;

class function TShared<T>.Make(AObj: T): IShared<T>;
begin
  Result := TSharedObj<T>.Create(AObj, nil);
end;

class function TShared<T>.Make(AObj: T; const ADeleter: TProc<T>): IShared<T>;
begin
  Result := TSharedObj<T>.Create(AObj, ADeleter);
end;
{$ENDREGION}

{$REGION 'TLazy<T>'}
class function TLazy<T>.Create(const AFactory: TFunc<T>): TLazy<T>;
begin
  Result.FState := 0;
  Result.FFactory := AFactory;
end;

function TLazy<T>.GetValue: T;
begin
  while True do
  begin
    if AtomicCmpExchange(FState, 1, 0) = 0 then
    begin
      // 승자: factory 1회 실행 후 완료 표시(AtomicExchange 가 store 가시성 보장)
      try
        FValue := FFactory();
      except
        // 팩토리 예외: 상태를 0 으로 되돌려 이후/대기 스레드가 재시도할 수 있게 하고 재발생.
        // (0 으로 두지 않으면 FState=1 로 고정돼 모든 호출이 영구 스핀한다)
        AtomicExchange(FState, 0);
        raise;
      end;

      FFactory := nil;                 // 팩토리 클로저+캡처 변수 해제(초기화 후 불요; 패자는 FValue 만 읽음)
      AtomicExchange(FState, 2);
      Break;
    end
    else
    begin
      // 패자: 완료(2) 대기. 승자가 실패해 0 으로 되돌리면 재경쟁한다.
      var LState := AtomicCmpExchange(FState, 2, 2);
      if LState = 2 then
      begin
        Break;
      end;

      if LState = 0 then
      begin
        Continue;   // 승자 실패 → 다시 승자 경쟁 시도
      end;

      TThread.Yield;
    end;
  end;

  // AtomicCmpExchange 는 전체 메모리 펜스 → FValue 읽기 전 순서 보장
  Result := FValue;
end;

function TLazy<T>.HasValue: Boolean;
begin
  Result := AtomicCmpExchange(FState, 2, 2) = 2;
end;
{$ENDREGION}

end.
