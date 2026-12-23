/// <summary>통계 헬퍼 — 분위수·요약통계. box/violin/histogram 등이 공용.</summary>
unit Charting.Stats;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>박스플롯 5수 요약.</summary>
  TChartBoxStats = record
    Min: Double;
    Q1: Double;
    Median: Double;
    Q3: Double;
    Max: Double;
  end;

/// <summary>AData 의 정렬 사본을 반환.</summary>
function CPSorted(const AData: TArray<Double>): TArray<Double>;
/// <summary>정렬된 배열에서 분위수(0..1) — 선형 보간(R-7, Excel PERCENTILE.INC). AP 가 NaN 이면 NaN.</summary>
function CPQuantileSorted(const ASorted: TArray<Double>; AP: Double): Double;
/// <summary>박스 5수 요약 계산. NaN(결측)·±Inf 는 제외하고, 남는 값이 없으면 전부 0.</summary>
function CPBoxStats(const AData: TArray<Double>): TChartBoxStats;
/// <summary>가우시안 KDE — AEval 각 지점의 밀도. 대역폭은 Silverman 경험식. NaN(결측)·±Inf 표본은 제외.</summary>
function CPKde(const AData, AEval: TArray<Double>): TArray<Double>;
/// <summary>인접 위치값의 최소 간격(도메인). ACount<0 이면 전체. 유효 간격이 없으면 1.0
/// (막대/캔들 폭 산출용 — Bar/Candlestick/OHLC/Waterfall/파이프라인 공용).</summary>
function CPMinAdjacentSpacing(const AArr: TArray<Double>; ACount: Integer = -1): Double;
/// <summary>평균과 표준편차(모표준편차, N 분모). NaN 은 제외. 데이터 없으면 μ=0/σ=0.</summary>
procedure CPMeanStd(const AData: TArray<Double>; out AMean, AStd: Double);
/// <summary>정규분포 확률밀도 N(μ,σ)의 AX 지점 값. σ≤0 이면 0.</summary>
function CPNormalPdf(AX, AMean, AStd: Double): Double;
/// <summary>최소제곱 선형회귀 y=ASlope·x+AIntercept. NaN 쌍 제외. 점<2 면 slope=0. R²=결정계수.</summary>
procedure CPLinearRegression(const AX, AY: TArray<Double>; out ASlope, AIntercept, ARSquared: Double);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Math;
{$ENDREGION}

function CPSorted(const AData: TArray<Double>): TArray<Double>;
begin
  Result := Copy(AData);
  TArray.Sort<Double>(Result);
end;

function CPQuantileSorted(const ASorted: TArray<Double>; AP: Double): Double;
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

function CPBoxStats(const AData: TArray<Double>): TChartBoxStats;
begin
  var LS := CPSorted(FiniteValues(AData));
  Result := Default(TChartBoxStats);
  if Length(LS) = 0 then
  begin
    Exit;
  end;

  Result.Min := LS[0];
  Result.Max := LS[High(LS)];
  Result.Q1 := CPQuantileSorted(LS, 0.25);
  Result.Median := CPQuantileSorted(LS, 0.5);
  Result.Q3 := CPQuantileSorted(LS, 0.75);
end;

function CPKde(const AData, AEval: TArray<Double>): TArray<Double>;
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

function CPMinAdjacentSpacing(const AArr: TArray<Double>; ACount: Integer): Double;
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

procedure CPMeanStd(const AData: TArray<Double>; out AMean, AStd: Double);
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

function CPNormalPdf(AX, AMean, AStd: Double): Double;
begin
  if AStd <= 0 then
  begin
    Exit(0);
  end;

  var LU := (AX - AMean) / AStd;
  Result := Exp(-0.5 * LU * LU) / (AStd * Sqrt(2 * Pi));
end;

procedure CPLinearRegression(const AX, AY: TArray<Double>; out ASlope, AIntercept, ARSquared: Double);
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