/// <summary>모멘텀 지표 — RSI / CCI / ROC / WilliamsR / CMO.
///
/// Phase 3 god class 해체의 두 번째 단계.
/// TStockIndicatorCalc 의 동일 메서드는 위임 stub 으로 유지.
/// </summary>
unit Stock.Indicators.Calc.Momentum;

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

  /// <summary>RSI·CCI·ROC 등 모멘텀 계열 지표 계산 모음.</summary>
  TStockIndCalcMomentum = class
  public
    /// <summary>
    ///   RSI — Wilder smoothing.
    /// </summary>
    class function RSI(const ACloses: TStockDoubleArray;
      APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   CCI — TypicalPrice 기반 (caller 가 TP 미리 계산해 전달).
    /// </summary>
    class function CCIFromTP(const ATypicalPrices: TStockDoubleArray;
      APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   ROC — Rate of Change.
    /// </summary>
    class function ROC(const ACloses: TStockDoubleArray;
      APeriod: Integer = 12): TStockDoubleArray; static;
    /// <summary>
    ///   Williams %R.
    /// </summary>
    class function WilliamsR(ABarStore: TStockBars;
      APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   CMO — Chande Momentum Oscillator.
    /// </summary>
    class function CMO(const ACloses: TStockDoubleArray;
      APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   TRIX — Triple-smoothed EMA 모멘텀.
    /// </summary>
    class function TRIX(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   TSI — True Strength Index.
    /// </summary>
    class function TSI(const ACloses: TStockDoubleArray; ALong, AShort: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Awesome Oscillator — SMA(5)-SMA(34) of midpoint.
    /// </summary>
    class function AwesomeOscillator(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Ultimate Oscillator — 3 기간 가중 BP/TR.
    /// </summary>
    class function UltimateOscillator(ABarStore: TStockBars;
      AP1, AP2, AP3: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   DPO — Detrended Price Oscillator.
    /// </summary>
    class function DPO(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Momentum — 단순 차이. Close[t] - Close[t-N]. ROC 와 달리 %가 아닌 절대값.
    /// </summary>
    class function Momentum(const ACloses: TStockDoubleArray;
      APeriod: Integer = 10): TStockDoubleArray; static;
    /// <summary>
    ///   RMI — Relative Momentum Index. RSI 변형, M봉 전과 비교 (RSI는 1봉 전).
    ///   기본 RSIPeriod=14, MomentumPeriod=5.
    /// </summary>
    class function RMI(const ACloses: TStockDoubleArray;
      ARSIPeriod: Integer = 14; AMomPeriod: Integer = 5): TStockDoubleArray; static;
    /// <summary>
    ///   Price Oscillator — (SMA_short - SMA_long) / SMA_long × 100. PPO 와 동등(EMA 대신 SMA).
    /// </summary>
    class function PriceOscillator(const ACloses: TStockDoubleArray;
      AShort: Integer = 12; ALong: Integer = 26): TStockDoubleArray; static;

    /// <summary>
    ///   Stochastic %K / %D — N봉 High/Low 대비 종가 위치.
    /// </summary>
    class procedure Stochastic(ABarStore: TStockBars; APeriodK, APeriodD: Integer;
      out APctK, APctD: TStockDoubleArray); static;
    /// <summary>
    ///   Stochastic Slow — FastK를 SMA(Slow)로 평활.
    /// </summary>
    class procedure StochasticSlow(ABarStore: TStockBars;
      APeriodK, ASlow, APeriodD: Integer;
      out AK, AD: TStockDoubleArray); static;
    /// <summary>
    ///   Stochastic RSI — RSI 에 Stochastic 공식 적용.
    /// </summary>
    class procedure StochasticRSI(const ACloses: TStockDoubleArray;
      ARSIPeriod, AStochPeriod, AKSmooth, ADSmooth: Integer;
      out AK, AD: TStockDoubleArray); static;
    /// <summary>
    ///   Klinger Oscillator — Volume Force 의 EMA 차.
    /// </summary>
    class function KlingerOscillator(ABarStore: TStockBars;
      AFast, ASlow: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Coppock Curve — WMA(ROC14 + ROC11).
    /// </summary>
    class function CoppockCurve(const ACloses: TStockDoubleArray): TStockDoubleArray; static;
    /// <summary>
    ///   Elder Ray Bull — High - EMA.
    /// </summary>
    class function ElderRayBull(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Elder Ray Bear — Low - EMA.
    /// </summary>
    class function ElderRayBear(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Fisher Transform — 가격을 -1~+1 정규화 후 Fisher 적용.
    /// </summary>
    class function FisherTransform(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Wave Trend — Typical Price 의 채널 인덱스.
    /// </summary>
    class procedure WaveTrend(ABarStore: TStockBars; AN1, AN2: Integer;
      out AWT1, AWT2: TStockDoubleArray); static;
    /// <summary>
    ///   Schaff Trend Cycle — MACD 의 더블 스무스 스토캐스틱.
    /// </summary>
    class function SchaffTC(const ACloses: TStockDoubleArray;
      AFast, ASlow, ACycle: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Connors RSI — RSI + Streak RSI + ROC PercentRank 평균.
    /// </summary>
    class function ConnorsRSI(const ACloses: TStockDoubleArray;
      ARSIPeriod, AStreakPeriod, ARankPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Squeeze Momentum — BB/KC 압축 + 종가-중간 모멘텀.
    /// </summary>
    class function SqueezeMomentum(ABarStore: TStockBars; ABBPeriod: Integer;
      ABBStd: Double; AKCPeriod: Integer; AKCMult: Double): TStockDoubleArray; static;
    /// <summary>
    ///   PPO — Percentage Price Oscillator.
    /// </summary>
    class procedure PPO(const ACloses: TStockDoubleArray; AFast, ASlow, ASignal: Integer;
      out APPO, ASig, AHist: TStockDoubleArray); static;
    /// <summary>
    ///   SMI — Stochastic Momentum Index.
    /// </summary>
    class function SMI(ABarStore: TStockBars; APeriod, ASmoothK, ASmoothD: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   MACD Histogram — MACD 의 히스토그램만.
    /// </summary>
    class function MACDHist(const ACloses: TStockDoubleArray;
      AFast, ASlow, ASignal: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   High-Low Position — 52주 등 N봉 내 종가 위치 %.
    /// </summary>
    class function HighLowPosition(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   RSI (Cutler 변형) — Wilder 가 아닌 단순 평균.
    /// </summary>
    class function RSICutler(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   CCV — Close Change Velocity (ROC 의 변화율).
    /// </summary>
    class function CCV(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   RVI — Relative Vigor Index. (C-O) 가중합 / (H-L) 가중합 → SMA(N).
    ///   Signal = SMA(RVI, 4).
    /// </summary>
    class procedure RVI(ABarStore: TStockBars; APeriod: Integer;
      out ARVI, ASignal: TStockDoubleArray); static;
    /// <summary>
    ///   TII — Trend Intensity Index. SMA(M) 기준 양/음 편차 N개 합 비율.
    /// </summary>
    class function TII(const ACloses: TStockDoubleArray;
      AMajor, AMinor: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   DeMarker — DeMax/(DeMax+DeMin) ∈ [0,1]. > 0.7 과매수, &lt; 0.3 과매도.
    /// </summary>
    class function DeMarker(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Center of Gravity (Ehlers). -sum(C[i]*(i+1)) / sum(C[i]) over N.
    /// </summary>
    class function CenterOfGravity(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   CFO — Chande Forecast Oscillator. (Close - LinReg(N)) / Close * 100.
    /// </summary>
    class function CFO(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   PGO — Pretty Good Oscillator. (Close - SMA(N)) / ATR(N).
    /// </summary>
    class function PGO(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Cyber Cycle (Ehlers). 가격에서 추세 제거 후 사이클 성분 추출.
    /// </summary>
    class function CyberCycle(const ACloses: TStockDoubleArray;
      AAlpha: Double = 0.07): TStockDoubleArray; static;

    /// <summary>
    ///   LC — Low Change %. 직전 N봉 봉 저가(Low) 최솟값 대비 현재 종가 등락률.
    ///   (Close[t] - min(Low[t-N+1..t])) / min(Low) × 100. 항상 ≥ 0.
    ///   LC 를 봉마다 센 것.
    /// </summary>
    class function LowChange(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   HC — High Change %. 직전 N봉 봉 고가(High) 최댓값 대비 현재 종가 등락률.
    ///   (Close[t] - max(High[t-N+1..t])) / max(High) × 100. 항상 ≤ 0.
    ///   HC 를 봉마다 센 것.
    /// </summary>
    class function HighChange(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
  end;

implementation

{$REGION 'uses'}
uses
  Stock.Indicators.Calc.Prices,      // Closes (ElderRay/Squeeze)
  Stock.Indicators.Calc.Volatility,  // BollingerBands (Squeeze)
  Stock.Indicators.Calc.Overlap,     // KeltnerChannel (Squeeze)
  Stock.Indicators.Calc.Trend,       // MACD (MACDHist)
  Stock.Indicators.Calc.Window;      // RollingMax/RollingMin (윈도우 최대/최소)

{$REGION 'TStockIndCalcMomentum'}
class function TStockIndCalcMomentum.RSI(const ACloses: TStockDoubleArray;
{$ENDREGION}
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LGain, LLoss, LDiff: Double;
  LAvgGain, LAvgLoss: Double;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if (LCount < APeriod + 1) or (APeriod <= 0) then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;
  LGain := 0; LLoss := 0;
  for var I := 1 to APeriod do
  begin
    LDiff := ACloses[I] - ACloses[I - 1];
    if LDiff > 0 then LGain := LGain + LDiff
    else
    begin
      LLoss := LLoss - LDiff;
    end;

  end;
  LAvgGain := LGain / APeriod;
  LAvgLoss := LLoss / APeriod;
  for var I := 0 to APeriod - 1 do
  begin
    Result[I] := NaN;
  end;

  if LAvgLoss = 0 then Result[APeriod] := 100
  else
  begin
    Result[APeriod] := 100 - 100 / (1 + LAvgGain / LAvgLoss);
  end;

  for var I := APeriod + 1 to LCount - 1 do
  begin
    LDiff := ACloses[I] - ACloses[I - 1];
    if LDiff > 0 then
    begin
      LAvgGain := (LAvgGain * (APeriod - 1) + LDiff) / APeriod;
      LAvgLoss := (LAvgLoss * (APeriod - 1)) / APeriod;
    end
    else
    begin
      LAvgGain := (LAvgGain * (APeriod - 1)) / APeriod;
      LAvgLoss := (LAvgLoss * (APeriod - 1) - LDiff) / APeriod;
    end;
    if LAvgLoss = 0 then Result[I] := 100
    else
    begin
      Result[I] := 100 - 100 / (1 + LAvgGain / LAvgLoss);
    end;

  end;
end;

class function TStockIndCalcMomentum.CCIFromTP(const ATypicalPrices: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LSMA: TStockMAResult;
  LCount: Integer;
  LMad: Double;
begin
  LCount := Length(ATypicalPrices);
  SetLength(Result, LCount);
  // APeriod<=0 이면 SMA 가 NaN 이 아닌 0.0 배열을 반환해 IsNaN 가드를 통과하고,
  // LMad/APeriod 가 0 으로 나누기(0/0=NaN) 가 되어 전 구간이 손상되므로 조기 NaN 반환.
  if APeriod <= 0 then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  LSMA := TStockMACalc.SMA(ATypicalPrices, APeriod);
  for var I := 0 to LCount - 1 do
  begin
    if IsNaN(LSMA[I]) then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LMad := 0;
    var LHasNaN: Boolean := False;
    for var J := I - APeriod + 1 to I do
    begin
      // 윈도우 내 결측(NaN) 가격이 섞이면 LMad 가 오염되므로 해당 봉을 NaN 처리.
      if IsNaN(ATypicalPrices[J]) then
      begin
        LHasNaN := True;
        Break;
      end;

      LMad := LMad + Abs(ATypicalPrices[J] - LSMA[I]);
    end;

    if LHasNaN then
    begin
      Result[I] := NaN;
      Continue;
    end;

    LMad := LMad / APeriod;
    if LMad = 0 then Result[I] := 0
    else
    begin
      Result[I] := (ATypicalPrices[I] - LSMA[I]) / (0.015 * LMad);
    end;

  end;
end;

class function TStockIndCalcMomentum.ROC(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if (I < APeriod) or (ACloses[I - APeriod] = 0) then
      Result[I] := NaN
    else
      Result[I] := (ACloses[I] - ACloses[I - APeriod]) / ACloses[I - APeriod] * 100;
  end;
end;

class function TStockIndCalcMomentum.WilliamsR(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);

  // High/Low 를 1회 추출(값복사 회피) 후 슬라이딩 최대/최소(monotonic deque)로 O(N*period)->O(N).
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
      Result[I] := NaN;
      Continue;
    end;

    var LHigh := LMaxHigh[I];
    var LLow := LMinLow[I];
    if LHigh = LLow then
      Result[I] := -50
    else
      Result[I] := (LHigh - ABarStore.BarPtr[I]^.Close) / (LHigh - LLow) * -100;
  end;
end;

class function TStockIndCalcMomentum.CMO(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LSumUp, LSumDown, LDiff: Double;
begin
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I < APeriod then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LSumUp := 0; LSumDown := 0;
    for var J := I - APeriod + 1 to I do
    begin
      LDiff := ACloses[J] - ACloses[J - 1];
      if LDiff > 0 then LSumUp := LSumUp + LDiff
      else
      begin
        LSumDown := LSumDown - LDiff;
      end;

    end;
    if (LSumUp + LSumDown) = 0 then Result[I] := 0
    else
    begin
      Result[I] := (LSumUp - LSumDown) / (LSumUp + LSumDown) * 100;
    end;

  end;
end;

class function TStockIndCalcMomentum.TRIX(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LE1, LE2, LE3: TStockMAResult;
begin
  LE1 := TStockMACalc.EMA(ACloses, APeriod);
  LE2 := TStockMACalc.EMA(LE1, APeriod);
  LE3 := TStockMACalc.EMA(LE2, APeriod);
  SetLength(Result, Length(ACloses));
  Result[0] := NaN;
  for var I := 1 to High(ACloses) do
  begin
    if IsNaN(LE3[I]) or IsNaN(LE3[I - 1]) or (LE3[I - 1] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LE3[I] - LE3[I - 1]) / LE3[I - 1] * 100;
  end;
end;

class function TStockIndCalcMomentum.TSI(const ACloses: TStockDoubleArray; ALong, AShort: Integer): TStockDoubleArray;
var
  LMomentum, LAbsMomentum: TStockDoubleArray;
  LSmooth1, LSmooth2, LAbsSmooth1, LAbsSmooth2: TStockMAResult;
begin
  SetLength(LMomentum, Length(ACloses));
  SetLength(LAbsMomentum, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I = 0 then
    begin
      LMomentum[I] := 0;
      LAbsMomentum[I] := 0;
    end
    else
    begin
      LMomentum[I] := ACloses[I] - ACloses[I - 1];
      LAbsMomentum[I] := Abs(LMomentum[I]);
    end;
  end;
  LSmooth1 := TStockMACalc.EMA(LMomentum, ALong);
  LSmooth2 := TStockMACalc.EMA(LSmooth1, AShort);
  LAbsSmooth1 := TStockMACalc.EMA(LAbsMomentum, ALong);
  LAbsSmooth2 := TStockMACalc.EMA(LAbsSmooth1, AShort);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(LSmooth2[I]) or IsNaN(LAbsSmooth2[I]) or (LAbsSmooth2[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := LSmooth2[I] / LAbsSmooth2[I] * 100;
  end;
end;

class function TStockIndCalcMomentum.AwesomeOscillator(ABarStore: TStockBars): TStockDoubleArray;
var LMid: TStockDoubleArray;
    LFast, LSlow: TStockMAResult;
begin
  SetLength(LMid, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    LMid[I] := (ABarStore[I].High + ABarStore[I].Low) / 2;
  LFast := TStockMACalc.SMA(LMid, 5);
  LSlow := TStockMACalc.SMA(LMid, 34);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) then Result[I] := NaN
    else
    begin
      Result[I] := LFast[I] - LSlow[I];
    end;

end;

class function TStockIndCalcMomentum.UltimateOscillator(ABarStore: TStockBars;
  AP1, AP2, AP3: Integer): TStockDoubleArray;
var
  LBP, LTR: TStockDoubleArray;
  LSumBP1, LSumBP2, LSumBP3, LSumTR1, LSumTR2, LSumTR3, LA1, LA2, LA3: Double;
  LMinLP, LMaxHP, LPrevClose: Double;
begin
  SetLength(LBP, ABarStore.Count);
  SetLength(LTR, ABarStore.Count);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then LPrevClose := ABarStore[0].Close
    else
    begin
      LPrevClose := ABarStore[I - 1].Close;
    end;

    LMinLP := Min(ABarStore[I].Low, LPrevClose);
    LMaxHP := Max(ABarStore[I].High, LPrevClose);
    LBP[I] := ABarStore[I].Close - LMinLP;
    LTR[I] := LMaxHP - LMinLP;
  end;
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I < AP3 then begin Result[I] := NaN; Continue; end;
    LSumBP1 := 0; LSumBP2 := 0; LSumBP3 := 0;
    LSumTR1 := 0; LSumTR2 := 0; LSumTR3 := 0;
    for var J := I - AP1 + 1 to I do
    begin
      LSumBP1 := LSumBP1 + LBP[J];
      LSumTR1 := LSumTR1 + LTR[J];
    end;

    for var J := I - AP2 + 1 to I do
    begin
      LSumBP2 := LSumBP2 + LBP[J];
      LSumTR2 := LSumTR2 + LTR[J];
    end;

    for var J := I - AP3 + 1 to I do
    begin
      LSumBP3 := LSumBP3 + LBP[J];
      LSumTR3 := LSumTR3 + LTR[J];
    end;

    if (LSumTR1 = 0) or (LSumTR2 = 0) or (LSumTR3 = 0) then begin Result[I] := NaN; Continue; end;
    LA1 := LSumBP1 / LSumTR1;
    LA2 := LSumBP2 / LSumTR2;
    LA3 := LSumBP3 / LSumTR3;
    Result[I] := 100 * (4 * LA1 + 2 * LA2 + LA3) / 7;
  end;
end;

class function TStockIndCalcMomentum.DPO(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var LSMA: TStockMAResult;
    LShift: Integer;
begin
  LSMA := TStockMACalc.SMA(ACloses, APeriod);
  LShift := APeriod div 2 + 1;
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if (I < LShift) or IsNaN(LSMA[I - LShift]) then Result[I] := NaN
    else
    begin
      Result[I] := ACloses[I] - LSMA[I - LShift];
    end;

  end;
end;

class function TStockIndCalcMomentum.Momentum(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if (I < APeriod) or IsNaN(ACloses[I]) or IsNaN(ACloses[I - APeriod]) then
      Result[I] := NaN
    else
      Result[I] := ACloses[I] - ACloses[I - APeriod];
  end;
end;

class function TStockIndCalcMomentum.RMI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AMomPeriod: Integer): TStockDoubleArray;
var
  LGain, LLoss: TStockDoubleArray;
  LAvgG, LAvgL: Double;
  LDiff: Double;
begin
  // 시드 분기(I = AMomPeriod + ARSIPeriod)에서 반드시 먼저 대입되므로 이 초기값은 계산에 영향 없음(W1036 억제).
  LAvgG := 0;
  LAvgL := 0;

  SetLength(Result, Length(ACloses));
  SetLength(LGain, Length(ACloses));
  SetLength(LLoss, Length(ACloses));

  // Gain/Loss — M봉 전 종가와의 차이 기준 (RSI 는 1봉 전)
  for var I := 0 to High(ACloses) do
  begin
    if (I < AMomPeriod) or IsNaN(ACloses[I]) or IsNaN(ACloses[I - AMomPeriod]) then
    begin
      LGain[I] := 0; LLoss[I] := 0;
      Continue;
    end;
    LDiff := ACloses[I] - ACloses[I - AMomPeriod];
    if LDiff > 0 then begin LGain[I] := LDiff; LLoss[I] := 0; end
    else begin LGain[I] := 0; LLoss[I] := -LDiff; end;
  end;

  // Wilder smoothing — RSIPeriod 평활
  for var I := 0 to High(ACloses) do
  begin
    if I < AMomPeriod + ARSIPeriod then
    begin
      Result[I] := NaN;
      Continue;
    end;
    // 초기 평균 (단순)
    if I = AMomPeriod + ARSIPeriod then
    begin
      LAvgG := 0; LAvgL := 0;
      // 최근 ARSIPeriod 개만 합산 — 기존 'to AMomPeriod+ARSIPeriod' 는 ARSIPeriod+1 개를 더해 분모와 불일치(seed 과대).
      for var K := AMomPeriod + 1 to AMomPeriod + ARSIPeriod do
      begin
        LAvgG := LAvgG + LGain[K];
        LAvgL := LAvgL + LLoss[K];
      end;
      LAvgG := LAvgG / ARSIPeriod;
      LAvgL := LAvgL / ARSIPeriod;
    end
    else
    begin
      // Wilder: avg = (prev*(N-1) + cur) / N
      LAvgG := (LAvgG * (ARSIPeriod - 1) + LGain[I]) / ARSIPeriod;
      LAvgL := (LAvgL * (ARSIPeriod - 1) + LLoss[I]) / ARSIPeriod;
    end;
    if LAvgL = 0 then Result[I] := 100
    else
    begin
      Result[I] := 100 - 100 / (1 + LAvgG / LAvgL);
    end;

  end;
end;

class function TStockIndCalcMomentum.PriceOscillator(const ACloses: TStockDoubleArray;
  AShort, ALong: Integer): TStockDoubleArray;
var
  LMaS, LMaL: TStockMAResult;
begin
  LMaS := TStockMACalc.SMA(ACloses, AShort);
  LMaL := TStockMACalc.SMA(ACloses, ALong);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(LMaS[I]) or IsNaN(LMaL[I]) or (LMaL[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LMaS[I] - LMaL[I]) / LMaL[I] * 100.0;
  end;
end;

class procedure TStockIndCalcMomentum.Stochastic(ABarStore: TStockBars; APeriodK, APeriodD: Integer;
  out APctK, APctD: TStockDoubleArray);
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(APctK, LCount);
  if LCount < APeriodK then
  begin
    for var I := 0 to LCount - 1 do
    begin
      APctK[I] := NaN;
    end;

    APctD := TStockMACalc.SMA(APctK, APeriodD);
    Exit;
  end;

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

  var LMaxHigh := TStockIndWindow.RollingMax(LHighs, APeriodK);
  var LMinLow := TStockIndWindow.RollingMin(LLows, APeriodK);

  for var I := 0 to APeriodK - 2 do
  begin
    APctK[I] := NaN;
  end;

  for var I := APeriodK - 1 to LCount - 1 do
  begin
    var LHigh := LMaxHigh[I];
    var LLow := LMinLow[I];
    if LHigh = LLow then
      APctK[I] := 50
    else
      APctK[I] := (ABarStore.BarPtr[I]^.Close - LLow) / (LHigh - LLow) * 100;
  end;
  APctD := TStockMACalc.SMA(APctK, APeriodD);
end;

class procedure TStockIndCalcMomentum.StochasticSlow(ABarStore: TStockBars;
  APeriodK, ASlow, APeriodD: Integer;
  out AK, AD: TStockDoubleArray);
var LFastK, LDummy: TStockDoubleArray;
begin
  Stochastic(ABarStore, APeriodK, 1, LFastK, LDummy);
  AK := TStockMACalc.SMA(LFastK, ASlow);
  AD := TStockMACalc.SMA(AK, APeriodD);
end;

class procedure TStockIndCalcMomentum.StochasticRSI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AStochPeriod, AKSmooth, ADSmooth: Integer;
  out AK, AD: TStockDoubleArray);
var
  LRSI, LStoch: TStockDoubleArray;
  LRH, LRL, LV: Double;
begin
  // AStochPeriod/ARSIPeriod<=0 이면 가드 'I < AStochPeriod - 1' 가 무력화되어 내부
  // High/Low 스캔이 비거나 역방향이 되고, LRH/LRL 이 초기 센티넬(-1e308/1e308)로 남아
  // 비정상 스케일 값이 결과에 전파되므로 AK/AD 를 전 구간 NaN 으로 조기 반환.
  if (AStochPeriod <= 0) or (ARSIPeriod <= 0) then
  begin
    SetLength(AK, Length(ACloses));
    SetLength(AD, Length(ACloses));
    for var I := 0 to High(ACloses) do
    begin
      AK[I] := NaN;
      AD[I] := NaN;
    end;

    Exit;
  end;

  LRSI := RSI(ACloses, ARSIPeriod);
  SetLength(LStoch, Length(LRSI));
  for var I := 0 to High(LRSI) do
  begin
    if (I < AStochPeriod - 1) or IsNaN(LRSI[I]) then
    begin
      LStoch[I] := NaN;
      Continue;
    end;
    LRH := -1e308; LRL := 1e308;
    for var J := I - AStochPeriod + 1 to I do
    begin
      if IsNaN(LRSI[J]) then
      begin
        Continue;
      end;

      LV := LRSI[J];
      if LV > LRH then
      begin
        LRH := LV;
      end;

      if LV < LRL then
      begin
        LRL := LV;
      end;

    end;
    if LRH = LRL then LStoch[I] := 50
    else
    begin
      LStoch[I] := (LRSI[I] - LRL) / (LRH - LRL) * 100;
    end;

  end;
  AK := TStockMACalc.SMA(LStoch, AKSmooth);
  AD := TStockMACalc.SMA(AK, ADSmooth);
end;

class function TStockIndCalcMomentum.KlingerOscillator(ABarStore: TStockBars;
  AFast, ASlow: Integer): TStockDoubleArray;
var
  LVF: TStockDoubleArray;
  LFast, LSlow: TStockMAResult;
  LDM, LCM, LPrevDM, LPrevCM, LTrend, LPrevTrend: Double;
  LHL: Double;
begin
  SetLength(LVF, ABarStore.Count);
  LPrevDM := 0; LPrevCM := 0; LPrevTrend := 0;
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I = 0 then begin LVF[I] := 0; Continue; end;
    LHL := ABarStore[I].High + ABarStore[I].Low + ABarStore[I].Close;
    if LHL > (ABarStore[I - 1].High + ABarStore[I - 1].Low + ABarStore[I - 1].Close) then
      LTrend := 1 else LTrend := -1;
    LDM := ABarStore[I].High - ABarStore[I].Low;
    if LTrend = LPrevTrend then LCM := LPrevCM + LDM
    else
    begin
      LCM := LPrevDM + LDM;
    end;

    if LCM = 0 then LVF[I] := 0
    else
    begin
      LVF[I] := ABarStore[I].Volume * Abs(2 * (LDM / LCM) - 1) * LTrend * 100;
    end;

    LPrevDM := LDM; LPrevCM := LCM; LPrevTrend := LTrend;
  end;
  LFast := TStockMACalc.EMA(LVF, AFast);
  LSlow := TStockMACalc.EMA(LVF, ASlow);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) then Result[I] := NaN
    else
    begin
      Result[I] := LFast[I] - LSlow[I];
    end;

end;

class function TStockIndCalcMomentum.CoppockCurve(const ACloses: TStockDoubleArray): TStockDoubleArray;
var LR1, LR2, LSum: TStockDoubleArray;
begin
  LR1 := ROC(ACloses, 14);
  LR2 := ROC(ACloses, 11);
  SetLength(LSum, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(LR1[I]) or IsNaN(LR2[I]) then LSum[I] := NaN
    else
    begin
      LSum[I] := LR1[I] + LR2[I];
    end;

  Result := TStockMACalc.WMA(LSum, 10);
end;

class function TStockIndCalcMomentum.ElderRayBull(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var LE: TStockMAResult;
    LCloses: TStockDoubleArray;
begin
  LCloses := TStockIndCalcPrices.Closes(ABarStore);
  LE := TStockMACalc.EMA(LCloses, APeriod);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LE[I]) then Result[I] := NaN
    else
    begin
      Result[I] := ABarStore[I].High - LE[I];
    end;

end;

class function TStockIndCalcMomentum.ElderRayBear(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var LE: TStockMAResult;
    LCloses: TStockDoubleArray;
begin
  LCloses := TStockIndCalcPrices.Closes(ABarStore);
  LE := TStockMACalc.EMA(LCloses, APeriod);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LE[I]) then Result[I] := NaN
    else
    begin
      Result[I] := ABarStore[I].Low - LE[I];
    end;

end;

class function TStockIndCalcMomentum.FisherTransform(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LMid, LValue, LFisher, LX: Double;
  LMinL, LMaxH: Double;
  LV, LF: TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  // APeriod<=0 이면 첫 계산 인덱스(I=0)에서 LV[-1]/LF[-1] 음수 인덱스 접근이 발생하므로
  // 전 구간 NaN 으로 조기 반환 (ERangeError/메모리 손상 방지).
  if APeriod <= 0 then
  begin
    for var I := 0 to ABarStore.Count - 1 do
      Result[I] := NaN;
    Exit;
  end;

  SetLength(LV, ABarStore.Count);
  SetLength(LF, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if I < APeriod then begin Result[I] := NaN; LV[I] := 0; LF[I] := 0; Continue; end;
    LMaxH := -1e308; LMinL := 1e308;
    for var J := I - APeriod + 1 to I do
    begin
      if ABarStore[J].High > LMaxH then
      begin
        LMaxH := ABarStore[J].High;
      end;

      if ABarStore[J].Low < LMinL then
      begin
        LMinL := ABarStore[J].Low;
      end;

    end;
    if LMaxH = LMinL then LX := 0
    else
    begin
      LMid := (ABarStore[I].High + ABarStore[I].Low) / 2;
      LX := 2 * ((LMid - LMinL) / (LMaxH - LMinL) - 0.5);
    end;
    LValue := 0.66 * LX + 0.67 * LV[I - 1];
    if LValue > 0.999 then
    begin
      LValue := 0.999;
    end;

    if LValue < -0.999 then
    begin
      LValue := -0.999;
    end;

    LV[I] := LValue;
    LFisher := 0.5 * Ln((1 + LValue) / (1 - LValue)) + 0.5 * LF[I - 1];
    LF[I] := LFisher;
    Result[I] := LFisher;
  end;
end;

class procedure TStockIndCalcMomentum.WaveTrend(ABarStore: TStockBars; AN1, AN2: Integer;
  out AWT1, AWT2: TStockDoubleArray);
var
  LAP, LESA, LD, LCI: TStockDoubleArray;
  LE: TStockMAResult;
begin
  SetLength(LAP, ABarStore.Count);
  SetLength(LD, ABarStore.Count);
  SetLength(LCI, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    LAP[I] := (ABarStore[I].High + ABarStore[I].Low + ABarStore[I].Close) / 3;
  LE := TStockMACalc.EMA(LAP, AN1);
  LESA := LE;
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LESA[I]) then LD[I] := 0
    else
    begin
      LD[I] := Abs(LAP[I] - LESA[I]);
    end;

  var LDE: TStockMAResult := TStockMACalc.EMA(LD, AN1);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LESA[I]) or IsNaN(LDE[I]) or (LDE[I] = 0) then LCI[I] := 0
    else
    begin
      LCI[I] := (LAP[I] - LESA[I]) / (0.015 * LDE[I]);
    end;

  AWT1 := TStockMACalc.EMA(LCI, AN2);
  AWT2 := TStockMACalc.SMA(AWT1, 4);
end;

class function TStockIndCalcMomentum.SchaffTC(const ACloses: TStockDoubleArray;
  AFast, ASlow, ACycle: Integer): TStockDoubleArray;
var
  LFast, LSlow: TStockMAResult;
  LMacd: TStockDoubleArray;
  LK1, LK2, LD2: TStockDoubleArray;
  LH, LLow: Double;
begin
  LFast := TStockMACalc.EMA(ACloses, AFast);
  LSlow := TStockMACalc.EMA(ACloses, ASlow);
  SetLength(LMacd, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) then LMacd[I] := NaN
    else
    begin
      LMacd[I] := LFast[I] - LSlow[I];
    end;

  SetLength(LK1, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I < ACycle then begin LK1[I] := 50; Continue; end;
    LH := -1e308; LLow := 1e308;
    for var J := I - ACycle + 1 to I do
      if not IsNaN(LMacd[J]) then
      begin
        if LMacd[J] > LH then
        begin
          LH := LMacd[J];
        end;

        if LMacd[J] < LLow then
        begin
          LLow := LMacd[J];
        end;

      end;
    if LH = LLow then LK1[I] := 50
    else
    begin
      LK1[I] := (LMacd[I] - LLow) / (LH - LLow) * 100;
    end;

  end;
  LD2 := TStockMACalc.EMA(LK1, ACycle);

  SetLength(LK2, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I < ACycle * 2 then begin LK2[I] := 50; Continue; end;
    LH := -1e308; LLow := 1e308;
    for var J := I - ACycle + 1 to I do
      if not IsNaN(LD2[J]) then
      begin
        if LD2[J] > LH then
        begin
          LH := LD2[J];
        end;

        if LD2[J] < LLow then
        begin
          LLow := LD2[J];
        end;

      end;
    if LH = LLow then LK2[I] := 50
    else
    begin
      LK2[I] := (LD2[I] - LLow) / (LH - LLow) * 100;
    end;

  end;
  Result := TStockMACalc.EMA(LK2, ACycle);
end;

class function TStockIndCalcMomentum.ConnorsRSI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AStreakPeriod, ARankPeriod: Integer): TStockDoubleArray;
var
  LR1, LStreaks, LR2, LRoc, LRank: TStockDoubleArray;
  LStreak: Integer;
begin
  LR1 := RSI(ACloses, ARSIPeriod);
  SetLength(LStreaks, Length(ACloses));
  LStreak := 0;
  for var I := 0 to High(ACloses) do
  begin
    if I = 0 then LStreaks[I] := 0
    else
    begin
      if ACloses[I] > ACloses[I - 1] then
      begin
        if LStreak >= 0 then
        begin
          Inc(LStreak);
        end
        else
        begin
          LStreak := 1;
        end;

      end
      else
      if ACloses[I] < ACloses[I - 1] then
      begin
        if LStreak <= 0 then
        begin
          Dec(LStreak);
        end
        else
        begin
          LStreak := -1;
        end;

      end
      else
      begin
        LStreak := 0;
      end;

      LStreaks[I] := LStreak;
    end;
  end;
  LR2 := RSI(LStreaks, AStreakPeriod);

  LRoc := ROC(ACloses, 1);
  SetLength(LRank, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I < ARankPeriod then begin LRank[I] := 50; Continue; end;
    var LCnt: Integer := 0;
    // 과거 ARankPeriod 개를 모두 비교해야 분모(ARankPeriod)와 일치 — 기존 'I-ARankPeriod+1' 은 1개 부족해 100 도달 불가.
    for var J := I - ARankPeriod to I - 1 do
      if (not IsNaN(LRoc[J])) and (not IsNaN(LRoc[I])) and (LRoc[J] < LRoc[I]) then
      begin
        Inc(LCnt);
      end;

    LRank[I] := LCnt / Max(1, ARankPeriod) * 100;
  end;

  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(LR1[I]) or IsNaN(LR2[I]) then Result[I] := NaN
    else
    begin
      Result[I] := (LR1[I] + LR2[I] + LRank[I]) / 3;
    end;

  end;
end;

class function TStockIndCalcMomentum.SqueezeMomentum(ABarStore: TStockBars; ABBPeriod: Integer;
  ABBStd: Double; AKCPeriod: Integer; AKCMult: Double): TStockDoubleArray;
var
  LCloses: TStockDoubleArray;
  LBBU, LBBM, LBBL, LKCU, LKCM, LKCL: TStockDoubleArray;
  LSqueeze: Boolean;
begin
  LCloses := TStockIndCalcPrices.Closes(ABarStore);
  TStockIndCalcVolatility.BollingerBands(LCloses, ABBPeriod, ABBStd, LBBU, LBBM, LBBL);
  TStockIndCalcOverlap.KeltnerChannel(ABarStore, AKCPeriod, AKCPeriod, AKCMult, LKCU, LKCM, LKCL);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if IsNaN(LBBU[I]) or IsNaN(LKCU[I]) then begin Result[I] := NaN; Continue; end;
    LSqueeze := (LBBU[I] < LKCU[I]) and (LBBL[I] > LKCL[I]);
    if LSqueeze then Result[I] := -100
    else
    begin
      Result[I] := LCloses[I] - LBBM[I];
    end;

  end;
end;

class procedure TStockIndCalcMomentum.PPO(const ACloses: TStockDoubleArray; AFast, ASlow, ASignal: Integer;
  out APPO, ASig, AHist: TStockDoubleArray);
var LFast, LSlow: TStockMAResult;
begin
  LFast := TStockMACalc.EMA(ACloses, AFast);
  LSlow := TStockMACalc.EMA(ACloses, ASlow);
  SetLength(APPO, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) or (LSlow[I] = 0) then APPO[I] := NaN
    else
    begin
      APPO[I] := (LFast[I] - LSlow[I]) / LSlow[I] * 100;
    end;

  ASig := TStockMACalc.EMA(APPO, ASignal);
  SetLength(AHist, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(APPO[I]) or IsNaN(ASig[I]) then AHist[I] := NaN
    else
    begin
      AHist[I] := APPO[I] - ASig[I];
    end;

end;

class function TStockIndCalcMomentum.SMI(ABarStore: TStockBars; APeriod, ASmoothK, ASmoothD: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LMid, LRange: TStockDoubleArray;
  LMidEMA1, LMidEMA2, LRangeEMA1, LRangeEMA2: TStockMAResult;
begin
  LCount := ABarStore.Count;
  SetLength(LMid, LCount);
  SetLength(LRange, LCount);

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
      LMid[I] := 0;
      LRange[I] := 0;
      Continue;
    end;

    var LH := LMaxHigh[I];
    var LL := LMinLow[I];
    LMid[I] := ABarStore.BarPtr[I]^.Close - (LH + LL) / 2;
    LRange[I] := LH - LL;
  end;
  LMidEMA1 := TStockMACalc.EMA(LMid, ASmoothK);
  LMidEMA2 := TStockMACalc.EMA(LMidEMA1, ASmoothD);
  LRangeEMA1 := TStockMACalc.EMA(LRange, ASmoothK);
  LRangeEMA2 := TStockMACalc.EMA(LRangeEMA1, ASmoothD);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LMidEMA2[I]) or IsNaN(LRangeEMA2[I]) or (LRangeEMA2[I] = 0) then Result[I] := NaN
    else
    begin
      Result[I] := 100 * (LMidEMA2[I] / (LRangeEMA2[I] / 2));
    end;

end;

class function TStockIndCalcMomentum.MACDHist(const ACloses: TStockDoubleArray;
  AFast, ASlow, ASignal: Integer): TStockDoubleArray;
var M, S: TStockDoubleArray;
begin
  TStockIndCalcTrend.MACD(ACloses, AFast, ASlow, ASignal, M, S, Result);
end;

class function TStockIndCalcMomentum.HighLowPosition(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);

  // High/Low 1회 추출 후 슬라이딩 최대/최소 — 52주(기본 252) 같은 큰 period 에서 O(N*period)->O(N).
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
      Result[I] := NaN;
      Continue;
    end;

    var LH := LMaxHigh[I];
    var LL := LMinLow[I];
    if LH = LL then
      Result[I] := 50
    else
      Result[I] := (ABarStore.BarPtr[I]^.Close - LL) / (LH - LL) * 100;
  end;
end;

class function TStockIndCalcMomentum.RSICutler(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LDiff, LGainSum, LLossSum, LAvgGain, LAvgLoss: Double;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  // APeriod<=0 이면 본문 LGainSum/APeriod 가 0 으로 나누기(0/0=NaN, Inf) 가 되고
  // 음수면 내부 인덱싱이 어긋나므로 RSI 본함수와 동일하게 비정상 기간을 전 구간 NaN 으로 조기 반환.
  if (LCount < APeriod + 1) or (APeriod <= 0) then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to APeriod - 1 do
  begin
    Result[I] := NaN;
  end;

  for var I := APeriod to LCount - 1 do
  begin
    LGainSum := 0; LLossSum := 0;
    for var J := I - APeriod + 1 to I do
    begin
      if J = 0 then
      begin
        Continue;
      end;

      LDiff := ACloses[J] - ACloses[J - 1];
      if LDiff > 0 then LGainSum := LGainSum + LDiff
      else
      begin
        LLossSum := LLossSum - LDiff;
      end;

    end;
    LAvgGain := LGainSum / APeriod;
    LAvgLoss := LLossSum / APeriod;
    if LAvgLoss = 0 then Result[I] := 100
    else
    begin
      Result[I] := 100 - 100 / (1 + LAvgGain / LAvgLoss);
    end;

  end;
end;

class function TStockIndCalcMomentum.CCV(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var LSlope: Double;
begin
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if I < APeriod * 2 then begin Result[I] := NaN; Continue; end;
    if (ACloses[I - APeriod] = 0) or (ACloses[I - APeriod * 2] = 0) then
      Result[I] := 0
    else
    begin
      var LRoc1 := (ACloses[I] - ACloses[I - APeriod]) / ACloses[I - APeriod] * 100;
      var LRoc2 := (ACloses[I - APeriod] - ACloses[I - APeriod * 2]) / ACloses[I - APeriod * 2] * 100;
      LSlope := LRoc1 - LRoc2;
      Result[I] := LSlope;
    end;
  end;
end;

class procedure TStockIndCalcMomentum.RVI(ABarStore: TStockBars; APeriod: Integer;
  out ARVI, ASignal: TStockDoubleArray);
var
  LCount: Integer;
  LNum, LDen: TStockDoubleArray;

  function W(I: Integer; AHigh: Boolean): Double;
  // 가중치: (B[i] + 2*B[i-1] + 2*B[i-2] + B[i-3]) / 6
  // AHigh=False → (C-O), True → (H-L)
    function V(K: Integer): Double;
    begin
      if (K < 0) or (K >= LCount) then
      begin
        Exit(0);
      end;

      if AHigh then Result := ABarStore[K].High - ABarStore[K].Low
      else
      begin
        Result := ABarStore[K].Close - ABarStore[K].Open;
      end;

    end;
  begin
    Result := (V(I) + 2 * V(I - 1) + 2 * V(I - 2) + V(I - 3)) / 6;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(LNum, LCount);
  SetLength(LDen, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LNum[I] := W(I, False);
    LDen[I] := W(I, True);
  end;

  SetLength(ARVI, LCount);
  // RVI = SMA(num/den, period)
  var LSumN: Double := 0; var LSumD: Double := 0;
  for var I := 0 to LCount - 1 do
  begin
    LSumN := LSumN + LNum[I];
    LSumD := LSumD + LDen[I];
    if I >= APeriod then
    begin
      LSumN := LSumN - LNum[I - APeriod];
      LSumD := LSumD - LDen[I - APeriod];
    end;
    if (I >= APeriod - 1) and (LSumD <> 0) then
      ARVI[I] := LSumN / LSumD
    else
      ARVI[I] := NaN;
  end;

  // Signal = SMA(RVI, 4) — 4 가중 가중치 동일 패턴.
  SetLength(ASignal, LCount);
  for var I := 0 to LCount - 1 do
  begin
    if (I < 3) or IsNaN(ARVI[I]) or IsNaN(ARVI[I-1])
        or IsNaN(ARVI[I-2]) or IsNaN(ARVI[I-3]) then
      ASignal[I] := NaN
    else
      ASignal[I] := (ARVI[I] + 2*ARVI[I-1] + 2*ARVI[I-2] + ARVI[I-3]) / 6;
  end;
end;

class function TStockIndCalcMomentum.TII(const ACloses: TStockDoubleArray;
  AMajor, AMinor: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LSMA: TStockDoubleArray;
  LPos, LNeg: Double;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if (AMajor <= 0) or (AMinor <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  LSMA := TStockMACalc.SMA(ACloses, AMajor);
  for var I := 0 to LCount - 1 do
  begin
    if (I < AMinor - 1) or IsNaN(LSMA[I]) then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LPos := 0; LNeg := 0;
    var LHasNaN: Boolean := False;
    for var J := I - AMinor + 1 to I do
    begin
      if IsNaN(LSMA[J]) then begin LHasNaN := True; Break; end;
      var LDev := ACloses[J] - LSMA[J];
      if LDev > 0 then LPos := LPos + LDev
      else
      begin
        LNeg := LNeg - LDev;
      end;

    end;
    if LHasNaN or (LPos + LNeg = 0) then
      Result[I] := NaN
    else
      Result[I] := LPos / (LPos + LNeg) * 100;
  end;
end;

class function TStockIndCalcMomentum.DeMarker(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LDeMax, LDeMin: TStockDoubleArray;
  LSumMax, LSumMin: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  SetLength(LDeMax, LCount);
  SetLength(LDeMin, LCount);
  LDeMax[0] := 0; LDeMin[0] := 0;
  for var I := 1 to LCount - 1 do
  begin
    var LDh := ABarStore[I].High - ABarStore[I - 1].High;
    var LDl := ABarStore[I - 1].Low - ABarStore[I].Low;
    if LDh > 0 then
    begin
      LDeMax[I] := LDh;
    end
    else
    begin
      LDeMax[I] := 0;
    end;

    if LDl > 0 then
    begin
      LDeMin[I] := LDl;
    end
    else
    begin
      LDeMin[I] := 0;
    end;

  end;

  LSumMax := 0; LSumMin := 0;
  for var I := 0 to LCount - 1 do
  begin
    LSumMax := LSumMax + LDeMax[I];
    LSumMin := LSumMin + LDeMin[I];
    if I >= APeriod then
    begin
      LSumMax := LSumMax - LDeMax[I - APeriod];
      LSumMin := LSumMin - LDeMin[I - APeriod];
    end;
    // I=APeriod-1 의 윈도우는 합성값 LDeMax[0]/LDeMin[0]=0 을 포함하므로 한 칸 뒤(I=APeriod)부터 유효.
    if (I < APeriod) or (LSumMax + LSumMin = 0) then
      Result[I] := NaN
    else
      Result[I] := LSumMax / (LSumMax + LSumMin);
  end;
end;

class function TStockIndCalcMomentum.CenterOfGravity(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LNum, LDen: Double;
  LHasNaN: Boolean;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LNum := 0; LDen := 0;
    LHasNaN := False;
    for var J := 0 to APeriod - 1 do
    begin
      var LIdx := I - J;
      if IsNaN(ACloses[LIdx]) then begin LHasNaN := True; Break; end;
      LNum := LNum + ACloses[LIdx] * (J + 1);
      LDen := LDen + ACloses[LIdx];
    end;
    if LHasNaN or (LDen = 0) then Result[I] := NaN
    else
    begin
      Result[I] := -LNum / LDen;
    end;

  end;
end;

class function TStockIndCalcMomentum.CFO(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LLR: TStockDoubleArray;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  LLR := TStockIndCalcOverlap.LinearRegression(ACloses, APeriod);
  for var I := 0 to LCount - 1 do
    if IsNaN(LLR[I]) or (ACloses[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := (ACloses[I] - LLR[I]) / ACloses[I] * 100;
end;

class function TStockIndCalcMomentum.CyberCycle(const ACloses: TStockDoubleArray;
  AAlpha: Double): TStockDoubleArray;
var
  LCount: Integer;
  LSmooth: TStockDoubleArray;
  LA1, LA2, LCoef1, LCoef2, LCoef3: Double;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  if AAlpha <= 0 then
  begin
    AAlpha := 0.07;
  end;

  if AAlpha >= 1 then
  begin
    AAlpha := 0.99;
  end;

  SetLength(LSmooth, LCount);
  for var I := 0 to LCount - 1 do
  begin
    if (I < 3) or IsNaN(ACloses[I]) then
      LSmooth[I] := NaN
    else
      LSmooth[I] := (ACloses[I] + 2 * ACloses[I-1] + 2 * ACloses[I-2] + ACloses[I-3]) / 6;
  end;

  LA1 := 1 - 0.5 * AAlpha;
  LCoef1 := LA1 * LA1;
  LCoef2 := 2 * (1 - AAlpha);
  LCoef3 := (1 - AAlpha) * (1 - AAlpha);

  // 초기 6봉: warm-up (seed = 0).
  for var I := 0 to LCount - 1 do
  begin
    Result[I] := 0;
  end;

  for var I := 7 to LCount - 1 do
  begin
    if IsNaN(LSmooth[I]) or IsNaN(LSmooth[I-1]) or IsNaN(LSmooth[I-2]) then
    begin
      Result[I] := Result[I - 1];
      Continue;
    end;
    LA2 := LSmooth[I] - 2 * LSmooth[I-1] + LSmooth[I-2];
    Result[I] := LCoef1 * LA2 + LCoef2 * Result[I-1] - LCoef3 * Result[I-2];
  end;
  // 초기 7봉은 NaN 표시.
  for var I := 0 to Min(6, LCount - 1) do
  begin
    Result[I] := NaN;
  end;

end;

class function TStockIndCalcMomentum.PGO(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LCloses, LSMA, LATR: TStockDoubleArray;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  SetLength(LCloses, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LCloses[I] := ABarStore[I].Close;
  end;

  LSMA := TStockMACalc.SMA(LCloses, APeriod);
  LATR := TStockIndCalcVolatility.ATR(ABarStore, APeriod);
  for var I := 0 to LCount - 1 do
    if IsNaN(LSMA[I]) or IsNaN(LATR[I]) or (LATR[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LCloses[I] - LSMA[I]) / LATR[I];
end;

class function TStockIndCalcMomentum.LowChange(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount, LStart: Integer;
  LMinLow, LLow, LClose: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LStart := I - APeriod + 1;
    LMinLow := NaN;
    for var J := LStart to I do
    begin
      LLow := ABarStore[J].Low;
      if IsNaN(LLow) or (LLow <= 0) then
      begin
        Continue;
      end;

      if IsNaN(LMinLow) or (LLow < LMinLow) then
      begin
        LMinLow := LLow;
      end;

    end;
    LClose := ABarStore[I].Close;
    if IsNaN(LMinLow) or (LMinLow <= 0) or IsNaN(LClose) or (LClose <= 0) then
      Result[I] := NaN
    else
      Result[I] := (LClose - LMinLow) / LMinLow * 100.0;
  end;
end;

class function TStockIndCalcMomentum.HighChange(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount, LStart: Integer;
  LMaxHigh, LHigh, LClose: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LStart := I - APeriod + 1;
    LMaxHigh := NaN;
    for var J := LStart to I do
    begin
      LHigh := ABarStore[J].High;
      if IsNaN(LHigh) or (LHigh <= 0) then
      begin
        Continue;
      end;

      if IsNaN(LMaxHigh) or (LHigh > LMaxHigh) then
      begin
        LMaxHigh := LHigh;
      end;

    end;
    LClose := ABarStore[I].Close;
    if IsNaN(LMaxHigh) or (LMaxHigh <= 0) or IsNaN(LClose) or (LClose <= 0) then
      Result[I] := NaN
    else
      Result[I] := (LClose - LMaxHigh) / LMaxHigh * 100.0;
  end;
end;

{$ENDREGION}

end.
