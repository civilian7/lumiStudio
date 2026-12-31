/// <summary>
///   PostgreSQL SQL dialect implementation.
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
  ///   PostgreSQL dialect. Double-quote quoting, $N parameters, SERIAL, EXPLAIN ANALYZE etc.
  /// </summary>
  TPgDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>Returns SERIAL, which defines an auto-numbering column.</summary>
    function AutoIncrementSQL: string;
    /// <summary>Appends LIMIT at the end of a SELECT statement only when ALimit is positive.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>Appends a positive ALimit as LIMIT n, a negative ALimit as LIMIT ALL, and only a positive AOffset as
/// OFFSET.</summary>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>Returns NOW(), which gets the start time of the current transaction.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>Returns the EXPLAIN ANALYZE prefix, which actually executes the statement and collects the execution
/// plan and measurements.</summary>
    function ExplainPrefix: string;
    /// <summary>Returns a list of PostgreSQL data types usable in column definitions, such as integer, string, date
/// and JSON.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>Returns postgresql in lowercase as the dialect identifier.</summary>
    function GetDialectName: string;
    /// <summary>Provides IF NOT EXISTS and CYCLE for sequence creation as checkboxes unchecked by default.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>Provides IF NOT EXISTS and UNLOGGED for table creation as checkboxes unchecked by default.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>Returns the trigger timing and event selection items and the FOR EACH ROW and OR REPLACE
/// checkboxes.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>Provides OR REPLACE and TEMPORARY for view creation as checkboxes unchecked by default.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>Returns SELECT lastval(), which queries the sequence value last obtained by nextval() in the current
/// session.</summary>
    /// <remarks>Warning: if a trigger etc. later numbers from another sequence, that sequence's value is
    /// read.</remarks>
    function LastInsertIdSQL: string;
    /// <summary>Returns an empty string as the clause to append to INSERT, because generated keys are retrieved with a
/// separate query.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>Returns the 1-based index in $N form, and raises EArgumentException if it is less than 1.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>Doubles double quotes inside the identifier and wraps the whole in double quotes.</summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>Doubles single quotes inside the value and wraps the whole in single quotes.</summary>
    /// <remarks>Backslashes are left as they are, so standard_conforming_strings must be on.</remarks>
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
