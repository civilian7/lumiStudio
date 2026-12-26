/// <summary>
///   IDatabaseProvider 공통 구현 베이스. 5개 DB 엔진 provider 가 상속합니다.
/// </summary>
unit Data.Sql.BaseProvider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  System.Router;
{$ENDREGION}

resourcestring
  SProviderCommentsFailed = '주석 일괄 조회 실패: %s';
  SProviderOtherSchemaFailed = '다른 스키마 열 조회 실패: %s';

const
  /// <summary>다른 스키마 열 조회의 행 상한 — 카탈로그가 큰 서버(Oracle·대형 PG)에서 편집기를 붙잡지 않게.</summary>
  OTHER_SCHEMA_ROW_LIMIT = 20000;

type
  /// <summary>
  ///   provider 확장 커맨드 핸들러. 5개 엔진 공용 타입.
  /// </summary>
  TProviderCommandFunc = reference to function(const AParams: string): string;

  /// <summary>
  ///   IDatabaseProvider 공통 구현 베이스.
  ///   필드 접근자 / 커맨드 라우터 디스패치 / SQL 생성(Generate*) 은 베이스가
  ///   구현하고, 엔진 고유 동작(스키마 탐색, 카탈로그 SQL 등)은 abstract 메서드로
  ///   서브클래스에 위임한다. IDatabaseProvider 인터페이스는 변경하지 않으며
  ///   베이스는 단순히 이를 구현할 뿐 — 호출자는 변화를 느끼지 못한다.
  /// </summary>
  TBaseProvider = class(TInterfacedObject, IDatabaseProvider)
  protected
    FColor: TDBColor;
    FCommandRouter: TRouter<TProviderCommandFunc>;
    FConnection: IDatabaseConnection;
    /// <summary>
    ///   구체 database 객체. 실제 타입은 서브클래스만 알며, 베이스는
    ///   nil 검사와 Free 를 위해 TObject 로 보관한다.
    /// </summary>
    FDatabase: TObject;
    FDialect: ISQLDialect;
    FOwnsDatabase: Boolean;
    FReadOnly: Boolean;

    /// <summary>함수·프로시저·시퀀스 목록처럼 카탈로그를 묻는 문을 실행합니다.</summary>
    /// <exception cref="EDatabaseError">문장이 실패하거나 행을 읽다가 멈췄을 때. 빈 목록으로 보이지 않습니다.</exception>
    function ListOf(const ASQL: string): IQueryResult;

    { ---- abstract 훅 — 서브클래스가 구체 FDatabase 로 구현 ---- }

    /// <summary>
    ///   구체 database 의 연결 여부. (FDatabase &lt;&gt; nil 검사는 베이스가 수행)
    /// </summary>
    function DatabaseConnected: Boolean; virtual; abstract;
    /// <summary>
    ///   구체 database 를 닫는다. (FDatabase &lt;&gt; nil 검사는 베이스가 수행)
    /// </summary>
    procedure CloseDatabase; virtual; abstract;
    /// <summary>
    ///   테이블의 컬럼 이름 배열. Generate* SQL 생성용.
    ///   SQLite 는 FDatabase.GetColumns 순서를 그대로 유지해야 한다.
    /// </summary>
    function GetColumnNames(const ATable: string): TArray<string>; virtual; abstract;
    /// <summary>
    ///   테이블의 PK 컬럼 이름 배열. Generate* SQL 생성용.
    /// </summary>
    function GetPKColumnNames(const ATable: string): TArray<string>; virtual; abstract;
    /// <summary>
    ///   엔진 고유 확장 커맨드를 라우터에 등록한다.
    /// </summary>
    procedure RegisterCommands; virtual; abstract;
    /// <summary>
    ///   구체 database 의 스키마 메타데이터 캐시를 무효화한다.
    /// </summary>
    procedure InvalidateSchemaCache; virtual; abstract;

    /// <summary>
    ///   5개 엔진 공통 커맨드(invalidate_schema_cache 등)를 등록한다.
    /// </summary>
    procedure RegisterCommonCommands; virtual;

    /// <summary>
    ///   커맨드 라우터를 생성하고 공통 + 엔진 고유 커맨드를 등록한다.
    /// </summary>
    procedure InitCommandRouter;

    /// <summary>
    ///   <see cref="GetDistinctValues"/> 의 본문 SQL(개수 제한 전). ASampleRows 가 양수면
    ///   앞쪽 그만큼의 행만 담은 파생 테이블에서 DISTINCT 를 구한다.
    /// </summary>
    /// <remarks>
    ///   파생 테이블 별칭에 <c>AS</c> 를 쓰지 않는다 — Oracle 이 테이블 별칭의 <c>AS</c> 를 받지 않는다.
    /// </remarks>
    function  BuildDistinctSql(const ATable, AColumn: string; ASampleRows: Integer): string;
    /// <summary>
    ///   테이블·열 주석을 한 번에 읽는 질의. 결과는 (테이블, 열 — 테이블 자신이면 빈칸, 주석[, 스키마]) 이다.
    ///   넷째 열 스키마는 스키마 개념이 있는 엔진만 준다.
    ///   빈 문자열이면 주석을 지원하지 않는 엔진이다(기본값).
    /// </summary>
    /// <remarks>
    ///   주의: <c>GetComment</c> 를 테이블·열마다 부르면 열 수만큼 왕복한다 — 편집기 자동완성처럼 전부가
    ///   필요한 곳은 이 한 번으로 받는다(<c>comments</c> 명령).
    /// </remarks>
    function  CommentsSql: string; virtual;
    /// <summary>
    ///   지금 접속의 기본 스키마 이름을 내는 질의(한 행 한 열). 빈 문자열이면 스키마 개념이 없는 엔진이다(기본값).
    /// </summary>
    /// <remarks>
    ///   주의: 메타데이터(GetTables·GetColumns)가 이 스키마만 본다 — 편집기는 <c>스키마.</c> 뒤에서 그 테이블을 권한다.
    /// </remarks>
    function  CurrentSchemaSql: string; virtual;
    /// <summary>
    ///   기본 스키마 <b>밖</b>의 테이블 열을 한 번에 읽는 질의. 결과는 (스키마, 테이블, 열, 형) 네 열이고
    ///   스키마·테이블·열의 차례로 정렬돼 있어야 한다. 빈 문자열이면 지원하지 않는다(기본값).
    /// </summary>
    /// <remarks>
    ///   주의: GetTables·GetColumns 는 기본 스키마만 본다 — 편집기가 <c>sales.orders</c> 같은 다른 스키마의 이름을
    ///   권하려면 이것이 필요하다. 시스템 스키마는 빼고, 큰 카탈로그를 위해 행 수를 자른다(OTHER_SCHEMA_ROW_LIMIT).
    /// </remarks>
    function  OtherSchemaColumnsSql: string; virtual;
  public
    destructor Destroy; override;

    { ---- IDatabaseProvider — 베이스 구현 ---- }

    /// <summary>접속을 화면에서 구분할 때 쓰는 표시 색을 반환한다.</summary>
    function  GetColor: TDBColor;
    /// <summary>접속을 화면에서 구분할 때 쓰는 표시 색을 저장한다.</summary>
    procedure SetColor(AValue: TDBColor);
    /// <summary>provider에 저장된 읽기 전용 플래그를 반환한다.</summary>
    function  GetReadOnly: Boolean;
    /// <summary>provider에 읽기 전용 플래그를 저장한다.</summary>
    /// <remarks>주의: 이 플래그를 설정해도 연결을 통한 쓰기 SQL 실행은 차단되지 않는다.</remarks>
    procedure SetReadOnly(AValue: Boolean);
    /// <summary>SQL 실행과 트랜잭션 제어에 쓰는 연결 인터페이스를 반환한다.</summary>
    function  GetConnection: IDatabaseConnection;
    /// <summary>SQL 구문 생성과 식별자 인용에 쓰는 방언 인터페이스를 반환한다.</summary>
    function  GetDialect: ISQLDialect;
    /// <summary>데이터베이스 객체가 있고 접속이 열려 있으면 True를 반환한다.</summary>
    function  GetConnected: Boolean;
    /// <summary>데이터베이스 객체가 있으면 접속을 닫는다.</summary>
    procedure Close;
    /// <summary>접속이 열려 있으면 이름으로 등록된 커맨드 핸들러에 AParams를 전달한다.</summary>
    /// <returns>핸들러의 반환 문자열. 미접속이거나 등록되지 않은 커맨드이면 빈 문자열.</returns>
    function  SendCommand(const ACommand: string; const AParams: string = ''): string;
    /// <summary>테이블의 컬럼을 나열하는 SELECT 문을 생성하고, ALimit가 양수이면 행 수를 제한한다.</summary>
    function  GenerateSelect(const ATable: string; ALimit: Integer = 0): string;
    /// <summary>컬럼 주석을 별칭으로 쓰는 SELECT 문을 생성하고, 주석이 없으면 컬럼 이름을 별칭으로 쓴다.</summary>
    function  GenerateSelectAlias(const ATable: string): string;
    /// <summary>테이블의 모든 컬럼에 이름 있는 파라미터로 값을 넣는 INSERT 문을 생성한다.</summary>
    function  GenerateInsert(const ATable: string): string;
    /// <summary>행 하나를 가리키는 컬럼. 기본 키이고, 없으면 컬럼이 모두 NOT NULL 인 고유 색인이다. 둘 다 없으면 빈 배열.</summary>
    function  GetRowKeyNames(const ATable: string): TArray<string>;
    /// <summary><see cref="GetRowKeyNames"/> 를 WHERE 조건으로 쓰고 나머지 컬럼을 갱신하는 UPDATE 문을 생성한다.</summary>
    /// <exception cref="EDatabaseError">행을 가리키는 컬럼이 없을 때.</exception>
    function  GenerateUpdate(const ATable: string): string;
    /// <summary><see cref="GetRowKeyNames"/> 를 WHERE 조건으로 쓰는 DELETE 문을 생성한다.</summary>
    /// <exception cref="EDatabaseError">행을 가리키는 컬럼이 없을 때.</exception>
    function  GenerateDelete(const ATable: string): string;
    /// <summary>지정한 테이블의 전체 행 수를 COUNT(*)로 조회한다.</summary>
    /// <returns>조회한 행 수. 미접속이거나 셀 수 없으면 -1을 반환한다.</returns>
    function  GetRowCount(const ATable: string): Int64; virtual;
    /// <summary>지정한 컬럼에서 NULL을 제외한 고유값을 문자열 배열로 반환한다.</summary>
    /// <param name="ALimit">양수이면 반환할 최대 값 개수. 0 이하이면 제한하지 않는다.</param>
    /// <param name="ASampleRows">양수이면 NULL을 제외한 행 중 앞쪽에서 읽을 최대 행 수. 0 이하이면 테이블 전체에서 구한다.</param>
    /// <returns>고유값 목록. 미접속이거나 조회에 실패하면 빈 배열.</returns>
    /// <remarks>주의: 표본에는 정렬 조건이 없으며, 표본 밖에만 있는 값은 결과에 빠진다.</remarks>
    function  GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>; virtual;

    { ---- IDatabaseProvider — 서브클래스가 구현 ---- }
    function  GetDisplayName: string; virtual; abstract;
    /// <summary>데이터베이스의 파일 경로나 접속 URI를 반환한다.</summary>
    function  GetFilePath: string; virtual; abstract;
    /// <summary>DB 엔진에 맞는 표시 아이콘을 찾는 데 쓰는 이름을 반환한다.</summary>
    function  GetIconName: string; virtual; abstract;
    /// <summary>네비게이터의 접속 툴팁에 표시할 HTML을 반환한다.</summary>
    function  GetHintText: string; virtual; abstract;
    /// <summary>현재 접속에서 탐색할 수 있는 테이블과 뷰의 이름 및 종류를 반환한다.</summary>
    function  GetTables: TArray<TNavTableInfo>; virtual; abstract;
    /// <summary>지정한 테이블의 컬럼 이름, 타입, 키, 기본값 등의 메타데이터를 반환한다.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; virtual; abstract;
    /// <summary>지정한 테이블의 인덱스 이름, 구성 컬럼, 고유 여부를 반환한다.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; virtual; abstract;
    /// <summary>지정한 테이블에 연결된 트리거 이름을 반환한다.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; virtual; abstract;
    /// <summary>엔진 설정이나 서버 정보를 이름과 값의 목록으로 반환한다.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; virtual; abstract;
    /// <summary>현재 접속에서 조회할 수 있는 시퀀스 정보를 반환한다. 미지원이면 빈 배열을 반환한다.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; virtual; abstract;
    /// <summary>현재 접속에서 조회할 수 있는 데이터베이스 함수 정보를 반환한다. 미지원이면 빈 배열을 반환한다.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; virtual; abstract;
    /// <summary>현재 접속에서 조회할 수 있는 저장 프로시저 정보를 반환한다. 미지원이면 빈 배열을 반환한다.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; virtual; abstract;
    /// <summary>지정한 테이블이나 뷰의 정의 SQL을 반환한다. 조회 미지원이면 빈 문자열을 반환한다.</summary>
    function  GetDDL(const ATable: string): string; virtual; abstract;
    /// <summary>키가 일치하면 갱신하고 없으면 삽입하는 SQL을 엔진 방언에 맞춰 생성한다. 미지원이면 빈 문자열을 반환한다.</summary>
    /// <remarks>주의: 기본 키가 없으면 일부 엔진은 단순 INSERT 문을 생성한다.</remarks>
    function  GenerateUpsert(const ATable: string): string; virtual; abstract;
    /// <summary>지정한 테이블의 컬럼 정의, 제약 조건, 엔진별 테이블 옵션을 구조화해 반환한다.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; virtual; abstract;
    /// <summary>지정한 테이블의 외래 키마다 참조하는 테이블과 컬럼, 갱신·삭제 시 동작을 반환한다.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; virtual; abstract;
    /// <summary>지정한 테이블 또는 컬럼에 저장된 주석을 읽는다. 주석이 없거나 미지원이면 빈 문자열을 반환한다.</summary>
    function  GetComment(const AType, AName, ASubName: string): string; virtual; abstract;
    /// <summary>지정한 테이블 또는 컬럼의 주석을 저장한다.</summary>
    /// <param name="AType">대상 종류(<c>table</c> 또는 <c>column</c>).</param>
    /// <param name="AName">테이블 이름.</param>
    /// <param name="ASubName">컬럼 이름. 테이블 주석이면 빈 문자열.</param>
    /// <remarks>주의: 일반 ODBC provider에서는 주석 저장 요청이 적용되지 않는다.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); virtual; abstract;
    /// <summary>현재 접속에서 주석을 조회할 수 있는지 반환한다. SQLite는 주석 저장 테이블의 존재 여부를 확인한다.</summary>
    function  HasCommentTable: Boolean; virtual; abstract;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Json,
  System.Log,
  Data.DB,
  Data.Sql.Connection.Common,
  Data.Sql.QueryResult;
{$ENDREGION}

{ TBaseProvider }

{$REGION 'TBaseProvider'}
destructor TBaseProvider.Destroy;
begin
  FCommandRouter.Free;

  // FConnection(인터페이스)은 FDatabase 와 같은 인스턴스를 AOwnsDatabase=False 로
  // 참조한다. FDatabase.Free 전에 RC 를 떨궈 connection destructor 가 FDatabase 가
  // 살아있는 동안 실행되게 한다(파괴 순서 역전으로 인한 use-after-free 방지).
  // 주의: 바깥에서 아직 이 연결을 붙든 참조가 있으면(식 안의 숨은 임시 등) 위에서 놓아도 연결은 살아 있다 —
  //   데이터베이스를 해제하기 전에 떼어 내 그 연결이 나중에 해제될 때 없는 데이터베이스를 건드리지 않게 한다.
  var LDetach: IDbDetachable;
  if Supports(FConnection, IDbDetachable, LDetach) then
  begin
    LDetach.DetachDatabase;
    LDetach := nil;
  end;

  FConnection := nil;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

function TBaseProvider.CommentsSql: string;
begin
  Result := '';
end;

function TBaseProvider.CurrentSchemaSql: string;
begin
  Result := '';
end;

function TBaseProvider.OtherSchemaColumnsSql: string;
begin
  Result := '';
end;

procedure TBaseProvider.RegisterCommonCommands;
begin
  // 다른 스키마의 열 — [{"s":스키마,"t":테이블,"c":열,"d":형}, …] JSON 배열. 지원하지 않으면 "[]".
  FCommandRouter.Add('other_schema_columns',
    function(const AParams: string): string
    begin
      Result := '[]';
      var LSql := OtherSchemaColumnsSql;
      if LSql = '' then
        Exit;

      var LResult := FConnection.QueryResult(LSql);
      try
        if not LResult.Success then
        begin
          TLog.Instance.Warn(Format(SProviderOtherSchemaFailed, [LResult.ErrorMessage]), 'DB');
          Exit;
        end;

        var LArray := TJsonArray.Create;
        try
          for var LRow in LResult.Rows do
          begin
            if (Length(LRow) < 4) or (LRow[0] = NULL_MARKER) or (LRow[1] = NULL_MARKER) or
              (LRow[2] = NULL_MARKER) then
              Continue;

            var LItem := LArray.AddObject;
            LItem.S['s'] := LRow[0];
            LItem.S['t'] := LRow[1];
            LItem.S['c'] := LRow[2];
            if LRow[3] <> NULL_MARKER then
              LItem.S['d'] := LRow[3];
          end;

          Result := LArray.ToJSON;
        finally
          LArray.Free;
        end;
      finally
        LResult.Free;
      end;
    end);

  // 기본 스키마 이름 — 없거나 못 읽으면 빈 문자열.
  FCommandRouter.Add('current_schema',
    function(const AParams: string): string
    begin
      Result := '';
      var LSql := CurrentSchemaSql;
      if LSql = '' then
        Exit;

      TConnectionCommon.TryQueryStr(FConnection, LSql, Result);
      if Result = NULL_MARKER then
        Result := '';
    end);

  // 주석 일괄 조회 — [{"t":테이블,"c":열(테이블 자신이면 ""),"v":주석,"s":스키마(있으면)}, …]. 지원하지 않으면 "[]".
  FCommandRouter.Add('comments',
    function(const AParams: string): string
    begin
      Result := '[]';
      var LSql := CommentsSql;
      if LSql = '' then
        Exit;

      var LResult := FConnection.QueryResult(LSql);
      try
        if not LResult.Success then
        begin
          TLog.Instance.Warn(Format(SProviderCommentsFailed, [LResult.ErrorMessage]), 'DB');
          Exit;
        end;

        var LArray := TJsonArray.Create;
        try
          for var LRow in LResult.Rows do
          begin
            if Length(LRow) < 3 then
              Continue;

            // NULL 은 표식(NULL_MARKER)으로 온다 — 테이블 주석 행의 열 칸이 NULL 인 엔진이 있다.
            var LCells: TArray<string> := [LRow[0], LRow[1], LRow[2]];
            for var I := 0 to High(LCells) do
              if LCells[I] = NULL_MARKER then
                LCells[I] := '';

            if LCells[2] = '' then
              Continue;

            var LItem := LArray.AddObject;
            LItem.S['t'] := LCells[0];
            LItem.S['c'] := LCells[1];
            LItem.S['v'] := LCells[2];
            // 넷째 열(스키마)은 엔진이 주면 싣는다 — 두 스키마에 같은 이름의 테이블이 있을 때 가른다.
            if (Length(LRow) >= 4) and (LRow[3] <> NULL_MARKER) then
              LItem.S['s'] := LRow[3];
          end;

          Result := LArray.ToJSON;
        finally
          LArray.Free;
        end;
      finally
        LResult.Free;
      end;
    end);

  { 명시적 새로고침(F5 등) 경로 — 외부 프로세스의 스키마 변경 반영을 위해
    스키마 메타데이터 캐시를 강제 무효화한다. }
  FCommandRouter.Add('invalidate_schema_cache',
    function(const AParams: string): string
    begin
      InvalidateSchemaCache;
      Result := 'ok';
    end);
end;

function TBaseProvider.ListOf(const ASQL: string): IQueryResult;
begin
  Result := FConnection.Query(ASQL);
  if Result = nil then
    raise MetaError('');
  if not Result.Success then
    raise MetaError(Result.ErrorMessage);
end;

procedure TBaseProvider.InitCommandRouter;
begin
  FCommandRouter := TRouter<TProviderCommandFunc>.Create;
  RegisterCommonCommands;
  RegisterCommands;
end;

function TBaseProvider.GetColor: TDBColor;
begin
  Result := FColor;
end;

procedure TBaseProvider.SetColor(AValue: TDBColor);
begin
  FColor := AValue;
end;

function TBaseProvider.GetReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TBaseProvider.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue;
end;

function TBaseProvider.GetConnection: IDatabaseConnection;
begin
  Result := FConnection;
end;

function TBaseProvider.GetDialect: ISQLDialect;
begin
  Result := FDialect;
end;

function TBaseProvider.GetConnected: Boolean;
begin
  Result := (FDatabase <> nil) and DatabaseConnected;
end;

procedure TBaseProvider.Close;
begin
  if FDatabase <> nil then
    CloseDatabase;
end;

function TBaseProvider.SendCommand(const ACommand: string; const AParams: string): string;
var
  LHandler: TProviderCommandFunc;
begin
  Result := '';
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  if FCommandRouter.TryGet(ACommand, LHandler) then
    Result := LHandler(AParams);
end;

function TBaseProvider.GenerateSelect(const ATable: string; ALimit: Integer): string;
begin
  Result := BuildSelectSQL(FDialect, ATable, GetColumnNames(ATable), ALimit);
end;

function TBaseProvider.GenerateSelectAlias(const ATable: string): string;
var
  LHasComment: Boolean;
begin
  LHasComment := HasCommentTable;

  Result := BuildSelectAliasSQL(FDialect, ATable, GetColumnNames(ATable),
    function(ACol: string): string
    begin
      if LHasComment then
        Result := GetComment('column', ATable, ACol)
      else
        Result := '';
    end
  );
end;

function TBaseProvider.GenerateInsert(const ATable: string): string;
begin
  Result := BuildInsertSQL(FDialect, ATable, GetColumnNames(ATable));
end;

function TBaseProvider.GetRowKeyNames(const ATable: string): TArray<string>;
begin
  { another connection may have made the table anew: with a key of before, a statement changes several rows }
  InvalidateSchemaCache;

  { a deferrable key is checked at the commit: until then two rows may have the same one }
  var LDeferrable := False;
  for var LColumn in GetColumns(ATable) do
    LDeferrable := LDeferrable or LColumn.PKDeferrable;
  if not LDeferrable then
    Result := GetPKColumnNames(ATable);
  if Length(Result) > 0 then
    Exit;

  { rows with NULL in a unique column may be many: every column of the index must refuse it }
  var LRequired := TStringList.Create;
  try
    LRequired.UseLocale := False;
    LRequired.CaseSensitive := True;
    for var LColumn in GetColumns(ATable) do
      if LColumn.NotNull then
        LRequired.Add(LColumn.Name);

    for var LEntry in GetIndexes(ATable) do
    begin
      if not LEntry.IsUnique or LEntry.IsPartial or (Length(LEntry.Columns) = 0) then
        Continue;
      if (Length(Result) > 0) and (Length(Result) <= Length(LEntry.Columns)) then
        Continue;

      var LAllRequired := True;
      for var LName in LEntry.Columns do
        LAllRequired := LAllRequired and (LRequired.IndexOf(LName) >= 0);
      if LAllRequired then
        Result := LEntry.Columns;
    end;
  finally
    LRequired.Free;
  end;
end;

function TBaseProvider.GenerateUpdate(const ATable: string): string;
begin
  { first: it reads the table anew }
  var Keys := GetRowKeyNames(ATable);
  Result := BuildUpdateSQL(FDialect, ATable, GetColumnNames(ATable), Keys);
end;

function TBaseProvider.GenerateDelete(const ATable: string): string;
begin
  Result := BuildDeleteSQL(FDialect, ATable, GetRowKeyNames(ATable));
end;

function TBaseProvider.GetRowCount(const ATable: string): Int64;
begin
  Result := -1;
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  { 셀 수 없는 표(권한, 사라진 표)는 모름(-1)이다: QueryInt 는 실패를 알린다 }
  try
    Result := FConnection.QueryInt(
      'SELECT COUNT(*) FROM ' + FDialect.QuoteIdentifier(ATable));
  except
    on EDatabaseError do
      Result := -1;
  end;
end;

function TBaseProvider.BuildDistinctSql(const ATable, AColumn: string; ASampleRows: Integer): string;
begin
  var LCol := FDialect.QuoteIdentifier(AColumn);
  var LFrom := FDialect.QuoteIdentifier(ATable);

  if ASampleRows <= 0 then
  begin
    Exit('SELECT DISTINCT ' + LCol + ' FROM ' + LFrom + ' WHERE ' + LCol + ' IS NOT NULL');
  end;

  var LSample := FDialect.BuildSelectLimit(
    'SELECT ' + LCol + ' FROM ' + LFrom + ' WHERE ' + LCol + ' IS NOT NULL', ASampleRows);
  Result := 'SELECT DISTINCT ' + LCol + ' FROM (' + LSample + ') lumi_sample';
end;

function TBaseProvider.GetDistinctValues(const ATable, AColumn: string; ALimit: Integer;
  ASampleRows: Integer): TArray<string>;
var
  LSQL: string;
  LQR: IQueryResult;
begin
  Result := [];
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  LSQL := BuildDistinctSql(ATable, AColumn, ASampleRows);

  LQR := FConnection.Query(FDialect.BuildSelectLimit(LSQL, ALimit));
  if (LQR <> nil) and LQR.Success and LQR.IsSelect then
  begin
    SetLength(Result, LQR.RowCount);
    for var I := 0 to LQR.RowCount - 1 do
      Result[I] := LQR.GetCell(0, I);
  end;
end;

{$ENDREGION}

end.
