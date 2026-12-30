/// <summary>
///   Date and time types: what <c>System.DateUtils</c> lacks
///   (counterparts of .NET <c>DateOnly</c> · <c>TimeOnly</c> · <c>DateTimeOffset</c>) and time zones.
/// </summary>
unit System.DateTypes;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.TimeSpan,
  System.DateUtils;
{$ENDREGION}

resourcestring
  SNonExistentDate = '없는 날짜입니다: %d-%d-%d';
  SSerialNumberOutOfRange = '일련번호가 범위를 벗어났습니다: %d (%d~%d)';
  SNonExistentTime = '없는 시각입니다: %d:%d:%d.%d';
  SMillisecondOutOfDayRange = '하루 범위를 벗어난 밀리초입니다: %d';
  SOffsetOutOfRange = '오프셋이 범위를 벗어났습니다: %d분 (±%d분)';
  SIso8601ParseFailed = 'ISO 8601 로 해석할 수 없습니다: %s';
  STimeZoneNotFound = '그런 시간대가 없습니다: %s';
  SLocalTimeZoneReadFailed = '이 컴퓨터의 시간대를 읽지 못했습니다';
  STimeZoneRuleReadFailed = '시간대 규칙을 읽지 못했습니다: %s (%d년)';
  SUtcToLocalConversionFailed = 'UTC → 지역 변환에 실패했습니다: %s';
  SLocalToUtcConversionFailed = '지역 → UTC 변환에 실패했습니다: %s';

type
  /// <summary>Raised when converting or parsing a date/time type fails.</summary>
  EDateError = class(Exception);

  /// <summary>
  ///   Value type that holds only a date. Counterpart of .NET <c>DateOnly</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: <c>TDate</c> is just an alias of <c>TDateTime</c>, so the compiler cannot stop a time from
  ///   getting mixed in. This type is a distinct record, so mixing them is a compile error: that is why it
  ///   exists.
  ///
  ///   Internally stored as a serial number with 0001-01-01 as 0 (same convention as .NET <c>DayNumber</c>).
  /// </remarks>
  TDateOnly = record
  strict private
    FDayNumber: Integer;

    function  GetDay: Word;
    function  GetDayOfWeek: Word;
    function  GetDayOfYear: Word;
    function  GetMonth: Word;
    function  GetYear: Word;
  public
    /// <summary>Creates from year, month and day.</summary>
    /// <exception cref="EDateError">The date does not exist (February 30, for example)</exception>
    class function Create(AYear, AMonth, ADay: Word): TDateOnly; static;

    /// <summary>Takes only the date part of a <c>TDateTime</c>. The time is discarded.</summary>
    class function FromDateTime(const AValue: TDateTime): TDateOnly; static;

    /// <summary>Creates from the serial number counted from 0001-01-01.</summary>
    class function FromDayNumber(ADayNumber: Integer): TDateOnly; static;

    /// <summary>Today's date.</summary>
    class function Today: TDateOnly; static;

    /// <summary>Earliest date that can be held (0001-01-01).</summary>
    class function MinValue: TDateOnly; static;

    /// <summary>Latest date that can be held (9999-12-31).</summary>
    class function MaxValue: TDateOnly; static;

    /// <summary>As a <c>TDateTime</c> with midnight (00:00) as the time.</summary>
    function  ToDateTime: TDateTime; overload;

    /// <summary>As a <c>TDateTime</c> by putting <paramref name="ATime"/> on this date.</summary>
    function  ToDateTime(const ATime: TDateTime): TDateTime; overload;

    /// <summary>Returns the date with the given number of days added to the date serial number.</summary>
    function  AddDays(ADays: Integer): TDateOnly;
    /// <summary>Returns the date with the given months added. Uses the month's last day if the day does not exist.</summary>
    function  AddMonths(AMonths: Integer): TDateOnly;
    /// <summary>Returns the date with the given years added. Uses the month's last day if the day does not exist.</summary>
    function  AddYears(AYears: Integer): TDateOnly;

    /// <summary>Number of days between two dates (this date − <paramref name="AOther"/>).</summary>
    function  DaysUntil(const AOther: TDateOnly): Integer;

    /// <summary>In <c>'yyyy-mm-dd'</c> form. A given format is followed as is.</summary>
    /// <remarks>Warning: for protocol strings, pass a format that uses <c>TFormatSettings.Invariant</c>.</remarks>
    function  ToString(const AFormat: string = 'yyyy-mm-dd'): string;

    class operator Equal(const A, B: TDateOnly): Boolean;
    class operator NotEqual(const A, B: TDateOnly): Boolean;
    class operator LessThan(const A, B: TDateOnly): Boolean;
    class operator LessThanOrEqual(const A, B: TDateOnly): Boolean;
    class operator GreaterThan(const A, B: TDateOnly): Boolean;
    class operator GreaterThanOrEqual(const A, B: TDateOnly): Boolean;

    /// <summary>Serial number counted from 0001-01-01.</summary>
    property DayNumber: Integer read FDayNumber;

    /// <summary>Year of this date (1 ~ 9999).</summary>
    property Year: Word read GetYear;
    /// <summary>Month number of this date (1 ~ 12).</summary>
    property Month: Word read GetMonth;
    /// <summary>Day number counted from the first of the month (1 ~ 31).</summary>
    property Day: Word read GetDay;

    /// <summary>Day of week (1=Sunday … 7=Saturday). Same convention as <c>System.DateUtils</c>.</summary>
    property DayOfWeek: Word read GetDayOfWeek;

    /// <summary>Day number counted from the first day of the year (1 ~ 366).</summary>
    property DayOfYear: Word read GetDayOfYear;
  end;

  /// <summary>
  ///   Value type that holds only a time of day. Counterpart of .NET <c>TimeOnly</c>.
  /// </summary>
  /// <remarks>
  ///   Internally stored as milliseconds since midnight (0 ~ 86,399,999).
  ///   Warning: this matches the resolution of <c>TDateTime</c>, which is a millisecond.
  /// </remarks>
  TTimeOnly = record
  strict private
    FMilliseconds: Integer;

    function  GetHour: Word;
    function  GetMillisecond: Word;
    function  GetMinute: Word;
    function  GetSecond: Word;
  public
    /// <summary>Creates from hour, minute, second and millisecond.</summary>
    /// <exception cref="EDateError">A value is out of range</exception>
    class function Create(AHour, AMinute: Word; ASecond: Word = 0;
      AMillisecond: Word = 0): TTimeOnly; static;

    /// <summary>Takes only the time part of a <c>TDateTime</c>. The date is discarded.</summary>
    class function FromDateTime(const AValue: TDateTime): TTimeOnly; static;

    /// <summary>Creates from milliseconds since midnight.</summary>
    class function FromMilliseconds(AValue: Integer): TTimeOnly; static;

    /// <summary>The current time.</summary>
    class function Now: TTimeOnly; static;

    /// <summary>Midnight (00:00:00.000).</summary>
    class function MinValue: TTimeOnly; static;

    /// <summary>Last millisecond of the day (23:59:59.999).</summary>
    class function MaxValue: TTimeOnly; static;

    /// <summary>As a <c>TDateTime</c> holding only the time (date part 0).</summary>
    function  ToDateTime: TDateTime;

    /// <summary>
    ///   Adds time. Wraps around past a day (23:00 + 2 hours = 01:00).
    /// </summary>
    /// <remarks>Warning: it does not tell you that the date rolled over. If you need the date too, use
    /// <c>TDateTime</c>.</remarks>
    function  AddHours(AHours: Integer): TTimeOnly;
    /// <summary>Adds the given minutes, wrapping around within a day when crossing midnight.</summary>
    function  AddMinutes(AMinutes: Integer): TTimeOnly;
    /// <summary>Adds the given milliseconds, wrapping around within a day when crossing midnight.</summary>
    function  AddMilliseconds(AMilliseconds: Int64): TTimeOnly;

    /// <summary>
    ///   Whether this time is at or after <paramref name="AStart"/> and before <paramref name="AEnd"/>.
    ///   Warning: if <paramref name="AEnd"/> is earlier than <paramref name="AStart"/>, the range is taken to
    ///   span midnight (a night shift, for example).
    /// </summary>
    function  IsBetween(const AStart, AEnd: TTimeOnly): Boolean;

    /// <summary>In <c>'20:30:00'</c> form. A given format is followed as is.</summary>
    function  ToString(const AFormat: string = 'hh:nn:ss'): string;

    class operator Equal(const A, B: TTimeOnly): Boolean;
    class operator NotEqual(const A, B: TTimeOnly): Boolean;
    class operator LessThan(const A, B: TTimeOnly): Boolean;
    class operator LessThanOrEqual(const A, B: TTimeOnly): Boolean;
    class operator GreaterThan(const A, B: TTimeOnly): Boolean;
    class operator GreaterThanOrEqual(const A, B: TTimeOnly): Boolean;

    /// <summary>Milliseconds since midnight.</summary>
    property Milliseconds: Integer read FMilliseconds;

    /// <summary>Hour counted from midnight (0 ~ 23).</summary>
    property Hour: Word read GetHour;
    /// <summary>Minute within the hour (0 ~ 59).</summary>
    property Minute: Word read GetMinute;
    /// <summary>Second within the minute (0 ~ 59).</summary>
    property Second: Word read GetSecond;
    /// <summary>Millisecond within the second (0 ~ 999).</summary>
    property Millisecond: Word read GetMillisecond;
  end;

  /// <summary>
  ///   A point in time that carries its offset from UTC. Counterpart of .NET <c>DateTimeOffset</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: a <c>TDateTime</c> alone does not tell whether its value is UTC or local. This type carries the offset
  ///   in the value and removes the ambiguity. Use it where which region the value was made in matters, such as
  ///   communication and logs.
  /// </remarks>
  TDateTimeOffset = record
  strict private
    FLocal: TDateTime;        // wall clock time at that offset
    FOffsetMinutes: SmallInt; // offset from UTC in minutes (KST = +540)
  public
    /// <summary>Creates from a wall clock time and an offset.</summary>
    /// <param name="ALocal">Time as read at that offset.</param>
    /// <param name="AOffsetMinutes">Minutes from UTC (east is positive). Korea is 540.</param>
    /// <exception cref="EDateError">The offset is outside ±14 hours</exception>
    class function Create(const ALocal: TDateTime; AOffsetMinutes: Integer): TDateTimeOffset; static;

    /// <summary>Creates from a UTC time (offset 0).</summary>
    class function CreateUtc(const AUtc: TDateTime): TDateTimeOffset; static;

    /// <summary>Current time and offset of this computer.</summary>
    class function Now: TDateTimeOffset; static;

    /// <summary>
    ///   Reads an ISO 8601 string (<c>yyyy-mm-ddThh:nn:ss+09:00</c> · <c>...Z</c>).
    /// </summary>
    /// <exception cref="EDateError">The string cannot be parsed</exception>
    class function Parse(const AText: string): TDateTimeOffset; static;

    /// <summary>Reads without raising exceptions.</summary>
    class function TryParse(const AText: string; out AValue: TDateTimeOffset): Boolean; static;

    /// <summary>Expresses the same instant again at another offset.</summary>
    function  ToOffset(AOffsetMinutes: Integer): TDateTimeOffset;

    /// <summary>
    ///   To ISO 8601. Appends <c>Z</c> if the offset is 0, otherwise a form like <c>+09:00</c>.
    /// </summary>
    /// <remarks>Warning: uses <c>TFormatSettings.Invariant</c>, so the locale has no effect.</remarks>
    function  ToString: string;

    /// <summary>Compares whether it is the same instant (True even with different offsets if the instant is equal).</summary>
    class operator Equal(const A, B: TDateTimeOffset): Boolean;
    class operator NotEqual(const A, B: TDateTimeOffset): Boolean;
    class operator LessThan(const A, B: TDateTimeOffset): Boolean;
    class operator GreaterThan(const A, B: TDateTimeOffset): Boolean;

    /// <summary>Wall clock time as read at that offset.</summary>
    property LocalDateTime: TDateTime read FLocal;

    /// <summary>Offset from UTC in minutes.</summary>
    property OffsetMinutes: SmallInt read FOffsetMinutes;
  end;


  /// <summary>Name information of one time zone.</summary>
  TTimeZoneNames = record
    /// <summary>Registry key name. The identifier used for lookup (e.g. <c>'Korea Standard Time'</c>).</summary>
    Id: string;
    /// <summary>Human-readable name (e.g. <c>'(UTC+09:00) 서울'</c>).</summary>
    DisplayName: string;
    /// <summary>Standard time name.</summary>
    StandardName: string;
    /// <summary>Daylight saving time name. Same as the standard name if the time zone has none.</summary>
    DaylightName: string;
  end;

  /// <summary>
  ///   Any time zone. Counterpart of .NET <c>TimeZoneInfo</c>.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     The RTL <c>TTimeZone</c> has only <c>Local</c>, so it cannot handle times of other regions.
  ///     This type finds and uses every time zone the system knows (on Windows, 141 on this machine) by ID.
  ///   </para>
  ///   <para>
  ///     Warning: DST rules are not computed here but left to the system
  ///     (<c>System.Internal.OsApi</c>; on Windows <c>GetTimeZoneInformationForYear</c> ·
  ///     <c>SystemTimeToTzSpecificLocalTime</c>). The OS knows even past rules by year, so copying the rules by hand
  ///     only adds chances to be wrong.
  ///   </para>
  /// </remarks>
  TTimeZoneExt = record
  strict private
    FId: string;

  public
    /// <summary>Gets a time zone by ID.</summary>
    /// <param name="AId">Registry key name (e.g. <c>'Korea Standard Time'</c>).</param>
    /// <exception cref="EDateError">There is no such time zone</exception>
    class function FindById(const AId: string): TTimeZoneExt; static;

    /// <summary>Finds without raising exceptions.</summary>
    class function TryFindById(const AId: string; out AZone: TTimeZoneExt): Boolean; static;

    /// <summary>The time zone of this computer.</summary>
    class function Local: TTimeZoneExt; static;

    /// <summary>UTC.</summary>
    class function Utc: TTimeZoneExt; static;

    /// <summary>Returns the IDs of all time zones Windows knows, sorted by name.</summary>
    class function GetSystemTimeZoneIds: TArray<string>; static;

    /// <summary>Reads the name information.</summary>
    function  Names: TTimeZoneNames;

    /// <summary>
    ///   UTC offset in minutes at that time. East is positive (Korea is 540).
    /// </summary>
    /// <param name="ALocal">Wall clock time as read in this time zone.</param>
    function  GetUtcOffsetMinutes(const ALocal: TDateTime): Integer;

    /// <summary>Whether that time is in daylight saving time.</summary>
    function  IsDaylightSavingTime(const ALocal: TDateTime): Boolean;

    /// <summary>Whether this time zone observes daylight saving time (for that year).</summary>
    function  SupportsDaylightSavingTime(AYear: Word): Boolean;

    /// <summary>Converts a UTC time to the wall clock time of this time zone.</summary>
    function  ToLocalTime(const AUtc: TDateTime): TDateTime;

    /// <summary>Converts a wall clock time of this time zone to UTC.</summary>
    function  ToUniversalTime(const ALocal: TDateTime): TDateTime;

    /// <summary>Converts a time of this time zone to a value that carries the offset.</summary>
    function  ToDateTimeOffset(const ALocal: TDateTime): TDateTimeOffset;

    /// <summary>
    ///   Moves a time from one time zone to another.
    /// </summary>
    /// <param name="ALocal">Time as read in <paramref name="AFrom"/>.</param>
    class function ConvertTime(const ALocal: TDateTime;
      const AFrom, ATo: TTimeZoneExt): TDateTime; static;

    /// <summary>Registry key name.</summary>
    property Id: string read FId;
  end;

/// <summary>
///   An offset in minutes in <c>+09:00</c> form. Returns <c>Z</c> if it is 0.
/// </summary>
function OffsetToString(AOffsetMinutes: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.Internal.OsApi,
  System.Lang;
{$ENDREGION}

const
  { 주의: TDateTime 0(1899-12-30)에 해당하는 일련번호. 0001-01-01 = 0 규약(.NET DayNumber)이다.
    실측으로 확인했다 — docs/reference/datetime-comparison.md 참조. }
  DAYNUMBER_AT_TDATETIME_ZERO = 693593;

  MIN_DAYNUMBER = 0;          // 0001-01-01
  MAX_DAYNUMBER = 3652058;    // 9999-12-31
  MS_PER_DAY_I  = 86400000;

  MAX_OFFSET_MINUTES = 14 * 60;

{$REGION 'TDateOnly'}

class function TDateOnly.Create(AYear, AMonth, ADay: Word): TDateOnly;
var
  LValue: TDateTime;
begin
  if not TryEncodeDate(AYear, AMonth, ADay, LValue) then
  begin
    raise EDateError.Create(SRes(@SNonExistentDate, [AYear, AMonth, ADay]));
  end;

  Result := FromDateTime(LValue);
end;

class function TDateOnly.FromDateTime(const AValue: TDateTime): TDateOnly;
begin
  { 주의: Trunc 가 아니라 DateOf 를 쓴다. Trunc 는 0 쪽으로 자르므로 1899-12-30 이전에서
    하루 어긋난다(음수 날짜 함정). }
  Result.FDayNumber := Trunc(DateOf(AValue)) + DAYNUMBER_AT_TDATETIME_ZERO;
end;

class function TDateOnly.FromDayNumber(ADayNumber: Integer): TDateOnly;
begin
  if (ADayNumber < MIN_DAYNUMBER) or (ADayNumber > MAX_DAYNUMBER) then
  begin
    raise EDateError.Create(SRes(@SSerialNumberOutOfRange,
      [ADayNumber, MIN_DAYNUMBER, MAX_DAYNUMBER]));
  end;

  Result.FDayNumber := ADayNumber;
end;

class function TDateOnly.Today: TDateOnly;
begin
  Result := FromDateTime(System.SysUtils.Date);
end;

class function TDateOnly.MinValue: TDateOnly;
begin
  Result.FDayNumber := MIN_DAYNUMBER;
end;

class function TDateOnly.MaxValue: TDateOnly;
begin
  Result.FDayNumber := MAX_DAYNUMBER;
end;

function TDateOnly.ToDateTime: TDateTime;
begin
  Result := FDayNumber - DAYNUMBER_AT_TDATETIME_ZERO;
end;

function TDateOnly.ToDateTime(const ATime: TDateTime): TDateTime;
begin
  { 주의: 날짜부와 시간부를 그냥 더하면 1899-12-30 이전에서 어긋난다. RTL 이 그 처리를 안다. }
  Result := System.DateUtils.DateOf(ToDateTime) + System.DateUtils.TimeOf(ATime);
  if ToDateTime < 0 then
  begin
    Result := System.DateUtils.DateOf(ToDateTime) - System.DateUtils.TimeOf(ATime);
  end;
end;

function TDateOnly.AddDays(ADays: Integer): TDateOnly;
begin
  Result := FromDayNumber(FDayNumber + ADays);
end;

function TDateOnly.AddMonths(AMonths: Integer): TDateOnly;
begin
  { 달마다 길이가 달라 일련번호로는 계산할 수 없다 — RTL 의 IncMonth 가 말일 보정까지 한다. }
  Result := FromDateTime(IncMonth(ToDateTime, AMonths));
end;

function TDateOnly.AddYears(AYears: Integer): TDateOnly;
begin
  Result := FromDateTime(IncYear(ToDateTime, AYears));
end;

function TDateOnly.DaysUntil(const AOther: TDateOnly): Integer;
begin
  Result := FDayNumber - AOther.FDayNumber;
end;

function TDateOnly.GetYear: Word;
begin
  Result := YearOf(ToDateTime);
end;

function TDateOnly.GetMonth: Word;
begin
  Result := MonthOf(ToDateTime);
end;

function TDateOnly.GetDay: Word;
begin
  Result := DayOf(ToDateTime);
end;

function TDateOnly.GetDayOfWeek: Word;
begin
  Result := System.SysUtils.DayOfWeek(ToDateTime);
end;

function TDateOnly.GetDayOfYear: Word;
begin
  Result := DayOfTheYear(ToDateTime);
end;

function TDateOnly.ToString(const AFormat: string): string;
begin
  Result := FormatDateTime(AFormat, ToDateTime);
end;

class operator TDateOnly.Equal(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber = B.FDayNumber;
end;

class operator TDateOnly.NotEqual(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber <> B.FDayNumber;
end;

class operator TDateOnly.LessThan(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber < B.FDayNumber;
end;

class operator TDateOnly.LessThanOrEqual(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber <= B.FDayNumber;
end;

class operator TDateOnly.GreaterThan(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber > B.FDayNumber;
end;

class operator TDateOnly.GreaterThanOrEqual(const A, B: TDateOnly): Boolean;
begin
  Result := A.FDayNumber >= B.FDayNumber;
end;

{$ENDREGION}

{$REGION 'TTimeOnly'}

class function TTimeOnly.Create(AHour, AMinute, ASecond, AMillisecond: Word): TTimeOnly;
begin
  if (AHour > 23) or (AMinute > 59) or (ASecond > 59) or (AMillisecond > 999) then
  begin
    raise EDateError.Create(SRes(@SNonExistentTime,
      [AHour, AMinute, ASecond, AMillisecond]));
  end;

  Result.FMilliseconds := ((AHour * 60 + AMinute) * 60 + ASecond) * 1000 + AMillisecond;
end;

class function TTimeOnly.FromDateTime(const AValue: TDateTime): TTimeOnly;
var
  LH, LN, LS, LMs: Word;
begin
  DecodeTime(AValue, LH, LN, LS, LMs);
  Result := Create(LH, LN, LS, LMs);
end;

class function TTimeOnly.FromMilliseconds(AValue: Integer): TTimeOnly;
begin
  if (AValue < 0) or (AValue >= MS_PER_DAY_I) then
  begin
    raise EDateError.Create(SRes(@SMillisecondOutOfDayRange, [AValue]));
  end;

  Result.FMilliseconds := AValue;
end;

class function TTimeOnly.Now: TTimeOnly;
begin
  Result := FromDateTime(System.SysUtils.Now);
end;

class function TTimeOnly.MinValue: TTimeOnly;
begin
  Result.FMilliseconds := 0;
end;

class function TTimeOnly.MaxValue: TTimeOnly;
begin
  Result.FMilliseconds := MS_PER_DAY_I - 1;
end;

function TTimeOnly.ToDateTime: TDateTime;
begin
  Result := FMilliseconds / MS_PER_DAY_I;
end;

function TTimeOnly.AddMilliseconds(AMilliseconds: Int64): TTimeOnly;
begin
  { 하루를 넘으면 되감는다. 음수 나머지가 나오지 않게 한 번 더 더한다. }
  var LValue := (Int64(FMilliseconds) + AMilliseconds) mod MS_PER_DAY_I;
  if LValue < 0 then
  begin
    Inc(LValue, MS_PER_DAY_I);
  end;

  Result.FMilliseconds := Integer(LValue);
end;

function TTimeOnly.AddHours(AHours: Integer): TTimeOnly;
begin
  Result := AddMilliseconds(Int64(AHours) * 3600000);
end;

function TTimeOnly.AddMinutes(AMinutes: Integer): TTimeOnly;
begin
  Result := AddMilliseconds(Int64(AMinutes) * 60000);
end;

function TTimeOnly.IsBetween(const AStart, AEnd: TTimeOnly): Boolean;
begin
  if AStart.FMilliseconds <= AEnd.FMilliseconds then
  begin
    Exit((FMilliseconds >= AStart.FMilliseconds) and (FMilliseconds < AEnd.FMilliseconds));
  end;

  { 자정을 걸친 구간(예: 22:00~06:00) — 두 조각을 합쳐 본다. }
  Result := (FMilliseconds >= AStart.FMilliseconds) or (FMilliseconds < AEnd.FMilliseconds);
end;

function TTimeOnly.GetHour: Word;
begin
  Result := FMilliseconds div 3600000;
end;

function TTimeOnly.GetMinute: Word;
begin
  Result := (FMilliseconds div 60000) mod 60;
end;

function TTimeOnly.GetSecond: Word;
begin
  Result := (FMilliseconds div 1000) mod 60;
end;

function TTimeOnly.GetMillisecond: Word;
begin
  Result := FMilliseconds mod 1000;
end;

function TTimeOnly.ToString(const AFormat: string): string;
begin
  Result := FormatDateTime(AFormat, ToDateTime);
end;

class operator TTimeOnly.Equal(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds = B.FMilliseconds;
end;

class operator TTimeOnly.NotEqual(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds <> B.FMilliseconds;
end;

class operator TTimeOnly.LessThan(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds < B.FMilliseconds;
end;

class operator TTimeOnly.LessThanOrEqual(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds <= B.FMilliseconds;
end;

class operator TTimeOnly.GreaterThan(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds > B.FMilliseconds;
end;

class operator TTimeOnly.GreaterThanOrEqual(const A, B: TTimeOnly): Boolean;
begin
  Result := A.FMilliseconds >= B.FMilliseconds;
end;

{$ENDREGION}

{$REGION 'TDateTimeOffset'}

function OffsetToString(AOffsetMinutes: Integer): string;
begin
  if AOffsetMinutes = 0 then
  begin
    Exit('Z');
  end;

  var LSign := '+';
  if AOffsetMinutes < 0 then
  begin
    LSign := '-';
    AOffsetMinutes := -AOffsetMinutes;
  end;

  Result := SysUtils.Format('%s%.2d:%.2d', [LSign, AOffsetMinutes div 60, AOffsetMinutes mod 60]);
end;

class function TDateTimeOffset.Create(const ALocal: TDateTime;
  AOffsetMinutes: Integer): TDateTimeOffset;
begin
  if Abs(AOffsetMinutes) > MAX_OFFSET_MINUTES then
  begin
    raise EDateError.Create(SRes(@SOffsetOutOfRange,
      [AOffsetMinutes, MAX_OFFSET_MINUTES]));
  end;

  Result.FLocal := ALocal;
  Result.FOffsetMinutes := AOffsetMinutes;
end;

class function TDateTimeOffset.CreateUtc(const AUtc: TDateTime): TDateTimeOffset;
begin
  Result := Create(AUtc, 0);
end;

class function TDateTimeOffset.Now: TDateTimeOffset;
begin
  var LLocal := System.SysUtils.Now;
  var LOffset := Round(TTimeZone.Local.GetUtcOffset(LLocal).TotalMinutes);
  Result := Create(LLocal, LOffset);
end;

class function TDateTimeOffset.TryParse(const AText: string;
  out AValue: TDateTimeOffset): Boolean;
var
  LUtc: TDateTime;
begin
  Result := False;

  { 주의: RTL 파서가 오프셋을 해석해 UTC 로 돌려준다. 오프셋 자체는 알려 주지 않으므로
    문자열 꼬리에서 직접 읽는다. }
  if not TryISO8601ToDate(AText, LUtc, True) then
  begin
    Exit;
  end;

  var LOffset := 0;
  var LTail := AText.Trim;

  if LTail.EndsWith('Z', True) then
  begin
    LOffset := 0;
  end
  else
  begin
    { 마지막 '+' 또는 (시간부의) '-' 를 찾는다. 날짜의 '-' 와 섞이지 않도록 'T' 뒤에서만 본다. }
    { 주의: 'T' 가 없으면(날짜만) 오프셋도 없다 — 처음부터 훑으면 날짜의 '-' 를 부호로 읽어 날짜만 쓴 ISO 를 거절했다. }
    var LTPos := LTail.IndexOf('T');
    if LTPos < 0 then
    begin
      LTPos := LTail.Length;
    end;

    var LSignPos := -1;
    for var I := LTail.Length - 1 downto LTPos do
    begin
      if CharInSet(LTail.Chars[I], ['+', '-']) then
      begin
        LSignPos := I;
        Break;
      end;
    end;

    if LSignPos >= 0 then
    begin
      var LSignText := LTail.Substring(LSignPos);
      var LNeg := LSignText.StartsWith('-');
      LSignText := LSignText.Substring(1).Replace(':', '');

      if LSignText.Length >= 2 then
      begin
        var LH := 0;
        var LM := 0;
        if not TryStrToInt(LSignText.Substring(0, 2), LH) then
        begin
          Exit;
        end;

        if LSignText.Length >= 4 then
        begin
          if not TryStrToInt(LSignText.Substring(2, 2), LM) then
          begin
            Exit;
          end;
        end;

        LOffset := LH * 60 + LM;
        if LNeg then
        begin
          LOffset := -LOffset;
        end;
      end;
    end;
  end;

  if Abs(LOffset) > MAX_OFFSET_MINUTES then
  begin
    Exit;
  end;

  AValue.FLocal := IncMinute(LUtc, LOffset);
  AValue.FOffsetMinutes := LOffset;
  Result := True;
end;

class function TDateTimeOffset.Parse(const AText: string): TDateTimeOffset;
begin
  if not TryParse(AText, Result) then
  begin
    raise EDateError.Create(SRes(@SIso8601ParseFailed, [AText]));
  end;
end;

function TDateTimeOffset.ToOffset(AOffsetMinutes: Integer): TDateTimeOffset;
begin
  { 같은 순간을 다른 벽시계로 다시 쓴다 — UTC 를 거쳐 간다. }
  var LUtc := IncMinute(FLocal, -FOffsetMinutes);
  Result := Create(IncMinute(LUtc, AOffsetMinutes), AOffsetMinutes);
end;

function TDateTimeOffset.ToString: string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh":"nn":"ss"."zzz', FLocal, TFormatSettings.Invariant) +
    OffsetToString(FOffsetMinutes);
end;

class operator TDateTimeOffset.Equal(const A, B: TDateTimeOffset): Boolean;
begin
  { 주의: 같은 '순간'인지 본다 — 오프셋이 달라도 가리키는 시점이 같으면 같다. }
  Result := SameDateTime(IncMinute(A.FLocal, -A.FOffsetMinutes),
    IncMinute(B.FLocal, -B.FOffsetMinutes));
end;

class operator TDateTimeOffset.NotEqual(const A, B: TDateTimeOffset): Boolean;
begin
  Result := not (A = B);
end;

class operator TDateTimeOffset.LessThan(const A, B: TDateTimeOffset): Boolean;
begin
  Result := CompareDateTime(IncMinute(A.FLocal, -A.FOffsetMinutes),
    IncMinute(B.FLocal, -B.FOffsetMinutes)) = LessThanValue;
end;

class operator TDateTimeOffset.GreaterThan(const A, B: TDateTimeOffset): Boolean;
begin
  Result := CompareDateTime(IncMinute(A.FLocal, -A.FOffsetMinutes),
    IncMinute(B.FLocal, -B.FOffsetMinutes)) = GreaterThanValue;
end;

{$ENDREGION}

{$REGION 'TTimeZoneExt'}

const
  TZ_UTC_ID  = 'UTC';

{ the system's time zones (System.Internal.OsApi: the registry's on Windows; the system finds a year's own rules,
  dynamic DST included - why they are not read here) }

class function TTimeZoneExt.TryFindById(const AId: string; out AZone: TTimeZoneExt): Boolean;
begin
  Result := OsZoneExists(AId);
  if Result then
    AZone.FId := AId;
end;

class function TTimeZoneExt.FindById(const AId: string): TTimeZoneExt;
begin
  if not TryFindById(AId, Result) then
  begin
    raise EDateError.Create(SRes(@STimeZoneNotFound, [AId]));
  end;
end;

class function TTimeZoneExt.Local: TTimeZoneExt;
begin
  { 주의: 로컬 시간대의 <b>id</b> 를 얻어야 다른 시간대와 같은 경로로 다룰 수 있다. }
  Result.FId := OsLocalZoneId;
  if Result.FId = '' then
  begin
    raise EDateError.Create(SRes(@SLocalTimeZoneReadFailed));
  end;
end;

class function TTimeZoneExt.Utc: TTimeZoneExt;
begin
  Result := FindById(TZ_UTC_ID);
end;

class function TTimeZoneExt.GetSystemTimeZoneIds: TArray<string>;
var
  LList: TStringList;
begin
  LList := TStringList.Create;
  try
    LList.Sorted := True;
    for var LId in OsZoneIds do
      LList.Add(LId);
    Result := LList.ToStringArray;
  finally
    LList.Free;
  end;
end;

function TTimeZoneExt.Names: TTimeZoneNames;
begin
  Result := Default(TTimeZoneNames);
  Result.Id := FId;
  Result.DisplayName := OsZoneName(FId, oznDisplay);
  Result.StandardName := OsZoneName(FId, oznStandard);
  Result.DaylightName := OsZoneName(FId, oznDaylight);
end;

function TTimeZoneExt.SupportsDaylightSavingTime(AYear: Word): Boolean;
var
  LStandard: Integer;
begin
  if not OsZoneYear(FId, AYear, LStandard, Result) then
  begin
    raise EDateError.Create(SRes(@STimeZoneRuleReadFailed, [FId, AYear]));
  end;
end;

function TTimeZoneExt.ToLocalTime(const AUtc: TDateTime): TDateTime;
var
  LUtcSys: TSystemTime;
  LLocalSys: TSystemTime;
begin
  DateTimeToSystemTime(AUtc, LUtcSys);
  if not OsZoneUtcToLocal(FId, LUtcSys, LLocalSys) then
  begin
    raise EDateError.Create(SRes(@SUtcToLocalConversionFailed, [FId]));
  end;

  Result := SystemTimeToDateTime(LLocalSys);
end;

function TTimeZoneExt.ToUniversalTime(const ALocal: TDateTime): TDateTime;
var
  LLocalSys: TSystemTime;
  LUtcSys: TSystemTime;
begin
  DateTimeToSystemTime(ALocal, LLocalSys);
  if not OsZoneLocalToUtc(FId, LLocalSys, LUtcSys) then
  begin
    raise EDateError.Create(SRes(@SLocalToUtcConversionFailed, [FId]));
  end;

  Result := SystemTimeToDateTime(LUtcSys);
end;

function TTimeZoneExt.GetUtcOffsetMinutes(const ALocal: TDateTime): Integer;
begin
  { 벽시계 → UTC 로 옮겨 차이를 잰다. 규칙 해석을 시스템에 맡기는 김에 오프셋도 그렇게 얻는다. }
  Result := Round(MinuteSpan(ALocal, ToUniversalTime(ALocal)));

  { MinuteSpan 은 부호가 없다 — 방향을 되살린다. }
  if ToUniversalTime(ALocal) > ALocal then
  begin
    Result := -Result;
  end;
end;

function TTimeZoneExt.IsDaylightSavingTime(const ALocal: TDateTime): Boolean;
var
  LSys: TSystemTime;
  LStandard: Integer;
  LHasDaylight: Boolean;
begin
  DateTimeToSystemTime(ALocal, LSys);
  if not OsZoneYear(FId, LSys.wYear, LStandard, LHasDaylight) then
  begin
    raise EDateError.Create(SRes(@STimeZoneRuleReadFailed, [FId, LSys.wYear]));
  end;

  if not LHasDaylight then
  begin
    Exit(False);   // 그 해에 전환 없음
  end;

  { 표준 오프셋과 지금 오프셋을 비교한다 — 다르면 일광 절약 시간이다. }
  Result := GetUtcOffsetMinutes(ALocal) <> LStandard;
end;

function TTimeZoneExt.ToDateTimeOffset(const ALocal: TDateTime): TDateTimeOffset;
begin
  Result := TDateTimeOffset.Create(ALocal, GetUtcOffsetMinutes(ALocal));
end;

class function TTimeZoneExt.ConvertTime(const ALocal: TDateTime;
  const AFrom, ATo: TTimeZoneExt): TDateTime;
begin
  var LFrom := AFrom;
  var LTo := ATo;
  Result := LTo.ToLocalTime(LFrom.ToUniversalTime(ALocal));
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  DateTypesResStrings: array[0..10] of TResStringItem;

initialization
  DateTypesResStrings[0].Res := @SNonExistentDate; DateTypesResStrings[0].Name := 'SNonExistentDate';
  DateTypesResStrings[1].Res := @SSerialNumberOutOfRange; DateTypesResStrings[1].Name := 'SSerialNumberOutOfRange';
  DateTypesResStrings[2].Res := @SNonExistentTime; DateTypesResStrings[2].Name := 'SNonExistentTime';
  DateTypesResStrings[3].Res := @SMillisecondOutOfDayRange; DateTypesResStrings[3].Name := 'SMillisecondOutOfDayRange';
  DateTypesResStrings[4].Res := @SOffsetOutOfRange; DateTypesResStrings[4].Name := 'SOffsetOutOfRange';
  DateTypesResStrings[5].Res := @SIso8601ParseFailed; DateTypesResStrings[5].Name := 'SIso8601ParseFailed';
  DateTypesResStrings[6].Res := @STimeZoneNotFound; DateTypesResStrings[6].Name := 'STimeZoneNotFound';
  DateTypesResStrings[7].Res := @SLocalTimeZoneReadFailed; DateTypesResStrings[7].Name := 'SLocalTimeZoneReadFailed';
  DateTypesResStrings[8].Res := @STimeZoneRuleReadFailed; DateTypesResStrings[8].Name := 'STimeZoneRuleReadFailed';
  DateTypesResStrings[9].Res := @SUtcToLocalConversionFailed; DateTypesResStrings[9].Name := 'SUtcToLocalConversionFailed';
  DateTypesResStrings[10].Res := @SLocalToUtcConversionFailed; DateTypesResStrings[10].Name := 'SLocalToUtcConversionFailed';
  RegisterLangStrings('System.DateTypes', DateTypesResStrings);

finalization
  UnregisterLangStrings(DateTypesResStrings);

end.
