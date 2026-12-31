{ System.Process on Linux: TChildProcess. }

constructor TChildProcess.Create(const ACmdLine: string; const AOptions: TProcOptions; const AFiles: TChildFiles);
begin
  inherited Create;
  var Spawn := Default(TProcSpawn);
  Spawn.CmdLine := ACmdLine;
  Spawn.Options := AOptions;
  { it has a session of its own: that is what Kill ends }
  Spawn.Options.ShowWindow := False;
  Spawn.Redirect := True;
  Spawn.StdIn := AFiles.StdIn;
  Spawn.StdOut := AFiles.StdOut;
  Spawn.StdErr := AFiles.StdErr;
  Spawn.Extra := AFiles.Extra;
  Spawn.NoNewRights := True;
  var Nothing: THandle := 0;
  if AFiles.StdIn = 0 then
  begin
    Nothing := OpenNulDevice;
    if Nothing = 0 then
      raise EProcessError.Create(SRes(@SProcessOpenNulFailedStdin, [GetLastError, ACmdLine]));
    Spawn.StdIn := Nothing;
  end;
  try
    if not SpawnProcess(Spawn) then
      raise EProcessError.Create(Spawn.ErrorText);
  finally
    CloseIfOpen(Nothing);
  end;
  FJob := Spawn.Job;
  FPid := Spawn.Pid;
  FProcess := Spawn.Process;
end;

destructor TChildProcess.Destroy;
begin
  { what it started is in its session and ends too, also when it itself has }
  if FProcess <> 0 then
  begin
    Kill;
    CloseTree(FProcess, FJob);
  end;
  inherited;
end;

procedure TChildProcess.Kill;
const
  EndMs = 5000;
begin
  KillTreeOf(FJob);
  WaitForSingleObject(FProcess, EndMs);
end;

function TChildProcess.HasEnded: Boolean;
begin
  Result := WaitForSingleObject(FProcess, 0) = WAIT_OBJECT_0;
end;

function TChildProcess.GetExitCode: Integer;
begin
  var Code: DWORD := 0;
  if not GetExitCodeProcess(FProcess, Code) then
    RaiseLastOSError;
  Result := Integer(Code);
end;
