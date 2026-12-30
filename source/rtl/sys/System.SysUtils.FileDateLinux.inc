{ Linux: a file date is time_t, the seconds since 1970 in universal time (Delphi's on POSIX, not Windows' DOS date).
  The C library has the time zone rules (TZ, /etc/localtime). }

type
  { struct tm }
  TZoneCalendar = record
    Second, Minute, Hour, Day, Month, Year, WeekDay, YearDay, Daylight: LongInt;
    Offset: Int64;
    Name: PAnsiChar;
  end;
  PZoneCalendar = ^TZoneCalendar;

{ POSIX does not require localtime_r to load the rules itself }
procedure ZoneTzSet; cdecl; external 'c' name 'tzset';
function ZoneLocalTimeR(var Time: Int64; var Calendar: TZoneCalendar): PZoneCalendar; cdecl; external 'c' name 'localtime_r';
function ZoneMakeTime(var Calendar: TZoneCalendar): Int64; cdecl; external 'c' name 'mktime';

function ZoneLocalTime(Time: Int64; out Calendar: TZoneCalendar): Boolean;
begin
  ZoneTzSet;
  Calendar := Default(TZoneCalendar);
  Result := ZoneLocalTimeR(Time, Calendar) <> nil;
end;


Function DateTimeToFileDate(DateTime : TDateTime) : Int64;
Var
  YY, MM, DD, H, m, s, msec : Word;
  Calendar: TZoneCalendar;
begin
  DecodeDate(DateTime, YY, MM, DD);
  DecodeTime(DateTime, H, m, s, msec);
  Calendar := Default(TZoneCalendar);
  Calendar.Year := YY - 1900;
  Calendar.Month := MM - 1;
  Calendar.Day := DD;
  Calendar.Hour := H;
  Calendar.Minute := m;
  Calendar.Second := s;
  Calendar.Daylight := -1;
  ZoneTzSet;
  Result := ZoneMakeTime(Calendar);
end;


Function UniversalToFileDate(DateTime : TDateTime) : int64;
Var
  YY, MM, DD, H, m, s, msec : Word;
begin
  DecodeDate(DateTime, YY, MM, DD);
  DecodeTime(DateTime, H, m, s, msec);
  Result := Int64(Trunc(EncodeDate(YY, MM, DD)) - UnixDateDelta) * SecsPerDay + H * 3600 + m * 60 + s;
end;


Function FileDateToDateTime (Filedate : Int64) : TDateTime;
Var
  Calendar: TZoneCalendar;
begin
  if not ZoneLocalTime(Filedate, Calendar) then
    raise EConvertError.CreateFmt(SInvalidDateTime, [IntToStr(Filedate)]);
  Result := ComposeDateTime(EncodeDate(Calendar.Year + 1900, Calendar.Month + 1, Calendar.Day),
    EncodeTime(Calendar.Hour, Calendar.Minute, Calendar.Second, 0));
end;


Function FileDateToUniversal (Filedate : Int64) : TDateTime;
Var
  Days, Seconds: Int64;
begin
  Days := Filedate div SecsPerDay;
  Seconds := Filedate mod SecsPerDay;
  if Seconds < 0 then
  begin
    Dec(Days);
    Inc(Seconds, SecsPerDay);
  end;
  Result := ComposeDateTime(UnixDateDelta + Days, Seconds / SecsPerDay);
end;
