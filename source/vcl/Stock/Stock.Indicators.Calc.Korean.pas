/// <summary>한국 시장 친화 지표 계산 — Disparity / PsychologicalLine / VR.
///
/// Phase 3 (모듈 리팩토링) 의 시작점. god class TStockIndicatorCalc 분할의 첫 단계.
/// TStockIndicatorCalc 의 동일 메서드는 deprecated 위임으로 유지 (backward compat).
/// </summary>
unit Stock.Indicators.Calc.Korean;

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

  /// <summary>이격도·심리도 등 국내 HTS에서 널리 쓰는 지표 계산 모음.</summary>
  TStockIndCalcKorean = class
  public
    /// <summary>
    ///   이격도 — 종가 / SMA(N) × 100 (%).
    ///   한국 차트에서 매우 보편적 (100 = 추세 일치, &gt;100 = 추세 위, &lt;100 = 추세 아래).
    /// </summary>
    class function Disparity(const ACloses: TStockDoubleArray;
      APeriod: Integer = 20): TStockDoubleArray; static;

    /// <summary>
    ///   심리도 — N봉 중 상승봉 비율 × 100.
    ///   70 이상 과열 / 30 이하 침체 (한국 HTS 표준 해석).
    /// </summary>
    class function PsychologicalLine(const ACloses: TStockDoubleArray;
      APeriod: Integer = 12): TStockDoubleArray; static;

    /// <summary>
    ///   VR (Volume Ratio) — 전일 종가 대비 상승/하락한 봉의 거래량 비율 ×100.
    ///   보합일 거래량은 절반씩 양쪽 합산. 150 표준, 450 과열, 70 침체.
    ///   cf. VolumePower 는 당일 시가 대비(양봉/음봉) 기준 — 별개 지표.
    /// </summary>
    class function VR(ABarStore: TStockBars;
      APeriod: Integer = 26): TStockDoubleArray; static;

    /// <summary>
    ///   VolumePower (거래량파워) — 당일 양봉(종가≥시가)/음봉 거래량 비율 ×100.
    ///   cf. VR 은 전일 종가 대비 등락 기준 — 별개 지표.
    /// </summary>
    class function VolumePower(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   VolumeRatio (거래량비) — 현재 거래량 / N봉 평균 × 100.
    /// </summary>
    class function VolumeRatio(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   MA 정배열/역배열 — 1=정배열, -1=역배열, 0=혼조.
    /// </summary>
    class function MAAlignment(const ACloses: TStockDoubleArray;
      P1, P2, P3, P4: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Granville 8가지 매매 신호 (단순 분류).
    /// </summary>
    class function GranvilleSignal(const ACloses: TStockDoubleArray; AMAPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   PRR (Price Range Ratio) — (C-L)/(H-L) 봉 내 종가 위치.
    /// </summary>
    class function PRR(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   시간이격도 — SMA(short) / SMA(long) × 100.
    /// </summary>
    class function TimeDisparity(const ACloses: TStockDoubleArray;
      AShortPeriod, ALongPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Disparity ROC — Disparity 의 ROC.
    /// </summary>
    class function DisparityROC(const ACloses: TStockDoubleArray;
      ADispPeriod, AROCPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   AB-ratio — A-ratio + B-ratio (한국 표준).
    ///   A = Σ(High-Open) / Σ(Open-Low) × 100  (N봉)
    ///   B = Σ(High-PrevClose) / Σ(PrevClose-Low) × 100  (N봉)
    ///   두 값을 차례로 반환 (AA[i], BB[i]). 기본 N=26.
    /// </summary>
    class procedure ABRatio(ABarStore: TStockBars; APeriod: Integer;
      out AA, AB: TStockDoubleArray); static;
  end;

implementation

{$REGION 'TStockIndCalcKorean'}
class function TStockIndCalcKorean.Disparity(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LSMA: TStockMAResult;
begin
  LSMA := TStockMACalc.SMA(ACloses, APeriod);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(LSMA[I]) or (LSMA[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := ACloses[I] / LSMA[I] * 100;
  end;
end;

class function TStockIndCalcKorean.PsychologicalLine(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
var
  LUpDays: Integer;
begin
  SetLength(Result, Length(ACloses));

  // APeriod<=0 가드 — 0 이면 LUpDays/APeriod=0/0=NaN, 음수면 윈도우가 음수 인덱스로 내려가 ERangeError 발생.
  if APeriod <= 0 then
  begin
    for var I := 0 to High(Result) do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to High(ACloses) do
  begin
    if I < APeriod then
    begin
      Result[I] := NaN;
      Continue;
    end;
    LUpDays := 0;
    for var J := I - APeriod + 1 to I do
      if ACloses[J] > ACloses[J - 1] then
      begin
        Inc(LUpDays);
      end;

    Result[I] := LUpDays / APeriod * 100;
  end;
end;

class function TStockIndCalcKorean.VR(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LUpVol, LDnVol, LFlatVol: Double;

  // 봉 J 의 거래량을 직전봉 대비 등락 분류에 따라 누적(+1)/제거(-1). 분류는 봉 단위 고정값.
  procedure Apply(J: Integer; ASign: Double);
  begin
    var LDiff := ABarStore.BarPtr[J]^.Close - ABarStore.BarPtr[J - 1]^.Close;
    var LVol := ABarStore.BarPtr[J]^.Volume;
    if LDiff > 0 then
      LUpVol := LUpVol + ASign * LVol
    else
    if LDiff < 0 then
      LDnVol := LDnVol + ASign * LVol
    else
      LFlatVol := LFlatVol + ASign * LVol;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount <= APeriod) then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  for var I := 0 to APeriod - 1 do
    Result[I] := NaN;

  // 슬라이딩 윈도우 — 첫 완전 윈도우 [1..APeriod] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LUpVol := 0;
  LDnVol := 0;
  LFlatVol := 0;
  for var J := 1 to APeriod do
    Apply(J, 1);

  for var I := APeriod to LCount - 1 do
  begin
    if I > APeriod then
    begin
      Apply(I, 1);             // 진입봉
      Apply(I - APeriod, -1);  // 이탈봉
    end;

    if (LDnVol + LFlatVol / 2) = 0 then
      Result[I] := 100
    else
      Result[I] := (LUpVol + LFlatVol / 2) / (LDnVol + LFlatVol / 2) * 100;
  end;
end;

class function TStockIndCalcKorean.VolumePower(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LUpVol, LDnVol: Double;

  // 같은 봉 내 양/음봉 분류로 거래량 누적(+1)/제거(-1). 봉 단위 고정값.
  procedure Apply(J: Integer; ASign: Double);
  begin
    var LB := ABarStore.BarPtr[J];
    if LB^.Close >= LB^.Open then
      LUpVol := LUpVol + ASign * LB^.Volume
    else
      LDnVol := LDnVol + ASign * LB^.Volume;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount < APeriod) then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  // 같은 봉 내 비교라 이전 봉이 필요 없음 — 첫 완전 윈도우(APeriod-1)부터 계산.
  for var I := 0 to APeriod - 2 do
    Result[I] := NaN;

  // 슬라이딩 윈도우 — 첫 완전 윈도우 [0..APeriod-1] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LUpVol := 0;
  LDnVol := 0;
  for var J := 0 to APeriod - 1 do
    Apply(J, 1);

  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
    begin
      Apply(I, 1);
      Apply(I - APeriod, -1);
    end;

    if LDnVol = 0 then
      Result[I] := 100
    else
      Result[I] := LUpVol / LDnVol * 100;
  end;
end;

class function TStockIndCalcKorean.VolumeRatio(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LSum, LAvg: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount < APeriod) then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  for var I := 0 to APeriod - 2 do
    Result[I] := NaN;

  // 슬라이딩 거래량 합 — 첫 윈도우 [0..APeriod-1] 시드 후 진입봉 +, 이탈봉 -. O(N*period)->O(N).
  LSum := 0;
  for var J := 0 to APeriod - 1 do
    LSum := LSum + ABarStore.BarPtr[J]^.Volume;

  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
      LSum := LSum + ABarStore.BarPtr[I]^.Volume - ABarStore.BarPtr[I - APeriod]^.Volume;

    LAvg := LSum / APeriod;
    if LAvg <= 0 then
      Result[I] := 0
    else
      Result[I] := ABarStore.BarPtr[I]^.Volume / LAvg * 100;
  end;
end;

class function TStockIndCalcKorean.MAAlignment(const ACloses: TStockDoubleArray;
  P1, P2, P3, P4: Integer): TStockDoubleArray;
var M1, M2, M3, M4: TStockMAResult;
begin
  M1 := TStockMACalc.SMA(ACloses, P1);
  M2 := TStockMACalc.SMA(ACloses, P2);
  M3 := TStockMACalc.SMA(ACloses, P3);
  M4 := TStockMACalc.SMA(ACloses, P4);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if IsNaN(M1[I]) or IsNaN(M2[I]) or IsNaN(M3[I]) or IsNaN(M4[I]) then
    begin Result[I] := 0; Continue; end;
    if (M1[I] > M2[I]) and (M2[I] > M3[I]) and (M3[I] > M4[I]) then
      Result[I] := 1
    else
    if (M1[I] < M2[I]) and (M2[I] < M3[I]) and (M3[I] < M4[I]) then
      Result[I] := -1
    else
      Result[I] := 0;
  end;
end;

class function TStockIndCalcKorean.GranvilleSignal(const ACloses: TStockDoubleArray; AMAPeriod: Integer): TStockDoubleArray;
var
  LMA: TStockMAResult;
  LDistPct: Double;
  LMASlopeUp, LCloseAboveMA, LMAUp, LDistFar: Boolean;
begin
  LMA := TStockMACalc.SMA(ACloses, AMAPeriod);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
  begin
    if (I < AMAPeriod + 2) or IsNaN(LMA[I]) or IsNaN(LMA[I - 1]) or IsNaN(LMA[I - 2]) then
    begin Result[I] := 0; Continue; end;

    LMAUp := LMA[I] > LMA[I - 1];
    // 기울기 추세 — MA 상승폭이 직전보다 커지는지(상승 가속). 두 변수가 동일 식이던 복붙 결함 수정.
    LMASlopeUp := (LMA[I] - LMA[I - 1]) > (LMA[I - 1] - LMA[I - 2]);
    LCloseAboveMA := ACloses[I] > LMA[I];
    if LMA[I] = 0 then LDistPct := 0
    else
    begin
      LDistPct := Abs(ACloses[I] - LMA[I]) / LMA[I] * 100;
    end;

    LDistFar := LDistPct > 5;

    if LMAUp and LCloseAboveMA and (not LDistFar) then Result[I] := 1
    else if LMAUp and (not LCloseAboveMA) then Result[I] := 2
    else if (not LMASlopeUp) and LCloseAboveMA and LDistFar then Result[I] := 3
    else if (not LMASlopeUp) and (not LCloseAboveMA) and LDistFar then Result[I] := 4
    else if (not LMAUp) and (not LCloseAboveMA) and (not LDistFar) then Result[I] := -1
    else if (not LMAUp) and LCloseAboveMA then Result[I] := -2
    else if LMASlopeUp and (not LCloseAboveMA) and LDistFar then Result[I] := -3
    else if LMASlopeUp and LCloseAboveMA and LDistFar then Result[I] := -4
    else
    begin
      Result[I] := 0;
    end;

  end;
end;

class function TStockIndCalcKorean.PRR(ABarStore: TStockBars): TStockDoubleArray;
var LH, LL, LC: Double;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
  begin
    LH := ABarStore[I].High;
    LL := ABarStore[I].Low;
    LC := ABarStore[I].Close;
    if LH = LL then Result[I] := 0.5
    else
    begin
      Result[I] := (LC - LL) / (LH - LL);
    end;

  end;
end;

class function TStockIndCalcKorean.TimeDisparity(const ACloses: TStockDoubleArray;
  AShortPeriod, ALongPeriod: Integer): TStockDoubleArray;
var LSh, LLg: TStockMAResult;
begin
  LSh := TStockMACalc.SMA(ACloses, AShortPeriod);
  LLg := TStockMACalc.SMA(ACloses, ALongPeriod);
  SetLength(Result, Length(ACloses));
  for var I := 0 to High(ACloses) do
    if IsNaN(LSh[I]) or IsNaN(LLg[I]) or (LLg[I] = 0) then Result[I] := NaN
    else
    begin
      Result[I] := LSh[I] / LLg[I] * 100;
    end;

end;

class function TStockIndCalcKorean.DisparityROC(const ACloses: TStockDoubleArray;
  ADispPeriod, AROCPeriod: Integer): TStockDoubleArray;
var LDisp: TStockDoubleArray;
begin
  LDisp := Disparity(ACloses, ADispPeriod);
  SetLength(Result, Length(LDisp));
  for var I := 0 to High(LDisp) do
  begin
    if (I < AROCPeriod) or IsNaN(LDisp[I]) or IsNaN(LDisp[I - AROCPeriod]) or (LDisp[I - AROCPeriod] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LDisp[I] - LDisp[I - AROCPeriod]) / LDisp[I - AROCPeriod] * 100;
  end;
end;

class procedure TStockIndCalcKorean.ABRatio(ABarStore: TStockBars; APeriod: Integer;
  out AA, AB: TStockDoubleArray);
var
  LCount: Integer;
  LSumHO, LSumOL, LSumHC, LSumCL: Double;
  LBar, LPrev: TStockBar;
begin
  LCount := ABarStore.Count;
  SetLength(AA, LCount);
  SetLength(AB, LCount);

  for var I := 0 to LCount - 1 do
  begin
    if I < APeriod then
    begin
      AA[I] := NaN; AB[I] := NaN;
      Continue;
    end;
    LSumHO := 0; LSumOL := 0; LSumHC := 0; LSumCL := 0;
    for var J := I - APeriod + 1 to I do
    begin
      LBar := ABarStore[J];
      LSumHO := LSumHO + (LBar.High - LBar.Open);
      LSumOL := LSumOL + (LBar.Open - LBar.Low);
      // B: 전봉 종가 대비
      if J = 0 then
      begin
        Continue;
      end;

      LPrev := ABarStore[J - 1];
      LSumHC := LSumHC + Max(0, LBar.High - LPrev.Close);
      LSumCL := LSumCL + Max(0, LPrev.Close - LBar.Low);
    end;
    if LSumOL = 0 then
    begin
      AA[I] := 100;
    end
    else
    begin
      AA[I] := LSumHO / LSumOL * 100;
    end;

    if LSumCL = 0 then
    begin
      AB[I] := 100;
    end
    else
    begin
      AB[I] := LSumHC / LSumCL * 100;
    end;

  end;
end;

{$ENDREGION}

end.
