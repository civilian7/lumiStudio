/// <summary>
///   그리드 필터 빌더의 조건 트리 모델과 편집 다이얼로그.
/// </summary>
/// <remarks>
///   주의: 모델은 그리드를 <b>모른다</b> — 셀 값과 컬럼 타입을 콜백으로 받는다. 그래야 세로
///   그리드·트리리스트처럼 "행 = 레코드" 축을 쓰지 않는 컨트롤도 같은 트리를 쓸 수 있고,
///   Vcl.Grid 와의 순환 참조도 생기지 않는다.
/// </remarks>
unit Vcl.GridFilterBuilder;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>트리 노드 종류.</summary>
  TFilterNodeKind = (
    fnkGroup,
    fnkCondition
  );

  /// <summary>그룹이 자식을 묶는 방식.</summary>
  TFilterGroupKind = (
    fgkAnd,
    fgkOr
  );

  /// <summary>조건 연산자.</summary>
  TFilterOp = (
    foEqual,
    foNotEqual,
    foGreater,
    foGreaterEqual,
    foLess,
    foLessEqual,
    foContains,
    foNotContains,
    foStartsWith,
    foEndsWith,
    foBetween,
    foIsEmpty,
    foIsNotEmpty
  );

  /// <summary>
  ///   컬럼을 어떤 값으로 견주는지 — 파싱 규칙을 가른다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>fckNumber</c> 와 <c>fckDate</c> 를 나누는 이유는 <b>날짜 폴백</b>이다. 숫자 컬럼에서도
  ///   날짜로 읽어 주면 품번 <c>3-5-2024</c> 같은 값이 날짜로 오인된다. 날짜 폴백은
  ///   <c>fckDate</c> 에서만 허용한다.
  /// </remarks>
  TFilterColumnKind = (
    fckText,
    fckNumber,
    fckDate
  );

  /// <summary>한 행의 지정 컬럼 값을 돌려준다(평가에 쓰는 콜백).</summary>
  /// <param name="ACol">컬럼 인덱스.</param>
  TFilterValueProc = reference to function(ACol: Integer): string;
  /// <summary>한 행의 지정 컬럼이 수나 날짜의 필드면 그 값. 글로 적고 되읽는 일을 던다.</summary>
  /// <param name="ACol">컬럼 인덱스.</param>
  /// <param name="AValue">읽은 값.</param>
  /// <returns>False 면 <c>TFilterValueProc</c> 의 글을 읽는다.</returns>
  TFilterNumberProc = reference to function(ACol: Integer; out AValue: Double): Boolean;
  /// <summary>그 컬럼의 종류(비교 방식과 값 파싱 규칙을 가른다).</summary>
  /// <param name="ACol">컬럼 인덱스.</param>
  TFilterColumnKindProc = reference to function(ACol: Integer): TFilterColumnKind;
  /// <summary>컬럼의 표시 이름(사람이 읽을 요약 문자열에 쓴다).</summary>
  /// <param name="ACol">컬럼 인덱스.</param>
  TFilterColumnNameProc = reference to function(ACol: Integer): string;
  /// <summary>컬럼에 대한 예/아니오 판정(고를 수 있는 컬럼인지 등).</summary>
  /// <param name="ACol">컬럼 인덱스.</param>
  TFilterColumnFlagProc = reference to function(ACol: Integer): Boolean;

  /// <summary>조건의 비교 값을 수로 읽어 둔 것.</summary>
  TFilterReadNumber = record
    IsRead: Boolean;
    IsNumber: Boolean;
    Text: string;
    DecimalPoint: Char;
    Number: Double;
  end;

  /// <summary>필터 조건 트리의 노드. 그룹이면 자식을 소유한다.</summary>
  TFilterNode = class
  private
    FChildren: TObjectList<TFilterNode>;
    FColIndex: Integer;
    FGroupKind: TFilterGroupKind;
    FKind: TFilterNodeKind;
    FOp: TFilterOp;
    FValue1: string;
    FValue2: string;
    { 행마다 다시 읽지 않도록 읽어 둔 비교 값 }
    FReads: array[0..1] of TFilterReadNumber;
    { 숫자 컬럼에서 견줄 수(0: Value1, 1: Value2) }
    function  TryGetNumber(AIndex: Integer; out AValue: Double): Boolean;
  public
    constructor Create(AKind: TFilterNodeKind);
    destructor Destroy; override;

    /// <summary>자식 그룹을 하나 만들어 붙인다.</summary>
    /// <param name="AGroupKind">묶는 방식.</param>
    /// <returns>추가된 그룹 노드.</returns>
    function  AddGroup(AGroupKind: TFilterGroupKind = fgkAnd): TFilterNode;
    /// <summary>자식 조건을 하나 만들어 붙인다.</summary>
    /// <param name="ACol">대상 컬럼.</param>
    /// <param name="AOp">연산자.</param>
    /// <returns>추가된 조건 노드.</returns>
    function  AddCondition(ACol: Integer; AOp: TFilterOp = foEqual): TFilterNode;
    /// <summary>이 노드와 자식 전부를 깊은 복사한다.</summary>
    function  Clone: TFilterNode;
    /// <summary>열이 옮겨졌을 때 조건들이 가리키는 열 번호를 따라 옮긴다(자식 포함).</summary>
    /// <param name="AFromIndex">옮긴 열의 원래 자리.</param>
    /// <param name="AToIndex">옮긴 열의 새 자리.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);
    /// <summary>다른 노드의 내용으로 덮어쓴다(자식 포함). 기존 자식은 해제된다.</summary>
    /// <param name="ASource">복사해 올 노드.</param>
    procedure Assign(ASource: TFilterNode);
    /// <summary>
    ///   이 조건이 판정에 쓸 수 있을 만큼 채워졌는지. 값이 필요한 연산자인데 값이 비어 있으면
    ///   <b>미완성</b>으로 보고 False 를 돌려줍니다. 그룹 노드는 항상 True 입니다.
    /// </summary>
    /// <remarks>
    ///   주의: '조건 추가' 직후의 노드는 값이 비어 있습니다. 이것을 곧바로 유효한 조건으로 세면
    ///   사용자가 값을 채우기도 전에 확인만 눌러도 아무 행도 안 남습니다. 필터 행이 빈
    ///   조건식을 통과로 보는 것(<c>MatchesFilterExpr</c>)과 같은 규칙입니다.
    ///   <c>foIsEmpty</c>/<c>foIsNotEmpty</c> 는 값이 필요 없으므로 언제나 완성입니다.
    /// </remarks>
    /// <returns>판정에 쓸 수 있으면 True.</returns>
    function  IsComplete: Boolean;
    /// <summary>
    ///   판정에 쓸 수 있는 조건(<see cref="IsComplete"/>)이 하나라도 들어 있는지.
    ///   그룹만 있거나 값이 비어 있는 조건뿐이면 False 입니다.
    /// </summary>
    function  HasConditions: Boolean;
    /// <summary>이 노드(또는 자손)에 지정 컬럼을 보는 조건이 있는지.</summary>
    /// <param name="ACol">찾을 컬럼 인덱스.</param>
    /// <returns>하나라도 있으면 True.</returns>
    function  UsesColumn(ACol: Integer): Boolean;
    /// <summary>
    ///   이 노드와 자손에서 지정 컬럼을 보는 조건을 모두 없앤다. 조건이 사라져 비게 된
    ///   그룹은 그대로 남는다(빈 그룹은 평가에서 통과이므로 결과에 영향이 없다).
    /// </summary>
    /// <param name="ACol">지울 컬럼 인덱스.</param>
    /// <returns>하나라도 지웠으면 True.</returns>
    function  RemoveColumn(ACol: Integer): Boolean;

    /// <summary>
    ///   자식 노드들. <b>그룹 노드에만 있습니다</b> — 조건 노드에서는 <c>nil</c> 이므로
    ///   <see cref="Kind"/> 를 먼저 확인해야 합니다. 소유하므로 여기서 뺀 노드는 해제됩니다.
    /// </summary>
    property Children: TObjectList<TFilterNode> read FChildren;
    /// <summary>조건이 보는 컬럼 인덱스. 그룹 노드에서는 뜻이 없습니다.</summary>
    /// <remarks>
    ///   주의: 컬럼을 지우거나 순서를 바꿔도 이 값은 따라오지 않습니다(체크리스트·필터 행도
    ///   마찬가지). 범위를 벗어나면 이름 조회가 "(컬럼 미선택)" 이 되고 그 조건은 평가에서
    ///   빠집니다 — 예외는 나지 않습니다.
    /// </remarks>
    property ColIndex: Integer read FColIndex write FColIndex;
    /// <summary>그룹 노드가 자식을 묶는 방식(AND/OR). 조건 노드에서는 뜻이 없습니다.</summary>
    property GroupKind: TFilterGroupKind read FGroupKind write FGroupKind;
    /// <summary>노드 종류. 생성 후에는 바뀌지 않습니다(그룹↔조건 전환은 새 노드로).</summary>
    property Kind: TFilterNodeKind read FKind;
    /// <summary>조건의 연산자. 컬럼 종류에 맞지 않는 연산자는 평가에서 통과 처리됩니다.</summary>
    property Op: TFilterOp read FOp write FOp;
    /// <summary>조건의 비교 값. 비어 있으면 미완성으로 보아 평가에서 빠집니다(<see cref="IsComplete"/>).</summary>
    property Value1: string read FValue1 write FValue1;
    /// <summary><c>foBetween</c> 의 두 번째 값. 그 외 연산자에서는 쓰지 않습니다.</summary>
    property Value2: string read FValue2 write FValue2;
  end;

/// <summary>
///   한 행이 트리를 통과하는지 판정한다.
/// </summary>
/// <remarks>
///   주의: 자식이 없는 그룹은 <b>통과</b>다 — 사용자가 그룹만 만들고 조건을 아직 넣지 않은 상태가
///   "아무것도 안 보이는 화면"이 되면 안 된다.
/// </remarks>
/// <param name="ANode">평가할 노드. nil 이면 True.</param>
/// <param name="AGetValue">컬럼 값을 돌려주는 콜백.</param>
/// <param name="AGetColumnKind">그 컬럼의 종류를 알려주는 콜백. nil 이면 모두 <c>fckText</c> 로 본다.</param>
/// <param name="AGetNumber">숫자·날짜 컬럼의 값을 바로 주는 콜백. nil 이면 AGetValue 의 글을 읽는다.</param>
/// <returns>통과하면 True.</returns>
function EvaluateFilterNode(ANode: TFilterNode; const AGetValue: TFilterValueProc;
  const AGetColumnKind: TFilterColumnKindProc; const AGetNumber: TFilterNumberProc = nil): Boolean;

/// <summary>트리를 JSON 문자열로 만든다.</summary>
/// <param name="ANode">루트 노드.</param>
/// <returns>JSON. ANode 가 nil 이면 빈 문자열.</returns>
function FilterNodeToJson(ANode: TFilterNode): string;

/// <summary>연산자를 화면에 보일 글자로 바꾼다(콤보 항목·트리 요약·필터 요약 패널이 함께 쓴다).</summary>
/// <param name="AOp">연산자.</param>
/// <returns>표시 문자열.</returns>
function FilterOpCaption(AOp: TFilterOp): string;

/// <summary>
///   노드 한 줄 요약 — 그룹은 결합 방식, 조건은 "컬럼 연산자 값".
/// </summary>
/// <remarks>
///   주의: 사람이 읽을 요약을 만드는 책임은 이 유닛 <b>한 곳</b>에 둔다 — 다이얼로그 트리와 그리드의
///   필터 요약 패널이 서로 다른 문구를 쓰면 같은 조건이 두 가지로 보인다.
/// </remarks>
/// <param name="ANode">요약할 노드. nil 이면 빈 문자열.</param>
/// <param name="AGetColumnName">컬럼 이름을 돌려주는 콜백. nil 이거나 빈 문자열이면 "(컬럼 미선택)".</param>
/// <returns>요약 문자열.</returns>
function DescribeFilterNode(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

/// <summary>
///   트리 전체를 한 줄 요약으로 만든다 — 중첩 그룹은 괄호로 묶는다.
/// </summary>
/// <param name="ANode">루트 노드. nil 이면 빈 문자열.</param>
/// <param name="AGetColumnName">컬럼 이름을 돌려주는 콜백.</param>
/// <returns>요약 문자열. 조건이 하나도 없으면 빈 문자열.</returns>
function DescribeFilterTree(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

/// <summary>
///   필터 비교에 쓸 날짜를 읽는다. 날짜+시각 → 날짜 → ISO 순으로 세 번 본다.
/// </summary>
/// <remarks>
///   주의: 그리드는 날짜 셀을 <b>문자열</b>로 들고 있고(앱이 <c>FormatDateTime</c> 으로 넣는다),
///   그 형식은 ISO 8601 <c>YYYY-MM-DD HH:NN:SS</c> 까지 온다. 날짜만 읽으려 하면 시각 꼬리
///   때문에 실패해 그 조건이 아무 행도 통과시키지 못한다.
///   주의: 호출부는 <b>날짜 컬럼에서만</b> 이 폴백을 태워야 한다 — 숫자 컬럼까지 태우면 품번
///   <c>3-5-2024</c> 같은 값이 날짜로 오인된다.
/// </remarks>
/// <param name="AText">셀 또는 조건에 들어 있는 글자.</param>
/// <param name="AValue">읽어 낸 날짜(시각을 포함할 수 있다).</param>
/// <returns>읽었으면 True.</returns>
function TryParseFilterDate(const AText: string; out AValue: TDateTime): Boolean;

/// <summary>필터가 셀·조건의 숫자를 읽는다 — 그리드가 숫자 열로 판정하는 것과 같은 규칙.</summary>
/// <remarks>
///   주의: 로캘 서식으로 먼저 읽고, 안 되면 천 단위 쉼표를 걷어 점(.) 소수로 읽는다 — 그리드가 「1,234.50」 이나
///   쉼표 로캘의 「3.14」 를 숫자 열로 판정하는데, 필터가 로캘로만 읽으면 그 셀들이 모든 비교에서 떨어졌다.
/// </remarks>
/// <param name="AText">셀 또는 조건의 글자.</param>
/// <param name="AValue">읽어 낸 수.</param>
/// <returns>읽었으면 True.</returns>
function TryParseFilterNumber(const AText: string; out AValue: Double): Boolean;

/// <summary>두 수를 견줍니다. <c>Double</c> 로 같아 보이면 적힌 글을 십진수로 읽어 끝자리까지 봅니다.</summary>
/// <param name="ALeftText">왼쪽 수가 적힌 글.</param>
/// <param name="ARightText">오른쪽 수가 적힌 글.</param>
/// <param name="ALeft"><see cref="TryParseFilterNumber"/> 로 읽은 왼쪽 수.</param>
/// <param name="ARight"><see cref="TryParseFilterNumber"/> 로 읽은 오른쪽 수.</param>
/// <returns>왼쪽이 작으면 음수, 같으면 0, 크면 양수.</returns>
function CompareFilterNumbers(const ALeftText, ARightText: string; const ALeft, ARight: Double): Integer;

/// <summary>
///   JSON 에서 트리를 만든다. 형식이 어긋나면 nil 을 돌려주고 로그를 남긴다.
/// </summary>
/// <param name="AJson">읽을 JSON.</param>
/// <returns>새 루트 노드(호출자가 소유). 실패하면 nil.</returns>
function FilterNodeFromJson(const AJson: string): TFilterNode;

resourcestring
  SGridFilterBuilderTreeNotObject = '필터 트리 JSON 최상위가 객체가 아닙니다';
  SGridFilterBuilderTreeNoKind = '필터 트리 JSON 에 노드 종류(kind)가 없습니다';
  SGridFilterBuilderTreeParseFailedFormat = '필터 트리 JSON 파싱 실패: %s (%s)';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.Decimals,
  Vcl.GridChangeTracker,
  System.Json,
  System.Lang,
  System.Log;
{$ENDREGION}

{$REGION 'TFilterNode'}

function TFilterNode.TryGetNumber(AIndex: Integer; out AValue: Double): Boolean;
begin
  var LText := if AIndex = 0 then FValue1 else FValue2;
  if not FReads[AIndex].IsRead or (FReads[AIndex].Text <> LText) or
    (FReads[AIndex].DecimalPoint <> FormatSettings.DecimalSeparator) then
  begin
    FReads[AIndex].IsRead := True;
    FReads[AIndex].Text := LText;
    FReads[AIndex].DecimalPoint := FormatSettings.DecimalSeparator;
    FReads[AIndex].IsNumber := TryParseFilterNumber(LText, FReads[AIndex].Number);
  end;

  AValue := FReads[AIndex].Number;
  Result := FReads[AIndex].IsNumber;
end;

constructor TFilterNode.Create(AKind: TFilterNodeKind);
begin
  inherited Create;

  FKind := AKind;
  FColIndex := -1;
  FGroupKind := fgkAnd;
  FOp := foEqual;

  if AKind = fnkGroup then
  begin
    FChildren := TObjectList<TFilterNode>.Create(True);
  end;
end;

destructor TFilterNode.Destroy;
begin
  FreeAndNil(FChildren);

  inherited;
end;

function TFilterNode.AddGroup(AGroupKind: TFilterGroupKind): TFilterNode;
begin
  Result := nil;

  if FKind <> fnkGroup then
  begin
    Exit;
  end;

  Result := TFilterNode.Create(fnkGroup);
  Result.GroupKind := AGroupKind;
  FChildren.Add(Result);
end;

function TFilterNode.AddCondition(ACol: Integer; AOp: TFilterOp): TFilterNode;
begin
  Result := nil;

  if FKind <> fnkGroup then
  begin
    Exit;
  end;

  Result := TFilterNode.Create(fnkCondition);
  Result.ColIndex := ACol;
  Result.Op := AOp;
  FChildren.Add(Result);
end;

function TFilterNode.IsComplete: Boolean;
begin
  if FKind = fnkGroup then
  begin
    Exit(True);
  end;

  { 값이 필요 없는 연산자는 언제나 완성이다. }
  if FOp in [foIsEmpty, foIsNotEmpty] then
  begin
    Exit(True);
  end;

  if Trim(FValue1) = '' then
  begin
    Exit(False);
  end;

  { '사이' 는 두 값이 다 있어야 범위가 된다 — 한쪽만 채운 상태는 아직 조건이 아니다. }
  if FOp = foBetween then
  begin
    Exit(Trim(FValue2) <> '');
  end;

  Result := True;
end;

function TFilterNode.HasConditions: Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    { 주의: 값이 비어 있는 조건은 세지 않는다 — 그러지 않으면 '조건 추가' 직후 확인만 눌러도
      아무 행도 안 남는다(사용자 눈에는 그리드가 고장난 것으로 보인다). }
    Exit(IsComplete);
  end;

  { 주의: for-in 이 아니라 인덱스 순회다 — TList<T>.GetEnumerator 는 클래스라 그룹마다 힙
    할당이 난다. 이 함수는 행 루프 밖에서 불리지만 UsesColumn 은 헤더 그리기마다 돈다. }
  for var I := 0 to FChildren.Count - 1 do
  begin
    if FChildren[I].HasConditions then
    begin
      Exit(True);
    end;
  end;
end;

function TFilterNode.UsesColumn(ACol: Integer): Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    { 미완성 조건은 아무 행도 거르지 않는다 — 헤더에 필터 표시를 붙이면 거짓말이 된다. }
    Exit((FColIndex = ACol) and IsComplete);
  end;

  for var I := 0 to FChildren.Count - 1 do
  begin
    if FChildren[I].UsesColumn(ACol) then
    begin
      Exit(True);
    end;
  end;
end;

function TFilterNode.RemoveColumn(ACol: Integer): Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    Exit;
  end;

  { 주의: 뒤에서 앞으로 훑는다 — 앞에서부터 지우면 인덱스가 밀려 조건 하나를 건너뛴다. }
  for var I := FChildren.Count - 1 downto 0 do
  begin
    var LChild := FChildren[I];

    if (LChild.Kind = fnkCondition) and (LChild.ColIndex = ACol) then
    begin
      FChildren.Delete(I);   { OwnsObjects 라 여기서 해제된다. }
      Result := True;
    end
    else
    if LChild.RemoveColumn(ACol) then
    begin
      Result := True;
    end;
  end;
end;

procedure TFilterNode.Assign(ASource: TFilterNode);
begin
  if not Assigned(ASource) then
  begin
    Exit;
  end;

  { 주의: Kind 는 바꾸지 않는다 — 그룹 노드가 조건이 되면 FChildren 이 nil 인 채 남아
    다음 AddGroup 에서 AV 가 난다. 종류가 다르면 복사하지 않는다. }
  if FKind <> ASource.Kind then
  begin
    Exit;
  end;

  FColIndex := ASource.ColIndex;
  FGroupKind := ASource.GroupKind;
  FOp := ASource.Op;
  FValue1 := ASource.Value1;
  FValue2 := ASource.Value2;

  { 주의: 자식은 먼저 복제해 두고 비운다 — 자기 자신이나 제 자손을 받으면, 먼저 비우는 순간 읽을 원본이 사라졌다
    (자기 자신이면 트리가 통째로 지워지고, 자손이면 해제된 것을 읽었다). }
  if FKind = fnkGroup then
  begin
    var LCopies: TArray<TFilterNode> := nil;
    for var I := 0 to ASource.Children.Count - 1 do
    begin
      LCopies := LCopies + [ASource.Children[I].Clone];
    end;

    FChildren.Clear;
    for var LCopy in LCopies do
    begin
      FChildren.Add(LCopy);
    end;
  end;
end;

procedure TFilterNode.MoveColumn(AFromIndex, AToIndex: Integer);
begin
  if FKind = fnkCondition then
  begin
    FColIndex := MovedColumnIndex(FColIndex, AFromIndex, AToIndex);
  end;

  if Assigned(FChildren) then
  begin
    for var LChild in FChildren do
    begin
      LChild.MoveColumn(AFromIndex, AToIndex);
    end;
  end;
end;

function TFilterNode.Clone: TFilterNode;
begin
  Result := TFilterNode.Create(FKind);
  Result.Assign(Self);
end;

{$ENDREGION}

function EvaluateFilterNode(ANode: TFilterNode; const AGetValue: TFilterValueProc;
  const AGetColumnKind: TFilterColumnKindProc; const AGetNumber: TFilterNumberProc): Boolean;

  { 주의: 중첩 파라미터 이름을 ACond 로 둔다 — ANode 로 두면 바깥 파라미터를 가려(shadow) 어느
    노드를 보고 있는지 읽는 사람이 헷갈린다. }
  function CompareCell(ACond: TFilterNode): Boolean;

    { 숫자로 못 읽으면 날짜로 한 번 더 본다 — 그리드는 날짜 셀을 문자열로 들고 있다.
      셀·조건 값 양쪽이 이 함수 하나를 같이 쓰므로 규칙이 어긋날 일이 없다.
      주의: 날짜 폴백은 fckDate 에서만이다 — 숫자 컬럼까지 태우면 품번 '3-5-2024' 가 날짜로 읽힌다. }
    function TryReadNumeric(const AInput: string; AKind: TFilterColumnKind;
      out AValue: Double): Boolean;
    begin
      { 주의: 날짜 열은 날짜로 먼저 읽는다 — 수로 먼저 읽으면 「> 2024」 가 날짜 일련번호 2024(1905년)로 읽혀 거의
        모든 행이 통과했다. }
      var LDate: TDateTime := 0;
      if (AKind = fckDate) and TryParseFilterDate(AInput, LDate) then
      begin
        AValue := LDate;
        Exit(True);
      end;

      if TryParseFilterNumber(AInput, AValue) then
      begin
        Exit(True);
      end;

      Result := False;

      if AKind <> fckDate then
      begin
        Exit;
      end;

      Result := TryParseFilterDate(AInput, LDate);

      if Result then
      begin
        AValue := LDate;
      end;
    end;

    function TryReadCondition(AIndex: Integer; AKind: TFilterColumnKind; out AValue: Double): Boolean;
    begin
      Result := if AKind = fckNumber then ACond.TryGetNumber(AIndex, AValue)
        else TryReadNumeric(if AIndex = 0 then ACond.Value1 else ACond.Value2, AKind, AValue);
    end;

  begin
    var LKind := fckText;

    if Assigned(AGetColumnKind) then
    begin
      LKind := AGetColumnKind(ACond.ColIndex);
    end;

    { 값을 바로 읽었으면 글은 Double 로 가려지지 않을 때만 짓는다 }
    var LCell: Double := 0;
    var LHasValue := (LKind <> fckText) and not (ACond.Op in [foIsEmpty, foIsNotEmpty]) and Assigned(AGetNumber) and
      AGetNumber(ACond.ColIndex, LCell);
    var LText := if LHasValue then '' else AGetValue(ACond.ColIndex);

    { 빈값 판정은 타입과 무관하다. }
    case ACond.Op of
      foIsEmpty:
        Exit(Trim(LText) = '');

      foIsNotEmpty:
        Exit(Trim(LText) <> '');
    end;

    if LKind in [fckNumber, fckDate] then
    begin
      var LV1: Double := 0;

      { 주의: 셀을 숫자로 못 읽어도 '같지 않다'는 참이다 — 빈 셀이 섞인 숫자 컬럼에 ≠ 를 걸면
        그 행들이야말로 조건을 만족한다. 무조건 False 로 떨구면 답이 틀린다.
        (그리드 필터 행의 MatchesFilterExpr 과 같은 규칙 — 두 필터가 같은 답을 내야 한다.) }
      var LCellOk := LHasValue or TryReadNumeric(LText, LKind, LCell);

      if not LCellOk and (ACond.Op <> foNotEqual) then
      begin
        Exit(False);
      end;

      if ACond.Op = foBetween then
      begin
        var LV2: Double := 0;

        if not TryReadCondition(0, LKind, LV1) or
          not TryReadCondition(1, LKind, LV2) then
        begin
          Exit(False);
        end;

        { 주의: 두 값의 순서를 정규화한다 — 거꾸로 넣었다고 아무것도 안 나오면 원인을 알 수 없다. }
        var LLo := System.Math.Min(LV1, LV2);
        var LHi := System.Math.Max(LV1, LV2);

        if LKind = fckNumber then
        begin
          if LHasValue and (SameValue(LCell, LLo) or SameValue(LCell, LHi)) then
          begin
            LText := AGetValue(ACond.ColIndex);
          end;

          var LLoText := if LV1 <= LV2 then ACond.Value1 else ACond.Value2;
          var LHiText := if LV1 <= LV2 then ACond.Value2 else ACond.Value1;
          Exit((CompareFilterNumbers(LText, LLoText, LCell, LLo) >= 0) and
            (CompareFilterNumbers(LText, LHiText, LCell, LHi) <= 0));
        end;

        { 상한이 시각 없는 날짜면 그날 끝까지 포함한다(아래 foEqual 과 같은 규칙). }
        if (LKind = fckDate) and SameValue(Frac(LHi), 0) then
        begin
          Exit((LCell >= LLo) and (LCell < LHi + 1));
        end;

        Exit((LCell >= LLo) and (LCell <= LHi));
      end;

      if not TryReadCondition(0, LKind, LV1) then
      begin
        Exit(False);
      end;

      { 조건 값은 읽혔는데 셀을 못 읽었다면 여기 오는 연산자는 foNotEqual 뿐이다 — 참. }
      if not LCellOk then
      begin
        Exit(True);
      end;

      if LKind = fckNumber then
      begin
        if LHasValue and SameValue(LCell, LV1) then
        begin
          LText := AGetValue(ACond.ColIndex);
        end;

        var LOrder := CompareFilterNumbers(LText, ACond.Value1, LCell, LV1);
        case ACond.Op of
          foEqual: Result := LOrder = 0;
          foNotEqual: Result := LOrder <> 0;
          foGreater: Result := LOrder > 0;
          foGreaterEqual: Result := LOrder >= 0;
          foLess: Result := LOrder < 0;
          foLessEqual: Result := LOrder <= 0;
        else
          { 숫자 컬럼에 문자열 연산자가 들어온 경우 — UI 가 막지만 JSON 으로는 들어올 수 있다. }
          Result := True;
        end;

        Exit;
      end;

      { 주의: 날짜 셀에 시각이 붙어 있으면 '=' 를 값 일치로 보면 안 된다. 그리드는 ctDate 를
        'yyyy-mm-dd hh:nn:ss' 로 들고 있어 날짜만 준 조건이 45514.0 과 45514.54 를 견주게 되고
        그날 행이 하나도 안 걸린다. 조건 값에 시각이 없으면 그날 하루 전체를 뜻하는 것으로 본다.
        (그리드 필터 행의 MatchesFilterExpr 과 같은 규칙 — 두 필터가 같은 답을 내야 한다.) }
      var LDayWide := (LKind = fckDate) and SameValue(Frac(LV1), 0);

      case ACond.Op of
        foEqual:
          if LDayWide then
          begin
            Result := (LCell >= LV1) and (LCell < LV1 + 1);
          end
          else
          begin
            Result := SameValue(LCell, LV1);
          end;

        foNotEqual:
          if LDayWide then
          begin
            Result := (LCell < LV1) or (LCell >= LV1 + 1);
          end
          else
          begin
            Result := not SameValue(LCell, LV1);
          end;

        foGreater:
          // 시각 없는 날짜보다 「뒤」는 그날이 끝난 뒤다(그리드 필터 행과 같은 규칙).
          if LDayWide then
          begin
            Result := LCell >= LV1 + 1;
          end
          else
          begin
            Result := LCell > LV1;
          end;

        foGreaterEqual:
          Result := LCell >= LV1;

        foLess:
          Result := LCell < LV1;

        foLessEqual:
          if LDayWide then
          begin
            Result := LCell < LV1 + 1;
          end
          else
          begin
            Result := LCell <= LV1;
          end;
      else
        { 숫자 컬럼에 문자열 연산자가 들어온 경우 — UI 가 막지만 JSON 으로는 들어올 수 있다. }
        Result := True;
      end;

      Exit;
    end;

    { 문자열 비교 — 대소문자 무시(그리드의 다른 필터와 같은 기준).
      주의: 같다·크다도 사용자 로캘로 접는다 — 포함·시작·끝(ContainsText 등)은 이미 그런데 SameText·CompareText 는
      ASCII 만 접어, 「Москва」 가 「москва」 를 포함은 하는데 같지는 않았다. }
    case ACond.Op of
      foEqual:
        Result := SameText(LText, ACond.Value1, loUserLocale);

      foNotEqual:
        Result := not SameText(LText, ACond.Value1, loUserLocale);

      foContains:
        Result := ContainsText(LText, ACond.Value1);

      foNotContains:
        Result := not ContainsText(LText, ACond.Value1);

      foStartsWith:
        Result := StartsText(ACond.Value1, LText);

      foEndsWith:
        Result := EndsText(ACond.Value1, LText);

      foBetween:
        begin
          var LLo := ACond.Value1;
          var LHi := ACond.Value2;

          if AnsiCompareText(LLo, LHi) > 0 then
          begin
            LLo := ACond.Value2;
            LHi := ACond.Value1;
          end;

          Result := (AnsiCompareText(LText, LLo) >= 0) and (AnsiCompareText(LText, LHi) <= 0);
        end;

      foGreater:
        Result := AnsiCompareText(LText, ACond.Value1) > 0;

      foGreaterEqual:
        Result := AnsiCompareText(LText, ACond.Value1) >= 0;

      foLess:
        Result := AnsiCompareText(LText, ACond.Value1) < 0;

      foLessEqual:
        Result := AnsiCompareText(LText, ACond.Value1) <= 0;
    else
      Result := True;
    end;
  end;

begin
  Result := True;

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.Kind = fnkCondition then
  begin
    { 값이 안 채워진 조건은 아직 조건이 아니다 — 통과시킨다(필터 행의 빈 조건식과 같다). }
    if not ANode.IsComplete then
    begin
      Exit;
    end;

    Exit(CompareCell(ANode));
  end;

  { 자식이 없는 그룹은 통과다. }
  if ANode.Children.Count = 0 then
  begin
    Exit;
  end;

  if ANode.GroupKind = fgkAnd then
  begin
    { 주의: 인덱스 순회다 — 이 함수는 행마다 도는 핫패스라 for-in 의 열거자 힙 할당이 그룹 수만큼 쌓인다. }
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      if not EvaluateFilterNode(ANode.Children[I], AGetValue, AGetColumnKind, AGetNumber) then
      begin
        Exit(False);
      end;
    end;

    Exit(True);
  end;

  { 주의: OR 에서는 미완성 자식을 "통과"로 세면 안 된다 — 하나만 비어 있어도 그룹 전체가 늘
    참이 되어 나머지 조건이 통째로 무력해진다. AND 와 달리 건너뛴다. }
  var LConsidered := False;
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    if not ANode.Children[I].HasConditions then
    begin
      Continue;
    end;

    LConsidered := True;

    if EvaluateFilterNode(ANode.Children[I], AGetValue, AGetColumnKind, AGetNumber) then
    begin
      Exit(True);
    end;
  end;

  { 셀 수 있는 자식이 하나도 없었으면 빈 그룹과 같다 — 통과. }
  Result := not LConsidered;
end;

function FilterNodeFromJson(const AJson: string): TFilterNode;

  function ReadNode(ASource: TJsonObject): TFilterNode;
  begin
    Result := nil;

    { 주의: children 배열에 JSON null 이 섞이면 O[I] 가 예외 없이 nil 을 돌려준다 — 여기서
      막지 않으면 아래 Contains 호출에서 AV 다. }
    if not Assigned(ASource) then
    begin
      Exit;
    end;

    { 주의: Contains 로 먼저 본다 — JsonDataObjects 는 없는 키를 읽으면 0 을 돌려주므로,
      'kind' 가 아예 없는 객체도 fnkGroup(0)으로 통과해 버린다. }
    if not ASource.Contains('kind') then
    begin
      Exit;
    end;

    var LKindVal := ASource.I['kind'];

    if (LKindVal < Ord(Low(TFilterNodeKind))) or (LKindVal > Ord(High(TFilterNodeKind))) then
    begin
      Exit;
    end;

    var LKind := TFilterNodeKind(LKindVal);
    Result := TFilterNode.Create(LKind);
    try
      if LKind = fnkGroup then
      begin
        var LGroup := ASource.I['group'];

        if (LGroup >= Ord(Low(TFilterGroupKind))) and (LGroup <= Ord(High(TFilterGroupKind))) then
        begin
          Result.GroupKind := TFilterGroupKind(LGroup);
        end;

        if ASource.Contains('children') then
        begin
          var LChildren := ASource.A['children'];

          for var I := 0 to LChildren.Count - 1 do
          begin
            var LChild := ReadNode(LChildren.O[I]);

            if Assigned(LChild) then
            begin
              Result.Children.Add(LChild);
            end;
          end;
        end;

        Exit;
      end;

      { 주의: 'col' 이 없으면 0 이 돌아오는데, 모델의 "미설정" 값은 -1 이다(Create 참조).
        가드가 없으면 구버전 저장본이 "컬럼 미선택"이 아니라 0번 컬럼으로 조용히 해석된다. }
      if ASource.Contains('col') then
      begin
        Result.ColIndex := ASource.I['col'];
      end;

      var LOp := ASource.I['op'];

      if (LOp >= Ord(Low(TFilterOp))) and (LOp <= Ord(High(TFilterOp))) then
      begin
        Result.Op := TFilterOp(LOp);
      end;

      Result.Value1 := ASource.S['v1'];
      Result.Value2 := ASource.S['v2'];
    except
      { 주의: 자기 프레임이 만든 것은 자기가 치운다 — 바깥의 FilterNodeFromJson 이 잡아 봐야
        Result := ReadNode(...) 대입이 예외로 끊겨 이 객체에 닿을 수 없다(고아가 된다).
        이미 Children 에 붙은 자식들은 TObjectList 소유라 이 해제로 함께 정리된다. }
      FreeAndNil(Result);

      raise;
    end;
  end;

begin
  Result := nil;

  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  { 주의: Parse 뿐 아니라 ReadNode 재귀까지 한 try 안에 둔다 — 자식 노드 안쪽에서 나는 형식
    오류(kind 가 숫자가 아님·children 이 배열이 아님 등)도 이 함수의 계약대로 예외를
    삼키고 nil 을 돌려줘야 하기 때문이다. }
  var LRoot: TJsonObject := nil;
  try
    try
      { 주의: Parse 는 형식이 어긋나면 예외를 던진다 — 여기서 잡아 로그로 바꾼다. 예외를 그대로
        올려 보내지 않는 것은 LoadLayout 과 같은 관행이다(저장본이 낡았다고 앱이 죽으면 안 된다). }
      LRoot := TJsonObject.Parse(AJson) as TJsonObject;

      if not Assigned(LRoot) then
      begin
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeNotObject), 'GRID');

        Exit;
      end;

      Result := ReadNode(LRoot);

      if not Assigned(Result) then
      begin
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeNoKind), 'GRID');
      end;
    except
      on E: Exception do
      begin
        { 주의: 만들다 만 트리를 버린다 — 여기서 놓치면 누수다. }
        FreeAndNil(Result);
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeParseFailedFormat, [E.Message, E.ClassName]), 'GRID');
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

function TryParseFilterNumber(const AText: string; out AValue: Double): Boolean;
begin
  Result := TryReadNumber(AText, AValue);
end;

function CompareNumberTexts(const ALeftText, ARightText: string): Integer;
begin
  Result := 0;
  var LLeft, LRight: TDecimal;
  if (ALeftText <> ARightText) and TryReadNumber(ALeftText, LLeft) and TryReadNumber(ARightText, LRight) then
  begin
    Result := TDecimal.Compare(LLeft, LRight);
  end;
end;

{ 행마다 도는 핫패스다 — 십진수 지역 변수(처음과 끝의 정리가 따른다)는 필요할 때만 부르는 위 함수에 둔다 }
function CompareFilterNumbers(const ALeftText, ARightText: string; const ALeft, ARight: Double): Integer;
begin
  Result := if SameValue(ALeft, ARight) then CompareNumberTexts(ALeftText, ARightText) else if ALeft < ARight then -1 else 1;
end;

function TryParseFilterDate(const AText: string; out AValue: TDateTime): Boolean;
begin
  AValue := 0;

  var LText := Trim(AText);

  if LText = '' then
  begin
    Exit(False);
  end;

  { 주의: 날짜+시각을 먼저 본다 — 그리드의 ctDate 셀은 'YYYY-MM-DD HH:NN:SS' 로 들어오는데
    날짜만 읽으려 하면 시각 꼬리 때문에 통째로 실패한다. }
  if TryStrToDateTime(LText, AValue) then
  begin
    Exit(True);
  end;

  { 그다음 로케일 날짜 — 사용자가 화면에서 보는 대로 친 경우다. }
  if TryStrToDate(LText, AValue) then
  begin
    Exit(True);
  end;

  { 마지막으로 ISO — 앱이 저장용으로 흔히 쓰는 형식이고, 로케일이 'yyyy-mm-dd' 가 아닌
    환경에서는 위 두 단계가 모두 실패한다. }
  var LFmt := TFormatSettings.Invariant;
  LFmt.ShortDateFormat := 'yyyy-mm-dd';
  LFmt.DateSeparator := '-';
  LFmt.TimeSeparator := ':';

  if TryStrToDateTime(LText, AValue, LFmt) then
  begin
    Exit(True);
  end;

  Result := TryStrToDate(LText, AValue, LFmt);
end;

function FilterOpCaption(AOp: TFilterOp): string;
begin
  case AOp of
    foEqual:
      begin
        Result := '=';
      end;
    foNotEqual:
      begin
        Result := '≠';
      end;
    foGreater:
      begin
        Result := '>';
      end;
    foGreaterEqual:
      begin
        Result := '≥';
      end;
    foLess:
      begin
        Result := '<';
      end;
    foLessEqual:
      begin
        Result := '≤';
      end;
    foContains:
      begin
        Result := SLangDef('grid.filterop.contains', '포함');
      end;
    foNotContains:
      begin
        Result := SLangDef('grid.filterop.notcontains', '포함 안 함');
      end;
    foStartsWith:
      begin
        Result := SLangDef('grid.filterop.startswith', '시작');
      end;
    foEndsWith:
      begin
        Result := SLangDef('grid.filterop.endswith', '끝');
      end;
    foBetween:
      begin
        Result := SLangDef('grid.filterop.between', '사이');
      end;
    foIsEmpty:
      begin
        Result := SLangDef('grid.filterop.isempty', '비어 있음');
      end;
    foIsNotEmpty:
      begin
        Result := SLangDef('grid.filterop.isnotempty', '비어 있지 않음');
      end;
  else
    begin
      Result := '';
    end;
  end;
end;

function DescribeFilterNode(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;
begin
  Result := '';

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.Kind = fnkGroup then
  begin
    if ANode.GroupKind = fgkAnd then
    begin
      Result := SLangDef('grid.filtergroup.and', '모두 만족(AND)');
    end
    else
    begin
      Result := SLangDef('grid.filtergroup.or', '하나라도 만족(OR)');
    end;

    Exit;
  end;

  var LName := '';

  if Assigned(AGetColumnName) then
  begin
    LName := AGetColumnName(ANode.ColIndex);
  end;

  if LName = '' then
  begin
    LName := SLangDef('grid.filterbuilder.nocolumn', '(열 미선택)');
  end;

  Result := LName + ' ' + FilterOpCaption(ANode.Op);

  case ANode.Op of
    foBetween:
      begin
        Result := Result + ' ' + ANode.Value1 + ' ~ ' + ANode.Value2;
      end;
    foIsEmpty,
    foIsNotEmpty:
      begin
        { 빈값 연산자는 값을 붙이지 않는다. }
      end;
  else
    begin
      Result := Result + ' ' + ANode.Value1;
    end;
  end;
end;

function DescribeFilterTree(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

  function Describe(ASource: TFilterNode; ATop: Boolean): string;
  begin
    Result := '';

    if not Assigned(ASource) then
    begin
      Exit;
    end;

    if ASource.Kind = fnkCondition then
    begin
      { 값이 안 채워진 조건은 판정에 쓰이지 않는다 — 요약에 넣으면 걸리지도 않은 조건이
        걸린 것처럼 보인다. }
      if not ASource.IsComplete then
      begin
        Exit;
      end;

      Exit(DescribeFilterNode(ASource, AGetColumnName));
    end;

    var LSep := ' AND ';

    if ASource.GroupKind = fgkOr then
    begin
      LSep := ' OR ';
    end;

    { 주의: 괄호는 실제로 적힌 항목 수로 판단한다 — Children.Count 로 세면 요약에서 빠진 빈
      그룹·미완성 조건까지 세어 항목 하나짜리 그룹이 (A) 로 나온다. }
    var LCount := 0;
    for var I := 0 to ASource.Children.Count - 1 do
    begin
      var LText := Describe(ASource.Children[I], False);

      { 조건이 하나도 없는 빈 그룹은 요약에 넣지 않는다 — 평가에서도 통과라 아무 뜻이 없다. }
      if LText = '' then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + LSep;
      end;

      Result := Result + LText;
      Inc(LCount);
    end;

    { 중첩 그룹만 괄호로 묶는다 — 루트까지 묶으면 요약이 늘 괄호로 시작한다. }
    if not ATop and (LCount > 1) then
    begin
      Result := '(' + Result + ')';
    end;
  end;

begin
  Result := Describe(ANode, True);
end;

function FilterNodeToJson(ANode: TFilterNode): string;

  { 주의: 대상 객체를 받아 채운다 — AddObject 가 만든 객체는 배열이 소유하므로, 새로 만들어
    돌려주는 방식이면 소유권이 갈린다(Vcl.Dock.Layout.WriteNode 와 같은 모양). }
  procedure WriteNode(ASource: TFilterNode; ATarget: TJsonObject);
  begin
    ATarget.I['kind'] := Ord(ASource.Kind);

    if ASource.Kind = fnkGroup then
    begin
      ATarget.I['group'] := Ord(ASource.GroupKind);

      var LChildren := ATarget.A['children'];

      for var I := 0 to ASource.Children.Count - 1 do
      begin
        WriteNode(ASource.Children[I], LChildren.AddObject);
      end;

      Exit;
    end;

    ATarget.I['col'] := ASource.ColIndex;
    ATarget.I['op'] := Ord(ASource.Op);
    ATarget.S['v1'] := ASource.Value1;
    ATarget.S['v2'] := ASource.Value2;
  end;

begin
  Result := '';

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  var LRoot := TJsonObject.Create;
  try
    WriteNode(ANode, LRoot);
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

var
  GridFilterBuilderResStrings: array[0..2] of TResStringItem;

initialization
  GridFilterBuilderResStrings[0].Res := @SGridFilterBuilderTreeNotObject; GridFilterBuilderResStrings[0].Name := 'SGridFilterBuilderTreeNotObject';
  GridFilterBuilderResStrings[1].Res := @SGridFilterBuilderTreeNoKind; GridFilterBuilderResStrings[1].Name := 'SGridFilterBuilderTreeNoKind';
  GridFilterBuilderResStrings[2].Res := @SGridFilterBuilderTreeParseFailedFormat; GridFilterBuilderResStrings[2].Name := 'SGridFilterBuilderTreeParseFailedFormat';
  RegisterLangStrings('Vcl.GridFilterBuilder', GridFilterBuilderResStrings);

finalization
  UnregisterLangStrings(GridFilterBuilderResStrings);

end.
