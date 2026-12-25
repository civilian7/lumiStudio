/// <summary>
///   PostgreSQL IDatabaseProvider 구현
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
  ///   PostgreSQL provider 구현
  /// </summary>
  TPgProvider = class(TBaseProvider)
  protected
    { TBaseProvider 훅 }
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
    ///   구체 PostgreSQL database 객체 (서브클래스 내부용).
    /// </summary>
    function PgDatabase: TPgDatabase; inline;
  public
    constructor Create(ADatabase: TPgDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — 엔진 고유 구현 }
    function GetDisplayName: string; override;
    /// <summary>저장된 PostgreSQL 연결 URI.</summary>
    function GetFilePath: string; override;
    /// <summary>네비게이터의 PostgreSQL 아이콘 키(postgresql).</summary>
    function GetIconName: string; override;
    /// <summary>데이터베이스명, 서버 주소, 사용자, 연결 상태를 담은 HTML 힌트. 연결 중인 비기본 스키마도 표시.</summary>
    function GetHintText: string; override;

    /// <summary>활성 스키마에 속한 일반·파티션·외부 테이블과 뷰·구체화 뷰의 이름 및 유형.</summary>
    function GetTables: TArray<TNavTableInfo>; override;
    /// <summary>지정한 테이블의 컬럼 이름, 자료형, NULL 허용 여부, 기본값 및 기본 키 정보.</summary>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>지정한 테이블의 인덱스 이름, 유일성 및 구성 컬럼.</summary>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>활성 스키마에서 지정한 테이블의 트리거 이름. 테이블명이 비어 있으면 스키마 전체의 고유 트리거 이름.</summary>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>연결 중인 서버의 버전과 최대 연결 수, 현재 데이터베이스의 인코딩과 정렬 규칙.</summary>
    function GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>pg_catalog와 information_schema를 제외한 조회 가능한 시퀀스의 이름과 증가량.</summary>
    /// <remarks>주의: CurrentValue는 실제 시퀀스 값과 관계없이 항상 0.</remarks>
    function GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>pg_catalog와 information_schema를 제외한 조회 가능한 함수의 이름, 반환 자료형 및 구현 언어.</summary>
    function GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>pg_catalog와 information_schema를 제외한 조회 가능한 프로시저의 이름.</summary>
    function GetProcedures: TArray<TNavRoutineInfo>; override;

    /// <summary>컬럼과 기본 키를 바탕으로 재구성한 CREATE TABLE 문 또는 뷰 정의를 담은 CREATE OR REPLACE VIEW 문.</summary>
    function GetDDL(const ATable: string): string; override;
    /// <summary>기본 키 충돌 시 비키 컬럼을 갱신하는 INSERT 문 생성. 키 컬럼만 있으면 DO NOTHING 적용.</summary>
    /// <remarks>주의: 기본 키가 없으면 충돌 처리 절이 없는 일반 INSERT 생성.</remarks>
    function GenerateUpsert(const ATable: string): string; override;
    /// <summary>지정한 테이블의 컬럼과 기본 키, 외래 키, 단일 컬럼 UNIQUE 및 CHECK 제약 정보.</summary>
    function GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>지정한 테이블의 외래 키 컬럼, 참조 테이블과 컬럼, UPDATE 및 DELETE 동작.</summary>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>search_path로 찾은 테이블 또는 해당 테이블의 컬럼에 등록된 PostgreSQL 코멘트.</summary>
    function GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>COMMENT ON으로 테이블 또는 컬럼의 코멘트 저장. 미접속 상태나 그 외 유형은 처리 생략.</summary>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>PostgreSQL의 기본 코멘트 기능을 사용할 수 있는 연결 상태면 True.</summary>
    function HasCommentTable: Boolean; override;

    { ---- 스키마 관리 (PG 고유 — IDatabaseProvider 에는 미노출) ---- }

    /// <summary>
    ///   비시스템 스키마 목록 (네비게이터 드롭다운/스위처 용).
    /// </summary>
    function GetSchemas: TArray<string>;

    /// <summary>
    ///   현재 활성 스키마 — current_schema().
    /// </summary>
    function GetCurrentSchema: string;

    /// <summary>
    ///   활성 스키마 전환 — primary/worker 양쪽에 SET search_path 발행 + 캐시 무효화.
    /// </summary>
    procedure SetCurrentSchema(const ASchema: string);

    /// <summary>
    ///   내부 PostgreSQL database 객체
    /// </summary>
    property Database: TPgDatabase read PgDatabase;
  end;

  /// <summary>
  ///   PostgreSQL provider factory
  /// </summary>
  TPgProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>postgresql:// URI로 데이터베이스를 열고 그 연결을 소유하는 Provider 생성.</summary>
    /// <remarks>주의: APassword가 비어 있지 않고 URI를 파싱할 수 있으면 URI의 기존 비밀번호를 덮어씀.</remarks>
    function CreateProvider(const AFilePath: string;
      const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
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
      var LSchema := PgDatabase.GetCurrentSchema;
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
  Result[1].Value := LConn.QueryStr('SELECT pg_encoding_to_char(encoding) FROM pg_database WHERE datname = current_database()');
  Result[2].Name := 'collation';
  Result[2].Value := LConn.QueryStr('SELECT datcollate FROM pg_database WHERE datname = current_database()');
  Result[3].Name := 'max_connections';
  Result[3].Value := LConn.QueryStr('SELECT setting FROM pg_settings WHERE name = ''max_connections''');
end;

function TPgProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  try
    var LQR := FConnection.Query(
      'SELECT routine_name, data_type, external_language FROM information_schema.routines ' +
      'WHERE routine_schema NOT IN (''pg_catalog'',''information_schema'') ' +
      'AND routine_type=''FUNCTION'' ORDER BY routine_name');
    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].RoutineType := 'FUNCTION';
        Result[I].ReturnType := LQR.GetCell(1, I);
        Result[I].Language := LQR.GetCell(2, I);
      end;
    end;
  except
    on E: Exception do
      TLog.Instance.Error(Format('함수 목록 조회 실패: %s: %s',
        [E.ClassName, E.Message]), 'PG');
  end;
end;

function TPgProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  try
    var LQR := FConnection.Query(
      'SELECT routine_name FROM information_schema.routines ' +
      'WHERE routine_schema NOT IN (''pg_catalog'',''information_schema'') ' +
      'AND routine_type=''PROCEDURE'' ORDER BY routine_name');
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
      TLog.Instance.Error(Format('프로시저 목록 조회 실패: %s: %s',
        [E.ClassName, E.Message]), 'PG');
  end;
end;

function TPgProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
  begin
    Exit;
  end;

  try
    var LQR := FConnection.Query(
      'SELECT sequence_name, 0, increment FROM information_schema.sequences ' +
      'WHERE sequence_schema NOT IN (''pg_catalog'',''information_schema'') ORDER BY sequence_name');
    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].CurrentValue := 0;
        Result[I].Increment := StrToInt64Def(LQR.GetCell(2, I), 1);
      end;
    end;
  except
    on E: Exception do
      TLog.Instance.Error(Format('시퀀스 목록 조회 실패: %s: %s',
        [E.ClassName, E.Message]), 'PG');
  end;
end;

function TPgProvider.GetDDL(const ATable: string): string;
begin
  Result := PgDatabase.GetTableSQL(ATable);
end;

function TPgProvider.GenerateUpsert(const ATable: string): string;
begin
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

{$ENDREGION}

finalization
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.PostgreSQL);

end.
