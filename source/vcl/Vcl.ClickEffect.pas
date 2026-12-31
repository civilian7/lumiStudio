/// <summary>
///   Click visual effect for screen recording. Shows a ripple animation in a transparent overlay window.
/// </summary>
unit Vcl.ClickEffect;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinForms,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Transparent overlay that shows the click ripple effect on screen
  /// </summary>
  TClickOverlay = class
  private
    class var FInstance: TClickOverlay;
  private
    FGhost: TGhostWindow;
    FTimer: UINT_PTR;
    FClickX: Integer;
    FClickY: Integer;
    FFrame: Integer;
    FMaxFrames: Integer;
    FPPI: Integer;
    FRippleColor: TColor;
    FRippleMaxRadius: Integer;

    procedure DestroyOverlay;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Advances the ripple animation by one frame and hides the overlay when done.</summary>
    procedure UpdateOverlay;
    /// <summary>Plays the ripple animation from the start, centered on the given screen coordinates, at the scale of
/// that monitor.</summary>
    /// <remarks>Warning: the timer updates only the shared overlay obtained through Instance, so the animation of an
    /// object you create yourself does not advance automatically.</remarks>
    procedure ShowRipple(AScreenX, AScreenY: Integer);

    /// <summary>Sets the ring color used to draw the ripple.</summary>
    property RippleColor: TColor read FRippleColor write FRippleColor;
    /// <summary>Sets the maximum radius of the ripple ring in pixels at 96 DPI.</summary>
    property RippleMaxRadius: Integer read FRippleMaxRadius write FRippleMaxRadius;

    /// <summary>Creates the shared overlay if there is none and returns the instance.</summary>
    class function Instance: TClickOverlay;
    /// <summary>Frees the shared overlay and stops the running animation timer.</summary>
    class procedure ReleaseInstance;
  end;

/// <summary>
///   Moves the mouse smoothly to screen coordinates.
/// </summary>
procedure SmoothMoveMouse(AFromX, AFromY, AToX, AToY: Integer; ADurationMs: Integer = 300);

/// <summary>
///   Simulates a mouse click at screen coordinates (with the ripple effect).
/// </summary>
procedure SimulateClick(AScreenX, AScreenY: Integer; AWithRipple: Boolean = True);

implementation

const
  ANIM_INTERVAL = 16;
  DEFAULT_MAX_FRAMES = 20;
  DEFAULT_RIPPLE_RADIUS = 30;
  OVERLAY_SIZE = 80;
  /// <summary>파문 고리의 두께(px).</summary>
  RIPPLE_THICKNESS = 3;

procedure TimerCallback(AWnd: HWND; AMsg: UINT; AIdEvent: UINT_PTR; ATick: DWORD); stdcall;
begin
  if TClickOverlay.FInstance <> nil then
    TClickOverlay.FInstance.UpdateOverlay;
end;

{$REGION 'TClickOverlay'}

class function TClickOverlay.Instance: TClickOverlay;
begin
  if FInstance = nil then
    FInstance := TClickOverlay.Create;

  Result := FInstance;
end;

class procedure TClickOverlay.ReleaseInstance;
begin
  FreeAndNil(FInstance);
end;

constructor TClickOverlay.Create;
begin
  inherited Create;

  FMaxFrames := DEFAULT_MAX_FRAMES;
  FRippleColor := $0066CCFF;
  FRippleMaxRadius := DEFAULT_RIPPLE_RADIUS;
  FFrame := -1;
  FPPI := 96;
end;

destructor TClickOverlay.Destroy;
begin
  DestroyOverlay;
  if FInstance = Self then
    FInstance := nil;

  inherited;
end;

procedure TClickOverlay.DestroyOverlay;
begin
  if FTimer <> 0 then
  begin
    KillTimer(0, FTimer);
    FTimer := 0;
  end;

  FreeAndNil(FGhost);
end;

procedure TClickOverlay.ShowRipple(AScreenX, AScreenY: Integer);
begin
  FClickX := AScreenX;
  FClickY := AScreenY;
  FFrame := 0;

  { 주의: 오버레이는 어느 창에도 매이지 않으므로 컨트롤의 CurrentPPI 가 없다 — 클릭한 자리의
    모니터 배율을 따른다. 안 그러면 고배율 모니터에서 파문이 작게 보인다. }
  var LMonitor := Screen.MonitorFromPoint(Point(AScreenX, AScreenY));
  FPPI := 96;
  if Assigned(LMonitor) and (LMonitor.PixelsPerInch > 0) then
  begin
    FPPI := LMonitor.PixelsPerInch;
  end;

  if not Assigned(FGhost) then
  begin
    { 소유 창이 없다 — 화면 전역 오버레이라 어느 창에도 매이지 않는다. }
    FGhost := TGhostWindow.Create(0);
  end;

  UpdateOverlay;
  FGhost.Show;

  { 주의: 타이머를 창 없이 건다(hWnd=0) — 고스트가 제 창을 들고 있으므로 타이머용 폼이
    필요 없다.
    주의: hWnd=0 으로 걸면 SetTimer 가 <b>새 ID 를 돌려주므로</b> KillTimer 에 그 값을
    넘겨야 한다(상수 TIMER_ID 가 아니다). }
  if FTimer = 0 then
  begin
    FTimer := SetTimer(0, 0, ANIM_INTERVAL, @TimerCallback);
  end;
end;

procedure TClickOverlay.UpdateOverlay;
var
  { 주의: Render 의 익명 메서드가 캡처한다 — 인라인 변수를 캡처하면 컴파일되지 않는다. }
  LAlpha: Single;
  LColor: TColor;
  LRadius: Single;
  LSize: Integer;
  LThickness: Single;
begin
  if not Assigned(FGhost) or (FFrame < 0) then
  begin
    Exit;
  end;

  var LProgress := FFrame / FMaxFrames;
  { 크기·반경·두께는 96DPI 논리값이다. }
  LSize := MulDiv(OVERLAY_SIZE, FPPI, 96);
  LThickness := RIPPLE_THICKNESS * FPPI / 96;
  LRadius := FRippleMaxRadius * FPPI / 96 * LProgress;
  LAlpha := 1.0 - LProgress;
  LColor := FRippleColor;

  { 주의: 6,400 픽셀을 프레임마다 손으로 칠하던 것이 원 하나가 됐다 — 게다가 D2D 는
    가장자리를 안티에일리어싱하므로 고리가 계단으로 보이지 않는다. }
  FGhost.Render(LSize, LSize,
    procedure(AD2D: TD2DCanvas)
    begin
      if LRadius >= 1 then
      begin
        AD2D.DrawEllipse(
          Rect(Round(LSize / 2 - LRadius), Round(LSize / 2 - LRadius),
            Round(LSize / 2 + LRadius), Round(LSize / 2 + LRadius)),
          LColor, LAlpha, LThickness);
      end;
    end);

  FGhost.MoveTo(Point(FClickX - LSize div 2, FClickY - LSize div 2));

  Inc(FFrame);
  if FFrame > FMaxFrames then
  begin
    if FTimer <> 0 then
    begin
      KillTimer(0, FTimer);
      FTimer := 0;
    end;

    FGhost.Hide;
    FFrame := -1;
  end;
end;

{ Helper procedures }

procedure SmoothMoveMouse(AFromX, AFromY, AToX, AToY: Integer; ADurationMs: Integer);
var
  LSteps, LX, LY: Integer;
begin
  LSteps := ADurationMs div 10;
  if LSteps < 5 then
    LSteps := 5;

  if LSteps > 60 then
    LSteps := 60;

  for var I := 1 to LSteps do
  begin
    LX := AFromX + Round((AToX - AFromX) * I / LSteps);
    LY := AFromY + Round((AToY - AFromY) * I / LSteps);
    SetCursorPos(LX, LY);
    Sleep(ADurationMs div LSteps);
  end;
end;

procedure SimulateClick(AScreenX, AScreenY: Integer; AWithRipple: Boolean);
var
  LInput: array[0..1] of TInput;
begin
  SetCursorPos(AScreenX, AScreenY);

  FillChar(LInput, SizeOf(LInput), 0);
  LInput[0].Itype := INPUT_MOUSE;
  LInput[0].mi.dwFlags := MOUSEEVENTF_LEFTDOWN;
  LInput[1].Itype := INPUT_MOUSE;
  LInput[1].mi.dwFlags := MOUSEEVENTF_LEFTUP;
  SendInput(2, LInput[0], SizeOf(TInput));

  if AWithRipple then
    TClickOverlay.Instance.ShowRipple(AScreenX, AScreenY);
end;

{$ENDREGION}

initialization

finalization
  { 싱글톤 오버레이를 유닛 종료 시 해제 — 안 하면 프로세스 종료까지 누수(폼/비트맵/타이머 포함). }
  TClickOverlay.ReleaseInstance;

end.
