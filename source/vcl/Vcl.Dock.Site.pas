unit Vcl.Dock.Site;

{
  SC docking component — dock zone container.

  The screen area corresponding to one leaf of the layout tree (Vcl.Dock.Layout). The display mode changes
  automatically by the number of panels the leaf holds.
    - 1 panel      → the panel fills the site directly (the panel's own caption bar shows the title).
    - 2 or more    → a TPageControl is made inside, switching to tab docking (tabs replace the titles, so each panel's
      caption bar is turned off).

  [SC* base use]
  Uses TPanel + TPageControl rather than the standard VCL TPanel/TPageControl (document 25 principle).
  Tab switching, drag reorder and close buttons are already there, so tab docking need not be authored anew.

  [Lifetime]
  The site does not own panels. The panel's Owner is the manager (or form) and the site only does screen placement.
  On display mode switches it only reparents panels, and before freeing the page control the panels must be detached
  first so they are not destroyed with it.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Lang,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.Dock.TabControl,
  Vcl.Dock.Panel;
{$ENDREGION}

type
  TDockSite = class;

  /// <summary>When the active panel changed.</summary>
  TDockSiteEvent = procedure(ASender: TDockSite) of object;
  /// <summary>When about to close a panel in the site.</summary>
  TDockSitePanelEvent = procedure(ASender: TDockSite; APanel: TDockPanel) of object;
  /// <summary>
  ///   Reports that the tab order changed within the same tab group.
  /// </summary>
  /// <param name="ASender">The site.</param>
  /// <param name="APanel">Moved panel.</param>
  /// <param name="ANewIndex">New tab position.</param>
  TDockPanelReorderEvent = procedure(ASender: TDockSite; APanel: TDockPanel;
    ANewIndex: Integer) of object;

  TDockSiteDragEvent = procedure(ASender: TDockSite; APanel: TDockPanel;
    const AScreenPos: TPoint) of object;

  /// <summary>
  ///   Dock zone container. Switches automatically between single and tab display by the number of panels.
  /// </summary>
  TDockSite = class(TPanel)
  private
    FPanels: TObjectList<TDockPanel>;   // Not owned (OwnsObjects=False)
    FPendingCloseId: string;              // Panel to close by tab ✕ — closed after the message unwinds
    FTabPosition: TTabPosition;
    FCompactTabs: Boolean;
    FPendingPinId: string;
    FTabs: TDockTabControl;
    FUpdating: Boolean;

    FOnActivePanelChanged: TDockSiteEvent;
    FOnPanelDragStart: TDockSiteDragEvent;
    FOnPanelDragMove: TDockSiteDragEvent;
    FOnPanelDragEnd: TDockSiteDragEvent;
    FOnPanelReorder: TDockPanelReorderEvent;
    function  GetActivePanel: TDockPanel;
    function  GetPanel(AIndex: Integer): TDockPanel;
    function  GetPanelCount: Integer;
    /// <summary>Creates the page control needed for tab mode (kept if already there).</summary>
    procedure EnsureTabs;
    /// <summary>Frees the page control — detaches the panels first so they are not destroyed with it.</summary>
    procedure DiscardTabs;
    /// <summary>
    ///   Whether rebuilding may seat the panel in this site — only when it has no parent or is still inside this site.
    /// </summary>
    /// <remarks>
    ///   Warning: the opposite trap of <c>OwnsPanelWindow</c>. When the tree makes new leaves, PlaceNode attaches
    ///   panels to the new site first and PruneControls empties the old site later; when the old site rebuilt while
    ///   removing panels one by one, it took the remaining panels back from the new site. Then RemovePanel saw them as
    ///   "mine" and cut the parent, and panels of a tab group became empty tabs.
    /// </remarks>
    function  CanPlacePanel(APanel: TDockPanel): Boolean;
    /// <summary>
    ///   After the new active sheet appeared on screen — reports the active panel change.
    /// </summary>
    /// <remarks>
    ///   Warning: reported from the sheet's <c>OnShow</c>, not <c>OnTabChange</c>. The page control calls
    ///   <c>OnTabChange</c> before changing sheet visibility, so measuring the panel's actual visibility there would
    ///   show the old tab as visible.
    /// </remarks>
    procedure HandleSheetShow(ASender: TObject);
    /// <summary>Tab ✕ — stops the generic control from freeing the whole sheet (panel included) and passes to the panel's close path.</summary>
    procedure HandleTabBeforeClose(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean);
    procedure HandleTabContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
    procedure HandleTabDragStart(ASender: TDockTabControl; ATabIndex: Integer; const AScreenPos: TPoint);
    procedure HandleTabDragMove(ASender: TDockTabControl; ATabIndex: Integer; const AScreenPos: TPoint);
    procedure HandleTabDragEnd(ASender: TDockTabControl; ATabIndex: Integer; const AScreenPos: TPoint);
    procedure HandleTabReorder(ASender: TDockTabControl; AFromIndex, AToIndex: Integer);
    procedure SetActivePanel(AValue: TDockPanel);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetCompactTabs(AValue: Boolean);
    procedure PinActiveTab(ASender: TObject);
    procedure CloseActiveTab(ASender: TObject);
    procedure WMDockTabPin(var AMessage: TMessage); message WM_USER + 312;
    /// <summary>Runs the deferred tab close (<see cref="HandleTabBeforeClose"/>).</summary>
    procedure WMDockTabClose(var AMessage: TMessage); message WM_USER + 311;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    /// <summary>Rebuilds into the display mode fitting the number of panels.</summary>
    procedure Rebuild; virtual;
    /// <summary>Active panel change notification.</summary>
    procedure DoActivePanelChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Puts a panel in this zone and makes it active. If already there, only changes the active one.</summary>
    procedure AddPanel(APanel: TDockPanel);
    /// <summary>Removes a panel from this zone (does not destroy it).</summary>
    /// <returns>True if actually removed.</returns>
    function  RemovePanel(APanel: TDockPanel): Boolean;
    /// <summary>
    ///   Changes the display order of panels in the site (to reflect tab order changes).
    /// </summary>
    /// <param name="APanel">Panel to move.</param>
    /// <param name="ANewIndex">New position.</param>
    procedure MovePanel(APanel: TDockPanel; ANewIndex: Integer);
    /// <summary>
    ///   Whether the panel's window is still inside this site (a direct child or in a tab sheet of this site).
    /// </summary>
    /// <remarks>
    ///   Warning: the only criterion for deciding whether to detach. With just "detach if it has a parent", a panel
    ///   already moved to another site during rearrangement is detached by the old site being cleaned up late, making
    ///   it an orphan (PlaceNode attaches first and PruneControls cleans up later). Conversely, with "only when a direct
    ///   child", panels inside tab sheets cannot be detached and are destroyed with the sheet. This is the exact
    ///   condition between the two traps.
    /// </remarks>
    function  OwnsPanelWindow(APanel: TDockPanel): Boolean;
    /// <summary>Finds by panel ID (nil if none).</summary>
    function  FindPanel(const APanelId: string): TDockPanel;
    /// <summary>Updates the tab captions with each panel's current Title.</summary>
    procedure RefreshTitles;

    /// <summary>Current active panel (nil if none).</summary>
    property ActivePanel: TDockPanel read GetActivePanel write SetActivePanel;
    /// <summary>Whether this zone is showing tabs (2 or more panels).</summary>
    function  IsTabbed: Boolean;
    /// <summary>Number of panels registered in this zone.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>Looks up this zone's panel by 0-based index in display order.</summary>
    property Panels[AIndex: Integer]: TDockPanel read GetPanel;
    /// <summary>
    ///   Position of the tab row in tab display (2 or more panels). Default <c>tpTop</c>.
    /// </summary>
    /// <remarks>
    ///   Holds the value even when there is one panel and no tab row, applying it the moment it switches to tab display.
    ///   Usually the manager's <c>TabPosition</c> pushes it down to all sites.
    /// </remarks>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;
    property CompactTabs: Boolean read FCompactTabs write SetCompactTabs default False;
    procedure RefreshTabActions;

    /// <summary>When the active panel changed.</summary>
    property OnActivePanelChanged: TDockSiteEvent read FOnActivePanelChanged write FOnActivePanelChanged;
    /// <summary>Tab drag start (the manager shows the guide).</summary>
    property OnPanelDragStart: TDockSiteDragEvent read FOnPanelDragStart write FOnPanelDragStart;
    /// <summary>Tab drag move.</summary>
    property OnPanelDragMove: TDockSiteDragEvent read FOnPanelDragMove write FOnPanelDragMove;
    /// <summary>Tab drag end (the manager decides docking/floating).</summary>
    property OnPanelDragEnd: TDockSiteDragEvent read FOnPanelDragEnd write FOnPanelDragEnd;
    /// <summary>
    ///   Raised when the tab order changes within the same tab group (the manager reflects it into the tree).
    /// </summary>
    property OnPanelReorder: TDockPanelReorderEvent read FOnPanelReorder write FOnPanelReorder;
  end;

implementation

{$REGION 'TDockSite'}

constructor TDockSite.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 패널은 매니저 소유 — 사이트는 배치만 한다.
  FPanels := TObjectList<TDockPanel>.Create(False);
  FTabPosition := tpTop;
end;

destructor TDockSite.Destroy;
begin
  // 페이지 컨트롤이 패널을 데리고 죽지 않도록 먼저 떼어낸다.
  DiscardTabs;
  FreeAndNil(FPanels);
  inherited;
end;

function TDockSite.GetActivePanel: TDockPanel;
begin
  Result := nil;
  if FPanels.Count = 0 then
  begin
    Exit;
  end;

  if not IsTabbed then
  begin
    Exit(FPanels[0]);
  end;

  if Assigned(FTabs) and (FTabs.ActiveTabIndex >= 0) and (FTabs.ActiveTabIndex < FPanels.Count) then
  begin
    Result := FPanels[FTabs.ActiveTabIndex];
  end;
end;

function TDockSite.GetPanel(AIndex: Integer): TDockPanel;
begin
  Result := FPanels[AIndex];
end;

function TDockSite.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

function TDockSite.IsTabbed: Boolean;
begin
  Result := FPanels.Count > 1;
end;

procedure TDockSite.EnsureTabs;
begin
  if Assigned(FTabs) then
  begin
    Exit;
  end;

  // 도크 전용 탭 컨트롤 — 탭 드래그를 스크린 좌표로 통지(세로 자유, 프리뷰는 매니저 가이드).
  FTabs := TDockTabControl.Create(Self);
  // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
  FTabs.Parent := Self;
  FTabs.Align := alClient;
  { 주의: <b>워크스페이스 문서 탭과 같은 모양·같은 높이로 둔다</b>. 따로 정하면 같은 창 안에
    <b>생김새가 다른 탭 두 벌</b>이 나란히 놓여 도크 탭이 문서 탭보다 낮고 각져 보인다.
    스타일·높이는 컴포넌트 기본값(<c>tsLine</c> + <c>TAB_BAR_H</c>)을 그대로 쓴다 — 값을
    여기 박아 두면 기본값이 바뀔 때 이쪽만 옛 모양으로 남는다.
    주의: <c>TDockTabControl</c> 생성자도 스타일을 정하지 않는다. }
  FTabs.TabPosition := FTabPosition;

  // 좁은 도크 폭에서도 여러 탭이 잘리지 않도록 최소폭·좌우 패딩만 줄인다(모양·높이는 그대로).
  FTabs.TabMinWidth := 36;
  FTabs.TabPadding := 10;
  { 추가 버튼도 닫기 버튼도 없다 — 델파이의 도크 탭처럼 캡션만. 닫기는 패널 제목줄의 ×.
    주의: 호버에만 보이는 ×라도 자리는 늘 잡아 두어야 하므로(호버 때 탭이 들썩이지 않게) 탭마다
      그만큼 넓어졌다 — 도크 탭이 불필요하게 넓어 보이던 까닭이다. }
  FTabs.ShowAddButton := False;
  FTabs.TabCloseStyle := tcsNone;
  FTabs.TabOptions.ShowContextMenu := False;
  FTabs.OnContextPopup := HandleTabContextPopup;
  // 탭 드래그 → 매니저 가이드/도킹 세션으로 중계.
  FTabs.OnTabDragStart := HandleTabDragStart;
  FTabs.OnTabDragMove := HandleTabDragMove;
  FTabs.OnTabDragEnd := HandleTabDragEnd;
  FTabs.OnTabReorder := HandleTabReorder;
  FTabs.OnBeforeTabClose := HandleTabBeforeClose;
end;

procedure TDockSite.DiscardTabs;
begin
  if not Assigned(FTabs) then
  begin
    Exit;
  end;

  // 주의: 패널을 먼저 사이트 직속으로 되돌린다 — 페이지 컨트롤/시트 파괴가 패널을 데려가지
  // 않게 하는 방어선이다(패널 소유자는 매니저다).
  for var LPanel in FPanels do
  begin
    if (LPanel.Parent <> Self) and CanPlacePanel(LPanel) then
    begin
      LPanel.Parent := Self;
    end;
  end;

  { 주의: 탭을 끌어 놓은 결과로 이 탭 컨트롤이 없어지는 경우, 지금은 <b>그 컨트롤의 마우스 처리 한가운데</b>다.
    여기서 해제하면 처리기가 돌아온 뒤 해제된 자기를 읽는다. 창과 주인 관계만 끊어 화면에서 치우고,
    해제는 메시지 루프로 미룬다. }
  var LTabs := FTabs;
  FTabs := nil;

  if LTabs.Busy then
  begin
    LTabs.Visible := False;
    LTabs.Parent := nil;
    RemoveComponent(LTabs);
    TThread.ForceQueue(nil,
      procedure
      begin
        LTabs.Free;
      end);
  end
  else
  begin
    LTabs.Free;
  end;
end;

function TDockSite.CanPlacePanel(APanel: TDockPanel): Boolean;
begin
  Result := not Assigned(APanel.Parent) or OwnsPanelWindow(APanel);
end;

procedure TDockSite.AddPanel(APanel: TDockPanel);
begin
  if not Assigned(APanel) then
  begin
    Exit;
  end;

  if FPanels.IndexOf(APanel) < 0 then
  begin
    FPanels.Add(APanel);
    { 주의: <b>패널의 OnClose 를 가로채지 않는다.</b> 여기서 자기 핸들러를 꽂고
      RemovePanel 에서 nil 로 지우면 — 플로팅으로 나가는 순간(사이트에서 빠지는 순간)
      <b>닫기 단추에 핸들러가 사라져</b> 눌러도 아무 일이 없다.
      닫기는 매니저가 등록 시점에 한 번 배선하고 끝까지 들고 있는다 — 한 슬롯에
      주인이 둘이면 늦게 손댄 쪽이 이긴다. }
    // 패널이 먼저 파괴될 수 있다(패널 Owner 는 폼, 사이트 Owner 는 매니저 — 파괴 순서가
    // 보장되지 않는다). 통지를 받아 참조를 끊지 않으면 종료 시 AV 가 난다.
    APanel.FreeNotification(Self);
  end;

  { 남의 자리(다른 사이트·팝아웃·떠 있는 창)에 얹힌 채 들어오면 먼저 떼어 낸다 —
    재구성은 남의 창에 얹힌 판을 가져오지 않는다(CanPlacePanel). }
  if not CanPlacePanel(APanel) then
  begin
    APanel.Parent := nil;
  end;

  Rebuild;
  SetActivePanel(APanel);
end;

procedure TDockSite.MovePanel(APanel: TDockPanel; ANewIndex: Integer);
begin
  var LOld := FPanels.IndexOf(APanel);
  if LOld < 0 then
  begin
    Exit;
  end;

  if ANewIndex < 0 then
  begin
    ANewIndex := 0;
  end;

  if ANewIndex > FPanels.Count - 1 then
  begin
    ANewIndex := FPanels.Count - 1;
  end;

  if ANewIndex = LOld then
  begin
    Exit;
  end;

  FPanels.Move(LOld, ANewIndex);
  Rebuild;
  SetActivePanel(APanel);
end;

function TDockSite.OwnsPanelWindow(APanel: TDockPanel): Boolean;
begin
  Result := False;
  if not Assigned(APanel) or not Assigned(APanel.Parent) then
  begin
    Exit;
  end;

  if APanel.Parent = Self then
  begin
    Exit(True);
  end;

  { 탭 모드 — 패널의 부모는 시트이고, 시트의 부모가 이 사이트의 탭 컨트롤이다. }
  Result := Assigned(FTabs) and (APanel.Parent.Parent = FTabs);
end;

function TDockSite.RemovePanel(APanel: TDockPanel): Boolean;
begin
  var LIndex := FPanels.IndexOf(APanel);
  Result := LIndex >= 0;
  if not Result then
  begin
    Exit;
  end;

  FPanels.Delete(LIndex);

  { 사이트에서 빠지는 패널은 화면에서도 떼어낸다(호출자가 다른 곳에 붙이거나 해제한다).
    주의: 단, <b>아직 이 사이트 안에 있을 때만</b>이다 — 자세한 이유는 OwnsPanelWindow 참조. }
  if OwnsPanelWindow(APanel) then
  begin
    APanel.Parent := nil;
  end;

  APanel.RemoveFreeNotification(Self);
  Rebuild;
end;

procedure TDockSite.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  // 파괴되는 패널을 목록에서 즉시 지운다 — 죽은 포인터를 잡고 있지 않게 하는 방어선이다.
  // 죽어가는 컴포넌트는 건드리지 않고 목록에서 빼기만 한다(Parent 대입 등 금지).
  if (Operation = opRemove) and (AComponent is TDockPanel) and Assigned(FPanels) then
  begin
    var LIndex := FPanels.IndexOf(TDockPanel(AComponent));
    if LIndex >= 0 then
    begin
      FPanels.Delete(LIndex);
      if not (csDestroying in ComponentState) then
      begin
        Rebuild;
      end;
    end;
  end;
end;

function TDockSite.FindPanel(const APanelId: string): TDockPanel;
begin
  for var LPanel in FPanels do
  begin
    if SameText(LPanel.PanelId, APanelId) then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

procedure TDockSite.Rebuild;
begin
  if FUpdating then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    if IsTabbed then
    begin
      EnsureTabs;

      // 탭 수를 패널 수에 맞춘다.
      while FTabs.TabCount < FPanels.Count do
      begin
        FTabs.AddTab('');
      end;

      { 주의: 탭을 줄이기 <b>전에</b> 패널을 전부 시트에서 떼어낸다.
        <c>CloseTab</c> 은 마지막에 시트를 <c>Free</c> 하는데, VCL 은 파괴되는 부모가 자식
        컨트롤을 함께 파괴한다 — 시트 안에 패널이 남아 있으면 <b>패널이 통째로 사라진다</b>.
        게다가 닫는 것은 항상 <b>마지막</b> 시트라, 정작 없어지는 것은 방금 뺀 패널이 아니라
        그 자리에 있던 <b>멀쩡한 패널</b>이 된다. DiscardTabs 도 같은 방어를 한다. }
      if FTabs.TabCount > FPanels.Count then
      begin
        for var LPanel in FPanels do
        begin
          { 이미 다른 사이트로 옮겨간 패널은 건드리지 않는다(건드리면 그쪽에서 고아가 된다). }
          if OwnsPanelWindow(LPanel) and (LPanel.Parent <> Self) then
          begin
            LPanel.Parent := Self;
          end;
        end;
      end;

      while FTabs.TabCount > FPanels.Count do
      begin
        FTabs.CloseTab(FTabs.TabCount - 1);
      end;

      { 각 패널을 대응 시트에 넣는다.
        주의: <b>탭 묶음에서도 판의 캡션줄을 둔다</b>(Visual Studio 도구 창 묶음과 같은
        구조). 활성 시트의 판만 보이므로 머리줄이 곧 「활성 판의 제목 + 핀·✕」가 된다. 캡션줄을 끄면
        탭이 둘 이상일 때 핀·닫기 단추가 <b>사라진다</b>. 탭 줄은 그래서 아래에
        둔다(TWorkbench.TabPosition 기본 tpBottom) — 위에 두면 탭과 머리줄이 겹쳐 제목이 두 번 보인다. }
      for var I := 0 to FPanels.Count - 1 do
      begin
        var LPanel := FPanels[I];
        var LSheet := FTabs.Tabs[I];
        LSheet.Caption := LPanel.Title;
        LSheet.OnShow := HandleSheetShow;

        if not CanPlacePanel(LPanel) then
        begin
          Continue;
        end;

        if LPanel.Parent <> LSheet then
        begin
          // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
          LPanel.Parent := LSheet;
        end;

        LPanel.ShowCaption := not (FCompactTabs and (FTabPosition in [tpTop, tpBottom]));
        LPanel.Align := alClient;
      end;
    end
    else
    begin
      // 단일(또는 빈) 존 — 페이지 컨트롤을 걷어내고 패널을 직접 채운다.
      DiscardTabs;

      if (FPanels.Count = 1) and CanPlacePanel(FPanels[0]) then
      begin
        var LPanel := FPanels[0];
        if LPanel.Parent <> Self then
        begin
          LPanel.Parent := Self;
        end;

        // 단일 표시에서는 패널 자신의 캡션바가 제목·핀·닫기를 제공한다.
        LPanel.ShowCaption := True;
        LPanel.Align := alClient;
      end;
    end;

    { 트리 재배치·호스트 사이 이관·띄운 창에서 되돌아오기가 모두 여기서 판을 앉힌다 —
      한 곳에서 배율을 맞추면 그 경로가 전부 덮인다. }
    for var LPanel in FPanels do
    begin
      if OwnsPanelWindow(LPanel) then
      begin
        DockMatchPPI(LPanel);
      end;
    end;
  finally
    FUpdating := False;
  end;
  RefreshTabActions;
end;

procedure TDockSite.RefreshTitles;
begin
  if not Assigned(FTabs) then
  begin
    Exit;
  end;

  for var I := 0 to FPanels.Count - 1 do
  begin
    if I < FTabs.TabCount then
    begin
      FTabs.Tabs[I].Caption := FPanels[I].Title;
    end;
  end;
end;

procedure TDockSite.SetActivePanel(AValue: TDockPanel);
begin
  if not Assigned(AValue) then
  begin
    Exit;
  end;

  var LIndex := FPanels.IndexOf(AValue);
  if LIndex < 0 then
  begin
    Exit;
  end;

  if IsTabbed and Assigned(FTabs) then
  begin
    if FTabs.ActiveTabIndex <> LIndex then
    begin
      FTabs.ActiveTabIndex := LIndex;   // 새 시트의 OnShow(HandleSheetShow)가 통지를 발생시킨다
      Exit;
    end;
  end;

  DoActivePanelChanged;
end;

procedure TDockSite.SetTabPosition(AValue: TTabPosition);
begin
  if FTabPosition = AValue then
    Exit;
  FTabPosition := AValue;
  if Assigned(FTabs) then
  begin
    FTabs.TabPosition := AValue;
    if FCompactTabs then
      Rebuild;
  end;
end;

procedure TDockSite.SetCompactTabs(AValue: Boolean);
begin
  if FCompactTabs = AValue then
    Exit;
  FCompactTabs := AValue;
  Rebuild;
end;

procedure TDockSite.RefreshTabActions;
begin
  if FTabs = nil then
    Exit;
  var Panel := ActivePanel;
  if not FCompactTabs or not Assigned(Panel) or not (FTabPosition in [tpTop, tpBottom]) then
  begin
    FTabs.ScrollButtonMode := tsbAuto;
    if FTabs.ToolbarItems.Count > 0 then
      FTabs.ToolbarItems.Clear;
    Exit;
  end;
  FTabs.ScrollButtonMode := tsbAlways;
  if FTabs.ToolbarItems.Count = 0 then
  begin
    FTabs.AddToolbarItem('pin').OnClick := PinActiveTab;
    FTabs.AddToolbarItem('close').OnClick := CloseActiveTab;
  end;
  var Pin := FTabs.ToolbarItems[0];
  var Close := FTabs.ToolbarItems[1];
  Pin.Visible := Panel.ShowPinButton;
  Close.Visible := Panel.ShowCloseButton;
  Pin.Hint := if Panel.Pinned then SLangDef('tab.unpin', '고정 해제') else SLangDef('tab.pin', '고정');
  Close.Hint := SLangDef('tab.close', '닫기');
end;

procedure TDockSite.PinActiveTab(ASender: TObject);
begin
  var Panel := ActivePanel;
  if Assigned(Panel) and Panel.ShowPinButton then
  begin
    FPendingPinId := Panel.PanelId;
    PostMessage(Handle, WM_USER + 312, 0, 0);
  end;
end;

procedure TDockSite.WMDockTabPin(var AMessage: TMessage);
begin
  var Panel := FindPanel(FPendingPinId);
  FPendingPinId := '';
  if Assigned(Panel) and Panel.ShowPinButton and Assigned(Panel.OnPinToggle) then
  begin
    Panel.Pinned := not Panel.Pinned;
    Panel.OnPinToggle(Panel);
  end;
end;

procedure TDockSite.CloseActiveTab(ASender: TObject);
begin
  var Panel := ActivePanel;
  if Assigned(Panel) and Panel.ShowCloseButton then
  begin
    FPendingCloseId := Panel.PanelId;
    PostMessage(Handle, WM_USER + 311, 0, 0);
  end;
end;

procedure TDockSite.HandleSheetShow(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  DoActivePanelChanged;
end;

procedure TDockSite.HandleTabContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
begin
  var Keyboard := (AMousePos.X = -1) and (AMousePos.Y = -1);
  var Index := if Keyboard then FTabs.ActiveTabIndex else FTabs.TabIndexAtPos(AMousePos.X, AMousePos.Y);
  if (Index < 0) or (Index >= FPanels.Count) then
    Exit;
  var Panel := FPanels[Index];
  if Assigned(Panel.OnCaptionMenu) then
  begin
    var At := if Keyboard then Panel.ClientToScreen(Point(8, 8)) else FTabs.ClientToScreen(AMousePos);
    AHandled := True;
    Panel.OnCaptionMenu(Panel, At);
  end;
end;

procedure TDockSite.HandleTabDragStart(ASender: TDockTabControl; ATabIndex: Integer;
  const AScreenPos: TPoint);
begin
  if (ATabIndex < 0) or (ATabIndex >= FPanels.Count) then
  begin
    Exit;
  end;

  if Assigned(FOnPanelDragStart) then
  begin
    FOnPanelDragStart(Self, FPanels[ATabIndex], AScreenPos);
  end;
end;

procedure TDockSite.HandleTabDragMove(ASender: TDockTabControl; ATabIndex: Integer;
  const AScreenPos: TPoint);
begin
  if (ATabIndex < 0) or (ATabIndex >= FPanels.Count) then
  begin
    Exit;
  end;

  if Assigned(FOnPanelDragMove) then
  begin
    FOnPanelDragMove(Self, FPanels[ATabIndex], AScreenPos);
  end;
end;

procedure TDockSite.HandleTabDragEnd(ASender: TDockTabControl; ATabIndex: Integer;
  const AScreenPos: TPoint);
begin
  if (ATabIndex < 0) or (ATabIndex >= FPanels.Count) then
  begin
    Exit;
  end;

  // 취소된 끌기는 순서 변경으로도 보지 않는다 — 매니저가 표시만 거두게 곧바로 넘긴다.
  if GDockDragCancel then
  begin
    if Assigned(FOnPanelDragEnd) then
    begin
      FOnPanelDragEnd(Self, FPanels[ATabIndex], AScreenPos);
    end;

    Exit;
  end;

  { 주의: 같은 탭 바 안에서 끝났으면 <b>순서 변경</b>이다 — 도킹 세션으로 넘기지 않는다.
    (넘기면 자기 존이 대상에서 제외돼 아무 일도 일어나지 않는다 — 재정렬이 불가능했던 이유다.) }
  if Assigned(FTabs) then
  begin
    var LLocal := FTabs.ScreenToClient(AScreenPos);
    var LOver := FTabs.TabIndexAtPos(LLocal.X, LLocal.Y);
    { 주의: 같은 자리로 돌아와 놓았어도 <b>알린다</b>(제자리 재정렬 = 아무 일도 없음). 끌기
      시작에서 매니저가 띄운 가이드 오버레이·고스트를 거두는 것이 이 통지뿐이다 —
      여기서 그냥 나가면 <b>다이아몬드가 화면에 남는다</b>. 도킹 세션(DragEnd)으로 넘기면
      제자리 재도킹이 되므로 그쪽은 아니다. }
    if (LOver >= 0) and Assigned(FOnPanelReorder) then
    begin
      FOnPanelReorder(Self, FPanels[ATabIndex], LOver);
      Exit;
    end;

    if LOver = ATabIndex then
    begin
      Exit;
    end;
  end;

  if Assigned(FOnPanelDragEnd) then
  begin
    FOnPanelDragEnd(Self, FPanels[ATabIndex], AScreenPos);
  end;
end;

procedure TDockSite.HandleTabBeforeClose(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean);
begin
  { 주의: <b>범용 닫기를 막는다.</b> 범용 컨트롤은 탭을 닫으면 그 <b>시트를 해제</b>하는데, 시트 안에는
    판이 들어 있어 판까지 함께 파괴된다 — 매니저는 죽은 판을 계속 쥐고 있다가 다음 배치에서
    <b>EInvalidPointer·AV</b> 로 터진다.
    판의 캡션 ✕ 와 같은 닫기 경로(판의 OnClose → 매니저 UndockPanel)로 보낸다.
    주의: 지금 닫지 않고 미룬다 — 그 경로가 이 사이트의 탭 컨트롤을 해제할 수 있는데(판이 하나 남으면
      탭을 걷는다), 지금은 바로 그 컨트롤의 마우스 처리 한가운데다.
    주의: <b>재구성 중의 닫기는 막지 않는다</b> — Rebuild 가 남는 탭을 CloseTab 으로 줄이는데(판은 미리 떼어
      둔다), 그것까지 막으면 <c>while TabCount > PanelCount</c> 가 끝나지 않는다(시험이 멈췄다). }
  if FUpdating then
  begin
    Exit;
  end;

  AAllow := False;

  if (ATabIndex < 0) or (ATabIndex >= FPanels.Count) or not HandleAllocated then
  begin
    Exit;
  end;

  FPendingCloseId := FPanels[ATabIndex].PanelId;
  PostMessage(Handle, WM_USER + 311, 0, 0);
end;

procedure TDockSite.WMDockTabClose(var AMessage: TMessage);
begin
  var LId := FPendingCloseId;
  FPendingCloseId := '';

  // 그 사이 판이 다른 곳으로 갔거나 사라졌으면 할 일이 없다.
  var LPanel := FindPanel(LId);
  if not Assigned(LPanel) or not Assigned(LPanel.OnClose) then
  begin
    Exit;
  end;

  LPanel.OnClose(LPanel);
end;

procedure TDockSite.HandleTabReorder(ASender: TDockTabControl; AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex < 0) or (AFromIndex >= FPanels.Count) or not Assigned(FOnPanelReorder) then
  begin
    Exit;
  end;

  // 매니저가 트리와 이 사이트의 목록을 함께 옮긴다(HandleSiteReorder) — 여기서 직접 옮기지 않는다.
  FOnPanelReorder(Self, FPanels[AFromIndex], AToIndex);
end;

procedure TDockSite.DoActivePanelChanged;
begin
  RefreshTabActions;
  if Assigned(FOnActivePanelChanged) then
  begin
    FOnActivePanelChanged(Self);
  end;
end;

{$ENDREGION}

end.
