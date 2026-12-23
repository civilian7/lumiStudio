/// <summary>candlestick 트레이스 — 각 X 에 고저 심지(H~L) + 시종가 몸통(O~C).
/// 상승(C>=O) 색·하락 색 구분. 폭은 인접 X 최소간격의 60%. 'candlestick' 자가 등록.</summary>
unit Charting.Traces.Candlestick;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'candlestick' 트레이스 렌더러. 고저 심지와 시가·종가 몸통을 그린다.</summary>
  TChartCandlestickRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>인접 X 간격의 60% 폭 몸통과 H~L 심지를 그린다. 상승·하락 색을 구분한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}


{$REGION 'TChartCandlestickRenderer'}
procedure TChartCandlestickRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Finance.Open));
  LCount := Min(LCount, Min(Length(ATrace.Finance.High), Min(Length(ATrace.Finance.Low), Length(ATrace.Finance.Close))));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 몸통 절반 폭(px) — 인접 X 최소 간격의 30%
  var LHalf := CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.3;
  if LHalf < 1 then
  begin
    LHalf := 1;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Finance.Open[I]) or IsNan(ATrace.Finance.High[I])
      or IsNan(ATrace.Finance.Low[I]) or IsNan(ATrace.Finance.Close[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LUp := ATrace.Finance.Close[I] >= ATrace.Finance.Open[I];
    var LColor := CP_DOWN_COLOR;
    if LUp then
    begin
      LColor := CP_UP_COLOR;
    end;

    // 심지 H~L
    ACanvas.DrawLine(LCx, ACtx.YScale.Map(ATrace.Finance.High[I]), LCx, ACtx.YScale.Map(ATrace.Finance.Low[I]),
      LColor, 1);

    // 몸통 O~C
    var LYo := ACtx.YScale.Map(ATrace.Finance.Open[I]);
    var LYc := ACtx.YScale.Map(ATrace.Finance.Close[I]);
    var LTop := Min(LYo, LYc);
    var LBot := Max(LYo, LYc);
    if LBot - LTop < 1 then
    begin
      LBot := LTop + 1;   // 도지(O=C)도 한 줄은 보이게
    end;

    ACanvas.FillRect(TRectF.Create(LCx - LHalf, LTop, LCx + LHalf, LBot), LColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('candlestick', TChartCandlestickRenderer.Create,
    [cptHighLowDomain]);

end.
