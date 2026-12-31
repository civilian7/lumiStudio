{ System.FileOwner on Linux. A file that is open can still be renamed and written here, so it is not held: that nobody
  else can do so is part of what is asked, by who may write to the file and to the folders on the way to it. }

resourcestring
  SOwnerLink = '%s: a link to somewhere else';
  SOwnerOther = '%s: owned by user %d, not by root';
  SOwnerWritable = '%s: other users may write to it';

function IsTrustedOwner(const ASid: string): Boolean;
begin
  Result := (ASid = '0') or (ASid = fpGetEUid.ToString);
end;

{ APath is the last text after the folder that is open last (or the whole path when none is) }
procedure TOwnedFile.Hold(const APath: string; AFolder: Boolean);
var
  Info: Stat;
begin
  var Name := APath;
  var From: THandle := AT_FDCWD;
  if FHandles <> nil then
  begin
    From := FHandles[High(FHandles)];
    Name := ExtractFileName(APath);
  end;
  { O_PATH: a FIFO or a device is only looked at }
  var Handle := AboveStandard(do_syscall(syscall_nr_openat, From, TSysParam(PAnsiChar(LinuxPath(Name))),
    O_PATH or O_NOFOLLOW or O_CLOEXEC, 0));
  if (Handle = -1) or (fpFStat(Handle, Info) <> 0) then
  begin
    FProblem := APath + ': ' + SysErrorMessage(fpgeterrno);
    if Handle <> -1 then
      fpClose(Handle);
    Exit;
  end;
  FHandles := FHandles + [Handle];
  if fpS_ISLNK(Info.st_mode) then
    FProblem := Format(LoadResString(@SOwnerLink), [APath])
  else if AFolder and not fpS_ISDIR(Info.st_mode) then
    FProblem := APath + ': ' + SysErrorMessage(ESysENOTDIR)
  else
    case TrustOf(Info) of
      ltForeignOwner: FProblem := Format(LoadResString(@SOwnerOther), [APath, Info.st_uid]);
      ltWritable: FProblem := Format(LoadResString(@SOwnerWritable), [APath]);
    end;
end;

constructor TOwnedFile.Create(const AFileName, AAbove: string);
begin
  inherited Create;
  var Name := ExpandFileName(AFileName);
  var Above := IncludeTrailingPathDelimiter(ExpandFileName(AAbove));
  var Inside := Name.StartsWith(Above);
  { where the first of them is: who may write there can put another in its place (not in a folder like /tmp) }
  var First := if Inside then Above else ExtractFilePath(Name);
  var Handle := AboveStandard(fpOpen(PAnsiChar(LinuxPath(First)), O_PATH or O_DIRECTORY or O_CLOEXEC));
  var Info: Stat;
  if (Handle = -1) or (fpFStat(Handle, Info) <> 0) then
  begin
    FProblem := First + ': ' + SysErrorMessage(fpgeterrno);
    if Handle <> -1 then
      fpClose(Handle);
    Exit;
  end;
  FHandles := [Handle];
  if (TrustOf(Info) = ltForeignOwner) then
    FProblem := Format(LoadResString(@SOwnerOther), [First, Info.st_uid])
  else if (TrustOf(Info) = ltWritable) and ((Info.st_mode and &1000) = 0) then
    FProblem := Format(LoadResString(@SOwnerWritable), [First]);

  var At := Length(First) + 1;
  while (FProblem = '') and (At <= Length(Name)) do
  begin
    if Name[At] = '/' then
      Hold(Copy(Name, 1, At - 1), True);
    Inc(At);
  end;
  if FProblem = '' then
    Hold(Name, False);
end;

destructor TOwnedFile.Destroy;
begin
  for var I := High(FHandles) downto 0 do
    fpClose(FHandles[I]);
  inherited;
end;
