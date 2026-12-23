/// <summary>pointfigure 트레이스 — 종가(Y)를 BoxSize/3박스반전 컬럼으로 변환.
/// X 컬럼(상승)은 ×, O 컬럼(하락)은 ○ 글리프를 박스마다 그린다. 'pointfigure' 자가 등록.</summary>
unit Charting.Traces.PointFigure;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>pointfigure 트레이스 렌더러 구현.</summary>
  TChartPointFigureRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>종가를 BoxSize 단위 X/O 열로 바꿔 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Finance,
  Charting.Traces.Common;
{$ENDREGION}


{$REGION 'TChartPointFigureRenderer'}
procedure TChartPointFigureRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LBox := ATrace.Finance.BoxSize;
  var LCols := CPPointFigure(ATrace.Y, LBox);
  if (Length(LCols) = 0) or (LBox <= 0) then
  begin
    Exit;
  end;

  var LW := ACtx.XScale.Map(1) - ACtx.XScale.Map(0);
  var LHalf := LW * 0.35;

  for var C := 0 to High(LCols) do
  begin
    var LCx := ACtx.XScale.Map(C);
    var LColor := CP_DOWN_COLOR;
    if LCols[C].IsX then
    begin
      LColor := CP_UP_COLOR;
    end;

    // 컬럼의 각 박스마다 글리프
    var LBoxes := Round((LCols[C].High - LCols[C].Low) / LBox);
    for var B := 0 to LBoxes - 1 do
    begin
      var LCy := ACtx.YScale.Map(LCols[C].Low + (B + 0.5) * LBox);
      if LCols[C].IsX then
      begin
        // X: 두 대각선
        ACanvas.DrawLine(LCx - LHalf, LCy - LHalf, LCx + LHalf, LCy + LHalf, LColor, 2);
        ACanvas.DrawLine(LCx - LHalf, LCy + LHalf, LCx + LHalf, LCy - LHalf, LColor, 2);
      end
      else
      begin
        // O: 원 외곽
        CPStrokeCircle(ACanvas, LCx, LCy, LHalf, LColor, 2);
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('pointfigure', TChartPointFigureRenderer.Create);

end.
