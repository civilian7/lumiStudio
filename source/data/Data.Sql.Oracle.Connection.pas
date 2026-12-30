/// <summary>
///   Oracle IDatabaseConnection implementation. Wraps TOracleDatabase.
/// </summary>
unit Data.Sql.Oracle.Connection;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.Diagnostics,
  System.Generics.Collections,
  Data.Sql.Connection.Pool,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.Connection.Base,
  Data.Sql.Oracle.Api,
  Data.Sql.Oracle.Database,
  Data.Sql.Oracle.Types;
{$ENDREGION}

resourcestring
  SOracleTransactionStartFailedNoConnection = 'Oracle 트랜잭션 시작 실패: 연결이 없습니다.';
  SOracleCommitFailedNoConnection = 'Oracle 커밋 실패: 연결이 없습니다.';
  SOracleRollbackFailedNoConnection = 'Oracle 롤백 실패: 연결이 없습니다.';
  SOracleBlobTooLarge = 'BLOB 이 한 번에 읽는 한도(%d MB)를 넘습니다. ReadBlobChunk 의 AOffset 과 ASize 로 나누어 읽어 주세요';

type
  { which BLOBs a result keeps the bytes of: all, all but the large ones whose row can be found again, all but the large }
  TBlobKeep = (bkAll, bkUnlessFoundAgain, bkBySize);

  /// <summary>
  ///   Oracle IQueryResult implementation (for simple queries)
  /// </summary>
  TOracleQueryResult = class(TBaseQueryResult)
  end;

  /// <summary>
  ///   Oracle IDatabaseConnection implementation
  /// </summary>
  TOracleConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable, IDbClientName)
  private
    FDatabase: TOracleDatabase;
    FClientNamed: Boolean;
    FOwnsDatabase: Boolean;
    FInternalQueryDepth: Integer;  { blocks BLOB lazy injection during the internal SELECT of ReadBlobChunk/GetBlobSize (reentry counter) }
    { During ReadBlobChunk's query: only this piece is read from the BLOB cell. If FPartSize is negative, to the end. }
    FReadsPart: Boolean;
    FPartOffset: Int64;
    FPartSize: Int64;
    FCursorStmt: HOracleStmt;
    FCursorCols: TArray<TResultColumn>;
    FCursorColCount: Integer;

    function FetchRows(AStmt: HOracleStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
    /// <summary>
    ///   Reads one BLOB or RAW cell and puts it into the result's BlobList. If it cannot be read, fills
    ///   AResult.ErrorMessage and returns False (it is not passed on as a half value or an empty cell).
    /// </summary>
    function ReadBlobCell(AStmt: HOracleStmt; AResult: TQueryResult; ACol: Integer; const ASourceTable, ASourceColumn,
      ARowKey: string; AKeep: TBlobKeep; out ACell: string): Boolean;
    /// <summary>Reads and stores only the piece ReadBlobChunk asked for. TSqlBlobData.Size is the size of the whole
/// BLOB, not of the piece.</summary>
    function ReadBlobPart(AStmt: HOracleStmt; AResult: TQueryResult; ACol: Integer): Boolean;

    /// <summary>
    ///   Binds one IN parameter at the given position (1-based). The per-Kind dispatch is the same mapping as
    ///   TConnectionCommon.BindParams, taken one at a time.
    /// </summary>
    procedure BindOneInParam(AStmt: HOracleStmt; APos: Integer; const AParam: TParamValue; AAsNumber: Boolean);
    { executes once the statement changed to :1, :2 … }
    function RunBound(const ASQL, ANumberedSql: string; const AOrdered: TArray<TParamValue>;
      const AAsNumber: TArray<Boolean>; out AErrorCode: Integer): TQueryResult;
    { marks the parameters to try binding again as NUMBER after ORA-00932. True if there are any }
    function NumbersInValues(const ANumberedSql: string; const AOrdered: TArray<TParamValue>;
      var AAsNumber: TArray<Boolean>): Boolean;

    /// <summary>
    ///   Finds the element index in the AParams array by name (case-insensitive). -1 if none.
    /// </summary>
    function IndexOfParamName(const AParams: TArray<TParamValue>; const AName: string): Integer;

    /// <summary>
    ///   Replaces :name parameters with :1, :2, ....
    /// </summary>
    /// <param name="ASQL">
    ///   Original SQL
    /// </param>
    /// <param name="AParams">
    ///   Parameter array
    /// </param>
    /// <param name="AOrdered">
    ///   Binding list sorted in order of appearance in the SQL (for positional bind)
    /// </param>
    /// <returns>
    ///   The replaced SQL
    /// </returns>
    function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; out AOrdered: TArray<TParamValue>): string;
  protected
    { TBaseConnection hooks — delegation to the typed FDatabase. }
    function DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); override;
    function DoDatabaseBroken: Boolean; override;
    { Statement execution — the public methods (with tracing) are those of TBaseConnection. }
    /// <summary>Executes SQL and returns the text rows and execution status as an IQueryResult.</summary>
    function  DoQuery(const ASQL: string): IQueryResult; override;
    /// <summary>Reads the first column of the first row as Int64.</summary>
    /// <remarks>0 if there are no rows or it is NULL. Raises if not connected or the statement fails.</remarks>
    function  DoQueryInt(const ASQL: string): Int64; override;
    /// <summary>Reads the first column of the first row as a string.</summary>
    /// <remarks>An empty string if there are no rows or it is NULL. Raises if not connected or the statement
    /// fails.</remarks>
    function  DoQueryStr(const ASQL: string): string; override;
    /// <summary>Closes the open paging cursor, executes SQL and returns rows and BLOB information.</summary>
    /// <remarks>For a single-table SELECT it tries to add ROWID so that BLOBs can be read later.</remarks>
    function  DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    /// <summary>Closes the open paging cursor, binds the named parameters in the order they appear in the SQL and
/// returns the result.</summary>
    /// <remarks>If AParams is empty, delegates to the overload without parameters.</remarks>
    function  DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    { If there are no OUT parameters, delegates to base (IN only) — only Oracle supports retrieving RETURNING/PL-SQL OUT. }
    /// <summary>Binds parameters, executes SQL, records OUT values into AParams and returns the affected row
/// count.</summary>
    function  DoExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64; override;
    /// <summary>Closes the existing cursor, reads the first page of the SQL, and keeps the cursor if further fetching
/// is needed.</summary>
    /// <param name="AMaxRows">Maximum number of rows. 0 or less reads all remaining rows.</param>
    /// <remarks>Warning: when the row count reaches the limit, HasMore is True. The next page may be
    /// empty.</remarks>
    function  DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    { Oracle requires a FROM clause in SELECT — DUAL is used. }
    function PingSQL: string; override;
    { Transaction state is tracked with the FTxDepth counter + native autocommit state. }
    function InTransaction: Boolean; override;
  public
    constructor Create(ADatabase: TOracleDatabase; AOwnsDatabase: Boolean = False);
    { IDbClientName }
    procedure SetClientName(const AValue: string);
    procedure ResetForReuse; override;
    destructor Destroy; override;
    /// <summary>Right before the provider releases the database — closes the cursor and drops the database
/// reference.</summary>
    procedure DetachDatabase;

    { Oracle explicit transaction — calls native LumiOracle_Begin/Commit/Rollback directly.
      The base's issuing of SQL ('SET TRANSACTION'/'COMMIT'/'ROLLBACK') cannot turn off native autocommit, which
      makes Rollback a no-op, so it is replaced by override. }
    /// <summary>When starting the outermost transaction, turns off autocommit; nested calls only increase the
/// depth.</summary>
    procedure BeginTransaction; override;
    /// <summary>If the nesting depth is greater than 1, only decreases the depth; otherwise requests a commit from
/// Oracle.</summary>
    procedure Commit; override;
    /// <summary>Rolls back the whole current transaction regardless of nesting depth and resets the depth to
/// 0.</summary>
    procedure Rollback; override;

    /// <summary>Returns the Oracle connection URI. Returns an empty string if there is no database object.</summary>
    function  GetFilePath: string;
    /// <summary>Reads the next page from the open cursor, and returns an empty successful result if there is no open
/// cursor.</summary>
    /// <param name="AMaxRows">Maximum number of rows. 0 or less reads all remaining rows.</param>
    function  FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>Closes the open paging cursor and releases the Oracle statement handle.</summary>
    procedure CloseCursor; override;
    /// <summary>Splits SQL into statements, executes them in order and returns an array up to the result of the failed
/// statement.</summary>
    function  QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
    /// <summary>Reads DBMS_OUTPUT and returns each non-empty line in NOTICE message form.</summary>
    function  DrainServerMessages: string;
    { Oracle does not support RELEASE SAVEPOINT — no-op override. }
    /// <summary>Ignores a savepoint release request, which Oracle does not support.</summary>
    procedure ReleaseSavepoint(const AName: string); override;
    /// <summary>Reads a given range from the BLOB of the row specified by ROWID as a byte array.</summary>
    /// <param name="AOffset">0-based byte offset.</param>
    /// <param name="ASize">Number of bytes to read. If negative, requests reading to the end of the BLOB.</param>
    /// <remarks>Warning: when reading with a negative size, reading stops at the chunk where the accumulated length
    /// reaches 256 MiB.</remarks>
    function  ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>Returns the BLOB length in bytes of the row specified by ROWID. Returns -1 if the length cannot be
/// obtained.</summary>
    function  GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>
    ///   Internal Oracle database object (for engine-specific features)
    /// </summary>
    property Database: TOracleDatabase read FDatabase;
  end;

implementation

{$REGION 'uses'}
uses
  Data.DB,
  Data.Sql.Numbers,
  Data.Sql.NumberParams,
  Data.Sql.Trace,
  System.Math,
  System.StrUtils,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common,
  System.Utils,
  System.Lang;
{$ENDREGION}

{ 열의 선언 타입. 드라이버는 자릿수 없는 NUMBER 를 FLOAT 로 알린다(서버가 둘 다 소수 자리 -127 로 준다). Oracle 의 FLOAT 는
  NUMBER 의 한 갈래라 십진수 38자리를 담는다 — 실수로 읽으면 합계의 끝자리가 말없이 달라진다. }
function DeclTypeOf(AStatement: HOracleStmt; AIndex: Integer): string;
begin
  var LText := LumiOracle_ColumnDeclType(AStatement, AIndex);
  Result := if LText <> nil then string(LText) else '';
  if Result = 'FLOAT' then
    Result := 'NUMBER';
end;

{$REGION 'TOracleConnection'}

constructor TOracleConnection.Create(ADatabase: TOracleDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
end;

procedure TOracleConnection.DetachDatabase;
begin
  CloseCursor;
  if not FOwnsDatabase then
  begin
    FDatabase := nil;
  end;
end;

destructor TOracleConnection.Destroy;
begin
  CloseCursor;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

function TOracleConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TOracleConnection.DoDatabaseExecute(const ASQL: string);
begin
  FDatabase.Execute(ASQL);
end;

procedure TOracleConnection.DoDatabaseClose;
begin
  if FDatabase <> nil then
    FDatabase.Close;
end;

procedure TOracleConnection.SetClientName(const AValue: string);
begin
  if (AValue = '') and not FClientNamed then
    Exit;
  FDatabase.SetClientName(AValue);
  FClientNamed := AValue <> '';
end;

procedure TOracleConnection.ResetForReuse;
begin
  inherited;
  SetClientName('');
end;

procedure TOracleConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  if FDatabase <> nil then
    FDatabase.SetCommandTimeout(ATimeoutMs);
end;

function TOracleConnection.DoDatabaseBroken: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Broken;
end;

procedure TOracleConnection.DoDatabaseInterrupt;
begin
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Interrupt;
end;

procedure TOracleConnection.BeginTransaction;
begin
  var LStarted := TSqlTrace.Start;
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    raise EOracleError.Create(LumiOracle_MISUSE, SRes(@SOracleTransactionStartFailedNoConnection));
  end;

  { 최초 BeginTransaction 에서만 native LumiOracle_Begin 으로 autocommit 을 끈다.
    중첩 begin 은 depth 만 증가 — Oracle 은 실제 중첩 트랜잭션이 없고 부분 롤백은
    savepoint 로 표현한다. autocommit 을 꺼야 이후 DML 이 문장단위 즉시커밋되지 않고
    Rollback 이 실제로 되돌린다. }
  if FTxDepth = 0 then
  begin
    if LumiOracle_Begin(FDatabase.Handle) <> LumiOracle_OK then
    begin
      raise EOracleError.Create(LumiOracle_GetErrorCode(FDatabase.Handle), LumiOracle_GetErrorMessage(FDatabase.Handle));
    end;
  end;

  Inc(FTxDepth);
  if TSqlTrace.Enabled and (FTxDepth = 1) then
    TSqlTrace.Done('BEGIN', LStarted);
end;

procedure TOracleConnection.Commit;
begin
  var LStarted := TSqlTrace.Start;
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    raise EOracleError.Create(LumiOracle_MISUSE, SRes(@SOracleCommitFailedNoConnection));
  end;

  { 중첩 commit 은 depth 만 감소, 최외곽(또는 명시 begin 없는) commit 에서만 실제
    native LumiOracle_Commit 을 발행한다. }
  if FTxDepth > 1 then
  begin
    Dec(FTxDepth);
    Exit;
  end;

  if LumiOracle_Commit(FDatabase.Handle) <> LumiOracle_OK then
  begin
    raise EOracleError.Create(LumiOracle_GetErrorCode(FDatabase.Handle), LumiOracle_GetErrorMessage(FDatabase.Handle));
  end;

  FTxDepth := 0;
  if TSqlTrace.Enabled then
    TSqlTrace.Done('COMMIT', LStarted);
end;

procedure TOracleConnection.Rollback;
begin
  var LStarted := TSqlTrace.Start;
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    raise EOracleError.Create(LumiOracle_MISUSE, SRes(@SOracleRollbackFailedNoConnection));
  end;

  { 롤백은 전체 트랜잭션을 되돌린다 — 중첩 depth 와 무관하게 native LumiOracle_Rollback 후
    depth 를 0 으로 리셋한다. 부분 롤백이 필요하면 RollbackToSavepoint 를 사용한다. }
  if LumiOracle_Rollback(FDatabase.Handle) <> LumiOracle_OK then
  begin
    raise EOracleError.Create(LumiOracle_GetErrorCode(FDatabase.Handle), LumiOracle_GetErrorMessage(FDatabase.Handle));
  end;

  FTxDepth := 0;
  if TSqlTrace.Enabled then
    TSqlTrace.Done('ROLLBACK', LStarted);
end;

function TOracleConnection.PingSQL: string;
begin
  Result := 'SELECT 1 FROM DUAL';
end;

function TOracleConnection.InTransaction: Boolean;
begin
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
  begin
    Exit(False);
  end;

  { FTxDepth 카운터와 native autocommit 상태를 함께 본다. 둘 중 하나라도 트랜잭션이면
    True — begin/Inc 사이 예외 등으로 카운터가 어긋나도 풀 반납 시 dangling tx 를
    놓치지 않는다. }
  Result := (FTxDepth > 0) or (LumiOracle_IsAutoCommit(FDatabase.Handle) = 0);
end;

function TOracleConnection.GetFilePath: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.ConnectionURI
  else
    Result := '';
end;

procedure TOracleConnection.BindOneInParam(AStmt: HOracleStmt; APos: Integer; const AParam: TParamValue; AAsNumber: Boolean);
begin
  if AAsNumber then
  begin
    { SQLT_NUM 으로: Null 은 길이 0 }
    var LWhole: TBytes;
    if AParam.Kind = pkNull then
      LumiOracle_BindNumber(AStmt, APos, nil, 0)
    else
    if TryEncodeOracleNumber(IntToStr(AParam.IntValue), LWhole) then
      LumiOracle_BindNumber(AStmt, APos, @LWhole[0], Length(LWhole));
    Exit;
  end;

  { TConnectionCommon.BindParams 와 동일한 Kind 매핑을 단건(위치 지정) 바인드로 재사용. }
  case AParam.Kind of
    pkNull:
      LumiOracle_BindNull(AStmt, APos);
    pkInteger, pkBoolean:
      LumiOracle_BindInt64(AStmt, APos, AParam.IntValue);
    pkFloat:
      begin
        { 주의: 글로 바인드하면 세션의 NLS_NUMERIC_CHARACTERS 를 거친다 — ',.' 인 세션은 1234.56 을 거부했다
          (ORA-01722). NUMBER 의 바이트로 넘긴다. NUMBER 로 적을 수 없는 값(1E200, NaN)만 예전처럼 글로 간다. }
        var LText := AParam.Value;
        if not AParam.IsDecimal and IsFiniteNumber(AParam.FloatValue) then
          LText := ShortestDoubleText(AParam.FloatValue);

        var LNumber: TBytes;
        if TryEncodeOracleNumber(LText, LNumber) then
          LumiOracle_BindNumber(AStmt, APos, @LNumber[0], Length(LNumber))
        else
        if AParam.IsDecimal then
          LumiOracle_BindText(AStmt, APos, PWideChar(AParam.Value))
        else
          LumiOracle_BindDouble(AStmt, APos, AParam.FloatValue);
      end;
    pkBlob:
    begin
      if Length(AParam.BlobData) > 0 then
      begin
        LumiOracle_BindBlob(AStmt, APos, @AParam.BlobData[0], Length(AParam.BlobData));
      end
      else
      begin
        LumiOracle_BindNull(AStmt, APos);
      end;
    end;
    pkDateTime:
    begin
      { 주의: 글로 바인드하면 세션 형식을 거친다 — 밀리초가 붙은 값은 DATE 열이 거부했고(ORA-01830),
        TIMESTAMP WITH TIME ZONE 열은 형식이 없어 실패했다(ORA-01843). TIMESTAMP 값으로 넘기면 서버가
        열 타입에 맞춘다. }
      var LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilliSecond: Word;
      DecodeDateTime(AParam.DateValue, LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilliSecond);
      LumiOracle_BindTimestamp(AStmt, APos, LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilliSecond);
    end;
    pkText:
      LumiOracle_BindText(AStmt, APos, PWideChar(AParam.Value));
  end;
end;

function TOracleConnection.IndexOfParamName(const AParams: TArray<TParamValue>; const AName: string): Integer;
begin
  Result := -1;
  for var I := 0 to High(AParams) do
  begin
    if SameText(AParams[I].Name, AName) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TOracleConnection.ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; out AOrdered: TArray<TParamValue>): string;
var
  LOrdered: TList<TParamValue>;
begin
  { :name → :1, :2, ... 치환 — 토크나이저로 문자열 리터럴/주석 보호.
    Oracle bind 는 positional 이므로 :N 은 AParams 인덱스가 아니라 SQL 출현
    순서대로 연속 부여한다. 미사용 파라미터로 :N 갭이 생기면 bind position 이
    어긋나 ORA 오류/오바인딩이 발생하므로, AOrdered 를 출현 순서 목록으로 반환. }
  LOrdered := TList<TParamValue>.Create;
  try
    Result := TConnectionCommon.ReplaceNamedParams(ASQL, AParams,
      function(AIdx: Integer): string
      begin
        LOrdered.Add(AParams[AIdx - 1]);
        Result := ':' + IntToStr(LOrdered.Count);
      end);
    AOrdered := LOrdered.ToArray;
  finally
    LOrdered.Free;
  end;
end;

function TOracleConnection.DoQuery(const ASQL: string): IQueryResult;
var
  LResult: TOracleQueryResult;
  LStmt: HOracleStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
begin
  LResult := TOracleQueryResult.Create;
  Result := LResult;
  LSW := TStopwatch.StartNew;

  LRC := LumiOracle_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt);
  if LRC <> LumiOracle_OK then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := string(LumiOracle_GetErrorMessage(FDatabase.Handle));
    LResult.FErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  try
    LColCount := LumiOracle_ColumnCount(LStmt);
    LResult.FIsSelect := LColCount > 0;
    LResult.FSuccess := True;

    { 컬럼 정보 }
    SetLength(LResult.FColumns, LColCount);
    SetLength(LResult.FColumnKinds, LColCount);

    { 컬럼별 Kind 확정 여부 — NULL 이 아닌 첫 값에서 1회만 판정한다.
      첫 행이 NULL 이면 다음 행에서 갱신되도록 컬럼 단위 플래그를 둔다. }
    var LKindResolved: TArray<Boolean>;
    SetLength(LKindResolved, LColCount);
    for var I := 0 to LColCount - 1 do
    begin
      LResult.FColumns[I] := string(LumiOracle_ColumnName(LStmt, I));
      LResult.FColumnKinds[I] := ckText;
      LKindResolved[I] := False;
    end;

    { 행 데이터 }
    while True do
    begin
      LRC := LumiOracle_Step(LStmt);
      if LRC = LumiOracle_DONE then
        Break;

      if LRC <> LumiOracle_ROW then
      begin
        LResult.FErrorMessage := string(LumiOracle_GetErrorMessage(FDatabase.Handle));
        LResult.FErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
        LResult.FSuccess := False;
        Break;
      end;

      var LRow: TArray<string>;
      SetLength(LRow, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        if LumiOracle_ColumnIsNull(LStmt, I) <> 0 then
          LRow[I] := NULL_MARKER
        else
        begin
          var LColType := LumiOracle_ColumnType(LStmt, I);
          var LText := LumiOracle_ColumnText(LStmt, I);
          if LText <> nil then
            LRow[I] := string(LText)
          else
            LRow[I] := '';

          { 컬럼 타입 — NULL 이 아닌 첫 값에서 컬럼별 1회 판정.
            첫 행이 NULL 인 컬럼도 이후 행에서 정상 분류된다. }
          if not LKindResolved[I] then
          begin
            case LColType of
              LumiOracle_INTEGER: LResult.FColumnKinds[I] := ckInteger;
              LumiOracle_FLOAT:   LResult.FColumnKinds[I] := ckFloat;
              LumiOracle_BLOB:    LResult.FColumnKinds[I] := ckBlob;
              LumiOracle_DATE, LumiOracle_DATETIME: LResult.FColumnKinds[I] := ckDate;
            else
              LResult.FColumnKinds[I] := ckText;
            end;

            LKindResolved[I] := True;
          end;
        end;
      end;

      LResult.FRows.Add(LRow);
    end;

    LResult.FChanges := LumiOracle_AffectedRows(FDatabase.Handle);
  finally
    LumiOracle_Finalize(LStmt);
  end;

  LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
end;

function TOracleConnection.DoQueryInt(const ASQL: string): Int64;
var
  LStmt: HOracleStmt;
begin
  Result := 0;

  if LumiOracle_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiOracle_OK then
    TConnectionCommon.QueryFailed(LumiOracle_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiOracle_Step(LStmt);
    if LStep = LumiOracle_ROW then
      Result := LumiOracle_ColumnInt64(LStmt, 0)
    else
    if LStep <> LumiOracle_DONE then
      TConnectionCommon.QueryFailed(LumiOracle_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiOracle_Finalize(LStmt);
  end;
end;

function TOracleConnection.DoQueryStr(const ASQL: string): string;
var
  LStmt: HOracleStmt;
begin
  Result := '';

  if LumiOracle_Prepare(FDatabase.Handle, PWideChar(ASQL), LStmt) <> LumiOracle_OK then
    TConnectionCommon.QueryFailed(LumiOracle_GetErrorMessage(FDatabase.Handle), ASQL);

  try
    var LStep := LumiOracle_Step(LStmt);
    if LStep = LumiOracle_ROW then
    begin
      var LText := LumiOracle_ColumnText(LStmt, 0);
      if LText <> nil then
        Result := string(LText);
    end
    else
    if LStep <> LumiOracle_DONE then
      TConnectionCommon.QueryFailed(LumiOracle_GetErrorMessage(FDatabase.Handle), ASQL);
  finally
    LumiOracle_Finalize(LStmt);
  end;
end;

function IsOracleRowId(const AKey: string): Boolean;
var
  LCh: Char;
begin
  Result := Length(AKey) = 18;
  if not Result then
  begin
    Exit;
  end;

  for LCh in AKey do
    if not CharInSet(LCh, ['A'..'Z', 'a'..'z', '0'..'9', '+', '/']) then
      Exit(False);
end;

function TOracleConnection.ReadBlobPart(AStmt: HOracleStmt; AResult: TQueryResult; ACol: Integer): Boolean;
const
  { 크기를 주지 않은 읽기의 한도. 넘으면 오류: 잘라서 주면 온전한 것으로 보인다 }
  MostWithoutSize = 256 * 1024 * 1024;
begin
  Result := False;
  var Part := Default(TSqlBlobData);
  Part.Row := AResult.Rows.Count;
  Part.Col := ACol;
  Part.Size := LumiOracle_ColumnLength(AStmt, ACol);
  if Part.Size < 0 then
  begin
    AResult.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
    Exit;
  end;

  var Count := Max(Int64(0), Part.Size - FPartOffset);
  if FPartSize >= 0 then
    Count := Min(Count, FPartSize)
  else
  if Count > MostWithoutSize then
  begin
    AResult.ErrorMessage := SRes(@SOracleBlobTooLarge, [MostWithoutSize div (1024 * 1024)]);
    Exit;
  end;

  if Count > 0 then
  begin
    Count := Min(Count, Int64(MaxInt));
    SetLength(Part.Data, Count);
    var Received := 0;
    if LumiOracle_ReadPart(AStmt, ACol, FPartOffset, @Part.Data[0], Integer(Count), Received) <> LumiOracle_OK then
    begin
      AResult.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Exit;
    end;
    SetLength(Part.Data, Received);
  end;
  AResult.BlobList.Add(Part);
  Result := True;
end;

function TOracleConnection.ReadBlobCell(AStmt: HOracleStmt; AResult: TQueryResult; ACol: Integer;
  const ASourceTable, ASourceColumn, ARowKey: string; AKeep: TBlobKeep; out ACell: string): Boolean;
begin
  Result := False;
  ACell := '(BLOB)';
  if FReadsPart then
    Exit(ReadBlobPart(AStmt, AResult, ACol));

  { the length first: the bytes are asked for only when they are kept }
  var LSize := LumiOracle_ColumnBytes(AStmt, ACol);
  if LSize < 0 then
  begin
    AResult.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
    Exit;
  end;

  if LSize = 0 then
    Exit(True);

  var LBlob := Default(TSqlBlobData);
  LBlob.Row := AResult.Rows.Count;
  LBlob.Col := ACol;
  LBlob.SourceTable := ASourceTable;
  LBlob.SourceColumn := ASourceColumn;
  LBlob.RowKey := ARowKey;
  if (AKeep = bkAll) or ((AKeep = bkUnlessFoundAgain) and KeepsBlobBytes(LSize, ARowKey)) or
     ((AKeep = bkBySize) and KeepsBlobBytes(LSize)) then
  begin
    var LBytes := LumiOracle_ColumnBlob(AStmt, ACol);
    { how many there are at LBytes }
    LSize := LumiOracle_ColumnBytes(AStmt, ACol);
    if (LBytes = nil) or (LSize <= 0) then
    begin
      AResult.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Exit;
    end;

    SetLength(LBlob.Data, LSize);
    Move(LBytes^, LBlob.Data[0], LSize);
  end;

  LBlob.Size := LSize;
  ACell := Format('(BLOB %s)', [FormatHumanBytes(LSize)]);
  AResult.BlobList.Add(LBlob);
  Result := True;
end;

function TOracleConnection.DoQueryResult(const ASQL: string): TQueryResult;
var
  LStmt: HOracleStmt;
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

  { BLOB Lazy — 단일 테이블 SELECT 면 Oracle ROWID 컬럼 자동 부가. }
  LSourceTable := '';
  LRowIdColIdx := -1;
  if (FInternalQueryDepth = 0) and IsSingleTableSelect(ASQL, LSourceTable) then
    LFinalSQL := InjectColumnAfterSelect(ASQL, 'ROWID', ROWID_HIDDEN_COL)
  else
    LFinalSQL := ASQL;

  try
    LRC := LumiOracle_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
    if LRC <> LumiOracle_OK then
    begin
      if LFinalSQL <> ASQL then
      begin
        { 재-prepare 전 첫 시도의 부분 할당 핸들을 방어적으로 정리.
          드라이버가 실패 경로에서 stmt 를 nil 로 보장하지 않을 수 있어 누수를 막는다. }
        if LStmt <> nil then
        begin
          LumiOracle_Finalize(LStmt);
          LStmt := nil;
        end;

        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiOracle_Prepare(FDatabase.Handle, PWideChar(LFinalSQL), LStmt);
      end;
    end;

    if LRC <> LumiOracle_OK then
    begin
      Result.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Exit;
    end;

    try
      LColCount := LumiOracle_ColumnCount(LStmt);

      { 컬럼 정보 수집 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiOracle_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LCols[I].DeclType := DeclTypeOf(LStmt, I);

        TConnectionCommon.ReadRoundedDigits(OracleDll, 'LumiOracle_ColumnRoundedDigits', LStmt, I, LCols[I]);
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
      var Sources := SourceColumns(ASQL, LCols, LRowIdColIdx, ncUpper);

      { 행 데이터 페치 }
      while True do
      begin
        LRC := LumiOracle_Step(LStmt);
        if LRC = LumiOracle_DONE then
          Break;

        if LRC <> LumiOracle_ROW then
        begin
          Result.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
          Exit;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiOracle_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          begin
            var LColType := LumiOracle_ColumnType(LStmt, I);
            if (LColType = LumiOracle_BLOB) then
            begin
              var LRowKey := '';
              if (LSourceTable <> '') and (Sources[I] <> '') then
              begin
                LText := LumiOracle_ColumnText(LStmt, LRowIdColIdx);
                { an index-organized table has another kind ("*BAFA...") that is not looked up again: without a key the
                  bytes are kept }
                if (LText <> nil) and IsOracleRowId(LText) then
                  LRowKey := LText;
              end;

              { 내부 SELECT(ReadBlobChunk/GetBlobSize) 는 크기와 무관하게 항상 전체 바이트를 채운다: ROWID 메타가
                없어 나중에 다시 읽을 수 없다. }
              var LKeep := if FInternalQueryDepth > 0 then bkAll else bkUnlessFoundAgain;
              if not ReadBlobCell(LStmt, Result, I, LSourceTable, Sources[I], LRowKey, LKeep, LRow[I]) then
                Exit;
            end
            else
            begin
              LText := LumiOracle_ColumnText(LStmt, I);
              if LText <> nil then
                LRow[I] := LText
              else
                LRow[I] := '';
            end;
          end;
        end;

        Result.Rows.Add(LRow);
      end;

      Result.Changes := LumiOracle_AffectedRows(FDatabase.Handle);
      Result.Success := True;
    finally
      LumiOracle_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    { LumiOracle_Prepare 는 raw 핸들로 동작해 Database.Execute 를 우회하므로 DDL 무효화를
      여기서 보장한다. 실패한 statement 도 무효화 — DDL 이 부분 적용된 뒤 에러일 수
      있어 캐시를 보수적으로 버린다. finally 에 두어 prepare/Step 실패 Exit 경로에서도
      누락 없이 호출되게 한다. }
    if TConnectionCommon.IsDDLStatement(ASQL) then
      FDatabase.InvalidateSchemaCache;
  end;
end;

const
  { ORA-00932: inconsistent datatypes }
  InconsistentDatatypes = 932;

function TOracleConnection.RunBound(const ASQL, ANumberedSql: string; const AOrdered: TArray<TParamValue>;
  const AAsNumber: TArray<Boolean>; out AErrorCode: Integer): TQueryResult;
var
  LStmt: HOracleStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
  LRow: TArray<string>;
  LText: PWideChar;
begin
  AErrorCode := 0;
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  try
    LRC := LumiOracle_Prepare(FDatabase.Handle, PWideChar(ANumberedSql), LStmt);
    if LRC <> LumiOracle_OK then
    begin
      Result.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Exit;
    end;

    try
      { 파라미터 바인딩 — Kind 별 디스패치 (공통 헬퍼). AOrdered = SQL :N 출현 순서. }
      { 주의: 공통 BindParams 가 아니라 제 것으로 바인드한다 — 날짜는 글이 아니라 값으로 가야 한다(BindOneInParam) }
      for var LParamIndex := 0 to High(AOrdered) do
      begin
        BindOneInParam(LStmt, LParamIndex + 1, AOrdered[LParamIndex], AAsNumber[LParamIndex]);
      end;

      LColCount := LumiOracle_ColumnCount(LStmt);

      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiOracle_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LCols[I].DeclType := DeclTypeOf(LStmt, I);

        TConnectionCommon.ReadRoundedDigits(OracleDll, 'LumiOracle_ColumnRoundedDigits', LStmt, I, LCols[I]);
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      while True do
      begin
        LRC := LumiOracle_Step(LStmt);
        if LRC = LumiOracle_DONE then
          Break;

        if LRC <> LumiOracle_ROW then
        begin
          Result.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
          AErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
          Break;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          if LumiOracle_ColumnIsNull(LStmt, I) <> 0 then
            LRow[I] := NULL_MARKER
          else
          if LumiOracle_ColumnType(LStmt, I) = LumiOracle_BLOB then
          begin
            { 바이너리 열은 바이트로(파라미터가 없는 조회와 같은 길): 글로만 읽어 AsBytes 가 비거나 틀렸다 }
            if not ReadBlobCell(LStmt, Result, I, '', LCols[I].Name, '', bkAll, LRow[I]) then
            begin
              AErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
              Exit;
            end;
          end
          else
          begin
            LText := LumiOracle_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;
        Result.Rows.Add(LRow);
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiOracle_AffectedRows(FDatabase.Handle);
      end;
    finally
      LumiOracle_Finalize(LStmt);
    end;
  finally
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    { raw 핸들 우회 경로 — DDL 무효화 보장. prepare 실패 Exit 경로에서도
      누락되지 않도록 finally 에서 호출한다. }
    if TConnectionCommon.IsDDLStatement(ASQL) then
      FDatabase.InvalidateSchemaCache;
  end;
end;

function TOracleConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  if Length(AParams) = 0 then
    Exit(DoQueryResult(ASQL));

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음 }
  var LOrdered: TArray<TParamValue>;
  var LSQL := ReplaceNamedParams(ASQL, AParams, LOrdered);

  var LAsNumber: TArray<Boolean>;
  SetLength(LAsNumber, Length(LOrdered));
  var LErrorCode: Integer;
  Result := RunBound(ASQL, LSQL, LOrdered, LAsNumber, LErrorCode);
  if (LErrorCode = InconsistentDatatypes) and NumbersInValues(LSQL, LOrdered, LAsNumber) then
  begin
    var LAgain := RunBound(ASQL, LSQL, LOrdered, LAsNumber, LErrorCode);
    if LAgain.ErrorMessage = '' then
    begin
      Result.Free;
      Result := LAgain;
    end
    else
      { 그래도 안 되면 처음 오류가 진짜 까닭이다 }
      LAgain.Free;
  end;
end;

{ 정수와 Null 은 글로 바인드한다(varchar2 열과의 비교가 그대로다). coalesce(:a, 0) 과 case ... else 0 은 글과 수를 섞지
  못해 ORA-00932 로 거절하는데, 문장을 풀 때 나는 오류라 아무것도 실행되지 않았다 — 그 자리의 것만 NUMBER 로 다시 묶는다. }
function TOracleConnection.NumbersInValues(const ANumberedSql: string; const AOrdered: TArray<TParamValue>;
  var AAsNumber: TArray<Boolean>): Boolean;
begin
  Result := False;
  { PL/SQL 블록은 앞부분이 이미 돌았을 수 있다 }
  var LWord := ANumberedSql.TrimLeft.Split([' ', #9, #13, #10, '('])[0];
  if not MatchText(LWord, ['select', 'with', 'insert', 'update', 'delete', 'merge']) then
    Exit;

  var LScan := ScanNumberUses(ANumberedSql, ndOracle, Length(AOrdered));
  for var I := 0 to High(AOrdered) do
  begin
    AAsNumber[I] := (AOrdered[I].Direction = pdIn) and (AOrdered[I].Kind in [pkNull, pkInteger, pkBoolean]) and
      LScan.Places[I].InValue;
    Result := Result or AAsNumber[I];
  end;
end;

function TOracleConnection.DoExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
var
  LStmt: HOracleStmt;
  LSQL: string;
  LOrdered: TArray<TParamValue>;
  LAsNumber: TArray<Boolean>;
  LErrorCode: Integer;
  LErrorMessage: string;

  { 준비하고 바인드해 실행한다. False = 실패(LErrorCode, LErrorMessage)이고 LStmt 는 풀렸다 }
  function BindAndStep: Boolean;
  begin
    if LumiOracle_Prepare(FDatabase.Handle, PWideChar(LSQL), LStmt) <> LumiOracle_OK then
    begin
      LErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
      LErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Exit(False);
    end;

    { IN 파라미터는 위치별 바인드, OUT 파라미터는 슬롯 등록. }
    for var I := 0 to High(LOrdered) do
    begin
      var LPos := I + 1; { 1-based }
      if LOrdered[I].Direction = pdIn then
      begin
        BindOneInParam(LStmt, LPos, LOrdered[I], LAsNumber[I]);
      end
      else
      begin
        case LOrdered[I].Kind of
          pkInteger, pkBoolean:
            LumiOracle_BindOutInt64(LStmt, LPos);
          pkFloat:
            LumiOracle_BindOutDouble(LStmt, LPos);
        else
          LumiOracle_BindOutText(LStmt, LPos, 4000);
        end;
      end;
    end;

    { 실행(지연 실행 유발). RETURNING ... INTO 는 결과셋이 없는 DML 이므로 Step 1회로 충분. }
    var LStep := LumiOracle_Step(LStmt);
    Result := (LStep = LumiOracle_DONE) or (LStep = LumiOracle_ROW);
    if not Result then
    begin
      LErrorCode := LumiOracle_GetErrorCode(FDatabase.Handle);
      LErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      LumiOracle_Finalize(LStmt);
    end;
  end;

begin
  { OUT 파라미터가 없으면 base(IN 전용) 경로로 위임한다 — QueryResult 파라미터 오버로드와 동일 실행. }
  var LHasOut := False;
  for var I := 0 to High(AParams) do
  begin
    if AParams[I].Direction <> pdIn then
    begin
      LHasOut := True;
      Break;
    end;
  end;

  if not LHasOut then
  begin
    Exit(inherited DoExecuteBound(ASQL, AParams));
  end;

  CloseCursor; { 스트리밍 커서 열려 있으면 먼저 닫음(QueryResult 파라미터 오버로드와 동일) }

  { :name → :1, :2, ... positional 치환 (IN·OUT 모두 SQL 출현 순서대로) — 기존 인스턴스 헬퍼 재사용.
    OUT 파라미터도 RETURNING ... INTO :out_name 형태로 SQL 텍스트에 등장하므로 이름 매칭에 자동 포함된다. }
  LSQL := ReplaceNamedParams(ASQL, AParams, LOrdered);

  SetLength(LAsNumber, Length(LOrdered));
  if not BindAndStep then
  begin
    { 정수와 Null 을 글과 섞지 못한다는 오류면 NUMBER 로 한 번 더 }
    var LFirstCode := LErrorCode;
    var LFirstMessage := LErrorMessage;
    if (LFirstCode <> InconsistentDatatypes) or not NumbersInValues(LSQL, LOrdered, LAsNumber) or not BindAndStep then
      raise EOracleError.Create(LFirstCode, LFirstMessage);
  end;

  try
    Result := LumiOracle_AffectedRows(FDatabase.Handle);

    { OUT 값 회수 → AParams 갱신(LOrdered 는 AParams 원소의 사본이므로 이름으로 원본 위치를 되찾는다). }
    for var I := 0 to High(LOrdered) do
    begin
      if LOrdered[I].Direction = pdIn then
      begin
        Continue;
      end;

      var LPos := I + 1;
      var LIdx := IndexOfParamName(AParams, LOrdered[I].Name);
      if LIdx < 0 then
      begin
        Continue;
      end;

      if LumiOracle_GetOutIsNull(LStmt, LPos) <> 0 then
      begin
        AParams[LIdx].IsNull := True;
      end
      else
      begin
        AParams[LIdx].IsNull := False;
        case AParams[LIdx].Kind of
          pkInteger, pkBoolean:
            AParams[LIdx].IntValue := LumiOracle_GetOutInt64(LStmt, LPos);
          pkFloat:
            begin
              AParams[LIdx].FloatValue := LumiOracle_GetOutDouble(LStmt, LPos);
              // 회수 버퍼는 글자다 — 서버가 준 십진수를 그대로 함께 돌려준다
              AParams[LIdx].Value := LumiOracle_GetOutText(LStmt, LPos);
              var LNumber: Double;
              AParams[LIdx].IsDecimal := TryStrToFloat(AParams[LIdx].Value, LNumber, TFormatSettings.Invariant);
            end;
        else
          begin
            var LText := LumiOracle_GetOutText(LStmt, LPos);
            if LText <> nil then
              AParams[LIdx].Value := LText
            else
              AParams[LIdx].Value := '';
          end;
        end;
      end;
    end;
  finally
    LumiOracle_Finalize(LStmt);

    { raw 핸들 우회 경로 — DDL 무효화 보장(QueryResult 파라미터 오버로드와 동일 정책). }
    if TConnectionCommon.IsDDLStatement(ASQL) then
      FDatabase.InvalidateSchemaCache;
  end;
end;

function TOracleConnection.FetchRows(AStmt: HOracleStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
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
    LRC := LumiOracle_Step(AStmt);
    if LRC = LumiOracle_DONE then
      Break;

    if LRC <> LumiOracle_ROW then
    begin
      AResult.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
      Break;
    end;

    SetLength(LRow, AColCount);
    for var I := 0 to AColCount - 1 do
    begin
      var LIsNull := LumiOracle_ColumnIsNull(AStmt, I) <> 0;
      if not LIsNull and (LumiOracle_ColumnType(AStmt, I) = LumiOracle_BLOB) then
      begin
        { 페이징 커서 — rowid 메타 없음, SourceTable/RowKey 비움. }
        if not ReadBlobCell(AStmt, AResult, I, '', '', '', bkBySize, LRow[I]) then
          Exit;
        Continue;
      end;

      LText := nil;
      if not LIsNull then
        LText := LumiOracle_ColumnText(AStmt, I);
      TConnectionCommon.DecodeCell(AResult, LRow[I], I, LIsNull, False, nil, 0, LText);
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

function TOracleConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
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
      LRC := LumiOracle_Prepare(FDatabase.Handle, PWideChar(ASQL), FCursorStmt);
      if LRC <> LumiOracle_OK then
      begin
        Result.ErrorMessage := LumiOracle_GetErrorMessage(FDatabase.Handle);
        FCursorStmt := nil;
        Exit;
      end;

      FCursorColCount := LumiOracle_ColumnCount(FCursorStmt);
      SetLength(FCursorCols, FCursorColCount);
      for var I := 0 to FCursorColCount - 1 do
      begin
        LText := LumiOracle_ColumnName(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].Name := LText
        else
          FCursorCols[I].Name := Format('col%d', [I]);

        FCursorCols[I].DeclType := DeclTypeOf(FCursorStmt, I);

        TConnectionCommon.ReadRoundedDigits(OracleDll, 'LumiOracle_ColumnRoundedDigits', FCursorStmt, I, FCursorCols[I]);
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
        LumiOracle_Finalize(FCursorStmt);
        FCursorStmt := nil;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := LumiOracle_AffectedRows(FDatabase.Handle);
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

function TOracleConnection.FetchMore(AMaxRows: Integer): TQueryResult;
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
    { FetchRows 가 Step 오류 시 ErrorMessage 를 채운다 — 성공으로 마스킹하면 조용한
      절단이 되므로 QueryResultPaged 와 동일하게 오류 없을 때만 Success 를 세운다. }
    if Result.ErrorMessage = '' then
    begin
      Result.Success := True;
    end;

    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    if not LHasMore then
    begin
      LumiOracle_Finalize(FCursorStmt);
      FCursorStmt := nil;
    end;
  except
    { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
    CloseCursor;
    FreeAndNil(Result);
    raise;
  end;
end;

procedure TOracleConnection.CloseCursor;
begin
  if FCursorStmt <> nil then
  begin
    LumiOracle_Finalize(FCursorStmt);
    FCursorStmt := nil;
  end;
end;

function TOracleConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  Result := TConnectionCommon.QueryMultiResult(Self, ASQL);
end;

function TOracleConnection.DrainServerMessages: string;
var
  LRaw: string;
begin
  Result := '';
  if (FDatabase = nil) or not FDatabase.Connected then
    Exit;

  { Oracle 은 DBMS_OUTPUT.PUT_LINE 결과를 LumiOracle_ReadDbmsOutput 로 폴링 (줄바꿈 구분 텍스트).
    각 라인은 'NOTICE\t\t<msg>' 포맷으로 변환해 통일. }
  try
    LRaw := FDatabase.ReadDbmsOutput;
  except
    on E: Exception do
    begin
      ODS('[Oracle] DrainServerMessages skipped: %s', [E.Message]);
      Exit;
    end;
  end;

  if LRaw = '' then
    Exit;

  var LSB := TStringBuilder.Create;
  try
    var LLines := LRaw.Split([string(#13#10), string(#10)]);
    var LFirst := True;
    for var L in LLines do
    begin
      if L = '' then
        Continue;

      if not LFirst then
        LSB.Append(#10);

      LFirst := False;
      LSB.Append('NOTICE'#9#9).Append(L);
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TOracleConnection.ReleaseSavepoint(const AName: string);
begin
  { Oracle 은 RELEASE SAVEPOINT 미지원 — savepoint 는 자동 만료 또는 새 SAVEPOINT 로 덮어씀.
    호환성을 위해 no-op. BeginSavepoint/RollbackToSavepoint 는 베이스 기본 구현 사용. }
end;

{ 보안 불변식: [A-Za-z0-9+/] 만 통과시키므로 SQL 에 직접 넣을 수 있다 — 이 검사를 약화시키면 안 된다. }
function BuildOracleWhere(const ARowKey: string): string;
begin
  if not IsOracleRowId(ARowKey) then
    TConnectionCommon.UnknownRowKey(ARowKey);
  Result := Format('ROWID = ''%s''', [ARowKey]);
end;

function TOracleConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
begin
  Result := nil;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
    Exit;

  if (ATable = '') or (AColumn = '') or (AOffset < 0) then
    Exit;

  { 열을 보통 SELECT 로 고르고, 조각은 로케이터로 읽는다(ReadBlobPart).
    주의: DBMS_LOB.SUBSTR 를 SQL 에서 부르면 2,000 바이트(RAW 의 한도)를 넘는 조각이 ORA-06502 이고, 나누면 왕복이 수천 번이다. }
  var Sql := Format('SELECT "%s" FROM "%s" WHERE %s', [AColumn.Replace('"', '""'), ATable.Replace('"', '""'),
    BuildOracleWhere(ARowKey)]);
  var Answer: TQueryResult;
  { 내부 SELECT — BLOB lazy 주입 차단. 재진입 카운터로 중첩에도 안전. }
  Inc(FInternalQueryDepth);
  FReadsPart := True;
  FPartOffset := AOffset;
  FPartSize := ASize;
  try
    Answer := QueryResult(Sql);
  finally
    FReadsPart := False;
    Dec(FInternalQueryDepth);
  end;

  try
    TConnectionCommon.CheckBlobRow(Answer, ARowKey, Sql);
    if not MatchStr(Answer.Columns[0].DeclType, ['BLOB', 'RAW']) then
      TConnectionCommon.NotBlobColumn(AColumn);
    if Answer.BlobList.Count > 0 then
    begin
      Result := Answer.BlobList[0].Data;
      TConnectionCommon.CheckBlobPart(Length(Result), Answer.BlobList[0].Size, AOffset, ASize, ARowKey);
    end;
  finally
    Answer.Free;
  end;
end;

function TOracleConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
var
  LSql: string;
  LResult: TQueryResult;
begin
  Result := -1;
  if (FDatabase = nil) or not FDatabase.Connected or (ARowKey = '') then
  begin
    Exit;
  end;

  if (ATable = '') or (AColumn = '') then
  begin
    Exit;
  end;

  LSql := Format('SELECT DBMS_LOB.GETLENGTH("%s") FROM "%s" WHERE %s',
    [StringReplace(AColumn, '"', '""', [rfReplaceAll]),
     StringReplace(ATable, '"', '""', [rfReplaceAll]),
     BuildOracleWhere(ARowKey)]);
  { 내부 SELECT — BLOB lazy 주입 차단. 재진입 카운터로 중첩에도 안전. }
  Inc(FInternalQueryDepth);
  try
    LResult := QueryResult(LSql);
  finally
    Dec(FInternalQueryDepth);
  end;
  try
    TConnectionCommon.CheckBlobRow(LResult, ARowKey, LSql);
    Result := StrToInt64Def(LResult.Rows[0][0], -1);
  finally
    LResult.Free;
  end;
end;

{$ENDREGION}

var
  OracleConnectionTexts: array[0..3] of TResStringItem;

initialization
  OracleConnectionTexts[0].Res := @SOracleTransactionStartFailedNoConnection; OracleConnectionTexts[0].Name := 'SOracleTransactionStartFailedNoConnection';
  OracleConnectionTexts[1].Res := @SOracleCommitFailedNoConnection; OracleConnectionTexts[1].Name := 'SOracleCommitFailedNoConnection';
  OracleConnectionTexts[2].Res := @SOracleRollbackFailedNoConnection; OracleConnectionTexts[2].Name := 'SOracleRollbackFailedNoConnection';
  OracleConnectionTexts[3].Res := @SOracleBlobTooLarge; OracleConnectionTexts[3].Name := 'SOracleBlobTooLarge';
  RegisterLangStrings('Data.Sql.Oracle.Connection', OracleConnectionTexts);

finalization
  UnregisterLangStrings(OracleConnectionTexts);

end.
