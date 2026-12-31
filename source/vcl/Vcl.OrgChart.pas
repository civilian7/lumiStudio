/// <summary>
///   Organization chart: draws a <c>hierarchy</c> with boxes and connecting lines.
/// </summary>
/// <remarks>
///   For spreading an organization, classification or composition tree <c>top to bottom</c>. For the same
///   hierarchical data, <see cref="TTreeView"/> folds and unfolds it as a list, while this one aims to <c>show the
///   relations at a glance</c>.
///   <para>Warning: layout is the classic <c>tidy tree</c>: leaves are placed from the left in turn, and a parent is
///   put in the <c>middle</c> of its children. So lines do not tangle when siblings increase.</para>
///   <para>Warning: it is a <c>tree</c>, not a flowchart (arbitrary connections). A node has only one parent:
///   arbitrary graphs are a wholly different problem of placing without overlapping lines and are not put on
///   this.</para>
/// </remarks>
unit Vcl.OrgChart;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS · MulDiv }
  Winapi.Messages,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.Canvas,        { TCanvasBase: canvas of IPrintable.PrintPage }
  Vcl.Direct2D,
  Vcl.Printers,         { IPrintable: printing contract }
  Vcl.Controls,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl: accessibility contract }
{$ENDREGION}

type
  TOrgChart = class;
  TOrgNodes = class;

  /// <summary>One box of the organization chart.</summary>
  TOrgNode = class(TCollectionItem)
  private
    FCaption: string;
    FChildren: TOrgNodes;
    FColor: TColor;
    FSubText: string;
    FTag: NativeInt;

    { Layout result: filled by Layout and read by Paint (pixels). }
    FBoxX: Integer;
    FBoxY: Integer;
    procedure SetColor(AValue: TColor);

    procedure SetCaption(const AValue: string);
    procedure SetChildren(AValue: TOrgNodes);
    procedure SetSubText(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>Adds a child box.</summary>
    /// <param name="ACaption">Name.</param>
    /// <param name="ASubText">Small text on the line below (job title etc.).</param>
    /// <returns>The added box.</returns>
    function  AddChild(const ACaption: string; const ASubText: string = ''): TOrgNode;
  published
    /// <summary>Name written large in the box.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Child boxes. Can be edited level by level in the form designer.</summary>
    property Children: TOrgNodes read FChildren write SetChildren;
    /// <summary>Box color. With <c>clNone</c> (default), the theme color is used.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Small text below the name (job title, headcount etc.).</summary>
    property SubText: string read FSubText write SetSubText;
    /// <summary>Arbitrary value used by the caller.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>Box collection.</summary>
  TOrgNodes = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TOrgNode;
    procedure SetItem(AIndex: Integer; AValue: TOrgNode);
  protected
    { Warning: connects the <c>Changed</c> that items call <c>to repainting</c>: without this override, nothing
      happens even when an item setter calls <c>Changed</c>
      (the default implementation of <c>TCollection.Update</c> is empty). }
    procedure Update(AItem: TCollectionItem); override;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds a box.</summary>
    function  Add(const ACaption: string; const ASubText: string = ''): TOrgNode; overload;

    /// <summary>Accesses a box by index.</summary>
    property Items[AIndex: Integer]: TOrgNode read GetItem write SetItem; default;
  end;

  /// <summary>Box-related event.</summary>
  TOrgNodeEvent = procedure(ASender: TObject; ANode: TOrgNode) of object;

  /// <summary>Organization chart control.</summary>
  /// <remarks>
  ///   Warning: <c>accessibility</c>: each box is one tree item (<c>urTree</c> + <c>urTreeItem</c>).
  ///   <c>Level</c> and <c>ParentId</c> must be given too for a screen reader to say <c>"who is under whom"</c>: given
  ///   as a flat list, <c>the information of hierarchy itself disappears</c> from the chart.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TOrgChart = class(TScrollControl, IPrintable, IAccessibleControl)
  private
    FBoxHeight: Integer;
    FBoxWidth: Integer;
    FHGap: Integer;
    FRoots: TOrgNodes;
    FSelected: TOrgNode;
    FVGap: Integer;
    FPrintScale: Single;      // Shrink scale measured by PreparePrint: PrintPage uses it as is

    FOnNodeClick: TOrgNodeEvent;
    procedure SetBoxHeight(AValue: Integer);
    procedure SetBoxWidth(AValue: Integer);
    procedure SetHGap(AValue: Integer);
    function  IsRootsStored: Boolean;
    procedure SetRoots(AValue: TOrgNodes);
    procedure SetVGap(AValue: Integer);
  protected
    /// <summary>
    ///   Recalculates box coordinates: places leaves from the left and parents in the middle of their children.
    /// </summary>
    /// <returns>Whole size taken by the layout (pixels).</returns>
    /// <remarks>Warning: <c>always</c> call it before drawing. It writes coordinates into the nodes, so Paint and hit
    ///   testing see the same values: computing separately in two places makes the click spot and picture drift.</remarks>
    function  Layout: TSize;
    /// <summary>Box at that place (nil if none).</summary>
    function  NodeAt(AX, AY: Integer): TOrgNode;
    /// <summary>The <c>AId</c>-th box counted in DFS order (nil if none): interpretation of the UIA element Id.</summary>
    /// <remarks>
    ///   Warning: why Ids follow <c>DFS order</c>: a tree has no single index, and it must be the same order as drawn on
    ///   screen for a screen reader to point at "the third box" the same way a person sees it. Adding a box shifts
    ///   numbers, but then the tree is read again as a whole.
    /// </remarks>
    function  NodeById(AId: Integer): TOrgNode;

    /// <summary>Finds the parent of the selected node (<c>nil</c> if root).</summary>
    /// <param name="ANode">Node to look for.</param>
    /// <returns>Parent node. <c>nil</c> if none.</returns>
    function  ParentOf(ANode: TOrgNode): TOrgNode;
    /// <summary>A box is about to be deleted: cuts the selection if it is that one. Called by the node collection.</summary>
    /// <param name="ANode">Box to be deleted.</param>
    procedure NodeRemoving(ANode: TOrgNode);
    /// <summary>The sibling list the node belongs to and its index within.</summary>
    /// <param name="ANode">Node to look for.</param>
    /// <param name="AIndex">Index within the sibling list.</param>
    /// <returns>Sibling collection. <c>nil</c> if not found.</returns>
    function  SiblingsOf(ANode: TOrgNode; out AIndex: Integer): TOrgNodes;
    /// <summary>Selects a node and brings it into view.</summary>
    /// <param name="ANode">Node to select. Nothing happens if <c>nil</c>.</param>
    procedure SelectNode(ANode: TOrgNode);
    /// <summary>Adjusts scrolling so the selected node is visible.</summary>
    procedure EnsureNodeVisible;
    /// <summary>Moves between nodes along the tree structure and selects with Enter/Space.</summary>
    /// <remarks>
    ///   <para>Warning: movement follows <c>tree meaning</c>: Up parent, Down first child, Left/Right sibling.
    ///   In an organization chart up and down are <c>hierarchy</c> and left and right are <c>peers</c>, so the meaning
    ///   is clearer than picking the box nearest in screen coordinates (dashboard tiles have no hierarchy and used the
    ///   geometric way: not the same problem).</para>
    /// </remarks>
    /// <param name="AKey">Pressed virtual key code. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Removes all boxes.</summary>
    procedure Clear;

    { IPrintable: draws the whole diagram shrunk to fit one sheet. }
    /// <summary>
    ///   Computes the layout for the given page and returns the total page count (<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">Page information.</param>
    /// <returns>1 if there is a diagram, 0 if not.</returns>
    /// <remarks>
    ///   Warning: the organization chart is <c>shrunk to fit one sheet</c>: split into tiles, lines break at page
    ///   borders and one cannot tell who is under whom. If there are many people and text becomes too small, collapse
    ///   branches to narrow the range and print. It does not enlarge (stretching a small diagram looks ugly).
    /// </remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page onto the canvas with the calculated layout (<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">Canvas to draw on.</param>
    /// <param name="APage">Page information to draw.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    { IAccessibleControl: organization tree (Selection FragmentRoot + box fragments). }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>Currently selected box (nil if none).</summary>
    property SelectedNode: TOrgNode read FSelected;
  published
    /// <summary>Box height (logical value at 96DPI). Default 44.</summary>
    property BoxHeight: Integer read FBoxHeight write SetBoxHeight default 44;
    /// <summary>Box width (logical value at 96DPI). Default 120.</summary>
    property BoxWidth: Integer read FBoxWidth write SetBoxWidth default 120;
    /// <summary>Horizontal gap between siblings (logical value at 96DPI). Default 16.</summary>
    property HGap: Integer read FHGap write SetHGap default 16;
    /// <summary>Vertical gap between levels (logical value at 96DPI). Default 32.</summary>
    property VGap: Integer read FVGap write SetVGap default 32;
    /// <summary>Top-level boxes. Several are placed side by side.</summary>
    property Roots: TOrgNodes read FRoots write SetRoots stored IsRootsStored;

    /// <summary>Fires when a box is clicked.</summary>
    property OnNodeClick: TOrgNodeEvent read FOnNodeClick write FOnNodeClick;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Themes,
  Vcl.Style;
{$ENDREGION}

{$REGION 'TOrgNode'}

constructor TOrgNode.Create(ACollection: TCollection);
begin
  FColor := clNone;

  { 주의: 하위 컬렉션은 <c>inherited</c> 보다 먼저 만든다 — <c>inherited</c> 안에서 이 항목이
    컬렉션에 끼워지므로, 그 순간 배치를 다시 재는 통지가 걸려 있으면 <c>Children</c> 이
    nil 인 채로 읽힌다. 지금은 그 통지가 없지만, 생기면 접근 위반이 난다(같은 모양의 Vcl.Kanban 참고). }
  FChildren := TOrgNodes.Create(Self);

  inherited;
end;

destructor TOrgNode.Destroy;
begin
  FreeAndNil(FChildren);

  inherited;
end;

function TOrgNode.AddChild(const ACaption, ASubText: string): TOrgNode;
begin
  Result := FChildren.Add(ACaption, ASubText);
end;

function TOrgNode.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TOrgNode.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TOrgNode.SetChildren(AValue: TOrgNodes);
begin
  FChildren.Assign(AValue);
end;

procedure TOrgNode.SetSubText(const AValue: string);
begin
  if FSubText <> AValue then
  begin
    FSubText := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TOrgNodes'}

procedure TOrgNodes.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 조직도는 선택한 상자를 포인터로 든다. 상자가 지워질 때 끊지 않으면 그 뒤의 화살표 키가 해제된
    상자를 읽는다. 자식 목록의 주인은 상자이므로, 주인을 거슬러 올라가 조직도를 찾는다.
    자손은 따로 볼 필요가 없다 — 상자가 지워지면 그 자식들도 하나씩 이 통지를 낸다. }
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LOwner := Owner;
    while (LOwner is TOrgNode) and (TOrgNode(LOwner).Collection <> nil) do
    begin
      LOwner := TOrgNode(LOwner).Collection.Owner;
    end;

    if LOwner is TOrgChart then
    begin
      TOrgChart(LOwner).NodeRemoving(TOrgNode(AItem));
    end;
  end;

  inherited;
end;

procedure TOrgNodes.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

procedure TOrgNode.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TOrgNodes.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TOrgNode);
end;

function TOrgNodes.Add(const ACaption, ASubText: string): TOrgNode;
begin
  Result := TOrgNode(inherited Add);
  Result.Caption := ACaption;
  Result.SubText := ASubText;
end;

function TOrgNodes.GetItem(AIndex: Integer): TOrgNode;
begin
  Result := TOrgNode(inherited Items[AIndex]);
end;

procedure TOrgNodes.SetItem(AIndex: Integer; AValue: TOrgNode);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TOrgChart'}

constructor TOrgChart.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FRoots := TOrgNodes.Create(Self);
  FBoxWidth := 120;
  FBoxHeight := 44;
  FHGap := 16;
  FVGap := 32;

  ScrollBarVisible := sbvBoth;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

destructor TOrgChart.Destroy;
begin
  FSelected := nil;   { 컬렉션 원소 약참조 — dangling 방지 }

  inherited;

  FreeAndNil(FRoots);
end;

procedure TOrgChart.Clear;
begin
  FSelected := nil;
  FRoots.Clear;
  Invalidate;
end;

function TOrgChart.Layout: TSize;
var
  LBoxW: Integer;
  LBoxH: Integer;
  LHGap: Integer;
  LVGap: Integer;
  LCursorX: Integer;   // 다음 잎을 놓을 X — 왼쪽부터 차례로 채운다
  LMaxRight: Integer;
  LMaxBottom: Integer;

  { 한 노드를 배치하고 그 노드가 차지한 가로 구간의 <b>가운데</b> X 를 돌려준다. }
  function Place(ANode: TOrgNode; ADepth: Integer): Integer;
  begin
    var LY := ADepth * (LBoxH + LVGap);

    if ANode.Children.Count = 0 then
    begin
      { 잎 — 커서 자리에 놓고 커서를 한 칸 민다. }
      ANode.FBoxX := LCursorX;
      ANode.FBoxY := LY;

      Result := LCursorX + LBoxW div 2;
      Inc(LCursorX, LBoxW + LHGap);
    end
    else
    begin
      var LFirst := 0;
      var LLast := 0;

      for var I := 0 to ANode.Children.Count - 1 do
      begin
        var LC := Place(ANode.Children[I], ADepth + 1);

        if I = 0 then
        begin
          LFirst := LC;
        end;

        LLast := LC;
      end;

      { 주의: 부모는 자식들의 <b>가운데</b>에 둔다 — 왼쪽 정렬로 두면 자식이 늘 때마다
        선이 사선으로 길어져 읽기 어려워진다. }
      Result := (LFirst + LLast) div 2;
      ANode.FBoxX := Result - LBoxW div 2;
      ANode.FBoxY := LY;
    end;

    if ANode.FBoxX + LBoxW > LMaxRight then
    begin
      LMaxRight := ANode.FBoxX + LBoxW;
    end;

    if LY + LBoxH > LMaxBottom then
    begin
      LMaxBottom := LY + LBoxH;
    end;
  end;

begin
  LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);
  LHGap := MulDiv(FHGap, CurrentPPI, 96);
  LVGap := MulDiv(FVGap, CurrentPPI, 96);

  LCursorX := LHGap;
  LMaxRight := 0;
  LMaxBottom := 0;

  for var I := 0 to FRoots.Count - 1 do
  begin
    Place(FRoots[I], 0);
  end;

  Result.cx := LMaxRight + LHGap;
  Result.cy := LMaxBottom + LVGap;
end;

function TOrgChart.NodeAt(AX, AY: Integer): TOrgNode;
var
  LBoxW: Integer;
  LBoxH: Integer;

  function Hit(ANodes: TOrgNodes): TOrgNode;
  begin
    Result := nil;

    for var I := 0 to ANodes.Count - 1 do
    begin
      var LNode := ANodes[I];
      var LR := Rect(LNode.FBoxX - ScrollLeft, LNode.FBoxY - ScrollTop,
        LNode.FBoxX - ScrollLeft + LBoxW, LNode.FBoxY - ScrollTop + LBoxH);

      if PtInRect(LR, Point(AX, AY)) then
      begin
        Exit(LNode);
      end;

      Result := Hit(LNode.Children);
      if Result <> nil then
      begin
        Exit;
      end;
    end;
  end;

begin
  LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);

  Result := Hit(FRoots);
end;

procedure TOrgChart.NodeRemoving(ANode: TOrgNode);
begin
  if FSelected = ANode then
  begin
    FSelected := nil;
    Invalidate;
  end;
end;

function TOrgChart.ParentOf(ANode: TOrgNode): TOrgNode;

  function Walk(ANodes: TOrgNodes; AParent: TOrgNode): TOrgNode;
  begin
    Result := nil;

    for var I := 0 to ANodes.Count - 1 do
    begin
      if ANodes[I] = ANode then
      begin
        Exit(AParent);
      end;

      Result := Walk(ANodes[I].Children, ANodes[I]);
      if Assigned(Result) then
      begin
        Exit;
      end;
    end;
  end;

begin
  Result := nil;

  if Assigned(ANode) then
  begin
    Result := Walk(FRoots, nil);
  end;
end;

function TOrgChart.SiblingsOf(ANode: TOrgNode; out AIndex: Integer): TOrgNodes;
begin
  Result := nil;
  AIndex := -1;

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  var LParent := ParentOf(ANode);
  if Assigned(LParent) then
  begin
    Result := LParent.Children;
  end
  else
  begin
    Result := FRoots;
  end;

  for var I := 0 to Result.Count - 1 do
  begin
    if Result[I] = ANode then
    begin
      AIndex := I;
      Exit;
    end;
  end;

  { 목록에 없으면 형제를 말할 수 없다. }
  Result := nil;
end;

procedure TOrgChart.EnsureNodeVisible;
begin
  { 주의: 핸들이 없으면 굴리지 않는다 — Client 크기를 읽으면 핸들이 강제로 생겨, 부모가 아직 없으면
    「has no parent window」 로 터진다. 코드로 만든 조직도에 부모를 붙이기 전에 데이터 소스를 이으면
    선택 동기화가 이 길을 탄다. }
  if not Assigned(FSelected) or not HandleAllocated then
  begin
    Exit;
  end;

  var LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  var LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);

  if FSelected.FBoxX < ScrollLeft then
  begin
    ScrollLeft := FSelected.FBoxX;
  end
  else
  if FSelected.FBoxX + LBoxW > ScrollLeft + ClientWidth then
  begin
    ScrollLeft := FSelected.FBoxX + LBoxW - ClientWidth;
  end;

  if FSelected.FBoxY < ScrollTop then
  begin
    ScrollTop := FSelected.FBoxY;
  end
  else
  if FSelected.FBoxY + LBoxH > ScrollTop + ClientHeight then
  begin
    ScrollTop := FSelected.FBoxY + LBoxH - ClientHeight;
  end;
end;

procedure TOrgChart.SelectNode(ANode: TOrgNode);
begin
  if not Assigned(ANode) or (ANode = FSelected) then
  begin
    Exit;
  end;

  FSelected := ANode;
  EnsureNodeVisible;
  Invalidate;
end;

procedure TOrgChart.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FRoots.Count = 0 then
  begin
    inherited KeyDown(AKey, AShift);
    Exit;
  end;

  { 아직 아무것도 고르지 않았으면 첫 루트부터 — 키보드로 처음 들어왔을 때 기준이 필요하다. }
  if not Assigned(FSelected) then
  begin
    if AKey in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_HOME] then
    begin
      SelectNode(FRoots[0]);
      AKey := 0;
      Exit;
    end;
  end;

  case AKey of
    VK_UP:
    begin
      SelectNode(ParentOf(FSelected));
      AKey := 0;
    end;

    VK_DOWN:
    begin
      if Assigned(FSelected) and (FSelected.Children.Count > 0) then
      begin
        SelectNode(FSelected.Children[0]);
      end;

      AKey := 0;
    end;

    VK_LEFT, VK_RIGHT:
    begin
      var LIndex := -1;
      var LSiblings := SiblingsOf(FSelected, LIndex);

      if Assigned(LSiblings) and (LIndex >= 0) then
      begin
        var LNew := LIndex;
        if AKey = VK_LEFT then
        begin
          Dec(LNew);
        end
        else
        begin
          Inc(LNew);
        end;

        { 형제 끝에서 순환하지 않는다 — 옆 가지로 건너뛰면 어디로 갔는지 알 수 없다. }
        if (LNew >= 0) and (LNew < LSiblings.Count) then
        begin
          SelectNode(LSiblings[LNew]);
        end;
      end;

      AKey := 0;
    end;

    VK_HOME:
    begin
      SelectNode(FRoots[0]);
      AKey := 0;
    end;

    VK_RETURN, VK_SPACE:
    begin
      if Assigned(FSelected) and Assigned(FOnNodeClick) then
      begin
        FOnNodeClick(Self, FSelected);
      end;

      AKey := 0;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TOrgChart.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TOrgChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  var LNode := NodeAt(AX, AY);
  if LNode = FSelected then
  begin
    Exit;
  end;

  FSelected := LNode;
  Invalidate;

  if Assigned(LNode) and Assigned(FOnNodeClick) then
  begin
    FOnNodeClick(Self, LNode);
  end;
end;

function TOrgChart.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  FPrintScale := 1.0;

  if FRoots.Count = 0 then
  begin
    Exit(0);
  end;

  var LSize := Layout;
  if (LSize.cx <= 0) or (LSize.cy <= 0) then
  begin
    Exit(0);
  end;

  { 넘칠 때만 줄인다 — 작은 도표를 종이만큼 늘리면 상자만 커지고 보기 흉하다. }
  var LSX := APage.ContentRect.Width / LSize.cx;
  var LSY := APage.ContentRect.Height / LSize.cy;

  FPrintScale := LSX;
  if LSY < FPrintScale then
  begin
    FPrintScale := LSY;
  end;

  if FPrintScale > 1.0 then
  begin
    FPrintScale := 1.0;
  end;

  Result := 1;
end;

procedure TOrgChart.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

  { 한 노드와 그 자식들을 그린다. 화면 Paint 와 같은 배치 결과(FBoxX/FBoxY)를 축소해 쓴다. }
  procedure DrawNode(ANode: TOrgNode);
  begin
    var LX := APage.ContentRect.Left + ANode.FBoxX * FPrintScale;
    var LY := APage.ContentRect.Top + ANode.FBoxY * FPrintScale;
    // 주의: FBoxX/FBoxY 는 Layout 이 배율로 올린 화면 px 다 — 상자 크기도 같은 단위로 맞춰야 선·상자가 어긋나지 않는다.
    var LW := MulDiv(FBoxWidth, CurrentPPI, 96) * FPrintScale;
    var LH := MulDiv(FBoxHeight, CurrentPPI, 96) * FPrintScale;
    var LRect := TRectF.Create(LX, LY, LX + LW, LY + LH);

    ACanvas.StrokeRect(LRect, TColorArgb.FromColor(clBlack), 0.5);
    ACanvas.DrawText(ANode.Caption, LX + 4 * FPrintScale, LY + 4 * FPrintScale,
      TColorArgb.FromColor(clBlack));

    if ANode.SubText <> '' then
    begin
      ACanvas.DrawText(ANode.SubText, LX + 4 * FPrintScale, LY + LH / 2,
        TColorArgb.FromColor(clGray));
    end;

    for var I := 0 to ANode.Children.Count - 1 do
    begin
      var LChild := ANode.Children[I];

      { 부모 아래 중앙 → 자식 위 중앙. 꺾인 선 대신 직선으로 잇는다(종이에서 충분히 읽힌다). }
      ACanvas.DrawLine(LX + LW / 2, LY + LH,
        APage.ContentRect.Left + LChild.FBoxX * FPrintScale + LW / 2,
        APage.ContentRect.Top + LChild.FBoxY * FPrintScale,
        TColorArgb.FromColor(clGray), 0.4);

      DrawNode(LChild);
    end;
  end;

const
  PRINT_FONT_PT = 9;
begin
  if FRoots.Count = 0 then
  begin
    Exit;
  end;

  Layout;                             { FBoxX/FBoxY 를 확정한다 }

  var LPt := PRINT_FONT_PT * FPrintScale;
  if LPt < 5 then
  begin
    LPt := 5;                         { 너무 작으면 읽을 수 없다 — 하한을 둔다 }
  end;

  ACanvas.SetFont(Font.Name, LPt);

  for var I := 0 to FRoots.Count - 1 do
  begin
    DrawNode(FRoots[I]);
  end;
end;

procedure TOrgChart.Resize;
begin
  inherited;

  var LSize := Layout;
  SetContentSize(LSize.cx, LSize.cy);
end;

procedure TOrgChart.SetBoxHeight(AValue: Integer);
begin
  if AValue < 16 then
  begin
    AValue := 16;
  end;

  if FBoxHeight <> AValue then
  begin
    FBoxHeight := AValue;
    Invalidate;
  end;
end;

procedure TOrgChart.SetBoxWidth(AValue: Integer);
begin
  if AValue < 24 then
  begin
    AValue := 24;
  end;

  if FBoxWidth <> AValue then
  begin
    FBoxWidth := AValue;
    Invalidate;
  end;
end;

procedure TOrgChart.SetHGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHGap <> AValue then
  begin
    FHGap := AValue;
    Invalidate;
  end;
end;

function TOrgChart.IsRootsStored: Boolean;
begin
  Result := FRoots.Count > 0;
end;

procedure TOrgChart.SetRoots(AValue: TOrgNodes);
begin
  FRoots.Assign(AValue);
  Invalidate;
end;

procedure TOrgChart.SetVGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FVGap <> AValue then
  begin
    FVGap := AValue;
    Invalidate;
  end;
end;

procedure TOrgChart.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBoxW: Integer;
  LBoxH: Integer;
  LLineColor: TColor;

  procedure PaintNodes(ANodes: TOrgNodes);
  begin
    for var I := 0 to ANodes.Count - 1 do
    begin
      var LNode := ANodes[I];
      var LX := LNode.FBoxX - ScrollLeft;
      var LY := LNode.FBoxY - ScrollTop;
      var LRect := Rect(LX, LY, LX + LBoxW, LY + LBoxH);

      { 자식으로 가는 선 — 상자를 그리기 <b>전에</b> 그어야 선이 상자 위로 지나가지 않는다. }
      for var K := 0 to LNode.Children.Count - 1 do
      begin
        var LC := LNode.Children[K];
        var LCX := LC.FBoxX - ScrollLeft + LBoxW div 2;
        var LCY := LC.FBoxY - ScrollTop;
        var LMidY := (LY + LBoxH + LCY) div 2;

        D2D.DrawVLine(LX + LBoxW div 2, LY + LBoxH, LMidY, LLineColor, 0.8);
        D2D.DrawHLine(LX + LBoxW div 2, LCX, LMidY, LLineColor, 0.8);
        D2D.DrawVLine(LCX, LMidY, LCY, LLineColor, 0.8);
      end;

      { 화면 밖이면 상자는 건너뛴다(선은 이미 그렸다 — 잘려도 무방). }
      if (LRect.Right >= 0) and (LRect.Left <= Width) and
        (LRect.Bottom >= 0) and (LRect.Top <= Height) then
      begin
        var LFill := LNode.Color;
        if LFill = clNone then
        begin
          LFill := Theme('bg.card');
        end;

        D2D.FillRoundRect(LRect, MulDiv(4, CurrentPPI, 96), LFill);

        var LBorder := Theme('border');
        var LBorderAlpha: Single := 1.0;
        if LNode = FSelected then
        begin
          LBorder := Theme('accent');

          { 주의: 포커스가 없으면 선택 테두리를 죽인다(Windows 표준) — 그대로 진하면 키보드가
            지금 어디로 가는지 알 수 없다. 지우지는 않는다(선택 자리는 읽혀야 한다). }
          if not Focused then
          begin
            LBorderAlpha := 0.45;
          end;
        end;

        D2D.DrawRoundRectOutline(LRect, MulDiv(4, CurrentPPI, 96), LBorder, LBorderAlpha, 1);

        { 키보드 커서 — 화살표가 옮기는 상자를 점선으로 두른다. Focused 일 때만. }
        if Focused and (LNode = FSelected) then
        begin
          var LInset := MulDiv(2, CurrentPPI, 96);
          D2D.DrawFocusRect(Rect(LRect.Left + LInset, LRect.Top + LInset, LRect.Right - LInset, LRect.Bottom - LInset),
            Theme('text'), 0.55);
        end;

        var LPad := MulDiv(4, CurrentPPI, 96);

        if LNode.SubText = '' then
        begin
          D2D.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Bottom),
            LNode.Caption, taCenter, Theme('text'), 1.0, 0, True);
        end
        else
        begin
          var LHalf := LRect.Height div 2;
          D2D.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Top + LHalf),
            LNode.Caption, taCenter, Theme('text'), 1.0, 0, True);
          D2D.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top + LHalf, LRect.Right - LPad, LRect.Bottom),
            LNode.SubText, taCenter, Theme('text.secondary'), 1.0, 0, True);
        end;
      end;

      PaintNodes(LNode.Children);
    end;
  end;

begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    { 시트(background-color)가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로 }
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  end;

  D2D.FillRect(ClientRect, LBg);

  { 주의: 그리기 직전에 배치를 다시 계산한다 — 노드가 바뀌었는데 옛 좌표로 그리면
    선과 상자가 따로 논다. 계산 결과를 노드에 적어 두므로 히트테스트도 같은 값을 본다. }
  var LSize := Layout;
  SetContentSize(LSize.cx, LSize.cy);

  LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);
  LLineColor := Theme('border.strong');

  PaintNodes(FRoots);

  PaintScrollBars(D2D);
end;

{$ENDREGION}

{$REGION 'TOrgChart — IAccessibleControl'}

function TOrgChart.NodeById(AId: Integer): TOrgNode;
var
  LSeen: Integer;

  function Walk(ANodes: TOrgNodes): TOrgNode;
  begin
    Result := nil;

    for var I := 0 to ANodes.Count - 1 do
    begin
      if LSeen = AId then
      begin
        Exit(ANodes[I]);
      end;

      Inc(LSeen);
      Result := Walk(ANodes[I].Children);
      if Result <> nil then
      begin
        Exit;
      end;
    end;
  end;

begin
  Result := nil;
  if AId < 0 then
  begin
    Exit;
  end;

  LSeen := 0;
  Result := Walk(FRoots);
end;

function TOrgChart.UIARole: TUIARole;
begin
  Result := urTree;
end;

function TOrgChart.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TOrgChart.UIAValue: string;
begin
  Result := '';
end;

function TOrgChart.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TOrgChart.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TOrgChart.UIAInvoke;
begin
  // 트리 루트는 Invoke 대상이 아니다.
end;

function TOrgChart.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TOrgChart.UIAToggle;
begin
  // no-op.
end;

function TOrgChart.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TOrgChart.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TOrgChart.UIAElements: TUIAElements;
var
  LBoxW: Integer;
  LBoxH: Integer;
  LNextId: Integer;
  LResult: TUIAElements;

  procedure Walk(ANodes: TOrgNodes; AParentId, ALevel: Integer);
  begin
    for var I := 0 to ANodes.Count - 1 do
    begin
      var LNode := ANodes[I];
      var LId := LNextId;
      Inc(LNextId);

      var LRect := Rect(LNode.FBoxX - ScrollLeft, LNode.FBoxY - ScrollTop,
        LNode.FBoxX - ScrollLeft + LBoxW, LNode.FBoxY - ScrollTop + LBoxH);
      var LTopLeft := ClientToScreen(LRect.TopLeft);
      var LBotRight := ClientToScreen(LRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := LId;
      LElement.Role := urTreeItem;
      LElement.Name := LNode.Caption;
      LElement.Value := LNode.SubText;   { 직책 등 — 상자 아래 작은 글과 같은 것 }
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := LNode = FSelected;
      LElement.Enabled := True;

      { 주의: 계층을 함께 낸다 — 이것이 없으면 조직도가 <b>평평한 목록</b>으로 읽혀
        「누구 밑의 누구」라는 정보가 통째로 사라진다. }
      LElement.Level := ALevel;
      LElement.ParentId := AParentId;

      LResult := LResult + [LElement];
      Walk(LNode.Children, LId, ALevel + 1);
    end;
  end;

begin
  Result := nil;
  if FRoots.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 배치 좌표(FBoxX/FBoxY)는 Layout 이 채운다 — 그리기 전에 물어 오면 0 이 나와
    모든 상자가 왼쪽 위에 겹친 것으로 보고된다. }
  Layout;

  LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);
  LNextId := 0;
  LResult := nil;

  { 주의: 트리는 <b>전부</b> 낸다 — 화면 밖을 빼면 부모가 빠져 자식의 ParentId 가 허공을
    가리키고, 그 순간 계층이 무너진다. 조직도는 상자 수가 애초에 많지 않다. }
  Walk(FRoots, -1, 0);
  Result := LResult;
end;

procedure TOrgChart.UIAElementInvoke(const AId: Integer);
begin
  var LNode := NodeById(AId);
  if LNode = nil then
  begin
    Exit;
  end;

  FSelected := LNode;
  Invalidate;

  if Assigned(FOnNodeClick) then
  begin
    FOnNodeClick(Self, LNode);
  end;
end;

procedure TOrgChart.UIAElementSelect(const AId: Integer);
begin
  var LNode := NodeById(AId);
  if LNode = nil then
  begin
    Exit;
  end;

  FSelected := LNode;
  Invalidate;
end;

procedure TOrgChart.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 조직도는 접었다 펴는 기능이 없다(전부 펼친 채로 그린다).
end;

function TOrgChart.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TOrgChart.UIASelectSelf;
begin
  // no-op.
end;

procedure TOrgChart.UIAElementToggle(const AId: Integer);
begin
  // 상자는 체크 상태가 없다.
end;

function TOrgChart.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TOrgChart.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TOrgChart.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TOrgChart.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
