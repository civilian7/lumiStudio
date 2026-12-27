/// <summary>
///   MyBatis 스타일 SQL 매퍼. 외부 XML 파일에 SQL 을 두고 dynamic SQL +
///     named parameter 바인딩을 지원한다.
///   지원 요소:
///     <c>&lt;mapper namespace=&quot;&quot;&gt;</c> · <c>&lt;sql id=&quot;&quot;&gt;</c> · <c>&lt;include refid=&quot;&quot;/&gt;</c>
///     <c>&lt;select|insert|update|delete id=&quot;&quot;&gt;</c>
///     <c>&lt;if test=&quot;&quot;&gt;</c> · <c>&lt;choose&gt;</c>+<c>&lt;when&gt;</c>/<c>&lt;otherwise&gt;</c>
///     <c>&lt;where&gt;</c>(선행 AND/OR 제거) · <c>&lt;set&gt;</c>(말미 , 제거) · <c>&lt;trim&gt;</c>(prefix/suffix/overrides)
///     <c>&lt;foreach collection item open close separator&gt;</c>
///   파라미터:
///     <c>#{name}</c> → <c>:name</c> 바인딩(안전, 자동 escape) — 값은 dictionary 조회
///     <c>${name}</c> → 직접 치환(주의: SQL injection) — 테이블·컬럼 이름 전용
///   test 식(OGNL 부분집합):
///     값 truthy : <c>name</c> (있고 not null + 빈 문자열·0 아님)
///     비교       : <c>name == null</c> · <c>!= null</c> · <c>== &apos;txt&apos;</c> · <c>&gt; 0</c> · <c>&gt;=</c> · <c>&lt;</c> · <c>&lt;=</c> · <c>!=</c>
///     논리       : <c>and</c>/<c>or</c>/<c>!</c> · 괄호 그룹
/// </summary>
unit Data.Sql.MyBatis;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.RegularExpressions,
  Data.DB,
  Data.Sql.Provider,
  Data.Sql.QueryResult;
{$ENDREGION}

resourcestring
  SOperatorMissingOperand = '연산자 %s 뒤에 피연산자가 없습니다';
  SUnknownSqlFragment = '알 수 없는 <sql> fragment: %s';
  SCircularIncludeDetected = '순환 <include> 감지됨: %s';
  SElementMissingIdAttribute = '<%s> 에 id 속성이 없습니다';
  SSubstitutionNotAllowed = '${%s} 의 값 "%s" 은 허용되지 않습니다(허용 목록 또는 식별자 [ASC|DESC] 만 가능)';
  SStatementNotFound = 'statement "%s" 없음';
  SXmlDocumentCreateFailed = 'XML 문서 생성 실패';
  SXmlParseError = 'XML 파싱 오류 (%d): %s';
  SMapperXmlRootElementMissing = '매퍼 XML 에 루트 엘리먼트가 없습니다';
  SSingleStatementMapperMultipleRoots = '단일 statement 매퍼에 루트가 2개 이상입니다';
  SRootElementMustBeMapper = '루트 엘리먼트는 <mapper> 여야 하는데 <%s> 입니다';
  SUnknownStatement = '알 수 없는 statement: %s';
  SStatementLostCondition = 'statement "%s": 조건이 모두 빠져 WHERE 없는 UPDATE·DELETE 가 되었습니다. 모든 행을 바꾸는 문장은 조건 없이 따로 쓰거나 AllowsAllRows 를 켜세요';

type
  /// <summary>매퍼 XML 로드, statement 조회 및 동적 SQL 처리 중 발생하는 오류.</summary>
  EMyBatisError = class(Exception);

  /// <summary>
  ///   매퍼 statement 의 종류. 원본 XML 태그명(select/insert/update/delete)으로부터 채워진다.
  /// </summary>
  TMyBatisStmtKind = (
    skSelect,
    skInsert,
    skUpdate,
    skDelete
  );

  /// <summary>
  ///   파라미터 dictionary. test 식 평가에도 사용.
  /// </summary>
  TMyBatisParams = class
  strict private
    FLists: TDictionary<string, TArray<TParamValue>>;
    FValues: TDictionary<string, TParamValue>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>지정한 이름에 SQL 바인딩용 텍스트를 저장한다.</summary>
    procedure SetStr(const AName, AValue: string);
    /// <summary>지정한 이름에 64비트 정수 파라미터를 저장한다.</summary>
    procedure SetInt(const AName: string; AValue: Int64);
    /// <summary>지정한 이름에 불리언 파라미터를 저장한다. 내부 정수 값은 True 면 1, False 면 0 이다.</summary>
    procedure SetBool(const AName: string; AValue: Boolean);
    /// <summary>지정한 이름에 배정밀도 실수 파라미터를 저장한다.</summary>
    procedure SetFloat(const AName: string; AValue: Double);
    /// <summary>지정한 이름에 바인딩할 날짜와 시각을 저장한다.</summary>
    procedure SetDateTime(const AName: string; AValue: TDateTime);
    /// <summary>지정한 이름에 바이트 배열을 Blob 파라미터로 저장한다.</summary>
    /// <remarks>주의: 입력 배열을 공유하므로 저장 후 배열의 바이트를 수정하면 바인딩 값도 바뀐다.</remarks>
    procedure SetBlob(const AName: string; const AData: TBytes);
    /// <summary>지정한 이름을 SQL NULL 을 바인딩하는 파라미터로 등록한다.</summary>
    procedure SetNull(const AName: string);
    /// <summary>
    ///   범용 파라미터 설정. 이미 만들어진 <see cref="TParamValue"/> 를 타입 분기 없이 그대로 저장한다
    ///   (예: Blob 등 전용 Set 메서드가 없는 값이나, 외부 브리지가 이미 값 종류를 판별해 둔 경우).
    /// </summary>
    /// <param name="AName">파라미터 키. <c>AValue.Name</c> 은 무시되고 이 이름으로 저장된다.</param>
    /// <param name="AValue">저장할 값(Kind 포함 그대로 보존).</param>
    procedure SetParam(const AName: string; const AValue: TParamValue);
    /// <summary>
    ///   foreach 용 컬렉션. 항목은 텍스트로 저장(편의).
    /// </summary>
    procedure SetList(const AName: string; const AItems: TArray<string>); overload;
    /// <summary><c>&lt;foreach&gt;</c> 에서 순회할 정수 컬렉션을 입력 순서대로 저장한다.</summary>
    procedure SetList(const AName: string; const AItems: TArray<Int64>); overload;
    /// <summary>
    ///   범용 foreach 컬렉션. 항목을 <see cref="TParamValue"/> 그대로 저장해 Blob 을 포함한
    ///   모든 파라미터 종류를 <c>&lt;foreach&gt;</c> 로 순회할 수 있게 한다.
    /// </summary>
    /// <param name="AName">컬렉션 키(<c>&lt;foreach collection=""&gt;</c> 와 매칭).</param>
    /// <param name="AValues">순서대로 바인딩될 값 배열.</param>
    procedure SetListValues(const AName: string; const AValues: TArray<TParamValue>);

    /// <summary>지정한 이름으로 단일 값이나 컬렉션이 등록돼 있으면 True 를 반환한다.</summary>
    function Has(const AName: string): Boolean;
    /// <summary>지정한 이름으로 컬렉션이 등록돼 있으면 True 를 반환한다. 빈 컬렉션도 포함한다.</summary>
    function HasList(const AName: string): Boolean;
    /// <summary>지정한 이름의 단일 값이 없거나 SQL NULL 이면 True 를 반환한다.</summary>
    /// <remarks>주의: 같은 이름으로 컬렉션만 등록돼 있으면 <c>Has</c> 와 <c>IsNull</c> 이 모두 True 를 반환한다.</remarks>
    function IsNull(const AName: string): Boolean;
    /// <summary>등록된 단일 값을 <c>AValue</c> 에 담고 True 를 반환한다. SQL NULL 도 조회된다.</summary>
    function TryGet(const AName: string; out AValue: TParamValue): Boolean;
    /// <summary>등록된 컬렉션을 <c>AItems</c> 에 담고 True 를 반환한다. 빈 컬렉션도 조회된다.</summary>
    function TryGetList(const AName: string; out AItems: TArray<TParamValue>): Boolean;

    /// <summary>불리언과 정수는 0 이 아니면 True 이고, 텍스트는 대소문자 구분 없이 <c>true</c> 이거나 <c>1</c> 이면 True 이다. 단일 값이 없거나 지원하지 않는 타입이면 기본값을 반환한다.</summary>
    /// <remarks>주의: SQL NULL 과 그 밖의 텍스트는 기본값과 관계없이 False 를 반환한다.</remarks>
    function AsBool(const AName: string; ADefault: Boolean = False): Boolean;
    /// <summary>실수·정수·불리언을 실수로 읽고, 텍스트는 소수점 문자 <c>.</c> 로 해석한다. 값이 없거나 변환할 수 없으면 기본값을 반환한다.</summary>
    function AsFloat(const AName: string; ADefault: Double = 0): Double;
    /// <summary>정수·불리언을 정수로 읽고, 실수는 소수부를 버리며, 텍스트는 정수로 해석한다. 값이 없거나 지원하지 않는 타입 또는 해석할 수 없는 텍스트면 기본값을 반환한다.</summary>
    function AsInt(const AName: string; ADefault: Int64 = 0): Int64;
    /// <summary>단일 값을 문자열로 읽고, 불리언은 <c>true</c> 또는 <c>false</c> 로 표시한다. 단일 값이 없으면 기본값을 반환한다.</summary>
    /// <remarks>주의: SQL NULL 은 기본값과 관계없이 빈 문자열을 반환한다.</remarks>
    function AsString(const AName: string; const ADefault: string = ''): string;
  end;

  /// <summary>
  ///   <c>&lt;resultMap&gt;</c> 의 <c>&lt;result&gt;</c> 항목 하나 — 컬럼명 → 필드 별칭 + 타입 힌트.
  /// </summary>
  TResultMapping = record
    /// <summary>DB 컬럼명.</summary>
    Column: string;
    /// <summary>대상 필드명(별칭).</summary>
    Prop: string;
    /// <summary>javaType 힌트로부터 변환된 타입. 힌트가 없거나 알 수 없으면 ftUnknown.</summary>
    FieldType: TFieldType;
  end;

  /// <summary>
  ///   MyBatis 매퍼 facade. 한 인스턴스에 여러 mapper 파일 로드 가능.
  /// </summary>
  TMyBatis = class
  private
    FStatements: TObjectDictionary<string, TObject>;   // string → TNode (root)
    FFragments: TObjectDictionary<string, TObject>;    // sql fragments
    FKinds: TDictionary<string, TMyBatisStmtKind>;   // 'namespace.id' → statement kind
    FResultMaps: TDictionary<string, TArray<TResultMapping>>;   // 'namespace.resultMapId' → 매핑 배열
    FStmtResultMap: TDictionary<string, string>;                  // statement fqId → resultMap fqId
    FAllowsAllRows: Boolean;
    FDatabaseId: string;
    FSpecific: TDictionary<string, Boolean>;   // fqId → a databaseId statement took the place
    procedure RegisterNode(const ANamespace, AId, AKind: string; ANode: TObject; AAllowEmptyId: Boolean = False;
      const AResultMapRef: string = ''; const ADatabaseId: string = '');
    function ResolveId(const ANamespace, ARef: string): string;
    procedure ParseMapper(const AXml: string);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>
    ///   이 매퍼가 돌 DB 종류(sqlite, postgresql, mysql, oracle, sqlserver, odbc). Xml 을 읽기 전에 정한다:
    ///   <c>databaseId=".."</c> 가 붙은 문장은 일치할 때만 등록되고 같은 id 의 일반 문장보다 우선한다.
    /// </summary>
    property DatabaseId: string read FDatabaseId write FDatabaseId;
    /// <summary>
    ///   <c>&lt;where&gt;</c> 나 <c>&lt;if&gt;</c> 안의 조건이 모두 빠져 WHERE 가 없어진 UPDATE·DELETE 를 허락한다.
    ///   기본은 False 이고 그런 문장은 <see cref="EMyBatisError"/> 를 낸다. 처음부터 WHERE 를 쓰지 않은 문장은 이 값과 관계없이
    ///   그대로 나온다.
    /// </summary>
    property AllowsAllRows: Boolean read FAllowsAllRows write FAllowsAllRows;

    /// <summary>
    ///   매퍼 XML 파일 로드. UTF-8 가정. 루트가 <c>&lt;mapper&gt;</c> 이면 그 자식 statement 들을,
    ///   루트가 곧바로 <c>&lt;select|insert|update|delete&gt;</c> 하나면 단일 statement 로 등록한다
    ///   (이 경우 id 는 빈 문자열).
    /// </summary>
    procedure LoadMapperFile(const AFilePath: string);
    /// <summary>
    ///   매퍼 XML 문자열 로드. 단일 statement 루트 지원은 <see cref="LoadMapperFile"/> 참조.
    /// </summary>
    /// <exception cref="EMyBatisError">
    ///   루트가 <c>&lt;mapper&gt;</c> 도 아니고 단일 statement 태그도 아니거나,
    ///   단일 statement 모드인데 루트가 2개 이상이면 발생
    /// </exception>
    procedure LoadMapperString(const AXml: string);

    /// <summary>
    ///   statement id 로 등록된 statement 의 종류(select/insert/update/delete)를 조회한다.
    /// </summary>
    /// <param name="AStmtId">'namespace.id' (단일 statement 모드는 빈 문자열)</param>
    /// <returns>등록된 statement 의 종류</returns>
    /// <exception cref="EMyBatisError">AStmtId 로 등록된 statement 가 없으면 발생</exception>
    function StatementKind(const AStmtId: string): TMyBatisStmtKind;

    /// <summary>
    ///   statement id 가 이 매퍼에 등록돼 있는지 조회한다. 예외를 던지지 않는 존재 확인용.
    /// </summary>
    /// <param name="AStmtId">'namespace.id' (단일 statement 모드는 빈 문자열)</param>
    /// <returns>등록돼 있으면 True.</returns>
    function HasStatement(const AStmtId: string): Boolean;

    /// <summary>
    ///   statement 트리에 등장하는 모든 <c>#{name}</c> 파라미터 이름을 등장 순서·중복제거로 정적 수집한다.
    ///     dynamic SQL(<c>&lt;if&gt;</c>/<c>&lt;choose&gt;</c>/<c>&lt;foreach&gt;</c> 등) 은 조건을 평가하지
    ///     않고 모든 분기를 방문하므로, 결과는 "이 statement 를 실행할 때 나올 수 있는 모든 파라미터 이름"의
    ///     상집합(superset)이다. <c>&lt;foreach&gt;</c> 의 item 별칭은 루프 지역 변수라 제외하고, 대신
    ///     collection 이름(외부 파라미터)을 포함한다.
    /// </summary>
    /// <param name="AStmtId">'namespace.id' (단일 statement 모드는 빈 문자열)</param>
    /// <returns>등장 순서대로 중복 제거된 파라미터 이름 배열.</returns>
    /// <exception cref="EMyBatisError">AStmtId 로 등록된 statement 가 없으면 발생</exception>
    function StatementParamNames(const AStmtId: string): TArray<string>;

    /// <summary>
    ///   statement id 에 연결된 <c>&lt;resultMap&gt;</c> 의 컬럼→필드 매핑을 조회한다.
    /// </summary>
    /// <param name="AStmtId">'namespace.id' (단일 statement 모드는 빈 문자열)</param>
    /// <returns>매핑 배열. statement 가 resultMap 을 참조하지 않으면 빈 배열.</returns>
    function ResultMapOf(const AStmtId: string): TArray<TResultMapping>;

    /// <summary>
    ///   statement id 로 동적 SQL 을 빌드. 외부 params 와 함께 ordered 바인딩 반환.
    /// </summary>
    /// <param name="AStmtId">
    ///   'namespace.id' 또는 같은 namespace 안이면 'id'
    /// </param>
    /// <param name="AParams">
    ///   파라미터 (#{} 와 test 식 평가에 사용)
    /// </param>
    /// <param name="AOutParams">
    ///   SQL 의 :name placeholder 순서대로 채워진 바인딩 배열
    /// </param>
    function BuildSQL(const AStmtId: string; AParams: TMyBatisParams; out AOutParams: TArray<TParamValue>): string;

    /// <summary>
    ///   SELECT 실행 + 풀 결과.
    /// </summary>
    function Query(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): TQueryResult;
    /// <summary>
    ///   단일 정수 셀 조회.
    /// </summary>
    function QueryInt(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): Int64;
    /// <summary>
    ///   INSERT/UPDATE/DELETE 를 실행하고 바꾼 행 수를 돌려준다. 파라미터가 없는 여러 문장이면 모두 실행하고 -1(알 수 없음)이다. 행을 읽기만 하는 문장도 -1 이다.
    /// </summary>
    /// <exception cref="EDatabaseError">문장이 실패함</exception>
    function Execute(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): Int64;
  end;

  /// <summary>
  ///   프로세스 전역 매퍼 레지스트리(싱글톤). 앱 초기화 시점에 매퍼 XML 을 한 번(또는 여러 번)
  ///   로드해두면, 이후 어디서든 <see cref="Instance"/> 로 같은 누적 <see cref="TMyBatis"/> 에 접근한다.
  ///   스레드 안전성: <see cref="LoadFolder"/> / <see cref="LoadString"/> / <see cref="Clear"/> 는
  ///   앱 초기화 구간에서 단일 스레드로만 호출한다. 조회(<see cref="Mapper"/> / <see cref="HasStatement"/>)는
  ///   로드가 모두 끝난 뒤 값이 더 이상 바뀌지 않는다는 전제 하에서만 다중 스레드로 안전하다 —
  ///   로드와 조회를 동시에 수행하는 것은 지원하지 않는다.
  /// </summary>
  TMyBatisRegistry = class
  strict private
    class var FInstance: TMyBatisRegistry;

    class constructor Create;
    class destructor Destroy;
  private
    FMb: TMyBatis;
    FSources: TList<string>;                          // 읽은 매퍼 XML 들(읽은 순서)
    FForDatabase: TObjectDictionary<string, TMyBatis>;  // DB 종류별로 읽은 매퍼(databaseId 적용)
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>프로세스 전역 싱글톤 인스턴스.</summary>
    class function Instance: TMyBatisRegistry;

    /// <summary>
    ///   지정 폴더 바로 아래의 <c>*.xml</c> 파일을 모두(하위 폴더 제외) 순회하며 매퍼로 로드해
    ///   기존에 누적된 매퍼에 추가한다.
    /// </summary>
    /// <param name="AFolder">매퍼 XML 파일들이 있는 폴더 경로.</param>
    /// <exception cref="EDirectoryNotFoundException">폴더가 없으면 발생.</exception>
    /// <exception cref="EMyBatisError">XML 파싱 실패 시 발생.</exception>
    procedure LoadFolder(const AFolder: string);
    /// <summary>
    ///   매퍼 XML 문자열 하나를 로드해 기존에 누적된 매퍼에 추가한다.
    /// </summary>
    /// <param name="AXml">매퍼 XML 전체 내용.</param>
    /// <exception cref="EMyBatisError">XML 파싱 실패 시 발생.</exception>
    procedure LoadString(const AXml: string);
    /// <summary>
    ///   누적된 매퍼를 모두 비운다(내부 <see cref="TMyBatis"/> 를 새로 만들어 교체).
    /// </summary>
    /// <remarks>
    ///   이전에 <see cref="Mapper"/> 로 얻어둔 참조는 이 호출 이후 무효(dangling)가 된다.
    /// </remarks>
    procedure Clear;

    /// <summary>누적된 전역 매퍼 인스턴스. 소유권은 레지스트리에 있으므로 호출측에서 Free 하지 않는다.</summary>
    /// <remarks>
    ///   반환값은 레지스트리 소유 참조다. <see cref="Clear"/> 를 호출하면 내부 매퍼가 재생성되므로,
    ///   Clear 이전에 얻어둔 이 참조는 무효(dangling)가 된다 — 매번 Mapper 를 다시 얻어 사용하라.
    /// </remarks>
    function Mapper: TMyBatis;
    /// <summary>
    ///   DB 종류(<c>sqlite</c>, <c>postgresql</c> ..)에 맞춰 읽은 매퍼: <c>databaseId</c> 가 붙은 문장은 이 DB 일 때만
    ///   들어가고 같은 id 의 일반 문장보다 앞선다. 로드가 끝난 뒤 처음 부를 때 만들어 두고 쓴다.
    /// </summary>
    function MapperFor(const ADatabaseId: string): TMyBatis;
    /// <summary>statement id 가 전역 매퍼에 등록돼 있는지 조회한다.</summary>
    /// <param name="AStmtId">'namespace.id' (단일 statement 모드는 빈 문자열)</param>
    function HasStatement(const AStmtId: string): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Character,
  System.Generics.Defaults,
  System.Xml.Api,
  Data.Sql.Connection.Base,
  Data.Sql.Connection.Common,
  System.Lang;
{$ENDREGION}

{$REGION 'TMyBatisParams'}
constructor TMyBatisParams.Create;
begin
  inherited;

  FValues := TDictionary<string, TParamValue>.Create;
  FLists := TDictionary<string, TArray<TParamValue>>.Create;
end;

destructor TMyBatisParams.Destroy;
begin
  FLists.Free;
  FValues.Free;

  inherited;
end;

procedure TMyBatisParams.SetStr(const AName, AValue: string);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromText(AName, AValue));
end;

procedure TMyBatisParams.SetInt(const AName: string; AValue: Int64);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromInt(AName, AValue));
end;

procedure TMyBatisParams.SetBool(const AName: string; AValue: Boolean);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromBool(AName, AValue));
end;

procedure TMyBatisParams.SetFloat(const AName: string; AValue: Double);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromFloat(AName, AValue));
end;

procedure TMyBatisParams.SetDateTime(const AName: string; AValue: TDateTime);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromDateTime(AName, AValue));
end;

procedure TMyBatisParams.SetBlob(const AName: string; const AData: TBytes);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromBlob(AName, AData));
end;

procedure TMyBatisParams.SetNull(const AName: string);
begin
  FValues.AddOrSetValue(AName, TParamValue.FromNull(AName));
end;

procedure TMyBatisParams.SetParam(const AName: string; const AValue: TParamValue);
begin
  FValues.AddOrSetValue(AName, AValue);
end;

procedure TMyBatisParams.SetList(const AName: string; const AItems: TArray<string>);
var
  LArr: TArray<TParamValue>;
begin
  SetLength(LArr, Length(AItems));
  for var I := 0 to High(AItems) do
    LArr[I] := TParamValue.FromText(AName + '_' + IntToStr(I), AItems[I]);

  FLists.AddOrSetValue(AName, LArr);
end;

procedure TMyBatisParams.SetList(const AName: string; const AItems: TArray<Int64>);
var
  LArr: TArray<TParamValue>;
begin
  SetLength(LArr, Length(AItems));
  for var I := 0 to High(AItems) do
    LArr[I] := TParamValue.FromInt(AName + '_' + IntToStr(I), AItems[I]);

  FLists.AddOrSetValue(AName, LArr);
end;

procedure TMyBatisParams.SetListValues(const AName: string; const AValues: TArray<TParamValue>);
begin
  FLists.AddOrSetValue(AName, AValues);
end;

function TMyBatisParams.Has(const AName: string): Boolean;
begin
  Result := FValues.ContainsKey(AName) or FLists.ContainsKey(AName);
end;

function TMyBatisParams.HasList(const AName: string): Boolean;
begin
  Result := FLists.ContainsKey(AName);
end;

function TMyBatisParams.IsNull(const AName: string): Boolean;
var
  LV: TParamValue;
begin
  if not FValues.TryGetValue(AName, LV) then
    Exit(True);   // 미정의 = null

  Result := LV.Kind = pkNull;
end;

function TMyBatisParams.TryGet(const AName: string; out AValue: TParamValue): Boolean;
begin
  Result := FValues.TryGetValue(AName, AValue);
end;

function TMyBatisParams.TryGetList(const AName: string; out AItems: TArray<TParamValue>): Boolean;
begin
  Result := FLists.TryGetValue(AName, AItems);
end;

function TMyBatisParams.AsString(const AName, ADefault: string): string;
var
  LV: TParamValue;
begin
  if not FValues.TryGetValue(AName, LV) then
    Exit(ADefault);

  case LV.Kind of
    pkNull:
      Result := '';
    pkInteger:
      Result := IntToStr(LV.IntValue);
    pkBoolean:
      if LV.IntValue <> 0 then
        Result := 'true'
      else
        Result := 'false';
    pkFloat:
      Result := LV.NumberText;
  else
    Result := LV.Value;
  end;
end;

function TMyBatisParams.AsInt(const AName: string; ADefault: Int64): Int64;
var
  LV: TParamValue;
begin
  if not FValues.TryGetValue(AName, LV) then
    Exit(ADefault);

  case LV.Kind of
    pkInteger, pkBoolean:
      Result := LV.IntValue;
    pkFloat:
      Result := Trunc(LV.FloatValue);
    pkText:
      Result := StrToInt64Def(LV.Value, ADefault);
  else
    Result := ADefault;
  end;
end;

function TMyBatisParams.AsBool(const AName: string; ADefault: Boolean): Boolean;
var
  LV: TParamValue;
begin
  if not FValues.TryGetValue(AName, LV) then
    Exit(ADefault);

  case LV.Kind of
    pkBoolean, pkInteger:
      Result := LV.IntValue <> 0;
    pkText:
      Result := SameText(LV.Value, 'true') or (LV.Value = '1');
    pkNull:
      Result := False;
  else
    Result := ADefault;
  end;
end;

function TMyBatisParams.AsFloat(const AName: string; ADefault: Double): Double;
var
  LV: TParamValue;
begin
  if not FValues.TryGetValue(AName, LV) then
    Exit(ADefault);

  case LV.Kind of
    pkFloat:
      Result := LV.FloatValue;
    pkInteger, pkBoolean:
      Result := LV.IntValue;
    pkText:
      begin
        var LFS := TFormatSettings.Create;
        LFS.DecimalSeparator := '.';
        if not TryStrToFloat(LV.Value, Result, LFS) then
          Result := ADefault;
      end;
  else
    Result := ADefault;
  end;
end;
{$ENDREGION}

{$REGION 'TNode — 매퍼 트리 노드'}
type
  TNodeKind = (
    nkRoot,
    nkSql,
    nkText,
    nkParam,
    nkLiteral,
    nkIf,
    nkChoose,
    nkWhen,
    nkOtherwise,
    nkWhere,
    nkSet,
    nkTrim,
    nkForeach,
    nkInclude
  );

  TNode = class
  public
    Kind: TNodeKind;
    Text: string;                        // nkText, nkParam(name), nkLiteral(name)
    TestExpr: string;                    // nkIf, nkWhen
    RefId: string;                       // nkInclude
    ForCollection: string;               // nkForeach
    ForItem: string;
    ForOpen: string;
    ForClose: string;
    ForSeparator: string;
    TrimPrefix: string;                  // nkTrim, nkWhere, nkSet
    TrimSuffix: string;
    TrimPrefixOverrides: TArray<string>;
    TrimSuffixOverrides: TArray<string>;
    Children: TObjectList<TNode>;

    constructor Create(AKind: TNodeKind);
    destructor Destroy; override;
  end;

constructor TNode.Create(AKind: TNodeKind);
begin
  inherited Create;

  Kind := AKind;
  Children := TObjectList<TNode>.Create(True);
end;

destructor TNode.Destroy;
begin
  Children.Free;

  inherited;
end;
{$ENDREGION}

{$REGION 'System.Xml.Api 헬퍼'}

/// <summary>
///   버퍼 후크 — 64KB 로 NodeName/NodeText/Attr 읽기.
/// </summary>
function XmlReadBuf(AReader: TProc<PWideChar, Integer>): string;
const
  CBufLen = 65536;
var
  LBuf: array of WideChar;
begin
  SetLength(LBuf, CBufLen);
  LBuf[0] := #0;
  // 반환값 없는 import 라 truncation/필요크기를 알 수 없다. 버퍼 크기-1 만큼만
  // 넘기고 마지막 원소를 항상 #0 로 강제해 PWideChar 변환 시 over-read 를 차단한다.
  AReader(@LBuf[0], CBufLen - 1);
  LBuf[CBufLen - 1] := #0;
  Result := PWideChar(@LBuf[0]);
end;

function XmlNodeName(ANode: HXmlNode): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_NodeName(ANode, B, L);
    end
  );
end;

function XmlNodeText(ANode: HXmlNode): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_NodeText(ANode, B, L);
    end
  );
end;

function XmlAttr(ANode: HXmlNode; const AName: string; const ADefault: string = ''): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_GetAttr(ANode, PWideChar(AName), B, L);
      end
  );

  if Result = '' then Result :=
    ADefault;
end;

{$ENDREGION}

{$REGION 'Test 표현식 평가기'}
type
  TExprEvaluator = class
  strict private
    FSrc: string;
    FPos: Integer;
    FParams: TMyBatisParams;

    procedure SkipWS;
    function &Match(const S: string): Boolean;
    function ParseOr: Boolean;
    function ParseAnd: Boolean;
    function ParseNot: Boolean;
    function ParseComp: Boolean;
    function ParseTerm(out AValue: string; out AIsRefName: Boolean): Boolean;
    function ResolveValue(const AName: string; out AValue: string; out AIsNull: Boolean): Boolean;
  public
    class function Evaluate(const AExpr: string; AParams: TMyBatisParams): Boolean; static;
  end;

procedure TExprEvaluator.SkipWS;
begin
  while (FPos <= Length(FSrc)) and CharInSet(FSrc[FPos], [' ', #9, #10, #13]) do
    Inc(FPos);
end;

function TExprEvaluator.Match(const S: string): Boolean;
begin
  SkipWS;
  if (FPos + Length(S) - 1 <= Length(FSrc)) and (Copy(FSrc, FPos, Length(S)) = S) then
  begin
    // 알파벳 키워드('and'/'or')는 단어 경계 확인 — 다음 문자가 식별자 문자면
    // 'android'/'order' 같은 토큰을 연산자로 오인하지 않도록 매칭 실패 처리한다.
    if (Length(S) > 0) and CharInSet(S[1], ['A'..'Z', 'a'..'z']) then
    begin
      var LNext := FPos + Length(S);
      if (LNext <= Length(FSrc)) and CharInSet(FSrc[LNext], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      begin
        Exit(False);
      end;
    end;

    Inc(FPos, Length(S));
    Exit(True);
  end;

  Result := False;
end;

function TExprEvaluator.ResolveValue(const AName: string; out AValue: string; out AIsNull: Boolean): Boolean;
var
  LV: TParamValue;
begin
  AIsNull := False;
  AValue := '';
  if not FParams.TryGet(AName, LV) then
  begin
    AIsNull := True;
    Exit(True);   // 미정의 = null
  end;

  case LV.Kind of
    pkNull:
      AIsNull := True;
    pkInteger:
      AValue := IntToStr(LV.IntValue);
    pkBoolean:
      if LV.IntValue <> 0 then
        AValue := 'true'
      else
        AValue := 'false';
    pkFloat:
      AValue := LV.NumberText;
  else
    AValue := LV.Value;
  end;
  Result := True;
end;

function TExprEvaluator.ParseTerm(out AValue: string; out AIsRefName: Boolean): Boolean;
var
  LStart: Integer;
  LName: string;
  LIsNull: Boolean;
begin
  SkipWS;
  AIsRefName := False;
  AValue := '';
  if FPos > Length(FSrc) then
    Exit(False);

  // 문자열 리터럴
  if (FSrc[FPos] = '''') or (FSrc[FPos] = '"') then
  begin
    var Q := FSrc[FPos];
    Inc(FPos);
    LStart := FPos;
    while (FPos <= Length(FSrc)) and (FSrc[FPos] <> Q) do
      Inc(FPos);

    AValue := Copy(FSrc, LStart, FPos - LStart);
    if FPos <= Length(FSrc) then
      Inc(FPos);

    Exit(True);
  end;

  // 숫자 리터럴
  if CharInSet(FSrc[FPos], ['0'..'9', '-', '+']) then
  begin
    LStart := FPos;
    if CharInSet(FSrc[FPos], ['-', '+']) then
      Inc(FPos);

    while (FPos <= Length(FSrc)) and CharInSet(FSrc[FPos], ['0'..'9', '.']) do
      Inc(FPos);

    AValue := Copy(FSrc, LStart, FPos - LStart);
    Exit(True);
  end;

  // 이름
  LStart := FPos;
  while (FPos <= Length(FSrc)) and CharInSet(FSrc[FPos], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
    Inc(FPos);

  if FPos = LStart then
    Exit(False);

  LName := Copy(FSrc, LStart, FPos - LStart);
  // null 키워드
  if LName = 'null' then
  begin
    AValue := #0'null'#0;   // sentinel
    Exit(True);
  end;

  if LName = 'true' then
  begin
    AValue := 'true';
    Exit(True);
  end;

  if LName = 'false' then
  begin
    AValue := 'false';
    Exit(True);
  end;
  // 파라미터 참조
  if not ResolveValue(LName, AValue, LIsNull) then
    Exit(False);

  if LIsNull then
    AValue := #0'null'#0;

  AIsRefName := True;
  Result := True;
end;

function CompareValues(const AL, AR, AOp: string): Boolean;
var
  LLn, LRn: Double;
  LFS: TFormatSettings;
  LAreNumeric: Boolean;
  LIsNullL, LIsNullR: Boolean;
begin
  LIsNullL := AL = #0'null'#0;
  LIsNullR := AR = #0'null'#0;
  // null 비교는 ==/!= 만 의미
  if LIsNullL or LIsNullR then
  begin
    if AOp = '==' then
      Result := LIsNullL and LIsNullR
    else
    if AOp = '!=' then
      Result := LIsNullL <> LIsNullR
    else
      Result := False;

    Exit;
  end;

  // 둘 다 숫자면 수치 비교, 아니면 문자열
  LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';
  LAreNumeric := TryStrToFloat(AL, LLn, LFS) and TryStrToFloat(AR, LRn, LFS);
  if LAreNumeric then
  begin
    if AOp = '==' then
      Result := LLn = LRn
    else
    if AOp = '!=' then
      Result := LLn <> LRn
    else
    if AOp = '<' then
      Result := LLn < LRn
    else
    if AOp = '<=' then
      Result := LLn <= LRn
    else
    if AOp = '>' then
      Result := LLn > LRn
    else
    if AOp = '>=' then
      Result := LLn >= LRn
    else
      Result := False;
  end
  else
  begin
    if AOp = '==' then
      Result := AL = AR
    else
    if AOp = '!=' then
      Result := AL <> AR
    else
    if AOp = '<' then
      Result := AL < AR
    else
    if AOp = '<=' then
      Result := AL <= AR
    else
    if AOp = '>' then
      Result := AL > AR
    else
    if AOp = '>=' then
      Result := AL >= AR
    else
      Result := False;
  end;
end;

function TermToTruthy(const AValue: string; AIsRef: Boolean): Boolean;
var
  LN: Double;
  LFS: TFormatSettings;
begin
  // null sentinel = false
  if AValue = #0'null'#0 then
    Exit(False);

  if not AIsRef then
  begin
    // 리터럴 false/true
    if SameText(AValue, 'false') then
      Exit(False);

    if SameText(AValue, 'true') then
      Exit(True);

    Exit(AValue <> '');
  end;

  // 참조: 빈 문자열 / 0 / false 는 falsy
  if AValue = '' then
    Exit(False);

  if SameText(AValue, 'false') then
    Exit(False);

  if SameText(AValue, 'true') then
    Exit(True);

  LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';
  if TryStrToFloat(AValue, LN, LFS) then
    Exit(LN <> 0);

  Result := True;
end;

function TExprEvaluator.ParseComp: Boolean;
var
  LL, LR, LOp: string;
  LIsRefL, LIsRefR: Boolean;
begin
  if not ParseTerm(LL, LIsRefL) then
    Exit(False);

  SkipWS;
  LOp := '';
  if (FPos + 1 <= Length(FSrc)) and (FSrc[FPos] = '=') and (FSrc[FPos + 1] = '=') then
  begin
    LOp := '==';
    Inc(FPos, 2);
  end
  else
  if (FPos + 1 <= Length(FSrc)) and (FSrc[FPos] = '!') and (FSrc[FPos + 1] = '=') then
  begin
    LOp := '!=';
    Inc(FPos, 2);
  end
  else
  if (FPos + 1 <= Length(FSrc)) and (FSrc[FPos] = '<') and (FSrc[FPos + 1] = '=') then
  begin
    LOp := '<=';
    Inc(FPos, 2);
  end
  else
  if (FPos + 1 <= Length(FSrc)) and (FSrc[FPos] = '>') and (FSrc[FPos + 1] = '=') then
  begin
    LOp := '>=';
    Inc(FPos, 2);
  end
  else
  if (FPos <= Length(FSrc)) and (FSrc[FPos] = '<') then
  begin
    LOp := '<';
    Inc(FPos);
  end
  else
  if (FPos <= Length(FSrc)) and (FSrc[FPos] = '>') then
  begin
    LOp := '>';
    Inc(FPos);
  end;

  if LOp = '' then
    Result := TermToTruthy(LL, LIsRefL)
  else
  begin
    if not ParseTerm(LR, LIsRefR) then
      raise EMyBatisError.Create(SRes(@SOperatorMissingOperand, [LOp]));

    Result := CompareValues(LL, LR, LOp);
  end;
end;

function TExprEvaluator.ParseNot: Boolean;
begin
  SkipWS;
  if (FPos <= Length(FSrc)) and (FSrc[FPos] = '!') and not ((FPos + 1 <= Length(FSrc)) and (FSrc[FPos + 1] = '=')) then
  begin
    Inc(FPos);
    Result := not ParseNot;
    Exit;
  end;
  if (FPos <= Length(FSrc)) and (FSrc[FPos] = '(') then
  begin
    Inc(FPos);
    Result := ParseOr;
    SkipWS;
    if (FPos <= Length(FSrc)) and (FSrc[FPos] = ')') then
      Inc(FPos);

    Exit;
  end;
  Result := ParseComp;
end;

function TExprEvaluator.ParseAnd: Boolean;
begin
  Result := ParseNot;
  while True do
  begin
    SkipWS;
    if &Match('and') or &Match('&&') then
      Result := ParseNot and Result
    else
      Break;
  end;
end;

function TExprEvaluator.ParseOr: Boolean;
begin
  Result := ParseAnd;
  while True do
  begin
    SkipWS;
    if &Match('or') or &Match('||') then
      Result := ParseAnd or Result
    else
      Break;
  end;
end;

class function TExprEvaluator.Evaluate(const AExpr: string; AParams: TMyBatisParams): Boolean;
begin
  if Trim(AExpr) = '' then
    Exit(True);

  var LE := TExprEvaluator.Create;
  try
    LE.FSrc := AExpr;
    LE.FPos := 1;
    LE.FParams := AParams;
    Result := LE.ParseOr;
  finally
    LE.Free;
  end;
end;
{$ENDREGION}

{$REGION 'XML → Node 컴파일'}
function SplitCsv(const S: string): TArray<string>;
begin
  var LParts := S.Split([',', '|']);
  var LList := TList<string>.Create;
  try
    for var I := 0 to High(LParts) do
    begin
      var LP := Trim(LParts[I]);
      if LP <> '' then
        LList.Add(LP);
    end;
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function CompileXmlNode(ANode: HXmlNode): TNode; forward;

/// <summary>
///   XML 노드의 자식을 순회하며 TNode 자식으로 변환.
///     PCDATA/CDATA → nkText, ELEMENT → CompileXmlNode, 그 외(주석 등) 무시.
/// </summary>
procedure CompileXmlChildren(AXmlParent: HXmlNode; ATargetParent: TNode);
var
  LChild: HXmlNode;
  LType: Integer;
  LText: TNode;
  LCompiled: TNode;
begin
  LChild := XML_FirstChild(AXmlParent);
  while XML_NodeValid(LChild) <> 0 do
  begin
    LType := XML_NodeType(LChild);
    case LType of
      XML_NODE_PCDATA, XML_NODE_CDATA:
        begin
          LText := TNode.Create(nkText);
          LText.Text := XmlNodeText(LChild);
          ATargetParent.Children.Add(LText);
        end;
      XML_NODE_ELEMENT:
        begin
          LCompiled := CompileXmlNode(LChild);
          if LCompiled <> nil then
          begin
            ATargetParent.Children.Add(LCompiled);
          end;

        end;
      // COMMENT/PI/DECLARATION 무시
    end;
    LChild := XML_NextSibling(LChild);
  end;
end;

function CompileXmlNode(ANode: HXmlNode): TNode;
var
  LName: string;
begin
  LName := LowerCase(XmlNodeName(ANode));
  if LName = 'if' then
  begin
    Result := TNode.Create(nkIf);
    Result.TestExpr := XmlAttr(ANode, 'test');
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'choose' then
  begin
    Result := TNode.Create(nkChoose);
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'when' then
  begin
    Result := TNode.Create(nkWhen);
    Result.TestExpr := XmlAttr(ANode, 'test');
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'otherwise' then
  begin
    Result := TNode.Create(nkOtherwise);
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'where' then
  begin
    Result := TNode.Create(nkWhere);
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'set' then
  begin
    Result := TNode.Create(nkSet);
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'trim' then
  begin
    Result := TNode.Create(nkTrim);
    Result.TrimPrefix := XmlAttr(ANode, 'prefix');
    Result.TrimSuffix := XmlAttr(ANode, 'suffix');
    Result.TrimPrefixOverrides := SplitCsv(XmlAttr(ANode, 'prefixOverrides'));
    Result.TrimSuffixOverrides := SplitCsv(XmlAttr(ANode, 'suffixOverrides'));
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'foreach' then
  begin
    Result := TNode.Create(nkForeach);
    Result.ForCollection := XmlAttr(ANode, 'collection');
    Result.ForItem := XmlAttr(ANode, 'item', 'item');
    Result.ForOpen := XmlAttr(ANode, 'open');
    Result.ForClose := XmlAttr(ANode, 'close');
    Result.ForSeparator := XmlAttr(ANode, 'separator', ',');
    CompileXmlChildren(ANode, Result);
  end
  else
  if LName = 'include' then
  begin
    Result := TNode.Create(nkInclude);
    Result.RefId := XmlAttr(ANode, 'refid');
  end
  else
  begin
    // 알 수 없는 element — 단순 자식 컨테이너로
    Result := TNode.Create(nkRoot);
    CompileXmlChildren(ANode, Result);
  end;
end;
{$ENDREGION}

{$REGION 'Node → SQL 렌더링 (param 추출 포함)'}
const
  LEFT_OUT = #1;

type
  TRenderCtx = class
  strict private
    FParams: TMyBatisParams;
    FOut: TStringBuilder;
    FOrderedParams: TList<TParamValue>;
    FMyBatis: TMyBatis;
    FCurrentNamespace: string;
    FForeachVars: TDictionary<string, TParamValue>;
    FParamCounter: Integer;
    FIncludeStack: TList<string>;   // 현재 전개 중인 fragment id (순환 가드)

    { LEFT_OUT stands where an element that would have written the WHERE wrote nothing, until GetSQL takes it out }
    function  ConditionLeftOut(const ASql: string): Boolean;
    function  HasWhere(ANode: TNode): Boolean;
    function  HasWhereInside(ANode: TNode): Boolean;
    function  MakeUniqueName(const ABase: string): string;
  public
    constructor Create(AParams: TMyBatisParams; AMyBatis: TMyBatis; const ANamespace: string);
    destructor Destroy; override;

    function  GetOrderedParams: TArray<TParamValue>;
    function  GetSQL(out ALostCondition: Boolean): string;
    procedure RenderNode(ANode: TNode);
    procedure RenderText(const ARawText: string);

    property MyBatis: TMyBatis read FMyBatis;
    property Namespace: string read FCurrentNamespace;
    property Params: TMyBatisParams read FParams;
  end;

constructor TRenderCtx.Create(AParams: TMyBatisParams; AMyBatis: TMyBatis; const ANamespace: string);
begin
  inherited Create;

  FParams := AParams;
  FMyBatis := AMyBatis;
  FCurrentNamespace := ANamespace;
  FOut := TStringBuilder.Create;
  FOrderedParams := TList<TParamValue>.Create;
  FForeachVars := TDictionary<string, TParamValue>.Create;
  FIncludeStack := TList<string>.Create;
end;

destructor TRenderCtx.Destroy;
begin
  FIncludeStack.Free;
  FForeachVars.Free;
  FOrderedParams.Free;
  FOut.Free;

  inherited;
end;

function TRenderCtx.MakeUniqueName(const ABase: string): string;
begin
  Inc(FParamCounter);
  Result := ABase + '__' + IntToStr(FParamCounter);
end;

/// <summary>문장(<c>;</c> 으로 나뉜 하나하나)이 UPDATE·DELETE 이고, 빠진 WHERE 의 표시만 있고 WHERE 는 없는가.</summary>
function TRenderCtx.ConditionLeftOut(const ASql: string): Boolean;
begin
  Result := False;
  var LVerb := '';
  var LLost := False;
  var LWhere := False;
  var LDepth := 0;
  var I := 1;
  while I <= Length(ASql) do
  begin
    var LChar := ASql[I];
    var LClose := #0;
    case LChar of
      '''', '"', '`':
        LClose := LChar;
      '[':
        LClose := ']';
      '(':
        Inc(LDepth);
      ')':
        Dec(LDepth);
      LEFT_OUT:
        LLost := LLost or (LDepth = 0);
      ';':
        begin
          if LLost and not LWhere and ((LVerb = 'DELETE') or (LVerb = 'UPDATE')) then
            Exit(True);
          LVerb := '';
          LLost := False;
          LWhere := False;
        end;
    end;

    if LClose <> #0 then
    begin
      Inc(I);
      while (I <= Length(ASql)) and (ASql[I] <> LClose) do
        Inc(I);
    end
    else
    if (LChar = '-') and (Copy(ASql, I, 2) = '--') then
    begin
      while (I < Length(ASql)) and (ASql[I + 1] <> #10) do
        Inc(I);
    end
    else
    if (LChar = '/') and (Copy(ASql, I, 2) = '/*') then
    begin
      Inc(I, 2);
      while (I < Length(ASql)) and not ((ASql[I] = '*') and (ASql[I + 1] = '/')) do
        Inc(I);
      Inc(I);
    end
    else
    if LChar.IsLetter or (LChar = '_') then
    begin
      var LStart := I;
      while (I < Length(ASql)) and (ASql[I + 1].IsLetterOrDigit or (ASql[I + 1] = '_')) do
        Inc(I);
      { :where and t.update are names }
      if (LDepth = 0) and ((LStart = 1) or not CharInSet(ASql[LStart - 1], [':', '.', '@', '$', '#'])) then
      begin
        var LWord := UpperCase(Copy(ASql, LStart, I - LStart + 1));
        if LWord = 'WHERE' then
          LWhere := True
        else
        if (LVerb = '') and ((LWord = 'DELETE') or (LWord = 'UPDATE') or (LWord = 'INSERT') or (LWord = 'SELECT') or
           (LWord = 'MERGE') or (LWord = 'REPLACE')) then
          LVerb := LWord;
      end;
    end;

    Inc(I);
  end;

  if LLost and not LWhere and ((LVerb = 'DELETE') or (LVerb = 'UPDATE')) then
    Result := True;
end;

/// <summary>이 노드가 나왔으면 WHERE 를 쓸 수 있었는가(글의 <c>WHERE</c>, <c>&lt;where&gt;</c>, <c>&lt;trim prefix="WHERE"&gt;</c>).</summary>
function TRenderCtx.HasWhere(ANode: TNode): Boolean;
begin
  case ANode.Kind of
    nkWhere:
      Exit(True);
    nkText:
      Exit(TRegEx.IsMatch(ANode.Text, '\bWHERE\b', [roIgnoreCase]));
    nkTrim:
      if TRegEx.IsMatch(ANode.TrimPrefix, '\bWHERE\b', [roIgnoreCase]) then
        Exit(True);
    nkForeach:
      if TRegEx.IsMatch(ANode.ForOpen, '\bWHERE\b', [roIgnoreCase]) then
        Exit(True);
    nkInclude:
      begin
        var LFragmentId := FMyBatis.ResolveId(FCurrentNamespace, ANode.RefId);
        var LFragment: TObject;
        if not FMyBatis.FFragments.TryGetValue(LFragmentId, LFragment) or FIncludeStack.Contains(LFragmentId) then
          Exit(False);
        FIncludeStack.Add(LFragmentId);
        try
          Exit(HasWhereInside(LFragment as TNode));
        finally
          FIncludeStack.Delete(FIncludeStack.Count - 1);
        end;
      end;
  end;
  Result := HasWhereInside(ANode);
end;

function TRenderCtx.HasWhereInside(ANode: TNode): Boolean;
begin
  for var LChild in ANode.Children do
    if HasWhere(LChild) then
      Exit(True);
  Result := False;
end;

function TRenderCtx.GetSQL(out ALostCondition: Boolean): string;
begin
  Result := FOut.ToString;
  ALostCondition := False;
  if Pos(LEFT_OUT, Result) > 0 then
  begin
    ALostCondition := ConditionLeftOut(Result);
    Result := StringReplace(Result, LEFT_OUT, '', [rfReplaceAll]);
  end;
  // a bound name ends where its text ends: two if elements side by side (the second starting with AND) must not
  //   read as the name city__1AND (a JDBC question mark has no such reach, the named :name has)
  if Pos(':', Result) > 0 then
    Result := TRegEx.Replace(Result, '(:[A-Za-z_]\w*?__\d+)(?=[A-Za-z_])', '$1 ');
end;

function TRenderCtx.GetOrderedParams: TArray<TParamValue>;
begin
  Result := FOrderedParams.ToArray;
end;

/// <summary>
///   텍스트 안의 #{name} / ${name} 토큰을 처리.
/// </summary>
procedure TRenderCtx.RenderText(const ARawText: string);
var
  I, LStart: Integer;
  LName, LResolved: string;
  LV: TParamValue;
  LFound: Boolean;
  LUnique: string;
  LAllow: string;
begin
  I := 1;
  while I <= Length(ARawText) do
  begin
    if (I + 1 <= Length(ARawText)) and (ARawText[I] = '#') and (ARawText[I + 1] = '{') then
    begin
      LStart := I + 2;
      Inc(I, 2);
      while (I <= Length(ARawText)) and (ARawText[I] <> '}') do
        Inc(I);

      LName := Copy(ARawText, LStart, I - LStart);
      if I <= Length(ARawText) then
        Inc(I);   // '}'

      // 이름 뒤 옵션(#{city,javaType=String} 의 ,javaType=..)은 값 바인딩에 쓰지 않는다
      if Pos(',', LName) > 0 then
        LName := Copy(LName, 1, Pos(',', LName) - 1);
      LName := Trim(LName);

      // foreach 변수 우선
      if FForeachVars.TryGetValue(LName, LV) then
      begin
        LUnique := MakeUniqueName(LName);
        LV.Name := LUnique;
        FOrderedParams.Add(LV);
        FOut.Append(':').Append(LUnique);
      end
      else
      begin
        LFound := FParams.TryGet(LName, LV);
        LUnique := MakeUniqueName(LName);
        if not LFound then
          LV := TParamValue.FromNull(LUnique)
        else
          LV.Name := LUnique;

        FOrderedParams.Add(LV);
        FOut.Append(':').Append(LUnique);
      end;
    end
    else
    if (I + 1 <= Length(ARawText)) and (ARawText[I] = '$') and (ARawText[I + 1] = '{') then
    begin
      LStart := I + 2;
      Inc(I, 2);
      while (I <= Length(ARawText)) and (ARawText[I] <> '}') do
        Inc(I);

      LName := Copy(ARawText, LStart, I - LStart);
      if I <= Length(ARawText) then
        Inc(I);

      // ${column,allow=Id|Name}: 허용 목록. 목록이 없으면 식별자(점 허용)에 ASC/DESC 만 받는다(SQL 주입 방지)
      LAllow := '';
      if Pos(',', LName) > 0 then
      begin
        var LOption := Trim(Copy(LName, Pos(',', LName) + 1, MaxInt));
        LName := Copy(LName, 1, Pos(',', LName) - 1);
        if SameText(Copy(LOption, 1, 6), 'allow=') then
          LAllow := Copy(LOption, 7, MaxInt);
      end;
      LName := Trim(LName);

      // 직접 치환
      if FForeachVars.TryGetValue(LName, LV) then
      begin
        case LV.Kind of
          pkInteger, pkBoolean:
            LResolved := IntToStr(LV.IntValue);
          pkFloat:
            LResolved := LV.NumberText;
        else
          LResolved := LV.Value;
        end;
      end
      else
        LResolved := FParams.AsString(LName);

      if LAllow <> '' then
      begin
        var LAllowed := False;
        for var LItem in LAllow.Split(['|']) do
          LAllowed := LAllowed or SameText(Trim(LItem), Trim(LResolved));
        if not LAllowed then
          raise EMyBatisError.Create(SRes(@SSubstitutionNotAllowed, [LName, LResolved]));
      end
      else if not TRegEx.IsMatch(LResolved, '^[A-Za-z_][A-Za-z0-9_$.]*(\s+(ASC|DESC))?$', [roIgnoreCase]) then
        raise EMyBatisError.Create(SRes(@SSubstitutionNotAllowed, [LName, LResolved]));

      FOut.Append(LResolved);
    end
    else
    begin
      FOut.Append(ARawText[I]);
      Inc(I);
    end;
  end;
end;

procedure StripPrefix(ASb: TStringBuilder; const APrefixOverrides: TArray<string>);
var
  LCur: string;
begin
  LCur := ASb.ToString;
  LCur := TrimLeft(LCur);
  for var I := 0 to High(APrefixOverrides) do
  begin
    if (APrefixOverrides[I] <> '')
      and (LCur.ToUpper.StartsWith(APrefixOverrides[I].ToUpper)) then
    begin
      LCur := LCur.Substring(Length(APrefixOverrides[I]));
      Break;
    end;
  end;
  ASb.Clear;
  ASb.Append(LCur);
end;

procedure StripSuffix(ASb: TStringBuilder; const ASuffixOverrides: TArray<string>);
var
  LCur: string;
begin
  LCur := ASb.ToString;
  LCur := TrimRight(LCur);
  for var I := 0 to High(ASuffixOverrides) do
  begin
    if (ASuffixOverrides[I] <> '') and (LCur.ToUpper.EndsWith(ASuffixOverrides[I].ToUpper)) then
    begin
      LCur := LCur.Substring(0, Length(LCur) - Length(ASuffixOverrides[I]));
      Break;
    end;
  end;
  ASb.Clear;
  ASb.Append(LCur);
end;

procedure TRenderCtx.RenderNode(ANode: TNode);
var
  LChild: TNode;
  LFragmentId: string;
  LFragment: TNode;
  LFragmentObj: TObject;
  LItems: TArray<TParamValue>;
  LIdx: Integer;
  LSavedItem: TParamValue;
  LHadSavedItem: Boolean;
  LMatched: Boolean;
  LInnerSb: TStringBuilder;
  LSavedOut: TStringBuilder;
begin
  case ANode.Kind of
    nkRoot, nkSql:
      for var I := 0 to ANode.Children.Count - 1 do
        RenderNode(ANode.Children[I] as TNode);
    nkText:
      RenderText(ANode.Text);
    nkIf:
      if TExprEvaluator.Evaluate(ANode.TestExpr, FParams) then
        for var I := 0 to ANode.Children.Count - 1 do
          RenderNode(ANode.Children[I] as TNode)
      else
      if HasWhereInside(ANode) then
        FOut.Append(LEFT_OUT);
    nkChoose:
      begin
        LMatched := False;
        for var I := 0 to ANode.Children.Count - 1 do
        begin
          LChild := ANode.Children[I] as TNode;
          if (LChild.Kind = nkWhen) and not LMatched then
          begin
            if TExprEvaluator.Evaluate(LChild.TestExpr, FParams) then
            begin
              for var J := 0 to LChild.Children.Count - 1 do
                RenderNode(LChild.Children[J] as TNode);
              LMatched := True;
            end;
          end
          else
          if (LChild.Kind = nkOtherwise) and not LMatched then
          begin
            for var J := 0 to LChild.Children.Count - 1 do
              RenderNode(LChild.Children[J] as TNode);
            LMatched := True;
          end;
        end;

        { the branch taken may not be the one that writes the WHERE }
        if HasWhereInside(ANode) then
          FOut.Append(LEFT_OUT);
      end;
    nkWhere, nkSet, nkTrim:
      begin
        // 자식 렌더 → trim 룰 적용
        LSavedOut := FOut;
        LInnerSb := TStringBuilder.Create;
        FOut := LInnerSb;
        try
          for var I := 0 to ANode.Children.Count - 1 do
            RenderNode(ANode.Children[I] as TNode);

          { trimming takes the marks at the edges away as it does blanks: one is kept in front }
          if HasWhere(ANode) then
            LSavedOut.Append(LEFT_OUT);

          case ANode.Kind of
            nkWhere:
              begin
                StripPrefix(LInnerSb, ['AND ', 'OR ']);
                if Trim(LInnerSb.ToString) <> '' then
                begin
                  LSavedOut.Append(' WHERE ');
                  LSavedOut.Append(LInnerSb.ToString);
                end;
              end;
            nkSet:
              begin
                StripSuffix(LInnerSb, [',']);
                if Trim(LInnerSb.ToString) <> '' then
                begin
                  LSavedOut.Append(' SET ');
                  LSavedOut.Append(LInnerSb.ToString);
                end;
              end;
            nkTrim:
              begin
                StripPrefix(LInnerSb, ANode.TrimPrefixOverrides);
                StripSuffix(LInnerSb, ANode.TrimSuffixOverrides);
                if Trim(LInnerSb.ToString) <> '' then
                begin
                  if ANode.TrimPrefix <> '' then
                  begin
                    LSavedOut.Append(ANode.TrimPrefix);
                  end;

                  LSavedOut.Append(LInnerSb.ToString);
                  if ANode.TrimSuffix <> '' then
                  begin
                    LSavedOut.Append(ANode.TrimSuffix);
                  end;

                end;
              end;
          end;
        finally
          FOut := LSavedOut;
          LInnerSb.Free;
        end;
      end;
    nkForeach:
      begin
        if not FParams.TryGetList(ANode.ForCollection, LItems) or (Length(LItems) = 0) then
        begin
          if HasWhere(ANode) then
            FOut.Append(LEFT_OUT);
          Exit;
        end;

        FOut.Append(ANode.ForOpen);
        LHadSavedItem := FForeachVars.TryGetValue(ANode.ForItem, LSavedItem);
        try
          for LIdx := 0 to High(LItems) do
          begin
            if LIdx > 0 then
            begin
              FOut.Append(ANode.ForSeparator);
            end;

            FForeachVars.AddOrSetValue(ANode.ForItem, LItems[LIdx]);
            for var I := 0 to ANode.Children.Count - 1 do
              RenderNode(ANode.Children[I] as TNode);
          end;
        finally
          if LHadSavedItem then
            FForeachVars.AddOrSetValue(ANode.ForItem, LSavedItem)
          else
            FForeachVars.Remove(ANode.ForItem);
        end;
        FOut.Append(ANode.ForClose);
      end;
    nkInclude:
      begin
        LFragmentId := FMyBatis.ResolveId(FCurrentNamespace, ANode.RefId);
        if not FMyBatis.FFragments.TryGetValue(LFragmentId, LFragmentObj) then
          raise EMyBatisError.Create(SRes(@SUnknownSqlFragment, [LFragmentId]));

        // 순환 include 가드 — 이미 전개 중인 fragment 면 무한 재귀(스택 오버플로우) 방지
        if FIncludeStack.Contains(LFragmentId) then
          raise EMyBatisError.Create(SRes(@SCircularIncludeDetected, [LFragmentId]));

        LFragment := LFragmentObj as TNode;
        FIncludeStack.Add(LFragmentId);
        try
          for var I := 0 to LFragment.Children.Count - 1 do
            RenderNode(LFragment.Children[I] as TNode);
        finally
          FIncludeStack.Delete(FIncludeStack.Count - 1);
        end;
      end;
    nkWhen, nkOtherwise:
      ;   // choose 가 처리
  end;
end;
{$ENDREGION}

{$REGION 'Node → 파라미터 이름 수집 (StatementParamNames)'}
type
  /// <summary>
  ///   statement 트리를 값 없이 순회하며 <c>#{name}</c> 파라미터 이름만 정적 수집한다.
  ///     test 식을 평가하지 않고 모든 분기(<c>&lt;if&gt;</c>/<c>&lt;choose&gt;</c>/<c>&lt;foreach&gt;</c>)를
  ///     방문하므로 결과는 "나올 수 있는 모든 이름"의 상집합이다. <c>&lt;foreach&gt;</c> 의 item 별칭은
  ///     루프 지역 변수라 제외하고, collection 이름은 실제 외부 파라미터이므로 포함한다.
  /// </summary>
  TParamNameCollector = class
  strict private
    FMyBatis: TMyBatis;
    FNames: TList<string>;
    FSeen: TDictionary<string, Boolean>;
    FForeachItems: TList<string>;   // 현재 활성 foreach item 별칭(중첩 스택)
    FIncludeStack: TList<string>;   // 순환 include 가드

    procedure AddName(const AName: string);
    procedure ScanText(const AText: string);
    procedure Walk(ANode: TNode; const ANamespace: string);
  public
    constructor Create(AMyBatis: TMyBatis);
    destructor Destroy; override;

    function Collect(ARoot: TNode; const ANamespace: string): TArray<string>;
  end;

constructor TParamNameCollector.Create(AMyBatis: TMyBatis);
begin
  inherited Create;

  FMyBatis := AMyBatis;
  FNames := TList<string>.Create;
  FSeen := TDictionary<string, Boolean>.Create;
  FForeachItems := TList<string>.Create;
  FIncludeStack := TList<string>.Create;
end;

destructor TParamNameCollector.Destroy;
begin
  FIncludeStack.Free;
  FForeachItems.Free;
  FSeen.Free;
  FNames.Free;

  inherited;
end;

procedure TParamNameCollector.AddName(const AName: string);
begin
  if AName = '' then
  begin
    Exit;
  end;

  if FForeachItems.Contains(AName) then
  begin
    Exit;   // foreach item 별칭은 루프 지역 변수 — 파라미터 아님
  end;

  var LKey := LowerCase(AName);
  if FSeen.ContainsKey(LKey) then
  begin
    Exit;
  end;

  FSeen.Add(LKey, True);
  FNames.Add(AName);
end;

/// <summary>
///   텍스트 안의 <c>#{name}</c> 토큰 이름만 추출(렌더링 아님). 이름 뒤 <c>,jdbcType=...</c> 같은
///     옵션은 첫 쉼표 앞까지만 이름으로 본다. <c>${}</c> 직접치환 토큰은 대상이 아니므로 무시한다.
/// </summary>
procedure TParamNameCollector.ScanText(const AText: string);
begin
  var I := 1;
  while I < Length(AText) do
  begin
    if (AText[I] = '#') and (AText[I + 1] = '{') then
    begin
      var LEnd := I + 2;
      while (LEnd <= Length(AText)) and (AText[LEnd] <> '}') do
      begin
        Inc(LEnd);
      end;

      var LToken := Copy(AText, I + 2, LEnd - (I + 2));
      var LComma := Pos(',', LToken);
      if LComma > 0 then
      begin
        LToken := Copy(LToken, 1, LComma - 1);
      end;

      AddName(Trim(LToken));
      I := LEnd + 1;
    end
    else
    begin
      Inc(I);
    end;
  end;
end;

procedure TParamNameCollector.Walk(ANode: TNode; const ANamespace: string);
begin
  case ANode.Kind of
    nkRoot, nkSql, nkWhere, nkSet, nkTrim, nkIf, nkChoose, nkWhen, nkOtherwise:
      for var I := 0 to ANode.Children.Count - 1 do
        Walk(ANode.Children[I] as TNode, ANamespace);
    nkText:
      ScanText(ANode.Text);
    nkForeach:
      begin
        // collection 이름은 실제 외부 파라미터, item 별칭은 아래에서 스코프 진입 후 배제
        AddName(ANode.ForCollection);

        FForeachItems.Add(ANode.ForItem);
        try
          for var I := 0 to ANode.Children.Count - 1 do
            Walk(ANode.Children[I] as TNode, ANamespace);
        finally
          FForeachItems.Delete(FForeachItems.Count - 1);
        end;
      end;
    nkInclude:
      begin
        var LFragmentId := FMyBatis.ResolveId(ANamespace, ANode.RefId);
        var LFragmentObj: TObject;
        if not FMyBatis.FFragments.TryGetValue(LFragmentId, LFragmentObj) then
        begin
          Exit;   // 미등록 fragment — 이름 수집 단계는 조용히 건너뜀(실행 시 BuildSQL 이 정식 예외)
        end;

        if FIncludeStack.Contains(LFragmentId) then
        begin
          Exit;   // 순환 include 가드
        end;

        var LFragment := LFragmentObj as TNode;
        FIncludeStack.Add(LFragmentId);
        try
          for var I := 0 to LFragment.Children.Count - 1 do
            Walk(LFragment.Children[I] as TNode, ANamespace);
        finally
          FIncludeStack.Delete(FIncludeStack.Count - 1);
        end;
      end;
  end;
end;

function TParamNameCollector.Collect(ARoot: TNode; const ANamespace: string): TArray<string>;
begin
  Walk(ARoot, ANamespace);
  Result := FNames.ToArray;
end;
{$ENDREGION}

{$REGION 'TMyBatis'}

/// <summary>
///   XML statement 태그명을 <c>TMyBatisStmtKind</c> 로 변환. 알 수 없는 이름(방어적)은
///   skSelect 기본값.
/// </summary>
function KindFromStr(const AKind: string): TMyBatisStmtKind;
begin
  if SameText(AKind, 'insert') then
    Result := skInsert
  else
  if SameText(AKind, 'update') then
    Result := skUpdate
  else
  if SameText(AKind, 'delete') then
    Result := skDelete
  else
    Result := skSelect;
end;

/// <summary>
///   resultMap 의 javaType 힌트 문자열을 <c>TFieldType</c> 으로 변환한다. 인식하지 못하는
///   문자열이거나 빈 문자열이면 ftUnknown(힌트 없음).
/// </summary>
function MapJavaType(const AJavaType: string): TFieldType;
begin
  if SameText(AJavaType, 'Integer') or SameText(AJavaType, 'Int') then
    Result := ftInteger
  else
  if SameText(AJavaType, 'Long') then
    Result := ftLargeint
  else
  if SameText(AJavaType, 'String') then
    Result := ftWideString
  else
  if SameText(AJavaType, 'Double') or SameText(AJavaType, 'Float') then
    Result := ftFloat
  else
  if SameText(AJavaType, 'Boolean') then
    Result := ftBoolean
  else
  if SameText(AJavaType, 'Date') or SameText(AJavaType, 'DateTime') then
    Result := ftDateTime
  else
    Result := ftUnknown;
end;

/// <summary>
///   <c>&lt;resultMap&gt;</c> 노드의 <c>&lt;result column property javaType&gt;</c> 자식들을
///   순회해 컬럼→필드 매핑 배열을 만든다.
/// </summary>
function ParseResultMappings(ANode: HXmlNode): TArray<TResultMapping>;
var
  LChild: HXmlNode;
  LList: TList<TResultMapping>;
begin
  LList := TList<TResultMapping>.Create;
  try
    LChild := XML_FirstChild(ANode);
    while XML_NodeValid(LChild) <> 0 do
    begin
      if (XML_NodeType(LChild) = XML_NODE_ELEMENT) and SameText(XmlNodeName(LChild), 'result') then
      begin
        var LMapping: TResultMapping;
        LMapping.Column := XmlAttr(LChild, 'column');
        LMapping.Prop := XmlAttr(LChild, 'property');
        LMapping.FieldType := MapJavaType(XmlAttr(LChild, 'javaType'));
        LList.Add(LMapping);
      end;
      LChild := XML_NextSibling(LChild);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

constructor TMyBatis.Create;
begin
  inherited;

  FStatements := TObjectDictionary<string, TObject>.Create([doOwnsValues]);
  FFragments := TObjectDictionary<string, TObject>.Create([doOwnsValues]);
  FKinds := TDictionary<string, TMyBatisStmtKind>.Create;
  FResultMaps := TDictionary<string, TArray<TResultMapping>>.Create;
  FStmtResultMap := TDictionary<string, string>.Create;
  FSpecific := TDictionary<string, Boolean>.Create;
end;

destructor TMyBatis.Destroy;
begin
  FSpecific.Free;
  FStmtResultMap.Free;
  FResultMaps.Free;
  FKinds.Free;
  FFragments.Free;
  FStatements.Free;

  inherited;
end;

procedure TMyBatis.RegisterNode(const ANamespace, AId, AKind: string; ANode: TObject; AAllowEmptyId: Boolean = False;
  const AResultMapRef: string = ''; const ADatabaseId: string = '');
var
  LFqId: string;
begin
  if (AId = '') and not AAllowEmptyId then
    raise EMyBatisError.Create(SRes(@SElementMissingIdAttribute, [AKind]));

  if ANamespace <> '' then
    LFqId := ANamespace + '.' + AId
  else
    LFqId := AId;

  // databaseId: 맞는 DB 의 문장만 받고, 같은 id 의 일반 문장보다 앞선다(읽는 순서와 무관)
  if ADatabaseId <> '' then
  begin
    if not SameText(ADatabaseId, FDatabaseId) then
    begin
      ANode.Free;
      Exit;
    end;
    FSpecific.AddOrSetValue(LFqId, True);
  end
  else if FSpecific.ContainsKey(LFqId) then
  begin
    ANode.Free;
    Exit;
  end;

  if SameText(AKind, 'sql') then
  begin
    FFragments.AddOrSetValue(LFqId, ANode);
  end
  else
  begin
    FStatements.AddOrSetValue(LFqId, ANode);
    FKinds.AddOrSetValue(LFqId, KindFromStr(AKind));

    if AResultMapRef <> '' then
    begin
      FStmtResultMap.AddOrSetValue(LFqId, ResolveId(ANamespace, AResultMapRef));
    end;
  end;
end;

function TMyBatis.StatementKind(const AStmtId: string): TMyBatisStmtKind;
begin
  if not FKinds.TryGetValue(AStmtId, Result) then
  begin
    raise EMyBatisError.Create(SRes(@SStatementNotFound, [AStmtId]));
  end;
end;

function TMyBatis.HasStatement(const AStmtId: string): Boolean;
begin
  Result := FStatements.ContainsKey(AStmtId);
end;

function TMyBatis.StatementParamNames(const AStmtId: string): TArray<string>;
var
  LStmtObj: TObject;
begin
  if not FStatements.TryGetValue(AStmtId, LStmtObj) then
  begin
    raise EMyBatisError.Create(SRes(@SStatementNotFound, [AStmtId]));
  end;

  // BuildSQL 과 동일한 규칙으로 namespace 를 statement id 에서 역산(<include> 해석용)
  var LDotPos := AStmtId.LastIndexOf('.');
  var LNamespace := '';
  if LDotPos > 0 then
  begin
    LNamespace := AStmtId.Substring(0, LDotPos);
  end;

  var LCollector := TParamNameCollector.Create(Self);
  try
    Result := LCollector.Collect(LStmtObj as TNode, LNamespace);
  finally
    LCollector.Free;
  end;
end;

function TMyBatis.ResolveId(const ANamespace, ARef: string): string;
begin
  if (ANamespace <> '') and (Pos('.', ARef) = 0) then
    Result := ANamespace + '.' + ARef
  else
    Result := ARef;
end;

function TMyBatis.ResultMapOf(const AStmtId: string): TArray<TResultMapping>;
var
  LRmFqId: string;
  LMap: TArray<TResultMapping>;
begin
  Result := nil;

  if FStmtResultMap.TryGetValue(AStmtId, LRmFqId) and FResultMaps.TryGetValue(LRmFqId, LMap) then
  begin
    Result := LMap;
  end;
end;

procedure TMyBatis.LoadMapperString(const AXml: string);
begin
  ParseMapper(AXml);
end;

procedure TMyBatis.LoadMapperFile(const AFilePath: string);
begin
  ParseMapper(TFile.ReadAllText(AFilePath, TEncoding.UTF8));
end;

procedure TMyBatis.ParseMapper(const AXml: string);
var
  LDoc: HXmlDoc;
  LRoot: HXmlNode;
  LChild: HXmlNode;
  LSibling: HXmlNode;
  LNamespace: string;
  LName, LId: string;
  LNode: TNode;
  LRc: Integer;
  LErrBuf: array[0..1023] of WideChar;
begin
  LDoc := XML_Create;
  if LDoc = nil then
    raise EMyBatisError.Create(SRes(@SXmlDocumentCreateFailed));

  try
    LRc := XML_ParseString(LDoc, PWideChar(AXml));
    if LRc <> XML_OK then
    begin
      // 버퍼 크기-1 만큼만 채우게 하고 마지막 원소를 #0 로 막아 over-read 차단
      XML_GetLastError(LDoc, @LErrBuf[0], Length(LErrBuf) - 1);
      LErrBuf[High(LErrBuf)] := #0;
      raise EMyBatisError.Create(SRes(@SXmlParseError,
        [LRc, PWideChar(@LErrBuf[0])]));
    end;

    LRoot := XML_Root(LDoc);
    if XML_NodeValid(LRoot) = 0 then
      raise EMyBatisError.Create(SRes(@SMapperXmlRootElementMissing));

    LName := LowerCase(XmlNodeName(LRoot));

    if LName = 'mapper' then
    begin
      LNamespace := XmlAttr(LRoot, 'namespace');
      LChild := XML_FirstChild(LRoot);
      while XML_NodeValid(LChild) <> 0 do
      begin
        if XML_NodeType(LChild) = XML_NODE_ELEMENT then
        begin
          LName := LowerCase(XmlNodeName(LChild));
          LId := XmlAttr(LChild, 'id');
          if (LName = 'select') or (LName = 'insert') or (LName = 'update') or (LName = 'delete') or (LName = 'sql') then
          begin
            LNode := TNode.Create(nkRoot);
            try
              CompileXmlChildren(LChild, LNode);
              RegisterNode(LNamespace, LId, LName, LNode, False, XmlAttr(LChild, 'resultMap'), XmlAttr(LChild, 'databaseId'));
            except
              LNode.Free;
              raise;
            end;
          end
          else
          if LName = 'resultmap' then
          begin
            FResultMaps.AddOrSetValue(ResolveId(LNamespace, LId), ParseResultMappings(LChild));
          end;
        end;
        LChild := XML_NextSibling(LChild);
      end;
    end
    else
    if (LName = 'select') or (LName = 'insert') or (LName = 'update') or (LName = 'delete') then
    begin
      // <mapper> 래퍼 없는 단일 statement 루트 — id 는 빈 문자열(namespace 없음).
      // 최상위에 statement 엘리먼트가 하나 더 있으면 파스 오류(공백/주석 형제는 허용).
      LSibling := XML_NextSibling(LRoot);
      while (XML_NodeValid(LSibling) <> 0) and (XML_NodeType(LSibling) <> XML_NODE_ELEMENT) do
      begin
        LSibling := XML_NextSibling(LSibling);
      end;

      if XML_NodeValid(LSibling) <> 0 then
        raise EMyBatisError.Create(SRes(@SSingleStatementMapperMultipleRoots));

      LNode := TNode.Create(nkRoot);
      try
        CompileXmlChildren(LRoot, LNode);
        RegisterNode('', '', LName, LNode, True);
      except
        LNode.Free;
        raise;
      end;
    end
    else
    begin
      raise EMyBatisError.Create(SRes(@SRootElementMustBeMapper, [XmlNodeName(LRoot)]));
    end;
  finally
    XML_Destroy(LDoc);
  end;
end;

function TMyBatis.BuildSQL(const AStmtId: string; AParams: TMyBatisParams; out AOutParams: TArray<TParamValue>): string;
var
  LStmtObj: TObject;
  LStmt: TNode;
  LCtx: TRenderCtx;
  LNamespace: string;
  LDotPos: Integer;
  LEmptyParams: TMyBatisParams;
begin
  if not FStatements.TryGetValue(AStmtId, LStmtObj) then
    raise EMyBatisError.Create(SRes(@SUnknownStatement, [AStmtId]));

  LStmt := LStmtObj as TNode;
  LDotPos := AStmtId.LastIndexOf('.');
  if LDotPos > 0 then
    LNamespace := AStmtId.Substring(0, LDotPos)
  else
    LNamespace := '';

  LEmptyParams := nil;
  if AParams = nil then
  begin
    LEmptyParams := TMyBatisParams.Create;
    AParams := LEmptyParams;
  end;

  LCtx := TRenderCtx.Create(AParams, Self, LNamespace);
  try
    LCtx.RenderNode(LStmt);
    var LLostCondition: Boolean;
    Result := Trim(LCtx.GetSQL(LLostCondition));
    if LLostCondition and not FAllowsAllRows then
      raise EMyBatisError.Create(SRes(@SStatementLostCondition, [AStmtId]));
    AOutParams := LCtx.GetOrderedParams;
  finally
    LCtx.Free;
    LEmptyParams.Free;
  end;
end;

function TMyBatis.Query(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): TQueryResult;
var
  LSql: string;
  LP: TArray<TParamValue>;
begin
  LSql := BuildSQL(AStmtId, AParams, LP);
  if Length(LP) > 0 then
    Result := AConn.QueryResult(LSql, LP)
  else
    Result := AConn.QueryResult(LSql);
end;

function TMyBatis.QueryInt(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): Int64;
var
  LQR: TQueryResult;
begin
  LQR := Query(AConn, AStmtId, AParams);
  try
    if (LQR <> nil) and LQR.IsSelect and (LQR.RowCount > 0) and (Length(LQR.Columns) > 0) and (Length(LQR.Rows[0]) > 0) then
      Result := StrToInt64Def(LQR.Rows[0][0], 0)
    else
      Result := 0;
  finally
    LQR.Free;
  end;
end;

function TMyBatis.Execute(AConn: IDatabaseConnection; const AStmtId: string; AParams: TMyBatisParams): Int64;
var
  LSql: string;
  LP: TArray<TParamValue>;
  LQR: TQueryResult;
begin
  LSql := BuildSQL(AStmtId, AParams, LP);

  // 여러 문장은 드라이버가 글 하나로 받는 길로만 실행된다(실패는 예외). 어느 문장의 행 수인지는 알 수 없다.
  if Length(LP) = 0 then
  begin
    var LCount := 0;
    for var LPart in SplitSQLStatements(LSql) do
    begin
      if Trim(LPart) <> '' then
        Inc(LCount);
    end;
    if LCount > 1 then
    begin
      AConn.Execute(LSql);
      Exit(-1);
    end;
  end;

  // TQuery.ExecSQL 과 같은 길: 트리거의 행 수가 아니라 문장이 바꾼 행 수
  var LCounting: IDbChangeCount;
  var LRowless: IDbRowlessRun;
  if IsSingleChange(LSql) and Supports(AConn, IDbChangeCount, LCounting) then
    LQR := LCounting.QueryCounted(LSql, LP)
  else
  if Supports(AConn, IDbRowlessRun, LRowless) then
    LQR := LRowless.RunRowless(LSql, LP)
  else
  if Length(LP) > 0 then
    LQR := AConn.QueryResult(LSql, LP)
  else
    LQR := AConn.QueryResult(LSql);
  try
    // 연결은 실패를 예외가 아니라 Success 로 알린다
    if not LQR.Success then
      raise EDatabaseError.Create(LQR.ErrorMessage);
    Result := RowsChangedBy(LSql, LQR.Changes);
  finally
    LQR.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TMyBatisRegistry'}
class constructor TMyBatisRegistry.Create;
begin
  FInstance := TMyBatisRegistry.Create;
end;

class destructor TMyBatisRegistry.Destroy;
begin
  FInstance.Free;
end;

constructor TMyBatisRegistry.Create;
begin
  inherited;

  FMb := TMyBatis.Create;
  FSources := TList<string>.Create;
  FForDatabase := TObjectDictionary<string, TMyBatis>.Create([doOwnsValues]);
end;

destructor TMyBatisRegistry.Destroy;
begin
  FForDatabase.Free;
  FSources.Free;
  FMb.Free;

  inherited;
end;

class function TMyBatisRegistry.Instance: TMyBatisRegistry;
begin
  Result := FInstance;
end;

procedure TMyBatisRegistry.Clear;
begin
  FreeAndNil(FMb);

  FMb := TMyBatis.Create;
  FSources.Clear;
  FForDatabase.Clear;
end;

function TMyBatisRegistry.HasStatement(const AStmtId: string): Boolean;
begin
  Result := FMb.HasStatement(AStmtId);
end;

procedure TMyBatisRegistry.LoadFolder(const AFolder: string);
begin
  // 파일명 알파벳순으로 정렬해 로드 — OS 파일 열거 순서에 의존하면 파일 간 중복 id
  //   "마지막 승" 결과가 비결정적이 되므로, 정렬로 로드 순서를 결정론적으로 고정한다.
  var LFiles := TDirectory.GetFiles(AFolder, '*.xml');
  TArray.Sort<string>(LFiles);
  for var LFile in LFiles do
  begin
    LoadString(TFile.ReadAllText(LFile, TEncoding.UTF8));
  end;
end;

procedure TMyBatisRegistry.LoadString(const AXml: string);
begin
  FMb.LoadMapperString(AXml);
  FSources.Add(AXml);
  FForDatabase.Clear;
end;

function TMyBatisRegistry.Mapper: TMyBatis;
begin
  Result := FMb;
end;

function TMyBatisRegistry.MapperFor(const ADatabaseId: string): TMyBatis;
begin
  if ADatabaseId = '' then
    Exit(FMb);
  if not FForDatabase.TryGetValue(LowerCase(ADatabaseId), Result) then
  begin
    Result := TMyBatis.Create;
    try
      Result.DatabaseId := ADatabaseId;
      Result.AllowsAllRows := FMb.AllowsAllRows;
      for var Source in FSources do
        Result.LoadMapperString(Source);
    except
      Result.Free;
      raise;
    end;
    FForDatabase.Add(LowerCase(ADatabaseId), Result);
  end;
end;
{$ENDREGION}

var
  MyBatisTexts: array[0..12] of TResStringItem;

initialization
  MyBatisTexts[0].Res := @SOperatorMissingOperand; MyBatisTexts[0].Name := 'SOperatorMissingOperand';
  MyBatisTexts[1].Res := @SUnknownSqlFragment; MyBatisTexts[1].Name := 'SUnknownSqlFragment';
  MyBatisTexts[2].Res := @SCircularIncludeDetected; MyBatisTexts[2].Name := 'SCircularIncludeDetected';
  MyBatisTexts[3].Res := @SElementMissingIdAttribute; MyBatisTexts[3].Name := 'SElementMissingIdAttribute';
  MyBatisTexts[4].Res := @SSubstitutionNotAllowed; MyBatisTexts[4].Name := 'SSubstitutionNotAllowed';
  MyBatisTexts[5].Res := @SStatementNotFound; MyBatisTexts[5].Name := 'SStatementNotFound';
  MyBatisTexts[6].Res := @SXmlDocumentCreateFailed; MyBatisTexts[6].Name := 'SXmlDocumentCreateFailed';
  MyBatisTexts[7].Res := @SXmlParseError; MyBatisTexts[7].Name := 'SXmlParseError';
  MyBatisTexts[8].Res := @SMapperXmlRootElementMissing; MyBatisTexts[8].Name := 'SMapperXmlRootElementMissing';
  MyBatisTexts[9].Res := @SSingleStatementMapperMultipleRoots; MyBatisTexts[9].Name := 'SSingleStatementMapperMultipleRoots';
  MyBatisTexts[10].Res := @SRootElementMustBeMapper; MyBatisTexts[10].Name := 'SRootElementMustBeMapper';
  MyBatisTexts[11].Res := @SUnknownStatement; MyBatisTexts[11].Name := 'SUnknownStatement';
  MyBatisTexts[12].Res := @SStatementLostCondition; MyBatisTexts[12].Name := 'SStatementLostCondition';
  RegisterLangStrings('Data.Sql.MyBatis', MyBatisTexts);

finalization
  UnregisterLangStrings(MyBatisTexts);

end.
