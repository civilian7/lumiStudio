/// <summary>Legend renderer: draws the color swatch + name of named traces at the top right of the plot.
/// Infers the representative color per trace type (Fill/Line/Marker/colorway).</summary>
unit Charting.Legend;

interface

{$REGION 'uses'}
uses
  Charting.Figure,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Static helper that draws the trace legend and computes the height the top legend takes.</summary>
  TChartLegendRenderer = class
  public
    /// <summary>If there is at least one legend item (a named trace, or a slice of the first pie/funnel), draws the legend
    /// at the LegendPosition corner.</summary>
    /// <returns>Places of the drawn items (used to pick a series by clicking). An empty array if nothing was
    /// drawn.</returns>
    class function Draw(AFigure: TChartFigure; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase): TArray<TChartLegendSpot>;
    /// <summary>Height (px) the top legend must reserve above the plot. >0 only for the top position with items.
    /// The pipeline lowers the plot top by this much so that data does not overlap the legend.</summary>
    class function ReservedTopHeight(AFigure: TChartFigure; const ACanvas: TCanvasBase; AAvailWidth: Single = 0): Single;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  Charting.Types,
  Charting.Trace,
  Charting.Color;
{$ENDREGION}

const
  SWATCH = 12;
  LEGEND_PAD = 6;
  ROW_GAP = 4;

// 트레이스 타입별 대표 범례색 — 타입 특성은 레지스트리 trait 로 질의(하드코딩 금지)
function LegendColor(ATrace: TChartTrace; AIndex: Integer): TChartColor;
begin
  if TChartTraceRegistry.HasTrait(ATrace.TraceType, cptItemLegend) then
  begin
    Result := ColorwayAt(AIndex);
  end
  else
  if TChartTraceRegistry.HasTrait(ATrace.TraceType, cptFilledSwatch) then
  begin
    Result := ATrace.Fill.Color;
  end
  else
  if ATrace.Mode = cptmMarkers then
  begin
    Result := ATrace.Marker.Color;
  end
  else
  begin
    Result := ATrace.Line.Color;
  end;
end;

// 범례 항목 구성 — 단일 pie/funnel 이면 슬라이스(Headers)를, 아니면 이름 있는 트레이스를.
procedure BuildLegendItems(AFigure: TChartFigure; out ALabels: TArray<string>; out AColors: TArray<TChartColor>;
  out ASpots: TArray<TChartLegendSpot>);
begin
  ALabels := nil;
  AColors := nil;
  ASpots := nil;
  var LSpot := Default(TChartLegendSpot);

  // 첫 표시 트레이스가 pie/funnel(슬라이스 이름 보유)이면 슬라이스를 범례 항목으로.
  for var I := 0 to AFigure.Data.Count - 1 do
  begin
    if AFigure.Data[I].Visible then
    begin
      var LFirst := AFigure.Data[I];
      if TChartTraceRegistry.HasTrait(LFirst.TraceType, cptItemLegend) and (Length(LFirst.Headers) > 0) then
      begin
        for var S := 0 to High(LFirst.Headers) do
        begin
          ALabels := ALabels + [LFirst.Headers[S]];
          AColors := AColors + [ColorwayAt(S)];
          LSpot.TraceIndex := I;
          LSpot.ItemIndex := S;
          ASpots := ASpots + [LSpot];
        end;

        Exit;
      end;

      Break;
    end;
  end;

  // 기본 — 이름 있는 트레이스.
  for var I := 0 to AFigure.Data.Count - 1 do
  begin
    if AFigure.Data[I].Visible and (AFigure.Data[I].Name <> '') then
    begin
      ALabels := ALabels + [AFigure.Data[I].Name];
      AColors := AColors + [LegendColor(AFigure.Data[I], I)];
      LSpot.TraceIndex := I;
      LSpot.ItemIndex := -1;
      ASpots := ASpots + [LSpot];
    end;
  end;
end;

{$REGION 'TChartLegendRenderer'}
/// 가로 범례의 항목을 줄에 나눈다: 한 줄이 AMaxWidth 를 넘으면 다음 줄로 넘긴다(0 이하면 한 줄).
/// 돌려주는 값은 줄 수, ARowOf 는 항목마다의 줄 번호, AWidest 는 가장 긴 줄의 폭(양쪽 여백 포함).
function WrapLegendRows(const AItemW: TArray<Single>; AMaxWidth: Single; out ARowOf: TArray<Integer>;
  out AWidest: Single): Integer;
begin
  SetLength(ARowOf, Length(AItemW));
  AWidest := 0;
  Result := 1;
  var LRowW: Single := LEGEND_PAD * 2;
  var LInRow := 0;
  for var I := 0 to High(AItemW) do
  begin
    var LAdd := AItemW[I];
    if LInRow > 0 then
    begin
      LAdd := LAdd + LEGEND_PAD * 2;
    end;

    // 줄의 첫 항목은 넘쳐도 그 줄에 둔다
    if (AMaxWidth > 0) and (LInRow > 0) and (LRowW + LAdd > AMaxWidth) then
    begin
      Inc(Result);
      LRowW := LEGEND_PAD * 2;
      LInRow := 0;
      LAdd := AItemW[I];
    end;

    LRowW := LRowW + LAdd;
    Inc(LInRow);
    ARowOf[I] := Result - 1;
    AWidest := Max(AWidest, LRowW);
  end;
end;

class function TChartLegendRenderer.Draw(AFigure: TChartFigure; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase): TArray<TChartLegendSpot>;
begin
  Result := nil;
  var LLabels: TArray<string>;
  var LColors: TArray<TChartColor>;
  var LSpots: TArray<TChartLegendSpot>;
  BuildLegendItems(AFigure, LLabels, LColors, LSpots);
  if Length(LLabels) < 1 then
  begin
    Exit;
  end;

  // 상단 X 축이 표시되면 그 밴드(틱+라벨+제목) 높이를 구해, top 위치 범례를 그 위로 올린다(겹침 방지).
  // 위에 놓이는 축: 주 축을 위에 두었으면(XAxis.Position) 그 축이고, 아니면 보조 축을 쓰는 계열이 있을 때의 보조 축이다
  var LTopBand: Single := 0;
  var LTa: TChartAxisSpec := nil;
  if AFigure.Layout.XAxis.Position = cpapTop then
  begin
    LTa := AFigure.Layout.XAxis;
  end
  else
  begin
    for var LTr in AFigure.Data do
    begin
      if LTr.Visible and (LTr.HAxis = chaTop) then
      begin
        LTa := AFigure.Layout.XAxisTop;
        Break;
      end;
    end;
  end;

  if LTa <> nil then
  begin
    if LTa.ShowLabels then
    begin
      ACanvas.SetFont(LTa.LabelFontName, LTa.LabelFontSize, LTa.LabelBold);
      LTopBand := ACanvas.MeasureText('0').Height + 6;
    end;

    if LTa.ShowTicks and not LTa.TicksInner then
    begin
      LTopBand := LTopBand + LTa.TickLength;
    end;

    if LTa.Title <> '' then
    begin
      ACanvas.SetFont(LTa.TitleFontName, LTa.TitleFontSize, LTa.TitleBold);
      LTopBand := LTopBand + ACanvas.MeasureText('0').Height + 6;
    end;
  end;

  ACanvas.SetFont(AFigure.Layout.LegendFontName, AFigure.Layout.LegendFontSize);
  var LTextH := Round(ACanvas.MeasureText('Ag').Height);
  var LRowH := Max(SWATCH, LTextH);

  // 각 항목 폭(견본 + 간격 + 이름)
  var LItemW: TArray<Single> := nil;
  var LMaxItemW: Single := 0;
  for var K := 0 to High(LLabels) do
  begin
    var LW := SWATCH + LEGEND_PAD + ACanvas.MeasureText(LLabels[K]).Width;
    LItemW := LItemW + [LW];
    LMaxItemW := Max(LMaxItemW, LW);
  end;

  var LHorz := AFigure.Layout.LegendOrientation = cploHorizontal;
  var LCount := Length(LLabels);

  // 박스 크기
  // 가로 범례는 plot 폭을 넘으면 여러 줄로 넘긴다
  var LBoxW: Single;
  var LBoxH: Single;
  var LRowOf: TArray<Integer> := nil;
  if LHorz then
  begin
    var LRows := WrapLegendRows(LItemW, ACtx.PlotRect.Width - 16, LRowOf, LBoxW);
    LBoxH := LEGEND_PAD + LRows * LRowH + (LRows - 1) * ROW_GAP + LEGEND_PAD;
  end
  else
  begin
    LBoxW := LEGEND_PAD + LMaxItemW + LEGEND_PAD;
    LBoxH := LEGEND_PAD + LCount * LRowH + (LCount - 1) * ROW_GAP + LEGEND_PAD;
  end;

  // 위치(모서리 기준)
  var LPlot := ACtx.PlotRect;
  var LBoxL: Single;
  var LBoxT: Single;
  case AFigure.Layout.LegendPosition of
    cplpTopRight:
      begin
        LBoxL := LPlot.Right - LBoxW - 8;
        LBoxT := LPlot.Top - LBoxH - 4 - LTopBand;   // plot 위 확보 밴드(상단축 있으면 그 위로)
      end;
    cplpBottomLeft:
      begin
        LBoxL := LPlot.Left + 8;
        LBoxT := LPlot.Bottom - LBoxH - 8;
      end;
    cplpBottomRight:
      begin
        LBoxL := LPlot.Right - LBoxW - 8;
        LBoxT := LPlot.Bottom - LBoxH - 8;
      end;
  else
    // cplpTopLeft (기본)
    LBoxL := LPlot.Left + 8;
    LBoxT := LPlot.Top - LBoxH - 4 - LTopBand;   // plot 위 확보 밴드(상단축 있으면 그 위로)
  end;

  // 배경은 테마 기반(반투명), 테두리·글자색은 범례 전용 설정(CSS .legend 로 조정 가능).
  var LBg := Argb((AFigure.Layout.PaperColor.Value and $00FFFFFF) or $E6000000);   // 반투명 배경
  var LBorder := AFigure.Layout.LegendBorderColor;
  var LText := AFigure.Layout.LegendColor;

  ACanvas.FillRect(TRectF.Create(LBoxL, LBoxT, LBoxL + LBoxW, LBoxT + LBoxH), LBg);
  if AFigure.Layout.LegendBorderWidth > 0 then
  begin
    ACanvas.StrokeRect(TRectF.Create(LBoxL, LBoxT, LBoxL + LBoxW, LBoxT + LBoxH),
      LBorder, AFigure.Layout.LegendBorderWidth);
  end;

  if LHorz then
  begin
    var LX := LBoxL + LEGEND_PAD;
    for var R := 0 to High(LLabels) do
    begin
      if (R > 0) and (LRowOf[R] <> LRowOf[R - 1]) then
      begin
        LX := LBoxL + LEGEND_PAD;
      end;

      var LRowY := LBoxT + LEGEND_PAD + LRowOf[R] * (LRowH + ROW_GAP);
      var LSwatchY := LRowY + (LRowH - SWATCH) * 0.5;
      ACanvas.FillRect(TRectF.Create(LX, LSwatchY, LX + SWATCH, LSwatchY + SWATCH), LColors[R]);
      ACanvas.DrawText(LLabels[R], LX + SWATCH + LEGEND_PAD, LRowY, LText);
      LSpots[R].Rect := TRectF.Create(LX - LEGEND_PAD, LRowY - ROW_GAP * 0.5, LX + LItemW[R] + LEGEND_PAD,
        LRowY + LRowH + ROW_GAP * 0.5);
      LX := LX + LItemW[R] + LEGEND_PAD * 2;
    end;
  end
  else
  begin
    for var R := 0 to High(LLabels) do
    begin
      var LRowY := LBoxT + LEGEND_PAD + R * (LRowH + ROW_GAP);
      var LSwatchY := LRowY + (LRowH - SWATCH) * 0.5;
      ACanvas.FillRect(TRectF.Create(LBoxL + LEGEND_PAD, LSwatchY,
        LBoxL + LEGEND_PAD + SWATCH, LSwatchY + SWATCH), LColors[R]);
      ACanvas.DrawText(LLabels[R], LBoxL + LEGEND_PAD + SWATCH + LEGEND_PAD, LRowY, LText);
      LSpots[R].Rect := TRectF.Create(LBoxL, LRowY - ROW_GAP * 0.5, LBoxL + LBoxW, LRowY + LRowH + ROW_GAP * 0.5);
    end;
  end;

  Result := LSpots;
end;

class function TChartLegendRenderer.ReservedTopHeight(AFigure: TChartFigure; const ACanvas: TCanvasBase; AAvailWidth: Single): Single;
begin
  Result := 0;
  if not AFigure.Layout.ShowLegend then
  begin
    Exit;
  end;

  // 상단 위치만 공간 확보(하단/좌우는 plot 안이나 밖 별도 처리).
  if not (AFigure.Layout.LegendPosition in [cplpTopLeft, cplpTopRight]) then
  begin
    Exit;
  end;

  var LLabels: TArray<string>;
  var LColors: TArray<TChartColor>;
  var LUnused: TArray<TChartLegendSpot>;
  BuildLegendItems(AFigure, LLabels, LColors, LUnused);
  var LCount := Length(LLabels);
  if LCount < 1 then
  begin
    Exit;
  end;

  ACanvas.SetFont(AFigure.Layout.LegendFontName, AFigure.Layout.LegendFontSize);
  var LTextH := Round(ACanvas.MeasureText('Ag').Height);
  var LRowH := Max(SWATCH, LTextH);

  var LBoxH: Single;
  if AFigure.Layout.LegendOrientation = cploHorizontal then
  begin
    var LItemW: TArray<Single> := nil;
    for var LLabel in LLabels do
    begin
      LItemW := LItemW + [SWATCH + LEGEND_PAD + ACanvas.MeasureText(LLabel).Width];
    end;

    var LRowOf: TArray<Integer>;
    var LWidest: Single;
    var LRows := WrapLegendRows(LItemW, AAvailWidth, LRowOf, LWidest);
    LBoxH := LEGEND_PAD + LRows * LRowH + (LRows - 1) * ROW_GAP + LEGEND_PAD;
  end
  else
  begin
    LBoxH := LEGEND_PAD + LCount * LRowH + (LCount - 1) * ROW_GAP + LEGEND_PAD;
  end;

  Result := LBoxH + 12;   // 박스 + 위/아래 여백(4+8)
end;
{$ENDREGION}

end.
