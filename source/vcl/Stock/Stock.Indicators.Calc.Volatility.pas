/// <summary>변동성 지표 — ATR / StdDev / BollingerBands.
///
/// Phase 3 god class 해체의 세 번째 단계.
/// TStockIndicatorCalc 의 동일 메서드는 위임 stub 으로 유지.
/// </summary>
unit Stock.Indicators.Calc.Volatility;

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

  /// <summary>
  ///   변동성 지표 계산 모음 — ATR, 표준편차, 볼린저 밴드 등.
  /// </summary>
  TStockIndCalcVolatility = class
  public
    /// <summary>
    ///   ATR — Average True Range (Wilder).
    /// </summary>
    class function ATR(ABarStore: TStockBars;
      APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   표준편차 시리즈.
    /// </summary>
    class function StdDev(const AValues: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Bollinger Bands — Mid(SMA) + StdDev × Multiplier.
    /// </summary>
    class procedure BollingerBands(const ACloses: TStockDoubleArray;
      APeriod: Integer; AStdDev: Double;
      out AUpper, AMid, ALower: TStockDoubleArray); static;
    /// <summary>
    ///   Historical Volatility — 로그수익률 StdDev × √252.
    /// </summary>
    class function HistoricalVolatility(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Chaikin Volatility — Range EMA의 ROC.
    /// </summary>
    class function ChaikinVolatility(ABarStore: TStockBars;
      APeriod, AROCPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Ulcer Index — Drawdown 깊이의 RMS.
    /// </summary>
    class function UlcerIndex(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   BB %B — Bollinger 밴드 내 위치.
    /// </summary>
    class function BollingerPctB(const ACloses: TStockDoubleArray;
      APeriod: Integer; AStdDev: Double): TStockDoubleArray; static;
    /// <summary>
    ///   BB Bandwidth — (Upper-Lower)/Mid × 100.
    /// </summary>
    class function BollingerBandwidth(const ACloses: TStockDoubleArray;
      APeriod: Integer; AStdDev: Double): TStockDoubleArray; static;
    /// <summary>
    ///   BBW Percentile — BBW 의 N봉 백분위.
    /// </summary>
    class function BBWidthPercentile(const ACloses: TStockDoubleArray;
      APeriod, AStdPeriod: Integer; AStdDev: Double): TStockDoubleArray; static;
    /// <summary>
    ///   Donchian Width — (Upper-Lower)/Mid × 100.
    /// </summary>
    class function DonchianWidth(ABarStore: TStockBars;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   NATR — Normalized ATR. ATR(N) / Close * 100.
    /// </summary>
    class function NATR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
  end;

implementation

{$REGION 'uses'}
uses
  Stock.Indicators.Calc.Window;   // RollingMax/RollingMin (DonchianWidth)
{$ENDREGION}

{$REGION 'TStockIndCalcVolatility'}
class function TStockIndCalcVolatility.ATR(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LTR, LPrevClose: Double;
  LATR, LSum: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (LCount < APeriod + 1) or (APeriod <= 0) then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;
  Result[0] := NaN;
  LSum := 0;
  for var I := 1 to APeriod do
  begin
    var LCur := ABarStore.BarPtr[I];
    LPrevClose := ABarStore.BarPtr[I - 1]^.Close;
    LTR := Max(LCur^.High - LCur^.Low,
            Max(Abs(LCur^.High - LPrevClose),
                Abs(LCur^.Low - LPrevClose)));
    LSum := LSum + LTR;
    Result[I] := NaN;
  end;
  LATR := LSum / APeriod;
  Result[APeriod] := LATR;
  for var I := APeriod + 1 to LCount - 1 do
  begin
    var LCur := ABarStore.BarPtr[I];
    LPrevClose := ABarStore.BarPtr[I - 1]^.Close;
    LTR := Max(LCur^.High - LCur^.Low,
            Max(Abs(LCur^.High - LPrevClose),
                Abs(LCur^.Low - LPrevClose)));
    LATR := (LATR * (APeriod - 1) + LTR) / APeriod;
    Result[I] := LATR;
  end;
end;

class function TStockIndCalcVolatility.StdDev(const AValues: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LSum, LMean, LVar: Double;
begin
  SetLength(Result, Length(AValues));
  // 0 이하 기간 가드 — LMean := LSum / APeriod 의 0으로 나누기 방지
  if (APeriod <= 0) or (Length(AValues) = 0) then
  begin
    for var I := 0 to High(AValues) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to High(AValues) do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LSum := 0;
    for var J := I - APeriod + 1 to I do
    begin
      LSum := LSum + AValues[J];
    end;

    LMean := LSum / APeriod;
    LVar := 0;
    for var J := I - APeriod + 1 to I do
      LVar := LVar + Sqr(AValues[J] - LMean);
    Result[I] := Sqrt(LVar / APeriod);
  end;
end;

class procedure TStockIndCalcVolatility.BollingerBands(
  const ACloses: TStockDoubleArray; APeriod: Integer; AStdDev: Double;
  out AUpper, AMid, ALower: TStockDoubleArray);
var
  LSD: TStockDoubleArray;
begin
  AMid := TStockMACalc.SMA(ACloses, APeriod);
  LSD := StdDev(ACloses, APeriod);
  SetLength(AUpper, Length(ACloses));
  SetLength(ALower, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(AMid[I]) or IsNaN(LSD[I]) then
    begin
      AUpper[I] := NaN;
      ALower[I] := NaN;
    end
    else
    begin
      AUpper[I] := AMid[I] + LSD[I] * AStdDev;
      ALower[I] := AMid[I] - LSD[I] * AStdDev;
    end;
  end;
end;

class function TStockIndCalcVolatility.HistoricalVolatility(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var LReturns, LStd: TStockDoubleArray;
begin
  SetLength(LReturns, Length(ACloses));
  if Length(LReturns) > 0 then
    LReturns[0] := NaN;  // 첫 봉은 수익률이 없음 — 합성 0 이 첫 StdDev 윈도우를 오염시키지 않도록 NaN(첫 유효 HV 가 한 칸 뒤로)
  for var I := 1 to High(ACloses) do
    if ACloses[I - 1] > 0 then LReturns[I] := Ln(ACloses[I] / ACloses[I - 1])
    else
    begin
      LReturns[I] := 0;
    end;

  LStd := StdDev(LReturns, APeriod);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(LStd) do
    if IsNaN(LStd[I]) then Result[I] := NaN
    else
    begin
      Result[I] := LStd[I] * Sqrt(252) * 100;
    end;

end;

class function TStockIndCalcVolatility.ChaikinVolatility(ABarStore: TStockBars;
  APeriod, AROCPeriod: Integer): TStockDoubleArray;
var LRange: TStockDoubleArray;
    LE: TStockMAResult;
begin
  SetLength(LRange, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    var LB := ABarStore.BarPtr[I];
    LRange[I] := LB^.High - LB^.Low;
  end;
  LE := TStockMACalc.EMA(LRange, APeriod);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    // AROCPeriod <= 0 가드 — 음수면 LE[I - AROCPeriod] 가 배열 경계를 넘는다
    if (AROCPeriod <= 0) or (I < AROCPeriod) or IsNaN(LE[I]) or IsNaN(LE[I - AROCPeriod]) or (LE[I - AROCPeriod] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LE[I] - LE[I - AROCPeriod]) / LE[I - AROCPeriod] * 100;
  end;
end;

class function TStockIndCalcVolatility.UlcerIndex(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LMaxClose, LDD: Double;
  LSumSq: Double;
begin
  SetLength(Result, Length(ACloses));
  // 0 이하 기간 가드 — Sqrt(LSumSq / APeriod) 의 0으로 나누기 방지
  if (APeriod <= 0) or (Length(ACloses) = 0) then
  begin
    for var I := 0 to High(ACloses) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to High(ACloses) do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;

    LSumSq := 0;
    LMaxClose := -1e308;   // 윈도우 시작부터의 running max — 내부 K 루프 대신 J 진행에 따라 누적
    for var J := I - APeriod + 1 to I do
    begin
      if ACloses[J] > LMaxClose then
        LMaxClose := ACloses[J];
      if LMaxClose > 0 then
      begin
        LDD := (ACloses[J] - LMaxClose) / LMaxClose * 100;
        LSumSq := LSumSq + LDD * LDD;
      end;
    end;
    Result[I] := Sqrt(LSumSq / APeriod);
  end;
end;

class function TStockIndCalcVolatility.BollingerPctB(const ACloses: TStockDoubleArray;
  APeriod: Integer; AStdDev: Double): TStockDoubleArray;
var U, M, L: TStockDoubleArray;
begin
  BollingerBands(ACloses, APeriod, AStdDev, U, M, L);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(U[I]) or IsNaN(L[I]) or (U[I] = L[I]) then Result[I] := NaN
    else
    begin
      Result[I] := (ACloses[I] - L[I]) / (U[I] - L[I]);
    end;

end;

class function TStockIndCalcVolatility.BollingerBandwidth(const ACloses: TStockDoubleArray;
  APeriod: Integer; AStdDev: Double): TStockDoubleArray;
var U, M, L: TStockDoubleArray;
begin
  BollingerBands(ACloses, APeriod, AStdDev, U, M, L);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(U[I]) or IsNaN(L[I]) or IsNaN(M[I]) or (M[I] = 0) then Result[I] := NaN
    else
    begin
      Result[I] := (U[I] - L[I]) / M[I] * 100;
    end;

end;

class function TStockIndCalcVolatility.BBWidthPercentile(const ACloses: TStockDoubleArray;
  APeriod, AStdPeriod: Integer; AStdDev: Double): TStockDoubleArray;
var
  LBBW: TStockDoubleArray;
  LCnt: Integer;
begin
  LBBW := BollingerBandwidth(ACloses, AStdPeriod, AStdDev);
  SetLength(Result, Length(ACloses));
  // 0 이하 기간 가드 — Result[I] := LCnt / APeriod * 100 의 0으로 나누기 방지
  if (APeriod <= 0) or (Length(ACloses) = 0) then
  begin
    for var I := 0 to High(ACloses) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to High(ACloses) do
  begin
    if (I < APeriod) or IsNaN(LBBW[I]) then
    begin
      Result[I] := NaN;
      Continue;
    end;

    LCnt := 0;
    for var J := I - APeriod + 1 to I do
      if (not IsNaN(LBBW[J])) and (LBBW[J] < LBBW[I]) then
      begin
        Inc(LCnt);
      end;

    Result[I] := LCnt / APeriod * 100;
  end;
end;

class function TStockIndCalcVolatility.DonchianWidth(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);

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
      Result[I] := NaN;
      Continue;
    end;

    var LH := LMaxHigh[I];
    var LL := LMinLow[I];
    if (LH + LL = 0) then
      Result[I] := NaN
    else
      Result[I] := (LH - LL) / ((LH + LL) / 2) * 100;
  end;
end;

class function TStockIndCalcVolatility.NATR(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LATR: TStockDoubleArray;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  LATR := ATR(ABarStore, APeriod);
  for var I := 0 to LCount - 1 do
  begin
    var LClose := ABarStore.BarPtr[I]^.Close;
    if IsNaN(LATR[I]) or (LClose = 0) then
      Result[I] := NaN
    else
      Result[I] := LATR[I] / LClose * 100;
  end;
end;

{$ENDREGION}

end.
