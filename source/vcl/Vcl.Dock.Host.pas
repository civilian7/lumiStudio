unit Vcl.Dock.Host;

{
  SC docking component — self-resizing dock host.

  A self-contained dock host bundling the dock manager (TDockManager) and an edge resize grip into one component.
  Previously the shell had to pair and place a dock host panel + adjacent splitter (TSplitter) by hand. This component
  handles that outer boundary resize itself too, so the shell only places one component (no manual splitter).

  [Structure]
    TDockHost(TPanel)
      ├─ FGrip(TDockSplitter)  — resize handle on the side opposite DockEdge (the open side)
      └─ FDockArea(TPanel, alClient) — actual dock area (the manager's Host)

  Splits between inner zones are TDockSplitters the manager manages automatically (that layer is absolute tree
  placement), while this grip adjusts the host's own Width/Height inside the parent (that layer is VCL alignment). The
  two layers are separate and do not collide. The grip reuses TDockSplitter, which only reports displacement without
  resizing itself (based on screen coordinates, so it tracks 1:1 even as the grip moves).

  [Meaning of DockEdge]
  DockEdge means which side of the parent this host is attached to, and the resize grip is on the opposite (inner,
  open) side. E.g. deLeft (docked left) → the grip is on the right side.

  Design: LumiReport/docs/design/25-sc-docking-component.md §3 (self resize)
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
  /// <summary>Side of the parent the dock host attaches to. The resize grip is on the opposite (open) side.</summary>
  TDockEdge = (
    deNone,
    deLeft,
    deRight,
    deTop,
    deBottom
  );

  /// <summary>
  ///   Self-contained dock host bundling a dock manager + edge resize grip. The shell only places this component (no
  ///   separate splitter) and registers panels with the Dock property.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDockHost = class(TPanel)
  private
    FCollapsed: Boolean;      // Whether collapsed because empty (0, or the strip width while dragging)
    FCollapseWhenEmpty: Boolean;
    FDockArea: TPanel;
    FExpandedExtent: Integer; // 96 DPI logical — width/height just before collapsing
    FGrip: TDockSplitter;
    FManager: TDockManager;
    FDockEdge: TDockEdge;
    FGripSize: Integer;       // 96 DPI logical
    FMinExtent: Integer;      // 96 DPI logical (minimum resize width/height)
    FSyncing: Boolean;        // Changing size while collapsing/expanding makes the manager notify layout again — block reentry
    FWorkspaceMin: Integer;
    /// <summary>Size in the attached side direction (width for left/right, height for top/bottom). 0 if no attached side.</summary>
    function  GetAxisExtent: Integer;
    procedure SetAxisExtent(AValue: Integer);
    function  ClampExpanded(APixels: Integer): Integer;
    function  GetExpandedExtent: Integer;
    procedure SetExpandedExtent(AValue: Integer);
    procedure SetCollapseWhenEmpty(AValue: Boolean);
    /// <summary>Expands a collapsed host to the remembered size and revives the grip.</summary>
    procedure Expand;
    /// <summary>The manager's layout/drag session notification — collapses if empty (a strip while dragging), else expands.</summary>
    procedure HandleHostSync(ASender: TDockManager);
    procedure SetGripSize(AValue: Integer);   // 96 DPI logical (minimum width guaranteed for the opposite workspace)
    /// <summary>Scales a 96 DPI logical value to the current PPI.</summary>
    function  Scaled(AValue: Integer): Integer;
    /// <summary>Sets the grip's axis, alignment, thickness and visibility according to DockEdge.</summary>
    procedure ApplyEdge;
    procedure SetDockEdge(AValue: TDockEdge);
    /// <summary>Takes the grip drag displacement (px) and adjusts the host size.</summary>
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
    ///   Width (left/right side) or height (top/bottom side) when expanded, 96 DPI logical.
    /// </summary>
    /// <remarks>
    ///   Returns the current size when expanded, or the size just before collapsing when collapsed because empty.
    ///   Writing remembers it, and if expanded changes to that size right away (if collapsed, used at the next
    ///   expansion). Use this value when saving and restoring layouts — a collapsed host's <c>Width</c> is 0 and
    ///   cannot be used.
    /// </remarks>
    property ExpandedExtent: Integer read GetExpandedExtent write SetExpandedExtent;

    /// <summary>Built-in dock manager. Used for panel registration, docking, saving layout and so on.</summary>
    /// <remarks>
    ///   Warning: why the name is <c>Docking</c> — <c>Dock</c> hides <c>TControl.Dock</c> (virtual method) and raises
    ///   W1009, and in that state the base class docking behavior cannot be called.
    ///   <c>DockManager</c> cannot be used either (<c>TWinControl</c> already has it).
    /// </remarks>
    property Docking: TDockManager read FManager;
    /// <summary>Side of the parent it attaches to. The resize grip is placed automatically on the opposite (open) side.</summary>
  published
    { Dock (TDockManager) is a read-only object, so not a streaming target — stays public. }
    /// <summary>Edge this host attaches to. <c>deNone</c> (default) is a floating window.</summary>
    property DockEdge: TDockEdge read FDockEdge write SetDockEdge default deNone;
    /// <summary>Resize grip thickness (96 DPI logical). Default 5.</summary>
    property GripSize: Integer read FGripSize write SetGripSize default DOCK_SPLITTER_SIZE;
    /// <summary>
    ///   Drag method of the resize handle. With <c>drsDeferred</c>, only a position bar moves while dragging and layout
    ///   happens once on button release (reduces flicker with many panels).
    /// </summary>
    property GripResizeStyle: TDockResizeStyle read GetGripResizeStyle write SetGripResizeStyle stored IsGripResizeStyleStored;
    /// <summary>Minimum resize width/height (96 DPI logical). Default 120.</summary>
    property MinExtent: Integer read FMinExtent write FMinExtent default 120;
    /// <summary>
    ///   Group name of this dock. Compared with the panel's <c>AllowedGroups</c> to decide whether to accept.
    /// </summary>
    /// <remarks>
    ///   If empty, accepts all panels that require no group. Conversely, a panel with specified groups does not go to a
    ///   dock without a name (the specification would lose meaning).
    ///   The actual judgment is in one place, <c>TDockManager.AcceptsPanel</c>.
    /// </remarks>
    property DockGroup: string read GetDockGroup write SetDockGroup;
    /// <summary>
    ///   Collapses the size in the attached side direction to 0 when there are no panels (default False).
    /// </summary>
    /// <remarks>
    ///   While a panel is being dragged anywhere, it expands by a narrow strip (<c>DOCK_EMPTY_DROP_EXTENT</c>) to serve
    ///   as a drop place, and collapses again when dragging ends. When a panel attaches again it expands to
    ///   <see cref="ExpandedExtent"/>.
    ///   It does not collapse while auto-hidden panels remain, since their edge tabs must be visible.
    ///   Does nothing if <c>DockEdge</c> is <c>deNone</c>.
    /// </remarks>
    property CollapseWhenEmpty: Boolean read FCollapseWhenEmpty write SetCollapseWhenEmpty default False;
  end;

const
  /// <summary>Thickness of the drop strip an empty host expands while dragging (96 DPI logical).</summary>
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
