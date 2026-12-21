/// <summary>
///   캐시 프리미티브 — TCache&lt;K,V&gt;(O(1) LRU 용량제한 + 선택 TTL 만료, lazy+수동 Sweep),
///     TMemoize(함수 결과 캐싱). 락 기반(TRTLCriticalSection).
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
  /// <summary>캐시 생성 시 음수 용량을 지정하면 발생하는 예외.</summary>
  ECacheError = class(Exception);

  /// <summary>
  ///   LRU 용량제한 + TTL 만료 통합 캐시. 스레드안전.
  /// </summary>
  TCache<K, V> = class
  strict private
    type
      TNode = class
        Key: K;
        Value: V;
        ExpiryTick: UInt64;     // 0 = 무만료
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

    function  DoGet(const AKey: K; out AValue: V): Boolean;       // 락 보유 중
    procedure DoPut(const AKey: K; const AValue: V; ATtlMs: Cardinal);   // 락 보유 중
    procedure EvictNode(ANode: TNode);
    function  IsExpired(ANode: TNode): Boolean;
    procedure MoveToFront(ANode: TNode);
    procedure PushFront(ANode: TNode);
    procedure Unlink(ANode: TNode);
  public
    /// <summary>
    ///   생성. ACapacity 0=무제한, ADefaultTtlMs 0=무만료.
    /// </summary>
    constructor Create(ACapacity: Integer = 0; ADefaultTtlMs: Cardinal = 0);
    destructor Destroy; override;

    /// <summary>캐시에 저장된 모든 항목 제거.</summary>
    procedure Clear;
    /// <summary>
    ///   존재 여부(만료면 제거 후 false). LRU 순서는 갱신하지 않음(존재 probe) —
    ///     접근+최근성 갱신이 필요하면 TryGet 사용.
    /// </summary>
    function  ContainsKey(const AKey: K): Boolean;
    /// <summary>만료됐지만 아직 제거되지 않은 항목을 포함해 캐시에 남아 있는 항목 수 반환.</summary>
    function  Count: Integer;
    /// <summary>
    ///   없으면 factory 로 생성·삽입 후 반환(원자, 락 보유 중). 있으면 기존 값.
    ///     factory 는 동일 캐시 인스턴스에 재진입 호출 금지(재귀 락으로 factory 가 중복 실행됨).
    /// </summary>
    function GetOrAdd(const AKey: K; const AFactory: TFunc<K, V>): V;
    /// <summary>
    ///   저장(기본 TTL).
    /// </summary>
    procedure Put(const AKey: K; const AValue: V); overload;
    /// <summary>
    ///   저장(항목별 TTL, 0=무만료).
    /// </summary>
    procedure Put(const AKey: K; const AValue: V; ATtlMs: Cardinal); overload;
    /// <summary>
    ///   제거. 없으면 false.
    /// </summary>
    function  Remove(const AKey: K): Boolean;
    /// <summary>
    ///   만료 항목 일괄 제거(수동).
    /// </summary>
    procedure Sweep;
    /// <summary>
    ///   조회. 만료면 제거 후 false. 히트 시 MRU 로 이동.
    /// </summary>
    function  TryGet(const AKey: K; out AValue: V): Boolean;

    /// <summary>캐시에 저장할 수 있는 최대 항목 수. 0이면 무제한.</summary>
    property Capacity: Integer read FCapacity;
  end;

  /// <summary>
  ///   함수 메모이제이션. Wrap 은 결과를 캐싱하는 새 함수를 반환한다.
  /// </summary>
  TMemoize = class
    /// <summary>
    ///   함수를 메모이즈한 새 함수 반환. 반환 클로저가 내부 캐시를 refcount 소유
    ///     (클로저 해제 시 캐시 자동 해제 — 수동 Free 불요).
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
  SCRegisterResStrings('System.Cache', CacheResStrings);
  IsMultiThread := True;   // 동시 사용 대비(Delphi MM 락 보장)

finalization
  SCUnregisterResStrings(CacheResStrings);

end.
