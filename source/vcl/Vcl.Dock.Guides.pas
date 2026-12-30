unit Vcl.Dock.Guides;

{
  SC docking component — drag docking guide overlay.

  Draws the two things that appear on screen while dragging a tool window.
    ① Drop preview — the area the tool window will take if dropped now (translucent fill + border).
    ② Dock guide diamond — five-direction (left, right, top, bottom, center) targets at the center of the reference
       zone. The currently judged direction is highlighted to show visually where it will attach.

  [Layered top-level window]
  Sibling controls (dock sites) do not show through each other, so a child overlay cannot put a translucent preview
  over the zone below. So it is composited on a top-level layered window — TGhostWindow handles the window, surface and
  blend, and drawing is D2D. The color is the theme token accent as is.

  Warning: a 32bpp DIB is not filled by hand — then nothing but rectangles could be drawn (one 1px border needs four
    overlapping rectangles, and rounded corners or text are not even options).
    TGhostWindow guarantees the surface is premultiplied.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.Themes,
  Vcl.Dock.Types,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Layered overlay window drawing the preview + diamond during drag docking.
  /// </summary>
  TDockGuides = class(TComponent)
  private
    FGhost: TGhostWindow;

    FHostRect: TRect;      // Screen rectangle the overlay covers
    FPreview: TRect;       // Preview (screen coordinates, not shown if the rectangle is empty)
    FAllowed: TDockAreas;   // Set of directions to draw (cells not allowed are not drawn)
    FArea: TDockArea;    // Currently judged direction (for diamond highlighting)
    FZoneRect: TRect;      // Reference zone to place the diamond on (screen coordinates)
    FVisible: Boolean;
    FPPI: Integer;         // Scale of the monitor the overlay appeared on
    /// <summary>Redraws the ghost surface with the current state (preview + diamond).</summary>
    procedure Redraw;
    /// <summary>Draws one diamond target cell. Highlighted if AActive.</summary>
    procedure DrawDiamondCell(AD2D: TD2DCanvas; const ARect: TRect;
      AAccent: TColor; AActive: Boolean);
    /// <summary>Screen coordinates of one diamond cell — used by both drawing and hit testing.</summary>
    function  CellRect(AArea: TDockArea): TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Starts a drag session — shows the overlay over the host screen area.</summary>
    /// <param name="AHostScreenRect">Screen rectangle of the dock host (the overlay covers it).</param>
    procedure BeginSession(const AHostScreenRect: TRect);
    /// <summary>
    ///   Updates the reference zone, preview and current direction.
    /// </summary>
    /// <param name="AZoneScreenRect">Reference zone (screen coordinates). Empty removes the diamond.</param>
    /// <param name="APreviewScreenRect">Place after attaching (screen coordinates). Empty means no preview.</param>
    /// <param name="AArea">Direction the cursor currently points at (for highlighting).</param>
    /// <param name="AAllowed">
    ///   Set of directions to draw. Directions not here do not appear in the diamond at all —
    ///   so as not to create a "visible but not attaching" state.
    /// </param>
    procedure Update(const AZoneScreenRect, APreviewScreenRect: TRect; AArea: TDockArea;
      AAllowed: TDockAreas);
    /// <summary>Ends the drag session — hides the overlay.</summary>
    procedure EndSession;
    /// <summary>Raises the overlay to the top of the z-order (so floating windows do not cover it).</summary>
    procedure BringToFront;

    /// <summary>The direction if the cursor is over a diamond cell, otherwise <c>daNone</c>.</summary>
    /// <param name="AScreenPos">Cursor screen coordinates.</param>
    /// <remarks>
    ///   Warning: this is the way to pick by pointing at a cell. Without it the direction is decided only by which edge
    ///   of the zone the cursor is near, and since the diamond is in the middle of the zone, pressing a cell still
    ///   catches only the center. Cells not drawn because not allowed are not hit.
    /// </remarks>
    function  AreaAt(const AScreenPos: TPoint): TDockArea;

    /// <summary>Whether a session is in progress.</summary>
    property Active: Boolean read FVisible;
  end;

const
  /// <summary>Preview fill alpha (0~255).</summary>
  DOCK_PREVIEW_ALPHA = 70;
  /// <summary>Preview/diamond border alpha.</summary>
  DOCK_GUIDE_BORDER_ALPHA = 220;
  /// <summary>Fill alpha of inactive diamond cells.</summary>
  DOCK_CELL_IDLE_ALPHA = 60;
  /// <summary>Preview border thickness (96 DPI logical).</summary>
  DOCK_PREVIEW_BORDER_W = 2;
  /// <summary>Size of one diamond cell (96 DPI logical).</summary>
  DOCK_DIAMOND_CELL = 34;
  /// <summary>Gap between diamond cells (96 DPI logical).</summary>
  DOCK_DIAMOND_GAP = 4;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms;
{$ENDREGION}

{$REGION 'TDockGuides'}

constructor TDockGuides.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FArea := daNone;
  FPPI := 96;
end;

destructor TDockGuides.Destroy;
begin
  EndSession;
  FreeAndNil(FGhost);
  inherited;
end;

procedure TDockGuides.BeginSession(const AHostScreenRect: TRect);
begin
  FHostRect := AHostScreenRect;

  { 주의: 오버레이는 어느 창에도 매이지 않으므로 CurrentPPI 가 없다 — 호스트가 있는 모니터의
    배율로 다이아몬드 칸(96DPI 논리값)을 올린다. 칸 크기는 그리기와 맞히기가 같이 쓴다. }
  FPPI := 96;
  var LMonitor := Screen.MonitorFromRect(AHostScreenRect);
  if Assigned(LMonitor) and (LMonitor.PixelsPerInch > 0) then
  begin
    FPPI := LMonitor.PixelsPerInch;
  end;

  FPreview := TRect.Empty;
  FZoneRect := TRect.Empty;
  FArea := daNone;
  FAllowed := [];   { Update 가 채우기 전에는 아무 칸도 그리지 않는다 }
  FVisible := True;

  if not Assigned(FGhost) then
  begin
    { 소유 창이 없다 — 호스트 위에 겹쳐 뜨는 화면 좌표 오버레이다. }
    FGhost := TGhostWindow.Create(0);
  end;

  Redraw;
  FGhost.MoveTo(TPoint.Create(FHostRect.Left, FHostRect.Top));
  FGhost.Show;
end;

procedure TDockGuides.Update(const AZoneScreenRect, APreviewScreenRect: TRect;
  AArea: TDockArea; AAllowed: TDockAreas);
begin
  if not FVisible then
  begin
    Exit;
  end;

  FZoneRect := AZoneScreenRect;
  FPreview := APreviewScreenRect;
  FArea := AArea;
  FAllowed := AAllowed;
  Redraw;
end;

procedure TDockGuides.EndSession;
begin
  if not FVisible then
  begin
    Exit;
  end;

  FVisible := False;
  if Assigned(FGhost) then
  begin
    FGhost.Hide;
  end;
end;

procedure TDockGuides.BringToFront;
begin
  if FVisible and Assigned(FGhost) then
  begin
    // 활성화 없이 최상단으로만 올린다(클릭 통과 오버레이라 포커스는 필요 없다).
    FGhost.BringToFront;
  end;
end;

procedure TDockGuides.DrawDiamondCell(AD2D: TD2DCanvas; const ARect: TRect;
  AAccent: TColor; AActive: Boolean);
begin
  // 배경(옅게) + 활성 시 채움 강조 + 테두리.
  if AActive then
  begin
    AD2D.FillRect(ARect, AAccent, (DOCK_PREVIEW_ALPHA + 90) / 255);
  end
  else
  begin
    AD2D.FillRect(ARect, AAccent, DOCK_CELL_IDLE_ALPHA / 255);
  end;

  { 주의: 테두리는 선 하나다(1px 사각형 넷을 겹치지 않는다). }
  AD2D.DrawRect(ARect, AAccent, DOCK_GUIDE_BORDER_ALPHA / 255, 1);
end;

{ 다이아몬드 한 칸의 <b>화면 좌표</b> 사각형.

  주의: <b>그리기와 맞히기가 이 함수 하나를 본다.</b> 방향을 <b>커서가 존의 어느 변에
  가까운지</b>로만 정하면, 다이아몬드는 존 <b>한가운데</b>에 그려지므로 그 칸에 커서를
  올려도 어느 변에도 가깝지 않아 <b>언제나 가운데</b>가 된다 — 「상하좌우 칸은 보이는데
  고를 수가 없다」. }
function TDockGuides.CellRect(AArea: TDockArea): TRect;
begin
  Result := TRect.Empty;
  if FZoneRect.IsEmpty then
  begin
    Exit;
  end;

  var LCX := (FZoneRect.Left + FZoneRect.Right) div 2;
  var LCY := (FZoneRect.Top + FZoneRect.Bottom) div 2;
  var LCell := MulDiv(DOCK_DIAMOND_CELL, FPPI, 96);
  var LStep := LCell + MulDiv(DOCK_DIAMOND_GAP, FPPI, 96);

  Result := TRect.Create(LCX - LCell div 2, LCY - LCell div 2,
    LCX + LCell div 2, LCY + LCell div 2);

  case AArea of
    daLeft:
      Result.Offset(-LStep, 0);
    daRight:
      Result.Offset(LStep, 0);
    daTop:
      Result.Offset(0, -LStep);
    daBottom:
      Result.Offset(0, LStep);
    daCenter:
      ;   // 가운데는 그대로
  else
    Result := TRect.Empty;
  end;
end;

function TDockGuides.AreaAt(const AScreenPos: TPoint): TDockArea;
begin
  Result := daNone;
  if not FVisible then
  begin
    Exit;
  end;

  { 주의: <b>허용된 칸만</b> 맞힌다 — 그리지 않은 칸이 눌리면 가이드와 동작이 어긋난다. }
  for var LArea := daLeft to daCenter do
  begin
    if not (LArea in FAllowed) then
    begin
      Continue;
    end;

    if CellRect(LArea).Contains(AScreenPos) then
    begin
      Exit(LArea);
    end;
  end;
end;

procedure TDockGuides.Redraw;
var
  { 주의: Render 의 익명 메서드가 캡처한다 — 인라인 변수를 캡처하면 컴파일되지 않는다. }
  LAccent: TColor;
  LOfsX: Integer;
  LOfsY: Integer;
begin
  if not Assigned(FGhost) or (FHostRect.Width <= 0) or (FHostRect.Height <= 0) then
  begin
    Exit;
  end;

  LAccent := Theme('accent');

  // 스크린 → 오버레이 로컬 좌표 변환 오프셋.
  LOfsX := FHostRect.Left;
  LOfsY := FHostRect.Top;

  FGhost.Render(FHostRect.Width, FHostRect.Height,
    procedure(AD2D: TD2DCanvas)
    begin
      // ① 프리뷰 — 반투명 채움 + 테두리.
      if not FPreview.IsEmpty then
      begin
        var LLocal := FPreview;
        LLocal.Offset(-LOfsX, -LOfsY);
        AD2D.FillRect(LLocal, LAccent, DOCK_PREVIEW_ALPHA / 255);
        AD2D.DrawRect(LLocal, LAccent, DOCK_GUIDE_BORDER_ALPHA / 255, DOCK_PREVIEW_BORDER_W * FPPI / 96);
      end;

      // ② 다이아몬드 — 기준 존 중앙 5방향.
      if not FZoneRect.IsEmpty then
      begin
        { 주의: 허용된 방향만 그린다 — 갈 수 없는 곳은 아예 보이지 않아야 한다. }
        for var LArea := daLeft to daCenter do
        begin
          if not (LArea in FAllowed) then
          begin
            Continue;
          end;

          var LRect := CellRect(LArea);
          LRect.Offset(-LOfsX, -LOfsY);
          DrawDiamondCell(AD2D, LRect, LAccent, FArea = LArea);
        end;
      end;
    end);
end;

{$ENDREGION}

end.
