/// <summary>funnel 트레이스 — Y 값에 비례한 가로 막대를 위에서 아래로 중앙정렬 적층.
/// 스케일 미사용(plot 영역 분할). colorway 순환. 'funnel' 자가 등록.</summary>
unit Vcl.Chart.Traces.Funnel;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>funnel 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartFunnelRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>스케일을 쓰지 않고 plot 영역을 단계별로 나눠 채운다. 색은 colorway 순으로 순환한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

{$REGION 'TChartFunnelRenderer'}
procedure TChartFunnelRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Length(ATrace.Y);
  if LCount = 0 then
  begin
    Exit;
  end;

  // ECharts sort — 값 기준 정렬 순서(내림차순 기본). 값·이름을 함께 재배열.
  var LIdx: TArray<Integer>;
  SetLength(LIdx, LCount);
  for var K := 0 to LCount - 1 do
  begin
    LIdx[K] := K;
  end;

  if ATrace.Funnel.Sort <> cpfsNone then
  begin
    TArray.Sort<Integer>(LIdx, TComparer<Integer>.Construct(
      function(const A, B: Integer): Integer
      begin
        var Lva := ATrace.Y[A];
        var LvB := ATrace.Y[B];
        if not CPIsFinite(Lva) then
        begin
          Lva := -1.0E308;
        end;

        if not CPIsFinite(LvB) then
        begin
          LvB := -1.0E308;
        end;

        if ATrace.Funnel.Sort = cpfsDescending then
        begin
          Result := CompareValue(LvB, Lva);   // 큰 값 먼저(위)
        end
        else
        begin
          Result := CompareValue(Lva, LvB);   // 작은 값 먼저
        end;
      end));
  end;

  var LYs: TArray<Double>;
  var LNames: TArray<string>;
  SetLength(LYs, LCount);
  SetLength(LNames, LCount);
  for var K := 0 to LCount - 1 do
  begin
    LYs[K] := ATrace.Y[LIdx[K]];
    if LIdx[K] < Length(ATrace.Headers) then
    begin
      LNames[K] := ATrace.Headers[LIdx[K]];
    end;
  end;

  var LMax: Double := 0;
  for var LV in LYs do
  begin
    if CPIsFinite(LV) and (LV > LMax) then
    begin
      LMax := LV;
    end;
  end;

  if LMax <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;

  // 배치 박스 — Width01≤0 이면 자동(전체폭 85% 중앙), 아니면 left/top/width/height 박스.
  var LBox: TRectF;
  var LMaxW: Double;
  if ATrace.Funnel.Width01 <= 0 then
  begin
    LBox := TRectF.Create(LPlot.Left, LPlot.Top, LPlot.Right, LPlot.Bottom);
    LMaxW := LPlot.Width * 0.85;
  end
  else
  begin
    var LbL := LPlot.Left + ATrace.Funnel.Left01 * LPlot.Width;
    var LbT := LPlot.Top + ATrace.Funnel.Top01 * LPlot.Height;
    LBox := TRectF.Create(LbL, LbT, LbL + ATrace.Funnel.Width01 * LPlot.Width,
      LbT + ATrace.Funnel.Height01 * LPlot.Height);
    LMaxW := LBox.Width;
  end;

  var LRowH := LBox.Height / LCount;
  var LGap := LRowH * 0.08;

  // 각 세그먼트 전폭(값 비례) 미리 계산
  var LW: TArray<Double>;
  SetLength(LW, LCount);
  for var K := 0 to LCount - 1 do
  begin
    if not (CPIsFinite(LYs[K]) and (LYs[K] > 0)) then
    begin
      LW[K] := 0;
    end
    else
    begin
      LW[K] := (LYs[K] / LMax) * LMaxW;
    end;
  end;

  ACanvas.SetFont(ACtx.FontName, 10);
  for var I := 0 to LCount - 1 do
  begin
    if not (CPIsFinite(LYs[I]) and (LYs[I] > 0)) then
    begin
      Continue;
    end;

    var LWTop := LW[I];
    // 하단 폭 = 다음 세그먼트 폭(사다리꼴). 마지막은 소폭으로 좁히되, 오름차순은 넓어지는 모양이라 그대로 둔다.
    var LWBot: Double;
    if I < LCount - 1 then
    begin
      LWBot := LW[I + 1];
    end
    else
    if ATrace.Funnel.Sort = cpfsAscending then
    begin
      LWBot := LWTop;
    end
    else
    begin
      LWBot := LWTop * 0.35;
    end;

    var LTop := LBox.Top + I * LRowH + LGap;
    var LBot := LBox.Top + (I + 1) * LRowH - LGap;

    // funnelAlign — 사다리꼴의 좌우 x 계산.
    var LxTopL: Single;
    var LxTopR: Single;
    var LxBotL: Single;
    var LxBotR: Single;
    if ATrace.Funnel.Align = cpfaLeft then
    begin
      LxTopL := LBox.Left;
      LxTopR := LBox.Left + LWTop;
      LxBotL := LBox.Left;
      LxBotR := LBox.Left + LWBot;
    end
    else
    if ATrace.Funnel.Align = cpfaRight then
    begin
      LxTopR := LBox.Right;
      LxTopL := LBox.Right - LWTop;
      LxBotR := LBox.Right;
      LxBotL := LBox.Right - LWBot;
    end
    else
    begin
      var LCx := (LBox.Left + LBox.Right) * 0.5;
      LxTopL := LCx - LWTop * 0.5;
      LxTopR := LCx + LWTop * 0.5;
      LxBotL := LCx - LWBot * 0.5;
      LxBotR := LCx + LWBot * 0.5;
    end;

    // 사다리꼴(상단폭→하단폭)
    ACanvas.BeginPath;
    ACanvas.MoveTo(LxTopL, LTop);
    ACanvas.LineTo(LxTopR, LTop);
    ACanvas.LineTo(LxBotR, LBot);
    ACanvas.LineTo(LxBotL, LBot);
    ACanvas.ClosePath;
    ACanvas.FillPath(CPColorwayAt(LIdx[I]));   // 원본 인덱스 색 → 정렬 무관·범례 일치

    // 라벨(이름) — 사다리꼴 상단 가로 중앙.
    if LNames[I] <> '' then
    begin
      ACanvas.DrawText(LNames[I], (LxTopL + LxTopR) * 0.5, (LTop + LBot) * 0.5 - 7,
        SCArgb($FFFFFFFF), ctaCenter);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('funnel', TChartFunnelRenderer.Create,
    [cptNonCartesian, cptItemLegend]);

end.
