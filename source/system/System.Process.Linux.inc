{ System.Process on Linux: starting a process, its tree, and /proc.

  A tree is a session (setsid): a process started here begins one unless it is shown (ShowWindow: then it keeps our
  terminal and has no tree). What it starts is in the session until it leaves it itself (a daemon does); one that left
  is found as long as the one that started it still runs.

  Every process is started by one thread of this unit. The kernel ends a child together with the thread that made it
  (PR_SET_PDEATHSIG, for KillOnParentExit), so that thread has to live as long as the program. It also takes the exit
  of processes nobody waits for any more; else each would stay in the process table until the program ends. }

var
  UnixEnviron: PPAnsiChar; external name 'environ';

{ ---- /proc ---- }

type
  TProcStat = record
    Name: RawByteString;
    State: AnsiChar;
    Parent, Session: Cardinal;
    { in ticks since the machine began }
    Started: Int64;
  end;

function ReadProcFile(const APath: RawByteString; out AText: RawByteString): Boolean;
const
  BlockSize = 4096;
begin
  AText := '';
  var Handle: cint;
  repeat
    Handle := fpOpen(PAnsiChar(APath), O_RDONLY or O_CLOEXEC);
  until (Handle <> -1) or (fpgeterrno <> ESysEINTR);
  if Handle = -1 then
    Exit(False);
  var Total := 0;
  var Got: TSsize;
  repeat
    SetLength(AText, Total + BlockSize);
    Got := fpRead(Handle, @AText[Total + 1], BlockSize);
    if Got > 0 then
      Inc(Total, Got);
  until (Got = 0) or ((Got < 0) and (fpgeterrno <> ESysEINTR));
  fpClose(Handle);
  SetLength(AText, Total);
  { a process that ended meanwhile: ESRCH }
  Result := Got = 0;
end;

function ProcPath(APid: Cardinal; const AFile: RawByteString): RawByteString;
begin
  Result := '/proc/' + UTF8Encode(APid.ToString) + '/' + AFile;
end;

function ReadProcStat(APid: Cardinal; out AStat: TProcStat): Boolean;
var
  Text: RawByteString;
begin
  AStat := Default(TProcStat);
  if not ReadProcFile(ProcPath(APid, 'stat'), Text) then
    Exit(False);
  { number (name) state parent group session ...: a name may have blanks and brackets in it }
  var Opened := Pos(AnsiString('('), Text);
  var Closed := Length(Text);
  while (Closed > Opened) and (Text[Closed] <> ')') do
    Dec(Closed);
  if (Opened = 0) or (Closed = Opened) then
    Exit(False);
  AStat.Name := Copy(Text, Opened + 1, Closed - Opened - 1);
  var Fields := string(Copy(Text, Closed + 2, MaxInt)).Split([' ']);
  if (Length(Fields) < 20) or (Fields[0] = '') then
    Exit(False);
  AStat.State := AnsiChar(Fields[0][1]);
  AStat.Parent := StrToIntDef(Fields[1], 0);
  AStat.Session := StrToIntDef(Fields[3], 0);
  AStat.Started := StrToInt64Def(Fields[19], 0);
  Result := True;
end;

{ ended, only its exit code is still there }
function IsOver(const AStat: TProcStat): Boolean;
begin
  Result := CharInSet(AStat.State, ['Z', 'X', 'x']);
end;

function ProcPids: TArray<Cardinal>;
begin
  Result := nil;
  var Folder := fpOpenDir(PAnsiChar('/proc'));
  if Folder = nil then
    Exit;
  try
    var Count := 0;
    SetLength(Result, 256);
    while True do
    begin
      var Entry := fpReadDir(Folder^);
      if Entry = nil then
        Break;
      var Pid := StrToIntDef(string(AnsiString(PAnsiChar(@Entry^.d_name[0]))), 0);
      if Pid <= 0 then
        Continue;
      if Count = Length(Result) then
        SetLength(Result, Count * 2);
      Result[Count] := Pid;
      Inc(Count);
    end;
    SetLength(Result, Count);
  finally
    fpCloseDir(Folder^);
  end;
end;

{ 0 and what is no process' number would mean a whole group to kill(2) }
function IsPid(APid: Cardinal): Boolean;
begin
  Result := (APid > 0) and (APid <= Cardinal(High(cint)));
end;

function PidIsAlive(APid: Cardinal): Boolean;
var
  Info: TProcStat;
begin
  if not IsPid(APid) then
    Exit(False);
  if ReadProcStat(APid, Info) then
    Exit(not IsOver(Info));
  { /proc may hide the processes of others }
  Result := (fpKill(APid, 0) = 0) or (fpgeterrno = ESysEPERM);
end;

function IsCreatedAfter(APid, AParentPid: Cardinal): Boolean;
var
  Child, Parent: TProcStat;
begin
  Result := not ReadProcStat(APid, Child) or not ReadProcStat(AParentPid, Parent) or (Child.Started >= Parent.Started);
end;

{ SIGKILL to that process and to no other that has got its number since }
function KillSame(APid: Cardinal; AStarted: Int64): Boolean;
var
  Info: TProcStat;
begin
  Result := False;
  var Handle := do_syscall(syscall_nr_pidfd_open, APid, 0);
  if Handle < 0 then
    Exit;
  if ReadProcStat(APid, Info) and (Info.Started = AStarted) and not IsOver(Info) then
    Result := do_syscall(syscall_nr_pidfd_send_signal, Handle, SIGKILL, 0, 0) = 0;
  fpClose(Handle);
end;

{ the processes of the tree that run: those of the session ATree, and what they and ATree itself started }
function KillTreeMembers(ATree: Cardinal; AOnlyLook: Boolean): Integer;
begin
  Result := 0;
  var Pids := ProcPids;
  var Infos: TArray<TProcStat>;
  SetLength(Infos, Length(Pids));
  for var I := 0 to High(Pids) do
    if not ReadProcStat(Pids[I], Infos[I]) then
      Pids[I] := 0;
  var InTree := autofree TDictionary<Cardinal, Boolean>.Create;
  InTree.Add(ATree, True);
  var Found: Boolean;
  repeat
    Found := False;
    for var I := 0 to High(Pids) do
      if (Pids[I] <> 0) and not InTree.ContainsKey(Pids[I]) and
        ((Infos[I].Session = ATree) or InTree.ContainsKey(Infos[I].Parent)) then
      begin
        InTree.Add(Pids[I], True);
        Found := True;
      end;
  until not Found;
  for var I := 0 to High(Pids) do
    if (Pids[I] <> 0) and not IsOver(Infos[I]) and InTree.ContainsKey(Pids[I]) then
    begin
      Inc(Result);
      if not AOnlyLook then
        KillSame(Pids[I], Infos[I].Started);
    end;
end;

{ ends the tree. While the first process' handle is open its number is no other's, also when it has ended }
function KillTreeOf(AJob: THandle): Boolean;
begin
  var Tree := Cardinal(AJob and not TREE_ENDS_ON_CLOSE);
  Result := KillTreeMembers(Tree, False) > 0;
  { what one of them started just before it ended is found on another look }
  if Result then
    for var I := 1 to 20 do
    begin
      if KillTreeMembers(Tree, False) = 0 then
        Break;
      Sleep(I);
    end;
end;

function JobHasActiveProcess(AJob: THandle): Boolean;
begin
  Result := (AJob <> 0) and (KillTreeMembers(Cardinal(AJob and not TREE_ENDS_ON_CLOSE), True) > 0);
end;

{ ---- the thread that starts processes ---- }

type
  { what the new process needs until it is the other program: made before, as it cannot allocate }
  TStartPlan = record
    Path, Folder: PAnsiChar;
    Arguments, Environment: PPAnsiChar;
    HasFiles, NewSession, EndsWithUs, KeepsRights: Boolean;
    Files: array[0..2] of cint;
    { what is to be its descriptor 3, 0: none }
    Extra: cint;
    Status: cint;
    Parent, HighestFile: cint;
  end;

  TStartRequest = class
  public
    Plan: TStartPlan;
    Pid, Error: cint;
    Handle: THandle;
    Done: TEvent;
    constructor Create;
    destructor Destroy; override;
  end;

  TProcHost = class(TThread)
  strict private
    FLock: TCriticalSection;
    FRequests: TQueue<TStartRequest>;
    { handles of processes whose exit nobody asks for }
    FLeft: TList<THandle>;
    FWake: cint;
    FOwner: cint;
    procedure StartOne(ARequest: TStartRequest);
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start(ARequest: TStartRequest); reintroduce;
    procedure Leave(AHandle: THandle);
    procedure Finish;
    property Owner: cint read FOwner;
  end;

var
  HostLock: TCriticalSection;
  HostThread: TProcHost;
  { the trees that end with this program, whoever forgets to free them (on Windows the kernel closes their handles) }
  OwnTrees: TList<THandle>;

constructor TStartRequest.Create;
begin
  inherited Create;
  Done := TEvent.Create(nil, True, False, '');
end;

destructor TStartRequest.Destroy;
begin
  Done.Free;
  inherited;
end;

{$PUSH}{$Q-}{$R-}{$S-}
{ in the new process, a copy of this one with one thread: only calls to the kernel. Locks of the memory manager may be
  held by threads that are not here }
procedure BecomeProgram(const APlan: TStartPlan);
var
  Action: SigActionRec;
  None: TSigSet;
  Error, Status: cint;
begin
  Status := APlan.Status;
  { an ignored signal would stay ignored in the program }
  FillChar(Action, SizeOf(Action), 0);
  for var Number := 1 to 64 do
    if (Number <> SIGKILL) and (Number <> SIGSTOP) then
      fpSigAction(Number, @Action, nil);
  Error := 0;
  if APlan.NewSession and (fpSetSid = -1) then
    Error := fpgeterrno;
  if (Error = 0) and APlan.EndsWithUs then
  begin
    if do_syscall(syscall_nr_prctl, PR_SET_PDEATHSIG, SIGKILL) <> 0 then
      Error := fpgeterrno
    { we ended before that was said }
    else if fpGetPPid <> APlan.Parent then
      fpExit(127);
  end;
  if (Error = 0) and (APlan.Folder <> nil) and (fpChdir(APlan.Folder) <> 0) then
    Error := fpgeterrno;
  if APlan.HasFiles then
    for var I := 0 to 2 do
      if (Error = 0) and (APlan.Files[I] > 2) and (fpDup2(APlan.Files[I], I) = -1) then
        Error := fpgeterrno;
  if (Error = 0) and (APlan.Extra > 2) and (APlan.Extra <> CHILD_EXTRA_FILE) then
  begin
    { the way to say what went wrong may have that number }
    if Status = CHILD_EXTRA_FILE then
    begin
      Status := fpFcntl(Status, F_DUPFD_CLOEXEC, CHILD_EXTRA_FILE + 1);
      if Status = -1 then
        fpExit(127);
    end;
    if fpDup2(APlan.Extra, CHILD_EXTRA_FILE) = -1 then
      Error := fpgeterrno;
  end;
  if (Error = 0) and not APlan.KeepsRights and (do_syscall(syscall_nr_prctl, PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) <> 0) then
    Error := fpgeterrno;
  if Error = 0 then
  begin
    { nothing else is inherited, however it was opened }
    if do_syscall(syscall_nr_close_range, 3, High(cuint), CLOSE_RANGE_CLOEXEC) <> 0 then
      for var I := 3 to APlan.HighestFile do
        fpFcntl(I, F_SETFD, FD_CLOEXEC);
    if APlan.Extra > 2 then
      fpFcntl(CHILD_EXTRA_FILE, F_SETFD, 0);
    fpSigEmptySet(None);
    fpSigProcMask(SIG_SETMASK, @None, nil);
    fpExecve(APlan.Path, APlan.Arguments, APlan.Environment);
    Error := fpgeterrno;
  end;
  fpWrite(Status, @Error, SizeOf(Error));
  fpExit(127);
end;
{$POP}

constructor TProcHost.Create;
begin
  FLock := TCriticalSection.Create;
  FRequests := TQueue<TStartRequest>.Create;
  FLeft := TList<THandle>.Create;
  FOwner := fpGetPid;
  FWake := MakeSignal;
  if FWake = -1 then
    RaiseLastOSError;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TProcHost.Destroy;
begin
  inherited;
  if FLeft <> nil then
    for var Handle in FLeft do
      fpClose(Handle);
  FLeft.Free;
  FRequests.Free;
  FLock.Free;
  if FWake > 0 then
    fpClose(FWake);
end;

procedure TProcHost.Finish;
begin
  Terminate;
  RaiseSignal(FWake);
  WaitFor;
end;

procedure TProcHost.Start(ARequest: TStartRequest);
begin
  FLock.Enter;
  try
    FRequests.Enqueue(ARequest);
  finally
    FLock.Leave;
  end;
  RaiseSignal(FWake);
  ARequest.Done.WaitFor(INFINITE);
end;

procedure TProcHost.Leave(AHandle: THandle);
begin
  FLock.Enter;
  try
    FLeft.Add(AHandle);
  finally
    FLock.Leave;
  end;
  RaiseSignal(FWake);
end;

procedure TProcHost.StartOne(ARequest: TStartRequest);
var
  All, Before: TSigSet;
  ReadEnd, WriteEnd, Error: cint;
begin
  if not MakePipe(ReadEnd, WriteEnd) then
  begin
    ARequest.Error := fpgeterrno;
    Exit;
  end;
  ARequest.Plan.Status := WriteEnd;
  ARequest.Plan.Parent := FOwner;
  { a signal handler of ours must not run in the copy }
  fpSigFillSet(All);
  fpSigProcMask(SIG_SETMASK, @All, @Before);
  var Pid := fpFork;
  if Pid = 0 then
    BecomeProgram(ARequest.Plan);
  Error := fpgeterrno;
  fpSigProcMask(SIG_SETMASK, @Before, nil);
  fpClose(WriteEnd);
  if Pid = -1 then
  begin
    fpClose(ReadEnd);
    ARequest.Error := Error;
    Exit;
  end;
  { nothing comes when the program runs: its copy of the pipe was closed by execve }
  Error := 0;
  var Got: TSsize;
  repeat
    Got := fpRead(ReadEnd, @Error, SizeOf(Error));
  until (Got <> -1) or (fpgeterrno <> ESysEINTR);
  fpClose(ReadEnd);
  var Handle: cint := -1;
  if Got = 0 then
  begin
    Handle := AboveStandard(do_syscall(syscall_nr_pidfd_open, Pid, 0));
    if Handle = -1 then
      Error := fpgeterrno;
  end
  else if Error = 0 then
    Error := ESysEIO;
  if Handle <> -1 then
  begin
    ARequest.Pid := Pid;
    ARequest.Handle := Handle;
    Exit;
  end;
  ARequest.Error := Error;
  { it ran and there is no handle to it: a kernel without pidfd (before 5.3), or no descriptor is left }
  fpKill(Pid, SIGKILL);
  var Status: cint;
  while (fpWaitPid(Pid, Status, 0) = -1) and (fpgeterrno = ESysEINTR) do;
end;

procedure TProcHost.Execute;
var
  Waits: TArray<TPollFd>;
  Info: TWaitInfo;
begin
  NameThreadForDebugging('process host');
  while not Terminated do
  begin
    FLock.Enter;
    try
      SetLength(Waits, FLeft.Count + 1);
      for var I := 0 to FLeft.Count - 1 do
      begin
        Waits[I + 1].fd := FLeft[I];
        Waits[I + 1].events := POLLIN;
        Waits[I + 1].revents := 0;
      end;
    finally
      FLock.Leave;
    end;
    Waits[0].fd := FWake;
    Waits[0].events := POLLIN;
    Waits[0].revents := 0;
    if (fpPoll(@Waits[0], Length(Waits), -1) = -1) and (fpgeterrno <> ESysEINTR) then
      Sleep(10);
    ClearSignal(FWake);
    for var I := High(Waits) downto 1 do
      if (Waits[I].revents <> 0) and (WaitId(Waits[I].fd, 0, Info) or (fpgeterrno <> ESysEAGAIN)) then
      begin
        FLock.Enter;
        try
          FLeft.Remove(Waits[I].fd);
        finally
          FLock.Leave;
        end;
        fpClose(Waits[I].fd);
      end;
    while True do
    begin
      var Request: TStartRequest := nil;
      FLock.Enter;
      try
        if FRequests.Count > 0 then
          Request := FRequests.Dequeue;
      finally
        FLock.Leave;
      end;
      if Request = nil then
        Break;
      try
        StartOne(Request);
      finally
        { the one who asked frees it from here on }
        Request.Done.SetEvent;
      end;
    end;
  end;
end;

function Host: TProcHost;
var
  Action: SigActionRec;
begin
  HostLock.Enter;
  try
    { a copy of the program made with fork has no such thread: the object is the parent's and stays as it is }
    if (HostThread <> nil) and (HostThread.Owner <> fpGetPid) then
      HostThread := nil;
    if HostThread = nil then
    begin
      { ignored (whoever started us may have left it so), the kernel drops our children's exit codes }
      if (fpSigAction(SIGCHLD, nil, @Action) = 0) and (PPointer(@Action)^ = Pointer(SIG_IGN)) then
        fpSignal(SIGCHLD, SignalHandler(SIG_DFL));
      HostThread := TProcHost.Create;
    end;
    Result := HostThread;
  finally
    HostLock.Leave;
  end;
end;

{ ---- handles ---- }

{ the tree outlives us from here on }
procedure ReleaseTree(var AJob: THandle);
begin
  if (AJob and TREE_ENDS_ON_CLOSE) = 0 then
    Exit;
  HostLock.Enter;
  try
    OwnTrees.Remove(AJob);
  finally
    HostLock.Leave;
  end;
  AJob := AJob and not TREE_ENDS_ON_CLOSE;
end;

procedure StartHost;
begin
  HostLock := TCriticalSection.Create;
  OwnTrees := TList<THandle>.Create;
end;

procedure StopHost;
begin
  if (HostThread <> nil) and (HostThread.Owner = fpGetPid) then
  begin
    for var Tree in OwnTrees do
      KillTreeOf(Tree);
    HostThread.Finish;
    HostThread.Free;
  end;
  HostThread := nil;
  FreeAndNil(OwnTrees);
  FreeAndNil(HostLock);
end;


function TerminateJobObject(AJob: THandle; ACode: Cardinal): Boolean;
begin
  Result := KillTreeOf(AJob);
end;

{ the tree before its first process: from the moment that one's exit is taken its number may be another's }
procedure CloseTree(var AProcess, AJob: THandle);
var
  Info: TWaitInfo;
begin
  if (AJob and TREE_ENDS_ON_CLOSE) <> 0 then
  begin
    KillTreeOf(AJob);
    ReleaseTree(AJob);
  end;
  AJob := 0;
  if AProcess <= 0 then
    Exit;
  { still running, or just killed: its exit is taken when it comes }
  if WaitId(AProcess, 0, Info) and (Info[4] = 0) then
    Host.Leave(AProcess)
  else
    fpClose(AProcess);
  AProcess := 0;
end;

procedure CloseIfOpen(var AHandle: THandle);
begin
  CloseDescriptor(AHandle);
end;

function OpenNulDevice: THandle;
begin
  Result := AboveStandard(fpOpen(PAnsiChar('/dev/null'), O_RDWR or O_CLOEXEC));
  if Result = -1 then
    Result := 0;
end;

{ ---- starting ---- }

function IsProgram(const APath: string): Boolean;
var
  Info: Stat;
begin
  var Name := LinuxPath(APath);
  Result := (fpStat(PAnsiChar(Name), Info) = 0) and fpS_ISREG(Info.st_mode) and (fpAccess(PAnsiChar(Name), X_OK) = 0);
end;

{ the program's own folder and the PATH's. As on Windows here, no place that depends on the current folder }
function FindInPath(const AName: string): string;
begin
  Result := '';
  if AName.Trim = '' then
    Exit;
  if Pos('/', AName) > 0 then
  begin
    var Full := ExpandFileName(AName);
    Exit(if IsProgram(Full) then Full else '');
  end;
  var Folders: TArray<string> := [ExtractFileDir(ParamStr(0))];
  Folders := Folders + GetEnvironmentVariable('PATH').Split([':'], TStringSplitOptions.ExcludeEmpty);
  for var Folder in Folders do
    if Folder.StartsWith('/') and IsProgram(IncludeTrailingPathDelimiter(Folder) + AName) then
      Exit(IncludeTrailingPathDelimiter(Folder) + AName);
end;

{ the environment of the new process: ours with AEnv over it, or AEnv alone }
function BuildEnvironment(const AEnv: TArray<string>; AReplace: Boolean): TArray<RawByteString>;
begin
  Result := nil;
  if not AReplace then
  begin
    { byte for byte: a value need not be UTF-8 }
    var Entry := UnixEnviron;
    while (Entry <> nil) and (Entry^ <> nil) do
    begin
      var Text: RawByteString := Entry^;
      var Name := EnvNameOf(string(UTF8String(Text)));
      var IsReplaced := False;
      for var Ours in AEnv do
        IsReplaced := IsReplaced or SameEnvName(EnvNameOf(Ours), Name);
      if not IsReplaced then
        Result := Result + [Text];
      Inc(Entry);
    end;
  end;
  for var I := 0 to High(AEnv) do
  begin
    { of two with one name the later }
    var IsReplaced := False;
    for var J := I + 1 to High(AEnv) do
      IsReplaced := IsReplaced or SameEnvName(EnvNameOf(AEnv[J]), EnvNameOf(AEnv[I]));
    if not IsReplaced then
      Result := Result + [UTF8Encode(AEnv[I])];
  end;
end;

function PointersTo(const ATexts: TArray<RawByteString>): TArray<PAnsiChar>;
begin
  SetLength(Result, Length(ATexts) + 1);
  for var I := 0 to High(ATexts) do
    Result[I] := PAnsiChar(ATexts[I]);
  Result[High(Result)] := nil;
end;

function SpawnProcess(var ASpawn: TProcSpawn): Boolean;
begin
  Result := False;
  ASpawn.ErrorText := '';
  ASpawn.InJob := False;
  ASpawn.Job := 0;
  ASpawn.Pid := 0;
  ASpawn.Process := 0;
  ASpawn.Thread := 0;

  { a #0 would cut the text there without a word }
  if (Pos(#0, ASpawn.CmdLine) > 0) or (Pos(#0, ASpawn.Options.WorkDir) > 0) or
    (Pos(#0, string.Join('', ASpawn.Options.Env)) > 0) then
  begin
    ASpawn.ErrorText := SRes(@SProcessCreateProcessFailed, [SysErrorMessage(ESysEINVAL)]);
    Exit;
  end;
  { the first text of a command line has rules of its own that a file name with a quote in it does not survive }
  var Words := Copy(TCommandLine.SplitArgs('- ' + ASpawn.CmdLine), 1, MaxInt);
  var Path := if Length(Words) > 0 then FindInPath(Words[0]) else '';
  if Path = '' then
  begin
    var Reason := if (Length(Words) > 0) and (Pos('/', Words[0]) > 0) and FileExists(Words[0]) then ESysEACCES else ESysENOENT;
    ASpawn.ErrorText := SRes(@SProcessCreateProcessFailed, [SysErrorMessage(Reason)]);
    Exit;
  end;

  var Arguments: TArray<RawByteString>;
  SetLength(Arguments, Length(Words));
  for var I := 0 to High(Words) do
    Arguments[I] := UTF8Encode(Words[I]);
  var ArgumentPointers := PointersTo(Arguments);
  var Environment := BuildEnvironment(ASpawn.Options.Env, ASpawn.Options.ReplaceEnv);
  var EnvironmentPointers := PointersTo(Environment);
  var PathText := LinuxPath(Path);
  var FolderText := LinuxPath(ASpawn.Options.WorkDir);

  var Request := autofree TStartRequest.Create;
  Request.Plan.Path := PAnsiChar(PathText);
  Request.Plan.Folder := if FolderText <> '' then PAnsiChar(FolderText) else nil;
  Request.Plan.Arguments := @ArgumentPointers[0];
  Request.Plan.Environment := @EnvironmentPointers[0];
  Request.Plan.HasFiles := ASpawn.Redirect;
  Request.Plan.Files[0] := ASpawn.StdIn;
  Request.Plan.Files[1] := ASpawn.StdOut;
  Request.Plan.Files[2] := ASpawn.StdErr;
  Request.Plan.NewSession := not ASpawn.Options.ShowWindow;
  Request.Plan.EndsWithUs := ASpawn.Options.KillOnParentExit;
  Request.Plan.KeepsRights := not ASpawn.NoNewRights;
  Request.Plan.Extra := ASpawn.Extra;
  var Limit: TRLimit;
  Request.Plan.HighestFile := if (fpGetRLimit(RLIMIT_NOFILE, @Limit) = 0) and (Limit.rlim_cur < 65536) then
    cint(Limit.rlim_cur) else 65536;
  Host.Start(Request);
  if Request.Handle = 0 then
  begin
    ASpawn.ErrorText := SRes(@SProcessCreateProcessFailed, [SysErrorMessage(Request.Error)]);
    Exit;
  end;
  ASpawn.Pid := Request.Pid;
  ASpawn.Process := Request.Handle;
  if Request.Plan.NewSession then
  begin
    ASpawn.InJob := True;
    ASpawn.Job := Request.Pid;
    if ASpawn.Options.KillOnParentExit then
    begin
      ASpawn.Job := ASpawn.Job or TREE_ENDS_ON_CLOSE;
      HostLock.Enter;
      try
        OwnTrees.Add(ASpawn.Job);
      finally
        HostLock.Leave;
      end;
    end;
  end;
  Result := True;
end;

procedure KillSpawnTree(const ASpawn: TProcSpawn);
begin
  if ASpawn.InJob then
    KillTreeOf(ASpawn.Job)
  else
    KillTreeMembers(ASpawn.Pid, False);
end;

function DrainPipeOnce(APipe: THandle; var AOpen: Boolean; const ABuf: TBytes; AStream: TStream): Integer;
begin
  Result := 0;
  var Got := fpRead(APipe, @ABuf[0], Length(ABuf));
  if Got > 0 then
  begin
    AStream.Write(ABuf[0], Got);
    Result := Got;
  end
  else if (Got = 0) or ((fpgeterrno <> ESysEAGAIN) and (fpgeterrno <> ESysEINTR)) then
    AOpen := False;
end;

{ ---- the list ---- }

function LinkOf(const APath: RawByteString): string;
const
  Deleted = ' (deleted)';
var
  Target: array[0..4095] of AnsiChar;
begin
  Result := '';
  var Count := fpReadLink(PAnsiChar(APath), @Target[0], SizeOf(Target));
  if Count <= 0 then
    Exit;
  var Text: RawByteString;
  SetString(Text, PAnsiChar(@Target[0]), Count);
  Result := string(UTF8String(Text));
  if Result.EndsWith(Deleted) then
    SetLength(Result, Length(Result) - Length(Deleted));
end;

function BeginsWith(const AText, ABeginning: RawByteString): Boolean;
begin
  Result := (Length(AText) >= Length(ABeginning)) and
    CompareMem(PAnsiChar(AText), PAnsiChar(ABeginning), Length(ABeginning));
end;

{ the kernel keeps fifteen bytes of a name: the whole one is in the program's path or its first argument }
function WholeName(APid: Cardinal; const AName: RawByteString; const APath: string): string;
var
  Line: RawByteString;
begin
  Result := string(UTF8String(AName));
  if Length(AName) < 15 then
    Exit;
  if BeginsWith(UTF8Encode(ExtractFileName(APath)), AName) then
    Exit(ExtractFileName(APath));
  if not ReadProcFile(ProcPath(APid, 'cmdline'), Line) then
    Exit;
  var First: RawByteString := PAnsiChar(Line);
  var Name := ExtractFileName(string(UTF8String(First)));
  if BeginsWith(UTF8Encode(Name), AName) then
    Result := Name;
end;

function ListProcesses(APidFilter: Cardinal; const ANameFilter: string; AWithPath: Boolean): TArray<TProcInfo>;
var
  Info: TProcStat;
begin
  Result := nil;
  var Pids := if APidFilter <> 0 then TArray<Cardinal>.Create(APidFilter) else ProcPids;
  SetLength(Result, Length(Pids));
  var Count := 0;
  for var Pid in Pids do
  begin
    if not IsPid(Pid) or not ReadProcStat(Pid, Info) or IsOver(Info) then
      Continue;
    var Item := Default(TProcInfo);
    var Path := LinkOf(ProcPath(Pid, 'exe'));
    Item.Pid := Pid;
    Item.ParentPid := Info.Parent;
    Item.Name := WholeName(Pid, Info.Name, Path);
    if (ANameFilter <> '') and (Item.Name <> ANameFilter) then
      Continue;
    if AWithPath then
    begin
      { '' for the kernel's own and for others' processes }
      Item.Path := Path;
      Item.SessionId := Info.Session;
    end;
    Result[Count] := Item;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;
