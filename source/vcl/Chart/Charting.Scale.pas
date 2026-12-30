/// <summary>Scale engine: transforms between data domain ↔ pixel range and computes ticks automatically.
/// linear / log / category scales (date is separate, in Charting.TimeScale).</summary>
unit Charting.Scale;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Types;
{$ENDREGION}

/// <summary>
///   Formats an axis tick value. AMask is a FormatFloat mask ('#,##0', '#,##0.00' and so on; an empty string means
///   the default '#,##0.######'). K/M/B abbreviation with AUnit (divides the value and appends the suffix;
///   cptuAuto chooses by size). Thousands separator ',' and decimal point '.' are fixed.
/// </summary>
function FormatAxisValue(AValue: Double; const AMask: string; AUnit: TChartTickUnit): string;

type
  /// <summary>
  ///   Base of the domain↔pixel transforms. One per axis, built in the pipeline's Scale step.
  ///   The transform coefficients are cached once after SetDomain/SetRange: the Map/Invert hot path only multiplies
  ///   and adds.
  /// </summary>
  TChartScale = class abstract
  private
    FDomainMax: Double;
    FDomainMin: Double;
    FIntegerTicks: Boolean;
    FRangeMax: Single;
    FRangeMin: Single;
  protected
    /// <summary>Where the cache is recomputed after a domain or range change.</summary>
    procedure CacheChanged; virtual;
  public
    /// <summary>Sets the domain (data coordinates). A degenerate domain with AMin=AMax is allowed too.</summary>
    procedure SetDomain(AMin, AMax: Double);
    /// <summary>Sets the pixel range. The Y axis expresses inversion by the order SetRange(bottomPx, topPx).</summary>
    procedure SetRange(APxMin, APxMax: Single);
    /// <summary>Domain value → pixel coordinate.</summary>
    function  Map(AValue: Double): Single; virtual; abstract;
    /// <summary>Pixel coordinate → domain value.</summary>
    function  Invert(APixel: Single): Double; virtual; abstract;
    /// <summary>Computes ticks automatically. ATargetCount is the desired number (the result varies by a few).</summary>
    function  Ticks(ATargetCount: Integer): TArray<TChartTick>; virtual; abstract;
    /// <summary>Extends the domain to tick boundaries (autorange adjustment). Does nothing by default.</summary>
    procedure Nice(ATargetCount: Integer); virtual;

    /// <summary>If True, limits the tick interval to integers (≥1) (meaningful for linear only).</summary>
    property IntegerTicks: Boolean read FIntegerTicks write FIntegerTicks;
    /// <summary>Domain maximum.</summary>
    property DomainMax: Double read FDomainMax;
    /// <summary>Domain minimum.</summary>
    property DomainMin: Double read FDomainMin;
    /// <summary>Pixel range maximum.</summary>
    property RangeMax: Single read FRangeMax;
    /// <summary>Pixel range minimum.</summary>
    property RangeMin: Single read FRangeMin;
  end;

  /// <summary>Continuous linear scale: 1-2-5 nice ticks (d3-compatible thresholds √2/√10/√50).</summary>
  TChartLinearScale = class(TChartScale)
  private
    FDegenerate: Boolean;
    FFactor: Double;
  protected
    procedure CacheChanged; override;
  public
    /// <summary>
    ///   Tick interval compatible with d3.tickIncrement: chooses 1/2/5/10 × 10^n.
    ///   The thresholds are the same as d3: √2, √10, √50.
    /// </summary>
    class function TickStep(AStart, AStop: Double; ACount: Integer): Double;
    /// <summary>Pixel coordinate → domain value (inverse of Map).</summary>
    function  Invert(APixel: Single): Double; override;
    /// <summary>Domain value → pixel coordinate (linear interpolation).</summary>
    function  Map(AValue: Double): Single; override;
    /// <summary>Extends the domain to tick boundaries: the same 2-pass as d3.nice.</summary>
    procedure Nice(ATargetCount: Integer); override;
    /// <summary>Computes 1-2-5 nice ticks.</summary>
    function  Ticks(ATargetCount: Integer): TArray<TChartTick>; override;
  end;

  /// <summary>Logarithmic (common log) scale: decade major ticks + 2..9 minor ticks. Values of 0 or less are
/// NaN.</summary>
  TChartLogScale = class(TChartScale)
  private
    FDegenerate: Boolean;
    FFactor: Double;
    FLogMin: Double;
    FValid: Boolean;
  protected
    procedure CacheChanged; override;
  public
    /// <summary>Pixel coordinate → domain value (inverse log transform).</summary>
    function  Invert(APixel: Single): Double; override;
    /// <summary>Domain value → pixel coordinate (log transform). NaN for 0 or less.</summary>
    function  Map(AValue: Double): Single; override;
    /// <summary>Major ticks = decades (10^n) within the domain. Falls back to linear ticks if there are fewer than 2
    /// decades. Minor ticks = the 2..9 multiples of each decade (no labels).</summary>
    function  Ticks(ATargetCount: Integer): TArray<TChartTick>; override;
  end;

  /// <summary>Category (band) scale: domain [-0.5, N-0.5], ticks at the band centers.</summary>
  TChartCategoryScale = class(TChartLinearScale)
  private
    FCategories: TArray<string>;
    FStride: Integer;
  public
    /// <summary>Pixel width of one band.</summary>
    function  BandWidth: Single;
    /// <summary>Pixel → nearest category index (0-based, clamped to [0, N-1]).</summary>
    function  Invert(APixel: Single): Double; override;
    /// <summary>Sets category labels: the domain is set to [-0.5, N-0.5] automatically.</summary>
    procedure SetCategories(const ALabels: TArray<string>);
    /// <summary>Computes category ticks at the band centers.</summary>
    function  Ticks(ATargetCount: Integer): TArray<TChartTick>; override;
    /// <summary>Every how many categories to put a tick. If 0 (default), thinned to match the target count of
/// Ticks.</summary>
    property Stride: Integer read FStride write FStride;
  end;

/// <summary>Invariant ('.') label of a tick value: the number of digits is derived from the interval, and trailing
/// zeros are removed.</summary>
function FormatTickValue(AValue, AStep: Double): string;

implementation

// Int64 Floor/Ceil — RTL Floor/Ceil 은 Integer 반환이라 큰 오프셋 도메인(epoch 초/밀리초 등)
// 에서 EInvalidOp. Trunc 는 Int64 반환이므로 이를 기반으로 구현.
function Floor64(AValue: Double): Int64;
begin
  Result := Trunc(AValue);
  if (AValue < 0) and (Result <> AValue) then
  begin
    Dec(Result);
  end;
end;

function Ceil64(AValue: Double): Int64;
begin
  Result := Trunc(AValue);
  if (AValue > 0) and (Result <> AValue) then
  begin
    Inc(Result);
  end;
end;

const
  // 픽셀 좌표의 절댓값 상한 — Single 이 담을 수 있는 크기 안쪽.
  MAX_PIXEL = 3.0e38;
  // 이보다 좁은 반폭 도메인은 퇴화로 본다(픽셀/폭 계수가 Double 을 넘친다).
  MIN_HALF_SPAN = 1e-300;

{ 주의: Map 이 Double 을 Single 로 줄일 때 3.4e38 을 넘으면 Inf 가 된다(부동소수 예외를 켠
  호스트에서는 EOverflow 로 그리기가 멎는다). 깊이 줌한 축에 먼 값 하나만 있어도 그 점·막대가
  비유한 좌표가 되어 빠진다. 넘는 값은 부호를 지켜 상한으로 자른다. 입력이 처음부터 NaN·±Inf
  인 값은 그대로 둔다 — 그리는 쪽이 비유한 값으로 알아보고 건너뛴다. }
function ClampPixel(AValue: Double): Single; inline;
begin
  if IsInfinite(AValue) then
  begin
    Result := AValue;
  end
  else
  if AValue > MAX_PIXEL then
  begin
    Result := MAX_PIXEL;
  end
  else
  if AValue < -MAX_PIXEL then
  begin
    Result := -MAX_PIXEL;
  end
  else
  begin
    Result := AValue;
  end;
end;

function FormatTickValue(AValue, AStep: Double): string;
begin
  var LDecimals := 0;
  if (AStep > 0) and (AStep < 1) then
  begin
    LDecimals := Max(0, Ceil(-Log10(AStep) - 1e-9));
  end;

  Result := FloatToStrF(AValue, ffFixed, 15, LDecimals, TFormatSettings.Invariant);
  if LDecimals > 0 then
  begin
    // '1.0' → '1', '0.50' → '0.5' (Plotly/d3 의 trailing zero trim 과 동일)
    Result := Result.TrimRight(['0']).TrimRight(['.']);
  end;
end;

var
  // 천단위 ',' · 소수점 '.' 고정 포맷 세팅 — initialization 에서 1회 구성
  // (틱마다 TFormatSettings 레코드를 재구성하던 비용 제거)
  GAxisFmt: TFormatSettings;

function FormatAxisValue(AValue: Double; const AMask: string; AUnit: TChartTickUnit): string;
begin
  var LDivisor := 1.0;
  var LSuffix := '';
  var LUnit := AUnit;

  // 자동: 절댓값 크기로 K/M/B 선택
  if LUnit = cptuAuto then
  begin
    var LAbs := Abs(AValue);
    if LAbs >= 1.0e9 then
    begin
      LUnit := cptuBillion;
    end
    else
    if LAbs >= 1.0e6 then
    begin
      LUnit := cptuMillion;
    end
    else
    if LAbs >= 1.0e3 then
    begin
      LUnit := cptuThousand;
    end
    else
    begin
      LUnit := cptuNone;
    end;
  end;

  case LUnit of
    cptuThousand:
      begin
        LDivisor := 1.0e3;
        LSuffix := 'K';
      end;
    cptuMillion:
      begin
        LDivisor := 1.0e6;
        LSuffix := 'M';
      end;
    cptuBillion:
      begin
        LDivisor := 1.0e9;
        LSuffix := 'B';
      end;
  end;

  var LMask := AMask;
  if LMask = '' then
  begin
    LMask := '#,##0.######';
  end;

  Result := FormatFloat(LMask, AValue / LDivisor, GAxisFmt) + LSuffix;
end;

{$REGION 'TChartScale'}
procedure TChartScale.CacheChanged;
begin
  // 베이스는 캐시 없음 — 파생 클래스가 재정의
end;

procedure TChartScale.Nice(ATargetCount: Integer);
begin
  // 기본 무동작 — linear 계열이 재정의
end;

procedure TChartScale.SetDomain(AMin, AMax: Double);
begin
  FDomainMin := AMin;
  FDomainMax := AMax;
  CacheChanged;
end;

procedure TChartScale.SetRange(APxMin, APxMax: Single);
begin
  FRangeMin := APxMin;
  FRangeMax := APxMax;
  CacheChanged;
end;
{$ENDREGION}

{$REGION 'TChartLinearScale'}
procedure TChartLinearScale.CacheChanged;
begin
  // 반폭으로 잰다 — ±1e308 양끝이면 DomainMax - DomainMin 이 넘쳐 Inf, 계수가 0 이 된다.
  // 비정규 수 크기의 폭은 계수 계산(픽셀/폭)이 넘치므로 퇴화로 본다.
  var LHalfSpan := DomainMax * 0.5 - DomainMin * 0.5;
  FDegenerate := Abs(LHalfSpan) < MIN_HALF_SPAN;
  if FDegenerate then
  begin
    FFactor := 0;
  end
  else
  begin
    FFactor := ((RangeMax - RangeMin) / LHalfSpan) * 0.5;
  end;
end;

class function TChartLinearScale.TickStep(AStart, AStop: Double; ACount: Integer): Double;
begin
  { 주의: 비유한 도메인(NaN·Inf)이나 넘치는 폭(±1e308 양끝)이면 NaN 을 돌려준다.
    그대로 두면 Floor(Log10(Inf)) 가 Integer 밖 값을 받아 엉뚱한 지수가 된다(부동소수 예외를 켠 호스트에서는 EInvalidOp).
    호출부는 NaN 을 「틱 없음」으로 본다. 넘침을 피하려고 폭은 반씩 나눠 뺀다. }
  if IsNan(AStart) or IsNan(AStop) or IsInfinite(AStart) or IsInfinite(AStop) then
  begin
    Exit(NaN);
  end;

  var LStep0 := Abs(AStop * 0.5 - AStart * 0.5) / Max(1, ACount);
  if LStep0 = 0 then
  begin
    Exit(1);
  end;

  if LStep0 > MaxDouble / 20 then
  begin
    Exit(NaN);   // 10 배 올림(×2 복원 포함)이 넘친다
  end;

  LStep0 := LStep0 * 2;

  var LPower := Floor(Log10(LStep0));
  var LBase := IntPower(10.0, LPower);
  var LError := LStep0 / LBase;

  // d3.tickIncrement 임계값: √50 ≈ 7.07, √10 ≈ 3.16, √2 ≈ 1.41
  if LError >= Sqrt(50) then
  begin
    Result := 10 * LBase;
  end
  else
  if LError >= Sqrt(10) then
  begin
    Result := 5 * LBase;
  end
  else
  if LError >= Sqrt(2) then
  begin
    Result := 2 * LBase;
  end
  else
  begin
    Result := LBase;
  end;
end;

function TChartLinearScale.Invert(APixel: Single): Double;
begin
  // 픽셀 범위가 0 이면(크기 0 인 그림 영역) 계수가 0 이라 나눌 수 없다.
  if FDegenerate or (FFactor = 0) then
  begin
    Exit(DomainMin);
  end;

  Result := DomainMin + (APixel - RangeMin) / FFactor;
end;

function TChartLinearScale.Map(AValue: Double): Single;
begin
  if FDegenerate then
  begin
    Exit((RangeMin + RangeMax) * 0.5);
  end;

  // 픽셀 범위가 0 이면 모든 값이 한 점이다 — Inf × 0 은 NaN 이므로 곱하기 전에 끝낸다.
  if FFactor = 0 then
  begin
    if IsNan(AValue) then
    begin
      Exit(NaN);
    end;

    Exit(RangeMin);
  end;

  // (AValue - DomainMin) 을 반씩 빼 넘침을 막고, 곱이 픽셀 상한을 넘을 만큼 멀면 바로 자른다.
  // 비교 자체가 넘치지 않게 계수 크기에 따라 곱과 나눗셈 중 하나로 잰다.
  var LHalfDelta := AValue * 0.5 - DomainMin * 0.5;
  if not (IsNan(LHalfDelta) or IsInfinite(LHalfDelta)) then
  begin
    var LAbsF := Abs(FFactor);
    var LTooFar: Boolean;
    if LAbsF <= 1 then
    begin
      LTooFar := Abs(LHalfDelta) * LAbsF > MAX_PIXEL * 0.5;
    end
    else
    begin
      LTooFar := Abs(LHalfDelta) > MAX_PIXEL / (2 * LAbsF);
    end;

    if LTooFar then
    begin
      Exit(Sign(LHalfDelta) * Sign(FFactor) * MAX_PIXEL);
    end;
  end;

  Result := ClampPixel(RangeMin + LHalfDelta * (2 * FFactor));
end;

procedure TChartLinearScale.Nice(ATargetCount: Integer);
begin
  var LMin := DomainMin;
  var LMax := DomainMax;
  if LMin = LMax then
  begin
    Exit;
  end;

  // d3.nice 와 동일 — 확장된 도메인으로 간격을 재계산하는 2-pass
  for var I := 1 to 2 do
  begin
    var LStep := TickStep(LMin, LMax, ATargetCount);
    // 값/step 비가 Int64/Double 정밀도 밖(오프셋 초대형·스팬 극소)이면 인덱스 계산이
    // 무의미 — nice 확장 없이 원 도메인 유지(방어). Floor64/Ceil64 라 임계는 1e15.
    // 주의: NaN 은 비교가 모두 거짓이라 `LStep <= 0` 으로 걸리지 않는다 — 따로 본다.
    if IsNan(LStep) or (LStep <= 0) or (Abs(LMin / LStep) > 1e15) or (Abs(LMax / LStep) > 1e15) then
    begin
      Exit;
    end;

    LMin := Floor64(LMin / LStep) * LStep;
    LMax := Ceil64(LMax / LStep) * LStep;
  end;

  SetDomain(LMin, LMax);
end;

function TChartLinearScale.Ticks(ATargetCount: Integer): TArray<TChartTick>;
begin
  Result := nil;
  // 비유한 도메인(NaN/Inf) — 손상 데이터 방어(틱 무한루프 차단)
  if IsNan(DomainMin) or IsNan(DomainMax) or IsInfinite(DomainMin) or IsInfinite(DomainMax) then
  begin
    Exit;
  end;

  if FDegenerate then
  begin
    Result := [Default(TChartTick)];
    Result[0].Value := DomainMin;
    Result[0].Text := FormatTickValue(DomainMin, 1);
    Exit;
  end;

  var LStep := TickStep(DomainMin, DomainMax, ATargetCount);
  // step 이 비정상(0/음수/NaN)이면 틱 생성 중단(방어)
  if (LStep <= 0) or IsNan(LStep) or IsInfinite(LStep) then
  begin
    Exit;
  end;
  // 정수 데이터 축은 0.5 등 소수 간격을 정수로 올려 라벨 정수부 중복(예 6.0/6.5→"6")을 막는다.
  if FIntegerTicks and (LStep < 1) then
  begin
    LStep := 1;
  end;

  // 값/step 비가 Int64/Double 정밀도 밖이면 인덱스 계산이 무의미 — 틱 생략(방어).
  // Floor64/Ceil64(Int64) 사용이라 임계는 1e15(보조 틱 ×5 여유 포함) — epoch 초/밀리초를
  // 선형 축 값으로 쓰는 확대(예: 오프셋 1.7e12, step 1e4) 같은 큰 오프셋 도메인도 지원.
  if (Abs(DomainMin / LStep) > 1e15) or (Abs(DomainMax / LStep) > 1e15) then
  begin
    Exit;
  end;

  // 도메인 내부의 step 배수만 — 인덱스 공간에서 계산해 부동소수 누적오차 회피
  var LFirst := Ceil64(DomainMin / LStep - 1e-9);
  var LLast := Floor64(DomainMax / LStep + 1e-9);
  if LLast < LFirst then
  begin
    Exit;
  end;

  if (LLast - LFirst) > 100000 then
  begin
    Exit;   // 비정상적으로 많은 틱 — 방어(무한루프/OOM 차단)
  end;

  SetLength(Result, Integer(LLast - LFirst + 1));
  for var I := LFirst to LLast do
  begin
    var LValue := I * LStep;
    Result[I - LFirst].Value := LValue;
    Result[I - LFirst].Text := FormatTickValue(LValue, LStep);
    Result[I - LFirst].IsMinor := False;
  end;

  // 마이너 틱 — 메이저 간격을 세분(선두 숫자 2 면 4분할, 그 외 5분할). 라벨 없음.
  // 기본 축은 ShowMinorTicks/ShowMinorGrid=False 라 표시되지 않고, 켜질 때만 그려진다.
  var LLeadBase := IntPower(10.0, Floor(Log10(LStep) + 1e-9));
  var LSub := 5;
  if Round(LStep / LLeadBase) = 2 then
  begin
    LSub := 4;
  end;

  var LMinorStep := LStep / LSub;
  var LMFirst := Ceil64(DomainMin / LMinorStep - 1e-9);
  var LMLast := Floor64(DomainMax / LMinorStep + 1e-9);
  if (LMLast - LMFirst) > 200000 then
  begin
    Exit;   // 보조 틱 과다 — 방어
  end;

  // 상한(200000)까지 갈 수 있으므로 선할당 후 인덱스 기록 — 루프 내 배열 연결은 O(n²).
  var LBase := Length(Result);
  SetLength(Result, LBase + Integer(LMLast - LMFirst + 1));
  var LMn := LBase;
  for var J := LMFirst to LMLast do
  begin
    // 메이저 위치(J 가 LSub 의 배수)는 제외
    if (J mod LSub) = 0 then
    begin
      Continue;
    end;

    Result[LMn].Value := J * LMinorStep;
    Result[LMn].Text := '';
    Result[LMn].IsMinor := True;
    Inc(LMn);
  end;

  SetLength(Result, LMn);
end;
{$ENDREGION}

{$REGION 'TChartLogScale'}
procedure TChartLogScale.CacheChanged;
begin
  FValid := (DomainMin > 0) and (DomainMax > 0);
  if not FValid then
  begin
    FDegenerate := True;
    FFactor := 0;
    FLogMin := 0;
    Exit;
  end;

  FLogMin := Log10(DomainMin);
  var LLogSpan := Log10(DomainMax) - FLogMin;
  FDegenerate := LLogSpan = 0;
  if FDegenerate then
  begin
    FFactor := 0;
  end
  else
  begin
    FFactor := (RangeMax - RangeMin) / LLogSpan;
  end;
end;

function TChartLogScale.Invert(APixel: Single): Double;
begin
  if not FValid then
  begin
    Exit(NaN);
  end;

  if FDegenerate or (FFactor = 0) then
  begin
    Exit(DomainMin);
  end;

  Result := Power(10, FLogMin + (APixel - RangeMin) / FFactor);
end;

function TChartLogScale.Map(AValue: Double): Single;
begin
  if (not FValid) or (AValue <= 0) then
  begin
    Exit(NaN);
  end;

  if FDegenerate then
  begin
    Exit((RangeMin + RangeMax) * 0.5);
  end;

  if FFactor = 0 then
  begin
    Exit(RangeMin);   // 픽셀 범위 0 — Log10(Inf) × 0 은 NaN
  end;

  Result := ClampPixel(RangeMin + (Log10(AValue) - FLogMin) * FFactor);
end;

function TChartLogScale.Ticks(ATargetCount: Integer): TArray<TChartTick>;
begin
  Result := nil;
  // 비유한 도메인(NaN/Inf) — Inf 는 FValid(>0) 를 통과하므로 Log10 전에 차단.
  if IsNan(DomainMin) or IsNan(DomainMax) or IsInfinite(DomainMin) or IsInfinite(DomainMax) then
  begin
    Exit;
  end;

  if not FValid then
  begin
    Exit;
  end;

  // 도메인에 완전히 포함되는 decade(10^n) 들이 주틱
  var LDecLo := Ceil(Log10(DomainMin) - 1e-9);
  var LDecHi := Floor(Log10(DomainMax) + 1e-9);

  if LDecHi - LDecLo + 1 < 2 then
  begin
    // 1 decade 미만 — linear 1-2-5 틱으로 폴백
    var LLinear := TChartLinearScale.Create;
    try
      LLinear.SetDomain(DomainMin, DomainMax);
      Result := LLinear.Ticks(ATargetCount);
    finally
      LLinear.Free;
    end;

    Exit;
  end;

  // 주틱 decade + 보조틱(decade 마다 2..9 배수) 상한만큼 한 번에 잡고 끝에서 자른다.
  var LMinorLo := Floor(Log10(DomainMin) + 1e-9);
  SetLength(Result, (LDecHi - LDecLo + 1) + (LDecHi - LMinorLo + 1) * 8);
  var LN := 0;

  // 주틱: decade
  for var LDec := LDecLo to LDecHi do
  begin
    Result[LN].Value := IntPower(10.0, LDec);
    Result[LN].Text := FormatTickValue(Result[LN].Value, Result[LN].Value);
    Result[LN].IsMinor := False;
    Inc(LN);
  end;

  // 보조틱: 각 decade 의 2..9 배수 (라벨 없음)
  for var LDec := LMinorLo to LDecHi do
  begin
    for var LMult := 2 to 9 do
    begin
      var LValue := LMult * IntPower(10.0, LDec);
      if (LValue >= DomainMin * (1 - 1e-12)) and (LValue <= DomainMax * (1 + 1e-12)) then
      begin
        Result[LN].Value := LValue;
        Result[LN].Text := '';
        Result[LN].IsMinor := True;
        Inc(LN);
      end;
    end;
  end;

  SetLength(Result, LN);
end;
{$ENDREGION}

{$REGION 'TChartCategoryScale'}
function TChartCategoryScale.BandWidth: Single;
begin
  Result := Abs(RangeMax - RangeMin) / Max(1, Length(FCategories));
end;

function TChartCategoryScale.Invert(APixel: Single): Double;
begin
  if Length(FCategories) = 0 then
  begin
    Exit(0);
  end;

  var LIndex := Round(inherited Invert(APixel));
  Result := EnsureRange(LIndex, 0, High(FCategories));
end;

procedure TChartCategoryScale.SetCategories(const ALabels: TArray<string>);
begin
  FCategories := Copy(ALabels);
  SetDomain(-0.5, Length(FCategories) - 0.5);
end;

function TChartCategoryScale.Ticks(ATargetCount: Integer): TArray<TChartTick>;
begin
  Result := nil;
  if Length(FCategories) = 0 then
  begin
    Exit;
  end;

  { 주의: 도메인은 줌·팬이 바꾼다 — NaN 이거나 Integer 범위 밖이면 Ceil/Floor 가 엉뚱한 인덱스를
    낸다(부동소수 예외를 켠 호스트에서는 EInvalidOp).
    범주 인덱스 범위로 먼저 자른 뒤 올림·내림한다. NaN 은 비교가 모두 거짓이라 따로 막는다. }
  if IsNan(DomainMin) or IsNan(DomainMax) then
  begin
    Exit;
  end;

  { 현재 도메인(줌 시 부분 범위) 안의 가시 인덱스만 — 줌하면 보이는 범주만 라벨 }
  var LLo := Ceil(EnsureRange(DomainMin, 0.0, Length(FCategories) * 1.0));
  var LHi := Floor(EnsureRange(DomainMax, -1.0, High(FCategories) * 1.0));
  if LHi < LLo then
  begin
    Exit;
  end;

  { 공간 대비 너무 빽빽하면 stride 로 솎아 표시(가독성) — ATargetCount ≈ 폭/80 }
  var LVisible := LHi - LLo + 1;
  var LStride := 1;
  if FStride > 0 then
  begin
    { 줌해도 같은 범주가 남게 처음 범주부터 센다 }
    LStride := FStride;
    var LSkip := LLo mod LStride;
    if LSkip > 0 then
    begin
      Inc(LLo, LStride - LSkip);
    end;

    if LHi < LLo then
    begin
      Exit;
    end;

    LVisible := LHi - LLo + 1;
  end
  else
  if (ATargetCount > 0) and (LVisible > ATargetCount) then
  begin
    LStride := Ceil(LVisible / ATargetCount);
  end;

  SetLength(Result, (LVisible + LStride - 1) div LStride);
  var LN := 0;
  var I := LLo;
  while I <= LHi do
  begin
    Result[LN].Value := I;
    Result[LN].Text := FCategories[I];
    Result[LN].IsMinor := False;
    Inc(LN);
    Inc(I, LStride);
  end;

  SetLength(Result, LN);
end;
{$ENDREGION}

initialization
  GAxisFmt := TFormatSettings.Invariant;
  GAxisFmt.ThousandSeparator := ',';
  GAxisFmt.DecimalSeparator := '.';

end.
