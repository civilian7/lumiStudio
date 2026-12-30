/// <summary>
///   Common schema cache of the server DB (PostgreSQL/MySQL/ODBC/Oracle) Database wrappers.
///   It is the cache scaffolding each *.Database.pas held as copy-and-paste
///   (5 cache dictionaries + table list + critical section + generation counter +
///    Invalidate* + the per-method lock-capture-store dance), extracted.
///   SQLite is intentionally excluded because it uses a different locking model that wraps the whole method body
///   in a single FMetaCS — the SQLite cache stays as is in Data.Sql.SQLite.Database.
///   Behavior invariants:
///   - GetOrLoad returns the cached value on a cache hit; on a miss it captures the current generation (LGen),
///     releases the lock and calls ALoader — ALoader does the DLL call + JSON parsing.
///   - If the generation has changed at the time of loading (an invalidation happened meanwhile), loading is
///     abandoned to prevent a stale cache. This 'store only when the generation is unchanged' rule is the result
///     of a bug fix, so it is preserved exactly.
/// </summary>
unit Data.Sql.SchemaCache;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.SyncObjsExt;
{$ENDREGION}

type
  /// <summary>
  ///   Schema cache loader callback. Fills the result into var AResult and returns as Boolean whether to store
  ///   that result in the cache (False = partial result — not stored).
  ///   Anonymous methods (reference to) support var parameters, so the result can be passed
  ///   without copying the value.
  /// </summary>
  TSchemaLoader<T> = reference to function(var AResult: T): Boolean;

  /// <summary>
  ///   How a table name is turned into a cache key. Matched to whether the engine distinguishes the case of table
  ///   names. <c>skcFold</c>, for case-insensitive engines (MSSQL), folds to uppercase to gather one table into
  ///   one key, and <c>skcExact</c>, for case-sensitive engines (PostgreSQL, Oracle, MySQL on Linux), uses the
  ///   received name as is as the key.
  /// </summary>
  /// <remarks>
  ///   Warning: in PostgreSQL the received name is the name written in the catalog (metadata queries compare it as
  ///   is with <c>table_name = $1</c>). Folding it again to lowercase like an unquoted identifier puts the result
  ///   of <c>"Users"</c> into the key of
  ///   <c>users</c>, so the two tables return each other's columns.
  /// </remarks>
  TSchemaKeyCase = (
    skcFold,   // folds to uppercase
    skcExact   // used as is
  );

  /// <summary>
  ///   Schema metadata cache for server DB Database wrappers.
  ///   The 5 per-table caches (column/index/FK/trigger/table detail) are owned directly as concrete-type
  ///   dictionaries, since the 4 server engines use the same TSCNav* types.
  ///   The table list is a single entry, so it is managed in a separate field.
  /// </summary>
  TSchemaCache = class
  private
    FCS: TLock;
    FGen: Int64;
    FKeyCase: TSchemaKeyCase;
    FColumns: TDictionary<string, TArray<TNavColumnInfo>>;
    FForeignKeys: TDictionary<string, TArray<TNavForeignKeyInfo>>;
    FIndexes: TDictionary<string, TArray<TNavIndexInfo>>;
    FTableInfo: TDictionary<string, TNavTableDetail>;
    FTriggers: TDictionary<string, TArray<TNavTriggerInfo>>;
    FTables: TArray<TNavTableInfo>;
    FTablesValid: Boolean;
  public
    /// <summary>Creates the cache.</summary>
    /// <param name="AKeyCase">How table names are turned into keys. Matched to the engine's case rules.</param>
    constructor Create(AKeyCase: TSchemaKeyCase = skcFold);
    destructor Destroy; override;

    /// <summary>Turns a table name into a cache key in the given way.</summary>
    /// <param name="ATable">Table name</param>
    /// <param name="AKeyCase">How the key is made</param>
    /// <returns>Cache key</returns>
    class function MakeKey(const ATable: string; AKeyCase: TSchemaKeyCase): string; static;
    /// <summary>Turns a table name into this cache's key. Make the key of <see cref="GetOrLoad"/> with this.</summary>
    /// <param name="ATable">Table name</param>
    /// <returns>Cache key</returns>
    function KeyOf(const ATable: string): string;

    /// <summary>
    ///   Invalidates the whole schema metadata cache (all tables).
    ///   Called after DDL execution / at connection end / on explicit refresh.
    /// </summary>
    procedure InvalidateAll;
    /// <summary>
    ///   Invalidates only the schema metadata cache of a particular table.
    ///   The table list cache is invalidated too (a table may have been added or deleted).
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    procedure InvalidateTable(const ATable: string);

    /// <summary>
    ///   Gets per-table metadata from the cache, or on a miss loads it with ALoader. Lock → on a cache hit return
    ///   the cached value → on a miss capture the current generation →
    ///   unlock → call ALoader (DLL call + JSON parsing) → lock → store only when the generation is unchanged and
    ///   ALoader returned True → unlock.
    ///   ALoader fills the result into var Result and returns as Boolean "whether to store it in the cache".
    ///   This preserves exactly the two non-storing paths of the original (early exit on LArr=nil, ODS logging
    ///   after an exception) — if ALoader returns False, the partial result is returned as is but not loaded into
    ///   the cache.
    /// </summary>
    /// <param name="ADict">
    ///   Target cache dictionary (one of the fields owned by this instance)
    /// </param>
    /// <param name="AKey">
    ///   Cache key (made with <see cref="KeyOf"/>)
    /// </param>
    /// <param name="ALoader">
    ///   Callback that on a miss fills var Result and returns whether to store
    /// </param>
    /// <returns>
    ///   Cached value or newly loaded value
    /// </returns>
    function GetOrLoad<T>(ADict: TDictionary<string, T>; const AKey: string; const ALoader: TSchemaLoader<T>): T;

    /// <summary>
    ///   Gets the table list from the cache, or on a miss loads it with ALoader.
    ///   Follows the same generation-unchanged + whether-to-store rules as GetOrLoad.
    /// </summary>
    /// <param name="ALoader">
    ///   Callback that fills var Result and returns whether to store
    /// </param>
    /// <returns>
    ///   Cached table list or newly loaded list
    /// </returns>
    function GetOrLoadTables(const ALoader: TSchemaLoader<TArray<TNavTableInfo>>): TArray<TNavTableInfo>;

    /// <summary>
    ///   Table column cache dictionary.
    /// </summary>
    property Columns: TDictionary<string, TArray<TNavColumnInfo>> read FColumns;
    /// <summary>
    ///   Table foreign key cache dictionary.
    /// </summary>
    property ForeignKeys: TDictionary<string, TArray<TNavForeignKeyInfo>> read FForeignKeys;
    /// <summary>
    ///   Table index cache dictionary.
    /// </summary>
    property Indexes: TDictionary<string, TArray<TNavIndexInfo>> read FIndexes;
    /// <summary>
    ///   Unified table detail cache dictionary.
    /// </summary>
    property TableInfo: TDictionary<string, TNavTableDetail> read FTableInfo;
    /// <summary>
    ///   Table trigger cache dictionary.
    /// </summary>
    property Triggers: TDictionary<string, TArray<TNavTriggerInfo>> read FTriggers;
  end;

implementation

{$REGION 'TSchemaCache'}
constructor TSchemaCache.Create(AKeyCase: TSchemaKeyCase);
begin
  inherited Create;

  FGen := 0;
  FKeyCase := AKeyCase;
  FTables := nil;
  FTablesValid := False;
  FColumns := TDictionary<string, TArray<TNavColumnInfo>>.Create;
  FForeignKeys := TDictionary<string, TArray<TNavForeignKeyInfo>>.Create;
  FIndexes := TDictionary<string, TArray<TNavIndexInfo>>.Create;
  FTriggers := TDictionary<string, TArray<TNavTriggerInfo>>.Create;
  FTableInfo := TDictionary<string, TNavTableDetail>.Create;
end;

destructor TSchemaCache.Destroy;
begin
  FColumns.Free;
  FForeignKeys.Free;
  FIndexes.Free;
  FTriggers.Free;
  FTableInfo.Free;

  inherited;
end;

class function TSchemaCache.MakeKey(const ATable: string; AKeyCase: TSchemaKeyCase): string;
begin
  if AKeyCase = skcExact then
  begin
    Exit(ATable);
  end;

  Result := UpperCase(ATable);
end;

function TSchemaCache.KeyOf(const ATable: string): string;
begin
  Result := MakeKey(ATable, FKeyCase);
end;

procedure TSchemaCache.InvalidateAll;
begin
  FCS.Enter;
  try
    FTables := nil;
    FTablesValid := False;
    FColumns.Clear;
    FForeignKeys.Clear;
    FIndexes.Clear;
    FTriggers.Clear;
    FTableInfo.Clear;
    { 세대 증가 — 진행 중인 fetch 가 이후 stale 데이터를 적재하지 못하게 한다. }
    Inc(FGen);
  finally
    FCS.Leave;
  end;
end;

procedure TSchemaCache.InvalidateTable(const ATable: string);
var
  LKey: string;
begin
  LKey := KeyOf(ATable);

  FCS.Enter;
  try
    FColumns.Remove(LKey);
    FForeignKeys.Remove(LKey);
    FIndexes.Remove(LKey);
    FTriggers.Remove(LKey);
    FTableInfo.Remove(LKey);
    { 테이블 목록은 단일 테이블 변경으로도 무효해질 수 있음 (RENAME 등). }
    FTables := nil;
    FTablesValid := False;
    { 세대 증가 — 진행 중인 fetch 가 이후 stale 데이터를 적재하지 못하게 한다. }
    Inc(FGen);
  finally
    FCS.Leave;
  end;
end;

function TSchemaCache.GetOrLoad<T>(ADict: TDictionary<string, T>; const AKey: string; const ALoader: TSchemaLoader<T>): T;
var
  LGen: Int64;
  LStore: Boolean;
begin
  { 캐시 적중 — DLL 호출/JSON 파싱 생략. 미적중 시 현재 세대 캡처.
    적중 체크는 순수 읽기라 공유(read) 락 — 다중 reader 동시 진행, writer(Invalidate/store)만 배타. }
  FCS.EnterRead;
  try
    if ADict.TryGetValue(AKey, Result) then
      Exit;
    LGen := FGen;
  finally
    FCS.LeaveRead;
  end;

  { 락 밖에서 DLL 호출 + JSON 파싱. ALoader 가 Result 를 채우고 저장 여부 반환. }
  LStore := ALoader(Result);

  { 적재 — DLL 호출 중 무효화가 없었고(세대 불변) ALoader 가 저장을 지시했을 때만. }
  if LStore then
  begin
    FCS.Enter;
    try
      if LGen = FGen then
        ADict.AddOrSetValue(AKey, Result);
    finally
      FCS.Leave;
    end;
  end;
end;

function TSchemaCache.GetOrLoadTables(const ALoader: TSchemaLoader<TArray<TNavTableInfo>>): TArray<TNavTableInfo>;
var
  LGen: Int64;
  LStore: Boolean;
begin
  { 캐시 적중 — DLL 호출/JSON 파싱 생략. 미적중 시 현재 세대 캡처.
    적중 체크는 순수 읽기라 공유(read) 락 — 다중 reader 동시 진행, writer(Invalidate/store)만 배타. }
  FCS.EnterRead;
  try
    if FTablesValid then
      Exit(FTables);
    LGen := FGen;
  finally
    FCS.LeaveRead;
  end;

  { 락 밖에서 DLL 호출 + JSON 파싱. ALoader 가 Result 를 채우고 저장 여부 반환. }
  LStore := ALoader(Result);

  { 적재 — DLL 호출 중 무효화가 없었고(세대 불변) ALoader 가 저장을 지시했을 때만. }
  if LStore then
  begin
    FCS.Enter;
    try
      if LGen = FGen then
      begin
        FTables := Result;
        FTablesValid := True;
      end;
    finally
      FCS.Leave;
    end;
  end;
end;

{$ENDREGION}

end.
