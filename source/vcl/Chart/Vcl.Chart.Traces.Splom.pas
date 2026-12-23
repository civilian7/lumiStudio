/// <summary>splom(산점도 행렬) — 차원별 값(Z[d])을 D×D 셀로, 셀(r,c)은 dim c(x) vs dim r(y) 산점도.
/// 대각선은 차원 이름(Headers). 각 차원 자체 min/max 정규화. 'splom' 자가 등록.</summary>
unit Vcl.Chart.Traces.Splom;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>splom 트레이스 렌더러 구현.</summary>
  TChartSplomRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>D×D 셀에 차원 쌍의 산점도를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

const
  CP_CELL_BORDER: TChartColor = (Value: $FFCCCCCC);

{$REGION 'TChartSplomRenderer'}
procedure TChartSplomRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LD := Length(ATrace.Z);
  if LD < 2 then
  begin
    Exit;
  end;

  var LN := Length(ATrace.Z[0]);
  if LN = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LCellW := LPlot.Width / LD;
  var LCellH := LPlot.Height / LD;
  var LColor := ATrace.Marker.Color;
  var LRad: Single := 2;

  // 차원별 min/max
  var LMin: TArray<Double> := nil;
  var LMax: TArray<Double> := nil;
  SetLength(LMin, LD);
  SetLength(LMax, LD);
  for var D := 0 to LD - 1 do
  begin
    // 무한 값은 NaN 처럼 빼고 잰다 — 범위에 넣으면 Inf/Inf 가 EInvalidOp 를 낸다.
    CPFiniteRange(ATrace.Z[D], LN, LMin[D], LMax[D]);
    if LMax[D] <= LMin[D] then
    begin
      LMax[D] := LMin[D] + 1;
    end;
  end;

  ACanvas.SetFont(ACtx.FontName, 11);
  for var R := 0 to LD - 1 do
  begin
    for var C := 0 to LD - 1 do
    begin
      var LL := LPlot.Left + C * LCellW;
      var LT := LPlot.Top + R * LCellH;
      ACanvas.StrokeRect(TRectF.Create(LL + 1, LT + 1, LL + LCellW - 1, LT + LCellH - 1),
        CP_CELL_BORDER, 1);

      if R = C then
      begin
        if R < Length(ATrace.Headers) then
        begin
          ACanvas.DrawText(ATrace.Headers[R], LL + LCellW * 0.5,
            LT + (LCellH - ACanvas.MeasureText(ATrace.Headers[R]).Height) * 0.5, ACtx.LabelColor, ctaCenter);
        end;

        Continue;
      end;

      var LPad: Single := 4;
      for var I := 0 to LN - 1 do
      begin
        if (I >= Length(ATrace.Z[C])) or (I >= Length(ATrace.Z[R])) then
        begin
          Continue;
        end;

        if not (CPIsFinite(ATrace.Z[C][I]) and CPIsFinite(ATrace.Z[R][I])) then
        begin
          Continue;
        end;

        var LFx := (ATrace.Z[C][I] - LMin[C]) / (LMax[C] - LMin[C]);
        var LFy := (ATrace.Z[R][I] - LMin[R]) / (LMax[R] - LMin[R]);
        var LPx := LL + LPad + LFx * (LCellW - 2 * LPad);
        var LPy := LT + LCellH - LPad - LFy * (LCellH - 2 * LPad);
        ACanvas.FillCircle(LPx, LPy, LRad, LColor);
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('splom', TChartSplomRenderer.Create, [cptNonCartesian]);

end.
