{
    The platform's addition to the run time library (not an FPC unit).

    Time zones on Linux: the zone files of tzdata (RFC 8536).
 **********************************************************************}
unit System.Internal.LinuxZones;

{ The C library knows one zone, the process's own. System.Internal.OsApi asks for any: its file is read here
  ($TZDIR or /usr/share/zoneinfo), the changes it lists and the rule for the years after them (its last line). A zone's
  id is tzdata's ('Asia/Seoul'), not Windows' ('Korea Standard Time'). Only System's types: OsApi is below SysUtils.
  Seconds are since 1970; a "local" number of seconds is the wall clock read as if it were UTC. }

{$mode unleashed}

interface

type
  TZoneKind = record
    { seconds east of Greenwich }
    Offset: LongInt;
    Daylight: Boolean;
    Name: RawByteString;
  end;

  { a day of the year in the rule: Kind is 'M' (Month, Week, Day), 'J' (day 1..365, no 29 February) or #0 (day 0..365) }
  TZoneDay = record
    Kind: AnsiChar;
    Month, Week, Day: LongInt;
    { seconds after midnight, by the clock before the change; may be negative }
    Time: LongInt;
  end;

  TZoneRules = record
    { the process's own zone: the C library answers }
    Own: Boolean;
    Times: array of Int64;
    KindAt: array of Byte;
    Kinds: array of TZoneKind;
    { after the last of Times }
    HasRule: Boolean;
    RuleStandard, RuleDaylight: TZoneKind;
    { RuleDaylight.Name is not empty }
    First, Last: TZoneDay;
  end;

/// False when there is no such zone or its file is damaged. 'UTC' is always there.
function ReadZone(const AId: RawByteString; out AZone: TZoneRules): Boolean;
/// The process's own zone (TZ, /etc/localtime).
function OwnZone: TZoneRules;
/// The own zone's id; '' when it cannot be told.
function OwnZoneId: RawByteString;
/// What the zone's clocks show at a moment.
function ZoneKindAt(const AZone: TZoneRules; AUtc: Int64): TZoneKind;
/// The moment of a wall clock time. Of a time that comes twice the standard one; a time that is skipped is taken by
/// the clock before the change.
function ZoneLocalToUtc(const AZone: TZoneRules; ALocal: Int64): Int64;
/// The zone's kinds of time in a year: the standard one, and the daylight one when there is one.
procedure ZoneInYear(const AZone: TZoneRules; AYear: LongInt; out AStandard, ADaylight: TZoneKind; out AHasDaylight: Boolean);
/// The ids of tzdata's table, with 'UTC' first.
function ZoneIds: TArray<RawByteString>;

/// Days from 1970-01-01 of a date of the Gregorian calendar.
function DaysOfDate(AYear, AMonth, ADay: Int64): Int64;
procedure DateOfDays(ADays: Int64; out AYear, AMonth, ADay: LongInt);

implementation

uses
  BaseUnix, System.Internal.LinuxFiles;

const
  SecondsPerDay = 86400;

type
  { struct tm }
  TCalendar = record
    Second, Minute, Hour, Day, Month, Year, WeekDay, YearDay, Daylight: LongInt;
    Offset: Int64;
    Name: PAnsiChar;
  end;
  PCalendar = ^TCalendar;

procedure tzset; cdecl; external 'c' name 'tzset';
function localtime_r(var ATime: Int64; var ACalendar: TCalendar): PCalendar; cdecl; external 'c' name 'localtime_r';
function realpath(APath, AResolved: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'realpath';

function DaysOfDate(AYear, AMonth, ADay: Int64): Int64;
var
  Era, YearOfEra, DayOfYear: Int64;
begin
  { years that begin in March: the leap day is the last }
  if AMonth <= 2 then
    Dec(AYear);
  if AYear >= 0 then
    Era := AYear div 400
  else
    Era := (AYear - 399) div 400;
  YearOfEra := AYear - Era * 400;
  DayOfYear := (153 * ((AMonth + 9) mod 12) + 2) div 5 + ADay - 1;
  Result := Era * 146097 + YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear - 719468;
end;

procedure DateOfDays(ADays: Int64; out AYear, AMonth, ADay: LongInt);
var
  Era, DayOfEra, YearOfEra, DayOfYear, Month: Int64;
begin
  Inc(ADays, 719468);
  if ADays >= 0 then
    Era := ADays div 146097
  else
    Era := (ADays - 146096) div 146097;
  DayOfEra := ADays - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  Month := (5 * DayOfYear + 2) div 153;
  ADay := DayOfYear - (153 * Month + 2) div 5 + 1;
  AMonth := Month + 3;
  AYear := YearOfEra + Era * 400;
  if AMonth > 12 then
  begin
    Dec(AMonth, 12);
    Inc(AYear);
  end;
end;

function FloorDays(ASeconds: Int64): Int64;
begin
  Result := ASeconds div SecondsPerDay;
  if ASeconds mod SecondsPerDay < 0 then
    Dec(Result);
end;

function YearOf(ASeconds: Int64): LongInt;
var
  Month, Day: LongInt;
begin
  DateOfDays(FloorDays(ASeconds), Result, Month, Day);
end;

{ ---- the files ---- }

function ReadWhole(const APath: RawByteString; out AText: RawByteString): Boolean;
var
  Handle: cint;
  Info: Stat;
  Got: TSsize;
  Count: SizeInt;
begin
  Result := False;
  AText := '';
  Handle := fpOpen(PAnsiChar(APath), O_RDONLY or O_CLOEXEC);
  if Handle = -1 then
    Exit;
  if (fpFStat(Handle, Info) = 0) and fpS_ISREG(Info.st_mode) and (Info.st_size < 4 * 1024 * 1024) then
  begin
    SetLength(AText, Info.st_size);
    Count := 0;
    repeat
      Got := fpRead(Handle, PAnsiChar(AText) + Count, Length(AText) - Count);
      if Got > 0 then
        Inc(Count, Got);
    until (Count = Length(AText)) or (Got = 0) or ((Got = -1) and (fpgeterrno <> ESysEINTR));
    Result := Count = Length(AText);
  end;
  fpClose(Handle);
end;

function ZoneFolder: RawByteString;
begin
  Result := LinuxGetEnv('TZDIR');
  if Result = '' then
    Result := '/usr/share/zoneinfo';
  Result := Result + '/';
end;

{ a name of a zone, not a way out of the folder }
function IsZoneName(const AId: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := (AId <> '') and (Length(AId) < 256) and (AId[1] <> '/') and (Pos('..', AId) = 0);
  for I := 1 to Length(AId) do
    if not (AId[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '+', '/']) then
      Exit(False);
end;

{ ---- the rule: "EST5EDT,M3.2.0,M11.1.0", "<+0330>-3:30" ---- }

function ParseRule(const AText: RawByteString; var AZone: TZoneRules): Boolean;
var
  At: SizeInt;

  function Next: AnsiChar;
  begin
    if At <= Length(AText) then
      Result := AText[At]
    else
      Result := #0;
  end;

  function Name(out AName: RawByteString): Boolean;
  var
    Start: SizeInt;
  begin
    if Next = '<' then
    begin
      Inc(At);
      Start := At;
      while not (Next in ['>', #0]) do
        Inc(At);
      AName := Copy(AText, Start, At - Start);
      Result := Next = '>';
      Inc(At);
    end
    else
    begin
      Start := At;
      while Next in ['A'..'Z', 'a'..'z'] do
        Inc(At);
      AName := Copy(AText, Start, At - Start);
      Result := AName <> '';
    end;
  end;

  function Number(out ANumber: LongInt): Boolean;
  begin
    ANumber := 0;
    Result := Next in ['0'..'9'];
    while (Next in ['0'..'9']) and (ANumber < 100000) do
    begin
      ANumber := ANumber * 10 + Ord(Next) - Ord('0');
      Inc(At);
    end;
  end;

  { [+-]hh[:mm[:ss]] }
  function Clock(out ASeconds: LongInt): Boolean;
  var
    Sign, Part, Weight: LongInt;
  begin
    Sign := 1;
    if Next in ['+', '-'] then
    begin
      if Next = '-' then
        Sign := -1;
      Inc(At);
    end;
    Result := Number(ASeconds);
    ASeconds := ASeconds * 3600;
    Weight := 60;
    while Result and (Next = ':') and (Weight > 0) do
    begin
      Inc(At);
      Result := Number(Part);
      Inc(ASeconds, Part * Weight);
      Weight := Weight div 60;
    end;
    ASeconds := ASeconds * Sign;
  end;

  function Day(out ADay: TZoneDay): Boolean;
  begin
    ADay := Default(TZoneDay);
    Result := Next = ',';
    Inc(At);
    if not Result then
      Exit;
    if Next in ['M', 'J'] then
    begin
      ADay.Kind := Next;
      Inc(At);
    end;
    if ADay.Kind = 'M' then
    begin
      Result := Number(ADay.Month) and (Next = '.');
      Inc(At);
      Result := Result and Number(ADay.Week) and (Next = '.');
      Inc(At);
      Result := Result and Number(ADay.Day) and (ADay.Month in [1..12]) and (ADay.Week in [1..5]) and (ADay.Day in [0..6]);
    end
    else
      Result := Number(ADay.Day) and (ADay.Day <= 365);
    ADay.Time := 2 * 3600;
    if Result and (Next = '/') then
    begin
      Inc(At);
      Result := Clock(ADay.Time);
    end;
  end;

begin
  At := 1;
  Result := Name(AZone.RuleStandard.Name) and Clock(AZone.RuleStandard.Offset);
  if not Result then
    Exit;
  { POSIX counts to the west }
  AZone.RuleStandard.Offset := -AZone.RuleStandard.Offset;
  if Next = #0 then
    Exit;
  Result := Name(AZone.RuleDaylight.Name);
  if not Result then
    Exit;
  AZone.RuleDaylight.Daylight := True;
  AZone.RuleDaylight.Offset := AZone.RuleStandard.Offset + 3600;
  if not (Next in [',', #0]) then
  begin
    Result := Clock(AZone.RuleDaylight.Offset);
    AZone.RuleDaylight.Offset := -AZone.RuleDaylight.Offset;
  end;
  Result := Result and Day(AZone.First) and Day(AZone.Last) and (Next = #0);
end;

function ParseZone(const AText: RawByteString; out AZone: TZoneRules): Boolean;
const
  HeaderSize = 44;
var
  At, Size, NamesAt: SizeInt;
  { of the header: ttisutcnt, ttisstdcnt, leapcnt, timecnt, typecnt, charcnt }
  Counts: array[0..5] of LongInt;

  function BigEndian(AAt: SizeInt; ABytes: Integer): Int64;
  var
    I: Integer;
  begin
    if ABytes = 8 then
      Result := 0
    else
      { the sign }
      Result := -(Ord(AText[AAt]) shr 7);
    for I := 0 to ABytes - 1 do
      Result := (Result shl 8) or Ord(AText[AAt + I]);
  end;

  { the size of what follows the header; -1 for none }
  function Header(ATimeSize: Integer): Int64;
  var
    I: Integer;
  begin
    Result := -1;
    if (At + HeaderSize - 1 > Length(AText)) or (Copy(AText, At, 4) <> 'TZif') then
      Exit;
    for I := 0 to High(Counts) do
    begin
      Counts[I] := BigEndian(At + 20 + I * 4, 4);
      if (Counts[I] < 0) or (Counts[I] > Length(AText)) then
        Exit;
    end;
    Result := Int64(Counts[3]) * (ATimeSize + 1) + Int64(Counts[4]) * 6 + Counts[5] + Int64(Counts[2]) * (ATimeSize + 4) +
      Counts[1] + Counts[0];
    if At + HeaderSize + Result - 1 > Length(AText) then
      Result := -1;
  end;

var
  I, TimeSize, NameAt: Integer;
  Data: Int64;
begin
  Result := False;
  AZone := Default(TZoneRules);
  At := 1;
  TimeSize := 4;
  Data := Header(TimeSize);
  if Data < 0 then
    Exit;
  { version 2 and later: the same again with times of 8 bytes }
  if AText[5] >= '2' then
  begin
    Inc(At, HeaderSize + Data);
    TimeSize := 8;
    Data := Header(TimeSize);
    if Data < 0 then
      Exit;
  end;
  Inc(At, HeaderSize);
  Size := Data;
  SetLength(AZone.Times, Counts[3]);
  SetLength(AZone.KindAt, Counts[3]);
  SetLength(AZone.Kinds, Counts[4]);
  if Counts[4] = 0 then
    Exit;
  for I := 0 to Counts[3] - 1 do
  begin
    AZone.Times[I] := BigEndian(At + I * TimeSize, TimeSize);
    AZone.KindAt[I] := Ord(AText[At + Counts[3] * TimeSize + I]);
    if AZone.KindAt[I] >= Counts[4] then
      Exit;
  end;
  NamesAt := At + Counts[3] * (TimeSize + 1) + Counts[4] * 6;
  for I := 0 to Counts[4] - 1 do
  begin
    var KindAt := At + Counts[3] * (TimeSize + 1) + I * 6;
    AZone.Kinds[I].Offset := BigEndian(KindAt, 4);
    AZone.Kinds[I].Daylight := AText[KindAt + 4] <> #0;
    NameAt := Ord(AText[KindAt + 5]);
    while (NameAt < Counts[5]) and (AText[NamesAt + NameAt] <> #0) do
    begin
      AZone.Kinds[I].Name := AZone.Kinds[I].Name + AText[NamesAt + NameAt];
      Inc(NameAt);
    end;
  end;
  Result := True;
  if TimeSize = 4 then
    Exit;
  { the rule, on a line of its own; empty when there is none }
  Inc(At, Size);
  if (At <= Length(AText)) and (AText[At] = #10) then
  begin
    var Rule := Copy(AText, At + 1, Length(AText));
    var LineEnd := Pos(#10, Rule);
    if LineEnd > 0 then
      SetLength(Rule, LineEnd - 1);
    if Rule <> '' then
    begin
      AZone.HasRule := ParseRule(Rule, AZone);
      Result := AZone.HasRule;
    end;
  end;
end;

function ReadZone(const AId: RawByteString; out AZone: TZoneRules): Boolean;
var
  Text: RawByteString;
begin
  AZone := Default(TZoneRules);
  Result := IsZoneName(AId) and ReadWhole(ZoneFolder + AId, Text) and ParseZone(Text, AZone);
  if not Result and (AId = 'UTC') then
  begin
    AZone := Default(TZoneRules);
    AZone.HasRule := True;
    AZone.RuleStandard.Name := 'UTC';
    Result := True;
  end;
end;

function OwnZone: TZoneRules;
begin
  Result := Default(TZoneRules);
  Result.Own := True;
end;

function OwnZoneId: RawByteString;
const
  Marks: array[0..1] of RawByteString = ('/zoneinfo/posix/', '/zoneinfo/');
var
  Resolved: array[0..4096] of AnsiChar;
  Zone: TZoneRules;
  Info: Stat;
  I: Integer;
begin
  Result := LinuxGetEnv('TZ');
  if (Result <> '') and (Result[1] = ':') then
    Delete(Result, 1, 1);
  if Result <> '' then
  begin
    if ReadZone(Result, Zone) then
      Exit;
    { a file, or a rule without a name }
    if Result[1] <> '/' then
      Exit('');
  end
  else
  begin
    Result := '/etc/localtime';
    if fplstat(PAnsiChar(Result), Info) <> 0 then
      Exit('UTC');
  end;
  if realpath(PAnsiChar(Result), @Resolved[0]) = nil then
    Exit('');
  Result := PAnsiChar(@Resolved[0]);
  for I := 0 to High(Marks) do
    if Pos(Marks[I], Result) > 0 then
    begin
      Delete(Result, 1, Pos(Marks[I], Result) + Length(Marks[I]) - 1);
      Break;
    end;
  if ReadZone(Result, Zone) then
    Exit;
  { a copy instead of a link: Debian writes the name down }
  if ReadWhole('/etc/timezone', Result) then
  begin
    while (Result <> '') and (Result[Length(Result)] <= ' ') do
      SetLength(Result, Length(Result) - 1);
    if ReadZone(Result, Zone) then
      Exit;
  end;
  Result := '';
end;

{ ---- the clock ---- }

{ the day of the rule in a year, as the wall clock's seconds }
function ChangeInYear(const ADay: TZoneDay; AYear: LongInt): Int64;
var
  Days, WeekDay: Int64;
  LeapYear: Boolean;
begin
  LeapYear := (AYear mod 4 = 0) and ((AYear mod 100 <> 0) or (AYear mod 400 = 0));
  case ADay.Kind of
    'M':
    begin
      Days := DaysOfDate(AYear, ADay.Month, 1);
      { 1970-01-01 was a Thursday }
      WeekDay := ((Days + 4) mod 7 + 7) mod 7;
      Inc(Days, (ADay.Day - WeekDay + 7) mod 7 + (ADay.Week - 1) * 7);
      { 5: the last one }
      if ADay.Month = 12 then
      begin
        if Days >= DaysOfDate(AYear + 1, 1, 1) then
          Dec(Days, 7);
      end
      else if Days >= DaysOfDate(AYear, ADay.Month + 1, 1) then
        Dec(Days, 7);
    end;
    'J':
    begin
      Days := DaysOfDate(AYear, 1, 1) + ADay.Day - 1;
      if LeapYear and (ADay.Day >= 60) then
        Inc(Days);
    end;
  else
    Days := DaysOfDate(AYear, 1, 1) + ADay.Day;
  end;
  Result := Days * SecondsPerDay + ADay.Time;
end;

function ZoneKindAt(const AZone: TZoneRules; AUtc: Int64): TZoneKind;
var
  Calendar: TCalendar;
  Low, High_, Middle, I: SizeInt;
  Year: LongInt;
  First, Last: Int64;
  Daylight: Boolean;
begin
  Result := Default(TZoneKind);
  if AZone.Own then
  begin
    tzset;
    Calendar := Default(TCalendar);
    if localtime_r(AUtc, Calendar) <> nil then
    begin
      Result.Offset := Calendar.Offset;
      Result.Daylight := Calendar.Daylight > 0;
      if Calendar.Name <> nil then
        Result.Name := Calendar.Name;
    end;
    Exit;
  end;
  if AZone.HasRule and ((Length(AZone.Times) = 0) or (AUtc >= AZone.Times[High(AZone.Times)])) then
  begin
    Result := AZone.RuleStandard;
    if AZone.RuleDaylight.Name = '' then
      Exit;
    Year := YearOf(AUtc + AZone.RuleStandard.Offset);
    First := ChangeInYear(AZone.First, Year) - AZone.RuleStandard.Offset;
    Last := ChangeInYear(AZone.Last, Year) - AZone.RuleDaylight.Offset;
    if First < Last then
      Daylight := (AUtc >= First) and (AUtc < Last)
    else
      Daylight := (AUtc >= First) or (AUtc < Last);
    if Daylight then
      Result := AZone.RuleDaylight;
    Exit;
  end;
  if (Length(AZone.Times) = 0) or (AUtc < AZone.Times[0]) then
  begin
    { before the first change: the first kind that is no daylight one }
    for I := 0 to High(AZone.Kinds) do
      if not AZone.Kinds[I].Daylight then
        Exit(AZone.Kinds[I]);
    Exit(AZone.Kinds[0]);
  end;
  Low := 0;
  High_ := High(AZone.Times);
  while Low < High_ do
  begin
    Middle := (Low + High_ + 1) div 2;
    if AZone.Times[Middle] <= AUtc then
      Low := Middle
    else
      High_ := Middle - 1;
  end;
  Result := AZone.Kinds[AZone.KindAt[Low]];
end;

function ZoneLocalToUtc(const AZone: TZoneRules; ALocal: Int64): Int64;
var
  Before, After: LongInt;
  FitsBefore, FitsAfter: Boolean;
begin
  Before := ZoneKindAt(AZone, ALocal - SecondsPerDay).Offset;
  After := ZoneKindAt(AZone, ALocal + SecondsPerDay).Offset;
  FitsBefore := ZoneKindAt(AZone, ALocal - Before).Offset = Before;
  FitsAfter := ZoneKindAt(AZone, ALocal - After).Offset = After;
  { twice: the clock went back, and what it shows after that is the standard time }
  if FitsAfter and (not FitsBefore or (After < Before)) then
    Result := ALocal - After
  else
    Result := ALocal - Before;
end;

procedure ZoneInYear(const AZone: TZoneRules; AYear: LongInt; out AStandard, ADaylight: TZoneKind; out AHasDaylight: Boolean);
var
  Day, Last: Int64;
  Kind, Swap: TZoneKind;
  HasStandard: Boolean;
begin
  AStandard := Default(TZoneKind);
  ADaylight := Default(TZoneKind);
  AHasDaylight := False;
  HasStandard := False;
  Last := DaysOfDate(AYear + 1, 1, 1) - 1;
  Day := DaysOfDate(AYear, 1, 1);
  while Day <= Last do
  begin
    { at noon }
    Kind := ZoneKindAt(AZone, Day * SecondsPerDay + SecondsPerDay div 2);
    if Kind.Daylight then
    begin
      ADaylight := Kind;
      AHasDaylight := True;
    end
    else
    begin
      AStandard := Kind;
      HasStandard := True;
    end;
    Inc(Day);
  end;
  if not HasStandard then
  begin
    { daylight saving all year: no change }
    AStandard := ADaylight;
    AHasDaylight := False;
  end
  else if AHasDaylight and (ADaylight.Offset < AStandard.Offset) then
  begin
    { Ireland's law has the winter as the exception; the clock is as everywhere }
    Swap := AStandard;
    AStandard := ADaylight;
    ADaylight := Swap;
  end;
end;

function ZoneIds: TArray<RawByteString>;
var
  Text, Line: RawByteString;
  Start, LineEnd, Tab: SizeInt;
  Count: Integer;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0] := 'UTC';
  if not ReadWhole(ZoneFolder + 'zone.tab', Text) and not ReadWhole(ZoneFolder + 'zone1970.tab', Text) then
    Exit;
  Count := 1;
  Start := 1;
  while Start <= Length(Text) do
  begin
    LineEnd := Start;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, Start, LineEnd - Start);
    Start := LineEnd + 1;
    if (Line = '') or (Line[1] = '#') then
      Continue;
    { country, place, id, a note }
    Tab := Pos(#9, Line);
    Delete(Line, 1, Tab);
    Tab := Pos(#9, Line);
    if Tab = 0 then
      Continue;
    Delete(Line, 1, Tab);
    Tab := Pos(#9, Line);
    if Tab > 0 then
      SetLength(Line, Tab - 1);
    if Count = Length(Result) then
      SetLength(Result, Count * 2 + 64);
    Result[Count] := Line;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

end.
