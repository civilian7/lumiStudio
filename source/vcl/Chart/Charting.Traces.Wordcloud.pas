/// <summary>wordcloud 트레이스 — 단어(Headers)를 가중치(Y)에 비례한 폰트 크기로,
/// 중앙에서 아르키메데스 나선을 따라 겹치지 않게 배치. 색은 colorway 순환. 'wordcloud' 자가 등록.</summary>
unit Charting.Traces.Wordcloud;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>워드클라우드 트레이스 렌더러.</summary>
  TChartWordcloudRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>빈도에 따라 폰트 크기를 정하고 겹치지 않게 단어를 배치한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Charting.Types,
  Charting.Color;
{$ENDREGION}

const
  CP_WC_MINFONT = 13;   // 최소 폰트(px)
  CP_WC_MAXFONT = 52;   // 최대 폰트(px)

// 두 AABB 가 겹치는지(약간의 패딩 포함)
function RectsOverlap(const A, B: TRectF): Boolean;
begin
  Result := (A.Left < B.Right) and (A.Right > B.Left)
    and (A.Top < B.Bottom) and (A.Bottom > B.Top);
end;

{$REGION 'TChartWordcloudRenderer'}
procedure TChartWordcloudRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.Headers), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 가중치 내림차순 정렬(큰 단어부터 중앙 우선 배치) — 인덱스 정렬.
  var LIdx: TArray<Integer>;
  SetLength(LIdx, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LIdx[I] := I;
  end;

  for var I := 1 to LCount - 1 do
  begin
    var LTmp := LIdx[I];
    var J := I - 1;
    while (J >= 0) and (ATrace.Y[LIdx[J]] < ATrace.Y[LTmp]) do
    begin
      LIdx[J + 1] := LIdx[J];
      Dec(J);
    end;

    LIdx[J + 1] := LTmp;
  end;

  var LMinW := ATrace.Y[LIdx[LCount - 1]];
  var LMaxW := ATrace.Y[LIdx[0]];
  if LMaxW <= LMinW then
  begin
    LMaxW := LMinW + 1;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LMaxR := Min(LPlot.Width, LPlot.Height) * 0.5;

  var LPlaced: TArray<TRectF>;
  SetLength(LPlaced, LCount);
  var LPn := 0;

  for var K := 0 to LCount - 1 do
  begin
    var LWi := LIdx[K];
    var LWord := ATrace.Headers[LWi];
    if LWord = '' then
    begin
      Continue;
    end;

    // 가중치 → 폰트 크기(sqrt 스케일로 시각적 균형)
    var LFrac := Sqrt((ATrace.Y[LWi] - LMinW) / (LMaxW - LMinW));
    var LFontSize := CP_WC_MINFONT + (CP_WC_MAXFONT - CP_WC_MINFONT) * LFrac;
    ACanvas.SetFont(ACtx.FontName, LFontSize, True);
    var LSz := ACanvas.MeasureText(LWord);

    // 아르키메데스 나선 탐색 — 겹치지 않고 plot 안에 드는 첫 위치.
    var LAngle := 0.0;
    var LFound := False;
    var LRect := TRectF.Create(0, 0, 0, 0);
    while LAngle < 60 * Pi do   // 상한(약 30바퀴)
    begin
      var LR := 3.5 * LAngle;   // 나선 계수(px/rad)
      var LWx := LCx + LR * Cos(LAngle);
      var LWy := LCy + LR * Sin(LAngle);
      LRect := TRectF.Create(LWx - LSz.Width * 0.5, LWy - LSz.Height * 0.5,
        LWx + LSz.Width * 0.5, LWy + LSz.Height * 0.5);

      // plot 영역 안?
      if (LRect.Left >= LPlot.Left) and (LRect.Right <= LPlot.Right)
        and (LRect.Top >= LPlot.Top) and (LRect.Bottom <= LPlot.Bottom) then
      begin
        var LHit := False;
        for var P := 0 to LPn - 1 do
        begin
          if RectsOverlap(LRect, LPlaced[P]) then
          begin
            LHit := True;
            Break;
          end;
        end;

        if not LHit then
        begin
          LFound := True;
          Break;
        end;
      end;

      if LR > LMaxR * 1.4 then
      begin
        Break;   // 너무 멀어짐 — 이 단어 스킵
      end;

      LAngle := LAngle + 0.35;
    end;

    if not LFound then
    begin
      Continue;
    end;

    LPlaced[LPn] := LRect;
    Inc(LPn);

    var LColor := CPColorwayAt(K);
    ACanvas.DrawText(LWord, (LRect.Left + LRect.Right) * 0.5, LRect.Top, LColor, ctaCenter);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('wordcloud', TChartWordcloudRenderer.Create, [cptNonCartesian]);

end.
