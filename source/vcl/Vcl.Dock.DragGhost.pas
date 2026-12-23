unit Vcl.Dock.DragGhost;

{
  SC 도킹 컴포넌트 — 드래그 고스트 오버레이.

  툴창을 떼어내(탭/캡션 드래그) 커서를 따라 움직일 때, **실제 도킹 패널만한 크기의 반투명
  네모박스**를 커서 위치에 띄운다. 사용자가 "무엇을, 어디로" 끌고 있는지 시각으로 알린다.
  드롭 존 프리뷰(가이드, 호스트 안쪽)와 달리 이 고스트는 화면 어디든 커서를 따라 자유롭게
  움직인다(호스트 밖으로 떼어낼 때도 보인다).

  [레이어드 톱레벨 창]
  TGhostWindow 가 창·표면·합성을 전담한다. 그리기는 D2D 다.

  주의: 32bpp DIB 를 손으로 채우지 않는다 — 그러면 사각형 말고는 <b>아무것도 그릴 수 없다</b>
    (둥근 모서리도 글자도 그림자도 들어갈 자리가 없다). 캔버스가 D2D 라 그 제약이 없다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §3(탭/캡션 드래그 개선)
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
  ///   드래그 중 커서를 따라다니는 패널 크기의 반투명 고스트 오버레이 창.
  /// </summary>
  TDockDragGhost = class(TComponent)
  private
    FGhost: TGhostWindow;
    FSize: TSize;         // 고스트 크기(= 패널 크기)
    FOffset: TPoint;      // 커서 − 고스트 좌상단(커서가 캡션 안쪽에 오도록)
    FPPI: Integer;        // 고스트가 뜬 모니터의 배율
    FThumbnail: TBitmap;  // 캡션 밴드 아래에 그릴 내용 축소판(소유 사본)
    FVisible: Boolean;
    /// <summary>현재 크기로 고스트 표면을 그린다(반투명 채움 + 테두리 + 캡션 밴드).</summary>
    procedure Redraw;
    procedure SetThumbnail(AValue: TBitmap);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>고스트를 켠다 — 패널 크기로 만들어 커서 위치에 표시한다.</summary>
    /// <param name="ASize">패널(도크 존) 크기.</param>
    /// <param name="AScreenPos">현재 커서 스크린 좌표.</param>
    procedure Show(const ASize: TSize; const AScreenPos: TPoint);
    /// <summary>커서를 따라 고스트를 옮긴다.</summary>
    procedure MoveTo(const AScreenPos: TPoint);
    /// <summary>고스트를 z-order 최상단으로 올린다.</summary>
    procedure BringToFront;
    /// <summary>고스트를 숨긴다.</summary>
    procedure Hide;

    /// <summary>표시 중인지.</summary>
    property Active: Boolean read FVisible;
    /// <summary>
    ///   캡션 밴드 아래에 그릴 내용 축소판(예: <c>PrintWindow</c> 로 뜬 탭 내용). 넣으면 사본을 둔다. nil 이면 빈 상자다.
    /// </summary>
    /// <remarks>주의: <c>Show</c> 전에 넣는다 — 표면은 <c>Show</c> 가 한 번 굽고, 움직이는 동안은 다시 굽지 않는다.</remarks>
    property Thumbnail: TBitmap read FThumbnail write SetThumbnail;
  end;

const
  /// <summary>고스트 채움 알파(0~255).</summary>
  GHOST_FILL_ALPHA = 60;
  /// <summary>고스트 캡션 밴드 알파.</summary>
  GHOST_CAPTION_ALPHA = 130;
  /// <summary>고스트 테두리 알파.</summary>
  GHOST_BORDER_ALPHA = 220;
  /// <summary>고스트 캡션 밴드 높이(96DPI 논리값).</summary>
  GHOST_CAPTION_H = 26;
  /// <summary>고스트 테두리 두께(96DPI 논리값).</summary>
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
