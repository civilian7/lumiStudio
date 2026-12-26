/// <summary>figure ↔ JSON (Plotly 호환 부분집합). 관용 파싱: 미지원 속성은 무시.
/// 지원: scatter/bar/area/pie/heatmap 의 x/y/z/values, name, mode, marker/line/fill 색,
/// layout 의 title·xaxis/yaxis(type/range/autorange)·showlegend.</summary>
unit Charting.Json;

interface

{$REGION 'uses'}
uses
  System.Json,
  Charting.Figure;
{$ENDREGION}

type
  /// <summary>map 이름(예 'world') → GeoJSON 문자열. 데모/앱이 설정(파일 로딩 위임).</summary>
  TChartGeoJsonResolver = reference to function(const AMapName: string): string;
  /// <summary>svg 지도 이름 → SVG XML 문자열. 데모/앱이 설정(파일 로딩 위임).</summary>
  TChartSvgResolver = reference to function(const AName: string): string;
  /// <summary>함수 플롯 — JS 식(x)을 [AXMin,AXMax] 구간 AStep 간격으로 평가해 X/Y 생성.
  /// 플랫폼은 설정하지 않는다(자바스크립트를 실행하지 않음) — 앱이 식 평가기를 달 수 있다. 실패 시 False.</summary>
  TChartFunctionEval = reference to function(const AExpr: string; AXMin, AXMax, AStep: Double;
    out AX, AY: TArray<Double>): Boolean;
  /// <summary>대체 option 스키마 파서 훅 — 루트 DOM 이 자기 스키마(예: ECharts option)면
  /// figure 를 채우고 True. False 면 코어가 Plotly 스키마로 계속 파싱한다.
  /// 어댑터 유닛(Charting.ECharts)이 initialization 에서 설정 — 코어는 어댑터를 모른다.</summary>
  TChartOptionParser = reference to function(AFigure: TChartFigure; ARoot: TJsonObject): Boolean;

var
  /// <summary>ECharts map 시리즈의 GeoJSON 을 map 이름으로 해석하는 훅(nil 가능).</summary>
  GGeoJsonResolver: TChartGeoJsonResolver = nil;
  /// <summary>geo-svg 지도의 SVG XML 을 이름으로 해석하는 훅(nil 가능).</summary>
  GSvgResolver: TChartSvgResolver = nil;
  /// <summary>series.functionPlot 의 JS 식을 평가하는 훅(nil 가능 — 미설정 시 함수플롯 무시).</summary>
  GFunctionEval: TChartFunctionEval = nil;
  /// <summary>대체 option 스키마 파서(nil 가능 — 미설정 시 Plotly 스키마만 인식).</summary>
  GOptionParser: TChartOptionParser = nil;

type
  /// <summary>figure ↔ Plotly JSON 변환기 (클래스 메서드).</summary>
  TChartJson = class
  public
    /// <summary>Plotly 호환 JSON 문자열 → 새 TChartFigure (호출자가 소유). 실패 시 빈 figure.</summary>
    class function  FromJson(const AJson: string): TChartFigure;
    /// <summary>figure → Plotly 호환 JSON 문자열.</summary>
    class function  ToJson(AFigure: TChartFigure): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.JsonHelpers,
  Charting.Types,
  Charting.Trace,
  Charting.Color,
  Charting.JsonUtils,
  Charting.Css;
{$ENDREGION}

const
  // histogram bins 상한 — 화면 폭보다 훨씬 많은 구간은 그려도 구별되지 않는다.
  JSON_MAX_HISTOGRAM_BINS = 10000;

// marker/line/fillcolor/colorscale 공통 스타일 적용
procedure ApplyStyle(ATrace: TChartTrace; AObj: TJsonObject);
begin
  if ATrace = nil then
  begin
    Exit;
  end;

  var LMarker := JObjOrNil(AObj, 'marker');
  if LMarker <> nil then
  begin
    var LMc: string;
    if JTryStr(LMarker, 'color', LMc) then
    begin
      ATrace.Marker.Color := ParseColor(LMc, ATrace.Marker.Color);
    end;

    var LMs: Double;
    if JTryNum(LMarker, 'size', LMs) then
    begin
      ATrace.Marker.Size := LMs;
    end;
  end;

  var LLine := JObjOrNil(AObj, 'line');
  if LLine <> nil then
  begin
    var LLc: string;
    if JTryStr(LLine, 'color', LLc) then
    begin
      ATrace.Line.Color := ParseColor(LLc, ATrace.Line.Color);
    end;

    var LLw: Double;
    if JTryNum(LLine, 'width', LLw) then
    begin
      ATrace.Line.Width := LLw;
    end;
  end;

  var LFc: string;
  if JTryStr(AObj, 'fillcolor', LFc) then
  begin
    ATrace.Fill.Color := ParseColor(LFc, ATrace.Fill.Color);
  end;
end;

// scatter mode 문자열 → TChartTraceMode
procedure ApplyMode(ATrace: TChartTrace; const AMode: string);
begin
  if (Pos('markers', AMode) > 0) and (Pos('lines', AMode) > 0) then
  begin
    ATrace.Mode := cptmLinesMarkers;
  end
  else
  if Pos('markers', AMode) > 0 then
  begin
    ATrace.Mode := cptmMarkers;
  end
  else
  begin
    ATrace.Mode := cptmLines;
  end;
end;

// 트레이스 type 별 figure 헬퍼로 추가 (Plotly 스키마 부분집합 + Chart 확장)
procedure ParseTrace(AFigure: TChartFigure; AObj: TJsonObject);
begin
  var LType := JStrOrDef(AObj, 'type', 'scatter');
  var LName := JStrOrDef(AObj, 'name', '');
  var LCsc := JStrOrDef(AObj, 'colorscale', 'Viridis');
  var LX := JNum(AObj, 'x');
  var LY := JNum(AObj, 'y');
  var LValues := JNum(AObj, 'values');
  var LLabels := JStr(AObj, 'labels');
  var LTrace: TChartTrace := nil;

  if (LType = 'scatter') or (LType = 'line') then
  begin
    LTrace := AFigure.AddScatter(LX, LY, LName);
    ApplyMode(LTrace, JStrOrDef(AObj, 'mode', 'lines'));
  end
  else
  if LType = 'effectscatter' then
  begin
    LTrace := AFigure.AddEffectScatter(LX, LY, LName);
  end
  else
  if LType = 'bubble' then
  begin
    LTrace := AFigure.AddBubble(LX, LY, JNum(AObj, 'sizes'), LName);
  end
  else
  if LType = 'scattergl' then
  begin
    LTrace := AFigure.AddScatterGL(LX, LY, LName);
  end
  else
  if LType = 'bar' then
  begin
    var LSeries := J2D(AObj, 'series');
    if Length(LSeries) > 0 then
    begin
      var LArr := AFigure.AddBarStacked(LX, LSeries, JStr(AObj, 'names'),
        JStrOrDef(AObj, 'orientation', '') = 'horizontal');
      if Length(LArr) > 0 then
      begin
        LTrace := LArr[0];
      end;
    end
    else
    begin
      LTrace := AFigure.AddBar(LX, LY, LName);
      var LPic := JStrOrDef(AObj, 'pictorial', '');
      if LPic = 'circle' then
      begin
        LTrace.Bar.PictorialSymbol := pbsCircle;
      end
      else
      if LPic = 'diamond' then
      begin
        LTrace.Bar.PictorialSymbol := pbsDiamond;
      end
      else
      if LPic = 'triangle' then
      begin
        LTrace.Bar.PictorialSymbol := pbsTriangle;
      end;
    end;
  end
  else
  if LType = 'barh' then
  begin
    LTrace := AFigure.AddBarH(LX, LY, LName);
  end
  else
  if LType = 'area' then
  begin
    LTrace := AFigure.AddArea(LX, LY, LName);
  end
  else
  if LType = 'areah' then
  begin
    LTrace := AFigure.AddAreaH(LX, LY, LName);
  end
  else
  if LType = 'waterfall' then
  begin
    LTrace := AFigure.AddWaterfall(LX, JNum(AObj, 'deltas'), LName);
  end
  else
  if LType = 'histogram' then
  begin
    // 주의: bins 는 바깥 입력이다 — 그대로 Round 하면 1e30 은 Integer 밖 엉뚱한 값, 1e9 는 구간 배열
    //   수 GB 를 잡는다. JIntOrDef 가 정수 범위로 자르고 여기서 구간 수 상한을 건다.
    LTrace := AFigure.AddHistogram(LValues,
      EnsureRange(JIntOrDef(AObj, 'bins', 20), 1, JSON_MAX_HISTOGRAM_BINS), LName);
  end
  else
  if LType = 'errorbar' then
  begin
    LTrace := AFigure.AddErrorBars(LX, LY, JNum(AObj, 'errorY'), LName);
  end
  else
  if LType = 'pie' then
  begin
    LTrace := AFigure.AddPie(LValues, LLabels);
    LTrace.Name := LName;
    LTrace.Hole := JNumOrDef(AObj, 'hole', 0);
    var LRose := JStrOrDef(AObj, 'roseType', '');
    if LRose = 'radius' then
    begin
      LTrace.Pie.RoseType := crtRadius;
    end
    else
    if LRose = 'area' then
    begin
      LTrace.Pie.RoseType := crtArea;
    end;
  end
  else
  if LType = 'radar' then
  begin
    LTrace := AFigure.AddRadar(LValues, LLabels);
    LTrace.Name := LName;
  end
  else
  if LType = 'polar' then
  begin
    LTrace := AFigure.AddPolar(JNum(AObj, 'theta'), JNum(AObj, 'radius'), LName);
  end
  else
  if (LType = 'candlestick') or (LType = 'ohlc') then
  begin
    var LO := JNum(AObj, 'open');
    var LH := JNum(AObj, 'high');
    var LL := JNum(AObj, 'low');
    var LC := JNum(AObj, 'close');
    if LType = 'ohlc' then
    begin
      LTrace := AFigure.AddOHLC(LX, LO, LH, LL, LC, LName);
    end
    else
    begin
      LTrace := AFigure.AddCandlestick(LX, LO, LH, LL, LC, LName);
    end;
  end
  else
  if LType = 'funnel' then
  begin
    LTrace := AFigure.AddFunnel(LValues, LName);
  end
  else
  if LType = 'heatmap' then
  begin
    LTrace := AFigure.AddHeatmap(J2D(AObj, 'z'), LCsc, LName);
  end
  else
  if LType = 'contour' then
  begin
    LTrace := AFigure.AddContour(J2D(AObj, 'z'), LCsc, LName);
  end
  else
  if LType = 'calendar' then
  begin
    LTrace := AFigure.AddCalendar(LValues, LCsc, LName);
  end
  else
  if LType = 'box' then
  begin
    LTrace := AFigure.AddBoxPlot(JNum(AObj, 'positions'), J2D(AObj, 'groups'), LName);
  end
  else
  if LType = 'violin' then
  begin
    LTrace := AFigure.AddViolin(JNum(AObj, 'positions'), J2D(AObj, 'groups'), LName);
  end
  else
  if LType = 'beeswarm' then
  begin
    LTrace := AFigure.AddBeeswarm(JNum(AObj, 'positions'), J2D(AObj, 'groups'), LName);
  end
  else
  if LType = 'treemap' then
  begin
    LTrace := AFigure.AddTreemap(LValues, LName);
  end
  else
  if LType = 'sunburst' then
  begin
    LTrace := AFigure.AddSunburst(LValues, LName);
  end
  else
  if LType = 'icicle' then
  begin
    LTrace := AFigure.AddIcicle(LValues, LName);
  end
  else
  if LType = 'sankey' then
  begin
    LTrace := AFigure.AddSankey(JNum(AObj, 'sources'), JNum(AObj, 'targets'), LValues, LLabels);
  end
  else
  if LType = 'graph' then
  begin
    LTrace := AFigure.AddGraph(JNum(AObj, 'sources'), JNum(AObj, 'targets'), LLabels);
  end
  else
  if LType = 'tree' then
  begin
    LTrace := AFigure.AddTree(JNum(AObj, 'parents'), LLabels);
  end
  else
  if LType = 'themeriver' then
  begin
    LTrace := AFigure.AddThemeRiver(LX, J2D(AObj, 'series'), JStr(AObj, 'names'));
  end
  else
  if (LType = 'parcoords') or (LType = 'parallel') then
  begin
    LTrace := AFigure.AddParallelCoords(J2D(AObj, 'dims'), LLabels);
  end
  else
  if LType = 'parcats' then
  begin
    LTrace := AFigure.AddParallelCategories(J2D(AObj, 'dims'), LLabels, '', JStr2D(AObj, 'categories'));
  end
  else
  if LType = 'splom' then
  begin
    LTrace := AFigure.AddSplom(J2D(AObj, 'dims'), LLabels);
  end
  else
  if LType = 'ternary' then
  begin
    LTrace := AFigure.AddTernary(JNum(AObj, 'a'), JNum(AObj, 'b'), JNum(AObj, 'c'), LName);
  end
  else
  if LType = 'smith' then
  begin
    LTrace := AFigure.AddSmith(JNum(AObj, 'resistance'), JNum(AObj, 'reactance'));
  end
  else
  if LType = 'gauge' then
  begin
    LTrace := AFigure.AddGauge(JNumOrDef(AObj, 'value', 0),
      JNumOrDef(AObj, 'min', 0), JNumOrDef(AObj, 'max', 100), LName);
  end
  else
  if LType = 'indicator' then
  begin
    var LRef: Double;
    if JTryNum(AObj, 'reference', LRef) then
    begin
      LTrace := AFigure.AddIndicatorDelta(JNumOrDef(AObj, 'value', 0), LRef, LName);
    end
    else
    begin
      LTrace := AFigure.AddIndicator(JNumOrDef(AObj, 'value', 0), LName);
    end;
  end
  else
  if LType = 'arrow' then
  begin
    LTrace := AFigure.AddArrows(LX, LY, JNum(AObj, 'u'), JNum(AObj, 'v'), LName);
  end
  else
  if LType = 'polygon' then
  begin
    LTrace := AFigure.AddPolygon(LX, LY, LName);
  end
  else
  if LType = 'renko' then
  begin
    LTrace := AFigure.AddRenko(JNum(AObj, 'prices'), JNumOrDef(AObj, 'boxSize', 1), LName);
  end
  else
  if LType = 'kagi' then
  begin
    LTrace := AFigure.AddKagi(JNum(AObj, 'prices'), JNumOrDef(AObj, 'reversal', 3), LName);
  end
  else
  if LType = 'darvas' then
  begin
    LTrace := AFigure.AddDarvas(JNum(AObj, 'prices'), LName);
  end
  else
  begin
    // 알 수 없는 type → scatter 로 관용 처리
    LTrace := AFigure.AddScatter(LX, LY, LName);
    ApplyMode(LTrace, JStrOrDef(AObj, 'mode', 'lines'));
  end;

  // 보조축 할당 — 트레이스를 상단 X축(haxis='top') / 우측 Y축(vaxis='right')에 붙인다.
  // 이렇게 지정된 트레이스가 있어야 파이프라인이 상단/우측 스케일을 생성하고 해당 축(제목 포함)이 렌더된다.
  if SameText(JStrOrDef(AObj, 'haxis', ''), 'top') then
  begin
    LTrace.HAxis := chaTop;
  end;

  if SameText(JStrOrDef(AObj, 'vaxis', ''), 'right') then
  begin
    LTrace.VAxis := cvaRight;
  end;

  ApplyStyle(LTrace, AObj);
end;

procedure ParseAxis(AAxis: TJsonObject; ASpec: TChartAxisSpec);
begin
  if AAxis = nil then
  begin
    Exit;
  end;

  var LType: string;
  if JTryStr(AAxis, 'type', LType) then
  begin
    if LType = 'log' then
    begin
      ASpec.AxisType := cpatLog;
    end
    else
    if LType = 'date' then
    begin
      ASpec.AxisType := cpatDate;
    end
    else
    if LType = 'category' then
    begin
      ASpec.AxisType := cpatCategory;
    end
    else
    begin
      ASpec.AxisType := cpatLinear;
    end;
  end;

  // range 가 숫자 배열이 아니면(예: Plotly 날짜 문자열 range) 관용 무시 — as 는 EInvalidCast.
  var LRangeVal := AAxis.Values['range'];
  if (LRangeVal.Typ = jdtArray) and (LRangeVal.ArrayValue.Count = 2)
    and (LRangeVal.ArrayValue.Values[0].Typ in JSON_NUMERIC)
    and (LRangeVal.ArrayValue.Values[1].Typ in JSON_NUMERIC) then
  begin
    ASpec.SetRange(LRangeVal.ArrayValue.Values[0].FloatValue,
      LRangeVal.ArrayValue.Values[1].FloatValue);
  end;

  // 축 제목 — 'title' 우선, 없으면 'name'(ECharts 관용) — 값이 있을 때만 덮어쓴다.
  var LTitle := JStrOrDef(AAxis, 'title', JStrOrDef(AAxis, 'name', ''));
  if LTitle <> '' then
  begin
    ASpec.Title := LTitle;
  end;
end;

class function TChartJson.FromJson(const AJson: string): TChartFigure;
begin
  Result := TChartFigure.Create;

  { 주의: <b>바깥에서 온 문자열이라 실패가 정상 경로다.</b> System.Json 의 Parse 는 깨진 JSON 에
    EJsonException 을 던지므로 그대로 쓰면 「관용 파싱(미지원은 무시)」이라는 이 함수의
    계약이 깨져 사용자에게 오류 창이 뜬다. TryParseObj 는 nil 을 준다 —
    루트가 객체가 아닌 경우(배열·스칼라)도 nil 이라 따로 타입을 검사하지 않는다. }
  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    ChartWarn('Chart: the figure is not a JSON object, or its JSON is broken');
    Exit;
  end;

  try
    try
      // 대체 option 스키마(예: ECharts) — 등록된 파서 훅이 인식하면 위임(트레이스/레이아웃
      // 코어 파싱은 건너뛴다). 스키마 감지·파싱 지식은 어댑터 소유(코어는 어댑터 유닛을 uses 하지 않는다).
      // css 는 두 스키마 공통으로 적용해야 하므로 즉시 Exit 하지 않고 아래로 흘려보낸다.
      var LHandledByAdapter := Assigned(GOptionParser) and GOptionParser(Result, LRoot);
      if not LHandledByAdapter then
      begin
        if not Assigned(GOptionParser) and (JArrOrNil(LRoot, 'series') <> nil) then
        begin
          ChartWarn('Chart: an ECharts option is read by vclchartpro only (Charting.Pro is not in the program)');
        end;

        var LData := JArrOrNil(LRoot, 'data');
        if LData <> nil then
        begin
          for var I := 0 to LData.Count - 1 do
          begin
            if JIsObj(LData.Values[I]) then
            begin
              ParseTrace(Result, LData.Values[I].ObjectValue);
            end;
          end;
        end;

        var LLayout := JObjOrNil(LRoot, 'layout');
        if LLayout <> nil then
        begin
          ParseAxis(JObjOrNil(LLayout, 'xaxis'), Result.Layout.XAxis);
          ParseAxis(JObjOrNil(LLayout, 'yaxis'), Result.Layout.YAxis);
          ParseAxis(JObjOrNil(LLayout, 'xaxistop'), Result.Layout.XAxisTop);
          ParseAxis(JObjOrNil(LLayout, 'yaxisright'), Result.Layout.YAxisRight);

          var LShowLegend: Boolean;
          if JTryBool(LLayout, 'showlegend', LShowLegend) then
          begin
            Result.Layout.ShowLegend := LShowLegend;
          end;

          // 제목/부제 — 'title' 은 문자열('text') 또는 객체({text,subtext}) 둘 다 허용.
          var LTitleNode := LLayout.Values['title'];
          if LTitleNode.Typ = jdtString then
          begin
            Result.Layout.Title := LTitleNode.Value;
          end
          else
          if JIsObj(LTitleNode) then
          begin
            Result.Layout.Title := JStrOrDef(LTitleNode.ObjectValue, 'text', '');
            Result.Layout.Subtitle := JStrOrDef(LTitleNode.ObjectValue, 'subtext', '');
          end;

          // 별도 subtitle 키도 허용(있으면 title.subtext 보다 우선 적용)
          if LLayout.Values['subtitle'].Typ <> jdtNone then
          begin
            Result.Layout.Subtitle := JStrOrDef(LLayout, 'subtitle', '');
          end;

          // css — layout.css 문자열
          Result.Layout.Css := JStrOrDef(LLayout, 'css', '');
        end;
      end;

      // 최상위 'css' — ECharts 옵션 등 layout.css 가 없는 스키마용 대체 경로.
      if Result.Layout.Css = '' then
      begin
        Result.Layout.Css := JStrOrDef(LRoot, 'css', '');
      end;

      // figure 자체 css 를 마지막에 적용해 옵션이 정한 스타일 위를 덮는다.
      // 주의: 「모델 기본값과 같은」 기본 스타일시트를 여기서 다시 적용하지 않는다 — 옵션 파서가
      //   채운 배경·제목·축 스타일(ECharts backgroundColor·title.textStyle 등)을 기본값으로
      //   되돌려 버린다. 기본값은 TChartLayout 생성자가 이미 들고 있다.
      ApplyCss(Result.Layout.Css, Result);
    except
      { 주의: 파싱 중 어떤 예외가 나도 「빈 figure」가 되어 나가므로 화면에는 빈 차트만 보인다 — 까닭은
        ChartWarn 으로 남긴다. 실제로 System.Json 전환 때 표본 두 개가 그렇게 조용히 죽어 있었고,
        황금 기준선이 아니었으면 못 찾았다.
        원인을 볼 때는 <c>-dCHART_JSON_DEBUG_RAISE</c> 로 빌드해 예외를 그대로 올린다. }
      {$IFDEF CHART_JSON_DEBUG_RAISE}
      raise;
      {$ENDIF}
      // 관용 파싱 계약("미지원/비정형 속성은 무시, 실패 시 빈 figure") — 편집 중인 JSON 이
      // 실시간으로 들어오는 경로라 예외 대신 빈 figure 를 반환한다. 부분 파싱 결과는 폐기
      // (이 지점에서 삼키지 않으면 Result 가 누수된 채 예외 전파).
      on E: Exception do
      begin
        ChartWarn(Format('Chart: the figure could not be read: %s: %s', [E.ClassName, E.Message]));
        FreeAndNil(Result);
        Result := TChartFigure.Create;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

class function TChartJson.ToJson(AFigure: TChartFigure): string;
begin
  var LRoot := TJsonObject.Create;
  try
    { 주의: <b>System.Json 은 부모가 만들어 준다.</b> RTL 처럼 「따로 만들어 AddPair 로 붙이는」
      구조가 아니라 <c>A[]</c>·<c>O[]</c>·<c>AddObject</c> 가 그 자리에 만들어 돌려주고
      <b>부모가 소유</b>한다 — 돌려받은 것을 Free 하면 이중 해제다. }
    var LData := LRoot.A['data'];

    for var LTrace in AFigure.Data do
    begin
      var LObj := LData.AddObject;
      LObj.S['type'] := LTrace.TraceType;
      if LTrace.Name <> '' then
      begin
        LObj.S['name'] := LTrace.Name;
      end;

      if Length(LTrace.X) > 0 then
      begin
        { NumArrayToJson 이 만든 배열은 여기서 <b>소유권을 넘긴다</b>. }
        LObj.A['x'] := NumArrayToJson(LTrace.X);
      end;

      if Length(LTrace.Y) > 0 then
      begin
        LObj.A['y'] := NumArrayToJson(LTrace.Y);
      end;

      if LTrace.TraceType = 'scatter' then
      begin
        case LTrace.Mode of
          cptmLines: LObj.S['mode'] := 'lines';
          cptmMarkers: LObj.S['mode'] := 'markers';
          cptmLinesMarkers: LObj.S['mode'] := 'lines+markers';
        end;

        var LLine := LObj.O['line'];
        LLine.S['color'] := ChartColorToString(LTrace.Line.Color);
        LLine.F['width'] := LTrace.Line.Width;
      end;
    end;

    var LLayout := LRoot.O['layout'];
    LLayout.B['showlegend'] := AFigure.Layout.ShowLegend;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

end.
