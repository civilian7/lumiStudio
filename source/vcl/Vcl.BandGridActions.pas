/// <summary><c>TBandGrid</c> 의 액션 — 밴드 접기·펼치기.</summary>
unit Vcl.BandGridActions;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.BandGrid;
{$ENDREGION}

type
  /// <summary>밴드 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TBandGridCommand = (bnNone, bnCollapse, bnExpand, bnCollapseAll, bnExpandAll);

  /// <summary>밴드 그리드에서 현재 칸이 속한 밴드를, 또는 모든 밴드를 접고 펴는 액션. <c>TDBBandGrid</c> 에도 쓴다.</summary>
  TBandGridAction = class(TControlAction)
  private
    FCommand: TBandGridCommand;
    procedure SetCommand(AValue: TBandGridCommand);
    function BandHere(AGrid: TBandGrid): Integer;
    function CanDo(AGrid: TBandGrid): Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TBandGridCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TBandGridCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; AGrid: TBandGrid; ACommand: TBandGridCommand): TBandGridAction; static;
  published
    /// <summary>밴드 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TBandGridCommand read FCommand write SetCommand default bnNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

class function TBandGridAction.CommandCaption(ACommand: TBandGridCommand): string;
begin
  case ACommand of
    bnCollapse: Result := SLangDef('action.band.collapse', '밴드 접기');
    bnExpand: Result := SLangDef('action.band.expand', '밴드 펼치기');
    bnCollapseAll: Result := SLangDef('action.band.collapseall', '모든 밴드 접기');
    bnExpandAll: Result := SLangDef('action.band.expandall', '모든 밴드 펼치기');
  else
    Result := '';
  end;
end;

class function TBandGridAction.CommandIcon(ACommand: TBandGridCommand): string;
const
  Icons: array[TBandGridCommand] of string = ('', 'collapse', 'expand', 'collapse-all', 'expand-all');
begin
  Result := Icons[ACommand];
end;

function TBandGridAction.TargetClass: TControlClass;
begin
  Result := TBandGrid;
end;

procedure TBandGridAction.SetCommand(AValue: TBandGridCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TBandGridAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> bnNone) and inherited HandlesTarget(Target);
end;

{ around the current cell: the innermost band that can close, the outermost closed one to open; -1 }
function TBandGridAction.BandHere(AGrid: TBandGrid): Integer;
begin
  Result := -1;
  if (AGrid.Col < 0) or (AGrid.Col >= AGrid.Columns.Count) then
    Exit;
  var Band := AGrid.ColumnBand[AGrid.Col];
  { a wrong ParentIndex may go round }
  for var Step := 1 to AGrid.Bands.Count do
  begin
    if (Band < 0) or (Band >= AGrid.Bands.Count) then
      Exit;
    if FCommand = bnExpand then
    begin
      if AGrid.Bands[Band].Collapsed then
        Result := Band;
    end
    else if not AGrid.Bands[Band].Collapsed and AGrid.BandCanCollapse(Band) then
      Exit(Band);
    Band := AGrid.Bands[Band].ParentIndex;
  end;
end;

function TBandGridAction.CanDo(AGrid: TBandGrid): Boolean;
begin
  Result := False;
  if AGrid = nil then
    Exit;
  case FCommand of
    bnCollapse, bnExpand: Result := BandHere(AGrid) >= 0;
    bnCollapseAll:
      for var I := 0 to AGrid.Bands.Count - 1 do
        if not AGrid.Bands[I].Collapsed and AGrid.BandCanCollapse(I) then
          Exit(True);
    bnExpandAll:
      for var I := 0 to AGrid.Bands.Count - 1 do
        if AGrid.Bands[I].Collapsed then
          Exit(True);
  end;
end;

procedure TBandGridAction.UpdateTarget(Target: TObject);
begin
  Enabled := CanDo(TBandGrid(ResolveTarget(Target)));
end;

procedure TBandGridAction.ExecuteTarget(Target: TObject);
begin
  var Grid := TBandGrid(ResolveTarget(Target));
  if not CanDo(Grid) then
    Exit;
  case FCommand of
    bnCollapse, bnExpand: Grid.SetBandCollapsed(BandHere(Grid), FCommand = bnCollapse);
    bnCollapseAll:
      { which can close is asked before any does: one in a closed band no longer can }
      begin
        var Closing: TArray<Integer> := nil;
        for var I := 0 to Grid.Bands.Count - 1 do
          if not Grid.Bands[I].Collapsed and Grid.BandCanCollapse(I) then
            Closing := Closing + [I];
        for var Band in Closing do
          Grid.SetBandCollapsed(Band, True);
      end;
    bnExpandAll:
      for var I := 0 to Grid.Bands.Count - 1 do
        Grid.SetBandCollapsed(I, False);
  end;
end;

class function TBandGridAction.Bind(AClient: TObject; AGrid: TBandGrid; ACommand: TBandGridCommand): TBandGridAction;
begin
  Result := TBandGridAction.Create(ActionOwner(AClient, AGrid));
  Result.Control := AGrid;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
