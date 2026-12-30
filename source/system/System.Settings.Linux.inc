{ System.Settings on Linux: files, the lock, and the secrets. }

type
  HANDLE = THandle;

function InterlockedCompareExchange(var ATarget: Pointer; AValue, AComparand: Pointer): Pointer;
begin
  Result := AtomicCmpExchange(ATarget, AValue, AComparand);
end;

{ over ATarget in one step; it keeps the permissions ATarget had }
function ReplaceWith(const ASource, ATarget: string): Boolean;
var
  Error: Cardinal;
begin
  Result := OsReplaceFile(ASource, ATarget, Error);
  if not Result then
    fpseterrno(Error);
end;

{ last write time and size, and which file it is: one that was put in its place is another }
function FileStamp(const AFileName: string): string;
var
  Info: Stat;
begin
  Result := '-';
  if fpStat(PAnsiChar(LinuxPath(AFileName)), Info) = 0 then
    Result := $'{Info.st_mtime}.{Info.st_mtime_nsec}.{Info.st_size}.{Info.st_ino}';
end;

threadvar
  { a lock of a file is not taken twice by one thread as a mutex is: it would wait for itself }
  HeldLock: THandle;
  HeldTimes: Integer;

{ in the folder of what runs for this user. 0 when there can be none (no folder of the user's own): as if it ran alone }
function EnterSettings: HANDLE;
begin
  if HeldTimes > 0 then
  begin
    Inc(HeldTimes);
    Exit(HeldLock);
  end;
  Result := 0;
  var Folder := UserRuntimeFolder;
  if not MakeFolders(Folder, &700) or (System.Internal.LinuxIo.FolderProblem(Folder) <> '') then
    Exit;
  var Name := $'{TAppInfo.Company}.{TAppInfo.Title}'.ToLower.Replace('/', '_').Replace(#0, '_');
  { a name of a file has at most 255 bytes }
  if Length(LinuxPath(Name)) > 200 then
    Name := TCrypt.HashString(Name);
  var Start := GetTickCount64;
  var Lock: THandle;
  repeat
    Lock := TakeFileLock($'{Folder}lumi.settings.{Name}.lock', False);
    if Lock <> -1 then
      Break;
    if fpgeterrno <> ESysEAGAIN then
      Exit;
    if GetTickCount64 - Start > 15000 then
      raise ESettingsLocation.Create('Another copy of the application is using the settings; try again');
    Sleep(20);
  until False;
  HeldLock := Lock;
  HeldTimes := 1;
  Result := Lock;
end;

procedure LeaveSettings(AMutex: HANDLE);
begin
  if AMutex = 0 then
    Exit;
  Dec(HeldTimes);
  if HeldTimes = 0 then
    LeaveFileLock(HeldLock);
end;

{ why files cannot be made in AFolder ('' when they can): tried, as on Windows. The folder itself is not made }
function FolderProblem(const AFolder: string): string;
begin
  var Existing := AFolder;
  while not DirectoryExists(Existing) do
  begin
    if FileExists(Existing) then
      Exit($'{Existing} is a file, not a folder');
    var Parent := ExtractFileDir(Existing);
    if (Parent = '') or (Parent = Existing) then
      Exit($'{AFolder} cannot be reached');
    Existing := Parent;
  end;
  var Probe := LinuxPath($'{IncludeTrailingPathDelimiter(Existing)}.~lumi{fpGetPid}.tmp');
  if Existing <> AFolder then
  begin
    { its first missing folder }
    if fpMkDir(PAnsiChar(Probe), &700) <> 0 then
      Exit($'{AFolder} cannot be made: {SysErrorMessage(fpgeterrno)}');
    fpRmDir(PAnsiChar(Probe));
    Exit('');
  end;
  var Handle := fpOpen(PAnsiChar(Probe), O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW or O_CLOEXEC, &600);
  if Handle = -1 then
    Exit($'{AFolder} cannot be written to: {SysErrorMessage(fpgeterrno)}');
  fpClose(Handle);
  fpUnlink(PAnsiChar(Probe));
  Result := '';
end;

{ ---- TSecrets: a file for each, encrypted with the user's key of TCrypt.ProtectData, for this secret and no other ---- }

function SecretsFolder: string;
begin
  { where TCrypt has the user's key }
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if not Result.StartsWith('/') then
  begin
    Result := GetEnvironmentVariable('HOME');
    if not Result.StartsWith('/') then
      raise EInOutError.Create('There is no HOME to keep secrets in');
    Result := IncludeTrailingPathDelimiter(Result) + '.config';
  end;
  Result := IncludeTrailingPathDelimiter(Result) + 'lumi/secrets/';
end;

{ the name says nothing of the application or the key }
function SecretFile(const AName: string): string;
begin
  Result := SecretsFolder + TCrypt.HashString(AName);
end;

{ False: there is none. One that cannot be opened (another key, a damaged file) is an ECryptError }
function TSecrets.Read(const AKey: string; out AValue: string): Boolean;
begin
  AValue := '';
  var FileName := SecretFile(FPrefix + AKey);
  Result := FileExists(FileName);
  if Result then
    AValue := TEncoding.UTF8.GetString(TCrypt.UnprotectDataWithEntropy(TFile.ReadAllBytes(FileName),
      TEncoding.UTF8.GetBytes(FPrefix + AKey)));
end;

procedure TSecrets.Write(const AKey, AValue: string);
begin
  var Folder := SecretsFolder;
  if not MakeFolders(Folder, &700) then
    RaiseLastOSError(fpgeterrno);
  var Problem := System.Internal.LinuxIo.FolderProblem(ExcludeTrailingPathDelimiter(Folder));
  if Problem <> '' then
    raise EInOutError.Create(Problem);
  var Data := TCrypt.ProtectDataWithEntropy(TEncoding.UTF8.GetBytes(AValue), TEncoding.UTF8.GetBytes(FPrefix + AKey));
  var FileName := SecretFile(FPrefix + AKey);
  var Temporary := FileName + '.' + TCrypt.HexEncode(TCrypt.RandomBytes(8));
  var Handle := fpOpen(PAnsiChar(LinuxPath(Temporary)), O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW or O_CLOEXEC, &600);
  if Handle = -1 then
    RaiseLastOSError(fpgeterrno);
  var Stream := autofree THandleStream.Create(Handle);
  try
    try
      Stream.WriteBuffer(Data[0], Length(Data));
      if not OsFlushHandle(Handle) then
        RaiseLastOSError(fpgeterrno);
    finally
      fpClose(Handle);
    end;
    if not ReplaceWith(Temporary, FileName) then
      RaiseLastOSError(fpgeterrno);
  except
    fpUnlink(PAnsiChar(LinuxPath(Temporary)));
    raise;
  end;
end;

procedure TSecrets.Delete(const AKey: string);
begin
  fpUnlink(PAnsiChar(LinuxPath(SecretFile(FPrefix + AKey))));
end;
