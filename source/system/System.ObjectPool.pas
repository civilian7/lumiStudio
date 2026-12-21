/// <summary>
///   범용 스레드 안전 오브젝트 풀. 자주 생성/해제되는 객체를 재사용해 할당 오버헤드를 줄인다.
///     팩토리(TFunc&lt;T&gt;)로 생성하고 reset 콜백으로 재사용 전 상태를 정리한다.
///     명시적 Return 과 RAII 핸들(Rent/IPooled) 둘 다 제공.
///     락은 TRTLCriticalSection(System.ThreadPoolExt 일관). 콜백은 전부 락 밖 호출 → 재진입/데드락 회피.
///     계약: IPooled 핸들은 자신을 발급한 풀보다 먼저 해제되어야 한다(풀이 더 오래 살 것).
/// </summary>
unit System.ObjectPool;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SObjectPoolFactoryRequired = 'TObjectPool: AFactory 필수';

const
  { in the interface: the generic methods use it, and FPC compiles their
    specializations in the units that use them, which do not see this unit's
    implementation }
  CDefaultPoolCapacity = 8;   // FItems 초기 용량

type
  /// <summary>
  ///   풀에서 빌린 객체의 RAII 핸들. 참조 해제 시 자동으로 풀에 반환된다.
  /// </summary>
  IPooled<T: class> = interface
    /// <summary>
    ///   풀 반환을 포기하고 객체 소유권을 호출자에게 넘긴다(풀에서 영구 이탈).
    ///     Detach 후에도 Item 은 유효하며, 호출자가 해당 객체의 해제를 책임진다.
    /// </summary>
    procedure Detach;
    /// <summary>
    ///   빌린 객체.
    /// </summary>
    function  Item: T;
  end;

  /// <summary>
  ///   IPooled 구현. 반환 동작은 생성 시 받은 클로저(풀.Return 캡처)로 수행.
  /// </summary>
  TPooledHandle<T: class> = class(TInterfacedObject, IPooled<T>)
  strict private
    FDetached: Boolean;
    FItem: T;
    FReturnProc: TProc<T>;
  public
    constructor Create(const AReturnProc: TProc<T>; AItem: T);
    destructor Destroy; override;

    /// <summary>핸들 해제 시 객체를 풀에 자동으로 반환하지 않도록 하고, 객체 해제 책임을 호출자에게 넘긴다.</summary>
    procedure Detach;
    /// <summary>핸들 생성 시 받은 객체를 돌려준다. Detach 후에도 같은 객체 참조를 반환한다.</summary>
    function  Item: T;
  end;

  /// <summary>
  ///   범용 스레드 안전 오브젝트 풀.
  /// </summary>
  TObjectPool<T: class> = class
  strict private
    FCount: Integer;
    FFactory: TFunc<T>;
    FItems: TArray<T>;
    FLock: TRTLCriticalSection;
    FMaxSize: Integer;
    FReset: TProc<T>;

    FOnDestroy: TProc<T>;

    procedure DisposeItem(AItem: T);
    function  GetCount: Integer;
    function  TryStore(AItem: T): Boolean;
  public
    /// <summary>
    ///   풀 생성.
    /// </summary>
    /// <param name="AFactory">
    ///   빈 풀에서 새 객체를 만드는 팩토리(필수).
    /// </param>
    /// <param name="AReset">
    ///   Return 시 객체 상태를 정리하는 콜백(nil이면 생략).
    /// </param>
    /// <param name="AOnDestroy">
    ///   상한 초과/Clear/Destroy 시 객체 해제 훅(nil이면 T.Free).
    /// </param>
    /// <param name="AMaxSize">
    ///   보관 상한. 0이면 무제한.
    /// </param>
    constructor Create(const AFactory: TFunc<T>; const AReset: TProc<T> = nil; const AOnDestroy: TProc<T> = nil; AMaxSize: Integer = 0);
    destructor Destroy; override;

    /// <summary>
    ///   객체를 빌린다. 보관분이 없으면 팩토리로 생성.
    /// </summary>
    function  Acquire: T;
    /// <summary>
    ///   보관 중인 객체를 전부 해제(풀 객체 자체는 유지).
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   N개를 미리 생성해 보관(상한까지).
    /// </summary>
    procedure Prewarm(ACount: Integer);
    /// <summary>
    ///   RAII 핸들로 빌린다. 핸들 해제 시 자동 Return.
    /// </summary>
    function  Rent: IPooled<T>;
    /// <summary>
    ///   객체를 반환한다. 상한 초과면 해제, 아니면 reset 후 보관.
    /// </summary>
    procedure Return(AItem: T);

    /// <summary>
    ///   현재 보관 중인 객체 수(스냅샷).
    /// </summary>
    property Count: Integer read GetCount;
    /// <summary>
    ///   보관 상한(0=무제한).
    /// </summary>
    property MaxSize: Integer read FMaxSize;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}


{$REGION 'TPooledHandle<T>'}

constructor TPooledHandle<T>.Create(const AReturnProc: TProc<T>; AItem: T);
begin
  inherited Create;

  FReturnProc := AReturnProc;
  FItem := AItem;
end;

destructor TPooledHandle<T>.Destroy;
begin
  if (not FDetached) and Assigned(FReturnProc) and (FItem <> nil) then
    FReturnProc(FItem);

  inherited;
end;

function TPooledHandle<T>.Item: T;
begin
  Result := FItem;
end;

procedure TPooledHandle<T>.Detach;
begin
  FDetached := True;
end;

{$ENDREGION}

{$REGION 'TObjectPool<T>'}

constructor TObjectPool<T>.Create(const AFactory: TFunc<T>; const AReset: TProc<T>; const AOnDestroy: TProc<T>; AMaxSize: Integer);
begin
  inherited Create;

  if not Assigned(AFactory) then
    raise EArgumentNilException.Create(SRes(@SObjectPoolFactoryRequired));

  FFactory := AFactory;
  FReset := AReset;
  FOnDestroy := AOnDestroy;
  FMaxSize := AMaxSize;
  InitCriticalSection(FLock);
end;

destructor TObjectPool<T>.Destroy;
begin
  Clear;
  DoneCriticalSection(FLock);

  inherited;
end;

procedure TObjectPool<T>.DisposeItem(AItem: T);
begin
  if AItem = nil then
    Exit;

  if Assigned(FOnDestroy) then
    FOnDestroy(AItem)
  else
    AItem.Free;
end;

function TObjectPool<T>.GetCount: Integer;
begin
  EnterCriticalSection(FLock);
  try
    Result := FCount;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TObjectPool<T>.TryStore(AItem: T): Boolean;
begin
  if AItem = nil then
    Exit(False);

  EnterCriticalSection(FLock);
  try
    Result := (FMaxSize = 0) or (FCount < FMaxSize);
    if Result then
    begin
      if FCount >= Length(FItems) then
      begin
        var LNewCap := Length(FItems) * 2;
        if LNewCap = 0 then
          LNewCap := CDefaultPoolCapacity;

        if (FMaxSize > 0) and (LNewCap > FMaxSize) then
          LNewCap := FMaxSize;
        SetLength(FItems, LNewCap);
      end;

      FItems[FCount] := AItem;
      Inc(FCount);
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TObjectPool<T>.Acquire: T;
begin
  Result := nil;

  EnterCriticalSection(FLock);
  try
    if FCount > 0 then
    begin
      Dec(FCount);
      Result := FItems[FCount];
      FItems[FCount] := nil;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;

  if Result = nil then
    Result := FFactory();
end;

procedure TObjectPool<T>.Return(AItem: T);
begin
  if AItem = nil then
    Exit;

  try
    if Assigned(FReset) then
      FReset(AItem);
  except
    DisposeItem(AItem);   // reset 예외 시 누수 방지: 해제 후 재전파(호출자가 소유권을 이미 넘김)
    raise;
  end;

  if not TryStore(AItem) then
    DisposeItem(AItem);
end;

function TObjectPool<T>.Rent: IPooled<T>;
begin
  var LItem := Acquire;
  Result := TPooledHandle<T>.Create(
    procedure(AReturned: T)
    begin
      Self.Return(AReturned);
    end,
    LItem
  );
end;

procedure TObjectPool<T>.Prewarm(ACount: Integer);
begin
  for var I := 1 to ACount do
  begin
    var LItem := FFactory();   // 락 밖 생성. 동시 Prewarm 시 상한 초과분은 TryStore=False → 즉시 해제(무해)
    if not TryStore(LItem) then
    begin
      DisposeItem(LItem);
      Break;
    end;
  end;
end;

procedure TObjectPool<T>.Clear;
var
  LDrained: TArray<T>;
  LN: Integer;
begin
  EnterCriticalSection(FLock);
  try
    LDrained := FItems;
    LN := FCount;
    FItems := nil;
    FCount := 0;
  finally
    LeaveCriticalSection(FLock);
  end;

  for var I := 0 to LN - 1 do
    DisposeItem(LDrained[I]);
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ObjectPoolResStrings: array[0..0] of TResStringItem;

initialization
  ObjectPoolResStrings[0].Res := @SObjectPoolFactoryRequired; ObjectPoolResStrings[0].Name := 'SObjectPoolFactoryRequired';
  SCRegisterResStrings('System.ObjectPool', ObjectPoolResStrings);

finalization
  SCUnregisterResStrings(ObjectPoolResStrings);

end.
