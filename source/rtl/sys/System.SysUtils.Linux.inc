{
    The Linux part of System.SysUtils (System.SysUtils.pas has Windows' own), adapted from the Free Pascal run time
    library's rtl/unix/sysutils.pp:

    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Florian Klaempfl
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

{ UUID generation: the kernel's random bytes as a version 4 UUID. }

function SysCreateGUID(out Guid: TGUID): Integer;
var
  Handle: cint;
  Count, Got: TSSize;
begin
  Guid := Default(TGUID);
  Handle := fpOpen('/dev/urandom', O_RdOnly);
  if Handle < 0 then
    RaiseLastOSError;
  try
    Got := 0;
    while Got < SizeOf(Guid) do
    begin
      Count := fpRead(Handle, PByte(@Guid)[Got], SizeOf(Guid) - Got);
      if (Count = 0) or ((Count < 0) and (fpgeterrno <> ESysEINTR)) then
        RaiseLastOSError;
      if Count > 0 then
        Inc(Got, Count);
    end;
  finally
    fpClose(Handle);
  end;
  Guid.clock_seq_hi_and_reserved := (Guid.clock_seq_hi_and_reserved and $3F) or $80;
  Guid.time_hi_and_version := (Guid.time_hi_and_version and $0FFF) or $4000;
  Result := 0;
end;


{ Linux has no UNC names: the full name, as Delphi's on POSIX }

function ExpandUNCFileName (const filename:rawbytestring) : rawbytestring;
begin
  Result := ExpandFileName(filename);
end;

function ExpandUNCFileName (const filename:unicodestring) : unicodestring;
begin
  Result := ExpandFileName(filename);
end;


{****************************************************************************
                              File Functions
****************************************************************************}

const
  { what Windows' FileCreate gives a new file: everybody's read and write, less the umask }
  DefaultFileRights = &666;

function SystemName(const FileName: RawByteString): RawByteString; inline;
begin
  Result := ToSingleByteFileSystemEncodedFileName(FileName);
end;

{ the share modes as flock: advisory, so only others that ask are kept out }
function DoFileLocking(Handle: THandle; Mode: Integer): THandle;
var
  lockop, lockres, lockerr: cint;
  TryCount: integer;
begin
  Result := Handle;
  if Handle < 0 then
    Exit;
  case (Mode and (fmShareCompat or fmShareExclusive or fmShareDenyWrite or fmShareDenyRead or fmShareDenyNone)) of
    fmShareCompat,
    fmShareExclusive:
      lockop := LOCK_EX or LOCK_NB;
    fmShareDenyWrite,
    fmShareDenyNone:
      lockop := LOCK_SH or LOCK_NB;
  else
    { fmShareDenyRead does not exist on Linux }
    fpClose(Handle);
    fpseterrno(ESysEINVAL);
    Exit(-1);
  end;
  TryCount := 0;
  repeat
    lockres := fpflock(Handle, lockop);
    if (lockres <> 0) and (fpgeterrno = ESysEAGAIN) then
    begin
      Inc(TryCount);
      if TryCount > 30 then
        Break;
      Sleep(1);
    end;
  until (lockres = 0) or ((fpgeterrno <> ESysEINTR) and (fpgeterrno <> ESysEAGAIN));
  lockerr := fpgeterrno;
  { a file system without locks is not an error }
  if (lockres <> 0) and ((lockerr = ESysEAGAIN) or (lockerr = ESysEDEADLK)) then
  begin
    fpClose(Handle);
    fpseterrno(lockerr);
    Result := -1;
  end;
end;

function FileOpenNoLocking(const FileName: RawByteString; Mode: Integer): THandle;
var
  Name: RawByteString;
  Flags: cint;
  Info: Stat;
begin
  case (Mode and (fmOpenRead or fmOpenWrite or fmOpenReadWrite)) of
    fmOpenWrite: Flags := O_WrOnly;
    fmOpenReadWrite: Flags := O_RdWr;
  else
    Flags := O_RdOnly;
  end;
  Name := SystemName(FileName);
  repeat
    Result := fpOpen(PAnsiChar(Name), Flags);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
  { a folder is not a file (TFileStream on one would read nonsense) }
  if (Result <> -1) and ((fpFStat(Result, Info) < 0) or fpS_ISDIR(Info.st_mode)) then
  begin
    fpClose(Result);
    fpseterrno(ESysEISDIR);
    Result := -1;
  end;
end;

Function FileOpen (Const FileName : RawByteString; Mode : Integer) : THandle;
begin
  Result := FileOpenNoLocking(FileName, Mode);
  if (Mode and fmShareNoLocking) = 0 then
    Result := DoFileLocking(Result, Mode);
end;

function FileCreateNoLocking(const FileName: RawByteString; Rights: Integer): THandle;
var
  Name: RawByteString;
begin
  if Rights = 0 then
    Rights := DefaultFileRights;
  Name := SystemName(FileName);
  repeat
    Result := fpOpen(PAnsiChar(Name), O_RdWr or O_Creat or O_Trunc, Rights);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

Function FileCreate (Const FileName : RawByteString; ShareMode : Integer; Rights : Integer) : THandle;
var
  Existing: THandle;
begin
  { an existing file another one holds is not emptied first }
  if (ShareMode and fmShareNoLocking) = 0 then
  begin
    Existing := FileOpenNoLocking(FileName, fmOpenRead);
    if Existing >= 0 then
    begin
      Existing := DoFileLocking(Existing, ShareMode);
      if Existing < 0 then
        Exit(-1);
      fpClose(Existing);
    end;
  end;
  Result := FileCreateNoLocking(FileName, Rights);
  if (ShareMode and fmShareNoLocking) = 0 then
    Result := DoFileLocking(Result, ShareMode);
end;

Function FileCreate (Const FileName : RawByteString) : THandle;
begin
  Result := FileCreate(FileName, fmShareExclusive, 0);
end;

Function FileCreate (Const FileName : RawByteString; Rights : Integer) : THandle;
begin
  Result := FileCreate(FileName, fmShareExclusive, Rights);
end;

Function FileRead (Handle : THandle; out Buffer; Count : longint) : Longint;
begin
  repeat
    Result := fpRead(Handle, Buffer, Count);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

Function FileWrite (Handle : THandle; const Buffer; Count : Longint) : Longint;
begin
  repeat
    Result := fpWrite(Handle, Buffer, Count);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

Function FileSeek (Handle : THandle; FOffset: Int64; Origin: Longint) : Int64;
begin
  Result := fplSeek(Handle, FOffset, Origin);
end;

Function FileSeek (Handle : THandle;FOffset,Origin : Longint) : Longint;
var
  Position: Int64;
begin
  Position := FileSeek(Handle, Int64(FOffset), Origin);
  if Position > High(Longint) then
    raise EInOutError.CreateFmt(SErrPosToBigForLongint, [Position]);
  Result := Position;
end;

Procedure FileClose (Handle : THandle);
begin
  { Linux frees the descriptor also when close is interrupted: closing again would close another thread's }
  fpClose(Handle);
end;

Function FileTruncate (Handle : THandle;Size: Int64) : boolean;
var
  res: cint;
begin
  repeat
    res := fpftruncate(Handle, Size);
  until (res <> -1) or (fpgeterrno <> ESysEINTR);
  Result := res >= 0;
  { as Windows': the position is the new end }
  if Result then
    FileSeek(Handle, Size, fsFromBeginning);
end;

function FileFlush(Handle: THandle): Boolean;
begin
  Result := fpfsync(Handle) = 0;
end;

Function FileAge (Const FileName : RawByteString): Int64;
var
  Info: Stat;
  Name: RawByteString;
begin
  Name := SystemName(FileName);
  if (fpstat(PAnsiChar(Name), Info) < 0) or fpS_ISDIR(Info.st_mode) then
    Result := -1
  else
    Result := Info.st_mtime;
end;

function LinuxToWinAttr(const FileName: RawByteString; const Info: Stat): Longint;
var
  LinkInfo: Stat;
  Name: RawByteString;
begin
  Result := faArchive;
  if fpS_ISDIR(Info.st_mode) then
    Result := Result or faDirectory;
  Name := ExtractFileName(FileName);
  if (Length(Name) >= 2) and (Name[1] = '.') and (Name <> '..') then
    Result := Result or faHidden;
  if (Info.st_mode and &200) = 0 then
    Result := Result or faReadOnly;
  if fpS_ISSOCK(Info.st_mode) or fpS_ISBLK(Info.st_mode) or fpS_ISCHR(Info.st_mode) or fpS_ISFIFO(Info.st_mode) then
    Result := Result or faSysFile;
  if fpS_ISLNK(Info.st_mode) then
  begin
    Result := Result or faSymLink;
    { as Windows: a link to a folder is a folder too }
    if (fpstat(PAnsiChar(FileName), LinkInfo) >= 0) and fpS_ISDIR(LinkInfo.st_mode) then
      Result := Result or faDirectory;
  end;
end;

procedure StatTimes(const Info: Stat; out Data: TFindData);
begin
  Data.CreationTime := Info.st_ctime;
  Data.LastAccessTime := Info.st_atime;
  Data.LastWriteTime := Info.st_mtime;
end;

function FileGetDateTimeInfo(const FileName: string; out DateTime: TDateTimeInfoRec; FollowLink: Boolean): Boolean;
var
  Info: Stat;
  Name: RawByteString;
begin
  DateTime := Default(TDateTimeInfoRec);
  Name := SystemName(RawByteString(FileName));
  if FollowLink then
    Result := fpstat(PAnsiChar(Name), Info) = 0
  else
    Result := fplstat(PAnsiChar(Name), Info) = 0;
  if Result then
    StatTimes(Info, DateTime.Data);
end;

function FileGetSymLinkTarget(const FileName: RawByteString; out SymLinkRec: TRawbyteSymLinkRec): Boolean;
var
  Info: Stat;
  Name, Target: RawByteString;
begin
  SymLinkRec := Default(TRawbyteSymLinkRec);
  Name := SystemName(FileName);
  Result := (fplstat(PAnsiChar(Name), Info) >= 0) and fpS_ISLNK(Info.st_mode);
  if not Result then
    Exit;
  Target := fpReadLink(Name);
  SetCodePage(Target, DefaultFileSystemCodePage, False);
  SymLinkRec.TargetName := Target;
  if fpstat(PAnsiChar(Name), Info) < 0 then
    raise EDirectoryNotFoundException.Create(SysErrorMessage(GetLastOSError));
  SymLinkRec.Attr := LinuxToWinAttr(Name, Info);
  SymLinkRec.Size := Info.st_size;
end;

Function FileExists (Const FileName : RawByteString; FollowLink : Boolean) : Boolean;
var
  Info: Stat;
  Name: RawByteString;
begin
  if FileName = '' then
    Exit(False);
  Name := SystemName(FileName);
  if fpstat(PAnsiChar(Name), Info) >= 0 then
    Result := not fpS_ISDIR(Info.st_mode)
  else
    { a link to nothing exists where the link itself is asked for }
    Result := not FollowLink and (fplstat(PAnsiChar(Name), Info) >= 0) and fpS_ISLNK(Info.st_mode);
end;

Function DirectoryExists (Const Directory : RawByteString; FollowLink : Boolean) : Boolean;
var
  Info: Stat;
  Name: RawByteString;
begin
  Name := SystemName(Directory);
  if fpstat(PAnsiChar(Name), Info) >= 0 then
    Result := fpS_ISDIR(Info.st_mode)
  else
    Result := not FollowLink and (fplstat(PAnsiChar(Name), Info) >= 0) and fpS_ISLNK(Info.st_mode);
end;


{****************************************************************************
                              FindFirst
****************************************************************************}

type
  TUnixFindData = record
    Folder: RawByteString;  { with its last '/', or empty: the current folder }
    Mask: RawByteString;
    Dir: pDir;
    SearchAttr: Longint;
  end;
  PUnixFindData = ^TUnixFindData;

{ '*' any characters, '?' one character (of UTF-8); names are case sensitive, as the file system's }
function MatchMask(const Mask, Name: RawByteString): Boolean;

  function CharBytes(At: SizeInt): SizeInt;
  begin
    Result := 1;
    while (At + Result <= Length(Name)) and ((Ord(Name[At + Result]) and $C0) = $80) do
      Inc(Result);
  end;

var
  M, N, StarM, StarN: SizeInt;
begin
  M := 1;
  N := 1;
  StarM := 0;
  StarN := 0;
  while N <= Length(Name) do
    if (M <= Length(Mask)) and (Mask[M] = '*') then
    begin
      Inc(M);
      StarM := M;
      StarN := N;
    end
    else if (M <= Length(Mask)) and (Mask[M] = '?') then
    begin
      Inc(M);
      Inc(N, CharBytes(N));
    end
    else if (M <= Length(Mask)) and (Mask[M] = Name[N]) then
    begin
      Inc(M);
      Inc(N);
    end
    else if StarM > 0 then
    begin
      Inc(StarN, CharBytes(StarN));
      N := StarN;
      M := StarM;
    end
    else
      Exit(False);
  while (M <= Length(Mask)) and (Mask[M] = '*') do
    Inc(M);
  Result := M > Length(Mask);
end;

procedure InternalFindClose(var Handle: Pointer);
var
  Data: PUnixFindData;
begin
  Data := Handle;
  if Data = nil then
    Exit;
  if Data^.Dir <> nil then
    fpclosedir(Data^.Dir^);
  Dispose(Data);
  Handle := nil;
end;

function FindGetFileInfo(const Path: RawByteString; var F: TAbstractSearchRec; var Name: RawByteString): Boolean;
var
  Info: Stat;
  Attr: Longint;
  Wanted: Longint;
begin
  Wanted := PUnixFindData(F.FindHandle)^.SearchAttr;
  if (Wanted and faSymLink) <> 0 then
    Result := fplstat(PAnsiChar(Path), Info) = 0
  else
    Result := fpstat(PAnsiChar(Path), Info) = 0;
  if not Result then
    Exit;
  Attr := LinuxToWinAttr(Path, Info);
  Result := (Attr and not Wanted) = 0;
  if Result then
  begin
    Name := ExtractFileName(Path);
    F.Attr := Attr;
    F.Size := Info.st_size;
    F.Time := Info.st_mtime;
  end;
end;

Function InternalFindNext (var Rslt : TAbstractSearchRec; var Name : RawByteString) : Longint;
var
  Data: PUnixFindData;
  Entry: pDirent;
  Found: RawByteString;
begin
  { FindClose'd, or a search without wildcards: nothing more }
  Result := ESysENOENT;
  Data := Rslt.FindHandle;
  if (Data = nil) or (Data^.Dir = nil) then
    Exit;
  repeat
    Entry := fpreaddir(Data^.Dir^);
    if Entry = nil then
      Exit;
    Found := PAnsiChar(@Entry^.d_name[0]);
    SetCodePage(Found, DefaultFileSystemCodePage, False);
  until MatchMask(Data^.Mask, Found) and FindGetFileInfo(Data^.Folder + Found, Rslt, Name);
  Result := 0;
end;

Function InternalFindFirst (Const Path : RawByteString; Attr : Longint; out Rslt : TAbstractSearchRec; var Name: RawByteString) : Longint;
var
  Data: PUnixFindData;
  Search, Folder: RawByteString;
  Slash: SizeInt;
begin
  Result := ESysENOENT;
  Rslt := Default(TAbstractSearchRec);
  if Path = '' then
    Exit;
  Search := SystemName(Path);
  New(Data);
  Data^ := Default(TUnixFindData);
  Data^.SearchAttr := Attr or faArchive or faReadOnly;
  Rslt.FindHandle := Data;
  if (Pos('?', Search) = 0) and (Pos('*', Search) = 0) then
  begin
    if FindGetFileInfo(Search, Rslt, Name) then
      Result := 0;
  end
  else
  begin
    Slash := Length(Search);
    while (Slash > 0) and (Search[Slash] <> '/') do
      Dec(Slash);
    Data^.Folder := Copy(Search, 1, Slash);
    Data^.Mask := Copy(Search, Slash + 1, Length(Search));
    { as Windows': *.* is every name }
    if Data^.Mask = '*.*' then
      Data^.Mask := '*';
    Folder := Data^.Folder;
    if Folder = '' then
      Folder := './';
    Data^.Dir := fpopendir(PAnsiChar(Folder));
    if Data^.Dir = nil then
      Result := fpgeterrno
    else
      Result := InternalFindNext(Rslt, Name);
  end;
  if Result <> 0 then
    InternalFindClose(Rslt.FindHandle);
end;


{****************************************************************************
                              File times and attributes
****************************************************************************}

Function FileGetDate (Handle : THandle) : Int64;
var
  Info: Stat;
begin
  if fpFStat(Handle, Info) = 0 then
    Result := Info.st_mtime
  else
    Result := -1;
end;

Function FileGetDate (Handle : THandle; out FileDateTime: TDateTime) : Boolean;
var
  Date: Int64;
begin
  Date := FileGetDate(Handle);
  Result := Date >= 0;
  if Result then
    FileDateTime := FileDateToDateTime(Date);
end;

Function FileGetDateUTC (Handle : THandle; out FileDateTimeUTC: TDateTime) : Boolean;
var
  Date: Int64;
begin
  Date := FileGetDate(Handle);
  Result := Date >= 0;
  if Result then
    FileDateTimeUTC := FileDateToUniversal(Date);
end;

function UnixFutimens(Handle: cint; Times: Pointer): cint; cdecl; external 'c' name 'futimens';
function UnixCErrno: PCInt; cdecl; external 'c' name '__errno_location';

Function FileSetDate (Handle : THandle;Age : Int64) : Longint;
var
  Times: array[0..1] of TTimeSpec;
begin
  Times[0].tv_sec := Age;
  Times[0].tv_nsec := 0;
  Times[1] := Times[0];
  if UnixFutimens(Handle, @Times) = 0 then
    Result := 0
  else
    Result := UnixCErrno^;
end;

Function FileSetDate (Handle : THandle; const FileDateTime: TDateTime) : Longint;
begin
  Result := FileSetDate(Handle, DateTimeToFileDate(FileDateTime));
end;

Function FileSetDateUTC (Handle : THandle; const FileDateTimeUTC: TDateTime) : Longint;
begin
  Result := FileSetDate(Handle, UniversalToFileDate(FileDateTimeUTC));
end;

Function FileSetDate (Const FileName : RawByteString; Age : Int64) : Longint;
var
  Name: RawByteString;
  Times: TUTimBuf;
begin
  Name := SystemName(FileName);
  Times.actime := Age;
  Times.modtime := Age;
  if fpUtime(PAnsiChar(Name), @Times) = 0 then
    Result := 0
  else
    Result := fpgeterrno;
end;

Function FileSetDate (Const FileName : UnicodeString;const FileDateTime : TDateTime) : Longint;
begin
  Result := FileSetDate(ToSingleByteFileSystemEncodedFileName(FileName), DateTimeToFileDate(FileDateTime));
end;

Function FileSetDateUTC (Const FileName : UnicodeString;const FileDateTimeUTC : TDateTime) : Longint;
begin
  Result := FileSetDate(ToSingleByteFileSystemEncodedFileName(FileName), UniversalToFileDate(FileDateTimeUTC));
end;

Function FileGetAttr (Const FileName : RawByteString) : Longint;
var
  Name: RawByteString;
  Info: Stat;
begin
  Name := SystemName(FileName);
  if (fplstat(PAnsiChar(Name), Info) < 0) and (fpstat(PAnsiChar(Name), Info) < 0) then
    Result := -1
  else
    Result := LinuxToWinAttr(Name, Info);
end;

{ faReadOnly is the write permission. The other attributes cannot be changed: hidden is the name's leading dot, the
  rest does not exist. }
Function FileSetAttr (Const Filename : RawByteString; Attr: longint) : Longint;
var
  Name: RawByteString;
  Info: Stat;
  Mode: TMode;
begin
  Name := SystemName(FileName);
  if fpstat(PAnsiChar(Name), Info) < 0 then
    Exit(fpgeterrno);
  if ((Attr xor LinuxToWinAttr(Name, Info)) and (faHidden or faSysFile) <> 0) or
     (Attr and not (faReadOnly or faHidden or faSysFile or faDirectory or faArchive or faNormal) <> 0) then
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['FileSetAttr of these attributes']);
  if (Attr and faReadOnly) <> 0 then
    Mode := Info.st_mode and not TMode(&222)
  else if (Info.st_mode and &200) = 0 then
    Mode := Info.st_mode or &200
  else
    Exit(0);
  if fpChmod(PAnsiChar(Name), Mode and &7777) = 0 then
    Result := 0
  else
    Result := fpgeterrno;
end;

Function DeleteFile (Const FileName : RawByteString) : Boolean;
var
  Name: RawByteString;
begin
  Name := SystemName(FileName);
  Result := fpUnlink(PAnsiChar(Name)) >= 0;
end;

{ as Windows': an existing file of the new name is not replaced }
Function RenameFile (Const OldName, NewName : RawByteString) : Boolean;
var
  Old, New: RawByteString;
  OldInfo, NewInfo: Stat;
begin
  Old := SystemName(OldName);
  New := SystemName(NewName);
  if (fplstat(PAnsiChar(New), NewInfo) = 0) and
     not ((fplstat(PAnsiChar(Old), OldInfo) = 0) and (OldInfo.st_dev = NewInfo.st_dev) and
          (OldInfo.st_ino = NewInfo.st_ino)) then
  begin
    fpseterrno(ESysEEXIST);
    Exit(False);
  end;
  Result := FpRename(PAnsiChar(Old), PAnsiChar(New)) >= 0;
end;

Function FileIsReadOnly(const FileName: RawByteString): Boolean;
var
  Name: RawByteString;
begin
  Name := SystemName(FileName);
  Result := fpAccess(PAnsiChar(Name), W_OK) <> 0;
end;


{****************************************************************************
                              Disk Functions
****************************************************************************}

{ Linux has no drive letters: only 0, the disk of the current folder }
function CurrentDiskSpace(Drive: Byte; const AName: string; Total: Boolean): Int64;
var
  Info: TStatfs;
begin
  if Drive <> 0 then
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, [AName + ' of a drive letter']);
  if fpStatFS(PAnsiChar('.'), @Info) < 0 then
    Exit(-1);
  if Total then
    Result := Int64(Info.blocks) * Int64(Info.bsize)
  else
    Result := Int64(Info.bavail) * Int64(Info.bsize);
end;

function diskfree(drive : byte) : int64;
begin
  Result := CurrentDiskSpace(drive, 'DiskFree', False);
end;

function disksize(drive : byte) : int64;
begin
  Result := CurrentDiskSpace(drive, 'DiskSize', True);
end;


{****************************************************************************
                              Time Functions
****************************************************************************}

function UnixClockGetTime(ClockId: cint; var Stamp: TTimeSpec): cint; cdecl; external 'c' name 'clock_gettime';

procedure CalendarToSystemTime(const Calendar: TZoneCalendar; Nanoseconds: Int64; out SystemTime: TSystemTime);
begin
  SystemTime := Default(TSystemTime);
  SystemTime.Year := Calendar.Year + 1900;
  SystemTime.Month := Calendar.Month + 1;
  SystemTime.Day := Calendar.Day;
  SystemTime.DayOfWeek := Calendar.WeekDay;
  SystemTime.Hour := Calendar.Hour;
  SystemTime.Minute := Calendar.Minute;
  SystemTime.Second := Calendar.Second;
  SystemTime.MilliSecond := Nanoseconds div 1000000;
end;

procedure UnixNow(out Stamp: TTimeSpec);
const
  RealTimeClock = 0;
begin
  if UnixClockGetTime(RealTimeClock, Stamp) <> 0 then
    RaiseLastOSError(UnixCErrno^);
end;

Procedure GetLocalTime(var SystemTime: TSystemTime);
var
  Stamp: TTimeSpec;
  Calendar: TZoneCalendar;
begin
  UnixNow(Stamp);
  if not ZoneLocalTime(Stamp.tv_sec, Calendar) then
    RaiseLastOSError(UnixCErrno^);
  CalendarToSystemTime(Calendar, Stamp.tv_nsec, SystemTime);
end;

function ZoneUniversalTimeR(var Time: Int64; var Calendar: TZoneCalendar): PZoneCalendar; cdecl; external 'c' name 'gmtime_r';

function GetUniversalTime(var SystemTime: TSystemTime): Boolean;
var
  Stamp: TTimeSpec;
  Calendar: TZoneCalendar;
  Seconds: Int64;
begin
  UnixNow(Stamp);
  Seconds := Stamp.tv_sec;
  Calendar := Default(TZoneCalendar);
  Result := ZoneUniversalTimeR(Seconds, Calendar) <> nil;
  if Result then
    CalendarToSystemTime(Calendar, Stamp.tv_nsec, SystemTime);
end;

{ minutes from local time to universal time, as Windows' bias }
function GetLocalTimeOffset: Integer;
var
  Stamp: TTimeSpec;
  Calendar: TZoneCalendar;
begin
  UnixNow(Stamp);
  if not ZoneLocalTime(Stamp.tv_sec, Calendar) then
    RaiseLastOSError(UnixCErrno^);
  Result := -Calendar.Offset div 60;
end;

function GetLocalTimeZoneInfo(const UTC: TDateTime; out OffsetSeconds: Int64;
  out IsDST: Boolean; out ZoneName: string): Boolean;
var
  Calendar: TZoneCalendar;
begin
  OffsetSeconds := 0;
  IsDST := False;
  ZoneName := '';
  Result := ZoneLocalTime(UniversalToFileDate(UTC), Calendar);
  if Result then
  begin
    OffsetSeconds := Calendar.Offset;
    IsDST := Calendar.Daylight > 0;
    if Calendar.Name <> nil then
      ZoneName := string(Calendar.Name);
  end;
end;

function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean; out Offset: Integer;
  out IsDST: Boolean): Boolean;
var
  Seconds: Int64;
  Name: string;
  Year, Month, Day, Hour, Minute, Second, MilliSecond: Word;
  Original, Calendar: TZoneCalendar;
  Attempt: Integer;
begin
  Offset := 0;
  IsDST := False;
  if InputIsUTC then
  begin
    Result := GetLocalTimeZoneInfo(DateTime, Seconds, IsDST, Name);
    if Result then
      Offset := -Seconds div 60;
    Exit;
  end;
  DecodeDate(DateTime, Year, Month, Day);
  DecodeTime(DateTime, Hour, Minute, Second, MilliSecond);
  Original := Default(TZoneCalendar);
  Original.Year := Year - 1900;
  Original.Month := Month - 1;
  Original.Day := Day;
  Original.Hour := Hour;
  Original.Minute := Minute;
  Original.Second := Second;
  { standard time first (a fold has two); mktime moves a time of the gap, which is then no candidate }
  for Attempt := 0 to 1 do
  begin
    Calendar := Original;
    Calendar.Daylight := Attempt;
    ZoneTzSet;
    Seconds := ZoneMakeTime(Calendar);
    if ZoneLocalTime(Seconds, Calendar) and (Calendar.Year = Original.Year) and (Calendar.Month = Original.Month) and
       (Calendar.Day = Original.Day) and (Calendar.Hour = Original.Hour) and (Calendar.Minute = Original.Minute) and
       (Calendar.Second = Original.Second) then
    begin
      Offset := -Calendar.Offset div 60;
      IsDST := Calendar.Daylight > 0;
      Exit(True);
    end;
  end;
  Result := False;
end;

function GetTickCount64: QWord;
const
  MonotonicClock = 1;
var
  Stamp: TTimeSpec;
begin
  if UnixClockGetTime(MonotonicClock, Stamp) <> 0 then
    RaiseLastOSError(UnixCErrno^);
  Result := QWord(Stamp.tv_sec) * 1000 + QWord(Stamp.tv_nsec) div 1000000;
end;


{****************************************************************************
                              Locale Functions
****************************************************************************}

{$I System.SysUtils.LocaleLinux.inc}


{****************************************************************************
                              OS utility functions
****************************************************************************}

function SysErrorMessage(ErrorCode: Integer): String;
begin
  Result := string(StrError(ErrorCode));
end;

Function GetLastOSError : Integer;
begin
  Result := fpgeterrno;
end;

{ the environment as it is now: the runtime's EnvP is the one the program started with, and setenv of the C library
  does not change that one }
var
  UnixEnviron: PPAnsiChar; external name 'environ';

{ names are case sensitive }
function UnixGetEnv(Name: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'getenv';

Function GetEnvironmentVariable(Const EnvVar : AnsiString) : AnsiString;
begin
  Result := UnixGetEnv(PAnsiChar(EnvVar));
end;

Function GetEnvironmentVariableCount : Integer;
begin
  Result := FPCCountEnvVar(UnixEnviron);
end;

Function GetEnvironmentString(Index : Integer) : RTLString;
begin
  Result := FPCGetEnvStrFromP(UnixEnviron, Index);
end;

type
  TCommandArguments = array of RawByteString;

procedure AddArgument(var Arguments: TCommandArguments; const Argument: RawByteString);
begin
  SetLength(Arguments, Length(Arguments) + 1);
  Arguments[High(Arguments)] := Argument;
end;

{ ComLine is split at spaces, a part in double quotes is one argument }
function SplitCommandLine(const ComLine: RawByteString): TCommandArguments;
var
  I: SizeInt;
  Quoted, Any: Boolean;
  Part: RawByteString;
begin
  Result := nil;
  Part := '';
  Quoted := False;
  Any := False;
  for I := 1 to Length(ComLine) do
    if ComLine[I] = '"' then
    begin
      Quoted := not Quoted;
      Any := True;
    end
    else if not Quoted and (ComLine[I] in [' ', #9, #10, #13]) then
    begin
      if Any then
      begin
        AddArgument(Result, Part);
        Part := '';
        Any := False;
      end;
    end
    else
    begin
      Part := Part + ComLine[I];
      Any := True;
    end;
  if Any then
    AddArgument(Result, Part);
end;

{ the descriptors are inherited as Linux inherits them: Flags has no effect }
function ExecuteProcess(Const Path: RawByteString; Const ComLine: Array of RawByteString;Flags:TExecuteFlags=[]):integer;
var
  Arguments: array of RawByteString;
  Pointers: array of PAnsiChar;
  I: Integer;
  Pid: TPid;
  Error: EOSError;
begin
  SetLength(Arguments, Length(ComLine) + 1);
  Arguments[0] := SystemName(Path);
  for I := 0 to High(ComLine) do
    Arguments[I + 1] := SystemName(ComLine[I]);
  SetLength(Pointers, Length(Arguments) + 1);
  for I := 0 to High(Arguments) do
    Pointers[I] := PAnsiChar(Arguments[I]);
  Pointers[High(Pointers)] := nil;
  Pid := fpFork;
  if Pid = 0 then
  begin
    fpExecve(Pointers[0], PPAnsiChar(@Pointers[0]), UnixEnviron);
    fpExit(127);
  end;
  if Pid = -1 then
    Result := -1
  else
    Result := WaitProcess(Pid);
  if (Result < 0) or (Result = 127) then
  begin
    Error := EOSError.CreateFmt(SExecuteProcessFailed, [Path, Result]);
    Error.ErrorCode := Result;
    raise Error;
  end;
end;

function ExecuteProcess(Const Path: RawByteString; Const ComLine: RawByteString;Flags:TExecuteFlags=[]):integer;
begin
  Result := ExecuteProcess(Path, SplitCommandLine(ComLine), Flags);
end;

procedure Sleep(milliseconds: Cardinal);
var
  Timeout, Left: TTimeSpec;
  Duration: QWord;
  res: cint;
begin
  Duration := WaitDurationUS(milliseconds);
  Timeout.tv_sec := Duration div 1000000;
  Timeout.tv_nsec := (Duration mod 1000000) * 1000;
  repeat
    res := fpnanosleep(@Timeout, @Left);
    Timeout := Left;
  until (res <> -1) or (fpgeterrno <> ESysEINTR);
end;


{ ---------------------------------------------------------------------
    Folders of the application and the user (XDG base folders)
  ---------------------------------------------------------------------}

function HomeFolder: string;
begin
  Result := GetEnvironmentVariable('HOME');
  if Result <> '' then
    Result := IncludeTrailingPathDelimiter(Result);
end;

function XdgConfigHome: string;
begin
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Result = '' then
    Result := HomeFolder + '.config/'
  else
    Result := IncludeTrailingPathDelimiter(Result);
end;

Function GetAppConfigDir(Global : Boolean) : String;
begin
  if Global then
    Result := IncludeTrailingPathDelimiter(SysConfigDir)
  else
    Result := XdgConfigHome;
  if VendorName <> '' then
    Result := IncludeTrailingPathDelimiter(Result + VendorName);
  Result := IncludeTrailingPathDelimiter(Result + ApplicationName);
end;

Function GetAppConfigFile(Global : Boolean; SubDir : Boolean) : String;
begin
  if Global then
    Result := IncludeTrailingPathDelimiter(SysConfigDir)
  else
    Result := XdgConfigHome;
  if SubDir then
  begin
    if VendorName <> '' then
      Result := IncludeTrailingPathDelimiter(Result + VendorName);
    Result := IncludeTrailingPathDelimiter(Result + ApplicationName);
  end;
  Result := Result + ApplicationName + ConfigExtension;
end;

Function GetTempDir(Global : Boolean) : String;
begin
  if Assigned(OnGetTempDir) then
    Result := OnGetTempDir(Global)
  else
  begin
    Result := GetEnvironmentVariable('TMPDIR');
    if Result = '' then
      Result := '/tmp/';
  end;
  if Result <> '' then
    Result := IncludeTrailingPathDelimiter(Result);
end;

Function GetUserDir : String;
begin
  Result := HomeFolder;
  if Result = '' then
    Result := GetTempDir(False);
end;

procedure SysBeep;
begin
  Write(#7);
  Flush(Output);
end;


{****************************************************************************
                              Initialization code
****************************************************************************}

{ The C library's collation calls different texts equal in some locales (glibc leaves Hangul
  unordered in en_US, for one): a sorted list would take two names for one. Where it says
  equal, the code points decide. }
var
  CollateUnicode: function(const S1, S2: UnicodeString; Options: TCompareOptions): PtrInt;
  CollateWide: function(const S1, S2: WideString; Options: TCompareOptions): PtrInt;

function TieBreak(const S1, S2: UnicodeString; Options: TCompareOptions): PtrInt;
begin
  if coIgnoreCase in Options then
    Result := CompareStr(widestringmanager.UpperUnicodeStringProc(S1), widestringmanager.UpperUnicodeStringProc(S2))
  else
    Result := CompareStr(S1, S2);
end;

function CompareUnicodeText(const S1, S2: UnicodeString; Options: TCompareOptions): PtrInt;
begin
  Result := CollateUnicode(S1, S2, Options);
  if Result = 0 then
    Result := TieBreak(S1, S2, Options);
end;

function CompareWideText(const S1, S2: WideString; Options: TCompareOptions): PtrInt;
begin
  Result := CollateWide(S1, S2, Options);
  if Result = 0 then
    Result := TieBreak(S1, S2, Options);
end;

procedure InitCollation;
begin
  CollateUnicode := widestringmanager.CompareUnicodeStringProc;
  widestringmanager.CompareUnicodeStringProc := @CompareUnicodeText;
  CollateWide := widestringmanager.CompareWideStringProc;
  widestringmanager.CompareWideStringProc := @CompareWideText;
end;

function setlocale(category: Integer; locale: PAnsiChar): PAnsiChar; cdecl; external 'c';

{ Delphi on Linux: text is UTF-8 whatever the locale says (a service often has none, which is ASCII) }
procedure InitUtf8;
var
  LCtype: AnsiString;
begin
  { LC_CTYPE (0): the C locale's upper and lower case know ASCII only }
  LCtype := PAnsiChar(setlocale(0, nil));
  if (LCtype = 'C') or (LCtype = 'POSIX') then
    setlocale(0, 'C.UTF-8');
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteFileSystemCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  SetTextCodePage(Input, CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(ErrOutput, CP_UTF8);
  SetTextCodePage(StdOut, CP_UTF8);
  SetTextCodePage(StdErr, CP_UTF8);
end;

{ Text of another code page goes through iconv, whose converters are modules the system may not have (Rocky Linux
  has CP949 in glibc-gconv-extra). cwstring then writes '?' for every character. A conversion that would lose the
  text raises instead. }

resourcestring
  SNoCodePageConverter = 'Text of code page %d (%s) cannot be converted: the C library has no converter for it (gconv module)';

var
  UnicodeToAnsi: procedure(Source: PUnicodeChar; var Dest: RawByteString; CP: TSystemCodePage; Len: SizeInt);
  AnsiToUnicode: procedure(Source: PAnsiChar; CP: TSystemCodePage; var Dest: UnicodeString; Len: SizeInt);
  WideToAnsi: procedure(Source: PWideChar; var Dest: RawByteString; CP: TSystemCodePage; Len: SizeInt);
  AnsiToWide: procedure(Source: PAnsiChar; CP: TSystemCodePage; var Dest: WideString; Len: SizeInt);
  { a bit for each code page whose converters were found; one lost to another thread is found again }
  ConverterFound: array[0..High(Word) div 32] of LongWord;

function iconv_open(ToCode, FromCode: PAnsiChar): Pointer; cdecl; external 'c';
function iconv_close(Converter: Pointer): cint; cdecl; external 'c';

{ under any of the names the code page has, as cwstring looks for it }
function HasConverter(CP: TSystemCodePage; ToUnicode: Boolean): Boolean;
var
  I: Integer;
  Converter: Pointer;
begin
  Result := False;
  I := GetCodepageData(CP);
  if I < 0 then
    Exit;
  while (I <= High(UnixCpMap)) and (UnixCpMap[I].cp = CP) do
  begin
    if ToUnicode then
      Converter := iconv_open('UTF-16LE', PAnsiChar(UnixCpMap[I].name))
    else
      Converter := iconv_open(PAnsiChar(UnixCpMap[I].name), 'UTF-16LE');
    if Converter <> Pointer(-1) then
    begin
      iconv_close(Converter);
      Exit(True);
    end;
    Inc(I);
  end;
end;

procedure RequireConverter(var CP: TSystemCodePage);
begin
  if (CP = CP_ACP) or (CP = CP_NONE) then
    CP := DefaultSystemCodePage;
  if (CP = CP_UTF8) or (ConverterFound[CP div 32] and (LongWord(1) shl (CP mod 32)) <> 0) then
    Exit;
  if not HasConverter(CP, True) or not HasConverter(CP, False) then
    raise EEncodingError.CreateResFmt(@SNoCodePageConverter, [Integer(CP), string(CodePageToCodePageName(CP))]);
  ConverterFound[CP div 32] := ConverterFound[CP div 32] or (LongWord(1) shl (CP mod 32));
end;

procedure CheckedUnicodeToAnsi(Source: PUnicodeChar; var Dest: RawByteString; CP: TSystemCodePage; Len: SizeInt);
begin
  if Len > 0 then
    RequireConverter(CP);
  UnicodeToAnsi(Source, Dest, CP, Len);
end;

procedure CheckedAnsiToUnicode(Source: PAnsiChar; CP: TSystemCodePage; var Dest: UnicodeString; Len: SizeInt);
begin
  if Len > 0 then
    RequireConverter(CP);
  AnsiToUnicode(Source, CP, Dest, Len);
end;

procedure CheckedWideToAnsi(Source: PWideChar; var Dest: RawByteString; CP: TSystemCodePage; Len: SizeInt);
begin
  if Len > 0 then
    RequireConverter(CP);
  WideToAnsi(Source, Dest, CP, Len);
end;

procedure CheckedAnsiToWide(Source: PAnsiChar; CP: TSystemCodePage; var Dest: WideString; Len: SizeInt);
begin
  if Len > 0 then
    RequireConverter(CP);
  AnsiToWide(Source, CP, Dest, Len);
end;

procedure InitConversion;
begin
  UnicodeToAnsi := widestringmanager.Unicode2AnsiMoveProc;
  widestringmanager.Unicode2AnsiMoveProc := @CheckedUnicodeToAnsi;
  AnsiToUnicode := widestringmanager.Ansi2UnicodeMoveProc;
  widestringmanager.Ansi2UnicodeMoveProc := @CheckedAnsiToUnicode;
  WideToAnsi := widestringmanager.Wide2AnsiMoveProc;
  widestringmanager.Wide2AnsiMoveProc := @CheckedWideToAnsi;
  AnsiToWide := widestringmanager.Ansi2WideMoveProc;
  widestringmanager.Ansi2WideMoveProc := @CheckedAnsiToWide;
end;

{ a call of a function imported "delayed" whose library or symbol this system does not have }
procedure DelayLoadError(LibraryName, SymbolName, Reason: PAnsiChar; Address: CodePointer; Frame: Pointer);
begin
  raise EExternalException.CreateResFmt(@SDelayLoadLibrary,
    [string(LibraryName), string(SymbolName), string(Reason)]) at Address, Frame;
end;

Initialization
  InitUtf8;
  InitCollation;
  InitConversion;
  DelayLoadErrorProc := @DelayLoadError;
  InitExceptions;       { Initialize exceptions. OS independent }
  InitInternational;    { Initialize internationalization settings }
  SysConfigDir := '/etc';
  OnBeep := @SysBeep;
Finalization
  FreeTerminateProcs;
  DoneExceptions;
  if Assigned(ExitLastProc) then
    ExitLastProc();
