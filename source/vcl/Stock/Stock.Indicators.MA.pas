/// <summary>
///   이동평균 자체 구현. SMA / EMA / WMA / DEMA / TEMA.
///   추후 TA.Lib 어댑터로 교체 가능 — 인터페이스만 동일하게 유지.
/// </summary>
unit Stock.Indicators.MA;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Math,
  Vcl.Graphics,
  Stock.Types,
  Stock.Bars;
{$ENDREGION}

type
  /// <summary>라인 설정과 Calc에서 선택하는 이동평균 방식. SMA, EMA, WMA, DEMA, TEMA.</summary>
  TStockMAMethod = (smaSMA, smaEMA, smaWMA, smaDEMA, smaTEMA);

  /// <summary>
  ///   이동평균 결과 시리즈. Length = ABars 수, 미정 구간은 NaN.
  /// </summary>
  TStockMAResult = TArray<Double>;

  /// <summary>
  ///   이동평균 설정 한 라인.
  /// </summary>
  TStockMASetting = record
    Period: Integer;
    Method: TStockMAMethod;
    Color: TColor;
    Width: Single;
    Visible: Boolean;
    /// <summary>
    ///   라인 스타일 (실선/파선/점선). 기본 psSolid.
    /// </summary>
    LineStyle: TPenStyle;
    /// <summary>
    ///   팔레트 인덱스 (TStockMAPalette). -1 = 커스텀 (Color 필드 사용).
    ///   0 이상이면 그리기 시점에 현재 테마 팔레트에서 색 조회 — 테마 토글 시 자동 갱신.
    ///   MASettingsDlg 에서 사용자가 색 변경 시 -1 로 마킹되어 커스텀 색 보존.
    /// </summary>
    PaletteIndex: Integer;
    /// <summary>지정한 색을 직접 사용하는 표시 상태의 실선 설정을 생성.</summary>
    class function Make(APeriod: Integer; AMethod: TStockMAMethod; AColor: TColor;
      AWidth: Single = 1.5): TStockMASetting; static;
    /// <summary>
    ///   팔레트 인덱스 기반 생성. Color 는 다크 팔레트 폴백값으로 기록.
    /// </summary>
    class function MakeIndexed(APeriod: Integer; AMethod: TStockMAMethod;
      APaletteIndex: Integer; AWidth: Single = 1.5): TStockMASetting; static;
  end;

  TStockMASettings = TArray<TStockMASetting>;

  /// <summary>가격 시리즈나 봉 데이터에서 이동평균 시리즈를 계산하는 클래스.</summary>
  TStockMACalc = class
  public
    /// <summary>
    ///   가격 시리즈에서 SMA를 계산합니다.
    /// </summary>
    class function SMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>처음 APeriod개의 유효 가격을 단순평균한 뒤, NaN을 건너뛰며 2/(APeriod+1)로 지수평활.</summary>
    class function EMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>최근 APeriod개 가격에 오래된 값부터 1씩 증가하는 가중치를 적용. 구간에 NaN이 있으면 결과도 NaN.</summary>
    class function WMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>가격의 EMA와 그 EMA를 다시 평활한 값을 2*EMA1 - EMA2로 결합.</summary>
    class function DEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>가격에 EMA를 세 단계로 적용하고 각 단계의 값을 3*EMA1 - 3*EMA2 + EMA3으로 결합.</summary>
    class function TEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   ZLEMA — Zero-Lag EMA. lag = (N-1)/2, ema(2*p[t] - p[t-lag]).
    /// </summary>
    class function ZLEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   ALMA — Arnaud Legoux MA. Gaussian-weighted (offset=0.85, sigma=6).
    /// </summary>
    class function ALMA(const APrices: TArray<Double>; APeriod: Integer;
      AOffset: Double = 0.85; ASigma: Double = 6.0): TStockMAResult; static;
    /// <summary>
    ///   T3 — Tillson T3. 6단계 EMA 결합. AV = volume factor (0..1, 보통 0.7).
    /// </summary>
    class function T3(const APrices: TArray<Double>; APeriod: Integer;
      AV: Double = 0.7): TStockMAResult; static;
    /// <summary>
    ///   VIDYA — Variable Index Dynamic Average. CMO 기반 가변 alpha EMA.
    /// </summary>
    class function VIDYA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   FRAMA — Fractal Adaptive MA. Fractal dimension 기반 가변 alpha.
    /// </summary>
    class function FRAMA(ABarStore: TStockBars; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   TRIMA — Triangular MA. SMA(SMA(input, N1), N2). 이중 SMA 로 가중치 삼각형.
    /// </summary>
    class function TRIMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   SWMA — Sine Weighted MA. sin((i+1)*π/(N+1)) 가중치.
    /// </summary>
    class function SWMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   SMMA — Smoothed MA (Wilder's RMA). SMMA[i] = (SMMA[i-1]*(N-1) + p[i]) / N.
    /// </summary>
    class function SMMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult; static;
    /// <summary>
    ///   MAMA + FAMA — Mesa Adaptive MA (Ehlers). Hilbert Transform 기반 적응형.
    ///   입력은 (H+L)/2 권장. AFastLimit=0.5, ASlowLimit=0.05 표준.
    /// </summary>
    class procedure MAMA(ABarStore: TStockBars;
      AFastLimit, ASlowLimit: Double;
      out AMama, AFama: TStockMAResult); static;
    /// <summary>선택한 방식과 기간으로 가격 시리즈의 이동평균을 계산한다.</summary>
    /// <remarks>주의: 기간이 0 이하이면 입력 길이만큼 0으로 채운 결과를 반환한다.</remarks>
    class function Calc(AMethod: TStockMAMethod; const APrices: TArray<Double>;
      APeriod: Integer): TStockMAResult; static;

    /// <summary>
    ///   BarStore에서 종가 배열 추출.
    /// </summary>
    class function ClosesOf(const ABars: TStockBarArray): TArray<Double>; static;
  end;

implementation

{ TStockMASetting }

{$REGION 'TStockMASetting'}
class function TStockMASetting.Make(APeriod: Integer; AMethod: TStockMAMethod; AColor: TColor;
  AWidth: Single): TStockMASetting;
begin
  Result.Period := APeriod;
  Result.Method := AMethod;
  Result.Color := AColor;
  Result.Width := AWidth;
  Result.Visible := True;
  Result.LineStyle := psSolid;
  Result.PaletteIndex := -1;   // 커스텀 색 모드 — 그리기 시 Color 직접 사용
end;

class function TStockMASetting.MakeIndexed(APeriod: Integer; AMethod: TStockMAMethod;
  APaletteIndex: Integer; AWidth: Single): TStockMASetting;
var
  LDarkPalette: TStockMAPalette;
begin
  Result.Period := APeriod;
  Result.Method := AMethod;
  Result.Width := AWidth;
  Result.Visible := True;
  Result.LineStyle := psSolid;
  Result.PaletteIndex := APaletteIndex;
  // Color 는 폴백값 — 팔레트 미설정 컨텍스트에서 사용. 다크 팔레트 색을 기록.
  LDarkPalette := TStockMAPalette.Dark;
  Result.Color := LDarkPalette.ColorAt(APaletteIndex);
end;

{ TStockMACalc }

{$ENDREGION}

{$REGION 'TStockMACalc'}
class function TStockMACalc.ClosesOf(const ABars: TStockBarArray): TArray<Double>;
begin
  SetLength(Result, Length(ABars));
  for var I := 0 to High(ABars) do
    Result[I] := ABars[I].Close;
end;

class function TStockMACalc.SMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LSum: Double;
  LCount, LStart, LCollected: Integer;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // Leading NaN 스킵 — 다단계 SMA/EMA 체인에서 NaN 영구 전파 방지.
  LStart := 0;
  while (LStart < LCount) and IsNaN(APrices[LStart]) do
  begin
    Result[LStart] := NaN;
    Inc(LStart);
  end;

  LSum := 0;
  LCollected := 0;
  for var I := LStart to LCount - 1 do
  begin
    if IsNaN(APrices[I]) then
    begin
      // 중간 NaN 갭 — 슬라이딩 윈도우 재시드. APrices[I-APeriod] 로 빼는 값이
      // NaN(합에 더해진 적 없음)이면 LSum 이 NaN 으로 오염되므로 윈도우를 끊는다.
      Result[I] := NaN;
      LSum := 0;
      LCollected := 0;
      Continue;
    end;
    LSum := LSum + APrices[I];
    Inc(LCollected);
    if LCollected > APeriod then
    begin
      LSum := LSum - APrices[I - APeriod];
      Dec(LCollected);
    end;
    if LCollected >= APeriod then
      Result[I] := LSum / APeriod
    else
      Result[I] := NaN;
  end;
end;

class function TStockMACalc.EMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount, LStart, LCollected: Integer;
  LK, LSum: Double;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  LK := 2.0 / (APeriod + 1);

  // Leading NaN 스킵 — 다단계 EMA (예: SMI) 에서 첫 EMA의 NaN 이 두 번째 seed 에 들어가 영구 전파되는 버그 방지.
  LStart := 0;
  while (LStart < LCount) and IsNaN(APrices[LStart]) do
  begin
    Result[LStart] := NaN;
    Inc(LStart);
  end;

  // seed: 첫 비-NaN 시점부터 APeriod개의 SMA
  LSum := 0;
  LCollected := 0;
  var LPrevEma := NaN;  // 직전 '유효' EMA — 중간 NaN 을 건너뛰어도 NaN 이 전파되지 않도록 별도 보존
  for var I := LStart to LCount - 1 do
  begin
    if IsNaN(APrices[I]) then
    begin
      // 중간 NaN — 결과만 NaN. LPrevEma 는 그대로 유지한다.
      // (Result[I-1] 을 직접 읽으면 직전 NaN 이 이후 tail 전체로 영구 전파됨)
      Result[I] := NaN;
      Continue;
    end;
    if LCollected < APeriod - 1 then
    begin
      LSum := LSum + APrices[I];
      Inc(LCollected);
      Result[I] := NaN;
    end
    else
    if LCollected = APeriod - 1 then
    begin
      LSum := LSum + APrices[I];
      Inc(LCollected);
      LPrevEma := LSum / APeriod;
      Result[I] := LPrevEma;
    end
    else
    begin
      if IsNaN(LPrevEma) then
        LPrevEma := APrices[I]
      else
        LPrevEma := APrices[I] * LK + LPrevEma * (1 - LK);

      Result[I] := LPrevEma;
    end;
  end;
end;

class function TStockMACalc.WMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount: Integer;
  LWeightSum, LWeighted, LSimple: Double;
  LNaNCount: Integer;

  // 윈도우 내 NaN 은 0 으로 취급(슬라이딩 합 일관성 유지)하되, 개수를 따로 세어
  // 윈도우에 NaN 이 하나라도 있으면 결과를 NaN 으로 — 원본의 'leading-NaN 전파 방지' 보존.
  function Val(K: Integer): Double;
  begin
    Result := APrices[K];
    if IsNaN(Result) then
      Result := 0;
  end;

begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;
  if LCount < APeriod then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  LWeightSum := APeriod * (APeriod + 1) / 2;

  for var I := 0 to APeriod - 2 do
    Result[I] := NaN;

  // 첫 완전 윈도우 [0..APeriod-1] 시드 (index k 의 가중치 = k+1).
  LWeighted := 0;
  LSimple := 0;
  LNaNCount := 0;
  for var K := 0 to APeriod - 1 do
  begin
    LWeighted := LWeighted + (K + 1) * Val(K);
    LSimple := LSimple + Val(K);
    if IsNaN(APrices[K]) then
      Inc(LNaNCount);
  end;

  // 슬라이딩: WeightedNew = WeightedOld + APeriod*v[I] - SimpleOld; SimpleNew = SimpleOld + v[I] - v[I-APeriod].
  // O(N*period)->O(N). 동작(가중평균값·NaN 처리) 보존.
  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
    begin
      LWeighted := LWeighted + APeriod * Val(I) - LSimple;
      LSimple := LSimple + Val(I) - Val(I - APeriod);
      if IsNaN(APrices[I]) then
        Inc(LNaNCount);
      if IsNaN(APrices[I - APeriod]) then
        Dec(LNaNCount);
    end;

    if LNaNCount > 0 then
      Result[I] := NaN
    else
      Result[I] := LWeighted / LWeightSum;
  end;
end;

class function TStockMACalc.DEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LEma1, LEma2: TStockMAResult;
begin
  LEma1 := EMA(APrices, APeriod);
  LEma2 := EMA(LEma1, APeriod);
  SetLength(Result, Length(APrices));
  for var I := 0 to High(Result) do
    if IsNaN(LEma1[I]) or IsNaN(LEma2[I]) then
      Result[I] := NaN
    else
      Result[I] := 2 * LEma1[I] - LEma2[I];
end;

class function TStockMACalc.TEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LEma1, LEma2, LEma3: TStockMAResult;
begin
  LEma1 := EMA(APrices, APeriod);
  LEma2 := EMA(LEma1, APeriod);
  LEma3 := EMA(LEma2, APeriod);
  SetLength(Result, Length(APrices));
  for var I := 0 to High(Result) do
    if IsNaN(LEma1[I]) or IsNaN(LEma2[I]) or IsNaN(LEma3[I]) then
      Result[I] := NaN
    else
      Result[I] := 3 * LEma1[I] - 3 * LEma2[I] + LEma3[I];
end;

class function TStockMACalc.ZLEMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount, LLag: Integer;
  LBuf: TArray<Double>;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 1) or (LCount = 0) then
  begin
    if LCount > 0 then
    begin
      for var I := 0 to LCount - 1 do Result[I] := NaN;
    end;

    Exit;
  end;
  LLag := (APeriod - 1) div 2;
  SetLength(LBuf, LCount);
  for var I := 0 to LCount - 1 do
  begin
    if (I < LLag) or IsNaN(APrices[I]) or IsNaN(APrices[I - LLag]) then
      LBuf[I] := NaN
    else
      LBuf[I] := 2 * APrices[I] - APrices[I - LLag];
  end;
  Result := EMA(LBuf, APeriod);
end;

class function TStockMACalc.ALMA(const APrices: TArray<Double>; APeriod: Integer;
  AOffset, ASigma: Double): TStockMAResult;
var
  LCount: Integer;
  LWeights: TArray<Double>;
  LM, LS, LWSum, LNum: Double;
  LHasNaN: Boolean;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // 가중치 미리 계산. m = offset*(N-1), s = N/sigma.
  LM := AOffset * (APeriod - 1);
  LS := APeriod / ASigma;
  SetLength(LWeights, APeriod);
  LWSum := 0;
  for var I := 0 to APeriod - 1 do
  begin
    LWeights[I] := Exp(-Sqr(I - LM) / (2 * Sqr(LS)));
    LWSum := LWSum + LWeights[I];
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LNum := 0;
    LHasNaN := False;
    for var J := 0 to APeriod - 1 do
    begin
      // J=0 은 가장 오래된 봉 (I-N+1), J=N-1 은 현재 봉 (I).
      var LIdx := I - (APeriod - 1) + J;
      if IsNaN(APrices[LIdx]) then
      begin
        LHasNaN := True;
        Break;
      end;
      LNum := LNum + APrices[LIdx] * LWeights[J];
    end;
    if LHasNaN then Result[I] := NaN
    else
    begin
      Result[I] := LNum / LWSum;
    end;

  end;
end;

class function TStockMACalc.T3(const APrices: TArray<Double>; APeriod: Integer;
  AV: Double): TStockMAResult;
var
  E1, E2, E3, E4, E5, E6: TStockMAResult;
  LC1, LC2, LC3, LC4: Double;
begin
  E1 := EMA(APrices, APeriod);
  E2 := EMA(E1, APeriod);
  E3 := EMA(E2, APeriod);
  E4 := EMA(E3, APeriod);
  E5 := EMA(E4, APeriod);
  E6 := EMA(E5, APeriod);
  LC1 := -AV * AV * AV;
  LC2 := 3 * AV * AV + 3 * AV * AV * AV;
  LC3 := -6 * AV * AV - 3 * AV - 3 * AV * AV * AV;
  LC4 := 1 + 3 * AV + AV * AV * AV + 3 * AV * AV;
  SetLength(Result, Length(APrices));
  for var I := 0 to High(Result) do
    if IsNaN(E3[I]) or IsNaN(E4[I]) or IsNaN(E5[I]) or IsNaN(E6[I]) then
      Result[I] := NaN
    else
      Result[I] := LC1 * E6[I] + LC2 * E5[I] + LC3 * E4[I] + LC4 * E3[I];
end;

class function TStockMACalc.VIDYA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount, LSeed: Integer;
  LAlpha, LSum: Double;
  LUp, LDn: Double;
  LStart: Integer;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 1) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // 첫 APeriod 까지 NaN, seed = SMA(APeriod).
  LSeed := APeriod;
  LStart := 0;
  while (LStart < LCount) and IsNaN(APrices[LStart]) do
  begin
    Result[LStart] := NaN;
    Inc(LStart);
  end;

  // SMA seed
  if LStart + LSeed > LCount then
  begin
    for var I := LStart to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;
  LSum := 0;
  for var I := LStart to LStart + LSeed - 1 do
  begin
    Result[I] := NaN;
    LSum := LSum + APrices[I];
  end;
  Result[LStart + LSeed - 1] := LSum / LSeed;

  for var I := LStart + LSeed to LCount - 1 do
  begin
    if IsNaN(APrices[I]) then
    begin
      Result[I] := Result[I - 1];
      Continue;
    end;
    // CMO over APeriod: sum(up) - sum(dn) / sum(up)+sum(dn)
    LUp := 0; LDn := 0;
    for var J := I - APeriod + 1 to I do
    begin
      if J <= 0 then
      begin
        Continue;
      end;

      var LDiff := APrices[J] - APrices[J - 1];
      if LDiff > 0 then LUp := LUp + LDiff
      else
      begin
        LDn := LDn - LDiff;
      end;

    end;
    var LCMO: Double := 0;
    if (LUp + LDn) > 0 then
    begin
      LCMO := Abs(LUp - LDn) / (LUp + LDn);
    end;

    LAlpha := (2.0 / (APeriod + 1)) * LCMO;
    Result[I] := LAlpha * APrices[I] + (1 - LAlpha) * Result[I - 1];
  end;
end;

class function TStockMACalc.FRAMA(ABarStore: TStockBars; APeriod: Integer): TStockMAResult;
var
  LCount, LHalf: Integer;
  LHighs, LLows, LCloses: TArray<Double>;
  LH1, LL1, LH2, LL2, LH, LL: Double;
  LN1, LN2, LN3, LD, LAlpha: Double;
  LPrev: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod < 4) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // 짝수로 강제 (fractal split 위해).
  if Odd(APeriod) then
  begin
    Inc(APeriod);
  end;

  LHalf := APeriod div 2;

  // 핫 루프 진입 전 H/L/C 1회 추출 — 레코드 값 복사 회피.
  SetLength(LHighs, LCount);
  SetLength(LLows, LCount);
  SetLength(LCloses, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LBar := ABarStore.BarPtr[I];
    LHighs[I] := LBar^.High;
    LLows[I] := LBar^.Low;
    LCloses[I] := LBar^.Close;
  end;

  LPrev := NaN;
  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    // 첫 half: I-N+1 .. I-half
    LH1 := -Infinity; LL1 := Infinity;
    for var J := I - APeriod + 1 to I - LHalf do
    begin
      if LHighs[J] > LH1 then
      begin
        LH1 := LHighs[J];
      end;

      if LLows[J]  < LL1 then
      begin
        LL1 := LLows[J];
      end;

    end;
    // 둘째 half: I-half+1 .. I
    LH2 := -Infinity; LL2 := Infinity;
    for var J := I - LHalf + 1 to I do
    begin
      if LHighs[J] > LH2 then
      begin
        LH2 := LHighs[J];
      end;

      if LLows[J]  < LL2 then
      begin
        LL2 := LLows[J];
      end;

    end;
    // 전체: I-N+1 .. I
    LH := Max(LH1, LH2); LL := Min(LL1, LL2);

    LN1 := (LH1 - LL1) / LHalf;
    LN2 := (LH2 - LL2) / LHalf;
    LN3 := (LH  - LL ) / APeriod;
    if (LN1 + LN2 > 0) and (LN3 > 0) then
      LD := (Ln(LN1 + LN2) - Ln(LN3)) / Ln(2)
    else
      LD := 1;
    if LD < 1 then
    begin
      LD := 1;
    end;

    if LD > 2 then
    begin
      LD := 2;
    end;

    LAlpha := Exp(-4.6 * (LD - 1));
    if LAlpha < 0.01 then
    begin
      LAlpha := 0.01;
    end;

    if LAlpha > 1    then
    begin
      LAlpha := 1;
    end;

    if IsNaN(LPrev) then
    begin
      LPrev := LCloses[I];
    end;

    Result[I] := LAlpha * LCloses[I] + (1 - LAlpha) * LPrev;
    LPrev := Result[I];
  end;
end;

class function TStockMACalc.TRIMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var LN1, LN2: Integer;
begin
  if APeriod <= 1 then
  begin
    Exit(SMA(APrices, Max(APeriod, 1)));
  end;

  // N1 + N2 = N + 1. 짝수면 N/2 와 N/2+1, 홀수면 (N+1)/2 와 (N+1)/2.
  if Odd(APeriod) then
  begin
    LN1 := (APeriod + 1) div 2;
    LN2 := LN1;
  end
  else
  begin
    LN1 := APeriod div 2;
    LN2 := APeriod div 2 + 1;
  end;
  Result := SMA(SMA(APrices, LN1), LN2);
end;

class function TStockMACalc.SWMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount: Integer;
  LWeights: TArray<Double>;
  LWSum, LNum: Double;
  LHasNaN: Boolean;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // 가중치 = sin((i+1)*π/(N+1)). i=0..N-1.
  SetLength(LWeights, APeriod);
  LWSum := 0;
  for var I := 0 to APeriod - 1 do
  begin
    LWeights[I] := Sin((I + 1) * Pi / (APeriod + 1));
    LWSum := LWSum + LWeights[I];
  end;

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod - 1 then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LNum := 0;
    LHasNaN := False;
    for var J := 0 to APeriod - 1 do
    begin
      // J=0 가장 오래된 (I-N+1), J=N-1 현재 (I).
      var LIdx := I - (APeriod - 1) + J;
      if IsNaN(APrices[LIdx]) then begin LHasNaN := True; Break; end;
      LNum := LNum + APrices[LIdx] * LWeights[J];
    end;
    if LHasNaN then Result[I] := NaN
    else
    begin
      Result[I] := LNum / LWSum;
    end;

  end;
end;

class function TStockMACalc.SMMA(const APrices: TArray<Double>; APeriod: Integer): TStockMAResult;
var
  LCount, LStart, LCollected: Integer;
  LSum: Double;
begin
  LCount := Length(APrices);
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  // Leading NaN 스킵
  LStart := 0;
  while (LStart < LCount) and IsNaN(APrices[LStart]) do
  begin
    Result[LStart] := NaN;
    Inc(LStart);
  end;

  LSum := 0;
  LCollected := 0;
  var LPrevSmma := NaN;  // 직전 '유효' SMMA — 중간 NaN 을 건너뛰어도 NaN 이 전파되지 않도록 별도 보존
  for var I := LStart to LCount - 1 do
  begin
    if IsNaN(APrices[I]) then
    begin
      // 중간 NaN — 결과만 NaN. LPrevSmma 는 그대로 유지한다.
      // (Result[I-1] 을 직접 읽으면 직전 NaN 이 이후 tail 전체로 영구 전파됨)
      Result[I] := NaN;
      Continue;
    end;
    if LCollected < APeriod - 1 then
    begin
      LSum := LSum + APrices[I];
      Inc(LCollected);
      Result[I] := NaN;
    end
    else
    if LCollected = APeriod - 1 then
    begin
      LSum := LSum + APrices[I];
      Inc(LCollected);
      LPrevSmma := LSum / APeriod;  // 첫 seed = SMA(N)
      Result[I] := LPrevSmma;
    end
    else
    begin
      LPrevSmma := (LPrevSmma * (APeriod - 1) + APrices[I]) / APeriod;
      Result[I] := LPrevSmma;
    end;
  end;
end;

class procedure TStockMACalc.MAMA(ABarStore: TStockBars;
  AFastLimit, ASlowLimit: Double;
  out AMama, AFama: TStockMAResult);
var
  LCount: Integer;
  LPrice, LSmooth, LDetrender, LI1, LQ1, LjI, LjQ: TArray<Double>;
  LI2, LQ2, LRe, LIm, LPeriod, LSmoothPeriod, LPhase: TArray<Double>;
  LDeltaPhase, LAlpha, LAdj: Double;
begin
  LCount := ABarStore.Count;
  SetLength(AMama, LCount);
  SetLength(AFama, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  if AFastLimit <= 0 then
  begin
    AFastLimit := 0.5;
  end;

  if ASlowLimit <= 0 then
  begin
    ASlowLimit := 0.05;
  end;

  SetLength(LPrice, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LBar := ABarStore.BarPtr[I];
    LPrice[I] := (LBar^.High + LBar^.Low) / 2;
  end;

  SetLength(LSmooth, LCount);
  SetLength(LDetrender, LCount);
  SetLength(LI1, LCount);
  SetLength(LQ1, LCount);
  SetLength(LjI, LCount);
  SetLength(LjQ, LCount);
  SetLength(LI2, LCount);
  SetLength(LQ2, LCount);
  SetLength(LRe, LCount);
  SetLength(LIm, LCount);
  SetLength(LPeriod, LCount);
  SetLength(LSmoothPeriod, LCount);
  SetLength(LPhase, LCount);

  for var I := 0 to LCount - 1 do
  begin
    AMama[I] := NaN;
    AFama[I] := NaN;
    if I < 6 then
    begin
      Continue;
    end;

    LSmooth[I] := (4 * LPrice[I] + 3 * LPrice[I-1] + 2 * LPrice[I-2] + LPrice[I-3]) / 10;
    LAdj := 0.075 * LPeriod[I-1] + 0.54;
    LDetrender[I] := (0.0962 * LSmooth[I] + 0.5769 * LSmooth[I-2]
                      - 0.5769 * LSmooth[I-4] - 0.0962 * LSmooth[I-6]) * LAdj;
    // Q1 / I1
    LQ1[I] := (0.0962 * LDetrender[I] + 0.5769 * LDetrender[I-2]
               - 0.5769 * LDetrender[I-4] - 0.0962 * LDetrender[I-6]) * LAdj;
    LI1[I] := LDetrender[I-3];
    // jI / jQ
    LjI[I] := (0.0962 * LI1[I] + 0.5769 * LI1[I-2]
               - 0.5769 * LI1[I-4] - 0.0962 * LI1[I-6]) * LAdj;
    LjQ[I] := (0.0962 * LQ1[I] + 0.5769 * LQ1[I-2]
               - 0.5769 * LQ1[I-4] - 0.0962 * LQ1[I-6]) * LAdj;
    // I2 / Q2 (phasor + smoothing)
    LI2[I] := 0.2 * (LI1[I] - LjQ[I]) + 0.8 * LI2[I-1];
    LQ2[I] := 0.2 * (LQ1[I] + LjI[I]) + 0.8 * LQ2[I-1];
    // Re / Im
    LRe[I] := 0.2 * (LI2[I] * LI2[I-1] + LQ2[I] * LQ2[I-1]) + 0.8 * LRe[I-1];
    LIm[I] := 0.2 * (LI2[I] * LQ2[I-1] - LQ2[I] * LI2[I-1]) + 0.8 * LIm[I-1];
    // Period (degrees)
    if (LIm[I] <> 0) and (LRe[I] <> 0) then
      LPeriod[I] := 360.0 / RadToDeg(ArcTan(LIm[I] / LRe[I]))
    else
      LPeriod[I] := LPeriod[I-1];
    // Period constraints
    if LPeriod[I] > 1.5 * LPeriod[I-1] then
    begin
      LPeriod[I] := 1.5 * LPeriod[I-1];
    end;

    if LPeriod[I] < 0.67 * LPeriod[I-1] then
    begin
      LPeriod[I] := 0.67 * LPeriod[I-1];
    end;

    if LPeriod[I] < 6 then
    begin
      LPeriod[I] := 6;
    end;

    if LPeriod[I] > 50 then
    begin
      LPeriod[I] := 50;
    end;

    LPeriod[I] := 0.2 * LPeriod[I] + 0.8 * LPeriod[I-1];
    LSmoothPeriod[I] := 0.33 * LPeriod[I] + 0.67 * LSmoothPeriod[I-1];

    if LI1[I] <> 0 then
      LPhase[I] := RadToDeg(ArcTan(LQ1[I] / LI1[I]))
    else
      LPhase[I] := LPhase[I-1];

    LDeltaPhase := LPhase[I-1] - LPhase[I];
    if LDeltaPhase < 1 then
    begin
      LDeltaPhase := 1;
    end;

    LAlpha := AFastLimit / LDeltaPhase;
    if LAlpha < ASlowLimit then
    begin
      LAlpha := ASlowLimit;
    end;

    if I = 6 then
    begin
      AMama[I] := LPrice[I];
      AFama[I] := LPrice[I];
    end
    else
    begin
      AMama[I] := LAlpha * LPrice[I] + (1 - LAlpha) * AMama[I-1];
      AFama[I] := 0.5 * LAlpha * AMama[I] + (1 - 0.5 * LAlpha) * AFama[I-1];
    end;
  end;
end;

class function TStockMACalc.Calc(AMethod: TStockMAMethod; const APrices: TArray<Double>;
  APeriod: Integer): TStockMAResult;
begin
  case AMethod of
    smaEMA:  Result := EMA(APrices, APeriod);
    smaWMA:  Result := WMA(APrices, APeriod);
    smaDEMA: Result := DEMA(APrices, APeriod);
    smaTEMA: Result := TEMA(APrices, APeriod);
  else
    Result := SMA(APrices, APeriod);
  end;
end;

{$ENDREGION}

end.
