/// <summary>Date/time scale: continuous transform of the TDateTime domain + ticks at hierarchical intervals.
/// Chooses from the interval ladder (seconds to years) the unit that fits the target tick count, and snaps to
/// boundaries.</summary>
unit Charting.TimeScale;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.DateUtils,
  Charting.Types,
  Charting.Scale;
{$ENDREGION}

type
  /// <summary>Unit of the time tick interval.</summary>
  TChartTimeUnit = (
    ctuSecond,
    ctuMinute,
    ctuHour,
    ctuDay,
    ctuMonth,
    ctuYear
  );

  /// <summary>Chosen time tick interval: unit + multiplier (e.g. 15 minutes = ctuMinute×15).</summary>
  TChartTimeInterval = record
    Unit_: TChartTimeUnit;
    Step: Integer;
  end;

  /// <summary>
  ///   Date/time scale. The internal transform is linear (TDateTime is a Double): Map/Invert are the same as linear.
  ///   Only the ticks follow calendar rules (unequal month/year lengths, boundary snapping).
  /// </summary>
  TChartDateScale = class(TChartLinearScale)
  public
    /// <summary>Chooses from the ladder the interval that fits the domain range and the target tick count.</summary>
    class function PickInterval(ASpanDays: Double; ATargetCount: Integer): TChartTimeInterval;
    /// <summary>Label format string for the interval (Invariant).</summary>
    class function FormatFor(const AInterval: TChartTimeInterval): string;
    /// <summary>Makes date ticks for the domain. nil if a value is not finite or outside the valid TDateTime
/// range.</summary>
    function Ticks(ATargetCount: Integer): TArray<TChartTick>; override;
  end;

implementation

{$REGION 'TChartDateScale'}
type
  TChartLadderEntry = record
    Unit_: TChartTimeUnit;
    Step: Integer;
    Seconds: Double;   // 대략 길이(초) — 선택 비교용
  end;

const
  ONE_SECOND = 1.0;
  ONE_MINUTE = 60.0;
  ONE_HOUR = 3600.0;
  ONE_DAY = 86400.0;
  ONE_MONTH = ONE_DAY * 30;
  ONE_YEAR = ONE_DAY * 365;

  // 간격 사다리 — 사람이 읽기 좋은 단위 배수 (초~천 년)
  // 주의: 년 단위를 2 년에서 끊으면 수십·수백 년 도메인에 틱이 목표의 수십~수백 배로 쏟아져
  //   라벨이 겹치고 그릴 때마다 그만큼 만든다. 그래서 1-2-5 배수로 천 년까지 잇는다.
  LADDER: array[0..34] of TChartLadderEntry = (
    (Unit_: ctuSecond; Step: 1;  Seconds: 1),
    (Unit_: ctuSecond; Step: 2;  Seconds: 2),
    (Unit_: ctuSecond; Step: 5;  Seconds: 5),
    (Unit_: ctuSecond; Step: 10; Seconds: 10),
    (Unit_: ctuSecond; Step: 15; Seconds: 15),
    (Unit_: ctuSecond; Step: 30; Seconds: 30),
    (Unit_: ctuMinute; Step: 1;  Seconds: 60),
    (Unit_: ctuMinute; Step: 2;  Seconds: 120),
    (Unit_: ctuMinute; Step: 5;  Seconds: 300),
    (Unit_: ctuMinute; Step: 10; Seconds: 600),
    (Unit_: ctuMinute; Step: 15; Seconds: 900),
    (Unit_: ctuMinute; Step: 30; Seconds: 1800),
    (Unit_: ctuHour;   Step: 1;  Seconds: 3600),
    (Unit_: ctuHour;   Step: 2;  Seconds: 7200),
    (Unit_: ctuHour;   Step: 3;  Seconds: 10800),
    (Unit_: ctuHour;   Step: 4;  Seconds: 14400),
    (Unit_: ctuHour;   Step: 6;  Seconds: 21600),
    (Unit_: ctuHour;   Step: 12; Seconds: 43200),
    (Unit_: ctuDay;    Step: 1;  Seconds: ONE_DAY),
    (Unit_: ctuDay;    Step: 2;  Seconds: ONE_DAY * 2),
    (Unit_: ctuDay;    Step: 7;  Seconds: ONE_DAY * 7),
    (Unit_: ctuDay;    Step: 14; Seconds: ONE_DAY * 14),
    (Unit_: ctuMonth;  Step: 1;  Seconds: ONE_MONTH),
    (Unit_: ctuMonth;  Step: 3;  Seconds: ONE_MONTH * 3),
    (Unit_: ctuMonth;  Step: 6;  Seconds: ONE_MONTH * 6),
    (Unit_: ctuYear;   Step: 1;  Seconds: ONE_YEAR),
    (Unit_: ctuYear;   Step: 2;  Seconds: ONE_YEAR * 2),
    (Unit_: ctuYear;   Step: 5;  Seconds: ONE_YEAR * 5),
    (Unit_: ctuYear;   Step: 10; Seconds: ONE_YEAR * 10),
    (Unit_: ctuYear;   Step: 20; Seconds: ONE_YEAR * 20),
    (Unit_: ctuYear;   Step: 50; Seconds: ONE_YEAR * 50),
    (Unit_: ctuYear;   Step: 100; Seconds: ONE_YEAR * 100),
    (Unit_: ctuYear;   Step: 200; Seconds: ONE_YEAR * 200),
    (Unit_: ctuYear;   Step: 500; Seconds: ONE_YEAR * 500),
    (Unit_: ctuYear;   Step: 1000; Seconds: ONE_YEAR * 1000)
  );

class function TChartDateScale.PickInterval(ASpanDays: Double; ATargetCount: Integer): TChartTimeInterval;
begin
  var LTarget := Max(1, ATargetCount);
  var LIdealSec := Max(1e-6, (ASpanDays * ONE_DAY) / LTarget);   // 틱 1개당 희망 길이(초)

  // ideal 에 로그 비율로 가장 가까운 항목 — 큰 간격 편향 없이 target 근사 (d3 방식)
  var LBest := 0;
  var LBestDist := Infinity;
  for var I := 0 to High(LADDER) do
  begin
    var LDist := Abs(Ln(LADDER[I].Seconds / LIdealSec));
    if LDist < LBestDist then
    begin
      LBestDist := LDist;
      LBest := I;
    end;
  end;

  Result.Unit_ := LADDER[LBest].Unit_;
  Result.Step := LADDER[LBest].Step;
end;

class function TChartDateScale.FormatFor(const AInterval: TChartTimeInterval): string;
begin
  case AInterval.Unit_ of
    ctuSecond:
      begin
        Result := 'hh:nn:ss';
      end;

    ctuMinute,
    ctuHour:
      begin
        Result := 'hh:nn';
      end;

    ctuDay:
      begin
        Result := 'mm-dd';
      end;

    ctuMonth:
      begin
        Result := 'yyyy-mm';
      end;

  else
    begin
      Result := 'yyyy';
    end;
  end;
end;

// 도메인 시작 이상인 첫 간격 경계로 snap (정시/자정/1일/1월 등)
function FloorToBoundary(const AValue: TDateTime; const AInterval: TChartTimeInterval): TDateTime;
begin
  var LY := YearOf(AValue);
  var LM := MonthOf(AValue);
  var LD := DayOf(AValue);
  var LH := HourOf(AValue);
  var LN := MinuteOf(AValue);
  var LS := SecondOf(AValue);

  case AInterval.Unit_ of
    ctuSecond:
      begin
        Result := EncodeDateTime(LY, LM, LD, LH, LN, (LS div AInterval.Step) * AInterval.Step, 0);
      end;

    ctuMinute:
      begin
        Result := EncodeDateTime(LY, LM, LD, LH, (LN div AInterval.Step) * AInterval.Step, 0, 0);
      end;

    ctuHour:
      begin
        Result := EncodeDateTime(LY, LM, LD, (LH div AInterval.Step) * AInterval.Step, 0, 0, 0);
      end;

    ctuDay:
      begin
        { 월요일(1900-01-01, TDateTime 2)부터 센 step 배수의 자정 — 7일 눈금은 월요일에 서고, 도메인을 옮겨도
          같은 날에 남는다. }
        const FIRST_MONDAY = 2;
        var LDay := Trunc(EncodeDate(LY, LM, LD));
        var LPast := (LDay - FIRST_MONDAY) mod AInterval.Step;
        if LPast < 0 then
        begin
          Inc(LPast, AInterval.Step);
        end;

        Result := LDay - LPast;
      end;

    ctuMonth:
      begin
        var LMonthIdx := (LM - 1) div AInterval.Step * AInterval.Step;   // 0-base 월을 step 배수로
        Result := EncodeDate(LY, LMonthIdx + 1, 1);
      end;

  else
    begin
      // 주의: 1 년대에서 (LY div Step) * Step 은 0 이 되고 EncodeDate(0, ...) 는 EConvertError 다.
      Result := EncodeDate(Max(1, (LY div AInterval.Step) * AInterval.Step), 1, 1);
    end;
  end;
end;

// 달력 규칙으로 다음 틱 — 월/년은 IncMonth/IncYear(불균등 길이), 그 외는 산술.
function IncByInterval(const AValue: TDateTime; const AInterval: TChartTimeInterval): TDateTime;
begin
  case AInterval.Unit_ of
    ctuSecond:
      begin
        Result := IncSecond(AValue, AInterval.Step);
      end;

    ctuMinute:
      begin
        Result := IncMinute(AValue, AInterval.Step);
      end;

    ctuHour:
      begin
        Result := IncHour(AValue, AInterval.Step);
      end;

    ctuDay:
      begin
        Result := IncDay(AValue, AInterval.Step);
      end;

    ctuMonth:
      begin
        Result := IncMonth(AValue, AInterval.Step);
      end;

  else
    begin
      Result := IncYear(AValue, AInterval.Step);
    end;
  end;
end;

// 주의: 9999 년을 넘으면 IncMonth/IncYear 가 EConvertError 를 던진다 — 넘을 자리면 False.
function TryIncByInterval(const AValue: TDateTime; const AInterval: TChartTimeInterval;
  out ANext: TDateTime): Boolean;
begin
  Result := True;
  case AInterval.Unit_ of
    ctuMonth:
      begin
        Result := YearOf(AValue) + (AInterval.Step + 11) div 12 <= 9999;
      end;

    ctuYear:
      begin
        Result := YearOf(AValue) + AInterval.Step <= 9999;
      end;
  end;

  if Result then
  begin
    ANext := IncByInterval(AValue, AInterval);
  end;
end;

function TChartDateScale.Ticks(ATargetCount: Integer): TArray<TChartTick>;
begin
  Result := nil;
  // 비유한 도메인(NaN/Inf) — NaN 은 LSpan<=0 비교가 False 라 통과해 YearOf(NaN) 에서
  // EInvalidOp. 또 TDateTime 유효 범위(연 1..9999 ≈ -693593..2958465) 밖 값은
  // EncodeDate 가 EConvertError 를 던지므로 함께 차단.
  if IsNan(DomainMin) or IsNan(DomainMax) or IsInfinite(DomainMin) or IsInfinite(DomainMax)
    or (DomainMin < -693593) or (DomainMax > 2958465) then
  begin
    Exit;
  end;

  var LSpan := DomainMax - DomainMin;
  if LSpan <= 0 then
  begin
    Exit;
  end;

  var LInterval := PickInterval(LSpan, ATargetCount);
  var LFormat := FormatFor(LInterval);
  var LSettings := TFormatSettings.Invariant;

  // 도메인 시작 경계로 snap 한 뒤, 도메인 안에 드는 첫 틱까지 전진
  var LTick: TDateTime := FloorToBoundary(DomainMin, LInterval);
  while LTick < DomainMin - 1e-9 do
  begin
    if not TryIncByInterval(LTick, LInterval, LTick) then
    begin
      Exit;
    end;
  end;

  const CMaxTicks = 10000;
  var LN := 0;
  while (LTick <= DomainMax + 1e-9) and (LN < CMaxTicks) do
  begin
    if LN >= Length(Result) then
    begin
      SetLength(Result, Min(CMaxTicks, Max(16, LN * 2)));
    end;

    Result[LN].Value := LTick;
    Result[LN].Text := FormatDateTime(LFormat, LTick, LSettings);
    Result[LN].IsMinor := False;
    Inc(LN);

    if not TryIncByInterval(LTick, LInterval, LTick) then
    begin
      Break;
    end;
  end;

  SetLength(Result, LN);
end;
{$ENDREGION}

end.
