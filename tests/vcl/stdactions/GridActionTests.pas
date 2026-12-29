/// <summary>The actions of the grids: TGrid, tree list, bands, vertical grid, pivot grid, spreadsheet.</summary>
unit GridActionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  System.Pivot.Types,
  Data.Sheet.Types,
  Data.Sheet.Book,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ActionList,
  Vcl.ActionTargets,
  Vcl.StdActns,
  Vcl.ExtActns,
  Vcl.Grid,
  Vcl.GridActions,
  Vcl.TreeList,
  Vcl.TreeListActions,
  Vcl.BandGrid,
  Vcl.BandGridActions,
  Vcl.VerticalGrid,
  Vcl.VerticalGridActions,
  Vcl.PivotGrid,
  Vcl.PivotActions,
  Vcl.Sheet,
  Vcl.SheetActions,
  Vcl.Forms;
{$ENDREGION}

type
  TGridActionTests = class(TTestCase)
  private
    FForm: TForm;
    FGrid: TGrid;
    FTree: TTreeList;
    FSheet: TSpreadsheet;
    FMoved: Integer;
    procedure NodeMoved(Sender: TObject; ANode: TTreeListNode);
    procedure Drilled(Sender: TObject; const ACell: TPivotCellRef; const ARows: TArray<Integer>);
    procedure Place(AControl: TWinControl);
    procedure OpenGrid;
    function GridCan(ACommand: TGridActionCommand): Boolean;
    function GridRun(ACommand: TGridActionCommand): Boolean;
    function ColumnOf(ACol: Integer): string;
    procedure OpenTree;
    function TreeRun(ACommand: TTreeListCommand): Boolean;
    function TreeText: string;
    procedure OpenSheet;
    function SheetRun(ACommand: TSheetCommand): Boolean;
    procedure Select(const AArea: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure Grid_Sorts;
    procedure Grid_ColumnsMoveHideFreeze;
    procedure Grid_Groups;
    procedure Grid_InsertsAtTheRow;
    procedure Grid_CopiesFromAbove;
    procedure Grid_MergesAndUnmerges;
    procedure Grid_Footer;
    procedure Grid_FindsNext;
    procedure Grid_ReadOnly_IsNotChanged;
    procedure Grid_CutNeedsAChosenGrid;
    procedure Tree_ExpandsAndChecks;
    procedure Tree_Moves;
    procedure Tree_AddsAndDeletes;
    procedure Tree_Records_AreNotMoved;
    procedure Band_CollapsesAndExpands;
    procedure Vertical_Commands;
    procedure Pivot_Commands;
    procedure Sheet_IsNoGrid;
    procedure Sheet_StandardActions;
    procedure Sheet_Commands;
    procedure Sheet_Sheets;
    procedure Sheet_ReadOnly;
  end;

implementation

type
  { as TDBTreeList: the nodes are records }
  TRecordTree = class(TTreeList)
  public
    function OwnsStructure: Boolean; override;
  end;

function TRecordTree.OwnsStructure: Boolean;
begin
  Result := False;
end;

procedure TGridActionTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'Grid_Sorts,Grid_ColumnsMoveHideFreeze,Grid_Groups,Grid_InsertsAtTheRow,' +
    'Grid_CopiesFromAbove,Grid_MergesAndUnmerges,Grid_Footer,Grid_FindsNext,Grid_ReadOnly_IsNotChanged,' +
    'Grid_CutNeedsAChosenGrid,Tree_ExpandsAndChecks,Tree_Moves,Tree_AddsAndDeletes,Tree_Records_AreNotMoved,' +
    'Band_CollapsesAndExpands,Vertical_Commands,Pivot_Commands,Sheet_IsNoGrid,Sheet_StandardActions,Sheet_Commands,' +
    'Sheet_Sheets,Sheet_ReadOnly') then
    inherited RunBare;
end;

procedure TGridActionTests.SetUp;
begin
  FMoved := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
end;

procedure TGridActionTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TGridActionTests.NodeMoved(Sender: TObject; ANode: TTreeListNode);
begin
  Inc(FMoved);
end;

procedure TGridActionTests.Drilled(Sender: TObject; const ACell: TPivotCellRef; const ARows: TArray<Integer>);
begin
  FMoved := Length(ARows);
end;

procedure TGridActionTests.Place(AControl: TWinControl);
begin
  AControl.Parent := FForm;
  AControl.SetBounds(0, 0, 600, 400);
  FForm.Show;
  SetActiveWindow(FForm.Handle);
end;

{ ---- TGrid ---- }

procedure TGridActionTests.OpenGrid;
begin
  FGrid := TGrid.Create(FForm);
  Place(FGrid);
  FGrid.SelectionMode := smRange;
  for var Title in ['a', 'b', 'c'] do
    FGrid.Columns.AddColumn(Title, 80);
  for var Row := 0 to 2 do
  begin
    FGrid.AddRow;
    for var Col := 0 to 2 do
      FGrid.Cells[Col, Row] := FGrid.Columns[Col].Title + IntToStr((Row * 2 + 1) mod 3);
  end;
  FGrid.Col := 0;
  FGrid.Row := 0;
  FGrid.SetFocus;
end;

function TGridActionTests.GridCan(ACommand: TGridActionCommand): Boolean;
begin
  var Action := TGridAction.Create(FForm);
  Action.Control := FGrid;
  Action.Command := ACommand;
  Action.UpdateTarget(FGrid);
  Result := Action.Enabled;
end;

function TGridActionTests.GridRun(ACommand: TGridActionCommand): Boolean;
begin
  var Action := TGridAction.Create(FForm);
  Action.Command := ACommand;
  Result := Action.Execute;
end;

function TGridActionTests.ColumnOf(ACol: Integer): string;
begin
  Result := '';
  for var Row := 0 to FGrid.RowCount - 1 do
    Result := Result + FGrid.Cells[ACol, FGrid.MapRow(Row)] + ' ';
  Result := Result.Trim;
end;

procedure TGridActionTests.Grid_Sorts;
begin
  OpenGrid;
  Chk.AreEqual('a1 a0 a2', ColumnOf(0));
  Chk.IsFalse(GridCan(gaClearSort));
  Chk.IsTrue(GridRun(gaSortAscending));
  Chk.AreEqual('a0 a1 a2', ColumnOf(0));
  Chk.IsTrue(GridRun(gaSortDescending));
  Chk.AreEqual('a2 a1 a0', ColumnOf(0));
  Chk.IsTrue(GridRun(gaClearSort));
  Chk.AreEqual('a1 a0 a2', ColumnOf(0));
end;

procedure TGridActionTests.Grid_ColumnsMoveHideFreeze;
begin
  OpenGrid;
  Chk.IsFalse(GridCan(gaMoveColumnLeft));
  Chk.IsTrue(GridRun(gaMoveColumnRight));
  Chk.AreEqual('b', FGrid.Columns[0].Title);
  Chk.AreEqual('a', FGrid.Columns[1].Title);
  Chk.AreEqual(1, FGrid.Col, 'the cell goes with its column');
  Chk.IsTrue(GridRun(gaFreezeColumns));
  Chk.AreEqual(2, FGrid.FixedCols);
  Chk.IsTrue(GridRun(gaFreezeColumns));
  Chk.AreEqual(0, FGrid.FixedCols);
  Chk.IsFalse(GridCan(gaShowAllColumns));
  Chk.IsTrue(GridRun(gaHideColumn));
  Chk.IsFalse(FGrid.Columns[1].Visible);
  Chk.AreEqual(2, FGrid.Col, 'the current cell is seen');
  Chk.IsTrue(GridRun(gaHideColumn));
  Chk.IsFalse(GridCan(gaHideColumn), 'the last one stays');
  Chk.IsTrue(GridRun(gaShowAllColumns));
  Chk.IsTrue(FGrid.Columns[1].Visible and FGrid.Columns[2].Visible);
end;

procedure TGridActionTests.Grid_Groups;
begin
  OpenGrid;
  Chk.IsFalse(GridCan(gaUngroupColumn));
  Chk.IsTrue(GridRun(gaGroupColumn));
  Chk.IsTrue(FGrid.IsGrouped);
  Chk.IsFalse(GridCan(gaInsertRow));
  Chk.IsTrue(GridRun(gaUngroupColumn));
  Chk.IsFalse(FGrid.IsGrouped);
end;

procedure TGridActionTests.Grid_InsertsAtTheRow;
begin
  OpenGrid;
  FGrid.Row := 1;
  Chk.IsTrue(GridRun(gaInsertRow));
  Chk.AreEqual(4, FGrid.RowCount);
  Chk.AreEqual('a1', FGrid.Cells[0, 0]);
  Chk.AreEqual('', FGrid.Cells[0, 1]);
  Chk.AreEqual('a0', FGrid.Cells[0, 2]);
end;

procedure TGridActionTests.Grid_CopiesFromAbove;
begin
  OpenGrid;
  Chk.IsFalse(GridCan(gaCopyFromAbove), 'nothing above');
  FGrid.Row := 1;
  Chk.IsTrue(GridRun(gaCopyFromAbove));
  Chk.AreEqual('a1', FGrid.Cells[0, 1]);
end;

procedure TGridActionTests.Grid_MergesAndUnmerges;
begin
  OpenGrid;
  Chk.IsFalse(GridCan(gaMergeCells), 'one cell');
  FGrid.SelectAll;
  Chk.IsTrue(GridRun(gaMergeCells));
  Chk.IsFalse(GridCan(gaMergeCells), 'merged already');
  Chk.IsTrue(GridRun(gaUnmergeCells));
  Chk.IsFalse(GridCan(gaUnmergeCells));
end;

procedure TGridActionTests.Grid_Footer;
begin
  OpenGrid;
  Chk.IsTrue(GridRun(gaFooterCount));
  Chk.IsTrue(FGrid.ShowFooter and (FGrid.Columns[0].FooterFunction = ffCount));
  Chk.IsTrue(GridRun(gaFooterNone));
  Chk.IsTrue(FGrid.Columns[0].FooterFunction = ffNone);
end;

procedure TGridActionTests.Grid_FindsNext;
begin
  OpenGrid;
  Chk.IsFalse(GridCan(gaFindNext), 'nothing to find');
  FGrid.FindText := 'a2';
  FGrid.Row := 0;
  Chk.IsTrue(GridRun(gaFindNext));
  Chk.AreEqual(2, FGrid.Row);
end;

procedure TGridActionTests.Grid_ReadOnly_IsNotChanged;
begin
  OpenGrid;
  FGrid.Row := 1;
  FGrid.Options := FGrid.Options + [goReadOnly];
  for var Command in [gaCut, gaInsertRow, gaCopyFromAbove, gaNewItemRow, gaClearCellStyle, gaDiscardChanges] do
    Chk.IsFalse(GridCan(Command), TGridAction.CommandCaption(Command));
end;

procedure TGridActionTests.Grid_CutNeedsAChosenGrid;
begin
  OpenGrid;
  var Action := TGridAction.Create(FForm);
  Action.Command := gaCut;
  Chk.IsTrue(Action.NeedsChosenTarget);
  Action.Command := gaDiscardChanges;
  Chk.IsTrue(Action.NeedsChosenTarget);
  Action.Command := gaSortAscending;
  Chk.IsFalse(Action.NeedsChosenTarget);
end;

{ ---- tree ---- }

procedure TGridActionTests.OpenTree;
begin
  if FTree = nil then
    FTree := TTreeList.Create(FForm);
  Place(FTree);
  FTree.AnimateCollapse := False;
  FTree.OnNodeMoved := NodeMoved;
  FTree.Columns.AddColumn('name', 200);
  var A := FTree.Nodes.Add(['a']);
  A.AddChild(['a1']);
  A.AddChild(['a2']);
  FTree.Nodes.Add(['b']);
  FTree.Nodes.Add(['c']);
  FTree.CollapseAll;
  FTree.Row := 0;
  FTree.SetFocus;
end;

function TGridActionTests.TreeRun(ACommand: TTreeListCommand): Boolean;
begin
  var Action := TTreeListAction.Create(FForm);
  Action.Command := ACommand;
  Action.Confirm := False;
  Result := Action.Execute;
end;

function TGridActionTests.TreeText: string;

  function Of_(ANode: TTreeListNode): string;
  begin
    Result := ANode.Cells[0];
    if ANode.HasChildren then
    begin
      Result := Result + '(';
      for var I := 0 to ANode.Children.Count - 1 do
        Result := Result + (if I = 0 then '' else ' ') + Of_(ANode.Children[I]);
      Result := Result + ')';
    end;
  end;

begin
  Result := '';
  for var I := 0 to FTree.Nodes.Roots.Count - 1 do
    Result := Result + (if I = 0 then '' else ' ') + Of_(FTree.Nodes.Roots[I]);
end;

procedure TGridActionTests.Tree_ExpandsAndChecks;
begin
  OpenTree;
  Chk.IsFalse(TreeRun(tlCollapse), 'closed already');
  Chk.IsTrue(TreeRun(tlExpand));
  Chk.IsTrue(FTree.Nodes.Roots[0].Expanded);
  Chk.IsTrue(TreeRun(tlCollapse));
  Chk.IsFalse(FTree.Nodes.Roots[0].Expanded);
  Chk.IsFalse(TreeRun(tlCheckAll), 'no check boxes');
  FTree.ShowCheckBoxes := True;
  Chk.IsTrue(TreeRun(tlCheckAll));
  Chk.IsTrue(FTree.Nodes.Roots[2].Checked);
  Chk.IsTrue(TreeRun(tlUncheckAll));
  Chk.IsFalse(FTree.Nodes.Roots[2].Checked);
end;

procedure TGridActionTests.Tree_Moves;
begin
  OpenTree;
  Chk.IsFalse(TreeRun(tlMoveUp));
  Chk.IsFalse(TreeRun(tlIndent));
  Chk.IsFalse(TreeRun(tlOutdent));
  Chk.IsTrue(TreeRun(tlMoveDown));
  Chk.AreEqual('b a(a1 a2) c', TreeText);
  Chk.AreEqual('a', FTree.Selected.Cells[0], 'the selection goes along');
  Chk.IsTrue(TreeRun(tlMoveUp));
  Chk.AreEqual('a(a1 a2) b c', TreeText);
  FTree.SelectNode(FTree.Nodes.Roots[1]);
  Chk.IsTrue(TreeRun(tlIndent));
  Chk.AreEqual('a(a1 a2 b) c', TreeText);
  Chk.AreEqual('b', FTree.Selected.Cells[0]);
  Chk.IsTrue(TreeRun(tlOutdent));
  Chk.AreEqual('a(a1 a2) b c', TreeText);
  Chk.AreEqual(4, FMoved, 'the program is told');
end;

procedure TGridActionTests.Tree_AddsAndDeletes;
begin
  OpenTree;
  Chk.IsTrue(TreeRun(tlAddChild));
  Chk.AreEqual('a(a1 a2 ) b c', TreeText);
  FTree.Selected.Cells[0] := 'a3';
  Chk.IsTrue(TreeRun(tlDeleteNode));
  Chk.AreEqual('a(a1 a2) b c', TreeText);
  Chk.AreEqual('a2', FTree.Selected.Cells[0], 'the one beside it');
  FTree.SelectNode(FTree.Nodes.Roots[0]);
  Chk.IsTrue(TreeRun(tlDeleteNode));
  Chk.AreEqual('b c', TreeText);
  FTree.Options := FTree.Options + [goReadOnly];
  Chk.IsFalse(TreeRun(tlDeleteNode));
end;

procedure TGridActionTests.Tree_Records_AreNotMoved;
begin
  FTree := TRecordTree.Create(FForm);
  OpenTree;
  for var Command := tlAddNode to tlOutdent do
    Chk.IsFalse(TreeRun(Command), TTreeListAction.CommandCaption(Command));
  Chk.IsTrue(TreeRun(tlExpand));
end;

{ ---- bands, vertical, pivot ---- }

procedure TGridActionTests.Band_CollapsesAndExpands;
begin
  var Grid := TBandGrid.Create(FForm);
  Place(Grid);
  for var I := 0 to 4 do
    Grid.Columns.AddColumn('c' + IntToStr(I), 60);
  Grid.Bands.AddBand('one');
  Grid.Bands.AddBand('two');
  for var I := 0 to 3 do
    Grid.ColumnBand[I] := I div 2;
  Grid.AddRow;
  Grid.Row := 0;
  Grid.Col := 0;
  Grid.SetFocus;
  var Run := function(ACommand: TBandGridCommand): Boolean
    begin
      var Action := TBandGridAction.Create(FForm);
      Action.Command := ACommand;
      Result := Action.Execute;
    end;
  Chk.IsFalse(Run(bnExpand));
  Chk.IsTrue(Run(bnCollapse));
  Chk.IsTrue(Grid.Bands[0].Collapsed and not Grid.Bands[1].Collapsed);
  Chk.IsTrue(Run(bnExpand));
  Chk.IsTrue(Run(bnCollapseAll));
  Chk.IsTrue(Grid.Bands[0].Collapsed and Grid.Bands[1].Collapsed);
  Chk.IsTrue(Run(bnExpandAll));
  Chk.IsFalse(Grid.Bands[0].Collapsed or Grid.Bands[1].Collapsed);
  Chk.IsFalse(Run(bnExpandAll));
end;

procedure TGridActionTests.Vertical_Commands;
begin
  var Grid := TVerticalGrid.Create(FForm);
  Place(Grid);
  Grid.ShowCategories := True;
  Grid.Rows.AddRow('name').Category := 'one';
  Grid.Rows.AddRow('price').Category := 'two';
  Grid.LayoutStyle := vlsMultiRecord;
  Grid.RecordCount := 3;
  Grid.Row := 0;
  Grid.SetFocus;
  var Run := function(ACommand: TVerticalGridCommand): Boolean
    begin
      var Action := TVerticalGridAction.Create(FForm);
      Action.Command := ACommand;
      Result := Action.Execute;
    end;
  Chk.IsFalse(Run(vgPriorRecord));
  Chk.IsTrue(Run(vgNextRecord));
  Chk.AreEqual(1, Grid.RecordIndex);
  Chk.IsTrue(Run(vgLastRecord));
  Chk.AreEqual(2, Grid.RecordIndex);
  Chk.IsFalse(Run(vgNextRecord));
  Chk.IsFalse(Run(vgExpandAll));
  Chk.IsTrue(Run(vgCollapseAll));
  Chk.IsTrue(Grid.IsCategoryCollapsed('one') and Grid.IsCategoryCollapsed('two'));
  Chk.IsTrue(Run(vgExpandAll));
  Grid.Row := 1;
  Chk.IsTrue(Run(vgCollapseCategory));
  Chk.IsTrue(Grid.IsCategoryCollapsed('two') and not Grid.IsCategoryCollapsed('one'));
  Chk.IsTrue(Run(vgShowCategories));
  Chk.IsFalse(Grid.ShowCategories);
end;

procedure TGridActionTests.Pivot_Commands;
begin
  var Grid := TPivotGrid.Create(FForm);
  Place(Grid);
  var Rows := TPivotArraySource.Create([PivotField('area', pfkText), PivotField('shop', pfkText), PivotField('year', pfkText),
    PivotField('price', pfkNumber)]);
  var Source: IPivotDataSource := Rows;
  Rows.AddRow(['n', 'x', '1', 10]);
  Rows.AddRow(['n', 'y', '2', 20]);
  Rows.AddRow(['s', 'z', '1', 30]);
  Grid.Source := Source;
  var Add := procedure(const AName: string; AArea: TPivotArea)
    begin
      var Field := Grid.Fields.Add;
      Field.FieldName := AName;
      Field.Area := AArea;
    end;
  Add('area', pvaRow);
  Add('shop', pvaRow);
  Add('year', pvaColumn);
  Add('price', pvaValue);
  Grid.Refresh;
  Grid.SetFocus;
  var Run := function(ACommand: TPivotCommand; AField: TPivotActionField): Boolean
    begin
      var Action := TPivotAction.Create(FForm);
      Action.Command := ACommand;
      Action.Field := AField;
      Result := Action.Execute;
    end;
  Chk.IsFalse(Run(pcSortDescending, pfRow), 'two row fields and no cell selected');
  Chk.IsTrue(Run(pcSortDescending, pfColumn), 'the only column field');
  Chk.IsTrue(Grid.Fields[2].SortKind = pskLabelDesc);
  Chk.IsTrue(Run(pcShowPercentOfTotal, pfRow));
  Chk.IsTrue(Grid.Fields[3].ShowAs = psPercentOfGrandTotal);
  Grid.SetSelectedCell(0, 0);
  Chk.IsTrue(Grid.SelectedField(pvaRow) <> nil);
  Chk.IsTrue(Run(pcSubtotalHidden, pfRow));
  Chk.IsFalse(Run(pcDrillThrough, pfRow), 'nobody listens');
  Grid.OnDrillThrough := Drilled;
  Grid.SetSelectedCell(1, 0);
  Chk.IsTrue(Run(pcDrillThrough, pfRow));
  Chk.IsTrue(FMoved > 0);
  var Lines := Grid.Engine.RowLineCount;
  Chk.IsTrue(Run(pcCollapseAll, pfRow));
  Chk.IsTrue(Grid.Engine.RowLineCount < Lines);
  Chk.IsTrue(Run(pcExpandAll, pfRow));
  Chk.IsTrue(Run(pcMoveToFilters, pfColumn));
  Chk.IsTrue(Grid.Fields[2].Area = pvaFilter);
  Chk.IsTrue(Run(pcRemoveField, pfValue));
  Chk.IsTrue(Grid.Fields[3].Area = pvaNone);
end;

{ ---- spreadsheet ---- }

procedure TGridActionTests.OpenSheet;
begin
  FSheet := TSpreadsheet.Create(FForm);
  Place(FSheet);
  FSheet.Sheet.Text[0, 0] := '1';
  FSheet.Sheet.Text[1, 0] := '3';
  FSheet.Sheet.Text[2, 0] := '2';
  FSheet.Grid.SetFocus;
end;

function TGridActionTests.SheetRun(ACommand: TSheetCommand): Boolean;
begin
  var Action := TSheetAction.Create(FForm);
  Action.Command := ACommand;
  Result := Action.Execute;
end;

procedure TGridActionTests.Select(const AArea: string);
begin
  Chk.IsTrue(FSheet.GoToPlace(AArea), AArea);
end;

{ its cells are the workbook's: the grid's commands would change something nobody sees }
procedure TGridActionTests.Sheet_IsNoGrid;
begin
  OpenSheet;
  for var Command in [gaDeleteRow, gaSortAscending, gaInsertRow, gaExportCsv] do
    Chk.IsFalse(GridRun(Command), TGridAction.CommandCaption(Command));
  Chk.AreEqual('1', FSheet.Sheet.Text[0, 0]);
end;

procedure TGridActionTests.Sheet_StandardActions;
begin
  OpenSheet;
  Select('A1:A2');
  var Bold := TFormatAction.Create(FForm);
  Bold.Command := fmBold;
  Chk.IsTrue(Bold.Execute);
  Chk.IsTrue(FSheet.Sheet.Style[1, 0].Bold);
  Bold.Update;
  Chk.IsTrue(Bold.Checked);
  Chk.IsTrue(Bold.Execute);
  Chk.IsFalse(FSheet.Sheet.Style[1, 0].Bold);
  var Edit := TEditAction.Create(FForm);
  Edit.Command := ecDelete;
  Chk.IsTrue(Edit.Execute);
  Chk.AreEqual('', FSheet.Sheet.Text[1, 0]);
  Chk.AreEqual('2', FSheet.Sheet.Text[2, 0]);
  Edit.Command := ecUndo;
  Chk.IsTrue(Edit.Execute);
  Chk.AreEqual('3', FSheet.Sheet.Text[1, 0]);
  Edit.Command := ecRedo;
  Chk.IsTrue(Edit.Execute);
  Chk.AreEqual('', FSheet.Sheet.Text[1, 0]);
  var View := TViewAction.Create(FForm);
  View.Command := vwZoomIn;
  Chk.IsTrue(View.Execute);
  Chk.AreEqual(110, FSheet.Zoom);
  View.Command := vwZoomOut;
  Chk.IsTrue(View.Execute);
  Chk.IsTrue(View.Execute);
  Chk.AreEqual(90, FSheet.Zoom);
  View.Command := vwZoomReset;
  Chk.IsTrue(View.Execute);
  Chk.AreEqual(100, FSheet.Zoom);
end;

procedure TGridActionTests.Sheet_Commands;
begin
  OpenSheet;
  Select('A1:A3');
  Chk.IsTrue(SheetRun(shSortDescending));
  Chk.AreEqual('3', FSheet.Sheet.Text[0, 0]);
  Chk.IsTrue(SheetRun(shFormatPercent));
  Chk.AreEqual('0%', FSheet.Sheet.Style[0, 0].NumberFormat);
  Chk.IsTrue(SheetRun(shMoreDecimals));
  Chk.AreEqual('0.0%', FSheet.Sheet.Style[0, 0].NumberFormat);
  Chk.IsTrue(SheetRun(shWrap));
  Chk.IsTrue(FSheet.Sheet.Style[2, 0].Wrap);
  Chk.IsTrue(SheetRun(shAlignTop));
  Chk.IsTrue(FSheet.Sheet.Style[2, 0].VAlign = vaTop);
  Select('A2');
  Chk.IsTrue(SheetRun(shInsertRows));
  Chk.AreEqual('', FSheet.Sheet.Text[1, 0]);
  Chk.IsTrue(SheetRun(shDeleteRows));
  Chk.AreEqual('200%', FSheet.Sheet.Text[1, 0]);
  Chk.IsTrue(SheetRun(shFreeze));
  Chk.AreEqual(1, FSheet.Sheet.Layout.FrozenRows);
  Chk.IsFalse(SheetRun(shFilterClear), 'no filter');
  Chk.IsTrue(SheetRun(shFilter));
  Chk.IsFalse(SheetRun(shTableTotals), 'no table');
  Select('A1:A3');
  Chk.IsTrue(SheetRun(shClear));
  Chk.AreEqual('', FSheet.Sheet.Text[2, 0]);
end;

procedure TGridActionTests.Sheet_Sheets;
begin
  OpenSheet;
  var First := FSheet.Sheet;
  Chk.IsFalse(SheetRun(shDeleteSheet), 'the only one');
  Chk.IsTrue(SheetRun(shNewSheet));
  Chk.IsTrue(FSheet.Sheet <> First);
  Chk.IsFalse(SheetRun(shNextSheet));
  Chk.IsTrue(SheetRun(shPriorSheet));
  Chk.IsTrue(FSheet.Sheet = First);
  Chk.IsTrue(SheetRun(shCopySheet));
  Chk.AreEqual(3, FSheet.Book.SheetCount);
  Chk.AreEqual('3', FSheet.Sheet.Text[1, 0]);
end;

procedure TGridActionTests.Sheet_ReadOnly;
begin
  OpenSheet;
  SheetRun(shNewSheet);
  FSheet.ReadOnly := True;
  for var Command := Succ(Low(TSheetCommand)) to High(TSheetCommand) do
    if not (Command in [shPriorSheet, shNextSheet]) then
      Chk.IsFalse(SheetRun(Command), TSheetAction.CommandCaption(Command));
  Chk.IsTrue(SheetRun(shPriorSheet));
  var Edit := TEditAction.Create(FForm);
  Edit.Command := ecDelete;
  Chk.IsFalse(Edit.Execute);
  Edit.Command := ecCopy;
  Edit.Update;
  Chk.IsTrue(Edit.Enabled);
end;

initialization
  RegisterTest(TGridActionTests);

end.
