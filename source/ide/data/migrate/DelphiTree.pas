unit DelphiTree;

{ Delphi's TTreeView for a converted project: Items with nodes that know their level, their neighbours and their Data,
  Selected, TopItem, the events of a tree and drawing in OnCustomDrawItem. The platform's TTreeView shows the nodes: a
  node here has one of its there. lumi migrate puts the unit into the project; it is the project's from then on. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.UITypes, System.Generics.Collections,
  System.Generics.Defaults, Vcl.Graphics, Vcl.Direct2D, Vcl.Controls, Vcl.ImgList, Vcl.TreeView;

type
  TDelphiTreeView = class;
  TTreeNodes = class;
  TTreeNode = class;
  TTreeNodeClass = class of TTreeNode;

  TNodeAttachMode = (naAdd, naAddFirst, naAddChild, naAddChildFirst, naInsert);
  THitTest = (htAbove, htBelow, htNowhere, htOnItem, htOnButton, htOnIcon, htOnIndent, htOnLabel, htOnRight, htOnStateIcon,
    htToLeft, htToRight);
  THitTests = set of THitTest;
  TSortType = (stNone, stData, stText, stBoth);
  TCustomDrawStateKind = (cdsSelected, cdsGrayed, cdsDisabled, cdsChecked, cdsFocused, cdsDefault, cdsHot, cdsMarked,
    cdsIndeterminate, cdsShowKeyboardCues, cdsNearHot, cdsOtherSideHot, cdsDropHilited);
  TCustomDrawState = set of TCustomDrawStateKind;
  TCustomDrawStage = (cdPrePaint, cdPostPaint, cdPreErase, cdPostErase);

  { the first two are nodes }
  TTVCompare = function(AFirst, ASecond, AData: LPARAM): Integer; stdcall;
  TTVChangingEvent = procedure(Sender: TObject; Node: TTreeNode; var AllowChange: Boolean) of object;
  TTVChangedEvent = procedure(Sender: TObject; Node: TTreeNode) of object;
  TTVEditingEvent = procedure(Sender: TObject; Node: TTreeNode; var AllowEdit: Boolean) of object;
  TTVEditedEvent = procedure(Sender: TObject; Node: TTreeNode; var S: string) of object;
  TTVExpandingEvent = procedure(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean) of object;
  TTVCollapsingEvent = procedure(Sender: TObject; Node: TTreeNode; var AllowCollapse: Boolean) of object;
  TTVExpandedEvent = procedure(Sender: TObject; Node: TTreeNode) of object;
  TTVCompareEvent = procedure(Sender: TObject; Node1, Node2: TTreeNode; Data: Integer; var Compare: Integer) of object;
  TTVCustomDrawItemEvent = procedure(Sender: TDelphiTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean) of object;
  TTVAdvancedCustomDrawItemEvent = procedure(Sender: TDelphiTreeView; Node: TTreeNode; State: TCustomDrawState; Stage: TCustomDrawStage;
    var PaintImages, DefaultDraw: Boolean) of object;
  TTVCreateNodeClassEvent = procedure(Sender: TDelphiTreeView; var NodeClass: TTreeNodeClass) of object;

  TTreeNode = class(TPersistent)
  private
    FOwner: TTreeNodes;
    { the platform's; nil: the node is on its way out }
    FShown: Vcl.TreeView.TTreeNode;
    FText: string;
    FData: Pointer;
    FImageIndex, FSelectedIndex, FExpandedImageIndex, FStateIndex, FOverlayIndex: Integer;
    { among all nodes; good while the list of them is }
    FAbsolute: Integer;
    { a button without a child: they come in OnExpanding }
    FHasButton: Boolean;
    FCut, FDeleting, FEnabled: Boolean;
    function Siblings: Vcl.TreeView.TTreeNodes;
    procedure ShowIcon;
    procedure SetText(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetExpandedImageIndex(AValue: Integer);
    procedure SetCut(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    function GetTreeView: TDelphiTreeView;
    function GetAbsoluteIndex: Integer;
    function GetChecked: Boolean;
    procedure SetChecked(AValue: Boolean);
    function GetCount: Integer;
    function GetDropTarget: Boolean;
    procedure SetDropTarget(AValue: Boolean);
    function GetExpanded: Boolean;
    procedure SetExpanded(AValue: Boolean);
    function GetFocused: Boolean;
    procedure SetFocused(AValue: Boolean);
    function GetHasChildren: Boolean;
    procedure SetHasChildren(AValue: Boolean);
    function GetIndex: Integer;
    function GetIsVisible: Boolean;
    function GetItem(AIndex: Integer): TTreeNode;
    function GetItemId: Pointer;
    function GetLevel: Integer;
    function GetParent: TTreeNode;
    function GetSelected: Boolean;
    procedure SetSelected(AValue: Boolean);
  public
    constructor Create(AOwner: TTreeNodes); virtual;
    { takes the node and those under it out of the tree }
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    function AlphaSort(ARecurse: Boolean = False): Boolean;
    function CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean = True): Boolean;
    procedure Collapse(ARecurse: Boolean);
    procedure Expand(ARecurse: Boolean);
    procedure Delete;
    procedure DeleteChildren;
    function DisplayRect(ATextOnly: Boolean): TRect;
    function EditText: Boolean;
    procedure EndEdit(ACancel: Boolean);
    function GetFirstChild: TTreeNode;
    function GetLastChild: TTreeNode;
    function GetNext: TTreeNode;
    function GetNextChild(AValue: TTreeNode): TTreeNode;
    function GetNextSibling: TTreeNode;
    function GetNextVisible: TTreeNode;
    function GetPrev: TTreeNode;
    function GetPrevChild(AValue: TTreeNode): TTreeNode;
    function GetPrevSibling: TTreeNode;
    function GetPrevVisible: TTreeNode;
    function HasAsParent(AValue: TTreeNode): Boolean;
    function IndexOf(AValue: TTreeNode): Integer;
    function IsFirstNode: Boolean;
    procedure MakeVisible;
    procedure MoveTo(ADestination: TTreeNode; AMode: TNodeAttachMode); virtual;
    property AbsoluteIndex: Integer read GetAbsoluteIndex;
    property Checked: Boolean read GetChecked write SetChecked;
    property Count: Integer read GetCount;
    property Cut: Boolean read FCut write SetCut;
    property Data: Pointer read FData write FData;
    property Deleting: Boolean read FDeleting;
    property DropTarget: Boolean read GetDropTarget write SetDropTarget;
    property Enabled: Boolean read FEnabled write SetEnabled;
    property Expanded: Boolean read GetExpanded write SetExpanded;
    property ExpandedImageIndex: Integer read FExpandedImageIndex write SetExpandedImageIndex;
    property Focused: Boolean read GetFocused write SetFocused;
    property HasChildren: Boolean read GetHasChildren write SetHasChildren;
    property ImageIndex: Integer read FImageIndex write SetImageIndex;
    property Index: Integer read GetIndex;
    property IsVisible: Boolean read GetIsVisible;
    property Item[AIndex: Integer]: TTreeNode read GetItem; default;
    { the node itself: there is no window's item behind it }
    property ItemId: Pointer read GetItemId;
    property Level: Integer read GetLevel;
    property OverlayIndex: Integer read FOverlayIndex write FOverlayIndex;
    property Owner: TTreeNodes read FOwner;
    property Parent: TTreeNode read GetParent;
    property Selected: Boolean read GetSelected write SetSelected;
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex;
    { kept; its picture is not drawn }
    property StateIndex: Integer read FStateIndex write FStateIndex;
    property Text: string read FText write SetText;
    property TreeView: TDelphiTreeView read GetTreeView;
  end;

  { all nodes of a tree, from top to bottom }
  TTreeNodes = class(TPersistent)
  public type
    TEnumerator = record
    private
      FNodes: TTreeNodes;
      FAt: Integer;
      function GetCurrent: TTreeNode;
    public
      function MoveNext: Boolean;
      property Current: TTreeNode read GetCurrent;
    end;
  private
    FOwner: TDelphiTreeView;
    FAll: TList<TTreeNode>;
    FIsAllStale: Boolean;
    procedure Renew;
    procedure Moved;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TTreeNode;
    procedure SetItem(AIndex: Integer; AValue: TTreeNode);
  public
    constructor Create(AOwner: TDelphiTreeView);
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    { a node beside, under or before ARelative; ANode: one made before, or nil }
    function AddNode(ANode, ARelative: TTreeNode; const AText: string; AData: Pointer; AMode: TNodeAttachMode): TTreeNode;
    function Add(ASibling: TTreeNode; const AText: string): TTreeNode;
    function AddFirst(ASibling: TTreeNode; const AText: string): TTreeNode;
    function AddObject(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function AddObjectFirst(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function AddChild(AParent: TTreeNode; const AText: string): TTreeNode;
    function AddChildFirst(AParent: TTreeNode; const AText: string): TTreeNode;
    function AddChildObject(AParent: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function AddChildObjectFirst(AParent: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function Insert(ASibling: TTreeNode; const AText: string): TTreeNode;
    function InsertObject(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function InsertNode(ANode, ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
    function AlphaSort(ARecurse: Boolean = False): Boolean;
    function CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean = True): Boolean;
    { the tree is laid out when it is needed, not for every node: nothing to wait with }
    procedure BeginUpdate;
    procedure EndUpdate;
    procedure Clear;
    procedure Delete(ANode: TTreeNode);
    function GetEnumerator: TEnumerator;
    function GetFirstNode: TTreeNode;
    function GetNode(AItemId: Pointer): TTreeNode;
    property Count: Integer read GetCount;
    property Item[AIndex: Integer]: TTreeNode read GetItem write SetItem; default;
    property Owner: TDelphiTreeView read FOwner;
  end;

  TDelphiTreeView = class(Vcl.TreeView.TTreeView)
  private
    FItems: TTreeNodes;
    FSelected, FDropTarget: TTreeNode;
    { chosen by the mouse, asked for already }
    FChosen: TTreeNode;
    { above 0: nodes come and go, the rows are made afterwards }
    FMutating: Integer;
    FIsStale: Boolean;
    { a right click that leaves the selection }
    FLeavesSelection: Boolean;
    FCanvas: TBitmap;
    FItemColor: TColor;
    FHasItemColor: Boolean;
    FStateImages: TImageList;
    FAutoExpand, FHideSelection, FHotTrack, FRightClickSelect, FRowSelect, FShowRoot, FToolTips: Boolean;
    FSortType: TSortType;
    FOnChange: TTVChangedEvent;
    FOnChanging: TTVChangingEvent;
    FOnExpanding: TTVExpandingEvent;
    FOnExpanded, FOnCollapsed, FOnDeletion, FOnAddition, FOnGetImageIndex, FOnGetSelectedIndex: TTVExpandedEvent;
    FOnCollapsing: TTVCollapsingEvent;
    FOnEditing: TTVEditingEvent;
    FOnEdited: TTVEditedEvent;
    FOnCompare: TTVCompareEvent;
    FOnCustomDrawItem: TTVCustomDrawItemEvent;
    FOnAdvancedCustomDrawItem: TTVAdvancedCustomDrawItemEvent;
    FOnCreateNodeClass: TTVCreateNodeClassEvent;
    procedure NodesChanged;
    procedure Settle;
    procedure ShowRow;
    procedure Choose(ANode: TTreeNode);
    procedure Remove(ANode: TTreeNode);
    procedure RemoveAll;
    procedure SortList(AList: Vcl.TreeView.TTreeNodes; const ACompare: TComparison<TTreeNode>; ARecurse: Boolean);
    function CompareTexts(AFirst, ASecond: TTreeNode): Integer;
    function GetCanvas: TCanvas;
    procedure SetItems(AValue: TTreeNodes);
    procedure SetSelected(AValue: TTreeNode);
    function GetSelection(AIndex: Integer): TTreeNode;
    function GetSelectionCount: Cardinal;
    function GetTopItem: TTreeNode;
    procedure SetTopItem(AValue: TTreeNode);
    procedure SetDropTarget(AValue: TTreeNode);
    function GetIndent: Integer;
    procedure SetIndent(AValue: Integer);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(AValue: Boolean);
    function GetShowButtons: Boolean;
    procedure SetShowButtons(AValue: Boolean);
    function GetShowLines: Boolean;
    procedure SetShowLines(AValue: Boolean);
    procedure SetSortType(AValue: TSortType);
    procedure SetNodesText(const AValue: string);
  protected
    procedure UpdateSelectionFromInput(AIndex: Integer; AShift: TShiftState); override;
    procedure DoNodeSelect(ANode: Vcl.TreeView.TTreeNode); override;
    procedure DoNodeExpand(ANode: Vcl.TreeView.TTreeNode); override;
    procedure DoNodeCollapse(ANode: Vcl.TreeView.TTreeNode); override;
    procedure DoNodeEditEnd(ANode: Vcl.TreeView.TTreeNode; AAccepted: Boolean); override;
    function GetNodeHasChildren(ANode: Vcl.TreeView.TTreeNode): Boolean; override;
    function NodeTextColor(ANode: Vcl.TreeView.TTreeNode; ASelected, AHover: Boolean): TColor; override;
    procedure PaintNode(AD2D: TD2DCanvas; ANode: Vcl.TreeView.TTreeNode; AIndex, AY, AH: Integer; ASelected, AHover: Boolean); override;
    procedure Paint; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DblClick; override;
    { what a class on it may do its own way }
    function CanChange(ANode: TTreeNode): Boolean; virtual;
    function CanCollapse(ANode: TTreeNode): Boolean; virtual;
    function CanEdit(ANode: TTreeNode): Boolean; virtual;
    function CanExpand(ANode: TTreeNode): Boolean; virtual;
    procedure Added(ANode: TTreeNode); virtual;
    procedure Change(ANode: TTreeNode); virtual;
    procedure Collapse(ANode: TTreeNode); virtual;
    procedure Delete(ANode: TTreeNode); virtual;
    procedure Expand(ANode: TTreeNode); virtual;
    function CreateNode: TTreeNode; virtual;
    function CreateNodes: TTreeNodes; virtual;
    function CustomDrawItem(ANode: TTreeNode; AState: TCustomDrawState; AStage: TCustomDrawStage; var APaintImages: Boolean): Boolean; virtual;
    procedure GetImageIndex(ANode: TTreeNode); virtual;
    procedure GetSelectedIndex(ANode: TTreeNode); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BuildFlatList; override;
    function AlphaSort(ARecurse: Boolean = True): Boolean;
    function CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean = True): Boolean;
    procedure Clear;
    procedure ClearSelection(AKeepPrimary: Boolean = False);
    procedure FullCollapse;
    procedure FullExpand;
    function GetHitTestInfoAt(X, Y: Integer): THitTests;
    function GetNodeAt(X, Y: Integer): TTreeNode;
    { a line for a node, a tab for a level }
    procedure LoadFromFile(const AFileName: string); overload;
    procedure LoadFromFile(const AFileName: string; AEncoding: TEncoding); overload;
    procedure LoadFromStream(AStream: TStream); overload;
    procedure LoadFromStream(AStream: TStream; AEncoding: TEncoding); overload;
    procedure SaveToFile(const AFileName: string); overload;
    procedure SaveToFile(const AFileName: string; AEncoding: TEncoding); overload;
    procedure SaveToStream(AStream: TStream); overload;
    procedure SaveToStream(AStream: TStream; AEncoding: TEncoding); overload;
    procedure SelectNode(ANode: TTreeNode);
    { the item's that is drawn, in OnCustomDrawItem: its places are the tree's }
    property Canvas: TCanvas read GetCanvas;
    property DropTarget: TTreeNode read FDropTarget write SetDropTarget;
    property Indent: Integer read GetIndent write SetIndent;
    property Items: TTreeNodes read FItems write SetItems;
    property Selected: TTreeNode read FSelected write SetSelected;
    property SelectionCount: Cardinal read GetSelectionCount;
    property Selections[AIndex: Integer]: TTreeNode read GetSelection;
    { kept; the pictures are not drawn }
    property StateImages: TImageList read FStateImages write FStateImages;
    property TopItem: TTreeNode read GetTopItem write SetTopItem;
  published
    property AutoExpand: Boolean read FAutoExpand write FAutoExpand default False;
    property HideSelection: Boolean read FHideSelection write FHideSelection default True;
    property HotTrack: Boolean read FHotTrack write FHotTrack default False;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property RightClickSelect: Boolean read FRightClickSelect write FRightClickSelect default False;
    property RowSelect: Boolean read FRowSelect write FRowSelect default False;
    property ShowButtons: Boolean read GetShowButtons write SetShowButtons default True;
    property ShowLines: Boolean read GetShowLines write SetShowLines default True;
    property ShowRoot: Boolean read FShowRoot write FShowRoot default True;
    property SortType: TSortType read FSortType write SetSortType default stNone;
    property ToolTips: Boolean read FToolTips write FToolTips default True;
    { Items as the form keeps them: Delphi's Items.NodeData }
    property NodesText: string write SetNodesText;
    property OnAddition: TTVExpandedEvent read FOnAddition write FOnAddition;
    property OnAdvancedCustomDrawItem: TTVAdvancedCustomDrawItemEvent read FOnAdvancedCustomDrawItem write FOnAdvancedCustomDrawItem;
    property OnChange: TTVChangedEvent read FOnChange write FOnChange;
    property OnChanging: TTVChangingEvent read FOnChanging write FOnChanging;
    property OnCollapsed: TTVExpandedEvent read FOnCollapsed write FOnCollapsed;
    property OnCollapsing: TTVCollapsingEvent read FOnCollapsing write FOnCollapsing;
    property OnCompare: TTVCompareEvent read FOnCompare write FOnCompare;
    property OnCreateNodeClass: TTVCreateNodeClassEvent read FOnCreateNodeClass write FOnCreateNodeClass;
    property OnCustomDrawItem: TTVCustomDrawItemEvent read FOnCustomDrawItem write FOnCustomDrawItem;
    property OnDeletion: TTVExpandedEvent read FOnDeletion write FOnDeletion;
    property OnEdited: TTVEditedEvent read FOnEdited write FOnEdited;
    property OnEditing: TTVEditingEvent read FOnEditing write FOnEditing;
    property OnExpanded: TTVExpandedEvent read FOnExpanded write FOnExpanded;
    property OnExpanding: TTVExpandingEvent read FOnExpanding write FOnExpanding;
    property OnGetImageIndex: TTVExpandedEvent read FOnGetImageIndex write FOnGetImageIndex;
    property OnGetSelectedIndex: TTVExpandedEvent read FOnGetSelectedIndex write FOnGetSelectedIndex;
  end;

implementation

{ the node that AShown stands for }
function NodeOf(AShown: Vcl.TreeView.TTreeNode): TTreeNode;
begin
  Result := if Assigned(AShown) then TTreeNode(AShown.Data) else nil;
end;

{ ---- TTreeNode ---- }

constructor TTreeNode.Create(AOwner: TTreeNodes);
begin
  inherited Create;
  FOwner := AOwner;
  FEnabled := True;
  FExpandedImageIndex := -1;
  FStateIndex := -1;
  FOverlayIndex := -1;
end;

destructor TTreeNode.Destroy;
begin
  if Assigned(FShown) then
    FOwner.FOwner.Remove(Self);
  inherited;
end;

procedure TTreeNode.Assign(ASource: TPersistent);
begin
  if ASource is TTreeNode then
  begin
    var Source := TTreeNode(ASource);
    Text := Source.Text;
    Data := Source.Data;
    ImageIndex := Source.ImageIndex;
    SelectedIndex := Source.SelectedIndex;
    ExpandedImageIndex := Source.ExpandedImageIndex;
    StateIndex := Source.StateIndex;
    OverlayIndex := Source.OverlayIndex;
    HasChildren := Source.HasChildren;
    Enabled := Source.Enabled;
  end
  else
    inherited;
end;

function TTreeNode.Siblings: Vcl.TreeView.TTreeNodes;
begin
  Result := Vcl.TreeView.TTreeNodes(FShown.Collection);
end;

procedure TTreeNode.ShowIcon;
begin
  if FShown = nil then
    Exit;
  var Picture := FImageIndex;
  if GetTreeView.FSelected = Self then
    Picture := FSelectedIndex
  else if FShown.Expanded and (FExpandedImageIndex >= 0) then
    Picture := FExpandedImageIndex;
  if FShown.ImageIndex <> Picture then
    FShown.ImageIndex := Picture;
end;

procedure TTreeNode.SetText(const AValue: string);
begin
  FText := AValue;
  if Assigned(FShown) then
    FShown.Text := AValue;
end;

procedure TTreeNode.SetImageIndex(AValue: Integer);
begin
  FImageIndex := AValue;
  ShowIcon;
end;

procedure TTreeNode.SetSelectedIndex(AValue: Integer);
begin
  FSelectedIndex := AValue;
  ShowIcon;
end;

procedure TTreeNode.SetExpandedImageIndex(AValue: Integer);
begin
  FExpandedImageIndex := AValue;
  ShowIcon;
end;

procedure TTreeNode.SetCut(AValue: Boolean);
begin
  FCut := AValue;
  GetTreeView.Invalidate;
end;

procedure TTreeNode.SetEnabled(AValue: Boolean);
begin
  FEnabled := AValue;
  GetTreeView.Invalidate;
end;

function TTreeNode.GetTreeView: TDelphiTreeView;
begin
  Result := FOwner.FOwner;
end;

function TTreeNode.GetAbsoluteIndex: Integer;
begin
  FOwner.Renew;
  Result := FAbsolute;
end;

function TTreeNode.GetChecked: Boolean;
begin
  Result := FShown.Checked;
end;

procedure TTreeNode.SetChecked(AValue: Boolean);
begin
  FShown.Checked := AValue;
end;

function TTreeNode.GetCount: Integer;
begin
  Result := if Assigned(FShown) then FShown.Children.Count else 0;
end;

function TTreeNode.GetDropTarget: Boolean;
begin
  Result := GetTreeView.DropTarget = Self;
end;

procedure TTreeNode.SetDropTarget(AValue: Boolean);
begin
  if AValue then
    GetTreeView.DropTarget := Self
  else if GetDropTarget then
    GetTreeView.DropTarget := nil;
end;

function TTreeNode.GetExpanded: Boolean;
begin
  Result := Assigned(FShown) and FShown.Expanded;
end;

procedure TTreeNode.SetExpanded(AValue: Boolean);
begin
  if AValue then
    Expand(False)
  else
    Collapse(False);
end;

function TTreeNode.GetFocused: Boolean;
begin
  Result := GetTreeView.Selected = Self;
end;

procedure TTreeNode.SetFocused(AValue: Boolean);
begin
  SetSelected(AValue);
end;

function TTreeNode.GetHasChildren: Boolean;
begin
  Result := FHasButton or (GetCount > 0);
end;

procedure TTreeNode.SetHasChildren(AValue: Boolean);
begin
  FHasButton := AValue;
  GetTreeView.Invalidate;
end;

function TTreeNode.GetIndex: Integer;
begin
  Result := if Assigned(FShown) then FShown.Index else -1;
end;

function TTreeNode.GetIsVisible: Boolean;
begin
  Result := False;
  var Above := GetParent;
  while Assigned(Above) do
  begin
    if not Above.Expanded then
      Exit;
    Above := Above.Parent;
  end;
  var Place := DisplayRect(False);
  Result := not Place.IsEmpty and (Place.Bottom > 0) and (Place.Top < GetTreeView.ClientHeight);
end;

function TTreeNode.GetItem(AIndex: Integer): TTreeNode;
begin
  Result := NodeOf(FShown.Children[AIndex]);
end;

{ what a TVM_ message names a node by }
function TTreeNode.GetItemId: Pointer;
begin
  Result := FShown;
end;

function TTreeNode.GetLevel: Integer;
begin
  Result := if Assigned(FShown) then FShown.Depth else 0;
end;

function TTreeNode.GetParent: TTreeNode;
begin
  Result := if Assigned(FShown) then NodeOf(FShown.Parent) else nil;
end;

function TTreeNode.GetSelected: Boolean;
begin
  var Tree := GetTreeView;
  Result := if Tree.MultiSelect and Assigned(FShown) then FShown.Selected else Tree.Selected = Self;
end;

procedure TTreeNode.SetSelected(AValue: Boolean);
begin
  var Tree := GetTreeView;
  if AValue then
    Tree.Selected := Self
  else if Tree.MultiSelect and Assigned(FShown) then
  begin
    FShown.Selected := False;
    Tree.Invalidate;
  end
  else if Tree.Selected = Self then
    Tree.Selected := nil;
end;

function TTreeNode.AlphaSort(ARecurse: Boolean): Boolean;
begin
  var Tree := GetTreeView;
  Tree.SortList(FShown.Children,
    function(const AFirst, ASecond: TTreeNode): Integer
    begin
      Result := Tree.CompareTexts(AFirst, ASecond);
    end, ARecurse);
  Result := True;
end;

function TTreeNode.CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean): Boolean;
begin
  if not Assigned(ASort) then
    Exit(AlphaSort(ARecurse));
  GetTreeView.SortList(FShown.Children,
    function(const AFirst, ASecond: TTreeNode): Integer
    begin
      Result := ASort(LPARAM(AFirst), LPARAM(ASecond), AData);
    end, ARecurse);
  Result := True;
end;

procedure TTreeNode.Expand(ARecurse: Boolean);
begin
  if FShown = nil then
    Exit;
  var Tree := GetTreeView;
  if not FShown.Expanded and GetHasChildren and Tree.CanExpand(Self) and (GetCount > 0) then
  begin
    FShown.Expanded := True;
    ShowIcon;
    Tree.NodesChanged;
    Tree.Expand(Self);
  end;
  if ARecurse then
    for var I := 0 to GetCount - 1 do
      GetItem(I).Expand(True);
end;

procedure TTreeNode.Collapse(ARecurse: Boolean);
begin
  if FShown = nil then
    Exit;
  var Tree := GetTreeView;
  if ARecurse then
    for var I := 0 to GetCount - 1 do
      GetItem(I).Collapse(True);
  if FShown.Expanded and Tree.CanCollapse(Self) then
  begin
    { a hidden node is not the selected one: the one that hides it is }
    if Assigned(Tree.FSelected) and Tree.FSelected.HasAsParent(Self) then
      Tree.Choose(Self);
    FShown.Expanded := False;
    ShowIcon;
    Tree.NodesChanged;
    Tree.Collapse(Self);
  end;
end;

procedure TTreeNode.Delete;
begin
  if not FDeleting then
    Free;
end;

procedure TTreeNode.DeleteChildren;
begin
  FHasButton := False;
  while GetCount > 0 do
    GetItem(GetCount - 1).Free;
end;

function TTreeNode.DisplayRect(ATextOnly: Boolean): TRect;
begin
  var Tree := GetTreeView;
  Tree.Settle;
  if (FShown = nil) or (Tree.FlatNodes.IndexOf(FShown) < 0) then
    Exit(TRect.Empty);
  Result := Tree.NodeRect(FShown);
  if ATextOnly then
  begin
    Result.Left := Tree.NodeTextLeft(FShown);
    var Pen := Tree.Canvas;
    Pen.Font.Assign(Tree.Font);
    Result.Right := Result.Left + Pen.TextWidth(FText) + 4;
  end;
end;

function TTreeNode.EditText: Boolean;
begin
  var Tree := GetTreeView;
  if not Tree.AllowNodeEdit or not Tree.CanEdit(Self) then
    Exit(False);
  MakeVisible;
  Tree.Settle;
  Tree.BeginNodeEdit(FShown);
  Result := Tree.IsEditing;
end;

procedure TTreeNode.EndEdit(ACancel: Boolean);
begin
  GetTreeView.EndNodeEdit(not ACancel);
end;

function TTreeNode.GetFirstChild: TTreeNode;
begin
  Result := if GetCount > 0 then GetItem(0) else nil;
end;

function TTreeNode.GetLastChild: TTreeNode;
begin
  Result := if GetCount > 0 then GetItem(GetCount - 1) else nil;
end;

function TTreeNode.GetNext: TTreeNode;
begin
  FOwner.Renew;
  Result := if FAbsolute + 1 < FOwner.FAll.Count then FOwner.FAll[FAbsolute + 1] else nil;
end;

function TTreeNode.GetPrev: TTreeNode;
begin
  FOwner.Renew;
  Result := if FAbsolute > 0 then FOwner.FAll[FAbsolute - 1] else nil;
end;

function TTreeNode.GetNextChild(AValue: TTreeNode): TTreeNode;
begin
  Result := if Assigned(AValue) then AValue.GetNextSibling else nil;
end;

function TTreeNode.GetPrevChild(AValue: TTreeNode): TTreeNode;
begin
  Result := if Assigned(AValue) then AValue.GetPrevSibling else nil;
end;

function TTreeNode.GetNextSibling: TTreeNode;
begin
  if FShown = nil then
    Exit(nil);
  var At := FShown.Index + 1;
  Result := if At < Siblings.Count then NodeOf(Siblings[At]) else nil;
end;

function TTreeNode.GetPrevSibling: TTreeNode;
begin
  if FShown = nil then
    Exit(nil);
  var At := FShown.Index - 1;
  Result := if At >= 0 then NodeOf(Siblings[At]) else nil;
end;

function TTreeNode.GetNextVisible: TTreeNode;
begin
  var Tree := GetTreeView;
  Tree.Settle;
  var At := Tree.FlatNodes.IndexOf(FShown);
  Result := if (At >= 0) and (At + 1 < Tree.FlatNodes.Count) then NodeOf(Tree.FlatNodes[At + 1]) else nil;
end;

function TTreeNode.GetPrevVisible: TTreeNode;
begin
  var Tree := GetTreeView;
  Tree.Settle;
  var At := Tree.FlatNodes.IndexOf(FShown);
  Result := if At > 0 then NodeOf(Tree.FlatNodes[At - 1]) else nil;
end;

function TTreeNode.HasAsParent(AValue: TTreeNode): Boolean;
begin
  var Above := GetParent;
  while Assigned(Above) and (Above <> AValue) do
    Above := Above.Parent;
  Result := Assigned(Above);
end;

function TTreeNode.IndexOf(AValue: TTreeNode): Integer;
begin
  Result := if Assigned(AValue) and (AValue.Parent = Self) then AValue.Index else -1;
end;

function TTreeNode.IsFirstNode: Boolean;
begin
  Result := GetAbsoluteIndex = 0;
end;

procedure TTreeNode.MakeVisible;
begin
  var Above := GetParent;
  while Assigned(Above) do
  begin
    Above.Expand(False);
    Above := Above.Parent;
  end;
  var Tree := GetTreeView;
  Tree.Settle;
  Tree.EnsureVisible(Tree.FlatNodes.IndexOf(FShown));
end;

procedure TTreeNode.MoveTo(ADestination: TTreeNode; AMode: TNodeAttachMode);
begin
  if (FShown = nil) or (ADestination = Self) or (Assigned(ADestination) and ADestination.HasAsParent(Self)) then
    Exit;
  var Tree := GetTreeView;
  Tree.EndNodeEdit(False);
  Inc(Tree.FMutating);
  try
    var List := if ADestination = nil then Tree.RootNodes else if AMode in [naAddChild, naAddChildFirst] then ADestination.FShown.Children else ADestination.Siblings;
    FShown.Collection := List;
    if AMode in [naAddFirst, naAddChildFirst] then
      FShown.Index := 0
    else if (AMode = naInsert) and Assigned(ADestination) then
    begin
      { out of the way first: it may have stood before it }
      FShown.Index := List.Count - 1;
      FShown.Index := ADestination.FShown.Index;
    end
    else
      FShown.Index := List.Count - 1;
  finally
    Dec(Tree.FMutating);
  end;
  Tree.NodesChanged;
end;

{ ---- TTreeNodes ---- }

function TTreeNodes.TEnumerator.GetCurrent: TTreeNode;
begin
  Result := FNodes[FAt];
end;

function TTreeNodes.TEnumerator.MoveNext: Boolean;
begin
  Inc(FAt);
  Result := FAt < FNodes.Count;
end;

constructor TTreeNodes.Create(AOwner: TDelphiTreeView);
begin
  inherited Create;
  FOwner := AOwner;
  FAll := TList<TTreeNode>.Create;
end;

destructor TTreeNodes.Destroy;
begin
  FreeAndNil(FAll);
  inherited;
end;

{ the list of all nodes, when some have come, gone or moved }
procedure TTreeNodes.Renew;

  procedure Take(AList: Vcl.TreeView.TTreeNodes);
  begin
    for var I := 0 to AList.Count - 1 do
    begin
      var Node := NodeOf(AList[I]);
      Node.FAbsolute := FAll.Count;
      FAll.Add(Node);
      Take(AList[I].Children);
    end;
  end;

begin
  if not FIsAllStale then
    Exit;
  FAll.Clear;
  Take(FOwner.RootNodes);
  FIsAllStale := False;
end;

procedure TTreeNodes.Moved;
begin
  FIsAllStale := True;
end;

function TTreeNodes.GetCount: Integer;
begin
  Renew;
  Result := FAll.Count;
end;

function TTreeNodes.GetItem(AIndex: Integer): TTreeNode;
begin
  Renew;
  if (AIndex < 0) or (AIndex >= FAll.Count) then
    raise EListError.CreateFmt('no node %d in the tree', [AIndex]);
  Result := FAll[AIndex];
end;

procedure TTreeNodes.SetItem(AIndex: Integer; AValue: TTreeNode);
begin
  GetItem(AIndex).Assign(AValue);
end;

procedure TTreeNodes.Assign(ASource: TPersistent);

  procedure Copy(AFrom: Vcl.TreeView.TTreeNodes; AParent: TTreeNode);
  begin
    for var I := 0 to AFrom.Count - 1 do
    begin
      var Node := AddChild(AParent, '');
      Node.Assign(NodeOf(AFrom[I]));
      Copy(AFrom[I].Children, Node);
    end;
  end;

begin
  if ASource is TTreeNodes then
  begin
    if ASource = Self then
      Exit;
    Clear;
    Copy(TTreeNodes(ASource).FOwner.RootNodes, nil);
  end
  else
    inherited;
end;

function TTreeNodes.AddNode(ANode, ARelative: TTreeNode; const AText: string; AData: Pointer; AMode: TNodeAttachMode): TTreeNode;
begin
  Result := if Assigned(ANode) then ANode else FOwner.CreateNode;
  var List := if ARelative = nil then FOwner.RootNodes else if AMode in [naAddChild, naAddChildFirst] then ARelative.FShown.Children else ARelative.Siblings;
  Inc(FOwner.FMutating);
  List.BeginUpdate;
  try
    Result.FShown := List.Add;
    Result.FShown.Data := Result;
    Result.FData := AData;
    Result.Text := AText;
    Result.ShowIcon;
    if AMode in [naAddFirst, naAddChildFirst] then
      Result.FShown.Index := 0
    else if (AMode = naInsert) and Assigned(ARelative) then
      Result.FShown.Index := ARelative.FShown.Index
    else if FOwner.SortType in [stText, stBoth] then
    begin
      { in its place among sorted ones: from the end, where most belong }
      var Place := List.Count - 1;
      while (Place > 0) and (FOwner.CompareTexts(NodeOf(List[Place - 1]), Result) > 0) do
        Dec(Place);
      Result.FShown.Index := Place;
    end;
  finally
    List.EndUpdate;
    Dec(FOwner.FMutating);
  end;
  FOwner.NodesChanged;
  FOwner.Added(Result);
end;

function TTreeNodes.Add(ASibling: TTreeNode; const AText: string): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, nil, naAdd);
end;

function TTreeNodes.AddFirst(ASibling: TTreeNode; const AText: string): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, nil, naAddFirst);
end;

function TTreeNodes.AddObject(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, AData, naAdd);
end;

function TTreeNodes.AddObjectFirst(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, AData, naAddFirst);
end;

function TTreeNodes.AddChild(AParent: TTreeNode; const AText: string): TTreeNode;
begin
  Result := AddNode(nil, AParent, AText, nil, naAddChild);
end;

function TTreeNodes.AddChildFirst(AParent: TTreeNode; const AText: string): TTreeNode;
begin
  Result := AddNode(nil, AParent, AText, nil, naAddChildFirst);
end;

function TTreeNodes.AddChildObject(AParent: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(nil, AParent, AText, AData, naAddChild);
end;

function TTreeNodes.AddChildObjectFirst(AParent: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(nil, AParent, AText, AData, naAddChildFirst);
end;

function TTreeNodes.Insert(ASibling: TTreeNode; const AText: string): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, nil, naInsert);
end;

function TTreeNodes.InsertObject(ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(nil, ASibling, AText, AData, naInsert);
end;

function TTreeNodes.InsertNode(ANode, ASibling: TTreeNode; const AText: string; AData: Pointer): TTreeNode;
begin
  Result := AddNode(ANode, ASibling, AText, AData, naInsert);
end;

function TTreeNodes.AlphaSort(ARecurse: Boolean): Boolean;
begin
  Result := FOwner.AlphaSort(ARecurse);
end;

function TTreeNodes.CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean): Boolean;
begin
  Result := FOwner.CustomSort(ASort, AData, ARecurse);
end;

procedure TTreeNodes.BeginUpdate;
begin
end;

procedure TTreeNodes.EndUpdate;
begin
end;

procedure TTreeNodes.Clear;
begin
  FOwner.RemoveAll;
end;

procedure TTreeNodes.Delete(ANode: TTreeNode);
begin
  if Assigned(ANode) then
    ANode.Delete;
end;

function TTreeNodes.GetEnumerator: TEnumerator;
begin
  Result.FNodes := Self;
  Result.FAt := -1;
end;

function TTreeNodes.GetFirstNode: TTreeNode;
begin
  Result := if FOwner.RootNodes.Count > 0 then NodeOf(FOwner.RootNodes[0]) else nil;
end;

function TTreeNodes.GetNode(AItemId: Pointer): TTreeNode;
begin
  Result := NodeOf(Vcl.TreeView.TTreeNode(AItemId));
end;

{ ---- TDelphiTreeView ---- }

constructor TDelphiTreeView.Create(AOwner: TComponent);
begin
  inherited;
  FItems := CreateNodes;
  FHideSelection := True;
  FShowRoot := True;
  FToolTips := True;
  { a click on the button opens a node, or two on its text; there is no movement a program has to wait for }
  ToggleOnNodeClick := False;
  AnimateCollapse := False;
  AllowNodeEdit := True;
  ShowTreeLines := True;
  { a picture only from Images }
  DefaultLeafIcon := '';
end;

destructor TDelphiTreeView.Destroy;
begin
  if Assigned(FItems) then
    RemoveAll;
  inherited;
  FreeAndNil(FItems);
  FreeAndNil(FCanvas);
end;

function TDelphiTreeView.CreateNodes: TTreeNodes;
begin
  Result := TTreeNodes.Create(Self);
end;

function TDelphiTreeView.CreateNode: TTreeNode;
begin
  var Kind: TTreeNodeClass := TTreeNode;
  if Assigned(FOnCreateNodeClass) then
    FOnCreateNodeClass(Self, Kind);
  Result := Kind.Create(FItems);
end;

{ ---- the rows ---- }

{ the rows are made again before they are needed next }
procedure TDelphiTreeView.NodesChanged;
begin
  FIsStale := True;
  FItems.Moved;
  Invalidate;
end;

procedure TDelphiTreeView.Settle;
begin
  if FIsStale and (FMutating = 0) then
    BuildFlatList;
end;

procedure TDelphiTreeView.BuildFlatList;
begin
  { the platform's own constructor }
  if FItems = nil then
  begin
    inherited;
    Exit;
  end;
  if FMutating > 0 then
  begin
    { no row for a node that may be gone }
    FlatNodes.Clear;
    FIsStale := True;
    Exit;
  end;
  FIsStale := False;
  inherited;
  ShowRow;
end;

{ the platform knows the selected row, not the node }
procedure TDelphiTreeView.ShowRow;
begin
  var Row := if Assigned(FSelected) and Assigned(FSelected.FShown) then FlatNodes.IndexOf(FSelected.FShown) else -1;
  if inherited SelectedIndex <> Row then
    inherited SelectedIndex := Row;
end;

{ ---- the selected node ---- }

procedure TDelphiTreeView.Choose(ANode: TTreeNode);
begin
  if ANode = FSelected then
    Exit;
  var Before := FSelected;
  FSelected := ANode;
  if Assigned(Before) then
    Before.ShowIcon;
  if Assigned(ANode) then
  begin
    ANode.ShowIcon;
    ANode.MakeVisible;
  end;
  Settle;
  if MultiSelect then
  begin
    inherited ClearSelection;
    if Assigned(ANode) then
      ANode.FShown.Selected := True;
  end;
  ShowRow;
  Invalidate;
  Change(ANode);
end;

procedure TDelphiTreeView.SetSelected(AValue: TTreeNode);
begin
  if (AValue <> FSelected) and CanChange(AValue) then
    Choose(AValue)
  else if Assigned(AValue) and (AValue = FSelected) then
    AValue.MakeVisible;
end;

procedure TDelphiTreeView.SelectNode(ANode: TTreeNode);
begin
  SetSelected(ANode);
end;

{ a row pressed: OnChanging is asked before the row is the selected one }
procedure TDelphiTreeView.UpdateSelectionFromInput(AIndex: Integer; AShift: TShiftState);
begin
  if FLeavesSelection then
    Exit;
  if (AIndex >= 0) and (AIndex < FlatNodes.Count) then
  begin
    var Node := NodeOf(FlatNodes[AIndex]);
    if Node <> FSelected then
    begin
      if not CanChange(Node) then
        Exit;
      if FlatNodes.IndexOf(Node.FShown) <> AIndex then
        Exit;
      var Before := FSelected;
      FSelected := Node;
      FChosen := Node;
      if Assigned(Before) then
        Before.ShowIcon;
      Node.ShowIcon;
    end;
  end;
  inherited;
end;

{ the platform tells of a row its user chose, by mouse or key }
procedure TDelphiTreeView.DoNodeSelect(ANode: Vcl.TreeView.TTreeNode);
begin
  var Node := NodeOf(ANode);
  var IsAsked := Assigned(FChosen) and (FChosen = Node);
  FChosen := nil;
  if IsAsked then
    Change(Node)
  else if Node <> FSelected then
    if CanChange(Node) then
      Choose(Node)
    else
      ShowRow;
  inherited;
end;

function TDelphiTreeView.CanChange(ANode: TTreeNode): Boolean;
begin
  Result := True;
  if Assigned(FOnChanging) then
    FOnChanging(Self, ANode, Result);
end;

procedure TDelphiTreeView.Change(ANode: TTreeNode);
begin
  if Assigned(FOnChange) then
    FOnChange(Self, ANode);
  if FAutoExpand and Assigned(FSelected) and (FSelected = ANode) then
    ANode.Expand(False);
end;

procedure TDelphiTreeView.ClearSelection(AKeepPrimary: Boolean);
begin
  if AKeepPrimary then
  begin
    inherited ClearSelection;
    if Assigned(FSelected) then
      FSelected.FShown.Selected := True;
  end
  else
  begin
    inherited ClearSelection;
    Selected := nil;
  end;
end;

function TDelphiTreeView.GetSelectionCount: Cardinal;
begin
  Result := if MultiSelect then Length(SelectedNodes) else if Assigned(FSelected) then 1 else 0;
end;

function TDelphiTreeView.GetSelection(AIndex: Integer): TTreeNode;
begin
  Result := if MultiSelect then NodeOf(SelectedNodes[AIndex]) else if AIndex = 0 then FSelected else nil;
end;

{ ---- open and closed ---- }

{ by mouse or key: it is open already when the platform tells }
procedure TDelphiTreeView.DoNodeExpand(ANode: Vcl.TreeView.TTreeNode);
begin
  var Node := NodeOf(ANode);
  if not CanExpand(Node) or (Node.Count = 0) then
  begin
    ANode.Expanded := False;
    Exit;
  end;
  Node.ShowIcon;
  Expand(Node);
  inherited;
end;

procedure TDelphiTreeView.DoNodeCollapse(ANode: Vcl.TreeView.TTreeNode);
begin
  var Node := NodeOf(ANode);
  if not CanCollapse(Node) then
  begin
    ANode.Expanded := True;
    Exit;
  end;
  if Assigned(FSelected) and FSelected.HasAsParent(Node) then
    Choose(Node);
  Node.ShowIcon;
  Collapse(Node);
  inherited;
end;

function TDelphiTreeView.CanExpand(ANode: TTreeNode): Boolean;
begin
  Result := True;
  if Assigned(FOnExpanding) then
    FOnExpanding(Self, ANode, Result);
end;

function TDelphiTreeView.CanCollapse(ANode: TTreeNode): Boolean;
begin
  Result := True;
  if Assigned(FOnCollapsing) then
    FOnCollapsing(Self, ANode, Result);
end;

procedure TDelphiTreeView.Expand(ANode: TTreeNode);
begin
  if Assigned(FOnExpanded) then
    FOnExpanded(Self, ANode);
end;

procedure TDelphiTreeView.Collapse(ANode: TTreeNode);
begin
  if Assigned(FOnCollapsed) then
    FOnCollapsed(Self, ANode);
end;

procedure TDelphiTreeView.FullExpand;
begin
  for var I := 0 to RootNodes.Count - 1 do
    NodeOf(RootNodes[I]).Expand(True);
end;

procedure TDelphiTreeView.FullCollapse;
begin
  for var I := 0 to RootNodes.Count - 1 do
    NodeOf(RootNodes[I]).Collapse(True);
end;

function TDelphiTreeView.GetNodeHasChildren(ANode: Vcl.TreeView.TTreeNode): Boolean;
begin
  var Node := NodeOf(ANode);
  Result := if Assigned(Node) then Node.HasChildren else inherited GetNodeHasChildren(ANode);
end;

{ ---- nodes come and go ---- }

procedure TDelphiTreeView.Added(ANode: TTreeNode);
begin
  if Assigned(FOnAddition) then
    FOnAddition(Self, ANode);
end;

procedure TDelphiTreeView.Delete(ANode: TTreeNode);
begin
  if Assigned(FOnDeletion) then
    FOnDeletion(Self, ANode);
end;

{ ANode is being freed: those under it go first }
procedure TDelphiTreeView.Remove(ANode: TTreeNode);
begin
  ANode.FDeleting := True;
  EndNodeEdit(False);
  var Next: TTreeNode := nil;
  var IsSelected := Assigned(FSelected) and ((FSelected = ANode) or FSelected.HasAsParent(ANode));
  if IsSelected then
  begin
    Next := ANode.GetNextSibling;
    if Next = nil then
      Next := ANode.GetPrevSibling;
    if Next = nil then
      Next := ANode.Parent;
    { not Change: the tree is told once the node is gone }
    FSelected := nil;
  end;
  while ANode.Count > 0 do
    ANode[ANode.Count - 1].Free;
  Delete(ANode);

  if FDropTarget = ANode then
    FDropTarget := nil;
  if FChosen = ANode then
    FChosen := nil;
  Inc(FMutating);
  try
    var Shown := ANode.FShown;
    var Above := ANode.Parent;
    ANode.FShown := nil;
    Shown.Free;
    if Assigned(Above) and (Above.Count = 0) then
    begin
      Above.FHasButton := False;
      Above.FShown.Expanded := False;
      Above.ShowIcon;
    end;
    FlatNodes.Clear;
  finally
    Dec(FMutating);
  end;
  NodesChanged;
  if IsSelected and (FSelected = nil) and Assigned(Next) and not Next.FDeleting and not (csDestroying in ComponentState) then
    Choose(Next);
end;

procedure TDelphiTreeView.RemoveAll;
begin
  EndNodeEdit(False);
  FSelected := nil;
  FDropTarget := nil;
  FChosen := nil;
  FItems.Moved;
  FItems.Renew;
  var Gone := FItems.FAll.ToArray;
  for var I := High(Gone) downto 0 do
  begin
    Gone[I].FDeleting := True;
    Delete(Gone[I]);
  end;
  Inc(FMutating);
  try
    for var Node in Gone do
      Node.FShown := nil;
    inherited Clear;
  finally
    Dec(FMutating);
  end;
  for var Node in Gone do
    Node.Free;
  NodesChanged;
end;

procedure TDelphiTreeView.Clear;
begin
  RemoveAll;
end;

procedure TDelphiTreeView.SetItems(AValue: TTreeNodes);
begin
  FItems.Assign(AValue);
end;

{ ---- order ---- }

function TDelphiTreeView.CompareTexts(AFirst, ASecond: TTreeNode): Integer;
begin
  Result := 0;
  if Assigned(FOnCompare) then
    FOnCompare(Self, AFirst, ASecond, 0, Result)
  else
    Result := AnsiCompareText(AFirst.Text, ASecond.Text);
end;

procedure TDelphiTreeView.SortList(AList: Vcl.TreeView.TTreeNodes; const ACompare: TComparison<TTreeNode>; ARecurse: Boolean);
begin
  var Sorted: TArray<TTreeNode>;
  SetLength(Sorted, AList.Count);
  for var I := 0 to AList.Count - 1 do
  begin
    Sorted[I] := NodeOf(AList[I]);
    Sorted[I].FAbsolute := I;
  end;
  { equal ones stay as they were }
  TArray.Sort<TTreeNode>(Sorted, TComparer<TTreeNode>.Construct(
    function(const AFirst, ASecond: TTreeNode): Integer
    begin
      Result := if AFirst = ASecond then 0 else ACompare(AFirst, ASecond);
      if Result = 0 then
        Result := AFirst.FAbsolute - ASecond.FAbsolute;
    end));
  EndNodeEdit(False);
  Inc(FMutating);
  AList.BeginUpdate;
  try
    for var I := 0 to High(Sorted) do
      if AList[I] <> Sorted[I].FShown then
        Sorted[I].FShown.Index := I;
  finally
    AList.EndUpdate;
    Dec(FMutating);
  end;
  NodesChanged;
  if ARecurse then
    for var Node in Sorted do
      SortList(Node.FShown.Children, ACompare, True);
end;

function TDelphiTreeView.AlphaSort(ARecurse: Boolean): Boolean;
begin
  SortList(RootNodes,
    function(const AFirst, ASecond: TTreeNode): Integer
    begin
      Result := CompareTexts(AFirst, ASecond);
    end, ARecurse);
  Result := True;
end;

function TDelphiTreeView.CustomSort(ASort: TTVCompare; AData: LPARAM; ARecurse: Boolean): Boolean;
begin
  if not Assigned(ASort) then
    Exit(AlphaSort(ARecurse));
  SortList(RootNodes,
    function(const AFirst, ASecond: TTreeNode): Integer
    begin
      Result := ASort(LPARAM(AFirst), LPARAM(ASecond), AData);
    end, ARecurse);
  Result := True;
end;

procedure TDelphiTreeView.SetSortType(AValue: TSortType);
begin
  FSortType := AValue;
  if AValue in [stText, stBoth] then
    AlphaSort(True);
end;

{ ---- the names ---- }

function TDelphiTreeView.CanEdit(ANode: TTreeNode): Boolean;
begin
  Result := True;
  if Assigned(FOnEditing) then
    FOnEditing(Self, ANode, Result);
end;

{ OnEdited sees the old text in the node, and may change the new one }
procedure TDelphiTreeView.DoNodeEditEnd(ANode: Vcl.TreeView.TTreeNode; AAccepted: Boolean);
begin
  inherited;
  var Node := NodeOf(ANode);
  if not AAccepted or (Node = nil) then
    Exit;
  var Written := ANode.Text;
  if Assigned(FOnEdited) then
    FOnEdited(Self, Node, Written);
  Node.Text := Written;
end;

{ ---- mouse and keys ---- }

procedure TDelphiTreeView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  Settle;
  inherited KeyDown(AKey, AShift);
end;

procedure TDelphiTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  Settle;
  FChosen := nil;
  FLeavesSelection := (AButton = mbRight) and not FRightClickSelect;
  try
    inherited;
  finally
    FLeavesSelection := False;
  end;
  { with the right button the platform does not tell }
  if Assigned(FChosen) then
  begin
    var Node := FChosen;
    FChosen := nil;
    Change(Node);
  end;
end;

procedure TDelphiTreeView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  Settle;
  inherited;
end;

procedure TDelphiTreeView.DblClick;
begin
  Settle;
  inherited;
end;

function TDelphiTreeView.GetNodeAt(X, Y: Integer): TTreeNode;
begin
  Settle;
  Result := NodeOf(NodeAtPos(X, Y));
end;

function TDelphiTreeView.GetHitTestInfoAt(X, Y: Integer): THitTests;
begin
  if Y < 0 then
    Exit([htAbove]);
  if Y >= ClientHeight then
    Exit([htBelow]);
  if X < 0 then
    Exit([htToLeft]);
  if X >= ClientWidth then
    Exit([htToRight]);
  var Node := GetNodeAt(X, Y);
  if Node = nil then
    Exit([htNowhere]);
  var ButtonLeft, ButtonRight: Integer;
  var Place := Node.DisplayRect(True);
  if (X >= Place.Left) and (X < Place.Right) then
    Result := [htOnItem, htOnLabel]
  else if X >= Place.Right then
    Result := [htOnRight]
  else if ExpandGlyphBand(Node.FShown, ButtonLeft, ButtonRight) and (X >= ButtonLeft) and (X < ButtonRight) then
    Result := [htOnButton]
  else if X < TextLeftPx + Node.Level * NodeIndent - ScrollLeft then
    Result := [htOnIndent]
  else
    Result := [htOnItem, htOnIcon];
end;

function TDelphiTreeView.GetTopItem: TTreeNode;
begin
  Settle;
  Result := NodeOf(TopNode);
end;

procedure TDelphiTreeView.SetTopItem(AValue: TTreeNode);
begin
  if AValue = nil then
    Exit;
  AValue.MakeVisible;
  TopNode := AValue.FShown;
end;

procedure TDelphiTreeView.SetDropTarget(AValue: TTreeNode);
begin
  if FDropTarget = AValue then
    Exit;
  FDropTarget := AValue;
  Invalidate;
end;

{ ---- drawing ---- }

function TDelphiTreeView.GetCanvas: TCanvas;
begin
  if FCanvas = nil then
  begin
    FCanvas := TBitmap.Create;
    FCanvas.SetSize(1, 1);
    FCanvas.Canvas.Font.Assign(Font);
  end;
  Result := FCanvas.Canvas;
end;

procedure TDelphiTreeView.Paint;
begin
  Settle;
  inherited;
end;

procedure TDelphiTreeView.GetImageIndex(ANode: TTreeNode);
begin
  if Assigned(FOnGetImageIndex) then
    FOnGetImageIndex(Self, ANode);
end;

procedure TDelphiTreeView.GetSelectedIndex(ANode: TTreeNode);
begin
  if Assigned(FOnGetSelectedIndex) then
    FOnGetSelectedIndex(Self, ANode);
end;

function TDelphiTreeView.CustomDrawItem(ANode: TTreeNode; AState: TCustomDrawState; AStage: TCustomDrawStage; var APaintImages: Boolean): Boolean;
begin
  Result := True;
  if (AStage = cdPrePaint) and Assigned(FOnCustomDrawItem) then
    FOnCustomDrawItem(Self, ANode, AState, Result);
  if Assigned(FOnAdvancedCustomDrawItem) then
    FOnAdvancedCustomDrawItem(Self, ANode, AState, AStage, APaintImages, Result);
end;

function TDelphiTreeView.NodeTextColor(ANode: Vcl.TreeView.TTreeNode; ASelected, AHover: Boolean): TColor;
begin
  var Node := NodeOf(ANode);
  if FHasItemColor then
    Result := FItemColor
  else if Assigned(Node) and (Node.FCut or not Node.FEnabled) then
    Result := clGrayText
  else
    Result := inherited NodeTextColor(ANode, ASelected, AHover);
end;

procedure TDelphiTreeView.PaintNode(AD2D: TD2DCanvas; ANode: Vcl.TreeView.TTreeNode; AIndex, AY, AH: Integer; ASelected, AHover: Boolean);
begin
  var Node := NodeOf(ANode);
  if Node = FSelected then
    GetSelectedIndex(Node)
  else
    GetImageIndex(Node);
  var IsMarked := ASelected and (Focused or not FHideSelection or IsEditing) or (Node = FDropTarget);
  FHasItemColor := False;
  if not Assigned(FOnCustomDrawItem) and not Assigned(FOnAdvancedCustomDrawItem) then
  begin
    inherited PaintNode(AD2D, ANode, AIndex, AY, AH, IsMarked, AHover);
    Exit;
  end;

  var State: TCustomDrawState := [];
  if ASelected then
    Include(State, cdsSelected);
  if ASelected and Focused then
    Include(State, cdsFocused);
  if AHover then
    Include(State, cdsHot);
  if Node = FDropTarget then
    Include(State, cdsDropHilited);
  { the program draws on a picture of the row, at the row's place in the tree }
  var Pen := Canvas;
  FCanvas.SetSize(ClientWidth, AH);
  SetViewportOrgEx(Pen.Handle, 0, -AY, nil);
  try
    var Plain := inherited NodeTextColor(ANode, ASelected, AHover);
    var Row := Rect(0, AY, ClientWidth, AY + AH);
    Pen.Font.Assign(Font);
    Pen.Font.Color := Plain;
    Pen.Brush.Style := bsSolid;
    var Ground := if (Color = clNone) or (Color = clDefault) then clWindow else Color;
    Pen.Brush.Color := Ground;
    Pen.FillRect(Row);
    var PaintsImages := True;
    if not CustomDrawItem(Node, State, cdPrePaint, PaintsImages) then
    begin
      AD2D.DrawBitmap(FCanvas, Row);
      Exit;
    end;
    { its colors and its bold letters are for the row as the tree draws it }
    if (Pen.Brush.Color <> Ground) and not IsMarked then
      AD2D.FillRect(Row, Pen.Brush.Color);
    FItemColor := Pen.Font.Color;
    FHasItemColor := FItemColor <> Plain;
    var IsBold := fsBold in Pen.Font.Style;
    if ANode.Bold <> IsBold then
      ANode.Bold := IsBold;
    inherited PaintNode(AD2D, ANode, AIndex, AY, AH, IsMarked, AHover);
  finally
    FHasItemColor := False;
    SetViewportOrgEx(Pen.Handle, 0, 0, nil);
  end;
end;

{ ---- properties under their other names ---- }

function TDelphiTreeView.GetIndent: Integer;
begin
  Result := NodeIndent;
end;

procedure TDelphiTreeView.SetIndent(AValue: Integer);
begin
  NodeIndent := AValue;
end;

function TDelphiTreeView.GetReadOnly: Boolean;
begin
  Result := not AllowNodeEdit;
end;

procedure TDelphiTreeView.SetReadOnly(AValue: Boolean);
begin
  AllowNodeEdit := not AValue;
end;

function TDelphiTreeView.GetShowButtons: Boolean;
begin
  Result := ShowExpandCollapse;
end;

procedure TDelphiTreeView.SetShowButtons(AValue: Boolean);
begin
  ShowExpandCollapse := AValue;
end;

function TDelphiTreeView.GetShowLines: Boolean;
begin
  Result := ShowTreeLines;
end;

procedure TDelphiTreeView.SetShowLines(AValue: Boolean);
begin
  ShowTreeLines := AValue;
end;

{ ---- files ---- }

{ Delphi's Items.NodeData in hexadecimal numbers: a version, how many nodes; a node is its size, four picture numbers,
  Data, how many children, Enabled (from version 3 on), the length of the text and the text, then its children }
procedure TDelphiTreeView.SetNodesText(const AValue: string);
var
  Bytes: TBytes;
  At: Integer;

  function Number: Integer;
  begin
    if At + 4 > Length(Bytes) then
      raise EReadError.Create('the nodes of the tree are cut off');
    Move(Bytes[At], Result, 4);
    Inc(At, 4);
  end;

  procedure Take(AParent: TTreeNode; ACount: Integer);
  begin
    var HeadSize := if Bytes[0] >= 3 then 30 else 25;
    for var I := 1 to ACount do
    begin
      var Size := Number;
      var Ends := At + Size;
      if (Size < HeadSize) or (Ends > Length(Bytes)) then
        raise EReadError.Create('the nodes of the tree are cut off');
      var Node := FItems.AddChild(AParent, '');
      Node.ImageIndex := Number;
      Node.SelectedIndex := Number;
      Node.StateIndex := Number;
      Node.OverlayIndex := Number;
      { an address of the program that wrote it }
      Inc(At, if Bytes[0] >= 3 then 8 else 4);
      var Children := Number;
      if Bytes[0] >= 3 then
      begin
        Node.Enabled := Bytes[At] <> 0;
        Inc(At);
      end;
      var Letters := Bytes[At];
      Inc(At);
      if At + Letters * 2 > Ends then
        raise EReadError.Create('the nodes of the tree are cut off');
      Node.Text := TEncoding.Unicode.GetString(Bytes, At, Letters * 2);
      At := Ends;
      Take(Node, Children);
    end;
  end;

begin
  SetLength(Bytes, Length(AValue) div 2);
  for var I := 0 to High(Bytes) do
    Bytes[I] := StrToInt('$' + Copy(AValue, I * 2 + 1, 2));
  RemoveAll;
  At := 1;
  if Length(Bytes) >= 5 then
    Take(nil, Number);
end;

procedure TDelphiTreeView.LoadFromFile(const AFileName: string);
begin
  LoadFromFile(AFileName, nil);
end;

procedure TDelphiTreeView.LoadFromFile(const AFileName: string; AEncoding: TEncoding);
begin
  var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  LoadFromStream(Stream, AEncoding);
end;

procedure TDelphiTreeView.LoadFromStream(AStream: TStream);
begin
  LoadFromStream(AStream, nil);
end;

procedure TDelphiTreeView.LoadFromStream(AStream: TStream; AEncoding: TEncoding);
begin
  var Lines := autofree TStringList.Create;
  Lines.LoadFromStream(AStream, AEncoding);
  FItems.Clear;
  var Last: TTreeNode := nil;
  for var I := 0 to Lines.Count - 1 do
  begin
    var Line := Lines[I];
    var Depth := 0;
    while (Depth < Length(Line)) and ((Line[Depth + 1] = #9) or (Line[Depth + 1] = ' ')) do
      Inc(Depth);
    var Above := Last;
    while Assigned(Above) and (Above.Level >= Depth) do
      Above := Above.Parent;
    Last := FItems.AddChild(Above, Copy(Line, Depth + 1, Length(Line)));
  end;
end;

procedure TDelphiTreeView.SaveToFile(const AFileName: string);
begin
  SaveToFile(AFileName, nil);
end;

procedure TDelphiTreeView.SaveToFile(const AFileName: string; AEncoding: TEncoding);
begin
  var Stream := autofree TFileStream.Create(AFileName, fmCreate);
  SaveToStream(Stream, AEncoding);
end;

procedure TDelphiTreeView.SaveToStream(AStream: TStream);
begin
  SaveToStream(AStream, nil);
end;

procedure TDelphiTreeView.SaveToStream(AStream: TStream; AEncoding: TEncoding);
begin
  var Lines := autofree TStringList.Create;
  for var Node in FItems do
    Lines.Add(StringOfChar(#9, Node.Level) + Node.Text);
  if Assigned(AEncoding) then
    Lines.SaveToStream(AStream, AEncoding)
  else
    Lines.SaveToStream(AStream);
end;

end.
