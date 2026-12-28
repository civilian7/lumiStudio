/// <summary>
///   데이터베이스 provider 추상화. DB 엔진에 의존하지 않는 범용 인터페이스.
/// </summary>
unit Data.Sql.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.DB,
  Data.Sql.QueryResult;
{$ENDREGION}

resourcestring
  SMetaUnread = '데이터베이스의 목록을 끝까지 읽지 못했습니다: %s';
  SMetaTableUnread = '"%s" 의 정보를 끝까지 읽지 못했습니다: %s';
  SMetaNoAnswer = '드라이버의 답이 없습니다';
  SNoRowCondition = '"%s" 에 행 하나를 가리키는 열(기본 키나 NOT NULL 고유 색인)이 없어 %s 문을 만들지 않습니다';

const
  /// <summary>
  ///   DLL 메타데이터 API 기본 버퍼 크기 (64KB)
  /// </summary>
  META_BUF_SIZE = 65536;
  /// <summary>
  ///   DLL 메타데이터 API 대형 버퍼 크기 (128KB, GetTableInfo 등)
  /// </summary>
  META_BUF_LARGE = 131072;

type
  /// <summary>
  ///   접속을 화면에서 구분하는 색. <c>TColor</c> 와 값이 같아 서로 대입된다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>이 유닛은 화면 타입을 들지 않는다.</b> <c>TColor</c> 를 쓰려고 interface 의
  ///   <c>uses</c> 에 <c>Vcl.Graphics</c> 를 넣으면 이 유닛에 의존하는 <b>모든 것</b>(방언·DDL
  ///   빌더·접속)이 VCL 을 끌고 와, 콘솔·서비스로 도는 응용까지 GDI 를 링크한다.
  ///   값은 그대로 <c>TColor</c> 호환이므로 디자인타임
  ///   코드는 캐스트 없이 그대로 대입한다.
  /// </remarks>
  TDBColor = Integer;

  /// <summary>
  ///   DLL 메타데이터 함수 콜백 (테이블명 없음: GetTables 등)
  /// </summary>
  TMetaFunc = function(AHandle: Pointer; ABuf: PWideChar; ABufSize: Integer): Integer; stdcall;
  /// <summary>
  ///   DLL 메타데이터 함수 콜백 (테이블명 있음: GetColumns 등)
  /// </summary>
  TMetaTableFunc = function(AHandle: Pointer; ATable: PWideChar; ABuf: PWideChar; ABufSize: Integer): Integer; stdcall;

/// <summary>표·열 같은 목록을 읽지 못했거나 읽다가 멈췄음을 알리는 예외를 만듭니다.</summary>
/// <param name="AMessage">서버나 드라이버의 오류. 비었으면 답이 없었다고 적습니다.</param>
/// <param name="ATable">물은 표. 비면 적지 않습니다.</param>
function MetaError(const AMessage: string; const ATable: string = ''): EDatabaseError;
/// <summary><c>CallMetaAPI</c> 가 준 목록. 호출자가 Free.</summary>
/// <exception cref="EDatabaseError">답이 목록이 아닐 때. 빈 목록은 정말 없을 때만 나옵니다.</exception>
function MetaList(const AJSON: string): TJsonArray;
/// <summary><c>CallMetaAPI</c> 가 준 표 하나의 정보. 호출자가 Free.</summary>
/// <exception cref="EDatabaseError">답이 개체가 아닐 때.</exception>
function MetaObject(const AJSON: string): TJsonObject;

/// <summary>
///   DLL 메타데이터 API를 호출하여 JSON 문자열을 반환합니다.
/// </summary>
/// <exception cref="EDatabaseError">목록을 끝까지 읽지 못했을 때.</exception>
function CallMetaAPI(AHandle: Pointer; AFunc: TMetaFunc; ABufSize: Integer = META_BUF_SIZE): string; overload;
/// <summary>
///   DLL 메타데이터 API를 호출하여 JSON 문자열을 반환합니다 (테이블 지정).
/// </summary>
/// <exception cref="EDatabaseError">목록을 끝까지 읽지 못했을 때.</exception>
function CallMetaAPI(AHandle: Pointer; AFunc: TMetaTableFunc; const ATable: string; ABufSize: Integer = META_BUF_SIZE): string; overload;

type
  { ---- 레코드 타입 ---- }

  /// <summary>테이블·뷰의 이름과 일반 테이블, 뷰, 구체화 뷰, 파티션 테이블을 구분하는 종류.</summary>
  TNavTableInfo = record
    Name: string;
    SchemaName: string; // SQL Server 와 ODBC 만: 모든 스키마의 테이블이 나온다. 다른 DB 는 현재 스키마뿐이라 비어 있다
    TableType: string;  // 'table' / 'view' / 'mview' (materialized view) / 'partitioned'
  end;

  /// <summary>스키마 탐색용 컬럼 메타데이터. 타입, 기본값, 키와 NULL 허용 여부 등을 담는다.</summary>
  TNavColumnInfo = record
    AutoIncrement: Boolean;
    DefaultValue: string;
    FKColumn: string;
    FKTable: string;
    Generated: Integer; // 0=일반, 2=STORED, 3=VIRTUAL
    HasDefault: Boolean;
    Name: string;
    ColType: string;
    NotNull: Boolean;
    PK: Integer;
    PKDeferrable: Boolean; // 기본 키의 중복이 커밋 때에야 검사될 수 있다: 트랜잭션 도중에는 두 행이 같은 키일 수 있다
  end;

  /// <summary>인덱스 이름, 구성 컬럼 이름 목록, 고유 인덱스 여부.</summary>
  TNavIndexInfo = record
    Name: string;
    Columns: TArray<string>;
    IsUnique: Boolean;
    IsPartial: Boolean;   // 고유해도 Columns 로 행을 가리키지 못한다: WHERE 가 있는 색인, 식을 쓰는 색인, 꺼진 색인, 커밋 때에야 검사되는(DEFERRABLE) 고유 제약
  end;

  /// <summary>테이블에 연결된 트리거의 이름을 담는다.</summary>
  TNavTriggerInfo = record
    Name: string;
  end;

  /// <summary>엔진 설정이나 서버 정보를 표시하는 이름과 문자열 값의 쌍.</summary>
  TNavPropertyInfo = record
    Name: string;
    Value: string;
  end;

  /// <summary>시퀀스 이름, 보고된 현재 값, 증분.</summary>
  TNavSequenceInfo = record
    Name: string;
    CurrentValue: Int64;
    Increment: Int64;
  end;

  /// <summary>저장 함수·프로시저의 이름, 종류, 반환 타입과 구현 언어.</summary>
  TNavRoutineInfo = record
    Name: string;
    RoutineType: string;  // 'FUNCTION' or 'PROCEDURE'
    ReturnType: string;
    Language: string;      // PG: plpgsql 등
  end;

  /// <summary>외래 키의 원본 컬럼, 참조 테이블·컬럼과 갱신·삭제 시 동작.</summary>
  TNavForeignKeyInfo = record
    FromColumn: string;
    ToTable: string;
    ToColumn: string;
    OnUpdate: string;
    OnDelete: string;
  end;

  /// <summary>
  ///   통합 컬럼 상세 정보 (Structure 탭용)
  /// </summary>
  TNavColumnDetail = record
    Cid: Integer;
    Name: string;
    ColType: string;
    PK: Integer;
    NotNull: Boolean;
    IsUnique: Boolean;
    DefaultValue: string;
    HasDefault: Boolean;
    FKTable: string;
    FKColumn: string;
    FKOnUpdate: string;
    FKOnDelete: string;
    CheckExpr: string;
    Collation: string;
    Generated: Integer;  // 0=normal, 2=stored, 3=virtual
  end;

  /// <summary>
  ///   통합 테이블 상세 정보 (Structure 탭용)
  /// </summary>
  TNavTableDetail = record
    Name: string;
    WithoutRowId: Boolean;
    IsStrict: Boolean;
    Columns: TArray<TNavColumnDetail>;
    TableChecks: TArray<string>;
  end;

  { ---- 쿼리 결과 (범용) ---- }

  /// <summary>
  ///   쿼리 결과 컬럼 타입 (DB 무관)
  /// </summary>
  TColumnKind = (
    ckText,
    ckInteger,
    ckFloat,
    ckBlob,
    ckNull,
    ckBoolean,
    ckDate
  );

  /// <summary>
  ///   파라미터 타입 — Connection 바인딩 시 Kind 별로 적절한
  ///   LumiSqlite_BindText / BindInt / BindDouble / BindBlob / BindNull 디스패치.
  /// </summary>
  TParamKind = (
    pkText,      // 기본 — Value 문자열 그대로
    pkInteger,   // IntValue
    pkFloat,     // FloatValue
    pkBoolean,   // IntValue (0/1) 로 저장
    pkDateTime,  // DateValue (Provider 별 ISO 포맷 또는 native)
    pkBlob,      // BlobData 바이너리
    pkNull       // 명시적 NULL — 빈 문자열과 구별
  );

  /// <summary>파라미터 방향 — pdOut/pdInOut 은 Oracle RETURNING / PL-SQL OUT 회수용.</summary>
  TParamDirection = (
    pdIn,     // 입력 전용 (기본)
    pdOut,    // 출력 전용
    pdInOut   // 입출력
  );

  /// <summary>
  ///   쿼리 파라미터 값. Value(string) 는 backward-compat — 새 코드는
  ///   FromBlob/FromInt/FromDateTime/FromNull 헬퍼로 Kind 명시 권장.
  /// </summary>
  TParamValue = record
    Name: string;
    Value: string;     // pkText 또는 폴백 표현
    Kind: TParamKind;
    IntValue: Int64;   // pkInteger / pkBoolean
    FloatValue: Double;// pkFloat
    IsDecimal: Boolean; // pkFloat 인데 Value 가 십진 글자 그대로('.' 구분자) — 드라이버는 Double 대신 이 글자를 보낸다
    DateValue: TDateTime; // pkDateTime
    BlobData: TBytes;  // pkBlob
    Direction: TParamDirection;  // 기본 pdIn (Default 초기화)
    IsNull: Boolean;   // OUT 회수 결과가 NULL 인지

    /// <summary>이름을 지정하고 문자열을 그대로 담은 입력 파라미터를 생성한다.</summary>
    class function FromText(const AName, AValue: string): TParamValue; static;
    /// <summary>이름을 지정한 64비트 정수 입력 파라미터를 생성하고 문자열 표현도 저장한다.</summary>
    class function FromInt(const AName: string; AValue: Int64): TParamValue; static;
    /// <summary>이름을 지정한 배정밀도 실수 입력 파라미터를 생성하고 모든 자리를 적은 글(소수점은 <c>.</c>)도 저장한다.</summary>
    class function FromFloat(const AName: string; AValue: Double): TParamValue; static;
    /// <summary>금액 입력 파라미터를 생성한다. Kind 는 pkFloat 이고 소수 자리는 Value 에 정확히 남는다.</summary>
    class function FromCurrency(const AName: string; const AValue: Currency): TParamValue; static;
    /// <summary>십진수 글자('.' 구분자, 지수 없음)를 담은 입력 파라미터를 생성한다. Kind 는 pkFloat 이다.</summary>
    /// <exception cref="EConvertError">숫자가 아닐 때.</exception>
    class function FromDecimal(const AName, AText: string): TParamValue; static;
    /// <summary>참과 거짓을 각각 1과 0으로 담는 명명 입력 파라미터를 생성한다.</summary>
    class function FromBool(const AName: string; AValue: Boolean): TParamValue; static;
    /// <summary>날짜·시간 값을 담은 명명 입력 파라미터를 생성하고 초 단위 문자열 표현도 저장한다.</summary>
    class function FromDateTime(const AName: string; AValue: TDateTime): TParamValue; static;
    /// <summary>바이트 배열을 담은 명명 BLOB 입력 파라미터를 생성한다.</summary>
    class function FromBlob(const AName: string; const AData: TBytes): TParamValue; static;
    /// <summary>SQL NULL로 바인딩할 명명 입력 파라미터를 생성한다.</summary>
    class function FromNull(const AName: string): TParamValue; static;
    /// <summary>OUT 파라미터를 선언합니다. Oracle RETURNING / PL-SQL OUT 회수용 자리표시자를 생성합니다.</summary>
    /// <param name="AName">파라미터 이름</param>
    /// <param name="AKind">회수될 값의 타입</param>
    /// <returns>Direction=pdOut, 지정 Kind 로 초기화된 TParamValue</returns>
    class function FromOut(const AName: string; AKind: TParamKind): TParamValue; static;
    /// <summary>pkFloat 값의 글자. 금액·십진수는 적힌 자리 그대로, 실수는 다시 읽으면 같은 값이 되는 글(소수점은 <c>.</c>)이다.</summary>
    function NumberText: string;
  end;

  /// <summary>방언이 지원하지 않는 기능 요청(예: 비-Oracle 방언에 OUT 파라미터).</summary>
  ENotSupported = class(EDatabaseError);

  /// <summary>
  ///   범용 쿼리 결과
  /// </summary>
  IQueryResult = interface
    ['{C3D4E5F6-A7B8-9012-CDEF-123456789012}']
    /// <summary>쿼리 결과에 정의된 컬럼 수를 반환한다.</summary>
    function GetColumnCount: Integer;
    /// <summary>0부터 시작하는 인덱스로 결과 컬럼의 이름을 반환한다.</summary>
    function GetColumnName(AIndex: Integer): string;
    /// <summary>0부터 시작하는 인덱스로 결과 컬럼의 공통 타입을 반환한다.</summary>
    function GetColumnKind(AIndex: Integer): TColumnKind;
    /// <summary>쿼리 결과에 담긴 데이터 행 수를 반환한다.</summary>
    function GetRowCount: Integer;
    /// <summary>0부터 시작하는 컬럼·행 인덱스로 결과 셀의 문자열 값을 반환한다.</summary>
    function GetCell(ACol, ARow: Integer): string;
    /// <summary>실행 결과가 행을 반환하는 결과 집합인지 나타낸다.</summary>
    function GetIsSelect: Boolean;
    /// <summary>SQL 실행으로 영향을 받은 행 수를 반환한다.</summary>
    function GetChanges: Int64;
    /// <summary>쿼리 실행에 걸린 시간을 밀리초 단위로 반환한다.</summary>
    function GetElapsedMs: Double;
    /// <summary>SQL 실행 중 기록된 오류 메시지를 반환한다.</summary>
    function GetErrorMessage: string;
    /// <summary>DB 엔진의 숫자 오류 코드를 반환한다. 미설정이면 0.</summary>
    function GetErrorCode: Integer;
    /// <summary>5문자 SQLSTATE 오류 코드를 반환한다. 미설정이면 빈 문자열.</summary>
    function GetSqlState: string;
    /// <summary>SQL 본문의 오류 줄 번호를 반환한다. 첫 줄은 1, 위치 미상은 0.</summary>
    function GetErrorLine: Integer;
    /// <summary>오류가 발생한 줄 안의 위치를 반환한다. 첫 칸은 1, 위치 미상은 0.</summary>
    function GetErrorColumn: Integer;
    /// <summary>SQL 실행이 성공했는지 반환한다.</summary>
    function GetSuccess: Boolean;

    /// <summary>쿼리 결과에 정의된 컬럼 수.</summary>
    property ColumnCount: Integer read GetColumnCount;
    /// <summary>쿼리 결과에 담긴 데이터 행 수.</summary>
    property RowCount: Integer read GetRowCount;
    /// <summary>SQL 실행 결과가 결과 집합인지 나타내는 값.</summary>
    property IsSelect: Boolean read GetIsSelect;
    /// <summary>SQL 실행으로 영향을 받은 행 수.</summary>
    property Changes: Int64 read GetChanges;
    /// <summary>쿼리 실행에 걸린 시간(밀리초).</summary>
    property ElapsedMs: Double read GetElapsedMs;
    /// <summary>SQL 실행 중 기록된 오류 메시지.</summary>
    property ErrorMessage: string read GetErrorMessage;
    /// <summary>
    ///   벤더별 숫자 에러 코드 — SQLite extended_errcode, MySQL errno,
    ///   PG XSQLSTATE 가 있어 미사용, MSSQL/ODBC SQL_DIAG_NATIVE, Oracle ORA-NNNNN.
    ///   0 이면 미설정.
    /// </summary>
    property ErrorCode: Integer read GetErrorCode;
    /// <summary>
    ///   SQLSTATE 5문자 코드 — PG/MSSQL/ODBC 표준. 다른 dialect 는 빈 문자열.
    /// </summary>
    property SqlState: string read GetSqlState;
    /// <summary>
    ///   SQL 본문 내 오류 라인 (1-based). 미상이면 0.
    /// </summary>
    property ErrorLine: Integer read GetErrorLine;
    /// <summary>
    ///   SQL 본문 내 오류 컬럼 (1-based). 미상이면 0.
    /// </summary>
    property ErrorColumn: Integer read GetErrorColumn;
    /// <summary>SQL 실행 성공 여부.</summary>
    property Success: Boolean read GetSuccess;
  end;

  /// <summary>
  ///   IQueryResult 공통 구현 베이스. 5개 DB 엔진이 상속합니다.
  /// </summary>
  TBaseQueryResult = class(TInterfacedObject, IQueryResult)
  protected
    FChanges: Int64;
    FColumns: TArray<string>;
    FColumnKinds: TArray<TColumnKind>;
    FElapsedMs: Double;
    FErrorMessage: string;
    FErrorCode: Integer;
    FSqlState: string;
    FErrorLine: Integer;
    FErrorColumn: Integer;
    FIsSelect: Boolean;
    FRows: TList<TArray<string>>;
    FSuccess: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>지정한 0 기반 행의 컬럼에서 문자열을 가져온다. 행이나 컬럼이 범위 밖이면 빈 문자열.</summary>
    function GetCell(ACol, ARow: Integer): string;
    /// <summary>결과에 저장된 영향 행 수를 반환한다.</summary>
    function GetChanges: Int64;
    /// <summary>저장된 결과 컬럼 이름 배열의 길이를 반환한다.</summary>
    function GetColumnCount: Integer;
    /// <summary>컬럼 타입 배열에서 0 기반 인덱스의 값을 가져온다. 범위 밖이면 ckText.</summary>
    function GetColumnKind(AIndex: Integer): TColumnKind;
    /// <summary>컬럼 이름 배열에서 0 기반 인덱스의 값을 가져온다. 범위 밖이면 빈 문자열.</summary>
    function GetColumnName(AIndex: Integer): string;
    /// <summary>결과에 저장된 실행 소요 시간(밀리초)을 반환한다.</summary>
    function GetElapsedMs: Double;
    /// <summary>결과에 저장된 SQL 실행 오류 메시지를 반환한다.</summary>
    function GetErrorMessage: string;
    /// <summary>결과에 저장된 DB 엔진의 숫자 오류 코드를 반환한다. 미설정이면 0.</summary>
    function GetErrorCode: Integer;
    /// <summary>결과에 저장된 5문자 SQLSTATE 코드를 반환한다. 미설정이면 빈 문자열.</summary>
    function GetSqlState: string;
    /// <summary>결과에 저장된 SQL 오류 줄 번호를 반환한다. 첫 줄은 1, 위치 미상은 0.</summary>
    function GetErrorLine: Integer;
    /// <summary>결과에 저장된 SQL 오류 줄 안의 위치를 반환한다. 첫 칸은 1, 위치 미상은 0.</summary>
    function GetErrorColumn: Integer;
    /// <summary>실행 결과가 결과 집합으로 기록되었는지 반환한다.</summary>
    function GetIsSelect: Boolean;
    /// <summary>결과의 행 목록에 저장된 행 수를 반환한다.</summary>
    function GetRowCount: Integer;
    /// <summary>결과에 기록된 SQL 실행 성공 여부를 반환한다.</summary>
    function GetSuccess: Boolean;

    /// <summary>SQL 실행으로 영향을 받은 행 수를 읽거나 설정한다.</summary>
    property Changes: Int64 read FChanges write FChanges;
    /// <summary>컬럼 순서대로 나열한 결과 컬럼 타입 배열.</summary>
    property ColumnKinds: TArray<TColumnKind> read FColumnKinds write FColumnKinds;
    /// <summary>결과 컬럼 이름을 순서대로 담은 배열이며, 배열 길이가 결과 컬럼 수이다.</summary>
    property Columns: TArray<string> read FColumns write FColumns;
    /// <summary>쿼리 실행 소요 시간을 밀리초 단위로 읽거나 설정한다.</summary>
    property ElapsedMs: Double read FElapsedMs write FElapsedMs;
    /// <summary>SQL 실행 중 발생한 오류의 메시지를 읽거나 설정한다.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>DB 엔진의 숫자 오류 코드. 미설정이면 0.</summary>
    property ErrorCode: Integer read FErrorCode write FErrorCode;
    /// <summary>5문자 SQLSTATE 오류 코드. 미설정이면 빈 문자열.</summary>
    property SqlState: string read FSqlState write FSqlState;
    /// <summary>SQL 본문에서 오류가 발생한 줄 번호. 첫 줄은 1, 위치 미상은 0.</summary>
    property ErrorLine: Integer read FErrorLine write FErrorLine;
    /// <summary>오류가 발생한 줄 안의 위치. 첫 칸은 1, 위치 미상은 0.</summary>
    property ErrorColumn: Integer read FErrorColumn write FErrorColumn;
    /// <summary>SQL 실행이 결과 집합을 반환했는지 기록하는 값.</summary>
    property IsSelect: Boolean read FIsSelect write FIsSelect;
    /// <summary>결과 객체가 소유하는 행 목록. 각 행은 컬럼 순서의 문자열 배열이다.</summary>
    property Rows: TList<TArray<string>> read FRows;
    /// <summary>SQL 실행의 성공 여부를 기록하는 값.</summary>
    property Success: Boolean read FSuccess write FSuccess;
  end;

  { ---- DDL 옵션 ---- }

  /// <summary>
  ///   DDL 옵션 종류
  /// </summary>
  TDDLOptionKind = (dokCheckBox, dokCombo);

  /// <summary>
  ///   DDL 옵션 정의. 테이블/뷰 디자이너의 옵션 패널을 동적 생성합니다.
  /// </summary>
  TDDLOption = record
    Key: string;              // 내부 식별자 (예: 'without_rowid', 'engine')
    Caption: string;          // 표시 텍스트
    Kind: TDDLOptionKind;
    Items: TArray<string>;    // dokCombo용 선택지
    DefaultValue: string;     // 기본값 (체크박스: '0'/'1', 콤보: 값)
  end;

  /// <summary>
  ///   테이블 컬럼 정의 (DDL 생성용)
  /// </summary>
  TColumnDef = record
    Name: string;
    ColType: string;
    IsPK: Boolean;
    NotNull: Boolean;
    IsUnique: Boolean;
    DefaultValue: string;
    ForeignKey: string;     // 'table.column' 형식
    CheckExpr: string;
    // ALTER 에서만 쓴다 — 이름을 바꾼 컬럼의 원래 이름. 비면 Name 으로 원래 컬럼을 찾는다.
    // 주의: 비워 두면 이름 변경이 「삭제 + 추가」로 처리되어 그 컬럼의 데이터가 사라진다.
    OldName: string;
  end;

  { ---- SQL 방언 ---- }

  /// <summary>
  ///   SQL 방언 인터페이스. DB별 SQL 구문 차이를 추상화합니다.
  /// </summary>
  ISQLDialect = interface
    ['{D4E5F6A7-B8C9-0123-DEFA-234567890123}']
    /// <summary>
    ///   식별자(테이블명, 컬럼명)를 인용합니다.
    /// </summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>
    ///   문자열 값 리터럴을 SQL 안전 형식으로 인용합니다. 작은따옴표는 중복 이스케이프하며,
    ///   방언이 백슬래시를 이스케이프 문자로 취급하면(MySQL 기본 모드 등) 백슬래시도 함께
    ///   이스케이프합니다. 리터럴을 직접 SQL 문에 삽입할 때(파라미터 바인딩을 쓰지 않는 경로)
    ///   반드시 이 함수를 거쳐야 인젝션/구문 깨짐을 막을 수 있습니다.
    /// </summary>
    function QuoteLiteral(const AValue: string): string;
    /// <summary>
    ///   SELECT에 LIMIT/TOP을 적용한 SQL을 반환합니다.
    /// </summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>
    ///   SELECT에 페이징(LIMIT+OFFSET / OFFSET FETCH)을 적용합니다.
    /// </summary>
    /// <param name="ALimit">
    ///   행 수 (-1이면 제한 없음, OFFSET만 적용)
    /// </param>
    /// <param name="AOffset">
    ///   건너뛸 행 수
    /// </param>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>
    ///   파라미터 플레이스홀더를 반환합니다. (?, :name, $1, @name)
    /// </summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>
    ///   방언 이름 (sqlite, mysql, postgresql, mssql 등)
    /// </summary>
    function GetDialectName: string;
    /// <summary>
    ///   AUTOINCREMENT 구문
    /// </summary>
    function AutoIncrementSQL: string;
    /// <summary>
    ///   현재 날짜/시간 함수
    /// </summary>
    function CurrentTimestampSQL: string;
    /// <summary>
    ///   EXPLAIN 구문 접두어
    /// </summary>
    function ExplainPrefix: string;
    /// <summary>
    ///   직전 INSERT 로 생성된 자동 증가 키(AUTO_INCREMENT/IDENTITY 등)를 조회하는 SQL.
    ///   같은 연결/세션에서 INSERT 직후 이 SQL 을 실행해 생성키를 회수한다.
    /// </summary>
    /// <returns>생성키 조회 SQL. 빈 문자열이면 이 방언은 세션 범용 조회를 지원하지 않으며(예: Oracle —
    ///   RETURNING 절 방식이 필요), 호출자는 회수를 스킵해야 한다.</returns>
    function LastInsertIdSQL: string;
    /// <summary>INSERT 문에 붙일 생성키 회수용 RETURNING 절을 조립한다.
    ///   Oracle 은 ' RETURNING "key" INTO :ret_key'(OUT 파라미터), PostgreSQL 은 ' RETURNING "key"'(결과 행),
    ///   미지원 방언은 빈 문자열.</summary>
    /// <param name="ATable">대상 테이블(미사용 방언 있음)</param>
    /// <param name="AKeyCol">회수할 생성키 컬럼명</param>
    /// <returns>RETURNING 절(선행 공백 포함) 또는 빈 문자열</returns>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;

    { ---- DDL 디자이너 지원 ---- }

    /// <summary>
    ///   컬럼 타입 목록 (드롭다운용)
    /// </summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>
    ///   테이블 생성 옵션 목록
    /// </summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>
    ///   뷰 생성 옵션 목록
    /// </summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>
    ///   트리거 생성 옵션 목록 (타이밍/이벤트/FOR EACH 등 포함)
    /// </summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>
    ///   시퀀스 생성 옵션 목록
    /// </summary>
    function GetSequenceOptions: TArray<TDDLOption>;

    /// <summary>SQL 구문을 구분하는 방언 식별자 (sqlite, postgresql 등).</summary>
    property DialectName: string read GetDialectName;
  end;

  { ---- 데이터베이스 연결 ---- }

  /// <summary>
  ///   bulk COPY(대량 insert) 지원 추상 인터페이스. 지원 provider(예: PostgreSQL COPY)가 구현하며,
  ///   호출자는 Supports(AConn, IBulkCopy) 로 감지해 세션(Begin → AddRow* → End)을 수행한다.
  ///   미지원이면 Supports 실패 → 호출자가 multi-VALUES 폴백. provider 구체 API 노출 없이 대량삽입 제공.
  /// </summary>
  IBulkCopy = interface
    ['{C7D8E9F0-1A2B-3C4D-5E6F-708192A3B4C5}']
    /// <summary>bulk 세션 시작. AColumnList=대상 컬럼 목록([] 브래킷 허용). False=시작 실패(폴백 가능).</summary>
    function  BulkBegin(const ATableName, AColumnList: string): Boolean;
    /// <summary>한 행 추가(값 '' = NULL). 실패 시 예외.</summary>
    procedure BulkAddRow(const AValues: TArray<string>);
    /// <summary>세션 종료·플러시. 실패 시 예외.</summary>
    procedure BulkEnd;
    /// <summary>진행 중 COPY 세션을 중단·정리한다. 미시작 상태(또는 이미 종료/중단됨)면 no-op —
    ///   호출자가 예외 경로에서 무조건 호출해도 안전하다.</summary>
    procedure BulkAbort;
    /// <summary>BulkBegin 성공 후 True. True 면 폴백 금지(중복 삽입 위험).</summary>
    function  BulkStarted: Boolean;
  end;

  /// <summary>
  ///   데이터베이스 객체가 먼저 사라질 때 연결 객체에 알리는 계약 — 프로바이더가 데이터베이스를 해제하기 직전에 부른다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Provider.Connection.QueryStr(...)</c> 처럼 연결을 식 안에서 꺼내 쓰면 컴파일러의 숨은 임시 변수가 그 연결을
  ///   함수 끝까지 붙든다. 그 사이 프로바이더를 놓으면 데이터베이스가 먼저 해제되고, 나중에 해제되는 연결이 이미 없는
  ///   데이터베이스(잠금·네이티브 핸들)를 건드렸다(접근 위반). 떼어 낸 뒤의 연결은 데이터베이스를 건드리지 않는다.
  /// </remarks>
  IDbDetachable = interface
    ['{6B1E2C4D-8A3F-4E57-9C21-D4F0A7B35E19}']
    /// <summary>커서·대량 복사를 정리하고 데이터베이스와의 연결 고리를 끊는다. 데이터베이스가 아직 살아 있을 때 부른다.</summary>
    procedure DetachDatabase;
  end;

  /// <summary>어느 DBMS 인지 접속해야 아는 연결(ODBC)의 옵션 인터페이스.</summary>
  IDbmsName = interface
    ['{0F6B1A52-7C1E-4E0B-9B57-2D5C8E4A9F13}']
    /// <summary>드라이버가 알려 준 DBMS 의 이름: Oracle, PostgreSQL, Microsoft SQL Server, TEXT 등. 모르면 빈 글자.</summary>
    function DbmsName: string;
  end;

  /// <summary>INSERT 가 넣은 행을 결과로 돌려줄 수 있는 연결의 옵션 인터페이스(<c>INSERT … RETURNING 열, …</c>).</summary>
  /// <remarks>Oracle 은 결과 행이 아니라 OUT 파라미터로 받으므로 여기에 들지 않는다.</remarks>
  IDbInsertReturning = interface
    ['{7E3C2B94-51D8-4A0F-8C66-0B9E4F21D7A3}']
    /// <summary>이 서버가 <c>RETURNING</c> 을 아는지. MariaDB 는 10.5 부터이고 MySQL 은 모른다.</summary>
    function ReturnsInserted: Boolean;
  end;

  /// <summary>바꾼 행 수로 판단할 문장(0 이면 「그 행이 이미 없다」)을 실행하는 연결의 옵션 인터페이스.</summary>
  IDbChangeCount = interface
    ['{B5C1E1F2-3C0B-4B57-9A43-6D0B7C2E51A8}']
    /// <summary>문장을 실행하고 바꾼 행 수를 틀림없이 센다. 호출자가 Free.</summary>
    /// <remarks>
    ///   SQL Server 는 <c>SET NOCOUNT ON</c> 이면 행 수를 알리지 않고, 트리거가 있으면 트리거의 행 수를 먼저 알린다. 그래서
    ///   <c>@@ROWCOUNT</c> 를 같은 요청에 물어 <c>Changes</c> 에 담는다. 그래도 알 수 없으면(<c>SET NOCOUNT ON</c> 을 둔
    ///   프로시저) <c>ChangesUnknown</c> 이 True 다. 문장이 고른 행은 버린다. 다른 엔진은 여느 실행과 같다.
    /// </remarks>
    /// <param name="ASQL">INSERT·UPDATE·DELETE·MERGE 하나, 또는 그것을 하는 프로시저 호출.</param>
    /// <param name="AParams">매개변수. 없어도 된다.</param>
    function QueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
  end;

  /// <summary>결과 행이 필요 없는 문장(TQuery.ExecSQL)을 실행하는 연결의 옵션 인터페이스.</summary>
  IDbRowlessRun = interface
    ['{6E0C7A53-54B5-4E0B-8C1E-2F1B9D7A6C40}']
    /// <summary>문장을 끝까지 실행하고 바꾼 행 수만 돌려준다. 호출자가 Free.</summary>
    /// <remarks>
    ///   SQL Server 는 문장이 고른 행을 담지 않고 읽어 버리며, 명령의 제한 시간이 그 행을 읽는 동안까지 모두 센다. 다른
    ///   엔진은 여느 실행과 같다(<c>QueryResult</c>).
    /// </remarks>
    /// <param name="ASQL">실행할 문장. 여럿이어도 된다.</param>
    /// <param name="AParams">매개변수. 없어도 된다.</param>
    function RunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
  end;

  /// <summary>
  ///   범용 데이터베이스 연결 인터페이스.
  /// </summary>
  IDatabaseConnection = interface
    ['{E5F6A7B8-C9D0-1234-EFAB-345678901234}']
    /// <summary>이 연결에서 데이터베이스 접속이 열려 있는지 반환한다.</summary>
    function GetConnected: Boolean;
    /// <summary>연결에 사용된 데이터베이스 파일 경로나 접속 URI를 반환한다.</summary>
    function GetFilePath: string;

    /// <summary>
    ///   SQL 실행 (SELECT 없는 DML/DDL)
    /// </summary>
    procedure Execute(const ASQL: string);
    /// <summary>
    ///   SELECT 실행 + 결과 반환
    /// </summary>
    function Query(const ASQL: string): IQueryResult;
    /// <summary>
    ///   단일 정수 값 조회 (COUNT, MAX 등)
    /// </summary>
    function QueryInt(const ASQL: string): Int64;
    /// <summary>
    ///   단일 문자열 값 조회. 행이 없거나 NULL 이면 빈 문자열.
    /// </summary>
    /// <remarks>실패해도 되는 물음은 <c>TConnectionCommon.TryQueryStr</c>.</remarks>
    /// <exception cref="EDatabaseError">문장이 실패하면.</exception>
    function QueryStr(const ASQL: string): string;

    /// <summary>
    ///   SELECT 실행 + 리치 결과 (BLOB/DeclType 포함). 호출자가 Free.
    /// </summary>
    function QueryResult(const ASQL: string): TQueryResult; overload;
    /// <summary>
    ///   파라미터 바인딩 쿼리 실행. 호출자가 Free.
    /// </summary>
    function QueryResult(const ASQL: string;
      const AParams: TArray<TParamValue>): TQueryResult; overload;
    /// <summary>SQL 을 파라미터와 함께 실행하고, Direction=pdOut/pdInOut 파라미터를
    ///   실행 후 값으로 채워 반환한다. OUT 파라미터가 없으면 IN 전용 실행과 동일하다.</summary>
    /// <param name="ASQL">실행할 SQL(RETURNING 절 포함 가능)</param>
    /// <param name="AParams">IN/OUT 파라미터. pdOut/pdInOut 원소는 실행 후 값으로 갱신된다.</param>
    /// <returns>영향받은 행 수</returns>
    /// <exception cref="ENotSupported">비-Oracle 방언에 OUT 파라미터를 넘긴 경우</exception>
    function ExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
    /// <summary>
    ///   행 수 제한 쿼리 실행. HasMore=True이면 FetchMore로 추가 로드.
    /// </summary>
    function QueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
    /// <summary>
    ///   이전 QueryResultPaged의 다음 페이지를 가져옵니다.
    /// </summary>
    function FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>
    ///   열린 커서를 닫습니다.
    /// </summary>
    procedure CloseCursor;
    /// <summary>
    ///   세미콜론 구분 SQL 순차 실행. 호출자가 각 결과 Free.
    /// </summary>
    function QueryMultiResult(const ASQL: string): TArray<TQueryResult>;

    /// <summary>
    ///   실행 중인 쿼리를 중단합니다.
    /// </summary>
    procedure Interrupt;

    /// <summary>현재 연결에서 변경을 묶어 처리할 트랜잭션을 시작한다.</summary>
    procedure BeginTransaction;
    /// <summary>현재 트랜잭션의 변경을 확정하고 트랜잭션을 끝낸다.</summary>
    procedure Commit;
    /// <summary>현재 트랜잭션의 미확정 변경을 취소하고 트랜잭션을 끝낸다.</summary>
    procedure Rollback;

    /// <summary>
    ///   실행 후 서버가 누적한 정보 메시지를 가져와 버퍼를 비움.
    ///   PG NOTICE / MySQL SHOW WARNINGS / Oracle DBMS_OUTPUT / MSSQL PRINT,RAISERROR(severity≤10).
    ///   형식: '&lt;severity&gt;TAB&lt;sqlstate&gt;TAB&lt;message&gt;' 라인을 '\n' 으로 join.
    ///   미지원 dialect (SQLite) 는 빈 문자열.
    /// </summary>
    function DrainServerMessages: string;

    /// <summary>
    ///   트랜잭션 내 savepoint 생성.
    ///   SQLite/MySQL/PG/Oracle 은 표준 SAVEPOINT, MSSQL 은 SAVE TRANSACTION 으로 발행
    ///   (구현이 dialect 별로 처리). 트랜잭션 외부 호출 시 일부 dialect 는 자동 시작 또는 에러.
    /// </summary>
    procedure BeginSavepoint(const AName: string);
    /// <summary>
    ///   savepoint release (해당 savepoint 까지의 변경사항 확정).
    ///   MSSQL/Oracle 은 RELEASE 구문이 없어 no-op (commit 시 암묵 해제).
    /// </summary>
    procedure ReleaseSavepoint(const AName: string);
    /// <summary>
    ///   savepoint 로 rollback (해당 savepoint 이후 변경사항 취소,
    ///   savepoint 자체는 유지).
    /// </summary>
    procedure RollbackToSavepoint(const AName: string);

    /// <summary>열린 커서를 정리하고 데이터베이스 접속을 닫는다.</summary>
    procedure Close;

    /// <summary>
    ///   BLOB 컬럼의 부분/전체 바이트를 읽는다. 대용량 BLOB 의 Lazy 로드용.
    ///   SQLite: sqlite3_blob_open + read 로 진짜 부분 읽기 (메모리 효율).
    ///   PG/MSSQL/MySQL: SUBSTRING + WHERE pseudo-rowid 로 DB 측에서 잘라서 반환.
    ///   Oracle: 행의 LOB 로케이터로 그 조각만 읽기.
    ///   미지원 dialect 또는 ARowKey 빈 문자열은 빈 TBytes 반환.
    ///   반환값 해석 (호출 측 가이드 — C1)
    ///     - Length(Result) &gt; 0: 정상 청크
    ///     - Length(Result) = 0: 그 값이 이제 NULL 이거나 끝을 지났거나, 미지원 dialect.
    ///       끝이 아닌데 비었거나 모자란 조각은 예외입니다.
    ///     - 예외: ARowKey 가 이 서버의 꼴이 아니거나, 그 행이 이제 없거나(이동·삭제), BLOB 열이 아니거나, 조회가 실패함.
    ///       SQLite 는 타입이 값에 붙으므로 글이면 저장된 바이트를 주고, 수면 예외입니다.
    ///       나누어 읽는 도중에 행이 없어져도 예외입니다 — 그때까지 읽은 것은 온전하지 않습니다.
    ///       **0 byte 정상 BLOB 은 이 경로에 진입 안 함** — Query 결과 BlobList 진입
    ///       자체가 `LBlobSize &gt; 0` 가드로 필터되기 때문. 따라서 호출 측은
    ///       빈 결과를 "표시 불가" 로 안전 처리 가능.
    /// </summary>
    /// <param name="ATable">
    ///   테이블 이름 (스키마 prefix 없음)
    /// </param>
    /// <param name="AColumn">
    ///   BLOB 컬럼 이름
    /// </param>
    /// <param name="ARowKey">
    ///   SQLite rowid (정수 문자열) / Oracle ROWID / PG ctid / MSSQL %%physloc%%(0x 와 16진 글자 16개)
    ///   / MySQL 기본 키(정수·글 열 하나일 때만). 결과의 <c>TSqlBlobData.RowKey</c> 를 그대로 넘깁니다.
    /// </param>
    /// <param name="AOffset">
    ///   읽기 시작 오프셋 (0-based)
    /// </param>
    /// <param name="ASize">
    ///   읽을 바이트 수 (-1 = 전체)
    /// </param>
    function ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>
    ///   BLOB 컬럼의 전체 크기를 빠르게 조회. NULL 이거나 미지원이면 -1.
    ///   ARowKey 가 이 서버의 꼴이 아니거나, 그 행이 이제 없거나, 조회가 실패하면 예외.
    /// </summary>
    function GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>데이터베이스 접속이 열려 있는지 나타내는 값.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>접속 대상의 데이터베이스 파일 경로나 URI.</summary>
    property FilePath: string read GetFilePath;
  end;

  { ---- 데이터베이스 provider ---- }

  /// <summary>
  ///   데이터베이스 provider 인터페이스. 스키마 탐색 + SQL 생성 + 연결 관리.
  /// </summary>
  IDatabaseProvider = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>접속을 화면에서 구분하는 데 사용할 색을 반환한다.</summary>
    function  GetColor: TDBColor;
    /// <summary>provider가 사용하는 데이터베이스의 접속이 열려 있는지 반환한다.</summary>
    function  GetConnected: Boolean;
    /// <summary>쿼리와 트랜잭션 실행에 사용하는 연결 인터페이스를 반환한다.</summary>
    function  GetConnection: IDatabaseConnection;
    /// <summary>SQL 생성과 식별자 인용에 사용하는 방언 인터페이스를 반환한다.</summary>
    function  GetDialect: ISQLDialect;
    function  GetDisplayName: string;
    /// <summary>provider의 접속을 나타내는 파일 경로나 URI를 반환한다.</summary>
    function  GetFilePath: string;
    /// <summary>화면에서 DB 엔진에 해당하는 아이콘을 고를 때 쓰는 이름을 반환한다.</summary>
    function  GetIconName: string;
    /// <summary>화면에서 접속을 구분하는 데 사용할 색을 저장한다.</summary>
    procedure SetColor(AValue: TDBColor);

    { 스키마 탐색 }
    /// <summary>
    ///   모든 테이블/뷰 반환 (TableType 으로 'table' / 'view' 구분).
    ///   분리 필요하면 SCDbProviderHelper.FilterTables/FilterViews 사용.
    /// </summary>
    /// <remarks>이것과 아래 목록들은 연결되어 있지 않으면 비어 있고, 읽다가 실패하면 <c>EDatabaseError</c> 를 낸다.</remarks>
    function GetTables: TArray<TNavTableInfo>;
    /// <summary>지정한 테이블의 컬럼 이름, 타입, 키와 기본값 등 스키마 정보를 반환한다.</summary>
    /// <remarks>스키마를 적지 않은 이름은 접속한 사용자의 기본 스키마(SQL Server 는 그다음 dbo)의 테이블이다. SQL Server 와 ODBC 에서
    /// 기본 스키마에는 없고 다른 여러 스키마에 있는 이름은 <c>EDatabaseError</c> 이다(<c>TDBProviderHelper.TableReference</c> 를 쓰면 가려진다). 테이블을 받는 다른 목록도 같다.</remarks>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;
    /// <summary>지정한 테이블의 인덱스 이름, 구성 컬럼과 고유 여부를 반환한다.</summary>
    /// <remarks>컬럼은 키 컬럼만이다(INCLUDE 로 딸린 컬럼은 뺀다). SQL Server, PostgreSQL 과 MySQL 에서는 기본 키의 색인이 빠진다.</remarks>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
    /// <summary>지정한 테이블에 연결된 트리거의 이름 목록을 반환한다.</summary>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
    /// <summary>엔진이 제공하는 설정값이나 서버 정보를 이름·값 목록으로 반환한다.</summary>
    function GetProperties: TArray<TNavPropertyInfo>;
    /// <summary>
    ///   시퀀스 목록을 반환합니다. 미지원 DB는 빈 배열.
    /// </summary>
    function GetSequences: TArray<TNavSequenceInfo>;
    /// <summary>
    ///   함수 목록을 반환합니다. 미지원 DB는 빈 배열.
    /// </summary>
    function GetFunctions: TArray<TNavRoutineInfo>;
    /// <summary>
    ///   프로시저 목록을 반환합니다. 미지원 DB는 빈 배열.
    /// </summary>
    function GetProcedures: TArray<TNavRoutineInfo>;

    { SQL 생성 }
    /// <summary>지정한 테이블의 전체 행 수를 COUNT(*)로 조회한다.</summary>
    function GetRowCount(const ATable: string): Int64;
    /// <summary>지정한 테이블이나 뷰의 정의 SQL을 반환한다. 조회 미지원이거나 한 문장으로 적을 수 없으면 빈 문자열.</summary>
    function GetDDL(const ATable: string): string;
    /// <summary>테이블의 컬럼을 나열한 SELECT 문을 생성한다. ALimit이 양수이면 방언에 맞춰 행 수를 제한한다.</summary>
    function GenerateSelect(const ATable: string; ALimit: Integer = 0): string;
    /// <summary>컬럼 코멘트를 별칭으로 붙인 SELECT 문을 생성한다. 코멘트가 비어 있으면 컬럼 이름을 별칭으로 쓴다.</summary>
    function GenerateSelectAlias(const ATable: string): string;
    /// <summary>테이블의 컬럼마다 명명 파라미터를 사용하는 INSERT 문을 생성한다.</summary>
    function GenerateInsert(const ATable: string): string;
    /// <summary>행 하나를 가리키는 컬럼. 기본 키이고, 없으면 컬럼이 모두 NOT NULL 인 고유 색인이다(컬럼이 가장 적은 것).</summary>
    /// <remarks>DEFERRABLE 인 기본 키와 고유 제약은 쓰지 않는다. 커밋 전에는 두 행이 같은 값일 수 있다.</remarks>
    /// <returns>둘 다 없으면(뷰, 없는 테이블, 키 없는 테이블) 빈 배열.</returns>
    function GetRowKeyNames(const ATable: string): TArray<string>;
    /// <summary><see cref="GetRowKeyNames"/> 를 WHERE 조건으로 쓰고 나머지 컬럼을 갱신하는 UPDATE 문을 생성한다.</summary>
    /// <remarks>부를 때마다 서버에 열과 키를 다시 묻는다(수 ms). 문장을 한 번 만들어 여러 행에 매개변수로 쓴다.</remarks>
    /// <exception cref="EDatabaseError">행을 가리키는 컬럼이 없을 때. 다른 컬럼으로 WHERE 절을 대신 만들지 않는다.</exception>
    function GenerateUpdate(const ATable: string): string;
    /// <summary><see cref="GetRowKeyNames"/> 를 WHERE 조건으로 쓰는 DELETE 문을 생성한다.</summary>
    /// <remarks><see cref="GenerateUpdate"/> 처럼 부를 때마다 서버에 묻는다.</remarks>
    /// <exception cref="EDatabaseError">행을 가리키는 컬럼이 없을 때. 다른 컬럼으로 WHERE 절을 대신 만들지 않는다.</exception>
    function GenerateDelete(const ATable: string): string;
    /// <summary>키 충돌 시 기존 행을 갱신하는 SQL을 방언에 맞게 생성한다. 미지원 시 빈 문자열.</summary>
    /// <remarks>주의: 기본 키가 없으면 일부 방언에서 INSERT 문만 생성한다.</remarks>
    function GenerateUpsert(const ATable: string): string;

    { 스키마 상세 }
    /// <summary>지정한 테이블의 컬럼 정의, 제약과 테이블 옵션을 구조 정보로 반환한다.</summary>
    function GetTableDetail(const ATable: string): TNavTableDetail;
    /// <summary>지정한 테이블에서 다른 키를 참조하는 컬럼 쌍과 갱신·삭제 동작을 반환한다.</summary>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;

    { 코멘트 }
    /// <summary>지정한 테이블이나 컬럼의 코멘트를 반환한다. 코멘트가 없거나 미지원이면 빈 문자열.</summary>
    function GetComment(const AType, AName, ASubName: string): string;
    /// <summary>지정한 테이블이나 컬럼의 코멘트를 저장한다.</summary>
    /// <param name="AType">대상 종류 (table 또는 column).</param>
    /// <param name="AName">테이블 이름.</param>
    /// <param name="ASubName">컬럼 이름. 테이블 코멘트에는 빈 문자열.</param>
    /// <remarks>주의: 일반 ODBC provider에서는 코멘트 저장 요청이 적용되지 않는다.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string);
    /// <summary>현재 접속에서 코멘트를 조회할 수 있는지 반환한다. SQLite는 저장 테이블의 존재 여부를 검사한다.</summary>
    function HasCommentTable: Boolean;

    { 유틸리티 }
    /// <summary>열의 고유값을 최대 ALimit 개 돌려줍니다(NULL 제외).</summary>
    /// <param name="ATable">테이블 이름.</param>
    /// <param name="AColumn">열 이름.</param>
    /// <param name="ALimit">돌려줄 최대 개수.</param>
    /// <param name="ASampleRows">
    ///   0(기본)이면 테이블 전체에서 정확히 구한다. 양수면 <b>앞쪽 그만큼의 행만</b> 보고 구한다.
    /// </param>
    /// <returns>고유값 목록.</returns>
    /// <remarks>
    ///   주의: 값 종류가 ALimit 보다 적은 열은 DISTINCT 가 개수를 채우지 못해 <b>테이블 끝까지 훑는다</b> —
    ///   큰 테이블에서는 열 하나에 몇 초가 든다(100만 행 테이블 열 다섯에 13초).
    ///   힌트·미리 보기처럼 근삿값으로 충분한 자리는 ASampleRows 를 준다. 그때 결과는
    ///   <b>표본 기준이라 값 전부라는 보장이 없다.</b>
    /// </remarks>
    function GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>;
    /// <summary>provider가 사용하는 데이터베이스 접속을 닫는다.</summary>
    procedure Close;

    /// <summary>
    ///   네비게이터 툴팁에 표시할 HTML 텍스트를 반환합니다.
    /// </summary>
    function GetHintText: string;

    /// <summary>
    ///   엔진별 확장 커맨드. 지원하지 않는 커맨드는 빈 문자열 반환.
    /// </summary>
    /// <param name="ACommand">
    ///   커맨드 이름 (optimize, analyze, check_integrity, rekey, backup 등)
    /// </param>
    /// <param name="AParams">
    ///   JSON 파라미터 (없으면 빈 문자열)
    /// </param>
    /// <returns>
    ///   결과 메시지 (성공 시 'ok', 에러 시 에러 메시지, 미지원 시 빈 문자열)
    /// </returns>
    function SendCommand(const ACommand: string; const AParams: string = ''): string;

    { 읽기전용 }
    /// <summary>provider에 저장된 읽기 전용 플래그를 반환한다.</summary>
    function GetReadOnly: Boolean;
    /// <summary>provider의 읽기 전용 플래그를 설정한다.</summary>
    /// <remarks>주의: 이 설정만으로 열린 연결에서 쓰기 SQL이 차단되지는 않는다.</remarks>
    procedure SetReadOnly(AValue: Boolean);

    { 프로퍼티 }
    /// <summary>화면에서 접속을 구분하는 표시 색.</summary>
    property Color: TDBColor read GetColor write SetColor;
    /// <summary>provider가 사용하는 데이터베이스의 접속이 열려 있는지 나타내는 값.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>SQL 실행과 트랜잭션 제어에 쓰는 연결 인터페이스.</summary>
    property Connection: IDatabaseConnection read GetConnection;
    /// <summary>이 provider의 SQL 구문 생성과 식별자 인용 규칙을 제공하는 인터페이스.</summary>
    property Dialect: ISQLDialect read GetDialect;
    /// <summary>화면에 표시할 DB 엔진 이름.</summary>
    property DisplayName: string read GetDisplayName;
    /// <summary>provider가 사용하는 데이터베이스의 파일 경로나 접속 URI.</summary>
    property FilePath: string read GetFilePath;
    /// <summary>화면에서 DB 엔진 아이콘을 찾는 데 쓰는 이름.</summary>
    property IconName: string read GetIconName;
    /// <summary>provider에 저장하는 읽기 전용 플래그.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
  end;

  /// <summary>
  ///   DB provider 팩토리 인터페이스
  /// </summary>
  IDatabaseProviderFactory = interface
    ['{B2C3D4E5-F6A7-8901-BCDE-F12345678901}']
    /// <summary>파일 경로나 접속 URI로 데이터베이스를 열고 연결된 provider를 생성한다.</summary>
    /// <param name="AFilePath">데이터베이스 파일 경로나 접속 URI.</param>
    /// <param name="APassword">엔진 구현이 사용하는 선택적 비밀번호.</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

type
  /// <summary>
  ///   데이터베이스 방언 상수 + URI 매핑. 하드코딩 대신 TDialects.MySQL 형태로 사용.
  /// </summary>
  TDialects = class
  public
    const SQLite     = 'sqlite';
    const MySQL      = 'mysql';
    const PostgreSQL = 'postgresql';
    const MSSQL      = 'mssql';
    const Oracle     = 'oracle';
    const ODBC       = 'odbc';

    /// <summary>
    ///   URI 스킴에서 dialect를 추출합니다.
    /// </summary>
    /// <param name="AURI">
    ///   연결 URI 또는 파일 경로
    /// </param>
    /// <returns>
    ///   dialect 문자열 (sqlite/mysql/postgresql/mssql/oracle)
    /// </returns>
    class function FromURI(const AURI: string): string; static;

    /// <summary>
    ///   URI에서 스킴 접두어를 제거한 경로를 반환합니다 (SQLite용).
    /// </summary>
    /// <param name="AURI">
    ///   sqlite:///path 또는 파일 경로
    /// </param>
    /// <returns>
    ///   실제 경로
    /// </returns>
    class function ExtractPath(const AURI: string): string; static;

    /// <summary>
    ///   dialect에 해당하는 URI 스킴을 반환합니다.
    /// </summary>
    class function ToScheme(const ADialect: string): string; static;
  end;

const
  /// <summary>「색 없음」. <c>Vcl.Graphics.clNone</c> 과 같은 값이되 화면 유닛을 들지 않는다.</summary>
  /// <remarks>
  ///   주의: <b>이 상수가 있는 이유는 하나다.</b> 드라이버 구현들이 <c>FColor := clNone;</c> 한 줄
  ///   때문에 <c>Vcl.Graphics</c> 를 uses 했고, 그 탓에 여섯 드라이버 패키지가 전부 <c>vcl</c> 을
  ///   requires 했다. <see cref="TDBColor"/> 를 <c>Integer</c> 로 바꿔 인터페이스에서 화면
  ///   타입을 걷어낸 작업(그 선언의 주석)이 <b>구현 쪽에서 절반만 성립하고 있었다.</b>
  /// </remarks>
  DB_COLOR_NONE = TDBColor($1FFFFFFF);

  CDBColors: array[0..7] of TDBColor = (
    $CC7832, $2E8B57, $4169E1, $8B008B,
    $008080, $CD5C5C, $9370DB, $20B2AA
  );

/// <summary>
///   SQL 키워드를 포매터 설정(keywordCase)에 맞게 변환합니다.
/// </summary>
function FmtKeyword(const AKeyword: string): string;

/// <summary>
///   SELECT alias SQL 생성 헬퍼 — 5 provider 공용. 컬럼 alias 와
///   식별자 모두 ADialect.QuoteIdentifier 로 인용하여 escape 처리.
/// </summary>
/// <param name="ADialect">
///   방언 (인용 규칙)
/// </param>
/// <param name="ATable">
///   테이블 이름 (인용 안 된 원본)
/// </param>
/// <param name="AColumnNames">
///   컬럼 이름 배열 (인용 안 된 원본)
/// </param>
/// <param name="AAliasResolver">
///   컬럼 이름 → alias 변환 (빈 문자열이면 컬럼 이름 사용)
/// </param>
function BuildSelectAliasSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; AAliasResolver: TFunc<string, string>): string;

/// <summary>
///   SELECT SQL 생성 헬퍼 — 컬럼/테이블 인용 + Dialect.BuildSelectLimit
///   으로 dialect 별 LIMIT/TOP/FETCH 자동 적용.
/// </summary>
function BuildSelectSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; ALimit: Integer = 0): string;

/// <summary>
///   INSERT SQL 생성 헬퍼 — 컬럼 이름은 식별자 인용, 값은 :name 명명 파라미터.
/// </summary>
function BuildInsertSQL(ADialect: ISQLDialect; const ATable: string;
  const AColumnNames: TArray<string>): string;

/// <summary>
///   UPDATE SQL 생성 헬퍼 — 행을 가리키는 컬럼은 SET 에서 제외하고 WHERE 조건으로 사용.
///   그 컬럼이 없으면 EDatabaseError.
/// </summary>
function BuildUpdateSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames, APKColumnNames: TArray<string>): string;

/// <summary>
///   DELETE SQL 생성 헬퍼 — 행을 가리키는 컬럼을 WHERE 조건으로 사용. 그 컬럼이 없으면 EDatabaseError.
/// </summary>
function BuildDeleteSQL(ADialect: ISQLDialect; const ATable: string; const AKeyColumnNames: TArray<string>): string;

type
  /// <summary>
  ///   IDatabaseProvider 의 GetTables 결과를 'table'/'view' 로 분리하는 헬퍼.
  ///   인터페이스에 메서드를 추가하지 않고 호출자 측에서 필터링. TableType 비교는
  ///   case-insensitive.
  /// </summary>
  TDBProviderHelper = class
  public
    /// <summary><c>GetTables</c> 가 준 테이블을 <c>GetColumns</c>, <c>GetIndexes</c> 같은 목록에 넘길 때 쓰는 이름.</summary>
    /// <returns>스키마가 있으면 <c>[스키마].[테이블]</c> 이다. 여러 스키마에 같은 이름이 있어도 그 테이블만 가리킨다.</returns>
    class function TableReference(const ATable: TNavTableInfo): string; static;
    /// <summary>종류가 table이거나 비어 있는 항목을 입력 순서대로 반환한다. 대소문자는 무시한다.</summary>
    class function FilterTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>종류가 view인 항목을 입력 순서대로 반환한다. 대소문자는 무시한다.</summary>
    class function FilterViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>종류가 mview, materialized_view, matview인 항목을 입력 순서대로 반환한다. 대소문자는 무시한다.</summary>
    class function FilterMaterializedViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>종류가 partitioned인 항목을 입력 순서대로 반환한다. 대소문자는 무시한다.</summary>
    class function FilterPartitionedTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
  end;

/// <summary>
///   세미콜론으로 SQL 문을 분할합니다. 문자열 리터럴 내부의 세미콜론은 무시.
/// </summary>
function SplitSQLStatements(const ASQL: string): TArray<string>;

/// <summary>
///   SQL 문이 데이터 변경(DML/DDL) 문인지 검사합니다.
/// </summary>
function IsDMLStatement(const ASQL: string): Boolean;

/// <summary>
///   접속 URI 쿼리에 <c>meta=1</c> 이 있는가 — 메타데이터 전용 연결을 따로 열지 정한다.
/// </summary>
/// <remarks>
///   주의: 기본은 연결 하나다. 연결 풀은 항목마다 데이터베이스 객체를 하나씩 들고 있어, 메타 연결을 늘 열면
///   풀 최대치의 몇 배가 서버 연결 한도를 먼저 다 쓴다(부하 시험). 긴 쿼리를 도는 동안 메타데이터를 따로
///   조회해야 하는 도구만 켠다.
/// </remarks>
function DbUriWantsMeta(const AURI: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Lang,
  System.Settings,
  System.Utils;
{$ENDREGION}

{ TParamValue }

class function TParamValue.FromText(const AName, AValue: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Value := AValue;
  Result.Kind := pkText;
end;

class function TParamValue.FromInt(const AName: string; AValue: Int64): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.IntValue := AValue;
  Result.Value := IntToStr(AValue);
  Result.Kind := pkInteger;
end;

class function TParamValue.FromFloat(const AName: string; AValue: Double): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := AValue;
  Result.Value := Result.NumberText;
  Result.Kind := pkFloat;
end;

class function TParamValue.FromCurrency(const AName: string; const AValue: Currency): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := CurrToFloat(AValue);
  Result.Value := CurrToStr(AValue, TFormatSettings.Invariant);
  Result.Kind := pkFloat;
  Result.IsDecimal := True;
end;

class function TParamValue.FromDecimal(const AName, AText: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := StrToFloat(AText, TFormatSettings.Invariant);
  Result.Value := AText;
  Result.Kind := pkFloat;
  Result.IsDecimal := True;
end;

function TParamValue.NumberText: string;
begin
  Result := if IsDecimal then Value else FloatToStoredStr(FloatValue, TFormatSettings.Invariant);
end;

class function TParamValue.FromBool(const AName: string; AValue: Boolean): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  if AValue then
    Result.IntValue := 1
  else
    Result.IntValue := 0;
  Result.Value := Result.IntValue.ToString;
  Result.Kind := pkBoolean;
end;

class function TParamValue.FromDateTime(const AName: string; AValue: TDateTime): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.DateValue := AValue;
  // 주의: FormatDateTime 의 ':' 는 로캘 시각 구분자로 바뀐다('.' 로캘에서 '12.30.00' — SQLite 날짜 함수가 NULL).
  //   구분자는 따옴표로 박는다. 밀리초는 0 이 아닐 때만 붙인다 — 늘 붙이면 초 단위로 저장된 글자와 같지 않게 된다.
  Result.Value := FormatDateTime('yyyy"-"mm"-"dd" "hh":"nn":"ss', AValue);
  var LMs := MilliSecondOf(AValue);
  if LMs <> 0 then
    Result.Value := Result.Value + '.' + Format('%.3d', [LMs]);
  Result.Kind := pkDateTime;
end;

class function TParamValue.FromBlob(const AName: string; const AData: TBytes): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.BlobData := AData;
  Result.Kind := pkBlob;
end;

class function TParamValue.FromNull(const AName: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Kind := pkNull;
end;

class function TParamValue.FromOut(const AName: string; AKind: TParamKind): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Kind := AKind;
  Result.Direction := pdOut;
end;

{ CallMetaAPI }

function DbUriWantsMeta(const AURI: string): Boolean;
begin
  var LQ := Pos('?', AURI);
  if LQ = 0 then
  begin
    Exit(False);
  end;

  for var LPart in Copy(AURI, LQ + 1, MaxInt).Split(['&']) do
  begin
    if SameText(LPart, 'meta=1') then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function MetaError(const AMessage: string; const ATable: string): EDatabaseError;
begin
  var Reason := if AMessage = '' then SRes(@SMetaNoAnswer) else AMessage;
  Result := EDatabaseError.Create(if ATable = '' then SRes(@SMetaUnread, [Reason]) else SRes(@SMetaTableUnread, [ATable, Reason]));
end;

function MetaList(const AJSON: string): TJsonArray;
begin
  var Answer: TJsonBaseObject := if AJSON = '' then nil else TJsonBaseObject.Parse(AJSON);
  if Answer is TJsonArray then
    Exit(TJsonArray(Answer));
  Answer.Free;
  raise MetaError('');
end;

function MetaObject(const AJSON: string): TJsonObject;
begin
  var Answer: TJsonBaseObject := if AJSON = '' then nil else TJsonBaseObject.Parse(AJSON);
  if Answer is TJsonObject then
    Exit(TJsonObject(Answer));
  Answer.Free;
  raise MetaError('');
end;

type
  { the call of one driver function: into the buffer, telling the length the answer has }
  TMetaCall = reference to function(ABuffer: PWideChar; ASize: Integer): Integer;

function AnswerOf(const ACall: TMetaCall; ASize: Integer; const ATable: string): string;
const
  { what a driver gives in place of a list it could not read, or not to its end }
  Failure = '{"error":';
begin
  if ASize <= 0 then
    ASize := META_BUF_SIZE;
  var Buffer: TArray<WideChar>;
  repeat
    SetLength(Buffer, ASize);
    { it is asked again, and the list may have grown since }
    var Needed := ACall(@Buffer[0], ASize);
    var Fits := Needed < ASize;
    ASize := Needed + 1;
  until Fits;

  { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
  Buffer[High(Buffer)] := #0;
  Result := PChar(@Buffer[0]);

  if Result.StartsWith(Failure) then
  begin
    var Answer := MetaObject(Result);
    try
      raise MetaError(Answer.S['error'], ATable);
    finally
      Answer.Free;
    end;
  end;
end;

function CallMetaAPI(AHandle: Pointer; AFunc: TMetaFunc; ABufSize: Integer): string;
begin
  Result := AnswerOf(
    function(ABuffer: PWideChar; ASize: Integer): Integer
    begin
      Result := AFunc(AHandle, ABuffer, ASize);
    end, ABufSize, '');
end;

function CallMetaAPI(AHandle: Pointer; AFunc: TMetaTableFunc; const ATable: string; ABufSize: Integer): string;
begin
  Result := AnswerOf(
    function(ABuffer: PWideChar; ASize: Integer): Integer
    begin
      Result := AFunc(AHandle, PWideChar(ATable), ABuffer, ASize);
    end, ABufSize, ATable);
end;

{ TBaseQueryResult }

constructor TBaseQueryResult.Create;
begin
  inherited;
  FRows := TList<TArray<string>>.Create;
end;

destructor TBaseQueryResult.Destroy;
begin
  FRows.Free;
  inherited;
end;

function TBaseQueryResult.GetCell(ACol, ARow: Integer): string;
begin
  if (ARow >= 0) and (ARow < FRows.Count) and  (ACol >= 0) and (ACol < Length(FRows[ARow])) then
    Result := FRows[ARow][ACol]
  else
    Result := '';
end;

function TBaseQueryResult.GetChanges: Int64;
begin
  Result := FChanges;
end;

function TBaseQueryResult.GetColumnCount: Integer;
begin
  Result := Length(FColumns);
end;

function TBaseQueryResult.GetColumnKind(AIndex: Integer): TColumnKind;
begin
  if (AIndex >= 0) and (AIndex < Length(FColumnKinds)) then
    Result := FColumnKinds[AIndex]
  else
    Result := ckText;
end;

function TBaseQueryResult.GetColumnName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < Length(FColumns)) then
    Result := FColumns[AIndex]
  else
    Result := '';
end;

function TBaseQueryResult.GetElapsedMs: Double;
begin
  Result := FElapsedMs;
end;

function TBaseQueryResult.GetErrorMessage: string;
begin
  Result := FErrorMessage;
end;

function TBaseQueryResult.GetErrorCode: Integer;
begin
  Result := FErrorCode;
end;

function TBaseQueryResult.GetSqlState: string;
begin
  Result := FSqlState;
end;

function TBaseQueryResult.GetErrorLine: Integer;
begin
  Result := FErrorLine;
end;

function TBaseQueryResult.GetErrorColumn: Integer;
begin
  Result := FErrorColumn;
end;

function TBaseQueryResult.GetIsSelect: Boolean;
begin
  Result := FIsSelect;
end;

function TBaseQueryResult.GetRowCount: Integer;
begin
  Result := FRows.Count;
end;

function TBaseQueryResult.GetSuccess: Boolean;
begin
  Result := FSuccess;
end;

{ TDialects }

class function TDialects.FromURI(const AURI: string): string;
begin
  if AURI.StartsWith('mysql://', True) then
    Result := MySQL
  else
  if AURI.StartsWith('postgresql://', True) then
    Result := PostgreSQL
  else
  if AURI.StartsWith('mssql://', True) then
    Result := MSSQL
  else
  if AURI.StartsWith('oracle://', True) then
    Result := Oracle
  else
  if AURI.StartsWith('odbc://', True) then
    Result := ODBC
  else
  if AURI.StartsWith('sqlite://', True) then
    Result := SQLite
  else
    Result := SQLite; { 파일 경로 → SQLite }
end;

class function TDialects.ExtractPath(const AURI: string): string;
begin
  if AURI.StartsWith('sqlite://', True) then
  begin
    Result := AURI.Substring(9);
    if Result.StartsWith('/') then
      Result := Result.Substring(1);
  end
  else
    Result := AURI;
end;

class function TDialects.ToScheme(const ADialect: string): string;
begin
  if ADialect = MySQL then
    Result := 'mysql://'
  else
  if ADialect = PostgreSQL then
    Result := 'postgresql://'
  else
  if ADialect = MSSQL then
    Result := 'mssql://'
  else
  if ADialect = Oracle then
    Result := 'oracle://'
  else
  if ADialect = SQLite then
    Result := 'sqlite://'
  else
    Result := '';
end;

function BuildSelectAliasSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; AAliasResolver: TFunc<string, string>): string;
begin
  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('select'));
    for var I := 0 to High(AColumnNames) do
    begin
      var LColQ := 'a.' + ADialect.QuoteIdentifier(AColumnNames[I]);
      var LAlias := '';

      if Assigned(AAliasResolver) then
        LAlias := AAliasResolver(AColumnNames[I]);

      if LAlias = '' then
        LAlias := AColumnNames[I];

      if I = 0 then
        LSB.Append('  ' + LColQ)
      else
        LSB.Append('  , ' + LColQ);

      LSB.Append(' ' + FmtKeyword('as') + ' ' + ADialect.QuoteIdentifier(LAlias));
      LSB.AppendLine;
    end;

    LSB.Append(FmtKeyword('from') + ' ' + ADialect.QuoteIdentifier(ATable) + ' a');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildSelectSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; ALimit: Integer): string;
var
  LBase: string;
  LWithLimit: string;
begin
  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('select'));
    for var I := 0 to High(AColumnNames) do
    begin
      if I = 0 then
        LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]))
      else
        LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]));
      LSB.AppendLine;
    end;
    LSB.Append(FmtKeyword('from') + #13#10'  ' + ADialect.QuoteIdentifier(ATable));
    LBase := LSB.ToString;
  finally
    LSB.Free;
  end;

  if ALimit > 0 then
  begin
    LWithLimit := ADialect.BuildSelectLimit(LBase, ALimit);
    { 접미형 dialect(LIMIT/FETCH FIRST): 공백 대신 줄바꿈 — 원본 서식 유지 }
    if LWithLimit.StartsWith(LBase + ' ') then
      Result := LBase + #13#10 + LWithLimit.Substring(LBase.Length + 1)
    else
      Result := LWithLimit;
  end
  else
    Result := LBase;

  Result := Result + ';';
end;

function BuildInsertSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.AppendLine(FmtKeyword('insert into') + ' ' + ADialect.QuoteIdentifier(ATable) + ' (');
      for var I := 0 to High(AColumnNames) do
      begin
        if I = 0 then
          LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]))
        else
          LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]));

        LSB.AppendLine;
      end;

      LSB.AppendLine(')');
      LSB.AppendLine(FmtKeyword('values') + ' (');

      for var I := 0 to High(AColumnNames) do
      begin
        if I = 0 then
          LSB.Append('  :' + AColumnNames[I])
        else
          LSB.Append('  , :' + AColumnNames[I]);

        LSB.AppendLine;
      end;
      LSB.Append(');');
    end
  );
end;

function BuildUpdateSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames, APKColumnNames: TArray<string>): string;

  function IsPK(const AName: string): Boolean;
  begin
    for var LPK in APKColumnNames do
      if LPK = AName then
        Exit(True);

    Result := False;
  end;

begin
  if Length(APKColumnNames) = 0 then
    raise EDatabaseError.Create(SRes(@SNoRowCondition, [ATable, 'UPDATE']));

  var LSB := TStringBuilder.Create;
  var LFirst := True;
  try
    LSB.AppendLine(FmtKeyword('update') + ' ' + ADialect.QuoteIdentifier(ATable));
    LSB.AppendLine(FmtKeyword('set'));
    for var I := 0 to High(AColumnNames) do
    begin
      if IsPK(AColumnNames[I]) then
        Continue;

      if LFirst then
        LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]) + ' = :' + AColumnNames[I])
      else
        LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]) + ' = :' + AColumnNames[I]);

      LSB.AppendLine;
      LFirst := False;
    end;

    LSB.AppendLine(FmtKeyword('where'));
    for var I := 0 to High(APKColumnNames) do
    begin
      if I = 0 then
        LSB.Append('  ' + ADialect.QuoteIdentifier(APKColumnNames[I]) + ' = :' + APKColumnNames[I])
      else
        LSB.Append('  ' + FmtKeyword('and') + ' ' + ADialect.QuoteIdentifier(APKColumnNames[I]) + ' = :' + APKColumnNames[I]);
      LSB.AppendLine;
    end;

    LSB.Append(';');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildDeleteSQL(ADialect: ISQLDialect; const ATable: string; const AKeyColumnNames: TArray<string>): string;
begin
  if Length(AKeyColumnNames) = 0 then
    raise EDatabaseError.Create(SRes(@SNoRowCondition, [ATable, 'DELETE']));

  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('delete from') + ' ' + ADialect.QuoteIdentifier(ATable));

    for var I := 0 to High(AKeyColumnNames) do
    begin
      if I = 0 then
        LSB.Append(FmtKeyword('where') + ' ' + ADialect.QuoteIdentifier(AKeyColumnNames[I]) + ' = :' + AKeyColumnNames[I])
      else
        LSB.Append('  ' + FmtKeyword('and') + ' ' + ADialect.QuoteIdentifier(AKeyColumnNames[I]) + ' = :' + AKeyColumnNames[I]);

      LSB.AppendLine;
    end;

    LSB.Append(';');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function FmtKeyword(const AKeyword: string): string;
begin
  var LCase := TAppConfig.Default.ReadString('formatter.keywordCase', 'upper');
  if LCase = 'lower' then
    Result := AKeyword.ToLower
  else
  if LCase = 'preserve' then
    Result := AKeyword
  else
    Result := AKeyword.ToUpper;
end;

function SplitSQLStatements(const ASQL: string): TArray<string>;

  // 현재 위치 I 에서 PG 달러 인용 태그($$ 또는 $tag$)를 인식해 태그 문자열을 반환.
  // 인용 시작이 아니면 빈 문자열 반환. (식별자 안전 문자만 태그로 허용)
  function MatchDollarTag(const ASrc: string; APos, ALen: Integer): string;
  var
    LJ: Integer;
    LCh: Char;
  begin
    Result := '';
    if ASrc[APos] <> '$' then
    begin
      Exit;
    end;

    LJ := APos + 1;
    while LJ <= ALen do
    begin
      LCh := ASrc[LJ];
      if LCh = '$' then
      begin
        // $...$ 닫힘 → 전체 태그 반환
        Result := Copy(ASrc, APos, LJ - APos + 1);
        Exit;
      end;

      // 태그 본문은 영문/숫자/언더스코어만 허용 (그 외 문자가 나오면 달러 인용 아님)
      if not (CharInSet(LCh, ['A'..'Z', 'a'..'z', '0'..'9', '_'])) then
      begin
        Exit;
      end;

      Inc(LJ);
    end;
  end;

var
  LStart, I, LLen: Integer;
  LInSingle, LInDouble: Boolean;
  LInLineComment, LInBlockComment: Boolean;
  LDollarTag: string;
  LC: Char;
  LStmt: string;
begin
  var LList := TList<string>.Create;
  try
    LLen := Length(ASQL);
    LStart := 1;
    LInSingle := False;
    LInDouble := False;
    LInLineComment := False;
    LInBlockComment := False;
    LDollarTag := '';

    I := 1;
    while I <= LLen do
    begin
      LC := ASQL[I];

      if LInLineComment then
      begin
        // -- 라인 주석: 줄 끝(개행)에서 종료. 개행은 그대로 통과시켜 다음 루프에서 처리.
        if (LC = #10) or (LC = #13) then
        begin
          LInLineComment := False;
        end;
      end
      else
      if LInBlockComment then
      begin
        // /* */ 블록 주석: */ 에서 종료 (중첩은 표준 SQL 비지원으로 단순 처리)
        if (LC = '*') and (I < LLen) and (ASQL[I + 1] = '/') then
        begin
          Inc(I);
          LInBlockComment := False;
        end;
      end
      else
      if LDollarTag <> '' then
      begin
        // PG 달러 인용 본문: 동일 태그가 다시 나오면 종료. 내부 ';' 는 무시.
        if (LC = '$') and (I + Length(LDollarTag) - 1 <= LLen) and (Copy(ASQL, I, Length(LDollarTag)) = LDollarTag) then
        begin
          Inc(I, Length(LDollarTag) - 1);
          LDollarTag := '';
        end;
      end
      else
      if LInSingle then
      begin
        if (LC = '''') then
        begin
          if (I < LLen) and (ASQL[I + 1] = '''') then
            Inc(I) { escaped '' }
          else
            LInSingle := False;
        end;
      end
      else
      if LInDouble then
      begin
        if LC = '"' then
          LInDouble := False;
      end
      else
      begin
        if LC = '''' then
          LInSingle := True
        else
        if LC = '"' then
          LInDouble := True
        else
        if (LC = '-') and (I < LLen) and (ASQL[I + 1] = '-') then
        begin
          Inc(I);
          LInLineComment := True;
        end
        else
        if (LC = '/') and (I < LLen) and (ASQL[I + 1] = '*') then
        begin
          Inc(I);
          LInBlockComment := True;
        end
        else
        if LC = '$' then
        begin
          // PG 달러 인용 시작 여부 검사 (예: CREATE FUNCTION ... AS $$ ... $$)
          LDollarTag := MatchDollarTag(ASQL, I, LLen);
          if LDollarTag <> '' then
          begin
            Inc(I, Length(LDollarTag) - 1);
          end;
        end
        else
        if LC = ';' then
        begin
          LStmt := Trim(Copy(ASQL, LStart, I - LStart));
          if LStmt <> '' then
            LList.Add(LStmt);

          LStart := I + 1;
        end;
      end;

      Inc(I);
    end;

    { 마지막 문 (세미콜론 없이 끝난 경우) }
    LStmt := Trim(Copy(ASQL, LStart, LLen - LStart + 1));
    if LStmt <> '' then
      LList.Add(LStmt);

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 선행 공백/주석(라인 '--'·블록 '/* */')을 건너뛰어 첫 실제 SQL 문자부터 시작하는
// 부분 문자열을 반환한다. SCConnection.Common.IsDDLStatement 의 스킵 로직과 동일 —
// `-- comment\nDELETE ...` 처럼 주석 뒤에 숨은 DML 을 IsDMLStatement 가 놓치지
// 않도록(=read-only 가드 우회 방지) 동일하게 적용한다.
function SkipSQLLeadingNoise(const ASQL: string): string;
var
  I, LLen: Integer;
  LCh: Char;
begin
  LLen := Length(ASQL);
  I := 1;
  while I <= LLen do
  begin
    LCh := ASQL[I];
    if CharInSet(LCh, [#9, #10, #13, ' ']) then
    begin
      Inc(I);
      Continue;
    end;

    { 라인 주석 }
    if (LCh = '-') and (I + 1 <= LLen) and (ASQL[I + 1] = '-') then
    begin
      while (I <= LLen) and (ASQL[I] <> #10) and (ASQL[I] <> #13) do
        Inc(I);

      Continue;
    end;

    { 블록 주석 }
    if (LCh = '/') and (I + 1 <= LLen) and (ASQL[I + 1] = '*') then
    begin
      Inc(I, 2);
      while I <= LLen do
      begin
        if (ASQL[I] = '*') and (I + 1 <= LLen) and (ASQL[I + 1] = '/') then
        begin
          Inc(I, 2);
          Break;
        end;
        Inc(I);
      end;
      Continue;
    end;

    Break;
  end;

  Result := Copy(ASQL, I, LLen - I + 1);
end;

function IsDMLStatement(const ASQL: string): Boolean;

  // CTE(WITH ...) 정의가 끝나는 위치(최상위 괄호 depth 가 0 으로 돌아온 뒤,
  // 콤마로 이어지는 다중 CTE 도 모두 소비한 지점)의 0-based 인덱스를 찾는다.
  // 본문 시작 토큰을 정확히 가리키며, 판정 불가 시 -1 을 반환해 호출 측이
  // 보수적으로(차단) 처리하도록 한다. 문자열 리터럴('..') 은 건너뛴다.
  function FindCTEBodyStart(const AUpper: string): Integer;
  var
    LDepth: Integer;
    LInSingle: Boolean;
    LIdx, LLen: Integer;
    LCh: Char;
  begin
    Result := -1;
    LLen := Length(AUpper);
    LDepth := 0;
    LInSingle := False;
    LIdx := 1;
    while LIdx <= LLen do
    begin
      LCh := AUpper[LIdx];

      if LInSingle then
      begin
        if LCh = '''' then
        begin
          if (LIdx < LLen) and (AUpper[LIdx + 1] = '''') then
            Inc(LIdx) { escaped '' }
          else
            LInSingle := False;
        end;
      end
      else
      begin
        if LCh = '''' then
          LInSingle := True
        else
        if LCh = '(' then
          Inc(LDepth)
        else
        if LCh = ')' then
        begin
          if LDepth > 0 then
            Dec(LDepth);

          // 최상위 CTE 항목의 닫는 괄호 직후: 콤마면 다음 CTE, 아니면 본문 시작.
          if LDepth = 0 then
          begin
            var LScan := LIdx + 1;
            while (LScan <= LLen) and CharInSet(AUpper[LScan], [' ', #9, #10, #13]) do
              Inc(LScan);

            if LScan > LLen then
            begin
              Exit; // 본문 없음 → 판정 불가
            end;

            if AUpper[LScan] = ',' then
            begin
              LIdx := LScan; // 다음 CTE 항목으로 진행
            end
            else
            begin
              Result := LScan - 1; // 0-based 본문 시작 인덱스
              Exit;
            end;
          end;
        end;
      end;

      Inc(LIdx);
    end;
  end;

begin
  var LTrimmed := SkipSQLLeadingNoise(ASQL).ToUpper;

  { CTE: WITH ... SELECT → 허용, WITH ... DELETE/UPDATE/INSERT → 차단 }
  if LTrimmed.StartsWith('WITH ') then
  begin
    { 괄호 depth 추적으로 CTE 정의 종료 후 본문 키워드를 재검사.
      판정 불가 시 안전하게 DML(차단)로 간주 }
    var LBodyPos := FindCTEBodyStart(LTrimmed);
    if LBodyPos >= 0 then
    begin
      var LAfter := LTrimmed.Substring(LBodyPos).TrimLeft;
      Result := IsDMLStatement(LAfter);
    end
    else
      Result := True;
    Exit;
  end;

  Result :=
    LTrimmed.StartsWith('INSERT ') or
    LTrimmed.StartsWith('UPDATE ') or
    LTrimmed.StartsWith('DELETE ') or
    LTrimmed.StartsWith('REPLACE ') or
    LTrimmed.StartsWith('UPSERT ') or
    LTrimmed.StartsWith('MERGE ') or
    LTrimmed.StartsWith('DROP ') or
    LTrimmed.StartsWith('ALTER ') or
    LTrimmed.StartsWith('CREATE ') or
    LTrimmed.StartsWith('TRUNCATE ') or
    LTrimmed.StartsWith('RENAME ') or
    LTrimmed.StartsWith('GRANT ') or
    LTrimmed.StartsWith('REVOKE ');
end;

class function TDBProviderHelper.TableReference(const ATable: TNavTableInfo): string;
begin
  Result := ATable.Name;
  if ATable.SchemaName <> '' then
    Result := '[' + ATable.SchemaName.Replace(']', ']]') + '].[' + ATable.Name.Replace(']', ']]') + ']';
end;

class function TDBProviderHelper.FilterTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'table') or (LItem.TableType = '') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'view') then
        LList.Add(LItem);

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterMaterializedViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'mview') or
         SameText(LItem.TableType, 'materialized_view') or
         SameText(LItem.TableType, 'matview') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterPartitionedTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'partitioned') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

var
  ProviderTexts: array[0..3] of TResStringItem;

initialization
  ProviderTexts[0].Res := @SMetaUnread; ProviderTexts[0].Name := 'SMetaUnread';
  ProviderTexts[1].Res := @SMetaTableUnread; ProviderTexts[1].Name := 'SMetaTableUnread';
  ProviderTexts[2].Res := @SMetaNoAnswer; ProviderTexts[2].Name := 'SMetaNoAnswer';
  ProviderTexts[3].Res := @SNoRowCondition; ProviderTexts[3].Name := 'SNoRowCondition';
  RegisterLangStrings('Data.Sql.Provider', ProviderTexts);

finalization
  UnregisterLangStrings(ProviderTexts);

end.
