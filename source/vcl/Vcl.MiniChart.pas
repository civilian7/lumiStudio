{ 대시보드 카드용 간이 차트 — 막대·선·영역·파이·도넛.

  Chart(범용 viz)와 SCStockChart(주식)가 이미 있지만 둘 다 무겁다. 카드 한 장에 들어가는
  작은 차트는 축 장식이 거의 없고 데이터도 십수 개라, 그 규모에 맞는 가벼운 컨트롤이
  따로 필요하다. 이 유닛이 그 자리를 채운다.

  주의: 단일 컨트롤 + Series 컬렉션 구조다. 계열마다 Kind 를 따로 가지므로 '막대 위에 선'
  같은 혼합 차트가 컨트롤 하나로 된다.

  주의: 좌표는 끝까지 실수(Single)로 다룬다. 중간에 정수로 반올림하면 곡선이 계단처럼
  꺾이고, 카드 크기(200px 안팎)에서는 그 오차가 그대로 눈에 보인다. }
unit Vcl.MiniChart;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl — 화면 리더·UI 자동화 }
{$ENDREGION}

type
  /// <summary>계열의 표현 방식.</summary>
  TMiniSeriesKind = (
    /// <summary>세로 막대. 여러 막대 계열은 나란히 묶이거나(기본) 쌓인다(Stacked).</summary>
    mskBar,
    /// <summary>꺾은선.</summary>
    mskLine,
    /// <summary>선 + 아래 영역 채움. Stacked 면 영역끼리 쌓인다.</summary>
    mskArea,
    /// <summary>원형. 값 하나하나가 조각이 된다(범주 축을 쓰지 않는다).</summary>
    mskPie,
    /// <summary>가운데가 빈 원형.</summary>
    mskDonut
  );

  /// <summary>범례 위치.</summary>
  TMiniLegend = (
    mclNone,
    mclTop,
    mclBottom
  );

  /// <summary>선·영역의 데이터 지점을 가로로 어디에 찍을지.</summary>
  TMiniPointAlign = (
    /// <summary>
    ///   범주 칸 <b>가운데</b>. 범주 라벨·막대와 같은 자리라 셋이 세로로 정렬된다(기본).
    /// </summary>
    mpaCenter,
    /// <summary>
    ///   플롯 <b>좌우 끝</b>까지 펼친다. 범주 라벨이 없는 스파크라인처럼 폭을 꽉 채울 때.
    /// </summary>
    mpaEdge
  );

  TMiniChart = class;

  /// <summary>
  ///   차트의 데이터 계열 하나.
  /// </summary>
  /// <remarks>
  ///   주의: 값은 <see cref="Values"/>(코드)와 <see cref="ValuesText"/>(디자이너) <b>두 경로</b>로
  ///   넣을 수 있고 저장소는 하나다. 동적 배열은 <c>.dfm</c> 로 스트리밍되지 않기 때문에,
  ///   디자이너에서 지정한 값이 저장되려면 문자열 프로퍼티가 있어야 한다.
  /// </remarks>
  TMiniSeries = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FFillAlpha: Single;
    FGradientFill: Boolean;
    FKind: TMiniSeriesKind;
    FLineWidth: Single;
    FShowMarkers: Boolean;
    FSmooth: Boolean;
    FValues: TArray<Double>;

    function  GetValuesText: string;
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetFillAlpha(AValue: Single);
    procedure SetGradientFill(AValue: Boolean);
    procedure SetKind(AValue: TMiniSeriesKind);
    procedure SetLineWidth(AValue: Single);
    procedure SetShowMarkers(AValue: Boolean);
    procedure SetSmooth(AValue: Boolean);
    procedure SetValuesText(const AValue: string);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>인덱스 위치의 값. 범위를 벗어나면 0.</summary>
    /// <param name="AIndex">값 인덱스.</param>
    /// <returns>값(없으면 0).</returns>
    function ValueAt(AIndex: Integer): Double;

    /// <summary>계열의 값들. 대입하면 차트가 다시 그려진다.</summary>
    property Values: TArray<Double> read FValues write FValues;
    /// <summary>값을 한 번에 지정한다(배열 리터럴을 그대로 넘길 수 있다).</summary>
    /// <param name="AValues">넣을 값들. 빈 배열이면 계열이 비워진다.</param>
    /// <example>
    ///   <code>
    ///   Chart.Series[0].SetValues([12, 30, 22, 41]);
    ///   </code>
    /// </example>
    procedure SetValues(const AValues: array of Double);
  published
    /// <summary>범례·툴팁에 쓰는 계열 이름.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   계열 색. <c>clNone</c>(기본)이면 내장 팔레트에서 계열 순서대로 고른다.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>영역 채움의 불투명도(0~1). 기본 0.30.</summary>
    property FillAlpha: Single read FFillAlpha write SetFillAlpha;
    /// <summary>True(기본)면 영역을 위에서 아래로 옅어지는 그라디언트로 채운다.</summary>
    property GradientFill: Boolean read FGradientFill write SetGradientFill default True;
    /// <summary>이 계열의 표현 방식.</summary>
    property Kind: TMiniSeriesKind read FKind write SetKind default mskBar;
    /// <summary>선 두께(96DPI 기준 논리값). 기본 2.</summary>
    property LineWidth: Single read FLineWidth write SetLineWidth;
    /// <summary>True 면 선/영역의 각 데이터 지점에 원형 표식을 그린다.</summary>
    property ShowMarkers: Boolean read FShowMarkers write SetShowMarkers default False;
    /// <summary>True 면 꺾은선을 곡선(Catmull-Rom)으로 부드럽게 잇는다.</summary>
    property Smooth: Boolean read FSmooth write SetSmooth default False;
    /// <summary>
    ///   값을 쉼표로 구분한 문자열(예: <c>'12, 30, 22, 41'</c>).
    ///   <see cref="Values"/> 와 같은 저장소를 쓰며, 디자이너·<c>.dfm</c> 경로다.
    /// </summary>
    property ValuesText: string read GetValuesText write SetValuesText;
  end;

  /// <summary>차트의 계열 목록.</summary>
  TMiniSeriesList = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TMiniSeries;
    procedure SetItem(AIndex: Integer; AValue: TMiniSeries);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>계열을 하나 추가한다.</summary>
    /// <returns>추가된 계열.</returns>
    function Add: TMiniSeries;
    /// <summary>종류와 값을 한 번에 지정해 계열을 추가한다.</summary>
    /// <param name="AKind">계열 종류.</param>
    /// <param name="AValues">값들.</param>
    /// <param name="ACaption">범례에 쓸 이름(생략 가능).</param>
    /// <returns>추가된 계열.</returns>
    function AddSeries(AKind: TMiniSeriesKind; const AValues: array of Double;
      const ACaption: string = ''): TMiniSeries;

    /// <summary>인덱스로 계열에 접근합니다.</summary>
    property Items[AIndex: Integer]: TMiniSeries read GetItem write SetItem; default;
  end;

  /// <summary>데이터 지점 위에 마우스가 올라가거나 클릭했을 때.</summary>
  /// <param name="ASender">차트.</param>
  /// <param name="ASeriesIndex">계열 인덱스. 가리키는 지점이 없으면 -1.</param>
  /// <param name="APointIndex">계열 안에서의 값 인덱스. 없으면 -1.</param>
  TMiniChartPointEvent = procedure(ASender: TObject;
    ASeriesIndex, APointIndex: Integer) of object;

  /// <summary>툴팁에 쓸 글자를 바꿔 넣을 때.</summary>
  /// <param name="ASender">차트.</param>
  /// <param name="ASeriesIndex">계열 인덱스.</param>
  /// <param name="APointIndex">값 인덱스.</param>
  /// <param name="AText">기본 문구가 들어 있다. 바꿔 쓰면 그대로 표시된다.</param>
  TMiniChartHintEvent = procedure(ASender: TObject;
    ASeriesIndex, APointIndex: Integer; var AText: string) of object;

  /// <summary>
  ///   한 번의 렌더에 필요한 배치 정보. Paint 와 히트 테스트가 <b>같은 값</b>을 쓰도록
  ///   한 곳에서 계산한다.
  /// </summary>
  /// <remarks>
  ///   주의: 이 레코드가 없으면 히트 테스트가 Paint 안의 계산을 눈대중으로 베끼게 되고,
  ///   한쪽만 고쳤을 때 커서 위치와 그림이 어긋난다.
  /// </remarks>
  TMiniLayout = record
    /// <summary>데이터가 그려지는 영역.</summary>
    Plot: TRect;
    /// <summary>범례 띠(없으면 빈 사각형).</summary>
    Legend: TRect;
    /// <summary>범주 라벨 띠(없으면 빈 사각형).</summary>
    CatBand: TRect;
    /// <summary>세로 축 최소·최대값.</summary>
    MinV: Double;
    MaxV: Double;
    /// <summary>범주(데이터 지점) 개수.</summary>
    Count: Integer;
    /// <summary>원형 계열의 컬렉션 인덱스. 없으면 -1.</summary>
    Circular: Integer;
    /// <summary>원형 중심과 반지름.</summary>
    CX: Single;
    CY: Single;
    Outer: Single;
    Inner: Single;
    /// <summary>막대 계열의 컬렉션 인덱스 목록(그리는 순서).</summary>
    BarSeries: TArray<Integer>;
    /// <summary>막대 사각형 [막대계열 순번][범주].</summary>
    BarRects: TArray<TArray<TRectF>>;
    /// <summary>그릴 것이 있는지.</summary>
    HasData: Boolean;
  end;

  /// <summary>
  ///   대시보드 카드에 얹는 간이 차트. 막대·선·영역·파이·도넛을 계열 단위로 섞을 수 있다.
  /// </summary>
  /// <remarks>
  ///   <para>축·격자는 최소한만 그린다 — 카드 안에서는 숫자 축보다 형태가 정보다.
  ///   본격적인 축·주석·상호작용이 필요하면 Chart 를 쓴다.</para>
  ///   <para>주의: 원형 계열(<c>mskPie</c>/<c>mskDonut</c>)은 <b>맨 앞의 하나만</b> 그린다.
  ///   범주 축을 공유하지 않아 직교 계열과 섞을 수 없기 때문이다.</para>
  ///   <code>
  ///   Chart.Categories.CommaText := 'Jan,Feb,Mar,Apr';
  ///   Chart.Series.AddSeries(mskBar,  [12, 30, 22, 41], '매출');
  ///   Chart.Series.AddSeries(mskLine, [10, 26, 25, 38], '목표');
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TMiniChart = class(TCustomControl, IAccessibleControl)
  private
    FBarRadius: Integer;
    FBarSpacing: Integer;
    FCategories: TStrings;
    FCenterText: string;
    FCenterSubText: string;
    FGroupSpacing: Integer;
    FHoverPoint: Integer;
    FHoverSeries: Integer;
    FMarkedPoint: Integer;   // 가리키는 것이 없을 때 강조해 둘 지점(-1 = 없음)
    { 지금 강조된 지점을 <b>키보드로</b> 골랐는가. 포커스를 잃을 때 지울지 여부를 이것으로 가른다 —
      마우스로 가리킨 것까지 지우면 포커스가 옮겨갔다고 강조가 사라져 버린다. }
    FKeyCursor: Boolean;
    FLegend: TMiniLegend;
    FMaxValue: Double;
    FMinValue: Double;
    FMouseX: Integer;
    FMouseY: Integer;
    FPointAlign: TMiniPointAlign;
    FRingWidth: Integer;
    FSeries: TMiniSeriesList;
    FShowCategories: Boolean;
    FShowGrid: Boolean;
    FShowTooltip: Boolean;
    FShowValues: Boolean;
    FSliceSpacing: Integer;
    FStacked: Boolean;
    FStartAngle: Integer;
    FValueFormat: string;

    FOnHintText: TMiniChartHintEvent;
    FOnPointClick: TMiniChartPointEvent;
    FOnPointHover: TMiniChartPointEvent;

    function  FocusPoint: Integer;
    function  FocusSeries: Integer;
    procedure SetMarkedPoint(AValue: Integer);
    procedure CategoriesChanged(ASender: TObject);
    function  CircularIndex: Integer;
    function  EffectiveColor(ASeries: TMiniSeries): TColor;
    function  MaxPointCount: Integer;
    /// <summary>
    ///   범주 인덱스의 가로 좌표. <b>선·영역의 데이터 지점과 범주 라벨이 이 함수 하나를
    ///   공유</b>하므로 둘은 언제나 같은 자리에 놓인다.
    /// </summary>
    /// <param name="AL">현재 배치.</param>
    /// <param name="AIndex">범주 인덱스.</param>
    /// <returns>가로 좌표(플롯 기준 절대값).</returns>
    /// <remarks>
    ///   주의: 분모가 <b>계열의 값 개수가 아니라 전체 범주 개수</b>다. 계열마다 개수가 다를 때
    ///   짧은 계열이 혼자 폭 전체에 퍼져 라벨과 어긋나던 것을 막는다.
    /// </remarks>
    function  PointX(const AL: TMiniLayout; AIndex: Integer): Single;
    /// <summary>
    ///   지점 하나의 화면 좌표. 키보드로 커서를 옮겼을 때 툴팁을 그 지점에 띄우기 위한 것이다.
    /// </summary>
    /// <remarks>
    ///   주의: 툴팁은 <c>FMouseX/FMouseY</c> 를 기준으로 뜬다 — 키보드로만 움직이면 그 값이
    ///   마지막 마우스 자리(처음에는 0,0)에 멈춰 있어 툴팁이 엉뚱한 구석에 뜬다.
    /// </remarks>
    function  PointAnchor(const AL: TMiniLayout; ASeriesIndex, APointIndex: Integer): TPoint;
    /// <summary>키보드 커서를 계열/지점 방향으로 옮긴다(마우스 호버와 <b>같은 상태</b>를 쓴다).</summary>
    procedure MoveCursor(ASeriesDelta, APointDelta: Integer);
    function  ScF(AValue: Single): Single;
    /// <summary>
    ///   값 라벨이 차지할 세로 공간(글자 높이 + 막대와의 간격). 표시하지 않으면 0.
    /// </summary>
    /// <returns>플롯 위쪽에서 비워 둘 픽셀 수.</returns>
    /// <remarks>
    ///   주의: 자동 스케일이 위에 두는 여유(8%)는 작은 카드에서 7px 남짓이라 라벨 한 줄도
    ///   못 담는다. 실제 글자 높이만큼 플롯을 내려 잡아야 잘리지 않는다.
    /// </remarks>
    function  ValueBandHeight: Integer;
    procedure SetBarRadius(AValue: Integer);
    procedure SetBarSpacing(AValue: Integer);
    procedure SetCategories(AValue: TStrings);
    procedure SetCenterSubText(const AValue: string);
    procedure SetCenterText(const AValue: string);
    procedure SetGroupSpacing(AValue: Integer);
    procedure SetLegend(AValue: TMiniLegend);
    procedure SetMaxValue(AValue: Double);
    procedure SetMinValue(AValue: Double);
    procedure SetPointAlign(AValue: TMiniPointAlign);
    procedure SetRingWidth(AValue: Integer);
    procedure SetSeries(AValue: TMiniSeriesList);
    procedure SetShowCategories(AValue: Boolean);
    procedure SetShowGrid(AValue: Boolean);
    procedure SetShowTooltip(AValue: Boolean);
    procedure SetShowValues(AValue: Boolean);
    procedure SetSliceSpacing(AValue: Integer);
    procedure SetStacked(AValue: Boolean);
    procedure SetOnPointClick(AValue: TMiniChartPointEvent);
    /// <summary><c>OnPointClick</c> 유무로 탭 스톱을 정한다(<see cref="SetOnPointClick"/> 주석 참조).</summary>
    procedure UpdateTabStop;
    procedure SetStartAngle(AValue: Integer);
    procedure SetValueFormat(const AValue: string);

    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;

    { --- 렌더 단계 --- }
    procedure PaintCartesian(const AL: TMiniLayout);
    procedure PaintCircular(const AL: TMiniLayout);
    procedure PaintLegendBand(const AL: TMiniLayout);
    procedure PaintTooltip(const AL: TMiniLayout);
    function  IsSeriesStored: Boolean;
    function  IsValueFormatStored: Boolean;
  protected
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Click; override;
    /// <summary>←→ 로 데이터 지점 사이, ↑↓ 로 계열 사이를 옮기고 Enter 로 <c>OnPointClick</c> 을 쏜다.</summary>
    /// <remarks>
    ///   주의: <c>Click</c>(마우스와 <b>같은 경로</b>)을 그대로 부른다 — 발화 조건을 두 벌 적으면
    ///   한쪽만 고치는 날이 온다.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>화살표 키를 폼에 뺏기지 않고 직접 받는다(<c>DLGC_WANTALLKEYS</c> 는 Tab 까지 삼킨다).</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary>포커스를 잃으면 <b>키보드로 고른</b> 커서를 지운다.</summary>
    procedure DoExit; override;
    /// <summary><c>.dfm</c> 로드가 끝난 뒤 탭 스톱을 한 번에 정한다.</summary>
    /// <remarks>
    ///   주의: <b>세터에서 정하면 스트리밍 순서에 값이 좌우된다.</b> <c>TabStop</c> 은 조상
    ///   (<c>TCustomControl</c>)에, <c>OnPointClick</c> 은 여기에 선언돼 있어 <c>.dfm</c> 에는
    ///   대개 <c>TabStop</c> 이 <b>먼저</b> 쓰인다 — 뒤이어 도는 <c>SetOnPointClick</c> 이
    ///   디자이너에서 지정한 값을 조용히 덮는다. 로드 중에는 계산을 미루고 여기서 한 번만
    ///   하면 프로퍼티·이벤트가 어떤 순서로 들어오든 결과가 같다.
    /// </remarks>
    procedure Loaded; override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { IAccessibleControl — 값은 그림으로만 있어서는 자동화·화면 리더가 읽을 수 없다.
      계열×값을 읽기 전용 데이터 항목으로 내보내 숫자를 그대로 읽게 한다. }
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

    /// <summary>계열을 모두 지우고 다시 그린다.</summary>
    procedure Clear;

    /// <summary>
    ///   현재 설정으로 배치를 계산한다. Paint 와 히트 테스트가 공유한다.
    /// </summary>
    /// <returns>배치 정보. 그릴 것이 없으면 <c>HasData = False</c>.</returns>
    function BuildLayout: TMiniLayout;

    /// <summary>
    ///   좌표 위에 있는 데이터 지점을 찾는다.
    /// </summary>
    /// <param name="AX">클라이언트 X.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <param name="ASeriesIndex">찾은 계열 인덱스(없으면 -1).</param>
    /// <param name="APointIndex">찾은 값 인덱스(없으면 -1).</param>
    /// <returns>찾았으면 True.</returns>
    /// <remarks>
    ///   막대는 사각형 안에 들어왔는지로, 선·영역은 <b>범주 슬롯</b>으로 판정하고
    ///   그 안에서 커서에 가장 가까운 계열을 고른다. 원형은 반지름과 각도로 판정한다.
    /// </remarks>
    function PointAt(AX, AY: Integer; out ASeriesIndex, APointIndex: Integer): Boolean;

    /// <summary>마우스가 올라가 있는 계열 인덱스(없으면 -1).</summary>
    property HoverSeries: Integer read FHoverSeries;
    /// <summary>마우스가 올라가 있는 값 인덱스(없으면 -1).</summary>
    property HoverPoint: Integer read FHoverPoint;
    /// <summary>강조해 둘 지점(첫 계열의 인덱스). -1 이면 없다.</summary>
    /// <remarks>마우스가 가리키는 지점이 있으면 그쪽이 먼저다. 「지금 보고 있는 항목」을 차트에 표시하는 데 쓴다 — 가리킨 지점과 같은 모양으로 그린다.</remarks>
    property MarkedPoint: Integer read FMarkedPoint write SetMarkedPoint;
  published
    /// <summary>막대 모서리 반경(96DPI 논리값). 기본 3.</summary>
    property BarRadius: Integer read FBarRadius write SetBarRadius default 3;
    /// <summary>한 범주 안에서 막대 사이 간격(96DPI 논리값). 기본 2.</summary>
    property BarSpacing: Integer read FBarSpacing write SetBarSpacing default 2;
    /// <summary>범주 축 라벨. 값 개수보다 적으면 없는 자리는 비워 둔다.</summary>
    property Categories: TStrings read FCategories write SetCategories;
    /// <summary>도넛 가운데에 크게 표시할 글자(예: <c>'73%'</c>). 비우면 표시하지 않는다.</summary>
    property CenterText: string read FCenterText write SetCenterText;
    /// <summary>도넛 가운데 글자 아래의 작은 설명.</summary>
    property CenterSubText: string read FCenterSubText write SetCenterSubText;
    /// <summary>범주와 범주 사이 간격(96DPI 논리값). 기본 8.</summary>
    property GroupSpacing: Integer read FGroupSpacing write SetGroupSpacing default 8;
    /// <summary>범례 위치. 기본 표시 안 함.</summary>
    property Legend: TMiniLegend read FLegend write SetLegend default mclNone;
    /// <summary>세로 축 최대값. <c>MinValue</c> 와 같으면(기본 0) 데이터에서 자동 산정한다.</summary>
    property MaxValue: Double read FMaxValue write SetMaxValue;
    /// <summary>세로 축 최소값. <c>MaxValue</c> 와 같으면(기본 0) 데이터에서 자동 산정한다.</summary>
    property MinValue: Double read FMinValue write SetMinValue;
    /// <summary>
    ///   선·영역의 데이터 지점을 가로로 어디에 찍을지. 기본은 범주 칸 가운데다.
    /// </summary>
    /// <remarks>
    ///   주의: 기본값 <c>mpaCenter</c> 에서 지점·표식·범주 라벨·막대가 모두 같은 세로선 위에 놓인다.
    ///   <c>mpaEdge</c> 는 범주 라벨도 막대도 없는 스파크라인 전용이다 — 막대와 섞으면
    ///   막대는 칸 기준, 선은 끝 기준이 되어 어긋난다.
    /// </remarks>
    property PointAlign: TMiniPointAlign read FPointAlign write SetPointAlign default mpaCenter;
    /// <summary>도넛 고리 두께(96DPI 논리값). 기본 14.</summary>
    property RingWidth: Integer read FRingWidth write SetRingWidth default 14;
    /// <summary>데이터 계열 목록.</summary>
    property Series: TMiniSeriesList read FSeries write SetSeries stored IsSeriesStored;
    /// <summary>True(기본)면 가로축에 범주 라벨을 그린다.</summary>
    property ShowCategories: Boolean read FShowCategories write SetShowCategories default True;
    /// <summary>True(기본)면 가로 격자선을 그린다.</summary>
    property ShowGrid: Boolean read FShowGrid write SetShowGrid default True;
    /// <summary>True(기본)면 가리킨 지점의 값을 툴팁으로 띄운다.</summary>
    property ShowTooltip: Boolean read FShowTooltip write SetShowTooltip default True;
    /// <summary>True 면 각 데이터 지점 위에 값을 적는다.</summary>
    property ShowValues: Boolean read FShowValues write SetShowValues default False;
    /// <summary>원형 조각 사이의 틈(96DPI 논리값). 기본 2.</summary>
    property SliceSpacing: Integer read FSliceSpacing write SetSliceSpacing default 2;
    /// <summary>
    ///   True 면 막대·영역 계열을 나란히 놓지 않고 쌓는다.
    /// </summary>
    property Stacked: Boolean read FStacked write SetStacked default False;
    /// <summary>원형의 시작 각도(도). 12시 방향이 -90. 기본 -90.</summary>
    property StartAngle: Integer read FStartAngle write SetStartAngle default -90;
    /// <summary>값 라벨·툴팁의 서식(<c>Format</c> 문자열). 기본 <c>'%.0f'</c>.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;

    /// <summary>툴팁 문구를 바꿔 넣을 기회를 준다.</summary>
    property OnHintText: TMiniChartHintEvent read FOnHintText write FOnHintText;
    /// <summary>데이터 지점을 클릭했을 때 발생한다.</summary>
    /// <remarks>
    ///   주의: 이 이벤트를 걸어야 <b>탭 스톱</b>이 된다. 걸지 않으면 키보드로 할 수 있는 일이
    ///   없으므로, Tab 이 한 번 서 봐야 방해일 뿐이다.
    /// </remarks>
    property OnPointClick: TMiniChartPointEvent read FOnPointClick write SetOnPointClick;
    /// <summary>가리키는 지점이 바뀔 때마다 발생한다(벗어나면 -1, -1).</summary>
    property OnPointHover: TMiniChartPointEvent read FOnPointHover write FOnPointHover;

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

/// <summary>
///   내장 계열 팔레트에서 순환 인덱스의 색을 얻는다.
/// </summary>
/// <param name="AIndex">계열 인덱스(음수도 허용, 길이로 순환한다).</param>
/// <returns>계열 색.</returns>
/// <remarks>
///   Chart 의 <c>COLORWAY</c> 와 같은 값이다 — 한 앱에서 두 차트를 섞어 써도
///   계열 색이 어긋나지 않게 하려는 것이다. 테마 토큰이 아닌 이유는 계열 색이
///   테마가 아니라 데이터 표현의 일부이기 때문이다(Vcl.Themes 의 chart.* 주석 참조).
/// </remarks>
function MiniChartColor(AIndex: Integer): TColor;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.Canvas,
  Vcl.Themes;
{$ENDREGION}

const
  { UIA 요소 Id 는 '계열 인덱스 * SPAN + 값 인덱스' 로 만든다. }
  CUIA_SERIES_SPAN = 10000;

  { 계열 순환 팔레트 — Chart COLORWAY 와 동일한 색(ARGB -> TColor 로 바이트 순서만 뒤집었다). }
  CMINI_COLORWAY: array[0..8] of TColor = (
    $00C67054,
    $0075CC91,
    $0058C8FA,
    $006666EE,
    $00DEC073,
    $0072A23B,
    $005284FC,
    $00B4609A,
    $00CC7CEA
  );

  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CPAD = 4;              // 플롯 영역 바깥 여백
  CCAT_HEIGHT = 16;      // 범주 라벨 줄 높이
  CLEGEND_HEIGHT = 18;   // 범례 줄 높이
  CLEGEND_DOT = 8;       // 범례 색 표식 지름
  CLEGEND_GAP = 12;      // 범례 항목 사이 간격
  CGRID_LINES = 4;       // 가로 격자선 개수
  CMARKER_R = 3;         // 데이터 지점 표식 반경
  CVALUE_GAP = 3;        // 값 라벨과 데이터 지점 사이 간격
  CTIP_PAD = 6;          // 툴팁 안쪽 여백
  CTIP_GAP = 12;         // 커서와 툴팁 사이 간격
  CTIP_RADIUS = 4;       // 툴팁 모서리 반경
  CHOVER_POP = 4;        // 가리킨 원형 조각이 밖으로 나오는 거리

  { 그라디언트 영역의 아래쪽 알파 — 완전 투명(0)으로 두면 밑동이 사라져 영역이
    아예 없는 것처럼 보인다. 옅게라도 남겨 형태를 유지한다. }
  CAREA_FADE = 0.05;

function MiniChartColor(AIndex: Integer): TColor;
begin
  var LLen := Length(CMINI_COLORWAY);
  var LIdx := AIndex mod LLen;

  if LIdx < 0 then
  begin
    Inc(LIdx, LLen);
  end;

  Result := CMINI_COLORWAY[LIdx];
end;

{$REGION 'TMiniSeries'}
constructor TMiniSeries.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
  FFillAlpha := 0.30;
  FGradientFill := True;
  FKind := mskBar;
  FLineWidth := 2;
  FShowMarkers := False;
  FSmooth := False;
end;

procedure TMiniSeries.Assign(ASource: TPersistent);
begin
  if not (ASource is TMiniSeries) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TMiniSeries(ASource);

  FCaption := LSrc.FCaption;
  FColor := LSrc.FColor;
  FFillAlpha := LSrc.FFillAlpha;
  FGradientFill := LSrc.FGradientFill;
  FKind := LSrc.FKind;
  FLineWidth := LSrc.FLineWidth;
  FShowMarkers := LSrc.FShowMarkers;
  FSmooth := LSrc.FSmooth;
  FValues := Copy(LSrc.FValues);

  Changed(False);
end;

function TMiniSeries.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('계열 %d', [Index]);
  end;
end;

function TMiniSeries.ValueAt(AIndex: Integer): Double;
begin
  if (AIndex >= 0) and (AIndex <= High(FValues)) then
  begin
    Result := FValues[AIndex];
  end
  else
  begin
    Result := 0;
  end;
end;

function TMiniSeries.GetValuesText: string;
begin
  Result := '';

  for var I := 0 to High(FValues) do
  begin
    if I > 0 then
    begin
      Result := Result + ', ';
    end;

    { 로케일 무관하게 저장한다 — .dfm 이 다른 소수점 기호를 쓰는 PC 로 옮겨가도 읽힌다. }
    Result := Result + FloatToStoredStr(FValues[I], TFormatSettings.Invariant);
  end;
end;

procedure TMiniSeries.SetValuesText(const AValue: string);
begin
  var LParts := AValue.Split([',', ';'], TStringSplitOptions.ExcludeEmpty);
  var LList: TArray<Double>;
  SetLength(LList, Length(LParts));

  var LCount := 0;
  for var LPart in LParts do
  begin
    var LNum: Double := 0;

    { 숫자가 아닌 조각은 건너뛴다 — 손으로 적다 오타가 나도 나머지는 살린다. }
    if TryStrToFloat(Trim(LPart), LNum, TFormatSettings.Invariant) or
       TryStrToFloat(Trim(LPart), LNum) then
    begin
      LList[LCount] := LNum;
      Inc(LCount);
    end;
  end;

  SetLength(LList, LCount);
  FValues := LList;
  Changed(False);
end;

procedure TMiniSeries.SetValues(const AValues: array of Double);
begin
  SetLength(FValues, Length(AValues));

  for var I := 0 to High(AValues) do
  begin
    FValues[I] := AValues[I];
  end;

  Changed(False);
end;

procedure TMiniSeries.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetFillAlpha(AValue: Single);
begin
  var LClamped := EnsureRange(AValue, 0, 1);

  if not SameValue(FFillAlpha, LClamped) then
  begin
    FFillAlpha := LClamped;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetGradientFill(AValue: Boolean);
begin
  if FGradientFill <> AValue then
  begin
    FGradientFill := AValue;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetKind(AValue: TMiniSeriesKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetLineWidth(AValue: Single);
begin
  var LClamped := EnsureRange(AValue, 0.5, 20);

  if not SameValue(FLineWidth, LClamped) then
  begin
    FLineWidth := LClamped;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetShowMarkers(AValue: Boolean);
begin
  if FShowMarkers <> AValue then
  begin
    FShowMarkers := AValue;
    Changed(False);
  end;
end;

procedure TMiniSeries.SetSmooth(AValue: Boolean);
begin
  if FSmooth <> AValue then
  begin
    FSmooth := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TMiniSeriesList'}
constructor TMiniSeriesList.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TMiniSeries);
end;

function TMiniSeriesList.Add: TMiniSeries;
begin
  Result := TMiniSeries(inherited Add);
end;

function TMiniSeriesList.AddSeries(AKind: TMiniSeriesKind;
  const AValues: array of Double; const ACaption: string): TMiniSeries;
begin
  Result := Add;

  BeginUpdate;
  try
    Result.Kind := AKind;
    Result.Caption := ACaption;
    Result.SetValues(AValues);
  finally
    EndUpdate;
  end;
end;

function TMiniSeriesList.GetItem(AIndex: Integer): TMiniSeries;
begin
  Result := TMiniSeries(inherited Items[AIndex]);
end;

procedure TMiniSeriesList.SetItem(AIndex: Integer; AValue: TMiniSeries);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TMiniSeriesList.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  if Owner is TMiniChart then
  begin
    TMiniChart(Owner).Invalidate;
  end;
end;
{$ENDREGION}

{$REGION 'TMiniChart'}
function TMiniChart.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%.0f');
end;

function TMiniChart.IsSeriesStored: Boolean;
begin
  Result := Series.Count > 0;
end;

constructor TMiniChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FBarRadius := 3;
  FBarSpacing := 2;
  FGroupSpacing := 8;
  FHoverPoint := -1;
  FHoverSeries := -1;
  FMarkedPoint := -1;
  FLegend := mclNone;
  FPointAlign := mpaCenter;
  FRingWidth := 14;
  FShowCategories := True;
  FShowGrid := True;
  FShowTooltip := True;
  FSliceSpacing := 2;
  FStartAngle := -90;
  FValueFormat := '%.0f';

  FSeries := TMiniSeriesList.Create(Self);

  var LCats := TStringList.Create;
  LCats.OnChange := CategoriesChanged;
  FCategories := LCats;

  Width := 260;
  Height := 160;
end;

destructor TMiniChart.Destroy;
begin
  FreeAndNil(FSeries);
  FreeAndNil(FCategories);

  inherited Destroy;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  주의: 차트는 값이 그림 안에만 있어서 자동화·화면 리더에는 빈 사각형으로 보인다.
  계열×값을 읽기 전용 데이터 항목으로 내보내 숫자를 그대로 읽게 한다.
  Id = 계열 인덱스 * CUIA_SERIES_SPAN + 값 인덱스. Row=계열, Col=값. }

function TMiniChart.UIARole: TUIARole;
begin
  { 값을 격자로 읽을 수 있으니 데이터 표로 보고한다(그림으로 보고하면 읽을 것이 없다). }
  Result := urDataGrid;
end;

function TMiniChart.UIAName: string;
begin
  Result := Hint;

  if Result = '' then
  begin
    Result := FCenterText;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TMiniChart.UIAValue: string;
begin
  { 도넛 가운데 글자가 있으면 그것이 이 카드의 요약값이다. }
  Result := FCenterText;
end;

function TMiniChart.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TMiniChart.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TMiniChart.FocusPoint: Integer;
begin
  Result := FHoverPoint;
  if Result < 0 then
  begin
    Result := FMarkedPoint;
  end;
end;

function TMiniChart.FocusSeries: Integer;
begin
  Result := FHoverSeries;
  if (FHoverPoint < 0) and (FMarkedPoint >= 0) then
  begin
    Result := 0;
  end;
end;

procedure TMiniChart.SetMarkedPoint(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FMarkedPoint <> AValue then
  begin
    FMarkedPoint := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.UIAInvoke;
begin
  { 차트 자체는 Invoke 대상이 아니다. }
end;

function TMiniChart.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TMiniChart.UIAToggle;
begin
  { 토글 없음. }
end;

function TMiniChart.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TMiniChart.UIASetValue(const AValue: string);
begin
  { 값 쓰기 미지원 — 차트는 읽기 전용이다. }
end;

function TMiniChart.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TMiniChart.UIASelectSelf;
begin
  { 선택 항목이 아니다. }
end;

function TMiniChart.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TMiniChart.UIARangeSetValue(const AValue: Double);
begin
  { RangeValue 미지원. }
end;

function TMiniChart.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TMiniChart.UIAExpandSelf(const AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

function TMiniChart.UIACanSelectMultiple: Boolean;
begin
  Result := False;
end;

function TMiniChart.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 프로바이더가 메인 스레드에서 부른다 — 값 복사 스냅샷을 돌려준다. }
  Result := nil;

  if FSeries.Count = 0 then
  begin
    Exit;
  end;

  { 컨트롤 전체 사각형 — 개별 지점의 정확한 사각형은 계열 종류마다 달라
    여기서는 카드 전체를 준다(값을 읽는 것이 목적이고 클릭 대상이 아니다). }
  var LTopLeft := ClientToScreen(Point(0, 0));
  var LBotRight := ClientToScreen(Point(Width, Height));
  var LRect := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

  LList := TList<TUIAElement>.Create;
  try
    for var S := 0 to FSeries.Count - 1 do
    begin
      var LSer := FSeries[S];

      for var P := 0 to High(LSer.Values) do
      begin
        var LE := Default(TUIAElement);
        LE.Id := S * CUIA_SERIES_SPAN + P;
        LE.Role := urDataItem;

        { 이름은 툴팁과 같은 규칙 — '범주 계열'. }
        LE.Name := '';

        if P < FCategories.Count then
        begin
          LE.Name := FCategories[P];
        end;

        if LSer.Caption <> '' then
        begin
          if LE.Name <> '' then
          begin
            LE.Name := LE.Name + ' ';
          end;

          LE.Name := LE.Name + LSer.Caption;
        end;

        if LE.Name = '' then
        begin
          LE.Name := Format('%d-%d', [S, P]);
        end;

        LE.Value := Format(FValueFormat, [LSer.Values[P]]);
        LE.Bounds := LRect;
        LE.Patterns := [upValue];
        LE.Row := S;
        LE.Col := P;
        LE.Level := -1;
        LE.ParentId := -1;
        LE.Editable := False;
        LE.Enabled := Enabled;
        LList.Add(LE);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TMiniChart.UIAElementInvoke(const AId: Integer);
begin
  { 데이터 항목은 읽기 전용 — Invoke 없음. }
end;

procedure TMiniChart.UIAElementSelect(const AId: Integer);
begin
  { 선택 없음. }
end;

procedure TMiniChart.UIAElementToggle(const AId: Integer);
begin
  { 토글 없음. }
end;

procedure TMiniChart.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

procedure TMiniChart.Clear;
begin
  FHoverPoint := -1;
  FHoverSeries := -1;
  FSeries.Clear;
  Invalidate;
end;

procedure TMiniChart.CategoriesChanged(ASender: TObject);
begin
  Invalidate;
end;

function TMiniChart.ScF(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96;
end;

function TMiniChart.CircularIndex: Integer;
begin
  Result := -1;

  for var I := 0 to FSeries.Count - 1 do
  begin
    if FSeries[I].Kind in [mskPie, mskDonut] then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TMiniChart.EffectiveColor(ASeries: TMiniSeries): TColor;
begin
  if ASeries.Color <> clNone then
  begin
    Result := ASeries.Color;
  end
  else
  begin
    Result := MiniChartColor(ASeries.Index);
  end;
end;

function TMiniChart.MaxPointCount: Integer;
begin
  Result := 0;

  for var I := 0 to FSeries.Count - 1 do
  begin
    if Length(FSeries[I].Values) > Result then
    begin
      Result := Length(FSeries[I].Values);
    end;
  end;
end;

function TMiniChart.ValueBandHeight: Integer;
begin
  Result := 0;

  if not FShowValues then
  begin
    Exit;
  end;

  var LH := 0;

  if Assigned(D2D) then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    LH := D2D.TextHeight('0');
  end;

  { 첫 배치 계산은 D2D 가 아직 없을 수 있다 — 글꼴 크기(pt)로 어림한다. }
  if LH <= 0 then
  begin
    LH := MulDiv(Max(Font.Size, 8), CurrentPPI, 72) + Sc(2);
  end;

  Result := LH + Sc(CVALUE_GAP);
end;

function TMiniChart.PointX(const AL: TMiniLayout; AIndex: Integer): Single;
begin
  if AL.Count <= 0 then
  begin
    Result := AL.Plot.Left;
    Exit;
  end;

  if (FPointAlign = mpaEdge) and (AL.Count > 1) then
  begin
    Result := AL.Plot.Left + AL.Plot.Width * AIndex / (AL.Count - 1);
    Exit;
  end;

  { 범주 칸 가운데 — 라벨·막대와 같은 자리다. }
  Result := AL.Plot.Left + AL.Plot.Width * (AIndex + 0.5) / AL.Count;
end;

function TMiniChart.BuildLayout: TMiniLayout;
begin
  Result := Default(TMiniLayout);
  Result.Circular := -1;

  var LPad := Sc(CPAD);
  Result.Plot := Rect(LPad, LPad, Width - LPad, Height - LPad);
  Result.Legend := TRect.Empty;
  Result.CatBand := TRect.Empty;

  if FSeries.Count = 0 then
  begin
    Exit;
  end;

  { --- 범례 띠 --- }
  if FLegend <> mclNone then
  begin
    var LH := Sc(CLEGEND_HEIGHT);

    if FLegend = mclTop then
    begin
      Result.Legend := Rect(Result.Plot.Left, Result.Plot.Top, Result.Plot.Right,
        Result.Plot.Top + LH);
      Result.Plot.Top := Result.Legend.Bottom;
    end
    else
    begin
      Result.Legend := Rect(Result.Plot.Left, Result.Plot.Bottom - LH, Result.Plot.Right,
        Result.Plot.Bottom);
      Result.Plot.Bottom := Result.Legend.Top;
    end;
  end;

  Result.Circular := CircularIndex;

  { --- 원형 --- }
  if Result.Circular >= 0 then
  begin
    var LSize := Min(Result.Plot.Width, Result.Plot.Height);
    if LSize <= 0 then
    begin
      Exit;
    end;

    Result.CX := (Result.Plot.Left + Result.Plot.Right) / 2;
    Result.CY := (Result.Plot.Top + Result.Plot.Bottom) / 2;
    Result.Outer := LSize / 2 - Sc(CHOVER_POP);

    if FSeries[Result.Circular].Kind = mskDonut then
    begin
      Result.Inner := Max(0, Result.Outer - Sc(FRingWidth));
    end;

    Result.Count := Length(FSeries[Result.Circular].Values);
    Result.HasData := (Result.Count > 0) and (Result.Outer > 0);
    Exit;
  end;

  { --- 직교 --- }
  Result.Count := MaxPointCount;
  if Result.Count = 0 then
  begin
    Exit;
  end;

  if FShowCategories and (FCategories.Count > 0) then
  begin
    var LCatH := Sc(CCAT_HEIGHT);
    Result.CatBand := Rect(Result.Plot.Left, Result.Plot.Bottom - LCatH,
      Result.Plot.Right, Result.Plot.Bottom);
    Result.Plot.Bottom := Result.CatBand.Top;
  end;

  { 주의: 값 라벨은 막대·지점 '위'에 그린다. 그 높이만큼 플롯을 내려 잡지 않으면
    가장 높은 막대의 라벨이 컨트롤 밖으로 나가 잘린다. }
  Inc(Result.Plot.Top, ValueBandHeight);

  if Result.Plot.Height <= 0 then
  begin
    Exit;
  end;

  { --- 값 범위 --- }
  Result.MinV := FMinValue;
  Result.MaxV := FMaxValue;

  if SameValue(Result.MinV, Result.MaxV) then
  begin
    var LMin: Double := 0;
    var LMax: Double := 0;
    var LFirst := True;

    for var I := 0 to FSeries.Count - 1 do
    begin
      for var LV in FSeries[I].Values do
      begin
        if LFirst then
        begin
          LMin := LV;
          LMax := LV;
          LFirst := False;
        end
        else
        begin
          LMin := Min(LMin, LV);
          LMax := Max(LMax, LV);
        end;
      end;
    end;

    { 쌓기에서는 합계가 위쪽 한계다. 막대와 영역은 각각 따로 쌓인다. }
    if FStacked then
    begin
      for var P := 0 to Result.Count - 1 do
      begin
        var LBarSum: Double := 0;
        var LAreaSum: Double := 0;

        for var I := 0 to FSeries.Count - 1 do
        begin
          case FSeries[I].Kind of
            mskBar:  LBarSum := LBarSum + FSeries[I].ValueAt(P);
            mskArea: LAreaSum := LAreaSum + FSeries[I].ValueAt(P);
          end;
        end;

        LMax := Max(LMax, Max(LBarSum, LAreaSum));
      end;
    end;

    { 막대·영역은 0 을 바닥으로 읽는 것이 자연스럽다. }
    LMin := Min(LMin, 0);

    if SameValue(LMin, LMax) then
    begin
      LMax := LMin + 1;
    end;

    { 위쪽에 약간의 숨통 — 최고점이 천장에 붙으면 잘린 것처럼 보인다. }
    Result.MinV := LMin;
    Result.MaxV := LMax + (LMax - LMin) * 0.08;
  end;

  if SameValue(Result.MinV, Result.MaxV) then
  begin
    Result.MaxV := Result.MinV + 1;
  end;

  { --- 막대 사각형 --- }
  for var I := 0 to FSeries.Count - 1 do
  begin
    if FSeries[I].Kind = mskBar then
    begin
      Result.BarSeries := Result.BarSeries + [I];
    end;
  end;

  if Length(Result.BarSeries) > 0 then
  begin
    var LRange := Result.MaxV - Result.MinV;
    var LSlot := Result.Plot.Width / Result.Count;
    var LGap := Sc(FGroupSpacing);
    var LInnerGap := Sc(FBarSpacing);

    var LSlots := Length(Result.BarSeries);
    if FStacked then
    begin
      LSlots := 1;
    end;

    var LBarW := (LSlot - LGap - LInnerGap * (LSlots - 1)) / LSlots;
    if LBarW < 1 then
    begin
      LBarW := 1;
    end;

    var LStackTop: TArray<Double>;
    SetLength(LStackTop, Result.Count);

    SetLength(Result.BarRects, Length(Result.BarSeries));

    for var B := 0 to High(Result.BarSeries) do
    begin
      var LSer := FSeries[Result.BarSeries[B]];
      SetLength(Result.BarRects[B], Result.Count);

      for var P := 0 to Result.Count - 1 do
      begin
        if P > High(LSer.Values) then
        begin
          Result.BarRects[B][P] := TRectF.Empty;
          Continue;
        end;

        var LSlotLeft := Result.Plot.Left + LSlot * P + LGap / 2;

        var LX0: Single;
        if FStacked then
        begin
          LX0 := LSlotLeft;
        end
        else
        begin
          LX0 := LSlotLeft + (LBarW + LInnerGap) * B;
        end;

        var LBase: Double;
        var LTopVal: Double;

        if FStacked then
        begin
          LBase := LStackTop[P];
          LTopVal := LBase + LSer.Values[P];
          LStackTop[P] := LTopVal;
        end
        else
        begin
          LBase := Max(Result.MinV, 0);
          LTopVal := LSer.Values[P];
        end;

        var LYTop := Result.Plot.Bottom - (LTopVal - Result.MinV) / LRange * Result.Plot.Height;
        var LYBase := Result.Plot.Bottom - (LBase - Result.MinV) / LRange * Result.Plot.Height;

        if LYTop > LYBase then
        begin
          var LSwap := LYTop;
          LYTop := LYBase;
          LYBase := LSwap;
        end;

        Result.BarRects[B][P] := RectF(LX0, LYTop, LX0 + LBarW, LYBase);
      end;
    end;
  end;

  Result.HasData := True;
end;

function TMiniChart.PointAt(AX, AY: Integer; out ASeriesIndex, APointIndex: Integer): Boolean;
begin
  ASeriesIndex := -1;
  APointIndex := -1;
  Result := False;

  var LL := BuildLayout;
  if not LL.HasData then
  begin
    Exit;
  end;

  { --- 원형: 반지름 + 각도 --- }
  if LL.Circular >= 0 then
  begin
    var LSer := FSeries[LL.Circular];
    var LDX := AX - LL.CX;
    var LDY := AY - LL.CY;
    var LDist := Sqrt(LDX * LDX + LDY * LDY);

    if (LDist > LL.Outer) or (LDist < LL.Inner) then
    begin
      Exit;
    end;

    var LTotal: Double := 0;
    for var LV in LSer.Values do
    begin
      if LV > 0 then
      begin
        LTotal := LTotal + LV;
      end;
    end;

    if LTotal <= 0 then
    begin
      Exit;
    end;

    { 커서 각도를 시작 각도 기준 0~360 으로 정규화한다. }
    var LAng := RadToDeg(ArcTan2(LDY, LDX)) - FStartAngle;
    while LAng < 0 do
    begin
      LAng := LAng + 360;
    end;

    while LAng >= 360 do
    begin
      LAng := LAng - 360;
    end;

    var LAcc: Double := 0;
    for var I := 0 to High(LSer.Values) do
    begin
      if LSer.Values[I] <= 0 then
      begin
        Continue;
      end;

      var LSweep := LSer.Values[I] / LTotal * 360;
      if (LAng >= LAcc) and (LAng < LAcc + LSweep) then
      begin
        ASeriesIndex := LL.Circular;
        APointIndex := I;
        Result := True;
        Exit;
      end;

      LAcc := LAcc + LSweep;
    end;

    Exit;
  end;

  { --- 직교 --- }
  if not PtInRect(LL.Plot, Point(AX, AY)) then
  begin
    Exit;
  end;

  { 막대는 사각형으로 정확히 잡는다. }
  for var B := 0 to High(LL.BarRects) do
  begin
    for var P := 0 to High(LL.BarRects[B]) do
    begin
      { System.Types': Winapi.Windows' POINTF (a record) hides it }
      if LL.BarRects[B][P].Contains(System.Types.PointF(AX, AY)) then
      begin
        ASeriesIndex := LL.BarSeries[B];
        APointIndex := P;
        Result := True;
        Exit;
      end;
    end;
  end;

  { 나머지는 범주 단위로 — 선 위를 정확히 짚기는 어렵다.
    주의: 가로 배치 기준(PointAlign)에 맞춰 판정해야 커서와 강조가 어긋나지 않는다. }
  var LIdx: Integer;

  if (FPointAlign = mpaEdge) and (LL.Count > 1) then
  begin
    { 끝 맞춤은 지점이 경계에 있으므로 가장 가까운 지점을 고른다. }
    LIdx := Round((AX - LL.Plot.Left) / LL.Plot.Width * (LL.Count - 1));
  end
  else
  begin
    LIdx := Trunc((AX - LL.Plot.Left) / (LL.Plot.Width / LL.Count));
  end;

  LIdx := EnsureRange(LIdx, 0, LL.Count - 1);

  { 선·영역 계열 중 커서에 세로로 가장 가까운 것을 고른다. }
  var LRange := LL.MaxV - LL.MinV;
  var LBest := -1;
  var LBestDist: Double := 0;

  for var I := 0 to FSeries.Count - 1 do
  begin
    var LSer := FSeries[I];
    if not (LSer.Kind in [mskLine, mskArea]) or (LIdx > High(LSer.Values)) then
    begin
      Continue;
    end;

    var LY := LL.Plot.Bottom - (LSer.Values[LIdx] - LL.MinV) / LRange * LL.Plot.Height;
    var LD := Abs(LY - AY);

    if (LBest < 0) or (LD < LBestDist) then
    begin
      LBest := I;
      LBestDist := LD;
    end;
  end;

  if LBest < 0 then
  begin
    Exit;
  end;

  ASeriesIndex := LBest;
  APointIndex := LIdx;
  Result := True;
end;

function TMiniChart.PointAnchor(const AL: TMiniLayout;
  ASeriesIndex, APointIndex: Integer): TPoint;
begin
  Result := AL.Plot.CenterPoint;

  if (ASeriesIndex < 0) or (ASeriesIndex >= FSeries.Count) or (APointIndex < 0) then
  begin
    Exit;
  end;

  { 원형은 조각의 각도를 다시 걷어야 자리가 나온다 — 그 값이 필요한 곳은 툴팁뿐이라
    가운데로 둔다(툴팁은 어차피 컨트롤 안으로 접힌다). }
  if AL.Circular >= 0 then
  begin
    Result := Point(Round(AL.CX), Round(AL.CY - AL.Outer));

    Exit;
  end;

  { 막대는 그린 사각형의 윗변 가운데가 곧 그 지점이다. }
  for var B := 0 to High(AL.BarSeries) do
  begin
    if (AL.BarSeries[B] = ASeriesIndex) and (APointIndex <= High(AL.BarRects[B])) then
    begin
      var LR := AL.BarRects[B][APointIndex];
      Result := Point(Round((LR.Left + LR.Right) / 2), Round(LR.Top));

      Exit;
    end;
  end;

  var LRange := AL.MaxV - AL.MinV;
  if LRange <= 0 then
  begin
    Exit;
  end;

  Result := Point(Round(PointX(AL, APointIndex)),
    Round(AL.Plot.Bottom - (FSeries[ASeriesIndex].ValueAt(APointIndex) - AL.MinV) / LRange * AL.Plot.Height));
end;

procedure TMiniChart.MoveCursor(ASeriesDelta, APointDelta: Integer);
begin
  var LL := BuildLayout;
  if not LL.HasData or (FSeries.Count = 0) then
  begin
    Exit;
  end;

  var LSeries := FHoverSeries;
  var LPoint := FHoverPoint;

  { 처음 누르면 <b>움직이지 않고</b> 첫 지점에 선다 — 커서가 없는데 방향부터 적용하면
    어디서 출발했는지 알 수 없다. }
  if (LSeries < 0) or (LPoint < 0) then
  begin
    LSeries := 0;
    LPoint := 0;

    { 원형 계열은 맨 앞의 하나만 그려지므로 커서도 거기에 선다. }
    if LL.Circular >= 0 then
    begin
      LSeries := LL.Circular;
    end;
  end
  else
  begin
    { 원형은 계열이 하나뿐이라 ↑↓ 로 옮길 곳이 없다 — 조각(지점)만 움직인다. }
    if LL.Circular < 0 then
    begin
      LSeries := EnsureRange(LSeries + ASeriesDelta, 0, FSeries.Count - 1);
    end;

    LPoint := LPoint + APointDelta;
  end;

  { 값이 없는 자리로는 가지 않는다 — 계열마다 값 개수가 다르면 짧은 쪽 끝에서 멈춘다. }
  var LMax := LL.Count - 1;
  if Length(FSeries[LSeries].Values) > 0 then
  begin
    LMax := Min(LMax, High(FSeries[LSeries].Values));
  end;

  if LMax < 0 then
  begin
    Exit;
  end;

  LPoint := EnsureRange(LPoint, 0, LMax);

  FKeyCursor := True;

  if (LSeries = FHoverSeries) and (LPoint = FHoverPoint) then
  begin
    Exit;
  end;

  FHoverSeries := LSeries;
  FHoverPoint := LPoint;

  { 툴팁이 커서를 따라오게 한다 — 마우스가 있었다면 있었을 자리. }
  var LAnchor := PointAnchor(LL, LSeries, LPoint);
  FMouseX := LAnchor.X;
  FMouseY := LAnchor.Y;

  Invalidate;

  if Assigned(FOnPointHover) then
  begin
    FOnPointHover(Self, FHoverSeries, FHoverPoint);
  end;
end;

function TMiniChart.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TMiniChart.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled then
  begin
    Exit;
  end;

  case AKey of
    VK_LEFT:
      begin
        MoveCursor(0, -1);
        AKey := 0;
      end;

    VK_RIGHT:
      begin
        MoveCursor(0, 1);
        AKey := 0;
      end;

    VK_UP:
      begin
        MoveCursor(-1, 0);
        AKey := 0;
      end;

    VK_DOWN:
      begin
        MoveCursor(1, 0);
        AKey := 0;
      end;

    VK_RETURN:
      begin
        Click;   { 마우스와 같은 경로 — Click 이 OnPointClick 을 쏜다 }
        AKey := 0;
      end;
  end;
end;

procedure TMiniChart.DoExit;
begin
  { 마우스로 가리킨 강조는 그대로 둔다 — 포커스가 옮겨갔다고 커서 밑의 지점이 흐려지면
    화면이 이유 없이 달라진 것으로 보인다. }
  if FKeyCursor then
  begin
    FKeyCursor := False;
    FHoverSeries := -1;
    FHoverPoint := -1;
    Invalidate;

    if Assigned(FOnPointHover) then
    begin
      FOnPointHover(Self, -1, -1);
    end;
  end;

  inherited;
end;

procedure TMiniChart.UpdateTabStop;
begin
  { 주의: 핸들러가 없으면 키보드로 할 수 있는 일이 없다 — 그런 자리에 Tab 이 서면 방해다. }
  TabStop := Assigned(FOnPointClick);
end;

procedure TMiniChart.Loaded;
begin
  inherited;

  UpdateTabStop;
end;

procedure TMiniChart.SetOnPointClick(AValue: TMiniChartPointEvent);
begin
  FOnPointClick := AValue;

  { 로드 중에는 미룬다 — Loaded 가 마지막에 한 번 정한다(그쪽 주석 참조). }
  if not (csLoading in ComponentState) then
  begin
    UpdateTabStop;
  end;
end;

procedure TMiniChart.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseMove(AShift, AX, AY);

  { 마우스가 움직이면 그쪽이 커서를 가져간다. }
  FKeyCursor := False;
  FMouseX := AX;
  FMouseY := AY;

  var LSeries := -1;
  var LPoint := -1;
  PointAt(AX, AY, LSeries, LPoint);

  if (LSeries = FHoverSeries) and (LPoint = FHoverPoint) then
  begin
    { 같은 지점 안에서 움직이는 중 — 툴팁만 커서를 따라가면 된다. }
    if FShowTooltip and (FHoverPoint >= 0) then
    begin
      Invalidate;
    end;

    Exit;
  end;

  FHoverSeries := LSeries;
  FHoverPoint := LPoint;
  Invalidate;

  if Assigned(FOnPointHover) then
  begin
    FOnPointHover(Self, FHoverSeries, FHoverPoint);
  end;
end;

procedure TMiniChart.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if (FHoverSeries < 0) and (FHoverPoint < 0) then
  begin
    Exit;
  end;

  FKeyCursor := False;
  FHoverSeries := -1;
  FHoverPoint := -1;
  Invalidate;

  if Assigned(FOnPointHover) then
  begin
    FOnPointHover(Self, -1, -1);
  end;
end;

procedure TMiniChart.Click;
begin
  inherited Click;

  if Assigned(FOnPointClick) and (FHoverSeries >= 0) and (FHoverPoint >= 0) then
  begin
    FOnPointClick(Self, FHoverSeries, FHoverPoint);
  end;
end;

procedure TMiniChart.SetBarRadius(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FBarRadius <> LClamped then
  begin
    FBarRadius := LClamped;
    Invalidate;
  end;
end;

procedure TMiniChart.SetBarSpacing(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FBarSpacing <> LClamped then
  begin
    FBarSpacing := LClamped;
    Invalidate;
  end;
end;

procedure TMiniChart.SetCategories(AValue: TStrings);
begin
  FCategories.Assign(AValue);
end;

procedure TMiniChart.SetCenterSubText(const AValue: string);
begin
  if FCenterSubText <> AValue then
  begin
    FCenterSubText := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetCenterText(const AValue: string);
begin
  if FCenterText <> AValue then
  begin
    FCenterText := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetGroupSpacing(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FGroupSpacing <> LClamped then
  begin
    FGroupSpacing := LClamped;
    Invalidate;
  end;
end;

procedure TMiniChart.SetLegend(AValue: TMiniLegend);
begin
  if FLegend <> AValue then
  begin
    FLegend := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetMaxValue(AValue: Double);
begin
  if not SameValue(FMaxValue, AValue) then
  begin
    FMaxValue := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetMinValue(AValue: Double);
begin
  if not SameValue(FMinValue, AValue) then
  begin
    FMinValue := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetPointAlign(AValue: TMiniPointAlign);
begin
  if FPointAlign <> AValue then
  begin
    FPointAlign := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetRingWidth(AValue: Integer);
begin
  var LClamped := Max(1, AValue);

  if FRingWidth <> LClamped then
  begin
    FRingWidth := LClamped;
    Invalidate;
  end;
end;

procedure TMiniChart.SetSeries(AValue: TMiniSeriesList);
begin
  FSeries.Assign(AValue);
end;

procedure TMiniChart.SetShowCategories(AValue: Boolean);
begin
  if FShowCategories <> AValue then
  begin
    FShowCategories := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetShowGrid(AValue: Boolean);
begin
  if FShowGrid <> AValue then
  begin
    FShowGrid := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetShowTooltip(AValue: Boolean);
begin
  if FShowTooltip <> AValue then
  begin
    FShowTooltip := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetShowValues(AValue: Boolean);
begin
  if FShowValues <> AValue then
  begin
    FShowValues := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetSliceSpacing(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FSliceSpacing <> LClamped then
  begin
    FSliceSpacing := LClamped;
    Invalidate;
  end;
end;

procedure TMiniChart.SetStacked(AValue: Boolean);
begin
  if FStacked <> AValue then
  begin
    FStacked := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetStartAngle(AValue: Integer);
begin
  if FStartAngle <> AValue then
  begin
    FStartAngle := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;

procedure TMiniChart.PaintCircular(const AL: TMiniLayout);
begin
  var LSer := FSeries[AL.Circular];

  var LTotal: Double := 0;
  for var LV in LSer.Values do
  begin
    if LV > 0 then
    begin
      LTotal := LTotal + LV;
    end;
  end;

  if LTotal <= 0 then
  begin
    Exit;
  end;

  var LGapDeg: Double := 0;
  if (FSliceSpacing > 0) and (Length(LSer.Values) > 1) then
  begin
    { 틈을 '픽셀'로 받아 각도로 바꾼다 — 반지름이 달라도 눈에 보이는 틈이 일정하다. }
    LGapDeg := RadToDeg(Sc(FSliceSpacing) / AL.Outer);
  end;

  var LAngle: Double := FStartAngle;

  for var I := 0 to High(LSer.Values) do
  begin
    if LSer.Values[I] <= 0 then
    begin
      Continue;
    end;

    var LSweep := LSer.Values[I] / LTotal * 360;
    var LDraw := LSweep - LGapDeg;

    if LDraw > 0.1 then
    begin
      var LCX := AL.CX;
      var LCY := AL.CY;

      { 가리킨 조각은 바깥으로 살짝 밀어 낸다 — 어느 조각인지 한눈에 보인다. }
      if (FocusSeries = AL.Circular) and (FocusPoint = I) then
      begin
        var LMid := DegToRad(LAngle + LDraw / 2);
        LCX := LCX + Sc(CHOVER_POP) * Cos(LMid);
        LCY := LCY + Sc(CHOVER_POP) * Sin(LMid);
      end;

      { 파이는 안쪽 반지름이 0 이라 PathArcBand 가 그대로 부채꼴을 만든다. }
      D2D.BeginPath;
      D2D.PathArcBand(LCX, LCY, AL.Outer, AL.Inner,
        DegToRad(LAngle), DegToRad(LDraw));

      var LColor := MiniChartColor(I);
      if LSer.Color <> clNone then
      begin
        LColor := LSer.Color;
      end;

      D2D.FillPath(ToArgb(LColor, 1.0));
    end;

    LAngle := LAngle + LSweep;
  end;

  { 도넛 가운데 글자 }
  if (LSer.Kind = mskDonut) and (FCenterText <> '') then
  begin
    var LBigSize := Max(9, Round(AL.Inner * 0.42 * 96 / CurrentPPI));
    D2D.SetFont(Font.Name, LBigSize, True);
    var LSz := D2D.MeasureText(FCenterText);

    var LTextY := AL.CY - LSz.cy / 2;
    if FCenterSubText <> '' then
    begin
      LTextY := AL.CY - LSz.cy * 0.72;
    end;

    D2D.DrawText(FCenterText, Round(AL.CX - LSz.cx / 2), Round(LTextY), Theme('text'));

    if FCenterSubText <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      var LSub := D2D.MeasureText(FCenterSubText);
      D2D.DrawText(FCenterSubText, Round(AL.CX - LSub.cx / 2),
        Round(LTextY + LSz.cy), Theme('chart.label'));
    end;
  end;
end;

procedure TMiniChart.PaintCartesian(const AL: TMiniLayout);
begin
  var LRange := AL.MaxV - AL.MinV;
  var LLabelColor := Theme('chart.label');

  { --- 격자 --- }
  if FShowGrid then
  begin
    var LGridColor := Theme('chart.grid');

    for var G := 0 to CGRID_LINES do
    begin
      var LY := AL.Plot.Bottom - Round(AL.Plot.Height * G / CGRID_LINES);
      D2D.DrawHLine(AL.Plot.Left, AL.Plot.Right, LY, LGridColor, 1.0, 1.0);
    end;
  end;

  { --- 막대 --- }
  for var B := 0 to High(AL.BarRects) do
  begin
    var LSerIdx := AL.BarSeries[B];
    var LSer := FSeries[LSerIdx];
    var LColor := EffectiveColor(LSer);

    for var P := 0 to High(AL.BarRects[B]) do
    begin
      var LR := AL.BarRects[B][P];
      if LR.IsEmpty and (LR.Height = 0) then
      begin
        Continue;
      end;

      var LRect := Rect(Round(LR.Left), Round(LR.Top), Round(LR.Right), Round(LR.Bottom));
      if LRect.Height < 1 then
      begin
        LRect.Top := LRect.Bottom - 1;
      end;

      { 가리킨 막대만 진하게 — 나머지를 흐리면 카드가 어두워 보인다. }
      var LAlpha: Single := 1.0;
      if (FocusPoint >= 0) and (FocusPoint <> P) then
      begin
        LAlpha := 0.45;
      end;

      if FBarRadius > 0 then
      begin
        D2D.FillRoundRect(LRect, Sc(FBarRadius), LColor, LAlpha);
      end
      else
      begin
        D2D.FillRect(LRect, LColor, LAlpha);
      end;

      if FShowValues then
      begin
        D2D.SetFont(Font.Name, Font.Size);
        var LTxt := Format(FValueFormat, [LSer.ValueAt(P)]);
        var LTs := D2D.MeasureText(LTxt);
        D2D.DrawText(LTxt,
          LRect.CenterPoint.X - Round(LTs.cx / 2),
          LRect.Top - Round(LTs.cy) - Sc(CVALUE_GAP),
          LLabelColor);
      end;
    end;
  end;

  { --- 영역 · 선 (0회차 채움, 1회차 선) --- }
  var LAreaStack: TArray<Double>;
  SetLength(LAreaStack, AL.Count);

  for var LPass := 0 to 1 do
  begin
    { 누적 영역은 아래에서 위로 쌓이므로 회차마다 누적치를 되감는다. }
    for var I := 0 to High(LAreaStack) do
    begin
      LAreaStack[I] := 0;
    end;

    for var I := 0 to FSeries.Count - 1 do
    begin
      var LSer := FSeries[I];

      if not (LSer.Kind in [mskLine, mskArea]) then
      begin
        Continue;
      end;

      var LN := Length(LSer.Values);
      if LN = 0 then
      begin
        Continue;
      end;

      var LStacked := FStacked and (LSer.Kind = mskArea);

      { 윗선 좌표 — 누적이면 이전 계열 위에 얹는다. }
      var LTop: TArray<TPointF>;
      var LBase: TArray<TPointF>;
      SetLength(LTop, LN);
      SetLength(LBase, LN);

      for var P := 0 to LN - 1 do
      begin
        { 주의: 가로 자리는 범주 라벨과 같은 함수에서 얻는다 — 표식이 라벨 위에 정확히 선다. }
        var LX := PointX(AL, P);

        var LBaseVal: Double := 0;
        if LStacked then
        begin
          LBaseVal := LAreaStack[P];
        end;

        var LTopVal := LBaseVal + LSer.Values[P];

        LBase[P] := System.Types.PointF(LX,
          AL.Plot.Bottom - (LBaseVal - AL.MinV) / LRange * AL.Plot.Height);
        LTop[P] := System.Types.PointF(LX,
          AL.Plot.Bottom - (LTopVal - AL.MinV) / LRange * AL.Plot.Height);

        if LStacked then
        begin
          LAreaStack[P] := LTopVal;
        end;
      end;

      var LColor := EffectiveColor(LSer);

      if LPass = 0 then
      begin
        if LSer.Kind <> mskArea then
        begin
          Continue;
        end;

        { 윗선을 따라가고, 바닥(또는 아래 계열의 윗선)을 거꾸로 되짚어 닫는다. }
        D2D.BeginPath;
        D2D.PathPolyline(LTop, LSer.Smooth);

        for var P := LN - 1 downto 0 do
        begin
          D2D.LineTo(LBase[P].X, LBase[P].Y);
        end;

        D2D.ClosePath;

        if LSer.GradientFill then
        begin
          D2D.FillPathGradient(
            ToArgb(LColor, LSer.FillAlpha),
            ToArgb(LColor, LSer.FillAlpha * CAREA_FADE),
            RectF(AL.Plot.Left, AL.Plot.Top, AL.Plot.Right, AL.Plot.Bottom),
            True);
        end
        else
        begin
          D2D.FillPath(ToArgb(LColor, LSer.FillAlpha));
        end;

        Continue;
      end;

      { --- 선 --- }
      D2D.BeginPath;
      D2D.PathPolyline(LTop, LSer.Smooth);
      D2D.StrokePath(ToArgb(LColor, 1.0), ScF(LSer.LineWidth));

      if LSer.ShowMarkers then
      begin
        for var P := 0 to LN - 1 do
        begin
          D2D.FillCircle(LTop[P].X, LTop[P].Y, ScF(CMARKER_R), ToArgb(LColor, 1.0));
        end;
      end;

      { 가리킨 지점은 표식을 키워 표시한다. }
      if (FocusSeries = I) and (FocusPoint >= 0) and (FocusPoint < LN) then
      begin
        D2D.FillCircle(LTop[FocusPoint].X, LTop[FocusPoint].Y,
          ScF(CMARKER_R + 2), ToArgb(Theme('bg'), 1.0));
        D2D.FillCircle(LTop[FocusPoint].X, LTop[FocusPoint].Y,
          ScF(CMARKER_R + 1), ToArgb(LColor, 1.0));
      end;

      if FShowValues then
      begin
        D2D.SetFont(Font.Name, Font.Size);

        for var P := 0 to LN - 1 do
        begin
          var LTxt := Format(FValueFormat, [LSer.Values[P]]);
          var LTs := D2D.MeasureText(LTxt);
          D2D.DrawText(LTxt,
            Round(LTop[P].X - LTs.cx / 2),
            Round(LTop[P].Y - LTs.cy) - Sc(CVALUE_GAP),
            LLabelColor);
        end;
      end;
    end;
  end;

  { --- 범주 라벨 --- }
  if not AL.CatBand.IsEmpty then
  begin
    D2D.SetFont(Font.Name, Font.Size);

    for var P := 0 to AL.Count - 1 do
    begin
      if P >= FCategories.Count then
      begin
        Break;
      end;

      var LTxt := FCategories[P];
      var LTs := D2D.MeasureText(LTxt);
      var LCenter := PointX(AL, P);

      var LColor := LLabelColor;
      if FocusPoint = P then
      begin
        LColor := Theme('text');
      end;

      D2D.DrawText(LTxt, Round(LCenter - LTs.cx / 2),
        AL.CatBand.Top + Round((AL.CatBand.Height - LTs.cy) / 2), LColor);
    end;
  end;
end;

procedure TMiniChart.PaintLegendBand(const AL: TMiniLayout);
begin
  if AL.Legend.IsEmpty then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LDot := Sc(CLEGEND_DOT);
  var LGapX := Sc(CLEGEND_GAP);
  var LTotalW := 0;

  for var I := 0 to FSeries.Count - 1 do
  begin
    if FSeries[I].Caption = '' then
    begin
      Continue;
    end;

    Inc(LTotalW, LDot + Sc(4) + Round(D2D.MeasureText(FSeries[I].Caption).cx) + LGapX);
  end;

  if LTotalW <= 0 then
  begin
    Exit;
  end;

  Dec(LTotalW, LGapX);

  var LX := AL.Legend.Left + (AL.Legend.Width - LTotalW) div 2;
  var LMidY := (AL.Legend.Top + AL.Legend.Bottom) div 2;

  for var I := 0 to FSeries.Count - 1 do
  begin
    var LSer := FSeries[I];
    if LSer.Caption = '' then
    begin
      Continue;
    end;

    D2D.FillCircle(LX + LDot div 2, LMidY, LDot div 2, EffectiveColor(LSer));
    Inc(LX, LDot + Sc(4));

    var LTs := D2D.MeasureText(LSer.Caption);
    D2D.DrawText(LSer.Caption, LX, LMidY - Round(LTs.cy / 2), Theme('chart.legend.fg'));
    Inc(LX, Round(LTs.cx) + LGapX);
  end;
end;

procedure TMiniChart.PaintTooltip(const AL: TMiniLayout);
begin
  if not FShowTooltip or (FocusSeries < 0) or (FocusPoint < 0) then
  begin
    Exit;
  end;

  if FocusSeries > FSeries.Count - 1 then
  begin
    Exit;
  end;

  var LSer := FSeries[FocusSeries];

  { 기본 문구: '범주 · 계열: 값' — 없는 조각은 빼고 붙인다. }
  var LText := '';

  if (AL.Circular < 0) and (FocusPoint < FCategories.Count) then
  begin
    LText := FCategories[FocusPoint] + '  ';
  end;

  if LSer.Caption <> '' then
  begin
    LText := LText + LSer.Caption + ': ';
  end;

  LText := LText + Format(FValueFormat, [LSer.ValueAt(FocusPoint)]);

  if Assigned(FOnHintText) then
  begin
    FOnHintText(Self, FocusSeries, FocusPoint, LText);
  end;

  if LText = '' then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  var LTs := D2D.MeasureText(LText);
  var LPad := Sc(CTIP_PAD);
  var LW := Round(LTs.cx) + LPad * 2;
  var LH := Round(LTs.cy) + LPad;

  { 커서 위에 띄우되 컨트롤 밖으로 나가지 않게 접는다. }
  var LX := FMouseX - LW div 2;
  var LY := FMouseY - LH - Sc(CTIP_GAP);

  if LY < 0 then
  begin
    LY := FMouseY + Sc(CTIP_GAP);
  end;

  LX := EnsureRange(LX, 0, Max(0, Width - LW));
  LY := EnsureRange(LY, 0, Max(0, Height - LH));

  var LRect := Rect(LX, LY, LX + LW, LY + LH);

  D2D.FillRoundRect(LRect, Sc(CTIP_RADIUS), Theme('tooltip.bg'));
  D2D.DrawRoundRectOutline(LRect, Sc(CTIP_RADIUS), Theme('tooltip.border'));
  D2D.DrawText(LText, LRect.Left + LPad, LRect.Top + LPad div 2, Theme('tooltip.fg'));
end;

function TMiniChart.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TMiniChart.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 바탕을 직접 칠한다 — 창 렌더타깃은 칠하지 않은 자리를 투명으로 내보내 <b>검게</b> 보인다(DC 로 그리던 때는
    VCL 이 먼저 지운 흰 바탕이 남아 드러나지 않았다). 앱이 Color 를 바꿨으면 그 색, 아니면 테마 바탕이다. }
  var LBg := PlainColor;
  if (LBg = clWindow) or (LBg = clDefault) or (LBg = clNone) then
  begin
    LBg := Theme('bg');
  end;

  D2D.Clear(BackgroundColor(LBg));

  var LL := BuildLayout;

  if LL.HasData then
  begin
    if LL.Circular >= 0 then
    begin
      PaintCircular(LL);
    end
    else
    begin
      PaintCartesian(LL);
    end;
  end;

  PaintLegendBand(LL);
  PaintTooltip(LL);

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;
{$ENDREGION}

end.
