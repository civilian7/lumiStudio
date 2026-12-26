/// <summary>
///   High-level PostgreSQL wrapper. DLL 호출을 Delphi 타입으로 래핑합니다.
/// </summary>
unit Data.Sql.PostgreSQL.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.Utils,
  Data.Sql.SchemaCache,
  Data.Sql.PostgreSQL.Api,
  Data.Sql.PostgreSQL.Meta,
  Data.Sql.PostgreSQL.Types;
{$ENDREGION}

type
  /// <summary>
  ///   High-level PostgreSQL database wrapper
  /// </summary>
  TPgDatabase = class
  private
    { 스키마 메타데이터 캐시 — DLL 호출 + JSON 파싱 중복 제거.
      DDL 실행/Close 시 InvalidateSchemaCache 로 전체 무효화된다.
      세대 카운터/락/딕셔너리 스캐폴딩은 TSchemaCache 로 추출됨. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HPgDB;
    { 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 다시 열어도 유지된다. }
    FCommandTimeoutMs: Integer;
    { FHandle/FMetaHandle 의 read/write 를 직렬화하는 전용 락.
      Interrupt(취소 스레드) 와 Open/Close 의 핸들 교체 간 TOCTOU/UAF 방지용.
      FCache.FCS 와는 별개 — 캐시 락은 의도적으로 ALoader 밖에서 풀리기 때문. }
    FHandleLock: TCriticalSection;
    FMetaHandle: HPgDB;
    { 메타 연결 — URI 에 meta=1 일 때만, 처음 쓸 때 연다. 그때 쓸 접속 문자열(비밀번호 포함)과 런타임 스키마 전환 문장. }
    FMetaEnabled: Boolean;
    FOpenURI: string;
    FMetaTried: Boolean;
    FSchemaSql: string;

    procedure ApplyCommandTimeout;
    function GetConnected: Boolean;
    function GetMetaHandle: HPgDB;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   스키마 메타데이터 캐시를 전체 무효화합니다 (모든 테이블).
    ///   DDL 실행 후 / 연결 종료 시 / 명시적 새로고침 시 호출.
    /// </summary>
    procedure InvalidateSchemaCache;
    /// <summary>
    ///   특정 테이블의 스키마 메타데이터 캐시만 무효화합니다.
    ///   테이블 목록 캐시도 함께 무효화 (테이블 추가/삭제 가능성).
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   PostgreSQL 서버에 URI로 연결합니다.
    /// </summary>
    /// <param name="AURI">
    ///   postgresql://user:password@host:port/database?ssl=1 형식 URI
    /// </param>
    procedure Open(const AURI: string);

    /// <summary>
    ///   연결을 닫습니다.
    /// </summary>
    procedure Close;

    /// <summary>
    ///   SQL 실행 (SELECT 없는 DML/DDL)
    /// </summary>
    /// <param name="ASQL">
    ///   SQL 문
    /// </param>
    procedure Execute(const ASQL: string);

    /// <summary>
    ///   마지막 에러 메시지
    /// </summary>
    function ErrorMessage: string;

    /// <summary>
    ///   테이블/뷰 목록 조회
    /// </summary>
    function GetTables: TArray<TNavTableInfo>;

    /// <summary>
    ///   테이블 컬럼 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;

    /// <summary>
    ///   테이블 인덱스 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;

    /// <summary>
    ///   테이블 외래 키 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;

    /// <summary>
    ///   테이블 트리거 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;

    /// <summary>
    ///   CREATE TABLE/VIEW SQL 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블/뷰명
    /// </param>
    function GetTableSQL(const ATable: string): string;

    /// <summary>
    ///   테이블 통합 상세 정보 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetTableInfo(const ATable: string): TNavTableDetail;

    /// <summary>
    ///   실행 중인 쿼리를 중단합니다 (thread-safe).
    /// </summary>
    procedure Interrupt;
    /// <summary>
    ///   명령 하나의 답을 기다리는 최대 시간(ms)을 정합니다. 0 은 제한 없음(기본).
    ///   그 시간 동안 서버가 답하지 않으면 그 호출은 예외로 끝나고 연결은 망가진 것으로 표시됩니다(<see cref="Broken"/>).
    /// </summary>
    /// <param name="ATimeoutMs">
    ///   제한 시간(ms). 0 이하는 제한 없음
    /// </param>
    procedure SetCommandTimeout(ATimeoutMs: Integer);
    /// <summary>
    ///   답이 없어 버린 연결인지. True 면 닫는 것 말고는 쓸 수 없습니다(이후의 호출은 서버에 가지 않고 바로 실패).
    /// </summary>
    function Broken: Boolean;
    /// <summary>
    ///   <see cref="SetCommandTimeout"/> 으로 정한 제한 시간(ms). 0 은 제한 없음.
    /// </summary>
    property CommandTimeoutMs: Integer read FCommandTimeoutMs;

    /// <summary>
    ///   비시스템 스키마 목록을 반환합니다 (pg_*/information_schema 제외).
    ///   Supabase 시스템 스키마(auth/storage/realtime/extensions 등)는 포함.
    /// </summary>
    function GetSchemas: TArray<string>;

    /// <summary>
    ///   현재 search_path 의 첫 항목 — current_schema() 결과.
    /// </summary>
    function GetCurrentSchema: string;

    /// <summary>
    ///   현재 세션의 기본 스키마를 변경합니다.
    ///   양쪽 libpq 연결(primary/worker) 에 SET search_path 발행 + 스키마 캐시 무효화.
    /// </summary>
    /// <remarks>
    ///   PgBouncer transaction 모드 풀러에서는 백엔드 connection 회전 시
    ///   SET 이 휘발될 수 있음. 영구 적용은 URI 의 schema= 파라미터 사용.
    /// </remarks>
    procedure SetCurrentSchema(const ASchema: string);
    /// <summary>SetCurrentSchema 로 기본 스키마를 바꾼 연결인지.</summary>
    function SchemaChanged: Boolean;
    /// <summary>세션을 접속 직후로 되돌립니다(DISCARD ALL). 트랜잭션 안에서는 할 수 없습니다.</summary>
    /// <exception cref="EPgError">서버가 거절했거나 답하지 않으면.</exception>
    procedure DiscardSession;

    /// <summary>주 연결 핸들이 할당되어 있으면 True를 반환합니다.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>연결에 사용한 사용자명, 호스트, 포트, 데이터베이스명으로 구성한 표시용 URI를 반환합니다.</summary>
    /// <remarks>주의: 파싱에 실패하면 입력 URI를 그대로 반환하므로 비밀번호가 포함될 수 있습니다.</remarks>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>SQL 실행에 사용하는 주 연결 핸들을 반환합니다. 연결이 닫혀 있으면 nil을 반환합니다.</summary>
    property Handle: HPgDB read FHandle;
    /// <summary>메타데이터 조회용 연결 핸들을 반환합니다. 별도 연결이 없으면 주 연결 핸들을 반환합니다.</summary>
    property MetaHandle: HPgDB read GetMetaHandle;
    /// <summary>구 이름 — <see cref="MetaHandle"/> 를 쓰십시오(당분간 유지).</summary>
    /// <remarks>
    ///   주의: 두 번째 연결은 <b>메타데이터 조회 전용</b>인데 이름이 worker 라, 실제로 일을
    ///   하는 primary 와 주객이 뒤바뀌어 읽혔다. 바깥 코드가 깨지지 않도록 구 이름을
    ///   당분간 남겨 둔다.
    /// </remarks>
    property WorkerHandle: HPgDB read GetMetaHandle;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion,
  Data.Sql.Redact;
{$ENDREGION}

{ TPgDatabase }

{$REGION 'TPgDatabase'}
constructor TPgDatabase.Create;
begin
  inherited;
  FHandle := nil;
  FMetaHandle := nil;
  FHandleLock := TCriticalSection.Create;
  FCache := TSchemaCache.Create(skcExact);
end;

destructor TPgDatabase.Destroy;
begin
  Close;
  FCache.Free;
  FHandleLock.Free;
  inherited;
end;

procedure TPgDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;

procedure TPgDatabase.InvalidateTableSchemaCache(const ATable: string);
begin
  FCache.InvalidateTable(ATable);
end;

function TPgDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TPgDatabase.GetMetaHandle: HPgDB;
var
  LURI: string;
  LSchemaSql: string;
  LMeta: HPgDB;
begin
  { 핸들 스냅샷 — Open/Close 의 핸들 교체와 경쟁하지 않도록 락 안에서 읽는다. }
  FHandleLock.Enter;
  try
    if (FMetaHandle <> nil) or (FHandle = nil) or FMetaTried or not FMetaEnabled then
    begin
      if FMetaHandle <> nil then
      begin
        Exit(FMetaHandle);
      end;

      Exit(FHandle);
    end;

    FMetaTried := True;
    LURI := FOpenURI;
    LSchemaSql := FSchemaSql;
  finally
    FHandleLock.Leave;
  end;

  { 주의: 메타 연결은 기본으로 열지 않는다(연결 하나) — 연결 풀의 항목마다 서버 연결을 하나 더 붙들어,
    풀 최대치가 서버 max_connections 를 먼저 다 쓴다(부하 시험). 긴 쿼리를 도는 동안 메타데이터를 따로
    조회해야 하는 도구만 URI 에 meta=1 을 붙인다. 여는 동안은 락 밖이다 — Interrupt 가 연결 수립을
    기다리지 않게. 실패하면 주 연결로 대신한다. }
  LMeta := nil;
  if LumiPgsql_Open(PWideChar(LURI), LMeta) <> LumiPgsql_OK then
  begin
    if LMeta <> nil then
    begin
      LumiPgsql_Close(LMeta);
      LMeta := nil;
    end;

    ODS('[PG] Meta open failed: ' + FConnectionURI);
  end
  else
  begin
    if FCommandTimeoutMs > 0 then
    begin
      LumiPgsql_SetCommandTimeout(LMeta, FCommandTimeoutMs);
    end;

    if LSchemaSql <> '' then
    begin
      LumiPgsql_Execute(LMeta, PWideChar(LSchemaSql));
    end;
  end;

  FHandleLock.Enter;
  try
    if (LMeta <> nil) and (FHandle <> nil) and (FMetaHandle = nil) then
    begin
      FMetaHandle := LMeta;
      LMeta := nil;
    end;

    if FMetaHandle <> nil then
    begin
      Result := FMetaHandle;
    end
    else
    begin
      Result := FHandle;
    end;
  finally
    FHandleLock.Leave;
  end;

  { 그 사이 닫혔거나 다른 스레드가 먼저 게시했으면 방금 연 것은 버린다. }
  if LMeta <> nil then
  begin
    LumiPgsql_Close(LMeta);
  end;
end;

procedure TPgDatabase.Open(const AURI: string);
var
  LRC: Integer;
  LMsg: string;
  LParams: TPgConnectionParams;
  LHandle: HPgDB;
begin
  Close;

  { primary 연결은 로컬에 먼저 받고, 성공 시에만 락 안에서 필드에 게시한다. }
  LHandle := nil;
  LRC := LumiPgsql_Open(PWideChar(AURI), LHandle);
  if LRC <> LumiPgsql_OK then
  begin
    LMsg := '';
    if LHandle <> nil then
    begin
      LMsg := LumiPgsql_GetErrorMessage(LHandle);
      LumiPgsql_Close(LHandle);
    end;

    { 주의: 주소에는 비밀번호가 들어 있다 — 가려서 넣는다. 드라이버가 준 글도 주소의 조각을 담을 수 있어 거른다. }
    if LMsg = '' then
      LMsg := 'Failed to connect to PostgreSQL: ' + RedactConnectionString(AURI)
    else
      LMsg := RedactConnectionError(LMsg, AURI);

    raise EPgError.Create(LRC, LMsg);
  end;

  { 표시용 URI 저장 (password 제거) }
  if ParsePgURI(AURI, LParams) then
    FConnectionURI := BuildPgURI(LParams.Host, LParams.Port, LParams.User, LParams.Database)
  else
    FConnectionURI := RedactConnectionString(AURI);

  { 핸들 게시 — Interrupt/GetMetaHandle 의 무락 읽기와 경쟁하지 않도록 락 안에서 대입. }
  FHandleLock.Enter;
  try
    FHandle := LHandle;
    FMetaHandle := nil;
    FMetaEnabled := DbUriWantsMeta(AURI);
    FOpenURI := AURI;
    FMetaTried := False;
    FSchemaSql := '';
  finally
    FHandleLock.Leave;
  end;

  { 다시 여는 연결에도 앞서 정한 제한 시간을 건다. 걸지 못하면 연 것을 닫고 알린다. }
  if FCommandTimeoutMs > 0 then
  begin
    try
      ApplyCommandTimeout;
    except
      Close;
      raise;
    end;
  end;

  { URI 의 schema= 파라미터는 DLL 이 libpq options 으로 변환해 startup 시 적용 —
    PgBouncer transaction 모드에서도 backend 교체 시마다 자동 재적용된다.
    여기서 추가로 SET 을 발행하지 않는다 (중복). 런타임 전환은 SetCurrentSchema. }

  { 최소 지원 버전 검증 — 등록된 콜백으로 토스트 (30일 throttle). }
  TDialectVersionPolicy.NotifyIfBelowMin('postgresql',
    string(LumiPgsql_ServerVersion(LHandle)));
end;

procedure TPgDatabase.Close;
var
  LHandle: HPgDB;
  LMeta: HPgDB;
begin
  { 연결 종료 — 캐시는 다음 연결과 무관하므로 전체 무효화. }
  InvalidateSchemaCache;

  { 핸들을 락 안에서 로컬로 떼어내고 즉시 nil 게시 — Interrupt 가 이미 해제된
    핸들을 보지 못하게 한다. 실제 LumiPgsql_Close 호출도 락 안에서 수행해
    진행 중인 Interrupt 의 LumiPgsql_Cancel 과 직렬화한다. }
  FHandleLock.Enter;
  try
    LMeta := FMetaHandle;
    FMetaHandle := nil;
    FOpenURI := '';
    FMetaTried := False;
    FSchemaSql := '';
    if LMeta <> nil then
      LumiPgsql_Close(LMeta);

    LHandle := FHandle;
    FHandle := nil;
    if LHandle <> nil then
    begin
      LumiPgsql_Close(LHandle);
      FConnectionURI := '';
    end;
  finally
    FHandleLock.Leave;
  end;
end;

procedure TPgDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EPgError.Create(LumiPgsql_MISUSE, 'Database not connected');

  LRC := LumiPgsql_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiPgsql_OK then
    raise EPgError.Create(LRC, LumiPgsql_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

function TPgDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiPgsql_GetErrorMessage(FHandle);
end;

function TPgDatabase.GetTables: TArray<TNavTableInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoadTables(
    function(var AResult: TArray<TNavTableInfo>): Boolean
    begin
      Result := False;
      try
        AResult := FetchTables(MetaHandle);
        Result := True;
      except
        on E: Exception do
          ODS('[PG] GetTables: %s', [E.Message]);
      end;
    end);
end;

function TPgDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoad<TArray<TNavColumnInfo>>(FCache.Columns,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavColumnInfo>): Boolean
    begin
      Result := False;
      try
        AResult := FetchColumns(MetaHandle, ATable);
        Result := True;
      except
        on E: Exception do
          ODS('[PG] GetColumns: %s', [E.Message]);
      end;
    end);
end;

function TPgDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoad<TArray<TNavIndexInfo>>(FCache.Indexes,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavIndexInfo>): Boolean
    begin
      Result := False;
      try
        AResult := FetchIndexes(MetaHandle, ATable);
        Result := True;
      except
        on E: Exception do
          ODS('[PG] GetIndexes: %s', [E.Message]);
      end;
    end);
end;

function TPgDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoad<TArray<TNavForeignKeyInfo>>(FCache.ForeignKeys,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavForeignKeyInfo>): Boolean
    begin
      Result := False;
      try
        AResult := FetchForeignKeys(MetaHandle, ATable);
        Result := True;
      except
        on E: Exception do
          ODS('[PG] GetForeignKeys: %s', [E.Message]);
      end;
    end);
end;

function TPgDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoad<TArray<TNavTriggerInfo>>(FCache.Triggers,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavTriggerInfo>): Boolean
    begin
      Result := False;
      try
        AResult := FetchTriggers(MetaHandle, ATable);
        Result := True;
      except
        on E: Exception do
          ODS('[PG] GetTriggers: %s', [E.Message]);
      end;
    end);
end;

function TPgDatabase.GetTableSQL(const ATable: string): string;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  Result := FetchTableSQL(MetaHandle, ATable);
end;

function TPgDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
begin
  Result := Default(TNavTableDetail);
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoad<TNavTableDetail>(FCache.TableInfo,
    FCache.KeyOf(ATable),
    function(var AResult: TNavTableDetail): Boolean
    begin
      Result := False;
      try
        AResult := FetchTableInfo(MetaHandle, ATable);
        { Name 이 비어있다면 fetch 실패 — 캐시 적재 거부 }
        Result := AResult.Name <> '';
      except
        on E: Exception do
          ODS('[PG] GetTableInfo: %s', [E.Message]);
      end;
    end);
end;

procedure TPgDatabase.ApplyCommandTimeout;
begin
  { 주의: 핸들은 이 객체를 쓰는 스레드만 바꾼다(Interrupt 는 읽기만) — 여기서는 락 없이 읽는다. }
  var LHandle := FHandle;
  if LHandle = nil then
    Exit;

  if LumiPgsql_SetCommandTimeout(LHandle, FCommandTimeoutMs) <> LumiPgsql_OK then
    raise EPgError.Create(LumiPgsql_ERROR, 'The command timeout could not be set: ' + string(LumiPgsql_GetErrorMessage(LHandle)));

  var LMeta := FMetaHandle;
  if (LMeta <> nil) and (LMeta <> LHandle) then
    LumiPgsql_SetCommandTimeout(LMeta, FCommandTimeoutMs);
end;

procedure TPgDatabase.SetCommandTimeout(ATimeoutMs: Integer);
begin
  if ATimeoutMs < 0 then
    ATimeoutMs := 0;

  var LPrevious := FCommandTimeoutMs;
  FCommandTimeoutMs := ATimeoutMs;
  try
    ApplyCommandTimeout;
  except
    FCommandTimeoutMs := LPrevious;
    raise;
  end;
end;

function TPgDatabase.Broken: Boolean;
begin
  var LHandle := FHandle;
  Result := (LHandle <> nil) and (LumiPgsql_IsBroken(LHandle) <> 0);
end;

procedure TPgDatabase.Interrupt;
begin
  { 취소 스레드에서 호출될 수 있음(thread-safe) — Close 가 핸들을 해제·교체하는
    것과 직렬화해야 한다. 핸들 읽기부터 LumiPgsql_Cancel 호출까지 락을 유지하여
    Close 가 그 사이 LumiPgsql_Close 로 해제한 핸들을 취소하지 못하게 한다(UAF 방지). }
  FHandleLock.Enter;
  try
    if FHandle <> nil then
      LumiPgsql_Cancel(FHandle);
  finally
    FHandleLock.Leave;
  end;
end;

function TPgDatabase.GetSchemas: TArray<string>;
const
  { pg_temp_*/pg_toast_* 시스템 임시 스키마는 제외. information_schema 도 숨김.
    Supabase 의 auth/storage/realtime 등은 포함 — 사용자가 탐색할 수 있어야 함. }
  SQL_SCHEMAS = '''
    SELECT nspname FROM pg_namespace
     WHERE nspname NOT LIKE 'pg\_%' ESCAPE '\'
       AND nspname <> 'information_schema'
     ORDER BY CASE WHEN nspname IN ('public') THEN 0 ELSE 1 END, nspname
    ''';
var
  LRows: TArray<TMetaRow>;
begin
  Result := nil;
  if MetaHandle = nil then
  begin
    Exit;
  end;

  LRows := ExecMetaSQL(MetaHandle, SQL_SCHEMAS, []);
  SetLength(Result, Length(LRows));

  { 값이 있는 셀만 누적 — 빈 셀 행을 건너뛰어 결과에 빈 스키마명 슬롯이 남지 않게 한다. }
  var LCount := 0;
  for var I := 0 to High(LRows) do
  begin
    if (Length(LRows[I]) > 0) and (LRows[I][0].Value <> '') then
    begin
      Result[LCount] := LRows[I][0].Value;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

function TPgDatabase.GetCurrentSchema: string;
var
  LRows: TArray<TMetaRow>;
begin
  Result := '';
  if MetaHandle = nil then
  begin
    Exit;
  end;

  LRows := ExecMetaSQL(MetaHandle, 'SELECT current_schema()', []);
  if (Length(LRows) > 0) and (Length(LRows[0]) > 0) then
    Result := LRows[0][0].Value;
end;

procedure TPgDatabase.SetCurrentSchema(const ASchema: string);
var
  LSQL: string;
  LRC: Integer;
begin
  if ASchema = '' then
  begin
    Exit;
  end;

  if FHandle = nil then
  begin
    Exit;
  end;

  { 식별자 따옴표 — 내부의 " 는 더블링. public 은 fallback 으로 항상 포함. }
  LSQL := Format('SET search_path TO "%s", public',
    [ASchema.Replace('"', '""')]);

  LRC := LumiPgsql_Execute(FHandle, PWideChar(LSQL));
  if LRC <> LumiPgsql_OK then
  begin
    ODS('[PG] SetCurrentSchema(primary) failed: %s',
      [string(LumiPgsql_GetErrorMessage(FHandle))]);
    Exit;
  end;

  FHandleLock.Enter;
  try
    FSchemaSql := LSQL;
  finally
    FHandleLock.Leave;
  end;

  if FMetaHandle <> nil then
  begin
    LRC := LumiPgsql_Execute(FMetaHandle, PWideChar(LSQL));
    if LRC <> LumiPgsql_OK then
      ODS('[PG] SetCurrentSchema(worker) failed: %s',
        [string(LumiPgsql_GetErrorMessage(FMetaHandle))]);
  end;

  { 스키마가 바뀌면 메타 캐시가 모두 무효. }
  InvalidateSchemaCache;
end;

function TPgDatabase.SchemaChanged: Boolean;
begin
  FHandleLock.Enter;
  try
    Result := FSchemaSql <> '';
  finally
    FHandleLock.Leave;
  end;
end;

procedure TPgDatabase.DiscardSession;
var
  LMeta: HPgDB;
begin
  Execute('DISCARD ALL');

  LMeta := nil;
  FHandleLock.Enter;
  try
    if FSchemaSql <> '' then
      LMeta := FMetaHandle;
    FSchemaSql := '';
  finally
    FHandleLock.Leave;
  end;

  if (LMeta <> nil) and (LumiPgsql_Execute(LMeta, 'RESET search_path') <> LumiPgsql_OK) then
    raise EPgError.Create(LumiPgsql_ERROR, LumiPgsql_GetErrorMessage(LMeta));

  { 앞사람의 임시 표나 스키마로 채운 것일 수 있다 }
  InvalidateSchemaCache;
end;

{$ENDREGION}

end.
