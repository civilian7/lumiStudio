/// <summary>
///   스마트포인터/RAII 프리미티브 — Delphi RTL 의 결정적 수명 관리 결핍 보완.
///     TScopeGuard(finally를 값으로) / TOwned&lt;T&gt;(unique 소유, 이동의미) /
///     IShared&lt;T&gt;(refcount 공유) / TLazy&lt;T&gt;(스레드안전 지연초기화).
///     ScopeGuard/Owned/Lazy = Custom Managed Record, Shared = 인터페이스(원자 refcount).
///     계약: Owned/ScopeGuard 는 복사 대신 이동(원본 비움). Lazy 는 무소유(지연-계산 전용).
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
  ///   스코프 종료 시(루틴 단위) 등록한 익명 프로시저를 실행하는 RAII 가드.
  /// </summary>
  TScopeGuard = record
  private
    FProc: TProc;
  public
    class operator Assign(var ADest: TScopeGuard; const [ref] ASrc: TScopeGuard);
    class operator Finalize(var ADest: TScopeGuard);
    class operator Initialize(out ADest: TScopeGuard);

    /// <summary>
    ///   가드 생성. AProc 는 스코프 종료 시 1회 실행(Dismiss 안 한 경우).
    /// </summary>
    class function Create(const AProc: TProc): TScopeGuard; static;

    /// <summary>
    ///   가드 취소 — 종료 시 실행 안 함.
    /// </summary>
    procedure Dismiss;
  end;

  /// <summary>
  ///   단일 소유 스마트포인터(unique_ptr). 스코프 종료 시 자동 해제.
  ///     복사는 이동의미(B:=A 시 A 비움). 기본 Free, 선택적 deleter.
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
    ///   객체를 소유하는 Owned 생성(기본 Free).
    /// </summary>
    class function Create(AObj: T): TOwned<T>; overload; static;
    /// <summary>
    ///   객체를 소유하는 Owned 생성(커스텀 deleter).
    /// </summary>
    class function Create(AObj: T; const ADeleter: TProc<T>): TOwned<T>; overload; static;
    /// <summary>
    ///   소유권 포기 — 객체 반환 후 내부 비움(해제 안 함, 등록된 deleter 도 함께 파기). 호출자가 이후 책임.
    /// </summary>
    function Release: T;
    /// <summary>
    ///   기존 객체 해제 후 새 객체 인수.
    /// </summary>
    procedure Reset(AObj: T);

    /// <summary>소유권 이전 없이 현재 소유한 객체 참조 반환(비어 있으면 nil).</summary>
    property Value: T read FObj;
  end;

  /// <summary>
  ///   공유 소유 스마트포인터(shared_ptr) 인터페이스. 마지막 참조 해제 시 객체 해제.
  /// </summary>
  IShared<T: class> = interface
    /// <summary>
    ///   보유 객체.
    /// </summary>
    function Value: T;
  end;

  /// <summary>
  ///   IShared 백킹 구현(원자 refcount 는 TInterfacedObject 제공).
  /// </summary>
  TSharedObj<T: class> = class(TInterfacedObject, IShared<T>)
  private
    FObj: T;
    FDeleter: TProc<T>;
  public
    constructor Create(AObj: T; const ADeleter: TProc<T>);
    destructor Destroy; override;

    /// <summary>공유 소유권 추가 없이 보유 객체 참조 반환.</summary>
    function Value: T;
  end;

  /// <summary>
  ///   IShared 팩토리(네임스페이스 전용 레코드 — 인스턴스 없음).
  /// </summary>
  TShared<T: class> = record
    /// <summary>
    ///   공유 소유 생성(기본 Free).
    /// </summary>
    class function Make(AObj: T): IShared<T>; overload; static;
    /// <summary>
    ///   공유 소유 생성(커스텀 deleter).
    /// </summary>
    class function Make(AObj: T; const ADeleter: TProc<T>): IShared<T>; overload; static;
  end;

  /// <summary>
  ///   스레드안전 지연초기화. 최초 Value 접근 시 factory 를 1회만 실행한다.
  ///     무소유(class T 를 해제하지 않음) — 소유 지연은 TLazy&lt;IShared&lt;T&gt;&gt; 조합.
  /// </summary>
  /// <remarks>
  ///   참조/필드로만 보유할 것. 초기화 전 복사 시 각 사본이 factory 를 독립 실행할 수 있다(복사 의미 미정의).
  /// </remarks>
  TLazy<T> = record
  private
    FState: Integer;            // 0 미초기화 / 1 초기화중 / 2 완료
    FValue: T;
    FFactory: TFunc<T>;
    function GetValue: T;
  public
    /// <summary>
    ///   지연 객체 생성(아직 factory 미실행).
    /// </summary>
    class function Create(const AFactory: TFunc<T>): TLazy<T>; static;
    /// <summary>
    ///   이미 초기화됐는지.
    /// </summary>
    function HasValue: Boolean;

    /// <summary>미초기화 상태에서 factory 실행. 성공한 결과를 저장해 이후 접근에도 반환.</summary>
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
