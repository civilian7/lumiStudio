/// <summary>
///   D2D 값-범위 컨트롤 — 프로그레스바(TProgressBar)·슬라이더(TSlider)·스크롤바(TScrollBar) 3종 유닛.
/// </summary>
unit Vcl.RangeControls;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,   { TTimer — −/+ 를 누르고 있는 동안의 되풀이 }
  Vcl.AnimEngine,   // TAnimHandle — 값 이동 트랙을 붙잡아 둔다
  Vcl.AnimTypes,    // 이징 · SCLerp* — 값 보간과 분절 그라디언트 색
  Vcl.BalloonTip,   { TBalloonTip — svpDrag 의 끌기 말풍선(컨트롤 밖 팝업) }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.HintWindow,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollController,
  Vcl.StdCtrls,      { TScrollCode · TScrollEvent — TScrollBar.OnScroll }
  Vcl.SliderDecor,   { 슬라이더 장식 어휘 — TRangeSlider 와 공유 }
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.Color;
{$ENDREGION}

type
  { 폼 유닛에는 TScrollBar 와 함께 이 유닛만 들어올 수 있다 — OnScroll 처리기의 타입이 여기서도 보이게 한다 }
  TScrollCode = Vcl.StdCtrls.TScrollCode;
  TScrollEvent = Vcl.StdCtrls.TScrollEvent;
const
  scLineUp = System.UITypes.scLineUp;
  scLineDown = System.UITypes.scLineDown;
  scPageUp = System.UITypes.scPageUp;
  scPageDown = System.UITypes.scPageDown;
  scPosition = System.UITypes.scPosition;
  scTrack = System.UITypes.scTrack;
  scTop = System.UITypes.scTop;
  scBottom = System.UITypes.scBottom;
  scEndScroll = System.UITypes.scEndScroll;

type
  /// <summary>
  ///   진행바 모양.
  /// </summary>
  TProgressBarKind = (
    /// <summary>사각 막대(기본, 기존 렌더).</summary>
    pbkBar,
    /// <summary>양 끝이 둥근 캡슐.</summary>
    pbkRounded,
    /// <summary>일정 간격으로 끊긴 블록 — 단계형 작업에 쓴다.</summary>
    pbkSegmented,
    /// <summary>원형 링(도넛). 가운데에 백분율을 넣기 좋다.</summary>
    pbkRing
  );

  /// <summary>
  ///   진행바의 방향(델파이의 <c>Vcl.ComCtrls.TProgressBarOrientation</c>). <c>pbVertical</c> 은 아래에서 위로 찬다.
  /// </summary>
  TProgressBarOrientation = (pbHorizontal, pbVertical);

  /// <summary>델파이의 <c>TProgressBarStyle</c>. <c>pbstMarquee</c> 는 값 대신 막대가 흐른다(<c>Indeterminate</c>).</summary>
  TProgressBarStyle = (pbstNormal, pbstMarquee);

  /// <summary>진행 상태 — 채움의 색으로 나타낸다(델파이의 <c>TProgressBarState</c>, PBM_SETSTATE).</summary>
  TProgressBarState = (
    /// <summary>진행 중(기본). 색은 <c>FillColor</c>·스타일·테마가 정한다.</summary>
    pbsNormal,
    /// <summary>오류로 멈췄다. 테마의 <c>status.danger</c>(빨강).</summary>
    pbsError,
    /// <summary>잠시 멈췄다. 테마의 <c>status.warning</c>(어두운 테마에서 노랑, 밝은 테마에서 주황).</summary>
    pbsPaused
  );

  /// <summary>
  ///   D2D 프로그레스바.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TProgressBar = class(TCustomControl, IAccessibleControl)
  private
    FAnimateValue: Boolean;
    FFillColor: TColor;
    FFillColor2: TColor;
    FGlowColor: TColor;
    FGlowIntensity: Single;
    FIndeterminate: Boolean;
    FKind: TProgressBarKind;
    FOrientation: TProgressBarOrientation;
    FMarqueePos: Single;
    { 화면에 그릴 진행률(0..1). Position 과 따로 두어 값이 튀지 않고 흘러가게 한다 —
      주의: Position 자체는 즉시 바뀌므로 읽는 쪽(UIA·앱 코드)은 영향이 없다. }
    FShownFraction: Single;
    FTrackColor: TColor;
    FValueAnim: TAnimHandle;
    FValueAnimMs: Integer;
    FShinePos: Single;      { 0..1 — 샤인 띠의 현재 위치 }
    FShineSpeed: Integer;   { 한 번 훑는 데 걸리는 밀리초 }
    FShowShine: Boolean;
    FMax: Integer;
    FMin: Integer;
    FStep: Integer;
    FPosition: Integer;
    FShowText: Boolean;
    FState: TProgressBarState;

    const TIMER_ID = 1;
    const FRAME_INTERVAL = 16;   // 약 60fps

    procedure DrawRing(const ARect: TRect; AFraction: Single; const AText: string);
    procedure DrawTrack(const ARect: TRect; AFraction: Single);
    function  Fraction: Single;
    function  PercentText: string;
    /// <summary>상태가 정한 채움 색. <c>pbsNormal</c> 이면 False — 색은 지금까지처럼 정한다.</summary>
    function  StateColor(out AColor: TColor): Boolean;
    /// <summary>그라디언트의 끝 색. 없으면(단색) clNone.</summary>
    function  FillEndColor: TColor;
    procedure SetState(AValue: TProgressBarState);
    function  GetStyle: TProgressBarStyle;
    procedure SetStyle(AValue: TProgressBarStyle);
    procedure SetOrientation(AValue: TProgressBarOrientation);
    procedure SetFillColor(AValue: TColor);
    procedure SetFillColor2(AValue: TColor);
    procedure SetTrackColor(AValue: TColor);
    procedure SetIndeterminate(AValue: Boolean);
    /// <summary>Position 이 가리키는 진행률(0..1). 화면에 그리는 값은 <see cref="Fraction"/>.</summary>
    function  TargetFraction: Single;
    procedure SetKind(AValue: TProgressBarKind);
    /// <summary>진행분을 채운다 — FillColor2 가 지정돼 있으면 가로 그라디언트로.</summary>
    procedure FillProgress(const ARect: TRect; ARadius: Integer; AAccent: TColor);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetGlowColor(AValue: TColor);
    procedure SetGlowIntensity(AValue: Single);
    procedure SetShineSpeed(AValue: Integer);
    procedure SetShowShine(AValue: Boolean);
    procedure SetShowText(AValue: Boolean);
    /// <summary>진행분 위에 글로우와 흐르는 샤인 띠를 얹는다(가산 합성).</summary>
    procedure PaintFillEffects(const AFillRect: TRect; ARadius: Integer; AAccent: TColor);
    procedure UpdateMarqueeTimer;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    /// <summary><see cref="Step"/> 만큼 나아간다. 끝을 넘으면 처음부터 다시 간다(PBM_STEPIT).</summary>
    procedure StepIt;
    /// <summary><c>ADelta</c> 만큼 나아간다. 끝을 넘지 않는다(PBM_DELTAPOS).</summary>
    procedure StepBy(ADelta: Integer);
    constructor Create(AOwner: TComponent); override;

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
    { 도메인 프로퍼티 published — 디자이너에서 범위·값을 설정할 수 있게 한다.
      Position 이 Min/Max 로 클램프되므로 선언(=스트리밍) 순서가 중요하다. }
    /// <summary>
    ///   진행 정도를 알 수 없는 작업을 표시합니다. 켜면 <c>Position</c> 대신 막대가 좌우로
    ///   흐릅니다(pbkRing 은 링을 따라 도는 호). 켜져 있는 동안만 타이머가 돕니다.
    /// </summary>
    property Indeterminate: Boolean read FIndeterminate write SetIndeterminate default False;

    /// <summary>
    ///   <c>Position</c> 이 바뀔 때 채움이 <b>흘러가게</b> 할지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Position</c> 자체는 즉시 바뀐다 — 화면에 그리는 진행률만 따라간다. 그래서
    ///   읽는 쪽(UIA·앱 코드)은 이 설정과 무관하게 항상 최신 값을 본다.
    ///   <see cref="Indeterminate"/> 중에는 값이 없으므로 흘리지 않는다.
    /// </remarks>
    property AnimateValue: Boolean read FAnimateValue write FAnimateValue default True;
    /// <summary>값이 흘러가는 데 걸리는 시간(밀리초). 기본 400.</summary>
    property ValueAnimMs: Integer read FValueAnimMs write FValueAnimMs default 400;
    /// <summary>
    ///   진행분 채움 색. <c>clNone</c>(기본)이면 스타일/테마가 정하는 강조색을 씁니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="FillColor2"/> 와 함께 쓰면 이 색이 그라디언트의 시작이 된다.
    ///   스타일시트를 쓰지 않고 색만 바꾸고 싶을 때 쓴다.
    /// </remarks>
    property FillColor: TColor read FFillColor write SetFillColor default clNone;
    /// <summary>
    ///   진행분 채움의 <b>끝 색</b>. <c>clNone</c>(기본)이면 단색으로 칠하고,
    ///   지정하면 시작색에서 이 색으로 가는 가로 그라디언트가 됩니다.
    /// </summary>
    /// <remarks>
    ///   시작색은 스타일/테마가 정하는 진행분 색이다. 분절(pbkSegmented)에서는 블록마다
    ///   그라디언트를 나누지 않고 전체 띠를 기준으로 색을 뽑아 이어져 보이게 한다.
    /// </remarks>
    property FillColor2: TColor read FFillColor2 write SetFillColor2 default clNone;
    /// <summary>진행바 모양(막대·캡슐·분절·링).</summary>
    property Kind: TProgressBarKind read FKind write SetKind default pbkBar;
    /// <summary>
    ///   차오르는 방향. 기본 <c>pbHorizontal</c>(왼쪽에서 오른쪽), <c>pbVertical</c> 은 아래에서 위.
    /// </summary>
    /// <remarks>
    ///   모든 모양과 흐르는 막대·샤인·글로우가 이 방향을 따른다(링은 방향이 없다). 크기는 바꾸지 않는다 —
    ///   세로로 긴 자리는 <c>Width</c>·<c>Height</c> 로 준다. 백분율 글자는 눕지 않는다.
    /// </remarks>
    property Orientation: TProgressBarOrientation read FOrientation write SetOrientation default pbHorizontal;
    /// <summary>
    ///   델파이의 이름 — <c>pbstMarquee</c> 는 <see cref="Indeterminate"/> 를 켠 것과 같다.
    /// </summary>
    /// <remarks>
    ///   주의: 컨트롤 공통의 <c>Style</c>(CSS 글)을 가린다. 진행바 하나의 CSS 는 <c>StyleClass</c> 와 스타일시트로 준다.
    /// </remarks>
    property Style: TProgressBarStyle read GetStyle write SetStyle stored False;
    /// <summary>
    ///   트랙(아직 차지 않은 홈) 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.
    /// </summary>
    /// <remarks>
    ///   채움과의 <b>대비</b>가 진행바 인상을 좌우한다 — 홈이 옅으면 얼마나 찼는지 눈에
    ///   덜 들어온다. 어두운 화면에서는 홈을 배경보다 더 어둡게 잡는 편이 또렷하다.
    /// </remarks>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;

    /// <summary>진행 완료로 볼 값.</summary>
    /// <summary><see cref="StepIt"/> 가 한 번에 나아가는 값(기본 10).</summary>
    property Step: Integer read FStep write FStep default 10;
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>진행 시작으로 볼 값.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   현재 진행 값. <see cref="Min"/>~<see cref="Max"/> 범위로 보정해 담습니다.
    /// </summary>
    property Position: Integer read FPosition write SetPosition default 0;

    /// <summary>
    ///   가운데에 백분율을 표시할지 여부. <c>Indeterminate</c> 중에는 값이 없으므로
    ///   켜져 있어도 표시하지 않습니다.
    /// </summary>
    property ShowText: Boolean read FShowText write SetShowText default False;
    /// <summary>
    ///   오류·일시 정지를 채움의 색으로 알린다. 기본 <c>pbsNormal</c>.
    /// </summary>
    /// <remarks>
    ///   <c>pbsNormal</c> 이 아니면 <see cref="FillColor"/>·<see cref="FillColor2"/> 와 스타일의 색보다 앞선다 — 색을
    ///   바꿔 둔 진행바에서도 오류가 보여야 한다. 바뀌는 것은 색뿐이다: 값과 흐르는 막대(<see cref="Indeterminate"/>)는
    ///   그대로다.
    /// </remarks>
    property State: TProgressBarState read FState write SetState default pbsNormal;
    /// <summary>
    ///   진행분 위에 흐르는 <b>샤인 띠</b>를 표시할지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   켜면 애니메이션 타이머가 돌아간다(Indeterminate 와 같은 타이머를 공유).
    /// </remarks>
    property ShowShine: Boolean read FShowShine write SetShowShine default False;
    /// <summary>샤인 띠가 한 번 훑는 데 걸리는 시간(ms). 기본 1600.</summary>
    property ShineSpeed: Integer read FShineSpeed write SetShineSpeed default 1600;
    /// <summary>
    ///   진행분 가장자리 글로우 색. <c>clNone</c>(기본)이면 진행분 색을 그대로 씁니다.
    /// </summary>
    property GlowColor: TColor read FGlowColor write SetGlowColor default clNone;
    /// <summary>
    ///   글로우 세기(0..1). 0(기본)이면 글로우를 그리지 않습니다.
    /// </summary>
    property GlowIntensity: Single read FGlowIntensity write SetGlowIntensity;
  end;

  /// <summary>
  ///   슬라이더 손잡이(썸) 모양.
  /// </summary>
  TSliderThumbShape = (
    stsCircle,      /// 원형 노브(기본, 기존 렌더)
    stsSquare,      /// 정사각
    stsRoundRect,   /// 둥근 사각(세로로 긴 캡슐 — 표준 트랙바 느낌)
    stsTriangle     /// 아래를 가리키는 삼각(눈금자와 함께 쓰는 마커형)
  );

  /// <summary>트랙(바)의 표현 방식.</summary>
  /// <remarks>
  ///   주의: <b>모양</b>이 아니라 <b>표현</b>이다 — 트랙의 길이·두께는 그대로고 칠하는 방법만
  ///   바뀐다. 썸도 같은 식으로 <c>ThumbShape</c>(모양)와 <c>ThumbStyle</c>(표현)을
  ///   나눠 둔다.
  /// </remarks>
  TSliderTrackStyle = (
    /// <summary>단색 레일 + 단색 채움(기본, 기존 모습).</summary>
    trkFlat,
    /// <summary>양끝이 완전히 둥근 캡슐. 두께가 굵을수록 차이가 크다.</summary>
    trkCapsule,
    /// <summary>파인 홈 — 레일 위쪽에 어두운 선을 한 줄 얹어 안으로 들어가 보이게 한다.</summary>
    trkGroove,
    /// <summary>채움을 강조색 그라디언트로. 값이 커질수록 진해지는 느낌을 준다.</summary>
    trkGradient
  );

  /// <summary>채워진 구간을 <b>어디서부터</b> 그릴지.</summary>
  /// <remarks>
  ///   주의: <b>좌우 밸런스에 필요하다.</b> 최솟값에서 늘 채우면 −100..+100 짜리 밸런스에서
  ///   가운데(0)가 이미 절반 찬 상태로 보여 <b>어느 쪽으로 치우쳤는지</b>를 읽을 수 없다.
  ///   기준점에서 뻗게 하면 채움의 <b>방향과 길이</b>가 곧 치우침이 된다.
  /// </remarks>
  TSliderFillMode = (
    /// <summary>최솟값에서 현재값까지(기본, 기존 모습). 음량·밝기처럼 「얼마나 찼나」를 볼 때.</summary>
    sfmFromMin,
    /// <summary>
    ///   <c>FillOrigin</c> 에서 현재값까지. 값이 기준보다 작으면 <b>반대쪽</b>으로 뻗는다.
    ///   밸런스·팬·보정값처럼 「기준에서 얼마나 벗어났나」를 볼 때.
    /// </summary>
    sfmFromOrigin
  );

  /// <summary>썸의 표현 방식. 모양은 <see cref="TSliderThumbShape"/> 가 따로 정한다.</summary>
  /// <remarks>
  ///   주의: <c>thmFlat</c> 외의 표현은 <b>원형 썸</b>에만 적용된다 — 사각·삼각 마커에 헤일로를
  ///   두르면 모양이 뭉개진다. 다른 모양에서는 조용히 <c>thmFlat</c> 처럼 그린다.
  /// </remarks>
  TSliderThumbStyle = (
    /// <summary>단색 + 1px 테두리(기존 모습).</summary>
    thmFlat,
    /// <summary>강조색 헤일로 두 겹 — 어두운 화면에서 노브가 떠 보인다.</summary>
    thmGlow,
    /// <summary>강조색 두꺼운 링 + 밝은 속. 값 위치가 가장 또렷하다.</summary>
    thmRing,
    /// <summary>아래로 드리운 부드러운 그림자. 밝은 화면에서 자연스럽다.</summary>
    thmShadow
  );

  /// <summary>
  ///   D2D 슬라이더 (트랙바). 범위 내 값을 드래그로 선택.
  ///   트랙·채움·썸의 색과 크기·모양은 published 프로퍼티로 제어합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSlider = class(TCustomControl, IAccessibleControl)
  private
    FDragging: Boolean;
    /// <summary>끌기를 시작할 때의 값 — Esc 가 끌기를 취소하면 여기로 돌아간다.</summary>
    FDragStartPosition: Integer;
    /// <summary>끄는 동안 뜨는 값 말풍선(<c>svpDrag</c>). 처음 쓸 때 만든다.</summary>
    FDragTip: TBalloonTip;
    /// <summary>커서가 손잡이 위에 있는지. 끌고 있지 않을 때만 갱신한다.</summary>
    FHoverThumb: Boolean;
    FFillColor: TColor;
    FFillMode: TSliderFillMode;
    FFillOrigin: Integer;
    FMax: Integer;
    FMin: Integer;
    FOrientation: TSliderOrientation;
    FPosition: Integer;
    FThumbColor: TColor;
    FThumbShape: TSliderThumbShape;
    FThumbSize: Integer;      // 96DPI 논리 px — 원이면 지름, 사각/라운드면 폭
    FTrackColor: TColor;
    FTrackHeight: Integer;    // 96DPI 논리 px

    { 장식(제목·현재값·±버튼·눈금) — TRangeSlider 와 같은 어휘. Vcl.SliderDecor 가 렌더한다. }
    FCaptionPos: TSliderCaptionPos;
    FLabelMode: TSliderLabelMode;
    FShowFullTrack: Boolean;
    FThumbStyle: TSliderThumbStyle;
    FTrackStyle: TSliderTrackStyle;
    FShowSpinButtons: Boolean;
    /// <summary>−/+ 가운데 마우스가 올라간 것: -1 없음 · 0 = − · 1 = +.</summary>
    FSpinHot: Integer;
    /// <summary>−/+ 가운데 지금 눌려 있는 것: -1 없음 · 0 = − · 1 = +.</summary>
    FSpinPressed: Integer;
    /// <summary>−/+ 를 누르고 있는 동안 값을 되풀이해 올리는 타이머.</summary>
    FSpinTimer: TTimer;
    /// <summary>−/+ 한 번에 움직일 크기. 0 이하면 1 로 본다.</summary>
    FSpinStep: Integer;
    FCompactMode: Boolean;
    FShowTickLabels: Boolean;
    FShowTicks: Boolean;
    FShowValue: Boolean;
    FValuePos: TSliderValuePos;
    FValueTipDir: TValueTipDir;
    FSubTickCount: Integer;
    FTickColor: TColor;
    FTickCount: Integer;
    FValueFormat: string;

    FOnChange: TNotifyEvent;

    function  ThumbRect: TRect;
    /// <summary>끌기 말풍선을 지금 상태에 맞춰 띄우거나 숨깁니다.</summary>
    /// <remarks>
    ///   주의: <b>값이 바뀌는 자리마다 부른다</b> — 끌기 시작·이동·끝. 한 군데라도 빠지면
    ///   말풍선이 <b>옛 값을 들고 남거나</b> 끌기가 끝나도 안 사라진다.
    /// </remarks>
    procedure UpdateDragTip;
    /// <summary>실제로 그릴 썸 반지름(디바이스 px). <c>ThumbSize</c> 를 자리에 맞춰 줄인 값.</summary>
    /// <remarks>
    ///   주의: <b>그리기·히트테스트·좌우 여백이 모두 이 값을 봐야 한다.</b> 한 곳이라도
    ///   <c>FThumbSize</c> 를 직접 읽으면 보이는 원과 잡히는 자리가 어긋난다.
    /// </remarks>
    function  ThumbRadius: Integer;
    /// <summary>장식 렌더에 넘길 입력값. 렌더·레이아웃이 같은 값을 쓰도록 한 곳에 모은다.</summary>
    function  DecorParams: TSliderDecorParams;
    /// <summary>장식 자리를 뺀 <b>트랙 영역</b>. Paint·ThumbRect·PosFromPoint 가 모두 이걸 쓴다.</summary>
    function  TrackBounds: TRect;
    /// <summary>현재값 표시 문자열(ValueFormat 적용).</summary>
    function  ValueText: string;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetCaptionPos(AValue: TSliderCaptionPos);
    procedure SetLabelMode(AValue: TSliderLabelMode);
    procedure SpinTick(ASender: TObject);
    /// <summary>−/+ 를 한 번 적용한다. <paramref name="AIndex"/> 0 = 내림 · 1 = 올림.</summary>
    procedure SpinApply(AIndex: Integer);
    /// <summary>지금 자리에 있는 −/+ 버튼의 번호. 없으면 -1.</summary>
    function  SpinAt(AX, AY: Integer): Integer;
    /// <summary>되풀이를 멈추고 눌림 표시를 내린다.</summary>
    procedure SpinStop;
    procedure SetSpinStep(AValue: Integer);
    procedure SetShowSpinButtons(AValue: Boolean);
    procedure SetCompactMode(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowFullTrack(AValue: Boolean);
    procedure SetThumbStyle(AValue: TSliderThumbStyle);
    procedure SetTrackStyle(AValue: TSliderTrackStyle);
    /// <summary>트랙 양끝에 비워 두는 여백(px). 썸 반지름 + 링/글로우가 잘리지 않을 만큼.</summary>
    /// <remarks>
    ///   주의: 그리기(Paint)와 히트테스트(ThumbRect)가 <b>같은 값</b>을 봐야 한다 — 두 곳에서
    ///   따로 계산하고 있었고, 글로우가 여백을 더 먹는 지금은 어긋나면 바로 드러난다.
    /// </remarks>
    function  TrackMargin: Integer;
    procedure SetShowTicks(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetValuePos(AValue: TSliderValuePos);
    procedure SetValueTipDir(AValue: TValueTipDir);
    procedure SetSubTickCount(AValue: Integer);
    procedure SetTickColor(AValue: TColor);
    procedure SetTickCount(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    /// <summary>클릭 지점에서 값을 역산한다. 방향에 따라 x 또는 y 를 쓴다.</summary>
    function  PosFromPoint(AX, AY: Integer): Integer;
    /// <summary>주축(가로면 Width, 세로면 Height) 길이.</summary>
    function  MainExtent: Integer;
    procedure SetOrientation(AValue: TSliderOrientation);
    /// <summary>슬라이더 값 변경 없이 외형만 바뀐 경우의 공통 갱신.</summary>
    procedure RepaintSlider;
    procedure SetFillColor(AValue: TColor);
    procedure SetFillMode(AValue: TSliderFillMode);
    procedure SetFillOrigin(AValue: Integer);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetThumbColor(AValue: TColor);
    procedure SetThumbShape(AValue: TSliderThumbShape);
    procedure SetThumbSize(AValue: Integer);
    procedure SetTrackColor(AValue: TColor);
    procedure SetTrackHeight(AValue: Integer);
    /// <summary>상태가 바뀌었으면 전환 애니메이션을 건다.</summary>
    /// <remarks>
    ///   주의: 상태 판정은 <c>SliderStateOf</c> 한 곳에 있다 — 그리기와 전환이 <b>같은 판정</b>을
    ///   봐야 한다. 두 곳에서 따로 세면 전환이 걸리지 않은 상태를 그리거나 그 반대가 된다.
    /// </remarks>
    procedure UpdateVisualState;
    function  IsValueFormatStored: Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>화살표 키를 <b>이 컨트롤이</b> 받는다.</summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 <c>KeyDown</c> 이 아예 불리지 않는다</b>. <c>WM_GETDLGCODE</c> 에 아무 것도
    ///   싣지 않으면 폼의 <c>IsDialogMessage</c> 가 화살표를 <b>다음 컨트롤로 옮기는 키</b>
    ///   로 가져가 버린다 — 값 조절 코드는 멀쩡한데 <b>키가 거기까지 오지 않는다</b>.
    ///   주의: <c>DLGC_WANTALLKEYS</c> 는 쓰지 않는다 — Tab 까지 삼켜 <b>탭 이동이 막힌다</b>.
    ///     <c>Home</c>·<c>End</c>·<c>Space</c> 는 폼이 가로채지 않으므로 그대로 온다.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { 휠: 포커스를 가진 채로 굴릴 때만 값을 바꾼다 — 커서만 얹은 것으로는 바뀌지 않는다 }
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>값이 바뀌었을 때 <see cref="OnChange"/> 를 낸다.</summary>
    /// <remarks>
    ///   슬라이더를 품은 컨트롤(상태바 배율 패널 등)은 이것을 재정의해 값 변화를 받는다 —
    ///   <c>OnChange</c> 는 앱 몫으로 비워 둔다.
    /// </remarks>
    procedure DoChange; virtual;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    /// <summary>
    ///   <b>트랙</b>의 좌우 끝을 <paramref name="AControl"/> 의 좌우 끝에 맞춥니다.
    ///   슬라이더 자신은 그만큼 <b>넓어집니다</b>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>슬라이더의 경계와 트랙의 경계는 다르다.</b> 썸이 끝까지 갔을 때 잘리지
    ///   않도록 트랙은 양끝을 썸 반지름(+글로우)만큼 비워 둔다 — 그래서 위아래 콤보와
    ///   <c>Left</c>·<c>Width</c> 를 똑같이 줘도 <b>선이 안쪽에서 시작해</b> 홀로 어긋나 보인다.
    ///   주의: <b>그 여백을 손으로 빼지 말 것</b> — 값이 <c>ThumbSize</c>·<c>ThumbStyle</c> 에 따라
    ///     달라지고 DPI 로 스케일된다. 상수로 박으면 스타일을 바꾸는 날 조용히 어긋난다.
    ///   주의: 부모가 같아야 뜻이 맞는다(좌표계가 같아야 하므로). 다르면 아무 일도 하지 않는다.
    /// </remarks>
    procedure AlignTrackTo(const AControl: TControl);

    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자(슬라이더 이름표).</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TCustomControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다.
    ///   파생 <c>TDBSlider</c> 가 이것을 상속한다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl — 슬라이더는 UIA RangeValue 패턴(값 조정 가능)을 지원.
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
    { 주의: 도메인 프로퍼티를 published 로 노출한다. 그렇지 않으면(public)
      <b>폼 디자이너에서 만질 수 없고</b>, .dfm 에 적으면
      EReadError 로 폼이 통째로 로드 실패한다.
      주의: 선언 순서가 곧 .dfm 기록 순서다 — Position 은 Min/Max 뒤에 와야 클램프가 맞는다
        (알파벳 순으로 Max → Min → Orientation → Position 이라 자연히 충족된다). }

    /// <summary>채워진 구간 색. <c>clNone</c>(기본)이면 <c>Theme('accent')</c>.</summary>
    property FillColor: TColor read FFillColor write SetFillColor default clNone;
    /// <summary>채움을 어디서부터 그릴지(기본 <c>sfmFromMin</c> = 기존 모습).</summary>
    /// <remarks>
    ///   <c>sfmFromOrigin</c> 으로 두면 <see cref="FillOrigin"/> 에서 현재값 쪽으로 뻗는다.
    ///   <b>좌우 밸런스</b>는 이것 없이 만들 수 없다 — 예시는 <see cref="FillOrigin"/> 참조.
    /// </remarks>
    property FillMode: TSliderFillMode read FFillMode write SetFillMode default sfmFromMin;
    /// <summary>채움의 기준값(기본 0). <c>FillMode = sfmFromOrigin</c> 일 때만 쓰인다.</summary>
    /// <remarks>
    ///   <para>범위 밖이면 <c>Min</c>/<c>Max</c> 로 잘린다 — 기준이 트랙 밖에 있을 수는 없다.</para>
    ///   <para>좌우 밸런스 한 벌:</para>
    ///   <example>
    ///   <code>
    ///   sld.Min := -100;
    ///   sld.Max := 100;
    ///   sld.Position := 0;
    ///   sld.FillMode := sfmFromOrigin;   // 가운데에서 뻗는다
    ///   sld.FillOrigin := 0;
    ///   sld.LabelMode := slmMinMax;      // 양 끝에 -100 / 100
    ///   sld.ShowTicks := True;
    ///   sld.TickCount := 4;              // 구간 4 = 눈금 5 개(-100·-50·0·50·100)
    ///   sld.ShowTickLabels := True;      // 주의: 가운데 0 이 눈금 값으로 찍힌다
    ///   </code>
    ///   </example>
    ///   <para>주의: <b>기준점에 눈금이 오려면 <c>TickCount</c> 가 짝수</b>여야 한다 — 홀수면
    ///   가운데가 눈금 사이에 떨어져 0 이 표시되지 않는다.</para>
    /// </remarks>
    property FillOrigin: Integer read FFillOrigin write SetFillOrigin default 0;
    /// <summary>슬라이더 오른쪽(세로면 위쪽) 끝 값.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>슬라이더 왼쪽(세로면 아래쪽) 끝 값.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   배치 방향(기본 가로). 세로면 <b>아래가 최소, 위가 최대</b>입니다 — 볼륨 슬라이더의
    ///   통상 방향이며, 위로 올릴수록 값이 커지는 것이 직관에 맞습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 방향을 바꿔도 <c>Width</c>/<c>Height</c> 는 자동으로 뒤집지 않습니다 —
    ///   레이아웃은 호출측이 정합니다(세로로 쓰려면 폭을 좁고 높이를 길게 두십시오).
    /// </remarks>
    property Orientation: TSliderOrientation read FOrientation write SetOrientation default sldHorizontal;
    /// <summary>
    ///   현재 값. <see cref="Min"/>~<see cref="Max"/> 범위로 보정해 담습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>.dfm</c> 은 선언 순서대로 읽으므로 이 프로퍼티는 <see cref="Min"/>/<see cref="Max"/>
    ///   <b>뒤에</b> 선언돼야 클램프가 맞습니다.
    /// </remarks>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>썸 색. <c>clNone</c>(기본)이면 <c>Theme('button.bg')</c>.</summary>
    property ThumbColor: TColor read FThumbColor write SetThumbColor default clNone;
    /// <summary>
    ///   썸 모양(기본 원).
    /// </summary>
    property ThumbShape: TSliderThumbShape read FThumbShape write SetThumbShape default stsCircle;
    /// <summary>썸 크기(96DPI 논리 px, 기본 12). 최소 6.</summary>
    /// <remarks>
    ///   <para>좌우 여백이 이 값에 맞춰 늘어나므로 <b>양 끝 위치에서도 잘리지 않는다</b>.</para>
    ///   <para>주의: <b>세로로 자리가 모자라면 컨트롤이 알아서 줄인다</b> — 잘린 원을 보여 주는
    ///   것보다 작은 원이 낫기 때문이다. 캡션·현재값·눈금을 켜면 장식이 자리를 먼저
    ///   가져가므로 <c>Height</c> 만 보고 잡은 값이 실제로는 안 들어갈 수 있다.
    ///   <b>지정한 크기 그대로 보이게 하려면</b> 장식이 쓰는 만큼 <c>Height</c> 를 늘린다.</para>
    ///   <para>줄이기만 하고 <b>키우지는 않는다</b> — 자리가 남는다고 컨트롤이 멋대로 키우면
    ///   여러 슬라이더의 썸 크기가 제각각이 된다.</para>
    /// </remarks>
    property ThumbSize: Integer read FThumbSize write SetThumbSize default 10;
    /// <summary>트랙 색. <c>clNone</c>(기본)이면 <c>Theme('border')</c>.</summary>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;
    /// <summary>트랙 두께(96DPI 논리 px, 기본 4 = 기존 SLD_TRACK_H). 최소 1.</summary>
    property TrackHeight: Integer read FTrackHeight write SetTrackHeight default 4;
    /// <summary>
    ///   트랙(레일)을 <b>전체 구간</b>에 그릴지 여부. 기본 True.
    /// </summary>
    /// <remarks>
    ///   True 면 최소값~최대값 전 구간에 레일을 깔고 그 위에 채움을 얹습니다 — 슬라이더가
    ///   어디까지 움직일 수 있는지 한눈에 보입니다.
    ///   False 면 채워진 구간만 그립니다(레일 없음). 진행률 표시처럼 <b>남은 구간을
    ///   보일 이유가 없는</b> 자리에만 쓰십시오.
    /// </remarks>
    property ShowFullTrack: Boolean read FShowFullTrack write SetShowFullTrack default True;
    /// <summary>트랙(바)을 어떻게 칠할지. 기본 <c>trkFlat</c>(기존 모습).</summary>
    property TrackStyle: TSliderTrackStyle read FTrackStyle write SetTrackStyle default trkFlat;
    /// <summary>썸을 어떻게 칠할지. 기본 <c>thmGlow</c>. 모양은 <c>ThumbShape</c> 가 정합니다.</summary>
    /// <remarks>
    ///   주의: 표현에 따라 트랙 양끝 여백이 달라집니다 — 헤일로·링·그림자가 반지름 바깥으로
    ///     나가므로 그만큼 비워 두지 않으면 최소/최대 위치에서 잘립니다. 그래서 표현을
    ///     바꾸면 트랙 길이가 조금 달라져 보입니다.
    /// </remarks>
    property ThumbStyle: TSliderThumbStyle read FThumbStyle write SetThumbStyle default thmGlow;

    { ── 장식 ── TRangeSlider 와 이름을 맞춘 어휘. 기본값에서는 아무것도 그려지지 않아
      기존 외형이 그대로다. }
    /// <summary>트랙 옆/위에 붙일 제목. 빈 문자열이면 표시하지 않습니다.</summary>
    property Caption;
    /// <summary>제목 위치(없음/위/왼쪽). 기본 <c>scpTop</c>.</summary>
    property CaptionPos: TSliderCaptionPos read FCaptionPos write SetCaptionPos default scpTop;
    /// <summary>
    ///   트랙 양 끝(세로면 위/아래)에 표시할 라벨 종류. 기본 <c>slmNone</c>(라벨 없음 — 기존
    ///   화면과 동일).
    /// </summary>
    /// <remarks>
    ///   <c>slmMinMax</c> 는 <c>Min</c>·<c>Max</c> 를 양 끝에 고정 표시하고, <c>slmValue</c> 는
    ///   트랙 끝(가로 오른쪽·세로 아래)에 <see cref="ValueFormat"/> 을 적용한 현재값을 표시한다.
    ///   <see cref="ShowValue"/>(현재값을 별도 칸에 표시)와는 독립적이다 — 함께 켜면 두 곳에
    ///   같은 값이 중복 표시될 수 있다.
    /// </remarks>
    property LabelMode: TSliderLabelMode read FLabelMode write SetLabelMode default slmNone;
    /// <summary>트랙 양옆(세로면 위아래)에 −/+ 버튼을 둘지. 기본 False.</summary>
    property ShowSpinButtons: Boolean read FShowSpinButtons write SetShowSpinButtons default False;
    /// <summary>−/+ 를 한 번 누를 때 움직일 크기. 기본 1.</summary>
    /// <remarks>주의: <b>키보드 화살표와는 다른 값이다</b> — 그쪽은 범위의 1/20 을 쓴다.
    ///   버튼은 <b>눈으로 겨눠 누르는</b> 것이라 「한 눈금」이 무엇인지 부르는 쪽이 정한다
    ///   (확대/축소라면 10%).</remarks>
    property SpinStep: Integer read FSpinStep write SetSpinStep default 1;
    /// <summary>눈금 표시 여부. 기본 False.</summary>
    property ShowTicks: Boolean read FShowTicks write SetShowTicks default False;
    /// <summary><b>낮은 키</b>로 그립니다 — 같은 내용을 <b>더 낮은 높이</b>에 담습니다.</summary>
    /// <remarks>
    ///   주의: <b>줄이 촘촘한 화면을 위한 것이다.</b> 기본 모양은 눈금 띠와 값 말풍선이
    ///   <b>각자 띠</b>를 차지해 슬라이더 한 줄이 <b>두 줄 몫</b>을 먹는다. 설정 창처럼
    ///   여러 줄이 나란히 선 자리에서는 그 한 줄만 유독 높아 보인다.
    ///   <para>켜면 셋이 바뀐다 — ①눈금선을 <b>짧게</b> 해 트랙에 붙이고 ②값 말풍선의
    ///   <b>꼬리를 없애고</b> ③그 상자를 <b>눈금 값 줄에 겹쳐</b> 놓는다.</para>
    ///   주의: <b>기본은 꺼짐</b>이다 — 이미 쓰는 화면의 높이가 말없이 달라지면 안 된다.
    ///   주의: <b>가로 슬라이더에서 뜻이 있다.</b> 세로는 말풍선을 쓰지 않는다.
    /// </remarks>
    property CompactMode: Boolean read FCompactMode write SetCompactMode default False;

    /// <summary>눈금 값 라벨 표시 여부. <see cref="ShowTicks"/> 가 True 여야 보입니다.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default False;
    /// <summary>현재값을 표시할지. 기본 False. 어디에 둘지는 <see cref="ValuePos"/>.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    /// <summary>주 눈금 구간 수. 눈금 개수는 이 값 + 1 입니다. 기본 10.</summary>
    property TickCount: Integer read FTickCount write SetTickCount default 10;
    /// <summary>현재값의 자리(기본 <c>svpRight</c> = 트랙 오른쪽 고정 칸).</summary>
    /// <remarks>
    ///   <para><c>svpThumb</c> 은 값을 <b>썸 아래 말풍선</b>으로 붙여 함께 움직인다 —
    ///   눈금과 양 끝 라벨로 눈금자를 만들어 두고 현재값만 따로 보일 때 쓴다.</para>
    ///   <para>주의: <b>가로에서만 뜻이 있다</b> — 세로는 썸이 위아래로 움직여서 아래 고정된
    ///   상자가 따라갈 수 없다. 세로 슬라이더에서는 <c>svpRight</c> 로 둔다(무시된다).</para>
    ///   <para>주의: <b><c>ShowTickLabels</c> 와 함께 쓸 수 있다</b>.
    ///   말풍선이 눈금 <b>글자 아래</b>로 내려가므로 눈금자와 현재값을 같이 본다 —
    ///   눈금은 어디쯤인지를, 말풍선은 정확히 얼마인지를 말한다.</para>
    ///   <para>주의: <b>그만큼 높이가 필요하다</b> — 모자라면 말풍선이 컨트롤 안으로
    ///   당겨지면서 <b>다시 눈금 값을 덮는다</b>. 96DPI 에서 <b>56px 안팎</b>을 준다.</para>
    ///   <para>주의: <b>말풍선은 자리를 가져가지 않는다</b> — 트랙을 다 앉힌 뒤 썸 아래에
    ///   <b>겹쳐</b> 그리고, 컨트롤 밖으로 넘치면 안으로 당긴다. 그래서 <c>Height</c> 를
    ///   늘리지 않아도 된다. 줄이 빠듯하면 눈금선과 겹치지만, 꼬리가 썸을 가리키고 있어
    ///   무엇을 말하는지는 흐려지지 않는다.</para>
    ///   <para>주의: <c>svpDrag</c> 는 <b>같은 말풍선인데 끄는 동안에만</b> 뜬다.
    ///   위의 높이 걱정이 통째로 사라진다 — 평소에는 한 줄도 안 쓰고, 정확한 숫자가
    ///   궁금한 순간(값을 바꾸는 동안)에만 눈금 위에 얹혔다 사라진다.
    ///   주의: <b><c>ShowValue</c> 를 함께 켜야 한다</b> — 이 프로퍼티만 바꾸면 아무 일도
    ///     일어나지 않는다(기본이 <c>False</c> 다).
    ///   주의: 키보드·휠로 바꿀 때는 뜨지 않는다.</para>
    /// </remarks>
    property ValuePos: TSliderValuePos read FValuePos write SetValuePos default svpRight;
    /// <summary>끌기 값 말풍선의 꼭지점 방향(<c>ValuePos = svpDrag</c> 에서만 쓴다).</summary>
    /// <remarks>
    ///   주의: 상자는 꼭지점의 <b>반대편</b>에 붙는다 — 기본 <c>vtdUp</c> 은 꼭지가 위를
    ///   가리키고 상자가 썸 <b>아래</b>에 뜬다.
    ///   주의: 창 아래쪽에 붙은 슬라이더는 상자가 다음 줄을 가리므로 <c>vtdDown</c> 이 낫다.
    /// </remarks>
    property ValueTipDir: TValueTipDir read FValueTipDir write SetValueTipDir default vtdUp;
    /// <summary>주 눈금 사이에 넣을 보조 눈금 수. 기본 0(없음).</summary>
    property SubTickCount: Integer read FSubTickCount write SetSubTickCount default 0;
    /// <summary>눈금 색. <c>clNone</c>(기본)이면 테마를 따릅니다.</summary>
    property TickColor: TColor read FTickColor write SetTickColor default clNone;
    /// <summary>
    ///   현재값 표시 서식. <c>Format</c> 문자열이며 인자는 정수 하나입니다.
    ///   기본 <c>'%d'</c>. 예: <c>'%d%%'</c>.
    /// </summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;

    /// <summary>
    ///   값이 바뀔 때 발생합니다. 끌고 있는 <b>동안에도</b> 계속 옵니다.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    // inherited
    /// <summary>주의: <b>기본이 True 다</b> — 슬라이더는 <b>바탕 위에 얹히는 것</b>이지
    ///   바탕이 아니다. 조상의 기본값(False)을 그대로 두면 부모가 <c>Theme('bg')</c> 가 아닌
    ///   토큰으로 칠할 때마다 <b>슬라이더 자리에만 색이 다른 네모</b>가 남는다
    ///   (상태표시줄의 확대/축소 슬라이더 등).</summary>
    property Transparent default True;
    property TabOrder;
    property TabStop;
  end;

  /// <summary>
  ///   D2D 스크롤바. 독립 컨트롤로 다른 컴포넌트에 배치하여 재사용.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TScrollBar = class(TCustomControl, IAccessibleControl)
  private
    FCause: TScrollCause;
    FDragging: Boolean;
    FDragStartPos: Integer;
    FDragStartValue: Integer;
    FHintWnd: THintWindow;
    FHotArrow: TScrollBarPart;
    FHoverThumb: Boolean;
    FKind: TScrollBarKind;
    FLargeChange: Integer;
    FMarks: TScrollMarks;
    FMax: Integer;
    FMin: Integer;
    FMouseOver: Boolean;
    FPageSize: Integer;
    FPosition: Integer;
    FRepeatPart: TScrollBarPart;
    FRepeater: TScrollRepeater;
    { 사용자가 마우스 단추를, 글쇠를 누르고 있다 — 놓을 때 scEndScroll 을 보낸다 }
    FScrolling: Boolean;
    FKeyScrolling: Boolean;
    FSmallChange: Integer;

    FOnChange: TNotifyEvent;
    FOnMarkDraw: TScrollMarkDrawEvent;
    FOnScroll: TScrollEvent;
    FOnScrollHint: TScrollHintEvent;
    FOnScrollInfo: TScrollInfoEvent;

    procedure ArrowStep(APart: TScrollBarPart);
    procedure DoScrollInfo;
    procedure EndKeyScroll;
    { 누르고 있던 것을 놓았다. AAtThumb: 끌던 썸을 놓았다 }
    procedure EndUserScroll(AAtThumb: Boolean);
    function  GetThumbRect: TRect;
    function  GetTrackLength: Integer;
    function  GetThumbLength: Integer;
    procedure RepeatStep(ASender: TObject);
    procedure RepeatWhilePressed(APart: TScrollBarPart);
    procedure SetMarks(const AValue: TScrollMarks);
    procedure SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
    procedure StartRepeat(APart: TScrollBarPart);
    procedure StopRepeat;
    procedure UpdateScrollHint;
    { 사용자가 APosition 으로 옮기려 한다: 처리기에 묻고, 처리기가 정한 자리로 옮긴다 }
    procedure UserScroll(ACode: TScrollCode; ACause: TScrollCause; APosition: Integer);
    /// <summary>공용 렌더러(TScrollBarRenderer)에 넘길 상태 스냅샷.
    ///   Min/Max/Position/PageSize 를 ContentSize/ViewSize/Offset 으로 환산한다.</summary>
    function  BarState: TScrollBarState;
    procedure SetKind(AValue: TScrollBarKind);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPageSize(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure CancelPointerTracking; override;
    procedure DoExit; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>방향키·PageUp/PageDown·Home/End 를 이 컨트롤이 받는다(윈도우 스크롤바와 같다).</summary>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    /// <summary>사용자가 스크롤바를 움직였다. 여기서 <see cref="OnScroll"/> 을 부른다.</summary>
    /// <param name="ScrollCode">무엇으로 움직였는지.</param>
    /// <param name="ScrollPos">옮겨 갈 자리. 바꾸면 그 자리로 간다.</param>
    procedure Scroll(ScrollCode: TScrollCode; var ScrollPos: Integer); virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>자리와 범위를 한 번에 정한다. 자리는 새 범위 안으로 맞춘다(SBM_SETRANGE·SBM_SETPOS).</summary>
    procedure SetParams(APosition, AMin, AMax: Integer);

    // IAccessibleControl — 스크롤바는 UIA RangeValue 패턴(값 조정 가능)을 지원.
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

    /// <summary>현재 스크롤 상태 묶음(원인·위치·범위). 이벤트에 넘기는 값과 동일합니다.</summary>
    function  ScrollInfo: TScrollEventInfo;

    /// <summary>맨 처음(Min)으로 이동합니다.</summary>
    procedure ScrollToHome;
    /// <summary>맨 끝(Max)으로 이동합니다.</summary>
    procedure ScrollToEnd;
    /// <summary>지정 위치로 이동합니다. 범위를 벗어나면 자동으로 잘립니다.</summary>
    /// <param name="APos">목표 위치.</param>
    procedure ScrollToPos(APos: Integer);

    /// <summary>
    ///   스크롤 힌트 창을 지정 텍스트로 띄웁니다(썸 옆에 배치). 빈 문자열이면 감춥니다.
    ///   썸을 드래그하는 동안에는 <c>OnScrollHint</c> 로 자동 호출됩니다.
    /// </summary>
    /// <param name="AText">표시할 텍스트.</param>
    procedure ShowScrollHint(const AText: string);
    /// <summary>스크롤 힌트 창을 감춥니다.</summary>
    procedure HideScrollHint;

  published
    { 주의: Marks(TScrollMarks = TArray<T>)는 <b>동적 배열이라 DFM 스트리밍 불가</b> —
      public 에 둔다. 나머지는 단순 타입/of object 이벤트라 올릴 수 있다.
      Position 은 Min/Max/PageSize 로 클램프되므로 선언(=스트리밍) 순서가 뒤여야 한다. }
    /// <summary>가로·세로 방향.</summary>
    property Kind: TScrollBarKind read FKind write SetKind default sbVertical;
    /// <summary>트랙 빈 곳 클릭 시 이동량. 0(기본)이면 <c>PageSize</c> 를 씁니다.</summary>
    property LargeChange: Integer read FLargeChange write FLargeChange default 0;
  public
    { 동적 배열 — 스트리밍 불가, 런타임 전용. }
    /// <summary>
    ///   트랙에 표시할 위치 마커. <c>Min</c>~<c>Max</c> 와 같은 좌표계로 지정합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 동적 배열이라 <c>.dfm</c> 에 실리지 않습니다 — 코드로 채우십시오.
    ///   검색 결과·오류 줄 위치를 스크롤바에 표시할 때 씁니다.
    /// </remarks>
    property Marks: TScrollMarks read FMarks write SetMarks;
  published
    /// <summary>스크롤 범위의 끝 값.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>스크롤 범위의 시작 값.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   한 화면에 보이는 양. 썸의 <b>길이</b>가 이 값으로 정해집니다.
    /// </summary>
    /// <remarks>주의: <see cref="Position"/> 의 상한은 <c>Max</c> 가 아니라 <c>Max - PageSize</c> 입니다.</remarks>
    property PageSize: Integer read FPageSize write SetPageSize default 10;
    /// <summary>
    ///   현재 스크롤 위치. <see cref="Min"/>~<c>Max - PageSize</c> 로 보정해 담습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>.dfm</c> 은 선언 순서대로 읽으므로 이 프로퍼티는 <c>Min</c>/<c>Max</c>/<c>PageSize</c>
    ///   <b>뒤에</b> 선언돼야 클램프가 맞습니다.
    /// </remarks>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>화살표 버튼 1회 이동량(자동반복 1스텝). 기본 1.</summary>
    property SmallChange: Integer read FSmallChange write FSmallChange default 1;

    /// <summary>
    ///   위치가 바뀔 때 발생합니다. 원인까지 알아야 하면 <see cref="OnScrollInfo"/> 를 쓰십시오.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   사용자가 움직일 때 <b>자리가 바뀌기 전</b>에 발생합니다. <c>Position</c> 은 아직 옛 자리이고
    ///   <c>ScrollPos</c> 가 옮겨 갈 자리입니다 — 바꾸면 그 자리로 갑니다. 그 뒤 자리가 실제로 바뀌었으면
    ///   <see cref="OnChange"/> 가 옵니다.
    /// </summary>
    /// <remarks>
    ///   놓으면 <c>scEndScroll</c> 이 옵니다. 끝에 닿아 자리가 그대로여도 발생합니다.
    ///   주의: 코드에서 <see cref="Position"/> 을 바꾼 것에는 오지 않습니다.
    /// </remarks>
    property OnScroll: TScrollEvent read FOnScroll write FOnScroll;
    /// <summary>스크롤바에 직접 그릴 기회를 주는 콜백(썸 앞/뒤 2단계).</summary>
    property OnScrollBarDraw: TScrollMarkDrawEvent read FOnMarkDraw write SetOnMarkDraw;
    /// <summary>위치가 바뀔 때마다 원인·위치와 함께 호출됩니다.</summary>
    property OnScrollInfo: TScrollInfoEvent read FOnScrollInfo write FOnScrollInfo;
    /// <summary>스크롤 위치의 힌트 텍스트를 묻습니다(드래그 중 자동 호출).</summary>
    property OnScrollHint: TScrollHintEvent read FOnScrollHint write FOnScrollHint;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  /// 스크롤 힌트 창과 스크롤바 사이 간격(px).
  SCROLLBAR_HINT_GAP = 6;

{$REGION 'TProgressBar'}

constructor TProgressBar.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := 20;
  FMin := 0;
  FStep := 10;
  FMax := 100;
  FPosition := 0;
  FShownFraction := 0;
  FKind := pbkBar;

  { 값 변경을 흘려보내는 것이 기본 — 진행바는 값이 튀면 눈에 거슬린다. }
  FAnimateValue := True;
  FValueAnimMs := 400;
  FFillColor := clNone;
  FFillColor2 := clNone;
  FTrackColor := clNone;

  { 시각 효과는 꺼진 상태가 기본 — 켜지 않으면 효과 없이 그려지고 타이머도 안 돈다. }
  FGlowColor := clNone;
  FGlowIntensity := 0;
  FShinePos := 0;
  FShineSpeed := 1600;
  FShowShine := False;
end;


procedure TProgressBar.SetMax(AValue: Integer);
begin
  if AValue < FMin then
    AValue := FMin;

  if FMax <> AValue then
  begin
    FMax := AValue;
    if FPosition > FMax then
      FPosition := FMax;

    { 범위가 바뀌면 같은 Position 이라도 진행률이 달라진다 — 흘리지 않고 즉시 맞춘다. }
    TAnimEngine.Cancel(FValueAnim);
    FShownFraction := TargetFraction;
    Invalidate;
  end;
end;

procedure TProgressBar.SetMin(AValue: Integer);
begin
  if AValue > FMax then
    AValue := FMax;

  if FMin <> AValue then
  begin
    FMin := AValue;
    if FPosition < FMin then
      FPosition := FMin;

    { 범위가 바뀌면 같은 Position 이라도 진행률이 달라진다 — 흘리지 않고 즉시 맞춘다. }
    TAnimEngine.Cancel(FValueAnim);
    FShownFraction := TargetFraction;
    Invalidate;
  end;
end;

procedure TProgressBar.StepIt;
begin
  var LNext := FPosition + FStep;
  if (LNext > FMax) and (FMax > FMin) then
  begin
    LNext := FMin + (LNext - FMin) mod (FMax - FMin);
  end;

  Position := LNext;
end;

procedure TProgressBar.StepBy(ADelta: Integer);
begin
  Position := FPosition + ADelta;
end;

procedure TProgressBar.SetPosition(AValue: Integer);
var
  LSelf: TProgressBar;
  LFrom: Single;
  LTo: Single;
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition = AValue then
  begin
    Exit;
  end;

  LFrom := FShownFraction;

  { 주의: 진행률은 아무도 포커스를 주지 않는 자리라, 알리지 않으면 스크린리더가
    "얼마나 남았나"에 영원히 답하지 못한다. 값이 실제로 바뀐 이 자리에서만 보낸다
    (애니메이션은 FShownFraction 만 움직이므로 여기로 흘러오지 않는다). }
  var LUIAOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FPosition);

  LTo := TargetFraction;

  { 값이 없는 동안(불확정)이나 흘리지 않기로 한 경우엔 그 자리에서 맞춘다. }
  if FIndeterminate or not FAnimateValue or (csDesigning in ComponentState) then
  begin
    FShownFraction := LTo;
    Invalidate;

    Exit;
  end;

  { 주의: 진행 중이던 값 이동만 끊는다 — 이 컨트롤은 마퀴·샤인에도 타이머를 쓰므로
    대상 전체를 멈추면 그쪽까지 죽는다. }
  TAnimEngine.Cancel(FValueAnim);

  LSelf := Self;
  FValueAnim := TAnimEngine.Start(Self, FValueAnimMs, ekOutCubic,
    procedure(AProgress: Single)
    begin
      LSelf.FShownFraction := LerpSingle(LFrom, LTo, AProgress);
    end);
end;

function TProgressBar.TargetFraction: Single;
begin
  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit(0);
  end;

  Result := EnsureRange((FPosition - FMin) / LRange, 0.0, 1.0);
end;

function TProgressBar.Fraction: Single;
begin
  { 주의: 그리기는 <b>표시값</b>을 쓴다 — Position 을 그대로 쓰면 값이 튄다.
    백분율 글자도 이걸 따라가야 막대와 숫자가 따로 놀지 않는다. }
  Result := EnsureRange(FShownFraction, 0.0, 1.0);
end;

function TProgressBar.PercentText: string;
begin
  Result := Format('%.0f%%', [Fraction * 100]);
end;

procedure TProgressBar.FillProgress(const ARect: TRect; ARadius: Integer; AAccent: TColor);
begin
  if ARect.Width <= 0 then
  begin
    Exit;
  end;

  if FillEndColor = clNone then
  begin
    if ARadius > 0 then
    begin
      D2D.FillRoundRect(ARect, ARadius, AAccent);
    end
    else
    begin
      D2D.FillRect(ARect, AAccent);
    end;

    Exit;
  end;

  { 가로 그라디언트 — AVertical=False. }
  if ARadius > 0 then
  begin
    D2D.FillGradientRoundRect(ARect, ARadius, AAccent, FillEndColor, False);
  end
  else
  begin
    D2D.FillGradientRect(ARect, AAccent, FillEndColor, False);
  end;
end;

function TProgressBar.StateColor(out AColor: TColor): Boolean;
begin
  Result := FState <> pbsNormal;
  if Result then
    AColor := if FState = pbsError then Theme('status.danger') else Theme('status.warning');
end;

function TProgressBar.FillEndColor: TColor;
begin
  Result := if FState = pbsNormal then FFillColor2 else clNone;
end;

procedure TProgressBar.SetState(AValue: TProgressBarState);
begin
  if FState = AValue then
    Exit;

  FState := AValue;
  Invalidate;
end;

procedure TProgressBar.SetFillColor(AValue: TColor);
begin
  if FFillColor = AValue then
  begin
    Exit;
  end;

  FFillColor := AValue;
  Invalidate;
end;

procedure TProgressBar.SetFillColor2(AValue: TColor);
begin
  if FFillColor2 = AValue then
  begin
    Exit;
  end;

  FFillColor2 := AValue;
  Invalidate;
end;

procedure TProgressBar.SetTrackColor(AValue: TColor);
begin
  if FTrackColor = AValue then
  begin
    Exit;
  end;

  FTrackColor := AValue;
  Invalidate;
end;

procedure TProgressBar.SetIndeterminate(AValue: Boolean);
begin
  if FIndeterminate = AValue then
  begin
    Exit;
  end;

  FIndeterminate := AValue;
  FMarqueePos := 0;
  UpdateMarqueeTimer;
  Invalidate;
end;

function TProgressBar.GetStyle: TProgressBarStyle;
begin
  Result := if FIndeterminate then pbstMarquee else pbstNormal;
end;

procedure TProgressBar.SetStyle(AValue: TProgressBarStyle);
begin
  SetIndeterminate(AValue = pbstMarquee);
end;

procedure TProgressBar.SetOrientation(AValue: TProgressBarOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetKind(AValue: TProgressBarKind);
begin
  if FKind = AValue then
  begin
    Exit;
  end;

  FKind := AValue;
  Invalidate;
end;

procedure TProgressBar.SetShowText(AValue: Boolean);
begin
  if FShowText = AValue then
  begin
    Exit;
  end;

  FShowText := AValue;
  Invalidate;
end;

{ 주의: 타이머는 Indeterminate 인 동안에만 돈다. 항상 켜 두면 화면에 진행바가 여럿인 폼에서
  아무것도 움직이지 않는데 60fps 로 다시 그린다. }
procedure TProgressBar.UpdateMarqueeTimer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  { 흐르는 막대(Indeterminate)와 샤인 띠가 같은 타이머를 쓴다 — 둘 중 하나만 켜도 돈다. }
  if FIndeterminate or FShowShine then
  begin
    SetTimer(Handle, TIMER_ID, FRAME_INTERVAL, nil);
  end
  else
  begin
    KillTimer(Handle, TIMER_ID);
  end;
end;

procedure TProgressBar.CreateWnd;
begin
  inherited;
  UpdateMarqueeTimer;
end;

procedure TProgressBar.DestroyWnd;
begin
  KillTimer(Handle, TIMER_ID);
  inherited;
end;

procedure TProgressBar.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID <> TIMER_ID then
  begin
    inherited;
    Exit;
  end;

  { 0 → 1 을 약 1.4초에 한 바퀴. 넘치면 되감는다. }
  FMarqueePos := FMarqueePos + 0.012;
  if FMarqueePos > 1.0 then
  begin
    FMarqueePos := FMarqueePos - 1.0;
  end;

  { 샤인은 ShineSpeed(ms) 에 한 바퀴 — 프레임 간격에서 증분을 역산한다.
    상수 증분으로 두면 속도 프로퍼티가 무의미해진다. }
  if FShowShine and (FShineSpeed > 0) then
  begin
    FShinePos := FShinePos + FRAME_INTERVAL / FShineSpeed;
    if FShinePos > 1.0 then
    begin
      FShinePos := FShinePos - 1.0;
    end;
  end;

  Invalidate;
end;

procedure TProgressBar.PaintFillEffects(const AFillRect: TRect; ARadius: Integer; AAccent: TColor);
begin
  if AFillRect.Width <= 0 then
  begin
    Exit;
  end;

  var LGlowCol := FGlowColor;
  if LGlowCol = clNone then
  begin
    LGlowCol := AAccent;
  end;

  var LWantGlow := FGlowIntensity > 0;
  if not (LWantGlow or FShowShine) then
  begin
    Exit;
  end;

  { 주의: 가산 합성 — 겹치는 부분이 더해져 밝아진다. 이게 없으면 알파만 진해질 뿐
    '빛나는' 느낌이 나지 않는다. D2D 1.1 을 못 얻으면 False 가 오지만 그때도
    형태는 그대로 그려진다(밝기만 덜하다). }
  var LAdditive := D2D.BeginAdditive;
  try
    { 진행분 밖으로 빛이 새지 않게 자른다 — 트랙 모양을 그대로 따른다. }
    D2D.PushClip(AFillRect);
    try
      if LWantGlow then
      begin
        { 진행분 오른쪽 끝(진행이 '살아 있는' 지점)에 가장 밝은 점을 둔다. }
        var LR := System.Math.Max(AFillRect.Height, MulDiv(12, CurrentPPI, 96));
        D2D.FillGlow(AFillRect.Right, AFillRect.Top + AFillRect.Height div 2,
          LR, LGlowCol, FGlowIntensity);
      end;

      if FShowShine then
      begin
        { 샤인 띠 — 좁은 세로 글로우가 왼쪽에서 오른쪽으로 지나간다.
          띠 폭은 높이에 비례시켜 굵기가 컨트롤 크기를 따라간다. }
        var LBandR := System.Math.Max(AFillRect.Height, MulDiv(10, CurrentPPI, 96));
        var LX := AFillRect.Left + Round((AFillRect.Width + LBandR * 2) * FShinePos) - LBandR;
        D2D.FillGlow(LX, AFillRect.Top + AFillRect.Height div 2, LBandR, clWhite, 0.45);
      end;
    finally
      D2D.PopClip;
    end;
  finally
    if LAdditive then
    begin
      D2D.EndAdditive;
    end;
  end;
end;

procedure TProgressBar.SetGlowColor(AValue: TColor);
begin
  if FGlowColor <> AValue then
  begin
    FGlowColor := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetGlowIntensity(AValue: Single);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue > 1 then
  begin
    AValue := 1;
  end;

  if FGlowIntensity <> AValue then
  begin
    FGlowIntensity := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetShineSpeed(AValue: Integer);
begin
  if AValue < FRAME_INTERVAL then
  begin
    AValue := FRAME_INTERVAL;   { 프레임보다 빠를 수는 없다 }
  end;

  if FShineSpeed <> AValue then
  begin
    FShineSpeed := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetShowShine(AValue: Boolean);
begin
  if FShowShine <> AValue then
  begin
    FShowShine := AValue;
    UpdateMarqueeTimer;   { 타이머를 켜거나 끈다 }
    Invalidate;
  end;
end;

{ 막대형(사각/캡슐/분절) 공통 렌더. AFraction 은 0~1. }
procedure TProgressBar.DrawTrack(const ARect: TRect; AFraction: Single);
begin
  var LRadius := 0;
  if FKind = pbkRounded then
  begin
    { 캡슐 = 반지름이 높이의 절반 }
    LRadius := ARect.Height div 2;
  end;

  { 상태 산정 — 트랙(일반/비활성). 사각형일 때는 기존처럼 StyleFillBox 를 태워
    스타일 오버라이드가 그대로 먹게 한다(회귀 0). 라운드는 스타일 박스가 없으므로 직접 채운다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 라운드(캡슐) 트랙도 StyleFillBox 로 통일 — 이전엔 각진 트랙만 스타일 오버라이드를
    받고 캡슐/분절은 리터럴 Theme 로 직접 채워 스타일시트가 못 먹었다.
    ADefRadius 로 반지름을 넘기면 모서리 삼각형 부모색 처리까지 같이 얻는다(회귀 0 — 오늘
    쓰는 값은 그대로 Theme('control.bg')). }
  { 프로퍼티가 지정돼 있으면 스타일/테마보다 우선한다(프로퍼티 > 시트 > 테마). }
  if FTrackColor <> clNone then
  begin
    if LRadius > 0 then
    begin
      D2D.FillRoundRect(ARect, LRadius, FTrackColor);
    end
    else
    begin
      D2D.FillRect(ARect, FTrackColor);
    end;
  end
  else
  begin
    StyleFillBox(ARect, LStyle, Theme('control.bg'), LRadius);
  end;

  { 진행분 채움 — "달성됨" 의미라 캘린더/스케줄러의 "오늘" 표시와 같은 ssChecked 로 매핑 }
  var LAccent: TColor;
  if StateColor(LAccent) then
  else
  if FFillColor <> clNone then
  begin
    LAccent := FFillColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LAccent);
  end;

  if FIndeterminate then
  begin
    { 흐르는 막대 — 폭의 30% 짜리 조각이 왼쪽에서 오른쪽으로 지나간다.
      트랙 밖으로 나가는 부분은 잘라서(클램프) 튀어나오지 않게 한다. }
    var LChunk := System.Math.Max(1, Round(ARect.Width * 0.3));
    var LX := ARect.Left + Round((ARect.Width + LChunk) * FMarqueePos) - LChunk;
    var LFill := Rect(System.Math.Max(ARect.Left, LX), ARect.Top,
      System.Math.Min(ARect.Right, LX + LChunk), ARect.Bottom);

    if LFill.Width > 0 then
    begin
      FillProgress(LFill, LRadius, LAccent);
      PaintFillEffects(LFill, LRadius, LAccent);
    end;
  end
  else
  if FKind = pbkSegmented then
  begin
    { 분절 — 96DPI 기준 블록 10px + 간격 4px }
    var LBlock := MulDiv(10, CurrentPPI, 96);
    var LGap := MulDiv(4, CurrentPPI, 96);
    var LStep := LBlock + LGap;
    var LCount := System.Math.Max(1, ARect.Width div LStep);
    var LOn := Round(LCount * AFraction);

    for var I := 0 to LCount - 1 do
    begin
      if I >= LOn then
      begin
        Break;
      end;

      var LX := ARect.Left + I * LStep;
      var LBlockRect := Rect(LX, ARect.Top, System.Math.Min(LX + LBlock, ARect.Right), ARect.Bottom);

      { 주의: 블록마다 그라디언트를 새로 그리면 칸마다 같은 색이 반복돼 띠가 끊겨 보인다.
        전체 띠에서 이 블록 자리의 색을 뽑아 단색으로 칠해야 이어져 보인다. }
      if FillEndColor = clNone then
      begin
        D2D.FillRect(LBlockRect, LAccent);
      end
      else
      begin
        var LSpan := System.Math.Max(1, ARect.Width);
        D2D.FillRect(LBlockRect,
          LerpColor(LAccent, FillEndColor, (LX - ARect.Left + LBlock / 2) / LSpan));
      end;
    end;
  end
  else
  begin
    var LFillW := Round(ARect.Width * AFraction);
    if LFillW > 0 then
    begin
      var LFill := Rect(ARect.Left, ARect.Top, ARect.Left + LFillW, ARect.Bottom);
      FillProgress(LFill, LRadius, LAccent);
      PaintFillEffects(LFill, LRadius, LAccent);
    end;
  end;

  { 테두리 — 배경과 같은 이유로 StyleDrawBorder 로 통일. 미지정 시 기존 Theme('border')
    폴백 = 회귀 0. }
  StyleDrawBorder(ARect, LStyle, Theme('border'), 1.0, LRadius);
end;

{ 원형 링 — 두께는 짧은 변의 1/6, 12시에서 시계 방향으로 채운다. }
procedure TProgressBar.DrawRing(const ARect: TRect; AFraction: Single; const AText: string);
begin
  var LSize := System.Math.Min(ARect.Width, ARect.Height);
  if LSize <= 0 then
  begin
    Exit;
  end;

  var LThick := System.Math.Max(2, LSize div 6);
  var LCX := ARect.Left + ARect.Width div 2;
  var LCY := ARect.Top + ARect.Height div 2;
  var LR := (LSize - LThick) div 2;

  var LTrackColor: TColor;
  var LFillColor: TColor;
  var LRingTextFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Bg, Theme('control.bg'), LTrackColor);
  if not StateColor(LFillColor) then
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LFillColor);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LRingTextFg);

  D2D.DrawArc(LCX, LCY, LR, 0, 360, LTrackColor, 1.0, LThick);

  if FIndeterminate then
  begin
    { 값이 없으므로 90도짜리 호가 돈다. }
    D2D.DrawArc(LCX, LCY, LR, -90 + FMarqueePos * 360, 90, LFillColor, 1.0, LThick);
  end
  else
  if AFraction > 0 then
  begin
    D2D.DrawArc(LCX, LCY, LR, -90, AFraction * 360, LFillColor, 1.0, LThick);
  end;

  if AText <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(ARect, AText, taCenter, LRingTextFg);
  end;
end;

function TProgressBar.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TProgressBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LRect := ClientRect;
  var LFraction := Fraction;

  { Indeterminate 중에는 값이 없으므로 백분율을 쓰지 않는다 — 0% 로 굳어 보이면 거짓말이다. }
  var LText := '';
  if FShowText and not FIndeterminate then
  begin
    LText := PercentText;
  end;

  { 주의: <b>어느 모양이든 <u>먼저 지운다</u>.</b> 안 지우면
    트랙이 클라이언트 영역을 <b>다 덮지 않는 모양</b>에서 안 칠한 자리가 그대로 남는다 —
    D2D 표면의 초기값이라 <b>검게</b> 보인다. <c>pbkRounded</c> 의 둥근 <b>네 귀퉁이</b>,
    <c>pbkSegmented</c> 의 블록 사이 틈이 그 자리다.
    <c>pbkBar</c> 는 트랙이 전부를 덮어 드러나지 않을 뿐이다.
    주의: 비용은 없다시피 하다 — 채우기 한 번이고, 어차피 그 위에 트랙을 덮는다. }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  if FKind = pbkRing then
  begin
    DrawRing(LRect, LFraction, LText);
  end
  else
  begin
    if FOrientation = pbVertical then
    begin
      { 가로로 누운 막대를 왼쪽으로 돌려 세운다 — 왼쪽 끝이 바닥이 된다 }
      var LMiddle := LRect.Height / 2;
      D2D.RotateAround(LMiddle, LMiddle, -90);
      try
        DrawTrack(Rect(0, 0, LRect.Height, LRect.Width), LFraction);
      finally
        D2D.PopTransform;
      end;
    end
    else
    begin
      DrawTrack(LRect, LFraction);
    end;

    if LText <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      var LTrackTextFg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LTrackTextFg);
      D2D.DrawTextRect(LRect, LText, taCenter, LTrackTextFg);
    end;
  end;
end;

procedure TProgressBar.ThemeChanged;
begin
  Invalidate;
end;

function TProgressBar.UIARole: TUIARole;
begin
  Result := urProgressBar;
end;

function TProgressBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TProgressBar.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TProgressBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TProgressBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TProgressBar.UIAInvoke;
begin
  // 진행바는 Invoke 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TProgressBar.UIAToggle;
begin
  // 진행바는 Toggle 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TProgressBar.UIASetValue(const AValue: string);
begin
  // 진행바는 Value 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TProgressBar.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TProgressBar.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TProgressBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TProgressBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TProgressBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TProgressBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TProgressBar.UIARange: TUIARange;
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

procedure TProgressBar.UIARangeSetValue(const AValue: Double);
begin
  // 진행바는 읽기 전용 — 값 변경 무동작.
end;

function TProgressBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TProgressBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  { 썸은 트랙(4px)에 비해 작게(10) 둔다 — 크면 줄이 촘촘한 설정 창에서 혼자 커 보인다.
    주의: <b>썸 크기를 바꿀 때 헤일로(SLD_GLOW_*)도 함께 바꾼다</b> — 헤일로 반경은
      <c>LOuterMax</c>(컨트롤 높이)에 걸려 이미 잘려 있어서, 썸만 줄이면 그 자리를
      헤일로가 그대로 메워 바깥 지름이 달라지지 않는다. }
  SLD_THUMB_W    = 10;
  SLD_THUMB_H    = 18;
  SLD_TRACK_H    = 4;

  { −/+ 를 누르고 있을 때 — 첫 되풀이까지의 뜸(ms)과 그 뒤의 간격(ms).
    주의: 윈도우의 키 반복(기본 250ms/30ms)과 비슷하게 둔다 — 사용자의 손은 그 리듬에 익어 있다. }
  SLD_SPIN_DELAY_MS  = 400;
  SLD_SPIN_REPEAT_MS = 60;
  /// <summary>썸 바깥에 그려지는 링의 최대 두께(96DPI 논리 px).
  ///   테두리 1px, 포커스 링 2px 중 큰 값.</summary>
  SLD_RING_W     = 2;
  { 썸 표현별 바깥 여유(96DPI 논리 px). TrackMargin 이 이만큼 트랙 양끝을 비운다. }
  SLD_GLOW_IN    = 3;   // 헤일로 안쪽 겹
  SLD_GLOW_OUT   = 4;   // 헤일로 바깥 겹 — SLD_THUMB_W 와 함께 내렸다(위 주석)
  SLD_RING_THICK = 3;   // thmRing 의 링 두께
  SLD_SHADOW_R   = 3;   // thmShadow 가 아래로 번지는 거리
  /// <summary>트랙 좌우 여백 — 썸 반지름 + 바깥 링 두께.
  ///   썸 반지름만 반영하면 Position 이 Min/Max 일 때 테두리·포커스 링이
  ///   컨트롤 경계에 잘린다.</summary>
  SLD_MARGIN     = SLD_THUMB_W div 2 + SLD_RING_W;

{$ENDREGION}

{$REGION 'TSlider'}

function TSlider.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%d');
end;

constructor TSlider.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  TabStop := True;
  Width := 200;
  Height := 24;
  FMin := 0;
  FMax := 100;
  FPosition := 0;

  { 외형 기본값은 기존 상수와 같게 둔다(회귀 0) — 원형 썸 14px, 트랙 4px, 색은 테마 폴백. }
  FFillColor := clNone;
  FFillMode := sfmFromMin;
  FFillOrigin := 0;
  FThumbColor := clNone;
  FThumbShape := stsCircle;
  FThumbSize := SLD_THUMB_W;
  FTrackColor := clNone;
  FTrackHeight := SLD_TRACK_H;

  { 장식은 전부 꺼진 상태가 기본 — 켜지 않으면 트랙+썸만 그린다. }
  FCaptionPos := scpTop;
  FLabelMode := slmNone;
  FShowFullTrack := True;
  FThumbStyle := thmGlow;
  FTrackStyle := trkFlat;
  FShowSpinButtons := False;
  FSpinHot := -1;
  FSpinPressed := -1;
  FSpinStep := 1;
  FCompactMode := False;
  FShowTickLabels := False;
  FShowTicks := False;
  FShowValue := False;
  FValuePos := svpRight;
  FSubTickCount := 0;
  FTickColor := clNone;
  FTickCount := 10;
  FValueFormat := '%d';
end;

function TSlider.ValueText: string;
begin
  if FValueFormat = '' then
  begin
    Result := IntToStr(FPosition);
    Exit;
  end;

  { 서식이 인자와 안 맞아도 슬라이더가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
  try
    Result := Format(FValueFormat, [FPosition]);
  except
    on E: EConvertError do
    begin
      Result := IntToStr(FPosition);
    end;
  end;
end;

function TSlider.DecorParams: TSliderDecorParams;
begin
  Result := Default(TSliderDecorParams);
  Result.Caption := Caption;
  Result.CaptionPos := FCaptionPos;
  Result.ShowValue := FShowValue;
  Result.ValueText := ValueText;
  Result.LabelMode := FLabelMode;
  Result.ShowSpinButtons := FShowSpinButtons;
  Result.SpinHot := FSpinHot;
  Result.SpinPressed := FSpinPressed;
  Result.ShowTicks := FShowTicks;
  Result.Compact := FCompactMode;
  Result.ShowTickLabels := FShowTickLabels;
  Result.TickCount := FTickCount;
  Result.SubTickCount := FSubTickCount;
  Result.FontName := Font.Name;
  Result.FontSize := Font.Size;
  Result.PPI := FCurrentPPI;
  Result.Horizontal := FOrientation = sldHorizontal;
  { 주의: 눈금을 썸과 같은 자리에 놓으려면 여백을 알려 줘야 한다 — 안 넘기면 눈금이 띠 전체에
    퍼져 썸 중심이 눈금선을 비껴간다. }
  Result.TrackMargin := TrackMargin;

  { 값 말풍선 — 트랙·채움·썸과 같이 <b>부분 스타일</b>을 먼저 본다. 시트가
    TSlider::value 를 주면 그 색, 없으면 테마의 툴팁 토큰으로 떨어진다.
    주의: Theme() 만 부르면 시트로는 바꿀 수 없는 색이 하나 생긴다 — 같은 컨트롤 안에서
    트랙만 시트를 따르고 말풍선은 안 따르면 테마를 갈아 끼웠을 때 여기만 튄다. }
  Result.ValuePos := FValuePos;
  Result.ValueTipDir := FValueTipDir;

  var LValueStyle := ResolvedPartStyle('value', ssNormal);
  ResolveStyleColor(LValueStyle.Bg, Theme('tooltip.bg'), Result.ValueBg);
  ResolveStyleColor(LValueStyle.BorderColor, Theme('tooltip.border'), Result.ValueBorder);
  ResolveStyleColor(LValueStyle.Fg, Theme('tooltip.fg'), Result.ValueFg);

  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), Result.TextColor);
  Result.ButtonColor := Result.TextColor;

  Result.TickColor := FTickColor;
  if Result.TickColor = clNone then
  begin
    { 주의: 눈금선은 <b>자</b>다 — 테두리보다 더 물러서야 값과 썸이 먼저 보인다. }
    Result.TickColor := Theme('border.subtle');
  end;

  { 주의: 눈금 값은 본문보다 <b>한 단계 흐리게</b> — 읽히되 앞에 나서지 않는다. }
  Result.TickLabelColor := Theme('text.secondary');
end;

function TSlider.TrackBounds: TRect;
begin
  Result := TSliderDecor.Layout(D2D, ClientRect, DecorParams).Track;
end;

function TSlider.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TSlider.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  RepaintSlider;
end;

procedure TSlider.SetCaptionPos(AValue: TSliderCaptionPos);
begin
  if FCaptionPos <> AValue then
  begin
    FCaptionPos := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetLabelMode(AValue: TSliderLabelMode);
begin
  if FLabelMode <> AValue then
  begin
    FLabelMode := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetShowSpinButtons(AValue: Boolean);
begin
  if FShowSpinButtons <> AValue then
  begin
    FShowSpinButtons := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetCompactMode(AValue: Boolean);
begin
  if FCompactMode = AValue then
  begin
    Exit;
  end;

  FCompactMode := AValue;
  Invalidate;
end;

procedure TSlider.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    RepaintSlider;
  end;
end;

{ 슬라이더의 상태 판정 — 드래그 > 포커스 > 비활성 > 일반.
  주의: <b>유닛 함수로 둔다</b>: TControlStyleState 는 Vcl.Style 소속인데 이 유닛은 그것을
  implementation 에서만 uses 한다. 클래스 메서드로 두면 선언부(interface)에서
  타입이 보이지 않아 E2003 이 난다. 판정을 한 곳에 모으는 목적에는 이걸로 충분하다. }
function SliderStateOf(const AEnabled, ADragging, AFocused: Boolean;
  const AHover: Boolean = False): TControlStyleState;
begin
  Result := ssNormal;
  if not AEnabled then
  begin
    Result := ssDisabled;
  end
  else
  if ADragging then
  begin
    Result := ssPressed;
  end
  else
  if AFocused then
  begin
    Result := ssFocus;
  end
  else
  if AHover then
  begin
    { 주의: <b>손잡이에도 호버가 있어야 한다</b> — 잡을 수 있는 물건인데 마우스를 올려도
      반응이 없으면, FHoverThumb 로 호버를 그리는 TScrollBar 옆에서 슬라이더만 죽어 보인다.
      주의: 눌림·포커스가 이긴다 — 끄는 중에는 커서가 손잡이를 벗어나도 계속 잡고 있는 것이 맞다. }
    Result := ssHover;
  end;
end;

procedure TSlider.UpdateVisualState;
begin
  { 주의: 같은 상태면 ChangeVisualState 가 바로 빠져나온다 — 중복 호출을 걱정하지 않아도 된다.
    거꾸로, 상태가 바뀌는 자리마다 <b>빠짐없이</b> 불러야 한다. 한 곳이라도 빠지면
    그 경로에서만 전환이 안 걸려 "가끔 안 된다"가 된다. }
  ChangeVisualState(SliderStateOf(Enabled, FDragging, Focused));
end;

procedure TSlider.DoEnter;
begin
  inherited;

  UpdateVisualState;
end;

procedure TSlider.DoExit;
begin
  inherited;

  UpdateVisualState;
end;

function TSlider.TrackMargin: Integer;
begin
  { 표현이 반지름 바깥으로 얼마나 나가는지 — 그만큼 더 비운다. 안 그러면 최소/최대
    위치에서 헤일로·링·그림자가 컨트롤 가장자리에 잘린다. }
  var LReserve := SLD_RING_W;
  if FThumbShape = stsCircle then
  begin
    case FThumbStyle of
      thmGlow:
        begin
          LReserve := SLD_GLOW_OUT;
        end;
      thmRing:
        begin
          LReserve := SLD_RING_THICK;
        end;
      thmShadow:
        begin
          LReserve := SLD_SHADOW_R;
        end;
    end;
  end;

  { 주의: 여기서 ThumbRadius(줄어든 실제 반지름)를 쓰면 <b>무한 재귀</b>가 된다 —
    ThumbRadius → TrackBounds → DecorParams → TrackMargin → ThumbRadius.
    그리고 이 값은 DecorParams 로 넘어가 <b>눈금 위치</b>를 정하므로, 장식 레이아웃이
    확정되기 전에 알 수 있어야 한다. 지정 크기 기준으로 잡는다 — 썸이 줄어들면 양 끝에
    여유가 조금 더 남을 뿐이고, 썸과 눈금이 <b>같은 기준</b>을 쓰는 쪽이 훨씬 중요하다. }
  Result := MulDiv(FThumbSize div 2 + LReserve, FCurrentPPI, 96);
end;

procedure TSlider.SetThumbStyle(AValue: TSliderThumbStyle);
begin
  if FThumbStyle <> AValue then
  begin
    FThumbStyle := AValue;
    Invalidate;
  end;
end;

procedure TSlider.AlignTrackTo(const AControl: TControl);
begin
  if not Assigned(AControl) or (AControl.Parent <> Parent) then
  begin
    Exit;
  end;

  var LMargin := TrackMargin;
  SetBounds(AControl.Left - LMargin, Top, AControl.Width + LMargin * 2, Height);
end;

procedure TSlider.SetTrackStyle(AValue: TSliderTrackStyle);
begin
  if FTrackStyle <> AValue then
  begin
    FTrackStyle := AValue;
    Invalidate;
  end;
end;

procedure TSlider.SetShowFullTrack(AValue: Boolean);
begin
  if FShowFullTrack <> AValue then
  begin
    FShowFullTrack := AValue;
    Invalidate;
  end;
end;

procedure TSlider.SetShowTicks(AValue: Boolean);
begin
  if FShowTicks <> AValue then
  begin
    FShowTicks := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetValueTipDir(AValue: TValueTipDir);
begin
  if FValueTipDir <> AValue then
  begin
    FValueTipDir := AValue;
    { 주의: 뜬 채로 바뀌면 그 자리에서 뒤집는다 — 다음 끌기까지 기다릴 이유가 없다. }
    UpdateDragTip;
  end;
end;

procedure TSlider.SetValuePos(AValue: TSliderValuePos);
begin
  if FValuePos <> AValue then
  begin
    FValuePos := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetSubTickCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FSubTickCount <> AValue then
  begin
    FSubTickCount := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTickColor(AValue: TColor);
begin
  if FTickColor <> AValue then
  begin
    FTickColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTickCount(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FTickCount <> AValue then
  begin
    FTickCount := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.RepaintSlider;
begin
  Invalidate;
end;

procedure TSlider.SetFillColor(AValue: TColor);
begin
  if FFillColor <> AValue then
  begin
    FFillColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetFillMode(AValue: TSliderFillMode);
begin
  if FFillMode <> AValue then
  begin
    FFillMode := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetFillOrigin(AValue: Integer);
begin
  { 주의: 여기서 Min/Max 로 자르지 않는다 — .dfm 스트리밍은 알파벳 순이라 FillOrigin 이
    Min/Max <b>보다 먼저</b> 읽힌다. 그 시점의 범위(기본 0..100)로 자르면 -50 같은
    기준값이 조용히 0 이 된다. 자르는 일은 쓰는 쪽(그리기)에서 한다. }
  if FFillOrigin <> AValue then
  begin
    FFillOrigin := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbColor(AValue: TColor);
begin
  if FThumbColor <> AValue then
  begin
    FThumbColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbShape(AValue: TSliderThumbShape);
begin
  if FThumbShape <> AValue then
  begin
    FThumbShape := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbSize(AValue: Integer);
begin
  if AValue < 6 then
  begin
    AValue := 6;
  end;

  if FThumbSize <> AValue then
  begin
    { 주의: 썸 크기는 좌우 여백(LMargin)과 히트 판정(ThumbRect)에도 쓰인다 — 렌더만 갱신하면
      드래그 잡히는 위치가 어긋난다. 둘 다 FThumbSize 를 읽으므로 리페인트로 충분하다. }
    FThumbSize := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTrackColor(AValue: TColor);
begin
  if FTrackColor <> AValue then
  begin
    FTrackColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTrackHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FTrackHeight <> AValue then
  begin
    FTrackHeight := AValue;
    RepaintSlider;
  end;
end;

function TSlider.MainExtent: Integer;
begin
  { 주의: 장식을 뺀 트랙 영역 기준이다. Width/Height 를 그대로 쓰면 제목·현재값·
    ±버튼이 붙을 때 썸이 그 위로 넘어간다 — 렌더·히트테스트·UIA 가 전부 이 함수를 거치므로
    여기 한 곳이 트랙 기준이면 셋이 같이 맞는다. }
  var LTrack := TrackBounds;
  if FOrientation = sldVertical then
  begin
    Result := LTrack.Height;
  end
  else
  begin
    Result := LTrack.Width;
  end;
end;

procedure TSlider.SetOrientation(AValue: TSliderOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    RepaintSlider;
  end;
end;

function TSlider.PosFromPoint(AX, AY: Integer): Integer;
var
  LMargin, LTrackLen: Integer;
begin
  { 좌표는 클라이언트 기준으로 들어오므로 트랙 원점을 빼고 계산한다. }
  var LTrack := TrackBounds;

  { 주의: 그리기와 <b>같은 자</b>를 써야 한다 — 여기만 상수 SLD_MARGIN 을 쓰고 있어서
    ThumbSize·ThumbStyle 을 바꾸면 잡히는 자리가 보이는 썸에서 어긋났다. }
  LMargin := TrackMargin;
  LTrackLen := MainExtent - LMargin * 2;
  if LTrackLen <= 0 then
  begin
    Exit(FMin);
  end;

  if FOrientation = sldVertical then
  begin
    { 주의: 세로는 아래가 최소다 — 화면 y 는 아래로 증가하므로 거리를 뒤집는다.
      뒤집지 않으면 위로 끌수록 값이 작아져 볼륨 슬라이더의 통념과 반대가 된다. }
    Result := FMin + MulDiv((LTrack.Bottom - LMargin) - AY, FMax - FMin, LTrackLen);
  end
  else
  begin
    Result := FMin + MulDiv(AX - LTrack.Left - LMargin, FMax - FMin, LTrackLen);
  end;

  Result := EnsureRange(Result, FMin, FMax);
end;

function TSlider.ThumbRadius: Integer;
begin
  Result := MulDiv(FThumbSize, FCurrentPPI, 96) div 2;

  { 주의: 들어갈 자리보다 크면 <b>줄인다</b> — 안 그러면 원의 위아래가 그대로 잘린다.
    캡션·현재값·눈금을 켜면 트랙 영역이 그만큼 좁아지는데(장식이 자리를 먼저 가져간다)
    ThumbSize 는 컨트롤 높이만 보고 정해 둔 값이라 그 사실을 모른다. 헤일로만
    클램프하면 <b>썸 본체</b>는 여전히 잘린다.
    주의: 쓰는 쪽이 정한 ThumbSize 를 <b>키우지는 않는다</b> — 줄이기만 한다. 자리가 남는다고
    컨트롤이 멋대로 키우면 여러 슬라이더의 썸 크기가 제각각이 된다. }
  var LTrack := TrackBounds;
  var LRoom := LTrack.Height div 2;
  if FOrientation = sldVertical then
  begin
    LRoom := LTrack.Width div 2;
  end;

  Dec(LRoom, MulDiv(1, FCurrentPPI, 96));   // 테두리 한 겹
  if Result > LRoom then
  begin
    Result := LRoom;
  end;

  { 아무리 좁아도 이보다 작으면 집을 수가 없다. }
  var LMinR := MulDiv(3, FCurrentPPI, 96);
  if Result < LMinR then
  begin
    Result := LMinR;
  end;
end;

function TSlider.ThumbRect: TRect;
var
  LMargin, LThumbW, LThumbH, LTrackLen, LOffset: Integer;
begin
  var LTrack := TrackBounds;

  LMargin := TrackMargin;
  LThumbW := ThumbRadius * 2;
  { 히트 영역의 짧은 쪽 — 트랙 영역을 넘지 않는다(넘으면 이웃 컨트롤 자리를 먹는다). }
  LThumbH := System.Math.Min(MulDiv(SLD_THUMB_H, FCurrentPPI, 96), LTrack.Height);
  if FOrientation = sldVertical then
  begin
    LThumbH := System.Math.Min(MulDiv(SLD_THUMB_H, FCurrentPPI, 96), LTrack.Width);
  end;

  LTrackLen := MainExtent - LMargin * 2;

  if (FMax - FMin) > 0 then
  begin
    LOffset := LMargin + MulDiv(FPosition - FMin, LTrackLen, FMax - FMin);
  end
  else
  begin
    LOffset := LMargin;
  end;

  if FOrientation = sldVertical then
  begin
    { 세로는 아래가 최소 — PosFromPoint 와 <b>같은 뒤집기</b>를 쓴다.
      한쪽만 뒤집으면 드래그가 잡히는 위치와 보이는 위치가 어긋난다. }
    var LY := LTrack.Bottom - LOffset;
    var LX := LTrack.Left + LTrack.Width div 2;
    Result := Rect(LX - LThumbH div 2, LY - LThumbW div 2,
      LX + LThumbH div 2, LY + LThumbW div 2);
    Exit;
  end;

  var LCy := LTrack.Top + LTrack.Height div 2;
  Result := Rect(LTrack.Left + LOffset - LThumbW div 2, LCy - LThumbH div 2,
    LTrack.Left + LOffset + LThumbW div 2, LCy + LThumbH div 2);
end;

procedure TSlider.SetMax(AValue: Integer);
begin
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

procedure TSlider.SetMin(AValue: Integer);
begin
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

procedure TSlider.SetPosition(AValue: Integer);
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition <> AValue then
  begin
    var LOld := FPosition;

    FPosition := AValue;
    Invalidate;

    { 주의: 화살표로 값을 옮기면 <b>포커스는 그대로다</b> — 보내지 않으면 스크린리더가
      바뀐 값을 읽지 못한다. }
    NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FPosition);

    { 주의: 이 컨트롤은 <b>ValuePattern 도 함께</b> 광고한다(UIAPatterns 참조) — 그쪽만 보는
      소비자가 있어서다. 광고했으면 통지도 양쪽으로 가야 한다. }
    NotifyUIAProperty(UIA_ValueValuePropertyId, IntToStr(LOld), IntToStr(FPosition));

    DoChange;
  end;
end;

procedure TSlider.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TSlider.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LTrackRect, LFillRect, LThumb: TRect;
  LTrackY, LTrackW: Integer;

  { 상태별 강조 세기 — 헤일로·링의 알파에 곱한다. 전환 중에는 두 상태 사이를 오간다. }
  function EmphasisOf(AState: TControlStyleState): Single;
  begin
    if AState in [ssFocus, ssPressed] then
    begin
      Result := 2.0;
    end
    else
    begin
      Result := 1.0;
    end;
  end;

begin
  var LState := SliderStateOf(Enabled, FDragging, Focused, FHoverThumb);
  var LStyle := ResolvedStyle(LState);

  { 컨트롤 배경 — 기존 동작 유지(회귀 0). 스타일 background 는 트랙 box 에 적용.
    주의: Transparent 면 부모가 그 자리에 칠한 색을 쓴다 — 폼이 Theme('bg') 와 다른 토큰으로
      칠할 때 슬라이더 자리에 색이 다른 네모가 남던 것을 없앤다. }
  var LBodyBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBodyBg);
  D2D.Clear(BackgroundColor(LBodyBg));

  var LMargin := TrackMargin;
  var LTrackHPx := MulDiv(FTrackHeight, FCurrentPPI, 96);
  var LThumbR := ThumbRadius;

  { ── 장식(제목·현재값·±버튼·눈금) ── 자리를 먼저 잡고 남은 영역만 트랙으로 쓴다.
    TRangeSlider 와 <b>같은 렌더러</b>를 거치므로 두 컨트롤의 여백·어휘가 어긋나지 않는다. }
  var LDecorP := DecorParams;
  var LDecor := TSliderDecor.Layout(D2D, ClientRect, LDecorP);
  TSliderDecor.Paint(D2D, LDecor, LDecorP, FMin, FMax);

  var LBounds := LDecor.Track;
  LTrackY := LBounds.Top + LBounds.Height div 2;

  LTrackW := MainExtent - LMargin * 2;

  { 트랙 배경 box(radius 2).
    주의: 트랙·채움·썸은 <b>부분(part) 스타일</b>로 분리한다 — 컨트롤 레벨 ResolvedStyle 을
    쓰면 시트가 이 타입에 bg 를 주는 순간 <b>트랙 색이 본체 배경과 같아져 트랙이
    사라진다</b>(바로 위에서 LBodyBg 를 같은 값으로 해석해 Clear 하기 때문). 상태별
    스타일을 쓰면 그 상태에 투명이 정의된 순간 StyleFillBox 가 Exit 해서 또 사라진다.
    부분 이름: track / fill / thumb. 시트가 그 부분을 지정하지 않으면 아래 폴백
    (TrackColor·FillColor·ThumbColor → 테마 토큰)이 그대로 쓰여 렌더가 바뀌지 않는다. }
  if FOrientation = sldVertical then
  begin
    var LCx := LBounds.Left + LBounds.Width div 2;
    LTrackRect := Rect(LCx - LTrackHPx div 2, LBounds.Top + LMargin,
      LCx + LTrackHPx div 2, LBounds.Bottom - LMargin);
  end
  else
  begin
    LTrackRect := Rect(LBounds.Left + LMargin, LTrackY - LTrackHPx div 2,
      LBounds.Right - LMargin, LTrackY + LTrackHPx div 2);
  end;
  { 트랙 색 — TrackColor 우선, clNone 이면 테마 폴백.
    주의: 폴백이 'control.bg' 였다. 라이트 테마에서 그 값과 'bg' 가 <b>둘 다 #FFFFFF</b> 라,
      바로 위에서 본체를 흰색으로 지운 뒤 트랙을 같은 흰색으로 칠하고 있었다 — 채워진
      구간만 보이니 "썸 왼쪽에만 바가 그려진다"로 보였다(다크 테마에서는 두 값이 달라
      멀쩡했다). 트랙은 <b>레일</b>이므로 선 색('border')을 폴백으로 쓴다. 다크에서는
      border 와 control.bg 가 같은 값이라 보이던 모습이 그대로다. }
  var LTrackCol := FTrackColor;
  if LTrackCol = clNone then
  begin
    LTrackCol := Theme('border');
  end;

  { 모서리 반지름 — 캡슐이면 두께의 절반이라 양끝이 완전히 둥글어진다. }
  var LTrackRadius := MulDiv(2, FCurrentPPI, 96);
  if FTrackStyle = trkCapsule then
  begin
    LTrackRadius := LTrackHPx div 2;
  end;

  if FShowFullTrack then
  begin
    StyleFillBox(LTrackRect, ResolvedPartStyle('track', ssNormal), LTrackCol, LTrackRadius);

    { 홈 — 레일 위쪽에 어두운 선 한 줄. 안으로 들어가 보이게 하는 가장 값싼 방법이다. }
    if FTrackStyle = trkGroove then
    begin
      var LGrooveRect := LTrackRect;
      LGrooveRect.Bottom := LGrooveRect.Top + MulDiv(1, FCurrentPPI, 96);
      D2D.FillRect(LGrooveRect, Theme('text.secondary'), 0.35);
    end;
  end;

  { 채워진 구간 }
  if (FMax - FMin) > 0 then
  begin
    { 채움의 <b>시작 값</b>. 기본(sfmFromMin)은 최솟값에서 뻗는다.
      sfmFromOrigin 이면 기준값에서 현재값 쪽으로 뻗는다 — 현재값이 기준보다 작으면
      <b>반대쪽</b>으로 자란다. 이것이 좌우 밸런스의 전부다. }
    var LOriginVal := FMin;
    if FFillMode = sfmFromOrigin then
    begin
      LOriginVal := EnsureRange(FFillOrigin, FMin, FMax);
    end;

    var LOriginPx := MulDiv(LOriginVal - FMin, LTrackW, FMax - FMin);
    var LValuePx := MulDiv(FPosition - FMin, LTrackW, FMax - FMin);
    var LNear := System.Math.Min(LOriginPx, LValuePx);
    var LFar := System.Math.Max(LOriginPx, LValuePx);

    if FOrientation = sldVertical then
    begin
      { 세로는 <b>아래에서 위로</b> 채운다 — 값이 클수록 위까지 찬다. }
      var LCx2 := LBounds.Left + LBounds.Width div 2;
      LFillRect := Rect(LCx2 - LTrackHPx div 2, LBounds.Bottom - LMargin - LFar,
        LCx2 + LTrackHPx div 2, LBounds.Bottom - LMargin - LNear);
    end
    else
    begin
      LFillRect := Rect(LBounds.Left + LMargin + LNear, LTrackY - LTrackHPx div 2,
        LBounds.Left + LMargin + LFar, LTrackY + LTrackHPx div 2);
    end;

    var LFillCol := FFillColor;
    if LFillCol = clNone then
    begin
      LFillCol := Theme('accent');
    end;

    { 채움도 부분 스타일 경유 — 시트가 TSlider::fill 을 주면 그 색, 없으면 기존 폴백. }
    ResolveStyleColor(ResolvedPartStyle('fill', LState).Bg, LFillCol, LFillCol);
    if FTrackStyle = trkGradient then
    begin
      { 밝은 쪽 → 본색. 세로 슬라이더는 위아래로, 가로는 좌우로 흐른다 — 값이 커지는
        방향과 그라디언트 방향이 어긋나면 어색하다. }
      D2D.FillGradientRoundRect(LFillRect, LTrackRadius,
        BlendPartColor(LFillCol, clWhite, 0.45), LFillCol,
        FOrientation = sldVertical);
    end
    else
    begin
      D2D.FillRoundRect(LFillRect, LTrackRadius, LFillCol);
    end;
  end;

  { 썸 — 원형 노브가 기본. 중심/반지름은 ThumbRect 에서 산출(트랙/채움/포커스는 유지). }
  LThumb := ThumbRect;

  var LThumbCX := (LThumb.Left + LThumb.Right) div 2;
  var LThumbCY := (LThumb.Top + LThumb.Bottom) div 2;

  { 썸 색 — ThumbColor 우선, clNone 이면 기존 테마 폴백. }
  var LThumbCol := FThumbColor;
  if LThumbCol = clNone then
  begin
    LThumbCol := Theme('button.bg');
  end;

  var LThumbStyle := ResolvedPartStyle('thumb', LState);
  ResolveStyleColor(LThumbStyle.Bg, LThumbCol, LThumbCol);

  { 모양별 렌더. 테두리는 한 픽셀 큰 도형을 먼저 깔아 표현한다
    (Vcl.Direct2D 에 도형 stroke 가 없어 DrawColorDot 과 같은 패턴).
    색은 맨 위에서 상태(LState)로 이미 해석한 LStyle 을 재사용 — 썸 테두리는 현재
    호버/눌림/포커스 상태를 그대로 반영해야 하므로 본체와 같은 스타일을 쓴다. }
  var LEdge := MulDiv(1, FCurrentPPI, 96);
  var LThumbBorder: TColor;
  ResolveStyleColor(LThumbStyle.BorderColor, Theme('border'), LThumbBorder);

  { 주의: 썸 <b>바깥</b> 표현(헤일로·링·그림자·포커스 링)은 그릴 자리가 있는 만큼만 그린다.
    가로는 TrackMargin 이 양끝을 비워 두지만 <b>세로는 컨트롤 높이가 곧 한계</b>다 —
    기본 높이 24 에 썸 반지름 + 헤일로가 그 절반을 넘으면 위아래가 잘린다.
    평소에는 알파가 0.12/0.22 로 옅어 눈에 안 띄다가, 포커스에서 두 배가 되는 순간
    잘린 자리가 드러난다.
    주의: <b>높이를 늘리지 않고 반경을 줄여</b> 맞춘다 — 쓰는 쪽이 잡아 둔 크기를 컨트롤이
    말없이 바꾸면 폼 배치가 어긋난다. 장식(눈금·값)이 있으면 LBounds 가 그만큼
    좁으므로 헤일로가 눈금 위로 번지지도 않는다. }
  var LOuterMax := System.Math.Min(
    System.Math.Min(LThumbCX - LBounds.Left, LBounds.Right - LThumbCX),
    System.Math.Min(LThumbCY - LBounds.Top, LBounds.Bottom - LThumbCY)) - LEdge;
  if LOuterMax < LThumbR + LEdge then
  begin
    LOuterMax := LThumbR + LEdge;   // 자리가 없어도 썸 자신과 테두리는 그린다
  end;

  case FThumbShape of
    stsSquare:
      begin
        D2D.FillRect(Rect(LThumbCX - LThumbR - LEdge, LThumbCY - LThumbR - LEdge,
          LThumbCX + LThumbR + LEdge, LThumbCY + LThumbR + LEdge), LThumbBorder);
        D2D.FillRect(Rect(LThumbCX - LThumbR, LThumbCY - LThumbR,
          LThumbCX + LThumbR, LThumbCY + LThumbR), LThumbCol);
      end;

    stsRoundRect:
      begin
        { 세로로 긴 캡슐 — 폭은 ThumbSize, 높이는 SLD_THUMB_H(표준 트랙바 비율). }
        var LHalfH := MulDiv(SLD_THUMB_H, FCurrentPPI, 96) div 2;
        var LRad := LThumbR div 2;
        D2D.FillRoundRect(Rect(LThumbCX - LThumbR - LEdge, LThumbCY - LHalfH - LEdge,
          LThumbCX + LThumbR + LEdge, LThumbCY + LHalfH + LEdge), LRad, LThumbBorder);
        D2D.FillRoundRect(Rect(LThumbCX - LThumbR, LThumbCY - LHalfH,
          LThumbCX + LThumbR, LThumbCY + LHalfH), LRad, LThumbCol);
      end;

    stsTriangle:
      begin
        { 아래를 가리키는 삼각 — 폴리곤으로 채운다(선 조합은 이음매가 벌어진다). }
        var LTop := LThumbCY - LThumbR;
        var LBot := LThumbCY + LThumbR;
        D2D.FillPolygon([
          TPoint.Create(LThumbCX - LThumbR - LEdge, LTop - LEdge),
          TPoint.Create(LThumbCX + LThumbR + LEdge, LTop - LEdge),
          TPoint.Create(LThumbCX, LBot + LEdge)], LThumbBorder);
        D2D.FillPolygon([
          TPoint.Create(LThumbCX - LThumbR, LTop),
          TPoint.Create(LThumbCX + LThumbR, LTop),
          TPoint.Create(LThumbCX, LBot)], LThumbCol);
      end;
  else
    begin
      { 강조색 — 헤일로·링이 쓴다. 채움색을 따라가야 트랙과 한 벌로 보인다.
        주의: 썸 색을 그대로 쓰면 안 된다. LumiCamera 는 <b>어두운 패널 위의 밝은 노브</b>라
          성립하던 것이고, 라이트 테마에서는 흰 위에 흰색이라 아무것도 안 보인다 —
          트랙에서 겪은 것과 같은 실수를 썸에서 한 번 더 했다. }
      var LAccent := FFillColor;
      if LAccent = clNone then
      begin
        LAccent := Theme('accent');
      end;

      { 포커스·드래그는 <b>표현을 진하게</b> 해서 알린다. 단색 원을 r+2 에
        덧그리면 작은 반경에서 각져 보인다.
        주의: 계단식으로 뛰지 않고 <b>StateBlend 로 건너간다</b> — 이전 상태의 세기에서
        지금 상태의 세기로 흐른다. 전환을 끈 환경(AnimateStateChanges=False,
        Windows "애니메이션 효과 표시" 꺼짐, 디자이너)에서는 엔진이 진행률 1 을
        즉시 주므로 딱 바뀐다. }
      var LEmph := EmphasisOf(PrevVisualState) +
        (EmphasisOf(VisualState) - EmphasisOf(PrevVisualState)) * StateBlend;

      case FThumbStyle of
        thmGlow:
          begin
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_GLOW_OUT, FCurrentPPI, 96), LOuterMax),
              LAccent, 0.12 * LEmph);
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_GLOW_IN, FCurrentPPI, 96), LOuterMax),
              LAccent, 0.22 * LEmph);
            { 헤일로만으로는 밝은 배경에서 노브 경계가 흐릿하다. }
            D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
          end;

        thmRing:
          begin
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_RING_THICK, FCurrentPPI, 96), LOuterMax), LAccent);
          end;

        thmShadow:
          begin
            { 아래로 한 칸씩 내리며 옅게 — 부드러운 드리움을 겹으로 흉내 낸다.
              주의: 한 겹마다 중심이 1 내려가고 반경도 1 커지므로 <b>아래로 2배</b>가 필요하다. }
            var LShR := System.Math.Min(MulDiv(SLD_SHADOW_R, FCurrentPPI, 96),
              (LOuterMax - LThumbR) div 2);
            for var LStep := LShR downto 1 do
            begin
              D2D.FillCircle(LThumbCX, LThumbCY + LStep, LThumbR + LStep,
                Theme('border'), 0.10);
            end;

            D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
          end;
      else
        D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
      end;

      D2D.FillCircle(LThumbCX, LThumbCY, LThumbR, LThumbCol);
    end;
  end;

  { 포커스 — 원형 썸은 위에서 <b>표현을 진하게</b> 하는 것으로 이미 알렸다(LEmph).
    주의: 여기서 단색 링을 한 번 더 덧그리면 헤일로 위에 각진 원이 얹혀 모양이 무너진다.
      다른 모양(사각·삼각)은 그 강조가 없으므로 링을 그린다. }
  if Focused and (FThumbShape <> stsCircle) then
  begin
    var LFocusRing: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssFocus).Bg, Theme('accent'), LFocusRing);
    D2D.FillCircle(LThumbCX, LThumbCY,
      System.Math.Min(LThumbR + MulDiv(2, FCurrentPPI, 96), LOuterMax), LFocusRing);
    D2D.FillCircle(LThumbCX, LThumbCY, LThumbR, LThumbCol);
  end;

  { 주의: 값 말풍선은 <b>썸을 그린 뒤</b> — 자리는 장식 레이아웃이 잡아 두지만 가로 위치는
    썸 중심이라 여기서만 알 수 있다. }
  TSliderDecor.PaintValueBubble(D2D, LDecor.ValueBubble, LThumbCX, ValueText, LDecorP);
end;

{ 주의: <b>팝업을 여기서 반드시 없앤다.</b> 최상위 창이라 <b>부모가 사라져도 화면에
  남는다</b> — 폼을 닫는 순간 값 상자만 덩그러니 떠 있게 된다. }
destructor TSlider.Destroy;
begin
  FreeAndNil(FDragTip);

  inherited;
end;

{ 끌기 말풍선 — 끄는 동안에만, <c>svpDrag</c> 일 때만.

  주의: <b>앵커는 썸이다</b>(트랙이 아니다). 상자는 썸 <b>바로 위</b>에 뜨고 꼭지점이
    썸을 내려다본다 — 어느 자리의 값인지가 그 삼각으로만 드러난다.
  주의: <b>세로 슬라이더에서는 안 쓴다</b> — 컨트롤 안 말풍선과 같은 이유로, 값 자리가
    썸을 따라 위아래로 움직이면 읽는 눈이 계속 따라다녀야 한다. }
procedure TSlider.UpdateDragTip;
begin
  if not (FDragging and FShowValue and (FValuePos = svpDrag) and
          (FOrientation = sldHorizontal)) then
  begin
    TSliderDecor.HideDragValue(FDragTip);

    Exit;
  end;

  var LThumb := ThumbRect;
  var LTopLeft := ClientToScreen(LThumb.TopLeft);
  var LBottomRight := ClientToScreen(LThumb.BottomRight);

  TSliderDecor.ShowDragValue(FDragTip,
    Rect(LTopLeft.X, LTopLeft.Y, LBottomRight.X, LBottomRight.Y),
    ValueText, DecorParams);
end;

procedure TSlider.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  { ±버튼을 먼저 본다 — 버튼 영역은 트랙 밖이라 PosFromPoint 로 넘기면 값이 양 끝으로
    튄다(그리기만 하고 클릭을 안 받으면 '버튼이 안 눌린다'가 된다). }
  var LSpin := SpinAt(AX, AY);

  if LSpin >= 0 then
  begin
    { 주의: <b>누르는 즉시 한 번, 그리고 누르고 있으면 되풀이한다.</b> 스크롤바·스핀에디트가
      다 그렇게 동작하고, 사용자는 그 동작을 <b>이미 알고</b> 있다 — 한 번에 한 눈금만
      움직이면 100% 에서 200% 로 가는 데 열 번을 눌러야 한다. }
    FSpinPressed := LSpin;
    Invalidate;

    SpinApply(LSpin);

    if not Assigned(FSpinTimer) then
    begin
      FSpinTimer := TTimer.Create(Self);
      FSpinTimer.OnTimer := SpinTick;
    end;

    { 첫 되풀이는 <b>뜸을 들인다</b> — 그러지 않으면 한 번 누르려던 것이 두세 번이 된다. }
    FSpinTimer.Interval := SLD_SPIN_DELAY_MS;
    FSpinTimer.Enabled := True;

    Exit;
  end;

  FDragging := True;
  FDragStartPosition := FPosition;
  UpdateVisualState;
  Position := PosFromPoint(AX, AY);
  UpdateDragTip;
end;

procedure TSlider.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 되풀이도 함께 멈춘다 — 누른 채 컨트롤 밖으로 나가면 MouseUp 이 여기 오지 않을 수 있다. }
  SpinStop;

  if FSpinHot >= 0 then
  begin
    FSpinHot := -1;
    Invalidate;
  end;

  if FHoverThumb then
  begin
    FHoverThumb := False;
    Invalidate;
  end;
end;

procedure TSlider.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FDragging then
  begin
    Position := PosFromPoint(AX, AY);
    UpdateDragTip;

    Exit;
  end;

  { −/+ 위에 올라갔는지 — 눌림 표시와 <b>같은 사각형</b>으로 판정한다(SpinAt). }
  var LNewSpin := SpinAt(AX, AY);

  if LNewSpin <> FSpinHot then
  begin
    FSpinHot := LNewSpin;
    Invalidate;
  end;

  { 잡히는 자리와 <b>같은</b> 사각형으로 판정한다 — 보이는 반응과 실제로 잡히는 자리가
    어긋나면 "여기 잡히는 줄 알았는데" 가 된다. }
  var LNewHover := ThumbRect.Contains(Point(AX, AY));
  if LNewHover <> FHoverThumb then
  begin
    FHoverThumb := LNewHover;
    Invalidate;
  end;
end;

function TSlider.SpinAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not FShowSpinButtons then
  begin
    Exit;
  end;

  var LDecor := TSliderDecor.Layout(D2D, ClientRect, DecorParams);
  var LPt := Point(AX, AY);

  if LDecor.SpinDown.Contains(LPt) then
  begin
    Exit(0);
  end;

  if LDecor.SpinUp.Contains(LPt) then
  begin
    Exit(1);
  end;
end;

procedure TSlider.SpinApply(AIndex: Integer);
begin
  var LStep := FSpinStep;

  if LStep <= 0 then
  begin
    LStep := 1;
  end;

  if AIndex = 0 then
  begin
    Position := FPosition - LStep;
  end
  else
  begin
    Position := FPosition + LStep;
  end;
end;

procedure TSlider.SpinTick(ASender: TObject);
begin
  { 첫 뜸 뒤부터는 <b>빠르게</b> 되풀이한다 — 이 줄이 없으면 계속 느린 간격으로 돈다. }
  FSpinTimer.Interval := SLD_SPIN_REPEAT_MS;

  if FSpinPressed < 0 then
  begin
    SpinStop;

    Exit;
  end;

  { 주의: <b>단추를 벗어나면 멈춘다</b> — 누른 채로 마우스를 옮겼는데 값이 계속 오르면
    「멈출 방법이 없는」 컨트롤이 된다(버튼의 관례와도 어긋난다). }
  var LPt := ScreenToClient(Mouse.CursorPos);

  if SpinAt(LPt.X, LPt.Y) <> FSpinPressed then
  begin
    Exit;
  end;

  SpinApply(FSpinPressed);
end;

procedure TSlider.SpinStop;
begin
  if Assigned(FSpinTimer) then
  begin
    FSpinTimer.Enabled := False;
  end;

  if FSpinPressed >= 0 then
  begin
    FSpinPressed := -1;
    Invalidate;
  end;
end;

procedure TSlider.SetSpinStep(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  FSpinStep := AValue;
end;

procedure TSlider.CancelPointerTracking;
begin
  inherited;

  FDragging := False;
end;

procedure TSlider.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  SpinStop;

  if FDragging then
  begin
    FDragging := False;
    UpdateVisualState;
    UpdateDragTip;   { 끌기가 끝났으니 숨긴다 — 이 줄이 빠지면 말풍선이 떠 있는 채로 남는다 }
    Invalidate;   // ssPressed → ssNormal/ssFocus 전환을 화면에 반영(안 하면 잔상이 남는다)
  end;

  inherited;
end;

function TSlider.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSlider.KeyDown(var Key: Word; Shift: TShiftState);
var
  LStep: Integer;
begin
  inherited;

  { Esc: 끌고 있던 것을 취소하고 끌기 전 값으로 돌아간다(윈도우 슬라이더·스크롤바와 같다) }
  if (Key = VK_ESCAPE) and FDragging then
  begin
    FDragging := False;
    Position := FDragStartPosition;
    UpdateVisualState;
    UpdateDragTip;
    Invalidate;
    Key := 0;

    Exit;
  end;

  LStep := System.Math.Max(1, (FMax - FMin) div 20);

  case Key of
    VK_LEFT, VK_DOWN:
      Position := FPosition - LStep;
    VK_RIGHT, VK_UP:
      Position := FPosition + LStep;
    VK_HOME:
      Position := FMin;
    VK_END:
      Position := FMax;
    { 주의: PgUp 은 <b>위쪽 화살표와 같은 방향</b>이어야 한다 — ↑ 는 늘고
      PgUp 은 주면 모순이다(스핀·스테퍼는 둘 다 는다). }
    VK_PRIOR:
      Position := FPosition + LStep * 5;
    VK_NEXT:
      Position := FPosition - LStep * 5;
  end;
end;

function TSlider.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if (not Focused) or (not Enabled) then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  var LStep := System.Math.Max(1, (FMax - FMin) div 20);
  if AWheelDelta > 0 then
  begin
    Position := FPosition + LStep;
  end
  else
  begin
    Position := FPosition - LStep;
  end;

  Result := True;
end;

procedure TSlider.ThemeChanged;
begin
  Invalidate;
end;

function TSlider.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TSlider.UIAName: string;
begin
  Result := Caption;
  if Result = '' then
    Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSlider.UIAValue: string;
begin
  // RangeValue 와 같은 값을 문자열로도 노출한다 — Win32 트랙바와 동일한 방식.
  Result := IntToStr(FPosition);
end;

function TSlider.UIAPatterns: TUIAPatterns;
begin
  // 주의: RangeValue 만 노출하면 값을 읽을 수 없는 소비자가 많다. 스크린 리더 일부와
  //  UIA 자동화의 GetValue 경로는 ValuePattern 만 보므로, 같은 값을 양쪽으로 준다.
  //  Win32 트랙바도 두 패턴을 함께 노출한다.
  Result := [upRangeValue, upValue];
end;

function TSlider.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSlider.UIAInvoke;
begin
  // 슬라이더는 Invoke 패턴 미지원 — 무동작.
end;

function TSlider.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSlider.UIAToggle;
begin
  // 슬라이더는 Toggle 패턴 미지원 — 무동작.
end;

function TSlider.UIAReadOnly: Boolean;
begin
  // 슬라이더는 값 설정이 가능하다 → RangeValue IsReadOnly=False(AT/자동화가 SetValue 를 허용하도록).
  Result := False;
end;

procedure TSlider.UIASetValue(const AValue: string);
begin
  // 문자열 경로도 RangeValue 와 같은 세터로 보낸다(Position 이 EnsureRange 로 클램프).
  var LValue := 0;
  if TryStrToInt(Trim(AValue), LValue) then
  begin
    Position := LValue;
  end;
end;

function TSlider.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSlider.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSlider.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSlider.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TSlider.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSlider.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSlider.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSlider.UIARange: TUIARange;
begin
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
  Result.ReadOnly := False;
end;

procedure TSlider.UIARangeSetValue(const AValue: Double);
begin
  // SetPosition 이 EnsureRange 로 FMin..FMax 클램프를 수행한다.
  Position := Round(AValue);
end;

function TSlider.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TSlider.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  SCB_MIN_THUMB = 20;

{$ENDREGION}

{$REGION 'TScrollBar'}

constructor TScrollBar.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: upRangeValue 를 광고하므로 탭으로 닿아야 한다 — 아니면 키보드만 쓰는 사용자는
    스크롤바를 조작할 수 없다. 자매인 TSlider 와 규약을 맞춘다. }
  TabStop := True;

  FKind := sbVertical;
  { 폭도 공용 렌더러의 메트릭을 따른다 — 값을 박으면 다른 컨트롤의 스크롤바와
    달라 나란히 놓을 때 눈에 띈다.
    주의: 얇은 폭(BarThickness)이 아니라 확장 폭이다 — 독립 컨트롤은 제 영역 밖으로 넓어져
    겹칠 자리가 없으므로 확장 단계가 들어갈 폭을 처음부터 가져야 한다. }
  Width := TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  Height := 200;
  FMin := 0;
  FMax := 100;
  FPageSize := 10;
  FPosition := 0;
  FSmallChange := 1;
  FLargeChange := 0;   // 0 = PageSize 사용
  FCause := sccProgram;
  FHotArrow := sbpNone;
  FRepeatPart := sbpNone;
end;

destructor TScrollBar.Destroy;
begin
  { 반복 타이머가 살아 있으면 해제된 인스턴스를 콜백이 참조한다 — 반드시 정리. }
  StopRepeat;
  FreeAndNil(FRepeater);
  FreeAndNil(FHintWnd);

  inherited;
end;

function TScrollBar.ScrollInfo: TScrollEventInfo;
begin
  Result.Vertical := FKind = sbVertical;
  Result.Cause := FCause;
  Result.Offset := FPosition;
  Result.MaxOffset := FMax;
  Result.ContentSize := System.Math.Max(FMax - FMin, 0) + System.Math.Max(1, FPageSize);
  Result.ViewSize := System.Math.Max(1, FPageSize);
end;

{ 위치가 바뀔 때마다 원인과 함께 알린다. 원인은 1회성이라 보고 후 기본값으로 되돌린다
  — 그러지 않으면 다음 코드 변경이 직전 원인(휠·드래그 등)을 잘못 물려받는다. }
procedure TScrollBar.DoScrollInfo;
begin
  if Assigned(FOnScrollInfo) then
  begin
    FOnScrollInfo(Self, ScrollInfo);
  end;

  if FCause = sccThumbDrag then
  begin
    UpdateScrollHint;
  end;

  FCause := sccProgram;
end;

procedure TScrollBar.UpdateScrollHint;
begin
  if not Assigned(FOnScrollHint) then
  begin
    Exit;
  end;

  var LText := '';
  FOnScrollHint(Self, ScrollInfo, LText);
  ShowScrollHint(LText);
end;

procedure TScrollBar.ShowScrollHint(const AText: string);
begin
  if (AText = '') or not HandleAllocated then
  begin
    HideScrollHint;
    Exit;
  end;

  if not Assigned(FHintWnd) then
  begin
    FHintWnd := THintWindow.Create(Self);
  end;

  var LRect := FHintWnd.CalcHintRect(Screen.Width div 3, AText, nil);
  var LThumb := GetThumbRect;

  { 세로바는 왼쪽에, 가로바는 위쪽에 붙인다 — 스크롤바와 커서를 가리지 않는 쪽. }
  var LAnchor: TPoint;
  if FKind = sbVertical then
  begin
    LAnchor := Point(-LRect.Width - MulDiv(SCROLLBAR_HINT_GAP, FCurrentPPI, 96),
      (LThumb.Top + LThumb.Bottom) div 2 - LRect.Height div 2);
  end
  else
  begin
    LAnchor := Point((LThumb.Left + LThumb.Right) div 2 - LRect.Width div 2,
      -LRect.Height - MulDiv(SCROLLBAR_HINT_GAP, FCurrentPPI, 96));
  end;

  LAnchor := ClientToScreen(LAnchor);
  LRect.SetLocation(LAnchor);

  FHintWnd.ActivateHint(LRect, AText);
end;

procedure TScrollBar.HideScrollHint;
begin
  if Assigned(FHintWnd) then
  begin
    FHintWnd.ReleaseHandle;
  end;
end;

procedure TScrollBar.ScrollToHome;
begin
  ScrollToPos(FMin);
end;

procedure TScrollBar.ScrollToEnd;
begin
  ScrollToPos(FMax);
end;

procedure TScrollBar.ScrollToPos(APos: Integer);
begin
  Position := APos;   // SetPosition 이 범위를 자른다
end;

procedure TScrollBar.SetMarks(const AValue: TScrollMarks);
begin
  FMarks := AValue;
  Invalidate;
end;

procedure TScrollBar.SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
begin
  FOnMarkDraw := AValue;
  Invalidate;
end;

{ 화살표 1스텝. 자동반복 타이머도 이 경로를 쓴다. }
procedure TScrollBar.ArrowStep(APart: TScrollBarPart);
begin
  var LStep := System.Math.Max(1, FSmallChange);

  if APart = sbpArrowLess then
  begin
    UserScroll(scLineUp, sccArrow, FPosition - LStep);
  end
  else
  if APart = sbpArrowMore then
  begin
    UserScroll(scLineDown, sccArrow, FPosition + LStep);
  end;
end;

procedure TScrollBar.Scroll(ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  if Assigned(FOnScroll) then
  begin
    FOnScroll(Self, ScrollCode, ScrollPos);
  end;
end;

procedure TScrollBar.UserScroll(ACode: TScrollCode; ACause: TScrollCause; APosition: Integer);
begin
  var LTarget := EnsureRange(APosition, FMin, FMax);
  Scroll(ACode, LTarget);

  { 원인은 처리기 뒤에 적는다 — 처리기가 코드로 자리를 옮기면 그것은 sccProgram 이다 }
  FCause := ACause;
  try
    Position := LTarget;
  finally
    { 자리가 그대로면 DoScrollInfo 가 돌지 않아 원인이 남는다 }
    FCause := sccProgram;
  end;
end;

procedure TScrollBar.EndUserScroll(AAtThumb: Boolean);
begin
  if AAtThumb then
  begin
    UserScroll(scPosition, sccThumbDrag, FPosition);
  end;

  UserScroll(scEndScroll, sccProgram, FPosition);
end;

procedure TScrollBar.RepeatStep(ASender: TObject);
begin
  ArrowStep(FRepeatPart);
end;

procedure TScrollBar.StartRepeat(APart: TScrollBarPart);
begin
  StopRepeat;

  if not (APart in [sbpArrowLess, sbpArrowMore]) then
  begin
    Exit;
  end;

  { 누른 채 컨트롤 밖으로 나가도 MouseUp 을 받으려면 캡처가 필요하다 — 없으면 바깥에서
    버튼을 떼는 순간 StopRepeat 이 불리지 않아 반복이 계속 돈다. }
  MouseCapture := True;

  FRepeatPart := APart;

  if not Assigned(FRepeater) then
  begin
    FRepeater := TScrollRepeater.Create(Self);
    FRepeater.OnRepeat := RepeatStep;
  end;

  { 타이머를 못 걸어도 누른 순간의 1스텝은 이미 처리됐다 — 반복만 포기한다. }
  FRepeater.Start;
end;

procedure TScrollBar.RepeatWhilePressed(APart: TScrollBarPart);
begin
  { OnScroll 처리기가 대화상자를 열었다면 단추는 이미 떨어졌고, 놓은 소식은 다시 오지 않는다 }
  if FScrolling then
  begin
    StartRepeat(APart);
  end;
end;

procedure TScrollBar.StopRepeat;
begin
  if Assigned(FRepeater) then
  begin
    FRepeater.Stop;
  end;

  FRepeatPart := sbpNone;
end;

procedure TScrollBar.SetKind(AValue: TScrollBarKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Invalidate;
  end;
end;

procedure TScrollBar.SetMax(AValue: Integer);
begin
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

procedure TScrollBar.SetMin(AValue: Integer);
begin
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

procedure TScrollBar.SetPageSize(AValue: Integer);
begin
  if FPageSize <> AValue then
  begin
    FPageSize := System.Math.Max(1, AValue);
    Invalidate;
  end;
end;

procedure TScrollBar.SetParams(APosition, AMin, AMax: Integer);
begin
  if AMax < AMin then
  begin
    raise EArgumentOutOfRangeException.CreateFmt('%d < %d', [AMax, AMin]);
  end;

  FMin := AMin;
  FMax := AMax;
  { 자리가 그대로여도 새 범위로 다시 그린다 }
  Invalidate;
  Position := APosition;
end;

procedure TScrollBar.SetPosition(AValue: Integer);
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Invalidate;

    if Assigned(FOnChange) then
    begin
      FOnChange(Self);
    end;

    DoScrollInfo;
  end;
end;

function TScrollBar.GetTrackLength: Integer;
begin
  if FKind = sbVertical then
    Result := Height
  else
    Result := Width;
end;

function TScrollBar.GetThumbLength: Integer;
var
  LRange: Integer;
begin
  LRange := FMax - FMin + FPageSize;
  if LRange <= 0 then
    Exit(GetTrackLength);

  Result := System.Math.Max(SCB_MIN_THUMB, MulDiv(GetTrackLength, FPageSize, LRange));
end;

function TScrollBar.BarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  if FKind = sbVertical then
  begin
    Result.Orientation := sboVertical;
  end
  else
  begin
    Result.Orientation := sboHorizontal;
  end;

  Result.Bounds := ClientRect;
  { Min/Max/PageSize → 콘텐츠/뷰 길이로 환산.
    Max-Min 은 "스크롤 가능한 최대 오프셋"이므로 콘텐츠 = 그 값 + 한 페이지. }
  { 주의: System.Math.Max 로 한정 — 이 클래스에 Max 프로퍼티가 있어 그냥 Max 라고 쓰면
    프로퍼티로 해석돼 컴파일 오류(E2066)가 난다. }
  Result.ViewSize    := System.Math.Max(1, FPageSize);
  Result.ContentSize := System.Math.Max(FMax - FMin, 0) + Result.ViewSize;
  Result.Offset      := FPosition - FMin;
  Result.PPI         := CurrentPPI;
  { 독립 컨트롤은 사용자가 명시적으로 배치한 것이므로 항상 보인다.
    확장(트랙+화살표)은 컨트롤 위 호버 또는 드래그 중. }
  Result.Expanded    := FMouseOver or FDragging;
  Result.ThumbHot    := FHoverThumb;
  Result.Dragging    := FDragging;
  Result.HotArrow    := FHotArrow;
  Result.ShowArrows  := True;

  { 마커는 Min~Max 좌표로 받지만 렌더러는 콘텐츠 좌표(0 기준)를 쓴다 — Min 만큼 당긴다. }
  SetLength(Result.Marks, Length(FMarks));
  for var I := 0 to High(FMarks) do
  begin
    Result.Marks[I] := FMarks[I];
    Result.Marks[I].StartPos := FMarks[I].StartPos - FMin;
    Result.Marks[I].EndPos := FMarks[I].EndPos - FMin;
  end;
end;

function TScrollBar.GetThumbRect: TRect;
begin
  // 기하는 TScrollBarRenderer 가 단일 출처 — 컨트롤러/그리드와 같은 모양을 보장한다.
  Result := TScrollBarRenderer.ThumbRect(BarState);
end;

procedure TScrollBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 드래그 > 호버(썸) > 일반 }
  var LState := ssNormal;
  if FDragging then
  begin
    LState := ssPressed;
  end
  else
  if FHoverThumb then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 트랙 배경 box — 미지정 시 기존 Theme('bg') 폴백 = 회귀 0. }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 썸/트랙/화살표 — 공용 렌더러에 위임한다. 여기서 직접 칠하면 컨트롤러가 그리는
    스크롤바(scrollbar.thumb 토큰)와 모양·색이 어긋난다. }
  TScrollBarRenderer.Paint(D2D, BarState, Self, FOnMarkDraw);
end;

procedure TScrollBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 구성 요소 판정은 렌더러와 <b>같은 기하</b>를 쓴다. 썸이 아니면 무조건
    "트랙 점프"로 처리하면 그려 놓은 화살표 버튼을 눌러도 엉뚱한 위치로 튄다. }
  var LPage := FLargeChange;
  if LPage <= 0 then
  begin
    LPage := System.Math.Max(1, FPageSize);
  end;

  var LPart := TScrollBarRenderer.HitTest(BarState, AX, AY);
  FScrolling := LPart <> sbpNone;

  case LPart of
    sbpThumb:
      begin
        FDragging := True;

        if FKind = sbVertical then
        begin
          FDragStartPos := AY;
        end
        else
        begin
          FDragStartPos := AX;
        end;

        FDragStartValue := FPosition;
        Invalidate;
      end;

    sbpArrowLess:
      begin
        // 즉시 1스텝 + 누르고 있으면 자동 반복(Windows 동작)
        ArrowStep(sbpArrowLess);
        RepeatWhilePressed(sbpArrowLess);
      end;

    sbpArrowMore:
      begin
        ArrowStep(sbpArrowMore);
        RepeatWhilePressed(sbpArrowMore);
      end;

    sbpTrackBefore:
      begin
        UserScroll(scPageUp, sccTrackPage, FPosition - LPage);
      end;

    sbpTrackAfter:
      begin
        UserScroll(scPageDown, sccTrackPage, FPosition + LPage);
      end;
  end;
end;

procedure TScrollBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LDelta, LTrack, LThumb: Integer;
  LNewHover: Boolean;
begin
  inherited;

  if FDragging then
  begin
    LTrack := GetTrackLength;
    LThumb := GetThumbLength;

    if FKind = sbVertical then
      LDelta := AY - FDragStartPos
    else
      LDelta := AX - FDragStartPos;

    if (LTrack - LThumb) > 0 then
    begin
      UserScroll(scTrack, sccThumbDrag, FDragStartValue + MulDiv(LDelta, FMax - FMin, LTrack - LThumb));
    end;
  end
  else
  begin
    var LPart := TScrollBarRenderer.HitTest(BarState, AX, AY);

    LNewHover := LPart = sbpThumb;

    var LNewArrow := sbpNone;
    if LPart in [sbpArrowLess, sbpArrowMore] then
    begin
      LNewArrow := LPart;
    end;

    if (LNewHover <> FHoverThumb) or (LNewArrow <> FHotArrow) then
    begin
      FHoverThumb := LNewHover;
      FHotArrow := LNewArrow;
      Invalidate;
    end;
  end;
end;

procedure TScrollBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  CancelPointerTracking;

  inherited;
end;

procedure TScrollBar.CancelPointerTracking;
begin
  inherited;

  StopRepeat;
  HideScrollHint;

  var LAtThumb := FDragging;
  if FDragging then
  begin
    FDragging := False;
    Invalidate;
  end;

  if FScrolling then
  begin
    FScrolling := False;
    EndUserScroll(LAtThumb);
  end;
end;

procedure TScrollBar.DoExit;
begin
  { 글쇠를 누른 채 초점이 떠나면 놓은 소식(KeyUp)이 오지 않는다 }
  EndKeyScroll;

  inherited;
end;

procedure TScrollBar.EndKeyScroll;
begin
  if FKeyScrolling then
  begin
    FKeyScrolling := False;
    EndUserScroll(False);
  end;
end;

procedure TScrollBar.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited;

  EndKeyScroll;
end;

procedure TScrollBar.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 컨트롤 위 호버 = 확장 단계(트랙+화살표) 진입 — Windows 11 동작.
  if not FMouseOver then
  begin
    FMouseOver := True;
    Invalidate;
  end;
end;

procedure TScrollBar.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHoverThumb or FMouseOver then
  begin
    FHoverThumb := False;
    FMouseOver := False;
    Invalidate;
  end;
end;

function TScrollBar.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;

  if AWheelDelta > 0 then
  begin
    UserScroll(scPageUp, sccWheel, FPosition - FPageSize);
  end
  else
  begin
    UserScroll(scPageDown, sccWheel, FPosition + FPageSize);
  end;

  { 휠은 놓는 때가 따로 없다. 썸을 끄는 중이면 그것을 놓을 때 온다 }
  if not FScrolling then
  begin
    UserScroll(scEndScroll, sccProgram, FPosition);
  end;
end;

function TScrollBar.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TScrollBar.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  var LSmall := System.Math.Max(1, FSmallChange);
  var LPage := FLargeChange;
  if LPage <= 0 then
  begin
    LPage := System.Math.Max(1, FPageSize);
  end;

  case Key of
    VK_UP, VK_LEFT, VK_DOWN, VK_RIGHT, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
      FKeyScrolling := True;
  else
    Exit;
  end;

  case Key of
    VK_UP, VK_LEFT:
      UserScroll(scLineUp, sccArrow, FPosition - LSmall);
    VK_DOWN, VK_RIGHT:
      UserScroll(scLineDown, sccArrow, FPosition + LSmall);
    VK_PRIOR:
      UserScroll(scPageUp, sccTrackPage, FPosition - LPage);
    VK_NEXT:
      UserScroll(scPageDown, sccTrackPage, FPosition + LPage);
    VK_HOME:
      UserScroll(scTop, sccProgram, FMin);
    VK_END:
      UserScroll(scBottom, sccProgram, FMax);
  end;

  Key := 0;
end;

procedure TScrollBar.ThemeChanged;
begin
  Invalidate;
end;

function TScrollBar.UIARole: TUIARole;
begin
  Result := urScrollBar;
end;

function TScrollBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScrollBar.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TScrollBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TScrollBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScrollBar.UIAInvoke;
begin
  // 스크롤바는 Invoke 패턴 미지원 — 무동작.
end;

function TScrollBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScrollBar.UIAToggle;
begin
  // 스크롤바는 Toggle 패턴 미지원 — 무동작.
end;

function TScrollBar.UIAReadOnly: Boolean;
begin
  // 스크롤바는 값 설정이 가능하다 → RangeValue IsReadOnly=False.
  Result := False;
end;

procedure TScrollBar.UIASetValue(const AValue: string);
begin
  // 스크롤바는 (문자열) Value 패턴 미지원 — RangeValue 의 SetValue(Double) 로 값을 바꾼다.
end;

function TScrollBar.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TScrollBar.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TScrollBar.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TScrollBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TScrollBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScrollBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TScrollBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TScrollBar.UIARange: TUIARange;
begin
  Result.Value := FPosition;
  Result.Min := FMin;
  Result.Max := FMax;
  if FPageSize > 0 then
  begin
    Result.LargeChange := FPageSize;
  end
  else
  if FMax > FMin then
  begin
    Result.LargeChange := (FMax - FMin) / 10;
  end
  else
  begin
    Result.LargeChange := 0;
  end;
  Result.SmallChange := 1;
  Result.ReadOnly := False;
end;

procedure TScrollBar.UIARangeSetValue(const AValue: Double);
begin
  // SetPosition 이 EnsureRange 로 FMin..FMax 클램프를 수행한다.
  UserScroll(scPosition, sccProgram, Round(AValue));
  UserScroll(scEndScroll, sccProgram, FPosition);
end;

function TScrollBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TScrollBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TProgressBar, TSlider, TScrollBar]);

end.
