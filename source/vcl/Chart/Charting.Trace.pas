/// <summary>트레이스 모델 — Plotly trace 의 델파이 표현 (Phase 1 최소: scatter 계열 공통 필드).
/// 결측치는 NaN 으로 표현하며 렌더러가 건너뛴다 (connectgaps=False 기본).</summary>
unit Charting.Trace;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  Charting.Types,
  Charting.GeoJson;
{$ENDREGION}

type
  /// <summary>표시 모드 — Plotly scatter 의 mode 부분집합.</summary>
  TChartTraceMode = (
    cptmLines,
    cptmMarkers,
    cptmLinesMarkers
  );

  /// <summary>막대/면 방향 — 세로(값=Y) 또는 가로(값=X).</summary>
  TChartOrientation = (
    cpoVertical,
    cpoHorizontal
  );

  /// <summary>트레이스의 수평축 선택 — 하단(기본) 또는 상단.</summary>
  TChartHAxis = (
    chaBottom,
    chaTop
  );

  /// <summary>트레이스의 수직축 선택 — 좌측(기본) 또는 우측.</summary>
  TChartVAxis = (
    cvaLeft,
    cvaRight
  );

  /// <summary>funnel 정렬 — ECharts sort. 값 큰 것이 위(넓게)=내림차순 기본.</summary>
  TChartFunnelSort = (
    cpfsDescending,
    cpfsAscending,
    cpfsNone
  );

  /// <summary>funnel 가로 정렬 — 사다리꼴을 박스 내 어디에 붙일지. ECharts funnelAlign.</summary>
  TChartFunnelAlign = (
    cpfaCenter,
    cpfaLeft,
    cpfaRight
  );

  /// <summary>파이 로즈(나이팅게일) 모드 — 조각 각도는 균등, 반지름을 값에 매핑.</summary>
  TChartRoseType = (
    crtNone,       // 일반 파이(각도=값 비례, 반지름 균일)
    crtRadius,     // 반지름 ∝ 값
    crtArea        // 반지름 ∝ sqrt(값) (면적 비례 느낌)
  );

  /// <summary>픽토그램 막대 심볼 — bar 를 반복 심볼로 채운다. pbsNone 이면 일반 막대.</summary>
  TChartPictorialSymbol = (
    pbsNone,
    pbsCircle,
    pbsDiamond,
    pbsTriangle,
    pbsRoundRect
  );

  /// <summary>X 구간 색 밴드 — [XMin, XMax] 도메인 구간을 Color 로 채운다.
  /// ECharts visualMap(piecewise, dimension:0)의 pieces 에 대응.</summary>
  TChartXBand = record
    XMin: Double;
    XMax: Double;
    Color: TChartColor;
  end;

  /// <summary>마커 심볼 도형(ECharts symbol). none=심볼 없음.</summary>
  TChartSymbolShape = (
    cpssCircle,
    cpssRect,
    cpssRoundRect,
    cpssTriangle,
    cpssDiamond,
    cpssPin,
    cpssArrow,
    cpssNone
  );

  /// <summary>선 파선 스타일(ECharts lineStyle.type).</summary>
  TChartLineDash = (
    cpldSolid,
    cpldDashed,
    cpldDotted
  );

  /// <summary>계단식 라인(ECharts step) — none/시작/중간/끝에서 값 변화.</summary>
  TChartStepMode = (
    cpsmNone,
    cpsmStart,
    cpsmMiddle,
    cpsmEnd
  );

  /// <summary>마커 스타일 (trace 소유).</summary>
  TChartMarkerStyle = class
  private
    FBorderColor: TChartColor;
    FBorderWidth: Double;
    FColor: TChartColor;
    FColorArray: TArray<TChartColor>;
    FShape: TChartSymbolShape;
    FSize: Double;
    FSizeArray: TArray<Double>;
  public
    constructor Create;

    /// <summary>마커 기본 색. ColorArray 가 설정되면 그쪽이 우선한다.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>포인트별 마커 색. 설정 시 visualMap — Color 보다 우선.</summary>
    property ColorArray: TArray<TChartColor> read FColorArray write FColorArray;
    /// <summary>마커 지름(px) — SizeArray 가 없을 때의 단일 크기.</summary>
    property Size: Double read FSize write FSize;
    /// <summary>포인트별 마커 지름(px). 설정 시 bubble — Size 보다 우선.</summary>
    property SizeArray: TArray<Double> read FSizeArray write FSizeArray;
    /// <summary>심볼 도형(circle 기본). ECharts symbol.</summary>
    property Shape: TChartSymbolShape read FShape write FShape;
    /// <summary>마커 테두리 색(ECharts itemStyle.borderColor).</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>마커 테두리 두께(px, 0=없음).</summary>
    property BorderWidth: Double read FBorderWidth write FBorderWidth;
  end;

  /// <summary>선 스타일 (trace 소유).</summary>
  TChartLineStyle = class
  private
    FColor: TChartColor;
    FColor2: TChartColor;
    FDash: TChartLineDash;
    FGradient: Boolean;
    FGradientHorizontal: Boolean;
    FWidth: Double;
  public
    constructor Create;

    /// <summary>파선 스타일(solid 기본). ECharts lineStyle.type.</summary>
    property Dash: TChartLineDash read FDash write FDash;

    /// <summary>선 색. Gradient=True 이면 그라디언트 시작 색.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>그라디언트 끝 색 (Gradient=True 일 때). Color=시작, Color2=끝.</summary>
    property Color2: TChartColor read FColor2 write FColor2;
    /// <summary>True 면 선을 Color→Color2 선형 그라디언트로 그린다(ECharts lineStyle.color LinearGradient).</summary>
    property Gradient: Boolean read FGradient write FGradient;
    /// <summary>그라디언트 방향 — True=가로(x축), False=세로(y축, 기본).</summary>
    property GradientHorizontal: Boolean read FGradientHorizontal write FGradientHorizontal;
    /// <summary>선 두께(px).</summary>
    property Width: Double read FWidth write FWidth;
  end;

  /// <summary>채움 스타일 (trace 소유) — bar/area 등이 사용.</summary>
  TChartFillStyle = class
  private
    FColor: TChartColor;
    FGradient: Boolean;
    FColor2: TChartColor;
  public
    constructor Create;

    /// <summary>채움 색. Gradient=True 이면 그라디언트 상단 색.</summary>
    property Color: TChartColor read FColor write FColor;
    /// <summary>True 면 Color(상단)→Color2(하단) 세로 선형 그라디언트로 채움.</summary>
    property Gradient: Boolean read FGradient write FGradient;
    /// <summary>그라디언트 하단 색 (Gradient=True 일 때).</summary>
    property Color2: TChartColor read FColor2 write FColor2;
  end;

  /// <summary>gauge 색 구간 정지점 — [이전 Stop..Stop] 분율 구간을 Color 로 그린다.
  /// ECharts axisLine.lineStyle.color 항목 [fraction, color].</summary>
  TChartGaugeSegment = record
    /// <summary>이 구간의 끝 분율 0..1(누적).</summary>
    Stop: Double;
    /// <summary>구간 색.</summary>
    Color: TChartColor;
  end;

  /// <summary>gauge(계기) 스타일·설정 — 'gauge' 트레이스가 지연 소유. ECharts gauge series 필드 대응.
  /// 각도는 도(°), ECharts 관례(0°=3시, 반시계 양수). 값은 StartAngle→EndAngle 로 매핑.</summary>
  TChartGaugeStyle = class
  private
    FAxisWidth: Double;
    FCenterX01: Double;
    FCenterY01: Double;
    FDetailFormatter: string;
    FDetailOffX: Double;
    FDetailOffY: Double;
    FEndAngleDeg: Double;
    FHasItemColor: Boolean;
    FItemColor: TChartColor;
    FItemDetailOffX: TArray<Double>;
    FItemDetailOffY: TArray<Double>;
    FItemTitleOffX: TArray<Double>;
    FItemTitleOffY: TArray<Double>;
    FMax: Double;
    FMin: Double;
    FNames: TArray<string>;
    FProgressWidth: Double;
    FRadius01: Double;
    FRoundCap: Boolean;
    FSegments: TArray<TChartGaugeSegment>;
    FShowAxisLabel: Boolean;
    FShowAxisTick: Boolean;
    FShowDetail: Boolean;
    FShowPointer: Boolean;
    FShowProgress: Boolean;
    FShowSplitLine: Boolean;
    FShowTitle: Boolean;
    FSplitNumber: Integer;
    FStartAngleDeg: Double;
    FTickSplitNumber: Integer;
    FTitleOffX: Double;
    FTitleOffY: Double;
    FValues: TArray<Double>;
  public
    constructor Create;

    /// <summary>축선/색구간 호 두께(px, 0=자동=반지름 비례).</summary>
    property AxisWidth: Double read FAxisWidth write FAxisWidth;
    /// <summary>중심 X(plot rect 정규화 0..1, 기본 0.5). ECharts center[0].</summary>
    property CenterX01: Double read FCenterX01 write FCenterX01;
    /// <summary>중심 Y(plot rect 정규화 0..1, 기본 0.5). ECharts center[1].</summary>
    property CenterY01: Double read FCenterY01 write FCenterY01;
    /// <summary>중앙 값 텍스트 서식 — '{value}' 를 값으로 치환. ECharts detail.formatter.</summary>
    property DetailFormatter: string read FDetailFormatter write FDetailFormatter;
    /// <summary>detail(값) 위치 X 오프셋 — 반지름 대비 분율(중심 기준, +우). ECharts detail.offsetCenter[0].</summary>
    property DetailOffX: Double read FDetailOffX write FDetailOffX;
    /// <summary>detail(값) 위치 Y 오프셋 — 반지름 대비 분율(중심 기준, +아래). ECharts detail.offsetCenter[1].</summary>
    property DetailOffY: Double read FDetailOffY write FDetailOffY;
    /// <summary>끝각(도, 기본 -45=우하단). ECharts endAngle.</summary>
    property EndAngleDeg: Double read FEndAngleDeg write FEndAngleDeg;
    /// <summary>ItemColor 지정 여부(itemStyle.color). False 면 자동(구간색/테마).</summary>
    property HasItemColor: Boolean read FHasItemColor write FHasItemColor;
    /// <summary>progress/pointer 색(itemStyle.color). HasItemColor=True 일 때만.</summary>
    property ItemColor: TChartColor read FItemColor write FItemColor;
    /// <summary>항목별 detail X 오프셋(반지름 분율). Values 와 짝. 비면 DetailOffX/다중분산. ECharts data[i].detail.offsetCenter[0].</summary>
    property ItemDetailOffX: TArray<Double> read FItemDetailOffX write FItemDetailOffX;
    /// <summary>항목별 detail Y 오프셋(반지름 분율). ECharts data[i].detail.offsetCenter[1].</summary>
    property ItemDetailOffY: TArray<Double> read FItemDetailOffY write FItemDetailOffY;
    /// <summary>항목별 title X 오프셋(반지름 분율). ECharts data[i].title.offsetCenter[0].</summary>
    property ItemTitleOffX: TArray<Double> read FItemTitleOffX write FItemTitleOffX;
    /// <summary>항목별 title Y 오프셋(반지름 분율). ECharts data[i].title.offsetCenter[1].</summary>
    property ItemTitleOffY: TArray<Double> read FItemTitleOffY write FItemTitleOffY;
    /// <summary>축 최댓값(기본 100). ECharts max.</summary>
    property Max: Double read FMax write FMax;
    /// <summary>축 최솟값(기본 0). ECharts min.</summary>
    property Min: Double read FMin write FMin;
    /// <summary>데이터 항목별 이름(제목). Values 와 짝. ECharts data[i].name.</summary>
    property Names: TArray<string> read FNames write FNames;
    /// <summary>progress 아크 두께(px, 0=자동=축선 두께). ECharts progress.width.</summary>
    property ProgressWidth: Double read FProgressWidth write FProgressWidth;
    /// <summary>반지름 — min(w,h)/2 대비 비율(기본 0.75). ECharts radius.</summary>
    property Radius01: Double read FRadius01 write FRadius01;
    /// <summary>progress/축선 끝을 둥글게. ECharts roundCap.</summary>
    property RoundCap: Boolean read FRoundCap write FRoundCap;
    /// <summary>색 구간 정지점(누적 분율+색). 비면 단색 배경 호. ECharts axisLine.lineStyle.color.</summary>
    property Segments: TArray<TChartGaugeSegment> read FSegments write FSegments;
    /// <summary>축 숫자 라벨 표시(기본 True). ECharts axisLabel.show.</summary>
    property ShowAxisLabel: Boolean read FShowAxisLabel write FShowAxisLabel;
    /// <summary>보조 눈금(틱) 표시(기본 True). ECharts axisTick.show.</summary>
    property ShowAxisTick: Boolean read FShowAxisTick write FShowAxisTick;
    /// <summary>중앙 값(detail) 표시(기본 True). ECharts detail.show.</summary>
    property ShowDetail: Boolean read FShowDetail write FShowDetail;
    /// <summary>바늘(pointer) 표시(기본 True). ECharts pointer.show.</summary>
    property ShowPointer: Boolean read FShowPointer write FShowPointer;
    /// <summary>progress 값 아크 표시(기본 False). ECharts progress.show.</summary>
    property ShowProgress: Boolean read FShowProgress write FShowProgress;
    /// <summary>주 눈금 스플릿라인 표시(기본 True). ECharts splitLine.show.</summary>
    property ShowSplitLine: Boolean read FShowSplitLine write FShowSplitLine;
    /// <summary>항목 이름(title) 표시(기본 True). ECharts title.show.</summary>
    property ShowTitle: Boolean read FShowTitle write FShowTitle;
    /// <summary>주 눈금 분할 수(기본 10). ECharts splitNumber.</summary>
    property SplitNumber: Integer read FSplitNumber write FSplitNumber;
    /// <summary>시작각(도, 기본 225=좌상단). ECharts startAngle.</summary>
    property StartAngleDeg: Double read FStartAngleDeg write FStartAngleDeg;
    /// <summary>주 눈금 사이 보조 눈금 수(기본 5). ECharts axisTick.splitNumber.</summary>
    property TickSplitNumber: Integer read FTickSplitNumber write FTickSplitNumber;
    /// <summary>title(이름) 위치 X 오프셋 — 반지름 대비 분율. ECharts title.offsetCenter[0].</summary>
    property TitleOffX: Double read FTitleOffX write FTitleOffX;
    /// <summary>title(이름) 위치 Y 오프셋 — 반지름 대비 분율(+아래). ECharts title.offsetCenter[1].</summary>
    property TitleOffY: Double read FTitleOffY write FTitleOffY;
    /// <summary>데이터 항목별 값. 다중 게이지. ECharts data[i].value.</summary>
    property Values: TArray<Double> read FValues write FValues;
  end;

  /// <summary>pie(파이/도넛/로즈) 스타일 — 'pie' 트레이스가 지연 소유. ECharts pie series 필드 대응.
  /// 각도는 도(°), ECharts 관례(startAngle 90=12시, 시계방향).</summary>
  TChartPieStyle = class
  private
    FBorderColor: TChartColor;
    FBorderRadius: Double;
    FBorderWidth: Double;
    FCenterX01: Double;
    FCenterY01: Double;
    FLabelFontSize: Single;
    FLabelInside: Boolean;
    FPadAngleDeg: Double;
    FRadiusInner: Double;
    FRadiusOuter: Double;
    FRoseType: TChartRoseType;
    FShowLabels: Boolean;
    FStartAngleDeg: Double;
    FSweepDeg: Double;
  public
    constructor Create;

    /// <summary>슬라이스 테두리 색. ECharts itemStyle.borderColor.</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>슬라이스 모서리 반경(px). ECharts itemStyle.borderRadius.</summary>
    property BorderRadius: Double read FBorderRadius write FBorderRadius;
    /// <summary>슬라이스 테두리 두께(px). ECharts itemStyle.borderWidth.</summary>
    property BorderWidth: Double read FBorderWidth write FBorderWidth;
    /// <summary>중심 X 위치(plot rect 정규화 0..1, 기본 0.5). ECharts center[0].</summary>
    property CenterX01: Double read FCenterX01 write FCenterX01;
    /// <summary>중심 Y 위치(plot rect 정규화 0..1, 기본 0.5). ECharts center[1].</summary>
    property CenterY01: Double read FCenterY01 write FCenterY01;
    /// <summary>라벨 글꼴 크기(기본 9). 줄 간격과 인입선의 자리도 따라가고, 바깥 라벨이 plot 밖으로 나가면 비율로 준
    ///   외경을 그만큼 줄인다.</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>라벨을 슬라이스 안쪽에 표시(인입선 없이). ECharts label.position='inner'/'center'.</summary>
    property LabelInside: Boolean read FLabelInside write FLabelInside;
    /// <summary>슬라이스 간 간격(도). ECharts padAngle. 각 슬라이스를 이만큼 좁혀 흰 틈.</summary>
    property PadAngleDeg: Double read FPadAngleDeg write FPadAngleDeg;
    /// <summary>내경 — ≤1 이면 (min/2) 비율, >1 이면 px. 0=꽉 찬 pie. ECharts radius[0].</summary>
    property RadiusInner: Double read FRadiusInner write FRadiusInner;
    /// <summary>외경 — ≤1 이면 (min/2) 비율(기본 0.75), >1 이면 px. ECharts radius[1].</summary>
    property RadiusOuter: Double read FRadiusOuter write FRadiusOuter;
    /// <summary>로즈(나이팅게일) 모드 — crtNone(기본)/crtRadius/crtArea.</summary>
    property RoseType: TChartRoseType read FRoseType write FRoseType;
    /// <summary>슬라이스 라벨(인입선+이름%) 표시 여부(기본 True). ECharts label.show.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>시작각(도, ECharts startAngle 기본 90=12시). 시계방향.</summary>
    property StartAngleDeg: Double read FStartAngleDeg write FStartAngleDeg;
    /// <summary>총 스윕 각(도, 기본 360=전체). half-donut 등은 startAngle-endAngle. 음수=반대방향.</summary>
    property SweepDeg: Double read FSweepDeg write FSweepDeg;
  end;

  /// <summary>treemap 스타일 — 'treemap' 트레이스가 지연 소유.</summary>
  TChartTreemapStyle = class
  private
    FLabelFontSize: Single;
  public
    constructor Create;

    /// <summary>타일 이름의 글꼴 크기(기본 11). 타일에 들어가지 않는 이름은 적지 않는다.</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
  end;

  /// <summary>funnel(깔때기) 배치·정렬 — 'funnel' 트레이스가 지연 소유. ECharts funnel series 필드 대응.</summary>
  TChartFunnelStyle = class
  private
    FAlign: TChartFunnelAlign;
    FHeight01: Double;
    FLeft01: Double;
    FSort: TChartFunnelSort;
    FTop01: Double;
    FWidth01: Double;
  public
    constructor Create;

    /// <summary>가로 정렬 — 중앙(기본)/좌/우. ECharts funnelAlign.</summary>
    property Align: TChartFunnelAlign read FAlign write FAlign;
    /// <summary>박스 높이(plot 정규화 0..1, 기본 1). ECharts height.</summary>
    property Height01: Double read FHeight01 write FHeight01;
    /// <summary>박스 좌측 위치(plot 정규화 0..1). ECharts left. 0=미지정→중앙 자동배치.</summary>
    property Left01: Double read FLeft01 write FLeft01;
    /// <summary>세그먼트 정렬 — 내림차순(기본)/오름차순/원본순. ECharts sort.</summary>
    property Sort: TChartFunnelSort read FSort write FSort;
    /// <summary>박스 상단 위치(plot 정규화 0..1). ECharts top.</summary>
    property Top01: Double read FTop01 write FTop01;
    /// <summary>박스 너비(plot 정규화 0..1). ECharts width. ≤0=자동(전체폭 85% 중앙).</summary>
    property Width01: Double read FWidth01 write FWidth01;
  end;

  /// <summary>custom series 사양(JS 소스·데이터·좌표 설정) — 'custom' 트레이스가 지연 소유.
  /// 문자열 기본값은 빈값(설정 없음) — 별도 생성자 불필요.</summary>
  TChartCustomSpec = class
  private
    FCalendarCfg: string;
    FCoordSys: string;
    FDataExpr: string;
    FDataJson: string;
    FEncode: string;
    FPolarCfg: string;
    FPreambleJS: string;
    FRenderItemJS: string;
    FVisualMap: string;
  public
    /// <summary>calendar 좌표 설정 JSON({year,orient}). CoordSys='calendar' 일 때 api.coord(날짜문자열)이
    /// 셀 중심 픽셀을, params.coordSys.cellWidth/cellHeight 가 셀 크기를 반환한다.</summary>
    property CalendarCfg: string read FCalendarCfg write FCalendarCfg;
    /// <summary>좌표계 — 'polar' 면 api.coord 가 극좌표([x,y,r,angle]), 'calendar' 면 날짜→셀 반환. 빈값=cartesian.</summary>
    property CoordSys: string read FCoordSys write FCoordSys;
    /// <summary>data 의 JS 표현식(preamble 변수명/리터럴). 엔진이 평가해 DATA 로 사용.</summary>
    property DataExpr: string read FDataExpr write FDataExpr;
    /// <summary>data 배열의 JSON 원본 — renderItem 실행에 주입.</summary>
    property DataJson: string read FDataJson write FDataJson;
    /// <summary>encode JSON — params.encode 로 주입(비면 기본 {x:[0],y:[1..]}).</summary>
    property Encode: string read FEncode write FEncode;
    /// <summary>polar 좌표 설정 JSON({sa:startAngle°,cw:시계방향,amin,amax,rmin,rmax}).
    /// dim0=반지름·dim1=각도(ECharts 규약). 비거나 max=-1 이면 데이터에서 자동.</summary>
    property PolarCfg: string read FPolarCfg write FPolarCfg;
    /// <summary>renderItem 앞에 top-level 로 eval 되는 헬퍼/데이터 생성 JS.</summary>
    property PreambleJS: string read FPreambleJS write FPreambleJS;
    /// <summary>renderItem 함수 소스(JS). 비면 custom 렌더 안 함.</summary>
    property RenderItemJS: string read FRenderItemJS write FRenderItemJS;
    /// <summary>visualMap 설정 JSON({min,max,dim,colors:[..]}) — api.visual('color') 가
    /// datum 의 dim 값을 colors 그라디언트로 매핑. 비면 고정색.</summary>
    property VisualMap: string read FVisualMap write FVisualMap;
  end;

  /// <summary>금융(OHLC 계열) 데이터 — candlestick/ohlc/equivolume/renko/kagi/pnf 가 지연 소유.
  /// gantt 는 High 를 종료 시각으로 재활용(값 저장소 계약).</summary>
  TChartFinanceData = class
  private
    FBoxSize: Double;
    FClose: TArray<Double>;
    FHigh: TArray<Double>;
    FLow: TArray<Double>;
    FOpen: TArray<Double>;
    FVolume: TArray<Double>;
  public
    /// <summary>금융 변환(renko/kagi/pnf)의 박스/반전 크기. 0 이면 자동(범위 기반).</summary>
    property BoxSize: Double read FBoxSize write FBoxSize;
    /// <summary>종가 배열 — candlestick/ohlc 몸통·틱과 상승/하락 판정에 사용.</summary>
    property Close: TArray<Double> read FClose write FClose;
    /// <summary>고가 배열 — 심지/세로선 상단. gantt 는 종료 시각으로 재활용.</summary>
    property High: TArray<Double> read FHigh write FHigh;
    /// <summary>저가 배열 — 심지/세로선 하단.</summary>
    property Low: TArray<Double> read FLow write FLow;
    /// <summary>시가 배열 — candlestick/ohlc 몸통·틱에 사용.</summary>
    property Open: TArray<Double> read FOpen write FOpen;
    /// <summary>거래량 — equivolume 의 막대 폭, 기타 금융차트에서 사용.</summary>
    property Volume: TArray<Double> read FVolume write FVolume;
  end;

  /// <summary>지도(geo) 데이터 — map/geosvg 트레이스가 지연 소유. Shapes 는 이 객체가 소유·해제.</summary>
  TChartGeoData = class
  private
    FLines: TArray<Double>;
    FPtLat: TArray<Double>;
    FPtLon: TArray<Double>;
    FPtVal: TArray<Double>;
    FShapes: TChartGeoShapes;
    FSvgData: string;
  public
    destructor Destroy; override;

    /// <summary>map 위 오버레이 선분 — 평탄 [lon1,lat1,lon2,lat2,...] (4개=1선).</summary>
    property Lines: TArray<Double> read FLines write FLines;
    /// <summary>map 위 오버레이 산점 — 위도(lat).</summary>
    property PtLat: TArray<Double> read FPtLat write FPtLat;
    /// <summary>map 위 오버레이 산점 — 경도(lon). 지도와 동일 투영으로 마커 렌더.</summary>
    property PtLon: TArray<Double> read FPtLon write FPtLon;
    /// <summary>map 위 오버레이 산점 — 값(색/크기용, 옵션).</summary>
    property PtVal: TArray<Double> read FPtVal write FPtVal;
    /// <summary>map 트레이스의 지오메트리(파싱된 GeoJSON). 이 객체가 소유·해제.</summary>
    property Shapes: TChartGeoShapes read FShapes write FShapes;
    /// <summary>geosvg 트레이스의 SVG XML — ThorVG 로 plot 영역에 rasterize.</summary>
    property SvgData: string read FSvgData write FSvgData;
  end;

  /// <summary>극좌표 막대(polarbar) 설정 — 어댑터가 전 시리즈 정렬용으로 설정, 지연 소유.</summary>
  TChartPolarSpec = class
  private
    FPrimary: Boolean;
    FRMax: Double;
  public
    /// <summary>True 면 이 트레이스가 극좌표 축 장식(둘레 카테고리 라벨·반경 눈금·격자링)을 렌더.
    /// 극좌표 시리즈 중 하나만 True.</summary>
    property Primary: Boolean read FPrimary write FPrimary;
    /// <summary>공유 반경 최대값. 0 이면 트레이스 자체 Y 최대 사용. 여러 극좌표 시리즈가
    /// 같은 스케일을 쓰도록 어댑터가 설정.</summary>
    property RMax: Double read FRMax write FRMax;
  end;

  /// <summary>막대 값 라벨의 자리(ECharts label.position). Outside 는 값이 자란 쪽 바깥이다.</summary>
  TChartBarLabelPos = (
    blpInside,
    blpInsideTop,
    blpInsideBottom,
    blpInsideLeft,
    blpInsideRight,
    blpTop,
    blpBottom,
    blpLeft,
    blpRight,
    blpOutside
  );

  /// <summary>막대(bar) 확장 스타일 — 배경 트랙·픽토그램. 'bar' 트레이스가 지연 소유.</summary>
  TChartBarStyle = class
  private
    FBackgroundColor: TChartColor;
    FLabelColor: TChartColor;
    FLabelFontSize: Single;
    FLabelFormat: string;
    FLabelMask: string;
    FLabelPosition: TChartBarLabelPos;
    FLabelValues: TArray<Double>;
    FPictorialSymbol: TChartPictorialSymbol;
    FShowBackground: Boolean;
    FShowLabels: Boolean;
    FStackGroup: string;
    FWidthRatio: Double;
  public
    constructor Create;

    /// <summary>배경 트랙 색(ShowBackground=True 일 때). ECharts backgroundStyle.color.</summary>
    property BackgroundColor: TChartColor read FBackgroundColor write FBackgroundColor;
    /// <summary>픽토그램 심볼 — pbsNone(기본,일반막대)/원·다이아·삼각·둥근사각. 세로 막대에서 반복 채움.</summary>
    property PictorialSymbol: TChartPictorialSymbol read FPictorialSymbol write FPictorialSymbol;
    /// <summary>막대 뒤에 축 전체 높이(가로 막대는 전체 너비) 배경 트랙을 칠한다. ECharts showBackground.</summary>
    property ShowBackground: Boolean read FShowBackground write FShowBackground;
    /// <summary>막대마다 값을 적는다(기본 False). ECharts label.show.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>값 라벨의 자리. 기본은 막대 안 가운데.</summary>
    property LabelPosition: TChartBarLabelPos read FLabelPosition write FLabelPosition;
    /// <summary>값 라벨의 글 — {a}=트레이스 이름, {b}=범주 이름, {c}=값. 비면 값만 적는다. ECharts label.formatter.</summary>
    property LabelFormat: string read FLabelFormat write FLabelFormat;
    /// <summary>값의 숫자 모양(FormatFloat 마스크, 예 '#,##0'). 비면 있는 그대로.</summary>
    property LabelMask: string read FLabelMask write FLabelMask;
    /// <summary>값 라벨 색. 0(기본)이면 안쪽 글은 막대 색과 대비되게, 바깥 글은 레이아웃의 라벨 색.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>값 라벨 글꼴 크기(기본 9).</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>적을 값이 막대 길이와 다를 때의 값. 비면 막대의 값이고, NaN 인 막대에는 적지 않는다.</summary>
    property LabelValues: TArray<Double> read FLabelValues write FLabelValues;
    /// <summary>쌓은 막대(Base)의 묶음 이름. 이름이 같은 막대끼리 한 자리를 쓰고, 다른 묶음·쌓지 않은 막대와는 나란히
    ///   선다. 비면(기본) Base 있는 막대는 범주 폭 전체를 쓴다. ECharts stack.</summary>
    property StackGroup: string read FStackGroup write FStackGroup;
    /// <summary>막대가 범주 폭에서 차지하는 비율(0 초과 1 이하, 기본 0.8). 여럿이 나란히 서면 함께 쓰는 폭이므로
    ///   같은 축의 막대에 같은 값을 준다.</summary>
    property WidthRatio: Double read FWidthRatio write FWidthRatio;
  end;

  /// <summary>
  ///   모든 트레이스의 베이스. TraceType 문자열('scatter', 'bar', ...)이 렌더러 레지스트리 키.
  ///   X/Y 는 항상 Double 배열 — 날짜/카테고리도 Double 로 인코딩해 단일 숫자 경로 유지.
  ///   주의: 신규 필드 원칙: 특정 타입 전용 필드는 여기 직접 추가하지 말고 Gauge/Pie/Funnel/Custom
  ///   /Finance/Geo/Polar/Bar 처럼 lazy 서브객체(스타일 클래스)로 묶는다 — 전 타입 유니온
  ///   비대화 방지(god-class 억제).
  /// </summary>
  TChartTrace = class
  private
    FBar: TChartBarStyle;
    FBase: TArray<Double>;
    FCells: TArray<TArray<string>>;
    FDecimate: Boolean;
    FSmooth: Boolean;
    FHAxis: TChartHAxis;
    FVAxis: TChartVAxis;
    FColorscale: string;
    FCustom: TChartCustomSpec;
    FErrorY: TArray<Double>;
    FFinance: TChartFinanceData;
    FHeaders: TArray<string>;
    FImage: TArray<TArray<TChartColor>>;
    FFill: TChartFillStyle;
    FGauge: TChartGaugeStyle;
    FGeo: TChartGeoData;
    FPolar: TChartPolarSpec;
    FTreeLayout: string;         // tree 배치 방향: ''/'LR'(기본)·'RL'·'TB'·'BT'·'radial'
    FFunnel: TChartFunnelStyle;
    FHole: Double;
    FPie: TChartPieStyle;
    FU: TArray<Double>;
    FV: TArray<Double>;
    FW: TArray<Double>;
    FYGrid: TArray<TArray<Double>>;
    FZ: TArray<TArray<Double>>;
    FZValues: TArray<Double>;
    FLine: TChartLineStyle;
    FMarker: TChartMarkerStyle;
    FMode: TChartTraceMode;
    FName: string;
    FOrientation: TChartOrientation;
    FEndLabel: Boolean;
    FSegColors: TArray<TChartColor>;
    FStep: TChartStepMode;
    FTraceType: string;
    FTreemap: TChartTreemapStyle;
    FVisible: Boolean;
    FX: TArray<Double>;
    FXBands: TArray<TChartXBand>;
    FY: TArray<Double>;
    FGraphLayoutX: TArray<Double>;
    FGraphLayoutY: TArray<Double>;
    function GetBar: TChartBarStyle;
    function GetCustom: TChartCustomSpec;
    function GetFinance: TChartFinanceData;
    function GetFunnel: TChartFunnelStyle;
    function GetGauge: TChartGaugeStyle;
    function GetGeo: TChartGeoData;
    function GetPie: TChartPieStyle;
    function GetPolar: TChartPolarSpec;
    function GetTreemap: TChartTreemapStyle;
  public
    constructor Create(const ATraceType: string);
    destructor Destroy; override;

    /// <summary>채움 스타일 (bar/area 등). 트레이스가 소유·해제.</summary>
    property Fill: TChartFillStyle read FFill;
    /// <summary>bar 확장 스타일(배경 트랙·픽토그램) — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Bar: TChartBarStyle read GetBar;
    /// <summary>custom series 사양(JS·데이터·좌표) — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Custom: TChartCustomSpec read GetCustom;
    /// <summary>금융(OHLC 계열) 데이터 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Finance: TChartFinanceData read GetFinance;
    /// <summary>funnel(깔때기) 배치·정렬 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Funnel: TChartFunnelStyle read GetFunnel;
    /// <summary>gauge(계기) 스타일·설정 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Gauge: TChartGaugeStyle read GetGauge;
    /// <summary>지도(geo) 데이터 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Geo: TChartGeoData read GetGeo;
    /// <summary>pie(파이/도넛/로즈) 스타일 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Pie: TChartPieStyle read GetPie;
    /// <summary>극좌표 막대 설정 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Polar: TChartPolarSpec read GetPolar;
    /// <summary>treemap 스타일 — 최초 접근 시 지연 생성. 트레이스가 소유·해제.</summary>
    property Treemap: TChartTreemapStyle read GetTreemap;
    /// <summary>tree 배치 방향 — ''/'LR'(좌→우 기본)·'RL'·'TB'(위→아래)·'BT'·'radial'(방사). ECharts orient/layout.</summary>
    property TreeLayout: string read FTreeLayout write FTreeLayout;
    /// <summary>pie 의 도넛 구멍 비율 0..1 (0=꽉 찬 pie). bar 폭 등 타입별 의미.</summary>
    property Hole: Double read FHole write FHole;
    /// <summary>선 스타일. 트레이스가 소유·해제.</summary>
    property Line: TChartLineStyle read FLine;
    /// <summary>마커 스타일. 트레이스가 소유·해제.</summary>
    property Marker: TChartMarkerStyle read FMarker;
    /// <summary>표시 모드(선·마커·선+마커). 기본 cptmLines.</summary>
    property Mode: TChartTraceMode read FMode write FMode;
    /// <summary>트레이스 이름.</summary>
    property Name: string read FName write FName;
    /// <summary>막대/면 방향 (bar/area). 가로면 X=값, Y=위치.</summary>
    property Orientation: TChartOrientation read FOrientation write FOrientation;
    /// <summary>True 면 라인을 픽셀열 min/max 로 다운샘플링(FastLine) — 대용량 선에 적합.</summary>
    property Decimate: Boolean read FDecimate write FDecimate;
    /// <summary>True 면 선을 Catmull-Rom 스플라인(부드러운 곡선)으로 렌더. (ECharts smooth)</summary>
    property Smooth: Boolean read FSmooth write FSmooth;
    /// <summary>X 구간 색 밴드 목록 — area/line 을 구간별로 다른 색으로 채운다(visualMap pieces).
    /// 비어 있으면 단색(Fill/Line.Color).</summary>
    property XBands: TArray<TChartXBand> read FXBands write FXBands;
    /// <summary>포인트별 선/마커 색(visualMap 이 Y 값으로 매핑). 설정되면 라인을 색 런별로 그린다.</summary>
    property SegColors: TArray<TChartColor> read FSegColors write FSegColors;
    /// <summary>라인 끝점에 'Name: 값' 라벨 표시(ECharts endLabel). line-race 등.</summary>
    property EndLabel: Boolean read FEndLabel write FEndLabel;
    /// <summary>계단식 라인 모드(ECharts step). cpsmNone=일반 직선.</summary>
    property Step: TChartStepMode read FStep write FStep;
    /// <summary>이 트레이스가 사용할 수평축 — 하단(기본)/상단.</summary>
    property HAxis: TChartHAxis read FHAxis write FHAxis;
    /// <summary>이 트레이스가 사용할 수직축 — 좌측(기본)/우측.</summary>
    property VAxis: TChartVAxis read FVAxis write FVAxis;
    /// <summary>트레이스 종류 문자열. 생성자 인자로 정해지며 읽기 전용.</summary>
    property TraceType: string read FTraceType;
    /// <summary>트레이스 표시 여부.</summary>
    property Visible: Boolean read FVisible write FVisible;
    /// <summary>포인트별 Y 대칭 오차 (error bar 길이의 절반). 비면 오차막대 없음.</summary>
    property ErrorY: TArray<Double> read FErrorY write FErrorY;
    /// <summary>막대 누적(stacked) 시작값 — 비면 baseline 0. 가로면 X축 기준.</summary>
    property Base: TArray<Double> read FBase write FBase;
    /// <summary>X 값 배열 (도메인 단위).</summary>
    property X: TArray<Double> read FX write FX;
    /// <summary>Y 값 배열 (도메인 단위).</summary>
    property Y: TArray<Double> read FY write FY;

    // arrow/quiver 벡터 성분 (도메인 단위). 3D 에선 cone 벡터(U,V,W)·mesh3d 면 인덱스(U,V,W=i,j,k)
    /// <summary>벡터 성분 U (arrow/quiver, 3D cone). 3D mesh3d 에선 면 인덱스 i.</summary>
    property U: TArray<Double> read FU write FU;
    /// <summary>벡터 성분 V (arrow/quiver, 3D cone). 3D mesh3d 에선 면 인덱스 j.</summary>
    property V: TArray<Double> read FV write FV;
    /// <summary>벡터 성분 W (arrow/quiver, 3D cone). 3D mesh3d 에선 면 인덱스 k.</summary>
    property W: TArray<Double> read FW write FW;

    // heatmap/contour: Z[row][col] 행렬, colorscale 이름
    /// <summary>Z 행렬 [행][열] (heatmap/contour).</summary>
    property Z: TArray<TArray<Double>> read FZ write FZ;
    /// <summary>색 스케일 이름 (heatmap/contour).</summary>
    property Colorscale: string read FColorscale write FColorscale;
    /// <summary>scatter3d/line3d 점별 z 값.</summary>
    property ZValues: TArray<Double> read FZValues write FZValues;
    /// <summary>carpet — Y 직교좌표 격자 [a행][b열]. X 격자는 Z 에 저장.</summary>
    property YGrid: TArray<TArray<Double>> read FYGrid write FYGrid;

    // image: 픽셀[row][col] 색
    /// <summary>픽셀 색 행렬 [행][열] (image).</summary>
    property Image: TArray<TArray<TChartColor>> read FImage write FImage;
    // table: 헤더 + 셀[row][col]
    /// <summary>표 헤더 (table).</summary>
    property Headers: TArray<string> read FHeaders write FHeaders;
    /// <summary>graph force 레이아웃 캐시(정규화 좌표 0..1). 1회 계산 후 재사용 — 매 렌더 재시뮬 방지.</summary>
    property GraphLayoutX: TArray<Double> read FGraphLayoutX write FGraphLayoutX;
    /// <summary>graph 레이아웃 캐시 Y 좌표 (GraphLayoutX 와 짝).</summary>
    property GraphLayoutY: TArray<Double> read FGraphLayoutY write FGraphLayoutY;
    /// <summary>표 셀 문자열 [행][열] (table).</summary>
    property Cells: TArray<TArray<string>> read FCells write FCells;
  end;

const
  /// <summary>기본 colorway 첫 색 (Plotly muted blue).</summary>
  { const 섹션에서는 함수 호출을 쓸 수 없으므로 레코드 typed-constant 형태로 적는다. }
  DEFAULT_SERIES_COLOR: TChartColor = (Value: $FF1F77B4);

implementation

{$REGION 'TChartMarkerStyle'}
constructor TChartMarkerStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
  FSize := 6;
end;
{$ENDREGION}

{$REGION 'TChartLineStyle'}
constructor TChartLineStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
  FWidth := 2;
end;
{$ENDREGION}

{$REGION 'TChartFillStyle'}
constructor TChartFillStyle.Create;
begin
  inherited Create;
  FColor := DEFAULT_SERIES_COLOR;
end;
{$ENDREGION}

{$REGION 'TChartGeoData'}
destructor TChartGeoData.Destroy;
begin
  FreeAndNil(FShapes);
  inherited;
end;
{$ENDREGION}

{$REGION 'TChartBarStyle'}
constructor TChartBarStyle.Create;
begin
  inherited Create;
  FBackgroundColor := Argb($33B4B4B4);   // rgba(180,180,180,0.2) 기본
  FLabelFontSize := 9;
  FWidthRatio := 0.8;
end;
{$ENDREGION}

{$REGION 'TChartPieStyle'}
constructor TChartPieStyle.Create;
begin
  inherited Create;
  FCenterX01 := 0.5;
  FCenterY01 := 0.5;
  FLabelFontSize := 9;
  FRadiusInner := 0;
  FRadiusOuter := 0.75;
  FStartAngleDeg := 90;
  FSweepDeg := 360;
  FShowLabels := True;
end;
{$ENDREGION}

{$REGION 'TChartTreemapStyle'}
constructor TChartTreemapStyle.Create;
begin
  inherited Create;
  FLabelFontSize := 11;
end;
{$ENDREGION}

{$REGION 'TChartFunnelStyle'}
constructor TChartFunnelStyle.Create;
begin
  inherited Create;
  FSort := cpfsDescending;   // ECharts funnel 기본 정렬
  FAlign := cpfaCenter;
  FLeft01 := 0;
  FTop01 := 0;
  FWidth01 := 0;   // 0=자동(전체폭 85% 중앙)
  FHeight01 := 1;
end;
{$ENDREGION}

{$REGION 'TChartGaugeStyle'}
constructor TChartGaugeStyle.Create;
begin
  inherited Create;
  FStartAngleDeg := 225;
  FEndAngleDeg := -45;
  FMin := 0;
  FMax := 100;
  FSplitNumber := 10;
  FTickSplitNumber := 5;
  FAxisWidth := 0;
  FProgressWidth := 0;
  FRoundCap := False;
  FShowPointer := True;
  FShowProgress := False;
  FShowAxisTick := True;
  FShowSplitLine := True;
  FShowAxisLabel := True;
  FShowDetail := True;
  FShowTitle := True;
  FDetailFormatter := '{value}';
  FHasItemColor := False;
  FCenterX01 := 0.5;
  FCenterY01 := 0.5;
  FRadius01 := 0.75;
  FTitleOffX := 0;
  FTitleOffY := 0.42;
  FDetailOffX := 0;
  FDetailOffY := 0.60;
end;
{$ENDREGION}

{$REGION 'TChartTrace'}
constructor TChartTrace.Create(const ATraceType: string);
begin
  inherited Create;
  FTraceType := ATraceType;
  FMode := cptmLines;   // Plotly scatter 기본 모드
  FVisible := True;
  FFill := TChartFillStyle.Create;
  FLine := TChartLineStyle.Create;
  FMarker := TChartMarkerStyle.Create;
end;

destructor TChartTrace.Destroy;
begin
  FreeAndNil(FBar);
  FreeAndNil(FCustom);
  FreeAndNil(FFinance);
  FreeAndNil(FFunnel);
  FreeAndNil(FPie);
  FreeAndNil(FTreemap);
  FreeAndNil(FPolar);
  FreeAndNil(FGauge);
  FreeAndNil(FGeo);
  FreeAndNil(FMarker);
  FreeAndNil(FLine);
  FreeAndNil(FFill);
  inherited;
end;

function TChartTrace.GetBar: TChartBarStyle;
begin
  if not Assigned(FBar) then
  begin
    FBar := TChartBarStyle.Create;
  end;

  Result := FBar;
end;

function TChartTrace.GetCustom: TChartCustomSpec;
begin
  if not Assigned(FCustom) then
  begin
    FCustom := TChartCustomSpec.Create;
  end;

  Result := FCustom;
end;

function TChartTrace.GetFinance: TChartFinanceData;
begin
  if not Assigned(FFinance) then
  begin
    FFinance := TChartFinanceData.Create;
  end;

  Result := FFinance;
end;

function TChartTrace.GetFunnel: TChartFunnelStyle;
begin
  if not Assigned(FFunnel) then
  begin
    FFunnel := TChartFunnelStyle.Create;
  end;

  Result := FFunnel;
end;

function TChartTrace.GetGauge: TChartGaugeStyle;
begin
  if not Assigned(FGauge) then
  begin
    FGauge := TChartGaugeStyle.Create;
  end;

  Result := FGauge;
end;

function TChartTrace.GetGeo: TChartGeoData;
begin
  if not Assigned(FGeo) then
  begin
    FGeo := TChartGeoData.Create;
  end;

  Result := FGeo;
end;

function TChartTrace.GetPie: TChartPieStyle;
begin
  if not Assigned(FPie) then
  begin
    FPie := TChartPieStyle.Create;
  end;

  Result := FPie;
end;

function TChartTrace.GetPolar: TChartPolarSpec;
begin
  if not Assigned(FPolar) then
  begin
    FPolar := TChartPolarSpec.Create;
  end;

  Result := FPolar;
end;

function TChartTrace.GetTreemap: TChartTreemapStyle;
begin
  if not Assigned(FTreemap) then
  begin
    FTreemap := TChartTreemapStyle.Create;
  end;

  Result := FTreemap;
end;
{$ENDREGION}

end.
