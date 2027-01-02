/// <summary>
///   Design-time DB components that support the standard Delphi TDataSource/TDataSet pattern.
///     TDBPool       — design-time DSN/configuration settings + delegation to Manager.GetOrCreatePool
///     TDBConnection — acquires a lease of a TDBPool automatically (or a direct URI)
///     TQuery      — TMemoryTable descendant. Runs with SQL + Connection by Active:=True.
///                       The Mapper (TMapper) subproperty supports the 3 modes of the MyBatis mapper (classic SQL /
///                       inline Xml / global StatementId) in one
///   Workflow with 0 lines of user code:
///     1) Drop a TDBPool on the form -> set URI/Dialect/Password
///     2) Drop a TDBConnection -> set Pool
///     3) Drop a TQuery -> set Connection, enter SQL.Lines
///     4) TDataSource → DataSet := SCDbQuery
///     5) TDBGrid → DataSource := DataSource
///     6) SCDbQuery.Active := True
///   Master/Detail: set the master TDataSource in the detail SCDbQuery's MasterSource property ->
///     the field values of the master's current row are bound automatically to the <c>:fieldName</c>
///     placeholders of the detail SQL. The detail is re-run automatically when the master cursor moves.
/// </summary>
unit Data.Sql.Components;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Generics.Collections,
  System.Decimals,
  System.PropertyChecks,
  Data.DB,
  Data.Sql.Drivers,
  Data.Sql.Provider,
  Data.Sql.Manager,
  Data.Sql.Connection.Pool,
  Data.Sql.QueryResult,
  Data.MemoryDataSet,
  Data.RowBatch,
  Data.Sql.MyBatis;
{$ENDREGION}

resourcestring
  SDbConnectionProviderFactoryNotRegistered = 'TDatabase: dialect 에 등록된 provider factory 없음: %s';
  STransactionAlreadyActive = '이미 트랜잭션이 활성입니다(중첩 트랜잭션은 세이브포인트를 사용하십시오)';
  SNoActiveTransaction = '활성 트랜잭션이 없습니다';
  SSchemaFailed = 'TDatabase.Schema 를 실행하지 못했습니다. %s';
  SSchemaTransactionOpen = '새 데이터베이스를 만드는 트랜잭션이 COMMIT 없이 끝났습니다(Schema, OnCreateDatabase)';
  SSchemaFileNotMade = '데이터베이스 파일 "%s" 을(를) 만들지 못했습니다. %s';
  SSchemaFileInUse = '만들던 파일이 아직 열려 있습니다. OnCreateDatabase 에서 연 데이터셋은 그 안에서 닫으십시오';
  SSchemaNotAtDesignTime = '데이터베이스 파일 "%s" 이(가) 없습니다. 이 파일은 프로그램을 실행할 때 Schema 로 만들어집니다';
  SMacroNotFound = '매크로 "%s" 없음';
  SMapperActiveXmlAndStatementIdBothEmpty = 'Mapper.Active=True 인데 Xml/StatementId 둘 다 비어 있습니다';
  SMapperDuplicateStatement = 'statement id "%s" 가 두 번 있습니다';
  SMapperStatementFault = 'statement "%s": %s';
  SDriverUnknown = 'TDatabase: 드라이버 "%s" 이(가) 없습니다. 쓸 수 있는 드라이버: %s. 다른 드라이버는 그 유닛을 uses 에 넣으십시오';
  SMapperStatementIdNotInXml = 'StatementId "%s" 는 Xml 에 없습니다';
  SMacroValueNotSet = '매크로 "%s" 값 미설정';
  SParamNotFound = '파라미터 "%s" 없음';
  SParamValueNotSet = '파라미터 "%s" 값 미설정';
  SValueBeyondField = '%s: 값 %s 의 크기가 %s 의 범위를 넘습니다. %s 를 쓰십시오';
  SFractionInIntegerField = '%s: 값 %s 에 소수가 있어 정수 필드(%s)에 담을 수 없습니다. TFMTBCDField 를 쓰십시오';
  SDigitsLostInSqlite = '%s: 숫자 %s 의 자리가 너무 많아 SQLite 의 숫자로는 그대로 저장되지 않습니다. 먼저 반올림하거나 TEXT 열에 문자열로 저장하십시오';
  SDigitsLostInField = '%s: 값 %s 가 %s 에서는 %s 가 됩니다. TDatabase.EnableBCD 를 켜거나 TFMTBCDField 를 쓰십시오';
  SNumberTooLongForField = '%s: 값 %s 의 숫자가 64자리를 넘어 TFMTBCDField 에 담을 수 없습니다. SQL 에서 round 로 줄이거나 문자열로 바꾸십시오';
  SSetParamListMapperModeOnly = 'SetParamList 는 매퍼 모드 전용입니다(Mapper.Active=True 필요)';
  SQueryBlobNotRead = 'TQuery: %s 컬럼의 BLOB 바이트를 읽지 못했습니다 %s';
  SQueryFetchAllFalseParamBindingNotSupported =
    'TQuery: FetchAll=False 는 파라미터 바인딩 SQL(Params/Macros)을 지원하지 않습니다 — ' +
    'provider QueryResultPaged 가 파라미터 바인딩을 받지 않습니다';
  SMapperStatementIsSelectUseOpen = '매퍼 statement 가 SELECT 입니다 — Open 을 사용하세요';
  SExecSqlConnectionNotSpecified = 'TQuery.ExecSQL: Connection 이 지정되지 않았습니다';
  SParamCountDiffers = 'SQL 의 파라미터는 %d개인데 값은 %d개입니다';
  SExecSqlNoResult = 'TQuery.ExecSQL: 실행 결과가 없습니다';
  SExecSqlFailed = 'TQuery.ExecSQL: 실행 실패: %s';
  SMapperStatementNotSelectUseExecSql = '매퍼 statement 가 SELECT 가 아닙니다 — ExecSQL 을 사용하세요';
  SQueryNoResultSet = 'TQuery: 문장은 실행되었지만 돌려주는 결과 집합이 없습니다(바뀐 행 %d) — ' +
    'insert·update 처럼 결과가 없는 문장은 Open 대신 ExecSQL 로 실행하세요';
  SQueryExecuteFailed = 'TQuery: 쿼리 실행 실패: %s';
  SQueryRefreshFailed = 'TQuery: refresh 실패: %s';
  SFetchMoreCursorInvalidatedByOtherExecution =
    'FetchMore: 부분 페치 커서가 같은 연결의 다른 SQL 실행으로 무효화되었습니다 — ' +
    '재조회(Close/Open)하거나 FetchAll=True 를 사용하세요';
  SFetchMoreConnectionNotSpecified = 'TQuery.FetchMore: Connection 이 지정되지 않았습니다';
  SFetchMoreQueryFailed = 'TQuery.FetchMore: 조회 실패: %s';
  SCachedUpdatesToggleBlockedByPendingChanges =
    '미적용 변경이 있어 CachedUpdates 를 전환할 수 없습니다 — ' +
    'ApplyUpdates/CancelUpdates 를 먼저 수행하십시오';
  SMasterMoveOverUnsentChanges =
    '%s 에 서버로 보내지 않은 변경이 %d건 있어 마스터의 레코드를 떠날 수 없습니다. ' +
    '먼저 ApplyUpdates 로 보내거나 CancelUpdates 로 버리십시오';
  SImmediateFlushConnectionNil = 'DoImmediateFlush: Connection.Connection 이 nil 입니다';
  SApplyUpdatesKeyFieldsNotMatched = '키 열 %s 의 값이 데이터셋에 없어 저장할 행을 찾을 수 없습니다. SELECT 에 그 열을 넣거나 KeyFields 를 고쳐 적으십시오';
  SApplyUpdatesDeltaExecFailed = 'ApplyUpdates: 델타 실행 실패: %s';
  SApplyUpdatesDeltaResultNil = 'ApplyUpdates: 델타 실행 결과가 nil';
  SApplyUpdatesOptimisticConcurrencyConflict = 'ApplyUpdates: 낙관적 동시성 충돌 — WHERE 조건에 매칭된 행이 없습니다(0행 영향)';
  SApplyDeltaConnectionNotSpecified = '델타 적용: Connection 미지정';
  SApplyDeltaTableNameNotSpecified = '저장할 테이블을 알 수 없습니다. TableName 에 테이블 이름을 적으십시오';
  SApplyDeltaKeyFieldsNotSpecified = '%s 에서 기본 키를 찾지 못해 저장할 행을 가릴 수 없습니다. 행 하나를 가리키는 열을 KeyFields 에 적으십시오';
  SApplyDeltaConnectionNil = '델타 적용: Connection.Connection is nil';
  SApplyDeltaSourceNil = 'ApplyDelta: 소스가 nil';
  SDeltaRowGone = '저장할 행이 데이터베이스에 없습니다. 다른 사람이 지웠거나 키를 바꾸었습니다(%s)';
  SDeltaRowChanged = '다른 사람이 먼저 고친 행입니다(%s). %s: 읽을 때 "%s", 지금 "%s"';
  SRefreshRecordConnectionNotSpecified = 'RefreshRecord: Connection 미지정';
  SRefreshRecordTableNameNotSpecified = '다시 읽을 테이블을 알 수 없습니다. TableName 에 테이블 이름을 적으십시오';
  SRefreshRecordKeyFieldsNotSpecified = '%s 에서 기본 키를 찾지 못해 다시 읽을 행을 가릴 수 없습니다. 행 하나를 가리키는 열을 KeyFields 에 적으십시오';
  SRefreshRecordCursorNotOnValidRow = 'RefreshRecord: 커서가 유효한 행을 가리키고 있지 않습니다';
  SRefreshRecordConnectionNil = 'RefreshRecord: Connection.Connection 이 nil 입니다';
  SRefreshRecordKeyFieldNotInSchema = '키 열 %s 의 값이 데이터셋에 없어 다시 읽을 행을 찾을 수 없습니다. SELECT 에 그 열을 넣거나 KeyFields 를 고쳐 적으십시오';
  SRefreshRecordRequeryFailed = 'RefreshRecord: 재조회 실패: %s';
  SRefreshRecordRequeryResultNil = 'RefreshRecord: 재조회 결과가 nil';
  SRefreshRecordRowNoLongerExists = 'RefreshRecord: 행이 더 이상 존재하지 않습니다';
  SDatabaseNothingToOpen = 'TDatabase: DatabaseName 과 URI 가 모두 비어 있습니다';
  STableNameEmpty = 'TTable: TableName 이 비어 있습니다';
  SRowBatchOdbcInTransaction = 'ODBC 연결에서는 이미 시작한 트랜잭션 안에서 여러 행을 함께 저장할 수 없습니다. 이 트랜잭션을 끝낸 뒤 다시 하십시오';
  SRowBatchTransactionHeld = '여러 행을 함께 저장하는 동안에는 트랜잭션을 확정하거나 되돌릴 수 없습니다';
  SRowBatchConnectionClosed = '여러 행을 함께 저장하는 동안 데이터베이스 연결이 닫혔습니다';
  SRowBatchReloadFailed = '데이터베이스의 값을 다시 읽지 못해 저장되었는지 알 수 없습니다. 저장 오류: %s. 다시 읽기 오류: %s';

type
  /// <summary>
  ///   Pool design-time component. Exposes URI/Dialect/Password + pool configuration properties.
  ///     The actual pool is delegated to <c>Manager.GetOrCreatePool</c> at the first Acquire call.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBPool = class(TComponent)
  strict private
    FURI: string;
    FDialect: string;
    FPassword: string;
    FMinIdle: Integer;
    FMaxTotal: Integer;
    FIdleTimeoutMs: Integer;
    FAcquireTimeoutMs: Integer;
    FDestroyWaitMs: Integer;
    FValidateOnAcquire: Boolean;
    FCommandTimeoutMs: Integer;
    FInitSQL: TStrings;
    FPool: TConnectionPool;
    // Captures the key (URI/Dialect) actually used when the pool was created — so that Destroy calls DestroyPool
    //   with the right key regardless of changes to published properties (prevents pool leaks).
    FCreatedURI: string;
    FCreatedDialect: string;

    procedure SetInitSQL(AValue: TStrings);
    function  BuildConfig: TConnectionPoolConfig;
    function  IsDialectStored: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Borrows one lease from the pool. Creates the pool automatically if there is none.
    /// </summary>
    function Acquire: IDbLease;
    /// <summary>
    ///   Pool statistics.
    /// </summary>
    function Stats: TConnectionPoolStats;
  published
    /// <summary>
    ///   Connection string. Pools are shared by the <c>(URI, Dialect)</c> pair, so this value is the pool's key.
    /// </summary>
    /// <remarks>Warning: do not put the password here; use <see cref="Password"/>.</remarks>
    property URI: string read FURI write FURI;
    /// <summary>DBMS kind (<c>'sqlite'</c>, <c>'postgres'</c> etc.). With <see cref="URI"/> it is the pool's
/// key.</summary>
    property Dialect: string read FDialect write FDialect stored IsDialectStored;
    /// <summary>
    ///   Connection password.
    /// </summary>
    /// <remarks>
    ///   Warning: it is published, but a form file is a plain text file — entered in the designer it stays in
    ///   source control as is, so fill it from code or a settings file.
    /// </remarks>
    property Password: string read FPassword write FPassword;
    /// <summary>Minimum number of connections kept even when idle (default 0).</summary>
    property MinIdle: Integer read FMinIdle write FMinIdle default 0;
    /// <summary>Maximum number of connections open at once (default 10). Beyond it, waits until one is
/// returned.</summary>
    property MaxTotal: Integer read FMaxTotal write FMaxTotal default 10;
    /// <summary>
    ///   Time until an idle connection is closed (milliseconds, default 300000 = 5 minutes).
    /// </summary>
    property IdleTimeoutMs: Integer read FIdleTimeoutMs write FIdleTimeoutMs default 300000;
    /// <summary>
    ///   Maximum time <see cref="Acquire"/> waits for a connection (milliseconds, default 30000). An exception is
    ///   raised beyond it.
    /// </summary>
    property AcquireTimeoutMs: Integer read FAcquireTimeoutMs write FAcquireTimeoutMs default 30000;
    /// <summary>Time to wait for connections in use to be returned when the pool is destroyed (milliseconds, default
/// 5000).</summary>
    property DestroyWaitMs: Integer read FDestroyWaitMs write FDestroyWaitMs default 5000;
    /// <summary>
    ///   Whether to check that the connection is alive every time it is lent (default False).
    /// </summary>
    /// <remarks>
    ///   Filters out connections cut by a firewall or DB restart, but costs one more round trip each time — turn it
    ///   on only where disconnections are frequent.
    /// </remarks>
    property ValidateOnAcquire: Boolean read FValidateOnAcquire write FValidateOnAcquire default False;
    /// <summary>
    ///   Maximum time to wait for the answer of one command (milliseconds, default 0 = no limit).
    /// </summary>
    /// <remarks>
    ///   When the connection is open but the server does not answer (device powered off, firewall), the command
    ///   ends with an exception after that time and that connection is discarded. Legitimate long queries are cut
    ///   too, so set it larger than your longest query.
    ///   When rows are read, as with Open or QueryResult, it is not the total time but the time until the next
    ///   row arrives — if rows keep coming, reading them all may take longer. To end by total time, call
    ///   <c>Interrupt</c> from another thread.
    ///   ExecSQL and Execute too: for a statement that returns rows, only SQL Server applies it to the whole
    ///   statement.
    /// </remarks>
    property CommandTimeoutMs: Integer read FCommandTimeoutMs write FCommandTimeoutMs default 0;
    /// <summary>
    ///   SQL to execute every time a connection is newly opened (one per line). Used for session character set,
    ///   time zone settings etc.
    /// </summary>
    /// <remarks>SQL Server also executes it when a used connection is lent again (after clearing the session
    /// settings the previous user changed).</remarks>
    property InitSQL: TStrings read FInitSQL write SetInitSQL;
  end;

  /// <summary>
  ///   Pooling options built into the connection (UniDAC/FireDAC style). Exposed as the Pooling property of
  ///   TDatabase/TDBConnection — specifies pool config without a separate TDBPool component.
  ///   Pools are shared in Manager by (URI, Dialect), so the options of the first connection that opens a URI
  ///   become the pool creation config, and later connections share that pool (same semantics as UniDAC).
  ///   If Enabled=False, MaxPoolSize=1 is forced, so it effectively works as a single connection.
  /// </summary>
  TPoolingOptions = class(TPersistent)
  strict private
    FEnabled: Boolean;
    FMaxPoolSize: Integer;
    FMinPoolSize: Integer;
    FIdleTimeoutMs: Integer;
    FAcquireTimeoutMs: Integer;
    FValidateOnAcquire: Boolean;

    FOnChange: TNotifyEvent;
    procedure Changed;
    procedure SetAcquireTimeoutMs(AValue: Integer);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIdleTimeoutMs(AValue: Integer);
    procedure SetMaxPoolSize(AValue: Integer);
    procedure SetMinPoolSize(AValue: Integer);
    procedure SetValidateOnAcquire(AValue: Boolean);
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts the current options to a TConnectionPoolConfig (starts from Default and overrides).</summary>
    function ToConfig: TConnectionPoolConfig;

    /// <summary>Occurs when an option changes. The place where the owning connection rereads the pool
/// settings.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>Whether pooling is used (default True). If False, works as a single connection (MaxPoolSize=1).</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Maximum pool size (MaxTotal, default 10).</summary>
    property MaxPoolSize: Integer read FMaxPoolSize write SetMaxPoolSize default 10;
    /// <summary>Minimum number of idle connections kept (MinIdle, default 0).</summary>
    property MinPoolSize: Integer read FMinPoolSize write SetMinPoolSize default 0;
    /// <summary>Idle connection expiry time (ms, default 300000=5 minutes).</summary>
    property IdleTimeoutMs: Integer read FIdleTimeoutMs write SetIdleTimeoutMs default 300000;
    /// <summary>Acquire wait limit (ms, default 30000=30 seconds).</summary>
    property AcquireTimeoutMs: Integer read FAcquireTimeoutMs write SetAcquireTimeoutMs default 30000;
    /// <summary>Whether to check connection validity on Acquire (default False).</summary>
    property ValidateOnAcquire: Boolean read FValidateOnAcquire write SetValidateOnAcquire default False;
  end;

  /// <summary>The name of a driver TDatabase opens, a text: see Data.Sql.Drivers, where a unit adds one.</summary>
  TDatabaseDriver = Data.Sql.Drivers.TDatabaseDriver;

const
  dbSQLite = Data.Sql.Drivers.dbSQLite;
  dbPostgreSQL = Data.Sql.Drivers.dbPostgreSQL;
  dbMySQL = Data.Sql.Drivers.dbMySQL;
  dbOracle = Data.Sql.Drivers.dbOracle;
  dbSQLServer = Data.Sql.Drivers.dbSQLServer;
  dbODBC = Data.Sql.Drivers.dbODBC;

/// <summary>The databaseId of a driver in a mapper's <c>databaseId=".."</c> (sqlite, postgresql, mysql, oracle, sqlserver, odbc);
/// '' for a driver that is not registered.</summary>
function DriverDatabaseId(ADriver: TDatabaseDriver): string;

type

  /// <summary>
  ///   Connection component that holds a pool lease.
  ///     If the Pool property is set, acquires a lease from that pool (TDBPool component).
  ///     If Pool is not set, acquires a lease of a pool (shared per URI) from URI/Dialect/Password + the built-in
  ///     Pooling options.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDatabase = class(TComponent)
  strict private
    FActive: Boolean;
    FClientName: string;
    // ClientName changed during a transaction: applied to the connection after it ends.
    FClientNamePending: Boolean;
    FCommandTimeoutMs: Integer;
    // Whether a value has ever been put into CommandTimeoutMs. If so, even 0 is applied to the acquired connection
    //   (lifting the limit the pool set); if not, the value the pool set is left as is.
    FCommandTimeoutAssigned: Boolean;
    // Pool dedicated to this component, used when Pooling.Enabled=False (bypasses the manager's shared pool).
    FDedicatedPool: TConnectionPool;
    FDatabaseName: string;
    FDriver: TDatabaseDriver;
    FLease: IDbLease;
    FParams: TStrings;
    FPassword: string;
    FPort: Integer;
    FServer: string;
    FUserName: string;
    FPool: TDBPool;
    FPooling: TPoolingOptions;
    FSchema: TStrings;
    FOnCreateDatabase: TNotifyEvent;
    { the file a new database is made in, under a name of its own until it is complete; '' otherwise }
    FFileInMaking: string;
    FIsSchemaRunning: Boolean;
    FRaiseOnDecimalLoss: Boolean;
    FIsDecimalLossSet: Boolean;    { set by the program or the form file — if True, also checked when reading }
    FEnableBCD: Boolean;
    // Active value deferred during DFM streaming — actually activated in Loaded after all properties are loaded.
    FStreamedActive: Boolean;
    FURI: string;

    // Connection pinned during an active transaction. If FTxConn is not nil, a transaction is active, and
    //   Connection/Lease return this field first so that every execution in the transaction uses the same physical
    //   connection.
    FTxConn: IDatabaseConnection;
    FTxLease: IDbLease;
    // Commit raised an exception and the rollback was completed too — a following Rollback has nothing to do.
    FTxCommitFailed: Boolean;
    // A query saving several rows together is holding the transaction. If an event handler Commits, only the
    // earlier rows remain.
    FTxHeld: Boolean;
    procedure SetRaiseOnDecimalLoss(AValue: Boolean);
    procedure RollbackOnServer;

    procedure ApplyClientName;
    procedure ApplyCommandTimeout;
    procedure ApplyPendingClientName;
    function  GetCommandTimeoutMs: Integer;
    function  GetDriver: TDatabaseDriver;
    function  IsDriverStored: Boolean;
    procedure SetDriver(const AValue: TDatabaseDriver);
    function  LeaseBroken: Boolean;
    function  PoolConfig: TConnectionPoolConfig;
    procedure ReplaceBrokenLease;
    procedure PoolingChanged(Sender: TObject);
    procedure SetActive(AValue: Boolean);
    procedure SetClientName(const AValue: string);
    procedure SetCommandTimeoutMs(AValue: Integer);
    procedure SetParams(AValue: TStrings);
    procedure SetPool(AValue: TDBPool);
    procedure SetPooling(AValue: TPoolingOptions);
    procedure SetSchema(AValue: TStrings);
    procedure CheckTransactionFree;
    procedure OpenOwnPool(const AURI, ADialect, APassword: string; const AConfig: TConnectionPoolConfig);
    function  MakesDatabase: Boolean;
    procedure RunSchema;
    procedure MakeMissingFile(const AURI, APassword: string);
  private
    { used by the IRowBatch of TCustomQuery. While held, Commit and Rollback raise; closing the connection releases it. }
    property  TransactionHeld: Boolean read FTxHeld write FTxHeld;
  protected
    procedure DoClose; virtual;
    procedure DoOpen; virtual;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    /// <summary>Whether reading a number that does not fit entirely in the field also raises an exception — only when
/// <c>RaiseOnDecimalLoss</c> was turned on explicitly.</summary>
    function RaisesOnReadLoss: Boolean;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Returns the connection to use for queries. Opens it first if it is not open yet.
    /// </summary>
    /// <returns>Connection interface. Its lifetime is managed by reference counting.</returns>
    /// <remarks>
    ///   Warning: during a transaction the same physical connection keeps coming back (prevents the
    ///   transaction from being scattered by different connections from the pool).
    /// </remarks>
    function  Connection: IDatabaseConnection;
    /// <summary>
    ///   Returns a connection (lease) borrowed from the pool. When the references vanish it is returned
    ///   automatically.
    /// </summary>
    /// <returns>Lease interface.</returns>
    function  Lease: IDbLease;

    /// <summary>Opens the connection. Same as <c>Connected := True</c> (does nothing if already open).</summary>
    procedure Open;
    /// <summary>Closes the connection. Same as <c>Connected := False</c>.</summary>
    procedure Close;

    /// <summary>
    ///   Starts a new transaction. Opens the connection first if it is not open (Active:=True).
    ///     After the start and until it ends with <c>Commit</c>/<c>Rollback</c>, <c>Connection</c>/<c>Lease</c>
    ///     return the same physical connection pinned to this transaction (in pool mode, prevents the transaction
    ///     from being scattered by a different connection on each call).
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised if a transaction is already active. Nested transactions are not supported; if needed, use
    ///     savepoints with <c>IDatabaseConnection.BeginSavepoint</c>.
    /// </exception>
    procedure StartTransaction;

    /// <summary>Runs one statement that returns no rows and returns the number of rows it changed, opening the
    /// connection if it is closed.</summary>
    /// <param name="ASQL">As in <c>TQuery.SQL</c>: <c>:name</c> is a parameter.</param>
    /// <param name="AIgnoreErrors">
    ///   True: a statement the server refuses raises nothing, and 0 is returned. For <c>drop table</c> of a table
    ///   that may not be there. A connection that cannot be opened still raises.
    /// </param>
    /// <remarks>
    ///   Warning: inside a transaction PostgreSQL refuses everything after a failed statement until
    ///   <c>Rollback</c>, whether the error was ignored or not.
    ///   <code>Database1.ExecSQL('update goods set price = :p where id = :id', [1200, 7]);</code>
    /// </remarks>
    /// <exception cref="EDatabaseError">The server refused the statement.</exception>
    function ExecSQL(const ASQL: string; AIgnoreErrors: Boolean = False): Int64; overload;
    /// <summary>Runs one statement with the values of its parameters in the order their names first appear, and
    /// returns the number of rows it changed.</summary>
    /// <param name="AParams">One value for each name: a name that is used twice takes one. <c>Null</c> for NULL.</param>
    /// <exception cref="EDatabaseError">The number of values is not that of the names, or the server refused the
    /// statement.</exception>
    function ExecSQL(const ASQL: string; const AParams: array of Variant): Int64; overload;
    /// <summary>Returns the first column of the first row of a SELECT. <c>Null</c> if the value is NULL,
    /// <c>Unassigned</c> if there is no row (<c>VarIsEmpty</c>).</summary>
    /// <remarks><code>var Count: Integer := Database1.ExecSQLScalar('select count(*) from goods');</code></remarks>
    /// <exception cref="EDatabaseError">The server refused the statement.</exception>
    function ExecSQLScalar(const ASQL: string): Variant; overload;
    /// <summary>The same with the values of the parameters, in the order their names first appear.</summary>
    function ExecSQLScalar(const ASQL: string; const AParams: array of Variant): Variant; overload;

    /// <summary>Commits the active transaction and releases the pin.</summary>
    /// <remarks>
    ///   When committing after passing over a failed statement in the transaction, an exception is raised if the
    ///     server rolled the transaction back because of that failure (PostgreSQL on every error, SQL Server on
    ///     conversion errors, deadlocks etc., MySQL on deadlock). Nothing is saved, and after the exception you are
    ///     outside a transaction, so a new one can be started. Calling <c>Rollback</c> next is also fine.
    /// </remarks>
    /// <exception cref="EDatabaseError">Raised if there is no active transaction or it could not commit</exception>
    procedure Commit;

    /// <summary>Rolls back the active transaction and releases the pin.</summary>
    /// <remarks>If the server already rolled back or the connection is lost so that there is nothing to roll back,
    ///   it ends without an exception. The same when called right after <c>Commit</c> raised.</remarks>
    /// <exception cref="EDatabaseError">Raised if there is no active transaction</exception>
    procedure Rollback;

    /// <summary>Returns whether a transaction started with <c>StartTransaction</c> is currently active.</summary>
    /// <returns>True if a transaction is active.</returns>
    function  InTransaction: Boolean;

    /// <summary>The driver's dialect name (<c>TDialects</c>). If there is a URI, follows the URI's scheme.</summary>
    function  Dialect: string;
    /// <summary>
    ///   Connection URI used to open. <c>URI</c> if set; otherwise built from <c>Driver</c>, <c>Server</c>,
    ///   <c>Port</c>, <c>DatabaseName</c>, <c>UserName</c> and <c>Params</c>. The password is not included (ODBC is
    ///   the only exception).
    /// </summary>
    function  ConnectionURI: string;

    /// <summary>Same as <c>Connected</c> (the platform's name).</summary>
    property Active: Boolean read FActive write SetActive;
  published
    /// <summary>
    ///   Setting it to True opens the connection. On failure an exception is raised and the value stays False.
    /// </summary>
    property Connected: Boolean read FActive write SetActive stored False default False;
    /// <summary>
    ///   Name by which the person using this connection can be recognized in the DB server's screens and logs
    ///   (employee number etc.). If empty, <c>program/version@PC</c> shows.
    /// </summary>
    /// <remarks>
    ///   Where it shows: PostgreSQL <c>pg_stat_activity.application_name</c> (up to 63 bytes), Oracle
    ///   <c>V$SESSION.CLIENT_IDENTIFIER</c> (up to 64 bytes; the program name stays separately in <c>MODULE</c>),
    ///   SQL Server <c>sys.dm_exec_sessions.program_name</c>, <c>program_name</c> of MySQL's
    ///   <c>performance_schema.session_connect_attrs</c>. Not applicable to SQLite.
    ///   <para>In PostgreSQL and Oracle, a change while open applies immediately (after the transaction ends if in
    ///   one), and it is cleared when the connection is returned. In SQL Server and MySQL it applies at the next
    ///   open, and it does not apply to the connections of <c>Pool</c>.</para>
    ///   <para>Warning: SQL Server and MySQL create a separate connection pool per name. In a server program where
    ///   several users share connections, do not change it per user; leave it empty. The value is written by the
    ///   client itself, so it cannot be used for permission checks.
    ///   In PostgreSQL, Korean shows as <c>\xed\x99\x8d</c>, so letters and digits such as an employee number are
    ///   better.</para>
    /// </remarks>
    property ClientName: string read FClientName write SetClientName;
    /// <summary>
    ///   Maximum time to wait for the answer of one command (milliseconds, default 0 = no limit).
    /// </summary>
    /// <remarks>
    ///   When the connection is open but the server does not answer (device powered off, firewall), the command
    ///   ends with an exception after that time and that connection is discarded (a new one at the next open).
    ///   Legitimate long queries are cut too, so set it larger than your longest query. Not applicable to SQLite.
    ///   A change while open applies immediately.
    ///   Read while open, it is the value actually applied to the connection in use — if no value was put in, the
    ///   value set by the pool (<c>TDBPool.CommandTimeoutMs</c>, <c>TConnectionPoolConfig.CommandTimeoutMs</c>)
    ///   comes out.
    ///   Putting in 0 also lifts the limit set by the pool while this component uses it (for long jobs). When the
    ///   connection is returned the pool restores its own value, so it does not spread to other borrowers.
    ///   When rows are read, as with Open or QueryResult, it is not the total time but the time until the next
    ///   row arrives — if rows keep coming, reading them all may take longer. To end by total time, call
    ///   <c>Interrupt</c> from another thread.
    ///   ExecSQL and Execute too: for a statement that returns rows, only SQL Server applies it to the whole
    ///   statement.
    /// </remarks>
    property CommandTimeoutMs: Integer read GetCommandTimeoutMs write SetCommandTimeoutMs default 0;
    /// <summary>
    ///   Database. A file path for SQLite, a service name for Oracle, a database name for the rest.
    /// </summary>
    property DatabaseName: string read FDatabaseName write FDatabaseName;
    /// <summary>The driver to open with, by name: dbSQLite (the default), dbPostgreSQL, dbMySQL, dbOracle, dbSQLServer,
    /// dbODBC or one another unit registered. With a <see cref="Pool"/> or a <see cref="URI"/> it reads as the driver
    /// that one names, whatever was set here. EDatabaseError for a name that is not registered; in a form file, when the
    /// database is opened.</summary>
    property Driver: TDatabaseDriver read GetDriver write SetDriver stored IsDriverStored;
    /// <summary>
    ///   Other settings passed to the driver, one <c>name=value</c> per line. E.g. PostgreSQL, MySQL
    ///   <c>sslmode=require</c>; SQL Server, ODBC <c>driver=ODBC Driver 18 for SQL Server</c>,
    ///   <c>trusted_connection=yes</c>. SQLite <c>CreateDatabase=true</c> is for this component: a missing file is made
    ///   with <c>Schema</c>.
    /// </summary>
    property Params: TStrings read FParams write SetParams;
    /// <summary>
    ///   Connection password. For SQLite it is the key that encrypts the file.
    /// </summary>
    /// <remarks>
    ///   SQLite: a missing or empty file is created encrypted from the start. For an unencrypted file, an exception
    ///   is raised at <c>Connected</c> and the file is not changed. With a wrong password the first statement fails
    ///   with "file is not a database".
    ///   <c>journal_mode</c> becomes <c>wal</c> at open if there is no password. With a password, a new file is
    ///   <c>delete</c> and an existing file is not changed (<c>PRAGMA journal_mode = WAL</c> if needed). Large sorts
    ///   and temporary tables are kept in memory instead of unencrypted temporary files. On a 650MB file,
    ///   <c>VACUUM</c> uses about 0.8GB and sorting all rows about 2.6GB.
    ///   If that is too little, <c>PRAGMA temp_store = FILE</c> reverts it, but that file is plain text.
    ///   <c>PRAGMA rekey</c>, which changes the password, applies only to that connection: turn pooling off, run it
    ///   on a connection opened alone, then change this value.
    ///
    ///   Warning: a form file is a plain text file — entered in the designer it stays in source control as is, so
    ///   fill it from code or a settings file.
    /// </remarks>
    property Password: string read FPassword write FPassword;
    /// <summary>Explicit shared pool component. When set, this pool is used instead of the built-in Pooling
/// options.</summary>
    property Pool: TDBPool read FPool write SetPool;
    /// <summary>Built-in pooling options (used when Pool is not set). Configures a per-URI shared pool with
/// Enabled/MaxPoolSize/….</summary>
    property Pooling: TPoolingOptions read FPooling write SetPooling;
    /// <summary>The server's port. 0 means the driver's default port.</summary>
    property Port: Integer read FPort write FPort default 0;
    /// <summary>
    ///   Whether DECIMAL and NUMERIC columns become decimal fields (<c>TFMTBCDField</c>). If off, they are
    ///   <c>TFloatField</c> and digits after 15 significant digits differ.
    /// </summary>
    /// <remarks>
    ///   If on, columns that can exceed 15 digits, and columns or expressions (<c>sum(amount)</c>) whose digit
    ///   count is unknown, become <c>TFMTBCDField</c>. A column that stays within 15 digits, such as
    ///   <c>numeric(12,2)</c>, is exact as Double too, so it remains <c>TFloatField</c>. Read the value with
    ///   <c>AsDecimal</c>.
    ///   <para>Fields created in code or the designer follow that field's type regardless of this setting. It
    ///   applies from the next open.
    ///   The name is the same as <c>EnableBCD</c> of Delphi's ADO datasets. The default and field class differ:
    ///   theirs is on and makes <c>TBCDField</c>, which goes to four decimal places.</para>
    /// </remarks>
    property EnableBCD: Boolean read FEnableBCD write FEnableBCD default False;
    /// <summary>
    ///   Whether to raise an exception (<c>EDecimalLoss</c>) when trying to save a value that exceeds the column's
    ///   decimal places. Default True. If off, the server rounds without telling.
    /// </summary>
    /// <remarks>
    ///   The server saves 12.345 into a <c>numeric(12,2)</c> column as 12.35 without error. Reading that value back
    ///   and calculating makes totals off by 1 won each. If on, an exception reporting the field name, value and
    ///   number of digits is raised the moment a value is put into a field of a dataset using this connection, and
    ///   before <c>ApplyUpdates</c> saves. Round first in the way the program decides: <c>Value.Round(2)</c>.
    ///   <para>Trailing zeros, as in 12.500, are not counted. <c>Double</c> is taken with 15 significant digits:
    ///   0.1 + 0.2 is 0.3.
    ///   Columns with unknown decimal places (real, NUMERIC without digits, result of an expression) and calculated
    ///   fields are not checked.</para>
    ///   <para>If set to <c>True</c> explicitly (including one newly placed in the designer), it is checked on
    ///   reading too. The unset default checks only on save — so that queries that used to open do not stop
    ///   opening. On reading: an exception reporting the field name and value is raised if the digits of a DECIMAL
    ///   or NUMERIC value do not fit entirely in the field.
    ///   Columns and expressions with unknown digits often have endless decimals from division, so they are
    ///   reported only when the value differs within four decimal places.
    ///   With <see cref="EnableBCD"/> on, no numbers are lost.</para>
    ///   <para>It is unknown which column a parameter of <c>ExecSQL</c> goes into, so only those with
    ///   <c>TParam.Precision</c> or <c>NumericScale</c> set are compared with <c>NumericScale</c>. In SQLite,
    ///   decimals that Double cannot hold are reported too.
    ///   Warning: a value computed by the server, as in <c>update t set tax = amount * 0.033</c>, is not caught.
    ///   Write <c>round(..., 0)</c> in the SQL.</para>
    /// </remarks>
    property RaiseOnDecimalLoss: Boolean read FRaiseOnDecimalLoss write SetRaiseOnDecimalLoss stored FIsDecimalLossSet nodefault;
    /// <summary>
    ///   SQL script that makes the tables of a new SQLite database. Opening runs it, and makes the file and its
    ///   folder, when <c>Params</c> has <c>CreateDatabase=true</c> and the file is not there.
    /// </summary>
    /// <remarks>
    ///   Without the option or the script a missing file is made without tables. Not for the other databases.
    ///   Not run for a file that is there, even an empty one: changing the tables of an existing file is up to the
    ///   program. Separate statements with <c>;</c>, triggers included. The file gets its name only after the script
    ///   and <c>OnCreateDatabase</c> are done: when either raises, opening raises and no file is left.
    ///   <c>:memory:</c> runs it at every open, on a database of its own. The form designer makes no file.
    ///   <para>Many rows go in much faster between <c>begin;</c> and <c>commit;</c>.</para>
    ///   Warning: a relative <c>DatabaseName</c> starts from the current folder, which a shortcut may change: another
    ///   folder gets a new, empty database. Set the whole path before opening.
    ///   <code>
    ///     Database1.DatabaseName := TPath.Combine(TPath.GetHomePath, 'Shop\shop.db');
    ///     Database1.Params.Values['CreateDatabase'] := 'true';
    ///     Database1.Schema.Text := 'create table goods(id integer primary key, name text not null);';
    ///     Database1.Open;
    ///   </code>
    /// </remarks>
    property Schema: TStrings read FSchema write SetSchema;
    /// <summary>Server host name or address. Not used by SQLite.</summary>
    property Server: string read FServer write FServer;
    /// <summary>
    ///   Connection URI (<c>postgresql://user@host:5432/db</c> etc.). If filled, opens with this instead of the
    ///   individual properties.
    /// </summary>
    property URI: string read FURI write FURI;
    /// <summary>Connection user.</summary>
    property UserName: string read FUserName write FUserName;
    /// <summary>
    ///   Called once for a new SQLite database, after <c>Schema</c> has run: put the first rows in here. The sender is
    ///   this TDatabase, connected to the new database.
    /// </summary>
    /// <remarks>
    ///   Called only when <c>Schema</c> was run. An exception here makes opening raise it, and no file is left.
    ///   Close the datasets opened here before returning, and end a transaction started here.
    /// </remarks>
    property OnCreateDatabase: TNotifyEvent read FOnCreateDatabase write FOnCreateDatabase;
  end;

  /// <summary>
  ///   Reconcile action specifying how to handle one delta whose application failed during
  ///     ApplyUpdates/ApplyDelta. The <c>OnReconcileError</c> handler returns it in a <c>var</c> parameter.
  /// </summary>
  TReconcileAction = (
    /// <summary>Skips this delta (error count +1). The remaining deltas continue to be applied.</summary>
    raSkip,
    /// <summary>Aborts the whole application — rolls back if the transaction is its own, and reraises the original
/// exception.</summary>
    raAbort,
    /// <summary>Runs the same delta once more. If the retry also fails it is demoted to <c>raSkip</c> (prevents an
/// infinite loop).</summary>
    raRetry,
    /// <summary>Cancels this delta and reverts the corresponding local edit to the original values (equivalent to
/// <c>RevertCurrentRecord</c>). Counted as an error.</summary>
    raCancel,
    /// <summary>
    ///   Re-queries this row from the DB with <c>RefreshRecord</c> and then counts it as an error, the same as
    ///   <c>raSkip</c>. Even if the re-query itself fails (e.g. already deleted), it passes harmlessly.
    /// </summary>
    raRefresh
  );

  /// <summary>Someone else changed or deleted the row to be saved first. The message states the key, the fields and
/// both values.</summary>
  EUpdateConflict = class(EDatabaseError);

  /// <summary>
  ///   Event called when applying a delta fails during ApplyUpdates/ApplyDelta, letting the user decide how to
  ///     handle it (<see cref="TReconcileAction"/>).
  /// </summary>
  /// <param name="ASender">The TQuery that raised the event.</param>
  /// <param name="ADelta">The delta record that failed to apply.</param>
  /// <param name="AError">Cause of the failure (exception message).</param>
  /// <param name="AAction">Action (in: default <c>raSkip</c>, out: the value the handler chose).</param>
  TReconcileErrorEvent = procedure(ASender: TObject; const ADelta: TDeltaRecord; const AError: string; var AAction: TReconcileAction) of object;

  /// <summary>
  ///   Hook with which the user can build the SQL/parameters for one delta directly.
  ///     With AHandled := True, the standard automatic SQL generation is skipped and ASQL/AParams are executed as
  ///     is.
  /// </summary>
  TUpdateRecordEvent = procedure(Sender: TObject; const ADelta: TDeltaRecord; var ASQL: string; var AParams: TArray<TParamValue>; var AHandled: Boolean) of object;

  /// <summary>
  ///   One macro item. Used to substitute the <c>&amp;name</c> token of the SQL text with <c>Value</c> as text
  ///     (for SQL identifiers such as table and column names — see TQuery.Macros).
  /// </summary>
  TMacro = class(TCollectionItem)
  strict private
    FName: string;
    FValue: string;
    procedure SetValue(const AValue: string);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Macro name (without the '&amp;' prefix).</summary>
    property Name: string read FName write FName;
    /// <summary>
    ///   Text to substitute. If empty, <c>EDatabaseError</c> is raised at execution.
    ///   <para>
    ///     Warning: SQL injection warning: unlike parameters (:name), it is inserted into the SQL string as is,
    ///     without escaping or binding. Do not concatenate user input directly — use it only for identifiers
    ///     (table and column names etc.) verified against a whitelist.
    ///   </para>
    /// </summary>
    property Value: string read FValue write SetValue;
  end;

  /// <summary>
  ///   TMacro collection. The type of the TQuery.Macros property.
  /// </summary>
  TMacros = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TMacro;
    procedure SetItem(AIndex: Integer; AValue: TMacro);
  protected
    // Called when an item is added or removed or a Value changes (through Changed of TMacro.SetValue).
    //   Invalidates the Prepare cache of the Owner (TQuery).
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds an empty macro.</summary>
    /// <returns>The added macro.</returns>
    function Add: TMacro;
    /// <summary>Finds a macro by name and returns it (case ignored). nil if there is none.</summary>
    function FindMacro(const AName: string): TMacro;
    /// <summary>Finds a macro by name and returns it (case ignored). Raises if there is none.</summary>
    /// <exception cref="EDatabaseError">Raised if there is no macro of that name</exception>
    function MacroByName(const AName: string): TMacro;

    /// <summary>Accesses a macro by index.</summary>
    property Items[AIndex: Integer]: TMacro read GetItem write SetItem; default;
  end;

  TCustomQuery = class;

  /// <summary>
  ///   Internal cancellation token for the master-detail <c>DetailDelay</c> debounce (private use only).
  ///     The closure queued with delay by <c>TThread.ForceQueue</c> captures this interface with a strong
  ///     reference and survives even after the <c>TQuery</c> is destroyed — the closure checks <c>Cancelled</c>
  ///     first, blocking in advance any access to an already destroyed owner (<c>Owner</c>).
  ///   <para>
  ///     Warning: there is no race between the Cancelled check and the Owner access — issuing the token, updating
  ///     Cancelled and running the closure all happen only on the main thread (the ForceQueue target).
  ///   </para>
  /// </summary>
  IDetailDebounceToken = interface
    ['{E1F5D9B2-6C3A-4D8E-9F1B-2A7C4E5D6F80}']
    /// <summary>Getter of <see cref="Cancelled"/>.</summary>
    function GetCancelled: Boolean;
    /// <summary>Getter of <see cref="Owner"/>.</summary>
    function GetOwner: TCustomQuery;
    /// <summary>Setter of <see cref="Cancelled"/>.</summary>
    procedure SetCancelled(AValue: Boolean);

    /// <summary>The query that issued the token. Do not access it after cancellation.</summary>
    property Owner: TCustomQuery read GetOwner;
    /// <summary>
    ///   If True, the delayed queued refresh is not run. Set before the owner goes away.
    /// </summary>
    property Cancelled: Boolean read GetCancelled write SetCancelled;
  end;

  /// <summary>
  ///   <c>TQuery.Mapper</c> subproperty — opts in to execution driven by the MyBatis mapper.
  ///   <para>
  ///     With <c>Active=False</c> (default) the mapper is ignored and execution uses <c>TQuery</c>'s classic
  ///     <c>SQL</c> + <c>Params</c>. With <c>Active=True</c> it switches to mapper mode, and <c>StatementId</c>
  ///     is always used first as the target designator.
  ///     <list type="bullet">
  ///       <item>Only <c>Xml</c> set (single statement) — leave <c>StatementId</c> empty.</item>
  ///       <item><c>Xml</c> (<c>&lt;mapper&gt;</c> wrapper, several statements) + <c>StatementId</c> —
  ///         selects the target statement within the wrapper by 'namespace.id'.</item>
  ///       <item>Only <c>StatementId</c> set — leave <c>Xml</c> empty; the statement registered in the global
  ///         <see cref="TMyBatisRegistry"/> is looked up.</item>
  ///     </list>
  ///     If both <c>Xml</c> and <c>StatementId</c> are empty (no SQL source at all), an exception is raised at
  ///     execution.
  ///   </para>
  /// </summary>
  /// <remarks>
  ///   Editing (Post/Delete) of a mapper mode dataset is saved not through the mapper statement but through the
  ///     classic path (automatic SQL based on <c>TableName</c>/<c>KeyFields</c>). For mappers with multi-table or
  ///     join results, saving edits may be inaccurate, so use them read-only or provide the save SQL yourself with
  ///     <c>OnUpdateRecord</c>.
  /// </remarks>
  TMapper = class(TPersistent)
  strict private
    FActive: Boolean;
    FOwner: TPersistent;
    FStatementId: string;
    FXml: TStrings;

    FOnChange: TNotifyEvent;
    procedure Changed;
    procedure SetActive(AValue: Boolean);
    procedure SetStatementId(const AValue: string);
    procedure SetXml(AValue: TStrings);
    procedure XmlChanged(ASender: TObject);
  protected
    /// <summary>The query that has this mapper: the way the design-time editor finds the component.</summary>
    function GetOwner: TPersistent; override;
  public
    constructor Create(AOwner: TPersistent = nil);
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>
    ///   Parses the current inline <c>Xml</c> locally and returns the list of registered statement ids.
    ///   For the drop-down candidates of the design-time property editor (Task 9) — returns an empty array if
    ///   parsing fails or <c>Xml</c> is empty (does not raise).
    /// </summary>
    /// <returns>Array of statement ids registered in the inline mapper (one empty string for a single
    /// statement).</returns>
    function StatementIds: TArray<string>;
    /// <summary>
    ///   Checks the mapper XML at build time: parsing, the same id twice, errors revealed by building each
    ///   statement with empty values (missing include, wrong test expression and the like). An empty string if
    ///   there is no problem.
    /// </summary>
    class function CheckXml(const AXml: string): string; static;
    /// <summary>
    ///   Fires when any of the mapper properties (Active/Xml/StatementId) changes. The owning
    ///   <see cref="TQuery"/> subscribes to Unprepare + invalidate the local mapper.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>The query that has this mapper (nil if none): the design-time editor finds the component.</summary>
    property Owner: TPersistent read FOwner;
  published
    /// <summary>
    ///   If True, runs in mapper mode (Xml/StatementId); if False (default), runs classic SQL.
    /// </summary>
    property Active: Boolean read FActive write SetActive default False;
    /// <summary>
    ///   Target statement id. Always used first as the target designator in mapper mode: if the inline <c>Xml</c>
    ///     is a <c>&lt;mapper&gt;</c> wrapper (several statements), one of them is selected by 'namespace.id';
    ///     if only this value is set without <c>Xml</c>, the statement id registered in the global registry is
    ///     looked up. Leave empty for an inline single statement.
    /// </summary>
    property StatementId: string read FStatementId write SetStatementId;
    /// <summary>
    ///   Inline mapper XML. When set, it is parsed locally to this component and used instead of the global
    ///     registry. For a single statement leave <c>StatementId</c> empty; for a <c>&lt;mapper&gt;</c> wrapper
    ///     (several statements), select the target statement with <c>StatementId</c> (both may be set).
    /// </summary>
    property Xml: TStrings read FXml write SetXml;
  end;

  /// <summary>
  ///   TMemoryTable descendant. Runs with SQL + Connection when Active:=True.
  ///     Master/Detail support: when a master TDataSource is set in the MasterSource property, the
  ///     <c>:fieldName</c> placeholders are bound automatically to the fields of the master's current row.
  ///     Editable (CanModify=True): TClientDataSet-style Delta tracking + applied to the DB with ApplyUpdates.
  ///     The Mapper (TMapper) subproperty supports opt-in execution in the 3 MyBatis mapper modes.
  /// </summary>
  TCustomQuery = class(TCustomMemoryDataSet)
  strict private
  type
    TDeltaOutcome = (doFailed, doSaved, doCancelled);
    TDeltaDone = record
      Outcome: TDeltaOutcome;
      KeyIndex: Integer;         // position of the server-numbered key (-1 = none)
      KeyValue: Variant;
      Given: TArray<TPair<Integer, Variant>>;   // values the server put into the columns left out of INSERT
    end;
    // what was learned by sending one INSERT
    TInsertedRow = record
      KeyFound: Boolean;                        // KeyValue was received (even if NULL)
      KeyValue: Variant;
      LeftOut: TArray<Integer>;                 // columns left out of INSERT for the server to fill
      Returned: TArray<Integer>;                // those among them that INSERT returned
      Values: TArray<TPair<Integer, Variant>>;  // the returned values (NULL and the key are left out)
    end;
  strict private
    FDeltaSource: TCustomMemoryDataSet;   // the source while ApplyDelta is saving
    type
      TColumnDecimals = record
        FieldName: string;
        Decimals: Integer;
        RoundedDigits: Integer;
      end;
  strict private
    FDescription: string;
    // Guard that blocks write-through reentry of DoImmediateFlush while ApplyUpdates/follow-up tasks
    //   (ApplyDelta/RefreshRecord) manipulate the engine internally.
    FApplying: Boolean;
    // In cached mode (True), deltas accumulate and are applied together with ApplyUpdates; in immediate mode
    //   (False, default), write-through on every Post/Delete. Toggles LogChanges along with it.
    FCachedUpdates: Boolean;
    FBatchDatabase: TDatabase;   // connection holding the transaction while several rows are saved together
    FBatchOwnsTransaction: Boolean;
    FRereading: Boolean;   // while RereadRows is running — rereads even with unsent changes
    FConnection: TDatabase;
    // Among the columns the last query gave, those whose decimal places are known. Moved to ColumnDecimals after the
    // fields are created.
    FDecimalColumns: TArray<TColumnDecimals>;
    // The database names of the table and columns to save. FNamesKey is the connection and TableName these were
    // found for.
    FNamesKey: string;
    FStoredTable: string;
    FStoredColumns: TArray<string>;
    FColumnsRead: Boolean;
    FStoredParts: TArray<string>;
    // primary key of that table, used when KeyFields is empty
    FStoredKey: TArray<string>;
    FKeyRead: Boolean;
    // columns the server numbers. FNumberedKnown: asked and found out
    FNumberedColumns: TArray<string>;
    FNumberedRead: Boolean;
    FNumberedKnown: Boolean;
    // columns that became NULL when left out of INSERT: they have no default, so they are not asked again
    FPlainColumns: TArray<string>;
    // Columns read after saving: reading them again does not fail. So from the next row on INSERT returns them
    // directly
    FGivenColumns: TArray<string>;
    // Columns where the value INSERT returned matched the stored value. It differs in a table where a trigger changes
    // it after saving (FReturnsOther)
    FReturnedColumns: TArray<string>;
    FReturnsOther: Boolean;
    FFetchDefaults: Boolean;
    FMasterSource: TDataSource;
    FMasterKey: string;          // Values taken from the master when the current rows were read. Empty means not tied to the master
    FMasterKeyChanged: Boolean;  // Could not follow the master because of unsent changes — read once they are sent or discarded
    // DetailDelay debounce generation counter — incremented on each master change. The delayed queued closure
    //   compares FDetailGen at execution time with its captured generation and re-queries only for the latest
    //   request.
    FDetailDelay: Integer;
    FDetailGen: Integer;
    // DetailDelay debounce cancellation token. Created lazily at the first re-query request with FDetailDelay > 0,
    //   and invalidated with Cancelled:=True in the destructor (the closure holds its own strong reference, so it
    //   survives).
    FDetailToken: IDetailDebounceToken;
    // When FetchAll=False, whether the server cursor is exhausted (no more rows to get with FetchMore).
    //   True if FetchAll=True or not opened yet (what is loaded = the whole of the server).
    FAllFetched: Boolean;
    // If True (default), Open loads the whole result at once. If False, QueryResultPaged loads only the first batch of
    //   FetchRows rows, and the rest is taken with FetchMore.
    FFetchAll: Boolean;
    // Batch row count of QueryResultPaged/FetchMore (when the ACount=0 default is used) when FetchAll=False.
    //   0 (default) is passed to the provider as is and means "no limit" (all the rest).
    FFetchRows: Integer;
    // Whether the partial fetch (FetchAll=False, AllFetched=False) cursor was invalidated by another SQL execution on
    //   the same connection. MySQL/PostgreSQL/ODBC/Oracle close the paging cursor on entering QueryResult, so it
    //   is set to True right before a self-caused execution (immediate mode Post/Delete, ExecSQL, RefreshRecord,
    //   ApplyUpdates) so that a later FetchMore reports with an exception instead of truncating silently. Reset
    //   to False in Open/Close/Refresh.
    FPartialCursorInvalidated: Boolean;
    // Integration of the 3 MyBatis mapper modes. FMapper is the design-time subproperty (TPersistent), FMapperLocal
    //   the local engine that lazily parsed the inline Xml (invalidated with FreeAndNil on Xml/SQL change).
    //   FLastStmtKind is the statement kind looked up right before mapper mode execution (for the Task 7
    //   consistency check — this task only sets it).
    FMapper: TMapper;
    FMapperLocal: TMyBatis;
    FLastStmtKind: TMyBatisStmtKind;
    FMacros: TMacros;
    // Own DataLink for subscribing to changes of the master TDataSource. It does not hijack the master's
    //   OnDataChange, so the user's handler is preserved.
    FMasterLink: TDataLink;
    FKeyFields: string;
    FParamCheck: Boolean;
    // Store of list parameters for foreach IN clauses (SetParamList). Mapper mode only, and kept after Close (reused
    //   on re-query — same convention as Params). The SetParamList overloads convert items to TParamValue for
    //   storage, so BuildMyBatisParams passes them straight to SetListValues.
    FParamLists: TDictionary<string, TArray<TParamValue>>;
    FParams: TParams;
    FPrepared: Boolean;
    // The SQL cached by Prepare (macros already substituted) and the list of ':name' parameter names extracted from
    // that SQL.
    FPreparedNames: TArray<string>;
    FPreparedSql: string;
    FRowsAffected: Integer;
    FSQL: TStrings;
    FSQLInsert: TStrings;
    FSQLUpdate: TStrings;
    FSQLDelete: TStrings;
    FTableName: string;

    FOnReconcileError: TReconcileErrorEvent;
    FOnUpdateRecord: TUpdateRecordEvent;

    procedure SetCachedUpdates(AValue: Boolean);
    procedure SetConnection(AValue: TDatabase);
    procedure SetSQL(AValue: TStrings);
    procedure SetMasterSource(AValue: TDataSource);
    { SQL and the values of its parameters, closed }
    procedure TakeStatement(const ASQL: string; const AParams: array of Variant);
    procedure SetSQLInsert(AValue: TStrings);
    procedure SetSQLUpdate(AValue: TStrings);
    procedure SetSQLDelete(AValue: TStrings);
    { the statement of ASQL for a changed row (a changed one's :Field and :OLD_Field bound): '' none given }
    function CustomModifySQL(ASQL: TStrings; const ADelta: TDeltaRecord; var AParams: TArray<TParamValue>): string;
    procedure SetMacros(AValue: TMacros);
    procedure SetMapper(AValue: TMapper);
    // Subscription to FMapper property changes. Unprepare + invalidate the local mapper + regenerate parameters.
    procedure MapperChanged(ASender: TObject);
    // Ensures the local mapper (FMapperLocal) that lazily parses the inline Xml. Raises if Xml is empty.
    procedure EnsureLocalMapper;
    // Determines the target engine/statement id of mapper mode (3 branches: inline Xml single/wrapper/global
    //   registry). Single decision logic shared by BuildExecutionSQL and PeekMapperKind — raises if both Xml and
    //   StatementId are empty (no SQL source at all).
    procedure ResolveMapper(out AMb: TMyBatis; out AStmtId: string);
    // In mapper mode, looks up the kind of the target statement before execution (for the consistency check on
    //   entering Open/ExecSQL, Task 7). It goes through ResolveMapper so it may trigger EnsureLocalMapper, but
    //   thanks to the FMapperLocal lazy cache it does not reparse if already loaded.
    function  PeekMapperKind: TMyBatisStmtKind;
    // Builds the SQL for classic SQL + Params execution (the former body of BuildExecutionSQL). The path with the
    // mapper disabled.
    function  BuildClassicSQL(out AParams: TArray<TParamValue>): string;
    // Bridges the current FParams (+master/detail fields) to MyBatis parameters (the caller frees).
    function  BuildMyBatisParams: TMyBatisParams;
    procedure SetParamCheck(AValue: Boolean);
    procedure SetParams(AValue: TParams);
    procedure SQLChanged(Sender: TObject);
    // When ParamCheck=True, reparses the SQL text and regenerates Params (parameters with the same name keep their
    //   values).
    //   Warning: based on the SQL source before macro substitution (BuildExecutionSQL is based on the SQL after
    //   substitution — see the doc below).
    procedure RebuildParams;
    // Reparses the SQL text and regenerates the Macros collection (macros with the same name keep their Value).
    //   Same merge pattern as RebuildParams — also based on the SQL source.
    procedure RebuildMacros;
    // Substitutes the '&name' macros of the SQL with Macros.Value as text (no substitution inside literals or
    //   comments; shares the same scanner as ExtractSqlNames). For the SQL injection warning see the
    //   documentation of the public Macros/TMacro.Value properties.
    function  ApplyMacros(const ASQL: string): string;
    // SQL execution -> TQueryResult (the caller frees). Raises if Connection.Connection is nil.
    { AWantsRows = False: ExecSQL, which only asks for the number of changed rows }
    function  ExecuteSQLToResult(AWantsRows: Boolean = True): TQueryResult;
    procedure ApplyColumnDecimals;
    // RaiseOnDecimalLoss: after field values to save (delta) and ExecSQL parameters are sent, the server rounds them
    // silently. An EDecimalLoss for one it would round. A Double that misses a number of the column only by the error of
    // its arithmetic becomes that number (FloatToColumn).
    procedure CheckSavedNumber(const AFieldName: string; var AValue: Variant);
    procedure CheckSentNumbers(var AParams: TArray<TParamValue>);
    // When FetchAll=False, queries only the first batch with QueryResultPaged -> TQueryResult (the caller frees).
    //   Raises if there are binding parameters from Params/Macros (the provider's QueryResultPaged does not take
    //   parameter binding — SCDatabaseProvider.pas:460).
    function  ExecutePagedSQLToResult: TQueryResult;
    // Cleans up the implicit paging cursor of this connection ("1 cursor per connection" rule). Safe even if there is
    //   no Connection or it is already closed (idempotent call).
    procedure CloseServerCursor;
    // Called right before executing other SQL on the same connection while a partial fetch cursor is alive. 4 of 5
    //   engines (MySQL/PostgreSQL/ODBC/Oracle) destroy the cursor on entering QueryResult, so here the cursor is
    //   cleaned up explicitly (idempotent) and FPartialCursorInvalidated is set so that the next FetchMore reports
    //   with an exception instead of truncating silently. Does nothing if not a partial fetch.
    procedure InvalidatePartialCursor;
    // Parses the rows of the QueryResult by the current FSchema and loads them (does not set the schema).
    procedure AppendRowsFromQueryResult(AQR: TQueryResult);
    // If it is an INSERT (susInserted), there is a generated key to collect and the dialect supports RETURNING
    //   (Oracle), the generated key is collected together with the INSERT through ExecuteBound + an OUT parameter
    //   (no separate SELECT). In that case AGenKeyFound=True/AGenKeyValue=the collected value. Otherwise
    //   (non-Oracle/no target) the existing AConn.QueryResult path runs as is and AGenKeyFound=False — the caller
    //   performs the existing TryFetchLastInsertId fallback as before (no regression).
    procedure ExecuteOneDelta(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
      const AKeyFields: TArray<string>; out AInserted: TInsertedRow);
    // Finds by key and reads the values the server put into the columns left out of INSERT. Even if it cannot read
    // them, the save has happened.
    //   AKeyIndex/AKeyValue is the key just received (-1 = none).
    function  ReadGiven(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AKeyFields: TArray<string>;
      const AInserted: TInsertedRow; AKeyIndex: Integer; const AKeyValue: Variant; AInTransaction: Boolean): TArray<TPair<Integer, Variant>>;
    // among the columns left out of INSERT, those whose values must be known after saving
    function  WantedColumns(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>; const ALeftOut: TArray<Integer>): TArray<Integer>;
    // whether INSERT can be made to return all of AWanted
    function  CanReturn(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AWanted: TArray<Integer>): Boolean;
    // result cell -> the value of that column of the delta
    function  GivenDef(AIndex: Integer): TMemoryFieldDef;
    function  GivenValue(AQR: TQueryResult; ACol, AIndex: Integer): Variant;
    function  ReadGivenRow(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const ARow: TArray<Variant>;
      const AKeyFields: TArray<string>; const AShown: TArray<Integer>; var AFound: TArray<TPair<Integer, Variant>>): Boolean;
    // Array of the current schema column names (for delta FieldNames). Its indexes align with the row Variant arrays.
    function  SchemaFieldNames: TArray<string>;
    // Deep copy of the row Variant arrays. A nil row (original of insert/new value of delete) gives an empty array.
    function  CopyRowValues(const ARow: TMemoryRow): TArray<Variant>;
    // Parses KeyFields (comma/semicolon separated) into an array of trimmed names. For the WHERE clause of
    // ExecuteOneDelta.
    function  ParseKeyFields: TArray<string>;
    function  HasOwnKeyFields: Boolean;
    // Columns that find the row to save: KeyFields, or if empty the primary key of TableName. The primary key is
    //   asked only once, at the first save.
    //   An empty array if there is none — it is not guessed from a unique index.
    function  SaveKeys(AConn: IDatabaseConnection; ADialect: ISQLDialect): TArray<string>;
    procedure RaiseNoKey(ATableText, AKeyText: PResStringRec);
    // If the row to add has empty columns, asks once for the columns the server numbers. Called before the saving
    // statement.
    procedure ReadNumberedColumns(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AKeyFields: TArray<string>);
    function  IsNumbered(const AName: string): Boolean;
    // Changes TableName and field names to the names in the database and quotes them. Oracle and PostgreSQL are case
    //   sensitive for quoted names, so quoting them as written would make 'goods', which worked in SQL, a
    //   nonexistent table in Oracle.
    procedure CheckNamesKey(ADialect: ISQLDialect);
    procedure ReadStoredColumns(AConn: IDatabaseConnection; ADialect: ISQLDialect);
    function  SavedColumnName(AConn: IDatabaseConnection; ADialect: ISQLDialect; const AName: string): string;
    function  SavedColumn(AConn: IDatabaseConnection; ADialect: ISQLDialect; const AName: string): string;
    // savepoint used when saving inside the program's transaction
    function  OpenDeltaPoint(const AConn: IDatabaseConnection): Boolean;
    procedure ReleaseDeltaPoint(const AConn: IDatabaseConnection);
    procedure UndoToDeltaPoint(const AConn: IDatabaseConnection);
    // Common body of ApplyUpdates/ApplyDelta. Wraps the delta array in a transaction (when its own) and applies it to
    //   the DB, handling the reconcile actions (raSkip/Abort/Retry/Cancel/Refresh). Return value = number of
    //   errors. Reraises on raAbort/fatal exception. Merge/Refresh post-processing is the caller's job.
    //   With AAllowLocalRevert=True, raCancel reverts its own local edit (the ApplyUpdates path).
    //   ADone is what happened to each delta — all doFailed if rolled back. ADelta is from ASource.
    function  ApplyDeltaRecords(ASource: TCustomMemoryDataSet; const ADelta: TDeltaRecords; AMaxErrors: Integer;
      out ADone: TArray<TDeltaDone>): Integer;
    // Field type of the delta — this query's field, otherwise that of the dataset that gave the delta (the query may
    // be closed)
    function  DeltaFieldType(const AName: string): TFieldType;
    // one value into a parameter of that type
    function  DeltaParam(const AName: string; const AValue: Variant; AType: TFieldType): TParamValue;
    // WHERE clause that finds the row by key. Raises if the key field is not in the delta.
    function  DeltaKeyWhere(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AValues: TArray<Variant>;
      const AKeyFields: TArray<string>; out AParams: TArray<TParamValue>): string;
    // key to use in error text — 'id=7'
    function  DeltaKeyText(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): string;
    // Checks that the current values of the row to save are the same as when read (UpdateMode). EUpdateConflict if
    // different or absent.
    procedure CheckRowUnchanged(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
      const AKeyFields: TArray<string>);
    // When UPDATE says 0 rows — EUpdateConflict if the row really does not exist.
    procedure CheckRowExists(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
      const AKeyFields: TArray<string>);
    // Finds its own local row position by ADelta's key value and moves the cursor (shared by raCancel/raRefresh).
    //   False if the key value cannot be determined from the delta or it is not Active.
    function  LocateDeltaRow(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): Boolean;
    // raCancel: finds by key value its own local edit corresponding to the failed delta and reverts it with
    // RevertCurrentRecord.
    procedure RevertDeltaLocal(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>);
    // raRefresh: finds by key value its own local row corresponding to the failed delta and re-queries it from the DB
    //   with RefreshRecord. If the re-query itself fails (e.g. already deleted), it only logs and passes
    //   harmlessly.
    procedure RefreshDeltaLocal(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>);
    // Empty columns to leave out of INSERT for the server to fill: a sole key, columns the server numbers, ftAutoInc
    //   fields.
    //   The first is the column that receives the new value.
    function  GeneratedIndexes(ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): TArray<Integer>;
    // the first of GeneratedIndexes. -1 if none.
    function  FindGeneratedKeyIndex(ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): Integer;
    // Whether the number LastInsertIdSQL returns is the value of this column. The default of a text key (uuid) is not
    // that number.
    function  TakesLastInsertId(const AName: string): Boolean;
    // Queries dialect.LastInsertIdSQL and returns it as Int64. False if the dialect does not support it ('')/the
    //   query fails/NULL.
    //   In PostgreSQL a failed query breaks the transaction, so if AInTransaction it is wrapped in a savepoint.
    function  TryFetchLastInsertId(AConn: IDatabaseConnection; ADialect: ISQLDialect; AInTransaction: Boolean;
      out AId: Int64): Boolean;
    function  IsMacrosStored: Boolean;
    function  IsParamsStored: Boolean;
    function  GetParamCount: Integer;
  private
    /// <summary>
    ///   Entry point of the detail re-query that <c>TQueryMasterLink</c> calls when the master TDataSource cursor
    ///     changes (only for <c>TQueryMasterLink</c> of the same unit — not an external public API). With
    ///     <c>DetailDelay</c>=0 (default) it calls <c>Refresh</c> immediately.
    ///   <para>
    ///     With <c>DetailDelay</c> &gt; 0 it delays the re-query by <c>DetailDelay</c> ms with
    ///     <c>TThread.ForceQueue</c> — even if the master moves several times meanwhile, the generation counter
    ///     (<c>FDetailGen</c>) comparison re-queries only once for the last move and skips the intermediate
    ///     states.
    ///     If this component is destroyed during the delay, it is invalidated with the cancellation token and
    ///     becomes a safe no-op.
    ///   </para>
    /// </summary>
    procedure RequeryDetail;
    { the values to take from the master's current record, as text — compared to see whether the master must be reread }
    function  CurrentMasterKey: string;
    procedure FollowMaster;
    procedure CatchUpWithMaster;
    { comes before the master leaves the record. Raises if there are unsent changes }
    procedure MasterLeaving;
    { Same as Refresh but reads even with unsent changes — only for the cleanup after ApplyUpdates }
    procedure RereadRows;
  protected
    /// <summary>Whether the engine is one where a failed statement breaks the whole transaction (PostgreSQL):
/// skippable application is wrapped in a savepoint per row.</summary>
    function  GuardsDeltaRows: Boolean; virtual;

    /// <summary>
    ///   <c>TableName</c> as put into SQL. The name exactly as written if it exists; otherwise each dot-separated
    ///   part is read as if written in SQL, and each part is quoted (<c>TActualNames.Stored</c>). What was found
    ///   once is remembered.
    /// </summary>
    function  SavedTable(AConn: IDatabaseConnection; ADialect: ISQLDialect): string;
    /// <summary>Discards the name <c>SavedTable</c> remembered.</summary>
    procedure ForgetStoredNames;
    /// <summary>Makes reopening ask the primary key again too. Opening itself does not ask.</summary>
    procedure DoBeforeOpen; override;

    /// <summary>
    ///   Immediate mode write-through hook. Called right before the engine changes a row; it builds the
    ///   corresponding delta and fires it immediately with <c>ExecuteOneDelta</c> (INSERT/UPDATE/DELETE). On
    ///   failure the exception is propagated to stop the engine change (the edit state is kept). In cached mode
    ///   (<c>FCachedUpdates</c>), with no connection, or on reentry (<c>FApplying</c>) it returns without doing
    ///   anything.
    /// </summary>
    function  HasUnsentChanges: Boolean; override;
    { IRowBatch — in immediate mode, groups in a transaction. Inside a transaction the program started, groups with a savepoint and leaves the commit to the program. }
    function  RowBatchError: string; override;
    function  RowBatchStores: Boolean; override;
    procedure BeginRowBatch; override;
    procedure CheckRowBatch; override;
    procedure CommitRowBatch; override;
    procedure RollbackRowBatch; override;
    procedure DoImmediateFlush(AKind: TRowChangeKind; ARawRowIdx: Integer;
      const AOldRow: TMemoryRow; var ANewRow: TMemoryRow); override;
    /// <summary>
    ///   Assembles the SQL right before execution and builds the array of parameters to bind. If Macros are set,
    ///     the <c>&amp;name</c> tokens are first substituted as text (<c>ApplyMacros</c>), and the <c>:name</c>
    ///     parameter names are then extracted from the result — a case where a macro produces a new <c>:name</c>
    ///     is handled naturally too. In the Prepared state, the SQL and name list cached by Prepare are reused
    ///     (no reparsing).
    ///   <para>
    ///     Warning: this has a different basis from <c>RebuildParams</c> (regenerating the design-time Params
    ///     collection). RebuildParams parses the SQL source before macro substitution — so that the Params
    ///     collection is filled at design time even if a macro has no value yet (empty Value).
    ///   </para>
    /// </summary>
    /// <param name="AParams">Array of parameter values to bind for execution (out).</param>
    /// <returns>SQL text for execution with macro substitution done.</returns>
    /// <exception cref="EDatabaseError">Raised when the Value of a macro appearing in the SQL is empty or a
    /// parameter value is not set</exception>
    function  BuildExecutionSQL(out AParams: TArray<TParamValue>): string; virtual;
    procedure InternalClose; override;
    procedure SetActive(AValue: Boolean); override;
    procedure InternalOpen; override;
    procedure InternalRefresh; override;
    procedure LoadFromQueryResult(AQR: TQueryResult);
    function  ChecksDecimalLoss: Boolean; override;
    { ENoResultSet if the statement given to Open returned no result set }
    procedure RequireResultSet(AQR: TQueryResult);
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    /// <summary>Words describing what this dataset is. Does not affect data; the data module designer's search looks
/// at it along with the name.</summary>
    property Description: string read FDescription write FDescription;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Applies the changes of BuildDelta to the DB. On success calls <c>MergeChangeLog</c> automatically, on
    ///     partial failure <c>Refresh</c> (re-query from the DB). A no-op (returns 0) in immediate (write-through)
    ///     mode.
    ///   <para>
    ///     AMaxErrors=-1 (default): stops immediately at the first error (rollback if its own transaction) and
    ///     raises an exception.
    ///     0 or more: allows up to that many errors and asks with <c>OnReconcileError</c> how to handle each.
    ///   </para>
    ///   <para>
    ///     Called inside a user transaction (<c>StartTransaction</c>), it joins that transaction. On failure only
    ///     the rows this call saved are rolled back to a savepoint and an exception is raised, and the
    ///     transaction stays open. The user calls <c>Commit</c> and <c>Rollback</c>. Warning: in a database
    ///     without savepoints (ODBC) the earlier rows remain, so you must <c>Rollback</c>.
    ///   </para>
    ///   <para>
    ///     Warning: when it succeeds while joined to a user transaction (<c>TDBConnection.StartTransaction</c>),
    ///     the in-memory change log is merged immediately (<c>MergeChangeLog</c>) — if the user then
    ///     <c>Rollback</c>s, the DB goes back but memory stays merged and the delta is lost, so it cannot be
    ///     reapplied. If you called <c>ApplyUpdates</c> inside a user transaction, be sure to <c>Commit</c>, or
    ///     <c>Rollback</c> and then re-query with <c>Refresh</c>.
    ///   </para>
    /// </summary>
    /// <param name="AMaxErrors">
    ///   Allowed error limit. -1=stop at the first error, 0 or more=handle up to that many with OnReconcileError.
    ///   Warning: -1 means something different in <c>TMemoryTable.ApplyUpdates(-1)</c> and Delphi (save only the rows
    ///   that work, without limit).
    /// </param>
    /// <returns>Number of errors that occurred (0 means all succeeded).</returns>
    /// <exception cref="EDatabaseError">Raised when Connection/TableName/KeyFields is not set, or raAbort/a fatal
    /// error occurred</exception>
    function ApplyUpdates(AMaxErrors: Integer = -1): Integer;
    /// <summary>
    ///   Applies the change delta (<c>BuildDelta</c>) accumulated in an external dataset
    ///     (<paramref name="ASource"/>) to this query's table (<c>TableName</c>) — the briefcase scenario
    ///     (consuming offline edits). It follows the same transaction wrapping, nesting and reconcile rules as
    ///     <c>ApplyUpdates</c>, differing only in that the delta comes from the source rather than itself. Only
    ///     saved rows are removed from the source's change log, and server-numbered keys go into the source's
    ///     rows. Rows that could not be saved stay as changes in the source and can be sent again.
    ///   <para>
    ///     The <c>FieldNames</c> of the source delta must match the column names of this query's table, and key
    ///     columns are identified by this query's <c>KeyFields</c>. The field types of values are bound by this
    ///     query's field definitions if it is open, otherwise by the source's. <c>raCancel</c> returns that row
    ///     of the source to its original values.
    ///     <c>raRefresh</c> is the same as <c>raSkip</c>.
    ///   </para>
    ///   <para>
    ///     Rows someone else changed first are detected according to the source's <c>UpdateMode</c> and reported
    ///     with <see cref="EUpdateConflict"/>.
    ///   </para>
    ///   <para>
    ///     Called inside a user transaction it is the same as <c>ApplyUpdates</c> — on failure it rolls back to a
    ///     savepoint.
    ///   </para>
    /// </summary>
    /// <param name="ASource">Source dataset that provides the change delta. Raises if nil.</param>
    /// <param name="AMaxErrors">Allowed error limit. -1 (default)=stop at the first error, 0 or more=handle up to
    /// that many with OnReconcileError.</param>
    /// <returns>Number of errors that occurred (0 means everything succeeded).</returns>
    /// <exception cref="EDatabaseError">Raised when ASource is nil or Connection/TableName/KeyFields is not
    /// set</exception>
    function ApplyDelta(ASource: TCustomMemoryDataSet; AMaxErrors: Integer = -1): Integer; override;
    /// <summary>
    ///   Re-SELECTs from the DB only the one row at the current cursor position by the <c>KeyFields</c> condition
    ///   and updates it immediately (<c>SELECT * FROM TableName WHERE …</c>). Unlike <c>InternalRefresh</c> (full
    ///   re-query) only this one row is targeted, and the result is matched to the current schema by column name.
    ///   It is not recorded in change tracking (delta) — a pure refresh.
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised when Connection/TableName/KeyFields is not set, the cursor does not point to a valid row, the
    ///   query fails, or the row no longer exists in the DB (deleted).
    /// </exception>
    procedure RefreshRecord;
    procedure CancelUpdates; override;
    /// <summary>True if CachedUpdates.</summary>
    function CanSaveUpdates: Boolean; override;
    /// <summary>Same as ApplyUpdates.</summary>
    procedure SaveUpdates; override;
    /// <summary>
    ///   The classic execution surface that immediately executes non-SELECT SQL (INSERT/UPDATE/DELETE etc.).
    ///     Use <c>Open</c>/<c>Active</c> for a SELECT that opens a result set — <c>ExecSQL</c> returns no result
    ///     set and only leaves the affected row count in <c>RowsAffected</c>. If the dataset is open, it is
    ///     <c>Close</c>d before execution (prevents executing in the result set state, classic TQuery convention).
    /// </summary>
    /// <remarks>
    ///   Warning: SQL Server executes a statement with parameters like a procedure. <c>#</c> temporary tables
    ///   created inside it (<c>select ... into #t where x = :a</c>) and <c>SET</c>, <c>USE</c> disappear without
    ///   error when the statement ends. Create the temporary table first with a statement without parameters and
    ///   fill it with <c>insert into #t select ... where x = :a</c>.
    /// </remarks>
    /// <exception cref="EDatabaseError">Raised when Connection is not set or SQL execution fails</exception>
    procedure ExecSQL; overload;
    /// <summary>Puts the statement into <c>SQL</c>, runs it and returns <c>RowsAffected</c>.</summary>
    function ExecSQL(const ASQL: string): Int64; overload;
    /// <summary>The same with the values of the parameters, in the order their names first appear.</summary>
    /// <exception cref="EDatabaseError">The number of values is not that of the names, or the server refused the
    /// statement.</exception>
    function ExecSQL(const ASQL: string; const AParams: array of Variant): Int64; overload;
    /// <summary>Opens the SELECT in <c>SQL</c>.</summary>
    procedure Open; overload;
    /// <summary>Puts the SELECT into <c>SQL</c> and opens it, closing what was open.</summary>
    procedure Open(const ASQL: string); overload;
    /// <summary>The same with the values of the parameters, in the order their names first appear.</summary>
    /// <exception cref="EDatabaseError">The number of values is not that of the names, or the server refused the
    /// statement.</exception>
    procedure Open(const ASQL: string; const AParams: array of Variant); overload;

    /// <summary>
    ///   Visits loaded records from First to Eof with data controls disabled. On success the cursor returns
    ///   to First. A nil callback does nothing. The callback must leave the dataset open and not move its cursor.
    ///   Use FetchMore explicitly to load additional pages.
    /// </summary>
    procedure ForEach(const AVisit: TProc);
    /// <summary>
    ///   Gets the next batch from the server cursor of a partially loaded result set opened with
    ///     <c>FetchAll=False</c> and appends it after the current rows. If <c>AllFetched</c> is already True,
    ///     does nothing and returns 0.
    ///   <para>
    ///     Loading is not treated as a delta (change history) — even with <c>CachedUpdates=True</c> (cached
    ///     mode), rows added by this method are not part of <c>ChangeCount</c>/<c>BuildDelta</c>.
    ///   </para>
    ///   <para>
    ///     Warning: if during a partial load this query itself executed other SQL on the same <c>Connection</c>
    ///     (immediate mode Post/Delete, <c>ExecSQL</c>, <c>RefreshRecord</c>, <c>ApplyUpdates</c>), the server
    ///     cursor has been destroyed, so the next <c>FetchMore</c> raises <see cref="EDatabaseError"/> instead of
    ///     truncating silently — re-query (<c>Close</c>/<c>Open</c>) or use <c>FetchAll=True</c>. See the
    ///     documentation of the <c>FetchAll</c> property for details.
    ///   </para>
    /// </summary>
    /// <param name="ACount">Maximum number of rows to get. 0 (default) is passed to the provider as is and means
    ///   "no limit" (all the rest).</param>
    /// <returns>Number of newly loaded rows. 0 means the server cursor is exhausted, and <c>AllFetched</c> is True
    /// afterwards.</returns>
    /// <exception cref="EDatabaseError">Raised when Connection is not set or the query fails, or when the partial
    ///   fetch cursor was invalidated by another SQL execution on the same connection</exception>
    function FetchMore(ACount: Integer = 0): Integer;
    /// <summary>
    ///   Whether the server cursor of a result set opened with <c>FetchAll=False</c> is exhausted so there are no
    ///     more rows to get with <c>FetchMore</c>. Always True with <c>FetchAll=True</c> (default) or when not
    ///     yet opened (what is loaded is the whole).
    ///   <para>
    ///     Warning: <c>Eof</c> is only the cursor position relative to the rows loaded so far and is
    ///     separate from whether the server cursor is exhausted — during a partial load, the state
    ///     <c>Eof=True</c> with <c>AllFetched=False</c> (reached the last loaded row but there is more on the
    ///     server) occurs normally.
    ///   </para>
    /// </summary>
    /// <returns>True if the server cursor is exhausted and there are no more rows to get.</returns>
    function AllFetched: Boolean;
    /// <summary>
    ///   Finds a parameter by name and returns it. nil if there is none.
    /// </summary>
    /// <param name="AName">Parameter name (without the ':' prefix).</param>
    /// <returns>The TParam of that name, or nil.</returns>
    function FindParam(const AName: string): TParam;
    /// <summary>
    ///   Finds a macro by name and returns it (case ignored). Raises if there is none.
    /// </summary>
    /// <param name="AName">Macro name (without the '&amp;' prefix).</param>
    /// <returns>The TMacro of that name.</returns>
    /// <exception cref="EDatabaseError">Raised if there is no macro of that name</exception>
    function MacroByName(const AName: string): TMacro;
    /// <summary>
    ///   Finds a parameter by name and returns it. Raises if there is none.
    /// </summary>
    /// <param name="AName">Parameter name (without the ':' prefix).</param>
    /// <returns>The TParam of that name.</returns>
    /// <exception cref="EDatabaseError">Raised if there is no parameter of that name</exception>
    function ParamByName(const AName: string): TParam;
    /// <summary>
    ///   List parameter for mapper mode (<c>Mapper.Active=True</c>) only. Registers as a string array the list of
    ///     values that the <c>&lt;foreach collection="AName"&gt;</c> clause iterates. It is kept after
    ///     <c>Close</c> and reused on re-query (same convention as <c>Params</c>) — call
    ///     <c>ClearParamLists</c> to clear explicitly.
    /// </summary>
    /// <param name="AName">Collection key matching the <c>collection</c> attribute of foreach.</param>
    /// <param name="AValues">Array of string values bound in order.</param>
    /// <exception cref="EDatabaseError">Raised when called with <c>Mapper.Active=False</c> (classic
    /// mode)</exception>
    procedure SetParamList(const AName: string; const AValues: TArray<string>); overload;
    /// <summary>
    ///   Integer overload of <see cref="SetParamList"/>. Takes the value array as Int64.
    /// </summary>
    /// <param name="AName">Collection key matching the <c>collection</c> attribute of foreach.</param>
    /// <param name="AValues">Array of integer values bound in order.</param>
    /// <exception cref="EDatabaseError">Raised when called with <c>Mapper.Active=False</c> (classic
    /// mode)</exception>
    procedure SetParamList(const AName: string; const AValues: TArray<Int64>); overload;
    /// <summary>
    ///   Removes all list parameters registered with <c>SetParamList</c>.
    /// </summary>
    procedure ClearParamLists;
    /// <summary>
    ///   Caches the current SQL (macros substituted) and the parameter name list so that macro substitution and
    ///     parameter parsing are not repeated on each later execution (Open/ExecSQL). Does nothing if already
    ///     Prepared (safe to call again).
    ///   <para>
    ///     If the SQL text changes or the Macros collection changes (item added or removed, or Value changed), it
    ///     is <c>Unprepare</c>d automatically and the cache is invalidated.
    ///   </para>
    /// </summary>
    /// <exception cref="EDatabaseError">Raised when the Value of a macro appearing in the SQL is empty</exception>
    procedure Prepare;
    /// <summary>
    ///   Discards the SQL and parameter name list cached by Prepare and returns Prepared to False.
    ///     Later executions parse SQL/Macros again. Called automatically internally on SQL or Macros change.
    /// </summary>
    procedure Unprepare;

    /// <summary>
    ///   Whether the SQL and parameter name list are cached by Prepare. Returns to False automatically when SQL or
    ///     Macros change.
    /// </summary>
    property Prepared: Boolean read FPrepared;
    /// <summary>
    ///   Number of rows affected by the most recent <c>ExecSQL</c> (INSERT/UPDATE/DELETE). Meaningless for a
    ///     SELECT result set opened with <c>Open</c> (not updated).
    /// </summary>
    /// <remarks>
    ///   If one INSERT, UPDATE, DELETE or MERGE was executed, it is the number of rows that statement changed.
    ///   Rows changed by triggers are not included. With several statements or a procedure call it is the number
    ///   the server reports, so it varies with triggers or <c>SET NOCOUNT ON</c>.
    ///   A statement that only reads rows (SELECT, SHOW, FETCH etc.) gives -1 in every DB. A statement with
    ///   <c>RETURNING</c> gives the number of changed rows; <c>SELECT ... INTO</c> and <c>CREATE TABLE ... AS</c>
    ///   give the number the server reports (rows put into the new table).
    ///   Warning: MySQL does not count rows updated to the same values.
    /// </remarks>
    property RowsAffected: Integer read FRowsAffected;
  public
    /// <summary>Field display names (in Korean) — <c>field name=Korean name</c>. Moved to DisplayLabel on
/// open.</summary>
    property FieldLabels;
    property Active default False;
    /// <summary>
    ///   Edit application mode. If <c>False</c> (default, immediate/write-through mode), the corresponding SQL
    ///   (INSERT/UPDATE/DELETE) is fired immediately **right before** Post/Delete is applied to the engine — it
    ///   is applied to memory only if the DB succeeds, and on failure the exception propagates and the edit state
    ///   is kept. Change tracking (<c>LogChanges</c>) is off in this mode, so <c>ChangeCount</c> is always 0, no
    ///   delta remains and <c>ApplyUpdates</c> is a no-op (returns 0).
    ///   <para>
    ///     Spec §5.3 describes a successful Post/Delete in immediate mode as a "single-row Merge", but this
    ///     implementation turns tracking off entirely (<c>LogChanges=False</c>), so there is no journal/delta to
    ///     merge — the observable contract (ChangeCount always 0, no leftover delta) is equivalent and simpler.
    ///   </para>
    ///   <para>
    ///     Warning: immediate mode Post/Delete inside a user transaction runs in that transaction —
    ///     on <c>Rollback</c> the DB goes back but the memory rows remain, so resynchronize with <c>Refresh</c>.
    ///   </para>
    ///   <para>
    ///     Warning: a Post that changes only PK fields has no SET clause for UPDATE, so no SQL is executed
    ///     (only memory changes — editing the PK is not supported).
    ///   </para>
    ///   <para>
    ///     If <c>True</c> (cached mode), edits accumulate as deltas and are applied together inside a transaction
    ///     with <c>ApplyUpdates</c> (TClientDataSet style). <c>LogChanges</c> is on then.
    ///   </para>
    ///   Switching the mode while there are unapplied deltas (<c>UpdatesPending</c>) raises
    ///   <see cref="EDatabaseError"/> — first settle them with <c>ApplyUpdates</c>/<c>CancelUpdates</c>.
    ///   <c>Refresh</c> is the same: it leaves the rows as they are and raises.
    /// </summary>
    /// <remarks>
    ///   For a detail linked to a master, the master cannot move to another record while there are unsent changes
    ///   (exception). If the master changes by a route that cannot be blocked (the master's Refresh, saving with a
    ///   changed link field value, moving inside DisableControls), the rows are not discarded but kept, and
    ///   reread after ApplyUpdates or CancelUpdates.
    ///   Warning: <c>Close</c> and reopening with changed SQL discard unsent changes without asking. Check before
    ///   closing:
    ///   <code>
    ///   procedure TOrderForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    ///   begin
    ///     if OrderQuery.State in dsEditModes then
    ///       OrderQuery.Post;
    ///
    ///     if OrderQuery.UpdatesPending then
    ///       OrderQuery.ApplyUpdates;
    ///   end;
    ///   </code>
    /// </remarks>
    property CachedUpdates: Boolean read FCachedUpdates write SetCachedUpdates default False;
    /// <summary>Whether, after saving, the default values the database put into fields given no value are read into
/// the row. Default True.</summary>
    /// <remarks>
    ///   In PostgreSQL, SQLite, MariaDB 10.5 or later and Oracle, <c>INSERT</c> returns them together, so no
    ///   statement is added (from the third row on). In SQL Server and MySQL one more <c>SELECT</c> goes out per
    ///   new row. For an import that inserts many rows and does not look at them again, set it to False. Then that
    ///   field of the row looks empty. Key fields and new numbers are read even when False.
    /// </remarks>
    property FetchDefaults: Boolean read FFetchDefaults write FFetchDefaults default True;
    /// <summary>The database this query uses. It cannot be opened if not set.</summary>
    property Database: TDatabase read FConnection write SetConnection;
    /// <summary>
    ///   Master TDataSource — when set, the detail refreshes automatically on master changes.
    /// </summary>
    property MasterSource: TDataSource read FMasterSource write SetMasterSource;
    /// <summary>
    ///   Debounce delay (ms) of the detail re-query on master cursor movement. 0 (default) re-queries immediately
    ///     each time the master moves. Greater than 0, even with several moves in a short time, it waits the given
    ///     ms after the last move and re-queries only once from the final state (intermediate states are
    ///     skipped).
    /// </summary>
    property DetailDelay: Integer read FDetailDelay write FDetailDelay default 0;
    /// <summary>
    ///   If True (default), Open loads the whole result at once (current behavior, unchanged). If False, the
    ///     provider's paged cursor is used: Open loads only the first batch of <c>FetchRows</c> rows, and the rest
    ///     is taken with <c>FetchMore</c>/<c>AllFetched</c>.
    ///   <para>
    ///     Warning: during a partial load (<c>AllFetched=False</c>), <c>IndexFieldNames</c>/<c>Filter</c> apply
    ///     only to the rows loaded so far — rows not yet fetched from the server do not appear in sort or
    ///     filter results. If you need sorting or filtering over all the data, repeat <c>FetchMore</c> until
    ///     <c>AllFetched</c> is True or use <c>FetchAll=True</c>.
    ///   </para>
    ///   <para>
    ///     Warning: during a partial load (<c>AllFetched=False</c>), every SQL executed on the same
    ///     <c>Connection</c> (physical connection) closes the server paging cursor — because the provider keeps
    ///     only one cursor per connection. This includes this query's own immediate mode Post/Delete
    ///     (write-through), <c>ExecSQL</c>, <c>RefreshRecord</c>, <c>ApplyUpdates</c>, and even opening another
    ///     partially loading query on the same connection.
    ///   </para>
    ///   <para>
    ///     Warning: the self-caused cases (the executions above by this query itself) are reported by the next
    ///     <c>FetchMore</c> call with <see cref="EDatabaseError"/> — an explicit exception instead of silent data
    ///     truncation (quietly returning 0 and wrongly promoting to <c>AllFetched=True</c>). However, executions
    ///     by other components (other <c>TQuery</c> sharing the same connection etc.) cannot be detected by
    ///     this query, so <c>FetchMore</c> may quietly give 0/<c>AllFetched=True</c> — do not share the same
    ///     connection with other executions until the partial fetch is finished (or use <c>FetchAll=True</c>).
    ///   </para>
    ///   <para>
    ///     In cached mode (<c>CachedUpdates=True</c>), Post/Delete do not hit the DB immediately and only
    ///     accumulate deltas, so the cursor is not closed even during a partial fetch — it combines naturally with
    ///     partial fetching (apply the changes together with <c>ApplyUpdates</c> after <c>AllFetched=True</c>).
    ///   </para>
    ///   <para>
    ///     Warning: SQL with binding parameters from <c>Params</c>/<c>Macros</c> does not support
    ///     <c>FetchAll=False</c> (the provider's paged query does not take parameter binding) —
    ///     <see cref="EDatabaseError"/> is raised on Open.
    ///   </para>
    /// </summary>
    property FetchAll: Boolean read FFetchAll write FFetchAll default True;
    /// <summary>
    ///   Batch row count of the first batch of Open and of <c>FetchMore</c> called with <c>ACount=0</c> when
    ///     <c>FetchAll=False</c>. 0 (default) is passed to the provider as is and means "no limit" (all the rest
    ///     at once) — to really load in batches, specify a positive number. Ignored if <c>FetchAll=True</c>.
    /// </summary>
    property FetchRows: Integer read FFetchRows write FFetchRows default 0;
    /// <summary>
    ///   Names of the columns that find the row to save (separated by commas or semicolons). If left empty, the
    ///     primary key of <c>TableName</c> is asked of the database at the first save and used, and this property
    ///     stays empty.
    ///   <para>
    ///     For a table without a primary key, update, delete and <c>ApplyUpdates</c> raise before saving. A unique
    ///     index is not used instead, so write here the columns that identify one row. Views and synonyms must
    ///     also have them written.
    ///   </para>
    /// </summary>
    property KeyFields: string read FKeyFields write FKeyFields;
    /// <summary>
    ///   Macro collection for substituting SQL text. The <c>&amp;name</c> tokens in the SQL are substituted with
    ///     Value as text (only for identifiers such as table and column names). When the SQL text changes, the
    ///     <c>&amp;name</c> tokens are reparsed automatically and the collection is regenerated (macros with the
    ///     same name keep their Value).
    ///   <para>
    ///     Warning: SQL injection warning: a macro Value is not escaped or bound like a parameter (:name); it is
    ///     inserted into the SQL string as is. Do not connect user input (form text etc.) directly to a macro
    ///     Value — use it only for identifiers (table and column names) verified against a whitelist.
    ///   </para>
    /// </summary>
    property Macros: TMacros read FMacros write SetMacros stored IsMacrosStored;
    /// <summary>
    ///   MyBatis mapper subproperty. With <c>Mapper.Active=True</c>, SQL is built from the inline
    ///     <c>Mapper.Xml</c> and/or the global <c>Mapper.StatementId</c> and executed (see <see cref="TMapper"/>
    ///     for how <c>Mapper.StatementId</c> combines). The default (<c>Active=False</c>) is classic
    ///     <c>SQL</c> + <c>Params</c> execution.
    /// </summary>
    property Mapper: TMapper read FMapper write SetMapper;
    /// <summary>
    ///   If True (default), ':name' placeholders are parsed and Params regenerated automatically each time the SQL
    ///     text changes (parameters with the same name keep their values, vanished names are removed). If False,
    ///     managed manually.
    /// </summary>
    property ParamCheck: Boolean read FParamCheck write SetParamCheck default True;
    /// <summary>
    ///   SQL execution parameters. With ParamCheck=True (default) they are regenerated automatically when the SQL
    ///   text changes.
    /// </summary>
    property Params: TParams read FParams write SetParams stored IsParamsStored;
    /// <summary>Number of parameters — <c>Params.Count</c> (the name in Delphi's <c>TQuery</c> and
/// <c>TFDQuery</c>).</summary>
    property ParamCount: Integer read GetParamCount;
    /// <summary>
    ///   SQL statement to execute. It may be written over several lines.
    /// </summary>
    /// <remarks>
    ///   If <c>ParamCheck</c> is True (default), <c>Params</c> is rebuilt each time this value changes —
    ///   parameter values put in beforehand are lost, so put the SQL in first and then fill the values.
    /// </remarks>
    property SQL: TStrings read FSQL write SetSQL;
    /// <summary>
    ///   Statement that puts an added row into the DB (if none, built from TableName). Values are received as
    ///   <c>:FieldName</c>.
    ///   E.g. <c>INSERT INTO orders (id, total) VALUES (:id, :total)</c>
    /// </summary>
    property SQLInsert: TStrings read FSQLInsert write SetSQLInsert;
    /// <summary>
    ///   Statement that applies an edited row to the DB (if none, built from TableName and KeyFields). New values
    ///   are received as <c>:FieldName</c>, values before the edit as <c>:OLD_FieldName</c>.
    ///   E.g. <c>UPDATE orders SET total = :total WHERE id = :OLD_id</c>
    /// </summary>
    property SQLUpdate: TStrings read FSQLUpdate write SetSQLUpdate;
    /// <summary>
    ///   Statement that deletes a deleted row from the DB (if none, built from TableName and KeyFields). Values of
    ///   the deleted row are <c>:OLD_FieldName</c>.
    ///   E.g. <c>DELETE FROM orders WHERE id = :OLD_id</c>
    /// </summary>
    property SQLDelete: TStrings read FSQLDelete write SetSQLDelete;
    /// <summary>
    ///   Table name ApplyUpdates uses. If not set, calling ApplyUpdates raises. Write it as you write it in SQL:
    ///   <c>goods</c>, <c>dbo.goods</c>, <c>sales..goods</c>, <c>[order details]</c>, <c>"Goods"</c>.
    /// </summary>
    property TableName: string read FTableName write FTableName;

    /// <summary>
    ///   Called when applying a delta fails — the user decides how to handle it.
    /// </summary>
    property OnReconcileError: TReconcileErrorEvent read FOnReconcileError write FOnReconcileError;
    /// <summary>
    ///   Called for each delta — the user can provide the SQL/parameters directly.
    /// </summary>
    property OnUpdateRecord: TUpdateRecordEvent read FOnUpdateRecord write FOnUpdateRecord;
  end;

  /// <summary>
  ///   A statement that returns no result set (insert, update etc.) was <c>Open</c>ed. The statement has already
  ///   been executed.
  /// </summary>
  ENoResultSet = class(EDatabaseError);

  /// <summary>
  ///   SQL query dataset. Set <c>Database</c> and <c>SQL</c>, then <c>Open</c> (query) or <c>ExecSQL</c>
  ///     (execute). The same for any DBMS — <c>TDatabase</c> picks the driver.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TQuery = class(TCustomQuery)
  published
    property Active;
    property CachedUpdates;
    /// <summary>Condition a record must satisfy. Checked on Post, before sending to the server.</summary>
    property Constraints;
    property Database;
    property MasterSource;
    property Description;
    property DetailDelay;
    property FetchAll;
    property FetchDefaults;
    property FetchRows;
    property FieldLabels;
    property Filter;
    property Filtered;
    property KeyFields;
    property Macros;
    property Mapper;
    property ParamCheck;
    property Params;
    property SQL;
    property SQLInsert;
    property SQLUpdate;
    property SQLDelete;
    property TableName;
    property UpdateMode default upWhereKeyOnly;
    property AfterCancel;
    property AfterClose;
    property AfterDelete;
    property AfterEdit;
    property AfterInsert;
    property AfterOpen;
    property AfterPost;
    property AfterRefresh;
    property AfterScroll;
    property BeforeCancel;
    property BeforeClose;
    property BeforeDelete;
    property BeforeEdit;
    property BeforeInsert;
    property BeforeOpen;
    property BeforePost;
    property BeforeRefresh;
    property BeforeScroll;
    property OnCalcFields;
    property OnDeleteError;
    property OnEditError;
    property OnFilterRecord;
    property OnNewRecord;
    property OnPostError;
    property OnReconcileError;
    property OnUpdateRecord;
  end;

  /// <summary>
  ///   Dataset that opens one whole table. Just set <c>Database</c> and <c>TableName</c> — the SQL is built on
  ///     open with the DBMS's quoting rules. Edits are applied by finding the row by the table's primary key. If
  ///     there is no primary key or you want to find by other columns, write them in <c>KeyFields</c>.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTable = class(TCustomQuery)
  protected
    procedure DoBeforeOpen; override;
  published
    property Active;
    property CachedUpdates;
    /// <summary>Condition a record must satisfy. Checked on Post, before sending to the server.</summary>
    property Constraints;
    property Database;
    property MasterSource;
    property Description;
    property DetailDelay;
    property FetchAll;
    property FetchDefaults;
    property FetchRows;
    property FieldLabels;
    property Filter;
    property Filtered;
    property KeyFields;
    property TableName;
    property UpdateMode default upWhereKeyOnly;
    property AfterCancel;
    property AfterClose;
    property AfterDelete;
    property AfterEdit;
    property AfterInsert;
    property AfterOpen;
    property AfterPost;
    property AfterRefresh;
    property AfterScroll;
    property BeforeCancel;
    property BeforeClose;
    property BeforeDelete;
    property BeforeEdit;
    property BeforeInsert;
    property BeforeOpen;
    property BeforePost;
    property BeforeRefresh;
    property BeforeScroll;
    property OnCalcFields;
    property OnDeleteError;
    property OnEditError;
    property OnFilterRecord;
    property OnNewRecord;
    property OnPostError;
    property OnReconcileError;
    property OnUpdateRecord;
  end;

var
  /// <summary>Set by the SQL design package: the folder a design's relative file names start from, '' unknown.
  ///   A SQLite database opened at design time is looked for there, not in the IDE's current folder.</summary>
  DesignDatabaseFolder: function(AComponent: TComponent): string;
  /// <summary>False in a design host that only checks or draws form files (lumidesign): no connection and no query of a
  /// form opens there, whatever the form file says. True in the IDE, which shows the data.</summary>
  DesignOpensData: Boolean = True;

implementation

{$REGION 'uses'}
uses
{$IFDEF UNIX}
  BaseUnix,
{$ENDIF}
  System.IOUtils,
  System.StrUtils,
  System.RegularExpressions,
  System.Log,
  Data.Sql.Connection.Common,
  System.Lang,
  Data.FmtBcd,
  Data.Sql.Connection.Base,
  Data.Sql.Numbers,
  Data.Sql.ActualNames,
  Data.Sql.BlobLazy,
  { the drivers: each one registers its factory, so TDatabase.Driver opens any of them }
  Data.Sql.SQLite.Provider,
  Data.Sql.SQLite.Connection,
  Data.Sql.SQLite.Types,
  Data.Sql.SQLite.Api,
  Data.Sql.PostgreSQL.Provider,
  Data.Sql.MySQL.Provider,
  Data.Sql.Oracle.Provider,
  Data.Sql.SQLServer.Provider,
  Data.Sql.Odbc.Provider;
{$ENDREGION}

function DriverDatabaseId(ADriver: TDatabaseDriver): string;
begin
  var Info: TDatabaseDriverInfo;
  FindDatabaseDriver(ADriver, Info);
  Result := Info.DatabaseId;
end;

type
  /// <summary>
  ///   IDetailDebounceToken 구현체. FOwner 는 소유 TQuery 로의 비참조카운트 역참조 —
  ///     소유자 소멸 시 Cancelled 만 True 로 세팅되고 이 토큰 자체는(클로저가 강참조를
  ///     들고 있는 한) 계속 생존한다.
  /// </summary>
  TDetailDebounceToken = class(TInterfacedObject, IDetailDebounceToken)
  strict private
    FCancelled: Boolean;
    FOwner: TCustomQuery;
    function  GetCancelled: Boolean;
    function  GetOwner: TCustomQuery;
    procedure SetCancelled(AValue: Boolean);
  public
    constructor Create(AOwner: TCustomQuery);
  end;

constructor TDetailDebounceToken.Create(AOwner: TCustomQuery);
begin
  inherited Create;

  FOwner := AOwner;
end;

function TDetailDebounceToken.GetCancelled: Boolean;
begin
  Result := FCancelled;
end;

function TDetailDebounceToken.GetOwner: TCustomQuery;
begin
  Result := FOwner;
end;

procedure TDetailDebounceToken.SetCancelled(AValue: Boolean);
begin
  FCancelled := AValue;
end;

type
  /// <summary>
  ///   master TDataSource 의 활성/현재행 변화를 detail(TQuery)에 전달하는 링크.
  ///   master 의 OnDataChange 이벤트를 덮어쓰지 않아 사용자 핸들러가 보존된다.
  /// </summary>
  TQueryMasterLink = class(TDataLink)
  strict private
    FQuery: TCustomQuery;
    procedure DoMasterChange;
  protected
    procedure ActiveChanged; override;
    procedure RecordChanged(Field: TField); override;
    procedure DataSetLeaving; override;
  public
    constructor Create(AQuery: TCustomQuery);
  end;

constructor TQueryMasterLink.Create(AQuery: TCustomQuery);
begin
  inherited Create;

  FQuery := AQuery;
end;

procedure TQueryMasterLink.DoMasterChange;
begin
  // master 커서 이동/활성 변화 → detail 재조회(즉시 또는 DetailDelay 디바운스).
  //   detail 이 활성이고 링크가 유효할 때만.
  if (FQuery <> nil) and FQuery.Active and Self.Active then
  begin
    FQuery.RequeryDetail;
  end;
end;

procedure TQueryMasterLink.ActiveChanged;
begin
  DoMasterChange;
end;

procedure TQueryMasterLink.DataSetLeaving;
begin
  if (FQuery <> nil) and Self.Active then
  begin
    FQuery.MasterLeaving;
  end;
end;

procedure TQueryMasterLink.RecordChanged(Field: TField);
begin
  DoMasterChange;
end;

{$REGION 'helpers — column kind → TFieldType'}

function DeclTypeToFieldType(const ADeclType: string;
  out AFieldSize: Integer): TFieldType;
var
  LT: string;
begin
  AFieldSize := 0;
  LT := UpperCase(Trim(ADeclType));
  if (LT = 'INT') or (LT = 'INTEGER') or (LT = 'SMALLINT') or (LT = 'TINYINT') or (LT.StartsWith('INT(')) then
    Result := ftInteger
  else
  if (LT = 'BIGINT') or (LT = 'INT8') or LT.StartsWith('BIGINT') then
    Result := ftLargeint
  else
  if (LT = 'BOOL') or (LT = 'BOOLEAN') or (LT = 'BIT') then
    Result := ftBoolean
  else
  { Oracle: 소수 자리가 없는 NUMBER(p) 는 정수(우리 bigint 가 number(19)), 소수가 있으면 실수.
    주의: 자릿수 없는 NUMBER(count(*)·sum·식)는 실수로 둔다 — 값에 따라 타입을 고르면 같은 조회의 필드 타입이
      날마다 달라진다. 소수 없는 값은 AsLargeInt 로 읽힌다. 2^53 을 넘는 합계는 정밀도를 잃으니 그런 열은
      cast(... as number(19)) 로 쓴다. }
  { NUMBER(19) 까지만 정수(우리 bigint) — 그보다 긴 것은 Int64 에 안 들어가니 실수로 받는다 }
  if LT.StartsWith('NUMBER(') and not LT.Contains(',')
    and (StrToIntDef(Copy(LT, 8, Length(LT) - 8), 99) <= 19) then
    Result := ftLargeint
  else
  if (LT = 'NUMBER') or LT.StartsWith('NUMBER(') or (LT = 'BINARY_FLOAT') or (LT = 'BINARY_DOUBLE') then
    Result := ftFloat
  else
  if (LT = 'REAL') or (LT = 'FLOAT') or (LT = 'DOUBLE') or (LT = 'NUMERIC') or (LT = 'DECIMAL') or LT.StartsWith('NUMERIC') or LT.StartsWith('DECIMAL') or LT.StartsWith('DOUBLE') or LT.StartsWith('FLOAT') then
    Result := ftFloat
  else
  if (LT = 'DATE') then
    Result := ftDate
  else
  if (LT = 'TIME') then
    Result := ftTime
  else
  if (LT = 'DATETIME') or (LT = 'TIMESTAMP') or LT.StartsWith('TIMESTAMP') then
    Result := ftDateTime
  else
  if LT.Contains('BLOB') or (LT = 'BYTEA') or LT.StartsWith('VARBINARY') then
    Result := ftBlob
  else
  begin
    Result := ftString;
    AFieldSize := 255;   // 기본 string 크기
  end;
end;

{ 디자이너나 코드로 만들어 둔 숫자 필드가 있으면 그 필드의 타입으로 담는다. 필드는 제 타입의 버퍼로 읽고 쓴다: NUMERIC 열을
  실수로 담고 TBCDField 로 읽으면 -1.25 가 -461506371814791.5776 이 되고, TFMTBCDField 로 고친 값은 틀린 수로 저장됐다. }
function StoredTypeFor(AField: TField; AType: TFieldType): TFieldType;
const
  Whole = [ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftByte, ftShortint, ftLongWord];
  Stored = [ftSmallint, ftInteger, ftLargeint, ftFloat, ftCurrency, ftBCD, ftFMTBcd, ftSingle];
begin
  Result := AType;
  if (AField = nil) or (AField.FieldKind <> fkData) or not (AField.DataType in Stored) or not (AType in Whole + Stored) then
    Exit;
  Result := AField.DataType;
end;

{ 열이 지키는 소수 자리. 드라이버가 따로 알리지 않으면 선언한 타입의 글(SQLite, Oracle)에서 읽는다: NUMERIC(12,2) 는 2,
  DECIMAL(10) 은 0. 자릿수가 없으면 모르는 것이라 -1. }
function DecimalsOfColumn(const AColumn: TResultColumn): Integer;
begin
  if AColumn.HasDecimals then
    Exit(AColumn.Decimals);

  var LType := UpperCase(AColumn.DeclType).Replace(' ', '');
  var LOpen := Pos('(', LType);
  if (LOpen = 0) or not MatchText(Copy(LType, 1, LOpen - 1), ['NUMERIC', 'DECIMAL', 'NUMBER']) then
    Exit(-1);

  var LSizes := Copy(LType, LOpen + 1, Pos(')', LType) - LOpen - 1).Split([',']);
  if Length(LSizes) < 2 then
    Result := 0
  else
    // 음수 자릿수는 SQLite 의 선언에서만 온다. SQLite 는 반올림하지 않는다.
  begin
    Result := StrToIntDef(LSizes[1], -1);
    if Result < 0 then
      Result := -1;
  end;
end;

{ DECIMAL·NUMERIC 로 선언한 열이나 식인지. FLOAT·REAL 은 서버에서도 근삿값이다. }
function IsDecimalColumn(const AColumn: TResultColumn): Boolean;
begin
  var LType := UpperCase(Trim(AColumn.DeclType));
  Result := LType.StartsWith('NUMERIC') or LType.StartsWith('DECIMAL') or (LType = 'NUMBER') or LType.StartsWith('NUMBER(');
end;

{ 열이나 식이 가질 수 있는 유효 숫자의 수. 드라이버가 알리지 않으면(옛 DLL 도) 선언한 타입의 글에서 읽고, 거기에도 없으면
  모른다는 0 이다. 주의: 0 을 짧은 것으로 다루면 안 된다. }
function PrecisionOfColumn(const AColumn: TResultColumn): Integer;
begin
  if AColumn.Precision > 0 then
    Exit(AColumn.Precision);

  var LOpen := Pos('(', AColumn.DeclType);
  if (LOpen = 0) or not IsDecimalColumn(AColumn) then
    Exit(0);

  var LSizes := Copy(AColumn.DeclType, LOpen + 1, Pos(')', AColumn.DeclType) - LOpen - 1).Split([',']);
  Result := StrToIntDef(Trim(LSizes[0]), 0);
end;

const
  // Double 이 그대로 지키는 유효 숫자
  EXACT_DIGITS = 15;
  // 버퍼(TBcd)가 담는 숫자와, 그 가운데 소수
  BCD_DIGITS = MaxFmtBCDFractionSize;
  BCD_DECIMALS = MaxFmtBCDFractionSize - 1;

{ BLOB 이 든 컬럼인지 — 식(SELECT substr(content, 1, 10))에는 선언 타입이 없어 받은 값으로 안다. }
function HasBlobColumn(AQR: TQueryResult; ACol: Integer): Boolean;
begin
  for var LBlob in AQR.BlobList do
  begin
    if LBlob.Col = ACol then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

{ BLOB 필드에 넣을 값. 결과의 칸에는 「(BLOB 300 bytes)」 라는 표시만 있고 바이트는 BlobList 에 있다.
  주의: 바이트를 담지 않은 큰 값이면 예외를 낸다 — 표시나 빈 값을 넣으면 그림·파일이 말없이 깨지고, 저장하면 그 깨진
    값이 DB 에 쓰인다. }
function BlobCellValue(AQR: TQueryResult; ARow, ACol: Integer): Variant;
begin
  var LCell := AQR.Rows[ARow][ACol];
  if LCell = NULL_MARKER then
  begin
    Exit(Null);
  end;

  var LBytes: TBytes := nil;
  if AQR.HasBlob(ARow, ACol) then
  begin
    LBytes := AQR.GetBlobData(ARow, ACol);
    if Length(LBytes) = 0 then
    begin
      raise EDatabaseError.Create(SRes(@SQueryBlobNotRead, [AQR.Columns[ACol].Name, LCell]));
    end;
  end
  else
  { 길이 0 인 BLOB 의 표시. 그 밖에는 BLOB 컬럼에 글자로 저장된 값이다(SQLite 는 값마다 타입이 다를 수 있다). }
  if (LCell <> '(BLOB)') and (LCell <> '(BLOB 0 B)') then
  begin
    LBytes := TEncoding.UTF8.GetBytes(LCell);
  end;

  Result := VarArrayCreate([0, High(LBytes)], varByte);
  if Length(LBytes) > 0 then
  begin
    var LData := VarArrayLock(Result);
    try
      Move(LBytes[0], LData^, Length(LBytes));
    finally
      VarArrayUnlock(Result);
    end;
  end;
end;

type
  // 델타를 준 데이터셋의 스키마를 읽고 채번된 키를 넣는다
  TMemoryDataSetAccess = class(TCustomMemoryDataSet);

function SameBlob(const ABefore, AAfter: Variant): Boolean; forward;

{ 열의 값이 읽어 온 그대로인지(UPDATE 에 넣을 열을 고른다). 모르겠으면 바뀐 것으로 본다. }
function SameFieldValue(const ABefore, AAfter: Variant): Boolean;
begin
  var LNoBefore := VarIsNull(ABefore) or VarIsEmpty(ABefore);
  var LNoAfter := VarIsNull(AAfter) or VarIsEmpty(AAfter);
  if LNoBefore or LNoAfter then
  begin
    Exit(LNoBefore and LNoAfter);
  end;

  if VarIsArray(ABefore) or VarIsArray(AAfter) then
  begin
    Exit(SameBlob(ABefore, AAfter));
  end;

  try
    Result := (VarType(ABefore) = VarType(AAfter)) and VarSameValue(ABefore, AAfter);
  except
    Result := False;
  end;
end;

{ BLOB 값이 그대로인지. 둘 다 NULL 이어도 그대로다. }
function SameBlob(const ABefore, AAfter: Variant): Boolean;
begin
  if not VarIsArray(ABefore) or not VarIsArray(AAfter) then
  begin
    Exit((VarIsNull(ABefore) or VarIsEmpty(ABefore)) and (VarIsNull(AAfter) or VarIsEmpty(AAfter)));
  end;

  var LSize := VarArrayHighBound(ABefore, 1) - VarArrayLowBound(ABefore, 1) + 1;
  if LSize <> VarArrayHighBound(AAfter, 1) - VarArrayLowBound(AAfter, 1) + 1 then
  begin
    Exit(False);
  end;

  if LSize = 0 then
  begin
    Exit(True);
  end;

  var LBefore := VarArrayLock(ABefore);
  try
    var LAfter := VarArrayLock(AAfter);
    try
      Result := CompareMem(LBefore, LAfter, LSize);
    finally
      VarArrayUnlock(AAfter);
    end;
  finally
    VarArrayUnlock(ABefore);
  end;
end;

{ BLOB 필드의 값(바이트 배열)을 바인딩할 값으로. 글자로 바꾸면 예외가 나거나 깨진 값이 저장된다. }
function BlobParam(const AName: string; const AValue: Variant): TParamValue;
begin
  if not VarIsArray(AValue) then
  begin
    Exit(TParamValue.FromBlob(AName, TEncoding.UTF8.GetBytes(VarToStr(AValue))));
  end;

  var LBytes: TBytes := nil;
  SetLength(LBytes, VarArrayHighBound(AValue, 1) - VarArrayLowBound(AValue, 1) + 1);
  if Length(LBytes) > 0 then
  begin
    var LData := VarArrayLock(AValue);
    try
      Move(LData^, LBytes[0], Length(LBytes));
    finally
      VarArrayUnlock(AValue);
    end;
  end;

  Result := TParamValue.FromBlob(AName, LBytes);
end;

{ 문자열 컬럼의 필드 크기를 실제 값에 맞춘다.
  주의: 드라이버는 문자열 컬럼의 선언 길이를 주지 않는다(VARCHAR(2000) 도 TEXT 도 이름뿐이다). 그래서 크기를
    255 로 못박으면 그보다 긴 값은 필드에서 잘려 보이고, 그 잘린 글자를 고쳐 저장하면 잘린 값이 DB 에 쓰인다.
    받은 행에서 가장 긴 값을 보고 단계(255·1024·4000)를 고르고, 그보다 길면 메모 필드로 둔다.
    단계를 쓰는 까닭: 크기가 행마다 달라지면 폼에 둔 영속 필드가 열 때마다 「크기가 맞지 않는다」로 실패한다.
    255 이하인 컬럼은 그대로라, 긴 값이 없는 데이터셋은 달라지는 것이 없다. }
procedure FitStringField(AQR: TQueryResult; ACol: Integer; var AFieldType: TFieldType; var AFieldSize: Integer);
const
  STEPS: array[0..1] of Integer = (1024, 4000);
begin
  var LMax := 0;
  for var I := 0 to AQR.RowCount - 1 do
  begin
    var LLen := Length(AQR.Rows[I][ACol]);
    if LLen > LMax then
    begin
      LMax := LLen;
    end;
  end;

  if LMax <= AFieldSize then
  begin
    Exit;
  end;

  for var LStep in STEPS do
  begin
    if LMax <= LStep then
    begin
      AFieldSize := LStep;
      Exit;
    end;
  end;

  AFieldType := ftWideMemo;
  AFieldSize := 0;
end;

{$ENDREGION}

{$REGION 'TPoolingOptions'}

constructor TPoolingOptions.Create;
begin
  inherited Create;

  // 기본값 = TConnectionPoolConfig.Default 와 일치(하위 호환).
  FEnabled := True;
  FMaxPoolSize := 10;
  FMinPoolSize := 0;
  FIdleTimeoutMs := 300000;
  FAcquireTimeoutMs := 30000;
  FValidateOnAcquire := False;
end;

procedure TPoolingOptions.Assign(ASource: TPersistent);
begin
  if ASource is TPoolingOptions then
  begin
    var LSrc := TPoolingOptions(ASource);
    FEnabled := LSrc.FEnabled;
    FMaxPoolSize := LSrc.FMaxPoolSize;
    FMinPoolSize := LSrc.FMinPoolSize;
    FIdleTimeoutMs := LSrc.FIdleTimeoutMs;
    FAcquireTimeoutMs := LSrc.FAcquireTimeoutMs;
    FValidateOnAcquire := LSrc.FValidateOnAcquire;
    Changed;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

function TPoolingOptions.ToConfig: TConnectionPoolConfig;
begin
  Result := TConnectionPoolConfig.Default;
  if FEnabled then
  begin
    Result.MaxTotal := FMaxPoolSize;
    Result.MinIdle := FMinPoolSize;
    Result.IdleTimeoutMs := FIdleTimeoutMs;
    Result.AcquireTimeoutMs := FAcquireTimeoutMs;
    Result.ValidateOnAcquire := FValidateOnAcquire;
  end
  else
  begin
    // 풀링 비활성 = 단일 연결(전용 풀 크기 1)로 동작(매니저 공유 풀 우회).
    Result.MaxTotal := 1;
    Result.MinIdle := 0;
  end;
end;

procedure TPoolingOptions.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TPoolingOptions.SetAcquireTimeoutMs(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FAcquireTimeoutMs <> AValue then
  begin
    FAcquireTimeoutMs := AValue;
    Changed;
  end;
end;

procedure TPoolingOptions.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed;
  end;
end;

procedure TPoolingOptions.SetIdleTimeoutMs(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FIdleTimeoutMs <> AValue then
  begin
    FIdleTimeoutMs := AValue;
    Changed;
  end;
end;

procedure TPoolingOptions.SetMaxPoolSize(AValue: Integer);
begin
  if AValue < 1 then
    AValue := 1;

  if FMaxPoolSize <> AValue then
  begin
    FMaxPoolSize := AValue;
    Changed;
  end;
end;

procedure TPoolingOptions.SetMinPoolSize(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FMinPoolSize <> AValue then
  begin
    FMinPoolSize := AValue;
    Changed;
  end;
end;

procedure TPoolingOptions.SetValidateOnAcquire(AValue: Boolean);
begin
  if FValidateOnAcquire <> AValue then
  begin
    FValidateOnAcquire := AValue;
    Changed;
  end;
end;

{$ENDREGION}

{$REGION 'TDBPool'}

function TDBPool.IsDialectStored: Boolean;
begin
  Result := FDialect <> 'sqlite';
end;

constructor TDBPool.Create(AOwner: TComponent);
begin
  inherited;

  FInitSQL := TStringList.Create;
  FMinIdle := 0;
  FMaxTotal := 10;
  FIdleTimeoutMs := 300000;
  FAcquireTimeoutMs := 30000;
  FDestroyWaitMs := 5000;
  FValidateOnAcquire := False;
  FDialect := 'sqlite';
end;

destructor TDBPool.Destroy;
begin
  // 생성 시 캡처한 키로 매니저에 반납한다(이후 URI/Dialect 가 바뀌어도 원본 풀 정확히 지목).
  //   주의: 풀은 (URI,Dialect) 로 매니저에 공유되므로 여기서 직접 Free 하지 않고 참조만 돌려준다
  //     (AcquirePoolRef 와 짝). 실제 파괴는 마지막 참조가 돌아가고 빌려 간 연결도 없을 때만 일어난다.
  //     전에는 DestroyPool 을 불러, 같은 주소를 쓰는 다른 TDBPool·TDatabase 가 해제된 풀을 쥐었다.
  if (FPool <> nil) and (FCreatedURI <> '') then
  begin
    TDatabaseManager.Instance.ReleasePoolRef(FCreatedURI, FCreatedDialect);
  end;

  FInitSQL.Free;

  inherited;
end;

procedure TDBPool.SetInitSQL(AValue: TStrings);
begin
  FInitSQL.Assign(AValue);
end;

function TDBPool.BuildConfig: TConnectionPoolConfig;
begin
  Result := TConnectionPoolConfig.Default;
  Result.MinIdle := FMinIdle;
  Result.MaxTotal := FMaxTotal;
  Result.IdleTimeoutMs := FIdleTimeoutMs;
  Result.AcquireTimeoutMs := FAcquireTimeoutMs;
  Result.DestroyWaitMs := FDestroyWaitMs;
  Result.ValidateOnAcquire := FValidateOnAcquire;
  if FCommandTimeoutMs > 0 then
    Result.CommandTimeoutMs := FCommandTimeoutMs;
  SetLength(Result.InitSQL, FInitSQL.Count);
  for var I := 0 to FInitSQL.Count - 1 do
    Result.InitSQL[I] := FInitSQL[I];
end;

function TDBPool.Acquire: IDbLease;
begin
  if FURI = '' then
    raise Exception.Create('TDBPool.URI is empty');

  if FPool = nil then
  begin
    FPool := TDatabaseManager.Instance.AcquirePoolRef(FURI, FDialect, FPassword, BuildConfig);
    // 풀이 등록된 키를 캡처 — Destroy 가 이 값으로 ReleasePoolRef 호출.
    FCreatedURI := FURI;
    FCreatedDialect := FDialect;
  end;

  Result := FPool.Acquire;
end;

function TDBPool.Stats: TConnectionPoolStats;
begin
  if FPool <> nil then
    Result := FPool.Stats
  else
    Result := Default(TConnectionPoolStats);
end;

{$ENDREGION}

{$REGION 'TDBConnection'}

constructor TDatabase.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FDriver := dbSQLite;
  FRaiseOnDecimalLoss := True;
  FPooling := TPoolingOptions.Create;
  FPooling.OnChange := PoolingChanged;
  FParams := TStringList.Create;
  FSchema := TStringList.Create;
end;

function TDatabase.RaisesOnReadLoss: Boolean;
begin
  Result := FRaiseOnDecimalLoss and FIsDecimalLossSet;
end;

procedure TDatabase.SetRaiseOnDecimalLoss(AValue: Boolean);
begin
  FRaiseOnDecimalLoss := AValue;
  FIsDecimalLossSet := True;
end;

destructor TDatabase.Destroy;
begin
  DoClose;
  FPooling.Free;
  FParams.Free;
  FSchema.Free;

  inherited;
end;

procedure TDatabase.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FPool) then
    FPool := nil;
end;

procedure TDatabase.SetParams(AValue: TStrings);
begin
  FParams.Assign(AValue);
end;

{ %XX of a URI as the UTF-8 bytes they are; a % that starts none stays }
function UriPartDecoded(const AText: string): string;
begin
  var Bytes: TBytes := nil;
  var I := 1;
  while I <= Length(AText) do
  begin
    var Code: Integer;
    if (AText[I] = '%') and (I + 2 <= Length(AText)) and TryStrToInt('$' + Copy(AText, I + 1, 2), Code) then
    begin
      Bytes := Bytes + [Byte(Code)];
      Inc(I, 3);
    end
    else
    begin
      var Start := I;
      repeat
        Inc(I);
      until (I > Length(AText)) or (AText[I] = '%');
      Bytes := Bytes + TEncoding.UTF8.GetBytes(Copy(AText, Start, I - Start));
    end;
  end;
  Result := TEncoding.UTF8.GetString(Bytes);
end;

{ One part of a URI, percent-encoded as UTF-8 (RFC 3986): the drivers decode %XX only, so a space is %20, not +. }
function EncodeUriPart(const AText: string): string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    for var LByte in TEncoding.UTF8.GetBytes(AText) do
    begin
      if AnsiChar(LByte) in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
        LBuilder.Append(Char(LByte))
      else
        LBuilder.Append('%').Append(IntToHex(LByte, 2));
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

{ what is registered of a driver; EDatabaseError for one that is not }
function DriverInfo(const ADriver: string): TDatabaseDriverInfo;
begin
  if FindDatabaseDriver(ADriver, Result) then
    Exit;
  var Names: TArray<string> := nil;
  for var Info in DatabaseDrivers do
    Names := Names + [Info.Name];
  raise EDatabaseError.Create(SRes(@SDriverUnknown, [ADriver, string.Join(', ', Names)]));
end;

procedure TDatabase.SetDriver(const AValue: TDatabaseDriver);
begin
  var Info: TDatabaseDriverInfo;
  if FindDatabaseDriver(AValue, Info) then
    FDriver := Info.Name
  else if csLoading in ComponentState then
    { kept as the form has it: told when it is opened }
    FDriver := AValue
  else
    DriverInfo(AValue);
end;

function TDatabase.IsDriverStored: Boolean;
begin
  Result := Driver <> dbSQLite;
end;

function TDatabase.GetDriver: TDatabaseDriver;
begin
  if (FPool <> nil) or (FURI <> '') then
  begin
    var Info: TDatabaseDriverInfo;
    if FindDriverOfDialect(Dialect, Info) then
      Exit(Info.Name);
  end;
  Result := FDriver;
end;

function TDatabase.Dialect: string;
begin
  if FPool <> nil then
    Result := FPool.Dialect
  else if FURI <> '' then
    Result := TDialects.FromURI(FURI)
  else
    Result := DriverInfo(FDriver).Dialect;
end;

function TDatabase.ConnectionURI: string;
begin
  if FURI <> '' then
    Exit(FURI);

  if FDriver = dbSQLite then
  begin
    var Name := FDatabaseName;
    if (csDesigning in ComponentState) and Assigned(DesignDatabaseFolder) and (Name <> '') and (Name[1] <> ':') and
      not Name.StartsWith('file:', True) and TPath.IsRelativePath(Name) then
    begin
      var Folder := DesignDatabaseFolder(Self);
      if Folder <> '' then
        Name := ExpandFileName(TPath.Combine(Folder, Name.Replace('/', '\')));
    end;
    Exit(SQLitePathWithOptions(Name, FParams));
  end;

  if (FServer = '') and (FDatabaseName = '') then
    Exit('');

  var Info := DriverInfo(FDriver);
  { scheme://user@host:port/database?name=value&... — the form every server driver parses }
  var LUser := EncodeUriPart(FUserName);
  if Info.HasPasswordInUri and (FPassword <> '') then
    LUser := LUser + ':' + EncodeUriPart(FPassword);

  var LBuilder := TStringBuilder.Create;
  try
    LBuilder.Append(Info.Dialect).Append('://');
    if LUser <> '' then
    begin
      LBuilder.Append(LUser).Append('@');
    end;

    LBuilder.Append(FServer);
    if FPort > 0 then
    begin
      LBuilder.Append(':').Append(FPort);
    end;

    LBuilder.Append('/').Append(EncodeUriPart(FDatabaseName));

    var LSeparator := '?';
    for var I := 0 to FParams.Count - 1 do
    begin
      var LName := Trim(FParams.Names[I]);
      if LName = '' then
      begin
        Continue;
      end;

      LBuilder.Append(LSeparator).Append(EncodeUriPart(LName)).Append('=')
        .Append(EncodeUriPart(FParams.ValueFromIndex[I]));
      LSeparator := '&';
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

procedure TDatabase.PoolingChanged(Sender: TObject);
begin
  // 활성 상태에서 옵션 변경 시 다음 Open 부터 반영(현재 lease 는 이미 획득됨).
  // 즉시 반영이 필요하면 Active 를 껐다 켜면 된다.
end;

procedure TDatabase.SetPool(AValue: TDBPool);
begin
  if FPool <> AValue then
  begin
    if FActive then
    begin
      DoClose;
    end;

    if FPool <> nil then
    begin
      FPool.RemoveFreeNotification(Self);
    end;

    FPool := AValue;
    if FPool <> nil then
    begin
      FPool.FreeNotification(Self);
    end;

  end;
end;

procedure TDatabase.SetPooling(AValue: TPoolingOptions);
begin
  FPooling.Assign(AValue);
end;

procedure TDatabase.SetActive(AValue: Boolean);
begin
  // DFM 스트리밍 중에는 실제 Open 을 미루고 값만 저장한다. Pool/URI/Pooling 등 다른
  //   published 프로퍼티가 아직 로드되기 전에 Active:=True 로 열려버리는 회귀를 막고,
  //   모든 프로퍼티 로드가 끝난 Loaded 에서 실제 활성화한다.
  if csLoading in ComponentState then
  begin
    FStreamedActive := AValue;
    Exit;
  end;

  if FActive = AValue then
    Exit;

  if AValue then
  begin
    DoOpen;
  end
  else
  begin
    DoClose;
  end;
end;

procedure TDatabase.Open;
begin
  Connected := True;
end;

procedure TDatabase.Close;
begin
  Connected := False;
end;

procedure TDatabase.Loaded;
begin
  inherited;

  // 스트리밍 중 지연된 Active 를 실제 반영(모든 프로퍼티 로드 완료 후).
  if FStreamedActive then
  begin
    FStreamedActive := False;
    if not DesignOpensData then
      Exit;
    try
      SetActive(True);
    except
      { a server that is not there keeps the form from nothing but its data, as TDataSet.Loaded has it }
      if (csDesigning in ComponentState) and Assigned(ApplicationHandleException) then
        ApplicationHandleException(Self)
      else
        raise;
    end;
  end;
end;

procedure TDatabase.SetSchema(AValue: TStrings);
begin
  FSchema.Assign(AValue);
end;

{ the option is on and there is a script }
function TDatabase.MakesDatabase: Boolean;
begin
  if Dialect <> TDialects.SQLite then
    Exit(False);
  var Value := Trim(FParams.Values['CreateDatabase']);
  if MatchText(Value, ['', 'false', 'no', '0']) then
    Exit(False);
  if not MatchText(Value, ['true', 'yes', '1']) then
    raise EArgumentException.Create('SQLite CreateDatabase: true or false');
  Result := Trim(FSchema.Text) <> '';
end;

{ The file a SQLite address names; '' for one that names none (a database in memory). ACreates: whether SQLite would
  make a file that is not there. }
function FileOfSQLite(const AURI: string; out ACreates: Boolean): string;
begin
  ACreates := True;
  Result := Trim(TDialects.ExtractPath(AURI));
  if SameText(Result, ':memory:') then
    Exit('');
  if not Result.StartsWith('file:', True) then
    Exit;

  Result := Result.Substring(5);
  var Fragment := Result.IndexOf('#');
  if Fragment >= 0 then
    Result := Result.Substring(0, Fragment);
  var Query := Result.IndexOf('?');
  if Query >= 0 then
  begin
    for var Part in Result.Substring(Query + 1).ToLower.Split(['&']) do
    begin
      if Part = 'mode=memory' then
        Exit('');
      if (Part = 'mode=ro') or (Part = 'mode=rw') or (Part = 'immutable=1') then
        ACreates := False;
    end;
    Result := Result.Substring(0, Query);
  end;

  { the authority: none, or this machine }
  if Result.StartsWith('//localhost/', True) then
    Result := Result.Substring(11)
  else if Result.StartsWith('//') then
    Result := Result.Substring(2);
  Result := UriPartDecoded(Result);
  if Result = ':memory:' then
    Exit('');
  { /C:/folder/file.db }
  if (Length(Result) > 2) and (Result[1] = '/') and (Result[3] = ':') then
    Result := Result.Substring(1);
end;

{ one that the SQL text began counts too }
function IsSQLiteInTransaction(const ALease: IDbLease): Boolean;
begin
  Result := LumiSqlite_IsAutoCommit((ALease.Connection as TSQLiteConnection).Database.Handle) = 0;
end;

{ runs the script and the event on the connection that is open; the caller undoes it when this raises }
procedure TDatabase.RunSchema;
begin
  FIsSchemaRunning := True;
  try
    try
      (FLease.Connection as TSQLiteConnection).Database.ExecuteScript(FSchema.Text);
    except
      on E: ESQLiteError do
        raise EDatabaseError.Create(SRes(@SSchemaFailed, [E.Message]));
    end;
    if IsSQLiteInTransaction(FLease) then
      raise EDatabaseError.Create(SRes(@SSchemaTransactionOpen));

    if Assigned(FOnCreateDatabase) and not (csDesigning in ComponentState) then
    begin
      FOnCreateDatabase(Self);
      if InTransaction or FActive and IsSQLiteInTransaction(FLease) then
        raise EDatabaseError.Create(SRes(@SSchemaTransactionOpen));
    end;
  finally
    FIsSchemaRunning := False;
  end;
end;

{ gives the finished file its name. False: a file of that name is there, made by another program meanwhile }
function NameNewFile(const AFrom, ATo: string): Boolean;
begin
{$IFDEF UNIX}
  { rename would replace the other one }
  if FpLink(AFrom, ATo) = 0 then
  begin
    DeleteFile(AFrom);
    Exit(True);
  end;
  if FileExists(ATo) then
    Exit(False);
{$ENDIF}
  Result := RenameFile(AFrom, ATo);
  if not Result then
  begin
    var Code := GetLastOSError;
    if not FileExists(ATo) then
      raise EDatabaseError.Create(SRes(@SSchemaFileNotMade, [ATo, SysErrorMessage(Code)]));
  end;
end;

{ ForceDirectories gives up when another program makes one of the folders at the same moment: the next try goes on below
  that one }
function MakeFolder(const AFolder: string): Boolean;
begin
  for var I := 1 to 20 do
  begin
    if ForceDirectories(AFolder) then
      Exit(True);
  end;
  Result := DirectoryExists(AFolder);
end;

{ The database is made in a file of another name beside it, so that a failure leaves nothing and no other program sees a
  database without its tables. }
procedure TDatabase.MakeMissingFile(const AURI, APassword: string);
begin
  var Creates: Boolean;
  var FileName := FileOfSQLite(AURI, Creates);
  if (FileName = '') or not Creates or FileExists(FileName) then
    Exit;
  if csDesigning in ComponentState then
    raise EDatabaseError.Create(SRes(@SSchemaNotAtDesignTime, [FileName]));

  FileName := ExpandFileName(FileName);
  if not MakeFolder(ExtractFilePath(FileName)) then
    raise EDatabaseError.Create(SRes(@SSchemaFileNotMade, [FileName, SysErrorMessage(GetLastOSError)]));

  var Id := TGUID.NewGuid.ToString;
  var Making := FileName + '.' + Copy(Id, 2, 8) + '.new';
  var IsNamed := False;
  FFileInMaking := Making;
  try
    DoOpen;
    try
      RunSchema;
    finally
      DoClose;
    end;
    { still open: a dataset of the event holds the connection }
    if FileExists(Making + '-wal') then
      raise EDatabaseError.Create(SRes(@SSchemaFileNotMade, [FileName, SRes(@SSchemaFileInUse)]));
    IsNamed := NameNewFile(Making, FileName);
  finally
    FFileInMaking := '';
    if not IsNamed then
    begin
      for var Suffix in ['', '-wal', '-shm', '-journal'] do
        DeleteFile(Making + Suffix);
    end;
  end;
end;

{ a pool of this component alone }
procedure TDatabase.OpenOwnPool(const AURI, ADialect, APassword: string; const AConfig: TConnectionPoolConfig);
begin
  var LFactory := TDatabaseManager.Instance.GetFactory(ADialect);
  if LFactory = nil then
    raise Exception.Create(SRes(@SDbConnectionProviderFactoryNotRegistered, [ADialect]));

  FDedicatedPool := TConnectionPool.Create(AURI, ADialect, APassword, LFactory, AConfig);
  try
    FLease := FDedicatedPool.Acquire;
  except
    { not kept: the next attempt would put another over it, one lost for every attempt while a server is down }
    FreeAndNil(FDedicatedPool);
    raise;
  end;
end;

procedure TDatabase.DoOpen;
begin
  var LPassword := if FPool <> nil then FPool.Password else FPassword;
  if FFileInMaking <> '' then
  begin
    var LConfig := PoolConfig;
    LConfig.MinIdle := 0;
    LConfig.InitialSize := 0;
    OpenOwnPool(FFileInMaking, TDialects.SQLite, LPassword, LConfig);
    FActive := True;
    Exit;
  end;

  { a database in memory has nothing but what Schema makes: one of its own, not one the shared pool has used }
  var LInMemory := False;
  if not FIsSchemaRunning and MakesDatabase then
  begin
    var LPath := if FPool <> nil then FPool.URI else ConnectionURI;
    var LCreates: Boolean;
    LInMemory := (LPath <> '') and (FileOfSQLite(LPath, LCreates) = '');
    if (LPath <> '') and not LInMemory then
      MakeMissingFile(LPath, LPassword);
  end;

  if FPool <> nil then
  begin
    FLease := FPool.Acquire;
  end
  else
  begin
    var LURI := ConnectionURI;
    if LURI = '' then
      raise EDatabaseError.Create(SRes(@SDatabaseNothingToOpen));

    var LDialect := Dialect;
    { these take the name at the login only }
    var Info: TDatabaseDriverInfo;
    if (FClientName <> '') and FindDriverOfDialect(LDialect, Info) and Info.TakesNameAtLogin then
      LURI := UriWithClientName(LURI, FClientName);

    if FPooling.Enabled and not LInMemory then
    begin
      // 내장 Pooling 옵션으로 (URI, Dialect) 공유 풀을 구성해 lease 획득(UniDAC 스타일).
      FLease := TDatabaseManager.Instance.AcquireLease(LURI, LDialect, FPassword, PoolConfig);
    end
    else
    begin
      // Pooling.Enabled=False = 전용 연결. 매니저 공유 풀(키=URI,Dialect)에 MaxTotal=1 을
      //   강제하면 같은 URI 를 여는 다른 연결들이 하나뿐인 lease 를 두고 굶는(starvation)
      //   문제가 생긴다. 그래서 공유 풀을 우회해 이 컴포넌트 전용 풀을 만들어 격리한다.
      OpenOwnPool(LURI, LDialect, FPassword, PoolConfig);
    end;
  end;

  { 주의: 풀은 (URI, Dialect) 로 공유된다 — 먼저 연 쪽의 설정으로 만들어진 풀이나 TDBPool 의 풀에서 받은 연결에도
    이 컴포넌트의 제한 시간을 건다(풀은 돌려받을 때 제 값으로 되돌린다). 걸지 못하면 연결을 돌려주고 알린다.
    값을 넣은 적이 없으면 풀이 건 값을 그대로 쓴다. }
  try
    ApplyCommandTimeout;
    ApplyClientName;
  except
    FLease := nil;
    FreeAndNil(FDedicatedPool);
    raise;
  end;

  FActive := True;

  if LInMemory then
  begin
    try
      { one that several connections share may have its tables }
      if VarToStr(ExecSQLScalar('select count(*) from sqlite_master')) = '0' then
        RunSchema;
    except
      DoClose;
      raise;
    end;
  end;
end;

function TDatabase.PoolConfig: TConnectionPoolConfig;
begin
  Result := FPooling.ToConfig;
  Result.CommandTimeoutMs := FCommandTimeoutMs;
end;

procedure TDatabase.ApplyClientName;
var
  Named: IDbClientName;
begin
  FClientNamePending := False;
  if (FLease <> nil) and Supports(FLease.Connection, IDbClientName, Named) then
    Named.SetClientName(FClientName);
end;

{ after a transaction that ended, its error (if any) on the way up: a name that cannot be set must not hide it }
procedure TDatabase.ApplyPendingClientName;
begin
  if not FClientNamePending then
    Exit;
  try
    ApplyClientName;
  except
    on E: Exception do
      TLog.Instance.Warn('ClientName: ' + E.Message, 'DB');
  end;
end;

procedure TDatabase.SetClientName(const AValue: string);
begin
  if FClientName = AValue then
    Exit;
  FClientName := AValue;
  if InTransaction then
    FClientNamePending := True
  else
    ApplyClientName;
end;

procedure TDatabase.ApplyCommandTimeout;
var
  LLimit: IDbCommandTimeout;
begin
  { 주의: 0 도 넣은 값이면 건다 — 풀이 제한을 건 연결에서 0 은 "제한 없음"이다. 전에는 0 이면 건너뛰어, 풀의 제한이
    걸린 연결을 받은 컴포넌트는 제한을 풀 길이 없었다. }
  if not FCommandTimeoutAssigned or (FLease = nil) then
    Exit;

  if Supports(FLease.Connection, IDbCommandTimeout, LLimit) then
    LLimit.SetCommandTimeoutMs(FCommandTimeoutMs);
end;

function TDatabase.GetCommandTimeoutMs: Integer;
var
  LLimit: IDbCommandTimeout;
begin
  { 열려 있으면 연결이 실제로 쥔 값 — 풀이 건 제한은 이 컴포넌트의 필드에 없다. 폼에 쓸 때는 넣은 값만 쓴다
    (풀의 값이 폼에 박히지 않게). }
  if (FLease <> nil) and not (csWriting in ComponentState) and
    Supports(FLease.Connection, IDbCommandTimeout, LLimit) then
    Result := LLimit.GetCommandTimeoutMs
  else
    Result := FCommandTimeoutMs;
end;

procedure TDatabase.SetCommandTimeoutMs(AValue: Integer);
var
  LLimit: IDbCommandTimeout;
begin
  if AValue < 0 then
    AValue := 0;

  { 주의: 필드와 같다고 건너뛰지 않는다 — 풀에서 받은 연결에는 풀의 제한이 걸려 있어, 필드가 0 인 채로 0 을 넣어도
    연결의 제한은 풀어야 한다. 같은 값인지는 연결이 실제로 쥔 값으로 가린다(연결의 SetCommandTimeoutMs). }
  FCommandTimeoutMs := AValue;
  FCommandTimeoutAssigned := True;

  { 열려 있으면 지금 쓰는 연결에 바로 건다(0 으로 바꾸면 제한을 푼다). }
  if (FLease <> nil) and Supports(FLease.Connection, IDbCommandTimeout, LLimit) then
    LLimit.SetCommandTimeoutMs(AValue);
end;

procedure TDatabase.DoClose;
begin
  FTxHeld := False;

  // 활성 트랜잭션이 있으면 암묵적 커밋 없이 롤백 후 진행한다 — 연결을 닫으면서 미완료
  //   트랜잭션을 조용히 커밋해버리면 사용자 의도와 다른 데이터 변경이 영구히 남을 수 있다.
  if InTransaction then
  begin
    try
      Rollback;
    except
      on E: Exception do
      begin
        // 죽은 연결 등으로 물리 Rollback 자체가 실패해도 연결/lease 해제는 반드시 진행해야
        //   누수가 없다(destructor 경로에서는 여기서 삼키지 않으면 inherited Destroy 까지
        //   건너뛰어 더 위험). Rollback 의 finally 가 FTxConn/FTxLease 는 이미 정리했으므로
        //   여기서는 예외를 로깅만 하고 삼킨다.
        TLog.Instance.Warn(Format('DoClose: 활성 트랜잭션 Rollback 실패(연결 해제는 계속 진행) — %s: %s',
          [E.ClassName, E.Message]), 'DB');
      end;
    end;
  end;

  // lease 를 먼저 반납(nil)한 뒤 전용 풀을 해제해야 풀 destructor 가 outstanding lease 를
  //   기다리지 않는다.
  FLease := nil;
  if FDedicatedPool <> nil then
  begin
    FreeAndNil(FDedicatedPool);
  end;

  FActive := False;
end;

function TDatabase.Lease: IDbLease;
begin
  // 트랜잭션 활성 중에는 핀 고정된 lease 를 그대로 반환 — 풀 모드에서 재획득 시 다른
  //   물리 연결이 섞이는 것을 막는다.
  if Assigned(FTxLease) then
    Exit(FTxLease);

  if not FActive then
    DoOpen
  else if LeaseBroken then
    ReplaceBrokenLease;

  Result := FLease;
end;

function TDatabase.LeaseBroken: Boolean;
var
  LLimit: IDbCommandTimeout;
begin
  Result := (FLease <> nil) and Supports(FLease.Connection, IDbCommandTimeout, LLimit) and LLimit.IsBroken;
end;

{ 제한 시간을 넘겨 버려진 연결을 돌려주고(풀이 닫는다) 새 연결을 받는다 — 그러지 않으면 이 컴포넌트는 다시 열 때까지
  모든 호출이 실패한다. 받지 못하면 닫힌 상태로 두고 알린다. }
procedure TDatabase.ReplaceBrokenLease;
begin
  FLease := nil;

  if FDedicatedPool <> nil then
  begin
    try
      FLease := FDedicatedPool.Acquire;
      ApplyCommandTimeout;
      ApplyClientName;
    except
      FLease := nil;
      FreeAndNil(FDedicatedPool);
      FActive := False;
      raise;
    end;
  end
  else
  begin
    FActive := False;
    DoOpen;
  end;
end;

function TDatabase.Connection: IDatabaseConnection;
begin
  // 트랜잭션 활성 중에는 핀 고정된 연결을 그대로 반환(Lease 와 동일 규칙).
  if Assigned(FTxConn) then
    Exit(FTxConn);

  Result := Lease.Connection;
end;

procedure TDatabase.StartTransaction;
begin
  if InTransaction then
  begin
    raise EDatabaseError.Create(SRes(@STransactionAlreadyActive));
  end;

  if not FActive then
  begin
    Active := True;
  end;

  // Lease/Connection 은 활성 세션 동안 동일 FLease 를 캐시해 반환하므로, 여기서 한 번
  //   획득해 핀 고정해두면(FTxLease/FTxConn) 트랜잭션 동안의 모든 실행이 이 물리 연결로
  //   고정된다. 풀/비풀 모드를 별도로 분기하지 않고 기존 Lease 획득 경로를 그대로 재사용한다.
  FTxLease := Lease;
  FTxConn := FTxLease.Connection;
  FTxCommitFailed := False;

  try
    FTxConn.BeginTransaction;
  except
    FTxConn := nil;
    FTxLease := nil;
    raise;
  end;
end;

procedure TDatabase.CheckTransactionFree;
begin
  if FTxHeld then
  begin
    raise EDatabaseError.Create(SRes(@SRowBatchTransactionHeld));
  end;
end;

procedure TDatabase.Commit;
begin
  CheckTransactionFree;
  if not InTransaction then
  begin
    raise EDatabaseError.Create(SRes(@SNoActiveTransaction));
  end;

  try
    try
      FTxConn.Commit;
    except
      FTxCommitFailed := True;
      { 주의: 커밋이 실패하면(잠김, 끊김) 그 자리에서 되돌린다 — 상태만 지우면 연결은 트랜잭션 중인 채로 남아, 이후의
        쓰기가 성공처럼 보이다가 연결을 돌려줄 때 말없이 되돌려졌다. 오류는 그대로 올린다. }
      try
        FTxConn.Rollback;
      except
      end;
      raise;
    end;
  finally
    FTxConn := nil;
    FTxLease := nil;
    ApplyPendingClientName;
  end;
end;

procedure TDatabase.RollbackOnServer;
var
  LPoolable: IDbPoolable;
begin
  try
    FTxConn.Rollback;
  except
    { 끊긴 연결의 트랜잭션은 서버가 되돌린다 — 되돌리지 못했다는 오류가 except 에서 Rollback 을 부른 쪽의 원래
      오류를 가리지 않게 한다. 연결이 살아 있으면 트랜잭션이 열린 채일 수 있으니 알린다. }
    if not Supports(FTxConn, IDbPoolable, LPoolable) or LPoolable.Ping then
      raise;
  end;
end;

procedure TDatabase.Rollback;
begin
  CheckTransactionFree;
  if FTxCommitFailed and not InTransaction then
  begin
    FTxCommitFailed := False;
    Exit;
  end;

  if not InTransaction then
  begin
    raise EDatabaseError.Create(SRes(@SNoActiveTransaction));
  end;

  try
    RollbackOnServer;
  finally
    FTxConn := nil;
    FTxLease := nil;
    ApplyPendingClientName;
  end;
end;

function TDatabase.ExecSQL(const ASQL: string; AIgnoreErrors: Boolean): Int64;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := Self;
  if not AIgnoreErrors then
    Exit(Query.ExecSQL(ASQL));
  Open;
  try
    Result := Query.ExecSQL(ASQL);
  except
    on EDatabaseError do
      Result := 0;
  end;
end;

function TDatabase.ExecSQL(const ASQL: string; const AParams: array of Variant): Int64;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := Self;
  Result := Query.ExecSQL(ASQL, AParams);
end;

function TDatabase.ExecSQLScalar(const ASQL: string): Variant;
begin
  Result := ExecSQLScalar(ASQL, []);
end;

function TDatabase.ExecSQLScalar(const ASQL: string; const AParams: array of Variant): Variant;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := Self;
  Query.Open(ASQL, AParams);
  Result := if Query.IsEmpty then Unassigned else Query.Fields[0].Value;
end;

function TDatabase.InTransaction: Boolean;
begin
  Result := Assigned(FTxConn);
end;

{$ENDREGION}

// SQL 을 스캔하며 APrefix(':' 또는 '&') 뒤에 오는 식별자 토큰마다 ACallback 을 호출한다.
//   '...'(''이스케이프)·--줄주석·/*블록주석*/ 내부와 PostgreSQL 캐스트(::)는 스킵(치환/추출 대상 아님).
//   콜백 인자 = (접두문자 위치, 이름 시작 위치, 이름 길이) — 1-based 인덱스, 등장 순서대로 호출.
//   ExtractSqlNames(이름 수집)와 TQuery.ApplyMacros(위치 기반 텍스트 치환)가 이 스캐너를 공유한다.
procedure ScanSqlNames(const ASQL: string; APrefix: Char; const ACallback: TProc<Integer, Integer, Integer>);
var
  I: Integer;
begin
  I := 1;
  while I <= Length(ASQL) do
  begin
    var LCh := ASQL[I];
    if LCh = '''' then
    begin
      // 문자열 리터럴 스킵 ('' 이스케이프 포함)
      Inc(I);
      while I <= Length(ASQL) do
      begin
        if ASQL[I] = '''' then
        begin
          if (I < Length(ASQL)) and (ASQL[I + 1] = '''') then
          begin
            Inc(I, 2);
            Continue;
          end;

          Break;
        end;

        Inc(I);
      end;

      Inc(I);
      Continue;
    end;

    if (LCh = '-') and (I < Length(ASQL)) and (ASQL[I + 1] = '-') then
    begin
      // 줄 주석 스킵
      while (I <= Length(ASQL)) and not CharInSet(ASQL[I], [#10, #13]) do
      begin
        Inc(I);
      end;

      Continue;
    end;

    if (LCh = '/') and (I < Length(ASQL)) and (ASQL[I + 1] = '*') then
    begin
      // 블록 주석 스킵
      Inc(I, 2);
      while (I < Length(ASQL)) and not ((ASQL[I] = '*') and (ASQL[I + 1] = '/')) do
      begin
        Inc(I);
      end;

      Inc(I, 2);
      Continue;
    end;

    if LCh = APrefix then
    begin
      if (APrefix = ':') and (I < Length(ASQL)) and (ASQL[I + 1] = ':') then
      begin
        // PostgreSQL 캐스트(::) — 둘 다 스킵
        Inc(I, 2);
        Continue;
      end;

      var LPrefixPos := I;
      var LStart := I + 1;
      var J := LStart;
      while (J <= Length(ASQL)) and
            (CharInSet(ASQL[J], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(ASQL[J]) > 127)) do
      begin
        Inc(J);
      end;

      if J > LStart then
      begin
        ACallback(LPrefixPos, LStart, J - LStart);
      end;

      I := J;
      Continue;
    end;

    Inc(I);
  end;
end;

// SQL 에서 APrefix(':' 또는 '&') 접두 이름들을 추출한다. 등장 순서 보존, 대소문자 무시 중복 제거.
//   TQuery.RebuildParams/RebuildMacros 가 사용(둘 다 SQL 원문 기준). ScanSqlNames 공용 스캐너 사용.
function ExtractSqlNames(const ASQL: string; APrefix: Char): TArray<string>;
var
  LNames: TList<string>;
  LSeen: TDictionary<string, Boolean>;
begin
  LNames := TList<string>.Create;
  LSeen := TDictionary<string, Boolean>.Create;
  try
    ScanSqlNames(ASQL, APrefix,
      procedure(APrefixPos, AStart, ALen: Integer)
      begin
        var LName := Copy(ASQL, AStart, ALen);
        if not LSeen.ContainsKey(LowerCase(LName)) then
        begin
          LSeen.Add(LowerCase(LName), True);
          LNames.Add(LName);
        end;
      end);

    Result := LNames.ToArray;
  finally
    LSeen.Free;
    LNames.Free;
  end;
end;

// MyBatis 인라인 매퍼 Xml 텍스트에서 '#{name}' 바인딩 토큰의 이름을 등장 순서대로 추출한다
//   (중복 제거). '#{id,jdbcType=INTEGER}' 처럼 이름 뒤 옵션이 붙으면 첫 쉼표 앞까지만 이름으로 본다.
//   RebuildParams 가 매퍼 모드에서 FParams 를 재생성할 때 사용한다('${}' 텍스트 치환 토큰은 제외).
function ExtractMapperParamNames(const AText: string): TArray<string>;
var
  LNames: TList<string>;
  LSeen: TDictionary<string, Boolean>;
begin
  LNames := TList<string>.Create;
  LSeen := TDictionary<string, Boolean>.Create;
  try
    var I := 1;
    while I < Length(AText) do
    begin
      if (AText[I] = '#') and (AText[I + 1] = '{') then
      begin
        var LEnd := I + 2;
        while (LEnd <= Length(AText)) and (AText[LEnd] <> '}') do
        begin
          Inc(LEnd);
        end;

        var LToken := Copy(AText, I + 2, LEnd - (I + 2));
        var LComma := Pos(',', LToken);
        if LComma > 0 then
        begin
          LToken := Copy(LToken, 1, LComma - 1);
        end;

        LToken := Trim(LToken);
        if (LToken <> '') and not LSeen.ContainsKey(LowerCase(LToken)) then
        begin
          LSeen.Add(LowerCase(LToken), True);
          LNames.Add(LToken);
        end;

        I := LEnd + 1;
      end
      else
      begin
        Inc(I);
      end;
    end;

    Result := LNames.ToArray;
  finally
    LSeen.Free;
    LNames.Free;
  end;
end;

// 인라인 매퍼 Xml 텍스트에서 statement id 목록을 best-effort 로 추출한다(디자인타임 에디터용).
//   <mapper> 래퍼면 namespace 를 접두해 'namespace.id' 를, 래퍼 없는 단일 statement 면 빈
//   문자열 1개를 돌려준다. 엔진에 id 열거 API 가 없어 정규식으로 태그 id 속성을 긁는다.
function ExtractMapperStatementIds(const AXml: string): TArray<string>;
begin
  var LNamespace := '';
  var LMapperMatch := TRegEx.Match(AXml, '<mapper\b[^>]*\bnamespace\s*=\s*"([^"]*)"',
    [roIgnoreCase, roSingleLine]);
  var LHasMapper := TRegEx.IsMatch(AXml, '<mapper\b', [roIgnoreCase]);
  if LMapperMatch.Success then
  begin
    LNamespace := LMapperMatch.Groups[1].Value;
  end;

  // 단일 statement(<mapper> 래퍼 없음) — 빈 id 로 등록되므로 빈 문자열 1개.
  if not LHasMapper then
  begin
    Result := [''];
    Exit;
  end;

  var LList := TList<string>.Create;
  try
    for var LMatch in TRegEx.Matches(AXml,
      '<(?:select|insert|update|delete)\b[^>]*\bid\s*=\s*"([^"]+)"', [roIgnoreCase, roSingleLine]) do
    begin
      var LId := LMatch.Groups[1].Value;
      if LNamespace <> '' then
      begin
        LId := LNamespace + '.' + LId;
      end;

      LList.Add(LId);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 숫자 값 → 파라미터. 금액(Currency)과 BCD 는 십진 글자로, 나머지는 실수로 보낸다.
function NumberParam(const AName: string; const AValue: Variant): TParamValue;
begin
  if VarType(AValue) = varCurrency then
    Result := TParamValue.FromCurrency(AName, TVarData(AValue).VCurrency)
  else
  if VarIsFMTBcd(AValue) then
    Result := TParamValue.FromDecimal(AName, string(BCDToStr(VarToBCD(AValue), TFormatSettings.Invariant)))
  else
    Result := TParamValue.FromFloat(AName, Double(AValue));
end;

// TFMTBCDField 의 셀 값(메모리에는 1234.5 꼴의 글로 있다) → 파라미터. 글로 보내면 서버가 제 언어 설정으로 읽는
//   수가 있어(Oracle 은 소수점이 쉼표일 수 있다) 십진수로 보낸다. SQLite 에는 십진수가 없다: 글이면 TEXT 열은 모든
//   자리를 지키고 숫자 열은 스스로 수로 바꾼다. 행을 쓰고 찾는 문장에만 쓸 것 - 식에서는 글이 수보다 늘 크다.
function BigNumberParam(const AName: string; const AValue: Variant; ADriver: TDatabaseDriver): TParamValue;
begin
  var LText := if VarIsFMTBcd(AValue) then string(BCDToStr(VarToBCD(AValue), TFormatSettings.Invariant)) else VarToStr(AValue);
  var LNumber: TDecimalNumber;
  if (ADriver <> dbSQLite) and TryParseDecimal(LText, LNumber) then
    Result := TParamValue.FromDecimal(AName, LText)
  else
    Result := TParamValue.FromText(AName, LText);
end;

// SQLite 에는 십진수가 없다. 이 십진수가 Double 이나 Int64 로 그대로 담기는지(Data.Sql.SQLite.Query 의 바인딩과 같다)
procedure CheckSqliteDigits(const AName: string; const AValue: TDecimal);
begin
  var LWhole: Int64;
  var LNear: Double;
  if AValue.TryToInt64(LWhole) then
    Exit;
  if not AValue.TryToDouble(LNear) or (FloatToDecimal(LNear) <> AValue) then
    raise EDecimalLoss.Create(SRes(@SDigitsLostInSqlite, [AName, AValue.ToString]));
end;

// 실수·통화 필드의 값. 버퍼가 Double 이라 담지 못한 소수는 AsCurrency 만 안다.
function RealFieldParam(const AName: string; AField: TField): TParamValue;
begin
  var LFloat := AField.AsFloat;
  if (AField.DataType = ftCurrency) or (Frac(LFloat) <> 0) then
  begin
    var LNear: Currency;
    if TryFloatToCurr(LFloat, LNear) then
    begin
      var LAmount := AField.AsCurrency;
      if CurrToFloat(LAmount) = LFloat then
        Exit(TParamValue.FromCurrency(AName, LAmount));
    end;
  end;

  Result := TParamValue.FromFloat(AName, LFloat);
end;

// 셀을 담을 필드 클래스의 이름. 필드가 없으면(AField nil) 그 타입으로 만들어질 클래스.
function CellFieldClassName(AField: TField; AType: TFieldType): string;
begin
  if Assigned(AField) then
    Result := AField.ClassName
  else
    Result := DefaultFieldClasses[AType].ClassName;
end;

type
  // 읽은 숫자가 필드에 다 들어갔는지 볼지. 자릿수를 모르는 열과 식(ccExpression)은 느슨하게 본다
  TCellCheck = (ccNone, ccExpression, ccColumn);

function CellCheckOf(const AColumn: TResultColumn): TCellCheck;
begin
  Result := if not IsDecimalColumn(AColumn) then ccNone
    else if (PrecisionOfColumn(AColumn) > 0) or (DecimalsOfColumn(AColumn) >= 0) then ccColumn
    else ccExpression;
end;

{ RaiseOnDecimalLoss: 서버가 준 DECIMAL 의 숫자가 필드에 다 들어갔는지. 15자를 넘지 않는 글은 재지 않는다 — 대부분의 셀이
  여기서 끝난다.
  주의: 식의 1/3 은 0.33333333333333333333 으로 온다. 끝자리까지 견주면 나눗셈이 든 조회마다 열리지 않는다. }
procedure CheckCellDigits(const ACell: string; const ADef: TMemoryFieldDef; AField: TField; const AValue: Variant; ACheck: TCellCheck);
const
  COMPARED_DECIMALS = 4;
begin
  if ACheck = ccNone then
    Exit;

  var LIsFloat := ADef.DataType = ftFloat;
  if LIsFloat and (Length(ACell) <= EXACT_DIGITS) then
    Exit;

  { 정확한 것이 분명한 나머지: Currency 로 읽은 소수 넷째 자리까지의 금액, Double 이 모두 담는 2^53 까지의 정수 }
  var LPoint := Pos('.', ACell);
  if (VarType(AValue) = varCurrency) and ((LPoint = 0) or (Length(ACell) - LPoint <= 4)) then
    Exit;

  var LWhole: Int64;
  if LIsFloat and (LPoint = 0) and TryStrToInt64(ACell, LWhole) and (Abs(LWhole) <= Int64(1) shl 53) then
    Exit;

  var LExact: TDecimal;
  if VarIsNull(AValue) or not TDecimal.TryParse(ACell, LExact) then
    Exit;

  var LKept := VarToDecimal(AValue);
  if LKept = LExact then
    Exit;

  if (ACheck = ccExpression) and (LKept.Round(COMPARED_DECIMALS) = LExact.Round(COMPARED_DECIMALS)) then
    Exit;

  raise EDecimalLoss.Create(SRes(@SDigitsLostInField, [ADef.Name, ACell, CellFieldClassName(AField, ADef.DataType), LKept.ToString]));
end;

// 서버가 준 숫자 글자 → 십진수 필드의 값(점으로 적은 글). 숫자가 아니면 Null. TBcd 에 담지 못할 만큼 길면 알린다.
procedure ReadBcdCell(const ACell: string; const ADef: TMemoryFieldDef; var AValue: Variant);
begin
  // 대부분은 이미 담을 모양이다: -12.34
  var LPlain := (ACell <> '') and (Length(ACell) < BCD_DIGITS);
  var LPoints := 0;
  for var I := 1 to Length(ACell) do
  begin
    if not LPlain then
      Break;

    case ACell[I] of
      '0'..'9': ;
      '-': LPlain := (I = 1) and (Length(ACell) > 1) and (ACell[2] <> '.');
      '.':
        begin
          Inc(LPoints);
          LPlain := (I > 1) and (I < Length(ACell)) and (LPoints = 1);
        end;
    else
      LPlain := False;
    end;
  end;

  if LPlain then
  begin
    AValue := ACell;
    Exit;
  end;

  var LNumber: TDecimal;
  if not TDecimal.TryParse(Trim(ACell), LNumber) then
  begin
    AValue := Null;
    Exit;
  end;

  if (LNumber.IntegerDigits + LNumber.Decimals > BCD_DIGITS) or (LNumber.Decimals > BCD_DECIMALS) then
    raise EDecimalLoss.Create(SRes(@SNumberTooLongForField, [ADef.Name, ACell]));

  AValue := LNumber.ToString;
end;

// 서버가 준 숫자 글자 → 셀 값. 금액이면 Double 을 거치지 않는다. 숫자가 아니면 Null. Currency 를 넘는 금액은 알린다.
procedure ReadNumberCell(const ACell: string; const ADef: TMemoryFieldDef; AField: TField; const ASettings: TFormatSettings;
  var AValue: Variant);
begin
  var LAmount: Currency;
  if (ADef.DataType in [ftCurrency, ftBCD]) and TryStrToCurr(ACell, LAmount, ASettings) then
  begin
    AValue := LAmount;
    Exit;
  end;

  var LFloat: Double;
  if not TryStrToFloat(ACell, LFloat, ASettings) then
    AValue := Null
  else
  if (ADef.DataType in [ftCurrency, ftBCD]) and not TryFloatToCurr(LFloat, LAmount) then
    raise EDatabaseError.Create(SRes(@SValueBeyondField, [ADef.Name, ACell, CellFieldClassName(AField, ADef.DataType),
      TFMTBCDField.ClassName]))
  else
  if TryCurrBeyondFloat(ACell, LFloat, LAmount, ASettings) then
    AValue := LAmount
  else
    AValue := LFloat;
end;

// OUT 으로 받은 숫자 → 파라미터. 서버가 준 십진 글자가 있으면 그대로 쓴다.
procedure TakeOutNumber(AParam: TParam; const AValue: TParamValue);
begin
  var LAmount: Currency;
  if AValue.IsDecimal then
  begin
    case AParam.DataType of
      ftFMTBcd:
        begin
          var LNumber: TBcd;
          if TryStrToBCD(AnsiString(AValue.Value), LNumber, TFormatSettings.Invariant) then
          begin
            AParam.AsFMTBCD := LNumber;
            Exit;
          end;
        end;
      ftCurrency, ftBCD:
        if TryStrToCurr(AValue.Value, LAmount, TFormatSettings.Invariant) then
        begin
          AParam.AsCurrency := LAmount;
          Exit;
        end;
    end;

    if TryCurrBeyondFloat(AValue.Value, AValue.FloatValue, LAmount, TFormatSettings.Invariant) then
    begin
      AParam.AsCurrency := LAmount;
      Exit;
    end;
  end;

  AParam.AsFloat := AValue.FloatValue;
end;

// TField → TParamValue 변환(DataType 기준 팩토리 디스패치, ParamToSCValue 의 TField 판).
//   Master/Detail 자동 바인딩 전용 — FParams 엔트리를 mutate 하지 않고 매 조회마다 transient 값을 만든다.
function FieldToSCValue(AField: TField; const AName: string): TParamValue;
begin
  if AField.IsNull then
  begin
    Exit(TParamValue.FromNull(AName));
  end;

  case AField.DataType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftByte, ftShortint, ftLongWord:
      Result := TParamValue.FromInt(AName, AField.AsLargeInt);
    ftBCD:
      Result := TParamValue.FromCurrency(AName, AField.AsCurrency);
    ftFMTBcd:
      Result := TParamValue.FromDecimal(AName, string(BCDToStr(AField.AsBCD, TFormatSettings.Invariant)));
    ftFloat, ftCurrency:
      Result := RealFieldParam(AName, AField);
    ftSingle, ftExtended:
      Result := TParamValue.FromFloat(AName, AField.AsFloat);
    ftBoolean:
      Result := TParamValue.FromBool(AName, AField.AsBoolean);
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := TParamValue.FromDateTime(AName, AField.AsDateTime);
    ftBlob, ftBytes, ftVarBytes, ftGraphic:
      Result := TParamValue.FromBlob(AName, AField.AsBytes);
  else
    Result := TParamValue.FromText(AName, AField.AsString);
  end;
end;

// 정수가 필드의 범위에 드는지. 짧은 정수 필드는 긴 정수의 버퍼를 앞에서부터 읽어, 넘는 값이 다른 수로 보인다.
function FitsIntegerField(AValue: Int64; AType: TFieldType): Boolean;
begin
  case AType of
    ftSmallint:
      Result := (AValue >= Low(Smallint)) and (AValue <= High(Smallint));
    ftInteger:
      Result := (AValue >= Low(Integer)) and (AValue <= High(Integer));
  else
    Result := True;
  end;
end;

// 서버가 준 글자 → 정수 필드의 값. 숫자인데 정수 필드에 담을 수 없으면(소수가 있거나 필드의 범위를 넘으면) 알린다 —
//   조용히 빈 값이 되면 틀린 합계가 그대로 쓰인다. 숫자가 아닌 글(SQLite 의 느슨한 열)은 빈 값으로 둔다.
procedure ReadIntegerCell(const ACell: string; const ADef: TMemoryFieldDef; AField: TField; var AValue: Variant);
begin
  var LType := if Assigned(AField) then AField.DataType else ADef.DataType;
  var LInteger: Int64;
  if TryStrToInt64(ACell, LInteger) then
  begin
    if not FitsIntegerField(LInteger, LType) then
      raise EDatabaseError.Create(SRes(@SValueBeyondField, [ADef.Name, ACell, CellFieldClassName(AField, ADef.DataType),
        TLargeintField.ClassName]));

    AValue := LInteger;
    Exit;
  end;

  var LNumber: TDecimalNumber;
  if not TryParseDecimal(ACell, LNumber) then
  begin
    AValue := Null;
    Exit;
  end;

  // 5.000 은 정수 5 다
  var LPoint := Pos('.', LNumber.Text);
  if (LPoint > 0) and (Copy(LNumber.Text, LPoint + 1, MaxInt).Trim(['0']) <> '') then
    raise EDatabaseError.Create(SRes(@SFractionInIntegerField, [ADef.Name, ACell, CellFieldClassName(AField, ADef.DataType)]));

  if LPoint > 0 then
    SetLength(LNumber.Text, LPoint - 1);
  var LInInt64 := TryStrToInt64(LNumber.Text, LInteger);
  if not LInInt64 or not FitsIntegerField(LInteger, LType) then
    raise EDatabaseError.Create(SRes(@SValueBeyondField, [ADef.Name, ACell, CellFieldClassName(AField, ADef.DataType),
      if LInInt64 then TLargeintField.ClassName else TFMTBCDField.ClassName]));

  AValue := LInteger;
end;

// TParam → TParamValue 변환(DataType 기준 팩토리 디스패치). BuildExecutionSQL 이 사용한다.
function ParamToSCValue(AParam: TParam): TParamValue;
begin
  { 나오는 값을 받는 파라미터(insert ... returning id into :id): 받을 타입만 알린다 }
  if AParam.ParamType in [ptOutput, ptResult] then
  begin
    case AParam.DataType of
      ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftByte, ftShortint, ftLongWord:
        Exit(TParamValue.FromOut(AParam.Name, pkInteger));
      ftFloat, ftCurrency, ftSingle, ftBCD, ftFMTBcd, ftExtended:
        Exit(TParamValue.FromOut(AParam.Name, pkFloat));
    else
      Exit(TParamValue.FromOut(AParam.Name, pkText));
    end;
  end;

  if AParam.IsNull then
  begin
    Exit(TParamValue.FromNull(AParam.Name));
  end;

  case AParam.DataType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftByte, ftShortint, ftLongWord:
      Result := TParamValue.FromInt(AParam.Name, AParam.AsLargeInt);
    ftFloat, ftCurrency, ftSingle, ftBCD, ftFMTBcd, ftExtended:
      if (VarType(AParam.Value) = varCurrency) or VarIsFMTBcd(AParam.Value) then
        Result := NumberParam(AParam.Name, AParam.Value)
      else
        Result := TParamValue.FromFloat(AParam.Name, AParam.AsFloat);
    ftBoolean:
      Result := TParamValue.FromBool(AParam.Name, AParam.AsBoolean);
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := TParamValue.FromDateTime(AParam.Name, AParam.AsDateTime);
    ftBlob, ftBytes, ftVarBytes, ftGraphic:
      Result := TParamValue.FromBlob(AParam.Name, AParam.AsBytes);
  else
    Result := TParamValue.FromText(AParam.Name, AParam.AsString);
  end;
end;

{$REGION 'TMacro'}

function TMacro.GetDisplayName: string;
begin
  if FName <> '' then
    Result := FName
  else
    Result := inherited GetDisplayName;
end;

procedure TMacro.Assign(ASource: TPersistent);
begin
  if ASource is TMacro then
  begin
    var LSrc := TMacro(ASource);
    FName := LSrc.FName;
    Value := LSrc.FValue;   // 세터 경유 — Owner(TQuery) 의 Prepare 캐시 무효화 훅과 일관
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TMacro.SetValue(const AValue: string);
begin
  if FValue <> AValue then
  begin
    FValue := AValue;
    Changed(False);   // TMacros.Update 경유 — Owner(TQuery).Unprepare 호출
  end;
end;

{$ENDREGION}

{$REGION 'TMacros'}

constructor TMacros.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TMacro);
end;

function TMacros.Add: TMacro;
begin
  Result := TMacro(inherited Add);
end;

function TMacros.FindMacro(const AName: string): TMacro;
begin
  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].Name, AName) then
    begin
      Exit(Items[I]);
    end;
  end;

  Result := nil;
end;

function TMacros.MacroByName(const AName: string): TMacro;
begin
  Result := FindMacro(AName);
  if Result = nil then
  begin
    raise EDatabaseError.Create(SRes(@SMacroNotFound, [AName]));
  end;
end;

function TMacros.GetItem(AIndex: Integer): TMacro;
begin
  Result := TMacro(inherited Items[AIndex]);
end;

procedure TMacros.SetItem(AIndex: Integer; AValue: TMacro);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TMacros.Update(AItem: TCollectionItem);
begin
  // 항목 추가/삭제(구조 변경) 또는 TMacro.SetValue 의 Changed 경유로 호출된다.
  //   Owner 는 항상 TQuery(생성 시 Self 로 고정) — is 가드는 방어적 안전장치.
  if not (Owner is TCustomQuery) then
  begin
    Exit;
  end;

  var LQuery := TCustomQuery(Owner);
  if not (csDestroying in LQuery.ComponentState) then
  begin
    LQuery.Unprepare;
  end;
end;

{$ENDREGION}

{$REGION 'TTable'}

procedure TTable.DoBeforeOpen;
begin
  if Trim(TableName) = '' then
  begin
    raise EDatabaseError.Create(SRes(@STableNameEmpty));
  end;

  { the statement in the open database's own quoting: the same component on any DBMS }
  if Database <> nil then
  begin
    ForgetStoredNames;
    SQL.Text := 'SELECT * FROM ' + SavedTable(Database.Connection, Database.Lease.Provider.Dialect);
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TCustomQuery'}

function TCustomQuery.IsParamsStored: Boolean;
begin
  Result := Params.Count > 0;
end;

function TCustomQuery.GetParamCount: Integer;
begin
  Result := FParams.Count;
end;

function TCustomQuery.IsMacrosStored: Boolean;
begin
  Result := Macros.Count > 0;
end;

constructor TCustomQuery.Create(AOwner: TComponent);
begin
  inherited;

  FMasterLink := TQueryMasterLink.Create(Self);
  FSQL := TStringList.Create;
  TStringList(FSQL).OnChange := SQLChanged;
  FSQLInsert := TStringList.Create;
  FSQLUpdate := TStringList.Create;
  FSQLDelete := TStringList.Create;
  FParams := TParams.Create(Self);
  FParamCheck := True;
  FParamLists := TDictionary<string, TArray<TParamValue>>.Create;
  FMacros := TMacros.Create(Self);

  // MyBatis 매퍼 서브프로퍼티 — OnChange 를 실제로 배선한다(조사 §5.2 미완성 갭 반복 금지).
  FMapper := TMapper.Create(Self);
  FMapper.OnChange := MapperChanged;

  // 즉시(write-through) 모드가 기본 — 엔진 기본 LogChanges=True 를 TQuery 만 꺼서
  //   추적 오버헤드 없이 Post/Delete 마다 DB 로 직접 반영한다. (단독 TMemoryTable 은 무영향)
  FCachedUpdates := False;
  LogChanges := False;
  UpdateMode := upWhereKeyOnly;

  // 전량 적재가 기본 — 아직 Open 되지 않은 상태에서도 "로드분=전체" 로 취급한다.
  FFetchAll := True;
  FFetchDefaults := True;
  FAllFetched := True;
end;

destructor TCustomQuery.Destroy;
begin
  SetMasterSource(nil);

  // 소멸 중 MapperChanged 재진입 차단: FParams/FParamLists 해제가 FMapper 해제보다 먼저
  //   일어나므로, 그 사이 FMapper.OnChange(=MapperChanged)가 발화하면 이미 해제된 필드에
  //   접근할 위험이 있다(현재는 FXml.Free 가 OnChange 를 발화하지 않아 도달 불가하나 방어적으로 차단).
  if FMapper <> nil then
  begin
    FMapper.OnChange := nil;
  end;

  // 지연 큐잉된 DetailDelay 디바운스 클로저가 소멸 후 Self 에 접근하지 않도록 무효화.
  //   토큰 자체는 클로저가 별도로 강참조를 들고 있으면 계속 생존한다(UAF 아님).
  if FDetailToken <> nil then
  begin
    FDetailToken.Cancelled := True;
    FDetailToken := nil;
  end;

  FreeAndNil(FMasterLink);
  FreeAndNil(FParams);
  FreeAndNil(FParamLists);
  FreeAndNil(FMacros);
  FreeAndNil(FMapper);
  FreeAndNil(FMapperLocal);
  FSQL.Free;
  FSQLInsert.Free;
  FSQLUpdate.Free;
  FSQLDelete.Free;

  inherited;
end;

procedure TCustomQuery.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  if Operation = opRemove then
  begin
    if AComponent = FConnection then
    begin
      FConnection := nil;
    end;

    if AComponent = FMasterSource then
    begin
      FMasterSource := nil;
      if FMasterLink <> nil then
        FMasterLink.DataSource := nil;
    end;
  end;
end;

procedure TCustomQuery.SetConnection(AValue: TDatabase);
begin
  if FConnection <> AValue then
  begin
    if Active then
      Close;

    if FConnection <> nil then
      FConnection.RemoveFreeNotification(Self);

    FConnection := AValue;
    // the mapper is read for the driver of the database (databaseId statements)
    FreeAndNil(FMapperLocal);
    if FConnection <> nil then
      FConnection.FreeNotification(Self);
  end;
end;

procedure TCustomQuery.SetSQL(AValue: TStrings);
begin
  FSQL.Assign(AValue);
end;

procedure TCustomQuery.SetSQLInsert(AValue: TStrings);
begin
  FSQLInsert.Assign(AValue);
end;

procedure TCustomQuery.SetSQLUpdate(AValue: TStrings);
begin
  FSQLUpdate.Assign(AValue);
end;

procedure TCustomQuery.SetSQLDelete(AValue: TStrings);
begin
  FSQLDelete.Assign(AValue);
end;

function TCustomQuery.CustomModifySQL(ASQL: TStrings; const ADelta: TDeltaRecord;
  var AParams: TArray<TParamValue>): string;

  function FieldTypeOf(const AName: string): TFieldType;
  begin
    Result := DeltaFieldType(AName);
  end;

  function ValueOf(const AName: string; const AValues: TArray<Variant>; out AValue: Variant): Boolean;
  begin
    for var I := 0 to High(ADelta.FieldNames) do
      if SameText(ADelta.FieldNames[I], AName) and (I < Length(AValues)) then
      begin
        AValue := AValues[I];
        Exit(True);
      end;
    Result := False;
  end;

  procedure Bind(const AParamName: string; const AValue: Variant; AType: TFieldType);
  begin
    AParams := AParams + [DeltaParam(AParamName, AValue, AType)];
  end;

begin
  Result := '';
  if (ASQL = nil) or (Trim(ASQL.Text) = '') then
    Exit;
  Result := Trim(ASQL.Text);
  { what the statement names: :Field the row's new value, :OLD_Field the one before }
  var LBound: TArray<string> := nil;
  for var LName in ExtractSqlNames(Result, ':') do
  begin
    var LValue: Variant;
    var LKnown := False;
    var LHas := False;
    for var LDone in LBound do
      if SameText(LDone, LName) then
        LHas := True;
    if LHas then
      Continue;
    if (ADelta.Status <> susDeleted) and not LName.StartsWith('OLD_', True) and ValueOf(LName, ADelta.CurrentValues, LValue) then
    begin
      var LBefore: Variant;
      if not ValueOf(LName, ADelta.OriginalValues, LBefore) or not SameFieldValue(LBefore, LValue) then
        CheckSavedNumber(LName, LValue);
      Bind(LName, LValue, FieldTypeOf(LName));
      LKnown := True;
    end
    else
    if LName.StartsWith('OLD_', True) then
    begin
      var LField := LName.Substring(4);
      LKnown := ValueOf(LField, ADelta.OriginalValues, LValue);
      if LKnown then
        Bind(LName, LValue, FieldTypeOf(LField));
    end
    else
    begin
      LKnown := ValueOf(LName, ADelta.CurrentValues, LValue);
      if LKnown then
        Bind(LName, LValue, FieldTypeOf(LName));
    end;
    if LKnown then
      LBound := LBound + [LName];
  end;
end;

procedure TCustomQuery.SetParamCheck(AValue: Boolean);
begin
  if FParamCheck <> AValue then
  begin
    FParamCheck := AValue;
    if FParamCheck then
    begin
      RebuildParams;
    end;
  end;
end;

procedure TCustomQuery.SetParams(AValue: TParams);
begin
  FParams.AssignValues(AValue);
end;

procedure TCustomQuery.SetMacros(AValue: TMacros);
begin
  FMacros.Assign(AValue);
end;

procedure TCustomQuery.SQLChanged(Sender: TObject);
begin
  if Active then
  begin
    Close;
  end;

  Unprepare;
  RebuildParams;
  RebuildMacros;
end;

procedure TCustomQuery.SetMapper(AValue: TMapper);
begin
  FMapper.Assign(AValue);
end;

procedure TCustomQuery.MapperChanged(ASender: TObject);
begin
  if Active then
  begin
    Close;
  end;

  Unprepare;
  // 인라인 로컬 매퍼 캐시 무효화 — 다음 실행에서 최신 Xml 로 재파싱한다.
  FreeAndNil(FMapperLocal);
  RebuildParams;
end;

procedure TCustomQuery.EnsureLocalMapper;
begin
  if FMapperLocal = nil then
  begin
    FMapperLocal := TMyBatis.Create;
    if Assigned(FConnection) then
      FMapperLocal.DatabaseId := DriverDatabaseId(FConnection.Driver);
    FMapperLocal.LoadMapperString(FMapper.Xml.Text);
  end;
end;

procedure TCustomQuery.ResolveMapper(out AMb: TMyBatis; out AStmtId: string);
begin
  // 매퍼 모드 — StatementId 는 항상 우선 대상 지정자.
  //   Xml(인라인) 이 있으면 로컬 매퍼로 파싱하고, StatementId 가 지정됐으면 그 id 로,
  //   비었으면 단일 statement(빈 id)로 BuildSQL 한다. 예외는 Xml/StatementId 가
  //   둘 다 빈 경우(SQL 원천이 전혀 없는 경우)에만 발생한다.
  var LHasXml := FMapper.Xml.Count > 0;
  var LHasId := FMapper.StatementId <> '';
  if (not LHasXml) and (not LHasId) then
  begin
    raise EDatabaseError.Create(SRes(@SMapperActiveXmlAndStatementIdBothEmpty));
  end;

  if LHasXml then
  begin
    // 인라인 Xml — 로컬 엔진으로 파싱. 단일 statement 면 빈 id, <mapper> 래퍼면 StatementId 로
    //   대상 statement 를 선택한다.
    EnsureLocalMapper;
    AMb := FMapperLocal;
    AStmtId := FMapper.StatementId;
  end
  else
  begin
    // Xml 없이 StatementId 만 지정 — 전역 레지스트리 등록 statement.
    if Assigned(FConnection) then
      AMb := TMyBatisRegistry.Instance.MapperFor(DriverDatabaseId(FConnection.Driver))
    else
      AMb := TMyBatisRegistry.Instance.Mapper;
    AStmtId := FMapper.StatementId;
  end;
end;

function TCustomQuery.PeekMapperKind: TMyBatisStmtKind;
begin
  var LMb: TMyBatis;
  var LStmtId: string;
  try
    ResolveMapper(LMb, LStmtId);
    Result := LMb.StatementKind(LStmtId);
  except
    on E: EMyBatisError do
    begin
      // 매퍼 엔진 예외(잘못된 StatementId·malformed Xml 등)를 컴포넌트 경계 예외로
      //   단일화한다 — EDatabaseError 만 잡는 소비자가 놓치지 않도록. 원본 메시지는 보존.
      raise EDatabaseError.Create(E.Message);
    end;
  end;
end;

procedure TCustomQuery.RebuildParams;
begin
  if not FParamCheck then
  begin
    Exit;
  end;

  // 매퍼 활성 + 인라인 Xml 이면 '#{name}' 토큰 기준(정적 텍스트 스캔)으로, 매퍼 활성 + 레지스트리
  //   모드(Xml 없이 StatementId 만 지정)면 엔진에 등록된 statement 트리에서 StatementParamNames 로,
  //   매퍼 비활성이면 고전 SQL 의 ':name' 기준으로 파라미터를 재생성한다(동일 이름 파라미터는 기존 값 보존).
  var LNames: TArray<string>;
  if (FMapper <> nil) and FMapper.Active and (FMapper.Xml.Count > 0) then
  begin
    LNames := ExtractMapperParamNames(FMapper.Xml.Text);
  end
  else
  if (FMapper <> nil) and FMapper.Active and (FMapper.StatementId <> '') then
  begin
    // 레지스트리 모드 — statement 가 아직 등록 전이거나 파싱 오류일 수 있으므로(디자인타임/SQL
    //   변경 훅) 조용히 파라미터 미생성으로 처리한다. 실행 시점 BuildExecutionSQL(ResolveMapper) 이
    //   같은 조건에서 정식 예외를 던진다.
    try
      var LMb: TMyBatis;
      var LStmtId: string;
      ResolveMapper(LMb, LStmtId);
      LNames := LMb.StatementParamNames(LStmtId);
    except
      // statement 미등록 예외만 흡수한다. 그 외 예기치 못한 예외는 그대로 전파한다.
      on EMyBatisError do
      begin
        LNames := [];
      end;
    end;
  end
  else
  begin
    LNames := ExtractSqlNames(FSQL.Text, ':');
  end;

  var LOld := TParams.Create(nil);
  try
    LOld.Assign(FParams);
    FParams.Clear;
    for var LName in LNames do
    begin
      var LParam := TParam(FParams.Add);
      LParam.Name := LName;
      var LPrev := LOld.FindParam(LName);
      if LPrev <> nil then
      begin
        LParam.Assign(LPrev);
        LParam.Name := LName;   // Assign 이 이름까지 복사하므로 재확정(동일하지만 명시)
      end;
    end;
  finally
    LOld.Free;
  end;
end;

procedure TCustomQuery.RebuildMacros;
begin
  var LOld := TMacros.Create(nil);
  try
    LOld.Assign(FMacros);
    FMacros.Clear;
    for var LName in ExtractSqlNames(FSQL.Text, '&') do
    begin
      var LMacro := FMacros.Add;
      LMacro.Name := LName;
      var LPrev := LOld.FindMacro(LName);
      if LPrev <> nil then
      begin
        LMacro.Value := LPrev.Value;
      end;
    end;
  finally
    LOld.Free;
  end;
end;

function TCustomQuery.ApplyMacros(const ASQL: string): string;
var
  LBuilder: TStringBuilder;
  LLastPos: Integer;
begin
  if FMacros.Count = 0 then
  begin
    Exit(ASQL);
  end;

  LBuilder := TStringBuilder.Create;
  try
    LLastPos := 1;
    ScanSqlNames(ASQL, '&',
      procedure(APrefixPos, AStart, ALen: Integer)
      begin
        var LName := Copy(ASQL, AStart, ALen);
        var LMacro := FMacros.FindMacro(LName);
        if (LMacro = nil) or (LMacro.Value = '') then
        begin
          raise EDatabaseError.Create(SRes(@SMacroValueNotSet, [LName]));
        end;

        LBuilder.Append(Copy(ASQL, LLastPos, APrefixPos - LLastPos));
        LBuilder.Append(LMacro.Value);
        LLastPos := AStart + ALen;
      end);

    LBuilder.Append(Copy(ASQL, LLastPos, MaxInt));
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function TCustomQuery.FindParam(const AName: string): TParam;
begin
  Result := FParams.FindParam(AName);
end;

function TCustomQuery.MacroByName(const AName: string): TMacro;
begin
  Result := FMacros.MacroByName(AName);
end;

function TCustomQuery.ParamByName(const AName: string): TParam;
begin
  Result := FParams.FindParam(AName);
  if Result = nil then
  begin
    raise EDatabaseError.Create(SRes(@SParamNotFound, [AName]));
  end;
end;

procedure TCustomQuery.Prepare;
begin
  if FPrepared then
  begin
    Exit;
  end;

  FPreparedSql := ApplyMacros(FSQL.Text);
  FPreparedNames := ExtractSqlNames(FPreparedSql, ':');
  FPrepared := True;
end;

procedure TCustomQuery.Unprepare;
begin
  FPrepared := False;
  FPreparedSql := '';
  FPreparedNames := nil;
end;

procedure TCustomQuery.SetMasterSource(AValue: TDataSource);
begin
  if FMasterSource = AValue then
    Exit;

  if FMasterSource <> nil then
    FMasterSource.RemoveFreeNotification(Self);

  FMasterSource := AValue;
  // 자체 DataLink 로 master 변경을 구독 — master 의 OnDataChange 를 탈취하지 않는다.
  FMasterLink.DataSource := AValue;

  if FMasterSource <> nil then
    FMasterSource.FreeNotification(Self);
end;

function TCustomQuery.BuildExecutionSQL(out AParams: TArray<TParamValue>): string;
begin
  // 매퍼 비활성(기본) — 고전 SQL + Params 경로.
  if not FMapper.Active then
  begin
    Result := BuildClassicSQL(AParams);
    Exit;
  end;

  // 매퍼 모드 대상 엔진/statement id 결정 — PeekMapperKind 와 판단 로직을 공유한다(ResolveMapper).
  var LMb: TMyBatis;
  var LStmtId: string;
  try
    ResolveMapper(LMb, LStmtId);

    var LMbParams := BuildMyBatisParams;
    try
      Result := LMb.BuildSQL(LStmtId, LMbParams, AParams);
    finally
      LMbParams.Free;
    end;

    // Task 7(statement 종류 정합검사)용 — 이 태스크는 종류만 조회해 저장한다.
    FLastStmtKind := LMb.StatementKind(LStmtId);
  except
    on E: EMyBatisError do
    begin
      // PeekMapperKind 와 동일하게 매퍼 엔진 예외를 EDatabaseError 로 단일화한다(원본 메시지 보존).
      //   고전 모드(위의 Exit 분기)는 이 try 블록에 진입하지 않으므로 영향받지 않는다.
      raise EDatabaseError.Create(E.Message);
    end;
  end;
end;

function TCustomQuery.BuildClassicSQL(out AParams: TArray<TParamValue>): string;
var
  LList: TList<TParamValue>;
  LHasMaster: Boolean;
  LNames: TArray<string>;
begin
  if FPrepared then
  begin
    // Prepare 가 캐시한 치환 SQL·파라미터 이름을 그대로 재사용 — SQL/Macros 변경 시
    //   Unprepare 훅이 캐시를 무효화하므로 여기선 재계산하지 않는다.
    Result := FPreparedSql;
    LNames := FPreparedNames;
  end
  else
  begin
    // 매크로 치환 결과를 기준으로 파라미터를 파싱한다(매크로가 새 ':name' 을 만들어내는 경우도 처리).
    Result := ApplyMacros(FSQL.Text);
    LNames := ExtractSqlNames(Result, ':');
  end;

  LHasMaster := (FMasterSource <> nil) and (FMasterSource.DataSet <> nil) and FMasterSource.DataSet.Active;

  LList := TList<TParamValue>.Create;
  try
    // SQL 등장 순서대로 파라미터를 찾아 값을 채운다(ParamCheck=True 면 FParams 가 이미 동기화됨).
    for var LName in LNames do
    begin
      var LParam := FParams.FindParam(LName);
      if LParam = nil then
      begin
        raise EDatabaseError.Create(SRes(@SParamValueNotSet, [LName]));
      end;

      // Master/Detail — 사용자가 값을 지정하지 않은(IsNull且Bound=False) 파라미터만
      //   master 의 현재 행 필드로 채운다. FParams 엔트리는 그대로 두고(영속 Bound 오염 금지)
      //   바인딩 목록에는 로컬 transient 값을 add — 매 재조회마다 master 의 최신 행을 반영한다.
      if LHasMaster and LParam.IsNull and not LParam.Bound then
      begin
        var LMasterFld := FMasterSource.DataSet.FindField(LName);
        if LMasterFld <> nil then
        begin
          LList.Add(FieldToSCValue(LMasterFld, LName));
          Continue;
        end;
      end;

      LList.Add(ParamToSCValue(LParam));
    end;

    AParams := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TCustomQuery.BuildMyBatisParams: TMyBatisParams;
begin
  // FParams(+master/detail 필드 +FParamLists)를 MyBatis 파라미터로 정식 브리지한다.
  //   ParamToSCValue/FieldToSCValue 가 Blob 을 포함한 모든 종류를 처리하므로 SetParam 으로
  //   종류를 그대로 보존하고, foreach IN 절용 리스트는 SetListValues 로 그대로 전달한다.
  Result := TMyBatisParams.Create;
  try
    for var I := 0 to FParams.Count - 1 do
    begin
      var LParam := FParams[I];
      Result.SetParam(LParam.Name, ParamToSCValue(LParam));
    end;

    // foreach IN 절용 리스트 파라미터 — SetParamList 로 등록된 항목을 그대로 전달한다.
    for var LPair in FParamLists do
    begin
      Result.SetListValues(LPair.Key, LPair.Value);
    end;

    // Master/Detail 필드 자동 바인딩 — master 의 현재 행 필드를 이름 그대로 브리지한다.
    if (FMasterSource <> nil) and (FMasterSource.DataSet <> nil) and FMasterSource.DataSet.Active then
    begin
      var LMaster := FMasterSource.DataSet;
      for var I := 0 to LMaster.FieldCount - 1 do
      begin
        var LFld := LMaster.Fields[I];
        Result.SetParam(LFld.FieldName, FieldToSCValue(LFld, LFld.FieldName));
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TCustomQuery.SetParamList(const AName: string; const AValues: TArray<string>);
begin
  // 고전 모드(Mapper.Active=False)는 foreach 가 없으므로 리스트 파라미터 개념이 없다.
  if not FMapper.Active then
  begin
    raise EDatabaseError.Create(SRes(@SSetParamListMapperModeOnly));
  end;

  var LArr: TArray<TParamValue>;
  SetLength(LArr, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    LArr[I] := TParamValue.FromText(AName + '_' + IntToStr(I), AValues[I]);
  end;

  FParamLists.AddOrSetValue(AName, LArr);
end;

procedure TCustomQuery.SetParamList(const AName: string; const AValues: TArray<Int64>);
begin
  if not FMapper.Active then
  begin
    raise EDatabaseError.Create(SRes(@SSetParamListMapperModeOnly));
  end;

  var LArr: TArray<TParamValue>;
  SetLength(LArr, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    LArr[I] := TParamValue.FromInt(AName + '_' + IntToStr(I), AValues[I]);
  end;

  FParamLists.AddOrSetValue(AName, LArr);
end;

procedure TCustomQuery.ClearParamLists;
begin
  FParamLists.Clear;
end;

procedure TCustomQuery.AppendRowsFromQueryResult(AQR: TQueryResult);
var
  LValues: array of Variant;
  LCell: string;
  LFS: TFormatSettings;
  LDt: TDateTime;
begin
  if AQR = nil then
  begin
    Exit;
  end;

  LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';

  SetLength(LValues, Length(SchemaDefs));
  var LFields: TArray<TField> := nil;
  SetLength(LFields, Length(SchemaDefs));
  for var I := 0 to High(LFields) do
    LFields[I] := FindField(SchemaDefs[I].Name);

  // 저장하는 계산 필드는 서버가 같은 이름의 열을 보내도 처리기의 값이다 — 열 때와 새로 고칠 때가 같게
  var IsCalculatedHere: TFunc<TField, Boolean> :=
    function(AField: TField): Boolean
    begin
      Result := (AField <> nil) and (AField.FieldKind = fkInternalCalc) and IsWorkedOut(AField);
    end;
  var LChecks: TArray<TCellCheck> := nil;
  SetLength(LChecks, Length(AQR.Columns));
  if inherited ChecksDecimalLoss or (Assigned(FConnection) and FConnection.RaisesOnReadLoss) then
  begin
    for var I := 0 to High(LChecks) do
      LChecks[I] := CellCheckOf(AQR.Columns[I]);
  end;

  // 주의: 묶는다 — 정렬·필터가 켜진 채 새로 고침하면 행마다 뷰 전체를 다시 정렬했다(n² log n).
  BeginAppendBatch;
  try
    for var I := 0 to AQR.RowCount - 1 do
    begin
      var LPlace := 0;
      for var J := 0 to High(AQR.Columns) do
      begin
        if SameText(AQR.Columns[J].Name, ROWID_HIDDEN_COL) then
        begin
          Continue;
        end;

        if LPlace > High(SchemaDefs) then
        begin
          Break;
        end;

        var LSchemaIdx := LoadedFieldIndex(LPlace);

        LCell := AQR.Rows[I][J];
        if (LCell = NULL_MARKER) or IsCalculatedHere(LFields[LSchemaIdx]) then
          LValues[LSchemaIdx] := Null
        else
          case SchemaDefs[LSchemaIdx].DataType of
            ftInteger, ftSmallint, ftLargeint:
              begin
                ReadIntegerCell(LCell, SchemaDefs[LSchemaIdx], LFields[LSchemaIdx], LValues[LSchemaIdx]);
              end;
            ftFloat, ftCurrency, ftBCD, ftSingle:
              begin
                ReadNumberCell(LCell, SchemaDefs[LSchemaIdx], LFields[LSchemaIdx], LFS, LValues[LSchemaIdx]);
                if LChecks[J] <> ccNone then
                  CheckCellDigits(LCell, SchemaDefs[LSchemaIdx], LFields[LSchemaIdx], LValues[LSchemaIdx], LChecks[J]);
              end;
            ftFMTBcd:
              ReadBcdCell(LCell, SchemaDefs[LSchemaIdx], LValues[LSchemaIdx]);
            ftBoolean:
              begin
                // 드라이버별 boolean 직렬화 표현이 't'/'f'(PG), -1/0, 'Y'/'N' 등으로 다양해
                //   화이트리스트로 명시 매핑한다. 어디에도 안 맞으면 Null(모호한 추정 금지).
                var LTrimmed := Trim(LCell);
                if MatchText(LTrimmed, ['1', 'true', 't', 'y', 'yes', '-1']) then
                begin
                  LValues[LSchemaIdx] := True;
                end
                else
                if MatchText(LTrimmed, ['0', 'false', 'f', 'n', 'no']) then
                begin
                  LValues[LSchemaIdx] := False;
                end
                else
                begin
                  LValues[LSchemaIdx] := Null;
                end;
              end;
            ftDate, ftTime, ftDateTime, ftTimeStamp:
              begin
                if TryParseDbDateTime(LCell, LDt) then
                  LValues[LSchemaIdx] := LDt
                else
                  LValues[LSchemaIdx] := Null;
              end;
            ftBlob, ftBytes, ftVarBytes, ftGraphic:
              LValues[LSchemaIdx] := BlobCellValue(AQR, I, J);
          else
            LValues[LSchemaIdx] := LCell;
          end;
        Inc(LPlace);
      end;

      AppendRow(LValues);
    end;
  finally
    EndAppendBatch;
  end;
end;

procedure TCustomQuery.LoadFromQueryResult(AQR: TQueryResult);
var
  LSchema: TArray<TMemoryFieldDef>;
  LSize: Integer;
  LFt: TFieldType;
  LResultMap: TArray<TResultMapping>;
  LFieldName: string;
begin
  Clear;
  if AQR = nil then
  begin
    Exit;
  end;

  // 매퍼 모드면 resultMap(컬럼 별칭 + javaType 힌트)을 조회해 스키마 생성에 반영한다.
  //   고전 모드(FMapper.Active=False)는 조회하지 않아 기존 동작을 그대로 유지한다.
  if FMapper.Active then
  begin
    var LMb: TMyBatis;
    var LStmtId: string;
    ResolveMapper(LMb, LStmtId);
    LResultMap := LMb.ResultMapOf(LStmtId);
  end;

  // 스키마 — _rowid_ 자동 제외
  FDecimalColumns := nil;
  SetLength(LSchema, 0);
  for var I := 0 to High(AQR.Columns) do
  begin
    if SameText(AQR.Columns[I].Name, ROWID_HIDDEN_COL) then
    begin
      Continue;
    end;

    LFt := DeclTypeToFieldType(AQR.Columns[I].DeclType, LSize);
    { SQLite 의 정수는 어떤 이름으로 선언해도 64비트다. 32비트 필드로는 21억을 넘는 금액이 든 행을 열지 못한다. }
    if (LFt = ftInteger) and (FConnection <> nil) and (FConnection.Driver = dbSQLite) then
      LFt := ftLargeint;

    var LPrecision := 0;
    if IsDecimalColumn(AQR.Columns[I]) then
      LPrecision := PrecisionOfColumn(AQR.Columns[I]);

    // 짧은 것이 확실한 열만 Double 로 둔다. 정수로 읽는 NUMBER(19) 이하는 그대로다.
    if (LFt = ftFloat) and (FConnection <> nil) and FConnection.EnableBCD and IsDecimalColumn(AQR.Columns[I]) and
      ((LPrecision = 0) or (LPrecision > EXACT_DIGITS)) then
      LFt := ftFMTBcd;

    // resultMap 에 이 컬럼의 매핑이 있으면 property 명으로 치환 + FieldType 힌트 적용.
    //   매핑에 없는 컬럼은 원래 컬럼명·추론 타입을 그대로 유지한다.
    LFieldName := AQR.Columns[I].Name;
    for var J := 0 to High(LResultMap) do
    begin
      if SameText(LResultMap[J].Column, AQR.Columns[I].Name) then
      begin
        LFieldName := LResultMap[J].Prop;
        if LResultMap[J].FieldType <> ftUnknown then
        begin
          LFt := LResultMap[J].FieldType;
        end;

        Break;
      end;
    end;

    { SQLite 의 식(sum(amount))은 타입을 알리지 않아 글로 읽는다. 만들어 둔 숫자 필드가 있으면 그 필드의 숫자다. }
    if (LFt = ftString) and (AQR.Columns[I].DeclType = '') and (FindField(LFieldName) is TNumericField) then
    begin
      LFt := StoredTypeFor(FindField(LFieldName), ftFloat);
      LSize := 0;
    end
    else
      LFt := StoredTypeFor(FindField(LFieldName), LFt);
    if LFt = ftFMTBcd then
    begin
      LSize := DecimalsOfColumn(AQR.Columns[I]);
      LSize := if LSize < 0 then 0 else if LSize > BCD_DECIMALS then BCD_DECIMALS else LSize;
    end;

    if (LFt = ftString) and HasBlobColumn(AQR, I) then
    begin
      LFt := ftBlob;
      LSize := 0;
    end;

    if (LFt = ftString) and (LSize > 0) then
    begin
      FitStringField(AQR, I, LFt, LSize);
    end;

    SetLength(LSchema, Length(LSchema) + 1);
    LSchema[High(LSchema)] := TMemoryFieldDef.Make(LFieldName, LFt, LSize);
    if LFt in [ftBCD, ftFMTBcd] then
      LSchema[High(LSchema)].Precision := LPrecision;

    var LColumn: TColumnDecimals;
    LColumn.FieldName := LFieldName;
    LColumn.Decimals := DecimalsOfColumn(AQR.Columns[I]);
    LColumn.RoundedDigits := AQR.Columns[I].RoundedDigits;
    FDecimalColumns := FDecimalColumns + [LColumn];
  end;
  SetSchema(LSchema);

  AppendRowsFromQueryResult(AQR);
end;

procedure TCustomQuery.ApplyColumnDecimals;
begin
  for var LColumn in FDecimalColumns do
  begin
    var LField := FindField(LColumn.FieldName);
    if LField <> nil then
    begin
      LField.ColumnDecimals := LColumn.Decimals;
      LField.ColumnRoundedDigits := LColumn.RoundedDigits;
    end;
  end;
end;

function TCustomQuery.ChecksDecimalLoss: Boolean;
begin
  Result := inherited ChecksDecimalLoss or ((FConnection <> nil) and FConnection.RaiseOnDecimalLoss);
end;

procedure TCustomQuery.CheckSavedNumber(const AFieldName: string; var AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) or not ChecksDecimalLoss then
    Exit;

  var LField := FindField(AFieldName);
  if not (LField is TNumericField) or (LField.DecimalLimit < 0) then
    Exit;

  if VarType(AValue) in [varDouble, varSingle] then
  begin
    var LFloat: Double := AValue;
    var LRounded := FloatToColumn(LFloat, LField.DecimalLimit, VarType(AValue) = varSingle);
    CheckDecimalLoss(LField.DisplayName, LRounded, LField.DecimalLimit, LField.ColumnRoundedDigits);
    if LRounded.TryToDouble(LFloat) then
      AValue := LFloat;
    Exit;
  end;

  var LNumber := VarToDecimal(AValue);
  CheckDecimalLoss(LField.DisplayName, LNumber, LField.DecimalLimit, LField.ColumnRoundedDigits);
  if (FConnection <> nil) and (FConnection.Driver = dbSQLite) then
    CheckSqliteDigits(LField.DisplayName, LNumber);
end;

procedure TCustomQuery.CheckSentNumbers(var AParams: TArray<TParamValue>);
begin
  if not ChecksDecimalLoss then
    Exit;

  for var I := 0 to High(AParams) do
  begin
    var LValue := AParams[I];
    if LValue.Kind <> pkFloat then
      Continue;

    // The column of a parameter is not known: only one the program gave digits is checked. numeric(10,0) has a Precision
    // alone.
    var LParam := FParams.FindParam(LValue.Name);
    var LHasScale := (LParam <> nil) and ((LParam.Precision > 0) or (LParam.NumericScale > 0));
    if not LValue.IsDecimal then
    begin
      if LHasScale then
      begin
        var LRounded := FloatToColumn(LValue.FloatValue, LParam.NumericScale);
        CheckDecimalLoss(LValue.Name, LRounded, LParam.NumericScale);
        var LFloat: Double;
        if LRounded.TryToDouble(LFloat) and (LFloat <> LValue.FloatValue) then
          AParams[I] := TParamValue.FromFloat(LValue.Name, LFloat);
      end;
      Continue;
    end;

    var LNumber: TDecimal;
    if not TDecimal.TryParse(LValue.Value, LNumber) then
      Continue;

    if LHasScale then
      CheckDecimalLoss(LValue.Name, LNumber, LParam.NumericScale);
    if FConnection.Driver = dbSQLite then
      CheckSqliteDigits(LValue.Name, LNumber);
  end;
end;

function TCustomQuery.ExecuteSQLToResult(AWantsRows: Boolean): TQueryResult;
var
  LSQL: string;
  LParams: TArray<TParamValue>;
  LConn: IDatabaseConnection;
begin
  LConn := FConnection.Connection;
  if LConn = nil then
    raise EDatabaseError.Create('TQuery: Connection.Connection is nil');

  LSQL := BuildExecutionSQL(LParams);
  if not AWantsRows then
    CheckSentNumbers(LParams);
  BeginFullBlobs;
  try
    // RowsAffected 가 트리거의 행 수가 아니라 문장이 바꾼 행 수이게 한다. 여러 문장이면 어느 것의 수인지 알 수 없다.
    var Rowless: IDbRowlessRun;
    var Counting: IDbChangeCount;
    if not AWantsRows and IsSingleChange(LSQL) and Supports(LConn, IDbChangeCount, Counting) then
      Result := Counting.QueryCounted(LSQL, LParams)
    else
    if not AWantsRows and Supports(LConn, IDbRowlessRun, Rowless) then
      Result := Rowless.RunRowless(LSQL, LParams)
    else
    if Length(LParams) > 0 then
      Result := LConn.QueryResult(LSQL, LParams)
    else
      Result := LConn.QueryResult(LSQL);
    if not AWantsRows and (Result <> nil) and Result.Success then
      Result.Changes := RowsChangedBy(LSQL, Result.Changes);
  finally
    EndFullBlobs;
  end;
end;

function TCustomQuery.ExecutePagedSQLToResult: TQueryResult;
var
  LSQL: string;
  LParams: TArray<TParamValue>;
  LConn: IDatabaseConnection;
begin
  LConn := FConnection.Connection;
  if LConn = nil then
    raise EDatabaseError.Create('TQuery: Connection.Connection is nil');

  LSQL := BuildExecutionSQL(LParams);
  // provider 의 QueryResultPaged 는 파라미터 바인딩 오버로드가 없다(SCDatabaseProvider.pas:460)
  //   — Params/Macros 로 실제 바인딩할 값이 있으면 조용히 무시하는 대신 명시적으로 막는다.
  if Length(LParams) > 0 then
    raise EDatabaseError.Create(SRes(@SQueryFetchAllFalseParamBindingNotSupported));

  BeginFullBlobs;
  try
    Result := LConn.QueryResultPaged(LSQL, FFetchRows);
  finally
    EndFullBlobs;
  end;
end;

procedure TCustomQuery.CloseServerCursor;
var
  LConn: IDatabaseConnection;
begin
  if FConnection = nil then
  begin
    Exit;
  end;

  LConn := FConnection.Connection;
  if LConn = nil then
  begin
    Exit;
  end;

  LConn.CloseCursor;
end;

procedure TCustomQuery.InvalidatePartialCursor;
begin
  // 부분 페치 활성(열려 있고, FetchAll=False 로 아직 서버 커서가 소진되지 않음)일 때만 동작.
  if Active and (not FFetchAll) and (not FAllFetched) then
  begin
    // 같은 연결의 SQL 실행이 4/5 엔진에서 커서를 파괴하므로 명시 무효화 — 이후 FetchMore 는
    //   무통보 절단 대신 예외로 알린다.
    CloseServerCursor;
    FPartialCursorInvalidated := True;
  end;
end;

procedure TCustomQuery.ForEach(const AVisit: TProc);
begin
  if not Assigned(AVisit) then
    Exit;
  DisableControls;
  try
    First;
    while not Eof do
    begin
      AVisit();
      Next;
    end;
    First;
  finally
    EnableControls;
  end;
end;

procedure TCustomQuery.TakeStatement(const ASQL: string; const AParams: array of Variant);
begin
  Close;
  SQL.Text := ASQL;
  var Names := ExtractSqlNames(ApplyMacros(ASQL), ':');
  if Length(Names) <> Length(AParams) then
    raise EDatabaseError.Create(SRes(@SParamCountDiffers, [Length(Names), Length(AParams)]));
  for var I := 0 to High(AParams) do
    ParamByName(Names[I]).Value := AParams[I];
end;

function TCustomQuery.ExecSQL(const ASQL: string): Int64;
begin
  Close;
  SQL.Text := ASQL;
  Self.ExecSQL;
  Result := FRowsAffected;
end;

function TCustomQuery.ExecSQL(const ASQL: string; const AParams: array of Variant): Int64;
begin
  TakeStatement(ASQL, AParams);
  Self.ExecSQL;
  Result := FRowsAffected;
end;

procedure TCustomQuery.Open;
begin
  inherited Open;
end;

procedure TCustomQuery.Open(const ASQL: string);
begin
  Close;
  SQL.Text := ASQL;
  Open;
end;

procedure TCustomQuery.Open(const ASQL: string; const AParams: array of Variant);
begin
  TakeStatement(ASQL, AParams);
  Open;
end;

procedure TCustomQuery.ExecSQL;
var
  LQR: TQueryResult;
begin
  // statement kind 정합 검사(Task 7) — 매퍼 모드에서 select statement 를 ExecSQL 로 실행하면
  //   차단한다(고전 모드는 kind 개념이 없으므로 검사를 스킵한다).
  if FMapper.Active and (PeekMapperKind = skSelect) then
  begin
    raise EDatabaseError.Create(SRes(@SMapperStatementIsSelectUseOpen));
  end;

  // 부분 페치 중이면 이 실행이 같은 연결의 커서를 파괴하므로 먼저 무효화 표시한다(Close 가
  //   플래그를 리셋하더라도 부분 페치 dataset 은 곧바로 Close 되어 정직하게 소진된다).
  InvalidatePartialCursor;

  // 결과셋이 열려 있는 상태에서 실행하면 상태가 꼬이므로 먼저 닫는다(고전 TQuery 관례).
  if Active then
  begin
    Close;
  end;

  if FConnection = nil then
  begin
    raise EDatabaseError.Create(SRes(@SExecSqlConnectionNotSpecified));
  end;

  // 부분 fetch 중이던 페이징 커서가 남아있으면 이 연결의 다음 실행을 방해하지 않도록 정리한다
  //   (연결당 커서 1개 규약).
  CloseServerCursor;

  // 실패하면 아래에서 예외로 나간다 — 앞 실행의 행 수가 이 문의 것처럼 남지 않게 한다.
  FRowsAffected := 0;

  { 델파이처럼 ParamByName('id').ParamType := ptOutput 뒤 ExecSQL 하면 값이 그 파라미터로 돌아온다
    (Oracle 의 returning ... into, PL/SQL 의 out). 받는 길은 연결의 ExecuteBound 다 — 지원하지 않는
    드라이버는 거기서 예외를 낸다. }
  var LHasOutput := False;
  for var I := 0 to FParams.Count - 1 do
  begin
    if FParams[I].ParamType in [ptOutput, ptResult] then
    begin
      LHasOutput := True;
      Break;
    end;
  end;

  if LHasOutput then
  begin
    var LConn := FConnection.Connection;
    if LConn = nil then
    begin
      raise EDatabaseError.Create('TQuery: Connection.Connection is nil');
    end;

    var LParams: TArray<TParamValue>;
    var LSQL := BuildExecutionSQL(LParams);
    CheckSentNumbers(LParams);
    { 실패는 출력 파라미터가 없는 ExecSQL 과 같은 타입으로 }
    try
      FRowsAffected := RowsChangedBy(LSQL, LConn.ExecuteBound(LSQL, LParams));
    except
      on E: EDatabaseError do
        raise;
      on E: Exception do
        raise EDatabaseError.Create(SRes(@SExecSqlFailed, [E.Message]));
    end;

    for var I := 0 to High(LParams) do
    begin
      if LParams[I].Direction = pdIn then
      begin
        Continue;
      end;

      var LParam := FParams.FindParam(LParams[I].Name);
      if LParam = nil then
      begin
        Continue;
      end;

      if LParams[I].IsNull then
        LParam.Clear
      else
        case LParams[I].Kind of
          pkInteger:
            LParam.AsLargeInt := LParams[I].IntValue;
          pkFloat:
            TakeOutNumber(LParam, LParams[I]);
        else
          LParam.AsString := LParams[I].Value;
        end;
    end;

    Exit;
  end;

  // 연결 획득 + SQL/파라미터 빌드는 ExecuteSQLToResult 와 동일 경로를 재사용한다.
  LQR := ExecuteSQLToResult(False);
  try
    if LQR = nil then
    begin
      raise EDatabaseError.Create(SRes(@SExecSqlNoResult));
    end;

    if not LQR.Success then
    begin
      raise EDatabaseError.Create(SRes(@SExecSqlFailed, [LQR.ErrorMessage]));
    end;

    FRowsAffected := LQR.Changes;
  finally
    LQR.Free;
  end;
end;

procedure TCustomQuery.RequireResultSet(AQR: TQueryResult);
begin
  if (AQR = nil) or (Length(AQR.Columns) > 0) then
    Exit;

  { 이미 실행된 문장이다 — ExecSQL 이 남겼을 것을 남긴다 }
  FRowsAffected := AQR.Changes;
  raise ENoResultSet.Create(SRes(@SQueryNoResultSet, [AQR.Changes]));
end;

procedure TCustomQuery.SetActive(AValue: Boolean);
begin
  if AValue and not DesignOpensData and not (csLoading in ComponentState) and (FConnection <> nil) then
    Exit;
  inherited;
end;

procedure TCustomQuery.InternalOpen;
var
  LQR: TQueryResult;
begin
  // Connection 미지정, 또는 (SQL 비어있음 AND 매퍼 비활성) → 일반 메모리 데이터셋 모드.
  //   사용자가 SetSchema/AppendRow/LoadFromFile 로 직접 채울 수 있다. 매퍼 모드는 SQL 이
  //   비어 있어도 Mapper.Xml/StatementId 로 실행하므로 여기서 걸러내지 않는다.
  if (FConnection = nil) or ((Trim(FSQL.Text) = '') and (not FMapper.Active)) then
  begin
    inherited InternalOpen;
    Exit;
  end;

  // statement kind 정합 검사(Task 7) — 매퍼 모드에서 비-select statement 를 Open 하면
  //   차단한다(고전 모드는 kind 개념이 없으므로 검사를 스킵한다).
  if FMapper.Active and (PeekMapperKind <> skSelect) then
  begin
    raise EDatabaseError.Create(SRes(@SMapperStatementNotSelectUseExecSql));
  end;

  // 재Open 시 이전 부분 fetch(다른 Open 세션)의 커서가 남아있으면 정리한다
  //   (연결당 커서 1개 규약 — QueryResultPaged 는 시작 시 자동으로도 정리하지만,
  //   FetchAll=True 경로는 그 자동 정리를 타지 않으므로 여기서 명시적으로 처리한다).
  CloseServerCursor;

  // 재조회(Open)는 새 커서를 여므로 이전 무효화 상태를 리셋한다.
  FPartialCursorInvalidated := False;

  if FFetchAll then
  begin
    LQR := ExecuteSQLToResult;
    try
      // 프로바이더는 예외 대신 Success=False/ErrorMessage 로 실패를 보고하므로 반드시 검사한다.
      //   미검사 시 오류 SQL 이 빈 데이터셋으로 정상 오픈된 것처럼 은폐된다.
      if (LQR <> nil) and (not LQR.Success) then
        raise EDatabaseError.Create(SRes(@SQueryExecuteFailed, [LQR.ErrorMessage]));

      RequireResultSet(LQR);
      LoadFromQueryResult(LQR);
    finally
      LQR.Free;
    end;

    FAllFetched := True;
  end
  else
  begin
    LQR := ExecutePagedSQLToResult;
    try
      if (LQR <> nil) and (not LQR.Success) then
        raise EDatabaseError.Create(SRes(@SQueryExecuteFailed, [LQR.ErrorMessage]));

      RequireResultSet(LQR);
      LoadFromQueryResult(LQR);
      FAllFetched := (LQR = nil) or (not LQR.HasMore);
    finally
      LQR.Free;
    end;
  end;

  FMasterKey := CurrentMasterKey;
  FMasterKeyChanged := False;
  inherited InternalOpen;
  ApplyColumnDecimals;
end;

procedure TCustomQuery.InternalRefresh;
var
  LQR: TQueryResult;
begin
  // Connection 없거나 (SQL 없음 AND 매퍼 비활성) 이면 메모리 모드 — base 동작(no-op).
  if (FConnection = nil) or ((Trim(FSQL.Text) = '') and (not FMapper.Active)) then
  begin
    inherited InternalRefresh;
    Exit;
  end;

  if not FRereading then
  begin
    CheckNoUnsentChanges;
  end;

  // Refresh 는 항상 전량 재조회(ExecuteSQLToResult, 비-paged) — 이전 부분 fetch 로 남아있을
  //   수 있는 커서를 먼저 정리한다(연결당 커서 1개 규약).
  CloseServerCursor;

  LQR := ExecuteSQLToResult;
  try
    if (LQR <> nil) and (not LQR.Success) then
      raise EDatabaseError.Create(SRes(@SQueryRefreshFailed, [LQR.ErrorMessage]));

    // 활성 상태이므로 Close 하지 않고(필드/스키마 바인딩 유지) 행만 in-place 재적재한다.
    //   동일 SQL 재실행이라 스키마는 불변으로 가정. reintroduce Refresh 를 제거하고 이 가상
    //   메서드로 일원화해 TDataSet 참조로 호출해도 SQL 이 재실행되게 한다.
    DisableControls;
    try
      ClearDataKeepFields;
      AppendRowsFromQueryResult(LQR);
    finally
      EnableControls;
    end;

    // Refresh 는 항상 전량 재조회이므로 부분 로드 상태를 벗어난다.
    FAllFetched := True;
    // 전량 재조회로 부분 페치 상태가 사라지므로 무효화 플래그도 리셋한다.
    FPartialCursorInvalidated := False;
    FMasterKey := CurrentMasterKey;
    FMasterKeyChanged := False;
  finally
    LQR.Free;
  end;
end;

procedure TCustomQuery.InternalClose;
begin
  FMasterKey := '';
  FMasterKeyChanged := False;
  inherited InternalClose;

  { 주의: 비워도 될 때만 비운다. 클론은 원본의 저장소를 빌려 볼 뿐이라 비울 것이 없고, 원본도 클론이 살아 있는
    동안에는 그 저장소를 다른 커서가 보고 있다 — 그때 Clear 는 예외를 낸다. 닫기(와 해제)가 예외로 끝나면 안 된다. }
  if CanClearStore then
  begin
    Clear;
  end;

  // 부분 fetch 중이던(AllFetched=False) 커서가 남아있으면 정리한다 — 멱등 호출이라
  //   이미 소진되어 provider 가 자동 finalize 한 경우에도 안전하다(연결당 커서 1개 규약).
  CloseServerCursor;
  FAllFetched := True;
  // 닫히면 부분 페치 상태가 사라지므로 무효화 플래그도 리셋한다.
  FPartialCursorInvalidated := False;
end;

function TCustomQuery.AllFetched: Boolean;
begin
  Result := FAllFetched;
end;

function TCustomQuery.FetchMore(ACount: Integer): Integer;
var
  LQR: TQueryResult;
  LConn: IDatabaseConnection;
  LWasLog: Boolean;
begin
  Result := 0;

  // 같은 연결의 다른 SQL 실행으로 커서가 무효화되었으면 무통보 절단(0/AllFetched=True) 대신
  //   정직한 예외로 알린다 — FAllFetched 검사보다 먼저 두어 오승격된 소진 상태에도 발동한다.
  if FPartialCursorInvalidated then
  begin
    raise EDatabaseError.Create(SRes(@SFetchMoreCursorInvalidatedByOtherExecution));
  end;

  if FAllFetched then
  begin
    Exit;
  end;

  if FConnection = nil then
  begin
    raise EDatabaseError.Create(SRes(@SFetchMoreConnectionNotSpecified));
  end;

  LConn := FConnection.Connection;
  if LConn = nil then
  begin
    raise EDatabaseError.Create('TQuery.FetchMore: Connection.Connection is nil');
  end;

  BeginFullBlobs;
  try
    LQR := LConn.FetchMore(ACount);
  finally
    EndFullBlobs;
  end;
  try
    if (LQR <> nil) and (not LQR.Success) then
    begin
      raise EDatabaseError.Create(SRes(@SFetchMoreQueryFailed, [LQR.ErrorMessage]));
    end;

    Result := LQR.RowCount;

    // 추가 적재는 델타(변경 이력)가 아니다 — 캐시 모드(LogChanges=True)라도 일시 해제 후 append.
    // 주의: <c>LogChanges := False</c> 로 끄면 안 된다 — 그 세터는 지금까지의 변경을 기준점으로 확정해,
    //   아직 적용하지 않은 편집이 「변경 없음」이 되어 ApplyUpdates 에서 빠진다. 이력은 두고 추적만 멈춘다.
    DisableControls;
    try
      LWasLog := LogChanges;
      SetLogChangesKeepingLog(False);
      try
        AppendRowsFromQueryResult(LQR);
      finally
        SetLogChangesKeepingLog(LWasLog);
      end;
    finally
      EnableControls;
    end;

    FAllFetched := (LQR = nil) or (not LQR.HasMore);
  finally
    LQR.Free;
  end;

  if Result = 0 then
  begin
    FAllFetched := True;
  end;
end;

procedure TCustomQuery.SetCachedUpdates(AValue: Boolean);
begin
  CheckNoRowBatch;
  if FCachedUpdates = AValue then
  begin
    Exit;
  end;

  if UpdatesPending then
  begin
    raise EDatabaseError.Create(SRes(@SCachedUpdatesToggleBlockedByPendingChanges));
  end;

  FCachedUpdates := AValue;
  // 즉시 모드=추적 불필요(ChangeCount 상시 0), 캐시 모드=델타 누적 위해 추적 필수.
  LogChanges := AValue;
end;

{ 데이터베이스에서 다시 읽은 첫 행의 셀 하나를 그 필드의 값으로 }
function StoredCellValue(AQR: TQueryResult; ACol: Integer; const ADef: TMemoryFieldDef; AField: TField): Variant;
begin
  Result := Null;
  var LCell := AQR.Rows[0][ACol];
  if LCell = NULL_MARKER then
  begin
    Exit;
  end;

  case ADef.DataType of
    ftInteger, ftSmallint, ftLargeint:
      ReadIntegerCell(LCell, ADef, AField, Result);
    ftFloat, ftCurrency, ftBCD, ftSingle:
      ReadNumberCell(LCell, ADef, AField, TFormatSettings.Invariant, Result);
    ftFMTBcd:
      ReadBcdCell(LCell, ADef, Result);
    ftBoolean:
      begin
        var LTrimmed := Trim(LCell);
        if MatchText(LTrimmed, ['1', 'true', 't', 'y', 'yes', '-1']) then
          Result := True
        else
        if MatchText(LTrimmed, ['0', 'false', 'f', 'n', 'no']) then
          Result := False;
      end;
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      begin
        var LMoment: TDateTime;
        if TryParseDbDateTime(LCell, LMoment) then
          Result := LMoment;
      end;
    ftBlob, ftBytes, ftVarBytes, ftGraphic:
      Result := BlobCellValue(AQR, 0, ACol);
  else
    Result := LCell;
  end;
end;

function TCustomQuery.SchemaFieldNames: TArray<string>;
begin
  SetLength(Result, Length(SchemaDefs));
  for var I := 0 to High(SchemaDefs) do
  begin
    Result[I] := SchemaDefs[I].Name;
  end;
end;

function TCustomQuery.CopyRowValues(const ARow: TMemoryRow): TArray<Variant>;
begin
  SetLength(Result, Length(ARow));
  for var I := 0 to High(ARow) do
  begin
    Result[I] := ARow[I];
  end;
end;

const
  NEW_IDENTITY_COL = 'lumi_new_identity';
  NumberTypes = [ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftByte, ftShortint, ftLongWord, ftFloat, ftCurrency, ftBCD, ftFMTBcd];

function IsBlankValue(const ADelta: TDeltaRecord; AIndex: Integer): Boolean;
begin
  Result := (AIndex <= High(ADelta.CurrentValues)) and
    (VarIsNull(ADelta.CurrentValues[AIndex]) or VarIsEmpty(ADelta.CurrentValues[AIndex]));
end;

function TCustomQuery.ParseKeyFields: TArray<string>;
begin
  var LRaw := FKeyFields.Split([',', ';']);
  SetLength(Result, Length(LRaw));
  for var I := 0 to High(LRaw) do
  begin
    Result[I] := Trim(LRaw[I]);
  end;
end;

function TCustomQuery.HasOwnKeyFields: Boolean;
begin
  Result := FKeyFields.Trim([' ', ',', ';']) <> '';
end;

function TCustomQuery.SaveKeys(AConn: IDatabaseConnection; ADialect: ISQLDialect): TArray<string>;
begin
  if HasOwnKeyFields then
  begin
    Exit(ParseKeyFields);
  end;

  if Trim(FTableName) = '' then
  begin
    Exit(nil);
  end;

  SavedTable(AConn, ADialect);
  if not FKeyRead then
  begin
    FStoredKey := TActualNames.PrimaryKey(FConnection.Lease.Provider, FStoredParts);
    FKeyRead := True;
  end;

  Result := FStoredKey;
end;

procedure TCustomQuery.RaiseNoKey(ATableText, AKeyText: PResStringRec);
begin
  if Trim(FTableName) = '' then
  begin
    raise EDatabaseError.Create(SRes(ATableText));
  end;

  // 그 사이 테이블에 기본 키를 만들 수 있다: 다음에는 다시 묻는다
  FKeyRead := False;
  raise EDatabaseError.Create(SRes(AKeyText, [FTableName]));
end;

procedure TCustomQuery.ReadNumberedColumns(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>);

  // 이 열의 답이 저장하는 문장이나 받아 올 값을 바꾸는가
  function Matters(AIndex: Integer): Boolean;
  begin
    if not IsBlankValue(ADelta, AIndex) or not (DeltaFieldType(ADelta.FieldNames[AIndex]) in NumberTypes) then
    begin
      Exit(False);
    end;

    if (Length(AKeyFields) <> 1) or not SameText(ADelta.FieldNames[AIndex], AKeyFields[0]) then
    begin
      Exit(True);
    end;

    // 하나뿐인 키는 묻지 않아도 뺀다. 번호를 따로 물어 받는 방언에서만, 그 번호가 이 열의 것인지 알아야 한다.
    Result := not HasOwnKeyFields and (ADialect.BuildInsertReturning('t', 'c') = '');
  end;

begin
  if (ADelta.Status <> susInserted) or (Trim(FTableName) = '') or (Trim(FSQLInsert.Text) <> '') then
  begin
    Exit;
  end;

  CheckNamesKey(ADialect);
  if FNumberedRead then
  begin
    Exit;
  end;

  var LMatters := False;
  for var I := 0 to High(ADelta.FieldNames) do
  begin
    LMatters := LMatters or Matters(I);
  end;

  if not LMatters then
  begin
    Exit;
  end;

  SavedTable(AConn, ADialect);
  FNumberedRead := True;
  try
    FNumberedKnown := TActualNames.NumberedColumns(FConnection.Lease.Provider, FStoredParts, FNumberedColumns);
  except
    on E: EDatabaseError do
    begin
      // 주의: 이 답이 없어도 저장은 전처럼 된다. Oracle 11g 에는 이 사전이 없다.
      FNumberedColumns := nil;
      TLog.Instance.Warn(Format('%s: 번호를 매기는 열을 알아내지 못함: %s', [FTableName, E.Message]), 'DB');
    end;
  end;
end;

function TCustomQuery.IsNumbered(const AName: string): Boolean;
begin
  Result := False;
  for var LName in FNumberedColumns do
  begin
    Result := Result or SameText(LName, AName);
  end;
end;

function TCustomQuery.HasUnsentChanges: Boolean;
begin
  Result := FCachedUpdates and (ChangeCount > 0);
end;

const
  ROWS_POINT = 'lumi_rows';

function TCustomQuery.RowBatchStores: Boolean;
begin
  Result := not FCachedUpdates and (FConnection <> nil);
end;

function TCustomQuery.RowBatchError: string;
begin
  Result := inherited;
  if (Result <> '') or not RowBatchStores then
  begin
    Exit;
  end;

  if FConnection.TransactionHeld then
  begin
    Exit(SRes(@SRowBatchTransactionHeld));
  end;

  { ODBC 로 붙는 데이터베이스 가운데는 savepoint 가 없는 것이 있다. 거기서는 프로그램의 트랜잭션을 통째로 되돌리는 수밖에 없다. }
  if FConnection.InTransaction and (FConnection.Driver = dbODBC) then
  begin
    Result := SRes(@SRowBatchOdbcInTransaction);
  end;
end;

procedure TCustomQuery.BeginRowBatch;
begin
  CheckNoRowBatch;
  CheckBrowseMode;

  if not RowBatchStores then
  begin
    FBatchDatabase := nil;
    inherited;

    Exit;
  end;

  var LError := RowBatchError;
  if LError <> '' then
  begin
    raise EDatabaseError.Create(LError);
  end;

  FBatchOwnsTransaction := not FConnection.InTransaction;
  if FBatchOwnsTransaction then
  begin
    FConnection.StartTransaction;
  end
  else
  begin
    FConnection.Connection.BeginSavepoint(ROWS_POINT);
  end;

  FBatchDatabase := FConnection;
  FBatchDatabase.TransactionHeld := True;
  inherited;
end;

procedure TCustomQuery.CheckRowBatch;
begin
  inherited;

  if (FBatchDatabase <> nil) and ((FBatchDatabase <> FConnection) or not FBatchDatabase.TransactionHeld) then
  begin
    raise EDatabaseError.Create(SRes(@SRowBatchConnectionClosed));
  end;
end;

procedure TCustomQuery.CommitRowBatch;
begin
  if FBatchDatabase = nil then
  begin
    inherited;

    Exit;
  end;

  try
    CheckRowBatch;
    if FBatchOwnsTransaction then
    begin
      FBatchDatabase.TransactionHeld := False;
      FBatchDatabase.Commit;
    end
    else
    begin
      FBatchDatabase.Connection.ReleaseSavepoint(ROWS_POINT);
      FBatchDatabase.TransactionHeld := False;
    end;
  except
    on E: Exception do
    begin
      { 확정이 실패하면 TDatabase 가 이미 되돌렸다. 끊긴 연결에서는 서버가 확정했는지 알 수 없으므로 다시 읽어 맞춘다. }
      var LProblem := '';
      try
        RollbackRowBatch;
        if Active then
        begin
          RereadRows;
        end;
      except
        on EReload: Exception do
        begin
          LProblem := EReload.Message;
        end;
      end;

      if LProblem <> '' then
      begin
        raise ERowBatchUnknown.Create(SRes(@SRowBatchReloadFailed, [E.Message, LProblem]));
      end;

      raise;
    end;
  end;

  FBatchDatabase := nil;
  inherited;
end;

procedure TCustomQuery.RollbackRowBatch;
begin
  var LDatabase := FBatchDatabase;
  FBatchDatabase := nil;

  try
    if (LDatabase <> nil) and LDatabase.TransactionHeld then
    begin
      LDatabase.TransactionHeld := False;
      if FBatchOwnsTransaction then
      begin
        LDatabase.Rollback;
      end
      else
      begin
        LDatabase.Connection.RollbackToSavepoint(ROWS_POINT);
        LDatabase.Connection.ReleaseSavepoint(ROWS_POINT);
      end;
    end;
  finally
    { 닫았다가 다시 연 데이터셋에는 되돌릴 기록이 없고, 그 행은 되돌리기 전에 읽은 것일 수 있다 }
    var LReread := RowBatchLost and Active and (LDatabase <> nil);
    try
      inherited;
    except
      if not LReread then
      begin
        raise;
      end;
    end;

    if LReread then
    begin
      RereadRows;
    end;
  end;
end;

procedure TCustomQuery.DoImmediateFlush(AKind: TRowChangeKind; ARawRowIdx: Integer;
  const AOldRow: TMemoryRow; var ANewRow: TMemoryRow);
var
  LDelta: TDeltaRecord;
begin
  inherited;

  if FCachedUpdates then
  begin
    Exit;   // 캐시 모드 — 델타 누적 후 ApplyUpdates 로 반영(write-through 안 함)
  end;

  if FConnection = nil then
  begin
    Exit;   // 연결 없는 오프라인 편집 — 순수 메모리 동작
  end;

  if FApplying then
  begin
    Exit;   // ApplyUpdates/ApplyDelta/RefreshRecord 내부 조작 재진입 방지
  end;

  LDelta := Default(TDeltaRecord);
  LDelta.RawRowIdx := ARawRowIdx;
  case AKind of
    ckInsert:
      LDelta.Status := susInserted;
    ckModify:
      LDelta.Status := susModified;
    ckDelete:
      LDelta.Status := susDeleted;
  end;

  // 저장하는 계산 필드(fkInternalCalc)는 끝에 있고, 서버에는 없다
  LDelta.FieldNames := Copy(SchemaFieldNames, 0, SentFieldCount);
  LDelta.OriginalValues := Copy(CopyRowValues(AOldRow), 0, SentFieldCount);
  LDelta.CurrentValues := Copy(CopyRowValues(ANewRow), 0, SentFieldCount);
  if AKind = ckInsert then
  begin
    LDelta.UnsetFields := Copy(UnsetInEdit, 0, SentFieldCount);
  end;

  var LConn := FConnection.Connection;
  if LConn = nil then
  begin
    raise EDatabaseError.Create(SRes(@SImmediateFlushConnectionNil));
  end;

  var LDialect := FConnection.Lease.Provider.Dialect;

  // 부분 페치 중 이 즉시모드 write-through 가 같은 연결의 페이징 커서를 파괴하므로 무효화 표시.
  InvalidatePartialCursor;

  // ExecuteOneDelta 가 Success 검사·실패 시 raise — 예외는 그대로 전파되어
  //   엔진(InternalPost/InternalDelete)이 행을 변형하기 전에 편집이 중단된다.
  var LInserted: TInsertedRow;
  var LKeys := SaveKeys(LConn, LDialect);
  ReadNumberedColumns(LConn, LDialect, LDelta, LKeys);
  ExecuteOneDelta(LConn, LDialect, LDelta, LKeys, LInserted);

  // 즉시 반영 성공 — 마지막 write-through 가 영향 준 행 1건을 기록한다.
  FRowsAffected := 1;

  if AKind = ckInsert then
  begin
    // INSERT 로 생성된 서버 키(AUTO_INCREMENT/IDENTITY/Oracle RETURNING 등)를 회수해
    //   ANewRow(var) 를 채운다. 엔진(InternalPost)이 이 반환값을 그대로 FRows.Add 에
    //   사용하므로 메모리 행에 즉시 반영된다.
    var LKeyIdx := FindGeneratedKeyIndex(LDialect, LDelta, LKeys);
    var LNewKey: Variant := Null;
    if LKeyIdx >= 0 then
    begin
      if LInserted.KeyFound then
      begin
        // RETURNING 경로 — ExecuteOneDelta 가 INSERT 와 동시에 이미 회수했다.
        ANewRow[LKeyIdx] := LInserted.KeyValue;
      end
      else
      begin
        // 비-Oracle 방언 — 기존 별도 SELECT 폴백(무회귀).
        var LId: Int64;
        if TakesLastInsertId(LDelta.FieldNames[LKeyIdx]) and TryFetchLastInsertId(LConn, LDialect, FConnection.InTransaction, LId) then
        begin
          ANewRow[LKeyIdx] := LId;
        end;
      end;
      LNewKey := ANewRow[LKeyIdx];
    end;

    for var LGiven in ReadGiven(LConn, LDialect, LDelta, LKeys, LInserted, LKeyIdx, LNewKey, FConnection.InTransaction) do
    begin
      ANewRow[LGiven.Key] := LGiven.Value;
    end;
  end;
end;

procedure TCustomQuery.ExecuteOneDelta(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>; out AInserted: TInsertedRow);

  function IsKey(const AName: string): Boolean;
  begin
    for var LK in AKeyFields do
    begin
      if SameText(AName, LK) then
      begin
        Exit(True);
      end;
    end;

    Result := False;
  end;

  // 주의: 키 열 가운데 하나라도 행에 없으면 남은 열만으로 찾게 되어 다른 행까지 바뀐다.
  procedure RequireKeys;
  begin
    var LFound := 0;
    for var LKey in AKeyFields do
    begin
      if LKey = '' then
      begin
        Continue;
      end;

      var LKnown := False;
      for var LField in ADelta.FieldNames do
      begin
        LKnown := LKnown or SameText(LField, LKey);
      end;

      if not LKnown then
      begin
        raise EDatabaseError.Create(SRes(@SApplyUpdatesKeyFieldsNotMatched, [LKey]));
      end;

      Inc(LFound);
    end;

    if LFound = 0 then
    begin
      RaiseNoKey(@SApplyDeltaTableNameNotSpecified, @SApplyDeltaKeyFieldsNotSpecified);
    end;
  end;

  function FieldTypeOf(const AName: string): TFieldType;
  begin
    Result := DeltaFieldType(AName);
  end;

  // 열을 하나도 적지 않는 INSERT 의 나머지. '' = 어떻게 적는지 모르는 데이터베이스
  function InsertOfDefaults: string;
  begin
    case TActualNames.DbmsOf(AConn, ADialect) of
      'mssql', 'postgresql', 'sqlite': Result := ' DEFAULT VALUES';
      'mysql': Result := ' () VALUES ()';
      'oracle': Result := ' (' + SavedColumn(AConn, ADialect, ADelta.FieldNames[0]) + ') VALUES (DEFAULT)';
    else
      Result := '';
    end;
  end;

  // 생성키 컬럼의 Data.DB.TFieldType 을 OUT 파라미터 회수용 TParamKind 로 매핑한다.
  function ParamKindOfFieldType(AFieldType: TFieldType): TParamKind;
  begin
    case AFieldType of
      ftInteger, ftAutoInc, ftLargeint, ftSmallint, ftWord, ftByte, ftShortint, ftLongWord:
        Result := pkInteger;
      ftFloat:
        Result := pkFloat;
    else
      Result := pkText;
    end;
  end;

var
  LSQL: string;
  LParams: TArray<TParamValue>;
  LHandled: Boolean;
  LCols: string;
  LVals: string;
  LSetPart: string;
  LWherePart: string;
  LName: string;
  LParamSeq: Integer;
  LUseReturning: Boolean;
  // RETURNING 의 값이 결과 행으로 온다(PostgreSQL)
  ReturnsRow: Boolean;
  // 그 행의 열 이름이 NEW_IDENTITY_COL 이어야 한다(SQL Server). 아니면 트리거가 SELECT 한 행이다.
  LNamesRow: Boolean;
  GeneratedKind: TParamKind;
  // 생성키의 자리(-1 = 없다)와, INSERT 가 돌려주는 열
  LKeyIndex: Integer;
  LReturned: TArray<Integer>;

  // INSERT 가 돌려준 행을 AInserted 에 담는다
  procedure TakeReturned(AQR: TQueryResult);
  begin
    if (AQR.RowCount <> 1) or (Length(AQR.Rows[0]) < Length(LReturned)) then
    begin
      Exit;
    end;

    AInserted.Returned := LReturned;
    for var I := 0 to High(LReturned) do
    begin
      var LValue := GivenValue(AQR, I, LReturned[I]);
      if LReturned[I] = LKeyIndex then
      begin
        AInserted.KeyFound := True;
        AInserted.KeyValue := LValue;
      end
      else
      if not VarIsNull(LValue) then
      begin
        AInserted.Values := AInserted.Values + [TPair<Integer, Variant>.Create(LReturned[I], LValue)];
      end;
    end;
  end;

  // Oracle 이 OUT 파라미터에 글자로 줄 열. 세션의 NLS 설정을 거치지 않게 한다
  function TextForOracle(AIndex: Integer): string;
  begin
    Result := SavedColumn(AConn, ADialect, ADelta.FieldNames[AIndex]);
    case FieldTypeOf(ADelta.FieldNames[AIndex]) of
      ftDate, ftTime, ftDateTime, ftTimeStamp:
        Result := 'TO_CHAR(CAST(' + Result + ' AS TIMESTAMP), ''YYYY-MM-DD HH24:MI:SS.FF9'')';
      ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftGuid:
        ;
    else
      Result := 'TO_CHAR(' + Result + ', ''TM9'', ''NLS_NUMERIC_CHARACTERS=''''.,'''''')';
    end;
  end;

  // Oracle: LReturned 를 OUT 파라미터로 받으며 실행한다
  procedure InsertReturningInto;
  begin
    var LTexts := '';
    var LNames := '';
    var LBound := LParams;
    for var I := 0 to High(LReturned) do
    begin
      var LOutName := 'given' + I.ToString;
      LTexts := LTexts + (if I > 0 then ', ' else '') + TextForOracle(LReturned[I]);
      LNames := LNames + (if I > 0 then ', ' else '') + ':' + LOutName;
      LBound := LBound + [TParamValue.FromOut(LOutName, pkText)];
    end;

    AConn.ExecuteBound(LSQL + ' RETURNING ' + LTexts + ' INTO ' + LNames, LBound);

    var LRow: TArray<string> := nil;
    for var I := Length(LParams) to High(LBound) do
    begin
      LRow := LRow + [if LBound[I].IsNull then NULL_MARKER else LBound[I].Value];
    end;

    var LQR := autofree TQueryResult.Create;
    LQR.Rows.Add(LRow);
    TakeReturned(LQR);
  end;

  // 값은 인라인 리터럴로 조립하지 않고 :pN 파라미터로 바인딩한다.
  // dialect 별 이스케이프 차이(MySQL 백슬래시 등)와 SQL 인젝션을 원천 차단.
  // AValue/AType 으로 TParamValue 를 만들어 LParams 에 추가하고 placeholder 이름을 돌려준다.
  function AddParam(const AValue: Variant; AType: TFieldType): string;
  begin
    var LPName := 'p' + IntToStr(LParamSeq);
    Inc(LParamSeq);
    LParams := LParams + [DeltaParam(LPName, AValue, AType)];
    Result := ':' + LPName;
  end;

begin
  LSQL := '';
  SetLength(LParams, 0);
  LHandled := False;
  LParamSeq := 0;
  LUseReturning := False;
  ReturnsRow := False;
  LNamesRow := False;
  GeneratedKind := pkText;
  AInserted := Default(TInsertedRow);
  AInserted.KeyValue := Null;
  LKeyIndex := -1;
  // RETURNING 이 처음이라 믿을 수 없을 때, 안 되면 대신 보낼 문장
  var LPlainSQL := '';

  if Assigned(FOnUpdateRecord) then
  begin
    FOnUpdateRecord(Self, ADelta, LSQL, LParams, LHandled);
  end;

  // 원본 스냅샷이 없는 삭제/수정 델타(insert→delete phantom 등)는 DB 반영 대상이 아니며,
  //   OriginalValues[I] 인덱싱 시 AV 를 유발한다. BuildDelta 가 이미 제외하므로 정상 경로에선
  //   도달하지 않지만, 외부에서 OnUpdateRecord 로 직접 델타를 넘기는 경우까지 방어한다.
  if (not LHandled) and (ADelta.Status in [susModified, susDeleted]) and (Length(ADelta.OriginalValues) = 0) then
  begin
    Exit;
  end;

  // 지정한 SQLInsert/SQLUpdate/SQLDelete 가 있으면 그대로 쓴다(없는 것만 TableName·KeyFields 로 만든다).
  if not LHandled then
  begin
    case ADelta.Status of
      susInserted:
        LSQL := CustomModifySQL(FSQLInsert, ADelta, LParams);
      susModified:
        LSQL := CustomModifySQL(FSQLUpdate, ADelta, LParams);
      susDeleted:
        LSQL := CustomModifySQL(FSQLDelete, ADelta, LParams);
    end;
    LHandled := LSQL <> '';
  end;

  // 문장을 여기서 만들 때만 행이 있었는지, 그대로인지 알 수 있다.
  var LChecks := not LHandled and (ADelta.Status <> susInserted);
  if LChecks then
  begin
    CheckRowUnchanged(AConn, ADialect, ADelta, AKeyFields);
  end;

  if not LHandled then
  begin
    case ADelta.Status of
      susInserted:
        begin
          if Trim(FTableName) = '' then
          begin
            raise EDatabaseError.Create(SRes(@SApplyDeltaTableNameNotSpecified));
          end;

          LCols := '';
          LVals := '';
          // 서버가 채번할 빈 열과 아무도 값을 넣지 않은 열은 열 목록에서 뺀다 — NULL 을 명시하면 데이터베이스가 기본값을
          //   쓰지 않는다. 일부러 비운 열은 NULL 을 보낸다.
          var LGenerated := GeneratedIndexes(ADialect, ADelta, AKeyFields);
          var LRetKeyIdx := if LGenerated <> nil then LGenerated[0] else -1;
          for var I := 0 to High(ADelta.FieldNames) do
          begin
            if (TArray.IndexOf<Integer>(LGenerated, I) >= 0) or
              (I <= High(ADelta.UnsetFields)) and ADelta.UnsetFields[I] and IsBlankValue(ADelta, I) then
            begin
              AInserted.LeftOut := AInserted.LeftOut + [I];
            end;
          end;

          var LDefaults := '';
          if Length(AInserted.LeftOut) = Length(ADelta.FieldNames) then
          begin
            LDefaults := InsertOfDefaults;
            if LDefaults = '' then
            begin
              AInserted.LeftOut := nil;
            end;
          end;

          for var I := 0 to High(ADelta.FieldNames) do
          begin
            if TArray.IndexOf<Integer>(AInserted.LeftOut, I) >= 0 then
              Continue;

            LName := ADelta.FieldNames[I];
            if LCols <> '' then
            begin
              LCols := LCols + ', ';
              LVals := LVals + ', ';
            end;

            var LSaved := ADelta.CurrentValues[I];
            CheckSavedNumber(LName, LSaved);
            LCols := LCols + SavedColumn(AConn, ADialect, LName);
            LVals := LVals + AddParam(LSaved, FieldTypeOf(LName));
          end;

          LSQL := 'INSERT INTO ' + SavedTable(AConn, ADialect) +
            (if LDefaults <> '' then LDefaults else Format(' (%s) VALUES (%s)', [LCols, LVals]));

          // 뺀 열을 앞 행에서 읽어 보았으면 INSERT 가 새 번호와 함께 돌려주게 한다 — 행마다 다시 묻지 않는다.
          LKeyIndex := LRetKeyIdx;
          var LWanted := WantedColumns(ADelta, AKeyFields, AInserted.LeftOut);
          if (LKeyIndex >= 0) and (TArray.IndexOf<Integer>(LWanted, LKeyIndex) < 0) then
          begin
            LWanted := LWanted + [LKeyIndex];
          end;

          if CanReturn(AConn, ADialect, ADelta, LWanted) then
          begin
            LReturned := LWanted;
            for var LIndex in LWanted do
            begin
              if not MatchText(ADelta.FieldNames[LIndex], FReturnedColumns) then
              begin
                LPlainSQL := LSQL;
              end;
            end;

            // PostgreSQL 은 실패한 문장이 트랜잭션을 깨므로 다시 보내지 못한다.
            if ADialect.DialectName = 'postgresql' then
            begin
              LPlainSQL := '';
            end;

            if ADialect.DialectName = 'oracle' then
            begin
              LUseReturning := True;
            end
            else
            begin
              LSQL := LSQL + ' RETURNING ';
              for var I := 0 to High(LReturned) do
              begin
                LSQL := LSQL + (if I > 0 then ', ' else '') + SavedColumn(AConn, ADialect, ADelta.FieldNames[LReturned[I]]);
              end;
            end;
          end
          else
          // 회수 대상 생성키가 있고 방언이 RETURNING 을 지원(Oracle)하면 INSERT 뒤에 붙여
          //   ExecuteBound + OUT 파라미터('ret_key' — dialect 와 이름 고정 계약)로 INSERT 와
          //   동시에 회수한다. 미지원(비-Oracle) 방언은 BuildInsertReturning 이 '' 를 돌려주므로
          //   이 분기가 성립하지 않고 아래 공통 QueryResult 경로로 그대로 진행한다(무회귀).
          if LRetKeyIdx >= 0 then
          begin
            GeneratedKind := ParamKindOfFieldType(FieldTypeOf(ADelta.FieldNames[LRetKeyIdx]));
            var LReturningClause := ADialect.BuildInsertReturning(FTableName, SavedColumnName(AConn, ADialect, ADelta.FieldNames[LRetKeyIdx]));
            if LReturningClause <> '' then
            begin
              LSQL := LSQL + LReturningClause;
              ReturnsRow := not LReturningClause.Contains(':ret_key');
              if not ReturnsRow then
              begin
                SetLength(LParams, Length(LParams) + 1);
                LParams[High(LParams)] := TParamValue.FromOut('ret_key', GeneratedKind);
                LUseReturning := True;
              end;
            end
            else
            // SQL Server 의 SCOPE_IDENTITY() 는 다음 문장으로 물으면 언제나 NULL 이고, @@IDENTITY 는 트리거가 다른 테이블에
            //   매긴 번호일 수 있다. OUTPUT 절은 트리거가 있는 테이블에서 오류다. 그래서 INSERT 와 한 묶음으로 묻는다.
            // NOCOUNT 가 없으면 INSERT 의 행 수가 첫 결과로 와서 드라이버가 뒤의 SELECT 를 결과로 주지 않는다. 파라미터가 있는
            //   문장은 sp_prepexec 로 실행되어 SET 이 그 문장과 함께 끝난다(INSERT 가 실패해도). 주의: 파라미터가 없으면 글
            //   그대로 나가 SET 이 연결에, 풀을 거쳐 다음 화면에까지 남는다. DEFAULT VALUES 에는 그래서 하나를 붙인다.
            if TakesLastInsertId(ADelta.FieldNames[LRetKeyIdx]) and (TActualNames.DbmsOf(AConn, ADialect) = 'mssql') then
            begin
              LSQL := 'SET NOCOUNT ON; ' + LSQL + '; SELECT SCOPE_IDENTITY() AS ' + NEW_IDENTITY_COL;
              if LParams = nil then
              begin
                LSQL := LSQL + ' WHERE ' + AddParam(1, ftInteger) + ' = 1';
              end;
              ReturnsRow := True;
              LNamesRow := True;
            end;
          end;
        end;
      susModified:
        begin
          LSetPart := '';
          LWherePart := '';
          // 파라미터를 SQL 등장 순서(SET … WHERE)대로 추가해야 한다 — QueryResult 의 :pN 바인딩이
          // 위치 기반이라, WHERE(키) 파라미터를 SET 보다 먼저 추가하면 값이 어긋나 UPDATE 가 0행
          // 매칭된다(그래서 INSERT/DELETE 는 되고 UPDATE 만 조용히 실패했음). SET 먼저, WHERE 나중.
          for var I := 0 to High(ADelta.FieldNames) do
          begin
            LName := ADelta.FieldNames[I];

            // 바뀐 열만 쓴다(키도 바뀌었으면 쓴다 — WHERE 는 원래 값으로 찾는다). 전에는 안 바뀐 열까지 메모리 값으로
            //   다시 써서, 읽을 때 좁아진 값(16자리 넘는 NUMERIC, DATE·TIME, 해석 못 한 값)이 다른 열 하나만 고쳐도
            //   DB 에 덮였고, 키만 고친 수정은 문장 없이 성공으로 끝났다.
            if (I <= High(ADelta.OriginalValues)) and
               SameFieldValue(ADelta.OriginalValues[I], ADelta.CurrentValues[I]) then
            begin
              Continue;
            end;

            // 바뀌지 않은 BLOB 은 쓰지 않는다 — 다른 열만 고쳐도 큰 값이 매번 다시 쓰인다. 또 메모리 데이터셋은
            //   길이 0 인 BLOB 을 NULL 과 같게 다루므로, 쓰면 빈 값이 NULL 로 바뀐다.
            if (FieldTypeOf(LName) in [ftBlob, ftBytes, ftVarBytes, ftGraphic]) and
               SameBlob(ADelta.OriginalValues[I], ADelta.CurrentValues[I]) then
            begin
              Continue;
            end;

            if LSetPart <> '' then
            begin
              LSetPart := LSetPart + ', ';
            end;

            var LSaved := ADelta.CurrentValues[I];
            CheckSavedNumber(LName, LSaved);
            LSetPart := LSetPart + SavedColumn(AConn, ADialect, LName)
              + ' = ' + AddParam(LSaved, FieldTypeOf(LName));
          end;

          for var I := 0 to High(ADelta.FieldNames) do
          begin
            LName := ADelta.FieldNames[I];
            if not IsKey(LName) then
            begin
              Continue;
            end;

            if LWherePart <> '' then
            begin
              LWherePart := LWherePart + ' AND ';
            end;

            LWherePart := LWherePart + SavedColumn(AConn, ADialect, LName)
              + ' = ' + AddParam(ADelta.OriginalValues[I], FieldTypeOf(LName));
          end;

          if LSetPart = '' then
          begin
            Exit;       // 바뀐 열이 없다
          end;

          RequireKeys;

          LSQL := Format('UPDATE %s SET %s WHERE %s',
            [SavedTable(AConn, ADialect), LSetPart, LWherePart]);
        end;
      susDeleted:
        begin
          LWherePart := '';
          for var I := 0 to High(ADelta.FieldNames) do
          begin
            LName := ADelta.FieldNames[I];
            if not IsKey(LName) then
            begin
              Continue;
            end;

            if LWherePart <> '' then
            begin
              LWherePart := LWherePart + ' AND ';
            end;

            LWherePart := LWherePart + SavedColumn(AConn, ADialect, LName)
              + ' = ' + AddParam(ADelta.OriginalValues[I], FieldTypeOf(LName));
          end;

          RequireKeys;

          LSQL := Format('DELETE FROM %s WHERE %s',
            [SavedTable(AConn, ADialect), LWherePart]);
        end;
    end;
  end;

  if LSQL = '' then
  begin
    Exit;
  end;

  if LUseReturning and (LReturned <> nil) then
  begin
    try
      InsertReturningInto;
      Exit;
    except
      on E: Exception do
      begin
        if LPlainSQL = '' then
        begin
          raise;
        end;

        TLog.Instance.Warn(Format('%s: INSERT 가 기본값을 돌려주지 못함: %s', [FTableName, E.Message]), 'DB');
      end;
    end;

    // 기본값을 돌려받지 않고, 새 번호만 받는다
    FReturnsOther := True;
    LReturned := nil;
    if LKeyIndex >= 0 then
    begin
      LSQL := LSQL + ADialect.BuildInsertReturning(FTableName, SavedColumnName(AConn, ADialect, ADelta.FieldNames[LKeyIndex]));
      LParams := LParams + [TParamValue.FromOut('ret_key', ParamKindOfFieldType(FieldTypeOf(ADelta.FieldNames[LKeyIndex])))];
    end
    else
    begin
      LUseReturning := False;
    end;
  end;

  if LUseReturning then
  begin
    // Oracle RETURNING 경로 — ExecuteBound 로 INSERT 실행과 동시에 생성키를 회수한다(별도
    //   SELECT 없음). 실패 시 provider 가 예외(EOracleError 등)를 던지며 그대로 전파된다 —
    //   QueryResult 의 Success/ErrorMessage 패턴과 달리 ExecuteBound 는 예외 기반 오류 보고다.
    AConn.ExecuteBound(LSQL, LParams);

    var LOutParam := LParams[High(LParams)];
    if not LOutParam.IsNull then
    begin
      AInserted.KeyFound := True;
      case LOutParam.Kind of
        pkInteger:
          AInserted.KeyValue := LOutParam.IntValue;
        pkFloat:
          AInserted.KeyValue := LOutParam.FloatValue;
      else
        AInserted.KeyValue := LOutParam.Value;
      end;
    end;

    Exit;
  end;

  // 값 있는/없는 경로 모두 QueryResult 로 실행해 Success/Changes 를 회수한다.
  //   (Execute 는 결과를 안 돌려줘 실패/영향행수를 검사할 수 없다.)
  //   수정과 삭제는 행 수로 충돌을 가리므로 그 수를 틀림없이 세는 길로 보낸다(SQL Server 의 SET NOCOUNT ON·트리거).
  var LQR: TQueryResult;
  var Counting: IDbChangeCount;
  if (ADelta.Status in [susModified, susDeleted]) and Supports(AConn, IDbChangeCount, Counting) then
    LQR := Counting.QueryCounted(LSQL, LParams)
  else
  if Length(LParams) > 0 then
    LQR := AConn.QueryResult(LSQL, LParams)
  else
    LQR := AConn.QueryResult(LSQL);

  if (LReturned <> nil) and (LPlainSQL <> '') and (LQR <> nil) and not LQR.Success then
  begin
    TLog.Instance.Warn(Format('%s: INSERT 가 기본값을 돌려주지 못함: %s', [FTableName, LQR.ErrorMessage]), 'DB');
    FreeAndNil(LQR);
    FReturnsOther := True;
    LReturned := nil;
    LQR := if LParams <> nil then AConn.QueryResult(LPlainSQL, LParams) else AConn.QueryResult(LPlainSQL);
  end;

  try
    // 프로바이더는 예외 대신 Success=False/ErrorMessage 로 실패를 보고한다. 미검사 시
    //   UNIQUE 위반/오컬럼 등이 성공 처리돼 델타가 폐기된다(무통보 데이터 손실).
    if (LQR = nil) or (not LQR.Success) then
    begin
      if LQR <> nil then
      begin
        raise EDatabaseError.Create(SRes(@SApplyUpdatesDeltaExecFailed, [LQR.ErrorMessage]));
      end
      else
      begin
        raise EDatabaseError.Create(SRes(@SApplyUpdatesDeltaResultNil));
      end;
    end;

    if LReturned <> nil then
    begin
      TakeReturned(LQR);
    end
    else
    if ReturnsRow then
    begin
      // 값이 NULL 이어도 회수는 끝난 것이다(호출측이 세션 조회로 넘어가지 않게).
      AInserted.KeyFound := True;
      if (LQR.RowCount = 1) and (LQR.Rows[0][0] <> NULL_MARKER) and (not LNamesRow or (LQR.Columns[0].Name = NEW_IDENTITY_COL)) then
      begin
        var Text := LQR.Rows[0][0];
        var Number: Int64;
        if (GeneratedKind = pkInteger) and TryStrToInt64(Text, Number) then
          AInserted.KeyValue := Number
        else if GeneratedKind = pkFloat then
          AInserted.KeyValue := StrToFloat(Text, TFormatSettings.Invariant)
        else
          AInserted.KeyValue := Text;
      end;
    end;

    // DELETE 가 0행 매칭 → 원본이 이미 다른 세션에서 변경/삭제됨(낙관적 동시성 충돌).
    //   예외로 올려 ApplyUpdates 의 rollback/OnReconcileError 경로가 발동하게 한다.
    //   susModified(UPDATE)는 이 검사에서 제외한다 — MySQL 은 CLIENT_FOUND_ROWS 플래그를
    //   기본 설정하지 않아 affected_rows 가 "매칭행수"가 아닌 "실제변경행수"를 반환한다.
    //   즉 값을 동일하게 편집한 정상 UPDATE(no-op) 도 Changes=0 이 되어, 여기서 UPDATE 까지
    //   검사하면 정상 델타를 충돌로 오검출해 전체 rollback 되는 회귀가 발생한다.
    //   DELETE 는 WHERE 매칭 자체가 0행이면 이미 없는 행이므로 이 함정이 없다.
    //   몇 행인지 알 수 없으면(지정한 SQLDelete 가 SET NOCOUNT ON 을 둔 프로시저) 충돌로 보지 않는다 — 지워졌는데도
    //   실패로 알리고 되돌리게 된다.
    if (ADelta.Status = susDeleted) and (LQR.Changes = 0) and not LQR.ChangesUnknown then
    begin
      raise EUpdateConflict.Create(SRes(@SApplyUpdatesOptimisticConcurrencyConflict));
    end;

    // UPDATE 의 0행은 그것만으로는 충돌이 아니다(위의 MySQL, 행 수를 감추는 트리거). 행이 있는지 물어본다.
    if (ADelta.Status = susModified) and (LQR.Changes = 0) and not LQR.ChangesUnknown then
    begin
      if LChecks then
      begin
        CheckRowExists(AConn, ADialect, ADelta, AKeyFields);
      end
      else
      // 지정한 문장은 조건을 모르므로 물어볼 수 없다. MySQL 의 0 은 「같은 값」일 수 있어 넘긴다.
      if IsSingleChange(LSQL) and not MatchText(ADialect.DialectName, ['mysql', 'mariadb']) then
      begin
        raise EUpdateConflict.Create(SRes(@SDeltaRowGone, [DeltaKeyText(ADelta, AKeyFields)]));
      end;
    end;
  finally
    LQR.Free;
  end;
end;

function TCustomQuery.DeltaFieldType(const AName: string): TFieldType;
begin
  var LField := FindField(AName);
  if (LField = nil) and (FDeltaSource <> nil) then
  begin
    LField := FDeltaSource.FindField(AName);
  end;

  if LField <> nil then
  begin
    Exit(LField.DataType);
  end;

  // 닫혀 있어도 델타는 뽑을 수 있다
  if FDeltaSource <> nil then
  begin
    for var LDef in TMemoryDataSetAccess(FDeltaSource).SchemaDefs do
    begin
      if SameText(LDef.Name, AName) then
      begin
        Exit(LDef.DataType);
      end;
    end;
  end;

  Result := ftString;
end;

function TCustomQuery.DeltaParam(const AName: string; const AValue: Variant; AType: TFieldType): TParamValue;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit(TParamValue.FromNull(AName));
  end;

  case AType of
    ftInteger, ftSmallint, ftLargeint, ftAutoInc, ftWord, ftByte, ftShortint, ftLongWord:
      Result := TParamValue.FromInt(AName, Int64(VarAsType(AValue, varInt64)));
    ftFloat, ftCurrency, ftBCD, ftSingle, ftExtended:
      Result := NumberParam(AName, AValue);
    ftFMTBcd:
      Result := BigNumberParam(AName, AValue, FConnection.Driver);
    ftBoolean:
      Result := TParamValue.FromBool(AName, Boolean(AValue));
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := TParamValue.FromDateTime(AName, TDateTime(AValue));
    ftBlob, ftBytes, ftVarBytes, ftGraphic:
      Result := BlobParam(AName, AValue);
  else
    Result := TParamValue.FromText(AName, VarToStr(AValue));
  end;
end;

function DeltaFieldIndex(const ADelta: TDeltaRecord; const AName: string): Integer;
begin
  for var I := 0 to High(ADelta.FieldNames) do
  begin
    if SameText(ADelta.FieldNames[I], AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

procedure TCustomQuery.ForgetStoredNames;
begin
  FNamesKey := '';
end;

procedure TCustomQuery.DoBeforeOpen;
begin
  FKeyRead := False;
  FNumberedRead := False;
  FNumberedKnown := False;
  FNumberedColumns := nil;
  FPlainColumns := nil;
  FGivenColumns := nil;
  FReturnedColumns := nil;
  FReturnsOther := False;
  inherited;
end;

procedure TCustomQuery.CheckNamesKey(ADialect: ISQLDialect);
begin
  var LKey := ADialect.DialectName + #1 + (if FConnection <> nil then FConnection.ConnectionURI else '') + #1 + FTableName;
  if LKey <> FNamesKey then
  begin
    FNamesKey := LKey;
    FStoredTable := '';
    FStoredParts := nil;
    FStoredColumns := nil;
    FColumnsRead := False;
    FKeyRead := False;
    FNumberedRead := False;
    FNumberedKnown := False;
    FNumberedColumns := nil;
    FPlainColumns := nil;
    FGivenColumns := nil;
    FReturnedColumns := nil;
    FReturnsOther := False;
  end;
end;

function TCustomQuery.SavedTable(AConn: IDatabaseConnection; ADialect: ISQLDialect): string;
begin
  CheckNamesKey(ADialect);
  if FStoredTable = '' then
  begin
    FStoredParts := TActualNames.Stored(AConn, ADialect, FTableName);
    FStoredTable := TActualNames.Reference(ADialect, FStoredParts);
  end;

  Result := FStoredTable;
end;

procedure TCustomQuery.ReadStoredColumns(AConn: IDatabaseConnection; ADialect: ISQLDialect);
begin
  var LTable := SavedTable(AConn, ADialect);
  if FColumnsRead then
  begin
    Exit;
  end;

  var LEmpty := autofree AConn.QueryResult('SELECT * FROM ' + LTable + ' WHERE 1 = 0');
  if (LEmpty = nil) or not LEmpty.Success then
  begin
    raise EDatabaseError.Create(SRes(@SApplyUpdatesDeltaExecFailed, [if LEmpty <> nil then LEmpty.ErrorMessage else '']));
  end;

  for var LColumn in LEmpty.Columns do
  begin
    FStoredColumns := FStoredColumns + [LColumn.Name];
  end;
  FColumnsRead := True;
end;

function TCustomQuery.SavedColumnName(AConn: IDatabaseConnection; ADialect: ISQLDialect; const AName: string): string;

  function FindIn(const ANames: TArray<string>; const AWanted: string; AIgnoreCase: Boolean; out AFound: string): Boolean;
  begin
    for var LName in ANames do
    begin
      if (LName = AWanted) or (AIgnoreCase and SameText(LName, AWanted)) then
      begin
        AFound := LName;
        Exit(True);
      end;
    end;

    Result := False;
  end;

begin
  var LFolded := TActualNames.Fold(AName, TActualNames.DbmsOf(AConn, ADialect));
  if LFolded = AName then
  begin
    Exit(AName);
  end;

  // 이름이 대문자와 소문자로 섞여 있으면 열의 이름을 읽어 본다: 그대로, SQL 에 쓴 것처럼, 대소문자만 다른 것 순으로.
  ReadStoredColumns(AConn, ADialect);
  if not FindIn(FStoredColumns, AName, False, Result) and not FindIn(FStoredColumns, LFolded, False, Result) and
    not FindIn(FStoredColumns, AName, True, Result) then
  begin
    Result := AName;
  end;
end;

function TCustomQuery.SavedColumn(AConn: IDatabaseConnection; ADialect: ISQLDialect; const AName: string): string;
begin
  Result := ADialect.QuoteIdentifier(SavedColumnName(AConn, ADialect, AName));
end;

function TCustomQuery.DeltaKeyWhere(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AValues: TArray<Variant>;
  const AKeyFields: TArray<string>; out AParams: TArray<TParamValue>): string;
begin
  Result := '';
  AParams := nil;
  for var LKey in AKeyFields do
  begin
    if LKey = '' then
    begin
      Continue;
    end;

    var LIndex := DeltaFieldIndex(ADelta, LKey);
    if (LIndex < 0) or (LIndex > High(AValues)) then
    begin
      raise EDatabaseError.Create(SRes(@SApplyUpdatesKeyFieldsNotMatched, [LKey]));
    end;

    var LName := 'k' + IntToStr(Length(AParams));
    AParams := AParams + [DeltaParam(LName, AValues[LIndex], DeltaFieldType(LKey))];
    Result := Result + (if Result <> '' then ' AND ' else '') + SavedColumn(AConn, ADialect, ADelta.FieldNames[LIndex]) + ' = :' + LName;
  end;

  if Result = '' then
  begin
    RaiseNoKey(@SApplyDeltaTableNameNotSpecified, @SApplyDeltaKeyFieldsNotSpecified);
  end;
end;

function TCustomQuery.DeltaKeyText(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): string;
begin
  Result := '';
  var LValues := if Length(ADelta.OriginalValues) > 0 then ADelta.OriginalValues else ADelta.CurrentValues;
  for var LKey in AKeyFields do
  begin
    var LIndex := DeltaFieldIndex(ADelta, LKey);
    if (LIndex >= 0) and (LIndex <= High(LValues)) then
    begin
      Result := Result + (if Result <> '' then ', ' else '') + ADelta.FieldNames[LIndex] + '=' + VarToStr(LValues[LIndex]);
    end;
  end;
end;

{ 데이터베이스가 지금 준 셀이 전에 읽은 값과 같은가. 서버의 글자를 그 필드의 타입으로 읽어 견준다 — 읽을 때 필드가
  버린 자리(실수의 끝자리, 밀리초보다 작은 시각)는 다른 사람이 고친 것이 아니다. }
function SameStoredValue(AType: TFieldType; const ABefore: Variant; AQR: TQueryResult; ACol: Integer): Boolean;
const
  // 시각은 밀리초까지 담는다
  TimeSlack = 1.5 / MSecsPerDay;
begin
  var LCell := AQR.Rows[0][ACol];
  var LNoNow := LCell = NULL_MARKER;
  var LNoBefore := VarIsNull(ABefore) or VarIsEmpty(ABefore);

  if AType in [ftBlob, ftBytes, ftVarBytes, ftGraphic] then
  begin
    // 길이 0 과 Null 을 가리지 않는다
    var LNow := BlobCellValue(AQR, 0, ACol);
    var LNowEmpty := not VarIsArray(LNow) or (VarArrayHighBound(LNow, 1) < 0);
    var LWasEmpty := not VarIsArray(ABefore) or (VarArrayHighBound(ABefore, 1) < VarArrayLowBound(ABefore, 1));
    Exit((LNowEmpty and LWasEmpty) or SameBlob(ABefore, LNow));
  end;

  if LNoNow or LNoBefore then
  begin
    // Oracle 은 빈 글을 Null 로 둔다
    Exit((LNoNow or (LCell = '')) and (LNoBefore or (VarToStr(ABefore) = '')));
  end;

  case AType of
    ftSmallint, ftInteger, ftLargeint, ftAutoInc, ftWord, ftByte, ftShortint, ftLongWord,
    ftFloat, ftSingle, ftExtended, ftCurrency, ftBCD, ftFMTBcd:
      begin
        var LExact: TDecimal;
        if TDecimal.TryParse(LCell, LExact) and (LExact = VarToDecimal(ABefore)) then
        begin
          Exit(True);
        end;

        var LFloat: Double;
        var LAmount: Currency;
        case AType of
          ftFloat, ftExtended:
            Result := TryStrToFloat(LCell, LFloat, TFormatSettings.Invariant) and (LFloat = Double(ABefore));
          ftSingle:
            begin
              var LWas: Single := Double(ABefore);
              var LIs: Single := 0;
              Result := TryStrToFloat(LCell, LIs, TFormatSettings.Invariant) and (LIs = LWas);
            end;
          ftCurrency, ftBCD:
            Result := TryStrToCurr(LCell, LAmount, TFormatSettings.Invariant) and (LAmount = Currency(VarAsType(ABefore, varCurrency)));
        else
          Result := False;
        end;
      end;
    ftBoolean:
      Result := MatchText(Trim(LCell), ['1', 'true', 't', 'y', 'yes', '-1']) = Boolean(ABefore);
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      begin
        var LNow: TDateTime;
        if not TryParseDbDateTime(LCell, LNow) then
        begin
          Exit(False);
        end;

        var LWas := TDateTime(VarToDateTime(ABefore));
        case AType of
          ftDate:
            Result := Trunc(LNow) = Trunc(LWas);
          ftTime:
            Result := Abs(Frac(LNow) - Frac(LWas)) < TimeSlack;
        else
          Result := Abs(LNow - LWas) < TimeSlack;
        end;
      end;
  else
    // CHAR 열은 빈칸을 채워 준다
    Result := TrimRight(LCell) = TrimRight(VarToStr(ABefore));
  end;
end;

procedure TCustomQuery.CheckRowUnchanged(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>);
begin
  var LMode := if FDeltaSource <> nil then FDeltaSource.UpdateMode else UpdateMode;
  if LMode = upWhereKeyOnly then
  begin
    Exit;
  end;

  // 견줄 필드. 지운 행은 고친 필드가 없으므로 upWhereAll 에서만 본다.
  var LLook: TArray<Integer> := nil;
  for var I := 0 to High(ADelta.FieldNames) do
  begin
    var LChanged := (ADelta.Status = susModified) and not SameFieldValue(ADelta.OriginalValues[I], ADelta.CurrentValues[I]);
    var LIsBlob := DeltaFieldType(ADelta.FieldNames[I]) in [ftBlob, ftBytes, ftVarBytes, ftGraphic];
    if LChanged or (LMode = upWhereAll) and not LIsBlob then
    begin
      LLook := LLook + [I];
    end;
  end;

  if Length(LLook) = 0 then
  begin
    Exit;
  end;

  var LColumns := '';
  for var LIndex in LLook do
  begin
    LColumns := LColumns + (if LColumns <> '' then ', ' else '') + SavedColumn(AConn, ADialect, ADelta.FieldNames[LIndex]);
  end;

  // 견준 뒤 고칠 때까지 다른 사람이 손대지 못하게 그 행을 잡는다. SQLite 는 읽은 뒤에 남이 고치면 쓰기가 실패한다.
  var LParams: TArray<TParamValue>;
  var LWhere := DeltaKeyWhere(AConn, ADialect, ADelta, ADelta.OriginalValues, AKeyFields, LParams);
  var LHint := if MatchText(ADialect.DialectName, ['mssql', 'sqlserver']) then ' WITH (UPDLOCK, ROWLOCK)' else '';
  var LLock := if MatchText(ADialect.DialectName, ['postgresql', 'mysql', 'mariadb', 'oracle']) then ' FOR UPDATE' else '';
  var LSQL := 'SELECT ' + LColumns + ' FROM ' + SavedTable(AConn, ADialect) + LHint + ' WHERE ' + LWhere + LLock;

  var LQR: TQueryResult := nil;
  BeginFullBlobs;
  try
    LQR := AConn.QueryResult(LSQL, LParams);
  finally
    EndFullBlobs;
  end;

  try
    if (LQR = nil) or not LQR.Success then
    begin
      raise EDatabaseError.Create(SRes(@SApplyUpdatesDeltaExecFailed, [if LQR <> nil then LQR.ErrorMessage else '']));
    end;

    if LQR.RowCount = 0 then
    begin
      raise EUpdateConflict.Create(SRes(@SDeltaRowGone, [DeltaKeyText(ADelta, AKeyFields)]));
    end;

    for var I := 0 to High(LLook) do
    begin
      var LName := ADelta.FieldNames[LLook[I]];
      var LBefore := ADelta.OriginalValues[LLook[I]];
      if not SameStoredValue(DeltaFieldType(LName), LBefore, LQR, I) then
      begin
        var LNow := LQR.Rows[0][I];
        raise EUpdateConflict.Create(SRes(@SDeltaRowChanged, [DeltaKeyText(ADelta, AKeyFields), LName,
          if VarIsArray(LBefore) then '(BLOB)' else VarToStr(LBefore), if LNow = NULL_MARKER then '' else LNow]));
      end;
    end;
  finally
    LQR.Free;
  end;
end;

procedure TCustomQuery.CheckRowExists(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>);
begin
  // 고쳐졌으면 새 키의 행이 있다
  var LParams: TArray<TParamValue>;
  var LWhere := DeltaKeyWhere(AConn, ADialect, ADelta, ADelta.CurrentValues, AKeyFields, LParams);
  var LQR := AConn.QueryResult('SELECT COUNT(*) FROM ' + SavedTable(AConn, ADialect) + ' WHERE ' + LWhere, LParams);
  try
    // 물어볼 수 없으면 충돌로 보지 않는다
    if (LQR <> nil) and LQR.Success and (LQR.RowCount = 1) and (LQR.Rows[0][0] = '0') then
    begin
      raise EUpdateConflict.Create(SRes(@SDeltaRowGone, [DeltaKeyText(ADelta, AKeyFields)]));
    end;
  finally
    LQR.Free;
  end;
end;

function TCustomQuery.GuardsDeltaRows: Boolean;
begin
  Result := FConnection.Driver = dbPostgreSQL;
end;

const
  DELTA_POINT = 'lumi_apply';

{ 프로그램의 트랜잭션 안에 되돌아올 곳을 만든다 }
function TCustomQuery.OpenDeltaPoint(const AConn: IDatabaseConnection): Boolean;
begin
  try
    AConn.BeginSavepoint(DELTA_POINT);
    Result := True;
  except
    on E: Exception do
    begin
      // ODBC 로 붙는 데이터베이스 가운데는 savepoint 가 없는 것이 있다. 거기서는 프로그램이 Rollback 해야 한다.
      if FConnection.Driver <> dbODBC then
      begin
        raise;
      end;

      TLog.Instance.Warn('ApplyUpdates: savepoint 를 만들 수 없어 실패해도 앞의 행을 되돌리지 못합니다: ' + E.Message, 'DB');
      Result := False;
    end;
  end;
end;

{ ODBC 로 붙는 데이터베이스는 푸는 문장이 없을 수 있다(Oracle). 남은 것은 트랜잭션과 함께 없어진다 }
procedure TCustomQuery.ReleaseDeltaPoint(const AConn: IDatabaseConnection);
begin
  if FConnection.Driver <> dbODBC then
  begin
    AConn.ReleaseSavepoint(DELTA_POINT);
  end;
end;

{ 되돌린다. 실패는 원래 오류를 가리지 않는다: 서버가 트랜잭션을 이미 끝냈으면(교착, XACT_ABORT) 되돌릴 것이 없고,
  그 트랜잭션의 Commit 은 연결이 거절한다 }
procedure TCustomQuery.UndoToDeltaPoint(const AConn: IDatabaseConnection);
begin
  try
    AConn.RollbackToSavepoint(DELTA_POINT);
    ReleaseDeltaPoint(AConn);
  except
    on E: Exception do
    begin
      TLog.Instance.Warn('ApplyUpdates: savepoint 로 되돌리지 못했습니다: ' + E.Message, 'DB');
    end;
  end;
end;

function TCustomQuery.ApplyDeltaRecords(ASource: TCustomMemoryDataSet; const ADelta: TDeltaRecords; AMaxErrors: Integer;
  out ADone: TArray<TDeltaDone>): Integer;
var
  LConn: IDatabaseConnection;
  LDialect: ISQLDialect;
  LKeyArr: TArray<string>;
  LErrors: Integer;
  LRolledBack: Boolean;
  LOwnTx: Boolean;
begin
  TMemoryDataSetAccess(ASource).CheckNoRowBatch;

  var LOwnRows := ASource = Self;
  ADone := nil;
  SetLength(ADone, Length(ADelta));
  for var I := 0 to High(ADone) do
  begin
    ADone[I].Outcome := doFailed;
    ADone[I].KeyIndex := -1;
    ADone[I].KeyValue := Null;
  end;

  if FConnection = nil then
  begin
    // ApplyUpdates/ApplyDelta 양쪽 진입점이 공유하는 본체이므로 접두를 특정 진입점 이름으로
    //   고정하지 않는다(ApplyUpdates 호출자가 'ApplyDelta:' 를 보고 혼동하는 것을 방지).
    raise EDatabaseError.Create(SRes(@SApplyDeltaConnectionNotSpecified));
  end;

  if FTableName = '' then
  begin
    raise EDatabaseError.Create(SRes(@SApplyDeltaTableNameNotSpecified));
  end;

  if Length(ADelta) = 0 then
  begin
    Exit(0);
  end;

  LConn := FConnection.Connection;
  if LConn = nil then
  begin
    raise EDatabaseError.Create(SRes(@SApplyDeltaConnectionNil));
  end;

  LDialect := FConnection.Lease.Provider.Dialect;

  // 사용자 트랜잭션(StartTransaction)이 이미 활성이면 그 안에서 savepoint 로 감싼다(LOwnTx=False). 실패하면 거기까지만
  //   되돌린다 — 프로그램이 예외를 잡고 Commit 해도 절반만 저장되지 않는다. 롤백과 커밋은 사용자가 한다.
  LOwnTx := not FConnection.InTransaction;
  var LHasPoint := False;

  LErrors := 0;
  LRolledBack := False;

  // 델타 반영 SQL 이 같은 연결의 페이징 커서를 파괴하므로 부분 페치 중이면 무효화 표시.
  //   실제 무효화 SQL(트랜잭션 시작+ExecuteOneDelta 루프)이 확실히 나가기 직전으로 위치.
  InvalidatePartialCursor;

  // FApplying 로 감싸 내부 조작(RevertDeltaLocal 등)이 write-through 훅(DoImmediateFlush)을
  //   재진입하지 않게 한다. try/finally 로 예외/Exit 경로에서도 반드시 해제.
  var LDeltaSavepoints := GuardsDeltaRows and (Assigned(FOnReconcileError) or (AMaxErrors >= 0));
  FApplying := True;
  FDeltaSource := if LOwnRows then nil else ASource;
  try
    // 트랜잭션을 시작하기 전에: 묻다가 난 오류가 PostgreSQL 의 트랜잭션을 깨지 않고, 키가 없으면 아무것도 쓰지 않는다.
    LKeyArr := SaveKeys(LConn, LDialect);
    if LKeyArr = nil then
    begin
      RaiseNoKey(@SApplyDeltaTableNameNotSpecified, @SApplyDeltaKeyFieldsNotSpecified);
    end;

    for var I := 0 to High(ADelta) do
    begin
      ReadNumberedColumns(LConn, LDialect, ADelta[I], LKeyArr);
    end;

    if LOwnTx then
    begin
      LConn.BeginTransaction;
    end
    else
    begin
      LHasPoint := OpenDeltaPoint(LConn);
    end;

    try
      for var I := 0 to High(ADelta) do
      begin
        var LRetried := False;
        var LResolved := False;
        repeat
          { 주의: PostgreSQL 은 실패한 문장이 트랜잭션 전체를 깬다 — 그 행을 건너뛰고 계속하면 뒤의 행이 모두
            실패하고, 끝의 COMMIT 은 오류 없이 롤백이 된다(앞에서 "성공"한 행까지 사라진다). 건너뛸 수 있는
            방식일 때는 행마다 savepoint 로 감싼다. }
          var LGuarded := LDeltaSavepoints;
          if LGuarded then
          begin
            LConn.BeginSavepoint('lumi_delta');
          end;

          try
            var LInserted: TInsertedRow;
            try
              ExecuteOneDelta(LConn, LDialect, ADelta[I], LKeyArr, LInserted);
            except
              if LGuarded then
              begin
                LGuarded := False;
                LConn.RollbackToSavepoint('lumi_delta');
              end;

              raise;
            end;

            if LGuarded then
            begin
              LConn.ReleaseSavepoint('lumi_delta');
            end;

            LResolved := True;   // 성공

            ADone[I].Outcome := doSaved;

            // INSERT 직후 서버가 채번한 키를 받아 둔다. 행에는 트랜잭션이 끝난 뒤에 넣는다 — 롤백한 번호가 남으면
            //   다음에 그 번호로 저장된다.
            if ADelta[I].Status = susInserted then
            begin
              var LKeyIdx := FindGeneratedKeyIndex(LDialect, ADelta[I], LKeyArr);
              if LKeyIdx >= 0 then
              begin
                var LId: Int64;
                if LInserted.KeyFound then
                begin
                  ADone[I].KeyIndex := LKeyIdx;
                  ADone[I].KeyValue := LInserted.KeyValue;
                end
                else
                if TakesLastInsertId(ADelta[I].FieldNames[LKeyIdx]) and TryFetchLastInsertId(LConn, LDialect, True, LId) then
                begin
                  ADone[I].KeyIndex := LKeyIdx;
                  ADone[I].KeyValue := LId;
                end;
              end;

              ADone[I].Given := ReadGiven(LConn, LDialect, ADelta[I], LKeyArr, LInserted, ADone[I].KeyIndex, ADone[I].KeyValue, True);
            end;
          except
            on E: Exception do
            begin
              var LAction: TReconcileAction;
              if Assigned(FOnReconcileError) then
              begin
                LAction := raSkip;   // 핸들러에 전달하는 기본값
                FOnReconcileError(Self, ADelta[I], E.Message, LAction);
              end
              else
              begin
                // 핸들러 없음: AMaxErrors=-1 은 첫 오류에서 즉시 중단(문서 계약), 그 외는 skip.
                if AMaxErrors < 0 then
                begin
                  LAction := raAbort;
                end
                else
                begin
                  LAction := raSkip;
                end;
              end;

              // raRetry: 아직 재시도하지 않았으면 같은 델타를 1회 재실행한다. 재시도도 실패해 여기
              //   다시 오면 raSkip 으로 강등한다(무한 루프 방지 — 재시도 카운터 1).
              if (LAction = raRetry) and (not LRetried) then
              begin
                LRetried := True;
              end
              else
              begin
                if LAction = raRetry then
                begin
                  LAction := raSkip;
                end;

                case LAction of
                  raAbort:
                    begin
                      // 즉시 중단 — 반환값(오류 건수)은 의미 없다(예외로 전파). 집계 없이 롤백/재던짐.
                      if LOwnTx then
                      begin
                        LConn.Rollback;
                        LRolledBack := True;   // 아래 안전망 except 의 이중 Rollback 방지
                      end;

                      raise;
                    end;
                  raCancel:
                    begin
                      // v1 단순화(브리프 말미 허용): raCancel = raSkip 집계 + 로컬 편집 원복.
                      //   오류로 집계되므로 부분 성공 경로(Refresh)를 타 결국 DB 기준으로 재조회된다.
                      Inc(LErrors);
                      ADone[I].Outcome := doCancelled;
                      if LOwnRows then
                      begin
                        RevertDeltaLocal(ADelta[I], LKeyArr);
                      end;
                    end;
                  raRefresh:
                    begin
                      // RefreshRecord 로 이 행만 DB 기준 재조회한 뒤 raSkip 과 동일하게 집계한다.
                      //   재조회 자체가 실패해도(예: 이미 삭제됨) 무해하게 넘어간다.
                      Inc(LErrors);
                      if LOwnRows then
                      begin
                        RefreshDeltaLocal(ADelta[I], LKeyArr);
                      end;
                    end;
                  raSkip:
                    begin
                      Inc(LErrors);
                    end;
                end;

                if (AMaxErrors >= 0) and (LErrors > AMaxErrors) then
                begin
                  if LOwnTx then
                  begin
                    LConn.Rollback;
                    LRolledBack := True;
                  end
                  else
                  if LHasPoint then
                  begin
                    LHasPoint := False;
                    UndoToDeltaPoint(LConn);
                  end;

                  // 모두 되돌렸으니 저장된 행은 없다.
                  for var LEach := 0 to High(ADone) do
                  begin
                    ADone[LEach].Outcome := doFailed;
                    ADone[LEach].KeyIndex := -1;
                    ADone[LEach].Given := nil;
                  end;

                  Result := LErrors;
                  Exit;
                end;

                LResolved := True;
              end;
            end;
          end;
        until LResolved;
      end;

      if LOwnTx then
      begin
        LConn.Commit;
      end
      else
      if LHasPoint then
      begin
        ReleaseDeltaPoint(LConn);
      end;
    except
      // 안전망: raAbort 경로에서 이미 롤백됐으면(LRolledBack) 이중 Rollback 을 피한다. 자체 소유
      //   트랜잭션이고(LOwnTx) 아직 롤백되지 않았을 때만(예: Commit 자체 실패) 롤백을 시도한다.
      //   사용자 소유 트랜잭션(LOwnTx=False)이면 savepoint 까지만 되돌린다. rollback 자체가 실패하면 연결/트랜잭션
      //   상태 이상이므로 로깅 후 원본 예외를 그대로 다시 던진다.
      if LHasPoint then
      begin
        UndoToDeltaPoint(LConn);
      end;

      if LOwnTx and (not LRolledBack) then
      begin
        try
          LConn.Rollback;
        except
          on ERb: Exception do
          begin
            TLog.Instance.Error(Format('ApplyDelta 안전망 rollback 실패: %s: %s',
              [ERb.ClassName, ERb.Message]), 'DB');
          end;
        end;
      end;

      raise;
    end;

    // 끝났다 — 채번된 키와 서버가 넣은 기본값을 행에 넣는다
    for var I := 0 to High(ADone) do
    begin
      if (ADone[I].KeyIndex >= 0) or (ADone[I].Given <> nil) then
      begin
        var LNewRow := CopyRowValues(ADelta[I].CurrentValues);
        if ADone[I].KeyIndex >= 0 then
        begin
          LNewRow[ADone[I].KeyIndex] := ADone[I].KeyValue;
        end;

        for var LGiven in ADone[I].Given do
        begin
          LNewRow[LGiven.Key] := LGiven.Value;
        end;

        TMemoryDataSetAccess(ASource).SetRowValues(ADelta[I].RawRowIdx, LNewRow);
      end;
    end;

    Result := LErrors;
  finally
    FApplying := False;
    FDeltaSource := nil;
  end;
end;

function TCustomQuery.LocateDeltaRow(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): Boolean;
var
  LVals: TArray<Variant>;
begin
  // 델타의 키 컬럼 현재 값으로 자기 로컬 행을 찾아(Locate) 커서를 옮긴다. 델타 배열은
  //   스냅샷이라 커서 이동이 이후 반복에 영향을 주지 않는다. 키 값을 특정할 수 없으면
  //   (예: 원본 스냅샷만 있는 삭제 델타) False — 호출자가 best-effort 로 조용히 넘어간다.
  Result := False;
  if not Active then
  begin
    Exit;
  end;

  // 자기 델타면 행 번호를 안다 — 키가 아직 비어 있는 새 행이 여럿이면 키로는 가를 수 없다.
  if (ADelta.RawRowIdx >= 0) and (ADelta.Status <> susDeleted) then
  begin
    Exit(GotoRawRow(ADelta.RawRowIdx));
  end;

  var LNames := TStringBuilder.Create;
  try
    for var K in AKeyFields do
    begin
      var LIdx := -1;
      for var I := 0 to High(ADelta.FieldNames) do
      begin
        if SameText(ADelta.FieldNames[I], K) then
        begin
          LIdx := I;
          Break;
        end;
      end;

      if (LIdx < 0) or (LIdx > High(ADelta.CurrentValues)) then
      begin
        Exit;
      end;

      if LNames.Length > 0 then
      begin
        LNames.Append(';');
      end;

      LNames.Append(K);
      SetLength(LVals, Length(LVals) + 1);
      LVals[High(LVals)] := ADelta.CurrentValues[LIdx];
    end;

    if Length(LVals) = 0 then
    begin
      Exit;
    end;

    var LKeyValues: Variant;
    if Length(LVals) = 1 then
    begin
      LKeyValues := LVals[0];
    end
    else
    begin
      LKeyValues := VarArrayCreate([0, High(LVals)], varVariant);
      for var I := 0 to High(LVals) do
      begin
        LKeyValues[I] := LVals[I];
      end;
    end;

    Result := Locate(LNames.ToString, LKeyValues, []);
  finally
    LNames.Free;
  end;
end;

procedure TCustomQuery.RevertDeltaLocal(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>);
begin
  // 실패한 델타에 대응하는 자기 로컬 편집을 원본 값으로 되돌린다. 수정/삭제 revert 는 물리
  //   인덱스를 옮기지 않아 raw 인덱스 정합이 유지된다. 위치를 찾지 못하면 조용히 넘어간다
  //   (best-effort — raCancel 은 어차피 오류로 집계되어 이후 Refresh 가 DB 기준으로 되돌린다).
  if LocateDeltaRow(ADelta, AKeyFields) then
  begin
    RevertCurrentRecord;
  end;
end;

procedure TCustomQuery.RefreshDeltaLocal(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>);
begin
  if not LocateDeltaRow(ADelta, AKeyFields) then
  begin
    Exit;
  end;

  try
    RefreshRecord;
  except
    on E: Exception do
    begin
      // 재조회 실패(행이 이미 삭제됨 등)는 무해 스킵 — raRefresh 는 호출측에서 이미 오류로 집계했다.
      TLog.Instance.Warn(Format('raRefresh: RefreshRecord 실패(무시): %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TCustomQuery.GeneratedIndexes(ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>): TArray<Integer>;
begin
  Result := nil;
  // 하나뿐인 빈 키는 서버가 채번한다(가장 흔한 경우).
  if Length(AKeyFields) = 1 then
  begin
    var LIndex := DeltaFieldIndex(ADelta, AKeyFields[0]);
    if (LIndex >= 0) and IsBlankValue(ADelta, LIndex) then
    begin
      Result := [LIndex];
    end;
  end;

  var LKeyComesBack := (Result <> nil) and
    (TakesLastInsertId(ADelta.FieldNames[Result[0]]) or (ADialect.BuildInsertReturning('t', 'c') <> ''));
  for var I := 0 to High(ADelta.FieldNames) do
  begin
    if not IsBlankValue(ADelta, I) or (TArray.IndexOf<Integer>(Result, I) >= 0) or
      not (IsNumbered(ADelta.FieldNames[I]) or (DeltaFieldType(ADelta.FieldNames[I]) = ftAutoInc)) then
    begin
      Continue;
    end;

    // 키가 uuid 같은 기본값이고 번호는 다른 열의 것이면, 받아 올 수 있는 것은 번호다.
    if (Length(Result) = 1) and not LKeyComesBack then
    begin
      Result := [I] + Result;
      LKeyComesBack := True;
    end
    else
    begin
      Result := Result + [I];
    end;
  end;
end;

function TCustomQuery.FindGeneratedKeyIndex(ADialect: ISQLDialect; const ADelta: TDeltaRecord; const AKeyFields: TArray<string>): Integer;
begin
  var LGenerated := GeneratedIndexes(ADialect, ADelta, AKeyFields);
  Result := if LGenerated <> nil then LGenerated[0] else -1;
end;

function TCustomQuery.TakesLastInsertId(const AName: string): Boolean;
begin
  if IsNumbered(AName) or (DeltaFieldType(AName) = ftAutoInc) then
  begin
    Exit(True);
  end;

  // 적어 준 KeyFields 는 뷰의 열일 수도 있어, 사전이 모른다고 해서 아닌 것은 아니다.
  if HasOwnKeyFields then
  begin
    Exit(not FNumberedKnown or (FNumberedColumns = nil));
  end;

  Result := not FNumberedKnown and (DeltaFieldType(AName) in NumberTypes);
end;

function TCustomQuery.WantedColumns(const ADelta: TDeltaRecord; const AKeyFields: TArray<string>;
  const ALeftOut: TArray<Integer>): TArray<Integer>;
begin
  Result := nil;
  for var LIndex in ALeftOut do
  begin
    var LName := ADelta.FieldNames[LIndex];
    // 키를 모르면 이 행을 다시 찾지 못한다
    if (FFetchDefaults or MatchText(LName, AKeyFields)) and not MatchText(LName, FPlainColumns) then
    begin
      Result := Result + [LIndex];
    end;
  end;
end;

function TCustomQuery.CanReturn(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AWanted: TArray<Integer>): Boolean;
begin
  Result := False;
  var LIsOracle := ADialect.DialectName = 'oracle';
  var LReturning: IDbInsertReturning;
  if (AWanted = nil) or FReturnsOther or
    not (LIsOracle or Supports(AConn, IDbInsertReturning, LReturning) and LReturning.ReturnsInserted) then
  begin
    Exit;
  end;

  for var LIndex in AWanted do
  begin
    var LName := ADelta.FieldNames[LIndex];
    if not MatchText(LName, FGivenColumns) then
    begin
      Exit;
    end;

    // BLOB 과 긴 글은 드라이버가 SELECT 에서만 따로 읽는다.
    var LType := DeltaFieldType(LName);
    if LType in [ftBlob, ftBytes, ftVarBytes, ftGraphic, ftMemo, ftWideMemo, ftDataSet] then
    begin
      Exit;
    end;

    // OUT 파라미터의 글은 4000 자까지다.
    if LIsOracle and (LType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar]) and (GivenDef(LIndex).Size > 4000) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

function TCustomQuery.GivenDef(AIndex: Integer): TMemoryFieldDef;
begin
  var LSource: TCustomMemoryDataSet := if FDeltaSource <> nil then FDeltaSource else Self;
  Result := TMemoryDataSetAccess(LSource).SchemaDefs[AIndex];
end;

function TCustomQuery.GivenValue(AQR: TQueryResult; ACol, AIndex: Integer): Variant;
begin
  var LSource: TCustomMemoryDataSet := if FDeltaSource <> nil then FDeltaSource else Self;
  var LDef := GivenDef(AIndex);
  Result := StoredCellValue(AQR, ACol, LDef, LSource.FindField(LDef.Name));
end;

function TCustomQuery.ReadGivenRow(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const ARow: TArray<Variant>; const AKeyFields: TArray<string>; const AShown: TArray<Integer>; var AFound: TArray<TPair<Integer, Variant>>): Boolean;
begin
  Result := False;
  var LColumns := '';
  for var LIndex in AShown do
  begin
    LColumns := LColumns + (if LColumns <> '' then ', ' else '') + SavedColumn(AConn, ADialect, ADelta.FieldNames[LIndex]);
  end;

  var LParams: TArray<TParamValue>;
  var LWhere := DeltaKeyWhere(AConn, ADialect, ADelta, ARow, AKeyFields, LParams);
  var LQR: TQueryResult := nil;
  BeginFullBlobs;
  try
    LQR := AConn.QueryResult('SELECT ' + LColumns + ' FROM ' + SavedTable(AConn, ADialect) + ' WHERE ' + LWhere, LParams);
  finally
    EndFullBlobs;
  end;

  try
    if (LQR = nil) or not LQR.Success then
    begin
      raise EDatabaseError.Create(if LQR <> nil then LQR.ErrorMessage else '');
    end;

    if LQR.RowCount <> 1 then
    begin
      Exit;
    end;

    Result := True;
    for var I := 0 to High(AShown) do
    begin
      if LQR.Rows[0][I] = NULL_MARKER then
      begin
        FPlainColumns := FPlainColumns + [ADelta.FieldNames[AShown[I]]];
      end
      else
      begin
        AFound := AFound + [TPair<Integer, Variant>.Create(AShown[I], GivenValue(LQR, I, AShown[I]))];
      end;
    end;
  finally
    LQR.Free;
  end;
end;

function TCustomQuery.ReadGiven(AConn: IDatabaseConnection; ADialect: ISQLDialect; const ADelta: TDeltaRecord;
  const AKeyFields: TArray<string>; const AInserted: TInsertedRow; AKeyIndex: Integer; const AKeyValue: Variant;
  AInTransaction: Boolean): TArray<TPair<Integer, Variant>>;
const
  SAVEPOINT_NAME = 'lumi_given';
var
  LFound: TArray<TPair<Integer, Variant>>;
  LHasRow: Boolean;

  procedure Remember(const AIndexes: TArray<Integer>; var ANames: TArray<string>);
  begin
    for var LIndex in AIndexes do
    begin
      if not MatchText(ADelta.FieldNames[LIndex], ANames) then
      begin
        ANames := ANames + [ADelta.FieldNames[LIndex]];
      end;
    end;
  end;

  // INSERT 가 돌려준 것이 지금 저장되어 있는 것과 같은지
  function IsAsReturned: Boolean;
  begin
    Result := Length(LFound) = Length(AInserted.Values);
    for var I := 0 to High(AInserted.Values) do
    begin
      Result := Result and (LFound[I].Key = AInserted.Values[I].Key) and SameFieldValue(LFound[I].Value, AInserted.Values[I].Value);
    end;
  end;

  // 오류의 글, '' = 되었다. AShown = nil: 테이블의 열 이름을 읽는다. PostgreSQL 은 실패한 문장이 트랜잭션을 깬다.
  function Attempt(const ARow: TArray<Variant>; const AKnown: TArray<string>; const AShown: TArray<Integer>): string;
  begin
    Result := '';
    var LGuarded := AInTransaction and (ADialect.DialectName = 'postgresql');
    if LGuarded and (AShown <> nil) then
    begin
      LGuarded := False;
      for var LIndex in AShown do
      begin
        LGuarded := LGuarded or not MatchText(ADelta.FieldNames[LIndex], FGivenColumns);
      end;
    end;

    if LGuarded then
    begin
      AConn.Execute('SAVEPOINT ' + SAVEPOINT_NAME);
    end;

    try
      if AShown = nil then
        ReadStoredColumns(AConn, ADialect)
      else
      begin
        LHasRow := ReadGivenRow(AConn, ADialect, ADelta, ARow, AKnown, AShown, LFound);
        Remember(AShown, FGivenColumns);
        for var LName in AKnown do
        begin
          Remember([DeltaFieldIndex(ADelta, LName)], FGivenColumns);
        end;
      end;
    except
      on E: Exception do
      begin
        Result := if E.Message <> '' then E.Message else E.ClassName;
      end;
    end;

    if LGuarded then
    begin
      if Result <> '' then
      begin
        AConn.Execute('ROLLBACK TO SAVEPOINT ' + SAVEPOINT_NAME);
      end;

      AConn.Execute('RELEASE SAVEPOINT ' + SAVEPOINT_NAME);
    end;
  end;

  // AShown 에서 이 테이블에 있는 열. 없는 것은 다시 묻지 않는다.
  function OfTable(const AShown: TArray<Integer>): TArray<Integer>;
  begin
    Result := nil;
    for var LIndex in AShown do
    begin
      if MatchText(SavedColumnName(AConn, ADialect, ADelta.FieldNames[LIndex]), FStoredColumns) then
        Result := Result + [LIndex]
      else
        FPlainColumns := FPlainColumns + [ADelta.FieldNames[LIndex]];
    end;
  end;

begin
  Result := nil;
  LFound := nil;
  LHasRow := False;
  if AInserted.Returned <> nil then
  begin
    var LIsKnown := True;
    for var LIndex in AInserted.Returned do
    begin
      LIsKnown := LIsKnown and MatchText(ADelta.FieldNames[LIndex], FReturnedColumns);
    end;

    if LIsKnown then
    begin
      Exit(AInserted.Values);
    end;
  end;

  var LAsked: TArray<Integer> := nil;
  for var LIndex in WantedColumns(ADelta, AKeyFields, AInserted.LeftOut) do
  begin
    if (LIndex <> AKeyIndex) or VarIsNull(AKeyValue) then
    begin
      LAsked := LAsked + [LIndex];
    end;
  end;

  if FColumnsRead then
  begin
    LAsked := OfTable(LAsked);
  end;

  if LAsked = nil then
  begin
    Exit;
  end;

  // 빠진 키가 있으면 아는 것만으로 찾는다. 두 행이 나오면 어느 것인지 모른다.
  var LRow := Copy(ADelta.CurrentValues);
  if AKeyIndex >= 0 then
  begin
    LRow[AKeyIndex] := AKeyValue;
  end;

  var LKnown: TArray<string> := nil;
  for var LKey in AKeyFields do
  begin
    var LIndex := DeltaFieldIndex(ADelta, LKey);
    if (LIndex >= 0) and not (VarIsNull(LRow[LIndex]) or VarIsEmpty(LRow[LIndex])) then
    begin
      LKnown := LKnown + [LKey];
    end;
  end;

  // 키가 uuid 이고 받은 번호가 다른 열의 것일 수 있다
  if (LKnown = nil) and (AKeyIndex >= 0) and not VarIsNull(AKeyValue) then
  begin
    LKnown := [ADelta.FieldNames[AKeyIndex]];
  end;

  if LKnown = nil then
  begin
    Exit;
  end;

  // SELECT 가 다른 테이블에서 가져오거나 셈한 열은 이 테이블에 없다. 그런 열은 읽어 보고서 안다.
  var LFailure := Attempt(LRow, LKnown, LAsked);
  if (LFailure <> '') and not FColumnsRead and (Attempt(LRow, LKnown, nil) = '') then
  begin
    LAsked := OfTable(LAsked);
    LFailure := if LAsked <> nil then Attempt(LRow, LKnown, LAsked) else '';
  end;

  if LFailure <> '' then
  begin
    // 읽을 권한이 없는 테이블일 수 있다. 행마다 다시 묻지 않는다.
    for var LIndex in LAsked do
    begin
      FPlainColumns := FPlainColumns + [ADelta.FieldNames[LIndex]];
    end;

    TLog.Instance.Warn(Format('%s: 저장한 행의 기본값을 읽지 못함: %s', [FTableName, LFailure]), 'DB');
  end;

  // 처음 돌려받았을 때 한 번 견주어 본다. 저장한 뒤에 트리거가 고친 값은 돌아오지 않는다.
  if LHasRow and (AInserted.Returned <> nil) then
  begin
    FReturnsOther := not IsAsReturned;
    if not FReturnsOther then
    begin
      Remember(AInserted.Returned, FReturnedColumns);
    end;
  end;

  Result := LFound;
end;

function TCustomQuery.TryFetchLastInsertId(AConn: IDatabaseConnection; ADialect: ISQLDialect; AInTransaction: Boolean;
  out AId: Int64): Boolean;
const
  SAVEPOINT_NAME = 'lumi_last_id';
begin
  Result := False;
  AId := 0;

  var LSQL := ADialect.LastInsertIdSQL;
  if LSQL = '' then
  begin
    Exit;   // 방언 미지원 — 회수 스킵(예: Oracle)
  end;

  var Guarded := AInTransaction and SameText(ADialect.DialectName, 'postgresql');
  if Guarded then
    AConn.Execute('SAVEPOINT ' + SAVEPOINT_NAME);

  var LQR := AConn.QueryResult(LSQL);
  try
    if Guarded then
    begin
      if (LQR = nil) or not LQR.Success then
        AConn.Execute('ROLLBACK TO SAVEPOINT ' + SAVEPOINT_NAME);
      AConn.Execute('RELEASE SAVEPOINT ' + SAVEPOINT_NAME);
    end;

    if (LQR = nil) or (not LQR.Success) or (LQR.RowCount <> 1) or (Length(LQR.Columns) = 0) then
    begin
      Exit;   // 조회 실패 — INSERT 자체는 이미 성공했으므로 조용히 스킵(회수만 실패)
    end;

    var LCell := LQR.Rows[0][0];
    if LCell = NULL_MARKER then
    begin
      Exit;
    end;

    Result := TryStrToInt64(LCell, AId);
  finally
    LQR.Free;
  end;
end;

function TCustomQuery.ApplyUpdates(AMaxErrors: Integer): Integer;
var
  LDelta: TDeltaRecords;
  LDone: TArray<TDeltaDone>;
begin
  // 즉시(write-through) 모드에서는 Post/Delete 시점에 이미 DB 로 반영됐고 추적 델타가 없다.
  //   ApplyUpdates 는 no-op(0 반환) — 캐시 모드에서만 실제 일괄 반영을 수행한다.
  if not FCachedUpdates then
  begin
    Exit(0);
  end;

  LDelta := BuildDelta;

  // 자기 델타를 공용 본체로 반영(트랜잭션 래핑·중첩 규칙·reconcile 포함). raCancel 로컬 원복 허용.
  //   델타가 비어도 검증(Connection/TableName)은 수행하고 0 을 돌려준다. 키는 저장할 것이 있을 때만 묻는다.
  Result := ApplyDeltaRecords(Self, LDelta, AMaxErrors, LDone);

  if Length(LDelta) = 0 then
  begin
    // 반영할 변경이 없었으므로 Merge/Refresh 후처리도 불필요.
    Exit;
  end;

  if Result = 0 then
  begin
    MergeChangeLog;
    CatchUpWithMaster;
  end
  else
  if (AMaxErrors >= 0) and (Result > AMaxErrors) then
  begin
    // 모두 되돌렸다. 변경은 그대로 두어 고쳐서 다시 부를 수 있게 한다.
    Exit;
  end
  else
  begin
    // 부분 성공(일부 skip/cancel/refresh). 커밋된 델타가 change log 에 남으면 재호출 시 중복
    //   적용(INSERT 중복 등)되므로, 커밋된 결과를 DB 기준으로 재조회(Refresh)해 change log 를
    //   정리한다. 스킵된 델타의 편집 내용은 DB 에 반영되지 않았으므로 함께 폐기되며, 사용자는
    //   OnReconcileError 로 이미 통지받았다. (사용자 트랜잭션 참여 중이면 아직 미커밋일 수 있으나
    //   Refresh 는 현재 트랜잭션 스냅샷 기준으로 조회하므로 정합은 유지된다.)
    TLog.Instance.Warn(Format('ApplyUpdates 부분 성공(실패 %d 건) — 커밋분 재조회로 change log 정리',
      [Result]), 'DB');
    RereadRows;
  end;
end;

function TCustomQuery.ApplyDelta(ASource: TCustomMemoryDataSet; AMaxErrors: Integer): Integer;
begin
  if ASource = nil then
  begin
    raise EDatabaseError.Create(SRes(@SApplyDeltaSourceNil));
  end;

  var LDelta := ASource.BuildDelta;
  var LDone: TArray<TDeltaDone>;
  Result := ApplyDeltaRecords(ASource, LDelta, AMaxErrors, LDone);

  // 저장된 행만 합친다. 저장된 행이 변경으로 남으면 다시 부를 때 두 번 저장되고, 저장하지 못한 행이 빠지면 잃는다.
  var LSaved := autofree TList<Integer>.Create;
  for var I := 0 to High(LDone) do
  begin
    case LDone[I].Outcome of
      doSaved:
        LSaved.Add(LDelta[I].RawRowIdx);
      doCancelled:
        ASource.RevertRow(LDelta[I].RawRowIdx);
    end;
  end;

  if Result = 0 then
  begin
    ASource.MergeChangeLog;
  end
  else
  begin
    ASource.MergeRows(LSaved.ToArray);
  end;
end;

procedure TCustomQuery.RefreshRecord;

  // 이름으로 필드 타입을 찾는다(ExecuteOneDelta 의 FieldTypeOf 와 동일 패턴 — WHERE 절 바인딩용).
  function FieldTypeOf(const AName: string): TFieldType;
  begin
    var LF := FindField(AName);
    if LF <> nil then
    begin
      Exit(LF.DataType);
    end;

    Result := ftString;
  end;

var
  LRawIdx: Integer;
  LKeyArr: TArray<string>;
  LNames: TArray<string>;
  LConn: IDatabaseConnection;
  LDialect: ISQLDialect;
  LWherePart: string;
  LParams: TArray<TParamValue>;
  LParamSeq: Integer;
begin
  if FConnection = nil then
  begin
    raise EDatabaseError.Create(SRes(@SRefreshRecordConnectionNotSpecified));
  end;

  if FTableName = '' then
  begin
    raise EDatabaseError.Create(SRes(@SRefreshRecordTableNameNotSpecified));
  end;

  UpdateCursorPos;   // 막 연 데이터셋의 내부 커서는 화면이 서 있는 행이 아니라 읽어 둔 끝에 있다
  LRawIdx := CurrentRawRowIdx;
  if LRawIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SRefreshRecordCursorNotOnValidRow));
  end;

  LConn := FConnection.Connection;
  if LConn = nil then
  begin
    raise EDatabaseError.Create(SRes(@SRefreshRecordConnectionNil));
  end;

  LDialect := FConnection.Lease.Provider.Dialect;
  // 아래의 조회들이 같은 연결의 페이징 커서를 파괴하므로 부분 페치 중이면 무효화 표시.
  InvalidatePartialCursor;

  LKeyArr := SaveKeys(LConn, LDialect);
  if LKeyArr = nil then
  begin
    RaiseNoKey(@SRefreshRecordTableNameNotSpecified, @SRefreshRecordKeyFieldsNotSpecified);
  end;

  LNames := SchemaFieldNames;

  // WHERE 절 조립 — ExecuteOneDelta 의 키 경로와 동일 패턴(:pN 바인딩, 값은 현재 행 기준).
  LWherePart := '';
  SetLength(LParams, 0);
  LParamSeq := 0;
  for var LK in LKeyArr do
  begin
    var LIdx := -1;
    for var I := 0 to High(LNames) do
    begin
      if SameText(LNames[I], LK) then
      begin
        LIdx := I;
        Break;
      end;
    end;

    if LIdx < 0 then
    begin
      raise EDatabaseError.Create(SRes(@SRefreshRecordKeyFieldNotInSchema, [LK]));
    end;

    var LPName := 'k' + IntToStr(LParamSeq);
    Inc(LParamSeq);
    if LWherePart <> '' then
    begin
      LWherePart := LWherePart + ' AND ';
    end;

    LWherePart := LWherePart + SavedColumn(LConn, LDialect, LNames[LIdx]) + ' = :' + LPName;

    var LKeyVal := GetActiveFieldValue(LIdx);
    SetLength(LParams, Length(LParams) + 1);
    case FieldTypeOf(LK) of
      ftInteger, ftSmallint, ftLargeint, ftAutoInc:
        LParams[High(LParams)] := TParamValue.FromInt(LPName, Int64(VarAsType(LKeyVal, varInt64)));
      ftFloat, ftCurrency, ftBCD:
        LParams[High(LParams)] := NumberParam(LPName, LKeyVal);
      ftFMTBcd:
        LParams[High(LParams)] := BigNumberParam(LPName, LKeyVal, FConnection.Driver);
      ftBoolean:
        LParams[High(LParams)] := TParamValue.FromBool(LPName, Boolean(LKeyVal));
      ftDate, ftTime, ftDateTime, ftTimeStamp:
        LParams[High(LParams)] := TParamValue.FromDateTime(LPName, TDateTime(LKeyVal));
    else
      LParams[High(LParams)] := TParamValue.FromText(LPName, VarToStr(LKeyVal));
    end;
  end;

  var LSQL := Format('SELECT * FROM %s WHERE %s', [SavedTable(LConn, LDialect), LWherePart]);
  var LQR: TQueryResult := nil;
  BeginFullBlobs;
  try
    LQR := LConn.QueryResult(LSQL, LParams);
  finally
    EndFullBlobs;
  end;

  try
    if (LQR = nil) or (not LQR.Success) then
    begin
      if LQR <> nil then
      begin
        raise EDatabaseError.Create(SRes(@SRefreshRecordRequeryFailed, [LQR.ErrorMessage]));
      end
      else
      begin
        raise EDatabaseError.Create(SRes(@SRefreshRecordRequeryResultNil));
      end;
    end;

    if LQR.RowCount = 0 then
    begin
      raise EDatabaseError.Create(SRes(@SRefreshRecordRowNoLongerExists));
    end;

    // 스키마 이름 매칭으로 TMemoryRow 구성 — SELECT * 결과 컬럼 순서가 스키마 순서와 다를 수 있다.
    var LRow: TMemoryRow;
    SetLength(LRow, Length(LNames));
    for var J := 0 to High(LQR.Columns) do
    begin
      if SameText(LQR.Columns[J].Name, ROWID_HIDDEN_COL) then
      begin
        Continue;
      end;

      var LSchemaIdx := -1;
      for var I := 0 to High(LNames) do
      begin
        if SameText(LNames[I], LQR.Columns[J].Name) then
        begin
          LSchemaIdx := I;
          Break;
        end;
      end;

      if LSchemaIdx < 0 then
      begin
        Continue;   // 스키마에 없는 컬럼(SELECT * 가 더 많은 컬럼을 반환하는 경우) — 무시
      end;

      LRow[LSchemaIdx] := StoredCellValue(LQR, J, SchemaDefs[LSchemaIdx], FindField(SchemaDefs[LSchemaIdx].Name));
    end;

    // LogChanges/저널 무관 직접 대입(SetRowValues) — 리프레시는 델타로 기록되지 않는다.
    //   FApplying 로 감싸 내부 조작이 write-through 훅을 재진입하지 않게 한다(관례 일치).
    //   중첩 호출(raRefresh 경유 ApplyDeltaRecords 루프 안에서 호출되는 경우) 시
    //   바깥 가드를 무력화하지 않도록 직전 값을 저장/복원한다.
    var LWasApplying := FApplying;
    FApplying := True;
    try
      SetRowValues(LRawIdx, LRow);
    finally
      FApplying := LWasApplying;
    end;
  finally
    LQR.Free;
  end;
end;

function TCustomQuery.CurrentMasterKey: string;
begin
  Result := '';
  if (FMasterSource = nil) or (FMasterSource.DataSet = nil) or not FMasterSource.DataSet.Active then
  begin
    Exit;
  end;

  var LMaster := FMasterSource.DataSet;
  if FMapper.Active then
  begin
    // 매퍼 문은 마스터의 어느 필드든 쓸 수 있다.
    for var I := 0 to LMaster.FieldCount - 1 do
    begin
      if not LMaster.Fields[I].IsBlob then
      begin
        Result := Result + LMaster.Fields[I].FieldName + '=' +
          (if LMaster.Fields[I].IsNull then #0 else LMaster.Fields[I].AsString) + #1;
      end;
    end;

    Exit;
  end;

  for var I := 0 to FParams.Count - 1 do
  begin
    var LParam := FParams[I];
    var LField := if LParam.IsNull and not LParam.Bound then LMaster.FindField(LParam.Name) else nil;
    if LField <> nil then
    begin
      Result := Result + LParam.Name + '=' + (if LField.IsNull then #0 else LField.AsString) + #1;
    end;
  end;
end;

procedure TCustomQuery.MasterLeaving;
begin
  if not Active or (FMasterKey = '') then
  begin
    Exit;
  end;

  CheckBrowseMode;   // 고치던 행은 마스터가 떠나기 전에 저장한다
  if HasUnsentChanges then
  begin
    raise EDatabaseError.Create(SRes(@SMasterMoveOverUnsentChanges, [if Name <> '' then Name else ClassName, ChangeCount]));
  end;

  CheckLeaveRecord;   // 이 데이터셋을 마스터로 둔 것도
end;

{ 마스터의 레코드나 값이 바뀌었다. 보내지 않은 변경이 있으면 행을 그대로 두고, 가져온 값이 달라졌으면 나중에 읽는다. }
procedure TCustomQuery.FollowMaster;
begin
  if FCachedUpdates then
  begin
    CheckBrowseMode;
  end;

  if HasUnsentChanges then
  begin
    FMasterKeyChanged := CurrentMasterKey <> FMasterKey;
    Exit;
  end;

  Refresh;
end;

procedure TCustomQuery.CatchUpWithMaster;
begin
  if FMasterKeyChanged and Active and not HasUnsentChanges then
  begin
    Refresh;
  end;
end;

function TCustomQuery.CanSaveUpdates: Boolean;
begin
  Result := FCachedUpdates;
end;

procedure TCustomQuery.SaveUpdates;
begin
  ApplyUpdates(-1);
end;

procedure TCustomQuery.CancelUpdates;
begin
  inherited;

  CatchUpWithMaster;
end;

procedure TCustomQuery.RereadRows;
begin
  var LWasRereading := FRereading;
  FRereading := True;
  try
    Refresh;
  finally
    FRereading := LWasRereading;
  end;
end;

procedure TCustomQuery.RequeryDetail;
var
  LToken: IDetailDebounceToken;   // 클로저 캡처 — var 블록 필수(CLAUDE.md)
  LGen: Integer;                    // 클로저 캡처 — var 블록 필수
begin
  // DetailDelay=0(기본) — 즉시 재조회, 기존(수정 전) 동작과 동일.
  if FDetailDelay <= 0 then
  begin
    FollowMaster;
    Exit;
  end;

  // DetailDelay>0 — 세대 카운터 증가 후 지연 큐잉. 토큰은 인스턴스당 1개만 지연 생성하고
  //   재사용한다(재조회 요청마다 새로 만들 필요 없음 — 소멸 시에만 Cancelled 로 무효화).
  Inc(FDetailGen);
  if FDetailToken = nil then
  begin
    FDetailToken := TDetailDebounceToken.Create(Self);
  end;

  LToken := FDetailToken;
  LGen := FDetailGen;
  TThread.ForceQueue(nil,
    procedure
    begin
      // 소유자가 이미 소멸됐으면 Owner 역참조에 절대 접근하지 않는다(UAF 방지).
      if LToken.Cancelled then
      begin
        Exit;
      end;

      // 이 클로저를 큐잉한 이후 master 가 더 이동했으면(더 최신 세대가 큐잉됨) 건너뛴다
      //   — 마지막 이동 기준 1회만 재조회.
      if LToken.Owner.FDetailGen <> LGen then
      begin
        Exit;
      end;

      if not LToken.Owner.Active then
      begin
        Exit;
      end;

      LToken.Owner.FollowMaster;
    end, FDetailDelay);
end;

{$ENDREGION}

{$REGION 'TMapper'}

function TMapper.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

constructor TMapper.Create(AOwner: TPersistent);
begin
  inherited Create;

  FOwner := AOwner;
  FActive := False;
  FXml := TStringList.Create;
  TStringList(FXml).OnChange := XmlChanged;
end;

destructor TMapper.Destroy;
begin
  FXml.Free;

  inherited;
end;

procedure TMapper.Assign(ASource: TPersistent);
begin
  if ASource is TMapper then
  begin
    var LSrc := TMapper(ASource);
    FActive := LSrc.FActive;
    FStatementId := LSrc.FStatementId;
    FXml.Assign(LSrc.FXml);   // XmlChanged → Changed 발화(값 반영 통보)
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TMapper.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TMapper.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Changed;
  end;
end;

procedure TMapper.SetStatementId(const AValue: string);
begin
  if FStatementId <> AValue then
  begin
    FStatementId := AValue;
    Changed;
  end;
end;

procedure TMapper.SetXml(AValue: TStrings);
begin
  FXml.Assign(AValue);   // XmlChanged 가 Changed 를 발화한다.
end;

procedure TMapper.XmlChanged(ASender: TObject);
begin
  Changed;
end;

class function TMapper.CheckXml(const AXml: string): string;
begin
  Result := '';
  var Mapper := TMyBatis.Create;
  var Params := TMyBatisParams.Create;
  try
    try
      Mapper.LoadMapperString(AXml);
    except
      on E: Exception do
        Exit(E.Message);
    end;
    // a statement id twice is a mistake unless each has its own databaseId
    var Seen := TDictionary<string, Boolean>.Create;
    var Databases := TList<string>.Create;
    try
      Databases.Add('');
      for var Tag in TRegEx.Matches(AXml, '<(?:select|insert|update|delete)\b[^>]*>', [roIgnoreCase]) do
      begin
        var Id := TRegEx.Match(Tag.Value, '\bid\s*=\s*"([^"]*)"');
        var Database := TRegEx.Match(Tag.Value, '\bdatabaseId\s*=\s*"([^"]*)"');
        var Key := '';
        if Id.Success then
          Key := Id.Groups[1].Value;
        if Database.Success then
        begin
          Key := Key + '@' + LowerCase(Database.Groups[1].Value);
          if not Databases.Contains(LowerCase(Database.Groups[1].Value)) then
            Databases.Add(LowerCase(Database.Groups[1].Value));
        end;
        if Seen.ContainsKey(Key) then
          Exit(Format(SRes(@SMapperDuplicateStatement), [Key]));
        Seen.Add(Key, True);
      end;
      // every statement built once per database it can run on (the plain ones, and each databaseId's)
      for var DatabaseId in Databases do
      begin
        var ForDatabase := TMyBatis.Create;
        try
          ForDatabase.DatabaseId := DatabaseId;
          { built with no values: every condition is left out here }
          ForDatabase.AllowsAllRows := True;
          ForDatabase.LoadMapperString(AXml);
          for var Id in ExtractMapperStatementIds(AXml) do
          begin
            if not ForDatabase.HasStatement(Id) then
              Continue;
            var Bound: TArray<TParamValue>;
            try
              ForDatabase.BuildSQL(Id, Params, Bound);
            except
              on E: Exception do
                Exit(Format(SRes(@SMapperStatementFault), [Id, E.Message]));
            end;
          end;
        finally
          ForDatabase.Free;
        end;
      end;
    finally
      Databases.Free;
      Seen.Free;
    end;
  finally
    Params.Free;
    Mapper.Free;
  end;
end;

// the form check's view of a Mapper block of a form file: its XML, and its statement id in it
function CheckMapperValues(const ANamesAndValues: TArray<string>): string;
begin
  var Xml := '';
  var StatementId := '';
  var I := 0;
  while I < High(ANamesAndValues) do
  begin
    if SameText(ANamesAndValues[I], 'Xml') then
      Xml := ANamesAndValues[I + 1]
    else if SameText(ANamesAndValues[I], 'StatementId') then
      StatementId := ANamesAndValues[I + 1];
    Inc(I, 2);
  end;
  if Trim(Xml) = '' then
    Exit('');
  Result := TMapper.CheckXml(Xml);
  if (Result = '') and (StatementId <> '') then
  begin
    var Known := False;
    for var Id in ExtractMapperStatementIds(Xml) do
      Known := Known or (Id = StatementId);
    if not Known then
      Result := Format(SRes(@SMapperStatementIdNotInXml), [StatementId]);
  end;
end;

function TMapper.StatementIds: TArray<string>;
begin
  Result := [];
  if FXml.Count = 0 then
  begin
    Exit;
  end;

  // 디자인타임 조회용(Task 9 에디터 드롭다운) — 엔진에 statement id 열거 API 가 없어
  //   Xml 텍스트에서 statement 태그의 id 속성을 best-effort 로 추출한다. 어떤 실패도
  //   조용히 빈 배열로 흡수한다(에디터가 예외로 죽지 않게).
  try
    // 먼저 파싱 유효성만 확인한다(루트 형태 검증). 실패하면 빈 배열.
    var LMb := TMyBatis.Create;
    try
      LMb.LoadMapperString(FXml.Text);
    finally
      LMb.Free;
    end;

    Result := ExtractMapperStatementIds(FXml.Text);
  except
    Result := [];
  end;
end;

{$ENDREGION}

var
  ComponentsTexts: array[0..58] of TResStringItem;

initialization
  ComponentsTexts[0].Res := @SDbConnectionProviderFactoryNotRegistered; ComponentsTexts[0].Name := 'SDbConnectionProviderFactoryNotRegistered';
  ComponentsTexts[1].Res := @STransactionAlreadyActive; ComponentsTexts[1].Name := 'STransactionAlreadyActive';
  ComponentsTexts[2].Res := @SNoActiveTransaction; ComponentsTexts[2].Name := 'SNoActiveTransaction';
  ComponentsTexts[3].Res := @SMacroNotFound; ComponentsTexts[3].Name := 'SMacroNotFound';
  ComponentsTexts[4].Res := @SMapperActiveXmlAndStatementIdBothEmpty; ComponentsTexts[4].Name := 'SMapperActiveXmlAndStatementIdBothEmpty';
  ComponentsTexts[5].Res := @SMapperDuplicateStatement; ComponentsTexts[5].Name := 'SMapperDuplicateStatement';
  ComponentsTexts[6].Res := @SMapperStatementFault; ComponentsTexts[6].Name := 'SMapperStatementFault';
  ComponentsTexts[7].Res := @SMapperStatementIdNotInXml; ComponentsTexts[7].Name := 'SMapperStatementIdNotInXml';
  ComponentsTexts[8].Res := @SMacroValueNotSet; ComponentsTexts[8].Name := 'SMacroValueNotSet';
  ComponentsTexts[9].Res := @SParamNotFound; ComponentsTexts[9].Name := 'SParamNotFound';
  ComponentsTexts[10].Res := @SParamValueNotSet; ComponentsTexts[10].Name := 'SParamValueNotSet';
  ComponentsTexts[11].Res := @SSetParamListMapperModeOnly; ComponentsTexts[11].Name := 'SSetParamListMapperModeOnly';
  ComponentsTexts[12].Res := @SQueryBlobNotRead; ComponentsTexts[12].Name := 'SQueryBlobNotRead';
  ComponentsTexts[13].Res := @SQueryFetchAllFalseParamBindingNotSupported; ComponentsTexts[13].Name := 'SQueryFetchAllFalseParamBindingNotSupported';
  ComponentsTexts[14].Res := @SMapperStatementIsSelectUseOpen; ComponentsTexts[14].Name := 'SMapperStatementIsSelectUseOpen';
  ComponentsTexts[15].Res := @SExecSqlConnectionNotSpecified; ComponentsTexts[15].Name := 'SExecSqlConnectionNotSpecified';
  ComponentsTexts[16].Res := @SExecSqlNoResult; ComponentsTexts[16].Name := 'SExecSqlNoResult';
  ComponentsTexts[17].Res := @SExecSqlFailed; ComponentsTexts[17].Name := 'SExecSqlFailed';
  ComponentsTexts[18].Res := @SMapperStatementNotSelectUseExecSql; ComponentsTexts[18].Name := 'SMapperStatementNotSelectUseExecSql';
  ComponentsTexts[19].Res := @SQueryNoResultSet; ComponentsTexts[19].Name := 'SQueryNoResultSet';
  ComponentsTexts[20].Res := @SQueryExecuteFailed; ComponentsTexts[20].Name := 'SQueryExecuteFailed';
  ComponentsTexts[21].Res := @SQueryRefreshFailed; ComponentsTexts[21].Name := 'SQueryRefreshFailed';
  ComponentsTexts[22].Res := @SFetchMoreCursorInvalidatedByOtherExecution; ComponentsTexts[22].Name := 'SFetchMoreCursorInvalidatedByOtherExecution';
  ComponentsTexts[23].Res := @SFetchMoreConnectionNotSpecified; ComponentsTexts[23].Name := 'SFetchMoreConnectionNotSpecified';
  ComponentsTexts[24].Res := @SFetchMoreQueryFailed; ComponentsTexts[24].Name := 'SFetchMoreQueryFailed';
  ComponentsTexts[25].Res := @SCachedUpdatesToggleBlockedByPendingChanges; ComponentsTexts[25].Name := 'SCachedUpdatesToggleBlockedByPendingChanges';
  ComponentsTexts[26].Res := @SImmediateFlushConnectionNil; ComponentsTexts[26].Name := 'SImmediateFlushConnectionNil';
  ComponentsTexts[27].Res := @SApplyUpdatesKeyFieldsNotMatched; ComponentsTexts[27].Name := 'SApplyUpdatesKeyFieldsNotMatched';
  ComponentsTexts[28].Res := @SApplyUpdatesDeltaExecFailed; ComponentsTexts[28].Name := 'SApplyUpdatesDeltaExecFailed';
  ComponentsTexts[29].Res := @SApplyUpdatesDeltaResultNil; ComponentsTexts[29].Name := 'SApplyUpdatesDeltaResultNil';
  ComponentsTexts[30].Res := @SApplyUpdatesOptimisticConcurrencyConflict; ComponentsTexts[30].Name := 'SApplyUpdatesOptimisticConcurrencyConflict';
  ComponentsTexts[31].Res := @SApplyDeltaConnectionNotSpecified; ComponentsTexts[31].Name := 'SApplyDeltaConnectionNotSpecified';
  ComponentsTexts[32].Res := @SApplyDeltaTableNameNotSpecified; ComponentsTexts[32].Name := 'SApplyDeltaTableNameNotSpecified';
  ComponentsTexts[33].Res := @SApplyDeltaKeyFieldsNotSpecified; ComponentsTexts[33].Name := 'SApplyDeltaKeyFieldsNotSpecified';
  ComponentsTexts[34].Res := @SApplyDeltaConnectionNil; ComponentsTexts[34].Name := 'SApplyDeltaConnectionNil';
  ComponentsTexts[35].Res := @SApplyDeltaSourceNil; ComponentsTexts[35].Name := 'SApplyDeltaSourceNil';
  ComponentsTexts[36].Res := @SRefreshRecordConnectionNotSpecified; ComponentsTexts[36].Name := 'SRefreshRecordConnectionNotSpecified';
  ComponentsTexts[37].Res := @SRefreshRecordTableNameNotSpecified; ComponentsTexts[37].Name := 'SRefreshRecordTableNameNotSpecified';
  ComponentsTexts[38].Res := @SRefreshRecordKeyFieldsNotSpecified; ComponentsTexts[38].Name := 'SRefreshRecordKeyFieldsNotSpecified';
  ComponentsTexts[39].Res := @SRefreshRecordCursorNotOnValidRow; ComponentsTexts[39].Name := 'SRefreshRecordCursorNotOnValidRow';
  ComponentsTexts[40].Res := @SRefreshRecordConnectionNil; ComponentsTexts[40].Name := 'SRefreshRecordConnectionNil';
  ComponentsTexts[41].Res := @SRefreshRecordKeyFieldNotInSchema; ComponentsTexts[41].Name := 'SRefreshRecordKeyFieldNotInSchema';
  ComponentsTexts[42].Res := @SRefreshRecordRequeryFailed; ComponentsTexts[42].Name := 'SRefreshRecordRequeryFailed';
  ComponentsTexts[43].Res := @SRefreshRecordRequeryResultNil; ComponentsTexts[43].Name := 'SRefreshRecordRequeryResultNil';
  ComponentsTexts[44].Res := @SRefreshRecordRowNoLongerExists; ComponentsTexts[44].Name := 'SRefreshRecordRowNoLongerExists';
  ComponentsTexts[45].Res := @SDatabaseNothingToOpen; ComponentsTexts[45].Name := 'SDatabaseNothingToOpen';
  ComponentsTexts[46].Res := @STableNameEmpty; ComponentsTexts[46].Name := 'STableNameEmpty';
  ComponentsTexts[47].Res := @SMasterMoveOverUnsentChanges; ComponentsTexts[47].Name := 'SMasterMoveOverUnsentChanges';
  ComponentsTexts[48].Res := @SDigitsLostInSqlite; ComponentsTexts[48].Name := 'SDigitsLostInSqlite';
  ComponentsTexts[49].Res := @SValueBeyondField; ComponentsTexts[49].Name := 'SValueBeyondField';
  ComponentsTexts[50].Res := @SFractionInIntegerField; ComponentsTexts[50].Name := 'SFractionInIntegerField';
  ComponentsTexts[51].Res := @SDigitsLostInField; ComponentsTexts[51].Name := 'SDigitsLostInField';
  ComponentsTexts[52].Res := @SNumberTooLongForField; ComponentsTexts[52].Name := 'SNumberTooLongForField';
  ComponentsTexts[53].Res := @SRowBatchOdbcInTransaction; ComponentsTexts[53].Name := 'SRowBatchOdbcInTransaction';
  ComponentsTexts[54].Res := @SRowBatchTransactionHeld; ComponentsTexts[54].Name := 'SRowBatchTransactionHeld';
  ComponentsTexts[55].Res := @SRowBatchConnectionClosed; ComponentsTexts[55].Name := 'SRowBatchConnectionClosed';
  ComponentsTexts[56].Res := @SRowBatchReloadFailed; ComponentsTexts[56].Name := 'SRowBatchReloadFailed';
  ComponentsTexts[57].Res := @SParamCountDiffers; ComponentsTexts[57].Name := 'SParamCountDiffers';
  ComponentsTexts[58].Res := @SDriverUnknown; ComponentsTexts[58].Name := 'SDriverUnknown';
  RegisterLangStrings('Data.Sql.Components', ComponentsTexts);
  RegisterObjectPropertyCheck(TMapper, CheckMapperValues);

finalization
  UnregisterLangStrings(ComponentsTexts);

end.
