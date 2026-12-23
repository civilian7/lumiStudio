/// <summary>heatmap 트레이스 — Z[row][col] 을 colorscale 로 매핑해 그리드 블릿(DrawPixels).
/// X/Y 는 Plotly 규칙을 따른다 — 칸 수와 같은 개수면 칸 중심, 하나 더 많으면 칸 경계, 없으면 인덱스가 중심.
/// 칸은 바깥 경계 사이에 같은 폭으로 놓인다. 'heatmap' 자가 등록.</summary>
unit Charting.Traces.Heatmap;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>heatmap 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartHeatmapRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Z 를 colorscale 색의 RGBA 버퍼로 바꿔 plot 영역에 DrawPixels 로 그린다. NaN 칸은 투명이다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartHeatmapRenderer'}
procedure TChartHeatmapRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LRows := Length(ATrace.Z);
  // 컬럼 수 = 전 행의 최소 길이 — jagged 입력(행 길이 불일치)의 범위 밖 접근 방지.
  var LCols := CPGridColumns(ATrace.Z);
  if (LRows = 0) or (LCols = 0) then
  begin
    Exit;
  end;

  // z 범위 — 무한 칸은 NaN 칸처럼 비운다(범위에 넣으면 Inf/Inf 가 EInvalidOp 를 낸다).
  var LMin := Infinity;
  var LMax := NegInfinity;
  for var R := 0 to LRows - 1 do
  begin
    for var C := 0 to LCols - 1 do
    begin
      var LV := ATrace.Z[R][C];
      if CPIsFinite(LV) then
      begin
        LMin := Min(LMin, LV);
        LMax := Max(LMax, LV);
      end;
    end;
  end;

  if LMin > LMax then
  begin
    Exit;
  end;

  var LSpan := LMax - LMin;
  if LSpan <= 0 then
  begin
    LSpan := 1;
  end;

  // 격자 바깥 경계(데이터 좌표) → 픽셀. 첫 칸 쪽 끝(Lo)이 화면 어느 쪽인지는 좌표 순서·축 방향에 달렸다.
  var LXLo: Double;
  var LXHi: Double;
  var LYLo: Double;
  var LYHi: Double;
  CPGridAxisExtent(ATrace.X, LCols, True, LXLo, LXHi);
  CPGridAxisExtent(ATrace.Y, LRows, True, LYLo, LYHi);
  var LPxLo := ACtx.XScale.Map(LXLo);
  var LPxHi := ACtx.XScale.Map(LXHi);
  var LPyLo := ACtx.YScale.Map(LYLo);
  var LPyHi := ACtx.YScale.Map(LYHi);
  if not (CPIsFinite(LPxLo) and CPIsFinite(LPxHi) and CPIsFinite(LPyLo) and CPIsFinite(LPyHi)) then
  begin
    Exit;
  end;

  // RGBA 버퍼는 화면 왼쪽 위부터 채운다 — 열 0 이 오른쪽이면 열을, 행 0 이 위면 행을 뒤집지 않는다.
  var LFlipCols := LPxLo > LPxHi;
  var LRow0OnTop := LPyLo < LPyHi;
  var LRgba: TArray<TChartColor> := nil;
  SetLength(LRgba, LRows * LCols);
  for var ScreenR := 0 to LRows - 1 do
  begin
    var LZRow := ScreenR;
    if not LRow0OnTop then
    begin
      LZRow := LRows - 1 - ScreenR;
    end;

    for var ScreenC := 0 to LCols - 1 do
    begin
      var LZCol := ScreenC;
      if LFlipCols then
      begin
        LZCol := LCols - 1 - ScreenC;
      end;

      var LV := ATrace.Z[LZRow][LZCol];
      if not CPIsFinite(LV) then
      begin
        LRgba[ScreenR * LCols + ScreenC] := SCArgb(0);   // 투명
      end
      else
      begin
        LRgba[ScreenR * LCols + ScreenC] := CPColorscale(ATrace.Colorscale, (LV - LMin) / LSpan);
      end;
    end;
  end;

  var LRect := TRectF.Create(Min(LPxLo, LPxHi), Min(LPyLo, LPyHi), Max(LPxLo, LPxHi), Max(LPyLo, LPyHi));
  ACanvas.DrawPixels(LRect, LRgba, LCols, LRows, False);
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('heatmap', TChartHeatmapRenderer.Create, [cptGridDomain, cptGridCells]);

end.
