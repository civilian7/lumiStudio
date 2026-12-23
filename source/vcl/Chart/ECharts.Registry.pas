unit ECharts.Registry;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Charting.Figure,
  Charting.Trace,
  ECharts.Parser;
{$ENDREGION}

type
  /// <summary>ECharts option 변환 중 시리즈 간에 공유하는 전이 상태 컨텍스트.</summary>
  TChartEChartsContext = class
  public
    Figure: TChartFigure;
    Root: TJsonObject;
    DsSeriesN: Integer;
    Horizontal: Boolean;        // yAxis 범주(가로 막대/라인) 여부 — 막대 flush 에 전달
    DsUse: Boolean;             // 현재 시리즈가 dataset 열 매핑을 쓰는지(전이 상태)
    DsY: TArray<Double>;        // 현재 시리즈의 dataset 유도 Y 값(전이 상태)
    DsX: TArray<Double>;        // 현재 시리즈의 dataset 유도 X 값 — encode.x 열(숫자 열이 아니면 순번)
    Categories: TArray<string>;
    Dataset: TChartDataset;
    BarList: TList<TChartESeries>;
    BandGroups: TList<TChartESeries>;   // line/area 지연 시리즈(스택 그룹화·밴드는 finalizer 에서)
    /// <summary>geo/map/lines 시리즈가 공유하는 베이스 지도 트레이스(coordinateSystem='geo' 산점·
    /// lines 오버레이가 여기 기록). AFigure 가 소유하므로 Destroy 에서 Free 하지 않는다.</summary>
    GeoMapTrace: TChartTrace;
    constructor Create(AFigure: TChartFigure; ARoot: TJsonObject);
    destructor Destroy; override;
  end;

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

constructor TChartEChartsContext.Create(AFigure: TChartFigure; ARoot: TJsonObject);
begin
  inherited Create;
  Figure := AFigure;
  Root := ARoot;
  DsSeriesN := 0;
  BarList := TList<TChartESeries>.Create;
  BandGroups := TList<TChartESeries>.Create;
  GeoMapTrace := nil;
end;

destructor TChartEChartsContext.Destroy;
begin
  FreeAndNil(BandGroups);
  FreeAndNil(BarList);
  // GeoMapTrace 는 AFigure 소유(AddMap 반환) — 여기서 해제하지 않음.
  inherited Destroy;
end;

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
