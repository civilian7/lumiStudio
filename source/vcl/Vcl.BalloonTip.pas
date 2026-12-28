unit Vcl.BalloonTip;

// TBalloonTip — D2D + per-pixel 투명(레이어드 윈도우) 말풍선 팝업.
// 컨트롤 아래에 둥근 본문 + 위쪽 변 중앙에 컨트롤을 가리키는 삼각형 꼭지점을
// 그린다. 순수 D2D 렌더(GDI 그리기 없음).
//
// 주의: 창은 <이 유닛이> 만든다 — WM_TIMER 로 스스로 닫히므로 자기 WndProc 이 필요하다.
//   표면과 합성(DIBSection · 메모리 DC · UpdateLayeredWindow)은 TGhostWindow.CreateFor 가 맡는다.
//
// 필수 입력 경고 등 비침습 안내용 공용 유닛.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Color,
  Vcl.GhostWindow,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>말풍선 배치 방향. bpAuto 는 화면 하단 여백을 보고 bpBelow/bpAbove 중 선택합니다.</summary>
  TBalloonPlacement = (
    bpBelow,
    bpAbove,
    bpAuto
  );

  /// <summary>
  ///   TBalloonTip 의 외형 스타일 구조체. 색·반경·꼭지점 크기·폰트 등을 한 곳에서 관리합니다.
  ///   clNone 필드는 런타임에 테마 토큰으로 폴백됩니다.
  /// </summary>
  TBalloonStyle = record
    /// <summary>본문 모서리 반경(픽셀).</summary>
    CornerRadius: Integer;
    /// <summary>꼭지점 높이(픽셀). 밑변은 높이의 약 2.25배로 비례 계산됩니다.</summary>
    ArrowSize: Integer;
    /// <summary>본문 좌우 안쪽 여백(픽셀). 0 이하면 기본값 16.</summary>
    PadX: Integer;
    /// <summary>본문 상하 안쪽 여백(픽셀). 0 이하면 기본값 10.</summary>
    /// <remarks>
    ///   주의: <b>안내 문장과 값 한 조각은 필요한 여백이 다르다.</b> 슬라이더의 「31%」처럼
    ///   짧은 값에 10px 을 위아래로 주면 <b>상자가 글자보다 훨씬 커</b> 둔해 보인다
    ///   그런 자리는 3~4 로 낮춘다.
    /// </remarks>
    PadY: Integer;
    /// <summary>말풍선 배치 방향.</summary>
    Placement: TBalloonPlacement;
    /// <summary>본문 배경색. clNone 이면 Theme('required.border') 폴백.</summary>
    BackColor: TColor;
    /// <summary>테두리·꼭지점 빗변색. clNone 이면 Theme('required.border') 폴백.</summary>
    BorderColor: TColor;
    /// <summary>본문 배경 투명도(0.0~1.0).</summary>
    BackAlpha: Single;
    /// <summary>테두리 투명도(0.0~1.0).</summary>
    BorderAlpha: Single;
    /// <summary>텍스트 폰트 이름. 빈 문자열이면 SLang('system.font') 폴백.</summary>
    FontName: string;
    /// <summary>텍스트 폰트 크기(포인트).</summary>
    FontSize: Integer;
    /// <summary>텍스트 색. clNone 이면 흰색($FFFFFF) 폴백.</summary>
    FontColor: TColor;
    /// <summary>텍스트 폰트 스타일.</summary>
    FontStyle: TFontStyles;
  end;

/// <summary>
///   말풍선 기본 스타일을 반환합니다. 색은 clNone(테마 폴백)으로 두어
///   테두리·본문이 같은 색(required.border)으로 일치하고 본문만 반투명합니다.
/// </summary>
function DefaultBalloonStyle: TBalloonStyle;

type
  /// <summary>
  ///   D2D 레이어드 말풍선 팝업. 포커스를 받지 않는(WS_EX_NOACTIVATE) 비활성 윈도우로,
  ///   per-pixel 투명을 사용해 부드러운(AA) 모서리와 반투명 배경을 표현합니다.
  ///   Style 프로퍼티로 색·반경·꼭지점·폰트·배치 방향을 제어합니다.
  /// </summary>
  TBalloonTip = class
  strict private
    class var FClassRegistered: Boolean;

    class procedure EnsureClass;
    class function  WndProcStatic(AWnd: HWND; AMsg: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall; static;
  private
    FGhost: TGhostWindow;
    FHandle: HWND;
    FStyle: TBalloonStyle;
    FText: string;
    FVisible: Boolean;

    procedure HandleTimer;
    function  MeasureText(const AText: string; out AWidth, AHeight: Integer): Boolean;
    procedure RenderAndUpdate(const AText: string; const AWinTopLeft: TPoint; AWidth, AHeight: Integer; AArrowBelow: Boolean);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>말풍선을 숨깁니다(윈도우는 파괴하지 않고 SW_HIDE).</summary>
    procedure Hide;
    /// <summary>
    ///   말풍선을 표시합니다. Style.Placement 에 따라 앵커 아래(bpBelow) 또는
    ///   위(bpAbove)에 배치되며 꼭지점이 앵커를 가리킵니다.
    /// </summary>
    /// <param name="AAnchorScreenRect">앵커 컨트롤의 스크린 좌표 사각형.</param>
    /// <param name="AText">표시할 텍스트(빈 문자열이면 아무 동작 안 함).</param>
    /// <param name="ADurationMs">자동으로 사라질 때까지의 시간(밀리초). 0 이하면 자동 닫힘 없음.</param>
    procedure Show(const AAnchorScreenRect: TRect; const AText: string; ADurationMs: Integer = 1800);

    /// <summary>말풍선 외형 스타일. 기본값은 DefaultBalloonStyle 입니다.</summary>
    property Style: TBalloonStyle read FStyle write FStyle;
    /// <summary>마지막에 보인 글.</summary>
    property Text: string read FText;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.D2D1,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  BALLOON_CLASS = 'TBalloonTipWindow';
  TIMER_AUTOCLOSE = 1;  // 자동 닫힘 타이머 ID

  PAD_X = 16;           // 본문 좌우 안쪽 여백
  PAD_Y = 10;           // 본문 상하 안쪽 여백
  GAP   = 2;            // 앵커와 꼭지점 끝 사이 간격

function DefaultBalloonStyle: TBalloonStyle;
begin
  Result.CornerRadius := 7;
  Result.ArrowSize    := 8;
  Result.PadX         := PAD_X;
  Result.PadY         := PAD_Y;
  Result.Placement    := bpBelow;
  Result.BackColor    := clNone;   // → Theme('required.border')
  Result.BorderColor  := clNone;   // → Theme('required.border')
  Result.BackAlpha    := 0.90;
  Result.BorderAlpha  := 1.0;
  Result.FontName     := '';       // → SLang('system.font')
  Result.FontSize     := 10;
  Result.FontColor    := clNone;   // → 흰색
  Result.FontStyle    := [];
end;

{$REGION 'TBalloonTip'}

class function TBalloonTip.WndProcStatic(AWnd: HWND; AMsg: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
var
  LSelf: TBalloonTip;
begin
  if AMsg = WM_TIMER then
  begin
    LSelf := TBalloonTip(GetWindowLongPtr(AWnd, GWLP_USERDATA));
    if (LSelf <> nil) and (AWParam = TIMER_AUTOCLOSE) then
    begin
      LSelf.HandleTimer;
      Result := 0;
      Exit;
    end;
  end;

  Result := DefWindowProc(AWnd, AMsg, AWParam, ALParam);
end;

class procedure TBalloonTip.EnsureClass;
var
  LWndClass: TWndClass;
begin
  if FClassRegistered then
  begin
    Exit;
  end;

  FillChar(LWndClass, SizeOf(LWndClass), 0);
  LWndClass.lpfnWndProc   := @TBalloonTip.WndProcStatic;
  LWndClass.hInstance     := ProgramInstance;
  LWndClass.lpszClassName := BALLOON_CLASS;
  LWndClass.hCursor       := LoadCursor(0, IDC_ARROW);
  RegisterClass(LWndClass);
  FClassRegistered := True;
end;

constructor TBalloonTip.Create;
begin
  inherited Create;

  FStyle := DefaultBalloonStyle;
  EnsureClass;
  { 포커스를 절대 받지 않는 레이어드/최상위/클릭통과 팝업 }
  FHandle := CreateWindowEx(
    WS_EX_LAYERED or WS_EX_TOPMOST or WS_EX_NOACTIVATE or WS_EX_TRANSPARENT or WS_EX_TOOLWINDOW,
    BALLOON_CLASS, '',
    WS_POPUP,
    0, 0, 0, 0,
    0, 0, ProgramInstance, nil);

  if FHandle <> 0 then
  begin
    SetWindowLongPtr(FHandle, GWLP_USERDATA, NativeInt(Self));
  end;
end;

destructor TBalloonTip.Destroy;
begin
  { 주의: 고스트를 먼저 놓는다 — 창을 빌려 쓰고 있으므로(CreateFor) 창이 사라진 뒤에
    표면을 되돌리려 하면 이미 없는 핸들을 만진다. }
  FreeAndNil(FGhost);

  if FHandle <> 0 then
  begin
    KillTimer(FHandle, TIMER_AUTOCLOSE);
    DestroyWindow(FHandle);
    FHandle := 0;
  end;

  inherited;
end;

procedure TBalloonTip.HandleTimer;
begin
  KillTimer(FHandle, TIMER_AUTOCLOSE);
  Hide;
end;

function TBalloonTip.MeasureText(const AText: string; out AWidth, AHeight: Integer): Boolean;
var
  LCanvas: TD2DCanvas;
  LMemDC: HDC;
  LBmp: HBITMAP;
  LOld: HGDIOBJ;
  LBI: TBitmapInfo;
  LBits: Pointer;
  LScreenDC: HDC;
  LFontName: string;
  LFontSize: Single;
begin
  Result  := False;
  AWidth  := 0;
  AHeight := 0;

  { 폰트 설정 폴백 처리 }
  if FStyle.FontName = '' then
    LFontName := SLang('system.font')
  else
    LFontName := FStyle.FontName;

  LFontSize := FStyle.FontSize;

  { 측정용 1x1 임시 메모리 DC — BeginDraw 가 유효 DC 를 요구하므로 작은 비트맵 하나 만든다 }
  LScreenDC := GetDC(0);
  if LScreenDC = 0 then
  begin
    Exit;
  end;

  try
    LMemDC := CreateCompatibleDC(LScreenDC);
  finally
    ReleaseDC(0, LScreenDC);
  end;

  if LMemDC = 0 then
  begin
    Exit;
  end;

  try
    FillChar(LBI, SizeOf(LBI), 0);
    LBI.bmiHeader.biSize        := SizeOf(TBitmapInfoHeader);
    LBI.bmiHeader.biWidth       := 1;
    LBI.bmiHeader.biHeight      := -1;  // top-down
    LBI.bmiHeader.biPlanes      := 1;
    LBI.bmiHeader.biBitCount    := 32;
    LBI.bmiHeader.biCompression := BI_RGB;
    LBmp := CreateDIBSection(LMemDC, LBI, DIB_RGB_COLORS, LBits, 0, 0);
    if LBmp = 0 then
    begin
      Exit;
    end;

    LOld := SelectObject(LMemDC, LBmp);
    try
      LCanvas := TD2DCanvas.Create;
      { 주의: 배율을 줄 원천이 없다 — 여기는 컨트롤이 아니다. 캔버스 기본값(주 모니터 배율)을
        그대로 쓴다. 여러 모니터가 서로 다른 배율일 때만 재는 쪽과 어긋난다. }
      try
        if not LCanvas.BeginDraw(LMemDC, Rect(0, 0, 1, 1)) then
        begin
          Exit;
        end;

        LCanvas.SetFont(LFontName, LFontSize);
        AWidth  := LCanvas.TextWidth(AText);
        AHeight := LCanvas.TextHeight(AText);
        LCanvas.EndDraw;
        Result := (AWidth > 0) and (AHeight > 0);
      finally
        LCanvas.Free;
      end;
    finally
      SelectObject(LMemDC, LOld);
      DeleteObject(LBmp);
    end;
  finally
    DeleteDC(LMemDC);
  end;
end;

procedure TBalloonTip.RenderAndUpdate(const AText: string; const AWinTopLeft: TPoint; AWidth, AHeight: Integer; AArrowBelow: Boolean);
var
  { 주의: Render 의 익명 메서드가 캡처한다 — 인라인 변수를 캡처하면 컴파일되지 않는다. }
  LArrowH: Integer;
  LBg: TColor;
  LBorder: TColor;
  LCorner: Integer;
  LFg: TColor;
  LFontName: string;
begin
  LArrowH := FStyle.ArrowSize;
  LCorner := FStyle.CornerRadius;

  { 색 폴백 처리 — 타입 단위 캐스케이드 조회(Vcl.Glyphs 와 동일 관용구). Show 마다 1회만
    호출되므로(항목 루프 아님) 부담이 없다. Style 프로퍼티(사용자 지정)가 최우선이고,
    미지정(clNone)일 때만 캐스케이드 → 기존 리터럴 순으로 폴백한다. }
  var LBalloonStyle := TStyleManager.Instance.Resolve(TBalloonTip, '', ssNormal, nil, 0, '');

  if FStyle.BackColor = clNone then
    ResolveStyleColor(LBalloonStyle.Bg, Theme('required.border'), LBg)
  else
    LBg := FStyle.BackColor;

  if FStyle.BorderColor = clNone then
    ResolveStyleColor(LBalloonStyle.BorderColor, Theme('required.border'), LBorder)
  else
    LBorder := FStyle.BorderColor;

  if FStyle.FontColor = clNone then
    LFg := TColor($FFFFFF)
  else
    LFg := FStyle.FontColor;

  if FStyle.FontName = '' then
    LFontName := SLang('system.font')
  else
    LFontName := FStyle.FontName;

  if FHandle = 0 then
  begin
    Exit;
  end;

  if not Assigned(FGhost) then
  begin
    { 주의: 창은 <우리 것>이다 — WM_TIMER 로 스스로 닫히므로 자기 WndProc 이 필요하다.
      그래서 창을 넘기지 않고 <그리기만> 고스트에 맡긴다(AttachTo). }
    FGhost := TGhostWindow.AttachTo(FHandle);
  end;

  FGhost.Render(AWidth, AHeight,
    procedure(AD2D: TD2DCanvas)
    var
      LBodyRect: TRect;
      LP1: TPoint;
      LP2: TPoint;
      LP3: TPoint;
      LSeam: Integer;
    begin
      var LCenterX := AWidth div 2;

      if AArrowBelow then
      begin
        { bpBelow: 꼭지점이 윈도우 위쪽(앵커 방향), 본문이 아래 }
        LBodyRect := Rect(0, LArrowH, AWidth, AHeight);
        LP1 := Point(LCenterX, 0);                               // 꼭지점 끝(앵커 방향, 위)
        LP2 := Point(LCenterX - LArrowH * 9 div 8, LArrowH);     // 좌측 밑변
        LP3 := Point(LCenterX + LArrowH * 9 div 8, LArrowH);     // 우측 밑변
        LSeam := 1;      { 본문이 아래 → 안쪽은 +y }
      end
      else
      begin
        { bpAbove: 꼭지점이 윈도우 아래쪽(앵커 방향), 본문이 위 }
        LBodyRect := Rect(0, 0, AWidth, AHeight - LArrowH);
        LP1 := Point(LCenterX, AHeight);                                // 꼭지점 끝(앵커 방향, 아래)
        LP2 := Point(LCenterX - LArrowH * 9 div 8, AHeight - LArrowH);  // 좌측 밑변
        LP3 := Point(LCenterX + LArrowH * 9 div 8, AHeight - LArrowH);  // 우측 밑변
        LSeam := -1;     { 본문이 위 → 안쪽은 -y }
      end;

      { 배경 — 본문만 }
      AD2D.FillRoundRect(LBodyRect, LCorner, LBg, FStyle.BackAlpha);

      { 테두리 — 본문 외곽선 }
      AD2D.DrawRoundRectOutline(LBodyRect, LCorner, LBorder, FStyle.BorderAlpha, STROKE_THIN);

      { 주의: <b>꼭지점은 외곽선 <u>뒤에</u> 채운다.</b> 먼저 채우면 본문 외곽선이 꼭지점
        밑변을 <b>가로질러</b> 그려져, 말풍선이 아니라 <b>사각형과 삼각형이 따로</b>
        놓인 것처럼 보인다.
        주의: 밑변을 본문 <b>안쪽으로 1px</b> 밀어 그 선을 덮는다. }
      AD2D.FillTriangle(LP1,
        Point(LP2.X, LP2.Y + LSeam), Point(LP3.X, LP3.Y + LSeam),
        LBg, FStyle.BackAlpha);

      { 꼭지점 두 빗변(밑변은 본문과 이어지므로 그리지 않는다) }
      AD2D.DrawLine(LP2.X, LP2.Y, LP1.X, LP1.Y, LBorder, FStyle.BorderAlpha, STROKE_THIN);
      AD2D.DrawLine(LP1.X, LP1.Y, LP3.X, LP3.Y, LBorder, FStyle.BorderAlpha, STROKE_THIN);

      { 텍스트 — 본문 영역 중앙 정렬(가로/세로) }
      AD2D.SetFont(LFontName, FStyle.FontSize);
      AD2D.DrawTextRect(LBodyRect, AText, taCenter, LFg, 1.0, 0, False);
    end);

  FGhost.MoveTo(AWinTopLeft);
end;


procedure TBalloonTip.Show(const AAnchorScreenRect: TRect; const AText: string; ADurationMs: Integer);
var
  LTextW: Integer;
  LTextH: Integer;
  LWinW: Integer;
  LWinH: Integer;
  LAnchorCX: Integer;
  LWinLeft: Integer;
  LWinTop: Integer;
  LArrowH: Integer;
  LArrowBelow: Boolean;
  LScreenH: Integer;
begin
  if (FHandle = 0) or (AText = '') then
  begin
    Exit;
  end;

  if not MeasureText(AText, LTextW, LTextH) then
  begin
    Exit;
  end;

  LArrowH := FStyle.ArrowSize;

  { 말풍선 전체 크기 = 본문(텍스트 + 패딩) + 꼭지점 높이 }
  { 주의: 0 이하는 <b>안 준 것</b>으로 보고 기본값을 쓴다 — <c>Default(TBalloonStyle)</c> 로
    만든 스타일이 여백 0 이 되어 글자가 테두리에 붙는 일을 막는다. }
  var LPadX := FStyle.PadX;
  if LPadX <= 0 then
  begin
    LPadX := PAD_X;
  end;

  var LPadY := FStyle.PadY;
  if LPadY <= 0 then
  begin
    LPadY := PAD_Y;
  end;

  LWinW := LTextW + LPadX * 2;
  LWinH := LTextH + LPadY * 2 + LArrowH;

  LAnchorCX := (AAnchorScreenRect.Left + AAnchorScreenRect.Right) div 2;
  LWinLeft  := LAnchorCX - LWinW div 2;

  { Placement 에 따라 배치 방향 결정 }
  case FStyle.Placement of
    bpBelow:
    begin
      LArrowBelow := True;
    end;
    bpAbove:
    begin
      LArrowBelow := False;
    end;
  else
    { bpAuto: 앵커 아래에 말풍선이 들어갈 공간이 있으면 bpBelow, 아니면 bpAbove }
    LScreenH := GetSystemMetrics(SM_CYSCREEN);
    if AAnchorScreenRect.Bottom + GAP + LWinH <= LScreenH then
      LArrowBelow := True
    else
      LArrowBelow := False;
  end;

  if LArrowBelow then
  begin
    { 꼭지점이 위(앵커 하단 방향), 본문이 앵커 아래 }
    LWinTop := AAnchorScreenRect.Bottom + GAP;
  end
  else
  begin
    { 꼭지점이 아래(앵커 상단 방향), 본문이 앵커 위 }
    LWinTop := AAnchorScreenRect.Top - GAP - LWinH;
  end;

  FText := AText;
  RenderAndUpdate(AText, Point(LWinLeft, LWinTop), LWinW, LWinH, LArrowBelow);

  if not FVisible then
  begin
    ShowWindow(FHandle, SW_SHOWNOACTIVATE);
    FVisible := True;
  end;

  KillTimer(FHandle, TIMER_AUTOCLOSE);
  if ADurationMs > 0 then
  begin
    SetTimer(FHandle, TIMER_AUTOCLOSE, ADurationMs, nil);
  end;
end;

procedure TBalloonTip.Hide;
begin
  if (FHandle <> 0) and FVisible then
  begin
    KillTimer(FHandle, TIMER_AUTOCLOSE);
    ShowWindow(FHandle, SW_HIDE);
    FVisible := False;
  end;
end;

{$ENDREGION}

end.
