program pipetest;
{ System.Ipc.Pipe on Linux. As root it also asks as another user (setresuid in a child) }
uses
  cthreads, cwstring, BaseUnix, Unix, UnixType, Syscall, System.SysUtils, System.Classes, System.SyncObjs, System.Ipc.Pipe, System.Internal.LinuxIo;
function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';
var
  Failures: Integer;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
function ModeOfFile(const AFile: string): Integer;
var Info: Stat;
begin
  Result := if fpLStat(PAnsiChar(UTF8Encode(AFile)), Info) = 0 then Info.st_mode and &7777 else -1;
end;
{ a process that starts the program again with a mode }
function Again(const AMode: string): Integer;
var Status: cint;
begin
  Flush(Output);
  var Pid := fpFork;
  if Pid = 0 then
  begin
    var Name: RawByteString := UTF8Encode(ParamStr(0)); var Mode: RawByteString := UTF8Encode(AMode);
    var Args: array[0..2] of PAnsiChar; Args[0] := PAnsiChar(Name); Args[1] := PAnsiChar(Mode); Args[2] := nil;
    fpExecve(PAnsiChar(Name), PPAnsiChar(@Args[0]), envp);
    fpExit(99);
  end;
  while (fpWaitPid(Pid, Status, 0) = -1) and (fpgeterrno = ESysEINTR) do;
  Result := if wifexited(Status) then wexitstatus(Status) else 128 + wtermsig(Status);
end;
function Ask(AClient: TIpcPipeClient; const AData: TBytes; out AAnswer: TBytes; ATimeout: Integer = 5000): Boolean;
begin
  var Came := autofree TEvent.Create(nil, True, False, '');
  var Got: TBytes := nil;
  AClient.OnMessage := procedure(const AText: TBytes) begin Got := AText; Came.SetEvent; end;
  Result := AClient.Send(AData) and (Came.WaitFor(ATimeout) = wrSignaled);
  AAnswer := Got; AClient.OnMessage := nil;
end;
procedure Role(const AMode: string);
begin
  if AMode.StartsWith('user:') then
  begin
    { another user: 0 = connected and answered, 1 = could not connect, 2 = connected and not answered }
    if (fpSetGid(65534) <> 0) or (fpSetUid(65534) <> 0) then Halt(50);
    var C := autofree TIpcPipeClient.Create(AMode.Substring(5));
    if not C.Connect(0) then begin WriteLn('   ', C.LastError); Halt(if C.ConnectError = ESysEACCES then 1 else 52); end;
    if C.ServerIsSameUser then Halt(51);
    var A: TBytes; Halt(if Ask(C, IpcTextToBytes('x'), A, 1000) then 0 else 2);
  end
  else if AMode = 'userserver' then
  begin
    if (fpSetGid(65534) <> 0) or (fpSetUid(65534) <> 0) then Halt(50);
    { /run/lumi is root's }
    setenv('LUMI_RUNTIME_DIR', '/run/lumi', 1);
    var S := autofree TIpcPipeServer.Create('pipetest.stranger');
    try S.Start; Halt(0); except on E: EIpcPipe do begin WriteLn('   ', E.Message); Halt(1); end; end;
  end
  else if AMode = 'second' then
  begin
    var S := autofree TIpcPipeServer.Create('pipetest.a');
    try S.Start; Halt(0); except on E: EIpcPipe do begin WriteLn('   ', E.Message); Halt(1); end; end;
  end
  else if AMode = 'dies' then
  begin
    var S := TIpcPipeServer.Create('pipetest.b'); S.Start; fpKill(fpGetPid, SIGKILL);
  end;
end;
{ the folder of the sockets is for other accounts too, whatever the mask of the program that makes it }
procedure FolderRights;
begin
  var Folder := '/tmp/pipetest-' + fpGetPid.ToString;
  var Mask := fpUmask(&077);
  Check(MakeFolders(Folder + '/in', &755), 'folders made');
  fpUmask(Mask);
  Check((ModeOfFile(Folder) and &777 = &755) and (ModeOfFile(Folder + '/in') and &777 = &755), 'their rights as asked for');
  RemoveDir(Folder + '/in'); RemoveDir(Folder);
end;
procedure Talk;
begin
  var S := TIpcPipeServer.Create('pipetest.a');
  var Left := 0; var Errors := 0;
  S.OnMessage := procedure(const AId: UInt64; const AData: TBytes) begin S.Send(AId, AData); end;
  S.OnDisconnect := procedure(const AId: UInt64) begin AtomicIncrement(Left); end;
  S.OnError := procedure(const AContext: string; const ACode: Cardinal; const AText: string) begin AtomicIncrement(Errors); end;
  S.Start; WriteLn('   ', S.FullName);
  Check(ModeOfFile(S.FullName) and &777 = &666, 'default: everybody');
  Check(ModeOfFile(ExtractFileDir(S.FullName)) and &022 = 0, 'folder: nobody else writes');
  Check(ModeOfFile(S.FullName + '.lock') and &777 = &600, 'lock file 0600');
  Check(Again('second') = 1, 'second server is refused');
  Check(FileExists(S.FullName), 'and leaves the first alone');
  var C := TIpcPipeClient.Create('pipetest.a');
  Check(C.Connect(1000), 'connects ' + C.LastError); Check(C.ServerIsSameUser, 'same user');
  var A: TBytes;
  Check(Ask(C, IpcTextToBytes('안녕'), A) and (IpcBytesToText(A) = '안녕'), 'answer');
  var Big: TBytes; SetLength(Big, 20 * 1024 * 1024); for var I := 0 to High(Big) do Big[I] := Byte(I * 31 shr 3);
  Check(Ask(C, Big, A) and (Length(A) = Length(Big)) and CompareMem(@A[0], @Big[0], Length(A)), '20 MB there and back');
  Check(not C.Send(TBytes(nil)), 'nothing is not sent');
  SetLength(Big, IPC_DEFAULT_MAX_MESSAGE + 1);
  Check(not Ask(C, Big, A, 1500), 'too long: no answer'); Check(S.LastError <> '', 'too long: said');
  Check(Ask(C, IpcTextToBytes('still'), A) and (IpcBytesToText(A) = 'still'), 'too long: connection lives');
  Check(S.ConnectionCount = 1, 'one connection');
  S.DisconnectClient(1); for var I := 1 to 100 do if C.Connected then Sleep(10);
  { the server counts it out in a thread of its own }
  for var I := 1 to 100 do if (S.ConnectionCount <> 0) or (Left <> 1) then Sleep(10);
  Check(not C.Connected and (S.ConnectionCount = 0) and (Left = 1), 'disconnected by the server');
  Check(C.Connect(1000), 'connects again');
  { leaves at once after writing }
  var Seen := 0; S.OnMessage := procedure(const AId: UInt64; const AData: TBytes) begin AtomicIncrement(Seen); end;
  for var I := 1 to 200 do begin var D := TIpcPipeClient.Create('pipetest.a'); if D.Connect(1000) then D.Send('bye'); D.Free; end;
  for var I := 1 to 200 do if Seen < 200 then Sleep(10);
  Check(Seen = 200, '200 that leave at once are read: ' + Seen.ToString);
  { stops itself in a callback }
  S.OnMessage := procedure(const AId: UInt64; const AData: TBytes) begin S.Stop; end;
  C.Send('stop'); for var I := 1 to 200 do if C.Connected or S.Active then Sleep(10);
  Check(not S.Active and not C.Connected, 'stop in a callback'); S.Stop;
  Check(not FileExists(S.FullName) and not FileExists(S.FullName + '.lock'), 'socket and lock are taken away'); Check(not C.Connect(0) and (C.ConnectError = ESysENOENT), 'nobody there: ' + C.LastError);
  S.Start; Check(C.Connect(1000), 'the same server again'); 
  { one that never reads }
  S.OnMessage := nil; S.SendTimeoutMs := 300; C.OnMessage := procedure(const AData: TBytes) begin Sleep(1500); end;
  SetLength(Big, 8 * 1024 * 1024); var Start := GetTickCount64; var Id: UInt64 := 0;
  for var I := 1 to 1000 do if S.Send(I, 'x') then begin Id := I; Break; end;
  Check(not S.Send(Id, Big) and (GetTickCount64 - Start < 1400), 'send that waits ends in time: ' + S.LastError);
  C.Free; S.Free;
end;
{ many take the lock of one file that each takes away: never two at a time }
procedure LockRace;
var
  Inside, Twice, Turns: Integer; Threads: array[1..8] of TThread;
begin
  Inside := 0; Twice := 0; Turns := 0; var Name := '/tmp/pipetest-lock-' + fpGetPid.ToString;
  for var I := 1 to High(Threads) do
  begin
    Threads[I] := TThread.CreateAnonymousThread(procedure
      begin
        for var J := 1 to 500 do
        begin
          var Lock: THandle := TakeFileLock(Name, True);
          if AtomicIncrement(Inside) <> 1 then AtomicIncrement(Twice);
          AtomicIncrement(Turns); AtomicDecrement(Inside);
          if J mod 3 = 0 then LeaveFileLock(Lock) else DropFileLock(Lock, Name);
        end;
      end);
    Threads[I].FreeOnTerminate := False; Threads[I].Start;
  end;
  for var I := 1 to High(Threads) do begin Threads[I].WaitFor; Threads[I].Free; end;
  Check((Turns = 4000) and (Twice = 0), Format('a lock taken away has one owner: %d turns, %d twice', [Turns, Twice]));
  fpUnlink(PAnsiChar(UTF8Encode(Name)));
end;
procedure Rights;
begin
  Check(Again('dies') = 137, 'server killed'); var Other := TIpcPipeServer.Create('pipetest.beside'); Other.Start;
  Check(FileExists(ExtractFileDir(Other.FullName) + '/pipetest.b'), 'one that was killed leaves its socket');
  TIpcPipeServer.RemoveLeftovers('pipetest.b');
  Check(not FileExists(ExtractFileDir(Other.FullName) + '/pipetest.b') and not FileExists(ExtractFileDir(Other.FullName) + '/pipetest.b.lock')
    and FileExists(Other.FullName) and FileExists(Other.FullName + '.lock'), 'taken away, and that of one that runs is not');
  Other.Free; LockRace;
  Check(Again('dies') = 137, 'server killed'); var S := TIpcPipeServer.Create('pipetest.b');
  Check(FileExists(S.FullName), 'left its socket'); S.SecuritySddl := 'D:(A;;GA;;;SY)(A;;GA;;;BA)(A;;GA;;;OW)S:(ML;;NWNR;;;HI)';
  S.OnMessage := procedure(const AId: UInt64; const AData: TBytes) begin S.Send(AId, AData); end;
  S.Start; Check(ModeOfFile(S.FullName) and &777 = &600, 'after a killed one, owner and administrators: 0600');
  if fpGetUid = 0 then
  begin
    Check(Again('user:pipetest.b') = 1, 'another user is kept out');
    { the mode forgotten: the peer is still looked at }
    fpChmod(PAnsiChar(UTF8Encode(S.FullName)), &666); Check(Again('user:pipetest.b') = 2, 'and by who it is');
    S.Stop; S.SecuritySddl := IPC_SDDL_AUTH_USERS; S.Start; Check(Again('user:pipetest.b') = 0, 'everybody: another user comes in');
    Check(Again('userserver') = 1, 'another user makes no name in /run/lumi');
  end;
  S.Stop;
  for var Sddl in ['D:(D;;GA;;;WD)', 'D:(A;;GA;;;S-1-5-21-1)', 'O:BAD:(A;;GA;;;SY)', 'x'] do
  begin
    var Refused := False; S.SecuritySddl := Sddl;
    try S.Start; except on ENotImplemented do Refused := True; end;
    Check(Refused and not S.Active, 'refused: ' + Sddl);
  end;
  S.Free;
  for var Name in ['a/b', '..', '', StringOfChar('x', 200)] do
  begin
    var Refused := False;
    try var T := autofree TIpcPipeServer.Create(Name); T.Start; except on EIpcPipe do Refused := True; end;
    Check(Refused, 'name refused: ' + Name.Substring(0, 20));
  end;
end;
procedure Folders;
begin
  var Folder := '/tmp/pipetest-' + fpGetPid.ToString; fpMkDir(PAnsiChar(UTF8Encode(Folder)), &777); fpChmod(PAnsiChar(UTF8Encode(Folder)), &777);
  setenv('LUMI_RUNTIME_DIR', PAnsiChar(UTF8Encode(Folder)), 1);
  var Refused := False; var S := autofree TIpcPipeServer.Create('n');
  try S.Start; except on E: EIpcPipe do begin Refused := True; WriteLn('   ', E.Message); end; end;
  Check(Refused, 'server: folder others may write to');
  var C := autofree TIpcPipeClient.Create('n'); Check(not C.Connect(0), 'client: folder others may write to: ' + C.LastError);
  fpChmod(PAnsiChar(UTF8Encode(Folder)), &700); S.Start; Check(C.Connect(500), 'mended'); C.Disconnect; S.Stop;
  fpRename(PAnsiChar(UTF8Encode(Folder)), PAnsiChar(UTF8Encode(Folder + 'x'))); fpSymLink(PAnsiChar(UTF8Encode(Folder + 'x')), PAnsiChar(UTF8Encode(Folder)));
  Refused := False; try S.Start; except on E: EIpcPipe do Refused := True; end; Check(Refused, 'folder that is a link');
  fpUnlink(PAnsiChar(UTF8Encode(Folder))); fpRename(PAnsiChar(UTF8Encode(Folder + 'x')), PAnsiChar(UTF8Encode(Folder)));
  { the socket's place taken by a link: replaced, not followed }
  fpSymLink('/etc/passwd', PAnsiChar(UTF8Encode(Folder + '/n'))); S.Start; Check(FileExists('/etc/passwd') and C.Connect(500), 'link in the place'); C.Disconnect; S.Stop;
  fpUnlink(PAnsiChar(UTF8Encode(Folder + '/n.lock'))); fpSymLink('/tmp/pipetest-victim', PAnsiChar(UTF8Encode(Folder + '/n.lock')));
  Refused := False; try S.Start; except on E: EIpcPipe do Refused := True; end; Check(Refused and not FileExists('/tmp/pipetest-victim'), 'lock file that is a link');
  fpUnlink(PAnsiChar(UTF8Encode(Folder + '/n.lock')));
  var F := autofree TIpcPipeServer.Create('/tmp/pipetest-full'); F.Start; var D := autofree TIpcPipeClient.Create('/tmp/pipetest-full');
  Check(D.Connect(500), 'a full path'); D.Disconnect; F.Stop; fpUnlink('/tmp/pipetest-full.lock'); fpRmDir(PAnsiChar(UTF8Encode(Folder)));
end;
begin
  if ParamCount > 0 then begin Role(ParamStr(1)); Halt(98); end;
  FolderRights; Talk; Rights; Folders;
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
