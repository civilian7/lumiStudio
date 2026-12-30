/// <summary>
///   High-level MySQL/MariaDB wrapper. Wraps DLL calls in Delphi types.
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
  ///   Kind of MySQL-compatible server — detected automatically with SELECT VERSION() on Open.
  /// </summary>
  TMySQLServerKind = (skUnknown, skMySQL, skMariaDB, skPercona, skTiDB);

  /// <summary>
  ///   Callback that finalizes the active paging cursor (the owning Connection.CloseCursor).
  ///   It is a method pointer, so it does not affect reference counts and can be compared on
  ///   registration/removal.
  /// </summary>
  TCursorCloseNotify = procedure of object;

  /// <summary>
  ///   High-level MySQL database wrapper
  /// </summary>
  TMySQLDatabase = class
  private
    { Schema metadata cache — removes duplicate DLL calls + JSON parsing.
      Invalidated wholly by InvalidateSchemaCache on DDL execution/Close.
      The generation counter/lock/dictionary scaffolding has been extracted into TSchemaCache. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HMySQLDB;
    { Maximum time to wait for the answer of one command (ms, 0 = no limit). Kept across reopening. }
    FCommandTimeoutMs: Integer;

    { Lock dedicated to serializing read/write/native-close of the handle fields (FHandle/FMetaHandle).
      The verified pattern of ODBC (Data.Sql.Odbc.Database) — the critical section is kept to handle access/native
      close only, and the long metadata query body runs outside the lock with an AcquireMetaHandle snapshot (the
      usage period is marked separately with the FMetaBusy counter — see the comment below). }
    FHandleLock: TCriticalSection;
    FMetaHandle: HMySQLDB;

    { Number of uses in progress that took the handle with AcquireMetaHandle and have not yet called
      ReleaseMetaHandle. Close waits (with an upper limit) until this becomes 0 before native close, narrowing the
      use-after-free window where Close natively closes a handle a metadata query is using. Incremented and
      decremented without a lock with TInterlocked. }
    FMetaBusy: Integer;
    { Marks Close in progress. While True, AcquireMetaHandle refuses new uses with nil, so that the drain wait does
      not grow without end. Protected by FHandleLock. }
    FClosing: Boolean;

    { Cursor finalize callbacks registered by the owning Connections. Close/Destroy call them 'before' closing the
      native handle, preventing a cursor stmt from outliving the closed handle and leading to a stale-handle
      finalize (use-after-free). Even if Provider.Close/reconnecting Open bypasses Connection.CloseCursor, they
      are cleaned up here together. }
    FCursorClosers: TList<TCursorCloseNotify>;
    FServerKind: TMySQLServerKind;
    FCipherName: string;          { TLS cipher name of the connection. If empty, an unencrypted connection }
    FServerVersion: string;       { 'X.Y.Z' (MariaDB's '5.5.5-' prefix removed) }
    FServerVersionMajor: Integer;
    FServerVersionMinor: Integer;
    FServerVersionPatch: Integer;

    procedure ApplyCommandTimeout;
    function  GetConnected: Boolean;
    function  GetMetaHandle: HMySQLDB;
    /// <summary>
    ///   Marks the worker handle as 'in use' for metadata queries (CallMetaAPI etc.) and returns it. Returns nil
    ///   if Close is in progress or there is no connection.
    ///   If the return value is not nil, ReleaseMetaHandle must be called after use (try..finally recommended) —
    ///   that way Close waits before natively closing this handle.
    /// </summary>
    function  AcquireMetaHandle: HMySQLDB;
    /// <summary>
    ///   Marks the end of use when a non-nil handle was received with AcquireMetaHandle. Do not call it when
    ///   Acquire returned nil.
    /// </summary>
    procedure ReleaseMetaHandle;
    procedure DetectServerKind;
    function GetEncrypted: Boolean;
    procedure NotifyCursorClosers;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   The owning Connection registers its CloseCursor callback.
    ///   Registered callbacks are called on entering Close/Destroy while the native handle is valid.
    /// </summary>
    /// <param name="ANotify">
    ///   Cursor finalize callback (usually Connection.CloseCursor)
    /// </param>
    procedure RegisterCursorCloser(const ANotify: TCursorCloseNotify);
    /// <summary>
    ///   Removes a registered cursor finalize callback.
    ///   Must be called in the destructor to prevent a dangling callback when the Connection is destroyed before
    ///   the Database.
    /// </summary>
    /// <param name="ANotify">
    ///   Callback to remove
    /// </param>
    procedure UnregisterCursorCloser(const ANotify: TCursorCloseNotify);

    /// <summary>
    ///   Invalidates the whole schema metadata cache (all tables).
    ///   Called after DDL execution / at connection end / on explicit refresh.
    /// </summary>
    procedure InvalidateSchemaCache;
    /// <summary>Returns the session to the state right after connecting: settings, temporary tables, user variables,
/// locks, prepared statements. The character set is set again.</summary>
    /// <param name="ADatabaseChanged">Whether the database was changed with USE. If True, goes back to the database
    /// connected to.</param>
    /// <exception cref="EMySQLError">If it could not revert. That connection must not be used again.</exception>
    procedure ResetSession(ADatabaseChanged: Boolean);
    /// <summary>
    ///   Invalidates only the schema metadata cache of a particular table.
    ///   The table list cache is invalidated too (a table may have been added or deleted).
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   Connects to a MySQL server with a URI.
    /// </summary>
    /// <param name="AURI">
    ///   URI of the form mysql://user:password@host:port/database?sslmode=require.
    ///   TLS is set with <c>sslmode</c>: <c>disable</c> (plain text), <c>prefer</c> (TLS if the server does it, no
    ///   certificate check), <c>require</c> (TLS required, no certificate check), <c>verify-full</c> (TLS required,
    ///   certificate and host name check, CA given with <c>sslca=PEM file</c>). <c>require</c> and
    ///   <c>verify-full</c> fail before sending the login if the server cannot do TLS. The old notation
    ///   <c>sslverify=0</c> is require, and <c>ssl=1</c> and <c>sslca</c> are verify-full.
    ///   If nothing is written it is verify-full. For a server that cannot do TLS, <c>prefer</c> or
    ///   <c>disable</c> must be written to connect.
    /// </param>
    procedure Open(const AURI: string);

    /// <summary>
    ///   Closes the connection.
    /// </summary>
    procedure Close;

    /// <summary>
    ///   Executes SQL (DML/DDL without SELECT)
    /// </summary>
    /// <param name="ASQL">
    ///   SQL statement
    /// </param>
    procedure Execute(const ASQL: string);

    /// <summary>
    ///   Last error message
    /// </summary>
    function ErrorMessage: string;

    /// <summary>
    ///   Queries the list of tables/views
    /// </summary>
    function GetTables: TArray<TNavTableInfo>;

    /// <summary>
    ///   Queries the column list of a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;

    /// <summary>
    ///   Queries the index list of a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;

    /// <summary>
    ///   Queries the foreign key list of a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;

    /// <summary>
    ///   Queries the trigger list of a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;

    /// <summary>
    ///   Queries CREATE TABLE/VIEW SQL
    /// </summary>
    /// <param name="ATable">
    ///   Table/view name
    /// </param>
    function GetTableSQL(const ATable: string): string;

    /// <summary>
    ///   Queries the combined detail information of a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetTableInfo(const ATable: string): TNavTableDetail;

    /// <summary>
    ///   Interrupts the running query.
    /// </summary>
    /// <remarks>
    ///   Access to FHandle (primary) and the LumiMysql_Kill call are protected by the handle lock (FHandleLock)
    ///   and serialized with Close — use-after-free from killing a released handle is blocked. Metadata queries
    ///   (GetTables/GetColumns etc.) mark their usage period with the AcquireMetaHandle/ReleaseMetaHandle pair so
    ///   that Close waits (with an upper limit) for that period to end before native close — this is not a complete
    ///   block. For the detailed scope of guarantees see the comments of GetMetaHandle and AcquireMetaHandle.
    /// </remarks>
    procedure Interrupt;
    /// <summary>
    ///   Sets the maximum time to wait for the answer of one command (ms). 0 is no limit (default).
    ///   If the server does not answer for that time, the call ends with an exception and the connection is marked
    ///   broken (<see cref="Broken"/>).
    /// </summary>
    /// <param name="ATimeoutMs">
    ///   Time limit (ms). 0 or less is no limit
    /// </param>
    procedure SetCommandTimeout(ATimeoutMs: Integer);
    /// <summary>
    ///   Whether the connection was discarded for no answer. If True, it cannot be used except to close it (later
    ///   calls fail at once without going to the server).
    /// </summary>
    function Broken: Boolean;
    /// <summary>
    ///   Time limit (ms) set with <see cref="SetCommandTimeout"/>. 0 is no limit.
    /// </summary>
    property CommandTimeoutMs: Integer read FCommandTimeoutMs;

    /// <summary>
    ///   TLS cipher name of the connection (e.g. <c>TLS_AES_256_GCM_SHA384</c>). An empty string for an
    ///   unencrypted connection or if not open.
    /// </summary>
    property CipherName: string read FCipherName;
    /// <summary>Returns True if the primary connection handle is not nil.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>
    ///   True if the connection is encrypted with TLS. If the address says <c>sslmode=prefer</c> and the server
    ///   cannot do TLS, it opens with False, and a warning about that server (host:port) is left in the log once
    ///   per process.
    /// </summary>
    property Encrypted: Boolean read GetEncrypted;
    /// <summary>Stores the URI used for the connection for display. If parsing succeeds, removes the password and
/// query options.</summary>
    /// <remarks>Warning: if parsing fails, returns the original URI, which may contain the password.</remarks>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>Returns the native handle of the primary connection used for SQL execution. nil if there is no
/// connection.</summary>
    property Handle: HMySQLDB read FHandle;
    /// <summary>Returns the handle dedicated to metadata queries. If there is none, returns the primary connection
/// handle.</summary>
    /// <remarks>Warning: if another thread calls Close after the handle is read, a handle in use may be
    /// released.</remarks>
    property MetaHandle: HMySQLDB read GetMetaHandle;
    /// <summary>Old name — use <see cref="MetaHandle"/> (kept for the time being).</summary>
    /// <remarks>
    ///   Warning: the second connection is for metadata queries only but was named worker, so it read as if
    ///   it and the primary, which actually does the work, had swapped roles. The old name is kept for the time
    ///   being so outside code does not break.
    /// </remarks>
    property WorkerHandle: HMySQLDB read GetMetaHandle;
    /// <summary>
    ///   Kind of MySQL-compatible server — detected automatically after Open.
    /// </summary>
    property ServerKind: TMySQLServerKind read FServerKind;
    /// <summary>
    ///   Version string of the form X.Y.Z (after removing the MariaDB '5.5.5-' prefix).
    /// </summary>
    property ServerVersion: string read FServerVersion;
    /// <summary>The first number of the server version X.Y.Z. 0 if the value could not be read.</summary>
    property ServerVersionMajor: Integer read FServerVersionMajor;
    /// <summary>The second number of the server version X.Y.Z. 0 if the value could not be read.</summary>
    property ServerVersionMinor: Integer read FServerVersionMinor;
    /// <summary>The third number of the server version X.Y.Z. 0 if the value could not be read.</summary>
    property ServerVersionPatch: Integer read FServerVersionPatch;

    /// <summary>
    ///   True if at least the given X.Y.Z. 0=compare with the current version.
    /// </summary>
    function VersionAtLeast(AMajor, AMinor, APatch: Integer): Boolean;
    /// <summary>
    ///   Whether it is MariaDB (skMariaDB).
    /// </summary>
    function IsMariaDB: Boolean; inline;
    /// <summary>
    ///   SEQUENCE object support (MariaDB 10.3+).
    /// </summary>
    function SupportsSequence: Boolean;
    /// <summary>
    ///   System-versioned tables (MariaDB 10.3+).
    /// </summary>
    function SupportsSystemVersioning: Boolean;
    /// <summary>
    ///   INVISIBLE columns (MySQL 8.0.23+, MariaDB 10.3+).
    /// </summary>
    function SupportsInvisibleColumns: Boolean;
    /// <summary>
    ///   CHECK constraints enforced (MySQL 8.0.16+, MariaDB 10.2+).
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

{ sslmode=prefer 인데 서버가 TLS 를 못 해 평문으로 열린 연결을 경고로 남긴다.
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
    'MySQL %s: the connection is not encrypted - the server does not offer TLS and the address allows that ' +
    '(sslmode=prefer). Turn TLS on at the server and take sslmode=prefer out of the address to require it, or put ' +
    'sslmode=disable to accept the connection as it is and silence this warning.', [LServer]), 'DB');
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

  LRC := LumiMysql_Open(PWideChar(UriWithDefaultClientName(AURI)), LHandle);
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

  { 암호화 여부. prefer 가 평문으로 내려갔으면 알린다. 적지 않은 주소는 TLS 필수라 평문으로 열리지 않는다. }
  FCipherName := LumiMysql_SslCipher(LHandle);
  if (FCipherName = '') and LParsed and (LumiMysql_TlsMode(LHandle) = LumiMysql_TLS_PREFER) then
    WarnUnencrypted(LParams.Host, LParams.Port);

  { Meta handle for metadata queries — failure is non-fatal but observable.
    실패 원인(권한/maxconn 등) 추적을 위해 핸들을 닫기 '전에' 에러 메시지를 수집한다. }
  { 주의: 메타 연결은 URI 에 meta=1 일 때만 연다(DbUriWantsMeta) — 기본은 연결 하나다.
    없으면 메타데이터 조회가 주 연결로 간다(GetMetaHandle 폴백). }
  var LMetaRC := LumiMysql_OK;
  if DbUriWantsMeta(AURI) then
  begin
    LMetaRC := LumiMysql_Open(PWideChar(UriWithDefaultClientName(AURI)), LMeta);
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
        var LArr := MetaList(CallMetaAPI(LMetaHandle, @LumiMysql_GetTables));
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
        var LArr := MetaList(CallMetaAPI(LMetaHandle, @LumiMysql_GetColumns, ATable));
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
        var LArr := MetaList(CallMetaAPI(LMetaHandle, @LumiMysql_GetIndexes, ATable));
        try
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].Name := LObj.S['name'];
            AResult[I].IsUnique := LObj.B['unique'];
            AResult[I].IsPartial := LObj.B['partial'];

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
          LArr.Free;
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
        var LArr := MetaList(CallMetaAPI(LMetaHandle, @LumiMysql_GetForeignKeys, ATable));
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
        var LArr := MetaList(CallMetaAPI(LMetaHandle, @LumiMysql_GetTriggers, ATable));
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

  { DLL 호출 예외를 삼키고 로깅 —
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
        var LRoot := MetaObject(CallMetaAPI(LMetaHandle, @LumiMysql_GetTableInfo, ATable, META_BUF_LARGE));
        try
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
          LRoot.Free;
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
