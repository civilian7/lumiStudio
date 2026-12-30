/// <summary>
///   MSSQL SQL dialect implementation.
/// </summary>
unit Data.Sql.SQLServer.Dialect;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider;
{$ENDREGION}

type
  /// <summary>
  ///   MSSQL dialect. [name] quoting, TOP N, IDENTITY etc.
  /// </summary>
  TMssqlDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>IDENTITY(1,1) column definition clause, starting at 1 and increasing by 1.</summary>
    function AutoIncrementSQL: string;
    /// <summary>Inserts TOP when the limit is positive and the first token of the SQL is SELECT. For SELECT DISTINCT,
/// inserted after DISTINCT.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>Adds OFFSET and FETCH NEXT for a positive limit, and adds ORDER BY (SELECT NULL) if there is no ORDER
/// BY string.</summary>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>GETDATE() expression that gets the server's current date and time.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>SET SHOWPLAN_XML ON and SET STATISTICS XML OFF commands for querying the execution plan. The SHOWPLAN
/// command is executed alone in a separate batch.</summary>
    function ExplainPrefix: string;
    /// <summary>List of MSSQL column data types selectable in the DDL designer.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>Dialect identifier mssql.</summary>
    function GetDialectName: string;
    /// <summary>CYCLE checkbox option controlling sequence cycling. Unchecked by default.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>Returns nil because there are no additional options for table creation.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>Options to choose the trigger timing (AFTER, INSTEAD OF) and event (INSERT, UPDATE, DELETE). The
/// defaults are AFTER and INSERT.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>Checkbox options that add OR ALTER and WITH SCHEMABINDING to a view definition. Both unchecked by
/// default.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>SELECT SCOPE_IDENTITY() statement that queries the last IDENTITY value generated in the same scope of
/// the current session.</summary>
    function LastInsertIdSQL: string;
    /// <summary>Does not generate a key-returning clause for INSERT and returns an empty string.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>Returns the positional placeholder ? regardless of the parameter index.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>Wraps an identifier in square brackets and writes inner closing brackets twice.</summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>Wraps a string in single quotes and writes inner single quotes twice.</summary>
    function QuoteLiteral(const AValue: string): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.Character;
{$ENDREGION}

{ TMssqlDialect }

{$REGION 'TMssqlDialect'}
function TMssqlDialect.QuoteIdentifier(const AName: string): string;
begin
  Result := '[' + AName.Replace(']', ']]') + ']';
end;

function TMssqlDialect.QuoteLiteral(const AValue: string): string;
begin
  { MSSQL: 작은따옴표 인용, 내부 작은따옴표는 중복 이스케이프. 백슬래시는 특수문자 아님.
    주의: N 이 없으면 데이터베이스의 코드 페이지를 거쳐, 한국어 정렬이 아닌 서버에서 한글이 ? 가 된다. ASCII 만이면
    붙이지 않는다 — varchar 열과 견줄 때 색인을 그대로 쓴다. }
  Result := '''' + AValue.Replace('''', '''''') + '''';
  for var LChar in AValue do
    if LChar > #127 then
      Exit('N' + Result);
end;

function TMssqlDialect.BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
begin
  if ALimit <= 0 then
    Exit(ASQL);

  { 위치 계산과 문자열 조작의 기준을 동일하게 맞추기 위해 선행 공백을 한 번만 제거한 사본을 사용한다.
    반환 SQL에서 선행 공백이 제거되어도 의미는 동일하다. }
  var LSQL := ASQL.TrimLeft;
  var LUpper := LSQL.ToUpper;

  { 선두 토큰이 정확히 'SELECT' 일 때만 TOP 을 삽입한다.
    IndexOf 로 임의의 SELECT 를 찾으면 WITH cte AS (SELECT ...) SELECT ... 같은
    CTE/서브쿼리 선두 SQL에서 안쪽 SELECT 에 잘못 끼워 넣을 수 있으므로 선두 가드만 적용한다. }
  if not LUpper.StartsWith('SELECT') then
    Exit(ASQL);

  { 'SELECT' 직후가 단어 경계(공백류)인지 확인 — 'SELECTED' 등 식별자 오탐 방지 }
  if (LSQL.Length > 6) and (not LSQL.Chars[6].IsWhiteSpace) then
    Exit(ASQL);

  { SELECT 뒤의 삽입 위치 (LSQL 기준 0-based) }
  var LInsertPos := 6; { 'SELECT' 길이 }

  { SELECT DISTINCT 처리: DISTINCT 뒤로 TOP 을 넣어야 한다 }
  var LRest := LSQL.Substring(LInsertPos).TrimLeft;
  if LRest.ToUpper.StartsWith('DISTINCT') then
    LInsertPos := LInsertPos + (LSQL.Length - LInsertPos - LRest.Length) + 8;

  Result := LSQL.Substring(0, LInsertPos) + ' TOP ' + IntToStr(ALimit) + LSQL.Substring(LInsertPos);
end;

function TMssqlDialect.BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
begin
  { MSSQL: OFFSET M ROWS FETCH NEXT N ROWS ONLY (ORDER BY 필수)
    ORDER BY가 없으면 ORDER BY (SELECT NULL)을 추가.
    주의: 두 분기 모두 트레일링 세미콜론/공백을 먼저 제거한 사본(LTrimmed)을 기준으로
    조립해야 한다. ORDER BY가 이미 있는 원본을 트림 없이 그대로 쓰면
    '... ORDER BY id; OFFSET ...' 처럼 세미콜론 뒤에 OFFSET 이 붙어 구문 오류가 된다. }
  if (ALimit <= 0) and (AOffset <= 0) then
  begin
    Exit(ASQL);
  end;

  var LTrimmed := ASQL.TrimRight([';', ' ', #13, #10]);
  var LUpper := LTrimmed.ToUpper;
  if Pos('ORDER BY', LUpper) = 0 then
    Result := LTrimmed + ' ORDER BY (SELECT NULL)'
  else
    Result := LTrimmed;

  Result := Result + ' OFFSET ' + IntToStr(AOffset) + ' ROWS';
  if ALimit > 0 then
    Result := Result + ' FETCH NEXT ' + IntToStr(ALimit) + ' ROWS ONLY';
end;

function TMssqlDialect.ParamPlaceholder(AIndex: Integer): string;
begin
  Result := '?';
end;

function TMssqlDialect.GetDialectName: string;
begin
  Result := 'mssql';
end;

function TMssqlDialect.AutoIncrementSQL: string;
begin
  Result := 'IDENTITY(1,1)';
end;

function TMssqlDialect.CurrentTimestampSQL: string;
begin
  Result := 'GETDATE()';
end;

function TMssqlDialect.ExplainPrefix: string;
begin
  { T-SQL 은 EXPLAIN 키워드가 없음. 두 가지 옵션:
      1) SET SHOWPLAN_TEXT ON — 텍스트 플랜 (StmtText 컬럼). 실행 안 함, 컴파일만.
      2) SET SHOWPLAN_XML ON — XML 플랜. PlanDialog 가 파싱해 트리 표시.

    주의: 계약(중요): SET SHOWPLAN_XML 은 ODBC/OLE DB 드라이버 제약상 그것이 포함된
    batch 안에서는 SHOWPLAN 문 '단독'만 허용된다 — 같은 batch(같은 ';' 로 구분된
    문장 그룹이 아니라 같은 "실행 호출")에 SELECT 등 다른 문장을 함께 보내면
    'SHOWPLAN_XML must be the only statement in the batch' 오류가 난다.
    따라서 이 prefix 는 절대로 query 문자열과 한 번의 Execute/Query 호출로
    결합해 보내면 안 된다. 소비측(PlanDialog 등)은 반드시 다음 순서로
    "별도의 개별 배치(Execute 호출)" 3회로 나누어 실행해야 한다:
      1) Execute('SET SHOWPLAN_XML ON')            — 단독 배치
      2) Query(<원본 쿼리>)                          — 단독 배치, 플랜 XML 을 결과로 반환
      3) Execute('SET SHOWPLAN_XML OFF')            — 단독 배치
    이 함수가 반환하는 문자열은 위 계약을 요약한 것이며, 개행(sLineBreak)은
    가독성을 위한 것일 뿐 batch 분리를 보장하지 않는다 — 소비측이 실제로
    별도 Execute 호출로 나눠야 한다. }
  Result := 'SET SHOWPLAN_XML ON;' + sLineBreak + 'SET STATISTICS XML OFF;';
end;

function TMssqlDialect.GetColumnTypes: TArray<string>;
begin
  Result := TArray<string>.Create(
    'INT', 'BIGINT', 'SMALLINT', 'TINYINT', 'DECIMAL(10,2)', 'FLOAT', 'MONEY',
    'VARCHAR(255)', 'NVARCHAR(255)', 'CHAR(1)', 'NCHAR(1)', 'TEXT', 'NTEXT',
    'BIT', 'DATE', 'DATETIME', 'DATETIME2', 'UNIQUEIDENTIFIER', 'VARBINARY(MAX)', 'XML');
end;

function TMssqlDialect.GetSequenceOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 1);

  L.Key := 'cycle';
  L.Caption := 'CYCLE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;
end;

function TMssqlDialect.GetTableOptions: TArray<TDDLOption>;
begin
  Result := nil;
end;

function TMssqlDialect.GetTriggerOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'timing';
  L.Caption := 'Timing';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('AFTER', 'INSTEAD OF');
  L.DefaultValue := 'AFTER';
  Result[0] := L;

  L.Key := 'event';
  L.Caption := 'Event';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('INSERT', 'UPDATE', 'DELETE');
  L.DefaultValue := 'INSERT';
  Result[1] := L;
end;

function TMssqlDialect.GetViewOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'or_alter';
  L.Caption := 'OR ALTER';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'schemabinding';
  L.Caption := 'WITH SCHEMABINDING';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TMssqlDialect.LastInsertIdSQL: string;
begin
  { 현재 세션(스코프)에서 마지막으로 INSERT 된 IDENTITY 값 — SQLServer 스코프 한정(트리거 등
    다른 스코프의 IDENTITY 는 제외) }
  Result := 'SELECT SCOPE_IDENTITY()';
end;

function TMssqlDialect.BuildInsertReturning(const ATable, AKeyCol: string): string;
begin
  // 대다수 방언은 INSERT 후 별도 SELECT(LastInsertIdSQL)로 회수하므로 RETURNING 미사용.
  Result := '';
end;

{$ENDREGION}

end.
