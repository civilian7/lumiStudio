/// <summary>
///   MySQL SQL dialect implementation.
/// </summary>
unit Data.Sql.MySQL.Dialect;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider;
{$ENDREGION}

type
  /// <summary>
  ///   MySQL dialect. backtick quoting, LIMIT, AUTO_INCREMENT etc.
  /// </summary>
  TMySQLDialect = class(TInterfacedObject, ISQLDialect)
  public
    /// <summary>Returns the AUTO_INCREMENT keyword appended to an auto-increment column declaration.</summary>
    function AutoIncrementSQL: string;
    /// <summary>Appends a LIMIT clause at the end of a SELECT statement only when the row limit is positive.</summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>Appends a positive row limit and offset to a SELECT statement. When skipping without a limit, uses
/// MySQL's maximum LIMIT value.</summary>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>Returns the NOW() expression that gets the current date and time.</summary>
    function CurrentTimestampSQL: string;
    /// <summary>Returns the EXPLAIN keyword prefixed to an SQL statement to query its execution plan.</summary>
    function ExplainPrefix: string;
    /// <summary>Returns the list of MySQL type candidates to use for column definitions in the DDL designer.</summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>Returns mysql as the SQL dialect identifier.</summary>
    function GetDialectName: string;
    /// <summary>Returns nil because no sequence creation options are provided.</summary>
    function GetSequenceOptions: TArray<TDDLOption>;
    /// <summary>Returns options to specify, on table creation, the existence check, storage engine, character set and
/// collation.</summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>Returns options to specify a trigger's timing, target event and per-row execution.</summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>Returns the OR REPLACE option that replaces an existing view on view creation.</summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>Returns the SELECT LAST_INSERT_ID() statement that queries the AUTO_INCREMENT value generated on the
/// current connection.</summary>
    function LastInsertIdSQL: string;
    /// <summary>Returns an empty string because there is no generated key retrieval clause to append to a MySQL INSERT
/// statement.</summary>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;
    /// <summary>Returns ?, used for positional binding, regardless of the parameter index.</summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>Doubles backticks in the name and wraps the whole name in backticks.</summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>Escapes backslashes and single quotes with a backslash and wraps the value in single quotes.</summary>
    /// <remarks>Warning: in NO_BACKSLASH_ESCAPES mode the backslash is not interpreted as an escape character, so
    /// the value may differ.</remarks>
    function QuoteLiteral(const AValue: string): string;
  end;

implementation

{$REGION 'TMySQLDialect'}
function TMySQLDialect.QuoteIdentifier(const AName: string): string;
begin
  Result := '`' + AName.Replace('`', '``') + '`';
end;

function TMySQLDialect.QuoteLiteral(const AValue: string): string;
begin
  { MySQL 기본 모드(NO_BACKSLASH_ESCAPES 미설정)는 백슬래시가 이스케이프 문자다.
    백슬래시를 먼저 이스케이프한 뒤 작은따옴표를 이스케이프해야, 값이 '\' 로 끝나도
    닫는 따옴표가 무력화되지 않는다(순서 중요 — 따옴표 이스케이프 후 처리하면
    새로 생긴 \' 의 \ 가 다시 이스케이프되어 이중 처리된다). }
  Result := '''' + AValue.Replace('\', '\\').Replace('''', '\''') + '''';
end;

function TMySQLDialect.BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
begin
  if ALimit > 0 then
    Result := ASQL + ' LIMIT ' + IntToStr(ALimit)
  else
    Result := ASQL;
end;

function TMySQLDialect.BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
begin
  Result := ASQL;

  if ALimit > 0 then
  begin
    Result := Result + ' LIMIT ' + IntToStr(ALimit);
  end
  else
  begin
    // ALimit <= 0 은 무제한으로 취급. MySQL 은 OFFSET 단독 사용이 문법 오류이므로
    // 양수 OFFSET 이 있으면 반드시 LIMIT 가 선행해야 한다(2^64-1 = 무제한).
    if AOffset > 0 then
    begin
      Result := Result + ' LIMIT 18446744073709551615';
    end;
  end;

  if AOffset > 0 then
  begin
    Result := Result + ' OFFSET ' + IntToStr(AOffset);
  end;
end;

function TMySQLDialect.ParamPlaceholder(AIndex: Integer): string;
begin
  Result := '?';
end;

function TMySQLDialect.GetDialectName: string;
begin
  Result := 'mysql';
end;

function TMySQLDialect.AutoIncrementSQL: string;
begin
  Result := 'AUTO_INCREMENT';
end;

function TMySQLDialect.CurrentTimestampSQL: string;
begin
  Result := 'NOW()';
end;

function TMySQLDialect.ExplainPrefix: string;
begin
  Result := 'EXPLAIN';
end;

function TMySQLDialect.GetColumnTypes: TArray<string>;
begin
  Result := TArray<string>.Create(
    'INT', 'BIGINT', 'TINYINT', 'SMALLINT', 'DECIMAL(10,2)', 'FLOAT', 'DOUBLE',
    'VARCHAR(255)', 'CHAR(1)', 'TEXT', 'MEDIUMTEXT', 'LONGTEXT', 'BLOB',
    'DATE', 'DATETIME', 'TIMESTAMP', 'BOOLEAN', 'ENUM', 'JSON');
end;

function TMySQLDialect.GetSequenceOptions: TArray<TDDLOption>;
begin
  Result := nil;
end;

function TMySQLDialect.GetTableOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 4);

  L.Key := 'if_not_exists';
  L.Caption := 'IF NOT EXISTS';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;

  L.Key := 'engine';
  L.Caption := 'ENGINE';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('InnoDB', 'MyISAM', 'MEMORY');
  L.DefaultValue := 'InnoDB';
  Result[1] := L;

  L.Key := 'charset';
  L.Caption := 'CHARACTER SET';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('utf8mb4', 'utf8', 'latin1');
  L.DefaultValue := 'utf8mb4';
  Result[2] := L;

  L.Key := 'collation';
  L.Caption := 'COLLATE';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('utf8mb4_general_ci', 'utf8mb4_unicode_ci');
  L.DefaultValue := 'utf8mb4_general_ci';
  Result[3] := L;
end;

function TMySQLDialect.GetTriggerOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 3);

  L.Key := 'timing';
  L.Caption := 'Timing';
  L.Kind := dokCombo;
  L.Items := TArray<string>.Create('BEFORE', 'AFTER');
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

function TMySQLDialect.GetViewOptions: TArray<TDDLOption>;
var
  L: TDDLOption;
begin
  SetLength(Result, 1);

  L.Key := 'or_replace';
  L.Caption := 'OR REPLACE';
  L.Kind := dokCheckBox;
  L.Items := nil;
  L.DefaultValue := '0';
  Result[0] := L;
end;

function TMySQLDialect.LastInsertIdSQL: string;
begin
  { MySQL 세션(연결) 마지막 INSERT 의 AUTO_INCREMENT 값 }
  Result := 'SELECT LAST_INSERT_ID()';
end;

function TMySQLDialect.BuildInsertReturning(const ATable, AKeyCol: string): string;
begin
  // 대다수 방언은 INSERT 후 별도 SELECT(LastInsertIdSQL)로 회수하므로 RETURNING 미사용.
  Result := '';
end;

{$ENDREGION}

end.
