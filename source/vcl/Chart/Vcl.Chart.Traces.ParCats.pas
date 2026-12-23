/// <summary>parallel categories 트레이스 — 차원별 범주값(Z[d], 정수 카테고리 인덱스)을
/// 균등 배치한 수직 축에 범주 박스로, 인접 차원 간 흐름을 리본으로, 축 이름(Headers)은 위에. 'parcats' 자가 등록.</summary>
unit Vcl.Chart.Traces.ParCats;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>parallel categories 트레이스 렌더러 구현.</summary>
  TChartParCatsRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>차원별 범주 인덱스를 따라 차원 축 사이의 흐름 띠를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.Generics.Collections,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

const
  CP_CAT_W = 12;        // 범주 박스 폭(px)
  CP_GAP = 4;           // 같은 축 범주 사이 간격(px)
  CP_HEADER_H = 20;     // 축 이름 줄 높이(px)

{$REGION 'TChartParCatsRenderer'}
procedure TChartParCatsRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LDims := Length(ATrace.Z);
  if LDims < 2 then
  begin
    Exit;
  end;

  var LRecords := Length(ATrace.Z[0]);
  if LRecords = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LHeaderTop := LPlot.Top;
  if Length(ATrace.Headers) > 0 then
  begin
    LPlot.Top := LPlot.Top + CP_HEADER_H;
  end;

  // 차원별 카테고리 수 + 각 카테고리 레코드 수. 번호가 NaN·음수·상한 밖인 레코드는 범주가 없다.
  var LCatCount: TArray<Integer> := nil;
  SetLength(LCatCount, LDims);
  for var D := 0 to LDims - 1 do
  begin
    var LMaxCat := 0;
    for var I := 0 to Min(LRecords, Length(ATrace.Z[D])) - 1 do
    begin
      var LC := CPIndexOf(ATrace.Z[D][I]);
      if LC < CP_MAX_INDEX_COUNT then
      begin
        LMaxCat := Max(LMaxCat, LC + 1);
      end;
    end;

    LCatCount[D] := Max(1, LMaxCat);
  end;

  // 차원별 카테고리 박스 위치 (높이 = 레코드 수 비례)
  // CatTop[d][cat], CatH[d][cat], CatX[d]
  var LCatTop: TArray<TArray<Single>> := nil;
  var LCatH: TArray<TArray<Single>> := nil;
  var LCatRecords: TArray<TArray<Integer>> := nil;
  var LAxisX: TArray<Single> := nil;
  SetLength(LCatTop, LDims);
  SetLength(LCatH, LDims);
  SetLength(LCatRecords, LDims);
  SetLength(LAxisX, LDims);

  for var D := 0 to LDims - 1 do
  begin
    LAxisX[D] := LPlot.Left + (LPlot.Width - CP_CAT_W) * D / (LDims - 1);
    SetLength(LCatTop[D], LCatCount[D]);
    SetLength(LCatH[D], LCatCount[D]);

    var LCounts: TArray<Integer> := nil;
    SetLength(LCounts, LCatCount[D]);
    for var I := 0 to Min(LRecords, Length(ATrace.Z[D])) - 1 do
    begin
      var LC := CPIndexOf(ATrace.Z[D][I]);
      if (LC >= 0) and (LC < LCatCount[D]) then
      begin
        Inc(LCounts[LC]);
      end;
    end;

    LCatRecords[D] := LCounts;
    var LAvail := LPlot.Height - CP_GAP * (LCatCount[D] + 1);
    var LPenY := LPlot.Top + CP_GAP;
    for var Cc := 0 to LCatCount[D] - 1 do
    begin
      LCatTop[D][Cc] := LPenY;
      LCatH[D][Cc] := Max(2, LAvail * LCounts[Cc] / LRecords);
      LPenY := LPenY + LCatH[D][Cc] + CP_GAP;
    end;
  end;

  // 인접 차원 간 리본 — 같은 두 범주를 잇는 레코드는 한 띠다. 색은 왼쪽 범주.
  for var D := 0 to LDims - 2 do
  begin
    var LPairs: TArray<Int64> := nil;
    SetLength(LPairs, LRecords);
    var LPairCount := 0;
    for var I := 0 to LRecords - 1 do
    begin
      if (I >= Length(ATrace.Z[D])) or (I >= Length(ATrace.Z[D + 1])) then
      begin
        Continue;
      end;

      var LCa := CPIndexOf(ATrace.Z[D][I]);
      var LCb := CPIndexOf(ATrace.Z[D + 1][I]);
      if (LCa < 0) or (LCa >= LCatCount[D]) or (LCb < 0) or (LCb >= LCatCount[D + 1]) then
      begin
        Continue;
      end;

      LPairs[LPairCount] := Int64(LCa) * LCatCount[D + 1] + LCb;
      Inc(LPairCount);
    end;

    // 정렬하면 왼쪽 범주 순, 그 안에서 오른쪽 범주 순 — 박스 안에서 띠가 서로 꼬이지 않는다.
    SetLength(LPairs, LPairCount);
    TArray.Sort<Int64>(LPairs);

    // 박스 양옆은 따로 채운다: 오른쪽 면은 다음 차원으로, 왼쪽 면은 앞 차원에서.
    var LFillFrom: TArray<Single> := nil;
    var LFillTo: TArray<Single> := nil;
    SetLength(LFillFrom, LCatCount[D]);
    SetLength(LFillTo, LCatCount[D + 1]);

    var LFirst := 0;
    while LFirst < LPairCount do
    begin
      var LNext := LFirst + 1;
      while (LNext < LPairCount) and (LPairs[LNext] = LPairs[LFirst]) do
      begin
        Inc(LNext);
      end;

      var LCa := Integer(LPairs[LFirst] div LCatCount[D + 1]);
      var LCb := Integer(LPairs[LFirst] mod LCatCount[D + 1]);
      var LThickFrom: Single := LCatH[D][LCa] * (LNext - LFirst) / LCatRecords[D][LCa];
      var LThickTo: Single := LCatH[D + 1][LCb] * (LNext - LFirst) / LCatRecords[D + 1][LCb];
      var LX0 := LAxisX[D] + CP_CAT_W;
      var LX1 := LAxisX[D + 1];
      var LY0 := LCatTop[D][LCa] + LFillFrom[LCa];
      var LY1 := LCatTop[D + 1][LCb] + LFillTo[LCb];
      LFillFrom[LCa] := LFillFrom[LCa] + LThickFrom;
      LFillTo[LCb] := LFillTo[LCb] + LThickTo;
      LFirst := LNext;

      var LMx := (LX0 + LX1) * 0.5;
      ACanvas.BeginPath;
      ACanvas.MoveTo(LX0, LY0);
      ACanvas.BezierTo(LMx, LY0, LMx, LY1, LX1, LY1);
      ACanvas.LineTo(LX1, LY1 + LThickTo);
      ACanvas.BezierTo(LMx, LY1 + LThickTo, LMx, LY0 + LThickFrom, LX0, LY0 + LThickFrom);
      ACanvas.ClosePath;
      ACanvas.FillPath(SCArgb($50000000 or (CPColorwayAt(LCa).Value and $FFFFFF)));
    end;
  end;

  // 범주 박스 (리본 위에)
  for var D := 0 to LDims - 1 do
  begin
    for var Cc := 0 to LCatCount[D] - 1 do
    begin
      ACanvas.FillRect(TRectF.Create(LAxisX[D], LCatTop[D][Cc], LAxisX[D] + CP_CAT_W,
        LCatTop[D][Cc] + LCatH[D][Cc]), CPColorwayAt(Cc));
    end;
  end;

  // 범주 이름 — 박스 오른쪽, 마지막 축은 왼쪽. 박스가 얇아 앞 이름과 겹치면 적지 않는다.
  ACanvas.SetFont(ACtx.FontName, 10);
  var LTextH := ACanvas.MeasureText('Ag').Height;
  for var D := 0 to Min(LDims, Length(ATrace.Cells)) - 1 do
  begin
    var LFreeFrom: Single := LPlot.Top;
    for var Cc := 0 to Min(LCatCount[D], Length(ATrace.Cells[D])) - 1 do
    begin
      var LTextY := LCatTop[D][Cc] + (LCatH[D][Cc] - LTextH) * 0.5;
      if (LCatRecords[D][Cc] = 0) or (ATrace.Cells[D][Cc] = '') or (LTextY < LFreeFrom)
        or (LTextY + LTextH > LPlot.Bottom) then
      begin
        Continue;
      end;

      if D = LDims - 1 then
      begin
        ACanvas.DrawText(ATrace.Cells[D][Cc], LAxisX[D] - 4, LTextY, ACtx.LabelColor, ctaRight);
      end
      else
      begin
        ACanvas.DrawText(ATrace.Cells[D][Cc], LAxisX[D] + CP_CAT_W + 4, LTextY, ACtx.LabelColor, ctaLeft);
      end;

      LFreeFrom := LTextY + LTextH;
    end;
  end;

  // 축 이름 — 양 끝 축은 그림 밖으로 나가지 않게 안쪽으로 맞춘다.
  ACanvas.SetFont(ACtx.FontName, 11);
  for var D := 0 to Min(LDims, Length(ATrace.Headers)) - 1 do
  begin
    if D = 0 then
    begin
      ACanvas.DrawText(ATrace.Headers[D], LAxisX[D], LHeaderTop, ACtx.LabelColor, ctaLeft);
    end
    else
    if D = LDims - 1 then
    begin
      ACanvas.DrawText(ATrace.Headers[D], LAxisX[D] + CP_CAT_W, LHeaderTop, ACtx.LabelColor, ctaRight);
    end
    else
    begin
      ACanvas.DrawText(ATrace.Headers[D], LAxisX[D] + CP_CAT_W * 0.5, LHeaderTop, ACtx.LabelColor, ctaCenter);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('parcats', TChartParCatsRenderer.Create, [cptNonCartesian]);

end.
