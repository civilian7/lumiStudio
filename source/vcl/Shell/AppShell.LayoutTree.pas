/// <summary>
///   <b>Layout tree</b> of one workspace host: splits (direction and ratios) and tab groups (tabs and active tab). A
///   pure model without UI.
/// </summary>
/// <remarks>
///   <para>Shape: <c>Split(dir, ratios[]) | Group(tabs[], active)</c>. A tab is a screen instance key (string). A split
///   can have two or more children, and nested splits of the same direction are flattened into one (the same shape as
///   VS Code editor groups).</para>
///   <para>Cleanup rules (after every operation): empty groups are removed (if the tree has only one group, it is kept
///   empty) → a split with one child is replaced by that child → a split of the same direction inside a split is
///   flattened into the parent → the ratio sum is normalized to 1.</para>
///   <para>JSON shape (the <c>tree</c> of the workspace layout document):
///   <c>{"split":"h","ratios":[0.5,0.5],"children":[{"group":["s:A#1"],"active":0},…]}</c>.
///   <c>h</c> is side by side and <c>v</c> is top and bottom. Group numbers are not saved and are assigned anew on
///   reading.</para>
///   <para>Warning: does not use VCL: tests link it as is, and the view (a page control per group, a splitter per
///   split) is built by reading this tree.</para>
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
  /// <summary>Split direction.</summary>
  TLayoutDirection = (
    /// <summary>Side by side (JSON <c>h</c>).</summary>
    sldHorizontal,
    /// <summary>Top and bottom (JSON <c>v</c>).</summary>
    sldVertical
  );

  /// <summary>Side where the new group stands when splitting a group.</summary>
  TLayoutSide = (
    slsLeft,
    slsRight,
    slsTop,
    slsBottom
  );

  /// <summary>Where a dragged tab is dropped: where the cursor is within the group body.</summary>
  TLayoutDropZone = (
    sdzNone,
    sdzCenter,
    sdzLeft,
    sdzRight,
    sdzTop,
    sdzBottom
  );

  /// <summary>Node kind.</summary>
  TLayoutNodeKind = (
    slnGroup,
    slnSplit
  );

  /// <summary>Node of the layout tree: a group (leaf) or a split.</summary>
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

    /// <summary>Number of children (split). 0 for a group.</summary>
    function  ChildCount: Integer;
    /// <summary>The child of that number.</summary>
    function  Child(AIndex: Integer): TLayoutNode;
    /// <summary>Share of the child of that number (the sum is 1).</summary>
    function  Ratio(AIndex: Integer): Double;
    /// <summary>Number of tabs (group).</summary>
    function  TabCount: Integer;
    /// <summary>The tab of that number.</summary>
    function  Tab(AIndex: Integer): string;
    /// <summary>Active tab. An empty string for an empty group.</summary>
    function  ActiveTab: string;

    /// <summary>Active tab number. -1 for an empty group.</summary>
    property ActiveIndex: Integer read FActiveIndex;
    /// <summary>Split direction (split only).</summary>
    property Direction: TLayoutDirection read FDirection;
    /// <summary>Group number (group only, from 1). 0 for a split.</summary>
    property GroupId: Integer read FGroupId;
    /// <summary>Group or split.</summary>
    property Kind: TLayoutNodeKind read FKind;
    /// <summary>Parent split. nil for the root.</summary>
    property Parent: TLayoutNode read FParent;
  end;

  /// <summary>Layout tree of one host.</summary>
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
    /// <summary>Makes a tree of one empty group.</summary>
    constructor Create;
    destructor Destroy; override;

    /// <summary>Returns to the default tree of one empty group.</summary>
    procedure Clear;
    /// <summary>Root node.</summary>
    function  Root: TLayoutNode;

    /// <summary>Group numbers, from left and top.</summary>
    function  GroupIds: TArray<Integer>;
    /// <summary>Number of groups.</summary>
    function  GroupCount: Integer;
    /// <summary>Group node of that number. nil if none.</summary>
    function  FindGroup(AGroupId: Integer): TLayoutNode;
    /// <summary>Number of the group holding the tab. 0 if none.</summary>
    function  GroupOf(const ATab: string): Integer;
    /// <summary>Tabs of that group. An empty array for a missing group.</summary>
    function  Tabs(AGroupId: Integer): TArray<string>;
    /// <summary>All tabs, in group order (from left and top) and tab order within.</summary>
    function  AllTabs: TArray<string>;
    /// <summary>Number of all tabs.</summary>
    function  TabCount: Integer;
    /// <summary>Active tab of that group. An empty string if none.</summary>
    function  ActiveTab(AGroupId: Integer): string;
    /// <summary>Makes the tab the active tab of its group and that group the active group. False for a missing
/// tab.</summary>
    function  SetActive(const ATab: string): Boolean;

    /// <summary>Puts a tab into a group.</summary>
    /// <param name="ATab">Tab key. Not inserted if already in the tree (use <c>Move</c>).</param>
    /// <param name="AGroupId">Group to put it in. If 0, the active group.</param>
    /// <param name="AIndex">Position to put it. If out of range, the end.</param>
    /// <returns>True if inserted.</returns>
    function  Insert(const ATab: string; AGroupId: Integer = 0; AIndex: Integer = -1): Boolean;
    /// <summary>Raises a new group beside a group and puts the tab there. If the tab is in another group, it is
/// moved.</summary>
    /// <param name="AGroupId">Group to split.</param>
    /// <param name="ASide">Side where the new group stands.</param>
    /// <param name="ATab">Tab to put in the new group.</param>
    /// <returns>New group number. 0 if it could not split: missing group, empty tab key, or trying to split a group by
    ///   its only tab. Splitting an empty group does not split but puts the tab into it and returns its number.</returns>
    function  Split(AGroupId: Integer; ASide: TLayoutSide; const ATab: string): Integer;
    /// <summary>Removes a tab. If the group becomes empty, removes it and cleans the tree.</summary>
    /// <returns>True if removed.</returns>
    function  Remove(const ATab: string): Boolean;
    /// <summary>Moves a tab to another group (or another position in the same group). If the original group becomes empty,
/// removes it.</summary>
    /// <param name="ATab">Tab to move.</param>
    /// <param name="AGroupId">Group to put it in.</param>
    /// <param name="AIndex">Position to put it (number after the move). If out of range, the end.</param>
    /// <returns>True if moved. False for a missing tab or group.</returns>
    function  Move(const ATab: string; AGroupId: Integer; AIndex: Integer = -1): Boolean;
    /// <summary>Attaches another host's tree to this tree (merging floating windows). On success <c>ASource</c> becomes
/// the default tree.</summary>
    /// <param name="ASource">Tree to attach.</param>
    /// <param name="AGroupId">Group at the place to attach.</param>
    /// <param name="AZone">If the center, all tabs go into that group; if an edge, the whole tree is attached on that
    /// side.</param>
    /// <returns>True if attached. False for an empty tree, the same tab on both sides, or a missing group.</returns>
    function  Merge(ASource: TLayoutTree; AGroupId: Integer; AZone: TLayoutDropZone): Boolean;
    /// <summary>Changes the children's shares of a split (when the splitter was dragged). They are fixed to sum to
/// 1.</summary>
    /// <param name="ASplit">Split node of this tree.</param>
    /// <param name="ARatios">Shares, as many as children. If there is 0 or less or NaN, divided evenly.</param>
    /// <returns>True if changed. False if not a split or the count differs.</returns>
    function  SetRatios(ASplit: TLayoutNode; const ARatios: TArray<Double>): Boolean;

    /// <summary>Writes as JSON.</summary>
    function  ToJson: string;
    /// <summary>
    ///   Reads JSON. If the syntax or shape is wrong, tabs are duplicated or it is too deep, leaves the default tree
    ///   and returns False.
    /// </summary>
    function  FromJson(const AJson: string): Boolean;

    /// <summary>Number of the last activated group (the first group if it is gone).</summary>
    property ActiveGroupId: Integer read GetActiveGroupId;
  end;

const
  /// <summary>Upper limit of the readable tree depth (so that a hand-edited setting does not overflow the
/// stack).</summary>
  LAYOUT_MAX_DEPTH = 32;

/// <summary>The drop place the cursor points to within the group body.</summary>
/// <param name="ABody">Group body rectangle.</param>
/// <param name="APoint">Cursor (same coordinate system).</param>
/// <returns>sdzNone if outside. That side if in the edge strip (a quarter from each side), otherwise the
/// center.</returns>
function  LayoutDropZoneAt(const ABody: TRect; const APoint: TPoint): TLayoutDropZone;
/// <summary>If the drop place is a split, gives that side.</summary>
/// <returns>True for an edge. False for center or none.</returns>
function  LayoutDropZoneSide(AZone: TLayoutDropZone; out ASide: TLayoutSide): Boolean;
/// <summary>The place the tab would occupy when dropped: preview rectangle.</summary>
/// <returns>The whole body for the center, that half for an edge, an empty rectangle for none.</returns>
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
