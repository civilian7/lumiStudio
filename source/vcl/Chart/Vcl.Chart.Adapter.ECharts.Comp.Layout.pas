/// <summary>ECharts option 어댑터 — 축 스타일·멀티그리드(서브플롯)·functionPlot 평가.
/// functionPlot 평가 훅(GCPFunctionEval)이 Vcl.Chart.Core.Json 에 있어 그 유닛을 참조한다.</summary>
unit Vcl.Chart.Adapter.ECharts.Comp.Layout;

interface

{$REGION 'uses'}
uses
  System.Json,
  Vcl.Chart.Core.Figure;
{$ENDREGION}

/// <summary>ECharts 축 객체의 제목·제목 글꼴 등 스타일을 ASpec 에 옮긴다. AObj 가 nil 이면 아무것도 하지 않는다.</summary>
procedure ApplyEChartsAxisStyle(ASpec: TChartAxisSpec; AObj: TJsonObject);
/// <summary>functionPlot 객체의 expr 을 xMin..xMax 구간에서 평가해 AX/AY 를 채운다. 평가 훅(GCPFunctionEval)이 없으면 False.
/// 주의: easing 이 있으면 expr 은 무시되고 구간은 [0,1] 로 고정된다.</summary>
function EvalFunctionPlotObj(AFP: TJsonObject; out AX, AY: TArray<Double>): Boolean;
/// <summary>grid 배열(2개 이상)을 세로 밴드 SubPlots 로 바꾸고 전역 legend 표시 여부를 정한다.
/// grid 배열이 없으면 아무것도 하지 않는다.</summary>
procedure ParseEChartsMultiGrid(AFigure: TChartFigure; ARoot: TJsonObject);
/// <summary>
///   축 객체의 min·max 를 축에 넣는다. 둘 다 있으면 고정, 하나만 있으면 다른 쪽은 <b>자동</b>이다.
/// </summary>
/// <remarks>
///   주의: 자동 쪽은 NaN 으로 표시만 해 둔다 — 데이터를 다 읽어야 정할 수 있으므로
///   변환이 끝날 때 <see cref="FinishEChartsAxisBounds"/> 가 채운다. 부르지 않으면 축이 NaN 으로 남는다.
/// </remarks>
procedure ApplyEChartsAxisBounds(ASpec: TChartAxisSpec; AObj: TJsonObject);
/// <summary>
///   ApplyEChartsAxisBounds 가 자동으로 남긴 축 끝을 트레이스 값으로 채운다. 값 축은 0 을 포함한다(ECharts scale: false).
/// </summary>
procedure FinishEChartsAxisBounds(AFigure: TChartFigure);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  System.Generics.Collections,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Core.Json.Utils,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Comp.Mark,
  Vcl.Chart.Adapter.ECharts.Comp.Decoration,
  Vcl.Chart.Core.Json;
{$ENDREGION}

procedure ApplyEChartsAxisBounds(ASpec: TChartAxisSpec; AObj: TJsonObject);
begin
  if AObj = nil then
  begin
    Exit;
  end;

  var LHasMin := AObj.Values['min'].Typ in CP_JSON_NUMERIC;
  var LHasMax := AObj.Values['max'].Typ in CP_JSON_NUMERIC;
  if not (LHasMin or LHasMax) then
  begin
    Exit;
  end;

  ASpec.AutoRange := False;
  ASpec.RangeMin := NaN;
  ASpec.RangeMax := NaN;
  if LHasMin then
  begin
    ASpec.RangeMin := AObj.Values['min'].FloatValue;
  end;

  if LHasMax then
  begin
    ASpec.RangeMax := AObj.Values['max'].FloatValue;
  end;
end;

{ 트레이스 값의 범위 — AWantY 면 Y(막대는 Base+Y 까지), 아니면 X. ARight 는 오른쪽 Y 축 트레이스만. }
procedure DataExtent(AFigure: TChartFigure; AWantY, ARight: Boolean; out ALo, AHi, APosLo: Double);
begin
  ALo := NaN;
  AHi := NaN;
  APosLo := NaN;
  for var LT in AFigure.Data do
  begin
    if AWantY and ((LT.VAxis = cvaRight) <> ARight) then
    begin
      Continue;
    end;

    var LVals := LT.X;
    if AWantY then
    begin
      LVals := LT.Y;
    end;

    // 쌓인 막대는 Base + 값이 끝이다. Base 는 값 축을 따른다 — 세로 막대는 Y, 가로 막대(AddBarH)는 X.
    var LWithBase := AWantY <> (LT.Orientation = cpoHorizontal);
    for var K := 0 to High(LVals) do
    begin
      var LV := LVals[K];
      if LWithBase and (K <= High(LT.Base)) and not IsNan(LT.Base[K]) then
      begin
        LV := LV + LT.Base[K];
      end;

      if IsNan(LV) or IsInfinite(LV) then
      begin
        Continue;
      end;

      if IsNan(ALo) or (LV < ALo) then
      begin
        ALo := LV;
      end;

      if IsNan(AHi) or (LV > AHi) then
      begin
        AHi := LV;
      end;

      if (LV > 0) and (IsNan(APosLo) or (LV < APosLo)) then
      begin
        APosLo := LV;
      end;
    end;
  end;
end;

procedure FinishOneAxis(AFigure: TChartFigure; ASpec: TChartAxisSpec; AWantY, ARight: Boolean);
begin
  if ASpec.AutoRange or not (IsNan(ASpec.RangeMin) or IsNan(ASpec.RangeMax)) then
  begin
    Exit;
  end;

  var LLo, LHi, LPosLo: Double;
  DataExtent(AFigure, AWantY, ARight, LLo, LHi, LPosLo);
  var LLog := ASpec.AxisType = cpatLog;

  if IsNan(ASpec.RangeMin) then
  begin
    if LLog then
    begin
      ASpec.RangeMin := LPosLo;
      if IsNan(LPosLo) then
      begin
        ASpec.RangeMin := ASpec.RangeMax / 10;
      end;
    end
    else
    begin
      ASpec.RangeMin := 0;
      if not IsNan(LLo) then
      begin
        ASpec.RangeMin := Min(0, LLo);
      end;
    end;
  end;

  if IsNan(ASpec.RangeMax) then
  begin
    ASpec.RangeMax := LHi;
    if not LLog and not IsNan(LHi) then
    begin
      ASpec.RangeMax := Max(0, LHi);
    end;
  end;

  // 데이터가 없거나 정한 끝을 넘으면 폭 1 을 둔다 — min = max 인 축은 그릴 수 없다.
  if IsNan(ASpec.RangeMax) or (ASpec.RangeMax <= ASpec.RangeMin) then
  begin
    ASpec.RangeMax := ASpec.RangeMin + Max(1, Abs(ASpec.RangeMin));
  end;

  if IsNan(ASpec.RangeMin) then
  begin
    ASpec.RangeMin := ASpec.RangeMax - Max(1, Abs(ASpec.RangeMax));
  end;
end;

procedure FinishEChartsAxisBounds(AFigure: TChartFigure);
begin
  FinishOneAxis(AFigure, AFigure.Layout.XAxis, False, False);
  FinishOneAxis(AFigure, AFigure.Layout.XAxisTop, False, False);
  FinishOneAxis(AFigure, AFigure.Layout.YAxis, True, False);
  FinishOneAxis(AFigure, AFigure.Layout.YAxisRight, True, True);
end;

// grid/top/bottom/height 의 '%' 문자열 → 0..1 비율. 실패 시 False.
// 축 obj → TChartAxisSpec 공통 스타일(name/minorTick/minorSplitLine) 적용.
procedure ApplyEChartsAxisStyle(ASpec: TChartAxisSpec; AObj: TJsonObject);
begin
  if AObj = nil then
  begin
    Exit;
  end;

  var LName := JStrOrDef(AObj, 'name', '');
  if LName <> '' then
  begin
    ASpec.Title := LName;
  end;

  // nameTextStyle — 축 제목 색·글꼴·크기·굵기
  if JIsObj(AObj.Values['nameTextStyle']) then
  begin
    var LNTS := JObjOrNil(AObj, 'nameTextStyle');

    var LNColor := JStrOrDef(LNTS, 'color', '');
    if LNColor <> '' then
    begin
      ASpec.TitleColor := CPParseColor(LNColor, ASpec.TitleColor);
    end;

    var LNFont := JStrOrDef(LNTS, 'fontFamily', '');
    if LNFont <> '' then
    begin
      ASpec.TitleFontName := LNFont;
    end;

    var LNSize: Double;
    if JTryNum(LNTS, 'fontSize', LNSize) then
    begin
      ASpec.TitleFontSize := LNSize;
    end;

    var LNWeightNum: Double;
    if JTryNum(LNTS, 'fontWeight', LNWeightNum) then
    begin
      ASpec.TitleBold := LNWeightNum >= 600;
    end
    else
    begin
      var LNWeight := LowerCase(JStrOrDef(LNTS, 'fontWeight', ''));
      ASpec.TitleBold := (LNWeight = 'bold') or (LNWeight = 'bolder');
    end;
  end;

  // inverse — 축 방향 반전(기존엔 우Y·멀티그리드만 읽어 메인 X/좌Y 는 무시되던 갭 해소)
  var LInverse: Boolean;
  if JTryBool(AObj, 'inverse', LInverse) then
  begin
    ASpec.Inverse := LInverse;
  end;

  // axisLabel — 포매터({value} 템플릿)·회전·색·크기·표시·글꼴. 함수 포맷터는 무시.
  if JIsObj(AObj.Values['axisLabel']) then
  begin
    var LLbl := JObjOrNil(AObj, 'axisLabel');

    var LFmt := LLbl.Values['formatter'];
    if (LFmt.Typ = jdtString) and (Pos('{value}', LFmt.Value) > 0) then
    begin
      ASpec.LabelFormat := LFmt.Value;
    end;

    var LRot: Double;
    if JTryNum(LLbl, 'rotate', LRot) then
    begin
      ASpec.LabelAngle := LRot;
    end;

    // 'auto' 와 함수는 자동 그대로
    var LInterval: Double;
    if JTryNum(LLbl, 'interval', LInterval) then
    begin
      ASpec.LabelInterval := Max(0, JIntOrDef(LLbl, 'interval', 0));
    end;

    var LLblColor := JStrOrDef(LLbl, 'color', '');
    if LLblColor <> '' then
    begin
      ASpec.LabelColor := CPParseColor(LLblColor, ASpec.LabelColor);
    end;

    var LLblSize: Double;
    if JTryNum(LLbl, 'fontSize', LLblSize) then
    begin
      ASpec.LabelFontSize := LLblSize;
    end;

    var LLblShow: Boolean;
    if JTryBool(LLbl, 'show', LLblShow) then
    begin
      ASpec.ShowLabels := LLblShow;
    end;

    var LLblFont := JStrOrDef(LLbl, 'fontFamily', '');
    if LLblFont <> '' then
    begin
      ASpec.LabelFontName := LLblFont;
    end;

    var LLblWeightNum: Double;
    if JTryNum(LLbl, 'fontWeight', LLblWeightNum) then
    begin
      ASpec.LabelBold := LLblWeightNum >= 600;
    end
    else
    begin
      var LLblWeight := LowerCase(JStrOrDef(LLbl, 'fontWeight', ''));
      if (LLblWeight = 'bold') or (LLblWeight = 'bolder') then
      begin
        ASpec.LabelBold := True;
      end;
    end;
  end;

  // axisLine — 축선 표시/색/두께
  if JIsObj(AObj.Values['axisLine']) then
  begin
    var LAxLine := JObjOrNil(AObj, 'axisLine');
    ASpec.ShowLine := JBoolOrDef(LAxLine, 'show', ASpec.ShowLine);

    if JIsObj(LAxLine.Values['lineStyle']) then
    begin
      var LLS := JObjOrNil(LAxLine, 'lineStyle');
      var LC := JStrOrDef(LLS, 'color', '');
      if LC <> '' then
      begin
        ASpec.LineColor := CPParseColor(LC, ASpec.LineColor);
      end;

      var LW: Double;
      if JTryNum(LLS, 'width', LW) then
      begin
        ASpec.LineWidth := LW;
      end;
    end;
  end;

  // axisTick — 틱 표시/안쪽/길이/색
  if JIsObj(AObj.Values['axisTick']) then
  begin
    var LAxTick := JObjOrNil(AObj, 'axisTick');
    ASpec.ShowTicks := JBoolOrDef(LAxTick, 'show', ASpec.ShowTicks);
    ASpec.TicksInner := JBoolOrDef(LAxTick, 'inside', ASpec.TicksInner);

    var LTLen: Double;
    if JTryNum(LAxTick, 'length', LTLen) then
    begin
      ASpec.TickLength := LTLen;
    end;

    if JIsObj(LAxTick.Values['lineStyle']) then
    begin
      var LTC := JStrOrDef(JObjOrNil(LAxTick, 'lineStyle'), 'color', '');
      if LTC <> '' then
      begin
        ASpec.TickColor := CPParseColor(LTC, ASpec.TickColor);
      end;
    end;
  end;

  // splitLine — 주 격자선 표시/색/두께/유형(solid/dashed/dotted)
  if JIsObj(AObj.Values['splitLine']) then
  begin
    var LSplit := JObjOrNil(AObj, 'splitLine');
    ASpec.ShowGrid := JBoolOrDef(LSplit, 'show', ASpec.ShowGrid);

    if JIsObj(LSplit.Values['lineStyle']) then
    begin
      var LGLS := JObjOrNil(LSplit, 'lineStyle');
      var LGC := JStrOrDef(LGLS, 'color', '');
      if LGC <> '' then
      begin
        ASpec.GridColor := CPParseColor(LGC, ASpec.GridColor);
      end;

      var LGW: Double;
      if JTryNum(LGLS, 'width', LGW) then
      begin
        ASpec.GridWidth := LGW;
      end;

      var LGT := JStrOrDef(LGLS, 'type', '');
      if LGT = 'dashed' then
      begin
        ASpec.GridStyle := gsDash;
      end
      else
      if LGT = 'dotted' then
      begin
        ASpec.GridStyle := gsDot;
      end
      else
      if LGT = 'solid' then
      begin
        ASpec.GridStyle := gsSolid;
      end;
    end;
  end;

  if JIsObj(AObj.Values['minorSplitLine']) then
  begin
    ASpec.ShowMinorGrid := JBoolOrDef(JObjOrNil(AObj, 'minorSplitLine'), 'show', False);
  end;

  if JIsObj(AObj.Values['minorTick']) then
  begin
    var LMinorTick := JObjOrNil(AObj, 'minorTick');
    ASpec.ShowMinorTicks := JBoolOrDef(LMinorTick, 'show', False);

    var LMtLen: Double;
    if JTryNum(LMinorTick, 'length', LMtLen) then
    begin
      ASpec.MinorTickLength := LMtLen;
    end;
  end;
end;

// functionPlot 오브젝트(expr 또는 easing) → X/Y 데이터. GCPFunctionEval 훅 경유.
function EvalFunctionPlotObj(AFP: TJsonObject; out AX, AY: TArray<Double>): Boolean;
begin
  Result := False;
  AX := nil;
  AY := nil;
  if not Assigned(GCPFunctionEval) then
  begin
    Exit;
  end;

  var LExpr := JStrOrDef(AFP, 'expr', '');
  var LXMin := JNumOrDef(AFP, 'xMin', -10);
  var LXMax := JNumOrDef(AFP, 'xMax', 10);
  var LStep := JNumOrDef(AFP, 'step', 0.1);
  var LEase := JStrOrDef(AFP, 'easing', '');
  if LEase <> '' then
  begin
    // easing 함수는 [0,1] 구간에서 이름(x) 평가.
    LExpr := LEase + '(x)';
    LXMin := 0;
    LXMax := 1;
    LStep := 0.02;
  end;

  Result := GCPFunctionEval(LExpr, LXMin, LXMax, LStep, AX, AY) and (Length(AX) > 0);
end;

// 멀티그리드(grid 배열 ≥2) → SubPlots. 각 grid 를 세로 밴드 단일 plot 으로.
procedure ParseEChartsMultiGrid(AFigure: TChartFigure; ARoot: TJsonObject);
begin
  var LGridArr := JArrOrNil(ARoot, 'grid');
  if LGridArr = nil then
  begin
    Exit;
  end;

  var LN := LGridArr.Count;

  // 전역 범례 — legend 키가 있고 show!=false 일 때만(easing 그리드 등은 범례 없음).
  AFigure.Layout.ShowLegend := (JIsObj(ARoot.Values['legend']))
    and JBoolOrDef(JObjOrNil(ARoot, 'legend'), 'show', True);
  var LXAxes := AxisObjArray(ARoot.Values['xAxis']);
  var LYAxes := AxisObjArray(ARoot.Values['yAxis']);
  var LDs := ReadEChartsDataset(ARoot);   // dataset+encode(그리드별 산점)용

  // 1) 각 grid 의 정규화 사각형(Left/Top/Right/Bottom 01). top/height/bottom + left/width/right(%) 지원.
  var LRects: TArray<TRectF>;
  SetLength(LRects, LN);
  var LRun := 0.0;
  for var G := 0 to LN - 1 do
  begin
    // 주의: 객체가 아닌 grid 원소(null·숫자)에 ObjectValue 를 쓰면 예외다 — 빈 grid 로 본다.
    var LObj: TJsonObject := nil;
    if JIsObj(LGridArr.Values[G]) then
    begin
      LObj := LGridArr.Values[G].ObjectValue;
    end;

    var LTop: Double;
    var LBottom: Double;
    var LHeight: Double;
    var LHasTop := GridPct(LObj, 'top', LTop);
    var LHasBottom := GridPct(LObj, 'bottom', LBottom);
    var LHasHeight := GridPct(LObj, 'height', LHeight);
    var LT0: Double;
    var LB0: Double;
    if LHasTop and LHasHeight then
    begin
      LT0 := LTop;
      LB0 := LTop + LHeight;
    end
    else
    if LHasTop and LHasBottom then
    begin
      LT0 := LTop;
      LB0 := 1 - LBottom;
    end
    else
    if LHasHeight and LHasBottom then
    begin
      LB0 := 1 - LBottom;
      LT0 := LB0 - LHeight;
    end
    else
    if LHasHeight then
    begin
      LT0 := LRun;
      LB0 := LRun + LHeight;
    end
    else
    if LHasTop then
    begin
      LT0 := LTop;
      LB0 := 1;
    end
    else
    if LHasBottom then
    begin
      LT0 := 0;
      LB0 := 1 - LBottom;
    end
    else
    begin
      LT0 := G / LN + 0.04;
      LB0 := (G + 1) / LN - 0.04;
    end;

    LRun := LB0 + 0.10;

    // 가로(Left/Right) — left/width/right(%), 없으면 전체 폭.
    var LLeft: Double;
    var LRight: Double;
    var LWidth: Double;
    var LHasLeft := GridPct(LObj, 'left', LLeft);
    var LHasRight := GridPct(LObj, 'right', LRight);
    var LHasWidth := GridPct(LObj, 'width', LWidth);
    var LL0: Double := 0;
    var LR0: Double := 1;
    if LHasLeft and LHasWidth then
    begin
      LL0 := LLeft;
      LR0 := LLeft + LWidth;
    end
    else
    if LHasLeft and LHasRight then
    begin
      LL0 := LLeft;
      LR0 := 1 - LRight;
    end
    else
    if LHasWidth and LHasRight then
    begin
      LR0 := 1 - LRight;
      LL0 := LR0 - LWidth;
    end
    else
    if LHasLeft then
    begin
      LL0 := LLeft;
      LR0 := 1;
    end
    else
    if LHasRight then
    begin
      LL0 := 0;
      LR0 := 1 - LRight;
    end;

    LRects[G] := TRectF.Create(LL0, LT0, LR0, LB0);
  end;

  // 2) grid 별 서브플롯 figure 생성 + 축 설정
  var LSubByGrid: TArray<TChartFigure>;
  SetLength(LSubByGrid, LN);
  for var G := 0 to LN - 1 do
  begin
    var LSub := TChartFigure.Create;
    LSub.Layout.Title := '';
    LSub.Layout.ShowLegend := False;
    LSub.PanelRect01 := LRects[G];

    // grid.show:false → 이 셀은 축/격자 숨김(easing 그리드 등)
    if JIsObj(LGridArr.Values[G]) and not JBoolOrDef(LGridArr.Values[G].ObjectValue, 'show', True) then
    begin
      LSub.Layout.ShowAxes := False;
    end;

    // 이 grid 를 쓰는 xAxis(gridIndex==G, 없으면 index G)
    var LXObj: TJsonObject := nil;
    for var K := 0 to High(LXAxes) do
    begin
      if JIntOrDef(LXAxes[K], 'gridIndex', 0) = G then
      begin
        LXObj := LXAxes[K];
        Break;
      end;
    end;

    if (LXObj = nil) and (G <= High(LXAxes)) then
    begin
      LXObj := LXAxes[G];
    end;

    if LXObj <> nil then
    begin
      if not JBoolOrDef(LXObj, 'show', True) then
      begin
        LSub.Layout.ShowAxes := False;
      end;

      if JStrOrDef(LXObj, 'type', '') = 'category' then
      begin
        LSub.Layout.XAxis.AxisType := cpatCategory;
        LSub.Layout.XAxis.Categories := ReadStrArray(JArrOrNil(LXObj, 'data'));
      end;

      if JStrOrDef(LXObj, 'position', '') = 'top' then
      begin
        LSub.Layout.XAxis.Position := cpapTop;
      end;
    end;

    // 이 grid 를 쓰는 yAxis(gridIndex==G, 없으면 index G)
    var LYObj: TJsonObject := nil;
    for var K := 0 to High(LYAxes) do
    begin
      if JIntOrDef(LYAxes[K], 'gridIndex', 0) = G then
      begin
        LYObj := LYAxes[K];
        Break;
      end;
    end;

    if (LYObj = nil) and (G <= High(LYAxes)) then
    begin
      LYObj := LYAxes[G];
    end;

    if LYObj <> nil then
    begin
      LSub.Layout.YAxis.Inverse := JBoolOrDef(LYObj, 'inverse', False);
      LSub.Layout.YAxis.Title := JStrOrDef(LYObj, 'name', '');
      if JStrOrDef(LYObj, 'type', '') = 'log' then
      begin
        LSub.Layout.YAxis.AxisType := cpatLog;
      end;

      ApplyEChartsAxisBounds(LSub.Layout.YAxis, LYObj);
    end;

    LSubByGrid[G] := LSub;
    AFigure.SubPlots.Add(LSub);
  end;

  // 3) 시리즈를 grid 로 라우팅 후 방출
  var LSeriesVal := ARoot.Values['series'];
  var LSeries := AxisObjArray(LSeriesVal);
  // 막대는 서브플롯마다 모아 두었다가 한 번에 낸다 — 그룹 배치·스택은 같은 서브플롯의 막대를 함께 봐야 한다.
  var LBarsBySub := TObjectDictionary<TChartFigure, TList<TChartESeries>>.Create([doOwnsValues]);
  try
    for var Si := 0 to High(LSeries) do
    begin
      var LS := LSeries[Si];
      var LYIdx := JIntOrDef(LS, 'yAxisIndex', 0);
      // yAxis[LYIdx].gridIndex → grid. 음수 인덱스(악성/오타 JSON)는 배열 음수 접근 AV → 하한도 검사.
      var LGrid := LYIdx;
      if (LYIdx >= 0) and (LYIdx <= High(LYAxes)) then
      begin
        LGrid := JIntOrDef(LYAxes[LYIdx], 'gridIndex', LYIdx);
      end;

      if (LGrid < 0) or (LGrid >= LN) then
      begin
        LGrid := 0;
      end;

      var LSub := LSubByGrid[LGrid];

      // 셀 제목 = 시리즈 이름(첫 시리즈, easing 그리드 등).
      if (LSub.Layout.Title = '') and (JStrOrDef(LS, 'name', '') <> '') then
      begin
        LSub.Layout.Title := JStrOrDef(LS, 'name', '');
      end;

      // functionPlot(expr/easing) → 라인 데이터 생성 후 서브플롯에 추가.
      if JIsObj(LS.Values['functionPlot']) then
      begin
        var LFX: TArray<Double>;
        var LFY: TArray<Double>;
        if EvalFunctionPlotObj(JObjOrNil(LS, 'functionPlot'), LFX, LFY) then
        begin
          var LTF := LSub.AddScatter(LFX, LFY, JStrOrDef(LS, 'name', ''));
          LTF.Mode := cptmLines;
          LTF.Line.Color := CPColorwayAt(Si);
          Continue;
        end;
      end;

      // dataset + encode(x/y=차원명/인덱스) → 열 추출 산점. series.data 없이 공유 dataset 사용.
      var LEnc := JObjOrNil(LS, 'encode');
      if (LS.Values['data'].Typ = jdtNone) and (Length(LDs.Rows) > 0) and Assigned(LEnc) then
      begin
        var LxCol := DatasetDimIndex(LDs.Header, LEnc.Values['x'], 0);
        var LyCol := DatasetDimIndex(LDs.Header, LEnc.Values['y'], 1);
        var LSY := DatasetColNum(LDs.Rows, LyCol);
        var LSX: TArray<Double>;

        // x 열이 문자열(범주)이면 범주 인덱스로 매핑 + 서브플롯 X 범주축.
        var LxIsCat := (LxCol >= 0) and (Length(LDs.Rows) > 0)
          and (LxCol <= High(LDs.Rows[0])) and not (LDs.Rows[0][LxCol].Typ in CP_JSON_NUMERIC);
        if LxIsCat then
        begin
          var LStr := DatasetColStr(LDs.Rows, LxCol);
          var LUniq: TArray<string>;
          var LMap := TDictionary<string, Integer>.Create;
          try
            SetLength(LSX, Length(LStr));
            for var K := 0 to High(LStr) do
            begin
              var LIdx: Integer;
              if not LMap.TryGetValue(LStr[K], LIdx) then
              begin
                LIdx := Length(LUniq);
                LUniq := LUniq + [LStr[K]];
                LMap.Add(LStr[K], LIdx);
              end;

              LSX[K] := LIdx;
            end;
          finally
            LMap.Free;
          end;

          LSub.Layout.XAxis.AxisType := cpatCategory;
          LSub.Layout.XAxis.Categories := LUniq;
        end
        else
        begin
          LSX := DatasetColNum(LDs.Rows, LxCol);
        end;

        var LScTr := LSub.AddScatter(LSX, LSY, JStrOrDef(LS, 'name', ''));
        LScTr.Mode := cptmMarkers;
        LScTr.Marker.Color := CPColorwayAt(Si);
        LScTr.Marker.Size := 4;
        Continue;
      end;

      var LDataArr := JArrOrNil(LS, 'data');

      // 레코드 전체를 0/기본값으로 — 비관리 필드(Horizontal/LineDash/Step 등)를
      // EmitEChartsSeries 가 무조건 읽으므로 스택 가비지가 렌더에 유입되지 않게 한다.
      var LRec := Default(TChartESeries);
      LRec.SType := JStrOrDef(LS, 'type', 'line');
      LRec.Name := JStrOrDef(LS, 'name', '');
      LRec.IsArea := LS.Values['areaStyle'].Typ <> jdtNone;
      LRec.AreaOpacity := 0.7;
      LRec.ShowSymbol := True;
      if LS.Values['showSymbol'].Typ = jdtBool then
      begin
        LRec.ShowSymbol := LS.Values['showSymbol'].BoolValue;
      end;

      LRec.Smooth := False;
      var LSmoothVal := LS.Values['smooth'];
      if LSmoothVal.Typ = jdtBool then
      begin
        LRec.Smooth := LSmoothVal.BoolValue;
      end
      else
      if LSmoothVal.Typ in CP_JSON_NUMERIC then
      begin
        LRec.Smooth := not SameValue(LSmoothVal.FloatValue, 0);
      end;

      LRec.Color := CPColorwayAt(Si);
      LRec.Gradient := False;
      LRec.LineGradient := False;
      LRec.XBands := nil;

      // lineStyle.color 단색
      if JIsObj(LS.Values['lineStyle']) then
      begin
        var LLC := JValOf(LS, 'lineStyle.color');
        if LLC.Typ = jdtString then
        begin
          LRec.Color := CPParseColor(LLC.Value, LRec.Color);
        end;
      end;

      { 주의: 갈래는 시리즈 type 으로 고른다 — 모두 꺾은선으로 내면 막대가 선이 되고 [x, y] 산점이 y 만 남는다. }
      var LSType := LowerCase(LRec.SType);
      if (LSType = 'scatter') or (LSType = 'effectscatter') or EChartsIsPairData(LDataArr) then
      begin
        var LPX: TArray<Double>;
        var LPY: TArray<Double>;
        EChartsScatterData(LDataArr, LPX, LPY);
        var LPt := LSub.AddScatter(LPX, LPY, LRec.Name);
        if (LSType = 'scatter') or (LSType = 'effectscatter') then
        begin
          LPt.Mode := cptmMarkers;
          LPt.Marker.Color := LRec.Color;
        end
        else
        begin
          LPt.Mode := cptmLines;
          LPt.Line.Color := LRec.Color;
        end;

        LRec.Data := LPY;
      end
      else
      if LSType = 'bar' then
      begin
        LRec.Data := EChartsNumData(LDataArr);
        LRec.Stack := JStrOrDef(LS, 'stack', '');
        var LBars: TList<TChartESeries>;
        if not LBarsBySub.TryGetValue(LSub, LBars) then
        begin
          LBars := TList<TChartESeries>.Create;
          LBarsBySub.Add(LSub, LBars);
        end;

        LBars.Add(LRec);
      end
      else
      begin
        LRec.Data := EChartsNumData(LDataArr);
        EmitEChartsSeries(LSub, LRec, LRec.Data);
      end;

      // markArea/markLine/markPoint 은 서브플롯 기준
      if LS.Values['markArea'].Typ <> jdtNone then
      begin
        ParseEChartsMarkArea(LSub, LS, LSub.Layout.XAxis.Categories);
      end;

      if LS.Values['markLine'].Typ <> jdtNone then
      begin
        ParseEChartsMarkLine(LSub, LS, LRec.Data, LRec.Color, LSub.Layout.XAxis.Categories);
      end;
    end;

    for var LPair in LBarsBySub do
    begin
      EmitEChartsBars(LPair.Key, LPair.Value, False);
    end;
  finally
    LBarsBySub.Free;
  end;

  for var LSubFig in LSubByGrid do
  begin
    if LSubFig <> nil then
    begin
      FinishEChartsAxisBounds(LSubFig);
    end;
  end;

  ParseEChartsDataZoom(AFigure, ARoot);
end;

end.
