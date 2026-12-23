/// <summary>treemap 트레이스 — 값(Y) 비례 면적 사각형 타일링(단일 레벨, 행 누적).
/// plot 영역을 채운다. 긴 변을 기준으로 행을 쌓아 종횡비를 완화. colorway 순환. 'treemap' 자가 등록.</summary>
unit Charting.Traces.Treemap;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>트리맵(면적 분할) 트레이스 렌더러.</summary>
  TChartTreemapRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>값에 비례한 면적으로 사각형을 분할해 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  System.Generics.Defaults,
  System.Generics.Collections,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

type
  TChartTile = record
    Value: Double;
    ColorIdx: Integer;
  end;

{$REGION 'TChartTreemapRenderer'}
// 배경색 명도에 따라 가독 텍스트 색(밝으면 진회색, 어두우면 흰색).
// 타일 중앙에 라벨(맞을 때만). ARect 는 이미 여백 반영된 셀 사각.
procedure DrawTileLabel(const ACanvas: TCanvasBase; const ACtx: TChartRenderContext;
  const ARect: TRectF; const AText: string; ABgColor: TChartColor; AFontSize: Single);
begin
  if (AText = '') or (AFontSize <= 0) then
  begin
    Exit;
  end;

  if (ARect.Width < 24) or (ARect.Height < 14 * AFontSize / 11) then
  begin
    Exit;
  end;

  ACanvas.SetFont(ACtx.FontName, AFontSize);
  var LSz := ACanvas.MeasureText(AText);
  if LSz.cx > ARect.Width - 4 then
  begin
    Exit;   // 안 맞으면 생략(잘린 라벨 방지)
  end;

  ACanvas.DrawText(AText, (ARect.Left + ARect.Right) * 0.5,
    (ARect.Top + ARect.Bottom) * 0.5 - LSz.cy * 0.5, ContrastText(ABgColor), ctaCenter);
end;
// 계층 treemap — X=부모인덱스, Y=값. 부모 사각을 자식 값 비례로 나누고(긴 변 방향) 잎만 칠한다.
// NaN·범위 밖·자기 자신을 가리키는 부모는 루트로 보고, 고리에 든 노드는 어느 루트에서도 닿지 않아 그리지 않는다.
procedure RenderTreemapHierarchy(const ATrace: TChartTrace; const ACtx: TChartRenderContext; const ACanvas: TCanvasBase);
type
  TChartTileJob = record
    Node: Integer;   // -1 = 가상 루트(루트들의 부모)
    Rect: TRectF;
  end;
begin
  var LN := Length(ATrace.X);
  var LParents := ParentIndices(ATrace.X);
  var LChildren := ChildLists(LParents);
  var LOrder := TreeOrder(LParents, LChildren);
  var LRoots: TArray<Integer>;
  SetLength(LRoots, LN);
  var LRootCount := 0;
  for var I := 0 to LN - 1 do
  begin
    if LParents[I] < 0 then
    begin
      LRoots[LRootCount] := I;
      Inc(LRootCount);
    end;
  end;

  SetLength(LRoots, LRootCount);

  // 서브트리 값 = 자기 값(양의 유한수만) + 자식 서브트리 합. 위→아래 순서를 거꾸로 돌면 자식이 먼저 온다.
  var LSub: TArray<Double>;
  SetLength(LSub, LN);
  for var I := 0 to LN - 1 do
  begin
    if (I < Length(ATrace.Y)) and IsFinite(ATrace.Y[I]) and (ATrace.Y[I] > 0) then
    begin
      LSub[I] := ATrace.Y[I];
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

  // 깊이 우선으로 배치한다. 주의: 명시적 스택으로 돈다 — 재귀면 수만 단계 사슬에서 스택이 넘친다.
  // 형제를 거꾸로 쌓아 꺼내는 순서(=그리는 순서)가 앞 형제부터가 되게 한다.
  var LStack: TArray<TChartTileJob>;
  SetLength(LStack, 16);
  LStack[0].Node := -1;
  LStack[0].Rect := ACtx.PlotRect;
  var LTop := 0;
  var LKidRects: TArray<TRectF>;
  while LTop >= 0 do
  begin
    var LJob := LStack[LTop];
    Dec(LTop);
    var LKids: TArray<Integer>;
    if LJob.Node < 0 then
    begin
      LKids := LRoots;
    end
    else
    begin
      LKids := LChildren[LJob.Node];
    end;

    if (LJob.Node >= 0) and (Length(LKids) = 0) then
    begin
      // 잎 — 채우고 라벨.
      var LRect := LJob.Rect;
      if (LRect.Width > 1) and (LRect.Height > 1) then
      begin
        var LTileRect := TRectF.Create(LRect.Left + 1, LRect.Top + 1, LRect.Right - 1, LRect.Bottom - 1);
        var LTileCol := ColorwayAt(LJob.Node);
        ACanvas.FillRect(LTileRect, LTileCol);
        if LJob.Node < Length(ATrace.Headers) then
        begin
          DrawTileLabel(ACanvas, ACtx, LTileRect, ATrace.Headers[LJob.Node], LTileCol, ATrace.Treemap.LabelFontSize);
        end;
      end;

      Continue;
    end;

    var LTot := 0.0;
    for var K in LKids do
    begin
      LTot := LTot + LSub[K];
    end;

    if LTot <= 0 then
    begin
      Continue;
    end;

    var LRect := LJob.Rect;
    var LHoriz := LRect.Width >= LRect.Height;
    var LPos := 0.0;
    if Length(LKidRects) < Length(LKids) then
    begin
      SetLength(LKidRects, Length(LKids));
    end;

    for var K := 0 to High(LKids) do
    begin
      var LFrac := LSub[LKids[K]] / LTot;
      if LHoriz then
      begin
        LKidRects[K] := TRectF.Create(LRect.Left + LPos * LRect.Width, LRect.Top,
          LRect.Left + (LPos + LFrac) * LRect.Width, LRect.Bottom);
      end
      else
      begin
        LKidRects[K] := TRectF.Create(LRect.Left, LRect.Top + LPos * LRect.Height,
          LRect.Right, LRect.Top + (LPos + LFrac) * LRect.Height);
      end;

      LPos := LPos + LFrac;
    end;

    if LTop + Length(LKids) >= Length(LStack) then
    begin
      SetLength(LStack, (LTop + Length(LKids)) * 2 + 1);
    end;

    for var K := High(LKids) downto 0 do
    begin
      Inc(LTop);
      LStack[LTop].Node := LKids[K];
      LStack[LTop].Rect := LKidRects[K];
    end;
  end;
end;

procedure TChartTreemapRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if Length(ATrace.X) > 0 then
  begin
    RenderTreemapHierarchy(ATrace, ACtx, ACanvas);
    Exit;
  end;

  var LN := Length(ATrace.Y);
  if LN = 0 then
  begin
    Exit;
  end;

  var LTiles: TArray<TChartTile> := nil;
  SetLength(LTiles, LN);
  for var I := 0 to LN - 1 do
  begin
    // 0·음수·NaN·무한은 빈 타일 — NaN 하나가 남은 합을 NaN 으로 만들면 타일이 하나도 그려지지 않는다.
    LTiles[I].Value := 0;
    if IsFinite(ATrace.Y[I]) and (ATrace.Y[I] > 0) then
    begin
      LTiles[I].Value := ATrace.Y[I];
    end;
    LTiles[I].ColorIdx := I;
  end;

  // 값 내림차순
  TArray.Sort<TChartTile>(LTiles, TComparer<TChartTile>.Construct(
    function(const A, B: TChartTile): Integer
    begin
      Result := CompareValue(B.Value, A.Value);
    end));

  var LRemaining: Double := 0;
  for var T in LTiles do
  begin
    LRemaining := LRemaining + T.Value;
  end;

  if LRemaining <= 0 then
  begin
    Exit;
  end;

  var LRect := ACtx.PlotRect;
  var LStart := 0;
  while (LStart < LN) and (LRemaining > 0) do
  begin
    // 이번 행 타일 수: 남은 개수의 제곱근 근사 → 정사각에 가깝게
    var LRowCount := Max(1, Round(Sqrt(LN - LStart)));
    LRowCount := Min(LRowCount, LN - LStart);

    var LRowSum: Double := 0;
    for var K := LStart to LStart + LRowCount - 1 do
    begin
      LRowSum := LRowSum + LTiles[K].Value;
    end;

    if LRowSum <= 0 then
    begin
      Break;
    end;

    var LHoriz := LRect.Width >= LRect.Height;
    if LHoriz then
    begin
      // 위에서 두께 LRowH 의 가로 행 — 폭을 타일 값으로 분할
      var LRowH := LRect.Height * (LRowSum / LRemaining);
      var LX := LRect.Left;
      for var K := LStart to LStart + LRowCount - 1 do
      begin
        var LW := LRect.Width * (LTiles[K].Value / LRowSum);
        var LCellRect := TRectF.Create(LX + 1, LRect.Top + 1, LX + LW - 1, LRect.Top + LRowH - 1);
        var LCellCol := ColorwayAt(LTiles[K].ColorIdx);
        ACanvas.FillRect(LCellRect, LCellCol);
        if LTiles[K].ColorIdx < Length(ATrace.Headers) then
        begin
          DrawTileLabel(ACanvas, ACtx, LCellRect, ATrace.Headers[LTiles[K].ColorIdx], LCellCol, ATrace.Treemap.LabelFontSize);
        end;

        LX := LX + LW;
      end;

      LRect.Top := LRect.Top + LRowH;
    end
    else
    begin
      var LRowW := LRect.Width * (LRowSum / LRemaining);
      var LY := LRect.Top;
      for var K := LStart to LStart + LRowCount - 1 do
      begin
        var LH := LRect.Height * (LTiles[K].Value / LRowSum);
        var LCellRect := TRectF.Create(LRect.Left + 1, LY + 1, LRect.Left + LRowW - 1, LY + LH - 1);
        var LCellCol := ColorwayAt(LTiles[K].ColorIdx);
        ACanvas.FillRect(LCellRect, LCellCol);
        if LTiles[K].ColorIdx < Length(ATrace.Headers) then
        begin
          DrawTileLabel(ACanvas, ACtx, LCellRect, ATrace.Headers[LTiles[K].ColorIdx], LCellCol, ATrace.Treemap.LabelFontSize);
        end;

        LY := LY + LH;
      end;

      LRect.Left := LRect.Left + LRowW;
    end;

    LRemaining := LRemaining - LRowSum;
    LStart := LStart + LRowCount;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('treemap', TChartTreemapRenderer.Create, [cptNonCartesian]);

end.
