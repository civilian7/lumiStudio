program proctest;
{ System.Process on Linux: what it starts, how it ends it, what a process gets of ours }
uses
  cthreads, cwstring, BaseUnix, System.SysUtils, System.Math, System.Classes, System.CommandLine, System.Process;
var
  Failures: Integer;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName)
  else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
function Sh(const AScript: string): TProcResult;
begin
  Result := TProcess.Exec('/bin/sh', ['-c', AScript]);
end;
procedure WaitGone(const AName, AMark: string);
begin
  var Gone := False;
  for var I := 1 to 60 do
  begin
    if Sh('pgrep -f "[s]leep ' + AMark + '"').StdOut = '' then begin Gone := True; Break; end;
    Sleep(50);
  end;
  Check(Gone, AName);
end;
function Split(const ALine: string): string;
begin
  Result := string.Join('|', TCommandLine.SplitArgs(ALine));
end;
procedure Self(const AMode: string);
begin
  if AMode = 'args' then
  begin
    for var I := 1 to ParamCount do Write('[', ParamStr(I), ']');
    for var Argument in TCommandLine.ProcessArgs do Write('{', Argument, '}');
  end
  else if AMode = 'killed' then
  begin
    { starts a child that is to end with us, and dies at once }
    var O := TProcOptions.Create; O.KillOnParentExit := True;
    var P := TProcess.Create('/bin/sleep', ['7717'], O); P.Start; WriteLn(P.Pid); Flush(Output);
    fpKill(fpGetPid, SIGKILL);
  end
  else if AMode = 'exit' then
  begin
    var O := TProcOptions.Create; O.KillOnParentExit := True;
    var P := TProcess.Create('/bin/sh', ['-c', 'sleep 7718 & sleep 7718'], O); P.Start; Sleep(200); Halt(0);
  end;
end;
procedure Splitting;
begin
  Check(Split('a b  c') = 'a|b|c', 'split blanks');
  Check(Split('"a b" c') = 'a b|c', 'split quoted name');
  Check(Split('x "a \"b\" c"') = 'x|a "b" c', 'split \"');
  Check(Split('x a\\\"b') = 'x|a\"b', 'split \\\"');
  Check(Split('x "a\\" b') = 'x|a\|b', 'split \\" ends');
  Check(Split('x a\\b') = 'x|a\\b', 'split \\ alone');
  Check(Split('x "" y') = 'x||y', 'split empty');
  Check(Split('x "a""b" c') = 'x|a"b c', 'split ""');
end;
procedure Files;
begin
  var R := Sh('echo out; echo err >&2; exit 7');
  Check((R.StdOut.Trim = 'out') and (R.StdErr.Trim = 'err') and (R.ExitCode = 7), 'output, errors, exit code');
  R := TProcess.Exec(ParamStr(0), ['args', 'a b', 'c"d', '', 'e\', '한글', '$HOME', '*']);
  Check(R.StdOut = '[args][a b][c"d][][e\][한글][$HOME][*]{args}{a b}{c"d}{}{e\}{한글}{$HOME}{*}', 'arguments: ' + R.StdOut);
  R := TProcess.Exec('/no/such', []); Check(R.SpawnFailed, 'no such program: ' + R.StdErr);
  R := TProcess.Exec('/etc/passwd', []); Check(R.SpawnFailed, 'not executable');
  R := TProcess.Exec('/tmp', []); Check(R.SpawnFailed, 'a folder');
  R := TProcess.Exec('nosuchprogram', []); Check(R.SpawnFailed, 'not in PATH');
  R := TProcess.Exec('true', []); Check(not R.SpawnFailed and (R.ExitCode = 0), 'found in PATH');
  R := TProcess.Exec('/bin/sh', ['-c', 'pwd'], 5000, '/usr'); Check(R.StdOut.Trim = '/usr', 'folder');
  R := TProcess.Exec('/bin/sh', ['-c', 'pwd'], 5000, '/no/such'); Check(R.SpawnFailed, 'no such folder');
  var Secret := fpOpen('/etc/passwd', O_RDONLY);
  R := Sh('ls /proc/self/fd | wc -l');
  Check(R.StdOut.Trim = '4', 'no other descriptor inherited: ' + R.StdOut.Trim);
  fpClose(Secret);
  R := Sh('grep -E "Sig(Blk|Ign)" /proc/self/status | tr -d "\n\t"');
  Check(R.StdOut = 'SigBlk:0000000000000000SigIgn:0000000000000000', 'signals as a program starts with: ' + R.StdOut);
  R := Sh('kill -TERM $$'); Check(R.ExitCode = 143, 'ended by a signal: 128 + 15');
  var O := TProcOptions.Create; O.PutEnv('LUMI_A', '값'); O.PutEnv('lumi_a', 'b');
  R := TProcess.Exec('/bin/sh', ['-c', 'echo $LUMI_A$lumi_a$HOME'], O);
  Check(R.StdOut.Trim = '값b' + GetEnvironmentVariable('HOME'), 'environment added');
  O.ReplaceEnv := True;
  R := TProcess.Exec('/usr/bin/env', [], O); Check(R.StdOut.Trim.Replace(#10, ',') = 'LUMI_A=값,lumi_a=b', 'environment alone: ' + R.StdOut.Trim.Replace(#10, ','));
end;
{ The open files of this program: the fewest of several looks, because those of a program that has just ended are closed
  a moment later. }
function Descriptors: Integer;
begin
  Result := MaxInt;
  for var I := 1 to 15 do
  begin
    Result := Min(Result, Sh('ls /proc/' + fpGetPid.ToString + '/fd | wc -l').StdOut.Trim.ToInteger);
    Sleep(30);
  end;
end;
procedure Large;
begin
  var Data: TBytes; SetLength(Data, 5000000);
  for var I := 0 to High(Data) do Data[I] := Byte(I * 7);
  var R := TProcess.ExecRaw('/bin/cat', [], TProcOptions.Create, Data);
  Check((Length(R.StdOut) = Length(Data)) and CompareMem(@R.StdOut[0], @Data[0], Length(Data)), '5 MB through cat');
  { does not read its input: no SIGPIPE, no hang }
  R := TProcess.ExecRaw('/bin/true', [], TProcOptions.Create, Data);
  Check(R.ExitCode = 0, 'input nobody reads');
  var O := TProcOptions.Create; O.TimeoutMs := 300;
  var Start := GetTickCount64;
  R := TProcess.ExecRaw('/bin/sleep', ['7716'], O, Data);
  Check(R.TimedOut and (GetTickCount64 - Start < 3000), 'late, with input that waits');
end;
{ TChildProcess: files of the caller's, one more as number 3, a handle, a code }
procedure Child;
var
  Ends: TFilDes; Text: array[0..255] of AnsiChar; Info: Stat;
begin
  Check(fpPipe(Ends) = 0, 'pipe');
  { this one must not come along }
  var Ours := fpOpen(PAnsiChar('/dev/zero'), O_RDONLY); fpFcntl(Ours, F_SETFD, 0);
  var Files := Default(TChildFiles); Files.StdOut := Ends[1]; Files.StdErr := Ends[1]; Files.Extra := Ends[1];
  var P := TChildProcess.Create('/bin/sh -c "echo a; echo b >&3; ls -m /proc/$$/fd; grep -c ^NoNewPrivs.*1 /proc/$$/status; sleep 7715 & exit 7"',
    TProcOptions.Create, Files);
  var Wait: TPollFd; Wait.fd := P.Handle; Wait.events := POLLIN;
  Check((fpPoll(@Wait, 1, 5000) = 1) and P.HasEnded and (P.ExitCode = 7), 'child: its handle, its code');
  var Got := fpRead(Ends[0], @Text, 255);
  Check(Copy(string(AnsiString(Text)), 1, Got) = 'a'#10'b'#10'0, 1, 2, 3'#10'1'#10, 'child: 0 to 3 and nothing else, no new rights: ' + Copy(string(AnsiString(Text)), 1, Got));
  P.Free; WaitGone('child: what it left behind ends with it', '7715');
  Check(fpFStat(Ends[1], Info) = 0, 'child: the files stay the caller''s');
  Files := Default(TChildFiles);
  P := TChildProcess.Create('/bin/sleep 7715', TProcOptions.Create, Files);
  Check(not P.HasEnded and (P.ExitCode = 259), 'child: runs'); P.Kill;
  Check(P.HasEnded and (P.ExitCode = 137), 'child: killed'); P.Free;
  var Refused := False;
  try TChildProcess.Create('/nowhere/program', TProcOptions.Create, Files); except on E: EProcessError do Refused := True; end;
  Check(Refused, 'child: no such program');
  fpClose(Ends[0]); fpClose(Ends[1]); fpClose(Ours);
end;
procedure Trees;
begin
  var O := TProcOptions.Create; O.TimeoutMs := 300;
  var Start := GetTickCount64;
  var R := TProcess.Exec('/bin/sh', ['-c', 'sleep 7711 & sleep 7711'], O);
  Check(R.TimedOut and (GetTickCount64 - Start < 3000), 'late: comes back');
  WaitGone('late: the whole tree ends', '7711');
  var P := TProcess.Create('/bin/sh', ['-c', 'sleep 7712 & echo $!; exit 0']);
  P.Start; var Line: string; P.ReadLine(Line, 3000);
  Check(P.WaitFor(3000), 'first process ended');
  Start := GetTickCount64; P.Free;
  Check(GetTickCount64 - Start < 3000, 'free does not wait for the grandchild');
  WaitGone('free ends the grandchild', '7712');
  { left the session, holds the pipe }
  P := TProcess.Create('/bin/sh', ['-c', 'setsid sleep 7713 & sleep 0.2; exit 0']);
  P.Start; P.WaitFor(3000); Start := GetTickCount64; P.Free;
  Check(GetTickCount64 - Start < 3000, 'free with a pipe held by a daemon');
  Sh('pkill -f "[s]leep 7713"');
  P := TProcess.Create('/bin/cat', []); P.Start; P.WriteLine('안녕'); 
  Check(P.ReadLine(Line, 3000) and (Line = '안녕'), 'talks: ' + Line);
  Check(P.Running and TProcess.IsRunning(P.Pid) and TProcess.IsRunning('cat'), 'runs');
  P.CloseInput; Check(P.WaitFor(3000) and (P.ExitCode = 0) and not P.Running, 'ends at the end of its input');
  P.Free;
  O := TProcOptions.Create;
  var Pid := TProcess.Run('/bin/sh', ['-c', 'sleep 7714 & sleep 7714']); Sleep(200);
  var Info: TProcInfo;
  Check(TProcess.Find(Pid, Info) and (Info.ParentPid = Cardinal(fpGetPid)) and (Info.SessionId = Pid), 'found: ' + Info.Name + ' ' + Info.Path);
  Check(TProcess.KillTree(Pid), 'kill tree'); WaitGone('kill tree: all ended', '7714');
  Check(not TProcess.IsRunning(Pid), 'is not running'); Check(not TProcess.KillTree(Pid), 'kill tree again: False');
  Check(not TProcess.Kill(0) and not TProcess.Kill(Cardinal(-1)), 'kill 0 and -1: no group');
  for var I := 1 to 30 do TProcess.Run('/bin/true', []);
  Sleep(500);
  TProcess.Run('/bin/true', []); Sleep(300);
  Check(Sh('ps -o stat= --ppid ' + fpGetPid.ToString + ' | grep -c Z').StdOut.Trim.ToInteger <= 1, 'no dead processes left behind');
  var Before := Descriptors;
  for var I := 1 to 50 do Sh('true');
  var After := Descriptors;
  Check(Before = After, 'no descriptors left behind: ' + Before.ToString + ', ' + After.ToString);
  Child;
  Sh(ParamStr(0) + ' killed; true'); WaitGone('killed parent: its child ends', '7717');
  Sh(ParamStr(0) + ' exit'); WaitGone('parent ends: the tree ends', '7718');
end;
type
  TMany = class(TThread)
    Bad: Integer;
    procedure Execute; override;
  end;
procedure TMany.Execute;
begin
  for var I := 1 to 25 do
    if Sh('echo ' + I.ToString).StdOut.Trim <> I.ToString then Inc(Bad);
end;
begin
  if ParamCount > 0 then begin Self(ParamStr(1)); Halt(0); end;
  { what a run that failed left } Sh('pkill -f "[s]leep 77"');
  Splitting; Files; Large; Trees;
  var All: array[0..7] of TMany; var Bad := 0;
  for var I := 0 to 7 do All[I] := TMany.Create(False);
  for var I := 0 to 7 do begin All[I].WaitFor; Inc(Bad, All[I].Bad); All[I].Free; end;
  Check(Bad = 0, '200 from 8 threads');
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
