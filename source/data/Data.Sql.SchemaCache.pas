/// <summary>
///   서버 DB(PostgreSQL/MySQL/ODBC/Oracle) Database 래퍼 공통 스키마 캐시.
///   각 *.Database.pas 가 복사·붙여넣기로 들고 있던 캐시 스캐폴딩
///   (5개 캐시 딕셔너리 + 테이블 목록 + 크리티컬 섹션 + 세대 카운터 +
///    Invalidate* + 메서드별 lock-capture-store 댄스) 을 추출한 것.
///   SQLite 는 단일 FMetaCS 로 메서드 본문 전체를 감싸는 다른 락 모델을
///   쓰므로 의도적으로 제외 — SQLite 캐시는 Data.Sql.SQLite.Database 에 그대로 둔다.
///   동작 불변식:
///   - GetOrLoad 는 캐시 적중 시 캐시값 반환, 미적중 시 현재 세대(LGen)를
///     캡처하고 락을 풀어 ALoader 를 호출 — ALoader 가 DLL 호출 + JSON 파싱.
///   - 적재 시점에 세대가 달라졌으면(중간에 무효화 발생) 적재를 포기해
///     stale 캐시를 막는다. 이 "세대 불변 시에만 저장" 규칙은 최근 버그 수정
///     결과이므로 정확히 보존한다.
/// </summary>
unit Data.Sql.SchemaCache;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.SyncObjsExt;
{$ENDREGION}

type
  /// <summary>
  ///   스키마 캐시 로더 콜백. var AResult 에 결과를 채우고, 그 결과를
  ///   캐시에 저장할지 여부를 Boolean 으로 반환한다 (False = 부분 결과 — 저장 안 함).
  ///   익명 메서드(reference to)는 var 파라미터를 지원하므로 결과를 값 복사 없이
  ///   전달할 수 있다.
  /// </summary>
  TSchemaLoader<T> = reference to function(var AResult: T): Boolean;

  /// <summary>
  ///   테이블 이름을 캐시 키로 바꾸는 방식. 엔진이 테이블 이름의 대소문자를 가리는지에 맞춘다.
  ///   <c>skcFold</c> 는 대소문자를 가리지 않는 엔진(MSSQL)용으로 대문자로 접어 한 테이블을
  ///   한 키로 모으고, <c>skcExact</c> 는 가리는 엔진(PostgreSQL·Oracle, 리눅스의 MySQL)용으로 받은 이름을 그대로 키로 쓴다.
  /// </summary>
  /// <remarks>
  ///   주의: PostgreSQL 에서 받는 이름은 카탈로그에 적힌 이름이다(메타 조회가 <c>table_name = $1</c> 로
  ///   그대로 비교한다). 따옴표 없는 식별자처럼 소문자로 다시 접으면 <c>"Users"</c> 의 결과가
  ///   <c>users</c> 의 키에 담겨 두 테이블이 서로의 컬럼을 돌려준다.
  /// </remarks>
  TSchemaKeyCase = (
    skcFold,   // 대문자로 접는다
    skcExact   // 그대로 쓴다
  );

  /// <summary>
  ///   서버 DB Database 래퍼용 스키마 메타데이터 캐시.
  ///   5개 테이블별 캐시(컬럼/인덱스/FK/트리거/테이블상세)는 서버 4개 엔진이
  ///   동일한 TSCNav* 타입을 쓰므로 구체 타입 딕셔너리로 직접 소유한다.
  ///   테이블 목록은 단일 엔트리이므로 별도 필드로 관리.
  /// </summary>
  TSchemaCache = class
  private
    FCS: TLock;
    FGen: Int64;
    FKeyCase: TSchemaKeyCase;
    FColumns: TDictionary<string, TArray<TNavColumnInfo>>;
    FForeignKeys: TDictionary<string, TArray<TNavForeignKeyInfo>>;
    FIndexes: TDictionary<string, TArray<TNavIndexInfo>>;
    FTableInfo: TDictionary<string, TNavTableDetail>;
    FTriggers: TDictionary<string, TArray<TNavTriggerInfo>>;
    FTables: TArray<TNavTableInfo>;
    FTablesValid: Boolean;
  public
    /// <summary>캐시를 만든다.</summary>
    /// <param name="AKeyCase">테이블 이름을 키로 바꾸는 방식. 엔진의 대소문자 규칙에 맞춘다.</param>
    constructor Create(AKeyCase: TSchemaKeyCase = skcFold);
    destructor Destroy; override;

    /// <summary>테이블 이름을 주어진 방식의 캐시 키로 바꾼다.</summary>
    /// <param name="ATable">테이블 이름</param>
    /// <param name="AKeyCase">키를 만드는 방식</param>
    /// <returns>캐시 키</returns>
    class function MakeKey(const ATable: string; AKeyCase: TSchemaKeyCase): string; static;
    /// <summary>테이블 이름을 이 캐시의 키로 바꾼다. <see cref="GetOrLoad"/> 의 키는 이것으로 만든다.</summary>
    /// <param name="ATable">테이블 이름</param>
    /// <returns>캐시 키</returns>
    function KeyOf(const ATable: string): string;

    /// <summary>
    ///   스키마 메타데이터 캐시를 전체 무효화합니다 (모든 테이블).
    ///   DDL 실행 후 / 연결 종료 시 / 명시적 새로고침 시 호출.
    /// </summary>
    procedure InvalidateAll;
    /// <summary>
    ///   특정 테이블의 스키마 메타데이터 캐시만 무효화합니다.
    ///   테이블 목록 캐시도 함께 무효화 (테이블 추가/삭제 가능성).
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    procedure InvalidateTable(const ATable: string);

    /// <summary>
    ///   테이블별 메타데이터를 캐시에서 가져오거나, 미적중 시 ALoader 로
    ///   적재합니다. 락 → 캐시 적중 시 캐시값 반환 → 미적중 시 현재 세대 캡처 →
    ///   언락 → ALoader 호출(DLL 호출 + JSON 파싱) → 락 → 세대가 그대로면서
    ///   ALoader 가 True 를 반환했을 때만 저장 → 언락.
    ///   ALoader 는 var Result 에 결과를 채우고 "캐시에 저장할지" 를 Boolean 으로
    ///   반환한다. 이로써 원본의 두 가지 비저장 경로(LArr=nil 조기 종료, 예외 후
    ///   ODS 로깅)를 정확히 보존한다 — ALoader 가 False 를 반환하면 부분 결과를
    ///   그대로 돌려주되 캐시에는 적재하지 않는다.
    /// </summary>
    /// <param name="ADict">
    ///   대상 캐시 딕셔너리 (이 인스턴스 소유 필드 중 하나)
    /// </param>
    /// <param name="AKey">
    ///   캐시 키 (<see cref="KeyOf"/> 로 만든 것)
    /// </param>
    /// <param name="ALoader">
    ///   미적중 시 var Result 를 채우고 저장 여부를 반환하는 콜백
    /// </param>
    /// <returns>
    ///   캐시값 또는 새로 적재된 값
    /// </returns>
    function GetOrLoad<T>(ADict: TDictionary<string, T>; const AKey: string; const ALoader: TSchemaLoader<T>): T;

    /// <summary>
    ///   테이블 목록을 캐시에서 가져오거나, 미적중 시 ALoader 로 적재합니다.
    ///   GetOrLoad 와 동일한 세대 불변 + 저장 여부 규칙을 따른다.
    /// </summary>
    /// <param name="ALoader">
    ///   var Result 를 채우고 저장 여부를 반환하는 콜백
    /// </param>
    /// <returns>
    ///   캐시된 테이블 목록 또는 새로 적재된 목록
    /// </returns>
    function GetOrLoadTables(const ALoader: TSchemaLoader<TArray<TNavTableInfo>>): TArray<TNavTableInfo>;

    /// <summary>
    ///   테이블 컬럼 캐시 딕셔너리.
    /// </summary>
    property Columns: TDictionary<string, TArray<TNavColumnInfo>> read FColumns;
    /// <summary>
    ///   테이블 외래 키 캐시 딕셔너리.
    /// </summary>
    property ForeignKeys: TDictionary<string, TArray<TNavForeignKeyInfo>> read FForeignKeys;
    /// <summary>
    ///   테이블 인덱스 캐시 딕셔너리.
    /// </summary>
    property Indexes: TDictionary<string, TArray<TNavIndexInfo>> read FIndexes;
    /// <summary>
    ///   테이블 통합 상세 캐시 딕셔너리.
    /// </summary>
    property TableInfo: TDictionary<string, TNavTableDetail> read FTableInfo;
    /// <summary>
    ///   테이블 트리거 캐시 딕셔너리.
    /// </summary>
    property Triggers: TDictionary<string, TArray<TNavTriggerInfo>> read FTriggers;
  end;

implementation

{$REGION 'TSchemaCache'}
constructor TSchemaCache.Create(AKeyCase: TSchemaKeyCase);
begin
  inherited Create;

  FGen := 0;
  FKeyCase := AKeyCase;
  FTables := nil;
  FTablesValid := False;
  FColumns := TDictionary<string, TArray<TNavColumnInfo>>.Create;
  FForeignKeys := TDictionary<string, TArray<TNavForeignKeyInfo>>.Create;
  FIndexes := TDictionary<string, TArray<TNavIndexInfo>>.Create;
  FTriggers := TDictionary<string, TArray<TNavTriggerInfo>>.Create;
  FTableInfo := TDictionary<string, TNavTableDetail>.Create;
end;

destructor TSchemaCache.Destroy;
begin
  FColumns.Free;
  FForeignKeys.Free;
  FIndexes.Free;
  FTriggers.Free;
  FTableInfo.Free;

  inherited;
end;

class function TSchemaCache.MakeKey(const ATable: string; AKeyCase: TSchemaKeyCase): string;
begin
  if AKeyCase = skcExact then
  begin
    Exit(ATable);
  end;

  Result := UpperCase(ATable);
end;

function TSchemaCache.KeyOf(const ATable: string): string;
begin
  Result := MakeKey(ATable, FKeyCase);
end;

procedure TSchemaCache.InvalidateAll;
begin
  FCS.Enter;
  try
    FTables := nil;
    FTablesValid := False;
    FColumns.Clear;
    FForeignKeys.Clear;
    FIndexes.Clear;
    FTriggers.Clear;
    FTableInfo.Clear;
    { 세대 증가 — 진행 중인 fetch 가 이후 stale 데이터를 적재하지 못하게 한다. }
    Inc(FGen);
  finally
    FCS.Leave;
  end;
end;

procedure TSchemaCache.InvalidateTable(const ATable: string);
var
  LKey: string;
begin
  LKey := KeyOf(ATable);

  FCS.Enter;
  try
    FColumns.Remove(LKey);
    FForeignKeys.Remove(LKey);
    FIndexes.Remove(LKey);
    FTriggers.Remove(LKey);
    FTableInfo.Remove(LKey);
    { 테이블 목록은 단일 테이블 변경으로도 무효해질 수 있음 (RENAME 등). }
    FTables := nil;
    FTablesValid := False;
    { 세대 증가 — 진행 중인 fetch 가 이후 stale 데이터를 적재하지 못하게 한다. }
    Inc(FGen);
  finally
    FCS.Leave;
  end;
end;

function TSchemaCache.GetOrLoad<T>(ADict: TDictionary<string, T>; const AKey: string; const ALoader: TSchemaLoader<T>): T;
var
  LGen: Int64;
  LStore: Boolean;
begin
  { 캐시 적중 — DLL 호출/JSON 파싱 생략. 미적중 시 현재 세대 캡처.
    적중 체크는 순수 읽기라 공유(read) 락 — 다중 reader 동시 진행, writer(Invalidate/store)만 배타. }
  FCS.EnterRead;
  try
    if ADict.TryGetValue(AKey, Result) then
      Exit;
    LGen := FGen;
  finally
    FCS.LeaveRead;
  end;

  { 락 밖에서 DLL 호출 + JSON 파싱. ALoader 가 Result 를 채우고 저장 여부 반환. }
  LStore := ALoader(Result);

  { 적재 — DLL 호출 중 무효화가 없었고(세대 불변) ALoader 가 저장을 지시했을 때만. }
  if LStore then
  begin
    FCS.Enter;
    try
      if LGen = FGen then
        ADict.AddOrSetValue(AKey, Result);
    finally
      FCS.Leave;
    end;
  end;
end;

function TSchemaCache.GetOrLoadTables(const ALoader: TSchemaLoader<TArray<TNavTableInfo>>): TArray<TNavTableInfo>;
var
  LGen: Int64;
  LStore: Boolean;
begin
  { 캐시 적중 — DLL 호출/JSON 파싱 생략. 미적중 시 현재 세대 캡처.
    적중 체크는 순수 읽기라 공유(read) 락 — 다중 reader 동시 진행, writer(Invalidate/store)만 배타. }
  FCS.EnterRead;
  try
    if FTablesValid then
      Exit(FTables);
    LGen := FGen;
  finally
    FCS.LeaveRead;
  end;

  { 락 밖에서 DLL 호출 + JSON 파싱. ALoader 가 Result 를 채우고 저장 여부 반환. }
  LStore := ALoader(Result);

  { 적재 — DLL 호출 중 무효화가 없었고(세대 불변) ALoader 가 저장을 지시했을 때만. }
  if LStore then
  begin
    FCS.Enter;
    try
      if LGen = FGen then
      begin
        FTables := Result;
        FTablesValid := True;
      end;
    finally
      FCS.Leave;
    end;
  end;
end;

{$ENDREGION}

end.
