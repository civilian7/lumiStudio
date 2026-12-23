/// <summary>
///   TGrid 를 대상으로 하는 명령 모음. 툴바·메뉴·리본이 <b>같은 명령</b>을 공유한다.
/// </summary>
/// <remarks>
///   주의: 툴바(<c>Vcl.GridToolBar</c>)와 나눠 둔 이유는 표현과 행동을 가르기 위해서다 — 툴바 없이
///   메뉴만 쓰는 앱도 이 유닛만 참조하면 된다. <c>TGridCommandSet.Create(AGrid,
///   Form.CommandScope)</c> 처럼 <see cref="TForm"/> 이 구현하는 <c>ICommandScope</c> 를
///   그대로 넘기면 툴바 없이도 메뉴에 명령을 올릴 수 있다.
///   주의: 단, 단축키는 공유하지 않는다 — 명령은 <c>ARegisterHotkey=False</c> 로 등록되므로
///   전역 단축키가 걸리지 않는다(그리드가 Ctrl+C·Ctrl+Z 를 KeyDown 에서 직접 처리한다).
/// </remarks>
unit Vcl.GridCommands;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.CommandManager,
  Vcl.Grid;
{$ENDREGION}

resourcestring
  SGridCmdFind = '찾기';
  SGridCmdFilterRow = '필터 행';
  SGridCmdFilterPanel = '필터 요약';
  SGridCmdFooter = '요약 줄';
  SGridCmdClearFilter = '필터 지우기';
  SGridCmdCopy = '복사';
  SGridCmdPaste = '붙여넣기';
  SGridCmdUndo = '실행 취소';
  SGridCmdRedo = '다시 실행';
  SGridCmdAddRow = '행 추가';
  SGridCmdDeleteRow = '행 삭제';
  SGridCmdSelectAll = '전체 선택';
  SGridCmdRefresh = '새로 고침';
  SGridCmdExpandAll = '모두 확장';
  SGridCmdCollapseAll = '모두 축소';
  SGridCmdClearGroup = '그룹 해제';
  SGridCmdSaveLayout = '배치 저장';
  SGridCmdLoadLayout = '배치 복원';
  SGridCmdAutoFit = '열 너비 맞춤';
  SGridCmdExportCsv = 'CSV 로 내보내기';
  SGridCmdExportHtml = 'HTML 로 내보내기';
  SGridCmdExportXlsx = 'Excel 로 내보내기';
  SGridCmdPrint = '인쇄 미리보기';
  SGridCmdImportXlsx = 'Excel 에서 가져오기';
  SGridCmdMoveRowUp = '위로 이동';
  SGridCmdMoveRowDown = '아래로 이동';
  SGridCmdMoveRowFirst = '맨 위로 이동';
  SGridCmdMoveRowLast = '맨 아래로 이동';
  SGridCmdExportGroup = '내보내기';
  SGridExportFilterCsv = 'CSV 파일 (*.csv)|*.csv';
  SGridExportFilterHtml = 'HTML 파일 (*.html)|*.html';
  SGridExportFilterXlsx = 'Excel 파일 (*.xlsx)|*.xlsx';
  SGridImportConfirm = '가져오면 지금 표의 내용과 컬럼이 모두 지워집니다. 계속할까요?';
  SGridLayoutFilter = '그리드 배치 (*.json)|*.json';

type
  /// <summary>그리드 명령 종류. 툴바의 <c>VisibleButtons</c> 도 이 열거형을 쓴다.</summary>
  TGridCommandKind = (
    gcFind,
    gcFilterRow,
    gcFilterPanel,
    gcFooter,
    gcClearFilter,
    gcCopy,
    gcPaste,
    gcUndo,
    gcRedo,
    gcAddRow,
    gcDeleteRow,
    gcSelectAll,
    gcRefresh,
    gcExpandAll,
    gcCollapseAll,
    gcClearGroup,
    gcSaveLayout,
    gcLoadLayout,
    gcAutoFit,
    gcExportCsv,
    gcExportHtml,
    gcExportXlsx,
    gcPrint,
    { 주의: 새 항목은 <끝에> 붙인다. 가운데 끼우면 뒤 항목의 서수가 밀려, VisibleButtons 를
      .dfm 에 저장해 둔 앱의 집합이 조용히 다른 버튼을 가리킨다. }
    gcImportXlsx,
    gcMoveRowUp,
    gcMoveRowDown,
    gcMoveRowFirst,
    gcMoveRowLast
  );
  /// <summary>툴바에 표시할 그리드 명령을 지정하는 집합. 행 편집처럼 관련 명령을 묶는 데도 쓴다.</summary>
  TGridCommandKinds = set of TGridCommandKind;

  /// <summary>행 추가 명령이 행을 만든 뒤 발생하는 이벤트.</summary>
  /// <param name="ASender">명령 세트(또는 그것을 든 툴바).</param>
  /// <param name="ADataRow">새 행의 <b>데이터</b> 인덱스.</param>
  TGridRowAddedEvent = procedure(ASender: TObject; ADataRow: Integer) of object;

const
  /// <summary>
  ///   행 편집 툴바 묶음 — 행 추가·삭제와 위·아래·맨 위·맨 아래 이동.
  ///   <c>TGridToolBar.VisibleButtons</c> 에 그대로 넣거나 다른 종류와 더해 쓴다.
  /// </summary>
  /// <remarks>
  ///   주의: 이동 명령은 그리드의 <c>AllowRowMove</c> 가 켜져 있어야 활성이 된다(기본 꺼짐).
  /// </remarks>
  GRID_ROW_EDIT_COMMANDS: TGridCommandKinds = [
    gcAddRow,
    gcDeleteRow,
    gcMoveRowUp,
    gcMoveRowDown,
    gcMoveRowFirst,
    gcMoveRowLast
  ];

type
  /// <summary>그리드 하나를 대상으로 명령을 만들어 명령 매니저에 등록한다.</summary>
  TGridCommandSet = class
  private
    FCommands: array[TGridCommandKind] of TCommand;
    { 매니저에 같은 이름이 이미 있어(다른 그리드의 세트) 이 세트가 따로 만들어 가진 명령. }
    FDetached: set of TGridCommandKind;
    FGrid: TCustomGrid;
    { 그리드 해제 통지를 받는 대리 — 세트는 컴포넌트가 아니다. }
    FGridWatch: TComponent;
    FManager: TCommandManager;

    FOnAfterAddRow: TGridRowAddedEvent;
    FOnRefresh: TNotifyEvent;
    procedure BuildEditCommands;
    procedure BuildGroupCommands;
    procedure BuildLayoutCommands;
    procedure BuildMoveCommands;
    procedure BuildOutputCommands;
    procedure BuildViewCommands;
    procedure ExportTo(AKind: TGridCommandKind);
    function  HasVisibleDataRow: Boolean;
    procedure ImportXlsx;
    function  LastMovableRow: Integer;
    function  Register(AKind: TGridCommandKind; AOnExecute: TProc): TCommand;
  public
    /// <summary>대상 그리드와 명령을 담을 매니저를 받아 명령을 등록한다.</summary>
    /// <param name="AGrid">대상 그리드. nil 이면 모든 명령이 비활성으로 남는다. 먼저 해제되면 세트는 그리드 없이 남는다.</param>
    /// <param name="AManager">명령을 담을 매니저. 보통 툴바가 자기 것을 넘긴다.</param>
    /// <remarks>
    ///   주의: 명령 이름은 그리드마다 같다(<c>grid.edit.copy</c> …). 한 매니저에 세트를 둘 올리면 두 번째 세트의 명령은
    ///   매니저에 들어가지 않고 세트가 따로 가진다 — <see cref="Command"/> 로 얻어 쓰면 제 그리드에 돌지만, 이름으로
    ///   찾는 메뉴는 첫 세트의 명령에 묶인다. 그리드마다 다른 매니저를 주는 것이 맞다.
    /// </remarks>
    constructor Create(AGrid: TCustomGrid; AManager: TCommandManager);
    /// <summary>
    ///   등록한 명령을 매니저에서 걷어낸다. 남겨 두면 다음 세트가 같은 이름으로 다시
    ///   등록할 때 매니저가 중복으로 보고 옛 명령(해제될 이 인스턴스를 캡처한 클로저)을
    ///   그대로 돌려준다.
    /// </summary>
    destructor Destroy; override;

    /// <summary>종류로 명령을 얻는다. 아직 만들어지지 않았으면 nil.</summary>
    function  Command(AKind: TGridCommandKind): TCommand;
    /// <summary>명령의 표시 캡션(번역 대상).</summary>
    class function CommandCaption(AKind: TGridCommandKind): string;
    /// <summary>명령 이름(<c>grid.view.find</c> 등).</summary>
    class function CommandName(AKind: TGridCommandKind): string;
    /// <summary>명령의 SVG 아이콘 이름(툴바와 같은 것).</summary>
    class function CommandIcon(AKind: TGridCommandKind): string;
    /// <summary>내보내기 묶음(드롭다운) 캡션. 개별 형식 캡션과 구분된다.</summary>
    class function ExportGroupCaption: string;
    /// <summary>
    ///   등록된 모든 명령의 캡션·힌트를 현재 언어로 다시 읽습니다. 캡션은 등록 시점에
    ///   한 번 정해지므로, 언어를 바꾼 뒤에는 이 메서드를 불러야 반영됩니다.
    /// </summary>
    /// <remarks>
    ///   주의: 버튼에 이미 얹힌 캡션까지 바뀌지는 않습니다 — 툴바처럼 캡션을 복사해 간 표현
    ///   계층은 이 호출 뒤에 스스로 다시 만들어야 합니다(<c>TGridToolBar</c> 는
    ///   언어 옵저버에서 이 메서드를 부른 뒤 버튼을 다시 만듭니다).
    /// </remarks>
    procedure RefreshCaptions;

    /// <summary>대상 그리드.</summary>
    property Grid: TCustomGrid read FGrid;

    /// <summary>
    ///   행 추가 명령이 행을 만든 직후 발생한다. 기본값을 채우거나 커서를 새 행으로 옮길 때 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 넘어오는 것은 <b>데이터</b> 행이다. 정렬·필터가 없으면 화면 행과 같지만, 걸려 있으면
    ///   <c>Row :=</c> 에 그대로 넣지 마라 — 명령이 커서를 스스로 옮기지 않는 것도 그 때문이다.
    /// </remarks>
    property OnAfterAddRow: TGridRowAddedEvent read FOnAfterAddRow write FOnAfterAddRow;
    /// <summary>데이터를 다시 읽어야 할 때 발생. 핸들러가 없으면 새로고침 명령이 숨는다.</summary>
    property OnRefresh: TNotifyEvent read FOnRefresh write FOnRefresh;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Lang,
  Vcl.TaskDialog,
  Vcl.Dialogs;
{$ENDREGION}

const
  { 주의: Vcl.Svg.pas 에 등록된 이름만 쓴다 — 없는 이름을 주면 버튼이 빈 칸으로 나온다.
    주의: 같은 뜻이라도 <b>획이 성긴 것</b>을 고른다. 툴바 아이콘은 16px 로 그려지므로 조각이
    많은 그림(select-all 의 점선 테두리 등)은 뭉개지고, 캔버스를 꽉 채우는 그림(comment ·
    header-toggle)은 옆 아이콘보다 무거워 보여 줄이 고르지 않다. }
  CMD_ICONS: array[TGridCommandKind] of string = (
    'search', 'filter', 'view', 'footer-toggle', 'eraser',
    'copy', 'edit-paste', 'undo', 'redo',
    'add', 'trash', 'check', 'refresh',
    'arrow-double-down', 'arrow-double-up', 'ungroup',
    'file-save', 'file-open', 'same-width',
    'export', 'globe', 'file-xlsx', 'report',
    { 주의: 'import' 아이콘은 SvgIcons 에 없다 — 지어내지 않고 가장 가까운 'file-open' 을 쓴다. }
    'file-open',
    { 주의: 'first'/'last' 는 가로 방향(◀|·|▶)이라 행 이동에 쓰면 뜻이 뒤집혀 보인다. }
    'arrow-up', 'arrow-down', 'arrow-double-up', 'arrow-double-down'
  );

  CMD_NAMES: array[TGridCommandKind] of string = (
    'grid.view.find', 'grid.view.filterrow', 'grid.view.filterpanel',
    'grid.view.footer', 'grid.view.clearfilter',
    'grid.edit.copy', 'grid.edit.paste', 'grid.edit.undo', 'grid.edit.redo',
    'grid.edit.addrow', 'grid.edit.deleterow', 'grid.edit.selectall', 'grid.edit.refresh',
    'grid.group.expandall', 'grid.group.collapseall', 'grid.group.clear',
    'grid.layout.save', 'grid.layout.load', 'grid.layout.autofit',
    'grid.export.csv', 'grid.export.html', 'grid.export.xlsx', 'grid.output.print',
    'grid.import.xlsx',
    'grid.row.moveup', 'grid.row.movedown', 'grid.row.movefirst', 'grid.row.movelast'
  );

type
  { 그리드가 먼저 해제되면 세트의 그리드 참조를 거둔다. }
  TGridCommandWatch = class(TComponent)
  private
    FSet: TGridCommandSet;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

procedure TGridCommandWatch.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if (Operation = opRemove) and Assigned(FSet) and (AComponent = FSet.FGrid) then
  begin
    FSet.FGrid := nil;
  end;
end;

{$REGION 'TGridCommandSet'}

constructor TGridCommandSet.Create(AGrid: TCustomGrid; AManager: TCommandManager);
begin
  inherited Create;

  FGrid := AGrid;
  FManager := AManager;

  { 주의: 세트는 폼의 명령 범위처럼 그리드보다 오래 사는 매니저에 올라갈 수 있다 — 프레임·탭과 함께 그리드가
    먼저 해제되면 다음 유휴 갱신의 술어가 해제된 그리드를 읽었다. }
  if Assigned(FGrid) then
  begin
    var LWatch := TGridCommandWatch.Create(nil);
    LWatch.FSet := Self;
    FGridWatch := LWatch;
    FGrid.FreeNotification(LWatch);
  end;

  BuildViewCommands;
  BuildEditCommands;
  BuildGroupCommands;
  BuildLayoutCommands;
  BuildOutputCommands;
  BuildMoveCommands;
end;

destructor TGridCommandSet.Destroy;
begin
  { 주의: 등록한 명령을 매니저에서 걷어낸다 — 남겨 두면 다음 세트가 같은 이름으로 Add 할 때
    매니저가 "중복"이라며 옛 명령을 돌려주고(Vcl.CommandManager.pas TCommandManager.Add), 그
    실행 클로저는 이미 해제된 이 객체를 붙들고 있어 두 번째 Grid 지정부터 엉뚱한
    그리드를 건드리거나 죽는다. }
  for var LKind := Low(TGridCommandKind) to High(TGridCommandKind) do
  begin
    if not Assigned(FCommands[LKind]) then
    begin
      Continue;
    end;

    if LKind in FDetached then
    begin
      FCommands[LKind].Free;
    end
    else
    if Assigned(FManager) then
    begin
      FManager.Remove(CommandName(LKind));
    end;

    FCommands[LKind] := nil;
  end;

  if Assigned(FGridWatch) then
  begin
    if Assigned(FGrid) then
    begin
      FGrid.RemoveFreeNotification(FGridWatch);
    end;

    FreeAndNil(FGridWatch);
  end;

  inherited;
end;

procedure TGridCommandSet.BuildEditCommands;
begin
  var LCopy := Register(gcCopy,
    procedure
    begin
      FGrid.CopyToClipboard;
    end);
  LCopy.EnabledPredicate :=
    function: Boolean
    begin
      { 주의: "선택이 있는가"로는 가를 수 없다 — 셀 선택 모드에서는 늘 셀 하나가 잡혀 있다. }
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;

  var LPaste := Register(gcPaste,
    procedure
    begin
      FGrid.PasteFromClipboard;
    end);
  LPaste.EnabledPredicate :=
    function: Boolean
    begin
      { 주의: gdmInternal 로 제한하지 않는다 — PasteFromClipboard 는 가상 모드에서도
        SetCell 을 거쳐 OnSetCellText 로 값을 넘긴다(Vcl.Grid.pas SetCell). 앱이 그
        이벤트를 안 달았으면 조용히 아무 셀도 안 바뀔 뿐, 막을 이유가 아니다. }
      Result := Assigned(FGrid) and not (goReadOnly in FGrid.Options);
    end;

  var LUndo := Register(gcUndo,
    procedure
    begin
      FGrid.Undo;
    end);
  LUndo.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanUndo;
    end;

  var LRedo := Register(gcRedo,
    procedure
    begin
      FGrid.Redo;
    end);
  LRedo.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanRedo;
    end;

  var LAdd := Register(gcAddRow,
    procedure
    begin
      { 주의: AddRow 는 데이터 인덱스를 돌려주는데 Row 는 뷰 인덱스다 — 그대로 대입하면 정렬
        상태에서 커서가 엉뚱한 행으로 뛴다. 추가만 하고 커서는 건드리지 않는다.
        주의: AddEditableRow 로 만든다 — 변경 추적 중인 그리드에서 AddRow 로 늘린 행은 저장할 때
        INSERT 가 빠진다(추적이 꺼져 있으면 AddRow 와 같다). }
      var LRow := FGrid.AddEditableRow;
      if (LRow >= 0) and Assigned(FOnAfterAddRow) then
      begin
        FOnAfterAddRow(Self, LRow);
      end;
    end);
  LAdd.EnabledPredicate :=
    function: Boolean
    begin
      { 주의: 가상 모드(gdmVirtual)에서는 AddRow 가 -1 만 돌려주고 아무 일도 안 한다
        (Vcl.Grid.pas AddRow) — 눌러도 반응 없는 버튼을 활성으로 두지 않는다. }
      Result := Assigned(FGrid) and not (goReadOnly in FGrid.Options) and (FGrid.DataMode = gdmInternal);
    end;

  var LDel := Register(gcDeleteRow,
    procedure
    begin
      { 주의: DeleteRow 는 데이터 행을 받고 Row 는 뷰 행이다 — 정렬·필터 상태에서 엉뚱한
        레코드가 지워지는 것을 막으려면 DeleteCurrentRow 로 변환을 거쳐야 한다. }
      FGrid.DeleteCurrentRow;
    end);
  LDel.EnabledPredicate :=
    function: Boolean
    begin
      { 주의: 가상 모드에서는 DeleteRow 도 조용히 빠진다 — AddRow 와 같은 이유로 gdmInternal 만 허용한다. }
      Result := Assigned(FGrid) and not (goReadOnly in FGrid.Options) and (FGrid.DataMode = gdmInternal) and
        (FGrid.Row >= 0) and not FGrid.IsNewItemRow(FGrid.Row) and (FGrid.MapRow(FGrid.Row) >= 0);
    end;

  var LSel := Register(gcSelectAll,
    procedure
    begin
      FGrid.SelectAll;
    end);
  LSel.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;

  var LRefresh := Register(gcRefresh,
    procedure
    begin
      FOnRefresh(FGrid);
    end);
  { 주의: 그리드는 데이터 출처를 모른다 — 앱이 핸들러를 달지 않으면 버튼 자체를 감춘다
    (마스터-디테일이 OnGetDetailCount 유무로 켜지는 것과 같은 규칙). }
  LRefresh.VisiblePredicate :=
    function: Boolean
    begin
      Result := Assigned(FOnRefresh);
    end;
  LRefresh.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and Assigned(FOnRefresh);
    end;
end;

procedure TGridCommandSet.BuildGroupCommands;
begin
  var LExpand := Register(gcExpandAll,
    procedure
    begin
      FGrid.ExpandAllGroups;
    end);
  LExpand.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.IsGrouped;
    end;

  var LCollapse := Register(gcCollapseAll,
    procedure
    begin
      FGrid.CollapseAllGroups;
    end);
  LCollapse.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.IsGrouped;
    end;

  var LClear := Register(gcClearGroup,
    procedure
    begin
      FGrid.ClearGrouping;
    end);
  LClear.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.IsGrouped;
    end;
end;

procedure TGridCommandSet.BuildLayoutCommands;
begin
  var LSave := Register(gcSaveLayout,
    procedure
    begin
      var LDlg := TSaveDialog.Create(nil);
      try
        LDlg.DefaultExt := 'json';
        LDlg.Filter := SRes(@SGridLayoutFilter);
        LDlg.FileName := 'grid_layout.json';

        if not LDlg.Execute then
        begin
          Exit;
        end;

        TFile.WriteAllText(LDlg.FileName, FGrid.SaveLayout, TEncoding.UTF8);
      finally
        LDlg.Free;
      end;
    end);
  LSave.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;

  var LLoad := Register(gcLoadLayout,
    procedure
    begin
      var LDlg := TOpenDialog.Create(nil);
      try
        LDlg.DefaultExt := 'json';
        LDlg.Filter := SRes(@SGridLayoutFilter);

        if not LDlg.Execute then
        begin
          Exit;
        end;

        FGrid.LoadLayout(TFile.ReadAllText(LDlg.FileName, TEncoding.UTF8));
      finally
        LDlg.Free;
      end;
    end);
  LLoad.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;

  var LFit := Register(gcAutoFit,
    procedure
    begin
      for var I := 0 to FGrid.Columns.Count - 1 do
      begin
        FGrid.AutoFitColumn(I);
      end;
    end);
  LFit.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and (FGrid.Columns.Count > 0);
    end;
end;

procedure TGridCommandSet.BuildMoveCommands;
begin
  { 주의: 이동은 그리드의 MoveCurrentRow 를 거친다 — 실행취소 기록·편집 확정·커서 따라가기·
    정렬/필터/그룹 중 거절이 모두 거기 있다. 여기서 MoveRow 를 직접 부르면 그것들을 다시 짜야 한다. }
  var LUp := Register(gcMoveRowUp,
    procedure
    begin
      FGrid.MoveCurrentRow(-1);
    end);
  LUp.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanMoveCurrentRow(-1);
    end;

  var LDown := Register(gcMoveRowDown,
    procedure
    begin
      FGrid.MoveCurrentRow(1);
    end);
  LDown.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanMoveCurrentRow(1);
    end;

  var LFirst := Register(gcMoveRowFirst,
    procedure
    begin
      FGrid.MoveCurrentRow(-FGrid.Row);
    end);
  LFirst.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanMoveCurrentRow(-FGrid.Row);
    end;

  var LLast := Register(gcMoveRowLast,
    procedure
    begin
      FGrid.MoveCurrentRow(LastMovableRow - FGrid.Row);
    end);
  LLast.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and FGrid.CanMoveCurrentRow(LastMovableRow - FGrid.Row);
    end;
end;

procedure TGridCommandSet.BuildOutputCommands;
begin
  var LCsv := Register(gcExportCsv,
    procedure
    begin
      ExportTo(gcExportCsv);
    end);
  LCsv.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;

  var LHtml := Register(gcExportHtml,
    procedure
    begin
      ExportTo(gcExportHtml);
    end);
  LHtml.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;

  var LXlsx := Register(gcExportXlsx,
    procedure
    begin
      ExportTo(gcExportXlsx);
    end);
  LXlsx.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;

  var LImport := Register(gcImportXlsx,
    procedure
    begin
      ImportXlsx;
    end);
  LImport.EnabledPredicate :=
    function: Boolean
    begin
      { 주의: 가상 모드는 데이터를 앱이 들고 있어 그리드가 채울 자리가 없다 — 눌러도 아무 일이
        없는 버튼은 거짓말이므로 아예 끈다. }
      Result := Assigned(FGrid) and (FGrid.DataMode = gdmInternal);
    end;

  var LPrint := Register(gcPrint,
    procedure
    begin
      { 주의: 바로 인쇄하지 않고 미리보기를 연다 — 툴바 버튼은 잘못 누르기 쉬운데 곧장
        인쇄되면 종이가 나간 뒤에야 알게 된다. 미리보기 안에 인쇄 버튼이 있다. }
      FGrid.PrintPreview;
    end);
  LPrint.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid) and HasVisibleDataRow;
    end;
end;

procedure TGridCommandSet.BuildViewCommands;
begin
  { 주의: 클로저가 캡처하는 것은 필드(FGrid)뿐이다 — 인라인 변수를 캡처하면 컴파일 에러가 난다. }
  var LFind := Register(gcFind,
    procedure
    begin
      FGrid.ShowFindPanel := not FGrid.ShowFindPanel;
    end);
  LFind.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;
  LFind.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := Assigned(FGrid) and FGrid.ShowFindPanel;
    end;

  var LFilterRow := Register(gcFilterRow,
    procedure
    begin
      FGrid.ShowFilterRow := not FGrid.ShowFilterRow;
    end);
  LFilterRow.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;
  LFilterRow.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := Assigned(FGrid) and FGrid.ShowFilterRow;
    end;

  var LFilterPanel := Register(gcFilterPanel,
    procedure
    begin
      FGrid.ShowFilterPanel := not FGrid.ShowFilterPanel;
    end);
  LFilterPanel.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;
  LFilterPanel.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := Assigned(FGrid) and FGrid.ShowFilterPanel;
    end;

  var LFooter := Register(gcFooter,
    procedure
    begin
      FGrid.ShowFooter := not FGrid.ShowFooter;
    end);
  LFooter.EnabledPredicate :=
    function: Boolean
    begin
      Result := Assigned(FGrid);
    end;
  LFooter.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := Assigned(FGrid) and FGrid.ShowFooter;
    end;

  var LClear := Register(gcClearFilter,
    procedure
    begin
      FGrid.ClearAllFilters;
    end);
  LClear.EnabledPredicate :=
    function: Boolean
    begin
      { 걸린 필터가 없으면 누를 이유가 없다 — 흐려 두어 상태를 알린다. }
      Result := Assigned(FGrid) and FGrid.HasActiveFilters;
    end;
end;

function TGridCommandSet.Command(AKind: TGridCommandKind): TCommand;
begin
  Result := FCommands[AKind];
end;

class function TGridCommandSet.CommandCaption(AKind: TGridCommandKind): string;
begin
  case AKind of
    gcFind:
      Result := SRes(@SGridCmdFind);

    gcFilterRow:
      Result := SRes(@SGridCmdFilterRow);

    gcFilterPanel:
      Result := SRes(@SGridCmdFilterPanel);

    gcFooter:
      Result := SRes(@SGridCmdFooter);

    gcClearFilter:
      Result := SRes(@SGridCmdClearFilter);

    gcCopy:
      Result := SRes(@SGridCmdCopy);

    gcPaste:
      Result := SRes(@SGridCmdPaste);

    gcUndo:
      Result := SRes(@SGridCmdUndo);

    gcRedo:
      Result := SRes(@SGridCmdRedo);

    gcAddRow:
      Result := SRes(@SGridCmdAddRow);

    gcDeleteRow:
      Result := SRes(@SGridCmdDeleteRow);

    gcSelectAll:
      Result := SRes(@SGridCmdSelectAll);

    gcRefresh:
      Result := SRes(@SGridCmdRefresh);

    gcExpandAll:
      Result := SRes(@SGridCmdExpandAll);

    gcCollapseAll:
      Result := SRes(@SGridCmdCollapseAll);

    gcClearGroup:
      Result := SRes(@SGridCmdClearGroup);

    gcSaveLayout:
      Result := SRes(@SGridCmdSaveLayout);

    gcLoadLayout:
      Result := SRes(@SGridCmdLoadLayout);

    gcAutoFit:
      Result := SRes(@SGridCmdAutoFit);

    gcExportCsv:
      Result := SRes(@SGridCmdExportCsv);

    gcExportHtml:
      Result := SRes(@SGridCmdExportHtml);

    gcExportXlsx:
      Result := SRes(@SGridCmdExportXlsx);

    gcPrint:
      Result := SRes(@SGridCmdPrint);

    gcImportXlsx:
      Result := SRes(@SGridCmdImportXlsx);

    gcMoveRowUp:
      Result := SRes(@SGridCmdMoveRowUp);

    gcMoveRowDown:
      Result := SRes(@SGridCmdMoveRowDown);

    gcMoveRowFirst:
      Result := SRes(@SGridCmdMoveRowFirst);

    gcMoveRowLast:
      Result := SRes(@SGridCmdMoveRowLast);
  else
    { 주의: 여기서 특정 캡션을 돌려주는 catch-all 을 두면 새 명령을 더할 때 캡션을 빠뜨려도
      <틀린 이름이 조용히 붙는다>. 이름을 그대로 내보내 눈에 띄게 한다. }
    Result := CMD_NAMES[AKind];
  end;
end;

class function TGridCommandSet.CommandName(AKind: TGridCommandKind): string;
begin
  Result := CMD_NAMES[AKind];
end;

class function TGridCommandSet.CommandIcon(AKind: TGridCommandKind): string;
begin
  Result := CMD_ICONS[AKind];
end;

class function TGridCommandSet.ExportGroupCaption: string;
begin
  Result := SRes(@SGridCmdExportGroup);
end;

procedure TGridCommandSet.ImportXlsx;
begin
  if not Assigned(FGrid) or (FGrid.DataMode <> gdmInternal) then
  begin
    Exit;
  end;

  var LFileName := '';

  var LDlg := TOpenDialog.Create(nil);
  try
    LDlg.DefaultExt := 'xlsx';
    LDlg.Filter := SRes(@SGridExportFilterXlsx);

    if not LDlg.Execute then
    begin
      Exit;
    end;

    { 주의: 이름을 <여기서> 꺼낸다 — finally 로 대화상자를 놓은 뒤에 읽으면 해제된 객체다. }
    LFileName := LDlg.FileName;
  finally
    LDlg.Free;
  end;

  { 주의: 되돌릴 수 없는 동작이다 — 가져오기는 컬럼까지 갈아엎고 실행취소 스택에 남지 않는다.
    이미 채워진 표에서만 묻는다(빈 표는 잃을 것이 없다).
    주의: 화면 행(RowCount)이 아니라 데이터 행으로 센다 — 필터가 모두 가리면 화면 행이 0 이라 묻지 않고 지웠다. }
  if (FGrid.DataRowCount > 0) and not ConfirmYesNo(SRes(@SGridImportConfirm)) then
  begin
    Exit;
  end;

  FGrid.ImportFromXlsx(LFileName);
end;

procedure TGridCommandSet.ExportTo(AKind: TGridCommandKind);
begin
  if not Assigned(FGrid) then
  begin
    Exit;
  end;

  var LDlg := TSaveDialog.Create(nil);
  try
    case AKind of
      gcExportCsv:
        begin
          LDlg.DefaultExt := 'csv';
          LDlg.Filter := SRes(@SGridExportFilterCsv);
          LDlg.FileName := 'grid_export.csv';
        end;

      gcExportHtml:
        begin
          LDlg.DefaultExt := 'html';
          LDlg.Filter := SRes(@SGridExportFilterHtml);
          LDlg.FileName := 'grid_export.html';
        end;

      gcExportXlsx:
        begin
          LDlg.DefaultExt := 'xlsx';
          LDlg.Filter := SRes(@SGridExportFilterXlsx);
          LDlg.FileName := 'grid_export.xlsx';
        end;
    else
      begin
        { 주의: 잘못된 종류가 넘어오면 조용히 XLSX 로 흐르던 것을 막는다 — 아무것도 저장하지
          않는 편이 엉뚱한 형식으로 저장하는 것보다 낫다. }
        Exit;
      end;
    end;

    if not LDlg.Execute then
    begin
      Exit;
    end;

    case AKind of
      gcExportCsv:
        FGrid.ExportToCSV(LDlg.FileName);

      gcExportHtml:
        FGrid.ExportToHtml(LDlg.FileName);

      gcExportXlsx:
        FGrid.ExportToXlsx(LDlg.FileName);
    else
      { 위에서 이미 걸렀으므로 도달하지 않는다 — 그래도 조용히 XLSX 로 흐르지 않도록
        명시적으로 비워 둔다. }
    end;
  finally
    LDlg.Free;
  end;
end;

function TGridCommandSet.LastMovableRow: Integer;
begin
  Result := FGrid.RowCount - 1;

  { 새 항목 행(맨 아래 입력 줄)은 옮길 자리가 아니다 — 그 바로 위가 끝이다. }
  if (Result >= 0) and FGrid.IsNewItemRow(Result) then
  begin
    Dec(Result);
  end;
end;

procedure TGridCommandSet.RefreshCaptions;
begin
  for var LKind := Low(TGridCommandKind) to High(TGridCommandKind) do
  begin
    if Assigned(FCommands[LKind]) then
    begin
      FCommands[LKind].Caption := CommandCaption(LKind);
      FCommands[LKind].Hint := FCommands[LKind].Caption;
    end;
  end;
end;

function TGridCommandSet.HasVisibleDataRow: Boolean;
begin
  { 화면 행에는 새 항목 행·그룹 머리글처럼 데이터가 없는 줄이 섞인다 — 그것뿐이면 복사·내보내기·인쇄할 것이 없다. }
  for var LRow := 0 to FGrid.RowCount - 1 do
  begin
    if not FGrid.IsNewItemRow(LRow) and (FGrid.MapRow(LRow) >= 0) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TGridCommandSet.Register(AKind: TGridCommandKind; AOnExecute: TProc): TCommand;
begin
  { 주의: 단축키는 등록하지 않는다(ARegisterHotkey=False) — 그리드가 Ctrl+C·Ctrl+Z 를 이미
    자기 KeyDown 에서 처리한다. 전역 훅까지 걸면 한 번 눌러 두 번 도는 길이 생긴다. }
  { 주의: 그리드 없이 실행되는 길을 여기 한 곳에서 막는다 — TCommand.Execute 는 캐시된
    Enabled 만 보고, EnabledPredicate 는 DoUpdate 가 돌아야 반영된다. 명령마다 가드를
    흩뿌리면 Task 2~3 에서 새 명령이 늘 때마다 한 곳씩 빠진다. }
  { 주의: 술어도 실행 직전에 다시 본다 — 캐시된 Enabled 는 처음에 True 이고 유휴 때만 갱신되어, 첫 유휴 전이나
    코드에서 부르면 핸들러 없는 새로 고침이 nil 메서드를 불렀고 읽기 전용 표에서 행이 지워졌다. }
  var LExecute: TProc :=
    procedure
    begin
      if not Assigned(FGrid) then
      begin
        Exit;
      end;

      var LCmd := FCommands[AKind];
      if Assigned(LCmd) and Assigned(LCmd.VisiblePredicate) and not LCmd.VisiblePredicate() then
      begin
        Exit;
      end;

      if Assigned(LCmd) and Assigned(LCmd.EnabledPredicate) and not LCmd.EnabledPredicate() then
      begin
        Exit;
      end;

      AOnExecute();
    end;

  { 주의: 같은 이름이 이미 있으면(다른 그리드의 세트) 매니저는 그 명령을 돌려준다 — 받아 쓰면 술어는 이 그리드를,
    실행은 저 그리드를 보고, 이 세트를 해제할 때 남의 명령을 지워 저쪽이 해제된 명령을 쥐게 된다. 따로 만들어 가진다. }
  if Assigned(FManager.Get(CommandName(AKind))) then
  begin
    Result := TCommand.Create(CommandName(AKind));
    Result.IconName := CMD_ICONS[AKind];
    Result.OnExecute := LExecute;
    Include(FDetached, AKind);
  end
  else
  begin
    Result := FManager.Add(CommandName(AKind), '', CMD_ICONS[AKind], LExecute, False);
  end;

  Result.Caption := CommandCaption(AKind);
  Result.Hint := Result.Caption;
  FCommands[AKind] := Result;
end;

{$ENDREGION}

var
  GridCommandsResStrings: array[0..33] of TResStringItem;

initialization
  GridCommandsResStrings[0].Res := @SGridCmdFind; GridCommandsResStrings[0].Name := 'SGridCmdFind';
  GridCommandsResStrings[1].Res := @SGridCmdFilterRow; GridCommandsResStrings[1].Name := 'SGridCmdFilterRow';
  GridCommandsResStrings[2].Res := @SGridCmdFilterPanel; GridCommandsResStrings[2].Name := 'SGridCmdFilterPanel';
  GridCommandsResStrings[3].Res := @SGridCmdFooter; GridCommandsResStrings[3].Name := 'SGridCmdFooter';
  GridCommandsResStrings[4].Res := @SGridCmdClearFilter; GridCommandsResStrings[4].Name := 'SGridCmdClearFilter';
  GridCommandsResStrings[5].Res := @SGridCmdCopy; GridCommandsResStrings[5].Name := 'SGridCmdCopy';
  GridCommandsResStrings[6].Res := @SGridCmdPaste; GridCommandsResStrings[6].Name := 'SGridCmdPaste';
  GridCommandsResStrings[7].Res := @SGridCmdUndo; GridCommandsResStrings[7].Name := 'SGridCmdUndo';
  GridCommandsResStrings[8].Res := @SGridCmdRedo; GridCommandsResStrings[8].Name := 'SGridCmdRedo';
  GridCommandsResStrings[9].Res := @SGridCmdAddRow; GridCommandsResStrings[9].Name := 'SGridCmdAddRow';
  GridCommandsResStrings[10].Res := @SGridCmdDeleteRow; GridCommandsResStrings[10].Name := 'SGridCmdDeleteRow';
  GridCommandsResStrings[11].Res := @SGridCmdSelectAll; GridCommandsResStrings[11].Name := 'SGridCmdSelectAll';
  GridCommandsResStrings[12].Res := @SGridCmdRefresh; GridCommandsResStrings[12].Name := 'SGridCmdRefresh';
  GridCommandsResStrings[13].Res := @SGridCmdExpandAll; GridCommandsResStrings[13].Name := 'SGridCmdExpandAll';
  GridCommandsResStrings[14].Res := @SGridCmdCollapseAll; GridCommandsResStrings[14].Name := 'SGridCmdCollapseAll';
  GridCommandsResStrings[15].Res := @SGridCmdClearGroup; GridCommandsResStrings[15].Name := 'SGridCmdClearGroup';
  GridCommandsResStrings[16].Res := @SGridCmdSaveLayout; GridCommandsResStrings[16].Name := 'SGridCmdSaveLayout';
  GridCommandsResStrings[17].Res := @SGridCmdLoadLayout; GridCommandsResStrings[17].Name := 'SGridCmdLoadLayout';
  GridCommandsResStrings[18].Res := @SGridCmdAutoFit; GridCommandsResStrings[18].Name := 'SGridCmdAutoFit';
  GridCommandsResStrings[19].Res := @SGridCmdExportCsv; GridCommandsResStrings[19].Name := 'SGridCmdExportCsv';
  GridCommandsResStrings[20].Res := @SGridCmdExportHtml; GridCommandsResStrings[20].Name := 'SGridCmdExportHtml';
  GridCommandsResStrings[21].Res := @SGridCmdExportXlsx; GridCommandsResStrings[21].Name := 'SGridCmdExportXlsx';
  GridCommandsResStrings[22].Res := @SGridCmdPrint; GridCommandsResStrings[22].Name := 'SGridCmdPrint';
  GridCommandsResStrings[23].Res := @SGridCmdImportXlsx; GridCommandsResStrings[23].Name := 'SGridCmdImportXlsx';
  GridCommandsResStrings[24].Res := @SGridCmdMoveRowUp; GridCommandsResStrings[24].Name := 'SGridCmdMoveRowUp';
  GridCommandsResStrings[25].Res := @SGridCmdMoveRowDown; GridCommandsResStrings[25].Name := 'SGridCmdMoveRowDown';
  GridCommandsResStrings[26].Res := @SGridCmdMoveRowFirst; GridCommandsResStrings[26].Name := 'SGridCmdMoveRowFirst';
  GridCommandsResStrings[27].Res := @SGridCmdMoveRowLast; GridCommandsResStrings[27].Name := 'SGridCmdMoveRowLast';
  GridCommandsResStrings[28].Res := @SGridCmdExportGroup; GridCommandsResStrings[28].Name := 'SGridCmdExportGroup';
  GridCommandsResStrings[29].Res := @SGridExportFilterCsv; GridCommandsResStrings[29].Name := 'SGridExportFilterCsv';
  GridCommandsResStrings[30].Res := @SGridExportFilterHtml; GridCommandsResStrings[30].Name := 'SGridExportFilterHtml';
  GridCommandsResStrings[31].Res := @SGridExportFilterXlsx; GridCommandsResStrings[31].Name := 'SGridExportFilterXlsx';
  GridCommandsResStrings[32].Res := @SGridImportConfirm; GridCommandsResStrings[32].Name := 'SGridImportConfirm';
  GridCommandsResStrings[33].Res := @SGridLayoutFilter; GridCommandsResStrings[33].Name := 'SGridLayoutFilter';
  RegisterLangStrings('Vcl.GridCommands', GridCommandsResStrings);

finalization
  UnregisterLangStrings(GridCommandsResStrings);

end.
