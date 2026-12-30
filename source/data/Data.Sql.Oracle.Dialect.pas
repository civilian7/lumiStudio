/// <summary>
///   Oracle SQL dialect implementation.
/// </summary>
unit Data.Sql.Oracle.Dialect;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider;
{$ENDREGION}

type
  /// <summary>
  ///   Oracle dialect. Double-quote quoting, FETCH FIRST (ROWNUM on 11g), GENERATED ALWAYS AS IDENTITY etc.
  /// </summary>
  TOracleDialect = class(TInterfacedObject, ISQLDialect)
  private
    FServerMajor: TFunc<Integer>;
    function  IsLegacy: Boolean;
  public
    /// <summary>A dialect that does not know the server version — emits 12c-or-later syntax (FETCH FIRST,
/// OFFSET).</summary>
    constructor Create; overload;
    /// <summary>A dialect that asks the connected server's major version to choose the syntax.</summary>
    /// <param name="AServerMajor">Function returning the server major version (11, 12, 19…). If 0, it is treated
    ///   as unknown and 12c-or-later syntax is used.
    ///   Warning: the dialect is created before connecting, so a function is taken instead of a value — it looks at
    ///   the connection of that moment every time.</param>
    constructor Create(const AServerMajor: TFunc<Integer>); overload;
    /// <summary>Returns the GENERATED ALWAYS AS IDENTITY clause used for auto-number column definitions regardless of
/// server version.</summary>
    function AutoIncrementSQL: string;
    /// <summary>Limits a SELECT result with FETCH FIRST of the 12c-or-later syntax or ROWNUM of old versions. If
/// ALimit is 0 or less, returns the original.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>Applies OFFSET·FETCH NEXT or the old version's ROWNUM to a SELECT. A number of rows to skip or a
/// maximum row count of 0 or less is not applied.</summary>
    /// <remarks>Warning: on a server below 12c, if AOffset is positive an RN__ column is added to the
    /// result.</remarks>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>Returns the SYSTIMESTAMP expression that gets the database server's current time and time
/// zone.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>Returns EXPLAIN PLAN FOR, prefixed to a statement to generate the SQL's execution plan.</summary>
    function ExplainPrefix: string;
    /// <summary>Returns a predefined list of Oracle data types usable in column definitions, such as NUMBER, VARCHAR2
/// and TIMESTAMP.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>Returns the dialect identifier oracle in lowercase.</summary>
    function GetDialectName: string;
    /// <summary>Returns the sequence value cycling (CYCLE) and cache disabling (NOCACHE) checkboxes, unchecked by
/// default.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>Returns nil as the list of additional options for table DDL.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>Returns the trigger timing and event selection items and the FOR EACH ROW and OR REPLACE
/// checkboxes.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>Returns the OR REPLACE and FORCE checkboxes of view DDL, unchecked by default.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>Returns an empty string because there is no common SQL that queries the last generated key in the
/// session.</summary>
    function LastInsertIdSQL: string;
    /// <summary>Quotes the key column name and makes a RETURNING clause that receives the INSERT result in the
/// :ret_key output bind.</summary>
    /// <remarks>ATable is not used.</remarks>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>Makes 1-based positional bind names of the form :1, :2. Returns :1 if AIndex is 0 or less.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>Wraps an identifier in double quotes and writes inner double quotes twice.</summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>Wraps a string value in single quotes and writes inner single quotes twice.</summary>
    function QuoteLiteral(const AValue: string): string;
  end;

implementation

{$REGION 'TOracleDialect'}
constructor TOracleDialect.Create;
begin
  inherited Create;
end;

constructor TOracleDialect.Create(const AServerMajor: TFunc<Integer>);
begin
  inherited Create;
  FServerMajor := AServerMajor;
end;

function TOracleDialect.IsLegacy: Boolean;
begin
  // FETCH FIRST·OFFSET … ROWS 는 12c 부터다 — 11g 는 ORA-00933.
  var LMajor := 0;
  if Assigned(FServerMajor) then
  begin
    LMajor := FServerMajor();
  end;

  Result := (LMajor > 0) and (LMajor < 12);
end;

function TOracleDialect.QuoteIdentifier(const AName: string): string;
begin
  Result := '"' + AName.Replace('"', '""') + '"';
end;

function TOracleDialect.QuoteLiteral(const AValue: string): string;
begin
  { Oracle: 작은따옴표 인용, 내부 작은따옴표는 중복 이스케이프. 백슬래시는 특수문자 아님. }
  Result := '''' + AValue.Replace('''', '''''') + '''';
end;

function TOracleDialect.BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
begin
  if ALimit <= 0 then
  begin
    Result := ASQL;
  end
  else
  if IsLegacy then
  begin
    Result := 'SELECT * FROM (' + ASQL + ') WHERE ROWNUM <= ' + IntToStr(ALimit);
  end
  else
  begin
    Result := ASQL + ' FETCH FIRST ' + IntToStr(ALimit) + ' ROWS ONLY';
  end;
end;

function TOracleDialect.BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
begin
  { Oracle 12c+: OFFSET M ROWS FETCH NEXT N ROWS ONLY }
  Result := ASQL;
  if (ALimit <= 0) and (AOffset <= 0) then
  begin
    Exit;
  end;

  if IsLegacy then
  begin
    // 11g — ROWNUM 은 바깥에서 매겨야 건너뛸 수 있다. 주의: 결과에 RN__ 열이 하나 더 붙는다(열을 모르니 뺄 수 없다).
    if AOffset <= 0 then
    begin
      Exit(BuildSelectLimit(ASQL, ALimit));
    end;

    var LUpper := '';
    if ALimit > 0 then
    begin
      LUpper := ' WHERE ROWNUM <= ' + IntToStr(AOffset + ALimit);
    end;

    Exit('SELECT * FROM (SELECT Q__.*, ROWNUM RN__ FROM (' + ASQL + ') Q__' + LUpper + ') WHERE RN__ > ' +
      IntToStr(AOffset));
  end;

  if AOffset > 0 then
    Result := Result + ' OFFSET ' + IntToStr(AOffset) + ' ROWS';

  if ALimit > 0 then
    Result := Result + ' FETCH NEXT ' + IntToStr(ALimit) + ' ROWS ONLY';
end;

function TOracleDialect.ParamPlaceholder(AIndex: Integer): string;
begin
  // Oracle 바인드 변수는 :1, :2 ... 1-based — 0/음수 인덱스는 :1 로 하한 가드
  if AIndex <= 0 then
  begin
    Result := ':1';
  end
  else
  begin
    Result := ':' + IntToStr(AIndex);
  end;
end;

function TOracleDialect.GetDialectName: string;
begin
  Result := 'oracle';
end;

function TOracleDialect.AutoIncrementSQL: string;
begin
  Result := 'GENERATED ALWAYS AS IDENTITY';
end;

function TOracleDialect.CurrentTimestampSQL: string;
begin
  Result := 'SYSTIMESTAMP';
end;

function TOracleDialect.ExplainPrefix: string;
begin
  Result := 'EXPLAIN PLAN FOR';
end;

function TOracleDialect.GetColumnTypes: TArray<string>;
begin
  Result := TArray<string>.Create(
    'NUMBER', 'NUMBER(10)', 'NUMBER(10,2)',
    'VARCHAR2(255)', 'CHAR(1)', 'NVARCHAR2(255)', 'CLOB', 'NCLOB', 'BLOB',
    'DATE', 'TIMESTAMP', 'RAW(2000)', 'XMLTYPE');
end;

function TOracleDialect.GetSequenceOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'cycle';
  L.Caption := 'CYCLE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'nocache';
  L.Caption := 'NOCACHE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TOracleDialect.GetTableOptions: TArray<TDDLOption>;
begin
  Result := nil;
end;

function TOracleDialect.GetTriggerOptions: TArray<TDDLOption>;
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
  L.Items := TArray<string>.Create('INSERT', 'UPDATE', 'DELETE');
  L.DefaultValue := 'INSERT';
  Result[1] := L;

  L.Key := 'for_each_row';
  L.Caption := 'FOR EACH ROW';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[2] := L;

  L.Key := 'or_replace';
  L.Caption := 'OR REPLACE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[3] := L;
end;

function TOracleDialect.GetViewOptions: TArray<TDDLOption>;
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

  L.Key := 'force';
  L.Caption := 'FORCE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TOracleDialect.LastInsertIdSQL: string;
begin
  { Oracle 은 세션 범용 "마지막 생성키" 조회(LAST_INSERT_ID 상당)가 없다 — 시퀀스/트리거 조합에
    따라 CURRVAL 대상 시퀀스가 달라 세션 전역으로 특정 불가하다. 정식 지원은 INSERT 문 자체의
    RETURNING 절로 생성키를 즉시 받는 방식이 필요하다. 이는 (1)SCOracle.dll(OCI) 계층에 OUT
    바인드 export 신설, (2)TParamValue 방향(In/Out) 개념, (3)IDatabaseConnection OUT 값
    회수 경로, (4)Oracle 실행부 OUT 디스패치까지 4계층 대공사라 별도 프로젝트로 분리했다.
    현재는 빈 문자열=생성키 회수 스킵(INSERT 자체는 정상, 무회귀 안전 동작). }
  Result := '';
end;

function TOracleDialect.BuildInsertReturning(const ATable, AKeyCol: string): string;
begin
  // Oracle 은 세션 전역 last-insert-id 가 없어 INSERT 문에 RETURNING 절로 생성키를 즉시 받는다.
  //   OUT 바인드 파라미터 이름은 ':ret_key' 로 고정(TQuery 가 동일 이름으로 pdOut 파라미터 추가).
  Result := ' RETURNING ' + QuoteIdentifier(AKeyCol) + ' INTO :ret_key';
end;

{$ENDREGION}

end.
