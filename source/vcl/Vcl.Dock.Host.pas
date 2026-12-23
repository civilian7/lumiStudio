unit Vcl.Dock.Host;

{
  SC 도킹 컴포넌트 — 자체 리사이즈 도크 호스트.

  도크 매니저(TDockManager)와 **엣지 리사이즈 그립을 한 컴포넌트로 묶은** 자족형 도크
  호스트다. 지금까지는 셸이 도크 호스트 패널 + 인접 스플리터(TSplitter)를 손수 짝지어
  배치해야 했다. 이 컴포넌트는 그 바깥 경계 리사이즈까지 스스로 처리하므로, 셸은 컴포넌트
  하나만 배치하면 된다(스플리터 수동 배치 불필요).

  [구조]
    TDockHost(TPanel)
      ├─ FGrip(TDockSplitter)  — DockEdge 반대(열린) 변에 놓이는 리사이즈 손잡이
      └─ FDockArea(TPanel, alClient) — 실제 도크 영역(매니저의 Host)

  내부 존 사이 분할은 매니저가 자동으로 TDockSplitter 를 관리하고(그 계층은 트리 절대배치),
  이 그립은 호스트 자신의 Width/Height 를 부모 안에서 조정한다(그 계층은 VCL 정렬). 두 계층이
  분리돼 충돌하지 않는다. 그립은 스스로 크기를 바꾸지 않고 변위만 통지하는 TDockSplitter 를
  그대로 재사용한다(스크린 좌표 기준이라 그립이 이동해도 1:1 추종).

  [DockEdge 의미]
  DockEdge 는 이 호스트가 부모의 **어느 변에 붙어 있는지**를 뜻하며, 리사이즈 그립은 그 반대
  (안쪽·열린) 변에 놓인다. 예: deLeft(좌측 도킹) → 그립은 오른쪽 변.

  설계: LumiReport/docs/design/25-sc-docking-component.md §3(자체 리사이즈)
}

interface

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Panel,
  Vcl.Dock.Types,
  Vcl.Dock.Splitter,
  Vcl.Dock.Manager;
{$ENDREGION}

type
  /// <summary>도크 호스트가 부모에 붙는 변. 리사이즈 그립은 그 반대(열린) 변에 놓인다.</summary>
  TDockEdge = (
    deNone,
    deLeft,
    deRight,
    deTop,
    deBottom
  );

  /// <summary>
  ///   도크 매니저 + 엣지 리사이즈 그립을 묶은 자족형 도크 호스트. 셸은 이 컴포넌트만
  ///   배치하면 되며(별도 스플리터 불필요), Dock 프로퍼티로 패널을 등록한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDockHost = class(TPanel)
  private
    FCollapsed: Boolean;      // 비어서 접혀 있는지(0 또는 끌기 중 띠 폭)
    FCollapseWhenEmpty: Boolean;
    FDockArea: TPanel;
    FExpandedExtent: Integer; // 96DPI 논리값 — 접히기 직전 폭/높이
    FGrip: TDockSplitter;
    FManager: TDockManager;
    FDockEdge: TDockEdge;
    FGripSize: Integer;       // 96DPI 논리값
    FMinExtent: Integer;      // 96DPI 논리값(리사이즈 최소 폭/높이)
    FSyncing: Boolean;        // 접고 펼치며 크기를 바꾸면 매니저 배치가 다시 통지한다 — 재진입 차단
    FWorkspaceMin: Integer;
    /// <summary>붙은 변 방향의 크기(좌·우는 폭, 위·아래는 높이). 붙은 변이 없으면 0.</summary>
    function  GetAxisExtent: Integer;
    procedure SetAxisExtent(AValue: Integer);
    function  ClampExpanded(APixels: Integer): Integer;
    function  GetExpandedExtent: Integer;
    procedure SetExpandedExtent(AValue: Integer);
    procedure SetCollapseWhenEmpty(AValue: Boolean);
    /// <summary>접힌 호스트를 기억한 크기로 펼치고 그립을 되살린다.</summary>
    procedure Expand;
    /// <summary>매니저의 배치·끌기 세션 통지 — 비었으면 접고(끄는 중이면 띠), 아니면 펼친다.</summary>
    procedure HandleHostSync(ASender: TDockManager);
    procedure SetGripSize(AValue: Integer);   // 96DPI 논리값(반대편 워크스페이스 최소 확보폭)
    /// <summary>96DPI 논리값을 현재 PPI 로 스케일한다.</summary>
    function  Scaled(AValue: Integer): Integer;
    /// <summary>DockEdge 에 맞춰 그립의 축·정렬·두께·표시를 설정한다.</summary>
    procedure ApplyEdge;
    procedure SetDockEdge(AValue: TDockEdge);
    /// <summary>그립 드래그 변위(px)를 받아 호스트 크기를 조정한다.</summary>
    function  GetGripResizeStyle: TDockResizeStyle;
    procedure HandleGripDrag(ASender: TDockSplitter; ADelta: Integer);
    procedure SetGripResizeStyle(AValue: TDockResizeStyle);
    function  GetDockGroup: string;
    procedure SetDockGroup(const AValue: string);
    function  IsGripResizeStyleStored: Boolean;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   펼쳐져 있을 때의 폭(좌·우 변) 또는 높이(위·아래 변), 96DPI 논리값.
    /// </summary>
    /// <remarks>
    ///   펼쳐져 있으면 지금 크기를, 비어서 접혀 있으면 접히기 직전 크기를 돌려준다.
    ///   쓰면 기억해 두고, 펼쳐져 있으면 곧바로 그 크기로 바꾼다(접혀 있으면 다음에 펼칠 때 쓴다).
    ///   레이아웃을 저장·복원할 때 이 값을 쓴다 — 접힌 호스트의 <c>Width</c> 는 0 이라 쓸 수 없다.
    /// </remarks>
    property ExpandedExtent: Integer read GetExpandedExtent write SetExpandedExtent;

    /// <summary>내장 도크 매니저. 패널 등록·도킹·레이아웃 저장 등에 쓴다.</summary>
    /// <remarks>
    ///   주의: 이름이 <c>Docking</c> 인 이유 — <c>Dock</c> 은 <c>TControl.Dock</c>(가상 메서드)을
    ///   가려 W1009 가 나고, 그 상태에서는 기반 클래스의 도킹 동작을 부를 수 없다.
    ///   <c>DockManager</c> 도 쓸 수 없다(<c>TWinControl</c> 이 이미 갖고 있다).
    /// </remarks>
    property Docking: TDockManager read FManager;
    /// <summary>부모에 붙는 변. 리사이즈 그립은 반대(열린) 변에 자동 배치된다.</summary>
  published
    { Dock(TDockManager)은 읽기 전용 객체라 스트리밍 대상이 아니다 — public 유지. }
    /// <summary>이 호스트가 붙을 가장자리. <c>deNone</c>(기본)이면 떠 있는 창입니다.</summary>
    property DockEdge: TDockEdge read FDockEdge write SetDockEdge default deNone;
    /// <summary>리사이즈 그립 두께(96DPI 논리값). 기본 5.</summary>
    property GripSize: Integer read FGripSize write SetGripSize default DOCK_SPLITTER_SIZE;
    /// <summary>
    ///   리사이즈 손잡이의 드래그 방식. <c>drsDeferred</c> 면 드래그 중에는 위치 바만 움직이고
    ///   버튼을 뗄 때 한 번만 재배치한다(패널이 많을 때 깜빡임 억제 — 리뷰 458).
    /// </summary>
    property GripResizeStyle: TDockResizeStyle read GetGripResizeStyle write SetGripResizeStyle stored IsGripResizeStyleStored;
    /// <summary>리사이즈 최소 폭/높이(96DPI 논리값). 기본 120.</summary>
    property MinExtent: Integer read FMinExtent write FMinExtent default 120;
    /// <summary>
    ///   이 도크의 <b>그룹 이름</b>. 패널의 <c>AllowedGroups</c> 와 대조해 받을지 정한다.
    /// </summary>
    /// <remarks>
    ///   비우면 그룹을 요구하지 않는 패널을 전부 받는다. 반대로 그룹을 지정한 패널은
    ///   <b>이름 없는 도크에 가지 않는다</b>(지정의 의미가 사라지므로).
    ///   실제 판정은 <c>TDockManager.AcceptsPanel</c> 한 곳에서 한다.
    /// </remarks>
    property DockGroup: string read GetDockGroup write SetDockGroup;
    /// <summary>
    ///   판이 하나도 없으면 붙은 변 방향 크기를 0 으로 접는다(기본 False).
    /// </summary>
    /// <remarks>
    ///   어디서든 판을 끄는 동안에는 놓일 자리로 쓰도록 좁은 띠(<c>DOCK_EMPTY_DROP_EXTENT</c>)만큼
    ///   펼치고, 끌기가 끝나면 다시 접는다. 판이 다시 붙으면 <see cref="ExpandedExtent"/> 로 펼친다.
    ///   자동 숨김으로 접힌 판이 남아 있으면 그 가장자리 탭을 보여야 하므로 접지 않는다.
    ///   <c>DockEdge</c> 가 <c>deNone</c> 이면 아무 일도 하지 않는다.
    /// </remarks>
    property CollapseWhenEmpty: Boolean read FCollapseWhenEmpty write SetCollapseWhenEmpty default False;
  end;

const
  /// <summary>끄는 동안 빈 호스트가 펼치는 놓일 띠의 두께(96DPI 논리값).</summary>
  DOCK_EMPTY_DROP_EXTENT = 40;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Dock.AutoHide;
{$ENDREGION}

{$REGION 'TDockHost'}

function TDockHost.IsGripResizeStyleStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (FGrip.ResizeStyle <> TDockSplitter.DefaultResizeStyle);
end;

procedure TDockHost.SetGripSize(AValue: Integer);
begin
  if FGripSize <> AValue then
  begin
    FGripSize := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

function TDockHost.GetDockGroup: string;
begin
  Result := FManager.DockGroup;
end;

procedure TDockHost.SetDockGroup(const AValue: string);
begin
  FManager.DockGroup := AValue;
end;

constructor TDockHost.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := '';
  FGripSize := DOCK_SPLITTER_SIZE;
  FMinExtent := 120;
  FWorkspaceMin := 160;
  FDockEdge := deNone;

  // 실제 도크 영역 — 매니저의 Host. 그립을 제외한 나머지를 채운다(alClient).
  FDockArea := TPanel.Create(Self);
  FDockArea.Parent := Self;
  FDockArea.Caption := '';
  FDockArea.Align := alClient;

  // 엣지 리사이즈 그립 — DockEdge 설정 시 ApplyEdge 가 축·정렬·표시를 정한다.
  FGrip := TDockSplitter.Create(Self);
  FGrip.Parent := Self;
  FGrip.OnSplitDrag := HandleGripDrag;
  FGrip.Visible := False;

  // 매니저의 Host 는 그립을 제외한 도크 영역이다.
  FManager := TDockManager.Create(FDockArea);
  FManager.OnHostSync := HandleHostSync;
end;

function TDockHost.GetAxisExtent: Integer;
begin
  case FDockEdge of
    deLeft,
    deRight:
      begin
        Result := Width;
      end;
    deTop,
    deBottom:
      begin
        Result := Height;
      end;
  else
    Result := 0;
  end;
end;

{ 펼친 크기(픽셀)를 그립으로 끌 때와 같은 범위로 자른다 — 최소 MinExtent, 최대 「부모 - WorkspaceMin」.
  주의: 저장된 레이아웃·코드로 준 값에도 적용한다 — 큰 화면에서 저장한 폭을 작은 화면에서 읽으면 가운데 작업 영역이
  0 이 되거나 패널이 창 밖으로 나갔다. }
function TDockHost.ClampExpanded(APixels: Integer): Integer;
begin
  Result := APixels;
  var LMin := Scaled(FMinExtent);
  if Result < LMin then
  begin
    Result := LMin;
  end;

  if not Assigned(Parent) then
  begin
    Exit;
  end;

  var LSpan := 0;
  case FDockEdge of
    deLeft,
    deRight:
      LSpan := Parent.ClientWidth;
    deTop,
    deBottom:
      LSpan := Parent.ClientHeight;
  end;

  var LMax := LSpan - Scaled(FWorkspaceMin);
  if (LSpan > 0) and (LMax >= LMin) and (Result > LMax) then
  begin
    Result := LMax;
  end;
end;

procedure TDockHost.SetAxisExtent(AValue: Integer);
begin
  case FDockEdge of
    deLeft,
    deRight:
      begin
        if Width <> AValue then
        begin
          Width := AValue;
        end;
      end;
    deTop,
    deBottom:
      begin
        if Height <> AValue then
        begin
          Height := AValue;
        end;
      end;
  end;
end;

function TDockHost.GetExpandedExtent: Integer;
begin
  if FCollapsed or (FDockEdge = deNone) then
  begin
    Exit(FExpandedExtent);
  end;

  Result := MulDiv(GetAxisExtent, 96, CurrentPPI);
end;

procedure TDockHost.SetExpandedExtent(AValue: Integer);
begin
  FExpandedExtent := AValue;
  if not FCollapsed and (FDockEdge <> deNone) then
  begin
    SetAxisExtent(ClampExpanded(Scaled(AValue)));
  end;
end;

procedure TDockHost.SetCollapseWhenEmpty(AValue: Boolean);
begin
  if FCollapseWhenEmpty = AValue then
  begin
    Exit;
  end;

  FCollapseWhenEmpty := AValue;
  if AValue then
  begin
    HandleHostSync(FManager);
  end
  else
  if FCollapsed then
  begin
    Expand;
  end;
end;

procedure TDockHost.Expand;
begin
  FCollapsed := False;
  var LExtent := FExpandedExtent;
  if LExtent <= 0 then
  begin
    LExtent := FMinExtent;
  end;

  SetAxisExtent(ClampExpanded(Scaled(LExtent)));
  ApplyEdge;
end;

procedure TDockHost.HandleHostSync(ASender: TDockManager);
begin
  if FSyncing or not FCollapseWhenEmpty or (FDockEdge = deNone) then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FSyncing := True;
  try
    if FManager.IsEmpty then
    begin
      if not FCollapsed then
      begin
        { 접기 직전 크기를 기억한다 — 앱이 코드로 정한 폭도 사람이 끈 폭도 여기서 잡힌다. }
        var LCurrent := GetAxisExtent;
        if LCurrent > 0 then
        begin
          FExpandedExtent := MulDiv(LCurrent, 96, CurrentPPI);
        end;

        FCollapsed := True;
        FGrip.Visible := False;
      end;

      { 주의: 폭 0 인 호스트는 PointOverHost 에 걸리지 않는다 — 그래서 끄는 동안만 띠를 펼쳐
        놓일 자리를 만든다. }
      { 주의: 판이 <b>모두 가장자리로 접혔으면</b> 띠 두께만 남긴다 — 펼친 채 두면 띠 옆이 빈 채로
        사이드바 폭이 그대로 남는다.
        팝아웃은 호스트 안에 펼치므로, 펼친 동안만 그 폭만큼 넓힌다(TDockManager.PopOutPanel). }
      var LKeep := 0;
      if FManager.HiddenCount > 0 then
      begin
        if FManager.ShowAutoHideStrips then
        begin
          LKeep := Scaled(AUTOHIDE_THICKNESS);
        end;

        if FManager.PoppedPanelId <> '' then
        begin
          Inc(LKeep, Scaled(DOCK_POPOUT_EXTENT));
        end;
      end;

      if TDockManager.DragSessionActive then
      begin
        SetAxisExtent(System.Math.Max(LKeep, Scaled(DOCK_EMPTY_DROP_EXTENT)));
      end
      else
      begin
        SetAxisExtent(LKeep);
      end;
    end
    else
    if FCollapsed then
    begin
      Expand;
    end;
  finally
    FSyncing := False;
  end;
end;

procedure TDockHost.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;

  { VCL 은 조상의 보임 변화를 자손에게 알리지 않는다 — 판의 실제 보임 알림을 여기서 메운다. }
  if not Assigned(FManager) then
  begin
    Exit;
  end;

  for var I := 0 to FManager.PanelCount - 1 do
  begin
    FManager.Panels[I].CheckShown;
  end;
end;

function TDockHost.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TDockHost.ApplyEdge;
begin
  if not Assigned(FGrip) then
  begin
    Exit;
  end;

  case FDockEdge of
    deLeft:
      begin
        // 좌측 도킹 → 오른쪽 변에 세로 그립(좌우 드래그).
        FGrip.Orientation := doHorizontal;
        FGrip.Align := alRight;
        FGrip.Width := Scaled(FGripSize);
        FGrip.Visible := True;
      end;
    deRight:
      begin
        // 우측 도킹 → 왼쪽 변에 세로 그립.
        FGrip.Orientation := doHorizontal;
        FGrip.Align := alLeft;
        FGrip.Width := Scaled(FGripSize);
        FGrip.Visible := True;
      end;
    deTop:
      begin
        // 상단 도킹 → 아래 변에 가로 그립(상하 드래그).
        FGrip.Orientation := doVertical;
        FGrip.Align := alBottom;
        FGrip.Height := Scaled(FGripSize);
        FGrip.Visible := True;
      end;
    deBottom:
      begin
        // 하단 도킹 → 위 변에 가로 그립.
        FGrip.Orientation := doVertical;
        FGrip.Align := alTop;
        FGrip.Height := Scaled(FGripSize);
        FGrip.Visible := True;
      end;
  else
    FGrip.Visible := False;
  end;

  // 판은 바깥 변으로 접힌다 — 오른쪽 사이드바면 오른쪽 띠(TDockManager.PreferredHideEdge).
  if Assigned(FManager) then
  begin
    case FDockEdge of
      deLeft:
        begin
          FManager.PreferredHideEdge := daLeft;
        end;
      deRight:
        begin
          FManager.PreferredHideEdge := daRight;
        end;
      deTop:
        begin
          FManager.PreferredHideEdge := daTop;
        end;
      deBottom:
        begin
          FManager.PreferredHideEdge := daBottom;
        end;
    else
      FManager.PreferredHideEdge := daNone;
    end;
  end;

  { 접힌 동안에는 그립을 감춘다 — 배율 변경 등으로 여기를 다시 타도 되살리지 않는다. }
  if FCollapsed then
  begin
    FGrip.Visible := False;
  end;

  FGrip.BringToFront;
end;

procedure TDockHost.SetDockEdge(AValue: TDockEdge);
begin
  if FDockEdge = AValue then
  begin
    Exit;
  end;

  FDockEdge := AValue;
  ApplyEdge;
end;

function TDockHost.GetGripResizeStyle: TDockResizeStyle;
begin
  Result := FGrip.ResizeStyle;
end;

procedure TDockHost.SetGripResizeStyle(AValue: TDockResizeStyle);
begin
  FGrip.ResizeStyle := AValue;
end;

procedure TDockHost.HandleGripDrag(ASender: TDockSplitter; ADelta: Integer);
begin
  var LMin := Scaled(FMinExtent);

  case FDockEdge of
    deLeft,
    deRight:
      begin
        // 좌측 그립은 오른쪽 변(+delta=넓힘), 우측 그립은 왼쪽 변(+delta=좁힘).
        var LWidth := Width;
        if FDockEdge = deLeft then
        begin
          LWidth := LWidth + ADelta;
        end
        else
        begin
          LWidth := LWidth - ADelta;
        end;

        if LWidth < LMin then
        begin
          LWidth := LMin;
        end;

        // 반대편 워크스페이스가 너무 좁아지지 않게 상한을 둔다.
        if Assigned(Parent) then
        begin
          var LMax := Parent.ClientWidth - Scaled(FWorkspaceMin);
          if (LMax >= LMin) and (LWidth > LMax) then
          begin
            LWidth := LMax;
          end;
        end;

        Width := LWidth;
      end;
    deTop,
    deBottom:
      begin
        var LHeight := Height;
        if FDockEdge = deTop then
        begin
          LHeight := LHeight + ADelta;
        end
        else
        begin
          LHeight := LHeight - ADelta;
        end;

        if LHeight < LMin then
        begin
          LHeight := LMin;
        end;

        if Assigned(Parent) then
        begin
          var LMax := Parent.ClientHeight - Scaled(FWorkspaceMin);
          if (LMax >= LMin) and (LHeight > LMax) then
          begin
            LHeight := LMax;
          end;
        end;

        Height := LHeight;
      end;
  end;

  if not FCollapsed then
  begin
    FExpandedExtent := MulDiv(GetAxisExtent, 96, CurrentPPI);
  end;

  // 반대편(alClient) 워크스페이스가 새 크기를 곧바로 반영하게 부모를 재정렬한다.
  if Assigned(Parent) then
  begin
    Parent.Realign;
  end;
end;

procedure TDockHost.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  // 그립 두께를 새 DPI 로 다시 적용한다(FGripSize 는 96DPI 논리값).
  ApplyEdge;

  { 주의: 트리의 px 크기는 지금 배율의 물리값이라 함께 올린다 — 저장은 논리값으로 환산하므로,
    안 올리면 모니터를 옮긴 뒤 저장한 폭이 배율만큼 줄어든다. }
  if isDpiChange and Assigned(FManager) then
  begin
    FManager.Layout.ScaleSizes(M, D);
    FManager.Relayout;
  end;
end;

{$ENDREGION}

end.
