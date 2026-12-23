/// <summary>
///   TScrollText — 전광판/마퀴 텍스트 컨트롤. 4방향 스크롤 + 속도·색 커스터마이즈.
/// </summary>
unit Vcl.ScrollText;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.AnimEngine,   { TAnimHandle }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  { published 프로퍼티의 default 절이 참조하므로 interface 에 둔다. }
  SCROLLTEXT_DEFAULT_SPEED = 60;   { 96DPI 기준 초당 논리 픽셀 }
  SCROLLTEXT_DEFAULT_GAP = 40;     { 96DPI 기준 논리 픽셀 }

type
  /// <summary>텍스트가 흐르는 방향.</summary>
  TScrollTextDirection = (
    /// <summary>왼쪽에서 오른쪽으로.</summary>
    sdLeftToRight,
    /// <summary>오른쪽에서 왼쪽으로. 전광판의 기본 방향입니다.</summary>
    sdRightToLeft,
    /// <summary>위에서 아래로.</summary>
    sdTopToBottom,
    /// <summary>아래에서 위로.</summary>
    sdBottomToTop
  );

  /// <summary>
  ///   한 방향으로 흐르는 전광판/마퀴 텍스트 컨트롤. 좌→우·우→좌·상→하·하→상 네 방향을
  ///   지원하며, 속도·간격·색을 자유롭게 지정할 수 있습니다.
  /// </summary>
  /// <remarks>
  ///   <para>애니메이션은 전역 <c>TAnimEngine</c> 의 <b>Loop</b> 트랙 하나로 굴러간다 —
  ///   자체 <c>TTimer</c> 를 두지 않는다. 진행률(0..1, 선형 이징)에 콘텐츠 한 바퀴 길이
  ///   (주기)를 곱해 픽셀 오프셋을 얻고, 그 오프셋으로 두 벌을 나란히 그려 끊김 없이
  ///   이어지게 한다(오프셋 위치와 그보다 한 주기 앞선 위치).</para>
  ///
  ///   <para>주의: <b>주기(픽셀)는 컨트롤 크기와 무관하다</b> — 가로 방향은 이어붙인 텍스트의
  ///   실제 폭 + <see cref="Gap"/>, 세로 방향은 줄 수 × 줄높이 + <see cref="Gap"/> 이다.
  ///   그래서 리사이즈만으로는 흐름이 끊기거나 다시 시작되지 않는다(클리핑 사각형만 매
  ///   프레임 다시 계산된다). 반대로 <see cref="Direction"/>·<see cref="Speed"/>·
  ///   <see cref="Lines"/>·<see cref="Gap"/>·글꼴·DPI 배율이 바뀌면 주기·속도가 실제로
  ///   달라지므로 애니메이션을 처음부터 다시 건다.</para>
  ///
  ///   <para>주의: <b>정지 상태로 그리는 경우</b> — <see cref="Active"/>=False, <see cref="Speed"/>
  ///   0 이하, 디자인타임(<c>csDesigning</c>), 콘텐츠가 없어 주기가 0 이하인 경우는 엔진을
  ///   아예 부르지 않고 오프셋 0 으로 정지 렌더한다(예외를 던지지 않는다).
  ///   "동작 줄이기"(<c>TAnimEngine.ReducedMotion</c>) 또는 엔진 전역 스위치가 꺼진
  ///   경우는 엔진 자체가 즉시 진행률 1.0 을 돌려주는데, 이 컨트롤은 두 벌을 그리는
  ///   방식이라 진행률 1.0(=한 주기를 다 돈 지점)의 픽셀 배치가 진행률 0 과 같아 — 그래서
  ///   이 경우를 따로 가로채지 않아도 자연스럽게 정지 상태로 보인다.</para>
  ///
  ///   <para>주의: <b>주기 재계산은 Paint 안에서만 한다</b> — <see cref="Direction"/>·
  ///   <see cref="Speed"/>·<see cref="Lines"/>·<see cref="Gap"/>·글꼴·DPI 변경 지점은
  ///   전부 실제 계산 없이 "주기가 낡았다"는 표시만 남기고(<c>RequestRestart</c>), 다음
  ///   <c>Paint</c> 가 <c>BeginD2DPaint</c> 로 <c>D2D</c> 유효성을 보장받은 뒤에야 실제로
  ///   측정하고 애니메이션을 건다(<c>RestartAnimation</c>). 이 컨트롤의 <b>생성자 진행
  ///   중에도</b> 베이스 클래스가 합성하는 <c>CM_FONTCHANGED</c> 로 인해 설정 변경 경로가
  ///   불릴 수 있는데, 그 시점엔 아직 <c>FLines</c>·<c>D2D</c> 가 준비되지 않았을 수 있어
  ///   즉시 계산하면 nil 역참조로 죽는다 — 그래서 "표시만" 하고 계산은 미룬다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TScrollText = class(TCustomControl, IAccessibleControl)
  private
    FActive: Boolean;
    FAnimHandle: TAnimHandle;
    FBgColor: TColor;
    FDirection: TScrollTextDirection;
    FGap: Integer;
    FLines: TStringList;
    FOffset: Single;
    FPeriod: Single;
    FPeriodDirty: Boolean;
    FRunning: Boolean;
    FSpeed: Integer;
    FTextColor: TColor;

    /// <summary>가로 방향용 — 모든 줄을 공백 하나로 이어붙인 한 줄.</summary>
    function  BuildHorizontalText: string;
    /// <summary>폰트 변경 시 콘텐츠 폭/줄높이가 달라지므로 애니메이션을 다시 건다.</summary>
    procedure CMFontChanged(var AMsg: TMessage); message CM_FONTCHANGED;
  protected
    procedure Resize; override;
  private
    /// <summary>현재 폰트·DPI 기준으로 한 바퀴 길이(px)를 계산한다. 콘텐츠가 없으면 0.</summary>
    function  ComputeScaledPeriod: Single;
    /// <summary>세로 방향 블록 한 벌(모든 줄)을 지정한 Y 오프셋에 그린다.</summary>
    procedure DrawVerticalBlock(AOffsetY: Integer; ALineHeight: Single; ATextColor: TColor);
    /// <summary>'&amp;' 를 이스케이프해 액셀러레이터로 해석되지 않게 한다(임의 표시 텍스트라 가속키 개념이 없다).</summary>
    function  EscapeAmp(const AText: string): string;
    function  GetLines: TStrings;
    /// <summary>가로(좌→우/우→좌) 방향인지.</summary>
    function  IsHorizontal: Boolean;
    procedure LinesChanged(ASender: TObject);
    /// <summary>가로 방향 렌더 — 이어붙인 한 줄을 두 벌 그린다.</summary>
    procedure PaintHorizontal(ATextColor: TColor);
    /// <summary>세로 방향 렌더 — 줄을 쌓은 블록을 두 벌 그린다.</summary>
    procedure PaintVertical(ATextColor: TColor);
    /// <summary>
    ///   진행 중인 애니메이션 트랙을 취소하고 주기가 낡았다고 표시만 한다(<see cref="FPeriodDirty"/>).
    ///   Direction·Speed·Lines·Gap·글꼴·DPI 변경 지점(모두 <see cref="RestartAnimation"/> 대신
    ///   이 메서드 하나만 부른다)에서 호출된다.
    /// </summary>
    /// <remarks>
    ///   주의: 여기서 곧바로 주기를 재지 않는 이유 — 이 메서드는 <b>생성자 진행 중에도</b> 불릴 수
    ///   있다. 베이스 클래스 생성자(<c>inherited</c>)가 내부적으로 <c>CM_FONTCHANGED</c> 를
    ///   합성해 보내는데, 이 시점엔 파생 생성자의 <c>FLines := TStringList.Create</c> 가 아직
    ///   실행되기 전이라 <c>FLines</c> 가 nil이고, <c>D2D</c> 도(첫 <c>Paint</c> 전이라) 준비되지
    ///   않았을 수 있다. 실제 측정(<see cref="ComputeScaledPeriod"/> 호출)은
    ///   <see cref="RestartAnimation"/> 이 <c>Paint</c> 안, <c>BeginD2DPaint</c> 이후에만 한다.
    /// </remarks>
    procedure RequestRestart;
    /// <summary>
    ///   <see cref="FPeriodDirty"/> 가 서 있으면 현재 설정으로 주기·지속시간을 다시 계산하고
    ///   애니메이션을 처음부터 다시 건다. <b>Paint 안, BeginD2DPaint 이후(=D2D 와 FLines 가
    ///   모두 유효할 때)에만</b> 불러야 한다.
    /// </summary>
    procedure RestartAnimation;
    procedure SetActive(AValue: Boolean);
    procedure SetBgColor(AValue: TColor);
    procedure SetDirection(AValue: TScrollTextDirection);
    procedure SetGap(AValue: Integer);
    procedure SetLines(const AValue: TStrings);
    procedure SetSpeed(AValue: Integer);
    procedure SetTextColor(AValue: TColor);
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl — UIA 텍스트(역할 urText, 패턴 없음).
    // 라벨과 같은 계약이다 — 조작 대상이 아니라 '읽히는' 요소라 아래 조작 계열 메서드는
    // 전부 무동작이다. UIAName/UIAValue 는 스크롤 위치와 무관하게 전체 텍스트를 돌려준다.
    function  UIARole: TUIARole;
    /// <summary>UIA Name — 전체 줄을 이은 텍스트(없으면 Hint → 컴포넌트 Name).</summary>
    function  UIAName: string;
    /// <summary>UIA Value — UIAName 과 동일(읽기 전용).</summary>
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

    /// <summary>실제로 애니메이션이 진행 중인지(읽기 전용). False 면 정지 상태로 그려지고 있다.</summary>
    property Running: Boolean read FRunning;
  published
    /// <summary>흐름 on/off. False 면 시작 위치(오프셋 0)에 정지합니다.</summary>
    /// <remarks>꺼도 진행 중이던 애니메이션 트랙은 즉시 취소됩니다 — 엔진에 유령 트랙을 남기지 않습니다.</remarks>
    property Active: Boolean read FActive write SetActive default True;

    /// <summary>배경색. <c>clNone</c>(기본)이면 테마 토큰 'bg' 를 사용합니다.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;

    /// <summary>텍스트가 흐르는 방향. 기본은 전광판의 통상 방향인 우→좌입니다.</summary>
    /// <remarks>바뀌면 이동 축과 주기 해석이 달라지므로 애니메이션을 처음부터 다시 겁니다.</remarks>
    property Direction: TScrollTextDirection read FDirection write SetDirection default sdRightToLeft;

    /// <summary>반복 사이 간격(96DPI 기준 논리 픽셀). 0 이면 텍스트가 붙어서 흐릅니다.</summary>
    property Gap: Integer read FGap write SetGap default SCROLLTEXT_DEFAULT_GAP;

    /// <summary>
    ///   흐를 텍스트 줄. 가로 방향(<see cref="sdLeftToRight"/> / <see cref="sdRightToLeft"/>)에서는
    ///   모든 줄을 공백 하나로 이어붙여 <b>한 줄</b>로 흐르게 합니다(가로 마퀴에 여러 줄은
    ///   의미가 없기 때문). 세로 방향(<see cref="sdTopToBottom"/> / <see cref="sdBottomToTop"/>)에서는
    ///   줄을 그대로 <b>쌓아</b> 블록 전체가 흐르는 엔딩 크레딧 방식입니다.
    /// </summary>
    /// <remarks>
    ///   주의: published <c>TStrings</c> 는 setter 가 반드시 있어야 한다 — 없으면 DFM 스트리밍에서
    ///   <c>EReadError</c> 가 난다. <see cref="SetLines"/> 는 내부 리스트에 <c>Assign</c> 으로
    ///   받는다.
    /// </remarks>
    property Lines: TStrings read GetLines write SetLines;

    /// <summary>흐르는 속도(96DPI 기준 초당 논리 픽셀). 기본 60. 0 이하면 정지 상태로 그립니다.</summary>
    property Speed: Integer read FSpeed write SetSpeed default SCROLLTEXT_DEFAULT_SPEED;

    /// <summary>글자색. <c>clNone</c>(기본)이면 테마 토큰 'text' 를 사용합니다.</summary>
    /// <remarks>
    ///   글꼴 자체(이름·크기·굵기·기울임)는 상속받은 <c>Font</c> 를 그대로 쓴다. 다만 <b>색</b>은
    ///   <c>Font.Color</c> 를 보지 않는다 — 지정하면 <see cref="TextColor"/> 가 우선이고,
    ///   미지정(<c>clNone</c>)이면 <c>Font.Color</c> 가 아니라 테마 'text' 토큰으로 폴백한다
    ///   (이 저장소의 다른 SC 컨트롤과 같은 관용구 — 예: TVirtualKeyboard.KeyTextColor).
    /// </remarks>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,   { MulDiv }
  Vcl.AnimTypes,      { ekLinear }
  Vcl.Style,          { ResolveStyleColor }
  Vcl.Themes;          { Theme }
{$ENDREGION}

{$REGION 'TScrollText'}

constructor TScrollText.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle - [csAcceptsControls];   { 자식을 담지 않는 리프 컨트롤 }
  TabStop := False;
  Width := 300;
  Height := 24;

  FActive := True;
  FBgColor := clNone;
  FDirection := sdRightToLeft;
  FGap := SCROLLTEXT_DEFAULT_GAP;
  FLines := TStringList.Create;
  FLines.OnChange := LinesChanged;
  FPeriodDirty := True;   { 첫 Paint 에서 반드시 한 번은 주기를 재도록 명시적으로 켠다. }
  FSpeed := SCROLLTEXT_DEFAULT_SPEED;
  FTextColor := clNone;
end;

destructor TScrollText.Destroy;
begin
  { 주의: 엔진에 유령 트랙을 남기지 않는다 — Self 가 해제된 뒤 콜백이 도는 사고를 막는다. }
  TAnimEngine.CancelFor(Self);

  FreeAndNil(FLines);

  inherited;
end;

function TScrollText.BuildHorizontalText: string;
begin
  { 줄 사이는 공백 하나로 — 가로 마퀴는 한 줄로 흘러야 의미가 있다. }
  Result := StringReplace(FLines.Text, sLineBreak, ' ', [rfReplaceAll]);
  Result := Result.Trim;
end;

procedure TScrollText.CMFontChanged(var AMsg: TMessage);
begin
  inherited;

  RequestRestart;
end;

procedure TScrollText.Resize;
begin
  inherited;

  // 주기가 컨트롤 크기에 기댄다(ComputeScaledPeriod) — 크기가 바뀌면 다시 잰다.
  RequestRestart;
end;

function TScrollText.ComputeScaledPeriod: Single;
begin
  Result := 0;
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LScaledGap := MulDiv(FGap, CurrentPPI, 96);

  if IsHorizontal then
  begin
    var LText := BuildHorizontalText;
    if LText = '' then
    begin
      Exit;
    end;

    { 주의: 주기는 적어도 컨트롤 폭이다 — 「글 폭 + 간격」 이 폭보다 짧으면 두 벌로는 폭을 채우지 못해, 글이 가장자리에서 들어오지
      않고 가운데에서 툭 나타났다. 짧은 글은 한 벌이 폭을 다 지나간 뒤 다음 벌이 가장자리에서 들어온다. }
    Result := Max(D2D.TextWidth(LText) + LScaledGap, ClientWidth);
    Exit;
  end;

  var LLineHeight := D2D.GetFontMetrics.LineHeight;
  if LLineHeight <= 0 then
  begin
    Exit;
  end;

  // 세로도 같다 — 적어도 컨트롤 높이.
  Result := Max(FLines.Count * LLineHeight + LScaledGap, ClientHeight);
end;

procedure TScrollText.DrawVerticalBlock(AOffsetY: Integer; ALineHeight: Single; ATextColor: TColor);
begin
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLine := FLines[I];
    if LLine = '' then
    begin
      Continue;
    end;

    var LY := AOffsetY + Round(I * ALineHeight);

    { 화면 밖 줄은 측정·그리기를 생략한다. }
    if (LY + Round(ALineHeight) < 0) or (LY > ClientHeight) then
    begin
      Continue;
    end;

    var LW := D2D.TextWidth(LLine);
    var LX := (ClientWidth - LW) div 2;

    D2D.DrawText(EscapeAmp(LLine), LX, LY, ATextColor);
  end;
end;

function TScrollText.EscapeAmp(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&&', [rfReplaceAll]);
end;

function TScrollText.GetLines: TStrings;
begin
  Result := FLines;
end;

function TScrollText.IsHorizontal: Boolean;
begin
  Result := FDirection in [sdLeftToRight, sdRightToLeft];
end;

procedure TScrollText.LinesChanged(ASender: TObject);
begin
  RequestRestart;
end;

procedure TScrollText.PaintHorizontal(ATextColor: TColor);
begin
  var LText := BuildHorizontalText;
  if LText = '' then
  begin
    Exit;
  end;

  var LTextH := D2D.TextHeight(LText);
  var LY := (ClientHeight - LTextH) div 2;

  var LSign := 1;
  if FDirection = sdRightToLeft then
  begin
    LSign := -1;
  end;

  var LPos1 := Round(FOffset) * LSign;
  var LPos2 := Round(LPos1 - FPeriod * LSign);

  var LEscaped := EscapeAmp(LText);
  D2D.DrawText(LEscaped, LPos1, LY, ATextColor);
  D2D.DrawText(LEscaped, LPos2, LY, ATextColor);
end;

procedure TScrollText.PaintVertical(ATextColor: TColor);
begin
  var LLineHeight := D2D.GetFontMetrics.LineHeight;
  if LLineHeight <= 0 then
  begin
    Exit;
  end;

  var LSign := 1;
  if FDirection = sdBottomToTop then
  begin
    LSign := -1;
  end;

  var LPos1 := Round(FOffset) * LSign;
  var LPos2 := Round(LPos1 - FPeriod * LSign);

  DrawVerticalBlock(LPos1, LLineHeight, ATextColor);
  DrawVerticalBlock(LPos2, LLineHeight, ATextColor);
end;

procedure TScrollText.RequestRestart;
begin
  TAnimEngine.Cancel(FAnimHandle);
  FAnimHandle := 0;
  FRunning := False;
  FOffset := 0;
  FPeriodDirty := True;

  { 주의: 여기서 ComputeScaledPeriod 를 부르지 않는다 — FLines/D2D 가 아직 준비되지 않았을 수
    있다(RequestRestart 선언부 remarks 참조). 실제 계산은 다음 Paint 로 미룬다. }
  Invalidate;
end;

procedure TScrollText.RestartAnimation;
begin
  if not FPeriodDirty then
  begin
    Exit;
  end;

  FPeriodDirty := False;
  FPeriod := ComputeScaledPeriod;

  { 정지 상태로 그려야 하는 경우 — 엔진을 아예 부르지 않는다(디자인타임은 엔진이 모른다). }
  if (csDesigning in ComponentState) or not FActive or (FSpeed <= 0) or (FPeriod <= 0) then
  begin
    Exit;
  end;

  var LScaledSpeed := MulDiv(FSpeed, CurrentPPI, 96);
  if LScaledSpeed < 1 then
  begin
    LScaledSpeed := 1;
  end;

  var LDurationMs := Round(FPeriod / LScaledSpeed * 1000);
  if LDurationMs < 1 then
  begin
    LDurationMs := 1;
  end;

  var LOptions := TAnimOptions.Default;
  LOptions.Loop := True;

  var LSelf := Self;
  FAnimHandle := TAnimEngine.Start(Self, LDurationMs, ekLinear,
    procedure(AProgress: Single)
    begin
      LSelf.FOffset := AProgress * LSelf.FPeriod;
    end, nil, LOptions);

  FRunning := FAnimHandle <> 0;
end;

procedure TScrollText.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetBgColor(AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Invalidate;
  end;
end;

procedure TScrollText.SetDirection(AValue: TScrollTextDirection);
begin
  if FDirection <> AValue then
  begin
    FDirection := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FGap <> AValue then
  begin
    FGap := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetLines(const AValue: TStrings);
begin
  { Assign 이 내부적으로 OnChange(LinesChanged)를 발화 → RequestRestart 까지 이어진다. }
  FLines.Assign(AValue);
end;

procedure TScrollText.SetSpeed(AValue: Integer);
begin
  if FSpeed <> AValue then
  begin
    FSpeed := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Invalidate;
  end;
end;

procedure TScrollText.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: Gap·Speed 는 96DPI 논리값을 매번 MulDiv 로 스케일해 쓰므로 캐시된 px 메트릭은
    없다 — 다만 주기(px)·지속시간(ms)은 새 DPI 기준으로 다시 계산해야 한다. }
  RequestRestart;
end;

procedure TScrollText.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 주기 재계산은 D2D 가 확실히 유효한(BeginD2DPaint 성공) 이 시점에만 한다 — FPeriodDirty
    가 서 있지 않으면 RestartAnimation 은 즉시 반환하는 무동작이다. }
  RestartAnimation;

  var LBgColor: TColor;
  ResolveStyleColor(FBgColor, Theme('bg'), LBgColor);
  D2D.Clear(LBgColor);

  if FLines.Count = 0 then
  begin
    Exit;
  end;

  var LTextColor: TColor;
  ResolveStyleColor(FTextColor, Theme('text'), LTextColor);

  { 주의: 분면(축정렬) 클립만 쓴다 — PushLayer 는 중간 알파 표면이라 안의 ClearType 텍스트가
    바래진다(이 저장소가 이미 겪은 문제). }
  D2D.PushClip(ClientRect);
  try
    if IsHorizontal then
    begin
      PaintHorizontal(LTextColor);
    end
    else
    begin
      PaintVertical(LTextColor);
    end;
  finally
    D2D.PopClip;
  end;
end;

function TScrollText.UIARole: TUIARole;
begin
  Result := urText;
end;

function TScrollText.UIAName: string;
begin
  Result := TrimRight(FLines.Text);

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScrollText.UIAValue: string;
begin
  Result := UIAName;
end;

function TScrollText.UIAPatterns: TUIAPatterns;
begin
  // 패턴 없음 — 흐르는 텍스트는 조작 대상이 아니다. Name/Value 로 전체 내용을 읽는다.
  Result := [];
end;

function TScrollText.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScrollText.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TScrollText.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScrollText.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TScrollText.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TScrollText.UIASetValue(const AValue: string);
begin
  // Value 패턴 쓰기 미지원 — 무동작.
end;

function TScrollText.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TScrollText.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TScrollText.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TScrollText.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음 — 무동작.
end;

function TScrollText.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScrollText.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님 — 무동작.
end;

procedure TScrollText.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음 — 무동작.
end;

function TScrollText.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.ReadOnly := True;
end;

procedure TScrollText.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TScrollText.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TScrollText.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
