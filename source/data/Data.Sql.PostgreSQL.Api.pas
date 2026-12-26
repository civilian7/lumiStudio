/// <summary>
///   lumipgsql.dll import 선언. PostgreSQL 래퍼 DLL.
/// </summary>
unit Data.Sql.PostgreSQL.Api;

{$WARN SYMBOL_PLATFORM OFF}

interface

const
  PgSQLDll = 'lumipgsql.dll';

  { Result codes }
  LumiPgsql_OK      = 0;
  LumiPgsql_ERROR   = 1;
  LumiPgsql_BUSY    = 5;
  LumiPgsql_NOMEM   = 7;
  LumiPgsql_MISUSE  = 21;
  LumiPgsql_ROW     = 100;
  LumiPgsql_DONE    = 101;

  { Column types }
  LumiPgsql_INTEGER  = 1;
  LumiPgsql_FLOAT    = 2;
  LumiPgsql_TEXT     = 3;
  LumiPgsql_BLOB     = 4;
  LumiPgsql_NULL     = 5;

  { LumiPgsql_TransactionStatus }
  PG_TRANSACTION_IDLE   = 0;
  PG_TRANSACTION_ACTIVE = 1;  { a statement is still running }
  PG_TRANSACTION_OPEN   = 2;
  PG_TRANSACTION_FAILED = 3;  { a COMMIT would roll back }
  LumiPgsql_DATE     = 6;
  LumiPgsql_DATETIME = 7;

  { Flags }
  LumiPgsql_FLAG_SSL = $0001;

type
  HPgDB   = type Pointer;
  HPgStmt = type Pointer;

{ ---- Lifecycle ---- }

/// <summary>URI로 메타데이터 조회용 연결과 SQL 실행용 연결을 열고 핸들을 AOutDB에 저장한다.</summary>
/// <remarks>연결에 실패해도 오류 정보가 담긴 핸들이 반환될 수 있다. 오류를 확인한 뒤 LumiPgsql_Close를 호출한다.</remarks>
function LumiPgsql_Open(AURI: PWideChar; out AOutDB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>메타데이터 조회용 연결과 SQL 실행용 연결을 닫고 데이터베이스 핸들을 해제한다.</summary>
function LumiPgsql_Close(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>데이터베이스 핸들에 저장된 오류 메시지를 UTF-16 문자열 포인터로 반환한다.</summary>
function LumiPgsql_GetErrorMessage(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>데이터베이스 핸들에 저장된 래퍼 오류 코드를 반환한다.</summary>
function LumiPgsql_GetErrorCode(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>서버 오류 결과에서 저장한 5자리 SQLSTATE를 반환한다.</summary>
/// <remarks>주의: LumiPgsql_Execute가 성공해도 저장된 SQLSTATE는 남을 수 있다.</remarks>
function LumiPgsql_GetSqlState(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>메타데이터 조회용 연결의 상태를 확인하고 비정상이면 재연결을 시도한다.</summary>
function LumiPgsql_Ping(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>명령 하나의 답을 기다리는 최대 시간(ms)을 정한다. 0 은 제한 없음.</summary>
/// <remarks>그 시간 동안 서버가 답하지 않으면 그 호출은 오류로 끝나고 연결은 망가진 것으로 표시된다(<c>LumiPgsql_IsBroken</c>).</remarks>
function LumiPgsql_SetCommandTimeout(ADB: HPgDB; ATimeoutMs: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>답이 없어 버린 연결이면 1 을 돌려준다. 그런 연결은 닫는 것 말고는 쓸 수 없다.</summary>
function LumiPgsql_IsBroken(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>연결을 열 때 저장한 PostgreSQL 서버 버전 문자열을 반환한다.</summary>
function LumiPgsql_ServerVersion(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;

{ ---- Query Execution ---- }

/// <summary>SQL을 동기 실행하고 영향받은 행 수를 저장한 뒤 결과 집합을 폐기한다.</summary>
function LumiPgsql_Execute(ADB: HPgDB; ASQL: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>SQL 실행 결과에서 연결에 마지막으로 저장한 영향받은 행 수를 반환한다.</summary>
function LumiPgsql_AffectedRows(ADB: HPgDB): Int64; stdcall; external PgSQLDll delayed;
/// <summary>작업 세션의 lastval()을 조회해 반환한다. 시퀀스를 쓴 적이 없거나 트랜잭션이 깨졌으면 0.</summary>
/// <remarks>주의: 같은 세션에서 다른 시퀀스가 마지막으로 사용됐다면 그 값이 반환될 수 있다.</remarks>
function LumiPgsql_LastInsertId(ADB: HPgDB): Int64; stdcall; external PgSQLDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>SQL 실행에 사용할 문장 핸들을 AOutStmt에 저장한다.</summary>
/// <remarks>주의: 매개변수가 없는 SQL은 호출 즉시 실행한다. $N을 감지한 SQL은 첫 LumiPgsql_Step에서 바인딩한 값으로 실행한다.</remarks>
function LumiPgsql_Prepare(ADB: HPgDB; ASQL: PWideChar; out AOutStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>다음 결과 행을 읽어 현재 행으로 설정한다.</summary>
/// <returns>행을 읽으면 LumiPgsql_ROW, 결과가 끝나면 LumiPgsql_DONE, 실행에 실패하면 LumiPgsql_ERROR를 반환한다.</returns>
function LumiPgsql_Step(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>남은 결과를 소비하고 문장 핸들과 결과 버퍼를 해제한다.</summary>
function LumiPgsql_Finalize(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 행을 무효화하고 매개변수가 있는 문장을 다음 LumiPgsql_Step에서 재실행할 수 있게 한다.</summary>
/// <remarks>주의: 매개변수가 없는 문장은 LumiPgsql_OK가 반환되어도 커서가 처음으로 돌아가지 않는다.</remarks>
function LumiPgsql_Reset(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;

{ ---- Column Info ---- }

/// <summary>문장에 저장된 결과 열의 수를 반환한다.</summary>
/// <remarks>매개변수가 있는 문장의 열 정보는 첫 LumiPgsql_Step에서 결과를 받은 뒤 채워진다.</remarks>
function LumiPgsql_ColumnCount(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>결과 집합에서 0부터 시작하는 ACol 위치의 열 이름을 반환한다.</summary>
function LumiPgsql_ColumnName(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol 위치 값의 SCPG 유형 코드를 반환한다.</summary>
/// <returns>값이 NULL이거나 현재 행 또는 열이 유효하지 않으면 LumiPgsql_NULL을 반환한다.</returns>
function LumiPgsql_ColumnType(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>0부터 시작하는 ACol 위치의 결과 열 타입 OID를 래퍼의 타입 이름으로 변환해 반환한다.</summary>
function LumiPgsql_ColumnDeclType(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치 값을 64비트 정수로 변환한다. 열 인덱스는 0부터 시작한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 NULL이면 0을 반환한다.</returns>
function LumiPgsql_ColumnInt64(AStmt: HPgStmt; ACol: Integer): Int64; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치 값을 배정밀도 실수로 변환한다. 열 인덱스는 0부터 시작한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 NULL이면 0을 반환한다.</returns>
function LumiPgsql_ColumnDouble(AStmt: HPgStmt; ACol: Integer): Double; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치 값을 UTF-16 문자열 포인터로 반환한다. 열 인덱스는 0부터 시작한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 NULL이면 nil을 반환한다.</returns>
/// <remarks>반환된 문자열은 문장 내부 버퍼에 있으므로 다음 행을 읽기 전에 복사한다.</remarks>
function LumiPgsql_ColumnText(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치에서 디코딩한 bytea 데이터의 포인터를 반환한다. 열 인덱스는 0부터 시작한다.</summary>
/// <remarks>데이터 길이는 LumiPgsql_ColumnBytes로 확인하고 다음 행을 읽기 전에 복사한다.</remarks>
function LumiPgsql_ColumnBlob(AStmt: HPgStmt; ACol: Integer): Pointer; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치에서 디코딩한 bytea 데이터의 바이트 수를 반환한다. 열 인덱스는 0부터 시작한다.</summary>
function LumiPgsql_ColumnBytes(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 행의 ACol 위치 값이 SQL NULL이면 1, 값이 있으면 0을 반환한다. 열 인덱스는 0부터 시작한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않아도 1을 반환한다.</returns>
function LumiPgsql_ColumnIsNull(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>SQL에서 감지한 $N 번호의 최댓값을 바인딩 슬롯 수로 반환한다.</summary>
function LumiPgsql_BindParamCount(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 64비트 정수를 십진 문자열로 저장한다.</summary>
/// <remarks>주의: 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindInt64(AStmt: HPgStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external PgSQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 배정밀도 실수를 문자열로 저장한다.</summary>
/// <remarks>주의: 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindDouble(AStmt: HPgStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external PgSQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 십진 글자(소수점은 마침표)를 numeric 타입으로 저장한다.</summary>
/// <remarks>주의: 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindNumeric(AStmt: HPgStmt; AIdx: Integer; AText: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>서버가 문장의 매개변수를 어떤 타입(OID)으로 보는지 묻는다. 준비만 하고 실행하지 않는다.</summary>
/// <remarks>ATypes 는 우리가 정한 타입(0 이면 서버가 추론), AOutTypes 는 답이며 둘 다 ACount 칸이다. 서버가 문장을 거절하면
///   LumiPgsql_ERROR(오류 글과 SQLSTATE), 물을 수 없는 상태이면 LumiPgsql_MISUSE. 트랜잭션은 깨지지 않는다.</remarks>
function LumiPgsql_DescribeParams(ADB: HPgDB; ASQL: PWideChar; ATypes: PInteger; ACount: Integer; AOutTypes: PInteger): Integer; stdcall; external PgSQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 UTF-16 입력을 UTF-8 문자열로 저장한다.</summary>
/// <remarks>주의: nil은 빈 문자열로 저장한다. 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindText(AStmt: HPgStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>AData에서 ASize 바이트를 복사해 1부터 시작하는 AIdx 매개변수에 바이너리 값으로 저장한다.</summary>
/// <remarks>주의: 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindBlob(AStmt: HPgStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 SQL NULL을 지정한다.</summary>
/// <remarks>주의: 매개변수가 없거나 AIdx가 범위를 벗어나면 값을 저장하지 않고 LumiPgsql_OK를 반환한다.</remarks>
function LumiPgsql_BindNull(AStmt: HPgStmt; AIdx: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Transaction ---- }

/// <summary>작업 연결에서 BEGIN을 실행해 트랜잭션을 시작한다.</summary>
function LumiPgsql_Begin(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>작업 연결에서 COMMIT을 실행해 트랜잭션을 확정한다.</summary>
function LumiPgsql_Commit(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>작업 연결에서 ROLLBACK을 실행해 트랜잭션을 되돌린다.</summary>
function LumiPgsql_Rollback(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>래퍼가 트랜잭션 진행 중으로 기록했으면 0, 그 외에는 1을 반환한다.</summary>
/// <remarks>주의: SQL로 직접 트랜잭션을 제어하면 래퍼의 기록과 서버 상태가 어긋날 수 있다.</remarks>
function LumiPgsql_IsAutoCommit(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>서버가 마지막 답에서 알려 준 트랜잭션 상태(PG_TRANSACTION_*). 서버에 다녀오지 않으며, 직접 보낸 BEGIN 도 안다.</summary>
function LumiPgsql_TransactionStatus(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;

{ ---- Interrupt ---- }

/// <summary>작업 연결에서 실행 중인 쿼리의 취소를 서버에 요청한다.</summary>
function LumiPgsql_Cancel(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;

{ ---- Server-side notices (NOTICE / WARNING / RAISE NOTICE) ----
  DLL 빌드 후 활성화. 미빌드 DLL 호출 시 EExternalException — 호출자가 try/except. }
/// <summary>연결에 누적된 서버 알림과 경고 메시지의 수를 반환한다.</summary>
function LumiPgsql_GetNoticeCount(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>누적된 서버 메시지를 줄바꿈으로 이어 ABuf에 쓰고 기록에 성공하면 누적분을 비운다.</summary>
/// <param name="ABufLen">널 문자 자리를 포함한 버퍼 용량(UTF-16 코드 단위).</param>
/// <returns>기록한 길이(널 제외), 메시지가 없으면 0, 버퍼가 없거나 부족하면 필요한 길이(널 포함)의 음수를 반환한다.</returns>
function LumiPgsql_DrainNotices(ADB: HPgDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Bulk COPY FROM STDIN —— multi-VALUES INSERT 대비 10~50× 가속.
  사용: Begin('COPY t FROM STDIN ...') → Data(ptr, len) 반복 → End(nil 또는 err). }
/// <summary>COPY FROM STDIN 명령을 실행해 서버로 데이터를 보낼 준비를 한다.</summary>
function LumiPgsql_CopyBegin(ADB: HPgDB; ASQL: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>진행 중인 COPY FROM STDIN에 AData가 가리키는 ALen 바이트를 보낸다.</summary>
/// <returns>전송할 수 있는 상태가 될 때까지 재시도가 필요하면 LumiPgsql_BUSY를 반환한다.</returns>
function LumiPgsql_CopyData(ADB: HPgDB; AData: PAnsiChar; ALen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>COPY FROM STDIN을 종료하고 서버의 최종 결과를 확인한다.</summary>
/// <param name="AErrorMsg">오류로 중단할 때 서버에 전달할 메시지. nil 또는 빈 문자열이면 정상 종료를 요청한다.</param>
function LumiPgsql_CopyEnd(ADB: HPgDB; AErrorMsg: PWideChar): Integer; stdcall; external PgSQLDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>현재 스키마의 테이블과 뷰 등에서 이름과 종류를 조회해 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetTables(ADB: HPgDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 스키마에서 지정한 테이블의 열 타입, 기본값, 기본 키 등을 조회해 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetColumns(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 스키마에서 지정한 테이블의 인덱스 이름, 고유 여부, 열 목록을 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetIndexes(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 스키마에서 지정한 테이블의 외래 키 참조 대상과 갱신·삭제 규칙을 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetForeignKeys(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>public 스키마에서 트리거 이름을 조회해 JSON 배열로 ABuf에 쓴다.</summary>
/// <param name="ATable">조회할 테이블 이름. nil 또는 빈 문자열이면 public 스키마 전체를 조회한다.</param>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetTriggers(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>데이터베이스 크기, 현재 스키마의 테이블과 뷰 수, 서버 버전과 인코딩을 JSON 객체로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetDBInfo(ADB: HPgDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 스키마의 테이블이나 뷰에 대한 생성 SQL을 재구성해 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetTableSQL(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>현재 스키마에서 지정한 테이블의 열과 제약 조건 정보를 JSON 객체로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 제외한 전체 길이(UTF-16 코드 단위).</returns>
/// <remarks>버퍼가 작으면 출력이 잘린다. 전체를 기록하려면 반환 길이에 널 문자 한 자리를 더해 버퍼를 확보한다.</remarks>
function LumiPgsql_GetTableInfo(ADB: HPgDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
