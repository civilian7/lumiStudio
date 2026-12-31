/// <summary>
///   Database connection pool (1 pool per DSN, automatic return through the lease interface).
///   Usage pattern:
///     var LLease := TDatabaseManager.Instance.AcquireLease(URI, dialect, password);
///     try
///       LLease.Connection.Execute('...');
///     finally
///       LLease := nil;   // automatic return (or going out of scope)
///     end;
///   Pool behavior:
///    * Acquire: takes one from the idle queue (validate option) → if none, creates a new one (below MaxTotal)
///      → when MaxTotal is reached, waits on a semaphore (AcquireTimeoutMs).
///    * Release (automatic): _Release of the lease interface → calls ResetForReuse → back to the idle queue.
///    * Expiry: on Acquire, checks the last use time of idle items and discards those past IdleTimeoutMs
///      (lazy eviction — no separate timer thread, throttled by call rate). MinIdle is guaranteed.
///    * Warm-up: the constructor creates Max(MinIdle, InitialSize) connections in parallel.
///      Warning: MinIdle is «the number kept for life», InitialSize «the number created at startup»; they
///        differ — those made by InitialSize are given back after IdleTimeoutMs when idle.
///    * Thread safety: TCriticalSection + semaphore per pool. A lease handle is owned by one thread.
///    * Safe destroy: waits until all outstanding leases are returned (forced after timeout).
///   Invariant:
///    * <c>idle.Count + inUse.Count + creating ≤ MaxTotal</c> — kept in step with the semaphore count.
///    * Semaphore decrement: when taking from idle + when creating anew. Release: on lease return and item
///      disposal.
///    * Idle items made by pre-warm have not decremented the semaphore (not borrowed yet) —
///      it is decremented only when Acquire takes them.
/// </summary>
unit Data.Sql.Connection.Pool;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Diagnostics,
  System.Threading,
  Data.Sql.Provider;
{$ENDREGION}

type
  /// <summary>Exception used for pool configuration errors, lease requests on a shut-down pool, slot wait failures
/// and connection initialization errors.</summary>
  EConnectionPoolError = class(Exception);

  /// <summary>
  ///   Optional interface for the pool to clean up a connection's temporary state and do a health check on return.
  ///     The base connection implements it automatically, so no separate handling is needed.
  /// </summary>
  IDbPoolable = interface
    ['{2C4F0E8D-9A6B-4C3D-91EF-D7A6B3F1B22A}']
    /// <summary>
    ///   Cleans up temporary state (finalize open cursor, rollback uncommitted transaction etc.).
    ///     Called right before return to the idle queue.
    /// </summary>
    procedure ResetForReuse;
    /// <summary>
    ///   Connection health check. A light round trip like 'SELECT 1'.
    /// </summary>
    function Ping: Boolean;
  end;

  /// <summary>
  ///   Optional interface of a connection that can erase what the previous user left in the session
  ///     (a transaction opened by text, SET, temporary tables).
  ///     The pool calls it before lending a used connection again. Session settings of a connection that does not
  ///     implement it remain.
  /// </summary>
  IDbSessionRenewal = interface
    ['{C64E0B1F-92A7-4D35-8E1B-6F07D3A25C98}']
    /// <summary>Returns the session to the state right after connecting. Asks the server immediately
/// (PostgreSQL, MySQL) or sends it with the next request (SQL Server).</summary>
    /// <param name="ARestore">Statements the pool executes next. If any one fails, the connection is not used
    /// again.</param>
    /// <param name="AAnswered">Whether it went to the server and back. If True, the connection is already confirmed
    /// alive.</param>
    /// <returns>True if the session is erased, so InitSQL must be run again. False if there was nothing to
    /// revert.</returns>
    /// <exception cref="Exception">If it could not revert — the connection is not used again.</exception>
    function RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
    /// <summary>The pool has finished through InitSQL. Statements executed up to here are not counted as traces of the
/// previous user.</summary>
    procedure SessionReady;
  end;

  /// <summary>
  ///   Optional interface of a connection on which the user's name can be set while open (PostgreSQL, Oracle).
  ///   The name is erased when returned to the pool.
  /// </summary>
  /// <remarks>
  ///   SQL Server and MySQL can set it only at connect time and do not implement it: use
  ///   <c>application_name</c> in the connection address.
  /// </remarks>
  IDbClientName = interface
    ['{3B7E51D8-0C64-4F2A-A1D9-57E2C8B06F14}']
    /// <summary>
    ///   Sets the name shown in the server's screens and logs. An empty string reverts to the name at connect
    ///   time.
    ///   Do not call inside a transaction: PostgreSQL reverts the name too on rollback.
    /// </summary>
    procedure SetClientName(const AValue: string);
  end;

  /// <summary>
  ///   Optional interface of a connection that can set the maximum time to wait for the answer of one command.
  ///     The base connection implements it (an engine without a server, such as SQLite, only remembers the value
  ///     and does nothing).
  /// </summary>
  /// <remarks>
  ///   It is for the case where the connection is open but the server gives no answer at all (device powered off,
  ///   firewall silently dropping) — without a limit, a call using that connection never returns.
  /// </remarks>
  IDbCommandTimeout = interface
    ['{6E0A4C55-2B7B-4E0C-9C1D-5A0D9F1E7B43}']
    /// <summary>The current time limit (ms). 0 is no limit.</summary>
    function GetCommandTimeoutMs: Integer;
    /// <summary>
    ///   Sets the time limit (ms). 0 is no limit. If the server does not answer for that time, the command ends
    ///     with an exception and the connection is marked broken (<see cref="IsBroken"/>).
    /// </summary>
    procedure SetCommandTimeoutMs(AValue: Integer);
    /// <summary>
    ///   Whether the connection was discarded for exceeding the time limit. If True, it is not used again — the
    ///   pool closes it when it gets it back.
    /// </summary>
    function IsBroken: Boolean;
  end;

  /// <summary>
  ///   A connection borrowed from the pool. Returned automatically when the last reference is released.
  ///     **Assumes single-thread ownership** — if several threads use a lease at once, Connection races.
  /// </summary>
  IDbLease = interface
    ['{8B1AAB2A-0DC1-4F4A-9E5B-3F9A5BB2C401}']
    /// <summary>Returns the database connection this lease borrowed.</summary>
    function GetConnection: IDatabaseConnection;
    /// <summary>Returns the provider that supplied the connection of this lease.</summary>
    function GetProvider: IDatabaseProvider;

    /// <summary>
    ///   The connection this lease points to. If nil, the pool has shut down.
    /// </summary>
    property Connection: IDatabaseConnection read GetConnection;
    /// <summary>
    ///   The provider the pool keeps (when schema browsing or the dialect is needed).
    /// </summary>
    property Provider: IDatabaseProvider read GetProvider;
  end;

  /// <summary>
  ///   Connection pooler mode — recognizes environments with PgBouncer in front, such as Supabase.
  ///     Transaction mode has usage restrictions on SET (session), PREPARE, LISTEN/NOTIFY, advisory lock,
  ///     WITH HOLD cursor, etc.
  /// </summary>
  TPoolerMode = (
    /// <summary>
    ///   Ordinary direct PG connection (default).
    /// </summary>
    pmDirect,
    /// <summary>
    ///   Session-mode pooler (Supabase 5432, PgBouncer session).
    ///     Almost the same as a direct connection — all features usable.
    /// </summary>
    pmSession,
    /// <summary>
    ///   Transaction-mode pooler (Supabase 6543).
    ///     For SET only SET LOCAL, prepared statements forbidden, no LISTEN/advisory lock.
    ///     `SET ...` in InitSQL is not made permanent (the backend is released on commit) —
    ///     use `SET LOCAL` in the OnAcquired callback instead.
    /// </summary>
    pmTransaction
  );

  /// <summary>
  ///   Callback called right after a lease is issued. Used to inject user session context.
  ///     Typical case: <c>SET LOCAL request.jwt.claims</c> for Supabase RLS.
  /// </summary>
  TAcquireCallback = reference to procedure(AConn: IDatabaseConnection);

  /// <summary>
  ///   Pool behavior parameters.
  /// </summary>
  TConnectionPoolConfig = record
    /// <summary>
    ///   Minimum number of connections always kept idle. Idle eviction does not go below this.
    /// </summary>
    /// <remarks>
    ///   Warning: this value is «the number held for life». While the process lives it keeps occupying that
    ///   many connection slots of the DB server — even during times that DB is never used.
    ///   Warning: if you only want them made in advance at startup, use <see cref="InitialSize"/>.
    ///   That one makes them but gives them back after <see cref="IdleTimeoutMs"/> when idle.
    /// </remarks>
    MinIdle: Integer;
    /// <summary>
    ///   Number of connections to make in advance at pool creation (pre-warm). 0=none.
    /// </summary>
    /// <remarks>
    ///   <para>Warning: why it is separate from <see cref="MinIdle"/>: what is wanted at startup is
    ///   «being warm from the beginning», not «holding forever». If one value served both, you would take on the
    ///   latter while trying to get the former.</para>
    ///   <para>Connections made here are discarded after <see cref="IdleTimeoutMs"/> when idle
    ///   (down to 0 if <see cref="MinIdle"/> is 0). That is, warm when load comes, given back when it does
    ///   not.</para>
    ///   <para>Warning: the actual warm-up count is <c>Max(MinIdle, InitialSize)</c> — <c>MinIdle</c> must be
    ///   kept anyway, so there is no reason to make fewer.</para>
    ///   <para>Warning: warm-up blocks startup (the pool can be used only after the constructor finishes).
    ///   They are made in parallel but it still takes time — check that it does not exceed the readiness probe
    ///   schedule.</para>
    /// </remarks>
    InitialSize: Integer;
    /// <summary>
    ///   Maximum number of connections the pool can hold (upper limit of in-use + idle + creating).
    /// </summary>
    MaxTotal: Integer;
    /// <summary>
    ///   Idle eviction threshold (ms). 0=unlimited.
    /// </summary>
    IdleTimeoutMs: Integer;
    /// <summary>
    ///   Acquire wait limit (ms). EConnectionPoolError when exceeded. Negative=infinite.
    /// </summary>
    AcquireTimeoutMs: Integer;
    /// <summary>
    ///   Whether to verify with Ping right before Acquire (broken connections are discarded automatically).
    /// </summary>
    ValidateOnAcquire: Boolean;
    /// <summary>
    ///   Maximum time to wait for the answer of one command (ms). 0=no limit (default).
    /// </summary>
    /// <remarks>
    ///   <para>If the connection is open but the server does not answer (device powered off, firewall silently
    ///   dropping), a call using that connection never returns and the pool's connections get taken one by one.
    ///   With this value set, when nothing comes from the server for that time the command ends with an exception,
    ///   and the connection is marked broken and discarded when returned (not lent again).</para>
    ///   <para>Warning: legitimate long queries are cut too — if some statement takes longer than this for
    ///   the server to send its first answer, set it larger than that. With 0 (default) it waits without end as
    ///   before.</para>
    ///   <para>Applied to each connection when the pool creates it. Not applicable to SQLite, which ignores
    ///   it.</para>
    /// </remarks>
    CommandTimeoutMs: Integer;
    /// <summary>
    ///   Maximum time the Ping of <see cref="ValidateOnAcquire"/> (or the session initialization or first InitSQL
    ///   statement that replaces it) waits for an answer (ms). Default 5000, 0=no limit.
    /// </summary>
    /// <remarks>
    ///   If <see cref="CommandTimeoutMs"/> is smaller than this, that value is used. If exceeded, that connection
    ///   is discarded and another is given.
    /// </remarks>
    PingTimeoutMs: Integer;
    /// <summary>
    ///   Maximum time the pool destructor waits to recover leases (ms). 0=do not wait.
    ///     If exceeded, detaches with lease.FPool=nil and proceeds by force.
    /// </summary>
    DestroyWaitMs: Integer;
    /// <summary>
    ///   List of SQL executed automatically right after a new connection is created.
    ///     SQLite: 'PRAGMA journal_mode=WAL', 'PRAGMA busy_timeout=5000' etc.
    ///     MySQL: 'SET time_zone=''+00:00''' etc.
    ///     PG: 'SET search_path=...' etc.
    ///     On failure that connection is discarded.
    ///     SQL Server also executes it when lending a used connection again (the session then returns to the state
    ///     right after connecting).
    ///     ⚠️ With PoolerMode=pmTransaction, `SET ...` (non-LOCAL) is not made permanent —
    ///     URI options or `SET LOCAL` in OnAcquired is recommended instead.
    /// </summary>
    InitSQL: TArray<string>;
    /// <summary>
    ///   Pooler mode. Default pmDirect (ordinary PG).
    /// </summary>
    PoolerMode: TPoolerMode;
    /// <summary>
    ///   Called right after a lease is issued (before any SQL execution) — for injecting session context.
    ///     E.g. `SET LOCAL request.jwt.claims` for Supabase RLS.
    ///     If the callback raises, the lease is returned at once and the exception raised.
    /// </summary>
    OnAcquired: TAcquireCallback;
    /// <summary>Returns the default settings: at most 10 connections, idle eviction after 5 minutes, 30 seconds of
/// lease wait.</summary>
    class function Default: TConnectionPoolConfig; static;
  end;

  /// <summary>Record holding the numbers of connections in use, idle and being created, the number of waiting
/// requests, and the totals of leases, discards and creations.</summary>
  TConnectionPoolStats = record
    InUse: Integer;
    Idle: Integer;
    Creating: Integer;   // connects in progress (outside the lock)
    Total: Integer;      // InUse + Idle + Creating
    Waiting: Integer;
    AcquireCount: Int64;
    EvictCount: Int64;
    CreateCount: Int64;
  end;

  /// <summary>Record holding the provider, connection interface and idle start time of one pool
/// connection.</summary>
  TPoolItem = record
    Provider: IDatabaseProvider;
    Connection: IDatabaseConnection;
    IdleStartTicks: Int64;   // based on GetTickCount64 — avoids wrap-around
  end;

  /// <summary>Pool that reuses connections of the given database and recovers a connection when the last lease
/// reference is released.</summary>
  TConnectionPool = class
  private
    FConfig: TConnectionPoolConfig;
    FDialect: string;
    FFactory: IDatabaseProviderFactory;
    FIdle: TQueue<TPoolItem>;
    FInUse: TDictionary<IDatabaseProvider, Boolean>;
    // Tracks live leases (TLeaseImpl) — the destructor actually detaches each lease (FPool:=nil), so that
    //   lease.Destroy after the pool is destroyed does not access the already freed lock/semaphore.
    //   (TLeaseImpl cannot be used directly in the interface section, so it is kept as TObject and cast in the
    //   implementation)
    FLeases: TList<TObject>;
    FLock: TCriticalSection;
    FPassword: string;
    FSemaphore: TSemaphore;
    FURI: string;
    FAcquireCount: Int64;
    FEvictCount: Int64;
    FCreateCount: Int64;
    FWaiting: Integer;
    FCreating: Integer;        // CreateItem calls in progress (outside the lock)
    FLeaseCount: Integer;      // number of live leases (for the destructor to wait on)
    FInFlightReturns: Integer; // Number of leases that have secured LPool under GLeaseGuard and are running ReturnLease
                                //   (the destructor waits until it is 0 before freeing FSemaphore/FLock etc.)
    FLastEvictTicks: Int64;
    FClosed: Boolean;
    FDisposed: Boolean;        // marks entry into the destructor — protects the lease's FPool dereference

    function  CreateItem: TPoolItem;
    procedure PreWarm(ACount: Integer);
    procedure EvictExpiredLockedThrottled;
    procedure DestroyItem(var AItem: TPoolItem);
    function  TryTakeIdleLocked(out AItem: TPoolItem): Boolean;
    function  ValidateOrDiscard(var AItem: TPoolItem): Boolean;
    { erases what the previous user left in the session. Raises if the connection cannot be made like new }
    procedure RenewItem(const AItem: TPoolItem);
    procedure ResetItem(const AItem: TPoolItem);
    procedure AskWithinPing(const AConnection: IDatabaseConnection; const AAsk: TProc);
    procedure ReturnLease(ALease: TObject);
  public
    constructor Create(const AURI, ADialect, APassword: string; AFactory: IDatabaseProviderFactory; const AConfig: TConnectionPoolConfig);
    destructor Destroy; override;

    /// <summary>
    ///   Borrows a connection. After use, returned automatically by assigning nil to the lease variable (or going
    ///   out of scope).
    /// </summary>
    function  Acquire: IDbLease; overload;
    /// <summary>Secures a lease slot within the given time and lends a reused idle connection or a new one.</summary>
    /// <param name="ATimeoutMs">Slot wait limit (ms). 0=check immediately, negative=wait forever.</param>
    /// <remarks>Warning: this limit applies only to the slot wait. Connection validation and creation and the
    /// OnAcquired callback may take extra time.</remarks>
    function  Acquire(ATimeoutMs: Integer): IDbLease; overload;
    /// <summary>
    ///   Forcibly closes and empties all idle connections. In-use ones are not affected.
    ///     If ARefillToMinIdle=True, recreates up to MinIdle.
    /// </summary>
    procedure Drain(ARefillToMinIdle: Boolean = False);
    /// <summary>
    ///   Shuts down the pool. Acquire raises afterwards. Leases already borrowed are discarded immediately on
    ///   return.
    /// </summary>
    procedure Close;
    /// <summary>Reads and returns the pool's counts per connection state, the number of slot wait requests, and the
/// totals of leases, discards and creations.</summary>
    function  Stats: TConnectionPoolStats;
    /// <summary>Whether this pool was made with that password.</summary>
    function  HasPassword(const APassword: string): Boolean;

    /// <summary>Settings passed at pool creation, such as connection count limits and wait time.</summary>
    property Config: TConnectionPoolConfig read FConfig;
    /// <summary>Database dialect string specified at pool creation.</summary>
    property Dialect: string read FDialect;
    /// <summary>Database connection URI passed to the factory when creating a new provider.</summary>
    property URI: string read FURI;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Math,
  System.Log,
  Data.Sql.Redact,
  Data.Sql.Trace;
{$ENDREGION}

var
  // 모든 TConnectionPool 인스턴스가 공유하는 전역 가드.
  //   TLeaseImpl.Destroy 의 "FPool 읽기+즉시 nil화"와 풀 destructor 의 강제 detach
  //   루프(FPool:=nil 대입)를 원자화해, 타임아웃 강제 detach 시점에 lease 가 이미
  //   해제된(freed) 풀 객체를 참조하는 TOCTOU race 를 차단한다. 유닛 수명 동안
  //   항상 유효(초기화/종료 시 생성·해제)하므로 개별 풀의 생존 여부와 무관하게 안전.
  GLeaseGuard: TCriticalSection;

{$REGION 'TLeaseImpl — 자동 반납 lease'}
type
  TLeaseImpl = class(TInterfacedObject, IDbLease)
  private
    FItem: TPoolItem;
    FPool: TConnectionPool;     // 풀 destructor 가 detach grace 후 nil 가능(GLeaseGuard 로 보호)
    FReturned: Boolean;

    function GetConnection: IDatabaseConnection;
    function GetProvider: IDatabaseProvider;
  public
    constructor Create(APool: TConnectionPool; const AItem: TPoolItem);
    destructor Destroy; override;
  end;

constructor TLeaseImpl.Create(APool: TConnectionPool; const AItem: TPoolItem);
begin
  inherited Create;
  FPool := APool;
  FItem := AItem;
end;

destructor TLeaseImpl.Destroy;
var
  LPool: TConnectionPool;
begin
  if not FReturned then
  begin
    // GLeaseGuard 안에서 FPool 읽기와 nil 대입을 원자적으로 수행 — 풀 destructor 의
    // 강제 detach 루프(같은 가드 사용)와 "누가 이 lease 를 처리하는가"를 확정한다.
    // 이 스레드가 non-nil LPool 을 얻으면 풀은 아직 파괴 진행 중이 아니며, 풀의
    // Destroy 는 FInFlightReturns 가 0 이 될 때까지 실제 리소스 해제를 미룬다
    // (TConnectionPool.Destroy 참조) — 따라서 아래 LPool.ReturnLease 호출 시점에
    // 풀 객체(FLock/FSemaphore 등)는 항상 유효하다.
    GLeaseGuard.Enter;
    try
      LPool := FPool;
      FPool := nil;
      if LPool <> nil then
      begin
        AtomicIncrement(LPool.FInFlightReturns);
      end;
    finally
      GLeaseGuard.Leave;
    end;

    if LPool <> nil then
    begin
      try
        LPool.ReturnLease(Self);
      finally
        AtomicDecrement(LPool.FInFlightReturns);
      end;
    end
    else
    begin
      // detach 됐거나 풀이 이미 파괴됨 — 풀 자료구조에 접근하지 않고 자체 정리한다.
      FItem.Connection := nil;
      if FItem.Provider <> nil then
      begin
        try
          FItem.Provider.Close;
        except
        end;

        FItem.Provider := nil;
      end;
    end;
    FReturned := True;
  end;

  inherited;
end;

function TLeaseImpl.GetConnection: IDatabaseConnection;
begin
  Result := FItem.Connection;
end;

function TLeaseImpl.GetProvider: IDatabaseProvider;
begin
  Result := FItem.Provider;
end;
{$ENDREGION}

{$REGION 'TConnectionPoolConfig'}
class function TConnectionPoolConfig.Default: TConnectionPoolConfig;
begin
  Result.MinIdle := 0;
  Result.InitialSize := 0;
  Result.MaxTotal := 10;
  Result.IdleTimeoutMs := 300000;   // 5 분
  Result.AcquireTimeoutMs := 30000; // 30 초
  Result.ValidateOnAcquire := False;
  Result.CommandTimeoutMs := 0;     // 제한 없음
  Result.PingTimeoutMs := 5000;     // 5 초
  Result.DestroyWaitMs := 5000;     // 5 초 — outstanding lease 회수 대기 한도
  Result.InitSQL := nil;
  Result.PoolerMode := pmDirect;
  Result.OnAcquired := nil;
end;
{$ENDREGION}

{$REGION 'TConnectionPool'}
constructor TConnectionPool.Create(const AURI, ADialect, APassword: string; AFactory: IDatabaseProviderFactory; const AConfig: TConnectionPoolConfig);
begin
  inherited Create;

  if AFactory = nil then
    raise EConnectionPoolError.Create('AFactory is nil');

  if AConfig.MaxTotal <= 0 then
    raise EConnectionPoolError.Create('MaxTotal must be > 0');

  if AConfig.MinIdle < 0 then
    raise EConnectionPoolError.Create('MinIdle must be >= 0');

  if AConfig.MinIdle > AConfig.MaxTotal then
    raise EConnectionPoolError.Create('MinIdle > MaxTotal');

  if AConfig.InitialSize < 0 then
    raise EConnectionPoolError.Create('InitialSize must be >= 0');

  if AConfig.InitialSize > AConfig.MaxTotal then
    raise EConnectionPoolError.Create('InitialSize > MaxTotal');

  if AConfig.CommandTimeoutMs < 0 then
    raise EConnectionPoolError.Create('CommandTimeoutMs must be >= 0');

  if AConfig.PingTimeoutMs < 0 then
    raise EConnectionPoolError.Create('PingTimeoutMs must be >= 0');

  FURI := AURI;
  FDialect := ADialect;
  FPassword := APassword;
  FFactory := AFactory;
  FConfig := AConfig;
  FLock := TCriticalSection.Create;
  FIdle := TQueue<TPoolItem>.Create;
  FInUse := TDictionary<IDatabaseProvider, Boolean>.Create;
  FLeases := TList<TObject>.Create;
  FSemaphore := TSemaphore.Create(nil, AConfig.MaxTotal, AConfig.MaxTotal, '');
  FLastEvictTicks := GetTickCount64;

  // Pre-warm — 실패해도 첫 Acquire 가 다시 시도.
  // 주의: <c>MinIdle</c> 은 어차피 유지해야 하므로 그보다 적게 만들 이유가 없다.
  PreWarm(Max(AConfig.MinIdle, AConfig.InitialSize));
end;

/// <summary>
///   <c>MinIdle</c> 개의 연결을 미리 만들어 idle 큐에 넣는다. 생성자에서만 부른다.
/// </summary>
/// <remarks>
///   <para>주의: <b>병렬로 만든다.</b> 연결 하나를 세우는 데 드는 시간은 대부분 <b>기다리는
///   시간</b>이다 — TCP 왕복, 인증 왕복, 그리고 PostgreSQL 은 Windows 에서 연결마다
///   프로세스를 띄운다. 순차로 만들면 그 대기가 <b>그대로 더해져 기동 시간이 된다</b>:
///   실측(LumiRestServer <c>docs/baseline.md</c> §10) 32개에 로컬 <b>16초</b>,
///   왕복 45 ms 원격 <b>32초</b>였다.</para>
///   <para>주의: <b>그것은 성능 문제가 아니라 배치 문제다.</b> 기동 확인(readiness probe)이
///   그보다 짧으면 오케스트레이터가 «안 뜬다»고 판단해 <b>컨테이너가 뜨자마자 죽는 고리</b>에
///   들어간다. 그래서 이 예열은 빨라야 한다.</para>
///   <para>주의: <b>첫 하나는 이 스레드에서 만든다.</b> 드라이버의 일회성 초기화(<c>delayed</c>
///   임포트의 DLL 로드 등)를 여러 스레드가 <b>동시에 처음</b> 밟지 않게 하려는 것이다.
///   그 뒤부터는 서로 독립이라 병렬로 만들어도 안전하다 — <c>CreateItem</c> 은 불변 필드만
///   읽고 새 객체만 만들며, 풀의 큐·세마포어를 건드리지 않는다.</para>
///   <para>주의: <b>잠그지 않는다.</b> 생성자가 끝나기 전이라 이 인스턴스를 아는 스레드가 없다.
///   idle 큐에 넣는 것은 전부 <b>이 스레드</b>에서 한다.</para>
///   <para>주의: 첫 연결이 실패하면 나머지도 실패할 것이므로 그만둔다(주소·자격증명이 틀린 경우).
///   예열 실패는 오류가 아니다 — 첫 <c>Acquire</c> 가 다시 시도한다.</para>
/// </remarks>
procedure TConnectionPool.PreWarm(ACount: Integer);
var
  // 주의: 클로저가 캡처하므로 var 블록이어야 한다(인라인 변수는 캡처할 수 없다).
  LItems: TArray<TPoolItem>;
  LOk: TArray<Boolean>;
  LFirst: TPoolItem;
begin
  if ACount <= 0 then
  begin
    Exit;
  end;

  try
    LFirst := CreateItem;
  except
    Exit;
  end;

  LFirst.IdleStartTicks := GetTickCount64;
  FIdle.Enqueue(LFirst);

  if ACount = 1 then
  begin
    Exit;
  end;

  SetLength(LItems, ACount - 1);
  SetLength(LOk, ACount - 1);

  // 주의: <c>TParallel.&For</c> 를 쓰는 이유는 <b>인덱스를 파라미터로 받기 때문</b>이다.
  //   <c>TTask.Run</c> 을 반복문에서 쓰면 인덱스를 클로저에 넘길 방법이 마땅치 않다.
  TParallel.For(0, ACount - 2,
    procedure(AIndex: Integer)
    begin
      try
        LItems[AIndex] := CreateItem;
        LOk[AIndex] := True;
      except
        // 하나가 실패해도 나머지는 쓴다. 부족한 만큼은 Acquire 가 채운다.
        LOk[AIndex] := False;
      end;
    end);

  for var I := 0 to ACount - 2 do
  begin
    if LOk[I] then
    begin
      LItems[I].IdleStartTicks := GetTickCount64;
      FIdle.Enqueue(LItems[I]);
    end;
  end;
end;

destructor TConnectionPool.Destroy;
begin
  // 1) Close — FClosed=True, idle 큐 비움
  Close;

  // 2) Outstanding lease 정상 회수 대기 (DestroyWaitMs 한도).
  //    GetTickCount64 데드라인 — 64비트라 wrap-around 무관.
  if (FLeaseCount > 0) and (FConfig.DestroyWaitMs > 0) then
  begin
    var LDeadline := Int64(GetTickCount64) + FConfig.DestroyWaitMs;
    while (FLeaseCount > 0) and (Int64(GetTickCount64) < LDeadline) do
      Sleep(10);
  end;

  // 3) 여전히 회수 안 된 lease 는 (2)의 대기(DestroyWaitMs)를 넘긴 장기/유기 lease 다.
  //    이들을 실제로 detach 한다 — 각 TLeaseImpl.FPool 을 nil 로 만들어, 이후 그 lease 의
  //    Destroy 가 풀(락/세마포어)에 접근하지 않고 자체적으로 연결만 닫게 한다.
  //    (기존 구현은 FDisposed 만 세팅해 lease 가 여전히 해제 예정인 락/세마포어를 만졌음 → UAF.)
  //    detach 는 FLock + GLeaseGuard 하에서 수행 — GLeaseGuard 는 TLeaseImpl.Destroy 의
  //    "FPool 읽기+nil화"와 동일 가드를 공유해, 이 루프와 동시에 실행 중인 lease.Destroy 가
  //    같은 lease 를 이중으로(반납 스레드 + detach 양쪽에서) 처리하지 못하게 한다.
  FLock.Enter;
  try
    FDisposed := True;
    if FLeases.Count > 0 then
    begin
      TLog.Instance.Warn(Format('풀 파괴 시 미회수 lease %d개 detach(연결 자체 정리): %s',
        [FLeases.Count, FURI]), 'DB');
      GLeaseGuard.Enter;
      try
        for var LObj in FLeases do
        begin
          TLeaseImpl(LObj).FPool := nil;
        end;
      finally
        GLeaseGuard.Leave;
      end;

      FLeases.Clear;
    end;
  finally
    FLock.Leave;
  end;

  // 4) (2)~(3) 사이의 경계 타이밍에 이미 GLeaseGuard 에서 non-nil FPool 을 확보하고
  //    ReturnLease 진행 중인 lease(FInFlightReturns>0)가 있을 수 있다 — 그 호출이
  //    ResetItem(SQL IO) 이후 FLock/FSemaphore 를 다시 사용하므로, 아래에서 실제로
  //    Free 하기 전에 반드시 완료를 기다린다. 이 지점에 도달한 lease 는 이미
  //    (2)에서 대기가 끝났거나 막 반납을 시작한 것들뿐이라 유한 시간 내 종료된다.
  while FInFlightReturns > 0 do
  begin
    Sleep(1);
  end;

  FSemaphore.Free;
  FInUse.Free;
  FIdle.Free;
  FLeases.Free;
  FLock.Free;
  inherited;
end;

function TConnectionPool.CreateItem: TPoolItem;
begin
  try
    Result.Provider := FFactory.CreateProvider(FURI, FPassword);
  except
    on E: Exception do
    begin
      { 주의: 접속 실패 글은 화면·로그로 간다 — 드라이버(등록된 다른 팩토리 포함)가 주소나 비밀번호를 글에 넣었어도
        여기서 가린다. 예외의 종류와 오류 번호는 그대로다. }
      E.Message := RedactConnectionError(E.Message, FURI, FPassword);
      raise;
    end;
  end;

  if Result.Provider = nil then
    raise EConnectionPoolError.Create('Factory returned nil provider');

  Result.Connection := Result.Provider.Connection;
  if Result.Connection = nil then
    raise EConnectionPoolError.Create('Provider has nil connection');

  Result.IdleStartTicks := 0;

  // 명령 제한 시간 — InitSQL 보다 먼저 건다(InitSQL 도 답 없는 서버에 걸릴 수 있다).
  //   걸지 못하면(예: Oracle 클라이언트 18c 미만) 제한 없이 쓰게 두지 않고 연결을 버린다.
  if FConfig.CommandTimeoutMs > 0 then
  begin
    var LLimit: IDbCommandTimeout;
    if Supports(Result.Connection, IDbCommandTimeout, LLimit) then
    begin
      try
        LLimit.SetCommandTimeoutMs(FConfig.CommandTimeoutMs);
      except
        on E: Exception do
        begin
          LLimit := nil;
          Result.Connection := nil;
          try
            Result.Provider.Close;
          except
          end;

          Result.Provider := nil;
          raise EConnectionPoolError.CreateFmt('CommandTimeoutMs could not be applied: %s', [E.Message]);
        end;
      end;
    end;
  end;

  // InitSQL 실행 — 실패 시 connection 정리 후 예외 propagate
  for var I := 0 to High(FConfig.InitSQL) do
  begin
    if Trim(FConfig.InitSQL[I]) = '' then
      Continue;

    try
      Result.Connection.Execute(FConfig.InitSQL[I]);
    except
      on E: Exception do
      begin
        Result.Connection := nil;
        try
          Result.Provider.Close;
        except
        end;

        Result.Provider := nil;
        { 주의: 암호를 다루는 문(PRAGMA key, IDENTIFIED BY …)은 그 뒤를 가리고 오류 글도 싣지 않는다(SQL 추적과 같은 규칙). }
        var LLiterals: TArray<string>;
        var LHasSecret: Boolean;
        var LSafeSql := TSqlTrace.SafeSql(FConfig.InitSQL[I], LLiterals, LHasSecret);
        if LHasSecret then
          raise EConnectionPoolError.CreateFmt('InitSQL[%d] failed — %s', [I, LSafeSql]);

        raise EConnectionPoolError.CreateFmt('InitSQL[%d] failed: %s — %s', [I, E.Message, FConfig.InitSQL[I]]);
      end;
    end;
  end;

  var LRenewal: IDbSessionRenewal;
  if Supports(Result.Connection, IDbSessionRenewal, LRenewal) then
    LRenewal.SessionReady;
  AtomicIncrement(FCreateCount);
end;

procedure TConnectionPool.DestroyItem(var AItem: TPoolItem);
begin
  // 인터페이스 nil 대입 — refcount 해제, 베이스가 Database/Connection close
  AItem.Connection := nil;
  if AItem.Provider <> nil then
  begin
    try
      AItem.Provider.Close;
    except
    end;

    AItem.Provider := nil;
  end;

  AtomicIncrement(FEvictCount);
end;

function TConnectionPool.TryTakeIdleLocked(out AItem: TPoolItem): Boolean;
begin
  Result := False;
  while FIdle.Count > 0 do
  begin
    AItem := FIdle.Dequeue;
    // idle timeout 적용 — MinIdle 보장. 세마포어 변경 없음(idle 은 슬롯 미보유).
    if (FConfig.IdleTimeoutMs > 0)
      and ((Int64(GetTickCount64) - AItem.IdleStartTicks) > FConfig.IdleTimeoutMs)
      and (FIdle.Count >= FConfig.MinIdle) then
    begin
      DestroyItem(AItem);
      Continue;
    end;
    Result := True;
    Exit;
  end;
end;

procedure TConnectionPool.EvictExpiredLockedThrottled;
var
  LTemp: TQueue<TPoolItem>;
  LItem: TPoolItem;
  LNowTicks: Int64;
  LThrottle: Int64;
begin
  if (FConfig.IdleTimeoutMs <= 0) or (FIdle.Count <= FConfig.MinIdle) then
    Exit;

  // throttle — IdleTimeoutMs/4 이상 지나야 다시 검사 (최소 1초)
  LThrottle := FConfig.IdleTimeoutMs div 4;
  if LThrottle < 1000 then
    LThrottle := 1000;

  LNowTicks := GetTickCount64;
  if (LNowTicks - FLastEvictTicks) < LThrottle then
    Exit;

  FLastEvictTicks := LNowTicks;

  LTemp := TQueue<TPoolItem>.Create;
  try
    while FIdle.Count > 0 do
    begin
      LItem := FIdle.Dequeue;
      if ((LNowTicks - LItem.IdleStartTicks) > FConfig.IdleTimeoutMs)
        and (LTemp.Count + FIdle.Count >= FConfig.MinIdle) then
        DestroyItem(LItem)   // 세마포어 변경 없음
      else
        LTemp.Enqueue(LItem);
    end;

    while LTemp.Count > 0 do
      FIdle.Enqueue(LTemp.Dequeue);
  finally
    LTemp.Free;
  end;
end;

procedure TConnectionPool.ResetItem(const AItem: TPoolItem);
var
  LPoolable: IDbPoolable;
  LLimit: IDbCommandTimeout;
begin
  // 주의: 제한 시간을 넘긴 연결은 서버가 답하지 않는다 — 롤백도 보내지 않고 버린다(예외 → ReturnLease 가 폐기).
  if Supports(AItem.Connection, IDbCommandTimeout, LLimit) and LLimit.IsBroken then
    raise EConnectionPoolError.Create('The connection got no answer within its command timeout; it is not reused');

  // 빌려 간 쪽이 제한 시간을 바꿨으면(TDatabase.CommandTimeoutMs) 풀의 값으로 되돌린다.
  //   주의: 정리(롤백)보다 먼저 한다 — 빌린 쪽이 0 으로 제한을 푼 연결이 답 없는 서버에 걸려 있으면, 제한 없이 보낸
  //   롤백이 돌아오지 않아 반납이 멈춘다.
  if (LLimit <> nil) and (LLimit.GetCommandTimeoutMs <> FConfig.CommandTimeoutMs) then
    LLimit.SetCommandTimeoutMs(FConfig.CommandTimeoutMs);

  if Supports(AItem.Connection, IDbPoolable, LPoolable) then
    LPoolable.ResetForReuse;

  // 정리하다 제한 시간을 넘겼으면 버린다(예외 → ReturnLease 가 폐기).
  if (LLimit <> nil) and LLimit.IsBroken then
    raise EConnectionPoolError.Create('The connection got no answer within its command timeout; it is not reused');
end;

/// <summary>
///   서버에 처음 묻는 것(Ping, 또는 그것을 대신하는 문장)을 <c>PingTimeoutMs</c> 안에서 한다(연결의 제한 시간이 더
///   짧으면 그 값). 끝나면 제한 시간을 되돌린다. 답이 없으면 예외 — 그 연결은 버린다.
/// </summary>
/// <remarks>
///   주의: 제한을 걸지 못하는 연결(옵션 인터페이스 없음, 옛 Oracle 클라이언트)은 제한 없이 묻는다 —
///   지금까지의 동작이다.
/// </remarks>
procedure TConnectionPool.AskWithinPing(const AConnection: IDatabaseConnection; const AAsk: TProc);
var
  LLimit: IDbCommandTimeout;
begin
  if (FConfig.PingTimeoutMs <= 0) or not Supports(AConnection, IDbCommandTimeout, LLimit) then
  begin
    AAsk;
    Exit;
  end;

  var LSaved := LLimit.GetCommandTimeoutMs;
  var LPingLimit := FConfig.PingTimeoutMs;
  if (LSaved > 0) and (LSaved < LPingLimit) then
    LPingLimit := LSaved;

  var LChanged := False;
  if LPingLimit <> LSaved then
  begin
    try
      LLimit.SetCommandTimeoutMs(LPingLimit);
      LChanged := True;
    except
      // 제한을 걸 수 없는 연결 — 제한 없이 확인한다.
    end;
  end;

  AAsk;
  if LLimit.IsBroken then
    raise EConnectionPoolError.Create('The connection does not answer');

  if LChanged then
    LLimit.SetCommandTimeoutMs(LSaved);
end;

procedure TConnectionPool.RenewItem(const AItem: TPoolItem);
var
  LPoolable: IDbPoolable;
  LRenewal: IDbSessionRenewal;
  LStatements: TArray<string>;
begin
  var LConnection := AItem.Connection;
  var LErased := False;
  var LAnswered := False;
  if Supports(LConnection, IDbSessionRenewal, LRenewal) then
    AskWithinPing(LConnection,
      procedure
      begin
        LErased := LRenewal.RenewSession(LStatements, LAnswered);
      end);

  if LErased then
    for var I := 0 to High(FConfig.InitSQL) do
      if Trim(FConfig.InitSQL[I]) <> '' then
        LStatements := LStatements + [FConfig.InitSQL[I]];

  // 어차피 서버에 갈 문장이 있으면 Ping 을 따로 보내지 않는다 — 그 첫 문장이 살아 있는지도 알려 준다.
  var LNext := 0;
  if FConfig.ValidateOnAcquire and not LAnswered then
  begin
    if LStatements <> nil then
    begin
      AskWithinPing(LConnection,
        procedure
        begin
          LConnection.Execute(LStatements[0]);
        end);
      LNext := 1;
    end
    else
    if Supports(LConnection, IDbPoolable, LPoolable) then
      AskWithinPing(LConnection,
        procedure
        begin
          if not LPoolable.Ping then
            raise EConnectionPoolError.Create('The connection does not answer');
        end);
  end;

  for var I := LNext to High(LStatements) do
    LConnection.Execute(LStatements[I]);

  if LErased then
    LRenewal.SessionReady;
end;

function TConnectionPool.ValidateOrDiscard(var AItem: TPoolItem): Boolean;
begin
  if AItem.Connection = nil then
    Exit(False);

  Result := True;
  try
    RenewItem(AItem);
  except
    Result := False;
  end;

  if not Result then
    DestroyItem(AItem);
end;

procedure TConnectionPool.ReturnLease(ALease: TObject);
var
  LItem: TPoolItem;
  LDestroyOnly: Boolean;
begin
  LItem := TLeaseImpl(ALease).FItem;

  // 1) 락 안에서는 자료구조 갱신(FLeases/FInUse 제거 + closed 판정)만 수행.
  FLock.Enter;
  try
    FLeases.Remove(ALease);
    FInUse.Remove(LItem.Provider);
    LDestroyOnly := FClosed or FDisposed;
  finally
    FLock.Leave;
  end;

  // 2) ResetItem(SQL IO, 예: open cursor finalize·rollback)은 락 밖에서 수행 —
  //    생성 경로(CreateItem)와 동일하게 다른 스레드의 풀 작업을 블로킹하지 않는다.
  if not LDestroyOnly then
  begin
    try
      ResetItem(LItem);
    except
      // Reset 예외 → 폐기 경로로
      LDestroyOnly := True;
    end;
  end;

  // 3) idle 환원은 다시 락 안에서 — ResetItem 수행 중 풀이 closed/disposed 됐을
  //    수 있으므로 재확인한다.
  if not LDestroyOnly then
  begin
    FLock.Enter;
    try
      LDestroyOnly := FClosed or FDisposed;
      if not LDestroyOnly then
      begin
        LItem.IdleStartTicks := GetTickCount64;
        FIdle.Enqueue(LItem);
      end;
    finally
      FLock.Leave;
    end;
  end;

  if LDestroyOnly then
    DestroyItem(LItem);   // Provider.Close 도 IO — 락 밖에서 수행

  // 세마포어 release — closed 여부 무관(slot 회수 일관성).
  FSemaphore.Release;
  AtomicDecrement(FLeaseCount);
end;

function TConnectionPool.Acquire: IDbLease;
begin
  Result := Acquire(FConfig.AcquireTimeoutMs);
end;

function TConnectionPool.Acquire(ATimeoutMs: Integer): IDbLease;
var
  LItem: TPoolItem;
  LWaitResult: TWaitResult;
  LPermitHeld: Boolean;
  LShouldCreate: Boolean;
  LGotIdle: Boolean;
  LLease: TLeaseImpl;
  LRemainingMs: Integer;
begin
  if FClosed then
    raise EConnectionPoolError.Create('Pool is closed');

  // 1) 락 외부에서 permit 대기 — 세마포어가 MaxTotal 제한을 강제.
  if ATimeoutMs < 0 then
    LRemainingMs := Integer($FFFFFFFF)
  else
    LRemainingMs := ATimeoutMs;

  AtomicIncrement(FWaiting);
  try
    LWaitResult := FSemaphore.WaitFor(LRemainingMs);
  finally
    AtomicDecrement(FWaiting);
  end;
  if LWaitResult <> wrSignaled then
    raise EConnectionPoolError.CreateFmt('Acquire timeout after %d ms (in-use=%d max=%d)', [ATimeoutMs, FInUse.Count, FConfig.MaxTotal]);

  LPermitHeld := True;
  LShouldCreate := False;
  try
    // 2) idle 재사용 시도. 락 안에서는 큐 dequeue(자료구조 조작)만 수행하고,
    //    Ping(ValidateOrDiscard)·OnAcquired 같은 SQL/네트워크 IO 는 락 밖에서
    //    실행해 다른 스레드의 풀 작업을 블로킹하지 않는다(생성 경로와 동일 패턴).
    //    permit 은 이미 보유 — 슬롯 race 없음.
    repeat
      LGotIdle := False;
      FLock.Enter;
      try
        if FClosed then
          raise EConnectionPoolError.Create('Pool was closed during wait');

        EvictExpiredLockedThrottled;
        if TryTakeIdleLocked(LItem) then
          LGotIdle := True
        else
        begin
          // idle 없음 → 새로 생성. 락 외부에서.
          Inc(FCreating);
          LShouldCreate := True;
        end;
      finally
        FLock.Leave;
      end;

      if LGotIdle then
      begin
        // 락 밖에서 세션 되돌리기·검증(Ping IO) — 실패 시 폐기하고 다음 idle 재시도.
        if not ValidateOrDiscard(LItem) then
          Continue;

        FLock.Enter;
        try
          if FClosed then
          begin
            DestroyItem(LItem);
            raise EConnectionPoolError.Create('Pool was closed during validate');
          end;
          FInUse.Add(LItem.Provider, True);
          Inc(FAcquireCount);
          LLease := TLeaseImpl.Create(Self, LItem);
          AtomicIncrement(FLeaseCount);
          FLeases.Add(LLease);
          LPermitHeld := False;
          Result := LLease;
        finally
          FLock.Leave;
        end;

        // OnAcquired 콜백 — 락 밖. 실패 시 lease 즉시 반납 후 raise
        if Assigned(FConfig.OnAcquired) then
        begin
          try
            FConfig.OnAcquired(LItem.Connection);
          except
            Result := nil;   // lease destructor 가 ReturnLease 호출
            raise;
          end;
        end;
        Exit;
      end;
    until LShouldCreate;

    // 3) 락 외부에서 connection 생성
    if LShouldCreate then
    begin
      try
        LItem := CreateItem;
      except
        FLock.Enter;
        try
          Dec(FCreating);
        finally
          FLock.Leave;
        end;
        raise;
      end;

      FLock.Enter;
      try
        Dec(FCreating);
        if FClosed then
        begin
          DestroyItem(LItem);
          raise EConnectionPoolError.Create('Pool was closed during create');
        end;
        FInUse.Add(LItem.Provider, True);
        Inc(FAcquireCount);
        // lease 생성·등록을 락 안에서 원자적으로 — destructor 의 detach 와 경합 방지.
        LLease := TLeaseImpl.Create(Self, LItem);
        AtomicIncrement(FLeaseCount);
        FLeases.Add(LLease);
        LPermitHeld := False;
        Result := LLease;
      finally
        FLock.Leave;
      end;

      // OnAcquired 콜백 — 실패 시 lease 즉시 반납 후 raise
      if Assigned(FConfig.OnAcquired) then
      begin
        try
          FConfig.OnAcquired(LItem.Connection);
        except
          Result := nil;
          raise;
        end;
      end;
    end;
  except
    if LPermitHeld then
      FSemaphore.Release;
    raise;
  end;
end;

procedure TConnectionPool.Drain(ARefillToMinIdle: Boolean);
var
  LItem: TPoolItem;
  LToRefill: Integer;
begin
  // 1) idle 폐기 + 재충전 수 산정. CreateItem 의 네트워크 IO 는 락 밖에서 수행
  //    (락-보유-중-IO 회피). 재충전분은 FCreating 으로 미리 예약.
  LToRefill := 0;
  FLock.Enter;
  try
    // idle 폐기: 세마포어 변경 없음(idle 은 슬롯 미보유).
    while FIdle.Count > 0 do
    begin
      LItem := FIdle.Dequeue;
      DestroyItem(LItem);
    end;

    if ARefillToMinIdle and not FClosed then
    begin
      // InUse+Creating 가 MinIdle 이상이면 0 (음수 방지).
      LToRefill := FConfig.MinIdle - FInUse.Count - FCreating;
      if LToRefill < 0 then
      begin
        LToRefill := 0;
      end;

      Inc(FCreating, LToRefill);
    end;
  finally
    FLock.Leave;
  end;

  if LToRefill <= 0 then
  begin
    Exit;
  end;

  // 2) 락 밖에서 connection 생성 — Acquire 와 동일 패턴. 생성 결과는
  //    다시 락 안에서 FClosed 재검사 후 idle 큐로 환원, FCreating 차감.
  for var I := 1 to LToRefill do
  begin
    var LCreated: Boolean;
    try
      LItem := CreateItem;
      LCreated := True;
    except
      on E: Exception do
      begin
        // 실패한 예약분(이번 것 + 남은 미시도분)을 FCreating 에서 회수 후 중단.
        FLock.Enter;
        try
          Dec(FCreating, LToRefill - I + 1);
        finally
          FLock.Leave;
        end;

        Break;
      end;
    end;

    if LCreated then
    begin
      var LClosedDuringCreate := False;
      FLock.Enter;
      try
        Dec(FCreating);
        if FClosed then
        begin
          // 생성 중 Close — 환원하지 않고 폐기. 남은 예약분도 회수.
          DestroyItem(LItem);
          Dec(FCreating, LToRefill - I);
          LClosedDuringCreate := True;
        end
        else
        begin
          LItem.IdleStartTicks := GetTickCount64;
          FIdle.Enqueue(LItem);
        end;
      finally
        FLock.Leave;
      end;

      if LClosedDuringCreate then
      begin
        Exit;
      end;
    end;
  end;
end;

procedure TConnectionPool.Close;
var
  LItem: TPoolItem;
begin
  FLock.Enter;
  try
    if FClosed then
      Exit;

    FClosed := True;
    // idle 폐기: 세마포어 변경 없음.
    while FIdle.Count > 0 do
    begin
      LItem := FIdle.Dequeue;
      DestroyItem(LItem);
    end;
    // FInUse 는 lease 가 환원될 때 폐기됨 — destructor 가 그것을 대기
  finally
    FLock.Leave;
  end;
end;

function TConnectionPool.HasPassword(const APassword: string): Boolean;
begin
  Result := FPassword = APassword;
end;

function TConnectionPool.Stats: TConnectionPoolStats;
begin
  FLock.Enter;
  try
    Result.InUse := FInUse.Count;
    Result.Idle := FIdle.Count;
    Result.Creating := FCreating;
    Result.Total := Result.InUse + Result.Idle + Result.Creating;
    Result.Waiting := FWaiting;
    Result.AcquireCount := FAcquireCount;
    Result.EvictCount := FEvictCount;
    Result.CreateCount := FCreateCount;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

initialization
  GLeaseGuard := TCriticalSection.Create;

finalization
  GLeaseGuard.Free;

end.
