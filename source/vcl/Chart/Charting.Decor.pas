/// <summary>Non-plot decoration renderer: visualMap piecewise legend, title/subtitle, toolbox icons, graphic
/// elements. Moved unchanged from TChartPipeline.RenderPlot (no logic change). The pipeline injects the placement
/// references (rect, band top, margins).</summary>
unit Charting.Decor;

interface

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types,
  Charting.Figure,
  Vcl.Canvas;
{$ENDREGION}

/// <summary>visualMap piecewise legend: color swatch + label at the top right (higher ranges on top).</summary>
procedure DrawVisualMapPieces(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; ATitleBandTop: Single);

/// <summary>Height of the title/subtitle band (px): measured with the real font heights, 0 if there is no title.
/// TitleTop is not included.</summary>
function TitleBandHeight(const ACanvas: TCanvasBase; ALayout: TChartLayout): Single;

/// <summary>Title/subtitle: aligned in the top band (centered by default).</summary>
procedure DrawTitle(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginLeft, ATitleBandTop: Single); overload;
/// <summary>Draws the title and subtitle and returns where the text was placed (an empty rectangle if none): used
/// for picking by clicking.</summary>
procedure DrawTitle(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginLeft, ATitleBandTop: Single; out ATitleRect, ASubtitleRect: TRectF); overload;

/// <summary>toolbox tool icons: static stroke glyphs at the top right of the plot (ECharts toolbox). Placed right to
/// left.</summary>
procedure DrawToolbox(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginRight, ATitleBandTop: Single);

/// <summary>graphic elements: text blocks or rotated ribbons at arbitrary positions (above everything).</summary>
procedure DrawGraphics(const ACanvas: TCanvasBase; ALayout: TChartLayout; const ABase: TRectF);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Color;
{$ENDREGION}

procedure DrawVisualMapPieces(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; ATitleBandTop: Single);
begin
  if Length(ALayout.VisualMapPieces) = 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(ALayout.XAxis.LabelFontName, 9);
  var LSwW: Single := 22;
  var LSwH: Single := 14;
  var LRowH: Single := 20;
  var LVMRight := ABase.Right - 10;
  var LVMTop := ATitleBandTop + 24;
  for var I := 0 to High(ALayout.VisualMapPieces) do
  begin
    var LP := ALayout.VisualMapPieces[I];
    var LRowY := LVMTop + I * LRowH;
    ACanvas.FillRect(TRectF.Create(LVMRight - LSwW, LRowY, LVMRight, LRowY + LSwH), LP.Color);
    ACanvas.DrawText(LP.Text, LVMRight - LSwW - 6, LRowY, ALayout.LabelColor, ctaRight);
  end;
end;

function TitleBandHeight(const ACanvas: TCanvasBase; ALayout: TChartLayout): Single;
begin
  if ALayout.Title = '' then
  begin
    Exit(0);
  end;

  // 고정값 대신 실제 글꼴 높이 — CSS 로 글꼴이 커져도 아래(상단 축 제목 등)와 겹치지 않는다.
  ACanvas.SetFont(ALayout.TitleFontName, ALayout.TitleFontSize, ALayout.TitleBold);
  Result := ACanvas.MeasureText('0').Height + 4;
  if ALayout.Subtitle <> '' then
  begin
    ACanvas.SetFont(ALayout.SubtitleFontName, ALayout.SubtitleFontSize, False);
    Result := Result + ACanvas.MeasureText('0').Height + ALayout.TitleItemGap;
  end;

  Result := Result + 8;
end;

procedure DrawTitle(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginLeft, ATitleBandTop: Single);
begin
  var LTitleRect, LSubtitleRect: TRectF;
  DrawTitle(ACanvas, ALayout, ABase, AMarginLeft, ATitleBandTop, LTitleRect, LSubtitleRect);
end;

procedure DrawTitle(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginLeft, ATitleBandTop: Single; out ATitleRect, ASubtitleRect: TRectF);

  // 글이 놓인 자리: 정렬에 따라 LTX 가 왼쪽 끝, 가운데, 오른쪽 끝이다
  function PlaceOf(const AText: string; AX, AY: Single): TRectF;
  begin
    var LSize := ACanvas.MeasureText(AText);
    var LLeft := AX;
    case ALayout.TitleAlign of
      ctaLeft: ;
      ctaRight: LLeft := AX - LSize.Width;
    else
      LLeft := AX - LSize.Width * 0.5;
    end;

    Result := TRectF.Create(LLeft, AY, LLeft + LSize.Width, AY + LSize.Height);
  end;

begin
  ATitleRect := Default(TRectF);
  ASubtitleRect := Default(TRectF);
  if ALayout.Title = '' then
  begin
    Exit;
  end;

  var LTX: Single;
  case ALayout.TitleAlign of
    ctaLeft:  LTX := ABase.Left + AMarginLeft;
    ctaRight: LTX := ABase.Right - 10;
  else
    LTX := ABase.Left + ABase.Width * 0.5;
  end;

  ACanvas.SetFont(ALayout.TitleFontName, ALayout.TitleFontSize, ALayout.TitleBold);
  ACanvas.DrawText(ALayout.Title, LTX, ATitleBandTop + 2, ALayout.TitleColor, ALayout.TitleAlign);
  ATitleRect := PlaceOf(ALayout.Title, LTX, ATitleBandTop + 2);
  // 부제 Y 는 실제 제목 높이 아래로 — CSS 로 제목 글꼴이 커져도 겹치지 않게 측정값 사용.
  var LTitleTextH := ACanvas.MeasureText('0').Height;
  if ALayout.Subtitle <> '' then
  begin
    ACanvas.SetFont(ALayout.SubtitleFontName, ALayout.SubtitleFontSize, False);
    ACanvas.DrawText(ALayout.Subtitle, LTX, ATitleBandTop + 2 + LTitleTextH + ALayout.TitleItemGap, ALayout.SubtitleColor, ALayout.TitleAlign);
    ASubtitleRect := PlaceOf(ALayout.Subtitle, LTX, ATitleBandTop + 2 + LTitleTextH + ALayout.TitleItemGap);
  end;
end;

procedure DrawToolbox(const ACanvas: TCanvasBase; ALayout: TChartLayout;
  const ABase: TRectF; AMarginRight, ATitleBandTop: Single);
begin
  if Length(ALayout.ToolboxTools) = 0 then
  begin
    Exit;
  end;

  var LIcS: Single := 15;
  var LIcColor := Argb($FF6E7079);
  var LIcY := ATitleBandTop + 3;
  var LIcX := ABase.Right - AMarginRight - LIcS;
  for var LTi := High(ALayout.ToolboxTools) downto 0 do
  begin
    var LTool := LowerCase(ALayout.ToolboxTools[LTi]);
    if LTool = 'datazoom' then
    begin
      // 영역줌 — 사각 선택 박스 + 우하단 대각 핸들
      ACanvas.BeginPath;
      ACanvas.MoveTo(LIcX, LIcY);
      ACanvas.LineTo(LIcX + LIcS * 0.68, LIcY);
      ACanvas.LineTo(LIcX + LIcS * 0.68, LIcY + LIcS * 0.68);
      ACanvas.LineTo(LIcX, LIcY + LIcS * 0.68);
      ACanvas.ClosePath;
      ACanvas.StrokePath(LIcColor, 1.3);
      ACanvas.DrawLine(LIcX + LIcS * 0.5, LIcY + LIcS * 0.5, LIcX + LIcS, LIcY + LIcS, LIcColor, 1.6);
    end
    else
    if LTool = 'restore' then
    begin
      // 새로고침 — 원호 근사(40°~320°) + 화살촉
      ACanvas.BeginPath;
      for var LK := 0 to 14 do
      begin
        var LArcA := DegToRad(40 + LK / 14 * 280);
        var LArcX := LIcX + LIcS * 0.5 + Cos(LArcA) * LIcS * 0.42;
        var LArcY := LIcY + LIcS * 0.5 - Sin(LArcA) * LIcS * 0.42;
        if LK = 0 then
        begin
          ACanvas.MoveTo(LArcX, LArcY);
        end
        else
        begin
          ACanvas.LineTo(LArcX, LArcY);
        end;
      end;

      ACanvas.StrokePath(LIcColor, 1.3);
      var LEndA := DegToRad(40);
      var LArrX := LIcX + LIcS * 0.5 + Cos(LEndA) * LIcS * 0.42;
      var LArrY := LIcY + LIcS * 0.5 - Sin(LEndA) * LIcS * 0.42;
      ACanvas.DrawLine(LArrX, LArrY, LArrX - LIcS * 0.2, LArrY - LIcS * 0.02, LIcColor, 1.3);
      ACanvas.DrawLine(LArrX, LArrY, LArrX - LIcS * 0.02, LArrY - LIcS * 0.22, LIcColor, 1.3);
    end
    else
    if LTool = 'saveasimage' then
    begin
      // 이미지 저장 — 다운로드 화살표 + 바닥선
      ACanvas.DrawLine(LIcX + LIcS * 0.5, LIcY, LIcX + LIcS * 0.5, LIcY + LIcS * 0.6, LIcColor, 1.4);
      ACanvas.DrawLine(LIcX + LIcS * 0.5, LIcY + LIcS * 0.6, LIcX + LIcS * 0.28, LIcY + LIcS * 0.38, LIcColor, 1.4);
      ACanvas.DrawLine(LIcX + LIcS * 0.5, LIcY + LIcS * 0.6, LIcX + LIcS * 0.72, LIcY + LIcS * 0.38, LIcColor, 1.4);
      ACanvas.DrawLine(LIcX + LIcS * 0.14, LIcY + LIcS * 0.86, LIcX + LIcS * 0.86, LIcY + LIcS * 0.86, LIcColor, 1.4);
    end
    else
    if LTool = 'dataview' then
    begin
      // 데이터 보기 — 문서 + 글줄 세 개
      ACanvas.StrokeRect(TRectF.Create(LIcX + LIcS * 0.14, LIcY, LIcX + LIcS * 0.86, LIcY + LIcS), LIcColor, 1.3);
      for var LRow := 1 to 3 do
      begin
        var LRowY := LIcY + LIcS * 0.25 * LRow;
        ACanvas.DrawLine(LIcX + LIcS * 0.32, LRowY, LIcX + LIcS * 0.68, LRowY, LIcColor, 1.2);
      end;
    end
    else
    if LTool = 'magictype' then
    begin
      // 차트 종류 전환 — 높이가 다른 막대 세 개
      ACanvas.StrokeRect(TRectF.Create(LIcX, LIcY + LIcS * 0.5, LIcX + LIcS * 0.24, LIcY + LIcS), LIcColor, 1.3);
      ACanvas.StrokeRect(TRectF.Create(LIcX + LIcS * 0.38, LIcY, LIcX + LIcS * 0.62, LIcY + LIcS), LIcColor, 1.3);
      ACanvas.StrokeRect(TRectF.Create(LIcX + LIcS * 0.76, LIcY + LIcS * 0.3, LIcX + LIcS, LIcY + LIcS), LIcColor, 1.3);
    end
    else
    begin
      // 그 밖(brush, 사용자 정의 도구) — 저장으로 오해하지 않게 점 세 개
      for var LDot := 0 to 2 do
      begin
        ACanvas.FillCircle(LIcX + LIcS * (0.2 + 0.3 * LDot), LIcY + LIcS * 0.5, 1.4, LIcColor);
      end;
    end;

    LIcX := LIcX - LIcS - 12;
  end;
end;

procedure DrawGraphics(const ACanvas: TCanvasBase; ALayout: TChartLayout; const ABase: TRectF);
begin
  if Length(ALayout.Graphics) = 0 then
  begin
    Exit;
  end;

  for var LGr in ALayout.Graphics do
  begin
    ACanvas.SetFont(ALayout.XAxis.LabelFontName, LGr.FontSize, LGr.FontBold);
    // 불투명도 — 색 알파에 곱한다.
    var LGColor := DimAlpha(LGr.Color, LGr.Opacity);
    var LGBg := DimAlpha(LGr.BgColor, LGr.Opacity);
    var LGBorder := DimAlpha(LGr.BorderColor, LGr.Opacity);
    var LAx := ABase.Left + LGr.X01 * ABase.Width;
    var LAy := ABase.Top + LGr.Y01 * ABase.Height;
    // CRLF 를 한 줄바꿈으로 — #10·#13 을 따로 가르면 CRLF 마다 빈 줄이 하나 더 생긴다.
    var LLines := LGr.Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    var LLineH := ACanvas.MeasureText('Ag').Height + 2;

    if LGr.RotationDeg = 0 then
    begin
      // 텍스트 블록 — 배경 사각형 + 여러 줄.
      var LMaxW: Single := 0;
      for var LLn in LLines do
      begin
        LMaxW := Max(LMaxW, ACanvas.MeasureText(LLn).Width);
      end;

      var LBlockH := LLineH * Length(LLines);
      var LBoxL := LAx;
      if LGr.HAlign = ctaCenter then
      begin
        LBoxL := LAx - LMaxW / 2;
      end
      else
      if LGr.HAlign = ctaRight then
      begin
        LBoxL := LAx - LMaxW;
      end;

      var LBoxT := LAy - LBlockH / 2;
      if LGr.HasBg then
      begin
        ACanvas.FillRect(TRectF.Create(LBoxL - 6, LBoxT - 4, LBoxL + LMaxW + 6, LBoxT + LBlockH + 4), LGBg);
        ACanvas.StrokeRect(TRectF.Create(LBoxL - 6, LBoxT - 4, LBoxL + LMaxW + 6, LBoxT + LBlockH + 4), LGBorder, 1);
      end;

      for var I := 0 to High(LLines) do
      begin
        ACanvas.DrawText(LLines[I], LBoxL, LBoxT + I * LLineH, LGColor, ctaLeft);
      end;
    end
    else
    begin
      // 회전 리본 — 회전 배경(경로) + 회전 텍스트.
      var LTW := ACanvas.MeasureText(LGr.Text).Width;
      var LRad := LGr.RotationDeg * Pi / 180;
      var LCos := Cos(LRad);
      var LSin := Sin(LRad);
      if LGr.HasBg then
      begin
        var LHW := LTW / 2 + 20;
        var LHH := LLineH / 2 + 3;
        var LCx: array[0..3] of Single;
        var LCy: array[0..3] of Single;
        LCx[0] := -LHW; LCy[0] := -LHH;
        LCx[1] := LHW;  LCy[1] := -LHH;
        LCx[2] := LHW;  LCy[2] := LHH;
        LCx[3] := -LHW; LCy[3] := LHH;
        // 앵커 중심으로 사각형 4모서리 회전.
        ACanvas.BeginPath;
        for var K := 0 to 3 do
        begin
          var LRx := LAx + LCx[K] * LCos - LCy[K] * LSin;
          var LRy := LAy + LCx[K] * LSin + LCy[K] * LCos;
          if K = 0 then
          begin
            ACanvas.MoveTo(LRx, LRy);
          end
          else
          begin
            ACanvas.LineTo(LRx, LRy);
          end;
        end;

        ACanvas.ClosePath;
        ACanvas.FillPath(LGBg);
      end;

      ACanvas.DrawText(LGr.Text, LAx, LAy - LLineH / 2, LGColor, ctaCenter, LGr.RotationDeg);
    end;
  end;
end;

end.
