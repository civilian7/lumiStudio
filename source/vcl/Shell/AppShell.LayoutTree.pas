/// <summary>
///   워크스페이스 호스트 하나의 <b>배치 나무</b> — 분할(방향·비율들)과 탭 그룹(탭들·활성 탭). UI 없는 순수 모델.
/// </summary>
/// <remarks>
///   <para>모양: <c>Split(dir, ratios[]) | Group(tabs[], active)</c>. 탭은 화면 인스턴스 키(문자열)다. 분할은
///   자식을 둘 이상 가질 수 있고, 같은 방향의 분할이 겹치면 하나로 편다(VS Code 편집 그룹과 같은 모양).</para>
///   <para>정리 규칙(모든 연산 뒤): 빈 그룹은 지운다(나무에 그룹이 하나뿐이면 빈 채로 남긴다) → 자식이 하나인
///   분할은 그 자식으로 바꾼다 → 같은 방향의 분할 안 분할은 부모로 편다 → 비율 합을 1 로 맞춘다.</para>
///   <para>JSON 모양(워크스페이스 배치 문서의 <c>tree</c>):
///   <c>{"split":"h","ratios":[0.5,0.5],"children":[{"group":["s:A#1"],"active":0},…]}</c>.
///   <c>h</c> 는 좌우로 나란히, <c>v</c> 는 위아래다. 그룹 번호는 저장하지 않고 읽을 때 새로 매긴다.</para>
///   <para>주의: VCL 을 쓰지 않는다 — 시험이 그대로 링크하고, 뷰(그룹마다 페이지 컨트롤, 분할마다 분할선)는
///   이 나무를 읽어 짓는다.</para>
/// </remarks>
unit AppShell.LayoutTree;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>분할 방향.</summary>
  TLayoutDirection = (
    /// <summary>좌우로 나란히(JSON <c>h</c>).</summary>
    sldHorizontal,
    /// <summary>위아래로(JSON <c>v</c>).</summary>
    sldVertical
  );

  /// <summary>그룹을 나눌 때 새 그룹이 설 쪽.</summary>
  TLayoutSide = (
    slsLeft,
    slsRight,
    slsTop,
    slsBottom
  );

  /// <summary>탭을 끌어 놓을 자리 — 그룹 본문 안에서 커서가 있는 곳.</summary>
  TLayoutDropZone = (
    sdzNone,
    sdzCenter,
    sdzLeft,
    sdzRight,
    sdzTop,
    sdzBottom
  );

  /// <summary>마디 종류.</summary>
  TLayoutNodeKind = (
    slnGroup,
    slnSplit
  );

  /// <summary>배치 나무의 마디 — 그룹(잎) 또는 분할.</summary>
  TLayoutNode = class
  private
    FActiveIndex: Integer;
    FChildren: TObjectList<TLayoutNode>;
    FDirection: TLayoutDirection;
    FGroupId: Integer;
    FKind: TLayoutNodeKind;
    FParent: TLayoutNode;
    FRatios: TList<Double>;
    FTabs: TList<string>;
  public
    constructor Create(AKind: TLayoutNodeKind);
    destructor Destroy; override;

    /// <summary>자식 수(분할). 그룹이면 0.</summary>
    function  ChildCount: Integer;
    /// <summary>그 번호의 자식.</summary>
    function  Child(AIndex: Integer): TLayoutNode;
    /// <summary>그 번호 자식의 몫(합은 1).</summary>
    function  Ratio(AIndex: Integer): Double;
    /// <summary>탭 수(그룹).</summary>
    function  TabCount: Integer;
    /// <summary>그 번호의 탭.</summary>
    function  Tab(AIndex: Integer): string;
    /// <summary>활성 탭. 빈 그룹이면 빈 문자열.</summary>
    function  ActiveTab: string;

    /// <summary>활성 탭 번호. 빈 그룹이면 -1.</summary>
    property ActiveIndex: Integer read FActiveIndex;
    /// <summary>분할 방향(분할만).</summary>
    property Direction: TLayoutDirection read FDirection;
    /// <summary>그룹 번호(그룹만, 1 부터). 분할이면 0.</summary>
    property GroupId: Integer read FGroupId;
    /// <summary>그룹·분할.</summary>
    property Kind: TLayoutNodeKind read FKind;
    /// <summary>부모 분할. 뿌리면 nil.</summary>
    property Parent: TLayoutNode read FParent;
  end;

  /// <summary>호스트 하나의 배치 나무.</summary>
  TLayoutTree = class
  strict private
    FActiveGroupId: Integer;
    FNextGroupId: Integer;
    FRoot: TLayoutNode;
    function  NewGroup: TLayoutNode;
    function  FindGroupNode(AGroupId: Integer): TLayoutNode;
    function  FindTab(const ATab: string; out AIndex: Integer): TLayoutNode;
    procedure CollectGroups(ANode: TLayoutNode; AList: TList<TLayoutNode>);
    procedure DetachTab(AGroup: TLayoutNode; AIndex: Integer);
    procedure InsertTab(AGroup: TLayoutNode; const ATab: string; AIndex: Integer);
    procedure ReplaceNode(AOld, ANew: TLayoutNode);
    procedure PlaceBeside(ATarget, ANew: TLayoutNode; ASide: TLayoutSide);
    procedure NormalizeNode(ANode: TLayoutNode);
    procedure Normalize;
    procedure Renumber(ANode: TLayoutNode);
    procedure WriteNode(ANode: TLayoutNode; AObject: TJsonObject);
    function  ParseNode(AObject: TJsonObject; ADepth: Integer; ASeen: TDictionary<string, Boolean>): TLayoutNode;
    function  GetActiveGroupId: Integer;
  public
    /// <summary>빈 그룹 하나짜리 나무를 만든다.</summary>
    constructor Create;
    destructor Destroy; override;

    /// <summary>빈 그룹 하나짜리 기본 나무로 되돌린다.</summary>
    procedure Clear;
    /// <summary>뿌리 마디.</summary>
    function  Root: TLayoutNode;

    /// <summary>그룹 번호들, 왼쪽·위에서부터.</summary>
    function  GroupIds: TArray<Integer>;
    /// <summary>그룹 수.</summary>
    function  GroupCount: Integer;
    /// <summary>그 번호의 그룹 마디. 없으면 nil.</summary>
    function  FindGroup(AGroupId: Integer): TLayoutNode;
    /// <summary>탭이 든 그룹 번호. 없으면 0.</summary>
    function  GroupOf(const ATab: string): Integer;
    /// <summary>그 그룹의 탭들. 없는 그룹이면 빈 배열.</summary>
    function  Tabs(AGroupId: Integer): TArray<string>;
    /// <summary>모든 탭, 그룹 차례(왼쪽·위에서부터) 그 안의 탭 차례대로.</summary>
    function  AllTabs: TArray<string>;
    /// <summary>모든 탭 수.</summary>
    function  TabCount: Integer;
    /// <summary>그 그룹의 활성 탭. 없으면 빈 문자열.</summary>
    function  ActiveTab(AGroupId: Integer): string;
    /// <summary>탭을 그 그룹의 활성 탭으로, 그 그룹을 활성 그룹으로 한다. 없는 탭이면 False.</summary>
    function  SetActive(const ATab: string): Boolean;

    /// <summary>탭을 그룹에 넣는다.</summary>
    /// <param name="ATab">탭 키. 이미 나무에 있으면 넣지 않는다(<c>Move</c> 를 쓴다).</param>
    /// <param name="AGroupId">넣을 그룹. 0 이면 활성 그룹.</param>
    /// <param name="AIndex">넣을 자리. 범위 밖이면 끝.</param>
    /// <returns>넣었으면 True.</returns>
    function  Insert(const ATab: string; AGroupId: Integer = 0; AIndex: Integer = -1): Boolean;
    /// <summary>그룹 옆에 새 그룹을 세우고 탭을 거기 둔다. 탭이 다른 그룹에 있으면 옮긴다.</summary>
    /// <param name="AGroupId">나눌 그룹.</param>
    /// <param name="ASide">새 그룹이 설 쪽.</param>
    /// <param name="ATab">새 그룹에 둘 탭.</param>
    /// <returns>새 그룹 번호. 나누지 못했으면 0 — 없는 그룹, 빈 탭 키, 그룹의 하나뿐인 탭으로 그 그룹을 나누려 함.
    ///   빈 그룹을 나누면 나누지 않고 그 그룹에 넣고 그 번호를 돌려준다.</returns>
    function  Split(AGroupId: Integer; ASide: TLayoutSide; const ATab: string): Integer;
    /// <summary>탭을 뺀다. 그룹이 비면 지우고 나무를 정리한다.</summary>
    /// <returns>뺐으면 True.</returns>
    function  Remove(const ATab: string): Boolean;
    /// <summary>탭을 다른 그룹(또는 같은 그룹의 다른 자리)으로 옮긴다. 원래 그룹이 비면 지운다.</summary>
    /// <param name="ATab">옮길 탭.</param>
    /// <param name="AGroupId">놓을 그룹.</param>
    /// <param name="AIndex">놓을 자리(옮긴 뒤의 번호). 범위 밖이면 끝.</param>
    /// <returns>옮겼으면 True. 없는 탭·그룹이면 False.</returns>
    function  Move(const ATab: string; AGroupId: Integer; AIndex: Integer = -1): Boolean;
    /// <summary>다른 호스트의 나무를 이 나무에 붙인다(떠 있는 창끼리 합치기). 성공하면 <c>ASource</c> 는 기본 나무가 된다.</summary>
    /// <param name="ASource">붙일 나무.</param>
    /// <param name="AGroupId">붙일 자리의 그룹.</param>
    /// <param name="AZone">가운데면 모든 탭을 그 그룹에, 가장자리면 나무째 그 쪽에 붙인다.</param>
    /// <returns>붙였으면 True. 빈 나무, 같은 탭이 양쪽에 있음, 없는 그룹이면 False.</returns>
    function  Merge(ASource: TLayoutTree; AGroupId: Integer; AZone: TLayoutDropZone): Boolean;
    /// <summary>분할의 자식 몫을 바꾼다(분할선을 끌었을 때). 합이 1 이 되게 고쳐 넣는다.</summary>
    /// <param name="ASplit">이 나무의 분할 마디.</param>
    /// <param name="ARatios">자식 수만큼의 몫. 0 이하·NaN 이 있으면 고르게 나눈다.</param>
    /// <returns>바꿨으면 True. 분할이 아니거나 개수가 다르면 False.</returns>
    function  SetRatios(ASplit: TLayoutNode; const ARatios: TArray<Double>): Boolean;

    /// <summary>JSON 으로 적는다.</summary>
    function  ToJson: string;
    /// <summary>
    ///   JSON 을 읽는다. 문법·모양이 틀리거나, 탭이 겹치거나, 너무 깊으면 기본 나무로 두고 False.
    /// </summary>
    function  FromJson(const AJson: string): Boolean;

    /// <summary>마지막으로 활성화한 그룹 번호(없어졌으면 첫 그룹).</summary>
    property ActiveGroupId: Integer read GetActiveGroupId;
  end;

const
  /// <summary>읽을 수 있는 나무 깊이의 상한(손으로 고친 설정이 스택을 넘치지 않게).</summary>
  LAYOUT_MAX_DEPTH = 32;

/// <summary>그룹 본문 안에서 커서가 가리키는 놓을 자리.</summary>
/// <param name="ABody">그룹 본문 사각형.</param>
/// <param name="APoint">커서(같은 좌표계).</param>
/// <returns>밖이면 sdzNone. 가장자리 띠(각 변에서 4분의 1)면 그 변, 아니면 가운데.</returns>
function  LayoutDropZoneAt(const ABody: TRect; const APoint: TPoint): TLayoutDropZone;
/// <summary>놓을 자리가 나누기면 그 쪽을 준다.</summary>
/// <returns>가장자리면 True. 가운데·없음은 False.</returns>
function  LayoutDropZoneSide(AZone: TLayoutDropZone; out ASide: TLayoutSide): Boolean;
/// <summary>놓으면 탭이 차지할 자리 — 미리보기 사각형.</summary>
/// <returns>가운데면 본문 전체, 가장자리면 그쪽 절반, 없음이면 빈 사각형.</returns>
function  LayoutDropPreview(const ABody: TRect; AZone: TLayoutDropZone): TRect;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  JSON_NUMBERS = [jdtInt, jdtLong, jdtULong, jdtFloat];
  // 가장자리 띠가 넓으면 「그 그룹에 합류」를 고르기 어렵고, 좁으면 나누기가 어렵다 — 4분의 1.
  EDGE_BAND = 0.25;
  // 비율을 저장할 때 자릿수 — 읽고 쓰기를 되풀이해도 값이 흔들리지 않게.
  RATIO_DIGITS = -4;

function DirectionOf(ASide: TLayoutSide): TLayoutDirection;
begin
  Result := sldVertical;
  if ASide in [slsLeft, slsRight] then
  begin
    Result := sldHorizontal;
  end;
end;

{ 비율을 바로잡는다 — 값이 틀린 것(NaN·0 이하)이 하나라도 있으면 고르게, 아니면 합이 1 이 되게. }
procedure NormalizeRatios(ARatios: TList<Double>);
begin
  var LCount := ARatios.Count;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LSum := 0.0;
  var LBad := False;
  for var LValue in ARatios do
  begin
    // 주의: NaN 은 어떤 비교에도 거짓이라 범위 검사를 그냥 지나간다 — 먼저 거른다.
    if IsNan(LValue) or IsInfinite(LValue) or (LValue <= 0) then
    begin
      LBad := True;
      Break;
    end;

    LSum := LSum + LValue;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if LBad or (LSum <= 0) then
    begin
      ARatios[I] := 1 / LCount;
    end
    else
    begin
      ARatios[I] := ARatios[I] / LSum;
    end;
  end;
end;

{$REGION 'TLayoutNode'}

constructor TLayoutNode.Create(AKind: TLayoutNodeKind);
begin
  inherited Create;
  FKind := AKind;
  FActiveIndex := -1;
  FChildren := TObjectList<TLayoutNode>.Create(True);
  FRatios := TList<Double>.Create;
  FTabs := TList<string>.Create;
end;

destructor TLayoutNode.Destroy;
begin
  FTabs.Free;
  FRatios.Free;
  FChildren.Free;
  inherited;
end;

function TLayoutNode.ChildCount: Integer;
begin
  Result := FChildren.Count;
end;

function TLayoutNode.Child(AIndex: Integer): TLayoutNode;
begin
  Result := FChildren[AIndex];
end;

function TLayoutNode.Ratio(AIndex: Integer): Double;
begin
  Result := FRatios[AIndex];
end;

function TLayoutNode.TabCount: Integer;
begin
  Result := FTabs.Count;
end;

function TLayoutNode.Tab(AIndex: Integer): string;
begin
  Result := FTabs[AIndex];
end;

function TLayoutNode.ActiveTab: string;
begin
  Result := '';
  if (FActiveIndex >= 0) and (FActiveIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveIndex];
  end;
end;

{$ENDREGION}

{$REGION 'TLayoutTree'}

constructor TLayoutTree.Create;
begin
  inherited Create;
  Clear;
end;

destructor TLayoutTree.Destroy;
begin
  FRoot.Free;
  inherited;
end;

procedure TLayoutTree.Clear;
begin
  FreeAndNil(FRoot);
  FNextGroupId := 1;
  FRoot := NewGroup;
  FActiveGroupId := FRoot.FGroupId;
end;

function TLayoutTree.Root: TLayoutNode;
begin
  Result := FRoot;
end;

function TLayoutTree.NewGroup: TLayoutNode;
begin
  Result := TLayoutNode.Create(slnGroup);
  Result.FGroupId := FNextGroupId;
  Inc(FNextGroupId);
end;

procedure TLayoutTree.CollectGroups(ANode: TLayoutNode; AList: TList<TLayoutNode>);
begin
  if ANode.FKind = slnGroup then
  begin
    AList.Add(ANode);
    Exit;
  end;

  for var LChild in ANode.FChildren do
  begin
    CollectGroups(LChild, AList);
  end;
end;

function TLayoutTree.FindGroupNode(AGroupId: Integer): TLayoutNode;
begin
  Result := nil;
  var LList := TList<TLayoutNode>.Create;
  try
    CollectGroups(FRoot, LList);
    for var LNode in LList do
    begin
      if LNode.FGroupId = AGroupId then
      begin
        Exit(LNode);
      end;
    end;
  finally
    LList.Free;
  end;
end;

function TLayoutTree.FindTab(const ATab: string; out AIndex: Integer): TLayoutNode;
begin
  Result := nil;
  AIndex := -1;
  var LList := TList<TLayoutNode>.Create;
  try
    CollectGroups(FRoot, LList);
    for var LNode in LList do
    begin
      AIndex := LNode.FTabs.IndexOf(ATab);
      if AIndex >= 0 then
      begin
        Exit(LNode);
      end;
    end;
  finally
    LList.Free;
  end;
end;

function TLayoutTree.GroupIds: TArray<Integer>;
begin
  Result := nil;
  var LList := TList<TLayoutNode>.Create;
  try
    CollectGroups(FRoot, LList);
    for var LNode in LList do
    begin
      Result := Result + [LNode.FGroupId];
    end;
  finally
    LList.Free;
  end;
end;

function TLayoutTree.GroupCount: Integer;
begin
  Result := Length(GroupIds);
end;

function TLayoutTree.FindGroup(AGroupId: Integer): TLayoutNode;
begin
  Result := FindGroupNode(AGroupId);
end;

function TLayoutTree.GroupOf(const ATab: string): Integer;
var
  LIndex: Integer;
begin
  Result := 0;
  var LNode := FindTab(ATab, LIndex);
  if LNode <> nil then
  begin
    Result := LNode.FGroupId;
  end;
end;

function TLayoutTree.Tabs(AGroupId: Integer): TArray<string>;
begin
  Result := nil;
  var LNode := FindGroupNode(AGroupId);
  if LNode <> nil then
  begin
    Result := LNode.FTabs.ToArray;
  end;
end;

function TLayoutTree.AllTabs: TArray<string>;
begin
  Result := nil;
  var LList := TList<TLayoutNode>.Create;
  try
    CollectGroups(FRoot, LList);
    for var LNode in LList do
    begin
      Result := Result + LNode.FTabs.ToArray;
    end;
  finally
    LList.Free;
  end;
end;

function TLayoutTree.TabCount: Integer;
begin
  Result := Length(AllTabs);
end;

function TLayoutTree.ActiveTab(AGroupId: Integer): string;
begin
  Result := '';
  var LNode := FindGroupNode(AGroupId);
  if LNode <> nil then
  begin
    Result := LNode.ActiveTab;
  end;
end;

function TLayoutTree.SetActive(const ATab: string): Boolean;
var
  LIndex: Integer;
begin
  var LNode := FindTab(ATab, LIndex);
  Result := LNode <> nil;
  if Result then
  begin
    LNode.FActiveIndex := LIndex;
    FActiveGroupId := LNode.FGroupId;
  end;
end;

function TLayoutTree.GetActiveGroupId: Integer;
begin
  if FindGroupNode(FActiveGroupId) = nil then
  begin
    var LIds := GroupIds;
    FActiveGroupId := LIds[0];
  end;

  Result := FActiveGroupId;
end;

procedure TLayoutTree.DetachTab(AGroup: TLayoutNode; AIndex: Integer);
begin
  AGroup.FTabs.Delete(AIndex);

  // 활성 탭을 뺐으면 그 자리(없으면 앞)의 탭이 활성이 된다 — 탭 줄에서 눈이 머물던 곳.
  if AGroup.FTabs.Count = 0 then
  begin
    AGroup.FActiveIndex := -1;
  end
  else
  if AIndex < AGroup.FActiveIndex then
  begin
    Dec(AGroup.FActiveIndex);
  end
  else
  if AGroup.FActiveIndex >= AGroup.FTabs.Count then
  begin
    AGroup.FActiveIndex := AGroup.FTabs.Count - 1;
  end;
end;

procedure TLayoutTree.InsertTab(AGroup: TLayoutNode; const ATab: string; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > AGroup.FTabs.Count) then
  begin
    AIndex := AGroup.FTabs.Count;
  end;

  AGroup.FTabs.Insert(AIndex, ATab);
  AGroup.FActiveIndex := AIndex;
  FActiveGroupId := AGroup.FGroupId;
end;

procedure TLayoutTree.ReplaceNode(AOld, ANew: TLayoutNode);
begin
  var LParent := AOld.FParent;
  ANew.FParent := LParent;
  AOld.FParent := nil;
  if LParent = nil then
  begin
    FRoot := ANew;
    Exit;
  end;

  // 주의: 목록에 바로 대입하지 않는다 — 소유 목록이 옛 마디를 해제한다. 꺼낸 뒤 그 자리에 끼운다.
  var LIndex := LParent.FChildren.IndexOf(AOld);
  LParent.FChildren.Extract(AOld);
  LParent.FChildren.Insert(LIndex, ANew);
end;

procedure TLayoutTree.PlaceBeside(ATarget, ANew: TLayoutNode; ASide: TLayoutSide);
begin
  var LDirection := DirectionOf(ASide);
  var LAfter := ASide in [slsRight, slsBottom];
  var LParent := ATarget.FParent;

  if (LParent <> nil) and (LParent.FDirection = LDirection) then
  begin
    // 같은 방향의 분할 안이면 형제로 끼우고 대상의 몫을 반으로 나눈다.
    var LIndex := LParent.FChildren.IndexOf(ATarget);
    var LHalf := LParent.FRatios[LIndex] / 2;
    LParent.FRatios[LIndex] := LHalf;
    if LAfter then
    begin
      Inc(LIndex);
    end;

    LParent.FChildren.Insert(LIndex, ANew);
    LParent.FRatios.Insert(LIndex, LHalf);
    ANew.FParent := LParent;
    Exit;
  end;

  var LSplit := TLayoutNode.Create(slnSplit);
  LSplit.FDirection := LDirection;
  ReplaceNode(ATarget, LSplit);
  if LAfter then
  begin
    LSplit.FChildren.Add(ATarget);
    LSplit.FChildren.Add(ANew);
  end
  else
  begin
    LSplit.FChildren.Add(ANew);
    LSplit.FChildren.Add(ATarget);
  end;

  LSplit.FRatios.Add(0.5);
  LSplit.FRatios.Add(0.5);
  ATarget.FParent := LSplit;
  ANew.FParent := LSplit;
end;

procedure TLayoutTree.NormalizeNode(ANode: TLayoutNode);
begin
  if ANode.FKind <> slnSplit then
  begin
    Exit;
  end;

  // 1) 자식부터 정리하고, 빈 그룹·빈 분할은 지우고, 자식이 하나인 분할은 그 자식으로 바꾼다.
  for var I := ANode.FChildren.Count - 1 downto 0 do
  begin
    var LChild := ANode.FChildren[I];
    NormalizeNode(LChild);

    if ((LChild.FKind = slnGroup) and (LChild.FTabs.Count = 0)) or
      ((LChild.FKind = slnSplit) and (LChild.FChildren.Count = 0)) then
    begin
      ANode.FChildren.Delete(I);
      ANode.FRatios.Delete(I);
      Continue;
    end;

    if (LChild.FKind = slnSplit) and (LChild.FChildren.Count = 1) then
    begin
      var LOnly := LChild.FChildren.Extract(LChild.FChildren[0]);
      ReplaceNode(LChild, LOnly);
      LChild.Free;
    end;
  end;

  // 2) 같은 방향의 분할 안 분할은 부모로 편다 — 몫은 부모 몫을 곱해 나눈다.
  var LPos := 0;
  while LPos < ANode.FChildren.Count do
  begin
    var LChild := ANode.FChildren[LPos];
    if (LChild.FKind = slnSplit) and (LChild.FDirection = ANode.FDirection) then
    begin
      var LShare := ANode.FRatios[LPos];
      NormalizeRatios(LChild.FRatios);
      ANode.FChildren.Extract(LChild);
      ANode.FRatios.Delete(LPos);
      for var J := 0 to LChild.FChildren.Count - 1 do
      begin
        ANode.FRatios.Insert(LPos + J, LShare * LChild.FRatios[J]);
      end;

      var LAt := LPos;
      while LChild.FChildren.Count > 0 do
      begin
        var LGrand := LChild.FChildren.Extract(LChild.FChildren[0]);
        LGrand.FParent := ANode;
        ANode.FChildren.Insert(LAt, LGrand);
        Inc(LAt);
      end;

      LChild.Free;
      Continue;
    end;

    Inc(LPos);
  end;

  NormalizeRatios(ANode.FRatios);
end;

procedure TLayoutTree.Normalize;
begin
  NormalizeNode(FRoot);

  if FRoot.FKind = slnSplit then
  begin
    if FRoot.FChildren.Count = 0 then
    begin
      FRoot.Free;
      FRoot := NewGroup;
    end
    else
    if FRoot.FChildren.Count = 1 then
    begin
      var LOld := FRoot;
      FRoot := LOld.FChildren.Extract(LOld.FChildren[0]);
      FRoot.FParent := nil;
      LOld.Free;
    end;
  end;
end;

function TLayoutTree.Insert(const ATab: string; AGroupId, AIndex: Integer): Boolean;
var
  LIndex: Integer;
begin
  if (ATab = '') or (FindTab(ATab, LIndex) <> nil) then
  begin
    Exit(False);
  end;

  if AGroupId = 0 then
  begin
    AGroupId := ActiveGroupId;
  end;

  var LGroup := FindGroupNode(AGroupId);
  if LGroup = nil then
  begin
    Exit(False);
  end;

  InsertTab(LGroup, ATab, AIndex);
  Result := True;
end;

function TLayoutTree.Split(AGroupId: Integer; ASide: TLayoutSide; const ATab: string): Integer;
var
  LSourceIndex: Integer;
begin
  Result := 0;
  var LTarget := FindGroupNode(AGroupId);
  if (ATab = '') or (LTarget = nil) then
  begin
    Exit;
  end;

  var LSource := FindTab(ATab, LSourceIndex);
  if (LSource = LTarget) and (LTarget.FTabs.Count = 1) then
  begin
    // 하나뿐인 탭을 제 옆으로 떼면 빈 그룹이 남아 곧 지워진다 — 아무것도 바뀌지 않으므로 거절한다.
    Exit;
  end;

  if LSource <> nil then
  begin
    DetachTab(LSource, LSourceIndex);
    // 원래 그룹이 비면 지운다. 대상 그룹은 마디째 살아남는다(정리는 마디를 옮길 뿐 다시 만들지 않는다).
    Normalize;
  end;

  if LTarget.FTabs.Count = 0 then
  begin
    InsertTab(LTarget, ATab, -1);
    Exit(LTarget.FGroupId);
  end;

  var LNew := NewGroup;
  LNew.FTabs.Add(ATab);
  LNew.FActiveIndex := 0;
  PlaceBeside(LTarget, LNew, ASide);
  Normalize;
  FActiveGroupId := LNew.FGroupId;
  Result := LNew.FGroupId;
end;

function TLayoutTree.Remove(const ATab: string): Boolean;
var
  LIndex: Integer;
begin
  var LGroup := FindTab(ATab, LIndex);
  Result := LGroup <> nil;
  if not Result then
  begin
    Exit;
  end;

  DetachTab(LGroup, LIndex);
  Normalize;
end;

function TLayoutTree.Move(const ATab: string; AGroupId, AIndex: Integer): Boolean;
var
  LSourceIndex: Integer;
begin
  var LSource := FindTab(ATab, LSourceIndex);
  var LTarget := FindGroupNode(AGroupId);
  if (LSource = nil) or (LTarget = nil) then
  begin
    Exit(False);
  end;

  DetachTab(LSource, LSourceIndex);
  if LSource <> LTarget then
  begin
    Normalize;
  end;

  InsertTab(LTarget, ATab, AIndex);
  Result := True;
end;

procedure TLayoutTree.Renumber(ANode: TLayoutNode);
begin
  if ANode.FKind = slnGroup then
  begin
    ANode.FGroupId := FNextGroupId;
    Inc(FNextGroupId);
    Exit;
  end;

  for var LChild in ANode.FChildren do
  begin
    Renumber(LChild);
  end;
end;

function TLayoutTree.Merge(ASource: TLayoutTree; AGroupId: Integer; AZone: TLayoutDropZone): Boolean;
var
  LDummy: Integer;
  LSide: TLayoutSide;
begin
  Result := False;
  var LTarget := FindGroupNode(AGroupId);
  if (ASource = nil) or (ASource = Self) or (LTarget = nil) then
  begin
    Exit;
  end;

  var LTabs := ASource.AllTabs;
  if Length(LTabs) = 0 then
  begin
    Exit;
  end;

  for var LTab in LTabs do
  begin
    if FindTab(LTab, LDummy) <> nil then
    begin
      Exit;
    end;
  end;

  if not LayoutDropZoneSide(AZone, LSide) then
  begin
    for var LTab in LTabs do
    begin
      InsertTab(LTarget, LTab, -1);
    end;

    ASource.Clear;
    Exit(True);
  end;

  // 나무째 떼어 온다 — 그룹 번호는 이 나무에서 새로 매긴다(두 나무의 번호가 겹칠 수 있다).
  var LSub := ASource.FRoot;
  ASource.FRoot := nil;
  ASource.Clear;
  Renumber(LSub);
  PlaceBeside(LTarget, LSub, LSide);
  Normalize;

  var LFirst := LTabs[0];
  SetActive(LFirst);
  Result := True;
end;

function TLayoutTree.SetRatios(ASplit: TLayoutNode; const ARatios: TArray<Double>): Boolean;
begin
  Result := (ASplit <> nil) and (ASplit.FKind = slnSplit) and (Length(ARatios) = ASplit.FChildren.Count);
  if not Result then
  begin
    Exit;
  end;

  // 주의: 이 나무의 마디인지 본다 — 다른 나무의 마디를 고치면 그 나무가 모르는 새 바뀐다.
  var LNode := ASplit;
  while LNode.FParent <> nil do
  begin
    LNode := LNode.FParent;
  end;

  if LNode <> FRoot then
  begin
    Exit(False);
  end;

  ASplit.FRatios.Clear;
  ASplit.FRatios.AddRange(ARatios);
  NormalizeRatios(ASplit.FRatios);
end;

procedure TLayoutTree.WriteNode(ANode: TLayoutNode; AObject: TJsonObject);
begin
  if ANode.FKind = slnGroup then
  begin
    var LTabs := AObject.A['group'];
    for var LTab in ANode.FTabs do
    begin
      LTabs.Add(LTab);
    end;

    AObject.I['active'] := System.Math.Max(ANode.FActiveIndex, 0);
    Exit;
  end;

  if ANode.FDirection = sldHorizontal then
  begin
    AObject.S['split'] := 'h';
  end
  else
  begin
    AObject.S['split'] := 'v';
  end;

  var LRatios := AObject.A['ratios'];
  for var LRatio in ANode.FRatios do
  begin
    LRatios.Add(SimpleRoundTo(LRatio, RATIO_DIGITS));
  end;

  var LChildren := AObject.A['children'];
  for var LChild in ANode.FChildren do
  begin
    WriteNode(LChild, LChildren.AddObject);
  end;
end;

function TLayoutTree.ToJson: string;
begin
  var LObj := TJsonObject.Create;
  try
    WriteNode(FRoot, LObj);
    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function TLayoutTree.ParseNode(AObject: TJsonObject; ADepth: Integer;
  ASeen: TDictionary<string, Boolean>): TLayoutNode;
begin
  Result := nil;
  if ADepth > LAYOUT_MAX_DEPTH then
  begin
    Exit;
  end;

  if AObject.Contains('group') then
  begin
    if AObject.Types['group'] <> jdtArray then
    begin
      Exit;
    end;

    var LGroup := AObject.A['group'];
    var LNode := NewGroup;
    try
      for var I := 0 to LGroup.Count - 1 do
      begin
        if LGroup.Types[I] <> jdtString then
        begin
          Exit;
        end;

        var LTab := LGroup.S[I];
        if (LTab = '') or ASeen.ContainsKey(LTab) then
        begin
          Exit;
        end;

        ASeen.Add(LTab, True);
        LNode.FTabs.Add(LTab);
      end;

      var LActive := 0;
      if AObject.Types['active'] in JSON_NUMBERS then
      begin
        LActive := AObject.I['active'];
      end;

      if LNode.FTabs.Count = 0 then
      begin
        LNode.FActiveIndex := -1;
      end
      else
      if (LActive < 0) or (LActive >= LNode.FTabs.Count) then
      begin
        LNode.FActiveIndex := 0;
      end
      else
      begin
        LNode.FActiveIndex := LActive;
      end;

      Result := LNode;
      LNode := nil;
    finally
      LNode.Free;
    end;

    Exit;
  end;

  if (AObject.Types['split'] <> jdtString) or (AObject.Types['children'] <> jdtArray) or
    (AObject.A['children'].Count = 0) then
  begin
    Exit;
  end;

  var LNode := TLayoutNode.Create(slnSplit);
  try
    var LDirection := AObject.S['split'];
    if SameText(LDirection, 'h') then
    begin
      LNode.FDirection := sldHorizontal;
    end
    else
    if SameText(LDirection, 'v') then
    begin
      LNode.FDirection := sldVertical;
    end
    else
    begin
      Exit;
    end;

    var LKids := AObject.A['children'];
    for var I := 0 to LKids.Count - 1 do
    begin
      var LChild: TLayoutNode := nil;
      if LKids.Types[I] = jdtObject then
      begin
        LChild := ParseNode(LKids.O[I], ADepth + 1, ASeen);
      end;

      if LChild = nil then
      begin
        Exit;
      end;

      LChild.FParent := LNode;
      LNode.FChildren.Add(LChild);
    end;

    // 비율 개수가 자식 수와 다르거나 숫자가 아니면 고르게 나눈다 — 배치가 어긋날 뿐 열리는 화면은 같다.
    var LUseRatios := (AObject.Types['ratios'] = jdtArray) and
      (AObject.A['ratios'].Count = LNode.FChildren.Count);
    if LUseRatios then
    begin
      var LRatios := AObject.A['ratios'];
      for var I := 0 to LRatios.Count - 1 do
      begin
        if not (LRatios.Types[I] in JSON_NUMBERS) then
        begin
          LUseRatios := False;
          Break;
        end;
      end;
    end;

    for var I := 0 to LNode.FChildren.Count - 1 do
    begin
      if LUseRatios then
      begin
        LNode.FRatios.Add(AObject.A['ratios'].F[I]);
      end
      else
      begin
        LNode.FRatios.Add(0);
      end;
    end;

    NormalizeRatios(LNode.FRatios);
    Result := LNode;
    LNode := nil;
  finally
    LNode.Free;
  end;
end;

function TLayoutTree.FromJson(const AJson: string): Boolean;
begin
  var LObject := TJsonHelper.TryParseObj(AJson);
  var LSeen := TDictionary<string, Boolean>.Create;
  var LRoot: TLayoutNode := nil;
  var LOldRoot := FRoot;
  try
    FNextGroupId := 1;
    if LObject <> nil then
    begin
      LRoot := ParseNode(LObject, 0, LSeen);
    end;
  finally
    LSeen.Free;
    LObject.Free;
  end;

  if LRoot = nil then
  begin
    Clear;
    Exit(False);
  end;

  FRoot := LRoot;
  LOldRoot.Free;
  Normalize;
  FActiveGroupId := GroupIds[0];
  Result := True;
end;

{$ENDREGION}

function LayoutDropZoneAt(const ABody: TRect; const APoint: TPoint): TLayoutDropZone;
begin
  if ABody.IsEmpty or not ABody.Contains(APoint) then
  begin
    Exit(sdzNone);
  end;

  var LLeft := (APoint.X - ABody.Left) / ABody.Width;
  var LTop := (APoint.Y - ABody.Top) / ABody.Height;
  var LRight := 1 - LLeft;
  var LBottom := 1 - LTop;
  var LNearest := System.Math.Min(System.Math.Min(LLeft, LRight), System.Math.Min(LTop, LBottom));

  if LNearest >= EDGE_BAND then
  begin
    Exit(sdzCenter);
  end;

  // 모서리에서 둘이 같으면 좌우가 이긴다 — 가로로 나누는 일이 훨씬 많다.
  if LNearest = LLeft then
  begin
    Result := sdzLeft;
  end
  else
  if LNearest = LRight then
  begin
    Result := sdzRight;
  end
  else
  if LNearest = LTop then
  begin
    Result := sdzTop;
  end
  else
  begin
    Result := sdzBottom;
  end;
end;

function LayoutDropZoneSide(AZone: TLayoutDropZone; out ASide: TLayoutSide): Boolean;
begin
  Result := True;
  ASide := slsRight;

  case AZone of
    sdzLeft:
      begin
        ASide := slsLeft;
      end;
    sdzRight:
      begin
        ASide := slsRight;
      end;
    sdzTop:
      begin
        ASide := slsTop;
      end;
    sdzBottom:
      begin
        ASide := slsBottom;
      end;
  else
    Result := False;
  end;
end;

function LayoutDropPreview(const ABody: TRect; AZone: TLayoutDropZone): TRect;
begin
  Result := ABody;

  case AZone of
    sdzNone:
      begin
        Result := TRect.Empty;
      end;
    sdzLeft:
      begin
        Result.Right := ABody.Left + ABody.Width div 2;
      end;
    sdzRight:
      begin
        Result.Left := ABody.Left + ABody.Width div 2;
      end;
    sdzTop:
      begin
        Result.Bottom := ABody.Top + ABody.Height div 2;
      end;
    sdzBottom:
      begin
        Result.Top := ABody.Top + ABody.Height div 2;
      end;
  end;
end;

end.
