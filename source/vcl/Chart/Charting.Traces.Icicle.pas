/// <summary>icicle 트레이스 — 값(Y) 비례 가로 분할 셀(단일 레벨).
/// plot 폭을 값으로 분할한 가로 띠. colorway 순환. 'icicle' 자가 등록.</summary>
unit Charting.Traces.Icicle;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>icicle 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartIcicleRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>plot 폭을 값 비율로 나눈 가로 띠를 colorway 순으로 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Color;
{$ENDREGION}

{$REGION 'TChartIcicleRenderer'}
procedure TChartIcicleRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Length(ATrace.Y);
  if LN = 0 then
  begin
    Exit;
  end;

  var LTotal: Double := 0;
  for var LV in ATrace.Y do
  begin
    if (not IsNan(LV)) and (LV > 0) then
    begin
      LTotal := LTotal + LV;
    end;
  end;

  if LTotal <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  // 상단 30% 높이의 가로 띠를 값 비례로 분할
  var LTop := LPlot.Top + LPlot.Height * 0.2;
  var LBot := LPlot.Top + LPlot.Height * 0.5;
  var LX := LPlot.Left;
  for var I := 0 to LN - 1 do
  begin
    if IsNan(ATrace.Y[I]) or (ATrace.Y[I] <= 0) then
    begin
      Continue;
    end;

    var LW := LPlot.Width * (ATrace.Y[I] / LTotal);
    ACanvas.FillRect(TRectF.Create(LX + 1, LTop, LX + LW - 1, LBot), CPColorwayAt(I));
    LX := LX + LW;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('icicle', TChartIcicleRenderer.Create, [cptNonCartesian]);

end.
