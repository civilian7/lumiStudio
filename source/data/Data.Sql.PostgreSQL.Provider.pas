/// <summary>
///   PostgreSQL IDatabaseProvider implementation
/// </summary>
unit Data.Sql.PostgreSQL.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.PostgreSQL.Connection,
  Data.Sql.PostgreSQL.Database,
  Data.Sql.PostgreSQL.Dialect,
  Data.Sql.PostgreSQL.Types;
{$ENDREGION}

type
  /// <summary>
  ///   PostgreSQL provider implementation
  /// </summary>
  TPgProvider = class(TBaseProvider)
  protected
    { TBaseProvider hooks }
    function DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function GetColumnNames(const ATable: string): TArray<string>; override;
    function GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    function  CommentsSql: string; override;
    function  CurrentSchemaSql: string; override;
    function  OtherSchemaColumnsSql: string; override;
    procedure InvalidateSchemaCache; override;

    /// <summary>
    ///   Concrete PostgreSQL database object (for internal use by subclasses).
    /// </summary>
    function PgDatabase: TPgDatabase; inline;
  public
    constructor Create(ADatabase: TPgDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — engine-specific implementation }
    function GetDisplayName: string; override;
    /// <summary>Stored PostgreSQL connection URI.</summary>
    function GetFilePath: string; override;
    /// <summary>The navigator's PostgreSQL icon key (postgresql).</summary>
    function GetIconName: string; override;
    /// <summary>HTML hint with the database name, server address, user and connection state. Also shows a connected
/// non-default schema.</summary>
    function GetHintText: string; override;

    /// <summary>Names and types of the ordinary, partitioned and foreign tables and the views and materialized views
/// in the active schema.</summary>
    function GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Column names, data types, nullability, default values and primary key information of the given
/// table.</summary>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Index names, uniqueness and member columns of the given table.</summary>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>Trigger names of the given table in the active schema. If the table name is empty, the distinct
/// trigger names of the whole schema.</summary>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Version and maximum connections of the connected server, encoding and collation of the current
/// database.</summary>
    function GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>Names and increments of the queryable sequences, excluding pg_catalog and information_schema.</summary>
    /// <remarks>Warning: CurrentValue is always 0 regardless of the actual sequence value.</remarks>
    function GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Names, return data types and implementation languages of the queryable functions, excluding
/// pg_catalog and information_schema.</summary>
    function GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>Names of the queryable procedures, excluding pg_catalog and information_schema.</summary>
    function GetProcedures: TArray<TNavRoutineInfo>; override;

    /// <summary>A CREATE TABLE statement reconstructed from columns and primary key, or a CREATE OR REPLACE VIEW
/// statement holding the view definition.</summary>
    function GetDDL(const ATable: string): string; override;
    /// <summary>Generates an INSERT statement that updates non-key columns on a primary key conflict. If there are
/// only key columns, applies DO NOTHING.</summary>
    /// <remarks>Warning: without a primary key, generates a plain INSERT without a conflict clause.</remarks>
    function GenerateUpsert(const ATable: string): string; override;
    /// <summary>Columns of the given table and primary key, foreign key, single-column UNIQUE and CHECK constraint
/// information.</summary>
    function GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Foreign key columns of the given table, referenced table and columns, UPDATE and DELETE
/// actions.</summary>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>PostgreSQL comment registered on the table found through search_path or on a column of that
/// table.</summary>
    function GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Stores a table or column comment with COMMENT ON. Skipped if not connected or for other
/// types.</summary>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>True if the connection state allows PostgreSQL's built-in comment feature to be used.</summary>
    function HasCommentTable: Boolean; override;

    { ---- schema management (PG specific — not exposed in IDatabaseProvider) ---- }

    /// <summary>
    ///   List of non-system schemas (for the navigator dropdown/switcher).
    /// </summary>
    function GetSchemas: TArray<string>;

    /// <summary>
    ///   Currently active schema — current_schema().
    /// </summary>
    function GetCurrentSchema: string;

    /// <summary>
    ///   Switches the active schema — issues SET search_path on both primary and worker + invalidates the cache.
    /// </summary>
    procedure SetCurrentSchema(const ASchema: string);

    /// <summary>
    ///   Internal PostgreSQL database object
    /// </summary>
    property Database: TPgDatabase read PgDatabase;
  end;

  /// <summary>
  ///   PostgreSQL provider factory
  /// </summary>
  TPgProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens the database with a postgresql:// URI and creates a Provider that owns the connection.</summary>
    /// <remarks>Warning: if APassword is not empty and the URI can be parsed, it overwrites the existing password
    /// of the URI.</remarks>
    function CreateProvider(const AFilePath: string;
      const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.Drivers,
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.PostgreSQL.Api,
  Data.Sql.Redact,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

{ TPgProvider }

{$REGION 'TPgProvider'}
constructor TPgProvider.Create(ADatabase: TPgDatabase;
  AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;
  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TPgDialect.Create;
  FConnection := TPgConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TPgProvider.PgDatabase: TPgDatabase;
begin
  Result := TPgDatabase(FDatabase);
end;

function TPgProvider.DatabaseConnected: Boolean;
begin
  Result := PgDatabase.Connected;
end;

procedure TPgProvider.CloseDatabase;
begin
  { PgDatabase.Close 를 직접 호출하면 TPgConnection 의 COPY 세션 정리(BulkAbort)를
    우회해 FBulkHandle 이 PQfinish 된 PGconn 을 가리킨 채 남는다(UAF). FConnection.Close
    는 TPgConnection.DoDatabaseClose 를 경유해 BulkAbort + 핸들 무효화 후 닫으므로
    반드시 이 경로를 사용한다. }
  FConnection.Close;
end;

procedure TPgProvider.InvalidateSchemaCache;
begin
  PgDatabase.InvalidateSchemaCache;
end;

function TPgProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := PgDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TPgProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := PgDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TPgProvider.RegisterCommands;
begin
  // 접속 때 DLL 이 받아 둔 서버 버전 문자열(질의 없음) — 버전마다 판정이 갈리는 SQL 린트가 쓴다.
  FCommandRouter.Add('server_version',
    function(const AParams: string): string
    begin
      Result := string(LumiPgsql_ServerVersion(PgDatabase.Handle));
    end);
  FCommandRouter.Add('vacuum',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        PgDatabase.Execute('VACUUM "' + AParams.Replace('"', '""') + '"')
      else
        PgDatabase.Execute('VACUUM');
      Result := 'ok';
    end);

  FCommandRouter.Add('analyze',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        PgDatabase.Execute('ANALYZE "' + AParams.Replace('"', '""') + '"')
      else
        PgDatabase.Execute('ANALYZE');
      Result := 'ok';
    end);

  FCommandRouter.Add('reindex',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        PgDatabase.Execute('REINDEX TABLE "' + AParams.Replace('"', '""') + '"')
      else
      begin
        { 대상명을 생략하면 PostgreSQL 이 current_database() 를 대상으로 삼는다.
          ConnectionURI 는 표시용 전체 URI 이므로 식별자로 쓰면 안 된다. }
        var LDbName := FConnection.QueryStr('SELECT current_database()');
        if LDbName <> '' then
          PgDatabase.Execute('REINDEX DATABASE "' + LDbName.Replace('"', '""') + '"')
        else
          PgDatabase.Execute('REINDEX DATABASE');
      end;

      Result := 'ok';
    end);
end;

function TPgProvider.GetDisplayName: string;
begin
  Result := 'PostgreSQL';
end;

function TPgProvider.GetFilePath: string;
begin
  Result := PgDatabase.ConnectionURI;
end;

function TPgProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    { 속성값/본문 양쪽에서 안전하도록 &, <, >, " 모두 이스케이프 ('&' 먼저). }
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;')
      .Replace('>', '&gt;').Replace('"', '&quot;');
  end;

var
  LParams: TPgConnectionParams;
begin
  if ParsePgURI(PgDatabase.ConnectionURI, LParams) then
  begin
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

    Result := '<html><b>' + Esc(LParams.Database) + '</b><br>' +
      '<span style="color:#909090">' + Esc(LParams.Host) + ':' + IntToStr(LParams.Port) + '</span><br>' +
      '<span style="color:#909090">' + Esc(LParams.User) + '</span><br>';

    { 활성 스키마 — 기본 public 이면 표시 생략 (잡음 감소) }
    if GetConnected then
    begin
      var LSchema := '';
      try
        LSchema := PgDatabase.GetCurrentSchema;
      except
        { a hint is shown without it }
        on E: Exception do
          TLog.Instance.Warn(E.Message, 'PG');
      end;
      if (LSchema <> '') and not SameText(LSchema, 'public') then
        Result := Result +
          '<span style="color:#909090">schema: ' + Esc(LSchema) + '</span><br>';
    end;

    Result := Result +
      '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
  end
  else
    Result := '<html>' + Esc(PgDatabase.ConnectionURI);
end;

function TPgProvider.GetIconName: string;
begin
  Result := TDialects.PostgreSQL;
end;

function TPgProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := PgDatabase.GetTables;
end;

function TPgProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := PgDatabase.GetColumns(ATable);
end;

function TPgProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := PgDatabase.GetIndexes(ATable);
end;

function TPgProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := PgDatabase.GetTriggers(ATable);
end;

function TPgProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  if not GetConnected then
    Exit(nil);

  var LConn := FConnection;
  SetLength(Result, 4);
  Result[0].Name := 'version';
  Result[0].Value := string(LumiPgsql_ServerVersion(PgDatabase.Handle));
  Result[1].Name := 'encoding';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT pg_encoding_to_char(encoding) FROM pg_database WHERE datname = current_database()', Result[1].Value);
  Result[2].Name := 'collation';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT datcollate FROM pg_database WHERE datname = current_database()', Result[2].Value);
  Result[3].Name := 'max_connections';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT setting FROM pg_settings WHERE name = ''max_connections''', Result[3].Value);
end;

function TPgProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  var LQR := ListOf(
    'SELECT routine_name, data_type, external_language FROM information_schema.routines ' +
    'WHERE routine_schema NOT IN (''pg_catalog'',''information_schema'') ' +
    'AND routine_type=''FUNCTION'' ORDER BY routine_name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'FUNCTION';
    Result[I].ReturnType := LQR.GetCell(1, I);
    Result[I].Language := LQR.GetCell(2, I);
  end;
end;

function TPgProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  var LQR := ListOf(
    'SELECT routine_name FROM information_schema.routines ' +
    'WHERE routine_schema NOT IN (''pg_catalog'',''information_schema'') ' +
    'AND routine_type=''PROCEDURE'' ORDER BY routine_name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'PROCEDURE';
    Result[I].ReturnType := '';
    Result[I].Language := '';
  end;
end;

function TPgProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  var LQR := ListOf(
    'SELECT sequence_name, 0, increment FROM information_schema.sequences ' +
    'WHERE sequence_schema NOT IN (''pg_catalog'',''information_schema'') ORDER BY sequence_name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].CurrentValue := 0;
    Result[I].Increment := StrToInt64Def(LQR.GetCell(2, I), 1);
  end;
end;

function TPgProvider.GetDDL(const ATable: string): string;
begin
  Result := PgDatabase.GetTableSQL(ATable);
end;

function TPgProvider.GenerateUpsert(const ATable: string): string;
begin
  InvalidateSchemaCache;
  Result := TSQLUpsertBuilder.BuildOnConflict(FDialect, ATable,
    TSQLUpsertBuilder.SplitColumns(PgDatabase.GetColumns(ATable)), 'EXCLUDED');
end;

function TPgProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := PgDatabase.GetTableInfo(ATable);
end;

function TPgProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := PgDatabase.GetForeignKeys(ATable);
end;

function TPgProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
  if not GetConnected then
  begin
    Exit;
  end;

  try
    { SetComment 은 스키마 한정 없이 search_path 기반으로 코멘트를 쓰므로,
      읽기도 동일하게 'name'::regclass(=search_path 해석)로 대상을 찾아 기준을 일치시킨다.
      'public' 하드코딩 제거 — 비-public 활성 스키마의 코멘트도 읽힌다. }
    if SameText(AType, 'table') then
      Result := FConnection.QueryStr(
        Format('SELECT obj_description(''%s''::regclass)',
          [AName.Replace('"', '""').Replace('''', '''''')]))
    else
    if SameText(AType, 'column') then
      Result := FConnection.QueryStr(
        Format('SELECT col_description(c.oid, a.attnum) FROM pg_class c ' +
          'JOIN pg_attribute a ON a.attrelid = c.oid ' +
          'WHERE c.oid = ''%s''::regclass AND a.attname = ''%s''',
          [AName.Replace('"', '""').Replace('''', ''''''),
           ASubName.Replace('''', '''''')]));
  except
    on E: Exception do
      TLog.Instance.Error(Format('코멘트 조회 실패: type=%s name=%s (%s: %s)',
        [AType, AName, E.ClassName, E.Message]), 'PG');
  end;
end;

procedure TPgProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if not GetConnected then
    Exit;

  try
    if SameText(AType, 'table') then
    begin
      PgDatabase.Execute(
        Format('COMMENT ON TABLE "%s" IS ''%s''',
          [AName.Replace('"', '""'), AComment.Replace('''', '''''')]));
    end
    else
    if SameText(AType, 'column') then
    begin
      PgDatabase.Execute(
        Format('COMMENT ON COLUMN "%s"."%s" IS ''%s''',
          [AName.Replace('"', '""'), ASubName.Replace('"', '""'),
           AComment.Replace('''', '''''')]));
    end
    ;
  except
    on E: Exception do
    begin
      { 쓰기 작업이므로 실패를 삼키면 '저장됨'으로 오인된다 — 로깅 후 재전파. }
      TLog.Instance.Error(Format('코멘트 저장 실패: type=%s name=%s (%s: %s)',
        [AType, AName, E.ClassName, E.Message]), 'PG');
      raise;
    end;
  end;
end;

function TPgProvider.CommentsSql: string;
begin
  // 다른 스키마의 테이블도 편집기에 실리므로 시스템 스키마만 뺀다. objsubid 0 이 테이블 자신의 주석이다.
  Result := '''
    SELECT c.relname, COALESCE(a.attname, ''), d.description, n.nspname
      FROM pg_description d
      JOIN pg_class c ON c.oid = d.objoid AND d.classoid = 'pg_class'::regclass
      JOIN pg_namespace n ON n.oid = c.relnamespace
      LEFT JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = d.objsubid AND d.objsubid > 0
     WHERE n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%' ESCAPE '\'
    ''';
end;

function TPgProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT current_schema()';
end;

function TPgProvider.OtherSchemaColumnsSql: string;
begin
  Result := Format('''
    SELECT table_schema, table_name, column_name, data_type
      FROM information_schema.columns
     WHERE table_schema <> current_schema()
       AND table_schema NOT IN ('pg_catalog', 'information_schema')
       AND table_schema NOT LIKE 'pg\_%%' ESCAPE '\'
     ORDER BY table_schema, table_name, ordinal_position
     LIMIT %d
    ''', [OTHER_SCHEMA_ROW_LIMIT]);
end;

function TPgProvider.HasCommentTable: Boolean;
begin
  { PostgreSQL은 네이티브 COMMENT ON 지원 — 항상 True }
  Result := GetConnected;
end;

function TPgProvider.GetSchemas: TArray<string>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  Result := PgDatabase.GetSchemas;
end;

function TPgProvider.GetCurrentSchema: string;
begin
  Result := '';
  if not GetConnected then
  begin
    Exit;
  end;

  Result := PgDatabase.GetCurrentSchema;
end;

procedure TPgProvider.SetCurrentSchema(const ASchema: string);
begin
  if not GetConnected then
  begin
    Exit;
  end;

  PgDatabase.SetCurrentSchema(ASchema);
end;

{ TPgProviderFactory }

{$ENDREGION}

{$REGION 'TPgProviderFactory'}
function TPgProviderFactory.CreateProvider(const AFilePath: string;
  const APassword: string): IDatabaseProvider;
var
  LDB: TPgDatabase;
begin
  if not AFilePath.StartsWith('postgresql://', True) then
    raise EPgError.Create(LumiPgsql_MISUSE,
      'Invalid PostgreSQL URI: ' + RedactConnectionString(AFilePath));

  LDB := TPgDatabase.Create;
  try
    { AFilePath에 password가 없으면 APassword를 삽입 }
    var LURI := AFilePath;
    if APassword <> '' then
      LURI := InsertPasswordToPgURI(LURI, APassword);
    LDB.Open(LURI);
  except
    LDB.Free;
    raise;
  end;

  Result := TPgProvider.Create(LDB, True);
end;

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.PostgreSQL,
    TPgProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbPostgreSQL, 'PostgreSQL', TDialects.PostgreSQL, 'postgresql', 5432));

{$ENDREGION}

finalization
  UnregisterDatabaseDriver(dbPostgreSQL);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.PostgreSQL);

end.
