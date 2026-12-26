/// <summary>figure 모델 — 차트 1장의 선언적 명세 {data: traces, layout}.
/// 렌더링·직렬화·테스트가 전부 이 모델에서 파생된다 (단일 진실).</summary>
unit Charting.Figure;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Math,
  System.Types,
  System.Generics.Collections,
  Charting.Types,
  Charting.Trace,
  Charting.Color,
  Charting.Finance,
  Charting.Camera3D;
{$ENDREGION}

type
  /// <summary>격자/선 스타일 — 실선/파선/점선.</summary>
  TChartGridStyle = (
    gsSolid,
    gsDash,
    gsDot
  );

  /// <summary>축 위치 — 하단/상단(수평) · 좌측/우측(수직).</summary>
  TChartAxisPosition = (
    cpapBottom,
    cpapTop,
    cpapLeft,
    cpapRight
  );

  /// <summary>기준선(markLine) 방향 — 수평(y=값)/수직(x=값)/선분(두 좌표).</summary>
  TChartMarkLineDir = (
    cpmlHorizontal,
    cpmlVertical,
    cpmlSegment
  );

  /// <summary>markLine 라벨 위치 — ECharts label.position. start/middle/end + inside 변형.</summary>
  TChartMarkLabelPos = (
    mlpEnd,
    mlpStart,
    mlpMiddle,
    mlpInsideStart,
    mlpInsideStartTop,
    mlpInsideStartBottom,
    mlpInsideMiddle,
    mlpInsideMiddleTop,
    mlpInsideMiddleBottom,
    mlpInsideEnd,
    mlpInsideEndTop,
    mlpInsideEndBottom
  );

  /// <summary>기준선(markLine) 1개 — plot 을 가로지르는 참조선 + 라벨(끝에 화살표).
  /// ECharts series.markLine 에 대응(average/max/min/yAxis/xAxis).</summary>
  TChartMarkLine = record
    Dir: TChartMarkLineDir;
    Value: Double;
    X1: Double;   // 선분(cpmlSegment) 도메인 좌표
    Y1: Double;
    X2: Double;
    Y2: Double;
    Text: string;
    Color: TChartColor;
    LabelPos: TChartMarkLabelPos;
    Width: Single;          // 선 굵기(기본 1)
    Dash: TChartLineDash;   // 선 모양(기본 파선)
    HasArrow: Boolean;      // 끝 화살표(기본 True)
  end;

  /// <summary>표시점(markPoint) 1개 — 데이터 좌표에 핀(물방울) 모양 마커 + 값 라벨.
  /// ECharts series.markPoint(symbol:'pin')에 대응(max/min/명시 좌표).</summary>
  TChartMarkPoint = record
    X: Double;        // 도메인 X(범주 축이면 인덱스)
    Y: Double;        // 도메인 Y
    Text: string;     // 핀 안에 표시할 라벨(보통 값)
    Color: TChartColor;  // 핀 채움 색
  end;

  /// <summary>표시영역(markArea) 1개 — [XMin, XMax] 도메인 구간을 세로로 음영 처리 + 상단 라벨.
  /// ECharts series.markArea 에 대응(xAxis 구간 강조).</summary>
  TChartMarkArea = record
    XMin: Double;     // 도메인 X 시작
    XMax: Double;     // 도메인 X 끝
    Text: string;     // 상단 중앙 라벨
    Color: TChartColor;  // 음영 색(반투명 권장)
  end;

  /// <summary>visualMap piecewise 범례 항목 1개 — 색 견본 + 라벨(예: '200 - 300').</summary>
  TChartVisualMapPiece = record
    Color: TChartColor;
    Text: string;
  end;

  /// <summary>graphic 요소 — 임의 위치의 텍스트 블록/리본(ECharts graphic text). X01/Y01=정규화 앵커.</summary>
  TChartGraphic = record
    Text: string;
    X01: Double;
    Y01: Double;
    HAlign: TChartTextAlign;   // 앵커 대비 텍스트 정렬
    RotationDeg: Double;    // 회전(도)
    Color: TChartColor;
    BgColor: TChartColor;
    BorderColor: TChartColor;
    HasBg: Boolean;
    Opacity: Double;        // 0..1 전체 불투명도(ECharts style.opacity). 색 알파에 곱해진다.
    FontSize: Single;
    FontBold: Boolean;
  end;

  /// <summary>축 라벨/값 포맷 콜백. 렌더가 각 틱마다 호출해 표시 문자열을 얻는다.
  /// Chart 는 인터페이스만 정의하고(JS 등 특정 엔진 비의존), 소비자(예: LumiChart 의
  /// QuickJS 브리지)가 구현·주입한다. config 안의 JS 포매터 함수를 렌더 시 콜백하는 용도.</summary>
  IChartValueFormatter = interface
    ['{C7A3E2F1-4B8D-4E6A-9C1F-2D3E4F5A6B7C}']
    /// <summary>틱의 숫자 값을 표시 문자열로 변환한다.</summary>
    /// <param name="AValue">틱의 숫자 값.</param>
    /// <param name="AIndex">주 틱 인덱스(0-based).</param>
    /// <param name="ADefault">엔진이 산출한 기본 라벨 텍스트 — 포맷 실패 시 폴백에 쓴다.</param>
    /// <returns>표시할 라벨 문자열.</returns>
    function FormatValue(AValue: Double; AIndex: Integer; const ADefault: string): string;
  end;

  /// <summary>축 명세 — 범위(AutoRange) + TeeChart 풍 축 스타일(선·틱·격자·라벨·제목).
  /// AutoRange=True 면 렌더 시 데이터로부터 range 를 계산해 되써넣는다.</summary>
  TChartAxisSpec = class
  private
    FAutoRange: Boolean;
    FAxisType: TChartAxisType;
    FCategories: TArray<string>;
    FBreaks: TArray<Double>;
    FInverse: Boolean;
    FPosition: TChartAxisPosition;
    FRangeMax: Double;
    FRangeMin: Double;

    // 축선(pen)
    FLineColor: TChartColor;
    FLineWidth: Single;
    FShowLine: Boolean;

    // 틱 마크
    FMinorTickLength: Single;
    FShowMinorTicks: Boolean;
    FShowTicks: Boolean;
    FTickColor: TChartColor;
    FTickLength: Single;
    FTicksInner: Boolean;
    FTickWidth: Single;

    // 격자선
    FGridColor: TChartColor;
    FGridStyle: TChartGridStyle;
    FGridWidth: Single;
    FShowGrid: Boolean;
    FShowMinorGrid: Boolean;

    // 라벨
    FLabelAngle: Single;
    FLabelBold: Boolean;
    FLabelColor: TChartColor;
    FLabelFontName: string;
    FLabelFontSize: Single;
    FShowLabels: Boolean;
    FLabelsInside: Boolean;
    FIntegerTicks: Boolean;
    FLabelInterval: Integer;
    FLabelFormat: string;
    FTickFormat: string;
    FTickUnit: TChartTickUnit;

    // 제목
    FTitle: string;
    FTitleBold: Boolean;
    FTitleColor: TChartColor;
    FTitleFontName: string;
    FTitleFontSize: Single;

    // 라벨 포맷 콜백(옵션) — 소비자가 주입. nil 이면 정적 텍스트/LabelFormat 사용.
    FLabelFormatter: IChartValueFormatter;
    FTicks: TArray<TChartTick>;
  public
    constructor Create;

    /// <summary>True 면 도메인을 데이터에서 자동 산출한다. SetRange 호출 시 False 가 된다.</summary>
    property AutoRange: Boolean read FAutoRange write FAutoRange;
    /// <summary>축 종류(선형·로그·날짜·범주).</summary>
    property AxisType: TChartAxisType read FAxisType write FAxisType;
    /// <summary>범주(category) 축 라벨. AxisType=cpatCategory 일 때 정수 위치 0..N-1 에 표시.</summary>
    property Categories: TArray<string> read FCategories write FCategories;
    /// <summary>축 브레이크 표식 위치(도메인 X). 갭(비거래 시간 등) 경계에 지그재그 표식을 그린다(ECharts xAxis.breaks).</summary>
    property Breaks: TArray<Double> read FBreaks write FBreaks;
    /// <summary>True 면 축 방향 반전(값이 클수록 반대쪽). ECharts yAxis.inverse.</summary>
    property Inverse: Boolean read FInverse write FInverse;
    /// <summary>축이 그려지는 위치(하단/상단/좌측/우측).</summary>
    property Position: TChartAxisPosition read FPosition write FPosition;
    /// <summary>SetRange 로 지정된 도메인 최댓값.</summary>
    property RangeMax: Double read FRangeMax write FRangeMax;
    /// <summary>SetRange 로 지정된 도메인 최솟값.</summary>
    property RangeMin: Double read FRangeMin write FRangeMin;

    /// <summary>축선 표시.</summary>
    property ShowLine: Boolean read FShowLine write FShowLine;
    /// <summary>축선 색.</summary>
    property LineColor: TChartColor read FLineColor write FLineColor;
    /// <summary>축선 두께(px).</summary>
    property LineWidth: Single read FLineWidth write FLineWidth;

    /// <summary>틱 마크 표시.</summary>
    property ShowTicks: Boolean read FShowTicks write FShowTicks;
    /// <summary>틱 마크 색.</summary>
    property TickColor: TChartColor read FTickColor write FTickColor;
    /// <summary>틱 마크 두께(px).</summary>
    property TickWidth: Single read FTickWidth write FTickWidth;
    /// <summary>주 틱 길이(px).</summary>
    property TickLength: Single read FTickLength write FTickLength;
    /// <summary>True 면 틱을 plot 안쪽으로(InnerTick), False 면 바깥쪽.</summary>
    property TicksInner: Boolean read FTicksInner write FTicksInner;
    /// <summary>보조 틱(부 눈금) 표시.</summary>
    property ShowMinorTicks: Boolean read FShowMinorTicks write FShowMinorTicks;
    /// <summary>보조 틱 길이(px).</summary>
    property MinorTickLength: Single read FMinorTickLength write FMinorTickLength;

    /// <summary>주 격자선 표시.</summary>
    property ShowGrid: Boolean read FShowGrid write FShowGrid;
    /// <summary>격자선 색.</summary>
    property GridColor: TChartColor read FGridColor write FGridColor;
    /// <summary>격자선 두께(px).</summary>
    property GridWidth: Single read FGridWidth write FGridWidth;
    /// <summary>격자선 스타일(실선/파선/점선).</summary>
    property GridStyle: TChartGridStyle read FGridStyle write FGridStyle;
    /// <summary>보조 격자선 표시.</summary>
    property ShowMinorGrid: Boolean read FShowMinorGrid write FShowMinorGrid;

    /// <summary>틱 라벨 표시.</summary>
    property ShowLabels: Boolean read FShowLabels write FShowLabels;
    /// <summary>값축(세로)의 이름을 plot 의 높이 안에 둘지(기본 끔). 끝에 걸린 이름을 안쪽으로 밀어, 위아래로 맞붙은
    ///   영역의 이름과 겹치지 않게 한다.</summary>
    property LabelsInside: Boolean read FLabelsInside write FLabelsInside;
    /// <summary>라벨 색.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>라벨 글꼴 이름.</summary>
    property LabelFontName: string read FLabelFontName write FLabelFontName;
    /// <summary>라벨 글꼴 크기(pt).</summary>
    property LabelFontSize: Single read FLabelFontSize write FLabelFontSize;
    /// <summary>라벨 굵게.</summary>
    property LabelBold: Boolean read FLabelBold write FLabelBold;
    /// <summary>라벨 회전 각도(°). X축 라벨이 겹칠 때 유용.</summary>
    property LabelAngle: Single read FLabelAngle write FLabelAngle;
    /// <summary>
    ///   숫자 틱 라벨 포맷(FormatFloat 마스크, 예 '#,##0', '#,##0.00'). 빈 문자열이면 기본 포맷.
    ///   범주/날짜 축에는 적용되지 않는다(숫자 축 전용).
    /// </summary>
    property TickFormat: string read FTickFormat write FTickFormat;
    /// <summary>라벨 템플릿(ECharts axisLabel.formatter). '{value}' 를 틱 텍스트로 치환(예 '{value} km'). 빈값=그대로.</summary>
    property LabelFormat: string read FLabelFormat write FLabelFormat;
    /// <summary>틱에 실제로 그릴 문자열 — LabelFormat 을 적용하고, LabelFormatter 가 있으면 그 결과가 우선한다.
    /// 네 축의 그리기와 마진 측정이 모두 이 함수를 쓴다.</summary>
    /// <param name="AValue">틱의 숫자 값.</param>
    /// <param name="AIndex">주 틱 인덱스(0-based).</param>
    /// <param name="AText">스케일이 만든 틱 텍스트.</param>
    function LabelText(AValue: Double; AIndex: Integer; const AText: string): string;
    /// <summary>숫자 틱 값 단위 축약(없음/자동/K/M/B).</summary>
    property TickUnit: TChartTickUnit read FTickUnit write FTickUnit;
    /// <summary>True 면 틱 간격을 정수(≥1)로 제한 — 정수 데이터 축의 0.5 간격 라벨 방지.</summary>
    property IntegerTicks: Boolean read FIntegerTicks write FIntegerTicks;
    /// <summary>범주 라벨 사이에 건너뛸 범주 수(ECharts axisLabel.interval). 0=모두, 1=하나 걸러,
    /// -1(기본)=겹치지 않을 만큼 자동.</summary>
    property LabelInterval: Integer read FLabelInterval write FLabelInterval;

    /// <summary>축 제목(비면 미표시).</summary>
    property Title: string read FTitle write FTitle;
    /// <summary>제목 색.</summary>
    property TitleColor: TChartColor read FTitleColor write FTitleColor;
    /// <summary>제목 글꼴 이름.</summary>
    property TitleFontName: string read FTitleFontName write FTitleFontName;
    /// <summary>제목 글꼴 크기(pt).</summary>
    property TitleFontSize: Single read FTitleFontSize write FTitleFontSize;
    /// <summary>제목 굵게.</summary>
    property TitleBold: Boolean read FTitleBold write FTitleBold;
    /// <summary>라벨 값 포맷 콜백. 설정 시 렌더가 각 주 틱마다 호출해 표시 문자열을 얻는다
    /// (정적 LabelFormat 보다 우선). nil 이면 미사용.</summary>
    property LabelFormatter: IChartValueFormatter read FLabelFormatter write FLabelFormatter;

    /// <summary>틱의 자리와 글을 직접 정한다. 비면(기본) 축이 고른다. 봉 번호 축의 날짜처럼 자리가 고르지 않을 때 쓴다.</summary>
    property Ticks: TArray<TChartTick> read FTicks write FTicks;

    /// <summary>range 를 명시 설정 (AutoRange 해제).</summary>
    procedure SetRange(AMin, AMax: Double);
  end;

  /// <summary>plot 영역 바깥 여백(px).</summary>
  TChartMargin = record
    Left: Single;
    Top: Single;
    Right: Single;
    Bottom: Single;
  end;

  /// <summary>layout — 데이터 외 모든 표현 요소 (Phase 1 최소).</summary>
  TChartLayout = class
  private
    FAutoMargin: Boolean;
    FAxisColor: TChartColor;
    FColorway: TArray<TChartColor>;
    FGridColor: TChartColor;
    FLabelColor: TChartColor;
    FLabelFontName: string;
    FMargin: TChartMargin;
    FPaperColor: TChartColor;
    FPlotColor: TChartColor;
    FOuterMargin: TChartMargin;
    FMinMargin: TChartMargin;
    FShowBorder: Boolean;
    FBorderColor: TChartColor;
    FBorderWidth: Single;
    FLegendOrientation: TChartLegendOrientation;
    FLegendPosition: TChartLegendPosition;
    FLegendColor: TChartColor;
    FLegendFontName: string;
    FLegendFontSize: Single;
    FLegendBorderColor: TChartColor;
    FLegendBorderWidth: Single;
    FAnimation: Boolean;
    FDrawMode: Boolean;
    FDraggable: Boolean;
    FDataZoomEnd: Double;
    FDataZoomStart: Double;
    FMarkAreas: TList<TChartMarkArea>;
    FMarkLines: TList<TChartMarkLine>;
    FMarkPoints: TList<TChartMarkPoint>;
    FScene3D: TChartScene3DSpec;
    FGraphics: TArray<TChartGraphic>;
    FShowDataZoom: Boolean;
    FSplitArea: Boolean;
    FToolboxTools: TArray<string>;
    FAxisPointer: Boolean;
    FAxisPointerShadow: Boolean;
    FMatrixMode: Boolean;
    FMatrixCorner: string;
    FMatrixBreakRow: Integer;
    FMatrixCols: TArray<string>;
    FMatrixRows: TArray<string>;
    FVisualMapPieces: TArray<TChartVisualMapPiece>;
    FShowAxes: Boolean;
    FShowLegend: Boolean;
    FTitle: string;
    FSubtitle: string;
    FTitleAlign: TChartTextAlign;
    FTitleColor: TChartColor;
    FTitleFontName: string;
    FTitleFontSize: Single;
    FTitleBold: Boolean;
    FTitleItemGap: Single;
    FTitleTop: Single;
    FSubtitleColor: TChartColor;
    FSubtitleFontName: string;
    FSubtitleFontSize: Single;
    FCss: string;
    FXAxis: TChartAxisSpec;
    FXAxisTop: TChartAxisSpec;
    FYAxis: TChartAxisSpec;
    FYAxisRight: TChartAxisSpec;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>기준선(markLine) 추가 — plot 을 가로지르는 참조선.</summary>
    procedure AddMarkLine(ADir: TChartMarkLineDir; AValue: Double; const AText: string; AColor: TChartColor;
      APos: TChartMarkLabelPos = mlpEnd);
    /// <summary>선분 markLine 추가 — (AX1,AY1)~(AX2,AY2) 도메인 좌표 사이 파선 + 화살표 + 라벨.</summary>
    procedure AddMarkSegment(AX1, AY1, AX2, AY2: Double; const AText: string; AColor: TChartColor;
      APos: TChartMarkLabelPos = mlpEnd);

    /// <summary>표시점(markPoint) 추가 — 데이터 좌표(AX,AY)에 핀 마커 + 라벨.</summary>
    procedure AddMarkPoint(AX, AY: Double; const AText: string; AColor: TChartColor);

    /// <summary>표시영역(markArea) 추가 — [AXMin,AXMax] 구간 음영 + 상단 라벨.</summary>
    procedure AddMarkArea(AXMin, AXMax: Double; const AText: string; AColor: TChartColor);

    /// <summary>기준선(markLine) 목록 — 트레이스 위에 렌더된다.</summary>
    property MarkLines: TList<TChartMarkLine> read FMarkLines;

    /// <summary>표시점(markPoint) 목록 — 트레이스 위에 핀으로 렌더된다.</summary>
    property MarkPoints: TList<TChartMarkPoint> read FMarkPoints;

    /// <summary>표시영역(markArea) 목록 — 트레이스 뒤에 음영으로 렌더된다.</summary>
    property MarkAreas: TList<TChartMarkArea> read FMarkAreas;

    /// <summary>로드 시 라인/영역이 왼→오 로 그려지는 애니메이션 활성(ECharts animation, 기본 True).</summary>
    property Animation: Boolean read FAnimation write FAnimation;
    /// <summary>클릭으로 점 추가(펜) 모드 — 플롯 클릭 시 첫 라인에 점 추가, 더블클릭으로 해제.</summary>
    property DrawMode: Boolean read FDrawMode write FDrawMode;
    /// <summary>데이터 점 드래그 모드 — 점 근처를 눌러 끌면 해당 점의 X/Y 를 커서 위치로 이동(ECharts draggable).</summary>
    property Draggable: Boolean read FDraggable write FDraggable;
    /// <summary>X 축 splitArea — 교대 세로 배경 밴드(ECharts xAxis.splitArea.show).</summary>
    property SplitArea: Boolean read FSplitArea write FSplitArea;
    /// <summary>하단 dataZoom 슬라이더 표시 여부(ECharts dataZoom type:slider).</summary>
    property ShowDataZoom: Boolean read FShowDataZoom write FShowDataZoom;
    /// <summary>dataZoom 선택 창 시작(0..100).</summary>
    property DataZoomStart: Double read FDataZoomStart write FDataZoomStart;
    /// <summary>dataZoom 선택 창 끝(0..100).</summary>
    property DataZoomEnd: Double read FDataZoomEnd write FDataZoomEnd;

    /// <summary>visualMap piecewise 범례 항목(우측 스와치). 비어 있으면 미표시.</summary>
    property VisualMapPieces: TArray<TChartVisualMapPiece> read FVisualMapPieces write FVisualMapPieces;

    /// <summary>graphic 요소(임의 위치 텍스트/리본). ECharts graphic 컴포넌트.</summary>
    property Graphics: TArray<TChartGraphic> read FGraphics write FGraphics;

    /// <summary>toolbox 툴 아이콘 이름 목록(dataZoom/restore/saveAsImage/dataView/magicType).
    /// 비어 있으면 미표시. plot 우상단에 정적 아이콘으로 렌더된다(ECharts toolbox 컴포넌트).</summary>
    property ToolboxTools: TArray<string> read FToolboxTools write FToolboxTools;

    /// <summary>축 포인터(axisPointer) — hover 시 세로 크로스헤어 선 + X축 범주 라벨 표시(ECharts
    /// tooltip.trigger='axis'/axisPointer). 상호작용 전용(정적 렌더에는 나타나지 않음).</summary>
    property AxisPointer: Boolean read FAxisPointer write FAxisPointer;
    /// <summary>axisPointer type='shadow' — hover 시 선 대신 범주 너비 회색 밴드(ECharts bar 기본).</summary>
    property AxisPointerShadow: Boolean read FAxisPointerShadow write FAxisPointerShadow;

    /// <summary>matrix 스파크라인 모드 — SubPlots 를 표 셀에 배치하고 그리드선·헤더·행라벨·Break 행을 렌더.</summary>
    property MatrixMode: Boolean read FMatrixMode write FMatrixMode;
    /// <summary>matrix 좌상단 코너 라벨(예: 'Time').</summary>
    property MatrixCorner: string read FMatrixCorner write FMatrixCorner;
    /// <summary>matrix 병합 Break 행 인덱스(-1=없음). 그 행은 셀 없이 'Break' 텍스트 스팬.</summary>
    property MatrixBreakRow: Integer read FMatrixBreakRow write FMatrixBreakRow;
    /// <summary>matrix 열 헤더(예: Mon..Fri).</summary>
    property MatrixCols: TArray<string> read FMatrixCols write FMatrixCols;
    /// <summary>matrix 행 라벨(예: 시간대).</summary>
    property MatrixRows: TArray<string> read FMatrixRows write FMatrixRows;

    /// <summary>3D 씬 — 카메라·종횡비 (3D 트레이스에만 적용).</summary>
    property Scene3D: TChartScene3DSpec read FScene3D write FScene3D;

    /// <summary>True(기본)면 틱 라벨 크기를 측정해 마진을 자동 산출 (ShowAxes 일 때만).</summary>
    property AutoMargin: Boolean read FAutoMargin write FAutoMargin;
    /// <summary>축선·틱 마크 색.</summary>
    property AxisColor: TChartColor read FAxisColor write FAxisColor;
    /// <summary>계열 순환 팔레트 오버라이드. 비어있으면 기본 COLORWAY 사용. ECharts 루트 color 배열이 채운다.</summary>
    property Colorway: TArray<TChartColor> read FColorway write FColorway;
    /// <summary>격자선 색.</summary>
    property GridColor: TChartColor read FGridColor write FGridColor;
    /// <summary>틱 라벨 색.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>자료에 붙는 이름표(막대 값·파이·트리맵 등)의 글꼴. 비어 있으면 <c>XAxis.LabelFontName</c>.</summary>
    property LabelFontName: string read FLabelFontName write FLabelFontName;
    /// <summary>plot 영역 바깥 여백(좌·상·우·하).</summary>
    property Margin: TChartMargin read FMargin write FMargin;
    /// <summary>plot 영역 바깥(전체 배경) 색.</summary>
    property PaperColor: TChartColor read FPaperColor write FPaperColor;
    /// <summary>plot 영역 배경색.</summary>
    property PlotColor: TChartColor read FPlotColor write FPlotColor;
    /// <summary>차트 외부마진 — 컨트롤 가장자리와 콘텐츠(제목·플롯·테두리) 사이 여백(px). 기본 0. ECharts/Highcharts 의 chart.margin.</summary>
    property OuterMargin: TChartMargin read FOuterMargin write FOuterMargin;
    /// <summary>자동 마진(축 이름과 틱의 자리)의 최소(px). 기본 0. 위아래로 놓은 plot 들의 좌우를 맞출 때 쓴다(Charting.Panes).</summary>
    property MinMargin: TChartMargin read FMinMargin write FMinMargin;
    /// <summary>차트 테두리(외부마진 안쪽 콘텐츠 사각형) 그리기 여부. 기본 False.</summary>
    property ShowBorder: Boolean read FShowBorder write FShowBorder;
    /// <summary>차트 테두리 색.</summary>
    property BorderColor: TChartColor read FBorderColor write FBorderColor;
    /// <summary>차트 테두리 두께(px, 기본 1).</summary>
    property BorderWidth: Single read FBorderWidth write FBorderWidth;
    /// <summary>축선·격자·틱 라벨 표시 (기본 True).</summary>
    property ShowAxes: Boolean read FShowAxes write FShowAxes;
    /// <summary>범례 표시 (기본 True).</summary>
    property ShowLegend: Boolean read FShowLegend write FShowLegend;
    /// <summary>차트 제목(비면 미표시) — 상단 밴드에 렌더.</summary>
    property Title: string read FTitle write FTitle;
    /// <summary>차트 부제(제목 아래, 작은 글씨).</summary>
    property Subtitle: string read FSubtitle write FSubtitle;
    /// <summary>제목 정렬(기본 가운데). ECharts title.left 매핑.</summary>
    property TitleAlign: TChartTextAlign read FTitleAlign write FTitleAlign;
    /// <summary>제목 글자색.</summary>
    property TitleColor: TChartColor read FTitleColor write FTitleColor;
    /// <summary>제목 글꼴 이름.</summary>
    property TitleFontName: string read FTitleFontName write FTitleFontName;
    /// <summary>제목 글꼴 크기(pt).</summary>
    property TitleFontSize: Single read FTitleFontSize write FTitleFontSize;
    /// <summary>제목 굵게.</summary>
    property TitleBold: Boolean read FTitleBold write FTitleBold;
    /// <summary>제목과 부제 사이 세로 간격(px, 기본 2). ECharts title.itemGap.</summary>
    property TitleItemGap: Single read FTitleItemGap write FTitleItemGap;
    /// <summary>제목 밴드의 상단 추가 오프셋(px, 기본 0). ECharts title.top(숫자). 밴드를 아래로 밀고 plot 도 그만큼 내려간다.</summary>
    property TitleTop: Single read FTitleTop write FTitleTop;
    /// <summary>부제 글자색.</summary>
    property SubtitleColor: TChartColor read FSubtitleColor write FSubtitleColor;
    /// <summary>부제 글꼴 이름.</summary>
    property SubtitleFontName: string read FSubtitleFontName write FSubtitleFontName;
    /// <summary>부제 글꼴 크기(pt).</summary>
    property SubtitleFontSize: Single read FSubtitleFontSize write FSubtitleFontSize;
    /// <summary>차트 CSS 스타일시트(셀렉터 기반). 파싱 후 렌더 전에 요소 필드로 해석·적용된다.</summary>
    property Css: string read FCss write FCss;
    /// <summary>범례 위치(plot 모서리 기준, 기본 좌상단).</summary>
    property LegendPosition: TChartLegendPosition read FLegendPosition write FLegendPosition;
    /// <summary>범례 항목 배치 방향(기본 가로).</summary>
    property LegendOrientation: TChartLegendOrientation read FLegendOrientation write FLegendOrientation;
    /// <summary>범례 글자색. CSS <c>.legend { color }</c>.</summary>
    property LegendColor: TChartColor read FLegendColor write FLegendColor;
    /// <summary>범례 글꼴 이름. CSS <c>.legend { font-family }</c>.</summary>
    property LegendFontName: string read FLegendFontName write FLegendFontName;
    /// <summary>범례 글꼴 크기(pt, 기본 11). CSS <c>.legend { font-size }</c>.</summary>
    property LegendFontSize: Single read FLegendFontSize write FLegendFontSize;
    /// <summary>범례 테두리 색. CSS <c>.legend { border-color }</c>.</summary>
    property LegendBorderColor: TChartColor read FLegendBorderColor write FLegendBorderColor;
    /// <summary>범례 테두리 두께(px, 기본 1). CSS <c>.legend { border-width }</c>.</summary>
    property LegendBorderWidth: Single read FLegendBorderWidth write FLegendBorderWidth;
    /// <summary>수평축(기본) — Position=cpapTop 이면 상단.</summary>
    property XAxis: TChartAxisSpec read FXAxis;
    /// <summary>보조 수평축 — 트레이스가 HAxis=chaTop 으로 지정 시 사용. 상단이고, 기본 축이 상단이면 하단.</summary>
    property XAxisTop: TChartAxisSpec read FXAxisTop;
    /// <summary>좌측 수직축(기본).</summary>
    property YAxis: TChartAxisSpec read FYAxis;
    /// <summary>우측 수직축(보조) — 트레이스가 VAxis=cvaRight 로 지정 시 사용.</summary>
    property YAxisRight: TChartAxisSpec read FYAxisRight;
  end;

  /// <summary>차트 1장의 완전한 명세. data(트레이스 목록)와 layout 을 소유한다.</summary>
  TChartFigure = class
  private
    FData: TObjectList<TChartTrace>;
    FLayout: TChartLayout;
    FPanelRect01: TRectF;
    FSubPlots: TObjectList<TChartFigure>;
    /// <summary>low/high 구간 트레이스 공통 생성(barrange/dumbbell) — X+Finance.Low/High+위치축 여백.</summary>
    function MakeRangeTrace(const ATraceType: string; const AX, ALow, AHigh: TArray<Double>;
      const AName: string): TChartTrace;
    /// <summary>눈금을 정하지 않은 레이더 트레이스들에 공통 최댓값을 다시 나눠 준다.</summary>
    procedure ShareRadarScale;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>scatter 트레이스 생성+추가+반환 헬퍼.</summary>
    function AddScatter(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>effectScatter — 리플 애니메이션 산점. TChart 가 타이머로 위상을 순환시킨다.</summary>
    function AddEffectScatter(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>graph — 노드-링크 네트워크(force 레이아웃). ASources/ATargets=엣지 노드쌍, ALabels=노드 라벨.</summary>
    function AddGraph(const ASources, ATargets: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>scatterGL — 대용량 산점(CPU 픽셀버퍼 밀도 렌더). 수십만 점 지원.</summary>
    function AddScatterGL(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>linesGL — 대용량 라인 번들. AX/AY 는 폴리라인들을 NaN 으로 구분한 평탄 배열.</summary>
    function AddLinesGL(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>graphGL — 대용량 네트워크. ASources·ATargets 는 엣지마다 시작·끝 노드의 번호(0부터).</summary>
    function AddGraphGL(const ASources, ATargets: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>map — 코로플레스 지도. AGeoJson=GeoJSON, ANames/AValues=피처 이름→값, AColorscale=색.</summary>
    function AddMap(const AGeoJson: string; const ANames: TArray<string> = nil;
      const AValues: TArray<Double> = nil; const AColorscale: string = 'Viridis'): TChartTrace;
    /// <summary>FastLine — 대용량 라인. lines 모드 + Decimate(픽셀열 min/max 다운샘플) on.</summary>
    function AddFastLine(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bar 트레이스 생성+추가+반환 헬퍼.</summary>
    function AddBar(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>가로 bar — APositions(범주, Y축) × AValues(값, X축). Orientation=cpoHorizontal.</summary>
    function AddBarH(const APositions, AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>누적 막대 — 공통 X 위에 ASeries 각 시리즈를 쌓아 bar 트레이스들 생성. AHorizontal 면 가로.
    /// 색은 colorway 순환. 생성된 트레이스 배열 반환.</summary>
    function AddBarStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil; AHorizontal: Boolean = False): TArray<TChartTrace>;
    /// <summary>100% 누적 막대 — 자리마다 시리즈의 합을 100 으로 놓고 쌓는다. 값 축은 0~100 이고 눈금에 % 가 붙는다.</summary>
    /// <remarks>주의: 합이 0 이하인 자리는 모두 0 이다(나눌 것이 없다). 음수 값은 0 으로 본다 — 몫을 말하는 그림이라서다.</remarks>
    function AddBarStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil; AHorizontal: Boolean = False): TArray<TChartTrace>;
    /// <summary>누적 영역 — 공통 X 위에 ASeries 를 차례로 쌓은 area 트레이스들. 색은 colorway 순환.</summary>
    function AddAreaStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TArray<TChartTrace>;
    /// <summary>100% 누적 영역 — 자리마다 합을 100 으로 놓고 쌓는다. Y 축은 0~100 이고 눈금에 % 가 붙는다.</summary>
    function AddAreaStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TArray<TChartTrace>;
    /// <summary>area 트레이스 생성+추가+반환 헬퍼.</summary>
    function AddArea(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>가로 area — APositions(Y축) × AValues(X축, baseline x=0). Orientation=cpoHorizontal.</summary>
    function AddAreaH(const APositions, AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bubble 트레이스(scatter markers + 포인트별 크기) 생성+추가+반환 헬퍼.</summary>
    function AddBubble(const AX, AY, ASizes: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>pie 트레이스(값 비례 부채꼴) 생성+추가+반환 헬퍼.</summary>
    function AddPie(const AValues: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>radar — 다축 레이더. AValues=축마다의 값, ALabels=축 이름.</summary>
    /// <param name="AAxisMax">축마다의 최댓값. 주면 모든 레이더 트레이스가 같은 축 눈금(min..max)으로 그려진다.</param>
    /// <param name="AAxisMin">축마다의 최솟값(빠진 축은 0). AAxisMax 가 있을 때만 쓴다.</param>
    /// <remarks>
    ///   주의: 축 눈금은 트레이스의 <c>X</c>(최댓값)·<c>Base</c>(최솟값)에 담긴다. AAxisMax 를 주지 않으면
    ///   눈금을 정하지 않은 레이더 트레이스(<c>Base</c> 가 빈 것) 모두가 <b>한 공통 최댓값</b>(전체 값의 최댓값 +15%)을
    ///   나눠 갖는다 — 두 계열을 한 눈금에서 비교할 수 있게. 추가할 때마다 다시 맞춘다.
    /// </remarks>
    function AddRadar(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      const AAxisMax: TArray<Double> = nil; const AAxisMin: TArray<Double> = nil): TChartTrace;
    /// <summary>tree — 노드-링크 계층도. AParents[i]=부모 노드 인덱스(-1=루트), ALabels=노드 라벨.</summary>
    function AddTree(const AParents: TArray<Double>; const ALabels: TArray<string> = nil): TChartTrace;
    /// <summary>themeRiver — 스트림그래프. AX=시점, ASeries[i][j]=시리즈 값, ANames=시리즈 이름.</summary>
    function AddThemeRiver(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
      const ANames: TArray<string> = nil): TChartTrace;
    /// <summary>histogram — AData 를 ABins 개 구간으로 비닝해 bar 트레이스로 생성+추가+반환.</summary>
    function AddHistogram(const AData: TArray<Double>; ABins: Integer = 10;
      const AName: string = ''): TChartTrace;
    /// <summary>error bar 트레이스(점 + 수직 Y 오차막대) 생성+추가+반환.</summary>
    function AddErrorBars(const AX, AY, AErrorY: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>barrange — 각 X 위치에 ALow~AHigh 구간 막대(floating bar). 기온/변동폭 등.</summary>
    function AddBarRange(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>lollipop — 각 X 위치에서 0 까지 스템 선 + 끝 원. 막대의 잉크 절감 대안.</summary>
    function AddLollipop(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>equalizer — 세로 막대를 LED 세그먼트로 분할 채움. X=위치, AY=값.</summary>
    function AddEqualizer(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>wing — 좌우 대칭 쌍막대(인구 피라미드). APositions=범주(Y), ALeft/ARight=좌우 크기.</summary>
    function AddWing(const APositions, ALeft, ARight: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bump — 순위 변화 라인(Y축 자동 반전). AX=시점, ARanks=순위(1이 위). 여러 엔티티는 반복 호출.</summary>
    function AddBump(const AX, ARanks: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>arearange — X 를 따라 ALow~AHigh 사이 밴드 채움(신뢰구간·최저최고).</summary>
    function AddAreaRange(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>dumbbell — 각 X 위치에서 ALow~AHigh 를 연결선+양끝 원으로(전후 비교·격차).</summary>
    function AddDumbbell(const AX, ALow, AHigh: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>candlestick 트레이스(O/H/L/C) 생성+추가+반환.</summary>
    function AddCandlestick(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>polygon 트레이스(닫힌 다각형) 생성+추가+반환.</summary>
    function AddPolygon(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>geosvg 트레이스 — SVG 지도(XML)를 plot 영역에 ThorVG 로 rasterize.</summary>
    function AddGeoSvg(const ASvgData: string; const AName: string = ''): TChartTrace;
    /// <summary>custom 트레이스 — renderItem(JS) 실행 기반. AX/AY 는 autorange 용(dim0/dim1),
    /// ARenderItemJS/ADataJson 은 렌더 시 SCQuickJS 로 실행.</summary>
    function AddCustom(const AX, AY: TArray<Double>; const ARenderItemJS, ADataJson, APreambleJS, ADataExpr: string;
      const ACoordSys: string = ''; const AName: string = ''): TChartTrace;
    /// <summary>arrow/quiver 트레이스(벡터장) 생성+추가+반환.</summary>
    function AddArrows(const AX, AY, AU, AV: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>waterfall 트레이스(증분 막대) 생성+추가+반환.</summary>
    function AddWaterfall(const AX, ADeltas: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>스파크라인 — 축·범례·여백 없이 선 하나. 표의 칸이나 카드에 넣는 작은 그림이다. 마지막 값에 점을 찍는다.</summary>
    /// <remarks>주의: 그림의 축과 범례를 끄고 여백을 없앤다 — 다른 트레이스와 한 그림에 섞지 않는다.</remarks>
    function AddSparkline(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>방사형 막대 — 값마다 둥근 고리 하나(바깥이 첫 값). 12시에서 시계 방향으로 값만큼 돈다.</summary>
    /// <param name="AMax">가득 찬 고리의 값. 0 이하(기본)이면 값 가운데 가장 큰 것.</param>
    function AddRadialBar(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      AMax: Double = 0): TChartTrace;
    /// <summary>funnel 트레이스(값 비례 가로막대 적층) 생성+추가+반환.</summary>
    function AddFunnel(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>gantt 트레이스 — 작업 가로 막대. AStarts/AEnds=시작·종료(X), ARows=행(Y).
    /// ALabels=막대 내 라벨(옵션), AMids=2색 세그먼트 분기점(옵션, start~end 안). Y/X 범위 자동.</summary>
    function AddGantt(const AStarts, AEnds, ARows: TArray<Double>; const AName: string = '';
      const ALabels: TArray<string> = nil; const AMids: TArray<Double> = nil): TChartTrace;
    /// <summary>heatmap 트레이스(Z 행렬 + colorscale) 생성+추가+반환.</summary>
    function AddHeatmap(const AZ: TArray<TArray<Double>>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>box plot 트레이스(위치별 원시 데이터셋) 생성+추가+반환.</summary>
    function AddBoxPlot(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>violin 트레이스(위치별 원시 데이터셋, KDE 형상) 생성+추가+반환.</summary>
    function AddViolin(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>polar/radar 트레이스(각도°, 반지름) 생성+추가+반환.</summary>
    function AddPolar(const AThetaDeg, ARadius: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>polar bar 트레이스 — 각도 인덱스·끝 반지름값·시작 반지름값(스택). 색 지정(알파 0=투명 스페이서, 렌더 스킵).</summary>
    function AddPolarBar(const AAngleIdx, AValues, ABase: TArray<Double>;
      AColor: TChartColor; const AName: string = ''): TChartTrace;
    /// <summary>반원(180도) gauge 트레이스(값, 범위) 생성+추가+반환.</summary>
    function AddGauge(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>원형(270도) gauge 트레이스 생성+추가+반환.</summary>
    function AddGaugeCircular(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>선형(가로 바) gauge 트레이스 생성+추가+반환.</summary>
    function AddGaugeLinear(AValue, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>bullet 게이지 — AMeasure 값 막대 + ATarget 목표 마커 + [AMin,AMax] 범위.
    /// 정성 밴드는 반환 트레이스의 Gauge.Segments 로 설정. KPI 대시보드용.</summary>
    function AddBulletGauge(AMeasure, ATarget, AMin, AMax: Double; const AName: string = ''): TChartTrace;
    /// <summary>indicator — KPI 단일 숫자 위젯(값 + 제목). 생성+추가+반환.</summary>
    function AddIndicator(AValue: Double; const ATitle: string = ''): TChartTrace;
    /// <summary>indicator + 증감 — 값과 기준값 비교(▲/▼). 생성+추가+반환.</summary>
    function AddIndicatorDelta(AValue, AReference: Double; const ATitle: string = ''): TChartTrace;
    /// <summary>carpet — (a,b) 격자의 직교좌표 X/Y 격자([a행][b열]). 상수 a·b 격자선 렌더.</summary>
    function AddCarpet(const AXGrid, AYGrid: TArray<TArray<Double>>;
      const AName: string = ''): TChartTrace;
    /// <summary>ternary 트레이스(3성분 a/b/c) 생성+추가+반환.</summary>
    function AddTernary(const AA, AB, AC: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>treemap 트레이스(값 비례 타일) 생성+추가+반환.</summary>
    function AddTreemap(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>계층 treemap — 부모인덱스(-1=루트)+값+라벨로 중첩 사각 렌더.</summary>
    function AddTreemapTree(const AParents, AValues: TArray<Double>;
      const ALabels: TArray<string>; const AName: string = ''): TChartTrace;
    /// <summary>sunburst 트레이스(값 비례 링 세그먼트) 생성+추가+반환.</summary>
    function AddSunburst(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>계층 sunburst — 부모인덱스(-1=루트)+값+라벨로 중첩 링 렌더.</summary>
    function AddSunburstTree(const AParents, AValues: TArray<Double>;
      const ALabels: TArray<string>; const AName: string = ''): TChartTrace;
    /// <summary>icicle 트레이스(값 비례 가로 분할) 생성+추가+반환.</summary>
    function AddIcicle(const AValues: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>contour 트레이스(Z 격자 등고선) 생성+추가+반환.</summary>
    function AddContour(const AZ: TArray<TArray<Double>>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>image 트레이스(픽셀 색 격자) 생성+추가+반환.</summary>
    function AddImage(const APixels: TArray<TArray<TChartColor>>; const AName: string = ''): TChartTrace;
    /// <summary>table 트레이스(헤더 + 셀) 생성+추가+반환.</summary>
    function AddTable(const AHeaders: TArray<string>;
      const ACells: TArray<TArray<string>>; const AName: string = ''): TChartTrace;
    /// <summary>calendar 히트맵 트레이스(일별 값) 생성+추가+반환.</summary>
    function AddCalendar(const AValues: TArray<Double>;
      const AColorscale: string = 'Greens'; const AName: string = ''): TChartTrace;
    /// <summary>beeswarm 트레이스(위치별 원시 데이터셋) 생성+추가+반환.</summary>
    function AddBeeswarm(const APositions: TArray<Double>;
      const ADatasets: TArray<TArray<Double>>; const AName: string = ''): TChartTrace;
    /// <summary>2D density(2D 히스토그램) — (X,Y) 점을 격자 비닝해 heatmap 트레이스로 생성+추가+반환.</summary>
    function AddDensity2D(const AX, AY: TArray<Double>; ABinsX: Integer = 20; ABinsY: Integer = 20;
      const AColorscale: string = 'Hot'; const AName: string = ''): TChartTrace;
    /// <summary>parallel coordinates — 차원별 값 배열(ADims[d][record]) 생성+추가+반환.</summary>
    function AddParallelCoords(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>splom(산점도 행렬) — 차원별 값 배열 생성+추가+반환.</summary>
    function AddSplom(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>sankey — 링크(소스/타깃 노드 인덱스, 값) + 노드 라벨 생성+추가+반환.</summary>
    function AddSankey(const ASources, ATargets, AValues: TArray<Double>;
      const ANodeLabels: TArray<string> = nil; const AName: string = ''): TChartTrace;
    /// <summary>smith chart — 정규화 임피던스 (AResistance=r, AReactance=x) 생성+추가+반환.</summary>
    function AddSmith(const AResistance, AReactance: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>renko 트레이스 — 종가 시계열 + 벽돌 크기. 축 range 자동 설정.</summary>
    function AddRenko(const APrices: TArray<Double>; ABoxSize: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>kagi 트레이스 — 종가 시계열 + 반전 폭. 축 range 자동 설정.</summary>
    function AddKagi(const APrices: TArray<Double>; AReversal: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>point&amp;figure 트레이스 — 종가 시계열 + 박스 크기. 축 range 자동 설정.</summary>
    function AddPointFigure(const APrices: TArray<Double>; ABoxSize: Double;
      const AName: string = ''): TChartTrace;
    /// <summary>equivolume 트레이스 — O/H/L/C + 거래량(폭). 축 range 자동 설정.</summary>
    function AddEquiVolume(const AOpen, AHigh, ALow, AClose, AVolume: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>darvas 트레이스 — 종가 시계열(선 + 횡보 박스). 축 range 자동 설정.</summary>
    function AddDarvas(const APrices: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>OHLC 트레이스(막대-틱, O/H/L/C) 생성+추가+반환.</summary>
    function AddOHLC(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>parallel categories — 차원별 범주 인덱스 배열(ADims[d][record]) 생성+추가+반환.</summary>
    /// <param name="ALabels">차원(축) 이름.</param>
    /// <param name="ACategories">차원마다의 범주 이름(ACategories[d][범주 인덱스]). 박스 옆에 적는다.</param>
    function AddParallelCategories(const ADims: TArray<TArray<Double>>;
      const ALabels: TArray<string> = nil; const AName: string = '';
      const ACategories: TArray<TArray<string>> = nil): TChartTrace;
    /// <summary>surface 3D — Z 격자 + 선택적 X/Y 축좌표 + colorscale 생성+추가+반환.</summary>
    function AddSurface3D(const AZ: TArray<TArray<Double>>;
      const AX: TArray<Double> = nil; const AY: TArray<Double> = nil;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>scatter3d — X/Y/Z 점군 생성+추가+반환.</summary>
    function AddScatter3D(const AX, AY, AZ: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>3D 폴리라인 — 점들을 순서대로 연결. 깊이순 선분 정렬. Line 스타일 사용.</summary>
    function AddLine3D(const AX, AY, AZ: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>bubble3d — X/Y/Z 점군 + 포인트별 크기 생성+추가+반환.</summary>
    function AddBubble3D(const AX, AY, AZ, ASizes: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>mesh3d — 정점(X/Y/Z) + 면 인덱스(I/J/K 삼각형) 생성+추가+반환.</summary>
    function AddMesh3D(const AX, AY, AZ, AFaceI, AFaceJ, AFaceK: TArray<Double>;
      const AName: string = ''): TChartTrace;
    /// <summary>cone — 3D 벡터장(점 X/Y/Z + 벡터 U/V/W) 생성+추가+반환.</summary>
    function AddCone3D(const AX, AY, AZ, AU, AV, AW: TArray<Double>;
      const AColorscale: string = 'Viridis'; const AName: string = ''): TChartTrace;
    /// <summary>bar3D — 격자 높이(AZ[row][col])를 3D 큐브 막대로. 내부적으로 mesh3d 박스 생성.</summary>
    function AddBar3D(const AZ: TArray<TArray<Double>>; const AName: string = ''): TChartTrace; overload;
    /// <summary>bar3D(스택) — 각 셀 바닥을 ABaseZ[row][col] 오프셋에서 시작, 높이 AZ 만큼 쌓는다
    /// (Stacked Bar3D). ABaseZ 가 셀보다 짧으면 그 셀은 0 기준. 색은 Fill.Color(시리즈 단색).</summary>
    function AddBar3D(const AZ, ABaseZ: TArray<TArray<Double>>; const AName: string = ''): TChartTrace; overload;
    /// <summary>bar3D(셀별 색) — 각 셀을 AColors[row][col] 로 개별 채색(이미지→막대). 바닥 0.
    /// 색은 Marker.ColorArray(정점별)로 저장, mesh3d 가 colorscale/단색보다 우선 적용.</summary>
    function AddBar3D(const AZ: TArray<TArray<Double>>; const AColors: TArray<TArray<TChartColor>>;
      const AName: string = ''): TChartTrace; overload;
    /// <summary>bellcurve — AData 의 평균·표준편차로 정규분포 곡선을 area 로 생성(원본→곡선 자동).</summary>
    function AddBellCurve(const AData: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>pareto — AValues 를 내림차순 막대 + 누적% 라인(우측축). ALabels=범주. 막대 트레이스 반환.</summary>
    function AddPareto(const AValues: TArray<Double>; const ALabels: TArray<string> = nil;
      const AName: string = ''): TChartTrace;
    /// <summary>trendline — (AX,AY)의 최소제곱 회귀 직선을 파선 line 트레이스로 추가(산점도 오버레이).</summary>
    function AddTrendline(const AX, AY: TArray<Double>; const AName: string = ''): TChartTrace;
    /// <summary>wordcloud — AWords 단어를 AWeights 가중치 비례 크기로 나선 배치. 축 미표시.</summary>
    function AddWordcloud(const AWords: TArray<string>; const AWeights: TArray<Double>;
      const AName: string = ''): TChartTrace;

    /// <summary>트레이스 목록. Figure 가 소유하며 해제한다.</summary>
    property Data: TObjectList<TChartTrace> read FData;
    /// <summary>데이터 외 표현 요소(레이아웃). Figure 가 소유·해제.</summary>
    property Layout: TChartLayout read FLayout;
    /// <summary>멀티그리드 서브플롯 목록 — 비어 있으면 단일 plot(기본). 각 요소는 독립 단일 plot figure.</summary>
    property SubPlots: TObjectList<TChartFigure> read FSubPlots;
    /// <summary>이 figure 가 서브플롯일 때 부모 표면에서 차지하는 정규화(0..1) 사각형(top/height 등).</summary>
    property PanelRect01: TRectF read FPanelRect01 write FPanelRect01;
  end;

/// <summary>누적 막대의 시리즈별 바닥값 계산 — bases[s][i] = sum(series[0..s-1][i]).
/// 첫 시리즈의 base 는 전부 0. 음수도 그대로 누적.</summary>
function StackBases(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
/// <summary>자리마다 시리즈의 합을 100 으로 놓은 몫. 음수는 0 으로 보고, 합이 0 인 자리는 모두 0 이다.
/// 길이가 다른 행은 가장 긴 행에 맞춘다(모자란 자리는 0).</summary>
function StackPercents(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;

implementation

{$REGION 'uses'}
uses
  Charting.GeoJson,
  Charting.Stats;
{$ENDREGION}

// NaN·±Inf 가 아니면 True
function IsFiniteValue(AValue: Double): Boolean; inline;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue));
end;

{$REGION 'TChartAxisSpec'}
constructor TChartAxisSpec.Create;
begin
  inherited Create;
  FAutoRange := True;
  FAxisType := cpatLinear;
  FPosition := cpapBottom;

  // 축선 — layout.AxisColor 기본과 같다
  FShowLine := True;
  FLineColor := Argb($FF444444);
  FLineWidth := 1;

  // 틱 — 길이 4, 바깥쪽
  FShowTicks := True;
  FTickColor := Argb($FF444444);
  FTickWidth := 1;
  FTickLength := 4;
  FTicksInner := False;
  FShowMinorTicks := False;
  FMinorTickLength := 2;

  // 격자 — layout.GridColor 기본과 같다
  FShowGrid := True;
  FGridColor := Argb($FFE5E5E5);
  FGridWidth := 1;
  FGridStyle := gsSolid;
  FShowMinorGrid := False;

  // 라벨 — 맑은 고딕 9, layout.LabelColor
  FShowLabels := True;
  FLabelColor := Argb($FF444444);
  FLabelFontName := DEFAULT_FONT_NAME;
  FLabelFontSize := DEFAULT_FONT_SIZE;
  FLabelBold := False;
  FLabelAngle := 0;
  FLabelInterval := -1;

  // 제목 — 기본 없음
  FTitle := '';
  FTitleColor := Argb($FF444444);
  FTitleFontName := DEFAULT_FONT_NAME;
  FTitleFontSize := 12;
  FTitleBold := False;
end;

function TChartAxisSpec.LabelText(AValue: Double; AIndex: Integer; const AText: string): string;
begin
  Result := AText;
  if FLabelFormat <> '' then
  begin
    Result := StringReplace(FLabelFormat, '{value}', AText, [rfReplaceAll]);
  end;

  if Assigned(FLabelFormatter) then
  begin
    Result := FLabelFormatter.FormatValue(AValue, AIndex, Result);
  end;
end;

procedure TChartAxisSpec.SetRange(AMin, AMax: Double);
begin
  FRangeMin := AMin;
  FRangeMax := AMax;
  FAutoRange := False;
end;
{$ENDREGION}

{$REGION 'TChartLayout'}
constructor TChartLayout.Create;
begin
  inherited Create;
  FAutoMargin := True;
  FAxisColor := Argb($FF444444);
  FGridColor := Argb($FFE5E5E5);
  FLabelColor := Argb($FF444444);
  FPaperColor := Argb($FFFFFFFF);
  FPlotColor := Argb($FFFFFFFF);
  FOuterMargin := Default(TChartMargin);   // 0,0,0,0
  FShowBorder := False;
  FBorderColor := Argb($FFCCCCCC);
  FBorderWidth := 1;
  FShowAxes := True;
  FShowLegend := True;
  FTitleAlign := ctaCenter;
  FTitleColor := Argb($FF222222);
  FTitleFontName := DEFAULT_FONT_NAME;
  FTitleFontSize := 15;
  FTitleBold := True;
  FTitleItemGap := 2;
  FTitleTop := 0;
  FSubtitleColor := Argb($FF888888);
  FSubtitleFontName := DEFAULT_FONT_NAME;
  FSubtitleFontSize := 10;
  FCss := '';
  FLegendPosition := cplpTopLeft;
  FLegendOrientation := cploHorizontal;
  FLegendColor := Argb($FF444444);        // LabelColor 기본과 같다
  FLegendFontName := DEFAULT_FONT_NAME;
  FLegendFontSize := 11;
  FLegendBorderColor := Argb($FFE5E5E5);  // GridColor 기본과 같다
  FLegendBorderWidth := 1;
  FScene3D := DefaultScene3DSpec;
  FMarkLines := TList<TChartMarkLine>.Create;
  FMarkPoints := TList<TChartMarkPoint>.Create;
  FMarkAreas := TList<TChartMarkArea>.Create;
  FShowDataZoom := False;
  FDataZoomStart := 0;
  FDataZoomEnd := 100;
  FToolboxTools := nil;
  FAxisPointer := False;
  FAxisPointerShadow := False;
  FDraggable := False;
  FMatrixMode := False;
  FMatrixCorner := '';
  FMatrixBreakRow := -1;
  FMatrixCols := nil;
  FMatrixRows := nil;
  FAnimation := False;   // 어댑터/앱이 명시적으로 켠다(정적 렌더 기본 off)

  FXAxis := TChartAxisSpec.Create;
  FXAxis.Position := cpapBottom;

  FYAxis := TChartAxisSpec.Create;
  FYAxis.Position := cpapLeft;

  // 보조축 — 트레이스가 지정할 때만 렌더(기본 미사용)
  FXAxisTop := TChartAxisSpec.Create;
  FXAxisTop.Position := cpapTop;

  FYAxisRight := TChartAxisSpec.Create;
  FYAxisRight.Position := cpapRight;
end;

destructor TChartLayout.Destroy;
begin
  FreeAndNil(FYAxisRight);
  FreeAndNil(FXAxisTop);
  FreeAndNil(FYAxis);
  FreeAndNil(FXAxis);
  FreeAndNil(FMarkAreas);
  FreeAndNil(FMarkPoints);
  FreeAndNil(FMarkLines);
  inherited;
end;

procedure TChartLayout.AddMarkLine(ADir: TChartMarkLineDir; AValue: Double; const AText: string; AColor: TChartColor;
  APos: TChartMarkLabelPos);
begin
  // 미대입 필드(X1..Y2 등)가 스택 가비지로 남지 않게 전체 초기화
  var LMark := Default(TChartMarkLine);
  LMark.Dir := ADir;
  LMark.Value := AValue;
  LMark.Text := AText;
  LMark.Color := AColor;
  LMark.LabelPos := APos;
  LMark.Width := 1;
  LMark.Dash := cpldDashed;
  LMark.HasArrow := True;
  FMarkLines.Add(LMark);
end;

procedure TChartLayout.AddMarkSegment(AX1, AY1, AX2, AY2: Double; const AText: string; AColor: TChartColor;
  APos: TChartMarkLabelPos);
begin
  var LMark := Default(TChartMarkLine);
  LMark.Dir := cpmlSegment;
  LMark.Value := 0;
  LMark.X1 := AX1;
  LMark.Y1 := AY1;
  LMark.X2 := AX2;
  LMark.Y2 := AY2;
  LMark.Text := AText;
  LMark.Color := AColor;
  LMark.LabelPos := APos;
  LMark.Width := 1;
  LMark.Dash := cpldDashed;
  LMark.HasArrow := True;
  FMarkLines.Add(LMark);
end;

procedure TChartLayout.AddMarkPoint(AX, AY: Double; const AText: string; AColor: TChartColor);
begin
  var LMP: TChartMarkPoint;
  LMP.X := AX;
  LMP.Y := AY;
  LMP.Text := AText;
  LMP.Color := AColor;
  FMarkPoints.Add(LMP);
end;

procedure TChartLayout.AddMarkArea(AXMin, AXMax: Double; const AText: string; AColor: TChartColor);
begin
  var LMA: TChartMarkArea;
  LMA.XMin := AXMin;
  LMA.XMax := AXMax;
  LMA.Text := AText;
  LMA.Color := AColor;
  FMarkAreas.Add(LMA);
end;
{$ENDREGION}

{$REGION 'TChartFigure'}
constructor TChartFigure.Create;
begin
  inherited Create;
  FData := TObjectList<TChartTrace>.Create(True);
  FLayout := TChartLayout.Create;
  FSubPlots := TObjectList<TChartFigure>.Create(True);
  FPanelRect01 := TRectF.Create(0, 0, 1, 1);
end;

destructor TChartFigure.Destroy;
begin
  FreeAndNil(FSubPlots);
  FreeAndNil(FLayout);
  FreeAndNil(FData);
  inherited;
end;

function TChartFigure.AddScatter(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddTrendline(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  var LSlope: Double;
  var LIntercept: Double;
  var LR2: Double;
  LinearRegression(AX, AY, LSlope, LIntercept, LR2);

  // 데이터 X 범위 [min, max] — NaN 제외
  var LMinX := Infinity;
  var LMaxX := NegInfinity;
  var LCount := Min(Length(AX), Length(AY));
  for var I := 0 to LCount - 1 do
  begin
    if (not IsNan(AX[I])) and (not IsNan(AY[I])) then
    begin
      LMinX := Min(LMinX, AX[I]);
      LMaxX := Max(LMaxX, AX[I]);
    end;
  end;

  if IsInfinite(LMinX) then
  begin
    // 유효 점 없음 — 빈 라인
    Result := TChartTrace.Create('scatter');
    Result.Name := AName;
    FData.Add(Result);
    Exit;
  end;

  // 2점 직선 — 파선(회귀선 관례).
  Result := TChartTrace.Create('scatter');
  Result.X := [LMinX, LMaxX];
  Result.Y := [LSlope * LMinX + LIntercept, LSlope * LMaxX + LIntercept];
  Result.Mode := cptmLines;
  Result.Line.Dash := cpldDashed;
  Result.Line.Width := 2;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddEffectScatter(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('effectscatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGraph(const ASources, ATargets: TArray<Double>;
  const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('graph');
  Result.X := Copy(ASources);        // 엣지 시작 노드 인덱스
  Result.Y := Copy(ATargets);        // 엣지 끝 노드 인덱스
  Result.Headers := Copy(ALabels);   // 노드 라벨(노드 수 결정)
  FData.Add(Result);
  // graph 는 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddScatterGL(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scattergl');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddLinesGL(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('linesgl');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGraphGL(const ASources, ATargets: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('graphgl');
  Result.X := Copy(ASources);        // 엣지 시작 노드 인덱스
  Result.Y := Copy(ATargets);        // 엣지 끝 노드 인덱스
  Result.Name := AName;
  FData.Add(Result);
  // 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddMap(const AGeoJson: string; const ANames: TArray<string>;
  const AValues: TArray<Double>; const AColorscale: string): TChartTrace;
begin
  Result := TChartTrace.Create('map');
  try
    Result.Geo.Shapes := TChartGeoShapes.Create(AGeoJson);   // 트레이스가 소유
  except
    // GeoJSON 파싱 예외 시 아직 FData 에 없는 트레이스가 누수되지 않게 정리 후 재발생.
    Result.Free;
    raise;
  end;

  Result.Headers := Copy(ANames);
  Result.Y := Copy(AValues);
  Result.Colorscale := AColorscale;
  FData.Add(Result);
  // map 은 자체 투영으로 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddFastLine(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  Result.Mode := cptmLines;
  Result.Decimate := True;
  FData.Add(Result);
end;

function TChartFigure.AddBar(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bar');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBarH(const APositions, AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bar');
  // 가로: 값은 X축, 위치(범주)는 Y축
  Result.X := Copy(AValues);
  Result.Y := Copy(APositions);
  Result.Orientation := cpoHorizontal;
  Result.Name := AName;
  FData.Add(Result);
end;

function StackBases(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
begin
  SetLength(Result, Length(ASeries));
  if Length(ASeries) = 0 then
  begin
    Exit;
  end;

  // ragged 입력 방어 — 첫 행이 아닌 최장 행 기준(짧은 행의 결측 슬롯은 누적 0 유지)
  var LN := 0;
  for var LRow in ASeries do
  begin
    if Length(LRow) > LN then
    begin
      LN := Length(LRow);
    end;
  end;
  // 누적합 — 첫 시리즈 base=0, 이후는 직전까지의 합
  var LRunning: TArray<Double>;
  SetLength(LRunning, LN);
  for var S := 0 to High(ASeries) do
  begin
    SetLength(Result[S], LN);
    for var I := 0 to LN - 1 do
    begin
      Result[S][I] := LRunning[I];
      if I < Length(ASeries[S]) then
      begin
        LRunning[I] := LRunning[I] + ASeries[S][I];
      end;
    end;
  end;
end;

function TChartFigure.AddBarStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>; AHorizontal: Boolean): TArray<TChartTrace>;
begin
  var LBases := StackBases(ASeries);
  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    var LTrace := TChartTrace.Create('bar');
    if AHorizontal then
    begin
      LTrace.X := Copy(ASeries[S]);
      LTrace.Y := Copy(AX);
      LTrace.Orientation := cpoHorizontal;
    end
    else
    begin
      LTrace.X := Copy(AX);
      LTrace.Y := Copy(ASeries[S]);
    end;

    LTrace.Base := Copy(LBases[S]);
    LTrace.Fill.Color := ColorwayAt(S);
    if S < Length(ANames) then
    begin
      LTrace.Name := ANames[S];
    end;

    FData.Add(LTrace);
    Result[S] := LTrace;
  end;
end;

function StackPercents(const ASeries: TArray<TArray<Double>>): TArray<TArray<Double>>;
begin
  var LCount := 0;
  for var LRow in ASeries do
  begin
    LCount := Max(LCount, Length(LRow));
  end;

  var LTotals: TArray<Double>;
  SetLength(LTotals, LCount);
  for var LRow in ASeries do
  begin
    for var I := 0 to High(LRow) do
    begin
      { NaN 은 비교가 늘 거짓이라 여기서 빠진다 }
      if LRow[I] > 0 then
      begin
        LTotals[I] := LTotals[I] + LRow[I];
      end;
    end;
  end;

  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    SetLength(Result[S], LCount);
    for var I := 0 to High(ASeries[S]) do
    begin
      if (ASeries[S][I] > 0) and (LTotals[I] > 0) then
      begin
        Result[S][I] := ASeries[S][I] / LTotals[I] * 100;
      end;
    end;
  end;
end;

function TChartFigure.AddBarStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>; AHorizontal: Boolean): TArray<TChartTrace>;
begin
  Result := AddBarStacked(AX, StackPercents(ASeries), ANames, AHorizontal);

  var LAxis := if AHorizontal then FLayout.XAxis else FLayout.YAxis;
  LAxis.SetRange(0, 100);
  LAxis.LabelFormat := '{value}%';
end;

function TChartFigure.AddAreaStacked(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TArray<TChartTrace>;
begin
  var LBases := StackBases(ASeries);
  SetLength(Result, Length(ASeries));
  for var S := 0 to High(ASeries) do
  begin
    { 영역의 Y 는 윗변이다 — 바닥에 제 값을 더한 것 }
    var LTops := Copy(LBases[S]);
    for var I := 0 to Min(High(LTops), High(ASeries[S])) do
    begin
      LTops[I] := LTops[I] + ASeries[S][I];
    end;

    var LTrace := TChartTrace.Create('area');
    LTrace.X := Copy(AX);
    LTrace.Y := LTops;
    LTrace.Base := Copy(LBases[S]);
    LTrace.Line.Color := ColorwayAt(S);
    LTrace.Fill.Color := ColorwayAt(S);
    if S < Length(ANames) then
    begin
      LTrace.Name := ANames[S];
    end;

    FData.Add(LTrace);
    Result[S] := LTrace;
  end;
end;

function TChartFigure.AddAreaStackedPercent(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TArray<TChartTrace>;
begin
  Result := AddAreaStacked(AX, StackPercents(ASeries), ANames);

  FLayout.YAxis.SetRange(0, 100);
  FLayout.YAxis.LabelFormat := '{value}%';
end;

function TChartFigure.AddArea(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('area');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWordcloud(const AWords: TArray<string>; const AWeights: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('wordcloud');
  Result.Headers := Copy(AWords);
  Result.Y := Copy(AWeights);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBellCurve(const AData: TArray<Double>; const AName: string): TChartTrace;
begin
  var LMean: Double;
  var LStd: Double;
  MeanStd(AData, LMean, LStd);
  if LStd <= 0 then
  begin
    LStd := 1;
  end;

  // μ±4σ 구간을 100 점 정규분포 PDF 곡선으로 — area 로 채운다(원본 데이터→곡선 자동 생성).
  const CN = 100;
  var LX: TArray<Double>;
  var LY: TArray<Double>;
  SetLength(LX, CN);
  SetLength(LY, CN);
  var LLo := LMean - 4 * LStd;
  var LHi := LMean + 4 * LStd;
  for var I := 0 to CN - 1 do
  begin
    LX[I] := LLo + (LHi - LLo) * I / (CN - 1);
    LY[I] := NormalPdf(LX[I], LMean, LStd);
  end;

  Result := TChartTrace.Create('area');
  Result.X := LX;
  Result.Y := LY;
  Result.Smooth := True;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPareto(const AValues: TArray<Double>; const ALabels: TArray<string>;
  const AName: string): TChartTrace;
begin
  var LN := Length(AValues);
  if LN = 0 then
  begin
    Result := AddBar([], [], AName);
    Exit;
  end;

  // 값 내림차순 정렬(라벨 동반) — 인덱스 정렬 후 재배열.
  var LIdx: TArray<Integer>;
  SetLength(LIdx, LN);
  for var I := 0 to LN - 1 do
  begin
    LIdx[I] := I;
  end;

  for var I := 1 to LN - 1 do
  begin
    var LTmp := LIdx[I];
    var J := I - 1;
    while (J >= 0) and (AValues[LIdx[J]] < AValues[LTmp]) do
    begin
      LIdx[J + 1] := LIdx[J];
      Dec(J);
    end;

    LIdx[J + 1] := LTmp;
  end;

  var LSortedV: TArray<Double>;
  var LSortedL: TArray<string>;
  var LX: TArray<Double>;
  SetLength(LSortedV, LN);
  SetLength(LSortedL, LN);
  SetLength(LX, LN);
  var LTotal: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    LSortedV[I] := AValues[LIdx[I]];
    LX[I] := I;
    if LIdx[I] < Length(ALabels) then
    begin
      LSortedL[I] := ALabels[LIdx[I]];
    end;

    if not IsNan(LSortedV[I]) then
    begin
      LTotal := LTotal + LSortedV[I];
    end;
  end;

  // 막대(내림차순 값)
  Result := AddBar(LX, LSortedV, AName);

  // 누적 % 라인(우측 축) — cumulative / total * 100
  var LCumPct: TArray<Double>;
  SetLength(LCumPct, LN);
  var LRunning: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    if not IsNan(LSortedV[I]) then
    begin
      LRunning := LRunning + LSortedV[I];
    end;

    if LTotal > 0 then
    begin
      LCumPct[I] := LRunning / LTotal * 100;
    end;
  end;

  var LLine := AddScatter(LX, LCumPct, '누적 %');
  LLine.Mode := cptmLinesMarkers;
  LLine.VAxis := cvaRight;
  LLine.Line.Color := Argb($FFEE6666);
  LLine.Marker.Color := Argb($FFEE6666);

  // 우측 축 0~100% 고정, 범주 라벨.
  FLayout.YAxisRight.SetRange(0, 105);
  if LN > 0 then
  begin
    FLayout.XAxis.AxisType := cpatCategory;
    FLayout.XAxis.Categories := LSortedL;
  end;
end;

function TChartFigure.AddAreaH(const APositions, AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('area');
  Result.X := Copy(AValues);
  Result.Y := Copy(APositions);
  Result.Orientation := cpoHorizontal;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBubble(const AX, AY, ASizes: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  Result.Mode := cptmMarkers;
  Result.Marker.SizeArray := Copy(ASizes);
  FData.Add(Result);
end;

function TChartFigure.AddPie(const AValues: TArray<Double>; const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('pie');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);   // 슬라이스 라벨(인입선 표시용)
  FData.Add(Result);
  // pie 는 축 미사용 — 호출자 편의로 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddRadar(const AValues: TArray<Double>; const ALabels: TArray<string>;
  const AAxisMax, AAxisMin: TArray<Double>): TChartTrace;
begin
  Result := TChartTrace.Create('radar');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);   // 축 이름
  if Length(AAxisMax) > 0 then
  begin
    // 축 눈금 — X 가 최댓값, Base 가 최솟값(빠진 축은 0). Base 가 차 있으면 「정한 눈금」이다.
    Result.X := Copy(AAxisMax);
    var LMin: TArray<Double>;
    SetLength(LMin, Length(AAxisMax));
    for var I := 0 to High(LMin) do
    begin
      if I < Length(AAxisMin) then
      begin
        LMin[I] := AAxisMin[I];
      end;
    end;

    Result.Base := LMin;
  end;

  FData.Add(Result);
  // radar 는 자체 그리드/스포크를 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;

  if Length(AAxisMax) = 0 then
  begin
    ShareRadarScale;
  end;
end;

procedure TChartFigure.ShareRadarScale;
begin
  var LMax: Double := 0;
  for var LTr in FData do
  begin
    if (LTr.TraceType = 'radar') and (Length(LTr.Base) = 0) then
    begin
      for var LV in LTr.Y do
      begin
        if not (IsNan(LV) or IsInfinite(LV)) and (LV > LMax) then
        begin
          LMax := LV;
        end;
      end;
    end;
  end;

  if LMax <= 0 then
  begin
    Exit;
  end;

  LMax := LMax * 1.15;
  for var LTr in FData do
  begin
    if (LTr.TraceType = 'radar') and (Length(LTr.Base) = 0) then
    begin
      var LAxes: TArray<Double>;
      SetLength(LAxes, Length(LTr.Y));
      for var I := 0 to High(LAxes) do
      begin
        LAxes[I] := LMax;
      end;

      LTr.X := LAxes;
    end;
  end;
end;

function TChartFigure.AddTree(const AParents: TArray<Double>; const ALabels: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('tree');
  Result.X := Copy(AParents);        // 노드별 부모 인덱스(-1=루트)
  Result.Headers := Copy(ALabels);   // 노드 라벨
  FData.Add(Result);
  // tree 는 자체 레이아웃을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddThemeRiver(const AX: TArray<Double>; const ASeries: TArray<TArray<Double>>;
  const ANames: TArray<string>): TChartTrace;
begin
  Result := TChartTrace.Create('themeriver');
  Result.X := Copy(AX);              // 시점
  Result.Z := Copy(ASeries);         // 시리즈 매트릭스 [i][j]
  Result.Headers := Copy(ANames);    // 시리즈 이름
  FData.Add(Result);
  // themeRiver 는 자체 중심정렬 스트림을 그리므로 카테시안 축 숨김
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddHistogram(const AData: TArray<Double>; ABins: Integer;
  const AName: string): TChartTrace;
begin
  var LBins := Max(1, ABins);

  { 주의: 유한값만 센다. ±Inf 가 섞이면 폭이 Inf 가 되고 Inf/Inf = NaN 이 구간 번호를 망친다.
    주의: 계산은 <b>반폭(값×0.5)</b>으로 한다. 양끝이 ±1e308 이면 LMax - LMin 이 넘쳐 Inf 가
    된다(부동소수 예외를 켠 호스트에서는 EOverflow). 같은 값만 있을 때 LMin + 1 은
    2^53 이상에서 LMin 과 같아져 폭 0(0/0)이 되므로, 퇴화 폭은 값 크기에 비례해 벌린다. }
  var LMin := Infinity;
  var LMax := NegInfinity;
  for var LValue in AData do
  begin
    if IsFiniteValue(LValue) then
    begin
      LMin := Min(LMin, LValue);
      LMax := Max(LMax, LValue);
    end;
  end;

  if LMin > LMax then
  begin
    LMin := 0;
    LMax := 1;
  end;

  if LMin = LMax then
  begin
    LMax := LMin + Max(1.0, Abs(LMin) * 1e-9);
  end;

  var LHalfW := (LMax * 0.5 - LMin * 0.5) / LBins;
  if not (LHalfW > 0) then
  begin
    LHalfW := 1;   // 비정규 수 폭이 0 으로 꺼진 경우 — 0 나누기 대신 한 구간에 모은다
  end;

  var LCounts: TArray<Double> := nil;
  SetLength(LCounts, LBins);
  for var LValue in AData do
  begin
    if not IsFiniteValue(LValue) then
    begin
      Continue;
    end;

    var LRatio := EnsureRange((LValue * 0.5 - LMin * 0.5) / LHalfW, 0.0, LBins - 1.0);
    var LIdx := Trunc(LRatio);   // 최댓값은 마지막 구간
    LCounts[LIdx] := LCounts[LIdx] + 1;
  end;

  var LCenters: TArray<Double> := nil;
  SetLength(LCenters, LBins);
  for var I := 0 to LBins - 1 do
  begin
    LCenters[I] := (LMin * 0.5 + (I + 0.5) * LHalfW) * 2;
  end;

  Result := TChartTrace.Create('bar');
  Result.X := LCenters;
  Result.Y := LCounts;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddErrorBars(const AX, AY, AErrorY: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('errorbar');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ErrorY := Copy(AErrorY);
  Result.Name := AName;
  FData.Add(Result);
end;

// low/high 구간 계열 공통 — X + Finance.Low/High 저장(cptHighLowDomain 이 Y 축 자동 확장).
// 위치축 여백은 SetRange([-0.5, N-0.5])로 확보(양끝 막대/마커가 plot 밖으로 잘리지 않게).
function TChartFigure.MakeRangeTrace(const ATraceType: string; const AX, ALow, AHigh: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create(ATraceType);
  Result.X := Copy(AX);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.High := Copy(AHigh);
  Result.Name := AName;
  FData.Add(Result);

  if Length(AX) > 0 then
  begin
    FLayout.XAxis.SetRange(-0.5, Length(AX) - 0.5);
  end;
end;

function TChartFigure.AddBarRange(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := MakeRangeTrace('barrange', AX, ALow, AHigh, AName);
end;

function TChartFigure.AddAreaRange(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  // area 계열은 위치축을 데이터에 딱 맞춘다(밴드가 plot 좌우 가장자리까지) — 여백 없이 AutoRange.
  Result := TChartTrace.Create('arearange');
  Result.X := Copy(AX);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.High := Copy(AHigh);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddDumbbell(const AX, ALow, AHigh: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := MakeRangeTrace('dumbbell', AX, ALow, AHigh, AName);
end;

function TChartFigure.AddLollipop(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('lollipop');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddEqualizer(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('equalizer');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWing(const APositions, ALeft, ARight: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('wing');
  Result.Y := Copy(APositions);
  Result.Finance.Low := Copy(ALeft);
  Result.Finance.High := Copy(ARight);
  Result.Name := AName;
  FData.Add(Result);

  // 위치축(Y) 여백 + 값축(X) 대칭 범위 — 좌우 최대 크기 기준.
  if Length(APositions) > 0 then
  begin
    FLayout.YAxis.SetRange(-0.5, Length(APositions) - 0.5);
  end;

  var LMax := 0.0;
  for var LV in ALeft do
  begin
    if (not IsNan(LV)) and (Abs(LV) > LMax) then
    begin
      LMax := Abs(LV);
    end;
  end;

  for var LV in ARight do
  begin
    if (not IsNan(LV)) and (Abs(LV) > LMax) then
    begin
      LMax := Abs(LV);
    end;
  end;

  if LMax > 0 then
  begin
    FLayout.XAxis.SetRange(-LMax * 1.1, LMax * 1.1);
  end;

  // 값축(X) 라벨은 좌/우 대칭이라 음수 표기가 혼란 — 숨긴다(피라미드 관례).
  FLayout.XAxis.ShowLabels := False;
end;

function TChartFigure.AddBump(const AX, ARanks: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('bump');
  Result.X := Copy(AX);
  Result.Y := Copy(ARanks);
  Result.Name := AName;
  FData.Add(Result);

  // 순위축(Y) 반전 — 1 위(작은 값)가 위. 여러 bump 트레이스가 공유하는 layout 이라 1회 설정으로 충분.
  FLayout.YAxis.Inverse := True;
end;

function TChartFigure.AddCandlestick(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('candlestick');
  Result.X := Copy(AX);
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPolygon(const AX, AY: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polygon');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddGeoSvg(const ASvgData: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('geosvg');
  Result.Geo.SvgData := ASvgData;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCustom(const AX, AY: TArray<Double>; const ARenderItemJS, ADataJson, APreambleJS, ADataExpr: string;
  const ACoordSys: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('custom');
  Result.X := Copy(AX);              // autorange 용(dim0/dim1)
  Result.Y := Copy(AY);
  Result.Custom.RenderItemJS := ARenderItemJS;
  Result.Custom.DataJson := ADataJson;
  Result.Custom.PreambleJS := APreambleJS;
  Result.Custom.DataExpr := ADataExpr;
  Result.Custom.CoordSys := ACoordSys;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddArrows(const AX, AY, AU, AV: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('arrow');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.U := Copy(AU);
  Result.V := Copy(AV);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddWaterfall(const AX, ADeltas: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('waterfall');
  Result.X := Copy(AX);
  Result.Y := Copy(ADeltas);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddSparkline(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  var LPositions: TArray<Double>;
  SetLength(LPositions, Length(AValues));
  for var I := 0 to High(LPositions) do
  begin
    LPositions[I] := I;
  end;

  Result := AddScatter(LPositions, AValues, AName);
  Result.Mode := cptmLinesMarkers;
  Result.Line.Width := 1.5;

  { 점은 마지막 값에만 }
  var LSizes: TArray<Double>;
  SetLength(LSizes, Length(AValues));
  if Length(LSizes) > 0 then
  begin
    LSizes[High(LSizes)] := 5;
  end;

  Result.Marker.SizeArray := LSizes;

  FLayout.ShowAxes := False;
  FLayout.ShowLegend := False;
  FLayout.AutoMargin := False;
  var LMargin := FLayout.Margin;
  LMargin.Left := 4;
  LMargin.Top := 4;
  LMargin.Right := 4;
  LMargin.Bottom := 4;
  FLayout.Margin := LMargin;
end;

function TChartFigure.AddRadialBar(const AValues: TArray<Double>; const ALabels: TArray<string>;
  AMax: Double): TChartTrace;
begin
  Result := TChartTrace.Create('radialbar');
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);
  if AMax > 0 then
  begin
    Result.Base := [AMax];
  end;

  FData.Add(Result);
  FLayout.ShowAxes := False;
  FLayout.ShowLegend := False;
end;

function TChartFigure.AddFunnel(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('funnel');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGantt(const AStarts, AEnds, ARows: TArray<Double>; const AName: string;
  const ALabels: TArray<string>; const AMids: TArray<Double>): TChartTrace;
begin
  Result := TChartTrace.Create('gantt');
  Result.X := Copy(AStarts);
  Result.Finance.High := Copy(AEnds);
  Result.Y := Copy(ARows);
  Result.Headers := Copy(ALabels);
  Result.Finance.Low := Copy(AMids);
  Result.Name := AName;
  FData.Add(Result);
  // 축 범위는 호출자가 설정한다(명시 SetRange 를 덮어쓰지 않기 위해). 자동 범위가
  // 필요한 경로(어댑터)는 파서에서 SetRange 를 호출한다.
end;

function TChartFigure.AddHeatmap(const AZ: TArray<TArray<Double>>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('heatmap');
  Result.Z := AZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddBoxPlot(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('box');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  Result.Line.Color := Argb($FF333333);   // 상자 테두리·중앙값·수염
  FData.Add(Result);
end;

function TChartFigure.AddViolin(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('violin');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddPolar(const AThetaDeg, ARadius: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polar');
  Result.X := Copy(AThetaDeg);
  Result.Y := Copy(ARadius);
  Result.Name := AName;
  Result.Fill.Color := Argb($601F77B4);   // 반투명 채움 (격자가 비치게)
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddPolarBar(const AAngleIdx, AValues, ABase: TArray<Double>;
  AColor: TChartColor; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('polarbar');
  Result.X := Copy(AAngleIdx);   // 각도 카테고리 인덱스
  Result.Y := Copy(AValues);     // 막대 끝 반지름값(스택 누적)
  Result.Base := Copy(ABase);    // 막대 시작 반지름값
  Result.Name := AName;
  Result.Fill.Color := AColor;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGauge(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gauge');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  // 직접 API 는 반원(180°→0°) — 이 API 를 쓰는 '반원 게이지' 화면이 그 모양을 전제한다. ECharts 기본 270° 는 어댑터가 설정.
  Result.Gauge.StartAngleDeg := 180;
  Result.Gauge.EndAngleDeg := 0;
  Result.Gauge.Min := AMin;
  Result.Gauge.Max := AMax;
  Result.Gauge.Values := [AValue];
  if AName <> '' then
  begin
    Result.Gauge.Names := [AName];
  end;

  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGaugeCircular(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugecircular');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddGaugeLinear(AValue, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugelinear');
  Result.X := [AMin, AMax];
  Result.Y := [AValue];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBulletGauge(AMeasure, ATarget, AMin, AMax: Double; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('gaugebullet');
  Result.X := [AMin, AMax];
  Result.Y := [AMeasure, ATarget];
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIndicator(AValue: Double; const ATitle: string): TChartTrace;
begin
  Result := TChartTrace.Create('indicator');
  Result.Y := [AValue];
  Result.Name := ATitle;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIndicatorDelta(AValue, AReference: Double; const ATitle: string): TChartTrace;
begin
  Result := TChartTrace.Create('indicator');
  Result.Y := [AValue, AReference];
  Result.Name := ATitle;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCarpet(const AXGrid, AYGrid: TArray<TArray<Double>>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('carpet');
  Result.Z := AXGrid;       // X 격자
  Result.YGrid := AYGrid;   // Y 격자
  Result.Name := AName;
  // autorange 가 격자를 보도록 X/Y 에 평탄화해 채운다. 칸 수를 먼저 세어 한 번에 잡는다 —
  // 루프 안의 배열 연결은 칸 수의 제곱만큼 복사한다.
  var LTotal := 0;
  for var IA := 0 to High(AXGrid) do
  begin
    Inc(LTotal, Length(AXGrid[IA]));
  end;

  var LFlatX: TArray<Double>;
  var LFlatY: TArray<Double>;
  SetLength(LFlatX, LTotal);
  SetLength(LFlatY, LTotal);
  var LNx := 0;
  var LNy := 0;
  for var IA := 0 to High(AXGrid) do
  begin
    for var IB := 0 to High(AXGrid[IA]) do
    begin
      LFlatX[LNx] := AXGrid[IA][IB];
      Inc(LNx);
      if (IA <= High(AYGrid)) and (IB <= High(AYGrid[IA])) then
      begin
        LFlatY[LNy] := AYGrid[IA][IB];
        Inc(LNy);
      end;
    end;
  end;

  SetLength(LFlatY, LNy);
  Result.X := LFlatX;
  Result.Y := LFlatY;
  FData.Add(Result);
end;

function TChartFigure.AddTernary(const AA, AB, AC: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('ternary');
  Result.X := Copy(AA);
  Result.Y := Copy(AB);
  Result.U := Copy(AC);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTreemapTree(const AParents, AValues: TArray<Double>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('treemap');
  Result.X := Copy(AParents);   // 노드별 부모 인덱스(-1=루트) → 계층 렌더
  Result.Y := Copy(AValues);
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTreemap(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('treemap');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSunburst(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sunburst');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSunburstTree(const AParents, AValues: TArray<Double>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sunburst');
  Result.X := Copy(AParents);   // 노드별 부모 인덱스(-1=루트) → 계층 렌더
  Result.Y := Copy(AValues);    // 노드별 값(리프)
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddIcicle(const AValues: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('icicle');
  Result.Y := Copy(AValues);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddContour(const AZ: TArray<TArray<Double>>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('contour');
  Result.Z := AZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddImage(const APixels: TArray<TArray<TChartColor>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('image');
  Result.Image := APixels;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddTable(const AHeaders: TArray<string>;
  const ACells: TArray<TArray<string>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('table');
  Result.Headers := Copy(AHeaders);
  Result.Cells := ACells;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCalendar(const AValues: TArray<Double>;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('calendar');
  Result.Y := Copy(AValues);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBeeswarm(const APositions: TArray<Double>;
  const ADatasets: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('beeswarm');
  Result.X := Copy(APositions);
  Result.Z := ADatasets;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddDensity2D(const AX, AY: TArray<Double>; ABinsX, ABinsY: Integer;
  const AColorscale: string; const AName: string): TChartTrace;
begin
  var LNx := Max(1, ABinsX);
  var LNy := Max(1, ABinsY);
  var LCount := Min(Length(AX), Length(AY));

  // 주의: AddHistogram 과 같은 까닭으로 유한값만 보고, 폭은 반폭(값×0.5)으로 잰다.
  var LXMin := Infinity;
  var LXMax := NegInfinity;
  var LYMin := Infinity;
  var LYMax := NegInfinity;
  for var I := 0 to LCount - 1 do
  begin
    if not (IsFiniteValue(AX[I]) and IsFiniteValue(AY[I])) then
    begin
      Continue;
    end;

    LXMin := Min(LXMin, AX[I]);
    LXMax := Max(LXMax, AX[I]);
    LYMin := Min(LYMin, AY[I]);
    LYMax := Max(LYMax, AY[I]);
  end;

  if (LXMin > LXMax) or (LYMin > LYMax) then
  begin
    LXMin := 0;
    LXMax := 1;
    LYMin := 0;
    LYMax := 1;
  end;

  var LHx := (LXMax * 0.5 - LXMin * 0.5) / LNx;
  var LHy := (LYMax * 0.5 - LYMin * 0.5) / LNy;
  if not (LHx > 0) then
  begin
    LHx := 1;
  end;

  if not (LHy > 0) then
  begin
    LHy := 1;
  end;

  var LZ: TArray<TArray<Double>> := nil;
  SetLength(LZ, LNy);
  for var R := 0 to LNy - 1 do
  begin
    SetLength(LZ[R], LNx);
  end;

  for var I := 0 to LCount - 1 do
  begin
    if not (IsFiniteValue(AX[I]) and IsFiniteValue(AY[I])) then
    begin
      Continue;
    end;

    var LC := Trunc(EnsureRange((AX[I] * 0.5 - LXMin * 0.5) / LHx, 0.0, LNx - 1.0));
    var LR := Trunc(EnsureRange((AY[I] * 0.5 - LYMin * 0.5) / LHy, 0.0, LNy - 1.0));
    LZ[LR][LC] := LZ[LR][LC] + 1;
  end;

  Result := TChartTrace.Create('heatmap');
  Result.Z := LZ;
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddParallelCoords(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('parcoords');
  Result.Z := ADims;
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSplom(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('splom');
  Result.Z := ADims;
  Result.Headers := Copy(ALabels);
  Result.Marker.Color := Argb($FF1F77B4);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSankey(const ASources, ATargets, AValues: TArray<Double>;
  const ANodeLabels: TArray<string>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('sankey');
  Result.X := Copy(ASources);
  Result.Y := Copy(ATargets);
  Result.U := Copy(AValues);
  Result.Headers := Copy(ANodeLabels);
  Result.Name := AName;
  Result.Orientation := cpoHorizontal;   // 기본 좌→우 흐름(vertical 은 어댑터가 설정)
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSmith(const AResistance, AReactance: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('smith');
  Result.X := Copy(AResistance);
  Result.Y := Copy(AReactance);
  Result.Marker.Color := Argb($FFD62728);
  Result.Marker.Size := 8;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

// 가격 시계열의 min/max 에 패딩을 더한 Y range
procedure SetPriceRange(ALayout: TChartLayout; const APrices: TArray<Double>);
begin
  // ±Inf 가 섞이면 축 범위가 Inf 가 되어 축 전체가 사라진다 — 유한값만 본다.
  var LMin := Infinity;
  var LMax := NegInfinity;
  for var LV in APrices do
  begin
    if IsFiniteValue(LV) then
    begin
      LMin := Min(LMin, LV);
      LMax := Max(LMax, LV);
    end;
  end;

  if LMin > LMax then
  begin
    LMin := 0;
    LMax := 1;
  end;

  var LPad := (LMax - LMin) * 0.05;
  if LPad <= 0 then
  begin
    LPad := 1;
  end;

  ALayout.YAxis.SetRange(LMin - LPad, LMax + LPad);
end;

function TChartFigure.AddRenko(const APrices: TArray<Double>; ABoxSize: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('renko');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := ABoxSize;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(RenkoBricks(APrices, ABoxSize));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddKagi(const APrices: TArray<Double>; AReversal: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('kagi');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := AReversal;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(KagiLines(APrices, AReversal));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddPointFigure(const APrices: TArray<Double>; ABoxSize: Double;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('pointfigure');
  Result.Y := Copy(APrices);
  Result.Finance.BoxSize := ABoxSize;
  Result.Name := AName;
  FData.Add(Result);

  var LCount := Length(PointFigureColumns(APrices, ABoxSize));
  FLayout.XAxis.SetRange(-1, LCount);
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddEquiVolume(const AOpen, AHigh, ALow, AClose, AVolume: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('equivolume');
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Finance.Volume := Copy(AVolume);
  Result.Name := AName;
  FData.Add(Result);

  SetPriceRange(FLayout, AHigh);
  var LMinL := Infinity;
  for var LV in ALow do
  begin
    if not IsNan(LV) then
    begin
      LMinL := Min(LMinL, LV);
    end;
  end;

  if not IsInfinite(LMinL) then
  begin
    FLayout.YAxis.SetRange(LMinL - 1, FLayout.YAxis.RangeMax);
  end;
end;

function TChartFigure.AddDarvas(const APrices: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('darvas');
  Result.Y := Copy(APrices);
  Result.Name := AName;
  FData.Add(Result);

  FLayout.XAxis.SetRange(-1, Length(APrices));
  SetPriceRange(FLayout, APrices);
end;

function TChartFigure.AddOHLC(const AX, AOpen, AHigh, ALow, AClose: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('ohlc');
  Result.X := Copy(AX);
  Result.Finance.Open := Copy(AOpen);
  Result.Finance.High := Copy(AHigh);
  Result.Finance.Low := Copy(ALow);
  Result.Finance.Close := Copy(AClose);
  Result.Name := AName;
  FData.Add(Result);
end;

function TChartFigure.AddParallelCategories(const ADims: TArray<TArray<Double>>;
  const ALabels: TArray<string>; const AName: string; const ACategories: TArray<TArray<string>>): TChartTrace;
begin
  Result := TChartTrace.Create('parcats');
  Result.Z := ADims;
  Result.Cells := Copy(ACategories);
  Result.Headers := Copy(ALabels);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddSurface3D(const AZ: TArray<TArray<Double>>;
  const AX, AY: TArray<Double>; const AColorscale, AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('surface');
  Result.Z := AZ;
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddScatter3D(const AX, AY, AZ: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('scatter3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBubble3D(const AX, AY, AZ, ASizes: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := AddScatter3D(AX, AY, AZ, AName);
  Result.Marker.SizeArray := Copy(ASizes);
end;

function TChartFigure.AddLine3D(const AX, AY, AZ: TArray<Double>; const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('line3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddMesh3D(const AX, AY, AZ, AFaceI, AFaceJ, AFaceK: TArray<Double>;
  const AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('mesh3d');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.U := Copy(AFaceI);
  Result.V := Copy(AFaceJ);
  Result.W := Copy(AFaceK);
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddBar3D(const AZ: TArray<TArray<Double>>; const AName: string): TChartTrace;
begin
  // 비스택 — 바닥 0 기준(base 없음).
  Result := AddBar3D(AZ, TArray<TArray<Double>>(nil), AName);
end;

function TChartFigure.AddBar3D(const AZ: TArray<TArray<Double>>;
  const AColors: TArray<TArray<TChartColor>>; const AName: string): TChartTrace;
begin
  Result := AddBar3D(AZ, TArray<TArray<Double>>(nil), AName);   // 지오메트리(바닥 0)
  // 정점별 색 — AddBar3D 와 동일 순회(유효 셀만, 셀당 8정점)로 정렬해 Marker.ColorArray 채움.
  var LVCol: TArray<TChartColor>;
  SetLength(LVCol, Length(Result.X));
  var LVn := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      if IsNan(AZ[R][C]) then
      begin
        Continue;
      end;

      var LClr := Argb(0);
      if (R <= High(AColors)) and (C <= High(AColors[R])) then
      begin
        LClr := AColors[R][C];
      end;

      for var VI := 0 to 7 do
      begin
        LVCol[LVn + VI] := LClr;
      end;

      Inc(LVn, 8);
    end;
  end;

  Result.Marker.ColorArray := LVCol;
end;

function TChartFigure.AddBar3D(const AZ, ABaseZ: TArray<TArray<Double>>; const AName: string): TChartTrace;
const
  LGap = 0.15;   // 셀 간 간격(반)
  // 큐브 삼각형 면(윗면+4측면, 바닥 제외). 음영은 양면이라 winding 무관.
  LFACES: array[0..29] of Integer = (
    4, 5, 6,  4, 6, 7,     // top
    0, 1, 5,  0, 5, 4,     // front (y0)
    1, 2, 6,  1, 6, 5,     // right (x1)
    2, 3, 7,  2, 7, 6,     // back  (y1)
    3, 0, 4,  3, 4, 7);    // left  (x0)
  // 큐브 8 꼭짓점의 x/y 단위 좌표(0=min, 1=max)
  LXS: array[0..7] of Double = (0, 1, 1, 0, 0, 1, 1, 0);
  LYS: array[0..7] of Double = (0, 0, 1, 1, 0, 0, 1, 1);
begin
  Result := TChartTrace.Create('mesh3d');

  // 유효 셀 수를 먼저 세서 정확히 선할당 — 루프 내 배열 연결(+)은 셀 수 제곱의 복사 비용.
  var LCells := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      if not IsNan(AZ[R][C]) then
      begin
        Inc(LCells);
      end;
    end;
  end;

  var LVx: TArray<Double>;
  var LVy: TArray<Double>;
  var LVz: TArray<Double>;
  var LFi: TArray<Double>;
  var LFj: TArray<Double>;
  var LFk: TArray<Double>;
  SetLength(LVx, LCells * 8);
  SetLength(LVy, LCells * 8);
  SetLength(LVz, LCells * 8);
  SetLength(LFi, LCells * 10);
  SetLength(LFj, LCells * 10);
  SetLength(LFk, LCells * 10);

  var LVn := 0;
  var LFn := 0;
  for var R := 0 to High(AZ) do
  begin
    for var C := 0 to High(AZ[R]) do
    begin
      var LH := AZ[R][C];
      if IsNan(LH) then
      begin
        Continue;
      end;

      var LX0 := C + LGap;
      var LX1 := C + 1 - LGap;
      var LY0 := R + LGap;
      var LY1 := R + 1 - LGap;
      var LBaseIdx := LVn;   // 이 큐브의 첫 정점 인덱스

      // 스택 바닥 오프셋 — ABaseZ[R][C](없거나 NaN 이면 0). 윗면 = 바닥 + 높이.
      var LZ0 := 0.0;
      if (R <= High(ABaseZ)) and (C <= High(ABaseZ[R])) and (not IsNan(ABaseZ[R][C])) then
      begin
        LZ0 := ABaseZ[R][C];
      end;

      var LZ1 := LZ0 + LH;

      // 8 꼭짓점: 바닥 0..3(z=LZ0), 윗면 4..7(z=LZ1)
      for var VI := 0 to 7 do
      begin
        LVx[LVn + VI] := LX0 + LXS[VI] * (LX1 - LX0);
        LVy[LVn + VI] := LY0 + LYS[VI] * (LY1 - LY0);
        if VI < 4 then
        begin
          LVz[LVn + VI] := LZ0;
        end
        else
        begin
          LVz[LVn + VI] := LZ1;
        end;
      end;

      Inc(LVn, 8);

      for var T := 0 to 9 do
      begin
        LFi[LFn] := LBaseIdx + LFACES[T * 3];
        LFj[LFn] := LBaseIdx + LFACES[T * 3 + 1];
        LFk[LFn] := LBaseIdx + LFACES[T * 3 + 2];
        Inc(LFn);
      end;
    end;
  end;

  Result.X := LVx;
  Result.Y := LVy;
  Result.ZValues := LVz;
  Result.U := LFi;
  Result.V := LFj;
  Result.W := LFk;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;

function TChartFigure.AddCone3D(const AX, AY, AZ, AU, AV, AW: TArray<Double>;
  const AColorscale, AName: string): TChartTrace;
begin
  Result := TChartTrace.Create('cone');
  Result.X := Copy(AX);
  Result.Y := Copy(AY);
  Result.ZValues := Copy(AZ);
  Result.U := Copy(AU);
  Result.V := Copy(AV);
  Result.W := Copy(AW);
  Result.Colorscale := AColorscale;
  Result.Name := AName;
  FData.Add(Result);
  FLayout.ShowAxes := False;
end;
{$ENDREGION}

end.
