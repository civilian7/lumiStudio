/// <summary>
///   MSSQL IDatabaseProvider 구현 (ODBC 기반)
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
  ///   MSSQL provider 구현 (ODBC 기반)
  /// </summary>
  TMssqlProvider = class(TBaseProvider)
  protected
    { TBaseProvider 훅 }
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
    ///   구체 ODBC database 객체 (서브클래스 내부용).
    /// </summary>
    function OdbcDatabase: TOdbcDatabase; inline;
  public
    constructor Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — 엔진 고유 구현 }
    function  GetDisplayName: string; override;
    /// <summary>ODBC 데이터베이스에 저장된 표시용 연결 URI를 반환한다.</summary>
    function  GetFilePath: string; override;
    /// <summary>SQL Server 연결 아이콘의 키인 'mssql'을 반환한다.</summary>
    function  GetIconName: string; override;
    /// <summary>데이터베이스명, 서버 주소와 포트, 인증 정보 및 연결 상태를 HTML 힌트로 반환한다.</summary>
    /// <remarks>URI를 해석할 수 없으면 URI 문자열을 HTML 힌트로 표시한다.</remarks>
    function  GetHintText: string; override;
    /// <summary>ODBC 메타데이터에서 테이블과 뷰의 이름 및 종류를 조회한다.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>지정한 테이블의 열 이름, 자료형, 기본 키 순서 및 기본값 정보를 조회한다.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>지정한 테이블의 인덱스 이름, 고유 여부 및 구성 열을 조회한다.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>지정한 테이블에 정의된 트리거 이름을 조회한다.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>서버 버전과 현재 데이터베이스의 이름, 정렬 규칙 및 호환성 수준을 조회한다.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>시퀀스 이름, 현재 값 및 증가량을 이름순으로 조회한다.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>SQL 스칼라 함수와 인라인 및 다중 문 테이블 반환 함수를 이름순으로 조회한다.</summary>
    /// <remarks>주의: ReturnType에는 SQL 반환 자료형 대신 sys.objects의 type_desc가 들어간다.</remarks>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>현재 데이터베이스의 저장 프로시저 이름을 이름순으로 조회한다.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>모듈 정의를 조회하고, 정의가 없으면 열 메타데이터로 CREATE TABLE 문을 구성한다.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>기본 키를 기준으로 행을 갱신하거나 삽입하는 MERGE 문을 생성한다.</summary>
    /// <remarks>기본 키가 없으면 안내 주석과 함께 INSERT 문을 반환한다.</remarks>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>지정한 테이블의 열별 자료형, 기본값, 키 정보 및 테이블 수준 CHECK 제약을 조회한다.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>지정한 테이블의 외래 키에서 참조하는 테이블과 열, 갱신 및 삭제 규칙을 조회한다.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>테이블 또는 열의 MS_Description 확장 속성 값을 조회한다.</summary>
    /// <returns>설명 문자열. 미연결 상태, 미지원 유형 또는 조회 실패 시 빈 문자열을 반환한다.</returns>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>테이블 또는 열의 MS_Description 확장 속성을 추가하거나 갱신한다.</summary>
    /// <remarks>주의: 기존 설명이 빈 문자열이면 추가를 시도하며, 속성 쓰기 예외는 로그에만 기록한다.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>확장 속성으로 설명을 사용할 수 있는지 현재 연결 상태로 판단한다.</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>
    ///   내부 ODBC database 객체
    /// </summary>
    property Database: TOdbcDatabase read OdbcDatabase;
  end;

  /// <summary>
  ///   MSSQL provider factory
  /// </summary>
  TMssqlProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>mssql:// URI로 ODBC 연결을 열고 그 연결을 소유하는 공급자를 생성한다.</summary>
    /// <param name="APassword">비어 있지 않으면 URI의 암호를 대체한다. Windows 통합 인증에서는 사용하지 않는다.</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.Odbc.Api,
  Data.Sql.Redact,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

type
  /// <summary>
  ///   MSSQL 전용 Connection. SQL Server 는 ANSI SAVEPOINT 를 지원하지 않으므로
  ///   savepoint 를 T-SQL 문법으로 발행한다. generic TOdbcConnection 은 베이스의
  ///   표준 ANSI savepoint(PostgreSQL/MySQL 등 다른 ODBC 백엔드 호환)를 사용한다.
  /// </summary>
  TMssqlConnection = class(TOdbcConnection)
  public
    procedure BeginSavepoint(const AName: string); override;
    procedure ReleaseSavepoint(const AName: string); override;
    procedure RollbackToSavepoint(const AName: string); override;
  end;

{$REGION 'TMssqlConnection'}
procedure TMssqlConnection.BeginSavepoint(const AName: string);
begin
  { MSSQL: ANSI 'SAVEPOINT' 미지원 → 'SAVE TRANSACTION <name>'. }
  CheckStatement('SAVE TRANSACTION');
  ExecuteTraced('SAVE TRANSACTION ' + TConnectionCommon.QuoteSavepointName(AName));
end;

procedure TMssqlConnection.ReleaseSavepoint(const AName: string);
begin
  { MSSQL: 'RELEASE SAVEPOINT' 미지원 — savepoint 는 COMMIT 시 암묵 해제. no-op. }
end;

procedure TMssqlConnection.RollbackToSavepoint(const AName: string);
begin
  { MSSQL: ANSI 'ROLLBACK TO SAVEPOINT' 미지원 → 'ROLLBACK TRANSACTION <name>'.
    savepoint 이후 변경만 취소하고 트랜잭션은 유지. }
  CheckStatement('ROLLBACK TRANSACTION TO');
  ExecuteTraced('ROLLBACK TRANSACTION ' + TConnectionCommon.QuoteSavepointName(AName));
end;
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
  { MSSQL 전용 savepoint(SAVE/ROLLBACK TRANSACTION) override 를 실제로 타게 하려면
    베이스 TOdbcConnection 이 아닌 TMssqlConnection 으로 생성해야 한다.
    베이스로 생성하면 TMssqlConnection 의 override 가 죽은 코드가 되어
    ANSI SAVEPOINT 문법(MSSQL 미지원)이 그대로 나가 savepoint 가 전면 실패한다. }
  FConnection := TMssqlConnection.Create(ADatabase, False);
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
      Result[0].Value := LConn.QueryStr('SELECT @@VERSION');
    end;
  end;

  Result[1].Name := 'database';
  Result[1].Value := LConn.QueryStr('SELECT DB_NAME()');
  Result[2].Name := 'collation';
  Result[2].Value := LConn.QueryStr('SELECT DATABASEPROPERTYEX(DB_NAME(), ''Collation'')');
  Result[3].Name := 'compatibility_level';
  Result[3].Value := LConn.QueryStr('SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME()');
end;

function TMssqlProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  try
    var LQR := FConnection.Query(
      'SELECT name, type_desc FROM sys.objects WHERE type IN (''FN'',''IF'',''TF'') ORDER BY name');

    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].RoutineType := 'FUNCTION';
        Result[I].ReturnType := LQR.GetCell(1, I);
        Result[I].Language := '';
      end;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('[MSSQL] GetFunctions 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TMssqlProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  try
    var LQR := FConnection.Query('SELECT name FROM sys.procedures ORDER BY name');
    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].RoutineType := 'PROCEDURE';
        Result[I].ReturnType := '';
        Result[I].Language := '';
      end;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('[MSSQL] GetProcedures 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TMssqlProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  try
    var LQR := FConnection.Query('SELECT name, current_value, increment FROM sys.sequences ORDER BY name');
    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].CurrentValue := StrToInt64Def(LQR.GetCell(1, I), 0);
        Result[I].Increment := StrToInt64Def(LQR.GetCell(2, I), 1);
      end;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('[MSSQL] GetSequences 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TMssqlProvider.GetDDL(const ATable: string): string;
begin
  Result := OdbcDatabase.GetTableSQL(ATable);
end;

function TMssqlProvider.GenerateUpsert(const ATable: string): string;
begin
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

finalization
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.MSSQL);

end.
