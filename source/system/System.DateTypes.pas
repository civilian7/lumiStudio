/// <summary>
///   날짜·시각 타입 — <c>System.DateUtils</c> 에 없는 것들
///   (.NET 의 <c>DateOnly</c> · <c>TimeOnly</c> · <c>DateTimeOffset</c> 대응)과 시간대.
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
  /// <summary>날짜/시간 타입 변환·해석에 실패했을 때 발생합니다.</summary>
  EDateError = class(Exception);

  /// <summary>
  ///   <b>날짜만</b> 담는 값 타입. .NET 의 <c>DateOnly</c> 에 대응합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TDate</c> 는 <c>TDateTime</c> 의 <b>별칭일 뿐</b>이라 시각이 섞여 들어가도 컴파일러가
  ///   막지 못합니다. 이 타입은 별개 레코드라 <b>섞어 쓰면 컴파일 오류</b>가 납니다 —
  ///   그것이 이 타입의 존재 이유입니다.
  ///
  ///   내부 저장은 <b>0001-01-01 을 0 으로 하는 일련번호</b>(.NET <c>DayNumber</c> 와 같은 규약)입니다.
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
    /// <summary>연·월·일로 만듭니다.</summary>
    /// <exception cref="EDateError">없는 날짜인 경우(2월 30일 등)</exception>
    class function Create(AYear, AMonth, ADay: Word): TDateOnly; static;

    /// <summary><c>TDateTime</c> 의 <b>날짜 부분만</b> 취합니다. 시각은 버려집니다.</summary>
    class function FromDateTime(const AValue: TDateTime): TDateOnly; static;

    /// <summary>0001-01-01 부터의 일련번호로 만듭니다.</summary>
    class function FromDayNumber(ADayNumber: Integer): TDateOnly; static;

    /// <summary>오늘 날짜.</summary>
    class function Today: TDateOnly; static;

    /// <summary>담을 수 있는 가장 이른 날짜(0001-01-01).</summary>
    class function MinValue: TDateOnly; static;

    /// <summary>담을 수 있는 가장 늦은 날짜(9999-12-31).</summary>
    class function MaxValue: TDateOnly; static;

    /// <summary>자정(00:00)을 시각으로 갖는 <c>TDateTime</c> 으로.</summary>
    function  ToDateTime: TDateTime; overload;

    /// <summary>이 날짜에 <paramref name="ATime"/> 를 얹어 <c>TDateTime</c> 으로.</summary>
    function  ToDateTime(const ATime: TDateTime): TDateTime; overload;

    /// <summary>날짜 일련번호에 지정한 일수를 더한 날짜를 돌려줍니다.</summary>
    function  AddDays(ADays: Integer): TDateOnly;
    /// <summary>지정한 달 수를 더한 날짜를 돌려줍니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function  AddMonths(AMonths: Integer): TDateOnly;
    /// <summary>지정한 해 수를 더한 날짜를 돌려줍니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function  AddYears(AYears: Integer): TDateOnly;

    /// <summary>두 날짜 사이의 일수(이 날짜 − <paramref name="AOther"/>).</summary>
    function  DaysUntil(const AOther: TDateOnly): Integer;

    /// <summary><c>'yyyy-mm-dd'</c> 형태. 서식을 주면 그대로 따릅니다.</summary>
    /// <remarks>주의: 프로토콜 문자열이면 <c>TFormatSettings.Invariant</c> 를 쓰는 서식을 주십시오.</remarks>
    function  ToString(const AFormat: string = 'yyyy-mm-dd'): string;

    class operator Equal(const A, B: TDateOnly): Boolean;
    class operator NotEqual(const A, B: TDateOnly): Boolean;
    class operator LessThan(const A, B: TDateOnly): Boolean;
    class operator LessThanOrEqual(const A, B: TDateOnly): Boolean;
    class operator GreaterThan(const A, B: TDateOnly): Boolean;
    class operator GreaterThanOrEqual(const A, B: TDateOnly): Boolean;

    /// <summary>0001-01-01 부터의 일련번호.</summary>
    property DayNumber: Integer read FDayNumber;

    /// <summary>이 날짜가 속한 해의 연도(1 ~ 9999).</summary>
    property Year: Word read GetYear;
    /// <summary>이 날짜가 속한 달의 번호(1 ~ 12).</summary>
    property Month: Word read GetMonth;
    /// <summary>그달 첫날부터 센 날짜 순번(1 ~ 31).</summary>
    property Day: Word read GetDay;

    /// <summary>요일(1=일 … 7=토). <c>System.DateUtils</c> 규약과 같습니다.</summary>
    property DayOfWeek: Word read GetDayOfWeek;

    /// <summary>그해 첫날부터 센 날짜 순번(1 ~ 366).</summary>
    property DayOfYear: Word read GetDayOfYear;
  end;

  /// <summary>
  ///   <b>하루 안의 시각만</b> 담는 값 타입. .NET 의 <c>TimeOnly</c> 에 대응합니다.
  /// </summary>
  /// <remarks>
  ///   내부 저장은 <b>자정부터의 밀리초</b>입니다(0 ~ 86,399,999).
  ///   주의: <c>TDateTime</c> 의 해상도가 밀리초이므로 그에 맞췄습니다.
  /// </remarks>
  TTimeOnly = record
  strict private
    FMilliseconds: Integer;

    function  GetHour: Word;
    function  GetMillisecond: Word;
    function  GetMinute: Word;
    function  GetSecond: Word;
  public
    /// <summary>시·분·초·밀리초로 만듭니다.</summary>
    /// <exception cref="EDateError">범위를 벗어난 값인 경우</exception>
    class function Create(AHour, AMinute: Word; ASecond: Word = 0;
      AMillisecond: Word = 0): TTimeOnly; static;

    /// <summary><c>TDateTime</c> 의 <b>시각 부분만</b> 취합니다. 날짜는 버려집니다.</summary>
    class function FromDateTime(const AValue: TDateTime): TTimeOnly; static;

    /// <summary>자정부터의 밀리초로 만듭니다.</summary>
    class function FromMilliseconds(AValue: Integer): TTimeOnly; static;

    /// <summary>지금 시각.</summary>
    class function Now: TTimeOnly; static;

    /// <summary>자정(00:00:00.000).</summary>
    class function MinValue: TTimeOnly; static;

    /// <summary>하루의 마지막 밀리초(23:59:59.999).</summary>
    class function MaxValue: TTimeOnly; static;

    /// <summary>시각만 담은 <c>TDateTime</c> 으로(날짜부는 0).</summary>
    function  ToDateTime: TDateTime;

    /// <summary>
    ///   시각을 더합니다. <b>하루를 넘으면 되감깁니다</b>(23:00 + 2시간 = 01:00).
    /// </summary>
    /// <remarks>주의: 날짜가 넘어간 사실은 알려 주지 않습니다. 날짜까지 필요하면 <c>TDateTime</c> 을 쓰십시오.</remarks>
    function  AddHours(AHours: Integer): TTimeOnly;
    /// <summary>지정한 분 수를 더하고 자정을 넘나들면 하루 안의 시각으로 되감습니다.</summary>
    function  AddMinutes(AMinutes: Integer): TTimeOnly;
    /// <summary>지정한 밀리초 수를 더하고 자정을 넘나들면 하루 안의 시각으로 되감습니다.</summary>
    function  AddMilliseconds(AMilliseconds: Int64): TTimeOnly;

    /// <summary>
    ///   이 시각이 <paramref name="AStart"/> 이상 <paramref name="AEnd"/> 미만인지.
    ///   주의: <paramref name="AEnd"/> 가 <paramref name="AStart"/> 보다 이르면 <b>자정을 걸친</b>
    ///   구간으로 봅니다(야간 근무 시간대 등).
    /// </summary>
    function  IsBetween(const AStart, AEnd: TTimeOnly): Boolean;

    /// <summary><c>'20:30:00'</c> 형태. 서식을 주면 그대로 따릅니다.</summary>
    function  ToString(const AFormat: string = 'hh:nn:ss'): string;

    class operator Equal(const A, B: TTimeOnly): Boolean;
    class operator NotEqual(const A, B: TTimeOnly): Boolean;
    class operator LessThan(const A, B: TTimeOnly): Boolean;
    class operator LessThanOrEqual(const A, B: TTimeOnly): Boolean;
    class operator GreaterThan(const A, B: TTimeOnly): Boolean;
    class operator GreaterThanOrEqual(const A, B: TTimeOnly): Boolean;

    /// <summary>자정부터의 밀리초.</summary>
    property Milliseconds: Integer read FMilliseconds;

    /// <summary>자정부터 센 시(0 ~ 23).</summary>
    property Hour: Word read GetHour;
    /// <summary>해당 시 안의 분(0 ~ 59).</summary>
    property Minute: Word read GetMinute;
    /// <summary>해당 분 안의 초(0 ~ 59).</summary>
    property Second: Word read GetSecond;
    /// <summary>해당 초 안의 밀리초(0 ~ 999).</summary>
    property Millisecond: Word read GetMillisecond;
  end;

  /// <summary>
  ///   <b>UTC 로부터의 오프셋을 함께 담는</b> 시각. .NET 의 <c>DateTimeOffset</c> 에 대응합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TDateTime</c> 만으로는 그 값이 UTC 인지 로컬인지 알 수 없습니다. 이 타입은 오프셋을
  ///   값에 실어 그 모호함을 없앱니다 — 통신·로그처럼 <b>어느 지역에서 만든 값인지</b>가
  ///   중요한 곳에 씁니다.
  /// </remarks>
  TDateTimeOffset = record
  strict private
    FLocal: TDateTime;        // 그 오프셋에서의 벽시계 시각
    FOffsetMinutes: SmallInt; // UTC 로부터의 분 단위 오프셋(KST = +540)
  public
    /// <summary>벽시계 시각과 오프셋으로 만듭니다.</summary>
    /// <param name="ALocal">그 오프셋에서 읽히는 시각.</param>
    /// <param name="AOffsetMinutes">UTC 로부터의 분(동쪽이 양수). 한국은 540.</param>
    /// <exception cref="EDateError">오프셋이 ±14시간을 벗어난 경우</exception>
    class function Create(const ALocal: TDateTime; AOffsetMinutes: Integer): TDateTimeOffset; static;

    /// <summary>UTC 시각으로 만듭니다(오프셋 0).</summary>
    class function CreateUtc(const AUtc: TDateTime): TDateTimeOffset; static;

    /// <summary>이 컴퓨터의 현재 시각과 오프셋.</summary>
    class function Now: TDateTimeOffset; static;

    /// <summary>
    ///   ISO 8601 문자열을 읽습니다(<c>yyyy-mm-ddThh:nn:ss+09:00</c> · <c>...Z</c>).
    /// </summary>
    /// <exception cref="EDateError">해석할 수 없는 문자열인 경우</exception>
    class function Parse(const AText: string): TDateTimeOffset; static;

    /// <summary>예외 없이 읽습니다.</summary>
    class function TryParse(const AText: string; out AValue: TDateTimeOffset): Boolean; static;

    /// <summary>같은 순간을 다른 오프셋으로 다시 표현합니다.</summary>
    function  ToOffset(AOffsetMinutes: Integer): TDateTimeOffset;

    /// <summary>
    ///   ISO 8601 로. 오프셋이 0 이면 <c>Z</c>, 아니면 <c>+09:00</c> 형태가 붙습니다.
    /// </summary>
    /// <remarks>주의: <c>TFormatSettings.Invariant</c> 를 쓰므로 로케일에 영향받지 않습니다.</remarks>
    function  ToString: string;

    /// <summary>같은 순간인지 비교합니다(오프셋이 달라도 순간이 같으면 True).</summary>
    class operator Equal(const A, B: TDateTimeOffset): Boolean;
    class operator NotEqual(const A, B: TDateTimeOffset): Boolean;
    class operator LessThan(const A, B: TDateTimeOffset): Boolean;
    class operator GreaterThan(const A, B: TDateTimeOffset): Boolean;

    /// <summary>그 오프셋에서 읽히는 벽시계 시각.</summary>
    property LocalDateTime: TDateTime read FLocal;

    /// <summary>UTC 로부터의 분 단위 오프셋.</summary>
    property OffsetMinutes: SmallInt read FOffsetMinutes;
  end;


  /// <summary>한 시간대의 이름 정보.</summary>
  TTimeZoneNames = record
    /// <summary>레지스트리 키 이름. 조회에 쓰는 식별자입니다(예: <c>'Korea Standard Time'</c>).</summary>
    Id: string;
    /// <summary>사람이 읽는 이름(예: <c>'(UTC+09:00) 서울'</c>).</summary>
    DisplayName: string;
    /// <summary>표준시 이름.</summary>
    StandardName: string;
    /// <summary>일광 절약 시간 이름. 없는 시간대면 표준시와 같습니다.</summary>
    DaylightName: string;
  end;

  /// <summary>
  ///   <b>임의 시간대</b>. .NET 의 <c>TimeZoneInfo</c> 에 대응합니다.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     RTL 의 <c>TTimeZone</c> 은 <c>Local</c> 하나뿐이라 다른 지역 시각을 다룰 수 없습니다.
  ///     이 타입은 시스템이 아는 <b>모든 시간대</b>(Windows 이 장비 기준 141개)를 ID 로 찾아 씁니다.
  ///   </para>
  ///   <para>
  ///     주의: DST 규칙 판정은 <b>직접 계산하지 않고</b> 시스템에 맡깁니다
  ///     (<c>System.Internal.OsApi</c>; Windows 는 <c>GetTimeZoneInformationForYear</c> · <c>SystemTimeToTzSpecificLocalTime</c>).
  ///     연도별 과거 규칙까지 OS 가 알고 있으므로, 규칙을 손으로 옮기면 틀릴 일만 늘어납니다.
  ///   </para>
  /// </remarks>
  TTimeZoneExt = record
  strict private
    FId: string;

  public
    /// <summary>ID 로 시간대를 얻습니다.</summary>
    /// <param name="AId">레지스트리 키 이름(예: <c>'Korea Standard Time'</c>).</param>
    /// <exception cref="EDateError">그런 시간대가 없는 경우</exception>
    class function FindById(const AId: string): TTimeZoneExt; static;

    /// <summary>예외 없이 찾습니다.</summary>
    class function TryFindById(const AId: string; out AZone: TTimeZoneExt): Boolean; static;

    /// <summary>이 컴퓨터의 시간대.</summary>
    class function Local: TTimeZoneExt; static;

    /// <summary>UTC.</summary>
    class function Utc: TTimeZoneExt; static;

    /// <summary>윈도우가 아는 모든 시간대의 ID 를 이름순으로 돌려줍니다.</summary>
    class function GetSystemTimeZoneIds: TArray<string>; static;

    /// <summary>이름 정보를 읽습니다.</summary>
    function  Names: TTimeZoneNames;

    /// <summary>
    ///   그 시각에서의 UTC 오프셋(분). 동쪽이 양수입니다(한국은 540).
    /// </summary>
    /// <param name="ALocal">이 시간대에서 읽히는 벽시계 시각.</param>
    function  GetUtcOffsetMinutes(const ALocal: TDateTime): Integer;

    /// <summary>그 시각이 일광 절약 시간인지.</summary>
    function  IsDaylightSavingTime(const ALocal: TDateTime): Boolean;

    /// <summary>이 시간대에 일광 절약 시간 제도가 있는지(그 해 기준).</summary>
    function  SupportsDaylightSavingTime(AYear: Word): Boolean;

    /// <summary>UTC 시각을 이 시간대의 벽시계 시각으로.</summary>
    function  ToLocalTime(const AUtc: TDateTime): TDateTime;

    /// <summary>이 시간대의 벽시계 시각을 UTC 로.</summary>
    function  ToUniversalTime(const ALocal: TDateTime): TDateTime;

    /// <summary>이 시간대의 시각을 오프셋을 실은 값으로.</summary>
    function  ToDateTimeOffset(const ALocal: TDateTime): TDateTimeOffset;

    /// <summary>
    ///   한 시간대의 시각을 다른 시간대로 옮깁니다.
    /// </summary>
    /// <param name="ALocal"><paramref name="AFrom"/> 에서 읽히는 시각.</param>
    class function ConvertTime(const ALocal: TDateTime;
      const AFrom, ATo: TTimeZoneExt): TDateTime; static;

    /// <summary>레지스트리 키 이름.</summary>
    property Id: string read FId;
  end;

/// <summary>
///   분 단위 오프셋을 <c>+09:00</c> 형태로. 0 이면 <c>Z</c> 를 돌려줍니다.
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
