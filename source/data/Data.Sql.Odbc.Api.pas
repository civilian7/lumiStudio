/// <summary>
///   lumiodbc.dll import 선언. ODBC 범용 래퍼 DLL.
/// </summary>
unit Data.Sql.Odbc.Api;

{$WARN SYMBOL_PLATFORM OFF}

interface

const
  OdbcDll = 'lumiodbc.dll';

  { Result codes }
  LumiOdbc_OK      = 0;
  LumiOdbc_ERROR   = 1;
  LumiOdbc_BUSY    = 5;
  LumiOdbc_NOMEM   = 7;
  LumiOdbc_MISUSE  = 21;
  LumiOdbc_ROW     = 100;
  LumiOdbc_DONE    = 101;

  { LumiOdbc_SessionState }
  SessionTransaction = 1;
  SessionIsolation   = 2;

  { Column types }
  LumiOdbc_INTEGER  = 1;
  LumiOdbc_FLOAT    = 2;
  LumiOdbc_TEXT     = 3;
  LumiOdbc_BLOB     = 4;
  LumiOdbc_NULL     = 5;
  LumiOdbc_DATE     = 6;
  LumiOdbc_DATETIME = 7;

type
  HOdbcDB   = type Pointer;
  HOdbcStmt = type Pointer;

{ ---- Lifecycle ---- }

/// <summary>URI를 ODBC 연결 문자열로 변환해 접속하고 AOutDB에 연결 핸들을 돌려준다.</summary>
/// <remarks>접속에 실패해도 AOutDB에 오류 조회용 핸들이 반환될 수 있다. nil이 아니면 LumiOdbc_Close로 해제한다.</remarks>
function LumiOdbc_Open(AURI: PWideChar; out AOutDB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;

/// <summary>ODBC 연결을 끊고 연결 및 환경 핸들을 해제한다.</summary>
function LumiOdbc_Close(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;

/// <summary>연결에 저장된 오류 메시지의 UTF-16 문자열 포인터를 반환한다.</summary>
function LumiOdbc_GetErrorMessage(ADB: HOdbcDB): PWideChar; stdcall; external OdbcDll delayed;
/// <summary>연결에 저장된 ODBC 네이티브 오류 코드 또는 래퍼 오류 코드를 반환한다.</summary>
function LumiOdbc_GetErrorCode(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>연결에 저장된 5자리 SQLSTATE를 반환한다. 저장된 상태가 없으면 빈 문자열을 반환한다.</summary>
/// <remarks>주의: SQL 실행에 성공해 오류 코드와 메시지가 지워져도 SQLSTATE에는 이전 오류의 값이 남을 수 있다.</remarks>
function LumiOdbc_GetSqlState(ADB: HOdbcDB): PWideChar; stdcall; external OdbcDll delayed;
/// <summary>SELECT 1을 실행해 연결이 응답하는지 확인한다.</summary>
function LumiOdbc_Ping(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>명령 하나의 답을 기다리는 최대 시간(ms)을 정한다. 0 은 제한 없음.</summary>
/// <remarks>그 시간 동안 서버가 답하지 않으면 그 호출은 오류로 끝나고 연결은 망가진 것으로 표시된다(<c>LumiOdbc_IsBroken</c>).</remarks>
function LumiOdbc_SetCommandTimeout(ADB: HOdbcDB; ATimeoutMs: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>답이 없어 버린 연결이면 1 을 돌려준다. 그런 연결은 닫는 것 말고는 쓸 수 없다.</summary>
function LumiOdbc_IsBroken(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>접속할 때 ODBC에서 읽어 둔 DBMS 버전 문자열을 반환한다.</summary>
function LumiOdbc_ServerVersion(ADB: HOdbcDB): PWideChar; stdcall; external OdbcDll delayed;

{ ---- Query Execution ---- }

/// <summary>SQL을 즉시 실행해 영향받은 행 수와 ODBC 정보 메시지를 연결에 기록한다. 결과 행은 가져오지 않는다.</summary>
function LumiOdbc_Execute(ADB: HOdbcDB; ASQL: PWideChar): Integer; stdcall; external OdbcDll delayed;
/// <summary>직접 실행 또는 준비된 문장 실행에서 ODBC가 마지막으로 보고한 영향 행 수를 반환한다.</summary>
function LumiOdbc_AffectedRows(ADB: HOdbcDB): Int64; stdcall; external OdbcDll delayed;
/// <summary>SQL Server에서 @@IDENTITY를 조회해 세션의 마지막 IDENTITY 값을 반환한다.</summary>
/// <returns>IDENTITY 값이 없거나 조회에 실패하면 0을 반환한다.</returns>
/// <remarks>주의: 트리거가 생성한 IDENTITY 값도 반환될 수 있다.</remarks>
function LumiOdbc_LastInsertId(ADB: HOdbcDB): Int64; stdcall; external OdbcDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>SQL을 준비해 AOutStmt에 문장 핸들을 돌려준다. 매개변수가 없으면 즉시 실행한다.</summary>
/// <remarks>주의: 매개변수가 있으면 첫 LumiOdbc_Step에서 실행하며, 바인딩하지 않은 자리는 SQL NULL로 처리한다.</remarks>
function LumiOdbc_Prepare(ADB: HOdbcDB; ASQL: PWideChar; out AOutStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>실행이 지연된 문장을 실행하고 결과의 다음 행을 읽어 각 컬럼 값을 UTF-16 문자열로 저장한다.</summary>
/// <returns>행을 읽으면 LumiOdbc_ROW, 결과 컬럼이나 남은 행이 없으면 LumiOdbc_DONE, 실패하면 오류 코드를 반환한다.</returns>
function LumiOdbc_Step(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>행이 필요 없는 문장을 (아직이면) 실행하고 결과를 끝까지 읽어 버린다. 명령의 제한 시간은 그 모두를 센다.</summary>
/// <returns>끝까지 갔으면 LumiOdbc_DONE, 실패하면 오류 코드.</returns>
function LumiOdbc_ReadRest(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>ODBC 문장 핸들과 문장이 관리하는 컬럼 및 바인드 버퍼를 해제한다.</summary>
function LumiOdbc_Finalize(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>결과 커서를 닫고 문장을 다시 실행할 수 있게 한다. 매개변수 값은 보존해 다음 LumiOdbc_Step에서 사용한다.</summary>
/// <remarks>주의: 매개변수가 없는 SQL은 호출 즉시 다시 실행되므로 데이터 변경도 반복될 수 있다.</remarks>
function LumiOdbc_Reset(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;

/// <summary>LumiOdbc_Prepare 와 같되, SQL Server 면 문장이 바꾼 행 수를 틀림없이 세게 @@ROWCOUNT 를 묻는 말을 붙여 실행한다.</summary>
/// <remarks>결과 행은 읽어서 버린다. 첫 LumiOdbc_Step 이 LumiOdbc_DONE 을 준 뒤 LumiOdbc_AffectedRows 가 @@ROWCOUNT 다.
///   SET NOCOUNT ON 이 가리지 못하고 트리거의 행 수도 섞이지 않는다.</remarks>
function LumiOdbc_PrepareCounted(ADB: HOdbcDB; ASQL: PWideChar; out AOutStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>그렇게 실행한 문장에서 서버가 스스로 알린 행 수 가운데 가장 큰 것. 하나도 알리지 않았으면 -1.</summary>
function LumiOdbc_ToldRows(ADB: HOdbcDB): Int64; stdcall; external OdbcDll delayed;

{ ---- Column Info ---- }

/// <summary>문장에 저장된 결과 컬럼 수를 반환한다. 실행이 지연된 문장은 첫 실행 전까지 0을 반환한다.</summary>
function LumiOdbc_ColumnCount(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>결과에서 0부터 시작하는 인덱스로 컬럼 이름을 반환한다.</summary>
function LumiOdbc_ColumnName(AStmt: HOdbcStmt; ACol: Integer): PWideChar; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼에 대해 ODBC 타입을 SCODBC 타입 코드로 변환한다. NULL이거나 읽을 값이 없으면 LumiOdbc_NULL을 반환한다.</summary>
function LumiOdbc_ColumnType(AStmt: HOdbcStmt; ACol: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>결과 컬럼의 ODBC 타입 코드를 변환해 저장한 타입 이름을 반환한다.</summary>
function LumiOdbc_ColumnDeclType(AStmt: HOdbcStmt; ACol: Integer): PWideChar; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼 문자열을 64비트 정수로 변환한다. NULL이거나 읽을 값이 없으면 0을 반환한다.</summary>
function LumiOdbc_ColumnInt64(AStmt: HOdbcStmt; ACol: Integer): Int64; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼 문자열을 배정밀도 실수로 변환한다. NULL이거나 읽을 값이 없으면 0을 반환한다.</summary>
function LumiOdbc_ColumnDouble(AStmt: HOdbcStmt; ACol: Integer): Double; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼 값을 문장이 관리하는 UTF-16 문자열 포인터로 반환한다. NULL이거나 읽을 값이 없으면 nil을 반환한다.</summary>
function LumiOdbc_ColumnText(AStmt: HOdbcStmt; ACol: Integer): PWideChar; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼 값을 담은 내부 버퍼의 포인터를 반환한다. NULL이거나 읽을 값이 없으면 nil을 반환한다.</summary>
/// <remarks>주의: 바이너리 컬럼도 ODBC에서 UTF-16 문자열로 읽은 버퍼를 반환하므로 원본 바이너리가 필요할 때는 사용할 수 없다.</remarks>
function LumiOdbc_ColumnBlob(AStmt: HOdbcStmt; ACol: Integer): Pointer; stdcall; external OdbcDll delayed;
/// <summary>현재 행에 저장된 컬럼 문자열의 UTF-16 바이트 수를 반환한다. 끝의 널 문자는 길이에서 제외한다.</summary>
function LumiOdbc_ColumnBytes(AStmt: HOdbcStmt; ACol: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>현재 행의 컬럼이 NULL이거나 읽을 값이 없으면 1, 값이 있으면 0을 반환한다.</summary>
function LumiOdbc_ColumnIsNull(AStmt: HOdbcStmt; ACol: Integer): Integer; stdcall; external OdbcDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>준비한 SQL에서 ODBC가 보고한 매개변수 자리 수를 반환한다.</summary>
function LumiOdbc_BindParamCount(AStmt: HOdbcStmt): Integer; stdcall; external OdbcDll delayed;
/// <summary>64비트 정수를 문자열로 변환해 1부터 시작하는 매개변수 위치에 저장한다.</summary>
function LumiOdbc_BindInt64(AStmt: HOdbcStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external OdbcDll delayed;
/// <summary>배정밀도 실수를 1부터 시작하는 매개변수 위치에 저장한다. SQL Server 에는 float 로, 그 밖의 DBMS 에는 문자열로 보낸다.</summary>
function LumiOdbc_BindDouble(AStmt: HOdbcStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external OdbcDll delayed;
/// <summary>지수 없는 십진 글자(소수점은 마침표)를 1부터 시작하는 매개변수 위치에 저장한다. SQL Server 에는 decimal(APrecision, AScale) 로 보낸다.</summary>
/// <remarks>SQL Server 가 아니거나 정밀도가 38 을 넘으면 문자열로 보낸다.</remarks>
function LumiOdbc_BindDecimal(AStmt: HOdbcStmt; AIdx: Integer; AText: PWideChar; APrecision, AScale: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>연결한 서버가 SQL Server 이면 1.</summary>
function LumiOdbc_IsSqlServer(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>SQL Server: 지금까지 보낸 문장의 글로 보아 세션에 남았을 수 있는 것. 1 = 글로 연 트랜잭션, 2 = 격리 수준(더한 값).</summary>
function LumiOdbc_SessionState(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>SQL Server: 다음 요청이 세션을 로그인 직후로 되돌리게 한다(열린 트랜잭션·SET·#임시 표). 서버에 따로 다녀오지 않는다.</summary>
/// <remarks>주의: 격리 수준은 되돌아오지 않는다. SQL Server 가 아니거나 드라이버가 못 하면 LumiOdbc_ERROR.</remarks>
function LumiOdbc_RenewSession(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>준비한 문의 매개변수를 서버가 어떤 타입(SQL_* 번호)으로 보는지 ATypes 의 ACount 칸에 채운다. 서버에 한 번 다녀온다.</summary>
/// <remarks>서버가 추론하지 못하는 문장이면 LumiOdbc_ERROR 이고 문은 그대로 쓸 수 있다.</remarks>
function LumiOdbc_DescribeParams(AStmt: HOdbcStmt; ATypes: PInteger; ACount: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>UTF-16 문자열을 복사해 1부터 시작하는 매개변수 위치에 저장한다. AValue가 nil이면 빈 문자열을 저장한다.</summary>
/// <remarks>주의: 매개변수 수보다 큰 인덱스는 값을 저장하지 않아도 LumiOdbc_OK를 반환한다.</remarks>
function LumiOdbc_BindText(AStmt: HOdbcStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external OdbcDll delayed;
/// <summary>AData의 ASize 바이트를 1부터 시작하는 매개변수 위치에 복사한다. AData가 nil이거나 ASize가 0 이하면 빈 바이너리 값을 저장한다.</summary>
function LumiOdbc_BindBlob(AStmt: HOdbcStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>1부터 시작하는 매개변수 위치에 SQL NULL을 지정한다.</summary>
function LumiOdbc_BindNull(AStmt: HOdbcStmt; AIdx: Integer): Integer; stdcall; external OdbcDll delayed;

{ ---- Transaction ---- }

/// <summary>연결의 자동 커밋을 꺼 수동으로 트랜잭션을 종료할 수 있게 한다. SQL Server 에는 BEGIN TRANSACTION 을 보낸다.</summary>
function LumiOdbc_Begin(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>연결의 트랜잭션을 커밋하고 성공하면 자동 커밋을 다시 켜도록 요청한다.</summary>
function LumiOdbc_Commit(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>연결의 트랜잭션을 롤백하고 성공하면 자동 커밋을 다시 켜도록 요청한다.</summary>
function LumiOdbc_Rollback(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>연결의 ODBC 자동 커밋 설정이 켜져 있으면 1, 꺼져 있으면 0을 반환한다. SQL Server 는 LumiOdbc_Begin 이 연 트랜잭션이 없으면 1이다.</summary>
function LumiOdbc_IsAutoCommit(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;

{ ---- Cancel ---- }

/// <summary>연결에 등록된 준비 문장이 있으면 ODBC에 취소를 요청한다.</summary>
/// <remarks>주의: LumiOdbc_OK는 취소 요청의 성공 여부를 보장하지 않는다.</remarks>
function LumiOdbc_Cancel(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;

{ ---- Server-side info messages (PRINT / RAISERROR severity ≤ 10) ----
  lumiodbc.dll 빌드 후 활성. 미빌드 DLL 호출 시 EExternalException — 호출자 try/except. }
/// <summary>연결에 쌓여 아직 수거하지 않은 서버 정보 및 경고 메시지 수를 반환한다.</summary>
function LumiOdbc_GetInfoMessageCount(ADB: HOdbcDB): Integer; stdcall; external OdbcDll delayed;
/// <summary>쌓인 정보 메시지를 줄바꿈으로 연결해 ABuf에 복사하고 연결에서 제거한다.</summary>
/// <returns>복사하면 제거한 메시지 수를 반환한다. ABuf가 nil이거나 공간이 부족하면 메시지를 보존하고 끝의 널 문자를 포함한 필요 UTF-16 코드 단위 수를 반환한다. 메시지가 없으면 0을 반환한다.</returns>
function LumiOdbc_DrainInfoMessages(ADB: HOdbcDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>ODBC 카탈로그에서 테이블과 뷰의 이름 및 종류를 조회해 JSON 배열로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
/// <remarks>주의: 메타데이터 함수는 ABufLen이 반환 길이 이하이면 결과를 잘라 복사한다. 전체 결과를 받으려면 반환 길이에 1을 더한 크기의 버퍼를 전달한다.</remarks>
function LumiOdbc_GetTables(ADB: HOdbcDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>지정한 테이블의 컬럼 이름, 타입, NULL 허용 여부, 기본값, 기본 키 여부를 JSON 배열로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetColumns(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>지정한 테이블의 인덱스별 이름, 고유 여부, 구성 컬럼을 JSON 배열로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetIndexes(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>지정한 테이블이 다른 테이블을 참조하는 컬럼과 갱신·삭제 시 적용할 규칙을 JSON 배열로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetForeignKeys(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>SQL Server에서 지정한 테이블의 트리거 이름을 조회해 JSON 배열로 기록한다. 테이블 이름이 비어 있으면 전체 트리거를 조회한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetTriggers(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>DBMS 버전과 SQL Server에서 조회한 데이터베이스 이름, 테이블 수, 파일 크기, 정렬 규칙을 JSON 객체로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetDBInfo(ADB: HOdbcDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>SQL Server에서 저장된 객체 정의를 조회하거나 컬럼과 기본 키 정보로 CREATE TABLE 문을 구성한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetTableSQL(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;
/// <summary>SQL Server에서 지정한 테이블의 컬럼 타입, 기본값, 키 제약과 계산 컬럼 여부를 조회해 JSON 객체로 기록한다.</summary>
/// <returns>끝의 널 문자를 제외한 전체 결과의 UTF-16 코드 단위 수를 반환한다. ABuf가 nil이면 길이만 조회한다.</returns>
function LumiOdbc_GetTableInfo(ADB: HOdbcDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OdbcDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
