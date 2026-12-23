/// <summary>
///   D2D 물결 진행바 — 채워진 부분의 경계가 사인파로 출렁이는 진행 표시 컨트롤.
/// </summary>
/// <remarks>
///   막대·캡슐·분절·링은 <c>TProgressBar</c>(<c>Vcl.RangeControls</c>)에 있다. 파형 전용
///   프로퍼티가 10여 개라 그쪽 <c>Kind</c> 에 얹으면 다른 모양에서 전부 죽은 프로퍼티가
///   되므로 별도 컨트롤로 둔다.
/// </remarks>
unit Vcl.WaveProgressBar;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,   { TFontStyle — Font.Style 를 읽는 인라인이 이것 없이는 확장되지 않는다 }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Canvas,        { TColorArgb — 파형 채움은 알파를 직접 주므로 TColor 로는 부족하다 }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.UIAutomation;
{$ENDREGION}

type
  /// <summary>물결이 차오르는 방향.</summary>
  TWaveDirection = (
    /// <summary>아래에서 위로(기본). 물이 차오르는 모양.</summary>
    wdBottomToTop,
    /// <summary>위에서 아래로. 빠져나가는 모양.</summary>
    wdTopToBottom,
    /// <summary>왼쪽에서 오른쪽으로. 파형은 세로로 흐른다.</summary>
    wdLeftToRight,
    /// <summary>오른쪽에서 왼쪽으로. 파형은 세로로 흐른다.</summary>
    wdRightToLeft
  );

  /// <summary>
  ///   D2D 물결 진행바. 진행분을 사인파 경계로 채우고, 위상이 다른 파형 두 겹을 겹쳐
  ///   출렁이게 합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="Animated"/> 가 켜져 있는 동안만 16ms 타이머가 돕니다. 정지 화면이
  ///   필요하면 <see cref="Stop"/> 을 부르세요 — 파형은 그대로 남고 타이머만 멈춥니다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TWaveProgressBar = class(TCustomControl, IAccessibleControl)
  private
    FAmplitude: Integer;
    FAnimated: Boolean;
    FBackColor: TColor;
    FBorderColor: TColor;
    FBorderWidth: Integer;
    FCornerRadius: Integer;
    FDirection: TWaveDirection;
    FFrequency: Single;
    FMax: Integer;
    FMin: Integer;
    { 0..1 을 한 주기로 도는 앞 파형의 현재 위상. 뒤 파형은 여기서 파생한다. }
    FPhase: Single;
    FPosition: Integer;
    FSampleStep: Integer;
    FShowText: Boolean;
    FSpeed: Integer;
    FTextColor: TColor;
    FWaveAlpha: Byte;
    FWaveAlpha2: Byte;
    FWaveColor: TColor;
    FWaveColor2: TColor;
    FWavePhase2: Single;

    const TIMER_ID = 1;
    const FRAME_INTERVAL = 16;   // 약 60fps

    /// <summary>파형 경계를 훑어 채움 다각형 하나를 그린다.</summary>
    procedure DrawWave(const ARect: TRect; AFraction, APhase: Single; const AColor: TColorArgb);
    function  Fraction: Single;
    function  PercentText: string;
    /// <summary>파형이 흐르는 축의 좌표 <paramref name="AT"/> 에서 경계가 밀리는 양(px).</summary>
    function  WaveOffset(AT, ALength, AAmplitude, APhase: Single): Single;
    /// <summary>파형·배경·테두리·글자 색을 프로퍼티 → 스타일 → 테마 순으로 정한다.</summary>
    procedure ResolveColors(out ABack, ABorder, AWave, AWave2, AText: TColor);
    procedure SetAmplitude(AValue: Integer);
    procedure SetAnimated(AValue: Boolean);
    procedure SetBackColor(AValue: TColor);
    procedure SetBorderColor(AValue: TColor);
    procedure SetBorderWidth(AValue: Integer);
    procedure SetCornerRadius(AValue: Integer);
    procedure SetDirection(AValue: TWaveDirection);
    procedure SetFrequency(AValue: Single);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetSampleStep(AValue: Integer);
    procedure SetShowText(AValue: Boolean);
    procedure SetSpeed(AValue: Integer);
    procedure SetTextColor(AValue: TColor);
    procedure SetWaveAlpha(AValue: Byte);
    procedure SetWaveAlpha2(AValue: Byte);
    procedure SetWaveColor(AValue: TColor);
    procedure SetWaveColor2(AValue: TColor);
    procedure SetWavePhase2(AValue: Single);
    procedure UpdateWaveTimer;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    function  IsFrequencyStored: Boolean;
    function  IsWavePhase2Stored: Boolean;
  protected
    procedure CMShowingChanged(var AMsg: TMessage); message CM_SHOWINGCHANGED;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    /// <summary>.dfm 로드가 끝난 뒤 Min/Max/Position 을 한 번에 맞춘다.</summary>
    /// <remarks>
    ///   주의: <b>로드 중에는 서로 자르지 않는다.</b> 세터가 곧바로 클램프하면 스트리밍
    ///   순서에 값이 좌우된다 — 생성자 기본이 0..100 인데 <c>Max=300</c> 이 <c>Min=200</c>
    ///   보다 먼저(또는 나중에) 오느냐에 따라 한쪽이 조용히 100 이나 0 으로 눌린다.
    ///   컴파일러도 디자이너도 잡지 못하고, 폼을 열어 보면 <b>값이 저장한 것과 다르다</b>.
    /// </remarks>
    procedure Loaded; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>파형 애니메이션을 시작합니다(<c>Animated := True</c> 와 같습니다).</summary>
    procedure Start;
    /// <summary>
    ///   파형 애니메이션을 멈춥니다. 파형은 멈춘 자리에 그대로 남고 타이머만 정지합니다.
    /// </summary>
    procedure Stop;
    /// <summary>
    ///   진행 값을 <see cref="Min"/> 으로 되돌리고 파형 위상을 0 으로 초기화합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 애니메이션 상태(<see cref="Animated"/>)는 건드리지 않습니다 — 돌던 것은 계속
    ///   돌고 멈춰 있던 것은 멈춰 있습니다. 되감기와 시작/정지는 다른 일이다.
    /// </remarks>
    procedure Reset;

    // IAccessibleControl — 진행바는 UIA RangeValue 패턴만 지원(읽기 전용).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    { ---- 값 ---- }

    { 주의: 선언 순서 = .dfm 스트리밍 순서다. 범위를 <b>넓히는</b> 쪽이 먼저 오도록
      Max 를 앞에 둔다 — 로드 중 클램프는 껐지만(Loaded 참조) 순서까지 맞춰 두면
      로드가 아닌 경로(코드에서 연달아 대입)에서도 덜 놀란다. }
    /// <summary>진행 완료로 볼 값.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>진행 시작으로 볼 값.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   현재 진행 값. <see cref="Min"/>~<see cref="Max"/> 범위로 보정해 담습니다.
    /// </summary>
    property Position: Integer read FPosition write SetPosition default 0;

    { ---- 방향·파형 ---- }

    /// <summary>물결이 차오르는 방향.</summary>
    property Direction: TWaveDirection read FDirection write SetDirection default wdBottomToTop;
    /// <summary>
    ///   파고(96DPI 기준 px). 경계가 이 값만큼 위아래로 출렁입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 진행 0%·100% 에서 파형이 컨트롤 밖으로 삐져나오지 않도록, 경계가 도는 구간을
    ///   이 값만큼 위아래로 넓혀 잡는다. 그래서 진폭을 키워도 0% 는 완전히 비고 100% 는
    ///   완전히 찬다.
    /// </remarks>
    property Amplitude: Integer read FAmplitude write SetAmplitude default 6;
    /// <summary>
    ///   컨트롤 한 변에 들어가는 파장 수. 1.0 이면 한 주기, 2.0 이면 두 주기입니다.
    /// </summary>
    property Frequency: Single read FFrequency write SetFrequency stored IsFrequencyStored;
    /// <summary>파형이 한 주기 흐르는 데 걸리는 시간(ms). 작을수록 빠릅니다.</summary>
    property Speed: Integer read FSpeed write SetSpeed default 2000;
    /// <summary>
    ///   파형 경계를 훑는 간격(96DPI 기준 px). 작을수록 매끄럽고 그리는 비용이 큽니다.
    /// </summary>
    property SampleStep: Integer read FSampleStep write SetSampleStep default 2;
    /// <summary>
    ///   뒤 파형이 앞 파형보다 앞선 위상(0..1). 두 파형이 겹쳐 보이는 정도를 정합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 뒤 파형은 앞 파형과 <b>반대 방향</b>으로 흐른다 — 같은 방향으로 두면 두 파형의
    ///   상대 위치가 영원히 그대로라 겹침이 변하지 않아, 파형 하나를 두껍게 그린 것과
    ///   구별되지 않는다.
    /// </remarks>
    property WavePhase2: Single read FWavePhase2 write SetWavePhase2 stored IsWavePhase2Stored;
    /// <summary>
    ///   파형을 흐르게 할지. 끄면 타이머가 멈추고 파형은 그 자리에 굳습니다. 기본 True.
    /// </summary>
    property Animated: Boolean read FAnimated write SetAnimated default True;

    { ---- 색 ---- }

    /// <summary>
    ///   앞 파형 색. <c>clNone</c>(기본)이면 스타일/테마의 강조색을 씁니다.
    /// </summary>
    property WaveColor: TColor read FWaveColor write SetWaveColor default clNone;
    /// <summary>앞 파형 불투명도(0~255).</summary>
    property WaveAlpha: Byte read FWaveAlpha write SetWaveAlpha default 255;
    /// <summary>
    ///   뒤 파형 색. <c>clNone</c>(기본)이면 앞 파형과 같은 색을 씁니다 —
    ///   <see cref="WaveAlpha2"/> 가 낮으므로 배경이 비쳐 저절로 한 톤 죽습니다.
    /// </summary>
    property WaveColor2: TColor read FWaveColor2 write SetWaveColor2 default clNone;
    /// <summary>뒤 파형 불투명도(0~255). 0 이면 뒤 파형을 그리지 않습니다.</summary>
    property WaveAlpha2: Byte read FWaveAlpha2 write SetWaveAlpha2 default 110;
    /// <summary>
    ///   아직 차지 않은 바탕 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.
    /// </summary>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>
    ///   테두리 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.
    /// </summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>테두리 두께(96DPI 기준 px). 0 이면 테두리를 그리지 않습니다.</summary>
    property BorderWidth: Integer read FBorderWidth write SetBorderWidth default 1;
    /// <summary>모서리 둥글기(96DPI 기준 px). 0 이면 각진 사각형입니다.</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 8;

    { ---- 글자 ---- }

    /// <summary>가운데에 백분율을 표시할지 여부.</summary>
    property ShowText: Boolean read FShowText write SetShowText default False;
    /// <summary>
    ///   백분율 글자 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.
    /// </summary>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TWaveProgressBar'}

function TWaveProgressBar.IsWavePhase2Stored: Boolean;
begin
  Result := Abs(FWavePhase2 - 0.55) > 1E-6;
end;

function TWaveProgressBar.IsFrequencyStored: Boolean;
begin
  Result := Abs(FFrequency - 1.5) > 1E-6;
end;

constructor TWaveProgressBar.Create(AOwner: TComponent);
begin
  inherited;

  Width := 220;
  Height := 64;

  FMin := 0;
  FMax := 100;
  FPosition := 0;

  FDirection := wdBottomToTop;
  FAmplitude := 6;
  FFrequency := 1.5;
  FSpeed := 2000;
  FSampleStep := 2;
  FWavePhase2 := 0.55;
  FAnimated := True;
  FPhase := 0;

  FWaveColor := clNone;
  FWaveAlpha := 255;
  FWaveColor2 := clNone;
  FWaveAlpha2 := 110;
  FBackColor := clNone;
  FBorderColor := clNone;
  FBorderWidth := 1;
  FCornerRadius := 8;

  FShowText := False;
  FTextColor := clNone;
end;

procedure TWaveProgressBar.CreateWnd;
begin
  inherited;
  UpdateWaveTimer;
end;

procedure TWaveProgressBar.DestroyWnd;
begin
  KillTimer(Handle, TIMER_ID);
  inherited;
end;

procedure TWaveProgressBar.DrawWave(const ARect: TRect; AFraction, APhase: Single;
  const AColor: TColorArgb);
begin
  if (ARect.Width <= 0) or (ARect.Height <= 0) then
  begin
    Exit;
  end;

  var LAmp := Sc(FAmplitude);
  var LStep := System.Math.Max(1, Sc(FSampleStep));
  var LHorz := FDirection in [wdBottomToTop, wdTopToBottom];

  { 파형이 흐르는 축과, 경계가 오르내리는 축을 나눠 잡는다. }
  var LFrom: Integer;
  var LTo: Integer;
  var LSpan: Integer;
  if LHorz then
  begin
    LFrom := ARect.Left;
    LTo := ARect.Right;
    LSpan := ARect.Height;
  end
  else
  begin
    LFrom := ARect.Top;
    LTo := ARect.Bottom;
    LSpan := ARect.Width;
  end;

  var LLength := LTo - LFrom;

  { 주의: 경계가 도는 구간을 진폭만큼 양쪽으로 넓힌다 — 그러지 않으면 0% 에서 마루가,
    100% 에서 골이 컨트롤 안에 남아 "다 찼는데 덜 찬" 모습이 된다. }
  var LTravel := LSpan + 2 * LAmp;
  var LLevel: Single;
  case FDirection of
    wdTopToBottom:
      begin
        LLevel := (ARect.Top - LAmp) + AFraction * LTravel;
      end;
    wdLeftToRight:
      begin
        LLevel := (ARect.Left - LAmp) + AFraction * LTravel;
      end;
    wdRightToLeft:
      begin
        LLevel := (ARect.Right + LAmp) - AFraction * LTravel;
      end;
  else
    { wdBottomToTop }
    LLevel := (ARect.Bottom + LAmp) - AFraction * LTravel;
  end;

  D2D.BeginPath;

  var LT := LFrom;
  var LFirst := True;
  while True do
  begin
    var LEdge := LLevel + WaveOffset(LT - LFrom, LLength, LAmp, APhase);

    if LHorz then
    begin
      if LFirst then
      begin
        D2D.MoveTo(LT, LEdge);
      end
      else
      begin
        D2D.LineTo(LT, LEdge);
      end;
    end
    else
    begin
      if LFirst then
      begin
        D2D.MoveTo(LEdge, LT);
      end
      else
      begin
        D2D.LineTo(LEdge, LT);
      end;
    end;

    LFirst := False;

    if LT >= LTo then
    begin
      Break;
    end;

    { 주의: 마지막 표본은 반드시 끝점에 맞춘다 — 간격으로 나눠떨어지지 않으면 오른쪽(아래쪽)
      끝에 폭이 LStep 미만인 빈 틈이 남는다. }
    LT := System.Math.Min(LT + LStep, LTo);
  end;

  { 채움 쪽 세 변을 닫는다. }
  case FDirection of
    wdTopToBottom:
      begin
        D2D.LineTo(ARect.Right, ARect.Top);
        D2D.LineTo(ARect.Left, ARect.Top);
      end;
    wdLeftToRight:
      begin
        D2D.LineTo(ARect.Left, ARect.Bottom);
        D2D.LineTo(ARect.Left, ARect.Top);
      end;
    wdRightToLeft:
      begin
        D2D.LineTo(ARect.Right, ARect.Bottom);
        D2D.LineTo(ARect.Right, ARect.Top);
      end;
  else
    { wdBottomToTop }
    D2D.LineTo(ARect.Right, ARect.Bottom);
    D2D.LineTo(ARect.Left, ARect.Bottom);
  end;

  D2D.ClosePath;
  D2D.FillPath(AColor);
end;

procedure TWaveProgressBar.Loaded;
begin
  inherited;

  if FMax < FMin then
  begin
    FMax := FMin;
  end;

  FPosition := EnsureRange(FPosition, FMin, FMax);
  Invalidate;
end;

function TWaveProgressBar.Fraction: Single;
begin
  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit(0);
  end;

  Result := EnsureRange((FPosition - FMin) / LRange, 0.0, 1.0);
end;

procedure TWaveProgressBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  var LRect := ClientRect;
  var LRadius := Sc(FCornerRadius);

  var LBack: TColor;
  var LBorder: TColor;
  var LWave: TColor;
  var LWave2: TColor;
  var LText: TColor;
  ResolveColors(LBack, LBorder, LWave, LWave2, LText);

  if LRadius > 0 then
  begin
    D2D.FillRoundRect(LRect, LRadius, LBack);
  end
  else
  begin
    D2D.FillRect(LRect, LBack);
  end;

  { 파형이 모서리 밖으로 새지 않게 잘라 낸다. 반경이 0 이면 안에서 축정렬 클립으로
    강등되므로 레이어 비용이 들지 않는다. }
  D2D.PushLayer(LRect, LRadius);
  try
    var LFraction := Fraction;

    { 뒤 파형이 먼저 — 앞 파형에 가려지는 쪽이다.
      주의: 위상을 반대로 돌려야 두 파형의 겹침이 계속 변한다(WavePhase2 참조). }
    if FWaveAlpha2 > 0 then
    begin
      DrawWave(LRect, LFraction, FWavePhase2 - FPhase,
        TColorArgb.FromColor(LWave2).WithAlpha(FWaveAlpha2));
    end;

    if FWaveAlpha > 0 then
    begin
      DrawWave(LRect, LFraction, FPhase, TColorArgb.FromColor(LWave).WithAlpha(FWaveAlpha));
    end;
  finally
    D2D.PopClip;
  end;

  { 주의: 글자는 클립을 푼 뒤에 그린다 — 라운드 클립(레이어) 안에서 그리면 ClearType 이
    꺼져 글자가 흐려진다. }
  if FShowText then
  begin
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
    D2D.DrawTextRect(LRect, PercentText, taCenter, LText);
  end;

  if FBorderWidth > 0 then
  begin
    { 주의: Single(FBorderWidth) 로 캐스팅하지 않는다 — Integer 와 Single 은 둘 다 4바이트라
      값 변환이 아니라 <b>비트 재해석</b>이 되어 선 두께가 터무니없는 값이 된다. }
    var LBorderW: Single := FBorderWidth;
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(LRect, LRadius, LBorder, 1.0, Sc(LBorderW));
    end
    else
    begin
      D2D.DrawRect(LRect, LBorder, 1.0, Sc(LBorderW));
    end;
  end;
end;

function TWaveProgressBar.PercentText: string;
begin
  Result := Format('%d%%', [Round(Fraction * 100)]);
end;

procedure TWaveProgressBar.Reset;
begin
  FPhase := 0;
  Position := FMin;
  Invalidate;
end;

procedure TWaveProgressBar.ResolveColors(out ABack, ABorder, AWave, AWave2, AText: TColor);
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  if FBackColor <> clNone then
  begin
    ABack := FBackColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.Bg, Theme('control.bg'), ABack);
  end;

  if FBorderColor <> clNone then
  begin
    ABorder := FBorderColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.BorderColor, Theme('border'), ABorder);
  end;

  { 진행분은 "달성됨" 의미라 TProgressBar 와 같은 ssChecked 부분 스타일에 매핑한다. }
  if FWaveColor <> clNone then
  begin
    AWave := FWaveColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), AWave);
  end;

  if FWaveColor2 <> clNone then
  begin
    AWave2 := FWaveColor2;
  end
  else
  begin
    AWave2 := AWave;
  end;

  if FTextColor <> clNone then
  begin
    AText := FTextColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), AText);
  end;
end;

procedure TWaveProgressBar.SetAmplitude(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FAmplitude <> AValue then
  begin
    FAmplitude := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetAnimated(AValue: Boolean);
begin
  if FAnimated <> AValue then
  begin
    FAnimated := AValue;
    UpdateWaveTimer;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetBorderWidth(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FBorderWidth <> AValue then
  begin
    FBorderWidth := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetCornerRadius(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetDirection(AValue: TWaveDirection);
begin
  if FDirection <> AValue then
  begin
    FDirection := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetFrequency(AValue: Single);
begin
  AValue := EnsureRange(AValue, 0.1, 20.0);
  if not SameValue(FFrequency, AValue) then
  begin
    FFrequency := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetMax(AValue: Integer);
begin
  { 로드 중에는 자르지 않는다 — Loaded 가 마지막에 한 번에 맞춘다. }
  if not (csLoading in ComponentState) and (AValue < FMin) then
  begin
    AValue := FMin;
  end;

  if FMax <> AValue then
  begin
    FMax := AValue;
    if FPosition > FMax then
    begin
      FPosition := FMax;
    end;

    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetMin(AValue: Integer);
begin
  if not (csLoading in ComponentState) and (AValue > FMax) then
  begin
    AValue := FMax;
  end;

  if FMin <> AValue then
  begin
    FMin := AValue;
    if FPosition < FMin then
    begin
      FPosition := FMin;
    end;

    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetPosition(AValue: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    AValue := EnsureRange(AValue, FMin, FMax);
  end;

  if FPosition = AValue then
  begin
    Exit;
  end;

  { 주의: 진행률은 아무도 포커스를 주지 않는 자리라, 알리지 않으면 스크린리더가
    "얼마나 남았나"에 영원히 답하지 못한다. }
  var LOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FPosition);

  Invalidate;
end;

procedure TWaveProgressBar.SetSampleStep(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FSampleStep <> AValue then
  begin
    FSampleStep := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetShowText(AValue: Boolean);
begin
  if FShowText <> AValue then
  begin
    FShowText := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetSpeed(AValue: Integer);
begin
  AValue := System.Math.Max(1, AValue);
  if FSpeed <> AValue then
  begin
    FSpeed := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetWaveAlpha(AValue: Byte);
begin
  if FWaveAlpha <> AValue then
  begin
    FWaveAlpha := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetWaveAlpha2(AValue: Byte);
begin
  if FWaveAlpha2 <> AValue then
  begin
    FWaveAlpha2 := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetWaveColor(AValue: TColor);
begin
  if FWaveColor <> AValue then
  begin
    FWaveColor := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetWaveColor2(AValue: TColor);
begin
  if FWaveColor2 <> AValue then
  begin
    FWaveColor2 := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.SetWavePhase2(AValue: Single);
begin
  if not SameValue(FWavePhase2, AValue) then
  begin
    FWavePhase2 := AValue;
    Invalidate;
  end;
end;

procedure TWaveProgressBar.Start;
begin
  Animated := True;
end;

procedure TWaveProgressBar.Stop;
begin
  Animated := False;
end;

procedure TWaveProgressBar.ThemeChanged;
begin
  Invalidate;
end;

procedure TWaveProgressBar.CMShowingChanged(var AMsg: TMessage);
begin
  inherited;

  UpdateWaveTimer;
end;

procedure TWaveProgressBar.UpdateWaveTimer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  { 보이지 않으면(자신이나 부모가 숨음·탭 뒤) 물결을 멈춘다 — 숨긴 뒤에도 16ms 마다 깨어나 다시 그렸다. 다시 보이면
    CMShowingChanged 가 되켠다. }
  if FAnimated and Showing then
  begin
    SetTimer(Handle, TIMER_ID, FRAME_INTERVAL, nil);
  end
  else
  begin
    KillTimer(Handle, TIMER_ID);
  end;
end;

function TWaveProgressBar.WaveOffset(AT, ALength, AAmplitude, APhase: Single): Single;
begin
  if (ALength <= 0) or (AAmplitude <= 0) then
  begin
    Exit(0);
  end;

  Result := AAmplitude * Sin(2 * Pi * (FFrequency * AT / ALength + APhase));
end;

procedure TWaveProgressBar.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID <> TIMER_ID then
  begin
    inherited;

    Exit;
  end;

  { Speed(ms) 에 한 주기. 프레임 간격에서 증분을 역산해야 속도 프로퍼티가 뜻을 갖는다. }
  { 주의: 증분이 1 을 넘을 수 있다(Speed 가 프레임 간격보다 짧으면) — 1 을 한 번만 빼면 위상이 끝없이 커져 정밀도를 잃고
    파형이 굳는다. 소수부만 남긴다. }
  FPhase := Frac(FPhase + FRAME_INTERVAL / FSpeed);

  Invalidate;
end;

function TWaveProgressBar.UIARole: TUIARole;
begin
  Result := urProgressBar;
end;

function TWaveProgressBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TWaveProgressBar.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TWaveProgressBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TWaveProgressBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TWaveProgressBar.UIAInvoke;
begin
  // 진행바는 Invoke 패턴 미지원 — 무동작.
end;

function TWaveProgressBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TWaveProgressBar.UIAToggle;
begin
  // 진행바는 Toggle 패턴 미지원 — 무동작.
end;

function TWaveProgressBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TWaveProgressBar.UIASetValue(const AValue: string);
begin
  // 진행바는 Value 패턴 미지원 — 무동작.
end;

function TWaveProgressBar.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TWaveProgressBar.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TWaveProgressBar.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TWaveProgressBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TWaveProgressBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TWaveProgressBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TWaveProgressBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TWaveProgressBar.UIARange: TUIARange;
begin
  // 진행바는 사용자가 값을 바꿀 수 없는 읽기 전용 RangeValue.
  Result.Value := FPosition;
  Result.Min := FMin;
  Result.Max := FMax;
  Result.SmallChange := 1;
  if FMax > FMin then
  begin
    Result.LargeChange := (FMax - FMin) / 10;
  end
  else
  begin
    Result.LargeChange := 0;
  end;
  Result.ReadOnly := True;
end;

procedure TWaveProgressBar.UIARangeSetValue(const AValue: Double);
begin
  // 진행바는 읽기 전용 — 값 변경 무동작.
end;

function TWaveProgressBar.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TWaveProgressBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
