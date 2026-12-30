/// <summary>
///   lumisqlite.dll DLL import declarations (low-level stdcall)
/// </summary>
unit Data.Sql.SQLite.Api;

{ delayed 는 Windows 전용 지시어라 W1002(SYMBOL_PLATFORM)가 선언마다 뜬다.
  이 유닛은 Windows 전용 DLL 바인딩 자체이므로 경고에 뜻이 없다 —
  유닛 범위로만 끈다(전역 억제 아님). 같은 db 그룹의 Data.Sql.Odbc.Api 등과 동일 처리. }
{$WARN SYMBOL_PLATFORM OFF}

interface

{$REGION 'uses'}
{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;
{$ENDIF}
{$ENDREGION}

const
  SQLiteDll = {$IFDEF MSWINDOWS}'lumisqlite.dll'{$ELSE}'liblumisqlite.so'{$ENDIF};

  { Result codes }
  LumiSqlite_OK         = 0;
  LumiSqlite_ERROR      = 1;
  LumiSqlite_BUSY       = 5;
  LumiSqlite_LOCKED     = 6;
  LumiSqlite_NOMEM      = 7;
  LumiSqlite_READONLY   = 8;
  LumiSqlite_INTERRUPTED = 9;
  LumiSqlite_IOERR      = 10;
  LumiSqlite_CORRUPT    = 11;
  LumiSqlite_NOTFOUND   = 12;
  LumiSqlite_CANTOPEN   = 14;
  LumiSqlite_CONSTRAINT = 19;
  LumiSqlite_MISUSE     = 21;
  LumiSqlite_NOTADB     = 26;
  LumiSqlite_RANGE      = 25;
  LumiSqlite_ROW        = 100;
  LumiSqlite_DONE       = 101;

  { Open flags }
  LumiSqlite_OPEN_READONLY  = $01;
  LumiSqlite_OPEN_READWRITE = $02;
  LumiSqlite_OPEN_CREATE    = $04;
  LumiSqlite_OPEN_WAL       = $08;

  /// <summary>
  ///   worker(백그라운드 메타데이터) 연결을 함께 엽니다. <b>기본은 연결 한 벌</b>이며,
  ///   쿼리 브라우저(DataChat)처럼 UI 와 백그라운드 조회가 동시에 도는 앱만 지정합니다.
  ///   지정하지 않으면 메타 조회가 primary 연결로 폴백하므로 기능 차이는 없습니다.
  /// </summary>
  LumiSqlite_OPEN_META      = $10;
  /// <summary>
  ///   열쇠가 <see cref="LumiSqlite_Key"/> 로 뒤따릅니다. 그 전에는 파일에 아무것도 쓰지 않으며
  ///   <c>LumiSqlite_OPEN_WAL</c> 은 무시합니다. 새 파일은 열쇠를 걸 때 암호화된 채로 만들어집니다.
  /// </summary>
  LumiSqlite_OPEN_KEY       = $20;
  { 구 이름 — 새 코드는 LumiSqlite_OPEN_META 를 쓴다. }
  LumiSqlite_OPEN_WORKER    = LumiSqlite_OPEN_META deprecated 'LumiSqlite_OPEN_META 를 사용하십시오';

  { Column types }
  LumiSqlite_INTEGER = 1;
  LumiSqlite_FLOAT   = 2;
  LumiSqlite_TEXT    = 3;
  LumiSqlite_BLOB    = 4;
  LumiSqlite_NULL    = 5;

  { WAL checkpoint modes }
  LumiSqlite_CHECKPOINT_PASSIVE  = 0;
  LumiSqlite_CHECKPOINT_FULL     = 1;
  LumiSqlite_CHECKPOINT_RESTART  = 2;
  LumiSqlite_CHECKPOINT_TRUNCATE = 3;

  { Update hook operations — SQLite update-hook/authorizer 연산 코드와 동일한 값 }
  LumiSqlite_INSERT = 18;
  LumiSqlite_DELETE = 9;
  LumiSqlite_UPDATE = 23;

type
  HSQLiteDB      = type Pointer;
  HSQLiteStmt    = type Pointer;
  HSQLiteBackup  = type Pointer;
  HSQLiteBlob    = type Pointer;
  HSQLiteContext = type Pointer;
  HSQLiteValue   = type Pointer;
  PHSQLiteDB     = ^HSQLiteDB;
  PHSQLiteStmt   = ^HSQLiteStmt;
  PHSQLiteValue  = ^HSQLiteValue;

  { Callback types }
  TSQLiteProgressCallback = function(AUserData: Pointer): Integer; stdcall;
  TSQLiteBusyCallback = function(AUserData: Pointer; ARetryCount: Integer): Integer; stdcall;
  TSQLiteScriptCallback = function(AUserData: Pointer; AStmtIndex: Integer; AStmt: HSQLiteStmt; AChanges: Integer): Integer; stdcall;
  TSQLiteScriptErrorCallback = function(AUserData: Pointer; AStmtIndex: Integer; AErrorCode: Integer; AErrorMsg: PWideChar): Integer; stdcall;

  { User-defined function callbacks }
  TSQLiteScalarFunc = procedure(ACtx: HSQLiteContext; AArgCount: Integer; AArgs: PHSQLiteValue; AUserData: Pointer); stdcall;
  TSQLiteAggStepFunc = procedure(ACtx: HSQLiteContext; AArgCount: Integer; AArgs: PHSQLiteValue; AUserData: Pointer); stdcall;
  TSQLiteAggFinalFunc = procedure(ACtx: HSQLiteContext; AUserData: Pointer); stdcall;

  { Hook callbacks }
  TSQLiteUpdateCallback = procedure(AUserData: Pointer; AOperation: Integer; ADatabase, ATable: PWideChar; ARowId: Int64); stdcall;
  TSQLiteCommitCallback = function(AUserData: Pointer): Integer; stdcall;
  TSQLiteRollbackCallback = procedure(AUserData: Pointer); stdcall;

  { Collation callback }
  TSQLiteCollationFunc = function(AUserData: Pointer; ALenA: Integer; AA: Pointer; ALenB: Integer; AB: Pointer): Integer; stdcall;

  { Virtual Table Bridge callbacks (Phase 4 VirtualQuery — TSCVirtualQuery 전용) }

  /// <summary>
  ///   vtab 행 카운트 콜백 — Delphi 측 데이터셋의 현재 표시 행 수(<c>TCustomMemoryDataSet.VisibleRowCount</c>)를
  ///   반환합니다.
  /// </summary>
  TVTabRowCountFn = function(ACtx: Pointer): Int64; stdcall;

  /// <summary>
  ///   vtab 셀 조회 콜백 — (<paramref name="ARow"/>, <paramref name="ACol"/>) 셀 값을 타입별
  ///   out 파라미터에 채우고 타입 코드를 반환합니다. 반환값: 0=NULL, 1=Int64(<paramref name="AInt"/>),
  ///   2=Double(<paramref name="ADbl"/>), 3=Text(<paramref name="AText"/> — 다음 콜백 호출 전까지만
  ///   유효한 포인터, native 가 <c>SQLITE_TRANSIENT</c> 로 즉시 내부 복사한다).
  /// </summary>
  TVTabGetCellFn = function(ACtx: Pointer; ARow: Int64; ACol: Integer; AInt: PInt64; ADbl: PDouble; AText: PPWideChar): Integer; stdcall;

{ ── Lifecycle ── }

/// <summary>지정한 플래그로 SQLite 데이터베이스를 열고 <paramref name="AOutDB"/>에 연결 핸들을 돌려줍니다.</summary>
/// <remarks>
///   주의: <c>LumiSqlite_OPEN_WAL</c>로 열기에 성공해도 WAL 모드 전환이 보장되지는 않습니다. 열쇠가 있는 연결
///   (<c>LumiSqlite_OPEN_KEY</c>, 경로의 <c>key=</c>)에서는 무시합니다.
/// </remarks>
function LumiSqlite_Open(AFilePath: PWideChar; AFlags: Integer; out AOutDB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결과 메타데이터 연결을 닫고 DB 핸들을 해제합니다.</summary>
/// <remarks>닫기 전에 이 연결로 만든 문과 BLOB 핸들을 정리합니다.</remarks>
function LumiSqlite_Close(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>DB 핸들에 저장된 오류 메시지를 호출 스레드의 UTF-16 버퍼에 복사해 반환합니다.</summary>
/// <remarks>반환된 포인터는 같은 스레드의 다음 오류 메시지 조회에서 무효화될 수 있습니다.</remarks>
function LumiSqlite_GetErrorMessage(ADB: HSQLiteDB): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>DB 핸들에 저장된 오류 코드를 반환합니다.</summary>
/// <remarks>주의: 모든 호출이 저장된 코드를 갱신하지는 않으므로 각 함수의 반환값을 먼저 확인합니다.</remarks>
function LumiSqlite_GetErrorCode(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>래퍼 DLL 버전을 정수로 반환합니다(예를 들어 1.0.0은 1000000).</summary>
function LumiSqlite_Version: Integer; stdcall; external SQLiteDll delayed;
/// <summary>래퍼 DLL 버전을 UTF-16 문자열로 반환합니다.</summary>
function LumiSqlite_VersionString: PWideChar; stdcall; external SQLiteDll delayed;
{ SQLite 엔진 버전 ("3.53.1" 등) — 래퍼 DLL 버전(LumiSqlite_VersionString)과 별개. }
/// <summary>DLL에 내장된 SQLite 엔진의 버전을 UTF-16 문자열로 반환합니다.</summary>
function LumiSqlite_SQLiteVersionString: PWideChar; stdcall; external SQLiteDll delayed;

{ ── Query Execution ── }

/// <summary>주 연결에서 SQL 문자열에 들어 있는 문을 순서대로 실행하고 결과 행을 버립니다.</summary>
function LumiSqlite_Execute(ADB: HSQLiteDB; ASQL: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 마지막으로 완료된 INSERT, UPDATE 또는 DELETE 문이 직접 변경한 행 수를 반환합니다.</summary>
function LumiSqlite_Changes(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결을 연 뒤 INSERT, UPDATE, DELETE 문이 바꾼 행 수의 누적값을 반환합니다(트리거가 바꾼 행 포함).</summary>
/// <remarks>
///   주의: <c>LumiSqlite_Changes</c> 는 행을 바꾸지 않는 문(SELECT·DDL) 뒤에도 앞 문의 수를 그대로 돌려준다.
///   문 하나가 행을 바꿨는지는 이 값을 실행 앞뒤로 비교해 가린다.
/// </remarks>
function LumiSqlite_TotalChanges(ADB: HSQLiteDB): Int64; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 마지막으로 성공한 rowid 삽입의 행 ID를 반환합니다.</summary>
function LumiSqlite_LastInsertRowId(ADB: HSQLiteDB): Int64; stdcall; external SQLiteDll delayed;

{ ── Prepared Statement ── }

/// <summary>SQL의 첫 문을 메타데이터 연결에서 준비하며, 해당 연결이 없으면 주 연결을 사용합니다.</summary>
/// <param name="AOutStmt">준비된 문 핸들입니다. 공백이나 주석뿐인 SQL은 성공해도 nil입니다.</param>
/// <param name="AOutTail">준비한 문 뒤의 입력 문자열 위치를 받을 포인터입니다. 필요 없으면 nil을 전달합니다.</param>
function LumiSqlite_Prepare(ADB: HSQLiteDB; ASQL: PWideChar; out AOutStmt: HSQLiteStmt; AOutTail: PPWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>
///   Primary 연결에서 Prepare. Execute와 같은 연결을 사용합니다.
/// </summary>
function LumiSqlite_PreparePrimary(ADB: HSQLiteDB; ASQL: PWideChar; out AOutStmt: HSQLiteStmt; AOutTail: PPWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문을 실행해 다음 결과 행으로 진행합니다.</summary>
/// <returns>행이 있으면 <c>LumiSqlite_ROW</c>, 실행이 끝나면 <c>LumiSqlite_DONE</c>, 실패하면 SQLite 오류 코드입니다.</returns>
function LumiSqlite_Step(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문을 종료하고 문 핸들을 해제합니다.</summary>
function LumiSqlite_Finalize(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문을 처음부터 다시 실행할 수 있도록 되돌립니다.</summary>
/// <remarks>주의: 기존 매개변수 바인딩이 유지됩니다. 모두 NULL로 바꾸려면 <see cref="LumiSqlite_ClearBindings"/>를 호출합니다.</remarks>
function LumiSqlite_Reset(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;

{ ── Column Info ── }

/// <summary>준비된 문이 반환하는 결과 열의 개수를 반환합니다.</summary>
function LumiSqlite_ColumnCount(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>0부터 시작하는 인덱스로 결과 열 이름을 반환합니다(SQL에 별칭이 있으면 별칭).</summary>
function LumiSqlite_ColumnName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값에 대한 SQLite 저장 클래스 코드를 반환합니다.</summary>
function LumiSqlite_ColumnType(AStmt: HSQLiteStmt; ACol: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>결과 열이 참조하는 원본 열의 선언 타입을 반환합니다. 선언 타입이 없으면 빈 문자열입니다.</summary>
function LumiSqlite_ColumnDeclType(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값을 64비트 정수로 읽습니다. SQL NULL이면 0입니다.</summary>
function LumiSqlite_ColumnInt64(AStmt: HSQLiteStmt; ACol: Integer): Int64; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값을 배정밀도 실수로 읽습니다. SQL NULL이면 0입니다.</summary>
function LumiSqlite_ColumnDouble(AStmt: HSQLiteStmt; ACol: Integer): Double; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값을 UTF-16 문자열로 읽습니다. SQL NULL이면 빈 문자열입니다.</summary>
/// <remarks>SQLite 내부 포인터이므로 다음 행 이동, 문 초기화나 해제, 값 변환 전에 필요한 내용을 복사합니다.</remarks>
function LumiSqlite_ColumnText(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값을 BLOB으로 읽어 SQLite 내부 버퍼의 포인터를 반환합니다.</summary>
/// <remarks>다음 행 이동, 문 초기화나 해제, 값 변환 전에 필요한 내용을 복사합니다.</remarks>
function LumiSqlite_ColumnBlob(AStmt: HSQLiteStmt; ACol: Integer): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>현재 행의 지정 열 값을 BLOB 또는 UTF-8 텍스트로 읽을 때의 바이트 수를 반환합니다.</summary>
/// <remarks>주의: <see cref="LumiSqlite_ColumnText"/>가 반환한 UTF-16 문자열의 크기를 구하는 데 쓰면 길이가 어긋나며, 변환으로 텍스트 포인터가 무효화될 수도 있습니다.</remarks>
function LumiSqlite_ColumnBytes(AStmt: HSQLiteStmt; ACol: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>결과 열이 참조하는 원본 열 이름을 반환합니다. 원본 열을 알 수 없으면 빈 문자열입니다.</summary>
function LumiSqlite_ColumnOriginName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>결과 열이 참조하는 원본 테이블 이름을 반환합니다. 원본 테이블을 알 수 없으면 빈 문자열입니다.</summary>
function LumiSqlite_ColumnTableName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>결과 열의 원본 테이블이 속한 데이터베이스 이름을 반환합니다. 원본을 알 수 없으면 빈 문자열입니다.</summary>
function LumiSqlite_ColumnDatabaseName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;

{ ── Parameter Binding ── }

/// <summary>준비된 문의 바인딩 매개변수 중 가장 큰 인덱스를 반환합니다. 매개변수가 없으면 0입니다.</summary>
function LumiSqlite_BindParamCount(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>1부터 시작하는 인덱스로 접두사를 포함한 매개변수 이름을 반환합니다. 이름이 없으면 빈 문자열입니다.</summary>
function LumiSqlite_BindParamName(AStmt: HSQLiteStmt; AIndex: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문의 1부터 시작하는 매개변수 인덱스에 64비트 정수를 바인딩합니다.</summary>
function LumiSqlite_BindInt64(AStmt: HSQLiteStmt; AIndex: Integer; AValue: Int64): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문의 1부터 시작하는 매개변수 인덱스에 배정밀도 실수를 바인딩합니다.</summary>
function LumiSqlite_BindDouble(AStmt: HSQLiteStmt; AIndex: Integer; AValue: Double): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 매개변수에 UTF-16 문자열을 복사해 바인딩합니다. nil이면 SQL NULL을 바인딩합니다.</summary>
function LumiSqlite_BindText(AStmt: HSQLiteStmt; AIndex: Integer; AValue: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 매개변수에 <paramref name="ASize"/> 바이트를 복사해 BLOB으로 바인딩합니다.</summary>
/// <remarks>주의: 데이터 포인터가 nil이거나 크기가 0 이하이면 SQL NULL을 바인딩합니다.</remarks>
function LumiSqlite_BindBlob(AStmt: HSQLiteStmt; AIndex: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문의 지정 매개변수에 SQL NULL을 바인딩합니다.</summary>
function LumiSqlite_BindNull(AStmt: HSQLiteStmt; AIndex: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>준비된 문의 모든 매개변수 값을 SQL NULL로 되돌립니다.</summary>
function LumiSqlite_ClearBindings(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;

{ ── Transaction ── }

/// <summary>주 연결에서 <c>BEGIN IMMEDIATE</c>로 쓰기 트랜잭션을 시작합니다.</summary>
function LumiSqlite_Begin(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결의 현재 트랜잭션을 커밋합니다.</summary>
function LumiSqlite_Commit(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결의 현재 트랜잭션을 롤백합니다.</summary>
function LumiSqlite_Rollback(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 자동 커밋이 켜져 있으면 1, 꺼져 있으면 0을 반환합니다. DB 핸들이 nil이면 1입니다.</summary>
function LumiSqlite_IsAutoCommit(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;

{ ── PRAGMA ── }

/// <summary>주 연결에서 지정한 PRAGMA의 첫 행 첫 열을 UTF-16 버퍼에 복사합니다.</summary>
/// <returns>정상 조회 시 널 종료 문자를 제외한 전체 UTF-16 길이입니다. 버퍼가 작아 잘린 경우에도 전체 길이를 반환합니다. 실패하면 오류 코드의 음수입니다.</returns>
function LumiSqlite_GetPragma(ADB: HSQLiteDB; AName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 지정한 이름과 값으로 <c>PRAGMA 이름=값</c> 문을 실행합니다.</summary>
function LumiSqlite_SetPragma(ADB: HSQLiteDB; AName, AValue: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결과 열린 메타데이터 연결에 잠금 대기 시간을 밀리초로 설정합니다.</summary>
/// <remarks>주의: 이 설정은 각 연결에 등록된 잠금 재시도 콜백을 대체합니다.</remarks>
function LumiSqlite_SetBusyTimeout(ADB: HSQLiteDB; AMs: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 외래 키 제약 검사를 켜거나 끄는 PRAGMA를 실행합니다.</summary>
/// <remarks>주의: 활성 트랜잭션 안에서 호출하면 오류 없이 설정이 유지됩니다.</remarks>
function LumiSqlite_SetForeignKeys(ADB: HSQLiteDB; AEnabled: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결의 현재 저널 모드 이름을 UTF-16 버퍼에 복사합니다.</summary>
function LumiSqlite_GetJournalMode(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 지정한 모드로 <c>PRAGMA journal_mode</c>를 실행합니다.</summary>
/// <remarks>주의: 실행에 성공해도 모드가 유지될 수 있습니다. 적용된 모드는 <see cref="LumiSqlite_GetJournalMode"/>로 확인합니다.</remarks>
function LumiSqlite_SetJournalMode(ADB: HSQLiteDB; AMode: PWideChar): Integer; stdcall; external SQLiteDll delayed;

{ ── Metadata (JSON) ── }

/// <summary>주 스키마의 테이블과 뷰 이름 및 유형을 JSON 배열로 버퍼에 복사합니다. SQLite 내부 객체는 제외합니다.</summary>
/// <returns>정상 조회 시 잘리기 전 JSON의 UTF-16 길이이며, 널 종료 문자는 세지 않습니다.</returns>
function LumiSqlite_GetTables(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 테이블의 열 이름, 선언 타입, 기본값, NOT NULL과 기본 키 정보를 JSON 배열로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetColumns(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 테이블의 인덱스 이름, 고유 여부, 구성 열을 JSON 배열로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetIndexes(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 테이블의 외래 키 열, 참조 대상, 갱신 및 삭제 동작을 JSON 배열로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetForeignKeys(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 테이블에 연결된 트리거의 이름과 생성 SQL을 JSON 배열로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetTriggers(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>DB의 페이지 크기, 전체 및 빈 페이지 수와 계산된 파일 크기를 JSON으로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetDBInfo(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 스키마에 저장된 테이블 또는 뷰의 생성 SQL을 버퍼에 복사합니다. 해당 이름이 없으면 빈 문자열입니다.</summary>
function LumiSqlite_GetTableSQL(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 테이블의 열, 제약 조건, STRICT 및 WITHOUT ROWID 설정을 JSON으로 버퍼에 복사합니다.</summary>
function LumiSqlite_GetTableInfo(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Extension & Maintenance ── }

/// <summary>주 연결에 지정한 경로의 SQLite 확장을 로드합니다. 진입점이 nil이거나 비어 있으면 SQLite가 선택합니다.</summary>
function LumiSqlite_LoadExtension(ADB: HSQLiteDB; APath, AEntryPoint: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 DB 파일을 별칭으로 주 연결에 연결합니다.</summary>
function LumiSqlite_AttachDatabase(ADB: HSQLiteDB; AFilePath, AAlias: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 별칭의 보조 데이터베이스를 주 연결에서 분리합니다.</summary>
function LumiSqlite_DetachDatabase(ADB: HSQLiteDB; AAlias: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 <c>VACUUM</c>을 실행해 주 데이터베이스를 다시 구성하고 빈 공간을 회수합니다.</summary>
function LumiSqlite_Vacuum(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 <c>ANALYZE</c>를 실행해 쿼리 계획에 쓰이는 테이블과 인덱스 통계를 갱신합니다.</summary>
function LumiSqlite_Analyze(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 무결성을 검사하고 결과 행을 줄바꿈으로 연결해 버퍼에 복사합니다.</summary>
/// <returns>잘리기 전 UTF-16 길이입니다. 검사하지 못했으면 오류 코드의 음수입니다.</returns>
function LumiSqlite_IntegrityCheck(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Recovery ── }

/// <summary>
///   손상된 DB를 새 파일로 복구합니다. 손상된 파일은 읽기만 합니다.
/// </summary>
/// <param name="ASrcPath">
///   손상된 DB 경로
/// </param>
/// <param name="ADestPath">
///   복구된 DB 출력 경로. 성공했을 때만 만들거나 바꿉니다.
/// </param>
/// <param name="APassword">
///   암호화 비밀번호 (nil이면 미암호화). 복구한 파일도 이 비밀번호로 암호화됩니다.
/// </param>
/// <param name="ABuf">
///   복구 결과 메시지 버퍼
/// </param>
/// <param name="ABufLen">
///   버퍼 크기
/// </param>
function LumiSqlite_Recover(ASrcPath, ADestPath, APassword: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Callback ── }

/// <summary>메타데이터 연결이 있으면 해당 연결에, 없으면 주 연결에 SQLite 연산 수 기준의 진행 콜백을 등록합니다.</summary>
/// <param name="ANOps">콜백 호출 사이의 SQLite 가상 머신 연산 수입니다.</param>
/// <param name="ACb">0이 아닌 값을 반환하면 실행을 중단하는 콜백입니다. nil이면 등록을 해제합니다.</param>
procedure LumiSqlite_SetProgressCallback(ADB: HSQLiteDB; ANOps: Integer; ACb: TSQLiteProgressCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>주 연결과 열린 메타데이터 연결에 잠금 충돌 시 재시도 여부를 정하는 콜백을 등록합니다.</summary>
/// <param name="ACb">0을 반환하면 재시도를 중단합니다. nil이면 콜백을 해제하고 5초 대기로 되돌립니다.</param>
procedure LumiSqlite_SetBusyCallback(ADB: HSQLiteDB; ACb: TSQLiteBusyCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>메타데이터 연결이 있으면 해당 연결에서, 없으면 주 연결에서 실행 중인 SQLite 작업의 중단을 요청합니다.</summary>
procedure LumiSqlite_Interrupt(ADB: HSQLiteDB); stdcall; external SQLiteDll delayed;

{ ── Script Execution ── }

/// <summary>메타데이터 연결이 있으면 해당 연결에서, 없으면 주 연결에서 SQL 스크립트를 문 단위로 실행합니다.</summary>
/// <param name="AOnResult">실행 결과를 받는 콜백입니다. 결과 행은 전달된 문을 <see cref="LumiSqlite_Step"/>으로 읽으며 문 핸들은 콜백 안에서만 유효합니다. 0이 아닌 값을 반환하면 중단합니다.</param>
/// <param name="AOnError">오류를 받는 콜백입니다. 0이 아닌 값을 반환하면 다음 문으로 진행합니다. nil이면 오류에서 중단합니다.</param>
/// <returns>처리한 문 수 또는 오류로 중단한 문의 0부터 시작하는 인덱스에 1을 더해 부호를 바꾼 값입니다. 필수 인수가 nil이면 <c>LumiSqlite_MISUSE</c>를 반환합니다.</returns>
function LumiSqlite_ExecuteScript(ADB: HSQLiteDB; ASQL: PWideChar; AOnResult: TSQLiteScriptCallback; AOnError: TSQLiteScriptErrorCallback; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;

{ ── Encryption ── }

/// <summary>주 연결에 암호화 키를 설정하고 열린 메타데이터 연결에도 적용합니다. nil 또는 빈 키는 아무 동작 없이 성공합니다.</summary>
/// <returns>암호화되지 않은 파일이면 <c>LumiSqlite_NOTADB</c> 입니다. 틀린 키는 여기서 알 수 없고 첫 문장이 실패합니다.</returns>
/// <remarks>
///   주의: 새 파일이면 <c>LumiSqlite_OPEN_KEY</c> 로 연 뒤 부르십시오. 메타데이터 연결에 키를 적용하지 못하면 해당 연결을
///   닫고 주 연결의 성공을 반환합니다.
/// </remarks>
function LumiSqlite_Key(ADB: HSQLiteDB; AKey: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 데이터베이스를 새 키로 다시 암호화합니다. 키가 nil이거나 비어 있으면 암호화를 해제합니다.</summary>
/// <remarks>
///   주의: 트랜잭션 안에서는 실패합니다. 다른 연결은 옛 키로 남아 그 뒤의 문장이 모두 <c>LumiSqlite_NOTADB</c> 로 실패합니다.
/// </remarks>
function LumiSqlite_ReKey(ADB: HSQLiteDB; ANewKey: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>파일을 읽기 전용으로 열어 키 없이 스키마를 읽을 수 있는지 검사합니다.</summary>
/// <returns>스키마를 읽으면 0, 스키마 조회가 <c>SQLITE_NOTADB</c>이면 1, 파일 열기 실패 등 판정할 수 없는 경우는 -1입니다.</returns>
/// <remarks>주의: 암호화되지 않은 파일도 스키마 조회에서 <c>SQLITE_NOTADB</c>가 발생하면 1로 판정됩니다.</remarks>
function LumiSqlite_IsEncrypted(AFilePath: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 지정한 암호 알고리즘의 매개변수를 조회하거나 설정합니다.</summary>
/// <param name="AValue">조회하려면 -1을, 설정하려면 허용 범위의 값을 전달합니다.</param>
/// <returns>조회하거나 적용한 값입니다. 연결 또는 매개변수를 찾을 수 없으면 -1입니다.</returns>
/// <remarks>주의: 범위를 벗어난 설정값은 무시되고 기존 값이 반환될 수 있습니다.</remarks>
function LumiSqlite_ConfigCipher(ADB: HSQLiteDB; ACipher, AParamName: PWideChar; AValue: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>DLL에 등록된 SQLite3 Multiple Ciphers 암호 알고리즘 수를 반환합니다.</summary>
function LumiSqlite_CipherCount: Integer; stdcall; external SQLiteDll delayed;
/// <summary>0부터 시작하는 인덱스의 암호 알고리즘 이름을 버퍼에 복사합니다. 인덱스가 잘못되면 빈 문자열을 씁니다.</summary>
procedure LumiSqlite_CipherName(AIndex: Integer; ABuf: PWideChar; ABufLen: Integer); stdcall; external SQLiteDll delayed;

{ ── Online Backup ── }

/// <summary>대상 파일을 열거나 생성해 주 데이터베이스를 온라인 백업할 핸들을 만듭니다.</summary>
/// <returns>백업 핸들입니다. 초기화에 실패하면 nil입니다.</returns>
/// <remarks>대상 옆에 임시 이름으로 쓰고 <see cref="LumiSqlite_BackupFinish"/> 가 제 이름으로 바꿉니다. 암호화 DB 의 백업은 같은 키로 암호화됩니다.</remarks>
function LumiSqlite_BackupInit(ADB: HSQLiteDB; ADestPath: PWideChar): HSQLiteBackup; stdcall; external SQLiteDll delayed;
/// <summary>온라인 백업에서 지정한 수만큼 페이지를 복사합니다. 페이지 수가 음수이면 남은 페이지를 모두 복사합니다.</summary>
function LumiSqlite_BackupStep(ABackup: HSQLiteBackup; ANPages: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>온라인 백업을 종료하고 대상 연결과 백업 핸들을 정리합니다.</summary>
/// <returns>모든 페이지를 복사하지 않았으면 오류이고, 파일을 만들지 않습니다(있던 대상 파일은 그대로입니다).</returns>
function LumiSqlite_BackupFinish(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>가장 최근 백업 단계가 끝난 시점에 복사할 페이지가 몇 개 남았는지 반환합니다.</summary>
function LumiSqlite_BackupRemaining(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>가장 최근 백업 단계에서 확인한 원본 데이터베이스의 전체 페이지 수를 반환합니다.</summary>
function LumiSqlite_BackupPageCount(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 데이터베이스의 모든 페이지를 한 번에 대상 파일로 백업합니다.</summary>
function LumiSqlite_BackupToFile(ADB: HSQLiteDB; ADestPath: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>원본 파일을 읽기 전용으로 열고 모든 페이지를 주 데이터베이스로 복사해 덮어씁니다.</summary>
function LumiSqlite_RestoreFromFile(ADB: HSQLiteDB; ASrcPath: PWideChar): Integer; stdcall; external SQLiteDll delayed;

{ ── WAL Checkpoint ── }

/// <summary>주 연결에 연결된 모든 WAL 데이터베이스에 지정한 모드로 체크포인트를 시도합니다.</summary>
/// <remarks>주의: 전체 데이터베이스를 대상으로 하므로 출력 인수의 프레임 수는 신뢰할 수 없습니다.</remarks>
function LumiSqlite_WalCheckpoint(ADB: HSQLiteDB; AMode: Integer; AOutLog, AOutCkpt: PInteger): Integer; stdcall; external SQLiteDll delayed;

{ ── Table Column Metadata ── }

/// <summary>지정한 테이블 열의 선언 타입, 정렬 규칙, NOT NULL, 기본 키와 자동 증가 여부를 JSON으로 버퍼에 복사합니다.</summary>
/// <returns>잘리기 전 JSON 의 UTF-16 길이입니다. 그런 열이 없는 등 실패하면 오류 코드의 음수입니다.</returns>
function LumiSqlite_TableColumnMetadata(ADB: HSQLiteDB; ATable, AColumn: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── BLOB I/O ── }

/// <summary>주 스키마의 지정 테이블과 열에서 rowid로 셀을 찾아 읽기 전용 또는 읽기·쓰기 BLOB 핸들을 엽니다.</summary>
function LumiSqlite_BlobOpen(ADB: HSQLiteDB; ATable, AColumn: PWideChar; ARowId: Int64; AWritable: Integer; out AOutBlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>열린 BLOB의 바이트 오프셋부터 지정한 바이트 수를 버퍼로 읽습니다.</summary>
function LumiSqlite_BlobRead(ABlob: HSQLiteBlob; ABuf: Pointer; ASize, AOffset: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>열린 BLOB의 바이트 오프셋부터 지정한 바이트 수를 씁니다. BLOB 크기는 고정됩니다.</summary>
function LumiSqlite_BlobWrite(ABlob: HSQLiteBlob; AData: Pointer; ASize, AOffset: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>열린 BLOB 핸들을 닫고 쓰기 트랜잭션 종료 시 발생한 오류가 있으면 반환합니다.</summary>
function LumiSqlite_BlobClose(ABlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>열린 BLOB이 가리키는 값의 전체 바이트 수를 반환합니다.</summary>
function LumiSqlite_BlobBytes(ABlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>열린 BLOB 핸들을 같은 테이블과 열의 다른 rowid로 옮깁니다.</summary>
function LumiSqlite_BlobReopen(ABlob: HSQLiteBlob; ARowId: Int64): Integer; stdcall; external SQLiteDll delayed;

{ ── User-Defined Functions ── }

/// <summary>주 연결에 이름과 인자 수로 식별되는 SQL 스칼라 함수의 콜백을 등록합니다.</summary>
function LumiSqlite_CreateScalarFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer; AFunc: TSQLiteScalarFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에 각 입력 행을 누적할 콜백과 최종 결과를 계산할 콜백을 SQL 집계 함수로 등록합니다.</summary>
function LumiSqlite_CreateAggregateFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer; AStep: TSQLiteAggStepFunc; AFinal: TSQLiteAggFinalFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 지정한 이름과 인자 수로 등록된 사용자 정의 SQL 함수를 제거합니다.</summary>
function LumiSqlite_DeleteFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Value Getters ── }

/// <summary>SQL 함수 인자 값의 SQLite 저장 클래스 코드를 반환합니다.</summary>
function LumiSqlite_ValueType(AVal: HSQLiteValue): Integer; stdcall; external SQLiteDll delayed;
/// <summary>SQL 함수 인자를 64비트 정수로 읽습니다. SQL NULL이면 0입니다.</summary>
function LumiSqlite_ValueInt64(AVal: HSQLiteValue): Int64; stdcall; external SQLiteDll delayed;
/// <summary>SQL 함수 인자를 배정밀도 실수로 읽습니다. SQL NULL이면 0입니다.</summary>
function LumiSqlite_ValueDouble(AVal: HSQLiteValue): Double; stdcall; external SQLiteDll delayed;
/// <summary>SQL 함수 인자를 UTF-16 문자열로 읽습니다. SQL NULL이면 빈 문자열입니다.</summary>
/// <remarks>SQLite 내부 포인터이므로 콜백 종료나 값 변환 전에 필요한 내용을 복사합니다.</remarks>
function LumiSqlite_ValueText(AVal: HSQLiteValue): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>SQL 함수 인자를 BLOB으로 읽어 SQLite 내부 버퍼의 포인터를 반환합니다.</summary>
/// <remarks>콜백 종료나 값 변환 전에 필요한 내용을 복사합니다.</remarks>
function LumiSqlite_ValueBlob(AVal: HSQLiteValue): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>SQL 함수 인자를 BLOB 또는 UTF-8 텍스트로 읽을 때의 바이트 수를 반환합니다.</summary>
/// <remarks>주의: <see cref="LumiSqlite_ValueText"/>가 반환한 UTF-16 문자열의 크기를 구하는 데 쓰면 길이가 어긋나며, 변환으로 텍스트 포인터가 무효화될 수도 있습니다.</remarks>
function LumiSqlite_ValueBytes(AVal: HSQLiteValue): Integer; stdcall; external SQLiteDll delayed;

{ ── Result Setters ── }

/// <summary>사용자 정의 SQL 함수의 결과를 SQL NULL로 설정합니다.</summary>
procedure LumiSqlite_ResultNull(ACtx: HSQLiteContext); stdcall; external SQLiteDll delayed;
/// <summary>사용자 정의 SQL 함수의 결과를 64비트 정수로 설정합니다.</summary>
procedure LumiSqlite_ResultInt64(ACtx: HSQLiteContext; AValue: Int64); stdcall; external SQLiteDll delayed;
/// <summary>사용자 정의 SQL 함수의 결과를 배정밀도 실수로 설정합니다.</summary>
procedure LumiSqlite_ResultDouble(ACtx: HSQLiteContext; AValue: Double); stdcall; external SQLiteDll delayed;
/// <summary>UTF-16 문자열을 복사해 사용자 정의 SQL 함수의 결과로 설정합니다. nil이면 SQL NULL을 반환합니다.</summary>
procedure LumiSqlite_ResultText(ACtx: HSQLiteContext; AValue: PWideChar); stdcall; external SQLiteDll delayed;
/// <summary>지정한 바이트를 복사해 사용자 정의 SQL 함수의 BLOB 결과로 설정합니다.</summary>
/// <remarks>주의: 데이터 포인터가 nil이거나 크기가 0 이하이면 결과가 SQL NULL이 됩니다.</remarks>
procedure LumiSqlite_ResultBlob(ACtx: HSQLiteContext; AData: Pointer; ASize: Integer); stdcall; external SQLiteDll delayed;
/// <summary>사용자 정의 SQL 함수의 실행 오류를 UTF-16 메시지로 알립니다. 메시지가 nil이면 <c>Error</c>를 사용합니다.</summary>
procedure LumiSqlite_ResultError(ACtx: HSQLiteContext; AMsg: PWideChar); stdcall; external SQLiteDll delayed;

{ ── Aggregate Context ── }

/// <summary>SQL 집계 함수가 그룹별 누적 상태를 저장하는 SQLite 관리 메모리를 반환합니다.</summary>
/// <param name="ASize">처음 할당할 바이트 수입니다. 0이면 새로 할당하지 않고 기존 메모리만 조회합니다.</param>
function LumiSqlite_AggregateContext(ACtx: HSQLiteContext; ASize: Integer): Pointer; stdcall; external SQLiteDll delayed;

{ ── Collation ── }

/// <summary>주 연결에 이름이 지정된 UTF-8 문자열 비교 콜백을 등록합니다.</summary>
function LumiSqlite_CreateCollation(ADB: HSQLiteDB; AName: PWideChar; AFunc: TSQLiteCollationFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;

{ ── Hooks ── }

/// <summary>주 연결의 행 삽입, 수정, 삭제 알림 콜백을 등록합니다. nil을 넘기면 등록을 해제합니다.</summary>
procedure LumiSqlite_SetUpdateHook(ADB: HSQLiteDB; ACb: TSQLiteUpdateCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 커밋 직전에 호출할 콜백을 등록합니다. 콜백이 0이 아닌 값을 반환하면 롤백합니다. nil이면 등록을 해제합니다.</summary>
procedure LumiSqlite_SetCommitHook(ADB: HSQLiteDB; ACb: TSQLiteCommitCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>주 연결에서 트랜잭션 롤백 시 호출할 콜백을 등록합니다. nil을 넘기면 등록을 해제합니다.</summary>
procedure LumiSqlite_SetRollbackHook(ADB: HSQLiteDB; ACb: TSQLiteRollbackCallback;
  AUserData: Pointer); stdcall; external SQLiteDll delayed;

{ ── Serialize / Deserialize ── }

/// <summary>주 데이터베이스를 직렬화한 버퍼를 반환하고 <paramref name="AOutSize"/>에 바이트 수를 씁니다.</summary>
/// <remarks>반환된 버퍼는 <see cref="LumiSqlite_Free"/>로 해제합니다.</remarks>
function LumiSqlite_Serialize(ADB: HSQLiteDB; AOutSize: PInt64): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>직렬화 데이터를 내부 버퍼로 복사해 주 연결의 주 데이터베이스를 메모리 DB로 바꿉니다.</summary>
function LumiSqlite_Deserialize(ADB: HSQLiteDB; AData: Pointer; ASize: Int64): Integer; stdcall; external SQLiteDll delayed;
/// <summary>직렬화 결과처럼 SQLite가 할당한 버퍼를 해제합니다.</summary>
procedure LumiSqlite_Free(APtr: Pointer); stdcall; external SQLiteDll delayed;

{ ── Comment / Metadata ── }

/// <summary>주 스키마에 주석 저장용 <c>_sc_metadata</c> 테이블이 있으면 1, 없거나 확인할 수 없으면 0을 반환합니다.</summary>
function LumiSqlite_CommentExists(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>주석 저장용 <c>_sc_metadata</c> 테이블이 없으면 생성합니다.</summary>
function LumiSqlite_CommentEnsure(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>객체 유형, 이름과 하위 이름으로 식별되는 주석을 저장합니다. 주석이 nil이거나 비어 있으면 해당 항목을 삭제합니다.</summary>
/// <remarks>주의: 빈 주석을 전달한 삭제 경로는 삭제 실행이 실패해도 성공을 반환할 수 있습니다.</remarks>
function LumiSqlite_CommentSet(ADB: HSQLiteDB; AType, AName, ASubName, AComment: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>객체 유형, 이름과 하위 이름에 해당하는 주석을 버퍼에 복사합니다. 주석이 없으면 빈 문자열입니다.</summary>
function LumiSqlite_CommentGet(ADB: HSQLiteDB; AType, AName, ASubName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>지정한 유형과 이름의 객체에 저장된 주석 메타데이터를 하위 이름과 키 순으로 JSON 배열에 담아 버퍼에 복사합니다.</summary>
function LumiSqlite_CommentList(ADB: HSQLiteDB; AType, AName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Virtual Table Bridge (Phase 4 VirtualQuery) ──
  주의: 신규 export — 구 배포 DLL 에는 아직 없다(Task 1 native 코드는 작성되었으나 재빌드는 사용자
  몫). 이 2개 함수만 예외적으로 'delayed' 로 선언해, 재빌드 전 구 DLL 로도 프로세스가 정상
  로드되게 한다(이 유닛의 다른 모든 import 는 non-delayed — DLL 자체는 항상 존재하므로 그대로
  두되, 신규 심볼만 아직 부재할 수 있어 delayed 예외 적용). 호출 전 반드시
  GetProcAddress(GetModuleHandle('lumisqlite.dll'), 'LumiSqlite_RegisterVTab') 등으로 존재를 확인할 것
  (TSCVirtualQuery.RunQuery 가 이 가드를 수행한다 — SCVirtualQueryExportsAvailable). }

/// <summary>
///   메모리 데이터셋 1개를 <c>:memory:</c> SQLite 연결(<paramref name="ADB"/>)의 temp 스키마에
///   가상 테이블(<paramref name="ATableName"/>)로 등록합니다(<c>TSCVirtualQuery</c> 전용 저수준
///   브리지). <paramref name="AColumnDecls"/> 는 <c>CREATE TABLE x(...)</c> 의 컬럼부 그대로이며
///   식별자 인용(<c>"..."</c>)은 호출자(Delphi) 책임입니다 — native 는 문자열을 그대로 신뢰해
///   <c>sqlite3_declare_vtab</c> 에 전달합니다.
/// </summary>
/// <param name="ADB">등록 대상 연결(자체 <c>:memory:</c> DB 권장 — 원본 DB 를 오염시키지 않음).</param>
/// <param name="ATableName">가상 테이블 이름(temp 스키마 로컬).</param>
/// <param name="AColumnDecls">컬럼 선언부(<c>"name" TYPE, ...</c>).</param>
/// <param name="ACtx">콜백에 그대로 전달되는 opaque 컨텍스트(Delphi 측 홀더 객체 포인터).</param>
/// <param name="ARowCount">행 수 콜백.</param>
/// <param name="AGetCell">셀 조회 콜백.</param>
/// <returns><c>LumiSqlite_OK</c> 성공, 그 외 SQLite 오류 코드.</returns>
function LumiSqlite_RegisterVTab(ADB: HSQLiteDB; ATableName, AColumnDecls: PWideChar; ACtx: Pointer;
  ARowCount: TVTabRowCountFn; AGetCell: TVTabGetCellFn): Integer; stdcall; external SQLiteDll delayed;

/// <summary>
///   <see cref="LumiSqlite_RegisterVTab"/> 로 등록한 가상 테이블을 해제합니다(<c>DROP TABLE</c> +
///   내부 상태 정리).
/// </summary>
/// <param name="ADB">등록에 사용한 연결.</param>
/// <param name="ATableName">해제할 가상 테이블 이름.</param>
/// <returns>
///   <c>LumiSqlite_OK</c> 성공. 활성 질의(다른 커서)가 이 가상 테이블을 스캔 중이면
///   <c>DROP</c> 이 실패할 수 있으며(예: <c>LumiSqlite_LOCKED</c>), 이 경우 native 측 등록 상태는
///   그대로 보존되므로(UAF 방지) 스캔이 끝난 뒤 재시도해야 합니다.
/// </returns>
function LumiSqlite_UnregisterVTab(ADB: HSQLiteDB; ATableName: PWideChar): Integer; stdcall; external SQLiteDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
