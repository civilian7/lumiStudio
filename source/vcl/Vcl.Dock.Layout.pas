unit Vcl.Dock.Layout;

{
  SC docking component — pure layout core.

  Handles the dock zone tree (nested splits), its rectangle distribution, hit testing, structural changes and
  serialization. No dependency on controls or VCL (uses only System.*) — keeping this layer pure is the heart of the
  design. It lets error-prone computations such as drag-and-drop coordinate judgment be verified with unit tests
  without UI (a mitigation for risk 2 of document 25).

  [Model]
  Each node of the tree is a leaf or a split.
    - Leaf: list of panel IDs + active index. If the list has 2 or more, the zone is tab-docked.
    - Split: direction (horizontal/vertical) + child list. Each child has a size (px/%/fr) along the split axis.
  The root may be a leaf or a split. The root of an empty layout is a leaf without panels.

  [Size distribution]
  Along the split axis, divided in order: fixed (px) → ratio (%) → weighted remainder (fr) (CSS grid convention,
  inheriting the distribution rules of the dashboard TDockLayout with the axis generalized). The rounding residue is
  absorbed by the last visible child so that no 1px gap appears.

  [Collapse]
  A collapsed node is treated as size 0 in distribution and keeps the original size to restore on expansion.
  Showing the collapsed state as a strip (auto-hide tab band) belongs to the upper layer (Vcl.Dock.AutoHide).

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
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

  /// <summary>Notification just before a node is destroyed — so that outsiders (manager) clean up mappings made with node pointers.</summary>
  TDockNodeNotify = reference to procedure(ANode: TDockNode);

  /// <summary>Node of the dock tree. A leaf holds panel IDs and the active index, a split node direction and child nodes.</summary>
  TDockNode = class
  private
    FActiveIndex: Integer;
    FChildren: TObjectList<TDockNode>;
    FCollapsed: Boolean;
    FOnDestroying: TDockNodeNotify;
    FOrientation: TDockOrientation;
    FPanels: TList<string>;
    FParent: TDockNode;   // Weak reference — owned by the parent's FChildren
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

    /// <summary>A leaf if it has no children (zone holding panels).</summary>
    function  IsLeaf: Boolean;
    /// <summary>Whether this leaf is a tab zone (2 or more panels).</summary>
    function  IsTabbed: Boolean;

    /// <summary>Adds a panel to this leaf and makes it active. If already there, only changes the active one.</summary>
    procedure AddPanel(const APanelId: string);
    /// <summary>Removes a panel from this leaf. Does nothing if absent.</summary>
    function  RemovePanel(const APanelId: string): Boolean;
    /// <summary>Index of the panel (-1 if absent).</summary>
    function  IndexOfPanel(const APanelId: string): Integer;
    /// <summary>
    ///   Changes the order of panels within the same leaf (tab group). The active panel stays.
    /// </summary>
    /// <param name="APanelId">ID of the panel to move.</param>
    /// <param name="ANewIndex">New position (clamped to the ends if out of range).</param>
    /// <returns>True if the order actually changed.</returns>
    function  MovePanel(const APanelId: string; ANewIndex: Integer): Boolean;
    /// <summary>Current active panel ID (empty string if none).</summary>
    function  ActivePanel: string;

    /// <summary>Appends a child and takes ownership.</summary>
    procedure AddChild(ANode: TDockNode; const ASize: TDockSize);
    /// <summary>Inserts a child at the given position and takes ownership.</summary>
    procedure InsertChild(AIndex: Integer; ANode: TDockNode; const ASize: TDockSize);
    /// <summary>Removes a child from the list and passes ownership to the caller (does not free).</summary>
    function  ExtractChild(ANode: TDockNode): TDockNode;

    /// <summary>Finds the leaf holding the panel among this node and descendants (nil if none).</summary>
    function  FindLeafOf(const APanelId: string): TDockNode;
    /// <summary>Collects this node's and descendants' leaves (including collapsed nodes).</summary>
    procedure CollectLeaves(AList: TList<TDockNode>);

    /// <summary>0-based index of the active panel in the panel list (initial value -1).</summary>
    /// <remarks>Warning: the range is not checked on assignment. If out of range, ActivePanel returns an empty string.</remarks>
    property ActiveIndex: Integer read FActiveIndex write FActiveIndex;
    /// <summary>Number of child nodes this node directly owns (including collapsed children).</summary>
    property ChildCount: Integer read GetChildCount;
    /// <summary>Node at the given 0-based position of the child list this node owns.</summary>
    property Children[AIndex: Integer]: TDockNode read GetChild;
    /// <summary>Collapsed state. Collapsing keeps the current size and treats it as 0 in distribution.</summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed;
    /// <summary>Child placement direction of a split node. Horizontal places left to right, vertical top to bottom.</summary>
    property Orientation: TDockOrientation read FOrientation write FOrientation;
    /// <summary>Number of panel IDs stored directly in this node.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>Panel ID at the given 0-based position of this node's panel list.</summary>
    property Panels[AIndex: Integer]: string read GetPanel;
    /// <summary>Called just before this node is destroyed — so that outsiders clean up mappings made with node pointers
    ///   (e.g. node→site) before they dangle. Happens when node tree restructuring (RemovePanel/PruneNode) frees a
    ///   node.</summary>
    property OnDestroying: TDockNodeNotify read FOnDestroying write FOnDestroying;
    /// <summary>Parent node owning this node (nil if none).</summary>
    property Parent: TDockNode read FParent;
    /// <summary>Screen rectangle filled by Compute.</summary>
    property Rect: TRect read FRect;
    /// <summary>Size specification along the parent's split axis.</summary>
    property Size: TDockSize read FSize write FSize;
  end;

  /// <summary>
  ///   Dock layout. Owns the root node and provides rectangle distribution, hit testing, structural changes and JSON
  ///   serialization. It knows nothing of controls, so unit tests can use it as is.
  /// </summary>
  TDockLayout = class
  private
    FMinLeafSize: Integer;
    FRoot: TDockNode;
    procedure ComputeNode(ANode: TDockNode; const ARect: TRect);
    /// <summary>Distributes the axis length to a split node's children (px→%→fr, residue to the last visible child).</summary>
    procedure DistributeChildren(ANode: TDockNode; const ARect: TRect);
    function  LeafAtNode(ANode: TDockNode; const APoint: TPoint): TDockNode;
    /// <summary>Writes a node into the target JSON object (following the System.Json model where arrays own child objects,
    ///   it fills the given object instead of creating and returning a new one).</summary>
    procedure WriteNode(ANode: TDockNode; ATarget: TJsonObject; APPI: Integer);
    function  ReadNode(ASource: TJsonObject; APPI: Integer): TDockNode;
    procedure ScaleNode(ANode: TDockNode; AMul, ADiv: Integer);
    /// <summary>Tidies the tree by promoting a split with only one child left into that child.</summary>
    procedure PruneNode(ANode: TDockNode);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Empties the layout and returns it to an empty leaf root without panels.</summary>
    procedure Clear;

    /// <summary>Distributes the client rectangle over the whole tree and fills each node's Rect.</summary>
    procedure Compute(const AClient: TRect);

    /// <summary>Finds the leaf containing the coordinates (nil if none). Valid after Compute.</summary>
    function  LeafAt(const APoint: TPoint): TDockNode;
    /// <summary>Drop target judgment — returns the leaf under the coordinates and the direction to attach.
    ///   Within <see cref="EdgeFraction"/> of the leaf edge it is that direction, otherwise daCenter (join as tab).</summary>
    /// <returns>True if a leaf was found.</returns>
    function  DropTargetAt(const APoint: TPoint; out ALeaf: TDockNode;
      out AArea: TDockArea): Boolean;

    /// <summary>Finds the leaf holding the panel (nil if none).</summary>
    function  FindLeafOf(const APanelId: string): TDockNode;
    /// <summary>Collects all panel IDs in the layout in tree order.</summary>
    function  AllPanels: TArray<string>;

    /// <summary>Puts the first panel into the empty root leaf (for initializing an empty layout).</summary>
    procedure AddFirstPanel(const APanelId: string);
    /// <summary>Docks a panel on the reference leaf.
    ///   With AArea=daCenter it joins that leaf as a tab; other directions split the leaf and make a new one.</summary>
    /// <param name="ATarget">Reference leaf. Must belong to this layout.</param>
    /// <param name="AArea">Direction to attach. daNone counts as daCenter.</param>
    /// <param name="APanelId">ID of the panel to dock.</param>
    /// <exception cref="EDockError">When ATarget is nil or not a leaf.</exception>
    procedure DockPanel(ATarget: TDockNode; AArea: TDockArea; const APanelId: string);
    /// <summary>Attaches a panel to one edge of the whole dock site.</summary>
    /// <param name="AArea">Edge to attach to. daCenter/daNone cannot be used (no direction to split).</param>
    /// <param name="APanelId">ID of the panel to dock.</param>
    /// <exception cref="EDockError">When AArea is not an edge.</exception>
    /// <remarks>
    ///   Warning: <c>DockPanel</c> splits relative to a leaf, so in a dock with several panels stacked only the small
    ///   zone under the cursor is split. The four outer diamond cells mean "that side of the site", so the root must be
    ///   the reference, but the root may be a split, and passing it to <c>DockPanel</c> as is dies right after startup
    ///   with "the docking reference must be a leaf".
    ///   Warning: if the root's split direction is already the same, it inserts at an end without wrapping one more
    ///   layer — wrapping would deepen nesting each time you attach twice on the left and tangle resizing.
    /// </remarks>
    procedure DockPanelAtEdge(AArea: TDockArea; const APanelId: string);
    /// <summary>Removes a panel from the layout and tidies empty zones and single-child splits.</summary>
    /// <returns>True if removed.</returns>
    function  RemovePanel(const APanelId: string): Boolean;

    /// <summary>Serializes the layout into a JSON object (the caller frees it).</summary>
    /// <param name="APPI">Scale the tree's px sizes are at. px are converted to 96 dpi logical values when written. 96 if 0 or less.</param>
    function  ToJson(APPI: Integer = 96): TJsonObject;
    /// <summary>Restores the layout from a JSON object (existing content is discarded).</summary>
    /// <param name="APPI">Scale to restore at. The written 96 dpi logical px are raised to this scale. 96 if 0 or less.</param>
    /// <exception cref="EDockError">When the structure is invalid.</exception>
    procedure FromJson(AJson: TJsonObject; APPI: Integer = 96);
    /// <summary>Serializes into a JSON string.</summary>
    /// <param name="APPI">Scale the tree's px sizes are at. Stored values are 96 dpi logical values.</param>
    function  SaveToString(APPI: Integer = 96): string;
    /// <summary>Restores from a JSON string.</summary>
    /// <param name="APPI">Scale to restore at. The stored logical px are raised to this scale.</param>
    /// <exception cref="EDockError">Parse failure or structure error.</exception>
    procedure LoadFromString(const AText: string; APPI: Integer = 96);

    /// <summary>Multiplies the px sizes of all nodes (including the restore size of collapsed nodes) by AMul/ADiv.
    ///   % and fr sizes are untouched.</summary>
    /// <param name="AMul">New scale (numerator).</param>
    /// <param name="ADiv">Previous scale (denominator).</param>
    procedure ScaleSizes(AMul, ADiv: Integer);

    /// <summary>Root node (always exists).</summary>
    property Root: TDockNode read FRoot;
    /// <summary>Minimum pixels so that zones do not get smaller than this (default 40).</summary>
    property MinLeafSize: Integer read FMinLeafSize write FMinLeafSize;
  end;

const
  /// <summary>Within this ratio from a leaf edge it counts as a split drop (0~0.5).</summary>
  DOCK_EDGE_FRACTION = 0.25;
  /// <summary>Default minimum zone size (px).</summary>
  DOCK_MIN_LEAF_SIZE = 40;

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
  FMinLeafSize := DOCK_MIN_LEAF_SIZE;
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
  if LMin > DOCK_EDGE_FRACTION then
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
    ATarget.S['orientation'] := DockOrientationToStr(ANode.Orientation);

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
        Result.Orientation := DockStrToOrientation(ASource.S['orientation']);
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
  RegisterLangStrings('Vcl.Dock.Layout', LayoutResStrings);

finalization
  UnregisterLangStrings(LayoutResStrings);

end.
