/// <summary>polar bar 트레이스 — 각도축(angleAxis) 카테고리마다 방사 방향 막대(부채꼴).
/// X=각도 인덱스, Y=막대 끝 반지름값, Base=막대 시작 반지름값(스택). plot 중심 기준.
/// angleCount 는 데이터에서 유도(max X+1). 반지름 최대는 전 트레이스 공통이 이상적이나
/// 여기선 자기 트레이스 Y 최대 기준(어댑터가 동일 스케일을 위해 Base/Y 를 누적값으로 전달).
/// 'polarbar' 자가 등록.</summary>
unit Charting.Traces.PolarBar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>polar bar 트레이스 렌더러 구현.</summary>
  TChartPolarBarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>각도 카테고리마다 방사 방향 막대(부채꼴)를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

const
  GRID: TChartColor = (Value: $FFDDDDDD);

{$REGION 'TChartPolarBarRenderer'}
// 부채꼴(링 세그먼트) 채움 — 각도 [AA0,AA1], 반지름 [AR0,AR1]. 각도는 라디안.
procedure FillSector(const ACanvas: TCanvasBase; ACx, ACy, AR0, AR1, AA0, AA1: Single; AColor: TChartColor);
begin
  // 수학각(반시계+, y 위) → PathArc 화면각(시계+, y 아래) 부호 반전.
  // 바깥 호 정방향 → 안쪽 호 역방향(도넛 섹터). AR0=0 이면 중심으로 직선.
  ACanvas.BeginPath;
  ACanvas.PathArc(ACx, ACy, AR1, -AA0, -(AA1 - AA0));
  if AR0 > 0 then
  begin
    ACanvas.PathArc(ACx, ACy, AR0, -AA1, AA1 - AA0);
  end
  else
  begin
    ACanvas.LineTo(ACx, ACy);
  end;

  ACanvas.ClosePath;
  ACanvas.FillPath(AColor);
end;

procedure TChartPolarBarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  // 막대 루프가 X[I](각도 인덱스)와 Y[I](반지름)를 함께 읽으므로 짧은 쪽 기준.
  var LN := Min(Length(ATrace.X), Length(ATrace.Y));
  if LN = 0 then
  begin
    Exit;
  end;

  // 각도 카테고리 수 = max(X)+1. 번호가 아닌 X(NaN·무한·범위 밖)는 막대가 없다.
  var LAngN := 1;
  for var I := 0 to High(ATrace.X) do
  begin
    LAngN := Max(LAngN, IndexFromValue(ATrace.X[I]) + 1);
  end;

  // 반지름 최대 — 공유값(PolarRMax) 우선, 없으면 자체 Y 최대.
  var LRMax: Double := ATrace.Polar.RMax;
  if LRMax <= 0 then
  begin
    for var I := 0 to LN - 1 do
    begin
      if (not IsNan(ATrace.Y[I])) and (ATrace.Y[I] > LRMax) then
      begin
        LRMax := ATrace.Y[I];
      end;
    end;
  end;

  if LRMax <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LMaxPx := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.85;

  const LRingCount = 5;

  // 축 장식(격자링·반경 눈금·둘레 카테고리 라벨)은 primary 트레이스만 1회 렌더(막대 뒤).
  if ATrace.Polar.Primary then
  begin
    // 동심원 격자
    for var R := 1 to LRingCount do
    begin
      var LRingPx := LMaxPx * R / LRingCount;
      StrokeCircle(ACanvas, LCx, LCy, LRingPx, GRID, 1);
    end;

    // 반경 눈금 라벨(상단 12시 spoke, 0..LRMax)
    ACanvas.SetFont(ACtx.FontName, 9);
    for var R := 0 to LRingCount do
    begin
      var LRv := LRMax * R / LRingCount;
      var LRy := LCy - LMaxPx * R / LRingCount;
      ACanvas.DrawText(FormatFloat('#,##0', LRv), LCx + 4, LRy - 6, SCArgb($FF999999), ctaLeft);
    end;

    // 둘레 카테고리 라벨(각 섹터 중앙 각도, 링 바깥).
    // 라벨 수는 각도 슬롯 수(LAngN)로 제한 — 초과분은 한 바퀴 돌아 기존 라벨과 겹친다.
    if Length(ATrace.Headers) > 0 then
    begin
      for var I := 0 to Min(Length(ATrace.Headers), LAngN) - 1 do
      begin
        var LTh := Pi / 2 - I / LAngN * 2 * Pi;
        var LLx := LCx + Cos(LTh) * (LMaxPx + 14);
        var LLy := LCy - Sin(LTh) * (LMaxPx + 14);
        var LAlign := ctaCenter;
        if Cos(LTh) > 0.3 then
        begin
          LAlign := ctaLeft;
        end
        else
        if Cos(LTh) < -0.3 then
        begin
          LAlign := ctaRight;
        end;

        ACanvas.DrawText(ATrace.Headers[I], LLx, LLy - 6, SCArgb($FF666666), LAlign);
      end;
    end;
  end;

  // 막대: 각 카테고리 = 각도 섹터. 시작 각 90°(상단), 시계방향.
  var LHalfW := (2 * Pi / LAngN) * 0.35;   // 막대 각폭의 절반(70% 점유)
  for var I := 0 to LN - 1 do
  begin
    var LIdx := IndexFromValue(ATrace.X[I]);
    if IsNan(ATrace.Y[I]) or (LIdx < 0) then
    begin
      Continue;
    end;

    var LTheta := Pi / 2 - LIdx / LAngN * 2 * Pi;
    var LBaseV := 0.0;
    if I <= High(ATrace.Base) then
    begin
      LBaseV := ATrace.Base[I];
    end;

    // 알파 0 = 투명 스페이서 → 그리지 않음(스택 base 용).
    if ATrace.Fill.Color.A = 0 then
    begin
      Continue;
    end;

    var LR0 := LBaseV / LRMax * LMaxPx;
    var LR1 := ATrace.Y[I] / LRMax * LMaxPx;
    FillSector(ACanvas, LCx, LCy, LR0, LR1, LTheta - LHalfW, LTheta + LHalfW, ATrace.Fill.Color);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('polarbar', TChartPolarBarRenderer.Create, [cptNonCartesian]);

end.
