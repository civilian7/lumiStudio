/// <summary>추세 지표 — MACD/ADX/DMI/Aroon/Vortex/MassIndex/ChoppinessIndex.
///
/// Phase 3 god class 해체의 추세 카테고리.
/// </summary>
unit Stock.Indicators.Calc.Trend;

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

  /// <summary>MACD·ADX·DMI 등 추세 계열 지표 계산 모음.</summary>
  TStockIndCalcTrend = class
  public
    /// <summary>
    ///   MACD — Fast EMA / Slow EMA / Signal EMA / Histogram.
    /// </summary>
    class procedure MACD(const ACloses: TStockDoubleArray;
      AFast, ASlow, ASignal: Integer;
      out AMACD, ASig, AHist: TStockDoubleArray); static;

    /// <summary>
    ///   ADX — Wilder 평균 진폭 방향성 지표.
    /// </summary>
    class function ADX(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   DMI — +DI/-DI 방향성 지표.
    /// </summary>
    class procedure DMI(ABarStore: TStockBars; APeriod: Integer;
      out APlusDI, AMinusDI: TStockDoubleArray); static;

    /// <summary>
    ///   DMI 오실레이터 — +DI - -DI.
    /// </summary>
    class function DMIOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Aroon Up/Down — 최근 N봉 내 신고가/신저가까지의 거리(%).
    /// </summary>
    class procedure Aroon(ABarStore: TStockBars; APeriod: Integer;
      out AUp, ADown: TStockDoubleArray); static;

    /// <summary>
    ///   Aroon 오실레이터 — Aroon Up - Aroon Down.
    /// </summary>
    class function AroonOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Vortex — VI+/VI-.
    /// </summary>
    class procedure Vortex(ABarStore: TStockBars; APeriod: Integer;
      out APlus, AMinus: TStockDoubleArray); static;

    /// <summary>
    ///   Mass Index — Range 의 EMA/EMA-of-EMA 비율 합.
    /// </summary>
    class function MassIndex(ABarStore: TStockBars;
      AEmaPeriod, ASumPeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   Choppiness Index — 추세 vs 횡보 측정.
    /// </summary>
    class function ChoppinessIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;

    /// <summary>
    ///   일목균형표 — 전환선/기준선/선행스팬1/선행스팬2/후행스팬.
    /// </summary>
    class procedure Ichimoku(ABarStore: TStockBars; ATenkan, AKijun, ASenkouB: Integer;
      out ATenkanLine, AKijunLine, ASenkouA, ASenkouBLine, AChikou: TStockDoubleArray); static;

    /// <summary>
    ///   Williams Alligator — Jaw(13)/Teeth(8)/Lips(5) SMA.
    /// </summary>
    class procedure WilliamsAlligator(ABarStore: TStockBars;
      out AJaw, ATeeth, ALips: TStockDoubleArray); static;

    /// <summary>
    ///   Supertrend — ATR 기반 추세 전환선.
    /// </summary>
    class function Supertrend(ABarStore: TStockBars; APeriod: Integer;
      AMult: Double): TStockDoubleArray; static;

    /// <summary>
    ///   Parabolic SAR — 추세 가속 반전 시스템.
    /// </summary>
    class function ParabolicSAR(ABarStore: TStockBars;
      AAccel, AMaxAccel: Double): TStockDoubleArray; static;

    /// <summary>
    ///   Elder Impulse — EMA(13) + MACD Hist 결합 추세 신호 (Bull=1/Bear=-1/Neutral=0).
    /// </summary>
    class function ElderImpulse(ABarStore: TStockBars): TStockDoubleArray; static;

    /// <summary>
    ///   Chande Kroll Stop — ATR 기반 추세 stop 라인. Long stop / Short stop.
    /// </summary>
    class procedure ChandeKrollStop(ABarStore: TStockBars;
      APeriod: Integer; AMult: Double; AStopPeriod: Integer;
      out ALongStop, AShortStop: TStockDoubleArray); static;
    /// <summary>
    ///   VHF — Vertical Horizontal Filter. |HHC-LLC| / sum|ΔC| over N.
    /// </summary>
    class function VHF(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
  end;

implementation

{$REGION 'uses'}
uses
  Stock.Indicators.Calc.Volatility,  // ATR (ChoppinessIndex/Supertrend 의존)
  Stock.Indicators.Calc.Prices,      // Closes (ElderImpulse 의존)
  Stock.Indicators.Calc.Window;      // RollingMax/RollingMin (윈도우 최대/최소)

{$REGION 'TStockIndCalcTrend'}
class procedure TStockIndCalcTrend.MACD(const ACloses: TStockDoubleArray;
{$ENDREGION}
  AFast, ASlow, ASignal: Integer;
  out AMACD, ASig, AHist: TStockDoubleArray);
var
  LFast, LSlow: TStockMAResult;
  LCount: Integer;
begin
  LCount := Length(ACloses);
  LFast := TStockMACalc.EMA(ACloses, AFast);
  LSlow := TStockMACalc.EMA(ACloses, ASlow);
  SetLength(AMACD, LCount);
  for var I := 0 to LCount - 1 do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) then
      AMACD[I] := NaN
    else
      AMACD[I] := LFast[I] - LSlow[I];
  ASig := TStockMACalc.EMA(AMACD, ASignal);
  SetLength(AHist, LCount);
  for var I := 0 to LCount - 1 do
    if IsNaN(AMACD[I]) or IsNaN(ASig[I]) then
      AHist[I] := NaN
    else
      AHist[I] := AMACD[I] - ASig[I];
end;

class function TStockIndCalcTrend.ADX(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LTR, LDmPlus, LDmMinus, LUp, LDown: Double;
  LATR, LDIPlus, LDIMinus: Double;
  LDX: Double;
  LADX: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  // APeriod<=0 이면 이후 LATR/APeriod 등에서 0 나누기 → 전부 NaN 으로 채우고 종료.
  if APeriod <= 0 then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  if LCount < APeriod * 2 then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  LTR := 0; LDmPlus := 0; LDmMinus := 0;
  for var I := 1 to APeriod do
  begin
    LUp := ABarStore[I].High - ABarStore[I - 1].High;
    LDown := ABarStore[I - 1].Low - ABarStore[I].Low;
    if (LUp > LDown) and (LUp > 0) then
    begin
      LDmPlus := LDmPlus + LUp;
    end;

    if (LDown > LUp) and (LDown > 0) then
    begin
      LDmMinus := LDmMinus + LDown;
    end;

    LTR := LTR + Max(ABarStore[I].High - ABarStore[I].Low,
              Max(Abs(ABarStore[I].High - ABarStore[I - 1].Close),
                  Abs(ABarStore[I].Low - ABarStore[I - 1].Close)));
    Result[I] := NaN;
  end;

  LATR := LTR;
  LADX := 0;
  var LDXSum := 0.0;  // 첫 ADX seed 용 DX 누적합 (Wilder: 첫 period 개 DX 의 평균)
  for var I := 0 to APeriod - 1 do
  begin
    Result[I] := NaN;
  end;

  for var I := APeriod + 1 to LCount - 1 do
  begin
    LUp := ABarStore[I].High - ABarStore[I - 1].High;
    LDown := ABarStore[I - 1].Low - ABarStore[I].Low;
    if not ((LUp > LDown) and (LUp > 0)) then
    begin
      LUp := 0;
    end;

    if not ((LDown > LUp) and (LDown > 0)) then
    begin
      LDown := 0;
    end;

    LTR := Max(ABarStore[I].High - ABarStore[I].Low,
            Max(Abs(ABarStore[I].High - ABarStore[I - 1].Close),
                Abs(ABarStore[I].Low - ABarStore[I - 1].Close)));

    LATR := LATR - LATR / APeriod + LTR;
    LDmPlus := LDmPlus - LDmPlus / APeriod + LUp;
    LDmMinus := LDmMinus - LDmMinus / APeriod + LDown;

    if LATR = 0 then
    begin
      LDIPlus := 0; LDIMinus := 0;
    end
    else
    begin
      LDIPlus := LDmPlus / LATR * 100;
      LDIMinus := LDmMinus / LATR * 100;
    end;

    if (LDIPlus + LDIMinus) = 0 then
      LDX := 0
    else
      LDX := Abs(LDIPlus - LDIMinus) / (LDIPlus + LDIMinus) * 100;

    if I < APeriod * 2 then
    begin
      // 첫 period 개 DX 누적 — 아직 ADX 미확정.
      LDXSum := LDXSum + LDX;
      Result[I] := NaN;
    end
    else
    if I = APeriod * 2 then
    begin
      LDXSum := LDXSum + LDX;
      LADX := LDXSum / APeriod;  // Wilder seed: 첫 period 개 DX 의 평균
      Result[I] := LADX;
    end
    else
    begin
      LADX := (LADX * (APeriod - 1) + LDX) / APeriod;
      Result[I] := LADX;
    end;
  end;
end;

class procedure TStockIndCalcTrend.DMI(ABarStore: TStockBars; APeriod: Integer;
  out APlusDI, AMinusDI: TStockDoubleArray);
var
  LTR, LDmPlus, LDmMinus, LUp, LDown, LATR: Double;
begin
  SetLength(APlusDI, ABarStore.Count);
  SetLength(AMinusDI, ABarStore.Count);
  // APeriod<=0 이면 이후 LATR/APeriod 등에서 0 나누기 → 전부 NaN 으로 채우고 종료.
  if APeriod <= 0 then
  begin
    for var I := 0 to ABarStore.Count - 1 do
    begin
      APlusDI[I] := NaN;
      AMinusDI[I] := NaN;
    end;

    Exit;
  end;

  if ABarStore.Count < APeriod + 1 then
  begin
    for var I := 0 to ABarStore.Count - 1 do
    begin APlusDI[I] := NaN; AMinusDI[I] := NaN; end;
    Exit;
  end;

  LTR := 0; LDmPlus := 0; LDmMinus := 0;
  for var I := 1 to APeriod do
  begin
    LUp := ABarStore[I].High - ABarStore[I - 1].High;
    LDown := ABarStore[I - 1].Low - ABarStore[I].Low;
    if (LUp > LDown) and (LUp > 0) then
    begin
      LDmPlus := LDmPlus + LUp;
    end;

    if (LDown > LUp) and (LDown > 0) then
    begin
      LDmMinus := LDmMinus + LDown;
    end;

    LTR := LTR + Max(ABarStore[I].High - ABarStore[I].Low,
      Max(Abs(ABarStore[I].High - ABarStore[I - 1].Close),
          Abs(ABarStore[I].Low - ABarStore[I - 1].Close)));
    APlusDI[I] := NaN; AMinusDI[I] := NaN;
  end;
  LATR := LTR;
  APlusDI[0] := NaN; AMinusDI[0] := NaN;
  for var I := APeriod + 1 to ABarStore.Count - 1 do
  begin
    LUp := ABarStore[I].High - ABarStore[I - 1].High;
    LDown := ABarStore[I - 1].Low - ABarStore[I].Low;
    if not ((LUp > LDown) and (LUp > 0)) then
    begin
      LUp := 0;
    end;

    if not ((LDown > LUp) and (LDown > 0)) then
    begin
      LDown := 0;
    end;

    LTR := Max(ABarStore[I].High - ABarStore[I].Low,
      Max(Abs(ABarStore[I].High - ABarStore[I - 1].Close),
          Abs(ABarStore[I].Low - ABarStore[I - 1].Close)));
    LATR := LATR - LATR / APeriod + LTR;
    LDmPlus := LDmPlus - LDmPlus / APeriod + LUp;
    LDmMinus := LDmMinus - LDmMinus / APeriod + LDown;
    if LATR = 0 then begin APlusDI[I] := 0; AMinusDI[I] := 0; end
    else begin APlusDI[I] := LDmPlus / LATR * 100; AMinusDI[I] := LDmMinus / LATR * 100; end;
  end;
end;

class function TStockIndCalcTrend.DMIOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var P, M: TStockDoubleArray;
begin
  DMI(ABarStore, APeriod, P, M);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(P[I]) or IsNaN(M[I]) then Result[I] := NaN
    else
    begin
      Result[I] := P[I] - M[I];
    end;

end;

class procedure TStockIndCalcTrend.Aroon(ABarStore: TStockBars; APeriod: Integer;
  out AUp, ADown: TStockDoubleArray);
var
  LCount: Integer;
  LIdxH, LIdxL: Integer;
  LValH, LValL: Double;
begin
  LCount := ABarStore.Count;
  SetLength(AUp, LCount);
  SetLength(ADown, LCount);
  // APeriod<=0 이면 (APeriod - (I - LIdx)) / APeriod 에서 0 나누기 → 전부 NaN 으로 채우고 종료.
  if APeriod <= 0 then
  begin
    for var I := 0 to LCount - 1 do
    begin
      AUp[I] := NaN;
      ADown[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod then
    begin
      AUp[I] := NaN; ADown[I] := NaN;
      Continue;
    end;
    LIdxH := I; LIdxL := I;
    LValH := ABarStore[I].High; LValL := ABarStore[I].Low;
    for var J := I - APeriod to I do
    begin
      if ABarStore[J].High >= LValH then begin LValH := ABarStore[J].High; LIdxH := J; end;
      if ABarStore[J].Low <= LValL then begin LValL := ABarStore[J].Low; LIdxL := J; end;
    end;
    AUp[I] := (APeriod - (I - LIdxH)) / APeriod * 100;
    ADown[I] := (APeriod - (I - LIdxL)) / APeriod * 100;
  end;
end;

class function TStockIndCalcTrend.AroonOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var Up, Dn: TStockDoubleArray;
begin
  Aroon(ABarStore, APeriod, Up, Dn);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(Up[I]) or IsNaN(Dn[I]) then Result[I] := NaN
    else
    begin
      Result[I] := Up[I] - Dn[I];
    end;

end;

class procedure TStockIndCalcTrend.Vortex(ABarStore: TStockBars; APeriod: Integer;
  out APlus, AMinus: TStockDoubleArray);
var
  LVMP, LVMM, LTR: TStockDoubleArray;
  LSumP, LSumM, LSumTR: Double;
begin
  SetLength(LVMP, ABarStore.Count);
  SetLength(LVMM, ABarStore.Count);
  SetLength(LTR, ABarStore.Count);
  SetLength(APlus, ABarStore.Count);
  SetLength(AMinus, ABarStore.Count);

  for var I := 1 to ABarStore.Count - 1 do
  begin
    var LCur := ABarStore.BarPtr[I];
    var LPrev := ABarStore.BarPtr[I - 1];
    LVMP[I] := Abs(LCur^.High - LPrev^.Low);
    LVMM[I] := Abs(LCur^.Low - LPrev^.High);
    LTR[I] := Max(LCur^.High - LCur^.Low,
      Max(Abs(LCur^.High - LPrev^.Close),
          Abs(LCur^.Low - LPrev^.Close)));
  end;

  // 사전계산 배열에 대해 윈도우 합을 슬라이딩으로 갱신 — O(N*period)->O(N).
  LSumP := 0;
  LSumM := 0;
  LSumTR := 0;
  for var I := 0 to ABarStore.Count - 1 do
  begin
    LSumP := LSumP + LVMP[I];
    LSumM := LSumM + LVMM[I];
    LSumTR := LSumTR + LTR[I];
    if I - APeriod >= 0 then
    begin
      LSumP := LSumP - LVMP[I - APeriod];
      LSumM := LSumM - LVMM[I - APeriod];
      LSumTR := LSumTR - LTR[I - APeriod];
    end;

    if I < APeriod then
    begin
      APlus[I] := NaN;
      AMinus[I] := NaN;
      Continue;
    end;

    if LSumTR = 0 then
    begin
      APlus[I] := NaN;
      AMinus[I] := NaN;
      Continue;
    end;

    APlus[I] := LSumP / LSumTR;
    AMinus[I] := LSumM / LSumTR;
  end;
end;

class function TStockIndCalcTrend.MassIndex(ABarStore: TStockBars;
  AEmaPeriod, ASumPeriod: Integer): TStockDoubleArray;
var
  LRange, LRatio: TStockDoubleArray;
  LE1, LE2: TStockMAResult;
  LSum: Double;
begin
  SetLength(LRange, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    var LB := ABarStore.BarPtr[I];
    LRange[I] := LB^.High - LB^.Low;
  end;
  LE1 := TStockMACalc.EMA(LRange, AEmaPeriod);
  LE2 := TStockMACalc.EMA(LE1, AEmaPeriod);
  SetLength(LRatio, ABarStore.Count);
  for var I := 0 to High(LRatio) do
    if IsNaN(LE1[I]) or IsNaN(LE2[I]) or (LE2[I] = 0) then LRatio[I] := NaN
    else
    begin
      LRatio[I] := LE1[I] / LE2[I];
    end;

  // 슬라이딩 합 — 진입/이탈봉의 NaN 은 합에서 제외(대칭)해 원본의 'NaN skip' 의미 보존. O(N*period)->O(N).
  SetLength(Result, ABarStore.Count);
  LSum := 0;
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if not IsNaN(LRatio[I]) then
      LSum := LSum + LRatio[I];
    if (I - ASumPeriod >= 0) and not IsNaN(LRatio[I - ASumPeriod]) then
      LSum := LSum - LRatio[I - ASumPeriod];

    if I < ASumPeriod - 1 then
      Result[I] := NaN
    else
      Result[I] := LSum;
  end;
end;

class function TStockIndCalcTrend.ChoppinessIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LATRSum, LRange: Double;
  LATR: TStockDoubleArray;
begin
  LATR := TStockIndCalcVolatility.ATR(ABarStore, 1);  // TR 사용
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  var LLogN := Log10(APeriod);  // APeriod=1 이면 0 → 분모 0.
  if (LLogN = 0) or (LCount = 0) then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  // High/Low 1회 추출 후 슬라이딩 최대/최소(deque) + ATR 롤링 합(NaN skip 대칭). O(N*period)->O(N).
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

  LATRSum := 0;
  for var I := 0 to LCount - 1 do
  begin
    if not IsNaN(LATR[I]) then
      LATRSum := LATRSum + LATR[I];
    if (I - APeriod >= 0) and not IsNaN(LATR[I - APeriod]) then
      LATRSum := LATRSum - LATR[I - APeriod];

    if I < APeriod then
    begin
      Result[I] := NaN;
      Continue;
    end;

    LRange := LMaxHigh[I] - LMinLow[I];
    if (LRange <= 0) or (LATRSum <= 0) then
      Result[I] := 50
    else
      Result[I] := 100 * Log10(LATRSum / LRange) / LLogN;
  end;
end;

class procedure TStockIndCalcTrend.Ichimoku(ABarStore: TStockBars;
  ATenkan, AKijun, ASenkouB: Integer;
  out ATenkanLine, AKijunLine, ASenkouA, ASenkouBLine, AChikou: TStockDoubleArray);

var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(ATenkanLine, LCount);
  SetLength(AKijunLine, LCount);
  SetLength(ASenkouA, LCount);
  SetLength(ASenkouBLine, LCount);
  SetLength(AChikou, LCount);

  // High/Low 1회 추출 후 기간별 슬라이딩 최대/최소(deque)로 PeriodHL 의 봉마다 O(period) 재스캔 제거.
  // (LMaxX[i]+LMinX[i])/2 = 윈도우 (HH+LL)/2. 윈도우 미완성 구간은 Rolling* 가 NaN 을 주어 전파됨.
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

  var LMaxT := TStockIndWindow.RollingMax(LHighs, ATenkan);
  var LMinT := TStockIndWindow.RollingMin(LLows, ATenkan);
  var LMaxK := TStockIndWindow.RollingMax(LHighs, AKijun);
  var LMinK := TStockIndWindow.RollingMin(LLows, AKijun);
  var LMaxB := TStockIndWindow.RollingMax(LHighs, ASenkouB);
  var LMinB := TStockIndWindow.RollingMin(LLows, ASenkouB);

  for var I := 0 to LCount - 1 do
  begin
    ATenkanLine[I] := (LMaxT[I] + LMinT[I]) / 2;
    AKijunLine[I] := (LMaxK[I] + LMinK[I]) / 2;

    if (I >= AKijun) and not IsNaN(ATenkanLine[I - AKijun]) and not IsNaN(AKijunLine[I - AKijun]) then
      ASenkouA[I] := (ATenkanLine[I - AKijun] + AKijunLine[I - AKijun]) / 2
    else
      ASenkouA[I] := NaN;

    if I >= AKijun then
      ASenkouBLine[I] := (LMaxB[I - AKijun] + LMinB[I - AKijun]) / 2
    else
      ASenkouBLine[I] := NaN;

    if I + AKijun < LCount then
      AChikou[I] := ABarStore.BarPtr[I + AKijun]^.Close
    else
      AChikou[I] := NaN;
  end;
end;

class procedure TStockIndCalcTrend.WilliamsAlligator(ABarStore: TStockBars;
  out AJaw, ATeeth, ALips: TStockDoubleArray);
var LMid: TStockDoubleArray;
begin
  SetLength(LMid, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    LMid[I] := (ABarStore[I].High + ABarStore[I].Low) / 2;
  AJaw := TStockMACalc.SMA(LMid, 13);
  ATeeth := TStockMACalc.SMA(LMid, 8);
  ALips := TStockMACalc.SMA(LMid, 5);
end;

class function TStockIndCalcTrend.Supertrend(ABarStore: TStockBars; APeriod: Integer;
  AMult: Double): TStockDoubleArray;
var
  LCount: Integer;
  LAtr: TStockDoubleArray;
  LHL2, LUpperBasic, LLowerBasic, LUpper, LLower: Double;
  LIsUp: Boolean;
  LBar: TStockBar;
  LPrevUpper, LPrevLower: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  LAtr := TStockIndCalcVolatility.ATR(ABarStore, APeriod);

  LIsUp := True;
  LPrevUpper := 0;
  LPrevLower := 0;

  for var I := 0 to LCount - 1 do
  begin
    if (I < APeriod) or IsNaN(LAtr[I]) then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LBar := ABarStore[I];
    LHL2 := (LBar.High + LBar.Low) / 2;
    LUpperBasic := LHL2 + AMult * LAtr[I];
    LLowerBasic := LHL2 - AMult * LAtr[I];

    if (I = APeriod) then
    begin
      LUpper := LUpperBasic;
      LLower := LLowerBasic;
    end
    else
    begin
      if (LUpperBasic < LPrevUpper) or (ABarStore[I - 1].Close > LPrevUpper) then
        LUpper := LUpperBasic
      else
        LUpper := LPrevUpper;

      if (LLowerBasic > LPrevLower) or (ABarStore[I - 1].Close < LPrevLower) then
        LLower := LLowerBasic
      else
        LLower := LPrevLower;
    end;

    if LIsUp then
    begin
      if LBar.Close < LLower then
      begin
        LIsUp := False;
      end;

    end
    else
    begin
      if LBar.Close > LUpper then
      begin
        LIsUp := True;
      end;

    end;

    if LIsUp then Result[I] := LLower
    else
    begin
      Result[I] := LUpper;
    end;

    LPrevUpper := LUpper;
    LPrevLower := LLower;
  end;
end;

class function TStockIndCalcTrend.ParabolicSAR(ABarStore: TStockBars;
  AAccel, AMaxAccel: Double): TStockDoubleArray;
var
  LCount: Integer;
  LIsUp: Boolean;
  LSAR, LEP, LAF: Double;
  LBar: TStockBar;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if LCount < 2 then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  LIsUp := ABarStore[1].Close >= ABarStore[0].Close;
  if LIsUp then
  begin
    LSAR := ABarStore[0].Low;
    LEP := ABarStore[1].High;
  end
  else
  begin
    LSAR := ABarStore[0].High;
    LEP := ABarStore[1].Low;
  end;
  LAF := AAccel;
  Result[0] := NaN;
  Result[1] := LSAR;

  for var I := 2 to LCount - 1 do
  begin
    LBar := ABarStore[I];
    LSAR := LSAR + LAF * (LEP - LSAR);

    if LIsUp then
    begin
      if I >= 2 then
      begin
        if LSAR > ABarStore[I - 1].Low then
        begin
          LSAR := ABarStore[I - 1].Low;
        end;

        if LSAR > ABarStore[I - 2].Low then
        begin
          LSAR := ABarStore[I - 2].Low;
        end;

      end;

      if LBar.Low < LSAR then
      begin
        LIsUp := False;
        LSAR := LEP;
        LEP := LBar.Low;
        LAF := AAccel;
      end
      else
      if LBar.High > LEP then
      begin
        LEP := LBar.High;
        LAF := Min(LAF + AAccel, AMaxAccel);
      end;
    end
    else
    begin
      if I >= 2 then
      begin
        if LSAR < ABarStore[I - 1].High then
        begin
          LSAR := ABarStore[I - 1].High;
        end;

        if LSAR < ABarStore[I - 2].High then
        begin
          LSAR := ABarStore[I - 2].High;
        end;

      end;

      if LBar.High > LSAR then
      begin
        LIsUp := True;
        LSAR := LEP;
        LEP := LBar.High;
        LAF := AAccel;
      end
      else
      if LBar.Low < LEP then
      begin
        LEP := LBar.Low;
        LAF := Min(LAF + AAccel, AMaxAccel);
      end;
    end;

    Result[I] := LSAR;
  end;
end;

class procedure TStockIndCalcTrend.ChandeKrollStop(ABarStore: TStockBars;
  APeriod: Integer; AMult: Double; AStopPeriod: Integer;
  out ALongStop, AShortStop: TStockDoubleArray);
var
  LCount: Integer;
  LATR: TStockDoubleArray;
  LHighStop, LLowStop: TStockDoubleArray;
begin
  LCount := ABarStore.Count;
  SetLength(ALongStop, LCount);
  SetLength(AShortStop, LCount);
  if (APeriod <= 0) or (AStopPeriod <= 0) or (LCount = 0) then
  begin
    ALongStop := StockNoValues(LCount);
    AShortStop := StockNoValues(LCount);
    Exit;
  end;

  LATR := TStockIndCalcVolatility.ATR(ABarStore, APeriod);
  SetLength(LHighStop, LCount);
  SetLength(LLowStop, LCount);

  // 1단계: HighStop = HH(period) - mult*ATR, LowStop = LL(period) + mult*ATR
  for var I := 0 to LCount - 1 do
  begin
    if (I < APeriod - 1) or IsNaN(LATR[I]) then
    begin
      LHighStop[I] := NaN; LLowStop[I] := NaN; Continue;
    end;
    var LHH: Double := -Infinity; var LLL: Double := Infinity;
    for var J := I - APeriod + 1 to I do
    begin
      if ABarStore[J].High > LHH then
      begin
        LHH := ABarStore[J].High;
      end;

      if ABarStore[J].Low  < LLL then
      begin
        LLL := ABarStore[J].Low;
      end;

    end;
    LHighStop[I] := LHH - AMult * LATR[I];
    LLowStop[I]  := LLL + AMult * LATR[I];
  end;

  // 2단계: LongStop = max(HighStop) over stopPeriod (long 보호선),
  //        ShortStop = min(LowStop) over stopPeriod (short 보호선).
  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod + AStopPeriod - 2 then
    begin
      ALongStop[I] := NaN; AShortStop[I] := NaN; Continue;
    end;
    var LMaxHS: Double := -Infinity; var LMinLS: Double := Infinity;
    for var J := I - AStopPeriod + 1 to I do
    begin
      if IsNaN(LHighStop[J]) or IsNaN(LLowStop[J]) then
      begin
        Continue;
      end;

      if LHighStop[J] > LMaxHS then
      begin
        LMaxHS := LHighStop[J];
      end;

      if LLowStop[J]  < LMinLS then
      begin
        LMinLS := LLowStop[J];
      end;

    end;
    if LMaxHS = -Infinity then ALongStop[I] := NaN
    else
    begin
      ALongStop[I] := LMaxHS;
    end;

    if LMinLS = Infinity then AShortStop[I] := NaN
    else
    begin
      AShortStop[I] := LMinLS;
    end;

  end;
end;

class function TStockIndCalcTrend.VHF(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LHC, LLC, LDen: Double;
begin
  LCount := Length(ACloses);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  for var I := 0 to LCount - 1 do
  begin
    if (I < APeriod) then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LHC := -Infinity; LLC := Infinity; LDen := 0;
    for var J := I - APeriod + 1 to I do
    begin
      if IsNaN(ACloses[J]) then begin LDen := 0; Break; end;
      if ACloses[J] > LHC then
      begin
        LHC := ACloses[J];
      end;

      if ACloses[J] < LLC then
      begin
        LLC := ACloses[J];
      end;

      if J > I - APeriod + 1 then
        LDen := LDen + Abs(ACloses[J] - ACloses[J - 1]);
    end;
    if (LDen > 0) and (LHC > LLC) then
      Result[I] := Abs(LHC - LLC) / LDen
    else
      Result[I] := NaN;
  end;
end;

class function TStockIndCalcTrend.ElderImpulse(ABarStore: TStockBars): TStockDoubleArray;
var
  LCloses: TStockDoubleArray;
  LEMA: TStockMAResult;
  LM, LS, LH: TStockDoubleArray;
begin
  LCloses := TStockIndCalcPrices.Closes(ABarStore);
  LEMA := TStockMACalc.EMA(LCloses, 13);
  MACD(LCloses, 12, 26, 9, LM, LS, LH);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    if (I = 0) or IsNaN(LEMA[I]) or IsNaN(LH[I]) then begin Result[I] := 0; Continue; end;
    var LEmaUp := LEMA[I] > LEMA[I - 1];
    var LMacdUp := LH[I] > LH[I - 1];
    if LEmaUp and LMacdUp then Result[I] := 1
    else if (not LEmaUp) and (not LMacdUp) then Result[I] := -1
    else
    begin
      Result[I] := 0;
    end;

  end;
end;

{$ENDREGION}

end.
