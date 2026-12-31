/// <summary>candlestick trace: at each X a high-low wick (H~L) + open-close body (O~C).
/// Rising (C>=O) and falling colors differ. The width is 60% of the minimum adjacent X spacing. Self-registers
/// 'candlestick'.</summary>
unit Charting.Traces.Candlestick;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'candlestick' trace renderer. Draws the high-low wick and the open-close body.</summary>
  TChartCandlestickRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws a body of 60% of the adjacent X spacing and an H~L wick. Rising and falling colors differ.</summary>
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
  Charting.Candles,
  Charting.Traces.Common;
{$ENDREGION}


{$REGION 'TChartCandlestickRenderer'}
procedure TChartCandlestickRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
var
  LHalf: Single;
  LLook: TChartCandleLook;

  procedure PaintOne(ACx: Single; AOpen, AHigh, ALow, AClose: Double);
  begin
    PaintCandle(ACanvas, LLook, ACx, LHalf, ACtx.YScale.Map(AOpen), ACtx.YScale.Map(AHigh), ACtx.YScale.Map(ALow),
      ACtx.YScale.Map(AClose), AClose >= AOpen);
  end;

begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Finance.Open));
  LCount := Min(LCount, Min(Length(ATrace.Finance.High), Min(Length(ATrace.Finance.Low), Length(ATrace.Finance.Close))));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 몸통 절반 폭(px) — 인접 X 최소 간격의 30%
  LLook := TChartCandleLook.Filled(UP_COLOR, DOWN_COLOR);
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
      PaintOne(LCx, ATrace.Finance.Open[I], ATrace.Finance.High[I], ATrace.Finance.Low[I], ATrace.Finance.Close[I]);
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
      PaintOne(LAt, LOpen, LHigh, LLow, LClose);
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
    PaintOne(LAt, LOpen, LHigh, LLow, LClose);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('candlestick', TChartCandlestickRenderer.Create,
    [cptHighLowDomain]);

end.
