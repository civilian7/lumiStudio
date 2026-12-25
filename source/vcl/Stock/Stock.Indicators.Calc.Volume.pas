/// <summary>거래량 지표 — OBV / MFI / CMF / VWAP / ADLine.
///
/// Phase 3 god class 해체.
/// MFI 는 caller 가 TypicalPrices 미리 계산해 전달 (의존 격리).
/// </summary>
unit Stock.Indicators.Calc.Volume;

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
  ///   거래량 기반 지표 계산 모음 — OBV, MFI, VWAP 등.
  /// </summary>
  TStockIndCalcVolume = class
  public
    /// <summary>
    ///   OBV — On Balance Volume.
    /// </summary>
    class function OBV(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   MFI — Money Flow Index (caller 가 TypicalPrices 전달).
    /// </summary>
    class function MFIFromTP(ABarStore: TStockBars;
      const ATypicalPrices: TStockDoubleArray;
      APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   CMF — Chaikin Money Flow.
    /// </summary>
    class function CMF(ABarStore: TStockBars;
      APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   VWAP — Volume Weighted Average Price.
    ///   APeriod = 0 → 누적 / > 0 → 롤링 윈도우.
    /// </summary>
    class function VWAP(ABarStore: TStockBars;
      APeriod: Integer = 0): TStockDoubleArray; static;
    /// <summary>
    ///   A/D Line — Accumulation/Distribution.
    /// </summary>
    class function ADLine(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Force Index — (Close diff) × Volume, EMA 평활.
    /// </summary>
    class function ForceIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Ease of Movement — Richard Arms.
    /// </summary>
    class function EaseOfMovement(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   NVI — Negative Volume Index.
    /// </summary>
    class function NVI(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   PVI — Positive Volume Index.
    /// </summary>
    class function PVI(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   PVT — Price Volume Trend.
    /// </summary>
    class function PVT(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   OBV + Signal — OBV 와 그 EMA(period) 평활값.
    /// </summary>
    class procedure OBVSignal(ABarStore: TStockBars; APeriod: Integer;
      out AOBV, ASignal: TStockDoubleArray); static;
    /// <summary>
    ///   Volume Oscillator — Volume EMA(fast) vs EMA(slow) %.
    /// </summary>
    class function VolumeOscillator(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Bull Volume — 양봉일 때만 거래량.
    /// </summary>
    class function BullVolume(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Bear Volume — 음봉일 때만 거래량.
    /// </summary>
    class function BearVolume(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   VWMA — Volume Weighted MA. sum(C*V)/sum(V) over N.
    /// </summary>
    class function VWMA(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   PVO — Percentage Volume Oscillator. (EMA(V,fast) − EMA(V,slow))/EMA(V,slow)*100.
    /// </summary>
    class function PVO(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   TVI — Trade Volume Index. close 변화에 따라 volume 누적/차감.
    /// </summary>
    class function TVI(ABarStore: TStockBars; AMinTick: Double = 0.5): TStockDoubleArray; static;
    /// <summary>
    ///   TMF — Twiggs Money Flow. CMF + TR-based 조정 (gap 처리).
    /// </summary>
    class function TMF(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Chaikin Oscillator — A/D Line 의 EMA(fast)-EMA(slow).
    /// </summary>
    class function ChaikinOscillator(ABarStore: TStockBars;
      AFast, ASlow: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Volume Profile — 가격대별 거래량 누적 분포.
    ///   APriceBuckets 는 ABuckets+1 개의 경계점, AVolumes 는 ABuckets 개의 버킷별 거래량.
    /// </summary>
    class procedure VolumeProfile(ABarStore: TStockBars; ABuckets: Integer;
      out APriceBuckets: TArray<Double>; out AVolumes: TStockDoubleArray); static;
  end;

implementation

{$REGION 'TStockIndCalcVolume'}
class function TStockIndCalcVolume.OBV(ABarStore: TStockBars): TStockDoubleArray;
var
  LCount: Integer;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  Result[0] := 0;
  for var I := 1 to LCount - 1 do
  begin
    if ABarStore[I].Close > ABarStore[I - 1].Close then
      Result[I] := Result[I - 1] + ABarStore[I].Volume
    else
    if ABarStore[I].Close < ABarStore[I - 1].Close then
      Result[I] := Result[I - 1] - ABarStore[I].Volume
    else
      Result[I] := Result[I - 1];
  end;
end;

class function TStockIndCalcVolume.MFIFromTP(ABarStore: TStockBars;
  const ATypicalPrices: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LPosFlow, LNegFlow, LMR: Double;

  // 봉 J 의 머니플로우(TP*Vol)를 TP 등락 분류에 따라 누적(+1)/제거(-1). 봉 단위 고정값.
  procedure Apply(J: Integer; ASign: Double);
  begin
    if J = 0 then
      Exit;
    var LRaw := ATypicalPrices[J] * ABarStore.BarPtr[J]^.Volume;
    if ATypicalPrices[J] > ATypicalPrices[J - 1] then
      LPosFlow := LPosFlow + ASign * LRaw
    else
    if ATypicalPrices[J] < ATypicalPrices[J - 1] then
      LNegFlow := LNegFlow + ASign * LRaw;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if LCount < APeriod + 1 then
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

  // 슬라이딩 — 첫 윈도우 [1..APeriod] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LPosFlow := 0;
  LNegFlow := 0;
  for var J := 1 to APeriod do
    Apply(J, 1);

  for var I := APeriod to LCount - 1 do
  begin
    if I > APeriod then
    begin
      Apply(I, 1);
      Apply(I - APeriod, -1);
    end;

    if LNegFlow = 0 then Result[I] := 100
    else
    begin
      LMR := LPosFlow / LNegFlow;
      Result[I] := 100 - 100 / (1 + LMR);
    end;
  end;
end;

class function TStockIndCalcVolume.CMF(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LSumMfv, LSumVol: Double;

  // 봉 J 의 MFV(=MFM*Vol)·Volume 을 누적(+1)/제거(-1). MFM 은 봉 단위 고정값.
  procedure Apply(J: Integer; ASign: Double);
  begin
    var LB := ABarStore.BarPtr[J];
    var LMfm: Double;
    if LB^.High = LB^.Low then
      LMfm := 0
    else
      LMfm := ((LB^.Close - LB^.Low) - (LB^.High - LB^.Close)) / (LB^.High - LB^.Low);
    LSumMfv := LSumMfv + ASign * LMfm * LB^.Volume;
    LSumVol := LSumVol + ASign * LB^.Volume;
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

  for var I := 0 to APeriod - 2 do
    Result[I] := NaN;

  // 슬라이딩 윈도우 — 첫 완전 윈도우 [0..APeriod-1] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LSumMfv := 0;
  LSumVol := 0;
  for var J := 0 to APeriod - 1 do
    Apply(J, 1);

  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
    begin
      Apply(I, 1);
      Apply(I - APeriod, -1);
    end;

    if LSumVol = 0 then
      Result[I] := 0
    else
      Result[I] := LSumMfv / LSumVol;
  end;
end;

class function TStockIndCalcVolume.VWAP(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LSumPV, LSumV: Double;

  // 봉 J 의 TP*Vol·Vol 을 누적(+1)/제거(-1). TP=(H+L+C)/3 은 봉 단위 고정값.
  procedure Apply(J: Integer; ASign: Double);
  begin
    var LB := ABarStore.BarPtr[J];
    LSumPV := LSumPV + ASign * (LB^.High + LB^.Low + LB^.Close) / 3 * LB^.Volume;
    LSumV := LSumV + ASign * LB^.Volume;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if APeriod <= 0 then
  begin
    // 누적 VWAP — 이미 O(N).
    LSumPV := 0;
    LSumV := 0;
    for var I := 0 to LCount - 1 do
    begin
      Apply(I, 1);
      if LSumV = 0 then
        Result[I] := NaN
      else
        Result[I] := LSumPV / LSumV;
    end;
    Exit;
  end;

  if LCount < APeriod then
  begin
    for var I := 0 to LCount - 1 do
      Result[I] := NaN;
    Exit;
  end;

  for var I := 0 to APeriod - 2 do
    Result[I] := NaN;

  // 슬라이딩 윈도우 — 첫 완전 윈도우 [0..APeriod-1] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LSumPV := 0;
  LSumV := 0;
  for var J := 0 to APeriod - 1 do
    Apply(J, 1);

  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
    begin
      Apply(I, 1);
      Apply(I - APeriod, -1);
    end;

    if LSumV = 0 then
      Result[I] := NaN
    else
      Result[I] := LSumPV / LSumV;
  end;
end;

class function TStockIndCalcVolume.ADLine(ABarStore: TStockBars): TStockDoubleArray;
var
  LCount: Integer;
  LBar: TStockBar;
  LMfm, LMfv: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  Result[0] := 0;
  for var I := 0 to LCount - 1 do
  begin
    LBar := ABarStore[I];
    if LBar.High = LBar.Low then LMfm := 0
    else LMfm := ((LBar.Close - LBar.Low) - (LBar.High - LBar.Close)) /
      (LBar.High - LBar.Low);
    LMfv := LMfm * LBar.Volume;
    if I = 0 then Result[I] := LMfv
    else
    begin
      Result[I] := Result[I - 1] + LMfv;
    end;

  end;
end;

class function TStockIndCalcVolume.ForceIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var LFI: TStockDoubleArray;
    LE: TStockMAResult;
begin
  SetLength(LFI, ABarStore.Count);
  if ABarStore.Count > 0 then
  begin
    LFI[0] := 0;
  end;

  for var I := 1 to ABarStore.Count - 1 do
    LFI[I] := (ABarStore[I].Close - ABarStore[I - 1].Close) * ABarStore[I].Volume;
  LE := TStockMACalc.EMA(LFI, APeriod);
  Result := LE;
end;

class function TStockIndCalcVolume.EaseOfMovement(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var LEMV: TStockDoubleArray;
    LMid, LBoxRatio: Double;
begin
  SetLength(LEMV, ABarStore.Count);
  if ABarStore.Count > 0 then
  begin
    LEMV[0] := 0;
  end;

  for var I := 1 to ABarStore.Count - 1 do
  begin
    LMid := (ABarStore[I].High + ABarStore[I].Low) / 2 -
            (ABarStore[I - 1].High + ABarStore[I - 1].Low) / 2;
    if (ABarStore[I].Volume <= 0) or (ABarStore[I].High = ABarStore[I].Low) then
      LEMV[I] := 0
    else
    begin
      LBoxRatio := (ABarStore[I].Volume / 100000000) / (ABarStore[I].High - ABarStore[I].Low);
      if LBoxRatio = 0 then LEMV[I] := 0
      else
      begin
        LEMV[I] := LMid / LBoxRatio;
      end;

    end;
  end;
  Result := TStockMACalc.SMA(LEMV, APeriod);
end;

class function TStockIndCalcVolume.NVI(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  if ABarStore.Count = 0 then
  begin
    Exit;
  end;

  Result[0] := 1000;
  for var I := 1 to ABarStore.Count - 1 do
  begin
    if ABarStore[I].Volume < ABarStore[I - 1].Volume then
    begin
      if ABarStore[I - 1].Close <> 0 then
        Result[I] := Result[I - 1] *
          (1 + (ABarStore[I].Close - ABarStore[I - 1].Close) / ABarStore[I - 1].Close)
      else
      begin
        Result[I] := Result[I - 1];
      end;

    end
    else
    begin
      Result[I] := Result[I - 1];
    end;

  end;
end;

class function TStockIndCalcVolume.PVI(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  if ABarStore.Count = 0 then
  begin
    Exit;
  end;

  Result[0] := 1000;
  for var I := 1 to ABarStore.Count - 1 do
  begin
    if ABarStore[I].Volume > ABarStore[I - 1].Volume then
    begin
      if ABarStore[I - 1].Close <> 0 then
        Result[I] := Result[I - 1] *
          (1 + (ABarStore[I].Close - ABarStore[I - 1].Close) / ABarStore[I - 1].Close)
      else
      begin
        Result[I] := Result[I - 1];
      end;

    end
    else
    begin
      Result[I] := Result[I - 1];
    end;

  end;
end;

class function TStockIndCalcVolume.PVT(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  if ABarStore.Count = 0 then
  begin
    Exit;
  end;

  Result[0] := 0;
  for var I := 1 to ABarStore.Count - 1 do
  begin
    if ABarStore[I - 1].Close = 0 then Result[I] := Result[I - 1]
    else Result[I] := Result[I - 1] +
      (ABarStore[I].Close - ABarStore[I - 1].Close) / ABarStore[I - 1].Close * ABarStore[I].Volume;
  end;
end;

class procedure TStockIndCalcVolume.OBVSignal(ABarStore: TStockBars; APeriod: Integer;
  out AOBV, ASignal: TStockDoubleArray);
begin
  AOBV := OBV(ABarStore);
  ASignal := TStockMACalc.EMA(AOBV, APeriod);
end;

class function TStockIndCalcVolume.VolumeOscillator(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray;
var LV: TStockDoubleArray;
    LF, LS: TStockMAResult;
begin
  SetLength(LV, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    LV[I] := ABarStore[I].Volume;
  LF := TStockMACalc.EMA(LV, AFast);
  LS := TStockMACalc.EMA(LV, ASlow);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LF[I]) or IsNaN(LS[I]) or (LS[I] = 0) then Result[I] := NaN
    else
    begin
      Result[I] := (LF[I] - LS[I]) / LS[I] * 100;
    end;

end;

class function TStockIndCalcVolume.BullVolume(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if ABarStore[I].Close >= ABarStore[I].Open then
      Result[I] := ABarStore[I].Volume
    else
      Result[I] := 0;
end;

class function TStockIndCalcVolume.BearVolume(ABarStore: TStockBars): TStockDoubleArray;
begin
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if ABarStore[I].Close < ABarStore[I].Open then
      Result[I] := ABarStore[I].Volume
    else
      Result[I] := 0;
end;

class function TStockIndCalcVolume.ChaikinOscillator(ABarStore: TStockBars;
  AFast, ASlow: Integer): TStockDoubleArray;
var LADL: TStockDoubleArray;
    LF, LS: TStockMAResult;
begin
  LADL := ADLine(ABarStore);
  LF := TStockMACalc.EMA(LADL, AFast);
  LS := TStockMACalc.EMA(LADL, ASlow);
  SetLength(Result, ABarStore.Count);
  for var I := 0 to ABarStore.Count - 1 do
    if IsNaN(LF[I]) or IsNaN(LS[I]) then Result[I] := NaN
    else
    begin
      Result[I] := LF[I] - LS[I];
    end;

end;

class procedure TStockIndCalcVolume.VolumeProfile(ABarStore: TStockBars; ABuckets: Integer;
  out APriceBuckets: TArray<Double>; out AVolumes: TStockDoubleArray);
var
  LMin, LMax, LStep, LMid: Double;
  LIdx: Integer;
begin
  if ABuckets <= 0 then
  begin
    ABuckets := 24;
  end;

  SetLength(APriceBuckets, ABuckets + 1);
  SetLength(AVolumes, ABuckets);
  if ABarStore.Count = 0 then
  begin
    Exit;
  end;

  LMin := ABarStore[0].Low; LMax := ABarStore[0].High;
  for var I := 1 to ABarStore.Count - 1 do
  begin
    if ABarStore[I].Low < LMin then
    begin
      LMin := ABarStore[I].Low;
    end;

    if ABarStore[I].High > LMax then
    begin
      LMax := ABarStore[I].High;
    end;

  end;
  if LMax <= LMin then
  begin
    LMax := LMin + 1;
  end;

  LStep := (LMax - LMin) / ABuckets;

  for var I := 0 to ABuckets do
  begin
    APriceBuckets[I] := LMin + I * LStep;
  end;

  for var I := 0 to ABarStore.Count - 1 do
  begin
    LMid := (ABarStore[I].High + ABarStore[I].Low) / 2;
    LIdx := Trunc((LMid - LMin) / LStep);
    if LIdx < 0 then
    begin
      LIdx := 0;
    end;

    if LIdx >= ABuckets then
    begin
      LIdx := ABuckets - 1;
    end;

    AVolumes[LIdx] := AVolumes[LIdx] + ABarStore[I].Volume;
  end;
end;

class function TStockIndCalcVolume.VWMA(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LSumPV, LSumV: Double;

  // 봉 J 의 Close*Vol·Vol 을 누적(+1)/제거(-1).
  procedure Apply(J: Integer; ASign: Double);
  begin
    var LB := ABarStore.BarPtr[J];
    LSumPV := LSumPV + ASign * LB^.Close * LB^.Volume;
    LSumV := LSumV + ASign * LB^.Volume;
  end;

begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  if LCount < APeriod then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := NaN;
    end;

    Exit;
  end;

  for var I := 0 to APeriod - 2 do
  begin
    Result[I] := NaN;
  end;

  // 슬라이딩 — 첫 완전 윈도우 [0..APeriod-1] 시드 후 진입/이탈봉만 갱신. O(N*period)->O(N).
  LSumPV := 0;
  LSumV := 0;
  for var J := 0 to APeriod - 1 do
    Apply(J, 1);

  for var I := APeriod - 1 to LCount - 1 do
  begin
    if I > APeriod - 1 then
    begin
      Apply(I, 1);
      Apply(I - APeriod, -1);
    end;

    if LSumV > 0 then
      Result[I] := LSumPV / LSumV
    else
      Result[I] := NaN;
  end;
end;

class function TStockIndCalcVolume.PVO(ABarStore: TStockBars;
  AFast, ASlow: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LVols, LFast, LSlow: TStockDoubleArray;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (AFast <= 0) or (ASlow <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  SetLength(LVols, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LVols[I] := ABarStore[I].Volume;
  end;

  LFast := TStockMACalc.EMA(LVols, AFast);
  LSlow := TStockMACalc.EMA(LVols, ASlow);
  for var I := 0 to LCount - 1 do
    if IsNaN(LFast[I]) or IsNaN(LSlow[I]) or (LSlow[I] = 0) then
      Result[I] := NaN
    else
      Result[I] := (LFast[I] - LSlow[I]) / LSlow[I] * 100;
end;

class function TStockIndCalcVolume.TMF(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
var
  LCount: Integer;
  LAD: TStockDoubleArray;
  LSumAD, LSumV: Double;
  LTrh, LTrl, LRange, LPrevC: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if (APeriod <= 0) or (LCount = 0) then
  begin
    Exit(StockNoValues(LCount));
  end;

  SetLength(LAD, LCount);
  for var I := 0 to LCount - 1 do
  begin
    if I = 0 then LPrevC := ABarStore[I].Close
    else
    begin
      LPrevC := ABarStore[I - 1].Close;
    end;

    LTrh := Max(ABarStore[I].High, LPrevC);
    LTrl := Min(ABarStore[I].Low,  LPrevC);
    LRange := LTrh - LTrl;
    if LRange = 0 then LAD[I] := 0
    else
    begin
      LAD[I] := ABarStore[I].Volume * (2 * ABarStore[I].Close - LTrh - LTrl) / LRange;
    end;

  end;

  LSumAD := 0; LSumV := 0;
  for var I := 0 to LCount - 1 do
  begin
    LSumAD := LSumAD + LAD[I];
    LSumV  := LSumV  + ABarStore[I].Volume;
    if I >= APeriod then
    begin
      LSumAD := LSumAD - LAD[I - APeriod];
      LSumV  := LSumV  - ABarStore[I - APeriod].Volume;
    end;
    if (I < APeriod - 1) or (LSumV = 0) then
      Result[I] := NaN
    else
      Result[I] := LSumAD / LSumV;
  end;
end;

class function TStockIndCalcVolume.TVI(ABarStore: TStockBars;
  AMinTick: Double): TStockDoubleArray;
var
  LCount: Integer;
  LDir: Integer;        // -1, 0, +1
  LDiff: Double;
  LAccum: Double;
begin
  LCount := ABarStore.Count;
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  LAccum := 0;
  LDir := 0;
  Result[0] := 0;
  for var I := 1 to LCount - 1 do
  begin
    LDiff := ABarStore[I].Close - ABarStore[I - 1].Close;
    if LDiff >  AMinTick then LDir :=  1
    else if LDiff < -AMinTick then LDir := -1;
    // 임계 이내는 직전 LDir 유지.
    if LDir > 0 then LAccum := LAccum + ABarStore[I].Volume
    else if LDir < 0 then LAccum := LAccum - ABarStore[I].Volume;
    Result[I] := LAccum;
  end;
end;

{$ENDREGION}

end.
