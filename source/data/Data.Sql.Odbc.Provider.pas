/// <summary>
///   일반 ODBC IDatabaseProvider — DSN/connection-string 으로 임의 ODBC 데이터소스 연결.
///     `odbc://DSN=name` 또는 `odbc://Driver={...};Server=...;...` URI 사용.
///     엔진별 특수 SQL(MSSQL/Oracle 등)은 각자 자체 Provider 가 별도로 등록되어 있음 —
///     본 Provider 는 표준 ODBC 카탈로그 함수(SQLTables/SQLColumns/SQLPrimaryKeys 등)
///     를 통한 dialect-중립 메타데이터 탐색만 제공.
/// </summary>
unit Data.Sql.Odbc.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.Odbc.Connection,
  Data.Sql.Odbc.Database,
  Data.Sql.Odbc.Types;
{$ENDREGION}

type
  /// <summary>
  ///   일반 ODBC provider — DSN 또는 connection string 으로 임의 데이터소스.
  /// </summary>
  TOdbcProvider = class(TBaseProvider)
  protected
    function  DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function  GetColumnNames(const ATable: string): TArray<string>; override;
    function  GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    procedure InvalidateSchemaCache; override;
    function  OdbcDatabase: TOdbcDatabase; inline;
  public
    constructor Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean = True);

    function  GetDisplayName: string; override;
    /// <summary>연결 URI의 사용자 및 비밀번호 항목을 마스킹해 표시용으로 반환한다.</summary>
    /// <remarks>주의: 마스킹은 세미콜론에서 끝나므로 값에 세미콜론이 들어 있으면 뒷부분이 노출될 수 있다.</remarks>
    function  GetFilePath: string; override;
    /// <summary>ODBC 연결에 사용할 아이콘 이름으로 <c>odbc</c>를 반환한다.</summary>
    function  GetIconName: string; override;
    /// <summary>연결 URI의 사용자 및 비밀번호 항목을 마스킹하고 HTML 특수문자를 이스케이프해 표시용 힌트를 만든다.</summary>
    function  GetHintText: string; override;
    /// <summary>ODBC 카탈로그에서 테이블과 뷰의 이름 및 종류를 조회한다.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>지정한 테이블의 컬럼 이름, 데이터 형식, 기본 키 및 기본값 정보를 ODBC 카탈로그에서 조회한다.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>지정한 테이블의 인덱스 이름, 고유 여부, 구성 컬럼을 ODBC 카탈로그에서 조회한다.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>SQL Server의 <c>sys.triggers</c>에서 지정한 테이블의 트리거 이름을 조회한다. 테이블명이 비어 있으면 전체를 조회한다.</summary>
    /// <remarks>주의: <c>sys.triggers</c> 조회에 실패하면 빈 목록을 반환한다.</remarks>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>드라이버별 연결 속성을 조회하지 않고 <c>nil</c>을 반환한다.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>표준 ODBC 카탈로그에 시퀀스 조회 함수가 없어 <c>nil</c>을 반환한다.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>데이터베이스에 등록된 사용자 함수 목록을 조회하지 않고 <c>nil</c>을 반환한다.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>저장 프로시저 목록을 조회하지 않고 <c>nil</c>을 반환한다.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>표준 ODBC 카탈로그로 테이블 정의문을 재구성할 수 없어 빈 문자열을 반환한다.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>엔진별 방언을 알 수 없어 삽입 또는 갱신 SQL을 생성하지 않고 빈 문자열을 반환한다.</summary>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>SQL Server 시스템 카탈로그에서 지정한 테이블의 컬럼과 제약 조건 상세 정보를 조회한다.</summary>
    /// <remarks>주의: 컬럼 조회에 실패하면 테이블 이름과 컬럼 목록이 비어 있는 레코드를 반환한다.</remarks>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>지정한 테이블의 외래 키 컬럼, 참조 테이블과 컬럼, 갱신 및 삭제 규칙을 ODBC 카탈로그에서 조회한다.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>데이터베이스 객체의 설명을 조회하지 않고 빈 문자열을 반환한다.</summary>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>객체 설명 저장을 지원하지 않아 요청을 받아도 아무 변경 없이 반환한다.</summary>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>객체 설명을 저장할 코멘트 테이블을 사용하지 않으므로 항상 <c>False</c>를 반환한다.</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>provider가 사용하는 ODBC 데이터베이스 객체를 반환한다.</summary>
    property Database: TOdbcDatabase read OdbcDatabase;
  end;

  /// <summary>ODBC 연결 URI로 데이터베이스를 열어 이를 소유하는 provider를 생성한다.</summary>
  TOdbcProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary><c>odbc://</c> URI로 데이터베이스를 열고 이를 소유하는 provider를 반환한다.</summary>
    /// <remarks>주의: <c>APassword</c>는 무시하므로 접속에 필요한 비밀번호는 URI에 포함해야 한다.</remarks>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Manager,
  Data.Sql.Dialect.Generic,   // dialect-중립 폴백 — ANSI 표준 SQL(식별자 인용/OFFSET-FETCH 등)
  Data.Sql.Odbc.Api,
  Data.Sql.Redact;
{$ENDREGION}

{$REGION 'TOdbcProvider'}

constructor TOdbcProvider.Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  { 일반 ODBC 는 dialect 종속적인 SQL 빌더가 없으므로 MSSQL dialect 를 폴백.
    엔진별 정밀한 SQL 이 필요하면 전용 Provider(MSSQL 등) 등록을 권장. }
  FDialect := TGenericDialect.Create;
  FConnection := TOdbcConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TOdbcProvider.OdbcDatabase: TOdbcDatabase;
begin
  Result := TOdbcDatabase(FDatabase);
end;

function TOdbcProvider.DatabaseConnected: Boolean;
begin
  Result := OdbcDatabase.Connected;
end;

procedure TOdbcProvider.CloseDatabase;
begin
  OdbcDatabase.Close;
end;

procedure TOdbcProvider.InvalidateSchemaCache;
begin
  OdbcDatabase.InvalidateSchemaCache;
end;

function TOdbcProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TOdbcProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TOdbcProvider.RegisterCommands;
begin
  { ODBC 일반은 엔진 고유 커맨드 없음 — 공통 커맨드(invalidate_schema_cache)만 사용. }
end;

function TOdbcProvider.GetDisplayName: string;
begin
  if GetConnected then
    Result := 'ODBC'
  else
    Result := 'ODBC (disconnected)';
end;

// connection-string 형식 URI 에서 비밀번호/사용자 토큰을 마스킹하여 표시용으로 반환한다.
// (PWD=/Password=/UID=/User=/User Id= 등의 값을 *** 로 치환 — 자격증명 평문 노출 방지)
function MaskCredentials(const AURI: string): string;
const
  SENSITIVE_KEYS: array[0..4] of string = (
    'PWD',
    'PASSWORD',
    'UID',
    'USER ID',
    'USER'
  );
begin
  Result := AURI;

  for var I := Low(SENSITIVE_KEYS) to High(SENSITIVE_KEYS) do
  begin
    // key=value 토큰을 찾아 value 부분만 *** 로 치환. 구분자는 ';' 또는 문자열 끝.
    var LSearchFrom := 1;
    repeat
      var LKeyPos := Result.ToUpper.IndexOf(SENSITIVE_KEYS[I] + '=', LSearchFrom - 1);
      if LKeyPos < 0 then
      begin
        Break;
      end;

      // '=' 바로 앞 글자가 키의 시작인지 확인(부분 일치 방지 — 예: 'PASSWORD' 안의 'WORD' 등).
      var LValStart := LKeyPos + SENSITIVE_KEYS[I].Length + 1;   // 0-based, '=' 다음
      var LIsBoundary := (LKeyPos = 0) or
        not CharInSet(Result[LKeyPos], ['A'..'Z', 'a'..'z', '0'..'9']);   // 1-based 직전 글자

      if LIsBoundary then
      begin
        var LValEnd := Result.IndexOf(';', LValStart);
        if LValEnd < 0 then
        begin
          LValEnd := Result.Length;
        end;

        Result := Result.Substring(0, LValStart) + '***' + Result.Substring(LValEnd);
        LSearchFrom := LValStart + 3 + 1;
      end
      else
      begin
        LSearchFrom := LKeyPos + 2;
      end;
    until LSearchFrom > Result.Length;
  end;
end;

function TOdbcProvider.GetFilePath: string;
begin
  Result := MaskCredentials(OdbcDatabase.ConnectionURI);
end;

function TOdbcProvider.GetIconName: string;
begin
  Result := 'odbc';
end;

function TOdbcProvider.GetHintText: string;

  function Esc(const AStr: string): string;
  begin
    // '&' 를 가장 먼저 치환해야 이후 치환 결과(&lt; 등)가 다시 인코딩되지 않는다.
    Result := AStr.Replace('&', '&amp;')
                  .Replace('<', '&lt;')
                  .Replace('>', '&gt;');
  end;

begin
  // 비밀번호 등 자격증명은 마스킹한 뒤 HTML 이스케이프하여 hint 에 표시.
  Result := '<html><b>ODBC</b><br><span style="color:#909090">' +
    Esc(MaskCredentials(OdbcDatabase.ConnectionURI)) + '</span>';
end;

function TOdbcProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := OdbcDatabase.GetTables;
end;

function TOdbcProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := OdbcDatabase.GetColumns(ATable);
end;

function TOdbcProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := OdbcDatabase.GetIndexes(ATable);
end;

function TOdbcProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := OdbcDatabase.GetTriggers(ATable);
end;

function TOdbcProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  Result := nil;   // 일반 ODBC 는 driver 별 차이 — 표시할 표준 속성 없음
end;

function TOdbcProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;   // ODBC 카탈로그에 시퀀스 함수 없음
end;

function TOdbcProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TOdbcProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TOdbcProvider.GetDDL(const ATable: string): string;
begin
  Result := '';   // 표준 ODBC 카탈로그에 DDL 재구성 함수 없음
end;

function TOdbcProvider.GenerateUpsert(const ATable: string): string;
begin
  Result := '';   // dialect 미상 — upsert 문법 불가
end;

function TOdbcProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := OdbcDatabase.GetTableInfo(ATable);
end;

function TOdbcProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := OdbcDatabase.GetForeignKeys(ATable);
end;

function TOdbcProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
end;

procedure TOdbcProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  // no-op — 표준 ODBC 코멘트 매커니즘 없음
end;

function TOdbcProvider.HasCommentTable: Boolean;
begin
  Result := False;
end;

{$ENDREGION}

{$REGION 'TOdbcProviderFactory'}

function TOdbcProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TOdbcDatabase;
  LURI: string;
begin
  if not AFilePath.StartsWith('odbc://', True) then
    raise EOdbcError.Create(LumiOdbc_MISUSE, 'Invalid ODBC URI: ' + RedactConnectionString(AFilePath));

  LDB := TOdbcDatabase.Create;
  try
    LURI := AFilePath;
    { 비밀번호 삽입은 connection string 형식에 따라 다양해 사용자 책임 —
      URI 에 password 가 포함되어 있다고 가정. APassword 파라미터는 무시. }
    LDB.Open(LURI);
  except
    LDB.Free;
    raise;
  end;
  Result := TOdbcProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.ODBC, TOdbcProviderFactory.Create);

finalization
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.ODBC);

end.
