/// <summary>
///   지표 계산 함수 모음. RSI/MACD/Stoch/BB/ATR/ADX/CCI/OBV/MFI/CMF/Williams%R/ROC/한국형.
/// </summary>
unit Stock.Indicators.Calc;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Stock.Bars,
  Stock.Indicators.MA;
{$ENDREGION}

type
  TStockDoubleArray = TArray<Double>;

  /// <summary>봉 데이터에서 가격·거래량 시계열을 추출하고 모멘텀·추세·변동성·거래량 지표를 계산하는 정적 메서드 모음.</summary>
  TStockIndicatorCalc = class
  public
    // === 가격 추출 ===
    /// <summary>저장소의 봉 순서대로 종가를 담은 배열.</summary>
    class function Closes(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>저장소의 봉 순서대로 고가를 담은 배열.</summary>
    class function Highs(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>저장소의 봉 순서대로 저가를 담은 배열.</summary>
    class function Lows(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>저장소의 봉 순서대로 거래량을 담은 배열.</summary>
    class function Volumes(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>봉별 (고가 + 저가 + 종가) / 3을 담은 배열.</summary>
    class function TypicalPrices(ABarStore: TStockBars): TStockDoubleArray; static;

    // === 모멘텀 ===
    /// <summary>종가 상승폭과 하락폭의 Wilder 평활 평균 비율을 0~100으로 환산.</summary>
    class function RSI(const ACloses: TStockDoubleArray; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>종가의 단기 EMA − 장기 EMA, 그 차이의 EMA(신호선), 신호선을 뺀 히스토그램.</summary>
    class procedure MACD(const ACloses: TStockDoubleArray; AFast, ASlow, ASignal: Integer;
      out AMACD, ASig, AHist: TStockDoubleArray); static;
    /// <summary>최근 고가·저가 범위에서 종가의 상대 위치(%K)와 그 단순이동평균(%D).</summary>
    class procedure Stochastic(ABarStore: TStockBars; APeriodK, APeriodD: Integer;
      out APctK, APctD: TStockDoubleArray); static;
    /// <summary>대표가격과 단순이동평균의 차이를 평균절대편차 × 0.015로 나눈 값.</summary>
    class function CCI(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>APeriod봉 전 종가 대비 현재 종가의 변화율(%).</summary>
    class function ROC(const ACloses: TStockDoubleArray; APeriod: Integer = 12): TStockDoubleArray; static;
    /// <summary>최근 최고가에서 종가까지의 거리를 고저 범위로 나누고 −100을 곱한 값.</summary>
    class function WilliamsR(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>최근 종가 상승폭 합과 하락폭 합의 차이를 두 합의 총합으로 나눈 백분율.</summary>
    class function CMO(const ACloses: TStockDoubleArray; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Momentum — Close[t]-Close[t-N]. 단순 차이.
    /// </summary>
    class function Momentum(const ACloses: TStockDoubleArray; APeriod: Integer = 10): TStockDoubleArray; static;
    /// <summary>
    ///   RMI — Relative Momentum Index. RSI 변형 (M봉 전과 비교).
    /// </summary>
    class function RMI(const ACloses: TStockDoubleArray;
      ARSIPeriod: Integer = 14; AMomPeriod: Integer = 5): TStockDoubleArray; static;
    /// <summary>
    ///   Price Oscillator — (SMA_short - SMA_long) / SMA_long × 100.
    /// </summary>
    class function PriceOscillator(const ACloses: TStockDoubleArray;
      AShort: Integer = 12; ALong: Integer = 26): TStockDoubleArray; static;
    /// <summary>
    ///   AB-ratio — A-ratio + B-ratio (한국 표준).
    /// </summary>
    class procedure ABRatio(ABarStore: TStockBars; APeriod: Integer;
      out AA, AB: TStockDoubleArray); static;
    /// <summary>
    ///   LC — N봉 Low 최솟값 대비 종가 등락률 %.
    /// </summary>
    class function LowChange(ABarStore: TStockBars;
      APeriod: Integer = 60): TStockDoubleArray; static;
    /// <summary>
    ///   HC — N봉 High 최댓값 대비 종가 등락률 %.
    /// </summary>
    class function HighChange(ABarStore: TStockBars;
      APeriod: Integer = 60): TStockDoubleArray; static;

    // === 변동성 ===
    /// <summary>직전 종가와 현재 고가·저가로 구한 진폭(True Range)의 Wilder 평활 평균.</summary>
    class function ATR(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>종가의 단순이동평균 중심선과 모집단 표준편차 × AStdDev를 더하고 뺀 상·하단.</summary>
    class procedure BollingerBands(const ACloses: TStockDoubleArray; APeriod: Integer; AStdDev: Double;
      out AUpper, AMid, ALower: TStockDoubleArray); static;
    /// <summary>최근 APeriod개 입력값의 모집단 표준편차.</summary>
    class function StdDev(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    // === 추세 ===
    /// <summary>+DI와 −DI의 절대 차이를 두 값의 합으로 나눈 백분율(DX)의 Wilder 평활값.</summary>
    /// <remarks>주의: 초기 합산 이후 고가 상승폭과 저가 하락폭이 같은 양수인 봉은 하락 방향 이동량에 반영.</remarks>
    class function ADX(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;

    // === 거래량 ===
    /// <summary>0에서 시작해 종가가 오르면 해당 봉의 거래량을 더하고 내리면 빼는 누적 시계열.</summary>
    class function OBV(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>대표가격의 상승·하락에 따라 분류한 대표가격 × 거래량의 기간별 합계 비율을 0~100으로 환산.</summary>
    class function MFI(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>봉별 고저 범위에서 종가 위치를 −1~1로 환산한 뒤 거래량으로 가중한 기간 평균.</summary>
    class function CMF(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   VWMA — Volume Weighted MA.
    /// </summary>
    class function VWMA(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   NATR — Normalized ATR (%).
    /// </summary>
    class function NATR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   PVO — Percentage Volume Oscillator.
    /// </summary>
    class function PVO(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray; static;

    // === 추가 모멘텀 ===
    /// <summary>
    ///   RVI — Relative Vigor Index + Signal.
    /// </summary>
    class procedure RVI(ABarStore: TStockBars; APeriod: Integer;
      out ARVI, ASignal: TStockDoubleArray); static;
    /// <summary>
    ///   TII — Trend Intensity Index.
    /// </summary>
    class function TII(const ACloses: TStockDoubleArray;
      AMajor, AMinor: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   DeMarker — Tom DeMark Indicator ∈ [0,1].
    /// </summary>
    class function DeMarker(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Center of Gravity (Ehlers).
    /// </summary>
    class function CenterOfGravity(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   CFO — Chande Forecast Oscillator.
    /// </summary>
    class function CFO(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Chande Kroll Stop — LongStop/ShortStop ATR 기반.
    /// </summary>
    class procedure ChandeKrollStop(ABarStore: TStockBars;
      APeriod: Integer; AMult: Double; AStopPeriod: Integer;
      out ALongStop, AShortStop: TStockDoubleArray); static;
    /// <summary>
    ///   VHF — Vertical Horizontal Filter. 추세/횡보 판별.
    /// </summary>
    class function VHF(const ACloses: TStockDoubleArray;
      APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   PGO — Pretty Good Oscillator.
    /// </summary>
    class function PGO(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Cyber Cycle (Ehlers).
    /// </summary>
    class function CyberCycle(const ACloses: TStockDoubleArray;
      AAlpha: Double = 0.07): TStockDoubleArray; static;
    /// <summary>
    ///   TMF — Twiggs Money Flow.
    /// </summary>
    class function TMF(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   TVI — Trade Volume Index.
    /// </summary>
    class function TVI(ABarStore: TStockBars; AMinTick: Double = 0.5): TStockDoubleArray; static;
    /// <summary>
    ///   Heikin-Ashi OHLC 4 라인.
    /// </summary>
    class procedure HeikinAshi(ABarStore: TStockBars;
      out AOpen, AHigh, ALow, AClose: TStockDoubleArray); static;

    // === 한국형 ===
    /// <summary>
    ///   이격도 (Disparity) = Close / SMA(period) * 100.
    /// </summary>
    class function Disparity(const ACloses: TStockDoubleArray; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   투자심리도 = 최근 N일 중 상승일 비율 * 100.
    /// </summary>
    class function PsychologicalLine(const ACloses: TStockDoubleArray; APeriod: Integer = 12): TStockDoubleArray; static;
    /// <summary>
    ///   VR (Volume Ratio) = (상승일거래량+동일거래량/2) / (하락일거래량+동일거래량/2) * 100.
    /// </summary>
    class function VR(ABarStore: TStockBars; APeriod: Integer = 26): TStockDoubleArray; static;
    /// <summary>
    ///   Envelope = SMA ± SMA*pct.
    /// </summary>
    class procedure Envelope(const ACloses: TStockDoubleArray; APeriod: Integer; APct: Double;
      out AUpper, AMid, ALower: TStockDoubleArray); static;

    // === 추가 ===
    /// <summary>
    ///   일목균형표 — Tenkan, Kijun, SenkouA, SenkouB, Chikou.
    ///   표준 (9, 26, 52). SenkouA/B는 26봉 미래로 이동, Chikou는 26봉 과거.
    /// </summary>
    class procedure Ichimoku(ABarStore: TStockBars; ATenkan, AKijun, ASenkouB: Integer;
      out ATenkanLine, AKijunLine, ASenkouA, ASenkouBLine, AChikou: TStockDoubleArray); static;
    /// <summary>
    ///   VWAP (Volume Weighted Average Price). 누적 가격*거래량 / 누적 거래량.
    ///   APeriod=0: 전체 누적, APeriod>0: 롤링 윈도우.
    /// </summary>
    class function VWAP(ABarStore: TStockBars; APeriod: Integer = 0): TStockDoubleArray; static;
    /// <summary>
    ///   Parabolic SAR.
    /// </summary>
    class function ParabolicSAR(ABarStore: TStockBars; AAccel: Double = 0.02;
      AMaxAccel: Double = 0.2): TStockDoubleArray; static;

    /// <summary>
    ///   Aroon — Up과 Down 두 라인.
    /// </summary>
    class procedure Aroon(ABarStore: TStockBars; APeriod: Integer;
      out AUp, ADown: TStockDoubleArray); static;
    /// <summary>
    ///   TSI (True Strength Index).
    /// </summary>
    class function TSI(const ACloses: TStockDoubleArray; ALong, AShort: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Keltner Channel — EMA 중심선 + ATR×Mult 상하단.
    /// </summary>
    class procedure KeltnerChannel(ABarStore: TStockBars; APeriod, AAtrPeriod: Integer;
      AMult: Double; out AUpper, AMid, ALower: TStockDoubleArray); static;
    /// <summary>
    ///   Donchian Channel — N봉 최고가/최저가.
    /// </summary>
    class procedure DonchianChannel(ABarStore: TStockBars; APeriod: Integer;
      out AUpper, AMid, ALower: TStockDoubleArray); static;
    /// <summary>
    ///   한국 일봉 가격제한 — 직전 봉 종가 ±30% 상/하한가.
    /// </summary>
    class procedure PriceLimit(ABarStore: TStockBars;
      out AUpper, ALower: TStockDoubleArray); static;
    /// <summary>
    ///   Supertrend.
    /// </summary>
    class function Supertrend(ABarStore: TStockBars; APeriod: Integer;
      AMult: Double): TStockDoubleArray; static;

    /// <summary>
    ///   StochRSI %K, %D.
    /// </summary>
    class procedure StochasticRSI(const ACloses: TStockDoubleArray;
      ARSIPeriod, AStochPeriod, AKSmooth, ADSmooth: Integer;
      out AK, AD: TStockDoubleArray); static;
    /// <summary>
    ///   TRIX = 1차도함수의 트리플 EMA.
    /// </summary>
    class function TRIX(const ACloses: TStockDoubleArray; APeriod: Integer = 15): TStockDoubleArray; static;
    /// <summary>
    ///   A/D Line (Accumulation/Distribution).
    /// </summary>
    class function ADLine(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   ZigZag — 가격 변동 임계 percent 이상일 때만 피봇.
    /// </summary>
    class function ZigZag(ABarStore: TStockBars; APct: Double = 5): TStockDoubleArray; static;

    // === 추가 모멘텀 ===
    /// <summary>
    ///   Awesome Oscillator = SMA(midpoint, 5) - SMA(midpoint, 34).
    /// </summary>
    class function AwesomeOscillator(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Ultimate Oscillator (Larry Williams).
    /// </summary>
    class function UltimateOscillator(ABarStore: TStockBars;
      AP1: Integer = 7; AP2: Integer = 14; AP3: Integer = 28): TStockDoubleArray; static;
    /// <summary>
    ///   Klinger Oscillator (Volume Force EMA34 - EMA55).
    /// </summary>
    class function KlingerOscillator(ABarStore: TStockBars;
      AFast: Integer = 34; ASlow: Integer = 55): TStockDoubleArray; static;
    /// <summary>
    ///   Chaikin Oscillator = EMA(ADL, 3) - EMA(ADL, 10).
    /// </summary>
    class function ChaikinOscillator(ABarStore: TStockBars;
      AFast: Integer = 3; ASlow: Integer = 10): TStockDoubleArray; static;
    /// <summary>
    ///   Detrended Price Oscillator.
    /// </summary>
    class function DPO(const ACloses: TStockDoubleArray; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   Coppock Curve = WMA10(ROC14 + ROC11).
    /// </summary>
    class function CoppockCurve(const ACloses: TStockDoubleArray): TStockDoubleArray; static;

    // === 추가 추세 ===
    /// <summary>
    ///   Vortex VI+ / VI-.
    /// </summary>
    class procedure Vortex(ABarStore: TStockBars; APeriod: Integer;
      out APlus, AMinus: TStockDoubleArray); static;
    /// <summary>
    ///   Mass Index — 변동성 기반.
    /// </summary>
    class function MassIndex(ABarStore: TStockBars;
      AEmaPeriod: Integer = 9; ASumPeriod: Integer = 25): TStockDoubleArray; static;
    /// <summary>
    ///   +DI / -DI (ADX 보조).
    /// </summary>
    class procedure DMI(ABarStore: TStockBars; APeriod: Integer;
      out APlusDI, AMinusDI: TStockDoubleArray); static;
    /// <summary>
    ///   KAMA — Kaufman's Adaptive MA.
    /// </summary>
    class function KAMA(const ACloses: TStockDoubleArray; APeriod: Integer = 10): TStockDoubleArray; static;
    /// <summary>
    ///   Hull MA = WMA(2*WMA(P/2) - WMA(P), Sqrt(P)).
    /// </summary>
    class function HullMA(const ACloses: TStockDoubleArray; APeriod: Integer = 16): TStockDoubleArray; static;
    /// <summary>
    ///   Linear Regression — N봉 회귀선의 마지막 점.
    /// </summary>
    class function LinearRegression(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray; static;

    // === 추가 거래량 ===
    /// <summary>
    ///   Force Index = (Close - PrevClose) * Volume, EMA(period).
    /// </summary>
    class function ForceIndex(ABarStore: TStockBars; APeriod: Integer = 13): TStockDoubleArray; static;
    /// <summary>
    ///   Ease of Movement.
    /// </summary>
    class function EaseOfMovement(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Negative Volume Index.
    /// </summary>
    class function NVI(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Positive Volume Index.
    /// </summary>
    class function PVI(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Price Volume Trend.
    /// </summary>
    class function PVT(ABarStore: TStockBars): TStockDoubleArray; static;

    // === 추가 변동성 ===
    /// <summary>
    ///   Historical Volatility (연환산 N=252).
    /// </summary>
    class function HistoricalVolatility(const ACloses: TStockDoubleArray;
      APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   Chaikin Volatility.
    /// </summary>
    class function ChaikinVolatility(ABarStore: TStockBars;
      APeriod: Integer = 10; AROCPeriod: Integer = 10): TStockDoubleArray; static;

    // === 한국 HTS 고유 ===
    /// <summary>
    ///   Pivot Points (Standard, Classic): PP / R1 R2 S1 S2. {lint:keep}
    /// </summary>
    class procedure PivotPoints(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;
    /// <summary>
    ///   Elder Ray Bull Power = High - EMA(close, 13).
    /// </summary>
    class function ElderRayBull(ABarStore: TStockBars; APeriod: Integer = 13): TStockDoubleArray; static;
    /// <summary>
    ///   Elder Ray Bear Power = Low - EMA(close, 13).
    /// </summary>
    class function ElderRayBear(ABarStore: TStockBars; APeriod: Integer = 13): TStockDoubleArray; static;
    /// <summary>
    ///   Williams Alligator (Jaw/Teeth/Lips).
    /// </summary>
    class procedure WilliamsAlligator(ABarStore: TStockBars;
      out AJaw, ATeeth, ALips: TStockDoubleArray); static;
    /// <summary>
    ///   Choppiness Index — 횡보장 판별.
    /// </summary>
    class function ChoppinessIndex(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   거래량파워 (한국 HTS): 양봉 거래량 합 / 음봉 거래량 합 * 100.
    /// </summary>
    class function VolumePower(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   임의 시계열에 CCI 적용 — 가격 외에 체결강도 등에도 적용 가능한 일반화 버전.
    ///   CCI = (Input - SMA(Input, N)) / (0.015 × MAD(Input, N)).
    /// </summary>
    class function CCIOfSeries(const AInput: TStockDoubleArray;
      APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   체결강도 CCI — VolumePower 위에 CCI 적용한 합성 지표.
    ///   AVPPeriod = VolumePower 슬라이딩 윈도우, ACCIPeriod = CCI 윈도우.
    ///   매수/매도 모멘텀의 평소 흐름 대비 극단성 측정.
    /// </summary>
    class function VolumePowerCCI(ABarStore: TStockBars;
      AVPPeriod: Integer = 5; ACCIPeriod: Integer = 20): TStockDoubleArray; static;

    // === 고급 지표 10종 ===
    /// <summary>
    ///   Fisher Transform.
    /// </summary>
    class function FisherTransform(ABarStore: TStockBars; APeriod: Integer = 9): TStockDoubleArray; static;
    /// <summary>
    ///   Wave Trend (LazyBear).
    /// </summary>
    class procedure WaveTrend(ABarStore: TStockBars; AN1, AN2: Integer;
      out AWT1, AWT2: TStockDoubleArray); static;
    /// <summary>
    ///   Schaff Trend Cycle.
    /// </summary>
    class function SchaffTC(const ACloses: TStockDoubleArray;
      AFast, ASlow, ACycle: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Connors RSI = (RSI(close,3) + RSI(streak,2) + percentRank(roc,100)) / 3.
    /// </summary>
    class function ConnorsRSI(const ACloses: TStockDoubleArray;
      ARSIPeriod, AStreakPeriod, ARankPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Squeeze Momentum (Bollinger Bands inside Keltner).
    /// </summary>
    class function SqueezeMomentum(ABarStore: TStockBars; ABBPeriod: Integer = 20;
      ABBStd: Double = 2; AKCPeriod: Integer = 20; AKCMult: Double = 1.5): TStockDoubleArray; static;
    /// <summary>
    ///   Elder Impulse (Bull/Bear/Neutral as numeric).
    /// </summary>
    class function ElderImpulse(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Pivot Points Camarilla — H/L/C 기반 R1~R4, S1~S4 중 R1, S1만. {lint:keep}
    /// </summary>
    class procedure PivotPointsCamarilla(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;
    /// <summary>
    ///   Pivot Points Woodie.
    /// </summary>
    class procedure PivotPointsWoodie(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;
    /// <summary>
    ///   Pivot Points Fibonacci (PP ± 0.382/0.618 × range).
    /// </summary>
    class procedure PivotPointsFibonacci(ABarStore: TStockBars;
      out APP, AR1, AR2, AS1, AS2: TStockDoubleArray); static;
    /// <summary>
    ///   McGinley Dynamic.
    /// </summary>
    class function McGinleyDynamic(const ACloses: TStockDoubleArray; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Volume Profile — 가격대별 거래량 분포.
    ///   APriceBuckets는 ABuckets+1개의 가격 경계, AVolumes는 ABuckets개의 누적 거래량.
    /// </summary>
    class procedure VolumeProfile(ABarStore: TStockBars; ABuckets: Integer;
      out APriceBuckets: TArray<Double>; out AVolumes: TStockDoubleArray); static;

    // === 추가 15종 ===
    /// <summary>
    ///   Bollinger %B = (Close - Lower) / (Upper - Lower).
    /// </summary>
    class function BollingerPctB(const ACloses: TStockDoubleArray;
      APeriod: Integer = 20; AStdDev: Double = 2): TStockDoubleArray; static;
    /// <summary>
    ///   Bollinger Bandwidth = (Upper - Lower) / Mid * 100.
    /// </summary>
    class function BollingerBandwidth(const ACloses: TStockDoubleArray;
      APeriod: Integer = 20; AStdDev: Double = 2): TStockDoubleArray; static;
    /// <summary>
    ///   Aroon Oscillator = Aroon Up - Aroon Down.
    /// </summary>
    class function AroonOscillator(ABarStore: TStockBars; APeriod: Integer = 25): TStockDoubleArray; static;
    /// <summary>
    ///   Stochastic Slow %K, %D — 일반 Stochastic %K를 SMA로 평활.
    /// </summary>
    class procedure StochasticSlow(ABarStore: TStockBars; APeriodK, ASlow, APeriodD: Integer;
      out AK, AD: TStockDoubleArray); static;
    /// <summary>
    ///   PPO (Percentage Price Oscillator) = MACD%.
    /// </summary>
    class procedure PPO(const ACloses: TStockDoubleArray; AFast, ASlow, ASignal: Integer;
      out APPO, ASig, AHist: TStockDoubleArray); static;
    /// <summary>
    ///   Volume Oscillator = (Vol EMA short - Vol EMA long) / Vol EMA long * 100.
    /// </summary>
    class function VolumeOscillator(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Stochastic Momentum Index.
    /// </summary>
    class function SMI(ABarStore: TStockBars; APeriod, ASmoothK, ASmoothD: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Ulcer Index — 변동성 지표.
    /// </summary>
    class function UlcerIndex(const ACloses: TStockDoubleArray; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Median Price = (High + Low) / 2.
    /// </summary>
    class function MedianPrice(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Typical Price = (High + Low + Close) / 3.
    /// </summary>
    class function TypicalPrice(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Weighted Close = (High + Low + 2*Close) / 4.
    /// </summary>
    class function WeightedClose(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   MACD Histogram (signal line 차이만).
    /// </summary>
    class function MACDHist(const ACloses: TStockDoubleArray;
      AFast, ASlow, ASignal: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Price Channel — N봉 최고가/최저가 (Donchian과 동일하나 단일 라인 추출용).
    /// </summary>
    class function PriceChannelHigh(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>현재 봉을 포함한 최근 APeriod봉의 최저가로 이은 하단선. 기간을 채우기 전에는 NaN.</summary>
    class function PriceChannelLow(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   Volume Ratio = 현재 거래량 / 평균 거래량 (한국 HTS).
    /// </summary>
    class function VolumeRatio(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   52주 (또는 N봉) 신고가/신저가 위치 — 0~100%.
    /// </summary>
    class function HighLowPosition(ABarStore: TStockBars; APeriod: Integer = 252): TStockDoubleArray; static;

    // === 한국 HTS 변형 13종 ===
    /// <summary>
    ///   PRR (Price Range Ratio) = (Close - Low) / (High - Low). 봉 내 종가 위치.
    /// </summary>
    class function PRR(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   DMI Oscillator = +DI - -DI.
    /// </summary>
    class function DMIOscillator(ABarStore: TStockBars; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   Donchian Width = (Upper - Lower) / Mid * 100.
    /// </summary>
    class function DonchianWidth(ABarStore: TStockBars; APeriod: Integer = 20): TStockDoubleArray; static;
    /// <summary>
    ///   RSI Cutler — 평활법 차이 (지수가 아닌 단순 평균).
    /// </summary>
    class function RSICutler(const ACloses: TStockDoubleArray; APeriod: Integer = 14): TStockDoubleArray; static;
    /// <summary>
    ///   MA 정배열 시그널 — 4개 MA가 단기→장기 정렬 시 +1, 역배열 -1.
    /// </summary>
    class function MAAlignment(const ACloses: TStockDoubleArray;
      P1, P2, P3, P4: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Bull Volume — 상승봉의 거래량.
    /// </summary>
    class function BullVolume(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   Bear Volume — 하락봉의 거래량.
    /// </summary>
    class function BearVolume(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>
    ///   그랜빌 8가지 매매 시그널 — 1~8(매수), -1~-8(매도), 0(없음).
    /// </summary>
    class function GranvilleSignal(const ACloses: TStockDoubleArray; AMAPeriod: Integer = 200): TStockDoubleArray; static;
    /// <summary>
    ///   OBV Signal Line (OBV + EMA).
    /// </summary>
    class procedure OBVSignal(ABarStore: TStockBars; APeriod: Integer;
      out AOBV, ASignal: TStockDoubleArray); static;
    /// <summary>
    ///   Bollinger Bandwidth Percentile — N봉 내 BBW의 백분위.
    /// </summary>
    class function BBWidthPercentile(const ACloses: TStockDoubleArray;
      APeriod, AStdPeriod: Integer; AStdDev: Double): TStockDoubleArray; static;
    /// <summary>
    ///   시간이격도 — 단기 SMA / 장기 SMA * 100.
    /// </summary>
    class function TimeDisparity(const ACloses: TStockDoubleArray;
      AShortPeriod, ALongPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   Disparity ROC — 이격도 변화율.
    /// </summary>
    class function DisparityROC(const ACloses: TStockDoubleArray;
      ADispPeriod, AROCPeriod: Integer): TStockDoubleArray; static;
    /// <summary>
    ///   CCV (Close Change Velocity) — 종가 변화의 속도(2차 도함수).
    /// </summary>
    class function CCV(const ACloses: TStockDoubleArray; APeriod: Integer = 5): TStockDoubleArray; static;
  end;

implementation

{$REGION 'uses'}
uses
  Stock.Indicators.Calc.Korean,
  Stock.Indicators.Calc.Momentum,
  Stock.Indicators.Calc.Volatility,
  Stock.Indicators.Calc.Prices,
  Stock.Indicators.Calc.Volume,
  Stock.Indicators.Calc.Trend,
  Stock.Indicators.Calc.Overlap;
{$ENDREGION}

{ TStockIndicatorCalc }

// 가격 시리즈 — TStockIndCalcPrices 으로 분리 (Phase 3)
{$REGION 'TStockIndicatorCalc'}
class function TStockIndicatorCalc.Closes(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcPrices.Closes(ABarStore);
end;

class function TStockIndicatorCalc.Highs(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcPrices.Highs(ABarStore);
end;

class function TStockIndicatorCalc.Lows(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcPrices.Lows(ABarStore);
end;

class function TStockIndicatorCalc.Volumes(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcPrices.Volumes(ABarStore);
end;

class function TStockIndicatorCalc.TypicalPrices(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcPrices.TypicalPrices(ABarStore);
end;

// 모멘텀 — TStockIndCalcMomentum 으로 분리 (Phase 3)
class function TStockIndicatorCalc.RSI(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.RSI(ACloses, APeriod);
end;

// 추세 — TStockIndCalcTrend 으로 분리 (Phase 3)
class procedure TStockIndicatorCalc.MACD(const ACloses: TStockDoubleArray;
  AFast, ASlow, ASignal: Integer; out AMACD, ASig, AHist: TStockDoubleArray);
begin
  TStockIndCalcTrend.MACD(ACloses, AFast, ASlow, ASignal, AMACD, ASig, AHist);
end;

class procedure TStockIndicatorCalc.Stochastic(ABarStore: TStockBars; APeriodK, APeriodD: Integer;
  out APctK, APctD: TStockDoubleArray);
begin
  TStockIndCalcMomentum.Stochastic(ABarStore, APeriodK, APeriodD, APctK, APctD);
end;

class function TStockIndicatorCalc.CCI(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CCIFromTP(TypicalPrices(ABarStore), APeriod);
end;

class function TStockIndicatorCalc.ROC(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.ROC(ACloses, APeriod);
end;

class function TStockIndicatorCalc.WilliamsR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.WilliamsR(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.Momentum(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.Momentum(ACloses, APeriod);
end;

class function TStockIndicatorCalc.RMI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AMomPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.RMI(ACloses, ARSIPeriod, AMomPeriod);
end;

class function TStockIndicatorCalc.PriceOscillator(const ACloses: TStockDoubleArray;
  AShort, ALong: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.PriceOscillator(ACloses, AShort, ALong);
end;

class procedure TStockIndicatorCalc.ABRatio(ABarStore: TStockBars; APeriod: Integer;
  out AA, AB: TStockDoubleArray);
begin
  TStockIndCalcKorean.ABRatio(ABarStore, APeriod, AA, AB);
end;

class function TStockIndicatorCalc.LowChange(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.LowChange(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.HighChange(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.HighChange(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.CMO(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CMO(ACloses, APeriod);
end;

// 변동성 — TStockIndCalcVolatility 으로 분리 (Phase 3)
class function TStockIndicatorCalc.ATR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.ATR(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.StdDev(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.StdDev(AValues, APeriod);
end;

class procedure TStockIndicatorCalc.BollingerBands(const ACloses: TStockDoubleArray;
  APeriod: Integer; AStdDev: Double; out AUpper, AMid, ALower: TStockDoubleArray);
begin
  TStockIndCalcVolatility.BollingerBands(ACloses, APeriod, AStdDev, AUpper, AMid, ALower);
end;

class function TStockIndicatorCalc.ADX(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.ADX(ABarStore, APeriod);
end;

// 거래량 — TStockIndCalcVolume 으로 분리 (Phase 3)
class function TStockIndicatorCalc.OBV(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.OBV(ABarStore);
end;

class function TStockIndicatorCalc.MFI(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.MFIFromTP(ABarStore, TypicalPrices(ABarStore), APeriod);
end;

class function TStockIndicatorCalc.CMF(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.CMF(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.VWMA(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.VWMA(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.NATR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.NATR(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.PVO(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.PVO(ABarStore, AFast, ASlow);
end;

class procedure TStockIndicatorCalc.RVI(ABarStore: TStockBars; APeriod: Integer;
  out ARVI, ASignal: TStockDoubleArray);
begin
  TStockIndCalcMomentum.RVI(ABarStore, APeriod, ARVI, ASignal);
end;

class function TStockIndicatorCalc.TII(const ACloses: TStockDoubleArray;
  AMajor, AMinor: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.TII(ACloses, AMajor, AMinor);
end;

class function TStockIndicatorCalc.DeMarker(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.DeMarker(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.CenterOfGravity(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CenterOfGravity(ACloses, APeriod);
end;

class function TStockIndicatorCalc.CFO(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CFO(ACloses, APeriod);
end;

class procedure TStockIndicatorCalc.ChandeKrollStop(ABarStore: TStockBars;
  APeriod: Integer; AMult: Double; AStopPeriod: Integer;
  out ALongStop, AShortStop: TStockDoubleArray);
begin
  TStockIndCalcTrend.ChandeKrollStop(ABarStore, APeriod, AMult, AStopPeriod,
    ALongStop, AShortStop);
end;

class function TStockIndicatorCalc.VHF(const ACloses: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.VHF(ACloses, APeriod);
end;

class function TStockIndicatorCalc.PGO(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.PGO(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.CyberCycle(const ACloses: TStockDoubleArray;
  AAlpha: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CyberCycle(ACloses, AAlpha);
end;

class function TStockIndicatorCalc.TMF(ABarStore: TStockBars;
  APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.TMF(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.TVI(ABarStore: TStockBars;
  AMinTick: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.TVI(ABarStore, AMinTick);
end;

class procedure TStockIndicatorCalc.HeikinAshi(ABarStore: TStockBars;
  out AOpen, AHigh, ALow, AClose: TStockDoubleArray);
begin
  TStockIndCalcOverlap.HeikinAshi(ABarStore, AOpen, AHigh, ALow, AClose);
end;

// 한국 시장 지표 — TStockIndCalcKorean 으로 분리 (Phase 3 마이크로 분할 시작)
class function TStockIndicatorCalc.Disparity(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.Disparity(ACloses, APeriod);
end;

class function TStockIndicatorCalc.PsychologicalLine(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.PsychologicalLine(ACloses, APeriod);
end;

class function TStockIndicatorCalc.VR(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.VR(ABarStore, APeriod);
end;

class procedure TStockIndicatorCalc.Envelope(const ACloses: TStockDoubleArray; APeriod: Integer; APct: Double;
  out AUpper, AMid, ALower: TStockDoubleArray);
begin
  TStockIndCalcOverlap.Envelope(ACloses, APeriod, APct, AUpper, AMid, ALower);
end;

class procedure TStockIndicatorCalc.Ichimoku(ABarStore: TStockBars; ATenkan, AKijun, ASenkouB: Integer;
  out ATenkanLine, AKijunLine, ASenkouA, ASenkouBLine, AChikou: TStockDoubleArray);
begin
  TStockIndCalcTrend.Ichimoku(ABarStore, ATenkan, AKijun, ASenkouB,
    ATenkanLine, AKijunLine, ASenkouA, ASenkouBLine, AChikou);
end;

class function TStockIndicatorCalc.VWAP(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.VWAP(ABarStore, APeriod);
end;

class procedure TStockIndicatorCalc.StochasticRSI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AStochPeriod, AKSmooth, ADSmooth: Integer;
  out AK, AD: TStockDoubleArray);
begin
  TStockIndCalcMomentum.StochasticRSI(ACloses, ARSIPeriod, AStochPeriod, AKSmooth, ADSmooth, AK, AD);
end;

class function TStockIndicatorCalc.TRIX(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.TRIX(ACloses, APeriod);
end;

class function TStockIndicatorCalc.ADLine(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.ADLine(ABarStore);
end;

class function TStockIndicatorCalc.ZigZag(ABarStore: TStockBars; APct: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.ZigZag(ABarStore, APct);
end;

class function TStockIndicatorCalc.AwesomeOscillator(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.AwesomeOscillator(ABarStore);
end;

class function TStockIndicatorCalc.UltimateOscillator(ABarStore: TStockBars;
  AP1, AP2, AP3: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.UltimateOscillator(ABarStore, AP1, AP2, AP3);
end;

class function TStockIndicatorCalc.KlingerOscillator(ABarStore: TStockBars;
  AFast, ASlow: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.KlingerOscillator(ABarStore, AFast, ASlow);
end;

class function TStockIndicatorCalc.ChaikinOscillator(ABarStore: TStockBars;
  AFast, ASlow: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.ChaikinOscillator(ABarStore, AFast, ASlow);
end;

class function TStockIndicatorCalc.DPO(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.DPO(ACloses, APeriod);
end;

class function TStockIndicatorCalc.CoppockCurve(const ACloses: TStockDoubleArray): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CoppockCurve(ACloses);
end;

class procedure TStockIndicatorCalc.Vortex(ABarStore: TStockBars; APeriod: Integer;
  out APlus, AMinus: TStockDoubleArray);
begin
  TStockIndCalcTrend.Vortex(ABarStore, APeriod, APlus, AMinus);
end;

class function TStockIndicatorCalc.MassIndex(ABarStore: TStockBars;
  AEmaPeriod, ASumPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.MassIndex(ABarStore, AEmaPeriod, ASumPeriod);
end;

class procedure TStockIndicatorCalc.DMI(ABarStore: TStockBars; APeriod: Integer;
  out APlusDI, AMinusDI: TStockDoubleArray);
begin
  TStockIndCalcTrend.DMI(ABarStore, APeriod, APlusDI, AMinusDI);
end;

class function TStockIndicatorCalc.KAMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.KAMA(ACloses, APeriod);
end;

class function TStockIndicatorCalc.HullMA(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.HullMA(ACloses, APeriod);
end;

class function TStockIndicatorCalc.LinearRegression(const AValues: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.LinearRegression(AValues, APeriod);
end;

class function TStockIndicatorCalc.ForceIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.ForceIndex(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.EaseOfMovement(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.EaseOfMovement(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.NVI(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.NVI(ABarStore);
end;

class function TStockIndicatorCalc.PVI(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.PVI(ABarStore);
end;

class function TStockIndicatorCalc.PVT(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.PVT(ABarStore);
end;

class function TStockIndicatorCalc.HistoricalVolatility(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.HistoricalVolatility(ACloses, APeriod);
end;

class function TStockIndicatorCalc.ChaikinVolatility(ABarStore: TStockBars;
  APeriod, AROCPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.ChaikinVolatility(ABarStore, APeriod, AROCPeriod);
end;

class procedure TStockIndicatorCalc.PivotPoints(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
begin
  TStockIndCalcOverlap.PivotPoints(ABarStore, APP, AR1, AR2, AS1, AS2);
end;

class function TStockIndicatorCalc.ElderRayBull(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.ElderRayBull(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.ElderRayBear(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.ElderRayBear(ABarStore, APeriod);
end;

class procedure TStockIndicatorCalc.WilliamsAlligator(ABarStore: TStockBars;
  out AJaw, ATeeth, ALips: TStockDoubleArray);
begin
  TStockIndCalcTrend.WilliamsAlligator(ABarStore, AJaw, ATeeth, ALips);
end;

class function TStockIndicatorCalc.ChoppinessIndex(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.ChoppinessIndex(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.VolumePower(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.VolumePower(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.CCIOfSeries(const AInput: TStockDoubleArray;
  APeriod: Integer): TStockDoubleArray;
begin
  // CCIFromTP 는 입력 시계열 의미와 무관 (가격/체결강도/MA 출력 등 무엇이든 적용 가능).
  Result := TStockIndCalcMomentum.CCIFromTP(AInput, APeriod);
end;

class function TStockIndicatorCalc.VolumePowerCCI(ABarStore: TStockBars;
  AVPPeriod, ACCIPeriod: Integer): TStockDoubleArray;
var
  LVP: TStockDoubleArray;
begin
  LVP := TStockIndCalcKorean.VolumePower(ABarStore, AVPPeriod);
  Result := TStockIndCalcMomentum.CCIFromTP(LVP, ACCIPeriod);
end;

class procedure TStockIndicatorCalc.Aroon(ABarStore: TStockBars; APeriod: Integer;
  out AUp, ADown: TStockDoubleArray);
begin
  TStockIndCalcTrend.Aroon(ABarStore, APeriod, AUp, ADown);
end;

class function TStockIndicatorCalc.TSI(const ACloses: TStockDoubleArray; ALong, AShort: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.TSI(ACloses, ALong, AShort);
end;

class procedure TStockIndicatorCalc.KeltnerChannel(ABarStore: TStockBars; APeriod, AAtrPeriod: Integer;
  AMult: Double; out AUpper, AMid, ALower: TStockDoubleArray);
begin
  TStockIndCalcOverlap.KeltnerChannel(ABarStore, APeriod, AAtrPeriod, AMult, AUpper, AMid, ALower);
end;

class procedure TStockIndicatorCalc.DonchianChannel(ABarStore: TStockBars; APeriod: Integer;
  out AUpper, AMid, ALower: TStockDoubleArray);
begin
  TStockIndCalcOverlap.DonchianChannel(ABarStore, APeriod, AUpper, AMid, ALower);
end;

class procedure TStockIndicatorCalc.PriceLimit(ABarStore: TStockBars;
  out AUpper, ALower: TStockDoubleArray);
begin
  TStockIndCalcOverlap.PriceLimit(ABarStore, AUpper, ALower);
end;

class function TStockIndicatorCalc.Supertrend(ABarStore: TStockBars; APeriod: Integer;
  AMult: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.Supertrend(ABarStore, APeriod, AMult);
end;

class function TStockIndicatorCalc.ParabolicSAR(ABarStore: TStockBars; AAccel, AMaxAccel: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.ParabolicSAR(ABarStore, AAccel, AMaxAccel);
end;

class function TStockIndicatorCalc.FisherTransform(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.FisherTransform(ABarStore, APeriod);
end;

class procedure TStockIndicatorCalc.WaveTrend(ABarStore: TStockBars; AN1, AN2: Integer;
  out AWT1, AWT2: TStockDoubleArray);
begin
  TStockIndCalcMomentum.WaveTrend(ABarStore, AN1, AN2, AWT1, AWT2);
end;

class function TStockIndicatorCalc.SchaffTC(const ACloses: TStockDoubleArray;
  AFast, ASlow, ACycle: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.SchaffTC(ACloses, AFast, ASlow, ACycle);
end;

class function TStockIndicatorCalc.ConnorsRSI(const ACloses: TStockDoubleArray;
  ARSIPeriod, AStreakPeriod, ARankPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.ConnorsRSI(ACloses, ARSIPeriod, AStreakPeriod, ARankPeriod);
end;

class function TStockIndicatorCalc.SqueezeMomentum(ABarStore: TStockBars; ABBPeriod: Integer;
  ABBStd: Double; AKCPeriod: Integer; AKCMult: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.SqueezeMomentum(ABarStore, ABBPeriod, ABBStd, AKCPeriod, AKCMult);
end;

class function TStockIndicatorCalc.ElderImpulse(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.ElderImpulse(ABarStore);
end;

class procedure TStockIndicatorCalc.PivotPointsCamarilla(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
begin
  TStockIndCalcOverlap.PivotPointsCamarilla(ABarStore, APP, AR1, AR2, AS1, AS2);
end;

class procedure TStockIndicatorCalc.PivotPointsWoodie(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
begin
  TStockIndCalcOverlap.PivotPointsWoodie(ABarStore, APP, AR1, AR2, AS1, AS2);
end;

class procedure TStockIndicatorCalc.PivotPointsFibonacci(ABarStore: TStockBars;
  out APP, AR1, AR2, AS1, AS2: TStockDoubleArray);
begin
  TStockIndCalcOverlap.PivotPointsFibonacci(ABarStore, APP, AR1, AR2, AS1, AS2);
end;

class function TStockIndicatorCalc.McGinleyDynamic(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.McGinleyDynamic(ACloses, APeriod);
end;

class function TStockIndicatorCalc.BollingerPctB(const ACloses: TStockDoubleArray;
  APeriod: Integer; AStdDev: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.BollingerPctB(ACloses, APeriod, AStdDev);
end;

class function TStockIndicatorCalc.BollingerBandwidth(const ACloses: TStockDoubleArray;
  APeriod: Integer; AStdDev: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.BollingerBandwidth(ACloses, APeriod, AStdDev);
end;

class function TStockIndicatorCalc.AroonOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.AroonOscillator(ABarStore, APeriod);
end;

class procedure TStockIndicatorCalc.StochasticSlow(ABarStore: TStockBars; APeriodK, ASlow, APeriodD: Integer;
  out AK, AD: TStockDoubleArray);
begin
  TStockIndCalcMomentum.StochasticSlow(ABarStore, APeriodK, ASlow, APeriodD, AK, AD);
end;

class procedure TStockIndicatorCalc.PPO(const ACloses: TStockDoubleArray; AFast, ASlow, ASignal: Integer;
  out APPO, ASig, AHist: TStockDoubleArray);
begin
  TStockIndCalcMomentum.PPO(ACloses, AFast, ASlow, ASignal, APPO, ASig, AHist);
end;

class function TStockIndicatorCalc.VolumeOscillator(ABarStore: TStockBars; AFast, ASlow: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.VolumeOscillator(ABarStore, AFast, ASlow);
end;

class function TStockIndicatorCalc.SMI(ABarStore: TStockBars; APeriod, ASmoothK, ASmoothD: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.SMI(ABarStore, APeriod, ASmoothK, ASmoothD);
end;

class function TStockIndicatorCalc.UlcerIndex(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.UlcerIndex(ACloses, APeriod);
end;

class function TStockIndicatorCalc.MedianPrice(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.MedianPrice(ABarStore);
end;

class function TStockIndicatorCalc.TypicalPrice(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.TypicalPrice(ABarStore);
end;

class function TStockIndicatorCalc.WeightedClose(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.WeightedClose(ABarStore);
end;

class function TStockIndicatorCalc.MACDHist(const ACloses: TStockDoubleArray;
  AFast, ASlow, ASignal: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.MACDHist(ACloses, AFast, ASlow, ASignal);
end;

class function TStockIndicatorCalc.PriceChannelHigh(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.PriceChannelHigh(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.PriceChannelLow(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcOverlap.PriceChannelLow(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.VolumeRatio(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.VolumeRatio(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.HighLowPosition(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.HighLowPosition(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.PRR(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.PRR(ABarStore);
end;

class function TStockIndicatorCalc.DMIOscillator(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcTrend.DMIOscillator(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.DonchianWidth(ABarStore: TStockBars; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.DonchianWidth(ABarStore, APeriod);
end;

class function TStockIndicatorCalc.RSICutler(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.RSICutler(ACloses, APeriod);
end;

class function TStockIndicatorCalc.MAAlignment(const ACloses: TStockDoubleArray;
  P1, P2, P3, P4: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.MAAlignment(ACloses, P1, P2, P3, P4);
end;

class function TStockIndicatorCalc.BullVolume(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.BullVolume(ABarStore);
end;

class function TStockIndicatorCalc.BearVolume(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := TStockIndCalcVolume.BearVolume(ABarStore);
end;

class function TStockIndicatorCalc.GranvilleSignal(const ACloses: TStockDoubleArray; AMAPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.GranvilleSignal(ACloses, AMAPeriod);
end;

class procedure TStockIndicatorCalc.OBVSignal(ABarStore: TStockBars; APeriod: Integer;
  out AOBV, ASignal: TStockDoubleArray);
begin
  TStockIndCalcVolume.OBVSignal(ABarStore, APeriod, AOBV, ASignal);
end;

class function TStockIndicatorCalc.BBWidthPercentile(const ACloses: TStockDoubleArray;
  APeriod, AStdPeriod: Integer; AStdDev: Double): TStockDoubleArray;
begin
  Result := TStockIndCalcVolatility.BBWidthPercentile(ACloses, APeriod, AStdPeriod, AStdDev);
end;

class function TStockIndicatorCalc.TimeDisparity(const ACloses: TStockDoubleArray;
  AShortPeriod, ALongPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.TimeDisparity(ACloses, AShortPeriod, ALongPeriod);
end;

class function TStockIndicatorCalc.DisparityROC(const ACloses: TStockDoubleArray;
  ADispPeriod, AROCPeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcKorean.DisparityROC(ACloses, ADispPeriod, AROCPeriod);
end;

class function TStockIndicatorCalc.CCV(const ACloses: TStockDoubleArray; APeriod: Integer): TStockDoubleArray;
begin
  Result := TStockIndCalcMomentum.CCV(ACloses, APeriod);
end;

class procedure TStockIndicatorCalc.VolumeProfile(ABarStore: TStockBars; ABuckets: Integer;
  out APriceBuckets: TArray<Double>; out AVolumes: TStockDoubleArray);
begin
  TStockIndCalcVolume.VolumeProfile(ABarStore, ABuckets, APriceBuckets, AVolumes);
end;

{$ENDREGION}

end.
