/// <summary>
///   PostgreSQL SQL 방언 구현.
/// </summary>
unit Data.Sql.PostgreSQL.Dialect;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider;
{$ENDREGION}

resourcestring
  SParamPlaceholderIndexMustBePositive = 'ParamPlaceholder: 파라미터 인덱스는 1 이상이어야 합니다 (받은 값: %d)';

type
  /// <summary>
  ///   PostgreSQL 방언. 쌍따옴표 인용, $N 파라미터, SERIAL, EXPLAIN ANALYZE 등.
  /// </summary>
  TPgDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>자동 채번 열을 정의하는 SERIAL을 반환한다.</summary>
    function AutoIncrementSQL: string;
    /// <summary>ALimit가 양수일 때만 SELECT 문 끝에 LIMIT을 붙인다.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>양수 ALimit는 LIMIT n, 음수 ALimit는 LIMIT ALL로 붙이고, 양수 AOffset만 OFFSET으로 붙인다.</summary>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>현재 트랜잭션의 시작 시각을 구하는 NOW()를 반환한다.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>문을 실제로 실행해 실행 계획과 측정값을 수집하는 EXPLAIN ANALYZE 접두사를 반환한다.</summary>
    function ExplainPrefix: string;
    /// <summary>정수, 문자열, 날짜, JSON 등 열 정의에 쓸 PostgreSQL 자료형 목록을 반환한다.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>방언 식별자로 소문자 postgresql을 반환한다.</summary>
    function GetDialectName: string;
    /// <summary>시퀀스 생성용 IF NOT EXISTS와 CYCLE을 기본 해제된 체크박스로 제공한다.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>테이블 생성용 IF NOT EXISTS와 UNLOGGED를 기본 해제된 체크박스로 제공한다.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>트리거 실행 시점과 이벤트 선택 항목, FOR EACH ROW와 OR REPLACE 체크박스를 반환한다.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>뷰 생성용 OR REPLACE와 TEMPORARY를 기본 해제된 체크박스로 제공한다.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>현재 세션에서 nextval()로 마지막에 얻은 시퀀스 값을 조회하는 SELECT lastval()을 반환한다.</summary>
    /// <remarks>주의: 트리거 등이 다른 시퀀스에서 나중에 채번하면 그 시퀀스의 값을 읽는다.</remarks>
    function LastInsertIdSQL: string;
    /// <summary>생성 키는 별도 조회로 회수하므로 INSERT에 붙일 절로 빈 문자열을 반환한다.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>1부터 시작하는 인덱스를 $N 형식으로 반환하며, 1 미만이면 EArgumentException을 발생시킨다.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>식별자 내부의 쌍따옴표를 두 개로 늘리고 전체를 쌍따옴표로 감싼다.</summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>값 내부의 작은따옴표를 두 개로 늘리고 전체를 작은따옴표로 감싼다.</summary>
    /// <remarks>백슬래시는 그대로 두므로 standard_conforming_strings가 켜져 있어야 한다.</remarks>
    function QuoteLiteral(const AValue: string): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{ TPgDialect }

{$REGION 'TPgDialect'}
function TPgDialect.QuoteIdentifier(const AName: string): string;
begin
  Result := '"' + AName.Replace('"', '""') + '"';
end;

function TPgDialect.QuoteLiteral(const AValue: string): string;
begin
  { PostgreSQL: standard_conforming_strings 기본 on(9.1+) → 백슬래시는 특수문자 아님.
    작은따옴표만 중복 이스케이프. }
  Result := '''' + AValue.Replace('''', '''''') + '''';
end;

function TPgDialect.BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
begin
  if ALimit > 0 then
    Result := ASQL + ' LIMIT ' + IntToStr(ALimit)
  else
    Result := ASQL;
end;

function TPgDialect.BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
begin
  Result := ASQL;
  if ALimit > 0 then
    Result := Result + ' LIMIT ' + IntToStr(ALimit)
  else
  if ALimit < 0 then
    Result := Result + ' LIMIT ALL';
  if AOffset > 0 then
    Result := Result + ' OFFSET ' + IntToStr(AOffset);
end;

function TPgDialect.ParamPlaceholder(AIndex: Integer): string;
begin
  // PostgreSQL 플레이스홀더는 $1 부터 시작하는 1-based 규약.
  // (형제 방언 Data.Sql.Oracle.Dialect 의 :N 과 동일하게 AIndex 를 1-based 로 그대로 사용)
  // 0 이하의 비정상 인덱스를 조용히 $1 로 뭉개면 서로 다른 파라미터가
  // 같은 플레이스홀더로 붕괴되어 바인딩이 어긋나므로 명시적으로 예외를 던진다.
  if AIndex < 1 then
  begin
    raise EArgumentException.Create(SRes(@SParamPlaceholderIndexMustBePositive, [AIndex]));
  end;

  Result := '$' + IntToStr(AIndex);
end;

function TPgDialect.GetDialectName: string;
begin
  Result := 'postgresql';
end;

function TPgDialect.AutoIncrementSQL: string;
begin
  Result := 'SERIAL';
end;

function TPgDialect.CurrentTimestampSQL: string;
begin
  Result := 'NOW()';
end;

function TPgDialect.ExplainPrefix: string;
begin
  Result := 'EXPLAIN ANALYZE';
end;

function TPgDialect.GetColumnTypes: TArray<string>;
begin
  Result := TArray<string>.Create(
    'INTEGER', 'BIGINT', 'SMALLINT', 'SERIAL', 'BIGSERIAL',
    'NUMERIC(10,2)', 'REAL', 'DOUBLE PRECISION',
    'VARCHAR(255)', 'CHAR(1)', 'TEXT', 'BOOLEAN',
    'DATE', 'TIMESTAMP', 'TIMESTAMPTZ', 'UUID', 'JSON', 'JSONB', 'BYTEA');
end;

function TPgDialect.GetSequenceOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'if_not_exists';
  L.Caption := 'IF NOT EXISTS';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'cycle';
  L.Caption := 'CYCLE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TPgDialect.GetTableOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'if_not_exists';
  L.Caption := 'IF NOT EXISTS';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'unlogged';
  L.Caption := 'UNLOGGED';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TPgDialect.GetTriggerOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 4);

  L.Key := 'timing';
  L.Caption := 'Timing';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('BEFORE', 'AFTER', 'INSTEAD OF');
  L.DefaultValue := 'BEFORE';
  Result[0] := L;

  L.Key := 'event';
  L.Caption := 'Event';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE');
  L.DefaultValue := 'INSERT';
  Result[1] := L;

  L.Key := 'for_each_row';
  L.Caption := 'FOR EACH ROW';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '1';
  Result[2] := L;

  L.Key := 'or_replace';
  L.Caption := 'OR REPLACE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[3] := L;
end;

function TPgDialect.GetViewOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'or_replace';
  L.Caption := 'OR REPLACE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'temporary';
  L.Caption := 'TEMPORARY';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TPgDialect.LastInsertIdSQL: string;
begin
  { 현재 세션에서 가장 최근에 nextval() 로 채번된 시퀀스 값(SERIAL/IDENTITY 컬럼 포함) }
  Result := 'SELECT lastval()';
end;

function TPgDialect.BuildInsertReturning(const ATable, AKeyCol: string): string;
begin
  // INSERT 의 결과 행으로 받는다: 시퀀스가 아닌 기본값(uuid 등)도 맞고, 별도 조회가 없다.
  Result := ' RETURNING ' + QuoteIdentifier(AKeyCol);
end;

{$ENDREGION}

var
  PostgreSQLDialectTexts: array[0..0] of TResStringItem;

initialization
  PostgreSQLDialectTexts[0].Res := @SParamPlaceholderIndexMustBePositive; PostgreSQLDialectTexts[0].Name := 'SParamPlaceholderIndexMustBePositive';
  RegisterLangStrings('Data.Sql.PostgreSQL.Dialect', PostgreSQLDialectTexts);

finalization
  UnregisterLangStrings(PostgreSQLDialectTexts);

end.
