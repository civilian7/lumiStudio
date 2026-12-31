/// <summary>Turns a table or column name written by the user into the actual name in the database. SQL always gets
///   the actual name quoted, so a table created without quotes (stored in upper case by Oracle, lower case by
///   PostgreSQL) is also found regardless of the case written.</summary>
/// <remarks>The same rules for every DBMS.
///   1. A name written in quotes is exactly the characters inside them.
///   2. Otherwise it is looked up in the dictionary ignoring case. If there is one, that is the name.
///   3. If there are two or more that differ only in case, none is chosen and it is an error. Write it as in 1.
///   4. If it is not in the dictionary (temporary table, another schema, synonym), it stays as written. Only for
///   Oracle it is changed to upper case, as the server does.
///   A dotted name (schema.table) is split in one place only, <see cref="TActualNames.Split"/>. A dataset's
///   TableName is read with <see cref="TActualNames.Stored"/> and <see cref="TActualNames.Reference"/>.
///   The dictionary is read anew, not what the connection remembers (schema cache) — another connection may have
///   created or dropped a table in the meantime.</remarks>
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
  /// <summary>One part of a name. For <c>[my table]</c>, Text is my table and IsQuoted is true.</summary>
  TNamePart = record
    Text: string;
    IsQuoted: Boolean;
  end;

  /// <summary>Finds the actual names of tables and columns.</summary>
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
    { whether there is a table of exactly these parts }
    class function Exists(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect; const ADbms: string;
      const AParts: TArray<string>): Boolean; static;
    { how many parts a name of a table may have }
    class function MostParts(const ADbms: string): Integer; static;
    { the columns of the primary key, or those the server numbers. False: not known how to ask }
    class function ColumnsOf(const AProvider: IDatabaseProvider; const AParts: TArray<string>; AIsKey: Boolean;
      out ANames: TArray<string>): Boolean; static;
  public
    /// <summary>By which DBMS's rules to read names. For ODBC it is decided by the DBMS the driver reports; if unknown,
/// the dialect's name as is.</summary>
    class function DbmsOf(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect): string; static;
    /// <summary>Splits a dotted name into parts. Dots inside a part wrapped in double quotes, brackets or backquotes are
///   not split, and a closing quote written twice inside it is read as one.</summary>
    /// <returns>False if it cannot be read as a name (unclosed quote, empty part, too many parts). SQL Server's
    /// <c>db..table</c> works.</returns>
    class function Split(const AName, ADbms: string; out AParts: TArray<TNamePart>): Boolean; static;
    /// <summary>The name the DBMS reads a name written without quotes as: upper case in Oracle, lower case in
///   PostgreSQL. For other DBMSs, and names that cannot be written without quotes, it stays as is.</summary>
    class function Fold(const AName, ADbms: string): string; static;
    /// <summary>Which table of the database the written table name is, as names per part. If there is a table exactly as
///   written, dots included, it is that one; otherwise each split part as written, and failing that it is read as
///   if written in SQL without quotes. If there is nothing to choose, nothing is asked.</summary>
    /// <exception cref="EDatabaseError">If the dictionary cannot be read.</exception>
    class function Stored(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect; const AName: string): TArray<string>; static;
    /// <summary>Text with each part quoted and joined with dots. Put into SQL as is.</summary>
    class function Reference(const ADialect: ISQLDialect; const AParts: TArray<string>): string; static;
    /// <summary>Columns that make up the table's primary key. Empty if there is no primary key or it cannot be found.
/// Unique indexes are not considered.</summary>
    /// <param name="AParts">What <see cref="Stored"/> returned.</param>
    /// <exception cref="EDatabaseError">If the dictionary cannot be read.</exception>
    class function PrimaryKey(const AProvider: IDatabaseProvider; const AParts: TArray<string>): TArray<string>; static;
    /// <summary>Columns the server numbers when no value is given (identity, serial, AUTO_INCREMENT, SQLite's INTEGER
/// PRIMARY KEY).</summary>
    /// <param name="AParts">What <see cref="Stored"/> returned.</param>
    /// <returns>False for a table we do not know how to ask about.</returns>
    /// <exception cref="EDatabaseError">If the dictionary cannot be read. Before Oracle 12c there are neither such
    /// columns nor that dictionary.</exception>
    class function NumberedColumns(const AProvider: IDatabaseProvider; const AParts: TArray<string>;
      out ANames: TArray<string>): Boolean; static;
    /// <summary>Picks the one that matches the written name.</summary>
    /// <param name="AKnown">Names in the dictionary. The same name may be repeated.</param>
    /// <returns>The name found, or an empty string.</returns>
    /// <exception cref="Exception">If there are several names that differ only in case.</exception>
    class function Pick(const AName: string; const AKnown: TArray<string>): string; static;
    /// <summary>The actual name of a table or view. Without quotes.</summary>
    class function Table(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>Checks in the dictionary whether the table has that name. An empty string if not.</summary>
    class function FindTable(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>Finds a table with a name the program made itself. If the same name exists it is that one, otherwise
/// the single one differing only in case.</summary>
    /// <returns>The name found. An empty string if there is none, or several differ only in case.</returns>
    class function FindOwnTable(const AProvider: IDatabaseProvider; const AName: string): string; static;
    /// <summary>The written table name as actual names per part. If there is no table with exactly that name and it
///   contains a dot, it is split into schema and table. Put it into SQL with <see cref="Reference"/>.</summary>
    class function Locate(const AProvider: IDatabaseProvider; const AName: string): TArray<string>; static;
    /// <summary>All column names of that table in the dictionary.</summary>
    /// <param name="ATable">The table name <see cref="Table"/> returned.</param>
    class function KnownColumns(const AProvider: IDatabaseProvider; const ATable: string): TArray<string>; overload; static;
    /// <summary>All column names of the table. A table written with a schema is asked of the table instead of the
/// dictionary.</summary>
    /// <param name="AParts">What <see cref="Locate"/> returned.</param>
    /// <returns>Empty for a table that cannot be read.</returns>
    class function KnownColumns(const AProvider: IDatabaseProvider; const AParts: TArray<string>): TArray<string>; overload; static;
    /// <summary>Actual names of columns, in the order received.</summary>
    /// <param name="ATable">The table name <see cref="Table"/> returned.</param>
    class function Columns(const AProvider: IDatabaseProvider; const ATable: string; const ANames: TArray<string>): TArray<string>; static;
    /// <summary>Picks the actual names of columns from what <see cref="KnownColumns"/> returned. Does not ask the
/// dictionary again.</summary>
    class function ColumnsAmong(const AProvider: IDatabaseProvider; const AKnown, ANames: TArray<string>): TArray<string>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.StrUtils,
  Data.DB,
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
  Queries: array[0..5] of TNameQueries = (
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
    { a name is a CHAR filled up with blanks }
    (Dialect: 'firebird';
      Tables: 'SELECT TRIM(RDB$RELATION_NAME) FROM RDB$RELATIONS WHERE LOWER(TRIM(RDB$RELATION_NAME)) = :wanted';
      Columns: 'SELECT TRIM(RDB$FIELD_NAME) FROM RDB$RELATION_FIELDS WHERE RDB$RELATION_NAME = :wanted'),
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

const
  { is there a table of this name (<table>), where a name without a schema is looked for }
  NamedTables: array[0..5] of TNameQueries = (
    (Dialect: 'mssql';
      Tables: 'SELECT COUNT(*) FROM sys.objects WHERE type IN (''U'', ''V'', ''SN'') AND schema_id IN (SCHEMA_ID(), SCHEMA_ID(''dbo'')) ' +
        'AND name = N<table>'),
    (Dialect: 'oracle';
      Tables: 'SELECT COUNT(*) FROM ALL_OBJECTS WHERE OBJECT_NAME = <table> ' +
        'AND OBJECT_TYPE IN (''TABLE'', ''VIEW'', ''MATERIALIZED VIEW'', ''SYNONYM'') ' +
        'AND OWNER IN (SYS_CONTEXT(''USERENV'', ''CURRENT_SCHEMA''), ''PUBLIC'')'),
    (Dialect: 'postgresql';
      Tables: 'SELECT COUNT(*) FROM pg_catalog.pg_class c WHERE c.relname = <table> ' +
        'AND c.relkind IN (''r'', ''p'', ''v'', ''m'', ''f'') AND pg_catalog.pg_table_is_visible(c.oid)'),
    (Dialect: 'mysql';
      Tables: 'SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = <table>'),
    (Dialect: 'firebird';
      Tables: 'SELECT COUNT(*) FROM RDB$RELATIONS WHERE RDB$RELATION_NAME = <table>'),
    (Dialect: 'sqlite';
      Tables: 'SELECT (SELECT COUNT(*) FROM sqlite_master WHERE type IN (''table'', ''view'') AND name = <table> COLLATE NOCASE) + ' +
        '(SELECT COUNT(*) FROM sqlite_temp_master WHERE type IN (''table'', ''view'') AND name = <table> COLLATE NOCASE)'));

  { the same in a schema (<schema>). Only Oracle and PostgreSQL have to be asked }
  TablesOfSchema: array[0..1] of TNameQueries = (
    (Dialect: 'oracle';
      Tables: 'SELECT COUNT(*) FROM ALL_OBJECTS WHERE OWNER = <schema> AND OBJECT_NAME = <table> ' +
        'AND OBJECT_TYPE IN (''TABLE'', ''VIEW'', ''MATERIALIZED VIEW'', ''SYNONYM'')'),
    (Dialect: 'postgresql';
      Tables: 'SELECT COUNT(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace ' +
        'WHERE n.nspname = <schema> AND c.relname = <table> AND c.relkind IN (''r'', ''p'', ''v'', ''m'', ''f'')'));

type
  { how a server lists the columns of the primary key of a table, and those it numbers itself. <place> is Named when the
    name has a schema and Here when it has none }
  TKeyQueries = record
    Dialect, Key, Numbered, Named, Here: string;
  end;

const
  KeyQuestions: array[0..5] of TKeyQueries = (
    { <base>: the database the table is in; <object>: the table itself. A partitioned index lists a column that is not in
      the key with the ordinal 0 }
    (Dialect: 'mssql';
      Key: 'SELECT c.name FROM <base>sys.indexes i JOIN <base>sys.index_columns k ON k.object_id = i.object_id AND k.index_id = i.index_id ' +
        'JOIN <base>sys.columns c ON c.object_id = k.object_id AND c.column_id = k.column_id ' +
        'WHERE i.is_primary_key = 1 AND k.key_ordinal > 0 AND i.object_id = <object> ORDER BY k.key_ordinal';
      Numbered: 'SELECT c.name FROM <base>sys.columns c WHERE c.is_identity = 1 AND c.object_id = <object>'),
    { ALL_ and not USER_: the seconds of the first question are the server's, which parses its dictionary views once }
    (Dialect: 'oracle';
      Key: 'SELECT cc.COLUMN_NAME FROM ALL_CONSTRAINTS c JOIN ALL_CONS_COLUMNS cc ' +
        'ON cc.OWNER = c.OWNER AND cc.CONSTRAINT_NAME = c.CONSTRAINT_NAME ' +
        'WHERE c.CONSTRAINT_TYPE = ''P'' AND <place> AND c.TABLE_NAME = <table> ORDER BY cc.POSITION';
      { from 12c on }
      Numbered: 'SELECT c.COLUMN_NAME FROM ALL_TAB_IDENTITY_COLS c WHERE <place> AND c.TABLE_NAME = <table>';
      Named: 'c.OWNER = <schema>';
      Here: 'c.OWNER = SYS_CONTEXT(''USERENV'', ''CURRENT_SCHEMA'')'),
    { conkey and not indkey: an index lists the columns of INCLUDE too }
    (Dialect: 'postgresql';
      Key: 'SELECT a.attname FROM pg_catalog.pg_constraint k JOIN pg_catalog.pg_class c ON c.oid = k.conrelid ' +
        'JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace ' +
        'JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(k.conkey) ' +
        'WHERE k.contype = ''p'' AND <place> AND c.relname = <table> ORDER BY a.attnum';
      Numbered: 'SELECT a.attname FROM pg_catalog.pg_attribute a JOIN pg_catalog.pg_class c ON c.oid = a.attrelid ' +
        'JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace ' +
        'LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum ' +
        'WHERE a.attnum > 0 AND NOT a.attisdropped AND c.relkind IN (''r'', ''p'', ''f'') AND <place> AND c.relname = <table> ' +
        'AND (pg_catalog.pg_get_expr(d.adbin, d.adrelid) LIKE ''nextval(%'' OR ' +
        'pg_catalog.pg_get_serial_sequence(CAST(CAST(c.oid AS pg_catalog.regclass) AS text), CAST(a.attname AS text)) IS NOT NULL) ' +
        'ORDER BY a.attnum';
      Named: 'n.nspname = <schema>';
      Here: 'pg_catalog.pg_table_is_visible(c.oid)'),
    { COLUMN_KEY tells PRI of a unique index too, when there is no primary key }
    (Dialect: 'mysql';
      Key: 'SELECT k.COLUMN_NAME FROM information_schema.KEY_COLUMN_USAGE k WHERE k.CONSTRAINT_NAME = ''PRIMARY'' ' +
        'AND <place> AND k.TABLE_NAME = <table> ORDER BY k.ORDINAL_POSITION';
      Numbered: 'SELECT k.COLUMN_NAME FROM information_schema.COLUMNS k WHERE <place> AND k.TABLE_NAME = <table> ' +
        'AND k.EXTRA LIKE ''%auto_increment%''';
      Named: 'k.TABLE_SCHEMA = <schema>';
      Here: 'k.TABLE_SCHEMA = DATABASE()'),
    { no schemas: <place> has nothing to add. A trigger that takes a number from a generator cannot be told }
    (Dialect: 'firebird';
      Key: 'SELECT TRIM(s.RDB$FIELD_NAME) FROM RDB$RELATION_CONSTRAINTS c ' +
        'JOIN RDB$INDEX_SEGMENTS s ON s.RDB$INDEX_NAME = c.RDB$INDEX_NAME ' +
        'WHERE c.RDB$CONSTRAINT_TYPE = ''PRIMARY KEY'' AND <place> AND c.RDB$RELATION_NAME = <table> ORDER BY s.RDB$FIELD_POSITION';
      { from 3.0 on }
      Numbered: 'SELECT TRIM(c.RDB$FIELD_NAME) FROM RDB$RELATION_FIELDS c ' +
        'WHERE c.RDB$IDENTITY_TYPE IS NOT NULL AND <place> AND c.RDB$RELATION_NAME = <table>';
      Named: '1 = 1';
      Here: '1 = 1'),
    { only INTEGER, to the letter, is the number of the row }
    (Dialect: 'sqlite';
      Key: 'SELECT name FROM pragma_table_info(<place>) WHERE pk > 0 ORDER BY pk';
      Numbered: 'SELECT name FROM pragma_table_info(<place>) WHERE pk = 1 AND UPPER(type) = ''INTEGER'' ' +
        'AND (SELECT COUNT(*) FROM pragma_table_info(<place>) WHERE pk > 0) = 1';
      Named: '<table>, <schema>';
      Here: '<table>'));

{ a name as a literal. A quote is always doubled: MySQL takes \' for one only as long as NO_BACKSLASH_ESCAPES is off }
function NameLiteral(const ADialect: ISQLDialect; const AName: string): string;
begin
  { and not QuoteLiteral: that of SQL Server puts an N in front itself, which the questions have }
  Result := '''' + (if ADialect.DialectName = 'mysql' then AName.Replace('\', '\\') else AName).Replace('''', '''''') + '''';
end;

{ the names in the place of <table>, <schema>, <base> and <object>. A name may hold one of these itself: the question is
  cut first, then the names are put in }
function WithNames(const AQuestion: string; const ADialect: ISQLDialect; const AParts: TArray<string>): string;

  function Bracketed(const AName: string): string;
  begin
    Result := if AName = '' then '' else '[' + AName.Replace(']', ']]') + ']';
  end;

  function ObjectId(const AParts: TArray<string>): string;
  begin
    var Name := '';
    for var I := 0 to High(AParts) do
      Name := Name + (if I > 0 then '.' else '') + Bracketed(AParts[I]);
    Result := 'OBJECT_ID(N' + NameLiteral(ADialect, Name) + ')';
  end;

begin
  var Pieces := AQuestion.Split(['<']);
  Result := Pieces[0];
  for var I := 1 to High(Pieces) do
  begin
    var Close := Pieces[I].IndexOf('>');
    case Pieces[I].Substring(0, Close) of
      'table': Result := Result + NameLiteral(ADialect, AParts[High(AParts)]);
      'schema': Result := Result + NameLiteral(ADialect, AParts[High(AParts) - 1]);
      'base':
        if Length(AParts) = 3 then
          Result := Result + Bracketed(AParts[0]) + '.';
      { a name without a schema is looked for in the default schema, then in dbo }
      'object': Result := Result + (if Length(AParts) = 1 then 'COALESCE(' + ObjectId(AParts) + ', ' + ObjectId(['dbo', AParts[0]]) + ')'
          else ObjectId(AParts));
    end;
    Result := Result + Pieces[I].Substring(Close + 1);
  end;
end;

{ the text of a question about one table; '' when it is not known how to ask }
function QuestionOf(const AKnown: array of TNameQueries; const ADbms: string; const ADialect: ISQLDialect;
  const AParts: TArray<string>): string;
begin
  Result := '';
  for var Known in AKnown do
    if Known.Dialect = ADbms then
      Result := WithNames(Known.Tables, ADialect, AParts);
end;

class function TActualNames.DbmsOf(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect): string;
begin
  Result := ADialect.DialectName;
  if Result = 'sqlserver' then
    Exit('mssql');
  var Named: IDbmsName;
  if (Result <> 'generic') or not Supports(AConnection, IDbmsName, Named) then
    Exit;

  var Told := Named.DbmsName;
  if Told.StartsWith('Oracle') then
    Result := 'oracle'
  else
  if Told.StartsWith('PostgreSQL') then
    Result := 'postgresql'
  else
  if Told = 'Microsoft SQL Server' then
    Result := 'mssql'
  else
  if Told.StartsWith('Firebird') then
    Result := 'firebird';
end;

class function TActualNames.MostParts(const ADbms: string): Integer;
begin
  if ADbms = 'mssql' then
    Result := 4
  else
  if MatchStr(ADbms, ['postgresql', 'generic']) then
    Result := 3
  else
    Result := 2;
end;

class function TActualNames.Split(const AName, ADbms: string; out AParts: TArray<TNamePart>): Boolean;
begin
  Result := False;
  AParts := nil;
  var Position := 1;
  while True do
  begin
    while (Position <= Length(AName)) and (AName[Position] = ' ') do
      Inc(Position);

    var Part := Default(TNamePart);
    var Closer := #0;
    if Position <= Length(AName) then
      case AName[Position] of
        '"', '`': Closer := AName[Position];
        '[': Closer := ']';
      end;
    if Closer <> #0 then
    begin
      Part.IsQuoted := True;
      Inc(Position);
      while True do
      begin
        if Position > Length(AName) then
          Exit;
        if AName[Position] = Closer then
        begin
          if (Position = Length(AName)) or (AName[Position + 1] <> Closer) then
            Break;
          Inc(Position);
        end;
        Part.Text := Part.Text + AName[Position];
        Inc(Position);
      end;
      Inc(Position);
      while (Position <= Length(AName)) and (AName[Position] = ' ') do
        Inc(Position);
      if (Position <= Length(AName)) and (AName[Position] <> '.') then
        Exit;
      if Part.Text = '' then
        Exit;
    end
    else
    begin
      var First := Position;
      while (Position <= Length(AName)) and (AName[Position] <> '.') do
        Inc(Position);
      Part.Text := Copy(AName, First, Position - First).TrimRight;
    end;

    var IsLast := Position > Length(AName);
    { db..table is the table of the default schema in db }
    if (Part.Text = '') and (IsLast or (AParts = nil) or (ADbms <> 'mssql')) then
      Exit;
    AParts := AParts + [Part];
    if IsLast then
      Exit(Length(AParts) <= MostParts(ADbms));
    Inc(Position);
  end;
end;

class function TActualNames.Fold(const AName, ADbms: string): string;
begin
  if (AName = '') or not MatchStr(ADbms, ['oracle', 'postgresql', 'firebird']) then
    Exit(AName);
  for var I := 1 to Length(AName) do
    if not (CharInSet(AName[I], ['A'..'Z', 'a'..'z', '_']) or (AName[I] > #127) or
      ((I > 1) and CharInSet(AName[I], ['0'..'9', '$', '#']))) then
      Exit(AName);
  Result := if ADbms = 'postgresql' then LowerCase(AName) else UpperCase(AName);
end;

class function TActualNames.Exists(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect; const ADbms: string;
  const AParts: TArray<string>): Boolean;
begin
  var Question := if Length(AParts) = 1 then QuestionOf(NamedTables, ADbms, ADialect, AParts)
    else QuestionOf(TablesOfSchema, ADbms, ADialect, AParts);
  if Question = '' then
  begin
    { a DBMS behind ODBC whose dictionary is not known (the text driver has tables such as goods.csv) }
    var Tried := autofree AConnection.QueryResult('SELECT * FROM ' + Reference(ADialect, AParts) + ' WHERE 1 = 0');
    Exit((Tried <> nil) and Tried.Success);
  end;

  var Answer := autofree AConnection.QueryResult(Question);
  if (Answer = nil) or not Answer.Success then
    raise EDatabaseError.Create(if Answer <> nil then Answer.ErrorMessage else string.Join('.', AParts));
  Result := (Answer.RowCount > 0) and (Answer.Rows[0][0] <> '0');
end;

class function TActualNames.Stored(const AConnection: IDatabaseConnection; const ADialect: ISQLDialect;
  const AName: string): TArray<string>;
begin
  var Dbms := DbmsOf(AConnection, ADialect);
  var Parts: TArray<TNamePart>;
  if not Split(AName, Dbms, Parts) then
    Exit([AName]);

  var IsQuoted := False;
  { bit I: part I may be another name than the written one }
  var Folds := 0;
  Result := nil;
  for var I := 0 to High(Parts) do
  begin
    var Written := Parts[I].Text;
    IsQuoted := IsQuoted or Parts[I].IsQuoted;
    var Read := if Parts[I].IsQuoted then Written else Fold(Written, Dbms);
    Result := Result + [Read];
    { a database before the schema is not looked up }
    if (Read <> Written) and (I >= Length(Parts) - 2) then
      Folds := Folds or (1 shl I);
  end;

  if (Length(Parts) > 1) and not IsQuoted and Exists(AConnection, ADialect, Dbms, [AName]) then
    Exit([AName]);

  { as written first, then with the schema folded, then with the table folded; both folded needs no question }
  for var Mask := 0 to Folds - 1 do
  begin
    if Mask and not Folds <> 0 then
      Continue;
    var Names := Copy(Result);
    for var I := 0 to High(Parts) do
      if (Folds and not Mask) and (1 shl I) <> 0 then
        Names[I] := Parts[I].Text;
    if Exists(AConnection, ADialect, Dbms, Names) then
      Exit(Names);
  end;
end;

class function TActualNames.Reference(const ADialect: ISQLDialect; const AParts: TArray<string>): string;
begin
  Result := '';
  for var I := 0 to High(AParts) do
    Result := Result + (if I > 0 then '.' else '') + (if AParts[I] = '' then '' else ADialect.QuoteIdentifier(AParts[I]));
end;

class function TActualNames.ColumnsOf(const AProvider: IDatabaseProvider; const AParts: TArray<string>; AIsKey: Boolean;
  out ANames: TArray<string>): Boolean;
begin
  ANames := nil;
  var Dbms := DbmsOf(AProvider.Connection, AProvider.Dialect);
  var Parts := Copy(AParts);
  if (Dbms = 'mssql') and (Length(Parts) = 1) and Parts[0].StartsWith('#') then
    Parts := ['tempdb', '', Parts[0]];

  for var Known in KeyQuestions do
  begin
    if Known.Dialect <> Dbms then
      Continue;
    { a table of a linked server }
    if Length(Parts) > 3 then
      Exit(False);

    var Question := (if AIsKey then Known.Key else Known.Numbered).Replace('<place>', if Length(Parts) > 1 then Known.Named else Known.Here);
    var Answer := autofree AProvider.Connection.QueryResult(WithNames(Question, AProvider.Dialect, Parts));
    if (Answer = nil) or not Answer.Success then
      raise EDatabaseError.Create(if Answer <> nil then Answer.ErrorMessage else string.Join('.', AParts));
    for var Row in Answer.Rows do
      ANames := ANames + [Row[0]];
    Exit(True);
  end;

  { a DBMS behind ODBC: what its driver tells }
  Result := Length(Parts) = 1;
  if not Result then
    Exit;
  AProvider.SendCommand('invalidate_schema_cache');
  for var Info in AProvider.GetColumns(Parts[0]) do
    if if AIsKey then Info.PK > 0 else Info.AutoIncrement then
      ANames := ANames + [Info.Name];
end;

class function TActualNames.PrimaryKey(const AProvider: IDatabaseProvider; const AParts: TArray<string>): TArray<string>;
begin
  ColumnsOf(AProvider, AParts, True, Result);
end;

class function TActualNames.NumberedColumns(const AProvider: IDatabaseProvider; const AParts: TArray<string>;
  out ANames: TArray<string>): Boolean;
begin
  Result := ColumnsOf(AProvider, AParts, False, ANames);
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

class function TActualNames.Locate(const AProvider: IDatabaseProvider; const AName: string): TArray<string>;
begin
  var Parts: TArray<TNamePart>;
  var IsSplit := Split(AName, DbmsOf(AProvider.Connection, AProvider.Dialect), Parts);
  if IsSplit and (Length(Parts) = 1) and Parts[0].IsQuoted then
    Exit([Parts[0].Text]);
  var IsQuoted := False;
  for var Part in Parts do
    IsQuoted := IsQuoted or Part.IsQuoted;
  if not IsQuoted then
  begin
    var Found := FindTable(AProvider, AName);
    if Found <> '' then
      Exit([Found]);
  end;
  if IsSplit and (Length(Parts) > 1) then
    Exit(Stored(AProvider.Connection, AProvider.Dialect, AName));
  Result := [Folded(AProvider, AName)];
end;

class function TActualNames.KnownColumns(const AProvider: IDatabaseProvider; const AParts: TArray<string>): TArray<string>;
begin
  if Length(AParts) = 1 then
    Exit(KnownColumns(AProvider, AParts[0]));
  Result := nil;
  var Answer := autofree AProvider.Connection.QueryResult('SELECT * FROM ' + Reference(AProvider.Dialect, AParts) + ' WHERE 1 = 0');
  if (Answer <> nil) and Answer.Success then
    for var Column in Answer.Columns do
      Result := Result + [Column.Name];
end;

class function TActualNames.Folded(const AProvider: IDatabaseProvider; const AName: string): string;
begin
  Result := if MatchText(AProvider.Dialect.DialectName, ['oracle', 'firebird']) then AnsiUpperCase(AName) else AName;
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
