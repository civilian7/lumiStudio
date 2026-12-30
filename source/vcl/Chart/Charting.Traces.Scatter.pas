/// <summary>scatter trace renderer: lines/markers/lines+markers.
/// NaN breaks the line (connectgaps=False). Self-registers as 'scatter' in initialization.</summary>
unit Charting.Traces.Scatter;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>scatter trace renderer implementation.</summary>
  TChartScatterRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws continuous interval lines and markers according to the lines/markers mode. With Decimate, reduces to
/// pixel column min/max and draws.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  System.Generics.Collections,
  Charting.Types,
  Charting.Decimate,
  Charting.Traces.Common;
{$ENDREGION}

// 마커 심볼(ACX,ACY 중심, AR 반지름) 채움 + 테두리. cpssNone 은 그리지 않는다.
procedure DrawSymbol(const ACanvas: TCanvasBase; AShape: TChartSymbolShape; ACX, ACY, AR: Single;
  AFill, ABorder: TChartColor; ABorderW: Single);
begin
  case AShape of
    cpssNone:
      begin
        Exit;
      end;

    cpssCircle:
      begin
        if (ABorderW > 0) and (AFill.A < 255) then
        begin
          // 반투명 채움은 테두리 원 위에 겹치면 테두리 색이 비친다 — 테두리를 고리로 그린다.
          var LRim := Max(0.5, AR - ABorderW * 0.5);
          ACanvas.FillCircle(ACX, ACY, LRim, AFill);
          ACanvas.DrawEllipse(TRectF.Create(ACX - LRim, ACY - LRim, ACX + LRim, ACY + LRim), ABorder, ABorderW);
        end
        else
        if ABorderW > 0 then
        begin
          ACanvas.FillCircle(ACX, ACY, AR, ABorder);
          ACanvas.FillCircle(ACX, ACY, Max(0.5, AR - ABorderW), AFill);
        end
        else
        begin
          ACanvas.FillCircle(ACX, ACY, AR, AFill);
        end;
      end;

    cpssRect:
      begin
        ACanvas.FillRect(TRectF.Create(ACX - AR, ACY - AR, ACX + AR, ACY + AR), AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokeRect(TRectF.Create(ACX - AR, ACY - AR, ACX + AR, ACY + AR), ABorder, ABorderW);
        end;
      end;

    cpssRoundRect:
      begin
        ACanvas.FillRect(TRectF.Create(ACX - AR, ACY - AR, ACX + AR, ACY + AR), AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokeRect(TRectF.Create(ACX - AR, ACY - AR, ACX + AR, ACY + AR), ABorder, ABorderW);
        end;
      end;

    cpssTriangle:
      begin
        ACanvas.BeginPath;
        ACanvas.MoveTo(ACX, ACY - AR);
        ACanvas.LineTo(ACX + AR, ACY + AR * 0.72);
        ACanvas.LineTo(ACX - AR, ACY + AR * 0.72);
        ACanvas.ClosePath;
        ACanvas.FillPath(AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokePath(ABorder, ABorderW);
        end;
      end;

    cpssDiamond:
      begin
        ACanvas.BeginPath;
        ACanvas.MoveTo(ACX, ACY - AR);
        ACanvas.LineTo(ACX + AR, ACY);
        ACanvas.LineTo(ACX, ACY + AR);
        ACanvas.LineTo(ACX - AR, ACY);
        ACanvas.ClosePath;
        ACanvas.FillPath(AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokePath(ABorder, ABorderW);
        end;
      end;

    cpssPin:
      begin
        // 물방울(핀) — 끝이 아래(데이터 점)
        ACanvas.BeginPath;
        ACanvas.MoveTo(ACX, ACY + AR);
        ACanvas.BezierTo(ACX - AR * 0.9, ACY + AR * 0.2, ACX - AR, ACY - AR * 0.6, ACX, ACY - AR);
        ACanvas.BezierTo(ACX + AR, ACY - AR * 0.6, ACX + AR * 0.9, ACY + AR * 0.2, ACX, ACY + AR);
        ACanvas.ClosePath;
        ACanvas.FillPath(AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokePath(ABorder, ABorderW);
        end;
      end;

    cpssArrow:
      begin
        ACanvas.BeginPath;
        ACanvas.MoveTo(ACX, ACY - AR);
        ACanvas.LineTo(ACX + AR * 0.7, ACY + AR);
        ACanvas.LineTo(ACX, ACY + AR * 0.4);
        ACanvas.LineTo(ACX - AR * 0.7, ACY + AR);
        ACanvas.ClosePath;
        ACanvas.FillPath(AFill);
        if ABorderW > 0 then
        begin
          ACanvas.StrokePath(ABorder, ABorderW);
        end;
      end;
  end;
end;

const
  // 점이 plot 너비(px)의 이 배수를 넘으면 px 마다 솎는다
  CROWDED = 4;

{$REGION 'TChartScatterRenderer'}
procedure TChartScatterRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);

  // 연속 구간(NaN 으로 끊긴 사이)을 stroke. Decimate 면 픽셀열 min/max 다운샘플 후 그린다.
  procedure StrokeSeg(const ABuf: TArray<TPointF>; ACount: Integer);
  begin
    if ACount < 2 then
    begin
      Exit;
    end;

    var LDraw := Copy(ABuf, 0, ACount);
    if ATrace.Decimate then
    begin
      LDraw := DecimateMinMax(LDraw, Round(ACtx.PlotRect.Width));
    end
    else if ACount > ACtx.PlotRect.Width * CROWDED then
    begin
      // px 하나에 점이 여럿이면 그 px 의 처음·끝·위아래 끝만 그려도 같은 그림이다(100만 점이 12초 → 0.1초)
      var LThinned := ThinByColumn(LDraw);
      if LThinned <> nil then
      begin
        LDraw := LThinned;
      end;
    end;

    // 계단식(step) — 각 구간에 수평/수직 꺾임점 삽입.
    // 최대 3N 으로 선할당 후 인덱스 기록(루프 내 배열 연결은 점 수 제곱 복사).
    if ATrace.Step <> cpsmNone then
    begin
      var LStepped: TArray<TPointF>;
      SetLength(LStepped, Length(LDraw) * 3);
      LStepped[0] := LDraw[0];
      var LSn := 1;
      for var I := 1 to High(LDraw) do
      begin
        case ATrace.Step of
          cpsmStart:
            begin
              LStepped[LSn] := PointF(LDraw[I - 1].X, LDraw[I].Y);
              LStepped[LSn + 1] := LDraw[I];
              Inc(LSn, 2);
            end;

          cpsmEnd:
            begin
              LStepped[LSn] := PointF(LDraw[I].X, LDraw[I - 1].Y);
              LStepped[LSn + 1] := LDraw[I];
              Inc(LSn, 2);
            end;

          cpsmMiddle:
            begin
              var LXm := (LDraw[I - 1].X + LDraw[I].X) / 2;
              LStepped[LSn] := PointF(LXm, LDraw[I - 1].Y);
              LStepped[LSn + 1] := PointF(LXm, LDraw[I].Y);
              LStepped[LSn + 2] := LDraw[I];
              Inc(LSn, 3);
            end;
        end;
      end;

      SetLength(LStepped, LSn);
      LDraw := LStepped;
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(LDraw[0].X, LDraw[0].Y);
    if ATrace.Smooth and (ATrace.Step = cpsmNone) and (Length(LDraw) >= 3) then
    begin
      // Catmull-Rom → 3차 베지어. 각 구간의 제어점은 이웃 점 기울기로 산출.
      var LHigh := High(LDraw);
      for var I := 0 to LHigh - 1 do
      begin
        var LP0 := LDraw[Max(0, I - 1)];
        var LP1 := LDraw[I];
        var LP2 := LDraw[I + 1];
        var LP3 := LDraw[Min(LHigh, I + 2)];
        var LC1X := LP1.X + (LP2.X - LP0.X) / 6;
        var LC1Y := LP1.Y + (LP2.Y - LP0.Y) / 6;
        var LC2X := LP2.X - (LP3.X - LP1.X) / 6;
        var LC2Y := LP2.Y - (LP3.Y - LP1.Y) / 6;
        ACanvas.BezierTo(LC1X, LC1Y, LC2X, LC2Y, LP2.X, LP2.Y);
      end;
    end
    else
    begin
      for var I := 1 to High(LDraw) do
      begin
        ACanvas.LineTo(LDraw[I].X, LDraw[I].Y);
      end;
    end;

    if Length(ATrace.XBands) > 0 then
    begin
      // X 구간(visualMap pieces)별로 선 색을 바꿔 스트로크. 각 구간 클립 후 1회.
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

        var LMid := (LP0 + LP1) / 2;
        var LClr := ATrace.Line.Color;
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
          ACanvas.StrokePath(LClr, ATrace.Line.Width);
        finally
          ACanvas.PopClip;
        end;
      end;
    end
    else
    if ATrace.Line.Gradient then
    begin
      // 세그먼트 픽셀 bbox 로 방향 설정 — 세로(y축)/가로(x축) 선형 그라디언트 스트로크.
      var LMinX := LDraw[0].X;
      var LMaxX := LDraw[0].X;
      var LMinY := LDraw[0].Y;
      var LMaxY := LDraw[0].Y;
      for var I := 1 to High(LDraw) do
      begin
        LMinX := Min(LMinX, LDraw[I].X);
        LMaxX := Max(LMaxX, LDraw[I].X);
        LMinY := Min(LMinY, LDraw[I].Y);
        LMaxY := Max(LMaxY, LDraw[I].Y);
      end;

      ACanvas.StrokePathGradient(ATrace.Line.Color, ATrace.Line.Color2,
        TRectF.Create(LMinX, LMinY, LMaxX, LMaxY), not ATrace.Line.GradientHorizontal,
        ATrace.Line.Width);
    end
    else
    if ATrace.Line.Dash <> cpldSolid then
    begin
      ACanvas.StrokePathDashed(ATrace.Line.Color, ATrace.Line.Width, ATrace.Line.Dash = cpldDotted);
    end
    else
    begin
      ACanvas.StrokePath(ATrace.Line.Color, ATrace.Line.Width);
    end;
  end;

begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  // 선 — NaN 에서 끊는다 (connectgaps=False). 연속 구간을 버퍼에 모아 그린다.
  if ATrace.Mode in [cptmLines, cptmLinesMarkers] then
  begin
    if Length(ATrace.SegColors) >= LCount then
    begin
      // visualMap Y 값 색상 — 같은 색 연속 선분을 런으로 묶어 스트로크.
      var LI := 0;
      while LI < LCount - 1 do
      begin
        if IsNan(ATrace.X[LI]) or IsNan(ATrace.Y[LI])
          or IsNan(ATrace.X[LI + 1]) or IsNan(ATrace.Y[LI + 1]) then
        begin
          Inc(LI);
          Continue;
        end;

        var LRunColor := ATrace.SegColors[LI];
        ACanvas.BeginPath;
        ACanvas.MoveTo(ACtx.XScale.Map(ATrace.X[LI]), ACtx.YScale.Map(ATrace.Y[LI]));
        ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[LI + 1]), ACtx.YScale.Map(ATrace.Y[LI + 1]));
        var LJ := LI + 1;
        while (LJ + 1 < LCount) and not IsNan(ATrace.X[LJ + 1]) and not IsNan(ATrace.Y[LJ + 1])
          and (Cardinal(ATrace.SegColors[LJ]) = Cardinal(LRunColor)) do
        begin
          Inc(LJ);
          ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[LJ]), ACtx.YScale.Map(ATrace.Y[LJ]));
        end;

        ACanvas.StrokePath(LRunColor, ATrace.Line.Width);
        LI := LJ;
      end;
    end
    else
    begin
      var LBuf: TArray<TPointF>;
      SetLength(LBuf, LCount);
      var LK := 0;
      for var I := 0 to LCount - 1 do
      begin
        if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
        begin
          StrokeSeg(LBuf, LK);
          LK := 0;
          Continue;
        end;

        LBuf[LK] := PointF(ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]));
        Inc(LK);
      end;

      StrokeSeg(LBuf, LK);
    end;
  end;

  // 마커 (SizeArray 가 있으면 포인트별 크기 = bubble)
  if ATrace.Mode in [cptmMarkers, cptmLinesMarkers] then
  begin
    var LSizes := ATrace.Marker.SizeArray;
    var LHasSizes := Length(LSizes) >= LCount;
    var LColors := ATrace.Marker.ColorArray;
    var LHasColors := Length(LColors) >= LCount;
    for var I := 0 to LCount - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
      begin
        Continue;
      end;

      var LRadius := ATrace.Marker.Size * 0.5;
      if LHasSizes then
      begin
        LRadius := LSizes[I] * 0.5;
      end;

      // 크기 0·음수·NaN 인 거품은 그리지 않는다 — 음수 반지름을 캔버스에 넘기면 뒤집힌 원이 된다.
      if not (IsFinite(LRadius) and (LRadius > 0)) then
      begin
        Continue;
      end;

      var LColor := ATrace.Marker.Color;
      if LHasColors then
      begin
        LColor := LColors[I];
      end
      else
      if Length(ATrace.XBands) > 0 then
      begin
        // 마커도 자신의 X 가 속한 밴드 색을 따른다(선 색과 일치).
        LColor := ATrace.Line.Color;
        for var B in ATrace.XBands do
        begin
          if (ATrace.X[I] >= B.XMin) and (ATrace.X[I] <= B.XMax) then
          begin
            LColor := B.Color;
            Break;
          end;
        end;
      end;

      DrawSymbol(ACanvas, ATrace.Marker.Shape,
        ACtx.XScale.Map(ATrace.X[I]), ACtx.YScale.Map(ATrace.Y[I]), LRadius,
        LColor, ATrace.Marker.BorderColor, ATrace.Marker.BorderWidth);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('scatter', TChartScatterRenderer.Create);

end.
