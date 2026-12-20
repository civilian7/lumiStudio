/// <summary>ECharts option 어댑터 — map 시리즈 핸들러. initialization 에서 레지스트리에 등록한다.
/// 주의: geo 좌표 산점·이펙트산점(coordinateSystem='geo')과 lines 오버레이는 LTy 가 scatter·effectscatter·
/// lines 라 여기로 오지 않고 오케스트레이터 상단의 가드가 처리한다. lines 는 geo 트레이스가 없으면 일반 라인
/// 폴백으로 떨어져야 하는데, 레지스트리에 걸리면 오케스트레이터가 Continue 해 그 폴백이 막힌다.
/// 세 경로가 공유하는 베이스 지도 트레이스는 TChartEChartsContext.GeoMapTrace(AFigure 소유 — 여기서 Free 하지 않는다)다.</summary>
unit Vcl.Chart.Adapter.ECharts.Series.Map;

interface

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Json,
  Vcl.Chart.Core.Json,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

// map — GeoJSON(인라인 우선, 없으면 map 이름을 리졸버 훅으로 해석) + 지역별 값 → 코로플레스.
// 최초로 생성된 맵 트레이스를 ACtx.GeoMapTrace 에 보관해 후속 geo-scatter/lines 오버레이 베이스로 공유.
procedure HandleMap(ACtx: TChartEChartsContext; ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
begin
  var LDataArr := JArrOrNil(ASeries, 'data');

  // GeoJSON: 인라인 geoJson 필드 우선, 없으면 map 이름으로 리졸버 훅
  var LGeo := JStrOrDef(ASeries, 'geoJson', '');
  if LGeo = '' then
  begin
    LGeo := JStrOrDef(ACtx.Root, 'geoJson', '');
  end;

  if (LGeo = '') and Assigned(GCPGeoJsonResolver) then
  begin
    var LMapName := JStrOrDef(ASeries, 'map', '');
    if LMapName = '' then
    begin
      var LGeoObj := ACtx.Root.Values['geo'];
      if JIsObj(LGeoObj) then
      begin
        LMapName := JStrOrDef(LGeoObj.ObjectValue, 'map', '');
      end;
    end;

    if LMapName <> '' then
    begin
      LGeo := GCPGeoJsonResolver(LMapName);
    end;
  end;

  if LGeo <> '' then
  begin
    var LNames: TArray<string>;
    var LVals: TArray<Double>;
    if LDataArr <> nil then
    begin
      SetLength(LNames, LDataArr.Count);
      SetLength(LVals, LDataArr.Count);
      var LN := 0;
      for var R := 0 to LDataArr.Count - 1 do
      begin
        if JIsObj(LDataArr.Values[R]) then
        begin
          LNames[LN] := JStrOrDef(LDataArr.Values[R].ObjectValue, 'name', '');
          LVals[LN] := JNumOrDef(LDataArr.Values[R].ObjectValue, 'value', NaN);
          Inc(LN);
        end;
      end;

      SetLength(LNames, LN);
      SetLength(LVals, LN);
    end;

    var LMapTr := ACtx.Figure.AddMap(LGeo, LNames, LVals, 'Viridis');
    if ACtx.GeoMapTrace = nil then
    begin
      ACtx.GeoMapTrace := LMapTr;   // 후속 geo-scatter/lines 오버레이 베이스
    end;
  end;
end;

initialization
  TChartEChartsRegistry.RegisterSeries('map', HandleMap);

end.
