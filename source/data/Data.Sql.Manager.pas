/// <summary>
///   Database manager. A global singleton that manages DB connections, schema and active state.
///   Each DB unit registers itself with RegisterFactory in initialization.
/// </summary>
unit Data.Sql.Manager;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.Connection.Pool;
{$ENDREGION}

type
  TDatabaseChangedEvent = reference to procedure(AProvider: IDatabaseProvider);

  /// <summary>
  ///   Database manager. Accessed globally through TDatabaseManager.Instance.
  /// </summary>
  TDatabaseManager = class
  strict private
    class var FInstance: TDatabaseManager;

    class constructor Create;
    class destructor Destroy;
  private
    FActiveProvider: IDatabaseProvider;
    FConnecting: TDictionary<string, Boolean>;   // marker preventing duplicate creation from concurrent Connect of the same path (guards CreateProvider outside the
    // lock)
    FFactories: TDictionary<string, IDatabaseProviderFactory>;
    FLock: TCriticalSection;
    FPools: TObjectDictionary<string, TConnectionPool>;
    FPoolRefs: TDictionary<string, Integer>;   // number of shared owners per pool (DestroyPool actually only when the last reference is released)
    FProviders: TList<IDatabaseProvider>;

    FOnActiveChanged: TDatabaseChangedEvent;
    FOnProviderAdded: TDatabaseChangedEvent;
    FOnProviderRemoved: TDatabaseChangedEvent;

    function  GetActiveProvider: IDatabaseProvider;
    function  PoolKey(const AURI, ADialect: string): string;
    procedure SetActiveProvider(const AValue: IDatabaseProvider);
  public
    /// <summary>Creates a new manager and initializes the provider list, factories and connection pool
/// registry.</summary>
    constructor CreateInstance;
    destructor Destroy; override;

    /// <summary>Returns the global database manager created at class initialization.</summary>
    class function Instance: TDatabaseManager; static;

    /// <summary>
    ///   Registers a DB Provider factory under a dialect name.
    ///   Called from the initialization of each DB unit.
    /// </summary>
    /// <param name="ADialect">
    ///   Dialect name (sqlite, mysql, postgresql, mssql etc.)
    /// </param>
    /// <param name="AFactory">
    ///   Factory instance
    /// </param>
    procedure RegisterFactory(const ADialect: string; AFactory: IDatabaseProviderFactory);

    /// <summary>
    ///   Removes a factory registration. Called from the finalization of each DB unit.
    /// </summary>
    /// <remarks>
    ///   Warning: without removing it, after that DB package is unloaded first (unloading the package in the IDE or
    ///   closing the IDE), releasing the manager frees interfaces of code that is already gone and causes an AV.
    /// </remarks>
    procedure UnregisterFactory(const ADialect: string);

    /// <summary>
    ///   Finds a registered factory by dialect name.
    /// </summary>
    function GetFactory(const ADialect: string): IDatabaseProviderFactory;

    /// <summary>
    ///   Returns the list of registered dialects.
    /// </summary>
    function RegisteredDialects: TArray<string>;

    /// <summary>
    ///   Connects a DB file and registers the Provider.
    /// </summary>
    /// <param name="ADialect">
    ///   Dialect name (default 'sqlite')
    /// </param>
    function  Connect(const AFilePath: string; const APassword: string = ''; const ADialect: string = TDialects.SQLite): IDatabaseProvider;
    /// <summary>Removes the given Provider from the list and closes the connection. If it was the active Provider,
/// the active state is released too.</summary>
    /// <remarks>Warning: even for an unregistered Provider, the connection is closed and the OnProviderRemoved
    /// handler is called if set.</remarks>
    procedure Disconnect(AProvider: IDatabaseProvider);
    /// <summary>Finds and returns a registered Provider ignoring the case of the file path. nil if there is no
/// match.</summary>
    function  FindProvider(const AFilePath: string): IDatabaseProvider;

    /// <summary>
    ///   Borrows one from the per-DSN connection pool. Returned automatically when the lease variable goes out of
    ///   scope or is assigned nil. If there is no pool, it is created with the default configuration.
    /// </summary>
    /// <param name="AURI">
    ///   Connection URI (including scheme/path). Also used as the pool identifier.
    /// </param>
    /// <param name="ADialect">
    ///   Dialect (default sqlite).
    /// </param>
    /// <param name="APassword">
    ///   Password to use at the first connection.
    /// </param>
    function AcquireLease(const AURI: string; const ADialect: string = TDialects.SQLite; const APassword: string = ''): IDbLease; overload;
    /// <summary>
    ///   Borrows with an explicit pool configuration. If the pool already exists, its configuration is used.
    /// </summary>
    function AcquireLease(const AURI, ADialect, APassword: string; const AConfig: TConnectionPoolConfig): IDbLease; overload;
    /// <summary>
    ///   Explicitly creates and configures a pool. If a pool with the same URI/Dialect already exists, it is
    ///   returned as is (to change parameters, call ConfigurePool and then use ReplacePool).
    /// </summary>
    function GetOrCreatePool(const AURI, ADialect: string; const APassword: string; const AConfig: TConnectionPoolConfig): TConnectionPool;
    /// <summary>
    ///   Registers a shared reference to a pool and returns the pool instance (created if absent).
    ///   If already referenced, only the reference count is increased and the existing pool is returned.
    ///   Used by long-term owners such as the TDBPool component — the pool is actually destroyed only on the last
    ///   <see cref="ReleasePoolRef"/> call. Pools obtained with AcquireLease/GetOrCreatePool are not counted in
    ///   the reference count (asymmetric), so only callers that need explicit ownership should use the
    ///   AcquirePoolRef/ReleasePoolRef pair.
    /// </summary>
    function AcquirePoolRef(const AURI, ADialect: string; const APassword: string; const AConfig: TConnectionPoolConfig): TConnectionPool;
    /// <summary>
    ///   Returns a reference obtained with AcquirePoolRef. When the reference count reaches 0, the pool is actually
    ///   closed and removed, the same as DestroyPool. A call for a key with no reference is defensively ignored
    ///   (called without a matching AcquirePoolRef).
    /// </summary>
    procedure ReleasePoolRef(const AURI, ADialect: string);
    /// <summary>
    ///   Closes and removes a registered pool. Even if leases are alive, they are discarded immediately on return.
    ///   Destroys by force regardless of the reference count (FPoolRefs) and also clears the reference count of
    ///   that key.
    /// </summary>
    procedure DestroyPool(const AURI, ADialect: string);
    /// <summary>
    ///   Gets the statistics of a pool (zero record if it does not exist).
    /// </summary>
    function PoolStats(const AURI, ADialect: string): TConnectionPoolStats;

    /// <summary>Reads or sets the currently active Provider. The OnActiveChanged event is raised when the value
/// changes.</summary>
    /// <remarks>Warning: a Provider not registered in the list can also be set as active.</remarks>
    property ActiveProvider: IDatabaseProvider read GetActiveProvider write SetActiveProvider;
    /// <summary>Returns the number of currently registered Providers.</summary>
    function ProviderCount: Integer;
    /// <summary>Returns the Provider at the 0-based index of the registration list. nil if out of range.</summary>
    function ProviderAt(AIndex: Integer): IDatabaseProvider;
    /// <summary>Returns the Connection of the active Provider. nil if there is no active Provider.</summary>
    function ActiveConnection: IDatabaseConnection;
    /// <summary>Returns the SQL dialect of the active Provider. nil if there is no active Provider.</summary>
    function ActiveDialect: ISQLDialect;

    /// <summary>
    ///   Raised when the active Provider changes (through SetActiveProvider/Disconnect).
    ///   When the active one is released by Disconnect, it is called with a nil argument.
    /// </summary>
    /// <remarks>
    ///   The event may run synchronously on whatever thread called Connect/Disconnect/set ActiveProvider (possibly
    ///   a worker thread). When updating VCL/FMX UI in the handler, always delegate to the main thread with
    ///   TThread.Queue/Synchronize.
    /// </remarks>
    property OnActiveChanged: TDatabaseChangedEvent read FOnActiveChanged write FOnActiveChanged;
    /// <summary>
    ///   Raised when a new Provider is registered (through Connect).
    /// </summary>
    /// <remarks>
    ///   It may run synchronously on any thread (possibly a worker thread).
    ///   When updating UI in the handler, use TThread.Queue/Synchronize.
    /// </remarks>
    property OnProviderAdded: TDatabaseChangedEvent read FOnProviderAdded write FOnProviderAdded;
    /// <summary>
    ///   Raised when a Provider is removed (through Disconnect).
    /// </summary>
    /// <remarks>
    ///   It may run synchronously on any thread (possibly a worker thread).
    ///   When updating UI in the handler, use TThread.Queue/Synchronize.
    /// </remarks>
    property OnProviderRemoved: TDatabaseChangedEvent read FOnProviderRemoved write FOnProviderRemoved;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  Data.Sql.Redact;
{$ENDREGION}

{ TDatabaseManager }

{$REGION 'TDatabaseManager'}
class constructor TDatabaseManager.Create;
begin
  FInstance := TDatabaseManager.CreateInstance;
end;

class destructor TDatabaseManager.Destroy;
begin
  FreeAndNil(FInstance);
end;

class function TDatabaseManager.Instance: TDatabaseManager;
begin
  Result := FInstance;
end;

constructor TDatabaseManager.CreateInstance;
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FProviders := TList<IDatabaseProvider>.Create;
  FFactories := TDictionary<string, IDatabaseProviderFactory>.Create;
  FPools := TObjectDictionary<string, TConnectionPool>.Create([doOwnsValues]);
  FPoolRefs := TDictionary<string, Integer>.Create;
  // FindProvider 가 SameText(대소문자 무시)로 비교하므로, 동시 Connect 중복 방지
  // 마커도 동일하게 대소문자 무시 비교자를 사용해야 케이스만 다른 동일 경로를 놓치지 않는다.
  FConnecting := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
end;

destructor TDatabaseManager.Destroy;
begin
  FActiveProvider := nil;
  FProviders.Free;
  FFactories.Free;
  FPools.Free;   // 풀 destructor 가 idle 폐기
  FPoolRefs.Free;
  FConnecting.Free;
  FLock.Free;

  inherited;
end;

function TDatabaseManager.PoolKey(const AURI, ADialect: string): string;
begin
  Result := ADialect.ToLower + '|' + AURI;
end;

procedure TDatabaseManager.RegisterFactory(const ADialect: string; AFactory: IDatabaseProviderFactory);
begin
  FLock.Enter;
  try
    FFactories.AddOrSetValue(ADialect.ToLower, AFactory);
  finally
    FLock.Leave;
  end;
end;

procedure TDatabaseManager.UnregisterFactory(const ADialect: string);
begin
  FLock.Enter;
  try
    FFactories.Remove(ADialect.ToLower);
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.GetFactory(const ADialect: string): IDatabaseProviderFactory;
begin
  FLock.Enter;
  try
    if not FFactories.TryGetValue(ADialect.ToLower, Result) then
      Result := nil;
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.RegisteredDialects: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FFactories.Keys.ToArray;
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.Connect(const AFilePath: string; const APassword: string; const ADialect: string): IDatabaseProvider;
var
  LFactory: IDatabaseProviderFactory;
begin
  // 이벤트 핸들러 참조는 setter 와의 경합을 피하려 락 안에서 복사한다.
  var LAddedHandler: TDatabaseChangedEvent := nil;
  var LIsNew: Boolean;

  // CreateProvider(실제 연결 IO)는 락 밖에서 수행한다(Disconnect 의 Close 패턴과 동일).
  // 단, 동일 AFilePath 에 대한 동시 Connect 가 중복 provider 를 만들지 않도록
  // FConnecting 에 예약 마커를 남기고, 이미 다른 스레드가 생성 중이면 짧게 폴링 대기한다.
  var LIsCreator := False;
  while not LIsCreator do
  begin
    FLock.Enter;
    try
      { 재진입 가능 — FindProvider/GetFactory 가 동일 스레드에서 다시 Enter 해도 안전 }
      Result := FindProvider(AFilePath);
      if Result <> nil then
      begin
        Exit;
      end;

      if not FConnecting.ContainsKey(AFilePath) then
      begin
        LFactory := GetFactory(ADialect);
        if LFactory = nil then
        begin
          raise Exception.CreateFmt('No provider factory registered for dialect: %s', [ADialect]);
        end;

        FConnecting.Add(AFilePath, True);
        LIsCreator := True;
      end;
    finally
      FLock.Leave;
    end;

    if not LIsCreator then
    begin
      Sleep(5);   // 다른 스레드의 CreateProvider 완료 대기 — 락 없이 대기하므로 데드락 없음
    end;
  end;

  try
    try
      Result := LFactory.CreateProvider(AFilePath, APassword);
    except
      on E: Exception do
      begin
        // 주의: 접속 실패 글은 화면·로그로 간다 — 드라이버가 주소나 비밀번호를 글에 넣었어도 여기서 가린다.
        E.Message := RedactConnectionError(E.Message, AFilePath, APassword);
        raise;
      end;
    end;
  except
    // 실패 경로 — 예약 마커만 제거(FProviders.Add 없음). 대기 중이던 다른 스레드가
    // 이 provider 를 재사용할 수 없으므로 각자 다시 CreateProvider 를 시도하게 된다.
    FLock.Enter;
    try
      FConnecting.Remove(AFilePath);
    finally
      FLock.Leave;
    end;

    raise;
  end;

  // 성공 경로 — FProviders.Add 와 FConnecting.Remove 를 같은 FLock 구간에서 원자적으로
  // 수행해야 한다. 두 구간으로 나누면 그 사이 창에서 대기 중이던 다른 스레드가
  // FindProvider=nil·FConnecting 미포함을 보고 중복 provider 를 생성할 수 있다.
  FLock.Enter;
  try
    FProviders.Add(Result);
    FConnecting.Remove(AFilePath);
    LIsNew := True;
    LAddedHandler := FOnProviderAdded;
  finally
    FLock.Leave;
  end;

  if LIsNew and Assigned(LAddedHandler) then
  begin
    LAddedHandler(Result);
  end;
end;

procedure TDatabaseManager.Disconnect(AProvider: IDatabaseProvider);
begin
  if not Assigned(AProvider) then
  begin
    Exit;
  end;

  // 락 안에서는 자료구조 변경(활성 해제·목록 제거)만 수행하고,
  // 블로킹 가능성이 있는 AProvider.Close 와 이벤트 디스패치는 락 밖에서 처리한다.
  var LActiveChanged := False;
  var LActiveHandler: TDatabaseChangedEvent := nil;
  var LRemovedHandler: TDatabaseChangedEvent := nil;
  FLock.Enter;
  try
    if FActiveProvider = AProvider then
    begin
      FActiveProvider := nil;
      LActiveChanged := True;
      LActiveHandler := FOnActiveChanged;
    end;

    FProviders.Remove(AProvider);
    LRemovedHandler := FOnProviderRemoved;
  finally
    FLock.Leave;
  end;

  AProvider.Close;

  if LActiveChanged and Assigned(LActiveHandler) then
  begin
    LActiveHandler(nil);
  end;

  if Assigned(LRemovedHandler) then
  begin
    LRemovedHandler(AProvider);
  end;
end;

function TDatabaseManager.FindProvider(const AFilePath: string): IDatabaseProvider;
begin
  FLock.Enter;
  try
    for var I := 0 to FProviders.Count - 1 do
    begin
      if SameText(FProviders[I].FilePath, AFilePath) then
        Exit(FProviders[I]);
    end;
    Result := nil;
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.ProviderCount: Integer;
begin
  FLock.Enter;
  try
    Result := FProviders.Count;
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.ProviderAt(AIndex: Integer): IDatabaseProvider;
begin
  FLock.Enter;
  try
    if (AIndex < 0) or (AIndex >= FProviders.Count) then
      Exit(nil);
    Result := FProviders[AIndex];
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.ActiveConnection: IDatabaseConnection;
begin
  // 활성 provider 참조는 락 안에서 지역 변수로 복사하고,
  // 블로킹 가능성이 있는 .Connection 호출은 락 밖에서 수행한다.
  var LProvider := GetActiveProvider;
  if Assigned(LProvider) then
  begin
    Result := LProvider.Connection;
  end
  else
  begin
    Result := nil;
  end;
end;

function TDatabaseManager.ActiveDialect: ISQLDialect;
begin
  var LProvider := GetActiveProvider;
  if Assigned(LProvider) then
  begin
    Result := LProvider.Dialect;
  end
  else
  begin
    Result := nil;
  end;
end;

function TDatabaseManager.GetActiveProvider: IDatabaseProvider;
begin
  FLock.Enter;
  try
    Result := FActiveProvider;
  finally
    FLock.Leave;
  end;
end;

procedure TDatabaseManager.SetActiveProvider(const AValue: IDatabaseProvider);
begin
  // 변경 여부를 락 안에서 판정하고, 알림은 락 밖에서 디스패치한다.
  var LChanged := False;
  var LHandler: TDatabaseChangedEvent := nil;
  FLock.Enter;
  try
    if FActiveProvider <> AValue then
    begin
      FActiveProvider := AValue;
      LChanged := True;
      LHandler := FOnActiveChanged;
    end;
  finally
    FLock.Leave;
  end;

  if LChanged and Assigned(LHandler) then
  begin
    LHandler(AValue);
  end;
end;

function TDatabaseManager.GetOrCreatePool(const AURI, ADialect: string; const APassword: string; const AConfig: TConnectionPoolConfig): TConnectionPool;
var
  LKey: string;
  LFactory: IDatabaseProviderFactory;
begin
  LKey := PoolKey(AURI, ADialect);
  FLock.Enter;
  try
    var LStale: TConnectionPool := nil;
    if FPools.TryGetValue(LKey, Result) then
    begin
      if Result.HasPassword(APassword) then
      begin
        Exit;
      end;

      { 주의: 키(방언, 주소)에는 비밀번호가 없다 — 다른 비밀번호로 여는 쪽에 이 풀의 연결을 주면, 틀린 비밀번호로도
        이미 인증된 연결을 받는다(DB 계정으로 로그인을 확인하는 앱에서는 인증을 건너뛴다). 쓰는 연결이 없으면 새
        비밀번호의 풀로 바꾸고(비밀번호를 바꾼 뒤 다시 여는 경우), 있으면 거절한다. }
      if Result.Stats.InUse > 0 then
      begin
        raise Exception.Create('A connection pool for this address is in use with another password');
      end;

      LStale := FPools.ExtractPair(LKey).Value;
    end;

    try
      LFactory := GetFactory(ADialect);
      if LFactory = nil then
        raise Exception.CreateFmt('No provider factory registered for dialect: %s', [ADialect]);

      Result := TConnectionPool.Create(AURI, ADialect, APassword, LFactory, AConfig);
      FPools.Add(LKey, Result);
    finally
      LStale.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

function TDatabaseManager.AcquireLease(const AURI, ADialect, APassword: string): IDbLease;
var
  LPool: TConnectionPool;
begin
  LPool := GetOrCreatePool(AURI, ADialect, APassword, TConnectionPoolConfig.Default);
  Result := LPool.Acquire;
end;

function TDatabaseManager.AcquireLease(const AURI, ADialect, APassword: string; const AConfig: TConnectionPoolConfig): IDbLease;
var
  LPool: TConnectionPool;
begin
  LPool := GetOrCreatePool(AURI, ADialect, APassword, AConfig);
  Result := LPool.Acquire;
end;

function TDatabaseManager.AcquirePoolRef(const AURI, ADialect: string; const APassword: string; const AConfig: TConnectionPoolConfig): TConnectionPool;
var
  LKey: string;
  LRef: Integer;
begin
  LKey := PoolKey(AURI, ADialect);
  FLock.Enter;
  try
    // GetOrCreatePool 도 FLock 을 재진입(recursive) 하므로 동일 스레드에서 안전.
    Result := GetOrCreatePool(AURI, ADialect, APassword, AConfig);
    if FPoolRefs.TryGetValue(LKey, LRef) then
    begin
      FPoolRefs[LKey] := LRef + 1;
    end
    else
    begin
      FPoolRefs.Add(LKey, 1);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TDatabaseManager.ReleasePoolRef(const AURI, ADialect: string);
var
  LKey: string;
  LRef: Integer;
begin
  var LShouldDestroy := False;
  LKey := PoolKey(AURI, ADialect);
  FLock.Enter;
  try
    if not FPoolRefs.TryGetValue(LKey, LRef) then
    begin
      // 대응하는 AcquirePoolRef 없이 호출됨 — 방어적으로 무시.
      Exit;
    end;

    if LRef <= 1 then
    begin
      FPoolRefs.Remove(LKey);
      { 주의: 참조 없이 이 풀에서 연결을 빌려 쓰는 쪽도 있다(풀링을 켠 TDatabase 는 AcquireLease 만 한다). 빌려 간
        연결이 남아 있으면 풀은 매니저가 끝날 때까지 둔다 — 여기서 부수면 그쪽이 해제된 풀을 쥔다. }
      var LPool: TConnectionPool;
      LShouldDestroy := not FPools.TryGetValue(LKey, LPool) or (LPool.Stats.InUse = 0);
    end
    else
    begin
      FPoolRefs[LKey] := LRef - 1;
    end;
  finally
    FLock.Leave;
  end;

  if LShouldDestroy then
  begin
    DestroyPool(AURI, ADialect);
  end;
end;

procedure TDatabaseManager.DestroyPool(const AURI, ADialect: string);
var
  LKey: string;
  LPool: TConnectionPool;
begin
  LKey := PoolKey(AURI, ADialect);
  LPool := nil;

  // 풀 소유권만 회수(Extract → doOwnsValues 하에서도 Free 하지 않음)하고,
  // 블로킹 가능한 destructor(outstanding lease 회수 대기)는 락 밖에서 수행한다.
  FLock.Enter;
  try
    if FPools.ContainsKey(LKey) then
    begin
      LPool := FPools.ExtractPair(LKey).Value;
    end;

    FPoolRefs.Remove(LKey);   // 강제 파괴 — 참조 카운트도 함께 정리
  finally
    FLock.Leave;
  end;

  LPool.Free;   // 풀 destructor 가 idle 폐기 + outstanding lease 대기(락 밖)
end;

function TDatabaseManager.PoolStats(const AURI, ADialect: string): TConnectionPoolStats;
var
  LKey: string;
  LPool: TConnectionPool;
begin
  LKey := PoolKey(AURI, ADialect);
  FLock.Enter;
  try
    if FPools.TryGetValue(LKey, LPool) then
      Result := LPool.Stats
    else
      Result := Default(TConnectionPoolStats);
  finally
    FLock.Leave;
  end;
end;

{$ENDREGION}

end.
