/// <summary>ECharts option 어댑터 — 관계형 시리즈 핸들러(sankey/graph/parallel). initialization 에서
/// 레지스트리에 등록한다. 노드·링크 해석은 Data 유닛의 EChartsNodeLinks·ResolveNode 를 쓴다.
/// ECharts 의 parallel 만 등록한다 — parcoords·parcats 는 Plotly 스키마(Vcl.Chart.Core.Json)의 타입이다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Graph;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Json,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

// sankey — nodes/links → 소스/타겟/값/라벨 평탄화(Data.pas 공용 파서).
procedure HandleSankey(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LSrc: TArray<Double>;
  var LTgt: TArray<Double>;
  var LVal: TArray<Double>;
  var LLbls: TArray<string>;
  EChartsNodeLinks(ASeries, LSrc, LTgt, LVal, LLbls);
  var LSk := ACtx.Figure.AddSankey(LSrc, LTgt, LVal, LLbls);

  // orient:'vertical' → 상→하 흐름.
  if SameText(JStrOrDef(ASeries, 'orient', 'horizontal'), 'vertical') then
  begin
    LSk.Orientation := cpoVertical;
  end;
end;

// graph(관계 네트워크) — nodes/links → 소스/타겟/라벨(값은 미사용).
procedure HandleGraph(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LSrc: TArray<Double>;
  var LTgt: TArray<Double>;
  var LVal: TArray<Double>;
  var LLbls: TArray<string>;
  EChartsNodeLinks(ASeries, LSrc, LTgt, LVal, LLbls);
  var LTr := ACtx.Figure.AddGraph(LSrc, LTgt, LLbls);

  // 레이아웃 — circular(원형) 또는 노드 명시 x/y(cartesian/none). 없으면 렌더러 force.
  var LN := Length(LLbls);
  var LLayout := LowerCase(JStrOrDef(ASeries, 'layout', ''));
  var LCoord := LowerCase(JStrOrDef(ASeries, 'coordinateSystem', ''));

  if (LLayout = 'circular') and (LN > 0) then
  begin
    var LCX: TArray<Double>;
    var LCY: TArray<Double>;
    SetLength(LCX, LN);
    SetLength(LCY, LN);
    for var I := 0 to LN - 1 do
    begin
      var LA := 2 * Pi * I / LN - Pi / 2;   // 12시부터 시계방향
      LCX[I] := Cos(LA);
      LCY[I] := Sin(LA);
    end;

    LTr.GraphLayoutX := LCX;
    LTr.GraphLayoutY := LCY;
  end
  else
  if (LLayout = 'none') or (LLayout = '') or (LCoord <> '') then
  begin
    // 노드 명시 좌표(data[i].x/y) 수집 — 전부 있으면 고정 배치. nodes 는 data 의 별칭.
    var LData := EChartsGraphNodes(ASeries);
    if (LData <> nil) and (LData.Count >= LN) and (LN > 0) then
    begin
      var LNX: TArray<Double>;
      var LNY: TArray<Double>;
      SetLength(LNX, LN);
      SetLength(LNY, LN);
      var LAll := True;
      for var I := 0 to LN - 1 do
      begin
        if JIsObj(LData.Values[I]) then
        begin
          var LNode := LData.Values[I].ObjectValue;
          if (LNode.Values['x'].Typ in CP_JSON_NUMERIC) and (LNode.Values['y'].Typ in CP_JSON_NUMERIC) then
          begin
            LNX[I] := LNode.Values['x'].FloatValue;
            LNY[I] := LNode.Values['y'].FloatValue;
          end
          else
          begin
            LAll := False;
            Break;
          end;
        end
        else
        begin
          LAll := False;
          Break;
        end;
      end;

      if LAll then
      begin
        LTr.GraphLayoutX := LNX;
        LTr.GraphLayoutY := LNY;
      end;
    end;
  end;
end;

// parallel(평행좌표) — data [[v0,v1,...],...] → 차원별 배열로 전치.
procedure HandleParallel(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');
  if (LDataArr <> nil) and (LDataArr.Count > 0) and (LDataArr.Values[0].Typ = jdtArray) then
  begin
    var LNDim := LDataArr.Values[0].ArrayValue.Count;
    // 행 수만큼 선할당 후 인덱스 기록 — 루프 내 배열 연결(+)은 행 수 제곱의 복사 비용.
    var LDims: TArray<TArray<Double>>;
    SetLength(LDims, LNDim, LDataArr.Count);
    var LRn := 0;
    for var R := 0 to LDataArr.Count - 1 do
    begin
      if LDataArr.Values[R].Typ = jdtArray then
      begin
        var LRow := LDataArr.Values[R].ArrayValue;
        for var D := 0 to LNDim - 1 do
        begin
          var LDv := NaN;
          if (D < LRow.Count) and (LRow.Values[D].Typ in CP_JSON_NUMERIC) then
          begin
            LDv := LRow.Values[D].FloatValue;
          end;

          LDims[D][LRn] := LDv;
        end;

        Inc(LRn);
      end;
    end;

    // 비배열 행이 있었으면 실제 행 수로 절단
    if LRn < LDataArr.Count then
    begin
      for var D := 0 to LNDim - 1 do
      begin
        SetLength(LDims[D], LRn);
      end;
    end;

    // parallelAxis[].name → 차원 라벨(root 레벨).
    var LNames: TArray<string>;
    var LPax := ACtx.Root.Values['parallelAxis'];
    if LPax.Typ = jdtArray then
    begin
      var LPaxArr := LPax.ArrayValue;
      SetLength(LNames, LPaxArr.Count);
      for var A := 0 to LPaxArr.Count - 1 do
      begin
        if JIsObj(LPaxArr.Values[A]) then
        begin
          LNames[A] := JStrOrDef(LPaxArr.Values[A].ObjectValue, 'name', '');
        end;
      end;
    end;

    ACtx.Figure.AddParallelCoords(LDims, LNames, ARec.Name);
  end;
end;

initialization
  TChartEChartsRegistry.RegisterSeries('sankey', HandleSankey);
  TChartEChartsRegistry.RegisterSeries('graph', HandleGraph);
  TChartEChartsRegistry.RegisterSeries('parallel', HandleParallel);

end.
