/// <summary>Actions of <c>TTreeList</c> — expand and collapse the current node, check, add and delete, move position
/// and level.</summary>
unit Vcl.TreeListActions;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.TreeList;
{$ENDREGION}

type
  /// <summary>Tree list commands. The names are stored in form files, so add only at the end.</summary>
  TTreeListCommand = (tlNone, tlExpand, tlCollapse, tlExpandAll, tlCollapseAll, tlCheckAll, tlUncheckAll, tlAddNode,
    tlAddChild, tlDeleteNode, tlMoveUp, tlMoveDown, tlIndent, tlOutdent);

  /// <summary>Action performed on the current node of a tree list.</summary>
  /// <remarks>
  ///   The commands that add, delete and move nodes are dimmed with <c>goReadOnly</c>, and also in
  ///   <c>TDBTreeList</c>, where nodes are records — use <c>TDataSetAction</c> there. While sorted, nodes are not
  ///   moved up or down.
  /// </remarks>
  TTreeListAction = class(TControlAction)
  private
    FCommand: TTreeListCommand;
    FConfirm: Boolean;
    procedure SetCommand(AValue: TTreeListCommand);
    function CanDo(ATree: TTreeList): Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>True for node deletion.</summary>
    function NeedsChosenTarget: Boolean; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TTreeListCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TTreeListCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ATree: TTreeList; ACommand: TTreeListCommand): TTreeListAction; static;
  published
    /// <summary>Tree list command. When picked, caption, hint and icon are filled if empty or default.</summary>
    property Command: TTreeListCommand read FCommand write SetCommand default tlNone;
    /// <summary>Whether to ask before deleting a node (on by default).</summary>
    property Confirm: Boolean read FConfirm write FConfirm default True;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  Vcl.Grid,
  Vcl.TaskDialog;
{$ENDREGION}

type
  TTreeAccess = class(TTreeList);

class function TTreeListAction.CommandCaption(ACommand: TTreeListCommand): string;
begin
  case ACommand of
    tlExpand: Result := SLangDef('action.tree.expand', '펼치기');
    tlCollapse: Result := SLangDef('action.tree.collapse', '접기');
    tlExpandAll: Result := SLangDef('action.view.expandall', '모두 펼치기');
    tlCollapseAll: Result := SLangDef('action.view.collapseall', '모두 접기');
    tlCheckAll: Result := SLangDef('action.tree.checkall', '모두 체크');
    tlUncheckAll: Result := SLangDef('action.tree.uncheckall', '모두 체크 해제');
    tlAddNode: Result := SLangDef('action.tree.addnode', '노드 추가');
    tlAddChild: Result := SLangDef('action.tree.addchild', '자식 노드 추가');
    tlDeleteNode: Result := SLangDef('action.tree.deletenode', '노드 삭제');
    tlMoveUp: Result := SLangDef('action.tree.moveup', '위로 이동');
    tlMoveDown: Result := SLangDef('action.tree.movedown', '아래로 이동');
    tlIndent: Result := SLangDef('action.tree.indent', '들여쓰기');
    tlOutdent: Result := SLangDef('action.tree.outdent', '내어쓰기');
  else
    Result := '';
  end;
end;

class function TTreeListAction.CommandIcon(ACommand: TTreeListCommand): string;
const
  Icons: array[TTreeListCommand] of string = ('', 'expand', 'collapse', 'expand-all', 'collapse-all', 'check',
    'check-outline', 'add', 'tree', 'trash', 'arrow-up', 'arrow-down', 'indent-increase', 'indent-decrease');
begin
  Result := Icons[ACommand];
end;

constructor TTreeListAction.Create(AOwner: TComponent);
begin
  inherited;
  FConfirm := True;
end;

function TTreeListAction.TargetClass: TControlClass;
begin
  Result := TTreeList;
end;

procedure TTreeListAction.SetCommand(AValue: TTreeListCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TTreeListAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand = tlDeleteNode;
end;

function TTreeListAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> tlNone) and inherited HandlesTarget(Target);
end;

function SiblingsOf(ATree: TTreeList; ANode: TTreeListNode): TObjectList<TTreeListNode>;
begin
  if Assigned(ANode.Parent) then
    Result := ANode.Parent.Children
  else
    Result := ATree.Nodes.Roots;
end;

function IsSorted(ATree: TTreeList): Boolean;
begin
  Result := False;
  for var I := 0 to ATree.Columns.Count - 1 do
    Result := Result or (ATree.Columns[I].SortOrder <> soNone);
end;

function TTreeListAction.CanDo(ATree: TTreeList): Boolean;
begin
  if ATree = nil then
    Exit(False);
  var Node := ATree.Selected;
  var CanChange := ATree.OwnsStructure and not (goReadOnly in ATree.Options);
  case FCommand of
    tlExpand: Result := Assigned(Node) and Node.HasChildren and not Node.Expanded;
    tlCollapse: Result := Assigned(Node) and Node.HasChildren and Node.Expanded;
    tlExpandAll, tlCollapseAll: Result := ATree.Nodes.Roots.Count > 0;
    tlCheckAll, tlUncheckAll: Result := ATree.ShowCheckBoxes and (ATree.Nodes.Roots.Count > 0);
    tlAddNode: Result := CanChange;
    tlAddChild, tlDeleteNode: Result := CanChange and Assigned(Node);
    tlMoveUp, tlIndent:
      Result := CanChange and Assigned(Node) and (SiblingsOf(ATree, Node).IndexOf(Node) > 0) and
        ((FCommand = tlIndent) or not IsSorted(ATree));
    tlMoveDown:
      Result := CanChange and Assigned(Node) and not IsSorted(ATree) and
        (SiblingsOf(ATree, Node).IndexOf(Node) < SiblingsOf(ATree, Node).Count - 1);
    tlOutdent: Result := CanChange and Assigned(Node) and Assigned(Node.Parent);
  else
    Result := False;
  end;
end;

procedure TTreeListAction.UpdateTarget(Target: TObject);
begin
  Enabled := CanDo(TTreeList(ResolveTarget(Target)));
end;

procedure TTreeListAction.ExecuteTarget(Target: TObject);
begin
  var Tree := TTreeList(ResolveTarget(Target));
  if not CanDo(Tree) then
    Exit;
  var Node := Tree.Selected;
  { the node that is the current one afterwards }
  var Chosen := Node;
  case FCommand of
    tlExpand: TTreeAccess(Tree).ExpandNode(Node);
    tlCollapse: TTreeAccess(Tree).CollapseNode(Node);
    tlExpandAll: Tree.ExpandAll;
    tlCollapseAll: Tree.CollapseAll;
    tlCheckAll: Tree.CheckAll(True);
    tlUncheckAll: Tree.CheckAll(False);
    tlAddNode:
      if Assigned(Node) and Assigned(Node.Parent) then
        Chosen := Node.Parent.AddChild([])
      else
        Chosen := Tree.Nodes.Add([]);
    tlAddChild:
      begin
        Chosen := Node.AddChild([]);
        Node.Expanded := True;
      end;
    tlDeleteNode:
      begin
        if FConfirm and not ConfirmDanger(if Node.HasChildren then
          SLangDef('action.tree.deletenode.confirmall', '이 노드와 그 아래 노드를 모두 지울까요?')
          else SLangDef('action.tree.deletenode.confirm', '이 노드를 지울까요?')) then
          Exit;
        var Siblings := SiblingsOf(Tree, Node);
        var At := Siblings.IndexOf(Node);
        if At < Siblings.Count - 1 then
          Chosen := Siblings[At + 1]
        else if At > 0 then
          Chosen := Siblings[At - 1]
        else
          Chosen := Node.Parent;
        Node.Free;
      end;
    tlMoveUp, tlMoveDown, tlIndent, tlOutdent:
      begin
        var Siblings := SiblingsOf(Tree, Node);
        var At := Siblings.IndexOf(Node);
        var IsMoved: Boolean;
        case FCommand of
          tlMoveUp: IsMoved := Tree.MoveNode(Node, Node.Parent, At - 1);
          { the place is counted with the node still there }
          tlMoveDown: IsMoved := Tree.MoveNode(Node, Node.Parent, At + 2);
          tlIndent:
            begin
              var NewParent := Siblings[At - 1];
              IsMoved := Tree.MoveNode(Node, NewParent);
              NewParent.Expanded := True;
            end;
        else
          IsMoved := Tree.MoveNode(Node, Node.Parent.Parent, SiblingsOf(Tree, Node.Parent).IndexOf(Node.Parent) + 1);
        end;
        if IsMoved then
          TTreeAccess(Tree).DoNodeMoved(Node);
      end;
  end;
  if FCommand in [tlAddNode..tlOutdent] then
    Tree.SelectNode(Chosen);
end;

class function TTreeListAction.Bind(AClient: TObject; ATree: TTreeList; ACommand: TTreeListCommand): TTreeListAction;
begin
  Result := TTreeListAction.Create(ActionOwner(AClient, ATree));
  Result.Control := ATree;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
