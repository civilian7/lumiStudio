/// <summary>
///   <see cref="TGrid"/> 를 대상으로 하는 표준 액션 모음.
/// </summary>
/// <remarks>
///   주의: <c>Vcl.StdActns</c> 에서 떼어낸 것이다 — 거기 있으면 기본 액션을 쓰려는 것만으로
///   <c>Vcl.Grid</c>(12,000 줄)가 딸려 온다. 액션은 컨트롤을 <b>거들</b> 뿐이므로 컨트롤과
///   같은 패키지에 두는 것이 맞다.
/// </remarks>
unit Vcl.GridActions;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.CommandManager,
  Vcl.Grid;
{$ENDREGION}

type
  /// <summary>그리드를 대상으로 하는 액션의 베이스.</summary>
  TCustomGridAction = class(TControlAction)
  protected
    function TargetClass: TControlClass; override;
    /// <summary>대상 그리드. 없으면 nil.</summary>
    function GridTarget(ATarget: TObject): TGrid;
  end;

  /// <summary>그리드의 모든 행을 선택한다.</summary>
  TGridSelectAllAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>행 선택 모드에서는 모든 표시 행을, 셀 선택 모드에서는 전체 셀 범위를 선택한다.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>그리드의 모든 컬럼 필터를 해제한다. 필터가 없으면 자동으로 비활성된다.</summary>
  TGridClearFiltersAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>컬럼 체크리스트, 필터 행, 필터 빌더의 조건을 모두 해제한다.</summary>
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>대상 그리드에 활성 필터가 있을 때만 액션을 활성화한다.</summary>
    procedure UpdateTarget(Target: TObject); override;
  end;

  /// <summary>그리드를 인쇄한다.</summary>
  TGridPrintAction = class(TCustomGridAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>행이 있으면 그리드의 컴포넌트 이름을 제목으로 사용해 인쇄한다.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>그리드 액션의 명령 — 없음 + <c>TGridCommandKind</c> 와 같은 순서.</summary>
  /// <remarks>주의: <c>TGridCommandKind</c> 에 항목을 더하면 여기에도 <b>같은 자리</b>에 더한다. 서수로 잇기 때문이며,
  /// 개수가 어긋나면 컴파일이 멈춘다.</remarks>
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
    gaMoveRowLast
  );

  /// <summary>
  ///   그리드 명령(찾기·필터·행 추가/삭제/이동·내보내기·인쇄·레이아웃 …)을 <see cref="Command"/> 하나로 고르는 액션.
  /// </summary>
  /// <remarks>
  ///   툴바(<c>TGridToolBar</c>)와 <b>같은 명령</b>을 돈다 — 사용 가능 여부·체크 상태·실행이 한 곳(<c>TGridCommandSet</c>)에서 나온다.
  ///   <see cref="TControlAction.Control"/> 을 비워 두면 포커스를 가진 그리드에 적용된다.
  ///   <para>주의: 그리드마다 명령 묶음을 <b>하나만</b> 만들어 그 그리드를 가리키는 액션들이 함께 쓴다. 그리드가 해제되면 묶음도 풀린다.</para>
  /// </remarks>
  TGridAction = class(TCustomGridAction)
  private
    FCommand: TGridActionCommand;
    procedure SetCommand(AValue: TGridActionCommand);
    function  ResolveCommand(ATarget: TObject): TCommand;
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>붙여넣기·행 삭제·엑셀 가져오기는 고정했거나 포커스가 있는 그리드에만 한다.</summary>
    function  NeedsChosenTarget: Boolean; override;
    /// <summary>명령이 정해졌고 대상 그리드가 있으면 True.</summary>
    function  HandlesTarget(Target: TObject): Boolean; override;
    /// <summary>명령의 사용 가능·표시·체크 상태를 액션에 옮긴다.</summary>
    procedure UpdateTarget(Target: TObject); override;
    /// <summary>대상 그리드에 명령을 수행한다.</summary>
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>명령 종류의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TGridActionCommand): string; static;
    /// <summary>명령 종류의 기본 아이콘(툴바와 같은 것).</summary>
    class function CommandIcon(ACommand: TGridActionCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다 — 코드로 붙이는 한 줄.</summary>
    /// <param name="AClient">액션을 받을 쪽(<c>Action</c> 속성이 있는 것).</param>
    /// <param name="AGrid">대상 그리드. <c>nil</c> 이면 포커스를 가진 그리드.</param>
    /// <param name="ACommand">수행할 명령.</param>
    /// <returns>만든 액션. 받는 쪽의 주인(폼)이 소유한다.</returns>
    class function Bind(AClient: TObject; AGrid: TCustomGrid;
      ACommand: TGridActionCommand): TGridAction; static;
  published
    /// <summary>수행할 그리드 명령. 고르면 캡션·힌트가 비어 있거나 기본값일 때 그 명령의 것으로 채워진다.</summary>
    property Command: TGridActionCommand read FCommand write SetCommand default gaNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Vcl.Menus,   // TextToShortCut
  Vcl.GridCommands,
  System.Lang;
{$ENDREGION}

{$IF Ord(High(TGridActionCommand)) <> Ord(High(TGridCommandKind)) + 1}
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
  if ACommand <> gaNone then
  begin
    Result := TGridCommandSet.CommandCaption(KindOf(ACommand));
  end;
end;

class function TGridAction.CommandIcon(ACommand: TGridActionCommand): string;
begin
  Result := '';
  if ACommand <> gaNone then
  begin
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
  if FCommand = gaNone then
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
  Result := FCommand in [gaPaste, gaDeleteRow, gaImportXlsx];
end;

function TGridAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> gaNone) and inherited HandlesTarget(Target);
end;

procedure TGridAction.UpdateTarget(Target: TObject);
begin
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

initialization

finalization
  FreeAndNil(GHub);

end.
