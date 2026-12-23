/// <summary>bar 트레이스 렌더러 — y=0 baseline 부터 각 값까지 세로 막대.
/// 막대 폭은 인접 X 최소 간격의 80%. initialization 에서 'bar' 로 자가 등록.</summary>
unit Vcl.Chart.Traces.Bar;

interface

{$REGION 'uses'}
uses
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Render.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'bar' 트레이스 렌더러. baseline 에서 값까지 막대를 그린다.</summary>
  TChartBarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>막대를 그린다. 가로(cpoHorizontal)면 Y 가 위치, X 가 값이다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.Math,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Traces.Common;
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
  if not (CPIsFinite(LValue) and CPIsFinite(ABox.Left) and CPIsFinite(ABox.Right)
    and CPIsFinite(ABox.Top) and CPIsFinite(ABox.Bottom)) then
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
    var LCategory := CPIndexOf(LAt);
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
  if LNew.Color = SCArgb(0) then
  begin
    LNew.Color := if LPosition in [blpTop, blpBottom, blpLeft, blpRight] then ACtx.LabelColor else CPContrastText(ABarColor);
  end;

  ACtx.AddTopText(LNew);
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
    var LHalfPx := CPBandPx(ACtx.YScale, ATrace.Y, LCount) * 0.4;
    if LHalfPx < 1 then
    begin
      LHalfPx := 1;
    end;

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

      var LCy := ACtx.YScale.Map(ATrace.Y[I]);

      // 배경 트랙 — 막대 두께로 축 전체 너비(plot 좌~우)를 칠한다(ECharts showBackground).
      if ATrace.Bar.ShowBackground then
      begin
        ACanvas.FillRect(TRectF.Create(ACtx.PlotRect.Left, LCy - LHalfPx,
          ACtx.PlotRect.Right, LCy + LHalfPx), ATrace.Bar.BackgroundColor);
      end;

      var LStartPx := CPBaselinePx(ACtx.XScale, LBaseVal);
      var LEndPx := ACtx.XScale.Map(LBaseVal + ATrace.X[I]);
      var LBarColor := ATrace.Fill.Color;
      if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
      begin
        LBarColor := ATrace.Marker.ColorArray[I];
      end;

      var LRect := TRectF.Create(Min(LStartPx, LEndPx), LCy - LHalfPx, Max(LStartPx, LEndPx), LCy + LHalfPx);
      ACanvas.FillRect(LRect, LBarColor);
      if ATrace.Bar.ShowLabels then
      begin
        AddBarLabel(ACanvas, ACtx, ATrace, I, LRect, LCy, LBarColor);
      end;
    end;

    Exit;
  end;

  // 세로 막대 (기본): X=위치, Y=값. bottom=Base[i](기본 0) → top=Base+값
  // 그룹 막대: 한 범주 밴드(폭의 80%)를 BarGroupCount 슬롯으로 나눠 시리즈별로 나란히 배치.
  var LBandPx := CPBandPx(ACtx.XScale, ATrace.X, LCount);
  var LGroupN := ACtx.BarGroupCount;
  if LGroupN < 1 then
  begin
    LGroupN := 1;
  end;

  var LSlotPx := (LBandPx * 0.8) / LGroupN;
  var LHalfPx := LSlotPx * 0.46;   // 슬롯의 92% (시리즈 간 약간의 간격)
  if LGroupN = 1 then
  begin
    LHalfPx := LBandPx * 0.4;      // 단일 시리즈는 기존 폭(밴드의 80%) 유지
  end;

  if LHalfPx < 1 then
  begin
    LHalfPx := 1;
  end;

  // 슬롯 중심 오프셋(px) — 그룹의 가운데를 기준으로 좌우 배치
  var LOffsetPx := (ACtx.BarGroupIndex - (LGroupN - 1) / 2) * LSlotPx;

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

    var LBottom := CPBaselinePx(ACtx.YScale, LBaseVal);
    var LTop := ACtx.YScale.Map(LBaseVal + ATrace.Y[I]);
    var LRect := TRectF.Create(LCx - LHalfPx, Min(LTop, LBottom),
      LCx + LHalfPx, Max(LTop, LBottom));

    var LBarColor := ATrace.Fill.Color;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
    begin
      LBarColor := ATrace.Marker.ColorArray[I];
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
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('bar', TChartBarRenderer.Create,
    [cptBarLike, cptFilledSwatch]);

end.
