/// <summary>
///   MySQL IDatabaseConnection implementation. Wraps TMySQLDatabase.
/// </summary>
unit Data.Sql.MySQL.Connection;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.Connection.Base,
  Data.Sql.Connection.Pool,
  Data.Sql.MySQL.Api,
  Data.Sql.MySQL.Database,
  Data.Sql.MySQL.Types;
{$ENDREGION}

type
  /// <summary>
  ///   MySQL IQueryResult implementation (for simple queries)
  /// </summary>
  TMySQLQueryResult = class(TBaseQueryResult)
  end;

  /// <summary>
  ///   MySQL IDatabaseConnection implementation
  /// </summary>
  TMySQLConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable, IDbInsertReturning, IDbSessionRenewal)
  private
    FDatabase: TMySQLDatabase;
    FOwnsDatabase: Boolean;
    { paging cursor }
    FCursorStmt: HMySQLStmt;
    FCursorCols: TArray<TResultColumn>;
    FCursorColCount: Integer;
    { BLOB lazy infrastructure — MySQL has no pseudo-rowid, so the PK column is discovered automatically. }
    { Names, per table, of the BLOB columns that can be read again later. Empty if there is no usable primary key. A
      query that does not select these columns does not ask for the primary key. If it changed meanwhile, the bytes
      are just held directly without a key, so it is not wrong. The primary key column is not remembered: another
      connection may have recreated the table.
      Warning: the premise is that one connection is not used by several threads together (same as
      FInternalQuery). }
    FBlobColumns: TDictionary<string, TArray<string>>;
    { Per table, which column the key given last is the value of. If on rereading the primary key is a different
  column, that value belongs to a different row. }
    FKeyColumns: TDictionary<string, string>;
    /// <summary>
    ///   Flag that blocks recursive information_schema calls.
    ///   **Thread safety premise — noted in review C2**: a TMySQLConnection instance is run separated per thread
    ///   with the dual-connection pattern (Primary=UI / Meta=metadata queries). If a single instance is shared
    ///   concurrently, the race on this Boolean can make a worker's legitimate information_schema query fall into
    ///   the lazy branch. Avoided by caller policy; adding a lock is deliberately deferred (0 overhead when
    ///   connection-per-thread is guaranteed). A violation fails silently — the diagnosis is an empty SourceTable
    ///   in BlobList.
    /// </summary>
    FInternalQuery: Boolean;
    { Holds the first column as bytes regardless of the type the server says. A small chunk of a BLOB comes as
  VARBINARY, which is usually read as text. }
    FFirstAsBytes: Boolean;

    class function EscapeLiteral(const AValue: string): string; static;
    function FetchRows(AStmt: HMySQLStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
    { Column name of the primary key to use to find the row again. Only when it is a single column of a type (integer,
      text, enum) that matches only the same row when turned into text and compared.
      Binary, decimal and time give '' — then the bytes of the BLOB are held directly. }
    function ResolveSinglePK(const ATable: string; out AIsNumber: Boolean): string;
    { Reads one AExpression from the row of ARowKey. Raises if there is no such row. The caller frees. }
    function ReadOfRow(const ATable, AExpressions, ARowKey: string; AFirstAsBytes: Boolean): TQueryResult;
    /// <summary>Whether it could be a query selecting a re-readable BLOB column of the table. True for a table not
/// asked yet.</summary>
    function MaySelectBlob(const ATable, ASQL: string): Boolean;
  protected
    { TBaseConnection hooks — delegation to the typed FDatabase. }
    function  DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); override;
    function DoDatabaseBroken: Boolean; override;
    { Statement execution — the public methods (with tracing) are those of TBaseConnection. }
    /// <summary>Executes SQL and returns column information, row data read as strings and the execution status as an
/// IQueryResult.</summary>
    function  DoQuery(const ASQL: string): IQueryResult; override;
    /// <summary>Returns the first column of the first row of the SQL result as a 64-bit integer.</summary>
    /// <remarks>0 if there are no rows or it is NULL. Raises if not connected or the statement fails.</remarks>
    function  DoQueryInt(const ASQL: string): Int64; override;
    /// <summary>Executes SQL and returns column information, row data and BLOB information as a
/// TQueryResult.</summary>
    function  DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    /// <summary>Binds the named parameters, executes SQL and returns column information and row data read as
/// strings.</summary>
    function  DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    /// <summary>Closes the existing cursor, executes SQL and reads the first page, keeping the cursor when the row
/// limit is reached.</summary>
    /// <param name="AMaxRows">Maximum number of rows to fetch. 0 or less fetches all rows.</param>
    /// <remarks>When the row limit is reached, HasMore is set to True before checking that there is a next
    /// row.</remarks>
    function  DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    /// <summary>Returns the first column of the first row of the SQL result as a string.</summary>
    /// <remarks>An empty string if there are no rows or it is NULL. Raises if not connected or the statement
    /// fails.</remarks>
    function  DoQueryStr(const ASQL: string): string; override;
    { MySQL starts a transaction with START TRANSACTION. }
    function  BeginTransactionSQL: string; override;
    { InTransaction adds the server's state (SERVER_STATUS_IN_TRANS) to the base (FTxDepth>0). It cannot be known from
      LumiMysql_IsAutoCommit — START TRANSACTION does not change the session's @@autocommit, so it is 1 even during
      a transaction. }
    { A deadlock rolls the whole transaction back, and what follows commits statement by statement }
    function  InTransaction: Boolean; override;
    procedure StatementFailed(const ASQL, AMessage: string); override;
    procedure StatementDone(const ASQL: string); override;
    function  TransactionLost: Boolean; override;
    function  TouchesOf(const ASQL: string): TSessionTouches; override;
  public
    { IDbInsertReturning }
    function  ReturnsInserted: Boolean;
    constructor Create(ADatabase: TMySQLDatabase; AOwnsDatabase: Boolean = False);
    destructor Destroy; override;
    /// <summary>Right before the provider releases the database — closes the cursor and drops the database
/// reference.</summary>
    procedure DetachDatabase;

    /// <summary>Closes the open streaming cursor and releases the statement handle.</summary>
    procedure CloseCursor; override;
    /// <summary>If the previous user left something in the session, erases it and sets the character set again (2 round
/// trips, 3 if USE was used).</summary>
    /// <remarks>Raises if the server does not know COM_RESET_CONNECTION (before MySQL 5.7.3, MariaDB 10.2.4) — the
    /// pool connects anew.</remarks>
    function  RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
    /// <summary>Queries the diagnostic messages of the previous SQL statement with SHOW WARNINGS.</summary>
    /// <returns>Level, code and message are separated by tabs, diagnostic entries by line breaks.</returns>
    /// <remarks>Warning: the open streaming cursor is closed before querying, so the remaining rows cannot be read
    /// further.</remarks>
    function  DrainServerMessages: string;
    /// <summary>Fetches the next rows from the open streaming cursor.</summary>
    /// <param name="AMaxRows">Maximum number of rows to fetch. 0 or less fetches all the remaining rows.</param>
    /// <returns>An empty successful result if there is no open cursor.</returns>
    function  FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>Queries the length in bytes of the BLOB of the row specified by a single-column primary key
/// value.</summary>
    /// <returns>-1 if the length cannot be obtained.</returns>
    function  GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
    /// <summary>Returns the connection URI of the internal MySQL database object.</summary>
    function  GetFilePath: string;
    /// <summary>Splits SQL into statements, executes them in order and returns the results in an array, up to the
/// first failed result.</summary>
    function  QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
    /// <summary>Reads some bytes of the BLOB of the row specified by a single-column primary key value.</summary>
    /// <param name="AOffset">0-based byte offset.</param>
    /// <param name="ASize">Maximum number of bytes to read. If negative, MaxInt bytes are requested.</param>
    function  ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;

    /// <summary>TLS cipher name of the connection. An empty string for an unencrypted connection.</summary>
    function  CipherName: string;
    /// <summary>Returns True if the connection is encrypted with TLS.</summary>
    function  Encrypted: Boolean;

    /// <summary>
    ///   Internal MySQL database object (for engine-specific features)
    /// </summary>
    property Database: TMySQLDatabase read FDatabase;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.Math,
  Data.Sql.Numbers,
  Data.Sql.NumberParams,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common,
  System.Log,
  System.Utils;
{$ENDREGION}

{$REGION 'TMySQLConnection'}
function TMySQLConnection.ReturnsInserted: Boolean;
begin
  Result := FDatabase.IsMariaDB and FDatabase.VersionAtLeast(10, 5, 0);
end;

constructor TMySQLConnection.Create(ADatabase: TMySQLDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;

  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FBlobColumns := TDictionary<string, TArray<string>>.Create;
  FKeyColumns := TDictionary<string, string>.Create;

  { 페이징 커서 finalize 콜백 등록 — Database.Close/Destroy 가 네이티브 핸들을
    닫기 전에 CloseCursor 를 호출하도록 해 stale-handle finalize(UAF)를 막는다.
    Provider.Close/재연결 Open 이 Connection.CloseCursor 를 우회하는 경로를 덮는다. }
  if FDatabase <> nil then
    FDatabase.RegisterCursorCloser(CloseCursor);
end;

procedure TMySQLConnection.DetachDatabase;
begin
  if FDatabase <> nil then
  begin
    FDatabase.UnregisterCursorCloser(CloseCursor);
  end;

  CloseCursor;
  if not FOwnsDatabase then
  begin
    FDatabase := nil;
  end;
end;

destructor TMySQLConnection.Destroy;
begin
  { Database 보다 먼저 소멸할 수 있으므로(비소유 케이스) 등록 콜백을 먼저 해제해
    dangling method pointer 를 막은 뒤 자체 커서를 정리한다. }
  if FDatabase <> nil then
    FDatabase.UnregisterCursorCloser(CloseCursor);

  CloseCursor;
  FBlobColumns.Free;
  FKeyColumns.Free;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

class function TMySQLConnection.EscapeLiteral(const AValue: string): string;
begin
  { MySQL 문자열 리터럴 값 이스케이프 — 감싸는 따옴표는 포함하지 않는다.
    기본 모드(NO_BACKSLASH_ESCAPES 미설정)는 백슬래시가 이스케이프 문자이므로
    백슬래시를 먼저 이중화한 뒤 작은따옴표를 이중화해야, 값이 '\' 로 끝나도
    닫는 따옴표가 무력화되지 않는다(순서 중요). }
  Result := AValue.Replace('\', '\\').Replace('''', '''''');
end;

function TMySQLConnection.ResolveSinglePK(const ATable: string; out AIsNumber: Boolean): string;
begin
  AIsNumber := False;
  Result := '';
  { 재귀 차단 }
  if FInternalQuery then
    Exit;

  { 표마다 상수로 묻는다: 5.7 은 information_schema 의 표를 상수로 찾지 않으면 모든 표를 연다. }
  var Place := Format('WHERE table_schema = DATABASE() AND table_name = ''%s''', [EscapeLiteral(ATable)]);
  var Sql := 'SELECT column_name, data_type, ''column'' FROM information_schema.columns ' + Place +
    ' UNION ALL SELECT column_name, '''', ''key'' FROM information_schema.key_column_usage ' + Place +
    ' AND constraint_name = ''PRIMARY''';
  var Rows: TQueryResult;
  FInternalQuery := True;
  try
    Rows := QueryResult(Sql);
  finally
    FInternalQuery := False;
  end;

  try
    { 실패는 기억하지 않는다: 잠금처럼 지나가는 것일 수 있다 }
    if not Rows.Success then
      Exit;

    { 열이 하나인 키만: 열이 여럿이면 한 값으로 행을 가리킬 수 없다 }
    var KeyCount := 0;
    var BlobColumns: TArray<string> := nil;
    for var I := 0 to Rows.RowCount - 1 do
      if Rows.Rows[I][2] = 'key' then
      begin
        Inc(KeyCount);
        Result := Rows.Rows[I][0];
      end
      else
      if Rows.Rows[I][1].ToLower.EndsWith('blob') then
        BlobColumns := BlobColumns + [Rows.Rows[I][0]];

    var KeyType := '';
    if KeyCount = 1 then
      for var I := 0 to Rows.RowCount - 1 do
        if (Rows.Rows[I][2] <> 'key') and SameText(Rows.Rows[I][0], Result) then
          KeyType := Rows.Rows[I][1].ToLower;
    AIsNumber := MatchStr(KeyType, ['tinyint', 'smallint', 'mediumint', 'int', 'bigint', 'year']);
    if not AIsNumber and not MatchStr(KeyType, ['char', 'varchar', 'enum']) then
      Result := '';
    if Result = '' then
      BlobColumns := nil;
    FBlobColumns.AddOrSetValue(ATable, BlobColumns);
  finally
    Rows.Free;
  end;
end;

function TMySQLConnection.MaySelectBlob(const ATable, ASQL: string): Boolean;
begin
  var Names: TArray<string>;
  if not FBlobColumns.TryGetValue(ATable, Names) then
    Exit(True);

  { 문장 어디에든 이름이 있으면 고르는 것으로 본다: 공연히 한 번 더 물을 뿐이다 }
  Result := (Names <> nil) and ASQL.Contains('*');
  for var Name in Names do
    Result := Result or ContainsText(ASQL, Name);
end;

function TMySQLConnection.ReadOfRow(const ATable, AExpressions, ARowKey: string; AFirstAsBytes: Boolean): TQueryResult;
begin
  var IsNumber: Boolean;
  var KeyColumn := ResolveSinglePK(ATable, IsNumber);
  var IsKey := KeyColumn <> '';
  var KeyGiven: string;
  if IsKey and FKeyColumns.TryGetValue(ATable, KeyGiven) and not SameText(KeyGiven, KeyColumn) then
    IsKey := False;
  if IsNumber then
    for var I := 1 to ARowKey.Length do
      IsKey := IsKey and (CharInSet(ARowKey[I], ['0'..'9']) or (I = 1) and (ARowKey[I] = '-') and (ARowKey.Length > 1));
  if not IsKey then
    TConnectionCommon.UnknownRowKey(ARowKey);

  { 정수는 숫자 그대로: 글로 보내면 '5abc' 도 5 와 같다. 글은 16진으로: 백슬래시의 뜻이 sql_mode(NO_BACKSLASH_ESCAPES)에
    따라 달라 다른 키가 될 수 있고, 문자 집합을 밝힌 리터럴이라 견주기는 열의 정렬 규칙을 따른다. }
  var Key := ARowKey;
  if not IsNumber then
  begin
    Key := '_utf8mb4 0x';
    for var Item in TEncoding.UTF8.GetBytes(ARowKey) do
      Key := Key + IntToHex(Item, 2);
  end;

  var Sql := Format('SELECT %s FROM `%s` WHERE `%s` = ', [AExpressions, ATable.Replace('`', '``'), KeyColumn.Replace('`', '``')]) + Key;
  { BLOB lazy 주입 차단(재귀/빈 데이터 방지) + eager-limit 우회 }
  FInternalQuery := True;
  FFirstAsBytes := AFirstAsBytes;
  try
    Result := QueryResult(Sql);
  finally
    FInternalQuery := False;
    FFirstAsBytes := False;
  end;

  try
    TConnectionCommon.CheckBlobRow(Result, ARowKey, Sql);
  except
    Result.Free;
    raise;
  end;
end;

function TMySQLConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TMySQLConnection.DoDatabaseExecute(const ASQL: string);
begin
  FDatabase.Execute(ASQL);
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FBlobColumns.Clear;
end;

procedure TMySQLConnection.DoDatabaseClose;
begin
  if FDatabase <> nil then
    FDatabase.Close;
end;

procedure TMySQLConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  if FDatabase <> nil then
    FDatabase.SetCommandTimeout(ATimeoutMs);
end;

function TMySQLConnection.DoDatabaseBroken: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Broken;
end;

procedure TMySQLConnection.DoDatabaseInterrupt;
begin
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Interrupt;
end;

function TMySQLConnection.BeginTransactionSQL: string;
begin
  Result := 'START TRANSACTION';
end;

function TMySQLConnection.InTransaction: Boolean;
begin
  { the server's own word too: the program may have sent START TRANSACTION as a statement }
  Result := inherited InTransaction or
    ((FDatabase <> nil) and (FDatabase.Handle <> nil) and (LumiMysql_InTransaction(FDatabase.Handle) <> 0));
end;

{ Statements that commit the open transaction before they run, and so also when they fail: an error does not tell. }
function CommitsByItself(const ASQL: string): Boolean;
begin
  var Words := LeadingWords(ASQL, 2);
  if Words = nil then
    Exit(False);
  if (Length(Words) > 1) and (Words[1] = 'TEMPORARY') then
    Exit(False);

  Result := (Words[0] = 'CREATE') or (Words[0] = 'ALTER') or (Words[0] = 'DROP') or (Words[0] = 'RENAME') or
    (Words[0] = 'TRUNCATE') or (Words[0] = 'GRANT') or (Words[0] = 'REVOKE') or (Words[0] = 'ANALYZE') or
    (Words[0] = 'OPTIMIZE') or (Words[0] = 'REPAIR') or
    ((Words[0] = 'LOCK') and (Length(Words) > 1) and Words[1].StartsWith('TABLE'));
end;

procedure TMySQLConnection.StatementFailed(const ASQL, AMessage: string);
const
  ParseError = 1064;
  LockWaitTimeout = 1205;
  LockTableFull = 1206;
  Deadlock = 1213;
begin
  inherited;
  if not FTxWatched or FTxLost or (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit;

  var LCode := LumiMysql_GetErrorCode(FDatabase.Handle);
  if CommitsByItself(ASQL) and (LCode <> ParseError) then
    FTxHeld := False;
  { what was committed by such a statement is saved, and each later statement by itself: nothing to lose }
  if not FTxHeld then
    Exit;

  if (LCode = Deadlock) or (LCode = LockTableFull) then
    FTxLost := True
  else
  if LCode = LockWaitTimeout then
    FTxDoubt := True;
end;

procedure TMySQLConnection.StatementDone(const ASQL: string);
begin
  inherited;
  { False after a statement that commits by itself (CREATE TABLE): what follows is saved statement by statement }
  if FTxWatched then
    FTxHeld := LumiMysql_InTransaction(FDatabase.Handle) <> 0;
end;

function TMySQLConnection.TransactionLost: Boolean;
begin
  if FTxDoubt then
  begin
    { a lock that was waited for too long ends the statement only, unless the server is set to end the transaction }
    FTxDoubt := False;
    try
      FTxLost := DoQueryInt('SELECT @@innodb_rollback_on_timeout') <> 0;
    except
      FTxLost := True;
    end;
    if not FTxLost then
      FTxError := '';
  end;
  Result := inherited;
end;

function TMySQLConnection.TouchesOf(const ASQL: string): TSessionTouches;
begin
  Result := SessionTouchesOf(ASQL, True);
end;

function TMySQLConnection.RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
begin
  ARestore := nil;
  Result := FSessionTouches <> [];
  AAnswered := Result;
  if not Result then
    Exit;

  FDatabase.ResetSession(stDatabase in FSessionTouches);
  FBlobColumns.Clear;
end;

function TMySQLConnection.GetFilePath: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.ConnectionURI
  else
    Result := '';
end;

function TMySQLConnection.CipherName: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.CipherName
  else
    Result := '';
end;

function TMySQLConnection.Encrypted: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Encrypted;
end;

function TMySQLConnection.DoQuery(const ASQL: string): IQueryResult;
var
  LResult: TMySQLQueryResult;
  LStmt: HMySQLStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
begin
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — CR_COMMANDS_OUT_OF_SYNC 방지 }
  LResult := TMySQLQueryResult.Create;
  Result := LResult;
  LSW := TStopwatch.StartNew;

  LRC := LumiMysql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt);
  if LRC <> LumiMysql_OK then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := string(LumiMysql_GetErrorMessage(FDatabase.Handle));
    LResult.FErrorCode := LumiMysql_GetErrorCode(FDatabase.Handle);
    LResult.FSqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  try
    LColCount := LumiMysql_ColumnCount(LStmt);
    LResult.FIsSelect := LColCount > 0;
    LResult.FSuccess := True;

    { 컬럼 Kind 결정 여부 추적 — 첫 행 셀이 NULL 이면 그 컬럼은 ckText 로 고정되던
      버그를 막기 위해, 컬럼별로 '아직 결정 안 됨' 상태를 따로 둔다. NULL 이 아닌
      첫 셀을 만난 시점에 행 번호와 무관하게 Kind 를 결정한다. }
    var LKindResolved: TArray<Boolean>;
    SetLength(LKindResolved, LColCount);

    { 컬럼 정보 }
    SetLength(LResult.FColumns, LColCount);
    SetLength(LResult.FColumnKinds, LColCount);
    for var I := 0 to LColCount - 1 do
    begin
      LResult.FColumns[I] := string(LumiMysql_ColumnName(LStmt, I));
      LResult.FColumnKinds[I] := ckText;
      LKindResolved[I] := False;
    end;

    { 행 데이터 }
    while True do
    begin
      LRC := LumiMysql_Step(LStmt);
      if LRC = LumiMysql_DONE then
        Break;

      if LRC <> LumiMysql_ROW then
      begin
        LResult.FErrorMessage := string(LumiMysql_GetErrorMessage(FDatabase.Handle));
        LResult.FErrorCode := LumiMysql_GetErrorCode(FDatabase.Handle);
        LResult.FSqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
        LResult.FSuccess := False;
        Break;
      end;

      var LRow: TArray<string>;
      SetLength(LRow, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        if LumiMysql_ColumnIsNull(LStmt, I) <> 0 then
          LRow[I] := NULL_MARKER
        else
        begin
          var LColType := LumiMysql_ColumnType(LStmt, I);
          var LText := LumiMysql_ColumnText(LStmt, I);
          if LText <> nil then
            LRow[I] := string(LText)
          else
            LRow[I] := '';

          { 컬럼 타입 — NULL 이 아닌 첫 셀에서 결정 (행 번호 무관). }
          if not LKindResolved[I] then
          begin
            LKindResolved[I] := True;
            case LColType of
              LumiMysql_INTEGER:
                LResult.FColumnKinds[I] := ckInteger;
              LumiMysql_FLOAT:
                LResult.FColumnKinds[I] := ckFloat;
              LumiMysql_BLOB:
                LResult.FColumnKinds[I] := ckBlob;
              LumiMysql_NULL:
                LResult.FColumnKinds[I] := ckNull;
            else
              LResult.FColumnKinds[I] := ckText;
            end;
          end;
        end;
      end;

      LResult.FRows.Add(LRow);
    end;

    LResult.FChanges := LumiMysql_AffectedRows(FDatabase.Handle);
  finally
    LumiMysql_Finalize(LStmt);
  end;

  LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
end;

function TMySQLConnection.DoQueryInt(const ASQL: string): Int64;
var
  LStmt: HMySQLStmt;
begin
  Result := 0;
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — CR_COMMANDS_OUT_OF_SYNC 방지 }

  if LumiMysql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiMysql_OK then
    TConnectionCommon.QueryFailed(LumiMysql_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiMysql_Step(LStmt);
    if LStep = LumiMysql_ROW then
      Result := LumiMysql_ColumnInt64(LStmt, 0)
    else
    if LStep <> LumiMysql_DONE then
      TConnectionCommon.QueryFailed(LumiMysql_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiMysql_Finalize(LStmt);
  end;
end;

function TMySQLConnection.DoQueryStr(const ASQL: string): string;
var
  LStmt: HMySQLStmt;
begin
  Result := '';
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — CR_COMMANDS_OUT_OF_SYNC 방지 }

  if LumiMysql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiMysql_OK then
    TConnectionCommon.QueryFailed(LumiMysql_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiMysql_Step(LStmt);
    if LStep = LumiMysql_ROW then
    begin
      var LText := LumiMysql_ColumnText(LStmt, 0);
      if LText <> nil then
        Result := string(LText);
    end
    else
    if LStep <> LumiMysql_DONE then
      TConnectionCommon.QueryFailed(LumiMysql_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiMysql_Finalize(LStmt);
  end;
end;

function TMySQLConnection.DoQueryResult(const ASQL: string): TQueryResult;
var
  LStmt: HMySQLStmt;
  LRC: Integer;
  LSW: TStopwatch;
  LColCount: Integer;
  LRow: TArray<string>;
  LText: PWideChar;
  LSourceTable, LFinalSQL, LPKCol: string;
  LRowIdColIdx: Integer;
begin
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  { BLOB Lazy — 단일 테이블 SELECT 면 PK 컬럼 자동 발견 + 부가.
    MySQL 은 pseudo-rowid 없어 PK 의존. FInternalQuery 가 true 면 재귀 호출이므로 skip. }
  LSourceTable := '';
  LRowIdColIdx := -1;
  LFinalSQL := ASQL;

  if not FInternalQuery and IsSingleTableSelect(ASQL, LSourceTable) then
  begin
    var IsNumber: Boolean;
    if MaySelectBlob(LSourceTable, ASQL) then
      LPKCol := ResolveSinglePK(LSourceTable, IsNumber);
    if (LPKCol <> '') and MaySelectBlob(LSourceTable, ASQL) then
      { 식별자에 backtick 포함 시 `` 로 escape — ReadBlobChunk/GetBlobSize 와 일관. }
      LFinalSQL := InjectColumnAfterSelect(ASQL,
        '`' + StringReplace(LPKCol, '`', '``', [rfReplaceAll]) + '`', ROWID_HIDDEN_COL)
    else
      LSourceTable := '';  { PK 없음 — Lazy 불가 }
  end
  else
    LSourceTable := '';

  try
    LRC := LumiMysql_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
    if LRC <> LumiMysql_OK then
    begin
      if LFinalSQL <> ASQL then
      begin
        { the failure may have ended the transaction: the statement must not run outside it }
        StatementFailed(ASQL, LumiMysql_GetErrorMessage(FDatabase.Handle));
        if FTxWatched and TransactionLost then
        begin
          Result.ErrorMessage := FTxError;
          Exit;
        end;

        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiMysql_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
      end;
    end;

    if LRC <> LumiMysql_OK then
    begin
      Result.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
      Exit;
    end;

    try
      LColCount := LumiMysql_ColumnCount(LStmt);

      { 컬럼 정보 수집 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiMysql_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiMysql_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(MySQLDll, 'LumiMysql_ColumnDecimals', LStmt, I, LCols[I]);
      end;

      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      { _rowid_ 인덱스 추적 }
      { the last one: it stands behind the columns of the statement, which may have one of this name }
      for var I := LColCount - 1 downto 0 do
        if SameText(LCols[I].Name, ROWID_HIDDEN_COL) then
        begin
          LRowIdColIdx := I;
          Break;
        end;

      if LRowIdColIdx < 0 then
        LSourceTable := '';
      var Sources := SourceColumns(ASQL, LCols, LRowIdColIdx, ncKept);

      { 행 데이터 페치 }
      while True do
      begin
        LRC := LumiMysql_Step(LStmt);
        if LRC = LumiMysql_DONE then
          Break;

        if LRC <> LumiMysql_ROW then
        begin
          Result.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
          Result.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
          Exit;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiMysql_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          begin
            var LColType := LumiMysql_ColumnType(LStmt, I);
            { the hidden key column is no BLOB of the result }
            if (LColType = LumiMysql_BLOB) and (I = LRowIdColIdx) and (LSourceTable <> '') then
              LRow[I] := '(BLOB)'
            else
            if (LColType = LumiMysql_BLOB) or (FFirstAsBytes and (I = 0)) then
            begin
              var LBlobPtr := LumiMysql_ColumnBlob(LStmt, I);
              var LBlobSize := LumiMysql_ColumnBytes(LStmt, I);
              if (LBlobPtr <> nil) and (LBlobSize > 0) then
              begin
                LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LBlobSize)]);
                var LBlob := Default(TSqlBlobData);
                LBlob.Row := Result.Rows.Count;
                LBlob.Col := I;
                LBlob.Size := LBlobSize;
                LBlob.SourceTable := LSourceTable;
                LBlob.SourceColumn := Sources[I];
                if (LSourceTable <> '') and (Sources[I] <> '') then
                begin
                  { The text ends at a NUL, which would be the key of another row, and one that is not the bytes of the value
                    finds none. Without a key the bytes are kept. }
                  LText := LumiMysql_ColumnText(LStmt, LRowIdColIdx);
                  var KeyType := LumiMysql_ColumnType(LStmt, LRowIdColIdx);
                  if (LText <> nil) and ((KeyType = LumiMysql_INTEGER) or (KeyType = LumiMysql_TEXT) and
                    (TEncoding.UTF8.GetByteCount(string(LText)) = LumiMysql_ColumnBytes(LStmt, LRowIdColIdx))) then
                  begin
                    LBlob.RowKey := LText;
                    FKeyColumns.AddOrSetValue(LSourceTable, LPKCol);
                  end;
                end;

                { 내부 SELECT(ReadBlobChunk/GetBlobSize) 는 eager-limit 와 무관하게
                  항상 전체 바이트를 채운다. FInternalQuery 모드에는 rowid 메타가 없어
                  lazy 재조회가 불가하므로, 5MB 초과 청크에서도 .Data 가 비지 않도록
                  게이트를 우회한다. }
                if FInternalQuery or KeepsBlobBytes(LBlobSize, LBlob.RowKey) then
                begin
                  SetLength(LBlob.Data, LBlobSize);
                  Move(LBlobPtr^, LBlob.Data[0], LBlobSize);
                end;

                Result.BlobList.Add(LBlob);
              end
              else
                LRow[I] := '(BLOB)';
            end
            else
            begin
              LText := LumiMysql_ColumnText(LStmt, I);
              if LText <> nil then
                LRow[I] := LText
              else
                LRow[I] := '';
            end;
          end;
        end;

        Result.Rows.Add(LRow);
      end;

      Result.Changes := LumiMysql_AffectedRows(FDatabase.Handle);
      Result.Success := True;
    finally
      LumiMysql_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { LumiMysql_Prepare 는 raw 핸들로 동작해 Database.Execute 를 우회하므로 DDL 무효화를
    여기서 보장한다. 실패한 statement 도 무효화 — DDL 이 부분 적용된 뒤 에러일 수
    있어 캐시를 보수적으로 버린다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
  begin
    FDatabase.InvalidateSchemaCache;
    FBlobColumns.Clear;
  end;
end;

function TMySQLConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
var
  LStmt: HMySQLStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
  LRow: TArray<string>;
  LText: PWideChar;
begin
  if Length(AParams) = 0 then
    Exit(DoQueryResult(ASQL));

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }

  { :name → ? 치환 — 토크나이저로 문자열 리터럴/주석 보호.
    `?` 는 positional placeholder — LOrdered 가 SQL 출현 순서 바인딩 목록. }
  var LOrdered: TArray<TParamValue>;
  var LSQL := TConnectionCommon.ReplaceNamedParams(ASQL, AParams, LOrdered);

  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  try
    LRC := LumiMysql_Prepare(FDatabase.Handle, PWideChar(LSQL), LStmt);
    if LRC <> LumiMysql_OK then
    begin
      Result.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
      Exit;
    end;

    try
      { limit·offset 은 DECIMAL·DOUBLE 을 받지 않고(Incorrect arguments), 글자로 보내면 1.5 를 말없이 1 로 읽는다 —
        그 자리의 숫자만 정수로 보내고 소수는 거절한다 }
      for var I := 0 to High(LOrdered) do
        if LOrdered[I].Kind = pkFloat then
        begin
          var LScan := ScanNumberUses(LSQL, ndMySql, Length(LOrdered));
          for var K := I to High(LOrdered) do
          begin
            var LNumber: TDecimalNumber;
            if not LScan.Places[K].WholeOnly or not TryNumberOf(LOrdered[K], LNumber) then
              Continue;
            if HasFraction(LNumber) then
            begin
              Result.ErrorMessage := FractionRefusal(LOrdered[K].Name, LNumber, 'a number of rows');
              Exit;
            end;
            var LWhole: Int64;
            if TryStrToInt64(WholeText(LNumber), LWhole) then
              LOrdered[K] := TParamValue.FromInt(LOrdered[K].Name, LWhole);
          end;
          Break;
        end;

      { 파라미터 바인딩 — Kind 별 디스패치 (공통 헬퍼). LOrdered = SQL `?` 출현 순서. }
      TConnectionCommon.BindParams(LOrdered,
        procedure(AIdx: Integer)
        begin
          LumiMysql_BindNull(LStmt, AIdx);
        end,
        procedure(AIdx: Integer; AValue: Int64)
        begin
          LumiMysql_BindInt64(LStmt, AIdx, AValue);
        end,
        procedure(AIdx: Integer; AValue: Double)
        begin
          LumiMysql_BindDouble(LStmt, AIdx, AValue);
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          // DECIMAL 의 한도(65 자리, 소수 30 자리)를 넘으면 서버가 자른다 — 그때는 글자로
          var LNumber: TDecimalNumber;
          if TryParseDecimal(AValue, LNumber) and (LNumber.Precision <= 65) and (LNumber.Scale <= 30) then
            LumiMysql_BindDecimal(LStmt, AIdx, PWideChar(LNumber.Text))
          else
            LumiMysql_BindText(LStmt, AIdx, PWideChar(AValue));
        end,
        procedure(AIdx: Integer; AData: TBytes)
        begin
          LumiMysql_BindBlob(LStmt, AIdx, @AData[0], Length(AData));
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          LumiMysql_BindText(LStmt, AIdx, PWideChar(AValue));
        end);

      // 주의: 첫 Step 이 컬럼을 읽기보다 먼저다. 서버는 파라미터의 타입을 실행할 때 알고 열의 타입을 그때 다시
      //   알린다(select :a + 1 은 준비한 문에서는 정수, 금액을 넣으면 소수). 먼저 읽으면 소수가 정수 필드로 가서
      //   오류 없이 Null 이 됐다. 0행이어도 첫 Step 이 실행을 마친 뒤 DONE 을 돌려준다.
      LRC := LumiMysql_Step(LStmt);

      LColCount := LumiMysql_ColumnCount(LStmt);

      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiMysql_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiMysql_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(MySQLDll, 'LumiMysql_ColumnDecimals', LStmt, I, LCols[I]);
      end;

      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      while LRC <> LumiMysql_DONE do
      begin
        if LRC <> LumiMysql_ROW then
        begin
          Result.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
          Result.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
          Break;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiMysql_ColumnIsNull(LStmt, I) = 1 then
            LRow[I] := NULL_MARKER
          else
          if LumiMysql_ColumnType(LStmt, I) = LumiMysql_BLOB then
          begin
            { 바이너리 열은 바이트로(파라미터가 없는 조회와 같은 길): 글로만 읽어 AsBytes 가 비거나 틀렸다 }
            var LBlobPtr := LumiMysql_ColumnBlob(LStmt, I);
            var LBlobSize := LumiMysql_ColumnBytes(LStmt, I);
            if (LBlobPtr <> nil) and (LBlobSize > 0) then
            begin
              LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LBlobSize)]);
              var LBlob := Default(TSqlBlobData);
              LBlob.Row := Result.Rows.Count;
              LBlob.Col := I;
              LBlob.Size := LBlobSize;
              LBlob.SourceColumn := LCols[I].Name;
              SetLength(LBlob.Data, LBlobSize);
              Move(LBlobPtr^, LBlob.Data[0], LBlobSize);
              Result.BlobList.Add(LBlob);
            end
            else
              LRow[I] := '(BLOB)';
          end
          else
          begin
            LText := LumiMysql_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;

        Result.Rows.Add(LRow);
        LRC := LumiMysql_Step(LStmt);
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiMysql_AffectedRows(FDatabase.Handle);
      end;
    finally
      LumiMysql_Finalize(LStmt);
    end;
  finally
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { raw 핸들 우회 경로 — DDL 무효화 보장. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
  begin
    FDatabase.InvalidateSchemaCache;
    FBlobColumns.Clear;
  end;
end;

function TMySQLConnection.FetchRows(AStmt: HMySQLStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
var
  LRC: Integer;
  LRow: TArray<string>;
  LText: PWideChar;
  LFetched: Integer;
begin
  Result := False; { HasMore }
  LFetched := 0;

  while True do
  begin
    LRC := LumiMysql_Step(AStmt);
    if LRC = LumiMysql_DONE then
      Break;

    if LRC <> LumiMysql_ROW then
    begin
      AResult.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
      AResult.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
      StatementFailed('', AResult.ErrorMessage);
      Break;
    end;

    SetLength(LRow, AColCount);
    for var I := 0 to AColCount - 1 do
    begin
      var LIsNull := LumiMysql_ColumnIsNull(AStmt, I) <> 0;
      var LIsBlob := False;
      var LBlobPtr: Pointer := nil;
      var LBlobSize := 0;

      LText := nil;
      if not LIsNull then
      begin
        LIsBlob := LumiMysql_ColumnType(AStmt, I) = LumiMysql_BLOB;
        if LIsBlob then
        begin
          LBlobPtr := LumiMysql_ColumnBlob(AStmt, I);
          LBlobSize := LumiMysql_ColumnBytes(AStmt, I);
        end
        else
          LText := LumiMysql_ColumnText(AStmt, I);
      end;

      { 페이징 커서 — rowid 메타 없음, SourceTable/RowKey 비움(기본값). }
      TConnectionCommon.DecodeCell(AResult, LRow[I], I, LIsNull, LIsBlob, LBlobPtr, LBlobSize, LText);
    end;
    AResult.Rows.Add(LRow);

    Inc(LFetched);
    if (AMaxRows > 0) and (LFetched >= AMaxRows) then
    begin
      Result := True; { 아직 더 있을 수 있음 }
      Break;
    end;
  end;
end;

function TMySQLConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
var
  LRC: Integer;
  LSW: TStopwatch;
  LText: PWideChar;
begin
  CloseCursor;
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  try
    try
      LRC := LumiMysql_Prepare(FDatabase.Handle, PWideChar(ASQL), FCursorStmt);
      if LRC <> LumiMysql_OK then
      begin
        Result.ErrorMessage := LumiMysql_GetErrorMessage(FDatabase.Handle);
        Result.SqlState := string(LumiMysql_GetSqlState(FDatabase.Handle));
        FCursorStmt := nil;
        Exit;
      end;

      FCursorColCount := LumiMysql_ColumnCount(FCursorStmt);
      SetLength(FCursorCols, FCursorColCount);
      for var I := 0 to FCursorColCount - 1 do
      begin
        LText := LumiMysql_ColumnName(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].Name := LText
        else
          FCursorCols[I].Name := Format('col%d', [I]);

        LText := LumiMysql_ColumnDeclType(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].DeclType := LText
        else
          FCursorCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(MySQLDll, 'LumiMysql_ColumnDecimals', FCursorStmt, I, FCursorCols[I]);
      end;

      Result.Columns := FCursorCols;
      Result.IsSelect := FCursorColCount > 0;

      { raw 핸들 우회 경로 — DDL 이 페이징 API 로 들어와도 무효화 보장. }
      if TConnectionCommon.IsDDLStatement(ASQL) then
      begin
        FDatabase.InvalidateSchemaCache;
        FBlobColumns.Clear;
      end;

      var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows);
      Result.HasMore := LHasMore;

      if not LHasMore then
      begin
        { 모든 행을 가져옴 — 커서 닫기 }
        LumiMysql_Finalize(FCursorStmt);
        FCursorStmt := nil;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiMysql_AffectedRows(FDatabase.Handle);
      end;
    except
      { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
      CloseCursor;
      FreeAndNil(Result);
      raise;
    end;
  finally
    if Result <> nil then
      Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;
end;

function TMySQLConnection.FetchMore(AMaxRows: Integer): TQueryResult;
var
  LSW: TStopwatch;
begin
  Result := TQueryResult.Create;
  if FCursorStmt = nil then
  begin
    Result.Success := True;
    Result.HasMore := False;
    Exit;
  end;

  LSW := TStopwatch.StartNew;
  Result.Columns := FCursorCols;
  Result.IsSelect := True;

  try
    var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows);
    Result.HasMore := LHasMore;

    { FetchRows 가 Step 오류 시 ErrorMessage 를 설정하므로, 오류를 Success=True 로
      가리지 않도록 가드한다(QueryResultPaged 와 일관). }
    if Result.ErrorMessage = '' then
    begin
      Result.Success := True;
    end;

    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    if not LHasMore then
    begin
      LumiMysql_Finalize(FCursorStmt);
      FCursorStmt := nil;
    end;
  except
    { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
    CloseCursor;
    FreeAndNil(Result);
    raise;
  end;
end;

procedure TMySQLConnection.CloseCursor;
begin
  if FCursorStmt <> nil then
  begin
    LumiMysql_Finalize(FCursorStmt);
    FCursorStmt := nil;
  end;
end;

function TMySQLConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  Result := TConnectionCommon.QueryMultiResult(Self, ASQL);
end;

function TMySQLConnection.DrainServerMessages: string;
var
  LStmt: HMySQLStmt;
  LLevel, LCode, LMsg: string;
begin
  Result := '';
  if (FDatabase = nil) or not FDatabase.Connected then
  begin
    Exit;
  end;

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — SHOW WARNINGS 의 OUT_OF_SYNC 방지 }
  { MySQL/MariaDB 는 직전 statement 의 경고를 SHOW WARNINGS 로 조회.
    Level (Note/Warning/Error), Code (errno), Message 3컬럼.
    호출 후 자동 폐기 (다음 statement 가 새 warnings 로 덮어씀). }
  { TStringBuilder 를 Prepare 보다 먼저 생성 — Prepare 성공과 try 진입 사이에서
    예외가 나면 LStmt 가 finalize 되지 않고 누수된다. }
  var LSB := TStringBuilder.Create;
  try
    if LumiMysql_Prepare(FDatabase.Handle, 'SHOW WARNINGS', LStmt) <> LumiMysql_OK then
      Exit;
    try
      var LFirst := True;
      while LumiMysql_Step(LStmt) = LumiMysql_ROW do
      begin
        LLevel := string(LumiMysql_ColumnText(LStmt, 0));
        LCode  := string(LumiMysql_ColumnText(LStmt, 1));
        LMsg   := string(LumiMysql_ColumnText(LStmt, 2));
        if not LFirst then
          LSB.Append(#10);

        LFirst := False;
        LSB.Append(LLevel).Append(#9).Append(LCode).Append(#9).Append(LMsg);
      end;
      Result := LSB.ToString;
    finally
      LumiMysql_Finalize(LStmt);
    end;
  finally
    LSB.Free;
  end;
end;

function TMySQLConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
begin
  { 진짜 청크 읽기 — MySQL SUBSTRING(col, start, length) 는 1-based. }
  Result := nil;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') or (AOffset < 0) then
    Exit;

  var LRequested := if ASize < 0 then Int64(MaxInt) else ASize;
  var LResult := autofree ReadOfRow(ATable, Format('SUBSTRING(`%0:s`, %1:d, %2:d), LENGTH(`%0:s`), CHARSET(SUBSTRING(`%0:s`, 1, 1))', [AColumn.Replace('`', '``'),
    AOffset + 1, LRequested]), ARowKey, True);
  { 글의 조각도 바이트로 담기므로 문자 집합으로 가른다 }
  Result := TConnectionCommon.PartOfBlob(LResult, AColumn, ARowKey, '', AOffset, ASize, SameText(LResult.Rows[0][2], 'binary'));
end;

function TMySQLConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
begin
  Result := -1;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') then
    Exit;

  var LResult := autofree ReadOfRow(ATable, Format('LENGTH(`%s`)', [AColumn.Replace('`', '``')]), ARowKey, False);
  Result := StrToInt64Def(LResult.Rows[0][0], -1);
end;

{$ENDREGION}

end.
