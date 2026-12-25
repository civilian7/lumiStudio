/// <summary>
///   위아래로 나눈 영역 — 주식 차트의 가격과 거래량처럼 가로축을 함께 쓰는 plot 들.
///   영역마다 figure 하나와 제 값축(왼쪽·오른쪽)을 가진다. 높이는 비중으로 나누고, plot 의 좌우는 가장 넓은
///   축에 맞춘다.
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
  /// <summary>영역들의 배치와 렌더 — 상태 없음, 클래스 메서드.</summary>
  TChartPanes = class
  public
    /// <summary>영역들을 AArea 안에 위에서 아래로 그린다. 배경은 지우지 않는다.</summary>
    /// <param name="AWeights">plot 높이의 비중. 축과 틱의 자리는 들지 않는다. 모자라거나 0 이하이면 1.</param>
    /// <param name="AGap">
    ///   위아래 plot 사이의 거리(px). 음수(기본)이면 영역마다 제 여백을 그대로 둔다 — 값축 끝의 이름이 서로 닿지 않는다.
    ///   0 이면 plot 이 맞붙어 테두리 하나를 함께 쓴다.
    /// </param>
    /// <returns>영역마다의 plot 과 범위.</returns>
    /// <remarks>가로축의 틱·이름·제목은 맨 아래 영역에만 그린다. 축이 상단(<c>Position=cpapTop</c>)이면 맨 위에만.
    ///   가로축의 범위는 호출자가 같게 정해 둔다.
    ///   <para>주의: AGap 을 주면 영역의 여백이 서로 겹친다. 값축의 맨 끝 이름이 이웃 영역의 것과 겹칠 수 있으니
    ///   값의 범위에 여유를 둔다.</para></remarks>
    class function Render(const AFigures: TArray<TChartFigure>; const AWeights: TArray<Single>;
      const ACanvas: TCanvasBase; const AArea: TRectF; AGap: Single = -1): TArray<TChartPlotInfo>;
    /// <summary>두 plot 의 경계에 있는 자리면 위쪽 영역의 번호, 아니면 -1.</summary>
    class function SplitterAt(const APlots: TArray<TRectF>; AX, AY: Single; ATolerance: Single = 3): Integer;
    /// <summary>AUpper 와 그 아래 영역의 경계를 AY 로 옮긴 비중. 다른 영역의 높이는 그대로다.</summary>
    /// <param name="AMinHeight">두 plot 이 지킬 최소 높이(px). 둘 다 들어가지 않으면 바꾸지 않는다.</param>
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
