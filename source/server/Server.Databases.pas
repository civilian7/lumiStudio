unit Server.Databases;

{ The configuration's databases, a pool of connections each. A request borrows a TDatabase on a pooled connection at its
  first use (TServiceCall.Database) and gives it back when it ends. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Data.Sql.Components,
  Server.Config,
  Server.Contract;
{$ENDREGION}

type
  { every connection of the pool is in use and none came back in time }
  EDatabaseBusy = class(Exception);

  TDatabasePools = class(TDatabaseSource)
  strict private
    FDatabases: TDictionary<string, TDatabaseConfig>;
    { the pools made here, to be taken down: address and dialect }
    FOpened: TList<TPair<string, string>>;
    procedure Open(const ADatabase: TDatabaseConfig; ACommandSeconds: Integer);
  public
    { makes the pools; a connection is made at the first use }
    constructor Create(AConfig: TServerConfig);
    { waits for what is borrowed, then closes the connections }
    destructor Destroy; override;
    function Borrow(const AName: string): TDatabase; override;
    { opens a connection and asks: ok, milliseconds, version, or the error; into AEntry. False: it does not answer }
    function Look(const AName: string; AEntry: TJsonObject): Boolean;
    { the names of the configuration, in order, with their kinds and how full their pools are }
    procedure DescribePools(AEntries: TJsonArray);
    function Names: TArray<string>;
    { '' when every database answers; else the names of those that do not }
    function FindUnreachable: string;
  end;

implementation

{$REGION 'uses'}
uses
  System.Diagnostics,
  System.Generics.Defaults,
  System.IOUtils,
  System.Log,
  { each registers its driver }
  Data.Sql.MySQL.Provider,
  Data.Sql.Odbc.Provider,
  Data.Sql.Oracle.Provider,
  Data.Sql.PostgreSQL.Provider,
  Data.Sql.SQLite.Provider,
  Data.Sql.SQLServer.Provider,
  Data.Sql.Connection.Pool,
  Data.Sql.Manager,
  Data.Sql.Provider,
  Server.Secrets;
{$ENDREGION}

const
  MemoryUri = ':memory:';

{ The address the driver takes: sqlite::memory: is what people write, and a file is beside the configuration, wherever
  the server was started from. }
function DriverUri(const AUri, AFolder: string): string;
begin
  if TDialects.FromURI(AUri) <> TDialects.SQLite then
    Exit(AUri);
  if SameText(AUri, 'sqlite::memory:') or SameText(AUri, 'sqlite://:memory:') or (AUri = MemoryUri) then
    Exit(MemoryUri);

  Result := TDialects.ExtractPath(AUri);
  if TPath.IsRelativePath(Result) then
    Result := TPath.Combine(AFolder, Result);
end;

{ what tells the database to give up a command by itself; there is no way to stop one from here }
function CommandLimitSql(const ADialect: string; ASeconds: Integer): TArray<string>;
begin
  Result := nil;
  if ADialect = TDialects.PostgreSQL then
    Result := [Format('set statement_timeout = %d', [ASeconds * 1000])]
  else if ADialect = TDialects.MSSQL then
    Result := [Format('set lock_timeout %d', [ASeconds * 1000])];
end;

constructor TDatabasePools.Create(AConfig: TServerConfig);
begin
  inherited Create;
  FDatabases := TDictionary<string, TDatabaseConfig>.Create;
  FOpened := TList<TPair<string, string>>.Create;
  for var Pair in AConfig.Databases do
  begin
    var Database := Pair.Value;
    Database.uri := DriverUri(Database.uri, AConfig.Folder);
    { each connection to :memory: is a database of its own: the pool keeps to one }
    if Database.uri = MemoryUri then
      Database.maxPool := 1;
    FDatabases.Add(Pair.Key, Database);
    Open(Database, AConfig.Limits.commandSeconds);
  end;
end;

destructor TDatabasePools.Destroy;
begin
  for var Pool in FOpened do
    TDatabaseManager.Instance.DestroyPool(Pool.Key, Pool.Value);
  FOpened.Free;
  FDatabases.Free;
  inherited Destroy;
end;

procedure TDatabasePools.Open(const ADatabase: TDatabaseConfig; ACommandSeconds: Integer);
begin
  var Dialect := TDialects.FromURI(ADatabase.uri);
  var PoolConfig := TConnectionPoolConfig.Default;
  PoolConfig.MaxTotal := ADatabase.maxPool;
  PoolConfig.MinIdle := if ADatabase.uri = MemoryUri then 1 else 0;
  PoolConfig.AcquireTimeoutMs := ADatabase.waitSeconds * 1000;
  { a connection the database closed meanwhile (its restart, a firewall) is not given to a request }
  PoolConfig.ValidateOnAcquire := ADatabase.uri <> MemoryUri;
  PoolConfig.InitSQL := CommandLimitSql(Dialect, ACommandSeconds) + ADatabase.initSql;

  { the same database under two names shares a pool }
  for var Pool in FOpened do
    if (Pool.Key = ADatabase.uri) and (Pool.Value = Dialect) then
      Exit;
  TDatabaseManager.Instance.GetOrCreatePool(ADatabase.uri, Dialect, ADatabase.password, PoolConfig);
  FOpened.Add(TPair<string, string>.Create(ADatabase.uri, Dialect));
end;

function TDatabasePools.Borrow(const AName: string): TDatabase;
begin
  var Database: TDatabaseConfig;
  if not FDatabases.TryGetValue(LowerCase(AName), Database) then
    raise EServiceSetup.CreateFmt('the configuration has no database "%s"', [AName]);

  { by address, not by a TDbPool all requests would share: a component keeps a list of those that use it, and that
    list has no lock }
  Result := TDatabase.Create(nil);
  try
    Result.URI := Database.uri;
    Result.Password := Database.password;
    Result.Pooling.Enabled := True;
    Result.Connected := True;
  except
    on E: EConnectionPoolError do
    begin
      Result.Free;
      raise EDatabaseBusy.CreateFmt('no free connection to %s: %s', [AName, E.Message]);
    end;
    else
    begin
      Result.Free;
      raise;
    end;
  end;
end;

function TDatabasePools.Names: TArray<string>;
begin
  Result := FDatabases.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

{ '' for a database that has no such question }
function VersionSql(const ADialect: string): string;
begin
  Result := '';
  if ADialect = TDialects.SQLite then
    Result := 'select sqlite_version()'
  else if ADialect = TDialects.PostgreSQL then
    Result := 'show server_version'
  else if ADialect = TDialects.MySQL then
    Result := 'select version()'
  else if ADialect = TDialects.MSSQL then
    Result := 'select cast(serverproperty(''ProductVersion'') as varchar(50))'
  else if ADialect = TDialects.Oracle then
    Result := 'select version from product_component_version where rownum = 1';
end;

function TDatabasePools.Look(const AName: string; AEntry: TJsonObject): Boolean;
begin
  var Database := FDatabases[AName];
  var Dialect := TDialects.FromURI(Database.uri);
  AEntry.S['name'] := AName;
  AEntry.S['kind'] := Dialect;
  { to open it would make it }
  if (Dialect = TDialects.SQLite) and (Database.uri <> MemoryUri) and not FileExists(Database.uri) then
  begin
    AEntry.B['ok'] := True;
    AEntry.S['note'] := 'the file is not there: the server makes an empty one';
    Exit(True);
  end;

  var Watch := TStopwatch.StartNew;
  try
    var Borrowed := autofree Borrow(AName);
    AEntry.L['milliseconds'] := Watch.ElapsedMilliseconds;
    try
      if VersionSql(Dialect) <> '' then
      begin
        var Query := autofree TQuery.Create(nil);
        Query.Database := Borrowed;
        Query.SQL.Text := VersionSql(Dialect);
        Query.Open;
        AEntry.S['version'] := Query.Fields[0].AsString;
      end;
    except
      { not everybody may ask for it; the database answers }
      on E: Exception do
        AEntry.S['note'] := HideSecrets('its version: ' + E.Message);
    end;
    Result := True;
  except
    on E: Exception do
    begin
      AEntry.S['error'] := HideSecrets(E.Message);
      Result := False;
    end;
  end;
  AEntry.B['ok'] := Result;
end;

procedure TDatabasePools.DescribePools(AEntries: TJsonArray);
begin
  for var Name in Names do
  begin
    var Database := FDatabases[Name];
    var Dialect := TDialects.FromURI(Database.uri);
    var Stats := TDatabaseManager.Instance.PoolStats(Database.uri, Dialect);
    var Entry := AEntries.AddObject;
    Entry.S['name'] := Name;
    Entry.S['kind'] := Dialect;
    Entry.I['inUse'] := Stats.InUse;
    Entry.I['idle'] := Stats.Idle;
    Entry.I['waiting'] := Stats.Waiting;
    Entry.I['maxPool'] := Database.maxPool;
  end;
end;

function TDatabasePools.FindUnreachable: string;
begin
  Result := '';
  for var Name in FDatabases.Keys do
    try
      Borrow(Name).Free;
    except
      on E: Exception do
      begin
        { busy is reachable: the server would leave its place in front of the proxy just when it is needed }
        if E is EDatabaseBusy then
          Continue;
        TLog.Instance.Warn(HideSecrets(Format('the database %s does not answer: %s', [Name, E.Message])), 'server');
        Result := Result + (if Result = '' then '' else ', ') + Name;
      end;
    end;
end;

end.
