unit Vcl.Dock.TabControl;

{
  SC docking component — tab control for dock tool windows only.

  Inherits the generic TPageControl and adds only docking-specific tab dragging (the generic control is unmodified).
    - While dragging within the tab row, the generic control's tab dragging is used as is — the tab moves with the
      cursor and swaps places past the middle of a neighbor tab (same feel as document tabs).
    - The moment it leaves the tab row, that drag ends and passes to docking drag. The generic detach (content preview
      ghost) is not used — the preview (translucent zone-sized rectangle + dock guides) is drawn by the dock manager's
      guide overlay (same UX as caption drag T4). Dragging out vertically also works.

  The dock site receives these events and relays them to the manager's panel drag session and reorder.

  Design: LumiReport/docs/design/25-sc-docking-component.md §3 (tab drag improvement)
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

  /// <summary>Tab drag notification. Passes screen coordinates.</summary>
  TDockTabDragEvent = procedure(ASender: TDockTabControl; ATabIndex: Integer;
    const AScreenPos: TPoint) of object;

  /// <summary>Notification that order changed by dragging within the tab row. The receiver matches its list to the same order.</summary>
  TDockTabReorderEvent = procedure(ASender: TDockTabControl; AFromIndex, AToIndex: Integer) of object;

  /// <summary>
  ///   Tab control for dock tool windows only. Within the tab row it reorders; outside it reports docking drag.
  /// </summary>
  TDockTabControl = class(TPageControl)
  private
    FDragArmed: Boolean;      // Waiting to drag after pressing a tab, or dragging within the tab row
    FDragging: Boolean;       // Docking drag after leaving the tab row
    FDragStart: TPoint;       // Press point (client coordinates)
    FDragTabIndex: Integer;   // Original position of the pressed tab
    FDispatching: Integer;    // Issuing the drag end notification (depth) — see Busy

    FOnTabDragEnd: TDockTabDragEvent;
    FOnTabDragMove: TDockTabDragEvent;
    FOnTabDragStart: TDockTabDragEvent;
    FOnTabReorder: TDockTabReorderEvent;
    /// <summary>Reports the order the generic drag moved. The dragged tab is the active tab (becomes active on press).</summary>
    procedure CommitReorder;
    /// <summary>Whether the coordinates are within the tab bar band (across the tab row). For left or right tab rows, judged by x.</summary>
    function  InTabBar(AX, AY: Integer): Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    /// <summary>Whether currently reporting drag end inside this control's mouse handling.</summary>
    /// <remarks>Warning: that notification may try to remove this control while rebuilding the layout. Freeing while True makes the handler read its freed self on return — the owner defers freeing.</remarks>
    function Busy: Boolean;
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Which tab in the tab bar the local coordinates are over (-1 if outside the tab bar or no tabs).
    ///   The site uses it to judge tab reordering within the same group.
    /// </summary>
    /// <param name="AX">Local X.</param>
    /// <param name="AY">Local Y.</param>
    /// <returns>Tab index or -1.</returns>
    function  TabIndexAtPos(AX, AY: Integer): Integer;

    /// <summary>Docking drag start (left the tab row). Passes screen coordinates.</summary>
    property OnTabDragStart: TDockTabDragEvent read FOnTabDragStart write FOnTabDragStart;
    /// <summary>Docking drag move (every move). Passes screen coordinates.</summary>
    property OnTabDragMove: TDockTabDragEvent read FOnTabDragMove write FOnTabDragMove;
    /// <summary>Docking drag end (release). Passes screen coordinates.</summary>
    property OnTabDragEnd: TDockTabDragEvent read FOnTabDragEnd write FOnTabDragEnd;
    /// <summary>
    ///   Raised once after the order changed by dragging within the tab row — on release, or just before leaving the
    ///   tab row into docking drag. This control's tabs (sheets) are already in the new order, so the receiver only
    ///   matches its own list.
    /// </summary>
    property OnTabReorder: TDockTabReorderEvent read FOnTabReorder write FOnTabReorder;
  end;

const
  /// <summary>Threshold to leave the tab row into docking drag (96 DPI logical, horizontal and vertical each). Raised with <c>Sc()</c> when compared.</summary>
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
