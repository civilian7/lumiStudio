/// <summary>
///   MSSQL IDatabaseProvider implementation (ODBC-based)
/// </summary>
unit Data.Sql.SQLServer.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.Odbc.Connection,
  Data.Sql.Odbc.Database,
  Data.Sql.SQLServer.Dialect,
  Data.Sql.Odbc.Types;
{$ENDREGION}

type
  /// <summary>
  ///   MSSQL provider implementation (ODBC-based)
  /// </summary>
  TMssqlProvider = class(TBaseProvider)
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
    ///   Concrete ODBC database object (for internal use by subclasses).
    /// </summary>
    function OdbcDatabase: TOdbcDatabase; inline;
  public
    constructor Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — engine-specific implementation }
    function  GetDisplayName: string; override;
    /// <summary>Returns the display connection URI stored in the ODBC database.</summary>
    function  GetFilePath: string; override;
    /// <summary>Returns 'mssql', the key of the SQL Server connection icon.</summary>
    function  GetIconName: string; override;
    /// <summary>Returns the database name, server address and port, authentication information and connection state as
/// an HTML hint.</summary>
    /// <remarks>If the URI cannot be parsed, shows the URI string as the HTML hint.</remarks>
    function  GetHintText: string; override;
    /// <summary>Queries table and view names and kinds from ODBC metadata.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Queries the column names, data types, primary key order and default value information of the given
/// table.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Queries the index names, uniqueness and member columns of the given table.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>Queries the trigger names defined on the given table.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Queries the server version and the name, collation and compatibility level of the current
/// database.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>Queries sequence names, current values and increments in name order.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Queries SQL scalar functions and inline and multi-statement table-valued functions in name
/// order.</summary>
    /// <remarks>Warning: ReturnType holds the type_desc of sys.objects instead of the SQL return data
    /// type.</remarks>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>Queries the stored procedure names of the current database in name order.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>Queries the module definition, and if there is none, composes a CREATE TABLE statement from column
/// metadata.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>Generates a MERGE statement that updates or inserts rows based on the primary key.</summary>
    /// <remarks>Without a primary key, returns an INSERT statement with a guidance comment.</remarks>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>Queries per-column data types, default values, key information and table-level CHECK constraints of
/// the given table.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Queries the tables and columns referenced by the given table's foreign keys, and the update and delete
/// rules.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>Queries the MS_Description extended property value of a table or column.</summary>
    /// <returns>Description string. An empty string if not connected, unsupported type or query
    /// failure.</returns>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Adds or updates the MS_Description extended property of a table or column.</summary>
    /// <remarks>Warning: if the existing description is an empty string, it tries to add, and property write
    /// exceptions are only recorded in the log.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>Judges from the current connection state whether descriptions can be used through extended
/// properties.</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>
    ///   Internal ODBC database object
    /// </summary>
    property Database: TOdbcDatabase read OdbcDatabase;
  end;

  /// <summary>
  ///   MSSQL provider factory
  /// </summary>
  TMssqlProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens an ODBC connection with an mssql:// URI and creates a provider that owns the
/// connection.</summary>
    /// <param name="APassword">If not empty, replaces the password of the URI. Not used with Windows integrated
    /// authentication.</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.Drivers,
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.Odbc.Api,
  Data.Sql.Redact,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

{$REGION 'TMssqlProvider'}
constructor TMssqlProvider.Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TMssqlDialect.Create;
  FConnection := TOdbcConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TMssqlProvider.OdbcDatabase: TOdbcDatabase;
begin
  Result := TOdbcDatabase(FDatabase);
end;

function TMssqlProvider.DatabaseConnected: Boolean;
begin
  Result := OdbcDatabase.Connected;
end;

procedure TMssqlProvider.CloseDatabase;
begin
  OdbcDatabase.Close;
end;

procedure TMssqlProvider.InvalidateSchemaCache;
begin
  OdbcDatabase.InvalidateSchemaCache;
end;

function TMssqlProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TMssqlProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TMssqlProvider.RegisterCommands;
begin
  // 접속 때 DLL 이 받아 둔 서버 버전 문자열(질의 없음) — 버전마다 판정이 갈리는 SQL 린트가 쓴다.
  FCommandRouter.Add('server_version',
    function(const AParams: string): string
    begin
      Result := string(LumiOdbc_ServerVersion(OdbcDatabase.Handle));
    end);
  FCommandRouter.Add('checkdb',
    function(const AParams: string): string
    begin
      OdbcDatabase.Execute('DBCC CHECKDB WITH NO_INFOMSGS');
      Result := 'ok';
    end);

  FCommandRouter.Add('shrink',
    function(const AParams: string): string
    begin
      OdbcDatabase.Execute('DBCC SHRINKDATABASE(0)');
      Result := 'ok';
    end);

  FCommandRouter.Add('update_stats',
    function(const AParams: string): string
    begin
      if AParams <> '' then
        OdbcDatabase.Execute('UPDATE STATISTICS [' + AParams.Replace(']', ']]') + ']')
      else
        OdbcDatabase.Execute('EXEC sp_updatestats');
      Result := 'ok';
    end);
end;

function TMssqlProvider.GetDisplayName: string;
begin
  Result := 'SQL Server';
end;

function TMssqlProvider.GetFilePath: string;
begin
  Result := OdbcDatabase.ConnectionURI;
end;

function TMssqlProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;');
  end;

var
  LParams: TOdbcConnectionParams;
begin
  if ParseOdbcURI(OdbcDatabase.ConnectionURI, LParams) then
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
      '<span style="color:#909090">' + Esc(LParams.Host) + ':' + IntToStr(LParams.Port) + '</span><br>';
    if LParams.TrustedConnection then
      Result := Result + '<span style="color:#909090">Windows Auth</span><br>'
    else
      Result := Result + '<span style="color:#909090">' + Esc(LParams.User) + '</span><br>';

    Result := Result + '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
  end
  else
    Result := '<html>' + Esc(OdbcDatabase.ConnectionURI);
end;

function TMssqlProvider.GetIconName: string;
begin
  Result := TDialects.MSSQL;
end;

function TMssqlProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := OdbcDatabase.GetTables;
end;

function TMssqlProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := OdbcDatabase.GetColumns(ATable);
end;

function TMssqlProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := OdbcDatabase.GetIndexes(ATable);
end;

function TMssqlProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := OdbcDatabase.GetTriggers(ATable);
end;

function TMssqlProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  if not GetConnected then
    Exit(nil);

  var LConn := FConnection;
  SetLength(Result, 4);
  Result[0].Name := 'version';

  // LumiOdbc_ServerVersion 은 delayed external 호출. 구버전/축소 lumiodbc.dll 에서
  // export 가 없으면 EExternalException 으로 GetProperties 전체가 실패할 수 있어
  // try/except 로 보호하고, 실패 시 @@VERSION 일반 쿼리로 폴백한다.
  try
    Result[0].Value := string(LumiOdbc_ServerVersion(OdbcDatabase.Handle));
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('[MSSQL] LumiOdbc_ServerVersion 실패, @@VERSION 폴백: %s: %s', [E.ClassName, E.Message]), 'DB');
      TConnectionCommon.TryQueryStr(LConn, 'SELECT @@VERSION', Result[0].Value);
    end;
  end;

  Result[1].Name := 'database';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT DB_NAME()', Result[1].Value);
  Result[2].Name := 'collation';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT DATABASEPROPERTYEX(DB_NAME(), ''Collation'')', Result[2].Value);
  Result[3].Name := 'compatibility_level';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME()', Result[3].Value);
end;

function TMssqlProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT name, type_desc FROM sys.objects WHERE type IN (''FN'',''IF'',''TF'') ORDER BY name');

  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'FUNCTION';
    Result[I].ReturnType := LQR.GetCell(1, I);
    Result[I].Language := '';
  end;
end;

function TMssqlProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf('SELECT name FROM sys.procedures ORDER BY name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'PROCEDURE';
    Result[I].ReturnType := '';
    Result[I].Language := '';
  end;
end;

function TMssqlProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf('SELECT name, current_value, increment FROM sys.sequences ORDER BY name');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].CurrentValue := StrToInt64Def(LQR.GetCell(1, I), 0);
    Result[I].Increment := StrToInt64Def(LQR.GetCell(2, I), 1);
  end;
end;

function TMssqlProvider.GetDDL(const ATable: string): string;
begin
  Result := OdbcDatabase.GetTableSQL(ATable);
end;

function TMssqlProvider.GenerateUpsert(const ATable: string): string;
begin
  InvalidateSchemaCache;
  Result := TSQLUpsertBuilder.BuildMSSQLMerge(FDialect, ATable,
    TSQLUpsertBuilder.SplitColumns(OdbcDatabase.GetColumns(ATable)));
end;

function TMssqlProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := OdbcDatabase.GetTableInfo(ATable);
end;

function TMssqlProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := OdbcDatabase.GetForeignKeys(ATable);
end;

function TMssqlProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
  if not GetConnected then
    Exit;

  try
    { MSSQL Extended Properties }
    if SameText(AType, 'table') then
      Result := FConnection.QueryStr(
        Format('SELECT CAST(value AS NVARCHAR(MAX)) FROM sys.extended_properties ' +
          'WHERE major_id = OBJECT_ID(N''%s'') AND minor_id = 0 AND name = N''MS_Description''',
          [AName.Replace('''', '''''')]))
    else
    if SameText(AType, 'column') then
      Result := FConnection.QueryStr(
        Format('SELECT CAST(value AS NVARCHAR(MAX)) FROM sys.extended_properties ' +
          'WHERE major_id = OBJECT_ID(N''%s'') AND minor_id = (' +
          'SELECT column_id FROM sys.columns WHERE object_id = OBJECT_ID(N''%s'') AND name = N''%s'') ' +
          'AND name = N''MS_Description''',
          [AName.Replace('''', ''''''), AName.Replace('''', ''''''), ASubName.Replace('''', '''''')]))
    else
      Result := '';
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('[MSSQL] GetComment 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
      Result := '';
    end;
  end;
end;

procedure TMssqlProvider.SetComment(const AType, AName, ASubName, AComment: string);

  function Esc(const AStr: string): string;
  begin
    Result := AStr.Replace('''', '''''');
  end;

var
  LSchema: string;
  LTable: string;
begin
  if not GetConnected then
    Exit;

  // schema/table 분해를 GetComment 의 OBJECT_ID 해석과 동일하게 통일한다.
  // 첫 '.' 단순 분할은 3-part('db.schema.table') 및 대괄호 안 점('[my.schema].tbl')
  // 식별자를 오분리하므로, 서버가 OBJECT_ID(N'AName') 로 해석한 정규 schema/table 명을
  // OBJECT_SCHEMA_NAME / OBJECT_NAME 으로 받아 sp_*extendedproperty 인자와 일치시킨다.
  LSchema := FConnection.QueryStr(Format('SELECT OBJECT_SCHEMA_NAME(OBJECT_ID(N''%s''))', [Esc(AName)]));
  LTable := FConnection.QueryStr(Format('SELECT OBJECT_NAME(OBJECT_ID(N''%s''))', [Esc(AName)]));

  if LSchema = '' then
  begin
    LSchema := 'dbo';
  end;

  if LTable = '' then
  begin
    LTable := AName;
  end;

  try
    if SameText(AType, 'table') then
    begin
      { 기존 확인 후 add/update }
      var LExisting := GetComment(AType, AName, ASubName);
      if LExisting <> '' then
        OdbcDatabase.Execute(Format(
          'EXEC sp_updateextendedproperty N''MS_Description'', N''%s'', N''SCHEMA'', N''%s'', N''TABLE'', N''%s''',
          [Esc(AComment), Esc(LSchema), Esc(LTable)]))
      else
        OdbcDatabase.Execute(Format(
          'EXEC sp_addextendedproperty N''MS_Description'', N''%s'', N''SCHEMA'', N''%s'', N''TABLE'', N''%s''',
          [Esc(AComment), Esc(LSchema), Esc(LTable)]));
    end
    else
    if SameText(AType, 'column') then
    begin
      var LExisting := GetComment(AType, AName, ASubName);
      if LExisting <> '' then
        OdbcDatabase.Execute(Format(
          'EXEC sp_updateextendedproperty N''MS_Description'', N''%s'', N''SCHEMA'', N''%s'', N''TABLE'', N''%s'', N''COLUMN'', N''%s''',
          [Esc(AComment), Esc(LSchema), Esc(LTable), Esc(ASubName)]))
      else
        OdbcDatabase.Execute(Format(
          'EXEC sp_addextendedproperty N''MS_Description'', N''%s'', N''SCHEMA'', N''%s'', N''TABLE'', N''%s'', N''COLUMN'', N''%s''',
          [Esc(AComment), Esc(LSchema), Esc(LTable), Esc(ASubName)]));
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('[MSSQL] SetComment 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TMssqlProvider.CommentsSql: string;
begin
  // GetComment 와 같은 출처 — MS_Description 확장 속성. minor_id 0 이 테이블 자신이다.
  Result := '''
    SELECT OBJECT_NAME(ep.major_id), COALESCE(c.name, N''), CAST(ep.value AS NVARCHAR(MAX)),
           OBJECT_SCHEMA_NAME(ep.major_id)
      FROM sys.extended_properties ep
      LEFT JOIN sys.columns c ON c.object_id = ep.major_id AND c.column_id = ep.minor_id
     WHERE ep.class = 1 AND ep.name = N'MS_Description'
    ''';
end;

function TMssqlProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT SCHEMA_NAME()';
end;

function TMssqlProvider.OtherSchemaColumnsSql: string;
begin
  // 같은 데이터베이스의 다른 스키마(dbo 밖).
  Result := Format('''
    SELECT TOP (%d) TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE
      FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA <> SCHEMA_NAME()
       AND TABLE_SCHEMA NOT IN ('sys', 'INFORMATION_SCHEMA', 'guest')
     ORDER BY TABLE_SCHEMA, TABLE_NAME, ORDINAL_POSITION
    ''', [OTHER_SCHEMA_ROW_LIMIT]);
end;

function TMssqlProvider.HasCommentTable: Boolean;
begin
  { MSSQL은 Extended Properties로 코멘트 지원 }
  Result := GetConnected;
end;

{$ENDREGION}

{$REGION 'TMssqlProviderFactory'}
function TMssqlProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
begin
  if not AFilePath.StartsWith('mssql://', True) then
    raise EOdbcError.Create(LumiOdbc_MISUSE, 'Invalid MSSQL URI: ' + RedactConnectionString(AFilePath));

  var LDB := TOdbcDatabase.Create;
  try
    { AFilePath에 password가 없으면 APassword를 삽입 }
    var LURI := AFilePath;
    if APassword <> '' then
      LURI := InsertPasswordToOdbcURI(LURI, APassword);
    LDB.Open(LURI);
  except
    LDB.Free;
    raise;
  end;

  Result := TMssqlProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.MSSQL, TMssqlProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbSQLServer, 'SQL Server', TDialects.MSSQL, 'sqlserver', 1433, False, True));

finalization
  UnregisterDatabaseDriver(dbSQLServer);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.MSSQL);

end.
