/// <summary>ohlc 트레이스 — 각 X 에 고저 세로선(H~L) + 시가 좌측 틱 + 종가 우측 틱.
/// 상승(C&gt;=O)/하락 색 구분. candlestick 의 막대-틱 대안 표현. 'ohlc' 자가 등록.</summary>
unit Charting.Traces.OHLC;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>ohlc 트레이스 렌더러 구현.</summary>
  TChartOHLCRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X 마다 고저 세로선과 시가(좌)·종가(우) 틱을 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Color,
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
  var LTick := CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.3;
  if LTick < 2 then
  begin
    LTick := 2;
  end;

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
    if not CPIsFinite(LPx) or (Abs(LPx) > 1E7) then
    begin
      Continue;
    end;

    var LCx := Round(LPx) + 0.5;
    var LColor := CP_DOWN_COLOR;
    if ATrace.Finance.Close[I] >= ATrace.Finance.Open[I] then
    begin
      LColor := CP_UP_COLOR;
    end;

    var LYh := ACtx.YScale.Map(ATrace.Finance.High[I]);
    var LYl := ACtx.YScale.Map(ATrace.Finance.Low[I]);
    var LYo := ACtx.YScale.Map(ATrace.Finance.Open[I]);
    var LYc := ACtx.YScale.Map(ATrace.Finance.Close[I]);

    // 고저 세로선
    ACanvas.DrawLine(LCx, LYh, LCx, LYl, LColor, 1.5);
    // 시가 좌측 틱
    ACanvas.DrawLine(LCx - LTick, LYo, LCx, LYo, LColor, 1.5);
    // 종가 우측 틱
    ACanvas.DrawLine(LCx, LYc, LCx + LTick, LYc, LColor, 1.5);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('ohlc', TChartOHLCRenderer.Create, [cptHighLowDomain]);

end.
