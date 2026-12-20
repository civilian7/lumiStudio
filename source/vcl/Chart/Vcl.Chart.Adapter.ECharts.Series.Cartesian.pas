/// <summary>ECharts option 어댑터 — Cartesian 시리즈 핸들러(line/area/bar/pictorialBar/scatter/candlestick).
/// initialization 에서 레지스트리에 등록한다. 막대·라인/영역의 스택 누적·밴드 방출은 RegisterFinalizer 로
/// 시리즈 루프가 끝난 뒤에 한다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Cartesian;

interface

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.Math,
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Adapter.ECharts.Comp.Decoration,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

// scatter(Cartesian) — 마커·버블 크기·visualMap 색.
procedure HandleScatter(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LSX: TArray<Double>;
  var LSY: TArray<Double>;
  if ACtx.DsUse then
  begin
    // data 없이 dataset 열(encode.x / encode.y)에서 — 오케스트레이터가 열을 뽑아 둔다.
    LSX := ACtx.DsX;
    LSY := ACtx.DsY;
  end
  else
  begin
    EChartsScatterData(LDataArr, LSX, LSY);
  end;

  var LT := ACtx.Figure.AddScatter(LSX, LSY, ARec.Name);
  LT.Mode := cptmMarkers;
  LT.Marker.Color := ARec.Color;

  // symbolSize 숫자 → 단일 크기
  if ASeries.Values['symbolSize'].Typ in CP_JSON_NUMERIC then
  begin
    LT.Marker.Size := ASeries.Values['symbolSize'].FloatValue;
  end;

  // data[2] 있으면 버블(크기)
  var LSZ := EChartsScatterCol(LDataArr, 2);
  var LBubble := EChartsBubbleSizes(LSZ);
  if Length(LBubble) > 0 then
  begin
    LT.Marker.SizeArray := LBubble;
  end;

  // visualMap → 포인트별 색
  var LVMC := ParseVisualMapColors(ACtx.Root, LDataArr, LSY);
  if Length(LVMC) > 0 then
  begin
    LT.Marker.ColorArray := LVMC;
  end;
end;

// candlestick — data [[open,close,low,high]] → O/H/L/C.
procedure HandleCandlestick(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LO: TArray<Double>;
  var LH: TArray<Double>;
  var LLo: TArray<Double>;
  var LC: TArray<Double>;
  EChartsOHLC(LDataArr, LO, LH, LLo, LC);
  var LCX: TArray<Double>;
  SetLength(LCX, Length(LO));
  for var K := 0 to High(LO) do
  begin
    LCX[K] := K;
  end;

  ACtx.Figure.AddCandlestick(LCX, LO, LH, LLo, LC, ARec.Name);
end;

// bar / pictorialBar (비-polar) — 스택 처리 위해 지연 누적(finalizer 가 방출).
procedure HandleBar(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LRec := ARec;   // Data 대입 위한 가변 복사
  var LDataArr := JArrOrNil(ASeries, 'data');
  // pictorialBar 는 심볼 미지원 → 일반 막대로 근사
  if ACtx.DsUse then
  begin
    LRec.Data := ACtx.DsY;
  end
  else
  begin
    LRec.Data := EChartsNumData(LDataArr);
    LRec.PointColors := EChartsPointColors(LDataArr);   // 데이터별 itemStyle.color(개별 막대 색)
  end;

  // showBackground — 막대 뒤 축 전체 배경 트랙(backgroundStyle.color, 기본 반투명 회색).
  if JBoolOrDef(ASeries, 'showBackground', False) then
  begin
    LRec.ShowBackground := True;
    LRec.BackgroundColor := CPParseColor(
      JStrOrDef(ASeries, 'backgroundStyle.color', 'rgba(180,180,180,0.2)'),
      SCArgb($33B4B4B4));
  end;

  ACtx.BarList.Add(LRec);   // bar 는 스택 처리 위해 지연
end;

// line / area — 쌍 데이터는 즉시 방출, 숫자/스택 데이터는 지연 누적(finalizer 가 방출).
procedure HandleLine(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LRec := ARec;   // Data 대입 위한 가변 복사
  var LDataArr := JArrOrNil(ASeries, 'data');
  if (LRec.Stack = '') and EChartsIsPairData(LDataArr) then
  begin
    // [x,y] 숫자쌍 라인/영역 (값축) — 인덱스 X 우회, 실제 X 사용
    var LPX: TArray<Double>;
    var LPY: TArray<Double>;
    EChartsScatterData(LDataArr, LPX, LPY);
    if LRec.IsArea then
    begin
      var LTA := ACtx.Figure.AddArea(LPX, LPY, LRec.Name);
      // areaStyle.opacity(기본 0.7) 를 채움 알파로. 선은 불투명.
      var LAlphaP := Round(EnsureRange(LRec.AreaOpacity, 0, 1) * 255);
      LTA.Fill.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or (Cardinal(LAlphaP) shl 24));
      LTA.Line.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or $FF000000);
      LTA.Smooth := LRec.Smooth;
      if LRec.Gradient then
      begin
        LTA.Fill.Gradient := True;
        LTA.Fill.Color := LRec.Color;
        LTA.Fill.Color2 := LRec.GradColor2;
      end;

      if LRec.VRight then
      begin
        LTA.VAxis := cvaRight;
      end;

      if LRec.HTop then
      begin
        LTA.HAxis := chaTop;
      end;
    end
    else
    begin
      var LTL := ACtx.Figure.AddScatter(LPX, LPY, LRec.Name);
      LTL.Mode := cptmLines;
      LTL.Line.Color := LRec.Color;
      LTL.Smooth := LRec.Smooth;
      LTL.EndLabel := LRec.EndLabel;
      LTL.Line.Dash := LRec.LineDash;
      if LRec.HasLineWidth then
      begin
        LTL.Line.Width := LRec.LineWidth;
      end;

      // 마커(symbol/showSymbol/itemStyle) — 쌍 데이터 라인도 반영.
      if LRec.ShowSymbol and (LRec.SymbolShape <> cpssNone) then
      begin
        LTL.Mode := cptmLinesMarkers;
        LTL.Marker.Shape := LRec.SymbolShape;
        if LRec.HasSymbolSize then
        begin
          LTL.Marker.Size := LRec.SymbolSize;
        end
        else
        begin
          LTL.Marker.Size := 7;
        end;

        if LRec.HasMarkerColor then
        begin
          LTL.Marker.Color := LRec.MarkerColor;
        end
        else
        begin
          LTL.Marker.Color := LRec.Color;
        end;

        LTL.Marker.BorderColor := LRec.BorderColor;
        LTL.Marker.BorderWidth := LRec.BorderWidth;
      end;

      if LRec.VRight then
      begin
        LTL.VAxis := cvaRight;
      end;

      if LRec.HTop then
      begin
        LTL.HAxis := chaTop;
      end;
    end;
  end
  else
  begin
    if ACtx.DsUse then
    begin
      LRec.Data := ACtx.DsY;
    end
    else
    begin
      LRec.Data := EChartsNumData(LDataArr);
    end;

    ACtx.BandGroups.Add(LRec);   // line/area 는 스택 처리 위해 지연
  end;
end;

// 루프 후 flush — line/area 스택 그룹 누적·밴드, 그리고 막대 그룹/스택.
procedure FinalizeCartesian(ACtx: TChartEChartsContext);
begin
  var LList := ACtx.BandGroups;

  // line/area — 스택 그룹별 누적
  var LDone: TArray<Boolean>;
  SetLength(LDone, LList.Count);
  for var I := 0 to LList.Count - 1 do
  begin
    if LDone[I] then
    begin
      Continue;
    end;

    if LList[I].Stack = '' then
    begin
      EmitEChartsSeries(ACtx.Figure, LList[I], LList[I].Data);
      LDone[I] := True;
      Continue;
    end;

    // 같은 stack 그룹 인덱스 수집(순서 유지)
    var LGroup: TArray<Integer>;
    for var J := I to LList.Count - 1 do
    begin
      if (not LDone[J]) and (LList[J].Stack = LList[I].Stack) then
      begin
        LGroup := LGroup + [J];
      end;
    end;

    // 누적 레벨 계산
    var LN := Length(LList[LGroup[0]].Data);
    var LRun: TArray<Double>;
    SetLength(LRun, LN);
    var LLevels: TArray<TArray<Double>>;
    SetLength(LLevels, Length(LGroup));
    { 주의: 빈 값('-' = NaN)은 누적에 더하지 않는다 — 더하면 그 칸의 누적이 NaN 이 되어 <b>위에 쌓인
      시리즈 전부</b>가 그 점을 잃는다. 빈 칸은 그 시리즈의 레벨에서만 NaN 으로 둔다(ECharts 와 같다). }
    for var G := 0 to High(LGroup) do
    begin
      var LD := LList[LGroup[G]].Data;
      for var K := 0 to LN - 1 do
      begin
        if (K < Length(LD)) and not IsNan(LD[K]) then
        begin
          LRun[K] := LRun[K] + LD[K];
        end;
      end;

      LLevels[G] := Copy(LRun);
      for var K := 0 to LN - 1 do
      begin
        if (K < Length(LD)) and IsNan(LD[K]) then
        begin
          LLevels[G][K] := NaN;
        end;
      end;
    end;

    if LList[LGroup[0]].IsArea then
    begin
      // 면적 스택: 위(큰 누적)부터 그려 아래를 덮음 + y축 0 기준
      var LTop := 0.0;
      var LNegative := False;
      for var G := 0 to High(LGroup) do
      begin
        for var K := 0 to LN - 1 do
        begin
          var LV := LLevels[G][K];
          if IsNan(LV) then
          begin
            Continue;
          end;

          LTop := Max(LTop, LV);
          if LV < 0 then
          begin
            LNegative := True;
          end;
        end;
      end;

      // 축 범위를 사용자가 정했거나 음수가 섞였으면 자동 범위에 맡긴다(0 기준 고정은 음수를 잘라 낸다).
      if ACtx.Figure.Layout.YAxis.AutoRange and not LNegative and (LTop > 0) then
      begin
        ACtx.Figure.Layout.YAxis.SetRange(0, LTop * 1.05);
      end;
      for var G := High(LGroup) downto 0 do
      begin
        EmitEChartsSeries(ACtx.Figure, LList[LGroup[G]], LLevels[G]);
      end;
    end
    else
    begin
      // 첫 시리즈가 area 가 아니지만 그룹에 area 가 있으면 → 밴드(투명 base, 예: confidence-band)
      var LHasArea := False;
      for var G in LGroup do
      begin
        if LList[G].IsArea then
        begin
          LHasArea := True;
          Break;
        end;
      end;

      if LHasArea then
      begin
        for var G := 0 to High(LGroup) do
        begin
          var LBaseLevel: TArray<Double>;
          if G = 0 then
          begin
            SetLength(LBaseLevel, LN);   // 0
          end
          else
          begin
            LBaseLevel := LLevels[G - 1];
          end;

          EmitEChartsBand(ACtx.Figure, LList[LGroup[G]], LLevels[G], LBaseLevel);
        end;
      end
      else
      begin
        for var G := 0 to High(LGroup) do
        begin
          EmitEChartsSeries(ACtx.Figure, LList[LGroup[G]], LLevels[G]);
        end;
      end;
    end;

    for var G in LGroup do
    begin
      LDone[G] := True;
    end;
  end;

  // bar — 비스택 그룹 + 동일 stack 누적
  EmitEChartsBars(ACtx.Figure, ACtx.BarList, ACtx.Horizontal);
end;

initialization
  TChartEChartsRegistry.RegisterSeries('line', HandleLine);
  TChartEChartsRegistry.RegisterSeries('area', HandleLine);
  TChartEChartsRegistry.RegisterSeries('bar', HandleBar);
  TChartEChartsRegistry.RegisterSeries('pictorialBar', HandleBar);
  TChartEChartsRegistry.RegisterSeries('scatter', HandleScatter);
  TChartEChartsRegistry.RegisterSeries('candlestick', HandleCandlestick);
  TChartEChartsRegistry.RegisterFinalizer(FinalizeCartesian);

end.
