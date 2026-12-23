/// <summary>tree 트레이스 렌더러 — 노드-링크 계층도(좌→우 레이어드).
/// 입력: X[i]=부모 노드 인덱스(-1=루트), Headers[i]=노드 라벨.
/// x 는 깊이, y 는 리프 순서 기반(부모는 자식 중앙). 엣지는 베지어. 'tree' 자가 등록.</summary>
unit Vcl.Chart.Traces.Tree;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>트리(부모 배열 기반 노드·간선) 트레이스 렌더러.</summary>
  TChartTreeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>부모 배열로 노드 간선과 노드를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

const
  CP_TREE_EDGE: TChartColor = (Value: $FFB8B8B8);

{$REGION 'TChartTreeRenderer'}
procedure TChartTreeRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
var
  LN: Integer;
  LParents: TArray<Integer>;
  LChildren: TArray<TArray<Integer>>;
  LDepth: TArray<Integer>;
  LYPos: TArray<Double>;
  LNextLeaf: Double;

  // 자식 우선 DFS(후위)로 y 배치와 깊이를 함께 정한다: 리프는 순차, 내부 노드는 자식 평균.
  // 주의: 명시적 스택으로 돈다 — 재귀면 수만 단계 사슬에서 스택이 넘친다.
  procedure LayoutFrom(ARoot: Integer);
  var
    LStackNode: TArray<Integer>;
    LStackNext: TArray<Integer>;
    LTop: Integer;
  begin
    SetLength(LStackNode, 16);
    SetLength(LStackNext, 16);
    LTop := 0;
    LStackNode[0] := ARoot;
    LStackNext[0] := 0;
    LDepth[ARoot] := 0;
    while LTop >= 0 do
    begin
      var LNode := LStackNode[LTop];
      var LKids := LChildren[LNode];
      if LStackNext[LTop] < Length(LKids) then
      begin
        var LKid := LKids[LStackNext[LTop]];
        Inc(LStackNext[LTop]);
        LDepth[LKid] := LDepth[LNode] + 1;
        Inc(LTop);
        if LTop > High(LStackNode) then
        begin
          SetLength(LStackNode, Length(LStackNode) * 2);
          SetLength(LStackNext, Length(LStackNext) * 2);
        end;

        LStackNode[LTop] := LKid;
        LStackNext[LTop] := 0;
        Continue;
      end;

      if Length(LKids) = 0 then
      begin
        LYPos[LNode] := LNextLeaf;
        LNextLeaf := LNextLeaf + 1;
      end
      else
      begin
        var LSum: Double := 0;
        for var LC in LKids do
        begin
          LSum := LSum + LYPos[LC];
        end;

        LYPos[LNode] := LSum / Length(LKids);
      end;

      Dec(LTop);
    end;
  end;

begin
  LN := Length(ATrace.X);
  if LN = 0 then
  begin
    Exit;
  end;

  SetLength(LDepth, LN);
  SetLength(LYPos, LN);

  // NaN·무한·범위 밖·자기 자신을 가리키는 부모는 루트(-1)다.
  LParents := CPParentIndices(ATrace.X);
  LChildren := CPChildLists(LParents);

  // 루트부터 깊이·y 배치. 고리에 든 노드(어느 루트에서도 닿지 않음)는 깊이 0·y 0 으로 남는다.
  LNextLeaf := 0;
  for var I := 0 to LN - 1 do
  begin
    if (LParents[I] < 0) or (LParents[I] >= LN) then
    begin
      LayoutFrom(I);
    end;
  end;

  var LMaxDepth := 0;
  for var I := 0 to LN - 1 do
  begin
    LMaxDepth := Max(LMaxDepth, LDepth[I]);
  end;

  var LMaxY := LNextLeaf - 1;
  if LMaxY < 1 then
  begin
    LMaxY := 1;
  end;

  if LMaxDepth < 1 then
  begin
    LMaxDepth := 1;
  end;

  // 레이아웃 → 픽셀(라벨용 우측 여백 확보)
  var LPlot := ACtx.PlotRect;
  var LLeft := LPlot.Left + 40;
  var LRight := LPlot.Right - 120;
  var LTop := LPlot.Top + 24;
  var LBottom := LPlot.Bottom - 24;
  if LRight <= LLeft then
  begin
    LRight := LPlot.Right - 20;
  end;

  // 배치 방향 — depth(dn)·order(on) 정규화값을 방향에 맞게 픽셀 좌표로 매핑.
  var LLayout := UpperCase(ATrace.TreeLayout);
  var LRadial := SameText(ATrace.TreeLayout, 'radial');
  var LVert := (LLayout = 'TB') or (LLayout = 'BT');
  var LCx := (LLeft + LPlot.Right - 20) * 0.5;
  var LCy := (LTop + LBottom) * 0.5;
  var LRadR := Min(LPlot.Right - 20 - LLeft, LBottom - LTop) * 0.5;

  var LPx: TArray<Double>;
  var LPy: TArray<Double>;
  SetLength(LPx, LN);
  SetLength(LPy, LN);
  for var I := 0 to LN - 1 do
  begin
    var Ldn := LDepth[I] / LMaxDepth;   // 깊이 0..1
    var Lon := LYPos[I] / LMaxY;        // 형제 순서 0..1
    if LRadial then
    begin
      // 한 바퀴를 잎 수로 나눈다 — 양 끝을 0..1 로 잡으면 첫 잎과 마지막 잎이 같은 각도가 된다.
      var LA := LYPos[I] / Max(1, LNextLeaf) * 2 * Pi - Pi / 2;
      LPx[I] := LCx + Cos(LA) * Ldn * LRadR;
      LPy[I] := LCy + Sin(LA) * Ldn * LRadR;
    end
    else
    if LLayout = 'RL' then
    begin
      LPx[I] := (LPlot.Right - 20) - Ldn * ((LPlot.Right - 20) - LLeft);
      LPy[I] := LTop + Lon * (LBottom - LTop);
    end
    else
    if LLayout = 'TB' then
    begin
      LPx[I] := LLeft + Lon * ((LPlot.Right - 20) - LLeft);
      LPy[I] := LTop + Ldn * (LBottom - LTop);
    end
    else
    if LLayout = 'BT' then
    begin
      LPx[I] := LLeft + Lon * ((LPlot.Right - 20) - LLeft);
      LPy[I] := LBottom - Ldn * (LBottom - LTop);
    end
    else
    begin
      // LR(기본)
      LPx[I] := LLeft + Ldn * (LRight - LLeft);
      LPy[I] := LTop + Lon * (LBottom - LTop);
    end;
  end;

  // 엣지(부모→자식) 베지어 — 방향에 맞춘 제어점(수평/수직/방사).
  for var I := 0 to LN - 1 do
  begin
    var LP := LParents[I];
    if (LP < 0) or (LP >= LN) then
    begin
      Continue;
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(LPx[LP], LPy[LP]);
    if LRadial then
    begin
      ACanvas.LineTo(LPx[I], LPy[I]);
    end
    else
    if LVert then
    begin
      var LMidY := (LPy[LP] + LPy[I]) * 0.5;
      ACanvas.BezierTo(LPx[LP], LMidY, LPx[I], LMidY, LPx[I], LPy[I]);
    end
    else
    begin
      var LMidX := (LPx[LP] + LPx[I]) * 0.5;
      ACanvas.BezierTo(LMidX, LPy[LP], LMidX, LPy[I], LPx[I], LPy[I]);
    end;

    ACanvas.StrokePath(CP_TREE_EDGE, 1.5);
  end;

  // 노드 + 라벨
  ACanvas.SetFont(ACtx.FontName, 9);
  var LHasLabels := Length(ATrace.Headers) > 0;
  for var I := 0 to LN - 1 do
  begin
    var LColor := CPColorwayAt(LDepth[I]);
    ACanvas.FillCircle(LPx[I], LPy[I], 5, LColor);
    if LHasLabels and (I < Length(ATrace.Headers)) then
    begin
      // 라벨 위치 — RL 은 좌측, 세로는 아래, 그 외 우측.
      if LLayout = 'RL' then
      begin
        ACanvas.DrawText(ATrace.Headers[I], LPx[I] - 9 - ACanvas.MeasureText(ATrace.Headers[I]).Width, LPy[I] - 7, ACtx.LabelColor, ctaLeft);
      end
      else
      if LVert then
      begin
        ACanvas.DrawText(ATrace.Headers[I], LPx[I], LPy[I] + 6, ACtx.LabelColor, ctaCenter);
      end
      else
      begin
        ACanvas.DrawText(ATrace.Headers[I], LPx[I] + 9, LPy[I] - 7, ACtx.LabelColor, ctaLeft);
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('tree', TChartTreeRenderer.Create, [cptNonCartesian]);

end.
