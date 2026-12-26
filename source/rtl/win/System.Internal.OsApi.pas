{
    The platform's addition to the run time library (not an FPC unit).

    The system's services the rtl package's own units need, in terms that are the same on every system.
 **********************************************************************}
unit System.Internal.OsApi;

{ rtl is the same source on every system (docs\design\rtl-layering.md): its units do not name the Windows API.
  What they need from the system - replacing a file in one step, a slim lock, the time zones, the user's display
  language - they ask of this unit, which each system's bottom package has (rtlwin here; another system's has a
  unit of the same name and interface). Only System's types and the shared ones (TSystemTime) are in the
  interface; strings are UTF-16, times are TSystemTime (the rtl converts them with SysUtils).
  What is Windows by what it is (the shell's verbs, delay-load hooks, the registry) is not here: rtlwinx. }

{$mode unleashed}

interface

uses
  System.Internal.SharedTypes;

{ ---- files ---- }

/// Moves ASource onto ATarget in one step, replacing ATarget if it is there. An existing target keeps what the
/// system keeps on a replace (its security, owner and streams on Windows). Both in one folder: no copy across volumes.
/// False with the system's error in AError when it could not be done.
function OsReplaceFile(const ASource, ATarget: UnicodeString; out AError: Cardinal): Boolean;
/// Moves (renames) ASource to ATarget, replacing ATarget; across volumes only with AAcrossVolumes (then a copy and a
/// delete). False with the system's error in AError.
function OsMoveFile(const ASource, ATarget: UnicodeString; AAcrossVolumes: Boolean; out AError: Cardinal): Boolean;
/// The error is another program holding the file for a moment (a virus scanner, an indexer): worth trying again.
function OsIsBusyError(AError: Cardinal): Boolean;
/// Writes what the system holds of the file APath to the disk. False when it cannot be opened.
function OsFlushFile(const APath: UnicodeString): Boolean;
/// Opens APath (made if it is not there) for appending: each write goes to the end of the file, also when another
/// process appends to it; others may read and append meanwhile. AEmpty: the file has nothing in it yet.
/// Write with FileWrite, close with FileClose. THandle(-1) when it cannot be opened.
function OsOpenAppend(const APath: UnicodeString; out AEmpty: Boolean): THandle;
/// Writes what the system holds of the open file to the disk.
function OsFlushHandle(AHandle: THandle): Boolean;
/// The two paths name one file on the disk, whatever they look like: a short (8.3) name, a hard link, a junction.
/// False when either cannot be opened.
function OsIsSameFile(const AFirst, ASecond: UnicodeString): Boolean;

{ ---- threads ---- }

/// A slim reader/writer lock: one pointer, zero is unlocked (a zeroed field is ready); not re-entrant.
procedure OsSlimLockShared(var ALock: Pointer);
procedure OsSlimUnlockShared(var ALock: Pointer);
function OsSlimTryLockShared(var ALock: Pointer): Boolean;
procedure OsSlimLockExclusive(var ALock: Pointer);
procedure OsSlimUnlockExclusive(var ALock: Pointer);
function OsSlimTryLockExclusive(var ALock: Pointer): Boolean;

type
  /// How a wait on a condition ended.
  TOsWaitEnd = (oweSignaled, oweTimeout, oweFailed);

/// A condition variable used with a TRTLCriticalSection: one pointer, made ready by OsConditionInit.
procedure OsConditionInit(var ACondition: Pointer);
/// Leaves ASection, waits for a wake (at most ATimeoutMs; $FFFFFFFF: no limit) and enters it again.
function OsConditionWait(var ACondition: Pointer; var ASection: TRTLCriticalSection; ATimeoutMs: Cardinal): TOsWaitEnd;
procedure OsConditionWake(var ACondition: Pointer);
procedure OsConditionWakeAll(var ACondition: Pointer);

{ ---- the process ---- }

/// Fills ABuffer with ACount bytes of the system's cryptographic random generator. 0, or the system's status.
function OsRandomBytes(ABuffer: Pointer; ACount: Cardinal): Integer;
/// A line for a debugger watching the process (nothing when none is).
procedure OsDebugOutput(const AText: UnicodeString);
/// The language the user reads the system in (the display language, not the regional formats), as a BCP 47 name:
/// 'ko-KR', 'en-US'. '' when the system does not say.
function OsDisplayLanguage: UnicodeString;
/// The typeface the system shows messages in. '' when the system does not say.
function OsMessageFontName: UnicodeString;
/// The version the executable or library APath carries (on Windows its version resource's file version).
/// False when it has none.
function OsFileVersion(const APath: UnicodeString; out AMajor, AMinor, ARelease, ABuild: Word): Boolean;

{ ---- the C library's number conversions (correctly rounded, unlike the RTL's 64-bit TextToFloat) ---- }

/// The number of the decimal text AText (C syntax, '.' as the point, whatever the C locale is). False when the
/// system's C library has no such conversion; the caller falls back to its own.
function OsTextToDouble(AText: PAnsiChar; out AValue: Double): Boolean;
/// AValue's ADigits significant digits, correctly rounded, into ADigits (ASize bytes, nul-terminated); ADecimal the
/// position of the point, ANegative its sign. False when the system's C library has no such conversion.
function OsDoubleDigits(AValue: Double; ADigitCount: Integer; ADigits: PAnsiChar; ASize: Integer;
  out ADecimal: Integer; out ANegative: Boolean): Boolean;

{ ---- time zones ---- }

/// The local zone's time of the UTC time AUtc, by the rules of that year. False when the system has no local zone
/// or cannot convert the date.
function OsUtcToLocal(const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
/// The UTC time of the local time ALocal, by the rules of that year.
function OsLocalToUtc(const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
/// The local zone's offset from UTC in minutes without daylight saving (UTC+9: 540). False when there is no zone.
function OsLocalStandardOffset(out AMinutes: Integer): Boolean;

type
  /// The names a zone has.
  TOsZoneName = (oznDisplay, oznStandard, oznDaylight);

/// The system knows the zone AId (on Windows a key of the registry's time zones: 'Korea Standard Time').
function OsZoneExists(const AId: UnicodeString): Boolean;
/// The local zone's id. '' when it cannot be read.
function OsLocalZoneId: UnicodeString;
/// The ids of the zones the system knows, in its order.
function OsZoneIds: TArray<UnicodeString>;
/// A name of the zone AId in the system's language. '' when it has none.
function OsZoneName(const AId: UnicodeString; AName: TOsZoneName): UnicodeString;
/// The zone's rules in AYear: its offset from UTC in minutes without daylight saving, and whether it changes to
/// daylight saving time that year. False when the zone or the year cannot be read.
function OsZoneYear(const AId: UnicodeString; AYear: Word; out AStandardMinutes: Integer;
  out AHasDaylight: Boolean): Boolean;
/// The zone AId's time of the UTC time AUtc, by the zone's rules of that year.
function OsZoneUtcToLocal(const AId: UnicodeString; const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
/// The UTC time of the zone AId's time ALocal, by the zone's rules of that year.
function OsZoneLocalToUtc(const AId: UnicodeString; const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;

implementation

uses
  Winapi.Windows;

{ ---- files ---- }

function OsReplaceFile(const ASource, ATarget: UnicodeString; out AError: Cardinal): Boolean;
begin
  AError := 0;
  { ReplaceFile keeps the target's explicit ACL, owner and alternate streams (MoveFileEx seats the new file with
    the folder's inherited ACL: a settings file in ProgramData lost the "Users: modify" it was given). It fails on
    a target that is not there and across volumes: then MoveFileEx }
  if (GetFileAttributesW(PWideChar(ATarget)) <> INVALID_FILE_ATTRIBUTES) and
    ReplaceFileW(PWideChar(ATarget), PWideChar(ASource), nil, REPLACEFILE_IGNORE_MERGE_ERRORS, nil, nil) then
    Exit(True);
  Result := MoveFileExW(PWideChar(ASource), PWideChar(ATarget),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
  if not Result then
    AError := GetLastError;
end;

function OsMoveFile(const ASource, ATarget: UnicodeString; AAcrossVolumes: Boolean; out AError: Cardinal): Boolean;
var
  Flags: Cardinal;
begin
  AError := 0;
  Flags := MOVEFILE_REPLACE_EXISTING;
  if AAcrossVolumes then
    Flags := Flags or MOVEFILE_COPY_ALLOWED;
  Result := MoveFileExW(PWideChar(ASource), PWideChar(ATarget), Flags);
  if not Result then
    AError := GetLastError;
end;

function OsIsBusyError(AError: Cardinal): Boolean;
begin
  Result := (AError = ERROR_ACCESS_DENIED) or (AError = ERROR_SHARING_VIOLATION) or (AError = ERROR_LOCK_VIOLATION);
end;

function OsFlushFile(const APath: UnicodeString): Boolean;
var
  Handle: THandle;
begin
  Handle := CreateFileW(PWideChar(APath), GENERIC_READ or GENERIC_WRITE, FILE_SHARE_READ, nil, OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit(False);
  Result := FlushFileBuffers(Handle);
  CloseHandle(Handle);
end;

function OsOpenAppend(const APath: UnicodeString; out AEmpty: Boolean): THandle;
var
  Size: Int64;
begin
  AEmpty := False;
  { write access only as "append": the system finds the end for each write, so lines of another process appending
    to the same file do not overlap (handles that hold their own position overwrite each other's) }
  Result := CreateFileW(PWideChar(APath), FILE_APPEND_DATA or FILE_READ_ATTRIBUTES or SYNCHRONIZE,
    FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Result = INVALID_HANDLE_VALUE then
    Exit(THandle(-1));
  Size := 0;
  AEmpty := GetFileSizeEx(Result, Size) and (Size = 0);
end;

function OsFlushHandle(AHandle: THandle): Boolean;
begin
  Result := FlushFileBuffers(AHandle);
end;

function OsIsSameFile(const AFirst, ASecond: UnicodeString): Boolean;

  { held open while the two are compared: a file's number may be given to another once it is gone }
  function OpenToLook(const APath: UnicodeString): THandle;
  begin
    Result := CreateFileW(PWideChar(APath), 0, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil,
      OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
  end;

var
  First, Second: TByHandleFileInformation;
begin
  Result := False;
  var FirstHandle := OpenToLook(AFirst);
  if FirstHandle = INVALID_HANDLE_VALUE then
    Exit;
  var SecondHandle := OpenToLook(ASecond);
  if SecondHandle <> INVALID_HANDLE_VALUE then
  begin
    Result := GetFileInformationByHandle(FirstHandle, @First) and GetFileInformationByHandle(SecondHandle, @Second) and
      (First.dwVolumeSerialNumber = Second.dwVolumeSerialNumber) and
      (First.nFileIndexHigh = Second.nFileIndexHigh) and (First.nFileIndexLow = Second.nFileIndexLow);
    CloseHandle(SecondHandle);
  end;
  CloseHandle(FirstHandle);
end;

{ ---- threads ---- }

procedure AcquireSRWLockShared(var ALock: Pointer); stdcall; external 'kernel32.dll';
procedure ReleaseSRWLockShared(var ALock: Pointer); stdcall; external 'kernel32.dll';
function TryAcquireSRWLockShared(var ALock: Pointer): ByteBool; stdcall; external 'kernel32.dll';
procedure AcquireSRWLockExclusive(var ALock: Pointer); stdcall; external 'kernel32.dll';
procedure ReleaseSRWLockExclusive(var ALock: Pointer); stdcall; external 'kernel32.dll';
function TryAcquireSRWLockExclusive(var ALock: Pointer): ByteBool; stdcall; external 'kernel32.dll';
procedure InitializeConditionVariable(var ACondition: Pointer); stdcall; external 'kernel32.dll';
function SleepConditionVariableCS(var ACondition: Pointer; var ASection: TRTLCriticalSection;
  AMilliseconds: Cardinal): LongBool; stdcall; external 'kernel32.dll';
procedure WakeConditionVariable(var ACondition: Pointer); stdcall; external 'kernel32.dll';
procedure WakeAllConditionVariable(var ACondition: Pointer); stdcall; external 'kernel32.dll';

procedure OsSlimLockShared(var ALock: Pointer);
begin
  AcquireSRWLockShared(ALock);
end;

procedure OsSlimUnlockShared(var ALock: Pointer);
begin
  ReleaseSRWLockShared(ALock);
end;

function OsSlimTryLockShared(var ALock: Pointer): Boolean;
begin
  Result := TryAcquireSRWLockShared(ALock);
end;

procedure OsSlimLockExclusive(var ALock: Pointer);
begin
  AcquireSRWLockExclusive(ALock);
end;

procedure OsSlimUnlockExclusive(var ALock: Pointer);
begin
  ReleaseSRWLockExclusive(ALock);
end;

function OsSlimTryLockExclusive(var ALock: Pointer): Boolean;
begin
  Result := TryAcquireSRWLockExclusive(ALock);
end;

procedure OsConditionInit(var ACondition: Pointer);
begin
  InitializeConditionVariable(ACondition);
end;

function OsConditionWait(var ACondition: Pointer; var ASection: TRTLCriticalSection; ATimeoutMs: Cardinal): TOsWaitEnd;
begin
  if SleepConditionVariableCS(ACondition, ASection, ATimeoutMs) then
    Result := oweSignaled
  else if GetLastError = ERROR_TIMEOUT then
    Result := oweTimeout
  else
    Result := oweFailed;
end;

procedure OsConditionWake(var ACondition: Pointer);
begin
  WakeConditionVariable(ACondition);
end;

procedure OsConditionWakeAll(var ACondition: Pointer);
begin
  WakeAllConditionVariable(ACondition);
end;

{ ---- the process ---- }

function BCryptGenRandom(hAlgorithm: THandle; pbBuffer: PByte; cbBuffer, dwFlags: Cardinal): Integer; stdcall;
  external 'bcrypt.dll';

function OsRandomBytes(ABuffer: Pointer; ACount: Cardinal): Integer;
const
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;
begin
  if ACount = 0 then
    Exit(0);
  Result := BCryptGenRandom(0, ABuffer, ACount, BCRYPT_USE_SYSTEM_PREFERRED_RNG);
end;

procedure OsDebugOutput(const AText: UnicodeString);
begin
  OutputDebugStringW(PWideChar(AText));
end;

function OsDisplayLanguage: UnicodeString;
var
  Name: array[0..LOCALE_NAME_MAX_LENGTH] of WideChar;
  Count: Integer;
begin
  Count := LCIDToLocaleName(GetUserDefaultUILanguage, @Name[0], Length(Name), 0);
  if Count <= 1 then
    Exit('');
  SetString(Result, PWideChar(@Name[0]), Count - 1);
end;

function OsMessageFontName: UnicodeString;
var
  Metrics: NONCLIENTMETRICSW;
begin
  Result := '';
  FillChar(Metrics, SizeOf(Metrics), 0);
  Metrics.cbSize := SizeOf(Metrics);
  if SystemParametersInfoW(SPI_GETNONCLIENTMETRICS, SizeOf(Metrics), @Metrics, 0) then
    Result := PWideChar(@Metrics.lfMessageFont.lfFaceName[0]);
end;

function OsFileVersion(const APath: UnicodeString; out AMajor, AMinor, ARelease, ABuild: Word): Boolean;
var
  Dummy, Size: Cardinal;
  Data: array of Byte;
  Info: PVSFixedFileInfo;
  Len: Cardinal;
begin
  AMajor := 0;
  AMinor := 0;
  ARelease := 0;
  ABuild := 0;
  Dummy := 0;
  Size := GetFileVersionInfoSizeW(PWideChar(APath), @Dummy);
  if Size = 0 then
    Exit(False);
  SetLength(Data, Size);
  if not GetFileVersionInfoW(PWideChar(APath), 0, Size, @Data[0]) then
    Exit(False);
  { the length before Info is read: a damaged or stripped resource can give True with less than the record }
  Info := nil;
  Len := 0;
  Result := VerQueryValueW(@Data[0], '\', Pointer(Info), Len) and (Info <> nil) and
    (Len >= SizeOf(TVSFixedFileInfo));
  if Result then
  begin
    AMajor := Info^.dwFileVersionMS shr 16;
    AMinor := Info^.dwFileVersionMS and $FFFF;
    ARelease := Info^.dwFileVersionLS shr 16;
    ABuild := Info^.dwFileVersionLS and $FFFF;
  end;
end;

{ ---- the C library's number conversions ---- }

type
  TStrToDL = function(AText: PAnsiChar; AEnd: PPAnsiChar; ALocale: Pointer): Double; cdecl;
  TCreateLocale = function(ACategory: Integer; ALocale: PAnsiChar): Pointer; cdecl;
  TEcvtS = function(ABuffer: PAnsiChar; ASize: NativeUInt; AValue: Double; ACount: Integer;
    var ADecimal: Integer; var ASign: Integer): Integer; cdecl;

var
  { 0 not looked for yet, 1 there, 2 not there. Threads arriving together look up the same values (one locale may
    be left over); the state is written last }
  GStrToDState: Integer = 0;
  GStrToDL: TStrToDL = nil;
  GCLocale: Pointer = nil;
  GEcvtSState: Integer = 0;
  GEcvtS: TEcvtS = nil;

function OsTextToDouble(AText: PAnsiChar; out AValue: Double): Boolean;
var
  Module: HMODULE;
  State: Integer;
  StrToDL: TStrToDL;
  CreateLocale: TCreateLocale;
begin
  if GStrToDState = 0 then
  begin
    { UCRT's strtod rounds correctly; it is there from Windows 10. strtod follows the current C locale, whose point
      is ',' once some DLL calls setlocale(LC_ALL, ""): _strtod_l with a "C" locale made for it }
    State := 2;
    Module := LoadLibraryW('ucrtbase.dll');
    if Module <> 0 then
    begin
      StrToDL := TStrToDL(GetProcAddress(Module, '_strtod_l'));
      CreateLocale := TCreateLocale(GetProcAddress(Module, '_create_locale'));
      if Assigned(StrToDL) and Assigned(CreateLocale) then
      begin
        GCLocale := CreateLocale(0 { LC_ALL }, 'C');
        if GCLocale <> nil then
        begin
          GStrToDL := StrToDL;
          State := 1;
        end;
      end;
    end;
    GStrToDState := State;
  end;
  Result := GStrToDState = 1;
  if Result then
    AValue := GStrToDL(AText, nil, GCLocale)
  else
    AValue := 0;
end;

function OsDoubleDigits(AValue: Double; ADigitCount: Integer; ADigits: PAnsiChar; ASize: Integer;
  out ADecimal: Integer; out ANegative: Boolean): Boolean;
var
  Module: HMODULE;
  Sign: Integer;
begin
  ADecimal := 0;
  ANegative := False;
  if GEcvtSState = 0 then
  begin
    Module := LoadLibraryW('ucrtbase.dll');
    if Module <> 0 then
      GEcvtS := TEcvtS(GetProcAddress(Module, '_ecvt_s'));
    if Assigned(GEcvtS) then
      GEcvtSState := 1
    else
      GEcvtSState := 2;
  end;
  if GEcvtSState <> 1 then
    Exit(False);
  Sign := 0;
  Result := GEcvtS(ADigits, NativeUInt(ASize), AValue, ADigitCount, ADecimal, Sign) = 0;
  ANegative := Sign <> 0;
end;

{ ---- time zones ---- }

function CurrentZone(out AZone: TDynamicTimeZoneInformation): Boolean;
begin
  FillChar(AZone, SizeOf(AZone), 0);
  Result := GetDynamicTimeZoneInformation(AZone) <> TIME_ZONE_ID_INVALID;
end;

function OsUtcToLocal(const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
var
  Zone: TDynamicTimeZoneInformation;
begin
  Result := CurrentZone(Zone) and SystemTimeToTzSpecificLocalTimeEx(@Zone, AUtc, ALocal);
end;

function OsLocalToUtc(const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
var
  Zone: TDynamicTimeZoneInformation;
begin
  Result := CurrentZone(Zone) and TzSpecificLocalTimeToSystemTimeEx(@Zone, ALocal, AUtc);
end;

function OsLocalStandardOffset(out AMinutes: Integer): Boolean;
var
  Zone: TDynamicTimeZoneInformation;
begin
  Result := CurrentZone(Zone);
  if Result then
    AMinutes := -Zone.Bias
  else
    AMinutes := 0;
end;

const
  ZONES_KEY = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Time Zones\';

function OsZoneExists(const AId: UnicodeString): Boolean;
var
  Key: HKEY;
begin
  if AId = '' then
    Exit(False);
  Result := RegOpenKeyExW(HKEY_LOCAL_MACHINE, PWideChar(ZONES_KEY + AId), 0, KEY_READ, Key) = ERROR_SUCCESS;
  if Result then
    RegCloseKey(Key);
end;

function OsLocalZoneId: UnicodeString;
var
  Zone: TDynamicTimeZoneInformation;
begin
  { the key's name (GetTimeZoneInformation gives only the display name): the local zone goes the way of the others }
  if CurrentZone(Zone) then
    Result := PWideChar(@Zone.TimeZoneKeyName[0])
  else
    Result := '';
end;

function OsZoneIds: TArray<UnicodeString>;
var
  Zone: TDynamicTimeZoneInformation;
  ZoneIndex: Cardinal;
begin
  Result := nil;
  ZoneIndex := 0;
  { the keys under ZONES_KEY one by one, to ERROR_NO_MORE_ITEMS }
  while EnumDynamicTimeZoneInformation(ZoneIndex, Zone) = ERROR_SUCCESS do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := PWideChar(@Zone.TimeZoneKeyName[0]);
    Inc(ZoneIndex);
  end;
end;

function OsZoneName(const AId: UnicodeString; AName: TOsZoneName): UnicodeString;
const
  VALUE_NAMES: array[TOsZoneName] of UnicodeString = ('Display', 'Std', 'Dlt');
var
  KeyName: UnicodeString;
  Size: Cardinal;
begin
  Result := '';
  KeyName := ZONES_KEY + AId;
  Size := 0;
  if RegGetValueW(HKEY_LOCAL_MACHINE, PWideChar(KeyName), PWideChar(VALUE_NAMES[AName]), RRF_RT_REG_SZ, nil, nil,
    @Size) <> ERROR_SUCCESS then
    Exit;
  if Size <= SizeOf(WideChar) then
    Exit;
  SetLength(Result, Size div SizeOf(WideChar));
  if RegGetValueW(HKEY_LOCAL_MACHINE, PWideChar(KeyName), PWideChar(VALUE_NAMES[AName]), RRF_RT_REG_SZ, nil,
    PWideChar(Result), @Size) <> ERROR_SUCCESS then
    Exit('');
  SetLength(Result, Length(PWideChar(Result)));
end;

{ the zone's rules in AYear. With only TimeZoneKeyName filled in, Windows finds the dynamic DST (the rules of past
  years) too: why the rules are not read here }
function ZoneYear(const AId: UnicodeString; AYear: Word; out AInfo: TTimeZoneInformation): Boolean;
var
  Zone: TDynamicTimeZoneInformation;
  I: Integer;
begin
  FillChar(Zone, SizeOf(Zone), 0);
  for I := 1 to Length(AId) do
  begin
    if I > High(Zone.TimeZoneKeyName) then
      Break;
    Zone.TimeZoneKeyName[I - 1] := AId[I];
  end;
  FillChar(AInfo, SizeOf(AInfo), 0);
  Result := GetTimeZoneInformationForYear(AYear, @Zone, AInfo);
end;

function OsZoneYear(const AId: UnicodeString; AYear: Word; out AStandardMinutes: Integer;
  out AHasDaylight: Boolean): Boolean;
var
  Info: TTimeZoneInformation;
begin
  Result := ZoneYear(AId, AYear, Info);
  { StandardDate.wMonth 0: no change that year }
  AStandardMinutes := -(Info.Bias + Info.StandardBias);
  AHasDaylight := Result and (Info.StandardDate.wMonth <> 0);
end;

function OsZoneUtcToLocal(const AId: UnicodeString; const AUtc: TSystemTime; out ALocal: TSystemTime): Boolean;
var
  Info: TTimeZoneInformation;
begin
  Result := ZoneYear(AId, AUtc.wYear, Info) and SystemTimeToTzSpecificLocalTime(@Info, AUtc, ALocal);
end;

function OsZoneLocalToUtc(const AId: UnicodeString; const ALocal: TSystemTime; out AUtc: TSystemTime): Boolean;
var
  Info: TTimeZoneInformation;
begin
  Result := ZoneYear(AId, ALocal.wYear, Info) and TzSpecificLocalTimeToSystemTime(@Info, ALocal, AUtc);
end;

end.
