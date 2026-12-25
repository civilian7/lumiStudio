/// <summary>축/격자 렌더러 — 스케일이 산출한 틱을 격자선·축선·틱 마크·라벨·제목으로 그린다.
/// 축별 스타일(TChartAxisSpec: 선·틱·격자·라벨 글꼴·제목)을 모두 반영. InnerTick 지원.
/// 1px 선은 +0.5 crisp 오프셋으로 픽셀 정렬.</summary>
unit Charting.Axis;

interface

{$REGION 'uses'}
uses
  Charting.Types,
  Charting.Figure,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

const
  /// <summary>틱 마크와 라벨 사이 간격(px).</summary>
  LABEL_GAP = 2;

type
  /// <summary>축/격자 렌더러 — 상태 없음, 클래스 메서드.</summary>
  TChartAxisRenderer = class
  public
    /// <summary>plot 영역 내부 격자선 (트레이스보다 먼저 — 아래 깔림).</summary>
    class procedure DrawGrid(const ACtx: TChartRenderContext; const ACanvas: TCanvasBase;
      ALayout: TChartLayout);
    /// <summary>축선 + 틱 마크 + 틱 라벨 + 제목 (트레이스 이후 — plot 바깥 영역).</summary>
    class procedure DrawAxes(const ACtx: TChartRenderContext; const ACanvas: TCanvasBase;
      ALayout: TChartLayout);
    /// <summary>X 축 라벨 행의 높이(px). 회전 라벨은 회전한 바운딩 높이이고, 라벨을 숨긴 축은 0.</summary>
    class function LabelBandHeight(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
      const ATicks: TArray<TChartTick>): Single;
    /// <summary>Y 축 라벨 열의 폭(px) — 가장 넓은 라벨. 회전 라벨은 회전한 바운딩 폭이고, 라벨을 숨긴 축은 0.</summary>
    class function LabelBandWidth(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
      const ATicks: TArray<TChartTick>): Single;
    /// <summary>범주 축에서 이웃한 두 라벨이 겹치지 않을 최소 간격(px). <c>AHorizontal</c> 은 X 축.</summary>
    class function CategoryPitch(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec; AHorizontal: Boolean): Single;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  Charting.Scale;
{$ENDREGION}

// 1px 선이 픽셀 열/행 N 을 정확히 덮도록 중심을 N+0.5 로 스냅
function Crisp(AValue: Single): Single;
begin
  Result := Round(AValue) + 0.5;
end;

// 스타일(실선/파선/점선) 적용 직선. 파선/점선은 짧은 세그먼트로 수동 분할.
procedure StyledLine(const ACanvas: TCanvasBase; AX1, AY1, AX2, AY2: Single;
  AColor: TChartColor; AWidth: Single; AStyle: TChartGridStyle);
begin
  if AStyle = gsSolid then
  begin
    ACanvas.DrawLine(AX1, AY1, AX2, AY2, AColor, AWidth);
    Exit;
  end;

  var LOn: Single := 6;
  var LOff: Single := 4;
  if AStyle = gsDot then
  begin
    LOn := 1.5;
    LOff := 3;
  end;

  var LDx := AX2 - AX1;
  var LDy := AY2 - AY1;
  var LLen := Sqrt(LDx * LDx + LDy * LDy);
  if LLen <= 0 then
  begin
    Exit;
  end;

  var LUx := LDx / LLen;
  var LUy := LDy / LLen;
  var LPos: Single := 0;
  while LPos < LLen do
  begin
    var LSeg := Min(LOn, LLen - LPos);
    ACanvas.DrawLine(AX1 + LUx * LPos, AY1 + LUy * LPos,
      AX1 + LUx * (LPos + LSeg), AY1 + LUy * (LPos + LSeg), AColor, AWidth);
    LPos := LPos + LOn + LOff;
  end;
end;

// X 축 라벨 하나 — AEdge 는 plot 쪽 변(하단 축은 라벨 위쪽, 상단 축은 아래쪽)이다.
// 캔버스는 글자 위쪽 가운데를 축으로 돌리므로, 회전한 라벨의 바운딩 상자가 AEdge 에 닿고 틱에 가운데 오도록 옮긴다.
procedure DrawXLabel(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec; const AText: string;
  AX, AEdge: Single; AAbove: Boolean);
begin
  var LSize := ACanvas.MeasureText(AText);
  var LSin := Sin(DegToRad(AAxis.LabelAngle));
  var LCos := Cos(DegToRad(AAxis.LabelAngle));
  var LHalfRise := LSize.Width * 0.5 * Abs(LSin);
  var LTextY: Single;
  if AAbove then
  begin
    LTextY := AEdge - LHalfRise - Max(0, LSize.Height * LCos);
  end
  else
  begin
    LTextY := AEdge + LHalfRise - Min(0, LSize.Height * LCos);
  end;

  ACanvas.DrawText(AText, AX + LSize.Height * 0.5 * LSin, LTextY, AAxis.LabelColor, ctaCenter, AAxis.LabelAngle);
end;

// Y 축 라벨 하나 — AEdge 는 plot 쪽 변(왼쪽 축은 라벨 오른쪽, 오른쪽 축은 왼쪽)이고 AY 는 틱의 자리다.
procedure DrawYLabel(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec; const AText: string;
  AEdge, AY: Single; ARightAxis: Boolean);
begin
  if AAxis.LabelAngle = 0 then
  begin
    ACanvas.DrawText(AText, AEdge, AY - ACanvas.MeasureText('0').Height * 0.5, AAxis.LabelColor,
      if ARightAxis then ctaLeft else ctaRight);
    Exit;
  end;

  // 회전한 바운딩 상자가 AEdge 에 닿고 가운데가 틱에 오도록 — 캔버스는 글자 위쪽 가운데를 축으로 돌린다.
  var LSize := ACanvas.MeasureText(AText);
  var LSin := Sin(DegToRad(AAxis.LabelAngle));
  var LCos := Cos(DegToRad(AAxis.LabelAngle));
  var LHalf := (LSize.Width * Abs(LCos) + LSize.Height * Abs(LSin)) * 0.5;
  var LMiddle := if ARightAxis then AEdge + LHalf else AEdge - LHalf;
  ACanvas.DrawText(AText, LMiddle + LSize.Height * 0.5 * LSin, AY - LSize.Height * 0.5 * LCos,
    AAxis.LabelColor, ctaCenter, AAxis.LabelAngle);
end;

{$REGION 'TChartAxisRenderer'}
class function TChartAxisRenderer.LabelBandWidth(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
  const ATicks: TArray<TChartTick>): Single;
begin
  Result := 0;
  if not AAxis.ShowLabels then
  begin
    Exit;
  end;

  ACanvas.SetFont(AAxis.LabelFontName, AAxis.LabelFontSize, AAxis.LabelBold);
  var LSin := Abs(Sin(DegToRad(AAxis.LabelAngle)));
  var LCos := Abs(Cos(DegToRad(AAxis.LabelAngle)));
  var LIndex := 0;
  for var LTick in ATicks do
  begin
    if not LTick.IsMinor then
    begin
      var LSize := ACanvas.MeasureText(AAxis.LabelText(LTick.Value, LIndex, LTick.Text));
      Result := Max(Result, LSize.Width * LCos + LSize.Height * LSin);
      Inc(LIndex);
    end;
  end;
end;

class function TChartAxisRenderer.CategoryPitch(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
  AHorizontal: Boolean): Single;
begin
  ACanvas.SetFont(AAxis.LabelFontName, AAxis.LabelFontSize, AAxis.LabelBold);
  var LHeight := ACanvas.MeasureText('Ag').Height;
  if not AHorizontal and (AAxis.LabelAngle = 0) then
  begin
    Exit(LHeight + 2);
  end;

  // 가장 긴 이름 하나만 잰다(모두 재는 비용을 피한다).
  var LLongest := '';
  for var LCategory in AAxis.Categories do
  begin
    if Length(LCategory) > Length(LLongest) then
    begin
      LLongest := LCategory;
    end;
  end;

  var LWidth := Max(10, ACanvas.MeasureText(LLongest).Width);
  // 축을 따라 재는 성분과 축을 가로지르는 성분
  var LAlong := Abs(Cos(DegToRad(AAxis.LabelAngle)));
  var LAcross := Abs(Sin(DegToRad(AAxis.LabelAngle)));
  if not AHorizontal then
  begin
    var LSwap := LAlong;
    LAlong := LAcross;
    LAcross := LSwap;
  end;

  // 나란히 기운 두 글줄은 축 방향으로 높이/|sin| 만 떨어져도 겹치지 않는다. 눕힐수록 그 값이 커지므로 상자 폭이 한도다.
  Result := LWidth * LAlong + LHeight * LAcross + 14;
  if LAcross > 0.01 then
  begin
    Result := Min(Result, LHeight / LAcross + 2);
  end;
end;

class function TChartAxisRenderer.LabelBandHeight(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec;
  const ATicks: TArray<TChartTick>): Single;
begin
  if not AAxis.ShowLabels then
  begin
    Exit(0);
  end;

  ACanvas.SetFont(AAxis.LabelFontName, AAxis.LabelFontSize, AAxis.LabelBold);
  Result := ACanvas.MeasureText('0').Height;
  if AAxis.LabelAngle = 0 then
  begin
    Exit;
  end;

  var LSin := Abs(Sin(DegToRad(AAxis.LabelAngle)));
  var LCos := Abs(Cos(DegToRad(AAxis.LabelAngle)));
  var LIndex := 0;
  for var LTick in ATicks do
  begin
    if not LTick.IsMinor then
    begin
      var LSize := ACanvas.MeasureText(AAxis.LabelText(LTick.Value, LIndex, LTick.Text));
      Result := Max(Result, LSize.Width * LSin + LSize.Height * LCos);
      Inc(LIndex);
    end;
  end;
end;

class procedure TChartAxisRenderer.DrawGrid(const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase; ALayout: TChartLayout);
begin
  var LPlot := ACtx.PlotRect;
  var LX := ALayout.XAxis;
  var LY := ALayout.YAxis;

  // 보조 격자 먼저(주 격자 아래)
  if LX.ShowMinorGrid then
  begin
    for var LTick in ACtx.XTicks do
    begin
      if LTick.IsMinor then
      begin
        var LPx := Crisp(ACtx.XScale.Map(LTick.Value));
        StyledLine(ACanvas, LPx, LPlot.Top, LPx, LPlot.Bottom, LX.GridColor, LX.GridWidth, LX.GridStyle);
      end;
    end;
  end;

  if LY.ShowMinorGrid then
  begin
    for var LTick in ACtx.YTicks do
    begin
      if LTick.IsMinor then
      begin
        var LPy := Crisp(ACtx.YScale.Map(LTick.Value));
        StyledLine(ACanvas, LPlot.Left, LPy, LPlot.Right, LPy, LY.GridColor, LY.GridWidth, LY.GridStyle);
      end;
    end;
  end;

  // 주 격자
  if LX.ShowGrid then
  begin
    for var LTick in ACtx.XTicks do
    begin
      if not LTick.IsMinor then
      begin
        var LPx := Crisp(ACtx.XScale.Map(LTick.Value));
        StyledLine(ACanvas, LPx, LPlot.Top, LPx, LPlot.Bottom, LX.GridColor, LX.GridWidth, LX.GridStyle);
      end;
    end;
  end;

  if LY.ShowGrid then
  begin
    for var LTick in ACtx.YTicks do
    begin
      if not LTick.IsMinor then
      begin
        var LPy := Crisp(ACtx.YScale.Map(LTick.Value));
        StyledLine(ACanvas, LPlot.Left, LPy, LPlot.Right, LPy, LY.GridColor, LY.GridWidth, LY.GridStyle);
      end;
    end;
  end;
end;

// 세로축 하나 — 선·틱·라벨·제목을 plot 의 왼쪽이나 오른쪽에
procedure DrawVerticalAxis(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec; AScale: TChartScale;
  const ATicks: TArray<TChartTick>; const APlot: TRectF; AAtRight: Boolean; ALeftEdge: Single);
begin
  // plot 에서 바깥으로 가는 방향과, 바깥 틱·라벨이 시작하는 자리
  var LOutward: Single := if AAtRight then 1 else -1;
  var LEdge := if AAtRight then APlot.Right else APlot.Left;
  var LOuterEdge := LEdge + LOutward;

  if AAxis.ShowLine then
  begin
    var LAxisX := LEdge + LOutward * 0.5;
    ACanvas.DrawLine(LAxisX, APlot.Top, LAxisX, APlot.Bottom + 1, AAxis.LineColor, AAxis.LineWidth);
  end;

  var LOuter: Single := 0;   // 라벨 오프셋 산정용(바깥 틱 길이)
  if AAxis.ShowTicks then
  begin
    if not AAxis.TicksInner then
    begin
      LOuter := AAxis.TickLength;
    end;

    for var LTick in ATicks do
    begin
      if LTick.IsMinor and not AAxis.ShowMinorTicks then
      begin
        Continue;
      end;

      var LPy := Crisp(AScale.Map(LTick.Value));
      var LLen := if LTick.IsMinor then AAxis.MinorTickLength else AAxis.TickLength;
      if AAxis.TicksInner then
      begin
        ACanvas.DrawLine(LEdge, LPy, LEdge - LOutward * LLen, LPy, AAxis.TickColor, AAxis.TickWidth);
      end
      else
      begin
        ACanvas.DrawLine(LOuterEdge, LPy, LOuterEdge + LOutward * LLen, LPy, AAxis.TickColor, AAxis.TickWidth);
      end;
    end;
  end;

  if AAxis.ShowLabels then
  begin
    ACanvas.SetFont(AAxis.LabelFontName, AAxis.LabelFontSize, AAxis.LabelBold);
    var LLabelX := LOuterEdge + LOutward * (LOuter + LABEL_GAP);
    var LIndex := 0;
    var LHalf := ACanvas.MeasureText('0').Height / 2;
    for var LTick in ATicks do
    begin
      if not LTick.IsMinor then
      begin
        var LLabelY := AScale.Map(LTick.Value);
        if AAxis.LabelsInside and (APlot.Height > LHalf * 2) then
        begin
          LLabelY := EnsureRange(LLabelY, APlot.Top + LHalf, APlot.Bottom - LHalf);
        end;

        DrawYLabel(ACanvas, AAxis, AAxis.LabelText(LTick.Value, LIndex, LTick.Text), LLabelX,
          LLabelY, AAtRight);
        Inc(LIndex);
      end;
    end;
  end;

  if AAxis.Title = '' then
  begin
    Exit;
  end;

  // 제목 — 왼쪽은 이 plot 이 차지한 자리의 왼쪽 가장자리에 붙여 270°(아래→위로 읽힘), 오른쪽은 라벨 다음에 90°.
  // 자리는 마진(AxisExtent)에 예약되어 있다. 라벨 폭을 같은 함수로 재므로 예약 영역 밖으로 나가지 않는다.
  var LLabelW := if AAtRight then TChartAxisRenderer.LabelBandWidth(ACanvas, AAxis, ATicks) else 0;
  ACanvas.SetFont(AAxis.TitleFontName, AAxis.TitleFontSize, AAxis.TitleBold);
  var LTitleH := ACanvas.MeasureText('0').Height;
  var LMiddle := (APlot.Top + APlot.Bottom) * 0.5;
  if AAtRight then
  begin
    ACanvas.DrawText(AAxis.Title, LOuterEdge + LOuter + LABEL_GAP + LLabelW + LABEL_GAP + LTitleH, LMiddle,
      AAxis.TitleColor, ctaCenter, 90);
  end
  else
  begin
    ACanvas.DrawText(AAxis.Title, ALeftEdge + 2 + LTitleH * 0.5, LMiddle, AAxis.TitleColor, ctaCenter, 270);
  end;
end;

// 가로축 하나 — 선·틱·라벨·제목을 plot 의 아래나 위에
procedure DrawHorizontalAxis(const ACanvas: TCanvasBase; AAxis: TChartAxisSpec; AScale: TChartScale;
  const ATicks: TArray<TChartTick>; const APlot: TRectF; AAtTop: Boolean);
begin
  // plot 에서 바깥으로 가는 방향과, 바깥 틱·라벨이 시작하는 자리
  var LOutward: Single := if AAtTop then -1 else 1;
  var LEdge := if AAtTop then APlot.Top else APlot.Bottom;
  var LOuterEdge := LEdge + LOutward;

  if AAxis.ShowLine then
  begin
    var LAxisY := LEdge + LOutward * 0.5;
    ACanvas.DrawLine(APlot.Left - 1, LAxisY, APlot.Right, LAxisY, AAxis.LineColor, AAxis.LineWidth);
  end;

  // 축 브레이크 표식(ECharts xAxis.breaks) — 갭 경계에 옅은 세로 점선 + 축 위 지그재그(//)
  for var LBreak in AAxis.Breaks do
  begin
    var LBreakX := Crisp(AScale.Map(LBreak));
    if (LBreakX <= APlot.Left) or (LBreakX >= APlot.Right) then
    begin
      Continue;
    end;

    var LBreakY := APlot.Top;
    while LBreakY < APlot.Bottom do
    begin
      ACanvas.DrawLine(LBreakX, LBreakY, LBreakX, Min(LBreakY + 3, APlot.Bottom), Argb($FFCCCCCC), 1);
      LBreakY := LBreakY + 6;
    end;

    ACanvas.DrawLine(LBreakX - 4, LEdge + 4, LBreakX + 1, LEdge - 4, AAxis.LineColor, 1.4);
    ACanvas.DrawLine(LBreakX - 1, LEdge + 4, LBreakX + 4, LEdge - 4, AAxis.LineColor, 1.4);
  end;

  var LOuter: Single := 0;   // 라벨 오프셋 산정용(바깥 틱 길이)
  if AAxis.ShowTicks then
  begin
    if not AAxis.TicksInner then
    begin
      LOuter := AAxis.TickLength;
    end;

    for var LTick in ATicks do
    begin
      if LTick.IsMinor and not AAxis.ShowMinorTicks then
      begin
        Continue;
      end;

      var LPx := Crisp(AScale.Map(LTick.Value));
      var LLen := if LTick.IsMinor then AAxis.MinorTickLength else AAxis.TickLength;
      if AAxis.TicksInner then
      begin
        ACanvas.DrawLine(LPx, LEdge, LPx, LEdge - LOutward * LLen, AAxis.TickColor, AAxis.TickWidth);
      end
      else
      begin
        ACanvas.DrawLine(LPx, LOuterEdge, LPx, LOuterEdge + LOutward * LLen, AAxis.TickColor, AAxis.TickWidth);
      end;
    end;
  end;

  if AAxis.ShowLabels then
  begin
    ACanvas.SetFont(AAxis.LabelFontName, AAxis.LabelFontSize, AAxis.LabelBold);
    var LLabelY := LOuterEdge + LOutward * (LOuter + LABEL_GAP);
    var LIndex := 0;
    for var LTick in ATicks do
    begin
      if not LTick.IsMinor then
      begin
        DrawXLabel(ACanvas, AAxis, AAxis.LabelText(LTick.Value, LIndex, LTick.Text), AScale.Map(LTick.Value),
          LLabelY, AAtTop);
        Inc(LIndex);
      end;
    end;
  end;

  if AAxis.Title = '' then
  begin
    Exit;
  end;

  // 제목 — 라벨 행의 바깥. 자리는 마진(AxisExtent)에 예약되어 있다.
  var LBand := TChartAxisRenderer.LabelBandHeight(ACanvas, AAxis, ATicks);
  ACanvas.SetFont(AAxis.TitleFontName, AAxis.TitleFontSize, AAxis.TitleBold);
  var LTitleY := LOuterEdge + LOutward * (LOuter + LABEL_GAP + LBand + 4);
  if AAtTop then
  begin
    LTitleY := LTitleY - ACanvas.MeasureText('0').Height;
  end;

  ACanvas.DrawText(AAxis.Title, (APlot.Left + APlot.Right) * 0.5, LTitleY, AAxis.TitleColor, ctaCenter);
end;

class procedure TChartAxisRenderer.DrawAxes(const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase; ALayout: TChartLayout);
begin
  var LPlot := ACtx.PlotRect;
  var LY := ALayout.YAxis;

  // ── 가로축 ── 주 축이 상단(XAxis.Position, ECharts xAxis.position:'top')이면 보조 축은 하단으로 간다
  var LXAtTop := ALayout.XAxis.Position = cpapTop;
  DrawHorizontalAxis(ACanvas, ALayout.XAxis, ACtx.XScale, ACtx.XTicks, LPlot, LXAtTop);
  if ACtx.XScaleTop <> nil then
  begin
    DrawHorizontalAxis(ACanvas, ALayout.XAxisTop, ACtx.XScaleTop, ACtx.XTicksTop, LPlot, not LXAtTop);
  end;

  // ── 세로축 ── 주 축이 오른쪽(YAxis.Position)이면 보조 축은 왼쪽으로 간다
  var LMainAtRight := LY.Position = cpapRight;
  DrawVerticalAxis(ACanvas, LY, ACtx.YScale, ACtx.YTicks, LPlot, LMainAtRight, ACtx.BaseRect.Left);
  if ACtx.YScaleRight <> nil then
  begin
    DrawVerticalAxis(ACanvas, ALayout.YAxisRight, ACtx.YScaleRight, ACtx.YTicksRight, LPlot, not LMainAtRight, ACtx.BaseRect.Left);
  end;
end;
{$ENDREGION}

end.
