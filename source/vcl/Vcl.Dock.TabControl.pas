unit Vcl.Dock.TabControl;

{
  SC 도킹 컴포넌트 — 도크 툴창 전용 탭 컨트롤.

  범용 TPageControl 을 상속해 **도킹에 특화된 탭 드래그**만 얹는다(범용 컨트롤은 무수정).
    - **탭 줄 안**에서 끄는 동안은 범용 컨트롤의 탭 끌기를 그대로 쓴다 — 탭이 커서를 따라
      움직이고 이웃 탭의 가운데를 넘으면 자리가 바뀐다(문서 탭과 같은 손맛).
    - **탭 줄을 벗어나는 순간** 그 끌기를 끝내고 도킹 끌기로 넘긴다. 범용의 detach(내용
      미리보기 고스트)는 쓰지 않는다 — 프리뷰(존 크기 반투명 사각형 + 도크 가이드)는 도크
      매니저의 가이드 오버레이가 그린다(캡션 드래그 T4 와 동일 UX). 세로로 끌어내도 된다.

  도크 사이트가 이 이벤트를 받아 매니저의 패널 드래그 세션·순서 바꾸기로 중계한다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §3(탭 드래그 개선)
}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.PageControl;
{$ENDREGION}

type
  TDockTabControl = class;

  /// <summary>탭 드래그 통지. 스크린 좌표를 넘긴다.</summary>
  TDockTabDragEvent = procedure(ASender: TDockTabControl; ATabIndex: Integer;
    const AScreenPos: TPoint) of object;

  /// <summary>탭 줄 안에서 끌어 순서가 바뀌었다는 통지. 받는 쪽이 자기 목록을 같은 순서로 맞춘다.</summary>
  TDockTabReorderEvent = procedure(ASender: TDockTabControl; AFromIndex, AToIndex: Integer) of object;

  /// <summary>
  ///   도크 툴창 전용 탭 컨트롤. 탭 줄 안에서는 순서 바꾸기, 벗어나면 도킹 끌기를 통지한다.
  /// </summary>
  TDockTabControl = class(TPageControl)
  private
    FDragArmed: Boolean;      // 탭을 눌러 끌기 대기·탭 줄 안 끌기 중
    FDragging: Boolean;       // 탭 줄을 벗어나 도킹 끌기 중
    FDragStart: TPoint;       // 누른 지점(클라이언트 좌표)
    FDragTabIndex: Integer;   // 누른 탭의 처음 자리
    FDispatching: Integer;    // 끌기 종료 통지를 내는 중(깊이) — Busy 참조

    FOnTabDragEnd: TDockTabDragEvent;
    FOnTabDragMove: TDockTabDragEvent;
    FOnTabDragStart: TDockTabDragEvent;
    FOnTabReorder: TDockTabReorderEvent;
    /// <summary>범용 끌기가 옮겨 둔 순서를 알린다. 끌던 탭은 활성 탭이다(누를 때 활성이 된다).</summary>
    procedure CommitReorder;
    /// <summary>좌표가 탭바 띠(탭 줄을 가로지르는 방향) 안인지. 왼쪽·오른쪽 탭 줄이면 x 로 판정된다.</summary>
    function  InTabBar(AX, AY: Integer): Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    /// <summary>지금 이 컨트롤의 마우스 처리 안에서 끌기 종료를 알리는 중인지.</summary>
    /// <remarks>주의: 그 통지가 배치를 다시 짜면서 이 컨트롤을 없애려 할 수 있다. True 인 동안 해제하면 처리기가 돌아온 뒤 해제된 자기를 읽는다 — 주인은 해제를 미룬다.</remarks>
    function Busy: Boolean;
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   로컬 좌표가 <b>탭 바 안의 어느 탭</b> 위인지(탭 바 밖이거나 탭이 없으면 −1).
    ///   같은 그룹 안 탭 순서 변경 판정에 사이트가 쓴다.
    /// </summary>
    /// <param name="AX">로컬 X.</param>
    /// <param name="AY">로컬 Y.</param>
    /// <returns>탭 인덱스 또는 −1.</returns>
    function  TabIndexAtPos(AX, AY: Integer): Integer;

    /// <summary>도킹 끌기 시작(탭 줄을 벗어남). 스크린 좌표를 넘긴다.</summary>
    property OnTabDragStart: TDockTabDragEvent read FOnTabDragStart write FOnTabDragStart;
    /// <summary>도킹 끌기 이동(매 이동). 스크린 좌표를 넘긴다.</summary>
    property OnTabDragMove: TDockTabDragEvent read FOnTabDragMove write FOnTabDragMove;
    /// <summary>도킹 끌기 종료(놓음). 스크린 좌표를 넘긴다.</summary>
    property OnTabDragEnd: TDockTabDragEvent read FOnTabDragEnd write FOnTabDragEnd;
    /// <summary>
    ///   탭 줄 안에서 끌어 순서가 바뀐 뒤 — 놓을 때, 또는 탭 줄을 벗어나 도킹 끌기로 넘어가기
    ///   직전에 — 한 번 발생한다. 이 컨트롤의 탭(시트)은 이미 새 순서이므로 받는 쪽은 자기
    ///   목록만 맞춘다.
    /// </summary>
    property OnTabReorder: TDockTabReorderEvent read FOnTabReorder write FOnTabReorder;
  end;

const
  /// <summary>탭 줄을 벗어나 도킹 끌기로 넘어가는 임계(96DPI 논리값, 수평·수직 각각). 비교할 때 <c>Sc()</c> 로 올린다.</summary>
  DOCK_TAB_DRAG_THRESHOLD = 6;

implementation

{$REGION 'uses'}
uses
  Vcl.Dock.Panel;   { GDockDragCancel — 끌기를 취소로 끝낸다는 표시 }
{$ENDREGION}

{$REGION 'TDockTabControl'}

constructor TDockTabControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDragTabIndex := -1;
  { 탭 줄 안의 끌기는 범용 컨트롤에 맡긴다. 바깥으로 빼는 detach 는 끈다 — 도킹 끌기가 대신한다. }
  Options := [pcoAllowTabDrag];

  { 주의: <b>탭 스타일을 여기서 정하지 않는다</b> — 컴포넌트 기본값을 그대로 쓴다.
    <c>tsDock</c>(각진 사각 탭)을 박으면 같은 창 안에서 문서 탭과
    <b>생김새가 다른 탭 두 벌</b>이 나란히 놓여 도크 탭만 낮고 각져 보인다.
    주의: 자체 탭 렌더는 만들지 않는다 — 공통 렌더러(<c>TTabStyleRenderer</c>)가
      그린다. 이 파생이 얹는 것은 <b>드래그 처리뿐</b>이다. }
end;

procedure TDockTabControl.CommitReorder;
begin
  var LNow := ActiveTabIndex;
  if (FDragTabIndex < 0) or (LNow < 0) or (LNow = FDragTabIndex) then
  begin
    Exit;
  end;

  if Assigned(FOnTabReorder) then
  begin
    FOnTabReorder(Self, FDragTabIndex, LNow);
  end;

  FDragTabIndex := LNow;
end;

function TDockTabControl.TabIndexAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;
  if not InTabBar(AX, AY) then
  begin
    Exit;
  end;

  { 주의: 클라이언트 좌표로 묻는다 — HitTestTab 은 탭 줄 좌표라 세로 띠에서는 x·y 가 다르다. }
  Result := TabAtPos(AX, AY);
end;

function TDockTabControl.InTabBar(AX, AY: Integer): Boolean;
begin
  { 띠 판정은 범용 컨트롤의 것을 쓴다 — 위·아래·왼쪽·오른쪽을 같은 좌표 변환으로 본다. }
  Result := InTabBarBand(AX, AY);
end;

procedure TDockTabControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  // 탭 전환·닫기·끌기 준비 등 기본 동작은 범용 컨트롤에 맡긴다.
  inherited;

  FDragArmed := False;
  FDragging := False;
  FDragTabIndex := -1;

  if (AButton <> mbLeft) or not InTabBar(AX, AY) then
  begin
    Exit;
  end;

  var LIdx := TabAtPos(AX, AY);
  if LIdx >= 0 then
  begin
    FDragArmed := True;
    FDragTabIndex := LIdx;
    FDragStart := TPoint.Create(AX, AY);
  end;
end;

procedure TDockTabControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if FDragging then
  begin
    if (ssLeft in AShift) and Assigned(FOnTabDragMove) then
    begin
      FOnTabDragMove(Self, FDragTabIndex, ClientToScreen(TPoint.Create(AX, AY)));
    end;

    Exit;
  end;

  { 탭 줄 안이면 범용 끌기(탭 고스트가 커서를 따라가고 자리가 실시간으로 바뀐다)에 맡긴다. }
  if not FDragArmed or not (ssLeft in AShift) or TabBarContains(AX, AY) then
  begin
    inherited;
    Exit;
  end;

  // 탭 줄 가장자리를 눌렀으면 1px 만 흔들려도 나가므로 임계를 넘을 때까지는 기다린다.
  if (Abs(AX - FDragStart.X) < Sc(DOCK_TAB_DRAG_THRESHOLD)) and
     (Abs(AY - FDragStart.Y) < Sc(DOCK_TAB_DRAG_THRESHOLD)) then
  begin
    Exit;
  end;

  { 주의: <b>탭 줄을 벗어났다 — 여기서 도킹 끌기로 넘긴다</b>(탭 줄 안에서는 순서만 바꾸고,
    벗어나면 그때 바깥으로 빠져나간다). 범용 끌기는 <b>탭 줄 안의 좌표로</b> 놓아
    끝낸다 — 바깥 좌표로 끝내면 범용의 detach 판정을 탈 수 있고, 고스트도 거기서 거둔다.
    그동안 바뀐 순서는 넘기기 <b>전에</b> 알린다 — 매니저가 끌 대상을 새 자리로 찾는다. }
  var LBarPt := TabBarAnchor(AX, AY);
  inherited MouseUp(mbLeft, AShift, LBarPt.X, LBarPt.Y);
  CommitReorder;

  FDragArmed := False;
  FDragging := True;
  if Assigned(FOnTabDragStart) then
  begin
    FOnTabDragStart(Self, FDragTabIndex, ClientToScreen(TPoint.Create(AX, AY)));
  end;
end;

function TDockTabControl.Busy: Boolean;
begin
  Result := FDispatching > 0;
end;

procedure TDockTabControl.CancelPointerTracking;
begin
  inherited;

  // 탭을 끄는 도중 캡처를 잃었다 — 놓기가 아니라 취소로 끝낸다(TDockPanel.CancelPointerTracking 의 주의 참조).
  if FDragging then
  begin
    var LIdx := FDragTabIndex;
    FDragging := False;
    FDragArmed := False;
    FDragTabIndex := -1;

    if Assigned(FOnTabDragEnd) then
    begin
      GDockDragCancel := True;
      Inc(FDispatching);
      try
        FOnTabDragEnd(Self, LIdx, Mouse.CursorPos);
      finally
        Dec(FDispatching);
        GDockDragCancel := False;
      end;
    end;
  end
  else
  begin
    FDragArmed := False;
    FDragTabIndex := -1;
  end;
end;

procedure TDockTabControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FDragging and (AButton = mbLeft) then
  begin
    var LScreen := ClientToScreen(TPoint.Create(AX, AY));
    var LIdx := FDragTabIndex;
    FDragging := False;
    FDragArmed := False;
    FDragTabIndex := -1;

    if Assigned(FOnTabDragEnd) then
    begin
      Inc(FDispatching);
      try
        FOnTabDragEnd(Self, LIdx, LScreen);
      finally
        Dec(FDispatching);
      end;
    end;

    Exit;
  end;

  // 탭 줄 안에서 놓았다 — 범용 끌기를 끝내고, 바뀐 순서가 있으면 알린다.
  inherited;

  if FDragArmed and (AButton = mbLeft) then
  begin
    CommitReorder;
  end;

  FDragArmed := False;
  FDragTabIndex := -1;
end;

{$ENDREGION}

end.
