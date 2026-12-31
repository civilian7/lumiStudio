/// <summary>
///   ODBC IDatabaseConnection implementation. Wraps TOdbcDatabase.
/// </summary>
unit Data.Sql.Odbc.Connection;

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
  Data.Sql.Odbc.Api,
  Data.Sql.Odbc.Database,
  Data.Sql.Odbc.Types;
{$ENDREGION}

type
  /// <summary>
  ///   ODBC IQueryResult implementation (for simple queries)
  /// </summary>
  TOdbcQueryResult = class(TBaseQueryResult)
  end;

  { what a statement is run for: its rows, the number of rows it changes for certain (QueryCounted), neither (RunRowless) }
  TRunWay = (rwRows, rwCounted, rwRowless);

  /// <summary>
  ///   ODBC IDatabaseConnection implementation
  /// </summary>
  TOdbcConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable, IDbSessionRenewal, IDbmsName)
  private
    FDatabase: TOdbcDatabase;
    FOwnsDatabase: Boolean;
    FInternalQuery: Boolean;  { blocks BLOB lazy injection during the internal SELECT of ReadBlobChunk/GetBlobSize }
    { paging cursor }
    FCursorStmt: HOdbcStmt;
    FCursorCols: TArray<TResultColumn>;
    FCursorColCount: Integer;

    { parameter types inferred by SQL Server (PlanNumbers) }
    FInferred: TInferredTypeCache;
    { Decides in what shape to send numeric parameters to SQL Server. Returns error text for a position where decimals would be lost. }
    function PlanNumbers(AStmt: HOdbcStmt; const ASQL: string; const AParams: TArray<TParamValue>;
      out ASending: TArray<TNumberSending>): string;
    function FetchRows(AStmt: HOdbcStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
    { Helper that wraps LumiOdbc_GetSqlState exception-safely. Swallows delayed import failures. }
    function SafeGetSqlState: string;
  protected
    { TBaseConnection hooks — delegation to the typed FDatabase. }
    function  DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); override;
    function DoDatabaseBroken: Boolean; override;
    { Statement execution — the public methods (with tracing) are those of TBaseConnection. }
    /// <summary>Executes SQL and returns an IQueryResult holding row values as strings.</summary>
    function  DoQuery(const ASQL: string): IQueryResult; override;
    /// <summary>Returns the first column of the first row as a 64-bit integer.</summary>
    /// <remarks>0 if there are no rows or it is NULL. Raises if not connected or the statement fails.</remarks>
    function  DoQueryInt(const ASQL: string): Int64; override;
    /// <summary>Returns the first column of the first row as a string.</summary>
    /// <remarks>An empty string if there are no rows or it is NULL. Raises if not connected or the statement
    /// fails.</remarks>
    function  DoQueryStr(const ASQL: string): string; override;
    /// <summary>Executes SQL and returns column information, rows and BLOB data in a TQueryResult.</summary>
    function  DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    /// <summary>Binds the named SQL parameters in order of appearance, executes and returns a
/// TQueryResult.</summary>
    function  DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    { SQL Server hides the count of a statement after SET NOCOUNT ON, and a trigger may tell counts of its own before it:
      @@ROWCOUNT is asked for along with the statement }
    function  DoQueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; override;
    function  DoRunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; override;
    function  RunPrepared(const ASQL: string; const AParams: TArray<TParamValue>; AWay: TRunWay): TQueryResult;
    /// <summary>Executes SQL, returns the first page and can keep a cursor for the next fetch.</summary>
    /// <param name="AMaxRows">Maximum number of rows to fetch. 0 or less reads all remaining rows.</param>
    /// <remarks>Warning: when the row count reaches the limit, HasMore is set without checking for a next
    /// row.</remarks>
    function  DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    { SQL Server rolls the whole transaction back on some errors (a conversion, a deadlock, any with XACT_ABORT ON),
      and what follows would be saved statement by statement. }
    procedure StatementFailed(const ASQL, AMessage: string); override;
    procedure StatementDone(const ASQL: string); override;
    function  TransactionLost: Boolean; override;
    function  StatementRefusal(const ASQL: string): string; override;
    function  IsSqlServer: Boolean;
    { IDbmsName }
    function  DbmsName: string;
    { a new transaction in place of one that is gone with nothing in it, or was ended by a statement of the program's:
      from BeginTransaction to Commit the connection stays inside one }
    procedure Reopen;
    { IDbSessionRenewal }
    function RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
  public
    constructor Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean = False);
    destructor Destroy; override;
    /// <summary>Right before the provider releases the database — closes the cursor and drops the database
/// reference.</summary>
    procedure DetachDatabase;

    /// <summary>Returns the ODBC connection URI.</summary>
    function  GetFilePath: string;
    /// <summary>Reads the next page from the open paging cursor. Returns an empty successful result if there is no
/// cursor.</summary>
    /// <param name="AMaxRows">Maximum number of rows to fetch. 0 or less reads all remaining rows.</param>
    /// <remarks>Warning: Success is True even if reading rows fails, so check ErrorMessage.</remarks>
    function  FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>Releases the ODBC statement handle of the open paging cursor.</summary>
    procedure CloseCursor; override;
    /// <summary>Executes SQL statement by statement, returns the results in order, and stops execution after
/// including a failed result.</summary>
    function  QueryMultiResult(const ASQL: string): TArray<TQueryResult>;

    { ODBC specific — it calls LumiOdbc_Begin/Commit/Rollback directly, so the base is overridden. }
    /// <summary>Turns off the ODBC connection's autocommit and raises EOdbcError on failure.</summary>
    procedure BeginTransaction; override;
    /// <summary>Commits the current transaction and tries to restore autocommit.</summary>
    procedure Commit; override;
    /// <summary>Rolls back the current transaction and tries to restore autocommit.</summary>
    procedure Rollback; override;
    { Other databases connected through ODBC use the base's standard statements (SAVEPOINT / ROLLBACK TO SAVEPOINT), and
      SQL Server uses SAVE TRANSACTION / ROLLBACK TRANSACTION name. There is no release statement. }
    procedure BeginSavepoint(const AName: string); override;
    procedure ReleaseSavepoint(const AName: string); override;
    procedure RollbackToSavepoint(const AName: string); override;
    { Tracked accurately with LumiOdbc_IsAutoCommit(SQL_ATTR_AUTOCOMMIT) — the MSSQL provider does the same. }
    /// <summary>Returns True if the ODBC connection's autocommit is off.</summary>
    function  InTransaction: Boolean; override;
    /// <summary>Cleanup right before returning to the pool. On SQL Server, a transaction opened by text (BEGIN
/// TRANSACTION) is also rolled back.</summary>
    procedure ResetForReuse; override;
    /// <summary>Takes out the server information messages accumulated in the ODBC connection.</summary>
    /// <remarks>Warning: the message count returned by the DLL is used as the string length, so messages may be
    /// truncated.</remarks>
    function  DrainServerMessages: string;
    /// <summary>Reads a byte range from the BLOB specified by a SQL Server row locator key.</summary>
    /// <param name="AOffset">0-based byte offset.</param>
    /// <param name="ASize">Number of bytes to read. If negative, reads at most MaxInt bytes.</param>
    function  ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>Returns the length in bytes of the BLOB specified by a SQL Server row locator key.</summary>
    /// <returns>-1 if the length cannot be obtained.</returns>
    function  GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>
    ///   Internal ODBC database object (for engine-specific features)
    /// </summary>
    property Database: TOdbcDatabase read FDatabase;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  Data.Sql.Numbers,
  Data.Sql.Trace,
  System.Lang,
  System.Math,
  System.StrUtils,
  System.RegularExpressions,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common,
  System.Utils;
{$ENDREGION}

{$REGION 'TOdbcConnection'}

{ Whether a statement of SQL Server may end the transaction by a COMMIT of its own: a procedure, or a text with the word
  in it. A plain statement about data or tables cannot. }
function MayCommitItself(const ASQL: string): Boolean;
const
  PlainStarts: array[0..9] of string =
    ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'MERGE', 'WITH', 'CREATE', 'ALTER', 'DROP', 'TRUNCATE');
begin
  var Words := LeadingWords(ASQL, 1);
  Result := (Words = nil) or not MatchStr(Words[0], PlainStarts) or
    TRegEx.IsMatch(ASQL, '\b(EXEC|EXECUTE|COMMIT)\b', [roIgnoreCase]);
end;

{ a deadlock victim, a transaction that cannot be committed, an update conflict under snapshot isolation }
function IsRollbackError(ACode: Integer): Boolean;
begin
  Result := (ACode = 1205) or (ACode = 3930) or (ACode = 3960) or (ACode = 3998);
end;

constructor TOdbcConnection.Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;

  FInferred := TInferredTypeCache.Create;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;

  { 페이징 커서 finalize 콜백 등록 — Database.Close/Destroy 가 네이티브 핸들을
    닫기 전에 CloseCursor 를 호출하도록 해 stale-handle finalize(UAF)를 막는다. }
  if FDatabase <> nil then
    FDatabase.RegisterCursorCloser(CloseCursor);
end;

procedure TOdbcConnection.DetachDatabase;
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

destructor TOdbcConnection.Destroy;
begin
  { Database 보다 먼저 소멸할 수 있으므로(비소유 케이스) 등록 콜백을 먼저 해제해
    dangling method pointer 를 막은 뒤 자체 커서를 정리한다. }
  if FDatabase <> nil then
    FDatabase.UnregisterCursorCloser(CloseCursor);

  CloseCursor;
  if FOwnsDatabase then
    FDatabase.Free;

  FInferred.Free;
  inherited;
end;

function TOdbcConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TOdbcConnection.DoDatabaseExecute(const ASQL: string);
begin
  FDatabase.Execute(ASQL);
end;

procedure TOdbcConnection.DoDatabaseClose;
begin
  if FDatabase <> nil then
    FDatabase.Close;
end;

procedure TOdbcConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  if FDatabase <> nil then
    FDatabase.SetCommandTimeout(ATimeoutMs);
end;

function TOdbcConnection.DoDatabaseBroken: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Broken;
end;

procedure TOdbcConnection.DoDatabaseInterrupt;
begin
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Interrupt;
end;

function TOdbcConnection.DbmsName: string;
type
  TDBMSName = function(ADatabase: HOdbcDB): PWideChar; stdcall;
begin
  Result := '';
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit;

  { a DLL from before this function does not have it }
  var Ask: TDBMSName;
  @Ask := {$IFDEF MSWINDOWS}GetProcAddress(GetModuleHandle(PChar(OdbcDll)), 'LumiOdbc_DbmsName'){$ELSE}nil{$ENDIF};
  if Assigned(Ask) then
    Result := Ask(FDatabase.Handle);
end;

function TOdbcConnection.IsSqlServer: Boolean;
begin
  Result := (FDatabase <> nil) and (FDatabase.Handle <> nil) and (LumiOdbc_IsSqlServer(FDatabase.Handle) <> 0);
end;

procedure TOdbcConnection.Reopen;
begin
  FTxHeld := False;
  if (LumiOdbc_Rollback(FDatabase.Handle) <> LumiOdbc_OK) or (LumiOdbc_Begin(FDatabase.Handle) <> LumiOdbc_OK) then
    raise EOdbcError.Create(LumiOdbc_ERROR, LumiOdbc_GetErrorMessage(FDatabase.Handle));
end;

procedure TOdbcConnection.StatementFailed(const ASQL, AMessage: string);
begin
  inherited;
  if FTxWatched and not FTxLost and IsSqlServer then
  begin
    FTxDoubt := True;
    FTxUnsure := MayCommitItself(ASQL) and
      not IsRollbackError(LumiOdbc_GetErrorCode(FDatabase.Handle));
  end;
end;

procedure TOdbcConnection.StatementDone(const ASQL: string);
begin
  inherited;
  if not FTxWatched or FTxDoubt then
    Exit;

  FTxHeld := True;
  if IsSqlServer and (IsFullRollback(ASQL) or IsCommitStatement(ASQL)) then
    Reopen;
end;

procedure TOdbcConnection.BeginSavepoint(const AName: string);
begin
  if not IsSqlServer then
  begin
    inherited;
    Exit;
  end;

  CheckStatement('SAVE TRANSACTION');
  ExecuteTraced('SAVE TRANSACTION ' + TConnectionCommon.QuoteSavepointName(AName));
end;

procedure TOdbcConnection.ReleaseSavepoint(const AName: string);
begin
  { SQL Server 는 COMMIT 때 함께 푼다 }
  if not IsSqlServer then
    inherited;
end;

procedure TOdbcConnection.RollbackToSavepoint(const AName: string);
begin
  if not IsSqlServer then
  begin
    inherited;
    Exit;
  end;

  CheckStatement('ROLLBACK TRANSACTION TO');
  ExecuteTraced('ROLLBACK TRANSACTION ' + TConnectionCommon.QuoteSavepointName(AName));
end;

function TOdbcConnection.TransactionLost: Boolean;
begin
  if FTxDoubt then
  begin
    { 1 the transaction is open, 0 the failed statement took it with it, -1 it can only be rolled back }
    FTxDoubt := False;
    try
      CloseCursor;
      var LState := DoQueryInt('SELECT XACT_STATE()');
      FTxLost := (LState < 0) or ((LState = 0) and FTxHeld);
      if LState < 0 then
        FTxUnsure := False;
      if LState > 0 then
        { the statements in front of the one that failed, in a batch or a procedure, may have left something in it }
        FTxHeld := True
      else
      if not FTxLost then
        Reopen;
    except
      { no answer: the connection is gone, and its transaction with it }
      FTxLost := True;
    end;
    if not FTxLost then
    begin
      FTxError := '';
      FTxUnsure := False;
    end;
  end;
  Result := inherited;
end;

function TOdbcConnection.StatementRefusal(const ASQL: string): string;
begin
  var LWasLost := FTxWatched and TransactionLost;
  Result := inherited;
  { a ROLLBACK the program sends for a transaction that is gone already: the server would refuse it }
  if LWasLost and not FTxLost then
    Reopen;
end;

function TOdbcConnection.GetFilePath: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.ConnectionURI
  else
    Result := '';
end;

function TOdbcConnection.SafeGetSqlState: string;
begin
  { LumiOdbc_GetSqlState 는 delayed import — 구버전/축소 lumiodbc.dll 에 export 가
    없으면 EExternalException 을 던져 (1) 원래의 prepare/step 에러를 가리고,
    (2) 함수 결과로 만들던 TQueryResult 를 미대입 상태로 누수시킨다.
    try/except 로 감싸 항상 안전한 문자열(또는 '')을 반환한다. }
  try
    Result := string(LumiOdbc_GetSqlState(FDatabase.Handle));
  except
    on E: Exception do
    begin
      Result := '';
      ODS('[ODBC] GetSqlState skipped: %s', [E.Message]);
    end;
  end;
end;

function TOdbcConnection.DoQuery(const ASQL: string): IQueryResult;
var
  LResult: TOdbcQueryResult;
  LStmt: HOdbcStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
begin
  LResult := TOdbcQueryResult.Create;
  Result := LResult;
  LSW := TStopwatch.StartNew;

  if (FDatabase = nil) or not FDatabase.Connected then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := '데이터베이스가 연결되어 있지 않습니다.';
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — 연결 사용 중 오류 방지 }

  LRC := LumiOdbc_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt);
  if LRC <> LumiOdbc_OK then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := string(LumiOdbc_GetErrorMessage(FDatabase.Handle));
    LResult.FErrorCode := LumiOdbc_GetErrorCode(FDatabase.Handle);
    LResult.FSqlState := SafeGetSqlState;
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  try
    LColCount := LumiOdbc_ColumnCount(LStmt);
    LResult.FIsSelect := LColCount > 0;
    LResult.FSuccess := True;

    { 컬럼 정보 }
    SetLength(LResult.FColumns, LColCount);
    SetLength(LResult.FColumnKinds, LColCount);
    for var I := 0 to LColCount - 1 do
    begin
      LResult.FColumns[I] := string(LumiOdbc_ColumnName(LStmt, I));
      LResult.FColumnKinds[I] := ckText;
    end;

    { 행 데이터 }
    while True do
    begin
      LRC := LumiOdbc_Step(LStmt);
      if LRC = LumiOdbc_DONE then
        Break;

      if LRC <> LumiOdbc_ROW then
      begin
        LResult.FErrorMessage := string(LumiOdbc_GetErrorMessage(FDatabase.Handle));
        LResult.FErrorCode := LumiOdbc_GetErrorCode(FDatabase.Handle);
        LResult.FSqlState := SafeGetSqlState;
        LResult.FSuccess := False;
        Break;
      end;

      var LRow: TArray<string>;
      SetLength(LRow, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        if LumiOdbc_ColumnIsNull(LStmt, I) <> 0 then
          LRow[I] := NULL_MARKER
        else
        begin
          var LColType := LumiOdbc_ColumnType(LStmt, I);
          var LText := LumiOdbc_ColumnText(LStmt, I);
          if LText <> nil then
            LRow[I] := string(LText)
          else
            LRow[I] := '';

          { 컬럼 타입 (첫 행 기준) }
          if LResult.FRows.Count = 0 then
          begin
            case LColType of
              LumiOdbc_INTEGER: LResult.FColumnKinds[I] := ckInteger;
              LumiOdbc_FLOAT:   LResult.FColumnKinds[I] := ckFloat;
              LumiOdbc_BLOB:    LResult.FColumnKinds[I] := ckBlob;
              LumiOdbc_NULL:    LResult.FColumnKinds[I] := ckNull;
            else
              LResult.FColumnKinds[I] := ckText;
            end;
          end;
        end;
      end;

      LResult.FRows.Add(LRow);
    end;

    LResult.FChanges := LumiOdbc_AffectedRows(FDatabase.Handle);
  finally
    LumiOdbc_Finalize(LStmt);
  end;

  LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
end;

function TOdbcConnection.DoQueryInt(const ASQL: string): Int64;
var
  LStmt: HOdbcStmt;
begin
  Result := 0;
  if (FDatabase = nil) or not FDatabase.Connected then
    TConnectionCommon.QueryFailed(SRes(@SQueryNotConnected), ASQL);

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — 연결 사용 중 오류 방지 }

  if LumiOdbc_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiOdbc_OK then
    TConnectionCommon.QueryFailed(LumiOdbc_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiOdbc_Step(LStmt);
    if LStep = LumiOdbc_ROW then
      Result := LumiOdbc_ColumnInt64(LStmt, 0)
    else
    if LStep <> LumiOdbc_DONE then
      TConnectionCommon.QueryFailed(LumiOdbc_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiOdbc_Finalize(LStmt);
  end;
end;

function TOdbcConnection.DoQueryStr(const ASQL: string): string;
var
  LStmt: HOdbcStmt;
begin
  Result := '';
  if (FDatabase = nil) or not FDatabase.Connected then
    TConnectionCommon.QueryFailed(SRes(@SQueryNotConnected), ASQL);

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 — 연결 사용 중 오류 방지 }

  if LumiOdbc_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiOdbc_OK then
    TConnectionCommon.QueryFailed(LumiOdbc_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiOdbc_Step(LStmt);
    if LStep = LumiOdbc_ROW then
    begin
      var LText := LumiOdbc_ColumnText(LStmt, 0);
      if LText <> nil then
        Result := string(LText);
    end
    else
    if LStep <> LumiOdbc_DONE then
      TConnectionCommon.QueryFailed(LumiOdbc_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiOdbc_Finalize(LStmt);
  end;
end;

{ %%physloc%% 는 binary(8) 이다 — 결과에서 바이트로 읽어 0x 와 16진 글자 16개로 적는다. }
function PhysicalPlace(AStmt: HOdbcStmt; ACol: Integer): string;
begin
  Result := '';
  if (LumiOdbc_ColumnType(AStmt, ACol) <> LumiOdbc_BLOB) or (LumiOdbc_ColumnBytes(AStmt, ACol) <> SizeOf(Int64)) then
    Exit;
  var Bytes: PByte := LumiOdbc_ColumnBlob(AStmt, ACol);
  if Bytes = nil then
    Exit;

  Result := '0x';
  for var I := 0 to SizeOf(Int64) - 1 do
    Result := Result + IntToHex(Bytes[I], 2);
end;

function TOdbcConnection.DoQueryResult(const ASQL: string): TQueryResult;
var
  LStmt: HOdbcStmt;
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

  { BLOB Lazy — 단일 테이블 SELECT 면 MSSQL %%physloc%% 컬럼 자동 부가.
    %%physloc%% 은 MSSQL 전용 pseudo-column. 다른 ODBC 백엔드는 Prepare 실패 →
    원본 SQL 폴백. 안전. }
  LSourceTable := '';
  LRowIdColIdx := -1;
  LFinalSQL := ASQL;
  // 주의: 트랜잭션 안에서는 붙이지 않는다 — 뷰나 GROUP BY 에서 실패하고, 그 실패가 트랜잭션을 가져갈 수 있다
  //   (XACT_ABORT ON). 대신 BLOB 을 크기와 상관없이 바로 담는다(나중에 다시 읽을 키가 없다).
  var LKeepsAll := False;
  if not FInternalQuery and IsSingleTableSelect(ASQL, LSourceTable) then
  begin
    LKeepsAll := InTransaction;
    if LKeepsAll then
      LSourceTable := ''
    else
      LFinalSQL := InjectColumnAfterSelect(ASQL, '%%physloc%%', ROWID_HIDDEN_COL);
  end;

  try
    LRC := LumiOdbc_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
    if LRC <> LumiOdbc_OK then
    begin
      if LFinalSQL <> ASQL then
      begin
        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiOdbc_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
      end;
    end;

    if LRC <> LumiOdbc_OK then
    begin
      Result.ErrorMessage := LumiOdbc_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := SafeGetSqlState;
      Exit;
    end;

    try
      LColCount := LumiOdbc_ColumnCount(LStmt);

      { 컬럼 정보 수집 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiOdbc_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiOdbc_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(OdbcDll, 'LumiOdbc_ColumnDecimals', LStmt, I, LCols[I]);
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
        LRC := LumiOdbc_Step(LStmt);
        if LRC = LumiOdbc_DONE then
          Break;

        if LRC <> LumiOdbc_ROW then
        begin
          Result.ErrorMessage := LumiOdbc_GetErrorMessage(FDatabase.Handle);
          Result.SqlState := SafeGetSqlState;
          Exit;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiOdbc_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          begin
            var LColType := LumiOdbc_ColumnType(LStmt, I);
            if (I = LRowIdColIdx) and (LSourceTable <> '') then
              LRow[I] := PhysicalPlace(LStmt, I)
            else
            if LColType = LumiOdbc_BLOB then
            begin
              var LBlobPtr := LumiOdbc_ColumnBlob(LStmt, I);
              var LBlobSize := LumiOdbc_ColumnBytes(LStmt, I);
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
                  LBlob.RowKey := PhysicalPlace(LStmt, LRowIdColIdx);
                { 내부 SELECT(ReadBlobChunk) 는 eager-limit 와 무관하게 항상 전체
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
              LText := LumiOdbc_ColumnText(LStmt, I);
              if LText <> nil then
                LRow[I] := LText
              else
                LRow[I] := '';
            end;
          end;
        end;

        Result.Rows.Add(LRow);
      end;

      Result.Changes := LumiOdbc_AffectedRows(FDatabase.Handle);
      Result.Success := True;
    finally
      LumiOdbc_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { LumiOdbc_Prepare 는 raw 핸들로 동작해 Database.Execute 를 우회하므로 DDL 무효화를
    여기서 보장한다. 실패한 statement 도 무효화 — DDL 이 부분 적용된 뒤 에러일 수
    있어 캐시를 보수적으로 버린다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TOdbcConnection.PlanNumbers(AStmt: HOdbcStmt; const ASQL: string; const AParams: TArray<TParamValue>;
  out ASending: TArray<TNumberSending>): string;
const
  { SQL_* }
  BitType = -7;
  { tinyint, bigint, bit, int, smallint }
  WholeTypes: array[0..4] of Integer = (-7, -6, -5, 4, 5);
  { decimal, numeric, float, real, double, and sql_variant, which takes whatever is sent }
  FractionTypes: array[0..5] of Integer = (2, 3, 6, 7, 8, -150);
var
  Numbers: TArray<TDecimalNumber>;
  Asked: TArray<Boolean>;

  function IsOneOf(AType: Integer; const ATypes: array of Integer): Boolean;
  begin
    Result := False;
    for var Candidate in ATypes do
      if Candidate = AType then
        Exit(True);
  end;

  function FitsInt64(const ANumber: TDecimalNumber): Boolean;
  begin
    var Value: Int64;
    Result := TryStrToInt64(WholeText(ANumber), Value);
  end;

begin
  Result := '';
  var Count := Length(AParams);
  SetLength(ASending, Count);
  SetLength(Numbers, Count);
  SetLength(Asked, Count);
  var AnyNumber := False;
  for var I := 0 to Count - 1 do
    AnyNumber := AnyNumber or (AParams[I].Kind = pkFloat);
  if not AnyNumber or (LumiOdbc_IsSqlServer(FDatabase.Handle) = 0) then
    Exit;

  var Scan := ScanNumberUses(ASQL, ndSqlServer, Count);
  var AnyAsked := False;
  { a type remembered from before would let a fraction through if the column has become an integer since }
  var Fresh := False;
  for var I := 0 to Count - 1 do
  begin
    if not TryNumberOf(AParams[I], Numbers[I]) then
      Continue;
    var Place: TNumberUse := Scan.Places[I];
    if Place.WholeOnly then
    begin
      if HasFraction(Numbers[I]) then
        Exit(FractionRefusal(AParams[I].Name, Numbers[I], 'a number of rows'));
      if FitsInt64(Numbers[I]) then
        ASending[I] := nsWhole;
    end
    else
    if Place.Explicit then
      ASending[I] := nsDecimal
    else
    if Place.StoredAsIs then
      { as a text the server converts it to the type of the column, and refuses a fraction for a whole number; as a
        decimal it would cut the fraction off without a word }
      ASending[I] := nsText
    else
    begin
      Asked[I] := True;
      AnyAsked := True;
      Fresh := Fresh or not (Place.Compare or Scan.Reads);
    end;
  end;
  if not AnyAsked then
    Exit;

  var Known: TInferredTypes := if Fresh then nil else FInferred.Find(ASQL);
  if Known = nil then
  begin
    Known := TInferredTypes.Create;
    SetLength(Known.Types, Count);
    Known.Known := LumiOdbc_DescribeParams(AStmt, @Known.Types[0], Count) = LumiOdbc_OK;
    FInferred.Put(ASQL, Known);
    { with XACT_ABORT ON the server may answer the question with an error and take the transaction along: the statement
      must not run outside it }
    if not Known.Known and FTxWatched and IsSqlServer then
    begin
      var WasHeld := FTxHeld;
      StatementFailed(ASQL, LumiOdbc_GetErrorMessage(FDatabase.Handle));
      { the statement itself has not run }
      FTxUnsure := False;
      if TransactionLost then
        Exit(StatementRefusal(ASQL));
      FTxHeld := WasHeld;
    end;
  end;

  { the first fraction sent as a text to a place of unknown type; a whole number sent as a decimal to one }
  var UnsureText := -1;
  var WholeAsDecimal := False;
  for var I := 0 to Count - 1 do
  begin
    if not Asked[I] then
      Continue;
    var Place: TNumberUse := Scan.Places[I];
    var Fraction := HasFraction(Numbers[I]);
    { a decimal loses nothing in an expression, only where it is stored or handed to a function }
    var Keeps := Place.Compare or (Scan.Reads and (Place.FunctionName = ''));
    if not Known.Known then
    begin
      { q = coalesce(:a, q), a temporary table: as a text the server takes it for a decimal column and refuses it for a
        whole-number one, where a decimal would lose its fraction without a word. Not where a text would mean something
        else: there a whole number goes as a decimal and a fraction is refused. }
      if not Keeps then
      begin
        if Place.Found and not Place.LosesAsText then
        begin
          ASending[I] := nsText;
          if Fraction and (UnsureText < 0) then
            UnsureText := I;
        end
        else
        if Fraction then
          Exit(UnknownTypeRefusal(AParams[I].Name, Numbers[I]))
        else
          WholeAsDecimal := True;
      end
      else
      { an integer column compared with a decimal is not looked up in its index }
      if Place.Compare and not Place.Arithmetic and not Fraction and FitsInt64(Numbers[I]) then
        ASending[I] := nsWhole;
    end
    else
    if IsOneOf(Known.Types[I], WholeTypes) then
    begin
      if not Keeps and Fraction then
        Exit(FractionRefusal(AParams[I].Name, Numbers[I], if Known.Types[I] = BitType then 'bit' else 'integer'));
      if not Keeps and Place.Division then
        Exit(DivisionRefusal(AParams[I].Name, Numbers[I]));
      { compared with a whole number as one: the index of an integer column is used }
      if not Fraction and FitsInt64(Numbers[I]) and (not Keeps or (Place.Compare and not Place.Division)) then
        ASending[I] := nsWhole;
    end
    else
    if not IsOneOf(Known.Types[I], FractionTypes) then
      { a character column, a date: as a text, which the server converts or refuses }
      ASending[I] := nsText;
  end;

  { coalesce(:a, :b * 2) with 0.5 and 5: the decimal of no fraction digits would round the text beside it }
  if (UnsureText >= 0) and WholeAsDecimal then
    Result := UnknownTypeRefusal(AParams[UnsureText].Name, Numbers[UnsureText]);
end;

function TOdbcConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  if Length(AParams) = 0 then
    Exit(DoQueryResult(ASQL));

  Result := RunPrepared(ASQL, AParams, rwRows);
end;

function TOdbcConnection.DoQueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := if IsSqlServer then RunPrepared(ASQL, AParams, rwCounted) else inherited DoQueryCounted(ASQL, AParams);
end;

function TOdbcConnection.DoRunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := if IsSqlServer then RunPrepared(ASQL, AParams, rwRowless) else inherited DoRunRowless(ASQL, AParams);
end;

function TOdbcConnection.RunPrepared(const ASQL: string; const AParams: TArray<TParamValue>; AWay: TRunWay): TQueryResult;
var
  LStmt: HOdbcStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
  LRow: TArray<string>;
  LText: PWideChar;
begin
  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }

  { :name → ? 치환 — 토크나이저로 문자열 리터럴/주석 보호.
    `?` 는 positional placeholder — LOrdered 가 SQL 출현 순서 바인딩 목록. }
  var LOrdered: TArray<TParamValue>;
  var LSQL := TConnectionCommon.ReplaceNamedParams(ASQL, AParams, LOrdered, LumiOdbc_IsSqlServer(FDatabase.Handle) <> 0);

  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  try
    LRC := if AWay = rwCounted then LumiOdbc_PrepareCounted(FDatabase.Handle, PWideChar(LSQL), LStmt)
      else LumiOdbc_Prepare(FDatabase.Handle, PWideChar(LSQL), LStmt);
    if LRC <> LumiOdbc_OK then
    begin
      Result.ErrorMessage := LumiOdbc_GetErrorMessage(FDatabase.Handle);
      Result.SqlState := SafeGetSqlState;
      Exit;
    end;

    try
      var LSending: TArray<TNumberSending>;
      var LRefusal := PlanNumbers(LStmt, LSQL, LOrdered, LSending);
      if LRefusal <> '' then
      begin
        Result.ErrorMessage := LRefusal;
        Exit;
      end;

      { 글자나 정수로 보낼 숫자면 묶고 True }
      var LBindPlanned: TFunc<Integer, Boolean> :=
        function(AIdx: Integer): Boolean
        begin
          var LNumber: TDecimalNumber;
          if (LSending[AIdx - 1] = nsDecimal) or not TryNumberOf(LOrdered[AIdx - 1], LNumber) then
            Exit(False);
          if LSending[AIdx - 1] = nsWhole then
            LumiOdbc_BindInt64(LStmt, AIdx, StrToInt64(WholeText(LNumber)))
          else
            LumiOdbc_BindText(LStmt, AIdx, PWideChar(if HasFraction(LNumber) then LNumber.Text else WholeText(LNumber)));
          Result := True;
        end;

      { 파라미터 바인딩 — Kind 별 디스패치 (공통 헬퍼). LOrdered = SQL `?` 출현 순서. }
      TConnectionCommon.BindParams(LOrdered,
        procedure(AIdx: Integer)
        begin
          LumiOdbc_BindNull(LStmt, AIdx);
        end,
        procedure(AIdx: Integer; AValue: Int64)
        begin
          LumiOdbc_BindInt64(LStmt, AIdx, AValue);
        end,
        procedure(AIdx: Integer; AValue: Double)
        begin
          // 15 자리 안의 값(사람이 적은 0.7)은 리터럴처럼 decimal 로: decimal 열과 비교할 때 열이 float 로 바뀌지
          //   않는다. 계산으로 나온 값은 float 로 보내야 비트까지 같다.
          if LBindPlanned(AIdx) then
            Exit;
          var LNumber: TDecimalNumber;
          if TryDoubleAsDecimal(AValue, 38, LNumber) then
            LumiOdbc_BindDecimal(LStmt, AIdx, PWideChar(LNumber.Text), LNumber.Precision, LNumber.Scale)
          else
            LumiOdbc_BindDouble(LStmt, AIdx, AValue);
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          if LBindPlanned(AIdx) then
            Exit;
          var LNumber: TDecimalNumber;
          if TryParseDecimal(AValue, LNumber) then
            LumiOdbc_BindDecimal(LStmt, AIdx, PWideChar(LNumber.Text), LNumber.Precision, LNumber.Scale)
          else
            LumiOdbc_BindText(LStmt, AIdx, PWideChar(AValue));
        end,
        procedure(AIdx: Integer; AData: TBytes)
        begin
          LumiOdbc_BindBlob(LStmt, AIdx, @AData[0], Length(AData));
        end,
        procedure(AIdx: Integer; AValue: string)
        begin
          LumiOdbc_BindText(LStmt, AIdx, PWideChar(AValue));
        end);

      // 주의: 첫 Step 이 컬럼을 읽기보다 먼저다. 서버는 파라미터의 타입을 실행할 때 알고 열의 타입을 그때 다시
      //   알린다(select :a + 1 은 준비한 문에서는 정수, 금액을 넣으면 소수). 먼저 읽으면 소수가 정수 필드로 가서
      //   오류 없이 Null 이 됐다. 0행이어도 첫 Step 이 실행을 마친 뒤 DONE 을 돌려준다.
      LRC := if AWay = rwRowless then LumiOdbc_ReadRest(LStmt) else LumiOdbc_Step(LStmt);

      LColCount := LumiOdbc_ColumnCount(LStmt);

      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiOdbc_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiOdbc_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(OdbcDll, 'LumiOdbc_ColumnDecimals', LStmt, I, LCols[I]);
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      while LRC <> LumiOdbc_DONE do
      begin
        if LRC <> LumiOdbc_ROW then
        begin
          Result.ErrorMessage := ExplainFractionError(LumiOdbc_GetErrorMessage(FDatabase.Handle), '''', LOrdered);
          Result.SqlState := SafeGetSqlState;
          { 추론한 타입이 낡았을 수 있다(다른 연결이 열을 바꿈) }
          FInferred.Clear;
          Break;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiOdbc_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          if LumiOdbc_ColumnType(LStmt, I) = LumiOdbc_BLOB then
          begin
            { 바이너리 열은 바이트로: 글로 읽으면 16진 글자가 와서 AsBytes 가 길이도 내용도 틀렸다(파라미터가 없는
              조회와 같은 길) }
            var LBlobPtr := LumiOdbc_ColumnBlob(LStmt, I);
            var LBlobSize := LumiOdbc_ColumnBytes(LStmt, I);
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
            LText := LumiOdbc_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;
        Result.Rows.Add(LRow);
        LRC := LumiOdbc_Step(LStmt);
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiOdbc_AffectedRows(FDatabase.Handle);
        if (AWay = rwCounted) and not IsSingleChange(ASQL) then
        begin
          { a procedure or several statements: @@ROWCOUNT tells of the last one, which may be a SET or a RETURN, and makes
            0 of all. What the server has told in between counts too; when it has told nothing, 0 says nothing }
          var LTold := LumiOdbc_ToldRows(FDatabase.Handle);
          Result.ChangesUnknown := (LTold < 0) and (Result.Changes = 0);
          Result.Changes := Max(LTold, Result.Changes);
        end;
      end;
    finally
      LumiOdbc_Finalize(LStmt);
    end;
  finally
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;

  { raw 핸들 우회 경로 — DDL 무효화 보장. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TOdbcConnection.FetchRows(AStmt: HOdbcStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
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
    LRC := LumiOdbc_Step(AStmt);
    if LRC = LumiOdbc_DONE then
      Break;

    if LRC <> LumiOdbc_ROW then
    begin
      AResult.ErrorMessage := LumiOdbc_GetErrorMessage(FDatabase.Handle);
      AResult.SqlState := SafeGetSqlState;
      StatementFailed('', AResult.ErrorMessage);
      Break;
    end;

    SetLength(LRow, AColCount);
    for var I := 0 to AColCount - 1 do
    begin
      var LIsNull := LumiOdbc_ColumnIsNull(AStmt, I) <> 0;
      var LIsBlob := False;
      var LBlobPtr: Pointer := nil;
      var LBlobSize := 0;
      LText := nil;
      if not LIsNull then
      begin
        LIsBlob := LumiOdbc_ColumnType(AStmt, I) = LumiOdbc_BLOB;
        if LIsBlob then
        begin
          LBlobPtr := LumiOdbc_ColumnBlob(AStmt, I);
          LBlobSize := LumiOdbc_ColumnBytes(AStmt, I);
        end
        else
          LText := LumiOdbc_ColumnText(AStmt, I);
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

function TOdbcConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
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
      LRC := LumiOdbc_Prepare(FDatabase.Handle, PWideChar(ASQL), FCursorStmt);
      if LRC <> LumiOdbc_OK then
      begin
        Result.ErrorMessage := LumiOdbc_GetErrorMessage(FDatabase.Handle);
        Result.SqlState := SafeGetSqlState;
        FCursorStmt := nil;
        Exit;
      end;

      FCursorColCount := LumiOdbc_ColumnCount(FCursorStmt);
      SetLength(FCursorCols, FCursorColCount);
      for var I := 0 to FCursorColCount - 1 do
      begin
        LText := LumiOdbc_ColumnName(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].Name := LText
        else
          FCursorCols[I].Name := Format('col%d', [I]);

        LText := LumiOdbc_ColumnDeclType(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].DeclType := LText
        else
          FCursorCols[I].DeclType := '';
        TConnectionCommon.ReadDecimals(OdbcDll, 'LumiOdbc_ColumnDecimals', FCursorStmt, I, FCursorCols[I]);
      end;

      Result.Columns := FCursorCols;
      Result.IsSelect := FCursorColCount > 0;

      { raw 핸들 우회 경로 — DDL 이 페이징 API 로 들어와도 무효화 보장. }
      if TConnectionCommon.IsDDLStatement(ASQL) then
        FDatabase.InvalidateSchemaCache;

      var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows);
      Result.HasMore := LHasMore;

      if not LHasMore then
      begin
        LumiOdbc_Finalize(FCursorStmt);
        FCursorStmt := nil;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiOdbc_AffectedRows(FDatabase.Handle);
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

function TOdbcConnection.FetchMore(AMaxRows: Integer): TQueryResult;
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
    Result.Success := True;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    if not LHasMore then
    begin
      LumiOdbc_Finalize(FCursorStmt);
      FCursorStmt := nil;
    end;
  except
    { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
    CloseCursor;
    FreeAndNil(Result);
    raise;
  end;
end;

procedure TOdbcConnection.CloseCursor;
begin
  if FCursorStmt <> nil then
  begin
    LumiOdbc_Finalize(FCursorStmt);
    FCursorStmt := nil;
  end;
end;

function TOdbcConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  Result := TConnectionCommon.QueryMultiResult(Self, ASQL);
end;

procedure TOdbcConnection.BeginTransaction;
begin
  CloseCursor; { SQL Server takes no statement while rows are still to come }
  var LStarted := TSqlTrace.Start;
  if LumiOdbc_Begin(FDatabase.Handle) <> LumiOdbc_OK then
    raise EOdbcError.Create(LumiOdbc_ERROR, LumiOdbc_GetErrorMessage(FDatabase.Handle));

  Inc(FTxDepth);   // 풀 dangling-tx 추적
  WatchTransaction;
  { nothing in it yet }
  FTxHeld := False;
  if TSqlTrace.Enabled then
    TSqlTrace.Done('BEGIN', LStarted);
end;

procedure TOdbcConnection.Commit;
begin
  CloseCursor;
  CheckCommit;
  var LStarted := TSqlTrace.Start;
  if LumiOdbc_Commit(FDatabase.Handle) <> LumiOdbc_OK then
    raise EOdbcError.Create(LumiOdbc_ERROR, LumiOdbc_GetErrorMessage(FDatabase.Handle));

  ForgetTransaction;
  if FTxDepth > 0 then
    Dec(FTxDepth);
  if TSqlTrace.Enabled then
    TSqlTrace.Done('COMMIT', LStarted);
end;

procedure TOdbcConnection.Rollback;
begin
  var LStarted := TSqlTrace.Start;
  if RollbackIsDone then
    Exit;

  CloseCursor;
  if LumiOdbc_Rollback(FDatabase.Handle) <> LumiOdbc_OK then
    raise EOdbcError.Create(LumiOdbc_ERROR, LumiOdbc_GetErrorMessage(FDatabase.Handle));

  ForgetTransaction;
  if FTxDepth > 0 then
    Dec(FTxDepth);
  if TSqlTrace.Enabled then
    TSqlTrace.Done('ROLLBACK', LStarted);
end;

function TOdbcConnection.InTransaction: Boolean;
begin
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit(False);
  Result := LumiOdbc_IsAutoCommit(FDatabase.Handle) = 0;
end;

procedure TOdbcConnection.ResetForReuse;
begin
  inherited;
  { a transaction begun by a text is not known here; left open, its locks would stay until the connection is lent again.
    Asked only of a connection such a text went through. }
  if IsSqlServer and (LumiOdbc_SessionState(FDatabase.Handle) and SessionTransaction <> 0) and
    (LumiOdbc_Execute(FDatabase.Handle, 'IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION') <> LumiOdbc_OK) then
    raise EOdbcError.Create(LumiOdbc_ERROR, LumiOdbc_GetErrorMessage(FDatabase.Handle));
end;

function TOdbcConnection.RenewSession(out ARestore: TArray<string>; out AAnswered: Boolean): Boolean;
begin
  ARestore := nil;
  AAnswered := False;
  if not IsSqlServer then
    Exit(False);

  Result := LumiOdbc_RenewSession(FDatabase.Handle) = LumiOdbc_OK;
  if not Result then
    { an old driver: the session stays as it is, but not with a transaction of the one before }
    ARestore := ['IF @@TRANCOUNT > 0 RAISERROR(''A transaction is still open'', 16, 1)'];
  { MS-TDS: "isolation levels are not reset"; some versions do it all the same. READ COMMITTED is what a login gets. }
  if LumiOdbc_SessionState(FDatabase.Handle) and SessionIsolation <> 0 then
    ARestore := ARestore + ['SET TRANSACTION ISOLATION LEVEL READ COMMITTED'];
end;

function TOdbcConnection.DrainServerMessages: string;
var
  LBuf: array[0..16383] of WideChar;
begin
  Result := '';
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    Exit;
  end;

  { lumiodbc.dll 가 LumiOdbc_DrainInfoMessages export 시 활성화. 미빌드 DLL 인 경우
    delayed external 호출 실패를 try/except 로 보호. }
  try
    { 반환 길이(WideChar 수)를 받아 clamp 후 SetString — DLL 이 버퍼를 가득 채우고 종단
      NUL 을 안 넣으면 'Result := LBuf'(NUL 스캔) 가 스택 배열 밖을 읽는다. PG 형제와 동일. }
    var LLen := LumiOdbc_DrainInfoMessages(FDatabase.Handle, @LBuf[0], Length(LBuf));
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
      ODS('[ODBC] DrainServerMessages skipped: %s', [E.Message]);
    end;
  end;
end;

{ 보안 불변식: 키는 16진 글자 16개일 때만 SQL 에 직접 넣는다 — 이 검사를 약화시키면 안 된다.
  주의: 언제나 0x 를 붙인 바이너리로 보낸다. 숫자로만 된 키(2023000001000000)를 10진수로 보내면 다른 값과 비교되어 행이
  없거나 다른 행의 BLOB 이 온다. }
function BuildOdbcWhere(const ARowKey: string): string;
begin
  var Digits := if ARowKey.StartsWith('0x', True) then ARowKey.Substring(2) else ARowKey;
  var IsPlace := Length(Digits) = SizeOf(Int64) * 2;
  for var Digit in Digits do
    IsPlace := IsPlace and CharInSet(Digit, ['0'..'9', 'a'..'f', 'A'..'F']);
  if not IsPlace then
    TConnectionCommon.UnknownRowKey(ARowKey);
  Result := '%%physloc%% = 0x' + Digits;
end;

function TOdbcConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string;
  AOffset, ASize: Int64): TBytes;
var
  LSql: string;
  LResult: TQueryResult;
begin
  { 진짜 청크 읽기 — MSSQL SUBSTRING(col, start, length) 는 1-based.
    ASize=-1 또는 매우 큼이면 전체 — DATALENGTH 로 GetBlobSize 먼저 조회. }
  Result := nil;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') or (AOffset < 0) then
    Exit;

  var LRequested: Int64 := ASize;
  if LRequested < 0 then
    LRequested := MaxInt;  { 충분히 큰 값 — 결과는 dialect 가 자동 절단 }

  { 식별자에 `]` 포함 시 `]]` 로 escape — defense in depth. }
  LSql := Format(
    'SELECT SUBSTRING([%0:s], %1:d, %2:d), DATALENGTH([%0:s]) FROM [%3:s] WHERE %4:s',
    [StringReplace(AColumn, ']', ']]', [rfReplaceAll]), AOffset + 1, LRequested,
     StringReplace(ATable, ']', ']]', [rfReplaceAll]),
     BuildOdbcWhere(ARowKey)]);

  { 내부 SELECT — BLOB lazy 주입 차단(재귀/빈 데이터 방지). }
  FInternalQuery := True;
  try
    LResult := QueryResult(LSql);
  finally
    FInternalQuery := False;
  end;

  try
    Result := TConnectionCommon.PartOfBlob(LResult, AColumn, ARowKey, LSql, AOffset, ASize,
      LResult.Success and MatchStr(LResult.Columns[0].DeclType, ['BINARY', 'VARBINARY', 'IMAGE']));
  finally
    LResult.Free;
  end;
end;

function TOdbcConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
var
  LSql: string;
  LResult: TQueryResult;
begin
  Result := -1;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') then
    Exit;

  LSql := Format('SELECT DATALENGTH([%s]) FROM [%s] WHERE %s',
    [StringReplace(AColumn, ']', ']]', [rfReplaceAll]),
     StringReplace(ATable, ']', ']]', [rfReplaceAll]),
     BuildOdbcWhere(ARowKey)]);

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

{$ENDREGION}

end.
