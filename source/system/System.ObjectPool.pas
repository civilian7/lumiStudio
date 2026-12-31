/// <summary>
///   General thread-safe object pool. Reuses frequently created and freed objects to reduce allocation overhead.
///     Creates with a factory (TFunc&lt;T&gt;) and cleans up state before reuse with a reset callback.
///     Provides both explicit Return and an RAII handle (Rent/IPooled).
///     The lock is TRTLCriticalSection (consistent with System.ThreadPoolExt). All callbacks are called outside the
///     lock, avoiding re-entrancy and deadlock.
///     Contract: an IPooled handle must be freed before the pool that issued it (the pool must live longer).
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
  CDefaultPoolCapacity = 8;   // Initial capacity of FItems

type
  /// <summary>
  ///   RAII handle of an object borrowed from the pool. Returned to the pool automatically when references are released.
  /// </summary>
  IPooled<T: class> = interface
    /// <summary>
    ///   Gives up returning to the pool and hands object ownership to the caller (leaves the pool permanently).
    ///     Item stays valid after Detach, and the caller is responsible for freeing the object.
    /// </summary>
    procedure Detach;
    /// <summary>
    ///   The borrowed object.
    /// </summary>
    function  Item: T;
  end;

  /// <summary>
  ///   IPooled implementation. Returning is done by the closure received at creation (capturing pool.Return).
  /// </summary>
  TPooledHandle<T: class> = class(TInterfacedObject, IPooled<T>)
  strict private
    FDetached: Boolean;
    FItem: T;
    FReturnProc: TProc<T>;
  public
    constructor Create(const AReturnProc: TProc<T>; AItem: T);
    destructor Destroy; override;

    /// <summary>Stops the automatic return on release and hands responsibility for freeing the object to the caller.</summary>
    procedure Detach;
    /// <summary>Returns the object received at creation. Returns the same reference even after Detach.</summary>
    function  Item: T;
  end;

  /// <summary>
  ///   General thread-safe object pool.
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
    ///   Creates the pool.
    /// </summary>
    /// <param name="AFactory">
    ///   Factory making new objects from an empty pool (required).
    /// </param>
    /// <param name="AReset">
    ///   Callback cleaning object state on Return (skipped if nil).
    /// </param>
    /// <param name="AOnDestroy">
    ///   Object release hook on exceeding the limit, Clear or Destroy (T.Free if nil).
    /// </param>
    /// <param name="AMaxSize">
    ///   Retention limit. Unlimited if 0.
    /// </param>
    constructor Create(const AFactory: TFunc<T>; const AReset: TProc<T> = nil; const AOnDestroy: TProc<T> = nil; AMaxSize: Integer = 0);
    destructor Destroy; override;

    /// <summary>
    ///   Borrows an object. Creates with the factory if none is retained.
    /// </summary>
    function  Acquire: T;
    /// <summary>
    ///   Frees all retained objects (the pool itself stays).
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   Creates N objects in advance and retains them (up to the limit).
    /// </summary>
    procedure Prewarm(ACount: Integer);
    /// <summary>
    ///   Borrows as an RAII handle. Returns automatically when the handle is released.
    /// </summary>
    function  Rent: IPooled<T>;
    /// <summary>
    ///   Returns an object. Freed if over the limit, otherwise reset and retained.
    /// </summary>
    procedure Return(AItem: T);

    /// <summary>
    ///   Number of objects now retained (snapshot).
    /// </summary>
    property Count: Integer read GetCount;
    /// <summary>
    ///   Retention limit (0 = unlimited).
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
  RegisterLangStrings('System.ObjectPool', ObjectPoolResStrings);

finalization
  UnregisterLangStrings(ObjectPoolResStrings);

end.
