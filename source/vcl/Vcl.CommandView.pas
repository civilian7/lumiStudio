/// <summary>
///   명령 뷰 — 검색 에디트에 붙어 입력에 따라 명령을 퍼지 검색해 스크롤 목록으로 보여주고,
///   선택한 명령을 실행한다. VS Code 등의 <b>커맨드 팔레트</b> UX 를 구현한 것이며,
///   이름은 라이브러리의 뷰 계열(<c>TNavView</c> · <c>TTextViewer</c> 등)에 맞춰
///   <c>TCommandView</c> 로 둔다.
/// </summary>
unit Vcl.CommandView;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.CommandManager,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.WinXCtrls,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>명령 팔레트에 한 줄로 표시되는 항목.</summary>
  TCommandViewItem = record
    Command: TCommand;
    /// <summary>오른쪽에 보일 분류 — 명령의 <c>Category</c>, 비어 있으면 이름에서 딴 것(<c>CategoryFromName</c>).</summary>
    Category: string;
    /// <summary>캡션 뒤에 흐리게 보일 설명 — 명령의 <c>Description</c>(<c>ShowDetail</c> 일 때만).</summary>
    Detail: string;
    Score: Integer;
    /// <summary>캡션에서 맞은 글자의 위치(1부터). 초성으로 맞은 음절은 그 음절 전체다.</summary>
    MatchPositions: TArray<Integer>;
    /// <summary>검색 전 목록에서의 순서(최근에 쓴 것이 앞) — 점수가 같을 때 이 순서를 지킨다.</summary>
    Order: Integer;
  end;

  /// <summary>한 줄을 이루는 조각들의 자리(클라이언트 좌표). 그리기와 시험이 같은 계산을 쓴다.</summary>
  TCommandViewParts = record
    /// <summary>캡션 글자가 차지하는 자리.</summary>
    Caption: TRect;
    /// <summary>설명이 그려지는 자리. 설명이 없거나 놓을 자리가 없으면 빈 사각형.</summary>
    Detail: TRect;
    /// <summary>설명이 자리보다 길어 말줄임(…)으로 잘리는가.</summary>
    DetailTrimmed: Boolean;
    /// <summary>분류 글자의 자리. 분류가 없으면 빈 사각형.</summary>
    Category: TRect;
    /// <summary>단축키 캡의 자리. 단축키가 없으면 빈 사각형.</summary>
    Shortcut: TRect;
  end;

  /// <summary>
  ///   명령 검색 결과 뷰. 검색 에디트 아래에 드롭다운 팝업으로 결과를 표시한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCommandView = class(TScrollControl, IAccessibleControl)
  private
    FAllCommands: TList<TCommand>;
    FCategoryFromName: Boolean;
    { 명령의 원본 — 목록을 고를 때마다 여기서 다시 뜬다(RefreshCommands 참조). }
    FManager: TCommandManager;
    { 목록을 띄운 창(검색 상자가 든 폼) — 그 창의 덧그림 층에 그린다. 숨어 있으면 nil. ShowBelow 참조. }
    FOverlayHost: TComponent;
    // 명령 → FAllCommands 상 고정 인덱스(Attach 시 1회 구축, 재필터링에 불변). UIA 요소 Id 로 사용.
    FCommandIndex: TDictionary<TCommand, Integer>;
    FHoverIndex: Integer;
    FItems: TList<TCommandViewItem>;
    FSearchBox: TSearchBox;
    FSelectedIndex: Integer;
    FShowDetail: Boolean;

    procedure DoActivated;
    function  IsShowing: Boolean;
    /// <summary>검색 상자가 든 창의 덧그림 층에 목록을 띄운다. 창을 찾지 못하면 False.</summary>
    function  ShowInWindow(ASearchBox: TSearchBox; AWidth, AHeight: Integer): Boolean;
    procedure DoTextChanged(const AText: string);
    procedure DoSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { 검색 상자 이벤트 — Attach 가 상자에 건다. }
    procedure SearchTextChanged(ASender: TObject; const AText: string);
    procedure SearchActivate(ASender: TObject);
    procedure SearchDeactivate(ASender: TObject);
    procedure EnsureItemVisible(AIndex: Integer);
    function  GetItem(AIndex: Integer): TCommandViewItem;
    function  GetItemCount: Integer;
    function  MakeItem(ACommand: TCommand; AOrder: Integer): TCommandViewItem;
    /// <summary>한 줄의 조각 자리를 잰다 — 캔버스의 글꼴은 본문 글꼴이어야 한다.</summary>
    function  MeasureParts(const AItem: TCommandViewItem; const ARow: TRect): TCommandViewParts;
    procedure SetCategoryFromName(AValue: Boolean);
    procedure SetShowDetail(AValue: Boolean);
    /// <summary>
    ///   캡션을 그리되 <c>MatchPositions</c> 에 든 글자만 강조색으로 칠한다.
    /// </summary>
    /// <param name="AItem">그릴 항목.</param>
    /// <param name="AX">시작 X.</param>
    /// <param name="AY">시작 Y.</param>
    /// <param name="ANormalColor">일반 글자색.</param>
    /// <param name="AMatchColor">매칭 글자색.</param>
    procedure DrawCaptionWithMatches(const AItem: TCommandViewItem;
      AX, AY: Integer; ANormalColor, AMatchColor: TColor);
    function  FindItemIndexById(const AId: Integer): Integer;
    procedure ExecuteSelected;

    /// <summary>지금 배율에서의 한 줄 높이.</summary>
    /// <remarks>
    ///   주의: <b>그리기·스크롤·히트테스트가 모두 이것을 쓴다.</b> 한 곳만 스케일하면
    ///   눈에 보이는 줄과 클릭이 먹는 줄이 어긋난다 — 고배율에서만 나는 결함이라
    ///   96DPI 로 개발하면 드러나지 않는다.
    /// </remarks>
    /// <returns>줄 높이(픽셀).</returns>
    function  ItemHeight: Integer;
    procedure UpdateContentSize;
  protected
    // IAccessibleControl — UIA 리스트(Selection FragmentRoot + 명령 항목 프래그먼트) 노출.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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

    procedure CreateParams(var Params: TCreateParams); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   검색 박스를 연결하고 명령 목록을 로드합니다.
    /// </summary>
    procedure Attach(ASearchBox: TSearchBox; ACommands: TCommandManager);

    /// <summary>
    ///   팝업을 표시합니다.
    /// </summary>
    procedure ShowBelow(ASearchBox: TSearchBox);

    /// <summary>
    ///   팝업을 숨깁니다.
    /// </summary>
    procedure Hide;
    procedure RefreshCommands;

    /// <summary>
    ///   검색어에 맞는 명령으로 <see cref="Items"/> 를 다시 채운다(팝업은 건드리지 않는다). 검색 상자에 글자를 치면 불린다.
    /// </summary>
    /// <param name="AText">검색어. 비어 있으면 모든 명령.</param>
    /// <remarks>
    ///   캡션만 견준다(<c>System.Hangul.HangulFuzzyMatch</c>) — 영문은 흩어 찾기, 한글은 초성('ㅍㅇ')·섞어 쓰기('파ㅇ')·
    ///   조합 중인 글자로도 맞는다. 점수가 높은 것이 앞, 같으면 캡션의 앞쪽에서 맞은 것, 그다음은 최근에 쓴 순서다.
    /// </remarks>
    procedure FilterCommands(const AText: string);
    /// <summary>지금 목록의 한 줄에서 캡션·설명·분류·단축키가 놓이는 자리(스크롤 반영, 클라이언트 좌표).</summary>
    /// <param name="AIndex"><see cref="Items"/> 의 인덱스.</param>
    function  ItemParts(AIndex: Integer): TCommandViewParts;
    /// <summary>지금 목록(검색 결과)의 줄 수.</summary>
    property ItemCount: Integer read GetItemCount;
    /// <summary>지금 목록의 줄 — 점수순.</summary>
    property Items[AIndex: Integer]: TCommandViewItem read GetItem;
  published
    /// <summary>
    ///   명령의 <c>Category</c> 가 비어 있을 때 이름의 앞머리(<c>cmd.ai.explain</c> → <c>ai</c>)를 분류로 보일지 — 기본 True.
    /// </summary>
    /// <remarks>이름이 내부용이라 보여 줄 것이 못 되면 끈다(앱 셸의 팔레트는 끄고 분류를 직접 채운다).</remarks>
    property CategoryFromName: Boolean read FCategoryFromName write SetCategoryFromName default True;
    /// <summary>명령의 <c>Description</c> 을 캡션 뒤에 흐리게 보일지 — 기본 False.</summary>
    /// <remarks>
    ///   자리가 모자라면 말줄임(…)으로 자른다. 검색 대상은 아니다 — 캡션만 견준다.
    ///   주의: <c>Description</c> 은 본래 툴팁의 긴 설명이라 기본은 끈다. 짧은 보조 글(경로·코드)을 넣는 목록에서 켠다.
    /// </remarks>
    property ShowDetail: Boolean read FShowDetail write SetShowDetail default False;
    /// <summary>검색 상자가 띄울 때까지 숨어 있는 팝업이다 — 기본 False.</summary>
    property Visible default False;
  end;

/// <summary>명령 이름의 앞머리를 분류로 딴다 — <c>cmd.ai.explain</c> → <c>ai</c>, <c>window.close</c> → <c>window</c>.</summary>
/// <param name="ACommandName">명령 이름. 앞의 <c>cmd.</c> 은 뗀다.</param>
/// <returns>마지막 점 앞까지. 점이 없으면 빈 문자열.</returns>
function CommandCategoryFromName(const ACommandName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.IOUtils,
  System.Math,
  System.Types,
  System.Lang,
  System.Hangul,
  Vcl.Base.Controls,
  Vcl.Style,
  System.Utils;
{$ENDREGION}

const
  { 주의: 96DPI 기준 논리값 — 쓸 때 Sc 로 올린다. 이름의 _96 이 그 약속이다.
    그대로 그리면 150% 에서 글자만 커지고 행 높이는 28px 로 남아 글자가 잘린다. }
  ITEM_HEIGHT_96 = 28;
  MAX_VISIBLE = 12;   { 개수 — 스케일 대상이 아니다 }
  POPUP_WIDTH_96 = 420;
  POPUP_HEIGHT_96 = ITEM_HEIGHT_96 * MAX_VISIBLE;
  TEXT_LEFT_96 = 32;   { 아이콘 유무와 무관하게 텍스트 시작 위치 통일 }
  SHORTCUT_RIGHT_96 = 12;
  SHORTCUT_GAP_96 = 8;   { 단축키 캡과 분류 사이 }
  PART_GAP_96 = 12;      { 캡션·설명·분류 사이 }
  DETAIL_MIN_96 = 24;    { 설명을 놓을 최소 폭 — 이보다 좁으면 말줄임표만 남으므로 그리지 않는다 }

function CommandCategoryFromName(const ACommandName: string): string;
begin
  { cmd.ai.explain → ai, cmd.execute_all → (빈 문자열) }
  Result := ACommandName;

  if Result.StartsWith('cmd.') then
    Delete(Result, 1, 4);

  var LP := Result.LastIndexOf('.');
  if LP > 0 then
    Result := Copy(Result, 1, LP)
  else
    Result := '';
end;

{$REGION 'TCommandView'}

constructor TCommandView.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TList<TCommandViewItem>.Create;
  FAllCommands := TList<TCommand>.Create;
  FCommandIndex := TDictionary<TCommand, Integer>.Create;
  FSelectedIndex := 0;
  FHoverIndex := -1;
  FCategoryFromName := True;
  Visible := False;
  Width := Sc(POPUP_WIDTH_96);
  ScrollBarVisible := sbvVertical;

  { 디자이너에서 떨어뜨렸을 때 보이도록 높이를 준다 — 실행 중에는 열 때 항목 수로 다시 잡는다. }
  Height := Sc(POPUP_HEIGHT_96);
end;

destructor TCommandView.Destroy;
begin
  { 셧다운 시 FSearchBox 가 우리보다 먼저 free 될 수 있음 (CaptionBar.Destroy 시점).
    FSearchBox 는 즉시 nil 로 무효화만 — stale pointer 접근 차단.
    콜백 정리는 Form.Main.DoDestroy 가 SearchBox 살아있을 때 FCommandView 를
    FreeAndNil 하여 안전 보장. }
  FSearchBox := nil;
  Hide;
  FItems.Free;
  FAllCommands.Free;
  FCommandIndex.Free;

  inherited;
end;

procedure TCommandView.CreateParams(var Params: TCreateParams);
begin
  inherited;

  Params.Style := WS_POPUP or WS_BORDER;
  Params.ExStyle := WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  Params.WndParent := 0;
end;

procedure TCommandView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 목록을 띄운 창이 먼저 사라진다 — 덧그림 층도 함께 갔으니 잊기만 한다.
  if (Operation = opRemove) and (AComponent = FOverlayHost) then
  begin
    FOverlayHost := nil;
  end;
end;

procedure TCommandView.Attach(ASearchBox: TSearchBox; ACommands: TCommandManager);
begin
  FSearchBox := ASearchBox;
  FSearchBox.OnTextChanged := SearchTextChanged;
  FSearchBox.OnSearchKeyDown := DoSearchKeyDown;
  FSearchBox.OnActivate := SearchActivate;
  FSearchBox.OnDeactivate := SearchDeactivate;

  FManager := ACommands;
  RefreshCommands;
end;

procedure TCommandView.RefreshCommands;
begin
  { 주의: 명령 목록을 붙일 때 한 번 떠 두면, 그 뒤 지워진 명령(목록 항목 삭제, 자식 프레임의 명령 목록 소멸)을 날 포인터로
    들고 있다가 검색에서 읽어 AV 가 난다. 고를 때마다 매니저에서 다시 뜬다 — 명령 수는 많아야 수백이다. }
  if FManager = nil then
  begin
    Exit;
  end;

  FAllCommands.Clear;

  for var LCmd in FManager.Items.Values do
  begin
    { 캡션이 있고, 실행 가능하고, 미번역(cmd.으로 시작) 제외 }
    if (LCmd.Caption <> '') and Assigned(LCmd.OnExecute) and
       not LCmd.Caption.StartsWith('cmd.') then
      FAllCommands.Add(LCmd);
  end;

  { 주의: 최근에 쓴 것을 위로, 나머지는 캡션 알파벳 순.
    쓸수록 손이 짧아지는 것이 팔레트의 값어치다 — 매번 같은 자리에서 찾게 하면
    목록을 훑는 시간이 줄지 않는다. 한 번도 안 쓴 것끼리는 이름순이라 자리가 안정적이다. }
  FAllCommands.Sort(TComparer<TCommand>.Construct(
    function(const A, B: TCommand): Integer
    begin
      if A.LastUsed <> B.LastUsed then
      begin
        { 최근일수록 앞 — 큰 값이 먼저다. }
        Result := CompareValue(B.LastUsed, A.LastUsed);
        Exit;
      end;

      Result := CompareText(A.Caption, B.Caption);
    end)
  );

  { 명령 → 고정 인덱스 매핑 구축(재필터링 무관 안정 Id — UIA 요소 Id 로 사용). }
  FCommandIndex.Clear;
  for var I := 0 to FAllCommands.Count - 1 do
  begin
    FCommandIndex.AddOrSetValue(FAllCommands[I], I);
  end;
end;

procedure TCommandView.ShowBelow(ASearchBox: TSearchBox);
begin
  if FItems.Count = 0 then
  begin
    Hide;
    Exit;
  end;

  var LH := Min(FItems.Count, MAX_VISIBLE) * ItemHeight + Sc(4);
  var LW := Max(Sc(POPUP_WIDTH_96), ASearchBox.Width);

  { 주의: 창 없는 플랫폼에서 컨트롤의 Handle 은 그리지도 옮겨지지도 않는 도우미 창이다 — SetBounds 로 자리를 줘도
    그 창은 0×0 으로 남아, 목록이 「보이는 상태」인데 화면에는 아무것도 없었다(키로는 고르고 실행까지 됐다).
    그래서 검색 상자가 든 창의 덧그림 층(힌트·창 안 메뉴가 쓰는 층)에 그린다. 창을 찾지 못할 때만 옛 길로 간다. }
  if not ShowInWindow(ASearchBox, LW, LH) then
  begin
    var LPt := ASearchBox.ClientToScreen(Point(0, ASearchBox.Height));
    if not HandleAllocated then
    begin
      HandleNeeded;
    end;

    SetBounds(LPt.X, LPt.Y + 2, LW, LH);
    ShowWindow(Handle, SW_SHOWNOACTIVATE);
  end;

  ScrollTop := 0;
  UpdateContentSize;
  Visible := True;
  Invalidate;
end;

function TCommandView.ShowInWindow(ASearchBox: TSearchBox; AWidth, AHeight: Integer): Boolean;
begin
  var LHost := Vcl.Base.Controls.TControl(ASearchBox).WindowControl;
  if not Assigned(LHost) or (TComponent(LHost) = Self) then
  begin
    Exit(False);
  end;

  if FOverlayHost <> LHost then
  begin
    Hide;
    FOverlayHost := LHost;

    // 창이 먼저 사라질 수 있다(Notification).
    LHost.FreeNotification(Self);
  end;

  { 마우스를 받는 덧그림이다(항목을 눌러 실행한다). 다시 더하면 맨 위로 올라온다. }
  LHost.AddOverlay(Self, True);

  { 검색 상자 바로 아래, 창의 단위로. 오른쪽으로 창을 넘으면 창 안으로 민다. }
  var LBoxLeft, LBoxTop: Single;
  Vcl.Base.Controls.TControl(ASearchBox).WindowOrigin(LBoxLeft, LBoxTop);
  var LLeft := Round(LBoxLeft);
  var LRoom := Trunc(Vcl.Base.Controls.TControl(LHost).Width) - AWidth;
  if LLeft > LRoom then
  begin
    LLeft := Max(0, LRoom);
  end;

  SetBounds(LLeft, Round(LBoxTop) + ASearchBox.Height + 2, AWidth, AHeight);
  Result := True;
end;

function TCommandView.IsShowing: Boolean;
begin
  Result := Visible and (Assigned(FOverlayHost) or (HandleAllocated and IsWindowVisible(Handle)));
end;

procedure TCommandView.Hide;
begin
  if Assigned(FOverlayHost) then
  begin
    var LHost := Vcl.Base.Controls.TWinControl(FOverlayHost);
    FOverlayHost := nil;
    LHost.RemoveFreeNotification(Self);
    LHost.RemoveOverlay(Self);
    Visible := False;
    Exit;
  end;

  if Visible then
  begin
    Visible := False;
    if HandleAllocated then
    begin
      ShowWindow(Handle, SW_HIDE);
    end;
  end;
end;

procedure TCommandView.SearchTextChanged(ASender: TObject; const AText: string);
begin
  DoTextChanged(AText);
end;

procedure TCommandView.SearchActivate(ASender: TObject);
begin
  DoActivated;
end;

procedure TCommandView.SearchDeactivate(ASender: TObject);
begin
  Hide;
end;

procedure TCommandView.DoActivated;
begin
  { MRU 제거 — 검색어 입력 시 fuzzy 매칭으로만 노출. 빈 입력 시 숨김. }
  Hide;
end;

procedure TCommandView.DoTextChanged(const AText: string);
begin
  { 주의: 비울 때 지난 결과도 버린다 — 남겨 두면 빈 칸에서 Enter 가 숨은 지난 결과의 첫 명령을 실행했다. }
  if AText = '' then
  begin
    FItems.Clear;
    FSelectedIndex := -1;
    Hide;
    Exit;
  end;

  FilterCommands(AText);
  FSelectedIndex := 0;
  if FItems.Count > 0 then
    ShowBelow(FSearchBox)
  else
    Hide;
end;

procedure TCommandView.DoSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  // 목록이 보일 때만 고르고 실행한다 — 숨은 목록의 선택을 옮기거나 실행하지 않는다.
  if (Key in [VK_DOWN, VK_UP, VK_RETURN]) and not IsShowing then
  begin
    Exit;
  end;

  case Key of
  VK_DOWN:
    begin
      if FItems.Count > 0 then
      begin
        FSelectedIndex := Min(FSelectedIndex + 1, FItems.Count - 1);
        EnsureItemVisible(FSelectedIndex);
        Invalidate;
      end;
      Key := 0;
    end;
  VK_UP:
    begin
      if FItems.Count > 0 then
      begin
        FSelectedIndex := Max(FSelectedIndex - 1, 0);
        EnsureItemVisible(FSelectedIndex);
        Invalidate;
      end;
      Key := 0;
    end;
  VK_RETURN:
    begin
      ODS('[Palette] Enter pressed, selectedIdx=%d', [FSelectedIndex]);
      ExecuteSelected;
      Key := 0;
    end;
  VK_ESCAPE:
    begin
      Hide;
      if FSearchBox <> nil then
        FSearchBox.Clear;
      Key := 0;
    end;
  end;
end;

procedure TCommandView.DrawCaptionWithMatches(const AItem: TCommandViewItem;
  AX, AY: Integer; ANormalColor, AMatchColor: TColor);
begin
  var LText := AItem.Command.Caption;
  if LText = '' then
  begin
    Exit;
  end;

  { 강조가 없으면 통째로 한 번에 그린다 — 글자 단위 렌더는 커닝이 사라져 글자 사이가
    미세하게 벌어진다. 필요할 때만 감수한다. }
  if Length(AItem.MatchPositions) = 0 then
  begin
    D2D.DrawText(LText, AX, AY, ANormalColor);
    Exit;
  end;

  { 매칭 위치를 빠르게 조회하려고 불리언 배열로 펼친다(퍼지라 위치가 흩어져 있다). }
  var LHit: TArray<Boolean>;
  SetLength(LHit, Length(LText) + 2);
  for var LPos in AItem.MatchPositions do
  begin
    if (LPos >= Low(LText)) and (LPos <= High(LText)) then
    begin
      LHit[LPos] := True;
    end;
  end;

  { 주의: 색이 같은 글자끼리 묶어 그린다. 한 글자씩 그리면 커닝이 사라지고, 풀어 쓴 자모(첫가끝)나 대행 쌍처럼
    여러 코드 단위로 된 글자가 쪼개져 깨진다 — 맞은 위치는 그런 글자의 코드 단위를 모두 담고 있다(HangulFuzzyMatch). }
  var LX := AX;
  var LRunStart := Low(LText);
  for var I := Low(LText) + 1 to High(LText) + 1 do
  begin
    if (I <= High(LText)) and (LHit[I] = LHit[LRunStart]) then
    begin
      Continue;
    end;

    var LRun := Copy(LText, LRunStart, I - LRunStart);
    var LCol := ANormalColor;
    if LHit[LRunStart] then
    begin
      LCol := AMatchColor;
    end;

    D2D.DrawText(LRun, LX, AY, LCol);
    Inc(LX, D2D.TextWidth(LRun));
    LRunStart := I;
  end;
end;

function TCommandView.GetItem(AIndex: Integer): TCommandViewItem;
begin
  Result := FItems[AIndex];
end;

function TCommandView.GetItemCount: Integer;
begin
  Result := FItems.Count;
end;

function TCommandView.MakeItem(ACommand: TCommand; AOrder: Integer): TCommandViewItem;
begin
  Result := Default(TCommandViewItem);
  Result.Command := ACommand;
  Result.Order := AOrder;

  { 분류는 명령이 준 것(앱이 번역해 넣은 글)이 먼저다 — 이름에서 딴 것은 영문 식별자라 비었을 때만 쓴다. }
  Result.Category := ACommand.Category;
  if (Result.Category = '') and FCategoryFromName then
  begin
    Result.Category := CommandCategoryFromName(ACommand.Name);
  end;

  if FShowDetail then
  begin
    Result.Detail := ACommand.Description;
  end;
end;

procedure TCommandView.SetCategoryFromName(AValue: Boolean);
begin
  if FCategoryFromName <> AValue then
  begin
    FCategoryFromName := AValue;
    Invalidate;
  end;
end;

procedure TCommandView.SetShowDetail(AValue: Boolean);
begin
  if FShowDetail <> AValue then
  begin
    FShowDetail := AValue;
    Invalidate;
  end;
end;

procedure TCommandView.FilterCommands(const AText: string);
begin
  RefreshCommands;
  FItems.Clear;

  for var I := 0 to FAllCommands.Count - 1 do
  begin
    var LCmd := FAllCommands[I];
    var LItem := MakeItem(LCmd, I);

    { 빈 텍스트: 전체 표시(HangulFuzzyMatch 가 점수 0 으로 모두 맞다고 한다) }
    if not HangulFuzzyMatch(LCmd.Caption, AText, LItem.Score, LItem.MatchPositions) then
    begin
      Continue;
    end;

    if (AText <> '') and not LCmd.Enabled then
    begin
      Dec(LItem.Score, 100);
    end;

    FItems.Add(LItem);
  end;

  { 점수 내림차순. 주의: 점수가 같으면 캡션의 앞쪽에서 맞은 것, 그래도 같으면 검색 전 순서(최근에 쓴 것이 앞)다 —
    이 둘이 없으면 정렬이 같은 점수끼리의 순서를 보장하지 않아 같은 검색어에도 줄이 뒤바뀐다. }
  { 초성만으로 찾을 때는 가나다순이다: 초성은 여러 낱말에 고루 맞아 점수로는 앞뒤가 뜻 없이 갈린다("ㅍㅇ" 에 판매
    입력이 파일 열기보다 앞). 쓸 수 없는 명령만 뒤로 보낸다. 음절을 친 검색("파", "설정")은 점수순 그대로다. }
  var LByName := AText.Trim <> '';
  for var LChar in AText do
  begin
    var LCode := Ord(LChar);
    if not ((LChar = ' ') or ((LCode >= $3131) and (LCode <= $314E)) or ((LCode >= $1100) and (LCode <= $1112))) then
    begin
      LByName := False;
      Break;
    end;
  end;

  FItems.Sort(TComparer<TCommandViewItem>.Construct(
    function(const A, B: TCommandViewItem): Integer
    begin
      if LByName then
      begin
        Result := Ord(not A.Command.Enabled) - Ord(not B.Command.Enabled);
        if Result = 0 then
        begin
          Result := CompareStr(A.Command.Caption, B.Command.Caption);
        end;

        if Result = 0 then
        begin
          Result := A.Order - B.Order;
        end;

        Exit;
      end;

      Result := B.Score - A.Score;
      if (Result = 0) and (Length(A.MatchPositions) > 0) and (Length(B.MatchPositions) > 0) then
      begin
        Result := A.MatchPositions[0] - B.MatchPositions[0];
      end;

      if Result = 0 then
      begin
        Result := A.Order - B.Order;
      end;
    end)
  );
end;

function TCommandView.MeasureParts(const AItem: TCommandViewItem; const ARow: TRect): TCommandViewParts;
begin
  Result := Default(TCommandViewParts);
  var LRight := ARow.Right - Sc(SHORTCUT_RIGHT_96);

  { 오른쪽부터: 단축키 캡 → 분류. 남은 자리에 왼쪽부터 캡션 → 설명. }
  if AItem.Command.Shortcut <> '' then
  begin
    var LOrigSize := D2D.FontSize;
    D2D.SetFont(D2D.FontFamily, Max(7, LOrigSize - 1), False);
    var LShortcutW := D2D.MeasureKbdCap(AItem.Command.Shortcut);

    { 주의: 캡 높이는 <캔버스에> 묻는다. 96DPI 상수 16 을 여기 적으면 배율이 안 걸린 값과
      견주게 되어 고DPI 에서 캡이 위로 치우친다. }
    var LKbdY := ARow.Top + (ARow.Height - D2D.KbdCapHeight) div 2;
    Result.Shortcut := Rect(LRight - LShortcutW, LKbdY, LRight, LKbdY + D2D.KbdCapHeight);
    D2D.SetFont(D2D.FontFamily, LOrigSize, False);
    LRight := Result.Shortcut.Left - Sc(SHORTCUT_GAP_96);
  end;

  if AItem.Category <> '' then
  begin
    Result.Category := Rect(LRight - D2D.TextWidth(AItem.Category), ARow.Top, LRight, ARow.Bottom);
    LRight := Result.Category.Left - Sc(PART_GAP_96);
  end;

  var LLeft := ARow.Left + Sc(TEXT_LEFT_96);
  Result.Caption := Rect(LLeft, ARow.Top, LLeft + D2D.TextWidth(AItem.Command.Caption), ARow.Bottom);

  if AItem.Detail <> '' then
  begin
    var LDetailLeft := Result.Caption.Right + Sc(PART_GAP_96);
    var LRoom := LRight - LDetailLeft;
    if LRoom >= Sc(DETAIL_MIN_96) then
    begin
      var LDetailW := D2D.TextWidth(AItem.Detail);
      Result.DetailTrimmed := LDetailW > LRoom;
      Result.Detail := Rect(LDetailLeft, ARow.Top, LDetailLeft + Min(LDetailW, LRoom), ARow.Bottom);
    end;
  end;
end;

function TCommandView.ItemParts(AIndex: Integer): TCommandViewParts;
begin
  { 그리기와 같은 캔버스·같은 글꼴 준비로 잰다 — 아직 그린 적이 없으면 캔버스부터 만든다. }
  InitD2D;
  PrepareCanvasFont;

  var LTop := AIndex * ItemHeight - ScrollTop;
  Result := MeasureParts(FItems[AIndex], Rect(0, LTop, ClientWidth, LTop + ItemHeight));
end;

function TCommandView.ItemHeight: Integer;
begin
  Result := Sc(ITEM_HEIGHT_96);
end;

procedure TCommandView.ExecuteSelected;
begin
  ODS('[Palette] ExecuteSelected: idx=%d, count=%d', [FSelectedIndex, FItems.Count]);

  if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    var LCmd := FItems[FSelectedIndex].Command;
    ODS('[Palette] Execute: %s (%s)', [LCmd.Name, LCmd.Caption]);

    Hide;
    if FSearchBox <> nil then
      FSearchBox.Clear;

    if Assigned(LCmd.OnExecute) then
      LCmd.Execute;
  end;
end;

function TCommandView.FindItemIndexById(const AId: Integer): Integer;
begin
  // AId 는 FAllCommands 상의 고정 인덱스(안정 Id). 현재 필터링된 FItems 내에서
  // 동일 Command 를 가진 항목의 (레이스에 노출되는) 인덱스로 역해석한다.
  Result := -1;
  if (AId < 0) or (AId >= FAllCommands.Count) then
  begin
    Exit;
  end;

  var LCmd := FAllCommands[AId];
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Command = LCmd then
    begin
      Exit(I);
    end;
  end;
end;

procedure TCommandView.EnsureItemVisible(AIndex: Integer);
begin
  var LItemTop := AIndex * ItemHeight;
  var LItemBottom := LItemTop + ItemHeight;

  if LItemTop < ScrollTop then
    ScrollTop := LItemTop
  else
  if LItemBottom > ScrollTop + ClientHeight then
    ScrollTop := LItemBottom - ClientHeight;
end;

procedure TCommandView.UpdateContentSize;
begin
  SetContentSize(0, FItems.Count * ItemHeight);
end;

procedure TCommandView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIdx := (AY + ScrollTop) div ItemHeight;
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    FSelectedIndex := LIdx;
    ExecuteSelected;
  end;
end;

procedure TCommandView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIdx := (AY + ScrollTop) div ItemHeight;
  if (LIdx <> FHoverIndex) and (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

function TCommandView.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TCommandView.DoPaintD2D(ACanvas: TD2DCanvas);
const
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  ICON_LEFT_96 = 8;
  ICON_SIZE_96 = 16;
var
  LY, LH, LTextH: Integer;
  LItem: TCommandViewItem;
  LR: TRect;
begin
  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. ResolvedStyle 은 아이템
    루프 밖에서 1회만 호출(핫패스). 아이템 렌더는 기존 색 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;

  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  LH := ItemHeight;
  LTextH := D2D.TextHeight('Ag');
  LY := -ScrollTop;

  { 행마다 상태가 같은 값이라 루프 밖에서 1회씩만 해석해 재사용한다. }
  var LSelBg: TColor;
  var LHoverBg: TColor;
  var LEnabledFg: TColor;
  var LEnabledDim: TColor;
  var LDisabledFg: TColor;
  var LKeyFg: TColor;
  var LKeyBg: TColor;
  var LKeyBorder: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('accent.subtle'), LSelBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('tab.hover'), LHoverBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LEnabledFg);

  { 매칭 강조색 — 부분 스타일(::match)로 열어 두고, 미지정이면 강조색을 쓴다. }
  var LMatchFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('match', ssNormal).Fg, Theme('accent'), LMatchFg);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LEnabledDim);

  { 설명색 — 부분 스타일(::detail), 미지정이면 분류와 같은 흐린 색. }
  var LDetailFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('detail', ssNormal).Fg, LEnabledDim, LDetailFg);
  ResolveStyleColor(ResolvedPartStyle('item', ssDisabled).Fg, Theme('text.disabled'), LDisabledFg);
  ResolveStyleColor(ResolvedPartStyle('key', ssNormal).Fg, Theme('text'), LKeyFg);
  var LKeyBgBase := Theme('bg');
  ResolveStyleColor(ResolvedPartStyle('key', ssNormal).Bg, LKeyBgBase.SubtleContrast, LKeyBg);
  ResolveStyleColor(ResolvedPartStyle('key', ssNormal).BorderColor, Theme('border'), LKeyBorder);

  for var I := 0 to FItems.Count - 1 do
  begin
    { 보이는 영역만 렌더링 }
    if LY + LH > 0 then
    begin
      LItem := FItems[I];
      LR := Rect(0, LY, ClientWidth, LY + LH);

      { 선택/호버 배경 }
      if I = FSelectedIndex then
        D2D.FillRect(LR, LSelBg)
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다 — "지금 hover 인가"로 보면 마우스가
          이미 빠져나간 항목을 그릴 수 없어 빠지는 전환이 사라진다. }
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          D2D.FillRect(LR, LHoverBg, LHoverT);
        end;
      end;

      var LTextColor: TColor;
          if LItem.Command.Enabled then
      begin
        LTextColor := LEnabledFg;
      end
      else
      begin
        LTextColor := LDisabledFg;
      end;

      { 아이콘 (있으면 그리기, 없어도 텍스트 위치 동일) }
      if LItem.Command.IconName <> '' then
        SvgIcons.DrawState(LItem.Command.IconName, D2D, Sc(ICON_LEFT_96), LY + (LH - Sc(ICON_SIZE_96)) div 2, Sc(ICON_SIZE_96), LTextColor,
          LItem.Command.Enabled);

      var LParts := MeasureParts(LItem, LR);

      { 캡션 — 매칭된 글자를 강조한다.
        주의: MatchPositions 는 FilterCommands 가 채워 둔다. 강조 구간이 연속이 아니라 흩어져 있어서(퍼지 매칭)
        색이 바뀌는 자리마다 끊어 폭을 재며 흘려 그린다. }
      DrawCaptionWithMatches(LItem, LParts.Caption.Left, LY + (LH - LTextH) div 2,
        LTextColor, LMatchFg);

      { 설명 — 캡션 뒤에 흐리게. 분류 앞까지만 쓰고 넘치면 말줄임(…). }
      if not LParts.Detail.IsEmpty then
      begin
        D2D.DrawTextRect(LParts.Detail, LItem.Detail, taLeftJustify, LDetailFg, 1.0, 0, True);
      end;

      { 카테고리 + 단축키 (우측) — 단축키는 메뉴와 동일 컬러 정책의 키 캡 }
      if LItem.Command.Shortcut <> '' then
      begin
        var LOrigSize := D2D.FontSize;
        D2D.SetFont(D2D.FontFamily, Max(7, LOrigSize - 1), False);
        D2D.DrawKbdCap(LParts.Shortcut.Left, LParts.Shortcut.Top, LItem.Command.Shortcut, LKeyFg, LKeyBg, LKeyBorder);
        D2D.SetFont(D2D.FontFamily, LOrigSize, False);
      end;

      if LItem.Category <> '' then
      begin
        D2D.DrawText(LItem.Category, LParts.Category.Left, LY + (LH - LTextH) div 2, LEnabledDim);
      end;
    end;

    Inc(LY, LH);
    if LY > ClientHeight then
      Break;
  end;
end;

{$ENDREGION}

{$REGION 'TCommandView UIA'}
function TCommandView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCommandView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCommandView.UIAValue: string;
begin
  // 팔레트 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCommandView.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TCommandView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TCommandView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCommandView.UIAInvoke;
begin
  // 팔레트 루트는 Invoke 대상 아님(no-op).
end;

function TCommandView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCommandView.UIAToggle;
begin
  // no-op.
end;

function TCommandView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCommandView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCommandView.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  // 현재 필터링되어 렌더링 중인 명령 목록(FItems)만 노출한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LY := I * ItemHeight - ScrollTop;
      var LClientRect := Rect(0, LY, ClientWidth, LY + ItemHeight);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      // Id = FAllCommands 상의 고정 인덱스(필터 인덱스 I 아님) — 재필터링에도 명령↔Id 매핑 불변.
      var LStableId: Integer := I;
      FCommandIndex.TryGetValue(FItems[I].Command, LStableId);

      var LElement := Default(TUIAElement);
      LElement.Id := LStableId;
      LElement.Role := urListItem;
      LElement.Name := UIACaptionName(FItems[I].Command.Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FSelectedIndex);
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCommandView.UIAElementInvoke(const AId: Integer);
begin
  // AId 는 고정 인덱스(안정 Id) — 스냅샷~마샬링 사이 재필터링되어도 현재 FItems 내
  // 동일 명령의 인덱스로 역해석한 뒤 실행한다(필터로 사라졌으면 no-op, 엉뚱한 명령 실행 방지).
  var LIdx := FindItemIndexById(AId);
  if LIdx < 0 then
  begin
    Exit;
  end;

  FSelectedIndex := LIdx;
  ExecuteSelected;
end;

procedure TCommandView.UIAElementSelect(const AId: Integer);
begin
  var LIdx := FindItemIndexById(AId);
  if LIdx < 0 then
  begin
    Exit;
  end;

  FSelectedIndex := LIdx;
  EnsureItemVisible(LIdx);
  Invalidate;
end;

procedure TCommandView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 명령 항목은 확장/축소 개념 없음(no-op).
end;

function TCommandView.UIASelected: Boolean;
begin
  // 팔레트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCommandView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCommandView.UIAElementToggle(const AId: Integer);
begin
  // 명령 항목은 체크 토글 개념 없음(no-op).
end;

function TCommandView.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCommandView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCommandView.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCommandView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

end.
