/// <summary>
///   High-level ODBC wrapper. DLL 호출을 Delphi 타입으로 래핑합니다.
/// </summary>
unit Data.Sql.Odbc.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.Json,
  System.Utils,
  Data.Sql.SchemaCache,
  Data.Sql.Odbc.Api,
  Data.Sql.Odbc.Types;
{$ENDREGION}

type
  /// <summary>
  ///   활성 페이징 커서를 finalize 하는 콜백(소유 Connection.CloseCursor).
  ///   method pointer 라 참조 카운트에 영향을 주지 않고, 등록/해제 시 비교 가능.
  /// </summary>
  TCursorCloseNotify = procedure of object;

  /// <summary>
  ///   High-level ODBC database wrapper
  /// </summary>
  TOdbcDatabase = class
  private
    { 스키마 메타데이터 캐시 — DLL 호출 + JSON 파싱 중복 제거.
      DDL 실행/Close 시 InvalidateSchemaCache 로 전체 무효화된다.
      세대 카운터/락/딕셔너리 스캐폴딩은 TSchemaCache 로 추출됨. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HOdbcDB;
    { 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 다시 열어도 유지된다. }
    FCommandTimeoutMs: Integer;

    { 핸들 필드(FHandle/FMetaHandle)의 read/write/native-close 직렬화 전용 락.
      PostgreSQL 의 검증된 패턴 — 임계영역은 핸들 접근/native close 로만 최소화하고,
      긴 메타 조회 본문은 AcquireMetaHandle 스냅샷으로 락 밖에서 수행한다
      (사용 구간은 FMetaBusy 카운터로 별도 표시 — I-3 완화, 하단 주석 참조). }
    FHandleLock: TCriticalSection;
    FMetaHandle: HOdbcDB;

    { AcquireMetaHandle 로 핸들을 받아간 뒤 아직 ReleaseMetaHandle 을 호출하지
      않은 진행 중 사용 건수. Close 는 native close 전에 이 값이 0이 될 때까지
      (상한 대기) 기다려, 메타 조회 중인 핸들을 Close 가 먼저 native close 하는
      use-after-free 창을 줄인다. TInterlocked 로 락 없이 증감한다. }
    FMetaBusy: Integer;
    { Close 진행 중 표시. True 인 동안 AcquireMetaHandle 은 신규 사용을 nil 로
      거부해 드레인 대기가 무한정 늘어나는 것을 막는다. FHandleLock 로 보호. }
    FClosing: Boolean;

    { 소유 Connection 들이 등록한 커서 finalize 콜백. Close/Destroy 가 네이티브
      핸들을 닫기 '전에' 호출해, 커서 stmt 가 닫힌 핸들보다 오래 살아 stale-handle
      finalize(use-after-free)로 이어지는 것을 차단한다. }
    FCursorClosers: TList<TCursorCloseNotify>;

    procedure ApplyCommandTimeout;
    function GetConnected: Boolean;
    function GetMetaHandle: HOdbcDB;
    /// <summary>
    ///   메타데이터 조회(CallMetaAPI 등)를 위해 워커 핸들을 '사용 중'으로 표시하고
    ///   반환합니다. Close 진행 중이거나 연결이 없으면 nil 을 반환합니다.
    ///   반환값이 nil 이 아니면 사용이 끝난 뒤 반드시 ReleaseMetaHandle 을
    ///   호출해야 합니다(try..finally 권장) — 그래야 Close 가 이 핸들을
    ///   native close 하기 전에 대기합니다.
    /// </summary>
    function AcquireMetaHandle: HOdbcDB;
    /// <summary>
    ///   AcquireMetaHandle 로 nil 이 아닌 핸들을 받은 경우, 사용이 끝났음을
    ///   표시합니다. Acquire 가 nil 을 반환했을 때는 호출하지 않습니다.
    /// </summary>
    procedure ReleaseMetaHandle;
    procedure NotifyCursorClosers;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   소유 Connection 이 자신의 CloseCursor 콜백을 등록합니다.
    ///   등록된 콜백은 Close/Destroy 진입 시 네이티브 핸들이 유효한 동안 호출됩니다.
    /// </summary>
    /// <param name="ANotify">
    ///   커서 finalize 콜백 (보통 Connection.CloseCursor)
    /// </param>
    procedure RegisterCursorCloser(const ANotify: TCursorCloseNotify);
    /// <summary>
    ///   등록한 커서 finalize 콜백을 해제합니다.
    ///   Connection 이 Database 보다 먼저 소멸할 때 dangling 콜백을 막기 위해
    ///   반드시 소멸자에서 호출해야 합니다.
    /// </summary>
    /// <param name="ANotify">
    ///   해제할 콜백
    /// </param>
    procedure UnregisterCursorCloser(const ANotify: TCursorCloseNotify);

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
    ///   ODBC 서버에 URI로 연결합니다.
    /// </summary>
    /// <param name="AURI">
    ///   odbc://user:password@host:port/database?driver=... 형식 URI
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
    ///   실행 중인 쿼리를 중단합니다.
    /// </summary>
    /// <remarks>
    ///   FHandle(primary) 접근과 LumiOdbc_Cancel 호출은 핸들 락(FHandleLock)으로
    ///   보호되어 Close 와 직렬화됩니다 — 해제된 핸들 cancel 로 인한
    ///   use-after-free 가 차단됩니다. 메타데이터 조회(GetTables/GetColumns 등)는
    ///   AcquireMetaHandle/ReleaseMetaHandle 쌍으로 사용 구간을 표시해
    ///   Close 가 그 구간이 끝나길(상한 대기) 기다린 뒤 native close 하도록
    ///   합니다 — 완전한 차단은 아닙니다. 상세 보장 범위는 GetMetaHandle 과
    ///   AcquireMetaHandle 의 주석을 참조하십시오.
    /// </remarks>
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

    /// <summary>주 ODBC 연결 핸들이 있으면 True를 반환합니다.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>연결에 사용한 URI를 표시용으로 반환하며, 파싱에 성공하면 비밀번호를 빼고 재구성합니다.</summary>
    /// <remarks>주의: URI 파싱에 실패하면 입력값을 그대로 반환하므로 비밀번호가 포함될 수 있습니다.</remarks>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>SQL 실행에 사용하는 네이티브 ODBC 주 연결 핸들을 반환합니다. 연결이 없으면 nil을 반환합니다.</summary>
    property Handle: HOdbcDB read FHandle;
    /// <summary>메타데이터 조회용 연결 핸들을 반환하며, 별도 연결이 없으면 주 연결 핸들을 반환합니다.</summary>
    /// <remarks>주의: 핸들을 읽는 동안에만 잠금을 유지하므로, 반환된 핸들을 사용하는 중에 Close가 해제할 수 있습니다.</remarks>
    property MetaHandle: HOdbcDB read GetMetaHandle;
    /// <summary>구 이름 — <see cref="MetaHandle"/> 를 쓰십시오(당분간 유지).</summary>
    /// <remarks>
    ///   주의: 두 번째 연결은 <b>메타데이터 조회 전용</b>인데 이름이 worker 라, 실제로 일을
    ///   하는 primary 와 주객이 뒤바뀌어 읽혔다. 바깥 코드가 깨지지 않도록 구 이름을
    ///   당분간 남겨 둔다.
    /// </remarks>
    property WorkerHandle: HOdbcDB read GetMetaHandle;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion,
  Data.Sql.Redact;
{$ENDREGION}

const
  { Close 가 진행 중인 AcquireMetaHandle~ReleaseMetaHandle 구간의 종료를
    기다리는 상한(ms). 정상적인 메타 조회는 이보다 훨씬 짧게 끝난다 — 상한을
    둔 이유는 비정상적으로 오래 걸리는(또는 응답 없는) 조회 하나 때문에
    Close/애플리케이션 종료가 무기한 멎는 것을 막기 위함이다. 상한 초과 시에도
    native close 는 강제 진행되므로, 그 경우 in-flight 호출측은 stale-handle
    오류를 받을 수 있다(완화이지 완전한 차단이 아님 — I-3 백로그 참조). }
  ODBC_CLOSE_DRAIN_TIMEOUT_MS = 5000;

{$REGION 'TOdbcDatabase'}

constructor TOdbcDatabase.Create;
begin
  inherited;

  FHandle := nil;
  FMetaHandle := nil;
  FMetaBusy := 0;
  FClosing := False;
  FHandleLock := TCriticalSection.Create;
  FCache := TSchemaCache.Create;
  FCursorClosers := TList<TCursorCloseNotify>.Create;
end;

destructor TOdbcDatabase.Destroy;
begin
  Close;
  FCursorClosers.Free;
  FCache.Free;
  FHandleLock.Free;

  inherited;
end;

procedure TOdbcDatabase.RegisterCursorCloser(const ANotify: TCursorCloseNotify);
begin
  FHandleLock.Enter;
  try
    if FCursorClosers.IndexOf(ANotify) < 0 then
      FCursorClosers.Add(ANotify);
  finally
    FHandleLock.Leave;
  end;
end;

procedure TOdbcDatabase.UnregisterCursorCloser(const ANotify: TCursorCloseNotify);
begin
  FHandleLock.Enter;
  try
    FCursorClosers.Remove(ANotify);
  finally
    FHandleLock.Leave;
  end;
end;

procedure TOdbcDatabase.NotifyCursorClosers;
var
  LSnapshot: TArray<TCursorCloseNotify>;
begin
  { 콜백 목록을 락 안에서 스냅샷만 받고, 실제 finalize 는 락 밖에서 수행한다
    (CloseCursor 는 핸들 락을 잡지 않지만 재진입/데드락 여지를 원천 차단). }
  FHandleLock.Enter;
  try
    LSnapshot := FCursorClosers.ToArray;
  finally
    FHandleLock.Leave;
  end;

  for var LNotify in LSnapshot do
  begin
    if Assigned(LNotify) then
    begin
      try
        LNotify();
      except
        on E: Exception do
        begin
          { 커서 finalize 실패는 Close 진행을 막지 않는다 — 로깅만. }
          ODS('[ODBC] CursorCloser 실패: %s', [E.Message]);
        end;
      end;
    end;
  end;
end;

procedure TOdbcDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;

procedure TOdbcDatabase.InvalidateTableSchemaCache(const ATable: string);
begin
  FCache.InvalidateTable(ATable);
end;

function TOdbcDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TOdbcDatabase.GetMetaHandle: HOdbcDB;
begin
  { 주의: 주의(실제 보장 범위 — 과거 주석이 과장했던 부분을 정정):
    이 함수는 핸들 '값'의 read 만 락 안에서 직렬화한다. 반환된 스냅샷으로
    메타 조회 본문(prepare/step/finalize 등 native 호출)을 락 '밖'에서 수행하는
    동안에는 Close 와 아무 동기화가 없다 — Close 가 그 사이에 진입하면
    동일 핸들 값을 native close 해버릴 수 있고, 이는 진행 중인 호출측 입장에서
    use-after-free 창이다(락은 필드 대입만 직렬화할 뿐, 핸들의 '사용 기간'을
    보호하지 않는다). 완전한 차단은 native 측 참조 카운팅/pin 이 필요해
    범위가 크므로 보류한다(백로그).
    이 유닛 내부의 CallMetaAPI 호출부는 이 함수 대신 AcquireMetaHandle /
    ReleaseMetaHandle 쌍을 사용해 위 창을 최소화한다 — 사용 기간 동안
    FMetaBusy 카운터를 세워 Close 가 그 값이 0이 될 때까지(상한 대기) 기다린
    뒤에만 native close 하도록 한다. 완전한 보장은 아니다(상한 초과 시 강제
    진행) — 신규 코드는 가능하면 GetMetaHandle 대신 Acquire/Release 쌍을
    사용할 것.
    폴백 시 FHandle(primary) 을 그대로 돌려준다. }
  FHandleLock.Enter;
  try
    if FMetaHandle <> nil then
      Result := FMetaHandle
    else
      Result := FHandle;
  finally
    FHandleLock.Leave;
  end;
end;

function TOdbcDatabase.AcquireMetaHandle: HOdbcDB;
begin
  { FMetaBusy 증가까지 FHandleLock 안에서 수행해, "핸들 값을 읽는 시점"과
    "사용 중으로 표시하는 시점" 사이에 Close 가 끼어들 여지를 없앤다.
    Close 는 FClosing 을 세운 뒤 이 카운터가 0이 될 때까지 대기하므로,
    여기서 nil 이 아닌 값을 반환받았다면 ReleaseMetaHandle 호출 전까지는
    (상한 대기 내에서) native close 되지 않는다. }
  Result := nil;
  FHandleLock.Enter;
  try
    if FClosing then
      Exit;

    if FMetaHandle <> nil then
      Result := FMetaHandle
    else
      Result := FHandle;

    if Result <> nil then
      TInterlocked.Increment(FMetaBusy);
  finally
    FHandleLock.Leave;
  end;
end;

procedure TOdbcDatabase.ReleaseMetaHandle;
begin
  { 락 없이 원자적으로 감소 — Close 는 이 카운터를 폴링으로 관찰하므로
    여기서 FHandleLock 을 다시 잡을 필요가 없다(잡으면 Close 대기 루프와
    불필요하게 경합한다). }
  TInterlocked.Decrement(FMetaBusy);
end;

procedure TOdbcDatabase.Open(const AURI: string);
var
  LRC: Integer;
  LMsg: string;
  LParams: TOdbcConnectionParams;
  LHandle: HOdbcDB;
  LMeta: HOdbcDB;
begin
  Close;

  { native open 은 락 밖에서 수행하고(블로킹 가능), 성공한 핸들만 락 안에서 게시한다. }
  LHandle := nil;
  LRC := LumiOdbc_Open(PWideChar(AURI), LHandle);
  if LRC <> LumiOdbc_OK then
  begin
    LMsg := '';
    if LHandle <> nil then
    begin
      LMsg := LumiOdbc_GetErrorMessage(LHandle);
      LumiOdbc_Close(LHandle);
    end;

    { 주의: 주소에는 비밀번호가 들어 있다 — 가려서 넣는다. 드라이버가 준 글도 주소의 조각을 담을 수 있어 거른다. }
    if LMsg = '' then
      LMsg := 'Failed to connect via ODBC: ' + RedactConnectionString(AURI)
    else
      LMsg := RedactConnectionError(LMsg, AURI);

    raise EOdbcError.Create(LRC, LMsg);
  end;

  { 표시용 URI 저장 (password 제거) }
  if ParseOdbcURI(AURI, LParams) then
    FConnectionURI := BuildOdbcURI(LParams.Scheme, LParams.Host, LParams.Port, LParams.User, LParams.Database)
  else
    FConnectionURI := RedactConnectionString(AURI);

  { Meta handle for metadata queries — failure is non-fatal }
  { 주의: 메타 연결은 URI 에 meta=1 일 때만 연다(DbUriWantsMeta) — 기본은 연결 하나다.
    없으면 메타데이터 조회가 주 연결로 간다(GetMetaHandle 폴백). }
  LMeta := nil;
  if DbUriWantsMeta(AURI) then
  begin
    if LumiOdbc_Open(PWideChar(AURI), LMeta) <> LumiOdbc_OK then
    begin
      if LMeta <> nil then
      begin
        LumiOdbc_Close(LMeta);
        LMeta := nil;
      end;

      ODS('[ODBC] Meta open failed: ' + FConnectionURI);
    end;
  end;

  { 핸들 게시 — 락 안에서 FHandle/FMetaHandle 에 대입(read/write 직렬화). }
  FHandleLock.Enter;
  try
    FHandle := LHandle;
    FMetaHandle := LMeta;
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

  { 최소 지원 버전 검증 — ODBC 드라이버는 다양하지만 가장 흔한 MSSQL 기준 검사.
    드라이버 종류 식별 불가 시 mssql 정책으로 가정. 30일 throttle.
    버전 검사는 비치명적이므로 예외 발생 시 로깅만 하고 연결은 유지한다
    (이미 열린 primary/메타 핸들 누수 방지 — Open 실패로 오인되지 않게 함). }
  try
    var LRaw := string(LumiOdbc_ServerVersion(FHandle));
    if (Pos('SQL Server', LRaw) > 0) or (Pos('Microsoft', LRaw) > 0) then
    begin
      TDialectVersionPolicy.NotifyIfBelowMin('mssql', LRaw);
    end;
  except
    on E: Exception do
    begin
      ODS('[ODBC] ServerVersion check failed: %s', [E.Message]);
    end;
  end;
end;

procedure TOdbcDatabase.Close;
var
  LHandle: HOdbcDB;
  LMeta: HOdbcDB;
begin
  { 활성 페이징 커서를 네이티브 핸들이 유효한 동안 먼저 finalize.
    소유 Connection 의 FCursorStmt 가 Close 이후까지 생존해 stale-handle
    finalize(use-after-free)로 이어지는 것을 차단한다. }
  NotifyCursorClosers;

  { 연결 종료 — 캐시는 다음 연결과 무관하므로 전체 무효화. }
  InvalidateSchemaCache;

  { FClosing 을 세워 이후 AcquireMetaHandle 이 신규 사용을 거부(nil)하게 한다.
    이미 Acquire 를 통과해 진행 중인 사용은 아래 드레인 대기로 완료를 기다린다. }
  FHandleLock.Enter;
  try
    FClosing := True;
  finally
    FHandleLock.Leave;
  end;

  { AcquireMetaHandle~ReleaseMetaHandle 구간(진행 중인 메타 조회)이 끝나길
    대기한다 — I-3 완화: 완전한 차단(native pin)은 아니고, 이 유닛 내부에서
    Acquire/Release 쌍을 지키는 호출부에 한해 native close 와의 use-after-free
    창을 좁힌다. 상한(ODBC_CLOSE_DRAIN_TIMEOUT_MS) 초과 시에는 대기를
    포기하고 강제로 native close 를 진행한다. }
  var LWaitStartTick := TThread.GetTickCount;
  while (TInterlocked.CompareExchange(FMetaBusy, 0, 0) <> 0) and
        (TThread.GetTickCount - LWaitStartTick < ODBC_CLOSE_DRAIN_TIMEOUT_MS) do
  begin
    Sleep(5);
  end;

  { 핸들을 락 안에서 로컬로 떼어내고 즉시 nil 게시 + native close 도 락 안에서
    수행해 진행 중인 GetMetaHandle 스냅샷/Interrupt 와 직렬화한다.
    (다른 스레드가 떼어진 핸들을 fetch/cancel 에 사용하는 use-after-free 차단.) }
  FHandleLock.Enter;
  try
    LMeta := FMetaHandle;
    FMetaHandle := nil;
    if LMeta <> nil then
      LumiOdbc_Close(LMeta);

    LHandle := FHandle;
    FHandle := nil;
    if LHandle <> nil then
    begin
      LumiOdbc_Close(LHandle);
      FConnectionURI := '';
    end;

    { 다음 Open 에서 AcquireMetaHandle 이 다시 정상 동작하도록 리셋. }
    FClosing := False;
  finally
    FHandleLock.Leave;
  end;
end;

procedure TOdbcDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EOdbcError.Create(LumiOdbc_MISUSE, 'Database not connected');

  LRC := LumiOdbc_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiOdbc_OK then
    raise EOdbcError.Create(LRC, LumiOdbc_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

function TOdbcDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiOdbc_GetErrorMessage(FHandle);
end;

function TOdbcDatabase.GetTables: TArray<TNavTableInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoadTables(
    function(var AResult: TArray<TNavTableInfo>): Boolean
    begin
      Result := False;
      AResult := nil;

      { AcquireMetaHandle~ReleaseMetaHandle 로 사용 구간을 표시해, Close 가
        native close 하기 전에 이 구간이 끝나길 기다리게 한다(I-3 완화). }
      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (배열 아닌 응답에
            'as TJsonArray' 하드캐스트 시 캐스트 예외로 파싱 객체 누수 — 형제 엔진과 동일 패턴) }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiOdbc_GetTables));
          if not (LBase is TJsonArray) then
          begin
            LBase.Free;
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          try
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
              AResult[I].TableType := LObj.S['type'];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LArr.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetTables: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TOdbcDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavColumnInfo>>(FCache.Columns,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavColumnInfo>): Boolean
    begin
      Result := False;
      AResult := nil;

      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiOdbc_GetColumns, ATable));
          if not (LBase is TJsonArray) then
          begin
            LBase.Free;
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          try
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
              AResult[I].ColType := LObj.S['type'];
              AResult[I].NotNull := LObj.B['notnull'];
              AResult[I].PK := LObj.I['pk'];
              AResult[I].HasDefault := not LObj.IsNull('dflt_value');
              if AResult[I].HasDefault then
                AResult[I].DefaultValue := LObj.S['dflt_value'];
              AResult[I].AutoIncrement := LObj.B['auto_increment'];
              AResult[I].Generated := LObj.I['generated'];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LArr.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetColumns: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TOdbcDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavIndexInfo>>(FCache.Indexes,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavIndexInfo>): Boolean
    begin
      Result := False;
      AResult := nil;

      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiOdbc_GetIndexes, ATable));
          if not (LBase is TJsonArray) then
          begin
            LBase.Free;
            Exit;
          end;
          var LArr := TJsonArray(LBase);
          try
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
              AResult[I].IsUnique := LObj.B['unique'];

              { A[] 게터는 키 부재 시 빈 배열을 생성하므로 nil 이 될 수 없다.
                컬럼이 없으면 Count=0 으로 루프가 돌지 않아 빈 배열 처리와 동일. }
              var LCols := LObj.A['columns'];
              SetLength(AResult[I].Columns, LCols.Count);
              for var J := 0 to LCols.Count - 1 do
                AResult[I].Columns[J] := LCols.S[J];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LArr.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetIndexes: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TOdbcDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavForeignKeyInfo>>(FCache.ForeignKeys,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavForeignKeyInfo>): Boolean
    begin
      Result := False;
      AResult := nil;

      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiOdbc_GetForeignKeys, ATable));
          if not (LBase is TJsonArray) then
          begin
            LBase.Free;
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          try
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].FromColumn := LObj.S['from'];
              AResult[I].ToTable := LObj.S['table'];
              AResult[I].ToColumn := LObj.S['to'];
              AResult[I].OnUpdate := LObj.S['on_update'];
              AResult[I].OnDelete := LObj.S['on_delete'];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LArr.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetForeignKeys: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TOdbcDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavTriggerInfo>>(FCache.Triggers,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavTriggerInfo>): Boolean
    begin
      Result := False;
      AResult := nil;

      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiOdbc_GetTriggers, ATable));
          if not (LBase is TJsonArray) then
          begin
            LBase.Free;
            Exit;
          end;
          var LArr := TJsonArray(LBase);
          try
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LArr.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetTriggers: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TOdbcDatabase.GetTableSQL(const ATable: string): string;
begin
  Result := '';
  if FHandle = nil then
  begin
    Exit;
  end;

  { 형제 메타데이터 메서드와 동일하게 DLL 호출/파싱 예외를 삼키고 로깅 —
    구버전/미빌드 DLL 의 delayed import 예외가 호출자(Provider)로 전파되지 않게 한다. }
  var LMetaHandle := AcquireMetaHandle;
  if LMetaHandle = nil then
  begin
    Exit;
  end;

  try
    try
      Result := CallMetaAPI(LMetaHandle, @LumiOdbc_GetTableSQL, ATable);
    except
      on E: Exception do
      begin
        ODS('[ODBC] GetTableSQL: %s', [E.Message]);
        Result := '';
      end;
    end;
  finally
    ReleaseMetaHandle;
  end;
end;

function TOdbcDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
begin
  Result := Default(TNavTableDetail);
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TNavTableDetail>(FCache.TableInfo,
    FCache.KeyOf(ATable),
    function(var AResult: TNavTableDetail): Boolean
    begin
      Result := False;
      AResult := Default(TNavTableDetail);

      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          var LJSON := CallMetaAPI(LMetaHandle, @LumiOdbc_GetTableInfo, ATable, META_BUF_LARGE);
          if LJSON = '' then
            Exit;

          { 무캐스트 base 로 받아 타입 검사 후 사용 — 객체 아닌 응답(배열/원시값)에
            'as TJsonObject' 하드캐스트 시 캐스트 예외로 파싱 객체가 누수된다.
            형제 메서드(GetTables 등)의 'is TJsonArray' 검사 패턴과 통일. }
          var LBase := TJsonBaseObject.Parse(LJSON);
          if not (LBase is TJsonObject) then
          begin
            LBase.Free;
            Exit;
          end;

          var LRoot := TJsonObject(LBase);
          try
            AResult.Name := LRoot.S['name'];
            AResult.WithoutRowId := False;
            AResult.IsStrict := False;

            { Columns — A[] 게터는 키 부재 시 빈 배열을 생성하므로 nil 이 될 수 없다.
              컬럼이 없으면 Count=0 으로 루프가 돌지 않는다. }
            var LCols := LRoot.A['columns'];
            SetLength(AResult.Columns, LCols.Count);
            for var I := 0 to LCols.Count - 1 do
            begin
              var LObj := LCols.O[I];
              var LCol: TNavColumnDetail;
              LCol := Default(TNavColumnDetail);
              LCol.Cid := LObj.I['cid'];
              LCol.Name := LObj.S['name'];
              LCol.ColType := LObj.S['type'];
              LCol.PK := LObj.I['pk'];
              LCol.NotNull := LObj.B['notnull'];
              LCol.IsUnique := LObj.B['unique'];
              LCol.HasDefault := not LObj.IsNull('dflt_value');
              if LCol.HasDefault then
                LCol.DefaultValue := LObj.S['dflt_value'];
              LCol.FKTable := LObj.S['fk_table'];
              LCol.FKColumn := LObj.S['fk_column'];
              LCol.FKOnUpdate := LObj.S['fk_on_update'];
              LCol.FKOnDelete := LObj.S['fk_on_delete'];
              LCol.CheckExpr := LObj.S['check'];
              LCol.Collation := LObj.S['collate'];
              LCol.Generated := LObj.I['generated'];
              AResult.Columns[I] := LCol;
            end;

            { Table-level checks }
            var LChecks := LRoot.A['checks'];
            if (LChecks <> nil) and (LChecks.Count > 0) then
            begin
              SetLength(AResult.TableChecks, LChecks.Count);
              for var I := 0 to LChecks.Count - 1 do
                AResult.TableChecks[I] := LChecks.S[I];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LRoot.Free;
          end;
        except
          on E: Exception do
            ODS('[ODBC] GetTableInfo: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

procedure TOdbcDatabase.ApplyCommandTimeout;
begin
  { 주의: 핸들은 이 객체를 쓰는 스레드만 바꾼다(Interrupt 는 읽기만) — 여기서는 락 없이 읽는다. }
  var LHandle := FHandle;
  if LHandle = nil then
    Exit;

  if LumiOdbc_SetCommandTimeout(LHandle, FCommandTimeoutMs) <> LumiOdbc_OK then
    raise EOdbcError.Create(LumiOdbc_ERROR, 'The command timeout could not be set: ' + string(LumiOdbc_GetErrorMessage(LHandle)));

  var LMeta := FMetaHandle;
  if (LMeta <> nil) and (LMeta <> LHandle) then
    LumiOdbc_SetCommandTimeout(LMeta, FCommandTimeoutMs);
end;

procedure TOdbcDatabase.SetCommandTimeout(ATimeoutMs: Integer);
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

function TOdbcDatabase.Broken: Boolean;
begin
  var LHandle := FHandle;
  Result := (LHandle <> nil) and (LumiOdbc_IsBroken(LHandle) <> 0);
end;

procedure TOdbcDatabase.Interrupt;
var
  LHandle: HOdbcDB;
begin
  { Cancel 의 핸들 접근도 같은 락으로 보호 — Close 가 핸들을 떼어내고 native
    close 하는 사이에 이미 해제된 FHandle 을 cancel 하는 레이스를 차단한다.
    native LumiOdbc_Cancel 호출까지 락 안에서 수행해 Close 와 직렬화한다. }
  FHandleLock.Enter;
  try
    LHandle := FHandle;
    if LHandle <> nil then
      LumiOdbc_Cancel(LHandle);
  finally
    FHandleLock.Leave;
  end;
end;

{$ENDREGION}

end.
