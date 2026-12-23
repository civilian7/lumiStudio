/// <summary>calendar 히트맵 트레이스 — 일별 값(Y)을 GitHub 잔디식 격자(7행×주 열)로.
/// 값은 colorscale 매핑. 스케일 미사용. 'calendar' 자가 등록.</summary>
unit Charting.Traces.Calendar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'calendar' 트레이스 렌더러. 일별 값을 주 단위 격자 히트맵으로 그린다.</summary>
  TChartCalendarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Y 의 최소·최대로 colorscale 을 정해 격자 칸을 칠한다.</summary>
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

{$REGION 'TChartCalendarRenderer'}
procedure TChartCalendarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Length(ATrace.Y);
  if LN = 0 then
  begin
    Exit;
  end;

  // 무한 값은 NaN 처럼 빈 날로 둔다 — 범위에 넣으면 Inf/Inf 가 EInvalidOp 를 낸다.
  var LMin: Double;
  var LMax: Double;
  CPFiniteRange(ATrace.Y, -1, LMin, LMax);
  var LSpan := LMax - LMin;
  if LSpan <= 0 then
  begin
    LSpan := 1;
  end;

  var LWeeks := Ceil(LN / 7);
  var LPlot := ACtx.PlotRect;
  var LCell := Min(LPlot.Width / LWeeks, LPlot.Height / 7);
  var LGap := LCell * 0.12;

  for var I := 0 to LN - 1 do
  begin
    var LWeek := I div 7;
    var LDay := I mod 7;
    var LColor := SCArgb($FFEEEEEE);
    if CPIsFinite(ATrace.Y[I]) then
    begin
      LColor := CPColorscale(ATrace.Colorscale, (ATrace.Y[I] - LMin) / LSpan);
    end;

    var LX := LPlot.Left + LWeek * LCell;
    var LY := LPlot.Top + LDay * LCell;
    ACanvas.FillRect(TRectF.Create(LX + LGap, LY + LGap, LX + LCell - LGap, LY + LCell - LGap), LColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('calendar', TChartCalendarRenderer.Create, [cptNonCartesian]);

end.
