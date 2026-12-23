/// <summary>waterfall 트레이스 — Y 는 증분(delta). 막대가 직전 누계에서 이어 쌓인다.
/// 증가/감소 색 구분. 폭은 인접 X 간격 80%. 'waterfall' 자가 등록.</summary>
unit Vcl.Chart.Traces.Waterfall;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>워터폴(누적 증감) 트레이스 렌더러.</summary>
  TChartWaterfallRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>증감 막대를 누적 값에 이어서 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}


{$REGION 'TChartWaterfallRenderer'}
procedure TChartWaterfallRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHalf := CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.4;
  if LHalf < 1 then
  begin
    LHalf := 1;
  end;

  var LRunning: Double := 0;
  for var I := 0 to LCount - 1 do
  begin
    if not (CPIsFinite(ATrace.X[I]) and CPIsFinite(ATrace.Y[I])) then
    begin
      Continue;
    end;

    var LStart := LRunning;
    var LEnd := LRunning + ATrace.Y[I];
    var LColor := CP_DOWN_COLOR;
    if ATrace.Y[I] >= 0 then
    begin
      LColor := CP_UP_COLOR;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LY0 := CPBaselinePx(ACtx.YScale, LStart);
    var LY1 := CPBaselinePx(ACtx.YScale, LEnd);
    ACanvas.FillRect(TRectF.Create(LCx - LHalf, Min(LY0, LY1), LCx + LHalf, Max(LY0, LY1)), LColor);
    LRunning := LEnd;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('waterfall', TChartWaterfallRenderer.Create, 
    [cptFilledSwatch, cptCumulativeDomain]);

end.
