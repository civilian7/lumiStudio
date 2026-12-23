/// <summary>
///   TGridToolBar — TToolBar 를 상속한, TGrid 조작 전용 툴바.
///   <c>Grid</c> 에 그리드를 지정하면 찾기·필터·복사·내보내기·인쇄·그룹 조작이 그 그리드를
///   대상으로 동작합니다. 버튼의 활성/체크 상태는 그리드 상태를 따라 자동으로 갱신됩니다.
/// </summary>
/// <remarks>
///   주의: 행동은 <see cref="Vcl.GridCommands"/> 의 명령이 들고, 이 클래스는 <b>배치만</b> 한다.
///   같은 명령을 메뉴·리본에 올리려면 <see cref="Commands"/> 로 꺼내 쓰면 된다.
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
  /// <summary>툴바 버튼(아이콘) 크기. small/medium/large = 16/24/32px(96DPI).</summary>
  TGridButtonSize = (
    gbsSmall,
    gbsMedium,
    gbsLarge
  );

  /// <summary>TGrid 조작 툴바. Grid 를 지정하고 VisibleButtons 로 표시할 버튼을 고릅니다.</summary>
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
    /// <summary>드롭다운 하위 항목이 실행할 본문을 만든다.</summary>
    /// <remarks>
    ///   주의: 루프 안에서 선언한 변수를 클로저가 캡처하면 반복마다 <b>같은 슬롯</b>을 보아 마지막
    ///   값만 남는다(CSV 를 눌러도 XLSX 가 저장된다). 파라미터로 받은 것만이 호출마다 독립적이다.
    /// </remarks>
    /// <param name="ACommand">이 항목이 실행할 명령.</param>
    /// <returns>그 명령 하나만 붙들고 있는 실행 본문.</returns>
    function  MakeCommandProc(ACommand: TCommand): TProc;
    procedure RebuildButtons;
    procedure RebuildCommands;
    procedure SetButtonSize(AValue: TGridButtonSize);
    procedure SetGrid(AValue: TCustomGrid);
    procedure SetOnAfterAddRow(AValue: TGridRowAddedEvent);
    procedure SetOnRefresh(AValue: TNotifyEvent);
    procedure SetVisibleButtons(AValue: TGridCommandKinds);
  protected
    /// <summary>대상 그리드가 해제되면 참조를 정리합니다.</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>DFM 스트리밍이 끝난 뒤 버튼을 만듭니다(로딩 중에는 만들지 않습니다).</summary>
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   종류로 명령을 얻습니다. 메뉴·리본에 같은 명령을 올리거나 캡션을 바꿀 때 씁니다.
    /// </summary>
    /// <param name="AKind">명령 종류.</param>
    /// <returns>명령 객체. <see cref="Grid"/> 가 없으면 nil.</returns>
    /// <remarks>
    ///   주의: 여기서 얻은 참조는 <see cref="Grid"/> 를 바꾸거나 nil 로 되돌리는 순간 <b>해제된다</b>
    ///   (명령 매니저가 소유한다). 메뉴 항목 등에 오래 보관하지 말고, 필요할 때마다 다시 얻어라.
    /// </remarks>
    property Commands[AKind: TGridCommandKind]: TCommand read GetCommand;

    /// <summary>
    ///   이 툴바가 보유한 명령 매니저를 알립니다(<c>ICommandScope</c>).
    /// </summary>
    /// <remarks>
    ///   주의: 툴바 아이템은 이름으로 명령을 되찾는다(<c>FindNamedCommand</c>). 그 탐색이
    ///   Owner 사슬의 <c>ICommandScope</c> 를 보므로, 이것을 노출하지 않으면 우리 명령이
    ///   전역에도 없어 버튼이 빈 칸이 되고 클릭이 조용히 무시된다.
    /// </remarks>
    /// <returns>이 툴바 전용 명령 매니저.</returns>
    function  CommandScope: TCommandManager;
  published
    /// <summary>이 툴바가 조작할 대상 그리드.</summary>
    property Grid: TCustomGrid read FGrid write SetGrid;
    /// <summary>표시할 버튼 집합. 기본은 자주 쓰는 것만입니다.</summary>
    /// <remarks>
    ///   행 편집 툴바로 쓰려면 <c>GRID_ROW_EDIT_COMMANDS</c>(행 추가·삭제·이동)를 넣습니다.
    ///   버튼은 집합에 넣은 순서가 아니라 <c>TGridCommandKind</c> 순서로 놓입니다.
    /// </remarks>
    property VisibleButtons: TGridCommandKinds read FVisibleButtons write SetVisibleButtons
      default [gcFind, gcFilterRow, gcClearFilter, gcCopy,
               gcExportCsv, gcPrint, gcExpandAll, gcCollapseAll, gcClearGroup];
    /// <summary>버튼(아이콘) 크기. 16/24/32px. 기본: gbsSmall(16).</summary>
    /// <remarks>
    ///   주의: 기본이 16 인 이유는 <see cref="TToolBar"/> 의 기본 <c>IconSize</c> 가 16 이기
    ///   때문이다 — 한 화면에 다른 툴바와 나란히 놓였을 때 혼자 커 보이지 않아야 한다.
    /// </remarks>
    property ButtonSize: TGridButtonSize read FButtonSize write SetButtonSize default gbsSmall;
    /// <summary>
    ///   행 추가 버튼이 행을 만든 직후 발생합니다. 넘어오는 행은 <b>데이터</b> 인덱스입니다.
    /// </summary>
    /// <remarks>
    ///   기본값을 채우거나 커서를 새 행으로 옮길 때 씁니다. 버튼은 커서를 스스로 옮기지 않습니다 —
    ///   정렬·필터 중에는 데이터 행과 화면 행이 달라서입니다.
    /// </remarks>
    property OnAfterAddRow: TGridRowAddedEvent read FOnAfterAddRow write SetOnAfterAddRow;
    /// <summary>
    ///   데이터를 다시 읽어야 할 때 발생합니다. 연결하지 않으면 새로고침 버튼이 나타나지 않습니다.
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
