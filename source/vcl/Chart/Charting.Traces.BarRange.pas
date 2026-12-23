/// <summary>barrange 트레이스 — 각 X 위치에 Finance.Low~High 구간을 채운 막대(floating bar).
/// 값이 0 이 아닌 하한에서 시작하는 구간 막대(기온 범위·주가 변동폭 등). 'barrange' 자가 등록.</summary>
unit Charting.Traces.BarRange;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'barrange' 트레이스 렌더러. Finance.Low 에서 High 까지 구간 막대를 그린다.</summary>
  TChartBarRangeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>인접 X 간격의 80% 폭으로 구간 막대를 그린다. NaN 이 있는 점은 건너뛴다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartBarRangeRenderer'}
procedure TChartBarRangeRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LLow := ATrace.Finance.Low;
  var LHigh := ATrace.Finance.High;
  var LCount := Min(Length(ATrace.X), Min(Length(LLow), Length(LHigh)));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 막대 폭 — 인접 X 최소 간격의 80%(반폭 0.4)
  var LHalfPx := CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.4;
  if LHalfPx < 1 then
  begin
    LHalfPx := 1;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(LLow[I]) or IsNan(LHigh[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LYLow := ACtx.YScale.Map(LLow[I]);
    var LYHigh := ACtx.YScale.Map(LHigh[I]);

    var LBarColor := ATrace.Fill.Color;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
    begin
      LBarColor := ATrace.Marker.ColorArray[I];
    end;

    var LRect := TRectF.Create(LCx - LHalfPx, Min(LYLow, LYHigh),
      LCx + LHalfPx, Max(LYLow, LYHigh));
    if ATrace.Fill.Gradient then
    begin
      ACanvas.FillRectGradient(LRect, ATrace.Fill.Color, ATrace.Fill.Color2, True);
    end
    else
    begin
      ACanvas.FillRect(LRect, LBarColor);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('barrange', TChartBarRangeRenderer.Create,
    [cptHighLowDomain, cptFilledSwatch]);

end.
