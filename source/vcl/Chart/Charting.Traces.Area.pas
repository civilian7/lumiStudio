/// <summary>area trace: fills below the scatter line down to the baseline (y=0).
/// Fill (Fill.Color, semi-transparent recommended) + outline (Line). Intervals are split at NaN. Self-registers
/// 'area'.</summary>
unit Charting.Traces.Area;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'area' trace renderer. Fills between the Y curve and the baseline (y=0).</summary>
  TChartAreaRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws the filled area and outline from the X/Y curve. Breaks the interval at NaN points.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.Generics.Collections,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartAreaRenderer'}
procedure TChartAreaRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);

  // P[0] 에 이미 있다고 가정, P[1..] 를 직선 또는 Catmull-Rom 곡선으로 이어 그린다.
  procedure PolyTo(const P: TArray<TPointF>);
  begin
    if ATrace.Smooth and (Length(P) >= 3) then
    begin
      var LH := High(P);
      for var I := 0 to LH - 1 do
      begin
        var LP0 := P[Max(0, I - 1)];
        var LP1 := P[I];
        var LP2 := P[I + 1];
        var LP3 := P[Min(LH, I + 2)];
        ACanvas.BezierTo(LP1.X + (LP2.X - LP0.X) / 6, LP1.Y + (LP2.Y - LP0.Y) / 6,
          LP2.X - (LP3.X - LP1.X) / 6, LP2.Y - (LP3.Y - LP1.Y) / 6, LP2.X, LP2.Y);
      end;
    end
    else
    begin
      for var I := 1 to High(P) do
      begin
        ACanvas.LineTo(P[I].X, P[I].Y);
      end;
    end;
  end;

  // 현재 경로를 칠한다. XBands 가 있으면 X 구간별로 다른 색(각 구간 1회 → 블렌딩 없음).
  procedure BandedPaint(AFill: Boolean; ADefault: TChartColor; AWidth: Single);
  begin
    if Length(ATrace.XBands) = 0 then
    begin
      if AFill then
      begin
        ACanvas.FillPath(ADefault);
      end
      else
      begin
        ACanvas.StrokePath(ADefault, AWidth);
      end;

      Exit;
    end;

    // 경계 픽셀 수집: plot 좌/우 + 각 밴드의 XMin/XMax
    var LEdges: TArray<Single> := [ACtx.PlotRect.Left, ACtx.PlotRect.Right];
    for var B in ATrace.XBands do
    begin
      LEdges := LEdges + [ACtx.XScale.Map(B.XMin), ACtx.XScale.Map(B.XMax)];
    end;

    TArray.Sort<Single>(LEdges);

    for var I := 0 to High(LEdges) - 1 do
    begin
      var LP0 := Max(ACtx.PlotRect.Left, LEdges[I]);
      var LP1 := Min(ACtx.PlotRect.Right, LEdges[I + 1]);
      if LP1 <= LP0 + 0.01 then
      begin
        Continue;
      end;

      // 구간 중앙이 속한 밴드로 색 결정(없으면 기본색)
      var LMid := (LP0 + LP1) / 2;
      var LClr := ADefault;
      for var B in ATrace.XBands do
      begin
        var LB0 := ACtx.XScale.Map(B.XMin);
        var LB1 := ACtx.XScale.Map(B.XMax);
        if LB1 < LB0 then
        begin
          var LTmp := LB0;
          LB0 := LB1;
          LB1 := LTmp;
        end;

        if (LMid >= LB0) and (LMid <= LB1) then
        begin
          LClr := B.Color;
          Break;
        end;
      end;

      ACanvas.PushClip(TRectF.Create(LP0, ACtx.PlotRect.Top, LP1, ACtx.PlotRect.Bottom));
      try
        if AFill then
        begin
          ACanvas.FillPath(LClr);
        end
        else
        begin
          ACanvas.StrokePath(LClr, AWidth);
        end;
      finally
        ACanvas.PopClip;
      end;
    end;
  end;

begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHorz := ATrace.Orientation = cpoHorizontal;
  // 세로: baseline 은 수평선 y=Map(0). 가로: baseline 은 수직선 x=Map(0).
  var LBaseY := ACtx.YScale.Map(0);
  var LBaseX := ACtx.XScale.Map(0);

  // 연속 유효 구간마다 폴리곤(라인 + baseline 복귀)을 채운다
  var LStart := 0;
  while LStart < LCount do
  begin
    if IsNan(ATrace.X[LStart]) or IsNan(ATrace.Y[LStart]) then
    begin
      Inc(LStart);
      Continue;
    end;

    var LEnd := LStart;
    while (LEnd + 1 < LCount)
      and not IsNan(ATrace.X[LEnd + 1]) and not IsNan(ATrace.Y[LEnd + 1]) do
    begin
      Inc(LEnd);
    end;

    if LEnd > LStart then
    begin
      // 채움 폴리곤 — baseline 앵커는 방향에 따라 다름.
      // per-point Base(밴드) 가 있으면(세로) 하단을 Base 곡선으로 되돌아간다.
      var LBand := (not LHorz) and (Length(ATrace.Base) >= LCount);

      // 상단(데이터) 곡선의 픽셀 점들 — 채움·외곽선에서 공유(smooth 시 곡선).
      var LTop: TArray<TPointF>;
      SetLength(LTop, LEnd - LStart + 1);
      for var I := LStart to LEnd do
      begin
        LTop[I - LStart] := PointF(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]));
      end;

      ACanvas.BeginPath;
      if LHorz then
      begin
        ACanvas.MoveTo(LBaseX, ACtx.YScale.Map(ATrace.Y[LStart]));
      end
      else
      if LBand then
      begin
        ACanvas.MoveTo(ACtx.XScale.Map(ATrace.X[LStart]), ACtx.YScale.Map(ATrace.Base[LStart]));
      end
      else
      begin
        ACanvas.MoveTo(ACtx.XScale.Map(ATrace.X[LStart]), LBaseY);
      end;

      ACanvas.LineTo(LTop[0].X, LTop[0].Y);   // 좌측 모서리 → 첫 상단점
      PolyTo(LTop);                            // 상단 곡선(smooth 시)

      if LHorz then
      begin
        ACanvas.LineTo(LBaseX, ACtx.YScale.Map(ATrace.Y[LEnd]));
      end
      else
      if LBand then
      begin
        for var I := LEnd downto LStart do
        begin
          ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Base[I]));
        end;
      end
      else
      begin
        ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[LEnd]), LBaseY);
      end;

      ACanvas.ClosePath;
      if ATrace.Fill.Gradient and (Length(ATrace.XBands) = 0) then
      begin
        // 위(곡선 정점)→아래(baseline) 세로 그라디언트.
        var LTopY := LBaseY;
        var LBotY := LBaseY;
        for var I := LStart to LEnd do
        begin
          var LYp := ACtx.YScale.Map(ATrace.Y[I]);
          if LYp < LTopY then
          begin
            LTopY := LYp;
          end;
        end;

        ACanvas.FillPathGradient(ATrace.Fill.Color, ATrace.Fill.Color2,
          TRectF.Create(0, LTopY, 1, LBotY), True);
      end
      else
      begin
        BandedPaint(True, ATrace.Fill.Color, 0);
      end;

      // 윤곽선 (상단 곡선 동일)
      ACanvas.BeginPath;
      ACanvas.MoveTo(LTop[0].X, LTop[0].Y);
      PolyTo(LTop);
      BandedPaint(False, ATrace.Line.Color, ATrace.Line.Width);
    end;

    LStart := LEnd + 1;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('area', TChartAreaRenderer.Create,
    [cptFilledSwatch, cptAbsoluteBase]);

end.
