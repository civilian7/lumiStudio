/// <summary>틱의 흐름을 봉으로 — 진행 중인 봉과 끝난 봉을 알린다. 봉의 시작 시각은 묶음 변환(Stock.Periods)과 같다.</summary>
unit Stock.Realtime;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Stock.Types,
  Stock.Periods;
{$ENDREGION}

type
  TStockBarEvent = procedure(const ABar: TStockBar) of object;
  TStockBarEventRef = reference to procedure(const ABar: TStockBar);

  /// <summary>
  ///   봉 집계 모드 — timeframe 외에 tick/volume 카운트 기반도 지원.
  /// </summary>
  TStockBarBuildMode = (
    sbmTime,    // ATimeFrame + AMultiplier (분/일/주/월)
    sbmTicks,   // N tick 마다 1봉
    sbmVolume   // 거래량 V 마다 1봉
  );

  /// <summary>tick 또는 거래량 스트림을 받아 시간·틱 수·거래량 기준 봉을 만들고, 진행 중·확정 이벤트를 발생시키는 집계기.</summary>
  TStockRealtimeBarBuilder = class
  strict private
    FActive: Boolean;
    FBucketStartTime: Int64;     // 현재 봉 시작 시각 (timeframe-aligned)
    FCurrent: TStockBar;
    FMode: TStockBarBuildMode;
    FMultiplier: Integer;
    FTickInBar: Integer;
    FTickPerBar: Integer;
    FTimeFrame: TStockTimeFrame;
    FVolumePerBar: Double;
    FOnBarCompleted: TStockBarEventRef;
    FOnBarUpdated: TStockBarEventRef;

    function ComputeBucketStart(ATime: Int64): Int64;
    procedure FinishCurrentBar;
    function IsNewBucket(ATime: Int64): Boolean;
    procedure StartNewBar(ATime: Int64; APrice, AVolume: Double);
  public
    /// <summary>
    ///   시간 기반 봉 (분/일/주/월).
    /// </summary>
    constructor CreateTime(ATimeFrame: TStockTimeFrame; AMultiplier: Integer = 1);
    /// <summary>
    ///   N틱 봉.
    /// </summary>
    constructor CreateTicks(ATicksPerBar: Integer);
    /// <summary>
    ///   거래량 봉.
    /// </summary>
    constructor CreateVolume(AVolumePerBar: Double);

    /// <summary>
    ///   새 tick 주입. 봉 경계 자동 판단 → 새 봉 생성 + OnBarCompleted/Updated 발화.
    /// </summary>
    procedure AddTick(ATime: Int64; APrice: Double; AVolume: Double = 0);
    /// <summary>
    ///   현재 진행 중 봉. 미시작 시 Default(TStockBar).
    /// </summary>
    function Current: TStockBar;
    /// <summary>
    ///   진행 중 봉을 기존 봉에서 이어받는다. 실시간 시작 시 REST 로 로드된
    ///   마지막(미완성) 봉을 시드해, 이후 같은 버킷의 AddTick 이 그 봉에 병합되도록 한다.
    /// </summary>
    /// <param name="ABar">
    ///   이어받을 봉 (TStock.BarStore 의 마지막 봉)
    /// </param>
    procedure Resume(const ABar: TStockBar);

    /// <summary>
    ///   진행 중 봉 활성 여부.
    /// </summary>
    property Active: Boolean read FActive;

    /// <summary>
    ///   봉 경계 시 직전 봉 확정 발화.
    /// </summary>
    property OnBarCompleted: TStockBarEventRef read FOnBarCompleted write FOnBarCompleted;
    /// <summary>
    ///   봉 진행 중 매 tick 마다 발화 (현재 OHLCV 상태).
    /// </summary>
    property OnBarUpdated: TStockBarEventRef read FOnBarUpdated write FOnBarUpdated;
  end;

implementation

{$REGION 'TStockRealtimeBarBuilder'}
constructor TStockRealtimeBarBuilder.CreateTime(ATimeFrame: TStockTimeFrame;
  AMultiplier: Integer);
begin
  inherited Create;
  FMode := sbmTime;
  FTimeFrame := ATimeFrame;
  FMultiplier := Max(1, AMultiplier);
end;

constructor TStockRealtimeBarBuilder.CreateTicks(ATicksPerBar: Integer);
begin
  inherited Create;
  FMode := sbmTicks;
  FTickPerBar := Max(1, ATicksPerBar);
end;

constructor TStockRealtimeBarBuilder.CreateVolume(AVolumePerBar: Double);
begin
  inherited Create;
  FMode := sbmVolume;
  FVolumePerBar := Max(0.0001, AVolumePerBar);
end;

procedure TStockRealtimeBarBuilder.AddTick(ATime: Int64;
  APrice: Double; AVolume: Double);
begin
  if not FActive then
  begin
    StartNewBar(ATime, APrice, AVolume);
    if Assigned(FOnBarUpdated) then
      FOnBarUpdated(FCurrent);
    Exit;
  end;

  // 봉 경계 검사 — 시간/틱/거래량 모드.
  if IsNewBucket(ATime) then
  begin
    FinishCurrentBar;
    StartNewBar(ATime, APrice, AVolume);
    if Assigned(FOnBarUpdated) then
      FOnBarUpdated(FCurrent);
    Exit;
  end;

  // 진행 중 봉 갱신.
  if APrice > FCurrent.High then
    FCurrent.High := APrice;
  if APrice < FCurrent.Low then
    FCurrent.Low := APrice;
  FCurrent.Close := APrice;
  FCurrent.Volume := FCurrent.Volume + AVolume;
  Inc(FTickInBar);
  if Assigned(FOnBarUpdated) then
    FOnBarUpdated(FCurrent);
end;

function TStockRealtimeBarBuilder.ComputeBucketStart(ATime: Int64): Int64;
begin
  Result := if FMode = sbmTime then TStockPeriods.StartOf(ATime, FTimeFrame, FMultiplier) else ATime;
end;

function TStockRealtimeBarBuilder.Current: TStockBar;
begin
  if FActive then
    Result := FCurrent
  else
    Result := Default(TStockBar);
end;

procedure TStockRealtimeBarBuilder.FinishCurrentBar;
begin
  if not FActive then
    Exit;
  if Assigned(FOnBarCompleted) then
    FOnBarCompleted(FCurrent);
  FActive := False;
end;

function TStockRealtimeBarBuilder.IsNewBucket(ATime: Int64): Boolean;
begin
  case FMode of
    sbmTime:   Result := ComputeBucketStart(ATime) <> FBucketStartTime;
    sbmTicks:  Result := FTickInBar >= FTickPerBar;
    sbmVolume: Result := FCurrent.Volume >= FVolumePerBar;
  else
    Result := False;
  end;
end;

procedure TStockRealtimeBarBuilder.Resume(const ABar: TStockBar);
begin
  FCurrent := ABar;
  FActive := True;
  FBucketStartTime := ComputeBucketStart(ABar.Time);
  FTickInBar := 0;
end;

procedure TStockRealtimeBarBuilder.StartNewBar(ATime: Int64;
  APrice, AVolume: Double);
begin
  FCurrent := Default(TStockBar);
  FCurrent.Time := ComputeBucketStart(ATime);
  FCurrent.Open := APrice;
  FCurrent.High := APrice;
  FCurrent.Low := APrice;
  FCurrent.Close := APrice;
  FCurrent.Volume := AVolume;
  FBucketStartTime := FCurrent.Time;
  FTickInBar := 1;
  FActive := True;
end;
{$ENDREGION}

end.
