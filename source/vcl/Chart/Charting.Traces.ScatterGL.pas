/// <summary>scattergl 트레이스 렌더러 — 대용량 산점(수십만 점). GPU 대신 CPU 픽셀버퍼에
/// 강도 splat 후 premultiplied RGBA 로 1회 DrawPixels. 밀집 영역은 알파 누적으로 진해진다.
/// (ECharts scatterGL 의 CPU 등가물). 'scattergl' 자가 등록.</summary>
unit Charting.Traces.ScatterGL;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>scattergl 트레이스 렌더러 구현.</summary>
  TChartScatterGLRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>점을 CPU 픽셀버퍼에 찍은 뒤 DrawPixels 로 한 번에 출력한다.</summary>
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
  Charting.PixelBuffer;
{$ENDREGION}

{$REGION 'TChartScatterGLRenderer'}
procedure TChartScatterGLRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Min(Length(ATrace.X), Length(ATrace.Y));
  if LN = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LW := Round(LPlot.Width);
  var LH := Round(LPlot.Height);
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  var LBuf := TChartPixelBuffer.Create(LW, LH);
  try
    for var I := 0 to LN - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
      begin
        Continue;
      end;

      var LPx := ACtx.XScale.Map(ATrace.X[I]) - LPlot.Left;
      var LPy := ACtx.YScale.Map(ATrace.Y[I]) - LPlot.Top;
      LBuf.AddPoint(LPx, LPy, 1);
    end;

    // 강도 1당 알파 90 → 단일 점은 반투명, 밀집 영역은 포화
    var LRgba := LBuf.ToRgba(ATrace.Marker.Color, 90);
    ACanvas.DrawPixels(LPlot, LRgba, LW, LH, False);
  finally
    LBuf.Free;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('scattergl', TChartScatterGLRenderer.Create);

end.
