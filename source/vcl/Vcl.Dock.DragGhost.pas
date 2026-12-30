unit Vcl.Dock.DragGhost;

{
  SC docking component — drag ghost overlay.

  When a tool window is torn off (tab/caption drag) and follows the cursor, a translucent box about the size of the
  actual dock panel is shown at the cursor. It tells the user visually "what, and to where" they are dragging.
  Unlike the drop zone preview (guides, inside the host), this ghost moves freely anywhere on screen following the
  cursor (also visible when torn outside the host).

  [Layered top-level window]
  TGhostWindow handles the window, surface and compositing. Drawing is D2D.

  Warning: a 32bpp DIB is not filled by hand — then nothing but rectangles could be drawn (no room for rounded
    corners, text or shadows). The canvas is D2D, so there is no such limit.

  Design: LumiReport/docs/design/25-sc-docking-component.md §3 (tab/caption drag improvement)
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Translucent ghost overlay window of panel size that follows the cursor while dragging.
  /// </summary>
  TDockDragGhost = class(TComponent)
  private
    FGhost: TGhostWindow;
    FSize: TSize;         // Ghost size (= panel size)
    FOffset: TPoint;      // Cursor - ghost top left (so that the cursor is inside the caption)
    FPPI: Integer;        // Scale of the monitor the ghost appeared on
    FThumbnail: TBitmap;  // Content miniature to draw below the caption band (owned copy)
    FVisible: Boolean;
    /// <summary>Draws the ghost surface at the current size (translucent fill + border + caption band).</summary>
    procedure Redraw;
    procedure SetThumbnail(AValue: TBitmap);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Turns on the ghost — creates it at panel size and shows it at the cursor position.</summary>
    /// <param name="ASize">Panel (dock zone) size.</param>
    /// <param name="AScreenPos">Current cursor screen coordinates.</param>
    procedure Show(const ASize: TSize; const AScreenPos: TPoint);
    /// <summary>Moves the ghost along with the cursor.</summary>
    procedure MoveTo(const AScreenPos: TPoint);
    /// <summary>Raises the ghost to the top of the z-order.</summary>
    procedure BringToFront;
    /// <summary>Hides the ghost.</summary>
    procedure Hide;

    /// <summary>Whether it is showing.</summary>
    property Active: Boolean read FVisible;
    /// <summary>
    ///   Content miniature to draw below the caption band (e.g. tab content captured with <c>PrintWindow</c>). A copy
    ///   is kept when set. If nil, it is an empty box.
    /// </summary>
    /// <remarks>Warning: set it before <c>Show</c> — the surface is baked once by <c>Show</c> and not rebaked while moving.</remarks>
    property Thumbnail: TBitmap read FThumbnail write SetThumbnail;
  end;

const
  /// <summary>Ghost fill alpha (0~255).</summary>
  GHOST_FILL_ALPHA = 60;
  /// <summary>Ghost caption band alpha.</summary>
  GHOST_CAPTION_ALPHA = 130;
  /// <summary>Ghost border alpha.</summary>
  GHOST_BORDER_ALPHA = 220;
  /// <summary>Ghost caption band height (96 DPI logical).</summary>
  GHOST_CAPTION_H = 26;
  /// <summary>Ghost border thickness (96 DPI logical).</summary>
  GHOST_BORDER_W = 2;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms;
{$ENDREGION}

{$REGION 'TDockDragGhost'}

constructor TDockDragGhost.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPPI := 96;
end;

destructor TDockDragGhost.Destroy;
begin
  Hide;
  FreeAndNil(FGhost);
  FreeAndNil(FThumbnail);
  inherited;
end;

procedure TDockDragGhost.SetThumbnail(AValue: TBitmap);
begin
  FreeAndNil(FThumbnail);
  if Assigned(AValue) and (AValue.Width > 0) and (AValue.Height > 0) then
  begin
    FThumbnail := TBitmap.Create;
    FThumbnail.Assign(AValue);
  end;
end;

procedure TDockDragGhost.Redraw;
var
  { 주의: Render 의 익명 메서드가 캡처한다 — 인라인 변수를 캡처하면 컴파일되지 않는다. }
  LAccent: TColor;
  LCapH: Integer;
  LH: Integer;
  LThumb: TBitmap;
  LW: Integer;
begin
  if not Assigned(FGhost) or (FSize.cx <= 0) or (FSize.cy <= 0) then
  begin
    Exit;
  end;

  LAccent := Theme('accent');
  LW := FSize.cx;
  LH := FSize.cy;
  LCapH := Min(MulDiv(GHOST_CAPTION_H, FPPI, 96), LH);
  LThumb := FThumbnail;

  FGhost.Render(LW, LH,
    procedure(AD2D: TD2DCanvas)
    begin
      { 인자 순서는 (사각, 색, 알파) — 알파는 0.0~1.0 이다. }
      AD2D.FillRect(Rect(0, 0, LW, LH), LAccent, GHOST_FILL_ALPHA / 255);

      // 캡션 밴드 — 상단을 조금 더 진하게(어느 쪽이 제목인지 알림).
      AD2D.FillRect(Rect(0, 0, LW, LCapH), LAccent, GHOST_CAPTION_ALPHA / 255);

      // 내용 축소판 — 캡션 밴드 아래 남은 자리에 비율을 지켜 맞춘다.
      if Assigned(LThumb) and (LH > LCapH) then
      begin
        var LScale := Min(LW / LThumb.Width, (LH - LCapH) / LThumb.Height);
        var LTW := Max(1, Round(LThumb.Width * LScale));
        var LTH := Max(1, Round(LThumb.Height * LScale));
        AD2D.DrawBitmap(LThumb, Rect(0, LCapH, LTW, LCapH + LTH));
      end;

      { 주의: 테두리는 <b>선 하나</b>다(사각형 넷을 겹치지 않는다). D2D 는 두께를
        선 자신이 알고, 안쪽 절반만 남기려고 좌표를 보정할 필요도 없다. }
      AD2D.DrawRect(Rect(0, 0, LW, LH), LAccent,
        GHOST_BORDER_ALPHA / 255, GHOST_BORDER_W * FPPI / 96);
    end);
end;

procedure TDockDragGhost.Show(const ASize: TSize; const AScreenPos: TPoint);
begin
  { 주의: 고스트는 어느 창에도 매이지 않으므로 컨트롤의 CurrentPPI 가 없다 — 커서가 있는 모니터의
    배율로 캡션 띠·테두리·최소 크기(96DPI 논리값)를 올린다. }
  FPPI := 96;
  var LMonitor := Screen.MonitorFromPoint(AScreenPos);
  if Assigned(LMonitor) and (LMonitor.PixelsPerInch > 0) then
  begin
    FPPI := LMonitor.PixelsPerInch;
  end;

  FSize := ASize;
  if FSize.cx < MulDiv(60, FPPI, 96) then
  begin
    FSize.cx := MulDiv(60, FPPI, 96);
  end;

  if FSize.cy < MulDiv(40, FPPI, 96) then
  begin
    FSize.cy := MulDiv(40, FPPI, 96);
  end;

  // 커서가 캡션 밴드 안쪽(왼쪽 위)에 오도록 오프셋을 잡는다.
  FOffset := TPoint.Create(-MulDiv(24, FPPI, 96), -(MulDiv(GHOST_CAPTION_H, FPPI, 96) div 2));
  FVisible := True;

  if not Assigned(FGhost) then
  begin
    { 소유 창이 없다 — 호스트 밖으로 떼어낼 때도 보여야 한다. }
    FGhost := TGhostWindow.Create(0);
  end;

  Redraw;
  MoveTo(AScreenPos);
  FGhost.Show;
  BringToFront;
end;

procedure TDockDragGhost.MoveTo(const AScreenPos: TPoint);
begin
  if not FVisible or not Assigned(FGhost) then
  begin
    Exit;
  end;

  { 주의: 표면을 다시 굽지 않는다 — 커서를 따라 움직이는 동안 그림은 그대로다. }
  FGhost.MoveTo(TPoint.Create(AScreenPos.X + FOffset.X, AScreenPos.Y + FOffset.Y));
end;

procedure TDockDragGhost.BringToFront;
begin
  if FVisible and Assigned(FGhost) then
  begin
    FGhost.BringToFront;
  end;
end;

procedure TDockDragGhost.Hide;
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

{$ENDREGION}

end.
