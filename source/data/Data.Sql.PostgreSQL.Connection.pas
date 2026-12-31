/// <summary>
///   PostgreSQL IDatabaseConnection implementation. Wraps TPgDatabase.
/// </summary>
unit Data.Sql.PostgreSQL.Connection;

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
  Data.Sql.NumberParams,
  Data.Sql.PostgreSQL.Api,
  Data.Sql.PostgreSQL.Database,
  Data.Sql.PostgreSQL.Stores,
  Data.Sql.PostgreSQL.Types;
{$ENDREGION}

resourcestring
  SPgCopyDataSendFailed = 'PG COPY 데이터 전송 실패: %s';
  SPgCopyCompleteFailed = 'PG COPY 완료 실패: %s';

type
  /// <summary>
  ///   PostgreSQL IQueryResult implementation (for simple queries)
  /// </summary>
  TPgQueryResult = class(TBaseQueryResult)
  end;

  /// <summary>
  ///   Marker for bulk COPY support. SCDb.Import etc. detect it with Supports() and call
  ///   LumiPgsql_CopyBegin/Data/End directly.
  /// </summary>
  IPgBulkCopySupport = interface
    ['{B83A4F71-9C0E-4D2C-9EC1-58D6A56F9821}']
    /// <summary>Returns the PostgreSQL connection handle to use for COPY calls.</summary>
    function GetPgHandle: HPgDB;
  end;

  /// <summary>
  ///   PostgreSQL IDatabaseConnection implementation
  /// </summary>
  TPgConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable, IDbInsertReturning, IDbSessionRenewal, IDbClientName, IPgBulkCopySupport, IBulkCopy)
  private
    FDatabase: TPgDatabase;
    { the name SetClientName put aside: what the session had before. Known while FClientNamed }
    FLoginName: string;
    FClientNamed: Boolean;
    FOwnsDatabase: Boolean;
    FInternalQuery: Boolean;  { blocks BLOB lazy injection during the internal SELECT of ReadBlobChunk/GetBlobSize }
    { paging cursor }
    FCursorStmt: HPgStmt;
    FCursorCols: TArray<TResultColumn>;
    FCursorColCount: Integer;
    { IBulkCopy COPY session state }
    FBulkHandle: HPgDB;
    FBulkSb: TStringBuilder;
    FBulkStarted: Boolean;
    { parameter types the server inferred for reading statements (PlanNumbers) }
    FInferred: TInferredTypeCache;
    { Whether to announce numeric parameters as numeric (ANumeric), or send them without type for the server to decide, and that text (ATexts).
      Returns error text for a position where decimals would be lost. }
    function PlanNumbers(const ASQL: string; const AParams: TArray<TParamValue>; out ANumeric: TArray<Boolean>;
      out ATexts: TArray<string>): string;
    function FetchRows(AStmt: HPgStmt; AResult: TQueryResult; AColCount, AMaxRows, AFirstRC: Integer): Boolean;
    procedure BulkAppendField(const AValue: string);
    function  BulkFlushChunk: Boolean;
  protected
    { TBaseConnection hooks — delegation to the typed FDatabase. }
    function  DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); override;
    function DoDatabaseBroken: Boolean; override;
    { Statement execution — the public methods (with tracing) are those of TBaseConnection. }
    /// <summary>Executes SQL and returns column information, rows read as strings and execution status as a result
/// interface.</summary>
    function DoQuery(const ASQL: string): IQueryResult; override;
    /// <summary>Reads the first column of the first row as a 64-bit integer.</summary>
    /// <returns>The value of the first column. 0 if there are no rows or it is NULL; raises if the statement
    /// fails.</returns>
    function DoQueryInt(const ASQL: string): Int64; override;
    /// <summary>Reads the first column of the first row as a string.</summary>
    /// <returns>The value of the first column. An empty string if there are no rows or it is NULL; raises if the
    /// statement fails.</returns>
    function DoQueryStr(const ASQL: string): string; override;
    /// <summary>Closes the open paging cursor, executes SQL and returns columns, all rows and BLOB
/// information.</summary>
    /// <remarks>Warning: in an ordinary query, the bytes of a BLOB exceeding the size limit are not filled into
    /// the result.</remarks>
    function DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    /// <summary>Closes the open paging cursor, binds named parameters, executes SQL and returns the whole
/// result.</summary>
    /// <remarks>If the parameter array is empty, executes with the overload without parameters.</remarks>
    function DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    /// <summary>Closes the existing paging cursor, reads the first page of the SQL and keeps the cursor when the row
/// limit is reached.</summary>
    /// <param name="AMaxRows">Maximum number of rows per page. 0 or less reads all rows.</param>
    /// <remarks>HasMore indicates that the row limit was reached. The next page may be empty.</remarks>
    function DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    { Tracked accurately with LumiPgsql_IsAutoCommit (based on PQtransactionStatus). }
    function InTransaction: Boolean; override;
    { A COMMIT of a failed transaction is answered with the tag ROLLBACK and no error: it is found out before }
    function StatementRefusal(const ASQL: string): string; override;
    function TransactionLost: Boolean; override;
    function TouchesOf(const ASQL: string): TSessionTouches; override;
  public
    { IDbInsertReturning }
    function  ReturnsInserted: Boolean;
    constructor Create(ADatabase: TPgDatabase; AOwnsDatabase: Boolean = False);
    destructor Destroy; override;
    /// <summary>Right before the provider releases the database — closes the cursor and drops the database
/// reference.</summary>
    procedure DetachDatabase;

    /// <summary>Returns the PostgreSQL connection URI.</summary>
    function GetFilePath: string;
    /// <summary>Reads the next page from the open paging cursor and closes the cursor if the row limit is not
/// reached.</summary>
    /// <param name="AMaxRows">Maximum number of rows per page. 0 or less reads all remaining rows.</param>
    /// <returns>The result of the next page. An empty successful result if there is no cursor.</returns>
    function FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>Closes the open paging cursor and releases query resources.</summary>
    procedure CloseCursor; override;
    /// <summary>If the previous user left something in the session, erases it with DISCARD ALL (1 round
/// trip).</summary>
    function RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
    { IDbClientName }
    procedure SetClientName(const AValue: string);
    procedure ResetForReuse; override;
    /// <summary>Executes SQL statement by statement in order and returns up to the first failed result.</summary>
    function QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
    /// <summary>Takes out the PostgreSQL notice messages accumulated in the connection and returns them as
/// strings.</summary>
    function DrainServerMessages: string;
    /// <summary>Reads the requested byte range from the BYTEA column of the row specified by ctid.</summary>
    /// <param name="AOffset">Position to start reading. The position of the first byte is 0.</param>
    /// <param name="ASize">Number of bytes to read. If negative, reads at most MaxInt bytes.</param>
    /// <remarks>When the internal query starts, the open paging cursor is closed.</remarks>
    function ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>Queries the size in bytes of the BYTEA column of the row specified by ctid.</summary>
    /// <returns>The number of bytes of the column. -1 if the length cannot be obtained.</returns>
    /// <remarks>When the internal query starts, the open paging cursor is closed.</remarks>
    function GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>
    ///   Internal PostgreSQL database object (for engine-specific features)
    /// </summary>
    property Database: TPgDatabase read FDatabase;

    { IPgBulkCopySupport }
    /// <summary>Returns the PostgreSQL connection handle of the internal database.</summary>
    function GetPgHandle: HPgDB;

    { IBulkCopy — bulk insert based on PostgreSQL COPY FROM STDIN(text). Encapsulates the libpq COPY protocol inside the
      provider so that the caller (SCDb.Import) is not coupled to Data.Sql.PostgreSQL.Api. }
    /// <summary>Aborts a COPY in progress and starts a text-format COPY FROM STDIN into the given table and
/// columns.</summary>
    /// <returns>True if the server started COPY.</returns>
    function  BulkBegin(const ATableName, AColumnList: string): Boolean;
    /// <summary>Buffers one row into the COPY in progress and sends to the server when the buffer reaches the
/// threshold size.</summary>
    /// <remarks>Warning: an empty string is sent as SQL NULL.</remarks>
    procedure BulkAddRow(const AValues: TArray<string>);
    /// <summary>Sends the rows left in the buffer and completes the COPY.</summary>
    procedure BulkEnd;
    /// <summary>Asks the server to abort the COPY in progress and releases the buffer.</summary>
    procedure BulkAbort;
    /// <summary>Returns True if a COPY input session is in progress on this connection.</summary>
    function  BulkStarted: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  Data.Sql.Numbers,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common,
  System.Utils,
  System.Lang;
{$ENDREGION}

{$REGION 'TPgConnection'}

function TPgConnection.ReturnsInserted: Boolean;
begin
  Result := True;
end;

constructor TPgConnection.Create(ADatabase: TPgDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;

  { FDatabase 는 항상 비-nil 이라는 계약 — Handle 역참조 경로(Query/QueryInt/QueryStr 등)가
    nil 가드 없이 동작하므로 생성 시점에 불변식을 강제한다. }
  Assert(Assigned(ADatabase), 'TPgConnection.Create: ADatabase 는 nil 일 수 없습니다.');
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FInferred := TInferredTypeCache.Create;
end;

procedure TPgConnection.DetachDatabase;
begin
  CloseCursor;
  if FBulkStarted then
  begin
    BulkAbort;
  end;

  if not FOwnsDatabase then
  begin
    FDatabase := nil;
  end;
end;

destructor TPgConnection.Destroy;
begin
  CloseCursor;

  { 진행 중 COPY 세션은 서버측까지 종료 — 단순 버퍼 해제만으로는 서버에 고아
    COPY-IN 세션이 남는다. BulkAbort 가 상태를 정리하고 FBulkSb 도 해제한다. }
  if FBulkStarted then
  begin
    BulkAbort;
  end;

  FreeAndNil(FBulkSb);   { COPY 세션이 예외로 중단된 경우 잔여 버퍼 해제 }
  FInferred.Free;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

function TPgConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TPgConnection.DoDatabaseExecute(const ASQL: string);
begin
  FDatabase.Execute(ASQL);
end;

procedure TPgConnection.DoDatabaseClose;
begin
  { 진행 중 COPY 세션이 있으면 연결을 닫기 전에 정리한다. 정리하지 않으면 이후
    stale FBulkHandle 로 CopyData/CopyEnd 를 호출하는 UAF 가 발생할 수 있다.
    BulkAbort 가 서버측 세션 종료 + FBulkSb 해제 + 상태 리셋을 수행한다. }
  if FBulkStarted then
  begin
    BulkAbort;
    FBulkHandle := nil;   { 닫히는 핸들 무효화 — 이후 재사용 차단 }
  end;

  if FDatabase <> nil then
    FDatabase.Close;
end;

procedure TPgConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  if FDatabase <> nil then
    FDatabase.SetCommandTimeout(ATimeoutMs);
end;

function TPgConnection.DoDatabaseBroken: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Broken;
end;

procedure TPgConnection.DoDatabaseInterrupt;
begin
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Interrupt;
end;

function TPgConnection.InTransaction: Boolean;
begin
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit(False);

  { the server's own word, for a BEGIN the program sent as a statement too }
  case LumiPgsql_TransactionStatus(FDatabase.Handle) of
    PG_TRANSACTION_IDLE:
      Result := False;
    PG_TRANSACTION_OPEN, PG_TRANSACTION_FAILED:
      Result := True;
  else
    { a statement is still running, or the connection is gone }
    Result := FTxDepth > 0;
  end;
end;

{ Called for a COMMIT only }
function TPgConnection.TransactionLost: Boolean;
begin
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit(False);

  { rows still to come: the statement may yet fail, and COMMIT would drop its error with them }
  if LumiPgsql_TransactionStatus(FDatabase.Handle) = PG_TRANSACTION_ACTIVE then
    CloseCursor;

  Result := LumiPgsql_TransactionStatus(FDatabase.Handle) = PG_TRANSACTION_FAILED;
  if Result and (FTxError = '') then
    FTxError := LumiPgsql_GetErrorMessage(FDatabase.Handle);
end;

function TPgConnection.TouchesOf(const ASQL: string): TSessionTouches;
begin
  Result := if stSetting in FSessionTouches then [] else SessionTouchesOf(ASQL, False);
end;

procedure TPgConnection.SetClientName(const AValue: string);
begin
  if (AValue = '') and not FClientNamed then
    Exit;

  { not noted as a statement that leaves something in the session: it is put back here, without a DISCARD ALL }
  if not FClientNamed then
    FLoginName := DoQueryStr('SELECT current_setting(''application_name'')');
  var Name := if AValue = '' then FLoginName else PgClientName(AValue);
  { E'': the same whatever standard_conforming_strings is }
  FDatabase.Execute('SET application_name = E' + QuotedStr(Name.Replace('\', '\\')));
  FClientNamed := AValue <> '';
end;

procedure TPgConnection.ResetForReuse;
begin
  inherited;
  SetClientName('');
end;

function TPgConnection.RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
begin
  ARestore := nil;
  Result := (FSessionTouches <> []) or FDatabase.SchemaChanged;
  AAnswered := Result;
  if not Result then
    Exit;

  { back to what the login gave, the encoding and the schema of the address included. No statement of this driver is
    prepared under a name, so there is none of its own to lose. }
  FDatabase.DiscardSession;
  FInferred.Clear;
end;

function TPgConnection.StatementRefusal(const ASQL: string): string;
begin
  NoteStatement(ASQL);
  { the server itself refuses every statement of a failed transaction, but for the ones that end it }
  Result := '';
  FTxCleaned := False;
  if IsCommitStatement(ASQL) and TransactionLost then
    RaiseNotCommitted;
end;

function TPgConnection.GetFilePath: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.ConnectionURI
  else
    Result := '';
end;

function TPgConnection.DoQuery(const ASQL: string): IQueryResult;
var
  LResult: TPgQueryResult;
  LStmt: HPgStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
begin
  LResult := TPgQueryResult.Create;
  Result := LResult;
  LSW := TStopwatch.StartNew;

  LRC := LumiPgsql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt);
  if LRC <> LumiPgsql_OK then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := string(LumiPgsql_GetErrorMessage(FDatabase.Handle));
    LResult.FErrorCode := LumiPgsql_GetErrorCode(FDatabase.Handle);
    LResult.FSqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  try
    // 주의: 첫 Step 뒤에 컬럼을 읽는다 — 네이티브는 SQL 에 $<숫자> 가 보이면(리터럴·주석 안이라도)
    //   Prepare 에서 실행하지 않고 첫 Step 에서 실행한다. 앞에서 읽으면 컬럼 0개로 굳는다.
    LRC := LumiPgsql_Step(LStmt);

    LColCount := LumiPgsql_ColumnCount(LStmt);
    LResult.FIsSelect := LColCount > 0;
    LResult.FSuccess := True;

    { 컬럼 정보 }
    SetLength(LResult.FColumns, LColCount);
    SetLength(LResult.FColumnKinds, LColCount);
    for var I := 0 to LColCount - 1 do
    begin
      LResult.FColumns[I] := string(LumiPgsql_ColumnName(LStmt, I));
      LResult.FColumnKinds[I] := ckText;
    end;

    { 행 데이터 — LRC 는 직전 Step 의 결과(첫 바퀴는 위의 첫 Step) }
    while True do
    begin
      if LRC = LumiPgsql_DONE then
        Break;

      if LRC <> LumiPgsql_ROW then
      begin
        LResult.FErrorMessage := string(LumiPgsql_GetErrorMessage(FDatabase.Handle));
        LResult.FErrorCode := LumiPgsql_GetErrorCode(FDatabase.Handle);
        LResult.FSqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
        LResult.FSuccess := False;
        Break;
      end;

      var LRow: TArray<string>;
      SetLength(LRow, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        if LumiPgsql_ColumnIsNull(LStmt, I) <> 0 then
          LRow[I] := NULL_MARKER
        else
        begin
          var LColType := LumiPgsql_ColumnType(LStmt, I);
          var LText := LumiPgsql_ColumnText(LStmt, I);
          if LText <> nil then
            LRow[I] := string(LText)
          else
            LRow[I] := '';

          { 컬럼 타입 (첫 행 기준) }
          if LResult.FRows.Count = 0 then
          begin
            case LColType of
              LumiPgsql_INTEGER: LResult.FColumnKinds[I] := ckInteger;
              LumiPgsql_FLOAT:   LResult.FColumnKinds[I] := ckFloat;
              LumiPgsql_BLOB:    LResult.FColumnKinds[I] := ckBlob;
              LumiPgsql_NULL:    LResult.FColumnKinds[I] := ckNull;
            else
              LResult.FColumnKinds[I] := ckText;
            end;
          end;
        end;
      end;

      LResult.FRows.Add(LRow);

      LRC := LumiPgsql_Step(LStmt);
    end;

    LResult.FChanges := LumiPgsql_AffectedRows(FDatabase.Handle);
  finally
    LumiPgsql_Finalize(LStmt);
  end;

  LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;

  { LumiPgsql_Prepare 는 raw 핸들로 동작해 Database.Execute 를 우회하므로 DDL 무효화를
    여기서 보장한다. 성공/실패 무관하게 보수적으로 캐시를 버린다(다른 경로와 동일). }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TPgConnection.DoQueryInt(const ASQL: string): Int64;
var
  LStmt: HPgStmt;
begin
  Result := 0;
  if LumiPgsql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiPgsql_OK then
    TConnectionCommon.QueryFailed(LumiPgsql_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiPgsql_Step(LStmt);
    if LStep = LumiPgsql_ROW then
      Result := LumiPgsql_ColumnInt64(LStmt, 0)
    else
    if LStep <> LumiPgsql_DONE then
      TConnectionCommon.QueryFailed(LumiPgsql_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiPgsql_Finalize(LStmt);
  end;
end;

function TPgConnection.DoQueryStr(const ASQL: string): string;
var
  LStmt: HPgStmt;
begin
  Result := '';
  if LumiPgsql_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiPgsql_OK then
    TConnectionCommon.QueryFailed(LumiPgsql_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiPgsql_Step(LStmt);
    if LStep = LumiPgsql_ROW then
    begin
      var LText := LumiPgsql_ColumnText(LStmt, 0);
      if LText <> nil then
        Result := string(LText);
    end
    else
    if LStep <> LumiPgsql_DONE then
      TConnectionCommon.QueryFailed(LumiPgsql_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiPgsql_Finalize(LStmt);
  end;
end;

function TPgConnection.DoQueryResult(const ASQL: string): TQueryResult;
var
  LStmt: HPgStmt;
  LRC: Integer;
  LSW: TStopwatch;
  LColCount: Integer;
  LRow: TArray<string>;
  LText: PWideChar;
  LSourceTable, LFinalSQL: string;
  LRowIdColIdx: Integer;
begin
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  { BLOB Lazy — 단일 테이블 SELECT 면 ctid 컬럼 자동 부가.
    FInternalQuery(=ReadBlobChunk/GetBlobSize 내부 호출)면 주입 skip — 진짜 청크를 읽어야 한다. }
  LSourceTable := '';
  LRowIdColIdx := -1;
  LFinalSQL := ASQL;
  // 주의: 트랜잭션 안에서는 붙이지 않는다 — 뷰나 GROUP BY 에는 ctid 가 없고, 그 실패 하나가 트랜잭션 전체를 깨서
  //   아래의 폴백도 앞의 변경도 잃는다. 대신 BLOB 을 크기와 상관없이 바로 담는다(나중에 다시 읽을 키가 없다).
  var LKeepsAll := False;
  if not FInternalQuery and IsSingleTableSelect(ASQL, LSourceTable) then
  begin
    LKeepsAll := InTransaction;
    if LKeepsAll then
      LSourceTable := ''
    else
    begin
      { A ctid is the place in one table: the partitions of a table, and those that inherit from it, have rows with the same one.
        The rows of these get no key, and their bytes are kept. So do those of a name that is not the table's own (to_regclass is
        null): it is written in other letters without quotes. }
      var Name := '"' + LSourceTable.Replace('"', '""') + '"';
      LFinalSQL := InjectColumnAfterSelect(ASQL, 'CASE WHEN tableoid = to_regclass(''' + Name.Replace('''', '''''') + ''') THEN ctid END',
        ROWID_HIDDEN_COL);
    end;
  end;

  try
    LRC := LumiPgsql_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
    if LRC <> LumiPgsql_OK then
    begin
      { 변환 SQL Prepare 실패 시 원본으로 폴백 }
      if LFinalSQL <> ASQL then
      begin
        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiPgsql_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
      end;
    end;

    if LRC <> LumiPgsql_OK then
    begin
      Result.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
      Exit;
    end;

    try
      // 주의: 첫 Step 뒤에 컬럼을 읽는다 — 네이티브는 SQL 에 $<숫자> 가 보이면(리터럴·주석 안이라도)
      //   Prepare 에서 실행하지 않고 첫 Step 에서 실행한다. 앞에서 읽으면 컬럼 0개로 굳는다.
      LRC := LumiPgsql_Step(LStmt);

      LColCount := LumiPgsql_ColumnCount(LStmt);

      { 컬럼 정보 수집 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiPgsql_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiPgsql_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(PgSQLDll, 'LumiPgsql_ColumnDecimals', LStmt, I, LCols[I]);
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      { _rowid_ 컬럼 인덱스 추적 — InjectColumnAfterSelect 결과 또는 사용자 SQL 에 있는 경우. }
      { the last one: it stands behind the columns of the statement, which may have one of this name }
      for var I := LColCount - 1 downto 0 do
        if SameText(LCols[I].Name, ROWID_HIDDEN_COL) then
        begin
          LRowIdColIdx := I;
          Break;
        end;

      if LRowIdColIdx < 0 then
        LSourceTable := '';
      var Sources := SourceColumns(ASQL, LCols, LRowIdColIdx, ncLower);

      { 행 데이터 페치 — LRC 는 직전 Step 의 결과(첫 바퀴는 위의 첫 Step) }
      while True do
      begin
        if LRC = LumiPgsql_DONE then
          Break;

        if LRC <> LumiPgsql_ROW then
        begin
          Result.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
          Result.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
          Exit;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiPgsql_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          begin
            var LColType := LumiPgsql_ColumnType(LStmt, I);
            if LColType = LumiPgsql_BLOB then
            begin
              var LBlobPtr := LumiPgsql_ColumnBlob(LStmt, I);
              var LBlobSize := LumiPgsql_ColumnBytes(LStmt, I);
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
                  LText := LumiPgsql_ColumnText(LStmt, LRowIdColIdx);
                  if LText <> nil then
                    LBlob.RowKey := LText;
                end;

                { 내부 SELECT(ReadBlobChunk/GetBlobSize) 는 eager-limit 와 무관하게 항상 전체
                  바이트를 채운다. FInternalQuery 모드에서는 rowid 메타가 없어 lazy
                  재조회가 불가하므로, 5MB 초과 청크/전체읽기에서도 .Data 가 비지
                  않도록 게이트를 우회한다. }
                if FInternalQuery or LKeepsAll or KeepsBlobBytes(LBlobSize, LBlob.RowKey) then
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
              LText := LumiPgsql_ColumnText(LStmt, I);
              if LText <> nil then
                LRow[I] := LText
              else
                LRow[I] := '';
            end;
          end;
        end;

        Result.Rows.Add(LRow);

        LRC := LumiPgsql_Step(LStmt);
      end;

      Result.Changes := LumiPgsql_AffectedRows(FDatabase.Handle);
      Result.Success := True;
    finally
      LumiPgsql_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { LumiPgsql_Prepare 는 raw 핸들로 동작해 Database.Execute 를 우회하므로 DDL 무효화를
    여기서 보장한다. 실패한 statement 도 무효화 — DDL 이 부분 적용된 뒤 에러일 수
    있어 캐시를 보수적으로 버린다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TPgConnection.PlanNumbers(const ASQL: string; const AParams: TArray<TParamValue>; out ANumeric: TArray<Boolean>;
  out ATexts: TArray<string>): string;
const
  NumericOid = 1700;
  Int8Oid = 20;
  Int2Oid = 21;
  Int4Oid = 23;
  TextOids: array[0..3] of Integer = (25, 705, 1042, 1043);
  { arrays of whole numbers }
  Int2ArrayOid = 1005;
  Int4ArrayOid = 1007;
  Int8ArrayOid = 1016;
  RealOid = 700;
  DoubleOid = 701;
  { types made in the database, such as a domain over one of its own }
  FirstOwnOid = 16384;
  { how a statement is refused when the types of its parameters are at fault: ambiguous or undefined operator or
    function, indeterminate or ambiguous parameter, mismatch }
  TypeStates: array[0..4] of string = ('42725', '42883', '42P18', '42P08', '42804');
type
  TReply = (rpInferred, rpRefused, rpUnavailable);
  { what a value ends in: a type that keeps a fraction or refuses it itself, whole numbers, or nobody can tell }
  TColumnKind = (ckOther, ckWhole, ckUnknown);
var
  Numbers: TArray<TDecimalNumber>;
  IsNumber, Asked, Filtered: TArray<Boolean>;
  Places: TArray<TNumberUse>;
  Scan: TNumberUses;
  Count: Integer;
  Remembered: Boolean;

  { asks what the parameters are when the server is told the types given, 0 = to be inferred }
  function Ask(const AStatement: string; const ATold: TArray<Integer>; out ATypes: TArray<Integer>): TReply;
  begin
    SetLength(ATypes, Length(ATold));
    case LumiPgsql_DescribeParams(FDatabase.Handle, PWideChar(AStatement), @ATold[0], Length(ATold), @ATypes[0]) of
      LumiPgsql_OK:
        Result := rpInferred;
      LumiPgsql_ERROR:
        Result := if MatchStr(string(LumiPgsql_GetSqlState(FDatabase.Handle)), TypeStates) then rpRefused else rpUnavailable;
    else
      Result := rpUnavailable;
    end;
  end;

  { asks with the marked parameters told as numeric }
  function Infer(const AStatement: string; const AToldNumeric: TArray<Boolean>; out ATypes: TArray<Integer>): TReply;
  begin
    var Told: TArray<Integer>;
    SetLength(Told, Length(AParams));
    for var I := 0 to High(Told) do
      Told[I] := if AToldNumeric[I] then NumericOid else 0;
    Result := Ask(AStatement, Told, ATypes);
  end;

  { how the statement tells its parameters: as numeric, or not at all }
  function ToldTypes: TArray<Integer>;
  begin
    SetLength(Result, Count);
    for var I := 0 to Count - 1 do
      Result[I] := if ANumeric[I] then NumericOid else 0;
  end;

  function IsWholeType(AType: Integer): Boolean;
  begin
    Result := (AType = Int2Oid) or (AType = Int4Oid) or (AType = Int8Oid);
  end;

  function Fits(const ANumber: TDecimalNumber; AType: Integer): Boolean;
  begin
    var Value: Int64;
    if not TryStrToInt64(WholeText(ANumber), Value) then
      Exit(False);
    Result := (AType = Int8Oid) or ((AType = Int4Oid) and (Value >= Low(Integer)) and (Value <= High(Integer))) or
      ((AType = Int2Oid) and (Value >= Low(SmallInt)) and (Value <= High(SmallInt)));
  end;

  { which parameters are numbers decides what is asked }
  function KeyOf(const AStatement: string; APurpose: Char; const AMarked: TArray<Boolean>): string;
  begin
    Result := AStatement + #0 + APurpose;
    for var I := 0 to High(AMarked) do
      Result := Result + (if AMarked[I] then 'n' else '-');
  end;

  { asks and remembers the answer for a while. What another connection has done to a column since is not in it: Remembered
    tells that such an answer was used, ARemember = False asks anew. }
  function AskOnce(const AStatement: string; const ATold: TArray<Integer>; ARemember: Boolean; out ATypes: TArray<Integer>): TReply;
  begin
    var Key := AStatement + #0't';
    for var Oid in ATold do
      Key := Key + IntToStr(Oid) + ',';
    var Known: TInferredTypes := if ARemember then FInferred.Find(Key) else nil;
    if Known <> nil then
      Remembered := True
    else
    begin
      Known := TInferredTypes.Create;
      Result := Ask(AStatement, ATold, Known.Types);
      if Result = rpUnavailable then
      begin
        Known.Free;
        Exit;
      end;
      Known.Known := Result = rpInferred;
      FInferred.Put(Key, Known);
    end;
    ATypes := Known.Types;
    Result := if Known.Known then rpInferred else rpRefused;
  end;

  { a statement that writes: the server rounds a fraction without a word where it goes into a column of whole numbers as a
    number and not as the text of one. The error text if one of the values marked ends in such a column; of a value that
    comes there through a derived table or WITH, and of a shape that is not understood, if it cannot be told that it does
    not. ACheck: the places the values stand in. }
  function RefusedRounding(AStores: TStatementStores; const ACheck: TArray<TPassedValue>; ARemember: Boolean): string;
  var
    Stored: TArray<TStoredValue>;
    Kinds: TArray<TColumnKind>;
    Oids: TArray<Integer>;
    Asked: TArray<Boolean>;

    { the statement that puts a parameter into each of the columns }
    function Assigning(const AColumns: TArray<TStoredValue>): string;
    begin
      var First: TStoredValue := AColumns[0];
      var Names, Marks: string;
      for var I := 0 to High(AColumns) do
      begin
        var Mark := '$' + IntToStr(I + 1);
        Names := Names + (if I > 0 then ', ' else '') + AColumns[I].Column + (if First.Inserted then '' else ' = ' + Mark);
        Marks := Marks + (if I > 0 then ', ' else '') + Mark;
      end;
      if not First.Inserted then
        Result := 'update ' + First.Table + ' set ' + Names
      else
        Result := 'insert into ' + First.Table + (if First.Column <> '' then ' (' + Names + ')' else '') +
          (if First.Overriding then ' overriding system value' else '') + ' values (' + Marks + ')';
    end;

    { a column of a type made in the database: a domain over whole numbers refuses the text of a fraction where the statement
      is read, before anything runs }
    function KindOfOwn(const AColumn: TStoredValue): TColumnKind;
    const
      Half = '''0.5''';
      { invalid text representation }
      NoSuchValue = '22P02';
    begin
      var Statement: string;
      if not AColumn.Inserted then
        Statement := 'update ' + AColumn.Table + ' set ' + AColumn.Column + ' = ' + Half
      else
      begin
        Statement := 'insert into ' + AColumn.Table + (if AColumn.Column <> '' then ' (' + AColumn.Column + ')' else '') +
          (if AColumn.Overriding then ' overriding system value' else '') + ' values (';
        for var I := 1 to AColumn.Ordinal do
          Statement := Statement + 'null, ';
        Statement := Statement + Half + ')';
      end;

      var Known: TInferredTypes := if ARemember then FInferred.Find(Statement) else nil;
      if Known <> nil then
        Remembered := True
      else
      begin
        var Ignored: TArray<Integer>;
        var Reply := Ask(Statement, [0], Ignored);
        if (Reply <> rpInferred) and (string(LumiPgsql_GetSqlState(FDatabase.Handle)) <> NoSuchValue) then
          Exit(ckUnknown);
        Known := TInferredTypes.Create;
        Known.Known := Reply = rpInferred;
        FInferred.Put(Statement, Known);
      end;
      Result := if Known.Known then ckOther else ckWhole;
    end;

    { the kinds of the columns of one table, all with one question }
    procedure AskTable(AItem: Integer);
    begin
      var Sample: TStoredValue := Stored[AItem];
      var Columns: TArray<TStoredValue> := nil;
      var Places: TArray<Integer>;
      SetLength(Places, Length(Stored));
      for var I := 0 to High(Stored) do
      begin
        Places[I] := -1;
        if not Stored[I].Known or (Stored[I].Table <> Sample.Table) or (Stored[I].Inserted <> Sample.Inserted) or
          (Stored[I].Overriding <> Sample.Overriding) or ((Stored[I].Column = '') <> (Sample.Column = '')) then
          Continue;
        Asked[I] := True;
        if Sample.Column = '' then
        begin
          Places[I] := Stored[I].Ordinal;
          while High(Columns) < Stored[I].Ordinal do
            Columns := Columns + [Sample];
          Continue;
        end;
        for var K := 0 to High(Columns) do
          if Columns[K].Column = Stored[I].Column then
            Places[I] := K;
        if Places[I] < 0 then
        begin
          Places[I] := Length(Columns);
          Columns := Columns + [Stored[I]];
        end;
      end;

      var Told, Types: TArray<Integer>;
      SetLength(Told, Length(Columns));
      if AskOnce(Assigning(Columns), Told, ARemember, Types) <> rpInferred then
        Exit;
      for var I := 0 to High(Stored) do
      begin
        if Places[I] < 0 then
          Continue;
        Oids[I] := Types[Places[I]];
        if IsWholeType(Oids[I]) or (Oids[I] = Int2ArrayOid) or (Oids[I] = Int4ArrayOid) or (Oids[I] = Int8ArrayOid) then
          Kinds[I] := ckWhole
        else
        if (Oids[I] > 0) and (Oids[I] < FirstOwnOid) then
          Kinds[I] := ckOther
        else
          Kinds[I] := KindOfOwn(Stored[I]);
      end;
    end;

    function KindOf(AStart: Integer): TColumnKind;
    begin
      Result := ckUnknown;
      for var I := 0 to High(Stored) do
        if Stored[I].Start = AStart then
        begin
          if Stored[I].Known and not Asked[I] then
            AskTable(I);
          Exit(Kinds[I]);
        end;
    end;

    { the statement with money in the place of the sources marked: whether the server takes it, which it does not where
      money would go into a whole number. The columns that are none get a null, so that it says nothing of them. }
    function TakesMoney(const ASources: TArray<TStoredValue>): Boolean;
    begin
      var Text := ASQL;
      { from the last to the first, so that the places before stay right }
      var Limit := MaxInt;
      while True do
      begin
        var Start := 0;
        var Finish := 0;
        var Instead := '';
        for var Source in ASources do
          if (Source.Start < Limit) and (Source.Start > Start) then
          begin
            Start := Source.Start;
            Finish := Source.Finish;
            Instead := AStores.Renamed(Start, 'null::money');
          end;
        for var I := 0 to High(Stored) do
        begin
          if (Kinds[I] <> ckOther) or (Stored[I].Start >= Limit) or (Stored[I].Start <= Start) then
            Continue;
          var Around := False;
          for var Source in ASources do
            Around := Around or ((Source.Start >= Stored[I].Start) and (Source.Start < Stored[I].Finish));
          if Around then
            Continue;
          Start := Stored[I].Start;
          Finish := Stored[I].Finish;
          case Oids[I] of
            NumericOid: Instead := 'null::numeric';
            RealOid: Instead := 'null::real';
            DoubleOid: Instead := 'null::double precision';
          else
            { a text of itself }
            Instead := 'null';
          end;
        end;
        if Start = 0 then
          Break;
        Text := Copy(Text, 1, Start - 1) + Instead + Copy(Text, Finish, MaxInt);
        Limit := Start;
      end;

      { a parameter that went with what was replaced has no type the server could infer }
      var Told := Copy(ToldTypes);
      for var I := 0 to High(Told) do
      begin
        var Mark := '$' + IntToStr(I + 1);
        var Place := Pos(Mark, Text);
        while (Place > 0) and CharInSet((Copy(Text, Place + Length(Mark), 1) + ' ')[1], ['0'..'9']) do
          Place := Pos(Mark, Text, Place + 1);
        if Place = 0 then
          Told[I] := NumericOid;
      end;
      var Ignored: TArray<Integer>;
      Result := AskOnce(Text, Told, ARemember, Ignored) = rpInferred;
    end;

  begin
    Result := '';
    Stored := AStores.Stored;
    SetLength(Kinds, Length(Stored));
    SetLength(Oids, Length(Stored));
    SetLength(Asked, Length(Stored));
    for var I := 0 to High(Kinds) do
      Kinds[I] := ckUnknown;

    var Sources: TArray<TStoredValue> := nil;
    var Suspect := -1;
    for var Passed in ACheck do
    begin
      var Value: TStoredValue;
      var Nested: Boolean;
      case AStores.WayOf(Passed.Position, Value, Nested) of
        vwStored:
          begin
            var Kind := KindOf(Value.Start);
            if Kind = ckWhole then
              Exit(FractionRefusal(AParams[Passed.Parameter].Name, Numbers[Passed.Parameter], 'integer'));
            if (Kind = ckUnknown) and (Suspect < 0) then
              Suspect := Passed.Parameter;
          end;
        vwSource:
          begin
            var Another := True;
            for var Source in Sources do
              Another := Another and (Source.Start <> Value.Start);
            if Another then
              Sources := Sources + [Value];
          end;
      end;
    end;

    if (Suspect < 0) and (Sources <> nil) then
    begin
      { it can only end in a column whose value is more than a constant }
      var Doubtful := False;
      for var I := 0 to High(Stored) do
        if not Stored[I].Constant then
          Doubtful := Doubtful or (KindOf(Stored[I].Start) <> ckOther);
      if Doubtful and not TakesMoney(Sources) then
        for var Passed in ACheck do
        begin
          var Value: TStoredValue;
          var Nested: Boolean;
          if (Suspect < 0) and (AStores.WayOf(Passed.Position, Value, Nested) = vwSource) then
            Suspect := Passed.Parameter;
        end;
    end;
    if Suspect < 0 then
      Exit;

    { nothing is known of the statement: a mistake in it is the server's to tell }
    var Ignored: TArray<Integer>;
    if Ask(ASQL, ToldTypes, Ignored) = rpInferred then
      Result := UnknownTypeRefusal(AParams[Suspect].Name, Numbers[Suspect]);
  end;

  { a statement that writes: the error text if the server would round a fraction in it without a word. A fraction the
    server reads as a text it refuses itself, and what it calculates with one is what the statement asks for.
    AEverywhere: these parameters are checked wherever they stand. }
  function RefusedAsRounded(const AEverywhere: TArray<Boolean>): string;
  begin
    Result := '';
    var Check: TArray<TPassedValue> := nil;
    var Stores: TStatementStores := nil;
    try
      for var Passed in Scan.Passed do
      begin
        if not IsNumber[Passed.Parameter] or not HasFraction(Numbers[Passed.Parameter]) then
          Continue;
        var Needed := ANumeric[Passed.Parameter] or Passed.Signed or AEverywhere[Passed.Parameter];
        if not Needed and (Passed.Calculated or not (Passed.InValue or ContainsText(ASQL, 'select'))) then
          Continue;
        if Stores = nil then
          Stores := TStatementStores.Create(ASQL);
        if not Needed and not Passed.InValue then
        begin
          { select :a union select q, (select :a): the type comes from beside it or from the query around it }
          var Value: TStoredValue;
          var Nested: Boolean;
          Stores.WayOf(Passed.Position, Value, Nested);
          if not Nested and not Stores.Combines then
            Continue;
        end;
        Check := Check + [Passed];
      end;
      if Check = nil then
        Exit;

      Remembered := False;
      Result := RefusedRounding(Stores, Check, True);
      { the column may have become a decimal one since }
      if (Result <> '') and Remembered then
        Result := RefusedRounding(Stores, Check, False);
    finally
      Stores.Free;
    end;
  end;

  { how often a parameter stands in the statement }
  function MarksOf(AParameter: Integer): Integer;
  begin
    Result := 0;
    var Mark := '$' + IntToStr(AParameter + 1);
    var Place := Pos(Mark, ASQL);
    while Place > 0 do
    begin
      if not CharInSet((Copy(ASQL, Place + Length(Mark), 1) + ' ')[1], ['0'..'9']) then
        Inc(Result);
      Place := Pos(Mark, ASQL, Place + 1);
    end;
  end;

  { coalesce(:a, 0), greatest(:a, 0): the number beside it makes the server take a whole number, and refuse a fraction. Where
    all that comes of the value goes into columns that keep a fraction it is told as numeric. Not beside a division, which
    may be one of whole numbers, and not where the value also stands in a cast, a comparison or the like. }
  procedure TellBesideWhole;
  begin
    for var I := 0 to Count - 1 do
    begin
      if ANumeric[I] or not IsNumber[I] or not HasFraction(Numbers[I]) or Places[I].WholeOnly or Places[I].Division then
        Continue;
      var Beside := False;
      var Passings := 0;
      for var Passed in Scan.Passed do
        if Passed.Parameter = I then
        begin
          Beside := Beside or Passed.InValue;
          Inc(Passings);
        end;
      var Types: TArray<Integer>;
      if not Beside or (Passings <> MarksOf(I)) or (AskOnce(ASQL, ToldTypes, True, Types) <> rpInferred) or not IsWholeType(Types[I]) then
        Continue;

      ANumeric[I] := True;
      var Only: TArray<Boolean>;
      SetLength(Only, Count);
      Only[I] := True;
      ANumeric[I] := (RefusedAsRounded(Only) = '') and (AskOnce(ASQL, ToldTypes, True, Types) = rpInferred);
    end;
  end;

  { a statement that writes: the error text if it stores one of the marked values where a fraction would be lost.
    ARemember: what was learnt lately may do for the answer. }
  function RefusedStoring(const AStatement: string; const AMarked: TArray<Boolean>; ARemember: Boolean): string;
  begin
    Result := '';
    var Key := KeyOf(AStatement, 'w', ANumeric);
    var Known: TInferredTypes := if ARemember then FInferred.Find(Key) else nil;
    var WasKnown := Known <> nil;
    if Known = nil then
    begin
      Known := TInferredTypes.Create;
      var Reply := Infer(AStatement, ANumeric, Known.Types);
      if Reply = rpUnavailable then
      begin
        Known.Free;
        Exit;
      end;
      Known.Known := Reply = rpInferred;
      FInferred.Put(Key, Known);
    end;
    if not Known.Known then
      Exit;

    { a domain may be one over whole numbers. Asking may push Known out of the cache: its types are kept here. }
    var Types: TArray<Integer> := Known.Types;
    var Own: TArray<Boolean>;
    SetLength(Own, Count);
    var AnyOwn := False;
    for var I := 0 to High(AParams) do
    begin
      Own[I] := AMarked[I] and not Filtered[I] and HasFraction(Numbers[I]) and (Types[I] >= FirstOwnOid);
      AnyOwn := AnyOwn or Own[I];
    end;
    if AnyOwn then
      Result := RefusedAsRounded(Own);
    if Result <> '' then
      Exit;

    for var I := 0 to High(AParams) do
      if AMarked[I] and not Filtered[I] and IsWholeType(Types[I]) then
      begin
        { the column may have become a decimal one since }
        if WasKnown then
          Exit(RefusedStoring(AStatement, AMarked, False));
        Exit(if HasFraction(Numbers[I]) then FractionRefusal(AParams[I].Name, Numbers[I], 'integer')
          else DivisionRefusal(AParams[I].Name, Numbers[I]));
      end;
  end;

begin
  Result := '';
  Count := Length(AParams);
  SetLength(Numbers, Count);
  SetLength(IsNumber, Count);
  SetLength(Asked, Count);
  SetLength(Filtered, Count);
  SetLength(ANumeric, Count);
  SetLength(ATexts, Count);
  var AnyNumber := False;
  for var I := 0 to Count - 1 do
  begin
    IsNumber[I] := TryNumberOf(AParams[I], Numbers[I]);
    if IsNumber[I] then
      ATexts[I] := if HasFraction(Numbers[I]) then Numbers[I].Text else WholeText(Numbers[I]);
    AnyNumber := AnyNumber or IsNumber[I];
  end;
  { a whole number too needs its type where a minus stands before it }
  var AnyInteger := False;
  if ASQL.Contains('-') then
    for var Param in AParams do
      AnyInteger := AnyInteger or (Param.Kind = pkInteger);
  if not AnyNumber and not AnyInteger then
    Exit;

  Scan := ScanNumberUses(ASQL, ndPostgres, Count);
  Places := Scan.Places;
  var AnyAsked := False;
  var AnyFiltered := False;
  var AnyStored := False;
  var AnyDivided := False;
  for var I := 0 to Count - 1 do
  begin
    if not Places[I].Found or Places[I].WholeOnly then
      Continue;
    if not IsNumber[I] then
    begin
      if (AParams[I].Kind = pkInteger) and Places[I].Negated and not Places[I].Explicit then
      begin
        ANumeric[I] := True;
        ATexts[I] := IntToStr(AParams[I].IntValue);
      end;
      Continue;
    end;
    if Places[I].Explicit then
      ANumeric[I] := True
    else
    { -$1 has no type the server could tell, and abs($1) would be a double precision, which rounds what has more than 15
      digits; where a fraction would be lost is asked below }
    if not Scan.Reads and (Places[I].Negated or (Places[I].Signed and not Places[I].Compare and (Places[I].FunctionName = ''))) then
      ANumeric[I] := True
    else
    begin
      { a statement that writes: the server itself refuses a fraction where it takes a whole number, except that a
        division of whole numbers drops one. In a transaction its refusal would undo the whole of it: asked first.
        What WHERE compares is not stored and goes by the rules of reading. }
      Filtered[I] := not Scan.Reads and Places[I].Filter and Places[I].Compare and (Places[I].FunctionName = '');
      Asked[I] := Scan.Reads or Places[I].Division or (HasFraction(Numbers[I]) and (Filtered[I] or InTransaction));
      AnyAsked := AnyAsked or Asked[I];
      AnyFiltered := AnyFiltered or (Asked[I] and Filtered[I]);
      AnyStored := AnyStored or (Asked[I] and not Filtered[I]);
      AnyDivided := AnyDivided or (Places[I].Division and not Filtered[I]);
    end;
  end;
  if not Scan.Reads then
  begin
    var None: TArray<Boolean>;
    SetLength(None, Count);
    Result := RefusedAsRounded(None);
    if Result = '' then
      TellBesideWhole;
  end;
  if (Result <> '') or not AnyAsked then
    Exit;

  var Types: TArray<Integer>;
  if not Scan.Reads then
  begin
    { a division that became one of whole numbers would lose its fraction unseen: always asked anew }
    if AnyStored then
      Result := RefusedStoring(ASQL, Asked, not AnyDivided);
    if (Result <> '') or not AnyFiltered then
      Exit;
    Asked := Copy(Filtered);
    for var I := 0 to Count - 1 do
      Asked[I] := Asked[I] and (HasFraction(Numbers[I]) or Places[I].Division);
  end;

  var Key := KeyOf(ASQL, 'r', Asked);
  var Known := FInferred.Find(Key);
  if Known = nil then
  begin
    var Told := Copy(ANumeric);
    var Reply := Infer(ASQL, Told, Types);
    if Reply = rpRefused then
    begin
      { :a + :b, or a bare :a: those are told as numeric, and what stands in a comparison is still asked }
      for var I := 0 to Count - 1 do
        Told[I] := Told[I] or (Asked[I] and (not Places[I].Compare or Places[I].Arithmetic or Places[I].InValue));
      Reply := Infer(ASQL, Told, Types);
    end;
    if Reply = rpUnavailable then
      Exit;

    Known := TInferredTypes.Create;
    Known.Known := Reply = rpInferred;
    Known.Types := Types;
    SetLength(Known.AcceptsNumeric, Count);
    for var I := 0 to Count - 1 do
      if Asked[I] and (Told[I] or not Known.Known) then
        Known.AcceptsNumeric[I] := 3;
    FInferred.Put(Key, Known);
  end;

  { what would lose something, or has no type of its own, goes as numeric if the statement takes it }
  var Wanted := Copy(ANumeric);
  var Untried := 0;
  for var I := 0 to Count - 1 do
  begin
    if not Asked[I] then
      Continue;

    var Fraction := HasFraction(Numbers[I]);
    if Known.Known and IsWholeType(Known.Types[I]) and (Places[I].FunctionName <> '') then
    begin
      if Fraction then
        Exit(FractionRefusal(AParams[I].Name, Numbers[I], 'integer, an argument of ' + Places[I].FunctionName.ToLower));
      if Places[I].Division then
        Exit(DivisionRefusal(AParams[I].Name, Numbers[I]));
      Continue;
    end;

    if Known.AcceptsNumeric[I] = 3 then
      Wanted[I] := True
    else
    if IsWholeType(Known.Types[I]) then
      { a comparison with a whole number stays one: the index of an integer column is used }
      Wanted[I] := Fraction or not Places[I].Compare or Places[I].Division or not Fits(Numbers[I], Known.Types[I])
    else
    begin
      Wanted[I] := False;
      for var Oid in TextOids do
        Wanted[I] := Wanted[I] or ((Known.Types[I] = Oid) and (Places[I].FunctionName = ''));
    end;
    if Wanted[I] and (Known.AcceptsNumeric[I] = 0) then
      Inc(Untried);
  end;

  if Untried > 0 then
  begin
    var Trial := Copy(ANumeric);
    for var I := 0 to Count - 1 do
      Trial[I] := Trial[I] or (Wanted[I] and (Known.AcceptsNumeric[I] <> 2));
    var Reply := Infer(ASQL, Trial, Types);
    if Reply = rpUnavailable then
      Exit;
    for var I := 0 to Count - 1 do
    begin
      if not Wanted[I] or not Asked[I] or (Known.AcceptsNumeric[I] <> 0) then
        Continue;
      if (Reply = rpRefused) and (Untried > 1) then
      begin
        { one of them is at fault: each on its own }
        Trial := Copy(ANumeric);
        for var K := 0 to Count - 1 do
          Trial[K] := Trial[K] or (Asked[K] and (Known.AcceptsNumeric[K] in [1, 3]));
        Trial[I] := True;
        var Single := Infer(ASQL, Trial, Types);
        if Single = rpUnavailable then
          Exit;
        Known.AcceptsNumeric[I] := if Single = rpInferred then 1 else 2;
      end
      else
        Known.AcceptsNumeric[I] := if Reply = rpInferred then 1 else 2;
    end;
  end;

  for var I := 0 to Count - 1 do
  begin
    if not Wanted[I] or not Asked[I] then
      Continue;
    if Known.AcceptsNumeric[I] <> 2 then
      ANumeric[I] := True
    else
    if IsWholeType(Known.Types[I]) then
    begin
      if HasFraction(Numbers[I]) then
        Exit(FractionRefusal(AParams[I].Name, Numbers[I], 'integer'));
      if Places[I].Division then
        Exit(DivisionRefusal(AParams[I].Name, Numbers[I]));
    end;
  end;
end;

function TPgConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
var
  LStmt: HPgStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
  LRow: TArray<string>;
  LText: PWideChar;
begin
  if Length(AParams) = 0 then
    Exit(DoQueryResult(ASQL));

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }

  { :name → $1, $2, ... 치환 — 토크나이저로 문자열 리터럴/주석 보호. }
  var LSQL := TConnectionCommon.ReplaceNamedParams(ASQL, AParams,
    function(AIdx: Integer): string
    begin
      Result := '$' + IntToStr(AIdx);
    end);

  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  try
    var LNumeric: TArray<Boolean>;
    var LTexts: TArray<string>;
    var LRefusal := PlanNumbers(LSQL, AParams, LNumeric, LTexts);
    if LRefusal <> '' then
    begin
      Result.ErrorMessage := LRefusal;
      Exit;
    end;

    LRC := LumiPgsql_Prepare(FDatabase.Handle, PWideChar(LSQL), LStmt);
    if LRC <> LumiPgsql_OK then
    begin
      Result.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
      Exit;
    end;

    try
      { 파라미터 바인딩 — Kind 별 디스패치 (공통 헬퍼). }
      TConnectionCommon.BindParams(AParams,
        procedure(AIdx: Integer)
        begin
          LumiPgsql_BindNull(LStmt, AIdx);
        end,
        procedure(AIdx: Integer; AValue: Int64)
        begin
          if LNumeric[AIdx - 1] then
            LumiPgsql_BindNumeric(LStmt, AIdx, PWideChar(LTexts[AIdx - 1]))
          else
            LumiPgsql_BindInt64(LStmt, AIdx, AValue);
        end,
        procedure(AIdx: Integer; AValue: Double)
        begin
          if LTexts[AIdx - 1] = '' then
            LumiPgsql_BindDouble(LStmt, AIdx, AValue)
          else
          if LNumeric[AIdx - 1] then
            LumiPgsql_BindNumeric(LStmt, AIdx, PWideChar(LTexts[AIdx - 1]))
          else
            LumiPgsql_BindText(LStmt, AIdx, PWideChar(LTexts[AIdx - 1]));
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          if LNumeric[AIdx - 1] then
            LumiPgsql_BindNumeric(LStmt, AIdx, PWideChar(AValue))
          else
          if LTexts[AIdx - 1] <> '' then
            LumiPgsql_BindText(LStmt, AIdx, PWideChar(LTexts[AIdx - 1]))
          else
            LumiPgsql_BindText(LStmt, AIdx, PWideChar(AValue));
        end,
        procedure(AIdx: Integer; AData: TBytes)
        begin
          LumiPgsql_BindBlob(LStmt, AIdx, @AData[0], Length(AData));
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          LumiPgsql_BindText(LStmt, AIdx, PWideChar(AValue));
        end);

      // 주의: 첫 Step 이 컬럼을 읽기보다 먼저다. 네이티브는 $N 문장을 Prepare 에서 실행하지 않고
      //   (deferred) 첫 LumiPgsql_Step 에서 PQsendQueryParams 로 실행하며 그때 컬럼 메타를 채운다.
      //   먼저 읽으면 0 이 굳어 「성공·행 수는 맞음·컬럼 0개·빈 행」이 조용히 나온다.
      //   0행 SELECT 도 첫 Step 이 PGRES_TUPLES_OK 로 메타를 채운 뒤 DONE 을 돌려준다.
      LRC := LumiPgsql_Step(LStmt);

      LColCount := LumiPgsql_ColumnCount(LStmt);

      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiPgsql_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiPgsql_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(PgSQLDll, 'LumiPgsql_ColumnDecimals', LStmt, I, LCols[I]);
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      while LRC = LumiPgsql_ROW do
      begin
        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiPgsql_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          if LumiPgsql_ColumnType(LStmt, I) = LumiPgsql_BLOB then
          begin
            { 바이너리 열은 바이트로(파라미터가 없는 조회와 같은 길): 글로만 읽어 AsBytes 가 비거나 틀렸다 }
            var LBlobPtr := LumiPgsql_ColumnBlob(LStmt, I);
            var LBlobSize := LumiPgsql_ColumnBytes(LStmt, I);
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
            LText := LumiPgsql_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;
        Result.Rows.Add(LRow);

        LRC := LumiPgsql_Step(LStmt);
      end;

      if LRC <> LumiPgsql_DONE then
      begin
        Result.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
        Result.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
        { invalid text representation }
        if Result.SqlState = '22P02' then
          Result.ErrorMessage := ExplainFractionError(Result.ErrorMessage, '"', AParams);
        { 추론한 타입이 낡았을 수 있다(다른 연결이 열을 바꿈) }
        FInferred.Clear;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiPgsql_AffectedRows(FDatabase.Handle);
      end;
    finally
      LumiPgsql_Finalize(LStmt);
    end;
  finally
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { raw 핸들 우회 경로 — DDL 무효화 보장. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TPgConnection.FetchRows(AStmt: HPgStmt; AResult: TQueryResult; AColCount, AMaxRows, AFirstRC: Integer): Boolean;
var
  LRC: Integer;
  LRow: TArray<string>;
  LText: PWideChar;
  LFetched: Integer;
begin
  Result := False; { HasMore }
  LFetched := 0;

  // AFirstRC 는 호출측이 이미 부른 Step 의 결과다 — 그 행을 버리지 않고 첫 행으로 쓴다.
  LRC := AFirstRC;
  while True do
  begin
    if LRC = LumiPgsql_DONE then
      Break;

    if LRC <> LumiPgsql_ROW then
    begin
      AResult.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
      AResult.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
      Break;
    end;

    SetLength(LRow, AColCount);
    for var I := 0 to AColCount - 1 do
    begin
      var LIsNull := LumiPgsql_ColumnIsNull(AStmt, I) <> 0;
      var LIsBlob := False;
      var LBlobPtr: Pointer := nil;
      var LBlobSize := 0;
      LText := nil;
      if not LIsNull then
      begin
        LIsBlob := LumiPgsql_ColumnType(AStmt, I) = LumiPgsql_BLOB;
        if LIsBlob then
        begin
          LBlobPtr := LumiPgsql_ColumnBlob(AStmt, I);
          LBlobSize := LumiPgsql_ColumnBytes(AStmt, I);
        end
        else
          LText := LumiPgsql_ColumnText(AStmt, I);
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

    LRC := LumiPgsql_Step(AStmt);
  end;
end;

function TPgConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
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
      LRC := LumiPgsql_Prepare(FDatabase.Handle, PWideChar(ASQL), FCursorStmt);
      if LRC <> LumiPgsql_OK then
      begin
        Result.ErrorMessage := LumiPgsql_GetErrorMessage(FDatabase.Handle);
        Result.SqlState := string(LumiPgsql_GetSqlState(FDatabase.Handle));
        FCursorStmt := nil;
        Exit;
      end;

      // 주의: 첫 Step 뒤에 컬럼을 읽는다 — 네이티브는 SQL 에 $<숫자> 가 보이면(리터럴·주석 안이라도)
      //   Prepare 에서 실행하지 않고 첫 Step 에서 실행한다. 그 행은 FetchRows 가 첫 행으로 쓴다.
      var LFirstRC := LumiPgsql_Step(FCursorStmt);

      FCursorColCount := LumiPgsql_ColumnCount(FCursorStmt);
      SetLength(FCursorCols, FCursorColCount);
      for var I := 0 to FCursorColCount - 1 do
      begin
        LText := LumiPgsql_ColumnName(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].Name := LText
        else
          FCursorCols[I].Name := Format('col%d', [I]);

        LText := LumiPgsql_ColumnDeclType(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].DeclType := LText
        else
          FCursorCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(PgSQLDll, 'LumiPgsql_ColumnDecimals', FCursorStmt, I, FCursorCols[I]);
      end;
      Result.Columns := FCursorCols;
      Result.IsSelect := FCursorColCount > 0;

      { raw 핸들 우회 경로 — DDL 이 페이징 API 로 들어와도 무효화 보장. }
      if TConnectionCommon.IsDDLStatement(ASQL) then
        FDatabase.InvalidateSchemaCache;

      var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows, LFirstRC);
      Result.HasMore := LHasMore;

      if not LHasMore then
      begin
        LumiPgsql_Finalize(FCursorStmt);
        FCursorStmt := nil;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiPgsql_AffectedRows(FDatabase.Handle);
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

function TPgConnection.FetchMore(AMaxRows: Integer): TQueryResult;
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
    var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows, LumiPgsql_Step(FCursorStmt));
    Result.HasMore := LHasMore;

    { FetchRows 가 페치 도중 오류를 만나면 ErrorMessage 만 채우고 반환하므로,
      QueryResultPaged 와 동일하게 오류 유무로 Success 를 가드한다 —
      무조건 True 로 두면 Step 오류가 조용히 마스킹된다. }
    if Result.ErrorMessage = '' then
    begin
      Result.Success := True;
    end;

    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    if not LHasMore then
    begin
      LumiPgsql_Finalize(FCursorStmt);
      FCursorStmt := nil;
    end;
  except
    { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
    CloseCursor;
    FreeAndNil(Result);
    raise;
  end;
end;

procedure TPgConnection.CloseCursor;
begin
  if FCursorStmt <> nil then
  begin
    LumiPgsql_Finalize(FCursorStmt);
    FCursorStmt := nil;
  end;
end;

function TPgConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  Result := TConnectionCommon.QueryMultiResult(Self, ASQL);
end;

function TPgConnection.DrainServerMessages: string;
var
  LBuf: array[0..16383] of WideChar;
begin
  Result := '';

  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    Exit;
  end;

  { lumipgsql.dll 가 LumiPgsql_DrainNotices export 시 활성화. 미빌드 DLL 인 경우
    delayed external 호출 실패를 try/except 로 보호. }
  try
    { 반환된 글자 수만큼만 정확히 변환 — 널 종료/잔여 쓰레기 문자에 의존하지 않는다.
      DLL 이 버퍼 크기를 초과해 보고해도 Length(LBuf) 로 clamp. }
    var LLen := LumiPgsql_DrainNotices(FDatabase.Handle, @LBuf[0], Length(LBuf));
    if LLen > 0 then
    begin
      if LLen > Length(LBuf) then
        LLen := Length(LBuf);

      SetString(Result, PWideChar(@LBuf[0]), LLen);
    end;
  except
    on E: Exception do
    begin
      Result := '';
      ODS('[PG] DrainServerMessages skipped: %s', [E.Message]);
    end;
  end;
end;

{ 행의 자리는 ctid 의 꼴 (블록,번호) 이다. PK 열은 추론하지 않는다(ATable 에 스키마가 붙으면 맞지 않는다).
  보안 불변식: 숫자만 SQL 에 직접 넣는다 — 이 검사를 약화시키면 안 된다. }
function BuildPgWhere(const ARowKey: string): string;
begin
  var Parts := ARowKey.Trim(['(', ')']).Split([',']);
  var Block, Item: Int64;
  if (Length(Parts) <> 2) or not TryStrToInt64(Parts[0], Block) or not TryStrToInt64(Parts[1], Item) or
    (ARowKey <> Format('(%d,%d)', [Block, Item])) then
    TConnectionCommon.UnknownRowKey(ARowKey);
  Result := Format('ctid = ''%s''::tid', [ARowKey]);
end;

function TPgConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string;  AOffset, ASize: Int64): TBytes;
const
  { a little less than the 1 GB of the largest value }
  NEAR_LARGEST = 1073741000;
var
  LSql: string;
  LResult: TQueryResult;
begin
  { 진짜 청크 읽기 — PG substring(col from start for length) 는 1-based.
    BYTEA 컬럼 가정. Large Object (lo_*) 는 별도 — 미지원. }
  Result := nil;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') or (AOffset < 0) then
    Exit;

  { 식별자에 `"` 포함 시 `""` 로 escape — defense in depth. }
  var Column := AColumn.Replace('"', '""');
  { 시작은 int4 다. bytea 는 1 GB 가 한도라 여기서 줄여도 잃는 바이트가 없다. }
  var Start := Min(AOffset, MaxInt - 1) + 1;
  { 주의: 12 는 압축된 값을 시작+길이까지 풀 자리를 잡아, 그것이 1 GB 에 이르면 길이가 0 이어도 "invalid memory alloc request size" 다.
    그런 자리까지 청하면 어차피 끝까지다. }
  var ToEnd := (ASize < 0) or (ASize >= NEAR_LARGEST - AOffset);
  var Count := if ToEnd then '' else Format(' FOR %d', [ASize]);
  LSql := Format('SELECT substring("%s" FROM %d%s), octet_length("%s") FROM ONLY "%s" WHERE %s',
    [Column, Start, Count, Column, ATable.Replace('"', '""'), BuildPgWhere(ARowKey)]);

  { 내부 SELECT — BLOB lazy 주입 차단(재귀/빈 데이터 방지). }
  FInternalQuery := True;
  try
    LResult := QueryResult(LSql);
  finally
    FInternalQuery := False;
  end;

  try
    Result := TConnectionCommon.PartOfBlob(LResult, AColumn, ARowKey, LSql, AOffset, if ToEnd then -1 else ASize,
      LResult.Success and (LResult.Columns[0].DeclType = 'BYTEA'));
    if (ASize >= 0) and (Length(Result) > ASize) then
      SetLength(Result, ASize);
  finally
    LResult.Free;
  end;
end;

function TPgConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
var
  LSql: string;
  LResult: TQueryResult;
begin
  Result := -1;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') then
    Exit;

  LSql := Format('SELECT octet_length("%s") FROM ONLY "%s" WHERE %s',
    [StringReplace(AColumn, '"', '""', [rfReplaceAll]),
     StringReplace(ATable, '"', '""', [rfReplaceAll]),
     BuildPgWhere(ARowKey)]);

  { 내부 SELECT — BLOB lazy 주입 차단. }
  FInternalQuery := True;
  try
    LResult := QueryResult(LSql);
  finally
    FInternalQuery := False;
  end;

  try
    TConnectionCommon.CheckBlobRow(LResult, ARowKey, LSql);
    Result := StrToInt64Def(LResult.Rows[0][0], -1);
  finally
    LResult.Free;
  end;
end;

function TPgConnection.GetPgHandle: HPgDB;
begin
  if FDatabase <> nil then
    Result := FDatabase.Handle
  else
    Result := nil;
end;

{ IBulkCopy — PostgreSQL COPY FROM STDIN(text) 캡슐화 }

{ [col] 형태 브래킷 식별자 목록을 PG 큰따옴표 식별자로 변환한다. 각 식별자 내부의
  " 는 "" 로 이중화해 인용 식별자 인젝션을 차단한다(브래킷 밖 콤마·공백은 그대로).
  브래킷이 하나도 없으면 원본을 그대로 반환(호출자가 이미 정규 식별자를 전달한 경우). }
function BuildQuotedColumnList(const AColumnList: string): string;
begin
  if AColumnList.IndexOf('[') < 0 then
  begin
    Exit(AColumnList);
  end;

  var LSb := TStringBuilder.Create;
  try
    var LInIdent := False;
    for var C in AColumnList do
    begin
      case C of
        '[':
          begin
            LInIdent := True;
            LSb.Append('"');
          end;
        ']':
          begin
            LInIdent := False;
            LSb.Append('"');
          end;
        '"':
          begin
            { 식별자 내부의 " 만 "" 로 이중화. 브래킷 밖이면 원문 유지. }
            if LInIdent then
            begin
              LSb.Append('""');
            end
            else
            begin
              LSb.Append('"');
            end;
          end;
      else
        LSb.Append(C);
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

procedure TPgConnection.BulkAppendField(const AValue: string);
begin
  if AValue = '' then
  begin
    FBulkSb.Append('\N');   { text format 의 NULL 표현 }
    Exit;
  end;

  for var C in AValue do
  begin
    case C of
      #9:  FBulkSb.Append('\t');
      #10: FBulkSb.Append('\n');
      #13: FBulkSb.Append('\r');
      '\': FBulkSb.Append('\\');
      else
        FBulkSb.Append(C);
    end;
  end;
end;

function TPgConnection.BulkFlushChunk: Boolean;
begin
  { FBulkStarted 인데 FBulkSb=nil 인 모순 상태 방어 — 전송할 버퍼가 없으면 no-op 성공. }
  if FBulkSb = nil then
  begin
    Exit(True);
  end;

  var LBytes := TEncoding.UTF8.GetBytes(FBulkSb.ToString);
  FBulkSb.Clear;
  if Length(LBytes) = 0 then
  begin
    Exit(True);
  end;

  Result := LumiPgsql_CopyData(FBulkHandle, PAnsiChar(LBytes), Length(LBytes)) = LumiPgsql_OK;
end;

function TPgConnection.BulkBegin(const ATableName, AColumnList: string): Boolean;
begin
  Result := False;

  { 진행 중 세션에서 재진입하면 기존 COPY 세션을 먼저 정리한다 — 정리 없이 새 세션을
    시작하면 서버측에 고아 COPY-IN 이 남는다. }
  if FBulkStarted then
  begin
    BulkAbort;
  end;

  FBulkStarted := False;
  FBulkHandle := GetPgHandle;
  if FBulkHandle = nil then
  begin
    Exit;
  end;

  { [] 브래킷 식별자를 PG 표준 큰따옴표로 변환(각 식별자 내부 " 는 "" 로 이중화). }
  var LCols := BuildQuotedColumnList(AColumnList);
  { 테이블명 내 " 이중화 — 인용 식별자 이스케이프(식별자 인젝션 방지) }
  var LSQL := Format('COPY "%s" (%s) FROM STDIN WITH (FORMAT text)',
    [ATableName.Replace('"', '""', [rfReplaceAll]), LCols]);

  var LRC: Integer;
  try
    LRC := LumiPgsql_CopyBegin(FBulkHandle, PWideChar(LSQL));
  except
    on E: EExternalException do
    begin
      { DLL 미빌드/export 부재(delay-load 실패)만 폴백 — COPY 미시작, 호출자가 INSERT 폴백.
        그 외 예외(프로그래밍 오류 등)는 삼키지 않고 전파한다. }
      ODS('[PG] BulkBegin: LumiPgsql_CopyBegin 사용 불가(%s) — 폴백', [E.Message]);
      Exit;
    end;
  end;

  if LRC <> LumiPgsql_OK then
  begin
    Exit;
  end;

  { CopyBegin 성공 → COPY 진행 중. 이후 실패는 폴백 금지(중복 INSERT 위험) → 예외 raise. }
  FBulkStarted := True;
  if FBulkSb = nil then
  begin
    FBulkSb := TStringBuilder.Create(64 * 1024);
  end
  else
  begin
    FBulkSb.Clear;
  end;

  Result := True;
end;

procedure TPgConnection.BulkAddRow(const AValues: TArray<string>);
begin
  { 미시작/중단 상태에서의 호출 방어 — 유효하지 않은 COPY 세션에 데이터 전송 차단. }
  if not FBulkStarted then
  begin
    Exit;
  end;

  { FBulkStarted 인데 버퍼가 없는 모순 상태 방어 — Append 의 nil 역참조 차단. }
  if FBulkSb = nil then
  begin
    Exit;
  end;

  for var I := 0 to High(AValues) do
  begin
    if I > 0 then
    begin
      FBulkSb.Append(#9);
    end;

    BulkAppendField(AValues[I]);
  end;

  FBulkSb.Append(#10);

  if FBulkSb.Length >= 64 * 1024 then
  begin
    if not BulkFlushChunk then
    begin
      { 에러 메시지를 먼저 확보(CopyEnd 가 상태를 리셋할 수 있음) 후 세션 중단·정리.
        BulkAbort 가 FBulkStarted 를 내리므로 호출자 예외 경로의 BulkAbort 재호출은 no-op. }
      var LErr := string(LumiPgsql_GetErrorMessage(FBulkHandle));
      BulkAbort;
      raise Exception.Create(SRes(@SPgCopyDataSendFailed, [LErr]));
    end;
  end;
end;

procedure TPgConnection.BulkEnd;
begin
  { 미시작/이미 종료 상태에서의 재호출 방어 — 이중 CopyEnd·nil 역참조 차단. }
  if not FBulkStarted then
  begin
    Exit;
  end;

  try
    if not BulkFlushChunk then
    begin
      { 에러 메시지를 CopyEnd 호출 전에 선확보한다 — CopyEnd 가 연결 에러 상태를
        덮어써 실제 실패 원인이 사라질 수 있다. }
      var LErr := string(LumiPgsql_GetErrorMessage(FBulkHandle));
      LumiPgsql_CopyEnd(FBulkHandle, 'aborted');
      raise Exception.Create(SRes(@SPgCopyDataSendFailed, [LErr]));
    end;

    if LumiPgsql_CopyEnd(FBulkHandle, nil) <> LumiPgsql_OK then
    begin
      raise Exception.Create(SRes(@SPgCopyCompleteFailed,
        [string(LumiPgsql_GetErrorMessage(FBulkHandle))]));
    end;
  finally
    FreeAndNil(FBulkSb);
    FBulkStarted := False;
  end;
end;

procedure TPgConnection.BulkAbort;
begin
  { 진행 중 COPY 세션 중단·정리. 미시작/이미 종료·중단된 상태면 no-op —
    BulkAddRow/BulkEnd 내부 실패 경로가 이미 중단·정리한 뒤 raise 하므로 재호출에 안전하다. }
  if not FBulkStarted then
  begin
    Exit;
  end;

  { 핸들이 이미 무효(연결 Close 등)면 서버 호출 없이 상태만 리셋한다(no-op). }
  if FBulkHandle <> nil then
  begin
    LumiPgsql_CopyEnd(FBulkHandle, 'aborted');   { 결과 무시 — 이미 실패 경로, 서버측 세션 정리 시도만 }
  end;

  FreeAndNil(FBulkSb);
  FBulkStarted := False;
end;

function TPgConnection.BulkStarted: Boolean;
begin
  Result := FBulkStarted;
end;

{$ENDREGION}

var
  PostgreSQLConnectionTexts: array[0..1] of TResStringItem;

initialization
  PostgreSQLConnectionTexts[0].Res := @SPgCopyDataSendFailed; PostgreSQLConnectionTexts[0].Name := 'SPgCopyDataSendFailed';
  PostgreSQLConnectionTexts[1].Res := @SPgCopyCompleteFailed; PostgreSQLConnectionTexts[1].Name := 'SPgCopyCompleteFailed';
  RegisterLangStrings('Data.Sql.PostgreSQL.Connection', PostgreSQLConnectionTexts);

finalization
  UnregisterLangStrings(PostgreSQLConnectionTexts);

end.
