unit Vcl.Chart.Adapter.ECharts.Registry;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Data;
{$ENDREGION}

type
  TChartEChartsSeriesProc = reference to procedure(ACtx: TChartEChartsContext;
    ASeries: TJsonObject; const ARec: TChartESeries; ASeriesIndex: Integer);
  TChartEChartsFinalizeProc = reference to procedure(ACtx: TChartEChartsContext);

  /// <summary>ECharts 시리즈 타입별 파서와 마무리 훅을 등록·조회하는 전역 레지스트리.</summary>
  TChartEChartsRegistry = class
  strict private
    class var FFinalizers: TList<TChartEChartsFinalizeProc>;
    class var FSeries: TDictionary<string, TChartEChartsSeriesProc>;
    class destructor Destroy;
  private
    class function FinalizerList: TList<TChartEChartsFinalizeProc>;
    class function SeriesMap: TDictionary<string, TChartEChartsSeriesProc>;
  public
    /// <summary>등록된 마무리 훅의 스냅샷. 등록 순서대로 담긴다.</summary>
    class function  Finalizers: TArray<TChartEChartsFinalizeProc>;
    /// <summary>시리즈 타입의 파서를 찾는다(대소문자 무시). 없으면 nil.</summary>
    class function  FindSeries(const AType: string): TChartEChartsSeriesProc;
    /// <summary>마무리 훅을 목록 끝에 추가한다. 중복은 검사하지 않는다.</summary>
    class procedure RegisterFinalizer(const AProc: TChartEChartsFinalizeProc);
    /// <summary>시리즈 타입(대소문자 무시)에 파서를 등록한다. 같은 타입이면 덮어쓴다.</summary>
    class procedure RegisterSeries(const AType: string; const AProc: TChartEChartsSeriesProc);
  end;

implementation

class destructor TChartEChartsRegistry.Destroy;
begin
  FreeAndNil(FFinalizers);
  FreeAndNil(FSeries);
end;

class function TChartEChartsRegistry.FinalizerList: TList<TChartEChartsFinalizeProc>;
begin
  if FFinalizers = nil then
  begin
    FFinalizers := TList<TChartEChartsFinalizeProc>.Create;
  end;

  Result := FFinalizers;
end;

class function TChartEChartsRegistry.FindSeries(const AType: string): TChartEChartsSeriesProc;
begin
  if not SeriesMap.TryGetValue(LowerCase(AType), Result) then
  begin
    Result := nil;
  end;
end;

class function TChartEChartsRegistry.Finalizers: TArray<TChartEChartsFinalizeProc>;
begin
  Result := FinalizerList.ToArray;
end;

class procedure TChartEChartsRegistry.RegisterFinalizer(const AProc: TChartEChartsFinalizeProc);
begin
  FinalizerList.Add(AProc);
end;

class procedure TChartEChartsRegistry.RegisterSeries(const AType: string; const AProc: TChartEChartsSeriesProc);
begin
  SeriesMap.AddOrSetValue(LowerCase(AType), AProc);
end;

class function TChartEChartsRegistry.SeriesMap: TDictionary<string, TChartEChartsSeriesProc>;
begin
  if FSeries = nil then
  begin
    FSeries := TDictionary<string, TChartEChartsSeriesProc>.Create;
  end;

  Result := FSeries;
end;

end.
