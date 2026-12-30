/// <summary>
///   System.Lunar: conversion between the Korean lunar (lunisolar) calendar and the solar calendar.
/// </summary>
/// <remarks>
///   <para>
///     The conversion table was not typed by hand but extracted and generated from
///     <c>System.Globalization.KoreanLunisolarCalendar</c> provided by Windows
///     (for the generation script see <c>docs/reference/lunar-table.md</c>). Lunar dates are not computed by rules but
///     are data based on astronomical observation, so copying them by hand silently gives wrong dates.
///   </para>
///   <para>
///     Warning: the supported range is lunar 1881 to 2050 (solar 1881-01-30 to 2051-02-09). {lint:keep}
///     Outside the range <see cref="ELunarError"/> is raised: silently returning 0 would make the caller put a wrong
///     date on screen.
///   </para>
/// </remarks>
unit System.Lunar;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.DateUtils;
{$ENDREGION}

resourcestring
  SLunarYearOutOfConversionRange = '음력 %d년은 변환 범위(%d~%d)를 벗어납니다';
  SSolarDateOutOfConversionRange = '양력 %s 는 변환 범위(음력 %d~%d년)를 벗어납니다';
  SLunarConversionFailed = '음력 변환 실패: 양력 %s';
  SLunarMonthInvalid = '음력 월이 잘못되었습니다: %d';
  SLunarNoLeapMonth = '음력 %d년에는 윤%d월이 없습니다';
  SLunarDayOutOfRange = '음력 %d년 %s%d월은 %d일까지입니다 (요청: %d일)';
  SLunarToString = '%d년 %s%d월 %d일';
  SLunarLeapPrefix = '윤';
  { For displaying the sexagenary cycle (干支): 10 heavenly stems (GAN), 12 earthly branches (JI), 12 zodiac animals
    (ZODIAC). The order is the meaning, so they are numbered rather than named (see LunarYearGanji and
    LunarYearZodiac). }
  SLunarGan1 = '갑';
  SLunarGan2 = '을';
  SLunarGan3 = '병';
  SLunarGan4 = '정';
  SLunarGan5 = '무';
  SLunarGan6 = '기';
  SLunarGan7 = '경';
  SLunarGan8 = '신';
  SLunarGan9 = '임';
  SLunarGan10 = '계';
  SLunarJi1 = '자';
  SLunarJi2 = '축';
  SLunarJi3 = '인';
  SLunarJi4 = '묘';
  SLunarJi5 = '진';
  SLunarJi6 = '사';
  SLunarJi7 = '오';
  SLunarJi8 = '미';
  SLunarJi9 = '신';
  SLunarJi10 = '유';
  SLunarJi11 = '술';
  SLunarJi12 = '해';
  SLunarZodiac1 = '쥐';
  SLunarZodiac2 = '소';
  SLunarZodiac3 = '호랑이';
  SLunarZodiac4 = '토끼';
  SLunarZodiac5 = '용';
  SLunarZodiac6 = '뱀';
  SLunarZodiac7 = '말';
  SLunarZodiac8 = '양';
  SLunarZodiac9 = '원숭이';
  SLunarZodiac10 = '닭';
  SLunarZodiac11 = '개';
  SLunarZodiac12 = '돼지';

type
  /// <summary>Raised when a lunar conversion is out of range or a value is wrong.</summary>
  ELunarError = class(Exception);

  /// <summary>
  ///   One lunar date. <c>IsLeapMonth</c> says whether the month is a leap month
  ///   (leap month 5 and month 5 both have <c>Month</c> 5 and are told apart only by this value).
  /// </summary>
  TLunarDate = record
    Year: Integer;
    Month: Integer;
    Day: Integer;
    IsLeapMonth: Boolean;

    /// <summary>
    ///   In the form <c>'2024년 8월 15일'</c>. <c>'윤'</c> is added for a leap month.
    /// </summary>
    function ToString: string;

    /// <summary>
    ///   Short, like <c>'8.15'</c>. <c>'윤8.15'</c> for a leap month. For adding to calendar cells.
    /// </summary>
    function ToShortString: string;
  end;

/// <summary>Earliest supported lunar year.</summary>
function LunarMinYear: Integer;

/// <summary>Latest supported lunar year.</summary>
function LunarMaxYear: Integer;

/// <summary>
///   Checks whether a solar date is within the convertible range. Provided so display code can pass without catching an
///   exception for each cell.
/// </summary>
function IsLunarConvertible(ADate: TDate): Boolean;

/// <summary>
///   Solar → lunar.
/// </summary>
/// <param name="ADate">Solar date to convert.</param>
/// <returns>Corresponding lunar date.</returns>
/// <exception cref="ELunarError">Outside the supported range</exception>
function SolarToLunar(ADate: TDate): TLunarDate;

/// <summary>
///   Lunar → solar.
/// </summary>
/// <param name="AYear">Lunar year.</param>
/// <param name="AMonth">Lunar month (1~12).</param>
/// <param name="ADay">Lunar day (1~30).</param>
/// <param name="AIsLeapMonth">True for a leap month.</param>
/// <returns>Corresponding solar date.</returns>
/// <exception cref="ELunarError">
///   Outside the supported range, a leap month that the year does not have was given, or a day the month does not have
/// </exception>
function LunarToSolar(AYear, AMonth, ADay: Integer; AIsLeapMonth: Boolean = False): TDate;

/// <summary>
///   Returns which month is the leap month of that lunar year. 0 if there is none.
/// </summary>
/// <exception cref="ELunarError">Outside the supported range</exception>
function LunarLeapMonth(AYear: Integer): Integer;

/// <summary>
///   Number of days of a lunar month (29 or 30).
/// </summary>
/// <exception cref="ELunarError">Outside the supported range or a month that does not exist</exception>
function LunarDaysInMonth(AYear, AMonth: Integer; AIsLeapMonth: Boolean = False): Integer;

/// <summary>
///   Sexagenary name of that lunar year (e.g. <c>'갑진'</c>).
/// </summary>
/// <exception cref="ELunarError">Outside the supported range</exception>
function LunarYearGanji(AYear: Integer): string;

/// <summary>
///   Zodiac animal of that lunar year (e.g. <c>'용'</c>).
/// </summary>
/// <exception cref="ELunarError">Outside the supported range</exception>
function LunarYearZodiac(AYear: Integer): string;

type
  /// <summary>
  ///   Set of lunar queries. Gathers free functions (<c>LunarLeapMonth</c> etc.) without name clashes.
  /// </summary>
  /// <remarks>
  ///   Warning: free functions of the same names are not redeclared here. In code that <c>uses</c> both units, the
  ///   uses order would decide which implementation is called.
  ///   Instead call them through the type, like <c>TLunar.LeapMonth(2025)</c>.
  /// </remarks>
  TLunar = record
  public
    /// <summary>Earliest supported lunar year.</summary>
    class function MinYear: Integer; static; inline;

    /// <summary>Latest supported lunar year.</summary>
    class function MaxYear: Integer; static; inline;

    /// <summary>Whether that solar date is within the convertible range.</summary>
    class function IsConvertible(const ADate: TDate): Boolean; static; inline;

    /// <summary>Leap month of that lunar year (0 if none).</summary>
    class function LeapMonth(AYear: Integer): Integer; static; inline;

    /// <summary>Number of days of a lunar month (29 or 30).</summary>
    class function DaysInMonth(AYear, AMonth: Integer;
      AIsLeapMonth: Boolean = False): Integer; static; inline;

    /// <summary>Sexagenary name of that lunar year (e.g. <c>'갑진'</c>).</summary>
    class function Ganji(AYear: Integer): string; static; inline;

    /// <summary>Zodiac animal of that lunar year (e.g. <c>'용'</c>).</summary>
    class function Zodiac(AYear: Integer): string; static; inline;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  LUNAR_MIN_YEAR = 1881;
  LUNAR_MAX_YEAR = 2050;

  { 연도별 압축 자료. 한 해가 Cardinal 하나다.
      bit  0..12 : 각 달의 크기. 1 이면 30일, 0 이면 29일. 비트 i = i+1 번째 '순서상의 달'
      bit 13..16 : 윤달의 <b>순서</b>(1~13). 0 이면 그 해에 윤달이 없다
      bit 17..24 : 음력 1월 1일의 양력 <b>일차</b>(그 해 1월 1일부터, 1-based)

    주의: '순서상의 달'과 '음력 월'은 다르다. 윤5월이 있는 해의 6번째 순서 달은 윤5월이고,
      7번째가 6월이다. 아래 DecodeYear 가 이 변환을 맡는다. }
  LUNAR_TABLE: array[LUNAR_MIN_YEAR..LUNAR_MAX_YEAR] of Cardinal = (
    $003D0B6A, $00620DAA, $004E0BA4, $0038DB49, $005C0D49, $00460A95,   // ~1886
    $0030B52B, $0056052D, $003E0AAD, $002A756A, $00500DAA, $003CFDA4,   // ~1892
    $00600EA4, $004A0D4A, $0034CA95, $00580A97, $00420556, $002C8AB5,   // ~1898
    $00520AD5, $003F36D2, $00640752, $004E0EA5, $003AD64A, $005E064B,   // ~1904
    $00460A9B, $0032B556, $0058056A, $00420B59, $002C7752, $00520752,   // ~1910
    $003CFB25, $00620B25, $004A0A4B, $0034D29B, $005A0AAD, $0046056A,   // ~1916
    $002E6B69, $00540BA9, $00411B52, $00660D92, $004E0D25, $0038DA4D,   // ~1922
    $005E0956, $004802B5, $0030B5AD, $005806D4, $00420DA9, $002E7D92,   // ~1928
    $00520E92, $003CED26, $00600527, $004A0A57, $0034D2B6, $005A0ADA,   // ~1934
    $004606D4, $00308EA9, $00540749, $003F1693, $00640A93, $004E052B,   // ~1940
    $0036EA5B, $005C096D, $00480B6A, $0034BB54, $00580BA4, $00420B49,   // ~1946
    $002C7A93, $00520A95, $003B152B, $0060052D, $004A0AAD, $0036D56A,   // ~1952
    $005A0DB2, $00460DA4, $00309D49, $00560D4A, $003F3A95, $00640A96,   // ~1958
    $004E0556, $0038EAB5, $005C0AD5, $004806D2, $0032AEA5, $00580EA5,   // ~1964
    $00420E4A, $002C8C96, $00500A9B, $003D1556, $0060056A, $004A0B59,   // ~1970
    $0036D752, $005C0752, $00440725, $002EB64B, $00540A4B, $003F32AB,   // ~1976
    $006202AD, $004C056B, $0038EB69, $005E0DA9, $00480D92, $0032BB25,   // ~1982
    $00580D25, $00437A4D, $00660A56, $005002B6, $003AF5AD, $006206D4,   // ~1988
    $004A0DA9, $0036DD92, $005C0E92, $00460D26, $002E8A56, $00520A57,   // ~1994
    $003F32B6, $00640B5A, $004E06D4, $0038CEC9, $005E0749, $00480693,   // ~2000
    $0030B527, $0056052B, $00400A5B, $002C755A, $0050036A, $003B1B55,   // ~2006
    $00620BA4, $004C0B49, $0034DA93, $005A0A95, $0044052D, $002E8A5D,   // ~2012
    $00520AAD, $003F55AA, $006405D2, $004E0DA5, $0038DD4A, $005E0D4A,   // ~2018
    $00480A95, $0032B52D, $00560556, $00400AB5, $002C75AA, $005206D2,   // ~2024
    $003AEEA5, $00600EA5, $004C0E4A, $0036CC96, $00580C9B, $0044055A,   // ~2030
    $002E8AD5, $00540B69, $003F9752, $00640752, $004E0B25, $0038F64B,   // ~2036
    $005C0A4B, $004604AB, $0030C55B, $0056056D, $00400B69, $002C7B52,   // ~2042
    $00520D92, $003D1D25, $00600D25, $004A0A4D, $0034D4AD, $005A02B6,   // ~2048
    $004205B5, $002E8DA9   // ~2050
  );

  { 그 해에 있을 수 있는 '순서상의 달'의 최대 개수. }
  MAX_ORDINAL_MONTHS = 13;

  { 주의: 값이 아니라 <c>PResStringRec</c> 를 담는다 — 읽는 쪽(LunarYearGanji 등)이 SRes 로
    그때그때 현재 언어를 읽는다. 이 표 자체는 구현부 전용(비공개)이라 형식을 바꿔도
    공개 API 에 영향이 없다. }
  GAN: array[0..9] of PResStringRec = (
    @SLunarGan1, @SLunarGan2, @SLunarGan3, @SLunarGan4, @SLunarGan5,
    @SLunarGan6, @SLunarGan7, @SLunarGan8, @SLunarGan9, @SLunarGan10);
  JI: array[0..11] of PResStringRec = (
    @SLunarJi1, @SLunarJi2, @SLunarJi3, @SLunarJi4, @SLunarJi5, @SLunarJi6,
    @SLunarJi7, @SLunarJi8, @SLunarJi9, @SLunarJi10, @SLunarJi11, @SLunarJi12);
  ZODIAC: array[0..11] of PResStringRec = (
    @SLunarZodiac1, @SLunarZodiac2, @SLunarZodiac3, @SLunarZodiac4, @SLunarZodiac5, @SLunarZodiac6,
    @SLunarZodiac7, @SLunarZodiac8, @SLunarZodiac9, @SLunarZodiac10, @SLunarZodiac11, @SLunarZodiac12);

{ 한 해의 압축 값을 풀어 놓는다. }
type
  TLunarYearInfo = record
    LeapOrdinal: Integer;                              // 0 = 윤달 없음, 아니면 1..13
    MonthCount: Integer;                               // 12 또는 13
    NewYear: TDate;                                    // 음력 1월 1일의 양력 날짜
    Lengths: array[1..MAX_ORDINAL_MONTHS] of Integer;  // 순서상의 달별 날 수
  end;

procedure CheckYear(AYear: Integer);
begin
  if (AYear < LUNAR_MIN_YEAR) or (AYear > LUNAR_MAX_YEAR) then
  begin
    raise ELunarError.CreateFmt(
      SRes(@SLunarYearOutOfConversionRange), [AYear, LUNAR_MIN_YEAR, LUNAR_MAX_YEAR]);
  end;
end;

function DecodeYear(AYear: Integer): TLunarYearInfo;
begin
  CheckYear(AYear);

  var LPacked := LUNAR_TABLE[AYear];

  Result.LeapOrdinal := (LPacked shr 13) and $0F;
  Result.MonthCount := 12;
  if Result.LeapOrdinal > 0 then
  begin
    Result.MonthCount := 13;
  end;

  var LDayOfYear := (LPacked shr 17) and $FF;
  Result.NewYear := IncDay(EncodeDate(AYear, 1, 1), LDayOfYear - 1);

  for var I := 1 to MAX_ORDINAL_MONTHS do
  begin
    if I > Result.MonthCount then
    begin
      Result.Lengths[I] := 0;
      Continue;
    end;

    if (LPacked and (Cardinal(1) shl (I - 1))) <> 0 then
    begin
      Result.Lengths[I] := 30;
    end
    else
    begin
      Result.Lengths[I] := 29;
    end;
  end;
end;

{ 순서상의 달 → 음력 월·윤달 여부.
  윤달의 순서 이후는 한 칸씩 밀리므로, 윤5월(순서 6)의 다음 순서 7이 6월이 된다. }
procedure OrdinalToMonth(const AInfo: TLunarYearInfo; AOrdinal: Integer;
  out AMonth: Integer; out AIsLeap: Boolean);
begin
  AIsLeap := (AInfo.LeapOrdinal > 0) and (AOrdinal = AInfo.LeapOrdinal);

  if (AInfo.LeapOrdinal > 0) and (AOrdinal >= AInfo.LeapOrdinal) then
  begin
    AMonth := AOrdinal - 1;
  end
  else
  begin
    AMonth := AOrdinal;
  end;
end;

{ 음력 월·윤달 여부 → 순서상의 달. 없는 조합이면 0. }
function MonthToOrdinal(const AInfo: TLunarYearInfo; AMonth: Integer; AIsLeap: Boolean): Integer;
begin
  if AIsLeap then
  begin
    { 그 해의 윤달이 이 달이 맞는지 확인한다. 윤달이 없거나 다른 달이면 존재하지 않는 날짜다. }
    if (AInfo.LeapOrdinal = 0) or (AInfo.LeapOrdinal - 1 <> AMonth) then
    begin
      Exit(0);
    end;

    Exit(AInfo.LeapOrdinal);
  end;

  if (AInfo.LeapOrdinal > 0) and (AMonth >= AInfo.LeapOrdinal) then
  begin
    Result := AMonth + 1;
  end
  else
  begin
    Result := AMonth;
  end;
end;

function LunarMinYear: Integer;
begin
  Result := LUNAR_MIN_YEAR;
end;

function LunarMaxYear: Integer;
begin
  Result := LUNAR_MAX_YEAR;
end;

function IsLunarConvertible(ADate: TDate): Boolean;
begin
  { 표의 첫 해 설날 이전과 마지막 해가 끝난 뒤는 다룰 수 없다. }
  var LFirst := DecodeYear(LUNAR_MIN_YEAR);
  if ADate < LFirst.NewYear then
  begin
    Exit(False);
  end;

  var LLast := DecodeYear(LUNAR_MAX_YEAR);
  var LEnd := LLast.NewYear;
  for var I := 1 to LLast.MonthCount do
  begin
    LEnd := IncDay(LEnd, LLast.Lengths[I]);
  end;

  Result := ADate < LEnd;
end;

function SolarToLunar(ADate: TDate): TLunarDate;
begin
  ADate := DateOf(ADate);

  if not IsLunarConvertible(ADate) then
  begin
    raise ELunarError.Create(SRes(@SSolarDateOutOfConversionRange,
      [FormatDateTime('yyyy-mm-dd', ADate), LUNAR_MIN_YEAR, LUNAR_MAX_YEAR]));
  end;

  { 해를 먼저 찾는다 — 설날이 그 양력 해의 1~2월에 오므로, 양력 연도 또는 그 전 해다. }
  var LYear := YearOf(ADate);
  if LYear > LUNAR_MAX_YEAR then
  begin
    LYear := LUNAR_MAX_YEAR;
  end;

  var LInfo := DecodeYear(LYear);
  if ADate < LInfo.NewYear then
  begin
    Dec(LYear);
    LInfo := DecodeYear(LYear);
  end;

  var LRemain := Trunc(ADate) - Trunc(LInfo.NewYear);

  for var I := 1 to LInfo.MonthCount do
  begin
    if LRemain < LInfo.Lengths[I] then
    begin
      var LMonth := 0;
      var LIsLeap := False;
      OrdinalToMonth(LInfo, I, LMonth, LIsLeap);

      Result.Year := LYear;
      Result.Month := LMonth;
      Result.Day := LRemain + 1;
      Result.IsLeapMonth := LIsLeap;
      Exit;
    end;

    Dec(LRemain, LInfo.Lengths[I]);
  end;

  { 여기 오면 표와 계산이 어긋난 것이다 — 조용히 넘기면 원인을 찾을 수 없다. }
  raise ELunarError.Create(SRes(@SLunarConversionFailed,
    [FormatDateTime('yyyy-mm-dd', ADate)]));
end;

function LunarToSolar(AYear, AMonth, ADay: Integer; AIsLeapMonth: Boolean): TDate;
begin
  var LInfo := DecodeYear(AYear);

  if (AMonth < 1) or (AMonth > 12) then
  begin
    raise ELunarError.Create(SRes(@SLunarMonthInvalid, [AMonth]));
  end;

  var LOrdinal := MonthToOrdinal(LInfo, AMonth, AIsLeapMonth);
  if LOrdinal = 0 then
  begin
    raise ELunarError.Create(SRes(@SLunarNoLeapMonth, [AYear, AMonth]));
  end;

  if (ADay < 1) or (ADay > LInfo.Lengths[LOrdinal]) then
  begin
    raise ELunarError.Create(SRes(@SLunarDayOutOfRange,
      [AYear, IfThen(AIsLeapMonth, SRes(@SLunarLeapPrefix), ''), AMonth, LInfo.Lengths[LOrdinal], ADay]));
  end;

  var LDays := 0;
  for var I := 1 to LOrdinal - 1 do
  begin
    Inc(LDays, LInfo.Lengths[I]);
  end;

  Result := IncDay(LInfo.NewYear, LDays + ADay - 1);
end;

function LunarLeapMonth(AYear: Integer): Integer;
begin
  var LInfo := DecodeYear(AYear);

  if LInfo.LeapOrdinal = 0 then
  begin
    Exit(0);
  end;

  Result := LInfo.LeapOrdinal - 1;
end;

function LunarDaysInMonth(AYear, AMonth: Integer; AIsLeapMonth: Boolean): Integer;
begin
  { 주의: 달 범위를 먼저 본다 — 윤년에 13 월을 물으면 서수가 14 가 되어 Lengths 밖을 읽었다. }
  if (AMonth < 1) or (AMonth > 12) then
  begin
    raise ELunarError.Create(SRes(@SLunarMonthInvalid, [AMonth]));
  end;

  var LInfo := DecodeYear(AYear);
  var LOrdinal := MonthToOrdinal(LInfo, AMonth, AIsLeapMonth);

  if LOrdinal = 0 then
  begin
    raise ELunarError.Create(SRes(@SLunarNoLeapMonth, [AYear, AMonth]));
  end;

  Result := LInfo.Lengths[LOrdinal];
end;

function LunarYearGanji(AYear: Integer): string;
begin
  CheckYear(AYear);

  { 서기 4년이 갑자년이다. 음수 나머지를 피하려고 충분히 큰 수를 더해 둔다. }
  Result := SRes(GAN[(AYear - 4) mod 10]) + SRes(JI[(AYear - 4) mod 12]);
end;

function LunarYearZodiac(AYear: Integer): string;
begin
  CheckYear(AYear);
  Result := SRes(ZODIAC[(AYear - 4) mod 12]);
end;

{ TLunarDate }

function TLunarDate.ToString: string;
begin
  Result := Format(SRes(@SLunarToString), [Year, IfThen(IsLeapMonth, SRes(@SLunarLeapPrefix), ''), Month, Day]);
end;

function TLunarDate.ToShortString: string;
begin
  Result := Format('%s%d.%d', [IfThen(IsLeapMonth, SRes(@SLunarLeapPrefix), ''), Month, Day]);
end;

{$REGION 'TLunar'}

class function TLunar.MinYear: Integer;
begin
  Result := LunarMinYear;
end;

class function TLunar.MaxYear: Integer;
begin
  Result := LunarMaxYear;
end;

class function TLunar.IsConvertible(const ADate: TDate): Boolean;
begin
  Result := IsLunarConvertible(ADate);
end;

class function TLunar.LeapMonth(AYear: Integer): Integer;
begin
  Result := LunarLeapMonth(AYear);
end;

class function TLunar.DaysInMonth(AYear, AMonth: Integer; AIsLeapMonth: Boolean): Integer;
begin
  Result := LunarDaysInMonth(AYear, AMonth, AIsLeapMonth);
end;

class function TLunar.Ganji(AYear: Integer): string;
begin
  Result := LunarYearGanji(AYear);
end;

class function TLunar.Zodiac(AYear: Integer): string;
begin
  Result := LunarYearZodiac(AYear);
end;

{$ENDREGION}

end.
