/// <summary>themeriver 트레이스 렌더러 — 스트림그래프(중심 정렬 누적 영역).
/// 입력: X[j]=시점, Z[i][j]=시리즈 i 의 시점 j 값, Headers[i]=시리즈 이름.
/// 각 시점 총합의 절반을 baseline 으로 중심 정렬. 'themeriver' 자가 등록.</summary>
unit Charting.Traces.ThemeRiver;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>테마 리버(누적 띠) 트레이스 렌더러.</summary>
  TChartThemeRiverRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>시리즈 값을 쌓아 띠 모양으로 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartThemeRiverRenderer'}
// Z[i][j] 안전 접근
function ZAt(const ATrace: TChartTrace; ASeries, AIndex: Integer): Double;
begin
  if (ASeries < Length(ATrace.Z)) and (AIndex < Length(ATrace.Z[ASeries])) then
  begin
    Result := ATrace.Z[ASeries][AIndex];
    if IsNan(Result) then
    begin
      Result := 0;
    end;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TChartThemeRiverRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LS := Length(ATrace.Z);      // 시리즈 수
  var LM := Length(ATrace.X);      // 시점 수
  if (LS = 0) or (LM < 2) then
  begin
    Exit;
  end;

  // 시점별 총합 + 최대 총합
  var LTotals: TArray<Double>;
  SetLength(LTotals, LM);
  var LMaxTotal: Double := 0;
  for var J := 0 to LM - 1 do
  begin
    var LSum: Double := 0;
    for var I := 0 to LS - 1 do
    begin
      LSum := LSum + ZAt(ATrace, I, J);
    end;

    LTotals[J] := LSum;
    LMaxTotal := Max(LMaxTotal, LSum);
  end;

  if LMaxTotal <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LMidY := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LScale := (LPlot.Height * 0.9) / LMaxTotal;
  var LLeft := LPlot.Left + 12;
  var LRight := LPlot.Right - 96;   // 우측 라벨 여백
  if LRight <= LLeft then
  begin
    LRight := LPlot.Right - 12;
  end;

  // 시점 → x. X 가 모두 유한하고 범위가 있으면 값 비례, 아니면 순번으로 고르게 놓는다.
  var LXMin := Infinity;
  var LXMax := NegInfinity;
  var LXOk := True;
  for var J := 0 to LM - 1 do
  begin
    if not CPIsFinite(ATrace.X[J]) then
    begin
      LXOk := False;
      Break;
    end;

    LXMin := Min(LXMin, ATrace.X[J]);
    LXMax := Max(LXMax, ATrace.X[J]);
  end;

  LXOk := LXOk and (LXMax > LXMin);

  var LPxs: TArray<Double>;
  SetLength(LPxs, LM);
  for var J := 0 to LM - 1 do
  begin
    if LXOk then
    begin
      LPxs[J] := LLeft + (ATrace.X[J] - LXMin) / (LXMax - LXMin) * (LRight - LLeft);
    end
    else
    begin
      LPxs[J] := LLeft + J / (LM - 1) * (LRight - LLeft);
    end;
  end;

  // baseline: 각 시점 -총합/2 에서 시작해 시리즈를 위로 쌓는다
  var LBottom: TArray<Double>;
  SetLength(LBottom, LM);
  for var J := 0 to LM - 1 do
  begin
    LBottom[J] := -LTotals[J] * 0.5;
  end;

  var LHasLabels := Length(ATrace.Headers) > 0;
  ACanvas.SetFont(ACtx.FontName, 9);

  for var I := 0 to LS - 1 do
  begin
    var LColor := CPColorwayAt(I);

    ACanvas.BeginPath;
    // 상단 경계(정방향)
    for var J := 0 to LM - 1 do
    begin
      var LTopVal := LBottom[J] + ZAt(ATrace, I, J);
      var LPy := LMidY - LTopVal * LScale;
      if J = 0 then
      begin
        ACanvas.MoveTo(LPxs[J], LPy);
      end
      else
      begin
        ACanvas.LineTo(LPxs[J], LPy);
      end;
    end;

    // 하단 경계(역방향)
    for var J := LM - 1 downto 0 do
    begin
      ACanvas.LineTo(LPxs[J], LMidY - LBottom[J] * LScale);
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LColor);

    // 마지막 시점 밴드 중앙에 라벨
    if LHasLabels and (I < Length(ATrace.Headers)) then
    begin
      var LMidVal := LBottom[LM - 1] + ZAt(ATrace, I, LM - 1) * 0.5;
      ACanvas.DrawText(ATrace.Headers[I], LRight + 6, LMidY - LMidVal * LScale - 7,
        ACtx.LabelColor, ctaLeft);
    end;

    // 다음 시리즈를 위해 baseline 상승
    for var J := 0 to LM - 1 do
    begin
      LBottom[J] := LBottom[J] + ZAt(ATrace, I, J);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('themeriver', TChartThemeRiverRenderer.Create, [cptNonCartesian]);

end.
