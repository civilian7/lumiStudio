/// <summary>
///   Cache primitives: TCache&lt;K,V&gt; (O(1) LRU capacity limit + optional TTL expiry, lazy+manual Sweep),
///     TMemoize (function result caching). Lock based (TRTLCriticalSection).
/// </summary>
unit System.Cache;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Classes,
  System.SmartPtr;
{$ENDREGION}

resourcestring
  SCacheCapacityMustBeNonNegative = 'TCache: 용량은 0(무제한) 이상이어야 함';

type
  /// <summary>Exception raised when a negative capacity is specified when creating a cache.</summary>
  ECacheError = class(Exception);

  /// <summary>
  ///   Combined LRU capacity limit + TTL expiry cache. Thread-safe.
  /// </summary>
  TCache<K, V> = class
  strict private
    type
      TNode = class
        Key: K;
        Value: V;
        ExpiryTick: UInt64;     // 0 = no expiry
        Prev: TNode;
        Next: TNode;
      end;
  strict private
    FCapacity: Integer;
    FDefaultTtlMs: Cardinal;
    FHead: TNode;             // MRU
    FLock: TRTLCriticalSection;
    FMap: TDictionary<K, TNode>;
    FTail: TNode;             // LRU

    function  DoGet(const AKey: K; out AValue: V): Boolean;       // While holding the lock
    procedure DoPut(const AKey: K; const AValue: V; ATtlMs: Cardinal);   // While holding the lock
    procedure EvictNode(ANode: TNode);
    function  IsExpired(ANode: TNode): Boolean;
    procedure MoveToFront(ANode: TNode);
    procedure PushFront(ANode: TNode);
    procedure Unlink(ANode: TNode);
  public
    /// <summary>
    ///   Creates. ACapacity 0=unlimited, ADefaultTtlMs 0=no expiry.
    /// </summary>
    constructor Create(ACapacity: Integer = 0; ADefaultTtlMs: Cardinal = 0);
    destructor Destroy; override;

    /// <summary>Removes all items stored in the cache.</summary>
    procedure Clear;
    /// <summary>
    ///   Whether it exists (if expired, removes it and returns false). Does not update the LRU order (existence probe):
    ///     use TryGet if you need access + recency update.
    /// </summary>
    function  ContainsKey(const AKey: K): Boolean;
    /// <summary>Returns the number of items left in the cache, including expired but not yet removed ones.</summary>
    function  Count: Integer;
    /// <summary>
    ///   If absent, creates with the factory, inserts and returns it (atomic, while holding the lock). If present, the existing value.
    ///     The factory must not reenter the same cache instance (the recursive lock would run the factory twice).
    /// </summary>
    function GetOrAdd(const AKey: K; const AFactory: TFunc<K, V>): V;
    /// <summary>
    ///   Stores (default TTL).
    /// </summary>
    procedure Put(const AKey: K; const AValue: V); overload;
    /// <summary>
    ///   Stores (per-item TTL, 0=no expiry).
    /// </summary>
    procedure Put(const AKey: K; const AValue: V; ATtlMs: Cardinal); overload;
    /// <summary>
    ///   Removes. false if absent.
    /// </summary>
    function  Remove(const AKey: K): Boolean;
    /// <summary>
    ///   Removes all expired items (manual).
    /// </summary>
    procedure Sweep;
    /// <summary>
    ///   Looks up. If expired, removes it and returns false. On a hit moves it to MRU.
    /// </summary>
    function  TryGet(const AKey: K; out AValue: V): Boolean;

    /// <summary>Maximum number of items that can be stored in the cache. 0 means unlimited.</summary>
    property Capacity: Integer read FCapacity;
  end;

  /// <summary>
  ///   Function memoization. Wrap returns a new function that caches results.
  /// </summary>
  TMemoize = class
    /// <summary>
    ///   Returns a new function that memoizes the function. The returned closure owns the internal cache by refcount
    ///     (the cache is freed automatically when the closure is released: no manual Free needed).
    /// </summary>
    class function Wrap<K, V>(const AFunc: TFunc<K, V>; ACapacity: Integer = 0; ADefaultTtlMs: Cardinal = 0): TFunc<K, V>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TCache<K,V>'}
constructor TCache<K, V>.Create(ACapacity: Integer; ADefaultTtlMs: Cardinal);
begin
  inherited Create;

  if ACapacity < 0 then
    raise ECacheError.Create(SRes(@SCacheCapacityMustBeNonNegative));

  InitCriticalSection(FLock);
  FMap := TDictionary<K, TNode>.Create;
  FHead := nil;
  FTail := nil;
  FCapacity := ACapacity;
  FDefaultTtlMs := ADefaultTtlMs;
end;

destructor TCache<K, V>.Destroy;
begin
  Clear;
  FMap.Free;
  DoneCriticalSection(FLock);

  inherited;
end;

function TCache<K, V>.IsExpired(ANode: TNode): Boolean;
begin
  Result := (ANode.ExpiryTick <> 0) and (TThread.GetTickCount64 >= ANode.ExpiryTick);
end;

procedure TCache<K, V>.Unlink(ANode: TNode);
begin
  if ANode.Prev <> nil then
    ANode.Prev.Next := ANode.Next
  else
    FHead := ANode.Next;

  if ANode.Next <> nil then
    ANode.Next.Prev := ANode.Prev
  else
    FTail := ANode.Prev;

  ANode.Prev := nil;
  ANode.Next := nil;
end;

procedure TCache<K, V>.PushFront(ANode: TNode);
begin
  ANode.Prev := nil;
  ANode.Next := FHead;
  if FHead <> nil then
    FHead.Prev := ANode;

  FHead := ANode;
  if FTail = nil then
    FTail := ANode;
end;

procedure TCache<K, V>.MoveToFront(ANode: TNode);
begin
  if FHead = ANode then
    Exit;

  Unlink(ANode);
  PushFront(ANode);
end;

procedure TCache<K, V>.EvictNode(ANode: TNode);
begin
  Unlink(ANode);
  FMap.Remove(ANode.Key);
  ANode.Free;
end;

function TCache<K, V>.DoGet(const AKey: K; out AValue: V): Boolean;
var
  LNode: TNode;
begin
  if not FMap.TryGetValue(AKey, LNode) then
    Exit(False);

  if IsExpired(LNode) then
  begin
    EvictNode(LNode);
    Exit(False);
  end;

  MoveToFront(LNode);
  AValue := LNode.Value;
  Result := True;
end;

procedure TCache<K, V>.DoPut(const AKey: K; const AValue: V; ATtlMs: Cardinal);
var
  LNode: TNode;
  LExpiry: UInt64;
begin
  if ATtlMs > 0 then
    LExpiry := TThread.GetTickCount64 + ATtlMs
  else
    LExpiry := 0;

  if FMap.TryGetValue(AKey, LNode) then
  begin
    LNode.Value := AValue;
    LNode.ExpiryTick := LExpiry;
    MoveToFront(LNode);
  end
  else
  begin
    LNode := TNode.Create;
    LNode.Key := AKey;
    LNode.Value := AValue;
    LNode.ExpiryTick := LExpiry;
    FMap.Add(AKey, LNode);
    PushFront(LNode);
    if (FCapacity > 0) and (FMap.Count > FCapacity) then
      EvictNode(FTail);
  end;
end;

function TCache<K, V>.TryGet(const AKey: K; out AValue: V): Boolean;
begin
  EnterCriticalSection(FLock);
  try
    Result := DoGet(AKey, AValue);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TCache<K, V>.Put(const AKey: K; const AValue: V);
begin
  Put(AKey, AValue, FDefaultTtlMs);
end;

procedure TCache<K, V>.Put(const AKey: K; const AValue: V; ATtlMs: Cardinal);
begin
  EnterCriticalSection(FLock);
  try
    DoPut(AKey, AValue, ATtlMs);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TCache<K, V>.GetOrAdd(const AKey: K; const AFactory: TFunc<K, V>): V;
begin
  EnterCriticalSection(FLock);
  try
    if not DoGet(AKey, Result) then
    begin
      Result := AFactory(AKey);
      DoPut(AKey, Result, FDefaultTtlMs);
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TCache<K, V>.Remove(const AKey: K): Boolean;
var
  LNode: TNode;
begin
  EnterCriticalSection(FLock);
  try
    Result := FMap.TryGetValue(AKey, LNode);
    if Result then
      EvictNode(LNode);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TCache<K, V>.ContainsKey(const AKey: K): Boolean;
var
  LNode: TNode;
begin
  EnterCriticalSection(FLock);
  try
    if not FMap.TryGetValue(AKey, LNode) then
      Exit(False);

    if IsExpired(LNode) then
    begin
      EvictNode(LNode);
      Exit(False);
    end;

    Result := True;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TCache<K, V>.Count: Integer;
begin
  EnterCriticalSection(FLock);
  try
    Result := FMap.Count;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TCache<K, V>.Clear;
var
  LNode: TNode;
  LNext: TNode;
begin
  EnterCriticalSection(FLock);
  try
    LNode := FHead;
    while LNode <> nil do
    begin
      LNext := LNode.Next;
      LNode.Free;
      LNode := LNext;
    end;

    FHead := nil;
    FTail := nil;
    FMap.Clear;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TCache<K, V>.Sweep;
var
  LNode: TNode;
  LNext: TNode;
begin
  EnterCriticalSection(FLock);
  try
    LNode := FHead;
    while LNode <> nil do
    begin
      LNext := LNode.Next;
      if IsExpired(LNode) then
        EvictNode(LNode);
      LNode := LNext;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;
{$ENDREGION}

{$REGION 'TMemoize'}
class function TMemoize.Wrap<K, V>(const AFunc: TFunc<K, V>; ACapacity: Integer; ADefaultTtlMs: Cardinal): TFunc<K, V>;
var
  LCacheRef: IShared<TCache<K, V>>;
begin
  LCacheRef := TShared<TCache<K, V>>.Make(TCache<K, V>.Create(ACapacity, ADefaultTtlMs));
  Result :=
    function(AKey: K): V
    begin
      Result := LCacheRef.Value.GetOrAdd(AKey, AFunc);
    end;
end;
{$ENDREGION}


{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  CacheResStrings: array[0..0] of TResStringItem;

initialization
  CacheResStrings[0].Res := @SCacheCapacityMustBeNonNegative; CacheResStrings[0].Name := 'SCacheCapacityMustBeNonNegative';
  RegisterLangStrings('System.Cache', CacheResStrings);
  IsMultiThread := True;   // 동시 사용 대비(Delphi MM 락 보장)

finalization
  UnregisterLangStrings(CacheResStrings);

end.
