/// <summary>geosvg 트레이스 — SVG 지도(geo 좌표계)를 plot 영역에 구워 옮겨 찍는다.
/// SvgData(SVG XML)를 plot 에 맞춰 렌더. 굽기는 Direct2D(<c>Vcl.Direct2D.RenderSvgToBuffer</c>).
/// 'geosvg' 자가 등록.</summary>
unit Charting.Traces.GeoSvg;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>geosvg 트레이스의 IChartTraceRenderer 구현. 그리기는 ThorVG 에 맡긴다.</summary>
  TChartGeoSvgRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>SvgData 를 종횡비를 유지한 채 plot 영역에 맞춰 그린다.</summary>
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
  Vcl.Direct2D;

{$ENDREGION}

{$REGION 'TChartGeoSvgRenderer'}
procedure TChartGeoSvgRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if ATrace.Geo.SvgData = '' then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LW := Trunc(LPlot.Width);
  var LH := Trunc(LPlot.Height);
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  // SVG → ARGB8888 버퍼(plot 크기). 읽지 못하면 조용히 무시.
  var LBuffer: TArray<Cardinal>;
  if not Vcl.Direct2D.RenderSvgToBuffer(UTF8Encode(ATrace.Geo.SvgData), LW, LH, LBuffer) then
  begin
    Exit;
  end;

  // ARGB8888(0xAARRGGBB) == TChartColor 포맷 → 직접 blit.
  var LPixels: TArray<TChartColor>;
  SetLength(LPixels, Length(LBuffer));
  for var I := 0 to High(LBuffer) do
  begin
    LPixels[I] := SCArgb(LBuffer[I]);
  end;

  ACanvas.DrawPixels(TRectF.Create(LPlot.Left, LPlot.Top, LPlot.Left + LW, LPlot.Top + LH),
    LPixels, LW, LH, True);
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('geosvg', TChartGeoSvgRenderer.Create, [cptNonCartesian]);

end.
