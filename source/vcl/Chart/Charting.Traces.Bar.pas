/// <summary>bar trace renderer: vertical bars from the y=0 baseline to each value.
/// The bar width is 80% of the minimum spacing of adjacent X. Self-registers as 'bar' in initialization.</summary>
unit Charting.Traces.Bar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'bar' trace renderer. Draws bars from the baseline to the value.</summary>
  TChartBarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws the bars. If horizontal (cpoHorizontal), Y is the position and X the value.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.Math,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartBarRenderer'}
// 막대 사각형(ARect)을 반복 심볼로 채운다(픽토그램). ARect 로 클립해 상단 심볼이 값 높이에서 잘린다.
procedure DrawPictorial(const ACanvas: TCanvasBase; const ARect: TRectF;
  ASymbol: TChartPictorialSymbol; AColor: TChartColor);
begin
  var LW := ARect.Width;
  if LW <= 0 then
  begin
    Exit;
  end;

  var LCellH := LW * 1.15;          // 셀 높이(세로 간격 포함)
  if LCellH < 3 then
  begin
    LCellH := 3;
  end;

  var LGap := LW * 0.12;
  var LR := (LW * 0.5) - LGap;      // 심볼 반경
  if LR < 1 then
  begin
    LR := 1;
  end;

  var LCx := (ARect.Left + ARect.Right) * 0.5;

  ACanvas.PushClip(ARect);
  try
    var LCy := ARect.Bottom - LCellH * 0.5;
    while LCy > ARect.Top - LCellH do
    begin
      case ASymbol of
        pbsCircle:
          begin
            ACanvas.FillCircle(LCx, LCy, LR, AColor);
          end;
        pbsRoundRect:
          begin
            ACanvas.FillRect(TRectF.Create(LCx - LR, LCy - LR, LCx + LR, LCy + LR), AColor);
          end;
        pbsDiamond:
          begin
            ACanvas.BeginPath;
            ACanvas.MoveTo(LCx, LCy - LR);
            ACanvas.LineTo(LCx + LR, LCy);
            ACanvas.LineTo(LCx, LCy + LR);
            ACanvas.LineTo(LCx - LR, LCy);
            ACanvas.ClosePath;
            ACanvas.FillPath(AColor);
          end;
        pbsTriangle:
          begin
            ACanvas.BeginPath;
            ACanvas.MoveTo(LCx, LCy - LR);
            ACanvas.LineTo(LCx + LR, LCy + LR);
            ACanvas.LineTo(LCx - LR, LCy + LR);
            ACanvas.ClosePath;
            ACanvas.FillPath(AColor);
          end;
      end;

      LCy := LCy - LCellH;
    end;
  finally
    ACanvas.PopClip;
  end;
end;

{ 막대 1개(ABox)의 값 라벨을 맡긴다. AIndex=막대 번호, ACenter=막대가 선 자리의 픽셀(X 또는 Y).
  plot 밖의 막대에는 적지 않고, 일부만 보이면 보이는 부분에 맞춘다. }
procedure AddBarLabel(const ACanvas: TCanvasBase; const ACtx: TChartRenderContext; const ATrace: TChartTrace;
  AIndex: Integer; const ABox: TRectF; ACenter: Single; ABarColor: TChartColor);
const
  GAP = 4;   // 막대와 글 사이(px)
begin
  var LHorizontal := ATrace.Orientation = cpoHorizontal;
  var LValue := if LHorizontal then ATrace.X[AIndex] else ATrace.Y[AIndex];
  var LAt := if LHorizontal then ATrace.Y[AIndex] else ATrace.X[AIndex];
  var LGrows := LValue >= 0;
  if Length(ATrace.Bar.LabelValues) > 0 then
  begin
    LValue := if AIndex <= High(ATrace.Bar.LabelValues) then ATrace.Bar.LabelValues[AIndex] else NaN;
  end;

  var LPlot := ACtx.PlotRect;
  if not (IsFinite(LValue) and IsFinite(ABox.Left) and IsFinite(ABox.Right)
    and IsFinite(ABox.Top) and IsFinite(ABox.Bottom)) then
  begin
    Exit;
  end;

  var LSeen := if LHorizontal
    then (ACenter >= LPlot.Top) and (ACenter <= LPlot.Bottom) and (ABox.Right >= LPlot.Left) and (ABox.Left <= LPlot.Right)
    else (ACenter >= LPlot.Left) and (ACenter <= LPlot.Right) and (ABox.Bottom >= LPlot.Top) and (ABox.Top <= LPlot.Bottom);
  if not LSeen then
  begin
    Exit;
  end;

  var LBox := TRectF.Create(Max(ABox.Left, LPlot.Left), Max(ABox.Top, LPlot.Top),
    Min(ABox.Right, LPlot.Right), Min(ABox.Bottom, LPlot.Bottom));

  var LNew := Default(TChartTopText);
  LNew.Text := FormatFloat(if ATrace.Bar.LabelMask <> '' then ATrace.Bar.LabelMask else '0.######', LValue);
  if ATrace.Bar.LabelFormat <> '' then
  begin
    var LCategories := if LHorizontal then ACtx.YCategories else ACtx.XCategories;
    var LCategory := IndexFromValue(LAt);
    var LCategoryName := if (LCategory >= 0) and (LCategory < Length(LCategories)) then LCategories[LCategory] else '';
    LNew.Text := ATrace.Bar.LabelFormat.Replace('{c}', LNew.Text).Replace('{b}', LCategoryName).Replace('{a}', ATrace.Name);
  end;

  LNew.FontSize := ATrace.Bar.LabelFontSize;
  ACanvas.SetFont(ACtx.FontName, LNew.FontSize);
  var LTextH := ACanvas.MeasureText('Ag').Height;

  var LPosition := ATrace.Bar.LabelPosition;
  if LPosition = blpOutside then
  begin
    if LHorizontal then
    begin
      LPosition := if LGrows then blpRight else blpLeft;
    end
    else
    begin
      LPosition := if LGrows then blpTop else blpBottom;
    end;
  end;

  // 가운데가 기본이고, 자리마다 한 축만 옮긴다
  LNew.X := (LBox.Left + LBox.Right) * 0.5;
  LNew.Y := (LBox.Top + LBox.Bottom - LTextH) * 0.5;
  LNew.Align := ctaCenter;
  case LPosition of
    blpInsideTop:
      begin
        LNew.Y := LBox.Top + GAP;
      end;
    blpInsideBottom:
      begin
        LNew.Y := LBox.Bottom - GAP - LTextH;
      end;
    blpInsideLeft:
      begin
        LNew.X := LBox.Left + GAP;
        LNew.Align := ctaLeft;
      end;
    blpInsideRight:
      begin
        LNew.X := LBox.Right - GAP;
        LNew.Align := ctaRight;
      end;
    blpTop:
      begin
        LNew.Y := LBox.Top - 2 - LTextH;
      end;
    blpBottom:
      begin
        LNew.Y := LBox.Bottom + 2;
      end;
    blpLeft:
      begin
        LNew.X := LBox.Left - GAP;
        LNew.Align := ctaRight;
      end;
    blpRight:
      begin
        LNew.X := LBox.Right + GAP;
        LNew.Align := ctaLeft;
      end;
  end;

  LNew.Color := ATrace.Bar.LabelColor;
  if LNew.Color = Argb(0) then
  begin
    LNew.Color := if LPosition in [blpTop, blpBottom, blpLeft, blpRight] then ACtx.LabelColor else ContrastText(ABarColor);
  end;

  ACtx.AddTopText(LNew);
end;

{ 막대가 설 자리 - 범주 폭(ABandPx)의 80%를 BarGroupCount 로 나눈 것 중 BarGroupIndex 번째.
  결과는 범주 가운데에서의 거리(px)이고, AHalfPx 는 막대 두께의 반. 첫 자리는 왼쪽(가로 막대는 위)이다. }
function BarSlotPx(ABandPx, AWidthRatio: Single; const ACtx: TChartRenderContext; out AHalfPx: Single): Single;
begin
  var LCount := Max(1, ACtx.BarGroupCount);
  var LGroupPx := ABandPx * EnsureRange(AWidthRatio, 0.01, 1);
  var LSlotPx := LGroupPx / LCount;
  // 여럿이면 자리의 92%(막대 사이 약간의 간격), 하나면 자리 전체
  AHalfPx := Max(1, if LCount = 1 then LGroupPx * 0.5 else LSlotPx * 0.46);
  Result := (ACtx.BarGroupIndex - (LCount - 1) / 2) * LSlotPx;
end;

// 막대가 px 보다 촘촘하면 같은 px 의 막대들을 하나로 그린다 — 덮이는 막대를 하나씩 그릴 까닭이 없다.
// 막대마다 다른 것(색, 글, 무늬)이 있으면 하나씩 그린다.
function IsCrowded(const ATrace: TChartTrace; ABandPx: Single): Boolean;
begin
  Result := (ABandPx > 0) and (ABandPx < 1) and (ATrace.Bar.PictorialSymbol = pbsNone) and
    not (ATrace.Bar.ShowBackground or ATrace.Bar.ShowLabels or ATrace.Fill.Gradient) and
    (Length(ATrace.Marker.ColorArray) = 0);
end;

procedure TChartBarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHasBase := Length(ATrace.Base) >= LCount;

  if ATrace.Orientation = cpoHorizontal then
  begin
    // 가로 막대: Y=위치(범주), X=값. bottom=Base[i](기본 0) → top=Base+값, 두께는 Y 간격
    var LHalfPx: Single;
    var LBandPx := BandPx(ACtx.YScale, ATrace.Y, LCount);
    var LOffsetPx := BarSlotPx(LBandPx, ATrace.Bar.WidthRatio, ACtx, LHalfPx);
    // 세로 막대와 같다: px 보다 촘촘하면 같은 px 의 막대들을 하나로 그린다
    var LJoins := IsCrowded(ATrace, LBandPx);
    var LJoined := Default(TRectF);
    var LHasJoined := False;

    for var I := 0 to LCount - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
      begin
        Continue;
      end;

      var LBaseVal := 0.0;
      if LHasBase then
      begin
        LBaseVal := ATrace.Base[I];
      end;

      var LCy := ACtx.YScale.Map(ATrace.Y[I]) + LOffsetPx;

      // 배경 트랙 — 막대 두께로 축 전체 너비(plot 좌~우)를 칠한다(ECharts showBackground).
      if ATrace.Bar.ShowBackground then
      begin
        ACanvas.FillRect(TRectF.Create(ACtx.PlotRect.Left, LCy - LHalfPx,
          ACtx.PlotRect.Right, LCy + LHalfPx), ATrace.Bar.BackgroundColor);
      end;

      var LStartPx := BaselinePx(ACtx.XScale, LBaseVal);
      var LEndPx := ACtx.XScale.Map(LBaseVal + ATrace.X[I]);
      var LBarColor := ATrace.Fill.Color;
      if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> Argb(0)) then
      begin
        LBarColor := ATrace.Marker.ColorArray[I];
      end;

      var LRect := TRectF.Create(Min(LStartPx, LEndPx), LCy - LHalfPx, Max(LStartPx, LEndPx), LCy + LHalfPx);
      if LJoins then
      begin
        if LHasJoined and (Abs(LRect.Top - LJoined.Top) < 1) then
        begin
          LJoined.Left := Min(LJoined.Left, LRect.Left);
          LJoined.Right := Max(LJoined.Right, LRect.Right);
        end
        else
        begin
          if LHasJoined then
          begin
            ACanvas.FillRect(LJoined, ATrace.Fill.Color);
          end;

          LJoined := LRect;
          LHasJoined := True;
        end;

        Continue;
      end;

      ACanvas.FillRect(LRect, LBarColor);
      if ATrace.Bar.ShowLabels then
      begin
        AddBarLabel(ACanvas, ACtx, ATrace, I, LRect, LCy, LBarColor);
      end;
    end;

    if LHasJoined then
    begin
      ACanvas.FillRect(LJoined, ATrace.Fill.Color);
    end;

    Exit;
  end;

  // 세로 막대 (기본): X=위치, Y=값. bottom=Base[i](기본 0) → top=Base+값
  var LHalfPx: Single;
  var LBandPx := BandPx(ACtx.XScale, ATrace.X, LCount);
  var LOffsetPx := BarSlotPx(LBandPx, ATrace.Bar.WidthRatio, ACtx, LHalfPx);

  var LJoins := IsCrowded(ATrace, LBandPx);
  var LJoined := Default(TRectF);
  var LHasJoined := False;

  // 전체 데이터를 받되 가시 X 범위 밖 막대는 건너뛴다(뷰포트 스크롤 시 성능).
  var LViewMin := ACtx.XScale.DomainMin - 1;
  var LViewMax := ACtx.XScale.DomainMax + 1;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    if (ATrace.X[I] < LViewMin) or (ATrace.X[I] > LViewMax) then
    begin
      Continue;
    end;

    var LBaseVal := 0.0;
    if LHasBase then
    begin
      LBaseVal := ATrace.Base[I];
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]) + LOffsetPx;

    // 배경 트랙 — 막대 폭으로 축 전체 높이(plot 상~하)를 칠한다(ECharts showBackground).
    if ATrace.Bar.ShowBackground then
    begin
      ACanvas.FillRect(TRectF.Create(LCx - LHalfPx, ACtx.PlotRect.Top,
        LCx + LHalfPx, ACtx.PlotRect.Bottom), ATrace.Bar.BackgroundColor);
    end;

    var LBottom := BaselinePx(ACtx.YScale, LBaseVal);
    var LTop := ACtx.YScale.Map(LBaseVal + ATrace.Y[I]);
    var LRect := TRectF.Create(LCx - LHalfPx, Min(LTop, LBottom),
      LCx + LHalfPx, Max(LTop, LBottom));

    var LBarColor := ATrace.Fill.Color;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> Argb(0)) then
    begin
      LBarColor := ATrace.Marker.ColorArray[I];
    end;

    if LJoins then
    begin
      if LHasJoined and (Abs(LRect.Left - LJoined.Left) < 1) then
      begin
        LJoined.Top := Min(LJoined.Top, LRect.Top);
        LJoined.Bottom := Max(LJoined.Bottom, LRect.Bottom);
      end
      else
      begin
        if LHasJoined then
        begin
          ACanvas.FillRect(LJoined, ATrace.Fill.Color);
        end;

        LJoined := LRect;
        LHasJoined := True;
      end;

      Continue;
    end;

    if ATrace.Bar.PictorialSymbol = pbsNone then
    begin
      // itemStyle.color 가 세로 선형 그라디언트면 위→아래 2색, 아니면 단색.
      if ATrace.Fill.Gradient and (Length(ATrace.Marker.ColorArray) = 0) then
      begin
        ACanvas.FillRectGradient(LRect, ATrace.Fill.Color, ATrace.Fill.Color2, True);
      end
      else
      begin
        ACanvas.FillRect(LRect, LBarColor);
      end;
    end
    else
    begin
      DrawPictorial(ACanvas, LRect, ATrace.Bar.PictorialSymbol, LBarColor);
    end;

    if ATrace.Bar.ShowLabels then
    begin
      AddBarLabel(ACanvas, ACtx, ATrace, I, LRect, LCx, LBarColor);
    end;
  end;

  if LHasJoined then
  begin
    ACanvas.FillRect(LJoined, ATrace.Fill.Color);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('bar', TChartBarRenderer.Create,
    [cptBarLike, cptFilledSwatch]);

end.
