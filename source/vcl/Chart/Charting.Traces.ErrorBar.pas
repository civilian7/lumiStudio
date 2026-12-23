/// <summary>errorbar 트레이스 — 각 점에 수직 Y 오차막대(±ErrorY)와 캡, 그리고 마커.
/// 'errorbar' 자가 등록. ErrorY 가 없으면 마커만.</summary>
unit Charting.Traces.ErrorBar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>errorbar 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartErrorBarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>ErrorY 가 있으면 점마다 ±오차막대와 캡을 먼저 그리고, 그 위에 마커를 찍는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  CP_CAP_HALF = 4;   // 오차막대 캡 절반 폭(px)

{$REGION 'TChartErrorBarRenderer'}
procedure TChartErrorBarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LErr := ATrace.ErrorY;
  var LHasErr := Length(LErr) >= LCount;

  // 오차막대 (마커보다 먼저 — 마커가 위에)
  if LHasErr then
  begin
    for var I := 0 to LCount - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(LErr[I]) then
      begin
        Continue;
      end;

      var LPx := ACtx.XScale.Map(ATrace.X[I]);
      var LTop := ACtx.YScale.Map(ATrace.Y[I] + LErr[I]);
      var LBot := ACtx.YScale.Map(ATrace.Y[I] - LErr[I]);
      ACanvas.DrawLine(LPx, LTop, LPx, LBot, ATrace.Line.Color, ATrace.Line.Width);
      ACanvas.DrawLine(LPx - CP_CAP_HALF, LTop, LPx + CP_CAP_HALF, LTop, ATrace.Line.Color, ATrace.Line.Width);
      ACanvas.DrawLine(LPx - CP_CAP_HALF, LBot, LPx + CP_CAP_HALF, LBot, ATrace.Line.Color, ATrace.Line.Width);
    end;
  end;

  // 마커
  var LRadius := ATrace.Marker.Size * 0.5;
  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    ACanvas.FillCircle(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]),
      LRadius, ATrace.Marker.Color);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('errorbar', TChartErrorBarRenderer.Create);

end.
