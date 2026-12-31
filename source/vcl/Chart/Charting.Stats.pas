/// <summary>Statistics helpers: quantiles and summary statistics. Shared by box, violin, histogram and so
/// on.</summary>
unit Charting.Stats;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Five-number summary of a box plot.</summary>
  TChartBoxStats = record
    Min: Double;
    Q1: Double;
    Median: Double;
    Q3: Double;
    Max: Double;
  end;

/// <summary>Returns a sorted copy of AData.</summary>
function SortedCopy(const AData: TArray<Double>): TArray<Double>;
/// <summary>Quantile (0..1) from a sorted array: linear interpolation (R-7, Excel PERCENTILE.INC). NaN if AP is
/// NaN.</summary>
function QuantileSorted(const ASorted: TArray<Double>; AP: Double): Double;
/// <summary>Computes the five-number summary of a box. NaN (missing) and ±Inf are excluded, and all are 0 if no
/// value remains.</summary>
function BoxStats(const AData: TArray<Double>): TChartBoxStats;
/// <summary>Gaussian KDE: the density at each point of AEval. The bandwidth is Silverman's rule of thumb. NaN
/// (missing) and ±Inf samples are excluded.</summary>
function Kde(const AData, AEval: TArray<Double>): TArray<Double>;
/// <summary>Minimum spacing (domain) of adjacent position values. All of them if ACount<0. 1.0 if there is no valid
/// spacing (for computing bar/candle width: shared by Bar/Candlestick/OHLC/Waterfall/pipeline).</summary>
function MinAdjacentSpacing(const AArr: TArray<Double>; ACount: Integer = -1): Double;
/// <summary>Mean and standard deviation (population standard deviation, N denominator). NaN excluded. μ=0/σ=0 if
/// there is no data.</summary>
procedure MeanStd(const AData: TArray<Double>; out AMean, AStd: Double);
/// <summary>Value at AX of the normal probability density N(μ,σ). 0 if σ≤0.</summary>
function NormalPdf(AX, AMean, AStd: Double): Double;
/// <summary>Least squares linear regression y=ASlope·x+AIntercept. NaN pairs excluded. slope=0 if fewer than 2
/// points. R² = coefficient of determination.</summary>
procedure LinearRegression(const AX, AY: TArray<Double>; out ASlope, AIntercept, ARSquared: Double);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Math;
{$ENDREGION}

function SortedCopy(const AData: TArray<Double>): TArray<Double>;
begin
  Result := Copy(AData);
  TArray.Sort<Double>(Result);
end;

function QuantileSorted(const ASorted: TArray<Double>; AP: Double): Double;
begin
  var LN := Length(ASorted);
  if LN = 0 then
  begin
    Exit(0);
  end;

  if LN = 1 then
  begin
    Exit(ASorted[0]);
  end;

  if IsNan(AP) then
  begin
    Exit(NaN);   // Floor(NaN) 은 엉뚱한 인덱스(부동소수 예외를 켠 호스트에서는 EInvalidOp)
  end;

  var LH := (LN - 1) * EnsureRange(AP, 0, 1);
  var LLo := Floor(LH);
  var LHi := Ceil(LH);
  Result := ASorted[LLo] + (LH - LLo) * (ASorted[LHi] - ASorted[LLo]);
end;

// NaN·±Inf 를 뺀 사본. NaN 이 섞인 채 정렬하면 어느 값과도 「같다」로 비교돼 순서가 깨지고
// 최솟값·분위수가 NaN 이 되어 상자·바이올린이 통째로 사라진다. ±Inf 는 보간·평균에서
// Inf - Inf = NaN 을 만든다.
function FiniteValues(const AData: TArray<Double>): TArray<Double>;
begin
  SetLength(Result, Length(AData));
  var LN := 0;
  for var LV in AData do
  begin
    if not (IsNan(LV) or IsInfinite(LV)) then
    begin
      Result[LN] := LV;
      Inc(LN);
    end;
  end;

  SetLength(Result, LN);
end;

function BoxStats(const AData: TArray<Double>): TChartBoxStats;
begin
  var LS := SortedCopy(FiniteValues(AData));
  Result := Default(TChartBoxStats);
  if Length(LS) = 0 then
  begin
    Exit;
  end;

  Result.Min := LS[0];
  Result.Max := LS[High(LS)];
  Result.Q1 := QuantileSorted(LS, 0.25);
  Result.Median := QuantileSorted(LS, 0.5);
  Result.Q3 := QuantileSorted(LS, 0.75);
end;

function Kde(const AData, AEval: TArray<Double>): TArray<Double>;
begin
  Result := nil;
  var LData := FiniteValues(AData);
  var LN := Length(LData);
  if (LN = 0) or (Length(AEval) = 0) then
  begin
    Exit;
  end;

  // 표준편차
  var LMean: Double := 0;
  for var LV in LData do
  begin
    LMean := LMean + LV;
  end;

  LMean := LMean / LN;

  var LVar: Double := 0;
  for var LV in LData do
  begin
    LVar := LVar + Sqr(LV - LMean);
  end;

  var LStd := Sqrt(LVar / Max(1, LN));

  // Silverman 대역폭 (0 방어)
  var LH := 1.06 * LStd * Power(LN, -0.2);
  if LH <= 0 then
  begin
    LH := 1;
  end;

  var LInv := 1 / (LN * LH * Sqrt(2 * Pi));
  SetLength(Result, Length(AEval));
  for var I := 0 to High(AEval) do
  begin
    var LSum: Double := 0;
    for var LV in LData do
    begin
      var LU := (AEval[I] - LV) / LH;
      LSum := LSum + Exp(-0.5 * LU * LU);
    end;

    Result[I] := LSum * LInv;
  end;
end;

function MinAdjacentSpacing(const AArr: TArray<Double>; ACount: Integer): Double;
begin
  var LN := ACount;
  if (LN < 0) or (LN > Length(AArr)) then
  begin
    LN := Length(AArr);
  end;

  Result := Infinity;
  for var I := 1 to LN - 1 do
  begin
    var LDelta := Abs(AArr[I] - AArr[I - 1]);
    if (LDelta > 0) and (LDelta < Result) then
    begin
      Result := LDelta;
    end;
  end;

  if IsInfinite(Result) then
  begin
    Result := 1.0;
  end;
end;

procedure MeanStd(const AData: TArray<Double>; out AMean, AStd: Double);
begin
  AMean := 0;
  AStd := 0;
  var LN := 0;
  for var LV in AData do
  begin
    if not IsNan(LV) then
    begin
      AMean := AMean + LV;
      Inc(LN);
    end;
  end;

  if LN = 0 then
  begin
    Exit;
  end;

  AMean := AMean / LN;

  var LVar: Double := 0;
  for var LV in AData do
  begin
    if not IsNan(LV) then
    begin
      LVar := LVar + Sqr(LV - AMean);
    end;
  end;

  AStd := Sqrt(LVar / LN);
end;

function NormalPdf(AX, AMean, AStd: Double): Double;
begin
  if AStd <= 0 then
  begin
    Exit(0);
  end;

  var LU := (AX - AMean) / AStd;
  Result := Exp(-0.5 * LU * LU) / (AStd * Sqrt(2 * Pi));
end;

procedure LinearRegression(const AX, AY: TArray<Double>; out ASlope, AIntercept, ARSquared: Double);
begin
  ASlope := 0;
  AIntercept := 0;
  ARSquared := 0;

  var LN := 0;
  var LSumX: Double := 0;
  var LSumY: Double := 0;
  var LCount := Min(Length(AX), Length(AY));
  for var I := 0 to LCount - 1 do
  begin
    if (not IsNan(AX[I])) and (not IsNan(AY[I])) then
    begin
      LSumX := LSumX + AX[I];
      LSumY := LSumY + AY[I];
      Inc(LN);
    end;
  end;

  if LN < 2 then
  begin
    if LN = 1 then
    begin
      AIntercept := LSumY;
    end;

    Exit;
  end;

  var LMeanX := LSumX / LN;
  var LMeanY := LSumY / LN;

  var LSxx: Double := 0;
  var LSxy: Double := 0;
  var LSyy: Double := 0;
  for var I := 0 to LCount - 1 do
  begin
    if (not IsNan(AX[I])) and (not IsNan(AY[I])) then
    begin
      var LDx := AX[I] - LMeanX;
      var LDy := AY[I] - LMeanY;
      LSxx := LSxx + LDx * LDx;
      LSxy := LSxy + LDx * LDy;
      LSyy := LSyy + LDy * LDy;
    end;
  end;

  if LSxx = 0 then
  begin
    AIntercept := LMeanY;
    Exit;
  end;

  ASlope := LSxy / LSxx;
  AIntercept := LMeanY - ASlope * LMeanX;
  if LSyy > 0 then
  begin
    ARSquared := (LSxy * LSxy) / (LSxx * LSyy);
  end;
end;

end.