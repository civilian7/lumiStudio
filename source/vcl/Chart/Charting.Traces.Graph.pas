/// <summary>graph 트레이스 렌더러 — 노드-링크 네트워크(force-directed).
/// 입력: X[e]=엣지 시작 노드, Y[e]=엣지 끝 노드, Headers[i]=노드 라벨(노드 수=Headers 길이).
/// Fruchterman–Reingold 근사(반발+스프링+냉각)를 결정적 초기배치로 렌더 시 수렴시킨다.
/// 'graph' 자가 등록.</summary>
unit Charting.Traces.Graph;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>graph 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartGraphRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Fruchterman-Reingold 근사로 노드를 배치(렌더 시 수렴)한 뒤 엣지와 노드를 그린다.</summary>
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
  GRAPH_ITERS = 250;                   // 시뮬레이션 반복
  GRAPH_EDGE: TChartColor = (Value: $FFC4C4C4);    // 엣지 색

{$REGION 'TChartGraphRenderer'}
procedure TChartGraphRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LNodes := Length(ATrace.Headers);
  var LE := Min(Length(ATrace.X), Length(ATrace.Y));

  // 라벨이 없으면 엣지 인덱스로 노드 수 추론. 상한 밖 번호는 노드를 늘리지 않는다(그 엣지는 아래에서 버려진다).
  if LNodes = 0 then
  begin
    for var E := 0 to LE - 1 do
    begin
      var LHi := Max(IndexFromValue(ATrace.X[E]), IndexFromValue(ATrace.Y[E]));
      if LHi < MAX_INDEX_COUNT then
      begin
        LNodes := Max(LNodes, LHi + 1);
      end;
    end;
  end;

  if LNodes < 1 then
  begin
    Exit;
  end;

  var LPX: TArray<Double>;
  var LPY: TArray<Double>;

  // 레이아웃 캐시 — 이미 계산된 정규화 좌표가 있으면 재사용(매 렌더/hover 재시뮬 방지).
  if (Length(ATrace.GraphLayoutX) = LNodes) and (Length(ATrace.GraphLayoutY) = LNodes) then
  begin
    LPX := ATrace.GraphLayoutX;
    LPY := ATrace.GraphLayoutY;
  end
  else
  begin
    var LDX: TArray<Double>;
    var LDY: TArray<Double>;
    SetLength(LPX, LNodes);
    SetLength(LPY, LNodes);
    SetLength(LDX, LNodes);
    SetLength(LDY, LNodes);

    // 결정적 의사난수 초기 배치(대칭 회피 → force 시뮬레이션이 클러스터를 형성)
    for var I := 0 to LNodes - 1 do
    begin
      LPX[I] := 0.15 + 0.70 * Abs(Frac(Sin((I + 1) * 12.9898) * 43758.5453));
      LPY[I] := 0.15 + 0.70 * Abs(Frac(Sin((I + 1) * 78.2330) * 12345.6789));
    end;

    var LK := Sqrt(1.0 / LNodes);   // 이상 간격
    // 반발이 O(N²)/반복 이므로 대형 그래프는 반복수를 줄여 총 연산량을 제한(캐시로 1회만 실행).
    var LIters := Max(40, Min(GRAPH_ITERS, 25000 div LNodes));

    for var LIter := 0 to LIters - 1 do
    begin
      for var I := 0 to LNodes - 1 do
      begin
        LDX[I] := 0;
        LDY[I] := 0;
      end;

      // 반발(모든 노드 쌍)
      for var I := 0 to LNodes - 1 do
      begin
        for var J := 0 to LNodes - 1 do
        begin
          if I = J then
          begin
            Continue;
          end;

          var LddX := LPX[I] - LPX[J];
          var LddY := LPY[I] - LPY[J];
          var LDist := Sqrt(LddX * LddX + LddY * LddY);
          if LDist < 1E-4 then
          begin
            LDist := 1E-4;
          end;

          var LForce := LK * LK / LDist;
          LDX[I] := LDX[I] + LddX / LDist * LForce;
          LDY[I] := LDY[I] + LddY / LDist * LForce;
        end;
      end;

      // 인력(엣지 스프링)
      for var E := 0 to LE - 1 do
      begin
        var LA := IndexFromValue(ATrace.X[E]);
        var LB := IndexFromValue(ATrace.Y[E]);
        if (LA < 0) or (LB < 0) or (LA >= LNodes) or (LB >= LNodes) or (LA = LB) then
        begin
          Continue;
        end;

        var LddX := LPX[LA] - LPX[LB];
        var LddY := LPY[LA] - LPY[LB];
        var LDist := Sqrt(LddX * LddX + LddY * LddY) + 1E-6;
        var LForce := LDist * LDist / LK;
        LDX[LA] := LDX[LA] - LddX / LDist * LForce;
        LDY[LA] := LDY[LA] - LddY / LDist * LForce;
        LDX[LB] := LDX[LB] + LddX / LDist * LForce;
        LDY[LB] := LDY[LB] + LddY / LDist * LForce;
      end;

      // 냉각 적용(경계 클램프 없음 — 벽에 밀려 링이 되는 것 방지, 최종 바운딩박스로 정규화)
      var LTemp := 0.1 * (1 - LIter / LIters);
      for var I := 0 to LNodes - 1 do
      begin
        var LDLen := Sqrt(LDX[I] * LDX[I] + LDY[I] * LDY[I]) + 1E-9;
        var LStep := Min(LDLen, LTemp);
        LPX[I] := LPX[I] + LDX[I] / LDLen * LStep;
        LPY[I] := LPY[I] + LDY[I] / LDLen * LStep;
      end;
    end;

    // 캐시에 저장 — 이후 렌더는 시뮬레이션 없이 즉시.
    ATrace.GraphLayoutX := LPX;
    ATrace.GraphLayoutY := LPY;
  end;

  // 바운딩 박스 → plot 매핑
  var LMinX := LPX[0];
  var LMaxX := LPX[0];
  var LMinY := LPY[0];
  var LMaxY := LPY[0];
  for var I := 1 to LNodes - 1 do
  begin
    LMinX := Min(LMinX, LPX[I]);
    LMaxX := Max(LMaxX, LPX[I]);
    LMinY := Min(LMinY, LPY[I]);
    LMaxY := Max(LMaxY, LPY[I]);
  end;

  if LMaxX - LMinX < 1E-6 then
  begin
    LMaxX := LMinX + 1;
  end;

  if LMaxY - LMinY < 1E-6 then
  begin
    LMaxY := LMinY + 1;
  end;

  var LPlot := ACtx.PlotRect;
  var LLeft := LPlot.Left + 40;
  var LRight := LPlot.Right - 40;
  var LTop := LPlot.Top + 30;
  var LBottom := LPlot.Bottom - 30;

  var LSX: TArray<Double>;
  var LSY: TArray<Double>;
  SetLength(LSX, LNodes);
  SetLength(LSY, LNodes);
  for var I := 0 to LNodes - 1 do
  begin
    LSX[I] := LLeft + (LPX[I] - LMinX) / (LMaxX - LMinX) * (LRight - LLeft);
    LSY[I] := LTop + (LPY[I] - LMinY) / (LMaxY - LMinY) * (LBottom - LTop);
  end;

  // 엣지
  for var E := 0 to LE - 1 do
  begin
    var LA := IndexFromValue(ATrace.X[E]);
    var LB := IndexFromValue(ATrace.Y[E]);
    if (LA < 0) or (LB < 0) or (LA >= LNodes) or (LB >= LNodes) then
    begin
      Continue;
    end;

    ACanvas.DrawLine(LSX[LA], LSY[LA], LSX[LB], LSY[LB], GRAPH_EDGE, 1.2);
  end;

  // 노드 + 라벨. 라벨은 노드가 적을 때만(밀집 그래프는 겹침 → ECharts graph label 기본 off 와 동일).
  // 대형 그래프는 노드 크기를 줄여 겹침을 완화.
  var LNodeR: Single := 7;
  if LNodes > 120 then
  begin
    LNodeR := 4;
  end
  else
  if LNodes > 40 then
  begin
    LNodeR := 5.5;
  end;

  var LShowLabels := (Length(ATrace.Headers) > 0) and (LNodes <= 40);
  if LShowLabels then
  begin
    ACanvas.SetFont(ACtx.FontName, 9);
  end;

  for var I := 0 to LNodes - 1 do
  begin
    ACanvas.FillCircle(LSX[I], LSY[I], LNodeR, ColorwayAt(I));
    if LShowLabels and (I < Length(ATrace.Headers)) then
    begin
      ACanvas.DrawText(ATrace.Headers[I], LSX[I] + LNodeR + 3, LSY[I] - 7, ACtx.LabelColor, ctaLeft);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('graph', TChartGraphRenderer.Create, [cptNonCartesian]);

end.
