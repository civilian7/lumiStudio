{ Collections that many threads use at once.

  TList, TDictionary and THashSet take no lock: a lock in every call would cost all single-threaded code and still
  not make "if not ContainsKey(K) then Add(K, V)" or a for-in loop safe, since another thread gets in between the
  calls. The classes here hold one of those collections behind a readers/writer lock (TLightweightMREW: an SRW lock
  on Windows, a pthread rwlock on Linux) and offer what the lock-taking code around a plain collection used to do:

  - compound operations that are atomic: GetOrAdd, AddOrUpdate, TryAdd, TryRemove, TryUpdate;
  - readers that do not wait for each other (TryGetValue, ContainsKey, Count, ...);
  - for-in over a snapshot: the loop body runs without the lock, so it can neither deadlock nor see the
    collection change under it;
  - Read and Write blocks for a group of operations under one lock.

  A queue and a stack have no size limit. TConcurrentQueue also waits for an item (Take); TThreadedQueue in
  System.Generics.Collections is the one that makes producers wait when it is full.

  Code passed to GetOrAdd, AddOrUpdate, Read and Write runs under the lock: it must not use the same collection
  (the lock is not re-entrant - a deadlock) and should be short. Owning objects (doOwnsValues) is left out on
  purpose: a value one thread removes and frees may still be in another thread's hands. }
unit System.Generics.Concurrent;

{$MODE DELPHI}{$H+}
{$modeswitch functionreferences}
{$modeswitch anonymousfunctions}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Defaults,
  System.Generics.Collections;
{$ENDREGION}

type
  { for-in over a copy taken under the lock }
  TSnapshotEnumerator<T> = record
  private
    FItems: TArray<T>;
    FIndex: SizeInt;
    function GetCurrent: T; inline;
  public
    class function Create(const AItems: TArray<T>): TSnapshotEnumerator<T>; static; inline;
    function MoveNext: Boolean; inline;
    property Current: T read GetCurrent;
  end;

  { a dictionary many threads use at once; "add when missing" is one call (GetOrAdd) }
  TConcurrentDictionary<TKey, TValue> = class
  public type
    TMapProc = reference to procedure(const AMap: TDictionary<TKey, TValue>);
    TValueFactory = reference to function(const AKey: TKey): TValue;
    TValueUpdater = reference to function(const AKey: TKey; const AOldValue: TValue): TValue;
  private
    FLock: TLightweightMREW;
    FMap: TDictionary<TKey, TValue>;
    function GetCount: SizeInt;
    function GetItem(const AKey: TKey): TValue;
    procedure SetItem(const AKey: TKey; const AValue: TValue);
  public
    constructor Create; overload;
    constructor Create(const AComparer: IEqualityComparer<TKey>); overload;
    destructor Destroy; override;

    function TryGetValue(const AKey: TKey; out AValue: TValue): Boolean;
    function ContainsKey(const AKey: TKey): Boolean;
    { False: the key was there already, the dictionary is unchanged }
    function TryAdd(const AKey: TKey; const AValue: TValue): Boolean;
    procedure AddOrSetValue(const AKey: TKey; const AValue: TValue);
    function TryRemove(const AKey: TKey): Boolean; overload;
    function TryRemove(const AKey: TKey; out AValue: TValue): Boolean; overload;
    { sets ANewValue only while the key holds AExpectedValue (TValue's default equality) }
    function TryUpdate(const AKey: TKey; const ANewValue, AExpectedValue: TValue): Boolean;
    { the key's value; when there is none, AValue is added and returned }
    function GetOrAdd(const AKey: TKey; const AValue: TValue): TValue; overload;
    { the key's value; when there is none, AFactory makes it - once, under the lock - and it is added }
    function GetOrAdd(const AKey: TKey; const AFactory: TValueFactory): TValue; overload;
    { adds AAddValue, or replaces the value with AUpdater(key, old value) - under the lock; the value set }
    function AddOrUpdate(const AKey: TKey; const AAddValue: TValue; const AUpdater: TValueUpdater): TValue;
    procedure Clear;

    function ToArray: TArray<TPair<TKey, TValue>>;
    function Keys: TArray<TKey>;
    function Values: TArray<TValue>;
    function GetEnumerator: TSnapshotEnumerator<TPair<TKey, TValue>>;

    { AProc reads the dictionary under the shared lock: it must not change it }
    procedure Read(const AProc: TMapProc);
    { AProc reads and changes the dictionary under the exclusive lock }
    procedure Write(const AProc: TMapProc);

    property Count: SizeInt read GetCount;
    { reading a missing key raises, as TDictionary's Items }
    property Items[const AKey: TKey]: TValue read GetItem write SetItem; default;
  end;

  { a list many threads use at once; for-in goes over a copy }
  TConcurrentList<T> = class
  public type
    TListProc = reference to procedure(const AList: TList<T>);
  private
    FLock: TLightweightMREW;
    FList: TList<T>;
    function GetCount: SizeInt;
    function GetItem(AIndex: SizeInt): T;
    procedure SetItem(AIndex: SizeInt; const AValue: T);
  public
    constructor Create; overload;
    constructor Create(const AComparer: IComparer<T>); overload;
    destructor Destroy; override;

    function Add(const AValue: T): SizeInt;
    procedure AddRange(const AValues: array of T);
    { the first item equal to AValue goes; False when there is none }
    function Remove(const AValue: T): Boolean;
    function Contains(const AValue: T): Boolean;
    function IndexOf(const AValue: T): SizeInt;
    { the item at AIndex, or False: the index may stop being valid between Count and a read }
    function TryGetItem(AIndex: SizeInt; out AValue: T): Boolean;
    procedure Clear;

    function ToArray: TArray<T>;
    function GetEnumerator: TSnapshotEnumerator<T>;

    procedure Read(const AProc: TListProc);
    procedure Write(const AProc: TListProc);

    property Count: SizeInt read GetCount;
    property Items[AIndex: SizeInt]: T read GetItem write SetItem; default;
  end;

  { a set many threads use at once; Add says whether the value is new }
  TConcurrentSet<T> = class
  public type
    TSetProc = reference to procedure(const ASet: THashSet<T>);
  private
    FLock: TLightweightMREW;
    FSet: THashSet<T>;
    function GetCount: SizeInt;
  public
    constructor Create; overload;
    constructor Create(const AComparer: IEqualityComparer<T>); overload;
    destructor Destroy; override;

    { False: the set held AValue already }
    function Add(const AValue: T): Boolean;
    function Remove(const AValue: T): Boolean;
    function Contains(const AValue: T): Boolean;
    procedure Clear;

    function ToArray: TArray<T>;
    function GetEnumerator: TSnapshotEnumerator<T>;

    procedure Read(const ASetProc: TSetProc);
    procedure Write(const ASetProc: TSetProc);

    property Count: SizeInt read GetCount;
  end;

  { A queue without a size limit: any number of threads put items in and take them, the first in first.

    Example, a worker: while Jobs.Take(Job) do Run(Job);
    The producer calls Jobs.Close after the last one: the workers finish what is left and their loops end.

    Warning: nothing slows the producers down. Where they may be faster than the workers for long, use
    TThreadedQueue<T> (System.Generics.Collections), which has a depth. }
  TConcurrentQueue<T> = class
  private
    FItems: TQueue<T>;
    FGuard: TRTLCriticalSection;
    FFilled: PEventState;
    FWaiting: SizeInt;
    FIsClosed: Boolean;
    function GetCount: SizeInt;
    function GetIsClosed: Boolean;
  public
    constructor Create;
    { no thread may still be in a call: Close, wait for the workers, then free. Items left are not freed }
    destructor Destroy; override;

    { raises EInvalidOperation once the queue is closed }
    procedure Enqueue(const AValue: T);
    { the first item, without waiting; False when there is none }
    function TryDequeue(out AValue: T): Boolean;
    { the first item, left in the queue; another thread may take it at any moment }
    function TryPeek(out AValue: T): Boolean;
    { waits for an item, ATimeout milliseconds at most. False: none came in time, or the queue is closed and empty }
    function Take(out AValue: T; ATimeout: Cardinal = INFINITE): Boolean;
    { no more items come: threads waiting in Take return False when the queue is empty }
    procedure Close;
    procedure Clear;

    { a copy, the first item first }
    function ToArray: TArray<T>;
    function GetEnumerator: TSnapshotEnumerator<T>;

    property Count: SizeInt read GetCount;
    property IsClosed: Boolean read GetIsClosed;
  end;

  { A stack without a size limit that many threads use at once: the last in comes out first. }
  TConcurrentStack<T> = class
  private
    FItems: TList<T>;
    FLock: TLightweightMREW;
    function GetCount: SizeInt;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Push(const AValue: T);
    { the last item; False when there is none }
    function TryPop(out AValue: T): Boolean;
    { the last item, left on the stack; another thread may take it at any moment }
    function TryPeek(out AValue: T): Boolean;
    procedure Clear;

    { a copy in the order of popping: the last item first }
    function ToArray: TArray<T>;
    function GetEnumerator: TSnapshotEnumerator<T>;

    property Count: SizeInt read GetCount;
  end;

implementation

{ TSnapshotEnumerator<T> }

class function TSnapshotEnumerator<T>.Create(const AItems: TArray<T>): TSnapshotEnumerator<T>;
begin
  Result.FItems := AItems;
  Result.FIndex := -1;
end;

function TSnapshotEnumerator<T>.GetCurrent: T;
begin
  Result := FItems[FIndex];
end;

function TSnapshotEnumerator<T>.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < Length(FItems);
end;

{ TConcurrentDictionary<TKey, TValue> }

constructor TConcurrentDictionary<TKey, TValue>.Create;
begin
  Create(nil);
end;

constructor TConcurrentDictionary<TKey, TValue>.Create(const AComparer: IEqualityComparer<TKey>);
begin
  inherited Create;
  FMap := TDictionary<TKey, TValue>.Create(AComparer);
end;

destructor TConcurrentDictionary<TKey, TValue>.Destroy;
begin
  FMap.Free;
  inherited;
end;

function TConcurrentDictionary<TKey, TValue>.GetCount: SizeInt;
begin
  FLock.BeginRead;
  try
    Result := FMap.Count;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.GetItem(const AKey: TKey): TValue;
begin
  FLock.BeginRead;
  try
    Result := FMap[AKey];
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentDictionary<TKey, TValue>.SetItem(const AKey: TKey; const AValue: TValue);
begin
  FLock.BeginWrite;
  try
    FMap[AKey] := AValue;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.TryGetValue(const AKey: TKey; out AValue: TValue): Boolean;
begin
  FLock.BeginRead;
  try
    Result := FMap.TryGetValue(AKey, AValue);
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.ContainsKey(const AKey: TKey): Boolean;
begin
  FLock.BeginRead;
  try
    Result := FMap.ContainsKey(AKey);
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.TryAdd(const AKey: TKey; const AValue: TValue): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FMap.TryAdd(AKey, AValue);
  finally
    FLock.EndWrite;
  end;
end;

procedure TConcurrentDictionary<TKey, TValue>.AddOrSetValue(const AKey: TKey; const AValue: TValue);
begin
  FLock.BeginWrite;
  try
    FMap.AddOrSetValue(AKey, AValue);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.TryRemove(const AKey: TKey): Boolean;
var
  LValue: TValue;
begin
  Result := TryRemove(AKey, LValue);
end;

function TConcurrentDictionary<TKey, TValue>.TryRemove(const AKey: TKey; out AValue: TValue): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FMap.TryGetValue(AKey, AValue);
    if Result then
      FMap.Remove(AKey);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.TryUpdate(const AKey: TKey;
  const ANewValue, AExpectedValue: TValue): Boolean;
var
  LCurrent: TValue;
begin
  FLock.BeginWrite;
  try
    Result := FMap.TryGetValue(AKey, LCurrent) and
      TEqualityComparer<TValue>.Default.Equals(LCurrent, AExpectedValue);
    if Result then
      FMap[AKey] := ANewValue;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.GetOrAdd(const AKey: TKey; const AValue: TValue): TValue;
begin
  { most calls find the key: try under the shared lock first }
  FLock.BeginRead;
  try
    if FMap.TryGetValue(AKey, Result) then
      Exit;
  finally
    FLock.EndRead;
  end;

  FLock.BeginWrite;
  try
    if not FMap.TryGetValue(AKey, Result) then
    begin
      FMap.Add(AKey, AValue);
      Result := AValue;
    end;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.GetOrAdd(const AKey: TKey; const AFactory: TValueFactory): TValue;
begin
  FLock.BeginRead;
  try
    if FMap.TryGetValue(AKey, Result) then
      Exit;
  finally
    FLock.EndRead;
  end;

  FLock.BeginWrite;
  try
    { another thread may have added the key between the two locks }
    if not FMap.TryGetValue(AKey, Result) then
    begin
      Result := AFactory(AKey);
      FMap.Add(AKey, Result);
    end;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.AddOrUpdate(const AKey: TKey; const AAddValue: TValue;
  const AUpdater: TValueUpdater): TValue;
var
  LOldValue: TValue;
begin
  FLock.BeginWrite;
  try
    if FMap.TryGetValue(AKey, LOldValue) then
      Result := AUpdater(AKey, LOldValue)
    else
      Result := AAddValue;
    FMap.AddOrSetValue(AKey, Result);
  finally
    FLock.EndWrite;
  end;
end;

procedure TConcurrentDictionary<TKey, TValue>.Clear;
begin
  FLock.BeginWrite;
  try
    FMap.Clear;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.ToArray: TArray<TPair<TKey, TValue>>;
begin
  FLock.BeginRead;
  try
    Result := FMap.ToArray;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.Keys: TArray<TKey>;
begin
  FLock.BeginRead;
  try
    Result := FMap.Keys.ToArray;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.Values: TArray<TValue>;
begin
  FLock.BeginRead;
  try
    Result := FMap.Values.ToArray;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentDictionary<TKey, TValue>.GetEnumerator: TSnapshotEnumerator<TPair<TKey, TValue>>;
begin
  Result := TSnapshotEnumerator<TPair<TKey, TValue>>.Create(ToArray);
end;

procedure TConcurrentDictionary<TKey, TValue>.Read(const AProc: TMapProc);
begin
  FLock.BeginRead;
  try
    AProc(FMap);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentDictionary<TKey, TValue>.Write(const AProc: TMapProc);
begin
  FLock.BeginWrite;
  try
    AProc(FMap);
  finally
    FLock.EndWrite;
  end;
end;

{ TConcurrentList<T> }

constructor TConcurrentList<T>.Create;
begin
  inherited Create;
  FList := TList<T>.Create;
end;

constructor TConcurrentList<T>.Create(const AComparer: IComparer<T>);
begin
  inherited Create;
  FList := TList<T>.Create(AComparer);
end;

destructor TConcurrentList<T>.Destroy;
begin
  FList.Free;
  inherited;
end;

function TConcurrentList<T>.GetCount: SizeInt;
begin
  FLock.BeginRead;
  try
    Result := FList.Count;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentList<T>.GetItem(AIndex: SizeInt): T;
begin
  FLock.BeginRead;
  try
    Result := FList[AIndex];
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentList<T>.SetItem(AIndex: SizeInt; const AValue: T);
begin
  FLock.BeginWrite;
  try
    FList[AIndex] := AValue;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentList<T>.Add(const AValue: T): SizeInt;
begin
  FLock.BeginWrite;
  try
    Result := FList.Add(AValue);
  finally
    FLock.EndWrite;
  end;
end;

procedure TConcurrentList<T>.AddRange(const AValues: array of T);
begin
  FLock.BeginWrite;
  try
    FList.AddRange(AValues);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentList<T>.Remove(const AValue: T): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FList.Remove(AValue) >= 0;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentList<T>.Contains(const AValue: T): Boolean;
begin
  FLock.BeginRead;
  try
    Result := FList.Contains(AValue);
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentList<T>.IndexOf(const AValue: T): SizeInt;
begin
  FLock.BeginRead;
  try
    Result := FList.IndexOf(AValue);
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentList<T>.TryGetItem(AIndex: SizeInt; out AValue: T): Boolean;
begin
  FLock.BeginRead;
  try
    Result := (AIndex >= 0) and (AIndex < FList.Count);
    if Result then
      AValue := FList[AIndex]
    else
      AValue := Default(T);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentList<T>.Clear;
begin
  FLock.BeginWrite;
  try
    FList.Clear;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentList<T>.ToArray: TArray<T>;
begin
  FLock.BeginRead;
  try
    Result := FList.ToArray;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentList<T>.GetEnumerator: TSnapshotEnumerator<T>;
begin
  Result := TSnapshotEnumerator<T>.Create(ToArray);
end;

procedure TConcurrentList<T>.Read(const AProc: TListProc);
begin
  FLock.BeginRead;
  try
    AProc(FList);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentList<T>.Write(const AProc: TListProc);
begin
  FLock.BeginWrite;
  try
    AProc(FList);
  finally
    FLock.EndWrite;
  end;
end;

{ TConcurrentSet<T> }

constructor TConcurrentSet<T>.Create;
begin
  inherited Create;
  FSet := THashSet<T>.Create;
end;

constructor TConcurrentSet<T>.Create(const AComparer: IEqualityComparer<T>);
begin
  inherited Create;
  FSet := THashSet<T>.Create(AComparer);
end;

destructor TConcurrentSet<T>.Destroy;
begin
  FSet.Free;
  inherited;
end;

function TConcurrentSet<T>.GetCount: SizeInt;
begin
  FLock.BeginRead;
  try
    Result := FSet.Count;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentSet<T>.Add(const AValue: T): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FSet.Add(AValue);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentSet<T>.Remove(const AValue: T): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FSet.Remove(AValue);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentSet<T>.Contains(const AValue: T): Boolean;
begin
  FLock.BeginRead;
  try
    Result := FSet.Contains(AValue);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentSet<T>.Clear;
begin
  FLock.BeginWrite;
  try
    FSet.Clear;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentSet<T>.ToArray: TArray<T>;
begin
  FLock.BeginRead;
  try
    Result := FSet.ToArray;
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentSet<T>.GetEnumerator: TSnapshotEnumerator<T>;
begin
  Result := TSnapshotEnumerator<T>.Create(ToArray);
end;

procedure TConcurrentSet<T>.Read(const ASetProc: TSetProc);
begin
  FLock.BeginRead;
  try
    ASetProc(FSet);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentSet<T>.Write(const ASetProc: TSetProc);
begin
  FLock.BeginWrite;
  try
    ASetProc(FSet);
  finally
    FLock.EndWrite;
  end;
end;

{ TConcurrentQueue<T> }

constructor TConcurrentQueue<T>.Create;
begin
  inherited Create;
  InitCriticalSection(FGuard);
  FItems := TQueue<T>.Create;
  FFilled := BasicEventCreate(nil, False, False, '');
  if FFilled = nil then
    raise EInvalidOperation.Create('Cannot create the queue''s event');
end;

destructor TConcurrentQueue<T>.Destroy;
begin
  if FFilled <> nil then
    BasicEventDestroy(FFilled);
  FItems.Free;
  DoneCriticalSection(FGuard);
  inherited;
end;

function TConcurrentQueue<T>.GetCount: SizeInt;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FItems.Count;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.GetIsClosed: Boolean;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FIsClosed;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

procedure TConcurrentQueue<T>.Enqueue(const AValue: T);
begin
  EnterCriticalSection(FGuard);
  try
    if FIsClosed then
      raise EInvalidOperation.Create('The queue is closed');
    FItems.Enqueue(AValue);
    if FWaiting > 0 then
      BasicEventSetEvent(FFilled);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.TryDequeue(out AValue: T): Boolean;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FItems.Count > 0;
    if Result then
      AValue := FItems.Dequeue
    else
      AValue := Default(T);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.TryPeek(out AValue: T): Boolean;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FItems.Count > 0;
    if Result then
      AValue := FItems.Peek
    else
      AValue := Default(T);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.Take(out AValue: T; ATimeout: Cardinal): Boolean;
var
  Started, Passed: QWord;
  Left: Cardinal;
begin
  AValue := Default(T);
  Result := False;
  Started := GetTickCount64;
  EnterCriticalSection(FGuard);
  try
    while FItems.Count = 0 do
    begin
      if FIsClosed then
        Exit;
      Left := ATimeout;
      if ATimeout <> INFINITE then
      begin
        Passed := GetTickCount64 - Started;
        if Passed >= ATimeout then
          Exit;
        Dec(Left, Passed);
      end;
      Inc(FWaiting);
      LeaveCriticalSection(FGuard);
      try
        BasicEventWaitFor(Left, FFilled);
      finally
        EnterCriticalSection(FGuard);
        Dec(FWaiting);
      end;
    end;
    AValue := FItems.Dequeue;
    Result := True;
  finally
    { several items may have come on one signal: the next waiting thread is woken by the one that was }
    if (FWaiting > 0) and (FIsClosed or (FItems.Count > 0)) then
      BasicEventSetEvent(FFilled);
    LeaveCriticalSection(FGuard);
  end;
end;

procedure TConcurrentQueue<T>.Close;
begin
  EnterCriticalSection(FGuard);
  try
    FIsClosed := True;
    if FWaiting > 0 then
      BasicEventSetEvent(FFilled);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

procedure TConcurrentQueue<T>.Clear;
begin
  EnterCriticalSection(FGuard);
  try
    FItems.Clear;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.ToArray: TArray<T>;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FItems.ToArray;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TConcurrentQueue<T>.GetEnumerator: TSnapshotEnumerator<T>;
begin
  Result := TSnapshotEnumerator<T>.Create(ToArray);
end;

{ TConcurrentStack<T> }

constructor TConcurrentStack<T>.Create;
begin
  inherited Create;
  FItems := TList<T>.Create;
end;

destructor TConcurrentStack<T>.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TConcurrentStack<T>.GetCount: SizeInt;
begin
  FLock.BeginRead;
  try
    Result := FItems.Count;
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentStack<T>.Push(const AValue: T);
begin
  FLock.BeginWrite;
  try
    FItems.Add(AValue);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentStack<T>.TryPop(out AValue: T): Boolean;
begin
  FLock.BeginWrite;
  try
    Result := FItems.Count > 0;
    if Result then
    begin
      AValue := FItems[FItems.Count - 1];
      FItems.Delete(FItems.Count - 1);
    end
    else
      AValue := Default(T);
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentStack<T>.TryPeek(out AValue: T): Boolean;
begin
  FLock.BeginRead;
  try
    Result := FItems.Count > 0;
    if Result then
      AValue := FItems[FItems.Count - 1]
    else
      AValue := Default(T);
  finally
    FLock.EndRead;
  end;
end;

procedure TConcurrentStack<T>.Clear;
begin
  FLock.BeginWrite;
  try
    FItems.Clear;
  finally
    FLock.EndWrite;
  end;
end;

function TConcurrentStack<T>.ToArray: TArray<T>;
var
  I: SizeInt;
begin
  FLock.BeginRead;
  try
    Result := nil;
    SetLength(Result, FItems.Count);
    for I := 0 to High(Result) do
      Result[I] := FItems[High(Result) - I];
  finally
    FLock.EndRead;
  end;
end;

function TConcurrentStack<T>.GetEnumerator: TSnapshotEnumerator<T>;
begin
  Result := TSnapshotEnumerator<T>.Create(ToArray);
end;

end.
