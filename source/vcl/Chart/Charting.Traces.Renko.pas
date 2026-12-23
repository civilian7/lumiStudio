/// <summary>renko 트레이스 — 종가(Y)를 BoxSize 벽돌로 변환해 인접 사각형으로 그린다.
/// 상승=teal, 하락=red. 'renko' 자가 등록.</summary>
unit Charting.Traces.Renko;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>renko 트레이스 렌더러 구현.</summary>
  TChartRenkoRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>종가를 BoxSize 벽돌로 바꿔 인접 사각형으로 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Finance;
{$ENDREGION}


{$REGION 'TChartRenkoRenderer'}
procedure TChartRenkoRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LBricks := CPRenko(ATrace.Y, ATrace.Finance.BoxSize);
  if Length(LBricks) = 0 then
  begin
    Exit;
  end;

  // X 도메인은 벽돌 인덱스, Y 는 가격 — 셀 폭은 인접 인덱스 간격
  var LW := ACtx.XScale.Map(1) - ACtx.XScale.Map(0);
  var LHalf := LW * 0.45;
  for var I := 0 to High(LBricks) do
  begin
    var LCx := ACtx.XScale.Map(I);
    var LColor := CP_DOWN_COLOR;
    if LBricks[I].Up then
    begin
      LColor := CP_UP_COLOR;
    end;

    ACanvas.FillRect(TRectF.Create(LCx - LHalf, ACtx.YScale.Map(LBricks[I].Top),
      LCx + LHalf, ACtx.YScale.Map(LBricks[I].Bottom)), LColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('renko', TChartRenkoRenderer.Create);

end.
