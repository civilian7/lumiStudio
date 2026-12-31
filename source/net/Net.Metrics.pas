{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Observability: Prometheus metric registry (counter/gauge/histogram)          }
{                                                                              }
{******************************************************************************}
unit Net.Metrics;

{
  Lightweight metric registry with no dependencies + Prometheus text exposition (exposition format 0.0.4).
  - counter: monotonically increasing; gauge: up/down/set; histogram: distribution of observations (buckets).
  - Label support: label names when creating a Family, label values when updating (same count).
  - The hot path (Inc/Observe) updates per time series object (counter/gauge=Atomic, histogram=series lock).
    Only lookup/creation of a series takes the Family lock. Scrape (Expose) is called rarely.

  Usage:
    var M := TMetrics.Default;
    M.Counter('http_requests_total', '...', ['method','status']).Inc(['GET','200']);
    M.Gauge('connections', '...', []).SetValue([], N);
    M.Histogram('http_request_duration_seconds', '...', ['method'],
       TMetrics.DefaultDurationBuckets).Observe(['GET'], 0.012);
    LText := M.Expose;
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Kind of metric.</summary>
  TMetricKind = (mkCounter, mkGauge, mkHistogram);

  /// <summary>A counter/gauge time series (one label combination). The value is an Atomic Int64.</summary>
  TMetricSeries = class
  strict private
    FValue: Int64;
    FLabelValues: TArray<string>;
  public
    constructor Create(const ALabelValues: TArray<string>);
    /// <summary>Atomically increases the value by ADelta.</summary>
    procedure Inc(const ADelta: Int64 = 1);
    /// <summary>Atomically decreases the value by ADelta.</summary>
    procedure Dec(const ADelta: Int64 = 1);
    /// <summary>Atomically sets the value to AValue.</summary>
    procedure SetValue(const AValue: Int64);
    /// <summary>Atomically reads the current value.</summary>
    function Value: Int64;
    /// <summary>List of label values (same order as the family's label names).</summary>
    property LabelValues: TArray<string> read FLabelValues;
  end;

  /// <summary>A histogram time series (one label combination). Buckets/sum/count.</summary>
  THistogramSeries = class
  strict private
    FLock: TCriticalSection;
    FBounds: TArray<Double>;   // le bounds (ascending, excluding +Inf)
    FCounts: TArray<Int64>;    // Observations per bound (not cumulative)
    FInf: Int64;               // +Inf bucket
    FSum: Double;
    FCount: Int64;
    FLabelValues: TArray<string>;
  public
    constructor Create(const ABounds: TArray<Double>; const ALabelValues: TArray<string>);
    destructor Destroy; override;
    /// <summary>Records one observation in the buckets, sum and count.</summary>
    procedure Observe(const AValue: Double);
    /// <summary>Snapshot for exposition (cumulative bucket counts).</summary>
    procedure Snapshot(out ACumulative: TArray<Int64>; out ASum: Double; out ACount: Int64);
    /// <summary>List of le bounds (ascending, excluding +Inf).</summary>
    property Bounds: TArray<Double> read FBounds;
    /// <summary>List of label values (same order as the family's label names).</summary>
    property LabelValues: TArray<string> read FLabelValues;
  end;

  /// <summary>Metric family (name+type+label names + time series per label combination).</summary>
  TMetricFamily = class
  strict private
    FName, FHelp: string;
    FKind: TMetricKind;
    FLabelNames: TArray<string>;
    FHistBounds: TArray<Double>;
    FLock: TCriticalSection;
    FSeries: TObjectDictionary<string, TObject>;   // label key → TMetricSeries/THistogramSeries (owned)
    function SeriesKey(const ALabels: array of string): string;
    function GetCounter(const ALabels: array of string): TMetricSeries;
    function GetHistogram(const ALabels: array of string): THistogramSeries;
  public
    constructor Create(const AName, AHelp: string; const AKind: TMetricKind;
      const ALabelNames: TArray<string>; const AHistBounds: TArray<Double>);
    destructor Destroy; override;

    // counter/gauge
    /// <summary>Increases the counter/gauge series of a label combination by ADelta (creates it if missing).</summary>
    /// <remarks>Warning: once the number of series reaches the limit (10000), new label combinations are not created and are summed into one existing series.</remarks>
    procedure Inc(const ALabels: array of string; const ADelta: Int64 = 1);
    /// <summary>Decreases the counter/gauge series of a label combination by ADelta (creates it if missing).</summary>
    procedure Dec(const ALabels: array of string; const ADelta: Int64 = 1);
    /// <summary>Sets the counter/gauge value of a label combination to AValue (creates it if missing).</summary>
    procedure SetValue(const ALabels: array of string; const AValue: Int64);
    // histogram
    /// <summary>Records an observation in the histogram series of a label combination (creates it if missing).</summary>
    procedure Observe(const ALabels: array of string; const AValue: Double);

    /// <summary>Appends this family to ASB in Prometheus text format.</summary>
    procedure Expose(const ASB: TStringBuilder);
    /// <summary>Metric name.</summary>
    property Name: string read FName;
    /// <summary>Kind of metric (counter, gauge, histogram).</summary>
    property Kind: TMetricKind read FKind;
  end;

  /// <summary>Metric registry (thread safe). The default instance is Default.</summary>
  TMetrics = class
  strict private
    class var FInstance: TMetrics;
    class constructor Create;
    class destructor Destroy;
  strict private
    FLock: TCriticalSection;
    FFamilies: TObjectDictionary<string, TMetricFamily>;
    function GetOrCreate(const AName, AHelp: string; const AKind: TMetricKind;
      const ALabelNames: TArray<string>; const AHistBounds: TArray<Double>): TMetricFamily;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>The default registry instance (created in the class constructor).</summary>
    class function Default: TMetrics; static;
    /// <summary>Prometheus default latency buckets (in seconds).</summary>
    class function DefaultDurationBuckets: TArray<Double>; static;

    /// <summary>Gets a counter family or creates one.</summary>
    function Counter(const AName, AHelp: string; const ALabelNames: TArray<string> = nil): TMetricFamily;
    /// <summary>Gets a gauge family or creates one.</summary>
    function Gauge(const AName, AHelp: string; const ALabelNames: TArray<string> = nil): TMetricFamily;
    /// <summary>Gets a histogram family or creates one. ABounds is the le bounds (ascending).</summary>
    function Histogram(const AName, AHelp: string; const ALabelNames: TArray<string>;
      const ABounds: TArray<Double>): TMetricFamily;

    /// <summary>Serializes all metrics in the Prometheus text exposition format.</summary>
    function Expose: string;
  end;

implementation

{$REGION 'helpers'}
// Prometheus 라벨 값 이스케이프: \ " 개행
function EscapeLabel(const AValue: string): string;
begin
  Result := AValue;
  Result := StringReplace(Result, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
end;

// 부동소수를 Prometheus 표기로(로캘 무관, '.' 소수점)
function FloatStr(const AValue: Double): string;
var
  LFmt: TFormatSettings;
begin
  LFmt := TFormatSettings.Invariant;
  Result := FloatToStr(AValue, LFmt);
end;

// 라벨이름+값 → {n1="v1",n2="v2"} (값 없으면 ''). ALe<>'' 면 le 라벨 추가.
function RenderLabels(const ANames, AValues: TArray<string>; const ALe: string = ''): string;
var
  LSB: TStringBuilder;
  I: Integer;
  LFirst: Boolean;
begin
  if (Length(ANames) = 0) and (ALe = '') then Exit('');
  LSB := TStringBuilder.Create;
  try
    LSB.Append('{');
    LFirst := True;
    // 라벨 이름/값 개수 불일치(호출자 arity 오류)에도 OOB 가 나지 않도록 둘 중 작은 수까지만.
    for I := 0 to Min(High(ANames), High(AValues)) do
    begin
      if not LFirst then LSB.Append(',');
      LSB.Append(ANames[I]).Append('="').Append(EscapeLabel(AValues[I])).Append('"');
      LFirst := False;
    end;
    if (ALe <> '') then
    begin
      if not LFirst then LSB.Append(',');
      LSB.Append('le="').Append(ALe).Append('"');
    end;
    LSB.Append('}');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TMetricSeries'}
constructor TMetricSeries.Create(const ALabelValues: TArray<string>);
begin
  inherited Create;
  FLabelValues := ALabelValues;
end;

procedure TMetricSeries.Inc(const ADelta: Int64);
begin
  AtomicIncrement(FValue, ADelta);
end;

procedure TMetricSeries.Dec(const ADelta: Int64);
begin
  AtomicDecrement(FValue, ADelta);
end;

procedure TMetricSeries.SetValue(const AValue: Int64);
begin
  AtomicExchange(FValue, AValue);
end;

function TMetricSeries.Value: Int64;
begin
  Result := AtomicCmpExchange(FValue, 0, 0);
end;
{$ENDREGION}

{$REGION 'THistogramSeries'}
constructor THistogramSeries.Create(const ABounds: TArray<Double>; const ALabelValues: TArray<string>);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FBounds := ABounds;
  FLabelValues := ALabelValues;
  SetLength(FCounts, Length(FBounds));
end;

destructor THistogramSeries.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure THistogramSeries.Observe(const AValue: Double);
var
  I: Integer;
begin
  FLock.Enter;
  try
    System.Inc(FCount);
    FSum := FSum + AValue;
    for I := 0 to High(FBounds) do
      if (AValue <= FBounds[I]) then
      begin
        System.Inc(FCounts[I]);
        Exit;
      end;
    System.Inc(FInf);   // 어떤 경계에도 안 들어감 → +Inf
  finally
    FLock.Leave;
  end;
end;

procedure THistogramSeries.Snapshot(out ACumulative: TArray<Int64>; out ASum: Double; out ACount: Int64);
var
  I: Integer;
  LRun: Int64;
begin
  FLock.Enter;
  try
    // 누적(le): 각 경계 이하 관측수 합
    SetLength(ACumulative, Length(FBounds) + 1);
    LRun := 0;
    for I := 0 to High(FBounds) do
    begin
      System.Inc(LRun, FCounts[I]);
      ACumulative[I] := LRun;
    end;
    System.Inc(LRun, FInf);
    ACumulative[High(ACumulative)] := LRun;   // +Inf 버킷 = 총개수
    ASum := FSum;
    ACount := FCount;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TMetricFamily'}
constructor TMetricFamily.Create(const AName, AHelp: string; const AKind: TMetricKind;
  const ALabelNames: TArray<string>; const AHistBounds: TArray<Double>);
begin
  inherited Create;
  FName := AName;
  FHelp := AHelp;
  FKind := AKind;
  FLabelNames := ALabelNames;
  FHistBounds := AHistBounds;
  FLock := TCriticalSection.Create;
  FSeries := TObjectDictionary<string, TObject>.Create([doOwnsValues]);
end;

destructor TMetricFamily.Destroy;
begin
  FSeries.Free;
  FLock.Free;
  inherited;
end;

const
  // 단일 metric family 의 시계열 카디널리티 상한 — 사용자 입력(URL path 등)을 라벨에
  // 사용하면 무한 시계열 생성 → 메모리 폭발. Prometheus 권장 가이드 (수천~수만).
  METRIC_SERIES_HARD_CAP = 10000;

function TMetricFamily.SeriesKey(const ALabels: array of string): string;
var
  I: Integer;
begin
  // 길이-prefix 인코딩으로 라벨값에 #1 이 들어가도 충돌 차단(이전: 'a'+#1+'b' = 'ab' 와 동일).
  Result := '';
  for I := 0 to High(ALabels) do
    Result := Result + IntToStr(Length(ALabels[I])) + #1 + ALabels[I];
end;

function TMetricFamily.GetCounter(const ALabels: array of string): TMetricSeries;
var
  LKey: string;
  LObj: TObject;
  LVals: TArray<string>;
  I: Integer;
begin
  LKey := SeriesKey(ALabels);
  FLock.Enter;
  try
    if not FSeries.TryGetValue(LKey, LObj) then
    begin
      // 카디널리티 상한 도달 시 새 시계열 생성 거부 — 기존 시계열 중 hash 충돌 대신
      // 첫 번째(빈 라벨) 시계열로 합산 fallback 또는 nil. nil 반환 시 호출자 nil deref
      // 위험 — fallback 으로 첫 항목 반환.
      if (FSeries.Count >= METRIC_SERIES_HARD_CAP) then
      begin
        for var LIt in FSeries.Values do
          Exit(TMetricSeries(LIt));
      end;
      SetLength(LVals, Length(ALabels));
      for I := 0 to High(ALabels) do LVals[I] := ALabels[I];
      LObj := TMetricSeries.Create(LVals);
      FSeries.Add(LKey, LObj);
    end;
    Result := TMetricSeries(LObj);
  finally
    FLock.Leave;
  end;
end;

function TMetricFamily.GetHistogram(const ALabels: array of string): THistogramSeries;
var
  LKey: string;
  LObj: TObject;
  LVals: TArray<string>;
  I: Integer;
begin
  LKey := SeriesKey(ALabels);
  FLock.Enter;
  try
    if not FSeries.TryGetValue(LKey, LObj) then
    begin
      if (FSeries.Count >= METRIC_SERIES_HARD_CAP) then
      begin
        for var LIt in FSeries.Values do
          Exit(THistogramSeries(LIt));
      end;
      SetLength(LVals, Length(ALabels));
      for I := 0 to High(ALabels) do LVals[I] := ALabels[I];
      LObj := THistogramSeries.Create(FHistBounds, LVals);
      FSeries.Add(LKey, LObj);
    end;
    Result := THistogramSeries(LObj);
  finally
    FLock.Leave;
  end;
end;

procedure TMetricFamily.Inc(const ALabels: array of string; const ADelta: Int64);
begin
  GetCounter(ALabels).Inc(ADelta);
end;

procedure TMetricFamily.Dec(const ALabels: array of string; const ADelta: Int64);
begin
  GetCounter(ALabels).Dec(ADelta);
end;

procedure TMetricFamily.SetValue(const ALabels: array of string; const AValue: Int64);
begin
  GetCounter(ALabels).SetValue(AValue);
end;

procedure TMetricFamily.Observe(const ALabels: array of string; const AValue: Double);
begin
  GetHistogram(ALabels).Observe(AValue);
end;

procedure TMetricFamily.Expose(const ASB: TStringBuilder);
const
  KIND_STR: array[TMetricKind] of string = ('counter', 'gauge', 'histogram');
var
  LPair: TPair<string, TObject>;
  LCtr: TMetricSeries;
  LHist: THistogramSeries;
  LCum: TArray<Int64>;
  LSum: Double;
  LCount: Int64;
  I: Integer;
  LLe: string;
begin
  ASB.Append('# HELP ').Append(FName).Append(' ').Append(FHelp).Append(#10);
  ASB.Append('# TYPE ').Append(FName).Append(' ').Append(KIND_STR[FKind]).Append(#10);

  FLock.Enter;
  try
    for LPair in FSeries do
    begin
      if (FKind = mkHistogram) then
      begin
        LHist := THistogramSeries(LPair.Value);
        LHist.Snapshot(LCum, LSum, LCount);
        for I := 0 to High(LHist.Bounds) do
        begin
          LLe := FloatStr(LHist.Bounds[I]);
          ASB.Append(FName).Append('_bucket')
             .Append(RenderLabels(FLabelNames, LHist.LabelValues, LLe))
             .Append(' ').Append(LCum[I]).Append(#10);
        end;
        ASB.Append(FName).Append('_bucket')
           .Append(RenderLabels(FLabelNames, LHist.LabelValues, '+Inf'))
           .Append(' ').Append(LCum[High(LCum)]).Append(#10);
        ASB.Append(FName).Append('_sum')
           .Append(RenderLabels(FLabelNames, LHist.LabelValues))
           .Append(' ').Append(FloatStr(LSum)).Append(#10);
        ASB.Append(FName).Append('_count')
           .Append(RenderLabels(FLabelNames, LHist.LabelValues))
           .Append(' ').Append(LCount).Append(#10);
      end
      else
      begin
        LCtr := TMetricSeries(LPair.Value);
        ASB.Append(FName)
           .Append(RenderLabels(FLabelNames, LCtr.LabelValues))
           .Append(' ').Append(LCtr.Value).Append(#10);
      end;
    end;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TMetrics'}
class constructor TMetrics.Create;
begin
  // 즉시 생성(레이지 미사용): 첫 동시 접근 시의 데이터 레이스/이중생성 방지
  FInstance := TMetrics.Create;
end;

class destructor TMetrics.Destroy;
begin
  FreeAndNil(FInstance);
end;

class function TMetrics.Default: TMetrics;
begin
  Result := FInstance;   // class constructor 에서 즉시 생성됨(스레드 안전)
end;

class function TMetrics.DefaultDurationBuckets: TArray<Double>;
begin
  // Prometheus 표준 기본 버킷(초)
  Result := [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10];
end;

constructor TMetrics.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FFamilies := TObjectDictionary<string, TMetricFamily>.Create([doOwnsValues]);
end;

destructor TMetrics.Destroy;
begin
  FFamilies.Free;
  FLock.Free;
  inherited;
end;

function TMetrics.GetOrCreate(const AName, AHelp: string; const AKind: TMetricKind;
  const ALabelNames: TArray<string>; const AHistBounds: TArray<Double>): TMetricFamily;
begin
  FLock.Enter;
  try
    if not FFamilies.TryGetValue(AName, Result) then
    begin
      Result := TMetricFamily.Create(AName, AHelp, AKind, ALabelNames, AHistBounds);
      FFamilies.Add(AName, Result);
    end;
  finally
    FLock.Leave;
  end;
end;

function TMetrics.Counter(const AName, AHelp: string; const ALabelNames: TArray<string>): TMetricFamily;
begin
  Result := GetOrCreate(AName, AHelp, mkCounter, ALabelNames, nil);
end;

function TMetrics.Gauge(const AName, AHelp: string; const ALabelNames: TArray<string>): TMetricFamily;
begin
  Result := GetOrCreate(AName, AHelp, mkGauge, ALabelNames, nil);
end;

function TMetrics.Histogram(const AName, AHelp: string; const ALabelNames: TArray<string>;
  const ABounds: TArray<Double>): TMetricFamily;
begin
  Result := GetOrCreate(AName, AHelp, mkHistogram, ALabelNames, ABounds);
end;

function TMetrics.Expose: string;
var
  LSB: TStringBuilder;
  LPair: TPair<string, TMetricFamily>;
begin
  LSB := TStringBuilder.Create;
  try
    FLock.Enter;
    try
      for LPair in FFamilies do
        LPair.Value.Expose(LSB);
    finally
      FLock.Leave;
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

end.
