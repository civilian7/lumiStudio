/// <summary>ECharts option 어댑터 — 계층·비율 시리즈 핸들러(pie/funnel/treemap/sunburst/tree).
/// initialization 에서 레지스트리에 등록한다.
/// 주의: dataset 열 매핑을 쓰는 pie 는 name·value 두 열을 함께 해석해야 해서 오케스트레이터의 dataset
/// 블록이 처리한다 — HandlePie 는 dataset 이 아닌 경로만 맡는다. icicle 은 Plotly 스키마 전용이라 등록하지 않는다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Hierarchy;

interface

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

// pie radius/center 값 파싱 — '40%'→0.4(비율), 140→140(px), 숫자는 px.
function ParsePieDim(AVal: TJsonDataValueHelper): Double;
begin
  Result := 0;
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := AVal.FloatValue;
  end
  else
  if AVal.Typ = jdtString then
  begin
    var LS := AVal.Value;
    if LS.EndsWith('%') then
    begin
      Result := StrToFloatDef(LS.Substring(0, LS.Length - 1), 0, TFormatSettings.Invariant) / 100;
    end
    else
    begin
      Result := StrToFloatDef(LS, 0, TFormatSettings.Invariant);
    end;
  end;
end;

// pie center 값 파싱 — '50%'→0.5(plot rect 정규화). px 는 정규화 불가라 기본값 유지.
function ParsePieCenter(AVal: TJsonDataValueHelper; ADef: Double): Double;
begin
  Result := ADef;
  if (AVal.Typ = jdtString) and AVal.Value.EndsWith('%') then
  begin
    var LS := AVal.Value;
    Result := StrToFloatDef(LS.Substring(0, LS.Length - 1), ADef * 100, TFormatSettings.Invariant) / 100;
  end;
end;

// pie(비-dataset) — data [{value,name}], roseType·center·radius(내/외경)·startAngle·itemStyle·label.show.
procedure HandlePie(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LVals: TArray<Double>;
  var LLbls: TArray<string>;
  EChartsPieData(LDataArr, LVals, LLbls);
  var LPieTr := ACtx.Figure.AddPie(LVals, LLbls);
  LPieTr.Name := ARec.Name;

  // roseType(나이팅게일) — 'radius'/'area' 면 값별 반지름.
  var LRose := LowerCase(JStrOrDef(ASeries, 'roseType', ''));
  if LRose = 'area' then
  begin
    LPieTr.Pie.RoseType := crtArea;
  end
  else
  if (LRose = 'radius') or (LRose = 'true') then
  begin
    LPieTr.Pie.RoseType := crtRadius;
  end;

  // radius: '50%' | ['40%','70%'] | [20,140]
  var LRadVal := ASeries.Values['radius'];
  if LRadVal.Typ = jdtArray then
  begin
    var LRadArr := LRadVal.ArrayValue;
    if LRadArr.Count >= 2 then
    begin
      LPieTr.Pie.RadiusInner := ParsePieDim(LRadArr.Values[0]);
      LPieTr.Pie.RadiusOuter := ParsePieDim(LRadArr.Values[1]);
      if LPieTr.Pie.RadiusOuter > 0 then
      begin
        LPieTr.Hole := LPieTr.Pie.RadiusInner / LPieTr.Pie.RadiusOuter;
      end;
    end;
  end
  else
  if LRadVal.Typ <> jdtNone then
  begin
    LPieTr.Pie.RadiusOuter := ParsePieDim(LRadVal);
  end;

  // center: ['50%','50%']
  var LCenVal := ASeries.Values['center'];
  if (LCenVal.Typ = jdtArray) and (LCenVal.ArrayValue.Count >= 2) then
  begin
    LPieTr.Pie.CenterX01 := ParsePieCenter(LCenVal.ArrayValue.Values[0], 0.5);
    LPieTr.Pie.CenterY01 := ParsePieCenter(LCenVal.ArrayValue.Values[1], 0.5);
  end;

  // startAngle / endAngle → 스윕 각. 렌더러는 +스윕=화면 시계방향(startAngle 위치에서 시작).
  // half-donut(start 180·end 360)은 endAngle-startAngle=+180 → 위로 볼록한 아치(∩).
  if ASeries.Values['startAngle'].Typ in CP_JSON_NUMERIC then
  begin
    LPieTr.Pie.StartAngleDeg := ASeries.Values['startAngle'].FloatValue;
  end;

  if ASeries.Values['endAngle'].Typ in CP_JSON_NUMERIC then
  begin
    LPieTr.Pie.SweepDeg := ASeries.Values['endAngle'].FloatValue - LPieTr.Pie.StartAngleDeg;
  end;

  // itemStyle — borderRadius/borderColor/borderWidth
  if JIsObj(ASeries.Values['itemStyle']) then
  begin
    var LIs := JObjOrNil(ASeries, 'itemStyle');
    if LIs.Values['borderRadius'].Typ in CP_JSON_NUMERIC then
    begin
      LPieTr.Pie.BorderRadius := LIs.Values['borderRadius'].FloatValue;
    end;

    if LIs.Values['borderWidth'].Typ in CP_JSON_NUMERIC then
    begin
      LPieTr.Pie.BorderWidth := LIs.Values['borderWidth'].FloatValue;
    end;

    var LBc := JStrOrDef(LIs, 'borderColor', '');
    if LBc <> '' then
    begin
      LPieTr.Pie.BorderColor := CPParseColor(LBc, SCArgb($FFFFFFFF));
    end;
  end;

  // padAngle — 슬라이스 간 각도 간격.
  if ASeries.Values['padAngle'].Typ in CP_JSON_NUMERIC then
  begin
    LPieTr.Pie.PadAngleDeg := ASeries.Values['padAngle'].FloatValue;
  end;

  // label.show/position — false 면 라벨 숨김, inner/center 면 슬라이스 안쪽 표시.
  if JIsObj(ASeries.Values['label']) then
  begin
    var LLblObj := JObjOrNil(ASeries, 'label');
    var LShow: Boolean;
    if JTryBool(LLblObj, 'show', LShow) then
    begin
      LPieTr.Pie.ShowLabels := LShow;
    end;

    var LPos := LowerCase(JStrOrDef(LLblObj, 'position', ''));
    if (LPos = 'inner') or (LPos = 'inside') or (LPos = 'center') then
    begin
      LPieTr.Pie.LabelInside := True;
    end;
  end;
end;

// '40%'→0.4(비율). px 숫자/미지정은 ADefault(px→비율 변환 불가).
function FunnelPct(AVal: TJsonDataValueHelper; ADefault: Double): Double;
begin
  Result := ADefault;
  if (AVal.Typ = jdtString) and AVal.Value.EndsWith('%') then
  begin
    var LS := AVal.Value;
    Result := StrToFloatDef(LS.Substring(0, LS.Length - 1), ADefault * 100, TFormatSettings.Invariant) / 100;
  end;
end;

// funnel — data [{value,name}] → 값 + 이름(세그먼트 라벨).
procedure HandleFunnel(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LVals: TArray<Double>;
  var LLbls: TArray<string>;
  EChartsPieData(LDataArr, LVals, LLbls);
  var LFn := ACtx.Figure.AddFunnel(LVals, ARec.Name);
  LFn.Headers := LLbls;   // 세그먼트 라벨(렌더러가 중앙에 표시)

  // sort — 기본 descending. 'ascending'/'none' 지원.
  var LSort := LowerCase(JStrOrDef(ASeries, 'sort', 'descending'));
  if LSort = 'ascending' then
  begin
    LFn.Funnel.Sort := cpfsAscending;
  end
  else
  if LSort = 'none' then
  begin
    LFn.Funnel.Sort := cpfsNone;
  end
  else
  begin
    LFn.Funnel.Sort := cpfsDescending;
  end;

  // 배치 박스(left/top/width/height %) — width 지정 시 다중 funnel 나란히 배치.
  LFn.Funnel.Width01 := FunnelPct(ASeries.Values['width'], 0);
  if LFn.Funnel.Width01 > 0 then
  begin
    LFn.Funnel.Left01 := FunnelPct(ASeries.Values['left'], 0);
    LFn.Funnel.Top01 := FunnelPct(ASeries.Values['top'], 0);
    LFn.Funnel.Height01 := FunnelPct(ASeries.Values['height'], 1);
  end;

  // funnelAlign — 사다리꼴 가로 정렬.
  var LAlign := LowerCase(JStrOrDef(ASeries, 'funnelAlign', 'center'));
  if LAlign = 'left' then
  begin
    LFn.Funnel.Align := cpfaLeft;
  end
  else
  if LAlign = 'right' then
  begin
    LFn.Funnel.Align := cpfaRight;
  end
  else
  begin
    LFn.Funnel.Align := cpfaCenter;
  end;
end;

// treemap — 계층(children) 있으면 부모인덱스 평탄화, 없으면 평면 top values.
procedure HandleTreemap(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  if (LDataArr <> nil) and (LDataArr.Count > 0) and (JIsObj(LDataArr.Values[0]))
    and (LDataArr.Values[0].ObjectValue.Values['children'].Typ <> jdtNone) then
  begin
    var LTmP: TArray<Double>;
    var LTmV: TArray<Double>;
    var LTmL: TArray<string>;
    FlattenSunburstRoots(LDataArr, LTmP, LTmV, LTmL);

    ACtx.Figure.AddTreemapTree(LTmP, LTmV, LTmL, ARec.Name);
  end
  else
  begin
    var LTm := ACtx.Figure.AddTreemap(EChartsTopValues(LDataArr), ARec.Name);
    var LTmVals: TArray<Double>;
    var LTmLbls: TArray<string>;
    EChartsPieData(LDataArr, LTmVals, LTmLbls);
    LTm.Headers := LTmLbls;   // 타일 라벨
  end;
end;

// sunburst — 계층(children) 있으면 중첩 링, 없으면 평면 링.
procedure HandleSunburst(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  if (LDataArr <> nil) and (LDataArr.Count > 0) and (JIsObj(LDataArr.Values[0]))
    and (LDataArr.Values[0].ObjectValue.Values['children'].Typ <> jdtNone) then
  begin
    var LSbP: TArray<Double>;
    var LSbV: TArray<Double>;
    var LSbL: TArray<string>;
    FlattenSunburstRoots(LDataArr, LSbP, LSbV, LSbL);

    ACtx.Figure.AddSunburstTree(LSbP, LSbV, LSbL, ARec.Name);
  end
  else
  begin
    var LSb := ACtx.Figure.AddSunburst(EChartsTopValues(LDataArr), ARec.Name);
    var LSbVals: TArray<Double>;
    var LSbLbls: TArray<string>;
    EChartsPieData(LDataArr, LSbVals, LSbLbls);
    LSb.Headers := LSbLbls;   // 세그먼트 라벨
  end;
end;

// tree — data [rootObj] 계층 → 부모인덱스+라벨 평탄화(DFS).
procedure HandleTree(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  // data [rootObj] 계층 → 부모인덱스+라벨 평탄화
  if (LDataArr <> nil) and (LDataArr.Count > 0) and (JIsObj(LDataArr.Values[0])) then
  begin
    var LParents: TArray<Double>;
    var LLabels: TArray<string>;
    FlattenTreeNode(LDataArr.Values[0].ObjectValue, -1, LParents, LLabels);
    var LTr := ACtx.Figure.AddTree(LParents, LLabels);

    // 배치 방향 — layout:'radial' 우선, 아니면 orient(LR/RL/TB/BT).
    if SameText(JStrOrDef(ASeries, 'layout', ''), 'radial') then
    begin
      LTr.TreeLayout := 'radial';
    end
    else
    begin
      LTr.TreeLayout := UpperCase(JStrOrDef(ASeries, 'orient', 'LR'));
    end;
  end;
end;

initialization
  TChartEChartsRegistry.RegisterSeries('pie', HandlePie);
  TChartEChartsRegistry.RegisterSeries('funnel', HandleFunnel);
  TChartEChartsRegistry.RegisterSeries('treemap', HandleTreemap);
  TChartEChartsRegistry.RegisterSeries('sunburst', HandleSunburst);
  TChartEChartsRegistry.RegisterSeries('tree', HandleTree);

end.
