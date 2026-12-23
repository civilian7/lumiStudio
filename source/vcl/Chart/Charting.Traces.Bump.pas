/// <summary>bump 트레이스 — 순위 변화 라인. X=시점, Y=순위(1이 위, YAxis.Inverse 로 반전).
/// 각 점에 큰 원 마커. Smooth 면 Catmull-Rom 곡선. 여러 엔티티는 각각 bump 트레이스. 'bump' 자가 등록.</summary>
unit Charting.Traces.Bump;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'bump' 트레이스 렌더러. 시점별 순위를 선과 원 마커로 잇는다.</summary>
  TChartBumpRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>NaN 이 아닌 점만 이어 순위 선을 그리고, 각 점에 원 마커를 찍는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartBumpRenderer'}
procedure TChartBumpRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LPts: TArray<TPointF>;
  SetLength(LPts, LCount);
  var LN := 0;
  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    LPts[LN] := PointF(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]));
    Inc(LN);
  end;

  SetLength(LPts, LN);
  if LN = 0 then
  begin
    Exit;
  end;

  var LWidth := ATrace.Line.Width;
  if LWidth <= 0 then
  begin
    LWidth := 3;
  end;

  // 라인 — smooth 면 Catmull-Rom→베지어, 아니면 직선
  if LN >= 2 then
  begin
    ACanvas.BeginPath;
    ACanvas.MoveTo(LPts[0].X, LPts[0].Y);
    if ATrace.Smooth then
    begin
      for var I := 0 to LN - 2 do
      begin
        var LP0 := LPts[Max(0, I - 1)];
        var LP1 := LPts[I];
        var LP2 := LPts[I + 1];
        var LP3 := LPts[Min(LN - 1, I + 2)];
        // Catmull-Rom → 3차 베지어 제어점(장력 1/6)
        var LC1 := PointF(LP1.X + (LP2.X - LP0.X) / 6, LP1.Y + (LP2.Y - LP0.Y) / 6);
        var LC2 := PointF(LP2.X - (LP3.X - LP1.X) / 6, LP2.Y - (LP3.Y - LP1.Y) / 6);
        ACanvas.BezierTo(LC1.X, LC1.Y, LC2.X, LC2.Y, LP2.X, LP2.Y);
      end;
    end
    else
    begin
      for var I := 1 to LN - 1 do
      begin
        ACanvas.LineTo(LPts[I].X, LPts[I].Y);
      end;
    end;

    ACanvas.StrokePath(ATrace.Line.Color, LWidth);
  end;

  // 각 순위 점에 큰 원 마커
  var LRadius := ATrace.Marker.Size * 0.5;
  if LRadius < 4 then
  begin
    LRadius := 7;
  end;

  var LDotColor := ATrace.Marker.Color;
  if LDotColor = SCArgb(0) then
  begin
    LDotColor := ATrace.Line.Color;
  end;

  for var I := 0 to LN - 1 do
  begin
    ACanvas.FillCircle(LPts[I].X, LPts[I].Y, LRadius, LDotColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('bump', TChartBumpRenderer.Create);

end.
