/// <summary>ohlc trace: at each X a high-low vertical line (H~L) + open tick on the left + close tick on the right.
/// Rising (C&gt;=O)/falling colors differ. The bar-tick alternative to candlestick. Self-registers 'ohlc'.</summary>
unit Charting.Traces.OHLC;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>ohlc trace renderer implementation.</summary>
  TChartOHLCRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws, for each X, the high-low vertical line and the open (left) and close (right) ticks.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Candles,
  Charting.Traces.Common;
{$ENDREGION}


{$REGION 'TChartOHLCRenderer'}
procedure TChartOHLCRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Finance.Open));
  LCount := Min(LCount, Min(Length(ATrace.Finance.High), Min(Length(ATrace.Finance.Low), Length(ATrace.Finance.Close))));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 틱 길이 = 인접 X 최소 간격의 30% (픽셀)
  var LTick := BandPx(ACtx.XScale, ATrace.X, LCount) * 0.3;
  if LTick < 2 then
  begin
    LTick := 2;
  end;

  var LLook := TChartCandleLook.Filled(UP_COLOR, DOWN_COLOR);
  LLook.Shape := ccsBar;
  LLook.WickWidth := 1.5;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Finance.Open[I]) or IsNan(ATrace.Finance.High[I])
      or IsNan(ATrace.Finance.Low[I]) or IsNan(ATrace.Finance.Close[I]) then
    begin
      Continue;
    end;

    // crisp: 1px 세로선이 정확한 픽셀 열을 덮도록 +0.5 스냅.
    // 주의: Round 는 무한·Int64 밖 값에 EInvalidOp 를 낸다 — 화면에서 한참 먼 X 는 그리지 않는다.
    var LPx := ACtx.XScale.Map(ATrace.X[I]);
    if not IsFinite(LPx) or (Abs(LPx) > 1E7) then
    begin
      Continue;
    end;

    // 고저 세로선, 왼쪽에 시가, 오른쪽에 종가
    PaintCandle(ACanvas, LLook, Round(LPx) + 0.5, LTick, ACtx.YScale.Map(ATrace.Finance.Open[I]),
      ACtx.YScale.Map(ATrace.Finance.High[I]), ACtx.YScale.Map(ATrace.Finance.Low[I]),
      ACtx.YScale.Map(ATrace.Finance.Close[I]), ATrace.Finance.Close[I] >= ATrace.Finance.Open[I]);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('ohlc', TChartOHLCRenderer.Create, [cptHighLowDomain]);

end.
