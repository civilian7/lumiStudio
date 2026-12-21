unit Vcl.Dock.Layout;

{
  SC 도킹 컴포넌트 — 순수 레이아웃 코어.

  도크 존 트리(중첩 분할)와 그 사각형 배분·히트테스트·구조 변경·직렬화를 담당한다.
  **컨트롤·VCL 비의존**(System.* 만 사용) — 이 계층이 순수하게 유지되는 것이 설계의 핵심이다.
  드래그드롭 좌표 판정처럼 틀리기 쉬운 계산을 UI 없이 단위테스트로 검증할 수 있게 한다
  (문서 25 리스크 2 의 완화 수단).

  [모델]
  트리의 각 노드는 리프 또는 분할이다.
    - 리프(Leaf): 패널 ID 목록 + 활성 인덱스. 목록이 2개 이상이면 그 존은 **탭 도킹**이다.
    - 분할(Split): 방향(가로/세로) + 자식 목록. 각 자식은 분할 축 방향 크기(px/%/fr)를 갖는다.
  루트는 리프일 수도 분할일 수도 있다. 빈 레이아웃의 루트는 패널 없는 리프다.

  [크기 배분]
  분할 축을 따라 고정(px) → 비율(%) → 나머지 가중분배(fr) 순으로 나눈다(CSS grid 관례,
  dashboard TDockLayout 의 배분 규칙을 축 일반화해 계승). 반올림 잔차는 **마지막 가시
  자식이 흡수**해 1px 틈이 생기지 않게 한다.

  [접기]
  접힌 노드는 배분에서 크기 0 으로 취급되고, 펼칠 때 복원할 원래 크기를 보관한다.
  접힘 상태의 스트립(자동 숨김 탭 띠) 표현은 상위 계층(Vcl.Dock.AutoHide) 몫이다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Json,
  Vcl.Dock.Types;
{$ENDREGION}

resourcestring
  SDockChildNodeNil = '자식 노드가 nil 입니다.';
  SDockRootAlreadySplit = '루트가 이미 분할되어 있습니다 — DockPanel 을 쓰십시오.';
  SDockAnchorNodeNil = '도킹 기준 노드가 nil 입니다.';
  SDockAnchorMustBeLeaf = '도킹 기준은 리프여야 합니다.';
  SDockEdgeAreaRequired = '사이트 가장자리 도킹에는 방향(좌·우·상·하)이 있어야 합니다.';
  SLayoutJsonNodeEmpty = '레이아웃 JSON 노드가 비어 있습니다.';
  SLayoutSplitNodeNoChildren = '분할 노드에 children 이 없습니다.';
  SLayoutJsonEmpty = '레이아웃 JSON 이 비어 있습니다.';
  SLayoutJsonNoRoot = '레이아웃 JSON 에 root 가 없습니다.';
  SLayoutJsonParseFailed = '레이아웃 JSON 파싱 실패: %s';
  SLayoutJsonParseFailedGeneric = '레이아웃 JSON 파싱에 실패했습니다.';
  SLayoutJsonRootNotObject = '레이아웃 JSON 최상위가 객체가 아닙니다.';

type
  TDockNode = class;

  /// <summary>노드 소멸 직전 통지 — 외부(매니저)가 노드 포인터로 만든 매핑을 정리하도록.</summary>
  TDockNodeNotify = reference to procedure(ANode: TDockNode);

  /// <summary>도크 트리의 노드. 리프는 패널 ID 와 활성 인덱스를, 분할 노드는 방향과 자식 노드를 담는다.</summary>
  TDockNode = class
  private
    FActiveIndex: Integer;
    FChildren: TObjectList<TDockNode>;
    FCollapsed: Boolean;
    FOnDestroying: TDockNodeNotify;
    FOrientation: TDockOrientation;
    FPanels: TList<string>;
    FParent: TDockNode;   // 약참조 — 소유는 부모의 FChildren 이 한다
    FRect: TRect;
    FSavedSize: TDockSize;
    FSize: TDockSize;
    function  GetChild(AIndex: Integer): TDockNode;
    function  GetChildCount: Integer;
    function  GetPanel(AIndex: Integer): string;
    function  GetPanelCount: Integer;
    procedure SetCollapsed(AValue: Boolean);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>자식이 없으면 리프다(패널을 담는 존).</summary>
    function  IsLeaf: Boolean;
    /// <summary>이 리프가 탭 존인지(패널 2개 이상).</summary>
    function  IsTabbed: Boolean;

    /// <summary>패널을 이 리프에 추가하고 활성으로 만든다. 이미 있으면 활성만 바꾼다.</summary>
    procedure AddPanel(const APanelId: string);
    /// <summary>패널을 이 리프에서 제거한다. 없으면 아무 일도 하지 않는다.</summary>
    function  RemovePanel(const APanelId: string): Boolean;
    /// <summary>패널의 인덱스(없으면 -1).</summary>
    function  IndexOfPanel(const APanelId: string): Integer;
    /// <summary>
    ///   같은 리프(탭 그룹) 안에서 패널의 <b>순서</b>를 바꾼다. 활성 패널은 그대로 유지된다.
    /// </summary>
    /// <param name="APanelId">옮길 패널 ID.</param>
    /// <param name="ANewIndex">새 위치(범위를 벗어나면 양끝으로 자른다).</param>
    /// <returns>실제로 순서가 바뀌었으면 True.</returns>
    function  MovePanel(const APanelId: string; ANewIndex: Integer): Boolean;
    /// <summary>현재 활성 패널 ID(없으면 빈 문자열).</summary>
    function  ActivePanel: string;

    /// <summary>자식을 끝에 추가하고 소유권을 가져간다.</summary>
    procedure AddChild(ANode: TDockNode; const ASize: TDockSize);
    /// <summary>자식을 지정 위치에 삽입하고 소유권을 가져간다.</summary>
    procedure InsertChild(AIndex: Integer; ANode: TDockNode; const ASize: TDockSize);
    /// <summary>자식을 목록에서 떼어내고 소유권을 호출자에게 넘긴다(해제하지 않음).</summary>
    function  ExtractChild(ANode: TDockNode): TDockNode;

    /// <summary>이 노드와 자손 중 해당 패널을 담은 리프를 찾는다(없으면 nil).</summary>
    function  FindLeafOf(const APanelId: string): TDockNode;
    /// <summary>이 노드와 자손 리프를 순회 수집한다(접힌 노드 포함).</summary>
    procedure CollectLeaves(AList: TList<TDockNode>);

    /// <summary>패널 목록에서 활성 패널의 0부터 시작하는 인덱스(초기값 -1).</summary>
    /// <remarks>주의: 대입 시 범위를 검사하지 않는다. 범위를 벗어나면 ActivePanel 은 빈 문자열을 반환한다.</remarks>
    property ActiveIndex: Integer read FActiveIndex write FActiveIndex;
    /// <summary>이 노드가 직접 소유한 자식 노드 수(접힌 자식 포함).</summary>
    property ChildCount: Integer read GetChildCount;
    /// <summary>이 노드가 소유한 자식 목록에서 0부터 시작하는 지정 위치의 노드.</summary>
    property Children[AIndex: Integer]: TDockNode read GetChild;
    /// <summary>접힘 상태. 접으면 현재 크기를 보관하고 배분에서 0 으로 취급된다.</summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed;
    /// <summary>분할 노드의 자식 배치 방향. 가로는 좌→우, 세로는 위→아래로 배치한다.</summary>
    property Orientation: TDockOrientation read FOrientation write FOrientation;
    /// <summary>이 노드에 직접 저장된 패널 ID 수.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>이 노드의 패널 목록에서 0부터 시작하는 지정 위치의 패널 ID.</summary>
    property Panels[AIndex: Integer]: string read GetPanel;
    /// <summary>이 노드가 소멸되기 직전 호출된다 — 외부가 노드 포인터로 만든 매핑(예: 노드→
    ///   사이트)을 dangling 이 되기 전에 정리하도록. 노드 트리 재구성(RemovePanel/PruneNode)이
    ///   노드를 해제할 때 발생한다.</summary>
    property OnDestroying: TDockNodeNotify read FOnDestroying write FOnDestroying;
    /// <summary>이 노드를 소유한 부모 노드(부모가 없으면 nil).</summary>
    property Parent: TDockNode read FParent;
    /// <summary>Compute 가 채운 화면 사각형.</summary>
    property Rect: TRect read FRect;
    /// <summary>부모 분할 축 방향의 크기 지정.</summary>
    property Size: TDockSize read FSize write FSize;
  end;

  /// <summary>
  ///   도크 레이아웃. 루트 노드를 소유하고 사각형 배분·히트테스트·구조 변경·JSON 직렬화를
  ///   제공한다. 컨트롤을 전혀 모르므로 단위테스트에서 그대로 쓸 수 있다.
  /// </summary>
  TDockLayout = class
  private
    FMinLeafSize: Integer;
    FRoot: TDockNode;
    procedure ComputeNode(ANode: TDockNode; const ARect: TRect);
    /// <summary>분할 노드의 자식들에게 축 길이를 배분한다(px→%→fr, 잔차는 마지막 가시 자식).</summary>
    procedure DistributeChildren(ANode: TDockNode; const ARect: TRect);
    function  LeafAtNode(ANode: TDockNode; const APoint: TPoint): TDockNode;
    /// <summary>노드를 대상 JSON 객체에 기록한다(배열이 자식 객체를 소유하는 System.Json 모델에 맞춰
    ///   새 객체를 만들어 반환하지 않고 주어진 객체를 채운다).</summary>
    procedure WriteNode(ANode: TDockNode; ATarget: TJsonObject; APPI: Integer);
    function  ReadNode(ASource: TJsonObject; APPI: Integer): TDockNode;
    procedure ScaleNode(ANode: TDockNode; AMul, ADiv: Integer);
    /// <summary>자식이 하나만 남은 분할을 그 자식으로 승격시켜 트리를 정리한다.</summary>
    procedure PruneNode(ANode: TDockNode);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>레이아웃을 비우고 패널 없는 빈 리프 루트로 되돌린다.</summary>
    procedure Clear;

    /// <summary>클라이언트 사각형을 트리 전체에 배분해 각 노드의 Rect 를 채운다.</summary>
    procedure Compute(const AClient: TRect);

    /// <summary>좌표를 품은 리프를 찾는다(없으면 nil). Compute 후에 유효하다.</summary>
    function  LeafAt(const APoint: TPoint): TDockNode;
    /// <summary>드롭 대상 판정 — 좌표 아래 리프와 붙일 방향을 돌려준다.
    ///   리프 가장자리 <see cref="EdgeFraction"/> 이내면 그 방향, 아니면 daCenter(탭 합류).</summary>
    /// <returns>리프를 찾았으면 True.</returns>
    function  DropTargetAt(const APoint: TPoint; out ALeaf: TDockNode;
      out AArea: TDockArea): Boolean;

    /// <summary>패널을 담은 리프를 찾는다(없으면 nil).</summary>
    function  FindLeafOf(const APanelId: string): TDockNode;
    /// <summary>레이아웃에 담긴 모든 패널 ID 를 트리 순서대로 수집한다.</summary>
    function  AllPanels: TArray<string>;

    /// <summary>첫 패널을 빈 루트 리프에 넣는다(빈 레이아웃 초기화용).</summary>
    procedure AddFirstPanel(const APanelId: string);
    /// <summary>기준 리프에 패널을 도킹한다.
    ///   AArea=daCenter 면 그 리프의 탭으로 합류하고, 그 외 방향이면 리프를 분할해 새 리프를 만든다.</summary>
    /// <param name="ATarget">기준 리프. 이 레이아웃 소속이어야 한다.</param>
    /// <param name="AArea">붙일 방향. daNone 은 daCenter 로 간주한다.</param>
    /// <param name="APanelId">도킹할 패널 ID.</param>
    /// <exception cref="EDockError">ATarget 이 nil 이거나 리프가 아닐 때.</exception>
    procedure DockPanel(ATarget: TDockNode; AArea: TDockArea; const APanelId: string);
    /// <summary>패널을 <b>도크 사이트 전체</b>의 한쪽 가장자리에 붙인다.</summary>
    /// <param name="AArea">붙일 가장자리. daCenter/daNone 은 쓸 수 없다(나눌 방향이 없다).</param>
    /// <param name="APanelId">도킹할 패널 ID.</param>
    /// <exception cref="EDockError">AArea 가 가장자리가 아닐 때.</exception>
    /// <remarks>
    ///   주의: <c>DockPanel</c> 은 <b>리프</b>를 기준으로 나누므로 여러 패널이 쌓인 도크에서는
    ///   커서가 얹힌 그 작은 존만 갈린다. 다이아몬드의 바깥 네 칸은 「사이트의 그 쪽」이라는
    ///   뜻이므로 루트를 기준으로 삼아야 하는데, 루트는 분할일 수 있어 <c>DockPanel</c> 에
    ///   그대로 넘기면 「도킹 기준은 리프여야 합니다」로 <b>기동 직후 죽는다</b>.
    ///   주의: 루트의 분할 방향이 이미 같으면 <b>한 겹 더 감싸지 않고</b> 양끝에 끼운다 —
    ///   감싸면 왼쪽에 두 번 붙일 때마다 중첩이 깊어져 크기 조절이 엉킨다.
    /// </remarks>
    procedure DockPanelAtEdge(AArea: TDockArea; const APanelId: string);
    /// <summary>패널을 레이아웃에서 제거하고 빈 존·홑자식 분할을 정리한다.</summary>
    /// <returns>제거했으면 True.</returns>
    function  RemovePanel(const APanelId: string): Boolean;

    /// <summary>레이아웃을 JSON 객체로 직렬화한다(호출자가 Free).</summary>
    /// <param name="APPI">트리의 px 크기가 놓인 배율. px 는 96dpi 논리값으로 환산해 기록한다. 0 이하면 96.</param>
    function  ToJson(APPI: Integer = 96): TJsonObject;
    /// <summary>JSON 객체에서 레이아웃을 복원한다(기존 내용은 버린다).</summary>
    /// <param name="APPI">복원할 배율. 기록된 96dpi 논리값 px 를 이 배율로 올린다. 0 이하면 96.</param>
    /// <exception cref="EDockError">구조가 올바르지 않을 때.</exception>
    procedure FromJson(AJson: TJsonObject; APPI: Integer = 96);
    /// <summary>JSON 문자열로 직렬화한다.</summary>
    /// <param name="APPI">트리의 px 크기가 놓인 배율. 저장 값은 96dpi 논리값이다.</param>
    function  SaveToString(APPI: Integer = 96): string;
    /// <summary>JSON 문자열에서 복원한다.</summary>
    /// <param name="APPI">복원할 배율. 저장된 논리값 px 를 이 배율로 올린다.</param>
    /// <exception cref="EDockError">파싱 실패 또는 구조 오류.</exception>
    procedure LoadFromString(const AText: string; APPI: Integer = 96);

    /// <summary>모든 노드의 px 크기(접힌 노드의 복원용 크기 포함)에 AMul/ADiv 를 곱한다.
    ///   %·fr 크기는 건드리지 않는다.</summary>
    /// <param name="AMul">새 배율(분자).</param>
    /// <param name="ADiv">이전 배율(분모).</param>
    procedure ScaleSizes(AMul, ADiv: Integer);

    /// <summary>루트 노드(항상 존재).</summary>
    property Root: TDockNode read FRoot;
    /// <summary>존이 이보다 작아지지 않게 하는 최소 픽셀(기본 40).</summary>
    property MinLeafSize: Integer read FMinLeafSize write FMinLeafSize;
  end;

const
  /// <summary>리프 가장자리에서 이 비율 이내면 분할 드롭으로 본다(0~0.5).</summary>
  SC_DOCK_EDGE_FRACTION = 0.25;
  /// <summary>존 최소 크기 기본값(px).</summary>
  SC_DOCK_MIN_LEAF_SIZE = 40;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TDockNode'}

constructor TDockNode.Create;
begin
  inherited Create;
  FChildren := TObjectList<TDockNode>.Create(True);   // 자식 소유
  FPanels := TList<string>.Create;
  FActiveIndex := -1;
  FOrientation := doHorizontal;
  FSize := TDockSize.Fraction(1);
  FSavedSize := FSize;
end;

destructor TDockNode.Destroy;
begin
  // 외부가 이 노드 포인터로 만든 매핑을 정리하도록 소멸 통지(자식 해제 전 — 이 노드 자체만 대상).
  if Assigned(FOnDestroying) then
  begin
    FOnDestroying(Self);
  end;

  FreeAndNil(FPanels);
  FreeAndNil(FChildren);
  inherited;
end;

function TDockNode.GetChild(AIndex: Integer): TDockNode;
begin
  Result := FChildren[AIndex];
end;

function TDockNode.GetChildCount: Integer;
begin
  Result := FChildren.Count;
end;

function TDockNode.GetPanel(AIndex: Integer): string;
begin
  Result := FPanels[AIndex];
end;

function TDockNode.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

procedure TDockNode.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then
  begin
    Exit;
  end;

  if AValue then
  begin
    // 접기 — 펼칠 때 되돌릴 크기를 보관한다.
    FSavedSize := FSize;
  end
  else
  begin
    FSize := FSavedSize;
  end;

  FCollapsed := AValue;
end;

function TDockNode.IsLeaf: Boolean;
begin
  Result := FChildren.Count = 0;
end;

function TDockNode.IsTabbed: Boolean;
begin
  Result := IsLeaf and (FPanels.Count > 1);
end;

function TDockNode.MovePanel(const APanelId: string; ANewIndex: Integer): Boolean;
begin
  Result := False;

  var LOld := IndexOfPanel(APanelId);
  if LOld < 0 then
  begin
    Exit;
  end;

  if ANewIndex < 0 then
  begin
    ANewIndex := 0;
  end;

  if ANewIndex > FPanels.Count - 1 then
  begin
    ANewIndex := FPanels.Count - 1;
  end;

  if ANewIndex = LOld then
  begin
    Exit;
  end;

  { 활성 패널은 <b>ID 로</b> 기억했다가 이동 뒤 인덱스를 다시 찾는다 — 인덱스로 들고 있으면
    옮기는 순간 엉뚱한 탭이 활성이 된다. }
  var LActiveId := ActivePanel;

  FPanels.Move(LOld, ANewIndex);

  if LActiveId <> '' then
  begin
    FActiveIndex := IndexOfPanel(LActiveId);
  end;

  Result := True;
end;

procedure TDockNode.AddPanel(const APanelId: string);
begin
  var LIndex := IndexOfPanel(APanelId);
  if LIndex < 0 then
  begin
    LIndex := FPanels.Add(APanelId);
  end;

  FActiveIndex := LIndex;
end;

function TDockNode.RemovePanel(const APanelId: string): Boolean;
begin
  var LIndex := IndexOfPanel(APanelId);
  Result := LIndex >= 0;
  if not Result then
  begin
    Exit;
  end;

  FPanels.Delete(LIndex);

  // 활성 인덱스를 유효 범위로 되돌린다(마지막을 지웠으면 앞으로 당긴다).
  { 주의: 활성 탭보다 앞의 것을 지우면 한 칸 당긴다 — 그대로 두면 [A,B,C] 에서 B 를 보다가 A 를 닫았을 때 C 가 보였다. }
  if FPanels.Count = 0 then
  begin
    FActiveIndex := -1;
  end
  else
  if LIndex < FActiveIndex then
  begin
    Dec(FActiveIndex);
  end
  else
  if FActiveIndex >= FPanels.Count then
  begin
    FActiveIndex := FPanels.Count - 1;
  end;
end;

function TDockNode.IndexOfPanel(const APanelId: string): Integer;
begin
  for var I := 0 to FPanels.Count - 1 do
  begin
    if SameText(FPanels[I], APanelId) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TDockNode.ActivePanel: string;
begin
  if (FActiveIndex >= 0) and (FActiveIndex < FPanels.Count) then
  begin
    Result := FPanels[FActiveIndex];
  end
  else
  begin
    Result := '';
  end;
end;

procedure TDockNode.AddChild(ANode: TDockNode; const ASize: TDockSize);
begin
  InsertChild(FChildren.Count, ANode, ASize);
end;

procedure TDockNode.InsertChild(AIndex: Integer; ANode: TDockNode; const ASize: TDockSize);
begin
  if not Assigned(ANode) then
  begin
    raise EDockError.Create(SRes(@SDockChildNodeNil));
  end;

  ANode.FSize := ASize;
  ANode.FSavedSize := ASize;
  ANode.FParent := Self;
  FChildren.Insert(AIndex, ANode);
end;

function TDockNode.ExtractChild(ANode: TDockNode): TDockNode;
begin
  Result := nil;
  var LIndex := FChildren.IndexOf(ANode);
  if LIndex < 0 then
  begin
    Exit;
  end;

  // Extract 는 OwnsObjects 여도 해제하지 않고 목록에서만 떼어낸다.
  Result := FChildren.Extract(ANode);
  if Assigned(Result) then
  begin
    Result.FParent := nil;
  end;
end;

function TDockNode.FindLeafOf(const APanelId: string): TDockNode;
begin
  if IsLeaf then
  begin
    if IndexOfPanel(APanelId) >= 0 then
    begin
      Exit(Self);
    end;

    Exit(nil);
  end;

  for var I := 0 to FChildren.Count - 1 do
  begin
    Result := FChildren[I].FindLeafOf(APanelId);
    if Assigned(Result) then
    begin
      Exit;
    end;
  end;

  Result := nil;
end;

procedure TDockNode.CollectLeaves(AList: TList<TDockNode>);
begin
  if IsLeaf then
  begin
    AList.Add(Self);
    Exit;
  end;

  for var I := 0 to FChildren.Count - 1 do
  begin
    FChildren[I].CollectLeaves(AList);
  end;
end;

{$ENDREGION}

{$REGION 'TDockLayout'}

constructor TDockLayout.Create;
begin
  inherited Create;
  FMinLeafSize := SC_DOCK_MIN_LEAF_SIZE;
  FRoot := TDockNode.Create;
end;

destructor TDockLayout.Destroy;
begin
  FreeAndNil(FRoot);
  inherited;
end;

procedure TDockLayout.Clear;
begin
  FreeAndNil(FRoot);
  FRoot := TDockNode.Create;
end;

procedure TDockLayout.Compute(const AClient: TRect);
begin
  ComputeNode(FRoot, AClient);
end;

procedure TDockLayout.ComputeNode(ANode: TDockNode; const ARect: TRect);
begin
  ANode.FRect := ARect;
  if ANode.IsLeaf then
  begin
    Exit;
  end;

  DistributeChildren(ANode, ARect);
end;

procedure TDockLayout.DistributeChildren(ANode: TDockNode; const ARect: TRect);
begin
  var LHorizontal := ANode.Orientation = doHorizontal;

  var LTotal := ARect.Height;
  if LHorizontal then
  begin
    LTotal := ARect.Width;
  end;

  if LTotal < 0 then
  begin
    LTotal := 0;
  end;

  // 1패스 — 종류별 합계. 접힌 자식은 크기 0 으로 빠진다.
  var LFixedSum := 0;
  var LPercentSum: Double := 0;
  var LFractionSum: Double := 0;
  var LLastVisible := -1;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    var LChild := ANode.Children[I];
    if LChild.Collapsed then
    begin
      Continue;
    end;

    LLastVisible := I;
    case LChild.Size.Kind of
      dskPixel:
        begin
          LFixedSum := LFixedSum + Round(LChild.Size.Value);
        end;
      dskPercent:
        begin
          LPercentSum := LPercentSum + LChild.Size.Value;
        end;
    else
      LFractionSum := LFractionSum + LChild.Size.Value;
    end;
  end;

  // fr 가 나눠 가질 나머지 — 고정과 비율이 먼저 가져간다.
  var LRemainder := LTotal - LFixedSum - Round(LTotal * LPercentSum / 100.0);
  if LRemainder < 0 then
  begin
    LRemainder := 0;
  end;

  // 2패스 — 축을 따라 순서대로 배치. 마지막 가시 자식이 반올림 잔차를 흡수해 틈을 없앤다.
  var LPos := ARect.Left;
  if not LHorizontal then
  begin
    LPos := ARect.Top;
  end;

  var LEnd := LPos + LTotal;

  { 2패스 전반 — 각 자식이 요구하는 길이를 먼저 다 구한다. }
  var LLens: TArray<Integer>;
  SetLength(LLens, ANode.ChildCount);
  var LVisible := 0;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    var LChild := ANode.Children[I];

    var LLen := 0;
    if not LChild.Collapsed then
    begin
      Inc(LVisible);
      case LChild.Size.Kind of
        dskPixel:
          begin
            LLen := Round(LChild.Size.Value);
          end;
        dskPercent:
          begin
            LLen := Round(LTotal * LChild.Size.Value / 100.0);
          end;
      else
        if LFractionSum > 0 then
        begin
          LLen := Round(LRemainder * LChild.Size.Value / LFractionSum);
        end;
      end;

      if LLen < 0 then
      begin
        LLen := 0;
      end;
    end;

    LLens[I] := LLen;
  end;

  { 주의: <b>가시 자식은 아무도 0 이 되지 않게 한다.</b> 앞 자식들이 픽셀 크기로 전체를
    먹으면 뒤 자식의 길이가 0 이 되는데, <c>TDockManager.PlaceNode</c> 가 넓이 0 인
    존의 사이트를 <c>Visible := False</c> 로 두므로 <b>그 패널이 흔적 없이 사라진다</b>.
    주의: 사라지는 것이 <b>조용해서</b> 나쁘다 — 오류도, 빈 자리도 남지 않아 사용자는 패널이
      닫힌 줄 안다. 좁게라도 보이면 손잡이를 끌어 되살릴 수 있다.
    모자라면 <b>여유 있는 쪽에서 비례로</b> 걷어 온다. 다 합쳐도 최소에 못 미칠 만큼 좁으면
    최소치 자체를 균등분으로 낮춘다(그래도 0 은 아니다). }
  if LVisible > 0 then
  begin
    var LMinEach := FMinLeafSize;
    if LMinEach * LVisible > LTotal then
    begin
      LMinEach := LTotal div LVisible;
    end;

    if LMinEach > 0 then
    begin
      var LDeficit := 0;
      var LSurplus := 0;
      for var I := 0 to ANode.ChildCount - 1 do
      begin
        if ANode.Children[I].Collapsed then
        begin
          Continue;
        end;

        if LLens[I] < LMinEach then
        begin
          Inc(LDeficit, LMinEach - LLens[I]);
        end
        else
        begin
          Inc(LSurplus, LLens[I] - LMinEach);
        end;
      end;

      if (LDeficit > 0) and (LSurplus > 0) then
      begin
        var LTaken := 0;
        for var I := 0 to ANode.ChildCount - 1 do
        begin
          if ANode.Children[I].Collapsed or (LLens[I] <= LMinEach) then
          begin
            Continue;
          end;

          var LTake := Round((LLens[I] - LMinEach) * LDeficit / LSurplus);
          if LTake > LDeficit - LTaken then
          begin
            LTake := LDeficit - LTaken;
          end;

          Dec(LLens[I], LTake);
          Inc(LTaken, LTake);
        end;
      end;

      for var I := 0 to ANode.ChildCount - 1 do
      begin
        if (not ANode.Children[I].Collapsed) and (LLens[I] < LMinEach) then
        begin
          LLens[I] := LMinEach;
        end;
      end;
    end;

    { 주의: 합이 전체를 넘으면 <b>마지막 가시 자식이 잔차를 흡수하는 규칙</b>이 그것을 0 으로
      만든다 — 픽셀 크기 자식들의 합이 이미 도크보다 클 때 그렇다. 넘치는 만큼 비례로
      줄여 마지막 몫을 남긴다(최소치 아래로는 내려가되 1 px 은 남긴다 — 0 이면 사라진다). }
    var LSum := 0;
    for var I := 0 to ANode.ChildCount - 1 do
    begin
      if not ANode.Children[I].Collapsed then
      begin
        Inc(LSum, LLens[I]);
      end;
    end;

    if (LSum > LTotal) and (LSum > 0) then
    begin
      for var I := 0 to ANode.ChildCount - 1 do
      begin
        if ANode.Children[I].Collapsed then
        begin
          Continue;
        end;

        LLens[I] := Round(LLens[I] * LTotal / LSum);
        if (LLens[I] < 1) and (LTotal >= LVisible) then
        begin
          LLens[I] := 1;
        end;
      end;
    end;
  end;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    var LChild := ANode.Children[I];
    var LLen := LLens[I];

    // 마지막 가시 자식 — 남은 길이를 전부 준다(잔차 흡수).
    if I = LLastVisible then
    begin
      LLen := LEnd - LPos;
      if LLen < 0 then
      begin
        LLen := 0;
      end;
    end;

    var LChildRect: TRect;
    if LHorizontal then
    begin
      LChildRect := TRect.Create(LPos, ARect.Top, LPos + LLen, ARect.Bottom);
    end
    else
    begin
      LChildRect := TRect.Create(ARect.Left, LPos, ARect.Right, LPos + LLen);
    end;

    ComputeNode(LChild, LChildRect);
    Inc(LPos, LLen);
  end;
end;

function TDockLayout.LeafAt(const APoint: TPoint): TDockNode;
begin
  Result := LeafAtNode(FRoot, APoint);
end;

function TDockLayout.LeafAtNode(ANode: TDockNode; const APoint: TPoint): TDockNode;
begin
  Result := nil;
  if not ANode.Rect.Contains(APoint) then
  begin
    Exit;
  end;

  if ANode.IsLeaf then
  begin
    Exit(ANode);
  end;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    Result := LeafAtNode(ANode.Children[I], APoint);
    if Assigned(Result) then
    begin
      Exit;
    end;
  end;
end;

function TDockLayout.DropTargetAt(const APoint: TPoint; out ALeaf: TDockNode;
  out AArea: TDockArea): Boolean;
begin
  AArea := daNone;
  ALeaf := LeafAt(APoint);
  Result := Assigned(ALeaf);
  if not Result then
  begin
    Exit;
  end;

  var LRect := ALeaf.Rect;
  if (LRect.Width <= 0) or (LRect.Height <= 0) then
  begin
    AArea := daCenter;
    Exit;
  end;

  // 각 변까지의 거리를 변 길이 대비 비율로 환산해 가장 가까운 변을 고른다.
  var LLeft := (APoint.X - LRect.Left) / LRect.Width;
  var LRight := (LRect.Right - APoint.X) / LRect.Width;
  var LTop := (APoint.Y - LRect.Top) / LRect.Height;
  var LBottom := (LRect.Bottom - APoint.Y) / LRect.Height;

  var LMin := LLeft;
  AArea := daLeft;

  if LRight < LMin then
  begin
    LMin := LRight;
    AArea := daRight;
  end;

  if LTop < LMin then
  begin
    LMin := LTop;
    AArea := daTop;
  end;

  if LBottom < LMin then
  begin
    LMin := LBottom;
    AArea := daBottom;
  end;

  // 어느 변에도 충분히 가깝지 않으면 가운데 = 탭 합류.
  if LMin > SC_DOCK_EDGE_FRACTION then
  begin
    AArea := daCenter;
  end;
end;

function TDockLayout.FindLeafOf(const APanelId: string): TDockNode;
begin
  Result := FRoot.FindLeafOf(APanelId);
end;

function TDockLayout.AllPanels: TArray<string>;
begin
  var LLeaves := TList<TDockNode>.Create;
  try
    FRoot.CollectLeaves(LLeaves);

    var LResult := TList<string>.Create;
    try
      for var LLeaf in LLeaves do
      begin
        for var I := 0 to LLeaf.PanelCount - 1 do
        begin
          LResult.Add(LLeaf.Panels[I]);
        end;
      end;

      Result := LResult.ToArray;
    finally
      LResult.Free;
    end;
  finally
    LLeaves.Free;
  end;
end;

procedure TDockLayout.AddFirstPanel(const APanelId: string);
begin
  if not FRoot.IsLeaf then
  begin
    raise EDockError.Create(SRes(@SDockRootAlreadySplit));
  end;

  FRoot.AddPanel(APanelId);
end;

procedure TDockLayout.DockPanel(ATarget: TDockNode; AArea: TDockArea; const APanelId: string);
begin
  if not Assigned(ATarget) then
  begin
    raise EDockError.Create(SRes(@SDockAnchorNodeNil));
  end;

  if not ATarget.IsLeaf then
  begin
    raise EDockError.Create(SRes(@SDockAnchorMustBeLeaf));
  end;

  // 탭 합류 — 분할 없이 같은 존에 넣는다.
  if AArea in [daNone, daCenter] then
  begin
    ATarget.AddPanel(APanelId);
    Exit;
  end;

  var LOrientation := doHorizontal;
  if AArea in [daTop, daBottom] then
  begin
    LOrientation := doVertical;
  end;

  // 새 패널을 담을 리프.
  var LNewLeaf := TDockNode.Create;
  LNewLeaf.AddPanel(APanelId);

  // 기준 리프를 분할로 바꾸는 대신, 기준 리프의 내용을 새 리프로 옮기고 기준을 분할로 재사용한다
  // — 이렇게 하면 호출자가 들고 있던 ATarget 참조와 부모 연결이 그대로 유지된다.
  var LMoved := TDockNode.Create;
  LMoved.FOrientation := ATarget.FOrientation;
  for var I := 0 to ATarget.PanelCount - 1 do
  begin
    LMoved.AddPanel(ATarget.Panels[I]);
  end;

  LMoved.ActiveIndex := ATarget.ActiveIndex;
  ATarget.FPanels.Clear;
  ATarget.ActiveIndex := -1;
  ATarget.FOrientation := LOrientation;

  // 기존 내용과 새 패널을 반반 나눠 갖는다.
  var LHalf := TDockSize.Fraction(1);
  if AArea in [daLeft, daTop] then
  begin
    ATarget.AddChild(LNewLeaf, LHalf);
    ATarget.AddChild(LMoved, LHalf);
  end
  else
  begin
    ATarget.AddChild(LMoved, LHalf);
    ATarget.AddChild(LNewLeaf, LHalf);
  end;
end;

procedure TDockLayout.DockPanelAtEdge(AArea: TDockArea; const APanelId: string);
begin
  if AArea in [daNone, daCenter] then
  begin
    raise EDockError.Create(SRes(@SDockEdgeAreaRequired));
  end;

  { 루트가 리프면 나눌 상대가 하나뿐이라 기존 경로가 그대로 맞는다. }
  if FRoot.IsLeaf then
  begin
    DockPanel(FRoot, AArea, APanelId);
    Exit;
  end;

  var LOrientation := doHorizontal;
  if AArea in [daTop, daBottom] then
  begin
    LOrientation := doVertical;
  end;

  var LNewLeaf := TDockNode.Create;
  LNewLeaf.AddPanel(APanelId);

  var LHalf := TDockSize.Fraction(1);

  { 방향이 이미 같으면 그 축의 양끝에 끼우기만 한다. }
  if FRoot.FOrientation = LOrientation then
  begin
    if AArea in [daLeft, daTop] then
    begin
      FRoot.InsertChild(0, LNewLeaf, LHalf);
    end
    else
    begin
      FRoot.AddChild(LNewLeaf, LHalf);
    end;

    Exit;
  end;

  { 방향이 다르면 루트를 새 축의 분할로 <b>재사용</b>하고 기존 자식들을 한 겹 아래로 내린다 —
    DockPanel 이 리프에 쓰는 것과 같은 수법이다. 루트 객체를 바꾸지 않으므로 밖에서 들고
    있는 루트 참조가 그대로 산다. 주의: 자식의 Size 는 옮기면서 <b>보존</b>한다(사용자가 맞춰 둔
    분할 비율이다 — 여기서 균등으로 되돌리면 붙일 때마다 배치가 튄다). }
  var LMoved := TDockNode.Create;
  LMoved.FOrientation := FRoot.FOrientation;
  while FRoot.ChildCount > 0 do
  begin
    var LChild := FRoot.Children[0];
    var LSize := LChild.Size;
    FRoot.ExtractChild(LChild);
    LMoved.AddChild(LChild, LSize);
  end;

  FRoot.FOrientation := LOrientation;

  if AArea in [daLeft, daTop] then
  begin
    FRoot.AddChild(LNewLeaf, LHalf);
    FRoot.AddChild(LMoved, LHalf);
  end
  else
  begin
    FRoot.AddChild(LMoved, LHalf);
    FRoot.AddChild(LNewLeaf, LHalf);
  end;
end;

function TDockLayout.RemovePanel(const APanelId: string): Boolean;
begin
  var LLeaf := FindLeafOf(APanelId);
  Result := Assigned(LLeaf);
  if not Result then
  begin
    Exit;
  end;

  LLeaf.RemovePanel(APanelId);

  // 아직 패널이 남아 있으면 구조는 그대로 둔다.
  if LLeaf.PanelCount > 0 then
  begin
    Exit;
  end;

  // 빈 리프가 루트면 그대로 빈 레이아웃으로 남긴다.
  var LParent := LLeaf.Parent;
  if not Assigned(LParent) then
  begin
    Exit;
  end;

  // 빈 리프를 부모에서 떼어 해제하고, 홑자식이 된 분할을 정리한다.
  var LOrphan := LParent.ExtractChild(LLeaf);
  LOrphan.Free;
  PruneNode(LParent);
end;

procedure TDockLayout.PruneNode(ANode: TDockNode);
begin
  if not Assigned(ANode) or ANode.IsLeaf then
  begin
    Exit;
  end;

  if ANode.ChildCount <> 1 then
  begin
    Exit;
  end;

  // 자식이 하나뿐인 분할 — 그 자식의 내용을 부모로 끌어올려 불필요한 계층을 없앤다.
  var LOnly := ANode.ExtractChild(ANode.Children[0]);
  try
    ANode.FOrientation := LOnly.FOrientation;
    ANode.FPanels.Clear;
    for var I := 0 to LOnly.PanelCount - 1 do
    begin
      ANode.FPanels.Add(LOnly.Panels[I]);
    end;

    ANode.ActiveIndex := LOnly.ActiveIndex;

    { 주의: 접힘 상태도 이어받는다 — 승격된 잎이 접혀 있었는데 부모로 올라가며 풀려, 옆 판을 닫으면 접어 둔 판이
      펼쳐지고 접기 전 크기도 잃었다. }
    if LOnly.IsLeaf then
    begin
      ANode.FCollapsed := LOnly.FCollapsed;
      ANode.FSavedSize := LOnly.FSavedSize;
    end;

    // 손자들을 그대로 이어받는다(크기 지정 보존).
    while LOnly.ChildCount > 0 do
    begin
      var LGrand := LOnly.Children[0];
      var LSize := LGrand.Size;
      LOnly.ExtractChild(LGrand);
      ANode.AddChild(LGrand, LSize);
    end;
  finally
    LOnly.Free;
  end;

  // 승격 결과 다시 홑자식이 될 수 있으므로 위로 올라가며 정리한다.
  PruneNode(ANode.Parent);
end;

// px 크기만 배율을 바꾼다. %·fr 은 화면 배율과 무관하다.
function ScalePixelSize(const ASize: TDockSize; AMul, ADiv: Integer): TDockSize;
begin
  Result := ASize;
  if (ASize.Kind = dskPixel) and (ADiv > 0) then
  begin
    Result := TDockSize.Pixel(ASize.Value * AMul / ADiv);
  end;
end;

procedure TDockLayout.WriteNode(ANode: TDockNode; ATarget: TJsonObject; APPI: Integer);
begin
  // 저장은 정수 논리 px 로 — 소수가 남으면 왕복할 때마다 값이 흔들린다.
  var LSize := ScalePixelSize(ANode.Size, 96, APPI);
  if LSize.Kind = dskPixel then
  begin
    LSize := TDockSize.Pixel(Round(LSize.Value));
  end;

  ATarget.S['size'] := LSize.ToString;
  if ANode.Collapsed then
  begin
    var LSaved := ScalePixelSize(ANode.FSavedSize, 96, APPI);
    if LSaved.Kind = dskPixel then
    begin
      LSaved := TDockSize.Pixel(Round(LSaved.Value));
    end;

    ATarget.B['collapsed'] := True;
    ATarget.S['savedSize'] := LSaved.ToString;
  end;

  if ANode.IsLeaf then
  begin
    ATarget.S['kind'] := 'leaf';
    ATarget.I['active'] := ANode.ActiveIndex;

    var LPanels := ATarget.A['panels'];
    for var I := 0 to ANode.PanelCount - 1 do
    begin
      LPanels.Add(ANode.Panels[I]);
    end;
  end
  else
  begin
    ATarget.S['kind'] := 'split';
    ATarget.S['orientation'] := SCDockOrientationToStr(ANode.Orientation);

    var LChildren := ATarget.A['children'];
    for var I := 0 to ANode.ChildCount - 1 do
    begin
      // AddObject 가 만든 객체는 배열이 소유한다 — 여기서 Free 하지 않는다.
      WriteNode(ANode.Children[I], LChildren.AddObject, APPI);
    end;
  end;
end;

function TDockLayout.ReadNode(ASource: TJsonObject; APPI: Integer): TDockNode;
begin
  if not Assigned(ASource) then
  begin
    raise EDockError.Create(SRes(@SLayoutJsonNodeEmpty));
  end;

  Result := TDockNode.Create;
  try
    var LSizeText := '1fr';
    if ASource.Contains('size') then
    begin
      LSizeText := ASource.S['size'];
    end;

    var LSize: TDockSize;
    if TDockSize.TryParse(LSizeText, LSize) then
    begin
      LSize := ScalePixelSize(LSize, APPI, 96);
      Result.Size := LSize;
      Result.FSavedSize := LSize;
    end;

    if ASource.Contains('savedSize') then
    begin
      var LSaved: TDockSize;
      if TDockSize.TryParse(ASource.S['savedSize'], LSaved) then
      begin
        Result.FSavedSize := ScalePixelSize(LSaved, APPI, 96);
      end;
    end;

    var LKind := 'leaf';
    if ASource.Contains('kind') then
    begin
      LKind := ASource.S['kind'];
    end;

    if SameText(LKind, 'split') then
    begin
      if ASource.Contains('orientation') then
      begin
        Result.Orientation := SCDockStrToOrientation(ASource.S['orientation']);
      end;

      if not ASource.Contains('children') then
      begin
        raise EDockError.Create(SRes(@SLayoutSplitNodeNoChildren));
      end;

      var LChildren := ASource.A['children'];
      for var I := 0 to LChildren.Count - 1 do
      begin
        var LChild := ReadNode(LChildren.O[I], APPI);
        Result.AddChild(LChild, LChild.Size);
      end;
    end
    else
    begin
      if ASource.Contains('panels') then
      begin
        var LPanels := ASource.A['panels'];
        for var I := 0 to LPanels.Count - 1 do
        begin
          Result.FPanels.Add(LPanels.S[I]);
        end;
      end;

      if ASource.Contains('active') then
      begin
        Result.ActiveIndex := ASource.I['active'];
      end
      else
      begin
        Result.ActiveIndex := -1;
      end;

      // 활성 인덱스를 유효 범위로 보정한다(손상된 파일 방어).
      if Result.ActiveIndex >= Result.PanelCount then
      begin
        Result.ActiveIndex := Result.PanelCount - 1;
      end;
    end;

    // 접힘은 크기 복원 로직(SetCollapsed)을 타지 않도록 필드에 직접 반영한다.
    Result.FCollapsed := ASource.Contains('collapsed') and ASource.B['collapsed'];
  except
    Result.Free;
    raise;
  end;
end;

function TDockLayout.ToJson(APPI: Integer): TJsonObject;
begin
  if APPI <= 0 then
  begin
    APPI := 96;
  end;

  Result := TJsonObject.Create;
  try
    Result.I['version'] := 1;
    WriteNode(FRoot, Result.O['root'], APPI);
  except
    Result.Free;
    raise;
  end;
end;

procedure TDockLayout.FromJson(AJson: TJsonObject; APPI: Integer);
begin
  if APPI <= 0 then
  begin
    APPI := 96;
  end;

  if not Assigned(AJson) then
  begin
    raise EDockError.Create(SRes(@SLayoutJsonEmpty));
  end;

  if not AJson.Contains('root') then
  begin
    raise EDockError.Create(SRes(@SLayoutJsonNoRoot));
  end;

  var LNewRoot := ReadNode(AJson.O['root'], APPI);
  FreeAndNil(FRoot);
  FRoot := LNewRoot;
end;

function TDockLayout.SaveToString(APPI: Integer): string;
begin
  var LJson := ToJson(APPI);
  try
    Result := LJson.ToJSON;
  finally
    LJson.Free;
  end;
end;

procedure TDockLayout.LoadFromString(const AText: string; APPI: Integer);
var
  LValue: TJsonBaseObject;
begin
  // System.Json 은 파싱 실패 시 EJsonParserException 을 던진다 — 도킹 도메인 예외로 감싼다.
  try
    LValue := TJsonBaseObject.Parse(AText);
  except
    on E: EJsonException do
    begin
      raise EDockError.Create(SRes(@SLayoutJsonParseFailed, [E.Message]));
    end;
  end;

  if not Assigned(LValue) then
  begin
    raise EDockError.Create(SRes(@SLayoutJsonParseFailedGeneric));
  end;

  try
    if not (LValue is TJsonObject) then
    begin
      raise EDockError.Create(SRes(@SLayoutJsonRootNotObject));
    end;

    // 주의: 형이 어긋난 값(children 이 배열이 아니라 객체인 것 같은)은 System.Json 의 캐스트 예외로 나온다 — 문서대로
    //   도킹 예외로 바꿔야 EDockError 만 잡는 호출자가 죽지 않는다.
    try
      FromJson(TJsonObject(LValue), APPI);
    except
      on E: EJsonException do
      begin
        raise EDockError.Create(SRes(@SLayoutJsonParseFailed, [E.Message]));
      end;
    end;
  finally
    LValue.Free;
  end;
end;

procedure TDockLayout.ScaleNode(ANode: TDockNode; AMul, ADiv: Integer);
begin
  ANode.Size := ScalePixelSize(ANode.Size, AMul, ADiv);
  ANode.FSavedSize := ScalePixelSize(ANode.FSavedSize, AMul, ADiv);

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    ScaleNode(ANode.Children[I], AMul, ADiv);
  end;
end;

procedure TDockLayout.ScaleSizes(AMul, ADiv: Integer);
begin
  // 배율이 바뀌면 VCL 은 컨트롤만 올리고 트리의 px 값은 모른다 — 안 올리면 다른 모니터로 옮긴 순간 분할이 어긋난다.
  if (AMul <= 0) or (ADiv <= 0) or (AMul = ADiv) then
  begin
    Exit;
  end;

  ScaleNode(FRoot, AMul, ADiv);
end;

{$ENDREGION}

var
  LayoutResStrings: array[0..11] of TResStringItem;

initialization
  LayoutResStrings[0].Res := @SDockChildNodeNil; LayoutResStrings[0].Name := 'SDockChildNodeNil';
  LayoutResStrings[1].Res := @SDockRootAlreadySplit; LayoutResStrings[1].Name := 'SDockRootAlreadySplit';
  LayoutResStrings[2].Res := @SDockAnchorNodeNil; LayoutResStrings[2].Name := 'SDockAnchorNodeNil';
  LayoutResStrings[3].Res := @SDockAnchorMustBeLeaf; LayoutResStrings[3].Name := 'SDockAnchorMustBeLeaf';
  LayoutResStrings[4].Res := @SDockEdgeAreaRequired; LayoutResStrings[4].Name := 'SDockEdgeAreaRequired';
  LayoutResStrings[5].Res := @SLayoutJsonNodeEmpty; LayoutResStrings[5].Name := 'SLayoutJsonNodeEmpty';
  LayoutResStrings[6].Res := @SLayoutSplitNodeNoChildren; LayoutResStrings[6].Name := 'SLayoutSplitNodeNoChildren';
  LayoutResStrings[7].Res := @SLayoutJsonEmpty; LayoutResStrings[7].Name := 'SLayoutJsonEmpty';
  LayoutResStrings[8].Res := @SLayoutJsonNoRoot; LayoutResStrings[8].Name := 'SLayoutJsonNoRoot';
  LayoutResStrings[9].Res := @SLayoutJsonParseFailed; LayoutResStrings[9].Name := 'SLayoutJsonParseFailed';
  LayoutResStrings[10].Res := @SLayoutJsonParseFailedGeneric; LayoutResStrings[10].Name := 'SLayoutJsonParseFailedGeneric';
  LayoutResStrings[11].Res := @SLayoutJsonRootNotObject; LayoutResStrings[11].Name := 'SLayoutJsonRootNotObject';
  SCRegisterResStrings('Vcl.Dock.Layout', LayoutResStrings);

finalization
  SCUnregisterResStrings(LayoutResStrings);

end.
