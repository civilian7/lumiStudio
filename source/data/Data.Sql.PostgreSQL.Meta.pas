/// <summary>
///   Collection of PostgreSQL metadata SQL (moved from lumipgsql_meta.cpp).
///   The metadata SQL is kept outside the native boundary so that PG/Supabase version differences can be handled
///   with dcc64 alone. All SQL binds the `$1` positional parameter with LumiPgsql_BindText.
/// </summary>
unit Data.Sql.PostgreSQL.Meta;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.PostgreSQL.Api;
{$ENDREGION}

type
  /// <summary>
  ///   One cell of a metadata query result — distinguishes NULL from an empty string.
  /// </summary>
  TMetaCell = record
    Value: string;
    IsNull: Boolean;
  end;

  /// <summary>
  ///   A row is an array of cells
  /// </summary>
  TMetaRow = TArray<TMetaCell>;

/// <summary>
///   Executes SQL on the worker handle with prepare/bind/step and returns an array of rows.
///   If it fails, even while reading rows, raises <c>EDatabaseError</c>.
/// </summary>
/// <param name="AHandle">
///   PG handle (usually worker)
/// </param>
/// <param name="ASQL">
///   SELECT with $1.. positional parameters
/// </param>
/// <param name="AParams">
///   Text parameters to bind in order from $1
/// </param>
function ExecMetaSQL(AHandle: HPgDB; const ASQL: string;
  const AParams: array of string): TArray<TMetaRow>;

{ ---- 7 nav record builders — 1:1 replacements of the former LumiPgsql_GetXxx ---- }

/// <summary>Returns the names and kinds of the ordinary, partitioned and foreign tables and the views and
/// materialized views of the current schema, in name order.</summary>
function FetchTables(AHandle: HPgDB): TArray<TNavTableInfo>;
/// <summary>Returns the columns of the given table in the current schema in definition order, including primary
/// key status, default value, auto-increment status and generated column status.</summary>
function FetchColumns(AHandle: HPgDB; const ATable: string): TArray<TNavColumnInfo>;
/// <summary>Returns the indexes of the given table in the current schema in name order. Excludes the primary key
/// index, and includes uniqueness and column names.</summary>
function FetchIndexes(AHandle: HPgDB; const ATable: string): TArray<TNavIndexInfo>;
/// <summary>Returns the foreign key columns, referenced table and columns, and update and delete rules of the
/// given table in the current schema.</summary>
/// <remarks>Warning: in a composite foreign key, every referenced column is paired with each source column, which
/// may differ from the actual column correspondence.</remarks>
function FetchForeignKeys(AHandle: HPgDB; const ATable: string): TArray<TNavForeignKeyInfo>;
/// <summary>Returns the trigger names of the given table in the current schema in name order.</summary>
/// <param name="ATable">Table name. If an empty string, returns a list with duplicate names removed from the whole
/// current schema.</param>
function FetchTriggers(AHandle: HPgDB; const ATable: string): TArray<TNavTriggerInfo>;
/// <summary>SQL that creates a table, view or materialized view of the current schema. A table goes up to columns
/// and primary key.</summary>
/// <returns>
///   An empty string for a name that does not exist. A table that cannot be recreated with this one statement
///   (one that inherits, a partition, a foreign table, a table of a composite type) also gives an empty string.
/// </returns>
/// <remarks>Warning: the types, functions and sequences that default values and columns use must exist where it is
/// created. The sequence of a serial is created along with it.</remarks>
function FetchTableSQL(AHandle: HPgDB; const ATable: string): string;
/// <summary>Returns the column attributes, primary key, single-column unique index status, foreign keys and CHECK
/// expressions of the given table in the current schema.</summary>
/// <returns>If the columns cannot be queried, returns a default record with an empty Name.</returns>
/// <remarks>Warning: if there are several foreign key query results for one column, only the reference information
/// of the last row remains.</remarks>
function FetchTableInfo(AHandle: HPgDB; const ATable: string): TNavTableDetail;

implementation

{$REGION 'uses'}
uses
  System.Utils;
{$ENDREGION}

{ ---- 메타 SQL — lumipgsql_meta.cpp 의 SQL 을 그대로 이관 ----
  current_schema() 기준 (search_path 따름). Supabase 다중 스키마 지원은
  Phase 2 에서 SET search_path / 동적 스키마로 확장 예정. }

{ The columns of an index are read by their place: those after the key columns are only carried (INCLUDE). Before PostgreSQL 11
  pg_index has no indnkeyatts, and all columns are of the key. }

const
  SQL_TABLES = '''
    SELECT c.relname,
           CASE c.relkind
             WHEN 'r' THEN 'table'
             WHEN 'p' THEN 'partitioned'
             WHEN 'v' THEN 'view'
             WHEN 'm' THEN 'mview'
             WHEN 'f' THEN 'foreign'
             ELSE 'table' END AS type
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = current_schema()
       AND c.relkind IN ('r','p','v','m','f')
     ORDER BY c.relname
    ''';

  SQL_PK_COLUMNS = '''
    SELECT a.attname, NOT i.indimmediate AS is_deferrable
      FROM pg_index i
     CROSS JOIN LATERAL unnest(i.indkey) WITH ORDINALITY AS k(attnum, place)
      JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = k.attnum
     WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace =
           (SELECT oid FROM pg_namespace WHERE nspname = current_schema()))
       AND i.indisprimary
       AND k.place <= COALESCE((to_jsonb(i) ->> 'indnkeyatts')::int, i.indnatts)
     ORDER BY k.place
    ''';

  SQL_COLUMNS = '''
    SELECT column_name, data_type, is_nullable, column_default,
           ordinal_position, is_identity, generation_expression
      FROM information_schema.columns
     WHERE table_schema = current_schema() AND table_name = $1
     ORDER BY ordinal_position
    ''';

  SQL_INDEXES = '''
    SELECT i.relname AS index_name,
           ix.indisunique,
           array_to_string(ARRAY(SELECT a.attname
              FROM unnest(ix.indkey) WITH ORDINALITY AS k(attnum, place)
              JOIN pg_attribute a ON a.attrelid = ix.indrelid AND a.attnum = k.attnum
             WHERE k.place <= COALESCE((to_jsonb(ix) ->> 'indnkeyatts')::int, ix.indnatts)
             ORDER BY k.place), ',') AS columns,
           (ix.indpred IS NOT NULL OR ix.indexprs IS NOT NULL OR NOT ix.indisvalid OR NOT ix.indimmediate) AS is_partial
      FROM pg_index ix
      JOIN pg_class t ON t.oid = ix.indrelid
      JOIN pg_class i ON i.oid = ix.indexrelid
      JOIN pg_namespace n ON n.oid = t.relnamespace
     WHERE n.nspname = current_schema() AND t.relname = $1
       AND NOT ix.indisprimary
     ORDER BY i.relname
    ''';

  { from pg_constraint: a constraint's name is unique in its table only, and information_schema joins by the name }
  SQL_FOREIGN_KEYS = '''
    SELECT a.attname, rt.relname AS ref_table, ra.attname AS ref_column,
           CASE c.confupdtype WHEN 'c' THEN 'CASCADE' WHEN 'n' THEN 'SET NULL' WHEN 'd' THEN 'SET DEFAULT'
             WHEN 'r' THEN 'RESTRICT' ELSE 'NO ACTION' END AS update_rule,
           CASE c.confdeltype WHEN 'c' THEN 'CASCADE' WHEN 'n' THEN 'SET NULL' WHEN 'd' THEN 'SET DEFAULT'
             WHEN 'r' THEN 'RESTRICT' ELSE 'NO ACTION' END AS delete_rule
      FROM pg_constraint c
      JOIN pg_class t ON t.oid = c.conrelid
      JOIN pg_namespace n ON n.oid = t.relnamespace
      JOIN pg_class rt ON rt.oid = c.confrelid
     CROSS JOIN LATERAL unnest(c.conkey, c.confkey) WITH ORDINALITY AS k(attnum, refnum, place)
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.attnum
      JOIN pg_attribute ra ON ra.attrelid = c.confrelid AND ra.attnum = k.refnum
     WHERE c.contype = 'f' AND n.nspname = current_schema() AND t.relname = $1
     ORDER BY c.conname, k.place
    ''';

  { 트리거 SQL — cpp 원본은 'public' 하드코딩이었으나 current_schema() 로 통일.
    search_path 가 다른 스키마를 가리키면 해당 스키마의 트리거를 보여준다. }
  SQL_TRIGGERS_BY_TABLE = '''
    SELECT trigger_name
      FROM information_schema.triggers
     WHERE trigger_schema = current_schema() AND event_object_table = $1
     ORDER BY trigger_name
    ''';

  SQL_TRIGGERS_ALL = '''
    SELECT DISTINCT trigger_name
      FROM information_schema.triggers
     WHERE trigger_schema = current_schema()
     ORDER BY trigger_name
    ''';

  { hangs on another: it inherits, is a partition, or is of a composite type }
  SQL_DDL_RELATION = '''
    SELECT c.relkind, c.relpersistence, array_to_string(c.reloptions, ', '),
           CASE WHEN c.relkind IN ('v', 'm') THEN pg_get_viewdef(c.oid) END,
           c.reloftype <> 0 OR EXISTS (SELECT 1 FROM pg_inherits i WHERE i.inhrelid = c.oid) AS hangs
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = current_schema() AND c.relname = $1
       AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
    ''';

  { What only a newer server has is read as JSON (attgenerated, attidentity), or from information_schema, whose columns are null in
    an older one. The last column: the default is the sequence of a serial, with nothing set in it. }
  SQL_DDL_COLUMNS = '''
    SELECT a.attname, format_type(a.atttypid, a.atttypmod), a.attnotnull, pg_get_expr(d.adbin, d.adrelid),
           to_jsonb(a) ->> 'attgenerated', to_jsonb(a) ->> 'attidentity',
           i.identity_start, i.identity_increment, i.identity_minimum, i.identity_maximum, i.identity_cycle,
           CASE WHEN a.attcollation <> t.typcollation THEN
             (SELECT quote_ident(cn.nspname) || '.' || quote_ident(co.collname)
                FROM pg_collation co
                JOIN pg_namespace cn ON cn.oid = co.collnamespace
               WHERE co.oid = a.attcollation) END,
           COALESCE(pg_get_expr(d.adbin, d.adrelid) =
             'nextval(' || quote_literal(sq.name::regclass::text) || '::regclass)'
             AND EXISTS (SELECT 1 FROM information_schema.sequences s
                          WHERE quote_ident(s.sequence_schema) || '.' || quote_ident(s.sequence_name) = sq.name
                            AND s.start_value::text = '1' AND s.increment::text = '1' AND s.minimum_value::text = '1'
                            AND s.cycle_option::text = 'NO'), false) AS is_serial
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
      JOIN pg_type t ON t.oid = a.atttypid
      LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
      LEFT JOIN information_schema.columns i ON i.table_schema::text = n.nspname::text
           AND i.table_name::text = c.relname::text AND i.column_name::text = a.attname::text
     CROSS JOIN LATERAL (SELECT pg_get_serial_sequence(quote_ident(n.nspname) || '.' || quote_ident(c.relname),
           a.attname::text) AS name) sq
     WHERE n.nspname = current_schema() AND c.relname = $1 AND c.relkind IN ('r', 'p')
     ORDER BY a.attnum
    ''';

  SQL_DDL_PK = '''
    SELECT quote_ident(k.conname), pg_get_constraintdef(k.oid)
      FROM pg_constraint k
      JOIN pg_class c ON c.oid = k.conrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = current_schema() AND c.relname = $1 AND k.contype = 'p'
    ''';

  { PostgreSQL 10 and later: an older one has neither the function nor a table of this kind }
  SQL_DDL_PARTITION_KEY = '''
    SELECT pg_get_partkeydef(c.oid)
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = current_schema() AND c.relname = $1
    ''';

  SQL_TABLE_INFO_COLUMNS = '''
    SELECT c.column_name, c.data_type, c.is_nullable, c.column_default,
           c.ordinal_position, c.is_identity, c.generation_expression,
           c.character_maximum_length, c.collation_name
      FROM information_schema.columns c
     WHERE c.table_schema = current_schema() AND c.table_name = $1
     ORDER BY c.ordinal_position
    ''';

  SQL_TABLE_INFO_UNIQUE = '''
    SELECT a.attname
      FROM pg_index i
      JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
     WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace =
           (SELECT oid FROM pg_namespace WHERE nspname = current_schema()))
       AND i.indisunique AND NOT i.indisprimary
       AND array_length(i.indkey, 1) = 1
    ''';

  SQL_TABLE_INFO_CHECKS = '''
    SELECT cc.check_clause
      FROM information_schema.table_constraints tc
      JOIN information_schema.check_constraints cc
        ON cc.constraint_schema = tc.constraint_schema
       AND cc.constraint_name = tc.constraint_name
     WHERE tc.table_schema = current_schema() AND tc.table_name = $1
       AND tc.constraint_type = 'CHECK'
       AND tc.constraint_name NOT LIKE '%_not_null'
    ''';

{ ---- 셀 안전 접근 헬퍼 ---- }

function Cell(const ARow: TMetaRow; AIdx: Integer): string; inline;
begin
  if (AIdx >= 0) and (AIdx < Length(ARow)) then
    Result := ARow[AIdx].Value
  else
    Result := '';
end;

// PostgreSQL 식별자 인용 — 내부 큰따옴표를 두 배("")로 이스케이프 후 감싼다.
// DDL 문자열은 화면 표시/복사용으로 조립되므로 식별자에 " 가 포함돼도 구문이 깨지지 않게 한다.
function QuoteIdent(const AName: string): string; inline;
begin
  Result := '"' + StringReplace(AName, '"', '""', [rfReplaceAll]) + '"';
end;

{ ---- ExecMetaSQL ---- }

function ExecMetaSQL(AHandle: HPgDB; const ASQL: string;
  const AParams: array of string): TArray<TMetaRow>;
var
  LStmt: HPgStmt;
  LRC: Integer;
  LColCount: Integer;
  LRows: TList<TMetaRow>;
begin
  Result := nil;
  if AHandle = nil then
    Exit;

  LRC := LumiPgsql_Prepare(AHandle, PWideChar(ASQL), LStmt);
  if LRC <> LumiPgsql_OK then
    raise MetaError(LumiPgsql_GetErrorMessage(AHandle));

  try
    for var I := 0 to High(AParams) do
    begin
      LRC := LumiPgsql_BindText(LStmt, I + 1, PWideChar(AParams[I]));
      if LRC <> LumiPgsql_OK then
        raise MetaError(LumiPgsql_GetErrorMessage(AHandle));
    end;

    LRows := TList<TMetaRow>.Create;
    try
      while True do
      begin
        LRC := LumiPgsql_Step(LStmt);
        if LRC = LumiPgsql_DONE then
          Break;

        if LRC <> LumiPgsql_ROW then
          raise MetaError(LumiPgsql_GetErrorMessage(AHandle));

        // 주의: 컬럼 수는 Step 뒤에 읽는다 — $N 파라미터 문장은 네이티브가 첫 Step 에서야 실행해
        //   그 전엔 0 이다(앞에서 읽으면 행마다 빈 배열이 되어 Cell 이 전부 '' 가 된다).
        LColCount := LumiPgsql_ColumnCount(LStmt);
        if LColCount < 0 then
          raise MetaError(LumiPgsql_GetErrorMessage(AHandle));

        var LRow: TMetaRow;
        SetLength(LRow, LColCount);
        for var C := 0 to LColCount - 1 do
        begin
          if LumiPgsql_ColumnIsNull(LStmt, C) <> 0 then
          begin
            LRow[C].IsNull := True;
            LRow[C].Value := '';
          end
          else
          begin
            LRow[C].IsNull := False;
            var LText := LumiPgsql_ColumnText(LStmt, C);
            if LText <> nil then
              LRow[C].Value := string(LText)
            else
              LRow[C].Value := '';
          end;
        end;
        LRows.Add(LRow);
      end;

      Result := LRows.ToArray;
    finally
      LRows.Free;
    end;
  finally
    LumiPgsql_Finalize(LStmt);
  end;
end;

{ ---- Fetch 함수들 — lumipgsql_meta.cpp 의 MetaGetXxx 결과 매핑을 그대로 이관 ---- }

function FetchTables(AHandle: HPgDB): TArray<TNavTableInfo>;
var
  LRows: TArray<TMetaRow>;
begin
  LRows := ExecMetaSQL(AHandle, SQL_TABLES, []);
  SetLength(Result, Length(LRows));
  for var I := 0 to High(LRows) do
  begin
    Result[I].Name := Cell(LRows[I], 0);
    var LType := Cell(LRows[I], 1);
    if LType = '' then
      LType := 'table';
    Result[I].TableType := LType;
  end;
end;

function FetchColumns(AHandle: HPgDB; const ATable: string): TArray<TNavColumnInfo>;
var
  LPKRows: TArray<TMetaRow>;
  LRows: TArray<TMetaRow>;
  LPKSet: TArray<string>;
begin
  LPKRows := ExecMetaSQL(AHandle, SQL_PK_COLUMNS, [ATable]);
  SetLength(LPKSet, Length(LPKRows));
  var LDeferrable := False;
  for var I := 0 to High(LPKRows) do
  begin
    LPKSet[I] := Cell(LPKRows[I], 0);
    LDeferrable := SameText(Cell(LPKRows[I], 1), 't');
  end;

  LRows := ExecMetaSQL(AHandle, SQL_COLUMNS, [ATable]);
  SetLength(Result, Length(LRows));
  for var I := 0 to High(LRows) do
  begin
    var LName    := Cell(LRows[I], 0);
    var LType    := Cell(LRows[I], 1);
    var LNullStr := Cell(LRows[I], 2);
    var LDefault := Cell(LRows[I], 3);
    var LIsIdent := Cell(LRows[I], 5);
    var LGenExpr := Cell(LRows[I], 6);

    Result[I].Name := LName;
    Result[I].ColType := LType;
    Result[I].NotNull := SameText(LNullStr, 'NO');

    Result[I].PK := 0;
    for var P := 0 to High(LPKSet) do
      if LPKSet[P] = LName then
      begin
        Result[I].PK := 1;
        Result[I].PKDeferrable := LDeferrable;
        Break;
      end;

    Result[I].HasDefault := LDefault <> '';
    if Result[I].HasDefault then
      Result[I].DefaultValue := LDefault;

    Result[I].AutoIncrement := SameText(LIsIdent, 'YES') or
      LDefault.Contains('nextval');

    if LGenExpr <> '' then
      Result[I].Generated := 2  { STORED — PG 는 STORED 만 지원 }
    else
      Result[I].Generated := 0;
  end;
end;

function FetchIndexes(AHandle: HPgDB; const ATable: string): TArray<TNavIndexInfo>;
var
  LRows: TArray<TMetaRow>;
begin
  LRows := ExecMetaSQL(AHandle, SQL_INDEXES, [ATable]);
  SetLength(Result, Length(LRows));
  for var I := 0 to High(LRows) do
  begin
    Result[I].Name := Cell(LRows[I], 0);
    Result[I].IsUnique := SameText(Cell(LRows[I], 1), 't');
    Result[I].IsPartial := SameText(Cell(LRows[I], 3), 't');

    var LColsStr := Cell(LRows[I], 2);
    if LColsStr <> '' then
      Result[I].Columns := LColsStr.Split([','])
    else
      Result[I].Columns := nil;
  end;
end;

function FetchForeignKeys(AHandle: HPgDB; const ATable: string): TArray<TNavForeignKeyInfo>;
var
  LRows: TArray<TMetaRow>;
begin
  LRows := ExecMetaSQL(AHandle, SQL_FOREIGN_KEYS, [ATable]);
  SetLength(Result, Length(LRows));
  for var I := 0 to High(LRows) do
  begin
    Result[I].FromColumn := Cell(LRows[I], 0);
    Result[I].ToTable    := Cell(LRows[I], 1);
    Result[I].ToColumn   := Cell(LRows[I], 2);
    Result[I].OnUpdate   := Cell(LRows[I], 3);
    Result[I].OnDelete   := Cell(LRows[I], 4);
  end;
end;

function FetchTriggers(AHandle: HPgDB; const ATable: string): TArray<TNavTriggerInfo>;
var
  LRows: TArray<TMetaRow>;
begin
  if ATable <> '' then
    LRows := ExecMetaSQL(AHandle, SQL_TRIGGERS_BY_TABLE, [ATable])
  else
    LRows := ExecMetaSQL(AHandle, SQL_TRIGGERS_ALL, []);

  SetLength(Result, Length(LRows));
  for var I := 0 to High(LRows) do
    Result[I].Name := Cell(LRows[I], 0);
end;

{ one column of a CREATE TABLE, '' when its definition cannot be written }
function ColumnSQL(const AColumn: TMetaRow): string;
begin
  var DataType := Cell(AColumn, 1);
  var IsNotNull := SameText(Cell(AColumn, 2), 't');
  var Expression := Cell(AColumn, 3);
  var Generated := Cell(AColumn, 4);
  var Identity := Cell(AColumn, 5);

  { the sequence of a serial goes with its table: a default that names it would fail elsewhere }
  if IsNotNull and SameText(Cell(AColumn, 12), 't') then
    case DataType of
      'smallint': Exit(QuoteIdent(Cell(AColumn, 0)) + ' smallserial NOT NULL');
      'integer': Exit(QuoteIdent(Cell(AColumn, 0)) + ' serial NOT NULL');
      'bigint': Exit(QuoteIdent(Cell(AColumn, 0)) + ' bigserial NOT NULL');
    end;

  Result := QuoteIdent(Cell(AColumn, 0)) + ' ' + DataType;
  if Cell(AColumn, 11) <> '' then
    Result := Result + ' COLLATE ' + Cell(AColumn, 11);

  if Generated <> '' then
    case Generated of
      's': Result := Result + ' GENERATED ALWAYS AS (' + Expression + ') STORED';
      'v': Result := Result + ' GENERATED ALWAYS AS (' + Expression + ') VIRTUAL';
    else
      Exit('');
    end
  else
  if Identity <> '' then
  begin
    { the start is told to those only who may use the table }
    if Cell(AColumn, 6) = '' then
      Exit('');
    Result := Result + Format(' GENERATED %s AS IDENTITY (START WITH %s INCREMENT BY %s MINVALUE %s MAXVALUE %s%s)',
      [if Identity = 'a' then 'ALWAYS' else 'BY DEFAULT', Cell(AColumn, 6), Cell(AColumn, 7), Cell(AColumn, 8), Cell(AColumn, 9),
       if SameText(Cell(AColumn, 10), 'YES') then ' CYCLE' else '']);
  end
  else
  if Expression <> '' then
    Result := Result + ' DEFAULT ' + Expression;

  if IsNotNull then
    Result := Result + ' NOT NULL';
end;

function FetchTableSQL(AHandle: HPgDB; const ATable: string): string;
begin
  var Relation := ExecMetaSQL(AHandle, SQL_DDL_RELATION, [ATable]);
  if Length(Relation) <> 1 then
    Exit('');

  var Kind := Cell(Relation[0], 0);
  var Options := Cell(Relation[0], 2);
  if Options <> '' then
    Options := ' WITH (' + Options + ')';
  var ViewText := Cell(Relation[0], 3);
  if (Kind = 'v') or (Kind = 'm') then
    Exit(if ViewText = '' then '' else (if Kind = 'v' then 'CREATE OR REPLACE VIEW ' else 'CREATE MATERIALIZED VIEW ') +
      QuoteIdent(ATable) + Options + ' AS' + sLineBreak + ViewText);

  { A table that inherits, a partition, one of a composite type and a foreign one: the statement below would make a table of its
    own of them. }
  if (Kind = 'f') or SameText(Cell(Relation[0], 4), 't') then
    Exit('');

  Result := (if Cell(Relation[0], 1) = 'u' then 'CREATE UNLOGGED TABLE ' else 'CREATE TABLE ') + QuoteIdent(ATable) + ' (' + sLineBreak;
  var Separator := '  ';
  for var Column in ExecMetaSQL(AHandle, SQL_DDL_COLUMNS, [ATable]) do
  begin
    var Definition := ColumnSQL(Column);
    if Definition = '' then
      Exit('');
    Result := Result + Separator + Definition;
    Separator := ',' + sLineBreak + '  ';
  end;
  for var Key in ExecMetaSQL(AHandle, SQL_DDL_PK, [ATable]) do
    Result := Result + Separator + 'CONSTRAINT ' + Cell(Key, 0) + ' ' + Cell(Key, 1);
  Result := Result + sLineBreak + ')';

  if Kind = 'p' then
  begin
    var PartitionKey := ExecMetaSQL(AHandle, SQL_DDL_PARTITION_KEY, [ATable]);
    if (Length(PartitionKey) <> 1) or (Cell(PartitionKey[0], 0) = '') then
      Exit('');
    Result := Result + ' PARTITION BY ' + Cell(PartitionKey[0], 0);
  end;
  Result := Result + Options + ';';
end;

function FetchTableInfo(AHandle: HPgDB; const ATable: string): TNavTableDetail;
var
  LColRows: TArray<TMetaRow>;
  LPKRows: TArray<TMetaRow>;
  LFKRows: TArray<TMetaRow>;
  LUniRows: TArray<TMetaRow>;
  LChkRows: TArray<TMetaRow>;
  LPKSet: TArray<string>;
  LUniqueSet: TArray<string>;
  LFKMap: TDictionary<string, TMetaRow>;
begin
  Result := Default(TNavTableDetail);

  LColRows := ExecMetaSQL(AHandle, SQL_TABLE_INFO_COLUMNS, [ATable]);
  if Length(LColRows) = 0 then
    Exit;  { Name 도 비워두어 호출자가 "찾을 수 없음" 으로 처리 }

  Result.Name := ATable;
  Result.WithoutRowId := False;
  Result.IsStrict := False;

  { PK }
  LPKRows := ExecMetaSQL(AHandle, SQL_PK_COLUMNS, [ATable]);
  SetLength(LPKSet, Length(LPKRows));
  for var I := 0 to High(LPKRows) do
    LPKSet[I] := Cell(LPKRows[I], 0);

  { Unique (single-column) }
  LUniRows := ExecMetaSQL(AHandle, SQL_TABLE_INFO_UNIQUE, [ATable]);
  SetLength(LUniqueSet, Length(LUniRows));
  for var I := 0 to High(LUniRows) do
    LUniqueSet[I] := Cell(LUniRows[I], 0);

  { FK 조회 — from-column 키워드로 빠른 매칭 }
  LFKRows := ExecMetaSQL(AHandle, SQL_FOREIGN_KEYS, [ATable]);
  LFKMap := TDictionary<string, TMetaRow>.Create;
  try
    for var R in LFKRows do
      LFKMap.AddOrSetValue(Cell(R, 0), R);

    { Check 제약 (NOT NULL 자동 생성 제약은 제외) }
    LChkRows := ExecMetaSQL(AHandle, SQL_TABLE_INFO_CHECKS, [ATable]);

    SetLength(Result.Columns, Length(LColRows));
    for var I := 0 to High(LColRows) do
    begin
      var LName    := Cell(LColRows[I], 0);
      var LType    := Cell(LColRows[I], 1);
      var LNullStr := Cell(LColRows[I], 2);
      var LDefault := Cell(LColRows[I], 3);
      var LGenExpr := Cell(LColRows[I], 6);
      var LColl    := Cell(LColRows[I], 8);

      var LCol: TNavColumnDetail := Default(TNavColumnDetail);
      LCol.Cid := I;
      LCol.Name := LName;
      LCol.ColType := LType;
      LCol.NotNull := SameText(LNullStr, 'NO');

      LCol.PK := 0;
      for var P := 0 to High(LPKSet) do
        if LPKSet[P] = LName then
        begin
          LCol.PK := 1;
          Break;
        end;

      LCol.IsUnique := False;
      for var U := 0 to High(LUniqueSet) do
        if LUniqueSet[U] = LName then
        begin
          LCol.IsUnique := True;
          Break;
        end;

      LCol.HasDefault := LDefault <> '';
      if LCol.HasDefault then
        LCol.DefaultValue := LDefault;

      var LFKRow: TMetaRow;
      if LFKMap.TryGetValue(LName, LFKRow) then
      begin
        LCol.FKTable    := Cell(LFKRow, 1);
        LCol.FKColumn   := Cell(LFKRow, 2);
        LCol.FKOnUpdate := Cell(LFKRow, 3);
        LCol.FKOnDelete := Cell(LFKRow, 4);
      end;

      if LColl <> '' then
        LCol.Collation := LColl;

      if LGenExpr <> '' then
        LCol.Generated := 2
      else
        LCol.Generated := 0;

      Result.Columns[I] := LCol;
    end;
  finally
    LFKMap.Free;
  end;

  { 테이블 레벨 체크 }
  if Length(LChkRows) > 0 then
  begin
    SetLength(Result.TableChecks, Length(LChkRows));
    for var I := 0 to High(LChkRows) do
      Result.TableChecks[I] := Cell(LChkRows[I], 0);
  end;
end;

end.
