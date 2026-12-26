/// <summary>렌더링 파이프라인 — Prepare(autorange) → Scale → Render 오케스트레이션 (Phase 1 최소).
/// 트레이스 렌더러는 IChartTraceRenderer 로 레지스트리에 등록 — 코어 무수정 확장.</summary>
unit Charting.Pipeline;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Charting.Types,
  Charting.Scale,
  Charting.Trace,
  Charting.Figure,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>custom 트레이스 축 도메인 계산 훅 — renderItem 데이터(preamble 생성 포함)를
  /// 평가해 x/y 도메인을 돌려준다. 플랫폼은 설정하지 않는다(custom 시리즈의 자바스크립트를 실행하지 않음).
  /// autorange 가 custom 트레이스의 실제 값 범위를 축에 반영하는 데 쓴다. False=계산 불가(polar 등).</summary>
  TChartCustomDomainProc = function(const ATrace: TChartTrace;
    out AMinX, AMaxX, AMinY, AMaxY: Double): Boolean;

var
  /// <summary>custom 도메인 계산 훅. nil 이면(엔진 미탑재) custom 축은 플레이스홀더.</summary>
  GCustomDomainProc: TChartCustomDomainProc = nil;

type
  /// <summary>트레이스 위에 적을 글 1개. Y 는 글자 위쪽.</summary>
  TChartTopText = record
    Text: string;
    X: Single;
    Y: Single;
    Color: TChartColor;
    Align: TChartTextAlign;
    FontSize: Single;
  end;

  /// <summary>파이프라인 산출물 — 트레이스 렌더러가 받는 컨텍스트.
  /// 스케일 객체는 파이프라인(RenderPlot)이 생성·해제하며 컨텍스트는 참조만 보유한다
  /// — 렌더러가 스케일을 해제하거나 렌더 후에 보관하면 안 된다.</summary>
  TChartRenderContext = class
  private
    FTopTexts: TArray<TChartTopText>;
    FXCategories: TArray<string>;
    FYCategories: TArray<string>;
    FAnimPhase: Single;
    FBarGroupCount: Integer;
    FBarGroupIndex: Integer;
    FLabelColor: TChartColor;
    FFontName: string;
    FRevealFrac: Single;
    FPlotRect: TRectF;
    FBaseRect: TRectF;
    FXScale: TChartScale;
    FXScaleTop: TChartScale;
    FXTicks: TArray<TChartTick>;
    FXTicksTop: TArray<TChartTick>;
    FYScale: TChartScale;
    FYScaleRight: TChartScale;
    FYTicks: TArray<TChartTick>;
    FYTicksRight: TArray<TChartTick>;
  public
    /// <summary>애니메이션 위상 0..1 순환(effectScatter 등). 정적 렌더면 0.</summary>
    property AnimPhase: Single read FAnimPhase write FAnimPhase;
    /// <summary>라인/영역 그리기 진행률 0..1(왼→오 reveal). 1=완전히 그림(기본).</summary>
    property RevealFrac: Single read FRevealFrac write FRevealFrac;
    /// <summary>그룹 막대: 한 범주에 나란히 설 자리의 수(1=그룹 없음). 쌓은 막대는 묶음마다 한 자리.</summary>
    property BarGroupCount: Integer read FBarGroupCount write FBarGroupCount;
    /// <summary>그룹 막대: 현재 트레이스의 슬롯 인덱스(0..BarGroupCount-1).</summary>
    property BarGroupIndex: Integer read FBarGroupIndex write FBarGroupIndex;
    /// <summary>라벨 텍스트 색(레이아웃 LabelColor). pie 슬라이스 라벨 등 트레이스 내 텍스트용.</summary>
    property LabelColor: TChartColor read FLabelColor write FLabelColor;
    /// <summary>트레이스 내 라벨 폰트 패밀리(레이아웃 LabelFontName 주입). 렌더러는 하드코딩 대신 이걸 쓴다.</summary>
    property FontName: string read FFontName write FFontName;
    /// <summary>플롯 영역 사각형(픽셀).</summary>
    property PlotRect: TRectF read FPlotRect write FPlotRect;
    /// <summary>이 plot 이 축·제목과 함께 차지하는 사각형(픽셀).</summary>
    property BaseRect: TRectF read FBaseRect write FBaseRect;
    /// <summary>현재 트레이스용 수평 스케일(렌더 루프에서 트레이스 축에 맞춰 교체됨).</summary>
    property XScale: TChartScale read FXScale write FXScale;
    /// <summary>수평축 틱 목록.</summary>
    property XTicks: TArray<TChartTick> read FXTicks write FXTicks;
    /// <summary>현재 트레이스용 수직 스케일.</summary>
    property YScale: TChartScale read FYScale write FYScale;
    /// <summary>수직축 틱 목록.</summary>
    property YTicks: TArray<TChartTick> read FYTicks write FYTicks;
    /// <summary>상단 보조축 스케일/틱 (미사용 시 nil).</summary>
    property XScaleTop: TChartScale read FXScaleTop write FXScaleTop;
    /// <summary>상단 보조축 틱 목록.</summary>
    property XTicksTop: TArray<TChartTick> read FXTicksTop write FXTicksTop;
    /// <summary>우측 보조축 스케일/틱 (미사용 시 nil).</summary>
    property YScaleRight: TChartScale read FYScaleRight write FYScaleRight;
    /// <summary>우측 보조축 틱 목록.</summary>
    property YTicksRight: TArray<TChartTick> read FYTicksRight write FYTicksRight;
    /// <summary>X 축이 범주 축이면 그 이름들, 아니면 nil.</summary>
    property XCategories: TArray<string> read FXCategories write FXCategories;
    /// <summary>Y 축이 범주 축이면 그 이름들, 아니면 nil.</summary>
    property YCategories: TArray<string> read FYCategories write FYCategories;

    /// <summary>트레이스를 모두 그린 뒤 맨 위에 적을 글을 맡긴다 — 뒤에 그리는 트레이스가 덮지 않고,
    /// plot 에서 잘리지도 않는다.</summary>
    procedure AddTopText(const AText: TChartTopText);
    /// <summary>맡은 글들.</summary>
    property TopTexts: TArray<TChartTopText> read FTopTexts;
  end;

  /// <summary>트레이스 렌더러 계약 — 타입별 1개, 레지스트리에 등록.</summary>
  IChartTraceRenderer = interface
    ['{F3A9C7E1-52D4-4B68-8E0A-9C1F6D283B45}']
    /// <summary>스케일 확정 후 캔버스에 렌더.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

  /// <summary>트레이스 타입의 축/범례/애니 동작 특성 — 렌더러 등록 시 함께 선언한다.
  /// 파이프라인·범례·차트는 타입 문자열 하드코딩 대신 이 trait 를 질의한다
  /// (신규 렌더러가 코어 수정 없이 축 동작을 선언하는 계약).</summary>
  TChartTraceTrait = (
    /// <summary>비-cartesian(파이/게이지/계층/네트워크/지도) — x/y 값이 autorange 에 기여하지 않음.</summary>
    cptNonCartesian,
    /// <summary>막대형 — 값축 0 기준선 포함, 위치축 반폭 패딩, 세로·비누적이면 그룹 슬롯 배정.</summary>
    cptBarLike,
    /// <summary>Z 격자(행×열)가 좌표 도메인(heatmap/contour) — X/Y 가 있으면 그 좌표로, 없으면 인덱스로 축 범위를 넓힌다.
    /// 격자점 범위([C0, C(N-1)])이고, cptGridCells 를 함께 선언하면 칸 바깥 경계까지다.</summary>
    cptGridDomain,
    /// <summary>cptGridDomain 의 격자가 칠하는 칸이다(heatmap) — X/Y 는 칸 중심(칸 수와 같은 개수) 또는 경계(하나 더).
    /// 축 범위가 바깥 칸의 반 칸까지 들어간다.</summary>
    cptGridCells,
    /// <summary>High/Low 배열이 값(Y)축 도메인에 기여(candlestick/ohlc/equivolume).</summary>
    cptHighLowDomain,
    /// <summary>위치축 X[i]±0.6 밴드 + 값축 Z 그룹값이 도메인에 기여(box/violin/beeswarm).</summary>
    cptBandDomain,
    /// <summary>Y 가 증분(waterfall) — 값축 도메인은 증분이 아니라 막대가 놓이는 누계의 시작과 끝이다.</summary>
    cptCumulativeDomain,
    /// <summary>Base 가 띠 아래쪽의 절대 위치(area) — 없으면 Y 를 Base 위에 쌓는 길이로 본다(누적 막대).</summary>
    cptAbsoluteBase,
    /// <summary>X/Y 가 비어 있으면 엔진 훅(GCustomDomainProc)으로 도메인 계산(custom).</summary>
    cptCustomDomain,
    /// <summary>범례 스와치 색 = Fill.Color(막대/영역형). 없으면 Mode 에 따라 Marker/Line 색.</summary>
    cptFilledSwatch,
    /// <summary>범례를 트레이스가 아닌 항목(Headers)별로 확장(pie/funnel 슬라이스).</summary>
    cptItemLegend,
    /// <summary>순환 애니메이션 타이머 필요(effectscatter).</summary>
    cptCycleAnimation
  );
  /// <summary>trait 집합.</summary>
  TChartTraceTraits = set of TChartTraceTrait;

  /// <summary>TraceType 문자열 → 렌더러/trait 매핑. 트레이스 유닛이 initialization 에서 자가 등록.</summary>
  TChartTraceRegistry = class
  strict private
    class var GRenderers: TDictionary<string, IChartTraceRenderer>;
    class var GTraits: TDictionary<string, TChartTraceTraits>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>타입의 렌더러. 미등록 타입은 nil.</summary>
    class function  Find(const ATraceType: string): IChartTraceRenderer;
    /// <summary>타입이 해당 trait 를 선언했는지. 미등록 타입은 False(기본 cartesian 취급).</summary>
    class function  HasTrait(const ATraceType: string; ATrait: TChartTraceTrait): Boolean;
    /// <summary>타입에 렌더러와 trait 을 등록한다. 같은 타입을 재등록하면 렌더러가 교체된다.
    /// 주의: ATraits 를 생략(또는 []) 하면 이미 등록된 trait 가 그대로 남는다. 비우려면 명시적으로 새 집합을 넘긴다.</summary>
    class procedure RegisterRenderer(const ATraceType: string; const ARenderer: IChartTraceRenderer;
      ATraits: TChartTraceTraits = []);
    /// <summary>AModule(패키지)에 든 렌더러를 모두 뺀다. 등록표는 이 패키지에 있어, 렌더러를 등록한 다른 패키지가
    /// 내려간 뒤에도 남는다.</summary>
    class procedure UnregisterModule(AModule: HMODULE);
    /// <summary>타입의 trait 집합. 미등록 타입은 [].</summary>
    class function  TraitsOf(const ATraceType: string): TChartTraceTraits;
    /// <summary>미등록 타입을 ChartWarn 으로 알린다 — 타입당 1회(렌더 프레임마다 반복 방지).
    /// 시리즈 유닛 uses 누락 시 트레이스가 조용히 사라지는 것을 가시화.</summary>
    class procedure WarnUnregistered(const ATraceType: string);
  end;

  /// <summary>축 도메인 1개 — TChartPlotInfo 의 주/보조축 선택 결과(픽셀↔도메인 변환 파라미터).</summary>
  TChartAxisDomain = record
    Min: Double;
    Max: Double;
    AxisType: TChartAxisType;
  end;

  /// <summary>렌더 후 plot 영역·확정 range — 인터랙션의 픽셀↔도메인 변환에 사용.
  /// 축 종류(로그 보간)와 보조축(상단 X/우측 Y) 도메인을 포함해 이중축·로그축에서도
  /// 호버/줌 앵커가 렌더와 같은 매핑을 쓴다.</summary>
  /// <summary>그려진 범례 항목 하나의 자리 — 눌러서 시리즈를 고를 때 쓴다.</summary>
  TChartLegendSpot = record
    Rect: TRectF;
    /// <summary>그 항목이 가리키는 트레이스의 Data 인덱스.</summary>
    TraceIndex: Integer;
    /// <summary>파이·깔때기처럼 조각이 항목이면 그 조각의 번호, 트레이스가 항목이면 -1.</summary>
    ItemIndex: Integer;
  end;

  TChartPlotInfo = record
    PlotRect: TRectF;
    XMin: Double;
    XMax: Double;
    YMin: Double;
    YMax: Double;
    Valid: Boolean;
    // 축 종류 — cpatLog 면 픽셀↔도메인 변환에 log10 보간 필요(선형 보간은 위치가 틀어짐)
    XAxisType: TChartAxisType;
    YAxisType: TChartAxisType;
    // Inverse(위가 최솟값) Y 축 — DomainY 가 Min/Max 를 바꿔 돌려주므로 픽셀↔도메인 변환이 렌더와 같은 방향이 된다
    YInverse: Boolean;
    YRightInverse: Boolean;
    // 보조축 도메인 — 보조축 배정 트레이스(HAxis=chaTop/VAxis=cvaRight)의 히트테스트용
    HasXTop: Boolean;
    XTopMin: Double;
    XTopMax: Double;
    XTopAxisType: TChartAxisType;
    HasYRight: Boolean;
    YRightMin: Double;
    YRightMax: Double;
    YRightAxisType: TChartAxisType;
    // dataZoom 슬라이더 지오메트리 — TChart 가 드래그 히트테스트에 사용.
    HasSlider: Boolean;
    SliderRect: TRectF;
    SliderWinL: Single;   // 선택 창 좌측 픽셀 X
    SliderWinR: Single;   // 선택 창 우측 픽셀 X
    // 막대가 선 자리(트레이스의 Data 인덱스별) — 막대 몸통의 히트테스트용. 막대가 아닌 트레이스의 값은 뜻이 없다.
    BarSlots: TArray<Integer>;
    BarSlotCounts: TArray<Integer>;
    // 그려진 범례 항목들. 범례가 없으면 비어 있다.
    Legend: TArray<TChartLegendSpot>;
    // 제목과 부제의 글이 놓인 자리. 없으면 빈 사각형.
    TitleRect: TRectF;
    SubtitleRect: TRectF;

    /// <summary>X 축 도메인 선택 — ATopAxis=True 이고 보조축이 있으면 상단축, 아니면 기본축.
    /// 주/보조 폴백 규칙을 한 곳에 고정(호출부 복붙 방지).</summary>
    function DomainX(ATopAxis: Boolean): TChartAxisDomain;
    /// <summary>Y 축 도메인 선택 — ARightAxis=True 이고 보조축이 있으면 우측축, 아니면 기본축.</summary>
    /// <remarks>주의: Inverse 축이면 <c>Min</c> 이 도메인 최댓값, <c>Max</c> 가 최솟값이다 — 결과는 「plot 아래 끝의 값
    ///   → 위 끝의 값」이라 아래→위 선형 보간을 그대로 쓰면 렌더와 같은 자리가 된다. 범위로 쓸 때는 정렬해서 쓴다.</remarks>
    function DomainY(ARightAxis: Boolean): TChartAxisDomain;
  end;

  /// <summary>figure → 캔버스 렌더 진입점.</summary>
  TChartPipeline = class
  public
    /// <summary>
    ///   figure 를 (AWidth×AHeight) 표면에 렌더. 호출자가 BeginDraw/EndDraw 를 감싼다.
    ///   AutoRange 축은 데이터 범위로 계산해 axis spec 에 되써넣는다.
    ///   반환값은 plot 영역과 확정된 X/Y range (인터랙션용).
    /// </summary>
    /// <param name="AEmphasisIndex">호버 강조 대상 트레이스의 Data 인덱스(-1=없음).
    ///   지정 시 해당 트레이스는 선을 굵게, 나머지는 알파를 낮춰 흐리게 그린다(ECharts focus:'series').</param>
    class function Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      AWidth, AHeight: Single; AAnimPhase: Single = 0;
      AEmphasisIndex: Integer = -1; AReveal: Single = 1.0): TChartPlotInfo;
    /// <summary>plot 하나를 ABase 안에 그린다. 배경을 지우지 않고 제목과 범례도 그리지 않는다.</summary>
    class function RenderAt(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF): TChartPlotInfo;
    /// <summary>RenderAt 이 plot 을 놓을 자리와 축의 범위. 아무것도 그리지 않는다.</summary>
    class function MeasureAt(AFigure: TChartFigure; const ACanvas: TCanvasBase; const ABase: TRectF): TChartPlotInfo;
  strict private
    /// <summary>단일 plot 을 ABase 사각형(픽셀) 안에 렌더. 멀티그리드에서 서브플롯마다 호출된다.
    /// AClearBg=배경 지우기(첫 호출만), ADrawDecor=제목/범례 그리기(멀티그리드는 전역에서 별도).</summary>
    class function RenderPlot(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      const ABase: TRectF; AClearBg, ADrawDecor: Boolean;
      AAnimPhase: Single; AEmphasisIndex: Integer; AReveal: Single; AMeasureOnly: Boolean = False): TChartPlotInfo;
    /// <summary>멀티그리드 — SubPlots 각각을 세로 밴드에 렌더 + 전역 제목/범례.</summary>
    class function RenderMultiGrid(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      AWidth, AHeight: Single; AAnimPhase: Single): TChartPlotInfo;
    /// <summary>dataZoom 슬라이더를 ARect 에 렌더(트랙+미니 프리뷰+선택 창+핸들). AInfo 에 지오메트리 기록.</summary>
    class procedure DrawSlider(const ACanvas: TCanvasBase; const ARect: TRectF;
      ATrace: TChartTrace; AStart, AEnd: Double; var AInfo: TChartPlotInfo);
  end;

implementation

{$REGION 'uses'}
uses
  Charting.TimeScale,
  Charting.Color,
  Charting.Stats,
  Charting.Traces.Common,  // IsFinite — 유한값 판정은 한 곳에 둔다(render·traces 공용)
  Charting.Axis,    // 인터페이스 순환 회피 — Charting.Axis 가 본 유닛의 타입을 interface 에서 사용
  Charting.Legend,
  Charting.Marks,
  Charting.Decor;
{$ENDREGION}

// 축의 틱: 정해 준 것(Ticks) 가운데 도메인 안의 것, 없으면 scale 이 고른 것
function TicksOf(AAxis: TChartAxisSpec; AScale: TChartScale; ATarget: Integer): TArray<TChartTick>;
begin
  if AAxis.Ticks = nil then
  begin
    Exit(AScale.Ticks(ATarget));
  end;

  Result := nil;
  for var LTick in AAxis.Ticks do
  begin
    if (LTick.Value >= AScale.DomainMin) and (LTick.Value <= AScale.DomainMax) then
    begin
      Result := Result + [LTick];
    end;
  end;
end;

// 숫자(선형) 축 틱 라벨 포맷. 모든 주틱에 같은 포맷을 일관 적용한다:
//  - 명시 포맷(TickFormat)이 있으면 그대로.
//  - 없으면 단위 적용 후 값에 소수부가 있으면 '#,##0.00', 정수면 '#,##0' (라벨 혼용 방지).
//  - cptuAuto 단위는 축 전체 최댓값으로 한 번만 정해 모든 틱에 동일 적용(900K/1M 혼용 방지).
procedure ApplyTickFormat(var ATicks: TArray<TChartTick>; AAxis: TChartAxisSpec);
begin
  // 직접 정한 틱은 글도 정한 것이다
  if (AAxis.AxisType <> cpatLinear) or (AAxis.Ticks <> nil) then
  begin
    Exit;
  end;

  // 1) 단위(자동이면 구체 단위로 확정)
  var LUnit := AAxis.TickUnit;
  if LUnit = cptuAuto then
  begin
    var LMax := 0.0;
    for var I := 0 to High(ATicks) do
    begin
      if (not ATicks[I].IsMinor) and (Abs(ATicks[I].Value) > LMax) then
      begin
        LMax := Abs(ATicks[I].Value);
      end;
    end;

    if LMax >= 1.0e9 then
    begin
      LUnit := cptuBillion;
    end
    else
    if LMax >= 1.0e6 then
    begin
      LUnit := cptuMillion;
    end
    else
    if LMax >= 1.0e3 then
    begin
      LUnit := cptuThousand;
    end
    else
    begin
      LUnit := cptuNone;
    end;
  end;

  var LDivisor := 1.0;
  case LUnit of
    cptuThousand:
      LDivisor := 1.0e3;
    cptuMillion:
      LDivisor := 1.0e6;
    cptuBillion:
      LDivisor := 1.0e9;
  end;

  // 2) 마스크 — 명시 없으면 소수 여부로 일관 결정(단위 적용 후 값 기준)
  var LMask := AAxis.TickFormat;
  if LMask = '' then
  begin
    var LFractional := False;
    for var I := 0 to High(ATicks) do
    begin
      if not ATicks[I].IsMinor then
      begin
        // 주의: Round 는 Int64 범위(약 9.2e18) 밖에서 예외 없이 Int64 최솟값을 낸다 — 그러면 아주 큰 정수 틱이
        //   「소수 있음」으로 판정돼 라벨에 .00 이 붙는다. 그 크기는 이미 정수다.
        var LScaled := ATicks[I].Value / LDivisor;
        if (Abs(LScaled) < 1.0e15) and (Abs(LScaled - Round(LScaled)) > 1.0e-9) then
        begin
          LFractional := True;
          Break;
        end;
      end;
    end;

    if LFractional then
    begin
      LMask := '#,##0.00';
    end
    else
    begin
      LMask := '#,##0';
    end;
  end;

  // 3) 모든 주틱에 동일 포맷 적용
  for var I := 0 to High(ATicks) do
  begin
    if not ATicks[I].IsMinor then
    begin
      ATicks[I].Text := FormatAxisValue(ATicks[I].Value, LMask, LUnit);
    end;
  end;
end;

procedure TChartRenderContext.AddTopText(const AText: TChartTopText);
begin
  FTopTexts := FTopTexts + [AText];
end;

// 값 라벨용 정수 표기. 주의: IntToStr(Round(x)) 는 NaN·무한대·Int64 밖에서 예외 없이 Int64 최솟값
// (-9223372036854775808)을 라벨로 낸다 — 결측은 빈 글, 큰 값은 지수 표기로 적는다.
function FormatRounded(AValue: Double): string;
begin
  if IsNan(AValue) or IsInfinite(AValue) then
  begin
    Exit('');
  end;

  if Abs(AValue) < 1.0e15 then
  begin
    Exit(IntToStr(Round(AValue)));
  end;

  Result := FormatFloat('0.###E+0', AValue);
end;

// 축 타입에 맞는 스케일 생성 (category 는 trace 라벨이 필요해 Phase 1 파이프라인 미지원 → linear)
function CreateScaleFor(AAxisType: TChartAxisType): TChartScale;
begin
  case AAxisType of
    cpatLog:
      begin
        Result := TChartLogScale.Create;
      end;

    cpatDate:
      begin
        Result := TChartDateScale.Create;
      end;

    cpatCategory:
      begin
        Result := TChartCategoryScale.Create;
      end;

  else
    begin
      Result := TChartLinearScale.Create;
    end;
  end;
end;

{$REGION 'TChartPlotInfo'}
function TChartPlotInfo.DomainX(ATopAxis: Boolean): TChartAxisDomain;
begin
  if ATopAxis and HasXTop then
  begin
    Result.Min := XTopMin;
    Result.Max := XTopMax;
    Result.AxisType := XTopAxisType;
  end
  else
  begin
    Result.Min := XMin;
    Result.Max := XMax;
    Result.AxisType := XAxisType;
  end;
end;

function TChartPlotInfo.DomainY(ARightAxis: Boolean): TChartAxisDomain;
begin
  var LInverse: Boolean;
  if ARightAxis and HasYRight then
  begin
    Result.Min := YRightMin;
    Result.Max := YRightMax;
    Result.AxisType := YRightAxisType;
    LInverse := YRightInverse;
  end
  else
  begin
    Result.Min := YMin;
    Result.Max := YMax;
    Result.AxisType := YAxisType;
    LInverse := YInverse;
  end;

  if LInverse then
  begin
    var LTmp := Result.Min;
    Result.Min := Result.Max;
    Result.Max := LTmp;
  end;
end;
{$ENDREGION}

{$REGION 'TChartTraceRegistry'}
class constructor TChartTraceRegistry.Create;
begin
  GRenderers := TDictionary<string, IChartTraceRenderer>.Create;
  GTraits := TDictionary<string, TChartTraceTraits>.Create;
end;

class destructor TChartTraceRegistry.Destroy;
begin
  FreeAndNil(GTraits);
  FreeAndNil(GRenderers);
end;

class function TChartTraceRegistry.Find(const ATraceType: string): IChartTraceRenderer;
begin
  if not GRenderers.TryGetValue(ATraceType, Result) then
  begin
    Result := nil;
  end;
end;

class function TChartTraceRegistry.HasTrait(const ATraceType: string;
  ATrait: TChartTraceTrait): Boolean;
begin
  Result := ATrait in TraitsOf(ATraceType);
end;

class procedure TChartTraceRegistry.RegisterRenderer(const ATraceType: string;
  const ARenderer: IChartTraceRenderer; ATraits: TChartTraceTraits);
begin
  GRenderers.AddOrSetValue(ATraceType, ARenderer);
  // 재등록(렌더러 교체) 시 trait 인자를 생략하면 기존 trait 를 유지한다 —
  // 기본값 [] 가 기존 축/범례 동작(cptBarLike 등)을 조용히 지우는 footgun 방지.
  // trait 를 실제로 비우려면 교체 렌더러 등록 시 명시적으로 전달할 새 집합을 설계하라.
  if (ATraits <> []) or (not GTraits.ContainsKey(ATraceType)) then
  begin
    GTraits.AddOrSetValue(ATraceType, ATraits);
  end;
end;

class procedure TChartTraceRegistry.UnregisterModule(AModule: HMODULE);
begin
  for var LType in GRenderers.Keys.ToArray do
  begin
    if FindClassHInstance((GRenderers[LType] as TObject).ClassType) = AModule then
    begin
      GRenderers.Remove(LType);
      GTraits.Remove(LType);
    end;
  end;
end;

class function TChartTraceRegistry.TraitsOf(const ATraceType: string): TChartTraceTraits;
begin
  if not GTraits.TryGetValue(ATraceType, Result) then
  begin
    Result := [];
  end;
end;

class procedure TChartTraceRegistry.WarnUnregistered(const ATraceType: string);
begin
  ChartWarnOnce('renderer2d:' + ATraceType,
    Format('렌더러 미등록 트레이스 타입 ''%s'' — 트레이스가 그려지지 않습니다(시리즈 유닛 uses 누락 여부 확인)', [ATraceType]));
end;
{$ENDREGION}

{$REGION 'TChartPipeline'}
// 트레이스가 (AUseX, ASecondary)로 지정된 축에 속하는지
function TraceOnAxis(ATrace: TChartTrace; AUseX, ASecondary: Boolean): Boolean;
begin
  // 비-cartesian(파이/게이지/레이더/계층/네트워크/지도)은 x/y 값축에 기여하지 않는다
  // — 이들의 값이 autorange 에 섞여 축이 부풀고 막대/선이 눌리는 것을 방지.
  // 판정은 렌더러가 등록 시 선언한 trait(cptNonCartesian)로 — 타입 문자열 하드코딩 금지.
  if TChartTraceRegistry.HasTrait(ATrace.TraceType, cptNonCartesian) then
  begin
    Result := False;
    Exit;
  end;

  if AUseX then
  begin
    Result := (ATrace.HAxis = chaTop) = ASecondary;
  end
  else
  begin
    Result := (ATrace.VAxis = cvaRight) = ASecondary;
  end;
end;

// AutoRange 축의 range 를 데이터 min/max + Nice 로 계산해 axis spec 에 되써넣는다 (AutoRange 플래그 유지).
// ASecondary=True 면 보조축(상단 X/우측 Y)에 배정된 트레이스만 집계.
procedure ResolveAutoRange(AFigure: TChartFigure; AAxis: TChartAxisSpec; AUseX, ASecondary: Boolean;
  AFilterXMin: Double; AFilterXMax: Double);
begin
  if not AAxis.AutoRange then
  begin
    Exit;
  end;

  var LMin := Infinity;
  var LMax := NegInfinity;
  var LMinPos := Infinity; // 양수 중 최솟값 — 로그 축의 하한 후보
  var LAllInt := True;     // 이 축 데이터가 전부 정수인가(정수 틱 판정)
  var LHadData := False;
  for var LTrace in AFigure.Data do
  begin
    if not LTrace.Visible then
    begin
      Continue;
    end;

    if not TraceOnAxis(LTrace, AUseX, ASecondary) then
    begin
      Continue;
    end;

    var LValues := LTrace.Y;
    if AUseX then
    begin
      LValues := LTrace.X;
    end;

    { Y 자동범위를 보이는 X 구간으로 한정(줌/팬 시 Y 가 가시 데이터에 맞춰짐). }
    var LXFilter := LTrace.X;

    // 누적막대: 이 축이 트레이스의 값축이면 Base 를 더한 상·하단을 범위에 반영
    var LValueAxis := AUseX = (LTrace.Orientation = cpoHorizontal);
    var LHasBase := LValueAxis and (Length(LTrace.Base) >= Length(LValues));
    var LAbsoluteBase := TChartTraceRegistry.HasTrait(LTrace.TraceType, cptAbsoluteBase);
    if LAbsoluteBase and AUseX then
    begin
      LHasBase := False;   // 가로 영역은 Base 를 그리지 않는다
    end;

    // 증분 트레이스: 화면 밖 막대도 누계에는 들어가므로 X 구간으로 거르기 전에 더한다.
    var LCumulative := (not AUseX) and TChartTraceRegistry.HasTrait(LTrace.TraceType, cptCumulativeDomain);
    var LRunning: Double := 0;

    for var I := 0 to High(LValues) do
    begin
      var LStartTotal := LRunning;
      if LCumulative then
      begin
        if (I > High(LXFilter)) or not (IsFinite(LXFilter[I]) and IsFinite(LValues[I])) then
        begin
          Continue;
        end;

        LRunning := LRunning + LValues[I];
      end;

      if (not AUseX) and (I < Length(LXFilter)) then
      begin
        if (LXFilter[I] < AFilterXMin) or (LXFilter[I] > AFilterXMax) then
          Continue;
      end;

      // 주의: 무한대도 결측처럼 버린다 — 하나만 섞여도 도메인이 무한대가 되어 Nice·틱 계산이 깨진다.
      var LValue := LValues[I];
      if not IsFinite(LValue) then
      begin
        Continue;
      end;

      if LCumulative then
      begin
        LMin := Min(LMin, LStartTotal);
        LMax := Max(LMax, LStartTotal);
        if LStartTotal > 0 then
        begin
          LMinPos := Min(LMinPos, LStartTotal);
        end;

        LValue := LRunning;
      end;

      if LHasBase and not IsFinite(LTrace.Base[I]) then
      begin
        Continue;
      end;

      if LHasBase then
      begin
        LMin := Min(LMin, LTrace.Base[I]);
        LMax := Max(LMax, LTrace.Base[I]);
        if LTrace.Base[I] > 0 then
        begin
          LMinPos := Min(LMinPos, LTrace.Base[I]);
        end;

        if not LAbsoluteBase then
        begin
          LValue := LTrace.Base[I] + LValue;
        end;
      end;

      LMin := Min(LMin, LValue);
      LMax := Max(LMax, LValue);
      if LValue > 0 then
      begin
        LMinPos := Min(LMinPos, LValue);
      end;

      LHadData := True;
      if Frac(LValue) <> 0 then
      begin
        LAllInt := False;
      end;
    end;
  end;

  // 타입별 좌표/값축 확장 — X/Y 배열에 없는 데이터(heatmap Z 차원, candle High/Low 등)
  if not ASecondary then
  begin
    for var LTrace in AFigure.Data do
    begin
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LTraits := TChartTraceRegistry.TraitsOf(LTrace.TraceType);
      if cptGridDomain in LTraits then
      begin
        // 렌더러와 같은 함수로 잰다 — 따로 재면 칸이 반 칸 어긋나거나 잘린다.
        var LRows := Length(LTrace.Z);
        var LCols := GridColumns(LTrace.Z);
        if (LRows > 0) and (LCols > 0) then
        begin
          var LLo: Double;
          var LHi: Double;
          if AUseX then
          begin
            GridAxisExtent(LTrace.X, LCols, cptGridCells in LTraits, LLo, LHi);
          end
          else
          begin
            GridAxisExtent(LTrace.Y, LRows, cptGridCells in LTraits, LLo, LHi);
          end;

          LMin := Min(LMin, Min(LLo, LHi));
          LMax := Max(LMax, Max(LLo, LHi));
          LHadData := True;
        end;
      end
      else
      if (not AUseX) and (cptHighLowDomain in LTraits) then
      begin
        for var I := 0 to High(LTrace.Finance.Low) do
        begin
          if IsFinite(LTrace.Finance.Low[I]) then
          begin
            LMin := Min(LMin, LTrace.Finance.Low[I]);
            if LTrace.Finance.Low[I] > 0 then
            begin
              LMinPos := Min(LMinPos, LTrace.Finance.Low[I]);
            end;

            LHadData := True;
          end;
        end;

        for var I := 0 to High(LTrace.Finance.High) do
        begin
          if IsFinite(LTrace.Finance.High[I]) then
          begin
            LMax := Max(LMax, LTrace.Finance.High[I]);
            LHadData := True;
          end;
        end;
      end
      else
      if cptBandDomain in LTraits then
      begin
        // 가로 박스는 값축=X·위치축=Y 로 뒤바뀐다. 이 축이 위치축이면 X[i]±0.6.
        var LBoxHoriz := LTrace.Orientation = cpoHorizontal;
        if AUseX <> LBoxHoriz then
        begin
          for var I := 0 to High(LTrace.X) do
          begin
            if not IsFinite(LTrace.X[I]) then
            begin
              Continue;
            end;

            LMin := Min(LMin, LTrace.X[I] - 0.6);
            LMax := Max(LMax, LTrace.X[I] + 0.6);
            LHadData := True;
          end;
        end
        else
        begin
          for var Gi := 0 to High(LTrace.Z) do
          begin
            for var Vj := 0 to High(LTrace.Z[Gi]) do
            begin
              if IsFinite(LTrace.Z[Gi][Vj]) then
              begin
                LMin := Min(LMin, LTrace.Z[Gi][Vj]);
                LMax := Max(LMax, LTrace.Z[Gi][Vj]);
                if LTrace.Z[Gi][Vj] > 0 then
                begin
                  LMinPos := Min(LMinPos, LTrace.Z[Gi][Vj]);
                end;

                LHadData := True;
              end;
            end;
          end;
        end;
      end
      else
      if (cptCustomDomain in LTraits) and (Length(LTrace.X) = 0)
        and Assigned(GCustomDomainProc) then
      begin
        // custom 트레이스는 renderItem 데이터가 preamble 에서 생성돼 X/Y 가 비어 있다.
        // 엔진 훅으로 실제 x/y 도메인을 계산해 축에 반영(비면 0~1 플레이스홀더가 됨).
        var LcMnX: Double;
        var LcMxX: Double;
        var LcMnY: Double;
        var LcMxY: Double;
        if GCustomDomainProc(LTrace, LcMnX, LcMxX, LcMnY, LcMxY) then
        begin
          if AUseX and (LcMxX > LcMnX) then
          begin
            LMin := Min(LMin, LcMnX);
            LMax := Max(LMax, LcMxX);
            LHadData := True;
          end
          else
          if (not AUseX) and (LcMxY > LcMnY) then
          begin
            LMin := Min(LMin, LcMnY);
            LMax := Max(LMax, LcMxY);
            LHadData := True;
          end;
        end;
      end;
    end;
  end;

  // 정수 데이터면 정수 간격 틱(0.5 간격 라벨이 정수부 반복으로 중복돼 보이는 문제 방지)
  AAxis.IntegerTicks := LHadData and LAllInt;

  if LMin > LMax then
  begin
    // 데이터 없음 — 기본 도메인
    LMin := 0;
    LMax := 1;
  end;

  // 주의: 로그 축은 0 이하를 그리지 못한다 — 도메인 하한이 0 이하면 로그 스케일이 무효가 되어 축·데이터가
  //   통째로 사라진다. 0 이하 값은 결측처럼 빼고, 넓힐 때도 덧셈 대신 곱셈으로 넓힌다.
  var LLog := AAxis.AxisType = cpatLog;
  if LLog then
  begin
    if (LMax <= 0) or IsInfinite(LMinPos) then
    begin
      LMin := 1;
      LMax := 10;
    end
    else
    if LMin <= 0 then
    begin
      LMin := LMinPos;
    end;
  end;

  if LMin = LMax then
  begin
    if LLog then
    begin
      LMin := LMin / Sqrt(10);
      LMax := LMax * Sqrt(10);
    end
    else
    begin
      LMin := LMin - 0.5;
      LMax := LMax + 0.5;
    end;
  end;

  // 막대 값축이면 0 기준선 포함 — 막대는 0 부터 그려지므로 축도 0 을 포함해야 한다.
  var LBarValueAxis := False;
  for var LTrace in AFigure.Data do
  begin
    if LTrace.Visible and TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike)
      and TraceOnAxis(LTrace, AUseX, ASecondary)
      and (AUseX = (LTrace.Orientation = cpoHorizontal)) then
    begin
      LBarValueAxis := True;
      Break;
    end;
  end;

  if LBarValueAxis and not LLog then
  begin
    if LMin > 0 then
    begin
      LMin := 0;
    end;

    if LMax < 0 then
    begin
      LMax := 0;
    end;
  end;

  // linear 만 Nice 경계 확장 — date/log 는 데이터 범위를 그대로 사용(Nice 는 날짜에 부적절)
  if AAxis.AxisType = cpatLinear then
  begin
    // 헤드룸(내부 여백) — 데이터가 plot 상/하단 경계·범례에 닿지 않게 범위를 살짝 넓힌다.
    // 막대 값축은 0 기준선을 유지(아래로는 안 넓힘), 위로만 여백.
    var LSpan := LMax - LMin;
    if LSpan > 0 then
    begin
      LMax := LMax + LSpan * 0.10;
      if (not LBarValueAxis) and (LMin < 0) then
      begin
        LMin := LMin - LSpan * 0.10;
      end;
    end;

    var LScale := TChartLinearScale.Create;
    try
      LScale.SetDomain(LMin, LMax);
      LScale.Nice(5);
      LMin := LScale.DomainMin;
      LMax := LScale.DomainMax;
    finally
      LScale.Free;
    end;
  end;

  // 막대: 이 축이 막대 위치축이면 반폭만큼 패딩 — 첫/마지막 막대가 plot 밖으로 잘리지 않게.
  // (Nice 이후에 적용해 깔끔한 틱은 유지하고 양끝만 살짝 넓힌다.)
  var LBarPad := 0.0;
  for var LTrace in AFigure.Data do
  begin
    if (not LTrace.Visible)
      or (not TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike)) then
    begin
      Continue;
    end;

    if not TraceOnAxis(LTrace, AUseX, ASecondary) then
    begin
      Continue;
    end;

    // 위치축: 세로막대=X, 가로막대=Y
    if AUseX <> (LTrace.Orientation = cpoVertical) then
    begin
      Continue;
    end;

    var LPos := LTrace.X;
    if LTrace.Orientation = cpoHorizontal then
    begin
      LPos := LTrace.Y;
    end;

    if LLog then
    begin
      // 로그 축은 위치 간격도 로그 공간에서 잰다(10 배 간격 = 1).
      var LLogPos: TArray<Double>;
      SetLength(LLogPos, Length(LPos));
      var LN := 0;
      for var LP in LPos do
      begin
        if IsFinite(LP) and (LP > 0) then
        begin
          LLogPos[LN] := Log10(LP);
          Inc(LN);
        end;
      end;

      LBarPad := Max(LBarPad, MinAdjacentSpacing(LLogPos, LN) * 0.5);
    end
    else
    begin
      // 막대 렌더러와 동일: 반폭 = 0.4 × 최소간격. 여기에 약간 여유.
      LBarPad := Max(LBarPad, MinAdjacentSpacing(LPos) * 0.5);
    end;
  end;

  if (LBarPad > 0) and LLog then
  begin
    LMin := LMin / Power(10, LBarPad);
    LMax := LMax * Power(10, LBarPad);
  end
  else
  if LBarPad > 0 then
  begin
    LMin := LMin - LBarPad;
    LMax := LMax + LBarPad;
  end;

  AAxis.RangeMin := LMin;
  AAxis.RangeMax := LMax;
end;

// 한 축이 차지하는 변(margin) 두께 — 라벨 + 바깥틱 + 간격 + 제목.
// AHorizontal(하단/상단)=라벨 높이, 수직(좌/우)=최대 라벨 폭.
function AxisExtent(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
  const ATicks: TArray<TChartTick>; AHorizontal: Boolean): Single;
begin
  var LLabel: Single := 0;
  if AHorizontal then
  begin
    LLabel := TChartAxisRenderer.LabelBandHeight(ACanvas, AAxis, ATicks);
  end
  else
  begin
    LLabel := TChartAxisRenderer.LabelBandWidth(ACanvas, AAxis, ATicks);
  end;

  var LTickLen: Single := 0;
  if AAxis.ShowTicks and not AAxis.TicksInner then
  begin
    LTickLen := AAxis.TickLength;
  end;

  Result := LLabel + 1 + LTickLen + 2 {LABEL_GAP} + 4;

  if AAxis.Title <> '' then
  begin
    ACanvas.SetFont(AAxis.TitleFontName, AAxis.TitleFontSize, AAxis.TitleBold);
    // 회전 제목(좌/우 축은 90/270°)의 실제 가로 footprint 는 '0' 글자 높이보다 크므로
    // 넉넉히 예약해 캔버스 가장자리에서 잘리지 않게 한다(제목 그리기 위치와 정합).
    Result := Result + ACanvas.MeasureText('0').Height + 12;
  end;
end;

{ dataZoom 창(%)을 X 축 범위로 옮긴다. 범주 축은 범주 번호로, 그 밖의 축은 자료의 처음~끝으로 잰다
  (로그 축은 로그 공간). 창의 끝이 0 %·100 % 면 그쪽은 자동 범위의 여백까지 보인다.
  범주가 아닌 축은 AutoRange 일 때만 — 휠·팬이나 SetRange 로 정한 범위는 그대로 둔다. }
function ApplyDataZoom(AFigure: TChartFigure; AAxis: TChartAxisSpec; AStart, AEnd: Double): Boolean;
begin
  if AAxis.AxisType = cpatCategory then
  begin
    var LCount := Length(AAxis.Categories);
    Result := LCount > 1;
    if Result then
    begin
      AAxis.RangeMin := (AStart / 100) * (LCount - 1);
      AAxis.RangeMax := (AEnd / 100) * (LCount - 1);
    end;

    Exit;
  end;

  Result := False;
  if (not AAxis.AutoRange) or not (AStart < AEnd) then
  begin
    Exit;
  end;

  var LLog := AAxis.AxisType = cpatLog;
  var LFirst := Infinity;
  var LLast := NegInfinity;
  for var LTrace in AFigure.Data do
  begin
    if LTrace.Visible and TraceOnAxis(LTrace, True, False) then
    begin
      for var LValue in LTrace.X do
      begin
        if IsFinite(LValue) and ((not LLog) or (LValue > 0)) then
        begin
          LFirst := Min(LFirst, LValue);
          LLast := Max(LLast, LValue);
        end;
      end;
    end;
  end;

  if not (LFirst < LLast) then
  begin
    Exit;
  end;

  ResolveAutoRange(AFigure, AAxis, True, False, NegInfinity, Infinity);
  var LAt := function(APercent: Double): Double
    begin
      Result := if LLog then LFirst * Power(LLast / LFirst, APercent / 100)
        else LFirst + (LLast - LFirst) * APercent / 100;
    end;

  if AStart > 0 then
  begin
    AAxis.RangeMin := LAt(AStart);
  end;

  if AEnd < 100 then
  begin
    AAxis.RangeMax := LAt(AEnd);
  end;

  Result := True;
end;

class procedure TChartPipeline.DrawSlider(const ACanvas: TCanvasBase; const ARect: TRectF;
  ATrace: TChartTrace; AStart, AEnd: Double; var AInfo: TChartPlotInfo);
begin
  ACanvas.FillRect(ARect, Argb($FFF6F6F6));
  ACanvas.StrokeRect(ARect, Argb($FFD8D8D8), 1);

  // 미니 프리뷰 — 트레이스 값 곡선을 채움 영역으로.
  // 주의: 결측(NaN)·무한대는 범위에도 경로에도 넣지 않는다 — Min/Max 가 NaN 을 퍼뜨려 경로 전체가 NaN 좌표가 된다.
  var LMinV := Infinity;
  var LMaxV := NegInfinity;
  if ATrace <> nil then
  begin
    for var LV in ATrace.Y do
    begin
      if IsFinite(LV) then
      begin
        LMinV := Min(LMinV, LV);
        LMaxV := Max(LMaxV, LV);
      end;
    end;
  end;

  if (LMinV <= LMaxV) and (Length(ATrace.Y) > 1) then
  begin
    var LNn := Length(ATrace.Y);
    if LMaxV <= LMinV then
    begin
      LMaxV := LMinV + 1;
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(ARect.Left, ARect.Bottom);
    for var I := 0 to LNn - 1 do
    begin
      if not IsFinite(ATrace.Y[I]) then
      begin
        Continue;
      end;

      var LPx := ARect.Left + (I / (LNn - 1)) * ARect.Width;
      var LPy := ARect.Bottom - ARect.Height * 0.08
        - ((ATrace.Y[I] - LMinV) / (LMaxV - LMinV)) * (ARect.Height * 0.78);
      ACanvas.LineTo(LPx, LPy);
    end;

    ACanvas.LineTo(ARect.Right, ARect.Bottom);
    ACanvas.ClosePath;
    ACanvas.FillPath(Argb($FFDCDCDC));
  end;

  // 선택 창
  var LWL := ARect.Left + (AStart / 100) * ARect.Width;
  var LWR := ARect.Left + (AEnd / 100) * ARect.Width;
  ACanvas.FillRect(TRectF.Create(LWL, ARect.Top, LWR, ARect.Bottom), Argb($334662D9));
  ACanvas.StrokeRect(TRectF.Create(LWL, ARect.Top, LWR, ARect.Bottom), Argb($FF8A9BE0), 1);

  // 좌우 핸들 — 트랙보다 약간 크고 둥근 바 + 그립 라인.
  for var LHx in [LWL, LWR] do
  begin
    var LHRect := TRectF.Create(LHx - 5, ARect.Top - 3, LHx + 5, ARect.Bottom + 3);
    ACanvas.FillRect(LHRect, Argb($FFEDEFF7));
    ACanvas.StrokeRect(LHRect, Argb($FF8A9BE0), 1);
    ACanvas.DrawLine(LHx - 1.5, ARect.Top + 4, LHx - 1.5, ARect.Bottom - 4, Argb($FF8A9BE0), 1);
    ACanvas.DrawLine(LHx + 1.5, ARect.Top + 4, LHx + 1.5, ARect.Bottom - 4, Argb($FF8A9BE0), 1);
  end;

  AInfo.HasSlider := True;
  AInfo.SliderRect := ARect;
  AInfo.SliderWinL := LWL;
  AInfo.SliderWinR := LWR;
end;

class function TChartPipeline.Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  AWidth, AHeight: Single; AAnimPhase: Single;
  AEmphasisIndex: Integer; AReveal: Single): TChartPlotInfo;
begin
  // 피겨-스코프 colorway 오버라이드 — 렌더 동안 범례·per-item 트레이스 색을 커스텀 팔레트로 순환.
  // 렌더 종료(예외 포함) 시 이전 값으로 복원한다.
  var LPrevColorway := GetColorwayOverride;
  if (AFigure <> nil) and (Length(AFigure.Layout.Colorway) > 0) then
  begin
    SetColorwayOverride(AFigure.Layout.Colorway);
  end;

  try
    if (AFigure <> nil) and (AFigure.SubPlots.Count > 0) then
    begin
      Result := RenderMultiGrid(AFigure, ACanvas, AWidth, AHeight, AAnimPhase);
      Exit;
    end;

    Result := RenderPlot(AFigure, ACanvas, TRectF.Create(0, 0, AWidth, AHeight),
      True, True, AAnimPhase, AEmphasisIndex, AReveal);
  finally
    SetColorwayOverride(LPrevColorway);
  end;
end;

// 멀티그리드 — 전역 배경/제목/범례 + 각 서브플롯을 세로 밴드에 렌더.
class function TChartPipeline.RenderMultiGrid(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  AWidth, AHeight: Single; AAnimPhase: Single): TChartPlotInfo;
begin
  Result := Default(TChartPlotInfo);
  var LLayout := AFigure.Layout;

  ACanvas.Clear(LLayout.PaperColor);

  // 제목 밴드 높이(전역 제목은 최상단)
  var LTitleH: Single := 0;
  if LLayout.Title <> '' then
  begin
    LTitleH := 24;
    if LLayout.Subtitle <> '' then
    begin
      LTitleH := LTitleH + 16;
    end;

    LTitleH := LTitleH + 8;
  end;

  // 범례 밴드(하단)
  var LLegendH: Single := 0;
  if LLayout.ShowLegend then
  begin
    LLegendH := 26;
  end;

  // dataZoom 슬라이더 밴드(범례 위)
  var LZoomH: Single := 0;
  if LLayout.ShowDataZoom then
  begin
    LZoomH := 40;
  end;

  // 각 서브플롯을 정규화 밴드(PanelRect01)에 매핑해 렌더. 배경/제목/범례는 그리지 않음.
  var LPlotSpan := AHeight - LTitleH - LLegendH - LZoomH;

  // matrix 스파크라인 표 구조 — 그리드선 + 열 헤더 + 행 라벨 + 코너 + Break 행(셀 뒤에 렌더).
  if LLayout.MatrixMode and (Length(LLayout.MatrixCols) > 0) and (Length(LLayout.MatrixRows) > 0) then
  begin
    var LMC := Length(LLayout.MatrixCols);
    var LMR := Length(LLayout.MatrixRows);
    var LMLabelW := 0.115 * AWidth;
    var LMHeaderH := 0.06 * LPlotSpan;
    var LMGridTop := LTitleH;
    var LMCellW := (AWidth - LMLabelW) / LMC;
    var LMCellH := (LPlotSpan - LMHeaderH) / LMR;
    var LMGrid := Argb($FFE0E0E0);

    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 10);

    // 세로 그리드선(라벨열 경계 + 각 데이터 열 경계)
    for var LGc := 0 to LMC do
    begin
      var LGx := LMLabelW + LGc * LMCellW;
      ACanvas.DrawLine(LGx, LMGridTop, LGx, LMGridTop + LPlotSpan, LMGrid, 1);
    end;

    ACanvas.DrawLine(0, LMGridTop, 0, LMGridTop + LPlotSpan, LMGrid, 1);

    // 가로 그리드선(헤더 밑 + 각 행 경계)
    ACanvas.DrawLine(0, LMGridTop, AWidth, LMGridTop, LMGrid, 1);
    ACanvas.DrawLine(0, LMGridTop + LMHeaderH, AWidth, LMGridTop + LMHeaderH, LMGrid, 1);
    for var LGr := 0 to LMR do
    begin
      var LGy := LMGridTop + LMHeaderH + LGr * LMCellH;
      ACanvas.DrawLine(0, LGy, AWidth, LGy, LMGrid, 1);
    end;

    // 코너 라벨
    if LLayout.MatrixCorner <> '' then
    begin
      ACanvas.DrawText(LLayout.MatrixCorner, LMLabelW * 0.5, LMGridTop + LMHeaderH * 0.5 - 7,
        LLayout.LabelColor, ctaCenter);
    end;

    // 열 헤더(상단)
    for var LHc := 0 to LMC - 1 do
    begin
      var LHx := LMLabelW + LHc * LMCellW + LMCellW * 0.5;
      ACanvas.DrawText(LLayout.MatrixCols[LHc], LHx, LMGridTop + LMHeaderH * 0.5 - 7,
        LLayout.LabelColor, ctaCenter);
    end;

    // 행 라벨(좌측) + Break 행 텍스트
    for var LLr := 0 to LMR - 1 do
    begin
      var LLy := LMGridTop + LMHeaderH + LLr * LMCellH + LMCellH * 0.5 - 7;
      ACanvas.DrawText(LLayout.MatrixRows[LLr], LMLabelW * 0.5, LLy, LLayout.LabelColor, ctaCenter);
      if LLr = LLayout.MatrixBreakRow then
      begin
        ACanvas.DrawText('Break', LMLabelW + (AWidth - LMLabelW) * 0.5, LLy,
          Argb($FF999999), ctaCenter);
      end;
    end;
  end;

  for var LSub in AFigure.SubPlots do
  begin
    // dataZoom 창을 X 범위로 적용(스크롤/줌).
    // 서브플롯 모델의 AutoRange 와 범위는 렌더 후 원복(렌더가 모델을 영구 변경하지 않게).
    var LSaveXAuto := LSub.Layout.XAxis.AutoRange;
    var LSaveXMin := LSub.Layout.XAxis.RangeMin;
    var LSaveXMax := LSub.Layout.XAxis.RangeMax;
    var LZoomApplied := LLayout.ShowDataZoom
      and ApplyDataZoom(LSub, LSub.Layout.XAxis, LLayout.DataZoomStart, LLayout.DataZoomEnd);
    if LZoomApplied then
    begin
      LSub.Layout.XAxis.AutoRange := False;
    end;

    var LR := LSub.PanelRect01;
    var LBase := TRectF.Create(
      LR.Left * AWidth,
      LTitleH + LR.Top * LPlotSpan,
      LR.Right * AWidth,
      LTitleH + LR.Bottom * LPlotSpan);
    try
      RenderPlot(LSub, ACanvas, LBase, False, False, AAnimPhase, -1, 1.0);
    finally
      if LZoomApplied then
      begin
        LSub.Layout.XAxis.AutoRange := LSaveXAuto;
        LSub.Layout.XAxis.RangeMin := LSaveXMin;
        LSub.Layout.XAxis.RangeMax := LSaveXMax;
      end;
    end;

    // 셀 제목 — 서브플롯 상단 중앙(RenderPlot 이 제목 밴드를 확보함).
    if LSub.Layout.Title <> '' then
    begin
      ACanvas.SetFont(LLayout.XAxis.LabelFontName, 9);
      ACanvas.DrawText(LSub.Layout.Title, (LBase.Left + LBase.Right) / 2, LBase.Top + 2,
        LLayout.LabelColor, ctaCenter);
    end;
  end;

  // matrix 셀별 y 최대/최소 라벨 — 각 셀 좌상단(max)·좌하단(min)에 표시(sparkline y 범위).
  if LLayout.MatrixMode then
  begin
    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 8);
    var LMLbl := Argb($FF888888);
    for var LSub in AFigure.SubPlots do
    begin
      if LSub.Data.Count = 0 then
      begin
        Continue;
      end;

      var LYs := LSub.Data[0].Y;
      if Length(LYs) = 0 then
      begin
        Continue;
      end;

      // 결측(NaN)은 건너뛴다 — 첫 값이 NaN 이면 비교가 전부 거짓이라 NaN 이 그대로 남는다.
      var LMax := NegInfinity;
      var LMin := Infinity;
      for var LYv in LYs do
      begin
        if IsNan(LYv) then
        begin
          Continue;
        end;

        if LYv > LMax then
        begin
          LMax := LYv;
        end;

        if LYv < LMin then
        begin
          LMin := LYv;
        end;
      end;

      if LMin > LMax then
      begin
        Continue;
      end;

      var LRc := LSub.PanelRect01;
      var LCx := LRc.Left * AWidth + 2;
      var LCTop := LTitleH + LRc.Top * LPlotSpan;
      var LCBot := LTitleH + LRc.Bottom * LPlotSpan;
      ACanvas.DrawText(FormatRounded(LMax), LCx, LCTop - 2, LMLbl, ctaLeft);
      ACanvas.DrawText(FormatRounded(LMin), LCx, LCBot - 12, LMLbl, ctaLeft);
    end;
  end;

  // dataZoom 슬라이더 — 미니 프리뷰(첫 트레이스) + 선택 창 + 핸들.
  if LLayout.ShowDataZoom then
  begin
    var LStripRect := TRectF.Create(60, AHeight - LLegendH - LZoomH + 6,
      AWidth - 50, AHeight - LLegendH - 6);
    var LPrevTrace: TChartTrace := nil;
    if (AFigure.SubPlots.Count > 0) and (AFigure.SubPlots[0].Data.Count > 0) then
    begin
      LPrevTrace := AFigure.SubPlots[0].Data[0];
    end;

    DrawSlider(ACanvas, LStripRect, LPrevTrace, LLayout.DataZoomStart, LLayout.DataZoomEnd, Result);
  end;

  // 전역 제목/부제
  if LLayout.Title <> '' then
  begin
    var LTX: Single := AWidth * 0.5;
    var LAlign := ctaCenter;
    case LLayout.TitleAlign of
      ctaLeft:
        begin
          LTX := 10;
          LAlign := ctaLeft;
        end;

      ctaRight:
        begin
          LTX := AWidth - 10;
          LAlign := ctaRight;
        end;
    end;

    ACanvas.SetFont(LLayout.TitleFontName, LLayout.TitleFontSize, LLayout.TitleBold);
    ACanvas.DrawText(LLayout.Title, LTX, 2, LLayout.TitleColor, LAlign);
    // 부제 Y 는 실제 제목 높이 아래로 — CSS 로 제목 글꼴이 커져도 겹치지 않게 측정값 사용.
    var LTitleTextH := ACanvas.MeasureText('0').Height;
    if LLayout.Subtitle <> '' then
    begin
      ACanvas.SetFont(LLayout.SubtitleFontName, LLayout.SubtitleFontSize, False);
      ACanvas.DrawText(LLayout.Subtitle, LTX, 2 + LTitleTextH + 2, LLayout.SubtitleColor, LAlign);
    end;
  end;

  // 전역 범례 — 모든 서브플롯의 이름 있는 트레이스. 하단 중앙에 가로 배치.
  if LLayout.ShowLegend then
  begin
    ACanvas.SetFont(LLayout.XAxis.LabelFontName, 9);
    var LItems: TArray<TChartTrace> := nil;
    for var LSub in AFigure.SubPlots do
    begin
      for var LT in LSub.Data do
      begin
        if LT.Visible and (LT.Name <> '') then
        begin
          LItems := LItems + [LT];
        end;
      end;
    end;

    if Length(LItems) > 0 then
    begin
      // 전체 폭 측정 후 가운데 정렬
      var LTotalW: Single := 0;
      for var LT in LItems do
      begin
        LTotalW := LTotalW + 18 + ACanvas.MeasureText(LT.Name).Width + 16;
      end;

      var LX := (AWidth - LTotalW) / 2;
      var LY := AHeight - LLegendH + 6;
      for var LT in LItems do
      begin
        var LClr := LT.Line.Color;
        if LT.Mode = cptmMarkers then
        begin
          LClr := LT.Marker.Color;
        end;

        ACanvas.FillCircle(LX + 6, LY + 6, 5, LClr);
        ACanvas.DrawText(LT.Name, LX + 18, LY, LLayout.LabelColor, ctaLeft);
        LX := LX + 18 + ACanvas.MeasureText(LT.Name).Width + 16;
      end;
    end;
  end;

  Result.Valid := False;   // 멀티그리드는 hover 히트테스트 미지원(정적 렌더)
end;

{ 막대가 나란히 설 자리 - 트레이스마다 몇 번째인지(결과)와 모두 몇인지(ACounts). 가로와 세로는 따로 센다.
  쌓지 않은 막대는 저마다 한 자리, 쌓은 막대(Base)는 같은 StackGroup 끼리 한 자리다. StackGroup 없이 Base 만 있는
  막대(간트·워터폴)와 막대가 아닌 트레이스는 혼자 범주 폭 전체를 쓴다. }
function AssignBarSlots(AFigure: TChartFigure; out ACounts: TArray<Integer>): TArray<Integer>;
begin
  SetLength(Result, AFigure.Data.Count);
  SetLength(ACounts, AFigure.Data.Count);
  for var I := 0 to High(ACounts) do
  begin
    ACounts[I] := 1;
  end;

  for var LOrientation := Low(TChartOrientation) to High(TChartOrientation) do
  begin
    var LMembers: TArray<Integer>;
    var LGroups: TArray<string>;   // 자리마다 그 묶음의 이름('' = 쌓지 않은 막대)
    for var I := 0 to AFigure.Data.Count - 1 do
    begin
      var LTrace := AFigure.Data[I];
      if not LTrace.Visible or (LTrace.Orientation <> LOrientation)
        or not TChartTraceRegistry.HasTrait(LTrace.TraceType, cptBarLike) then
      begin
        Continue;
      end;

      var LGroup := '';
      if Length(LTrace.Base) > 0 then
      begin
        LGroup := LTrace.Bar.StackGroup;
        if LGroup = '' then
        begin
          Continue;
        end;
      end;

      var LSlot := if LGroup = '' then -1 else TArray.IndexOf<string>(LGroups, LGroup);
      if LSlot < 0 then
      begin
        LSlot := Length(LGroups);
        LGroups := LGroups + [LGroup];
      end;

      Result[I] := LSlot;
      LMembers := LMembers + [I];
    end;

    for var LMember in LMembers do
    begin
      ACounts[LMember] := Length(LGroups);
    end;
  end;
end;

class function TChartPipeline.RenderAt(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF): TChartPlotInfo;
begin
  Result := RenderPlot(AFigure, ACanvas, ABase, False, False, 0, -1, 1.0);
end;

class function TChartPipeline.MeasureAt(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF): TChartPlotInfo;
begin
  Result := RenderPlot(AFigure, ACanvas, ABase, False, False, 0, -1, 1.0, True);
end;

class function TChartPipeline.RenderPlot(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  const ABase: TRectF; AClearBg, ADrawDecor: Boolean;
  AAnimPhase: Single; AEmphasisIndex: Integer; AReveal: Single; AMeasureOnly: Boolean): TChartPlotInfo;
begin
  Result := Default(TChartPlotInfo);
  if (AFigure = nil) or (ACanvas = nil) then
  begin
    Exit;
  end;

  var LPlotW := ABase.Width;
  var LPlotH := ABase.Height;

  var LLayout := AFigure.Layout;

  // 보조축(상단 X/우측 Y) 사용 여부 — 트레이스 배정으로 결정
  var LUseTop := False;
  var LUseRight := False;
  for var LTrace in AFigure.Data do
  begin
    if LTrace.Visible then
    begin
      if LTrace.HAxis = chaTop then
      begin
        LUseTop := True;
      end;

      if LTrace.VAxis = cvaRight then
      begin
        LUseRight := True;
      end;
    end;
  end;

  // 1) Prepare — 축별 autorange(배정 트레이스만 집계)
  ResolveAutoRange(AFigure, LLayout.XAxis, True, False, NegInfinity, Infinity);

  // dataZoom(단일 plot) — 선택 창을 이번 렌더의 X 범위로만 적용(스크롤/줌).
  // AutoRange 플래그는 보존(지역 LXWindowed) — 렌더가 모델 설정을 영구 변경하지 않는다.
  // RangeMin/Max 는 AutoRange 스크래치 규약(매 렌더 재계산)과 동일 취급이라 되써도 무해.
  var LXWindowed := LLayout.ShowDataZoom
    and ApplyDataZoom(AFigure, LLayout.XAxis, LLayout.DataZoomStart, LLayout.DataZoomEnd);

  { Y 는 X 가 줌(dataZoom 창 또는 AutoRange=False)되어 있으면 보이는 X 구간 데이터에만 맞춘다. }
  var LYFilterMin := NegInfinity;
  var LYFilterMax := Infinity;
  if LXWindowed or (not LLayout.XAxis.AutoRange) then
  begin
    LYFilterMin := LLayout.XAxis.RangeMin;
    LYFilterMax := LLayout.XAxis.RangeMax;
  end;
  ResolveAutoRange(AFigure, LLayout.YAxis, False, False, LYFilterMin, LYFilterMax);

  if LUseTop then
  begin
    ResolveAutoRange(AFigure, LLayout.XAxisTop, True, True, NegInfinity, Infinity);
  end;

  if LUseRight then
  begin
    ResolveAutoRange(AFigure, LLayout.YAxisRight, False, True, NegInfinity, Infinity);
  end;

  var LCtx := TChartRenderContext.Create;
  LCtx.AnimPhase := AAnimPhase;
  LCtx.RevealFrac := AReveal;
  if LLayout.XAxis.AxisType = cpatCategory then
  begin
    LCtx.XCategories := LLayout.XAxis.Categories;
  end;

  if LLayout.YAxis.AxisType = cpatCategory then
  begin
    LCtx.YCategories := LLayout.YAxis.Categories;
  end;

  var LXScale := CreateScaleFor(LLayout.XAxis.AxisType);
  var LYScale := CreateScaleFor(LLayout.YAxis.AxisType);
  LXScale.IntegerTicks := LLayout.XAxis.IntegerTicks;
  LYScale.IntegerTicks := LLayout.YAxis.IntegerTicks;
  var LXScaleTop: TChartScale := nil;
  var LYScaleRight: TChartScale := nil;
  try
    // 2) Scale 도메인. 범주 축은 SetCategories 가 라벨 + 전체 도메인([-0.5,N-0.5])을 설정하되,
    //    줌/팬(AutoRange=False)이면 그 범위로 도메인을 덮어써 일부 범주만 보이게 한다.
    if (LLayout.XAxis.AxisType = cpatCategory) and (Length(LLayout.XAxis.Categories) > 0) then
    begin
      TChartCategoryScale(LXScale).SetCategories(LLayout.XAxis.Categories);
      TChartCategoryScale(LXScale).Stride := LLayout.XAxis.LabelInterval + 1;
      if LXWindowed or (not LLayout.XAxis.AutoRange) then
        LXScale.SetDomain(LLayout.XAxis.RangeMin, LLayout.XAxis.RangeMax);
    end
    else
      LXScale.SetDomain(LLayout.XAxis.RangeMin, LLayout.XAxis.RangeMax);

    if (LLayout.YAxis.AxisType = cpatCategory) and (Length(LLayout.YAxis.Categories) > 0) then
    begin
      TChartCategoryScale(LYScale).SetCategories(LLayout.YAxis.Categories);
      TChartCategoryScale(LYScale).Stride := LLayout.YAxis.LabelInterval + 1;
      if not LLayout.YAxis.AutoRange then
        LYScale.SetDomain(LLayout.YAxis.RangeMin, LLayout.YAxis.RangeMax);
    end
    else
      LYScale.SetDomain(LLayout.YAxis.RangeMin, LLayout.YAxis.RangeMax);
    LCtx.XScale := LXScale;
    LCtx.YScale := LYScale;

    if LUseTop then
    begin
      LXScaleTop := CreateScaleFor(LLayout.XAxisTop.AxisType);
      LXScaleTop.IntegerTicks := LLayout.XAxisTop.IntegerTicks;
      if (LLayout.XAxisTop.AxisType = cpatCategory) and (Length(LLayout.XAxisTop.Categories) > 0) then
      begin
        TChartCategoryScale(LXScaleTop).SetCategories(LLayout.XAxisTop.Categories);
        TChartCategoryScale(LXScaleTop).Stride := LLayout.XAxisTop.LabelInterval + 1;
        if not LLayout.XAxisTop.AutoRange then
        begin
          LXScaleTop.SetDomain(LLayout.XAxisTop.RangeMin, LLayout.XAxisTop.RangeMax);
        end;
      end
      else
      begin
        LXScaleTop.SetDomain(LLayout.XAxisTop.RangeMin, LLayout.XAxisTop.RangeMax);
      end;

      LCtx.XScaleTop := LXScaleTop;
    end;

    if LUseRight then
    begin
      LYScaleRight := CreateScaleFor(LLayout.YAxisRight.AxisType);
      LYScaleRight.IntegerTicks := LLayout.YAxisRight.IntegerTicks;
      LYScaleRight.SetDomain(LLayout.YAxisRight.RangeMin, LLayout.YAxisRight.RangeMax);
      LCtx.YScaleRight := LYScaleRight;
    end;

    var LMargin := LLayout.Margin;
    if LLayout.ShowAxes then
    begin
      // X 틱 목표 개수: 범주 축은 실제 라벨 폭 기준(날짜 등 넓은 라벨 겹침 방지),
      // 그 외 축은 80px 기준.
      var LXTarget := Max(2, Round(LPlotW / 80));
      if LLayout.XAxis.AxisType = cpatCategory then
      begin
        LXTarget := Max(2, Trunc(LPlotW / TChartAxisRenderer.CategoryPitch(ACanvas, LLayout.XAxis, True)));
      end;

      LCtx.XTicks := TicksOf(LLayout.XAxis, LXScale, LXTarget);

      // Y 는 50px 기준. 범주 축은 글자 높이로 잰다 — 겹치지 않는 한 이름을 모두 적는다.
      var LYTarget := Max(2, Round(LPlotH / 50));
      if LLayout.YAxis.AxisType = cpatCategory then
      begin
        LYTarget := Max(2, Trunc(LPlotH / TChartAxisRenderer.CategoryPitch(ACanvas, LLayout.YAxis, False)));
      end;

      LCtx.YTicks := TicksOf(LLayout.YAxis, LYScale, LYTarget);

      // 숫자 축 틱 라벨에 사용자 포맷/단위 적용 (프로퍼티는 var 인자로 못 넘기므로 로컬 경유)
      var LXTicksF := LCtx.XTicks;
      ApplyTickFormat(LXTicksF, LLayout.XAxis);
      LCtx.XTicks := LXTicksF;

      var LYTicksF := LCtx.YTicks;
      ApplyTickFormat(LYTicksF, LLayout.YAxis);
      LCtx.YTicks := LYTicksF;
      if LUseTop then
      begin
        LCtx.XTicksTop := TicksOf(LLayout.XAxisTop, LXScaleTop, Max(2, Round(LPlotW / 80)));
      end;

      if LUseRight then
      begin
        LCtx.YTicksRight := TicksOf(LLayout.YAxisRight, LYScaleRight, Max(2, Round(LPlotH / 50)));
      end;

      // 3) 자동 마진 — 4변 각각 축 라벨/틱/제목으로 산출
      if LLayout.AutoMargin then
      begin
        var LXExtent := AxisExtent(ACanvas, LLayout.XAxis, LCtx.XTicks, True);
        // 주 X축이 상단이면 보조 X축은 하단으로 간다.
        var LXOtherExtent: Single := 8;
        if LUseTop then
        begin
          LXOtherExtent := AxisExtent(ACanvas, LLayout.XAxisTop, LCtx.XTicksTop, True);
        end;

        var LXMainAtTop := LLayout.XAxis.Position = cpapTop;
        LMargin.Top := if LXMainAtTop then LXExtent else LXOtherExtent;
        LMargin.Bottom := if LXMainAtTop then LXOtherExtent else LXExtent;

        // 주 Y축이 오른쪽이면 보조 Y축은 왼쪽으로 간다.
        var LMainExtent := AxisExtent(ACanvas, LLayout.YAxis, LCtx.YTicks, False);
        var LOtherExtent: Single := 8;
        if LUseRight then
        begin
          LOtherExtent := AxisExtent(ACanvas, LLayout.YAxisRight, LCtx.YTicksRight, False);
        end;

        var LMainAtRight := LLayout.YAxis.Position = cpapRight;
        LMargin.Left := if LMainAtRight then LOtherExtent else LMainExtent;
        LMargin.Right := if LMainAtRight then LMainExtent else LOtherExtent;

        // visualMap 우측 범례 공간 확보
        if Length(LLayout.VisualMapPieces) > 0 then
        begin
          LMargin.Right := Max(LMargin.Right, 92);
        end;

        // endLabel(라인 끝 라벨) 공간 확보 — 이름+값이 우측 여백에 들어가도록.
        for var LET in AFigure.Data do
        begin
          if LET.Visible and LET.EndLabel then
          begin
            LMargin.Right := Max(LMargin.Right, 130);
            Break;
          end;
        end;

        LMargin.Left := Max(LMargin.Left, LLayout.MinMargin.Left);
        LMargin.Top := Max(LMargin.Top, LLayout.MinMargin.Top);
        LMargin.Right := Max(LMargin.Right, LLayout.MinMargin.Right);
        LMargin.Bottom := Max(LMargin.Bottom, LLayout.MinMargin.Bottom);
      end;
    end;

    // 외부마진(chart.margin) — 컨트롤 가장자리와 콘텐츠(제목·플롯·테두리) 사이 여백. 4변에 가산(기본 0=변화 없음).
    LMargin.Left := LMargin.Left + LLayout.OuterMargin.Left;
    LMargin.Right := LMargin.Right + LLayout.OuterMargin.Right;
    LMargin.Top := LMargin.Top + LLayout.OuterMargin.Top;
    LMargin.Bottom := LMargin.Bottom + LLayout.OuterMargin.Bottom;

    // 제목 밴드는 콘텐츠 최상단(외부마진 안쪽)에 그린다 — LMargin.Top 에 이미 들어간 상단 X축
    // 예약분을 더하지 않는다. (더하면 상단축은 plot 근처에 그려지는데 맨 위에 그 높이만큼 빈 공간이
    // 남는다.) 상단축은 plot.Top 기준으로 별도 렌더되고, 제목/범례는 그 위 밴드에 순서대로 놓인다.
    var LTitleBandTop := ABase.Top + LLayout.OuterMargin.Top + LLayout.TitleTop;
    var LTitleH: Single := 0;
    if LLayout.Title <> '' then
    begin
      LTitleH := TitleBandHeight(ACanvas, LLayout);
      LMargin.Top := LMargin.Top + LTitleH + LLayout.TitleTop;
    end;

    // 상단 범례 공간 확보 — 제목 아래에 범례 밴드.
    if LLayout.ShowLegend then
    begin
      // 범례는 plot 폭 안에서 줄을 넘긴다 — 그릴 때와 같은 폭으로 재야 줄 수가 맞는다
      LMargin.Top := LMargin.Top + TChartLegendRenderer.ReservedTopHeight(AFigure, ACanvas,
        ABase.Width - LMargin.Left - LMargin.Right - 16);
    end;

    // dataZoom 슬라이더 밴드(하단) 공간 확보.
    var LZoomH: Single := 0;
    if LLayout.ShowDataZoom then
    begin
      LZoomH := 40;
      LMargin.Bottom := LMargin.Bottom + LZoomH;
    end;

    var LPlotRect := TRectF.Create(ABase.Left + LMargin.Left, ABase.Top + LMargin.Top,
      ABase.Right - LMargin.Right, ABase.Bottom - LMargin.Bottom);
    LCtx.PlotRect := LPlotRect;
    LCtx.BaseRect := ABase;
    LCtx.LabelColor := LLayout.LabelColor;
    // 트레이스 라벨 폰트 — 따로 정하지 않았으면 X 축 라벨과 같다
    LCtx.FontName := if LLayout.LabelFontName <> '' then LLayout.LabelFontName else LLayout.XAxis.LabelFontName;
    LXScale.SetRange(LPlotRect.Left, LPlotRect.Right);
    // Y 는 기본적으로 (아래=최소, 위=최대). inverse 면 뒤집는다.
    if LLayout.YAxis.Inverse then
    begin
      LYScale.SetRange(LPlotRect.Top, LPlotRect.Bottom);
    end
    else
    begin
      LYScale.SetRange(LPlotRect.Bottom, LPlotRect.Top);
    end;
    if LUseTop then
    begin
      LXScaleTop.SetRange(LPlotRect.Left, LPlotRect.Right);
    end;

    if LUseRight then
    begin
      if LLayout.YAxisRight.Inverse then
      begin
        LYScaleRight.SetRange(LPlotRect.Top, LPlotRect.Bottom);
      end
      else
      begin
        LYScaleRight.SetRange(LPlotRect.Bottom, LPlotRect.Top);
      end;
    end;

    Result.PlotRect := LPlotRect;
    // hover 히트테스트가 렌더와 동일 매핑을 쓰도록 실제 스케일 도메인을 저장.
    // (category 축은 [-0.5, N-0.5] 라 Layout.RangeMin/Max 와 다름 → 툴팁 위치 어긋남 방지)
    Result.XMin := LXScale.DomainMin;
    Result.XMax := LXScale.DomainMax;
    Result.YMin := LYScale.DomainMin;
    Result.YMax := LYScale.DomainMax;
    // 축 종류(로그 보간)와 보조축 도메인 — 이중축·로그축 호버/줌 매핑용
    Result.XAxisType := LLayout.XAxis.AxisType;
    Result.YAxisType := LLayout.YAxis.AxisType;
    Result.YInverse := LLayout.YAxis.Inverse;
    Result.HasXTop := Assigned(LXScaleTop);
    if Result.HasXTop then
    begin
      Result.XTopMin := LXScaleTop.DomainMin;
      Result.XTopMax := LXScaleTop.DomainMax;
      Result.XTopAxisType := LLayout.XAxisTop.AxisType;
    end;

    Result.HasYRight := Assigned(LYScaleRight);
    if Result.HasYRight then
    begin
      Result.YRightMin := LYScaleRight.DomainMin;
      Result.YRightMax := LYScaleRight.DomainMax;
      Result.YRightAxisType := LLayout.YAxisRight.AxisType;
      Result.YRightInverse := LLayout.YAxisRight.Inverse;
    end;

    Result.Valid := True;
    if AMeasureOnly then
    begin
      Exit;
    end;

    // 4) Render — 배경 → 격자 → 트레이스(클립) → 축
    if AClearBg then
    begin
      ACanvas.Clear(LLayout.PaperColor);
    end;

    ACanvas.FillRect(LPlotRect, LLayout.PlotColor);
    // plot 영역 테두리(4변) — 차트 영역을 명확히 보이게 한다.
    ACanvas.StrokeRect(LPlotRect, LLayout.AxisColor, 1);

    // splitArea — 교대 세로 배경 밴드(주 X 틱 사이). 홀수 밴드만 연한 색.
    if LLayout.SplitArea then
    begin
      var LEdges: TArray<Single> := [LPlotRect.Left];
      for var LT in LCtx.XTicks do
      begin
        if not LT.IsMinor then
        begin
          var LEx := LXScale.Map(LT.Value);
          if (LEx > LPlotRect.Left + 0.5) and (LEx < LPlotRect.Right - 0.5) then
          begin
            LEdges := LEdges + [LEx];
          end;
        end;
      end;

      LEdges := LEdges + [LPlotRect.Right];
      for var I := 0 to High(LEdges) - 1 do
      begin
        if I mod 2 = 1 then
        begin
          ACanvas.FillRect(TRectF.Create(LEdges[I], LPlotRect.Top, LEdges[I + 1], LPlotRect.Bottom),
            Argb($14000000));
        end;
      end;
    end;

    if LLayout.ShowAxes then
    begin
      TChartAxisRenderer.DrawGrid(LCtx, ACanvas, LLayout);
    end;

    // 표시영역(markArea) — Charting.Marks 로 이동(순수 분리)
    DrawMarkAreas(ACanvas, LLayout, LXScale, LPlotRect);

    var LBarSlotCounts: TArray<Integer>;
    var LBarSlots := AssignBarSlots(AFigure, LBarSlotCounts);
    Result.BarSlots := LBarSlots;
    Result.BarSlotCounts := LBarSlotCounts;

    // 트레이스 클립 — reveal(<1) 이면 왼쪽 진행률 만큼만 노출(라인이 왼→오 로 그려지는 효과).
    var LTraceClip := LPlotRect;
    if AReveal < 1.0 then
    begin
      LTraceClip.Right := LPlotRect.Left + Max(0, AReveal) * LPlotRect.Width;
    end;

    ACanvas.PushClip(LTraceClip);
    try
      var LTraceIdx := -1;
      for var LTrace in AFigure.Data do
      begin
        Inc(LTraceIdx);
        if not LTrace.Visible then
        begin
          Continue;
        end;

        var LRenderer := TChartTraceRegistry.Find(LTrace.TraceType);
        if LRenderer <> nil then
        begin
          LCtx.BarGroupCount := LBarSlotCounts[LTraceIdx];
          LCtx.BarGroupIndex := LBarSlots[LTraceIdx];

          // 트레이스가 배정한 축의 스케일로 교체 후 렌더
          if (LTrace.HAxis = chaTop) and (LXScaleTop <> nil) then
          begin
            LCtx.XScale := LXScaleTop;
          end
          else
          begin
            LCtx.XScale := LXScale;
          end;

          if (LTrace.VAxis = cvaRight) and (LYScaleRight <> nil) then
          begin
            LCtx.YScale := LYScaleRight;
          end
          else
          begin
            LCtx.YScale := LYScale;
          end;

          // 호버 강조(ECharts focus:'series'): 대상은 선 굵게, 나머지는 알파를 낮춰 흐리게.
          // 트레이스의 Line/Fill/Marker 색·폭을 일시 변경 후 렌더가 끝나면 원복한다.
          var LSaveLineColor := LTrace.Line.Color;
          var LSaveLineWidth := LTrace.Line.Width;
          var LSaveFillColor := LTrace.Fill.Color;
          var LSaveFillColor2 := LTrace.Fill.Color2;
          var LSaveMarkerColor := LTrace.Marker.Color;
          var LSaveMarkerArr := LTrace.Marker.ColorArray;
          if AEmphasisIndex >= 0 then
          begin
            if LTraceIdx = AEmphasisIndex then
            begin
              if LTrace.Line.Width < 0.1 then
              begin
                LTrace.Line.Width := 2;
              end;

              LTrace.Line.Width := LTrace.Line.Width * 1.7;
            end
            else
            begin
              LTrace.Line.Color := DimAlpha(LSaveLineColor, 0.2);
              LTrace.Fill.Color := DimAlpha(LSaveFillColor, 0.2);
              LTrace.Fill.Color2 := DimAlpha(LSaveFillColor2, 0.2);
              LTrace.Marker.Color := DimAlpha(LSaveMarkerColor, 0.2);
              if Length(LSaveMarkerArr) > 0 then
              begin
                var LDimArr: TArray<TChartColor>;
                SetLength(LDimArr, Length(LSaveMarkerArr));
                for var K := 0 to High(LSaveMarkerArr) do
                begin
                  LDimArr[K] := DimAlpha(LSaveMarkerArr[K], 0.2);
                end;

                LTrace.Marker.ColorArray := LDimArr;
              end;
            end;
          end;

          try
            LRenderer.Render(LTrace, LCtx, ACanvas);
          finally
            if AEmphasisIndex >= 0 then
            begin
              LTrace.Line.Color := LSaveLineColor;
              LTrace.Line.Width := LSaveLineWidth;
              LTrace.Fill.Color := LSaveFillColor;
              LTrace.Fill.Color2 := LSaveFillColor2;
              LTrace.Marker.Color := LSaveMarkerColor;
              LTrace.Marker.ColorArray := LSaveMarkerArr;
            end;
          end;
        end
        else
        begin
          // 미등록 타입 — 조용히 사라지면 uses 누락을 디버깅하기 어렵다. 타입당 1회 경고.
          TChartTraceRegistry.WarnUnregistered(LTrace.TraceType);
        end;
      end;
    finally
      ACanvas.PopClip;
    end;

    // endLabel — 라인 끝(reveal 팁)에 'Name: 값' 라벨. plot 우측 여백에 클립 없이 표시.
    var LHasEndLabel := False;
    for var LT in AFigure.Data do
    begin
      if LT.Visible and LT.EndLabel then
      begin
        LHasEndLabel := True;
        Break;
      end;
    end;

    if LHasEndLabel then
    begin
      ACanvas.SetFont(LLayout.XAxis.LabelFontName, 9);
      var LClipX := LPlotRect.Left + Max(0, Min(1, AReveal)) * LPlotRect.Width;
      for var LT in AFigure.Data do
      begin
        if (not LT.Visible) or (not LT.EndLabel) then
        begin
          Continue;
        end;

        var LEN := Min(Length(LT.X), Length(LT.Y));
        if LEN = 0 then
        begin
          Continue;
        end;

        var LXs := LXScale;
        if (LT.HAxis = chaTop) and (LXScaleTop <> nil) then
        begin
          LXs := LXScaleTop;
        end;

        var LYs := LYScale;
        if (LT.VAxis = cvaRight) and (LYScaleRight <> nil) then
        begin
          LYs := LYScaleRight;
        end;

        // 팁 인덱스 — reveal 클립 경계 안의 마지막 유효점
        var LTip := -1;
        for var I := 0 to LEN - 1 do
        begin
          if IsNan(LT.X[I]) or IsNan(LT.Y[I]) then
          begin
            Continue;
          end;

          if LXs.Map(LT.X[I]) <= LClipX + 0.5 then
          begin
            LTip := I;
          end;
        end;

        if LTip < 0 then
        begin
          Continue;
        end;

        var LEPx := LXs.Map(LT.X[LTip]);
        var LEPy := LYs.Map(LT.Y[LTip]);
        var LTxt := LT.Name + ': ' + FormatRounded(LT.Y[LTip]);
        ACanvas.DrawText(LTxt, LEPx + 6, LEPy - 7, LT.Line.Color, ctaLeft);
      end;
    end;

    // 축/범례는 기본축 스케일 기준
    LCtx.XScale := LXScale;
    LCtx.YScale := LYScale;

    // 트레이스가 맡긴 글(막대 값) — 모든 트레이스 위에. reveal 중이면 드러난 데까지만
    for var LTopText in LCtx.TopTexts do
    begin
      if LTopText.X <= LTraceClip.Right + 0.5 then
      begin
        ACanvas.SetFont(LCtx.FontName, LTopText.FontSize);
        ACanvas.DrawText(LTopText.Text, LTopText.X, Max(ABase.Top, LTopText.Y), LTopText.Color, LTopText.Align);
      end;
    end;

    // 기준선(markLine) — Charting.Marks 로 이동(순수 분리)
    DrawMarkLines(ACanvas, LLayout, LXScale, LYScale, LPlotRect, ABase);

    // 표시점(markPoint) — Charting.Marks 로 이동(순수 분리)
    DrawMarkPoints(ACanvas, LLayout, LXScale, LYScale);

    if LLayout.ShowAxes then
    begin
      TChartAxisRenderer.DrawAxes(LCtx, ACanvas, LLayout);
    end;

    // visualMap piecewise 범례 — Charting.Decor 로 이동(순수 분리)
    if ADrawDecor then
    begin
      DrawVisualMapPieces(ACanvas, LLayout, ABase, LTitleBandTop);
    end;

    if ADrawDecor and LLayout.ShowLegend then
    begin
      Result.Legend := TChartLegendRenderer.Draw(AFigure, LCtx, ACanvas);
    end;

    // dataZoom 슬라이더(단일 plot) — 하단 밴드에 렌더.
    if LLayout.ShowDataZoom then
    begin
      var LSliderRect := TRectF.Create(LPlotRect.Left, ABase.Bottom - LZoomH + 6,
        LPlotRect.Right, ABase.Bottom - 6);
      var LPrevTr: TChartTrace := nil;
      if AFigure.Data.Count > 0 then
      begin
        LPrevTr := AFigure.Data[0];
      end;

      DrawSlider(ACanvas, LSliderRect, LPrevTr, LLayout.DataZoomStart, LLayout.DataZoomEnd, Result);
    end;

    // 제목/부제 — Charting.Decor 로 이동(순수 분리)
    if ADrawDecor then
    begin
      DrawTitle(ACanvas, LLayout, ABase, LMargin.Left, LTitleBandTop, Result.TitleRect, Result.SubtitleRect);
    end;

    // toolbox 아이콘 — Charting.Decor 로 이동(순수 분리)
    if ADrawDecor then
    begin
      DrawToolbox(ACanvas, LLayout, ABase, LMargin.Right, LTitleBandTop);
    end;

    // graphic 요소 — Charting.Decor 로 이동(순수 분리)
    if ADrawDecor then
    begin
      DrawGraphics(ACanvas, LLayout, ABase);
    end;

    // 차트 테두리(chart.borderWidth) — 외부마진 안쪽 콘텐츠 사각형에 그린다(맨 위, 기본 off).
    if ADrawDecor and LLayout.ShowBorder and (LLayout.BorderWidth > 0) then
    begin
      var LBorderRect := TRectF.Create(
        ABase.Left + LLayout.OuterMargin.Left,
        ABase.Top + LLayout.OuterMargin.Top,
        ABase.Right - LLayout.OuterMargin.Right,
        ABase.Bottom - LLayout.OuterMargin.Bottom);
      ACanvas.StrokeRect(LBorderRect, LLayout.BorderColor, LLayout.BorderWidth);
    end;
  finally
    LCtx.Free;
    LXScale.Free;
    LYScale.Free;
    LXScaleTop.Free;
    LYScaleRight.Free;
  end;
end;
{$ENDREGION}

end.