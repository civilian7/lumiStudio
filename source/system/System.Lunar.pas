/// <summary>
///   System.Lunar — 한국 음력(태음태양력) ↔ 양력 변환.
/// </summary>
/// <remarks>
///   <para>
///     변환표는 <b>손으로 적은 것이 아니라</b> 윈도우가 제공하는
///     <c>System.Globalization.KoreanLunisolarCalendar</c> 에서 뽑아 생성했습니다
///     (생성 스크립트는 <c>docs/reference/lunar-table.md</c> 참조). 음력 날짜는 규칙으로 계산되는 것이
///     아니라 <b>천문 관측에 근거한 자료</b>라, 사람이 옮겨 적으면 조용히 틀린 날짜가 나옵니다.
///   </para>
///   <para>
///     주의: 지원 범위는 <b>음력 1881년 ~ 2050년</b>(양력 1881-01-30 ~ 2051-02-09)입니다. {lint:keep}
///     범위를 벗어나면 <see cref="ELunarError"/> 가 발생합니다 — 조용히 0 을 돌려주면
///     호출부가 틀린 날짜를 그대로 화면에 씁니다.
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
  { 간지(干支) 표시용 — 천간(GAN) 10개·지지(JI) 12개·띠(ZODIAC) 12개. 순서가 곧 뜻이라
    이름은 붙이지 않고 번호로 둔다(LunarYearGanji·LunarYearZodiac 참조). }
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
  /// <summary>음력 변환에서 범위를 벗어났거나 값이 잘못된 경우 발생합니다.</summary>
  ELunarError = class(Exception);

  /// <summary>
  ///   음력 날짜 한 벌. <c>IsLeapMonth</c> 는 그 달이 <b>윤달</b>인지를 나타냅니다
  ///   (윤5월과 5월은 <c>Month</c> 가 둘 다 5 이고 이 값으로만 구분됩니다).
  /// </summary>
  TLunarDate = record
    Year: Integer;
    Month: Integer;
    Day: Integer;
    IsLeapMonth: Boolean;

    /// <summary>
    ///   <c>'2024년 8월 15일'</c> 형태로. 윤달이면 <c>'윤'</c> 이 붙습니다.
    /// </summary>
    function ToString: string;

    /// <summary>
    ///   <c>'8.15'</c> 처럼 짧게. 윤달이면 <c>'윤8.15'</c>. 달력 칸에 곁들여 쓰는 용도입니다.
    /// </summary>
    function ToShortString: string;
  end;

/// <summary>지원하는 가장 이른 음력 연도.</summary>
function LunarMinYear: Integer;

/// <summary>지원하는 가장 늦은 음력 연도.</summary>
function LunarMaxYear: Integer;

/// <summary>
///   양력 날짜가 변환 가능한 범위 안인지 확인합니다. 표시용 코드가 매 칸마다 예외를
///   받지 않고 넘어갈 수 있도록 제공합니다.
/// </summary>
function IsLunarConvertible(ADate: TDate): Boolean;

/// <summary>
///   양력 → 음력.
/// </summary>
/// <param name="ADate">변환할 양력 날짜.</param>
/// <returns>대응하는 음력 날짜.</returns>
/// <exception cref="ELunarError">지원 범위를 벗어난 경우</exception>
function SolarToLunar(ADate: TDate): TLunarDate;

/// <summary>
///   음력 → 양력.
/// </summary>
/// <param name="AYear">음력 연도.</param>
/// <param name="AMonth">음력 월(1~12).</param>
/// <param name="ADay">음력 일(1~30).</param>
/// <param name="AIsLeapMonth">윤달이면 True.</param>
/// <returns>대응하는 양력 날짜.</returns>
/// <exception cref="ELunarError">
///   지원 범위를 벗어났거나, 그 해에 없는 윤달을 지정했거나, 그 달에 없는 일자인 경우
/// </exception>
function LunarToSolar(AYear, AMonth, ADay: Integer; AIsLeapMonth: Boolean = False): TDate;

/// <summary>
///   그 음력 해의 윤달이 몇 월인지 돌려줍니다. 윤달이 없으면 0.
/// </summary>
/// <exception cref="ELunarError">지원 범위를 벗어난 경우</exception>
function LunarLeapMonth(AYear: Integer): Integer;

/// <summary>
///   음력 한 달의 날 수(29 또는 30).
/// </summary>
/// <exception cref="ELunarError">지원 범위를 벗어났거나 없는 달인 경우</exception>
function LunarDaysInMonth(AYear, AMonth: Integer; AIsLeapMonth: Boolean = False): Integer;

/// <summary>
///   그 음력 해의 간지(예: <c>'갑진'</c>).
/// </summary>
/// <exception cref="ELunarError">지원 범위를 벗어난 경우</exception>
function LunarYearGanji(AYear: Integer): string;

/// <summary>
///   그 음력 해의 띠(예: <c>'용'</c>).
/// </summary>
/// <exception cref="ELunarError">지원 범위를 벗어난 경우</exception>
function LunarYearZodiac(AYear: Integer): string;

type
  /// <summary>
  ///   음력 조회 묶음. 자유 함수(<c>LunarLeapMonth</c> 등)를 이름 충돌 없이 모아 둔 것입니다.
  /// </summary>
  /// <remarks>
  ///   주의: 같은 이름의 자유 함수를 여기서 다시 선언하지 않습니다. 그러면 두 유닛을 함께
  ///   <c>uses</c> 한 코드에서 <b>uses 순서가 어느 구현을 부를지 결정</b>합니다.
  ///   대신 <c>TLunar.LeapMonth(2025)</c> 처럼 <b>타입을 통해</b> 부릅니다.
  /// </remarks>
  TLunar = record
  public
    /// <summary>지원하는 가장 이른 음력 연도.</summary>
    class function MinYear: Integer; static; inline;

    /// <summary>지원하는 가장 늦은 음력 연도.</summary>
    class function MaxYear: Integer; static; inline;

    /// <summary>그 양력 날짜가 변환 가능한 범위 안인지.</summary>
    class function IsConvertible(const ADate: TDate): Boolean; static; inline;

    /// <summary>그 음력 해의 윤달(없으면 0).</summary>
    class function LeapMonth(AYear: Integer): Integer; static; inline;

    /// <summary>음력 한 달의 날 수(29 또는 30).</summary>
    class function DaysInMonth(AYear, AMonth: Integer;
      AIsLeapMonth: Boolean = False): Integer; static; inline;

    /// <summary>그 음력 해의 간지(예: <c>'갑진'</c>).</summary>
    class function Ganji(AYear: Integer): string; static; inline;

    /// <summary>그 음력 해의 띠(예: <c>'용'</c>).</summary>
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
