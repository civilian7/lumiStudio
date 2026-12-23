/// <summary>box plot 트레이스 — 박스당 원시값(Z[i])에서 5수 요약 계산해 상자+수염.
/// X[i]=박스 위치. 'box' 자가 등록.</summary>
unit Charting.Traces.Box;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'box' 트레이스 렌더러. 원시값 Z[i] 의 5수 요약으로 상자와 수염을 그린다.</summary>
  TChartBoxRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>점마다 상자와 수염을 그린다. 값 배열이 비어 있는 박스는 건너뛴다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Stats,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartBoxRenderer'}
procedure TChartBoxRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Z));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHalf: Single := 18;   // 박스 절반 폭(px)
  var LLine := ATrace.Line.Color;   // 상자 테두리·중앙값·수염 (AddBoxPlot 이 기본값을 넣는다)
  var LHoriz := ATrace.Orientation = cpoHorizontal;

  for var I := 0 to LCount - 1 do
  begin
    // NaN 이 섞이면 정렬 순서가 깨져 사분위가 엉뚱해지므로 유한한 값만 쓴다.
    var LValues := FiniteValues(ATrace.Z[I]);
    if (Length(LValues) = 0) or not IsFinite(ATrace.X[I]) then
    begin
      Continue;
    end;

    var LS := BoxStats(LValues);

    if LHoriz then
    begin
      // 가로 박스: 위치축=Y(X[i] 범주), 값축=X. 상자 [Xq1..Xq3], 수염 좌우.
      var LCy := ACtx.YScale.Map(ATrace.X[I]);
      var LXq1 := ACtx.XScale.Map(LS.Q1);
      var LXq3 := ACtx.XScale.Map(LS.Q3);
      var LXmed := ACtx.XScale.Map(LS.Median);
      var LXmin := ACtx.XScale.Map(LS.Min);
      var LXmax := ACtx.XScale.Map(LS.Max);

      ACanvas.FillRect(TRectF.Create(Min(LXq1, LXq3), LCy - LHalf, Max(LXq1, LXq3), LCy + LHalf),
        ColorwayAt(I));
      ACanvas.StrokeRect(TRectF.Create(Min(LXq1, LXq3), LCy - LHalf, Max(LXq1, LXq3), LCy + LHalf),
        LLine, 1);

      ACanvas.DrawLine(LXmed, LCy - LHalf, LXmed, LCy + LHalf, LLine, 2);

      ACanvas.DrawLine(LXq3, LCy, LXmax, LCy, LLine, 1);
      ACanvas.DrawLine(LXq1, LCy, LXmin, LCy, LLine, 1);
      ACanvas.DrawLine(LXmax, LCy - LHalf * 0.5, LXmax, LCy + LHalf * 0.5, LLine, 1);
      ACanvas.DrawLine(LXmin, LCy - LHalf * 0.5, LXmin, LCy + LHalf * 0.5, LLine, 1);

      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LYq1 := ACtx.YScale.Map(LS.Q1);
    var LYq3 := ACtx.YScale.Map(LS.Q3);
    var LYmed := ACtx.YScale.Map(LS.Median);
    var LYmin := ACtx.YScale.Map(LS.Min);
    var LYmax := ACtx.YScale.Map(LS.Max);

    // 상자 (IQR)
    ACanvas.FillRect(TRectF.Create(LCx - LHalf, Min(LYq1, LYq3), LCx + LHalf, Max(LYq1, LYq3)),
      ColorwayAt(I));
    ACanvas.StrokeRect(TRectF.Create(LCx - LHalf, Min(LYq1, LYq3), LCx + LHalf, Max(LYq1, LYq3)),
      LLine, 1);

    // 중앙값
    ACanvas.DrawLine(LCx - LHalf, LYmed, LCx + LHalf, LYmed, LLine, 2);

    // 수염 (min/max) + 캡
    ACanvas.DrawLine(LCx, LYq3, LCx, LYmax, LLine, 1);
    ACanvas.DrawLine(LCx, LYq1, LCx, LYmin, LLine, 1);
    ACanvas.DrawLine(LCx - LHalf * 0.5, LYmax, LCx + LHalf * 0.5, LYmax, LLine, 1);
    ACanvas.DrawLine(LCx - LHalf * 0.5, LYmin, LCx + LHalf * 0.5, LYmin, LLine, 1);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('box', TChartBoxRenderer.Create, [cptBandDomain]);

end.
