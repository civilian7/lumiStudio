/// <summary>
///   PostgreSQL 메타데이터 SQL 모음 (lumipgsql_meta.cpp 에서 이관).
///   메타 SQL 을 native 경계 밖에 두어 PG/Supabase 버전 차이 대응을 dcc64 만으로
///   가능하게 한다. 모든 SQL 은 `$1` 위치 파라미터를 LumiPgsql_BindText 로 바인딩.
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
  ///   메타 쿼리 결과 한 셀 — NULL 과 빈 문자열을 구분한다.
  /// </summary>
  TMetaCell = record
    Value: string;
    IsNull: Boolean;
  end;

  /// <summary>
  ///   한 행은 셀 배열
  /// </summary>
  TMetaRow = TArray<TMetaCell>;

/// <summary>
///   워커 핸들에 SQL 을 prepare/bind/step 으로 실행하고 행 배열을 반환합니다.
///   실패하면, 행을 읽다가 실패해도, <c>EDatabaseError</c> 를 냅니다.
/// </summary>
/// <param name="AHandle">
///   PG 핸들 (보통 worker)
/// </param>
/// <param name="ASQL">
///   $1.. 위치 파라미터를 가진 SELECT
/// </param>
/// <param name="AParams">
///   $1 부터 순서대로 바인딩할 텍스트 파라미터들
/// </param>
function ExecMetaSQL(AHandle: HPgDB; const ASQL: string;
  const AParams: array of string): TArray<TMetaRow>;

{ ---- Nav 레코드 빌더 7종 — 이전 LumiPgsql_GetXxx 의 1:1 대체 ---- }

/// <summary>현재 스키마의 일반·파티션·외부 테이블과 뷰·구체화 뷰의 이름과 종류를 이름순으로 반환한다.</summary>
function FetchTables(AHandle: HPgDB): TArray<TNavTableInfo>;
/// <summary>현재 스키마에서 지정한 테이블의 열을 정의 순서대로 반환하며, 기본 키 여부, 기본값, 자동 증가 여부, 생성 열 여부를 포함한다.</summary>
function FetchColumns(AHandle: HPgDB; const ATable: string): TArray<TNavColumnInfo>;
/// <summary>현재 스키마에서 지정한 테이블의 인덱스를 이름순으로 반환한다. 기본 키 인덱스는 제외하며, 고유 여부와 열 이름을 포함한다.</summary>
function FetchIndexes(AHandle: HPgDB; const ATable: string): TArray<TNavIndexInfo>;
/// <summary>현재 스키마에서 지정한 테이블의 외래 키 열, 참조 테이블과 열, 갱신·삭제 규칙을 반환한다.</summary>
/// <remarks>주의: 복합 외래 키에서는 각 원본 열에 모든 참조 열이 짝지어져 실제 열 대응과 달라질 수 있다.</remarks>
function FetchForeignKeys(AHandle: HPgDB; const ATable: string): TArray<TNavForeignKeyInfo>;
/// <summary>현재 스키마에서 지정한 테이블의 트리거 이름을 이름순으로 반환한다.</summary>
/// <param name="ATable">테이블 이름이다. 빈 문자열이면 현재 스키마 전체에서 중복 이름을 제거한 목록을 반환한다.</param>
function FetchTriggers(AHandle: HPgDB; const ATable: string): TArray<TNavTriggerInfo>;
/// <summary>현재 스키마에서 조회한 뷰 정의로 CREATE OR REPLACE VIEW 문을, 테이블 열과 기본 키로 CREATE TABLE 문을 구성한다.</summary>
/// <returns>구성한 SQL 문이다. 뷰 정의와 열 정보를 모두 얻지 못하면 빈 문자열을 반환한다.</returns>
/// <remarks>주의: 테이블 생성문에는 IDENTITY 속성이 빠져 있어 해당 열의 자동 번호 생성을 복원할 수 없다.</remarks>
function FetchTableSQL(AHandle: HPgDB; const ATable: string): string;
/// <summary>현재 스키마에서 지정한 테이블의 열 속성, 기본 키, 단일 열 고유 인덱스 여부, 외래 키 및 CHECK 식을 반환한다.</summary>
/// <returns>열을 조회하지 못하면 Name이 비어 있는 기본 레코드를 반환한다.</returns>
/// <remarks>주의: 한 열에 외래 키 조회 결과가 여러 개이면 마지막 행의 참조 정보만 남는다.</remarks>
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

  SQL_VIEW_DEFINITION = '''
    SELECT view_definition
      FROM information_schema.views
     WHERE table_schema = current_schema() AND table_name = $1
    ''';

  SQL_TABLE_DDL_COLUMNS = '''
    SELECT column_name, data_type, character_maximum_length,
           is_nullable, column_default, is_identity, generation_expression
      FROM information_schema.columns
     WHERE table_schema = current_schema() AND table_name = $1
     ORDER BY ordinal_position
    ''';

  SQL_TABLE_DDL_PK = '''
    SELECT string_agg('"' || a.attname || '"', ', ' ORDER BY k.place)
      FROM pg_index i
     CROSS JOIN LATERAL unnest(i.indkey) WITH ORDINALITY AS k(attnum, place)
      JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = k.attnum
     WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace =
           (SELECT oid FROM pg_namespace WHERE nspname = current_schema()))
       AND i.indisprimary
       AND k.place <= COALESCE((to_jsonb(i) ->> 'indnkeyatts')::int, i.indnatts)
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

function FetchTableSQL(AHandle: HPgDB; const ATable: string): string;
var
  LViewRows: TArray<TMetaRow>;
  LColRows: TArray<TMetaRow>;
  LPKRows: TArray<TMetaRow>;
  LDDL: TStringBuilder;
begin
  Result := '';

  { 뷰면 view_definition 반환 }
  LViewRows := ExecMetaSQL(AHandle, SQL_VIEW_DEFINITION, [ATable]);
  if (Length(LViewRows) > 0) and (Cell(LViewRows[0], 0) <> '') then
    Exit('CREATE OR REPLACE VIEW ' + QuoteIdent(ATable) + ' AS' + sLineBreak +
      Cell(LViewRows[0], 0));

  { 테이블 컬럼 }
  LColRows := ExecMetaSQL(AHandle, SQL_TABLE_DDL_COLUMNS, [ATable]);
  if Length(LColRows) = 0 then
    Exit;

  LDDL := TStringBuilder.Create;
  try
    LDDL.Append('CREATE TABLE ').Append(QuoteIdent(ATable)).Append(' (').Append(sLineBreak);

    for var I := 0 to High(LColRows) do
    begin
      var LName    := Cell(LColRows[I], 0);
      var LType    := Cell(LColRows[I], 1);
      var LMaxLen  := Cell(LColRows[I], 2);
      var LNullStr := Cell(LColRows[I], 3);
      var LDefault := Cell(LColRows[I], 4);
      var LGenExpr := Cell(LColRows[I], 6);

      if I > 0 then
        LDDL.Append(',').Append(sLineBreak);

      LDDL.Append('  ').Append(QuoteIdent(LName)).Append(' ').Append(LType);
      if LMaxLen <> '' then
        LDDL.Append('(').Append(LMaxLen).Append(')');

      if LGenExpr <> '' then
        LDDL.Append(' GENERATED ALWAYS AS (').Append(LGenExpr).Append(') STORED')
      else
      if LDefault <> '' then
        LDDL.Append(' DEFAULT ').Append(LDefault);

      if SameText(LNullStr, 'NO') then
        LDDL.Append(' NOT NULL');
    end;

    { PK 제약 }
    LPKRows := ExecMetaSQL(AHandle, SQL_TABLE_DDL_PK, [ATable]);
    if (Length(LPKRows) > 0) and (Cell(LPKRows[0], 0) <> '') then
    begin
      LDDL.Append(',').Append(sLineBreak);
      LDDL.Append('  PRIMARY KEY (').Append(Cell(LPKRows[0], 0)).Append(')');
    end;

    LDDL.Append(sLineBreak).Append(');');
    Result := LDDL.ToString;
  finally
    LDDL.Free;
  end;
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
