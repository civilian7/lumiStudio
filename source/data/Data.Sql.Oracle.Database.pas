/// <summary>
///   High-level Oracle wrapper. Wraps DLL calls in Delphi types.
/// </summary>
unit Data.Sql.Oracle.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.Json,
  System.Utils,
  Data.Sql.SchemaCache,
  Data.Sql.Oracle.Api,
  Data.Sql.Oracle.Types;
{$ENDREGION}

type
  /// <summary>
  ///   High-level Oracle database wrapper
  /// </summary>
  TOracleDatabase = class
  private
    { Schema metadata cache — removes duplicate DLL calls + JSON parsing.
      Invalidated wholly by InvalidateSchemaCache on DDL execution/Close.
      The generation counter/lock/dictionary scaffolding has been extracted into TSchemaCache. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HOracleDB;
    { Maximum time to wait for the answer of one command (ms, 0 = no limit). Kept across reopening. }
    FCommandTimeoutMs: Integer;
    { Serializes the race between Interrupt (another thread) and Close over the lifetime of FHandle.
      Protects so that Close cannot free the handle during the cross-thread-safe LumiOracle_Cancel call. }
    FHandleLock: TObject;
    FMetaHandle: HOracleDB;
    FServerMajor: Integer;

    procedure ApplyCommandTimeout;
    function GetConnected: Boolean;
    function GetMetaHandle: HOracleDB;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Invalidates the whole schema metadata cache (all tables).
    ///   Called after DDL execution / at connection end / on explicit refresh.
    /// </summary>
    procedure InvalidateSchemaCache;
    /// <summary>
    ///   Invalidates only the schema metadata cache of a particular table.
    ///   The table list cache is invalidated too (a table may have been added or deleted).
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   Connects to an Oracle server with a URI.
    /// </summary>
    /// <param name="AURI">
    ///   URI of the form oracle://user:password@host:port/service_name?sysdba=1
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
    ///   Executes a PL/SQL block (BEGIN...END;)
    /// </summary>
    /// <param name="ASQL">
    ///   PL/SQL block
    /// </param>
    procedure ExecuteBlock(const ASQL: string);

    /// <summary>
    ///   Reads the DBMS_OUTPUT buffer.
    /// </summary>
    function ReadDbmsOutput: string;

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
    ///   Queries the sequence list
    /// </summary>
    function GetSequences: TArray<string>;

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
    ///   Interrupts the running query (thread-safe).
    /// </summary>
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
    /// <summary>Sets the name of the person using the session (<c>V$SESSION.CLIENT_IDENTIFIER</c>, up to 64 bytes).
/// Empty text erases it.</summary>
    procedure SetClientName(const AName: string);
    /// <summary>
    ///   Whether the connection was discarded for no answer. If True, it cannot be used except to close it (later
    ///   calls fail at once without going to the server).
    /// </summary>
    function Broken: Boolean;
    /// <summary>
    ///   Time limit (ms) set with <see cref="SetCommandTimeout"/>. 0 is no limit.
    /// </summary>
    property CommandTimeoutMs: Integer read FCommandTimeoutMs;

    /// <summary>Returns True if the primary Oracle connection handle is allocated.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>Returns the Oracle connection URI for display with the password removed or masked.</summary>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>Returns the primary Oracle connection handle used for SQL execution. nil before the connection is
/// opened and after it is closed.</summary>
    property Handle: HOracleDB read FHandle;
    /// <summary>Major version of the connected server (11, 12, 19, 23…). 0 before connecting or if the banner could
/// not be read.</summary>
    /// <remarks>Used by the dialect and metadata SQL to choose whether to use 12c-or-later syntax (FETCH FIRST,
    /// ORACLE_MAINTAINED etc.).</remarks>
    property ServerMajor: Integer read FServerMajor;
    /// <summary>Returns the connection handle for metadata queries. If there is no separate connection, returns the
/// primary connection handle.</summary>
    property MetaHandle: HOracleDB read GetMetaHandle;
    /// <summary>Old name — use <see cref="MetaHandle"/> (kept for the time being).</summary>
    /// <remarks>
    ///   Warning: the second connection is for metadata queries only but was named worker, so it read as if
    ///   it and the primary, which actually does the work, had swapped roles. The old name is kept for the time
    ///   being so outside code does not break.
    /// </remarks>
    property WorkerHandle: HOracleDB read GetMetaHandle;
  end;

implementation

{$REGION 'uses'}
uses
  System.RegularExpressions,
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion,
  Data.Sql.Redact;
{$ENDREGION}

{$REGION 'TOracleDatabase'}

constructor TOracleDatabase.Create;
begin
  inherited;

  FHandle := nil;
  FMetaHandle := nil;
  FHandleLock := TObject.Create;
  FCache := TSchemaCache.Create(skcExact);
end;

// 배너의 주 버전 — 「Release 11.2.0.2.0」(11g·12c 는 Version 이 없다) · 「Version 19.3.0.0.0」.
//   주의: 첫 숫자만 보면 「11g」 의 11 처럼 맞기도 하지만, 26ai 배너는 「26ai … Release 23.26」 이라 26 을 잡는다.
function OracleMajorFromBanner(const ABanner: string): Integer;
begin
  Result := 0;
  var LMatch := TRegEx.Match(ABanner, '\b(?:Release|Version)\s+(\d+)\.', [roIgnoreCase]);
  if LMatch.Success then
  begin
    Result := StrToIntDef(LMatch.Groups[1].Value, 0);
  end;
end;

destructor TOracleDatabase.Destroy;
begin
  Close;
  FCache.Free;
  FHandleLock.Free;

  inherited;
end;

procedure TOracleDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;

procedure TOracleDatabase.InvalidateTableSchemaCache(const ATable: string);
begin
  FCache.InvalidateTable(ATable);
end;

function TOracleDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TOracleDatabase.GetMetaHandle: HOracleDB;
begin
  { 핸들 필드 read 를 Open(게시)/Close(nil 대입+native close) 와 직렬화.
    락 안에서 스냅샷만 읽고 즉시 반환 — 메타 조회 본문은 이 스냅샷으로 락 밖에서 수행. }
  TMonitor.Enter(FHandleLock);
  try
    if FMetaHandle <> nil then
    begin
      Result := FMetaHandle;
    end
    else
    begin
      Result := FHandle;
    end;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

procedure TOracleDatabase.Open(const AURI: string);
var
  LRC: Integer;
  LMsg: string;
  LParams: TOracleConnectionParams;
  LHandle: HOracleDB;
  LMeta: HOracleDB;
begin
  Close;

  { 핸들은 로컬에 먼저 열고, 게시(FHandle/FMetaHandle 대입)는 락 안에서 한 번에 수행.
    native open 자체는 시간이 걸릴 수 있어 락 밖에서 — 게시만 짧게 직렬화. }
  LHandle := nil;
  LMeta := nil;

  LRC := LumiOracle_Open(PWideChar(UriWithDefaultClientName(AURI)), LHandle);
  if LRC <> LumiOracle_OK then
  begin
    LMsg := '';
    if LHandle <> nil then
    begin
      LMsg := LumiOracle_GetErrorMessage(LHandle);
      LumiOracle_Close(LHandle);
      LHandle := nil;
    end;

    { 주의: 주소에는 비밀번호가 들어 있다 — 가려서 넣는다. 드라이버가 준 글도 주소의 조각을 담을 수 있어 거른다. }
    if LMsg = '' then
    begin
      LMsg := 'Failed to connect to Oracle: ' + RedactConnectionString(AURI);
    end
    else
    begin
      LMsg := RedactConnectionError(LMsg, AURI);
    end;

    raise EOracleError.Create(LRC, LMsg);
  end;

  { 표시용 URI 저장 (password 제거) }
  if ParseOracleURI(AURI, LParams) then
  begin
    FConnectionURI := BuildOracleURI(LParams.Host, LParams.Port, LParams.User, LParams.ServiceName);
  end
  else
  begin
    { 파싱 실패 시에도 password 가 노출되지 않도록 마스킹한 URI 를 보관. }
    FConnectionURI := RedactConnectionString(AURI);
  end;

  { Meta handle for metadata queries — failure is non-fatal }
  { 주의: 메타 연결은 URI 에 meta=1 일 때만 연다(DbUriWantsMeta) — 기본은 연결 하나다.
    없으면 메타데이터 조회가 주 연결로 간다(GetMetaHandle 폴백). }
  if DbUriWantsMeta(AURI) and (LumiOracle_Open(PWideChar(UriWithDefaultClientName(AURI)), LMeta) <> LumiOracle_OK) then
  begin
    if LMeta <> nil then
    begin
      LumiOracle_Close(LMeta);
      LMeta := nil;
    end;

    ODS('[Oracle] Meta open failed: ' + RedactConnectionString(AURI));
  end;

  { 핸들 게시 — read(GetMetaHandle)/Close(nil 대입+native close)/Interrupt 와 직렬화. }
  TMonitor.Enter(FHandleLock);
  try
    FHandle := LHandle;
    FMetaHandle := LMeta;
  finally
    TMonitor.Exit(FHandleLock);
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

  var LBanner := string(LumiOracle_ServerVersion(LHandle));
  FServerMajor := OracleMajorFromBanner(LBanner);

  { 최소 지원 버전 검증 — 등록된 콜백으로 토스트 (30일 throttle). }
  TDialectVersionPolicy.NotifyIfBelowMin('oracle', LBanner);
end;

procedure TOracleDatabase.Close;
var
  LHandle: HOracleDB;
  LMeta: HOracleDB;
begin
  { 연결 종료 — 캐시는 다음 연결과 무관하므로 전체 무효화. }
  InvalidateSchemaCache;

  { 핸들 read/write/native-close 를 한 락으로 직렬화 — Interrupt(타 스레드)/GetMetaHandle 와 경합 방지.
    락 안에서 핸들을 로컬로 떼어내고 즉시 nil 게시한 뒤 native close 도 락 안에서 호출
    → 취소(LumiOracle_Cancel) 진행 중 핸들이 free 되는 TOCTOU/UAF 방지. }
  TMonitor.Enter(FHandleLock);
  try
    LMeta := FMetaHandle;
    FMetaHandle := nil;
    if LMeta <> nil then
    begin
      LumiOracle_Close(LMeta);
    end;

    LHandle := FHandle;
    FHandle := nil;
    if LHandle <> nil then
    begin
      LumiOracle_Close(LHandle);
      FConnectionURI := '';
    end;

    FServerMajor := 0;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

procedure TOracleDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EOracleError.Create(LumiOracle_MISUSE, 'Database not connected');

  LRC := LumiOracle_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiOracle_OK then
    raise EOracleError.Create(LRC, LumiOracle_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

procedure TOracleDatabase.ExecuteBlock(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EOracleError.Create(LumiOracle_MISUSE, 'Database not connected');

  LRC := LumiOracle_ExecuteBlock(FHandle, PWideChar(ASQL));
  if LRC <> LumiOracle_OK then
    raise EOracleError.Create(LRC, LumiOracle_GetErrorMessage(FHandle));

  { PL/SQL 블록은 EXECUTE IMMEDIATE 등으로 임의의 DDL 을 수행할 수 있어
    내용을 토큰 검사로 판별할 수 없다 — 보수적으로 무조건 스키마 캐시 무효화. }
  InvalidateSchemaCache;
end;

function TOracleDatabase.ReadDbmsOutput: string;
var
  LBuf: TArray<WideChar>;
  LNeeded: Integer;
begin
  if FHandle = nil then
    Exit('');

  SetLength(LBuf, META_BUF_SIZE);
  LNeeded := LumiOracle_ReadDbmsOutput(FHandle, @LBuf[0], META_BUF_SIZE);

  if LNeeded >= META_BUF_SIZE then
  begin
    SetLength(LBuf, LNeeded + 1);
    LumiOracle_ReadDbmsOutput(FHandle, @LBuf[0], LNeeded + 1);
  end;

  { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
  LBuf[High(LBuf)] := #0;
  Result := PChar(@LBuf[0]);
end;

function TOracleDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiOracle_GetErrorMessage(FHandle);
end;

function TOracleDatabase.GetTables: TArray<TNavTableInfo>;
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
      AResult := nil;
      var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetTables));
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
    end);
end;

function TOracleDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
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
      var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetColumns, ATable));
      try
        SetLength(AResult, LArr.Count);
        for var I := 0 to LArr.Count - 1 do
        begin
          var LObj := LArr.O[I];
          AResult[I].Name := LObj.S['name'];
          AResult[I].ColType := LObj.S['type'];
          AResult[I].NotNull := LObj.B['notnull'];
          AResult[I].PK := LObj.I['pk'];
          AResult[I].PKDeferrable := LObj.B['pk_deferrable'];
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
    end);
end;

function TOracleDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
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
      var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetIndexes, ATable));
      try
        SetLength(AResult, LArr.Count);
        for var I := 0 to LArr.Count - 1 do
        begin
          var LObj := LArr.O[I];
          AResult[I].Name := LObj.S['name'];
          AResult[I].IsUnique := LObj.B['unique'];

          var LCols := LObj.A['columns'];
          if LCols = nil then
            Continue;

          SetLength(AResult[I].Columns, LCols.Count);
          for var J := 0 to LCols.Count - 1 do
            AResult[I].Columns[J] := LCols.S[J];
        end;

        { 정상 파싱 완료 — 캐시 적재 지시. }
        Result := True;
      finally
        LArr.Free;
      end;
    end);
end;

function TOracleDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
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
      var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetForeignKeys, ATable));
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
    end);
end;

function TOracleDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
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
      var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetTriggers, ATable));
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
    end);
end;

function TOracleDatabase.GetSequences: TArray<string>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiOracle_GetSequences));
  try
    SetLength(Result, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result[I] := LArr.S[I];
  finally
    LArr.Free;
  end;
end;

function TOracleDatabase.GetTableSQL(const ATable: string): string;
begin
  if FHandle = nil then
    Exit('');

  Result := CallMetaAPI(MetaHandle, @LumiOracle_GetTableSQL, ATable);
end;

function TOracleDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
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
      var LRoot := MetaObject(CallMetaAPI(MetaHandle, @LumiOracle_GetTableInfo, ATable, META_BUF_LARGE));
      try
        AResult.Name := LRoot.S['name'];
        AResult.WithoutRowId := False; { Oracle은 ROWID 있음 (내부 관리) }
        AResult.IsStrict := False;

        { Columns }
        var LCols := LRoot.A['columns'];
        if LCols <> nil then
        begin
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
    end);
end;

procedure TOracleDatabase.ApplyCommandTimeout;
begin
  { 주의: 핸들은 이 객체를 쓰는 스레드만 바꾼다(Interrupt 는 읽기만) — 여기서는 락 없이 읽는다. }
  var LHandle := FHandle;
  if LHandle = nil then
    Exit;

  if LumiOracle_SetCommandTimeout(LHandle, FCommandTimeoutMs) <> LumiOracle_OK then
    raise EOracleError.Create(LumiOracle_ERROR, 'The command timeout could not be set: ' + string(LumiOracle_GetErrorMessage(LHandle)));

  var LMeta := FMetaHandle;
  if (LMeta <> nil) and (LMeta <> LHandle) then
    LumiOracle_SetCommandTimeout(LMeta, FCommandTimeoutMs);
end;

procedure TOracleDatabase.SetClientName(const AName: string);
begin
  if FHandle = nil then
    raise EOracleError.Create(LumiOracle_ERROR, 'The connection is not open');
  if LumiOracle_SetClientName(FHandle, PWideChar(AName)) <> LumiOracle_OK then
    raise EOracleError.Create(LumiOracle_ERROR, 'The client name could not be set: ' + string(LumiOracle_GetErrorMessage(FHandle)));
end;

procedure TOracleDatabase.SetCommandTimeout(ATimeoutMs: Integer);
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

function TOracleDatabase.Broken: Boolean;
begin
  var LHandle := FHandle;
  Result := (LHandle <> nil) and (LumiOracle_IsBroken(LHandle) <> 0);
end;

procedure TOracleDatabase.Interrupt;
begin
  { Close 와 직렬화 — nil 검사~LumiOracle_Cancel 사이에 핸들이 free 되는 TOCTOU/UAF 방지.
    LumiOracle_Cancel(OCIBreak) 은 cross-thread 안전하므로 락 보유 중 호출해도 무방. }
  TMonitor.Enter(FHandleLock);
  try
    if FHandle <> nil then
    begin
      LumiOracle_Cancel(FHandle);
    end;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

{$ENDREGION}

end.
