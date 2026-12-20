unit Vcl.Chart.Adapter.ECharts.Context;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Adapter.ECharts.Data;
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

end.
