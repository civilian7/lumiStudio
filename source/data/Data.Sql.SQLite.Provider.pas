/// <summary>
///   SQLite IDatabaseProvider 구현
/// </summary>
unit Data.Sql.SQLite.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.SQLite.Connection,
  Data.Sql.SQLite.Database,
  Data.Sql.SQLite.Dialect,
  Data.Sql.SQLite.Types;
{$ENDREGION}

type
  /// <summary>
  ///   SQLite provider 구현
  /// </summary>
  TSQLiteDatabaseProvider = class(TBaseProvider)
  protected
    FFilePath: string;

    { TBaseProvider 훅 }
    function  DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function  GetColumnNames(const ATable: string): TArray<string>; override;
    function  GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    function  CommentsSql: string; override;
    function  CurrentSchemaSql: string; override;
    procedure InvalidateSchemaCache; override;

    /// <summary>
    ///   구체 SQLite database 객체 (서브클래스 내부용).
    /// </summary>
    function  SQLiteDatabase: TSQLiteDatabase; inline;
  public
    constructor Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean = True);

    { IDatabaseProvider — 엔진 고유 구현 }
    function  GetDisplayName: string; override;
    /// <summary>공급자 생성 시 보관한 SQLite 데이터베이스 파일 경로를 반환한다.</summary>
    function  GetFilePath: string; override;
    /// <summary>아이콘 조회에 쓰는 SQLite 식별자 sqlite를 반환한다.</summary>
    function  GetIconName: string; override;
    /// <summary>파일 이름과 디렉터리, 연결 상태를 표시하는 HTML 힌트를 반환한다.</summary>
    function  GetHintText: string; override;
    /// <summary>이름이 _sc_로 시작하는 항목을 제외하고 테이블과 뷰의 이름 및 유형을 반환한다.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>테이블 컬럼의 형식, 기본값, 키 및 생성 컬럼 정보를 반환한다.</summary>
    /// <remarks>주의: 자동 증가 표시는 INTEGER 기본 키 여부로 판단하며 AUTOINCREMENT 선언을 확인하지 않는다.</remarks>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>테이블에 속한 인덱스의 이름, 구성 컬럼, 고유 여부를 반환한다.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>지정한 테이블에 연결된 트리거 이름을 반환한다.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>저널 모드, 페이지 크기, 캐시 크기, 외래 키 검사 설정, 잠금 대기 시간을 반환한다.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>sqlite_sequence에 기록된 테이블별 AUTOINCREMENT 현재값을 이름순으로 반환한다.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>함수 목록 조회에는 항상 빈 배열을 반환한다.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>저장 프로시저 목록 조회에는 항상 빈 배열을 반환한다.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>저장된 테이블 생성 SQL을 반환하며, 한 줄이면 줄바꿈을 추가해 포매팅한다.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>테이블의 컬럼과 기본 키를 바탕으로 삽입 및 충돌 처리 SQL을 생성한다.</summary>
    /// <remarks>기본 키가 없으면 INSERT만 생성하고, 기본 키만 있으면 충돌 시 DO NOTHING을 사용한다.</remarks>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>테이블의 WITHOUT ROWID, STRICT, CHECK 설정과 컬럼별 제약 및 참조 정보를 반환한다.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>외래 키의 원본 컬럼, 참조 테이블과 컬럼, 갱신 및 삭제 규칙을 반환한다.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>객체 유형, 이름, 하위 이름으로 _sc_metadata에 저장된 주석을 조회한다.</summary>
    /// <returns>저장된 주석이다. 연결이나 메타데이터 테이블이 없으면 빈 문자열을 반환한다.</returns>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>필요하면 _sc_metadata를 만들고 객체 유형, 이름, 하위 이름에 해당하는 주석을 저장한다.</summary>
    /// <remarks>주의: 연결이 끊긴 상태에서는 오류 없이 저장을 건너뛴다.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>현재 연결된 데이터베이스에 주석 저장용 _sc_metadata 테이블이 있는지 확인한다.</summary>
    function  HasCommentTable: Boolean; override;

    { SQLite 전용 오버라이드 — 베이스 구현을 덮어쓴다.
      GetRowCount 는 raw 핸들 + TSQLiteQuery.Execute 를 의도적으로 사용,
      GetDistinctValues 는 thread-affinity 를 위해 MetaHandle 을 사용한다. }
    /// <summary>지정한 테이블의 전체 행 수를 기본 SQLite 핸들에서 COUNT(*)로 조회한다.</summary>
    /// <returns>전체 행 수이다. 조회 결과에서 행 수를 얻지 못하면 -1을 반환한다.</returns>
    function  GetRowCount(const ATable: string): Int64; override;
    /// <summary>지정한 컬럼의 NULL을 제외한 중복 없는 값을 문자열로 반환한다.</summary>
    /// <param name="ALimit">최대 반환값 수이다. 0 이하이면 개수를 제한하지 않는다.</param>
    /// <param name="ASampleRows">중복을 제거하기 전에 읽을 최대 행 수이다. 0 이하이면 표본 제한을 적용하지 않는다.</param>
    function  GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>; override;

    /// <summary>
    ///   내부 SQLite database 객체 (쿼리 실행 등 엔진 고유 기능용)
    /// </summary>
    property Database: TSQLiteDatabase read SQLiteDatabase;
  end;

  /// <summary>
  ///   SQLite provider factory
  /// </summary>
  TSQLiteProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>지정한 SQLite 파일을 열고, 암호가 주어지면 키를 설정한 뒤 데이터베이스를 소유하는 공급자를 반환한다.</summary>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

{ Keep ordinary paths intact. Only explicit SQLite options require a file URI. }
function SQLitePathWithOptions(const APath: string; AOptions: TStrings; AReadOnly: Boolean = False): string;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Manager,
  System.Lang,
  System.Log,
  Data.Sql.QueryResult,
  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Export,
  Data.Sql.SQLite.Query,
  Data.Sql.UpsertBuilder,
  System.Utils;
{$ENDREGION}

/// <summary>
///   한 줄 DDL을 읽기 좋게 포매팅합니다.
/// </summary>
function FormatDDL(const ADDL: string): string;
var
  LSB: TStringBuilder;
  LDepth: Integer;
  I, LLen: Integer;
  C: Char;
  LInStr: Boolean;
begin
  LSB := TStringBuilder.Create;
  try
    LDepth := 0;
    LInStr := False;
    LLen := Length(ADDL);
    I := 1;
    while I <= LLen do
    begin
      C := ADDL[I];

      { 문자열 리터럴 안에서는 포매팅 안 함 }
      if C = '''' then
        LInStr := not LInStr;

      if LInStr then
      begin
        LSB.Append(C);
        Inc(I);
        Continue;
      end;

      if C = '(' then
      begin
        Inc(LDepth);
        if LDepth = 1 then
        begin
          LSB.AppendLine(' (');
          LSB.Append('  ');
        end
        else
          LSB.Append(C);
      end
      else
      if C = ')' then
      begin
        Dec(LDepth);
        if LDepth = 0 then
        begin
          LSB.AppendLine;
          LSB.Append(')');
        end
        else
          LSB.Append(C);
      end
      else
      if (C = ',') and (LDepth = 1) then
      begin
        LSB.Append(',');
        LSB.AppendLine;
        LSB.Append('  ');
        { 쉼표 뒤 공백 스킵 }
        while (I + 1 <= LLen) and (ADDL[I + 1] = ' ') do
          Inc(I);
      end
      else
        LSB.Append(C);

      Inc(I);
    end;
    Result := LSB.ToString.TrimRight;
  finally
    LSB.Free;
  end;
end;

{$REGION 'TSQLiteDatabaseProvider'}

constructor TSQLiteDatabaseProvider.Create(ADatabase: TSQLiteDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FFilePath := ADatabase.FilePath;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TSQLiteDialect.Create;
  FConnection := TSQLiteConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TSQLiteDatabaseProvider.SQLiteDatabase: TSQLiteDatabase;
begin
  Result := TSQLiteDatabase(FDatabase);
end;

function TSQLiteDatabaseProvider.DatabaseConnected: Boolean;
begin
  Result := SQLiteDatabase.Connected;
end;

procedure TSQLiteDatabaseProvider.CloseDatabase;
begin
  SQLiteDatabase.Close;
end;

procedure TSQLiteDatabaseProvider.InvalidateSchemaCache;
begin
  SQLiteDatabase.InvalidateSchemaCache;
end;

function TSQLiteDatabaseProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TColumnInfoArray;
begin
  { SQLite 의 GetColumns 순서를 그대로 유지 — Generate* SQL 의 컬럼 순서가
    리팩토링 전과 byte-identical 해야 한다. }
  LCols := SQLiteDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TSQLiteDatabaseProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TColumnInfoArray;
begin
  LCols := SQLiteDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TSQLiteDatabaseProvider.RegisterCommands;
begin
  FCommandRouter.Add('optimize',
    function(const AParams: string): string
    begin
      SQLiteDatabase.Execute('VACUUM');
      Result := 'ok';
    end);

  FCommandRouter.Add('analyze',
    function(const AParams: string): string
    begin
      SQLiteDatabase.Execute('ANALYZE');
      Result := 'ok';
    end);

  FCommandRouter.Add('check_integrity',
    function(const AParams: string): string
    begin
      var LResult := Data.Sql.SQLite.Query.TSQLiteQuery.Execute(
        SQLiteDatabase.Handle, 'PRAGMA integrity_check');
      try
        if LResult.Success and (LResult.Rows.Count > 0) and (Length(LResult.Rows[0]) > 0) then
          Result := LResult.Rows[0][0]
        else
        if not LResult.Success then
          Result := LResult.ErrorMessage
        else
          Result := 'ok';
      finally
        LResult.Free;
      end;
    end);

  FCommandRouter.Add('rekey',
    function(const AParams: string): string
    begin
      { primary 에 직접 PRAGMA rekey 하면 worker 연결이 옛 키로 남아 재암호화 후
        복호화에 실패한다. 정식 API 를 태워 worker 재연결까지 처리한다. }
      SQLiteDatabase.ReKey(AParams);
      Result := 'ok';
    end);

  FCommandRouter.Add('backup',
    function(const AParams: string): string
    begin
      Result := '';
      if AParams <> '' then
      begin
        { RC 를 무시하면 백업 실패가 성공으로 오인되어 데이터 손실을 부른다.
          BackupToFile 은 실패 시 ESQLiteError 를 던지므로 조용한 실패가 없다. }
        SQLiteDatabase.BackupToFile(AParams);
        Result := 'ok';
      end;
    end);

  FCommandRouter.Add('sql_dump',
    function(const AParams: string): string
    begin
      Result := '';
      if AParams <> '' then
      begin
        Data.Sql.SQLite.Export.TSQLiteDump.DumpDatabase(SQLiteDatabase.Handle, AParams);
        Result := 'ok';
      end;
    end);
end;

function TSQLiteDatabaseProvider.GetDisplayName: string;
begin
  Result := 'SQLite 3';
end;

function TSQLiteDatabaseProvider.GetFilePath: string;
begin
  Result := FFilePath;
end;

function TSQLiteDatabaseProvider.GetHintText: string;

  function Esc(const S: string): string;
  begin
    Result := S.Replace('&', '&amp;').Replace('<', '&lt;');
  end;

begin
  var LName := Esc(ExtractFileName(FFilePath));
  var LDir := Esc(ExtractFilePath(FFilePath));
  var LStatus: string;
  var LStatusColor: string;
  if GetConnected then
  begin
    LStatus := SLang('nav.connected');
    LStatusColor := '#80C080';
  end
  else
  begin
    LStatus := SLang('nav.disconnected');
    LStatusColor := '#E08080';
  end;

  Result := '<html><b>' + LName + '</b><br>' +
    '<span style="color:#909090">' + LDir + '</span><br>' +
    '<span style="color:' + LStatusColor + '">' + LStatus + '</span>';
end;

function TSQLiteDatabaseProvider.GetIconName: string;
begin
  Result := TDialects.SQLite;
end;

function TSQLiteDatabaseProvider.GetTables: TArray<TNavTableInfo>;
var
  LSrc: TTableInfoArray;
  LCount: Integer;
begin
  LSrc := SQLiteDatabase.GetTables;
  SetLength(Result, Length(LSrc));
  LCount := 0;
  for var I := 0 to High(LSrc) do
  begin
    { _sc_ 접두어 테이블(메타데이터)은 네비게이터에서 숨김 }
    if LSrc[I].Name.StartsWith('_sc_') then
      Continue;

    Result[LCount].Name := LSrc[I].Name;
    Result[LCount].TableType := LSrc[I].TableType;
    Inc(LCount);
  end;
  SetLength(Result, LCount);
end;

function TSQLiteDatabaseProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
var
  LDetail: TTableDetail;
begin
  { GetTableInfo 의 컬럼 데이터는 GetColumns + GetForeignKeys 의 상위집합이다 —
    Name/ColType/NotNull/PK/HasDefault/DefaultValue/Generated 에 더해 per-column
    FKTable/FKColumn 까지 포함한다 (DLL 의 LumiSqlite_GetTableInfo 가 fk_table/fk_column
    필드를 직접 채움). 따라서 GetColumns + GetForeignKeys 두 호출을 제거하고
    GetTableInfo 단일 호출로 컬럼 배열을 구성한다. AutoIncrement 는 원래도
    GetTableInfo 의 PK/ColType 으로 계산했다. }
  LDetail := SQLiteDatabase.GetTableInfo(ATable);

  SetLength(Result, Length(LDetail.Columns));
  for var I := 0 to High(LDetail.Columns) do
  begin
    Result[I].Name := LDetail.Columns[I].Name;
    Result[I].ColType := LDetail.Columns[I].ColType;
    Result[I].NotNull := LDetail.Columns[I].NotNull;
    Result[I].PK := LDetail.Columns[I].PK;
    Result[I].HasDefault := LDetail.Columns[I].HasDefault;
    Result[I].DefaultValue := LDetail.Columns[I].DefaultValue;
    Result[I].Generated := LDetail.Columns[I].Generated;
    Result[I].AutoIncrement := (LDetail.Columns[I].PK > 0) and SameText(LDetail.Columns[I].ColType, 'INTEGER');
    Result[I].FKTable := LDetail.Columns[I].FKTable;
    Result[I].FKColumn := LDetail.Columns[I].FKColumn;
  end;
end;

function TSQLiteDatabaseProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
var
  LSrc: TIndexInfoArray;
begin
  LSrc := SQLiteDatabase.GetIndexes(ATable);
  SetLength(Result, Length(LSrc));
  for var I := 0 to High(LSrc) do
  begin
    Result[I].Name := LSrc[I].Name;
    Result[I].Columns := LSrc[I].Columns;
    Result[I].IsUnique := LSrc[I].IsUnique;
  end;
end;

function TSQLiteDatabaseProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
var
  LSrc: TTriggerInfoArray;
begin
  LSrc := SQLiteDatabase.GetTriggers(ATable);
  SetLength(Result, Length(LSrc));
  for var I := 0 to High(LSrc) do
    Result[I].Name := LSrc[I].Name;
end;

function TSQLiteDatabaseProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  SetLength(Result, 5);
  Result[0].Name := 'journal_mode';  Result[0].Value := SQLiteDatabase.GetJournalMode;
  Result[1].Name := 'page_size';     Result[1].Value := SQLiteDatabase.GetPragma('page_size');
  Result[2].Name := 'cache_size';    Result[2].Value := SQLiteDatabase.GetPragma('cache_size');
  Result[3].Name := 'foreign_keys';  Result[3].Value := SQLiteDatabase.GetPragma('foreign_keys');
  Result[4].Name := 'busy_timeout';  Result[4].Value := SQLiteDatabase.GetPragma('busy_timeout');
end;

function TSQLiteDatabaseProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TSQLiteDatabaseProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TSQLiteDatabaseProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if not GetConnected then
    Exit;

  try
    var LQR := FConnection.Query('SELECT name, seq FROM sqlite_sequence ORDER BY name');
    if (LQR <> nil) and LQR.Success then
    begin
      SetLength(Result, LQR.RowCount);
      for var I := 0 to LQR.RowCount - 1 do
      begin
        Result[I].Name := LQR.GetCell(0, I);
        Result[I].CurrentValue := StrToInt64Def(LQR.GetCell(1, I), 0);
        Result[I].Increment := 1;
      end;
    end;
  except
    { sqlite_sequence 는 AUTOINCREMENT 를 사용하지 않는 DB 에는 존재하지 않으며,
      이 경우 Query 가 nil/Success=False 로 반환되어 정상 분기(Result=nil)로 처리된다.
      여기 도달하는 예외는 진짜 결함이므로 영구 로깅 후 무시한다(시퀀스 조회는 보조 정보). }
    on E: Exception do
    begin
      TLog.Instance.Error(Format('시퀀스 조회 실패: %s: %s', [E.ClassName, E.Message]), 'DB');
    end;
  end;
end;

function TSQLiteDatabaseProvider.GetRowCount(const ATable: string): Int64;
var
  LResult: TQueryResult;
begin
  Result := -1;
  LResult := TSQLiteQuery.Execute(SQLiteDatabase.Handle, 'SELECT COUNT(*) FROM ' + FDialect.QuoteIdentifier(ATable));
  try
    if LResult.Success and LResult.IsSelect and (LResult.Rows.Count > 0)
      and (Length(LResult.Rows[0]) > 0) then
      Result := StrToInt64Def(LResult.Rows[0][0], -1);
  finally
    LResult.Free;
  end;
end;

function TSQLiteDatabaseProvider.GetDDL(const ATable: string): string;
begin
  Result := SQLiteDatabase.GetTableSQL(ATable);
  { 한 줄 DDL 포매팅 — CREATE TABLE t(a,b,c) → 컬럼별 줄바꿈 }
  if (Result <> '') and (not Result.Contains(#10)) then
    Result := FormatDDL(Result);
end;

function TSQLiteDatabaseProvider.GenerateUpsert(const ATable: string): string;
var
  LSrc: TColumnInfoArray;
  LCols: TUpsertCols;
begin
  LSrc := SQLiteDatabase.GetColumns(ATable);
  LCols := Default(TUpsertCols);
  for var I := 0 to High(LSrc) do
  begin
    LCols.All := LCols.All + [LSrc[I].Name];
    if LSrc[I].PK > 0 then
      LCols.PKs := LCols.PKs + [LSrc[I].Name]
    else
      LCols.NonPKs := LCols.NonPKs + [LSrc[I].Name];
  end;
  Result := TSQLUpsertBuilder.BuildOnConflict(FDialect, ATable, LCols, 'excluded');
end;

function TSQLiteDatabaseProvider.GetTableDetail(const ATable: string): TNavTableDetail;
var
  LSrc: TTableDetail;
  LCols: TArray<TNavColumnDetail>;
begin
  LSrc := SQLiteDatabase.GetTableInfo(ATable);
  Result.Name := LSrc.Name;
  Result.WithoutRowId := LSrc.WithoutRowId;
  Result.IsStrict := LSrc.IsStrict;
  Result.TableChecks := LSrc.TableChecks;

  SetLength(LCols, Length(LSrc.Columns));
  for var I := 0 to High(LSrc.Columns) do
  begin
    LCols[I].Cid := LSrc.Columns[I].Cid;
    LCols[I].Name := LSrc.Columns[I].Name;
    LCols[I].ColType := LSrc.Columns[I].ColType;
    LCols[I].PK := LSrc.Columns[I].PK;
    LCols[I].NotNull := LSrc.Columns[I].NotNull;
    LCols[I].IsUnique := LSrc.Columns[I].IsUnique;
    LCols[I].DefaultValue := LSrc.Columns[I].DefaultValue;
    LCols[I].HasDefault := LSrc.Columns[I].HasDefault;
    LCols[I].FKTable := LSrc.Columns[I].FKTable;
    LCols[I].FKColumn := LSrc.Columns[I].FKColumn;
    LCols[I].FKOnUpdate := LSrc.Columns[I].FKOnUpdate;
    LCols[I].FKOnDelete := LSrc.Columns[I].FKOnDelete;
    LCols[I].CheckExpr := LSrc.Columns[I].CheckExpr;
    LCols[I].Collation := LSrc.Columns[I].Collation;
    LCols[I].Generated := LSrc.Columns[I].Generated;
  end;
  Result.Columns := LCols;
end;

function TSQLiteDatabaseProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
var
  LSrc: TForeignKeyInfoArray;
  LResult: TArray<TNavForeignKeyInfo>;
begin
  LSrc := SQLiteDatabase.GetForeignKeys(ATable);
  SetLength(LResult, Length(LSrc));
  for var I := 0 to High(LSrc) do
  begin
    LResult[I].FromColumn := LSrc[I].FromColumn;
    LResult[I].ToTable := LSrc[I].ToTable;
    LResult[I].ToColumn := LSrc[I].ToColumn;
    LResult[I].OnUpdate := LSrc[I].OnUpdate;
    LResult[I].OnDelete := LSrc[I].OnDelete;
  end;
  Result := LResult;
end;

function TSQLiteDatabaseProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  if (FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists then
    Result := SQLiteDatabase.GetComment(AType, AName, ASubName)
  else
    Result := '';
end;

procedure TSQLiteDatabaseProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if (FDatabase <> nil) and SQLiteDatabase.Connected then
  begin
    SQLiteDatabase.CommentTableEnsure;
    SQLiteDatabase.SetComment(AType, AName, ASubName, AComment);
  end;
end;

function TSQLiteDatabaseProvider.CommentsSql: string;
begin
  // 앱이 DB 안 _sc_metadata 에 적어 두는 주석(GetComment 와 같은 출처). 표가 없으면 주석이 없는 것이다.
  if not ((FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists) then
  begin
    Exit('');
  end;

  Result := '''
    SELECT name, COALESCE(subname, ''), comment
      FROM _sc_metadata
     WHERE type IN ('table', 'column')
    ''';
end;

function TSQLiteDatabaseProvider.CurrentSchemaSql: string;
begin
  Result := 'SELECT ''main''';
end;

function TSQLiteDatabaseProvider.HasCommentTable: Boolean;
begin
  Result := (FDatabase <> nil) and SQLiteDatabase.Connected and SQLiteDatabase.CommentTableExists;
end;

function TSQLiteDatabaseProvider.GetDistinctValues(const ATable, AColumn: string; ALimit: Integer;
  ASampleRows: Integer): TArray<string>;
begin
  Result := [];
  if (FDatabase = nil) or not SQLiteDatabase.Connected then
    Exit;

  var LSQL := BuildDistinctSql(ATable, AColumn, ASampleRows);

  { 메타데이터성 DISTINCT 는 메타 핸들 사용 — Primary 를 UI 쿼리용으로 보호.
    메타 핸들 접근은 메타데이터 조회(GetTables/GetColumns 등)와 동일하게
    FMetaCS 로 직렬화해야 lumisqlite.dll 내부 stmt 공유 상태 corruption 을 막는다.
    :memory: 등에서 메타 핸들이 Primary 로 폴백할 때 UI 쿼리와의 경합도 같은 락으로 보호.
    핸들 스냅샷도 반드시 락 안에서 떠야 Close 가 락 안에서 worker 를 파괴/nil 화하는
    것과 경합하지 않는다 (TOCTOU 차단). MetaHandle 은 Worker 없으면 Primary 로 폴백. }
  SQLiteDatabase.LockMeta;
  try
    var LHandle := SQLiteDatabase.MetaHandle;
    if LHandle = nil then
    begin
      Exit;
    end;

    var LResult := TSQLiteQuery.Execute(LHandle,
      FDialect.BuildSelectLimit(LSQL, ALimit));
    try
      if LResult.Success and LResult.IsSelect then
      begin
        SetLength(Result, LResult.Rows.Count);
        for var I := 0 to LResult.Rows.Count - 1 do
        begin
          if Length(LResult.Rows[I]) > 0 then
            Result[I] := LResult.Rows[I][0];
        end;
      end;
    finally
      LResult.Free;
    end;
  finally
    SQLiteDatabase.UnlockMeta;
  end;
end;

{$ENDREGION}

{$REGION 'TSQLiteProviderFactory'}

function SQLitePathWithOptions(const APath: string; AOptions: TStrings; AReadOnly: Boolean): string;
begin
  Result := APath;
  if (APath = '') or (APath = ':memory:') or APath.StartsWith('file:', True) then
    Exit;
  var Mode := LowerCase(Trim(AOptions.Values['mode']));
  var Cache := LowerCase(Trim(AOptions.Values['cache']));
  if (Mode = '') and (Cache = '') then
    Exit;
  if (Mode <> '') and (Mode <> 'ro') and (Mode <> 'rw') and (Mode <> 'rwc') then
    raise EArgumentException.Create('SQLite mode: ro, rw, or rwc');
  if (Cache <> '') and (Cache <> 'private') and (Cache <> 'shared') then
    raise EArgumentException.Create('SQLite cache: private or shared');
  if AReadOnly then
    Mode := 'ro';

  var Path := APath.Replace('%', '%25').Replace('#', '%23').Replace('?', '%3F').Replace('', '/');
  if Path.StartsWith('//') then
    Path := '//' + Path;
  Result := 'file:' + Path;
  if Mode <> '' then
    Result := Result + '?mode=' + Mode;
  if Cache <> '' then
    Result := Result + (if Mode = '' then '?' else '&') + 'cache=' + Cache;
end;

function TSQLiteProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TSQLiteDatabase;
begin
  LDB := TSQLiteDatabase.Create;
  try
    LDB.Open(AFilePath);
    if APassword <> '' then
      LDB.SetKey(APassword);
  except
    LDB.Free;
    raise;
  end;

  Result := TSQLiteDatabaseProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.SQLite, TSQLiteProviderFactory.Create);

finalization
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.SQLite);

end.
