/// <summary>
///   High-level MySQL/MariaDB wrapper. DLL 호출을 Delphi 타입으로 래핑합니다.
/// </summary>
unit Data.Sql.MySQL.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.Json,
  Data.Sql.SchemaCache,
  Data.Sql.MySQL.Api,
  Data.Sql.MySQL.Types;
{$ENDREGION}

type
  /// <summary>
  ///   MySQL 호환 서버 종류 — Open 시 SELECT VERSION() 으로 자동 감지.
  /// </summary>
  TMySQLServerKind = (skUnknown, skMySQL, skMariaDB, skPercona, skTiDB);

  /// <summary>
  ///   활성 페이징 커서를 finalize 하는 콜백(소유 Connection.CloseCursor).
  ///   method pointer 라 참조 카운트에 영향을 주지 않고, 등록/해제 시 비교 가능.
  /// </summary>
  TCursorCloseNotify = procedure of object;

  /// <summary>
  ///   High-level MySQL database wrapper
  /// </summary>
  TMySQLDatabase = class
  private
    { 스키마 메타데이터 캐시 — DLL 호출 + JSON 파싱 중복 제거.
      DDL 실행/Close 시 InvalidateSchemaCache 로 전체 무효화된다.
      세대 카운터/락/딕셔너리 스캐폴딩은 TSchemaCache 로 추출됨. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HMySQLDB;
    { 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 다시 열어도 유지된다. }
    FCommandTimeoutMs: Integer;

    { 핸들 필드(FHandle/FMetaHandle)의 read/write/native-close 직렬화 전용 락.
      ODBC(Data.Sql.Odbc.Database)의 검증된 패턴 — 임계영역은 핸들 접근/native close 로만
      최소화하고, 긴 메타 조회 본문은 AcquireMetaHandle 스냅샷으로 락 밖에서
      수행한다(사용 구간은 FMetaBusy 카운터로 별도 표시 — 아래 주석 참조). }
    FHandleLock: TCriticalSection;
    FMetaHandle: HMySQLDB;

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
      finalize(use-after-free)로 이어지는 것을 차단한다. Provider.Close/재연결 Open 이
      Connection.CloseCursor 를 우회해도 여기서 일괄 정리된다. }
    FCursorClosers: TList<TCursorCloseNotify>;
    FServerKind: TMySQLServerKind;
    FCipherName: string;          { 연결의 TLS 암호 이름. 비면 암호화되지 않은 연결 }
    FServerVersion: string;       { 'X.Y.Z' (MariaDB 의 '5.5.5-' prefix 제거) }
    FServerVersionMajor: Integer;
    FServerVersionMinor: Integer;
    FServerVersionPatch: Integer;

    procedure ApplyCommandTimeout;
    function  GetConnected: Boolean;
    function  GetMetaHandle: HMySQLDB;
    /// <summary>
    ///   메타데이터 조회(CallMetaAPI 등)를 위해 워커 핸들을 '사용 중'으로 표시하고
    ///   반환합니다. Close 진행 중이거나 연결이 없으면 nil 을 반환합니다.
    ///   반환값이 nil 이 아니면 사용이 끝난 뒤 반드시 ReleaseMetaHandle 을
    ///   호출해야 합니다(try..finally 권장) — 그래야 Close 가 이 핸들을
    ///   native close 하기 전에 대기합니다.
    /// </summary>
    function  AcquireMetaHandle: HMySQLDB;
    /// <summary>
    ///   AcquireMetaHandle 로 nil 이 아닌 핸들을 받은 경우, 사용이 끝났음을
    ///   표시합니다. Acquire 가 nil 을 반환했을 때는 호출하지 않습니다.
    /// </summary>
    procedure ReleaseMetaHandle;
    procedure DetectServerKind;
    function GetEncrypted: Boolean;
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
    /// <summary>세션을 접속 직후로 되돌립니다: 설정, 임시 표, 사용자 변수, 잠금, 준비된 문장. 문자 집합은 다시 정합니다.</summary>
    /// <param name="ADatabaseChanged">USE 로 데이터베이스를 바꿨는지. True 면 접속한 데이터베이스로 돌아갑니다.</param>
    /// <exception cref="EMySQLError">되돌리지 못했으면. 그 연결은 다시 쓰지 말아야 합니다.</exception>
    procedure ResetSession(ADatabaseChanged: Boolean);
    /// <summary>
    ///   특정 테이블의 스키마 메타데이터 캐시만 무효화합니다.
    ///   테이블 목록 캐시도 함께 무효화 (테이블 추가/삭제 가능성).
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   MySQL 서버에 URI로 연결합니다.
    /// </summary>
    /// <param name="AURI">
    ///   mysql://user:password@host:port/database?sslmode=require 형식 URI.
    ///   TLS 는 <c>sslmode</c> 로 정한다: <c>disable</c>(평문), <c>prefer</c>(서버가 하면 TLS, 인증서 확인 없음),
    ///   <c>require</c>(TLS 필수, 인증서 확인 없음), <c>verify-full</c>(TLS 필수, 인증서와 호스트 이름 확인,
    ///   <c>sslca=PEM 파일</c> 로 CA 지정). <c>require</c>·<c>verify-full</c> 은 서버가 TLS 를 못 하면 로그인을
    ///   보내기 전에 실패한다. 옛 표기 <c>sslverify=0</c> 은 require, <c>ssl=1</c>·<c>sslca</c> 는 verify-full 이다.
    ///   아무것도 적지 않으면 서버가 TLS 를 할 때는 verify-full, 못 할 때는 평문으로 붙는다.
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
    ///   FHandle(primary) 접근과 LumiMysql_Kill 호출은 핸들 락(FHandleLock)으로
    ///   보호되어 Close 와 직렬화됩니다 — 해제된 핸들 kill 로 인한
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

    /// <summary>
    ///   연결의 TLS 암호 이름(예: <c>TLS_AES_256_GCM_SHA384</c>). 암호화되지 않은 연결이거나 열려 있지 않으면 빈 문자열.
    /// </summary>
    property CipherName: string read FCipherName;
    /// <summary>주 연결 핸들이 nil이 아니면 True를 반환합니다.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>
    ///   연결이 TLS 로 암호화되어 있으면 True. 주소에 <c>sslmode</c> 를 적지 않았거나 <c>prefer</c> 로 적었는데 서버가
    ///   TLS 를 못 하면 False 인 채로 열리고, 그 서버(호스트:포트)에 대해 프로세스에서 한 번 경고를 로그에 남깁니다.
    /// </summary>
    property Encrypted: Boolean read GetEncrypted;
    /// <summary>연결에 사용한 URI를 표시용으로 저장합니다. 파싱에 성공하면 비밀번호와 쿼리 옵션을 뺍니다.</summary>
    /// <remarks>주의: 파싱에 실패하면 비밀번호가 포함될 수 있는 원본 URI를 반환합니다.</remarks>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>SQL 실행에 쓰는 주 연결의 네이티브 핸들을 반환합니다. 연결이 없으면 nil입니다.</summary>
    property Handle: HMySQLDB read FHandle;
    /// <summary>메타데이터 조회 전용 핸들을 반환합니다. 전용 핸들이 없으면 주 연결 핸들을 반환합니다.</summary>
    /// <remarks>주의: 핸들을 읽은 뒤 다른 스레드에서 Close를 호출하면 사용 중인 핸들이 해제될 수 있습니다.</remarks>
    property MetaHandle: HMySQLDB read GetMetaHandle;
    /// <summary>구 이름 — <see cref="MetaHandle"/> 를 쓰십시오(당분간 유지).</summary>
    /// <remarks>
    ///   주의: 두 번째 연결은 <b>메타데이터 조회 전용</b>인데 이름이 worker 라, 실제로 일을
    ///   하는 primary 와 주객이 뒤바뀌어 읽혔다. 바깥 코드가 깨지지 않도록 구 이름을
    ///   당분간 남겨 둔다.
    /// </remarks>
    property WorkerHandle: HMySQLDB read GetMetaHandle;
    /// <summary>
    ///   MySQL 호환 서버 종류 — Open 후 자동 감지.
    /// </summary>
    property ServerKind: TMySQLServerKind read FServerKind;
    /// <summary>
    ///   X.Y.Z 형식 버전 문자열 (MariaDB '5.5.5-' prefix 제거 후).
    /// </summary>
    property ServerVersion: string read FServerVersion;
    /// <summary>서버 버전 X.Y.Z의 첫 번째 숫자입니다. 해당 값을 읽지 못하면 0입니다.</summary>
    property ServerVersionMajor: Integer read FServerVersionMajor;
    /// <summary>서버 버전 X.Y.Z의 두 번째 숫자입니다. 해당 값을 읽지 못하면 0입니다.</summary>
    property ServerVersionMinor: Integer read FServerVersionMinor;
    /// <summary>서버 버전 X.Y.Z의 세 번째 숫자입니다. 해당 값을 읽지 못하면 0입니다.</summary>
    property ServerVersionPatch: Integer read FServerVersionPatch;

    /// <summary>
    ///   지정 X.Y.Z 이상이면 True. 0=현재 버전과 비교.
    /// </summary>
    function VersionAtLeast(AMajor, AMinor, APatch: Integer): Boolean;
    /// <summary>
    ///   MariaDB 인지 (skMariaDB).
    /// </summary>
    function IsMariaDB: Boolean; inline;
    /// <summary>
    ///   SEQUENCE 객체 지원 (MariaDB 10.3+).
    /// </summary>
    function SupportsSequence: Boolean;
    /// <summary>
    ///   System-versioned tables (MariaDB 10.3+).
    /// </summary>
    function SupportsSystemVersioning: Boolean;
    /// <summary>
    ///   INVISIBLE 컬럼 (MySQL 8.0.23+, MariaDB 10.3+).
    /// </summary>
    function SupportsInvisibleColumns: Boolean;
    /// <summary>
    ///   CHECK 제약 강제 (MySQL 8.0.16+, MariaDB 10.2+).
    /// </summary>
    function EnforcesCheckConstraints: Boolean;
    /// <summary>
    ///   JSON_TABLE (MySQL 8.0+, MariaDB 10.6+).
    /// </summary>
    function SupportsJsonTable: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion,
  Data.Sql.Redact,
  System.Log,
  System.Utils;
{$ENDREGION}

const
  { Close 가 진행 중인 AcquireMetaHandle~ReleaseMetaHandle 구간의 종료를
    기다리는 상한(ms). 정상적인 메타 조회는 이보다 훨씬 짧게 끝난다 — 상한을
    둔 이유는 비정상적으로 오래 걸리는(또는 응답 없는) 조회 하나 때문에
    Close/애플리케이션 종료가 무기한 멎는 것을 막기 위함이다. 상한 초과 시에도
    native close 는 강제 진행되므로, 그 경우 in-flight 호출측은 stale-handle
    오류를 받을 수 있다(완화이지 완전한 차단이 아님, ODBC 와 동일 정책). }
  MYSQL_CLOSE_DRAIN_TIMEOUT_MS = 5000;

  { 접속 직후 Open 이 스스로 보내는 문장(서버 종류 확인)의 답을 기다리는 시간(ms) — 드라이버의 접속 제한과 같다. }
  ConnectStatementTimeoutMs = 10000;

{$REGION 'TMySQLDatabase'}
var
  { 평문으로 내려간 연결을 이미 경고한 서버('호스트:포트', 소문자). 서버마다 프로세스에서 한 번만 알린다 —
    연결 풀이 같은 서버에 여는 연결마다 되풀이하지 않는다. }
  GUnencryptedWarned: TStringList;
  GUnencryptedLock: TCriticalSection;

{ 암호화를 끄라고 하지 않았는데(sslmode 없음, prefer) 서버가 TLS 를 못 해 평문으로 열린 연결을 경고로 남긴다.
  주의: 호스트와 포트만 적는다 — 계정 이름·비밀번호·주소의 나머지는 넣지 않는다. }
procedure WarnUnencrypted(const AHost: string; APort: Integer);
begin
  var LServer := Format('%s:%d', [AHost, APort]);

  { 유닛 초기화가 돌지 않은 채 불리면(적재 패키지) 거르지 못할 뿐, 경고는 남긴다 }
  if GUnencryptedLock <> nil then
  begin
    GUnencryptedLock.Enter;
    try
      if GUnencryptedWarned.IndexOf(LServer.ToLower) >= 0 then
        Exit;
      GUnencryptedWarned.Add(LServer.ToLower);
    finally
      GUnencryptedLock.Leave;
    end;
  end;

  TLog.Instance.Warn(Format(
    'MySQL %s: the connection is not encrypted - the server does not offer TLS and the address does not require it. ' +
    'Put sslmode=require in the address to refuse a server without TLS, or sslmode=disable to accept it and ' +
    'silence this warning. From version 0.5.0 an address without sslmode will require TLS.', [LServer]), 'DB');
end;

constructor TMySQLDatabase.Create;
begin
  inherited;

  FHandle := nil;
  FMetaHandle := nil;
  FMetaBusy := 0;
  FClosing := False;
  FHandleLock := TCriticalSection.Create;
  FCache := TSchemaCache.Create(skcExact);
  FCursorClosers := TList<TCursorCloseNotify>.Create;
end;

destructor TMySQLDatabase.Destroy;
begin
  Close;
  FCursorClosers.Free;
  FCache.Free;
  FreeAndNil(FHandleLock);

  inherited;
end;

procedure TMySQLDatabase.RegisterCursorCloser(const ANotify: TCursorCloseNotify);
begin
  FHandleLock.Enter;
  try
    if FCursorClosers.IndexOf(ANotify) < 0 then
      FCursorClosers.Add(ANotify);
  finally
    FHandleLock.Leave;
  end;
end;

procedure TMySQLDatabase.UnregisterCursorCloser(const ANotify: TCursorCloseNotify);
begin
  FHandleLock.Enter;
  try
    FCursorClosers.Remove(ANotify);
  finally
    FHandleLock.Leave;
  end;
end;

procedure TMySQLDatabase.NotifyCursorClosers;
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
          ODS('[MySQL] CursorCloser 실패: %s', [E.Message]);
        end;
      end;
    end;
  end;
end;

procedure TMySQLDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;

procedure TMySQLDatabase.InvalidateTableSchemaCache(const ATable: string);
begin
  FCache.InvalidateTable(ATable);
end;

function TMySQLDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TMySQLDatabase.GetMetaHandle: HMySQLDB;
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

function TMySQLDatabase.AcquireMetaHandle: HMySQLDB;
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

procedure TMySQLDatabase.ReleaseMetaHandle;
begin
  { 락 없이 원자적으로 감소 — Close 는 이 카운터를 폴링으로 관찰하므로
    여기서 FHandleLock 을 다시 잡을 필요가 없다(잡으면 Close 대기 루프와
    불필요하게 경합한다). }
  TInterlocked.Decrement(FMetaBusy);
end;

procedure TMySQLDatabase.Open(const AURI: string);
var
  LRC: Integer;
  LMsg: string;
  LParams: TMySQLConnectionParams;
  LHandle: HMySQLDB;
  LMeta: HMySQLDB;
begin
  Close;

  { 핸들은 로컬에 먼저 받아두고, 게시(FHandle/FMetaHandle 대입)는 락 안에서 한다. }
  LHandle := nil;
  LMeta := nil;

  LRC := LumiMysql_Open(PWideChar(AURI), LHandle);
  if LRC <> LumiMysql_OK then
  begin
    LMsg := '';
    if LHandle <> nil then
    begin
      LMsg := LumiMysql_GetErrorMessage(LHandle);
      LumiMysql_Close(LHandle);
      LHandle := nil;
    end;

    { 주의: 주소에는 비밀번호가 들어 있다 — 가려서 넣는다. 드라이버가 준 글도 주소의 조각을 담을 수 있어 거른다. }
    if LMsg = '' then
      LMsg := 'Failed to connect to MySQL: ' + RedactConnectionString(AURI)
    else
      LMsg := RedactConnectionError(LMsg, AURI);

    raise EMySQLError.Create(LRC, LMsg);
  end;

  { 표시용 URI 저장 (password 제거) }
  var LParsed := ParseMySQLURI(AURI, LParams);
  if LParsed then
    FConnectionURI := BuildMySQLURI(LParams.Host, LParams.Port, LParams.User, LParams.Database)
  else
    FConnectionURI := RedactConnectionString(AURI);

  { 암호화 여부. 끄라고 하지 않았는데 평문으로 열렸으면 알린다(0.5.0 부터는 기본이 TLS 필수다). }
  FCipherName := LumiMysql_SslCipher(LHandle);
  if (FCipherName = '') and LParsed and
    (LumiMysql_TlsMode(LHandle) in [LumiMysql_TLS_LEGACY, LumiMysql_TLS_PREFER]) then
    WarnUnencrypted(LParams.Host, LParams.Port);

  { Meta handle for metadata queries — failure is non-fatal but observable.
    실패 원인(권한/maxconn 등) 추적을 위해 핸들을 닫기 '전에' 에러 메시지를 수집한다. }
  { 주의: 메타 연결은 URI 에 meta=1 일 때만 연다(DbUriWantsMeta) — 기본은 연결 하나다.
    없으면 메타데이터 조회가 주 연결로 간다(GetMetaHandle 폴백). }
  var LMetaRC := LumiMysql_OK;
  if DbUriWantsMeta(AURI) then
  begin
    LMetaRC := LumiMysql_Open(PWideChar(AURI), LMeta);
  end;

  if LMetaRC <> LumiMysql_OK then
  begin
    var LMetaMsg := '';
    if LMeta <> nil then
    begin
      LMetaMsg := LumiMysql_GetErrorMessage(LMeta);
      LumiMysql_Close(LMeta);
      LMeta := nil;
    end;

    ODS('[MySQL] worker connection open failed (rc=%d): %s — metadata queries will share primary handle',
      [LMetaRC, RedactConnectionError(LMetaMsg, AURI)]);
  end;

  { 핸들 게시 — 락 안에서 FHandle/FMetaHandle 대입 (GetMetaHandle/Close 와 직렬화). }
  FHandleLock.Enter;
  try
    FHandle := LHandle;
    FMetaHandle := LMeta;
  finally
    FHandleLock.Leave;
  end;

  { 서버 종류 / 버전 자동 감지 — SELECT VERSION() 한번.
    주의: 이 문장도 접속 제한 시간(10초) 안에서 보낸다 — 접속 제한은 로그인까지만 듣는다. 제한이 없으면 로그인만 받고
    멈춘 서버에서 Open 이 영영 돌아오지 않는다. 답이 없었으면 연결을 닫고 알린다. }
  LumiMysql_SetCommandTimeout(FHandle, ConnectStatementTimeoutMs);
  DetectServerKind;
  if Broken then
  begin
    var LSilent := string(LumiMysql_GetErrorMessage(FHandle));
    Close;
    raise EMySQLError.Create(LumiMysql_ERROR, LSilent);
  end;

  { 앞서 정한 제한 시간을 건다(다시 여는 연결에도 유지된다, 0 이면 제한을 푼다). 걸지 못하면 연 것을 닫고 알린다. }
  try
    ApplyCommandTimeout;
  except
    Close;
    raise;
  end;

  { 최소 지원 버전 검증 — 미달 시 차단 안 함, 등록된 콜백으로 토스트 (30일 throttle). }
  if FServerKind <> skUnknown then
    TDialectVersionPolicy.NotifyIfBelowMin(System.StrUtils.IfThen(IsMariaDB, 'mariadb', 'mysql'),
    FServerVersion);
end;

procedure TMySQLDatabase.DetectServerKind;
var
  LStmt: HMySQLStmt;
  LVer: string;
  LParts: TArray<string>;
begin
  FServerKind := skUnknown;
  FServerVersion := '';
  FServerVersionMajor := 0;
  FServerVersionMinor := 0;
  FServerVersionPatch := 0;
  if FHandle = nil then
  begin
    Exit;
  end;

  if LumiMysql_Prepare(FHandle, 'SELECT VERSION()', LStmt) <> LumiMysql_OK then
  begin
    Exit;
  end;

  try
    if LumiMysql_Step(LStmt) = LumiMysql_ROW then
    begin
      LVer := string(LumiMysql_ColumnText(LStmt, 0));

      { 종류 판정 — version 문자열에 'mariadb' 포함 시 MariaDB. TiDB / Percona 도 이름 포함. }
      var LLow := LowerCase(LVer);
      if Pos('mariadb', LLow) > 0 then
        FServerKind := skMariaDB
      else
      if Pos('tidb', LLow) > 0 then
        FServerKind := skTiDB
      else
      if Pos('percona', LLow) > 0 then
        FServerKind := skPercona
      else
        FServerKind := skMySQL;

      { MariaDB 5.5.5-X.Y.Z prefix 제거 }
      if LLow.StartsWith('5.5.5-') then
        LVer := Copy(LVer, 7, MaxInt);

      FServerVersion := LVer;

      { X.Y.Z 첫 부분 파싱 — '-mariadb', '-log', '-debug' 등 suffix 무시 }
      var LBase := '';
      for var Ch in LVer do
      begin
        if CharInSet(Ch, ['0'..'9', '.']) then
          LBase := LBase + Ch
        else
          Break;
      end;

      LParts := LBase.Split(['.']);
      if Length(LParts) > 0 then
        FServerVersionMajor := StrToIntDef(LParts[0], 0);

      if Length(LParts) > 1 then
        FServerVersionMinor := StrToIntDef(LParts[1], 0);

      if Length(LParts) > 2 then
        FServerVersionPatch := StrToIntDef(LParts[2], 0);
    end;
  finally
    LumiMysql_Finalize(LStmt);
  end;
end;

function TMySQLDatabase.VersionAtLeast(AMajor, AMinor, APatch: Integer): Boolean;
begin
  if FServerVersionMajor <> AMajor then
    Exit(FServerVersionMajor > AMajor);

  if FServerVersionMinor <> AMinor then
    Exit(FServerVersionMinor > AMinor);

  Result := FServerVersionPatch >= APatch;
end;

function TMySQLDatabase.IsMariaDB: Boolean;
begin
  Result := FServerKind = skMariaDB;
end;

function TMySQLDatabase.SupportsSequence: Boolean;
begin
  { 정책 v2: MariaDB 최소 10.6 — SEQUENCE (10.3+) 자동 지원. MySQL 미지원. }
  Result := IsMariaDB;
end;

function TMySQLDatabase.SupportsSystemVersioning: Boolean;
begin
  { 정책 v2: MariaDB 최소 10.6 — system-versioned (10.3+) 자동 지원. }
  Result := IsMariaDB;
end;

function TMySQLDatabase.SupportsInvisibleColumns: Boolean;
begin
  { 정책 v2: MySQL 최소 8.0 — INVISIBLE 컬럼은 8.0.23+ 필요, 버전 검사 유지.
    MariaDB 최소 10.6 — 10.3+ 도입이라 자동 OK. }
  if IsMariaDB then
    Result := True
  else
    Result := VersionAtLeast(8, 0, 23);
end;

function TMySQLDatabase.EnforcesCheckConstraints: Boolean;
begin
  { 정책 v2: MySQL 최소 8.0 — CHECK 강제는 8.0.16+. MariaDB 10.6 → 10.2+ 자동 OK. }
  if IsMariaDB then
    Result := True
  else
    Result := VersionAtLeast(8, 0, 16);
end;

function TMySQLDatabase.SupportsJsonTable: Boolean;
begin
  { 정책 v2: MySQL 최소 8.0 = JSON_TABLE 자동 OK. MariaDB 최소 10.6 = 도입 버전. }
  Result := True;
end;

procedure TMySQLDatabase.Close;
var
  LHandle: HMySQLDB;
  LMeta: HMySQLDB;
begin
  { 활성 페이징 커서를 네이티브 핸들이 유효한 동안 먼저 finalize.
    소유 Connection 의 FCursorStmt 가 Close 이후까지 생존해 stale-handle
    finalize(use-after-free)로 이어지는 것을 차단한다. Provider.Close/재연결
    Open 이 Connection.CloseCursor 를 우회하는 경로를 덮는다. }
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
    대기한다 — 완전한 차단(native pin)은 아니고, 이 유닛 내부에서 Acquire/Release
    쌍을 지키는 호출부에 한해 native close 와의 use-after-free 창을 좁힌다.
    상한(MYSQL_CLOSE_DRAIN_TIMEOUT_MS) 초과 시에는 대기를 포기하고 강제로
    native close 를 진행한다. }
  var LWaitStartTick := TThread.GetTickCount;
  while (TInterlocked.CompareExchange(FMetaBusy, 0, 0) <> 0) and
        (TThread.GetTickCount - LWaitStartTick < MYSQL_CLOSE_DRAIN_TIMEOUT_MS) do
  begin
    Sleep(5);
  end;

  { 핸들을 락 안에서 로컬로 떼어내고 즉시 nil 게시 + native close 도 락 안에서.
    진행 중 Interrupt(LumiMysql_Kill) 와 직렬화되어 use-after-free 를 차단한다. }
  FHandleLock.Enter;
  try
    LMeta := FMetaHandle;
    FMetaHandle := nil;
    if LMeta <> nil then
    begin
      LumiMysql_Close(LMeta);
    end;

    LHandle := FHandle;
    FHandle := nil;
    if LHandle <> nil then
    begin
      LumiMysql_Close(LHandle);
    end;

    { 다음 Open 에서 AcquireMetaHandle 이 다시 정상 동작하도록 리셋. }
    FClosing := False;
  finally
    FHandleLock.Leave;
  end;

  if LHandle <> nil then
  begin
    FConnectionURI := '';
    FCipherName := '';
  end;
end;

function TMySQLDatabase.GetEncrypted: Boolean;
begin
  Result := FCipherName <> '';
end;

procedure TMySQLDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  { raw 핸들 직접 실행 경로 — Provider(OPTIMIZE/ANALYZE/ALTER 등)가 Connection 을
    우회하므로, 열린 스트리밍 커서가 있으면 여기서 먼저 finalize 해
    CR_COMMANDS_OUT_OF_SYNC 를 막는다. Connection 경유 경로는 베이스 Execute 가
    이미 CloseCursor 를 선행하므로 이 호출은 idempotent. }
  NotifyCursorClosers;

  if FHandle = nil then
    raise EMySQLError.Create(LumiMysql_MISUSE, 'Database not connected');

  LRC := LumiMysql_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiMysql_OK then
    raise EMySQLError.Create(LRC, LumiMysql_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

procedure TMySQLDatabase.ResetSession(ADatabaseChanged: Boolean);
begin
  if FHandle = nil then
    raise EMySQLError.Create(LumiMysql_MISUSE, 'Database not connected');

  var LRC := LumiMysql_ResetSession(FHandle, Ord(ADatabaseChanged));
  if LRC <> LumiMysql_OK then
    raise EMySQLError.Create(LRC, LumiMysql_GetErrorMessage(FHandle));

  InvalidateSchemaCache;
end;

function TMySQLDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiMysql_GetErrorMessage(FHandle);
end;

function TMySQLDatabase.GetTables: TArray<TNavTableInfo>;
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
        native close 하기 전에 이 구간이 끝나길 기다리게 한다. }
      var LMetaHandle := AcquireMetaHandle;
      if LMetaHandle = nil then
      begin
        Exit;
      end;

      try
        try
          { Parse 는 입력 첫 문자에 따라 배열/객체/원시값 인스턴스를 생성해 반환하므로,
            먼저 무캐스트 base 로 받아 try..finally 로 해제를 보장한 뒤 타입을 검사한다.
            (배열이 아닌 응답에 'as TJsonArray' 하드캐스트를 쓰면 캐스트 예외 시 누수) }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiMysql_GetTables));
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonArray) then
            begin
              Exit;
            end;

            var LArr := TJsonArray(LBase);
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
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetTables: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TMySQLDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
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
          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (누수 방지). }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiMysql_GetColumns, ATable));
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonArray) then
            begin
              Exit;
            end;

            var LArr := TJsonArray(LBase);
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
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetColumns: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TMySQLDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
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
          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (누수 방지). }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiMysql_GetIndexes, ATable));
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonArray) then
            begin
              Exit;
            end;

            var LArr := TJsonArray(LBase);
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
              AResult[I].IsUnique := LObj.B['unique'];

              { A['columns'] getter 는 키가 없으면 빈 배열을 생성·반환하므로 nil 검사는
                무의미하다. 키 존재 여부로 분기하려면 Contains 로 확인한다. }
              if not LObj.Contains('columns') then
              begin
                Continue;
              end;

              var LCols := LObj.A['columns'];
              SetLength(AResult[I].Columns, LCols.Count);
              for var J := 0 to LCols.Count - 1 do
                AResult[I].Columns[J] := LCols.S[J];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetIndexes: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TMySQLDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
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
          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (누수 방지). }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiMysql_GetForeignKeys, ATable));
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonArray) then
            begin
              Exit;
            end;

            var LArr := TJsonArray(LBase);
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
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetForeignKeys: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TMySQLDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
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
          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (누수 방지). }
          var LBase := TJsonBaseObject.Parse(CallMetaAPI(LMetaHandle, @LumiMysql_GetTriggers, ATable));
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonArray) then
            begin
              Exit;
            end;

            var LArr := TJsonArray(LBase);
            SetLength(AResult, LArr.Count);
            for var I := 0 to LArr.Count - 1 do
            begin
              var LObj := LArr.O[I];
              AResult[I].Name := LObj.S['name'];
            end;

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetTriggers: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

function TMySQLDatabase.GetTableSQL(const ATable: string): string;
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
      Result := CallMetaAPI(LMetaHandle, @LumiMysql_GetTableSQL, ATable);
    except
      on E: Exception do
      begin
        ODS('[MySQL] GetTableSQL: %s', [E.Message]);
        Result := '';
      end;
    end;
  finally
    ReleaseMetaHandle;
  end;
end;

function TMySQLDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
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
          var LJSON := CallMetaAPI(LMetaHandle, @LumiMysql_GetTableInfo, ATable, META_BUF_LARGE);
          if LJSON = '' then
          begin
            Exit;
          end;

          { 무캐스트 base 로 받아 try..finally 해제 보장 후 타입 검사 (누수 방지). }
          var LBase := TJsonBaseObject.Parse(LJSON);
          if LBase = nil then
          begin
            Exit;
          end;

          try
            if not (LBase is TJsonObject) then
            begin
              Exit;
            end;

            var LRoot := TJsonObject(LBase);
            AResult.Name := LRoot.S['name'];
            AResult.WithoutRowId := False; { MySQL은 ROWID 없음 }
            AResult.IsStrict := False;

            { Columns — A[] getter 는 키가 없으면 빈 배열을 반환하므로 nil 검사 불필요. }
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

            { Table-level checks — 빈 배열이면 Count=0 이라 그대로 통과. }
            var LChecks := LRoot.A['checks'];
            SetLength(AResult.TableChecks, LChecks.Count);
            for var I := 0 to LChecks.Count - 1 do
              AResult.TableChecks[I] := LChecks.S[I];

            { 정상 파싱 완료 — 캐시 적재 지시. }
            Result := True;
          finally
            LBase.Free;
          end;
        except
          on E: Exception do
            ODS('[MySQL] GetTableInfo: %s', [E.Message]);
        end;
      finally
        ReleaseMetaHandle;
      end;
    end);
end;

procedure TMySQLDatabase.ApplyCommandTimeout;
begin
  { 주의: 핸들은 이 객체를 쓰는 스레드만 바꾼다(Interrupt 는 읽기만) — 여기서는 락 없이 읽는다. }
  var LHandle := FHandle;
  if LHandle = nil then
    Exit;

  if LumiMysql_SetCommandTimeout(LHandle, FCommandTimeoutMs) <> LumiMysql_OK then
    raise EMySQLError.Create(LumiMysql_ERROR, 'The command timeout could not be set: ' + string(LumiMysql_GetErrorMessage(LHandle)));

  var LMeta := FMetaHandle;
  if (LMeta <> nil) and (LMeta <> LHandle) then
    LumiMysql_SetCommandTimeout(LMeta, FCommandTimeoutMs);
end;

procedure TMySQLDatabase.SetCommandTimeout(ATimeoutMs: Integer);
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

function TMySQLDatabase.Broken: Boolean;
begin
  var LHandle := FHandle;
  Result := (LHandle <> nil) and (LumiMysql_IsBroken(LHandle) <> 0);
end;

procedure TMySQLDatabase.Interrupt;
begin
  { 핸들 접근/native 호출을 Close 와 같은 락으로 직렬화 — Close 의 native close 와 경쟁 시
    이미 해제된 핸들에 LumiMysql_Kill 하는 use-after-free 를 차단한다. }
  FHandleLock.Enter;
  try
    if FHandle <> nil then
    begin
      LumiMysql_Kill(FHandle);
    end;
  finally
    FHandleLock.Leave;
  end;
end;

{$ENDREGION}

initialization
  GUnencryptedLock := TCriticalSection.Create;
  GUnencryptedWarned := TStringList.Create;

finalization
  FreeAndNil(GUnencryptedWarned);
  FreeAndNil(GUnencryptedLock);

end.
