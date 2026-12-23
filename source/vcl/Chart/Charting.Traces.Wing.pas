/// <summary>wing 트레이스 — 좌우 대칭 쌍막대(인구 피라미드). Y=범주 위치, Finance.Low=좌측 크기,
/// Finance.High=우측 크기. 중앙선(X=0) 기준 좌우로. 좌=Fill.Color, 우=Fill.Color2. 'wing' 자가 등록.</summary>
unit Charting.Traces.Wing;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>윙(좌우 날개) 트레이스 렌더러.</summary>
  TChartWingRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Finance.Low·High 값으로 좌우 날개 모양을 그린다.</summary>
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

{$REGION 'TChartWingRenderer'}
procedure TChartWingRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LLeft := ATrace.Finance.Low;
  var LRight := ATrace.Finance.High;
  var LCount := Min(Length(ATrace.Y), Min(Length(LLeft), Length(LRight)));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 막대 두께 — 위치축(Y) 인접 간격의 80%
  var LHalfPx := CPBandPx(ACtx.YScale, ATrace.Y, LCount) * 0.4;
  if LHalfPx < 1 then
  begin
    LHalfPx := 1;
  end;

  var LZeroPx := ACtx.XScale.Map(0);
  var LRightColor := ATrace.Fill.Color2;
  if LRightColor = SCArgb(0) then
  begin
    LRightColor := SCArgb($FFEE6666);
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LCy := ACtx.YScale.Map(ATrace.Y[I]);

    // 좌측 — 중앙에서 왼쪽으로(값은 양수 크기, -값 위치로 매핑)
    if not IsNan(LLeft[I]) then
    begin
      var LxL := ACtx.XScale.Map(-Abs(LLeft[I]));
      ACanvas.FillRect(TRectF.Create(Min(LxL, LZeroPx), LCy - LHalfPx,
        Max(LxL, LZeroPx), LCy + LHalfPx), ATrace.Fill.Color);
    end;

    // 우측 — 중앙에서 오른쪽으로
    if not IsNan(LRight[I]) then
    begin
      var LxR := ACtx.XScale.Map(Abs(LRight[I]));
      ACanvas.FillRect(TRectF.Create(Min(LZeroPx, LxR), LCy - LHalfPx,
        Max(LZeroPx, LxR), LCy + LHalfPx), LRightColor);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('wing', TChartWingRenderer.Create);

end.
