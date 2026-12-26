/// <summary>
///   SQLite IDatabaseConnection 구현. TSQLiteDatabase를 래핑합니다.
/// </summary>
unit Data.Sql.SQLite.Connection;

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
  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Database,
  Data.Sql.SQLite.Query;
{$ENDREGION}

type
  /// <summary>
  ///   SQLite IQueryResult 구현 (간이 쿼리용)
  /// </summary>
  TSQLiteQueryResult = class(TBaseQueryResult)
  end;

  /// <summary>
  ///   SQLite IDatabaseConnection 구현
  /// </summary>
  TSQLiteConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable)
  private
    FDatabase: TSQLiteDatabase;
    FOwnsDatabase: Boolean;
    FCursorStmt: HSQLiteStmt;
    FCursorCols: TArray<TResultColumn>;
    FCursorColCount: Integer;
    // 이 연결이 쥔 쓰기 문 — 트랜잭션이 끝나면 놓는다. nil 이면 쥐지 않았다.
    FWriteGate: TObject;

    procedure AcquireWriteGate;
    procedure ReleaseWriteGate;
    function  FetchRows(AStmt: HSQLiteStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
    { FDatabase 가 살아있고 연결된 핸들을 보유하는지 확인. 외부 소유(AOwnsDatabase=False)
      DB 가 먼저 해제되었거나 Close 직후 호출 시 nil 핸들 역참조를 막는다. }
    function  EnsureOpenHandle(out AHandle: HSQLiteDB): Boolean;
    function OpenBlobOfRow(const ATable, AColumn: string; ARowId: Int64): HSQLiteBlob;
  protected
    { TBaseConnection 훅 — 타입이 있는 FDatabase 위임. }
    function  DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    { 문장 실행 — 공개 메서드(추적 포함)는 TBaseConnection 의 것. }
    /// <summary>SQL 한 문을 실행해 결과 행을 문자열로 담고 실행 상태를 포함한 인터페이스를 반환합니다.</summary>
    /// <remarks>BLOB 셀에는 바이트 데이터 대신 크기 표시를 담습니다.</remarks>
    function  DoQuery(const ASQL: string): IQueryResult; override;
    /// <summary>SQL 결과의 첫 행 첫 열을 64비트 정수로 읽습니다.</summary>
    /// <remarks>행이 없거나 NULL 이면 0입니다. 미연결이거나 문장이 실패하면 예외를 냅니다.</remarks>
    function  DoQueryInt(const ASQL: string): Int64; override;
    /// <summary>SQL 결과의 첫 행 첫 열을 문자열로 읽습니다.</summary>
    /// <remarks>행이 없거나 NULL 이면 빈 문자열입니다. 미연결이거나 문장이 실패하면 예외를 냅니다.</remarks>
    function  DoQueryStr(const ASQL: string): string; override;
    /// <summary>SQL 한 문을 실행해 전체 결과 행과 실행 상태를 결과 객체에 담아 반환합니다.</summary>
    function  DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    /// <summary>매개변수 값을 순서대로 바인딩해 SQL 한 문을 실행하고 전체 결과 행과 실행 상태를 반환합니다.</summary>
    function  DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    /// <summary>기존 커서를 닫고 새 SQL의 첫 결과 페이지를 읽어 행 제한에 도달하면 커서를 유지합니다.</summary>
    /// <param name="AMaxRows">이번 호출의 최대 행 수입니다. 0 이하면 남은 행을 모두 읽습니다.</param>
    /// <remarks>주의: 행 제한에 도달하면 다음 행을 확인하기 전에 HasMore가 True가 되므로 다음 페이지가 비어 있을 수 있습니다.</remarks>
    function  DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    { SQLite 은 BEGIN TRANSACTION 으로 트랜잭션 시작. }
    function  BeginTransactionSQL: string; override;
    { sqlite3_get_autocommit 으로 정확 추적(SQL 우회 BEGIN 도 잡음). }
    function  InTransaction: Boolean; override;
    { SQLite rolls the whole transaction back on some errors (disk full, I/O, out of memory, an interrupt, ON CONFLICT
      ROLLBACK), after which each statement would commit by itself. sqlite3_get_autocommit tells it at no cost. }
    procedure StatementDone(const ASQL: string); override;
    function  TransactionLost: Boolean; override;
    function  RollbackIsDone: Boolean; override;
  public
    /// <summary>트랜잭션을 연다 — 같은 파일의 트랜잭션은 프로세스 안에서 차례로 들어간다.</summary>
    /// <remarks>
    ///   주의: SQLite 는 쓰는 쪽이 하나뿐이고, 연결 여럿이 다투면 바쁨 처리기가 점점 길게 자며 다시 시도해
    ///   몇 연결이 순서를 못 받는다(연결 8개·단말 50대 부하에서 p95 45ms 인데 최대 5초 — 바쁨 시간 끝까지).
    ///   그래서 같은 파일의 트랜잭션은 프로세스 안의 문(세마포어, 먼저 온 순서)을 지나 연다. 문을
    ///   <c>busy_timeout</c> 기본값(5초) 안에 얻지 못하면 문 없이 연다 — 같은 스레드가 두 연결로 트랜잭션을
    ///   겹쳐 열어도 영영 멈추지 않고 SQLite 의 바쁨 처리로 넘어간다. 메모리 DB 는 문을 쓰지 않는다.
    ///   트랜잭션 밖의 단발 쓰기는 문을 지나지 않는다.
    /// </remarks>
    procedure BeginTransaction; override;
    /// <summary>트랜잭션을 확정하고, 끝났으면 쓰기 문을 놓는다.</summary>
    procedure Commit; override;
    /// <summary>트랜잭션을 되돌리고, 끝났으면 쓰기 문을 놓는다.</summary>
    procedure Rollback; override;
    /// <summary>풀로 돌아갈 때 — 남은 트랜잭션을 되돌리고 쓰기 문을 놓는다.</summary>
    procedure ResetForReuse; override;
    constructor Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean = False);
    destructor Destroy; override;
    /// <summary>프로바이더가 데이터베이스를 해제하기 직전 — 커서를 닫고 데이터베이스 참조를 끊는다.</summary>
    procedure DetachDatabase;

    /// <summary>데이터베이스 객체에 설정된 파일 경로를 반환합니다.</summary>
    /// <returns>데이터베이스 객체가 없으면 빈 문자열입니다.</returns>
    function  GetFilePath: string;
    /// <summary>열린 커서에서 다음 결과 페이지를 읽습니다.</summary>
    /// <param name="AMaxRows">이번 호출의 최대 행 수입니다. 0 이하면 남은 행을 모두 읽습니다.</param>
    /// <returns>커서가 없거나 연결이 닫혔으면 성공으로 표시된 빈 결과를 반환합니다.</returns>
    function  FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>열린 페이징 커서의 SQLite 문 핸들을 해제합니다.</summary>
    procedure CloseCursor; override;
    /// <summary>여러 SQL 문을 순서대로 실행하고 첫 실패 결과까지 실행한 문별 결과를 배열로 반환합니다.</summary>
    /// <returns>연결이 열려 있지 않으면 nil을 반환합니다.</returns>
    function  QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
    /// <summary>SQLite에는 서버 메시지 채널이 없어 항상 빈 문자열을 반환합니다.</summary>
    function  DrainServerMessages: string;
    /// <summary>정수 rowid로 지정한 행의 BLOB에서 오프셋부터 요청한 바이트 수만큼 읽습니다.</summary>
    /// <param name="AOffset">0부터 시작하는 바이트 오프셋입니다.</param>
    /// <param name="ASize">읽을 바이트 수입니다. 음수이면 BLOB 끝까지 읽으며 요청 길이는 남은 바이트 수로 제한합니다.</param>
    function  ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>정수 rowid로 지정한 행의 BLOB 길이를 바이트 단위로 반환합니다.</summary>
    /// <returns>연결이 닫혔거나 rowid를 정수로 변환할 수 없거나 BLOB 핸들이 nil이면 -1입니다.</returns>
    function  GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>
    ///   내부 SQLite database 객체 (엔진 고유 기능용)
    /// </summary>
    property Database: TSQLiteDatabase read FDatabase;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.SQLite.Types,
  Data.Sql.Trace,
  System.Lang,
  System.Math,
  System.SyncObjs,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common,
  System.Utils;
{$ENDREGION}

const
  // DLL 의 busy_timeout 기본값과 같다 — 문에서 그보다 오래 기다리지 않는다.
  WRITE_GATE_WAIT_MS = 5000;

type
  /// <summary>DB 파일 하나의 쓰기 문 — 프로세스 안에서 그 파일의 트랜잭션을 한 번에 하나만 들인다.</summary>
  TSQLiteWriteGate = class
  public
    Semaphore: TSemaphore;
    constructor Create;
    destructor Destroy; override;
  end;

var
  // 주의: 파일마다 하나이고 프로세스가 끝날 때 푼다 — 연결이 사라져도 같은 파일의 다른 연결이 같은 문을 써야 한다.
  GWriteGates: TObjectDictionary<string, TSQLiteWriteGate> = nil;
  GWriteGatesLock: TCriticalSection = nil;

constructor TSQLiteWriteGate.Create;
begin
  inherited Create;
  Semaphore := TSemaphore.Create(nil, 1, 1, '');
end;

destructor TSQLiteWriteGate.Destroy;
begin
  Semaphore.Free;
  inherited;
end;

function WriteGateFor(const AFilePath: string): TSQLiteWriteGate;
begin
  Result := nil;
  var LPath := Trim(AFilePath);
  if (LPath = '') or SameText(LPath, ':memory:') or LPath.Contains('mode=memory') then
  begin
    Exit;
  end;

  var LKey := ExpandFileName(LPath).ToLowerInvariant;
  GWriteGatesLock.Enter;
  try
    if not GWriteGates.TryGetValue(LKey, Result) then
    begin
      Result := TSQLiteWriteGate.Create;
      GWriteGates.Add(LKey, Result);
    end;
  finally
    GWriteGatesLock.Leave;
  end;
end;

{$REGION 'TSQLiteConnection'}

procedure TSQLiteConnection.AcquireWriteGate;
begin
  if (FWriteGate <> nil) or (FDatabase = nil) then
  begin
    Exit;
  end;

  var LGate := WriteGateFor(FDatabase.FilePath);
  if (LGate <> nil) and (LGate.Semaphore.WaitFor(WRITE_GATE_WAIT_MS) = wrSignaled) then
  begin
    FWriteGate := LGate;
  end;
end;

procedure TSQLiteConnection.ReleaseWriteGate;
begin
  if FWriteGate = nil then
  begin
    Exit;
  end;

  // 주의: 세마포어라 연 스레드와 다른 스레드가 놓아도 된다(풀의 연결은 스레드를 옮겨 다닌다).
  TSQLiteWriteGate(FWriteGate).Semaphore.Release;
  FWriteGate := nil;
end;

procedure TSQLiteConnection.BeginTransaction;
begin
  AcquireWriteGate;
  try
    inherited;
  except
    ReleaseWriteGate;
    raise;
  end;
end;

procedure TSQLiteConnection.Commit;
begin
  try
    inherited;
  finally
    if not InTransaction then
    begin
      ReleaseWriteGate;
    end;
  end;
end;

procedure TSQLiteConnection.Rollback;
begin
  try
    inherited;
  finally
    if not InTransaction then
    begin
      ReleaseWriteGate;
    end;
  end;
end;

procedure TSQLiteConnection.ResetForReuse;
begin
  inherited;
  if not InTransaction then
  begin
    ReleaseWriteGate;
  end;
end;

constructor TSQLiteConnection.Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;

  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
end;

procedure TSQLiteConnection.DetachDatabase;
begin
  CloseCursor;
  ReleaseWriteGate;
  if not FOwnsDatabase then
  begin
    FDatabase := nil;
  end;
end;

destructor TSQLiteConnection.Destroy;
begin
  CloseCursor;
  ReleaseWriteGate;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

function TSQLiteConnection.EnsureOpenHandle(out AHandle: HSQLiteDB): Boolean;
begin
  AHandle := nil;
  if (FDatabase = nil) or not FDatabase.Connected or (FDatabase.Handle = nil) then
  begin
    Exit(False);
  end;

  AHandle := FDatabase.Handle;
  Result := True;
end;

function TSQLiteConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TSQLiteConnection.DoDatabaseExecute(const ASQL: string);
begin
  FDatabase.Execute(ASQL);
end;

procedure TSQLiteConnection.DoDatabaseClose;
begin
  if FDatabase <> nil then
    FDatabase.Close;
  // 닫으면 열린 트랜잭션은 SQLite 가 되돌린다 — 문도 함께 놓는다.
  ReleaseWriteGate;
end;

procedure TSQLiteConnection.DoDatabaseInterrupt;
begin
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Interrupt;
end;

function TSQLiteConnection.BeginTransactionSQL: string;
begin
  Result := 'BEGIN TRANSACTION';
end;

function TSQLiteConnection.InTransaction: Boolean;
begin
  if (FDatabase = nil) or (FDatabase.Handle = nil) then
    Exit(False);

  { sqlite3_get_autocommit: 1=autocommit ON(트랜잭션 외부), 0=tx 내부. }
  Result := LumiSqlite_IsAutoCommit(FDatabase.Handle) = 0;
end;

procedure TSQLiteConnection.StatementDone(const ASQL: string);
begin
  inherited;
  { a COMMIT or ROLLBACK the program sent as SQL ends the transaction too, and loses nothing }
  if FTxWatched then
    FTxHeld := InTransaction;
end;

function TSQLiteConnection.TransactionLost: Boolean;
begin
  if FTxWatched and FTxHeld and not FTxLost and not InTransaction then
  begin
    FTxLost := True;
    if (FTxError = '') and (FDatabase <> nil) and (FDatabase.Handle <> nil) then
      FTxError := string(LumiSqlite_GetErrorMessage(FDatabase.Handle));
  end;
  Result := inherited;
end;

function TSQLiteConnection.RollbackIsDone: Boolean;
begin
  { ROLLBACK outside a transaction is an error of its own in SQLite, which would hide the one that ended it }
  Result := inherited or TransactionLost;
end;

function TSQLiteConnection.GetFilePath: string;
begin
  if FDatabase <> nil then
    Result := FDatabase.FilePath
  else
    Result := '';
end;

function TSQLiteConnection.DoQuery(const ASQL: string): IQueryResult;
var
  LResult: TSQLiteQueryResult;
  LStmt: HSQLiteStmt;
  LRC, LColCount: Integer;
  LSW: TStopwatch;
begin
  LResult := TSQLiteQueryResult.Create;
  Result := LResult;
  LSW := TStopwatch.StartNew;

  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := 'database not connected';
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  var LTotalBefore := LumiSqlite_TotalChanges(LDb);
  LRC := LumiSqlite_PreparePrimary(LDb, PWideChar(ASQL), LStmt, nil);
  if LRC <> LumiSqlite_OK then
  begin
    LResult.FSuccess := False;
    LResult.FErrorMessage := string(LumiSqlite_GetErrorMessage(LDb));
    LResult.FErrorCode := LumiSqlite_GetErrorCode(LDb);
    LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  try
    LColCount := LumiSqlite_ColumnCount(LStmt);
    LResult.FIsSelect := LColCount > 0;
    LResult.FSuccess := True;

    { 컬럼 정보 }
    SetLength(LResult.FColumns, LColCount);
    SetLength(LResult.FColumnKinds, LColCount);

    { 컬럼별 종류 확정 여부. SQLite 는 셀 단위로 타입이 정해지므로 첫 비-NULL
      셀을 만날 때까지 종류를 미확정으로 두고, 확정 전에는 후속 행으로 보정한다. }
    var LKindResolved: TArray<Boolean>;
    SetLength(LKindResolved, LColCount);
    for var I := 0 to LColCount - 1 do
    begin
      LResult.FColumns[I] := string(LumiSqlite_ColumnName(LStmt, I));
      LResult.FColumnKinds[I] := ckNull;
      LKindResolved[I] := False;
    end;

    { 행 데이터 }
    while True do
    begin
      LRC := LumiSqlite_Step(LStmt);
      if LRC = LumiSqlite_DONE then
        Break;

      if LRC <> LumiSqlite_ROW then
      begin
        LResult.FErrorMessage := string(LumiSqlite_GetErrorMessage(LDb));
        LResult.FErrorCode := LumiSqlite_GetErrorCode(LDb);
        LResult.FSuccess := False;
        Break;
      end;

      var LRow: TArray<string>;
      SetLength(LRow, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        var LColType := LumiSqlite_ColumnType(LStmt, I);
        if LColType = LumiSqlite_NULL then
          LRow[I] := NULL_MARKER
        else
        if LColType = LumiSqlite_BLOB then
          LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LumiSqlite_ColumnBytes(LStmt, I))])
        else
        begin
          var LText := LumiSqlite_ColumnText(LStmt, I);
          if LText <> nil then
            LRow[I] := string(LText)
          else
            LRow[I] := '';
        end;

        { 컬럼 종류 — 아직 미확정인 컬럼만 비-NULL 셀로 확정한다.
          첫 행이 NULL 이어도 이후 행의 실제 타입으로 갱신된다. }
        if (not LKindResolved[I]) and (LColType <> LumiSqlite_NULL) then
        begin
          case LColType of
            LumiSqlite_INTEGER: LResult.FColumnKinds[I] := ckInteger;
            LumiSqlite_FLOAT:   LResult.FColumnKinds[I] := ckFloat;
            LumiSqlite_BLOB:    LResult.FColumnKinds[I] := ckBlob;
          else
            LResult.FColumnKinds[I] := ckText;
          end;

          LKindResolved[I] := True;
        end;
      end;
      LResult.FRows.Add(LRow);
    end;

    LResult.FChanges := TSQLiteQuery.StatementChanges(LDb, LTotalBefore);
  finally
    LumiSqlite_Finalize(LStmt);
  end;

  LResult.FElapsedMs := LSW.Elapsed.TotalMilliseconds;
end;

function TSQLiteConnection.DoQueryInt(const ASQL: string): Int64;
var
  LStmt: HSQLiteStmt;
begin
  Result := 0;
  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
    TConnectionCommon.QueryFailed(SRes(@SQueryNotConnected), ASQL);

  if LumiSqlite_PreparePrimary(LDb, PWideChar(ASQL), LStmt, nil) <> LumiSqlite_OK then
    TConnectionCommon.QueryFailed(LumiSqlite_GetErrorMessage(LDb), ASQL);

  try
    var LStep := LumiSqlite_Step(LStmt);
    if LStep = LumiSqlite_ROW then
      Result := LumiSqlite_ColumnInt64(LStmt, 0)
    else
    if LStep <> LumiSqlite_DONE then
      TConnectionCommon.QueryFailed(LumiSqlite_GetErrorMessage(LDb), ASQL);
  finally
    LumiSqlite_Finalize(LStmt);
  end;
end;

function TSQLiteConnection.DoQueryStr(const ASQL: string): string;
var
  LStmt: HSQLiteStmt;
begin
  Result := '';
  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
    TConnectionCommon.QueryFailed(SRes(@SQueryNotConnected), ASQL);

  if LumiSqlite_PreparePrimary(LDb, PWideChar(ASQL), LStmt, nil) <> LumiSqlite_OK then
    TConnectionCommon.QueryFailed(LumiSqlite_GetErrorMessage(LDb), ASQL);

  try
    var LStep := LumiSqlite_Step(LStmt);
    if LStep = LumiSqlite_ROW then
    begin
      var LText := LumiSqlite_ColumnText(LStmt, 0);
      if LText <> nil then
        Result := string(LText);
    end
    else
    if LStep <> LumiSqlite_DONE then
      TConnectionCommon.QueryFailed(LumiSqlite_GetErrorMessage(LDb), ASQL);
  finally
    LumiSqlite_Finalize(LStmt);
  end;
end;

function TSQLiteConnection.DoQueryResult(const ASQL: string): TQueryResult;
begin
  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
  begin
    Result := TQueryResult.Create;
    Result.Success := False;
    Result.ErrorMessage := 'database not connected';
    Exit;
  end;

  Result := TSQLiteQuery.Execute(LDb, ASQL);
  { TSQLiteQuery.Execute 는 raw 핸들로 동작해 Database.Execute 를 우회하므로
    DDL 무효화를 여기서 보장한다. 실패한 statement 도 무효화 — DROP/CREATE 가
    부분 적용된 뒤 에러일 수 있어 캐시를 보수적으로 버린다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TSQLiteConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
  begin
    Result := TQueryResult.Create;
    Result.Success := False;
    Result.ErrorMessage := 'database not connected';
    Exit;
  end;

  Result := TSQLiteQuery.Execute(LDb, ASQL, AParams);
  { raw 핸들 우회 경로 — DDL 무효화 보장. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
end;

function TSQLiteConnection.FetchRows(AStmt: HSQLiteStmt; AResult: TQueryResult; AColCount, AMaxRows: Integer): Boolean;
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
    LRC := LumiSqlite_Step(AStmt);
    if LRC = LumiSqlite_DONE then
      Break;

    if LRC <> LumiSqlite_ROW then
    begin
      AResult.ErrorMessage := LumiSqlite_GetErrorMessage(FDatabase.Handle);
      Break;
    end;

    SetLength(LRow, AColCount);
    for var I := 0 to AColCount - 1 do
    begin
      var LColType := LumiSqlite_ColumnType(AStmt, I);
      if LColType = LumiSqlite_NULL then
        LRow[I] := NULL_MARKER
      else
      if LColType = LumiSqlite_BLOB then
      begin
        var LBlobPtr := LumiSqlite_ColumnBlob(AStmt, I);
        var LBlobSize := LumiSqlite_ColumnBytes(AStmt, I);
        if (LBlobPtr <> nil) and (LBlobSize > 0) then
        begin
          LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LBlobSize)]);
          var LBlob: TSqlBlobData;
          LBlob.Row := AResult.Rows.Count;
          LBlob.Col := I;
          LBlob.Size := LBlobSize;
          if KeepsBlobBytes(LBlobSize) then
          begin
            SetLength(LBlob.Data, LBlobSize);
            Move(LBlobPtr^, LBlob.Data[0], LBlobSize);
          end;
          { 임계값 초과 — Data 빈 채로. 페이징 커서엔 rowid 메타가 없어 lazy 조회는
            불가하지만, 무제한 Move 로 인한 OOM/크래시를 차단한다. }
          AResult.BlobList.Add(LBlob);
        end
        else
          LRow[I] := '(BLOB 0 B)';
      end
      else
      begin
        LText := LumiSqlite_ColumnText(AStmt, I);
        if LText <> nil then
          LRow[I] := LText
        else
          LRow[I] := '';
      end;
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

function TSQLiteConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
var
  LRC: Integer;
  LSW: TStopwatch;
  LText: PWideChar;
begin
  CloseCursor;
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;

  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
  begin
    Result.Success := False;
    Result.ErrorMessage := 'database not connected';
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
    Exit;
  end;

  var LTotalBefore := LumiSqlite_TotalChanges(LDb);
  try
    try
      LRC := LumiSqlite_PreparePrimary(LDb, PWideChar(ASQL), FCursorStmt, nil);
      if LRC <> LumiSqlite_OK then
      begin
        Result.ErrorMessage := LumiSqlite_GetErrorMessage(LDb);
        FCursorStmt := nil;
        Exit;
      end;

      FCursorColCount := LumiSqlite_ColumnCount(FCursorStmt);
      SetLength(FCursorCols, FCursorColCount);
      for var I := 0 to FCursorColCount - 1 do
      begin
        LText := LumiSqlite_ColumnName(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].Name := LText
        else
          FCursorCols[I].Name := Format('col%d', [I]);

        LText := LumiSqlite_ColumnDeclType(FCursorStmt, I);
        if LText <> nil then
          FCursorCols[I].DeclType := LText
        else
          FCursorCols[I].DeclType := '';
      end;
      Result.Columns := FCursorCols;
      Result.IsSelect := FCursorColCount > 0;

      { raw 핸들 우회 경로 — DDL 이 페이징 API 로 들어와도 무효화 보장.
        보통 SELECT 전용이지만 호출자 제약이 없어 보수적으로 검사한다. }
      if TConnectionCommon.IsDDLStatement(ASQL) then
        FDatabase.InvalidateSchemaCache;

      var LHasMore := FetchRows(FCursorStmt, Result, FCursorColCount, AMaxRows);
      Result.HasMore := LHasMore;

      if not LHasMore then
      begin
        { 모든 행을 가져옴 — 커서 닫기 }
        LumiSqlite_Finalize(FCursorStmt);
        FCursorStmt := nil;
      end;

      if Result.ErrorMessage = '' then
      begin
        Result.Success := True;
        Result.Changes := TSQLiteQuery.StatementChanges(LDb, LTotalBefore);
      end;
    except
      { 페치 중 예외(OOM 등) — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
      CloseCursor;
      FreeAndNil(Result);
      raise;
    end;
  finally
    if Result <> nil then
      Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;
end;

function TSQLiteConnection.FetchMore(AMaxRows: Integer): TQueryResult;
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

  { DB 가 닫혔거나 외부에서 해제되면 FCursorStmt 로 step 하면 UAF.
    (연결 자신의 Close 경로는 base.Close 가 CloseCursor 를 먼저 호출해 핸들이
     살아있을 때 finalize 하므로 여기 도달하지 않는다. 이 경로는 외부 소유 DB 가
     이 연결을 거치지 않고 Close/Free 된 경우에만 진입한다.)
    - FDatabase 객체가 아직 살아있으면(핸들만 닫힘): SQLite 계약상 finalize 되지 않은
      stmt 가 남아있는 동안 연결 메모리는 해제되지 않으므로 finalize 는 안전하고,
      좀비 stmt 가 붙들고 있던 WAL 락/파일 핸들을 즉시 반납한다.
    - FDatabase=nil(객체 자체 해제): stmt 는 완전한 dangling 이라 finalize 도 UAF
      위험 — 이 경우엔 메타만 비운다(누수는 DB 를 임의로 해제한 외부 소유자 책임). }
  if (FDatabase = nil) or not FDatabase.Connected or (FDatabase.Handle = nil) then
  begin
    if FDatabase <> nil then
    begin
      LumiSqlite_Finalize(FCursorStmt);
    end;

    FCursorStmt := nil;
    FCursorColCount := 0;
    FCursorCols := nil;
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
    { FetchRows 는 step 오류(BUSY/인터럽트 등) 시 ErrorMessage 를 채우고 중단한다.
      QueryResultPaged 와 동일하게 오류가 없을 때만 성공으로 표시해 조용한 잘림을
      은폐하지 않는다. }
    Result.Success := Result.ErrorMessage = '';
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;

    if not LHasMore then
    begin
      LumiSqlite_Finalize(FCursorStmt);
      FCursorStmt := nil;
    end;
  except
    { 페치 중 예외 — 커서 finalize + 부분 결과 객체 해제 후 재전파. }
    CloseCursor;
    FreeAndNil(Result);
    raise;
  end;
end;

procedure TSQLiteConnection.CloseCursor;
begin
  if FCursorStmt <> nil then
  begin
    LumiSqlite_Finalize(FCursorStmt);
    FCursorStmt := nil;
  end;
end;

function TSQLiteConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  var LDb: HSQLiteDB;
  if not EnsureOpenHandle(LDb) then
  begin
    Exit(nil);
  end;

  var LStarted := TSqlTrace.Start;
  Result := TSQLiteQuery.ExecuteMulti(LDb, ASQL);
  { 여러 문장을 한 번에 보낸다 — 문장별 시간은 알 수 없어 한 건으로 남긴다. }
  if TSqlTrace.Enabled and (Length(Result) > 0) then
    TSqlTrace.Done(ASQL, nil, LStarted, Result[High(Result)]);
  { ExecuteMulti 는 raw 핸들로 세미콜론 분리 다중 statement 를 실행하므로
    Database.Execute 를 우회한다. IsDDLStatement 는 첫 토큰만 보므로 배치 내
    임의 위치의 DDL 을 놓친다 — 각 statement 를 분리해 검사한다.
    분리 중 예외가 나도 이미 받은 결과 객체가 누수되지 않도록 보호한다. }
  try
    for var LStmt in SplitSQLStatements(ASQL) do
    begin
      if TConnectionCommon.IsDDLStatement(LStmt) then
      begin
        FDatabase.InvalidateSchemaCache;
        Break;
      end;
    end;
  except
    for var LRes in Result do
    begin
      LRes.Free;
    end;

    Result := nil;
    raise;
  end;
end;

function TSQLiteConnection.DrainServerMessages: string;
begin
  // SQLite 는 정보 메시지 채널 없음.
  Result := '';
end;

{ nil: 그 값이 NULL 이다. SQLite 는 없는 행도 NULL 도 같은 오류로 알린다. }
function TSQLiteConnection.OpenBlobOfRow(const ATable, AColumn: string; ARowId: Int64): HSQLiteBlob;
begin
  try
    Result := FDatabase.BlobOpen(ATable, AColumn, ARowId, 0);
  except
    on ESQLiteError do
    begin
      var Sql := Format('SELECT "%s" IS NULL FROM main."%s" WHERE rowid = %d', [AColumn.Replace('"', '""'), ATable.Replace('"', '""'), ARowId]);
      var Found := autofree QueryResult(Sql);
      TConnectionCommon.CheckBlobRow(Found, IntToStr(ARowId), Sql);
      if Found.Rows[0][0] <> '1' then
        raise;
      Result := nil;
    end;
  end;
end;

function TSQLiteConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
var
  LBlob: HSQLiteBlob;
  LRowId: Int64;
begin
  Result := nil;
  if (FDatabase = nil) or not FDatabase.Connected then
  begin
    Exit;
  end;

  if ARowKey = '' then
    Exit;

  { SQLite rowid 는 정수 }
  if not TryStrToInt64(ARowKey, LRowId) then
    TConnectionCommon.UnknownRowKey(ARowKey);

  LBlob := OpenBlobOfRow(ATable, AColumn, LRowId);
  if LBlob = nil then
  begin
    Exit;
  end;

  try
    { BlobBytes 는 Integer 반환이지만 길이 계산은 Int64 로 수행해 절단을 피한다. }
    var LTotal: Int64 := FDatabase.BlobBytes(LBlob);
    if (AOffset < 0) or (AOffset >= LTotal) then
    begin
      Exit;
    end;

    var LToRead: Int64;
    if ASize < 0 then
      LToRead := LTotal - AOffset
    else
      LToRead := Min(ASize, LTotal - AOffset);

    { 0..남은 길이 로 클램프. }
    if LToRead <= 0 then
    begin
      Exit;
    end;

    { BlobRead 시그니처가 Integer(offset/size)이므로 범위 내임을 명시적으로 확인.
      LTotal 이 Integer 범위(SQLITE_MAX_LENGTH)이므로 통상 항상 참이지만,
      비정상 입력으로 절단 시 음수가 되는 것을 차단한다. }
    if (AOffset > High(Integer)) or (LToRead > High(Integer)) then
    begin
      Exit;
    end;

    SetLength(Result, Integer(LToRead));
    FDatabase.BlobRead(LBlob, @Result[0], Integer(LToRead), Integer(AOffset));
  finally
    FDatabase.BlobClose(LBlob);
  end;
end;

function TSQLiteConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
var
  LBlob: HSQLiteBlob;
  LRowId: Int64;
begin
  Result := -1;
  if (FDatabase = nil) or not FDatabase.Connected then
    Exit;

  if ARowKey = '' then
    Exit;

  if not TryStrToInt64(ARowKey, LRowId) then
    TConnectionCommon.UnknownRowKey(ARowKey);

  LBlob := OpenBlobOfRow(ATable, AColumn, LRowId);
  if LBlob = nil then
    Exit;

  try
    Result := FDatabase.BlobBytes(LBlob);
  finally
    FDatabase.BlobClose(LBlob);
  end;
end;

{$ENDREGION}

initialization
  GWriteGatesLock := TCriticalSection.Create;
  GWriteGates := TObjectDictionary<string, TSQLiteWriteGate>.Create([doOwnsValues]);

finalization
  FreeAndNil(GWriteGates);
  FreeAndNil(GWriteGatesLock);

end.
