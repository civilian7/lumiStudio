/// <summary>barrange trace: a bar filled over the interval Finance.Low~High at each X position (floating bar).
/// Interval bars whose value starts from a non-zero lower bound (temperature range, price range and so on).
/// Self-registers 'barrange'.</summary>
unit Charting.Traces.BarRange;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'barrange' trace renderer. Draws interval bars from Finance.Low to High.</summary>
  TChartBarRangeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws interval bars at 80% of the adjacent X spacing. Points with NaN are skipped.</summary>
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
  var LHalfPx := BandPx(ACtx.XScale, ATrace.X, LCount) * 0.4;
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
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> Argb(0)) then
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
