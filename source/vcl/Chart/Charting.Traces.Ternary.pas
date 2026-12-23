/// <summary>ternary 트레이스 — 3성분 조성 (X=a상단, Y=b좌하, U=c우하), 합으로 정규화.
/// 정삼각형 안에 점 배치 + 삼각형 외곽. 스케일 미사용. 'ternary' 자가 등록.</summary>
unit Charting.Traces.Ternary;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>삼각 좌표(ternary) 트레이스 렌더러.</summary>
  TChartTernaryRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>삼각 격자와 데이터 점을 캔버스에 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_TRI_EDGE: TChartColor = (Value: $FF888888);

{$REGION 'TChartTernaryRenderer'}
procedure TChartTernaryRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.U)));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LPad := Min(LPlot.Width, LPlot.Height) * 0.08;
  // 정삼각형 꼭짓점: a=상단, b=좌하, c=우하
  var LTopX := (LPlot.Left + LPlot.Right) * 0.5;
  var LTopY := LPlot.Top + LPad;
  var LBlX := LPlot.Left + LPad;
  var LBlY := LPlot.Bottom - LPad;
  var LBrX := LPlot.Right - LPad;
  var LBrY := LPlot.Bottom - LPad;

  // 외곽
  ACanvas.BeginPath;
  ACanvas.MoveTo(LTopX, LTopY);
  ACanvas.LineTo(LBlX, LBlY);
  ACanvas.LineTo(LBrX, LBrY);
  ACanvas.ClosePath;
  ACanvas.StrokePath(CP_TRI_EDGE, 1);

  var LRadius := ATrace.Marker.Size * 0.5;
  if LRadius < 2 then
  begin
    LRadius := 3;
  end;

  for var I := 0 to LCount - 1 do
  begin
    var LA := ATrace.X[I];
    var LB := ATrace.Y[I];
    var LC := ATrace.U[I];
    // NaN·무한 성분은 합도 NaN·무한이 된다 — 그 점은 놓을 자리가 없으므로 뺀다(Inf/Inf 는 EInvalidOp).
    var LSum := LA + LB + LC;
    if not (CPIsFinite(LSum) and (LSum > 0)) then
    begin
      Continue;
    end;

    LA := LA / LSum;
    LB := LB / LSum;
    LC := LC / LSum;
    var LPx := LA * LTopX + LB * LBlX + LC * LBrX;
    var LPy := LA * LTopY + LB * LBlY + LC * LBrY;
    ACanvas.FillCircle(LPx, LPy, LRadius, ATrace.Marker.Color);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('ternary', TChartTernaryRenderer.Create, [cptNonCartesian]);

end.
