/// <summary>beeswarm 트레이스 — 박스당 원시값(Z[i])을 값 위치에 점으로, 겹침 회피 가로 지터.
/// X[i]=중심 위치. 'beeswarm' 자가 등록.</summary>
unit Vcl.Chart.Traces.Beeswarm;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'beeswarm' 트레이스 렌더러. 박스마다 원시값을 점으로 찍는다.</summary>
  TChartBeeswarmRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>값 순서대로 점을 찍되, 이미 놓인 점과 겹치지 않는 가운데에서 가장 가까운 자리에 놓는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Stats,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
{$ENDREGION}

{$REGION 'TChartBeeswarmRenderer'}
procedure TChartBeeswarmRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Z));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRadius: Single := 3;
  var LDiam := LRadius * 2 + 1;
  // 그룹 띠의 90% 안에 들어가는 자리 수(가운데 하나 + 좌우 같은 수)
  var LSlotCount := 1 + 2 * Max(0, Trunc((CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.45 - LRadius) / LDiam));

  for var I := 0 to LCount - 1 do
  begin
    var LSorted := CPSorted(ATrace.Z[I]);
    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LColor := CPColorwayAt(I);

    // 가로 자리를 점 지름 간격으로 나누고, 자리마다 마지막 점의 높이를 기억한다. 값 순서로 놓으므로
    // 그 점과 지름만큼 떨어졌으면 그 자리의 모든 점과 떨어진 것이다. 가운데에서 가까운 빈 자리에 놓는다.
    var LSlotY: TArray<Single> := nil;   // 0 가운데, 1 오른쪽, 2 왼쪽, 3 오른쪽 둘째 ...
    SetLength(LSlotY, LSlotCount);
    for var J := 0 to High(LSlotY) do
    begin
      LSlotY[J] := Infinity;
    end;

    for var K := 0 to High(LSorted) do
    begin
      var LY := ACtx.YScale.Map(LSorted[K]);
      if not CPIsFinite(LY) then
      begin
        Continue;
      end;

      // 띠 안에 빈 자리가 없으면 가장 덜 겹치는 자리에 놓는다 — 이웃 그룹으로 넘치지 않는다.
      var LSlot := 0;
      var LBestGap: Single := -1;
      for var J := 0 to High(LSlotY) do
      begin
        var LGap := Abs(LY - LSlotY[J]);
        if LGap > LBestGap then
        begin
          LSlot := J;
          LBestGap := LGap;
        end;

        if LGap >= LDiam then
        begin
          Break;
        end;
      end;

      LSlotY[LSlot] := LY;
      var LOffset := ((LSlot + 1) div 2) * LDiam;
      if not Odd(LSlot) then
      begin
        LOffset := -LOffset;
      end;

      ACanvas.FillCircle(LCx + LOffset, LY, LRadius, LColor);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('beeswarm', TChartBeeswarmRenderer.Create, [cptBandDomain]);

end.
