/// <summary>sankey 트레이스 — 흐름도. X=source, Y=target, U=value(링크), Headers=노드 라벨.
/// 노드를 컬럼으로 레벨링하고 값 비례 높이 사각형 + 베지어 리본. 'sankey' 자가 등록.</summary>
unit Vcl.Chart.Traces.Sankey;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>sankey 트레이스 렌더러 구현.</summary>
  TChartSankeyRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>X→Y 링크를 U 값 비례 폭의 흐름으로 그리고 Headers 를 노드 라벨로 쓴다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

const
  CP_NODE_W = 14;       // 노드 사각형 폭(px)
  CP_NODE_GAP = 8;      // 같은 컬럼 노드 사이 간격(px) — 자리가 모자라면 줄인다
  CP_NODE_MIN = 2;      // 흐름이 작은 노드도 보이게 하는 최소 크기(px)

// 한 컬럼이 ARoom 픽셀에 들어가는 가장 큰 스케일. 최소 크기로 그리는 노드의 몫을 먼저 뺀다.
// 흐름이 없는 컬럼은 스케일을 제한하지 않으므로 Infinity.
function ColumnScale(const AFlows: TArray<Double>; ARoom, AMinExtent: Double): Double;
begin
  Result := Infinity;
  while True do
  begin
    var LFlow: Double := 0;
    var LRoom := ARoom;
    for var I := 0 to High(AFlows) do
    begin
      if (AFlows[I] <= 0) or (AFlows[I] * Result < AMinExtent) then
      begin
        LRoom := LRoom - AMinExtent;
      end
      else
      begin
        LFlow := LFlow + AFlows[I];
      end;
    end;

    if LFlow <= 0 then
    begin
      Exit;
    end;

    var LScale := Max(0, LRoom / LFlow);
    if LScale >= Result then
    begin
      Exit;
    end;

    Result := LScale;
  end;
end;

{$REGION 'TChartSankeyRenderer'}
procedure TChartSankeyRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LRawLinks := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.U)));
  if LRawLinks = 0 then
  begin
    Exit;
  end;

  // 쓸 수 있는 링크만 추린다 — 끝점이 노드 번호가 아니거나(NaN·음수·상한 밖) 값이 음수·NaN·무한이면 버린다.
  // 주의: 번호는 JSON 에서 오므로 거대한 번호 하나가 노드 배열을 그만큼 키우지 않게 상한을 둔다.
  var LSrc: TArray<Integer>;
  var LTgt: TArray<Integer>;
  var LVal: TArray<Double>;
  SetLength(LSrc, LRawLinks);
  SetLength(LTgt, LRawLinks);
  SetLength(LVal, LRawLinks);
  var LLinks := 0;
  var LNodeCount := Length(ATrace.Headers);
  for var L := 0 to LRawLinks - 1 do
  begin
    var LS := CPIndexOf(ATrace.X[L]);
    var LT := CPIndexOf(ATrace.Y[L]);
    var LV := ATrace.U[L];
    if (LS < 0) or (LT < 0) or (LS >= CP_MAX_INDEX_COUNT) or (LT >= CP_MAX_INDEX_COUNT)
      or not (CPIsFinite(LV) and (LV >= 0)) then
    begin
      Continue;
    end;

    LSrc[LLinks] := LS;
    LTgt[LLinks] := LT;
    LVal[LLinks] := LV;
    Inc(LLinks);
    LNodeCount := Max(LNodeCount, Max(LS, LT) + 1);
  end;

  if (LLinks = 0) or (LNodeCount = 0) then
  begin
    Exit;
  end;

  // 컬럼 레벨링 — col[target] = max(col[source]+1), 위상 정렬 순서로 한 번에 (노드 + 링크).
  // 고리에 든 노드는 들어오는 링크가 끝내 0 이 되지 않아 그때까지 받은 컬럼에 머문다. 자기 고리는 무시한다.
  var LCol: TArray<Integer> := nil;
  SetLength(LCol, LNodeCount);
  begin
    var LInDeg: TArray<Integer>;
    var LOutStart: TArray<Integer>;
    SetLength(LInDeg, LNodeCount);
    SetLength(LOutStart, LNodeCount + 1);
    for var L := 0 to LLinks - 1 do
    begin
      if LSrc[L] <> LTgt[L] then
      begin
        Inc(LInDeg[LTgt[L]]);
        Inc(LOutStart[LSrc[L] + 1]);
      end;
    end;

    for var N := 1 to LNodeCount do
    begin
      LOutStart[N] := LOutStart[N] + LOutStart[N - 1];
    end;

    var LOutLink: TArray<Integer>;
    var LFill := Copy(LOutStart);
    SetLength(LOutLink, LOutStart[LNodeCount]);
    for var L := 0 to LLinks - 1 do
    begin
      if LSrc[L] <> LTgt[L] then
      begin
        LOutLink[LFill[LSrc[L]]] := L;
        Inc(LFill[LSrc[L]]);
      end;
    end;

    var LQueue: TArray<Integer>;
    SetLength(LQueue, LNodeCount);
    var LTail := 0;
    for var N := 0 to LNodeCount - 1 do
    begin
      if LInDeg[N] = 0 then
      begin
        LQueue[LTail] := N;
        Inc(LTail);
      end;
    end;

    var LHead := 0;
    while LHead < LTail do
    begin
      var LS := LQueue[LHead];
      Inc(LHead);
      for var K := LOutStart[LS] to LOutStart[LS + 1] - 1 do
      begin
        var LT := LTgt[LOutLink[K]];
        LCol[LT] := Max(LCol[LT], LCol[LS] + 1);
        Dec(LInDeg[LT]);
        if LInDeg[LT] = 0 then
        begin
          LQueue[LTail] := LT;
          Inc(LTail);
        end;
      end;
    end;
  end;

  var LMaxCol := 0;
  for var N := 0 to LNodeCount - 1 do
  begin
    LMaxCol := Max(LMaxCol, LCol[N]);
  end;

  // 노드 흐름량 = max(out, in)
  var LOut: TArray<Double> := nil;
  var LIn: TArray<Double> := nil;
  SetLength(LOut, LNodeCount);
  SetLength(LIn, LNodeCount);
  for var L := 0 to LLinks - 1 do
  begin
    LOut[LSrc[L]] := LOut[LSrc[L]] + LVal[L];
    LIn[LTgt[L]] := LIn[LTgt[L]] + LVal[L];
  end;

  var LFlow: TArray<Double> := nil;
  SetLength(LFlow, LNodeCount);
  for var N := 0 to LNodeCount - 1 do
  begin
    LFlow[N] := Max(LOut[N], LIn[N]);
  end;

  // 방향 — flow(흐름축)=컬럼 진행, cross(교차축)=노드 스택.
  var LPlot := ACtx.PlotRect;
  var LVert := ATrace.Orientation = cpoVertical;
  var LFlowLen: Single;
  var LCrossLen: Single;
  var LFlowStart: Single;
  var LCrossStart: Single;
  if LVert then
  begin
    LFlowLen := LPlot.Height;
    LCrossLen := LPlot.Width;
    LFlowStart := LPlot.Top;
    LCrossStart := LPlot.Left;
  end
  else
  begin
    LFlowLen := LPlot.Width;
    LCrossLen := LPlot.Height;
    LFlowStart := LPlot.Left;
    LCrossStart := LPlot.Top;
  end;

  // 컬럼별 노드 흐름 → 모든 컬럼이 교차축 안에 들어가는 픽셀 스케일
  var LColumns: TArray<TArray<Double>> := nil;
  SetLength(LColumns, LMaxCol + 1);
  for var N := 0 to LNodeCount - 1 do
  begin
    LColumns[LCol[N]] := LColumns[LCol[N]] + [LFlow[N]];
  end;

  var LMostNodes := 0;
  for var LColumn in LColumns do
  begin
    LMostNodes := Max(LMostNodes, Length(LColumn));
  end;

  // 간격은 노드가 가장 많은 컬럼에서도 교차축의 절반을 넘지 않는다.
  var LGap: Single := Min(CP_NODE_GAP, LCrossLen * 0.5 / (LMostNodes + 1));
  var LMinExtent: Single := Min(CP_NODE_MIN, LCrossLen * 0.25 / LMostNodes);
  var LScale: Double := Infinity;
  for var LColumn in LColumns do
  begin
    LScale := Min(LScale, ColumnScale(LColumn, LCrossLen - LGap * (Length(LColumn) + 1), LMinExtent));
  end;

  // 흐름이 하나도 없거나(Infinity) plot 이 극소면 그릴 것이 없다.
  if IsInfinite(LScale) or (LScale <= 0) then
  begin
    Exit;
  end;

  // 노드 위치 — Flow(흐름축 시작)·Cross(교차축 시작)·Extent(흐름값 px)
  var LNodeFlow: TArray<Single> := nil;
  var LNodeCross: TArray<Single> := nil;
  var LNodeExtent: TArray<Single> := nil;
  SetLength(LNodeFlow, LNodeCount);
  SetLength(LNodeCross, LNodeCount);
  SetLength(LNodeExtent, LNodeCount);

  var LColPen: TArray<Single> := nil;
  SetLength(LColPen, LMaxCol + 1);
  for var Cc := 0 to LMaxCol do
  begin
    LColPen[Cc] := LCrossStart + LGap;
  end;

  for var N := 0 to LNodeCount - 1 do
  begin
    var LFpos := LFlowStart;
    if LMaxCol > 0 then
    begin
      LFpos := LFlowStart + (LFlowLen - CP_NODE_W) * LCol[N] / LMaxCol;
    end;

    LNodeFlow[N] := LFpos;
    LNodeExtent[N] := Max(LMinExtent, LFlow[N] * LScale);
    LNodeCross[N] := LColPen[LCol[N]];
    LColPen[LCol[N]] := LColPen[LCol[N]] + LNodeExtent[N] + LGap;
  end;

  // 링크 리본 (노드 뒤에 먼저)
  var LSrcOff: TArray<Single> := nil;
  var LTgtOff: TArray<Single> := nil;
  SetLength(LSrcOff, LNodeCount);
  SetLength(LTgtOff, LNodeCount);
  for var L := 0 to LLinks - 1 do
  begin
    var LS := LSrc[L];
    var LT := LTgt[L];
    var LThick := LVal[L] * LScale;
    var LF0 := LNodeFlow[LS] + CP_NODE_W;   // 소스 far edge(흐름축)
    var LF1 := LNodeFlow[LT];                // 타겟 near edge
    var LC0 := LNodeCross[LS] + LSrcOff[LS];
    var LC1 := LNodeCross[LT] + LTgtOff[LT];
    LSrcOff[LS] := LSrcOff[LS] + LThick;
    LTgtOff[LT] := LTgtOff[LT] + LThick;

    var LFm := (LF0 + LF1) * 0.5;
    var LRibbon := SCArgb($60000000 or (CPColorwayAt(LS).Value and $FFFFFF));
    ACanvas.BeginPath;
    if LVert then
    begin
      // flow=Y, cross=X. 두께는 X 방향.
      ACanvas.MoveTo(LC0, LF0);
      ACanvas.BezierTo(LC0, LFm, LC1, LFm, LC1, LF1);
      ACanvas.LineTo(LC1 + LThick, LF1);
      ACanvas.BezierTo(LC1 + LThick, LFm, LC0 + LThick, LFm, LC0 + LThick, LF0);
    end
    else
    begin
      // flow=X, cross=Y. 두께는 Y 방향.
      ACanvas.MoveTo(LF0, LC0);
      ACanvas.BezierTo(LFm, LC0, LFm, LC1, LF1, LC1);
      ACanvas.LineTo(LF1, LC1 + LThick);
      ACanvas.BezierTo(LFm, LC1 + LThick, LFm, LC0 + LThick, LF0, LC0 + LThick);
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LRibbon);
  end;

  // 노드 사각형 (위에)
  for var N := 0 to LNodeCount - 1 do
  begin
    var LRect: TRectF;
    if LVert then
    begin
      LRect := TRectF.Create(LNodeCross[N], LNodeFlow[N], LNodeCross[N] + LNodeExtent[N], LNodeFlow[N] + CP_NODE_W);
    end
    else
    begin
      LRect := TRectF.Create(LNodeFlow[N], LNodeCross[N], LNodeFlow[N] + CP_NODE_W, LNodeCross[N] + LNodeExtent[N]);
    end;

    ACanvas.FillRect(LRect, CPColorwayAt(N));
  end;

  // 노드 라벨 — 가로: 노드 우측(마지막 컬럼 좌측). 세로: 노드 아래(마지막 컬럼 위).
  ACanvas.SetFont(ACtx.FontName, 11);
  for var N := 0 to LNodeCount - 1 do
  begin
    if N >= Length(ATrace.Headers) then
    begin
      Continue;
    end;

    var LLbl := ATrace.Headers[N];
    if LLbl = '' then
    begin
      Continue;
    end;

    var LLast := LCol[N] = LMaxCol;
    if LVert then
    begin
      var LLx := LNodeCross[N] + LNodeExtent[N] * 0.5;
      if LLast then
      begin
        ACanvas.DrawText(LLbl, LLx, LNodeFlow[N] - 16, ACtx.LabelColor, ctaCenter);
      end
      else
      begin
        ACanvas.DrawText(LLbl, LLx, LNodeFlow[N] + CP_NODE_W + 3, ACtx.LabelColor, ctaCenter);
      end;
    end
    else
    begin
      var LLy := LNodeCross[N] + LNodeExtent[N] * 0.5 - 7;
      if LLast then
      begin
        ACanvas.DrawText(LLbl, LNodeFlow[N] - 4, LLy, ACtx.LabelColor, ctaRight);
      end
      else
      begin
        ACanvas.DrawText(LLbl, LNodeFlow[N] + CP_NODE_W + 4, LLy, ACtx.LabelColor, ctaLeft);
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('sankey', TChartSankeyRenderer.Create, [cptNonCartesian]);

end.
