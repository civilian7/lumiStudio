{ System.IOUtils on Linux: what asks the system directly. The rest of the unit is the same on both. }

const
  { the values TFileAttributes stands for, Windows'. SysUtils' FileGetAttr gives those that Linux has: read only, hidden
    (a name that begins with a dot), system (a device or a pipe), directory, archive and link }
  FILE_ATTRIBUTE_READONLY = $00000001;
  FILE_ATTRIBUTE_HIDDEN = $00000002;
  FILE_ATTRIBUTE_SYSTEM = $00000004;
  FILE_ATTRIBUTE_DIRECTORY = $00000010;
  FILE_ATTRIBUTE_ARCHIVE = $00000020;
  FILE_ATTRIBUTE_DEVICE = $00000040;
  FILE_ATTRIBUTE_NORMAL = $00000080;
  FILE_ATTRIBUTE_TEMPORARY = $00000100;
  FILE_ATTRIBUTE_SPARSE_FILE = $00000200;
  FILE_ATTRIBUTE_REPARSE_POINT = $00000400;
  FILE_ATTRIBUTE_COMPRESSED = $00000800;
  FILE_ATTRIBUTE_OFFLINE = $00001000;
  FILE_ATTRIBUTE_NOT_CONTENT_INDEXED = $00002000;
  FILE_ATTRIBUTE_ENCRYPTED = $00004000;

type
  { struct passwd }
  TPasswordEntry = record
    Name, Password: PAnsiChar;
    UserId, GroupId: Cardinal;
    Description, Folder, Shell: PAnsiChar;
  end;
  PPasswordEntry = ^TPasswordEntry;

  TTwoTimes = array[0..1] of TTimeSpec;

const
  { of utimensat: leave this time as it is }
  UTIME_OMIT = $3FFFFFFE;
  AT_FDCWD = -100;

function IORealPath(Path, Resolved: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'realpath';
procedure IOFree(P: Pointer); cdecl; external 'c' name 'free';
function IOErrno: pcint; cdecl; external 'c' name '__errno_location';
function IOGetPasswordEntry(UserId: Cardinal; out Entry: TPasswordEntry; Buffer: PAnsiChar; Size: TSize;
  out Found: PPasswordEntry): cint; cdecl; external 'c' name 'getpwuid_r';
function IOSetTimes(Folder: cint; Path: PAnsiChar; const Times: TTwoTimes; Flags: cint): cint; cdecl;
  external 'c' name 'utimensat';

procedure RaisePathError(const Path: string; Code: Integer); forward;

function SystemPath(const Path: string): RawByteString;
begin
  Result := ToSingleByteFileSystemEncodedFileName(Path);
end;

function MissingPathError(Code: Integer): Boolean;
begin
  Result := (Code = ESysENOENT) or (Code = ESysENOTDIR);
end;

function SameFileIdentity(const A, B: string): Boolean;
var
  InfoA, InfoB: Stat;
begin
  Result := (fpstat(PAnsiChar(SystemPath(A)), InfoA) = 0) and (fpstat(PAnsiChar(SystemPath(B)), InfoB) = 0) and
    (InfoA.st_dev = InfoB.st_dev) and (InfoA.st_ino = InfoB.st_ino);
end;

function ResolvedDirectory(const Path: string): string;
var
  Resolved: PAnsiChar;
  Name: RawByteString;
begin
  Resolved := IORealPath(PAnsiChar(SystemPath(Path)), nil);
  if Resolved = nil then
    RaisePathError(Path, IOErrno^);
  Name := Resolved;
  IOFree(Resolved);
  SetCodePage(Name, DefaultFileSystemCodePage, False);
  Result := string(Name);
end;

function CreatePathLink(const Link, Target: string): Boolean;
begin
  Result := fpSymlink(PAnsiChar(SystemPath(Target)), PAnsiChar(SystemPath(Link))) = 0;
end;

procedure CopyPathLink(const Source, Destination: string);
var
  Code: Integer;
begin
  { a file that is there is written over, as the files are }
  fpUnlink(PAnsiChar(SystemPath(Destination)));
  if not LinuxCopyLink(SystemPath(Source), SystemPath(Destination), Code) then
    RaisePathError(Destination, Code);
end;

{ ---- the user's folders: XDG (user-dirs.dirs), with a delimiter at the end as Windows' ---- }

function HomeFolder: string;
var
  Entry: TPasswordEntry;
  Found: PPasswordEntry;
  Buffer: array[0..4095] of AnsiChar;
begin
  Result := GetEnvironmentVariable('HOME');
  { a service may have no HOME }
  if (Result = '') and (IOGetPasswordEntry(fpGetUid, Entry, @Buffer[0], SizeOf(Buffer), Found) = 0) and
    (Found <> nil) then
    Result := string(UTF8String(Entry.Folder));
  if Result <> '' then
    Result := IncludeTrailingPathDelimiter(Result);
end;

{ a folder the user's environment names, else ADefault under the home folder }
function BaseFolder(const Variable, Default: string): string;
begin
  Result := GetEnvironmentVariable(AnsiString(Variable));
  { "All paths must be absolute", others are to be ignored }
  if (Result = '') or (Result[1] <> '/') then
    Result := HomeFolder + Default;
  Result := IncludeTrailingPathDelimiter(Result);
end;

{ AName: DOCUMENTS and so on. The home folder when it has none, as the command xdg-user-dir }
function UserFolder(const Name: string): string;
var
  FileName, Line, Start: string;
begin
  Result := HomeFolder;
  FileName := BaseFolder('XDG_CONFIG_HOME', '.config') + 'user-dirs.dirs';
  if not FileExists(FileName) then
    Exit;
  Start := 'XDG_' + Name + '_DIR=';
  for Line in TFile.ReadAllLines(FileName) do
    if Trim(Line).StartsWith(Start) then
      begin
      Result := AnsiDequotedStr(Copy(Trim(Line), Length(Start) + 1, MaxInt), '"');
      if Result.StartsWith('$HOME') then
        Result := ExcludeTrailingPathDelimiter(HomeFolder) + Copy(Result, 6, MaxInt);
      Result := IncludeTrailingPathDelimiter(Result);
      end;
end;

{ ---- files ---- }

{ a new file; one that is there is an error }
function OpenNewFile(const Path: string; Access: TFileAccess; Share: Word): THandle;
const
  Flags: array[TFileAccess] of cint = (O_RDONLY, O_WRONLY, O_RDWR);
var
  Operation, Code: cint;
begin
  case Share of
    fmShareExclusive: Operation := LOCK_EX or LOCK_NB;
    fmShareDenyWrite, fmShareDenyNone: Operation := LOCK_SH or LOCK_NB;
  else
    { fmShareDenyRead does not exist here (System.SysUtils, DoFileLocking) }
    RaisePathError(Path, ESysEINVAL);
  end;
  repeat
    Result := fpOpen(PAnsiChar(SystemPath(Path)), Flags[Access] or O_CREAT or O_EXCL, &666);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
  if Result = -1 then
    RaisePathError(Path, fpgeterrno);
  if (fpFlock(Result, Operation) <> 0) and (fpgeterrno = ESysEAGAIN) then
    begin
    Code := fpgeterrno;
    fpClose(Result);
    RaisePathError(Path, Code);
    end;
end;

function StampToDateTime(Seconds, Nanoseconds: Int64; IsUTC: Boolean): TDateTime;
begin
  if IsUTC then
    Result := FileDateToUniversal(Seconds)
  else
    Result := FileDateToDateTime(Seconds);
  Result := IncMilliSecond(Result, Nanoseconds div 1000000);
end;

{ there is no time of creation: Created is the last change of the file or its permissions }
function ReadFileTimes(const Path: string; IsUTC: Boolean; out Created, Written, Accessed: TDateTime): Boolean;
var
  Info: Stat;
begin
  Result := fpstat(PAnsiChar(SystemPath(Path)), Info) = 0;
  if not Result then
    Exit;
  Created := StampToDateTime(Info.st_ctime, Info.st_ctime_nsec, IsUTC);
  Written := StampToDateTime(Info.st_mtime, Info.st_mtime_nsec, IsUTC);
  Accessed := StampToDateTime(Info.st_atime, Info.st_atime_nsec, IsUTC);
end;

procedure WriteFileTimes(const Path: string; Written, Accessed: PDateTime; IsUTC: Boolean);

  function ToStamp(Value: PDateTime): TTimeSpec;
  begin
    Result := Default(TTimeSpec);
    if Value = nil then
      begin
      Result.tv_nsec := UTIME_OMIT;
      Exit;
      end;
    if IsUTC then
      Result.tv_sec := UniversalToFileDate(Value^)
    else
      Result.tv_sec := DateTimeToFileDate(Value^);
    Result.tv_nsec := Int64(MilliSecondOf(Value^)) * 1000000;
  end;

var
  Times: TTwoTimes;
begin
  Times[0] := ToStamp(Accessed);
  Times[1] := ToStamp(Written);
  if IOSetTimes(AT_FDCWD, PAnsiChar(SystemPath(Path)), Times, 0) <> 0 then
    RaisePathError(Path, IOErrno^);
end;

{ to another file system it is copied; Code is errno }
function MoveOneFile(const Source, Destination: string; out Code: Integer): Boolean;
var
  Info: Stat;
  FromName, ToName: RawByteString;
begin
  Code := 0;
  FromName := SystemPath(Source);
  ToName := SystemPath(Destination);
  if fplstat(PAnsiChar(FromName), Info) <> 0 then
    Code := fpgeterrno
  else if fpRename(PAnsiChar(FromName), PAnsiChar(ToName)) <> 0 then
    begin
    Code := fpgeterrno;
    if (Code = ESysEXDEV) and not fpS_ISDIR(Info.st_mode) then
      begin
      if fpS_ISLNK(Info.st_mode) then
        LinuxCopyLink(FromName, ToName, Code)
      else
        LinuxCopyFile(FromName, ToName, False, Code);
      if (Code = 0) and (fpUnlink(PAnsiChar(FromName)) <> 0) then
        begin
        Code := fpgeterrno;
        fpUnlink(PAnsiChar(ToName));
        end;
      end;
    end;
  Result := Code = 0;
end;

{ Destination becomes the backup and Source takes its place, with the owner and the permissions it had }
procedure ReplaceOneFile(const Source, Destination, Backup: string; IgnoreMetadataErrors: Boolean);
var
  SourceName, DestinationName, BackupName: RawByteString;
  Info, SourceInfo: Stat;
  Copied: Integer;

  procedure Check(Done: Boolean; const Path: string);
  begin
    if not Done then
      RaisePathError(Path, fpgeterrno);
  end;

begin
  SourceName := SystemPath(Source);
  DestinationName := SystemPath(Destination);
  BackupName := SystemPath(Backup);
  Check(fpstat(PAnsiChar(DestinationName), Info) = 0, Destination);
  Check(fpstat(PAnsiChar(SourceName), SourceInfo) = 0, Source);
  if SameFileIdentity(Source, Destination) or SameFileIdentity(Destination, Backup) then
    RaisePathError(Destination, ESysEINVAL);
  if (Info.st_uid <> SourceInfo.st_uid) or (Info.st_gid <> SourceInfo.st_gid) then
    Check((fpChown(PAnsiChar(SourceName), Info.st_uid, Info.st_gid) = 0) or IgnoreMetadataErrors, Source);
  Check((fpChmod(PAnsiChar(SourceName), Info.st_mode and &777) = 0) or IgnoreMetadataErrors, Source);
  { the destination is there all the time: the backup is a second name of the old file }
  if (fpUnlink(PAnsiChar(BackupName)) <> 0) and (fpgeterrno <> ESysENOENT) then
    Check(False, Backup);
  if fpLink(PAnsiChar(DestinationName), PAnsiChar(BackupName)) <> 0 then
    if not LinuxCopyFile(DestinationName, BackupName, True, Copied) then
      RaisePathError(Backup, Copied);
  Check(fpRename(PAnsiChar(SourceName), PAnsiChar(DestinationName)) = 0, Destination);
end;
