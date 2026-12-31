/// <summary>
///   Collection of standard actions targeting <see cref="TGrid"/>.
/// </summary>
/// <remarks>
///   Warning: separated from <c>Vcl.StdActns</c> - if there, merely using basic actions would drag in
///   <c>Vcl.Grid</c> (12,000 lines). An action only assists a control, so it belongs in the same package as the
///   control.
/// </remarks>
unit Vcl.GridActions;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  System.Classes,
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.CommandManager,
  Vcl.Grid;
{$ENDREGION}

type
  /// <summary>Base of actions targeting a grid.</summary>
  TCustomGridAction = class(TControlAction)
  protected
    function TargetClass: TControlClass; override;
    /// <summary>Target grid. nil if none.</summary>
    function GridTarget(ATarget: TObject): TGrid;
  end;

  /// <summary>Selects all rows of the grid.</summary>
  TGridSelectAllAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>In row selection mode selects all display rows, in cell selection mode the whole cell range.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Clears all column filters of the grid. Disabled automatically if there is no filter.</summary>
  TGridClearFiltersAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Clears all conditions of column checklists, filter row and filter builder.</summary>
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Enables the action only when the target grid has an active filter.</summary>
    procedure UpdateTarget(Target: TObject); override;
  end;

  /// <summary>Prints the grid.</summary>
  TGridPrintAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>If there are rows, prints using the grid's component name as the title.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Command of a grid action - none + the same order as <c>TGridCommandKind</c>.</summary>
  /// <remarks>Warning: when adding an item to <c>TGridCommandKind</c>, add it here in the same position too. They are
  /// linked by ordinal, and compilation stops if the counts differ.</remarks>
  TGridActionCommand = (
    gaNone,
    gaFind,
    gaFilterRow,
    gaFilterPanel,
    gaFooter,
    gaClearFilter,
    gaCopy,
    gaPaste,
    gaUndo,
    gaRedo,
    gaAddRow,
    gaDeleteRow,
    gaSelectAll,
    gaRefresh,
    gaExpandAll,
    gaCollapseAll,
    gaClearGroup,
    gaSaveLayout,
    gaLoadLayout,
    gaAutoFit,
    gaExportCsv,
    gaExportHtml,
    gaExportXlsx,
    gaPrint,
    gaImportXlsx,
    gaMoveRowUp,
    gaMoveRowDown,
    gaMoveRowFirst,
    gaMoveRowLast,
    /// <summary>Sort ascending.</summary>
    gaSortAscending,
    /// <summary>Sort descending.</summary>
    gaSortDescending,
    /// <summary>Remove sort.</summary>
    gaClearSort,
    /// <summary>Group by this column.</summary>
    gaGroupColumn,
    /// <summary>Ungroup this column.</summary>
    gaUngroupColumn,
    /// <summary>Clear this column's filter.</summary>
    gaClearColumnFilter,
    /// <summary>Edit filter.</summary>
    gaFilterBuilder,
    /// <summary>Hide column.</summary>
    gaHideColumn,
    /// <summary>Show all hidden columns.</summary>
    gaShowAllColumns,
    /// <summary>Fit this column's width.</summary>
    gaAutoFitColumn,
    /// <summary>Fix up to this column.</summary>
    gaFreezeColumns,
    /// <summary>Move column left.</summary>
    gaMoveColumnLeft,
    /// <summary>Move column right.</summary>
    gaMoveColumnRight,
    /// <summary>Find next.</summary>
    gaFindNext,
    /// <summary>Find previous.</summary>
    gaFindPrevious,
    /// <summary>Cut.</summary>
    gaCut,
    /// <summary>Insert row.</summary>
    gaInsertRow,
    /// <summary>Copy the value of the row above.</summary>
    gaCopyFromAbove,
    /// <summary>Cancel all changes.</summary>
    gaDiscardChanges,
    /// <summary>Print.</summary>
    gaPrintNow,
    /// <summary>New row input line.</summary>
    gaNewItemRow,
    /// <summary>Merge cells.</summary>
    gaMergeCells,
    /// <summary>Unmerge cells.</summary>
    gaUnmergeCells,
    /// <summary>Clear cell format.</summary>
    gaClearCellStyle,
    /// <summary>Summary: sum.</summary>
    gaFooterSum,
    /// <summary>Summary: average.</summary>
    gaFooterAverage,
    /// <summary>Summary: count.</summary>
    gaFooterCount,
    /// <summary>Summary: minimum.</summary>
    gaFooterMin,
    /// <summary>Summary: maximum.</summary>
    gaFooterMax,
    /// <summary>No summary.</summary>
    gaFooterNone
  );

  /// <summary>
  ///   Action that picks a grid command (find, filter, add/delete/move row, export, print, layout ...) with one
  ///   <see cref="Command"/>.
  /// </summary>
  /// <remarks>
  ///   Runs the same commands as the toolbar (<c>TGridToolBar</c>) - availability, check state and execution come from
  ///   one place (<c>TGridCommandSet</c>).
  ///   If <see cref="TControlAction.Control"/> is left empty it applies to the grid with focus.
  ///   <para>Warning: only one command set is made per grid and actions pointing at that grid share it. When the grid
  ///   is freed the set is released too.</para>
  /// </remarks>
  TGridAction = class(TCustomGridAction)
  private
    FCommand: TGridActionCommand;
    procedure SetCommand(AValue: TGridActionCommand);
    function  ResolveCommand(ATarget: TObject): TCommand;
    { Commands not in the command set (the one shared with the toolbar) - those after gaMoveRowLast }
    function  CanRun(AGrid: TCustomGrid): Boolean;
    function  IsOn(AGrid: TCustomGrid): Boolean;
    procedure Run(AGrid: TCustomGrid);
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>Paste, row delete and Excel import are done only on a fixed or focused grid.</summary>
    function  NeedsChosenTarget: Boolean; override;
    /// <summary>True if a command is set and there is a target grid.</summary>
    function  HandlesTarget(Target: TObject): Boolean; override;
    /// <summary>Carries the command's enabled, visible and checked states to the action.</summary>
    procedure UpdateTarget(Target: TObject); override;
    /// <summary>Performs the command on the target grid.</summary>
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command kind.</summary>
    class function CommandCaption(ACommand: TGridActionCommand): string; static;
    /// <summary>Default icon of the command kind (same as the toolbar's).</summary>
    class function CommandIcon(ACommand: TGridActionCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item - one line to attach in code.</summary>
    /// <param name="AClient">Receiver of the action (something with an <c>Action</c> property).</param>
    /// <param name="AGrid">Target grid. <c>nil</c> means the grid with focus.</param>
    /// <param name="ACommand">Command to perform.</param>
    /// <returns>The created action. Owned by the receiver's owner (the form).</returns>
    class function Bind(AClient: TObject; AGrid: TCustomGrid;
      ACommand: TGridActionCommand): TGridAction; static;
  published
    /// <summary>Grid command to perform. Choosing it fills the caption and hint with that command's when they are empty
/// or default.</summary>
    property Command: TGridActionCommand read FCommand write SetCommand default gaNone;
  end;

/// <summary>Adds the grid's commands to the list. The name is the enumeration value without <c>ga</c>
/// (<c>SortAscending</c>), and names already present are skipped.</summary>
/// <param name="AList">The grid's command list.</param>
procedure ListGridCommands(AList: TControlCommands);

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.Json,
  System.Math,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.Menus,   // TextToShortCut
  Vcl.GridCommands,
  Vcl.GridChangeTracker,
  Vcl.TreeList,
  Vcl.TaskDialog,
  System.Lang;
{$ENDREGION}

{$IF Ord(gaMoveRowLast) <> Ord(High(TGridCommandKind)) + 1}
  {$MESSAGE FATAL 'TGridActionCommand 와 TGridCommandKind 의 항목 수가 어긋났습니다'}
{$IFEND}

{$REGION 'TCustomGridAction'}

function TCustomGridAction.TargetClass: TControlClass;
begin
  Result := TGrid;
end;

function TCustomGridAction.GridTarget(ATarget: TObject): TGrid;
begin
  Result := TGrid(ResolveTarget(ATarget));
end;

{$ENDREGION}

{$REGION 'TGridSelectAllAction'}

constructor TGridSelectAllAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.grid.selectall', '모두 선택');
  Hint := SLangDef('action.grid.selectall.hint', '모든 행을 선택합니다');
  ShortCut := TextToShortCut('Ctrl+A');
end;

procedure TGridSelectAllAction.ExecuteTarget(Target: TObject);
begin
  var LGrid := GridTarget(Target);
  if not Assigned(LGrid) then
  begin
    Exit;
  end;

  LGrid.SelectAll;
end;

{$ENDREGION}

{$REGION 'TGridClearFiltersAction'}

constructor TGridClearFiltersAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.grid.clearfilters', '필터 해제');
  Hint := SLangDef('action.grid.clearfilters.hint', '모든 컬럼의 필터를 해제합니다');
end;

procedure TGridClearFiltersAction.ExecuteTarget(Target: TObject);
begin
  var LGrid := GridTarget(Target);
  if not Assigned(LGrid) then
  begin
    Exit;
  end;

  LGrid.ClearAllFilters;
end;

procedure TGridClearFiltersAction.UpdateTarget(Target: TObject);
begin
  var LGrid := GridTarget(Target);

  { 해제할 필터가 하나도 없으면 흐려진다 — 눌러도 아무 일이 없는 버튼을 남기지 않는다. }
  if not Assigned(LGrid) then
  begin
    Enabled := False;
    Exit;
  end;

  { 주의: IsColumnFiltered 를 훑지 않는다 — 그것은 필터 행의 조건식을 포함하지 않아,
    필터 행에만 조건이 걸린 상태에서 버튼이 흐려진다. 그런데 ClearAllFilters 는 그것도
    지운다. 지울 것이 있는지와 판단 기준이 같아야 하므로 HasActiveFilters 를 쓴다. }
  Enabled := LGrid.HasActiveFilters;
end;

{$ENDREGION}

{$REGION 'TGridPrintAction'}

constructor TGridPrintAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.grid.print', '인쇄');
  Hint := SLangDef('action.grid.print.hint', '그리드 내용을 인쇄합니다');
  ShortCut := TextToShortCut('Ctrl+P');
end;

procedure TGridPrintAction.ExecuteTarget(Target: TObject);
begin
  var LGrid := GridTarget(Target);
  if not Assigned(LGrid) then
  begin
    Exit;
  end;

  LGrid.Print(LGrid.Name);
end;

{$ENDREGION}

{$REGION 'TGridActionHub'}

type
  { 그리드마다 명령 묶음 하나 — 그 그리드를 가리키는 액션들이 함께 쓴다.
    주의: 묶음은 그리드 해제 통지를 받아 풀어야 한다. 남겨 두면 다음 유휴 갱신의 술어가 해제된 그리드를 읽는다. }
  TGridActionHub = class(TComponent)
  private
    FSets: TDictionary<TCustomGrid, TGridCommandSet>;
    FManagers: TDictionary<TCustomGrid, TCommandManager>;
    procedure Release(AGrid: TCustomGrid);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function CommandFor(AGrid: TCustomGrid; AKind: TGridCommandKind): TCommand;
  end;

var
  GHub: TGridActionHub;

constructor TGridActionHub.Create(AOwner: TComponent);
begin
  inherited;

  FSets := TDictionary<TCustomGrid, TGridCommandSet>.Create;
  FManagers := TDictionary<TCustomGrid, TCommandManager>.Create;
end;

destructor TGridActionHub.Destroy;
begin
  for var LGrid in FSets.Keys.ToArray do
  begin
    LGrid.RemoveFreeNotification(Self);
    Release(LGrid);
  end;

  FSets.Free;
  FManagers.Free;

  inherited;
end;

procedure TGridActionHub.Release(AGrid: TCustomGrid);
begin
  { 주의: 묶음을 먼저 푼다 — 묶음의 소멸자가 매니저에서 자기 명령을 걷어내므로 매니저가 그때 살아 있어야 한다. }
  var LSet: TGridCommandSet;
  if FSets.TryGetValue(AGrid, LSet) then
  begin
    FSets.Remove(AGrid);
    LSet.Free;
  end;

  var LManager: TCommandManager;
  if FManagers.TryGetValue(AGrid, LManager) then
  begin
    FManagers.Remove(AGrid);
    LManager.Free;
  end;
end;

procedure TGridActionHub.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent is TCustomGrid) then
  begin
    Release(TCustomGrid(AComponent));
  end;
end;

function TGridActionHub.CommandFor(AGrid: TCustomGrid; AKind: TGridCommandKind): TCommand;
begin
  var LSet: TGridCommandSet;
  if not FSets.TryGetValue(AGrid, LSet) then
  begin
    var LManager := TCommandManager.Create(nil);
    FManagers.Add(AGrid, LManager);
    LSet := TGridCommandSet.Create(AGrid, LManager);
    FSets.Add(AGrid, LSet);
    AGrid.FreeNotification(Self);
  end;

  Result := LSet.Command(AKind);
end;

function Hub: TGridActionHub;
begin
  if not Assigned(GHub) then
  begin
    GHub := TGridActionHub.Create(nil);
  end;

  Result := GHub;
end;

{$ENDREGION}

{$REGION 'TGridAction'}

function KindOf(ACommand: TGridActionCommand): TGridCommandKind;
begin
  Result := TGridCommandKind(Ord(ACommand) - 1);
end;

class function TGridAction.CommandCaption(ACommand: TGridActionCommand): string;
begin
  Result := '';
  case ACommand of
    gaNone:
      ;
    gaSortAscending: Result := SLangDef('action.grid.sortascending', '오름차순 정렬');
    gaSortDescending: Result := SLangDef('action.grid.sortdescending', '내림차순 정렬');
    gaClearSort: Result := SLangDef('action.grid.clearsort', '정렬 해제');
    gaGroupColumn: Result := SLangDef('action.grid.groupcolumn', '이 열로 그룹화');
    gaUngroupColumn: Result := SLangDef('action.grid.ungroupcolumn', '이 열 그룹 해제');
    gaClearColumnFilter: Result := SLangDef('action.grid.clearcolumnfilter', '이 열 필터 지우기');
    gaFilterBuilder: Result := SLangDef('action.grid.filterbuilder', '필터 편집...');
    gaHideColumn: Result := SLangDef('action.grid.hidecolumn', '열 숨기기');
    gaShowAllColumns: Result := SLangDef('action.grid.showallcolumns', '숨긴 열 모두 보이기');
    gaAutoFitColumn: Result := SLangDef('action.grid.autofitcolumn', '이 열 너비 맞춤');
    gaFreezeColumns: Result := SLangDef('action.grid.freezecolumns', '이 열까지 고정');
    gaMoveColumnLeft: Result := SLangDef('action.grid.movecolumnleft', '열을 왼쪽으로 이동');
    gaMoveColumnRight: Result := SLangDef('action.grid.movecolumnright', '열을 오른쪽으로 이동');
    gaFindNext: Result := SLangDef('action.grid.findnext', '다음 찾기');
    gaFindPrevious: Result := SLangDef('action.grid.findprevious', '이전 찾기');
    gaCut: Result := SLangDef('action.grid.cut', '잘라내기');
    gaInsertRow: Result := SLangDef('action.grid.insertrow', '행 삽입');
    gaCopyFromAbove: Result := SLangDef('action.grid.copyfromabove', '위 행의 값 복사');
    gaDiscardChanges: Result := SLangDef('action.grid.discardchanges', '변경 모두 취소');
    gaPrintNow: Result := SLangDef('action.grid.printnow', '인쇄');
    gaNewItemRow: Result := SLangDef('action.grid.newitemrow', '새 행 입력 줄');
    gaMergeCells: Result := SLangDef('action.grid.mergecells', '셀 병합');
    gaUnmergeCells: Result := SLangDef('action.grid.unmergecells', '셀 병합 해제');
    gaClearCellStyle: Result := SLangDef('action.grid.clearcellstyle', '셀 서식 지우기');
    gaFooterSum: Result := SLangDef('action.grid.footersum', '요약: 합계');
    gaFooterAverage: Result := SLangDef('action.grid.footeraverage', '요약: 평균');
    gaFooterCount: Result := SLangDef('action.grid.footercount', '요약: 개수');
    gaFooterMin: Result := SLangDef('action.grid.footermin', '요약: 최솟값');
    gaFooterMax: Result := SLangDef('action.grid.footermax', '요약: 최댓값');
    gaFooterNone: Result := SLangDef('action.grid.footernone', '요약 없음');
  else
    Result := TGridCommandSet.CommandCaption(KindOf(ACommand));
  end;
end;

class function TGridAction.CommandIcon(ACommand: TGridActionCommand): string;
begin
  Result := '';
  case ACommand of
    gaNone:
      ;
    gaSortAscending: Result := 'sort';
    gaSortDescending: Result := 'sort';
    gaClearSort: Result := 'eraser';
    gaGroupColumn: Result := 'group';
    gaUngroupColumn: Result := 'ungroup';
    gaClearColumnFilter: Result := 'eraser';
    gaFilterBuilder: Result := 'filter';
    gaHideColumn: Result := 'eye-off';
    gaShowAllColumns: Result := 'eye';
    gaAutoFitColumn: Result := 'same-width';
    gaFreezeColumns: Result := 'pin';
    gaMoveColumnLeft: Result := 'chevron-left';
    gaMoveColumnRight: Result := 'chevron-right';
    gaFindNext: Result := 'search';
    gaFindPrevious: Result := 'search';
    gaCut: Result := 'cut';
    gaInsertRow: Result := 'table-row-above';
    gaCopyFromAbove: Result := 'arrow-down';
    gaDiscardChanges: Result := 'undo';
    gaPrintNow: Result := 'printer';
    gaNewItemRow: Result := 'add';
    gaMergeCells: Result := 'table-merge';
    gaUnmergeCells: Result := 'table-unmerge';
    gaClearCellStyle: Result := 'eraser';
    gaFooterSum: Result := 'function';
    gaFooterAverage: Result := 'function';
    gaFooterCount: Result := 'function';
    gaFooterMin: Result := 'function';
    gaFooterMax: Result := 'function';
    gaFooterNone: Result := 'eraser';
  else
    Result := TGridCommandSet.CommandIcon(KindOf(ACommand));
  end;
end;

function TGridAction.TargetClass: TControlClass;
begin
  Result := TCustomGrid;
end;

procedure TGridAction.SetCommand(AValue: TGridActionCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, CommandIcon(FCommand));
end;

function TGridAction.ResolveCommand(ATarget: TObject): TCommand;
begin
  Result := nil;
  if (FCommand = gaNone) or (FCommand > gaMoveRowLast) then
  begin
    Exit;
  end;

  var LGrid := ResolveTarget(ATarget);
  if LGrid is TCustomGrid then
  begin
    Result := Hub.CommandFor(TCustomGrid(LGrid), KindOf(FCommand));
  end;
end;

function TGridAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand in [gaPaste, gaDeleteRow, gaImportXlsx, gaCut, gaDiscardChanges];
end;

function TGridAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> gaNone) and inherited HandlesTarget(Target);
  if Result then
  begin
    var LGrid := ResolveTarget(Target);
    Result := (LGrid is TCustomGrid) and TCustomGrid(LGrid).TakesGridCommands;
  end;
end;

type
  TGridAccess = class(TCustomGrid);

const
  FOOTERS: array[gaFooterSum..gaFooterNone] of TFooterFunction = (ffSum, ffAverage, ffCount, ffMin, ffMax, ffNone);

{ 현재 칸이 든 수동 병합의 인덱스. 없으면 -1. }
function MergeHere(AGrid: TCustomGrid): Integer;
begin
  Result := -1;
  for var I := 0 to TGridAccess(AGrid).MergeCount - 1 do
  begin
    var LMerge := TGridAccess(AGrid).MergeItem(I);
    if (AGrid.Col >= LMerge.Col) and (AGrid.Col < LMerge.Col + LMerge.ColSpan) and
      (AGrid.Row >= LMerge.Row) and (AGrid.Row < LMerge.Row + LMerge.RowSpan) then
    begin
      Exit(I);
    end;
  end;
end;

{ 고른 범위를 병합할 수 있는가 — 두 칸 이상이고, 걸치는 병합·숨긴 열·그룹이 없어야 한다. }
function CanMergeSelection(AGrid: TCustomGrid): Boolean;
begin
  Result := False;
  var LArea := AGrid.Selection;
  if (LArea.Left < 0) or (LArea.Top < 0) or (LArea.Right >= AGrid.Columns.Count) or (LArea.Bottom >= AGrid.RowCount) or
    (LArea.Right < LArea.Left) or (LArea.Bottom < LArea.Top) or
    ((LArea.Left = LArea.Right) and (LArea.Top = LArea.Bottom)) or AGrid.IsGrouped or
    (TGridAccess(AGrid).RowLineCount > 1) then
  begin
    Exit;
  end;

  for var C := LArea.Left to LArea.Right do
  begin
    if not TGridAccess(AGrid).IsColumnDisplayed(C) then
    begin
      Exit;
    end;
  end;

  for var I := 0 to TGridAccess(AGrid).MergeCount - 1 do
  begin
    var LMerge := TGridAccess(AGrid).MergeItem(I);
    if (LMerge.Col <= LArea.Right) and (LMerge.Col + LMerge.ColSpan > LArea.Left) and
      (LMerge.Row <= LArea.Bottom) and (LMerge.Row + LMerge.RowSpan > LArea.Top) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

function HasHiddenColumn(AGrid: TCustomGrid): Boolean;
begin
  Result := False;
  for var I := 0 to AGrid.Columns.Count - 1 do
  begin
    Result := Result or not AGrid.Columns[I].Visible;
  end;
end;

function DisplayedColumnCount(AGrid: TCustomGrid): Integer;
begin
  Result := 0;
  for var I := 0 to AGrid.Columns.Count - 1 do
  begin
    if AGrid.Columns[I].Visible then
    begin
      Inc(Result);
    end;
  end;
end;

{ 화면에서 현재 열까지의 열 수 — FixedCols 가 세는 방식(보이는 열)이다. }
function DisplayedUpTo(AGrid: TCustomGrid; ACol: Integer): Integer;
begin
  Result := 0;
  for var I := 0 to ACol do
  begin
    if TGridAccess(AGrid).IsColumnDisplayed(I) then
    begin
      Inc(Result);
    end;
  end;
end;

function IsColumnGrouped(AGrid: TCustomGrid; ACol: Integer): Boolean;
begin
  Result := False;
  for var I := 0 to AGrid.GroupedColumnCount - 1 do
  begin
    Result := Result or (AGrid.GroupedColumn(I) = ACol);
  end;
end;

function HasSort(AGrid: TCustomGrid): Boolean;
begin
  Result := False;
  for var I := 0 to AGrid.Columns.Count - 1 do
  begin
    Result := Result or (AGrid.Columns[I].SortOrder <> soNone);
  end;
end;

function TGridAction.CanRun(AGrid: TCustomGrid): Boolean;
begin
  Result := False;
  if not Assigned(AGrid) then
  begin
    Exit;
  end;

  var LCol := AGrid.Col;
  var LHasCol := (LCol >= 0) and (LCol < AGrid.Columns.Count);
  var LOwnsRows := AGrid.DataMode = gdmInternal;
  var LWrites := not (goReadOnly in AGrid.Options);

  case FCommand of
    { 주의: 데이터를 그리드가 갖지 않으면 정렬을 받아 줄 것이 있어야 한다 — 없으면 화면의 버퍼만 섞인다. }
    gaSortAscending, gaSortDescending:
      Result := LHasCol and AGrid.Columns[LCol].Sortable and
        (LOwnsRows or (goSorting in AGrid.Options) or Assigned(TGridAccess(AGrid).OnSortRows));
    gaClearSort:
      Result := HasSort(AGrid);
    gaGroupColumn:
      Result := LHasCol and AGrid.CanGroup and AGrid.Columns[LCol].CanGroup and not (AGrid is TTreeList) and
        not IsColumnGrouped(AGrid, LCol);
    gaUngroupColumn:
      Result := LHasCol and IsColumnGrouped(AGrid, LCol);
    gaClearColumnFilter:
      Result := LHasCol and AGrid.IsColumnFiltered(LCol);
    gaFilterBuilder:
      Result := AGrid.Columns.Count > 0;
    gaHideColumn:
      Result := LHasCol and AGrid.Columns[LCol].Visible and (DisplayedColumnCount(AGrid) > 1);
    gaShowAllColumns:
      Result := HasHiddenColumn(AGrid);
    gaAutoFitColumn:
      Result := LHasCol;
    gaFreezeColumns:
      Result := LHasCol and ((AGrid.FixedCols > 0) or (DisplayedUpTo(AGrid, LCol) < DisplayedColumnCount(AGrid)));
    gaMoveColumnLeft, gaMoveColumnRight:
      if LHasCol and TGridAccess(AGrid).CanMoveColumn(LCol) then
      begin
        var LTo := TGridAccess(AGrid).DisplayedColFrom(LCol, if FCommand = gaMoveColumnLeft then -1 else 1);
        Result := (LTo >= 0) and TGridAccess(AGrid).CanMoveColumn(LTo);
      end;
    gaFindNext, gaFindPrevious:
      Result := AGrid.FindText <> '';
    gaCut:
      Result := AGrid.CanCut;
    gaInsertRow:
      Result := LOwnsRows and LWrites and not AGrid.IsGrouped;
    gaCopyFromAbove:
      Result := (AGrid.Row > 0) and TGridAccess(AGrid).CanEdit;
    gaDiscardChanges:
      Result := LWrites and Assigned(AGrid.ChangeTracker) and AGrid.ChangeTracker.HasChanges;
    gaPrintNow:
      Result := AGrid.RowCount > 0;
    gaNewItemRow:
      Result := LOwnsRows and LWrites and not (AGrid is TTreeList);
    gaMergeCells:
      Result := LWrites and CanMergeSelection(AGrid);
    gaUnmergeCells:
      Result := LWrites and (MergeHere(AGrid) >= 0);
    gaClearCellStyle:
      Result := LWrites and LHasCol and (AGrid.Row >= 0);
    gaFooterSum..gaFooterNone:
      Result := LHasCol;
  end;
end;

function TGridAction.IsOn(AGrid: TCustomGrid): Boolean;
begin
  Result := False;
  var LCol := AGrid.Col;
  var LHasCol := (LCol >= 0) and (LCol < AGrid.Columns.Count);
  case FCommand of
    gaSortAscending:
      Result := LHasCol and (AGrid.Columns[LCol].SortOrder = soAscending);
    gaSortDescending:
      Result := LHasCol and (AGrid.Columns[LCol].SortOrder = soDescending);
    gaFreezeColumns:
      Result := AGrid.FixedCols > 0;
    gaNewItemRow:
      Result := TGridAccess(AGrid).ShowNewItemRow;
    gaFooterSum..gaFooterNone:
      Result := LHasCol and (AGrid.Columns[LCol].FooterFunction = FOOTERS[FCommand]);
  end;
end;

procedure TGridAction.Run(AGrid: TCustomGrid);
begin
  var LCol := AGrid.Col;
  case FCommand of
    gaSortAscending:
      AGrid.SortByColumn(LCol, soAscending);
    gaSortDescending:
      AGrid.SortByColumn(LCol, soDescending);
    gaClearSort:
      AGrid.ClearSorting;
    gaGroupColumn:
      AGrid.GroupByColumn(LCol);
    gaUngroupColumn:
      AGrid.UngroupColumn(LCol);
    gaClearColumnFilter:
      AGrid.ClearFilter(LCol);
    gaFilterBuilder:
      AGrid.ShowFilterBuilder;
    gaHideColumn:
      begin
        { 현재 칸이 보이지 않는 열에 남으면 다음 입력이 그 열에 써진다 }
        var LNext := TGridAccess(AGrid).DisplayedColFrom(LCol, 1);
        if LNext < 0 then
        begin
          LNext := TGridAccess(AGrid).DisplayedColFrom(LCol, -1);
        end;

        AGrid.Columns[LCol].Visible := False;
        if LNext >= 0 then
        begin
          AGrid.Col := LNext;
        end;
      end;
    gaShowAllColumns:
      for var I := 0 to AGrid.Columns.Count - 1 do
      begin
        AGrid.Columns[I].Visible := True;
      end;
    gaAutoFitColumn:
      AGrid.AutoFitColumn(LCol);
    gaFreezeColumns:
      AGrid.FixedCols := if AGrid.FixedCols > 0 then 0 else DisplayedUpTo(AGrid, LCol);
    gaMoveColumnLeft, gaMoveColumnRight:
      begin
        var LTo := TGridAccess(AGrid).DisplayedColFrom(LCol, if FCommand = gaMoveColumnLeft then -1 else 1);
        TGridAccess(AGrid).MoveColumn(LCol, LTo);
        AGrid.Col := LTo;
      end;
    gaFindNext:
      AGrid.FindNext;
    gaFindPrevious:
      AGrid.FindPrevious;
    gaCut:
      AGrid.EditCut;
    gaInsertRow:
      begin
        var LAt := AGrid.RowCount;
        if (AGrid.Row >= 0) and (AGrid.MapRow(AGrid.Row) >= 0) then
        begin
          LAt := AGrid.MapRow(AGrid.Row);
        end;

        if Assigned(AGrid.ChangeTracker) then
        begin
          AGrid.InsertEditableRow(LAt);
        end
        else
        begin
          AGrid.InsertRow(LAt);
        end;
      end;
    gaCopyFromAbove:
      AGrid.CopyFromAbove;
    gaDiscardChanges:
      if ConfirmDanger(SLangDef('action.grid.discardchanges.confirm', '고친 내용을 모두 버릴까요?')) then
      begin
        AGrid.DiscardAllChanges;
      end;
    gaPrintNow:
      AGrid.Print(AGrid.Name);
    gaNewItemRow:
      TGridAccess(AGrid).ShowNewItemRow := not TGridAccess(AGrid).ShowNewItemRow;
    gaMergeCells:
      begin
        var LArea := AGrid.Selection;
        AGrid.MergeCells(LArea.Left, LArea.Top, LArea.Right - LArea.Left + 1, LArea.Bottom - LArea.Top + 1);
      end;
    gaUnmergeCells:
      begin
        var LMerge := TGridAccess(AGrid).MergeItem(MergeHere(AGrid));
        AGrid.UnmergeCells(LMerge.Col, LMerge.Row);
      end;
    gaClearCellStyle:
      AGrid.ClearSelectionStyle;
    gaFooterSum..gaFooterNone:
      begin
        AGrid.Columns[LCol].FooterFunction := FOOTERS[FCommand];
        { 줄이 꺼져 있으면 고른 요약이 보이지 않는다 }
        if FCommand <> gaFooterNone then
        begin
          TGridAccess(AGrid).ShowFooter := True;
        end;

        AGrid.Invalidate;
      end;
  end;
end;

procedure TGridAction.UpdateTarget(Target: TObject);
begin
  if FCommand > gaMoveRowLast then
  begin
    var LGrid := TCustomGrid(ResolveTarget(Target));
    Enabled := CanRun(LGrid);
    Checked := Assigned(LGrid) and IsOn(LGrid);
    Exit;
  end;

  var LCmd := ResolveCommand(Target);
  if not Assigned(LCmd) then
  begin
    Enabled := False;
    Exit;
  end;

  { 명령의 조건자가 상태를 바꾸므로 먼저 돌린 뒤 옮긴다 — 툴바와 같은 판정을 쓴다. }
  LCmd.DoUpdate;
  Enabled := LCmd.Enabled;
  Checked := LCmd.Checked;
end;

procedure TGridAction.ExecuteTarget(Target: TObject);
begin
  if FCommand > gaMoveRowLast then
  begin
    var LGrid := TCustomGrid(ResolveTarget(Target));
    if CanRun(LGrid) then
    begin
      Run(LGrid);
    end;
    Exit;
  end;

  var LCmd := ResolveCommand(Target);
  if Assigned(LCmd) then
  begin
    LCmd.Execute;
  end;
end;

class function TGridAction.Bind(AClient: TObject; AGrid: TCustomGrid;
  ACommand: TGridActionCommand): TGridAction;
begin
  Result := TGridAction.Create(ActionOwner(AClient, AGrid));
  Result.Control := AGrid;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{ ---- by JSON ---- }

{ by its field or its title }
function ColumnCalled(AGrid: TCustomGrid; const AName: string): Integer;
begin
  Result := -1;
  for var I := 0 to AGrid.Columns.Count - 1 do
    if SameText(AGrid.Columns[I].DataField, AName) or SameText(AGrid.Columns[I].Title, AName) then
    begin
      if Result >= 0 then
        raise EInvalidOperation.CreateFmt(SLangDef('action.grid.columntwice', '이름이 같은 열이 둘 이상입니다: %s'), [AName]);
      Result := I;
    end;
  if Result < 0 then
    raise EInvalidOperation.CreateFmt(SLangDef('action.grid.nocolumn', '없는 열입니다: %s'), [AName]);
end;

{ a parameter, not a variable: the calls keep it }
procedure AddCallsOf(AList: TControlCommands; AGrid: TCustomGrid);
begin
  AList.AddCall('Sort', SLangDef('action.grid.call.sort', '열로 정렬'),
    procedure(AParams, AResult: TJsonObject)
    begin
      var LCol := ColumnCalled(AGrid, AParams.S['column']);
      if not AGrid.Columns[LCol].Sortable then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
      if AParams.B['descending'] then
        AGrid.SortByColumn(LCol, soDescending)
      else
        AGrid.SortByColumn(LCol, soAscending);
    end).
    Param('column', pkText, 'Field name or title of the column').
    Param('descending', pkSwitch, 'Largest first', False);

  AList.AddCall('FindText', SLangDef('action.grid.call.find', '글자 찾기'),
    procedure(AParams, AResult: TJsonObject)
    begin
      AGrid.FindText := AParams.S['text'];
      var LFound := (AGrid.Row >= 0) and (AGrid.Col >= 0) and (AGrid.MapRow(AGrid.Row) >= 0) and
        AGrid.IsFindMatch(AGrid.Col, AGrid.Row);
      AResult.B['found'] := LFound;
      if LFound then
        AResult.I['row'] := AGrid.Row;
    end).
    Param('text', pkText, 'Text to look for; empty clears the search');

  AList.AddCall('GoToRow', SLangDef('action.grid.call.goto', '행으로 이동'),
    procedure(AParams, AResult: TJsonObject)
    begin
      var LRow := AParams.F['row'];
      if (Frac(LRow) <> 0) or (LRow < 0) or (LRow >= AGrid.RowCount) then
        raise EInvalidOperation.Create(SLangDef('action.grid.norow', '없는 행입니다'));
      AGrid.Row := Trunc(LRow);
    end).
    Param('row', pkNumber, 'Row as shown, from 0');

  AList.AddCall('ReadRows', SLangDef('action.grid.call.read', '행 읽기'),
    procedure(AParams, AResult: TJsonObject)
    begin
      var LFirst := AParams.F['first'];
      var LCount := 100.0;
      if AParams.Contains('count') then
        LCount := AParams.F['count'];
      if (Frac(LFirst) <> 0) or (LFirst < 0) or (Frac(LCount) <> 0) or (LCount < 1) or (LCount > 1000) then
        raise EInvalidOperation.Create(SLangDef('action.grid.norow', '없는 행입니다'));
      AResult.I['rowCount'] := AGrid.RowCount;
      for var C := 0 to AGrid.Columns.Count - 1 do
        if AGrid.Columns[C].Visible then
          AResult.A['columns'].Add(AGrid.Columns[C].Title);
      var LRows := AResult.A['rows'];
      var LLast := Min(LFirst + LCount, AGrid.RowCount) - 1;
      for var R := Trunc(LFirst) to Trunc(LLast) do
      begin
        { a line of a group is no row }
        var LData := AGrid.MapRow(R);
        if LData < 0 then
          Continue;
        var LCells := LRows.AddArray;
        for var C := 0 to AGrid.Columns.Count - 1 do
          if AGrid.Columns[C].Visible then
            LCells.Add(TGridAccess(AGrid).CellCopyText(C, LData));
      end;
    end).
    Param('first', pkNumber, 'First row, from 0', False).
    Param('count', pkNumber, 'Number of rows, at most 1000; 100 when left out', False);

  AList.AddExportCall([exCsv, exXlsx, exHtml]);
end;

procedure AddGridCalls(AList: TControlCommands);
begin
  AddCallsOf(AList, TCustomGrid(AList.Control));
end;

{ ---- the list of the toolbar and the menu ---- }

procedure ListGridCommands(AList: TControlCommands);

  function NameOf(ACommand: TGridActionCommand): string;
  begin
    Result := GetEnumName(TypeInfo(TGridActionCommand), Ord(ACommand)).Substring(2);
  end;

  procedure Add(ACommand: TGridActionCommand; APlaces: TCommandPlaces; const AKeys: string = ''; AHides: Boolean = False);
  begin
    if Assigned(AList.Find(NameOf(ACommand))) then
      Exit;
    var Action := TGridAction.Create(nil);
    Action.Command := ACommand;
    var Item := AList.Add(NameOf(ACommand), Action, APlaces, AKeys);
    Item.HidesWhenOff := AHides;
    { these ask, open a window, print or take rows away }
    Item.NeedsUser := ACommand in [gaDeleteRow, gaDiscardChanges, gaFilterBuilder, gaSaveLayout, gaLoadLayout, gaExportCsv,
      gaExportHtml, gaExportXlsx, gaImportXlsx, gaPrint, gaPrintNow];
  end;

begin
  Add(gaUndo, [cpToolBar], 'Ctrl+Z');
  Add(gaRedo, [cpToolBar], 'Ctrl+Y');
  AList.Line;
  Add(gaCut, [cpMenu], 'Ctrl+X', True);
  Add(gaCopy, [cpToolBar, cpMenu], 'Ctrl+C');
  Add(gaPaste, [cpToolBar, cpMenu], 'Ctrl+V', True);
  Add(gaSelectAll, [cpMenu], 'Ctrl+A');
  AList.Line;
  Add(gaFind, [cpToolBar, cpMenu], 'Ctrl+F');
  Add(gaFilterRow, [cpToolBar]);
  Add(gaClearFilter, [cpToolBar, cpMenu], '', True);
  AList.Line;
  Add(gaSortAscending, [cpToolBar]);
  Add(gaSortDescending, [cpToolBar]);
  AList.Line;
  Add(gaExpandAll, [cpToolBar, cpMenu], '', True);
  Add(gaCollapseAll, [cpToolBar, cpMenu], '', True);
  Add(gaClearGroup, [cpToolBar]);
  AList.Line;
  AList.OpenFolder('Export', SLangDef('action.commands.export', '내보내기'), 'export');
  Add(gaExportCsv, [cpToolBar, cpMenu]);
  Add(gaExportXlsx, [cpToolBar, cpMenu]);
  Add(gaExportHtml, [cpToolBar, cpMenu]);
  AList.CloseFolder;
  Add(gaPrint, [cpToolBar, cpMenu]);
  { the rest is there for TControlToolBar.Commands }
  for var Command := Succ(gaNone) to High(TGridActionCommand) do
    Add(Command, []);
  AddGridCalls(AList);
end;

initialization

finalization
  FreeAndNil(GHub);

end.
