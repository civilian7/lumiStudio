/// <summary>사용자가 적은 표·열 이름을 데이터베이스에 있는 실제 이름으로 바꿉니다. SQL 에는 언제나 실제 이름을 따옴표로 감싸
///   넣으므로, 따옴표 없이 만든 표(Oracle 은 대문자, PostgreSQL 은 소문자로 저장)도 적은 대소문자와 상관없이 찾습니다.</summary>
/// <remarks>모든 DBMS 에서 같은 규칙입니다.
///   1. 따옴표로 감싸 적은 이름은 그 안의 글자 그대로입니다.
///   2. 아니면 사전에서 대소문자를 가리지 않고 찾습니다. 하나면 그 이름입니다.
///   3. 대소문자만 다른 것이 둘 이상이면 고르지 않고 오류입니다. 1 로 적어야 합니다.
///   4. 사전에 없으면(임시 표, 다른 스키마, 동의어) 적은 그대로입니다. Oracle 만 서버가 하듯 대문자로 바꿉니다.
///   사전은 연결이 기억하는 것(스키마 캐시)이 아니라 새로 읽습니다 — 다른 연결이 그 사이 표를 만들거나 지웠을 수 있습니다.</remarks>
unit Data.Sql.ActualNames;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider;
{$ENDREGION}

resourcestring
  SAmbiguousName = '"%s" 은(는) 대소문자만 다른 이름이 여럿이라 고를 수 없습니다: %s. 쓸 이름을 따옴표로 감싸 적으세요.';

type
  /// <summary>표와 열의 실제 이름을 찾습니다.</summary>
  TActualNames = class
  strict private
    { the text inside the quotes a name is written in }
    class function Quoted(const AName: string; out AInner: string): Boolean; static;
    { the names a query gives in its first column; AWanted: the name it asks about }
    class function Listed(const AProvider: IDatabaseProvider; const ASql, AWanted: string; out ANames: TArray<string>): Boolean; static;
    { every table whose name differs from this one at most in case; there may be others among them }
    class function TablesLike(const AProvider: IDatabaseProvider; const AName: string): TArray<string>; static;
    { whether the server may see two letters as one but for their case where a plain lower() does not }
    class function HasOtherCases(const AName: string): Boolean; static;
    class function Folded(const AProvider: IDatabaseProvider; const AName: string): string; static;
  public
    /// <summary>적은 이름에 맞는 것을 고릅니다.</summary>
    /// <param name="AKnown">사전에 있는 이름. 같은 이름이 되풀이되어도 됩니다.</param>
    /// <returns>찾은 이름, 없으면 빈 글자.</returns>
    /// <exception cref="Exception">대소문자만 다른 이름이 여럿이면.</exception>
    class function Pick(const AName: string; const AKnown: TArray<string>): string; static;
    /// <summary>표나 뷰의 실제 이름. 따옴표는 붙이지 않은 것입니다.</summary>
    class function Table(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>표에 그 이름이 있는지 사전에서 봅니다. 없으면 빈 글자.</summary>
    class function FindTable(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>프로그램이 스스로 지은 이름의 표를 찾습니다. 같은 이름이 있으면 그것이고, 없으면 대소문자만 다른 하나입니다.</summary>
    /// <returns>찾은 이름. 없거나, 대소문자만 다른 것이 여럿이면 빈 글자.</returns>
    class function FindOwnTable(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>사전에 있는 그 표의 열 이름 모두.</summary>
    /// <param name="ATable"><see cref="Table"/> 이 돌려준 표 이름.</param>
    class function KnownColumns(const AProvider: IDatabaseProvider; const ATable: string): TArray<string>; static;
    /// <summary>열들의 실제 이름, 받은 순서대로.</summary>
    /// <param name="ATable"><see cref="Table"/> 이 돌려준 표 이름.</param>
    class function Columns(const AProvider: IDatabaseProvider; const ATable: string; const ANames: TArray<string>): TArray<string>; static;
    /// <summary>열들의 실제 이름을 <see cref="KnownColumns"/> 가 돌려준 것에서 고릅니다. 사전을 다시 묻지 않습니다.</summary>
    class function ColumnsAmong(const AProvider: IDatabaseProvider; const AKnown, ANames: TArray<string>): TArray<string>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Data.Sql.QueryResult;
{$ENDREGION}

type
  { how a server lists the names in its dictionary: the tables and views of the default schema with a name in any case, given
    in small letters, and the columns of a table, given as it is. The name is the parameter :wanted, or stands in the text
    as a literal: <wanted>, or <quoted> with the quotes of a name inside it. Only the names
    asked about are read: a schema may hold thousands. }
  TNameQueries = record
    Dialect, Tables, Columns: string;
  end;

const
  Queries: array[0..4] of TNameQueries = (
    (Dialect: 'mssql';
      Tables: 'SELECT name FROM sys.objects WHERE type IN (''U'', ''V'') AND schema_id = SCHEMA_ID() AND LOWER(name) = LOWER(<wanted>)';
      Columns: 'SELECT name FROM sys.columns WHERE object_id = OBJECT_ID(<quoted>)'),
    (Dialect: 'oracle';
      Tables: 'SELECT OBJECT_NAME FROM ALL_OBJECTS WHERE OWNER = SYS_CONTEXT(''USERENV'', ''CURRENT_SCHEMA'') ' +
        'AND OBJECT_TYPE IN (''TABLE'', ''VIEW'') AND LOWER(OBJECT_NAME) = :wanted';
      Columns: 'SELECT COLUMN_NAME FROM ALL_TAB_COLUMNS WHERE OWNER = SYS_CONTEXT(''USERENV'', ''CURRENT_SCHEMA'') ' +
        'AND TABLE_NAME = :wanted'),
    (Dialect: 'postgresql';
      Tables: 'SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace ' +
        'WHERE n.nspname = current_schema() AND c.relkind IN (''r'', ''p'', ''v'', ''m'', ''f'') ' +
        'AND lower(cast(c.relname AS text) COLLATE "C") = :wanted';
      Columns: 'SELECT a.attname FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid ' +
        'JOIN pg_namespace n ON n.oid = c.relnamespace ' +
        'WHERE n.nspname = current_schema() AND c.relname = :wanted AND a.attnum > 0 AND NOT a.attisdropped'),
    (Dialect: 'mysql';
      Tables: 'SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND LOWER(TABLE_NAME) = :wanted';
      Columns: 'SELECT COLUMN_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :wanted'),
    { its columns are read from the file, one table at a time }
    (Dialect: 'sqlite';
      Tables: 'SELECT name FROM sqlite_master WHERE type IN (''table'', ''view'') AND lower(name) = :wanted';
      Columns: ''));

function QueriesOf(const AProvider: IDatabaseProvider): TNameQueries;
begin
  for var Known in Queries do
    if SameText(Known.Dialect, AProvider.Dialect.DialectName) then
      Exit(Known);
  Result := Default(TNameQueries);
end;

class function TActualNames.Quoted(const AName: string; out AInner: string): Boolean;
begin
  AInner := AName;
  if Length(AName) < 3 then
    Exit(False);
  var Closer: Char;
  case AName[1] of
    '"', '`': Closer := AName[1];
    '[': Closer := ']';
  else
    Exit(False);
  end;
  Result := AName[Length(AName)] = Closer;
  if Result then
    AInner := Copy(AName, 2, Length(AName) - 2).Replace(Closer + Closer, Closer);
end;

class function TActualNames.Listed(const AProvider: IDatabaseProvider; const ASql, AWanted: string;
  out ANames: TArray<string>): Boolean;
begin
  ANames := nil;
  if ASql = '' then
    Exit(False);
  var Answer: TQueryResult;
  if ASql.Contains(':wanted') then
    Answer := AProvider.Connection.QueryResult(ASql, [TParamValue.FromText('wanted', AWanted)])
  else
    Answer := AProvider.Connection.QueryResult(ASql.Replace('<wanted>', AProvider.Dialect.QuoteLiteral(AWanted))
      .Replace('<quoted>', AProvider.Dialect.QuoteLiteral(AProvider.Dialect.QuoteIdentifier(AWanted))));
  try
    Result := (Answer <> nil) and Answer.Success;
    if Result then
      for var Row in Answer.Rows do
        if Length(Row) > 0 then
          ANames := ANames + [Row[0]];
  finally
    Answer.Free;
  end;
end;

class function TActualNames.HasOtherCases(const AName: string): Boolean;
begin
  Result := False;
  for var Letter in AName do
    Result := Result or ((Letter > #127) and (AnsiUpperCase(Letter) <> AnsiLowerCase(Letter)));
end;

class function TActualNames.TablesLike(const AProvider: IDatabaseProvider; const AName: string): TArray<string>;
begin
  if not HasOtherCases(AName) and Listed(AProvider, QueriesOf(AProvider).Tables, LowerCase(AName), Result) then
    Exit;
  { all of them, and not those the connection remembers: another one may have made or dropped a table since }
  Result := nil;
  AProvider.SendCommand('invalidate_schema_cache');
  for var Info in AProvider.GetTables do
    Result := Result + [Info.Name];
end;

class function TActualNames.KnownColumns(const AProvider: IDatabaseProvider; const ATable: string): TArray<string>;
begin
  if Listed(AProvider, QueriesOf(AProvider).Columns, ATable, Result) then
    Exit;
  Result := nil;
  AProvider.SendCommand('invalidate_schema_cache');
  for var Info in AProvider.GetColumns(ATable) do
    Result := Result + [Info.Name];
end;

class function TActualNames.Folded(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Result := if SameText(AProvider.Dialect.DialectName, 'oracle') then AnsiUpperCase(AName) else AName;
end;

class function TActualNames.Pick(const AName: string; const AKnown: TArray<string>): string;
begin
  Result := '';
  if Quoted(AName, Result) then
    Exit;

  Result := '';
  var Found: TArray<string> := nil;
  { SameText folds A..Z only: É_Tab was not found by é_tab }
  var Wanted := AnsiLowerCase(AName);
  for var Known in AKnown do
    if (AnsiLowerCase(Known) = Wanted) and ((Found = nil) or (Found[High(Found)] <> Known)) then
      Found := Found + [Known];
  for var Known in Found do
    if Known <> Found[0] then
      raise Exception.Create(SRes(@SAmbiguousName, [AName, string.Join(', ', Found)]));
  if Found <> nil then
    Result := Found[0];
end;

class function TActualNames.FindTable(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Result := Pick(AName, TablesLike(AProvider, AName));
end;

class function TActualNames.FindOwnTable(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Result := '';
  var Wanted := AnsiLowerCase(AName);
  var Several := False;
  for var Known in TablesLike(AProvider, AName) do
  begin
    if Known = AName then
      Exit(Known);
    if AnsiLowerCase(Known) <> Wanted then
      Continue;
    Several := Several or ((Result <> '') and (Result <> Known));
    Result := Known;
  end;
  if Several then
    Result := '';
end;

class function TActualNames.Table(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  if Quoted(AName, Result) then
    Exit;
  Result := FindTable(AProvider, AName);
  if Result = '' then
    Result := Folded(AProvider, AName);
end;

class function TActualNames.Columns(const AProvider: IDatabaseProvider; const ATable: string;
  const ANames: TArray<string>): TArray<string>;
begin
  Result := ColumnsAmong(AProvider, KnownColumns(AProvider, ATable), ANames);
end;

class function TActualNames.ColumnsAmong(const AProvider: IDatabaseProvider; const AKnown, ANames: TArray<string>): TArray<string>;
begin
  Result := nil;
  SetLength(Result, Length(ANames));
  for var I := 0 to High(ANames) do
  begin
    Result[I] := Pick(ANames[I], AKnown);
    if Result[I] = '' then
      Result[I] := Folded(AProvider, ANames[I]);
  end;
end;

var
  ActualNamesTexts: array[0..0] of TResStringItem;

initialization
  ActualNamesTexts[0].Res := @SAmbiguousName; ActualNamesTexts[0].Name := 'SAmbiguousName';
  RegisterLangStrings('Data.Sql.ActualNames', ActualNamesTexts);

finalization
  UnregisterLangStrings(ActualNamesTexts);

end.
