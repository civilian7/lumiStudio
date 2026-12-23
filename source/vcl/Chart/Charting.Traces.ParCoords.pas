/// <summary>parallel coordinates 트레이스 — 차원별 값(Z[d])을 균등 배치한 수직 축에,
/// 레코드마다 폴리라인으로 연결. 각 축은 자체 min/max 로 정규화. 'parcoords' 자가 등록.</summary>
unit Charting.Traces.ParCoords;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>parallel coordinates 트레이스 렌더러 구현.</summary>
  TChartParCoordsRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>차원 축 사이를 레코드별 폴리라인으로 잇는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_AXIS_COLOR: TChartColor = (Value: $FF888888);

{$REGION 'TChartParCoordsRenderer'}
procedure TChartParCoordsRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LDims := Length(ATrace.Z);
  if LDims < 2 then
  begin
    Exit;
  end;

  var LRecords := Length(ATrace.Z[0]);
  if LRecords = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LPad := LPlot.Height * 0.06;
  var LTop := LPlot.Top + LPad;
  var LBot := LPlot.Bottom - LPad;

  // 차원별 축 x 좌표와 min/max
  var LAxisX: TArray<Single> := nil;
  var LMin: TArray<Double> := nil;
  var LMax: TArray<Double> := nil;
  SetLength(LAxisX, LDims);
  SetLength(LMin, LDims);
  SetLength(LMax, LDims);
  for var D := 0 to LDims - 1 do
  begin
    LAxisX[D] := LPlot.Left + LPlot.Width * D / (LDims - 1);
    // 무한 값은 NaN 처럼 빼고 잰다 — 범위에 넣으면 Inf/Inf 가 EInvalidOp 를 낸다.
    CPFiniteRange(ATrace.Z[D], LRecords, LMin[D], LMax[D]);
    if LMax[D] <= LMin[D] then
    begin
      LMax[D] := LMin[D] + 1;
    end;
  end;

  // 레코드 폴리라인 (값 → 축 y 픽셀은 인라인)
  for var I := 0 to LRecords - 1 do
  begin
    var LColor := CPColorwayAt(I);
    ACanvas.BeginPath;
    var LFirst := True;
    for var D := 0 to LDims - 1 do
    begin
      if (I >= Length(ATrace.Z[D])) or not CPIsFinite(ATrace.Z[D][I]) then
      begin
        Continue;
      end;

      var LY := LBot - (ATrace.Z[D][I] - LMin[D]) / (LMax[D] - LMin[D]) * (LBot - LTop);
      if LFirst then
      begin
        ACanvas.MoveTo(LAxisX[D], LY);
        LFirst := False;
      end
      else
      begin
        ACanvas.LineTo(LAxisX[D], LY);
      end;
    end;

    ACanvas.StrokePath(LColor, 1.5);
  end;

  // 축선 + 차원명(상단) + min/max 눈금
  ACanvas.SetFont(ACtx.FontName, 9);
  var LHasNames := Length(ATrace.Headers) >= LDims;
  for var D := 0 to LDims - 1 do
  begin
    ACanvas.DrawLine(LAxisX[D], LTop, LAxisX[D], LBot, CP_AXIS_COLOR, 1);

    // 축 상단 min/max·차원명, 하단 min.
    ACanvas.DrawText(FormatFloat('0.##', LMax[D]), LAxisX[D] + 3, LTop - 6, ACtx.LabelColor, ctaLeft);
    ACanvas.DrawText(FormatFloat('0.##', LMin[D]), LAxisX[D] + 3, LBot - 6, ACtx.LabelColor, ctaLeft);
    if LHasNames and (ATrace.Headers[D] <> '') then
    begin
      var LAlign := ctaCenter;
      if D = 0 then
      begin
        LAlign := ctaLeft;
      end
      else
      if D = LDims - 1 then
      begin
        LAlign := ctaRight;
      end;

      ACanvas.DrawText(ATrace.Headers[D], LAxisX[D], LTop - 20, ACtx.LabelColor, LAlign);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('parcoords', TChartParCoordsRenderer.Create, [cptNonCartesian]);

end.
