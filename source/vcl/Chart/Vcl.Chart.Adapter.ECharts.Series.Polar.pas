/// <summary>ECharts option 어댑터 — 극좌표 계열 핸들러(gauge/radar). initialization 에서 레지스트리에 등록한다.
/// 주의: 극좌표 line/scatter(coordinateSystem='polar')와 극좌표 bar/pictorialBar 는 LTy 가 line·scatter·bar 라
/// 여기로 오지 않는다 — 오케스트레이터 상단의 좌표계 가드가 Cartesian 핸들러보다 먼저 처리해야 하기 때문이다.
/// indicator 는 radar 의 축 설정이지 시리즈 타입이 아니라 등록하지 않는다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Polar;

interface

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Math,
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

const
  // 게이지 눈금 분할 수 상한 — 렌더러가 이 횟수만큼 그린다.
  GAUGE_MAX_SPLITS = 360;

// '75%' → 0.75, 0..1 숫자 → 그대로. 그 외 ADefault.
function GaugePct(AVal: TJsonDataValueHelper; ADefault: Double): Double;
begin
  Result := ADefault;
  { 주의: 홑값이 레코드가 되면서 Assigned 로 「값이 있나」를 물을 수 없다 — 갈래로 묻는다. }
  if AVal.Typ = jdtNone then
  begin
    Exit;
  end;

  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := AVal.FloatValue;
    Exit;
  end;

  var LS := Trim(AVal.Value);
  if LS.EndsWith('%') then
  begin
    var LNum: Double;
    if TryStrToFloat(LS.Substring(0, LS.Length - 1), LNum, TFormatSettings.Invariant) then
    begin
      Result := LNum / 100;
    end;
  end;
end;

// axisLine.lineStyle.color 배열([[frac,color], ...]) → 색 구간.
procedure ParseGaugeSegments(ALineStyle: TJsonObject; AGauge: TChartGaugeStyle);
begin
  if not Assigned(ALineStyle) then
  begin
    Exit;
  end;

  var LColV := ALineStyle.Values['color'];
  if not (LColV.Typ = jdtArray) then
  begin
    Exit;
  end;

  var LSegs: TArray<TChartGaugeSegment>;
  for var I := 0 to LColV.ArrayValue.Count - 1 do
  begin
    var LPair := LColV.ArrayValue.Values[I];
    if (LPair.Typ = jdtArray) and (LPair.ArrayValue.Count >= 2) then
    begin
      // 분율이 문자열 숫자("0.3")로 오는 생성기 관용 처리 — as 캐스트는 EInvalidCast.
      var LStopVal: Double;
      var LItem0 := LPair.ArrayValue.Values[0];
      if LItem0.Typ in CP_JSON_NUMERIC then
      begin
        LStopVal := LItem0.FloatValue;
      end
      else
      if not TryStrToFloat(LItem0.Value, LStopVal, TFormatSettings.Invariant) then
      begin
        Continue;
      end;

      var LSeg: TChartGaugeSegment;
      LSeg.Stop := LStopVal;
      LSeg.Color := CPParseColor(LPair.ArrayValue.Values[1].Value, SCArgb($FFCCCCCC));
      LSegs := LSegs + [LSeg];
    end;
  end;

  AGauge.Segments := LSegs;
end;

// offsetCenter 성분 → 반지름 대비 분율. '40%'→0.4, px 숫자→/200(기준 반지름).
function GaugeOffsetFrac(AVal: TJsonDataValueHelper; ADefault: Double): Double;
begin
  Result := ADefault;
  if AVal.Typ = jdtNone then
  begin
    Exit;
  end;

  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := AVal.FloatValue / 200;
    Exit;
  end;

  var LS := Trim(AVal.Value);
  if LS.EndsWith('%') then
  begin
    var LNum: Double;
    if TryStrToFloat(LS.Substring(0, LS.Length - 1), LNum, TFormatSettings.Invariant) then
    begin
      Result := LNum / 100;
    end;
  end;
end;

// AObj 의 AKey(title/detail) 하위 offsetCenter[x,y] → 반지름 분율. 없으면 기본값 유지.
// 반환: offsetCenter 를 실제로 읽었으면 True.
function ReadGaugeOffset(AObj: TJsonObject; const AKey: string; var AX, AY: Double): Boolean;
begin
  Result := False;
  if not Assigned(AObj) then
  begin
    Exit;
  end;

  var LSub := AObj.Values[AKey].ObjectValue;
  if not Assigned(LSub) then
  begin
    Exit;
  end;

  var LOff := LSub.Values['offsetCenter'];
  if (LOff.Typ = jdtArray) and (LOff.ArrayValue.Count >= 2) then
  begin
    AX := GaugeOffsetFrac(LOff.ArrayValue.Values[0], AX);
    AY := GaugeOffsetFrac(LOff.ArrayValue.Values[1], AY);
    Result := True;
  end;
end;

// gauge — ECharts gauge series 전체 파싱: 값/이름·min/max·start/endAngle·색구간·눈금·
// detail·title·progress·pointer·center/radius·offsetCenter(시리즈+항목별).
procedure HandleGauge(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LVals: TArray<Double>;
  var LLbls: TArray<string>;
  EChartsPieData(LDataArr, LVals, LLbls);
  if Length(LVals) = 0 then
  begin
    LVals := [0];
  end;

  var LMin := JNumOrDef(ASeries, 'min', 0);
  var LMax := JNumOrDef(ASeries, 'max', 100);

  var LTr := ACtx.Figure.AddGauge(LVals[0], LMin, LMax, ARec.Name);
  var LG := LTr.Gauge;
  LG.Values := LVals;
  LG.Names := LLbls;
  LG.Min := LMin;
  LG.Max := LMax;

  // ECharts 기본 270°(225°→-45°). startAngle/endAngle 명시 시 그 값.
  LG.StartAngleDeg := JNumOrDef(ASeries, 'startAngle', 225);
  LG.EndAngleDeg := JNumOrDef(ASeries, 'endAngle', -45);
  // 주의: 눈금 수는 렌더러가 그 횟수만큼 그린다 — 바깥 값이 크면 그리기가 멈춘다. ECharts 기본 10.
  LG.SplitNumber := EnsureRange(EChartsRoundOr(JNumOrDef(ASeries, 'splitNumber', 10), 10), 1, GAUGE_MAX_SPLITS);

  // axisLine — 두께·색 구간·roundCap.
  var LAxisLine := JObjOrNil(ASeries, 'axisLine');
  if Assigned(LAxisLine) then
  begin
    var LLineStyle := JObjOrNil(LAxisLine, 'lineStyle');
    if Assigned(LLineStyle) then
    begin
      LG.AxisWidth := JNumOrDef(LLineStyle, 'width', 0);
    end;

    ParseGaugeSegments(LLineStyle, LG);
    LG.RoundCap := JBoolOrDef(LAxisLine, 'roundCap', False);
  end;

  // 눈금·라벨·바늘·상세·제목 표시 플래그.
  LG.ShowAxisTick := JBoolOrDef(ASeries, 'axisTick.show', True);
  LG.TickSplitNumber := EnsureRange(EChartsRoundOr(JNumOrDef(ASeries, 'axisTick.splitNumber', 5), 5), 1, GAUGE_MAX_SPLITS);
  LG.ShowSplitLine := JBoolOrDef(ASeries, 'splitLine.show', True);
  LG.ShowAxisLabel := JBoolOrDef(ASeries, 'axisLabel.show', True);
  LG.ShowPointer := JBoolOrDef(ASeries, 'pointer.show', True);
  LG.ShowTitle := JBoolOrDef(ASeries, 'title.show', True);
  LG.ShowDetail := JBoolOrDef(ASeries, 'detail.show', True);
  LG.DetailFormatter := JStrOrDef(ASeries, 'detail.formatter', '{value}');

  // progress 아크.
  LG.ShowProgress := JBoolOrDef(ASeries, 'progress.show', False);
  LG.ProgressWidth := JNumOrDef(ASeries, 'progress.width', 0);
  if JBoolOrDef(ASeries, 'progress.roundCap', False) then
  begin
    LG.RoundCap := True;
  end;

  // itemStyle.color — progress/바늘 색(auto/inherit 는 자동).
  var LItemCol := JStrOrDef(ASeries, 'itemStyle.color', '');
  if (LItemCol <> '') and not SameText(LItemCol, 'auto') and not SameText(LItemCol, 'inherit') then
  begin
    LG.HasItemColor := True;
    LG.ItemColor := CPParseColor(LItemCol, SCArgb($FF1F77B4));
  end;

  // center/radius.
  var LCenter := ASeries.Values['center'];
  if (LCenter.Typ = jdtArray) and (LCenter.ArrayValue.Count >= 2) then
  begin
    LG.CenterX01 := GaugePct(LCenter.ArrayValue.Values[0], 0.5);
    LG.CenterY01 := GaugePct(LCenter.ArrayValue.Values[1], 0.5);
  end;

  var LRadius := ASeries.Values['radius'];
  if LRadius.Typ = jdtString then
  begin
    LG.Radius01 := GaugePct(LRadius, 0.75);
  end;

  // 시리즈 레벨 detail/title offsetCenter.
  var LTOffX: Double := LG.TitleOffX;
  var LTOffY: Double := LG.TitleOffY;
  ReadGaugeOffset(ASeries, 'title', LTOffX, LTOffY);
  LG.TitleOffX := LTOffX;
  LG.TitleOffY := LTOffY;

  var LDOffX: Double := LG.DetailOffX;
  var LDOffY: Double := LG.DetailOffY;
  ReadGaugeOffset(ASeries, 'detail', LDOffX, LDOffY);
  LG.DetailOffX := LDOffX;
  LG.DetailOffY := LDOffY;

  // 항목별 offsetCenter — 하나라도 있으면 항목 배열 구성(없는 항목은 시리즈 기본).
  if Assigned(LDataArr) then
  begin
    var LHasItemOff := False;
    var LITx: TArray<Double>;
    var LITy: TArray<Double>;
    var LIDx: TArray<Double>;
    var LIDy: TArray<Double>;
    SetLength(LITx, Length(LVals));
    SetLength(LITy, Length(LVals));
    SetLength(LIDx, Length(LVals));
    SetLength(LIDy, Length(LVals));
    for var I := 0 to High(LVals) do
    begin
      LITx[I] := LG.TitleOffX;
      LITy[I] := LG.TitleOffY;
      LIDx[I] := LG.DetailOffX;
      LIDy[I] := LG.DetailOffY;
      if (I < LDataArr.Count) and (JIsObj(LDataArr.Values[I])) then
      begin
        var LItemObj := LDataArr.Values[I].ObjectValue;
        if ReadGaugeOffset(LItemObj, 'title', LITx[I], LITy[I]) then
        begin
          LHasItemOff := True;
        end;

        if ReadGaugeOffset(LItemObj, 'detail', LIDx[I], LIDy[I]) then
        begin
          LHasItemOff := True;
        end;
      end;
    end;

    if LHasItemOff then
    begin
      LG.ItemTitleOffX := LITx;
      LG.ItemTitleOffY := LITy;
      LG.ItemDetailOffX := LIDx;
      LG.ItemDetailOffY := LIDy;
    end;
  end;
end;

// radar — root.radar.indicator 라벨 + data 엔트리별 값셋을 겹쳐 그린다.
procedure HandleRadar(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LSets: TArray<TArray<Double>>;
  var LNames: TArray<string>;
  var LLbls: TArray<string>;
  EChartsRadarSets(ACtx.Root, ASeries, LSets, LNames, LLbls);

  { ECharts 는 축마다 indicator 의 min..max 로 잰다 — 지표가 모두 max 를 주면 그 눈금을 트레이스에 실어 넘기고
    값은 원래 값 그대로 둔다(툴팁이 실제 값을 보인다). 하나라도 없으면 레이더 트레이스들이 공통 최댓값을 나눠 갖는다. }
  var LMins: TArray<Double>;
  var LMaxs: TArray<Double>;
  if not EChartsRadarBounds(ACtx.Root, LMins, LMaxs) then
  begin
    LMins := nil;
    LMaxs := nil;
  end;

  // 각 data 엔트리(도시별 등)를 겹쳐 그린다.
  for var Ri := 0 to High(LSets) do
  begin
    var LRadTr := ACtx.Figure.AddRadar(LSets[Ri], LLbls, LMaxs, LMins);
    if LNames[Ri] <> '' then
    begin
      LRadTr.Name := LNames[Ri];
    end
    else
    begin
      LRadTr.Name := ARec.Name;
    end;

    // 겹침 → 반투명 채움 + 불투명 외곽선.
    LRadTr.Fill.Color := SCArgb((CPColorwayAt(Ri).Value and $00FFFFFF) or $50000000);
    LRadTr.Line.Color := CPColorwayAt(Ri);
  end;
end;

initialization
  TChartEChartsRegistry.RegisterSeries('gauge', HandleGauge);
  TChartEChartsRegistry.RegisterSeries('radar', HandleRadar);

end.
