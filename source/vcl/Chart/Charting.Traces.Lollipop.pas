/// <summary>lollipop 트레이스 — 각 X 위치에서 baseline(0)까지 얇은 스템 선 + 끝에 원 마커.
/// 막대의 잉크 절감 대안. 스템=Line.Color, 마커=Marker.Color(없으면 Fill.Color). 'lollipop' 자가 등록.</summary>
unit Charting.Traces.Lollipop;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>lollipop 트레이스 렌더러 구현.</summary>
  TChartLollipopRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>각 X 에서 baseline 까지 스템을 긋고 끝에 원 마커를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartLollipopRenderer'}
procedure TChartLollipopRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LStemW := ATrace.Line.Width;
  if LStemW <= 0 then
  begin
    LStemW := 2;
  end;

  var LRadius := ATrace.Marker.Size * 0.5;
  if LRadius < 2 then
  begin
    LRadius := 5;
  end;

  var LMarkerColor := ATrace.Marker.Color;
  if LMarkerColor = SCArgb(0) then
  begin
    LMarkerColor := ATrace.Fill.Color;
  end;

  var LBaselinePx := ACtx.YScale.Map(0);

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LCy := ACtx.YScale.Map(ATrace.Y[I]);

    var LDotColor := LMarkerColor;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
    begin
      LDotColor := ATrace.Marker.ColorArray[I];
    end;

    ACanvas.DrawLine(LCx, LBaselinePx, LCx, LCy, ATrace.Line.Color, LStemW);
    ACanvas.FillCircle(LCx, LCy, LRadius, LDotColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('lollipop', TChartLollipopRenderer.Create, [cptBarLike]);

end.
