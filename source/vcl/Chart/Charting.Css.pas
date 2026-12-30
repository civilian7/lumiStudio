/// <summary>Mini CSS stylesheet parser: interprets the layout.Css string and applies it to figure model fields
/// (title, subtitle, axis titles and labels, background). Supports only a very simple subset based on selectors and
/// declarations (no nesting, inheritance or precedence).</summary>
unit Charting.Css;

interface

{$REGION 'uses'}
uses
  Charting.Figure;
{$ENDREGION}

/// <summary>Interprets a CSS stylesheet string and applies it to the figure's model fields (title, subtitle, axis
/// titles and labels, background). Supported selectors: .title .subtitle .axis-title .axis-label .plot .paper (+
/// direction-specific .x-axis-title/.y-axis-title/.x-axis-label/.y-axis-label). Supported properties: color,
/// background-color, font-family, font-size, font-weight. Unknown selectors and properties are silently ignored
/// (forward compatibility).</summary>
/// <param name="ACss">CSS stylesheet string. Does nothing if empty.</param>
/// <param name="AFigure">The figure to apply the style to.</param>
procedure ApplyCss(const ACss: string; AFigure: TChartFigure);

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.Generics.Collections,
  Charting.Types,
  Charting.Color;
{$ENDREGION}

type
  // 파싱된 CSS 선언 블록 하나 — 속성명(소문자) → 원본 값 문자열
  TChartCssDecl = TDictionary<string, string>;

// '/* ... */' 블록 주석 전부 제거. 닫히지 않은 주석은 끝까지 버린다.
// 주석마다 문자열을 다시 잇지 않고 남길 조각만 한 번씩 붙인다(주석 수에 비례하는 복사 반복 회피).
function StripCssComments(const ACss: string): string;
begin
  var LStart := ACss.IndexOf('/*');
  if LStart < 0 then
  begin
    Exit(ACss);
  end;

  var LSb := TStringBuilder.Create(Length(ACss));
  try
    var LPos := 0;
    while LStart >= 0 do
    begin
      LSb.Append(ACss, LPos, LStart - LPos);
      var LEnd := ACss.IndexOf('*/', LStart + 2);
      if LEnd < 0 then
      begin
        LPos := Length(ACss);
        Break;
      end;

      LPos := LEnd + 2;
      LStart := ACss.IndexOf('/*', LPos);
    end;

    if LPos < Length(ACss) then
    begin
      LSb.Append(ACss, LPos, Length(ACss) - LPos);
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

// 앞뒤 따옴표(' 또는 ") 제거
function TrimQuotes(const AValue: string): string;
begin
  Result := Trim(AValue);
  if Length(Result) >= 2 then
  begin
    var LFirst := Result.Chars[0];
    var LLast := Result.Chars[Length(Result) - 1];
    if ((LFirst = '''') and (LLast = '''')) or ((LFirst = '"') and (LLast = '"')) then
    begin
      Result := Result.Substring(1, Length(Result) - 2);
    end;
  end;
end;

// color/background-color 값 파싱 — 실패 시 ADefault 유지
function ParseCssColor(const AValue: string; ADefault: TChartColor): TChartColor;
begin
  Result := ParseColor(AValue, ADefault);
end;

// 길이 값 파싱 — 'px'/'pt' 접미어 제거, 로케일 무관 숫자 파싱(콤마→점).
// 주의: CSS 는 바깥 입력이다. 'nan'·'1e30'·음수가 그대로 글꼴 크기로 가면 텍스트 형식을 만들 때
//   실패한다. [AMin, AMax] 밖이거나 비유한이면 ADefault 를 그대로 둔다.
function ParseCssLength(const AValue: string; ADefault, AMin, AMax: Single): Single;
begin
  var LText := Trim(AValue).Replace(',', '.');
  if LText.EndsWith('px') or LText.EndsWith('pt') then
  begin
    LText := LText.Substring(0, Length(LText) - 2);
  end;

  var LValue: Double;
  if not TryStrToFloat(Trim(LText), LValue, TFormatSettings.Invariant) then
  begin
    Exit(ADefault);
  end;

  if IsNan(LValue) or (LValue < AMin) or (LValue > AMax) then
  begin
    Exit(ADefault);
  end;

  Result := LValue;
end;

// font-size — 0 보다 크고 1000 이하
function ParseCssFontSize(const AValue: string; ADefault: Single): Single;
begin
  Result := ParseCssLength(AValue, ADefault, 0.01, 1000);
end;

// font-weight 값 파싱 — 'bold' 또는 숫자 600 이상이면 True
function ParseCssWeight(const AValue: string): Boolean;
begin
  var LText := LowerCase(Trim(AValue));
  if LText = 'bold' then
  begin
    Exit(True);
  end;

  var LNum: Integer;
  if TryStrToInt(LText, LNum) then
  begin
    Exit(LNum >= 600);
  end;

  Result := False;
end;

// .title 셀렉터 선언을 layout 제목 필드에 적용
procedure ApplyTitleProps(ADecl: TChartCssDecl; AFigure: TChartFigure);
begin
  var LValue: string;
  if ADecl.TryGetValue('color', LValue) then
  begin
    AFigure.Layout.TitleColor := ParseCssColor(LValue, AFigure.Layout.TitleColor);
  end;

  if ADecl.TryGetValue('font-family', LValue) then
  begin
    AFigure.Layout.TitleFontName := TrimQuotes(LValue);
  end;

  if ADecl.TryGetValue('font-size', LValue) then
  begin
    AFigure.Layout.TitleFontSize := ParseCssFontSize(LValue, AFigure.Layout.TitleFontSize);
  end;

  if ADecl.TryGetValue('font-weight', LValue) then
  begin
    AFigure.Layout.TitleBold := ParseCssWeight(LValue);
  end;
end;

// .subtitle 셀렉터 선언을 layout 부제 필드에 적용
procedure ApplySubtitleProps(ADecl: TChartCssDecl; AFigure: TChartFigure);
begin
  var LValue: string;
  if ADecl.TryGetValue('color', LValue) then
  begin
    AFigure.Layout.SubtitleColor := ParseCssColor(LValue, AFigure.Layout.SubtitleColor);
  end;

  if ADecl.TryGetValue('font-family', LValue) then
  begin
    AFigure.Layout.SubtitleFontName := TrimQuotes(LValue);
  end;

  if ADecl.TryGetValue('font-size', LValue) then
  begin
    AFigure.Layout.SubtitleFontSize := ParseCssFontSize(LValue, AFigure.Layout.SubtitleFontSize);
  end;
end;

// .axis-title / .x-axis-title / .y-axis-title 선언을 단일 축의 제목 필드에 적용
procedure ApplyAxisTitleProps(ADecl: TChartCssDecl; AAxis: TChartAxisSpec);
begin
  var LValue: string;
  if ADecl.TryGetValue('color', LValue) then
  begin
    AAxis.TitleColor := ParseCssColor(LValue, AAxis.TitleColor);
  end;

  if ADecl.TryGetValue('font-family', LValue) then
  begin
    AAxis.TitleFontName := TrimQuotes(LValue);
  end;

  if ADecl.TryGetValue('font-size', LValue) then
  begin
    AAxis.TitleFontSize := ParseCssFontSize(LValue, AAxis.TitleFontSize);
  end;

  if ADecl.TryGetValue('font-weight', LValue) then
  begin
    AAxis.TitleBold := ParseCssWeight(LValue);
  end;
end;

// .axis-label / .x-axis-label / .y-axis-label 선언을 단일 축의 라벨 필드에 적용
procedure ApplyAxisLabelProps(ADecl: TChartCssDecl; AAxis: TChartAxisSpec);
begin
  var LValue: string;
  if ADecl.TryGetValue('color', LValue) then
  begin
    AAxis.LabelColor := ParseCssColor(LValue, AAxis.LabelColor);
  end;

  if ADecl.TryGetValue('font-family', LValue) then
  begin
    AAxis.LabelFontName := TrimQuotes(LValue);
  end;

  if ADecl.TryGetValue('font-size', LValue) then
  begin
    AAxis.LabelFontSize := ParseCssFontSize(LValue, AAxis.LabelFontSize);
  end;

  if ADecl.TryGetValue('font-weight', LValue) then
  begin
    AAxis.LabelBold := ParseCssWeight(LValue);
  end;
end;

// .legend 셀렉터 — 범례 글자색·글꼴·테두리(색/두께)
procedure ApplyLegendProps(ADecl: TChartCssDecl; AFigure: TChartFigure);
begin
  var LValue: string;
  if ADecl.TryGetValue('color', LValue) then
  begin
    AFigure.Layout.LegendColor := ParseCssColor(LValue, AFigure.Layout.LegendColor);
  end;

  if ADecl.TryGetValue('font-family', LValue) then
  begin
    AFigure.Layout.LegendFontName := TrimQuotes(LValue);
  end;

  if ADecl.TryGetValue('font-size', LValue) then
  begin
    AFigure.Layout.LegendFontSize := ParseCssFontSize(LValue, AFigure.Layout.LegendFontSize);
  end;

  if ADecl.TryGetValue('border-color', LValue) then
  begin
    AFigure.Layout.LegendBorderColor := ParseCssColor(LValue, AFigure.Layout.LegendBorderColor);
  end;

  if ADecl.TryGetValue('border-width', LValue) then
  begin
    AFigure.Layout.LegendBorderWidth := ParseCssLength(LValue, AFigure.Layout.LegendBorderWidth, 0, 100);
  end;
end;

// 셀렉터 하나(소문자·trim 완료)를 대상 필드에 매핑해 선언을 적용
procedure ApplySelector(const ASelector: string; ADecl: TChartCssDecl; AFigure: TChartFigure);
begin
  if ASelector = '.title' then
  begin
    ApplyTitleProps(ADecl, AFigure);
  end
  else
  if ASelector = '.subtitle' then
  begin
    ApplySubtitleProps(ADecl, AFigure);
  end
  else
  if ASelector = '.axis-title' then
  begin
    ApplyAxisTitleProps(ADecl, AFigure.Layout.XAxis);
    ApplyAxisTitleProps(ADecl, AFigure.Layout.XAxisTop);
    ApplyAxisTitleProps(ADecl, AFigure.Layout.YAxis);
    ApplyAxisTitleProps(ADecl, AFigure.Layout.YAxisRight);
  end
  else
  if ASelector = '.axis-label' then
  begin
    ApplyAxisLabelProps(ADecl, AFigure.Layout.XAxis);
    ApplyAxisLabelProps(ADecl, AFigure.Layout.XAxisTop);
    ApplyAxisLabelProps(ADecl, AFigure.Layout.YAxis);
    ApplyAxisLabelProps(ADecl, AFigure.Layout.YAxisRight);
  end
  else
  if ASelector = '.x-axis-title' then
  begin
    ApplyAxisTitleProps(ADecl, AFigure.Layout.XAxis);
    ApplyAxisTitleProps(ADecl, AFigure.Layout.XAxisTop);
  end
  else
  if ASelector = '.y-axis-title' then
  begin
    ApplyAxisTitleProps(ADecl, AFigure.Layout.YAxis);
    ApplyAxisTitleProps(ADecl, AFigure.Layout.YAxisRight);
  end
  else
  if ASelector = '.x-axis-label' then
  begin
    ApplyAxisLabelProps(ADecl, AFigure.Layout.XAxis);
    ApplyAxisLabelProps(ADecl, AFigure.Layout.XAxisTop);
  end
  else
  if ASelector = '.y-axis-label' then
  begin
    ApplyAxisLabelProps(ADecl, AFigure.Layout.YAxis);
    ApplyAxisLabelProps(ADecl, AFigure.Layout.YAxisRight);
  end
  else
  if ASelector = '.plot' then
  begin
    var LValue: string;
    if ADecl.TryGetValue('background-color', LValue) then
    begin
      AFigure.Layout.PlotColor := ParseCssColor(LValue, AFigure.Layout.PlotColor);
    end;
  end
  else
  if ASelector = '.paper' then
  begin
    var LValue: string;
    if ADecl.TryGetValue('background-color', LValue) then
    begin
      AFigure.Layout.PaperColor := ParseCssColor(LValue, AFigure.Layout.PaperColor);
    end;
  end
  else
  if ASelector = '.legend' then
  begin
    ApplyLegendProps(ADecl, AFigure);
  end;

  // 그 외 셀렉터는 미지원 — 향후 호환을 위해 조용히 무시
end;

procedure ApplyCss(const ACss: string; AFigure: TChartFigure);
begin
  if ACss.Trim = '' then
  begin
    Exit;
  end;

  var LNoComments := StripCssComments(ACss);

  // '}' 기준으로 규칙 분리 — 각 규칙은 'selectorList { declarations'
  for var LRule in LNoComments.Split(['}']) do
  begin
    var LOpenPos := LRule.IndexOf('{');
    if LOpenPos < 0 then
    begin
      Continue;
    end;

    var LSelectorPart := Trim(LRule.Substring(0, LOpenPos));
    var LBody := Trim(LRule.Substring(LOpenPos + 1));
    if (LSelectorPart = '') or (LBody = '') then
    begin
      Continue;
    end;

    var LDecl := TChartCssDecl.Create;
    try
      for var LDeclText in LBody.Split([';']) do
      begin
        var LColonPos := LDeclText.IndexOf(':');
        if LColonPos < 0 then
        begin
          Continue;
        end;

        var LProp := LowerCase(Trim(LDeclText.Substring(0, LColonPos)));
        var LVal := Trim(LDeclText.Substring(LColonPos + 1));
        if LProp <> '' then
        begin
          LDecl.AddOrSetValue(LProp, LVal);
        end;
      end;

      for var LSel in LSelectorPart.Split([',']) do
      begin
        ApplySelector(LowerCase(Trim(LSel)), LDecl, AFigure);
      end;
    finally
      LDecl.Free;
    end;
  end;
end;

end.
