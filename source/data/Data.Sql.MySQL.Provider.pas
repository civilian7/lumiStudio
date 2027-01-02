/// <summary>
///   MySQL IDatabaseProvider implementation
/// </summary>
unit Data.Sql.MySQL.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.MySQL.Connection,
  Data.Sql.MySQL.Database,
  Data.Sql.MySQL.Dialect,
  Data.Sql.MySQL.Types;
{$ENDREGION}

type
  /// <summary>
  ///   MySQL provider implementation
  /// </summary>
  TMySQLProvider = class(TBaseProvider)
  protected
    { TBaseProvider hooks }
    function  DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function  GetColumnNames(const ATable: string): TArray<string>; override;
    function  GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    function  CommentsSql: string; override;
    function  CurrentSchemaSql: string; override;
    function  OtherSchemaColumnsSql: string; override;
    procedure InvalidateSchemaCache; override;

    /// <summary>
    ///   Concrete MySQL database object (for internal use by subclasses).
    /// </summary>
    function MyDatabase: TMySQLDatabase; inline;
  public
    constructor Create(ADatabase: TMySQLDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — engine-specific implementation }
    function  GetDisplayName: string; override;
    /// <summary>MySQL connection URI stored in the internal database</summary>
    function  GetFilePath: string; override;
    /// <summary>The mariadb icon name for a MariaDB server, the MySQL one otherwise</summary>
    function  GetIconName: string; override;
    /// <summary>HTML hint with the database name, host and port, user name and connection state</summary>
    /// <remarks>If the connection URI cannot be parsed, the URI itself is shown in the hint.</remarks>
    function  GetHintText: string; override;
    /// <summary>Names and types of the tables and views of the current schema, queried in name order</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Column names, data types, defaults and key attributes of the given table in definition order</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Index names, uniqueness and member columns of the given table</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>List of trigger names defined on the given table</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Server version and maximum connections, character set and collation of the current database</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>List of sequence names queried in name order from the current schema of a MariaDB that supports
/// sequences</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Stored function names and return types of the current schema, queried in name order</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>List of stored procedure names of the current schema, queried in name order</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>Creation SQL of a table or view queried with SHOW CREATE TABLE</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>Generates, from the table columns, an INSERT SQL that updates the non-primary-key columns on a
/// duplicate key conflict</summary>
    /// <remarks>If there are only primary key columns, on conflict the existing value is assigned again to the
    /// first primary key column.</remarks>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>Table name, detailed definition per column and table-level CHECK constraints</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Foreign key columns of the given table, referenced table and columns, update and delete rules</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>Native comment stored on a table or column of the current schema</summary>
    /// <remarks>Warning: querying a view as a table may return VIEW instead of the comment.</remarks>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Changes the native comment of a table or column with ALTER TABLE</summary>
    /// <remarks>Warning: on a column change only the data type is specified again, so attributes such as NOT NULL
    /// and default values may be lost.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>Whether the database is connected so that native comments can be used</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>
    ///   Internal MySQL database object
    /// </summary>
    property Database: TMySQLDatabase read MyDatabase;
  end;

  /// <summary>
  ///   MySQL provider factory
  /// </summary>
  TMySQLProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Creates a MySQL provider that opens the database with a mysql:// URI and owns the connection</summary>
    /// <param name="APassword">If not empty, the value inserted into the user information of the URI, or replacing
    /// the existing password</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Data.Sql.Connection.Common,
  Data.Sql.Drivers,
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.MySQL.Api,
  Data.Sql.Redact,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

{$REGION 'TMySQLProvider'}
constructor TMySQLProvider.Create(ADatabase: TMySQLDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TMySQLDialect.Create;
  FConnection := TMySQLConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TMySQLProvider.MyDatabase: TMySQLDatabase;
begin
  Result := TMySQLDatabase(FDatabase);
end;

function TMySQLProvider.DatabaseConnected: Boolean;
begin
  Result := MyDatabase.Connected;
end;

procedure TMySQLProvider.CloseDatabase;
begin
  MyDatabase.Close;
end;

procedure TMySQLProvider.InvalidateSchemaCache;
begin
  MyDatabase.InvalidateSchemaCache;
end;

function TMySQLProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := MyDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TMySQLProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := MyDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TMySQLProvider.RegisterCommands;
begin
  // 접속 때 DLL 이 받아 둔 서버 버전 문자열(질의 없음) — 버전마다 판정이 갈리는 SQL 린트가 쓴다.
  FCommandRouter.Add('server_version',
    function(const AParams: string): string
    begin
      Result := string(LumiMysql_ServerVersion(MyDatabase.Handle));
    end);
  FCommandRouter.Add('optimize',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        MyDatabase.Execute('OPTIMIZE TABLE ' + FDialect.QuoteIdentifier(AParams))
      else
        MyDatabase.Execute('OPTIMIZE TABLE');

      Result := 'ok';
    end);

  FCommandRouter.Add('analyze',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        MyDatabase.Execute('ANALYZE TABLE ' + FDialect.QuoteIdentifier(AParams))
      else
        MyDatabase.Execute('ANALYZE TABLE');

      Result := 'ok';
    end);

  FCommandRouter.Add('check_table',
    function(const AParams: string): string
    begin
      if AParams <> '' then
      begin
        var LConn := FConnection;
        var LQR := LConn.Query('CHECK TABLE ' + FDialect.QuoteIdentifier(AParams));
        if (LQR <> nil) and LQR.Success and (LQR.RowCount > 0) then
          Result := LQR.GetCell(LQR.ColumnCount - 1, 0)
        else
        if (LQR <> nil) and not LQR.Success then
          Result := LQR.ErrorMessage
        else
          Result := 'ok';
      end
      else
        Result := 'Table name required';
    end);
end;

function TMySQLProvider.GetDisplayName: string;
begin
  if not GetConnected then
    Exit('MySQL');

  var LVer := string(LumiMysql_ServerVersion(MyDatabase.Handle));
  if LVer.Contains('MariaDB') then
    Result := 'MariaDB'
  else
    Result := 'MySQL';
end;

function TMySQLProvider.GetFilePath: string;
begin
  Result := MyDatabase.ConnectionURI;
end;

function TMySQLProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;');
  end;

var
  LParams: TMySQLConnectionParams;
begin
  if ParseMySQLURI(MyDatabase.ConnectionURI, LParams) then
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
      '<span style="color:#909090">' + Esc(LParams.User) + '</span><br>' +
      '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
  end
  else
    Result := '<html>' + Esc(MyDatabase.ConnectionURI);
end;

function TMySQLProvider.GetIconName: string;
begin
  { Database.ServerKind 가 정확한 자동 감지 결과. 폴백은 ServerVersion 텍스트 매칭. }
  if FDatabase <> nil then
    case MyDatabase.ServerKind of
      skMariaDB:
        Exit('mariadb');
      skTiDB:
        Exit(TDialects.MySQL);  // 별도 아이콘 없음 — MySQL 폴백
      skPercona:
        Exit(TDialects.MySQL);
      skMySQL:
        Exit(TDialects.MySQL);
    end;

  Result := TDialects.MySQL;
end;

function TMySQLProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := MyDatabase.GetTables;
end;

function TMySQLProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := MyDatabase.GetColumns(ATable);
end;

function TMySQLProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := MyDatabase.GetIndexes(ATable);
end;

function TMySQLProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := MyDatabase.GetTriggers(ATable);
end;

function TMySQLProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  if not GetConnected then
    Exit(nil);

  var LConn := FConnection;
  SetLength(Result, 4);
  Result[0].Name := 'version';
  Result[0].Value := string(LumiMysql_ServerVersion(MyDatabase.Handle));
  Result[1].Name := 'character_set';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT @@character_set_database', Result[1].Value);
  Result[2].Name := 'collation';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT @@collation_database', Result[2].Value);
  Result[3].Name := 'max_connections';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT @@max_connections', Result[3].Value);
end;

function TMySQLProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT ROUTINE_NAME, DATA_TYPE FROM information_schema.ROUTINES ' +
    'WHERE ROUTINE_TYPE=''FUNCTION'' AND ROUTINE_SCHEMA=DATABASE() ORDER BY ROUTINE_NAME');

  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'FUNCTION';
    Result[I].ReturnType := LQR.GetCell(1, I);
    Result[I].Language := '';
  end;
end;

function TMySQLProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT ROUTINE_NAME FROM information_schema.ROUTINES ' +
    'WHERE ROUTINE_TYPE=''PROCEDURE'' AND ROUTINE_SCHEMA=DATABASE() ORDER BY ROUTINE_NAME');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'PROCEDURE';
    Result[I].ReturnType := '';
    Result[I].Language := '';
  end;
end;

function TMySQLProvider.GetSequences: TArray<TNavSequenceInfo>;
var
  LStmt: HMySQLStmt;
  LList: TList<TNavSequenceInfo>;
  LSeq: TNavSequenceInfo;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  // MySQL / 구 MariaDB 는 미지원
  if not MyDatabase.SupportsSequence then
    Exit;

  { MariaDB 10.3+ : information_schema.TABLES WHERE TABLE_TYPE='SEQUENCE'.
    형제 메타 메서드(GetTables 등)와 일관되게 MetaHandle 사용 (락 보호된 스냅샷). }
  if LumiMysql_Prepare(MyDatabase.MetaHandle,
    'SELECT TABLE_NAME FROM information_schema.TABLES ' +
    'WHERE TABLE_TYPE=''SEQUENCE'' AND TABLE_SCHEMA=DATABASE() ' +
    'ORDER BY TABLE_NAME', LStmt) <> LumiMysql_OK then
    begin
      Exit;
    end;

  LList := TList<TNavSequenceInfo>.Create;
  try
    while LumiMysql_Step(LStmt) = LumiMysql_ROW do
    begin
      LSeq := Default(TNavSequenceInfo);
      LSeq.Name := string(LumiMysql_ColumnText(LStmt, 0));
      LList.Add(LSeq);
    end;
    Result := LList.ToArray;
  finally
    LList.Free;
    LumiMysql_Finalize(LStmt);
  end;
end;

function TMySQLProvider.GetDDL(const ATable: string): string;
begin
  Result := MyDatabase.GetTableSQL(ATable);
end;

function TMySQLProvider.GenerateUpsert(const ATable: string): string;
begin
  InvalidateSchemaCache;
  Result := TSQLUpsertBuilder.BuildMySQL(FDialect, ATable,
    TSQLUpsertBuilder.SplitColumns(MyDatabase.GetColumns(ATable)));
end;

function TMySQLProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := MyDatabase.GetTableInfo(ATable);
end;

function TMySQLProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := MyDatabase.GetForeignKeys(ATable);
end;

function TMySQLProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
  if not GetConnected then
    Exit;

  try
    if SameText(AType, 'table') then
      Result := FConnection.QueryStr(
        Format('SELECT TABLE_COMMENT FROM information_schema.TABLES ' +
          'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s',
          [FDialect.QuoteLiteral(AName)]))
    else
    if SameText(AType, 'column') then
      Result := FConnection.QueryStr(
        Format('SELECT COLUMN_COMMENT FROM information_schema.COLUMNS ' +
          'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s AND COLUMN_NAME = %s',
          [FDialect.QuoteLiteral(AName), FDialect.QuoteLiteral(ASubName)]));
  except
    on E: Exception do
      // 읽기 메타데이터 조회 실패 — '' 반환은 치명적이지 않으나 진단을 위해 영구 로깅
      TLog.Instance.Warn(Format('코멘트 조회 실패 (%s/%s/%s): %s: %s',
        [AType, AName, ASubName, E.ClassName, E.Message]), 'DB');
  end;
end;

procedure TMySQLProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if not GetConnected then
    Exit;

  try
    if SameText(AType, 'table') then
      // 테이블명은 식별자 context — QuoteIdentifier 로 backtick 이스케이프, 코멘트는 QuoteLiteral(백슬래시 포함) 이스케이프
      MyDatabase.Execute(Format('ALTER TABLE %s COMMENT = %s',
        [FDialect.QuoteIdentifier(AName), FDialect.QuoteLiteral(AComment)]))
    else
    if SameText(AType, 'column') then
    begin
      { 컬럼 타입을 유지하면서 코멘트만 변경 }
      var LColType := FConnection.QueryStr(
        Format('SELECT COLUMN_TYPE FROM information_schema.COLUMNS ' +
          'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s AND COLUMN_NAME = %s',
          [FDialect.QuoteLiteral(AName), FDialect.QuoteLiteral(ASubName)]));
      if LColType <> '' then
        // 테이블·컬럼명은 식별자 context — QuoteIdentifier 로 backtick 이스케이프, 코멘트는 QuoteLiteral 이스케이프
        MyDatabase.Execute(Format('ALTER TABLE %s MODIFY %s %s COMMENT %s',
          [FDialect.QuoteIdentifier(AName), FDialect.QuoteIdentifier(ASubName),
           LColType, FDialect.QuoteLiteral(AComment)]));
    end;
  except
    on E: Exception do
    begin
      // 코멘트 쓰기 실패는 사용자에게 전파해야 하는 작업 — 로깅 후 재발생
      TLog.Instance.Error(Format('코멘트 설정 실패 (%s/%s/%s): %s: %s',
        [AType, AName, ASubName, E.ClassName, E.Message]), 'DB');
      raise;
    end;
  end;
end;

function TMySQLProvider.CommentsSql: string;
begin
  // 주의: 뷰는 TABLE_COMMENT 에 'VIEW' 가 들어 있다 — 주석이 아니므로 뺀다.
  //   다른 데이터베이스(=스키마)의 테이블도 편집기에 실리므로 시스템 데이터베이스만 뺀다.
  Result := '''
    SELECT TABLE_NAME, '', TABLE_COMMENT, TABLE_SCHEMA
      FROM information_schema.TABLES
     WHERE TABLE_SCHEMA NOT IN ('mysql', 'information_schema', 'performance_schema', 'sys')
       AND TABLE_TYPE <> 'VIEW' AND TABLE_COMMENT <> ''
    UNION ALL
    SELECT TABLE_NAME, COLUMN_NAME, COLUMN_COMMENT, TABLE_SCHEMA
      FROM information_schema.COLUMNS
     WHERE TABLE_SCHEMA NOT IN ('mysql', 'information_schema', 'performance_schema', 'sys')
       AND COLUMN_COMMENT <> ''
    ''';
end;

function TMySQLProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT DATABASE()';
end;

function TMySQLProvider.OtherSchemaColumnsSql: string;
begin
  // MySQL 의 스키마는 데이터베이스다 — 같은 서버의 다른 데이터베이스.
  Result := Format('''
    SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE
      FROM information_schema.COLUMNS
     WHERE TABLE_SCHEMA <> COALESCE(DATABASE(), '')
       AND TABLE_SCHEMA NOT IN ('mysql', 'information_schema', 'performance_schema', 'sys')
     ORDER BY TABLE_SCHEMA, TABLE_NAME, ORDINAL_POSITION
     LIMIT %d
    ''', [OTHER_SCHEMA_ROW_LIMIT]);
end;

function TMySQLProvider.HasCommentTable: Boolean;
begin
  { MySQL은 네이티브 COMMENT 지원 — 항상 True }
  Result := GetConnected;
end;

{$ENDREGION}

{$REGION 'TMySQLProviderFactory'}

function TMySQLProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TMySQLDatabase;
begin
  if not AFilePath.StartsWith('mysql://', True) then
    raise EMySQLError.Create(LumiMysql_MISUSE, 'Invalid MySQL URI: ' + RedactConnectionString(AFilePath));

  LDB := TMySQLDatabase.Create;
  try
    { AFilePath에 password가 없으면 APassword를 삽입 }
    var LURI := AFilePath;
    if APassword <> '' then
      LURI := InsertPasswordToMySQLURI(LURI, APassword);

    LDB.Open(LURI);
  except
    LDB.Free;
    raise;
  end;

  Result := TMySQLProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.MySQL, TMySQLProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbMySQL, 'MySQL', TDialects.MySQL, 'mysql', 3306, False, True));

finalization
  UnregisterDatabaseDriver(dbMySQL);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.MySQL);

end.
