/// <summary>
///   lumioracle.dll import 선언. Oracle OCI 래퍼 DLL.
/// </summary>
unit Data.Sql.Oracle.Api;

interface

const
  OracleDll = 'lumioracle.dll';

  { Result codes }
  LumiOracle_OK      = 0;
  LumiOracle_ERROR   = 1;
  LumiOracle_BUSY    = 5;
  LumiOracle_NOMEM   = 7;
  LumiOracle_MISUSE  = 21;
  LumiOracle_ROW     = 100;
  LumiOracle_DONE    = 101;

  { Column types }
  LumiOracle_INTEGER  = 1;
  LumiOracle_FLOAT    = 2;
  LumiOracle_TEXT     = 3;
  LumiOracle_BLOB     = 4;
  LumiOracle_NULL     = 5;
  LumiOracle_DATE     = 6;
  LumiOracle_DATETIME = 7;
  LumiOracle_CLOB     = 8;
  LumiOracle_NCLOB    = 9;

  { Flags }
  LumiOracle_FLAG_SYSDBA = $0001;

type
  HOracleDB   = type Pointer;
  HOracleStmt = type Pointer;

// 'delayed' 지시어가 플랫폼 심볼 경고(SYMBOL_PLATFORM)를 유발하므로
// 외부 함수 선언 구간에 한정해 경고를 끄고, 구간 종료 후 다시 켠다.
{$WARN SYMBOL_PLATFORM OFF}

{ ---- Lifecycle ---- }

/// <summary>URI로 메타데이터용과 SQL 실행용 Oracle 세션을 열고 AOutDB에 연결 핸들을 돌려준다.</summary>
function LumiOracle_Open(AURI: PWideChar; out AOutDB: HOracleDB): Integer; stdcall; external OracleDll delayed;

/// <summary>두 Oracle 세션을 종료하고 연결 핸들과 OCI 환경을 해제한다.</summary>
function LumiOracle_Close(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

/// <summary>연결에 기록된 마지막 오류 메시지를 내부 버퍼에 복사해 그 포인터를 반환한다.</summary>
function LumiOracle_GetErrorMessage(ADB: HOracleDB): PWideChar; stdcall; external OracleDll delayed;
/// <summary>연결에 기록된 마지막 OCI 또는 래퍼 오류 코드를 반환한다.</summary>
function LumiOracle_GetErrorCode(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>메타데이터용 세션에 OCI 핑을 보내 응답을 확인한다.</summary>
function LumiOracle_Ping(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>명령 하나의 답을 기다리는 최대 시간(ms)을 정한다. 0 은 제한 없음.</summary>
/// <remarks>그 시간 동안 서버가 답하지 않으면 그 호출은 오류로 끝나고 연결은 망가진 것으로 표시된다(<c>LumiOracle_IsBroken</c>).</remarks>
function LumiOracle_SetCommandTimeout(ADB: HOracleDB; ATimeoutMs: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>세션을 쓰는 사람의 이름(<c>V$SESSION.CLIENT_IDENTIFIER</c>, 64바이트까지)을 정한다. 빈 글이면 지운다. 다음 호출에 실려 간다.</summary>
function LumiOracle_SetClientName(ADB: HOracleDB; AName: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>답이 없어 버린 연결이면 1 을 돌려준다. 그런 연결은 닫는 것 말고는 쓸 수 없다.</summary>
function LumiOracle_IsBroken(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>연결을 열 때 읽어 둔 Oracle 서버 버전 문자열을 반환한다.</summary>
function LumiOracle_ServerVersion(ADB: HOracleDB): PWideChar; stdcall; external OracleDll delayed;

{ ---- Query Execution ---- }

/// <summary>작업 세션에서 SQL을 즉시 실행하고 결과 행을 가져오지 않는다.</summary>
function LumiOracle_Execute(ADB: HOracleDB; ASQL: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>직접 실행 또는 준비된 비SELECT 문 실행에서 마지막으로 기록된 영향 행 수를 반환한다.</summary>
function LumiOracle_AffectedRows(ADB: HOracleDB): Int64; stdcall; external OracleDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>SQL을 준비해 문장 핸들을 돌려준다. 바인드 자리가 없으면 준비 중에 실행한다.</summary>
/// <remarks>주의: 바인드 자리가 있으면 첫 Step 또는 컬럼 수·이름·선언 타입 조회가 실행을 시도하므로 그 전에 바인딩을 끝내야 한다.</remarks>
function LumiOracle_Prepare(ADB: HOracleDB; ASQL: PWideChar; out AOutStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>실행이 지연된 문장을 실행하고 SELECT의 다음 행을 가져온다.</summary>
/// <returns>행을 읽으면 LumiOracle_ROW, 더 읽을 행이 없거나 SELECT가 아니면 LumiOracle_DONE, 실패하면 오류 코드를 반환한다.</returns>
function LumiOracle_Step(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>문장의 OCI 핸들과 바인드 및 결과 버퍼를 해제한다.</summary>
function LumiOracle_Finalize(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>현재 행의 조회 상태와 입력·출력 바인드 버퍼를 비운다.</summary>
/// <remarks>주의: 커서 위치와 실행 상태는 그대로이므로 처음부터 다시 실행하려면 문장을 해제하고 다시 준비해야 한다.</remarks>
function LumiOracle_Reset(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;

{ ---- Column Info ---- }

/// <summary>SELECT 결과에 포함된 컬럼 수를 반환한다. 실행이 지연된 문장은 먼저 실행을 시도한다.</summary>
function LumiOracle_ColumnCount(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>SELECT 결과에서 인덱스가 0부터 시작하는 컬럼의 이름을 반환한다. 실행이 지연된 문장은 먼저 실행을 시도한다.</summary>
function LumiOracle_ColumnName(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼을 SCORA 타입 코드로 반환한다. 아직 행을 읽지 않았거나 인덱스가 범위를 벗어나거나 값이 NULL이면 LumiOracle_NULL을 반환한다.</summary>
function LumiOracle_ColumnType(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>SELECT 결과 컬럼의 Oracle 타입 이름을 반환한다. 실행이 지연된 문장은 먼저 실행을 시도한다.</summary>
function LumiOracle_ColumnDeclType(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼 문자열을 64비트 정수로 변환한다. NULL이거나 읽을 값이 없으면 0을 반환한다.</summary>
function LumiOracle_ColumnInt64(AStmt: HOracleStmt; ACol: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼 문자열을 배정밀도 실수로 변환한다. NULL이거나 읽을 값이 없으면 0을 반환한다.</summary>
function LumiOracle_ColumnDouble(AStmt: HOracleStmt; ACol: Integer): Double; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼을 UTF-16 문자열로 반환한다. NULL은 nil, LOB와 RAW 계열은 종류를 나타내는 표시 문자열을 반환한다.</summary>
function LumiOracle_ColumnText(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼 값 전체를 담은, 문장이 관리하는 버퍼의 포인터를 반환한다. 길이는 ColumnBytes다.</summary>
/// <remarks>NULL과 빈 값, 그리고 BLOB을 읽지 못했을 때는 nil이다. BLOB은 이 함수가 처음 불릴 때 서버에서 통째로 읽으므로, 다 필요하지 않으면
/// 먼저 ColumnBytes로 길이를 본다.</remarks>
function LumiOracle_ColumnBlob(AStmt: HOracleStmt; ACol: Integer): Pointer; stdcall; external OracleDll delayed;
/// <summary>ColumnBlob이 가리키는 값의 길이를 바이트로 반환한다. 글은 UTF-16 바이트 단위다. BLOB의 길이를 읽지 못하면 -1이다.</summary>
function LumiOracle_ColumnBytes(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>BLOB·RAW·LONG RAW 값의 길이(바이트). BLOB은 2 GB를 넘어도 된다. 읽지 못하거나 바이너리 열이 아니면 -1이다.</summary>
function LumiOracle_ColumnLength(AStmt: HOracleStmt; ACol: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>BLOB·RAW·LONG RAW 값의 AOffset(0부터) 자리에서 ASize 바이트까지 ABuffer에 읽는다. BLOB은 그 조각만 서버에서 읽는다.</summary>
/// <param name="AReceived">읽은 바이트 수. 값의 끝에서는 ASize보다 적다.</param>
/// <remarks>글(CLOB 포함)에는 쓰지 못한다. CLOB의 자리는 바이트가 아니라 글자로 세고, 글은 행과 함께 통째로 온다.</remarks>
function LumiOracle_ReadPart(AStmt: HOracleStmt; ACol: Integer; AOffset: Int64; ABuffer: Pointer; ASize: Integer;
  out AReceived: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>현재 행의 컬럼이 NULL이거나 읽을 값이 없으면 1, 값이 있으면 0을 반환한다.</summary>
function LumiOracle_ColumnIsNull(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>준비한 SQL에서 OCI가 보고한 입력 및 출력 바인드 자리 수를 반환한다.</summary>
function LumiOracle_BindParamCount(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>64비트 정수를 문자열로 변환해 1부터 시작하는 입력 바인드 위치에 등록한다.</summary>
function LumiOracle_BindInt64(AStmt: HOracleStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external OracleDll delayed;
/// <summary>배정밀도 실수를 문자열로 변환해 1부터 시작하는 입력 바인드 위치에 등록한다.</summary>
function LumiOracle_BindDouble(AStmt: HOracleStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external OracleDll delayed;
/// <summary>Oracle NUMBER 의 바이트(SQLT_NUM, 1~21 바이트)를 1부터 시작하는 입력 바인드 위치에 등록한다. 세션의 숫자 형식을 거치지 않는다.</summary>
function LumiOracle_BindNumber(AStmt: HOracleStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>UTF-16 문자열을 복사해 1부터 시작하는 입력 바인드 위치에 등록한다. AValue가 nil이면 SQL NULL을 바인딩한다.</summary>
function LumiOracle_BindText(AStmt: HOracleStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>AData에서 ASize 바이트를 복사해 1부터 시작하는 입력 바인드 위치에 등록한다.</summary>
/// <remarks>주의: AData가 nil이거나 ASize가 0 이하이면 SQL NULL로 바인딩한다.</remarks>
function LumiOracle_BindBlob(AStmt: HOracleStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>1부터 시작하는 입력 바인드 위치에 SQL NULL을 등록한다.</summary>
function LumiOracle_BindNull(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>날짜·시각을 TIMESTAMP 로 바인드합니다(DATE·TIMESTAMP·TIMESTAMP WITH TIME ZONE 열 모두 서버가 맞춰 받음).</summary>
function LumiOracle_BindTimestamp(AStmt: HOracleStmt; AIdx: Integer; AYear, AMonth, ADay, AHour, AMinute, ASecond, AMilliSecond: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- OUT Parameter Binding (RETURNING / PL-SQL OUT) ---- }

/// <summary>64비트 정수로 읽을 RETURNING 또는 PL/SQL OUT 값을 받을 문자열 버퍼를 1부터 시작하는 위치에 등록한다.</summary>
function LumiOracle_BindOutInt64(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>배정밀도 실수로 읽을 RETURNING 또는 PL/SQL OUT 값을 받을 문자열 버퍼를 1부터 시작하는 위치에 등록한다.</summary>
function LumiOracle_BindOutDouble(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>RETURNING 또는 PL/SQL OUT 문자열을 받을 버퍼를 1부터 시작하는 위치에 등록한다.</summary>
/// <param name="ABufChars">종료 널을 포함한 버퍼 크기를 UTF-16 코드 단위로 지정한다.</param>
function LumiOracle_BindOutText(AStmt: HOracleStmt; AIdx: Integer; ABufChars: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>실행 후 해당 위치의 OUT 값이 NULL이거나 출력 바인드가 없으면 1, 그 외에는 0을 반환한다.</summary>
function LumiOracle_GetOutIsNull(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>실행 후 해당 위치의 OUT 문자열을 64비트 정수로 변환한다. NULL이거나 출력 바인드가 없으면 0을 반환한다.</summary>
function LumiOracle_GetOutInt64(AStmt: HOracleStmt; AIdx: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>실행 후 해당 위치의 OUT 문자열을 배정밀도 실수로 변환한다. NULL이거나 출력 바인드가 없으면 0을 반환한다.</summary>
function LumiOracle_GetOutDouble(AStmt: HOracleStmt; AIdx: Integer): Double; stdcall; external OracleDll delayed;
/// <summary>실행 후 해당 위치의 OUT 문자열을 반환한다. NULL이거나 출력 바인드가 없으면 빈 문자열을 반환한다.</summary>
function LumiOracle_GetOutText(AStmt: HOracleStmt; AIdx: Integer): PWideChar; stdcall; external OracleDll delayed;

{ ---- Transaction ---- }

/// <summary>자동 커밋을 끄고 이후 SQL 실행에서 Oracle의 암시적 트랜잭션을 사용한다.</summary>
function LumiOracle_Begin(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>작업 세션의 트랜잭션을 커밋하고 성공 시 자동 커밋을 켠다.</summary>
function LumiOracle_Commit(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>작업 세션의 트랜잭션을 롤백하고 성공 시 자동 커밋을 켠다.</summary>
function LumiOracle_Rollback(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>자동 커밋이 켜져 있거나 연결 핸들이 nil이면 1, 꺼져 있으면 0을 반환한다.</summary>
function LumiOracle_IsAutoCommit(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

{ ---- Interrupt ---- }

/// <summary>OCIBreak로 작업 세션의 실행 중인 요청을 중단하고 OCIReset으로 세션의 통신 상태를 초기화한다.</summary>
function LumiOracle_Cancel(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>현재 스키마의 테이블 이름과 객체 유형을 JSON 배열로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetTables(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>지정한 테이블의 컬럼 이름, 타입, 기본값과 기본 키 여부 등을 JSON 배열로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetColumns(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>지정한 테이블의 인덱스 이름, 유일성 및 인덱스 컬럼 목록을 JSON 배열로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetIndexes(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>지정한 테이블의 외래 키 컬럼, 참조 대상과 삭제 규칙을 JSON 배열로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetForeignKeys(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>지정한 테이블의 트리거 이름을 JSON 배열로 버퍼에 복사한다. ATable이 nil이거나 빈 문자열이면 현재 스키마 전체를 조회한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetTriggers(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>현재 스키마의 시퀀스 이름, 값 범위, 증가분과 캐시 설정 등을 JSON 배열로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetSequences(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>서버 버전과 조회 가능한 인스턴스, 데이터베이스 이름, 문자 집합 등의 정보를 JSON 객체로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetDBInfo(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>DBMS_METADATA로 현재 스키마의 테이블 DDL을 조회해 버퍼에 복사한다. 테이블 조회가 실패하면 뷰 DDL을 시도한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetTableSQL(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>지정한 테이블의 컬럼과 기본 키·외래 키·고유 여부를 JSON 객체로 버퍼에 복사한다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_GetTableInfo(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- Oracle-specific ---- }

/// <summary>작업 세션에서 DBMS_OUTPUT을 활성화하고 PL/SQL 블록 실행이 성공하면 출력 줄을 모아 저장한다.</summary>
/// <remarks>주의: 블록 실행이 실패하면 직전에 저장한 출력이 남는다.</remarks>
function LumiOracle_ExecuteBlock(ADB: HOracleDB; ASQL: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>마지막으로 저장한 DBMS_OUTPUT을 줄바꿈으로 구분된 문자열로 버퍼에 복사한다. 읽은 뒤에도 저장된 출력은 유지된다.</summary>
/// <returns>종료 널을 제외한 전체 UTF-16 코드 단위 수를 반환한다. ABufLen이 이 길이보다 커야 전체를 복사한다.</returns>
function LumiOracle_ReadDbmsOutput(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;

{$WARN SYMBOL_PLATFORM ON}

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
