/// <summary>map 트레이스 렌더러 — 코로플레스 지도. ATrace.Geo.Shapes(파싱된 GeoJSON)의 피처를
/// 등거리 근사 투영(경도×cos(중위도))으로 plot 에 맞춰 그리고, Headers→Y 값으로 색을 채운다.
/// 값 없는 피처는 회색. 국경 스트로크, 피처 30개 이하면 이름 라벨. 'map' 자가 등록.</summary>
unit Charting.Traces.Map;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>map 트레이스 렌더러 구현.</summary>
  TChartMapRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Geo.Shapes 피처를 이름별 값에 따라 칠한다(코로플레스).</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  System.Generics.Collections,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_MAP_BORDER: TChartColor = (Value: $FF9AA0A6);
  CP_MAP_EMPTY: TChartColor = (Value: $FFE4E6E8);

{$REGION 'TChartMapRenderer'}
procedure TChartMapRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LGeo := ATrace.Geo.Shapes;
  if (LGeo = nil) or (LGeo.Count = 0) then
  begin
    Exit;
  end;

  // 이름→값 매핑 + 값 범위
  var LVals := TDictionary<string, Double>.Create;
  try
    var LVMin := Infinity;
    var LVMax := NegInfinity;
    var LHasVals := (Length(ATrace.Y) > 0) and (Length(ATrace.Headers) > 0);
    if LHasVals then
    begin
      for var I := 0 to Min(High(ATrace.Y), High(ATrace.Headers)) do
      begin
        // 주의: NaN·무한은 범위에도 사전에도 넣지 않는다 — Min/Max 가 NaN 을 물고 놓지 않아 모든 피처가 끝 색이 된다.
        // 빠진 피처는 빈 색(CP_MAP_EMPTY)으로 남는다.
        if not CPIsFinite(ATrace.Y[I]) then
        begin
          Continue;
        end;

        LVals.AddOrSetValue(ATrace.Headers[I], ATrace.Y[I]);
        LVMin := Min(LVMin, ATrace.Y[I]);
        LVMax := Max(LVMax, ATrace.Y[I]);
      end;
    end;

    if LVMax <= LVMin then
    begin
      LVMax := LVMin + 1;
    end;

    // 투영(등거리 근사) — 경도는 중위도 cos 로 축소
    var LMidLat := (LGeo.MinLat + LGeo.MaxLat) * 0.5 * Pi / 180;
    var LSLon := Cos(LMidLat);
    if LSLon < 0.1 then
    begin
      LSLon := 0.1;
    end;

    var LPMinX := LGeo.MinLon * LSLon;
    var LPMaxX := LGeo.MaxLon * LSLon;
    var LPMinY := -LGeo.MaxLat;   // 북쪽이 위
    var LPMaxY := -LGeo.MinLat;
    var LGW := LPMaxX - LPMinX;
    var LGH := LPMaxY - LPMinY;
    if (LGW <= 0) or (LGH <= 0) then
    begin
      Exit;
    end;

    var LPlot := ACtx.PlotRect;
    var LMargin := 10.0;
    var LAvW := LPlot.Width - 2 * LMargin;
    var LAvH := LPlot.Height - 2 * LMargin;
    var LScale := Min(LAvW / LGW, LAvH / LGH);
    var LOffX := LPlot.Left + LMargin + (LAvW - LGW * LScale) * 0.5;
    var LOffY := LPlot.Top + LMargin + (LAvH - LGH * LScale) * 0.5;

    var LScaleName := ATrace.Colorscale;
    if LScaleName = '' then
    begin
      LScaleName := 'Viridis';
    end;

    var LShowLabels := LGeo.Count <= 30;
    if LShowLabels then
    begin
      // 피처 루프 밖 1회 — 라벨 폰트는 전 피처 동일(루프 내 SetFont 는 D2D 포맷 재생성)
      ACanvas.SetFont(ACtx.FontName, 8);
    end;

    for var Fi := 0 to LGeo.Count - 1 do
    begin
      var LFeat := LGeo.Features[Fi];

      var LColor := CP_MAP_EMPTY;
      var LVal: Double;
      if LHasVals and LVals.TryGetValue(LFeat.Name, LVal) then
      begin
        LColor := CPColorscale(LScaleName, (LVal - LVMin) / (LVMax - LVMin));
      end;

      // 라벨용 최대 링 추적
      var LBestLen := 0;
      var LLx := 0.0;
      var LLy := 0.0;

      for var Ri := 0 to High(LFeat.Rings) do
      begin
        var LRing := LFeat.Rings[Ri];
        if Length(LRing) < 3 then
        begin
          Continue;
        end;

        var LSumX := 0.0;
        var LSumY := 0.0;
        ACanvas.BeginPath;
        for var K := 0 to High(LRing) do
        begin
          var LSx := LOffX + (LRing[K].X * LSLon - LPMinX) * LScale;
          var LSy := LOffY + (-LRing[K].Y - LPMinY) * LScale;
          if K = 0 then
          begin
            ACanvas.MoveTo(LSx, LSy);
          end
          else
          begin
            ACanvas.LineTo(LSx, LSy);
          end;

          LSumX := LSumX + LSx;
          LSumY := LSumY + LSy;
        end;

        ACanvas.ClosePath;
        ACanvas.FillPath(LColor);
        ACanvas.StrokePath(CP_MAP_BORDER, 0.6);

        if Length(LRing) > LBestLen then
        begin
          LBestLen := Length(LRing);
          LLx := LSumX / Length(LRing);
          LLy := LSumY / Length(LRing);
        end;
      end;

      if LShowLabels and (LBestLen > 0) and (LFeat.Name <> '') then
      begin
        ACanvas.DrawText(LFeat.Name, LLx, LLy - 6, ACtx.LabelColor, ctaCenter);
      end;
    end;

    // 지도 위 오버레이 선분(비행경로 등) — 동일 투영
    var LLn := Length(ATrace.Geo.Lines);
    var LLi := 0;
    while LLi + 3 < LLn do
    begin
      var LX1 := LOffX + (ATrace.Geo.Lines[LLi] * LSLon - LPMinX) * LScale;
      var LY1 := LOffY + (-ATrace.Geo.Lines[LLi + 1] - LPMinY) * LScale;
      var LX2 := LOffX + (ATrace.Geo.Lines[LLi + 2] * LSLon - LPMinX) * LScale;
      var LY2 := LOffY + (-ATrace.Geo.Lines[LLi + 3] - LPMinY) * LScale;
      ACanvas.DrawLine(LX1, LY1, LX2, LY2, SCArgb($A0EE6666), 1);
      LLi := LLi + 4;
    end;

    // 지도 위 오버레이 산점 — 동일 투영으로 마커
    var LPtN := Min(Length(ATrace.Geo.PtLon), Length(ATrace.Geo.PtLat));
    if LPtN > 0 then
    begin
      var LPMin := Infinity;
      var LPMax := NegInfinity;
      var LHasPV := Length(ATrace.Geo.PtVal) >= LPtN;
      if LHasPV then
      begin
        for var I := 0 to LPtN - 1 do
        begin
          if CPIsFinite(ATrace.Geo.PtVal[I]) then
          begin
            LPMin := Min(LPMin, ATrace.Geo.PtVal[I]);
            LPMax := Max(LPMax, ATrace.Geo.PtVal[I]);
          end;
        end;
      end;

      for var I := 0 to LPtN - 1 do
      begin
        if not (CPIsFinite(ATrace.Geo.PtLon[I]) and CPIsFinite(ATrace.Geo.PtLat[I])) then
        begin
          Continue;
        end;

        var LSx := LOffX + (ATrace.Geo.PtLon[I] * LSLon - LPMinX) * LScale;
        var LSy := LOffY + (-ATrace.Geo.PtLat[I] - LPMinY) * LScale;
        var LR := 4.0;
        var LC := SCArgb($FFEE6666);
        if LHasPV and (LPMax > LPMin) and CPIsFinite(ATrace.Geo.PtVal[I]) then
        begin
          var LT := (ATrace.Geo.PtVal[I] - LPMin) / (LPMax - LPMin);
          LR := 3 + LT * 12;
          LC := CPColorscale(LScaleName, LT);
        end;

        ACanvas.FillCircle(LSx, LSy, LR, LC);
      end;
    end;
  finally
    LVals.Free;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('map', TChartMapRenderer.Create, [cptNonCartesian]);

end.
