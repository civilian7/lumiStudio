/// <summary>
///   System.Holiday: public holidays of Korea. Computes fixed solar days, lunar-based days and
///   substitute holidays.
/// </summary>
/// <remarks>
///   <para>
///     Lunar-based holidays (Seollal, Chuseok, Buddha's Birthday) use a pre-converted table. They could be
///     computed with <c>System.Lunar</c> each time, but a table can be checked and compared by eye, and there is no
///     conversion cost when a calendar draws 42 cells on one screen. For how the table is generated and verified see
///     <c>docs/reference/holiday-table.md</c>.
///   </para>
///   <para>
///     Warning: temporary holidays (election days, government designations) cannot be predicted and are not
///     included. An app adds such a day once with <c>TKoreanHolidays.Add</c> or <c>AddFromFile</c>, and it applies
///     to all calendars and business day calculations.
///   </para>
/// </remarks>
unit System.Holiday;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  SHolidayYearOutOfRange = '%d년은 공휴일 표 범위(%d~%d)를 벗어납니다';
  { Warning: the names below are <c>for display</c>. Internal decisions (year substitute holidays took effect, whether
    Saturday is substituted) compare the original Korean of this table, so a value that went through
    <c>HolidayDisplayName</c> must not be used in comparisons again (see SubstituteFromYear and TriggersOnSaturday in
    the implementation). }
  SHolidayBadLine = '공휴일 자료 %d번째 줄을 읽을 수 없습니다: %s';
  SHolidayBadJson = '공휴일 자료의 JSON 형식이 맞지 않습니다';
  SHolidayNameMissing = '공휴일 이름이 비어 있습니다';
  SHolidayNewYearsDay = '새해첫날';
  SHolidayIndependenceMovementDay = '삼일절';
  SHolidayLaborDay = '노동절';
  SHolidayChildrensDay = '어린이날';
  SHolidayMemorialDay = '현충일';
  SHolidayConstitutionDay = '제헌절';
  SHolidayLiberationDay = '광복절';
  SHolidayNationalFoundationDay = '개천절';
  SHolidayHangulDay = '한글날';
  SHolidayChristmas = '성탄절';
  SHolidaySeollalEve = '설날 연휴';
  SHolidaySeollal = '설날';
  SHolidayChuseokEve = '추석 연휴';
  SHolidayChuseok = '추석';
  SHolidayBuddhaBirthday = '부처님오신날';
  SHolidaySubstitute = '대체공휴일';

type
  /// <summary>Raised when a holiday query is out of range.</summary>
  EHolidayError = class(Exception);

  /// <summary>Kind of holiday.</summary>
  THolidayKind = (
    /// <summary>Fixed solar day (New Year's Day, March 1st Movement Day etc.).</summary>
    hkFixed,
    /// <summary>Lunar-based day (Seollal, Chuseok, Buddha's Birthday).</summary>
    hkLunar,
    /// <summary>Substitute holiday.</summary>
    hkSubstitute,
    /// <summary>A day added by the app (<c>TKoreanHolidays.Add</c>): temporary holiday, election day.</summary>
    hkAdded
  );

  /// <summary>One holiday.</summary>
  THoliday = record
    Date: TDate;
    Name: string;
    Kind: THolidayKind;

    /// <summary>If this day is a substitute holiday, the name of the holiday that caused it.</summary>
    SubstituteFor: string;
  end;

  /// <summary>
  ///   Public holiday calculation of Korea.
  /// </summary>
  TKoreanHolidays = class
  strict private
    class function LunarRow(AYear: Integer; AIndex: Integer): TDate; static;
    class procedure CheckDate(ADate: TDate); static;
    class procedure AddDays(const ADays: TArray<THoliday>); static;
    class procedure NotifyChanged; static;
    class procedure CallListeners; static;
  public
    /// <summary>Earliest year the table holds.</summary>
    class function MinYear: Integer; static;

    /// <summary>Latest year the table holds.</summary>
    class function MaxYear: Integer; static;

    /// <summary>
    ///   Returns the holidays of one year in date order.
    /// </summary>
    /// <param name="AYear">Target year.</param>
    /// <param name="AUseSubstitute">
    ///   Whether to include substitute holidays (default True). If off, only statutory holidays are returned.
    /// </param>
    /// <exception cref="EHolidayError">Out of the table range</exception>
    class function ForYear(AYear: Integer; AUseSubstitute: Boolean = True): TArray<THoliday>; static;

    /// <summary>
    ///   Checks whether that date is a holiday.
    /// </summary>
    /// <param name="ADate">Date to check.</param>
    /// <param name="AName">Holiday name. Empty string if not one.</param>
    /// <param name="AUseSubstitute">Whether to include substitute holidays.</param>
    class function IsHoliday(ADate: TDate; out AName: string;
      AUseSubstitute: Boolean = True): Boolean; static;

    /// <summary>
    ///   Adds holidays not in the built-in data, such as temporary holidays and election days. Applies at once to all
    ///   calendars of this program (those with <c>UseKoreanHolidays</c> on) and to business day calculations.
    /// </summary>
    /// <remarks>
    ///   If the day was already added, its name is changed. For a day that is already a holiday or substitute holiday
    ///   in the built-in data, the built-in name still shows, so loading a whole year of holidays does not duplicate.
    ///   Added days do not create or shift substitute holidays. Can be called from any thread.
    /// </remarks>
    /// <param name="ADate">Date.</param>
    /// <param name="AName">Holiday name.</param>
    /// <exception cref="EHolidayError">Out of the table range or the name is empty</exception>
    class procedure Add(ADate: TDate; const AName: string); static;

    /// <summary>
    ///   Adds the holidays written in a text. Reads text with one per line like <c>'2026-06-03=지방선거일'</c> (empty
    ///   lines and <c>//</c> lines are skipped), or the JSON that <see cref="ToJson"/> produces.
    /// </summary>
    /// <remarks>If even one line is wrong, nothing is added.</remarks>
    /// <exception cref="EHolidayError">There is an unreadable line or a date outside the table range</exception>
    class procedure AddFromText(const AText: string); static;

    /// <summary>Reads from a UTF-8 file in the format of <see cref="AddFromText"/> and adds.</summary>
    /// <exception cref="EHolidayError">There is an unreadable line or a date outside the table range</exception>
    class procedure AddFromFile(const AFileName: string); static;

    /// <summary>Removes a day added with <see cref="Add"/>. Days of the built-in data are not removed.</summary>
    /// <returns>True if it was an added day and was removed.</returns>
    class function Remove(ADate: TDate): Boolean; static;

    /// <summary>Removes all added days.</summary>
    class procedure ClearAdded; static;

    /// <summary>Whether the day is neither Saturday, Sunday nor a holiday (including substitute holidays).</summary>
    /// <exception cref="EHolidayError">Out of the table range</exception>
    class function IsWorkday(ADate: TDate): Boolean; static;

    /// <summary>
    ///   Returns that day if it is a business day, otherwise the first business day after it: the calculation that
    ///   moves a filing or payment deadline falling on a Saturday, Sunday or holiday to the next business day.
    /// </summary>
    /// <exception cref="EHolidayError">Out of the table range</exception>
    class function WorkdayOnOrAfter(ADate: TDate): TDate; static;

    /// <summary>Installs a handler called when the added days change. It is called on the main thread.</summary>
    class procedure Subscribe(AHandler: TNotifyEvent); static;

    /// <summary>Removes a handler installed with <see cref="Subscribe"/>.</summary>
    class procedure Unsubscribe(AHandler: TNotifyEvent); static;

    /// <summary>
    ///   Fills in <c>date=name</c> form (the form <c>TCalendarWeekOptions.Holidays</c> reads).
    /// </summary>
    /// <param name="ATarget">List to fill. Existing content is cleared.</param>
    /// <param name="AFromYear">Start year.</param>
    /// <param name="AToYear">End year.</param>
    /// <param name="AUseSubstitute">Whether to include substitute holidays.</param>
    /// <exception cref="EHolidayError">Out of the table range</exception>
    class procedure FillStrings(ATarget: TStrings; AFromYear, AToYear: Integer;
      AUseSubstitute: Boolean = True); static;

    /// <summary>
    ///   Returns the holidays of a range of years as a JSON document.
    /// </summary>
    /// <exception cref="EHolidayError">Out of the table range</exception>
    class function ToJson(AFromYear, AToYear: Integer;
      AUseSubstitute: Boolean = True): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.SyncObjs,
  System.IOUtils,
  System.Json,
  System.Lang;
{$ENDREGION}

const
  HOLIDAY_MIN_YEAR = 1950;
  HOLIDAY_MAX_YEAR = 2050;

  { 음력 기준 공휴일의 양력 날짜를 미리 변환해 둔 표. 값은 MMDD 다.
    열 순서: 설날(음 1/1) · 추석(음 8/15) · 부처님오신날(음 4/8)

    주의: 손으로 고치지 말 것. 생성·검증 절차는 docs/reference/holiday-table.md 참조. }
  LUNAR_HOLIDAYS: array[HOLIDAY_MIN_YEAR..HOLIDAY_MAX_YEAR, 0..2] of SmallInt = (
{$I System.Holiday.LunarTable.inc}
  );

  IDX_SEOLLAL = 0;
  IDX_CHUSEOK = 1;
  IDX_BUDDHA  = 2;

type
  { 양력 고정 공휴일 정의. AFromYear 는 그 날이 공휴일이 된 해다. }
  TFixedHoliday = record
    Month: Byte;
    Day: Byte;
    FromYear: Word;
    Name: string;
  end;

const
  FIXED_HOLIDAYS: array[0..9] of TFixedHoliday = (
    (Month:  1; Day:  1; FromYear: 1950; Name: '새해첫날'),
    (Month:  3; Day:  1; FromYear: 1950; Name: '삼일절'),
    (Month:  5; Day:  1; FromYear: 2026; Name: '노동절'),
    (Month:  5; Day:  5; FromYear: 1975; Name: '어린이날'),
    (Month:  6; Day:  6; FromYear: 1956; Name: '현충일'),
    { 주의: 제헌절은 2008~2025 년에 공휴일이 아니었다(IsFixedActive). }
    (Month:  7; Day: 17; FromYear: 1950; Name: '제헌절'),
    (Month:  8; Day: 15; FromYear: 1950; Name: '광복절'),
    (Month: 10; Day:  3; FromYear: 1950; Name: '개천절'),
    { 주의: 한글날은 1991~2012 년에 공휴일이 아니었다가 2013 년에 다시 지정됐다.
      한 구간만 적을 수 없으므로 아래 IsFixedActive 에서 따로 처리한다. }
    (Month: 10; Day:  9; FromYear: 1949; Name: '한글날'),
    (Month: 12; Day: 25; FromYear: 1950; Name: '성탄절')
  );

{ 대체공휴일이 적용되기 시작한 해.

  주의: 공휴일마다 시행 시점이 다르다. 한 해로 뭉뚱그리면 과거 연도가 실제와 달라진다.
    설날·추석·어린이날 2014년, 삼일절·광복절·개천절·한글날 2021년,
    부처님오신날·성탄절 2023년, 노동절·제헌절 2026년(관공서의 공휴일에 관한 규정, 대통령령 제36290호). }
function SubstituteFromYear(const AName: string): Integer;
begin
  if (AName = '설날') or (AName = '설날 연휴') or (AName = '추석') or (AName = '추석 연휴') or
     (AName = '어린이날') then
  begin
    Exit(2014);
  end;

  if (AName = '삼일절') or (AName = '광복절') or (AName = '개천절') or (AName = '한글날') then
  begin
    Exit(2021);
  end;

  if (AName = '부처님오신날') or (AName = '성탄절') then
  begin
    Exit(2023);
  end;

  if (AName = '노동절') or (AName = '제헌절') then
  begin
    Exit(2026);
  end;

  { 새해첫날·현충일은 대체공휴일이 없다. }
  Result := MaxInt;
end;

{ 설날·추석 연휴는 <b>일요일</b>과 겹칠 때만 대체공휴일이 생긴다.
  나머지는 토·일요일 모두 해당한다. }
function TriggersOnSaturday(const AName: string): Boolean;
begin
  Result := (Pos('설날', AName) = 0) and (Pos('추석', AName) = 0);
end;

function IsFixedActive(const AFixed: TFixedHoliday; AYear: Integer): Boolean;
begin
  if AYear < AFixed.FromYear then
  begin
    Exit(False);
  end;

  { 한글날 — 1991~2012 는 공휴일이 아니었다. }
  if (AFixed.Month = 10) and (AFixed.Day = 9) and (AYear >= 1991) and (AYear <= 2012) then
  begin
    Exit(False);
  end;

  { 제헌절 — 2008~2025 는 공휴일이 아니었다. }
  if (AFixed.Month = 7) and (AFixed.Day = 17) and (AYear >= 2008) and (AYear <= 2025) then
  begin
    Exit(False);
  end;

  Result := True;
end;

procedure CheckYear(AYear: Integer);
begin
  if (AYear < HOLIDAY_MIN_YEAR) or (AYear > HOLIDAY_MAX_YEAR) then
  begin
    raise EHolidayError.Create(SRes(@SHolidayYearOutOfRange,
      [AYear, HOLIDAY_MIN_YEAR, HOLIDAY_MAX_YEAR]));
  end;
end;

type
  THolidayNameMap = record
    Source: string;
    Display: PResStringRec;
  end;

const
  { 원문 한글 → 표시용 resourcestring 대응표. }
  HOLIDAY_NAME_MAP: array[0..15] of THolidayNameMap = (
    (Source: '새해첫날'; Display: @SHolidayNewYearsDay),
    (Source: '삼일절'; Display: @SHolidayIndependenceMovementDay),
    (Source: '노동절'; Display: @SHolidayLaborDay),
    (Source: '어린이날'; Display: @SHolidayChildrensDay),
    (Source: '현충일'; Display: @SHolidayMemorialDay),
    (Source: '제헌절'; Display: @SHolidayConstitutionDay),
    (Source: '광복절'; Display: @SHolidayLiberationDay),
    (Source: '개천절'; Display: @SHolidayNationalFoundationDay),
    (Source: '한글날'; Display: @SHolidayHangulDay),
    (Source: '성탄절'; Display: @SHolidayChristmas),
    (Source: '설날 연휴'; Display: @SHolidaySeollalEve),
    (Source: '설날'; Display: @SHolidaySeollal),
    (Source: '추석 연휴'; Display: @SHolidayChuseokEve),
    (Source: '추석'; Display: @SHolidayChuseok),
    (Source: '부처님오신날'; Display: @SHolidayBuddhaBirthday),
    (Source: '대체공휴일'; Display: @SHolidaySubstitute)
  );

{ 주의: 공휴일 이름을 <b>표시용으로만</b> 옮긴다 — FIXED_HOLIDAYS 표·AddDay 호출의 원문 한글은
  SubstituteFromYear·TriggersOnSaturday 의 비교 키를 겸하므로 그대로 두고, 결과를 밖으로
  내보내기 <b>직전</b>(ForYear 끝)에서만 이 함수로 옮긴다. 사용자 정의 이름 등 표에 없는
  값은 그대로 돌려준다. }
function HolidayDisplayName(const AName: string): string;
begin
  Result := AName;

  for var LMap in HOLIDAY_NAME_MAP do
  begin
    if LMap.Source = AName then
    begin
      Result := SRes(LMap.Display);
      Break;
    end;
  end;
end;

var
  { 앱이 더한 날과 바뀔 때 부를 처리기. 잠금 하나가 둘을 지킨다.

    주의: 셋 다 0 으로 채워진 그대로 쓸 수 있는 것이어야 한다(initialization 에서 만들지 않는다). 실행 중에 적재한
      패키지의 달력이 이 유닛을 쓰면, rtl 을 링크했지만 이 유닛은 쓰지 않는 프로그램(lumidesign)에서는
      initialization 이 돌지 않는다. }
  AddedLock: TLightweightMREW;
  AddedDays: TArray<THoliday>;
  Listeners: TArray<TNotifyEvent>;

{ AddedDays 안의 자리. 없으면 -1. 잠근 채 부른다. }
function IndexOfAdded(ADate: TDate): Integer;
begin
  for var I := 0 to High(AddedDays) do
  begin
    if Trunc(AddedDays[I].Date) = Trunc(ADate) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{$REGION 'TKoreanHolidays'}

class function TKoreanHolidays.MinYear: Integer;
begin
  Result := HOLIDAY_MIN_YEAR;
end;

class function TKoreanHolidays.MaxYear: Integer;
begin
  Result := HOLIDAY_MAX_YEAR;
end;

class function TKoreanHolidays.LunarRow(AYear, AIndex: Integer): TDate;
begin
  CheckYear(AYear);

  var LMMDD := LUNAR_HOLIDAYS[AYear, AIndex];
  Result := EncodeDate(AYear, LMMDD div 100, LMMDD mod 100);
end;

class function TKoreanHolidays.ForYear(AYear: Integer; AUseSubstitute: Boolean): TArray<THoliday>;
var
  LList: TList<THoliday>;
  LTaken: TDictionary<Integer, string>;

  procedure AddDay(ADate: TDate; const AName: string; AKind: THolidayKind;
    const ASubstituteFor: string = '');
  begin
    var LItem := Default(THoliday);
    LItem.Date := ADate;
    LItem.Name := AName;
    LItem.Kind := AKind;
    LItem.SubstituteFor := ASubstituteFor;
    LList.Add(LItem);

    LTaken.AddOrSetValue(Trunc(ADate), AName);
  end;

begin
  CheckYear(AYear);

  LList := TList<THoliday>.Create;
  LTaken := TDictionary<Integer, string>.Create;
  try
    { 1) 양력 고정 공휴일 }
    for var I := Low(FIXED_HOLIDAYS) to High(FIXED_HOLIDAYS) do
    begin
      if not IsFixedActive(FIXED_HOLIDAYS[I], AYear) then
      begin
        Continue;
      end;

      AddDay(EncodeDate(AYear, FIXED_HOLIDAYS[I].Month, FIXED_HOLIDAYS[I].Day),
        FIXED_HOLIDAYS[I].Name, hkFixed);
    end;

    { 2) 음력 기준 공휴일. 설날·추석은 앞뒤 하루씩 붙어 사흘이다.

      주의: 설날 전날은 음력 12월 말일이라 달 크기(29/30)에 따라 날짜가 다르지만, 양력으로는
        언제나 "설날 하루 전"이다. 그래서 음력을 다시 계산하지 않고 -1 일로 구한다. }
    var LSeollal := LunarRow(AYear, IDX_SEOLLAL);
    AddDay(IncDay(LSeollal, -1), '설날 연휴', hkLunar);
    AddDay(LSeollal, '설날', hkLunar);
    AddDay(IncDay(LSeollal, 1), '설날 연휴', hkLunar);

    var LChuseok := LunarRow(AYear, IDX_CHUSEOK);
    AddDay(IncDay(LChuseok, -1), '추석 연휴', hkLunar);
    AddDay(LChuseok, '추석', hkLunar);
    AddDay(IncDay(LChuseok, 1), '추석 연휴', hkLunar);

    { 부처님오신날은 1975년부터 공휴일이다. }
    if AYear >= 1975 then
    begin
      AddDay(LunarRow(AYear, IDX_BUDDHA), '부처님오신날', hkLunar);
    end;

    { 3) 대체공휴일.

      주의: 원래 공휴일 목록을 먼저 다 만든 뒤에 계산한다. 만들면서 같이 하면 뒤에 추가될
        공휴일과의 겹침을 놓친다(2025년 어린이날·부처님오신날이 실제로 그런 경우다). }
    if AUseSubstitute then
    begin
      { 날짜순으로 훑어야 앞선 대체공휴일이 뒤 계산에 반영된다. }
      LList.Sort(TComparer<THoliday>.Construct(
        function(const A, B: THoliday): Integer
        begin
          Result := CompareDate(A.Date, B.Date);
        end));

      var LBase := LList.ToArray;

      for var I := 0 to High(LBase) do
      begin
        var LEligible := AYear >= SubstituteFromYear(LBase[I].Name);
        var LDow := DayOfWeek(LBase[I].Date);
        var LNeeds := LEligible and (LDow = 1);   // 일요일

        if LEligible and (LDow = 7) and TriggersOnSaturday(LBase[I].Name) then
        begin
          LNeeds := True;
        end;

        { 다른 공휴일과 겹쳐도 대체공휴일이 생긴다. 같은 날에 이름이 둘 이상이면 겹친 것이다.
          설날·추석 연휴는 사흘이 서로 다른 날이므로 겹침이 아니다.
          주의: 겹침은 <b>날짜 단위</b>로 한 번만 본다 — 같은 날의 첫 항목에서, 그날의 공휴일 중 하나라도 그해
            대체 대상이면 생긴다. 항목마다 따지면 정렬 순서(불안정 정렬)에 따라 원인이 바뀌고, 대체 시작 연도가 늦은
            쪽이 뒤에 오면 빠졌다(2017년 개천절 + 추석 연휴 → 10/6 대체공휴일). }
        if not LNeeds then
        begin
          var LCount := 0;
          var LAnyEligible := False;
          var LFirst := True;
          for var J := 0 to High(LBase) do
          begin
            if Trunc(LBase[J].Date) = Trunc(LBase[I].Date) then
            begin
              Inc(LCount);
              if AYear >= SubstituteFromYear(LBase[J].Name) then
              begin
                LAnyEligible := True;
              end;

              if J < I then
              begin
                LFirst := False;
              end;
            end;
          end;

          LNeeds := (LCount > 1) and LAnyEligible and LFirst;
        end;

        if not LNeeds then
        begin
          Continue;
        end;

        { 다음 평일 중 아직 공휴일이 아닌 첫 날.
          주의: 토요일도 건너뛴다 — 2021년 한글날(10/9 토)의 대체공휴일이 10/10(일)이 아니라
            10/11(월)이었던 것이 이 규칙 때문이다. }
        var LNext := IncDay(LBase[I].Date);
        var LGuard := 0;

        while (DayOfWeek(LNext) = 1) or (DayOfWeek(LNext) = 7) or
              LTaken.ContainsKey(Trunc(LNext)) do
        begin
          LNext := IncDay(LNext);
          Inc(LGuard);

          if LGuard > 30 then
          begin
            Break;   // 있을 수 없는 상황이지만 무한 루프는 막는다
          end;
        end;

        if LGuard <= 30 then
        begin
          AddDay(LNext, '대체공휴일', hkSubstitute, LBase[I].Name);
        end;
      end;
    end;

    { 4) 앱이 더한 날. 대체공휴일 계산이 끝난 뒤에 넣는다 — 받아 온 한 해 목록에 대체공휴일이 들어 있어도
      그 자리를 차지해 대체공휴일이 하루 밀리지 않는다. }
    AddedLock.BeginWrite;
    try
      for var LAdded in AddedDays do
      begin
        if (YearOf(LAdded.Date) = AYear) and not LTaken.ContainsKey(Trunc(LAdded.Date)) then
        begin
          AddDay(LAdded.Date, LAdded.Name, hkAdded);
        end;
      end;
    finally
      AddedLock.EndWrite;
    end;

    LList.Sort(TComparer<THoliday>.Construct(
      function(const A, B: THoliday): Integer
      begin
        Result := CompareDate(A.Date, B.Date);
      end));

    { 판정이 전부 끝난 뒤에만 표시용으로 옮긴다 — 위 판정은 원문 한글 이름을 키로 쓴다. }
    for var I := 0 to LList.Count - 1 do
    begin
      var LItem := LList[I];
      LItem.Name := HolidayDisplayName(LItem.Name);
      LItem.SubstituteFor := HolidayDisplayName(LItem.SubstituteFor);
      LList[I] := LItem;
    end;

    Result := LList.ToArray;
  finally
    LTaken.Free;
    LList.Free;
  end;
end;

class function TKoreanHolidays.IsHoliday(ADate: TDate; out AName: string;
  AUseSubstitute: Boolean): Boolean;
begin
  AName := '';
  ADate := DateOf(ADate);

  var LYear := YearOf(ADate);
  if (LYear < HOLIDAY_MIN_YEAR) or (LYear > HOLIDAY_MAX_YEAR) then
  begin
    Exit(False);
  end;

  for var LItem in ForYear(LYear, AUseSubstitute) do
  begin
    if Trunc(LItem.Date) = Trunc(ADate) then
    begin
      AName := LItem.Name;
      Exit(True);
    end;
  end;

  Result := False;
end;

class procedure TKoreanHolidays.CheckDate(ADate: TDate);
begin
  CheckYear(YearOf(ADate));
end;

class procedure TKoreanHolidays.AddDays(const ADays: TArray<THoliday>);
begin
  { 모두 살펴본 뒤에 넣는다 — 하나라도 틀리면 아무것도 더하지 않는다. }
  for var LDay in ADays do
  begin
    CheckDate(LDay.Date);
    if LDay.Name.Trim = '' then
    begin
      raise EHolidayError.Create(SRes(@SHolidayNameMissing));
    end;
  end;

  if Length(ADays) = 0 then
  begin
    Exit;
  end;

  AddedLock.BeginWrite;
  try
    for var LDay in ADays do
    begin
      var LIndex := IndexOfAdded(LDay.Date);
      if LIndex < 0 then
      begin
        LIndex := Length(AddedDays);
        AddedDays := AddedDays + [LDay];
      end;

      AddedDays[LIndex].Name := LDay.Name.Trim;
    end;
  finally
    AddedLock.EndWrite;
  end;

  NotifyChanged;
end;

class procedure TKoreanHolidays.Add(ADate: TDate; const AName: string);
begin
  var LDay := Default(THoliday);
  LDay.Date := DateOf(ADate);
  LDay.Name := AName;
  AddDays([LDay]);
end;

function ParseHolidayDate(const AText: string; out ADate: TDate): Boolean;
begin
  var LYear := 0;
  var LMonth := 0;
  var LDay := 0;
  var LValue: TDateTime := 0;
  var LParts := AText.Trim.Split(['-']);

  Result := (Length(LParts) = 3) and TryStrToInt(LParts[0], LYear) and TryStrToInt(LParts[1], LMonth) and
    TryStrToInt(LParts[2], LDay) and (LYear > 0) and (LYear <= 9999) and
    (LMonth >= 1) and (LMonth <= 12) and (LDay >= 1) and (LDay <= 31) and
    TryEncodeDate(LYear, LMonth, LDay, LValue);
  ADate := LValue;
end;

function ParseHolidayJson(const AText: string): TArray<THoliday>;
begin
  Result := [];

  var LParsed: TJsonBaseObject := nil;
  try
    LParsed := TJsonObject.Parse(AText);
  except
    on EJsonException do
    begin
      raise EHolidayError.Create(SRes(@SHolidayBadJson));
    end;
  end;

  try
    if not (LParsed is TJsonObject) or not TJsonObject(LParsed).Contains('years') then
    begin
      raise EHolidayError.Create(SRes(@SHolidayBadJson));
    end;

    var LYears := TJsonObject(LParsed).A['years'];
    for var I := 0 to LYears.Count - 1 do
    begin
      var LDays := LYears.O[I].A['holidays'];
      for var J := 0 to LDays.Count - 1 do
      begin
        var LItem := Default(THoliday);
        if not ParseHolidayDate(LDays.O[J].S['date'], LItem.Date) then
        begin
          raise EHolidayError.Create(SRes(@SHolidayBadJson));
        end;

        LItem.Name := LDays.O[J].S['name'];
        Result := Result + [LItem];
      end;
    end;
  finally
    LParsed.Free;
  end;
end;

class procedure TKoreanHolidays.AddFromText(const AText: string);
begin
  if AText.TrimLeft.StartsWith('{') then
  begin
    AddDays(ParseHolidayJson(AText));
    Exit;
  end;

  var LDays: TArray<THoliday> := [];
  var LLines := TStringList.Create;
  try
    LLines.Text := AText;
    for var I := 0 to LLines.Count - 1 do
    begin
      var LLine := LLines[I].Trim;
      if (LLine = '') or LLine.StartsWith('//') then
      begin
        Continue;
      end;

      var LItem := Default(THoliday);
      var LEqual := LLine.IndexOf('=');
      if (LEqual <= 0) or not ParseHolidayDate(LLine.Substring(0, LEqual), LItem.Date) or
        (LLine.Substring(LEqual + 1).Trim = '') then
      begin
        raise EHolidayError.Create(SRes(@SHolidayBadLine, [I + 1, LLine]));
      end;

      LItem.Name := LLine.Substring(LEqual + 1);
      LDays := LDays + [LItem];
    end;
  finally
    LLines.Free;
  end;

  AddDays(LDays);
end;

class procedure TKoreanHolidays.AddFromFile(const AFileName: string);
begin
  AddFromText(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

class function TKoreanHolidays.Remove(ADate: TDate): Boolean;
begin
  AddedLock.BeginWrite;
  try
    var LIndex := IndexOfAdded(ADate);
    Result := LIndex >= 0;
    if Result then
    begin
      Delete(AddedDays, LIndex, 1);
    end;
  finally
    AddedLock.EndWrite;
  end;

  if Result then
  begin
    NotifyChanged;
  end;
end;

class procedure TKoreanHolidays.ClearAdded;
begin
  AddedLock.BeginWrite;
  try
    if Length(AddedDays) = 0 then
    begin
      Exit;
    end;

    AddedDays := nil;
  finally
    AddedLock.EndWrite;
  end;

  NotifyChanged;
end;

class function TKoreanHolidays.IsWorkday(ADate: TDate): Boolean;
begin
  { 표 밖의 해는 토·일요일만 보고 답하지 않는다 — 틀린 기한이 조용히 나간다. }
  CheckDate(ADate);

  var LName := '';
  Result := not (DayOfWeek(ADate) in [1, 7]) and not IsHoliday(ADate, LName);
end;

class function TKoreanHolidays.WorkdayOnOrAfter(ADate: TDate): TDate;
begin
  Result := DateOf(ADate);
  while not IsWorkday(Result) do
  begin
    Result := IncDay(Result);
  end;
end;

class procedure TKoreanHolidays.Subscribe(AHandler: TNotifyEvent);
begin
  AddedLock.BeginWrite;
  try
    Listeners := Listeners + [AHandler];
  finally
    AddedLock.EndWrite;
  end;
end;

class procedure TKoreanHolidays.Unsubscribe(AHandler: TNotifyEvent);
begin
  AddedLock.BeginWrite;
  try
    for var I := High(Listeners) downto 0 do
    begin
      if (TMethod(Listeners[I]).Code = TMethod(AHandler).Code) and
        (TMethod(Listeners[I]).Data = TMethod(AHandler).Data) then
      begin
        Delete(Listeners, I, 1);
        Break;
      end;
    end;
  finally
    AddedLock.EndWrite;
  end;
end;

class procedure TKoreanHolidays.CallListeners;
begin
  { 잠근 채 부르지 않는다 — 처리기가 공휴일을 다시 묻는다. }
  var LCopy: TArray<TNotifyEvent> := [];
  AddedLock.BeginWrite;
  try
    LCopy := Copy(Listeners);
  finally
    AddedLock.EndWrite;
  end;

  for var LHandler in LCopy do
  begin
    LHandler(nil);
  end;
end;

class procedure TKoreanHolidays.NotifyChanged;
begin
  { 달력은 화면 것이라 주 스레드에서 알린다. 듣는 것이 없으면(화면 없는 프로그램) 줄도 세우지 않는다. }
  AddedLock.BeginWrite;
  try
    if Length(Listeners) = 0 then
    begin
      Exit;
    end;
  finally
    AddedLock.EndWrite;
  end;

  if TThread.CurrentThread.ThreadID = MainThreadID then
  begin
    CallListeners;
  end
  else
  begin
    TThread.Queue(nil,
      procedure
      begin
        CallListeners;
      end);
  end;
end;

class procedure TKoreanHolidays.FillStrings(ATarget: TStrings;
  AFromYear, AToYear: Integer; AUseSubstitute: Boolean);
begin
  CheckYear(AFromYear);
  CheckYear(AToYear);

  ATarget.BeginUpdate;
  try
    ATarget.Clear;

    for var LYear := AFromYear to AToYear do
    begin
      for var LItem in ForYear(LYear, AUseSubstitute) do
      begin
        { 대체공휴일은 원인이 된 공휴일을 이름에 함께 적는다 — 달력에서 "대체공휴일"만
          보이면 무엇 때문인지 알 수 없다. }
        var LName := LItem.Name;
        if LItem.SubstituteFor <> '' then
        begin
          LName := Format('%s(%s)', [LItem.Name, LItem.SubstituteFor]);
        end;

        ATarget.Add(Format('%s=%s', [FormatDateTime('yyyy-mm-dd', LItem.Date), LName]));
      end;
    end;
  finally
    ATarget.EndUpdate;
  end;
end;

class function TKoreanHolidays.ToJson(AFromYear, AToYear: Integer;
  AUseSubstitute: Boolean): string;
const
  KIND_NAMES: array[THolidayKind] of string = ('fixed', 'lunar', 'substitute', 'added');
begin
  CheckYear(AFromYear);
  CheckYear(AToYear);

  var LRoot := TJsonObject.Create;
  try
    LRoot.S['country'] := 'KR';
    LRoot.I['fromYear'] := AFromYear;
    LRoot.I['toYear'] := AToYear;
    LRoot.B['includesSubstitute'] := AUseSubstitute;

    { 자식은 부모가 소유한다 — 만들어 붙이지 않으므로 Free 도 필요 없다. }
    var LYears := LRoot.A['years'];

    for var LYear := AFromYear to AToYear do
    begin
      var LYearObj := LYears.AddObject;
      LYearObj.I['year'] := LYear;

      var LDays := LYearObj.A['holidays'];

      for var LItem in ForYear(LYear, AUseSubstitute) do
      begin
        var LDay := LDays.AddObject;
        LDay.S['date'] := FormatDateTime('yyyy-mm-dd', LItem.Date);
        LDay.S['name'] := LItem.Name;
        LDay.S['kind'] := KIND_NAMES[LItem.Kind];

        if LItem.SubstituteFor <> '' then
        begin
          LDay.S['substituteFor'] := LItem.SubstituteFor;
        end;
      end;
    end;

    { 사람이 읽는 자료라 들여쓴다 — 공휴일 이름은 현재 UI 언어(SRes)를 따르고, 비 ASCII
      문자는 System.Json 기본값(EscapeAllNonASCIIChars=False)대로 이스케이프하지 않는다. }
    Result := LRoot.ToJSON(False);
  finally
    LRoot.Free;
  end;
end;

{$ENDREGION}

end.
