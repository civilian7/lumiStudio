/// <summary><c>TVerticalGrid</c> 의 액션 — 편집, 표 전체 복사, 범주 접기·펼치기, 레코드 이동.</summary>
unit Vcl.VerticalGridActions;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.VerticalGrid;
{$ENDREGION}

type
  /// <summary>세로 그리드 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TVerticalGridCommand = (vgNone, vgEdit, vgCopyAll, vgCollapseCategory, vgExpandAll, vgCollapseAll, vgShowCategories,
    vgFirstRecord, vgPriorRecord, vgNextRecord, vgLastRecord);

  /// <summary>세로 그리드에 하는 액션. <c>TDBVerticalGrid</c> 에도 쓴다.</summary>
  /// <remarks>레코드 이동은 레코드 열이 여럿일 때의 현재 열을 옮긴다. 데이터셋의 레코드를 옮기려면 <c>TDataSetAction</c> 을 쓴다.</remarks>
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
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TVerticalGridCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TVerticalGridCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; AGrid: TCustomVerticalGrid; ACommand: TVerticalGridCommand): TVerticalGridAction; static;
  published
    /// <summary>세로 그리드 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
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
