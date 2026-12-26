/// <summary>
///   lumimysql.dll import 선언. MySQL/MariaDB 래퍼 DLL.
/// </summary>
unit Data.Sql.MySQL.Api;

{$WARN SYMBOL_PLATFORM OFF}

interface

const
  MySQLDll = 'lumimysql.dll';

  { Result codes }
  LumiMysql_OK      = 0;
  LumiMysql_ERROR   = 1;
  LumiMysql_BUSY    = 5;
  LumiMysql_NOMEM   = 7;
  LumiMysql_MISUSE  = 21;
  LumiMysql_ROW     = 100;
  LumiMysql_DONE    = 101;

  { Column types }
  LumiMysql_INTEGER  = 1;
  LumiMysql_FLOAT    = 2;
  LumiMysql_TEXT     = 3;
  LumiMysql_BLOB     = 4;
  LumiMysql_NULL     = 5;
  LumiMysql_DATE     = 6;
  LumiMysql_DATETIME = 7;

  { Flags }
  LumiMysql_FLAG_SSL = $0001;

  { TLS modes (LumiMysql_TlsMode): 주소의 sslmode, 또는 옛 ssl·sslverify·sslca 가 고른 방식 }
  LumiMysql_TLS_LEGACY      = 0;  { 적지 않음: 서버가 TLS 를 하면 verify-full, 못 하면 평문 }
  LumiMysql_TLS_DISABLE     = 1;
  LumiMysql_TLS_PREFER      = 2;
  LumiMysql_TLS_REQUIRE     = 3;  { TLS 필수, 인증서 확인 없음 (sslverify=0) }
  LumiMysql_TLS_VERIFY_FULL = 4;  { TLS 필수, 인증서·호스트 이름 확인 (ssl=1, sslca) }

type
  HMySQLDB   = type Pointer;
  HMySQLStmt = type Pointer;

{ ---- Lifecycle ---- }

/// <summary>URI로 메타데이터 조회용 연결과 SQL 실행용 연결을 열고 AOutDB에 핸들을 저장한다.</summary>
/// <remarks>연결에 실패해도 오류 정보가 담긴 핸들이 반환될 수 있다. 오류를 읽은 뒤 LumiMysql_Close로 해제한다.</remarks>
function LumiMysql_Open(AURI: PWideChar; out AOutDB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>열려 있는 메타데이터 연결과 작업 연결을 닫고 데이터베이스 핸들을 해제한다.</summary>
function LumiMysql_Close(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>데이터베이스 핸들에 저장된 오류 메시지를 UTF-16 문자열 포인터로 반환한다.</summary>
function LumiMysql_GetErrorMessage(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>데이터베이스 핸들에 저장된 MySQL 오류 번호 또는 래퍼 오류 코드를 반환한다.</summary>
function LumiMysql_GetErrorCode(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>연결 또는 준비된 문장의 오류에서 저장한 5자리 SQLSTATE를 반환한다.</summary>
/// <remarks>주의: LumiMysql_Execute가 성공해 오류 코드와 메시지가 지워져도 SQLSTATE는 남을 수 있다.</remarks>
function LumiMysql_GetSqlState(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>메타데이터 연결에 응답을 요청하고, 실패하면 연결 오류를 저장한다.</summary>
function LumiMysql_Ping(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>세션을 접속 직후로 되돌리고 문자 집합을 다시 정한다. ADatabaseChanged 가 0 이 아니면 접속한 데이터베이스로 돌아간다.</summary>
/// <remarks>실패하면 세션이 어떤 상태인지 알 수 없다 — 닫아야 한다.</remarks>
function LumiMysql_ResetSession(ADB: HMySQLDB; ADatabaseChanged: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>명령 하나의 답을 기다리는 최대 시간(ms)을 정한다. 0 은 제한 없음.</summary>
/// <remarks>그 시간 동안 서버가 답하지 않으면 그 호출은 오류로 끝나고 연결은 망가진 것으로 표시된다(<c>LumiMysql_IsBroken</c>).</remarks>
function LumiMysql_SetCommandTimeout(ADB: HMySQLDB; ATimeoutMs: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>답이 없어 버린 연결이면 1 을 돌려준다. 그런 연결은 닫는 것 말고는 쓸 수 없다.</summary>
function LumiMysql_IsBroken(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>메타데이터 연결을 열 때 저장한 서버 버전 문자열을 반환한다.</summary>
function LumiMysql_ServerVersion(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>연결의 TLS 암호 이름(예: TLS_AES_256_GCM_SHA384)을 반환한다. 암호화되지 않은 연결이면 빈 문자열.</summary>
/// <remarks>연결을 열 때 한 번 읽어 둔 값이다.</remarks>
function LumiMysql_SslCipher(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>주소가 고른 TLS 방식(<c>LumiMysql_TLS_*</c>)을 반환한다.</summary>
/// <remarks>LEGACY 나 PREFER 인데 암호 이름이 비어 있으면, 서버가 TLS 를 못 해 평문으로 내려간 연결이다.</remarks>
function LumiMysql_TlsMode(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Query Execution ---- }

/// <summary>작업 연결에서 SQL을 실행하고 첫 문장의 영향 행 수를 저장한 뒤 모든 결과 집합을 폐기한다.</summary>
function LumiMysql_Execute(ADB: HMySQLDB; ASQL: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>직접 실행의 첫 문장 또는 매개변수 있는 준비된 문장이 실행될 때 저장한 영향 행 수를 반환한다.</summary>
/// <remarks>주의: 매개변수 없는 준비된 문장의 실행은 이 값을 갱신하지 않는다.</remarks>
function LumiMysql_AffectedRows(ADB: HMySQLDB): Int64; stdcall; external MySQLDll delayed;
/// <summary>작업 연결에서 mysql_insert_id로 자동 생성 ID를 조회한다.</summary>
function LumiMysql_LastInsertId(ADB: HMySQLDB): Int64; stdcall; external MySQLDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>작업 연결에서 SQL을 준비하고 AOutStmt에 문장 핸들을 저장한다.</summary>
/// <remarks>주의: 매개변수가 없으면 즉시 실행한다. 매개변수가 있으면 첫 LumiMysql_Step에서 실행하며, 바인딩하지 않은 매개변수는 SQL NULL로 전달한다.</remarks>
function LumiMysql_Prepare(ADB: HMySQLDB; ASQL: PWideChar; out AOutStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>실행이 보류된 문장을 먼저 실행하고 다음 결과 행을 읽어 현재 행으로 설정한다.</summary>
/// <returns>행을 읽으면 LumiMysql_ROW, 결과가 없거나 끝났으면 LumiMysql_DONE, 실행이나 읽기에 실패하면 LumiMysql_ERROR를 반환한다.</returns>
function LumiMysql_Step(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>준비된 문장을 닫고 결과 메타데이터와 버퍼, 문장 핸들을 해제한다.</summary>
function LumiMysql_Finalize(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>문장을 초기화하고 현재 행을 무효화한다. 매개변수가 있는 문장은 다음 LumiMysql_Step에서 다시 실행한다.</summary>
/// <remarks>주의: 매개변수가 없는 문장은 즉시 재실행하므로 데이터 변경도 반복될 수 있다.</remarks>
function LumiMysql_Reset(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;

{ ---- Column Info ---- }

/// <summary>준비된 문장에 저장된 결과 열의 수를 반환한다.</summary>
/// <remarks>매개변수가 있는 문장의 결과 열 정보는 첫 LumiMysql_Step에서 실행할 때 구성한다.</remarks>
function LumiMysql_ColumnCount(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>0부터 시작하는 ACol 위치의 결과 열 이름을 반환한다.</summary>
function LumiMysql_ColumnName(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 열 메타데이터를 SCMY 유형 코드로 변환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 LumiMysql_NULL을 반환한다.</returns>
function LumiMysql_ColumnType(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>0부터 시작하는 ACol 위치의 결과 열 유형을 래퍼가 매핑한 SQL 유형 이름으로 반환한다.</summary>
function LumiMysql_ColumnDeclType(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 텍스트 값을 64비트 정수로 변환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 0을 반환한다.</returns>
function LumiMysql_ColumnInt64(AStmt: HMySQLStmt; ACol: Integer): Int64; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 텍스트 값을 배정밀도 실수로 변환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 0을 반환한다.</returns>
function LumiMysql_ColumnDouble(AStmt: HMySQLStmt; ACol: Integer): Double; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 값을 UTF-16 내부 버퍼 포인터로 반환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 nil을 반환한다.</returns>
/// <remarks>문장을 진행, 초기화 또는 해제하기 전에 문자열을 복사한다.</remarks>
function LumiMysql_ColumnText(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 원시 결과 버퍼 포인터를 반환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 nil을 반환한다.</returns>
/// <remarks>길이는 LumiMysql_ColumnBytes로 확인하고, 문장을 진행, 초기화 또는 해제하기 전에 데이터를 복사한다.</remarks>
function LumiMysql_ColumnBlob(AStmt: HMySQLStmt; ACol: Integer): Pointer; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 원시 결과 값 길이를 바이트 단위로 반환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않거나 값이 SQL NULL이면 0을 반환한다.</returns>
function LumiMysql_ColumnBytes(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>현재 행에서 0부터 시작하는 ACol의 값이 SQL NULL이면 1, 값이 있으면 0을 반환한다.</summary>
/// <returns>현재 행이나 열이 유효하지 않아도 1을 반환한다.</returns>
function LumiMysql_ColumnIsNull(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>준비된 SQL에서 서버가 인식한 물음표 매개변수의 수를 반환한다.</summary>
function LumiMysql_BindParamCount(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>64비트 정수를 십진 문자열로 변환해 1부터 시작하는 AIdx 매개변수에 저장한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindInt64(AStmt: HMySQLStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external MySQLDll delayed;
/// <summary>배정밀도 실수를 1부터 시작하는 AIdx 매개변수에 DOUBLE 로 저장한다. NaN·무한대는 문자열로 저장한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindDouble(AStmt: HMySQLStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external MySQLDll delayed;
/// <summary>지수 없는 십진 글자(소수점은 마침표)를 1부터 시작하는 AIdx 매개변수에 DECIMAL 로 저장한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindDecimal(AStmt: HMySQLStmt; AIdx: Integer; AText: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>UTF-16 입력을 UTF-8로 변환해 1부터 시작하는 AIdx 매개변수에 저장한다. nil은 빈 문자열로 저장한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindText(AStmt: HMySQLStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>AData에서 ASize 바이트를 복사해 1부터 시작하는 AIdx 매개변수에 저장한다. AData가 nil이거나 ASize가 0 이하면 빈 바이너리 값을 저장한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindBlob(AStmt: HMySQLStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>1부터 시작하는 AIdx 매개변수에 SQL NULL을 지정한다.</summary>
/// <remarks>주의: AIdx가 매개변수 수보다 크면 값을 저장하지 않고 LumiMysql_OK를 반환한다.</remarks>
function LumiMysql_BindNull(AStmt: HMySQLStmt; AIdx: Integer): Integer; stdcall; external MySQLDll delayed;

{ ---- Transaction ---- }

/// <summary>작업 연결에서 START TRANSACTION을 실행하고 성공하면 트랜잭션 진행 상태를 기록한다.</summary>
function LumiMysql_Begin(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>작업 연결에서 COMMIT을 실행하고 래퍼의 트랜잭션 진행 상태를 해제한다.</summary>
/// <remarks>주의: SQL 실행에 실패해도 래퍼의 트랜잭션 진행 상태는 해제된다.</remarks>
function LumiMysql_Commit(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>작업 연결에서 ROLLBACK을 실행하고 래퍼의 트랜잭션 진행 상태를 해제한다.</summary>
/// <remarks>주의: SQL 실행에 실패해도 래퍼의 트랜잭션 진행 상태는 해제된다.</remarks>
function LumiMysql_Rollback(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>래퍼에 기록된 트랜잭션이 진행 중이면 0을 반환하고, 그 외에는 메타데이터 연결에서 @@autocommit을 조회한다.</summary>
/// <returns>트랜잭션 진행 중이거나 조회한 자동 커밋 설정이 꺼져 있으면 0을 반환한다. 설정이 켜져 있거나 조회에 실패하면 1을 반환한다.</returns>
/// <remarks>주의: 작업 연결에서 SQL로 직접 바꾼 트랜잭션이나 자동 커밋 상태는 반영되지 않을 수 있다.</remarks>
function LumiMysql_IsAutoCommit(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>서버가 마지막 답에서 트랜잭션 안이라고 했으면 1. 서버에 다녀오지 않으며, 직접 보낸 START TRANSACTION 도 안다.</summary>
/// <remarks>주의: 오류 답에는 상태가 없다 — 실패한 문장 뒤에는 그 앞의 상태다.</remarks>
function LumiMysql_InTransaction(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Interrupt ---- }

/// <summary>메타데이터 연결에서 KILL QUERY를 실행해 작업 연결의 현재 쿼리 취소를 요청한다.</summary>
function LumiMysql_Kill(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>현재 스키마의 테이블과 뷰 이름 및 유형을 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetTables(ADB: HMySQLDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>현재 스키마의 ATable 열 이름, 타입, 기본값과 제약 정보를 선언 순서대로 JSON 배열에 담아 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetColumns(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>ATable의 기본 키를 제외한 인덱스 이름, 고유 여부와 구성 열을 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetIndexes(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>ATable의 외래 키별 참조 테이블과 열, 갱신 및 삭제 규칙을 JSON 배열로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetForeignKeys(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>ATable의 트리거 이름을 JSON 배열로 ABuf에 쓴다. ATable이 nil이거나 비어 있으면 현재 스키마 전체를 조회한다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetTriggers(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>현재 스키마의 데이터와 인덱스 크기 합계, 테이블 수, 문자셋 및 서버 버전을 JSON 객체로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetDBInfo(ADB: HMySQLDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>SHOW CREATE TABLE로 ATable의 테이블 또는 뷰 생성 SQL을 조회해 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetTableSQL(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>ATable의 열 정의와 기본값, 키, 생성 열 및 정렬 규칙 정보를 JSON 객체로 ABuf에 쓴다.</summary>
/// <returns>널 문자를 뺀 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 부족하면 출력만 잘린다.</returns>
function LumiMysql_GetTableInfo(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
