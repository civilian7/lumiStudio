{
  Pipes, sockets, waiting and the owner of a file on Linux, for the units of this folder that do on Windows what the
  Windows API does (System.Process, System.Ipc.Pipe, System.Crypt, System.FileOwner, System.Settings).

  A handle is a file descriptor and every one made here is closed in a program that is started. 0 means "no handle" in
  those units, as on Windows, so none made here is 0, 1 or 2 (a service may run without its standard files, and then the
  kernel gives those numbers away). An error is errno, read with fpgeterrno: the calls here are the kernel's, not the
  C library's.
}
unit System.Internal.LinuxIo;

interface

{$REGION 'uses'}
uses
  BaseUnix,
  UnixType,
  System.SysUtils;
{$ENDREGION}

const
  O_CLOEXEC = $80000;
  O_NOFOLLOW = $20000;
  O_DIRECTORY = $10000;
  { only a place: nothing is opened, no FIFO waits }
  O_PATH = $200000;
  { openat and its like: from the current folder }
  AT_FDCWD = -100;
  { waits: what WaitIo came back for }
  WAIT_READY = 0;
  WAIT_STOPPED = 1;
  WAIT_LATE = 2;

type
  { a file or folder somebody else could have put there or could change }
  TLinuxTrust = (
    ltTrusted,
    { owned by neither root nor the user this process runs as }
    ltForeignOwner,
    { its group or everybody may write to it }
    ltWritable);

{ a file name as the kernel takes it }
function LinuxPath(const APath: string): RawByteString;

{ a pipe's two ends; False with fpgeterrno }
function MakePipe(out AReadEnd, AWriteEnd: cint): Boolean;
{ a number other threads raise to wake a wait; -1 with fpgeterrno }
function MakeSignal: cint;
procedure RaiseSignal(ASignal: cint);
{ back to not raised }
procedure ClearSignal(ASignal: cint);
{ ADescriptor, or a copy of it above 2 (then ADescriptor is closed) }
function AboveStandard(ADescriptor: cint): cint;
procedure CloseDescriptor(var ADescriptor: THandle);
{ reads and writes come back instead of waiting }
function SetNonBlocking(ADescriptor: cint): Boolean;

{ waits until AHandle has AEvents (POLLIN, POLLOUT) or has ended, ASignal (-1: none) is raised or ATimeoutMs is over
  (Cardinal(-1): never) }
function WaitIo(AHandle: cint; AEvents: cshort; ASignal: cint; ATimeoutMs: Cardinal): Integer;
{ write(2) to a pipe whose reader may be gone: the error is EPIPE and no SIGPIPE ends the program }
function WriteQuietly(AHandle: cint; ABuffer: Pointer; ACount: TSize): TSsize;

{ the permissions in AInfo let nobody but root and this process' user change what it is about }
function TrustOf(const AInfo: Stat): TLinuxTrust;
{ the folder is there, is no link, and TrustOf it is ltTrusted; else what is wrong with it, for a message.
  AStickyIsFine: one like /tmp too, where everybody may make files and nobody may take away another's }
function FolderProblem(const AFolder: string; AStickyIsFine: Boolean = False): string;
{ two names units ask Windows for }
function GetCurrentProcessId: Cardinal;
procedure OutputDebugString(AText: PChar);

{ for sockets and locks of this user's programs, with the / at the end: $XDG_RUNTIME_DIR/lumi/, /tmp/lumi-<user>/ without
  it. It need not be there, and in /tmp another may have made it: MakeFolders and FolderProblem }
function UserRuntimeFolder: string;
{ makes the folder and those above it that are missing, with AMode. False with fpgeterrno }
function MakeFolders(const AFolder: string; AMode: TMode): Boolean;
{ the lock of a file (flock), of one process: made if missing (0600), -1 with fpgeterrno; EWOULDBLOCK when another has
  it. LeaveFileLock leaves the file there, DropFileLock takes it away too: only who has the lock may, and who gets the
  lock of a file that was taken away meanwhile (TakeFileLock looks) begins anew, so that two never have it }
function TakeFileLock(const AFile: string; AWait: Boolean): cint;
procedure LeaveFileLock(var ALock: THandle);
procedure DropFileLock(var ALock: THandle; const AFile: string);

implementation

{$REGION 'uses'}
uses
  Syscall,
  System.Internal.OsApi;
{$ENDREGION}

const
  F_DUPFD_CLOEXEC = 1030;
  EFD_CLOEXEC = $80000;
  EFD_NONBLOCK = $800;

function LinuxPath(const APath: string): RawByteString;
begin
  Result := UTF8Encode(APath);
end;

function AboveStandard(ADescriptor: cint): cint;
begin
  Result := ADescriptor;
  if (ADescriptor < 0) or (ADescriptor > 2) then
    Exit;
  Result := fpFcntl(ADescriptor, F_DUPFD_CLOEXEC, 3);
  var Error := fpgeterrno;
  fpClose(ADescriptor);
  fpseterrno(Error);
end;

function MakePipe(out AReadEnd, AWriteEnd: cint): Boolean;
var
  Ends: array[0..1] of cint;
begin
  AReadEnd := -1;
  AWriteEnd := -1;
  if do_syscall(syscall_nr_pipe2, TSysParam(@Ends), O_CLOEXEC) <> 0 then
    Exit(False);
  AReadEnd := AboveStandard(Ends[0]);
  var Error := fpgeterrno;
  AWriteEnd := AboveStandard(Ends[1]);
  Result := (AReadEnd <> -1) and (AWriteEnd <> -1);
  if Result then
    Exit;
  if AWriteEnd = -1 then
    Error := fpgeterrno;
  if AReadEnd <> -1 then
    fpClose(AReadEnd);
  if AWriteEnd <> -1 then
    fpClose(AWriteEnd);
  AReadEnd := -1;
  AWriteEnd := -1;
  fpseterrno(Error);
end;

function MakeSignal: cint;
begin
  Result := AboveStandard(do_syscall(syscall_nr_eventfd2, 0, EFD_CLOEXEC or EFD_NONBLOCK));
end;

procedure RaiseSignal(ASignal: cint);
var
  One: QWord;
begin
  One := 1;
  { a full counter (EAGAIN) is raised already }
  while (fpWrite(ASignal, @One, SizeOf(One)) = -1) and (fpgeterrno = ESysEINTR) do;
end;

procedure ClearSignal(ASignal: cint);
var
  Count: QWord;
begin
  while (fpRead(ASignal, @Count, SizeOf(Count)) = -1) and (fpgeterrno = ESysEINTR) do;
end;

procedure CloseDescriptor(var ADescriptor: THandle);
begin
  { not again after EINTR: Linux has closed it, and the number may be another file's by now }
  if ADescriptor > 0 then
    fpClose(ADescriptor);
  ADescriptor := 0;
end;

function SetNonBlocking(ADescriptor: cint): Boolean;
begin
  var Flags := fpFcntl(ADescriptor, F_GETFL);
  Result := (Flags <> -1) and (fpFcntl(ADescriptor, F_SETFL, Flags or O_NONBLOCK) <> -1);
end;

function WaitIo(AHandle: cint; AEvents: cshort; ASignal: cint; ATimeoutMs: Cardinal): Integer;
var
  Waits: array[0..1] of TPollFd;
begin
  var Start := GetTickCount64;
  Waits[0].fd := AHandle;
  Waits[0].events := AEvents;
  { a negative one is passed over }
  Waits[1].fd := ASignal;
  Waits[1].events := POLLIN;
  while True do
  begin
    Waits[0].revents := 0;
    Waits[1].revents := 0;
    var Left: Int64 := -1;
    if ATimeoutMs <> Cardinal(-1) then
    begin
      Left := Int64(ATimeoutMs) - Int64(GetTickCount64 - Start);
      if Left < 0 then
        Left := 0
      else if Left > High(cint) then
        Left := High(cint);
    end;
    var Count := fpPoll(@Waits[0], 2, cint(Left));
    if Count > 0 then
      Exit(if Waits[1].revents <> 0 then WAIT_STOPPED else WAIT_READY);
    if (Count = 0) and (Left < High(cint)) then
      Exit(WAIT_LATE);
    { a wait that cannot be (EINVAL, ENOMEM) says so in the read or write that follows }
    if (Count < 0) and (fpgeterrno <> ESysEINTR) then
      Exit(WAIT_READY);
  end;
end;

function WriteQuietly(AHandle: cint; ABuffer: Pointer; ACount: TSize): TSsize;
var
  Pipe, Before, Pending: TSigSet;
  NoTime: TTimeSpec;
begin
  { SIGPIPE goes to the thread that writes: kept back in this one, and taken if the write raised it }
  fpSigEmptySet(Pipe);
  fpSigAddSet(Pipe, SIGPIPE);
  fpSigEmptySet(Pending);
  fpSigPending(Pending);
  var WasPending := fpSigIsMember(Pending, SIGPIPE) = 1;
  fpSigProcMask(SIG_BLOCK, @Pipe, @Before);
  repeat
    Result := fpWrite(AHandle, PAnsiChar(ABuffer), ACount);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
  var Error := fpgeterrno;
  if (Result = -1) and (Error = ESysEPIPE) and not WasPending then
  begin
    NoTime.tv_sec := 0;
    NoTime.tv_nsec := 0;
    while (do_syscall(syscall_nr_rt_sigtimedwait, TSysParam(@Pipe), 0, TSysParam(@NoTime), 8) = -1) and
      (fpgeterrno = ESysEINTR) do;
  end;
  fpSigProcMask(SIG_SETMASK, @Before, nil);
  fpseterrno(Error);
end;

function TrustOf(const AInfo: Stat): TLinuxTrust;
begin
  if (AInfo.st_uid <> 0) and (AInfo.st_uid <> fpGetEUid) then
    Exit(ltForeignOwner);
  { an access list's entries are within its mask, which is what the group's bits are then }
  Result := if (AInfo.st_mode and &022) <> 0 then ltWritable else ltTrusted;
end;

resourcestring
  SFolderMissing = '%s: %s';
  SFolderOwner = '%s belongs to another user (%d)';
  SFolderWritable = 'Other users may write to %s';

function FolderProblem(const AFolder: string; AStickyIsFine: Boolean): string;
var
  Info: Stat;
begin
  { through the descriptor: what is looked at is what was opened, and a link is not followed }
  var Handle := fpOpen(PAnsiChar(LinuxPath(AFolder)), O_RDONLY or O_DIRECTORY or O_NOFOLLOW or O_CLOEXEC);
  if (Handle = -1) or (fpFStat(Handle, Info) <> 0) then
  begin
    Result := Format(LoadResString(@SFolderMissing), [AFolder, SysErrorMessage(fpgeterrno)]);
    if Handle <> -1 then
      fpClose(Handle);
    Exit;
  end;
  fpClose(Handle);
  case TrustOf(Info) of
    ltForeignOwner:
      Result := Format(LoadResString(@SFolderOwner), [AFolder, Info.st_uid]);
    ltWritable:
      Result := if AStickyIsFine and ((Info.st_mode and &1000) <> 0) then ''
        else Format(LoadResString(@SFolderWritable), [AFolder]);
  else
    Result := '';
  end;
end;

function GetCurrentProcessId: Cardinal;
begin
  Result := fpGetPid;
end;

procedure OutputDebugString(AText: PChar);
begin
  OsDebugOutput(AText);
end;

function UserRuntimeFolder: string;
begin
  Result := GetEnvironmentVariable('XDG_RUNTIME_DIR');
  if Result.StartsWith('/') then
    Result := IncludeTrailingPathDelimiter(Result) + 'lumi/'
  else
    Result := '/tmp/lumi-' + fpGetEUid.ToString + '/';
end;

{ the folder is there now. The mask of the process takes rights from a new one, also those others need: given again }
function MakeFolder(const AFolder: string; AMode: TMode): Boolean;
begin
  var Path := LinuxPath(AFolder);
  if fpMkDir(PAnsiChar(Path), AMode) = 0 then
    Result := fpChmod(PAnsiChar(Path), AMode) = 0
  else
    Result := fpgeterrno = ESysEEXIST;
end;

function MakeFolders(const AFolder: string; AMode: TMode): Boolean;
begin
  var Folder := ExcludeTrailingPathDelimiter(AFolder);
  if (Folder = '') or MakeFolder(Folder, AMode) then
    Exit(True);
  if fpgeterrno <> ESysENOENT then
    Exit(False);
  Result := MakeFolders(ExtractFileDir(Folder), AMode) and MakeFolder(Folder, AMode);
end;

const
  LOCK_EX = 2;
  LOCK_NB = 4;
  LOCK_UN = 8;

function IsStillThere(ALock: cint; const AFile: string): Boolean;
var
  Locked, Named: Stat;
begin
  Result := (fpFStat(ALock, Locked) = 0) and (fpLStat(PAnsiChar(LinuxPath(AFile)), Named) = 0) and
    (Locked.st_ino = Named.st_ino) and (Locked.st_dev = Named.st_dev);
end;

function TakeFileLock(const AFile: string; AWait: Boolean): cint;
begin
  repeat
    Result := AboveStandard(fpOpen(PAnsiChar(LinuxPath(AFile)), O_RDWR or O_CREAT or O_NOFOLLOW or O_CLOEXEC, &600));
    if Result = -1 then
      Exit;
    var Error: cint := 0;
    repeat
      if do_syscall(syscall_nr_flock, Result, if AWait then LOCK_EX else LOCK_EX or LOCK_NB) = 0 then
        Error := 0
      else
        Error := fpgeterrno;
    until Error <> ESysEINTR;
    if (Error = 0) and IsStillThere(Result, AFile) then
      Exit;
    fpClose(Result);
    Result := -1;
    fpseterrno(Error);
    if Error <> 0 then
      Exit;
  until False;
end;

procedure LeaveFileLock(var ALock: THandle);
begin
  { said and not left to the close: a process being started right now has a copy of the descriptor }
  if ALock > 0 then
    do_syscall(syscall_nr_flock, ALock, LOCK_UN);
  CloseDescriptor(ALock);
end;

procedure DropFileLock(var ALock: THandle; const AFile: string);
begin
  if ALock > 0 then
    fpUnlink(PAnsiChar(LinuxPath(AFile)));
  LeaveFileLock(ALock);
end;

end.
