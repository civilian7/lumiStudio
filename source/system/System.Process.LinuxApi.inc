{ System.Process on Linux, the ground of it: what the code of both systems calls, under the names Windows has for it.
  A process' handle is a pidfd: it stays that process' also when its number is given to another. }

const
  INVALID_HANDLE_VALUE = THandle(-1);
  WAIT_OBJECT_0 = 0;
  WAIT_TIMEOUT = 258;
  ERROR_BROKEN_PIPE = ESysEPIPE;
  ERROR_INVALID_HANDLE = ESysEBADF;
  ERROR_HANDLE_EOF = ESysENODATA;
  CP_UTF8 = 65001;
  { what a process that still runs has for an exit code }
  STILL_ACTIVE = 259;

  P_PIDFD = 3;
  WNOWAIT = $1000000;
  FD_CLOEXEC = 1;
  WEXITED = 4;
  CLD_EXITED = 1;
  syscall_nr_close_range = 436;
  CLOSE_RANGE_CLOEXEC = 4;
  F_SETPIPE_SZ = 1031;
  PR_SET_PDEATHSIG = 1;
  PR_SET_NO_NEW_PRIVS = 38;
  F_DUPFD_CLOEXEC = 1030;

  { a tree is the session its first process began, and that process' number names it. With this bit (above every number
    a process can have) the tree ends when its handle is closed: Windows' KILL_ON_JOB_CLOSE }
  TREE_ENDS_ON_CLOSE = 1 shl 30;

type
  DWORD = Cardinal;

function GetLastError: Cardinal;
begin
  Result := Cardinal(fpgeterrno);
end;

type
  { nobody inherits a pipe but the process it is a standard file of: nothing to say here }
  TSecurityAttributes = record
    nLength: Integer;
    bInheritHandle: Boolean;
  end;
  PSecurityAttributes = ^TSecurityAttributes;

function CreatePipe(var AReadEnd, AWriteEnd: THandle; ASecurity: PSecurityAttributes; ASize: Integer): Boolean;
var
  ReadEnd, WriteEnd: cint;
begin
  Result := MakePipe(ReadEnd, WriteEnd);
  if not Result then
    Exit;
  AReadEnd := ReadEnd;
  AWriteEnd := WriteEnd;
  { only a wish: a user has so much for all pipes }
  if ASize > 0 then
    fpFcntl(WriteEnd, F_SETPIPE_SZ, ASize);
end;

{ the end of a pipe that stays here: it never makes a thread wait where that cannot be stopped }
procedure KeepPipeEnd(AHandle: THandle);
begin
  if not SetNonBlocking(AHandle) then
    RaiseLastOSError;
end;

{ waits for something to read, or for AStop. At the end of the pipe False with ERROR_BROKEN_PIPE, as Windows }
function ReadFile(AFile: THandle; var ABuffer; ACount: DWORD; var ARead: DWORD; AStop: THandle): Boolean;
begin
  ARead := 0;
  while True do
  begin
    { asked before each read: one that writes without end would never let a stop through }
    if WaitIo(AFile, POLLIN, AStop, 0) = WAIT_STOPPED then
    begin
      fpseterrno(ERROR_BROKEN_PIPE);
      Exit(False);
    end;
    var Got := fpRead(AFile, @ABuffer, ACount);
    if Got > 0 then
    begin
      ARead := Got;
      Exit(True);
    end;
    if Got = 0 then
    begin
      fpseterrno(ERROR_BROKEN_PIPE);
      Exit(False);
    end;
    if fpgeterrno = ESysEAGAIN then
      WaitIo(AFile, POLLIN, AStop, Cardinal(-1))
    else if fpgeterrno <> ESysEINTR then
      Exit(False);
  end;
end;

{ writes some of it; waits for room, or for AStop }
function WriteFile(AFile: THandle; const ABuffer; ACount: DWORD; var AWritten: DWORD; AStop: THandle): Boolean;
begin
  AWritten := 0;
  while True do
  begin
    var Put := WriteQuietly(AFile, @ABuffer, ACount);
    if Put >= 0 then
    begin
      AWritten := Put;
      Exit(True);
    end;
    if fpgeterrno <> ESysEAGAIN then
      Exit(False);
    if WaitIo(AFile, POLLOUT, AStop, Cardinal(-1)) = WAIT_STOPPED then
    begin
      fpseterrno(ESysECANCELED);
      Exit(False);
    end;
  end;
end;

{ for a process' handle only }
function WaitForSingleObject(AProcess: THandle; ATimeoutMs: Cardinal): Cardinal;
begin
  Result := if WaitIo(AProcess, POLLIN, -1, ATimeoutMs) = WAIT_LATE then WAIT_TIMEOUT else WAIT_OBJECT_0;
end;

type
  { siginfo_t as waitid fills it: signal, error, code, -, process, user, status }
  TWaitInfo = array[0..31] of cint;

{ AOptions: WNOWAIT leaves the process to be asked again; without it its number is free for another from here on }
function WaitId(AProcess: THandle; AOptions: cint; out AInfo: TWaitInfo): Boolean;
begin
  FillChar(AInfo, SizeOf(AInfo), 0);
  repeat
    Result := do_syscall(syscall_nr_waitid, P_PIDFD, AProcess, TSysParam(@AInfo), WEXITED or WNOHANG or AOptions, 0) = 0;
  until Result or (fpgeterrno <> ESysEINTR);
end;

{ a process a signal ended has the code a shell gives: 128 and the signal's number }
function GetExitCodeProcess(AProcess: THandle; var ACode: DWORD): Boolean;
var
  Info: TWaitInfo;
begin
  Result := WaitId(AProcess, WNOWAIT, Info);
  if not Result then
    Exit;
  if Info[4] = 0 then
    ACode := STILL_ACTIVE
  else if Info[2] = CLD_EXITED then
    ACode := DWORD(Info[6])
  else
    ACode := DWORD(128 + Info[6]);
end;

function TerminateProcess(AProcess: THandle; ACode: Cardinal): Boolean;
begin
  Result := do_syscall(syscall_nr_pidfd_send_signal, AProcess, SIGKILL, 0, 0) = 0;
end;

function GetACP: Cardinal;
begin
  Result := DefaultSystemCodePage;
end;

function GetOEMCP: Cardinal;
begin
  Result := DefaultSystemCodePage;
end;

function DecodeWithCodePage(ACodePage: Cardinal; const ABytes: TBytes; AOffset, ASize: Integer): string;
begin
  { what is no UTF-8 becomes U+FFFD; no error }
  if ACodePage = CP_UTF8 then
    Exit(UTF8ArrayToString(Copy(ABytes, AOffset, ASize)));
  try
    var Encoding := autofree TEncoding.GetEncoding(ACodePage);
    Result := Encoding.GetString(ABytes, AOffset, ASize);
  except
    { no such encoding on this machine: byte by byte, which cannot fail }
    SetLength(Result, ASize);
    for var I := 0 to ASize - 1 do
      Result[I + 1] := WideChar(ABytes[AOffset + I]);
  end;
end;

{ names of variables and programs: A and a are two }
function SameEnvName(const AFirst, ASecond: string): Boolean;
begin
  Result := AFirst = ASecond;
end;
