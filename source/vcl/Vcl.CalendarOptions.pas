/// <summary>
///   Group properties shared by the calendar family of controls: first day of the week and weekend/holiday
///   marking.
/// </summary>
unit Vcl.CalendarOptions;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.DateUtils,
  System.Generics.Collections,
  Vcl.PropertyTypes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   First day of the week. <c>dowLocale</c> follows the Windows regional settings.
  /// </summary>
  TFirstDayOfWeek = (
    dowLocale,
    dowSunday,
    dowMonday,
    dowTuesday,
    dowWednesday,
    dowThursday,
    dowFriday,
    dowSaturday
  );

  /// <summary>Delphi's <c>TMonthCalColors</c>: the set of calendar colors (<c>CalColors</c>).</summary>
  /// <remarks>
  ///   By default all are <c>clNone</c> (theme colors). A given color takes precedence over theme and style sheet
  ///   and stays in a dark theme too, so when you give a background give the text color as well. The weekend and
  ///   holiday colors (<see cref="TCalendarWeekOptions"/>) and the highlight of the selected day are separate.
  /// </remarks>
  TMonthCalColors = class(TProperty)
  private
    FBackColor: TColor;
    FMonthBackColor: TColor;
    FTextColor: TColor;
    FTitleBackColor: TColor;
    FTitleTextColor: TColor;
    FTrailingTextColor: TColor;
    procedure SetBackColor(AValue: TColor);
    procedure SetMonthBackColor(AValue: TColor);
    procedure SetTextColor(AValue: TColor);
    procedure SetTitleBackColor(AValue: TColor);
    procedure SetTitleTextColor(AValue: TColor);
    procedure SetTrailingTextColor(AValue: TColor);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Background of the whole calendar.</summary>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>Text of dates and weekdays and of the "오늘" (Today) line at the bottom.</summary>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
    /// <summary>Background of the year/month title row.</summary>
    property TitleBackColor: TColor read FTitleBackColor write SetTitleBackColor default clNone;
    /// <summary>Text and arrows of the year/month title row.</summary>
    property TitleTextColor: TColor read FTitleTextColor write SetTitleTextColor default clNone;
    /// <summary>Background where the dates are placed.</summary>
    property MonthBackColor: TColor read FMonthBackColor write SetMonthBackColor default clNone;
    /// <summary>Text of dates of the previous and next months.</summary>
    property TrailingTextColor: TColor read FTrailingTextColor write SetTrailingTextColor default clNone;
  end;

  /// <summary>
  ///   Set of settings that mark weekends and holidays in a different color.
  /// </summary>
  /// <remarks>
  ///   The default holiday text color is red, and the other colors default to <c>clNone</c>. With <c>clNone</c> the
  ///   control uses the theme color.
  /// </remarks>
  TCalendarWeekOptions = class(TProperty)
  private
    FFirstDay: TFirstDayOfWeek;
    FHolidayColor: TColor;
    FHolidays: TStringList;
    FSaturdayColor: TColor;
    FShowWeekNumbers: Boolean;
    FSundayColor: TColor;
    FWeekendBackColor: TColor;

    FSubstituteHolidays: Boolean;
    FUseKoreanHolidays: Boolean;

    FHolidayCache: TDictionary<Integer, string>;
    FHolidayCacheValid: Boolean;

    { Built-in holidays are computed once per year: a calendar draws 42 cells on one screen. }
    FKoreanCache: TDictionary<Integer, string>;
    FKoreanCachedYears: TList<Integer>;

    function  GetHolidays: TStrings;
    procedure HolidaysChanged(ASender: TObject);
    procedure RebuildHolidayCache;
    procedure SetFirstDay(AValue: TFirstDayOfWeek);
    procedure SetHolidayColor(AValue: TColor);
    procedure SetHolidays(AValue: TStrings);
    procedure SetSaturdayColor(AValue: TColor);
    procedure EnsureKoreanYear(AYear: Integer);
    procedure InvalidateKoreanCache;
    procedure KoreanHolidaysChanged(ASender: TObject);
    procedure SetShowWeekNumbers(AValue: Boolean);
    procedure SetSubstituteHolidays(AValue: Boolean);
    procedure SetUseKoreanHolidays(AValue: Boolean);
    procedure SetSundayColor(AValue: TColor);
    procedure SetWeekendBackColor(AValue: TColor);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   Returns the effective first day of the week as 1 (Sunday) to 7 (Saturday).
    ///   For <c>dowLocale</c> the Windows regional settings (<c>SysLocale</c>) are queried.
    /// </summary>
    function  EffectiveFirstDay: Integer;

    /// <summary>
    ///   True if the date is a holiday, with its name in <paramref name="AName"/>.
    /// </summary>
    /// <param name="ADate">Date to check.</param>
    /// <param name="AName">Holiday name. An empty string if not a holiday.</param>
    function  IsHoliday(ADate: TDate; out AName: string): Boolean;

    /// <summary>Whether the date is a Saturday or Sunday.</summary>
    function  IsWeekend(ADate: TDate): Boolean;

    /// <summary>
    ///   Expands the Korean public holidays into the <see cref="Holidays"/> list.
    ///   Once inserted they are the same as ordinary user-defined holidays and can be edited or deleted
    ///   individually.
    /// </summary>
    /// <remarks>
    ///   Warning: this differs from turning on <see cref="UseKoreanHolidays"/>, which does not touch the list and
    ///   queries the built-in data every time it draws. This method writes entries into the list as text: use it
    ///   when you want to add temporary holidays or change the name for a particular year only.
    /// </remarks>
    /// <param name="AFromYear">First year.</param>
    /// <param name="AToYear">Last year.</param>
    procedure LoadKoreanHolidays(AFromYear, AToYear: Integer);

    /// <summary>
    ///   Returns the text color for that date. If the applicable color is <c>clNone</c>,
    ///   <paramref name="ADefault"/> is returned as it is.
    /// </summary>
    /// <remarks>
    ///   Warning: the priority is holiday → Sunday → Saturday. When a holiday coincides with a Sunday, the holiday
    ///   color wins: that it is a day off is the more important information.
    /// </remarks>
    function  TextColorFor(ADate: TDate; ADefault: TColor): TColor;
  published
    /// <summary>First day of the week. The default is <c>dowLocale</c> (Windows regional settings).</summary>
    property FirstDay: TFirstDayOfWeek read FFirstDay write SetFirstDay default dowLocale;

    /// <summary>
    ///   Text color of holiday dates and names. The default is <c>clRed</c>. With <c>clNone</c> the same theme color
    ///   as other days is used.
    /// </summary>
    property HolidayColor: TColor read FHolidayColor write SetHolidayColor default clRed;

    /// <summary>
    ///   Holiday list. One per line in the form <c>date=name</c>.
    ///
    ///   <para><c>2026-01-01=New Year</c>: that day of that year only</para> {lint:keep}
    ///   <para><c>*-03-01=Independence Day</c>: repeats every year (<c>*</c> in the year position)</para>
    /// </summary>
    /// <remarks>
    ///   Warning: lunar holidays (Lunar New Year, Chuseok) fall on a different solar date each year and cannot be
    ///   written as repeating. Compute them with <c>System.Lunar</c> and fill in a line per year.
    /// </remarks>
    property Holidays: TStrings read GetHolidays write SetHolidays;

    /// <summary>Saturday text color. With <c>clNone</c> the theme color is used.</summary>
    property SaturdayColor: TColor read FSaturdayColor write SetSaturdayColor default clNone;

    /// <summary>
    ///   Whether to show the week number (which week of the year) on the left. Applied only when the control
    ///   supports it.
    /// </summary>
    property ShowWeekNumbers: Boolean read FShowWeekNumbers write SetShowWeekNumbers default False;

    /// <summary>
    ///   Whether to apply substitute holidays (default True). Meaningful only when
    ///   <see cref="UseKoreanHolidays"/> is on.
    /// </summary>
    /// <remarks>
    ///   Warning: the year substitute holidays took effect differs per holiday (Lunar New Year, Chuseok and
    ///   Children's Day 2014; Independence Movement Day, Liberation Day, National Foundation Day and Hangul Day
    ///   2021; Buddha's Birthday and Christmas 2023; Labor Day and Constitution Day 2026).
    ///   Drawing past years computes by the rules of that year.
    /// </remarks>
    property SubstituteHolidays: Boolean read FSubstituteHolidays write SetSubstituteHolidays default True;

    /// <summary>Sunday text color. With <c>clNone</c> the theme color is used.</summary>
    property SundayColor: TColor read FSundayColor write SetSundayColor default clNone;

    /// <summary>
    ///   Whether to show Korean public holidays from built-in data (default False).
    ///   When on, New Year's Day, Lunar New Year, Chuseok and so on are shown even with nothing written in
    ///   <see cref="Holidays"/>.
    /// </summary>
    /// <remarks>
    ///   <para>Days the user wrote in <see cref="Holidays"/> take precedence over the built-in data: writing a
    ///   company anniversary on the same day shows that name.</para>
    ///   <para>Warning: temporary holidays (election days, government designations) cannot be predicted and are not
    ///   in the built-in data. Add them once with <c>TKoreanHolidays.Add</c> or <c>AddFromFile</c> of
    ///   <c>System.Holiday</c> and they appear in every calendar with this property on. Days to show only in this
    ///   calendar go in <see cref="Holidays"/>.</para>
    /// </remarks>
    property UseKoreanHolidays: Boolean read FUseKoreanHolidays write SetUseKoreanHolidays default False;

    /// <summary>
    ///   Background color of weekend cells. With <c>clNone</c> (default) no separate background is painted.
    /// </summary>
    property WeekendBackColor: TColor read FWeekendBackColor write SetWeekendBackColor default clNone;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Holiday;
{$ENDREGION}

{$REGION 'TMonthCalColors'}
constructor TMonthCalColors.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FBackColor := clNone;
  FTextColor := clNone;
  FTitleBackColor := clNone;
  FTitleTextColor := clNone;
  FMonthBackColor := clNone;
  FTrailingTextColor := clNone;
end;

procedure TMonthCalColors.Assign(ASource: TPersistent);
begin
  if not (ASource is TMonthCalColors) then
  begin
    inherited;
    Exit;
  end;

  var LSource := TMonthCalColors(ASource);
  FBackColor := LSource.FBackColor;
  FTextColor := LSource.FTextColor;
  FTitleBackColor := LSource.FTitleBackColor;
  FTitleTextColor := LSource.FTitleTextColor;
  FMonthBackColor := LSource.FMonthBackColor;
  FTrailingTextColor := LSource.FTrailingTextColor;

  Change(pcRepaint);
end;

procedure TMonthCalColors.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TMonthCalColors.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TMonthCalColors.SetTitleBackColor(AValue: TColor);
begin
  if FTitleBackColor <> AValue then
  begin
    FTitleBackColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TMonthCalColors.SetTitleTextColor(AValue: TColor);
begin
  if FTitleTextColor <> AValue then
  begin
    FTitleTextColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TMonthCalColors.SetMonthBackColor(AValue: TColor);
begin
  if FMonthBackColor <> AValue then
  begin
    FMonthBackColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TMonthCalColors.SetTrailingTextColor(AValue: TColor);
begin
  if FTrailingTextColor <> AValue then
  begin
    FTrailingTextColor := AValue;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TCalendarWeekOptions'}

constructor TCalendarWeekOptions.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FFirstDay := dowLocale;
  FHolidayColor := clRed;
  FSaturdayColor := clNone;
  FSundayColor := clNone;
  FWeekendBackColor := clNone;

  FSubstituteHolidays := True;

  FHolidays := TStringList.Create;
  FHolidays.OnChange := HolidaysChanged;

  FHolidayCache := TDictionary<Integer, string>.Create;
  FKoreanCache := TDictionary<Integer, string>.Create;
  FKoreanCachedYears := TList<Integer>.Create;
  TKoreanHolidays.Subscribe(KoreanHolidaysChanged);
end;

destructor TCalendarWeekOptions.Destroy;
begin
  TKoreanHolidays.Unsubscribe(KoreanHolidaysChanged);

  { 주의: 알림을 먼저 끊는다 — 해제 중 OnChange 가 돌면 이미 사라진 필드를 만진다. }
  FHolidays.OnChange := nil;
  FreeAndNil(FHolidays);
  FreeAndNil(FHolidayCache);
  FreeAndNil(FKoreanCache);
  FreeAndNil(FKoreanCachedYears);

  inherited;
end;

procedure TCalendarWeekOptions.Assign(ASource: TPersistent);
begin
  if not (ASource is TCalendarWeekOptions) then
  begin
    inherited;
    Exit;
  end;

  var LSrc := TCalendarWeekOptions(ASource);

  FFirstDay := LSrc.FFirstDay;
  FHolidayColor := LSrc.FHolidayColor;
  FSaturdayColor := LSrc.FSaturdayColor;
  FShowWeekNumbers := LSrc.FShowWeekNumbers;
  FSubstituteHolidays := LSrc.FSubstituteHolidays;
  FSundayColor := LSrc.FSundayColor;
  FUseKoreanHolidays := LSrc.FUseKoreanHolidays;
  InvalidateKoreanCache;
  FWeekendBackColor := LSrc.FWeekendBackColor;
  FHolidays.Assign(LSrc.FHolidays);   // OnChange → 캐시 무효화

  Change(pcRelayout);
end;

function TCalendarWeekOptions.GetHolidays: TStrings;
begin
  Result := FHolidays;
end;

procedure TCalendarWeekOptions.SetHolidays(AValue: TStrings);
begin
  { 주의: 참조를 갈아끼우지 않고 Assign — 대입하면 소유자가 둘이 되어 이중 해제가 난다. }
  FHolidays.Assign(AValue);
end;

procedure TCalendarWeekOptions.HolidaysChanged(ASender: TObject);
begin
  FHolidayCacheValid := False;
  Change(pcRepaint);
end;

{ 문자열 목록을 조회용 사전으로 바꾼다.

  주의: 달력은 한 화면에 42칸을 그리므로, 칸마다 목록을 훑으면 O(칸 × 공휴일) 이 된다.
    목록이 바뀔 때만 한 번 만들어 두고 조회는 사전으로 한다. }
procedure TCalendarWeekOptions.RebuildHolidayCache;
begin
  FHolidayCache.Clear;
  FHolidayCacheValid := True;

  for var I := 0 to FHolidays.Count - 1 do
  begin
    var LLine := FHolidays[I].Trim;
    if (LLine = '') or LLine.StartsWith('//') then
    begin
      Continue;
    end;

    var LEq := LLine.IndexOf('=');
    if LEq <= 0 then
    begin
      Continue;
    end;

    var LDatePart := LLine.Substring(0, LEq).Trim;
    var LName := LLine.Substring(LEq + 1).Trim;

    var LParts := LDatePart.Split(['-']);
    if Length(LParts) <> 3 then
    begin
      Continue;
    end;

    var LMonth := 0;
    var LDay := 0;
    if not TryStrToInt(LParts[1], LMonth) or not TryStrToInt(LParts[2], LDay) then
    begin
      Continue;
    end;

    { 키는 (연도, 월, 일)을 하나로 접은 정수다. 반복 공휴일은 연도 0 으로 둔다. }
    var LYear := 0;
    if LParts[0] <> '*' then
    begin
      if not TryStrToInt(LParts[0], LYear) then
      begin
        Continue;
      end;
    end;

    FHolidayCache.AddOrSetValue(LYear * 10000 + LMonth * 100 + LDay, LName);
  end;
end;

{ 그 해의 내장 공휴일을 캐시에 채운다. 이미 있으면 아무 것도 하지 않는다. }
procedure TCalendarWeekOptions.EnsureKoreanYear(AYear: Integer);
begin
  if FKoreanCachedYears.Contains(AYear) then
  begin
    Exit;
  end;

  FKoreanCachedYears.Add(AYear);

  { 범위 밖 연도는 조용히 넘어간다 — 달력이 그 해를 그린다고 예외를 띄울 수는 없다. }
  if (AYear < TKoreanHolidays.MinYear) or (AYear > TKoreanHolidays.MaxYear) then
  begin
    Exit;
  end;

  for var LItem in TKoreanHolidays.ForYear(AYear, FSubstituteHolidays) do
  begin
    var LName := LItem.Name;
    if LItem.SubstituteFor <> '' then
    begin
      LName := Format('%s(%s)', [LItem.Name, LItem.SubstituteFor]);
    end;

    { 주의: 같은 날 둘이면 이름을 잇는다 — 덮으면 어린이날과 부처님오신날이 겹친 날에 하나만 남았다. }
    var LExisting: string;
    if FKoreanCache.TryGetValue(Trunc(LItem.Date), LExisting) and (LExisting <> LName) then
    begin
      LName := LExisting + ', ' + LName;
    end;

    FKoreanCache.AddOrSetValue(Trunc(LItem.Date), LName);
  end;
end;

procedure TCalendarWeekOptions.InvalidateKoreanCache;
begin
  if Assigned(FKoreanCache) then
  begin
    FKoreanCache.Clear;
    FKoreanCachedYears.Clear;
  end;
end;

{ 앱이 공휴일을 더하거나 뺐다 — 켜 둔 달력은 바로 다시 그린다. }
procedure TCalendarWeekOptions.KoreanHolidaysChanged(ASender: TObject);
begin
  InvalidateKoreanCache;
  if FUseKoreanHolidays then
  begin
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.LoadKoreanHolidays(AFromYear, AToYear: Integer);
begin
  { 목록에 글로 적어 넣는다 — 넣고 나면 사용자 정의 공휴일과 구분되지 않는다.
    주의: FillStrings 는 대상을 먼저 비운다 — 목록에 바로 채우면 앱이 넣어 둔 창립기념일 같은 줄이 지워졌다. 따로 채워
    없는 줄만 더한다. }
  var LLines := TStringList.Create;
  try
    TKoreanHolidays.FillStrings(LLines, AFromYear, AToYear, FSubstituteHolidays);
    FHolidays.BeginUpdate;
    try
      for var LLine in LLines do
      begin
        if FHolidays.IndexOf(LLine) < 0 then
        begin
          FHolidays.Add(LLine);
        end;
      end;
    finally
      FHolidays.EndUpdate;
    end;
  finally
    LLines.Free;
  end;
end;

function TCalendarWeekOptions.IsHoliday(ADate: TDate; out AName: string): Boolean;
begin
  AName := '';

  if not FHolidayCacheValid then
  begin
    RebuildHolidayCache;
  end;

  var LYear := YearOf(ADate);

  { 주의: 사용자가 적은 날이 내장 자료보다 우선한다 — 같은 날에 회사 행사를 적었으면
    '새해첫날' 이 아니라 그 이름이 나와야 한다. }
  if FHolidayCache.Count > 0 then
  begin
    var LKey := LYear * 10000 + MonthOf(ADate) * 100 + DayOf(ADate);

    { 그 해 지정이 먼저다 — 반복 공휴일을 특정 해만 다른 이름으로 덮어쓸 수 있어야 한다. }
    if FHolidayCache.TryGetValue(LKey, AName) then
    begin
      Exit(True);
    end;

    if FHolidayCache.TryGetValue(MonthOf(ADate) * 100 + DayOf(ADate), AName) then
    begin
      Exit(True);
    end;
  end;

  if not FUseKoreanHolidays then
  begin
    Exit(False);
  end;

  EnsureKoreanYear(LYear);
  Result := FKoreanCache.TryGetValue(Trunc(ADate), AName);
end;

function TCalendarWeekOptions.IsWeekend(ADate: TDate): Boolean;
begin
  var LDow := DayOfWeek(ADate);
  Result := (LDow = 1) or (LDow = 7);
end;

function TCalendarWeekOptions.EffectiveFirstDay: Integer;
var
  LBuf: array[0..7] of Char;
begin
  if FFirstDay <> dowLocale then
  begin
    { dowSunday = 1 … dowSaturday = 7 로 그대로 대응된다. }
    Exit(Ord(FFirstDay));
  end;

  { 윈도우는 0=월 … 6=일 로 답한다. DayOfWeek 규약(1=일 … 7=토)으로 옮긴다. }
  if GetLocaleInfo(LOCALE_USER_DEFAULT, LOCALE_IFIRSTDAYOFWEEK, LBuf, Length(LBuf)) > 0 then
  begin
    var LValue := 0;
    if TryStrToInt(string(LBuf), LValue) and (LValue >= 0) and (LValue <= 6) then
    begin
      Exit((LValue + 1) mod 7 + 1);
    end;
  end;

  Result := 1;   // 조회 실패 시 일요일
end;

function TCalendarWeekOptions.TextColorFor(ADate: TDate; ADefault: TColor): TColor;
begin
  Result := ADefault;

  { 주의: 공휴일이 가장 세다. 일요일과 겹쳐도 "쉬는 날"이라는 정보가 더 중요하다. }
  var LName := '';
  if IsHoliday(ADate, LName) and (FHolidayColor <> clNone) then
  begin
    Exit(FHolidayColor);
  end;

  case DayOfWeek(ADate) of
    1:
      begin
        if FSundayColor <> clNone then
        begin
          Result := FSundayColor;
        end;
      end;

    7:
      begin
        if FSaturdayColor <> clNone then
        begin
          Result := FSaturdayColor;
        end;
      end;
  end;
end;

procedure TCalendarWeekOptions.SetFirstDay(AValue: TFirstDayOfWeek);
begin
  if FFirstDay <> AValue then
  begin
    FFirstDay := AValue;
    { 시작 요일이 바뀌면 칸에 놓이는 날짜가 전부 달라진다 — 재도색만으로는 부족하다. }
    Change(pcRelayout);
  end;
end;

procedure TCalendarWeekOptions.SetHolidayColor(AValue: TColor);
begin
  if FHolidayColor <> AValue then
  begin
    FHolidayColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetSaturdayColor(AValue: TColor);
begin
  if FSaturdayColor <> AValue then
  begin
    FSaturdayColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetSundayColor(AValue: TColor);
begin
  if FSundayColor <> AValue then
  begin
    FSundayColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetWeekendBackColor(AValue: TColor);
begin
  if FWeekendBackColor <> AValue then
  begin
    FWeekendBackColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetUseKoreanHolidays(AValue: Boolean);
begin
  if FUseKoreanHolidays <> AValue then
  begin
    FUseKoreanHolidays := AValue;
    InvalidateKoreanCache;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetSubstituteHolidays(AValue: Boolean);
begin
  if FSubstituteHolidays <> AValue then
  begin
    FSubstituteHolidays := AValue;
    { 대체공휴일이 켜지고 꺼지면 그 해 목록 자체가 달라진다 — 캐시를 버려야 한다. }
    InvalidateKoreanCache;
    Change(pcRepaint);
  end;
end;

procedure TCalendarWeekOptions.SetShowWeekNumbers(AValue: Boolean);
begin
  if FShowWeekNumbers <> AValue then
  begin
    FShowWeekNumbers := AValue;
    Change(pcRelayout);
  end;
end;

{$ENDREGION}

end.
