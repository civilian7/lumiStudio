/// <summary>
///   Modal dialog that edits a filter condition tree.
/// </summary>
/// <remarks>
///   Warning: it is a unit separate from the model (<see cref="Vcl.GridFilterBuilder"/>) — <c>Vcl.Grid.pas</c> refers
///   to <c>Vcl.GridFilterBuilder</c> in interface because of the <c>FilterTree</c> property, and this dialog needs
///   <c>TTreeList</c> (unit <c>Vcl.TreeList</c>, which refers to <c>Vcl.Grid</c> internally) to show the tree. Merging
///   the two dialog units into one causes the circular reference
///   <c>Vcl.Grid → Vcl.GridFilterBuilder → Vcl.TreeList → Vcl.Grid</c> (F2047).
/// </remarks>
unit Vcl.GridFilterBuilderDlg;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Buttons,
  Vcl.ComboBox,
  Vcl.DialogFooter,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.GridFilterBuilder,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.TreeList;
{$ENDREGION}

type
  /// <summary>Filter tree edit dialog. Use only through <see cref="EditFilterTree"/>.</summary>
  TFilterBuilderForm = class(TReadyDialog)
    tree: TTreeList;
    pnlEdit: TPanel;
    lblColumnCaption: TLabel;
    lblOpCaption: TLabel;
    cmbColumn: TComboBox;
    cmbOp: TComboBox;
    edtValue1: TEdit;
    edtValue2: TEdit;
    lblTilde: TLabel;
    pnlButtons: TPanel;
    btnAddCond: TButton;
    btnAddGroup: TButton;
    btnDelete: TButton;
    btnToggleGroup: TButton;
  private
    { Warning: the model node the edit panel is loaded with now. If tree.Row were looked up again each time,
      the moment expand/collapse changes the visible rows the same Row points to another node and the edit is written
      to the wrong condition. Must be invalidated on every path that removes nodes (DeleteClick, RebuildTree). }
    FColumnNames: TStringList;
    { The first selectable column: the column a new condition points to at first. -1 if none. }
    FFirstSelectableCol: Integer;
    FEditNode: TFilterNode;
    FGetColumnKind: TFilterColumnKindProc;
    FRoot: TFilterNode;
    FUpdating: Boolean;

    procedure AddConditionClick(ASender: TObject);
    procedure AddGroupClick(ASender: TObject);
    /// <summary>Display name for the column index. Empty string if not in the list.</summary>
    function  ColumnName(AColIndex: Integer): string;
    procedure DeleteClick(ASender: TObject);
    /// <summary>One-line summary shown in the tree. The summary wording is kept as a single copy in Vcl.GridFilterBuilder.</summary>
    function  DescribeNode(ANode: TFilterNode): string;
    procedure EditChanged(ASender: TObject);
    /// <summary>Searches recursively from the root for the parent group of <paramref name="ATarget"/>.</summary>
    function  FindParent(AGroup, ATarget: TFilterNode): TFilterNode;
    /// <summary>Redraws the tree from the model (FRoot). If <paramref name="ASelectNode"/> is a newly
    ///   created or remaining node, that node is left selected.</summary>
    procedure RebuildTree(ASelectNode: TFilterNode);
    function  SelectedNode: TFilterNode;
    /// <summary>Target group for the add condition/group buttons. If a group is selected, that group;
    ///   if a condition is selected, its parent group; with no selection, the root.</summary>
    function  TargetGroupForAdd: TFilterNode;
    procedure ToggleGroupClick(ASender: TObject);
    /// <summary>Refills the edit panel only when the tree selection changed by keyboard.</summary>
    procedure TreeKeyUp(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure TreeSelected(ASender: TObject; ANode: TTreeListNode);
    procedure UpdateEditPanel;
    procedure UpdateOpList;
    /// <summary>Sets the visibility and values of edtValue1/edtValue2/lblTilde according to the operator.</summary>
    procedure UpdateValueEditors(ANode: TFilterNode);
  protected
    { the controls are there from here on: the form file is read in the constructor }
    procedure CreateControls; override;
  public
    destructor Destroy; override;

    /// <summary>Moves the edit result to the target tree. Called only when OK was pressed.</summary>
    /// <param name="ATree">Target tree to write to (root group).</param>
    procedure ApplyTo(ATree: TFilterNode);
    /// <summary>Gives the tree to edit and the column information (makes a copy).</summary>
    /// <param name="ATree">Tree to edit (root group). This instance is not touched; it is Cloned internally.</param>
    /// <param name="AColumnNames">
    ///   Column names. The index is the ColIndex, so columns that cannot be selected must keep their place too.
    /// </param>
    /// <param name="AGetColumnKind">The kind of the column: selects the operator list.</param>
    /// <param name="AIsSelectable">
    ///   Whether the column goes in the drop-down. If nil, all go in. Even if filtered out here the name remains,
    ///   so a condition that already looked at that column shows under its own name.
    /// </param>
    procedure Setup(ATree: TFilterNode; AColumnNames: TStrings;
      const AGetColumnKind: TFilterColumnKindProc;
      const AIsSelectable: TFilterColumnFlagProc = nil);
  end;

/// <summary>
///   Opens the filter tree edit dialog. Pressing OK applies the changes to <paramref name="ATree"/>.
/// </summary>
/// <remarks>
///   Warning: the dialog edits a copy and moves it to the original only on OK — cancel must really be cancel.
/// </remarks>
/// <param name="ATree">Tree to edit (root group).</param>
/// <param name="AColumnNames">Column names. The index is the ColIndex, so columns that cannot be selected keep their place too.</param>
/// <param name="AGetColumnKind">The kind of the column: selects the operator list.</param>
/// <param name="AIsSelectable">Whether the column goes in the drop-down. If nil, all go in.</param>
/// <returns>True if OK was pressed.</returns>
function EditFilterTree(ATree: TFilterNode; AColumnNames: TStrings;
  const AGetColumnKind: TFilterColumnKindProc;
  const AIsSelectable: TFilterColumnFlagProc = nil): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.Grid,      // goSorting — TTreeList 이 재공개한 Options 의 원 타입
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

{$R *.form}

function EditFilterTree(ATree: TFilterNode; AColumnNames: TStrings;
  const AGetColumnKind: TFilterColumnKindProc;
  const AIsSelectable: TFilterColumnFlagProc): Boolean;
begin
  Result := False;

  if not Assigned(ATree) then
  begin
    Exit;
  end;

  var LForm := TFilterBuilderForm.Create(nil);
  try
    LForm.Setup(ATree, AColumnNames, AGetColumnKind, AIsSelectable);
    Result := LForm.ShowModal = mrOk;

    if Result then
    begin
      LForm.ApplyTo(ATree);
    end;
  finally
    LForm.Free;
  end;
end;

{$REGION 'TFilterBuilderForm'}

procedure TFilterBuilderForm.CreateControls;
begin
  inherited;

  { 컨텐츠 여백은 .dfm 의 각 패널이 직접 관리 — 기본 ContentPadding 과 이중으로 겹치지
    않도록 0으로 비운다(Vcl.PivotValueDlg 와 같은 관례). }
  ContentPadding := 0;
  tree.Parent := ContentPanel;
  pnlButtons.Parent := ContentPanel;
  pnlEdit.Parent := ContentPanel;

  FColumnNames := TStringList.Create;

  { 주의: 너비는 96DPI 논리값으로 준다 — 그리드가 그릴 때 배율을 곱한다. 여기서 미리 곱하면 150% 에서 두 번
    커져 창보다 넓어지고 가로 스크롤이 생긴다. }
  tree.Columns.AddColumn(SLangDef('grid.filterbuilder.condition', '조건'), 480);
  tree.TreeColumn := 0;
  { 주의: 헤더 클릭 정렬을 막는다 — 트리는 모델 순서를 그대로 비추는 표시 전용이다. 정렬하면
    화면 순서와 모델 순서가 어긋나 다음 RebuildTree 에서 소리 없이 되돌아온다. }
  tree.Options := tree.Options - [goSorting];
  tree.OnNodeSelected := TreeSelected;
  { 주의: TTreeList.OnNodeSelected 는 MouseDown 에서만 난다(Vcl.TreeList.pas) — 방향키로
    선택을 옮겨도 이 이벤트가 안 나서 편집 패널이 옛 노드를 가리킨 채 남는다. KeyUp 에서
    선택이 실제로 바뀌었는지 직접 확인해 보정한다. }
  tree.OnKeyUp := TreeKeyUp;
  { 주의: 접기/펴기도 마찬가지다 — MouseDown 은 확장 화살표를 눌렀을 때 ToggleNode 후 곧바로
    Exit 해서 OnNodeSelected 를 내지 않고, 마우스 조작이라 KeyUp 도 오지 않는다. 가시 행이
    바뀌면 같은 Row 가 다른 노드를 가리키므로 패널을 다시 채워 선택과 어긋나지 않게 한다. }
  tree.OnExpanded := TreeSelected;
  tree.OnCollapsed := TreeSelected;

  { .dfm 이 아니라 여기서 이벤트를 잇는다 — 이 저장소의 다른 SC*Dialog(Vcl.PivotValueDlg 등)도
    전부 코드로 잇는 관례를 따른다. }
  btnAddCond.OnClick := AddConditionClick;
  btnAddGroup.OnClick := AddGroupClick;
  btnDelete.OnClick := DeleteClick;
  btnToggleGroup.OnClick := ToggleGroupClick;
  cmbColumn.OnChange := EditChanged;
  cmbOp.OnChange := EditChanged;
  edtValue1.OnChange := EditChanged;
  edtValue2.OnChange := EditChanged;

  { 주의: TDialogFooter 는 Create(AOwner, AButtons) 로 재도입한 생성자를 쓴다 — .dfm 은
    표준 TComponent.Create(Owner) 만 호출하므로 여기서 코드로 만든다. footer 는 published
    필드로 두지 않는다 — Vcl.PivotValueDlg.pas(FFooter 지역 변수)와 같은 관례로 지역
    변수로만 쓴다(재사용할 일이 없다). }
  var LFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  LFooter.Parent := ContentPanel;
  LFooter.OnClick := MapEvent(LFooter,
    procedure(AButton: TDialogButton)
    begin
      case AButton of
        dbOK:
          begin
            ModalResult := mrOk;
          end;
        dbCancel:
          begin
            ModalResult := mrCancel;
          end;
      end;
    end);
end;

destructor TFilterBuilderForm.Destroy;
begin
  { 주의: FRoot 을 지우기 전에 편집 대상을 끊는다 — inherited 가 컨트롤을 파괴하는 도중
    편집기 이벤트가 한 번이라도 나면 해제된 노드에 값을 쓰게 된다. }
  FEditNode := nil;
  FreeAndNil(FRoot);
  FreeAndNil(FColumnNames);

  inherited;
end;

procedure TFilterBuilderForm.AddConditionClick(ASender: TObject);
begin
  { 주의: 새 조건은 <b>고를 수 있는</b> 첫 열을 가리킨다. 0번 열로 고정하면, 그 열이 숨김이거나 제목이 없을 때
    열 칸은 빈 채로 조건이 보이지 않는 열에 걸려 행이 사라진다. 고를 열이 하나도 없으면 조건을 만들지 않는다. }
  if FFirstSelectableCol < 0 then
  begin
    Exit;
  end;

  var LGroup := TargetGroupForAdd;
  var LNew := LGroup.AddCondition(FFirstSelectableCol);
  RebuildTree(LNew);
end;

procedure TFilterBuilderForm.AddGroupClick(ASender: TObject);
begin
  var LGroup := TargetGroupForAdd;
  var LNew := LGroup.AddGroup;
  RebuildTree(LNew);
end;

procedure TFilterBuilderForm.ApplyTo(ATree: TFilterNode);
begin
  if not Assigned(ATree) or not Assigned(FRoot) then
  begin
    Exit;
  end;

  ATree.Assign(FRoot);
end;

function TFilterBuilderForm.ColumnName(AColIndex: Integer): string;
begin
  { 못 찾으면 빈 문자열 — "(컬럼 미선택)" 표기는 DescribeFilterNode 가 한 곳에서 붙인다.
    주의: 콤보가 아니라 전체 이름 목록을 본다 — 콤보에는 고를 수 있는 컬럼만 들어 있어서,
    이미 숨은 컬럼을 보고 있는 조건이 이름을 잃는다. }
  Result := '';

  if (AColIndex >= 0) and (AColIndex < FColumnNames.Count) then
  begin
    Result := FColumnNames[AColIndex];
  end;
end;

procedure TFilterBuilderForm.DeleteClick(ASender: TObject);
begin
  var LNode := SelectedNode;

  { 주의: 루트는 지울 수 없다 — 지우면 편집할 대상이 사라진다. }
  if not Assigned(LNode) or (LNode = FRoot) then
  begin
    Exit;
  end;

  var LParent := FindParent(FRoot, LNode);

  if not Assigned(LParent) then
  begin
    Exit;
  end;

  { TObjectList(OwnsObjects=True) 소유라 Remove 가 곧 LNode 를 Free 한다. 트리 노드의
    Tag 가 잠깐 dangling 되지만 아래 RebuildTree 가 트리를 통째로 새로 만들어 참조가
    남지 않는다. 주의: FEditNode 도 같은 이유로 먼저 끊는다 — 해제된 노드를 가리킨 채
    OnChange 가 한 번 더 들어오면 dangling 포인터에 쓰게 된다. }
  FEditNode := nil;
  LParent.Children.Remove(LNode);
  RebuildTree(LParent);
end;

function TFilterBuilderForm.DescribeNode(ANode: TFilterNode): string;
begin
  { 주의: 요약 문구는 모델 유닛에 한 벌만 둔다 — 그리드의 필터 요약 패널도 같은 함수를 쓴다.
    여기서 따로 만들면 같은 조건이 두 화면에서 다르게 보인다. }
  Result := DescribeFilterNode(ANode,
    function(ACol: Integer): string
    begin
      Result := ColumnName(ACol);
    end);
end;

procedure TFilterBuilderForm.EditChanged(ASender: TObject);
begin
  { 주의: RebuildTree/UpdateEditPanel 이 컨트롤을 채우는 동안은 이 핸들러가 되돌아 모델을
    덮어쓰면 안 된다 — 이 가드가 없으면 선택만 바꿔도 값이 지워진다. }
  if FUpdating then
  begin
    Exit;
  end;

  { 주의: tree.Row 를 다시 조회하지 않는다 — 접기/펴기로 가시 행이 바뀌면 같은 Row 가 다른
    노드를 가리켜 편집이 엉뚱한 조건에 기록된다. 패널이 실제로 싣고 있는 노드에 쓴다. }
  var LNode := FEditNode;

  if not Assigned(LNode) or (LNode.Kind <> fnkCondition) then
  begin
    Exit;
  end;

  if ASender = cmbColumn then
  begin
    if cmbColumn.ItemIndex >= 0 then
    begin
      LNode.ColIndex := StrToIntDef(cmbColumn.Item[cmbColumn.ItemIndex].Value, -1);
    end;

    var LPrevUpdating := FUpdating;
    FUpdating := True;
    try
      { 컬럼이 바뀌면 숫자/문자 여부가 바뀔 수 있어 연산자 목록을 다시 만든다. 지금
        연산자가 새 목록에 없으면 표시만 비운다 — 모델의 Op 는 사용자가 새로 고르기
        전까지 조용히 바뀌지 않는다. }
      UpdateOpList;

      if not cmbOp.SelectByValue(IntToStr(Ord(LNode.Op))) then
      begin
        cmbOp.ItemIndex := -1;
      end;

      UpdateValueEditors(LNode);
    finally
      FUpdating := LPrevUpdating;
    end;
  end
  else
  if ASender = cmbOp then
  begin
    if cmbOp.ItemIndex >= 0 then
    begin
      LNode.Op := TFilterOp(StrToIntDef(cmbOp.Item[cmbOp.ItemIndex].Value, Ord(LNode.Op)));
    end;

    var LPrevUpdating := FUpdating;
    FUpdating := True;
    try
      UpdateValueEditors(LNode);
    finally
      FUpdating := LPrevUpdating;
    end;
  end
  else
  if ASender = edtValue1 then
  begin
    LNode.Value1 := edtValue1.Text;
  end
  else
  if ASender = edtValue2 then
  begin
    LNode.Value2 := edtValue2.Text;
  end;

  { 주의: 트리 전체를 다시 만들지 않는다 — RebuildTree 는 컨트롤을 새로 채우므로 값 입력
    중에 캐럿이 끝으로 튕긴다. 편집 중인 노드의 표시 문자열만 그 자리에서 갱신한다.
    선택 행이 그 노드가 아니면(선택과 패널이 어긋난 순간) 아무것도 건드리지 않는다. }
  var LTreeNode := tree.Selected;

  if Assigned(LTreeNode) and (TFilterNode(LTreeNode.Tag) = LNode) then
  begin
    LTreeNode.Cells[0] := DescribeNode(LNode);
  end;
end;

function TFilterBuilderForm.FindParent(AGroup, ATarget: TFilterNode): TFilterNode;
begin
  Result := nil;

  if not Assigned(AGroup) or (AGroup.Kind <> fnkGroup) then
  begin
    Exit;
  end;

  for var LChild in AGroup.Children do
  begin
    if LChild = ATarget then
    begin
      Result := AGroup;
      Exit;
    end;

    var LFound := FindParent(LChild, ATarget);

    if Assigned(LFound) then
    begin
      Result := LFound;
      Exit;
    end;
  end;
end;

procedure TFilterBuilderForm.RebuildTree(ASelectNode: TFilterNode);
var
  LSelectRow: Integer;
  LRowCounter: Integer;

  { 주의: 노드와 트리 노드를 잇는 데는 Data 가 아니라 Tag(NativeInt)를 쓴다 —
    TTreeListNode.Data 는 소유권을 가져(Vcl.TreeList.pas 의 destructor 가 FData.Free 를
    호출) 모델 노드를 거기 넣으면 트리가 그것까지 해제해 이중 해제가 난다. }
  procedure BuildNode(AModel: TFilterNode; AParentTreeNode: TTreeListNode);
  begin
    var LTreeNode: TTreeListNode;

    if Assigned(AParentTreeNode) then
    begin
      LTreeNode := AParentTreeNode.AddChild([DescribeNode(AModel)]);
    end
    else
    begin
      LTreeNode := tree.Nodes.Add([DescribeNode(AModel)]);
    end;

    LTreeNode.Tag := NativeInt(AModel);
    LTreeNode.Expanded := True;

    if AModel = ASelectNode then
    begin
      LSelectRow := LRowCounter;
    end;

    Inc(LRowCounter);

    if AModel.Kind = fnkGroup then
    begin
      for var LChild in AModel.Children do
      begin
        BuildNode(LChild, LTreeNode);
      end;
    end;
  end;

begin
  LSelectRow := -1;
  LRowCounter := 0;

  { 주의: 트리를 갈아엎는 동안 편집 패널이 옛 노드를 가리키지 않게 먼저 끊는다 — 아래
    UpdateEditPanel 이 새 선택으로 다시 채운다. }
  FEditNode := nil;

  tree.BeginUpdate;
  try
    tree.Nodes.Clear;

    if Assigned(FRoot) then
    begin
      BuildNode(FRoot, nil);
    end;
  finally
    tree.EndUpdate;
  end;

  if LSelectRow >= 0 then
  begin
    tree.Row := LSelectRow;
  end
  else
  begin
    { 주의: 대상 노드를 못 찾았다 — 옛 Row 를 그대로 두면 그 행엔 이제 다른 모델 노드가
      와 있어 편집 패널이 엉뚱한 노드를 가리킨다. 첫 행으로 안전하게 맞춘다. }
    tree.Row := 0;
  end;

  UpdateEditPanel;
end;

function TFilterBuilderForm.SelectedNode: TFilterNode;
begin
  var LTreeNode := tree.Selected;

  if Assigned(LTreeNode) then
  begin
    Result := TFilterNode(LTreeNode.Tag);
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TFilterBuilderForm.Setup(ATree: TFilterNode; AColumnNames: TStrings;
  const AGetColumnKind: TFilterColumnKindProc;
  const AIsSelectable: TFilterColumnFlagProc);
begin
  FGetColumnKind := AGetColumnKind;

  { 주의: 복사본을 편집한다 — 취소가 실제로 취소여야 한다.
    옛 트리를 버리기 전에 편집 대상을 끊는다(폼을 재사용하면 dangling 이 된다). }
  FEditNode := nil;
  FreeAndNil(FRoot);
  FRoot := ATree.Clone;

  { 주의: 이름은 전부 들고 있는다 — 드롭다운에서 뺀 컬럼이라도 이미 그 컬럼을 보고 있는 조건이
    있으면 제 이름으로 보여야 한다(안 그러면 '(컬럼 미선택)' 으로 둔갑한다). }
  FColumnNames.Clear;

  if Assigned(AColumnNames) then
  begin
    FColumnNames.Assign(AColumnNames);
  end;

  cmbColumn.ClearItems;
  FFirstSelectableCol := -1;

  for var I := 0 to FColumnNames.Count - 1 do
  begin
    { 숨긴 컬럼·이름 없는 컬럼은 고를 수 없다 — 화면에 없는 컬럼으로 행이 사라지면
      사용자는 원인을 찾을 길이 없다. }
    if Assigned(AIsSelectable) and not AIsSelectable(I) then
    begin
      Continue;
    end;

    cmbColumn.AddItem(FColumnNames[I], IntToStr(I));
    if FFirstSelectableCol < 0 then
    begin
      FFirstSelectableCol := I;
    end;
  end;

  RebuildTree(FRoot);
end;

function TFilterBuilderForm.TargetGroupForAdd: TFilterNode;
begin
  var LSelected := SelectedNode;

  if not Assigned(LSelected) then
  begin
    Result := FRoot;
    Exit;
  end;

  if LSelected.Kind = fnkGroup then
  begin
    Result := LSelected;
    Exit;
  end;

  { 주의: 조건이 선택된 상태에서 추가하면 그 조건의 부모 그룹에 붙는다 — 무조건 루트에
    붙이면 중첩 그룹 안 조건을 고르고 추가했을 때 새 항목이 루트로 튀어나온다. }
  Result := FindParent(FRoot, LSelected);

  if not Assigned(Result) then
  begin
    Result := FRoot;
  end;
end;

procedure TFilterBuilderForm.ToggleGroupClick(ASender: TObject);
begin
  var LNode := SelectedNode;

  if not Assigned(LNode) or (LNode.Kind <> fnkGroup) then
  begin
    Exit;
  end;

  if LNode.GroupKind = fgkAnd then
  begin
    LNode.GroupKind := fgkOr;
  end
  else
  begin
    LNode.GroupKind := fgkAnd;
  end;

  var LTreeNode := tree.Selected;

  if Assigned(LTreeNode) then
  begin
    LTreeNode.Cells[0] := DescribeNode(LNode);
  end;
end;

procedure TFilterBuilderForm.TreeKeyUp(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  { 주의: TTreeList 의 OnNodeSelected 는 MouseDown 에서만 난다 — 키보드로 옮기면 편집 패널이
    옛 노드를 가리킨 채 남아 화면의 선택과 어긋난다. 매 키마다 무조건 다시 채우면 편집
    중인 값이 되돌아가므로, 선택 노드가 실제로 바뀐 경우에만 반응한다(행 번호가 아니라
    노드로 비교한다 — 접기/펴기로 같은 행 번호가 다른 노드가 될 수 있다). }
  if SelectedNode = FEditNode then
  begin
    Exit;
  end;

  TreeSelected(tree, nil);
end;

procedure TFilterBuilderForm.TreeSelected(ASender: TObject; ANode: TTreeListNode);
begin
  UpdateEditPanel;
end;

procedure TFilterBuilderForm.UpdateEditPanel;
begin
  { 주의: 패널이 싣는 노드를 여기서 확정한다 — EditChanged 는 tree.Row 를 다시 조회하지 않고
    이 값에 쓴다(접기/펴기로 행이 밀려도 편집이 다른 조건에 기록되지 않는다). }
  FEditNode := SelectedNode;

  { 주의: RebuildTree 가 아니라 여기서도 가드가 필요하다 — cmbColumn/cmbOp 의 ItemIndex 를
    바꾸면 OnChange(EditChanged)가 되돌아 방금 채운 값을 모델에 다시 쓰려 든다. 이전 값을
    저장했다 복원한다 — 지금은 중첩 호출이 없어 무조건 False 로 되돌려도 안전하지만,
    나중에 이 가드 구간 안에서 다른 갱신 경로를 타면 조기 해제될 수 있다. }
  var LPrevUpdating := FUpdating;
  FUpdating := True;
  try
    var LNode := FEditNode;
    var LIsCondition := Assigned(LNode) and (LNode.Kind = fnkCondition);

    pnlEdit.Enabled := LIsCondition;
    cmbColumn.Enabled := LIsCondition;
    cmbOp.Enabled := LIsCondition;

    if not LIsCondition then
    begin
      cmbColumn.ItemIndex := -1;
      cmbOp.ClearItems;
      edtValue1.Text := '';
      edtValue2.Text := '';
      edtValue1.Visible := False;
      edtValue2.Visible := False;
      lblTilde.Visible := False;
      Exit;
    end;

    if not cmbColumn.SelectByValue(IntToStr(LNode.ColIndex)) then
    begin
      { 주의: 컬럼이 목록 밖이면(그리드 컬럼이 줄어든 뒤 저장된 필터를 열 때 등) 표시만
        비운다 — cmbOp 와 같은 규칙. 비워 두지 않으면 화면에 남은 직전 노드의 컬럼과
        실제 고치는 컬럼이 달라 보인다. }
      cmbColumn.ItemIndex := -1;
    end;

    UpdateOpList;

    if not cmbOp.SelectByValue(IntToStr(Ord(LNode.Op))) then
    begin
      { 주의: 현재 노드의 연산자가 (컬럼 타입이 바뀌어) 새 목록에 없다 — 표시만 비우고
        모델의 Op 는 그대로 둔다. 사용자가 새로 고르기 전까지 조용히 바뀌지 않는다. }
      cmbOp.ItemIndex := -1;
    end;

    UpdateValueEditors(LNode);
  finally
    FUpdating := LPrevUpdating;
  end;
end;

procedure TFilterBuilderForm.UpdateOpList;
begin
  { 패널이 싣고 있는 노드 기준이다 — 선택 조회(SelectedNode)와 어긋날 수 있는 순간이 있다. }
  var LNode := FEditNode;

  cmbOp.ClearItems;

  if not Assigned(LNode) or (LNode.Kind <> fnkCondition) then
  begin
    Exit;
  end;

  var LNumeric := Assigned(FGetColumnKind) and
    (FGetColumnKind(LNode.ColIndex) in [fckNumber, fckDate]);

  { 비교·범위·빈값은 모든 타입에 둔다. }
  cmbOp.AddItem(FilterOpCaption(foEqual), IntToStr(Ord(foEqual)));
  cmbOp.AddItem(FilterOpCaption(foNotEqual), IntToStr(Ord(foNotEqual)));
  cmbOp.AddItem(FilterOpCaption(foGreater), IntToStr(Ord(foGreater)));
  cmbOp.AddItem(FilterOpCaption(foGreaterEqual), IntToStr(Ord(foGreaterEqual)));
  cmbOp.AddItem(FilterOpCaption(foLess), IntToStr(Ord(foLess)));
  cmbOp.AddItem(FilterOpCaption(foLessEqual), IntToStr(Ord(foLessEqual)));
  cmbOp.AddItem(FilterOpCaption(foBetween), IntToStr(Ord(foBetween)));
  cmbOp.AddItem(FilterOpCaption(foIsEmpty), IntToStr(Ord(foIsEmpty)));
  cmbOp.AddItem(FilterOpCaption(foIsNotEmpty), IntToStr(Ord(foIsNotEmpty)));

  { 주의: 문자열 연산자는 숫자·날짜에서 뺀다 — 고를 수 있게 두면 결과를 보고 "필터가
    고장났다"고 여긴다. }
  if not LNumeric then
  begin
    cmbOp.AddItem(FilterOpCaption(foContains), IntToStr(Ord(foContains)));
    cmbOp.AddItem(FilterOpCaption(foNotContains), IntToStr(Ord(foNotContains)));
    cmbOp.AddItem(FilterOpCaption(foStartsWith), IntToStr(Ord(foStartsWith)));
    cmbOp.AddItem(FilterOpCaption(foEndsWith), IntToStr(Ord(foEndsWith)));
  end;
end;

procedure TFilterBuilderForm.UpdateValueEditors(ANode: TFilterNode);
begin
  case ANode.Op of
    foBetween:
      begin
        edtValue1.Visible := True;
        edtValue2.Visible := True;
        lblTilde.Visible := True;
        edtValue1.Text := ANode.Value1;
        edtValue2.Text := ANode.Value2;
      end;
    foIsEmpty,
    foIsNotEmpty:
      begin
        edtValue1.Visible := False;
        edtValue2.Visible := False;
        lblTilde.Visible := False;
      end;
  else
    begin
      edtValue1.Visible := True;
      edtValue2.Visible := False;
      lblTilde.Visible := False;
      edtValue1.Text := ANode.Value1;
    end;
  end;
end;

{$ENDREGION}

end.
