/// <summary>table 트레이스 — 헤더 + 셀 그리드. 헤더 음영, 격자선, 셀 텍스트.
/// 스케일 미사용(plot 영역 균등 분할). 'table' 자가 등록.</summary>
unit Charting.Traces.Table;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>table 트레이스 렌더러 구현.</summary>
  TChartTableRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>헤더 줄과 데이터 셀 격자, 셀 텍스트를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types;
{$ENDREGION}

const
  CP_HDR_BG: TChartColor = (Value: $FF3D6587);
  CP_HDR_FG: TChartColor = (Value: $FFFFFFFF);
  CP_CELL_FG: TChartColor = (Value: $FF333333);
  CP_GRID: TChartColor = (Value: $FFCCCCCC);

{$REGION 'TChartTableRenderer'}
procedure TChartTableRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCols := Length(ATrace.Headers);
  if LCols = 0 then
  begin
    Exit;
  end;

  var LDataRows := Length(ATrace.Cells);
  var LTotalRows := LDataRows + 1;   // 헤더 1줄

  var LPlot := ACtx.PlotRect;
  var LColW := LPlot.Width / LCols;
  var LRowH := LPlot.Height / LTotalRows;
  ACanvas.SetFont(ACtx.FontName, 11);

  // 헤더 배경
  ACanvas.FillRect(TRectF.Create(LPlot.Left, LPlot.Top, LPlot.Right, LPlot.Top + LRowH), CP_HDR_BG);

  // 헤더 텍스트
  for var C := 0 to LCols - 1 do
  begin
    ACanvas.DrawText(ATrace.Headers[C], LPlot.Left + C * LColW + LColW * 0.5,
      LPlot.Top + LRowH * 0.5 - 7, CP_HDR_FG, ctaCenter);
  end;

  // 셀 텍스트
  for var R := 0 to LDataRows - 1 do
  begin
    var LRowY := LPlot.Top + (R + 1) * LRowH;
    var LRowCells := ATrace.Cells[R];
    for var C := 0 to Min(LCols, Length(LRowCells)) - 1 do
    begin
      ACanvas.DrawText(LRowCells[C], LPlot.Left + C * LColW + LColW * 0.5,
        LRowY + LRowH * 0.5 - 7, CP_CELL_FG, ctaCenter);
    end;
  end;

  // 격자선
  for var R := 0 to LTotalRows do
  begin
    var LY := LPlot.Top + R * LRowH;
    ACanvas.DrawLine(LPlot.Left, LY, LPlot.Right, LY, CP_GRID, 1);
  end;

  for var C := 0 to LCols do
  begin
    var LX := LPlot.Left + C * LColW;
    ACanvas.DrawLine(LX, LPlot.Top, LX, LPlot.Bottom, CP_GRID, 1);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('table', TChartTableRenderer.Create, [cptNonCartesian]);

end.
