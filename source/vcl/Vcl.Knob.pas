/// <summary>
///   D2D 회전 노브 — 슬라이더와 같은 값 어휘를 원형 다이얼로 표현하는 입력 컨트롤.
/// </summary>
/// <remarks>
///   값·이벤트는 <c>TSlider</c>(<c>Vcl.RangeControls</c>)와 같다 — <c>Min</c>/<c>Max</c>/
///   <c>Position</c>(Integer) · <c>OnChange</c> · 화살표는 범위의 1/20.
///   <para>계기판 <c>TGauge</c>(<c>Vcl.Gauge</c>)와 각도 어휘(<c>StartAngle</c>·
///   <c>SweepAngle</c>)는 겹치지만 그쪽은 <b>읽기 전용 표시기</b>다 — 파생하지 않는다.</para>
/// </remarks>
unit Vcl.Knob;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>노브 몸통 모양.</summary>
  TKnobStyle = (
    /// <summary>단색 원판 + 얇은 테두리(기본). 다른 SC 컨트롤과 같은 톤.</summary>
    kstFlat,
    /// <summary>위→아래 그라디언트와 명암 테두리로 입체감을 낸 손잡이.</summary>
    kstMetallic,
    /// <summary>몸통 없이 굵은 링만. 가운데를 값·아이콘에 내준다.</summary>
    kstRing,
    /// <summary>테두리 선 하나. 채우지 않는다.</summary>
    kstMinimal
  );

  /// <summary>지시자(값을 가리키는 표식) 모양.</summary>
  TKnobIndicator = (
    /// <summary>둥근 막대(기본).</summary>
    kinCapsule,
    /// <summary>가는 직선.</summary>
    kinLine,
    /// <summary>가장자리 점.</summary>
    kinDot,
    /// <summary>바깥을 가리키는 삼각 마커.</summary>
    kinTriangle,
    /// <summary>표식 없음 — 값 호(<c>ShowArc</c>)만으로 나타낼 때.</summary>
    kinNone
  );

  /// <summary>값 호가 어디에서부터 차오르는지.</summary>
  TKnobArcOrigin = (
    /// <summary><c>Min</c> 에서 현재값까지(기본).</summary>
    kaoMin,
    /// <summary>
    ///   범위 <b>한가운데</b>에서 현재값까지 — 좌우로 뻗는다.
    /// </summary>
    /// <remarks>팬·밸런스·트림처럼 0 을 중심으로 ±를 다루는 값에 쓴다.</remarks>
    kaoCenter
  );

  /// <summary>노브 둘레 글자(제목·현재값)의 자리.</summary>
  /// <remarks>
  ///   주의: <c>TSliderCaptionPos</c>/<c>TSliderValuePos</c> 를 쓰지 않는다 — 그쪽 값은
  ///   <c>scpLeft</c>·<c>svpThumb</c>·<c>svpDrag</c> 처럼 <b>직선 트랙과 썸</b>을 전제한
  ///   낱말이라 원형 노브에 대응이 없다. 억지로 물리면 이름과 동작이 어긋난다.
  /// </remarks>
  TKnobTextPos = (
    /// <summary>표시하지 않는다.</summary>
    ktpNone,
    /// <summary>노브 위쪽 줄.</summary>
    ktpTop,
    /// <summary>노브 아래쪽 줄.</summary>
    ktpBottom,
    /// <summary>노브 한가운데.</summary>
    ktpCenter
  );

  /// <summary>
  ///   D2D 회전 노브. 슬라이더와 같은 값을 다이얼로 다룹니다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>회전 끌기에는 사각지대가 있다.</b> <c>SweepAngle</c> 이 360 미만이면 바닥에
  ///   값이 없는 구간이 남는다 — 끌다가 그 위를 지나면 <c>Min</c> 과 <c>Max</c> 사이를
  ///   순간이동한다. 그래서 <b>끌기 중 한 번에 범위의 절반을 넘는 이동은 버린다</b>.
  ///   마우스가 빈 구간을 가로질러도 값은 끝에 붙어 있는다.
  ///   <para><c>Shift</c> 를 누른 채 끌면 각도 변화의 1/5 만 반영해 미세 조정이 된다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TKnob = class(TCustomControl, IAccessibleControl)
  private
    FArcColor: TColor;
    FArcOrigin: TKnobArcOrigin;
    FArcThickness: Integer;
    FBorderColor: TColor;
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <c>CMTextChanged</c> 뿐. }
    FCaption: string;
    FCaptionPos: TKnobTextPos;
    FDefaultPosition: Integer;
    FDragging: Boolean;

    /// <summary>마우스가 위에 있는지. 호버 표시에만 쓴다.</summary>
    FHovering: Boolean;

    { 주의: 끌기 중의 <b>반올림하지 않은</b> 값. Position 만 들고 있으면 Shift 미세 조정에서
      1 미만의 이동이 매번 반올림에 먹혀 영영 움직이지 않는다. }
    FDragValue: Single;
    { 직전 마우스 위치가 가리킨 값 — 끌기의 변화량은 값이 아니라 커서가 움직인 만큼이다. }
    FDragCursor: Single;
    FIndicator: TKnobIndicator;
    FIndicatorColor: TColor;
    FIndicatorLength: Integer;
    FIndicatorWidth: Integer;
    FKnobColor: TColor;
    FKnobStyle: TKnobStyle;
    FMax: Integer;
    FMaxCaption: string;
    FMin: Integer;
    FMinCaption: string;
    FPosition: Integer;
    FResetOnDblClick: Boolean;
    FShowArc: Boolean;
    FShowTickLabels: Boolean;
    FShowTicks: Boolean;
    FShowValue: Boolean;
    FSnapToTicks: Boolean;
    FStartAngle: Integer;
    FSubTickCount: Integer;
    FSweepAngle: Integer;
    FTickColor: TColor;
    FTickCount: Integer;
    FTickLabelFormat: string;
    FTickLength: Integer;
    FValueFormat: string;
    FValuePos: TKnobTextPos;

    FOnChange: TNotifyEvent;

    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary><paramref name="APos"/> 가 가리키는 각도(도). 0도=3시, 시계 방향 양수.</summary>
    function  AngleFor(APos: Integer): Single;
    /// <summary>노브 몸통이 놓일 정사각 영역과 눈금·호를 뺀 몸통 반지름을 계산한다.</summary>
    procedure CalcGeometry(const ARect: TRect; out ACenter: TPoint; out ABodyR, AArcR, ATickR: Integer);
    procedure DrawArcValue(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure DrawBody(const ACenter: TPoint; AR: Integer; AKnob, ABorder: TColor);
    procedure DrawEndCaptions(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure DrawIndicator(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure DrawTicks(const ACenter: TPoint; AR: Integer; ATick, ALabelColor: TColor);
    /// <summary>커서 위치를 0..1 진행률로 바꾼다. 사각지대는 가까운 끝으로 잘라 준다.</summary>
    function  FractionFromPoint(AX, AY: Integer; const ACenter: TPoint): Single;
    /// <summary>키보드·휠의 한 걸음 — 슬라이더와 같이 범위의 1/20.</summary>
    function  KeyStep: Integer;
    /// <summary>눈금이 나뉘는 총 칸 수(주 눈금 × (보조+1)).</summary>
    function  TickSteps: Integer;
    procedure ResolveColors(out AKnob, ABorder, AIndicator, AArc, ATick, ATickLabel, AText: TColor);
    /// <summary><c>SnapToTicks</c> 가 켜져 있으면 가장 가까운 눈금 값으로 옮긴다.</summary>
    function  SnapValue(AValue: Single): Single;
    function  ValueText: string;
    procedure SetArcColor(AValue: TColor);
    procedure SetArcOrigin(AValue: TKnobArcOrigin);
    procedure SetArcThickness(AValue: Integer);
    procedure SetBorderColor(AValue: TColor);
    procedure SetCaptionPos(AValue: TKnobTextPos);
    procedure SetIndicator(AValue: TKnobIndicator);
    procedure SetIndicatorColor(AValue: TColor);
    procedure SetIndicatorLength(AValue: Integer);
    procedure SetIndicatorWidth(AValue: Integer);
    procedure SetKnobColor(AValue: TColor);
    procedure SetKnobStyle(AValue: TKnobStyle);
    procedure SetMax(AValue: Integer);
    procedure SetMaxCaption(const AValue: string);
    procedure SetMin(AValue: Integer);
    procedure SetMinCaption(const AValue: string);
    procedure SetPosition(AValue: Integer);
    procedure SetShowArc(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowTicks(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetSnapToTicks(AValue: Boolean);
    procedure SetStartAngle(AValue: Integer);
    procedure SetSubTickCount(AValue: Integer);
    procedure SetSweepAngle(AValue: Integer);
    procedure SetTickColor(AValue: TColor);
    procedure SetTickCount(AValue: Integer);
    procedure SetTickLabelFormat(const AValue: string);
    procedure SetTickLength(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetValuePos(AValue: TKnobTextPos);
  protected
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>.dfm 로드가 끝난 뒤 Min/Max/Position 을 한 번에 맞춘다.</summary>
    /// <remarks>
    ///   주의: <b>로드 중에는 서로 자르지 않는다.</b> 세터가 곧바로 클램프하면 스트리밍
    ///   순서에 값이 좌우된다 — 생성자 기본이 0..100 인데 <c>Max=300</c> 이 <c>Min=200</c>
    ///   보다 먼저 오느냐 나중에 오느냐로 한쪽이 조용히 눌린다.
    /// </remarks>
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    function  WantKeyDlgCode: Word; override;
    /// <summary><see cref="OnChange"/> 를 발화한다.</summary>
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자(노브 제목).</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TCustomControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl — 슬라이더와 같이 RangeValue + Value 두 패턴을 <b>읽기/쓰기</b>로 연다.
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

    { 주의: 선언 순서 = .dfm 스트리밍 순서다. 범위를 넓히는 쪽(Max)을 앞에 둔다. }
    /// <summary>회전 끝(오른쪽 끝)으로 볼 값.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>회전 시작(왼쪽 끝)으로 볼 값.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>현재 값. <see cref="Min"/>~<see cref="Max"/> 범위로 보정해 담습니다.</summary>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>
    ///   눈금에 달라붙게 할지. 켜면 끄는 동안 값이 <b>가장 가까운 눈금</b>으로 옮겨집니다.
    /// </summary>
    /// <remarks>
    ///   주의: 기준은 주 눈금이 아니라 <b>보조 눈금까지 포함한 전체 칸</b>이다
    ///   (<see cref="TickCount"/> × (<see cref="SubTickCount"/> + 1)). 눈에 보이는 눈금과
    ///   붙는 자리가 달라지지 않게 하기 위한 것이다.
    /// </remarks>
    property SnapToTicks: Boolean read FSnapToTicks write SetSnapToTicks default False;
    /// <summary>더블클릭으로 <see cref="DefaultPosition"/> 에 되돌릴지. 기본 False.</summary>
    property ResetOnDblClick: Boolean read FResetOnDblClick write FResetOnDblClick default False;
    /// <summary>더블클릭으로 되돌아갈 값. <see cref="ResetOnDblClick"/> 이 켜져 있을 때만 쓰입니다.</summary>
    property DefaultPosition: Integer read FDefaultPosition write FDefaultPosition default 0;

    { ---- 각도 ---- }

    /// <summary>
    ///   <see cref="Min"/> 이 놓이는 각도(도). 0도가 3시, 시계 방향이 양수입니다.
    ///   기본 135(7시 반).
    /// </summary>
    property StartAngle: Integer read FStartAngle write SetStartAngle default 135;
    /// <summary>
    ///   <see cref="Min"/> 에서 <see cref="Max"/> 까지 도는 각도(도). 기본 270.
    /// </summary>
    /// <remarks>
    ///   주의: <b>360 으로 두면 사각지대가 사라진다</b> — 값이 없는 구간이 없어져 회전 끌기가
    ///   어느 방향으로도 끊기지 않는다. 대신 시작과 끝이 같은 자리라 눈으로 구별되지 않으니
    ///   눈금이나 값 호를 함께 켠다.
    /// </remarks>
    property SweepAngle: Integer read FSweepAngle write SetSweepAngle default 270;

    { ---- 몸통·지시자 ---- }

    /// <summary>노브 몸통 모양.</summary>
    property KnobStyle: TKnobStyle read FKnobStyle write SetKnobStyle default kstFlat;
    /// <summary>
    ///   몸통 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.
    /// </summary>
    /// <remarks>
    ///   <c>kstMetallic</c> 에서는 이 색이 <b>가운데 톤</b>이 되어 위는 밝게 아래는 어둡게
    ///   번진다. <c>kstRing</c> 에서는 링 자체의 색이다.
    /// </remarks>
    property KnobColor: TColor read FKnobColor write SetKnobColor default clNone;
    /// <summary>테두리 색. <c>clNone</c>(기본)이면 스타일/테마를 따릅니다.</summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>지시자 모양.</summary>
    property Indicator: TKnobIndicator read FIndicator write SetIndicator default kinCapsule;
    /// <summary>지시자 색. <c>clNone</c>(기본)이면 테마의 강조색을 씁니다.</summary>
    property IndicatorColor: TColor read FIndicatorColor write SetIndicatorColor default clNone;
    /// <summary>지시자가 몸통 반지름의 몇 %까지 뻗는지(10~100). 기본 74.</summary>
    property IndicatorLength: Integer read FIndicatorLength write SetIndicatorLength default 74;
    /// <summary>지시자 두께(96DPI 기준 px). 기본 6.</summary>
    property IndicatorWidth: Integer read FIndicatorWidth write SetIndicatorWidth default 6;

    { ---- 값 호 ---- }

    /// <summary>몸통 바깥에 현재값만큼 차오르는 호를 그릴지. 기본 False.</summary>
    property ShowArc: Boolean read FShowArc write SetShowArc default False;
    /// <summary>값 호 색. <c>clNone</c>(기본)이면 테마의 강조색을 씁니다.</summary>
    property ArcColor: TColor read FArcColor write SetArcColor default clNone;
    /// <summary>값 호 두께(96DPI 기준 px). 기본 4.</summary>
    property ArcThickness: Integer read FArcThickness write SetArcThickness default 4;
    /// <summary>값 호가 어디에서부터 차오르는지.</summary>
    property ArcOrigin: TKnobArcOrigin read FArcOrigin write SetArcOrigin default kaoMin;

    { ---- 눈금 ---- }

    /// <summary>둘레에 눈금을 그릴지. 기본 True.</summary>
    property ShowTicks: Boolean read FShowTicks write SetShowTicks default True;
    /// <summary>주 눈금이 나누는 칸 수. 눈금 자체는 <c>TickCount + 1</c> 개입니다. 기본 10.</summary>
    property TickCount: Integer read FTickCount write SetTickCount default 10;
    /// <summary>주 눈금 사이에 넣을 보조 눈금 수. 기본 0.</summary>
    property SubTickCount: Integer read FSubTickCount write SetSubTickCount default 0;
    /// <summary>주 눈금 길이(96DPI 기준 px). 보조 눈금은 이 절반입니다. 기본 6.</summary>
    property TickLength: Integer read FTickLength write SetTickLength default 6;
    /// <summary>눈금 색. <c>clNone</c>(기본)이면 테마를 따릅니다.</summary>
    property TickColor: TColor read FTickColor write SetTickColor default clNone;
    /// <summary>주 눈금 옆에 값을 적을지. 기본 False.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default False;
    /// <summary>눈금 값 서식. 비우면 정수 그대로 적습니다.</summary>
    property TickLabelFormat: string read FTickLabelFormat write SetTickLabelFormat;

    { ---- 글자 ---- }

    /// <summary>제목. 비어 있으면 자리를 쓰지 않습니다.</summary>
    property Caption;
    /// <summary>제목 자리.</summary>
    property CaptionPos: TKnobTextPos read FCaptionPos write SetCaptionPos default ktpTop;
    /// <summary>현재 값을 글자로 보일지. 기본 False.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    /// <summary>현재 값 자리. 기본은 노브 한가운데입니다.</summary>
    property ValuePos: TKnobTextPos read FValuePos write SetValuePos default ktpCenter;
    /// <summary>현재 값 서식. 비우면 정수 그대로 적습니다.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat;
    /// <summary>
    ///   회전 시작 쪽에 적을 글자. 기본은 빈 문자열(숨김)입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 고전적인 노브처럼 보이려면 <c>'MIN'</c>/<c>'MAX'</c> 를 넣는다. 기본을 빈 값으로
    ///   둔 이유는 <see cref="MaxCaption"/> 참조.
    /// </remarks>
    property MinCaption: string read FMinCaption write SetMinCaption;
    /// <summary>
    ///   회전 끝 쪽에 적을 글자. 기본은 빈 문자열(숨김)입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본값을 비워 둔 것은 취향이 아니라 스트리밍 제약이다.</b> 문자열 프로퍼티는
    ///   값이 비어 있으면 <c>.dfm</c> 에 저장되지 않는다 — 생성자가 <c>'MAX'</c> 를 넣어
    ///   두면 디자이너에서 지워도 그 사실이 기록되지 않아, 폼을 다시 열면 글자가 되살아난다.
    /// </remarks>
    property MaxCaption: string read FMaxCaption write SetMaxCaption;

    { ---- 이벤트 ---- }

    /// <summary>값이 실제로 바뀌었을 때 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>주의: <b>기본이 True 다</b> — 이 컨트롤은 <b>바탕 위에 얹히는 것</b>이지
    ///   바탕이 아니다. 조상의 기본값(False)을 그대로 두면 부모가 <c>Theme('bg')</c> 가 아닌
    ///   토큰으로 칠할 때마다 <b>이 컨트롤 자리에만 색이 다른 네모</b>가 남는다.</summary>
    property Transparent default True;  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  /// 눈금·호·몸통 사이 간격(96DPI px).
  KNOB_GAP_96 = 3;
  /// 지시자(막대·선)가 중심에서 떨어져 시작하는 비율 — 이미지의 손잡이 표식과 같은 비례.
  KNOB_IND_INNER = 0.34;

{$REGION 'TKnob'}

constructor TKnob.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  TabStop := True;
  Width := 96;
  Height := 96;

  FMin := 0;
  FMax := 100;
  FPosition := 0;
  FDefaultPosition := 0;
  FResetOnDblClick := False;
  FSnapToTicks := False;

  FStartAngle := 135;
  FSweepAngle := 270;

  FKnobStyle := kstFlat;
  FKnobColor := clNone;
  FBorderColor := clNone;
  FIndicator := kinCapsule;
  FIndicatorColor := clNone;
  FIndicatorLength := 74;
  FIndicatorWidth := 6;

  FShowArc := False;
  FArcColor := clNone;
  FArcThickness := 4;
  FArcOrigin := kaoMin;

  FShowTicks := True;
  FTickCount := 10;
  FSubTickCount := 0;
  FTickLength := 6;
  FTickColor := clNone;
  FShowTickLabels := False;

  FCaptionPos := ktpTop;
  FShowValue := False;
  FValuePos := ktpCenter;
  { 주의: <b>빈 문자열로 둔다.</b> 생성자에서 'MIN'/'MAX' 를 넣으면 디자이너에서 지울 수가
    없다 — TWriter 는 문자열 프로퍼티가 빈 값이면 .dfm 에 <b>쓰지 않으므로</b>, 지운 상태가
    저장되지 않고 다시 열면 생성자 값이 되살아난다. 고전적인 노브 모양이 필요하면 쓰는
    쪽에서 'MIN'/'MAX' 를 넣는다(그 값은 비어 있지 않으므로 정상 저장된다). }
  FMinCaption := '';
  FMaxCaption := '';
end;

function TKnob.AngleFor(APos: Integer): Single;
begin
  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit(FStartAngle);
  end;

  Result := FStartAngle + FSweepAngle * ((APos - FMin) / LRange);
end;

procedure TKnob.CalcGeometry(const ARect: TRect; out ACenter: TPoint;
  out ABodyR, AArcR, ATickR: Integer);
begin
  ACenter := Point((ARect.Left + ARect.Right) div 2, (ARect.Top + ARect.Bottom) div 2);

  var LGap := Sc(KNOB_GAP_96);
  var LR := System.Math.Min(ARect.Width, ARect.Height) div 2;

  { 주의: 바깥에서 안으로 깎아 들어간다 — 눈금 라벨 → 눈금 → 값 호 → 몸통 순.
    몸통 크기를 먼저 정하고 나머지를 바깥에 붙이면 컨트롤 밖으로 삐져나간다. }
  if FShowTicks and FShowTickLabels then
  begin
    LR := LR - D2D.TextHeight('0') - LGap;
  end;

  ATickR := LR;
  if FShowTicks then
  begin
    LR := LR - Sc(FTickLength) - LGap;
  end;

  AArcR := 0;
  if FShowArc then
  begin
    var LThick := Sc(FArcThickness);
    AArcR := LR - LThick div 2;
    LR := LR - LThick - LGap;
  end;

  ABodyR := System.Math.Max(4, LR);
end;

procedure TKnob.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  { 주의: 기반 클래스는 호버를 추적하지 않는다 — CM_MOUSEENTER 핸들러가 없어서, 파생이
    직접 잡지 않으면 <b>누를 수 있는 컨트롤인데 마우스를 올려도 아무 반응이 없다</b>. }
  if not FHovering then
  begin
    FHovering := True;
    Invalidate;
  end;
end;

procedure TKnob.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHovering then
  begin
    FHovering := False;
    Invalidate;
  end;
end;

procedure TKnob.DblClick;
begin
  if FResetOnDblClick then
  begin
    Position := FDefaultPosition;
  end;

  inherited;
end;

procedure TKnob.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TKnob.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 주의: 포커스가 없으면 받지 않는다 — 커서만 얹었는데 값이 바뀌면 사고다.
    스크롤 중 지나가다 노브 위를 스쳤을 뿐인 경우가 대부분이다. }
  if not Focused then
  begin
    Exit(False);
  end;

  var LStep := KeyStep;
  if ssShift in AShift then
  begin
    LStep := 1;
  end;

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

procedure TKnob.DrawArcValue(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (AR <= 0) or (FMax <= FMin) then
  begin
    Exit;
  end;

  var LThick := System.Math.Max(1, Sc(FArcThickness));

  var LFrom: Single := FStartAngle;
  if FArcOrigin = kaoCenter then
  begin
    LFrom := AngleFor(FMin + (FMax - FMin) div 2);
  end;

  var LTo := AngleFor(FPosition);
  if SameValue(LFrom, LTo) then
  begin
    Exit;
  end;

  { DrawArc 는 sweep 이 음수면 반시계로 돈다 — 중앙 기준일 때 왼쪽으로 뻗는 경우가 그것이다. }
  D2D.DrawArc(ACenter.X, ACenter.Y, AR, LFrom, LTo - LFrom, AColor, 1.0, LThick);
end;

procedure TKnob.DrawBody(const ACenter: TPoint; AR: Integer; AKnob, ABorder: TColor);
begin
  var LBox := Rect(ACenter.X - AR, ACenter.Y - AR, ACenter.X + AR, ACenter.Y + AR);

  case FKnobStyle of
    kstMetallic:
      begin
        { 주의: 원 밖으로 새지 않게 <b>경로 클립</b>을 씌우고 세로 그라디언트를 칠한다.
          FillRadialGradient 로는 위가 밝고 아래가 어두운 손잡이 느낌이 나오지 않는다
          (그쪽은 가운데가 밝은 구슬이 된다). }
        D2D.BeginPath;
        D2D.PathArc(ACenter.X, ACenter.Y, AR, 0, 2 * Pi);
        D2D.ClosePath;
        D2D.PushClipPath;
        try
          D2D.FillGradientRect(LBox, BlendColor(AKnob, clWhite, 0.22),
            BlendColor(AKnob, clBlack, 0.20), True);
        finally
          D2D.PopClip;
        end;

        { 위쪽은 밝게, 아래쪽은 어둡게 — 테두리 두 겹으로 도드라지게 한다. }
        D2D.DrawEllipse(LBox, BlendColor(AKnob, clBlack, 0.35), 1.0, Sc(1.5));
        D2D.DrawArc(ACenter.X, ACenter.Y, AR - Sc(1), 190, 160,
          BlendColor(AKnob, clWhite, 0.45), 0.65, Sc(1.5));
      end;

    kstRing:
      begin
        D2D.DrawArc(ACenter.X, ACenter.Y, AR - Sc(3), 0, 360, AKnob, 1.0, Sc(6));
      end;

    kstMinimal:
      begin
        D2D.DrawEllipse(LBox, ABorder, 1.0, Sc(1.0));
      end;
  else
    { kstFlat }
    D2D.FillCircle(ACenter.X, ACenter.Y, AR, AKnob);
    D2D.DrawEllipse(LBox, ABorder, 1.0, Sc(1.0));
  end;

  if Focused then
  begin
    var LFocusR := AR + Sc(2);
    D2D.DrawEllipse(Rect(ACenter.X - LFocusR, ACenter.Y - LFocusR,
      ACenter.X + LFocusR, ACenter.Y + LFocusR), Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

procedure TKnob.DrawEndCaptions(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (FMinCaption = '') and (FMaxCaption = '') then
  begin
    Exit;
  end;

  var LH := D2D.TextHeight('0');
  var LR := AR + Sc(KNOB_GAP_96);

  { 주의: 고정 좌표(왼쪽 아래·오른쪽 아래)로 박지 않는다 — StartAngle/SweepAngle 을 바꾸면
    끝이 어디로든 가므로, <b>실제 시작·끝 각도</b> 자리에 붙여야 따라간다. }
  for var I := 0 to 1 do
  begin
    var LText := FMinCaption;
    var LDeg := FStartAngle;
    if I = 1 then
    begin
      LText := FMaxCaption;
      LDeg := FStartAngle + FSweepAngle;
    end;

    if LText = '' then
    begin
      Continue;
    end;

    var LRad := DegToRad(LDeg);
    var LX := ACenter.X + Round(LR * Cos(LRad));
    var LY := ACenter.Y + Round(LR * Sin(LRad));
    var LW := D2D.TextWidth(LText);

    D2D.DrawTextRect(Rect(LX - LW, LY - LH div 2, LX + LW, LY + LH div 2),
      LText, taCenter, AColor, 1.0, 0, False);
  end;
end;

procedure TKnob.DrawIndicator(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (FIndicator = kinNone) or (AR <= 0) then
  begin
    Exit;
  end;

  var LRad := DegToRad(AngleFor(FPosition));
  var LCos := Cos(LRad);
  var LSin := Sin(LRad);

  var LOuter := AR * (EnsureRange(FIndicatorLength, 10, 100) / 100);
  var LInner := AR * KNOB_IND_INNER;
  var LW := System.Math.Max(1, Sc(FIndicatorWidth));

  var LX2 := ACenter.X + Round(LOuter * LCos);
  var LY2 := ACenter.Y + Round(LOuter * LSin);

  case FIndicator of
    kinLine:
      begin
        D2D.DrawLine(ACenter.X + Round(LInner * LCos), ACenter.Y + Round(LInner * LSin),
          LX2, LY2, AColor, 1.0, System.Math.Max(1.0, LW / 2));
      end;

    kinDot:
      begin
        D2D.FillCircle(LX2, LY2, System.Math.Max(2, LW), AColor);
      end;

    kinTriangle:
      begin
        { 바깥을 가리키는 삼각 — 꼭짓점은 지시자 끝, 밑변은 그 안쪽에 수직으로. }
        var LBaseX := ACenter.X + Round((LOuter - LW * 1.6) * LCos);
        var LBaseY := ACenter.Y + Round((LOuter - LW * 1.6) * LSin);
        D2D.FillTriangle(Point(LX2, LY2),
          Point(LBaseX - Round(LW * LSin), LBaseY + Round(LW * LCos)),
          Point(LBaseX + Round(LW * LSin), LBaseY - Round(LW * LCos)), AColor);
      end;
  else
    { kinCapsule — 굵은 막대 양 끝에 원을 얹어 둥근 캡을 만든다.
      주의: D2D 의 기본 선 끝은 평평해서, 선만 그리면 이미지의 손잡이 표식이 되지 않는다. }
    var LX1 := ACenter.X + Round(LInner * LCos);
    var LY1 := ACenter.Y + Round(LInner * LSin);
    var LCapR := System.Math.Max(1, LW div 2);

    D2D.DrawLine(LX1, LY1, LX2, LY2, AColor, 1.0, LW);
    D2D.FillCircle(LX1, LY1, LCapR, AColor);
    D2D.FillCircle(LX2, LY2, LCapR, AColor);
  end;
end;

procedure TKnob.DrawTicks(const ACenter: TPoint; AR: Integer; ATick, ALabelColor: TColor);
begin
  if not FShowTicks then
  begin
    Exit;
  end;

  var LSteps := TickSteps;
  var LSub := System.Math.Max(0, FSubTickCount);
  var LLen := System.Math.Max(1, Sc(FTickLength));
  var LSubLen := System.Math.Max(1, LLen div 2);
  var LLabelH := D2D.TextHeight('0');

  for var I := 0 to LSteps do
  begin
    var LIsMajor := (I mod (LSub + 1)) = 0;
    var LThisLen := LSubLen;
    if LIsMajor then
    begin
      LThisLen := LLen;
    end;

    var LRad := DegToRad(FStartAngle + FSweepAngle * (I / LSteps));
    var LCos := Cos(LRad);
    var LSin := Sin(LRad);
    var LFrom := AR - LThisLen;

    D2D.DrawLine(ACenter.X + Round(LFrom * LCos), ACenter.Y + Round(LFrom * LSin),
      ACenter.X + Round(AR * LCos), ACenter.Y + Round(AR * LSin),
      ATick, 1.0, Sc(1.0));

    if LIsMajor and FShowTickLabels then
    begin
      var LVal := FMin + MulDiv(I, FMax - FMin, LSteps);
      var LTxt := IntToStr(LVal);
      if FTickLabelFormat <> '' then
      begin
        { 서식이 인자와 안 맞아도 노브가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
        try
          LTxt := Format(FTickLabelFormat, [LVal]);
        except
          on E: EConvertError do
          begin
            LTxt := IntToStr(LVal);
          end;
        end;
      end;

      var LLR := AR + Sc(KNOB_GAP_96) + LLabelH div 2;
      var LLX := ACenter.X + Round(LLR * LCos);
      var LLY := ACenter.Y + Round(LLR * LSin);
      var LLW := D2D.TextWidth(LTxt);

      { 주의: 눈금 값에 말줄임이 있어서는 안 된다 — 사각을 글자 폭에 맞춰 주고 패딩 0·트리밍 끔. }
      D2D.DrawTextRect(Rect(LLX - LLW, LLY - LLabelH div 2, LLX + LLW, LLY + LLabelH div 2),
        LTxt, taCenter, ALabelColor, 1.0, 0, False);
    end;
  end;
end;

function TKnob.FractionFromPoint(AX, AY: Integer; const ACenter: TPoint): Single;
begin
  var LDeg := RadToDeg(ArcTan2(AY - ACenter.Y, AX - ACenter.X));

  { StartAngle 부터 한 바퀴를 창으로 잡는다. }
  while LDeg < FStartAngle do
  begin
    LDeg := LDeg + 360;
  end;

  while LDeg >= FStartAngle + 360 do
  begin
    LDeg := LDeg - 360;
  end;

  var LRel := LDeg - FStartAngle;
  if LRel <= FSweepAngle then
  begin
    Exit(LRel / FSweepAngle);
  end;

  { 사각지대 — 빈 구간의 가운데를 기준으로 가까운 끝에 붙인다. }
  if LRel < FSweepAngle + (360 - FSweepAngle) / 2 then
  begin
    Result := 1.0;
  end
  else
  begin
    Result := 0.0;
  end;
end;

function TKnob.KeyStep: Integer;
begin
  Result := System.Math.Max(1, (FMax - FMin) div 20);
end;

procedure TKnob.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  var LStep := KeyStep;

  case Key of
    VK_LEFT, VK_DOWN:
      begin
        Position := FPosition - LStep;
      end;
    VK_RIGHT, VK_UP:
      begin
        Position := FPosition + LStep;
      end;
    VK_HOME:
      begin
        Position := FMin;
      end;
    VK_END:
      begin
        Position := FMax;
      end;
    { 주의: PgUp 은 위쪽 화살표와 같은 방향이어야 한다 — TSlider 와 같은 규칙. }
    VK_PRIOR:
      begin
        Position := FPosition + LStep * 5;
      end;
    VK_NEXT:
      begin
        Position := FPosition - LStep * 5;
      end;
  end;
end;

procedure TKnob.Loaded;
begin
  inherited;

  if FMax < FMin then
  begin
    FMax := FMin;
  end;

  FPosition := EnsureRange(FPosition, FMin, FMax);
  Invalidate;
end;

procedure TKnob.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or not Enabled then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(ClientRect, LCenter, LBodyR, LArcR, LTickR);

  { 주의: 두 번 누르기의 둘째 누름에는 값을 옮기지 않는다 — DblClick 이 기본값으로 되돌린 뒤 이 누름이 다시 누른 각도로
    놓아, 되돌리기가 보이지도 않고 OnChange 만 두 번 났다. }
  if FResetOnDblClick and (ssDouble in AShift) then
  begin
    Exit;
  end;

  FDragging := True;
  FDragValue := FMin + FractionFromPoint(AX, AY, LCenter) * (FMax - FMin);
  FDragCursor := FDragValue;
  Position := Round(SnapValue(FDragValue));
end;

procedure TKnob.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not FDragging then
  begin
    Exit;
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(ClientRect, LCenter, LBodyR, LArcR, LTickR);

  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit;
  end;

  { 주의: 변화량은 직전 커서 위치와의 차다. 지금 값과의 차로 잡으면 Shift 미세 조정이 「커서 쪽으로 거리의 1/5 씩 따라붙기」가
    되고, 값이 뒤처져 차이가 범위의 절반을 넘는 순간부터 모든 이동이 아래의 사각지대 판정에 걸려 노브가 얼어붙는다. }
  var LTarget := FMin + FractionFromPoint(AX, AY, LCenter) * LRange;
  var LDelta := LTarget - FDragCursor;
  FDragCursor := LTarget;

  { 주의: 사각지대를 가로지른 이동은 버린다 — 한 번의 마우스 이동이 범위의 절반을 넘을
    수는 없다. 이 줄이 없으면 바닥의 빈 구간을 스치는 순간 값이 MIN↔MAX 로 튄다. }
  if Abs(LDelta) > LRange * 0.5 then
  begin
    Exit;
  end;

  if ssShift in AShift then
  begin
    LDelta := LDelta / 5;
  end;

  FDragValue := EnsureRange(FDragValue + LDelta, FMin, FMax);
  Position := Round(SnapValue(FDragValue));
end;

procedure TKnob.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 값이 돈다 — 상태를 내린다. }
  FDragging := False;
end;

procedure TKnob.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FDragging := False;
  inherited;
end;

procedure TKnob.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LKnob: TColor;
  var LBorder: TColor;
  var LIndicator: TColor;
  var LArc: TColor;
  var LTick: TColor;
  var LTickLabel: TColor;
  var LText: TColor;
  ResolveColors(LKnob, LBorder, LIndicator, LArc, LTick, LTickLabel, LText);

  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, BackgroundColor(Theme('bg')), LBg);
  D2D.Clear(LBg);

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  { 제목·값 줄을 먼저 떼어 낸 나머지가 노브 자리다. }
  var LArea := ClientRect;
  var LLineH := D2D.TextHeight('0');

  var LCaptionRect := TRect.Empty;
  if (FCaption <> '') and (FCaptionPos in [ktpTop, ktpBottom]) then
  begin
    if FCaptionPos = ktpTop then
    begin
      LCaptionRect := Rect(LArea.Left, LArea.Top, LArea.Right, LArea.Top + LLineH);
      LArea.Top := LCaptionRect.Bottom;
    end
    else
    begin
      LCaptionRect := Rect(LArea.Left, LArea.Bottom - LLineH, LArea.Right, LArea.Bottom);
      LArea.Bottom := LCaptionRect.Top;
    end;
  end;

  var LValueRect := TRect.Empty;
  if FShowValue and (FValuePos in [ktpTop, ktpBottom]) then
  begin
    if FValuePos = ktpTop then
    begin
      LValueRect := Rect(LArea.Left, LArea.Top, LArea.Right, LArea.Top + LLineH);
      LArea.Top := LValueRect.Bottom;
    end
    else
    begin
      LValueRect := Rect(LArea.Left, LArea.Bottom - LLineH, LArea.Right, LArea.Bottom);
      LArea.Bottom := LValueRect.Top;
    end;
  end;

  { MIN/MAX 글자는 눈금 바깥에 놓이므로 아래·양옆으로 한 줄만큼 자리를 비워 준다. }
  if (FMinCaption <> '') or (FMaxCaption <> '') then
  begin
    LArea.Inflate(-LLineH, -LLineH div 2);
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(LArea, LCenter, LBodyR, LArcR, LTickR);

  DrawTicks(LCenter, LTickR, LTick, LTickLabel);

  if FShowArc then
  begin
    DrawArcValue(LCenter, LArcR, LArc);
  end;

  DrawBody(LCenter, LBodyR, LKnob, LBorder);
  DrawIndicator(LCenter, LBodyR, LIndicator);
  DrawEndCaptions(LCenter, LTickR, LTickLabel);

  if not LCaptionRect.IsEmpty then
  begin
    D2D.DrawTextRect(LCaptionRect, FCaption, taCenter, LText);
  end;

  if FShowValue then
  begin
    if FValuePos = ktpCenter then
    begin
      D2D.DrawTextRect(Rect(LCenter.X - LBodyR, LCenter.Y - LLineH div 2,
        LCenter.X + LBodyR, LCenter.Y + LLineH div 2), ValueText, taCenter, LText);
    end
    else
    if not LValueRect.IsEmpty then
    begin
      D2D.DrawTextRect(LValueRect, ValueText, taCenter, LText);
    end;
  end;
end;

procedure TKnob.ResolveColors(out AKnob, ABorder, AIndicator, AArc, ATick,
  ATickLabel, AText: TColor);
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  if FKnobColor <> clNone then
  begin
    AKnob := FKnobColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.Bg, Theme('control.bg'), AKnob);
  end;

  { 호버 — 몸통을 조금 들어 올린다. 노브는 잡아 돌리는 물건이라 "여기가 잡힌다"가
    보여야 한다. }
  if FHovering and Enabled then
  begin
    AKnob := BlendColor(AKnob, clWhite, 0.12);
  end;

  if FBorderColor <> clNone then
  begin
    ABorder := FBorderColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.BorderColor, Theme('border'), ABorder);
  end;

  if FIndicatorColor <> clNone then
  begin
    AIndicator := FIndicatorColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), AIndicator);
  end;

  AArc := FArcColor;
  if AArc = clNone then
  begin
    AArc := AIndicator;
  end;

  ATick := FTickColor;
  if ATick = clNone then
  begin
    ATick := Theme('border.subtle');
  end;

  ATickLabel := Theme('text.secondary');
  ResolveStyleColor(LStyle.Fg, Theme('text'), AText);
end;

procedure TKnob.SetArcColor(AValue: TColor);
begin
  if FArcColor <> AValue then
  begin
    FArcColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetArcOrigin(AValue: TKnobArcOrigin);
begin
  if FArcOrigin <> AValue then
  begin
    FArcOrigin := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetArcThickness(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FArcThickness <> AValue then
  begin
    FArcThickness := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

function TKnob.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TKnob.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;
  Invalidate;
end;

procedure TKnob.SetCaptionPos(AValue: TKnobTextPos);
begin
  if FCaptionPos <> AValue then
  begin
    FCaptionPos := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicator(AValue: TKnobIndicator);
begin
  if FIndicator <> AValue then
  begin
    FIndicator := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorColor(AValue: TColor);
begin
  if FIndicatorColor <> AValue then
  begin
    FIndicatorColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorLength(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 10, 100);
  if FIndicatorLength <> AValue then
  begin
    FIndicatorLength := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorWidth(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FIndicatorWidth <> AValue then
  begin
    FIndicatorWidth := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetKnobColor(AValue: TColor);
begin
  if FKnobColor <> AValue then
  begin
    FKnobColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetKnobStyle(AValue: TKnobStyle);
begin
  if FKnobStyle <> AValue then
  begin
    FKnobStyle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetMax(AValue: Integer);
begin
  if not (csLoading in ComponentState) and (AValue < FMin) then
  begin
    AValue := FMin;
  end;

  if FMax <> AValue then
  begin
    FMax := AValue;
    { 잘린 값도 바뀐 값이다 — 설정자를 거쳐 OnChange·보조기술 통지를 낸다. 필드에 바로 쓰면 값을 묶어 둔 쪽이 옛 값에
      남는다. }
    if not (csLoading in ComponentState) and (FPosition > FMax) then
    begin
      Position := FMax;
    end;

    Invalidate;
  end;
end;

procedure TKnob.SetMaxCaption(const AValue: string);
begin
  if FMaxCaption <> AValue then
  begin
    FMaxCaption := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetMin(AValue: Integer);
begin
  if not (csLoading in ComponentState) and (AValue > FMax) then
  begin
    AValue := FMax;
  end;

  if FMin <> AValue then
  begin
    FMin := AValue;
    if not (csLoading in ComponentState) and (FPosition < FMin) then
    begin
      Position := FMin;
    end;

    Invalidate;
  end;
end;

procedure TKnob.SetMinCaption(const AValue: string);
begin
  if FMinCaption <> AValue then
  begin
    FMinCaption := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetPosition(AValue: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    AValue := EnsureRange(AValue, FMin, FMax);
  end;

  if FPosition = AValue then
  begin
    Exit;
  end;

  { 주의: 값이 바뀐 이 자리에서만 보조기술에 알린다 — 노브는 포커스가 그대로인 채 값만
    바뀌는 자리라, 알리지 않으면 스크린리더가 아무 일도 없었다고 여긴다. }
  var LOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FPosition);

  Invalidate;
  DoChange;
end;

procedure TKnob.SetShowArc(AValue: Boolean);
begin
  if FShowArc <> AValue then
  begin
    FShowArc := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowTicks(AValue: Boolean);
begin
  if FShowTicks <> AValue then
  begin
    FShowTicks := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSnapToTicks(AValue: Boolean);
begin
  if FSnapToTicks <> AValue then
  begin
    FSnapToTicks := AValue;
    if FSnapToTicks then
    begin
      Position := Round(SnapValue(FPosition));
    end;
  end;
end;

procedure TKnob.SetStartAngle(AValue: Integer);
begin
  if FStartAngle <> AValue then
  begin
    FStartAngle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSubTickCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, 20);
  if FSubTickCount <> AValue then
  begin
    FSubTickCount := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSweepAngle(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 30, 360);
  if FSweepAngle <> AValue then
  begin
    FSweepAngle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickColor(AValue: TColor);
begin
  if FTickColor <> AValue then
  begin
    FTickColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 200);
  if FTickCount <> AValue then
  begin
    FTickCount := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickLabelFormat(const AValue: string);
begin
  if FTickLabelFormat <> AValue then
  begin
    FTickLabelFormat := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickLength(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FTickLength <> AValue then
  begin
    FTickLength := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetValuePos(AValue: TKnobTextPos);
begin
  if FValuePos <> AValue then
  begin
    FValuePos := AValue;
    Invalidate;
  end;
end;

function TKnob.SnapValue(AValue: Single): Single;
begin
  Result := AValue;
  if not FSnapToTicks then
  begin
    Exit;
  end;

  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit;
  end;

  var LSteps := TickSteps;
  var LIdx := Round((AValue - FMin) / LRange * LSteps);
  Result := FMin + LIdx * LRange / LSteps;
end;

procedure TKnob.ThemeChanged;
begin
  Invalidate;
end;

function TKnob.TickSteps: Integer;
begin
  { 총 분할 수 = TickCount × (SubTickCount + 1) — 그래야 주 눈금이 항상 격자에 얹힌다
    (TSlider 의 눈금 규칙과 같다). }
  Result := System.Math.Max(1, FTickCount) * (System.Math.Max(0, FSubTickCount) + 1);
end;

function TKnob.ValueText: string;
begin
  if FValueFormat = '' then
  begin
    Result := IntToStr(FPosition);
    Exit;
  end;

  { 서식이 인자와 안 맞아도 노브가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
  try
    Result := Format(FValueFormat, [FPosition]);
  except
    on E: EConvertError do
    begin
      Result := IntToStr(FPosition);
    end;
  end;
end;

function TKnob.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

function TKnob.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TKnob.UIAName: string;
begin
  Result := FCaption;
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TKnob.UIAValue: string;
begin
  // 주의: RangeValue 만 노출하면 값을 읽지 못하는 소비자가 많다 — TSlider 와 같이 둘 다 준다.
  Result := IntToStr(FPosition);
end;

function TKnob.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue, upValue];
end;

function TKnob.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TKnob.UIAInvoke;
begin
  // 노브는 Invoke 패턴 미지원 — 무동작.
end;

function TKnob.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TKnob.UIAToggle;
begin
  // 노브는 Toggle 패턴 미지원 — 무동작.
end;

function TKnob.UIAReadOnly: Boolean;
begin
  // 주의: 진행바와 달리 <b>사용자가 값을 바꿀 수 있는</b> 컨트롤이다.
  Result := not Enabled;
end;

procedure TKnob.UIASetValue(const AValue: string);
begin
  var LValue := 0;
  if TryStrToInt(Trim(AValue), LValue) then
  begin
    Position := LValue;
  end;
end;

function TKnob.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TKnob.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TKnob.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TKnob.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TKnob.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TKnob.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TKnob.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TKnob.UIARange: TUIARange;
begin
  Result.Value := FPosition;
  Result.Min := FMin;
  Result.Max := FMax;
  Result.SmallChange := 1;
  Result.LargeChange := KeyStep;
  Result.ReadOnly := not Enabled;
end;

procedure TKnob.UIARangeSetValue(const AValue: Double);
begin
  Position := Round(AValue);
end;

function TKnob.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TKnob.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
