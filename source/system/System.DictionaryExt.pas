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
    /// <summary>맵에 저장된 키와 값 쌍의 개수를 반환합니다.</summary>
    function  GetCount: Integer;
    /// <summary>맵에 저장된 모든 키를 배열로 반환합니다.</summary>
    function  GetKeys: TArray<K>;
    /// <summary>맵에 저장된 모든 값을 배열로 반환합니다.</summary>
    function  GetValues: TArray<V>;
    {$ENDREGION}

    /// <summary>키와 값을 추가하거나 기존 값을 교체한 뒤, 콜백이 지정되면 키와 값을 전달합니다.</summary>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil);
    /// <summary>저장된 쌍을 모두 제거한 뒤, 콜백이 지정되면 호출합니다.</summary>
    procedure Clear(const AProc: TProc = nil);
    /// <summary>지정한 키의 존재 여부를 반환합니다.</summary>
    function  Exists(const AKey: K): Boolean;
    /// <summary>저장된 키와 값 쌍마다 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>);
    /// <summary>키의 존재 여부를 반환하고, AValue에는 해당 값 또는 키가 없을 때 값 형식의 기본값을 대입합니다.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload;
    /// <summary>지정한 키의 값을 반환하며, 키가 없으면 값 형식의 기본값을 반환합니다.</summary>
    function  Get(const AKey: K): V; overload;
    /// <summary>지정한 키의 쌍을 제거한 뒤, 콜백이 지정되면 키를 전달합니다.</summary>
    /// <remarks>주의: 콜백을 지정하면 키가 없어도 호출됩니다.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil);
    /// <summary>저장된 키와 값 쌍을 배열로 복사해 반환합니다.</summary>
    function  ToArray: TArray<TPair<K, V>>;

    /// <summary>맵에 저장된 키와 값 쌍의 개수를 반환합니다.</summary>
    property Count: Integer read GetCount;
    /// <summary>맵에 저장된 모든 키를 배열로 반환합니다.</summary>
    property Keys: TArray<K> read GetKeys;
    /// <summary>맵에 저장된 모든 값을 배열로 반환합니다.</summary>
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

    /// <summary>지정한 객체 소유권과 초기 용량으로 빈 맵을 만들어 인터페이스로 반환합니다.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<k, V>;

    /// <summary>키와 값을 추가하거나 기존 값을 교체한 뒤, 콜백이 지정되면 키와 값을 전달합니다.</summary>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil); virtual;
    /// <summary>저장된 쌍을 모두 제거한 뒤, 콜백이 지정되면 호출합니다.</summary>
    procedure Clear(const AProc: TProc = nil); virtual;
    /// <summary>지정한 키의 존재 여부를 반환합니다.</summary>
    function  Exists(const AKey: K): Boolean; virtual;
    /// <summary>저장된 키와 값 쌍마다 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>); virtual;
    /// <summary>키의 존재 여부를 반환하고, AValue에는 해당 값 또는 키가 없을 때 값 형식의 기본값을 대입합니다.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload; virtual;
    /// <summary>지정한 키의 값을 반환하며, 키가 없으면 값 형식의 기본값을 반환합니다.</summary>
    function  Get(const AKey: K): V; overload; virtual;
    /// <summary>지정한 키의 쌍을 제거한 뒤, 콜백이 지정되면 키를 전달합니다.</summary>
    /// <remarks>주의: 콜백을 지정하면 키가 없어도 호출됩니다.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil); virtual;
    /// <summary>저장된 키와 값 쌍을 배열로 복사해 반환합니다.</summary>
    function  ToArray: TArray<TPair<K, V>>; virtual;

    /// <summary>맵에 저장된 키와 값 쌍의 개수를 반환합니다.</summary>
    property Count: Integer read GetCount;
    /// <summary>키와 값 쌍을 저장하는 내부 딕셔너리를 반환합니다.</summary>
    /// <remarks>주의: 내부 딕셔너리에 직접 접근하면 파생 클래스의 잠금이나 문자열 키 정규화를 우회합니다.</remarks>
    property Items: TObjectDictionary<K, V> read FItems;
    /// <summary>맵에 저장된 모든 키를 배열로 반환합니다.</summary>
    property Keys: TArray<K> read GetKeys;
    /// <summary>맵에 저장된 모든 값을 배열로 반환합니다.</summary>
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

    /// <summary>지정한 객체 소유권과 초기 용량으로 잠금을 사용하는 빈 맵을 만들어 인터페이스로 반환합니다.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<K, V>;

    /// <summary>키와 값을 추가하거나 기존 값을 교체합니다.</summary>
    /// <remarks>콜백을 지정하면 잠금을 유지한 채 키와 값을 전달합니다.</remarks>
    procedure Add(const AKey: K; const AValue: V; const AProc: TProc<K, V> = nil); override;
    /// <summary>잠금 상태에서 저장된 쌍을 모두 제거한 뒤, 콜백이 지정되면 호출합니다.</summary>
    procedure Clear(const AProc: TProc = nil); override;
    /// <summary>잠금 상태에서 지정한 키의 존재 여부를 반환합니다.</summary>
    function  Exists(const AKey: K): Boolean; override;
    /// <summary>잠금 상태에서 키와 값 쌍을 배열로 복사한 뒤, 잠금을 해제하고 각 쌍에 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<TPair<K, V>>); override;
    /// <summary>잠금 상태에서 키의 존재 여부를 반환하고, AValue에는 해당 값 또는 키가 없을 때 값 형식의 기본값을 대입합니다.</summary>
    function  Get(const AKey: K; out AValue: V): Boolean; overload; override;
    /// <summary>잠금 상태에서 지정한 키의 값을 조회하며, 키가 없으면 값 형식의 기본값을 반환합니다.</summary>
    function  Get(const AKey: K): V; overload; override;
    /// <summary>잠금 상태에서 지정한 키의 쌍을 제거한 뒤, 콜백이 지정되면 키를 전달합니다.</summary>
    /// <remarks>주의: 콜백을 지정하면 키가 없어도 잠금 상태에서 호출됩니다.</remarks>
    procedure Remove(const AKey: K; const AProc: TProc<K> = nil); override;
    /// <summary>잠금 상태에서 키와 값 쌍을 배열로 복사해 반환합니다.</summary>
    function  ToArray: TArray<TPair<K, V>>; override;
  end;

  TStringMap<V> = class(TMap<string, V>)
  protected
    {$REGION 'Getter/Setter'}
    /// <summary>저장된 모든 키를 반환합니다.</summary>
    /// <remarks>키는 저장 시 대문자로 정규화되므로, 반환되는 키도 모두 대문자입니다. 원본 대소문자는 보존되지 않습니다.</remarks>
    function  GetKeys: TArray<string>; override;
    {$ENDREGION}
  public
    /// <summary>문자열 키를 대문자로 저장하는 빈 맵을 지정한 객체 소유권과 초기 용량으로 만들어 인터페이스로 반환합니다.</summary>
    class function New(const AOwnsObjects: TDictionaryOwnerships = []; ACapacity: Integer = 0): IMap<string, V>;

    /// <summary>키를 대문자로 변환해 값을 추가하거나 교체합니다.</summary>
    /// <remarks>콜백을 지정하면 대문자로 변환한 키와 값을 전달합니다.</remarks>
    procedure Add(const AKey: string; const AValue: V; const AProc: TProc<string, V> = nil); override;
    /// <summary>지정한 키를 대문자로 변환해 맵에 있는지 확인합니다.</summary>
    function  Exists(const AKey: string): Boolean; override;
    /// <summary>저장된 쌍마다 대문자로 저장된 키와 값을 콜백에 전달합니다.</summary>
    procedure ForEach(const AProc: TProc<TPair<string, V>>); override;
    /// <summary>키를 대문자로 변환해 존재 여부를 반환하고, AValue에는 해당 값 또는 값 형식의 기본값을 대입합니다.</summary>
    function  Get(const AKey: string; out AValue: V): Boolean; overload; override;
    /// <summary>키를 대문자로 변환해 조회하며, 키가 없으면 값 형식의 기본값을 반환합니다.</summary>
    function  Get(const AKey: string): V; overload; override;
    /// <summary>키를 대문자로 변환해 해당 쌍을 제거한 뒤, 콜백이 지정되면 변환한 키를 전달합니다.</summary>
    /// <remarks>주의: 콜백을 지정하면 키가 없어도 호출됩니다.</remarks>
    procedure Remove(const AKey: string; const AProc: TProc<string> = nil); override;
  end;

  IList<T> = interface
    ['{9342C1E4-C7C8-441D-9809-15E061609465}']
    {$REGION 'Getter/Setter'}
    /// <summary>리스트에 저장된 항목의 개수를 반환합니다.</summary>
    function  GetCount: Integer;
    /// <summary>지정한 인덱스에 저장된 항목을 반환합니다.</summary>
    function  GetItem(Index: Integer): T;
    /// <summary>지정한 인덱스의 항목을 새 값으로 교체합니다.</summary>
    procedure SetItem(Index: Integer; const Value: T);
    {$ENDREGION}

    /// <summary>리스트 끝에 값을 추가합니다.</summary>
    procedure Add(const AValue: T);
    /// <summary>리스트의 모든 항목을 제거합니다.</summary>
    procedure Clear;
    /// <summary>지정한 인덱스의 항목을 삭제합니다.</summary>
    procedure Delete(const AIndex: Integer);
    /// <summary>리스트 순서대로 각 항목에 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<T>);
    /// <summary>값과 일치하는 첫 항목의 인덱스를 반환하며, 없으면 -1을 반환합니다.</summary>
    function  IndexOf(const AValue: T): Integer;
    /// <summary>현재 인덱스의 항목을 새 인덱스로 옮기고 사이의 항목을 한 칸씩 이동합니다.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer);
    /// <summary>값과 일치하는 첫 항목을 제거합니다.</summary>
    procedure Remove(const AValue: T);
    /// <summary>리스트의 항목을 현재 순서대로 배열에 복사해 반환합니다.</summary>
    function  ToArray: TArray<T>;

    /// <summary>리스트에 저장된 항목의 개수를 반환합니다.</summary>
    property Count: Integer read GetCount;
    /// <summary>0부터 시작하는 인덱스로 리스트의 항목을 읽거나 교체합니다.</summary>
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

    /// <summary>빈 리스트를 만들어 인터페이스로 반환합니다.</summary>
    class function New: IList<T>;

    /// <summary>리스트 끝에 값을 추가합니다.</summary>
    procedure Add(const AValue: T); virtual;
    /// <summary>리스트의 모든 항목을 제거합니다.</summary>
    procedure Clear; virtual;
    /// <summary>지정한 인덱스의 항목을 삭제합니다.</summary>
    procedure Delete(const AIndex: Integer); virtual;
    /// <summary>리스트 순서대로 각 항목에 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>값과 일치하는 첫 항목의 인덱스를 반환하며, 없으면 -1을 반환합니다.</summary>
    function  IndexOf(const AValue: T): Integer; virtual;
    /// <summary>현재 인덱스의 항목을 새 인덱스로 옮기고 사이의 항목을 한 칸씩 이동합니다.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer); virtual;
    /// <summary>값과 일치하는 첫 항목을 제거합니다.</summary>
    procedure Remove(const AValue: T); virtual;
    /// <summary>리스트의 항목을 현재 순서대로 배열에 복사해 반환합니다.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>리스트에 저장된 항목의 개수를 반환합니다.</summary>
    property Count: Integer read GetCount;
    /// <summary>0부터 시작하는 인덱스로 리스트의 항목을 읽거나 교체합니다.</summary>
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

    /// <summary>객체 소유 여부를 지정해 빈 객체 리스트를 만들어 인터페이스로 반환합니다.</summary>
    class function New(const AOwnsObject: Boolean = True): IList<T>;

    /// <summary>리스트 끝에 객체를 추가합니다.</summary>
    procedure Add(const AValue: T); virtual;
    /// <summary>리스트의 모든 객체를 제거합니다.</summary>
    /// <remarks>리스트가 객체를 소유하면 제거한 객체를 해제합니다.</remarks>
    procedure Clear; virtual;
    /// <summary>지정한 인덱스의 객체를 삭제합니다.</summary>
    /// <remarks>리스트가 객체를 소유하면 제거한 객체를 해제합니다.</remarks>
    procedure Delete(const AIndex: Integer); virtual;
    /// <summary>리스트 순서대로 각 객체를 콜백에 전달합니다.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>지정한 객체가 처음 나타나는 인덱스를 반환하며, 없으면 -1을 반환합니다.</summary>
    function  IndexOf(const AValue: T): Integer; virtual;
    /// <summary>현재 인덱스의 항목을 새 인덱스로 옮기고 사이의 항목을 한 칸씩 이동합니다.</summary>
    procedure Move(const ACurrIndex, ANewIndex: Integer); virtual;
    /// <summary>지정한 객체와 일치하는 첫 항목을 제거합니다.</summary>
    /// <remarks>리스트가 객체를 소유하면 제거한 객체를 해제합니다.</remarks>
    procedure Remove(const AValue: T); virtual;
    /// <summary>객체 참조를 리스트 순서대로 배열에 복사해 반환합니다.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>리스트에 저장된 객체 항목의 개수를 반환합니다.</summary>
    property Count: Integer read GetCount;
    /// <summary>0부터 시작하는 인덱스로 객체를 읽거나 교체합니다.</summary>
    /// <remarks>주의: 리스트가 객체를 소유하면 같은 객체를 다시 대입해도 기존 객체가 해제됩니다.</remarks>
    property Items[Index: Integer]: T read GetItem write SetItem; default;
  end;

  ISet<T> = interface
    ['{0A2D98A1-E1E5-4D7E-BFF0-723B59DBABBE}']
    /// <summary>집합에 저장된 서로 다른 값의 개수를 반환합니다.</summary>
    function  GetCount: Integer;

    /// <summary>집합에 없는 값을 추가하고 실제 추가 여부를 반환합니다.</summary>
    function  Add(const AValue: T): Boolean;
    /// <summary>배열의 값 중 집합에 없는 값을 추가하고 하나라도 추가되면 True를 반환합니다.</summary>
    function  AddRange(const AValues: array of T): Boolean;
    /// <summary>집합에 저장된 값을 모두 제거합니다.</summary>
    procedure Clear;
    /// <summary>지정한 값을 집합에서 제거하고 실제 제거 여부를 반환합니다.</summary>
    function  Delete(const AValue: T): Boolean;
    /// <summary>집합의 값을 배열로 복사한 뒤, 배열의 각 값에 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<T>);
    /// <summary>지정한 값이 집합에 있으면 제거합니다.</summary>
    procedure Remove(const AValue: T);
    /// <summary>집합의 모든 값을 배열로 복사해 반환합니다.</summary>
    function  ToArray: TArray<T>;

    /// <summary>집합에 저장된 서로 다른 값의 개수를 반환합니다.</summary>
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

    /// <summary>빈 집합을 만들어 인터페이스로 반환합니다.</summary>
    class function New: ISet<T>;

    /// <summary>집합에 없는 값을 추가하고 실제 추가 여부를 반환합니다.</summary>
    function  Add(const AValue: T): Boolean; virtual;
    /// <summary>배열의 값 중 집합에 없는 값을 추가하고 하나라도 추가되면 True를 반환합니다.</summary>
    function  AddRange(const AValues: array of T): Boolean; virtual;
    /// <summary>집합에 저장된 값을 모두 제거합니다.</summary>
    procedure Clear; virtual;
    /// <summary>지정한 값을 집합에서 제거하고 실제 제거 여부를 반환합니다.</summary>
    function  Delete(const AValue: T): Boolean; virtual;
    /// <summary>집합의 값을 배열로 복사한 뒤, 배열의 각 값에 콜백을 호출합니다.</summary>
    procedure ForEach(const AProc: TProc<T>); virtual;
    /// <summary>지정한 값이 집합에 있으면 제거합니다.</summary>
    procedure Remove(const AValue: T); virtual;
    /// <summary>집합의 모든 값을 배열로 복사해 반환합니다.</summary>
    function  ToArray: TArray<T>; virtual;

    /// <summary>집합에 저장된 서로 다른 값의 개수를 반환합니다.</summary>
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
