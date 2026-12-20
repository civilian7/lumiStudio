/// <summary>
///   System.DateUtilsExt — 날짜/시간 확장.
///   <c>TDateTime</c> 용 record helper 와, <c>System.DateUtils</c> 에 <b>없는</b> 타입들
///   (.NET 의 <c>DateOnly</c> · <c>TimeOnly</c> · <c>DateTimeOffset</c> 대응)을 제공합니다.
/// </summary>
/// <remarks>
///   <para>
///     주의: 이 유닛은 RTL 을 <b>복제하지 않습니다.</b> `System.DateUtils` 의 함수를 다시 선언하면
///     두 유닛을 함께 <c>uses</c> 한 코드에서 <b>uses 순서가 어느 구현을 부를지 결정</b>하고,
///     컴파일은 통과하므로 조용히 다른 코드가 돕니다. 여기에는 RTL 에 <b>없는 것만</b> 둡니다.
///   </para>
///   <para>
///     <c>TDateTime</c> 에 대한 메서드(<c>TDateTimeHelper</c>)도 여기 있습니다 —
///     주의: Delphi 는 타입당 record helper 를 <b>하나만</b> 적용하므로 한 유닛에 모아야 합니다.
///   </para>
/// </remarks>
unit System.DateUtilsExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.TimeSpan,
  System.DateUtils
  {$IFDEF MSWINDOWS}
  , Winapi.Windows   // TSystemTime · TFileTime (TDateTimeHelper.Create 오버로드)
  {$ENDIF}
  ;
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

const
  ShortDayNamesEnglish :array[1..7] of string =
    ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  ShortMonthNamesEnglish :array[1..12] of string =
    ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
     'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');

type
  /// <summary><c>TDateTime</c> 에 날짜·시각의 구성 요소 조회, 계산, 비교, 문자열 및 시간대 변환 기능을 더합니다.</summary>
  TDateTimeHelper = record helper for TDateTime
  private const
    CMillisPerDay = Int64(MSecsPerSec * SecsPerMin * MinsPerHour * HoursPerDay);
  private
    function CanUseFastPath(const AResult: TDateTime): Boolean; inline;
    function GetDay: Word; inline;
    function GetDate: TDateTime; inline;
    function GetDayOfWeek: Word; inline;
    function GetDayOfYear: Word; inline;
    function GetHour: Word; inline;
    function GetMillisecond: Word; inline;
    function GetMinute: Word; inline;
    function GetMonth: Word; inline;
    function GetSecond: Word; inline;
    function GetTime: TDateTime; inline;
    function GetYear: Integer; inline;
    class function GetNow: TDateTime; static; inline;
    class function GetToday: TDateTime; static; inline;
    class function GetTomorrow: TDateTime; static; inline;
    class function GetYesterDay: TDateTime; static; inline;
    procedure SetYear(const Value: Integer); inline;
    procedure SetDay(const Value: Word); inline;
    procedure SetHour(const Value: Word); inline;
    procedure SetMillisecond(const Value: Word); inline;
    procedure SetMinute(const Value: Word); inline;
    procedure SetMonth(const Value: Word); inline;
    procedure SetSecond(const Value: Word); inline;
    procedure SetDate(const Value: TDateTime); inline;
    procedure SetTime(const Value: TDateTime); inline;
  public
    class function Create(const AYear, AMonth, ADay: Word): TDateTime; overload; static; inline;
    class function Create(const AYear, AMonth, ADay, AHour, AMinute, ASecond,
      AMillisecond: Word): TDateTime; overload; static; inline;
    class function Create(const AStr: string): TDateTime; overload; static; inline;

    {$IFDEF MSWINDOWS}
    class function Create(const ASysTime: TSystemTime): TDateTime; overload; static; inline;
    class function Create(const AFileTime: TFileTime): TDateTime; overload; static; inline;
    {$ENDIF}

    /// <summary>날짜, 공백으로 구분한 날짜와 시각, 시간대가 붙은 ISO 8601 형식 또는 <c>/Date(...)/</c> 형식을 읽습니다.</summary>
    /// <param name="AConvertToLocal"><c>T</c> 와 시간대가 붙은 입력을 로컬 시각으로 바꿀지 지정합니다.</param>
    /// <returns>해석에 성공하면 True 이며, 그때 <paramref name="ADateTime"/> 을 읽을 수 있습니다.</returns>
    /// <remarks>주의: 소수 초의 숫자를 밀리초로 그대로 읽으므로 <c>.1</c> 은 1밀리초입니다.</remarks>
    class function TryStrToDateTime(const AStr: string;
      out ADateTime: TDateTime; const AConvertToLocal: Boolean = True): Boolean; static;

    /// <summary>이 컴퓨터의 현재 로컬 날짜와 시각.</summary>
    class property Now: TDateTime read GetNow;
    /// <summary>이 컴퓨터의 오늘 날짜 자정.</summary>
    class property Today: TDateTime read GetToday;
    /// <summary>이 컴퓨터의 어제 날짜 자정.</summary>
    class property Yesterday: TDateTime read GetYesterDay;
    /// <summary>이 컴퓨터의 내일 날짜 자정.</summary>
    class property Tomorrow: TDateTime read GetTomorrow;

    /// <summary>날짜 부분을 자정으로 읽습니다. 대입하면 새 값의 날짜부와 현재 값의 시각부를 합칩니다.</summary>
    /// <remarks>주의: 정수부와 소수부의 부호가 다르면 대입 후 날짜나 시각이 달라질 수 있습니다.</remarks>
    property Date: TDateTime read GetDate write SetDate;
    /// <summary>시각 부분을 날짜부 0 으로 읽습니다. 대입하면 현재 값의 날짜부와 새 값의 시각부를 합칩니다.</summary>
    /// <remarks>주의: 정수부와 소수부의 부호가 다르면 대입 후 날짜나 시각이 달라질 수 있습니다.</remarks>
    property Time: TDateTime read GetTime write SetTime;

    /// <summary>요일(1=월 … 7=일).</summary>
    property DayOfWeek: Word read GetDayOfWeek;
    /// <summary>그해 첫날부터 센 날짜 순번(1 ~ 366).</summary>
    property DayOfYear: Word read GetDayOfYear;

    /// <summary>날짜의 연도를 읽거나 바꿉니다. 바꾼 날짜가 유효해야 합니다.</summary>
    property Year: Integer read GetYear write SetYear;
    /// <summary>날짜의 월(1 ~ 12)을 읽거나 바꿉니다. 바꾼 날짜가 유효해야 합니다.</summary>
    property Month: Word read GetMonth write SetMonth;
    /// <summary>그달의 일자(1 ~ 31)를 읽거나 바꿉니다. 바꾼 날짜가 유효해야 합니다.</summary>
    property Day: Word read GetDay write SetDay;
    /// <summary>자정부터 센 시(0 ~ 23)를 읽거나 바꿉니다.</summary>
    property Hour: Word read GetHour write SetHour;
    /// <summary>해당 시 안의 분(0 ~ 59)을 읽거나 바꿉니다.</summary>
    property Minute: Word read GetMinute write SetMinute;
    /// <summary>해당 분 안의 초(0 ~ 59)를 읽거나 바꿉니다.</summary>
    property Second: Word read GetSecond write SetSecond;
    /// <summary>해당 초 안의 밀리초(0 ~ 999)를 읽거나 바꿉니다.</summary>
    property Millisecond: Word read GetMillisecond write SetMillisecond;

    /// <summary>연·월·일과 시·분·초·밀리초를 각각 출력 인수에 담습니다.</summary>
    procedure Decode(out AYear, AMonth, ADay,
      AHour, AMinute, ASecond, AMilliSecond: Word);

    /// <summary>지정한 서식으로 표시합니다. 서식이 비어 있으면 기본 날짜 서식으로 날짜만 표시합니다.</summary>
    function ToString(const AFormatStr: string = ''): string; overload; inline;

    /// <summary>벽시계 시각을 밀리초까지 ISO 8601 로 표시합니다. 로컬 값에는 UTC 오프셋이 붙고, UTC 값이나 오프셋이 0 인 값에는 <c>Z</c> 가 붙습니다.</summary>
    /// <param name="AIsUtcDateTime">값이 이미 UTC 이면 True.</param>
    /// <remarks>주의: 값이 0 이면 로컬 오프셋과 관계없이 <c>Z</c> 를 붙입니다.</remarks>
    function ToISO8601(const AIsUtcDateTime: Boolean = False): string;
    /// <summary>로컬 값은 UTC 로 바꾼 뒤 영문 요일·월 이름과 <c>GMT</c> 를 붙여 초 단위 RFC 1123 문자열로 표시합니다.</summary>
    /// <param name="AIsUtcDateTime">값이 이미 UTC 이면 True.</param>
    function ToRFC1123(const AIsUtcDateTime: Boolean = False): string;
    /// <summary>RTL 날짜 일련번호를 밀리초로 환산한 뒤 자정부터의 밀리초를 더합니다.</summary>
    function ToMilliseconds: Int64; inline;

    /// <summary>이 날짜가 속한 해의 첫날 자정.</summary>
    function StartOfYear: TDateTime; inline;
    /// <summary>이 날짜가 속한 해의 마지막 날 23:59:59.999.</summary>
    function EndOfYear: TDateTime; inline;
    /// <summary>이 날짜가 속한 달의 첫날 자정.</summary>
    function StartOfMonth: TDateTime; inline;
    /// <summary>이 날짜가 속한 달의 말일 23:59:59.999.</summary>
    function EndOfMonth: TDateTime; inline;
    /// <summary>이 날짜가 속한 주의 월요일 자정.</summary>
    function StartOfWeek: TDateTime; inline;
    /// <summary>이 날짜가 속한 주의 일요일 23:59:59.999.</summary>
    function EndOfWeek: TDateTime; inline;
    /// <summary>이 날짜의 자정(00:00:00.000).</summary>
    function StartOfDay: TDateTime; inline;
    /// <summary>이 날짜의 마지막 밀리초(23:59:59.999).</summary>
    function EndOfDay: TDateTime; inline;

    /// <summary>시각을 유지한 채 지정한 해 수를 더합니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function AddYears(const ANumberOfYears: Integer = 1): TDateTime; inline;
    /// <summary>시각을 유지한 채 지정한 달 수를 더합니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function AddMonths(const ANumberOfMonths: Integer = 1): TDateTime; inline;
    /// <summary>시각을 유지한 채 날짜에 지정한 일수를 더합니다.</summary>
    function AddDays(const ANumberOfDays: Integer = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 시간 수를 더한 날짜와 시각을 돌려줍니다.</summary>
    function AddHours(const ANumberOfHours: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 분 수를 더한 날짜와 시각을 돌려줍니다.</summary>
    function AddMinutes(const ANumberOfMinutes: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 초 수를 더한 날짜와 시각을 돌려줍니다.</summary>
    function AddSeconds(const ANumberOfSeconds: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 밀리초 수를 더한 날짜와 시각을 돌려줍니다.</summary>
    function AddMilliseconds(const ANumberOfMilliseconds: Int64 = 1): TDateTime; inline;

    /// <summary>시각을 유지한 채 지정한 해 수를 뺍니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function DecYears(const ANumberOfYears: Integer = 1): TDateTime; inline;
    /// <summary>시각을 유지한 채 지정한 달 수를 뺍니다. 새 달에 해당 일자가 없으면 말일로 맞춥니다.</summary>
    function DecMonths(const ANumberOfMonths: Integer = 1): TDateTime; inline;
    /// <summary>시각을 유지한 채 날짜에서 지정한 일수를 뺍니다.</summary>
    function DecDays(const ANumberOfDays: Integer = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 시간 수를 뺀 날짜와 시각을 돌려줍니다.</summary>
    function DecHours(const ANumberOfHours: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 분 수를 뺀 날짜와 시각을 돌려줍니다.</summary>
    function DecMinutes(const ANumberOfMinutes: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 초 수를 뺀 날짜와 시각을 돌려줍니다.</summary>
    function DecSeconds(const ANumberOfSeconds: Int64 = 1): TDateTime; inline;
    /// <summary>날짜 경계를 넘겨 계산하여 지정한 밀리초 수를 뺀 날짜와 시각을 돌려줍니다.</summary>
    function DecMilliseconds(const ANumberOfMilliseconds: Int64 = 1): TDateTime; inline;

    /// <summary>이 값이 비교 대상보다 이르면 -1, 같으면 0, 늦으면 1 을 돌려줍니다.</summary>
    function CompareTo(const ADateTime: TDateTime): TValueRelationship; inline;
    /// <summary>두 값의 날짜와 시각이 밀리초 단위로 같은지.</summary>
    function Equals(const ADateTime: TDateTime): Boolean; inline;
    /// <summary>두 값의 연·월·일이 같은지.</summary>
    function IsSameDay(const ADateTime: TDateTime): Boolean; inline;
    /// <summary>두 값의 연도와 월이 같은지.</summary>
    function IsSameMonth(const ADateTime: TDateTime): Boolean;
    /// <summary>두 값의 연도가 같은지.</summary>
    function IsSameYear(const ADateTime: TDateTime): Boolean;
    /// <summary>이 날짜와 시각이 시작과 끝 사이에 있는지. <paramref name="AInclusive"/> 가 True 이면 양 끝을 포함합니다.</summary>
    function InRange(const AStartDateTime, AEndDateTime: TDateTime; const AInclusive: Boolean = True): Boolean; inline;
    /// <summary>이 날짜가 속한 해가 윤년인지.</summary>
    function IsInLeapYear: Boolean; inline;
    /// <summary>날짜 부분이 이 컴퓨터의 오늘 날짜와 같은지.</summary>
    function IsToday: Boolean; inline;
    /// <summary>시각이 자정부터 정오 전까지인지.</summary>
    function IsAM: Boolean; inline;
    /// <summary>시각이 정오부터 하루 끝까지인지.</summary>
    function IsPM: Boolean; inline;

    /// <summary>두 날짜와 시각의 차이를 평균 1년 길이로 환산한 절댓값(단위 미만 버림).</summary>
    function YearsBetween(const ADateTime: TDateTime): Integer; inline;
    /// <summary>두 날짜와 시각의 차이를 평균 한 달 길이로 환산한 절댓값(단위 미만 버림).</summary>
    function MonthsBetween(const ADateTime: TDateTime): Integer; inline;
    /// <summary>두 날짜와 시각 사이의 정수 주 수(절댓값).</summary>
    function WeeksBetween(const ADateTime: TDateTime): Integer; inline;
    /// <summary>두 날짜와 시각 사이의 정수 일수(절댓값).</summary>
    function DaysBetween(const ADateTime: TDateTime): Integer; inline;
    /// <summary>두 날짜와 시각 사이의 정수 시간 수(절댓값).</summary>
    function HoursBetween(const ADateTime: TDateTime): Int64; inline;
    /// <summary>두 날짜와 시각 사이의 정수 분 수(절댓값).</summary>
    function MinutesBetween(const ADateTime: TDateTime): Int64; inline;
    /// <summary>두 날짜와 시각 사이의 정수 초 수(절댓값).</summary>
    function SecondsBetween(const ADateTime: TDateTime): Int64; inline;
    /// <summary>두 날짜와 시각 사이의 밀리초 수(절댓값).</summary>
    function MilliSecondsBetween(const ADateTime: TDateTime): Int64; inline;

    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 평균 1년 길이로 환산합니다(단위 미만 버림).</summary>
    function YearsDiffer(const ADateTime: TDateTime): Integer; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 평균 한 달 길이로 환산합니다(단위 미만 버림).</summary>
    function MonthsDiffer(const ADateTime: TDateTime): Integer; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 주 단위로 환산합니다(단위 미만 버림).</summary>
    function WeeksDiffer(const ADateTime: TDateTime): Integer; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 일 단위로 환산합니다(단위 미만 버림).</summary>
    function DaysDiffer(const ADateTime: TDateTime): Integer; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 시간 단위로 환산합니다(단위 미만 버림).</summary>
    function HoursDiffer(const ADateTime: TDateTime): Int64; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 분 단위로 환산합니다(단위 미만 버림).</summary>
    function MinutesDiffer(const ADateTime: TDateTime): Int64; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이를 초 단위로 환산합니다(단위 미만 버림).</summary>
    function SecondsDiffer(const ADateTime: TDateTime): Int64; inline;
    /// <summary>이 값에서 <paramref name="ADateTime"/> 을 뺀 차이의 밀리초 수.</summary>
    function MilliSecondsDiffer(const ADateTime: TDateTime): Int64; inline;

    /// <summary>두 날짜와 시각의 차이의 절댓값을 평균 1년 길이로 환산하고 단위 미만을 버린 값이 <paramref name="AYears"/> 이하인지.</summary>
    function WithinYears(const ADateTime: TDateTime; const AYears: Integer): Boolean; inline;
    /// <summary>두 날짜와 시각의 차이의 절댓값을 평균 한 달 길이로 환산하고 단위 미만을 버린 값이 <paramref name="AMonths"/> 이하인지.</summary>
    function WithinMonths(const ADateTime: TDateTime; const AMonths: Integer): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 정수 주 수(단위 미만 버림)가 <paramref name="AWeeks"/> 이하인지.</summary>
    function WithinWeeks(const ADateTime: TDateTime; const AWeeks: Integer): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 정수 일수(단위 미만 버림)가 <paramref name="ADays"/> 이하인지.</summary>
    function WithinDays(const ADateTime: TDateTime; const ADays: Integer): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 정수 시간 수(단위 미만 버림)가 <paramref name="AHours"/> 이하인지.</summary>
    function WithinHours(const ADateTime: TDateTime; const AHours: Int64): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 정수 분 수(단위 미만 버림)가 <paramref name="AMinutes"/> 이하인지.</summary>
    function WithinMinutes(const ADateTime: TDateTime; const AMinutes: Int64): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 정수 초 수(단위 미만 버림)가 <paramref name="ASeconds"/> 이하인지.</summary>
    function WithinSeconds(const ADateTime: TDateTime; const ASeconds: Int64): Boolean; inline;
    /// <summary>두 날짜와 시각 사이의 밀리초 수가 <paramref name="AMilliseconds"/> 이하인지.</summary>
    function WithinMilliseconds(const ADateTime: TDateTime; const AMilliseconds: Int64): Boolean; inline;

    /// <summary>이 컴퓨터의 로컬 시각을 UTC 로 바꿉니다. 값이 0 이면 그대로 돌려줍니다.</summary>
    /// <param name="AForceDaylight">일광 절약 시간 종료로 시각이 겹칠 때 일광 절약 시간으로 해석하려면 True.</param>
    function ToUniversalTime(const AForceDaylight: Boolean = False): TDateTime; inline;
    /// <summary>UTC 시각을 이 컴퓨터의 로컬 시각으로 바꿉니다. 값이 0 이면 그대로 돌려줍니다.</summary>
    function ToLocalTime: TDateTime; inline;
    /// <summary>RTL 날짜 일련번호와 자정부터의 밀리초를 담은 <c>TTimeStamp</c> 로 바꿉니다.</summary>
    function ToTimeStamp: TTimeStamp; inline;
  end;

/// <summary>기본 <c>FormatSettings</c> 의 날짜·시각 서식과 구분자를 고정하고 요일·월 약칭을 영문으로 바꿉니다.</summary>
/// <remarks>주의: 이후 기본 서식 설정을 사용하는 RTL 입출력에도 적용됩니다.</remarks>
procedure InitDefaultFormatSettings;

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
  ///     이 타입은 윈도우가 아는 <b>모든 시간대</b>(이 장비 기준 141개)를 ID 로 찾아 씁니다.
  ///   </para>
  ///   <para>
  ///     주의: DST 규칙 판정은 <b>직접 계산하지 않고</b> 윈도우에 맡깁니다
  ///     (<c>GetTimeZoneInformationForYear</c> · <c>SystemTimeToTzSpecificLocalTime</c>).
  ///     연도별 과거 규칙까지 OS 가 알고 있으므로, 규칙을 손으로 옮기면 틀릴 일만 늘어납니다.
  ///   </para>
  /// </remarks>
  TTimeZoneExt = record
  strict private
    FId: string;

    function  YearInfo(AYear: Word): TTimeZoneInformation;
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
function SCOffsetToString(AOffsetMinutes: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.Lang;
{$ENDREGION}

{$REGION 'TDateTimeHelper'}

{ TDateTimeHelper }

{ 주의: 고정 길이 단위(일·시·분·초)는 직접 산술이 훨씬 빠르다.

  RTL 의 IncDay 는 IncHour → IncMinute → IncSecond → IncMilliSecond 로 네 단계를 내려가
  TimeStamp 왕복까지 한다(측정: 31.7ns vs 1.4ns, 23배). 결과는 같다 —
  docs/reference/datetime-performance.md 에서 1024개 날짜와 1800년 케이스로 대조했다.

  주의: 단 <b>1899-12-30 이전 날짜</b>에서는 <b>정수 일수만</b> 안전하다. 소수(시·분·초)를 더하면
    날짜부가 음수·시간부가 양수인 표현 탓에 엉뚱한 날이 된다. 그래서 시·분·초는 그 구간에서만
    RTL 함수로 넘긴다(아래 IsNegativeDate 분기). }
{ 빠른 경로를 써도 되는지 판단한다.

  주의: <b>양쪽 끝이 모두 0 이상</b>이어야 한다. 1899-12-30(=0) 근처를 넘나들면 결과가 음수가 되고,
    그때는 날짜부 음수·시간부 양수라는 이중 표현 탓에 값이 어긋난다.
    처음에 <c>Self < 0</c> 만 봤다가 검증 하네스에 걸렸다(1899-12-27~30 구간에서 전부 실패). }
function TDateTimeHelper.CanUseFastPath(const AResult: TDateTime): Boolean;
begin
  Result := (Self >= 0) and (AResult >= 0);
end;

function TDateTimeHelper.AddDays(const ANumberOfDays: Integer): TDateTime;
begin
  Result := Self + ANumberOfDays;
  if not CanUseFastPath(Result) then
  begin
    Result := IncDay(Self, ANumberOfDays);
  end;
end;

function TDateTimeHelper.AddHours(const ANumberOfHours: Int64): TDateTime;
begin
  Result := Self + ANumberOfHours / HoursPerDay;
  if not CanUseFastPath(Result) then
  begin
    Result := IncHour(Self, ANumberOfHours);
  end;
end;

function TDateTimeHelper.AddMilliseconds(const ANumberOfMilliseconds: Int64): TDateTime;
begin
  Result := Self + ANumberOfMilliseconds / MSecsPerDay;
  if not CanUseFastPath(Result) then
  begin
    Result := IncMilliSecond(Self, ANumberOfMilliseconds);
  end;
end;

function TDateTimeHelper.AddMinutes(const ANumberOfMinutes: Int64): TDateTime;
begin
  Result := Self + ANumberOfMinutes / MinsPerDay;
  if not CanUseFastPath(Result) then
  begin
    Result := IncMinute(Self, ANumberOfMinutes);
  end;
end;

function TDateTimeHelper.AddMonths(const ANumberOfMonths: Integer): TDateTime;
begin
  Result := IncMonth(Self, ANumberOfMonths);
end;

function TDateTimeHelper.AddSeconds(const ANumberOfSeconds: Int64): TDateTime;
begin
  Result := Self + ANumberOfSeconds / SecsPerDay;
  if not CanUseFastPath(Result) then
  begin
    Result := IncSecond(Self, ANumberOfSeconds);
  end;
end;

function TDateTimeHelper.AddYears(const ANumberOfYears: Integer): TDateTime;
begin
  Result := IncYear(Self, ANumberOfYears);
end;

function TDateTimeHelper.CompareTo(const ADateTime: TDateTime): TValueRelationship;
begin
  Result := CompareDateTime(Self, ADateTime);
end;

class function TDateTimeHelper.Create(const AYear, AMonth,
  ADay: Word): TDateTime;
begin
  Result := EncodeDate(AYear, AMonth, ADay);
end;

class function TDateTimeHelper.Create(const AYear, AMonth, ADay, AHour, AMinute,
  ASecond, AMillisecond: Word): TDateTime;
begin
  Result := EncodeDateTime(AYear, AMonth, ADay, AHour, AMinute, ASecond, AMillisecond);
end;

function TDateTimeHelper.DaysBetween(const ADateTime: TDateTime): Integer;
begin
  Result := System.DateUtils.DaysBetween(Self, ADateTime);
end;

function TDateTimeHelper.DaysDiffer(const ADateTime: TDateTime): Integer;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds) div CMillisPerDay;
end;

function TDateTimeHelper.DecDays(const ANumberOfDays: Integer): TDateTime;
begin
  Result := AddDays(0 - ANumberOfDays);
end;

function TDateTimeHelper.DecHours(const ANumberOfHours: Int64): TDateTime;
begin
  Result := AddHours(0 - ANumberOfHours);
end;

function TDateTimeHelper.DecMilliseconds(
  const ANumberOfMilliseconds: Int64): TDateTime;
begin
  Result := AddMilliseconds(0 - ANumberOfMilliseconds);
end;

function TDateTimeHelper.DecMinutes(const ANumberOfMinutes: Int64): TDateTime;
begin
  Result := AddMinutes(0 - ANumberOfMinutes);
end;

function TDateTimeHelper.DecMonths(const ANumberOfMonths: Integer): TDateTime;
begin
  Result := AddMonths(0 - ANumberOfMonths);
end;

procedure TDateTimeHelper.Decode(out AYear, AMonth, ADay, AHour, AMinute,
  ASecond, AMilliSecond: Word);
begin
  DecodeDate(Self, AYear, AMonth, ADay);
  DecodeTime(Self, AHour, AMinute, ASecond, AMilliSecond);
end;

function TDateTimeHelper.DecSeconds(const ANumberOfSeconds: Int64): TDateTime;
begin
  Result := AddSeconds(0 - ANumberOfSeconds);
end;

function TDateTimeHelper.DecYears(const ANumberOfYears: Integer): TDateTime;
begin
  Result := AddYears(0 - ANumberOfYears);
end;

function TDateTimeHelper.EndOfDay: TDateTime;
begin
  Result := EndOfTheDay(Self);
end;

function TDateTimeHelper.EndOfMonth: TDateTime;
begin
  Result := EndOfTheMonth(Self);
end;

function TDateTimeHelper.EndOfWeek: TDateTime;
begin
  Result := EndOfTheWeek(Self);
end;

function TDateTimeHelper.EndOfYear: TDateTime;
begin
  Result := EndOfTheYear(Self);
end;

function TDateTimeHelper.Equals(const ADateTime: TDateTime): Boolean;
begin
  Result := SameDateTime(Self, ADateTime);
end;

function TDateTimeHelper.GetDate: TDateTime;
begin
  Result := DateOf(Self);
end;

function TDateTimeHelper.GetDay: Word;
begin
  Result := DayOf(Self);
end;

function TDateTimeHelper.GetDayOfWeek: Word;
begin
  Result := DayOfTheWeek(Self);
end;

function TDateTimeHelper.GetDayOfYear: Word;
begin
  Result := DayOfTheYear(Self);
end;

function TDateTimeHelper.GetHour: Word;
begin
  Result := HourOf(Self);
end;

function TDateTimeHelper.GetMillisecond: Word;
begin
  Result := MilliSecondOf(Self);
end;

function TDateTimeHelper.GetMinute: Word;
begin
  Result := MinuteOf(Self);
end;

function TDateTimeHelper.GetMonth: Word;
begin
  Result := MonthOf(Self);
end;

class function TDateTimeHelper.GetNow: TDateTime;
begin
  Result := System.SysUtils.Now;
end;

function TDateTimeHelper.GetSecond: Word;
begin
  Result := SecondOf(Self);
end;

function TDateTimeHelper.GetTime: TDateTime;
begin
  Result := TimeOf(Self);
end;

class function TDateTimeHelper.GetToday: TDateTime;
begin
  Result := System.SysUtils.Date;
end;

class function TDateTimeHelper.GetTomorrow: TDateTime;
begin
  Result := System.SysUtils.Date + 1;
end;

function TDateTimeHelper.GetYear: Integer;
begin
  Result := YearOf(Self);
end;

class function TDateTimeHelper.GetYesterDay: TDateTime;
begin
  Result := System.SysUtils.Date - 1;
end;

function TDateTimeHelper.HoursBetween(const ADateTime: TDateTime): Int64;
begin
  Result := System.DateUtils.HoursBetween(Self, ADateTime);
end;

function TDateTimeHelper.HoursDiffer(const ADateTime: TDateTime): Int64;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
    div (MSecsPerSec * SecsPerMin * MinsPerHour);
end;

function TDateTimeHelper.InRange(const AStartDateTime, AEndDateTime: TDateTime; const AInclusive: Boolean): Boolean;
begin
  Result := DateTimeInRange(Self, AStartDateTime, AEndDateTime, AInclusive);
end;

function TDateTimeHelper.IsAM: Boolean;
begin
  Result := System.DateUtils.IsAM(Self);
end;

function TDateTimeHelper.IsInLeapYear: Boolean;
begin
  Result := System.DateUtils.IsInLeapYear(Self);
end;

function TDateTimeHelper.IsPM: Boolean;
begin
  Result := System.DateUtils.IsPM(Self);
end;

function TDateTimeHelper.IsSameDay(const ADateTime: TDateTime): Boolean;
begin
  Result := (Trunc(Self) = Trunc(ADateTime));
end;

function TDateTimeHelper.IsSameMonth(const ADateTime: TDateTime): Boolean;
var
  Y1, Y2, M1, M2, D: Word;
begin
  DecodeDate(Self, Y1, M1, D);
  DecodeDate(ADateTime, Y2, M2, D);
  Result := (Y1 = Y2) and (M1 = M2);
end;

function TDateTimeHelper.IsSameYear(const ADateTime: TDateTime): Boolean;
var
  Y1, Y2, M, D: Word;
begin
  DecodeDate(Self, Y1, M, D);
  DecodeDate(ADateTime, Y2, M, D);
  Result := (Y1 = Y2);
end;

function TDateTimeHelper.IsToday: Boolean;
begin
  Result := System.DateUtils.IsToday(Self);
end;

function TDateTimeHelper.MilliSecondsBetween(const ADateTime: TDateTime): Int64;
begin
  Result := System.DateUtils.MilliSecondsBetween(Self, ADateTime);
end;

function TDateTimeHelper.MilliSecondsDiffer(const ADateTime: TDateTime): Int64;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds);
end;

function TDateTimeHelper.MinutesBetween(const ADateTime: TDateTime): Int64;
begin
  Result := System.DateUtils.MinutesBetween(Self, ADateTime);
end;

function TDateTimeHelper.MinutesDiffer(const ADateTime: TDateTime): Int64;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
    div (MSecsPerSec * SecsPerMin);
end;

function TDateTimeHelper.MonthsBetween(const ADateTime: TDateTime): Integer;
begin
  Result := System.DateUtils.MonthsBetween(Self, ADateTime);
end;

function TDateTimeHelper.MonthsDiffer(const ADateTime: TDateTime): Integer;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
     div Round(CMillisPerDay * ApproxDaysPerMonth);
end;

function TDateTimeHelper.SecondsBetween(const ADateTime: TDateTime): Int64;
begin
  Result := System.DateUtils.SecondsBetween(Self, ADateTime);
end;

function TDateTimeHelper.SecondsDiffer(const ADateTime: TDateTime): Int64;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
    div (MSecsPerSec);
end;

procedure TDateTimeHelper.SetDate(const Value: TDateTime);
begin
  Self := Trunc(Value) + Frac(Self);
end;

procedure TDateTimeHelper.SetDay(const Value: Word);
begin
  Self := RecodeDay(Self, Value);
end;

procedure TDateTimeHelper.SetHour(const Value: Word);
begin
  Self := RecodeHour(Self, Value);
end;

procedure TDateTimeHelper.SetMillisecond(const Value: Word);
begin
  Self := RecodeMilliSecond(Self, Value);
end;

procedure TDateTimeHelper.SetMinute(const Value: Word);
begin
  Self := RecodeMinute(Self, Value);
end;

procedure TDateTimeHelper.SetMonth(const Value: Word);
begin
  Self := RecodeMonth(Self, Value);
end;

procedure TDateTimeHelper.SetSecond(const Value: Word);
begin
  Self := RecodeSecond(Self, Value);
end;

procedure TDateTimeHelper.SetTime(const Value: TDateTime);
begin
  Self := Trunc(Self) + Frac(Value);
end;

procedure TDateTimeHelper.SetYear(const Value: Integer);
begin
  Self := RecodeYear(Self, Value);
end;

function TDateTimeHelper.StartOfDay: TDateTime;
begin
  Result := StartOfTheDay(Self);
end;

function TDateTimeHelper.StartOfMonth: TDateTime;
begin
  Result := StartOfTheMonth(Self);
end;

function TDateTimeHelper.StartOfWeek: TDateTime;
begin
  Result := StartOfTheWeek(Self);
end;

function TDateTimeHelper.StartOfYear: TDateTime;
begin
  Result := StartOfTheYear(Self);
end;

function TDateTimeHelper.ToISO8601(const AIsUtcDateTime: Boolean): string;
const
  NEG: array [Boolean] of string = ('-', '+');
var
  LOffset: TDateTime;
  LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilliseconds: Word;
begin
  // 2015-02-01T16:08:19.202Z {lint:keep}
  DecodeDate(Self, LYear, LMonth, LDay);
  DecodeTime(Self, LHour, LMinute, LSecond, LMilliseconds);
  Result := SysUtils.Format('%.4d-%.2d-%.2dT%.2d:%.2d:%.2d.%.3d', [LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilliseconds]);

  if not AIsUtcDateTime and (Self <> 0) then
    LOffset := Self - Self.ToUniversalTime
  else
    LOffset := 0;

  if (LOffset <> 0) then
  begin
    // 음수 오프셋은 부호를 분리하고 절대값을 분해해야 시/분이 올바르다
    DecodeTime(Abs(LOffset), LHour, LMinute, LSecond, LMilliseconds);
    Result := SysUtils.Format('%s%s%.2d:%.2d', [Result, NEG[LOffset > 0], LHour, LMinute]);
  end else
    Result := Result + 'Z';
end;

function TDateTimeHelper.ToLocalTime: TDateTime;
begin
  if (Self <> 0) then
    Result := TTimeZone.Local.ToLocalTime(Self)
  else
    Result := Self;
end;

function TDateTimeHelper.ToMilliseconds: Int64;
var
  LTimeStamp: TTimeStamp;
begin
  LTimeStamp := Self.ToTimeStamp;
  Result := (Int64(LTimeStamp.Date) * MSecsPerDay) + LTimeStamp.Time;
end;

function TDateTimeHelper.ToRFC1123(const AIsUtcDateTime: Boolean): string;
const
  RFC1123_StrWeekDay :array[1..7] of string =
    ('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun');
  RFC1123_StrMonth :array[1..12] of string =
    ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
     'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');
var
  LDateTime: TDateTime;
  LYear, LMonth, LDay, LDayOfWeek: Word;
  LHour, LMin,   LSec, LMSec: Word;
begin
  if not AIsUtcDateTime then
    LDateTime := Self.ToUniversalTime
  else
    LDateTime := Self;

  DecodeDateTime(LDateTime,
    LYear, LMonth, LDay,
    LHour, LMin,   LSec, LMSec);
  LDayOfWeek := DayOfTheWeek(LDateTime);

  // Fri, 30 Jul 2024 10:10:35 GMT
  Result := SysUtils.Format('%s, %.2d %s %.4d %.2d:%.2d:%.2d GMT', [
    RFC1123_StrWeekDay[LDayOfWeek],
    LDay,
    RFC1123_StrMonth[LMonth],
    LYear, LHour, LMin, LSec
  ]);
end;

function TDateTimeHelper.ToString(const AFormatStr: string): string;
begin
  if (AFormatStr = '') then
    Result := DateToStr(Self)
  else
    Result := FormatDateTime(AFormatStr, Self);
end;

function TDateTimeHelper.ToTimeStamp: TTimeStamp;
begin
  Result := DateTimeToTimeStamp(Self);
end;

function TDateTimeHelper.ToUniversalTime(
  const AForceDaylight: Boolean): TDateTime;
begin
  if (Self <> 0) then
    Result := TTimeZone.Local.ToUniversalTime(Self, AForceDaylight)
  else
    Result := Self;
end;

class function TDateTimeHelper.TryStrToDateTime(const AStr: string;
  out ADateTime: TDateTime; const AConvertToLocal: Boolean): Boolean;

  function ParseDateTimePart(P: PChar; var AValue: Integer; MaxLen: Integer): PChar;
  var
    V: Integer;
  begin
    Result := P;
    V := 0;
    while CharInSet(Result^, ['0'..'9']) and (MaxLen > 0) do
    begin
      V := V * 10 + (Ord(Result^) - Ord('0'));
      Inc(Result);
      Dec(MaxLen);
    end;
    AValue := V;
  end;

  { 소수 초 — 자릿수와 무관하게 밀리초로 맞춘다(넷째 자리에서 반올림).
    주의: 세 자리 「개수」로 읽으면 「.5」 가 5ms 가 되고, .NET·파이썬의 일곱·여섯 자리는 읽지 못해 실패했다. }
  function ParseFraction(P: PChar; var AMSec: Integer): PChar;
  var
    LDigits: Integer;
    LRoundUp: Boolean;
  begin
    Result := P;
    AMSec := 0;
    LDigits := 0;
    LRoundUp := False;
    while CharInSet(Result^, ['0'..'9']) do
    begin
      if LDigits < 3 then
      begin
        AMSec := AMSec * 10 + (Ord(Result^) - Ord('0'));
      end
      else
      if LDigits = 3 then
      begin
        LRoundUp := Result^ >= '5';
      end;

      Inc(LDigits);
      Inc(Result);
    end;

    while (LDigits > 0) and (LDigits < 3) do
    begin
      AMSec := AMSec * 10;
      Inc(LDigits);
    end;

    if LRoundUp and (AMSec < 999) then
    begin
      Inc(AMSec);
    end;
  end;

var
  P, PEnd: PChar;
  LMSecsSince1970: Int64;
  LYear, LMonth, LDay, LHour, LMin, LSec, LMSec: Integer;
  LOffsetHour, LOffsetMin: Integer;
  LSign: Double;
  LTime: TDateTime;
begin
  ADateTime := 0;
  if (AStr = '') then
  begin
    Exit(False);
  end;

  P := PChar(AStr);
  PEnd := P + Length(AStr);
  if (P^ = '/') and (StrLComp('Date(', P + 1, 5) = 0) then  // .NET: milliseconds since 1970-01-01
  begin
    Inc(P, 6);
    LMSecsSince1970 := 0;
    // 1970 년 이전은 음수다 — 앞의 '-' 를 시간대 부호로 읽으면 1970-01-01 이 됐다.
    var LBefore1970 := (P < PEnd) and (P^ = '-');
    if LBefore1970 then
      Inc(P);
    while (P < PEnd) and CharInSet(P^, ['0'..'9']) do
    begin
      LMSecsSince1970 := LMSecsSince1970 * 10 + (Ord(P^) - Ord('0'));
      Inc(P);
    end;
    if LBefore1970 then
      LMSecsSince1970 := -LMSecsSince1970;
    if (P^ = '+') or (P^ = '-') then // timezone information
    begin
      Inc(P);
      while (P < PEnd) and CharInSet(P^, ['0'..'9']) do
        Inc(P);
    end;
    if (P + 2 = PEnd) and (P[0] = ')') and (P[1] = '/') then
      ADateTime := TDateTime(UnixDateDelta + (LMSecsSince1970 / MSecsPerDay))
    else
      Exit(False); // invalid format
  end else
  begin
    if (P^ = '-') then // negative year
      Inc(P);
    P := ParseDateTimePart(P, LYear, 4);
    if (P^ <> '-') then
      Exit(False); // invalid format
    P := ParseDateTimePart(P + 1, LMonth, 2);
    if (P^ <> '-') then
      Exit(False); // invalid format
    P := ParseDateTimePart(P + 1, LDay, 2);

    LHour := 0;
    LMin := 0;
    LSec := 0;
    LMSec := 0;
    if not TryEncodeDate(LYear, LMonth, LDay, ADateTime) then
    begin
      Exit(False);
    end;

    // ISO8601
    // "2015-02-01T16:08:19.202Z" {lint:keep}
    // "2015-02-01T16:08:19.202+08:00" {lint:keep}
    // "2015-02-01T16:08:19.202+0800" {lint:keep}
    // "2015-02-01T16:08:19.202+08" {lint:keep}
    // "2015-02-01T16:08:19.202+8" {lint:keep}
    if (P^ = 'T') then
    begin
      P := ParseDateTimePart(P + 1, LHour, 2);
      if (P^ <> ':') then
        Exit(False); // invalid format
      P := ParseDateTimePart(P + 1, LMin, 2);
      if (P^ = ':') then
      begin
        P := ParseDateTimePart(P + 1, LSec, 2);
        if (P^ = '.') then
          P := ParseFraction(P + 1, LMSec);
      end;
      if not TryEncodeTime(LHour, LMin, LSec, LMSec, LTime) then
      begin
        Exit(False);
      end;

      ADateTime := ADateTime + LTime;

      // 시간대가 없으면 현지 시각이다(ISO 8601) — 실패로 돌리지 않고 바꾸지도 않는다.
      if P >= PEnd then
        Exit(True);

      if (P^ <> 'Z') then
      begin
        if (P^ = '+') or (P^ = '-') then
        begin
          if (P^ = '+') then
            LSign := -1 //  +0100 means that the time is 1 hour later than UTC
          else
            LSign := 1;

          P := ParseDateTimePart(P + 1, LOffsetHour, 2);
          if (P^ = ':') then
            Inc(P);
          ParseDateTimePart(P, LOffsetMin, 2);

          if not TryEncodeTime(LOffsetHour, LOffsetMin, 0, 0, LTime) then
          begin
            Exit(False);
          end;

          ADateTime := ADateTime + (LTime * LSign);
        end else
          Exit(False); // invalid format
      end;

      // 시간대 포맷이 포함된 시간을 로컬 시간으로 변환
      if AConvertToLocal then
        ADateTime := ADateTime.ToLocalTime;
    end else
    // "2015-02-01 16:08:19.202" {lint:keep}
    if (P^ = ' ') then
    begin
      P := ParseDateTimePart(P + 1, LHour, 2);
      if (P^ <> ':') then
        Exit(False); // invalid format
      P := ParseDateTimePart(P + 1, LMin, 2);
      if (P^ = ':') then
      begin
        P := ParseDateTimePart(P + 1, LSec, 2);
        if (P^ = '.') then
          ParseFraction(P + 1, LMSec);
      end;
      if not TryEncodeTime(LHour, LMin, LSec, LMSec, LTime) then
      begin
        Exit(False);
      end;

      ADateTime := ADateTime + LTime;
    end else
    if (P < PEnd) then
      Exit(False);
  end;

  Result := True;
end;

function TDateTimeHelper.WeeksBetween(const ADateTime: TDateTime): Integer;
begin
  Result := System.DateUtils.WeeksBetween(Self, ADateTime);
end;

function TDateTimeHelper.WeeksDiffer(const ADateTime: TDateTime): Integer;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
     div (CMillisPerDay * DaysPerWeek);
end;

function TDateTimeHelper.WithinDays(const ADateTime: TDateTime;
  const ADays: Integer): Boolean;
begin
  Result := System.DateUtils.WithinPastDays(Self, ADateTime, ADays);
end;

function TDateTimeHelper.WithinHours(const ADateTime: TDateTime;
  const AHours: Int64): Boolean;
begin
  Result := System.DateUtils.WithinPastHours(Self, ADateTime, AHours);
end;

function TDateTimeHelper.WithinMilliseconds(const ADateTime: TDateTime;
  const AMilliseconds: Int64): Boolean;
begin
  Result := System.DateUtils.WithinPastMilliSeconds(Self, ADateTime, AMilliseconds);
end;

function TDateTimeHelper.WithinMinutes(const ADateTime: TDateTime;
  const AMinutes: Int64): Boolean;
begin
  Result := System.DateUtils.WithinPastMinutes(Self, ADateTime, AMinutes);
end;

function TDateTimeHelper.WithinMonths(const ADateTime: TDateTime;
  const AMonths: Integer): Boolean;
begin
  Result := System.DateUtils.WithinPastMonths(Self, ADateTime, AMonths);
end;

function TDateTimeHelper.WithinSeconds(const ADateTime: TDateTime;
  const ASeconds: Int64): Boolean;
begin
  Result := System.DateUtils.WithinPastSeconds(Self, ADateTime, ASeconds);
end;

function TDateTimeHelper.WithinWeeks(const ADateTime: TDateTime;
  const AWeeks: Integer): Boolean;
begin
  Result := System.DateUtils.WithinPastWeeks(Self, ADateTime, AWeeks);
end;

function TDateTimeHelper.WithinYears(const ADateTime: TDateTime;
  const AYears: Integer): Boolean;
begin
  Result := System.DateUtils.WithinPastYears(Self, ADateTime, AYears);
end;

function TDateTimeHelper.YearsBetween(const ADateTime: TDateTime): Integer;
begin
  Result := System.DateUtils.YearsBetween(Self, ADateTime);
end;

function TDateTimeHelper.YearsDiffer(const ADateTime: TDateTime): Integer;
begin
  Result := (Self.ToMilliseconds - ADateTime.ToMilliseconds)
     div Round(CMillisPerDay * ApproxDaysPerYear);
end;

class function TDateTimeHelper.Create(const AStr: string): TDateTime;
begin
  TryStrToDateTime(AStr, Result);
end;

{$IFDEF MSWINDOWS}
class function TDateTimeHelper.Create(const ASysTime: TSystemTime): TDateTime;
begin
  Result := Create(
    ASysTime.wYear,
    ASysTime.wMonth,
    ASysTime.wDay,
    ASysTime.wHour,
    ASysTime.wMinute,
    ASysTime.wSecond,
    ASysTime.wMilliseconds
  ).ToLocalTime;
end;

class function TDateTimeHelper.Create(const AFileTime: TFileTime): TDateTime;
var
  LSysTime: TSystemTime;
begin
  if FileTimeToSystemTime(AFileTime, LSysTime) then
    Result := Create(LSysTime)
  else
    Result := 0;
end;
{$ENDIF}

procedure InitDefaultFormatSettings;
var
  I: Integer;
begin
  FormatSettings.ShortDateFormat := 'yyyy-mm-dd';
  FormatSettings.ShortTimeFormat := 'hh":"nn":"ss';
  FormatSettings.LongDateFormat := 'yyyy-mm-dd';
  FormatSettings.LongTimeFormat := 'hh":"nn":"ss';
  FormatSettings.DateSeparator := '-';
  FormatSettings.TimeSeparator := ':';

  for I := Low(ShortDayNamesEnglish) to High(ShortDayNamesEnglish) do
    FormatSettings.ShortDayNames[I] := ShortDayNamesEnglish[I];

  for I := Low(ShortMonthNamesEnglish) to High(ShortMonthNamesEnglish) do
    FormatSettings.ShortMonthNames[I] := ShortMonthNamesEnglish[I];
end;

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

function SCOffsetToString(AOffsetMinutes: Integer): string;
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
    SCOffsetToString(FOffsetMinutes);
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
  TZ_REG_KEY = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Time Zones';
  TZ_SEP = '\';
  TZ_UTC_ID  = 'UTC';

{ 시간대 키(TZ_REG_KEY\AId)의 문자열 값; 키나 값이 없으면 ''.
  주의: TRegistry(System.Win.Registry)는 rtl 위의 rtlwinx 에 있어 rtl 유닛인 여기서는 못 쓴다. }
function ReadTimeZoneValue(const AId, AValueName: string): string;
begin
  Result := '';
  var KeyName := TZ_REG_KEY + TZ_SEP + AId;
  var Size: Cardinal := 0;
  if RegGetValueW(HKEY_LOCAL_MACHINE, PChar(KeyName), PChar(AValueName), RRF_RT_REG_SZ, nil, nil, @Size) <> ERROR_SUCCESS then
    Exit;
  if Size <= SizeOf(Char) then
    Exit;
  SetLength(Result, Size div SizeOf(Char));
  if RegGetValueW(HKEY_LOCAL_MACHINE, PChar(KeyName), PChar(AValueName), RRF_RT_REG_SZ, nil, PChar(Result), @Size) <> ERROR_SUCCESS then
    Exit('');
  SetLength(Result, StrLen(PChar(Result)));
end;

class function TTimeZoneExt.TryFindById(const AId: string; out AZone: TTimeZoneExt): Boolean;
begin
  Result := False;
  if AId = '' then
  begin
    Exit;
  end;

  var Key: HKEY;
  if RegOpenKeyExW(HKEY_LOCAL_MACHINE, PChar(TZ_REG_KEY + TZ_SEP + AId), 0, KEY_READ, Key) <> ERROR_SUCCESS then
  begin
    Exit;
  end;
  RegCloseKey(Key);

  AZone.FId := AId;
  Result := True;
end;

class function TTimeZoneExt.FindById(const AId: string): TTimeZoneExt;
begin
  if not TryFindById(AId, Result) then
  begin
    raise EDateError.Create(SRes(@STimeZoneNotFound, [AId]));
  end;
end;

class function TTimeZoneExt.Local: TTimeZoneExt;
var
  LDyn: TDynamicTimeZoneInformation;
begin
  { 주의: 로컬 시간대의 <b>키 이름</b>을 얻어야 다른 시간대와 같은 경로로 다룰 수 있다.
    GetTimeZoneInformation 은 표시 이름만 주므로 Dynamic 판을 쓴다. }
  FillChar(LDyn, SizeOf(LDyn), 0);
  if GetDynamicTimeZoneInformation(LDyn) = TIME_ZONE_ID_INVALID then
  begin
    raise EDateError.Create(SRes(@SLocalTimeZoneReadFailed));
  end;

  Result.FId := LDyn.TimeZoneKeyName;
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

    { 윈도우가 TZ_REG_KEY 아래 키를 하나씩 돌려준다(ERROR_NO_MORE_ITEMS 에서 끝) }
    var Zone: TDynamicTimeZoneInformation;
    var ZoneIndex: Cardinal := 0;
    while EnumDynamicTimeZoneInformation(ZoneIndex, Zone) = ERROR_SUCCESS do
    begin
      LList.Add(Zone.TimeZoneKeyName);
      Inc(ZoneIndex);
    end;

    Result := LList.ToStringArray;
  finally
    LList.Free;
  end;
end;

function TTimeZoneExt.Names: TTimeZoneNames;
begin
  Result := Default(TTimeZoneNames);
  Result.Id := FId;
  Result.DisplayName := ReadTimeZoneValue(FId, 'Display');
  Result.StandardName := ReadTimeZoneValue(FId, 'Std');
  Result.DaylightName := ReadTimeZoneValue(FId, 'Dlt');
end;

{ 그 해에 적용되는 규칙을 윈도우에서 받아 온다.

  주의: TimeZoneKeyName 만 채워 넘기면 윈도우가 <b>동적 DST(연도별 과거 규칙)</b>까지 찾아
    그 해의 TZI 를 돌려준다. 규칙을 직접 해석하지 않는 이유가 이것이다. }
function TTimeZoneExt.YearInfo(AYear: Word): TTimeZoneInformation;
var
  LDyn: TDynamicTimeZoneInformation;
begin
  FillChar(LDyn, SizeOf(LDyn), 0);
  StrPLCopy(LDyn.TimeZoneKeyName, FId, Length(LDyn.TimeZoneKeyName) - 1);

  FillChar(Result, SizeOf(Result), 0);
  if not GetTimeZoneInformationForYear(AYear, @LDyn, Result) then
  begin
    raise EDateError.Create(SRes(@STimeZoneRuleReadFailed, [FId, AYear]));
  end;
end;

function TTimeZoneExt.SupportsDaylightSavingTime(AYear: Word): Boolean;
begin
  { StandardDate.wMonth 가 0 이면 그 해에 전환이 없다(윈도우 규약). }
  Result := YearInfo(AYear).StandardDate.wMonth <> 0;
end;

function TTimeZoneExt.ToLocalTime(const AUtc: TDateTime): TDateTime;
var
  LUtcSys: TSystemTime;
  LLocalSys: TSystemTime;
begin
  DateTimeToSystemTime(AUtc, LUtcSys);
  var LInfo := YearInfo(LUtcSys.wYear);

  if not SystemTimeToTzSpecificLocalTime(@LInfo, LUtcSys, LLocalSys) then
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
  var LInfo := YearInfo(LLocalSys.wYear);

  if not TzSpecificLocalTimeToSystemTime(@LInfo, LLocalSys, LUtcSys) then
  begin
    raise EDateError.Create(SRes(@SLocalToUtcConversionFailed, [FId]));
  end;

  Result := SystemTimeToDateTime(LUtcSys);
end;

function TTimeZoneExt.GetUtcOffsetMinutes(const ALocal: TDateTime): Integer;
begin
  { 벽시계 → UTC 로 옮겨 차이를 잰다. 규칙 해석을 윈도우에 맡기는 김에 오프셋도 그렇게 얻는다. }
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
begin
  DateTimeToSystemTime(ALocal, LSys);
  var LInfo := YearInfo(LSys.wYear);

  if LInfo.StandardDate.wMonth = 0 then
  begin
    Exit(False);   // 그 해에 전환 없음
  end;

  { 표준 오프셋과 지금 오프셋을 비교한다 — 다르면 일광 절약 시간이다. }
  Result := GetUtcOffsetMinutes(ALocal) <> -(LInfo.Bias + LInfo.StandardBias);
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
  DateUtilsExtResStrings: array[0..10] of TResStringItem;

initialization
  DateUtilsExtResStrings[0].Res := @SNonExistentDate; DateUtilsExtResStrings[0].Name := 'SNonExistentDate';
  DateUtilsExtResStrings[1].Res := @SSerialNumberOutOfRange; DateUtilsExtResStrings[1].Name := 'SSerialNumberOutOfRange';
  DateUtilsExtResStrings[2].Res := @SNonExistentTime; DateUtilsExtResStrings[2].Name := 'SNonExistentTime';
  DateUtilsExtResStrings[3].Res := @SMillisecondOutOfDayRange; DateUtilsExtResStrings[3].Name := 'SMillisecondOutOfDayRange';
  DateUtilsExtResStrings[4].Res := @SOffsetOutOfRange; DateUtilsExtResStrings[4].Name := 'SOffsetOutOfRange';
  DateUtilsExtResStrings[5].Res := @SIso8601ParseFailed; DateUtilsExtResStrings[5].Name := 'SIso8601ParseFailed';
  DateUtilsExtResStrings[6].Res := @STimeZoneNotFound; DateUtilsExtResStrings[6].Name := 'STimeZoneNotFound';
  DateUtilsExtResStrings[7].Res := @SLocalTimeZoneReadFailed; DateUtilsExtResStrings[7].Name := 'SLocalTimeZoneReadFailed';
  DateUtilsExtResStrings[8].Res := @STimeZoneRuleReadFailed; DateUtilsExtResStrings[8].Name := 'STimeZoneRuleReadFailed';
  DateUtilsExtResStrings[9].Res := @SUtcToLocalConversionFailed; DateUtilsExtResStrings[9].Name := 'SUtcToLocalConversionFailed';
  DateUtilsExtResStrings[10].Res := @SLocalToUtcConversionFailed; DateUtilsExtResStrings[10].Name := 'SLocalToUtcConversionFailed';
  SCRegisterResStrings('System.DateUtilsExt', DateUtilsExtResStrings);

finalization
  SCUnregisterResStrings(DateUtilsExtResStrings);

end.
