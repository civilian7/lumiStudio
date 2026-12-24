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
var
  LHalf: Single;

  procedure PaintCandle(ACx: Single; AOpen, AHigh, ALow, AClose: Double);
  begin
    var LColor := if AClose >= AOpen then UP_COLOR else DOWN_COLOR;

    // 심지 H~L
    ACanvas.DrawLine(ACx, ACtx.YScale.Map(AHigh), ACx, ACtx.YScale.Map(ALow), LColor, 1);

    // 몸통 O~C
    var LYo := ACtx.YScale.Map(AOpen);
    var LYc := ACtx.YScale.Map(AClose);
    var LTop := Min(LYo, LYc);
    var LBot := Max(LYo, LYc);
    if LBot - LTop < 1 then
    begin
      LBot := LTop + 1;   // 도지(O=C)도 한 줄은 보이게
    end;

    ACanvas.FillRect(TRectF.Create(ACx - LHalf, LTop, ACx + LHalf, LBot), LColor);
  end;

begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Finance.Open));
  LCount := Min(LCount, Min(Length(ATrace.Finance.High), Min(Length(ATrace.Finance.Low), Length(ATrace.Finance.Close))));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 몸통 절반 폭(px) — 인접 X 최소 간격의 30%
  var LBandPx := BandPx(ACtx.XScale, ATrace.X, LCount);
  LHalf := LBandPx * 0.3;
  if LHalf < 1 then
  begin
    LHalf := 1;
  end;

  // 봉이 px 보다 촘촘하면 같은 px 의 봉들을 하나로 그린다: 첫 시가, 가장 높은 고가, 가장 낮은 저가, 끝 종가
  var LJoins := (LBandPx > 0) and (LBandPx < 1);
  var LHasJoined := False;
  var LAt: Single := 0;
  var LOpen := 0.0;
  var LHigh := 0.0;
  var LLow := 0.0;
  var LClose := 0.0;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Finance.Open[I]) or IsNan(ATrace.Finance.High[I])
      or IsNan(ATrace.Finance.Low[I]) or IsNan(ATrace.Finance.Close[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    if not LJoins then
    begin
      PaintCandle(LCx, ATrace.Finance.Open[I], ATrace.Finance.High[I], ATrace.Finance.Low[I], ATrace.Finance.Close[I]);
      Continue;
    end;

    if LHasJoined and (Abs(LCx - LAt) < 1) then
    begin
      LHigh := Max(LHigh, ATrace.Finance.High[I]);
      LLow := Min(LLow, ATrace.Finance.Low[I]);
      LClose := ATrace.Finance.Close[I];
      Continue;
    end;

    if LHasJoined then
    begin
      PaintCandle(LAt, LOpen, LHigh, LLow, LClose);
    end;

    LHasJoined := True;
    LAt := LCx;
    LOpen := ATrace.Finance.Open[I];
    LHigh := ATrace.Finance.High[I];
    LLow := ATrace.Finance.Low[I];
    LClose := ATrace.Finance.Close[I];
  end;

  if LHasJoined then
  begin
    PaintCandle(LAt, LOpen, LHigh, LLow, LClose);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('candlestick', TChartCandlestickRenderer.Create,
    [cptHighLowDomain]);

end.
