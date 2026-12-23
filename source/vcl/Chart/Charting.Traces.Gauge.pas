/// <summary>gauge 트레이스 3종 — 원형(ECharts 파리티)/원형270/선형 게이지.
/// 'gauge' 는 색 구간·눈금·라벨·바늘·중앙 값(detail)·이름(title)·progress 아크·다중 데이터를
/// 지원하는 ECharts 계기(TChartGaugeStyle 설정 기반). 'gaugecircular'/'gaugelinear' 는 단순 버전.
/// 스케일 미사용(plot 중심 배치). 세 렌더러 모두 자가 등록.</summary>
unit Charting.Traces.Gauge;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>원형 게이지 렌더러 — 'gauge'. ECharts gauge 파리티(색구간·눈금·라벨·detail·다중값).</summary>
  TChartGaugeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>원형 계기판에 색 구간·눈금·라벨·바늘·detail 값을 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

  /// <summary>원형(270도) 게이지 렌더러 — 'gaugecircular'.</summary>
  TChartGaugeCircularRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>270도 원호 게이지를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

  /// <summary>선형(가로 바) 게이지 렌더러 — 'gaugelinear'.</summary>
  TChartGaugeLinearRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>가로 바 게이지를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

  /// <summary>불릿 게이지 렌더러 — 'gaugebullet'. 정성 밴드(Gauge.Segments) 배경 +
  /// measure(Y[0]) 값 막대 + target(Y[1]) 세로 마커. KPI 대시보드용.</summary>
  TChartGaugeBulletRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>정성 밴드 배경 위에 측정값 막대와 목표 마커를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_GAUGE_BG: TChartColor = (Value: $FFE0E0E0);
  CP_GAUGE_VAL: TChartColor = (Value: $FF1F77B4);
  CP_GAUGE_NEEDLE: TChartColor = (Value: $FF333333);
  CP_GAUGE_TICK: TChartColor = (Value: $FF999999);

// 각도(라디안)의 반지름 AR 지점(화면 좌표, y 반전).
function ArcPt(ACx, ACy, AR: Single; AAngleRad: Double): TPointF;
begin
  Result.X := ACx + Cos(AAngleRad) * AR;
  Result.Y := ACy - Sin(AAngleRad) * AR;
end;

// PI(왼쪽)→0(오른쪽) 등, AFrom→ATo(라디안) 호를 두께 있게 stroke.
// 게이지는 수학각(반시계+, y 위) — PathArc 는 화면각(시계+, y 아래)이라 부호 반전 변환.
procedure StrokeArc(const ACanvas: TCanvasBase; ACx, ACy, AR: Single;
  AFrom, ATo: Double; AColor: TChartColor; AWidth: Single);
begin
  ACanvas.BeginPath;
  ACanvas.PathArc(ACx, ACy, AR, -AFrom, -(ATo - AFrom));
  ACanvas.StrokePath(AColor, AWidth);
end;

// 값 → [min,max] 분율. 클램프 0..1. NaN 값·범위는 0(바늘이 NaN 각도로 사라지지 않게).
function GaugeFrac(AValue, AMin, AMax: Double): Double;
begin
  if IsNan(AValue) or not (AMax > AMin) then
  begin
    Result := 0;
    Exit;
  end;

  Result := EnsureRange((AValue - AMin) / (AMax - AMin), 0, 1);
end;

// 분율 AFrac 에서의 색 — Segments 정지점 조회. 비면 CP_GAUGE_VAL.
function SegColorAt(const ASegs: TArray<TChartGaugeSegment>; AFrac: Double): TChartColor;
begin
  if Length(ASegs) = 0 then
  begin
    Result := CP_GAUGE_VAL;
    Exit;
  end;

  for var I := 0 to High(ASegs) do
  begin
    if AFrac <= ASegs[I].Stop + 1e-6 then
    begin
      Result := ASegs[I].Color;
      Exit;
    end;
  end;

  Result := ASegs[High(ASegs)].Color;
end;

// 게이지 값 서식(정수는 정수로, 소수는 최대 2자리).
function FmtGaugeVal(AValue: Double): string;
begin
  // 주의: Round 는 Int64 밖 값(무한 포함)에 EInvalidOp 를 낸다 — 아주 큰 값은 실수 서식으로.
  if (Abs(AValue) < 1E15) and SameValue(Frac(AValue), 0) then
  begin
    Result := IntToStr(Round(AValue));
  end
  else
  begin
    Result := FormatFloat('0.##', AValue);
  end;
end;

// detail.formatter 의 {value} 치환.
function ApplyDetailFormat(const AFmt: string; AValue: Double): string;
begin
  if AFmt = '' then
  begin
    Result := FmtGaugeVal(AValue);
    Exit;
  end;

  Result := StringReplace(AFmt, '{value}', FmtGaugeVal(AValue), [rfReplaceAll]);
end;

{$REGION 'TChartGaugeRenderer'}
procedure TChartGaugeRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LG := ATrace.Gauge;

  // 값·이름 — Gauge.Values 우선, 없으면 트레이스 Y.
  var LVals := LG.Values;
  if Length(LVals) = 0 then
  begin
    LVals := ATrace.Y;
  end;

  if Length(LVals) = 0 then
  begin
    Exit;
  end;

  var LNames := LG.Names;
  var LMin := LG.Min;
  var LMax := LG.Max;
  if LMax <= LMin then
  begin
    LMax := LMin + 1;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := LPlot.Left + LPlot.Width * LG.CenterX01;
  var LCy := LPlot.Top + LPlot.Height * LG.CenterY01;
  var LR := Min(LPlot.Width, LPlot.Height) * 0.5 * LG.Radius01;
  if LR <= 0 then
  begin
    Exit;
  end;

  var LScale := LR / 200;   // ECharts px(반지름 ≈200 기준)를 현재 반지름 비례로 스케일
  var LThick := LR * 0.08;
  if LG.AxisWidth > 0 then
  begin
    LThick := LG.AxisWidth * LScale;
  end;

  var LBandR := LR - LThick * 0.5;   // 색구간/축선 중심선 반지름(안쪽 정렬)
  var LInner := LR - LThick;          // 밴드 안쪽 가장자리

  var LStartR := DegToRad(LG.StartAngleDeg);
  var LEndR := DegToRad(LG.EndAngleDeg);

  // 1) 축 밴드 — 색 구간 또는 단색 배경.
  if Length(LG.Segments) > 0 then
  begin
    var LPrev := 0.0;
    for var I := 0 to High(LG.Segments) do
    begin
      var LStop := EnsureRange(LG.Segments[I].Stop, 0, 1);
      var La := LStartR + (LEndR - LStartR) * LPrev;
      var Lb := LStartR + (LEndR - LStartR) * LStop;
      StrokeArc(ACanvas, LCx, LCy, LBandR, La, Lb, LG.Segments[I].Color, LThick);
      LPrev := LStop;
    end;
  end
  else
  begin
    StrokeArc(ACanvas, LCx, LCy, LBandR, LStartR, LEndR, CP_GAUGE_BG, LThick);
  end;

  // 2) 눈금(스플릿라인 + 보조 틱).
  var LSplitLen := LR * 0.09;
  var LTickLen := LR * 0.05;
  var LSplitN := Max(1, LG.SplitNumber);
  var LTickN := Max(1, LG.TickSplitNumber);
  for var I := 0 to LSplitN do
  begin
    var LFrac := I / LSplitN;
    var LA := LStartR + (LEndR - LStartR) * LFrac;

    if LG.ShowSplitLine then
    begin
      var LP1 := ArcPt(LCx, LCy, LInner, LA);
      var LP2 := ArcPt(LCx, LCy, LInner - LSplitLen, LA);
      ACanvas.DrawLine(LP1.X, LP1.Y, LP2.X, LP2.Y, CP_GAUGE_TICK, Max(1, LScale * 2));
    end;

    // 보조 틱 — 이 주 눈금과 다음 주 눈금 사이.
    if LG.ShowAxisTick and (I < LSplitN) then
    begin
      for var K := 1 to LTickN - 1 do
      begin
        var LTf := (I + K / LTickN) / LSplitN;
        var LTa := LStartR + (LEndR - LStartR) * LTf;
        var LT1 := ArcPt(LCx, LCy, LInner, LTa);
        var LT2 := ArcPt(LCx, LCy, LInner - LTickLen, LTa);
        ACanvas.DrawLine(LT1.X, LT1.Y, LT2.X, LT2.Y, CP_GAUGE_TICK, Max(1, LScale));
      end;
    end;
  end;

  // 3) 축 숫자 라벨.
  if LG.ShowAxisLabel then
  begin
    ACanvas.SetFont(ACtx.FontName, Max(9, Round(LR * 0.09)));
    var LLabelR := LInner - LSplitLen - LR * 0.11;
    for var I := 0 to LSplitN do
    begin
      var LFrac := I / LSplitN;
      var LA := LStartR + (LEndR - LStartR) * LFrac;
      var LP := ArcPt(LCx, LCy, LLabelR, LA);
      var LTxt := FmtGaugeVal(LMin + (LMax - LMin) * LFrac);
      var LSz := ACanvas.MeasureText(LTxt);
      ACanvas.DrawText(LTxt, LP.X, LP.Y - LSz.cy * 0.5, ACtx.LabelColor, ctaCenter);
    end;
  end;

  // 4) progress 아크 + 바늘(값 항목별).
  var LProgW := LThick;
  if LG.ProgressWidth > 0 then
  begin
    LProgW := LG.ProgressWidth * LScale;
  end;

  for var Vi := 0 to High(LVals) do
  begin
    var LFrac := GaugeFrac(LVals[Vi], LMin, LMax);
    var LValAngle := LStartR + (LEndR - LStartR) * LFrac;

    // 항목 색 — itemStyle.color > 구간색 > colorway/테마.
    var LItemCol := CP_GAUGE_VAL;
    if LG.HasItemColor then
    begin
      LItemCol := LG.ItemColor;
    end
    else
    if Length(LG.Segments) > 0 then
    begin
      LItemCol := SegColorAt(LG.Segments, LFrac);
    end
    else
    if Length(LVals) > 1 then
    begin
      LItemCol := CPColorwayAt(Vi);
    end;

    if LG.ShowProgress then
    begin
      StrokeArc(ACanvas, LCx, LCy, LBandR, LStartR, LValAngle, LItemCol, LProgW);
      if LG.RoundCap then
      begin
        var LC0 := ArcPt(LCx, LCy, LBandR, LStartR);
        var LC1 := ArcPt(LCx, LCy, LBandR, LValAngle);
        ACanvas.FillCircle(LC0.X, LC0.Y, LProgW * 0.5, LItemCol);
        ACanvas.FillCircle(LC1.X, LC1.Y, LProgW * 0.5, LItemCol);
      end;
    end;

    if LG.ShowPointer then
    begin
      var LNeedleCol := CP_GAUGE_NEEDLE;
      if LG.HasItemColor or (Length(LG.Segments) > 0) or (Length(LVals) > 1) then
      begin
        LNeedleCol := LItemCol;
      end;

      var LTip := ArcPt(LCx, LCy, LR * 0.6, LValAngle);
      ACanvas.DrawLine(LCx, LCy, LTip.X, LTip.Y, LNeedleCol, Max(2, LR * 0.02));
    end;
  end;

  // 5) 중앙 허브.
  if LG.ShowPointer then
  begin
    ACanvas.FillCircle(LCx, LCy, Max(3, LR * 0.04), CP_GAUGE_NEEDLE);
  end;

  // 6) detail(값) + title(이름).
  var LMulti := Length(LVals) > 1;
  for var Vi := 0 to High(LVals) do
  begin
    var LFrac := GaugeFrac(LVals[Vi], LMin, LMax);

    var LDetCol := CP_GAUGE_NEEDLE;
    if LG.HasItemColor then
    begin
      LDetCol := LG.ItemColor;
    end
    else
    if Length(LG.Segments) > 0 then
    begin
      LDetCol := SegColorAt(LG.Segments, LFrac);
    end
    else
    if LMulti then
    begin
      LDetCol := CPColorwayAt(Vi);
    end;

    // 위치 — 항목별 offsetCenter 우선, 없으면 다중=수평 분산 / 단일=시리즈 기본.
    var LTx := LCx + LR * LG.TitleOffX;
    var LTitleY := LCy + LR * LG.TitleOffY;
    var LDx := LCx + LR * LG.DetailOffX;
    var LDetY := LCy + LR * LG.DetailOffY;

    // OffX/OffY 는 독립 설정 가능한 프로퍼티 — 양쪽 길이 모두 검사(불일치 시 범위 밖 접근).
    if (Vi < Length(LG.ItemTitleOffX)) and (Vi < Length(LG.ItemTitleOffY)) then
    begin
      LTx := LCx + LR * LG.ItemTitleOffX[Vi];
      LTitleY := LCy + LR * LG.ItemTitleOffY[Vi];
    end
    else
    if LMulti then
    begin
      LTx := LCx + (Vi - (Length(LVals) - 1) * 0.5) * LR * 0.6;
      LTitleY := LCy + LR * 0.34;
    end;

    if (Vi < Length(LG.ItemDetailOffX)) and (Vi < Length(LG.ItemDetailOffY)) then
    begin
      LDx := LCx + LR * LG.ItemDetailOffX[Vi];
      LDetY := LCy + LR * LG.ItemDetailOffY[Vi];
    end
    else
    if LMulti then
    begin
      LDx := LCx + (Vi - (Length(LVals) - 1) * 0.5) * LR * 0.6;
      LDetY := LCy + LR * 0.50;
    end;

    if LG.ShowTitle and (Vi < Length(LNames)) and (LNames[Vi] <> '') then
    begin
      ACanvas.SetFont(ACtx.FontName, Max(9, Round(LR * 0.09)));
      var LNSz := ACanvas.MeasureText(LNames[Vi]);
      ACanvas.DrawText(LNames[Vi], LTx, LTitleY - LNSz.cy * 0.5, ACtx.LabelColor, ctaCenter);
    end;

    if LG.ShowDetail then
    begin
      var LDetFont := Max(12, Round(LR * 0.18));
      if LMulti then
      begin
        LDetFont := Max(11, Round(LR * 0.12));
      end;

      ACanvas.SetFont(ACtx.FontName, LDetFont, True);
      var LDetTxt := ApplyDetailFormat(LG.DetailFormatter, LVals[Vi]);
      var LDSz := ACanvas.MeasureText(LDetTxt);
      ACanvas.DrawText(LDetTxt, LDx, LDetY - LDSz.cy * 0.5, LDetCol, ctaCenter);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TChartGaugeCircularRenderer'}
procedure TChartGaugeCircularRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if Length(ATrace.Y) = 0 then
  begin
    Exit;
  end;

  var LMin: Double := 0;
  var LMax: Double := 1;
  if Length(ATrace.X) >= 2 then
  begin
    LMin := ATrace.X[0];
    LMax := ATrace.X[1];
  end;

  var LFrac := GaugeFrac(ATrace.Y[0], LMin, LMax);

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LR := Min(LPlot.Width, LPlot.Height) * 0.38;
  var LThick := LR * 0.22;

  // 270도 호: 좌하단(225도=1.25π) → 시계방향 → 우하단(-45도=-0.25π).
  var LStart := Pi * 1.25;
  var LEnd := -Pi * 0.25;
  var LValAngle := LStart + (LEnd - LStart) * LFrac;

  StrokeArc(ACanvas, LCx, LCy, LR, LStart, LEnd, CP_GAUGE_BG, LThick);
  StrokeArc(ACanvas, LCx, LCy, LR, LStart, LValAngle, CP_GAUGE_VAL, LThick);

  // 바늘
  var LTip := ArcPt(LCx, LCy, LR, LValAngle);
  ACanvas.DrawLine(LCx, LCy, LTip.X, LTip.Y, CP_GAUGE_NEEDLE, 3);
  ACanvas.FillCircle(LCx, LCy, 5, CP_GAUGE_NEEDLE);
end;
{$ENDREGION}

{$REGION 'TChartGaugeLinearRenderer'}
procedure TChartGaugeLinearRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if Length(ATrace.Y) = 0 then
  begin
    Exit;
  end;

  var LMin: Double := 0;
  var LMax: Double := 1;
  if Length(ATrace.X) >= 2 then
  begin
    LMin := ATrace.X[0];
    LMax := ATrace.X[1];
  end;

  var LFrac := GaugeFrac(ATrace.Y[0], LMin, LMax);

  var LPlot := ACtx.PlotRect;
  // 중앙 가로 트랙 — 폭의 80%, 두께는 높이의 18%
  var LTrackW := LPlot.Width * 0.8;
  var LLeft := LPlot.Left + (LPlot.Width - LTrackW) * 0.5;
  var LThick := LPlot.Height * 0.18;
  var LTop := (LPlot.Top + LPlot.Bottom) * 0.5 - LThick * 0.5;
  var LBot := LTop + LThick;

  // 배경 트랙 + 값 채움
  ACanvas.FillRect(TRectF.Create(LLeft, LTop, LLeft + LTrackW, LBot), CP_GAUGE_BG);
  ACanvas.FillRect(TRectF.Create(LLeft, LTop, LLeft + LTrackW * LFrac, LBot), CP_GAUGE_VAL);

  // 값 위치 마커(세로선)
  var LMx := LLeft + LTrackW * LFrac;
  ACanvas.DrawLine(LMx, LTop - LThick * 0.3, LMx, LBot + LThick * 0.3, CP_GAUGE_NEEDLE, 3);
end;
{$ENDREGION}

{$REGION 'TChartGaugeBulletRenderer'}
procedure TChartGaugeBulletRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if Length(ATrace.Y) = 0 then
  begin
    Exit;
  end;

  var LMin: Double := 0;
  var LMax: Double := 100;
  if Length(ATrace.X) >= 2 then
  begin
    LMin := ATrace.X[0];
    LMax := ATrace.X[1];
  end;

  var LMeasure := ATrace.Y[0];
  var LHasTarget := Length(ATrace.Y) >= 2;

  var LPlot := ACtx.PlotRect;
  var LTrackW := LPlot.Width * 0.85;
  var LLeft := LPlot.Left + (LPlot.Width - LTrackW) * 0.5;
  var LThick := LPlot.Height * 0.30;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LTop := LCy - LThick * 0.5;
  var LBot := LCy + LThick * 0.5;

  // 배경 정성 밴드 — Segments 가 있으면 누적 분율 구간을 옅은→진한 회색으로, 없으면 전체 연회색.
  var LG := ATrace.Gauge;
  if Length(LG.Segments) > 0 then
  begin
    var LPrev := 0.0;
    for var I := 0 to High(LG.Segments) do
    begin
      var LStop := LG.Segments[I].Stop;
      var LX0 := LLeft + LTrackW * LPrev;
      var LX1 := LLeft + LTrackW * LStop;
      ACanvas.FillRect(TRectF.Create(LX0, LTop, LX1, LBot), LG.Segments[I].Color);
      LPrev := LStop;
    end;
  end
  else
  begin
    ACanvas.FillRect(TRectF.Create(LLeft, LTop, LLeft + LTrackW, LBot), CP_GAUGE_BG);
  end;

  // measure 값 막대 — 트랙 중앙 얇게(두께 40%), min~measure.
  var LMeasureFrac := GaugeFrac(LMeasure, LMin, LMax);
  var LBarThick := LThick * 0.40;
  var LBarColor := CP_GAUGE_VAL;
  if LG.HasItemColor then
  begin
    LBarColor := LG.ItemColor;
  end;

  ACanvas.FillRect(TRectF.Create(LLeft, LCy - LBarThick * 0.5,
    LLeft + LTrackW * LMeasureFrac, LCy + LBarThick * 0.5), LBarColor);

  // target 마커 — 세로선(트랙보다 김).
  if LHasTarget then
  begin
    var LTargetFrac := GaugeFrac(ATrace.Y[1], LMin, LMax);
    var LTx := LLeft + LTrackW * LTargetFrac;
    ACanvas.DrawLine(LTx, LTop - LThick * 0.25, LTx, LBot + LThick * 0.25, CP_GAUGE_NEEDLE, 3);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('gauge', TChartGaugeRenderer.Create, [cptNonCartesian]);
  TChartTraceRegistry.RegisterRenderer('gaugecircular', TChartGaugeCircularRenderer.Create, [cptNonCartesian]);
  TChartTraceRegistry.RegisterRenderer('gaugelinear', TChartGaugeLinearRenderer.Create, [cptNonCartesian]);
  TChartTraceRegistry.RegisterRenderer('gaugebullet', TChartGaugeBulletRenderer.Create, [cptNonCartesian]);

end.
