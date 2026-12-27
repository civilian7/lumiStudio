{ 아날로그 게이지(계기판) — 눈금판 + 바늘 + 수치.

  주의: 핵심은 '정면(face)은 한 번, 바늘만 매번' 이다. 눈금판은 값이 바뀌어도 그대로인데
  매 프레임 다시 그리면 눈금·라벨·구간색을 통째로 다시 계산하게 된다. 정면을
  오프스크린 비트맵 한 장에 구워 두고, 값이 바뀌면 그 비트맵을 얹은 뒤 바늘만 그린다.

  정면은 두 가지로 만들 수 있다.
    gfBuiltin — 눈금·라벨·구간색을 직접 그린다. Min/Max 와 테마를 그대로 따른다.
    gfSvg     — FaceSvg 아트워크를 그린다. 장식적인 계기판(베젤·분절 링 등)에 쓴다.

  둘 다 같은 캐시를 쓰므로, 값이 바뀔 때 드는 비용은 어느 쪽이든 '비트맵 한 장 + 바늘' 이다. }
unit Vcl.Gauge;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,        { TRect — DialRect 의 반환 타입 }
  System.UITypes,
  Winapi.D2D1,
  Winapi.Messages,  { TMessage · CM_TEXTCHANGED — 캡션 갱신 훅 }
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl — 화면 리더·UI 자동화 }
{$ENDREGION}

type
  /// <summary>눈금판을 무엇으로 그릴지.</summary>
  TGaugeFace = (
    /// <summary>
    ///   내장 렌더 — 베젤·눈금·눈금 라벨·구간색을 직접 그린다.
    ///   <c>Minimum</c>/<c>Maximum</c> 과 테마를 그대로 따른다.
    /// </summary>
    gfBuiltin,
    /// <summary>
    ///   <see cref="TGauge.FaceSvg"/> 의 아트워크를 그린다. 장식적인 계기판용.
    /// </summary>
    /// <remarks>
    ///   주의: 그림이 고정이라 <c>Minimum</c>/<c>Maximum</c> 을 바꿔도 그림 속 숫자는 그대로다.
    ///   눈금 숫자가 데이터를 따라가야 하면 <c>gfBuiltin</c> 을 쓴다.
    /// </remarks>
    gfSvg
  );

  /// <summary>바늘 모양.</summary>
  TGaugeNeedle = (
    /// <summary>뿌리가 넓고 끝이 뾰족한 바늘(기본).</summary>
    gnTaper,
    /// <summary>굵기가 일정한 직선.</summary>
    gnLine,
    /// <summary>끝에 화살촉이 달린 바늘.</summary>
    gnArrow,
    /// <summary>바늘 없음 — 구간색·수치만 보여 줄 때.</summary>
    gnNone
  );

  /// <summary>눈금판 안에서 글자를 세로 어디에 둘지.</summary>
  TGaugeTextPos = (
    /// <summary>
    ///   상황에 맞게 자동으로 정한다. <b>바늘도 중심 캡도 없으면 정중앙</b>,
    ///   있으면 중심을 피해 아래쪽(수치)·위쪽(캡션) 빈자리에 둔다.
    /// </summary>
    gtpAuto,
    /// <summary>다이얼 정중앙.</summary>
    gtpCenter,
    /// <summary>중심에서 위쪽.</summary>
    gtpAbove,
    /// <summary>중심에서 아래쪽.</summary>
    gtpBelow,
    /// <summary>눈금판 아래쪽 끝에 붙인다.</summary>
    gtpBottom
  );

  TGauge = class;

  /// <summary>눈금판 위에 색으로 표시할 값 구간(예: 경고 영역).</summary>
  TGaugeRange = class(TCollectionItem)
  private
    FColor: TColor;
    FEndValue: Double;
    FStartValue: Double;

    procedure SetColor(AValue: TColor);
    procedure SetEndValue(AValue: Double);
    procedure SetStartValue(AValue: Double);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>구간 색. <c>clNone</c> 이면 그리지 않는다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>구간의 끝 값.</summary>
    property EndValue: Double read FEndValue write SetEndValue;
    /// <summary>구간의 시작 값.</summary>
    property StartValue: Double read FStartValue write SetStartValue;
  end;

  /// <summary>값 구간 목록.</summary>
  TGaugeRanges = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGaugeRange;
    procedure SetItem(AIndex: Integer; AValue: TGaugeRange);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>구간을 하나 추가한다.</summary>
    /// <param name="AStart">시작 값.</param>
    /// <param name="AEnd">끝 값.</param>
    /// <param name="AColor">구간 색.</param>
    /// <returns>추가된 구간.</returns>
    function Add(AStart, AEnd: Double; AColor: TColor): TGaugeRange; overload;

    /// <summary>인덱스로 구간에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGaugeRange read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   아날로그 게이지. 눈금판 위에서 바늘이 값을 가리키고, 가운데에 수치를 적는다.
  /// </summary>
  /// <remarks>
  ///   <para>각도는 <b>도(°) 단위, 3시 방향이 0, 시계 방향이 양수</b>다. 자동차 계기판처럼
  ///   좌하단에서 시작해 우하단에서 끝내려면 <c>StartAngle=135, SweepAngle=270</c>(기본).
  ///   반원은 <c>StartAngle=180, SweepAngle=180</c>, 온전한 원은 <c>SweepAngle=360</c>.</para>
  ///   <code>
  ///   Gauge.Minimum := 0;
  ///   Gauge.Maximum := 200;
  ///   Gauge.MajorTicks := 8;
  ///   Gauge.Ranges.Add(160, 200, clRed);
  ///   Gauge.Value := 137;          // AnimateValue 면 바늘이 흘러간다
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TGauge = class(TCustomControl, IAccessibleControl)
  private
    FAnimateValue: Boolean;
    FAnimationMs: Integer;
    FCapColor: TColor;
    FCapRadius: Integer;
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <c>CMTextChanged</c> 뿐. }
    FCaption: string;
    FCaptionOffset: Integer;
    FCaptionPosition: TGaugeTextPos;
    FFace: TGaugeFace;
    FFaceSvg: TStrings;
    FMajorTicks: Integer;
    FMaximum: Double;
    FMinimum: Double;
    FMinorTicks: Integer;
    FNeedle: TGaugeNeedle;
    FNeedleColor: TColor;
    FNeedleLength: Integer;
    FNeedleWidth: Integer;
    FRanges: TGaugeRanges;
    FRangeThickness: Integer;
    FShowTrack: Boolean;
    FTrackColor: TColor;
    FRoundCaps: Boolean;
    FGlowIntensity: Single;
    FShowBezel: Boolean;
    FShowTickLabels: Boolean;
    FShowValue: Boolean;
    FStartAngle: Integer;
    FSweepAngle: Integer;
    FTickLabelFormat: string;
    FUnits: string;
    FValue: Double;
    FValueColor: TColor;
    FValueFontSize: Integer;
    FValueFormat: string;
    FValueText: string;
    FValueOffset: Integer;
    FValuePosition: TGaugeTextPos;

    { --- 정면 캐시 --- }
    FFaceBitmap: ID2D1Bitmap;
    FFaceDirty: Boolean;
    FFaceKey: string;
    FLastDeviceGen: Cardinal;

    { --- 바늘 애니메이션 --- }
    FDisplayValue: Double;

    FOnValueChanged: TNotifyEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure FaceSvgChanged(ASender: TObject);
    function  ScF(AValue: Single): Single;
    procedure SetAnimationMs(AValue: Integer);
    procedure SetCapColor(AValue: TColor);
    procedure SetCapRadius(AValue: Integer);
    procedure SetCaptionOffset(AValue: Integer);
    procedure SetCaptionPosition(AValue: TGaugeTextPos);
    procedure SetFace(AValue: TGaugeFace);
    procedure SetFaceSvg(AValue: TStrings);
    procedure SetMajorTicks(AValue: Integer);
    procedure SetMaximum(AValue: Double);
    procedure SetMinimum(AValue: Double);
    procedure SetMinorTicks(AValue: Integer);
    procedure SetNeedle(AValue: TGaugeNeedle);
    procedure SetNeedleColor(AValue: TColor);
    procedure SetNeedleLength(AValue: Integer);
    procedure SetNeedleWidth(AValue: Integer);
    procedure SetRanges(AValue: TGaugeRanges);
    procedure SetRangeThickness(AValue: Integer);
    procedure SetShowTrack(AValue: Boolean);
    procedure SetTrackColor(AValue: TColor);
    procedure SetRoundCaps(AValue: Boolean);
    procedure SetGlowIntensity(AValue: Single);
    procedure SetShowBezel(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetStartAngle(AValue: Integer);
    procedure SetSweepAngle(AValue: Integer);
    procedure SetTickLabelFormat(const AValue: string);
    procedure SetUnits(const AValue: string);
    procedure SetValue(AValue: Double);
    procedure SetValueColor(AValue: TColor);
    procedure SetValueFontSize(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetValueOffset(AValue: Integer);
    procedure SetValuePosition(AValue: TGaugeTextPos);
    procedure SetValueText(const AValue: string);

    /// <summary>
    ///   <c>gtpAuto</c> 를 실제 자리로 푼다.
    /// </summary>
    /// <param name="APos">지정된 위치.</param>
    /// <param name="AIsValue">수치면 True, 캡션이면 False.</param>
    /// <returns><c>gtpAuto</c> 가 아닌 구체적인 위치.</returns>
    function  ResolveTextPos(APos: TGaugeTextPos; AIsValue: Boolean): TGaugeTextPos;
    /// <summary>
    ///   글자 블록을 그릴 위쪽 좌표. 다이얼을 벗어나지 않게 가둔다.
    /// </summary>
    /// <param name="ADial">다이얼 사각형.</param>
    /// <param name="APos">풀린 위치(<c>gtpAuto</c> 아님).</param>
    /// <param name="AOffsetPct">반지름 대비 추가 이동(%). 음수면 위로.</param>
    /// <param name="AHeight">글자 높이.</param>
    /// <returns>그리기 Y 좌표.</returns>
    function  TextBlockTop(const ADial: TRect; APos: TGaugeTextPos;
      AOffsetPct: Integer; AHeight: Single): Integer;

    /// <summary>정면 비트맵이 최신인지 확인하고, 아니면 다시 굽는다.</summary>
    procedure EnsureFaceBitmap;
    /// <summary>정면(베젤·구간·눈금·라벨 또는 SVG)을 현재 렌더 대상에 그린다.</summary>
    procedure PaintFace;
    /// <summary>바늘과 중심 캡을 그린다.</summary>
    procedure PaintNeedle;
    /// <summary>수치·단위·캡션을 그린다.</summary>
    procedure PaintTexts;
    procedure ReadMaximumIsZero(AReader: TReader);
    procedure WriteMaximumIsZero(AWriter: TWriter);
    procedure CMFontChanged(var AMessage: TMessage); message CM_FONTCHANGED;
    function  IsRangesStored: Boolean;
    function  IsMaximumStored: Boolean;
    function  IsTickLabelFormatStored: Boolean;
    function  IsValueFormatStored: Boolean;
  protected
    procedure Resize; override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>최대값 0 을 따로 싣는다 — 실수 속성의 0 은 .dfm 에 쓰이지 않아 생성자의 100 으로 돌아온다.</summary>
    procedure DefineProperties(AFiler: TFiler); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>현재 테마 색을 다시 적용합니다.</summary>
    procedure ApplyTheme; override;

    /// <summary>
    ///   눈금판을 다시 굽게 한다. 눈금·구간·크기에 영향을 주는 것을 바꾼 뒤 호출한다.
    /// </summary>
    /// <remarks>속성 setter 들이 알아서 부르므로 보통은 직접 부를 일이 없다.</remarks>
    procedure InvalidateFace;

    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자(게이지 제목).</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TCustomControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>값을 즉시(애니메이션 없이) 옮긴다.</summary>
    /// <param name="AValue">새 값.</param>
    procedure SetValueNow(AValue: Double);

    /// <summary>값을 각도로 바꾼다.</summary>
    /// <param name="AValue">값.</param>
    /// <returns>도(°) 단위 각도. 3시 방향이 0, 시계 방향이 양수.</returns>
    function ValueToAngle(AValue: Double): Double;

    /// <summary>눈금판이 놓이는 정사각 영역.</summary>
    /// <returns>다이얼 사각형(클라이언트 좌표).</returns>
    function DialRect: TRect;

    { IAccessibleControl — 눈금판은 RangeValue 그 자체다(값·최소·최대). }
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
    function  UIACanSelectMultiple: Boolean;

    /// <summary>바늘이 실제로 가리키는 값 — 애니메이션 중에는 목표값과 다르다.</summary>
    property DisplayValue: Double read FDisplayValue;
  published
    /// <summary>True(기본)면 값이 바뀔 때 바늘이 흘러간다.</summary>
    property AnimateValue: Boolean read FAnimateValue write FAnimateValue default True;
    /// <summary>바늘 애니메이션 시간(밀리초). 기본 450.</summary>
    property AnimationMs: Integer read FAnimationMs write SetAnimationMs default 450;
    /// <summary>중심 캡 색. <c>clNone</c> 이면 바늘 색을 쓴다.</summary>
    property CapColor: TColor read FCapColor write SetCapColor default clNone;
    /// <summary>중심 캡 반지름(96DPI 논리값). 0 이면 그리지 않는다. 기본 7.</summary>
    property CapRadius: Integer read FCapRadius write SetCapRadius default 7;
    /// <summary>가운데 수치 위에 적는 설명.</summary>
    property Caption;
    /// <summary>캡션 위치를 반지름 대비 %만큼 더 옮긴다. 음수면 위로. 기본 0.</summary>
    property CaptionOffset: Integer read FCaptionOffset write SetCaptionOffset default 0;
    /// <summary>캡션의 세로 위치. 기본 자동.</summary>
    property CaptionPosition: TGaugeTextPos read FCaptionPosition write SetCaptionPosition default gtpAuto;
    /// <summary>눈금판을 무엇으로 그릴지.</summary>
    property Face: TGaugeFace read FFace write SetFace default gfBuiltin;
    /// <summary>
    ///   <c>Face = gfSvg</c> 일 때 그릴 SVG 문서. 다이얼 사각형에 맞춰 늘려 그린다.
    /// </summary>
    property FaceSvg: TStrings read FFaceSvg write SetFaceSvg;
    /// <summary>큰 눈금 개수(구간 수). 눈금선은 이보다 하나 많다. 기본 8.</summary>
    property MajorTicks: Integer read FMajorTicks write SetMajorTicks default 8;
    /// <summary>눈금 최대값. 기본 100.</summary>
    property Maximum: Double read FMaximum write SetMaximum stored IsMaximumStored;
    /// <summary>눈금 최소값. 기본 0.</summary>
    property Minimum: Double read FMinimum write SetMinimum;
    /// <summary>큰 눈금 사이에 넣을 작은 눈금 개수. 0 이면 그리지 않는다. 기본 4.</summary>
    property MinorTicks: Integer read FMinorTicks write SetMinorTicks default 4;
    /// <summary>바늘 모양.</summary>
    property Needle: TGaugeNeedle read FNeedle write SetNeedle default gnTaper;
    /// <summary>바늘 색. <c>clNone</c> 이면 테마의 강조색.</summary>
    property NeedleColor: TColor read FNeedleColor write SetNeedleColor default clNone;
    /// <summary>바늘 길이(다이얼 반지름 대비 %). 기본 78.</summary>
    property NeedleLength: Integer read FNeedleLength write SetNeedleLength default 78;
    /// <summary>바늘 뿌리 두께(96DPI 논리값). 기본 6.</summary>
    property NeedleWidth: Integer read FNeedleWidth write SetNeedleWidth default 6;
    /// <summary>색으로 표시할 값 구간들.</summary>
    property Ranges: TGaugeRanges read FRanges write SetRanges stored IsRangesStored;
    /// <summary>구간 띠의 두께(96DPI 논리값). 기본 8.</summary>
    property RangeThickness: Integer read FRangeThickness write SetRangeThickness default 8;

    /// <summary>
    ///   구간이 놓이는 자리에 <b>전체 눈금폭(Min~Max)만큼 흐린 띠</b>를 먼저 깝니다.
    /// </summary>
    /// <remarks>
    ///   주의: 진행 표시로 쓸 때 켠다. 구간을 <c>0~현재값</c> 하나로 두면, 켜지 않았을 때는
    ///   <b>차오른 만큼만</b> 보여 「어디까지 찰 수 있는지」가 화면에 없다. 트랙을 깔면
    ///   빈 부분이 남아 <b>비율이 한눈에</b> 들어온다.
    /// </remarks>
    property ShowTrack: Boolean read FShowTrack write SetShowTrack default False;

    /// <summary>트랙 색. <c>clNone</c>(기본)이면 테마의 <c>chart.border</c> 를 씁니다.</summary>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;

    /// <summary>구간·트랙을 <b>끝이 둥근 선</b>으로 그립니다.</summary>
    /// <remarks>
    ///   주의: 끄면(기본) <b>채운 띠</b>로 그려 끝이 각진다. 켜면 같은 두께의
    ///   <b>스트로크</b>로 그리므로 끝이 둥글어진다 — 진행 표시에 어울린다.
    ///   주의: 구간이 여럿이면 서로 맞닿은 자리도 둥글어져 사이가 벌어져 보인다.
    ///   눈금판처럼 <b>구간을 이어 붙여</b> 쓸 때는 켜지 않는다.
    /// </remarks>
    property RoundCaps: Boolean read FRoundCaps write SetRoundCaps default False;

    /// <summary>구간 둘레에 번지는 빛의 세기(0=없음 ~ 1). 기본 0.</summary>
    /// <remarks>
    ///   주의: <c>FillGlow</c> 를 쓰지 않는다 — 그것은 <b>한 점</b>을 중심으로 번지므로 호를
    ///   따라 빛나지 않는다. 여기서는 같은 호를 <b>굵기를 키워 옅게 두 번</b> 덧그린 뒤
    ///   본선을 얹어 형광 느낌을 낸다.
    /// </remarks>
    property GlowIntensity: Single read FGlowIntensity write SetGlowIntensity;
    /// <summary>True(기본)면 바깥 테두리(베젤)를 그린다.</summary>
    property ShowBezel: Boolean read FShowBezel write SetShowBezel default True;
    /// <summary>True(기본)면 큰 눈금마다 숫자를 적는다.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default True;
    /// <summary>True(기본)면 가운데에 현재 값을 적는다.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default True;
    /// <summary>눈금이 시작하는 각도(도). 3시가 0, 시계 방향이 양수. 기본 135.</summary>
    property StartAngle: Integer read FStartAngle write SetStartAngle default 135;
    /// <summary>눈금이 도는 각도(도). 기본 270. 반원은 180, 온전한 원은 360.</summary>
    property SweepAngle: Integer read FSweepAngle write SetSweepAngle default 270;
    /// <summary>눈금 숫자의 서식(<c>Format</c> 문자열). 기본 <c>'%g'</c>.</summary>
    property TickLabelFormat: string read FTickLabelFormat write SetTickLabelFormat stored IsTickLabelFormatStored;
    /// <summary>수치 뒤에 붙일 단위(예: <c>'km/h'</c>).</summary>
    property Units: string read FUnits write SetUnits;
    /// <summary>현재 값. 범위를 벗어나면 잘린다.</summary>
    property Value: Double read FValue write SetValue;
    /// <summary>가운데 수치의 글자색. <c>clNone</c>(기본)이면 테마의 본문색을 쓴다.</summary>
    /// <remarks>
    ///   주의: <c>Font.Color</c> 는 이 글자에 쓰이지 <b>않는다</b> — 눈금 숫자·캡션과 함께
    ///   테마 토큰을 따르기 때문이다. 바탕을 직접 칠하는 화면(어두운 HUD 등)에서
    ///   대비를 맞추려면 이 프로퍼티를 쓴다.
    /// </remarks>
    property ValueColor: TColor read FValueColor write SetValueColor default clNone;
    /// <summary>
    ///   가운데 수치의 글자 크기(pt). <b>0(기본)이면 다이얼 크기에 맞춰 자동</b>으로 정한다.
    /// </summary>
    /// <remarks>
    ///   자동일 때도 다이얼 폭을 넘으면 넘지 않을 때까지 줄인다 — 단위까지 붙은 문구가
    ///   눈금판 밖으로 삐져나가지 않게 하려는 것이다.
    /// </remarks>
    property ValueFontSize: Integer read FValueFontSize write SetValueFontSize default 0;
    /// <summary>가운데 수치의 서식(<c>Format</c> 문자열). 기본 <c>'%.0f'</c>.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;
    /// <summary>수치 위치를 반지름 대비 %만큼 더 옮긴다. 음수면 위로. 기본 0.</summary>
    property ValueOffset: Integer read FValueOffset write SetValueOffset default 0;
    /// <summary>
    ///   가운데에 <c>Value</c> 대신 <b>이 글자를 그대로</b> 쓴다. 비어 있으면(기본)
    ///   <c>ValueFormat</c> 으로 서식한 수치를 쓴다.
    /// </summary>
    /// <remarks>
    ///   호가 채워지는 비율과 <b>보여 줄 수치의 단위가 다른</b> 계기에 쓴다 — 예컨대
    ///   네트워크 사용량은 호를 「링크 속도 대비 %」로 채우면서 글자는 <c>'31 KB/s'</c>
    ///   라고 적어야 뜻이 통한다. <c>ValueFormat</c> 은 <c>Double</c> 하나만 받으므로
    ///   그런 문구를 만들 수 없다.
    ///   주의: 설정하면 <c>Units</c> 는 붙지 않는다 — 단위까지 포함한 완성된 문구로 본다.
    /// </remarks>
    property ValueText: string read FValueText write SetValueText;
    /// <summary>
    ///   수치의 세로 위치. 기본 자동 — <b>바늘도 캡도 없으면 정중앙</b>, 있으면 아래쪽.
    /// </summary>
    property ValuePosition: TGaugeTextPos read FValuePosition write SetValuePosition default gtpAuto;

    /// <summary><see cref="Value"/> 가 바뀐 뒤 발생한다(애니메이션 시작 시점).</summary>
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Canvas,
  Vcl.Themes,
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId }
{$ENDREGION}

const
  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CPAD = 6;              // 다이얼 바깥 여백
  CBEZEL_W = 2;          // 베젤 두께
  CTICK_MAJOR = 10;      // 큰 눈금 길이
  CTICK_MINOR = 5;       // 작은 눈금 길이
  CTICK_MAJOR_W = 2;     // 큰 눈금 두께
  CTICK_MINOR_W = 1;     // 작은 눈금 두께
  CLABEL_GAP = 6;        // 눈금선과 숫자 사이 간격
  CNEEDLE_TAIL = 12;     // 바늘 뒤쪽으로 나오는 길이(반지름 대비 %)

{$REGION 'TGaugeRange'}
constructor TGaugeRange.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
end;

procedure TGaugeRange.Assign(ASource: TPersistent);
begin
  if not (ASource is TGaugeRange) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TGaugeRange(ASource);
  FColor := LSrc.FColor;
  FEndValue := LSrc.FEndValue;
  FStartValue := LSrc.FStartValue;

  Changed(False);
end;

function TGaugeRange.GetDisplayName: string;
begin
  Result := Format('%g ~ %g', [FStartValue, FEndValue]);
end;

procedure TGaugeRange.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TGaugeRange.SetEndValue(AValue: Double);
begin
  if not SameValue(FEndValue, AValue) then
  begin
    FEndValue := AValue;
    Changed(False);
  end;
end;

procedure TGaugeRange.SetStartValue(AValue: Double);
begin
  if not SameValue(FStartValue, AValue) then
  begin
    FStartValue := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TGaugeRanges'}
constructor TGaugeRanges.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGaugeRange);
end;

function TGaugeRanges.Add(AStart, AEnd: Double; AColor: TColor): TGaugeRange;
begin
  Result := TGaugeRange(inherited Add);

  BeginUpdate;
  try
    Result.StartValue := AStart;
    Result.EndValue := AEnd;
    Result.Color := AColor;
  finally
    EndUpdate;
  end;
end;

function TGaugeRanges.GetItem(AIndex: Integer): TGaugeRange;
begin
  Result := TGaugeRange(inherited Items[AIndex]);
end;

procedure TGaugeRanges.SetItem(AIndex: Integer; AValue: TGaugeRange);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGaugeRanges.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 구간은 정면의 일부다 — 바뀌면 눈금판을 다시 구워야 한다. }
  if Owner is TGauge then
  begin
    TGauge(Owner).InvalidateFace;
  end;
end;
{$ENDREGION}

{$REGION 'TGauge'}
function TGauge.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%.0f');
end;

function TGauge.IsTickLabelFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FTickLabelFormat = '%g');
end;

function TGauge.IsMaximumStored: Boolean;
begin
  Result := Abs(FMaximum - 100) > 1E-9;
end;

function TGauge.IsRangesStored: Boolean;
begin
  Result := Ranges.Count > 0;
end;

constructor TGauge.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FAnimateValue := True;
  FAnimationMs := 450;
  FCapColor := clNone;
  FCapRadius := 7;
  FFace := gfBuiltin;
  FFaceDirty := True;
  FMajorTicks := 8;
  FMaximum := 100;
  FMinimum := 0;
  FMinorTicks := 4;
  FNeedle := gnTaper;
  FNeedleColor := clNone;
  FNeedleLength := 78;
  FNeedleWidth := 6;
  FRangeThickness := 8;
  FShowTrack := False;
  FTrackColor := clNone;
  FRoundCaps := False;
  FGlowIntensity := 0;
  FShowBezel := True;
  FShowTickLabels := True;
  FShowValue := True;
  FStartAngle := 135;
  FSweepAngle := 270;
  FTickLabelFormat := '%g';
  FValueColor := clNone;
  FValueFormat := '%.0f';

  FRanges := TGaugeRanges.Create(Self);

  var LSvg := TStringList.Create;
  LSvg.OnChange := FaceSvgChanged;
  FFaceSvg := LSvg;

  Width := 200;
  Height := 200;
end;

destructor TGauge.Destroy;
begin
  FFaceBitmap := nil;
  FreeAndNil(FRanges);
  FreeAndNil(FFaceSvg);

  inherited Destroy;
end;

function TGauge.ScF(AValue: Single): Single;
begin
  // 주의: Sc 와 같은 식이어야 한다 — 앱 줌이 빠지면 글자 배치(Sc)와 캡·눈금 그림(ScF)이 어긋난다.
  Result := Sc(AValue);
end;

procedure TGauge.DefineProperties(AFiler: TFiler);
begin
  inherited DefineProperties(AFiler);

  { 주의: 실수 속성은 0 이면 쓰지 않는다 — 생성자가 100 을 주므로 -60..0 dB 눈금이 읽을 때 -60..100 이 됐다. }
  AFiler.DefineProperty('MaximumIsZero', ReadMaximumIsZero, WriteMaximumIsZero, FMaximum = 0);
end;

procedure TGauge.ReadMaximumIsZero(AReader: TReader);
begin
  if AReader.ReadBoolean then
  begin
    SetMaximum(0);
  end;
end;

procedure TGauge.WriteMaximumIsZero(AWriter: TWriter);
begin
  AWriter.WriteBoolean(True);
end;

procedure TGauge.CMFontChanged(var AMessage: TMessage);
begin
  inherited;

  // 눈금 글자는 눈금판 비트맵에 구워져 있다 — 글꼴이 바뀌면 다시 굽는다.
  InvalidateFace;
end;

procedure TGauge.InvalidateFace;
begin
  FFaceDirty := True;
  Invalidate;
end;

procedure TGauge.FaceSvgChanged(ASender: TObject);
begin
  InvalidateFace;
end;

procedure TGauge.ApplyTheme;
begin
  inherited ApplyTheme;

  { 정면은 테마 색으로 구워져 있다 — 테마가 바뀌면 다시 구워야 한다. }
  InvalidateFace;
end;

procedure TGauge.Resize;
begin
  inherited Resize;

  InvalidateFace;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  주의: 눈금판은 값·최소·최대를 가진 계기다 — RangeValue 패턴이 그대로 들어맞는다.
  값이 바늘 그림 안에만 있으면 자동화·화면 리더가 읽을 수 없다.
  구간(Ranges)은 읽기 전용 텍스트 요소로 함께 낸다. }

function TGauge.UIARole: TUIARole;
begin
  { 읽기 전용 계기 — 진행률 표시기가 UIA 에서 가장 가까운 역할이다. }
  Result := urProgressBar;
end;

function TGauge.UIAName: string;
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

function TGauge.UIAValue: string;
begin
  { 화면에 적히는 것과 같은 문구로 — 단위까지 붙여 준다. }
  Result := Format(FValueFormat, [FValue]);

  if FUnits <> '' then
  begin
    Result := Result + ' ' + FUnits;
  end;
end;

function TGauge.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upRangeValue];
end;

function TGauge.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGauge.UIAInvoke;
begin
  { 계기는 Invoke 대상이 아니다. }
end;

function TGauge.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGauge.UIAToggle;
begin
  { 토글 없음. }
end;

function TGauge.UIAReadOnly: Boolean;
begin
  { 주의: 표시용 계기다 — 자동화가 값을 밀어 넣지 못하게 한다. }
  Result := True;
end;

procedure TGauge.UIASetValue(const AValue: string);
begin
  { 읽기 전용 — 값 쓰기 미지원. }
end;

function TGauge.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TGauge.UIASelectSelf;
begin
  { 선택 항목이 아니다. }
end;

function TGauge.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.Value := FValue;
  Result.Min := FMinimum;
  Result.Max := FMaximum;
  Result.ReadOnly := True;

  { 눈금 한 칸을 작은 변화량으로 삼는다. }
  var LSpan := FMaximum - FMinimum;

  if (LSpan > 0) and (FMajorTicks > 0) then
  begin
    Result.LargeChange := LSpan / FMajorTicks;

    if FMinorTicks > 0 then
    begin
      Result.SmallChange := Result.LargeChange / (FMinorTicks + 1);
    end
    else
    begin
      Result.SmallChange := Result.LargeChange;
    end;
  end;
end;

procedure TGauge.UIARangeSetValue(const AValue: Double);
begin
  { 읽기 전용 — 무시한다. }
end;

function TGauge.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGauge.UIAExpandSelf(const AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

function TGauge.UIACanSelectMultiple: Boolean;
begin
  Result := False;
end;

function TGauge.UIAElements: TUIAElements;
begin
  { 색 구간을 읽기 전용 텍스트로 낸다 — '정상/주의/위험' 같은 띠가 그림으로만
    있으면 지금 값이 어느 구간인지 자동화가 알 수 없다. }
  Result := nil;

  if FRanges.Count = 0 then
  begin
    Exit;
  end;

  var LTopLeft := ClientToScreen(Point(0, 0));
  var LBotRight := ClientToScreen(Point(Width, Height));
  var LRect := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

  SetLength(Result, FRanges.Count);

  for var I := 0 to FRanges.Count - 1 do
  begin
    var LRng := FRanges[I];

    var LE := Default(TUIAElement);
    LE.Id := I;
    LE.Role := urText;
    LE.Name := Format('%s~%s',
      [Format(FValueFormat, [LRng.StartValue]),
       Format(FValueFormat, [LRng.EndValue])]);
    LE.Value := LE.Name;
    LE.Bounds := LRect;
    LE.Patterns := [upValue];
    LE.Row := -1;
    LE.Col := -1;
    LE.Level := -1;
    LE.ParentId := -1;
    LE.Editable := False;
    LE.Enabled := Enabled;

    { 지금 값이 들어 있는 구간을 '선택된' 것으로 표시한다. }
    LE.Selected := (FValue >= LRng.StartValue) and (FValue <= LRng.EndValue);

    Result[I] := LE;
  end;
end;

procedure TGauge.UIAElementInvoke(const AId: Integer);
begin
  { 구간은 읽기 전용 — Invoke 없음. }
end;

procedure TGauge.UIAElementSelect(const AId: Integer);
begin
  { 선택 없음. }
end;

procedure TGauge.UIAElementToggle(const AId: Integer);
begin
  { 토글 없음. }
end;

procedure TGauge.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

function TGauge.DialRect: TRect;
begin
  var LPad := Sc(CPAD);
  var LSize := Min(Width, Height) - LPad * 2;

  if LSize < 1 then
  begin
    LSize := 1;
  end;

  Result := Rect(
    (Width - LSize) div 2,
    (Height - LSize) div 2,
    (Width - LSize) div 2 + LSize,
    (Height - LSize) div 2 + LSize);
end;

function TGauge.ValueToAngle(AValue: Double): Double;
begin
  var LRange := FMaximum - FMinimum;

  if IsZero(LRange) then
  begin
    Result := FStartAngle;
    Exit;
  end;

  var LNorm := EnsureRange((AValue - FMinimum) / LRange, 0, 1);
  Result := FStartAngle + LNorm * FSweepAngle;
end;

procedure TGauge.PaintFace;
begin
  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) / 2;
  var LCY := (LDial.Top + LDial.Bottom) / 2;
  var LR := LDial.Width / 2;

  { --- SVG 아트워크 --- }
  if FFace = gfSvg then
  begin
    if Trim(FFaceSvg.Text) <> '' then
    begin
      D2D.DrawSvg(FFaceSvg.Text, LDial);
    end;

    Exit;
  end;

  { --- 내장 렌더 --- }
  var LOuter := LR;

  if FShowBezel then
  begin
    D2D.DrawEllipse(LDial, Theme('chart.border'), 1.0, ScF(CBEZEL_W));
    LOuter := LOuter - ScF(CBEZEL_W) - ScF(2);
  end;

  { 구간 띠 — 눈금보다 바깥쪽에 둔다. }
  if (FRanges.Count > 0) or FShowTrack then
  begin
    var LBandOuter := LOuter;
    var LBandInner := LOuter - ScF(FRangeThickness);
    // 스트로크로 그릴 때는 <띠의 한가운데>를 반지름으로 삼아야 같은 자리에 놓인다.
    var LMidR := (LBandOuter + LBandInner) / 2;
    var LWidth := ScF(FRangeThickness);

    var LStroke := SolidStroke;
    LStroke.StartCap := csRound;
    LStroke.EndCap := csRound;

    { 트랙 — 값과 무관하게 Min~Max 전체를 흐리게 깐다. }
    if FShowTrack then
    begin
      var LTrackC := FTrackColor;
      if LTrackC = clNone then
      begin
        LTrackC := Theme('chart.border');
      end;

      var LT0 := ValueToAngle(FMinimum);
      var LT1 := ValueToAngle(FMaximum);
      D2D.BeginPath;
      D2D.PathArc(LCX, LCY, LMidR, DegToRad(LT0), DegToRad(LT1 - LT0));
      if FRoundCaps then
      begin
        D2D.StrokePathEx(ToArgb(LTrackC, 0.22), LWidth, LStroke);
      end
      else
      begin
        D2D.StrokePath(ToArgb(LTrackC, 0.22), LWidth);
      end;
    end;

    for var I := 0 to FRanges.Count - 1 do
    begin
      var LRng := FRanges[I];
      if LRng.Color = clNone then
      begin
        Continue;
      end;

      var LA0 := ValueToAngle(Min(LRng.StartValue, LRng.EndValue));
      var LA1 := ValueToAngle(Max(LRng.StartValue, LRng.EndValue));

      if SameValue(LA0, LA1) then
      begin
        Continue;
      end;

      if FRoundCaps or (FGlowIntensity > 0) then
      begin
        { 형광 — 같은 호를 굵기를 키워 옅게 두 번 덧그린 뒤 본선을 얹는다. }
        if FGlowIntensity > 0 then
        begin
          D2D.BeginPath;
          D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
          D2D.StrokePathEx(ToArgb(LRng.Color, 0.15 * FGlowIntensity),
            LWidth + ScF(8), LStroke);

          D2D.BeginPath;
          D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
          D2D.StrokePathEx(ToArgb(LRng.Color, 0.28 * FGlowIntensity),
            LWidth + ScF(4), LStroke);
        end;

        D2D.BeginPath;
        D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
        D2D.StrokePathEx(ToArgb(LRng.Color, 1.0), LWidth, LStroke);
      end
      else
      begin
        D2D.BeginPath;
        D2D.PathArcBand(LCX, LCY, LBandOuter, LBandInner,
          DegToRad(LA0), DegToRad(LA1 - LA0));
        D2D.FillPath(ToArgb(LRng.Color, 1.0));
      end;
    end;

    LOuter := LBandInner - ScF(2);
  end;

  { 눈금 }
  var LTickColor := Theme('chart.axis');
  var LMajor := Max(1, FMajorTicks);

  { 주의: MajorTicks 를 0 으로 두면 <눈금을 그리지 말라>는 뜻이다. LMajor(Max(1, …))는
    각도를 나누는 데만 쓰고, 몇 개를 그릴지는 따로 센다 — LMajor 로 세면 0 을 줘도
    시작·끝 두 개가 남는다. }
  var LTickLast := -1;
  if FMajorTicks > 0 then
  begin
    LTickLast := LMajor;
  end;

  for var I := 0 to LTickLast do
  begin
    var LA := DegToRad(FStartAngle + FSweepAngle * I / LMajor);
    var LIn := LOuter - ScF(CTICK_MAJOR);

    D2D.BeginPath;
    D2D.MoveTo(LCX + LOuter * Cos(LA), LCY + LOuter * Sin(LA));
    D2D.LineTo(LCX + LIn * Cos(LA), LCY + LIn * Sin(LA));
    D2D.StrokePath(ToArgb(LTickColor, 1.0), ScF(CTICK_MAJOR_W));

    { 작은 눈금은 큰 눈금 사이에 넣는다 — 마지막 큰 눈금 뒤에는 없다. }
    if (FMinorTicks > 0) and (I < LMajor) then
    begin
      for var M := 1 to FMinorTicks do
      begin
        var LMa := DegToRad(FStartAngle +
          FSweepAngle * (I + M / (FMinorTicks + 1)) / LMajor);
        var LMi := LOuter - ScF(CTICK_MINOR);

        D2D.BeginPath;
        D2D.MoveTo(LCX + LOuter * Cos(LMa), LCY + LOuter * Sin(LMa));
        D2D.LineTo(LCX + LMi * Cos(LMa), LCY + LMi * Sin(LMa));
        D2D.StrokePath(ToArgb(LTickColor, 0.55), ScF(CTICK_MINOR_W));
      end;
    end;
  end;

  { 눈금 숫자 }
  if FShowTickLabels then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var LLabelColor := Theme('chart.label');
    var LLabelR := LOuter - ScF(CTICK_MAJOR) - ScF(CLABEL_GAP);

    for var I := 0 to LTickLast do
    begin
      var LA := DegToRad(FStartAngle + FSweepAngle * I / LMajor);
      var LVal := FMinimum + (FMaximum - FMinimum) * I / LMajor;
      var LTxt := Format(FTickLabelFormat, [LVal]);
      var LTs := D2D.MeasureText(LTxt);

      { 글자는 눈금선 안쪽 끝을 중심으로 놓는다 — 반지름 방향으로 밀면 원을 따라 돈다. }
      D2D.DrawText(LTxt,
        Round(LCX + LLabelR * Cos(LA) - LTs.cx / 2),
        Round(LCY + LLabelR * Sin(LA) - LTs.cy / 2),
        LLabelColor);
    end;
  end;
end;

procedure TGauge.PaintNeedle;
begin
  if FNeedle = gnNone then
  begin
    Exit;
  end;

  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) / 2;
  var LCY := (LDial.Top + LDial.Bottom) / 2;
  var LR := LDial.Width / 2;

  var LColor := FNeedleColor;
  if LColor = clNone then
  begin
    LColor := Theme('accent');
  end;

  var LA := DegToRad(ValueToAngle(FDisplayValue));
  var LLen := LR * EnsureRange(FNeedleLength, 5, 100) / 100;
  var LTail := LR * CNEEDLE_TAIL / 100;

  var LCos := Cos(LA);
  var LSin := Sin(LA);

  { 바늘에 수직인 방향 — 뿌리 폭을 벌릴 때 쓴다. }
  var LPX := -LSin;
  var LPY := LCos;
  var LHalf := ScF(FNeedleWidth) / 2;

  case FNeedle of
    gnLine:
      begin
        D2D.BeginPath;
        D2D.MoveTo(LCX - LTail * LCos, LCY - LTail * LSin);
        D2D.LineTo(LCX + LLen * LCos, LCY + LLen * LSin);
        D2D.StrokePath(ToArgb(LColor, 1.0), ScF(Max(1, FNeedleWidth div 2)));
      end;

    gnArrow:
      begin
        var LHeadLen := LLen * 0.22;

        { 자루 }
        D2D.BeginPath;
        D2D.MoveTo(LCX - LTail * LCos, LCY - LTail * LSin);
        D2D.LineTo(LCX + (LLen - LHeadLen) * LCos, LCY + (LLen - LHeadLen) * LSin);
        D2D.StrokePath(ToArgb(LColor, 1.0), ScF(Max(1, FNeedleWidth div 2)));

        { 화살촉 }
        D2D.BeginPath;
        D2D.MoveTo(LCX + LLen * LCos, LCY + LLen * LSin);
        D2D.LineTo(
          LCX + (LLen - LHeadLen) * LCos + LHalf * 2 * LPX,
          LCY + (LLen - LHeadLen) * LSin + LHalf * 2 * LPY);
        D2D.LineTo(
          LCX + (LLen - LHeadLen) * LCos - LHalf * 2 * LPX,
          LCY + (LLen - LHeadLen) * LSin - LHalf * 2 * LPY);
        D2D.ClosePath;
        D2D.FillPath(ToArgb(LColor, 1.0));
      end;
  else
    { gnTaper — 뿌리가 넓고 끝이 뾰족하다. 꼬리는 반대쪽으로 조금 나온다. }
    D2D.BeginPath;
    D2D.MoveTo(LCX + LLen * LCos, LCY + LLen * LSin);
    D2D.LineTo(LCX + LHalf * LPX, LCY + LHalf * LPY);
    D2D.LineTo(LCX - LTail * LCos + LHalf * 0.6 * LPX,
      LCY - LTail * LSin + LHalf * 0.6 * LPY);
    D2D.LineTo(LCX - LTail * LCos - LHalf * 0.6 * LPX,
      LCY - LTail * LSin - LHalf * 0.6 * LPY);
    D2D.LineTo(LCX - LHalf * LPX, LCY - LHalf * LPY);
    D2D.ClosePath;
    D2D.FillPath(ToArgb(LColor, 1.0));
  end;

  { 중심 캡 }
  if FCapRadius > 0 then
  begin
    var LCap := FCapColor;
    if LCap = clNone then
    begin
      LCap := LColor;
    end;

    D2D.FillCircle(LCX, LCY, ScF(FCapRadius), ToArgb(LCap, 1.0));
    D2D.FillCircle(LCX, LCY, ScF(FCapRadius) * 0.45, ToArgb(Theme('bg.card'), 1.0));
  end;
end;

function TGauge.ResolveTextPos(APos: TGaugeTextPos; AIsValue: Boolean): TGaugeTextPos;
begin
  Result := APos;

  if Result <> gtpAuto then
  begin
    Exit;
  end;

  { 주의: 바늘도 중심 캡도 없으면 한가운데가 통째로 비어 있다 — 수치를 굳이 아래로
    밀어 둘 이유가 없다. 구간 띠만 쓰는 도넛형 게이지가 이 경우다. }
  if AIsValue and (FNeedle = gnNone) and (FCapRadius = 0) then
  begin
    Result := gtpCenter;
    Exit;
  end;

  if AIsValue then
  begin
    Result := gtpBelow;
  end
  else
  begin
    Result := gtpAbove;
  end;
end;

function TGauge.TextBlockTop(const ADial: TRect; APos: TGaugeTextPos;
  AOffsetPct: Integer; AHeight: Single): Integer;
begin
  var LCY := (ADial.Top + ADial.Bottom) / 2;
  var LR := ADial.Width / 2;

  { 글자 블록의 '중심' 을 먼저 정하고, 마지막에 높이 절반을 빼 위쪽 좌표로 만든다. }
  var LMid: Double;

  case APos of
    gtpCenter:
      LMid := LCY;

    gtpAbove:
      LMid := LCY - LR * 0.32;

    gtpBottom:
      LMid := ADial.Bottom - AHeight / 2 - Sc(4);
  else
    { gtpBelow — 온전한 원은 아래쪽 빈자리가 없어 중심에 더 가깝게 둔다. }
    if FSweepAngle >= 330 then
    begin
      LMid := LCY + LR * 0.24;
    end
    else
    begin
      LMid := LCY + LR * 0.32;
    end;
  end;

  LMid := LMid + LR * AOffsetPct / 100;

  Result := Round(LMid - AHeight / 2);

  { 다이얼 밖으로 나가지 않게 가둔다. }
  Result := EnsureRange(Result,
    ADial.Top + Sc(2),
    Max(ADial.Top + Sc(2), ADial.Bottom - Round(AHeight) - Sc(2)));
end;

procedure TGauge.PaintTexts;
begin
  if not FShowValue and (FCaption = '') then
  begin
    Exit;
  end;

  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) div 2;
  var LCY := (LDial.Top + LDial.Bottom) div 2;
  var LR := LDial.Width / 2;

  if FShowValue then
  begin
    { ValueText 는 단위까지 포함한 완성된 문구로 본다 — Units 를 덧붙이지 않는다. }
    var LTxt := FValueText;
    if LTxt = '' then
    begin
      LTxt := Format(FValueFormat, [FDisplayValue]);
      if FUnits <> '' then
      begin
        LTxt := LTxt + ' ' + FUnits;
      end;
    end;

    { 자동 크기는 반지름에 비례시킨다. pt 로 넘겨야 하므로 96DPI 기준으로 되돌린다. }
    var LSize := FValueFontSize;
    if LSize <= 0 then
    begin
      LSize := Max(8, Round(LR * 0.17 * 96 / CurrentPPI));
    end;

    { 주의: 단위까지 붙으면 문구가 길어져 눈금판 밖으로 나간다. 다이얼 폭의 62% 안에
      들어올 때까지 줄인다 — 아래쪽은 원이 좁아지므로 폭을 넉넉히 잡지 않는다. }
    var LMaxW := LR * 2 * 0.62;
    { 주의: 한 번은 반드시 재고 시작한다 — 8 보다 작은 크기를 주면 줄이는 고리가 한 번도 돌지 않아 글꼴도 크기도
      정해지지 않은 채(눈금 글꼴, 폭 0) 가운데에서 벗어나 그려졌다. }
    D2D.SetFont(Font.Name, LSize, True);
    var LTs := D2D.MeasureText(LTxt);

    while (LTs.cx > LMaxW) and (LSize > 7) do
    begin
      Dec(LSize);
      D2D.SetFont(Font.Name, LSize, True);
      LTs := D2D.MeasureText(LTxt);
    end;

    var LPos := ResolveTextPos(FValuePosition, True);
    var LBaseY := TextBlockTop(LDial, LPos, FValueOffset, LTs.cy);

    { 주의: 가운데로 보내지 않은 경우에는 중심 캡을 피한다 — 캡 위에 글자가 얹히면
      둘 다 읽기 어려워진다. 사용자가 명시적으로 가운데를 고르면 그 뜻을 따른다. }
    if (LPos = gtpBelow) and (FCapRadius > 0) then
    begin
      LBaseY := Max(LBaseY, LCY + Sc(FCapRadius) + Sc(3));
      LBaseY := Min(LBaseY, LDial.Bottom - Round(LTs.cy) - Sc(2));
    end;

    var LValueC := FValueColor;
    if LValueC = clNone then
    begin
      LValueC := Theme('text');
    end;

    D2D.DrawText(LTxt, LCX - Round(LTs.cx / 2), LBaseY, LValueC);
  end;

  if FCaption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var LCs := D2D.MeasureText(FCaption);

    D2D.DrawText(FCaption, LCX - Round(LCs.cx / 2),
      TextBlockTop(LDial, ResolveTextPos(FCaptionPosition, False), FCaptionOffset, LCs.cy),
      Theme('chart.label'));
  end;
end;

procedure TGauge.EnsureFaceBitmap;
begin
  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: 캐시한 비트맵은 디바이스 소속이다. 디바이스가 재생성되면 죽은 포인터가 되므로
    세대 번호로 감지해 버린다(Vcl.Shell.ShellCtrls 아이콘 캐시와 같은 규칙). }
  if D2D.DeviceGeneration <> FLastDeviceGen then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FFaceBitmap := nil;
  end;

  { 크기·배율이 바뀌면 구워 둔 그림의 해상도가 맞지 않는다. }
  var LKey := Format('%dx%d@%d', [Width, Height, CurrentPPI]);
  if LKey <> FFaceKey then
  begin
    FFaceKey := LKey;
    FFaceBitmap := nil;
  end;

  if Assigned(FFaceBitmap) and not FFaceDirty then
  begin
    Exit;
  end;

  FFaceBitmap := nil;

  if not D2D.BeginOffscreen(Width, Height) then
  begin
    Exit;
  end;

  try
    PaintFace;
  finally
    FFaceBitmap := D2D.EndOffscreen;
  end;

  FFaceDirty := False;
end;

function TGauge.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TGauge.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 계기판 그림은 둥글어 네 귀퉁이가 비어 있다 — 바탕을 먼저 칠한다. 창 렌더타깃은 칠하지 않은 자리를 투명으로
    내보내 <b>검게</b> 보인다. 앱이 Color 를 바꿨으면 그 색, 아니면 테마 바탕이다. }
  var LBg := PlainColor;
  if (LBg = clWindow) or (LBg = clDefault) or (LBg = clNone) then
  begin
    LBg := Theme('bg');
  end;

  D2D.Clear(BackgroundColor(LBg));

  EnsureFaceBitmap;

  if Assigned(FFaceBitmap) then
  begin
    D2D.DrawBitmap(FFaceBitmap, Rect(0, 0, Width, Height));
  end
  else
  begin
    { 오프스크린을 못 얻었을 때도 계기판은 보여야 한다 — 캐시 없이 직접 그린다. }
    PaintFace;
  end;

  PaintNeedle;
  PaintTexts;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;

procedure TGauge.SetValueNow(AValue: Double);
begin
  var LClamped := EnsureRange(AValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));

  { 돌던 애니메이션을 세운다 — 게이지는 바늘 하나만 움직이므로 전부 세워도 안전하다. }
  TAnimate.Stop(Self);

  FValue := LClamped;
  FDisplayValue := LClamped;
  Invalidate;

  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

procedure TGauge.SetValue(AValue: Double);
{ 주의: 익명 메서드가 캡처할 변수는 반드시 var 블록에 둔다 — 인라인 변수를 클로저가
  캡처하면 컴파일되지 않는다. 값을 복사해 두는 이유는 따로 있다: 애니메이션이
  도는 도중에 Value 가 또 바뀌어도 이번 구간의 시작·끝이 흔들리지 않게 하려는 것. }
var
  LFrom: Double;
  LTo: Double;
begin
  var LClamped := EnsureRange(AValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));

  if SameValue(FValue, LClamped) then
  begin
    Exit;
  end;

  { 이전 애니메이션이 남아 있으면 두 개가 겹쳐 바늘이 떤다. }
  TAnimate.Stop(Self);

  LFrom := FDisplayValue;
  LTo := LClamped;
  { 주의: 값이 바뀐 것을 보조기술에 알린다 — 애니메이션은 FDisplayValue 만 움직이므로
    여기서 한 번만 간다. UIARange.Value 가 FValue 이므로 같은 값을 보낸다. }
  var LUIAOld := FValue;
  FValue := LClamped;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FValue);

  if not FAnimateValue or (csDesigning in ComponentState) or
     not HandleAllocated or (FAnimationMs <= 0) then
  begin
    FDisplayValue := LClamped;
    Invalidate;
  end
  else
  begin
    TAnimate.Run(Self, FAnimationMs, ekOutCubic,
      procedure(AProgress: Single)
      begin
        FDisplayValue := LFrom + (LTo - LFrom) * AProgress;
        Invalidate;
      end,
      procedure
      begin
        FDisplayValue := LTo;
        Invalidate;
      end);
  end;

  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

procedure TGauge.SetAnimationMs(AValue: Integer);
begin
  FAnimationMs := Max(0, AValue);
end;

procedure TGauge.SetCapColor(AValue: TColor);
begin
  if FCapColor <> AValue then
  begin
    FCapColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetCapRadius(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FCapRadius <> LClamped then
  begin
    FCapRadius := LClamped;
    Invalidate;
  end;
end;

function TGauge.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TGauge.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;
  Invalidate;
end;

procedure TGauge.SetFace(AValue: TGaugeFace);
begin
  if FFace <> AValue then
  begin
    FFace := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetFaceSvg(AValue: TStrings);
begin
  FFaceSvg.Assign(AValue);
end;

procedure TGauge.SetMajorTicks(AValue: Integer);
begin
  // 0 은 「눈금 없음」이다(PaintFace 가 그렇게 그린다).
  var LClamped := EnsureRange(AValue, 0, 100);

  if FMajorTicks <> LClamped then
  begin
    FMajorTicks := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMaximum(AValue: Double);
begin
  if not SameValue(FMaximum, AValue) then
  begin
    FMaximum := AValue;
    // 도는 바늘 애니메이션을 멈춘다 — 그대로 두면 잘린 값 대신 옛 목표값까지 가서 범위 밖을 가리켰다.
    TAnimate.Stop(Self);
    FValue := EnsureRange(FValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));
    FDisplayValue := FValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMinimum(AValue: Double);
begin
  if not SameValue(FMinimum, AValue) then
  begin
    FMinimum := AValue;
    // 도는 바늘 애니메이션을 멈춘다 — 그대로 두면 잘린 값 대신 옛 목표값까지 가서 범위 밖을 가리켰다.
    TAnimate.Stop(Self);
    FValue := EnsureRange(FValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));
    FDisplayValue := FValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMinorTicks(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 0, 20);

  if FMinorTicks <> LClamped then
  begin
    FMinorTicks := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetNeedle(AValue: TGaugeNeedle);
begin
  if FNeedle <> AValue then
  begin
    FNeedle := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleColor(AValue: TColor);
begin
  if FNeedleColor <> AValue then
  begin
    FNeedleColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleLength(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 5, 100);

  if FNeedleLength <> LClamped then
  begin
    FNeedleLength := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleWidth(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 1, 40);

  if FNeedleWidth <> LClamped then
  begin
    FNeedleWidth := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetRanges(AValue: TGaugeRanges);
begin
  FRanges.Assign(AValue);
end;

procedure TGauge.SetRangeThickness(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FRangeThickness <> LClamped then
  begin
    FRangeThickness := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowTrack(AValue: Boolean);
begin
  if FShowTrack <> AValue then
  begin
    FShowTrack := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetTrackColor(AValue: TColor);
begin
  if FTrackColor <> AValue then
  begin
    FTrackColor := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetRoundCaps(AValue: Boolean);
begin
  if FRoundCaps <> AValue then
  begin
    FRoundCaps := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetGlowIntensity(AValue: Single);
begin
  var LClamped := AValue;
  if LClamped < 0 then
  begin
    LClamped := 0;
  end;

  if LClamped > 1 then
  begin
    LClamped := 1;
  end;

  if not SameValue(FGlowIntensity, LClamped) then
  begin
    FGlowIntensity := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowBezel(AValue: Boolean);
begin
  if FShowBezel <> AValue then
  begin
    FShowBezel := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetStartAngle(AValue: Integer);
begin
  if FStartAngle <> AValue then
  begin
    FStartAngle := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetSweepAngle(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 10, 360);

  if FSweepAngle <> LClamped then
  begin
    FSweepAngle := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetTickLabelFormat(const AValue: string);
begin
  if FTickLabelFormat <> AValue then
  begin
    FTickLabelFormat := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetUnits(const AValue: string);
begin
  if FUnits <> AValue then
  begin
    FUnits := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetCaptionOffset(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, -100, 100);

  if FCaptionOffset <> LClamped then
  begin
    FCaptionOffset := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetCaptionPosition(AValue: TGaugeTextPos);
begin
  if FCaptionPosition <> AValue then
  begin
    FCaptionPosition := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueOffset(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, -100, 100);

  if FValueOffset <> LClamped then
  begin
    FValueOffset := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetValuePosition(AValue: TGaugeTextPos);
begin
  if FValuePosition <> AValue then
  begin
    FValuePosition := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueColor(AValue: TColor);
begin
  if FValueColor <> AValue then
  begin
    FValueColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueText(const AValue: string);
begin
  if FValueText <> AValue then
  begin
    FValueText := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueFontSize(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 0, 200);

  if FValueFontSize <> LClamped then
  begin
    FValueFontSize := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;
{$ENDREGION}

end.
