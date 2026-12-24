/// <summary>
///   지표 시스템 공통 타입.
/// </summary>
unit Stock.Indicators.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Generics.Collections,
  Vcl.Graphics,
  Stock.Bars;
{$ENDREGION}

type
  /// <summary>
  ///   지표 카테고리.
  /// </summary>
  TStockIndicatorCategory = (
    sicOverlap,    // 메인 패널 위 오버레이 (이동평균/볼린저밴드/엔벨로프 등)
    sicMomentum,   // 모멘텀 (RSI/MACD/Stoch 등)
    sicVolatility, // 변동성 (ATR/Std)
    sicVolume,     // 거래량 (OBV/MFI/CMF)
    sicTrend,      // 추세 (ADX/Aroon)
    sicKorean      // 한국형 (이격도/투자심리/VR)
  );

  /// <summary>
  ///   지표 시리즈 한 개 (라인/막대/영역).
  /// </summary>
  TStockIndicatorSeriesKind = (sisLine, sisHistogram, sisArea, sisBand);

  /// <summary>지표 출력 하나의 값 배열과 렌더링 속성.</summary>
  TStockIndicatorSeries = record
    Name: string;
    Kind: TStockIndicatorSeriesKind;
    Color: TColor;
    LineStyle: TPenStyle;
    Width: Single;
    /// <summary>
    ///   True면 렌더링에서 제외. 기본 False(=표시) — 인스턴스 생성 시 0 초기화 호환.
    /// </summary>
    Hidden: Boolean;
    Values: TArray<Double>;     // NaN-aware
    /// <summary>
    ///   밴드형(상/하단) 보조 값.
    /// </summary>
    Values2: TArray<Double>;
    /// <summary>
    ///   이동평균 팔레트(TStockMAPalette)의 번호. -1 이면 Color 를 그대로 쓴다.
    /// </summary>
    PaletteIndex: Integer;
  end;

  TStockIndicatorSeriesArray = TArray<TStockIndicatorSeries>;

  /// <summary>
  ///   지표 파라미터 (period 등).
  /// </summary>
  TStockIndicatorParams = TDictionary<string, Variant>;

  /// <summary>
  ///   지표 Y축 힌트 — 고정 범위/틱갯수/주요 수평선.
  /// </summary>
  TStockIndicatorAxisHint = record
    /// <summary>
    ///   True면 FixedMin/FixedMax를 강제 적용.
    /// </summary>
    HasFixedRange: Boolean;
    FixedMin: Double;
    FixedMax: Double;
    /// <summary>
    ///   목표 틱 갯수(0=자동 — 패널 높이 기반).
    /// </summary>
    TickCount: Integer;
    /// <summary>
    ///   주요 수평 기준선 (예: RSI 30/70, ADX 25). 회색 가로선으로 표시.
    /// </summary>
    Levels: TArray<Double>;
    /// <summary>고정 Y축 범위와 목표 틱 개수, 수평 기준선을 지정한 힌트.</summary>
    class function MakeFixed(AMin, AMax: Double; ATicks: Integer;
      const ALevels: TArray<Double>): TStockIndicatorAxisHint; static;
    /// <summary>Y축 범위는 자동으로 두고 목표 틱 개수와 수평 기준선을 지정한 힌트.</summary>
    class function MakeLevels(const ALevels: TArray<Double>;
      ATicks: Integer): TStockIndicatorAxisHint; static;
  end;

  /// <summary>
  ///   지표 인스턴스 — 차트에 적용된 한 개 지표.
  /// </summary>
  TStockIndicatorInstance = class
  private
    FId: string;
    FType: string;
    FCategory: TStockIndicatorCategory;
    FParams: TStockIndicatorParams;
    FResultSeries: TStockIndicatorSeriesArray;
    FVisible: Boolean;
    FPanelIndex: Integer;
  public
    constructor Create(const AId, AType: string; ACategory: TStockIndicatorCategory);
    destructor Destroy; override;

    /// <summary>키에 저장된 값을 Double로 반환하고, 키가 없으면 지정한 기본값을 반환.</summary>
    function GetParam(const AKey: string; ADefault: Double): Double;
    /// <summary>키에 값을 추가하거나 이미 저장된 값을 덮어씀.</summary>
    procedure SetParam(const AKey: string; AValue: Double);

    /// <summary>차트에 적용된 개별 지표 인스턴스의 식별자.</summary>
    property Id: string read FId;
    /// <summary>인스턴스가 참조하는 레지스트리 지표 정의의 타입 이름.</summary>
    property IndicatorType: string read FType;
    /// <summary>오버레이, 모멘텀, 거래량 등 지표의 분류.</summary>
    property Category: TStockIndicatorCategory read FCategory write FCategory;
    /// <summary>인스턴스가 소유한 파라미터 사전. 키별 값을 Variant로 저장.</summary>
    property Params: TStockIndicatorParams read FParams;
    /// <summary>지표 계산 결과로 생성된 출력 시리즈 배열.</summary>
    property Series: TStockIndicatorSeriesArray read FResultSeries write FResultSeries;
    /// <summary>차트에 지표를 표시할지 여부. 기본 True.</summary>
    property Visible: Boolean read FVisible write FVisible;
    /// <summary>
    ///   0=메인 오버레이, 1=거래량, 2..=보조 패널 N번.
    /// </summary>
    property PanelIndex: Integer read FPanelIndex write FPanelIndex;
  end;

  /// <summary>
  ///   지표 정의 — Registry에 등록되는 메타데이터.
  /// </summary>
  TStockIndicatorDef = record
    TypeName: string;
    DisplayName: string;
    Category: TStockIndicatorCategory;
    DefaultParams: TArray<TPair<string, Double>>;
    /// <summary>
    ///   Y축 힌트 — 고정 범위/틱/레벨선.
    /// </summary>
    AxisHint: TStockIndicatorAxisHint;
  end;

  /// <summary>
  ///   지표 계산 콜백.
  /// </summary>
  TStockIndicatorCalcProc = reference to procedure(ABarStore: TStockBars;
    AInstance: TStockIndicatorInstance);

implementation

{ TStockIndicatorInstance }

{$REGION 'TStockIndicatorInstance'}
constructor TStockIndicatorInstance.Create(const AId, AType: string; ACategory: TStockIndicatorCategory);
begin
  inherited Create;
  FId := AId;
  FType := AType;
  FCategory := ACategory;
  FParams := TStockIndicatorParams.Create;
  FVisible := True;
  if ACategory = sicOverlap then
    FPanelIndex := 0
  else
    FPanelIndex := -1;  // 미배정
end;

destructor TStockIndicatorInstance.Destroy;
begin
  FParams.Free;
  inherited;
end;

function TStockIndicatorInstance.GetParam(const AKey: string; ADefault: Double): Double;
var
  LVal: Variant;
begin
  if FParams.TryGetValue(AKey, LVal) then
    Result := LVal
  else
    Result := ADefault;
end;

procedure TStockIndicatorInstance.SetParam(const AKey: string; AValue: Double);
begin
  FParams.AddOrSetValue(AKey, AValue);
end;

{ TStockIndicatorAxisHint }

{$ENDREGION}

{$REGION 'TStockIndicatorAxisHint'}
class function TStockIndicatorAxisHint.MakeFixed(AMin, AMax: Double;
  ATicks: Integer; const ALevels: TArray<Double>): TStockIndicatorAxisHint;
begin
  Result := Default(TStockIndicatorAxisHint);
  Result.HasFixedRange := True;
  Result.FixedMin := AMin;
  Result.FixedMax := AMax;
  Result.TickCount := ATicks;
  Result.Levels := ALevels;
end;

class function TStockIndicatorAxisHint.MakeLevels(const ALevels: TArray<Double>;
  ATicks: Integer): TStockIndicatorAxisHint;
begin
  Result := Default(TStockIndicatorAxisHint);
  Result.HasFixedRange := False;
  Result.FixedMin := 0;
  Result.FixedMax := 0;
  Result.TickCount := ATicks;
  Result.Levels := ALevels;
end;
{$ENDREGION}

end.
