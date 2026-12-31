/// <summary>
///   Tree panel with a toolbar — a set of <c>TToolBar</c> + <c>TTreeView</c>.
/// </summary>
/// <remarks>
///   A place with just a tree is rare. Usually a row of buttons such as expand all, collapse all and sort sits above
///   or below it, and with many items a filter box is needed. Assembling the three by hand each time makes margins,
///   order and height differ slightly from place to place.
///
///   Warning: the filter box is not made here. <see cref="TTreeView"/> already holds
///   <c>FilterText</c>, <c>ApplyFilter</c>, <c>MatchesFilter</c> and a search box.
///   <see cref="ShowFilter"/> is just the switch that turns it on; to change the rule of what stays,
///   override <c>MatchesFilter</c> in the tree.
///
///   Warning: the toolbar is created first — the constructor sets <c>alTop</c>/<c>alBottom</c>, so the
///   <c>alClient</c> tree created afterwards takes the remaining space. Reversing the order makes the tree eat the
///   toolbar's space too.
/// </remarks>
unit Vcl.TreePanel;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.Panel,
  Vcl.Bar,
  Vcl.TreeView;
{$ENDREGION}

type
  /// <summary>Whether the toolbar goes above or below the tree.</summary>
  TTreePanelBarPosition = (
    tbpTop,
    tbpBottom
  );

  /// <summary>Panel bundling a toolbar + tree as one set.</summary>
  [ComponentPlatforms(pfidWindows)]
  TTreePanel = class(TPanel)
  private
    FBar: TToolBar;
    FBarPosition: TTreePanelBarPosition;
    FTree: TTreeView;
    function  GetShowFilter: Boolean;
    function  GetShowToolBar: Boolean;
    procedure SetBarPosition(AValue: TTreePanelBarPosition);
    procedure SetShowFilter(AValue: Boolean);
    procedure SetShowToolBar(AValue: Boolean);
  protected
    /// <summary>Creates the tree to hold. To change filtering rules and the like, derive and give back a derived tree
/// here.</summary>
    /// <remarks>Warning: things open as virtual methods, such as <c>MatchesFilter</c>, have no events, so there has
    ///   to be a way to put a derived tree on. Called only once, in the constructor.</remarks>
    function  CreateTreeControl: TTreeView; virtual;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>The mounted toolbar. Fill it with buttons using <c>AddButton</c>, <c>AddToggle</c> and
/// <c>AddDropdown</c>.</summary>
    property ToolBar: TToolBar read FBar;
    /// <summary>Tree held by the panel. Nodes, events and filter rules are all handled through it.</summary>
    property Tree: TTreeView read FTree;
  published
    /// <summary>Whether the toolbar goes above the tree (default) or below it.</summary>
    property BarPosition: TTreePanelBarPosition read FBarPosition write SetBarPosition default tbpTop;
    /// <summary>Shows a filter box above the tree (the same as <c>TTreeView.ShowSearch</c>).</summary>
    property ShowFilter: Boolean read GetShowFilter write SetShowFilter default False;
    /// <summary>Shows the toolbar. When off, the tree takes the whole panel.</summary>
    property ShowToolBar: Boolean read GetShowToolBar write SetShowToolBar default True;
  end;

implementation

{$REGION 'TTreePanel'}

constructor TTreePanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FBarPosition := tbpTop;

  { 주의: 도구 막대를 <b>먼저</b> — alTop 을 차지한 뒤에 트리가 남은 자리를 채운다. }
  FBar := TToolBar.Create(Self);
  FBar.Parent := Self;
  FBar.Align := alTop;

  FTree := CreateTreeControl;
  FTree.Parent := Self;
  FTree.Align := alClient;
end;

function TTreePanel.CreateTreeControl: TTreeView;
begin
  Result := TTreeView.Create(Self);
end;

function TTreePanel.GetShowFilter: Boolean;
begin
  Result := FTree.ShowSearch;
end;

function TTreePanel.GetShowToolBar: Boolean;
begin
  Result := FBar.Visible;
end;

procedure TTreePanel.SetBarPosition(AValue: TTreePanelBarPosition);
begin
  if FBarPosition = AValue then
  begin
    Exit;
  end;

  FBarPosition := AValue;

  if FBarPosition = tbpBottom then
  begin
    FBar.Align := alBottom;
  end
  else
  begin
    FBar.Align := alTop;
  end;
end;

procedure TTreePanel.SetShowFilter(AValue: Boolean);
begin
  FTree.ShowSearch := AValue;
end;

procedure TTreePanel.SetShowToolBar(AValue: Boolean);
begin
  FBar.Visible := AValue;
end;

{$ENDREGION}

end.
