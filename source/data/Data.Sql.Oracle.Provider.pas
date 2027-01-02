/// <summary>
///   Oracle IDatabaseProvider implementation
/// </summary>
unit Data.Sql.Oracle.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.Oracle.Connection,
  Data.Sql.Oracle.Database,
  Data.Sql.Oracle.Dialect,
  Data.Sql.Oracle.Types;
{$ENDREGION}

type
  /// <summary>
  ///   Oracle provider implementation
  /// </summary>
  TOracleProvider = class(TBaseProvider)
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
    ///   Concrete Oracle database object (for internal use by subclasses).
    /// </summary>
    function  OraDatabase: TOracleDatabase; inline;
  public
    constructor Create(ADatabase: TOracleDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — engine-specific implementation }
    function  GetDisplayName: string; override;
    /// <summary>Returns the Oracle connection URI for display with the password excluded or hidden.</summary>
    function  GetFilePath: string; override;
    /// <summary>Returns the Oracle dialect identifier used to choose the explorer icon.</summary>
    function  GetIconName: string; override;
    /// <summary>Returns the service name, host and port, user and connection state as an HTML hint. If the URI cannot
/// be parsed, shows only the URI.</summary>
    function  GetHintText: string; override;
    /// <summary>Returns the names and object types of the Oracle table list.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Returns metadata of the given table's columns, such as name, data type, default value and primary
/// key.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Returns the index names, uniqueness and member columns of the given table.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>Returns the list of names of triggers defined on the given table.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Returns the server version, character set, NLS language and instance name of the connected
/// Oracle.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>Returns the names, LAST_NUMBER and increment of the sequences owned by the connected user, in name
/// order.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Returns the names of the standalone functions owned by the connected user, in name order.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>Returns the names of the standalone procedures owned by the connected user, in name order.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>Queries and returns the creation DDL of the given table.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>Generates an Oracle MERGE statement that matches rows by primary key. Without a primary key, generates
/// a plain INSERT statement.</summary>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>Returns detail information of the given table including per-column constraints and table-level CHECK
/// constraints.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Returns, for each foreign key of the given table, the source column, referenced table and column, and
/// update and delete rules.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>Queries the Oracle comment registered on a table or column owned by the connected user.</summary>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Sets the comment of the given table or column with the Oracle COMMENT ON statement.</summary>
    /// <remarks>Warning: if not connected or AType is not table or column, returns without changing the
    /// comment.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>Returns the current connection state as whether Oracle's built-in comment feature can be
/// used.</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>
    ///   Internal Oracle database object
    /// </summary>
    property Database: TOracleDatabase read OraDatabase;
  end;

  /// <summary>
  ///   Oracle provider factory
  /// </summary>
  TOracleProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens an Oracle connection URI and creates a provider that owns the connection.</summary>
    /// <param name="APassword">If not empty, sets the password of the parsed connection URI to this value.</param>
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
  Data.Sql.Oracle.Api,
  Data.Sql.Redact,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

{$REGION 'TOracleProvider'}

constructor TOracleProvider.Create(ADatabase: TOracleDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  // 방언은 접속 전에 만들어진다 — 버전은 쓸 때마다 지금 연결에 묻는다(11g 는 FETCH FIRST 가 없다).
  FDialect := TOracleDialect.Create(
    function: Integer
    begin
      Result := OraDatabase.ServerMajor;
    end);
  FConnection := TOracleConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TOracleProvider.OraDatabase: TOracleDatabase;
begin
  Result := TOracleDatabase(FDatabase);
end;

function TOracleProvider.DatabaseConnected: Boolean;
begin
  Result := OraDatabase.Connected;
end;

procedure TOracleProvider.CloseDatabase;
begin
  OraDatabase.Close;
end;

procedure TOracleProvider.InvalidateSchemaCache;
begin
  OraDatabase.InvalidateSchemaCache;
end;

function TOracleProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OraDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TOracleProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OraDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TOracleProvider.RegisterCommands;
begin
  // 접속 때 DLL 이 받아 둔 서버 버전 문자열(질의 없음) — 버전마다 판정이 갈리는 SQL 린트가 쓴다.
  FCommandRouter.Add('server_version',
    function(const AParams: string): string
    begin
      Result := string(LumiOracle_ServerVersion(OraDatabase.Handle));
    end);
  FCommandRouter.Add('analyze',
    function(const AParams: string): string
    begin
      // 통계 수집은 서버 상태를 변경하므로 읽기 전용 세션에서 차단
      if FReadOnly then
      begin
        Exit('read-only');
      end;

      if AParams <> '' then
      begin
        OraDatabase.Execute('ANALYZE TABLE "' + AParams.Replace('"', '""') + '" COMPUTE STATISTICS');
        Result := 'ok';
      end
      else
        Result := 'Table name required';
    end);

  FCommandRouter.Add('gather_stats',
    function(const AParams: string): string
    begin
      // 통계 수집은 서버 상태를 변경하므로 읽기 전용 세션에서 차단
      if FReadOnly then
      begin
        Exit('read-only');
      end;

      if AParams <> '' then
      begin
        OraDatabase.ExecuteBlock(
          'BEGIN DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => ''' +
          AParams.Replace('''', '''''') + '''); END;');
        Result := 'ok';
      end
      else
        Result := 'Table name required';
    end);

  FCommandRouter.Add('validate_structure',
    function(const AParams: string): string
    begin
      // 구조 검증(VALIDATE STRUCTURE)은 서버 상태를 변경할 수 있어 읽기 전용 세션에서 차단
      if FReadOnly then
      begin
        Exit('read-only');
      end;

      if AParams <> '' then
      begin
        OraDatabase.Execute('ANALYZE TABLE "' + AParams.Replace('"', '""') + '" VALIDATE STRUCTURE');
        Result := 'ok';
      end
      else
        Result := 'Table name required';
    end);
end;

function TOracleProvider.GetDisplayName: string;
begin
  Result := 'Oracle';
end;

function TOracleProvider.GetFilePath: string;
begin
  Result := OraDatabase.ConnectionURI;
end;

function TOracleProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;')
      .Replace('>', '&gt;').Replace('"', '&quot;');
  end;

var
  LParams: TOracleConnectionParams;
begin
  if ParseOracleURI(OraDatabase.ConnectionURI, LParams) then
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

    Result := '<html><b>' + Esc(LParams.ServiceName) + '</b><br>' +
      '<span style="color:#909090">' + Esc(LParams.Host) + ':' + IntToStr(LParams.Port) + '</span><br>' +
      '<span style="color:#909090">' + Esc(LParams.User) + '</span><br>' +
      '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
  end
  else
    Result := '<html>' + Esc(OraDatabase.ConnectionURI);
end;

function TOracleProvider.GetIconName: string;
begin
  Result := TDialects.Oracle;
end;

function TOracleProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := OraDatabase.GetTables;
end;

function TOracleProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := OraDatabase.GetColumns(ATable);
end;

function TOracleProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := OraDatabase.GetIndexes(ATable);
end;

function TOracleProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := OraDatabase.GetTriggers(ATable);
end;

function TOracleProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  if not GetConnected then
    Exit(nil);

  var LConn := FConnection;
  SetLength(Result, 4);
  Result[0].Name := 'version';
  Result[0].Value := string(LumiOracle_ServerVersion(OraDatabase.Handle));
  Result[1].Name := 'character_set';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT VALUE FROM NLS_DATABASE_PARAMETERS WHERE PARAMETER = ''NLS_CHARACTERSET''', Result[1].Value);
  Result[2].Name := 'nls_language';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT VALUE FROM NLS_DATABASE_PARAMETERS WHERE PARAMETER = ''NLS_LANGUAGE''', Result[2].Value);
  Result[3].Name := 'instance_name';
  TConnectionCommon.TryQueryStr(LConn, 'SELECT SYS_CONTEXT(''USERENV'', ''INSTANCE_NAME'') FROM DUAL', Result[3].Value);
end;

function TOracleProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT OBJECT_NAME FROM ALL_PROCEDURES ' +
    'WHERE OBJECT_TYPE=''FUNCTION'' AND OWNER=USER ORDER BY OBJECT_NAME');

  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'FUNCTION';
    Result[I].ReturnType := '';
    Result[I].Language := '';
  end;
end;

function TOracleProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT OBJECT_NAME FROM ALL_PROCEDURES ' +
    'WHERE OBJECT_TYPE=''PROCEDURE'' AND OWNER=USER ORDER BY OBJECT_NAME');
  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].RoutineType := 'PROCEDURE';
    Result[I].ReturnType := '';
    Result[I].Language := '';
  end;
end;

function TOracleProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  var LQR := ListOf(
    'SELECT SEQUENCE_NAME, LAST_NUMBER, INCREMENT_BY FROM ALL_SEQUENCES ' +
    'WHERE SEQUENCE_OWNER=USER ORDER BY SEQUENCE_NAME');

  SetLength(Result, LQR.RowCount);
  for var I := 0 to LQR.RowCount - 1 do
  begin
    Result[I].Name := LQR.GetCell(0, I);
    Result[I].CurrentValue := StrToInt64Def(LQR.GetCell(1, I), 0);
    Result[I].Increment := StrToInt64Def(LQR.GetCell(2, I), 1);
  end;
end;

function TOracleProvider.GetDDL(const ATable: string): string;
begin
  Result := OraDatabase.GetTableSQL(ATable);
end;

function TOracleProvider.GenerateUpsert(const ATable: string): string;
begin
  InvalidateSchemaCache;
  Result := TSQLUpsertBuilder.BuildOracleMerge(FDialect, ATable,
    TSQLUpsertBuilder.SplitColumns(OraDatabase.GetColumns(ATable)));
end;

function TOracleProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := OraDatabase.GetTableInfo(ATable);
end;

function TOracleProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := OraDatabase.GetForeignKeys(ATable);
end;

function TOracleProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
  if not GetConnected then
    Exit;

  try
    if SameText(AType, 'table') then
      Result := FConnection.QueryStr(
        Format('SELECT COMMENTS FROM ALL_TAB_COMMENTS ' +
          'WHERE OWNER = USER AND TABLE_NAME = ''%s''',
          [AName.Replace('''', '''''')]))
    else
    if SameText(AType, 'column') then
      Result := FConnection.QueryStr(
        Format('SELECT COMMENTS FROM ALL_COL_COMMENTS ' +
          'WHERE OWNER = USER AND TABLE_NAME = ''%s'' AND COLUMN_NAME = ''%s''',
          [AName.Replace('''', ''''''), ASubName.Replace('''', '''''')]))
    ;
  except
    on E: Exception do
    begin
      // 읽기 전용 조회 — 실패해도 빈 코멘트로 처리하되 빌드 구성과 무관하게 로깅
      TLog.Instance.Error(
        Format('Oracle GetComment 실패: %s.%s (%s: %s)',
          [AName, ASubName, E.ClassName, E.Message]), 'Oracle');
    end;
  end;
end;

procedure TOracleProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if not GetConnected then
    Exit;

  try
    if SameText(AType, 'table') then
    begin
      OraDatabase.Execute(
        Format('COMMENT ON TABLE "%s" IS ''%s''',
          [AName.Replace('"', '""'), AComment.Replace('''', '''''')]));
    end
    else
    if SameText(AType, 'column') then
    begin
      OraDatabase.Execute(
        Format('COMMENT ON COLUMN "%s"."%s" IS ''%s''',
          [AName.Replace('"', '""'), ASubName.Replace('"', '""'),
           AComment.Replace('''', '''''')]));
    end
    ;
  except
    on E: Exception do
    begin
      // 코멘트 쓰기는 데이터 변경이므로 조용히 삼키면 안 된다 — 로깅 후 재전파
      TLog.Instance.Error(
        Format('Oracle SetComment 실패: %s.%s (%s: %s)',
          [AName, ASubName, E.ClassName, E.Message]), 'Oracle');
      raise;
    end;
  end;
end;

function TOracleProvider.CommentsSql: string;
begin
  // GetComment 와 같은 기준 — 접속 사용자 소유 객체.
  Result := '''
    SELECT TABLE_NAME, NULL, COMMENTS, USER FROM USER_TAB_COMMENTS WHERE COMMENTS IS NOT NULL
    UNION ALL
    SELECT TABLE_NAME, COLUMN_NAME, COMMENTS, USER FROM USER_COL_COMMENTS WHERE COMMENTS IS NOT NULL
    ''';
end;

function TOracleProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT USER FROM DUAL';
end;

function TOracleProvider.OtherSchemaColumnsSql: string;
begin
  // 주의: ORACLE_MAINTAINED(12c+)로 시스템 계정을 거른다 — 빼지 않으면 SYS·MDSYS 등의 수십만 열이 쏟아진다.
  //   ROWNUM 으로 자른다(FETCH FIRST 는 12c 부터라 11g 에서 오류).
  //   주의: 11g 에는 ORACLE_MAINTAINED 가 없다 — 질의가 통째로 실패한다. 11g 가 설치하는 계정 이름으로 대신 거른다.
  var LSystemFilter := 'u.ORACLE_MAINTAINED = ''N''';
  if (OraDatabase.ServerMajor > 0) and (OraDatabase.ServerMajor < 12) then
  begin
    LSystemFilter := '''
      u.USERNAME NOT IN ('SYS','SYSTEM','OUTLN','DBSNMP','APPQOSSYS','DIP','ORACLE_OCM','XDB','ANONYMOUS',
        'CTXSYS','MDSYS','ORDSYS','ORDDATA','ORDPLUGINS','SI_INFORMTN_SCHEMA','OLAPSYS','EXFSYS','WMSYS',
        'SYSMAN','MGMT_VIEW','FLOWS_FILES','APEX_PUBLIC_USER','SPATIAL_CSW_ADMIN_USR','SPATIAL_WFS_ADMIN_USR',
        'MDDATA','OWBSYS','OWBSYS_AUDIT','XS$NULL')
        AND u.USERNAME NOT LIKE 'APEX\_%' ESCAPE '\'
      ''';
  end;

  Result := Format('''
    SELECT * FROM (
      SELECT c.OWNER, c.TABLE_NAME, c.COLUMN_NAME, c.DATA_TYPE
        FROM ALL_TAB_COLUMNS c
        JOIN ALL_USERS u ON u.USERNAME = c.OWNER
       WHERE c.OWNER <> USER AND %s
       ORDER BY c.OWNER, c.TABLE_NAME, c.COLUMN_ID
    ) WHERE ROWNUM <= %d
    ''', [LSystemFilter, OTHER_SCHEMA_ROW_LIMIT]);
end;

function TOracleProvider.HasCommentTable: Boolean;
begin
  { Oracle은 네이티브 COMMENT ON 지원 — 항상 True }
  Result := GetConnected;
end;

{$ENDREGION}

{$REGION 'TOracleProviderFactory'}

function TOracleProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TOracleDatabase;
begin
  if not AFilePath.StartsWith('oracle://', True) then
    raise EOracleError.Create(LumiOracle_MISUSE, 'Invalid Oracle URI: ' + RedactConnectionString(AFilePath));

  LDB := TOracleDatabase.Create;
  try
    { AFilePath에 password가 없으면 APassword를 삽입 }
    var LURI := AFilePath;
    if APassword <> '' then
      LURI := InsertPasswordToOracleURI(LURI, APassword);

    LDB.Open(LURI);

    // 생성자가 예외를 던져도 LDB 가 누수되지 않도록 try 범위 안에서 생성
    Result := TOracleProvider.Create(LDB, True);
  except
    LDB.Free;
    raise;
  end;
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.Oracle, TOracleProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbOracle, 'Oracle', TDialects.Oracle, 'oracle', 1521));

finalization
  UnregisterDatabaseDriver(dbOracle);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.Oracle);

end.
