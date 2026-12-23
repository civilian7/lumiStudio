/// <summary>polygon 트레이스 — X/Y 꼭짓점으로 닫힌 다각형 채움 + 윤곽선.
/// GIS-lite·커스텀 도형. 'polygon' 자가 등록.</summary>
unit Charting.Traces.Polygon;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>polygon 트레이스 렌더러 구현.</summary>
  TChartPolygonRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X/Y 꼭짓점을 잇는 닫힌 path 를 채우고 윤곽선을 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION 'TChartPolygonRenderer'}
procedure TChartPolygonRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount < 3 then
  begin
    Exit;
  end;

  ACanvas.BeginPath;
  ACanvas.MoveTo(ACtx.XScale.Map(ATrace.X[0]), ACtx.YScale.Map(ATrace.Y[0]));
  for var I := 1 to LCount - 1 do
  begin
    ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]));
  end;

  ACanvas.ClosePath;
  ACanvas.FillPath(ATrace.Fill.Color);
  if ATrace.Line.Width > 0 then
  begin
    ACanvas.StrokePath(ATrace.Line.Color, ATrace.Line.Width);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('polygon', TChartPolygonRenderer.Create, [cptFilledSwatch]);

end.
