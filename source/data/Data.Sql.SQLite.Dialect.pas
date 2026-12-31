/// <summary>
///   SQLite SQL dialect implementation.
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
  ///   SQLite dialect. Identifier quoting, LIMIT, parameters etc.
  /// </summary>
  TSQLiteDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>Returns the AUTOINCREMENT keyword used for ROWID auto-increment of an INTEGER PRIMARY KEY.</summary>
    function AutoIncrementSQL: string;
    /// <summary>Appends LIMIT to a SELECT statement if the row limit is positive, otherwise returns the
/// original.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>Appends LIMIT and OFFSET clauses to a SELECT statement according to the row count and the number of
/// rows to skip.</summary>
    /// <remarks>If ALimit is positive it uses that value, if negative LIMIT -1 removes the limit, if 0 LIMIT is
    /// omitted. If AOffset is positive, OFFSET is appended even when LIMIT is omitted.</remarks>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>Returns the SQL expression CURRENT_TIMESTAMP that gets the current date and time.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>Returns the EXPLAIN QUERY PLAN prefix that queries the query execution plan.</summary>
    function ExplainPrefix: string;
    /// <summary>Returns the list of SQLite data type candidates to use in column definitions.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>Returns the SQL dialect identifier sqlite.</summary>
    function GetDialectName: string;
    /// <summary>Returns nil because there are no standalone sequence creation options.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>Returns the IF NOT EXISTS, WITHOUT ROWID and STRICT options to choose on table creation.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>Returns the trigger timing, target event and FOR EACH ROW options.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>Returns the TEMPORARY and IF NOT EXISTS options to choose on view creation.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>Returns the SQL statement that queries the ROWID of the last row inserted on the current
/// connection.</summary>
    function LastInsertIdSQL: string;
    /// <summary>Returns an empty string as the clause to append to INSERT, because the inserted key is fetched with a
/// separate query.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>Returns the question mark used for positional binding regardless of the index.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>Wraps an identifier in double quotes or square brackets according to the sql.quoteStyle setting, or
/// returns it as is.</summary>
    /// <remarks>If it does not pass the unquoted form check, a bracket quoting target contains a closing bracket,
    /// or the setting value is unknown, it is quoted with double quotes.</remarks>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>Wraps a string in single quotes and writes inner single quotes twice to make an SQL literal.</summary>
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
