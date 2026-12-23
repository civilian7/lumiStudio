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
  const ATicks: TArray<TChartTick>; const APlot: TRectF; AAtRight: Boolean);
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
    for var LTick in ATicks do
    begin
      if not LTick.IsMinor then
      begin
        DrawYLabel(ACanvas, AAxis, AAxis.LabelText(LTick.Value, LIndex, LTick.Text), LLabelX,
          AScale.Map(LTick.Value), AAtRight);
        Inc(LIndex);
      end;
    end;
  end;

  if AAxis.Title = '' then
  begin
    Exit;
  end;

  // 제목 — 왼쪽은 캔버스 왼쪽 가장자리에 붙여 270°(아래→위로 읽힘), 오른쪽은 라벨 다음에 90°.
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
    ACanvas.DrawText(AAxis.Title, 2 + LTitleH * 0.5, LMiddle, AAxis.TitleColor, ctaCenter, 270);
  end;
end;

class procedure TChartAxisRenderer.DrawAxes(const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase; ALayout: TChartLayout);
begin
  var LPlot := ACtx.PlotRect;
  var LX := ALayout.XAxis;
  var LY := ALayout.YAxis;

  // X 축을 상단에 배치할지(ECharts xAxis.position:'top'). 반전 grid 등에서 사용.
  var LXAtTop := LX.Position = cpapTop;
  var LXBaseY := LPlot.Bottom;
  if LXAtTop then
  begin
    LXBaseY := LPlot.Top;
  end;

  // ── 축선 ──
  if LX.ShowLine then
  begin
    var LAxisY := LXBaseY + 0.5;
    if LXAtTop then
    begin
      LAxisY := LXBaseY - 0.5;
    end;

    ACanvas.DrawLine(LPlot.Left - 1, LAxisY, LPlot.Right, LAxisY, LX.LineColor, LX.LineWidth);
  end;

  // ── 축 브레이크 표식(ECharts xAxis.breaks) — 갭 경계에 옅은 세로 점선 + 축 위 지그재그(//) ──
  if Length(LX.Breaks) > 0 then
  begin
    for var LBrk in LX.Breaks do
    begin
      var LBx := Crisp(ACtx.XScale.Map(LBrk));
      if (LBx <= LPlot.Left) or (LBx >= LPlot.Right) then
      begin
        Continue;
      end;

      // 플롯 내 옅은 세로 점선 — 시간 불연속 표시
      var LBy := LPlot.Top;
      while LBy < LPlot.Bottom do
      begin
        ACanvas.DrawLine(LBx, LBy, LBx, Min(LBy + 3, LPlot.Bottom), Argb($FFCCCCCC), 1);
        LBy := LBy + 6;
      end;

      // x 축선 위 지그재그(//) 브레이크 글리프
      ACanvas.DrawLine(LBx - 4, LXBaseY + 4, LBx + 1, LXBaseY - 4, LX.LineColor, 1.4);
      ACanvas.DrawLine(LBx - 1, LXBaseY + 4, LBx + 4, LXBaseY - 4, LX.LineColor, 1.4);
    end;
  end;

  // ── X 틱(주/보조) ──
  var LXOuter: Single := 0;   // 라벨 오프셋 산정용(바깥 틱 길이)
  if LX.ShowTicks then
  begin
    if not LX.TicksInner then
    begin
      LXOuter := LX.TickLength;
    end;

    for var LTick in ACtx.XTicks do
    begin
      var LPx := Crisp(ACtx.XScale.Map(LTick.Value));
      var LLen := LX.TickLength;
      if LTick.IsMinor then
      begin
        if not LX.ShowMinorTicks then
        begin
          Continue;
        end;

        LLen := LX.MinorTickLength;
      end;

      if LX.TicksInner then
      begin
        if LXAtTop then
        begin
          ACanvas.DrawLine(LPx, LXBaseY, LPx, LXBaseY + LLen, LX.TickColor, LX.TickWidth);
        end
        else
        begin
          ACanvas.DrawLine(LPx, LXBaseY, LPx, LXBaseY - LLen, LX.TickColor, LX.TickWidth);
        end;
      end
      else
      begin
        if LXAtTop then
        begin
          ACanvas.DrawLine(LPx, LXBaseY - 1, LPx, LXBaseY - 1 - LLen, LX.TickColor, LX.TickWidth);
        end
        else
        begin
          ACanvas.DrawLine(LPx, LXBaseY + 1, LPx, LXBaseY + 1 + LLen, LX.TickColor, LX.TickWidth);
        end;
      end;
    end;
  end;

  // ── X 라벨 ──
  if LX.ShowLabels then
  begin
    ACanvas.SetFont(LX.LabelFontName, LX.LabelFontSize, LX.LabelBold);
    var LLabelY := LXBaseY + 1 + LXOuter + LABEL_GAP;
    if LXAtTop then
    begin
      // 상단 배치: 라벨 아래쪽이 축에 붙는다.
      LLabelY := LXBaseY - 1 - LXOuter - LABEL_GAP;
    end;

    var LXIdx := 0;
    for var LTick in ACtx.XTicks do
    begin
      if LTick.IsMinor then
      begin
        Continue;
      end;

      DrawXLabel(ACanvas, LX, LX.LabelText(LTick.Value, LXIdx, LTick.Text),
        ACtx.XScale.Map(LTick.Value), LLabelY, LXAtTop);
      Inc(LXIdx);
    end;
  end;

  // ── 축 제목 ──
  if LX.Title <> '' then
  begin
    // 상단 배치면 라벨 행은 위에 있으므로 제목이 plot 바로 아래에 온다.
    var LXBand: Single := 0;
    if not LXAtTop then
    begin
      LXBand := LabelBandHeight(ACanvas, LX, ACtx.XTicks);
    end;

    ACanvas.SetFont(LX.TitleFontName, LX.TitleFontSize, LX.TitleBold);
    ACanvas.DrawText(LX.Title, (LPlot.Left + LPlot.Right) * 0.5,
      ACtx.PlotRect.Bottom + 1 + LXOuter + LABEL_GAP + LXBand + 4,
      LX.TitleColor, ctaCenter);
  end;

  // ── 상단 보조 X축 ──
  if ACtx.XScaleTop <> nil then
  begin
    var LXt := ALayout.XAxisTop;
    if LXt.ShowLine then
    begin
      ACanvas.DrawLine(LPlot.Left - 1, LPlot.Top - 0.5, LPlot.Right, LPlot.Top - 0.5,
        LXt.LineColor, LXt.LineWidth);
    end;

    var LTOuter: Single := 0;
    if LXt.ShowTicks then
    begin
      if not LXt.TicksInner then
      begin
        LTOuter := LXt.TickLength;
      end;

      for var LTick in ACtx.XTicksTop do
      begin
        var LPx := Crisp(ACtx.XScaleTop.Map(LTick.Value));
        var LLen := LXt.TickLength;
        if LTick.IsMinor then
        begin
          if not LXt.ShowMinorTicks then
          begin
            Continue;
          end;

          LLen := LXt.MinorTickLength;
        end;

        if LXt.TicksInner then
        begin
          ACanvas.DrawLine(LPx, LPlot.Top, LPx, LPlot.Top + LLen, LXt.TickColor, LXt.TickWidth);
        end
        else
        begin
          ACanvas.DrawLine(LPx, LPlot.Top - 1, LPx, LPlot.Top - 1 - LLen, LXt.TickColor, LXt.TickWidth);
        end;
      end;
    end;

    if LXt.ShowLabels then
    begin
      ACanvas.SetFont(LXt.LabelFontName, LXt.LabelFontSize, LXt.LabelBold);
      var LLY := LPlot.Top - 1 - LTOuter - LABEL_GAP;
      var LTIdx := 0;
      for var LTick in ACtx.XTicksTop do
      begin
        if not LTick.IsMinor then
        begin
          DrawXLabel(ACanvas, LXt, LXt.LabelText(LTick.Value, LTIdx, LTick.Text),
            ACtx.XScaleTop.Map(LTick.Value), LLY, True);
          Inc(LTIdx);
        end;
      end;
    end;

    // ── 상단 축 제목 — plot 위쪽, 라벨 행보다 더 위(회전 없음) ──
    // 주의: 상단 축 제목 자리는 마진에 예약된다. 그리는 조건
    //   (XScaleTop <> nil)과 마진 예약 조건(LUseTop)이 <b>같고</b>, AxisExtent 가 제목 높이까지
    //   더한다. 상단 축을 쓰는 트레이스가 없으면 스케일 자체가 만들어지지 않아 여기도 안 온다.
    if LXt.Title <> '' then
    begin
      var LTLabelH := LabelBandHeight(ACanvas, LXt, ACtx.XTicksTop);
      ACanvas.SetFont(LXt.TitleFontName, LXt.TitleFontSize, LXt.TitleBold);
      var LTTitleH := ACanvas.MeasureText('0').Height;
      ACanvas.DrawText(LXt.Title, (LPlot.Left + LPlot.Right) * 0.5,
        LPlot.Top - 1 - LTOuter - LABEL_GAP - LTLabelH - 4 - LTTitleH,
        LXt.TitleColor, ctaCenter);
    end;
  end;

  // ── 세로축 ── 주 축이 오른쪽(YAxis.Position)이면 보조 축은 왼쪽으로 간다
  var LMainAtRight := LY.Position = cpapRight;
  DrawVerticalAxis(ACanvas, LY, ACtx.YScale, ACtx.YTicks, LPlot, LMainAtRight);
  if ACtx.YScaleRight <> nil then
  begin
    DrawVerticalAxis(ACanvas, ALayout.YAxisRight, ACtx.YScaleRight, ACtx.YTicksRight, LPlot, not LMainAtRight);
  end;
end;
{$ENDREGION}

end.
