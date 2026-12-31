/// <summary>
///   TGridToolBar: a toolbar dedicated to operating TGrid, inherited from TToolBar.
///   Assign a grid to <c>Grid</c> and find, filter, copy, export, print and group operations act on that grid.
///   The enabled/checked state of the buttons updates automatically to follow the grid state.
/// </summary>
/// <remarks>
///   Warning: the behavior is held by the commands of <see cref="Vcl.GridCommands"/>; this class only does layout.
///   To put the same command on a menu or ribbon, take it out with <see cref="Commands"/>.
/// </remarks>
unit Vcl.GridToolBar;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.CommandManager,
  Vcl.Bar,
  Vcl.Grid,
  Vcl.GridCommands;
{$ENDREGION}

type
  /// <summary>Toolbar button (icon) size. small/medium/large = 16/24/32px (96 DPI).</summary>
  TGridButtonSize = (
    gbsSmall,
    gbsMedium,
    gbsLarge
  );

  /// <summary>TGrid operation toolbar. Assign Grid and pick the buttons to show with VisibleButtons.</summary>
  [ComponentPlatforms(pfidWindows)]
  TGridToolBar = class(TToolBar, ICommandScope)
  private
    FButtonSize: TGridButtonSize;
    FCommandSet: TGridCommandSet;
    FGrid: TCustomGrid;
    FManager: TCommandManager;
    FOwnedItems: TList<TToolItem>;
    FVisibleButtons: TGridCommandKinds;

    FLangObserver: Integer;

    FOnAfterAddRow: TGridRowAddedEvent;
    FOnRefresh: TNotifyEvent;
    procedure ClearOwnedItems;
    function  GetCommand(AKind: TGridCommandKind): TCommand;
    /// <summary>Makes the body a drop-down sub item runs.</summary>
    /// <remarks>
    ///   Warning: if a closure captures a variable declared inside a loop, every iteration sees the same slot
    ///   and only the last value remains (pressing CSV saves XLSX). Only what is received as a parameter is
    ///   independent per call.
    /// </remarks>
    /// <param name="ACommand">Command this item will run.</param>
    /// <returns>A body holding only that one command.</returns>
    function  MakeCommandProc(ACommand: TCommand): TProc;
    procedure RebuildButtons;
    procedure RebuildCommands;
    procedure SetButtonSize(AValue: TGridButtonSize);
    procedure SetGrid(AValue: TCustomGrid);
    procedure SetOnAfterAddRow(AValue: TGridRowAddedEvent);
    procedure SetOnRefresh(AValue: TNotifyEvent);
    procedure SetVisibleButtons(AValue: TGridCommandKinds);
  protected
    /// <summary>Clears the reference when the target grid is freed.</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>Creates the buttons after DFM streaming ends (not created while loading).</summary>
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Gets a command by kind. Used to put the same command on a menu or ribbon, or to change its caption.
    /// </summary>
    /// <param name="AKind">Command kind.</param>
    /// <returns>Command object. nil if there is no <see cref="Grid"/>.</returns>
    /// <remarks>
    ///   Warning: the reference obtained here is freed the moment <see cref="Grid"/> is changed or set back to
    ///   nil (the command manager owns it). Do not keep it for long in menu items etc.; get it again each time.
    /// </remarks>
    property Commands[AKind: TGridCommandKind]: TCommand read GetCommand;

    /// <summary>
    ///   Tells the command manager this toolbar holds (<c>ICommandScope</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: toolbar items look up commands by name (<c>FindNamedCommand</c>). That search looks at
    ///   <c>ICommandScope</c> along the Owner chain, so without exposing this our commands are not found globally
    ///   either, the buttons become blank and clicks are silently ignored.
    /// </remarks>
    /// <returns>Command manager dedicated to this toolbar.</returns>
    function  CommandScope: TCommandManager;
  published
    /// <summary>The target grid this toolbar operates on.</summary>
    property Grid: TCustomGrid read FGrid write SetGrid;
    /// <summary>Set of buttons to show. The default has only the frequently used ones.</summary>
    /// <remarks>
    ///   To use it as a row editing toolbar, add <c>GRID_ROW_EDIT_COMMANDS</c> (add, delete, move row).
    ///   Buttons are placed in <c>TGridCommandKind</c> order, not the order they were put in the set.
    /// </remarks>
    property VisibleButtons: TGridCommandKinds read FVisibleButtons write SetVisibleButtons
      default [gcFind, gcFilterRow, gcClearFilter, gcCopy,
               gcExportCsv, gcPrint, gcExpandAll, gcCollapseAll, gcClearGroup];
    /// <summary>Button (icon) size. 16/24/32px. Default: gbsSmall (16).</summary>
    /// <remarks>
    ///   Warning: the default is 16 because the default <c>IconSize</c> of <see cref="TToolBar"/> is 16 — placed next
    ///   to another toolbar on one screen, it must not look bigger by itself.
    /// </remarks>
    property ButtonSize: TGridButtonSize read FButtonSize write SetButtonSize default gbsSmall;
    /// <summary>
    ///   Fires right after the add row button creates a row. The row passed is a data index.
    /// </summary>
    /// <remarks>
    ///   Use it to fill defaults or move the cursor to the new row. The button does not move the cursor itself —
    ///   during sort or filter, data rows and screen rows differ.
    /// </remarks>
    property OnAfterAddRow: TGridRowAddedEvent read FOnAfterAddRow write SetOnAfterAddRow;
    /// <summary>
    ///   Fires when the data must be read again. If not connected, the refresh button does not appear.
    /// </summary>
    property OnRefresh: TNotifyEvent read FOnRefresh write SetOnRefresh;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  { 내보내기 셋은 드롭다운 하나로 묶는다 — 툴바 폭을 셋이나 먹을 만큼 자주 쓰지 않는다. }
  EXPORT_KINDS = [gcExportCsv, gcExportHtml, gcExportXlsx];

  { 구분선을 넣을 자리 — 이 종류 <b>앞</b>에 하나 넣는다. }
  SEPARATOR_BEFORE = [gcCopy, gcExpandAll, gcSaveLayout];

  { 행 이동 넷은 한 묶음이다 — 그중 처음 보이는 것 앞에 구분선 하나. }
  MOVE_KINDS = [gcMoveRowUp, gcMoveRowDown, gcMoveRowFirst, gcMoveRowLast];

{$REGION 'TGridToolBar'}

constructor TGridToolBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FOwnedItems := TList<TToolItem>.Create;
  FVisibleButtons := [gcFind, gcFilterRow, gcClearFilter, gcCopy,
    gcExportCsv, gcPrint, gcExpandAll, gcCollapseAll, gcClearGroup];
  { 주의: TToolBar 의 기본 IconSize 와 같은 16 으로 둔다 — 24 로 두면 같은 화면의 다른 툴바보다
    1.5배로 보여 줄이 맞지 않는다. 크게 쓰려면 앱이 ButtonSize 를 올린다. }
  FButtonSize := gbsSmall;
  IconSize := 16;

  { 주의: 매니저는 자기 것을 든다 — 툴바마다 대상 그리드가 달라 같은 이름의 명령이 여럿 생긴다.
    생성자에서 스스로 Idle 훅에 등록되므로 상태 갱신은 매니저가 알아서 돌린다. }
  FManager := TCommandManager.Create(Self);

  { 주의: 캡션은 명령 등록 시점에 한 번 정해지고 버튼은 그것을 복사해 간다 — 언어를 바꿔도
    스스로 바뀌지 않는다. 그리드 본체는 그릴 때마다 SLang 을 읽어 즉시 따라오는데
    툴바만 옛 언어로 남으면 같은 화면에 두 언어가 섞인다. }
  FLangObserver := RegisterLanguageObserver(
    procedure
    begin
      if Assigned(FCommandSet) then
      begin
        FCommandSet.RefreshCaptions;
      end;

      RebuildButtons;
    end);
end;

destructor TGridToolBar.Destroy;
begin
  { 주의: 옵저버부터 끊는다 — 콜백이 이 인스턴스를 캡처하고 있어 남겨 두면 해제된 툴바를
    다시 그리려 든다. }
  UnregisterLanguageObserver(FLangObserver);

  FreeAndNil(FCommandSet);
  FreeAndNil(FManager);
  FreeAndNil(FOwnedItems);

  inherited;
end;

procedure TGridToolBar.ClearOwnedItems;
begin
  { 주의: Items.Clear 를 쓰면 앱이 AddButton 으로 얹은 버튼까지 날아간다 —
    우리가 만든 것만 지운다. }
  for var I := FOwnedItems.Count - 1 downto 0 do
  begin
    FOwnedItems[I].Free;
  end;

  FOwnedItems.Clear;
end;

function TGridToolBar.CommandScope: TCommandManager;
begin
  Result := FManager;
end;

function TGridToolBar.GetCommand(AKind: TGridCommandKind): TCommand;
begin
  Result := nil;

  if Assigned(FCommandSet) then
  begin
    Result := FCommandSet.Command(AKind);
  end;
end;

procedure TGridToolBar.Loaded;
begin
  inherited;

  RebuildCommands;
  RebuildButtons;
end;

function TGridToolBar.MakeCommandProc(ACommand: TCommand): TProc;
begin
  Result :=
    procedure
    begin
      ACommand.Execute;
    end;
end;

procedure TGridToolBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation = opRemove) and (AComponent = FGrid) then
  begin
    FGrid := nil;
    RebuildCommands;
    RebuildButtons;
  end;
end;

procedure TGridToolBar.RebuildButtons;
begin
  { 주의: 디자인타임에는 버튼을 만들지 않는다 — Items 가 published 라 .dfm 에 저장되고, 실행 시
    스트리밍된 것 위에 다시 만들어 두 벌이 된다. csLoading 중에도 마찬가지다. }
  if (csDestroying in ComponentState) or (csDesigning in ComponentState) or
     (csLoading in ComponentState) then
  begin
    Exit;
  end;

  ClearOwnedItems;

  if not Assigned(FCommandSet) then
  begin
    Invalidate;

    Exit;
  end;

  var LExportAdded := False;
  var LMoveAdded := False;

  for var LKind := Low(TGridCommandKind) to High(TGridCommandKind) do
  begin
    if not (LKind in FVisibleButtons) then
    begin
      Continue;
    end;

    var LSeparate := LKind in SEPARATOR_BEFORE;
    if (LKind in MOVE_KINDS) and not LMoveAdded then
    begin
      LMoveAdded := True;
      LSeparate := True;
    end;

    if LSeparate and (FOwnedItems.Count > 0) then
    begin
      FOwnedItems.Add(AddSeparator);
    end;

    if LKind in EXPORT_KINDS then
    begin
      { 내보내기 셋 중 하나라도 켜져 있으면 드롭다운을 한 번만 만들고, 켜진 것만 담는다. }
      if LExportAdded then
      begin
        Continue;
      end;

      LExportAdded := True;

      var LDrop := AddDropdown(TGridCommandSet.ExportGroupCaption);
      LDrop.IconName := 'export';
      FOwnedItems.Add(LDrop);

      for var LExp := gcExportCsv to gcExportXlsx do
      begin
        if not (LExp in FVisibleButtons) then
        begin
          Continue;
        end;

        var LCmd := FCommandSet.Command(LExp);
        LDrop.SubItems.Add(LCmd.Caption, MakeCommandProc(LCmd), LCmd.IconName);
      end;

      Continue;
    end;

    var LCmd := FCommandSet.Command(LKind);
    var LItem := AddButton(LCmd);
    { 주의: Caption/Hint 를 직접 채운다 — AddButton(TCommand) 는 이름만 저장하고, 툴팁과
      오버플로 라벨은 아이템의 원시 필드를 본다. 비워 두면 툴팁이 아예 안 뜨고 오버플로
      메뉴에는 아이콘 이름(search·eraser …)이 그대로 나온다. DisplayStyle 은 기본이
      dsIconOnly 라 캡션을 채워도 화면에는 아이콘만 나온다. }
    LItem.Caption := LCmd.Caption;
    LItem.Hint := LCmd.Hint;
    FOwnedItems.Add(LItem);
  end;

  Invalidate;
end;

procedure TGridToolBar.RebuildCommands;
begin
  FreeAndNil(FCommandSet);

  if not Assigned(FGrid) then
  begin
    Exit;
  end;

  FCommandSet := TGridCommandSet.Create(FGrid, FManager);
  FCommandSet.OnRefresh := FOnRefresh;
  FCommandSet.OnAfterAddRow := FOnAfterAddRow;
end;

procedure TGridToolBar.SetButtonSize(AValue: TGridButtonSize);
const
  CSizePx: array[TGridButtonSize] of Integer = (16, 24, 32);
begin
  if FButtonSize = AValue then
  begin
    Exit;
  end;

  FButtonSize := AValue;
  IconSize := CSizePx[AValue];   { TToolBar 가 Height 를 자동 조정 }
end;

procedure TGridToolBar.SetGrid(AValue: TCustomGrid);
begin
  if FGrid = AValue then
  begin
    Exit;
  end;

  if Assigned(FGrid) then
  begin
    FGrid.RemoveFreeNotification(Self);
  end;

  FGrid := AValue;

  if Assigned(FGrid) then
  begin
    FGrid.FreeNotification(Self);
  end;

  RebuildCommands;
  RebuildButtons;
end;

procedure TGridToolBar.SetOnAfterAddRow(AValue: TGridRowAddedEvent);
begin
  FOnAfterAddRow := AValue;

  if Assigned(FCommandSet) then
  begin
    FCommandSet.OnAfterAddRow := AValue;
  end;
end;

procedure TGridToolBar.SetOnRefresh(AValue: TNotifyEvent);
begin
  FOnRefresh := AValue;

  if Assigned(FCommandSet) then
  begin
    FCommandSet.OnRefresh := AValue;
  end;
end;

procedure TGridToolBar.SetVisibleButtons(AValue: TGridCommandKinds);
begin
  if FVisibleButtons = AValue then
  begin
    Exit;
  end;

  FVisibleButtons := AValue;
  RebuildButtons;
end;

{$ENDREGION}

end.
