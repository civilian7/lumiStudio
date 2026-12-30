/// <summary>Actions of <c>TPivotGrid</c>: field sort, subtotals and position, value display format, expand/collapse,
/// drill down, refresh.</summary>
unit Vcl.PivotActions;

interface

{$REGION 'uses'}
uses
  System.Pivot.Types,
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.PivotGrid;
{$ENDREGION}

type
  /// <summary>Pivot command. The name is saved in the form file, so add only at the end.</summary>
  TPivotCommand = (pcNone, pcSortAscending, pcSortDescending, pcSortClear, pcSubtotalTop, pcSubtotalBottom, pcSubtotalHidden,
    pcMoveToRows, pcMoveToColumns, pcMoveToValues, pcMoveToFilters, pcRemoveField, pcShowNormal, pcShowPercentOfRow,
    pcShowPercentOfColumn, pcShowPercentOfTotal, pcShowRunningTotal, pcShowRank, pcToggleRow, pcExpandAll, pcCollapseAll,
    pcDrillThrough, pcRefresh);

  /// <summary>Field a field command changes: the row field, column field or value field of the selected cell.</summary>
  TPivotActionField = (pfRow, pfColumn, pfValue);

  /// <summary>Action on a pivot grid.</summary>
  /// <remarks>
  ///   Sort, subtotals and moving apply to the <see cref="Field"/> of the selected cell, and value display format to the
  ///   value field of the selected cell. Without a selected cell it is usable only when that area has just one field.
  /// </remarks>
  TPivotAction = class(TControlAction)
  private
    FCommand: TPivotCommand;
    FField: TPivotActionField;
    procedure SetCommand(AValue: TPivotCommand);
    function FieldIn(AGrid: TPivotGrid): TPivotField;
    function CanDo(AGrid: TPivotGrid): Boolean;
    function IsOn(AGrid: TPivotGrid): Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TPivotCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TPivotCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AGrid: TPivotGrid; ACommand: TPivotCommand;
      AField: TPivotActionField = pfRow): TPivotAction; static;
  published
    /// <summary>Pivot command. When chosen, caption, hint and icon are filled if empty or default.</summary>
    property Command: TPivotCommand read FCommand write SetCommand default pcNone;
    /// <summary>Field that sort, subtotals and moving change.</summary>
    property Field: TPivotActionField read FField write FField default pfRow;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  ShownAs: array[pcShowNormal..pcShowRank] of TPivotShowAs = (psNormal, psPercentOfRowTotal, psPercentOfColumnTotal,
    psPercentOfGrandTotal, psRunningTotal, psRank);
  SortedAs: array[pcSortAscending..pcSortClear] of TPivotSortKind = (pskLabelAsc, pskLabelDesc, pskNone);
  TotalAt: array[pcSubtotalTop..pcSubtotalHidden] of TPivotTotalPosition = (ptpTop, ptpBottom, ptpHidden);
  MovedTo: array[pcMoveToRows..pcRemoveField] of TPivotArea = (pvaRow, pvaColumn, pvaValue, pvaFilter, pvaNone);

class function TPivotAction.CommandCaption(ACommand: TPivotCommand): string;
begin
  case ACommand of
    pcSortAscending: Result := SLang('pivot.menu.sort.asc');
    pcSortDescending: Result := SLang('pivot.menu.sort.desc');
    pcSortClear: Result := SLang('pivot.menu.sort.clear');
    pcSubtotalTop: Result := SLang('pivot.menu.subtotal.top');
    pcSubtotalBottom: Result := SLang('pivot.menu.subtotal.bottom');
    pcSubtotalHidden: Result := SLang('pivot.menu.subtotal.hidden');
    pcMoveToRows: Result := SLang('pivot.menu.movetorow');
    pcMoveToColumns: Result := SLang('pivot.menu.movetocol');
    pcMoveToValues: Result := SLang('pivot.menu.movetovalue');
    pcMoveToFilters: Result := SLang('pivot.menu.movetofilter');
    pcRemoveField: Result := SLang('pivot.menu.removefield');
    pcShowNormal: Result := SLang('pivot.menu.showas.normal');
    pcShowPercentOfRow: Result := SLang('pivot.menu.showas.rowpercent');
    pcShowPercentOfColumn: Result := SLang('pivot.menu.showas.colpercent');
    pcShowPercentOfTotal: Result := SLang('pivot.menu.showas.grandpercent');
    pcShowRunningTotal: Result := SLang('pivot.menu.showas.running');
    pcShowRank: Result := SLang('pivot.menu.showas.rank');
    pcToggleRow: Result := SLangDef('action.pivot.togglerow', '행 펼치기/접기');
    pcExpandAll: Result := SLang('pivot.menu.expand.all');
    pcCollapseAll: Result := SLang('pivot.menu.collapse.all');
    pcDrillThrough: Result := SLang('pivot.menu.drillthrough');
    pcRefresh: Result := SLang('pivot.menu.refresh');
  else
    Result := '';
  end;
end;

class function TPivotAction.CommandIcon(ACommand: TPivotCommand): string;
const
  Icons: array[TPivotCommand] of string = ('', 'arrow-up', 'arrow-down', 'sort', 'align-top', 'align-bottom', 'eye-off',
    'table-row-above', 'table-column-left', 'calculator', 'filter', 'close', 'table', '', '', '', '', '', 'expand', 'expand-all',
    'collapse-all', 'search', 'refresh');
begin
  Result := Icons[ACommand];
end;

function TPivotAction.TargetClass: TControlClass;
begin
  Result := TPivotGrid;
end;

procedure TPivotAction.SetCommand(AValue: TPivotCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TPivotAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> pcNone) and inherited HandlesTarget(Target);
end;

function TPivotAction.FieldIn(AGrid: TPivotGrid): TPivotField;
const
  Areas: array[TPivotActionField] of TPivotArea = (pvaRow, pvaColumn, pvaValue);
begin
  Result := AGrid.SelectedField(if FCommand in [pcShowNormal..pcShowRank] then pvaValue else Areas[FField]);
end;

function TPivotAction.CanDo(AGrid: TPivotGrid): Boolean;
begin
  if (AGrid = nil) or (AGrid.Engine = nil) then
    Exit(False);
  case FCommand of
    pcSortAscending..pcSubtotalHidden: Result := (FField <> pfValue) and Assigned(FieldIn(AGrid));
    pcMoveToRows..pcRemoveField: Result := Assigned(FieldIn(AGrid)) and (FieldIn(AGrid).Area <> MovedTo[FCommand]);
    pcShowNormal..pcShowRank: Result := Assigned(FieldIn(AGrid));
    pcToggleRow: Result := AGrid.CanToggleSelectedRow;
    pcExpandAll, pcCollapseAll: Result := AGrid.Engine.RowLineCount > 0;
    pcDrillThrough: Result := AGrid.CanDrillThrough;
    pcRefresh: Result := True;
  else
    Result := False;
  end;
end;

function TPivotAction.IsOn(AGrid: TPivotGrid): Boolean;
begin
  Result := False;
  if not (FCommand in [pcSortAscending..pcSubtotalHidden, pcShowNormal..pcShowRank]) then
    Exit;
  var Found := FieldIn(AGrid);
  if Found = nil then
    Exit;
  case FCommand of
    pcSortAscending, pcSortDescending: Result := Found.SortKind = SortedAs[FCommand];
    pcSubtotalTop..pcSubtotalHidden: Result := Found.TotalPosition = TotalAt[FCommand];
    pcShowNormal..pcShowRank: Result := Found.ShowAs = ShownAs[FCommand];
  end;
end;

procedure TPivotAction.UpdateTarget(Target: TObject);
begin
  var Grid := TPivotGrid(ResolveTarget(Target));
  Enabled := CanDo(Grid);
  Checked := Enabled and IsOn(Grid);
end;

procedure TPivotAction.ExecuteTarget(Target: TObject);
begin
  var Grid := TPivotGrid(ResolveTarget(Target));
  if not CanDo(Grid) then
    Exit;
  case FCommand of
    pcSortAscending..pcSortClear: FieldIn(Grid).SortKind := SortedAs[FCommand];
    pcSubtotalTop..pcSubtotalHidden: FieldIn(Grid).TotalPosition := TotalAt[FCommand];
    pcMoveToRows..pcRemoveField: FieldIn(Grid).Area := MovedTo[FCommand];
    pcShowNormal..pcShowRank: FieldIn(Grid).ShowAs := ShownAs[FCommand];
    pcToggleRow: Grid.ToggleSelectedRow;
    pcExpandAll: Grid.Engine.ExpandAll;
    pcCollapseAll: Grid.Engine.CollapseAll;
    pcDrillThrough: Grid.DrillThroughSelected;
  end;
  { an order or a total only lays out again; a field that moved is another cube }
  case FCommand of
    pcSortAscending..pcSubtotalHidden, pcShowNormal..pcShowRank: Grid.Engine.RebuildLayout;
    pcMoveToRows..pcRemoveField, pcRefresh: Grid.Refresh;
  end;
end;

class function TPivotAction.Bind(AClient: TObject; AGrid: TPivotGrid; ACommand: TPivotCommand;
  AField: TPivotActionField): TPivotAction;
begin
  Result := TPivotAction.Create(ActionOwner(AClient, AGrid));
  Result.Control := AGrid;
  Result.Field := AField;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
