/// <summary>
///   달력 계열 컨트롤이 공유하는 그룹 프로퍼티 — 주의 시작 요일과 주말·공휴일 표시.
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
  ///   주의 시작 요일. <c>dowLocale</c> 은 윈도우 지역 설정을 따릅니다.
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

  /// <summary>델파이의 <c>TMonthCalColors</c> — 달력의 색 묶음(<c>CalColors</c>).</summary>
  /// <remarks>
  ///   기본은 모두 <c>clNone</c>(테마 색)이다. 준 색은 테마와 스타일시트보다 앞서고 어두운 테마에서도 그대로이니, 바탕을
  ///   주었으면 글자색도 함께 준다. 주말·공휴일 색(<see cref="TCalendarWeekOptions"/>)과 고른 날의 강조는 이것과 별개다.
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
    /// <summary>달력 전체의 바탕.</summary>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>날짜와 요일, 맨 아래 "오늘"의 글자.</summary>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
    /// <summary>년·월 제목 줄의 바탕.</summary>
    property TitleBackColor: TColor read FTitleBackColor write SetTitleBackColor default clNone;
    /// <summary>년·월 제목 줄의 글자와 화살표.</summary>
    property TitleTextColor: TColor read FTitleTextColor write SetTitleTextColor default clNone;
    /// <summary>날짜가 놓인 자리의 바탕.</summary>
    property MonthBackColor: TColor read FMonthBackColor write SetMonthBackColor default clNone;
    /// <summary>앞뒤 달의 날짜 글자.</summary>
    property TrailingTextColor: TColor read FTrailingTextColor write SetTrailingTextColor default clNone;
  end;

  /// <summary>
  ///   주말·공휴일을 다른 색으로 표시하는 설정 묶음.
  /// </summary>
  /// <remarks>
  ///   공휴일 글자색의 기본은 빨강이고, 나머지 색은 <c>clNone</c> 이 기본입니다. <c>clNone</c> 이면 컨트롤이
  ///   <b>테마 색</b>을 씁니다.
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

    { 내장 공휴일은 연도 단위로 한 번만 계산해 둔다 — 달력은 한 화면에 42칸을 그린다. }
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
    ///   실제로 적용할 주 시작 요일을 1(일)~7(토) 로 돌려줍니다.
    ///   <c>dowLocale</c> 이면 윈도우 지역 설정(<c>SysLocale</c>)을 조회합니다.
    /// </summary>
    function  EffectiveFirstDay: Integer;

    /// <summary>
    ///   그 날짜가 공휴일이면 True 이고 <paramref name="AName"/> 에 이름이 담깁니다.
    /// </summary>
    /// <param name="ADate">확인할 날짜.</param>
    /// <param name="AName">공휴일 이름. 공휴일이 아니면 빈 문자열.</param>
    function  IsHoliday(ADate: TDate; out AName: string): Boolean;

    /// <summary>그 날짜가 토요일 또는 일요일인지.</summary>
    function  IsWeekend(ADate: TDate): Boolean;

    /// <summary>
    ///   대한민국 공휴일을 <see cref="Holidays"/> 목록에 <b>펼쳐 넣습니다</b>.
    ///   넣고 나면 평범한 사용자 정의 공휴일과 같아져 개별 수정·삭제가 가능합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="UseKoreanHolidays"/> 를 켜는 것과 다릅니다. 그쪽은 목록을 건드리지 않고
    ///   그릴 때마다 내장 자료를 조회합니다. 이 메서드는 <b>목록에 글로 적어 넣습니다</b> —
    ///   임시공휴일을 덧붙이거나 특정 해만 이름을 고치고 싶을 때 씁니다.
    /// </remarks>
    /// <param name="AFromYear">시작 연도.</param>
    /// <param name="AToYear">끝 연도.</param>
    procedure LoadKoreanHolidays(AFromYear, AToYear: Integer);

    /// <summary>
    ///   그 날짜에 쓸 글자색을 돌려줍니다. 해당하는 색이 <c>clNone</c> 이면
    ///   <paramref name="ADefault"/> 를 그대로 돌려줍니다.
    /// </summary>
    /// <remarks>
    ///   주의: 우선순위는 <b>공휴일 → 일요일 → 토요일</b> 입니다. 공휴일이 일요일과 겹쳐도
    ///   공휴일 색이 이깁니다 — 그날이 쉬는 날이라는 정보가 더 중요합니다.
    /// </remarks>
    function  TextColorFor(ADate: TDate; ADefault: TColor): TColor;
  published
    /// <summary>주의 시작 요일. 기본 <c>dowLocale</c>(윈도우 지역 설정).</summary>
    property FirstDay: TFirstDayOfWeek read FFirstDay write SetFirstDay default dowLocale;

    /// <summary>
    ///   공휴일의 날짜와 이름 글자색. 기본 <c>clRed</c>. <c>clNone</c> 이면 다른 날과 같은 테마 색을 씁니다.
    /// </summary>
    property HolidayColor: TColor read FHolidayColor write SetHolidayColor default clRed;

    /// <summary>
    ///   공휴일 목록. 한 줄에 하나씩 <c>날짜=이름</c> 형식으로 적습니다.
    ///
    ///   <para><c>2026-01-01=새해첫날</c> — 그 해 그 날만</para> {lint:keep}
    ///   <para><c>*-03-01=삼일절</c> — 해마다 반복(연도 자리에 <c>*</c>)</para>
    /// </summary>
    /// <remarks>
    ///   주의: 음력 공휴일(설날·추석)은 해마다 양력 날짜가 달라 반복으로 적을 수 없습니다.
    ///   <c>System.Lunar</c> 로 계산해 연도별 줄을 채우십시오.
    /// </remarks>
    property Holidays: TStrings read GetHolidays write SetHolidays;

    /// <summary>토요일 글자색. <c>clNone</c> 이면 테마 색을 씁니다.</summary>
    property SaturdayColor: TColor read FSaturdayColor write SetSaturdayColor default clNone;

    /// <summary>
    ///   주 번호(그 해 몇 번째 주)를 왼쪽에 표시할지 여부. 컨트롤이 지원할 때만 반영됩니다.
    /// </summary>
    property ShowWeekNumbers: Boolean read FShowWeekNumbers write SetShowWeekNumbers default False;

    /// <summary>
    ///   <b>대체공휴일</b>을 적용할지 여부(기본 True). <see cref="UseKoreanHolidays"/> 가
    ///   켜져 있을 때만 의미가 있습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 공휴일마다 대체공휴일 시행 시점이 다릅니다(설날·추석·어린이날 2014년,
    ///   삼일절·광복절·개천절·한글날 2021년, 부처님오신날·성탄절 2023년, 노동절·제헌절 2026년).
    ///   과거 연도를 그리면 그 해 기준으로 계산됩니다.
    /// </remarks>
    property SubstituteHolidays: Boolean read FSubstituteHolidays write SetSubstituteHolidays default True;

    /// <summary>일요일 글자색. <c>clNone</c> 이면 테마 색을 씁니다.</summary>
    property SundayColor: TColor read FSundayColor write SetSundayColor default clNone;

    /// <summary>
    ///   대한민국 공휴일을 <b>내장 자료로</b> 표시할지 여부(기본 False).
    ///   켜면 <see cref="Holidays"/> 에 아무것도 적지 않아도 새해첫날·설날·추석 등이 표시됩니다.
    /// </summary>
    /// <remarks>
    ///   <para>사용자가 <see cref="Holidays"/> 에 적은 날이 <b>내장 자료보다 우선</b>합니다 —
    ///   같은 날에 회사 창립기념일을 적으면 그 이름이 나옵니다.</para>
    ///   <para>주의: 임시공휴일(선거일·정부 지정)은 예측할 수 없어 내장 자료에 없습니다.
    ///   <c>System.Holiday</c> 의 <c>TKoreanHolidays.Add</c>·<c>AddFromFile</c> 로 한 번 더하면 이 속성을 켠
    ///   모든 달력에 나옵니다. 이 달력에만 표시할 날은 <see cref="Holidays"/> 에 적습니다.</para>
    /// </remarks>
    property UseKoreanHolidays: Boolean read FUseKoreanHolidays write SetUseKoreanHolidays default False;

    /// <summary>
    ///   주말 칸의 배경색. <c>clNone</c>(기본)이면 배경을 따로 칠하지 않습니다.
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
