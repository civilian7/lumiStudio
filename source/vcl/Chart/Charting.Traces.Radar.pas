/// <summary>radar 트레이스 렌더러 — 다축 레이더(스파이더) 차트. plot 중심에서 N개 축을 방사,
/// 동심 다각형 그리드 + 스포크 + 축 라벨(Headers) 위에 값(Y) 폴리곤을 채워 그린다.
/// 값은 축마다 X(최댓값)·Base(최솟값) 눈금으로 잰다 — TChartFigure.AddRadar 가 채운다. 눈금이 없으면
/// 그 트레이스의 최댓값(+15%)으로 잰다. 스케일 미사용. 'radar' 자가 등록.</summary>
unit Charting.Traces.Radar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>radar 트레이스 렌더러 구현.</summary>
  TChartRadarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>plot 중심에서 N 개 축으로 뻗는 다각형을 축 눈금(X·Base) 기준으로 그린다.</summary>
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

// 축 I 에서 값 AValue 가 반지름의 몇 분의 몇인지(0..1.15). 축 눈금(X 최댓값·Base 최솟값)이 있으면 그것으로,
// 없으면 트레이스 자신의 최댓값 AOwnMax 로 잰다.
function RadarFrac(const ATrace: TChartTrace; AIndex: Integer; AValue, AOwnMax: Double): Double;
begin
  if not CPIsFinite(AValue) then
  begin
    Exit(0);
  end;

  if AIndex < Length(ATrace.X) then
  begin
    var LHi := ATrace.X[AIndex];
    var LLo: Double := 0;
    if AIndex < Length(ATrace.Base) then
    begin
      LLo := ATrace.Base[AIndex];
    end;

    if not (CPIsFinite(LHi) and CPIsFinite(LLo)) or (LHi <= LLo) then
    begin
      Exit(0);
    end;

    Result := (AValue - LLo) / (LHi - LLo);
  end
  else
  begin
    if AOwnMax <= 0 then
    begin
      Exit(0);
    end;

    Result := AValue / AOwnMax;
  end;

  // 주의: 반지름은 0 이상이다 — 음수를 그대로 쓰면 꼭짓점이 반대편 스포크로 넘어가 다각형이 접힌다.
  Result := EnsureRange(Result, 0, 1.15);
end;

const
  CP_RADAR_RINGS = 4;                    // 동심 그리드 링 수
  CP_RADAR_GRID: TChartColor = (Value: $FFD8D8D8);   // 그리드/스포크 색

{$REGION 'TChartRadarRenderer'}
procedure TChartRadarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Length(ATrace.Y);
  if LN < 3 then
  begin
    Exit;
  end;

  // 눈금이 없는 트레이스의 대체 기준 — 자기 최댓값(+15% 헤드룸)
  var LMax: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    if CPIsFinite(ATrace.Y[I]) and (ATrace.Y[I] > LMax) then
    begin
      LMax := ATrace.Y[I];
    end;
  end;

  LMax := LMax * 1.15;
  if (Length(ATrace.X) < LN) and (LMax <= 0) then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LR := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.72;

  // 동심 다각형 그리드
  for var LRing := 1 to CP_RADAR_RINGS do
  begin
    var LRR := LR * LRing / CP_RADAR_RINGS;
    ACanvas.BeginPath;
    for var I := 0 to LN - 1 do
    begin
      var LA := -Pi / 2 + I * 2 * Pi / LN;
      var LPx := LCx + Cos(LA) * LRR;
      var LPy := LCy + Sin(LA) * LRR;
      if I = 0 then
      begin
        ACanvas.MoveTo(LPx, LPy);
      end
      else
      begin
        ACanvas.LineTo(LPx, LPy);
      end;
    end;

    ACanvas.ClosePath;
    ACanvas.StrokePath(CP_RADAR_GRID, 1.0);
  end;

  // 스포크 + 축 라벨
  ACanvas.SetFont(ACtx.FontName, 9);
  var LHasLabels := Length(ATrace.Headers) > 0;
  for var I := 0 to LN - 1 do
  begin
    var LA := -Pi / 2 + I * 2 * Pi / LN;
    ACanvas.DrawLine(LCx, LCy, LCx + Cos(LA) * LR, LCy + Sin(LA) * LR, CP_RADAR_GRID, 1.0);

    if LHasLabels and (I < Length(ATrace.Headers)) then
    begin
      var LLx := LCx + Cos(LA) * (LR + 12);
      var LLy := LCy + Sin(LA) * (LR + 12);
      var LAlign := ctaCenter;
      if Cos(LA) > 0.3 then
      begin
        LAlign := ctaLeft;
      end
      else
      if Cos(LA) < -0.3 then
      begin
        LAlign := ctaRight;
      end;

      ACanvas.DrawText(ATrace.Headers[I], LLx, LLy - 7, ACtx.LabelColor, LAlign);
    end;
  end;

  // 값 폴리곤 — 반투명 채움 + 외곽선
  var LColor := ATrace.Line.Color;
  var LFill := SCArgb((LColor.Value and $00FFFFFF) or $55000000);

  ACanvas.BeginPath;
  for var I := 0 to LN - 1 do
  begin
    var LA := -Pi / 2 + I * 2 * Pi / LN;
    var LRad := LR * RadarFrac(ATrace, I, ATrace.Y[I], LMax);
    var LPx := LCx + Cos(LA) * LRad;
    var LPy := LCy + Sin(LA) * LRad;
    if I = 0 then
    begin
      ACanvas.MoveTo(LPx, LPy);
    end
    else
    begin
      ACanvas.LineTo(LPx, LPy);
    end;
  end;

  ACanvas.ClosePath;
  ACanvas.FillPath(LFill);
  ACanvas.StrokePath(LColor, 2.0);

  // 꼭짓점 마커
  for var I := 0 to LN - 1 do
  begin
    var LV := ATrace.Y[I];
    if not CPIsFinite(LV) then
    begin
      Continue;
    end;

    var LA := -Pi / 2 + I * 2 * Pi / LN;
    var LRad := LR * RadarFrac(ATrace, I, LV, LMax);
    ACanvas.FillCircle(LCx + Cos(LA) * LRad, LCy + Sin(LA) * LRad, 3, LColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('radar', TChartRadarRenderer.Create, [cptNonCartesian]);

end.
