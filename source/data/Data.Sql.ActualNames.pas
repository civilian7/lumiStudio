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
    { the names a query gives in its first column; none when it fails }
    class function Listed(const AProvider: IDatabaseProvider; const ASql: string): TArray<string>; static;
    class function Folded(const AProvider: IDatabaseProvider; const AName: string): string; static;
    { what the connection remembers of the dictionary is forgotten }
    class procedure Refresh(const AProvider: IDatabaseProvider); static;
  public
    /// <summary>적은 이름에 맞는 것을 고릅니다.</summary>
    /// <param name="AKnown">사전에 있는 이름. 같은 이름이 되풀이되어도 됩니다.</param>
    /// <returns>찾은 이름, 없으면 빈 글자.</returns>
    /// <exception cref="Exception">대소문자만 다른 이름이 여럿이면.</exception>
    class function Pick(const AName: string; const AKnown: TArray<string>): string; static;
    /// <summary>표나 뷰의 실제 이름. 따옴표는 붙이지 않은 것입니다.</summary>
    class function Table(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>표에 그 이름이 있는지 사전에서 봅니다. 없으면 빈 글자.</summary>
    /// <remarks>연결이 기억하는 사전을 봅니다. <see cref="Table"/> 을 부른 바로 뒤라면 새로 읽은 것입니다.</remarks>
    class function FindTable(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>열들의 실제 이름, 받은 순서대로.</summary>
    /// <param name="ATable"><see cref="Table"/> 이 돌려준 표 이름.</param>
    class function Columns(const AProvider: IDatabaseProvider; const ATable: string; const ANames: TArray<string>): TArray<string>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Data.Sql.QueryResult;
{$ENDREGION}

const
  MsSql = 'mssql';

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

class function TActualNames.Listed(const AProvider: IDatabaseProvider; const ASql: string): TArray<string>;
begin
  Result := nil;
  var Answer := AProvider.Connection.QueryResult(ASql);
  try
    if (Answer <> nil) and Answer.Success then
      for var Row in Answer.Rows do
        if Length(Row) > 0 then
          Result := Result + [Row[0]];
  finally
    Answer.Free;
  end;
end;

class function TActualNames.Folded(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Result := if SameText(AProvider.Dialect.DialectName, 'oracle') then UpperCase(AName) else AName;
end;

class procedure TActualNames.Refresh(const AProvider: IDatabaseProvider);
begin
  AProvider.SendCommand('invalidate_schema_cache');
end;

class function TActualNames.Pick(const AName: string; const AKnown: TArray<string>): string;
begin
  Result := '';
  if Quoted(AName, Result) then
    Exit;

  Result := '';
  var Found: TArray<string> := nil;
  for var Known in AKnown do
    if SameText(Known, AName) and ((Found = nil) or (Found[High(Found)] <> Known)) then
      Found := Found + [Known];
  for var Known in Found do
    if Known <> Found[0] then
      raise Exception.Create(SRes(@SAmbiguousName, [AName, string.Join(', ', Found)]));
  if Found <> nil then
    Result := Found[0];
end;

class function TActualNames.FindTable(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  var Known: TArray<string> := nil;
  if SameText(AProvider.Dialect.DialectName, MsSql) then
    { the list of SQL Server's tables is that of every schema; a name without one is of this one }
    Known := Listed(AProvider, 'SELECT name FROM sys.objects WHERE type IN (''U'', ''V'') AND schema_id = SCHEMA_ID() ' +
      'AND LOWER(name) = LOWER(' + AProvider.Dialect.QuoteLiteral(AName) + ')')
  else
    for var Info in AProvider.GetTables do
      Known := Known + [Info.Name];
  Result := Pick(AName, Known);
end;

class function TActualNames.Table(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Refresh(AProvider);
  if Quoted(AName, Result) then
    Exit;
  Result := FindTable(AProvider, AName);
  if Result = '' then
    Result := Folded(AProvider, AName);
end;

class function TActualNames.Columns(const AProvider: IDatabaseProvider; const ATable: string;
  const ANames: TArray<string>): TArray<string>;
begin
  var Known: TArray<string> := nil;
  if SameText(AProvider.Dialect.DialectName, MsSql) then
    Known := Listed(AProvider, 'SELECT name FROM sys.columns WHERE object_id = OBJECT_ID(' +
      AProvider.Dialect.QuoteLiteral(AProvider.Dialect.QuoteIdentifier(ATable)) + ')')
  else
  begin
    Refresh(AProvider);
    for var Info in AProvider.GetColumns(ATable) do
      Known := Known + [Info.Name];
  end;

  SetLength(Result, Length(ANames));
  for var I := 0 to High(ANames) do
  begin
    Result[I] := Pick(ANames[I], Known);
    if Result[I] = '' then
      Result[I] := Folded(AProvider, ANames[I]);
  end;
end;

end.
