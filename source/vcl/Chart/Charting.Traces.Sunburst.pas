/// <summary>sunburst 트레이스 — 값(Y) 비례 링 세그먼트(단일 레벨, 도넛형).
/// plot 중심, 안쪽 구멍 비움. colorway 순환. 'sunburst' 자가 등록.</summary>
unit Charting.Traces.Sunburst;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>sunburst 트레이스 렌더러 구현.</summary>
  TChartSunburstRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X 가 있으면 계층 링을, 없으면 Y 비례 단일 레벨 링 세그먼트를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartSunburstRenderer'}
// 배경색 명도에 따라 가독 텍스트 색.
// 세그먼트 중앙(중간 반지름·중간 각)에 수평 라벨. 호가 작으면 호출측에서 생략.
procedure DrawArcLabel(const ACanvas: TCanvasBase; const ACtx: TChartRenderContext;
  ACx, ACy, AMidR: Single; AMidAngle: Double; const AText: string; ABgColor: TChartColor);
begin
  if AText = '' then
  begin
    Exit;
  end;

  ACanvas.SetFont(ACtx.FontName, 11);
  var LSz := ACanvas.MeasureText(AText);
  var LPx := ACx + Cos(AMidAngle) * AMidR;
  var LPy := ACy + Sin(AMidAngle) * AMidR;
  ACanvas.DrawText(AText, LPx, LPy - LSz.cy * 0.5, CPContrastText(ABgColor), ctaCenter);
end;
// 계층 sunburst — X=부모인덱스(-1=루트), Y=값. 중첩 링(depth 별)으로 렌더.
// NaN·범위 밖·자기 자신을 가리키는 부모는 루트로 보고, 고리에 든 노드는 어느 루트에서도 닿지 않아 그리지 않는다.
procedure RenderHierarchy(const ATrace: TChartTrace; const ACtx: TChartRenderContext; const ACanvas: TCanvasBase);
begin
  var LN := Length(ATrace.X);
  var LVal := ATrace.Y;
  var LParents := CPParentIndices(ATrace.X);
  var LChildren := CPChildLists(LParents);
  var LOrder := CPTreeOrder(LParents, LChildren);

  // 깊이 — 위→아래 순서라 부모가 먼저 정해져 있다.
  var LDepth: TArray<Integer>;
  SetLength(LDepth, LN);
  var LMaxDepth := 0;
  for var LNode in LOrder do
  begin
    if LParents[LNode] >= 0 then
    begin
      LDepth[LNode] := LDepth[LParents[LNode]] + 1;
      LMaxDepth := Max(LMaxDepth, LDepth[LNode]);
    end;
  end;

  // 서브트리 값 = 자기 값(양의 유한수만) + 자식 합. 음수를 받으면 형제의 호를 거꾸로 덮는다.
  var LSub: TArray<Double>;
  SetLength(LSub, LN);
  for var I := 0 to LN - 1 do
  begin
    if (I < Length(LVal)) and CPIsFinite(LVal[I]) and (LVal[I] > 0) then
    begin
      LSub[I] := LVal[I];
    end;
  end;

  for var K := High(LOrder) downto 0 do
  begin
    var LP := LParents[LOrder[K]];
    if LP >= 0 then
    begin
      LSub[LP] := LSub[LP] + LSub[LOrder[K]];
    end;
  end;

  // 루트 총합
  var LRootTotal := 0.0;
  for var LNode in LOrder do
  begin
    if LParents[LNode] < 0 then
    begin
      LRootTotal := LRootTotal + LSub[LNode];
    end;
  end;

  if LRootTotal <= 0 then
  begin
    Exit;
  end;

  // 각도 범위 배정: 루트들은 한 바퀴를, 자식은 부모 범위를 값 비례로 앞 형제부터 나눠 갖는다.
  var LStart: TArray<Double>;
  var LEnd: TArray<Double>;
  SetLength(LStart, LN);
  SetLength(LEnd, LN);
  var LRootStart: Double := -Pi / 2;
  var LRootEnd: Double := -Pi / 2 + 2 * Pi;
  var LRootAcc := 0.0;
  for var LNode in LOrder do
  begin
    if LParents[LNode] >= 0 then
    begin
      Break;   // 루트들은 순서의 맨 앞에 모여 있다
    end;

    LStart[LNode] := LRootStart + (LRootAcc / LRootTotal) * (LRootEnd - LRootStart);
    LEnd[LNode] := LStart[LNode] + (LSub[LNode] / LRootTotal) * (LRootEnd - LRootStart);
    LRootAcc := LRootAcc + LSub[LNode];
  end;

  for var LNode in LOrder do
  begin
    var LPVal := LSub[LNode];
    if LPVal <= 0 then
    begin
      LPVal := 1;
    end;

    var LSpan := LEnd[LNode] - LStart[LNode];
    var LAcc := 0.0;
    for var LKid in LChildren[LNode] do
    begin
      LStart[LKid] := LStart[LNode] + (LAcc / LPVal) * LSpan;
      LEnd[LKid] := LStart[LKid] + (LSub[LKid] / LPVal) * LSpan;
      LAcc := LAcc + LSub[LKid];
    end;
  end;

  // 렌더 — depth 별 링
  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LRmax := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.92;
  var LRings := LMaxDepth + 1;
  var LRingW := LRmax / LRings;

  for var I := 0 to LN - 1 do
  begin
    if LEnd[I] <= LStart[I] + 1e-6 then
    begin
      Continue;
    end;

    var LRin := LDepth[I] * LRingW;
    var LRout := (LDepth[I] + 1) * LRingW;

    // 링 세그먼트 — 바깥 호 정방향 + 안쪽 호 역방향 (PathArc = 진짜 곡선)
    ACanvas.BeginPath;
    ACanvas.PathArc(LCx, LCy, LRout, LStart[I], LEnd[I] - LStart[I]);
    ACanvas.PathArc(LCx, LCy, LRin, LEnd[I], LStart[I] - LEnd[I]);
    ACanvas.ClosePath;
    var LSegCol := CPColorwayAt(I);
    ACanvas.FillPath(LSegCol);
    ACanvas.StrokePath(SCArgb($FFFFFFFF), 1);

    // 세그먼트 라벨 — 호가 충분히 크고 링 폭이 넉넉할 때만.
    if I < Length(ATrace.Headers) then
    begin
      var LMidR := (LRin + LRout) * 0.5;
      var LMidA := (LStart[I] + LEnd[I]) * 0.5;
      var LArc := (LEnd[I] - LStart[I]) * LMidR;
      if (LArc > 22) and (LRingW > 14) then
      begin
        DrawArcLabel(ACanvas, ACtx, LCx, LCy, LMidR, LMidA, ATrace.Headers[I], LSegCol);
      end;
    end;
  end;
end;

procedure TChartSunburstRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  // X(부모인덱스) 가 있으면 계층 렌더
  if Length(ATrace.X) > 0 then
  begin
    RenderHierarchy(ATrace, ACtx, ACanvas);
    Exit;
  end;

  var LN := Length(ATrace.Y);
  if LN = 0 then
  begin
    Exit;
  end;

  var LTotal: Double := 0;
  for var LV in ATrace.Y do
  begin
    if CPIsFinite(LV) and (LV > 0) then
    begin
      LTotal := LTotal + LV;
    end;
  end;

  if LTotal <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LRout := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.9;
  var LRin := LRout * 0.4;

  var LAngle := -Pi / 2;
  for var I := 0 to LN - 1 do
  begin
    if not (CPIsFinite(ATrace.Y[I]) and (ATrace.Y[I] > 0)) then
    begin
      Continue;
    end;

    var LSweep := (ATrace.Y[I] / LTotal) * 2 * Pi;

    // 링 세그먼트 — 바깥 호 정방향 + 안쪽 호 역방향 (PathArc = 진짜 곡선)
    ACanvas.BeginPath;
    ACanvas.PathArc(LCx, LCy, LRout, LAngle, LSweep);
    ACanvas.PathArc(LCx, LCy, LRin, LAngle + LSweep, -LSweep);
    ACanvas.ClosePath;
    var LSegCol := CPColorwayAt(I);
    ACanvas.FillPath(LSegCol);

    // 세그먼트 라벨 — 호가 충분히 클 때만.
    if I < Length(ATrace.Headers) then
    begin
      var LMidR := (LRin + LRout) * 0.5;
      var LMidA := LAngle + LSweep * 0.5;
      if LSweep * LMidR > 22 then
      begin
        DrawArcLabel(ACanvas, ACtx, LCx, LCy, LMidR, LMidA, ATrace.Headers[I], LSegCol);
      end;
    end;

    LAngle := LAngle + LSweep;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('sunburst', TChartSunburstRenderer.Create, [cptNonCartesian]);

end.
