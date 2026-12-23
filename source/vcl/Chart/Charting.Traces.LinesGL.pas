/// <summary>linesgl 트레이스 렌더러 — 대용량 라인 번들(수천~수만 선분).
/// X/Y 는 폴리라인들을 NaN 으로 구분한 평탄 배열. 각 선분을 CPU 픽셀버퍼에 누적 후
/// premultiplied RGBA 로 1회 DrawPixels(겹칠수록 진해짐). (ECharts linesGL 의 CPU 등가물).
/// 'linesgl' 자가 등록.</summary>
unit Charting.Traces.LinesGL;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>linesgl 트레이스 렌더러 구현.</summary>
  TChartLinesGLRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X/Y 선분을 CPU 픽셀버퍼에 그린 뒤 DrawPixels 로 한 번에 출력한다.</summary>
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

{$REGION 'TChartLinesGLRenderer'}
procedure TChartLinesGLRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Min(Length(ATrace.X), Length(ATrace.Y));
  if LN < 2 then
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
    for var I := 1 to LN - 1 do
    begin
      if IsNan(ATrace.X[I - 1]) or IsNan(ATrace.Y[I - 1])
        or IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
      begin
        Continue;   // 폴리라인 경계
      end;

      var LX1 := ACtx.XScale.Map(ATrace.X[I - 1]) - LPlot.Left;
      var LY1 := ACtx.YScale.Map(ATrace.Y[I - 1]) - LPlot.Top;
      var LX2 := ACtx.XScale.Map(ATrace.X[I]) - LPlot.Left;
      var LY2 := ACtx.YScale.Map(ATrace.Y[I]) - LPlot.Top;
      LBuf.AddLine(LX1, LY1, LX2, LY2, 1);
    end;

    var LRgba := LBuf.ToRgba(ATrace.Line.Color, 55);
    ACanvas.DrawPixels(LPlot, LRgba, LW, LH, False);
  finally
    LBuf.Free;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('linesgl', TChartLinesGLRenderer.Create);

end.
