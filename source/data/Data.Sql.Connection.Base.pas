/// <summary>
///   Common base of the 5 IDatabaseConnection implementations (SQLite/MySQL/PostgreSQL/ODBC/Oracle).
///   It pulls up the trivial methods whose text was identical regardless of the engine prefix
///   (LumiSqlite_/LumiMysql_/LumiPgsql_/...) (GetConnected/Execute/Interrupt/Close/Commit/Rollback/
///   the 3 savepoint ones/BeginTransaction).
///   Engine differences are absorbed by small protected hooks:
///   - DoDatabaseConnected / DoDatabaseExecute / DoDatabaseClose /
///     DoDatabaseInterrupt : thin delegations accessing FDatabase, whose type differs.
///   - CloseCursor : finalizes the paging cursor — abstract because the stmt type is per engine.
///   - BeginTransactionSQL : SQL that BeginTransaction executes ('BEGIN' /
///     'START TRANSACTION' / 'BEGIN TRANSACTION' / 'SET TRANSACTION READ WRITE').
///   Warning (engine-specific — not pulled up into the base):
///   - ODBC's Commit/Rollback call LumiOdbc_Commit/LumiOdbc_Rollback directly and raise, so they are
///     overridden in Data.Sql.Odbc.Connection.
///   - Oracle's ReleaseSavepoint is a no-op. BeginTransaction/Commit/Rollback call native
///     LumiOracle_Begin/Commit/Rollback directly, so the base default implementation is not used and they are
///     fully overridden in Data.Sql.Oracle.Connection.
///   - FetchRows/Query/QueryResult/QueryResultPaged/FetchMore are hot paths and code with recent bug fixes,
///     so they are left per engine.
/// </summary>
unit Data.Sql.Connection.Base;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.Connection.Pool;
{$ENDREGION}

resourcestring
  SDialectOutParamsNotSupported = '이 방언은 OUT 파라미터(RETURNING/PL-SQL OUT)를 지원하지 않습니다';
  STextHoldsZero = '파라미터 %s 의 글에 #0 이 있어 저장할 수 없습니다(#0 뒤가 잘립니다)';
  STransactionNotCommitted = '커밋하지 못했습니다. 서버가 트랜잭션을 되돌려 저장된 것이 없습니다. 원인: %s';
  STransactionLost = '서버가 트랜잭션을 되돌려 이 문장을 실행하지 않았습니다. Rollback 한 뒤 처음부터 다시 하세요. 원인: %s';
  { the same where the server does not say how the transaction ended }
  STransactionEnded = '커밋하지 못했습니다. 서버에서 트랜잭션이 이미 끝났고, 변경이 저장되었는지 확인할 수 없습니다. 원인: %s';
  STransactionEndedBefore = '서버에서 트랜잭션이 이미 끝나 이 문장을 실행하지 않았습니다. 앞의 변경이 저장되었는지는 확인할 수 없습니다. Rollback 한 뒤 데이터를 확인하세요. 원인: %s';

type
  /// <summary>What a statement leaves in the session: settings, temporary tables, locks etc., and a changed current
/// database (MySQL's USE).</summary>
  TSessionTouch = (stSetting, stDatabase);
  TSessionTouches = set of TSessionTouch;

  { one per-engine implementation of execution with bound parameters }
  TBoundRun = function(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult of object;

  /// <summary>
  ///   Common base of IDatabaseConnection implementations.
  ///   IDatabaseConnection itself is declared by the derived class — the base's public methods satisfy the
  ///   interface methods as they are, so there is no mapping problem.
  ///   It also implements the optional IDbPoolable interface (called automatically on return to the pool).
  /// </summary>
  TBaseConnection = class(TInterfacedObject, IDbPoolable, IDbCommandTimeout, IDbChangeCount, IDbRowlessRun)
  protected
    /// <summary>
    ///   Maximum time to wait for the answer of one command (ms). 0 is no limit.
    /// </summary>
    FCommandTimeoutMs: Integer;
    /// <summary>
    ///   +1 on BeginTransaction, -1 on Commit/Rollback.
    ///   Used to detect a dangling transaction (InTransaction) on return to the pool.
    /// </summary>
    FTxDepth: Integer;
    { What became of the transaction BeginTransaction opened. A server may roll the whole of it back when one statement
      fails; the program that ignores the failure must not see its Commit succeed, nor have its next statements land
      outside the transaction. The server is asked only after a failure. }
    { between BeginTransaction and Commit/Rollback }
    FTxWatched: Boolean;
    { the server's transaction may hold changes of ours: False after a statement that commits by itself }
    FTxHeld: Boolean;
    { a statement failed and the server has yet to be asked whether the transaction is still there }
    FTxDoubt: Boolean;
    { the transaction is gone: only Rollback and Commit (which raises) are left }
    FTxLost: Boolean;
    { it is gone, but the statement that ended it may have committed it: a procedure with a COMMIT of its own }
    FTxUnsure: Boolean;
    { Commit raised and has rolled back already: the Rollback of the caller's except part has nothing to do }
    FTxCleaned: Boolean;
    { the first error since the last statement that succeeded }
    FTxError: string;
    { what the statements since SessionReady have left in the session }
    FSessionTouches: TSessionTouches;
    { Keeps what a statement leaves in the session. An engine whose session the pool can renew says so in TouchesOf. }
    procedure NoteStatement(const ASQL: string);
    function TouchesOf(const ASQL: string): TSessionTouches; virtual;
    procedure WatchTransaction;
    procedure ForgetTransaction;
    { A statement of the open transaction failed. An engine sets FTxLost or FTxDoubt here. }
    procedure StatementFailed(const ASQL, AMessage: string); virtual;
    procedure StatementDone(const ASQL: string); virtual;
    { whether the server has dropped the transaction }
    function TransactionLost: Boolean; virtual;
    { why this statement must not run; empty = it may }
    function StatementRefusal(const ASQL: string): string; virtual;
    procedure CheckStatement(const ASQL: string);
    { Raises when the transaction is lost, with the connection already out of it }
    procedure CheckCommit;
    { rolls back whatever is left and raises "nothing is saved" }
    procedure RaiseNotCommitted;
    { True: the server has nothing to roll back, and the rollback is done }
    function RollbackIsDone: Boolean; virtual;
    /// <summary>
    ///   True if FDatabase is not nil and connected.
    ///   Implemented by derived classes with the typed FDatabase.
    /// </summary>
    function DoDatabaseConnected: Boolean; virtual; abstract;
    { Per-engine implementation of statement execution. The public methods call this and handle tracing (TSqlTrace) —
      when calling each other inside an engine, call the Do side so that one statement is not recorded twice. }
    function DoQuery(const ASQL: string): IQueryResult; virtual; abstract;
    function DoQueryInt(const ASQL: string): Int64; virtual; abstract;
    function DoQueryStr(const ASQL: string): string; virtual; abstract;
    function DoQueryResult(const ASQL: string): TQueryResult; overload; virtual; abstract;
    function DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; virtual; abstract;
    { A statement judged by the number of changed rows (QueryCounted). For an engine that always reports row counts it is the same as an ordinary execution. }
    function DoQueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; virtual;
    { A statement that needs no result rows (RunRowless). By default the same as an ordinary execution. }
    function DoRunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; virtual;
    { Common body of execution with parameters: rejection, tracing, transaction watch. ARun: per-engine implementation (Do...) }
    function RunBound(const ASQL: string; const AParams: TArray<TParamValue>; const ARun: TBoundRun): TQueryResult;
    function DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; virtual; abstract;
    { The default implementation rejects OUT parameters and passes on to DoQueryResult. }
    function DoExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64; virtual;
    { DoDatabaseExecute plus tracing. }
    procedure ExecuteTraced(const ASQL: string);
    /// <summary>
    ///   Delegates to FDatabase.Execute(ASQL). Implemented by derived classes.
    /// </summary>
    procedure DoDatabaseExecute(const ASQL: string); virtual; abstract;
    /// <summary>
    ///   Delegates to FDatabase.Close if FDatabase is not nil. Implemented by derived classes.
    /// </summary>
    procedure DoDatabaseClose; virtual; abstract;
    /// <summary>
    ///   Delegates to FDatabase.Interrupt if FDatabase is connected.
    ///   Implemented by derived classes.
    /// </summary>
    procedure DoDatabaseInterrupt; virtual; abstract;
    /// <summary>
    ///   Applies to the driver the maximum time to wait for the answer of one command (ms, 0 = no limit).
    ///   By default does nothing (SQLite — there is no server). Raises if it cannot apply it.
    /// </summary>
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); virtual;
    /// <summary>
    ///   True if the driver discarded the connection for exceeding the time limit. Default False.
    /// </summary>
    function DoDatabaseBroken: Boolean; virtual;
    /// <summary>
    ///   Finalizes the open paging cursor.
    ///   Implemented by derived classes because the stmt type is per engine.
    /// </summary>
    procedure CloseCursor; virtual; abstract;
    /// <summary>
    ///   SQL statement that BeginTransaction executes.
    ///   The default is standard SQL 'BEGIN' — override if the engine differs.
    /// </summary>
    function BeginTransactionSQL: string; virtual;
    /// <summary>
    ///   Ping SQL. 'SELECT 1' — Oracle uses 'SELECT 1 FROM DUAL'.
    /// </summary>
    function PingSQL: string; virtual;
    /// <summary>
    ///   Whether it is in use in the pool (to decide on transaction cleanup on return).
    ///   The base does not track it — engines override if needed.
    /// </summary>
    function InTransaction: Boolean; virtual;
  public
    /// <summary>
    ///   Whether connected.
    /// </summary>
    function GetConnected: Boolean;

    /// <summary>
    ///   Executes SQL (DML/DDL without SELECT).
    /// </summary>
    /// <param name="ASQL">
    ///   SQL statement
    /// </param>
    procedure Execute(const ASQL: string);
    /// <summary>Executes SQL and returns a result that reads rows one by one.</summary>
    function Query(const ASQL: string): IQueryResult;
    /// <summary>Returns the first column of the first row as an integer. 0 if there are no rows or it is NULL; raises
/// if the statement fails.</summary>
    function QueryInt(const ASQL: string): Int64;
    /// <summary>Returns the first column of the first row as text. An empty string if there are no rows or it is NULL;
/// raises if the statement fails.</summary>
    function QueryStr(const ASQL: string): string;
    /// <summary>Executes SQL and returns all rows. The caller frees.</summary>
    function QueryResult(const ASQL: string): TQueryResult; overload;
    /// <summary>Binds parameters and executes. The caller frees.</summary>
    function QueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload;
    { IDbChangeCount }
    /// <summary>Executes a statement to be judged by the number of changed rows. The caller frees.</summary>
    function QueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
    { IDbRowlessRun }
    /// <summary>Runs a statement that needs no result rows to completion. The caller frees.</summary>
    function RunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
    /// <summary>Reads the first page and keeps the cursor open for the next page. The caller frees.</summary>
    function QueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
    /// <summary>
    ///   Executes SQL with parameters, filling Direction=pdOut/pdInOut parameters with their values after
    ///   execution, and returns. The default implementation is for dialects that do not support OUT parameters —
    ///   it raises ENotSupported if there are pdOut/pdInOut elements, otherwise delegates to QueryResult (same as
    ///   IN-only execution). A dialect that supports OUT parameters (Oracle) overrides it.
    /// </summary>
    /// <param name="ASQL">SQL to execute (may include a RETURNING clause)</param>
    /// <param name="AParams">IN/OUT parameters. pdOut/pdInOut elements are updated with values after
    /// execution.</param>
    /// <returns>Number of affected rows</returns>
    /// <exception cref="ENotSupported">Raised when this dialect does not support OUT parameters</exception>
    function ExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
    /// <summary>
    ///   Interrupts the running query (thread-safe).
    /// </summary>
    procedure Interrupt;
    /// <summary>
    ///   Closes the connection.
    /// </summary>
    procedure Close;

    /// <summary>
    ///   Starts a transaction.
    /// </summary>
    procedure BeginTransaction; virtual;
    /// <summary>
    ///   Commits the transaction.
    /// </summary>
    procedure Commit; virtual;
    /// <summary>
    ///   Rolls back the transaction.
    /// </summary>
    procedure Rollback; virtual;

    /// <summary>
    ///   Creates a SAVEPOINT.
    /// </summary>
    /// <param name="AName">
    ///   savepoint name
    /// </param>
    procedure BeginSavepoint(const AName: string); virtual;
    /// <summary>
    ///   Releases a SAVEPOINT.
    /// </summary>
    /// <param name="AName">
    ///   savepoint name
    /// </param>
    procedure ReleaseSavepoint(const AName: string); virtual;
    /// <summary>
    ///   Rolls back to a SAVEPOINT.
    /// </summary>
    /// <param name="AName">
    ///   savepoint name
    /// </param>
    procedure RollbackToSavepoint(const AName: string); virtual;

    { IDbPoolable — pool return hook }
    /// <summary>
    ///   Called right before return to the pool. Cleans up temporary state (open cursor, uncommitted transaction).
    ///   Base: CloseCursor + (Rollback if InTransaction). Engines may add to it.
    /// </summary>
    procedure ResetForReuse; virtual;
    /// <summary>The pool has finished preparing to hand out the connection (through InitSQL). Statements executed up
/// to here are not counted as traces of the previous user.</summary>
    procedure SessionReady;
    /// <summary>
    ///   Light health check. By default DoDatabaseExecute(PingSQL) — False on failure.
    ///   An engine that refuses to execute SELECT statements overrides it.
    /// </summary>
    function Ping: Boolean; virtual;

    { IDbCommandTimeout }
    /// <summary>
    ///   Maximum time to wait for the answer of one command (ms). 0 is no limit (default).
    /// </summary>
    function GetCommandTimeoutMs: Integer;
    /// <summary>
    ///   Sets the maximum time to wait for the answer of one command (ms). 0 is no limit.
    ///   If the server does not answer for that time, the command ends with an exception and the connection is
    ///   marked broken.
    ///   For a QueryResult that reads rows it is counted anew for each row — it is not a limit on the total time.
    /// </summary>
    procedure SetCommandTimeoutMs(AValue: Integer);
    /// <summary>
    ///   Whether the connection was discarded for exceeding the time limit. If True, it cannot be used except to
    ///   close it.
    /// </summary>
    function IsBroken: Boolean;

    /// <summary>
    ///   Maximum time to wait for the answer of one command (ms). 0 is no limit (default).
    /// </summary>
    property CommandTimeoutMs: Integer read GetCommandTimeoutMs write SetCommandTimeoutMs;
  end;

/// <summary>The first words of a statement (at most ACount), in capitals, past blanks and comments.</summary>
function LeadingWords(const ASQL: string; ACount: Integer): TArray<string>;
/// <summary>What a text of one or more statements may leave in the session. Too much is said rather than too little; what a
///   function or a trigger does inside the server is not seen.</summary>
function SessionTouchesOf(const ASQL: string; AMySql: Boolean): TSessionTouches;
/// <summary>Whether a text is one INSERT, UPDATE, DELETE or MERGE and nothing else, so that a count asked for after it is its
///   own. In doubt (a semicolon within, an EXEC) it says no.</summary>
function IsSingleChange(const ASQL: string): Boolean;
/// <summary>Whether every statement of a text only reads rows: SELECT, VALUES, TABLE, SHOW, FETCH, MOVE, EXPLAIN, DESCRIBE, and
///   a WITH that ends in one. A SELECT ... INTO makes a table and is none; into a variable it is. In doubt it says no.</summary>
function IsOnlyReading(const ASQL: string): Boolean;
/// <summary>The number of rows a statement has changed, for the program: -1 when it only reads rows. The servers tell different
///   things of a SELECT (the rows it gave, 0 or -1).</summary>
function RowsChangedBy(const ASQL: string; ATold: Int64): Int64;
/// <summary>Whether a statement ends the transaction by a rollback; one that goes back to a savepoint does not.</summary>
function IsFullRollback(const ASQL: string): Boolean;
/// <summary>Whether a statement is a COMMIT (or PostgreSQL's END).</summary>
function IsCommitStatement(const ASQL: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  Data.DB,
  Data.Sql.Connection.Common,
  Data.Sql.Trace,
  System.Lang;
{$ENDREGION}

{ 드라이버는 글을 #0 으로 끝나는 포인터로 받는다 — 중간에 #0 이 있으면 그 뒤가 소리 없이 잘려 저장되므로 실행하지 않는다.
  그런 값이 없으면 '' 를, 있으면 오류 글을 돌려준다. }
function TextWithZero(const AParams: TArray<TParamValue>): string;
begin
  for var Param in AParams do
    if (Param.Kind = pkText) and not Param.IsNull and (Pos(#0, Param.Value) > 0) then
      Exit(SRes(@STextHoldsZero, [Param.Name]));
  Result := '';
end;

{ past the quoted text or name that begins at APosition }
function AfterQuoted(const ASQL: string; APosition: Integer; ABackslash: Boolean): Integer;
begin
  var Quote := ASQL[APosition];
  Result := APosition + 1;
  while Result <= Length(ASQL) do
  begin
    if ABackslash and (ASQL[Result] = '\') then
      Inc(Result)
    else
    { a doubled quote reads as two texts side by side, which comes to the same }
    if ASQL[Result] = Quote then
      Exit(Result + 1);
    Inc(Result);
  end;
end;

function AfterLine(const ASQL: string; APosition: Integer): Integer;
begin
  Result := Pos(#10, ASQL, APosition);
  Result := if Result > 0 then Result + 1 else Length(ASQL) + 1;
end;

function LeadingWords(const ASQL: string; ACount: Integer): TArray<string>;
begin
  Result := nil;
  var Position := 1;
  while (Position <= Length(ASQL)) and (Length(Result) < ACount) do
  begin
    var Letter := ASQL[Position];
    if CharInSet(Letter, ['A'..'Z', 'a'..'z', '_']) then
    begin
      var Start := Position;
      while (Position <= Length(ASQL)) and CharInSet(ASQL[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(Position);
      Result := Result + [UpperCase(Copy(ASQL, Start, Position - Start))];
    end
    else
    if (Letter <= ' ') or (Letter = ';') then
      Inc(Position)
    else
    if Copy(ASQL, Position, 2) = '--' then
    begin
      while (Position <= Length(ASQL)) and (ASQL[Position] <> #10) do
        Inc(Position);
    end
    else
    if Copy(ASQL, Position, 2) = '/*' then
    begin
      var Finish := Pos('*/', ASQL, Position + 2);
      if Finish = 0 then
        Exit;
      Position := Finish + 2;
    end
    else
      Exit;
  end;
end;

function IsSingleChange(const ASQL: string): Boolean;
begin
  Result := False;
  var IsEnded := False;
  var Position := 1;
  while Position <= Length(ASQL) do
  begin
    var Letter := ASQL[Position];
    if Letter <= ' ' then
      Inc(Position)
    else
    if Copy(ASQL, Position, 2) = '--' then
      Position := AfterLine(ASQL, Position)
    else
    if Copy(ASQL, Position, 2) = '/*' then
    begin
      var Finish := Pos('*/', ASQL, Position + 2);
      if Finish = 0 then
        Exit(False);
      Position := Finish + 2;
    end
    else
    if Letter = ';' then
    begin
      IsEnded := True;
      Inc(Position);
    end
    else
    begin
      { something behind the semicolon }
      if IsEnded then
        Exit(False);
      if CharInSet(Letter, ['A'..'Z', 'a'..'z', '_', '@', '#']) or (Letter > #127) then
      begin
        var Start := Position;
        while (Position <= Length(ASQL)) and
          (CharInSet(ASQL[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_', '@', '#', '$']) or (ASQL[Position] > #127)) do
          Inc(Position);
        var Word := if Position - Start <= 32 then UpperCase(Copy(ASQL, Start, Position - Start)) else '-';
        if not Result then
        begin
          Result := MatchStr(Word, ['INSERT', 'UPDATE', 'DELETE', 'MERGE', 'WITH']);
          if not Result then
            Exit;
        end
        else
        if MatchStr(Word, ['EXEC', 'EXECUTE', 'PRINT', 'COMMIT', 'ROLLBACK']) then
          Exit(False);
      end
      else
      if not Result then
        Exit
      else
      if CharInSet(Letter, ['''', '"']) then
        Position := AfterQuoted(ASQL, Position, False)
      else
      if Letter = '[' then
      begin
        Position := Pos(']', ASQL, Position);
        if Position = 0 then
          Exit(False);
        Inc(Position);
      end
      else
        Inc(Position);
    end;
  end;
end;

function IsOnlyReading(const ASQL: string): Boolean;
type
  TReading = (rdStart, rdWith, rdSelect, rdOther);
begin
  Result := False;
  var State := rdStart;
  var Depth := 0;
  var Previous := '';
  var Position := 1;
  while Position <= Length(ASQL) do
  begin
    var Letter := ASQL[Position];
    if Letter <= ' ' then
      Inc(Position)
    else
    if Copy(ASQL, Position, 2) = '--' then
      Position := AfterLine(ASQL, Position)
    else
    if Copy(ASQL, Position, 2) = '/*' then
    begin
      var Finish := Pos('*/', ASQL, Position + 2);
      if Finish = 0 then
        Exit(False);
      Position := Finish + 2;
    end
    else
    if CharInSet(Letter, ['A'..'Z', 'a'..'z', '_', '@', '#']) or (Letter > #127) then
    begin
      var Start := Position;
      while (Position <= Length(ASQL)) and
        (CharInSet(ASQL[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_', '@', '#', '$']) or (ASQL[Position] > #127)) do
        Inc(Position);
      var Word := if Position - Start <= 32 then UpperCase(Copy(ASQL, Start, Position - Start)) else '-';
      if (State = rdStart) and MatchStr(Word, ['SHOW', 'FETCH', 'MOVE', 'EXPLAIN', 'DESCRIBE', 'DESC']) then
      begin
        State := rdOther;
        Result := True;
      end
      else
      if (State = rdStart) and (Word = 'WITH') then
        State := rdWith
      else
      { (select ...) union (select ...) begins with a parenthesis; those behind WITH hold its queries }
      if ((State = rdStart) or ((State = rdWith) and (Depth = 0))) and MatchStr(Word, ['SELECT', 'VALUES', 'TABLE']) then
      begin
        State := rdSelect;
        Result := True;
      end
      else
      if State = rdStart then
        Exit(False)
      else
      if (State in [rdWith, rdSelect]) and (Depth = 0) then
      begin
        { a statement that begins without a semicolon before it (SQL Server); FOR UPDATE and FOR NO KEY UPDATE lock }
        if MatchStr(Word, ['INSERT', 'UPDATE', 'DELETE', 'MERGE', 'REPLACE', 'EXEC', 'EXECUTE']) and
          not MatchStr(Previous, ['FOR', 'KEY']) and
          { replace(...) and MySQL's insert(...) are functions }
          not (MatchStr(Word, ['REPLACE', 'INSERT']) and Copy(ASQL, Position, 16).TrimLeft.StartsWith('(')) then
          Exit(False);
        if (Previous = 'INTO') and not Word.StartsWith('@') then
          Exit(False);
      end;
      Previous := Word;
    end
    else
    begin
      case Letter of
        ';':
          if Depth = 0 then
          begin
            if State = rdWith then
              Exit(False);
            State := rdStart;
          end;
        '(':
          Inc(Depth);
        ')':
          Dec(Depth);
        '''', '"', '`', '[':
          begin
            { SELECT ... INTO "t" }
            if (State = rdSelect) and (Depth = 0) and (Previous = 'INTO') then
              Exit(False);
            if Letter <> '[' then
              { E'it\'s' of PostgreSQL }
              Position := AfterQuoted(ASQL, Position, (Letter = '''') and (Previous = 'E'))
            else
            begin
              Position := Pos(']', ASQL, Position);
              if Position = 0 then
                Exit(False);
              Inc(Position);
            end;
            Previous := '';
            Continue;
          end;
      end;
      Previous := '';
      Inc(Position);
    end;
  end;
  if State = rdWith then
    Result := False;
end;

function RowsChangedBy(const ASQL: string; ATold: Int64): Int64;
begin
  Result := if IsOnlyReading(ASQL) then -1 else ATold;
end;

function SessionTouchesOf(const ASQL: string; AMySql: Boolean): TSessionTouches;
begin
  Result := [];
  var StatementStarts := True;
  { SET stands first: what comes next tells whether it lasts }
  var AfterSet := False;
  var Previous := '';
  var Position := 1;
  while Position <= Length(ASQL) do
  begin
    var Letter := ASQL[Position];
    case Letter of
      'A'..'Z', 'a'..'z', '_', #128..#$FFFF:
        begin
          var Start := Position;
          while (Position <= Length(ASQL)) and
            (CharInSet(ASQL[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_', '$']) or (ASQL[Position] > #127)) do
            Inc(Position);
          { no word looked for is longer; the text itself may be }
          var Word := if Position - Start <= 32 then UpperCase(Copy(ASQL, Start, Position - Start)) else '-';

          if StatementStarts then
          begin
            if Word = 'SET' then
              AfterSet := True
            else
            if AMySql then
            begin
              if Word = 'USE' then
                Include(Result, stDatabase);
              if MatchStr(Word, ['PREPARE', 'LOCK', 'HANDLER', 'FLUSH', 'CALL', 'XA']) then
                Include(Result, stSetting);
            end
            else
            if MatchStr(Word, ['RESET', 'PREPARE', 'LISTEN', 'DECLARE', 'LOAD', 'DO', 'CALL', 'DISCARD']) then
              Include(Result, stSetting);
          end
          else
          if AfterSet then
          begin
            AfterSet := False;
            { these end with the transaction; MySQL's SET TRANSACTION waits for the next one }
            if AMySql or not MatchStr(Word, ['LOCAL', 'TRANSACTION', 'CONSTRAINTS']) then
              Include(Result, stSetting);
          end;

          if AMySql then
          begin
            if (Word = 'GET_LOCK') or ((Word = 'TEMPORARY') and MatchStr(Previous, ['CREATE', 'REPLACE'])) then
              Include(Result, stSetting);
          end
          else
          if MatchStr(Word, ['SET_CONFIG', 'PG_TEMP', 'PG_ADVISORY_LOCK', 'PG_ADVISORY_LOCK_SHARED', 'PG_TRY_ADVISORY_LOCK',
            'PG_TRY_ADVISORY_LOCK_SHARED']) or (MatchStr(Word, ['TEMP', 'TEMPORARY']) and
            MatchStr(Previous, ['CREATE', 'REPLACE', 'LOCAL', 'GLOBAL', 'INTO'])) then
            Include(Result, stSetting);

          Previous := Word;
          StatementStarts := False;
          { E'it\'s' }
          if not AMySql and (Word = 'E') and (Copy(ASQL, Position, 1) = '''') then
            Position := AfterQuoted(ASQL, Position, True);
        end;
      '''', '"', '`':
        begin
          Position := AfterQuoted(ASQL, Position, AMySql and (Letter <> '`'));
          { set "work_mem" = ... }
          if AfterSet then
            Include(Result, stSetting);
          AfterSet := False;
          StatementStarts := False;
        end;
      ';':
        begin
          StatementStarts := True;
          AfterSet := False;
          Inc(Position);
        end;
      '-':
        if Copy(ASQL, Position, 2) = '--' then
          Position := AfterLine(ASQL, Position)
        else
          Inc(Position);
      '#':
        Position := if AMySql then AfterLine(ASQL, Position) else Position + 1;
      '/':
        if Copy(ASQL, Position, 2) <> '/*' then
          Inc(Position)
        else
        if AMySql and ((Copy(ASQL, Position + 2, 1) = '!') or (Copy(ASQL, Position + 2, 2) = 'M!')) then
          { a comment the server runs, of the version its digits tell }
          Inc(Position, 3)
        else
        begin
          var Finish := Pos('*/', ASQL, Position + 2);
          Position := if Finish > 0 then Finish + 2 else Length(ASQL) + 1;
        end;
      '$':
        begin
          { $tag$ ... $tag$; a $1 is no such thing }
          var Finish := Position + 1;
          while (Finish <= Length(ASQL)) and CharInSet(ASQL[Finish], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
            Inc(Finish);
          if AMySql or (Copy(ASQL, Finish, 1) <> '$') then
            Position := Finish
          else
          begin
            var Tag := Copy(ASQL, Position, Finish - Position + 1);
            Finish := Pos(Tag, ASQL, Finish + 1);
            Position := if Finish > 0 then Finish + Length(Tag) else Length(ASQL) + 1;
          end;
        end;
      '@':
        begin
          { a variable of the user's own; @@name only reads a setting }
          Inc(Position);
          if Copy(ASQL, Position, 1) = '@' then
            Inc(Position)
          else
          if AMySql then
            Include(Result, stSetting);
          if AfterSet then
            Include(Result, stSetting);
          AfterSet := False;
        end;
    else
      Inc(Position);
    end;
  end;
end;

function IsFullRollback(const ASQL: string): Boolean;
begin
  var Words := LeadingWords(ASQL, 3);
  if (Words = nil) or (Words[0] <> 'ROLLBACK') then
    Exit(False);
  { ROLLBACK TO name, and SQL Server's ROLLBACK TRANSACTION name, go back to a savepoint }
  Result := (Length(Words) = 1) or
    ((Length(Words) = 2) and ((Words[1] = 'TRANSACTION') or (Words[1] = 'TRAN') or (Words[1] = 'WORK')));
end;

function IsCommitStatement(const ASQL: string): Boolean;
begin
  var Words := LeadingWords(ASQL, 1);
  Result := (Words <> nil) and ((Words[0] = 'COMMIT') or (Words[0] = 'END'));
end;

{$REGION 'the state of the transaction'}
procedure TBaseConnection.WatchTransaction;
begin
  ForgetTransaction;
  FTxWatched := True;
  FTxHeld := True;
end;

procedure TBaseConnection.ForgetTransaction;
begin
  FTxWatched := False;
  FTxHeld := False;
  FTxDoubt := False;
  FTxLost := False;
  FTxUnsure := False;
  FTxCleaned := False;
  FTxError := '';
end;

procedure TBaseConnection.StatementFailed(const ASQL, AMessage: string);
begin
  if FTxWatched and (FTxError = '') then
    FTxError := AMessage;
end;

procedure TBaseConnection.StatementDone(const ASQL: string);
begin
  if FTxDoubt or FTxLost then
    Exit;
  FTxError := '';
end;

function TBaseConnection.TransactionLost: Boolean;
begin
  Result := FTxLost;
end;

function TBaseConnection.TouchesOf(const ASQL: string): TSessionTouches;
begin
  Result := [];
end;

procedure TBaseConnection.NoteStatement(const ASQL: string);
begin
  FSessionTouches := FSessionTouches + TouchesOf(ASQL);
end;

procedure TBaseConnection.SessionReady;
begin
  FSessionTouches := [];
end;

function TBaseConnection.StatementRefusal(const ASQL: string): string;
begin
  NoteStatement(ASQL);
  Result := '';
  FTxCleaned := False;
  if not FTxWatched or not TransactionLost then
    Exit;

  { the program ends the transaction with a statement of its own }
  if IsFullRollback(ASQL) then
  begin
    FTxLost := False;
    FTxDoubt := False;
    FTxHeld := False;
    Exit;
  end;

  Result := if FTxUnsure then SRes(@STransactionEndedBefore, [FTxError]) else SRes(@STransactionLost, [FTxError]);
end;

procedure TBaseConnection.CheckStatement(const ASQL: string);
begin
  var Refusal := StatementRefusal(ASQL);
  if Refusal <> '' then
    raise EDatabaseError.Create(Refusal);
end;

procedure TBaseConnection.CheckCommit;
begin
  if FTxWatched and TransactionLost then
    RaiseNotCommitted;
end;

procedure TBaseConnection.RaiseNotCommitted;
begin
  var Refusal := if FTxUnsure then SRes(@STransactionEnded, [FTxError]) else SRes(@STransactionNotCommitted, [FTxError]);
  try
    Rollback;
    ForgetTransaction;
    FTxCleaned := True;
  except
    { the connection is gone, or answers no more: it stays "in a transaction", and the pool drops it }
  end;
  raise EDatabaseError.Create(Refusal);
end;

function TBaseConnection.RollbackIsDone: Boolean;
begin
  Result := FTxCleaned;
  FTxCleaned := False;
end;
{$ENDREGION}

function TBaseConnection.BeginTransactionSQL: string;
begin
  { 표준 SQL 기본값 — PostgreSQL 가 그대로 사용. }
  Result := 'BEGIN';
end;

function TBaseConnection.GetConnected: Boolean;
begin
  Result := DoDatabaseConnected;
end;

procedure TBaseConnection.Execute(const ASQL: string);
begin
  CloseCursor;
  CheckStatement(ASQL);
  ExecuteTraced(ASQL);
  { FDatabase.Execute 가 DDL 을 자체 검사·무효화하므로 여기서는 추가 처리 불필요. }
end;

procedure TBaseConnection.ExecuteTraced(const ASQL: string);
begin
  if not TSqlTrace.Enabled and not FTxWatched then
  begin
    DoDatabaseExecute(ASQL);
    Exit;
  end;

  var LStarted := TSqlTrace.Start;
  try
    DoDatabaseExecute(ASQL);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  StatementDone(ASQL);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, LStarted);
end;

function TBaseConnection.Query(const ASQL: string): IQueryResult;
begin
  CheckStatement(ASQL);
  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoQuery(ASQL));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoQuery(ASQL);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  if (Result = nil) or Result.Success then
    StatementDone(ASQL)
  else
    StatementFailed(ASQL, Result.ErrorMessage);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, LStarted, Result);
end;

function TBaseConnection.QueryInt(const ASQL: string): Int64;
begin
  CheckStatement(ASQL);
  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoQueryInt(ASQL));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoQueryInt(ASQL);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  StatementDone(ASQL);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, LStarted);
end;

function TBaseConnection.QueryStr(const ASQL: string): string;
begin
  CheckStatement(ASQL);
  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoQueryStr(ASQL));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoQueryStr(ASQL);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  StatementDone(ASQL);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, LStarted);
end;

function TBaseConnection.QueryResult(const ASQL: string): TQueryResult;
begin
  var LRefusal := StatementRefusal(ASQL);
  if LRefusal <> '' then
  begin
    Result := TQueryResult.Create;
    Result.ErrorMessage := LRefusal;
    Exit;
  end;

  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoQueryResult(ASQL));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoQueryResult(ASQL);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  if (Result = nil) or Result.Success then
    StatementDone(ASQL)
  else
    StatementFailed(ASQL, Result.ErrorMessage);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, nil, LStarted, Result);
end;

function TBaseConnection.QueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := RunBound(ASQL, AParams, DoQueryResult);
end;

function TBaseConnection.QueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := RunBound(ASQL, AParams, DoQueryCounted);
end;

function TBaseConnection.RunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := RunBound(ASQL, AParams, DoRunRowless);
end;

function TBaseConnection.DoRunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := if Length(AParams) > 0 then DoQueryResult(ASQL, AParams) else DoQueryResult(ASQL);
end;

function TBaseConnection.DoQueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  Result := if Length(AParams) > 0 then DoQueryResult(ASQL, AParams) else DoQueryResult(ASQL);
end;

function TBaseConnection.RunBound(const ASQL: string; const AParams: TArray<TParamValue>; const ARun: TBoundRun): TQueryResult;
begin
  var Refusal := TextWithZero(AParams);
  if Refusal <> '' then
  begin
    Result := TQueryResult.Create;
    Result.ErrorMessage := Refusal;
    Exit;
  end;

  var LRefusal := StatementRefusal(ASQL);
  if LRefusal <> '' then
  begin
    Result := TQueryResult.Create;
    Result.ErrorMessage := LRefusal;
    Exit;
  end;

  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(ARun(ASQL, AParams));

  var LStarted := TSqlTrace.Start;
  try
    Result := ARun(ASQL, AParams);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, AParams, LStarted, E.Message);
      raise;
    end;
  end;
  if (Result = nil) or Result.Success then
    StatementDone(ASQL)
  else
    StatementFailed(ASQL, Result.ErrorMessage);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, AParams, LStarted, Result);
end;

function TBaseConnection.QueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
begin
  var LRefusal := StatementRefusal(ASQL);
  if LRefusal <> '' then
  begin
    Result := TQueryResult.Create;
    Result.ErrorMessage := LRefusal;
    Exit;
  end;

  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoQueryResultPaged(ASQL, AMaxRows));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoQueryResultPaged(ASQL, AMaxRows);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, nil, LStarted, E.Message);
      raise;
    end;
  end;
  if (Result = nil) or Result.Success then
    StatementDone(ASQL)
  else
    StatementFailed(ASQL, Result.ErrorMessage);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, nil, LStarted, Result);
end;

function TBaseConnection.ExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
begin
  var Refusal := TextWithZero(AParams);
  if Refusal <> '' then
    raise EDatabaseError.Create(Refusal);

  CheckStatement(ASQL);
  if not TSqlTrace.Enabled and not FTxWatched then
    Exit(DoExecuteBound(ASQL, AParams));

  var LStarted := TSqlTrace.Start;
  try
    Result := DoExecuteBound(ASQL, AParams);
  except
    on E: Exception do
    begin
      StatementFailed(ASQL, E.Message);
      if TSqlTrace.Enabled then
        TSqlTrace.Failed(ASQL, AParams, LStarted, E.Message);
      raise;
    end;
  end;
  StatementDone(ASQL);
  if TSqlTrace.Enabled then
    TSqlTrace.Done(ASQL, AParams, LStarted, Result);
end;

function TBaseConnection.DoExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
begin
  { 기본 구현: OUT 파라미터를 지원하지 않는 방언. pdOut/pdInOut 이 있으면 명시적 예외. }
  for var I := 0 to High(AParams) do
  begin
    if AParams[I].Direction <> pdIn then
    begin
      raise ENotSupported.Create(SRes(@SDialectOutParamsNotSupported));
    end;
  end;

  { 주의: (Self as IDatabaseConnection) 로 캐스팅하지 않는다 — TBaseConnection 은
    TInterfacedObject 파생이라 refcount 가 0에서 시작한다. 이 접속을 객체 참조(Free 로
    수명 관리)로 소유하는 호출자에게 임시 인터페이스를 만들면 _AddRef(0→1) 후 문장 끝에서
    _Release(1→0) 되어 TInterfacedObject._Release 가 Destroy 를 불러 버린다 —
    ExecuteBound 다음 호출이 "database not connected", 이후 Free 가 EInvalidPointer.
    QueryResult 를 베이스에 virtual abstract 로 선언해 두었으므로 가상 디스패치로
    인터페이스를 거치지 않고 파생 구현에 닿는다. }
  var LResult := DoQueryResult(ASQL, AParams);
  try
    // 주의: QueryResult 는 실패를 예외가 아니라 Success·ErrorMessage 로 알린다 — ExecuteBound 는 예외로 알리는 계약이라
    //   여기서 바꿔 던진다. 그러지 않으면 제약 위반 INSERT 가 0 을 돌려 성공으로 보였다.
    if not LResult.Success then
    begin
      raise EDatabaseError.Create(LResult.ErrorMessage);
    end;

    Result := LResult.Changes;
  finally
    LResult.Free;
  end;
end;

procedure TBaseConnection.Interrupt;
begin
  DoDatabaseInterrupt;
end;

procedure TBaseConnection.Close;
begin
  CloseCursor;
  DoDatabaseClose;
end;

procedure TBaseConnection.BeginTransaction;
begin
  ForgetTransaction;
  ExecuteTraced(BeginTransactionSQL);
  Inc(FTxDepth);
  WatchTransaction;
end;

procedure TBaseConnection.Commit;
begin
  CheckCommit;
  ExecuteTraced('COMMIT');
  ForgetTransaction;
  if FTxDepth > 0 then
  begin
    Dec(FTxDepth);
  end;

end;

procedure TBaseConnection.Rollback;
begin
  if not RollbackIsDone then
    ExecuteTraced('ROLLBACK');
  ForgetTransaction;
  if FTxDepth > 0 then
    Dec(FTxDepth);
end;

procedure TBaseConnection.BeginSavepoint(const AName: string);
begin
  CheckStatement('SAVEPOINT');
  ExecuteTraced('SAVEPOINT ' + TConnectionCommon.QuoteSavepointName(AName));
end;

procedure TBaseConnection.ReleaseSavepoint(const AName: string);
begin
  CheckStatement('RELEASE SAVEPOINT');
  ExecuteTraced('RELEASE SAVEPOINT ' + TConnectionCommon.QuoteSavepointName(AName));
end;

procedure TBaseConnection.RollbackToSavepoint(const AName: string);
begin
  CheckStatement('ROLLBACK TO SAVEPOINT');
  ExecuteTraced('ROLLBACK TO SAVEPOINT ' + TConnectionCommon.QuoteSavepointName(AName));
end;

function TBaseConnection.PingSQL: string;
begin
  Result := 'SELECT 1';
end;

function TBaseConnection.InTransaction: Boolean;
begin
  { FTxDepth 카운터 기반 — BeginTransaction/Commit/Rollback 이 동기화.
    ODBC 처럼 SQL 우회 경로를 쓰는 엔진은 override 에서 inherited; 호출 필수.
    엔진 네이티브 API(PG PQtransactionStatus 등)로 더 정확히 추적하려면 override 가능. }
  Result := FTxDepth > 0;
end;

procedure TBaseConnection.ResetForReuse;
const
  CMaxRollbackTries = 4;
var
  I: Integer;
begin
  { 주의: 제한 시간을 넘긴 연결은 서버가 답하지 않는다 — 커서를 닫거나 롤백을 보내며 또 기다리지 않고 바로 알린다.
    예외를 내면 풀(ReturnLease)이 연결을 버린다. }
  if DoDatabaseBroken then
  begin
    FTxDepth := 0;
    raise EDatabaseError.Create('The connection got no answer within its command timeout; it is not reused');
  end;

  try
    CloseCursor;
  except
    { 커서 finalize 실패는 무시 — 연결은 다음 사용 시 다시 시도 }
  end;

  { 중첩 tx 가 있을 수 있으므로 depth 가 0 또는 rollback 실패 시까지 반복.
    상한 가드로 무한 루프 회피(엔진별 rollback 동작 차이). }
  I := 0;
  var LRollbackFailed := False;
  while InTransaction and (I < CMaxRollbackTries) do
  begin
    try
      Rollback;
    except
      LRollbackFailed := True;
      Break;
    end;
    Inc(I);
  end;

  { 주의: 롤백하지 못한 연결은 <b>다시 쓰지 않는다</b> — 트랜잭션이 열린 채 풀로 돌아가면 다음에 빌린 쪽의 문장이
    그 안에서 돌고, 그쪽의 Commit 이 앞사람의 작업까지 확정한다. 예외를 내면 풀(ReturnLease)이 연결을 버린다. }
  if LRollbackFailed or InTransaction then
  begin
    FTxDepth := 0;
    raise EDatabaseError.Create('The connection could not roll back its open transaction; it is not reused');
  end;

  { 안전 reset — 추적이 어긋났을 가능성에 대비 }
  FTxDepth := 0;
  ForgetTransaction;
end;

function TBaseConnection.Ping: Boolean;
begin
  if not DoDatabaseConnected then
    Exit(False);

  if DoDatabaseBroken then
    Exit(False);

  try
    DoDatabaseExecute(PingSQL);
    Result := not DoDatabaseBroken;
  except
    Result := False;
  end;
end;

procedure TBaseConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  { 서버가 없는 엔진(SQLite): 기다릴 답이 없다. }
end;

function TBaseConnection.DoDatabaseBroken: Boolean;
begin
  Result := False;
end;

function TBaseConnection.GetCommandTimeoutMs: Integer;
begin
  Result := FCommandTimeoutMs;
end;

procedure TBaseConnection.SetCommandTimeoutMs(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if AValue = FCommandTimeoutMs then
    Exit;

  DoSetCommandTimeout(AValue);
  FCommandTimeoutMs := AValue;
end;

function TBaseConnection.IsBroken: Boolean;
begin
  Result := DoDatabaseBroken;
end;

{$ENDREGION}

var
  ConnectionBaseTexts: array[0..5] of TResStringItem;

initialization
  ConnectionBaseTexts[0].Res := @SDialectOutParamsNotSupported; ConnectionBaseTexts[0].Name := 'SDialectOutParamsNotSupported';
  ConnectionBaseTexts[1].Res := @STextHoldsZero; ConnectionBaseTexts[1].Name := 'STextHoldsZero';
  ConnectionBaseTexts[2].Res := @STransactionNotCommitted; ConnectionBaseTexts[2].Name := 'STransactionNotCommitted';
  ConnectionBaseTexts[3].Res := @STransactionLost; ConnectionBaseTexts[3].Name := 'STransactionLost';
  ConnectionBaseTexts[4].Res := @STransactionEnded; ConnectionBaseTexts[4].Name := 'STransactionEnded';
  ConnectionBaseTexts[5].Res := @STransactionEndedBefore; ConnectionBaseTexts[5].Name := 'STransactionEndedBefore';
  RegisterLangStrings('Data.Sql.Connection.Base', ConnectionBaseTexts);

finalization
  UnregisterLangStrings(ConnectionBaseTexts);

end.
