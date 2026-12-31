/// <summary>Actions of <c>TVerticalGrid</c> — editing, copying the whole table, collapsing and expanding
/// categories, moving records.</summary>
unit Vcl.VerticalGridActions;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.VerticalGrid;
{$ENDREGION}

type
  /// <summary>Vertical grid commands. The name is stored in the form file, so add only at the end.</summary>
  TVerticalGridCommand = (vgNone, vgEdit, vgCopyAll, vgCollapseCategory, vgExpandAll, vgCollapseAll, vgShowCategories,
    vgFirstRecord, vgPriorRecord, vgNextRecord, vgLastRecord);

  /// <summary>Action performed on a vertical grid. Also used for <c>TDBVerticalGrid</c>.</summary>
  /// <remarks>Record movement moves the current column when there are several record columns. To move records of a
  ///   dataset use <c>TDataSetAction</c>.</remarks>
  TVerticalGridAction = class(TControlAction)
  private
    FCommand: TVerticalGridCommand;
    procedure SetCommand(AValue: TVerticalGridCommand);
    function CanDo(AGrid: TCustomVerticalGrid): Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TVerticalGridCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TVerticalGridCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AGrid: TCustomVerticalGrid; ACommand: TVerticalGridCommand): TVerticalGridAction; static;
  published
    /// <summary>Vertical grid command. When picked, caption, hint and icon are filled in if empty or default.</summary>
    property Command: TVerticalGridCommand read FCommand write SetCommand default vgNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

type
  TVerticalAccess = class(TCustomVerticalGrid);

class function TVerticalGridAction.CommandCaption(ACommand: TVerticalGridCommand): string;
begin
  case ACommand of
    vgEdit: Result := SLangDef('action.vertical.edit', '값 편집');
    vgCopyAll: Result := SLangDef('action.vertical.copyall', '전체 복사');
    vgCollapseCategory: Result := SLangDef('action.vertical.collapsecategory', '이 범주 접기');
    vgExpandAll: Result := SLangDef('action.vertical.expandall', '모든 범주 펼치기');
    vgCollapseAll: Result := SLangDef('action.vertical.collapseall', '모든 범주 접기');
    vgShowCategories: Result := SLangDef('action.vertical.showcategories', '범주별로 보기');
    vgFirstRecord: Result := SLangDef('action.vertical.firstrecord', '처음 레코드 열');
    vgPriorRecord: Result := SLangDef('action.vertical.priorrecord', '이전 레코드 열');
    vgNextRecord: Result := SLangDef('action.vertical.nextrecord', '다음 레코드 열');
    vgLastRecord: Result := SLangDef('action.vertical.lastrecord', '마지막 레코드 열');
  else
    Result := '';
  end;
end;

class function TVerticalGridAction.CommandIcon(ACommand: TVerticalGridCommand): string;
const
  Icons: array[TVerticalGridCommand] of string = ('', 'pen', 'copy', 'collapse', 'expand-all', 'collapse-all', 'group',
    'first', 'prev', 'next', 'last');
begin
  Result := Icons[ACommand];
end;

function TVerticalGridAction.TargetClass: TControlClass;
begin
  Result := TCustomVerticalGrid;
end;

procedure TVerticalGridAction.SetCommand(AValue: TVerticalGridCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TVerticalGridAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> vgNone) and inherited HandlesTarget(Target);
end;

{ is there a category that is closed (AIsClosed) or open }
function HasCategory(AGrid: TCustomVerticalGrid; AIsClosed: Boolean): Boolean;
begin
  if AGrid.ShowCategories then
    for var I := 0 to AGrid.Rows.Count - 1 do
      if AGrid.Rows[I].Visible and (AGrid.Rows[I].Category <> '') and
        (AGrid.IsCategoryCollapsed(AGrid.Rows[I].Category) = AIsClosed) then
        Exit(True);
  Result := False;
end;

function TVerticalGridAction.CanDo(AGrid: TCustomVerticalGrid): Boolean;
begin
  if AGrid = nil then
    Exit(False);
  var HasRow := (AGrid.Row >= 0) and (AGrid.Row < AGrid.Rows.Count);
  var Last := TVerticalAccess(AGrid).EffectiveRecordCount - 1;
  case FCommand of
    vgEdit: Result := HasRow and not AGrid.ReadOnly and not AGrid.Rows[AGrid.Row].ReadOnly and not AGrid.IsEditing;
    vgCopyAll: Result := AGrid.Rows.Count > 0;
    vgCollapseCategory:
      Result := HasRow and AGrid.ShowCategories and (AGrid.Rows[AGrid.Row].Category <> '') and
        not AGrid.IsCategoryCollapsed(AGrid.Rows[AGrid.Row].Category);
    vgExpandAll: Result := HasCategory(AGrid, True);
    vgCollapseAll: Result := HasCategory(AGrid, False);
    vgShowCategories: Result := True;
    vgFirstRecord, vgPriorRecord: Result := AGrid.RecordIndex > 0;
    vgNextRecord, vgLastRecord: Result := AGrid.RecordIndex < Last;
  else
    Result := False;
  end;
end;

procedure TVerticalGridAction.UpdateTarget(Target: TObject);
begin
  var Grid := TCustomVerticalGrid(ResolveTarget(Target));
  Enabled := CanDo(Grid);
  Checked := (FCommand = vgShowCategories) and Assigned(Grid) and Grid.ShowCategories;
end;

procedure TVerticalGridAction.ExecuteTarget(Target: TObject);
begin
  var Grid := TCustomVerticalGrid(ResolveTarget(Target));
  if not CanDo(Grid) then
    Exit;
  case FCommand of
    vgEdit: Grid.BeginEdit(Grid.Row, Grid.RecordIndex);
    vgCopyAll: Grid.CopyAllToClipboard;
    vgCollapseCategory: Grid.SetCategoryCollapsed(Grid.Rows[Grid.Row].Category, True);
    vgExpandAll, vgCollapseAll:
      for var I := 0 to Grid.Rows.Count - 1 do
        Grid.SetCategoryCollapsed(Grid.Rows[I].Category, FCommand = vgCollapseAll);
    vgShowCategories: Grid.ShowCategories := not Grid.ShowCategories;
    vgFirstRecord: Grid.RecordIndex := 0;
    vgPriorRecord: Grid.RecordIndex := Grid.RecordIndex - 1;
    vgNextRecord: Grid.RecordIndex := Grid.RecordIndex + 1;
    vgLastRecord: Grid.RecordIndex := TVerticalAccess(Grid).EffectiveRecordCount - 1;
  end;
end;

class function TVerticalGridAction.Bind(AClient: TObject; AGrid: TCustomVerticalGrid;
  ACommand: TVerticalGridCommand): TVerticalGridAction;
begin
  Result := TVerticalGridAction.Create(ActionOwner(AClient, AGrid));
  Result.Control := AGrid;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
