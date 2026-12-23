unit Vcl.Dock.Guides;

{
  SC 도킹 컴포넌트 — 드래그 도킹 가이드 오버레이.

  툴창을 끌 때 화면에 뜨는 두 가지를 그린다.
    ① 드롭 프리뷰 — 지금 놓으면 툴창이 차지할 영역(반투명 채움 + 테두리).
    ② 도크 가이드 다이아몬드 — 기준 존 중앙의 5방향(좌·우·상·하·중앙) 표적.
       현재 판정된 방향을 강조해 어디에 붙을지 시각으로 알린다.

  [레이어드 톱레벨 창]
  형제 컨트롤(도크 사이트)은 서로 비치지 않으므로, 자식 오버레이로는 아래 존 위에 반투명
  프리뷰를 얹을 수 없다. 그래서 톱레벨 레이어드 창에 합성한다 — 창·표면·블렌드는
  TGhostWindow 가 전담하고, 그리기는 D2D 다. 색은 테마 토큰 accent 를 그대로 쓴다.

  주의: 32bpp DIB 를 손으로 채우지 않는다 — 그러면 <b>사각형 말고는 그릴 수 없다</b>
    (1px 테두리 하나에 사각형 넷을 겹쳐야 하고, 둥근 모서리나 글자는 선택지에도 없다).
    표면은 TGhostWindow 가 premultiplied 로 보장한다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §2·§3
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
  ///   드래그 도킹 중 프리뷰 + 다이아몬드를 그리는 레이어드 오버레이 창.
  /// </summary>
  TDockGuides = class(TComponent)
  private
    FGhost: TGhostWindow;

    FHostRect: TRect;      // 오버레이가 덮는 스크린 사각형
    FPreview: TRect;       // 프리뷰(스크린 좌표, 빈 사각형이면 미표시)
    FAllowed: TDockAreas;   // 그릴 방향 집합(허용되지 않은 칸은 그리지 않는다)
    FArea: TDockArea;    // 현재 판정 방향(다이아몬드 강조용)
    FZoneRect: TRect;      // 다이아몬드를 놓을 기준 존(스크린 좌표)
    FVisible: Boolean;
    FPPI: Integer;         // 오버레이가 뜬 모니터의 배율
    /// <summary>고스트 표면을 현재 상태(프리뷰+다이아몬드)로 다시 그린다.</summary>
    procedure Redraw;
    /// <summary>다이아몬드 표적 한 칸을 그린다. AActive 면 강조.</summary>
    procedure DrawDiamondCell(AD2D: TD2DCanvas; const ARect: TRect;
      AAccent: TColor; AActive: Boolean);
    /// <summary>다이아몬드 한 칸의 화면 좌표 — <b>그리기와 맞히기가 같이 쓴다</b>.</summary>
    function  CellRect(AArea: TDockArea): TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>드래그 세션을 시작한다 — 오버레이를 호스트 스크린 영역에 띄운다.</summary>
    /// <param name="AHostScreenRect">도크 호스트의 스크린 사각형(오버레이가 이 위를 덮는다).</param>
    procedure BeginSession(const AHostScreenRect: TRect);
    /// <summary>
    ///   기준 존·프리뷰·현재 방향을 갱신한다.
    /// </summary>
    /// <param name="AZoneScreenRect">기준 존(화면 좌표). 비우면 다이아몬드를 지운다.</param>
    /// <param name="APreviewScreenRect">붙었을 때의 자리(화면 좌표). 비우면 프리뷰 없음.</param>
    /// <param name="AArea">현재 커서가 가리키는 방향(강조 표시용).</param>
    /// <param name="AAllowed">
    ///   <b>그릴 방향 집합</b>. 여기 없는 방향은 다이아몬드에 아예 나오지 않는다 —
    ///   "보이는데 안 붙는" 상태를 만들지 않기 위해서다.
    /// </param>
    procedure Update(const AZoneScreenRect, APreviewScreenRect: TRect; AArea: TDockArea;
      AAllowed: TDockAreas);
    /// <summary>드래그 세션을 끝낸다 — 오버레이를 숨긴다.</summary>
    procedure EndSession;
    /// <summary>오버레이를 z-order 최상단으로 올린다(플로팅 창이 가리지 않게).</summary>
    procedure BringToFront;

    /// <summary>커서가 <b>다이아몬드 칸 위</b>면 그 방향을, 아니면 <c>daNone</c>.</summary>
    /// <param name="AScreenPos">커서 화면 좌표.</param>
    /// <remarks>
    ///   주의: 칸을 <b>가리켜서 고르는</b> 길이다. 이것이 없으면 방향은 커서가 존의 어느 변에
    ///   가까운지로만 정해지는데, 다이아몬드는 존 한가운데 있으므로 <b>칸을 눌러도
    ///   가운데만 잡힌다</b>. 허용되지 않아 그리지 않은 칸은 맞히지 않는다.
    /// </remarks>
    function  AreaAt(const AScreenPos: TPoint): TDockArea;

    /// <summary>세션 진행 중인지.</summary>
    property Active: Boolean read FVisible;
  end;

const
  /// <summary>프리뷰 채움 알파(0~255).</summary>
  DOCK_PREVIEW_ALPHA = 70;
  /// <summary>프리뷰/다이아몬드 테두리 알파.</summary>
  DOCK_GUIDE_BORDER_ALPHA = 220;
  /// <summary>다이아몬드 비활성 칸의 채움 알파.</summary>
  DOCK_CELL_IDLE_ALPHA = 60;
  /// <summary>프리뷰 테두리 두께(96DPI 논리값).</summary>
  DOCK_PREVIEW_BORDER_W = 2;
  /// <summary>다이아몬드 한 칸 크기(96DPI 논리값).</summary>
  DOCK_DIAMOND_CELL = 34;
  /// <summary>다이아몬드 칸 사이 간격(96DPI 논리값).</summary>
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
