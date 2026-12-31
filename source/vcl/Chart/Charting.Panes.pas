/// <summary>
///   Areas stacked vertically: plots that share a horizontal axis, like price and volume of a stock chart.
///   Each area has one figure and its own value axes (left, right). Heights are divided by weight, and the left and
///   right of the plots are aligned to the widest axis.
/// </summary>
unit Charting.Panes;

interface

{$REGION 'uses'}
uses
  System.Types,
  Vcl.Canvas,
  Charting.Figure,
  Charting.Pipeline;
{$ENDREGION}

type
  /// <summary>Layout and rendering of the areas: stateless, class methods.</summary>
  TChartPanes = class
  public
    /// <summary>Draws the areas inside AArea from top to bottom. Does not clear the background.</summary>
    /// <param name="AWeights">Weights of the plot heights. The room for axes and ticks is not counted. 1 if missing or 0
    /// or less.</param>
    /// <param name="AGap">
    ///   Distance (px) between upper and lower plots. If negative (default), each area keeps its own margins: the names
    ///   at the ends of the value axes do not touch each other.
    ///   If 0, the plots touch and share one border line.
    /// </param>
    /// <returns>The plot and ranges of each area.</returns>
    /// <remarks>Ticks, names and title of the horizontal axis are drawn only in the bottom area. If the axis is at the
    ///   top (<c>Position=cpapTop</c>), only at the very top. The caller sets the horizontal axis ranges the same.
    ///   <para>Warning: when AGap is given, the margins of the areas overlap. The name at the very end of a value axis
    ///   may overlap that of the neighboring area, so leave some slack in the value range.</para></remarks>
    class function Render(const AFigures: TArray<TChartFigure>; const AWeights: TArray<Single>;
      const ACanvas: TCanvasBase; const AArea: TRectF; AGap: Single = -1): TArray<TChartPlotInfo>;
    /// <summary>The number of the upper area if the position is on the boundary of two plots, otherwise -1.</summary>
    class function SplitterAt(const APlots: TArray<TRectF>; AX, AY: Single; ATolerance: Single = 3): Integer;
    /// <summary>Weights with the boundary between AUpper and the area below it moved to AY. The heights of the other
/// areas are unchanged.</summary>
    /// <param name="AMinHeight">Minimum height (px) both plots must keep. Nothing is changed if both do not
    /// fit.</param>
    class function DragSplitter(const APlots: TArray<TRectF>; const AWeights: TArray<Single>; AUpper: Integer;
      AY: Single; AMinHeight: Single = 30): TArray<Single>;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types;
{$ENDREGION}

function WeightAt(const AWeights: TArray<Single>; AIndex: Integer): Single;
begin
  Result := if (AIndex <= High(AWeights)) and (AWeights[AIndex] > 0) then AWeights[AIndex] else 1;
end;

class function TChartPanes.Render(const AFigures: TArray<TChartFigure>; const AWeights: TArray<Single>;
  const ACanvas: TCanvasBase; const AArea: TRectF; AGap: Single): TArray<TChartPlotInfo>;
type
  // 그리는 동안 바꾸는 것
  TKept = record
    ShowLabels, ShowTicks: Boolean;
    Title: string;
    MinMargin: TChartMargin;
  end;
begin
  var LCount := Length(AFigures);
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LKept: TArray<TKept>;
  SetLength(LKept, LCount);
  for var I := 0 to High(AFigures) do
  begin
    var LLayout := AFigures[I].Layout;
    LKept[I].ShowLabels := LLayout.XAxis.ShowLabels;
    LKept[I].ShowTicks := LLayout.XAxis.ShowTicks;
    LKept[I].Title := LLayout.XAxis.Title;
    LKept[I].MinMargin := LLayout.MinMargin;
    if I <> (if LLayout.XAxis.Position = cpapTop then 0 else High(AFigures)) then
    begin
      LLayout.XAxis.ShowLabels := False;
      LLayout.XAxis.ShowTicks := False;
      LLayout.XAxis.Title := '';
    end;
  end;

  try
    // 축이 위아래로 차지하는 만큼을 뺀 높이를 비중대로 나눈다
    var LBases: TArray<TRectF>;
    var LAround: TArray<Single>;
    SetLength(LBases, LCount);
    SetLength(LAround, LCount);
    var LFree := AArea.Height;
    var LWeights: Single := 0;
    // plot 의 위와 아래에 드는 자리
    var LAbove, LBelow: TArray<Single>;
    SetLength(LAbove, LCount);
    SetLength(LBelow, LCount);
    for var I := 0 to High(AFigures) do
    begin
      var LPlot := TChartPipeline.MeasureAt(AFigures[I], ACanvas, AArea).PlotRect;
      LAbove[I] := LPlot.Top - AArea.Top;
      LBelow[I] := AArea.Bottom - LPlot.Bottom;
      LAround[I] := LAbove[I] + LBelow[I];
      LFree := LFree - LAround[I];
      LWeights := LWeights + WeightAt(AWeights, I);
    end;

    if AGap >= 0 then
    begin
      // 맞붙인다: 바깥의 자리는 맨 위의 위와 맨 아래의 아래뿐이고, 영역의 여백은 이웃의 plot 위로 겹친다
      LFree := Max(AArea.Height - LAbove[0] - LBelow[High(LBelow)] - AGap * (LCount - 1), LCount);
      var LPlotTop := AArea.Top + LAbove[0];
      for var I := 0 to High(AFigures) do
      begin
        var LHeight := LFree * WeightAt(AWeights, I) / LWeights;
        LBases[I] := TRectF.Create(AArea.Left, LPlotTop - LAbove[I], AArea.Right, LPlotTop + LHeight + LBelow[I]);
        LPlotTop := LPlotTop + LHeight + AGap;
      end;
    end
    else
    begin
      LFree := Max(LFree, LCount);
      var LTop := AArea.Top;
      for var I := 0 to High(AFigures) do
      begin
        var LHeight := LAround[I] + LFree * WeightAt(AWeights, I) / LWeights;
        LBases[I] := TRectF.Create(AArea.Left, LTop, AArea.Right, LTop + LHeight);
        LTop := LTop + LHeight;
      end;
    end;

    // 축의 폭은 눈금의 수에 따르고, 눈금의 수는 높이에 따른다: 높이를 정한 뒤에 잰다
    var LLeft: Single := 0;
    var LRight: Single := 0;
    for var I := 0 to High(AFigures) do
    begin
      var LPlot := TChartPipeline.MeasureAt(AFigures[I], ACanvas, LBases[I]).PlotRect;
      var LOuter := AFigures[I].Layout.OuterMargin;
      LLeft := Max(LLeft, LPlot.Left - AArea.Left - LOuter.Left);
      LRight := Max(LRight, AArea.Right - LPlot.Right - LOuter.Right);
    end;

    for var I := 0 to High(AFigures) do
    begin
      var LMargin := AFigures[I].Layout.MinMargin;
      LMargin.Left := LLeft;
      LMargin.Right := LRight;
      AFigures[I].Layout.MinMargin := LMargin;
      Result[I] := TChartPipeline.RenderAt(AFigures[I], ACanvas, LBases[I]);
    end;
  finally
    for var I := 0 to High(AFigures) do
    begin
      var LLayout := AFigures[I].Layout;
      LLayout.XAxis.ShowLabels := LKept[I].ShowLabels;
      LLayout.XAxis.ShowTicks := LKept[I].ShowTicks;
      LLayout.XAxis.Title := LKept[I].Title;
      LLayout.MinMargin := LKept[I].MinMargin;
    end;
  end;
end;

class function TChartPanes.SplitterAt(const APlots: TArray<TRectF>; AX, AY: Single; ATolerance: Single): Integer;
begin
  for var I := 0 to High(APlots) - 1 do
  begin
    if (AX >= APlots[I].Left) and (AX <= APlots[I].Right) and
      (AY >= APlots[I].Bottom - ATolerance) and (AY <= APlots[I + 1].Top + ATolerance) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

class function TChartPanes.DragSplitter(const APlots: TArray<TRectF>; const AWeights: TArray<Single>;
  AUpper: Integer; AY: Single; AMinHeight: Single): TArray<Single>;
begin
  SetLength(Result, Length(APlots));
  for var I := 0 to High(Result) do
  begin
    Result[I] := WeightAt(AWeights, I);
  end;

  if (AUpper < 0) or (AUpper >= High(APlots)) then
  begin
    Exit;
  end;

  var LBoth := APlots[AUpper].Height + APlots[AUpper + 1].Height;
  if LBoth < AMinHeight * 2 then
  begin
    Exit;
  end;

  // 경계는 두 plot 사이의 가운데
  var LGap := APlots[AUpper + 1].Top - APlots[AUpper].Bottom;
  var LUpper := EnsureRange(AY - LGap / 2 - APlots[AUpper].Top, AMinHeight, LBoth - AMinHeight);
  var LWeight := Result[AUpper] + Result[AUpper + 1];
  Result[AUpper] := LWeight * LUpper / LBoth;
  Result[AUpper + 1] := LWeight - Result[AUpper];
end;

end.
