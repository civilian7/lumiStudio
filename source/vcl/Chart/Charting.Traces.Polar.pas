/// <summary>polar 트레이스 — X=각도(도), Y=반지름. plot 중심 기준 방사 배치.
/// 동심원+반지름 라벨 + 각도 스포크+라벨(30°) + 데이터 라인(+마커). 'polar' 자가 등록.</summary>
unit Charting.Traces.Polar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>polar 트레이스 렌더러 구현.</summary>
  TChartPolarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X 를 각도, Y 를 반지름으로 plot 중심에서 방사 배치해 그린다.</summary>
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
  CP_POLAR_RINGS = 5;
  CP_GRID: TChartColor = (Value: $FFE0E0E0);
  CP_AXISLBL: TChartColor = (Value: $FF888888);

// 값 이상 최소 nice 수(1-2-5-10 진행). 6.28 → 10.
function NiceCeil(AValue: Double): Double;
begin
  if AValue <= 0 then
  begin
    Exit(1);
  end;

  var LExp := Floor(Log10(AValue));
  var LPow := Power(10, LExp);
  var LFrac := AValue / LPow;
  var LNice: Double;
  if LFrac <= 1 then
  begin
    LNice := 1;
  end
  else
  if LFrac <= 2 then
  begin
    LNice := 2;
  end
  else
  if LFrac <= 5 then
  begin
    LNice := 5;
  end
  else
  begin
    LNice := 10;
  end;

  Result := LNice * LPow;
end;

// 반지름 라벨 포맷(정수면 소수부 없이).
function FmtR(AValue: Double): string;
begin
  // 주의: Trunc 는 Int64 밖 값에 EInvalidOp 를 낸다 — 아주 큰 값은 실수 서식으로.
  if (Abs(AValue) < 1E15) and SameValue(AValue, Int(AValue)) then
  begin
    Result := IntToStr(Trunc(AValue));
  end
  else
  begin
    Result := Format('%.1f', [AValue], TFormatSettings.Invariant);
  end;
end;

{$REGION 'TChartPolarRenderer'}
procedure TChartPolarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRMaxData: Double := 0;
  for var LV in ATrace.Y do
  begin
    if CPIsFinite(LV) and (LV > LRMaxData) then
    begin
      LRMaxData := LV;
    end;
  end;

  if LRMaxData <= 0 then
  begin
    Exit;
  end;

  var LRMax := NiceCeil(LRMaxData);   // 축 최댓값(nice)

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LMaxPx := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.82;

  ACanvas.SetFont(ACtx.FontName, 9);
  var LTH := ACanvas.MeasureText('0').Height;

  // 동심원 + 반지름 라벨(0° 축=오른쪽)
  for var R := 1 to CP_POLAR_RINGS do
  begin
    var LRingPx := LMaxPx * R / CP_POLAR_RINGS;
    CPStrokeCircle(ACanvas, LCx, LCy, LRingPx, CP_GRID, 1);
    // 반지름 라벨은 0° 축선 살짝 위에 배치(0° 각도 라벨과 겹침 방지)
    ACanvas.DrawText(FmtR(LRMax * R / CP_POLAR_RINGS), LCx + LRingPx + 3, LCy - LTH - 1,
      CP_AXISLBL, ctaLeft);
  end;

  ACanvas.DrawText('0', LCx + 3, LCy - LTH - 1, CP_AXISLBL, ctaLeft);

  // 각도 스포크 + 라벨(30° 간격)
  for var A := 0 to 11 do
  begin
    var LDeg := A * 30;
    var LRad := DegToRad(LDeg);
    var LEx := LCx + Cos(LRad) * LMaxPx;
    var LEy := LCy - Sin(LRad) * LMaxPx;
    ACanvas.DrawLine(LCx, LCy, LEx, LEy, CP_GRID, 1);
    var LLx := LCx + Cos(LRad) * (LMaxPx + 16);
    var LLy := LCy - Sin(LRad) * (LMaxPx + 16) - LTH * 0.5;
    ACanvas.DrawText(IntToStr(LDeg), LLx, LLy, CP_AXISLBL, ctaCenter);
  end;

  // 데이터 라인(열린 폴리라인 — 각도 순서대로). NaN·무한 점은 건너뛰고 이웃끼리 잇는다.
  ACanvas.BeginPath;
  var LFirstPt := True;
  for var I := 0 to LCount - 1 do
  begin
    if not (CPIsFinite(ATrace.X[I]) and CPIsFinite(ATrace.Y[I])) then
    begin
      Continue;
    end;

    var LA := DegToRad(ATrace.X[I]);
    var LR := (ATrace.Y[I] / LRMax) * LMaxPx;
    var LPx := LCx + Cos(LA) * LR;
    var LPy := LCy - Sin(LA) * LR;
    if LFirstPt then
    begin
      ACanvas.MoveTo(LPx, LPy);
      LFirstPt := False;
    end
    else
    begin
      ACanvas.LineTo(LPx, LPy);
    end;
  end;

  ACanvas.StrokePath(ATrace.Line.Color, ATrace.Line.Width);

  // 마커(빈 원) — 데이터 점
  if ATrace.Mode in [cptmMarkers, cptmLinesMarkers] then
  begin
    var LMR := Max(3.0, ATrace.Marker.Size * 0.5);
    for var I := 0 to LCount - 1 do
    begin
      if not (CPIsFinite(ATrace.X[I]) and CPIsFinite(ATrace.Y[I])) then
      begin
        Continue;
      end;

      var LA := DegToRad(ATrace.X[I]);
      var LR := (ATrace.Y[I] / LRMax) * LMaxPx;
      var LPx := LCx + Cos(LA) * LR;
      var LPy := LCy - Sin(LA) * LR;
      ACanvas.FillCircle(LPx, LPy, LMR, ATrace.Line.Color);
      ACanvas.FillCircle(LPx, LPy, Max(1.0, LMR - 1.6), SCArgb($FFFFFFFF));
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('polar', TChartPolarRenderer.Create, [cptNonCartesian]);

end.
