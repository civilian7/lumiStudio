{$HINTS OFF}
unit System.DictionaryExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SyncObjs,
  System.SyncObjsExt;
{$ENDREGION}

type
  { single-thread collections behind an interface. For use from many threads: System.Generics.Concurrent }
  IMap<K, V> = interface
    ['{80CB9ACF-A74F-4727-B472-FF5FDDC3E9A8}']
    {$REGION 'Getter/Setter'}
    /// <summary>Returns the number of key-value pairs stored in the map.</summary>
    function  GetCount: Integer;
    /// <summary>Returns all keys stored in the map as an array.</summary>
    function  GetKeys: TArray<K>;
    /// <summary>Returns all values stored in the map as an array.</summary>
    function  GetValues: TArray<V>;
    {$ENDREGION}

    /// <summary>Adds a key and value or replaces the existing value, then passes them to the callback if one is given.</summary>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil);
    /// <summary>Removes all stored pairs, then calls the callback if one is given.</summary>
    procedure Clear(const AProc: TProc = nil);
    /// <summary>Returns whether the given key exists.</summary>
    function  Exists(const AKey: K): Boolean;
    /// <summary>Calls the callback for each stored key-value pair.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>);
    /// <summary>Returns whether the key exists; AValue gets its value, or the value type's default if there is no key.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload;
    /// <summary>Returns the value of the given key, or the value type's default if there is no key.</summary>
    function  Get(const AKey: K): V; overload;
    /// <summary>Removes the pair of the given key, then passes the key to the callback if one is given.</summary>
    /// <remarks>Warning: if a callback is given, it is called even when the key does not exist.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil);
    /// <summary>Returns the stored key-value pairs copied into an array.</summary>
    function  ToArray: TArray<TPair<K, V>>;

    /// <summary>Returns the number of key-value pairs stored in the map.</summary>
    property Count: Integer read GetCount;
    /// <summary>Returns all keys stored in the map as an array.</summary>
    property Keys: TArray<K> read GetKeys;
    /// <summary>Returns all values stored in the map as an array.</summary>
    property Values: TArray<V> read GetValues;
  end;

  TMap<K, V> = class(TInterfacedObject, IMap<K, V>)
  private
    FItems: TObjectDictionary<K, V>;
  protected
    {$REGION 'Getter/Setter'}
    function  GetCount: Integer; virtual;
    function  GetKeys: TArray<K>; virtual;
    function  GetValues: TArray<V>; virtual;
    {$ENDREGION}
  public
    constructor Create(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0); virtual;
    destructor Destroy; override;

    /// <summary>Creates an empty map with the given object ownership and initial capacity and returns it as an interface.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<k, V>;

    /// <summary>Adds a key and value or replaces the existing value, then passes them to the callback if one is given.</summary>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil); virtual;
    /// <summary>Removes all stored pairs, then calls the callback if one is given.</summary>
    procedure Clear(const AProc: TProc = nil); virtual;
    /// <summary>Returns whether the given key exists.</summary>
    function  Exists(const AKey: K): Boolean; virtual;
    /// <summary>Calls the callback for each stored key-value pair.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>); virtual;
    /// <summary>Returns whether the key exists; AValue gets its value, or the value type's default if there is no key.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload; virtual;
    /// <summary>Returns the value of the given key, or the value type's default if there is no key.</summary>
    function  Get(const AKey: K): V; overload; virtual;
    /// <summary>Removes the pair of the given key, then passes the key to the callback if one is given.</summary>
    /// <remarks>Warning: if a callback is given, it is called even when the key does not exist.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil); virtual;
    /// <summary>Returns the stored key-value pairs copied into an array.</summary>
    function  ToArray: TArray<TPair<K, V>>; virtual;

    /// <summary>Returns the number of key-value pairs stored in the map.</summary>
    property Count: Integer read GetCount;
    /// <summary>Returns the internal dictionary that stores the key-value pairs.</summary>
    /// <remarks>Warning: direct access to the internal dictionary bypasses a derived class's locking or string key
    /// normalization.</remarks>
    property Items: TObjectDictionary<K, V> read FItems;
    /// <summary>Returns all keys stored in the map as an array.</summary>
    property Keys: TArray<K> read GetKeys;
    /// <summary>Returns all values stored in the map as an array.</summary>
    property Values: TArray<V> read GetValues;
  end;

  { TMap behind a monitor: each call locked }
  TSafeMap<K, V> = class(TMap<K, V>, ILockable)
  strict private
    LockObject: TObject;
  private
    procedure Enter; inline;
    procedure Leave; inline;
    function  TryEnter: Boolean; inline;
  protected
    {$REGION 'Getter/Setter'}
    function  GetCount: Integer; override;
    function  GetKeys: TArray<K>; override;
    function  GetValues: TArray<V>; override;
    {$ENDREGION}
  public
    constructor Create(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0); override;
    destructor Destroy; override;

    /// <summary>Creates an empty locking map with the given object ownership and capacity, returned as an interface.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<K, V>;

    /// <summary>Adds a key and value or replaces the existing value.</summary>
    /// <remarks>If a callback is given, the key and value are passed while the lock is held.</remarks>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil); override;
    /// <summary>Removes all stored pairs under the lock, then calls the callback if one is given.</summary>
    procedure Clear(const AProc: TProc = nil); override;
    /// <summary>Returns under the lock whether the given key exists.</summary>
    function  Exists(const AKey: K): Boolean; override;
    /// <summary>Copies the pairs into an array under the lock, releases it, then calls the callback for each pair.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>); override;
    /// <summary>Returns under the lock whether the key exists; AValue gets its value or the value type's default.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload; override;
    /// <summary>Looks up the value of the key under the lock; returns the value type's default if there is no key.</summary>
    function  Get(const AKey: K): V; overload; override;
    /// <summary>Removes the pair of the key under the lock, then passes the key to the callback if one is given.</summary>
    /// <remarks>Warning: if a callback is given, it is called under the lock even when the key does not exist.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil); override;
    /// <summary>Returns under the lock the key-value pairs copied into an array.</summary>
    function  ToArray: TArray<TPair<K, V>>; override;
  end;

  TStringMap<V> = class(TMap<string, V>)
  protected
    {$REGION 'Getter/Setter'}
    /// <summary>Returns all stored keys.</summary>
    /// <remarks>Keys are normalized to uppercase when stored, so all returned keys are uppercase. The original case is
    /// not preserved.</remarks>
    function  GetKeys: TArray<string>; override;
    {$ENDREGION}
  public
    /// <summary>Creates an empty map storing string keys in uppercase, with the given ownership and capacity.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<string, V>;

    /// <summary>Converts the key to uppercase and adds or replaces the value.</summary>
    /// <remarks>If a callback is given, the uppercased key and the value are passed to it.</remarks>
    procedure Add(const AKey: string; const AValue: V; const AProc: TProc<string, V> = nil); override;
    /// <summary>Converts the given key to uppercase and checks whether it is in the map.</summary>
    function  Exists(const AKey: string): Boolean; override;
    /// <summary>Passes the uppercase-stored key and value of each pair to the callback.</summary>
    procedure ForEach(const AProc: TProc<TPair<string, V>>); override;
    /// <summary>Uppercases the key and returns whether it exists; AValue gets the value or the value type's default.</summary>
    function  Get(const AKey: string; out AValue: V): Boolean; overload; override;
    /// <summary>Uppercases the key and looks it up; returns the value type's default if there is no key.</summary>
    function  Get(const AKey: string): V; overload; override;
    /// <summary>Uppercases the key and removes its pair, then passes the converted key to the callback if one is given.</summary>
    /// <remarks>Warning: if a callback is given, it is called even when the key does not exist.</remarks>
    procedure Remove(const AKey: string; const AProc: TProc<string> = nil); override;
  end;

  IList<T> = interface
    ['{9342C1E4-C7C8-441D-9809-15E061609465}']
    {$REGION 'Getter/Setter'}
    /// <summary>Returns the number of items stored in the list.</summary>
    function  GetCount: Integer;
    /// <summary>Returns the item stored at the given index.</summary>
    function  GetItem(Index: Integer): T;
    /// <summary>Replaces the item at the given index with a new value.</summary>
    procedure SetItem(Index: Integer; const Value: T);
    {$ENDREGION}

    /// <summary>Adds a value to the end of the list.</summary>
    procedure Add(const AValue: T);
    /// <summary>Removes all items of the list.</summary>
    procedure Clear;
    /// <summary>Deletes the item at the given index.</summary>
    procedure Delete(const AIndex: Integer);
    /// <summary>Calls the callback for each item in list order.</summary>
    procedure ForEach(const AProc: TProc<T>);
    /// <summary>Returns the index of the first item matching the value, or -1 if none.</summary>
    function  IndexOf(const AValue: T): Integer;
    /// <summary>Moves the item at the current index to the new index, shifting the items between by one.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer);
    /// <summary>Removes the first item matching the value.</summary>
    procedure Remove(const AValue: T);
    /// <summary>Returns the list items copied into an array in their current order.</summary>
    function  ToArray: TArray<T>;

    /// <summary>Returns the number of items stored in the list.</summary>
    property Count: Integer read GetCount;
    /// <summary>Reads or replaces a list item by zero-based index.</summary>
    property Items[Index: Integer]: T read GetItem write SetItem; default;
  end;

  TInterfacedList<T> = class(TInterfacedObject, IList<T>)
  private
    FItems: TList<T>;
  protected
    {$REGION 'Getter/Setter'}
    function  GetCount: Integer; virtual;
    function  GetItem(Index: Integer): T; virtual;
    procedure SetItem(Index: Integer; const Value: T); virtual;
    {$ENDREGION}
  public
    constructor Create; virtual;
    destructor Destroy; override;

    /// <summary>Creates an empty list and returns it as an interface.</summary>
    class function New: IList<T>;

    /// <summary>Adds a value to the end of the list.</summary>
    procedure Add(const AValue: T); virtual;
    /// <summary>Removes all items of the list.</summary>
    procedure Clear; virtual;
    /// <summary>Deletes the item at the given index.</summary>
    procedure Delete(const AIndex: Integer); virtual;
    /// <summary>Calls the callback for each item in list order.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>Returns the index of the first item matching the value, or -1 if none.</summary>
    function  IndexOf(const AValue: T): Integer; virtual;
    /// <summary>Moves the item at the current index to the new index, shifting the items between by one.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer); virtual;
    /// <summary>Removes the first item matching the value.</summary>
    procedure Remove(const AValue: T); virtual;
    /// <summary>Returns the list items copied into an array in their current order.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>Returns the number of items stored in the list.</summary>
    property Count: Integer read GetCount;
    /// <summary>Reads or replaces a list item by zero-based index.</summary>
    property Items[Index: Integer]: T read GetItem write SetItem; default;
  end;

  TInterfacedObjectList<T: class> = class(TInterfacedObject, IList<T>)
  private
    FItems: TObjectList<T>;
  protected
    {$REGION 'Getter/Setter'}
    function  GetCount: Integer; virtual;
    function  GetItem(Index: Integer): T; virtual;
    procedure SetItem(Index: Integer; const Value: T); virtual;
    {$ENDREGION}
  public
    constructor Create(const AOwnsObject: Boolean = True); virtual;
    destructor Destroy; override;

    /// <summary>Creates an empty object list with the given ownership and returns it as an interface.</summary>
    class function New(const AOwnsObject: Boolean = True): IList<T>;

    /// <summary>Adds an object to the end of the list.</summary>
    procedure Add(const AValue: T); virtual;
    /// <summary>Removes all objects of the list.</summary>
    /// <remarks>If the list owns its objects, the removed objects are freed.</remarks>
    procedure Clear; virtual;
    /// <summary>Deletes the object at the given index.</summary>
    /// <remarks>If the list owns its objects, the removed object is freed.</remarks>
    procedure Delete(const AIndex: Integer); virtual;
    /// <summary>Passes each object to the callback in list order.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>Returns the index of the first occurrence of the given object, or -1 if none.</summary>
    function  IndexOf(const AValue: T): Integer; virtual;
    /// <summary>Moves the item at the current index to the new index, shifting the items between by one.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer); virtual;
    /// <summary>Removes the first item matching the given object.</summary>
    /// <remarks>If the list owns its objects, the removed object is freed.</remarks>
    procedure Remove(const AValue: T); virtual;
    /// <summary>Returns the object references copied into an array in list order.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>Returns the number of object items stored in the list.</summary>
    property Count: Integer read GetCount;
    /// <summary>Reads or replaces an object by zero-based index.</summary>
    /// <remarks>Warning: if the list owns its objects, assigning the same object again frees the existing object.</remarks>
    property Items[Index: Integer]: T read GetItem write SetItem; default;
  end;

  ISet<T> = interface
    ['{0A2D98A1-E1E5-4D7E-BFF0-723B59DBABBE}']
    /// <summary>Returns the number of distinct values stored in the set.</summary>
    function  GetCount: Integer;

    /// <summary>Adds a value that is not in the set and returns whether it was actually added.</summary>
    function  Add(const AValue: T): Boolean;
    /// <summary>Adds the array values not in the set and returns True if at least one was added.</summary>
    function  AddRange(const AValues: array of T): Boolean;
    /// <summary>Removes all values stored in the set.</summary>
    procedure Clear;
    /// <summary>Removes the given value from the set and returns whether it was actually removed.</summary>
    function  Delete(const AValue: T): Boolean;
    /// <summary>Copies the set's values into an array, then calls the callback for each value of the array.</summary>
    procedure ForEach(const AProc: TProc<T>);
    /// <summary>Removes the given value if it is in the set.</summary>
    procedure Remove(const AValue: T);
    /// <summary>Returns all values of the set copied into an array.</summary>
    function  ToArray: TArray<T>;

    /// <summary>Returns the number of distinct values stored in the set.</summary>
    property Count: Integer read GetCount;
  end;

  TInterfacedSet<T> = class(TInterfacedObject, ISet<T>)
  private
    FItems: THashSet<T>;
  protected
    function  GetCount: Integer; virtual;
  public
    constructor Create; virtual;
    destructor Destroy; override;

    /// <summary>Creates an empty set and returns it as an interface.</summary>
    class function New: ISet<T>;

    /// <summary>Adds a value that is not in the set and returns whether it was actually added.</summary>
    function  Add(const AValue: T): Boolean; virtual;
    /// <summary>Adds the array values not in the set and returns True if at least one was added.</summary>
    function  AddRange(const AValues: array of T): Boolean; virtual;
    /// <summary>Removes all values stored in the set.</summary>
    procedure Clear; virtual;
    /// <summary>Removes the given value from the set and returns whether it was actually removed.</summary>
    function  Delete(const AValue: T): Boolean; virtual;
    /// <summary>Copies the set's values into an array, then calls the callback for each value of the array.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>Removes the given value if it is in the set.</summary>
    procedure Remove(const AValue: T); virtual;
    /// <summary>Returns all values of the set copied into an array.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>Returns the number of distinct values stored in the set.</summary>
    property Count: Integer read GetCount;
  end;

implementation

{$REGION 'TMap<K, V>'}

constructor TMap<K, V>.Create(const AOwnsObjects: TDictionaryOwnerships; ACapacity: Integer);
begin
  FItems := TObjectDictionary<K, V>.Create(AOwnsObjects, ACapacity);
end;

destructor TMap<K, V>.Destroy;
begin
  FItems.Free;

  inherited;
end;

procedure TMap<K, V>.Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil);
begin
  { 주의: 같은 키에 같은 값을 다시 넣으면 바꾸지 않는다 — 값을 소유하는 맵(doOwnsValues)은 바꿀 때 옛 값을 해제하므로,
    같은 객체를 「갱신」 삼아 다시 넣으면 해제된 객체를 쥐게 됐다. }
  var LOld: V;
  if not (FItems.TryGetValue(AKey, LOld) and TEqualityComparer<V>.Default.Equals(LOld, AValue)) then
  begin
    FItems.AddOrSetValue(AKey, AValue);
  end;

  if Assigned(AProc) then
    AProc(AKey, AValue);
end;

procedure TMap<K, V>.Clear(const AProc: TProc);
begin
  FItems.Clear;

  if Assigned(AProc) then
    AProc();
end;

function TMap<K, V>.Exists(const AKey: K): Boolean;
begin
  Result := FItems.ContainsKey(AKey);
end;

procedure TMap<K, V>.ForEach(const AProc: TProc<TPair<K, V>>);
begin
  for var LPair in FItems do
    AProc(LPair);
end;

function TMap<K, V>.Get(const AKey: K): V;
begin
  FItems.TryGetValue(AKey, Result);
end;

function TMap<K, V>.Get(const AKey: K; out AValue: V): Boolean;
begin
  Result := FItems.TryGetValue(AKey, AValue);
end;

function TMap<K, V>.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TMap<K, V>.GetKeys: TArray<K>;
begin
  Result := FItems.Keys.ToArray;
end;

function TMap<K, V>.GetValues: TArray<V>;
begin
  Result := FItems.Values.ToArray;
end;

class function TMap<K, V>.New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<k, V>;
begin
  Result := TMap<K, V>.Create(AOwnsObjects, ACapacity);
end;

procedure TMap<K, V>.Remove(const AKey: K; const Aproc: TProc<K> = nil);
begin
  FItems.Remove(AKey);
  if Assigned(AProc) then
    AProc(AKey);
end;

function TMap<K, V>.ToArray: TArray<TPair<K, V>>;
begin
  Result := FItems.ToArray;
end;

{$ENDREGION}

{$REGION 'TSafeMap<K, V>'}

constructor TSafeMap<K, V>.Create(const AOwnsObjects: TDictionaryOwnerships; ACapacity: Integer);
begin
  inherited;

  LockObject := TObject.Create;
end;

destructor TSafeMap<K, V>.Destroy;
begin
  LockObject.Free;

  inherited;
end;

procedure TSafeMap<K, V>.Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil);
begin
  Enter;
  try
    inherited Add(AKey, AValue, AProc);
  finally
    Leave;
  end;
end;

procedure TSafeMap<K, V>.Clear(const AProc: TProc);
begin
  Enter;
  try
    inherited Clear(AProc);
  finally
    Leave;
  end;
end;

procedure TSafeMap<K, V>.Enter;
begin
  System.TMonitor.Enter(LockObject);
end;

function TSafeMap<K, V>.Exists(const AKey: K): Boolean;
begin
  Enter;
  try
    Result := inherited Exists(AKey);
  finally
    Leave;
  end;
end;

procedure TSafeMap<K, V>.ForEach(const AProc: TProc<TPair<K, V>>);
begin
  // 락 밖에서 콜백을 호출하기 위해 스냅샷을 먼저 만든다 (ToArray 가 락을 잡음)
  var LPairs := ToArray;

  for var LPair in LPairs do
    AProc(LPair);
end;

function TSafeMap<K, V>.Get(const AKey: K; out AValue: V): Boolean;
begin
  Enter;
  try
    Result := inherited Get(AKey, AValue);
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.Get(const AKey: K): V;
begin
  Enter;
  try
    Result := inherited Get(AKey);
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.GetCount: Integer;
begin
  Enter;
  try
    Result := inherited GetCount;
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.GetKeys: TArray<K>;
begin
  Enter;
  try
    Result := inherited GetKeys;
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.GetValues: TArray<V>;
begin
  Enter;
  try
    Result := inherited GetValues;
  finally
    Leave;
  end;
end;

procedure TSafeMap<K, V>.Leave;
begin
  System.TMonitor.Exit(LockObject);
end;

class function TSafeMap<K, V>.New(const AOwnsObjects: TDictionaryOwnerships;
  ACapacity: Integer): IMap<K, V>;
begin
  Result := TSafeMap<K, V>.Create(AOwnsObjects, ACapacity);
end;

procedure TSafeMap<K, V>.Remove(const AKey: K; const AProc: TProc<K> = nil);
begin
  Enter;
  try
    inherited Remove(AKey, AProc);
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.ToArray: TArray<TPair<K, V>>;
begin
  Enter;
  try
    Result := inherited ToArray;
  finally
    Leave;
  end;
end;

function TSafeMap<K, V>.TryEnter: Boolean;
begin
  Result := System.TMonitor.TryEnter(LockObject);
end;

{$ENDREGION}

{$REGION 'TStringMap<V>'}

procedure TStringMap<V>.Add(const AKey: string; const AValue: V; const AProc: TProc<string, V> = nil);
begin
  inherited Add(AKey.ToUpper(), AValue, AProc);
end;

function TStringMap<V>.Get(const AKey: string; out AValue: V): Boolean;
begin
  Result := inherited Get(Akey.ToUpper(), AValue);
end;

function TStringMap<V>.Exists(const AKey: string): Boolean;
begin
  Result := FItems.ContainsKey(AKey.ToUpper());
end;

procedure TStringMap<V>.ForEach(const AProc: TProc<TPair<string, V>>);
begin
  for var LPair in FItems do
    AProc(LPair);
end;

function TStringMap<V>.Get(const AKey: string): V;
begin
  // 키는 대문자로 정규화되어 저장되므로 조회 시에도 대문자로 변환한다
  Result := inherited Get(AKey.ToUpper());
end;

function TStringMap<V>.GetKeys: TArray<string>;
begin
  Result := inherited Getkeys;
end;

class function TStringMap<V>.New(const AOwnsObjects: TDictionaryOwnerships;
  ACapacity: Integer): IMap<string, V>;
begin
  Result := TStringMap<V>.Create(AOwnsObjects, ACapacity);
end;

procedure TStringMap<V>.Remove(const AKey: string; const AProc: TProc<string> = nil);
begin
  inherited Remove(AKey.ToUpper(), AProc);
end;

{$ENDREGION}

{$REGION 'TInterfacedList<T>'}

constructor TInterfacedList<T>.Create;
begin
  FItems := TList<T>.Create;
end;

destructor TInterfacedList<T>.Destroy;
begin
  FItems.Free;

  inherited;
end;

procedure TInterfacedList<T>.Add(const AValue: T);
begin
  FItems.Add(AValue);
end;

procedure TInterfacedList<T>.Clear;
begin
  FItems.Clear;
end;

procedure TInterfacedList<T>.Delete(const AIndex: Integer);
begin
  FItems.Delete(AIndex);
end;

procedure TInterfacedList<T>.ForEach(const AProc: TProc<T>);
begin
  for var LItem in FItems do
    AProc(LItem);
end;

function TInterfacedList<T>.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TInterfacedList<T>.GetItem(Index: Integer): T;
begin
  Result := FItems[Index];
end;

function TInterfacedList<T>.IndexOf(const AValue: T): Integer;
begin
  Result := FItems.IndexOf(AValue);
end;

procedure TInterfacedList<T>.Move(const ACurrIndex, ANewIndex: Integer);
begin
  FItems.Move(ACurrIndex, ANewIndex);
end;

class function TInterfacedList<T>.New: IList<T>;
begin
  Result := TInterfacedList<T>.Create;
end;

procedure TInterfacedList<T>.Remove(const AValue: T);
begin
  FItems.Remove(AValue);
end;

procedure TInterfacedList<T>.SetItem(Index: Integer; const Value: T);
begin
  FItems[Index] := Value;
end;

function TInterfacedList<T>.ToArray: TArray<T>;
begin
  Result := FItems.ToArray;
end;

{$ENDREGION}

{$REGION 'TInterfacedObjectList<T>'}

constructor TInterfacedObjectList<T>.Create(const AOwnsObject: Boolean);
begin
  FItems := TObjectList<T>.Create(AOwnsObject);
end;

destructor TInterfacedObjectList<T>.Destroy;
begin
  FItems.Free;

  inherited;
end;

procedure TInterfacedObjectList<T>.Add(const AValue: T);
begin
  FItems.Add(AValue);
end;

procedure TInterfacedObjectList<T>.Clear;
begin
  FItems.Clear;
end;

procedure TInterfacedObjectList<T>.Delete(const AIndex: Integer);
begin
  FItems.Delete(AIndex);
end;

procedure TInterfacedObjectList<T>.ForEach(const AProc: TProc<T>);
begin
  for var LItem in FItems do
    AProc(LItem);
end;

function TInterfacedObjectList<T>.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TInterfacedObjectList<T>.GetItem(Index: Integer): T;
begin
  Result := FItems[Index];
end;

function TInterfacedObjectList<T>.IndexOf(const AValue: T): Integer;
begin
  Result := FItems.IndexOf(AValue);
end;

procedure TInterfacedObjectList<T>.Move(const ACurrIndex, ANewIndex: Integer);
begin
  FItems.Move(ACurrIndex, ANewIndex);
end;

class function TInterfacedObjectList<T>.New(const AOwnsObject: Boolean): IList<T>;
begin
  Result := TInterfacedObjectList<T>.Create(AOwnsObject);
end;

procedure TInterfacedObjectList<T>.Remove(const AValue: T);
begin
  FItems.Remove(AValue);
end;

procedure TInterfacedObjectList<T>.SetItem(Index: Integer; const Value: T);
begin
  FItems[Index] := Value;
end;

function TInterfacedObjectList<T>.ToArray: TArray<T>;
begin
  Result := FItems.ToArray;
end;

{$ENDREGION}

{$REGION 'TInterfacedSet<T>'}

constructor TInterfacedSet<T>.Create;
begin
  FItems := THashSet<T>.Create;
end;

destructor TInterfacedSet<T>.Destroy;
begin
  FItems.Free;

  inherited;
end;

function TInterfacedSet<T>.Add(const AValue: T): Boolean;
begin
  Result := FItems.Add(AValue);
end;

function TInterfacedSet<T>.AddRange(const AValues: array of T): Boolean;
begin
  Result := FItems.AddRange(AValues);
end;

procedure TInterfacedSet<T>.Clear;
begin
  FItems.Clear;
end;

function TInterfacedSet<T>.Delete(const AValue: T): Boolean;
begin
  Result := FItems.Remove(AValue);
end;

procedure TInterfacedSet<T>.ForEach(const AProc: TProc<T>);
begin
  for var LItem in FItems.ToArray do
    AProc(LItem);
end;

function TInterfacedSet<T>.GetCount: Integer;
begin
  Result := FItems.Count;
end;

class function TInterfacedSet<T>.New: ISet<T>;
begin
  Result := TInterfacedSet<T>.Create;
end;

procedure TInterfacedSet<T>.Remove(const AValue: T);
begin
  FItems.Remove(AValue);
end;

function TInterfacedSet<T>.ToArray: TArray<T>;
begin
  Result := FItems.ToArray;
end;

{$ENDREGION}

end.
