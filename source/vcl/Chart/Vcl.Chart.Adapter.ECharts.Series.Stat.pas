/// <summary>ECharts option 어댑터 — 통계 시리즈 핸들러(boxplot/heatmap). initialization 에서 레지스트리에 등록한다.
/// heatmap 은 coordinateSystem='calendar' 면 달력 히트맵(AddCalendar), 아니면 범주 그리드 히트맵(AddHeatmap)이다 —
/// 둘 다 LTy='heatmap' 이라 하나로 등록하고 핸들러 안에서 좌표계를 가른다. splom 은 루트 키(splom:{...})라
/// 오케스트레이터가 처리한다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Stat;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.DateUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Core.Json.Utils,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry;
{$ENDREGION}

// 오케스트레이터의 yAxis 파싱(obj 또는 [obj] 의 첫 항목)과 동일 로직 — 히트맵 행 범주(data)용.
function GetYAxisObj(ARoot: TJsonObject): TJsonObject;
begin
  Result := nil;
  var LYAxis := ARoot.Values['yAxis'];
  if LYAxis.Typ = jdtArray then
  begin
    if LYAxis.ArrayValue.Count > 0 then
    begin
      Result := LYAxis.ArrayValue.Values[0].ObjectValue;
    end;
  end
  else
  if JIsObj(LYAxis) then
  begin
    Result := LYAxis.ObjectValue;
  end;
end;

// heatmap — coordinateSystem='calendar' 이면 달력 히트맵, 아니면 범주 그리드 히트맵.
procedure HandleHeatmap(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LCoordSys := LowerCase(JStrOrDef(ASeries, 'coordinateSystem', ''));
  if LCoordSys = 'calendar' then
  begin
    // 달력 히트맵 — data [dateStr, value] → 날짜순 값 배열
    if LDataArr <> nil then
    begin
      var LPairs := TList<TPair<Double, Double>>.Create;
      try
        for var R := 0 to LDataArr.Count - 1 do
        begin
          if (LDataArr.Values[R].Typ = jdtArray) and (LDataArr.Values[R].ArrayValue.Count >= 2) then
          begin
            var LDP := LDataArr.Values[R].ArrayValue;
            if LDP.Values[0].Typ = jdtString then
            begin
              // 'yyyy-MM-dd' 또는 'yyyy/MM/dd' 수동 파싱 → TDateTime
              var LParts := SplitString(StringReplace(LDP.Values[0].Value, '/', '-', [rfReplaceAll]), '-');
              if Length(LParts) >= 3 then
              begin
                var LY := StrToIntDef(LParts[0], 0);
                var LMo := StrToIntDef(LParts[1], 0);
                var LDy := StrToIntDef(LParts[2], 0);
                if (LY > 0) and (LMo >= 1) and (LMo <= 12) and (LDy >= 1) and (LDy <= 31) then
                begin
                  var LVv := 0.0;
                  if LDP.Values[1].Typ in CP_JSON_NUMERIC then
                  begin
                    LVv := LDP.Values[1].FloatValue;
                  end;

                  LPairs.Add(TPair<Double, Double>.Create(Double(EncodeDate(LY, LMo, LDy)), LVv));
                end;
              end;
            end;
          end;
        end;

        LPairs.Sort(TComparer<TPair<Double, Double>>.Construct(
          function(const A, B: TPair<Double, Double>): Integer
          begin
            Result := CompareValue(A.Key, B.Key);
          end));

        var LCalV: TArray<Double>;
        SetLength(LCalV, LPairs.Count);
        for var K := 0 to LPairs.Count - 1 do
        begin
          LCalV[K] := LPairs[K].Value;
        end;

        if Length(LCalV) > 0 then
        begin
          ACtx.Figure.AddCalendar(LCalV, 'Greens', ARec.Name);
        end;
      finally
        LPairs.Free;
      end;
    end;
  end
  else
  begin
    // xAxis/yAxis 범주 크기 그리드, data [xIdx, yIdx, value]
    var LYObj := GetYAxisObj(ACtx.Root);
    var LYCats: TArray<string>;
    if LYObj <> nil then
    begin
      LYCats := ReadStrArray(JArrOrNil(LYObj, 'data'));
    end;

    var LCols := Length(ACtx.Categories);
    var LRows := Length(LYCats);
    if (LCols > 0) and (LRows > 0) and (LDataArr <> nil) then
    begin
      ACtx.Figure.Layout.YAxis.AxisType := cpatCategory;
      ACtx.Figure.Layout.YAxis.Categories := LYCats;

      // 값이 없는 칸은 NaN(빈 칸) — 0 으로 두면 0 의 색으로 칠해진다.
      var LZ: TArray<TArray<Double>>;
      SetLength(LZ, LRows, LCols);
      for var R := 0 to LRows - 1 do
      begin
        for var C := 0 to LCols - 1 do
        begin
          LZ[R][C] := NaN;
        end;
      end;

      for var R := 0 to LDataArr.Count - 1 do
      begin
        if (LDataArr.Values[R].Typ = jdtArray) and (LDataArr.Values[R].ArrayValue.Count >= 3) then
        begin
          var LTriple := LDataArr.Values[R].ArrayValue;
          if (LTriple.Values[0].Typ in CP_JSON_NUMERIC) and (LTriple.Values[1].Typ in CP_JSON_NUMERIC)
            and (LTriple.Values[2].Typ in CP_JSON_NUMERIC) then
          begin
            var LCx := EChartsRoundOr(LTriple.Values[0].FloatValue, -1);
            var LCy := EChartsRoundOr(LTriple.Values[1].FloatValue, -1);
            if (LCx >= 0) and (LCx < LCols) and (LCy >= 0) and (LCy < LRows) then
            begin
              LZ[LCy][LCx] := LTriple.Values[2].FloatValue;
            end;
          end;
        end;
      end;

      ACtx.Figure.AddHeatmap(LZ, 'Viridis', ARec.Name);
    end;
  end;
end;

// boxplot — dataset.source 각 행 = 한 박스의 원시값 → AddBoxPlot(요약 계산).
// 숫자 칸만 모은다(나머지는 버림) — 박스 하나의 원시값.
function NumericCells(const ACells: TArray<TJsonDataValueHelper>): TArray<Double>;
begin
  SetLength(Result, Length(ACells));
  var LN := 0;
  for var LV in ACells do
  begin
    if LV.Typ in CP_JSON_NUMERIC then
    begin
      Result[LN] := LV.FloatValue;
      Inc(LN);
    end;
  end;

  SetLength(Result, LN);
end;

procedure HandleBox(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LPos: TArray<Double>;
  var LSets: TArray<TArray<Double>>;

  // series.data(각 항목=한 박스 원시값 배열) 우선 — dataset col0=범주 충돌 회피.
  var LDataArr := JArrOrNil(ASeries, 'data');
  var LNSets := 0;
  if (LDataArr <> nil) and (LDataArr.Count > 0) and (LDataArr.Values[0].Typ = jdtArray) then
  begin
    SetLength(LSets, LDataArr.Count);
    for var R := 0 to LDataArr.Count - 1 do
    begin
      if LDataArr.Values[R].Typ = jdtArray then
      begin
        var LArr := LDataArr.Values[R].ArrayValue;
        var LCells: TArray<TJsonDataValueHelper>;
        SetLength(LCells, LArr.Count);
        for var C := 0 to LArr.Count - 1 do
        begin
          LCells[C] := LArr.Values[C];
        end;

        var LRow := NumericCells(LCells);
        if Length(LRow) > 0 then
        begin
          LSets[LNSets] := LRow;
          Inc(LNSets);
        end;
      end;
    end;
  end
  else
  if Length(ACtx.Dataset.Rows) > 0 then
  begin
    SetLength(LSets, Length(ACtx.Dataset.Rows));
    for var R := 0 to High(ACtx.Dataset.Rows) do
    begin
      var LRow := NumericCells(ACtx.Dataset.Rows[R]);
      if Length(LRow) > 0 then
      begin
        LSets[LNSets] := LRow;
        Inc(LNSets);
      end;
    end;
  end;

  SetLength(LSets, LNSets);
  SetLength(LPos, LNSets);
  for var I := 0 to LNSets - 1 do
  begin
    LPos[I] := I;
  end;

  if Length(LSets) > 0 then
  begin
    var LBoxTr := ACtx.Figure.AddBoxPlot(LPos, LSets, ARec.Name);
    // yAxis 가 범주면 가로 박스(값축=X, 위치축=Y).
    if ACtx.Figure.Layout.YAxis.AxisType = cpatCategory then
    begin
      LBoxTr.Orientation := cpoHorizontal;
    end;
  end;
end;

initialization
  TChartEChartsRegistry.RegisterSeries('heatmap', HandleHeatmap);
  TChartEChartsRegistry.RegisterSeries('boxplot', HandleBox);

end.
