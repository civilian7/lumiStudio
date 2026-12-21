/// <summary>
///   SQLite SQL 방언 구현.
/// </summary>
unit Data.Sql.SQLite.Dialect;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Character,
  Data.Sql.Provider,
  System.Settings,
  System.Log;
{$ENDREGION}

type
  /// <summary>
  ///   SQLite 방언. 식별자 인용, LIMIT, 파라미터 등.
  /// </summary>
  TSQLiteDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>INTEGER PRIMARY KEY의 ROWID 자동 증가에 쓰는 AUTOINCREMENT 키워드를 반환한다.</summary>
    function AutoIncrementSQL: string;
    /// <summary>조회 행 수 제한이 양수이면 SELECT 문에 LIMIT를 붙이고, 그 외에는 원문을 반환한다.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>SELECT 문에 조회 행 수와 건너뛸 행 수에 따른 LIMIT 및 OFFSET 절을 붙인다.</summary>
    /// <remarks>ALimit가 양수이면 그 값을 쓰고, 음수이면 LIMIT -1로 제한을 해제하며, 0이면 LIMIT를 생략한다. AOffset이 양수이면 LIMIT를 생략한 경우에도 OFFSET을 붙인다.</remarks>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>현재 일시를 구하는 SQL 표현식 CURRENT_TIMESTAMP를 반환한다.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>쿼리 실행 계획을 조회하는 EXPLAIN QUERY PLAN 접두어를 반환한다.</summary>
    function ExplainPrefix: string;
    /// <summary>열 정의에 사용할 SQLite 자료형 후보 목록을 반환한다.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>SQL 방언 식별자 sqlite를 반환한다.</summary>
    function GetDialectName: string;
    /// <summary>독립 시퀀스 생성 옵션이 없어 nil을 반환한다.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>테이블 생성 시 선택할 IF NOT EXISTS, WITHOUT ROWID, STRICT 옵션을 반환한다.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>트리거 실행 시점, 대상 이벤트, FOR EACH ROW 옵션을 반환한다.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>뷰 생성 시 선택할 TEMPORARY와 IF NOT EXISTS 옵션을 반환한다.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>현재 연결에서 마지막으로 삽입한 행의 ROWID를 조회하는 SQL 문을 반환한다.</summary>
    function LastInsertIdSQL: string;
    /// <summary>삽입 키는 별도 조회로 가져오므로 INSERT에 덧붙일 절로 빈 문자열을 반환한다.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>인덱스와 관계없이 위치 기반 바인딩에 쓰는 물음표를 반환한다.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>sql.quoteStyle 설정에 따라 식별자에 큰따옴표 또는 대괄호를 씌우거나 그대로 반환한다.</summary>
    /// <remarks>무인용 형식 검사를 통과하지 못하거나 대괄호 인용 대상에 닫는 대괄호가 들어 있거나 설정값을 알 수 없으면 큰따옴표로 인용한다.</remarks>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>문자열을 작은따옴표로 감싸고 내부 작은따옴표를 두 번 써서 SQL 리터럴을 만든다.</summary>
    function QuoteLiteral(const AValue: string): string;
  end;

implementation

{$REGION 'TSQLiteDialect'}

// 식별자를 SQLite 표준 큰따옴표 방식으로 안전하게 인용한다.
// SQLite 는 큰따옴표 안의 ""(이중 큰따옴표)만 표준 이스케이프로 인식한다.
function QuoteAnsi(const AName: string): string;
begin
  Result := '"' + AName.Replace('"', '""') + '"';
end;

// 식별자가 인용 없이 안전한 형태(^[A-Za-z_][A-Za-z0-9_]*$)인지 검증한다.
function IsSafeBareIdentifier(const AName: string): Boolean;
begin
  if AName.IsEmpty then
  begin
    Exit(False);
  end;

  if not (AName.Chars[0].IsLetter or (AName.Chars[0] = '_')) then
  begin
    Exit(False);
  end;

  for var I := 1 to AName.Length - 1 do
  begin
    if not (AName.Chars[I].IsLetterOrDigit or (AName.Chars[I] = '_')) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function TSQLiteDialect.QuoteIdentifier(const AName: string): string;
begin
  // sql.quoteStyle: none, bracket, ansi (기본: ansi — SQLite 표준 큰따옴표 이스케이프)
  var LStyle := TAppConfig.Default.ReadString('sql.quoteStyle', 'ansi');

  if SameText(LStyle, 'none') then
  begin
    // 무인용은 안전한 식별자에만 허용. 그 외는 ansi 인용으로 폴백.
    if IsSafeBareIdentifier(AName) then
    begin
      Result := AName;
    end
    else
    begin
      TLog.Instance.Warn(Format('quoteStyle=none 이지만 식별자가 안전하지 않아 큰따옴표 인용으로 폴백: %s', [AName]), 'DB');
      Result := QuoteAnsi(AName);
    end;

    Exit;
  end;

  if SameText(LStyle, 'ansi') then
  begin
    Result := QuoteAnsi(AName);
    Exit;
  end;

  if SameText(LStyle, 'bracket') then
  begin
    // SQLite 의 대괄호 인용은 ]]를 이스케이프로 인식하지 않으므로,
    // ']' 가 포함된 식별자는 대괄호로 안전하게 인용할 수 없다 → ansi 인용으로 폴백.
    if AName.Contains(']') then
    begin
      TLog.Instance.Warn(Format('bracket 인용은 '']'' 포함 식별자를 안전하게 이스케이프할 수 없어 큰따옴표 인용으로 폴백: %s', [AName]), 'DB');
      Result := QuoteAnsi(AName);
    end
    else
    begin
      Result := '[' + AName + ']';
    end;

    Exit;
  end;

  // 알 수 없는 설정값 → 안전한 기본(ansi 큰따옴표)으로 폴백하고 경고.
  TLog.Instance.Warn(Format('알 수 없는 sql.quoteStyle 값 "%s" → ansi 큰따옴표 인용으로 폴백', [LStyle]), 'DB');
  Result := QuoteAnsi(AName);
end;

function TSQLiteDialect.QuoteLiteral(const AValue: string): string;
begin
  { SQLite: 작은따옴표 인용, 내부 작은따옴표는 중복 이스케이프. 백슬래시는 특수문자 아님. }
  Result := '''' + AValue.Replace('''', '''''') + '''';
end;

function TSQLiteDialect.BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
begin
  if ALimit > 0 then
    Result := ASQL + ' LIMIT ' + IntToStr(ALimit)
  else
    Result := ASQL;
end;

function TSQLiteDialect.BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
begin
  Result := ASQL;
  if ALimit > 0 then
    Result := Result + ' LIMIT ' + IntToStr(ALimit)
  else
  if ALimit < 0 then
    Result := Result + ' LIMIT -1';

  if AOffset > 0 then
    Result := Result + ' OFFSET ' + IntToStr(AOffset);
end;

function TSQLiteDialect.ParamPlaceholder(AIndex: Integer): string;
begin
  Result := '?';
end;

function TSQLiteDialect.GetDialectName: string;
begin
  Result := 'sqlite';
end;

function TSQLiteDialect.AutoIncrementSQL: string;
begin
  Result := 'AUTOINCREMENT';
end;

function TSQLiteDialect.CurrentTimestampSQL: string;
begin
  Result := 'CURRENT_TIMESTAMP';
end;

function TSQLiteDialect.ExplainPrefix: string;
begin
  Result := 'EXPLAIN QUERY PLAN';
end;

function TSQLiteDialect.GetColumnTypes: TArray<string>;
begin
  Result := TArray<string>.Create(
    'INTEGER', 'TEXT', 'REAL', 'BLOB', 'NUMERIC',
    'BOOLEAN', 'DATE', 'DATETIME', 'TIMESTAMP',
    'VARCHAR(255)', 'CHAR(1)');
end;

function TSQLiteDialect.GetSequenceOptions: TArray<TDDLOption>;
begin
  Result := nil;
end;

function TSQLiteDialect.GetTableOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 3);

  L.Key := 'if_not_exists';
  L.Caption := 'IF NOT EXISTS';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'without_rowid';
  L.Caption := 'WITHOUT ROWID';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;

  L.Key := 'strict';
  L.Caption := 'STRICT';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[2] := L;
end;

function TSQLiteDialect.GetTriggerOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 3);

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
  L.DefaultValue := '1';
  Result[2] := L;
end;

function TSQLiteDialect.GetViewOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 2);

  L.Key := 'temporary';
  L.Caption := 'TEMPORARY';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'if_not_exists';
  L.Caption := 'IF NOT EXISTS';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[1] := L;
end;

function TSQLiteDialect.LastInsertIdSQL: string;
begin
  { SQLite 세션(연결) 마지막 INSERT 의 rowid }
  Result := 'SELECT last_insert_rowid()';
end;

function TSQLiteDialect.BuildInsertReturning(const ATable, AKeyCol: string): string;
begin
  // 대다수 방언은 INSERT 후 별도 SELECT(LastInsertIdSQL)로 회수하므로 RETURNING 미사용.
  Result := '';
end;

{$ENDREGION}

end.
