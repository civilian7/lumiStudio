/// <summary>
///   Manipulation UI corresponding to the "PivotTable Fields" pane of Excel pivots. Edits the
///   <see cref="TPivotEngine.Fields"/> collection by source field checking and search and drag and drop among the four
///   filter/row/column/value areas. Does no calculation at all: <see cref="TPivotGrid"/> works fully with code settings
///   alone without this control.
/// </summary>
unit Vcl.PivotFieldList;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.ListBox,
  System.Pivot.Engine,
  Vcl.PivotGrid,
  System.Async,          { IAliveToken - UAF guard for scheduled callbacks }
  System.Pivot.Types,
  Vcl.WinXCtrls,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>96DPI logical px: row height of the area caption labels (filter/row/column/value names).</summary>
  CPFL_AREA_CAPTION_H = 18;
  /// <summary>96DPI logical px: margin between area groups (caption+box).</summary>
  CPFL_AREA_GAP = 4;
  /// <summary>96DPI logical px: inner margin of area boxes (so captions and items do not stick to the border).</summary>
  CPFL_AREA_PAD = 4;
  /// <summary>96DPI logical px: filter area box height. Kept small as there are usually few fields.</summary>
  CPFL_AREA_H_FILTER = 44;
  /// <summary>96DPI logical px: row area box height. The area where most fields gather.</summary>
  CPFL_AREA_H_ROW = 132;
  /// <summary>96DPI logical px: column area box height. Kept small as there are usually few fields.</summary>
  CPFL_AREA_H_COLUMN = 56;
  /// <summary>96DPI logical px: value area box height.</summary>
  CPFL_AREA_H_VALUE = 92;
  /// <summary>96DPI logical px: height of the "update now" button.</summary>
  CPFL_APPLY_BTN_H = 28;

type
  /// <summary>
  ///   Weight of a deferred update request. Larger values are heavier (not a replacement relation:
  ///   <c>RequestUpdate</c> keeps only the heavier of pending requests).
  /// </summary>
  TPivotUpdateKind = (
    pukNone,
    pukLayout,
    pukCube
  );

  TPivotAreaBox = class;

  /// <summary>
  ///   Fires when a field is dropped on an area box. Editing the collection (changing Area, moving the index) is done
  ///   by the subscriber of this event (<see cref="TPivotFieldList"/>): the box itself does not touch the collection.
  /// </summary>
  TPivotAreaDropEvent = procedure(ASender: TObject; ASourceBox, ATargetBox: TPivotAreaBox;
    AField: TPivotField; ATargetIndex: Integer) of object;

  /// <summary>Fires when a field in an area box is right-clicked.</summary>
  TPivotAreaFieldEvent = procedure(ASender: TObject; ABox: TPivotAreaBox; AField: TPivotField;
    const AScreenPt: TPoint) of object;

  /// <summary>
  ///   Drop box shared by the four filter/row/column/value areas. Inherits <see cref="TListBox"/> and adds only the
  ///   area caption (group header item) and standard VCL drag and drop (<c>BeginDrag</c>/<c>DragOver</c>/
  ///   <c>DragDrop</c>) handling. Does not touch the pivot field collection directly and delegates through
  ///   <see cref="OnDropField"/>.
  /// </summary>
  TPivotAreaBox = class(TListBox)
  private
    FArea: TPivotArea;
    FDragField: TPivotField;

    FOnDropField: TPivotAreaDropEvent;
    FOnFieldContextMenu: TPivotAreaFieldEvent;
    function  DropIndexAt(AY: Integer): Integer;
    function  HitTestItem(AY: Integer): Integer;
  protected
    procedure DragOver(ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    /// <summary>Creates a drop box representing the given area.</summary>
    /// <param name="AOwner">Owner.</param>
    /// <param name="AArea">Pivot area this box represents.</param>
    constructor CreateArea(AOwner: TComponent; AArea: TPivotArea);
    /// <summary>
    ///   Standard VCL drop handling: if the source is another <see cref="TPivotAreaBox"/>, takes out its field and
    ///   delegates through <see cref="OnDropField"/>. <c>TControl.DragDrop</c> is public, so it stays public here too
    ///   (lowering visibility raises a compiler hint).
    /// </summary>
    procedure DragDrop(ASource: TObject; AX, AY: Integer); override;

    /// <summary>Pivot area this box represents.</summary>
    property Area: TPivotArea read FArea;
    /// <summary>
    ///   Fires when a field is dropped on this box (shared by moving between areas and reordering within an area).
    ///   Editing the collection is done by the subscriber of this event.
    /// </summary>
    property OnDropField: TPivotAreaDropEvent read FOnDropField write FOnDropField;
    /// <summary>Fires when a field in the area is right-clicked (place for a context menu).</summary>
    property OnFieldContextMenu: TPivotAreaFieldEvent read FOnFieldContextMenu write FOnFieldContextMenu;
  end;

  /// <summary>
  ///   Callback asking the hint text of an available field list item. The result is rendered as an HTML hint.
  /// </summary>
  /// <param name="Sender"><see cref="TPivotAvailableList"/> requesting the hint</param>
  /// <param name="AIndex">Index of the item under the mouse</param>
  /// <returns>Hint text (no hint is shown if an empty string)</returns>
  TPivotFieldHintEvent = function(Sender: TObject; AIndex: Integer): string of object;

  /// <summary>
  ///   <see cref="TListBox"/> descendant for the available field list. When the item under the mouse changes it asks
  ///   with <see cref="OnItemHint"/> and swaps the hint text.
  /// </summary>
  /// <remarks>
  ///   Warning: the ancestor's item hints use strings <c>stored in advance</c> in <c>Item.Hint</c>. Here the field
  ///   profile is expensive and filled asynchronously, so it must be asked the moment the mouse arrives:
  ///   so it is computed by callback at hover time and the control <c>Hint</c> is swapped directly.
  ///   Item hit testing inherits the ancestor's <c>ItemAtY</c> as is: the ancestor reflects header height and scroll
  ///   offset itself, so it does not drift even with <c>ShowHeader</c> on.
  /// </remarks>
  TPivotAvailableList = class(TListBox)
  private
    FOnItemHint: TPivotFieldHintEvent;
  protected
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
  public
    /// <summary>Asks for hint text every time the item under the mouse changes.</summary>
    property OnItemHint: TPivotFieldHintEvent read FOnItemHint write FOnItemHint;
  end;

  /// <summary>
  ///   Excel style "PivotTable Fields" pane. Edits the <see cref="TPivotEngine.Fields"/> collection by source field
  ///   checking and search and drag and drop among the four filter/row/column/value areas.
  /// </summary>
  /// <remarks>
  ///   This control <c>only edits</c> the engine's collection: it does no judgment of aggregation, filtering or sorting
  ///   (thanks to that boundary the engine can be tested alone without the list, and works as is even if another UI
  ///   manipulates the same collection). It draws an empty screen without an exception even if
  ///   <see cref="PivotGrid"/> is nil, and <see cref="TPivotGrid"/> works fully with code settings alone without this
  ///   control.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TPivotFieldList = class(TCustomControl, IAccessibleControl)
  private
    FLastAvailableFilter: string;
    { Warning: code scheduled on the queue may run after this control is destroyed - pass the token along
      (TAsync.PostAlive) so that it then touches nothing. }
    FAlive: IAliveToken;
    FApplyButton: TButton;
    FAreaBoxes: array [TPivotArea] of TPivotAreaBox;
    FAvailable: TPivotAvailableList;
    FDeferLayout: Boolean;
    FPending: TPivotUpdateKind;
    FPivotGrid: TPivotGrid;
    FProfileQueue: TQueue<string>;
    FProfileRunning: Boolean;
    FSearch: TSearchBox;

    procedure ApplyButtonClick(Sender: TObject);
    procedure ApplyNow(AKind: TPivotUpdateKind);
    function  AreaCaptionOf(AArea: TPivotArea): string;
    function  AreaEmptyTextOf(AArea: TPivotArea): string;
    function  AreaContentHeightOf(AArea: TPivotArea): Integer;
    procedure AreaDropField(ASender: TObject; ASourceBox, ATargetBox: TPivotAreaBox;
      AField: TPivotField; ATargetIndex: Integer);
    procedure AvailableChecked(ASender: TObject; AIndex: Integer);
    function  AvailableItemHint(ASender: TObject; AIndex: Integer): string;
    function  BuildFieldHint(const AField: TPivotSourceField; const AProfile: TPivotFieldProfile): string;
    function  CaptionWithCount(const ACaption: string; const AProfile: TPivotFieldProfile): string;
    function  DefaultAreaOf(AKind: TPivotFieldKind): TPivotArea;
    procedure EditFieldSettings(AField: TPivotField);
    procedure EngineChanged(ASender: TObject);
    procedure FilterAvailable(const AText: string);
    function  FindFieldByName(const AFieldName: string): TPivotField;
    function  HtmlEscapeText(const AText: string): string;
    function  IsFieldChecked(const AFieldName: string): Boolean;
    function  MakeMoveHandler(AField: TPivotField; AArea: TPivotArea): TMenuClickEvent;
    procedure MoveFieldBefore(AField, ABeforeField: TPivotField);
    procedure MoveFieldStep(AField: TPivotField; ADelta: Integer);
    procedure MoveFieldToArea(AField: TPivotField; AArea: TPivotArea);
    procedure MutateApplied(AKind: TPivotUpdateKind);
    procedure PopulateAvailable(const AFilter: string);
    procedure ProfileAvailableItem(const AFieldName: string);
    procedure ProfileNextPending;
    procedure RefreshAll;
    procedure RefreshAreaBox(ABox: TPivotAreaBox);
    procedure RefreshAvailable;
    procedure RemoveAllFieldsNamed(const AFieldName: string);
    procedure RemoveField(AField: TPivotField);
    procedure RequestUpdate(AKind: TPivotUpdateKind);
    procedure SetDeferLayout(const AValue: Boolean);
    procedure SetPivotGrid(const AValue: TPivotGrid);
    procedure ShowFieldContextMenu(ASender: TObject; ABox: TPivotAreaBox; AField: TPivotField;
      const AScreenPt: TPoint);
    procedure UpdateApplyButton;
    procedure ValueItemDblClick(AIndex: Integer);
  protected
    /// <summary>Lays the focus ring after the children are drawn.</summary>
    /// <remarks>
    ///   Warning: this control has <c>TabStop</c> on, so Tab stops here once. All child controls have
    ///   <c>TabStop = False</c>, so focus stays on <c>this container itself</c>, and without drawing the ring the screen
    ///   would not change at all.
    /// </remarks>
    procedure Paint; override;
    { IAccessibleControl: the root is urPane. Children (search box, check list, 4 area boxes) are controls with their own HWND
      that produce their own UIA fragments: they are not exposed again here. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the field list UI (search box, check list, 4 area boxes, deferred update button).</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Releases the change listener registration on the connected grid and the
/// <c>FreeNotification</c>.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   Applies at once the updates deferred by <see cref="DeferLayout"/>. Does nothing if there is no pending
    ///   request.
    /// </summary>
    procedure ApplyPending;
  published
    /// <summary>
    ///   Whether to collect updates instead of applying them immediately on screen manipulation, and apply them at once
    ///   with <see cref="ApplyPending"/> (default False). When on, large edits with several overlapping operations
    ///   (moving fields one after another etc.) need not rebuild the cube each time.
    /// </summary>
    property DeferLayout: Boolean read FDeferLayout write SetDeferLayout default False;
    /// <summary>
    ///   Pivot grid being edited. If nil this control draws an empty screen and raises no exception. When set, its
    ///   <c>Engine.Fields</c> becomes the edit target and it subscribes with
    ///   <see cref="TPivotGrid.AddChangeListener"/> (the grid holds the single subscription to <c>Engine.OnChanged</c>
    ///   and distributes to listeners, so other subscribers are not pushed out).
    ///   If the grid is freed first (<c>FreeNotification</c>), the reference is cut automatically.
    /// </summary>
    property PivotGrid: TPivotGrid read FPivotGrid write SetPivotGrid;

    property Align;
    property Font;
    property Height;
    property TabOrder;
    property TabStop;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.WinForms,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.PivotValueDlg,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

{$REGION 'TPivotAreaBox'}
constructor TPivotAreaBox.CreateArea(AOwner: TComponent; AArea: TPivotArea);
begin
  inherited Create(AOwner);

  FArea := AArea;
end;

procedure TPivotAreaBox.DragDrop(ASource: TObject; AX, AY: Integer);
begin
  inherited;

  if not (ASource is TPivotAreaBox) then
  begin
    Exit;
  end;

  var LSourceBox := TPivotAreaBox(ASource);
  var LField := LSourceBox.FDragField;
  if not Assigned(LField) then
  begin
    Exit;
  end;

  LSourceBox.FDragField := nil;

  if Assigned(FOnDropField) then
  begin
    FOnDropField(Self, LSourceBox, Self, LField, DropIndexAt(AY));
  end;
end;

procedure TPivotAreaBox.DragOver(ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean);
begin
  inherited;

  AAccept := (ASource is TPivotAreaBox) and Assigned(TPivotAreaBox(ASource).FDragField);
end;

function TPivotAreaBox.DropIndexAt(AY: Integer): Integer;
begin
  Result := HitTestItem(AY);
  if Result < 0 then
  begin
    Result := Items.Count;
  end;
end;

function TPivotAreaBox.HitTestItem(AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to Items.Count - 1 do
  begin
    var LRect := ItemClientRect(I);
    if (AY >= LRect.Top) and (AY < LRect.Bottom) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure TPivotAreaBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FDragField := nil;

  { 주의: 스크롤바를 누른 것은 항목을 누른 것이 아니다 — 세로 위치만 보는 HitTestItem 으로 그 줄의 필드를 집으면 썸을 끄는
    동안 필드가 끌려 다른 영역으로 옮겨지고, 오른쪽 클릭은 필드 메뉴를 띄웠다. }
  if IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 박스 항목은 이제 전부 실제 필드다(그룹 머리글 없음) — Data 미할당 방어만 유지. }
  var LIndex := HitTestItem(AY);
  if (LIndex < 0) or (LIndex >= Items.Count) or (not Assigned(Items[LIndex].Data)) then
  begin
    Exit;
  end;

  if AButton = mbRight then
  begin
    if Assigned(FOnFieldContextMenu) then
    begin
      FOnFieldContextMenu(Self, Self, TPivotField(Items[LIndex].Data), ClientToScreen(Point(AX, AY)));
    end;

    Exit;
  end;

  if AButton = mbLeft then
  begin
    FDragField := TPivotField(Items[LIndex].Data);
    { 주의: 표준 VCL 드래그드롭 — 자체 마우스 캡처 구현 대신 BeginDrag 로 위임한다.
      DragOver/DragDrop 이 대상 컨트롤에서 호출된다(임계값 전이면 클릭으로 취급). }
    BeginDrag(False);
  end;
end;
{$ENDREGION}

{$REGION 'TPivotAvailableList'}
procedure TPivotAvailableList.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not Assigned(FOnItemHint) then
  begin
    Exit;
  end;

  var LIndex := ItemAtY(AY);

  var LNewHint := '';
  if LIndex >= 0 then
  begin
    LNewHint := FOnItemHint(Self, LIndex);
  end;

  { 주의: TListBox 의 관례 — 호버 항목이 바뀔 때만 Hint 를 갈아 끼우고 CancelHint 로
    즉시 재표시를 유도한다. 매번 대입하면 이미 뜬 힌트가 계속 깜빡인다. }
  if Hint <> LNewHint then
  begin
    Hint := LNewHint;
    Application.CancelHint;
  end;
end;
{$ENDREGION}

{$REGION 'TPivotFieldList'}
procedure TPivotFieldList.Paint;
begin
  inherited;

  { 자식이 다 그린 뒤에 얹는다 — 컨테이너 자신이 포커스를 갖는 컨트롤이라
    여기 말고는 표시할 자리가 없다(선언부 주석 참조). }
  if not (Focused and Enabled) then
  begin
    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  finally
    D2D.EndDraw;
  end;
end;

constructor TPivotFieldList.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited Create(AOwner);

  { 내부 자식들이 TAB 순회에 포함되도록(WS_EX_CONTROLPARENT) }
  ControlStyle := ControlStyle + [csAcceptsControls];
  FDeferLayout := False;
  FPending := pukNone;
  FProfileQueue := TQueue<string>.Create;

  FSearch := TSearchBox.Create(Self);
  FSearch.Parent := Self;   { Parent 먼저 — 핸들이 필요한 호출은 그 다음 }
  FSearch.Align := alTop;
  { 주의: TSearchBox 에는 OnChange 가 없다. OnTextChanged 는 TProc<string> 이라 메서드
    포인터를 바로 대입할 수 없고 익명 메서드로 감싸야 한다. }
  FSearch.OnTextChanged := MapEvent(FSearch,
    procedure(ASender: TObject; const AText: string)
    begin
      FilterAvailable(AText);
    end);

  FAvailable := TPivotAvailableList.Create(Self);
  FAvailable.Parent := Self;
  FAvailable.Align := alClient;
  FAvailable.ShowHint := True;
  FAvailable.ShowCheckBoxes := True;   { 필드 선택은 체크로 한다 — 목록의 기본은 꺼져 있다 }
  FAvailable.OnCheckClick := AvailableChecked;
  FAvailable.OnItemHint := AvailableItemHint;

  { 4영역 — 같은 구현(TPivotAreaBox)을 재사용하고 드롭 처리만 다르게 배선한다.
    영역마다 [캡션 라벨 + 드롭 박스] 묶음(TPanel 컨테이너)을 둔다 — 캡션을 박스 안에
    두면 테두리 위에 겹쳐 흐릿하게 보이므로 박스 밖 별도 라벨(TLabel)로 뺀다.
    주의: 같은 Align 형제는 z-order 가 아니라 Top 순으로 정렬된다(이 저장소의 기존 함정 —
    "VCL Align 형제 순서"). alBottom 만으로는 필터·행·열·값·버튼의 쌓임 순서가
    보장되지 않으므로 생성 시점에 Top 을 오름차순으로 명시해 필터가 체크 목록 바로
    아래(맨 위), 버튼이 맨 아래로 오도록 순서를 확정한다. }
  var LGapPx := MulDiv(CPFL_AREA_GAP, CurrentPPI, 96);
  var LPadPx := MulDiv(CPFL_AREA_PAD, CurrentPPI, 96);
  var LCaptionPx := MulDiv(CPFL_AREA_CAPTION_H, CurrentPPI, 96);

  for var LArea := pvaFilter to pvaValue do
  begin
    var LAreaPanel := TPanel.Create(Self);
    LAreaPanel.Parent := Self;   { Parent 먼저 — 핸들이 필요한 호출은 그 다음 }
    LAreaPanel.Top := (Ord(LArea) - Ord(pvaFilter)) * 1000;
    LAreaPanel.Align := alBottom;
    LAreaPanel.AlignWithMargins := True;
    LAreaPanel.Margins.SetBounds(0, LGapPx, 0, LGapPx);   { 영역 사이 여백 }
    LAreaPanel.Padding.SetBounds(LPadPx, LPadPx, LPadPx, LPadPx);   { 박스 안쪽 여백 }
    LAreaPanel.Height := MulDiv(CPFL_AREA_PAD * 2 + CPFL_AREA_CAPTION_H + AreaContentHeightOf(LArea), CurrentPPI, 96);

    { 영역 캡션 — 박스 밖 라벨. Vcl.SettingsForm 의 필드 캡션 관례(작은 폰트)를 그대로 따른다. }
    var LAreaLabel := TLabel.Create(Self);
    LAreaLabel.Parent := LAreaPanel;
    LAreaLabel.Align := alTop;
    LAreaLabel.Height := LCaptionPx;
    LAreaLabel.Caption := AreaCaptionOf(LArea);
    LAreaLabel.Font.Size := 8;
    LAreaLabel.ShowAccelChar := False;

    var LBox := TPivotAreaBox.CreateArea(Self, LArea);
    LBox.Parent := LAreaPanel;
    LBox.Align := alClient;
    { 주의: 빈 상자는 고장난 것처럼 보인다 — 테두리만 남은 네모를 넷 늘어놓고 무엇을
      하라는 말이 없으면, 만든 사람조차 쓸 줄 모른다. 자리마다 뜻을 적어 둔다. }
    LBox.EmptyText := AreaEmptyTextOf(LArea);
    LBox.OnDropField := AreaDropField;
    LBox.OnFieldContextMenu := ShowFieldContextMenu;
    FAreaBoxes[LArea] := LBox;
  end;

  { 값 영역만 더블클릭으로 값 필드 설정 다이얼로그를 연다 — 집계·값 표시 형식은
    값 영역 필드에서만 의미가 있다(필터·행·열은 대상 밖). }
  FAreaBoxes[pvaValue].OnDblClickItem := MapEvent(FAreaBoxes[pvaValue],
    procedure(ASender: TObject; AIndex: Integer)
    begin
      ValueItemDblClick(AIndex);
    end);

  FApplyButton := TButton.Create(Self);
  FApplyButton.Parent := Self;
  FApplyButton.Top := (Ord(pvaValue) - Ord(pvaFilter) + 1) * 1000;   { 4영역보다 아래 — 맨 아래 고정 }
  FApplyButton.Align := alBottom;
  FApplyButton.Height := MulDiv(CPFL_APPLY_BTN_H, CurrentPPI, 96);
  FApplyButton.Caption := SLang('pivot.fieldlist.updatenow');
  FApplyButton.Visible := False;
  FApplyButton.OnClick := ApplyButtonClick;

  TabStop := True;
  Width := 260;
  Height := 480;
end;

destructor TPivotFieldList.Destroy;
begin
  { 주의: 아직 실행되지 않은 지연 프로파일링 요청이 여기서 걸러진다 — 컨트롤이 해제된 뒤
    큐 처리가 실행되면 FAvailable·FPivotGrid 에 접근하다 AV 가 난다.
    큐에 들어가는 것은 <b>PostAlive 가 감싼 익명 메서드</b>라
    <c>RemoveQueuedEvents(ProfileNextPending)</c> 로는 아무것도 지워지지 않는다. 표식이 그 일을 한다. }
  FAlive.Alive := False;

  FreeAndNil(FProfileQueue);

  if Assigned(FPivotGrid) then
  begin
    FPivotGrid.RemoveChangeListener(EngineChanged);
    FPivotGrid.RemoveFreeNotification(Self);
  end;

  inherited Destroy;
end;

procedure TPivotFieldList.ApplyButtonClick(Sender: TObject);
begin
  ApplyPending;
end;

procedure TPivotFieldList.ApplyNow(AKind: TPivotUpdateKind);
begin
  if (not Assigned(FPivotGrid)) or (AKind = pukNone) then
  begin
    Exit;
  end;

  if AKind = pukCube then
  begin
    { 큐브와 레이아웃은 대체 관계가 아니라 단계 관계다 — 큐브를 다시 만들면 레이아웃도
      반드시 뒤따라야 한다. BeginUpdate/EndUpdate 로 감싸면 엔진이 이 순서를 지킨다. }
    FPivotGrid.Engine.BeginUpdate;
    try
      FPivotGrid.Engine.RebuildCube;
      FPivotGrid.Engine.RebuildLayout;
    finally
      FPivotGrid.Engine.EndUpdate;
    end;

    Exit;
  end;

  FPivotGrid.Engine.RebuildLayout;
end;

procedure TPivotFieldList.ApplyPending;
begin
  var LKind := FPending;
  FPending := pukNone;
  UpdateApplyButton;

  ApplyNow(LKind);
end;

function TPivotFieldList.AreaEmptyTextOf(AArea: TPivotArea): string;
begin
  case AArea of
    pvaFilter:
      begin
        Result := SLang('pivot.area.empty.filter');
      end;
    pvaRow:
      begin
        Result := SLang('pivot.area.empty.row');
      end;
    pvaColumn:
      begin
        Result := SLang('pivot.area.empty.column');
      end;
  else
    begin
      Result := SLang('pivot.area.empty.value');
    end;
  end;
end;

function TPivotFieldList.AreaCaptionOf(AArea: TPivotArea): string;
begin
  case AArea of
    pvaFilter:
      begin
        Result := SLang('pivot.area.filter');
      end;
    pvaRow:
      begin
        Result := SLang('pivot.area.row');
      end;
    pvaColumn:
      begin
        Result := SLang('pivot.area.column');
      end;
    pvaValue:
      begin
        Result := SLang('pivot.area.value');
      end;
  else
    begin
      Result := '';
    end;
  end;
end;

function TPivotFieldList.AreaContentHeightOf(AArea: TPivotArea): Integer;
begin
  { 96DPI 논리 px — 필터·열은 보통 필드가 적어 작게, 행·값은 몰리는 경향이 있어 크게
    잡는다(빈 공간이 크게 남지 않도록). Create 에서 MulDiv 로 현재 DPI 로 환산한다. }
  case AArea of
    pvaFilter:
      begin
        Result := CPFL_AREA_H_FILTER;
      end;
    pvaRow:
      begin
        Result := CPFL_AREA_H_ROW;
      end;
    pvaColumn:
      begin
        Result := CPFL_AREA_H_COLUMN;
      end;
    pvaValue:
      begin
        Result := CPFL_AREA_H_VALUE;
      end;
  else
    begin
      Result := CPFL_AREA_H_ROW;
    end;
  end;
end;

procedure TPivotFieldList.AreaDropField(ASender: TObject; ASourceBox, ATargetBox: TPivotAreaBox;
  AField: TPivotField; ATargetIndex: Integer);
begin
  if (not Assigned(AField)) or (not Assigned(FPivotGrid)) then
  begin
    Exit;
  end;

  { 영역 간 드래그는 Area 변경, 영역 내 드래그는 순서 변경 — 순서는 항상 다시 맞춘다
    (영역이 바뀐 경우에도 드롭 위치가 그 영역 안의 자리를 뜻한다). }
  var LSameArea := AField.Area = ATargetBox.Area;
  if not LSameArea then
  begin
    AField.Area := ATargetBox.Area;
  end;

  { 박스에는 더 이상 캡션(그룹 머리글) 항목이 없다 — 드롭 인덱스가 곧 필드 순번이다. }
  var LFieldPos := ATargetIndex;

  var LPeers := FPivotGrid.Engine.Fields.FieldsInArea(ATargetBox.Area);
  var LBefore: TPivotField := nil;

  for var LPeer in LPeers do
  begin
    if LPeer = AField then
    begin
      Continue;
    end;

    if LFieldPos <= 0 then
    begin
      LBefore := LPeer;
      Break;
    end;

    Dec(LFieldPos);
  end;

  MoveFieldBefore(AField, LBefore);

  { 주의: 영역 안에서 순서만 바꿔도 pukCube 다(pukLayout 이면 안 된다) — System.Pivot.Engine.
    RebuildCube(수정 금지 유닛)가 leaf 마다 캡처하는 FRowLeafValues/FColLeafValues
    배열의 원소 순서는 "큐브를 만들 때의 필드 순서"이고, RebuildLayout 은 그 배열을
    "현재" 필드 순서로 레벨 인덱스 삼아 읽는다. 순서만 바꾸고 레이아웃만 다시 하면
    새 순서로 트리를 만들되 값은 옛 위치에서 읽어 화면이 그대로인 것처럼 보인다
    (사용자 보고 결함). 영역 간 이동이든 영역 내 순서 변경이든 항상 큐브를 다시
    만들어야 하므로 pukCube 로 통일한다. }
  MutateApplied(pukCube);
end;

procedure TPivotFieldList.AvailableChecked(ASender: TObject; AIndex: Integer);
begin
  if not Assigned(FPivotGrid) then
  begin
    Exit;
  end;

  { 주의: 어느 항목이 바뀌었는지는 <b>인자로</b> 받는다 — 목록은 체크를 눌러도 선택을 옮기지
    않으므로(여러 개를 고르는 도중 선택이 따라다니면 방해가 된다) SelectedIndex 로
    찾으면 엉뚱한 필드를 켜고 끈다. }
  var LIndex := AIndex;
  if (LIndex < 0) or (LIndex >= FAvailable.Items.Count) then
  begin
    Exit;
  end;

  { 목록이 이미 Checked 를 뒤집은 뒤 이 핸들러를 부른다 — 지금 값이 새 상태다. }
  var LFieldName := FAvailable.Items[LIndex].Value;
  var LChecked := FAvailable.Items[LIndex].Checked;

  if LChecked then
  begin
    var LSource := FPivotGrid.Engine.Source;
    if not Assigned(LSource) then
    begin
      Exit;
    end;

    var LSrcIndex := LSource.IndexOfField(LFieldName);
    if LSrcIndex < 0 then
    begin
      Exit;
    end;

    var LSrcField := LSource.Field(LSrcIndex);
    var LField := FPivotGrid.Engine.Fields.Add;
    LField.FieldName := LFieldName;
    LField.Area := DefaultAreaOf(LSrcField.Kind);
  end
  else
  begin
    { 값 영역에 합계·개수로 두 번 놓였을 수 있다 — 이 이름을 가진 항목을 전부 지운다. }
    RemoveAllFieldsNamed(LFieldName);
  end;

  MutateApplied(pukCube);
end;

function TPivotFieldList.AvailableItemHint(ASender: TObject; AIndex: Integer): string;
begin
  Result := '';

  if (not Assigned(FPivotGrid)) or (not Assigned(FPivotGrid.Engine.Source)) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FAvailable.Items.Count) then
  begin
    Exit;
  end;

  var LFieldName := FAvailable.Items[AIndex].Value;
  var LSource := FPivotGrid.Engine.Source;
  var LSrcIndex := LSource.IndexOfField(LFieldName);
  if LSrcIndex < 0 then
  begin
    Exit;
  end;

  var LSrcField := LSource.Field(LSrcIndex);
  if LSrcField.Kind in [pfkNumber, pfkCurrency, pfkDecimal] then
  begin
    { 숫자·통화는 고유값 수·표본이 행/열 판단에 별 도움이 안 된다 — 힌트도 생략한다 }
    Exit;
  end;

  { 마우스를 올린 순간 온디맨드로 얻는다 — Engine.ProfileField 가 필드별로 캐시하므로
    PopulateAvailable 의 지연 배치와 스캔이 겹치지 않는다(먼저 계산된 쪽이 이긴다). }
  var LProfile := FPivotGrid.Engine.ProfileField(LSrcIndex);
  Result := BuildFieldHint(LSrcField, LProfile);
end;

function TPivotFieldList.BuildFieldHint(const AField: TPivotSourceField;
  const AProfile: TPivotFieldProfile): string;
begin
  if not AProfile.Valid then
  begin
    Result := '';
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    LSB.Append('<b>').Append(HtmlEscapeText(AField.Caption)).Append('</b><br>');

    if AProfile.Truncated then
    begin
      LSB.AppendFormat('고유값 %d개 이상(상한 도달)', [AProfile.DistinctCount]);
    end
    else
    begin
      LSB.AppendFormat('고유값 %d개', [AProfile.DistinctCount]);
    end;

    if AProfile.NullCount > 0 then
    begin
      LSB.AppendFormat(', NULL %d건', [AProfile.NullCount]);
    end;

    if Length(AProfile.Samples) > 0 then
    begin
      LSB.Append('<br>표본: ').Append(HtmlEscapeText(string.Join(', ', AProfile.Samples)));
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TPivotFieldList.CaptionWithCount(const ACaption: string; const AProfile: TPivotFieldProfile): string;
begin
  if not AProfile.Valid then
  begin
    Result := ACaption;
    Exit;
  end;

  if AProfile.Truncated then
  begin
    Result := Format('%s (%d+)', [ACaption, AProfile.DistinctCount]);
  end
  else
  begin
    Result := Format('%s (%d)', [ACaption, AProfile.DistinctCount]);
  end;
end;

function TPivotFieldList.DefaultAreaOf(AKind: TPivotFieldKind): TPivotArea;
begin
  { 숫자·통화는 값 영역, 나머지는 행 영역 — 엑셀과 같은 규칙 }
  if AKind in [pfkNumber, pfkCurrency, pfkDecimal] then
  begin
    Result := pvaValue;
  end
  else
  begin
    Result := pvaRow;
  end;
end;

procedure TPivotFieldList.EditFieldSettings(AField: TPivotField);
begin
  if not Assigned(AField) then
  begin
    Exit;
  end;

  var LAggregateChanged: Boolean;
  if not EditPivotValueField(AField, LAggregateChanged) then
  begin
    Exit;
  end;

  { 집계 종류가 바뀌면 큐브를 다시 만들어야 한다(값이 재계산돼야 한다) — 표시 이름·
    숫자 서식·값 표시 형식만 바뀌었으면 레이아웃만 다시 그리면 된다. }
  if LAggregateChanged then
  begin
    MutateApplied(pukCube);
  end
  else
  begin
    MutateApplied(pukLayout);
  end;
end;

procedure TPivotFieldList.EngineChanged(ASender: TObject);
begin
  { TPivotGrid.AddChangeListener 로 등록한 리스너 — 그리드가 자기 처리(스크롤 범위
    갱신·Invalidate)를 끝낸 뒤 호출해 준다. Engine.OnChanged 를 직접 건드리지 않으므로
    다른 구독자를 밀어내지 않는다. }
  RefreshAll;
end;

procedure TPivotFieldList.FilterAvailable(const AText: string);
begin
  { 검색 상자는 표시 필터일 뿐 — 체크 상태는 건드리지 않는다(PopulateAvailable 이
    Engine.Fields 에서 매번 다시 파생한다). }
  PopulateAvailable(AText);
end;

function TPivotFieldList.FindFieldByName(const AFieldName: string): TPivotField;
begin
  Result := nil;

  if not Assigned(FPivotGrid) then
  begin
    Exit;
  end;

  var LFields := FPivotGrid.Engine.Fields;
  for var I := 0 to LFields.Count - 1 do
  begin
    if SameText(LFields[I].FieldName, AFieldName) then
    begin
      Result := LFields[I];
      Exit;
    end;
  end;
end;

function TPivotFieldList.HtmlEscapeText(const AText: string): string;
begin
  { 힌트에 얹는 표본 값·필드명은 원본 데이터라 '<'/'&' 가 섞여 있을 수 있다 — HTML
    힌트 렌더러(THintWindow)가 인식하는 태그(<b>/<br> 등)와 뒤섞이지 않도록 이스케이프한다. }
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;');
end;

function TPivotFieldList.IsFieldChecked(const AFieldName: string): Boolean;
begin
  { 체크 상태는 별도로 들고 있지 않고 컬렉션에서 파생시킨다 — 어긋날 일이 없다. }
  Result := Assigned(FindFieldByName(AFieldName));
end;

function TPivotFieldList.MakeMoveHandler(AField: TPivotField; AArea: TPivotArea): TMenuClickEvent;
begin
  { 주의: 루프에서 반복 생성되는 클로저는 루프 변수를 var 블록으로 복사해도 캡처 슬롯을
    공유한다(이 저장소의 기존 함정) — 팩토리 함수의 파라미터로 값을 넘겨야 호출마다
    독립된 캡처가 보장된다. }
  Result :=
    procedure(ASender: TObject)
    begin
      MoveFieldToArea(AField, AArea);
    end;
end;

procedure TPivotFieldList.MoveFieldBefore(AField, ABeforeField: TPivotField);
begin
  if not Assigned(FPivotGrid) then
  begin
    Exit;
  end;

  var LTargetIndex: Integer;

  if Assigned(ABeforeField) then
  begin
    LTargetIndex := ABeforeField.Index;
    if AField.Index < LTargetIndex then
    begin
      Dec(LTargetIndex);
    end;
  end
  else
  begin
    { 대상 없음 = 맨 뒤로 — 전체 컬렉션의 끝은 곧 그 필드가 속한 영역 안에서도 끝이다
      (FieldsInArea 는 컬렉션 순서를 그대로 필터링하므로, 전역 마지막이면 영역 내에서도
      항상 마지막이다). }
    LTargetIndex := FPivotGrid.Engine.Fields.Count - 1;
  end;

  AField.Index := LTargetIndex;
end;

procedure TPivotFieldList.MoveFieldStep(AField: TPivotField; ADelta: Integer);
begin
  if (not Assigned(AField)) or (not Assigned(FPivotGrid)) then
  begin
    Exit;
  end;

  var LPeers := FPivotGrid.Engine.Fields.FieldsInArea(AField.Area);
  var LPos := -1;

  for var I := 0 to High(LPeers) do
  begin
    if LPeers[I] = AField then
    begin
      LPos := I;
      Break;
    end;
  end;

  if LPos < 0 then
  begin
    Exit;
  end;

  if ADelta < 0 then
  begin
    if LPos = 0 then
    begin
      Exit;
    end;

    MoveFieldBefore(AField, LPeers[LPos - 1]);
  end
  else
  begin
    if LPos >= High(LPeers) then
    begin
      Exit;
    end;

    if LPos + 2 <= High(LPeers) then
    begin
      MoveFieldBefore(AField, LPeers[LPos + 2]);
    end
    else
    begin
      MoveFieldBefore(AField, nil);
    end;
  end;

  { 주의: 같은 이유로 pukCube 다 — AreaDropField 의 주석 참조. 영역 내 순서 변경도
    RebuildCube 의 leaf 값 배열 인덱싱 문제에 걸린다. }
  MutateApplied(pukCube);
end;

procedure TPivotFieldList.MoveFieldToArea(AField: TPivotField; AArea: TPivotArea);
begin
  if (not Assigned(AField)) or (AField.Area = AArea) then
  begin
    Exit;
  end;

  AField.Area := AArea;
  MutateApplied(pukCube);
end;

procedure TPivotFieldList.MutateApplied(AKind: TPivotUpdateKind);
begin
  { 지연 중(FDeferLayout=True)이면 RequestUpdate 가 엔진 재계산을 미루므로 OnChanged 가
    뜨지 않는다 — 이때는 우리 표시를 직접 갱신해야 필드를 옮긴 결과가 즉시 보인다.
    지연이 아니면 RequestUpdate 가 곧바로 엔진을 돌려 OnChanged→EngineChanged 로
    되돌아와 RefreshAll 이 이미 불릴 것이므로, 여기서 또 부르면 이중 갱신이라 생략한다. }
  if FDeferLayout then
  begin
    RefreshAll;
  end;

  RequestUpdate(AKind);
end;

procedure TPivotFieldList.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FPivotGrid) then
  begin
    { 그리드가 해제되는 중 — 이미 무너지는 컴포넌트에 RemoveChangeListener/
      RemoveFreeNotification 을 더 부르지 않고(FreeNotification 목록은 TComponent 가
      스스로 정리한다) 참조만 끊는다. }
    FPivotGrid := nil;
    RefreshAll;
  end;
end;

procedure TPivotFieldList.PopulateAvailable(const AFilter: string);
begin
  var LFilter := AFilter.Trim.ToLower;

  { 이전 배치에서 밀린 프로파일 요청은 지금 목록과 무관해졌다 — 버리고 새로 채운다.
    이미 예약된(ForceQueue) 실행 하나가 남아 있을 수 있지만, ProfileNextPending 은
    그때그때의 FProfileQueue 내용만 보므로 이어서 새 목록을 마저 처리할 뿐 문제되지
    않는다(중복 예약 방지는 FProfileRunning 이 맡는다). }
  FProfileQueue.Clear;

  { 주의: 같은 거름말로 다시 채우는 것은 체크 하나·엔진 갱신 때마다 일어난다 — 그때 스크롤과 선택을 처음으로 돌리면 긴 목록의
    아래쪽 필드를 연달아 체크할 수 없고, 키보드로 Space 를 누르면 선택이 사라진다. 같은 거름말이면 되돌려 놓는다
    (차례가 같으므로 같은 번호가 같은 필드다). }
  var LSameList := (LFilter = FLastAvailableFilter) and (FAvailable.Items.Count > 0);
  var LKeepIndex := FAvailable.SelectedIndex;
  var LKeepTop := FAvailable.ScrollTop;
  FLastAvailableFilter := LFilter;

  { 주의: 목록의 Clear 를 쓴다 — Items.Clear 만 하면 선택 인덱스와 스크롤이 옛 목록을 가리킨
    채 남는다. 다시 그리는 것은 아래에서 한 번에 한다(항목마다 그리면 깜빡인다). }
  FAvailable.Clear;
  try
    if (not Assigned(FPivotGrid)) or (not Assigned(FPivotGrid.Engine.Source)) then
    begin
      Exit;
    end;

    var LSource := FPivotGrid.Engine.Source;
    for var I := 0 to LSource.FieldCount - 1 do
    begin
      var LSrcField := LSource.Field(I);

      if (LFilter <> '') and (Pos(LFilter, LSrcField.Caption.ToLower) = 0) then
      begin
        Continue;
      end;

      var LItem := FAvailable.AddItem(LSrcField.Caption, LSrcField.Name);
      LItem.Checked := IsFieldChecked(LSrcField.Name);

      { 숫자·통화는 값 영역으로 자동 배치되고 고유값 수가 행/열 판단에 별 도움이
        안 된다 — 프로파일 대상에서 아예 제외한다(BuildFieldHint/AvailableItemHint 도
        같은 기준으로 건너뛴다). }
      if not (LSrcField.Kind in [pfkNumber, pfkCurrency, pfkDecimal]) then
      begin
        FProfileQueue.Enqueue(LSrcField.Name);
      end;
    end;
  finally
    if LSameList then
    begin
      if (LKeepIndex >= 0) and (LKeepIndex < FAvailable.Items.Count) then
      begin
        FAvailable.SelectedIndex := LKeepIndex;
      end;

      FAvailable.ScrollTop := LKeepTop;
    end;

    FAvailable.Invalidate;
  end;

  { 주의: 지연 계산 — 목록은 이름만으로 즉시 채우고, 고유값 수(캡션의 "(N)")는 필드마다
    한 번에 하나씩 다음 메시지 루프 틱에서 채워 넣는다(TThread.ForceQueue 재귀 예약).
    한꺼번에 전 필드를 훑으면 큰 소스에서 화면이 멎으므로 이렇게 쪼갠다. 힌트(표본 값)는
    이와 별개로 마우스를 올린 순간 Engine.ProfileField 를 직접 불러 얻는다 — 엔진이
    필드별로 캐시하므로 이 배치와 중복 스캔하지 않는다. }
  if (FProfileQueue.Count > 0) and (not FProfileRunning) then
  begin
    FProfileRunning := True;
    { 주의: 메서드 포인터를 그대로 넘기면 이 목록이 파괴된 뒤에도 불린다 — 표식으로 감싼다. }
    TAsync.PostAlive(FAlive, ProfileNextPending);
  end;
end;

procedure TPivotFieldList.ProfileAvailableItem(const AFieldName: string);
begin
  var LIndex := -1;

  for var I := 0 to FAvailable.Items.Count - 1 do
  begin
    if FAvailable.Items[I].Value = AFieldName then
    begin
      LIndex := I;
      Break;
    end;
  end;

  if LIndex < 0 then
  begin
    { 그 사이 검색 필터가 바뀌어 목록에서 빠졌다 — 조용히 건너뛴다 }
    Exit;
  end;

  var LSource := FPivotGrid.Engine.Source;
  var LSrcIndex := LSource.IndexOfField(AFieldName);
  if LSrcIndex < 0 then
  begin
    Exit;
  end;

  var LSrcField := LSource.Field(LSrcIndex);
  var LProfile := FPivotGrid.Engine.ProfileField(LSrcIndex);
  { 항목 캡션은 단순 필드라 대입만으로는 다시 그려지지 않는다 — 명시적으로 무효화한다. }
  FAvailable.Items[LIndex].Caption := CaptionWithCount(LSrcField.Caption, LProfile);
  FAvailable.Invalidate;
end;

procedure TPivotFieldList.ProfileNextPending;
begin
  if (not Assigned(FPivotGrid)) or (not Assigned(FPivotGrid.Engine.Source)) then
  begin
    FProfileQueue.Clear;
    FProfileRunning := False;
    Exit;
  end;

  if FProfileQueue.Count = 0 then
  begin
    FProfileRunning := False;
    Exit;
  end;

  var LFieldName := FProfileQueue.Dequeue;
  ProfileAvailableItem(LFieldName);

  if FProfileQueue.Count > 0 then
  begin
    { 한 필드씩만 처리하고 스스로를 다시 예약한다 — 메시지 루프에 매번 양보하므로
      필드가 아무리 많아도 화면이 멎지 않는다. }
    { 주의: 메서드 포인터를 그대로 넘기면 이 목록이 파괴된 뒤에도 불린다 — 표식으로 감싼다. }
    TAsync.PostAlive(FAlive, ProfileNextPending);
  end
  else
  begin
    FProfileRunning := False;
  end;
end;

procedure TPivotFieldList.RefreshAll;
begin
  RefreshAvailable;

  for var LArea := pvaFilter to pvaValue do
  begin
    RefreshAreaBox(FAreaBoxes[LArea]);
  end;
end;

procedure TPivotFieldList.RefreshAreaBox(ABox: TPivotAreaBox);
begin
  { 영역 캡션은 더 이상 박스 안 그룹 머리글이 아니라 박스 위 별도 라벨(TLabel, Create
    참조)이다 — 박스에는 실제 필드 항목만 채운다. }
  ABox.Items.Clear;

  if not Assigned(FPivotGrid) then
  begin
    Exit;
  end;

  for var LField in FPivotGrid.Engine.Fields.FieldsInArea(ABox.Area) do
  begin
    var LItem := ABox.Add(LField.DisplayCaption);
    LItem.Data := LField;
  end;
end;

procedure TPivotFieldList.RefreshAvailable;
begin
  PopulateAvailable(FSearch.Text);
end;

procedure TPivotFieldList.RemoveAllFieldsNamed(const AFieldName: string);
begin
  if not Assigned(FPivotGrid) then
  begin
    Exit;
  end;

  var LFields := FPivotGrid.Engine.Fields;
  for var I := LFields.Count - 1 downto 0 do
  begin
    if SameText(LFields[I].FieldName, AFieldName) then
    begin
      LFields.Delete(I);
    end;
  end;
end;

procedure TPivotFieldList.RemoveField(AField: TPivotField);
begin
  if (not Assigned(AField)) or (not Assigned(FPivotGrid)) then
  begin
    Exit;
  end;

  FPivotGrid.Engine.Fields.Delete(AField.Index);
  MutateApplied(pukCube);
end;

procedure TPivotFieldList.RequestUpdate(AKind: TPivotUpdateKind);
begin
  if FDeferLayout then
  begin
    if AKind > FPending then
    begin
      FPending := AKind;
    end;

    UpdateApplyButton;
    Exit;
  end;

  ApplyNow(AKind);
end;

procedure TPivotFieldList.SetDeferLayout(const AValue: Boolean);
begin
  if FDeferLayout = AValue then
  begin
    Exit;
  end;

  FDeferLayout := AValue;

  if (not FDeferLayout) and (FPending <> pukNone) then
  begin
    ApplyPending;
  end;

  UpdateApplyButton;
end;

procedure TPivotFieldList.SetPivotGrid(const AValue: TPivotGrid);
begin
  if FPivotGrid = AValue then
  begin
    Exit;
  end;

  if Assigned(FPivotGrid) then
  begin
    FPivotGrid.RemoveChangeListener(EngineChanged);
    { 주의: 대상이 우리보다 먼저 해제되면(예: 나란히 놓인 형제 컴포넌트라 Owner 관계가
      아닌 경우) FreeNotification 없이는 Notification(opRemove) 콜백이 전혀 오지
      않는다 — 등록 해제도 반드시 짝을 맞춘다. }
    FPivotGrid.RemoveFreeNotification(Self);
  end;

  FPivotGrid := AValue;

  if Assigned(FPivotGrid) then
  begin
    FPivotGrid.FreeNotification(Self);
    { OnChanged 를 직접 건드리지 않는다 — 그리드가 Engine.OnChanged 의 유일한 구독자를
      맡고(TPivotGrid 생성자) 자기 처리를 끝낸 뒤 리스너들에게 뿌린다
      (AddChangeListener). 여러 구독자가 단일 핸들러 프로퍼티를 놓고 다투지 않는다. }
    FPivotGrid.AddChangeListener(EngineChanged);
  end;

  RefreshAll;
end;

procedure TPivotFieldList.ShowFieldContextMenu(ASender: TObject; ABox: TPivotAreaBox;
  AField: TPivotField; const AScreenPt: TPoint);
begin
  if (not Assigned(AField)) or (not Assigned(FPivotGrid)) then
  begin
    Exit;
  end;

  var LPeers := FPivotGrid.Engine.Fields.FieldsInArea(AField.Area);
  var LPos := -1;

  for var I := 0 to High(LPeers) do
  begin
    if LPeers[I] = AField then
    begin
      LPos := I;
      Break;
    end;
  end;

  var LMenu := TPopupMenu.Create(nil);
  try
    var LMoveMenu := LMenu.AddSubmenu('영역으로 이동');

    for var LArea := pvaFilter to pvaValue do
    begin
      var LMoveItem := LMoveMenu.AddItem(AreaCaptionOf(LArea), MakeMoveHandler(AField, LArea));
      LMoveItem.Enabled := AField.Area <> LArea;
    end;

    LMenu.AddSeparator;

    var LUpItem := LMenu.AddItem(SLang('pivot.fieldlist.menu.moveup'),
      procedure(ASenderItem: TObject)
      begin
        MoveFieldStep(AField, -1);
      end);
    LUpItem.Enabled := LPos > 0;

    var LDownItem := LMenu.AddItem(SLang('pivot.fieldlist.menu.movedown'),
      procedure(ASenderItem: TObject)
      begin
        MoveFieldStep(AField, 1);
      end);
    LDownItem.Enabled := (LPos >= 0) and (LPos < High(LPeers));

    LMenu.AddSeparator;

    LMenu.AddItem(SLang('pivot.fieldlist.menu.remove'),
      procedure(ASenderItem: TObject)
      begin
        RemoveField(AField);
      end);

    LMenu.AddSeparator;

    { 집계·값 표시 형식은 값 영역 필드에서만 의미가 있다 — 다른 영역에서는 비활성. }
    var LSettingsItem := LMenu.AddItem(SLang('pivot.fieldlist.menu.settings'),
      procedure(ASenderItem: TObject)
      begin
        EditFieldSettings(AField);
      end);
    LSettingsItem.Enabled := AField.Area = pvaValue;

    LMenu.Popup(AScreenPt.X, AScreenPt.Y);
  finally
    LMenu.Free;
  end;
end;

procedure TPivotFieldList.UpdateApplyButton;
begin
  FApplyButton.Visible := FDeferLayout;
  FApplyButton.Enabled := FPending <> pukNone;
end;

procedure TPivotFieldList.ValueItemDblClick(AIndex: Integer);
begin
  var LBox := FAreaBoxes[pvaValue];
  if (AIndex < 0) or (AIndex >= LBox.Items.Count) then
  begin
    Exit;
  end;

  { 박스 항목은 이제 전부 실제 필드다(그룹 머리글 없음) — Data 미할당 방어만 유지. }
  var LData := LBox.Items[AIndex].Data;
  if not Assigned(LData) then
  begin
    Exit;
  end;

  EditFieldSettings(TPivotField(LData));
end;

function TPivotFieldList.UIARole: TUIARole;
begin
  Result := urList;
end;

function TPivotFieldList.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPivotFieldList.UIAValue: string;
begin
  Result := '';
end;

function TPivotFieldList.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TPivotFieldList.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPivotFieldList.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TPivotFieldList.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPivotFieldList.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TPivotFieldList.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPivotFieldList.UIASetValue(const AValue: string);
begin
  // 읽기 전용 컨테이너 — 무동작.
end;

function TPivotFieldList.UIAElements: TUIAElements;
begin
  { 자식(검색상자·체크 목록·4영역 박스)은 각자 HWND 를 가진 컨트롤이라 자체 UIA
    프래그먼트를 낸다 — 여기서 중복 노출하지 않는다. }
  Result := nil;
end;

procedure TPivotFieldList.UIAElementInvoke(const AId: Integer);
begin
  // 내부 논리 요소 없음.
end;

procedure TPivotFieldList.UIAElementSelect(const AId: Integer);
begin
  // 내부 논리 요소 없음.
end;

procedure TPivotFieldList.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 논리 요소 없음.
end;

function TPivotFieldList.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPivotFieldList.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님.
end;

procedure TPivotFieldList.UIAElementToggle(const AId: Integer);
begin
  // 내부 논리 요소 없음.
end;

function TPivotFieldList.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPivotFieldList.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TPivotFieldList.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPivotFieldList.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;
{$ENDREGION}

end.
