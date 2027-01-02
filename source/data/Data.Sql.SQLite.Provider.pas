/// <summary>
///   SQLite IDatabaseProvider implementation
/// </summary>
unit Data.Sql.SQLite.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.SQLite.Connection,
  Data.Sql.SQLite.Database,
  Data.Sql.SQLite.Dialect,
  Data.Sql.SQLite.Types;
{$ENDREGION}

type
  /// <summary>
  ///   SQLite provider implementation
  /// </summary>
  TSQLiteDatabaseProvider = class(TBaseProvider)
  protected
    FFilePath: string;

    { TBaseProvider hooks }
    function  DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function  GetColumnNames(const ATable: string): TArray<string>; override;
    function  GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    function  CommentsSql: string; override;
    function  CurrentSchemaSql: string; override;
    procedure InvalidateSchemaCache; override;

    /// <summary>
    ///   Concrete SQLite database object (for internal use by subclasses).
    /// </summary>
    function  SQLiteDatabase: TSQLiteDatabase; inline;
  public
    constructor Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — engine-specific implementation }
    function  GetDisplayName: string; override;
    /// <summary>Returns the SQLite database file path kept when the provider was created.</summary>
    function  GetFilePath: string; override;
    /// <summary>Returns the SQLite identifier sqlite used for icon lookup.</summary>
    function  GetIconName: string; override;
    /// <summary>Returns an HTML hint showing the file name, directory and connection state.</summary>
    function  GetHintText: string; override;
    /// <summary>Returns table and view names and types, excluding items whose names start with _sc_.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Returns the type, default value, key and generated column information of table columns.</summary>
    /// <remarks>Warning: the auto-increment flag is judged by whether it is an INTEGER primary key; the
    /// AUTOINCREMENT declaration is not checked.</remarks>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Returns the names, member columns and uniqueness of the indexes belonging to a table.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>Returns the trigger names attached to the given table.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Returns the journal mode, page size, cache size, foreign key check setting and lock wait time.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>Returns the current AUTOINCREMENT value per table recorded in sqlite_sequence, in name order.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Always returns an empty array for a function list query.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>Always returns an empty array for a stored procedure list query.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>Returns the stored table creation SQL, adding line breaks to format it if it is one line.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>Generates insert and conflict handling SQL based on the table's columns and primary key.</summary>
    /// <remarks>Without a primary key, generates only INSERT; if there is only the primary key, uses DO NOTHING on
    /// conflict.</remarks>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>Returns the table's WITHOUT ROWID, STRICT and CHECK settings and per-column constraint and reference
/// information.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Returns the foreign key source columns, referenced table and columns, and update and delete
/// rules.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>Queries the comment stored in _sc_metadata by object type, name and sub-name.</summary>
    /// <returns>The stored comment. An empty string if there is no connection or metadata table.</returns>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Creates _sc_metadata if needed and stores the comment for the object type, name and sub-name.</summary>
    /// <remarks>Warning: when disconnected, saving is skipped without an error.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>Checks whether the currently connected database has the _sc_metadata table for storing
/// comments.</summary>
    function  HasCommentTable: Boolean; override;

    { SQLite-specific override — overrides the base implementation.
      GetRowCount intentionally uses the raw handle + TSQLiteQuery.Execute,
      GetDistinctValues uses MetaHandle for thread affinity. }
    /// <summary>Queries the total row count of the given table with COUNT(*) on the primary SQLite handle.</summary>
    /// <returns>Total row count. -1 if the row count cannot be obtained from the query result.</returns>
    function  GetRowCount(const ATable: string): Int64; override;
    /// <summary>Returns the distinct non-NULL values of the given column as strings.</summary>
    /// <param name="ALimit">Maximum number of returned values. 0 or less does not limit the number.</param>
    /// <param name="ASampleRows">Maximum number of rows to read before removing duplicates. 0 or less applies no
    /// sample limit.</param>
    function  GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>; override;

    /// <summary>
    ///   Internal SQLite database object (for engine-specific features such as query execution)
    /// </summary>
    property Database: TSQLiteDatabase read SQLiteDatabase;
  end;

  /// <summary>
  ///   SQLite provider factory
  /// </summary>
  TSQLiteProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens the given SQLite file, sets the key if a password is given, and returns a provider that owns the
/// database.</summary>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

{ Keep ordinary paths intact. Only explicit SQLite options require a file URI. }
function SQLitePathWithOptions(const APath: string; AOptions: TStrings; AReadOnly: Boolean = False): string;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Drivers,
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.QueryResult,
  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Export,
  Data.Sql.SQLite.Query,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

/// <summary>
///   한 줄 DDL을 읽기 좋게 포매팅합니다.
/// </summary>
function FormatDDL(const ADDL: string): string;
var
  LSB: TStringBuilder;
  LDepth: Integer;
  I, LLen: Integer;
  C: Char;
  LInStr: Boolean;
begin
  LSB := TStringBuilder.Create;
  try
    LDepth := 0;
    LInStr := False;
    LLen := Length(ADDL);
    I := 1;
    while I <= LLen do
    begin
      C := ADDL[I];

      { 문자열 리터럴 안에서는 포매팅 안 함 }
      if C = '''' then
        LInStr := not LInStr;

      if LInStr then
      begin
        LSB.Append(C);
        Inc(I);
        Continue;
      end;

      if C = '(' then
      begin
        Inc(LDepth);
        if LDepth = 1 then
        begin
          LSB.AppendLine(' (');
          LSB.Append('  ');
        end
        else
          LSB.Append(C);
      end
      else
      if C = ')' then
      begin
        Dec(LDepth);
        if LDepth = 0 then
        begin
          LSB.AppendLine;
          LSB.Append(')');
        end
        else
          LSB.Append(C);
      end
      else
      if (C = ',') and (LDepth = 1) then
      begin
        LSB.Append(',');
        LSB.AppendLine;
        LSB.Append('  ');
        { 쉼표 뒤 공백 스킵 }
        while (I + 1 <= LLen) and (ADDL[I + 1] = ' ') do
          Inc(I);
      end
      else
        LSB.Append(C);

      Inc(I);
    end;
    Result := LSB.ToString.TrimRight;
  finally
    LSB.Free;
  end;
end;

{$REGION 'TSQLiteDatabaseProvider'}

constructor TSQLiteDatabaseProvider.Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FFilePath := ADatabase.FilePath;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TSQLiteDialect.Create;
  FConnection := TSQLiteConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TSQLiteDatabaseProvider.SQLiteDatabase: TSQLiteDatabase;
begin
  Result := TSQLiteDatabase(FDatabase);
end;

function TSQLiteDatabaseProvider.DatabaseConnected: Boolean;
begin
  Result := SQLiteDatabase.Connected;
end;

procedure TSQLiteDatabaseProvider.CloseDatabase;
begin
  SQLiteDatabase.Close;
end;

procedure TSQLiteDatabaseProvider.InvalidateSchemaCache;
begin
  SQLiteDatabase.InvalidateSchemaCache;
end;

function TSQLiteDatabaseProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TColumnInfoArray;
begin
  { SQLite 의 GetColumns 순서를 그대로 유지 — Generate* SQL 의 컬럼 순서가
    리팩토링 전과 byte-identical 해야 한다. }
  LCols := SQLiteDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TSQLiteDatabaseProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TColumnInfoArray;
begin
  LCols := SQLiteDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TSQLiteDatabaseProvider.RegisterCommands;
begin
  FCommandRouter.Add('optimize',
    function(const AParams: string): string
    begin
      SQLiteDatabase.Execute('VACUUM');
      Result := 'ok';
    end);

  FCommandRouter.Add('analyze',
    function(const AParams: string): string
    begin
      SQLiteDatabase.Execute('ANALYZE');
      Result := 'ok';
    end);

  FCommandRouter.Add('check_integrity',
    function(const AParams: string): string
    begin
      var LResult := Data.Sql.SQLite.Query.TSQLiteQuery.Execute(
        SQLiteDatabase.Handle, 'PRAGMA integrity_check');
      try
        if LResult.Success and (LResult.Rows.Count > 0) and (Length(LResult.Rows[0]) > 0) then
          Result := LResult.Rows[0][0]
        else
        if not LResult.Success then
          Result := LResult.ErrorMessage
        else
          Result := 'ok';
      finally
        LResult.Free;
      end;
    end);

  FCommandRouter.Add('rekey',
    function(const AParams: string): string
    begin
      { primary 에 직접 PRAGMA rekey 하면 worker 연결이 옛 키로 남아 재암호화 후
        복호화에 실패한다. 정식 API 를 태워 worker 재연결까지 처리한다. }
      SQLiteDatabase.ReKey(AParams);
      Result := 'ok';
    end);

  FCommandRouter.Add('backup',
    function(const AParams: string): string
    begin
      Result := '';
      if AParams <> '' then
      begin
        { RC 를 무시하면 백업 실패가 성공으로 오인되어 데이터 손실을 부른다.
          BackupToFile 은 실패 시 ESQLiteError 를 던지므로 조용한 실패가 없다. }
        SQLiteDatabase.BackupToFile(AParams);
        Result := 'ok';
      end;
    end);

  FCommandRouter.Add('sql_dump',
    function(const AParams: string): string
    begin
      Result := '';
      if AParams <> '' then
      begin
        Data.Sql.SQLite.Export.TSQLiteDump.DumpDatabase(SQLiteDatabase.Handle, AParams);
        Result := 'ok';
      end;
    end);
end;

function TSQLiteDatabaseProvider.GetDisplayName: string;
begin
  Result := 'SQLite 3';
end;

function TSQLiteDatabaseProvider.GetFilePath: string;
begin
  Result := FFilePath;
end;

function TSQLiteDatabaseProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;');
  end;

begin
  var LName := Esc(ExtractFileName(FFilePath));
  var LDir := Esc(ExtractFilePath(FFilePath));
  var LStatus: string;
  var LStatusColor: string;
  if GetConnected then
  begin
    LStatus := SLang('nav.connected');
    LStatusColor := '#80C080';
  end
  else
  begin
    LStatus := SLang('nav.disconnected');
    LStatusColor := '#E08080';
  end;

  Result := '<html><b>' + LName + '</b><br>' +
    '<span style="color:#909090">' + LDir + '</span><br>' +
    '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
end;

function TSQLiteDatabaseProvider.GetIconName: string;
begin
  Result := TDialects.SQLite;
end;

function TSQLiteDatabaseProvider.GetTables: TArray<TNavTableInfo>;
var
  LSrc: TTableInfoArray;
  LCount: Integer;
begin
  LSrc := SQLiteDatabase.GetTables;
  SetLength(Result, Length(LSrc));
  LCount := 0;
  for var I := 0 to High(LSrc) do
  begin
    { _sc_ 접두어 테이블(메타데이터)은 네비게이터에서 숨김 }
    if LSrc[I].Name.StartsWith('_sc_') then
      Continue;

    Result[LCount].Name := LSrc[I].Name;
    Result[LCount].TableType := LSrc[I].TableType;
    Inc(LCount);
  end;
  SetLength(Result, LCount);
end;

function TSQLiteDatabaseProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
var
  LDetail: TTableDetail;
begin
  { GetTableInfo 의 컬럼 데이터는 GetColumns + GetForeignKeys 의 상위집합이다 —
    Name/ColType/NotNull/PK/HasDefault/DefaultValue/Generated 에 더해 per-column
    FKTable/FKColumn 까지 포함한다 (DLL 의 LumiSqlite_GetTableInfo 가 fk_table/fk_column
    필드를 직접 채움). 따라서 GetColumns + GetForeignKeys 두 호출을 제거하고
    GetTableInfo 단일 호출로 컬럼 배열을 구성한다. AutoIncrement 는 원래도
    GetTableInfo 의 PK/ColType 으로 계산했다. }
  LDetail := SQLiteDatabase.GetTableInfo(ATable);

  SetLength(Result, Length(LDetail.Columns));
  for var I := 0 to High(LDetail.Columns) do
  begin
    Result[I].Name := LDetail.Columns[I].Name;
    Result[I].ColType := LDetail.Columns[I].ColType;
    Result[I].NotNull := LDetail.Columns[I].NotNull;
    Result[I].PK := LDetail.Columns[I].PK;
    Result[I].HasDefault := LDetail.Columns[I].HasDefault;
    Result[I].DefaultValue := LDetail.Columns[I].DefaultValue;
    Result[I].Generated := LDetail.Columns[I].Generated;
    Result[I].AutoIncrement := (LDetail.Columns[I].PK > 0) and SameText(LDetail.Columns[I].ColType, 'INTEGER');
    Result[I].FKTable := LDetail.Columns[I].FKTable;
    Result[I].FKColumn := LDetail.Columns[I].FKColumn;
  end;
end;

function TSQLiteDatabaseProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
var
  LSrc: TIndexInfoArray;
begin
  LSrc := SQLiteDatabase.GetIndexes(ATable);
  SetLength(Result, Length(LSrc));
  for var I := 0 to High(LSrc) do
  begin
    Result[I].Name := LSrc[I].Name;
    Result[I].Columns := LSrc[I].Columns;
    Result[I].IsUnique := LSrc[I].IsUnique;
    Result[I].IsPartial := LSrc[I].IsPartial;
  end;
end;

function TSQLiteDatabaseProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
var
  LSrc: TTriggerInfoArray;
begin
  LSrc := SQLiteDatabase.GetTriggers(ATable);
  SetLength(Result, Length(LSrc));
  for var I := 0 to High(LSrc) do
    Result[I].Name := LSrc[I].Name;
end;

function TSQLiteDatabaseProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  SetLength(Result, 5);
  Result[0].Name := 'journal_mode';  Result[0].Value := SQLiteDatabase.GetJournalMode;
  Result[1].Name := 'page_size';     Result[1].Value := SQLiteDatabase.GetPragma('page_size');
  Result[2].Name := 'cache_size';    Result[2].Value := SQLiteDatabase.GetPragma('cache_size');
  Result[3].Name := 'foreign_keys';  Result[3].Value := SQLiteDatabase.GetPragma('foreign_keys');
  Result[4].Name := 'busy_timeout';  Result[4].Value := SQLiteDatabase.GetPragma('busy_timeout');
end;

function TSQLiteDatabaseProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TSQLiteDatabaseProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TSQLiteDatabaseProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  { made with the first AUTOINCREMENT table }
  if FConnection.QueryInt('SELECT count(*) FROM sqlite_master WHERE name = ''sqlite_sequence''') = 0 then
    Exit;

  var LQR := ListOf('SELECT name, seq FROM sqlite_sequence ORDER BY name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].CurrentValue := StrToInt64Def(LQR.GetCell(1, I), 0);
    Result[I].Increment := 1;
  end;
end;

function TSQLiteDatabaseProvider.GetRowCount(const ATable: string): Int64;
var
  LResult: TQueryResult;
begin
  Result := -1;
  LResult := TSQLiteQuery.Execute(SQLiteDatabase.Handle, 'SELECT COUNT(*) FROM ' + FDialect.QuoteIdentifier(ATable));
  try
    if LResult.Success and LResult.IsSelect and (LResult.Rows.Count > 0)
      and (Length(LResult.Rows[0]) > 0) then
      Result := StrToInt64Def(LResult.Rows[0][0], -1);
  finally
    LResult.Free;
  end;
end;

function TSQLiteDatabaseProvider.GetDDL(const ATable: string): string;
begin
  Result := SQLiteDatabase.GetTableSQL(ATable);
  { 한 줄 DDL 포매팅 — CREATE TABLE t(a,b,c) → 컬럼별 줄바꿈 }
  if (Result <> '') and (not Result.Contains(#10)) then
    Result := FormatDDL(Result);
end;

function TSQLiteDatabaseProvider.GenerateUpsert(const ATable: string): string;
var
  LSrc: TColumnInfoArray;
  LCols: TUpsertCols;
begin
  InvalidateSchemaCache;
  LSrc := SQLiteDatabase.GetColumns(ATable);
  LCols := Default(TUpsertCols);
  for var I := 0 to High(LSrc) do
  begin
    LCols.All := LCols.All + [LSrc[I].Name];
    if LSrc[I].PK > 0 then
      LCols.PKs := LCols.PKs + [LSrc[I].Name]
    else
      LCols.NonPKs := LCols.NonPKs + [LSrc[I].Name];
  end;
  Result := TSQLUpsertBuilder.BuildOnConflict(FDialect, ATable, LCols, 'excluded');
end;

function TSQLiteDatabaseProvider.GetTableDetail(const ATable: string): TNavTableDetail;
var
  LSrc: TTableDetail;
  LCols: TArray<TNavColumnDetail>;
begin
  LSrc := SQLiteDatabase.GetTableInfo(ATable);
  Result.Name := LSrc.Name;
  Result.WithoutRowId := LSrc.WithoutRowId;
  Result.IsStrict := LSrc.IsStrict;
  Result.TableChecks := LSrc.TableChecks;

  SetLength(LCols, Length(LSrc.Columns));
  for var I := 0 to High(LSrc.Columns) do
  begin
    LCols[I].Cid := LSrc.Columns[I].Cid;
    LCols[I].Name := LSrc.Columns[I].Name;
    LCols[I].ColType := LSrc.Columns[I].ColType;
    LCols[I].PK := LSrc.Columns[I].PK;
    LCols[I].NotNull := LSrc.Columns[I].NotNull;
    LCols[I].IsUnique := LSrc.Columns[I].IsUnique;
    LCols[I].DefaultValue := LSrc.Columns[I].DefaultValue;
    LCols[I].HasDefault := LSrc.Columns[I].HasDefault;
    LCols[I].FKTable := LSrc.Columns[I].FKTable;
    LCols[I].FKColumn := LSrc.Columns[I].FKColumn;
    LCols[I].FKOnUpdate := LSrc.Columns[I].FKOnUpdate;
    LCols[I].FKOnDelete := LSrc.Columns[I].FKOnDelete;
    LCols[I].CheckExpr := LSrc.Columns[I].CheckExpr;
    LCols[I].Collation := LSrc.Columns[I].Collation;
    LCols[I].Generated := LSrc.Columns[I].Generated;
  end;
  Result.Columns := LCols;
end;

function TSQLiteDatabaseProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
var
  LSrc: TForeignKeyInfoArray;
  LResult: TArray<TNavForeignKeyInfo>;
begin
  LSrc := SQLiteDatabase.GetForeignKeys(ATable);
  SetLength(LResult, Length(LSrc));
  for var I := 0 to High(LSrc) do
  begin
    LResult[I].FromColumn := LSrc[I].FromColumn;
    LResult[I].ToTable := LSrc[I].ToTable;
    LResult[I].ToColumn := LSrc[I].ToColumn;
    LResult[I].OnUpdate := LSrc[I].OnUpdate;
    LResult[I].OnDelete := LSrc[I].OnDelete;
  end;
  Result := LResult;
end;

function TSQLiteDatabaseProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  if (FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists then
    Result := SQLiteDatabase.GetComment(AType, AName, ASubName)
  else
    Result := '';
end;

procedure TSQLiteDatabaseProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if (FDatabase <> nil) and SQLiteDatabase.Connected then
  begin
    SQLiteDatabase.CommentTableEnsure;
    SQLiteDatabase.SetComment(AType, AName, ASubName, AComment);
  end;
end;

function TSQLiteDatabaseProvider.CommentsSql: string;
begin
  // 앱이 DB 안 _sc_metadata 에 적어 두는 주석(GetComment 와 같은 출처). 표가 없으면 주석이 없는 것이다.
  if not ((FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists) then
  begin
    Exit('');
  end;

  Result := '''
    SELECT name, COALESCE(subname, ''), comment
      FROM _sc_metadata
     WHERE type IN ('table', 'column')
    ''';
end;

function TSQLiteDatabaseProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT ''main''';
end;

function TSQLiteDatabaseProvider.HasCommentTable: Boolean;
begin
  Result := (FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists;
end;

function TSQLiteDatabaseProvider.GetDistinctValues(const ATable, AColumn: string; ALimit: Integer;
  ASampleRows: Integer): TArray<string>;
begin
  Result := [];
  if (FDatabase = nil) or not SQLiteDatabase.Connected then
    Exit;

  var LSQL := BuildDistinctSql(ATable, AColumn, ASampleRows);

  { 메타데이터성 DISTINCT 는 메타 핸들 사용 — Primary 를 UI 쿼리용으로 보호.
    메타 핸들 접근은 메타데이터 조회(GetTables/GetColumns 등)와 동일하게
    FMetaCS 로 직렬화해야 lumisqlite.dll 내부 stmt 공유 상태 corruption 을 막는다.
    :memory: 등에서 메타 핸들이 Primary 로 폴백할 때 UI 쿼리와의 경합도 같은 락으로 보호.
    핸들 스냅샷도 반드시 락 안에서 떠야 Close 가 락 안에서 worker 를 파괴/nil 화하는
    것과 경합하지 않는다 (TOCTOU 차단). MetaHandle 은 Worker 없으면 Primary 로 폴백. }
  SQLiteDatabase.LockMeta;
  try
    var LHandle := SQLiteDatabase.MetaHandle;
    if LHandle = nil then
    begin
      Exit;
    end;

    var LResult := TSQLiteQuery.Execute(LHandle,
      FDialect.BuildSelectLimit(LSQL, ALimit));
    try
      if LResult.Success and LResult.IsSelect then
      begin
        SetLength(Result, LResult.Rows.Count);
        for var I := 0 to LResult.Rows.Count - 1 do
        begin
          if Length(LResult.Rows[I]) > 0 then
            Result[I] := LResult.Rows[I][0];
        end;
      end;
    finally
      LResult.Free;
    end;
  finally
    SQLiteDatabase.UnlockMeta;
  end;
end;

{$ENDREGION}

{$REGION 'TSQLiteProviderFactory'}

function SQLitePathWithOptions(const APath: string; AOptions: TStrings; AReadOnly: Boolean): string;
begin
  Result := APath;
  if (APath = '') or (APath = ':memory:') or APath.StartsWith('file:', True) then
    Exit;
  var Mode := LowerCase(Trim(AOptions.Values['mode']));
  var Cache := LowerCase(Trim(AOptions.Values['cache']));
  if (Mode = '') and (Cache = '') then
    Exit;
  if (Mode <> '') and (Mode <> 'ro') and (Mode <> 'rw') and (Mode <> 'rwc') then
    raise EArgumentException.Create('SQLite mode: ro, rw, or rwc');
  if (Cache <> '') and (Cache <> 'private') and (Cache <> 'shared') then
    raise EArgumentException.Create('SQLite cache: private or shared');
  if AReadOnly then
    Mode := 'ro';

  var Path := APath.Replace('%', '%25').Replace('#', '%23').Replace('?', '%3F').Replace('', '/');
  if Path.StartsWith('//') then
    Path := '//' + Path;
  Result := 'file:' + Path;
  if Mode <> '' then
    Result := Result + '?mode=' + Mode;
  if Cache <> '' then
    Result := Result + (if Mode = '' then '?' else '&') + 'cache=' + Cache;
end;

function TSQLiteProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TSQLiteDatabase;
begin
  LDB := TSQLiteDatabase.Create;
  try
    LDB.Open(AFilePath, LumiSqlite_OPEN_READWRITE or LumiSqlite_OPEN_CREATE or LumiSqlite_OPEN_WAL, APassword);
  except
    LDB.Free;
    raise;
  end;

  Result := TSQLiteDatabaseProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.SQLite, TSQLiteProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbSQLite, 'SQLite', TDialects.SQLite, 'sqlite'));

finalization
  UnregisterDatabaseDriver(dbSQLite);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.SQLite);

end.
