unit IdeRun;

{ running the program: started, watched, reset, its parameters, the leak report, and profiling it - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TreeView,
  Vcl.Terminal, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  IdeTypes, IdeElevation;
{$ENDREGION}

type
  { the program Run started (its own window or console), until it ends }
  TStartedProgram = class
  private
    FProcess: THandle;
    FProcessId: Cardinal;
  public
    { AEnvironment: NAME=VALUE over the IDE's own variables; AHidden: a console program without its window (the
      self-test's) }
    constructor Create(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
      const AEnvironment: TArray<string> = nil; AHidden: Boolean = False);
    { started with administrator rights (UAC; not the IDE's environment, so no program log);
      EElevationCancelled when the user says no }
    constructor CreateElevated(const AProgram: string; const AArguments: TArray<string>; const AFolder: string);
    { of a process started already; AProcess is this object's to close }
    constructor CreateAt(AProcess: THandle);
    destructor Destroy; override;
    function Running: Boolean;
    function ExitCode: Integer;
    procedure Terminate(AExitCode: Cardinal);
    property ProcessID: Cardinal read FProcessId;
  end;

  TIdeRun = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Run with Profiler: the sampled routines (their lines under them); the run's profile events until its total }
    ProfileTree: TTreeView;
    ProfileEvents: TStringList;
    ProfiledProgram: string;
    Running: TStartedProgram;
    { the build output Running was started for: another project may have been built since }
    RunningOutput: string;
    LastRunExitCode: Integer;
    MinimizedForRun: Boolean;
    { the Run panel: a console program and one for Linux run here, their output and exit code stay until the next one;
      owned by the main window }
    Terminal: TTerminal;
    { the program Run started is in the Run panel }
    IsInTerminal: Boolean;
    { what the panel's tab says after its name: the last program's end; '' while one runs }
    TerminalNote: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RunProgram;
    { AProgram has a console: it runs in the Run panel }
    function UsesTerminal(const AProgram: string): Boolean;
    { AProgram started in the Run panel, which comes forward with the focus; its process, the caller's to close;
      ETerminalError when it does not start }
    function StartInTerminal(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
      const AEnvironment: TArray<string> = nil): THandle;
    { the program of the Run panel ended: its exit code on the tab }
    procedure TerminalEnded(ACode: Integer);
    procedure ShowTerminalTitle;
    { Run > Attach to Process: the programs this user runs (but the IDE), the one chosen under the debugger }
    function RunningPrograms: TArray<TRunningProgram>;
    { Run > Parameters: the program's command line, kept in .lumiproj ("runParameters") }
    function RunParameters: string;
    procedure SetRunParameters(const AText: string);
    { Project Options > Debugger: read and written in .lumiproj (other keys kept) }
    function ReadRunSettings(const AFolder: string): TRunSettings;
    procedure WriteRunSettings(const AFolder: string; const ASettings: TRunSettings);
    { what Run starts: the host program when the project has one, else the program built; its working folder }
    function RunTarget: string;
    { a service project's server configuration ("server" of .lumiproj), when no host program is set: Run starts lumiserver
      with it and the package built; '' for any other project }
    function ServerConfig: string;
    { the arguments of what Run starts: the project's own after the server's }
    function RunArguments: TArray<string>;
    { ATarget is a program; a package or a library needs a host one (Delphi's): said }
    function CanStart(const ATarget: string): Boolean;
    { the open project is built for Linux: its program runs in WSL }
    function IsForLinux: Boolean;
    { the WSL distribution a program for Linux runs in: the one of the options, else the default one; '' none installed }
    function Distribution: string;
    { the program AProgram for Linux as wsl.exe starts it, in AFolder, with AEnvironment and the variables of the options;
      EWsl when the distribution does not start }
    function LinuxArguments(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
      const AEnvironment: TArray<string>): TArray<string>;
    { the open project's program runs on this PC: it is built for Windows, or for Linux and there is a WSL distribution.
      False: told in the log and a message box }
    function RunsHere: Boolean;
    { the same for a command from outside, which no message box may hold up: an exception when it is not }
    procedure CheckRunsHere;
    function RunFolder: string;
    function RunEnvironment: TArray<string>;
    procedure ResetProgram;
    procedure WatchProgram;
    { Options > Compiling and Running > Minimize on run: the IDE minimized when the program (run or debugged)
      starts, put back when it ends - only when it was minimized for it }
    procedure ProgramStarted;
    procedure ProgramEnded;
    procedure StopLeakReport;
    { the program under lumidbg profile (its arguments after it): the routines it spent its time in, at its end }
    procedure ProfileProgram(const AProgram: string; const AArguments: TArray<string>);
    { the profile events gathered: the tree, the routines by samples, each one's hottest lines under it }
    procedure ShowProfile;
    { Run > Run with Profiler: the project built with debug information, then profiled with its parameters }
    procedure ProfileRun;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, Win32.System.Threading, System.Json, System.Lang, System.Process, System.UITypes, Vcl.Base.Dialogs, IdeShell, IdeStrings, IdeFiles, IdeToolPaths, LumiProjectFile, LumiTarget, LumiWsl;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeRunShell = class helper for TIdeRun
    function Shell: TIdeShell; inline;
  end;

function TIdeRunShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ the IDE's environment with AOverrides (NAME=VALUE) over it: a CreateProcessW block (each NAME=VALUE#0, #0 after) }
function EnvironmentBlock(const AOverrides: TArray<string>): string;
begin
  var Names := TStringList.Create;
  var Drives := TStringList.Create;
  try
    Names.CaseSensitive := False;
    var Current := GetEnvironmentStringsW;
    try
      var At := PWideChar(Current);
      while At^ <> #0 do
      begin
        var Entry := string(At);
        { the drives' own folders (=C:=C:\...) stay as they are, first (a name starting with '=') }
        if Entry.StartsWith('=') then
          Drives.Add(Entry)
        else
          Names.Add(Entry);
        Inc(At, Length(Entry) + 1);
      end;
    finally
      FreeEnvironmentStringsW(Current);
    end;
    { an override with no value takes the variable away }
    for var Pair in AOverrides do
    begin
      var Equals := Pos('=', Pair);
      if Equals > 1 then
        Names.Values[Trim(Copy(Pair, 1, Equals - 1))] := Copy(Pair, Equals + 1, MaxInt);
    end;
    { Windows wants the block sorted by name, case ignored }
    Names.Sort;
    Result := '';
    for var Entry in Drives do
      Result := Result + Entry + #0;
    for var Entry in Names do
      Result := Result + Entry + #0;
    Result := Result + #0;
  finally
    Drives.Free;
    Names.Free;
  end;
end;

constructor TStartedProgram.Create(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
  const AEnvironment: TArray<string>; AHidden: Boolean);
begin
  inherited Create;
  var CommandLine := BuildCmdLine(AProgram, AArguments);
  UniqueString(CommandLine);
  var Startup := Default(STARTUPINFOW);
  Startup.cb := SizeOf(Startup);
  var Started: PROCESS_INFORMATION;
  var Block := '';
  if Length(AEnvironment) > 0 then
    Block := EnvironmentBlock(AEnvironment);
  var Flags: Cardinal := if AHidden then CREATE_NO_WINDOW else 0;
  if Block <> '' then
    Flags := Flags or CREATE_UNICODE_ENVIRONMENT;
  if not CreateProcessW(nil, PWideChar(CommandLine), nil, nil, False, Flags,
    if Block <> '' then PWideChar(Block) else nil, PWideChar(AFolder), Startup, Started) then
  begin
    var Error := GetLastError;
    { its manifest asks for administrator rights: the caller asks the user }
    if Error = ERROR_ELEVATION_REQUIRED then
      raise EElevationRequired.Create(SysErrorMessage(Error));
    RaiseLastOSError(Error);
  end;
  CloseHandle(Started.hThread);
  FProcess := Started.hProcess;
  FProcessId := Started.dwProcessId;
end;

constructor TStartedProgram.CreateElevated(const AProgram: string; const AArguments: TArray<string>; const AFolder: string);
begin
  inherited Create;
  FProcess := StartElevated(AProgram, AArguments, AFolder, FProcessId);
end;

constructor TStartedProgram.CreateAt(AProcess: THandle);
begin
  inherited Create;
  FProcess := AProcess;
  FProcessId := GetProcessId(AProcess);
end;

destructor TStartedProgram.Destroy;
begin
  if FProcess <> 0 then
    CloseHandle(FProcess);
  inherited;
end;

function TStartedProgram.Running: Boolean;
begin
  Result := WaitForSingleObject(FProcess, 0) = WAIT_TIMEOUT;
end;

function TStartedProgram.ExitCode: Integer;
begin
  var Code: Cardinal := 0;
  GetExitCodeProcess(FProcess, Code);
  Result := Integer(Code);
end;

procedure TStartedProgram.Terminate(AExitCode: Cardinal);
begin
  TerminateProcess(FProcess, AExitCode);
end;

constructor TIdeRun.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Terminal := TTerminal.Create(Shell);
end;

function TIdeRun.UsesTerminal(const AProgram: string): Boolean;
begin
  Result := IsForLinux or IsConsoleProgram(AProgram);
end;

function TIdeRun.StartInTerminal(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
  const AEnvironment: TArray<string>): THandle;
begin
  TerminalNote := '';
  ShowTerminalTitle;
  Shell.ShowBottomPanel('programRun');
  { the program before: ended, or let go by its debugger }
  Terminal.Stop(0);
  Terminal.ShellPath := AProgram;
  Terminal.ShellArgs := Copy(BuildCmdLine('x', AArguments), 3, MaxInt);
  Terminal.WorkingDir := ExcludeTrailingPathDelimiter(AFolder);
  Terminal.Environment.Clear;
  for var Pair in AEnvironment do
    Terminal.Environment.Add(Pair);
  { an IDE started where Ctrl+C is ignored (in a process group of its own) would hand that on to the program }
  SetConsoleCtrlHandler(nil, False);
  Terminal.Start;
  { (one that ended already is still there: the terminal holds it) }
  Result := OpenProcess(SYNCHRONIZE or PROCESS_QUERY_LIMITED_INFORMATION or PROCESS_TERMINATE, False, Terminal.ChildPid);
  if Result = 0 then
    RaiseLastOSError;
  if Terminal.CanFocus then
    Terminal.SetFocus;
end;

procedure TIdeRun.TerminalEnded(ACode: Integer);
begin
  { Windows' STATUS_CONTROL_C_EXIT; Linux' 128 + SIGINT, as lumidbg tells it (wsl.exe alone gives a plain 2, which may be
    the program's own exit code) }
  var IsStopped := if IsForLinux then ACode = 130 else Cardinal(ACode) = $C000013A;
  TerminalNote := if IsStopped then SRes(@SRunPanelStopped) else SRes(@SRunPanelEnded, [ACode]);
  ShowTerminalTitle;
end;

procedure TIdeRun.ShowTerminalTitle;
begin
  for var Panel in Shell.Panels do
    if Panel.PanelId = 'programRun' then
      Panel.Title := SRes(@SPanelProgramRun) + (if TerminalNote = '' then '' else ' - ' + TerminalNote);
end;

{ Project > Metrics, as RAD Studio's QA Metrics: a unit (its lines, routines, complexity, average maintainability), its
  classes (methods, weighted methods - WMC -, the most complex) and their routines (Insight.Metrics' values), the
  routines without a class under the unit; the worst first. A double click opens the code. }
procedure TIdeRun.ProfileProgram(const AProgram: string; const AArguments: TArray<string>);
begin
  if Shell.Debugging.DebugRunning then
    Exit;
  ProfileEvents.Clear;
  ProfiledProgram := AProgram;
  ProfileTree.RootNodes.Clear;
  ProfileTree.Invalidate;
  Shell.ShowBottomPanel('profiler');
  Shell.Debugging.StartDebugger(['profile', AProgram] + AArguments, AProgram);
end;

procedure TIdeRun.ShowProfile;
begin
  { a file as the debug information names it: beside the program, else in the project by its name }
  var Located := function(const AName: string): string
    begin
      Result := '';
      if AName = '' then
        Exit;
      Result := ExpandFileName(ExtractFilePath(ProfiledProgram) + AName);
      if not FileExists(Result) and (Shell.FFolder <> '') and FileExists(TPath.Combine(Shell.FFolder, ExtractFileName(AName))) then
        Result := TPath.Combine(Shell.FFolder, ExtractFileName(AName));
    end;
  var Total := 0;
  for var Line in ProfileEvents do
  begin
    var Event := ParseJsonObject(Line);
    if Event = nil then
      Continue;
    try
      if Event.S['kind'] = 'total' then
        Total := Event.I['samples'];
    finally
      Event.Free;
    end;
  end;
  ProfileTree.RootNodes.BeginUpdate;
  try
    ProfileTree.RootNodes.Clear;
    if Total = 0 then
      Exit;
    { the routines, the most first (as sent) }
    for var Line in ProfileEvents do
    begin
      var Event := ParseJsonObject(Line);
      if Event = nil then
        Continue;
      try
        if Event.S['kind'] = 'routine' then
        begin
          var Node := TTreeNode(ProfileTree.RootNodes.Add);
          Node.Text := Format(SRes(@SProfileRoutine), [Event.S['name'], Event.I['samples'] * 100.0 / Total, Event.I['samples']]);
          Node.Hint := Located(Event.S['file']);
          Node.Tag := Event.I['line'];
          if Node.Hint <> '' then
            Node.SubText := ExtractFileName(Node.Hint) + '(' + IntToStr(Node.Tag) + ')';
        end;
      finally
        Event.Free;
      end;
    end;
    { each line under the routine it is in: the same file, the nearest start above it }
    for var Line in ProfileEvents do
    begin
      var Event := ParseJsonObject(Line);
      if Event = nil then
        Continue;
      try
        if Event.S['kind'] = 'line' then
        begin
          var FileName := Located(Event.S['file']);
          var Owner: TTreeNode := nil;
          for var Index := 0 to ProfileTree.RootNodes.Count - 1 do
          begin
            var Candidate := ProfileTree.RootNodes[Index];
            if SameText(Candidate.Hint, FileName) and (Candidate.Tag <= Event.I['line']) and
              ((Owner = nil) or (Candidate.Tag > Owner.Tag)) then
              Owner := Candidate;
          end;
          if Owner = nil then
            Continue;
          var Child := Owner.AddChild(ExtractFileName(FileName) + '(' + IntToStr(Event.I['line']) + ') — ' +
            FormatFloat('0.0', Event.I['samples'] * 100.0 / Total) + '%');
          Child.Hint := FileName;
          Child.Tag := Event.I['line'];
          if FileExists(FileName) then
          begin
            var Source := TFile.ReadAllLines(FileName);
            if (Child.Tag >= 1) and (Child.Tag <= Length(Source)) then
              Child.SubText := Trim(Source[Child.Tag - 1]);
          end;
        end;
      finally
        Event.Free;
      end;
    end;
    if ProfileTree.RootNodes.Count > 0 then
      ProfileTree.RootNodes[0].Expanded := True;
  finally
    ProfileTree.RootNodes.EndUpdate;
  end;
  ProfileTree.BuildFlatList;
  ProfileTree.Invalidate;
end;

function TIdeRun.ReadRunSettings(const AFolder: string): TRunSettings;
begin
  Result := Default(TRunSettings);
  var ProjectFile := ProjectFileFor(AFolder);
  if (AFolder = '') or not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Result.Parameters := Doc.S['runParameters'];
    Result.Host := Doc.S['runHost'];
    Result.Folder := Doc.S['runFolder'];
    if Doc.Types['runEnvironment'] = jdtObject then
    begin
      var Variables := Doc.O['runEnvironment'];
      for var Index := 0 to Variables.Count - 1 do
        Result.Environment := Result.Environment + [Variables.Names[Index] + '=' + Variables.S[Variables.Names[Index]]];
    end;
  finally
    Doc.Free;
  end;
end;

procedure TIdeRun.WriteRunSettings(const AFolder: string; const ASettings: TRunSettings);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  if (AFolder = '') or not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    { a text: its key, or none when it is empty }
    var SetText := procedure(const AName, AValue: string)
      begin
        if Trim(AValue) = '' then
        begin
          if Doc.Contains(AName) then
            Doc.Remove(AName);
        end
        else
          Doc.S[AName] := Trim(AValue);
      end;
    SetText('runParameters', ASettings.Parameters);
    SetText('runHost', ASettings.Host);
    SetText('runFolder', ASettings.Folder);
    if Doc.Contains('runEnvironment') then
      Doc.Remove('runEnvironment');
    for var Pair in ASettings.Environment do
    begin
      var Equals := Pos('=', Pair);
      if Equals > 1 then
        Doc.O['runEnvironment'].S[Trim(Copy(Pair, 1, Equals - 1))] := Copy(Pair, Equals + 1, MaxInt);
    end;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
  { "runFolder" is the project's working folder: design time and the dialogs follow it at once }
  if SameText(AFolder, Shell.FFolder) then
    Shell.ApplyWorkingFolder;
end;

function TIdeRun.RunParameters: string;
begin
  Result := ReadRunSettings(Shell.FFolder).Parameters;
end;

procedure TIdeRun.SetRunParameters(const AText: string);
begin
  var Settings := ReadRunSettings(Shell.FFolder);
  Settings.Parameters := AText;
  WriteRunSettings(Shell.FFolder, Settings);
end;

function TIdeRun.RunTarget: string;
begin
  Result := Shell.LastOutput;
  var Host := ReadRunSettings(Shell.FFolder).Host;
  if Host <> '' then
    Result := ExpandFileName(TPath.Combine(Shell.FFolder, Host))
  else if ServerConfig <> '' then
    Result := ExtractFilePath(LumiExePath) + if IsForLinux then TargetNames[btLinux64] + '\lumiserver' else 'lumiserver.exe';
end;

function TIdeRun.ServerConfig: string;
begin
  Result := '';
  var ProjectFile := ProjectFileFor(Shell.FFolder);
  if (Shell.FFolder = '') or not FileExists(ProjectFile) or (ReadRunSettings(Shell.FFolder).Host <> '') then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if Doc.S['server'] <> '' then
      Result := ExpandFileName(TPath.Combine(Shell.FFolder, Doc.S['server']));
  finally
    Doc.Free;
  end;
end;

function TIdeRun.RunArguments: TArray<string>;
begin
  Result := nil;
  if ServerConfig <> '' then
  begin
    var Config := ServerConfig;
    var Services := ExtractFileDir(Shell.LastOutput);
    if IsForLinux then
    begin
      Config := WslPath(Distribution, Config);
      Services := WslPath(Distribution, Services);
    end;
    Result := ['run', Config, '--services', Services, '--developer'];
  end;
  Result := Result + SplitArguments(RunParameters);
end;

function TIdeRun.CanStart(const ATarget: string): Boolean;
begin
  { a program for Linux has any name but a library's }
  Result := if IsForLinux then not SameText(ExtractFileExt(ATarget), '.so') else SameText(ExtractFileExt(ATarget), '.exe');
  if Result then
    Exit;
  var Said := SRes(@SRunNeedsHost, [ExtractFileName(ATarget)]);
  Shell.Log(Said, okWarning);
  if not Vcl.Base.Forms.Application.Unattended then
    ShowMessageBox(Said, mkInformation, [mbnOk]);
end;

function TIdeRun.IsForLinux: Boolean;
begin
  Result := (Shell.FFolder <> '') and (Shell.ProjectArea.ProjectTarget(Shell.FFolder) = btLinux64);
end;

function TIdeRun.Distribution: string;
begin
  Result := WslDistribution(Shell.Options.LinuxDistribution);
end;

function TIdeRun.LinuxArguments(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
  const AEnvironment: TArray<string>): TArray<string>;
begin
  { WSL passes on none of the variables the IDE has: the user's own are named }
  var Variables: TArray<string> := nil;
  for var Line in Shell.Options.EnvironmentOverrides.Split([#13, #10], TStringSplitOptions.ExcludeEmpty) do
    if Pos('=', Line) > 1 then
      Variables := Variables + [Trim(Copy(Line, 1, Pos('=', Line) - 1)) + Copy(Line, Pos('=', Line), MaxInt)];
  Result := WslArguments(Distribution, AFolder, AProgram, AArguments, Variables + AEnvironment);
end;

function TIdeRun.RunsHere: Boolean;
begin
  Result := not IsForLinux or (Distribution <> '');
  if Result then
    Exit;
  Shell.Log(SRes(@SRunNoWsl), okWarning);
  if not Vcl.Base.Forms.Application.Unattended then
    ShowMessageBox(SRes(@SRunNoWsl), mkInformation, [mbnOk]);
end;

procedure TIdeRun.CheckRunsHere;
begin
  if IsForLinux and (Distribution = '') then
    raise Exception.Create('the project is built for Linux ("target": "linux64"): its program runs in WSL, and no Linux distribution is installed (wsl --install)');
end;

function TIdeRun.RunFolder: string;
begin
  var Folder := ReadRunSettings(Shell.FFolder).Folder;
  if Folder <> '' then
    Result := ExpandFileName(TPath.Combine(Shell.FFolder, Folder))
  else if ServerConfig <> '' then
    Result := ExtractFilePath(ServerConfig)
  else
  begin
    Result := Shell.DefaultWorkingFolder;
    if Result = '' then
      Result := ExtractFilePath(RunTarget);
  end;
end;

function TIdeRun.RunEnvironment: TArray<string>;
begin
  Result := ReadRunSettings(Shell.FFolder).Environment;
end;

procedure TIdeRun.ProfileRun;
begin
  if Shell.Debugging.DebugRunning or not RunsHere then
    Exit;
  Shell.ProjectArea.CheckNotBuilding;
  Shell.SaveAll;
  Shell.BuildForDebugging := True;
  try
    Shell.ProjectArea.BuildWithDependencies('build');
  finally
    Shell.BuildForDebugging := False;
  end;
  if Shell.LastBuildOk and (Shell.LastOutput <> '') and CanStart(RunTarget) then
    try
      ProfileProgram(RunTarget, RunArguments);
    except
      on E: EWsl do
        Shell.Log(SRes(@SRunWslFailed, [E.Message]), okError);
    end;
end;

function TIdeRun.RunningPrograms: TArray<TRunningProgram>;
begin
  Result := nil;
  var Ids: array[0..4095] of Cardinal;
  var Needed: Cardinal := 0;
  if not K32EnumProcesses(@Ids[0], SizeOf(Ids), Needed) then
    Exit;
  for var Index := 0 to Integer(Needed div SizeOf(Cardinal)) - 1 do
  begin
    if (Ids[Index] = 0) or (Ids[Index] = GetCurrentProcessId) then
      Continue;
    { the ones this user may look into: their program file }
    var Handle := Win32.System.Threading.OpenProcess(Win32.System.Threading.PROCESS_QUERY_LIMITED_INFORMATION, False, Ids[Index]);
    if Handle = 0 then
      Continue;
    var Buffer: array[0..1023] of WideChar;
    var Size: Cardinal := Length(Buffer);
    if Win32.System.Threading.QueryFullProcessImageNameW(Handle, Win32.System.Threading.PROCESS_NAME_WIN32, @Buffer[0], @Size) then
    begin
      var Running: TRunningProgram;
      Running.Id := Ids[Index];
      Running.FileName := string(PWideChar(@Buffer[0]));
      Result := Result + [Running];
    end;
    CloseHandle(Handle);
  end;
  { by name (a short list: inserted in order) }
  for var Index := 1 to High(Result) do
  begin
    var Moving := Result[Index];
    var At := Index;
    while (At > 0) and (CompareText(ExtractFileName(Result[At - 1].FileName), ExtractFileName(Moving.FileName)) > 0) do
    begin
      Result[At] := Result[At - 1];
      Dec(At);
    end;
    Result[At] := Moving;
  end;
end;

procedure TIdeRun.RunProgram;
begin
  if Assigned(Running) and Running.Running then
  begin
    Shell.Log(SRes(@SLogRunBusy, [ExtractFileName(RunningOutput)]), okWarning);
    Exit;
  end;
  FreeAndNil(Running);
  if not RunsHere then
    Exit;
  if (Shell.LastOutput = '') or not FileExists(Shell.LastOutput) then
    Exit;
  { the host program in its place when the project has one (Project Options > Debugger) }
  var Target := RunTarget;
  if not FileExists(Target) then
  begin
    Shell.Log(SRes(@SLogRunHostMissing, [Target]), okError);
    Exit;
  end;
  if not CanStart(Target) then
    Exit;
  Shell.StartLeakReport(Target);
  IsInTerminal := UsesTerminal(Target);
  try
    try
      if IsForLinux then
        { neither the program log nor the leak report: a pipe and a file of Windows }
        Running := TStartedProgram.CreateAt(StartInTerminal(WslExe,
          LinuxArguments(Target, RunArguments, RunFolder, RunEnvironment), ExtractFilePath(Shell.LastOutput)))
      else if IsInTerminal then
        try
          Running := TStartedProgram.CreateAt(StartInTerminal(Target, RunArguments, RunFolder,
            RunEnvironment + Shell.ProgramLog.RelayEnvironment));
        except
          { one that needs administrator rights among them: the plain start says so }
          on ETerminalError do
          begin
            IsInTerminal := False;
            Running := TStartedProgram.Create(Target, RunArguments, RunFolder,
              RunEnvironment + Shell.ProgramLog.RelayEnvironment);
          end;
        end
      else
        Running := TStartedProgram.Create(Target, RunArguments, RunFolder,
          RunEnvironment + Shell.ProgramLog.RelayEnvironment);
    except
      on E: EWsl do
      begin
        Shell.Log(SRes(@SRunWslFailed, [E.Message]), okError);
        Exit;
      end;
      on E: ETerminalError do
      begin
        Shell.Log(E.Message, okError);
        Exit;
      end;
      on EElevationRequired do
      begin
        { its manifest asks for administrator rights: with the user's consent, elevated }
        if not ConfirmElevation(SRes(@SElevateRun, [ExtractFileName(Target)])) then
          Exit;
        try
          Running := TStartedProgram.CreateElevated(Target, RunArguments, RunFolder);
        except
          on E: Exception do
          begin
            Shell.Log(if E is EElevationCancelled then SRes(@SElevateCancelled) else SRes(@SElevateFailed, [E.Message]));
            Exit;
          end;
        end;
      end;
    end;
    if not IsForLinux then
      Shell.DiagTools.Attach(Running.ProcessID, Target);
  finally
    StopLeakReport;
  end;
  RunningOutput := Shell.LastOutput;
  LastRunExitCode := -1;
  Shell.Log(SRes(@SLogRun, [ExtractFileName(Shell.LastOutput)]));
  EmitEvent('run.started', ['program', Shell.LastOutput, 'pid', Integer(Running.ProcessID)]);
  ProgramStarted;
end;

procedure TIdeRun.ProgramStarted;
begin
  if Shell.Options.MinimizeOnRun and not Vcl.Base.Forms.Application.Unattended and not IsIconic(Shell.Handle) then
  begin
    ShowWindow(Shell.Handle, SW_MINIMIZE);
    MinimizedForRun := True;
  end;
end;

procedure TIdeRun.ProgramEnded;
begin
  if MinimizedForRun then
  begin
    MinimizedForRun := False;
    if IsIconic(Shell.Handle) then
      ShowWindow(Shell.Handle, SW_RESTORE);
  end;
end;

procedure TIdeRun.ResetProgram;
begin
  if Assigned(Running) and Running.Running then
  begin
    Running.Terminate(1);
    Shell.Log(SRes(@SLogReset, [ExtractFileName(RunningOutput)]));
  end;
end;

{ the program ended: its exit code, once }
procedure TIdeRun.WatchProgram;
begin
  if Assigned(Running) and not Running.Running then
  begin
    LastRunExitCode := Running.ExitCode;
    Shell.Log(SRes(@SLogRunEnded, [ExtractFileName(RunningOutput), LastRunExitCode]),
      if LastRunExitCode = 0 then okInfo else okError);
    EmitEvent('run.ended', ['program', RunningOutput, 'exitCode', LastRunExitCode]);
    if IsInTerminal then
      TerminalEnded(LastRunExitCode);
    FreeAndNil(Running);
    ProgramEnded;
    Shell.ShowLeaks;
  end;
end;

procedure TIdeRun.StopLeakReport;
begin
  { nothing else the IDE starts (the compiler, a terminal) gets it }
  SetEnvironmentVariableW('LUMI_LEAKS', nil);
  SetEnvironmentVariableW('LUMI_LEAKS_PROGRAM', nil);
  for var Saved in Shell.SavedEnvironment do
  begin
    var At := Pos('=', Saved);
    var Name := Copy(Saved, 1, At - 1);
    var Value := Copy(Saved, At + 1, MaxInt);
    if Value = '' then
      SetEnvironmentVariableW(PWideChar(UnicodeString(Name)), nil)
    else
      SetEnvironmentVariableW(PWideChar(UnicodeString(Name)), PWideChar(UnicodeString(Value)));
  end;
  Shell.SavedEnvironment := nil;
end;

end.
