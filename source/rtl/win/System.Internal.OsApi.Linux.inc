{ System.Internal.OsApi on Linux. An error is errno; a file's name is UTF-8. Only the C library and the units below
  SysUtils. }

uses
  BaseUnix, Unix, UnixType, Linux, System.Internal.LinuxFiles, System.Internal.LinuxZones;

const
  NoHandle = THandle(-1);

function FileName(const APath: UnicodeString): RawByteString;
begin
  Result := UTF8Encode(APath);
end;

{ ---- files ---- }

procedure FlushFolderOf(const APath: RawByteString);
var
  Folder: RawByteString;
  Handle: cint;
  I: SizeInt;
begin
  I := Length(APath);
  while (I > 0) and (APath[I] <> '/') do
    Dec(I);
  if I = 0 then
    Folder := '.'
  else
    Folder := Copy(APath, 1, I);
  Handle := fpOpen(PAnsiChar(Folder), O_RDONLY or O_CLOEXEC);
  if Handle <> -1 then
  begin
    fpfsync(Handle);
    fpClose(Handle);
  end;
end;

function OsReplaceFile(const ASource, ATarget: UnicodeString; out AError: Cardinal): Boolean;
var
  Source, Target: RawByteString;
  Info, SourceInfo: Stat;
begin
  AError := 0;
  Source := FileName(ASource);
  Target := FileName(ATarget);
  { the new file gets the permissions and the owner the old one has. Another's file: only root can give one away, then
    the permissions are what can be kept }
  if (fpstat(PAnsiChar(Target), Info) = 0) and fpS_ISREG(Info.st_mode) and
    (fpstat(PAnsiChar(Source), SourceInfo) = 0) then
  begin
    if (Info.st_uid <> SourceInfo.st_uid) or (Info.st_gid <> SourceInfo.st_gid) then
      fpChown(PAnsiChar(Source), Info.st_uid, Info.st_gid);
    if fpChmod(PAnsiChar(Source), Info.st_mode and &777) <> 0 then
    begin
      AError := Cardinal(fpgeterrno);
      Exit(False);
    end;
  end;
  Result := fpRename(PAnsiChar(Source), PAnsiChar(Target)) = 0;
  if Result then
    FlushFolderOf(Target)
  else
    AError := Cardinal(fpgeterrno);
end;

function OsMoveFile(const ASource, ATarget: UnicodeString; AAcrossVolumes: Boolean; out AError: Cardinal): Boolean;
var
  Source, Target: RawByteString;
  Error: Integer;
begin
  AError := 0;
  Source := FileName(ASource);
  Target := FileName(ATarget);
  Result := fpRename(PAnsiChar(Source), PAnsiChar(Target)) = 0;
  if Result then
    Exit;
  AError := Cardinal(fpgeterrno);
  if not AAcrossVolumes or (AError <> ESysEXDEV) then
    Exit;
  Result := LinuxCopyFile(Source, Target, True, Error);
  if Result and (fpUnlink(PAnsiChar(Source)) <> 0) then
  begin
    Error := fpgeterrno;
    fpUnlink(PAnsiChar(Target));
    Result := False;
  end;
  AError := Cardinal(Error);
end;

function OsIsBusyError(AError: Cardinal): Boolean;
begin
  { a lock, a mounted folder, a program that is running }
  Result := (AError = ESysEAGAIN) or (AError = ESysEBUSY) or (AError = ESysETXTBSY);
end;

function OpenToRead(const APath: UnicodeString): cint;
begin
  repeat
    Result := fpOpen(PAnsiChar(FileName(APath)), O_RDONLY or O_CLOEXEC);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

function OsFlushFile(const APath: UnicodeString): Boolean;
var
  Handle: cint;
begin
  Handle := OpenToRead(APath);
  if Handle = -1 then
    Exit(False);
  Result := fpfsync(Handle) = 0;
  fpClose(Handle);
end;

function OsOpenAppend(const APath: UnicodeString; out AEmpty: Boolean): THandle;
var
  Handle: cint;
  Info: Stat;
begin
  AEmpty := False;
  repeat
    Handle := fpOpen(PAnsiChar(FileName(APath)), O_WRONLY or O_CREAT or O_APPEND or O_CLOEXEC, &666);
  until (Handle <> -1) or (fpgeterrno <> ESysEINTR);
  if Handle = -1 then
    Exit(NoHandle);
  AEmpty := (fpFStat(Handle, Info) = 0) and (Info.st_size = 0);
  Result := Handle;
end;

function OsFlushHandle(AHandle: THandle): Boolean;
begin
  Result := fpfsync(AHandle) = 0;
end;

function OsIsSameFile(const AFirst, ASecond: UnicodeString): Boolean;
var
  First, Second: Stat;
begin
  Result := (fpstat(PAnsiChar(FileName(AFirst)), First) = 0) and (fpstat(PAnsiChar(FileName(ASecond)), Second) = 0) and
    (First.st_dev = Second.st_dev) and (First.st_ino = Second.st_ino);
end;

function OsIsLink(const APath: UnicodeString): Boolean;
var
  Info: Stat;
begin
  Result := (fplstat(PAnsiChar(FileName(APath)), Info) = 0) and fpS_ISLNK(Info.st_mode);
end;

function OsOpenShared(const APath: UnicodeString; out AError: Cardinal): THandle;
var
  Handle, Error: cint;
  Info: Stat;
begin
  AError := 0;
  Handle := OpenToRead(APath);
  if Handle = -1 then
  begin
    AError := Cardinal(fpgeterrno);
    Exit(NoHandle);
  end;
  Error := 0;
  if fpFStat(Handle, Info) <> 0 then
    Error := fpgeterrno
  else if fpS_ISDIR(Info.st_mode) then
    Error := ESysEISDIR
  { advisory, as SysUtils' share modes are here: it keeps out those that ask. A file system without locks has none }
  else if (fpFlock(Handle, LOCK_SH or LOCK_NB) <> 0) and (fpgeterrno = ESysEAGAIN) then
    Error := ESysEAGAIN;
  if Error <> 0 then
  begin
    fpClose(Handle);
    AError := Cardinal(Error);
    Exit(NoHandle);
  end;
  Result := Handle;
end;

function OsReadAt(AHandle: THandle; APosition: Int64; ABuffer: Pointer; ACount: Cardinal): Integer;
begin
  repeat
    Result := fpPRead(AHandle, ABuffer, ACount, APosition);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

{ ---- threads ---- }

{ The lock's pointer is two numbers: State (the lowest 31 bits) says how many read, or that one writes, and that some
  sleep on it; Writers how many wait to write: readers let them go first. }

const
  LockWriter = $40000000;
  LockSleepers = $20000000;
  LockReaders = $1FFFFFFF;
  FutexPrivate = 128;

type
  TSlimLock = record
    State, Writers: LongInt;
  end;
  PSlimLock = ^TSlimLock;

procedure FutexWait(var AWord: LongInt; AValue: LongInt);
begin
  futex(@AWord, FUTEX_WAIT or FutexPrivate, AValue, nil, nil, 0);
end;

procedure FutexWake(var AWord: LongInt; ACount: LongInt);
begin
  futex(@AWord, FUTEX_WAKE or FutexPrivate, ACount, nil, nil, 0);
end;

{ says that somebody sleeps and sleeps until State is another }
procedure SleepOn(var ALock: TSlimLock; AState: LongInt);
begin
  if ((AState and LockSleepers) <> 0) or
    (InterlockedCompareExchange(ALock.State, AState or LockSleepers, AState) = AState) then
    FutexWait(ALock.State, AState or LockSleepers);
end;

function TryShare(var ALock: TSlimLock; out AState: LongInt): Boolean;
begin
  while True do
  begin
    AState := volatile(ALock.State);
    if ((AState and LockWriter) <> 0) or (volatile(ALock.Writers) <> 0) then
      Exit(False);
    if InterlockedCompareExchange(ALock.State, AState + 1, AState) = AState then
      Exit(True);
  end;
end;

function TryTake(var ALock: TSlimLock; out AState: LongInt): Boolean;
begin
  while True do
  begin
    AState := volatile(ALock.State);
    if (AState and not LockSleepers) <> 0 then
      Exit(False);
    if InterlockedCompareExchange(ALock.State, AState or LockWriter, AState) = AState then
      Exit(True);
  end;
end;

procedure OsSlimLockShared(var ALock: Pointer);
var
  State: LongInt;
begin
  while not TryShare(PSlimLock(@ALock)^, State) do
    SleepOn(PSlimLock(@ALock)^, State);
end;

procedure OsSlimUnlockShared(var ALock: Pointer);
var
  Lock: PSlimLock;
begin
  Lock := PSlimLock(@ALock);
  { the last reader wakes those that sleep }
  if (InterlockedDecrement(Lock^.State) = LockSleepers) and
    (InterlockedCompareExchange(Lock^.State, 0, LockSleepers) = LockSleepers) then
    FutexWake(Lock^.State, High(LongInt));
end;

function OsSlimTryLockShared(var ALock: Pointer): Boolean;
var
  State: LongInt;
begin
  Result := TryShare(PSlimLock(@ALock)^, State);
end;

procedure OsSlimLockExclusive(var ALock: Pointer);
var
  Lock: PSlimLock;
  State: LongInt;
begin
  Lock := PSlimLock(@ALock);
  if TryTake(Lock^, State) then
    Exit;
  InterlockedIncrement(Lock^.Writers);
  while not TryTake(Lock^, State) do
    SleepOn(Lock^, State);
  InterlockedDecrement(Lock^.Writers);
end;

procedure OsSlimUnlockExclusive(var ALock: Pointer);
var
  Lock: PSlimLock;
begin
  Lock := PSlimLock(@ALock);
  if (InterlockedExchange(Lock^.State, 0) and LockSleepers) <> 0 then
    FutexWake(Lock^.State, High(LongInt));
end;

function OsSlimTryLockExclusive(var ALock: Pointer): Boolean;
var
  State: LongInt;
begin
  Result := TryTake(PSlimLock(@ALock)^, State);
end;

{ The condition is a number every wake changes: a wake between leaving the section and sleeping is not lost. A wait may
  also end without one, as Windows' may. }

procedure OsConditionInit(var ACondition: Pointer);
begin
  ACondition := nil;
end;

function OsConditionWait(var ACondition: Pointer; var ASection: TRTLCriticalSection; ATimeoutMs: Cardinal): TOsWaitEnd;
var
  Wakes: PLongInt;
  Seen: LongInt;
  Limit: TTimeSpec;
  LimitAt: PTimeSpec;
  Status: cint;
begin
  Wakes := PLongInt(@ACondition);
  Seen := volatile(Wakes^);
  LimitAt := nil;
  if ATimeoutMs <> Cardinal($FFFFFFFF) then
  begin
    Limit.tv_sec := ATimeoutMs div 1000;
    Limit.tv_nsec := (ATimeoutMs mod 1000) * 1000000;
    LimitAt := @Limit;
  end;
  LeaveCriticalSection(ASection);
  Status := futex(Wakes, FUTEX_WAIT or FutexPrivate, Seen, LimitAt, nil, 0);
  if Status <> 0 then
    Status := fpgeterrno;
  EnterCriticalSection(ASection);
  case Status of
    0, ESysEAGAIN, ESysEINTR:
      Result := oweSignaled;
    ESysETIMEDOUT:
      Result := oweTimeout;
  else
    Result := oweFailed;
  end;
end;

procedure OsConditionWake(var ACondition: Pointer);
begin
  InterlockedIncrement(PLongInt(@ACondition)^);
  FutexWake(PLongInt(@ACondition)^, 1);
end;

procedure OsConditionWakeAll(var ACondition: Pointer);
begin
  InterlockedIncrement(PLongInt(@ACondition)^);
  FutexWake(PLongInt(@ACondition)^, High(LongInt));
end;

{ ---- the process ---- }

function getrandom(ABuffer: Pointer; ACount: TSize; AFlags: cuint): TSsize; cdecl; external 'c' name 'getrandom';
function CErrno: pcint; cdecl; external 'c' name '__errno_location';

function OsRandomBytes(ABuffer: Pointer; ACount: Cardinal): Integer;
var
  Got: TSsize;
begin
  while ACount > 0 do
  begin
    Got := getrandom(ABuffer, ACount, 0);
    if Got > 0 then
    begin
      Inc(PByte(ABuffer), Got);
      Dec(ACount, Got);
    end
    else if CErrno^ <> ESysEINTR then
      Exit(CErrno^);
  end;
  Result := 0;
end;

procedure OsDebugOutput(const AText: UnicodeString);
const
  Traced: RawByteString = #10'TracerPid:'#9;
var
  Status: array[0..2047] of AnsiChar;
  Handle: cint;
  Count: TSsize;
  At: SizeInt;
  Text: RawByteString;
begin
  { no debugger watches: nobody reads it }
  Handle := fpOpen('/proc/self/status', O_RDONLY or O_CLOEXEC);
  if Handle = -1 then
    Exit;
  Count := fpRead(Handle, @Status[0], SizeOf(Status));
  fpClose(Handle);
  if Count <= 0 then
    Exit;
  SetString(Text, PAnsiChar(@Status[0]), Count);
  At := Pos(Traced, Text);
  if (At = 0) or (At + Length(Traced) > Length(Text)) or (Text[At + Length(Traced)] = '0') then
    Exit;
  Text := UTF8Encode(AText) + #10;
  fpWrite(StdErrorHandle, PAnsiChar(Text), Length(Text));
end;

function OsDisplayLanguage: UnicodeString;
const
  Names: array[0..2] of PAnsiChar = ('LC_ALL', 'LC_MESSAGES', 'LANG');
var
  Value: RawByteString;
  I, J: Integer;
begin
  Value := '';
  for I := 0 to High(Names) do
  begin
    Value := LinuxGetEnv(Names[I]);
    if Value <> '' then
      Break;
  end;
  { ko_KR.UTF-8, sr_RS@latin }
  for J := 1 to Length(Value) do
    if Value[J] in ['.', '@'] then
    begin
      SetLength(Value, J - 1);
      Break;
    end;
  if (Value = 'C') or (Value = 'POSIX') then
    Exit('');
  for J := 1 to Length(Value) do
    if Value[J] = '_' then
      Value[J] := '-';
  Result := UTF8ToString(Value);
end;

function OsMessageFontName: UnicodeString;
begin
  { a desktop's matter, not the system's }
  Result := '';
end;

function OsComputerName: UnicodeString;
var
  Names: UtsName;
  Dot: SizeInt;
begin
  if fpUname(Names) <> 0 then
    Exit('');
  Result := UTF8Decode(PAnsiChar(@Names.nodename[0]));
  Dot := Pos('.', Result);
  if Dot > 0 then
    SetLength(Result, Dot - 1);
end;

function OsFileVersion(const APath: UnicodeString; out AMajor, AMinor, ARelease, ABuild: Word): Boolean;
begin
  AMajor := 0;
  AMinor := 0;
  ARelease := 0;
  ABuild := 0;
  { an ELF file has none }
  Result := False;
end;

{ ---- time zones ---- }

function ToSeconds(const ATime: TSystemTime; out ASeconds: Int64): Boolean;
begin
  Result := (ATime.Year >= 1601) and (ATime.Month >= 1) and (ATime.Month <= 12) and (ATime.Day >= 1) and
    (ATime.Day <= 31) and (ATime.Hour < 24) and (ATime.Minute < 60) and (ATime.Second < 60);
  ASeconds := 0;
  if Result then
    ASeconds := DaysOfDate(ATime.Year, ATime.Month, ATime.Day) * 86400 + ATime.Hour * 3600 + ATime.Minute * 60 +
      ATime.Second;
end;

procedure FromSeconds(ASeconds: Int64; AMilliSecond: Word; out ATime: TSystemTime);
var
  Days, Rest: Int64;
  Year, Month, Day: LongInt;
begin
  Days := ASeconds div 86400;
  Rest := ASeconds mod 86400;
  if Rest < 0 then
  begin
    Dec(Days);
    Inc(Rest, 86400);
  end;
  DateOfDays(Days, Year, Month, Day);
  ATime := Default(TSystemTime);
  ATime.Year := Year;
  ATime.Month := Month;
  ATime.Day := Day;
  ATime.DayOfWeek := ((Days + 4) mod 7 + 7) mod 7;
  ATime.Hour := Rest div 3600;
  ATime.Minute := Rest mod 3600 div 60;
  ATime.Second := Rest mod 60;
  ATime.MilliSecond := AMilliSecond;
end;

function ZoneToLocal(const AZone: TZoneRules; const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
var
  Seconds: Int64;
begin
  ALocal := Default(TSystemTime);
  Result := ToSeconds(AUtc, Seconds);
  if Result then
    FromSeconds(Seconds + ZoneKindAt(AZone, Seconds).Offset, AUtc.MilliSecond, ALocal);
end;

function ZoneToUtc(const AZone: TZoneRules; const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
var
  Seconds: Int64;
begin
  AUtc := Default(TSystemTime);
  Result := ToSeconds(ALocal, Seconds);
  if Result then
    FromSeconds(ZoneLocalToUtc(AZone, Seconds), ALocal.MilliSecond, AUtc);
end;

function OsUtcToLocal(const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
begin
  Result := ZoneToLocal(OwnZone, AUtc, ALocal);
end;

function OsLocalToUtc(const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
begin
  Result := ZoneToUtc(OwnZone, ALocal, AUtc);
end;

function ThisYear: LongInt;
var
  Month, Day: LongInt;
begin
  DateOfDays(fpTime div 86400, Result, Month, Day);
end;

function OsLocalStandardOffset(out AMinutes: Integer): Boolean;
var
  Standard, Daylight: TZoneKind;
  HasDaylight: Boolean;
begin
  ZoneInYear(OwnZone, ThisYear, Standard, Daylight, HasDaylight);
  AMinutes := Standard.Offset div 60;
  Result := True;
end;

function OsZoneExists(const AId: UnicodeString): Boolean;
var
  Zone: TZoneRules;
begin
  Result := ReadZone(UTF8Encode(AId), Zone);
end;

function OsLocalZoneId: UnicodeString;
begin
  Result := UTF8ToString(OwnZoneId);
end;

function OsZoneIds: TArray<UnicodeString>;
var
  Ids: TArray<RawByteString>;
  I: Integer;
begin
  Ids := ZoneIds;
  Result := nil;
  SetLength(Result, Length(Ids));
  for I := 0 to High(Ids) do
    Result[I] := UTF8ToString(Ids[I]);
end;

function OsZoneName(const AId: UnicodeString; AName: TOsZoneName): UnicodeString;
var
  Zone: TZoneRules;
  Standard, Daylight: TZoneKind;
  HasDaylight: Boolean;
begin
  Result := '';
  if not ReadZone(UTF8Encode(AId), Zone) then
    Exit;
  { the zone's files have only the short names (KST) }
  if AName = oznDisplay then
    Exit(AId);
  ZoneInYear(Zone, ThisYear, Standard, Daylight, HasDaylight);
  if AName = oznStandard then
    Result := UTF8ToString(Standard.Name)
  else if HasDaylight then
    Result := UTF8ToString(Daylight.Name);
end;

function OsZoneYear(const AId: UnicodeString; AYear: Word; out AStandardMinutes: Integer;
  out AHasDaylight: Boolean): Boolean;
var
  Zone: TZoneRules;
  Standard, Daylight: TZoneKind;
begin
  AStandardMinutes := 0;
  AHasDaylight := False;
  Result := ReadZone(UTF8Encode(AId), Zone);
  if not Result then
    Exit;
  ZoneInYear(Zone, AYear, Standard, Daylight, AHasDaylight);
  AStandardMinutes := Standard.Offset div 60;
end;

function OsZoneUtcToLocal(const AId: UnicodeString; const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
var
  Zone: TZoneRules;
begin
  Result := ReadZone(UTF8Encode(AId), Zone) and ZoneToLocal(Zone, AUtc, ALocal);
end;

function OsZoneLocalToUtc(const AId: UnicodeString; const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
var
  Zone: TZoneRules;
begin
  Result := ReadZone(UTF8Encode(AId), Zone) and ZoneToUtc(Zone, ALocal, AUtc);
end;
