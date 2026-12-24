/// <summary>오버랩 지표 — 메인 가격 패널 위에 표시되는 추세선/채널.
///
/// Phase 3 god class 해체의 오버랩 카테고리.
/// Envelope/KAMA/HullMA/LinearRegression/Keltner/Donchian/Pivot 변형/McGinley/
/// PriceChannel/MedianPrice/TypicalPrice/WeightedClose/ZigZag.
/// </summary>
unit Stock.Indicators.Calc.Overlap;

interface

{$REGION 'uses'}
uses
  System.Math,
  Stock.Bars,
  Stock.Types,
  Stock.Indicators.MA;
{$ENDREGION}

type
  TStockDoubleArray = TArray<Double>;

  /// <summary>Envelope·KAMA 등 가격 차트 위에 겹쳐 그리는 이동평균 계열 지표 계산 모음.</summary>
  TStockIndCalcOverlap = class
  public
    /// <summary>
    ///   Envelope — SMA ± %.
    /// </summary>
    class procedure Envelope(const ACloses: TStockDoubleArray; APeriod: Integer; APct: Double;
      out AUpper, AMid, ALower: TStockDoubleArray); static;

    /// <summary>
    ///   KAMA — Kaufman Adaptive MA.
    /// </summary>
    class function KAMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Hull MA — fast smoothing with low lag.
    /// </summary>
    class function HullMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Linear Regression — 최소제곱 회귀선 종점.
    /// </summary>
    class function LinearRegression(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Pivot Points (Classic) — PP / R1 / R2 / S1 / S2. {lint:keep}
    /// </summary>
    class procedure PivotPoints(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;

    /// <summary>
    ///   Pivot Points Camarilla.
    /// </summary>
    class procedure PivotPointsCamarilla(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;

    /// <summary>
    ///   Pivot Points Woodie.
    /// </summary>
    class procedure PivotPointsWoodie(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;

    /// <summary>
    ///   Pivot Points Fibonacci. PP ± 0.382/0.618 * range.
    /// </summary>
    class procedure PivotPointsFibonacci(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;

    /// <summary>
    ///   Heikin-Ashi OHLC 4 라인. 보조 추세 확인용.
    /// </summary>
    class procedure HeikinAshi(ABarStore: TStockBars;
      out AOpen, AHigh, ALow, AClose: TStockDoubleArray); static;

    /// <summary>
    ///   Keltner Channel — EMA ± ATR×mult. ATR 은 외부 의존.
    /// </summary>
    class procedure KeltnerChannel(ABarStore: TStockBars;
      APeriod, AAtrPeriod: Integer; AMult: Double;
      out AUpper, AMid, ALower: TStockDoubleArray); static;

    /// <summary>
    ///   Donchian Channel — N봉 High/Low.
    /// </summary>
    class procedure DonchianChannel(ABarStore: TStockBars; APeriod: Integer;
      out AUpper, AMid, ALower: TStockDoubleArray); static;

    /// <summary>
    ///   한국 일봉 가격제한 — 직전 봉 종가 ±30% 상/하한가.
    /// </summary>
    class procedure PriceLimit(ABarStore: TStockBars;
      out AUpper, ALower: TStockDoubleArray); static;

    /// <summary>
    ///   McGinley Dynamic — 자동 조정 MA.
    /// </summary>
    class function McGinleyDynamic(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Price Channel — High N.
    /// </summary>
    class function PriceChannelHigh(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Price Channel — Low N.
    /// </summary>
    class function PriceChannelLow(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Median Price — (H+L)/2.
    /// </summary>
    class function MedianPrice(ABarStore: TStockBars): TStockDoubleArray; static;

    /// <summary>
    ///   Typical Price — (H+L+C)/3.
    /// </summary>
    class function TypicalPrice(ABarStore: TStockBars): TStockDoubleArray; static;

    /// <summary>
    ///   Weighted Close — (H+L+2C)/4.
    /// </summary>
    class function WeightedClose(ABarStore: TStockBars): TStockDoubleArray; static;

    /// <summary>
    ///   ZigZag — % 임계값 기반 피봇 시리즈.
    /// </summary>
    class function ZigZag(ABarStore: TStockBars; APct: Double): TStockDoubleArray; static;
  end;

/// <summary>
///   KRX 호가 단위로 가격을 반올림한다.
/// </summary>
/// <param name="APrice">
///   반올림할 가격
/// </param>
/// <returns>
///   호가 단위가 적용된 가격
/// </returns>
function RoundToKrxTick(APrice: Double): Double;

implementation

{$REGION 'uses'}
uses
  Stock.Indicators.Calc.Volatility,  // ATR (Keltner 의존)
  Stock.Indicators.Calc.Window;      // RollingMax/RollingMin (윈도우 최대/최소)

{$REGION 'TStockIndCalcOverlap'}
class procedure TStockIndCalcOverlap.Envelope(const ACloses: TStockDoubleArray;
{$ENDREGION}
  APeriod: Integer; APct: Double; out AUpper, AMid, ALower: TStockDoubleArray);
begin
  AMid := TStockMACalc.SMA(ACloses, APeriod);
  SetLength(AUpper, Length(ACloses));
  SetLength(ALower, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(AMid[I]) then
    begin
      AUpper[I] := NaN;
      ALower[I] := NaN;
    end
    else
    begin
      AUpper[I] := AMid[I] * (1 + APct);
      ALower[I] := AMid[I] * (1 - APct);
    end;
  end;
end;

class function TStockIndCalcOverlap.KAMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LFast, LSlow, LSC, LER: Double;
  LChange, LVolatility: Double;
begin
  SetLength(Result, Length(ACloses));
  if Length(ACloses) <= APeriod then
  begin
    for var I := 0 to High(Result) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;
  LFast := 2 / (2 + 1);
  LSlow := 2 / (30 + 1);
  for var I := 0 to APeriod - 1 do
  begin
    Result[I] := NaN;
  end;

  Result[APeriod] := ACloses[APeriod];

  // 변동성(|ΔClose| 윈도우 합)을 슬라이딩으로 사전계산 — 봉마다 창 전체 재합산(O(N*period)) 제거.
  var LAbsDiff: TStockDoubleArray;
  var LVolArr: TStockDoubleArray;
  SetLength(LAbsDiff, Length(ACloses));
  SetLength(LVolArr, Length(ACloses));
  for var K := 1 to High(ACloses) do
    LAbsDiff[K] := Abs(ACloses[K] - ACloses[K - 1]);

  var LRoll := 0.0;
  for var K := 0 to High(ACloses) do
  begin
    LRoll := LRoll + LAbsDiff[K];
    if K - APeriod >= 0 then
      LRoll := LRoll - LAbsDiff[K - APeriod];
    LVolArr[K] := LRoll;   // = sum LAbsDiff[K-APeriod+1 .. K]
  end;

  for var I := APeriod + 1 to High(ACloses) do
  begin
    LChange := Abs(ACloses[I] - ACloses[I - APeriod]);
    LVolatility := LVolArr[I];
    if LVolatility = 0 then
    begin
      LER := 0;
    end
    else
    begin
      LER := LChange / LVolatility;
    end;

    LSC := Sqr(LER * (LFast - LSlow) + LSlow);
    Result[I] := Result[I - 1] + LSC * (ACloses[I] - Result[I - 1]);
  end;
end;

class function TStockIndCalcOverlap.HullMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LWHalf, LWFull, LDiff: TStockDoubleArray;
begin
  // APeriod<2 이면 (APeriod div 2)=0 → WMA(ACloses,0) 이 0 배열을 반환해 결과가 오답이 된다.
  // Hull MA 는 정의상 최소 2 기간이 필요하므로 전 구간 NaN 으로 채우고 종료.
  if APeriod < 2 then
  begin
    SetLength(Result, Length(ACloses));
    for var I := 0 to High(Result) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  LWHalf := TStockMACalc.WMA(ACloses, APeriod div 2);
  LWFull := TStockMACalc.WMA(ACloses, APeriod);
  SetLength(LDiff, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(LWHalf[I]) or IsNaN(LWFull[I]) then LDiff[I] := NaN
    else
    begin
      LDiff[I] := 2 * LWHalf[I] - LWFull[I];
    end;

  Result := TStockMACalc.WMA(LDiff, Round(Sqrt(APeriod)));
end;

class function TStockIndCalcOverlap.LinearRegression(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LSumX, LSumY, LSumXY, LSumX2, LSlope, LIntercept: Double;
  LN: Integer;
begin
  SetLength(Result, Length(AValues));
  LN := APeriod;

  // ΣX, ΣX² 는 데이터 무관 상수(0..LN-1) — 루프 밖에서 1회만 계산.
  LSumX := 0;
  LSumX2 := 0;
  for var J := 0 to LN - 1 do
  begin
    LSumX := LSumX + J;
    LSumX2 := LSumX2 + J * J;
  end;
  var LDenom := LN * LSumX2 - LSumX * LSumX;  // APeriod<2 면 0 → 0 나눗셈

  for var I := 0 to High(AValues) do
  begin
    if I < APeriod - 1 then begin Result[I] := NaN; Continue; end;
    if LDenom = 0 then
    begin
      Result[I] := NaN;
      Continue;
    end;

    LSumY := 0; LSumXY := 0;
    for var J := 0 to LN - 1 do
    begin
      LSumY := LSumY + AValues[I - LN + 1 + J];
      LSumXY := LSumXY + J * AValues[I - LN + 1 + J];
    end;

    LSlope := (LN * LSumXY - LSumX * LSumY) / LDenom;
    LIntercept := (LSumY - LSlope * LSumX) / LN;
    Result[I] := LIntercept + LSlope * (LN - 1);
  end;
end;

class procedure TStockIndCalcOverlap.PivotPoints(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
var LPP, LH, LLow, LC: Double;
begin
  SetLength(APP, ABarStore.Count);
  SetLength(AR1, ABarStore.Count);
  SetLength(AR2, ABarStore.Count);
  SetLength(AS1, ABarStore.Count);
  SetLength(AS2, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then
    begin APP[I] := NaN; AR1[I] := NaN; AR2[I] := NaN; AS1[I] := NaN; AS2[I] := NaN; Continue; end;
    LH := ABarStore[I - 1].High;
    LLow := ABarStore[I - 1].Low;
    LC := ABarStore[I - 1].Close;
    LPP := (LH + LLow + LC) / 3;
    APP[I] := LPP;
    AR1[I] := 2 * LPP - LLow;
    AS1[I] := 2 * LPP - LH;
    AR2[I] := LPP + (LH - LLow);
    AS2[I] := LPP - (LH - LLow);
  end;
end;

class procedure TStockIndCalcOverlap.PivotPointsCamarilla(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
var LH, LLow, LC, LRange: Double;
begin
  SetLength(APP, ABarStore.Count);
  SetLength(AR1, ABarStore.Count);
  SetLength(AR2, ABarStore.Count);
  SetLength(AS1, ABarStore.Count);
  SetLength(AS2, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then
    begin APP[I] := NaN; AR1[I] := NaN; AR2[I] := NaN; AS1[I] := NaN; AS2[I] := NaN; Continue; end;
    LH := ABarStore[I - 1].High;
    LLow := ABarStore[I - 1].Low;
    LC := ABarStore[I - 1].Close;
    LRange := LH - LLow;
    APP[I] := (LH + LLow + LC) / 3;
    AR1[I] := LC + LRange * 1.1 / 12;
    AR2[I] := LC + LRange * 1.1 / 6;
    AS1[I] := LC - LRange * 1.1 / 12;
    AS2[I] := LC - LRange * 1.1 / 6;
  end;
end;

class procedure TStockIndCalcOverlap.PivotPointsWoodie(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
var LH, LLow, LC: Double;
begin
  SetLength(APP, ABarStore.Count);
  SetLength(AR1, ABarStore.Count);
  SetLength(AR2, ABarStore.Count);
  SetLength(AS1, ABarStore.Count);
  SetLength(AS2, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then
    begin APP[I] := NaN; AR1[I] := NaN; AR2[I] := NaN; AS1[I] := NaN; AS2[I] := NaN; Continue; end;
    LH := ABarStore[I - 1].High;
    LLow := ABarStore[I - 1].Low;
    LC := ABarStore[I - 1].Close;
    APP[I] := (LH + LLow + 2 * LC) / 4;
    AR1[I] := 2 * APP[I] - LLow;
    AS1[I] := 2 * APP[I] - LH;
    AR2[I] := APP[I] + (LH - LLow);
    AS2[I] := APP[I] - (LH - LLow);
  end;
end;

class procedure TStockIndCalcOverlap.PivotPointsFibonacci(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
var LH, LLow, LC, LRange, LPP: Double;
begin
  SetLength(APP, ABarStore.Count);
  SetLength(AR1, ABarStore.Count);
  SetLength(AR2, ABarStore.Count);
  SetLength(AS1, ABarStore.Count);
  SetLength(AS2, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then
    begin APP[I] := NaN; AR1[I] := NaN; AR2[I] := NaN; AS1[I] := NaN; AS2[I] := NaN; Continue; end;
    LH := ABarStore[I - 1].High;
    LLow := ABarStore[I - 1].Low;
    LC := ABarStore[I - 1].Close;
    LRange := LH - LLow;
    LPP := (LH + LLow + LC) / 3;
    APP[I] := LPP;
    AR1[I] := LPP + 0.382 * LRange;
    AR2[I] := LPP + 0.618 * LRange;
    AS1[I] := LPP - 0.382 * LRange;
    AS2[I] := LPP - 0.618 * LRange;
  end;
end;

class procedure TStockIndCalcOverlap.HeikinAshi(ABarStore: TStockBars;
  out AOpen, AHigh, ALow, AClose: TStockDoubleArray);
var LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(AOpen, LCount);
  SetLength(AHigh, LCount);
  SetLength(ALow, LCount);
  SetLength(AClose, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  // 첫 봉 = 원본 OHLC
  AOpen[0]  := ABarStore[0].Open;
  AClose[0] := (ABarStore[0].Open + ABarStore[0].High +
                ABarStore[0].Low  + ABarStore[0].Close) / 4;
  AHigh[0]  := ABarStore[0].High;
  ALow[0]   := ABarStore[0].Low;
  for var I := 1 to LCount - 1 do
  begin
    AClose[I] := (ABarStore[I].Open + ABarStore[I].High +
                  ABarStore[I].Low  + ABarStore[I].Close) / 4;
    AOpen[I]  := (AOpen[I - 1] + AClose[I - 1]) / 2;
    AHigh[I]  := Max(ABarStore[I].High, Max(AOpen[I], AClose[I]));
    ALow[I]   := Min(ABarStore[I].Low,  Min(AOpen[I], AClose[I]));
  end;
end;

class procedure TStockIndCalcOverlap.KeltnerChannel(ABarStore: TStockBars;
  APeriod, AAtrPeriod: Integer; AMult: Double;
  out AUpper, AMid, ALower: TStockDoubleArray);
var
  LCloses, LAtr: TStockDoubleArray;
  LMid: TStockMAResult;
begin
  SetLength(LCloses, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    LCloses[I] := ABarStore[I].Close;
  LMid := TStockMACalc.EMA(LCloses, APeriod);
  LAtr := TStockIndCalcVolatility.ATR(ABarStore, AAtrPeriod);
  AMid := LMid;
  SetLength(AUpper, Length(LCloses));
  SetLength(ALower, Length(LCloses));
  for var I := 0 to High(LCloses) do
  begin
    if IsNaN(LMid[I]) or IsNaN(LAtr[I]) then
    begin
      AUpper[I] := NaN;
      ALower[I] := NaN;
    end
    else
    begin
      AUpper[I] := LMid[I] + LAtr[I] * AMult;
      ALower[I] := LMid[I] - LAtr[I] * AMult;
    end;
  end;
end;

class procedure TStockIndCalcOverlap.DonchianChannel(ABarStore: TStockBars; APeriod: Integer;
  out AUpper, AMid, ALower: TStockDoubleArray);
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(AUpper, LCount);
  SetLength(AMid, LCount);
  SetLength(ALower, LCount);

  // High/Low 1회 추출 후 슬라이딩 최대/최소(monotonic deque)로 O(N*period)->O(N).
  var LHighs: TStockDoubleArray;
  var LLows: TStockDoubleArray;
  SetLength(LHighs, LCount);
  SetLength(LLows, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LB := ABarStore.BarPtr[I];
    LHighs[I] := LB^.High;
    LLows[I] := LB^.Low;
  end;

  var LMaxHigh := TStockIndWindow.RollingMax(LHighs, APeriod);
  var LMinLow := TStockIndWindow.RollingMin(LLows, APeriod);

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      AUpper[I] := NaN;
      AMid[I] := NaN;
      ALower[I] := NaN;
      Continue;
    end;

    AUpper[I] := LMaxHigh[I];
    ALower[I] := LMinLow[I];
    AMid[I] := (LMaxHigh[I] + LMinLow[I]) / 2;
  end;
end;

function KrxPriceTick(APrice: Double): Double;
begin
  // 한국거래소 주식 호가단위 (2023 개편 기준).
  if APrice < 2000 then Result := 1
  else if APrice < 5000 then Result := 5
  else if APrice < 20000 then Result := 10
  else if APrice < 50000 then Result := 50
  else if APrice < 200000 then Result := 100
  else if APrice < 500000 then Result := 500
  else
  begin
    Result := 1000;
  end;

end;

function RoundToKrxTick(APrice: Double): Double;
var
  LTick: Double;
begin
  LTick := KrxPriceTick(APrice);
  Result := Round(APrice / LTick) * LTick;
end;

class procedure TStockIndCalcOverlap.PriceLimit(ABarStore: TStockBars;
  out AUpper, ALower: TStockDoubleArray);
var
  LCount: Integer;
  LPrevDayClose: Double;

  function DayOf(ATime: Int64): Int64;
  begin
    // 일봉 Time 은 8자리 yyyymmdd, 분/틱봉은 14자리 yyyymmddhhnnss.
    if ATime < 100000000 then
      Result := ATime
    else
      Result := ATime div 1000000;
  end;

begin
  // 한국 가격제한 — 직전 거래일 종가 ±30%, 호가단위 반올림.
  // 일봉은 봉마다 날짜가 바뀌어 직전 봉이 곧 직전 거래일이고,
  // 분/틱봉은 같은 날 봉들이 같은 직전일 종가를 공유한다.
  // 데이터의 첫 거래일은 직전 종가가 없어 NaN.
  LCount := ABarStore.Count;
  SetLength(AUpper, LCount);
  SetLength(ALower, LCount);
  LPrevDayClose := NaN;
  for var I := 0 to LCount - 1 do
  begin
    if (I > 0) and (DayOf(ABarStore[I].Time) <> DayOf(ABarStore[I - 1].Time)) then
      LPrevDayClose := ABarStore[I - 1].Close;

    if IsNaN(LPrevDayClose) then
    begin
      AUpper[I] := NaN;
      ALower[I] := NaN;
    end
    else
    begin
      AUpper[I] := RoundToKrxTick(LPrevDayClose * 1.3);
      ALower[I] := RoundToKrxTick(LPrevDayClose * 0.7);
    end;
  end;
end;

class function TStockIndCalcOverlap.McGinleyDynamic(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var LMD: Double;
begin
  SetLength(Result, Length(ACloses));
  if Length(ACloses) = 0 then
  begin
    Exit;
  end;

  Result[0] := ACloses[0];
  LMD := ACloses[0];
  for var I := 1 to High(ACloses) do
  begin
    // ACloses[I]=0 이면 Power(0,4)=0 → 분모 0(Inf/NaN 전파). 0/음수 종가는 직전 값으로 리셋.
    if (LMD <= 0) or (ACloses[I] <= 0) then LMD := ACloses[I]
    else
    begin
      LMD := LMD + (ACloses[I] - LMD) / (APeriod * Power(ACloses[I] / LMD, 4));
    end;

    Result[I] := LMD;
  end;
end;

class function TStockIndCalcOverlap.PriceChannelHigh(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  // High 추출 후 슬라이딩 최대(monotonic deque)로 O(N*period)->O(N).
  var LHighs: TStockDoubleArray;
  SetLength(LHighs, LCount);
  for var I := 0 to LCount - 1 do
    LHighs[I] := ABarStore.BarPtr[I]^.High;

  Result := TStockIndWindow.RollingMax(LHighs, APeriod);
end;

class function TStockIndCalcOverlap.PriceChannelLow(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  // Low 추출 후 슬라이딩 최소(monotonic deque)로 O(N*period)->O(N).
  var LLows: TStockDoubleArray;
  SetLength(LLows, LCount);
  for var I := 0 to LCount - 1 do
    LLows[I] := ABarStore.BarPtr[I]^.Low;

  Result := TStockIndWindow.RollingMin(LLows, APeriod);
end;

class function TStockIndCalcOverlap.MedianPrice(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    Result[I] := (ABarStore[I].High + ABarStore[I].Low) / 2;
end;

class function TStockIndCalcOverlap.TypicalPrice(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    Result[I] := (ABarStore[I].High + ABarStore[I].Low + ABarStore[I].Close) / 3;
end;

class function TStockIndCalcOverlap.WeightedClose(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    Result[I] := (ABarStore[I].High + ABarStore[I].Low + 2 * ABarStore[I].Close) / 4;
end;

class function TStockIndCalcOverlap.ZigZag(ABarStore: TStockBars; APct: Double): TStockDoubleArray;
var
  LCount, LLastPivotIdx: Integer;
  LLastPivot, LExtreme: Double;
  LIsUp: Boolean;
  LThreshold: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  for var I := 0 to LCount - 1 do
  begin
    Result[I] := NaN;
  end;

  if LCount < 3 then
  begin
    Exit;
  end;

  LThreshold := APct / 100;
  LLastPivotIdx := 0;
  LLastPivot := ABarStore[0].Close;
  LExtreme := LLastPivot;
  LIsUp := True;

  for var I := 1 to LCount - 1 do
  begin
    if LIsUp then
    begin
      if ABarStore[I].High > LExtreme then
      begin
        LExtreme := ABarStore[I].High;
      end;

      if ABarStore[I].Low < LExtreme * (1 - LThreshold) then
      begin
        Result[LLastPivotIdx] := LLastPivot;
        var LPivotIdx := LLastPivotIdx;
        var LPivotVal := LLastPivot;
        for var J := LLastPivotIdx + 1 to I - 1 do
          if ABarStore[J].High > LPivotVal then
          begin
            LPivotVal := ABarStore[J].High;
            LPivotIdx := J;
          end;
        Result[LPivotIdx] := LPivotVal;
        LLastPivotIdx := LPivotIdx;
        LLastPivot := LPivotVal;
        LExtreme := ABarStore[I].Low;
        LIsUp := False;
      end;
    end
    else
    begin
      if ABarStore[I].Low < LExtreme then
      begin
        LExtreme := ABarStore[I].Low;
      end;

      if ABarStore[I].High > LExtreme * (1 + LThreshold) then
      begin
        var LPivotIdx := LLastPivotIdx;
        var LPivotVal := LLastPivot;
        for var J := LLastPivotIdx + 1 to I - 1 do
          if ABarStore[J].Low < LPivotVal then
          begin
            LPivotVal := ABarStore[J].Low;
            LPivotIdx := J;
          end;
        Result[LPivotIdx] := LPivotVal;
        LLastPivotIdx := LPivotIdx;
        LLastPivot := LPivotVal;
        LExtreme := ABarStore[I].High;
        LIsUp := True;
      end;
    end;
  end;
end;

{$ENDREGION}

end.
