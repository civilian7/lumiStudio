/// <summary>
///   데이터베이스 연결 풀(DSN 당 1개 풀, lease 인터페이스 자동 반납).
///   사용 패턴:
///     var LLease := TDatabaseManager.Instance.AcquireLease(URI, dialect, password);
///     try
///       LLease.Connection.Execute('...');
///     finally
///       LLease := nil;   // 자동 반납(또는 스코프 벗어남)
///     end;
///   풀 동작:
///    * Acquire: idle 큐에서 하나 꺼냄(validate 옵션) → 없으면 새로 생성(MaxTotal 미만)
///      → MaxTotal 도달 시 세마포어 대기(AcquireTimeoutMs).
///    * Release(자동): lease 인터페이스 _Release → ResetForReuse 호출 → idle 큐로 환원.
///    * 만료: Acquire 시 idle 항목의 마지막 사용 시각을 검사해 IdleTimeoutMs 초과 시
///      폐기(lazy eviction — 별도 타이머 스레드 없음, 호출 주기 throttle). MinIdle 보장.
///    * 예열: 생성자가 Max(MinIdle, InitialSize) 개를 <b>병렬로</b> 미리 만든다.
///      주의: MinIdle 은 «평생 유지할 수», InitialSize 는 «기동 때 만들어 둘 수»로 <b>다르다</b> —
///        InitialSize 로 만든 것은 놀면 IdleTimeoutMs 뒤에 돌려준다.
///    * 스레드 안전: 풀별 TCriticalSection + 세마포어. lease 핸들은 한 스레드 점유.
///    * Destroy 안전: outstanding lease 가 모두 환원될 때까지 대기(timeout 후 강제).
///   Invariant:
///    * <c>idle.Count + inUse.Count + creating ≤ MaxTotal</c> — 세마포어 카운트와 동기.
///    * 세마포어 차감: idle 에서 꺼낼 때 + 새로 만들 때. Release: lease 환원·항목 폐기 시.
///    * Pre-warm 으로 만든 idle 항목은 세마포어가 차감되지 않은 상태(아직 빌려가지 않음) —
///      Acquire 가 꺼낼 때 비로소 차감.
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
  /// <summary>풀 설정 오류, 종료된 풀의 대여 요청, 슬롯 대기 실패 또는 연결 초기화 오류에 사용하는 예외.</summary>
  EConnectionPoolError = class(Exception);

  /// <summary>
  ///   풀이 환원 시 연결의 임시 상태를 정리하고 헬스체크를 수행하기 위한
  ///     옵션 인터페이스. 베이스 connection 이 자동 구현하므로 별도 처리 불필요.
  /// </summary>
  IDbPoolable = interface
    ['{2C4F0E8D-9A6B-4C3D-91EF-D7A6B3F1B22A}']
    /// <summary>
    ///   임시 상태 정리(open cursor finalize, 미커밋 트랜잭션 rollback 등).
    ///     호출은 idle 큐로 환원되기 직전.
    /// </summary>
    procedure ResetForReuse;
    /// <summary>
    ///   연결 헬스체크. 'SELECT 1' 류의 가벼운 왕복.
    /// </summary>
    function Ping: Boolean;
  end;

  /// <summary>
  ///   앞사람이 세션에 남긴 것(글로 연 트랜잭션, SET, 임시 표)을 지울 수 있는 연결의 옵션 인터페이스.
  ///     풀이 쓰던 연결을 다시 빌려 주기 전에 부른다. 구현하지 않은 연결의 세션 설정은 그대로 남는다.
  /// </summary>
  IDbSessionRenewal = interface
    ['{C64E0B1F-92A7-4D35-8E1B-6F07D3A25C98}']
    /// <summary>세션을 접속 직후로 되돌린다. 서버에 바로 묻거나(PostgreSQL·MySQL), 다음 요청에 실어 보낸다(SQL Server).</summary>
    /// <param name="ARestore">풀이 이어서 실행할 문장. 하나라도 실패하면 그 연결은 다시 쓰지 않는다.</param>
    /// <param name="AAnswered">서버에 갔다 왔는지. True 면 연결이 살아 있는 것이 이미 확인되었다.</param>
    /// <returns>True 면 세션이 지워지므로 InitSQL 을 다시 실행해야 한다. 되돌릴 것이 없었으면 False.</returns>
    /// <exception cref="Exception">되돌리지 못했으면 — 그 연결은 다시 쓰지 않는다.</exception>
    function RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
    /// <summary>풀이 InitSQL 까지 마쳤다. 여기까지 실행한 문장은 앞사람의 흔적으로 치지 않는다.</summary>
    procedure SessionReady;
  end;

  /// <summary>
  ///   열린 연결에 쓰는 사람의 이름을 달 수 있는 연결의 옵션 인터페이스(PostgreSQL, Oracle). 풀에 돌려주면 이름은 지워진다.
  /// </summary>
  /// <remarks>
  ///   SQL Server 와 MySQL 은 접속할 때만 정할 수 있어 구현하지 않는다: 접속 주소의 <c>application_name</c> 을 쓴다.
  /// </remarks>
  IDbClientName = interface
    ['{3B7E51D8-0C64-4F2A-A1D9-57E2C8B06F14}']
    /// <summary>
    ///   서버의 화면과 로그에 보일 이름을 정한다. 빈 글이면 접속했을 때의 이름으로 되돌린다.
    ///   트랜잭션 안에서 부르지 말 것: PostgreSQL 은 롤백하면 이름도 되돌린다.
    /// </summary>
    procedure SetClientName(const AValue: string);
  end;

  /// <summary>
  ///   명령 하나의 답을 기다리는 최대 시간을 정할 수 있는 연결의 옵션 인터페이스.
  ///     베이스 connection 이 구현한다(SQLite 처럼 서버가 없는 엔진은 값만 기억하고 아무것도 하지 않는다).
  /// </summary>
  /// <remarks>
  ///   연결은 열려 있는데 서버가 아무 답도 하지 않는 경우(장비 전원 차단, 방화벽이 조용히 버림)를 위한 것이다 —
  ///   제한이 없으면 그 연결을 쓰는 호출은 영영 돌아오지 않는다.
  /// </remarks>
  IDbCommandTimeout = interface
    ['{6E0A4C55-2B7B-4E0C-9C1D-5A0D9F1E7B43}']
    /// <summary>지금의 제한 시간(ms). 0 은 제한 없음.</summary>
    function GetCommandTimeoutMs: Integer;
    /// <summary>
    ///   제한 시간(ms)을 정한다. 0 은 제한 없음. 그 시간 동안 서버가 답하지 않으면 그 명령은 예외로 끝나고
    ///     연결은 망가진 것으로 표시된다(<see cref="IsBroken"/>).
    /// </summary>
    procedure SetCommandTimeoutMs(AValue: Integer);
    /// <summary>
    ///   제한 시간을 넘겨 버린 연결인지. True 면 다시 쓰지 않는다 — 풀은 돌려받을 때 닫아 버린다.
    /// </summary>
    function IsBroken: Boolean;
  end;

  /// <summary>
  ///   풀에서 빌린 연결. 마지막 reference 해제 시 자동 반납.
  ///     **단일 스레드 점유 가정** — lease 를 여러 스레드가 동시에 쓰면 Connection race.
  /// </summary>
  IDbLease = interface
    ['{8B1AAB2A-0DC1-4F4A-9E5B-3F9A5BB2C401}']
    /// <summary>이 lease 가 빌린 데이터베이스 연결을 반환한다.</summary>
    function GetConnection: IDatabaseConnection;
    /// <summary>이 lease 의 연결을 제공한 provider 를 반환한다.</summary>
    function GetProvider: IDatabaseProvider;

    /// <summary>
    ///   이 lease 가 가리키는 연결. nil 인 경우 풀이 종료됨.
    /// </summary>
    property Connection: IDatabaseConnection read GetConnection;
    /// <summary>
    ///   풀이 보관 중인 provider(스키마 탐색·dialect 가 필요할 때).
    /// </summary>
    property Provider: IDatabaseProvider read GetProvider;
  end;

  /// <summary>
  ///   커넥션 풀러 모드 — Supabase 같이 PgBouncer 가 앞에 있는 환경 인지.
  ///     transaction 모드는 SET(세션), PREPARE, LISTEN/NOTIFY, advisory lock,
  ///     WITH HOLD cursor 등의 사용 제약이 있다.
  /// </summary>
  TPoolerMode = (
    /// <summary>
    ///   일반 PG 직접 연결(기본).
    /// </summary>
    pmDirect,
    /// <summary>
    ///   Session-mode pooler (Supabase 5432, PgBouncer session).
    ///     직접 연결과 거의 동일 — 모든 기능 사용 가능.
    /// </summary>
    pmSession,
    /// <summary>
    ///   Transaction-mode pooler (Supabase 6543).
    ///     SET 은 SET LOCAL 만, prepared statement 금지, LISTEN/advisory lock 불가.
    ///     InitSQL 의 `SET ...` 은 영구화되지 않음(commit 시 backend 해제) —
    ///     대신 OnAcquired 콜백에서 `SET LOCAL` 사용.
    /// </summary>
    pmTransaction
  );

  /// <summary>
  ///   Lease 발급 직후 호출되는 콜백. 사용자 세션 컨텍스트 주입에 사용.
  ///     대표 사례: Supabase RLS 의 <c>SET LOCAL request.jwt.claims</c>.
  /// </summary>
  TAcquireCallback = reference to procedure(AConn: IDatabaseConnection);

  /// <summary>
  ///   풀 동작 파라미터.
  /// </summary>
  TConnectionPoolConfig = record
    /// <summary>
    ///   유휴 상태로 <b>항상 유지할</b> 최소 연결 수. 유휴 폐기가 이 아래로 내려가지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이 값은 「평생 붙잡는 수」다.</b> 프로세스가 사는 동안 DB 서버의 연결
    ///   슬롯을 그만큼 계속 점유한다 — 그 DB 를 한 번도 안 쓰는 시간에도 그렇다.
    ///   주의: <b>기동 때 미리 만들어 두고 싶을 뿐이라면 <see cref="InitialSize"/> 를 쓴다.</b>
    ///   그쪽은 만들어 두되 놀면 <see cref="IdleTimeoutMs"/> 로 <b>돌려준다</b>.
    /// </remarks>
    MinIdle: Integer;
    /// <summary>
    ///   풀 생성 시 <b>미리 만들어 둘</b> 연결 수(pre-warm). 0=만들지 않음.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <b><see cref="MinIdle"/> 과 나뉘어 있는 이유</b>: 기동에서 원하는 것은
    ///   «처음부터 따뜻할 것»이지 «영원히 붙잡을 것»이 아니다. 한 값이 둘을 겸하면
    ///   전자를 얻으려다 후자를 떠안게 된다 — 실측(LumiRestServer <c>docs/baseline.md</c>
    ///   §10 ④)에서 그 맞바꿈 때문에 기본값을 올리지 못했다.</para>
    ///   <para>여기서 만든 연결은 놀면 <see cref="IdleTimeoutMs"/> 뒤에 폐기된다
    ///   (<see cref="MinIdle"/> 이 0 이면 0 까지 줄어든다). 즉 <b>부하가 오면 따뜻하고,
    ///   안 오면 돌려준다</b>.</para>
    ///   <para>주의: 실제 예열 수는 <c>Max(MinIdle, InitialSize)</c> 다 — <c>MinIdle</c> 은
    ///   어차피 유지해야 하므로 그보다 적게 만들 이유가 없다.</para>
    ///   <para>주의: <b>예열은 기동을 막는다</b>(생성자가 끝나야 풀을 쓸 수 있다). 병렬로
    ///   만들지만 그래도 시간이 든다 — readiness probe 시간표를 넘기지 않는지 본다.</para>
    /// </remarks>
    InitialSize: Integer;
    /// <summary>
    ///   풀이 보유 가능한 최대 연결 수(in-use + idle + creating 합계 상한).
    /// </summary>
    MaxTotal: Integer;
    /// <summary>
    ///   유휴 시 폐기 임계(ms). 0=무제한.
    /// </summary>
    IdleTimeoutMs: Integer;
    /// <summary>
    ///   Acquire 대기 한도(ms). 초과 시 EConnectionPoolError. 음수=무한.
    /// </summary>
    AcquireTimeoutMs: Integer;
    /// <summary>
    ///   Acquire 직전에 Ping 으로 검증할지(끊긴 연결 자동 폐기).
    /// </summary>
    ValidateOnAcquire: Boolean;
    /// <summary>
    ///   명령 하나의 답을 기다리는 최대 시간(ms). 0=제한 없음(기본).
    /// </summary>
    /// <remarks>
    ///   <para>연결은 열려 있는데 서버가 답하지 않으면(장비 전원 차단, 방화벽이 조용히 버림) 그 연결을 쓰는 호출이
    ///   영영 돌아오지 않아 풀의 연결이 하나씩 잡혀 나간다. 이 값을 정하면 그 시간 동안 서버에서 아무것도 오지
    ///   않을 때 명령이 예외로 끝나고, 그 연결은 <b>망가진 것으로 표시되어 돌려받을 때 버려진다</b>(다시 빌려주지
    ///   않는다).</para>
    ///   <para>주의: <b>오래 걸리는 정상 쿼리도 끊긴다</b> — 서버가 첫 답을 보내기까지 이 시간보다 오래 걸리는
    ///   문장이 있으면 그보다 크게 잡는다. 0(기본)이면 지금까지처럼 끝없이 기다린다.</para>
    ///   <para>풀이 연결을 만들 때 연결마다 건다. SQLite 는 해당이 없어 무시한다.</para>
    /// </remarks>
    CommandTimeoutMs: Integer;
    /// <summary>
    ///   <see cref="ValidateOnAcquire"/> 의 Ping(또는 그것을 대신하는 세션 초기화나 첫 InitSQL 문장)이 답을 기다리는 최대 시간(ms). 기본 5000, 0=제한 없음.
    /// </summary>
    /// <remarks>
    ///   <see cref="CommandTimeoutMs"/> 가 이보다 작으면 그 값을 쓴다. 넘기면 그 연결은 버리고 다른 연결을 준다.
    /// </remarks>
    PingTimeoutMs: Integer;
    /// <summary>
    ///   풀 destructor 가 lease 회수를 대기할 최대 시간(ms). 0=대기 안 함.
    ///     초과 시 lease.FPool=nil 로 떼어내고 강제 진행.
    /// </summary>
    DestroyWaitMs: Integer;
    /// <summary>
    ///   새 connection 생성 직후 자동 실행할 SQL 목록.
    ///     SQLite: 'PRAGMA journal_mode=WAL', 'PRAGMA busy_timeout=5000' 등.
    ///     MySQL: 'SET time_zone=''+00:00''' 등.
    ///     PG: 'SET search_path=...' 등.
    ///     실패 시 해당 connection 폐기.
    ///     SQL Server 는 쓰던 연결을 다시 빌려 줄 때도 실행한다(그때 세션이 접속 직후로 되돌아간다).
    ///     ⚠️ PoolerMode=pmTransaction 에서는 `SET ...`(non-LOCAL) 이 영구화되지 않음 —
    ///     대신 URI options 또는 OnAcquired 의 `SET LOCAL` 사용 권장.
    /// </summary>
    InitSQL: TArray<string>;
    /// <summary>
    ///   Pooler 모드. 기본 pmDirect(일반 PG).
    /// </summary>
    PoolerMode: TPoolerMode;
    /// <summary>
    ///   Lease 발급 직후(모든 SQL 실행 전) 호출 — 세션 컨텍스트 주입용.
    ///     예: Supabase RLS 의 `SET LOCAL request.jwt.claims`.
    ///     콜백 예외 발생 시 lease 즉시 반납하고 raise.
    /// </summary>
    OnAcquired: TAcquireCallback;
    /// <summary>최대 연결 10개, 유휴 폐기 5분, 대여 대기 30초의 기본 설정을 반환한다.</summary>
    class function Default: TConnectionPoolConfig; static;
  end;

  /// <summary>사용 중·유휴·생성 중인 연결 수와 대기 요청 수, 대여·폐기·생성 누계를 담는 레코드.</summary>
  TConnectionPoolStats = record
    InUse: Integer;
    Idle: Integer;
    Creating: Integer;   // 진행 중인 connect (lock 외부)
    Total: Integer;      // InUse + Idle + Creating
    Waiting: Integer;
    AcquireCount: Int64;
    EvictCount: Int64;
    CreateCount: Int64;
  end;

  /// <summary>풀에 속한 연결 하나의 provider, 연결 인터페이스, 유휴 시작 시각을 담는 레코드.</summary>
  TPoolItem = record
    Provider: IDatabaseProvider;
    Connection: IDatabaseConnection;
    IdleStartTicks: Int64;   // GetTickCount64 기준 — wrap-around 회피
  end;

  /// <summary>지정된 데이터베이스의 연결을 재사용하고 마지막 lease 참조 해제 시 연결을 회수하는 풀.</summary>
  TConnectionPool = class
  private
    FConfig: TConnectionPoolConfig;
    FDialect: string;
    FFactory: IDatabaseProviderFactory;
    FIdle: TQueue<TPoolItem>;
    FInUse: TDictionary<IDatabaseProvider, Boolean>;
    // 살아있는 lease(TLeaseImpl) 추적 — destructor 가 각 lease 를 실제 detach(FPool:=nil)
    //   하여, 풀 파괴 후 lease.Destroy 가 이미 해제된 락/세마포어에 접근하지 않게 한다.
    //   (인터페이스 섹션이라 TLeaseImpl 을 직접 못 쓰므로 TObject 로 보관 후 구현부에서 캐스팅)
    FLeases: TList<TObject>;
    FLock: TCriticalSection;
    FPassword: string;
    FSemaphore: TSemaphore;
    FURI: string;
    FAcquireCount: Int64;
    FEvictCount: Int64;
    FCreateCount: Int64;
    FWaiting: Integer;
    FCreating: Integer;        // 진행 중인 CreateItem (lock 외부)
    FLeaseCount: Integer;      // 살아있는 lease 수(destructor 대기용)
    FInFlightReturns: Integer; // GLeaseGuard 하에서 LPool 을 확보하고 ReturnLease 진행 중인 lease 수
                                //   (destructor 가 FSemaphore/FLock 등을 Free 하기 전 0 이 될 때까지 대기)
    FLastEvictTicks: Int64;
    FClosed: Boolean;
    FDisposed: Boolean;        // destructor 진입 표시 — lease 의 FPool dereference 보호용

    function  CreateItem: TPoolItem;
    procedure PreWarm(ACount: Integer);
    procedure EvictExpiredLockedThrottled;
    procedure DestroyItem(var AItem: TPoolItem);
    function  TryTakeIdleLocked(out AItem: TPoolItem): Boolean;
    function  ValidateOrDiscard(var AItem: TPoolItem): Boolean;
    { 앞사람이 세션에 남긴 것을 지운다. 연결이 새것처럼 되지 못하면 예외 }
    procedure RenewItem(const AItem: TPoolItem);
    procedure ResetItem(const AItem: TPoolItem);
    procedure AskWithinPing(const AConnection: IDatabaseConnection; const AAsk: TProc);
    procedure ReturnLease(ALease: TObject);
  public
    constructor Create(const AURI, ADialect, APassword: string; AFactory: IDatabaseProviderFactory; const AConfig: TConnectionPoolConfig);
    destructor Destroy; override;

    /// <summary>
    ///   연결 빌리기. 사용 후 lease 변수에 nil 대입(또는 스코프 벗어남)으로 자동 반납.
    /// </summary>
    function  Acquire: IDbLease; overload;
    /// <summary>지정한 시간 안에 대여 슬롯을 확보해 유휴 연결을 재사용하거나 새 연결을 빌려준다.</summary>
    /// <param name="ATimeoutMs">슬롯 대기 한도(ms). 0=즉시 확인, 음수=무한 대기.</param>
    /// <remarks>주의: 이 한도는 슬롯 대기에만 적용된다. 연결 검증·생성 및 OnAcquired 콜백에는 별도 시간이 걸릴 수 있다.</remarks>
    function  Acquire(ATimeoutMs: Integer): IDbLease; overload;
    /// <summary>
    ///   유휴 연결 전체를 강제로 닫고 비움. in-use 는 영향 없음.
    ///     ARefillToMinIdle=True 면 MinIdle 만큼 재생성.
    /// </summary>
    procedure Drain(ARefillToMinIdle: Boolean = False);
    /// <summary>
    ///   풀을 종료. 이후 Acquire 는 예외. 이미 빌려간 lease 는 반납 시 즉시 폐기.
    /// </summary>
    procedure Close;
    /// <summary>풀의 연결 상태별 개수, 슬롯 대기 요청 수, 대여·폐기·생성 누계를 읽어 반환한다.</summary>
    function  Stats: TConnectionPoolStats;
    /// <summary>이 풀이 그 비밀번호로 만들어졌는지.</summary>
    function  HasPassword(const APassword: string): Boolean;

    /// <summary>풀 생성 시 전달한 연결 수 제한, 대기 시간 등의 설정.</summary>
    property Config: TConnectionPoolConfig read FConfig;
    /// <summary>풀 생성 시 지정한 데이터베이스 dialect 문자열.</summary>
    property Dialect: string read FDialect;
    /// <summary>새 provider 를 생성할 때 팩토리에 전달하는 데이터베이스 접속 URI.</summary>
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
