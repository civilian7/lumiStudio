unit IdeDebugger;

{ the debugger (lumidbg) and its windows: breakpoints, call stack, locals, watches, threads, modules, CPU, the event log - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.Timers, System.Json, System.Process, Vcl.TreeView, Vcl.ListBox, Vcl.Panel, Vcl.Tabs, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll,
  Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  IdeTypes, IdeElevation;
{$ENDREGION}

type
  { what the breakpoint dialog's top line is: the place shown, or one to fill in (Add Breakpoint) }
  TBreakpointPlace = (bpShown, bpSource, bpAddress);

  TIdeDebugger = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Delphi's Event Log: what the debugger told (start, stops, exceptions, output, the end), timed }
    EventLog: TListBox;
    { the debugged program's threads (ids) and modules (paths, load addresses) }
    ThreadList, ModuleList: TListBox;
    { Delphi's CPU window (its registers, the code bytes at RIP, the stack - no disassembly yet) }
    CpuList: TListBox;
    { the debugger (bin\lumidbg): its process, the events its reader thread hands over, the breakpoints
      ("file|line", the file in lower case), where it stopped }
    Debugger: TDebuggerLink;
    { reads the debugger's events; ended before the debugger's link is freed }
    DebugReader: TThread;
    { a session runs: from the debugger's start until its end was told ("exited") or it is gone. Its number, whether
      its program started, and the project it was started for (another of the group may be opened meanwhile) }
    InSession: Boolean;
    SessionNumber: Integer;
    SessionStarted: Boolean;
    SessionFolder: string;
    { the session's start (its arguments, its program) and whether it was elevated: Windows' "needs elevation" or
      "access denied" asks for it again elevated, once the failed one has ended }
    LastDebugArguments: TArray<string>;
    LastDebugProgram: string;
    LastDebugElevated: Boolean;
    ElevationWanted: Boolean;
    { the layout before the debug desktop was put on ('' when it was not) }
    DesktopBeforeDebug: string;
    { its name (a saved desktop's) or its command (the IDE's own layout) }
    NameBeforeDebug, BuiltInBeforeDebug: string;
    DebugEvents: TThreadList;
    DebugTimer: Vcl.Timers.TTimer;
    DebugBreakpoints: TStringList;
    DebugPaused: Boolean;
    { the debugger's last events, shortened: what a check that timed out tells }
    RecentEvents: TArray<string>;
    { the call stack's frame chosen (0 the innermost): locals, watches and evaluation are its (Delphi) }
    DebugFrame: Integer;
    ExecutionFile: string;
    ExecutionLine: Integer;
    CallStack: TListBox;
    CallStackPlaces: TArray<TCodePlace>;
    { Local Variables and Watches: trees of "name = value" (Delphi's), a node's Hint its expression; a record, an
      object or an array opens to its members (the debugger's members command, when it is opened). The answers to
      evaluations by their ids }
    LocalVariables: TTreeView;
    Watches: TTreeView;
    WatchExpressions: TStringList;
    DebugValues: TStringList;
    DebugSerial: Integer;
    LastDebugError: string;
    { the last exception lumidbg told of: a language exception's class and message ('' another's) }
    LastExceptionClass, LastExceptionMessage: string;
    { another's code ($C0000005) }
    LastExceptionCode: string;
    { why it stopped last: exception, breakpoint, pause ... }
    StopReason: string;
    { the program's process, 0 without a session; the exit code of the last one }
    ProgramId: Cardinal;
    { this session's program runs in WSL: its process ids are Linux' own }
    IsLinuxSession: Boolean;
    { the program debugged is in the Run panel: its output there, no output events }
    IsInTerminal: Boolean;
    LastExitCode: Integer;
    { run.capture reads the stops: nobody is asked about an exception }
    IsQuiet: Boolean;
    { the breakpoints' conditions ("file|line=condition"), the Breakpoints panel; F4 before the program runs }
    BreakpointConditions: TStringList;
    { a breakpoint's other properties (Delphi's): its key = a JSON object - passCount, group, break, log, eval }
    BreakpointExtras: TStringList;
    { module load breakpoints: the modules' file names (Delphi's; kept with the project's breakpoints) }
    ModuleBreakpoints: TStringList;
    { the watches switched off (their expressions): not evaluated, shown <disabled> (Delphi's Disable Watch) }
    DisabledWatches: TStringList;
    { Delphi's watch groups: a watch's group (expression=group; none: the first tab), the tabs under the list, and
      which watch each shown row is (the list shows the chosen group's) }
    WatchGroups: TStringList;
    WatchTabs: TTabSet;
    WatchPanel: TPanel;
    WatchRows: TArray<Integer>;
    { the debugged program's threads' names (id=name; Delphi's Threads window shows them) }
    ThreadNames: TStringList;
    { the breakpoints switched off ("file|line"): kept in the list, not given to the debugger }
    DisabledBreakpoints: TStringList;
    BreakpointList: TListBox;
    PendingRunTo: string;
    { where the program stood when it was let go: it is there again when the debugger refuses }
    LeftFile: string;
    LeftLine: Integer;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { breakpoints ("file|line") removed: from the debugger too while a program runs }
    procedure DeleteBreakpoints(const AKeys: TArray<string>);
    function BreakpointEnabled(const AKey: string): Boolean;
    { a breakpoint switched on or off (Delphi's Enabled): the debugger told while a program runs }
    procedure SetBreakpointEnabled(const AKey: string; AEnabled: Boolean);
    procedure BreakpointCheckClick(ASender: TObject; AIndex: Integer);
    { Delphi's debugging: F9 runs under the debugger (built with line information), F5 a breakpoint on the
      caret's line, F7 / F8 a step into / over, Ctrl+F2 the end; the line it stopped on and the breakpoints in
      color, the call stack in its panel, the program's output in the messages }
    { the program built and started in the debugger, or let go on; AStopAt: the run-to command it starts with }
    procedure DebugRun(const AStopAt: string = '');
    { the paused program on with a command (continue, a step, out, run to) }
    procedure LetGo(const ACommand: string);
    { the run-to command for the program's own begin; '' without one (a package) }
    function FirstLineStop: string;
    procedure DebugSend(const AJson: string);
    { Delphi's Debugger Exception Notification: the exception's class and message, Break (stay) or Continue, its
      type or its message ignored from now on (the project's rules, .lumi debug.json; no project: Tools > Options) }
    procedure ExceptionNotice;
    procedure DebugWatch(const AExpression: string);
    procedure DebugStep(AInto: Boolean);
    { Delphi's Trace to Next Source Line }
    procedure DebugNextLine;
    { the debugger (lumidbg) with these arguments - run <exe> or attach <id> - its events read }
    { StartDebugger's link to lumidbg in WSL (bin\linux64\lumidbg) for a program for Linux; False: told in the log }
    function StartLinuxDebugger(const AArguments: TArray<string>; const AProgram: string): Boolean;
    procedure StartDebugger(const AArguments: TArray<string>; const AProgram: string; AElevated: Boolean = False;
      AInTerminal: Boolean = False);
    { Delphi's: a debug session in the Debug Desktop (View > Desktops > Set Debug Desktop) when one is set, the
      layout before it put back when the session ends }
    procedure EnterDebugDesktop;
    procedure LeaveDebugDesktop;
    procedure DebugAttach;
    procedure DebugStop;
    { the session ended now, and waited for (its project is closed): the program with it; one attached to runs on }
    procedure EndSession;
    { a session is over: what shows a stopped program is cleared, the layout before it comes back }
    procedure SessionOver(AEvent: TJsonObject);
    { the debugger ended with its reader, and freed }
    procedure FreeDebugger;
    { the project the session is of; without one the open one }
    function DebugFolder: string;
    procedure ToggleBreakpoint;
    { a source breakpoint at the file's line (1-based) set or taken away, a condition with it ('' none) }
    procedure SetBreakpoint(const AFile: string; ALine: Integer; AOn: Boolean; const ACondition: string = '');
    function HasBreakpoint(const AFile: string; ALine: Integer): Boolean;
    procedure DebugTick(Sender: TObject);
    { an event line taken; what fails is logged }
    procedure TakeEvent(const ALine: string);
    { the answer with this id taken out of the waiting events, the others left in their order: DebugAnswer also waits
      inside an event's handling, and what it holds (a watch's node) must stay. False: not there yet }
    function TakeAnswer(const AId: string): Boolean;
    procedure DebugEvent(const ALine: string);
    { Options > Symbol Tables for lumidbg (it inherits the IDE's environment) }
    procedure ApplyDebuggerEnvironment;
    procedure CallStackDblClick(ASender: TObject; AIndex: Integer);
    { a frame chosen: the Local Variables window shows its (Delphi) }
    procedure CallStackSelect(ASender: TObject; AIndex: Integer);
    { a thread chosen while the program is stopped: the current one (Delphi's Threads window) - its call stack,
      locals and watches }
    procedure ThreadSelect(ASender: TObject; AIndex: Integer);
    { the Threads window's lines: the current thread marked }
    procedure MarkCurrentThread(AThread: Cardinal);
    { a Threads line: its id, its name, '*' on the current one; and its id back }
    function ThreadLine(const AId: string; ACurrent: Boolean): string;
    function ThreadLineId(const ALine: string): string;
    function DebugRunning: Boolean;
    { an expression's value in the paused program ("" running; the error's text when it has none), waiting
      for the debugger's answer up to a second }
    { ACalls: what is not a variable may be a call into the program (Box.Area(3), Query.RecordCount) - Evaluate's
      and Inspect's, never a tooltip's }
    function DebugEvaluate(const AExpression: string; ACalls: Boolean = False): string;
    { "Name := value" (Delphi's Modify): the value read back, or the error; the panels refreshed }
    function DebugAssign(const AExpression, AValue: string): string;
    function DebugAnswer(const ACommand, AId: string; ATimeout: Integer = 10000): string;
    { Waits until the debugger has answered everything it was asked and the panels show it: right after a stop the call
      stack and the variables are still on their way. Its answers come in the order of the questions }
    procedure Settle;
    procedure RefreshWatches;
    procedure AddWatch(const AExpression: string);
    procedure WatchDblClick(ASender: TObject; AIndex: Integer);
    procedure WatchNodeDblClick(ANode: TTreeNode);
    { a variables tree's node: its members under it (once, or again with AReload), a placeholder child until then }
    procedure DebugNodeExpand(ANode: TTreeNode);
    procedure LoadDebugMembers(ANode: TTreeNode; AReload: Boolean);
    { the debugger's TStrings Visualizer (Delphi's): a string list's strings in a window of their own }
    procedure ShowStringsVisualizer(const AExpression: string);
    { Delphi's Debug Inspector (Run > Inspect, Alt+F5): the expression's value and its members, each opened in place
      or (a double click) inspected in an inspector of its own }
    procedure ShowInspector(const AExpression: string);
    { Delphi's Evaluate/Modify }
    procedure ShowEvaluate(const AExpression: string);
    { the inspector's tree: the expression at its root, its members under it }
    procedure FillInspector(ATree: TTreeView; const AExpression: string);
    procedure InspectorNodeDblClick(ANode: TTreeNode);
    { a string list's strings from the paused program (the visualizer's); False: no answer }
    function DebugStrings(const AExpression: string; out AStrings: TArray<string>): Boolean;
    procedure SetDebugNodeValue(ANode: TTreeNode; const AName, AExpression, AValue: string; AExpandable: Boolean;
      const AType: string = '');
    { the debugger's members answer (its items), nil when there is none; the caller frees it }
    function DebugMembers(const AExpression: string): TJsonObject;
    function WatchIndexOf(ANode: TTreeNode): Integer;
    function BreakpointCommand(const AKey: string): string;
    { the debugger's command that takes the breakpoint off (a line's, an address's) }
    function ClearCommand(const AKey: string): string;
    { Delphi's address breakpoint: its key in DebugBreakpoints ('@$<16 hex digits>|0', next to the lines'
      'file|line'); '' when AText is not an address ("$..." or decimal) }
    function AddressKey(const AText: string): string;
    function IsAddressKey(const AKey: string): Boolean;
    { Run > Add Breakpoint > Source / Address: the properties dialog with the place to fill in (the caret's file and
      line, the address typed); True when one was added }
    function AddBreakpointDialog(AAddress: Boolean): Boolean;
    procedure RefreshBreakpointList;
    procedure BreakpointDblClick(ASender: TObject; AIndex: Integer);
    { the CPU window from the debugger's cpu event: registers two a line, the code bytes at RIP, the stack }
    procedure FillCpu(AEvent: TJsonObject);
    { a breakpoint's properties (Delphi's): its extras' object (the caller frees it), one of them set }
    function BreakpointExtra(const AKey: string): TJsonObject;
    { the breakpoint properties dialog: condition, pass count, group, break, log message, eval expression.
      APlace: the place shown (bpShown) or filled in - a file and a line, or an address; AKey the breakpoint's key
      then (its default place in, the one chosen out) }
    function BreakpointPropertiesDialog(var AKey: string; APlace: TBreakpointPlace = bpShown): Boolean;
    { the breakpoints of a group, all on or off (Delphi's Enable Group / Disable Group) }
    procedure SetBreakpointGroupEnabled(const AGroup: string; AEnabled: Boolean);
    { a module load breakpoint on or off (the debugger told when it runs) }
    procedure SetModuleBreakpoint(const AModule: string; AOn: Boolean);
    { a watch on or off (Delphi's Enable Watch / Disable Watch) }
    procedure SetWatchEnabled(const AExpression: string; AEnabled: Boolean);
    { the group the chosen tab shows ('' the first) }
    function CurrentWatchGroup: string;
    procedure WatchTabChange(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
    { a watch into a group ('' the first) }
    procedure MoveWatchToGroup(const AExpression, AGroup: string);
  end;

{ a call stack's file in one of the platform's packages: the line table names it from where it was built
  (..\..\source\vcl\Vcl.Forms.pas), here it is in the platform's source folder; any other file as it is }
function PlatformFrameFile(const AFile: string): string;

implementation

{$REGION 'uses'}
uses
  Vcl.Terminal, Vcl.Commands, System.UITypes, System.Math, System.RegularExpressions, Win32.System.Threading, Vcl.Events, Vcl.Memo, Vcl.Edit, Vcl.Samples.Spin, Vcl.Labels, Vcl.CheckControls, System.Lang,
  Vcl.InputDialog, Vcl.Buttons, IdeShell, LumiProjectFile, IdeStrings, IdeMenus, IdeToolPaths, LumiTarget, LumiWsl;
{$ENDREGION}

{ the placeholder child: a node that has members shows its expander before they are read }
const
  DebugPlaceholder = '...';

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeDebuggerShell = class helper for TIdeDebugger
    function Shell: TIdeShell; inline;
  end;

function TIdeDebuggerShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeDebugger.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

destructor TIdeDebugger.Destroy;
begin
  FreeDebugger;
  inherited Destroy;
end;

procedure TIdeDebugger.FreeDebugger;
begin
  if Debugger = nil then
    Exit;
  Debugger.Stop;
  if Assigned(DebugReader) then
  begin
    DebugReader.WaitFor;
    FreeAndNil(DebugReader);
  end;
  FreeAndNil(Debugger);
end;

function TIdeDebugger.DebugFolder: string;
begin
  Result := if SessionFolder <> '' then SessionFolder else Shell.FFolder;
end;

procedure TIdeDebugger.FillCpu(AEvent: TJsonObject);
begin
  CpuList.Items.BeginUpdate;
  try
    CpuList.Items.Clear;
    var Registers := AEvent.O['registers'];
    var Names: TArray<string> := ['rax', 'rbx', 'rcx', 'rdx', 'rsi', 'rdi', 'rbp', 'rsp', 'r8', 'r9', 'r10', 'r11', 'r12',
      'r13', 'r14', 'r15', 'rip', 'eflags'];
    var Index := 0;
    while Index <= High(Names) do
    begin
      var Line := Format('%-6s %s', [UpperCase(Names[Index]), Registers.S[Names[Index]]]);
      if Index + 1 <= High(Names) then
        Line := Line + Format('    %-6s %s', [UpperCase(Names[Index + 1]), Registers.S[Names[Index + 1]]]);
      CpuList.Items.Add(Line);
      Inc(Index, 2);
    end;
    CpuList.Items.Add('');
    CpuList.Items.Add(Registers.S['rip'] + ': ' + AEvent.S['code']);
    CpuList.Items.Add('');
    var Stack := AEvent.A['stack'];
    for var Slot := 0 to Stack.Count - 1 do
      CpuList.Items.Add(Stack.S[Slot]);
  finally
    CpuList.Items.EndUpdate;
  end;
end;

function TIdeDebugger.DebugRunning: Boolean;
begin
  { a session told as ended is over, though the debugger's process (wsl.exe) may take a moment more }
  Result := InSession and Assigned(Debugger) and Debugger.Running;
end;

procedure TIdeDebugger.DebugSend(const AJson: string);
const
  { the commands that let the program go on (debug.resumed) }
  Going: array[0..5] of string = ('"continue"', '"step"', '"nextline"', '"next"', '"out"', '"runto"');
begin
  if not DebugRunning then
    Exit;
  Debugger.Write(AJson + #10);

  { the program goes on: continue, a step, out, run to }
  for var How in Going do
    if Pos('"cmd":' + How, AJson) > 0 then
      PublishEvent('debug.resumed', '{"how":' + How + '}');
end;

function TIdeDebugger.HasBreakpoint(const AFile: string; ALine: Integer): Boolean;
begin
  Result := DebugBreakpoints.IndexOf(LowerCase(AFile) + '|' + IntToStr(ALine)) >= 0;
end;

procedure TIdeDebugger.DebugWatch(const AExpression: string);
begin
  DebugSend('{"cmd":"watch","expr":' + JsonQuote(AExpression) + '}');
end;

procedure TIdeDebugger.ToggleBreakpoint;
begin
  var Editor := Shell.ActiveEditor;
  if (Editor = nil) or (Shell.Tabs.ActivePage = nil) then
    Exit;
  var FileName := Shell.Tabs.ActivePage.Hint;
  var Line := Editor.TextPosition.Line + 1;
  SetBreakpoint(FileName, Line, not HasBreakpoint(FileName, Line));
end;

procedure TIdeDebugger.SetBreakpoint(const AFile: string; ALine: Integer; AOn: Boolean; const ACondition: string);
begin
  var Key := LowerCase(AFile) + '|' + IntToStr(ALine);
  var Index := DebugBreakpoints.IndexOf(Key);
  if not AOn then
  begin
    if Index < 0 then
      Exit;
    DebugBreakpoints.Delete(Index);
    BreakpointConditions.Values[Key] := '';
    BreakpointExtras.Values[Key] := '';
    DebugSend('{"cmd":"clear","file":' + JsonQuote(ExtractFileName(AFile)) + ',"line":' + IntToStr(ALine) + '}');
  end
  else
  begin
    if Index < 0 then
      DebugBreakpoints.Add(Key);
    BreakpointConditions.Values[Key] := ACondition;
    DebugSend(BreakpointCommand(Key));
  end;
  RefreshBreakpointList;

  var Editor := Shell.EditorForFile(AFile);
  if Assigned(Editor) then
    Editor.Invalidate;
end;

procedure TIdeDebugger.LetGo(const ACommand: string);
begin
  if not DebugRunning or not DebugPaused then
    Exit;
  LeftFile := ExecutionFile;
  LeftLine := ExecutionLine;
  DebugPaused := False;
  ExecutionFile := '';
  DebugSend(ACommand);
  { the execution line is not one any more }
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    Shell.Tabs.Pages[I].Invalidate;
end;

procedure TIdeDebugger.DebugRun(const AStopAt: string);
begin
  { paused: on }
  if DebugRunning then
  begin
    LetGo('{"cmd":"continue"}');
    Exit;
  end;
  if not Shell.Runner.RunsHere then
    Exit;
  Shell.ProjectArea.CheckNotBuilding;
  { only this run's: one asked for before a build that failed is not this one's }
  PendingRunTo := '';
  Shell.BuildForDebugging := True;
  try
    Shell.ProjectArea.BuildWithDependencies('build');
  finally
    Shell.BuildForDebugging := False;
  end;
  if not Shell.LastBuildOk then
    Exit;
  if Shell.LastOutput = '' then
  begin
    Shell.Log(SRes(@SLogRunNoOutput));
    Exit;
  end;
  { the program's own arguments after it (lumidbg run <program> <arguments>); the host program in its place when
    the project has one (Project Options > Debugger) }
  var Target := Shell.Runner.RunTarget;
  if not FileExists(Target) then
  begin
    Shell.Log(SRes(@SLogRunHostMissing, [Target]));
    Exit;
  end;
  if not Shell.Runner.CanStart(Target) then
    Exit;
  PendingRunTo := AStopAt;
  try
    { started from outside (an agent, another program): its output comes as events, nobody types }
    StartDebugger(['run', Target] + Shell.Runner.RunArguments, Target, False,
      not InOutsideCommand and not IsQuiet and Shell.Runner.UsesTerminal(Target));
  except
    on E: EWsl do
      Shell.Log(SRes(@SRunWslFailed, [E.Message]), okError);
  end;
end;

procedure TIdeDebugger.ApplyDebuggerEnvironment;
begin
  var SymbolsFlag: string := if Shell.Options.LoadAllSymbols then '1' else '0';
  SetEnvironmentVariable('LUMIDBG_MODULE_SYMBOLS', PChar(SymbolsFlag));
  SetEnvironmentVariable('LUMIDBG_SYMBOLS', PChar(Shell.Options.SymbolPath));
  var ChildrenFlag: string := if Shell.Options.DebugChildren then '1' else '0';
  SetEnvironmentVariable('LUMIDBG_CHILDREN', PChar(ChildrenFlag));
end;

function TIdeDebugger.StartLinuxDebugger(const AArguments: TArray<string>; const AProgram: string): Boolean;
begin
  var Tool := ExtractFilePath(LumiExePath) + TargetNames[btLinux64] + '\lumidbg';
  if not FileExists(Tool) then
  begin
    Shell.Log(SRes(@SDebugNoLinuxDebugger), okError);
    Exit(False);
  end;
  try
    var Distribution := Shell.Runner.Distribution;
    var ChildrenFlag: string := if Shell.Options.DebugChildren then '1' else '0';
    var SymbolsFlag: string := if Shell.Options.LoadAllSymbols then '1' else '0';
    var Variables: TArray<string> := ['LUMIDBG_MODULE_SYMBOLS=' + SymbolsFlag, 'LUMIDBG_CHILDREN=' + ChildrenFlag];
    var Folder := ExtractFilePath(AProgram);
    if SameText(AProgram, Shell.Runner.RunTarget) then
    begin
      Folder := Shell.Runner.RunFolder;
      Variables := Shell.Runner.RunEnvironment + Variables + ['LUMIDBG_FOLDER=' + WslPath(Distribution, ExcludeTrailingPathDelimiter(Folder))];
    end;
    { run or profile, the program, its arguments }
    var Arguments := Copy(AArguments);
    Arguments[1] := WslPath(Distribution, AProgram);
    var Options := TProcOptions.Create;
    Options.TimeoutMs := 0;
    Options.Encoding := peUtf8;
    if IsInTerminal then
    begin
      { the debugger in the terminal, and a second one that carries its commands and events (LinuxRelay) }
      var Meeting := Format('/tmp/lumidbg-%d-%d/link', [GetCurrentProcessId, GetTickCount64]);
      Debugger := TProcessLink.Create(WslExe, Shell.Runner.LinuxArguments(Tool, ['--relay', Meeting], Folder, nil), Options);
      CloseHandle(Shell.Runner.StartInTerminal(WslExe,
        Shell.Runner.LinuxArguments(Tool, ['--terminal', Meeting] + Arguments, Folder, Variables), GetCurrentDir));
    end
    else
      Debugger := TProcessLink.Create(WslExe, Shell.Runner.LinuxArguments(Tool, Arguments, Folder, Variables), Options);
    Result := True;
  except
    on E: EWsl do
    begin
      Shell.Log(SRes(@SRunWslFailed, [E.Message]), okError);
      Result := False;
    end;
    on E: ETerminalError do
    begin
      FreeAndNil(Debugger);
      Shell.Log(E.Message, okError);
      Result := False;
    end;
  end;
end;

procedure TIdeDebugger.StartDebugger(const AArguments: TArray<string>; const AProgram: string; AElevated,
  AInTerminal: Boolean);
begin
  { the session before, and what it still had to tell }
  FreeDebugger;
  DebugTick(nil);
  LeftFile := '';
  LastDebugArguments := AArguments;
  LastDebugProgram := AProgram;
  LastDebugElevated := AElevated;
  ElevationWanted := False;
  if Shell.Options.EventClearOnRun and Assigned(EventLog) then
    EventLog.Items.Clear;
  ApplyDebuggerEnvironment;
  var Lumi := LumiExePath;
  { attached to a program of Windows: whatever the project is built for }
  IsInTerminal := AInTerminal and not AElevated;
  IsLinuxSession := Shell.Runner.IsForLinux and (AArguments[0] <> 'attach');
  if IsLinuxSession then
  begin
    if not StartLinuxDebugger(AArguments, AProgram) then
      Exit;
  end
  else
  begin
    var Options := TProcOptions.Create;
    Options.TimeoutMs := 0;
    Options.Encoding := peUtf8;
    { Project Options > Debugger: the program's working folder (lumidbg takes it, LUMIDBG_FOLDER) and its environment
      variables (lumidbg's, which the program inherits). Another program - a test, one profiled - starts in its own
      folder: the project's may be gone (Clean) }
    if (Shell.FFolder <> '') and SameText(AProgram, Shell.Runner.RunTarget) then
      Options.Env := Shell.Runner.RunEnvironment + ['LUMIDBG_FOLDER=' + Shell.Runner.RunFolder];
    { the program's log to the IDE (TLogRelay) }
    Options.Env := Options.Env + Shell.ProgramLog.RelayEnvironment;
    if IsInTerminal then
      Debugger := TTerminalLink.Create(ExtractFilePath(Lumi) + 'lumidbg.exe', AArguments, Options.Env, GetCurrentDir,
        function(const AExe: string; const AToolArguments: TArray<string>): THandle
        begin
          Result := Shell.Runner.StartInTerminal(AExe, AToolArguments, GetCurrentDir);
        end)
    else if AElevated then
    begin
      { the elevated start does not inherit the IDE's environment: its variables go with it }
      Debugger := TElevatedLink.Create(ExtractFilePath(Lumi) + 'lumidbg.exe', AArguments, Options.Env, GetCurrentDir);
    end
    else
      Debugger := TProcessLink.Create(ExtractFilePath(Lumi) + 'lumidbg.exe', AArguments, Options);
  end;
  ThreadList.Items.Clear;
  ThreadNames.Clear;
  ModuleList.Items.Clear;
  Shell.StartLeakReport(AProgram);
  try
    try
      Debugger.Start;
    except
      on E: Exception do
      begin
        FreeAndNil(Debugger);
        Shell.Log(if E is EElevationCancelled then SRes(@SElevateCancelled) else SRes(@SElevateFailed, [E.Message]));
        Exit;
      end;
    end;
  finally
    Shell.Runner.StopLeakReport;
  end;
  { its events, line by line, to the timer }
  InSession := True;
  Inc(SessionNumber);
  SessionStarted := False;
  SessionFolder := Shell.FFolder;
  var Source := Debugger;
  var Events := DebugEvents;
  var Number := SessionNumber;
  DebugReader := TThread.CreateAnonymousThread(
    procedure
    begin
      var Add := procedure(const ALine: string)
        begin
          { a heap string of its own (NewStr gives nil for an empty one) }
          var Item: PString;
          New(Item);
          Item^ := ALine;
          var List := Events.LockList;
          try
            List.Add(Item);
          finally
            Events.UnlockList;
          end;
        end;
      try
        var Line := '';
        while Source.ReadLine(Line, INFINITE) do
          Add(Line);
      finally
        { the debugger is gone: a session whose end it did not tell (it could not start the program, it crashed) }
        Add(Format('{"event":"closed","session":%d,"code":-1}', [Number]));
      end;
    end);
  DebugReader.FreeOnTerminate := False;
  DebugReader.Start;
  Shell.Log(SRes(@SDebugStarted, [ExtractFileName(AProgram)]));
  EnterDebugDesktop;
end;

procedure TIdeDebugger.EnterDebugDesktop;
begin
  if (Shell.Options.DebugDesktop = '') or (DesktopBeforeDebug <> '') then
    Exit;

  var Before := Shell.Desktops.DesktopText;
  NameBeforeDebug := Shell.Desktops.Current;
  BuiltInBeforeDebug := Shell.Desktops.BuiltIn;
  if Shell.Desktops.LoadDesktop(Shell.Options.DebugDesktop) then
    DesktopBeforeDebug := Before;
end;

procedure TIdeDebugger.LeaveDebugDesktop;
begin
  if DesktopBeforeDebug = '' then
    Exit;

  Shell.Desktops.ApplyDesktop(DesktopBeforeDebug);
  DesktopBeforeDebug := '';
  if NameBeforeDebug <> '' then
    Shell.Desktops.SetCurrent(NameBeforeDebug)
  else
    Shell.Desktops.SetBuiltIn(BuiltInBeforeDebug);
end;

procedure TIdeDebugger.DebugAttach;
begin
  if DebugRunning then
    Exit;
  var Programs := Shell.Runner.RunningPrograms;
  { the list shows what follows a name's last backslash: the folder under it, as the chosen one's detail }
  var Names: TArray<string> := nil;
  var Folders: TArray<string> := nil;
  for var Running in Programs do
  begin
    Names := Names + [Format('%s (%d)', [ExtractFileName(Running.FileName), Running.Id])];
    Folders := Folders + [ExtractFilePath(Running.FileName)];
  end;
  var Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SCmdRunAttach)), Names, nil, Folders);
  if (Chosen < 0) or (Chosen > High(Programs)) then
    Exit;
  { a program running elevated: only an elevated debugger may attach to it }
  var Elevated := not IdeIsElevated and ProcessIsElevated(Programs[Chosen].Id);
  if Elevated and not ConfirmElevation(SRes(@SElevateAttach, [ExtractFileName(Programs[Chosen].FileName)])) then
    Exit;
  StartDebugger(['attach', IntToStr(Programs[Chosen].Id)], Programs[Chosen].FileName, Elevated);
end;

function TIdeDebugger.FirstLineStop: string;
begin
  { the program's own begin: the last one in the first column (a routine's stands above it) }
  Result := '';
  var Main := Shell.ProjectArea.ProjectMainFile;
  if not FileExists(Main) or IsPackageFileName(Main) then
    Exit;
  var Lines := Shell.UnitText(Main).Replace(#13, '').Split([#10]);
  for var I := High(Lines) downto 0 do
    if SameText(Copy(Lines[I], 1, 5), 'begin') and ((Length(Lines[I]) = 5) or not CharInSet(Lines[I][6], ['A'..'Z', 'a'..'z', '0'..'9', '_'])) then
      Exit('{"cmd":"runto","file":' + JsonQuote(ExtractFileName(Main)) + ',"line":' + IntToStr(I + 1) + '}');
end;

procedure TIdeDebugger.DebugStep(AInto: Boolean);
begin
  { not started: Delphi starts it and stops at the program's first line }
  if not DebugRunning then
    DebugRun(FirstLineStop)
  else
    LetGo(if AInto then '{"cmd":"step"}' else '{"cmd":"next"}');
end;

procedure TIdeDebugger.DebugNextLine;
begin
  if not DebugRunning then
    DebugRun(FirstLineStop)
  else
    LetGo('{"cmd":"nextline","folder":' + JsonQuote(Shell.FFolder) + '}');
end;

procedure TIdeDebugger.DebugStop;
begin
  if DebugRunning then
    DebugSend('{"cmd":"stop"}');
end;

procedure TIdeDebugger.EndSession;
begin
  if not InSession then
    Exit;
  var IsAttached := (Length(LastDebugArguments) > 0) and (LastDebugArguments[0] = 'attach');
  try
    if IsAttached then
      DebugSend('{"cmd":"detach"}')
    else
      DebugStop;
  except
    { it ends just now }
    on Exception do;
  end;
  var Until_ := GetTickCount64 + 5000;
  while InSession and (GetTickCount64 < Until_) do
  begin
    Sleep(5);
    { nothing is started again with other rights }
    ElevationWanted := False;
    DebugTick(nil);
  end;
  { it does not answer: ended by hand }
  if InSession then
  begin
    FreeDebugger;
    ElevationWanted := False;
    DebugTick(nil);
  end;
  ElevationWanted := False;
end;

procedure TIdeDebugger.SessionOver(AEvent: TJsonObject);
begin
  InSession := False;
  ProgramId := 0;
  SessionFolder := '';
  PublishEvent('debug.ended', AEvent.ToJSON(True));
  Shell.Runner.ProgramEnded;
  DebugPaused := False;
  ExecutionFile := '';
  CallStack.Items.Clear;
  LocalVariables.RootNodes.Clear;
  LocalVariables.Invalidate;
  RefreshWatches;
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    Shell.Tabs.Pages[I].Invalidate;
  LeaveDebugDesktop;
end;

procedure TIdeDebugger.TakeEvent(const ALine: string);
begin
  try
    RecentEvents := RecentEvents + [Copy(ALine, 1, 140)];
    if Length(RecentEvents) > 14 then
      Delete(RecentEvents, 0, Length(RecentEvents) - 14);
    DebugEvent(ALine);
  except
    on E: Exception do
    begin
      LastDebugError := E.ClassName + ': ' + E.Message + ' (' + Copy(ALine, 1, 80) + ')';
      Shell.Log(LastDebugError);
    end;
  end;
end;

function TIdeDebugger.TakeAnswer(const AId: string): Boolean;

  function IsAnswer(const ALine: string): Boolean;
  begin
    Result := False;
    if Pos(AId, ALine) = 0 then
      Exit;
    var Event := ParseJsonObject(ALine);
    if Event = nil then
      Exit;
    try
      var Kind := Event.S['event'];
      Result := ((Kind = 'value') or (Kind = 'members') or (Kind = 'heap')) and (Event.S['id'] = AId);
    finally
      Event.Free;
    end;
  end;

begin
  Result := False;
  var Line := '';
  var List := DebugEvents.LockList;
  try
    for var I := 0 to List.Count - 1 do
      if IsAnswer(PString(List[I])^) then
      begin
        Line := PString(List[I])^;
        Dispose(PString(List[I]));
        List.Delete(I);
        Result := True;
        Break;
      end;
  finally
    DebugEvents.UnlockList;
  end;
  if Result then
    TakeEvent(Line);
end;

procedure TIdeDebugger.DebugTick(Sender: TObject);
begin
  var Lines: TArray<string> := nil;
  var List := DebugEvents.LockList;
  try
    for var Index := 0 to List.Count - 1 do
    begin
      Lines := Lines + [PString(List[Index])^];
      Dispose(PString(List[Index]));
    end;
    List.Clear;
  finally
    DebugEvents.UnlockList;
  end;
  for var Line in Lines do
    TakeEvent(Line);
  { the debugger could not start the program or attach without administrator rights: once it has ended, again
    elevated with the user's consent }
  if ElevationWanted and (Lines = nil) and not DebugRunning then
  begin
    ElevationWanted := False;
    var Message_ := if (Length(LastDebugArguments) > 0) and (LastDebugArguments[0] = 'attach') then @SElevateAttach else @SElevateDebug;
    if ConfirmElevation(SRes(Message_, [ExtractFileName(LastDebugProgram)])) then
      StartDebugger(LastDebugArguments, LastDebugProgram, True);
  end;
end;

procedure TIdeDebugger.DebugEvent(const ALine: string);
begin
  var Event := ParseJsonObject(ALine);
  if Event = nil then
    Exit;
  try
    var Kind := Event.S['event'];
    { the reader's own: the debugger is gone }
    if Kind = 'closed' then
    begin
      if InSession and (Event.I['session'] = SessionNumber) then
      begin
        if SessionStarted then
          Shell.Log(SRes(@SDebugLost), okError);
        SessionOver(Event);
      end;
      Exit;
    end;
    if Kind = 'started' then
      SessionStarted := True;
    { the debugger's events as the IDE's (debug.paused and debug.ended where they are handled) }
    var Published := if Kind = 'started' then 'debug.started' else if Kind = 'output' then 'debug.output'
      else if Kind = 'module' then 'debug.moduleLoaded' else if Kind = 'thread' then 'debug.thread'
      else if Kind = 'exception' then 'debug.exception' else '';
    if Published <> '' then
      PublishEvent(Published, Event.ToJSON(True));
    { the program under the debugger: Diagnostic Tools watches it }
    if (Kind = 'started') and Event.Contains('process') then
    begin
      if not IsLinuxSession then
      begin
        ProgramId := Cardinal(Event.I['process']);
        Shell.DiagTools.Attach(Event.I['process'], Shell.LastOutput);
      end;
      Shell.Runner.ProgramStarted;
    end;
    { the event log: its time and what it said (stack and value answers are the panels') }
    { the kind's messages (Options > Event Log): breakpoints, the process, threads, modules, the output }
    var Category := if (Kind = 'breakpoint') or (Kind = 'stopped') or (Kind = 'where') or (Kind = 'log') then 'breakpoints'
      else if (Kind = 'started') or (Kind = 'ready') or (Kind = 'exited') or (Kind = 'error') or (Kind = 'exception') or (Kind = 'process') then 'process'
      else if Kind = 'thread' then 'thread' else if Kind = 'module' then 'module' else if Kind = 'output' then 'output' else '';
    var Logged := (Category = '') or (Pos(',' + Category + ',', ',' + Shell.Options.HiddenEvents + ',') = 0);
    if Assigned(EventLog) and Logged and (Kind <> 'stack') and (Kind <> 'value') and (Kind <> 'locals') then
    begin
      var Said := Kind;
      if Event.Contains('reason') then
        Said := Said + ' ' + Event.S['reason'];
      if Event.Contains('file') and (Event.S['file'] <> '') then
        Said := Said + Format(' %s(%d)', [ExtractFileName(Event.S['file']), Event.I['line']]);
      if Event.Contains('code') then
        Said := Said + ' ' + Event.S['code'];
      if Event.Contains('text') then
        Said := Said + ' ' + Trim(Event.S['text']);
      { a child process: its id, what happened, its program }
      if Kind = 'process' then
        Said := Said + Format(' %d %s %s', [Event.I['id'], Event.S['state'], ExtractFileName(Event.S['path'])]).TrimRight;
      if Event.Contains('value') and (Kind = 'log') then
        Said := Said + ' ' + Event.S['value'];
      EventLog.Items.Add(FormatDateTime('hh:nn:ss.zzz', Now) + '  ' + Said);
      { its length: the oldest go }
      if Shell.Options.EventLength > 0 then
        while EventLog.Items.Count > Shell.Options.EventLength do
          EventLog.Items.Delete(0);
    end;
    if Kind = 'ready' then
    begin
      { the breakpoints, then on }
      for var Key in DebugBreakpoints do
        if BreakpointEnabled(Key) then
          DebugSend(BreakpointCommand(Key));
      for var Module in ModuleBreakpoints do
        DebugSend('{"cmd":"modulebreak","name":' + JsonQuote(Module) + '}');
      if PendingRunTo <> '' then
        DebugSend(PendingRunTo)
      else
        DebugSend('{"cmd":"continue"}');
      PendingRunTo := '';
    end
    else if (Kind = 'stopped') and (Event.S['reason'] = 'exception') and
      not ExceptionStops(Shell.Options, LastExceptionClass, LastExceptionMessage, DebugFolder) then
    begin
      { an exception not to stop at (its class ignored, or language exceptions not notified): on to the program }
      Shell.Log(SRes(@SDebugExceptionIgnored, [LastExceptionClass]));
      DebugSend('{"cmd":"continue"}');
    end
    else if Kind = 'current' then
      MarkCurrentThread(Event.I['thread'])
    else if Kind = 'stopped' then
    begin
      PublishEvent('debug.paused', Event.ToJSON(True));
      DebugFrame := 0;
      StopReason := Event.S['reason'];
      if Event.Contains('thread') then
        MarkCurrentThread(Event.I['thread']);
      DebugPaused := True;
      if Event.S['reason'] = 'exception' then
      begin
        Shell.Log(SRes(@SDebugStoppedException));
        { a language exception: Delphi's notification (break or continue, this type or this message ignored from
          now on) - after this event is handled, not in a run without a person }
        if (LastExceptionClass <> '') and not IsQuiet and not Vcl.Base.Forms.Application.Unattended then
          Vcl.Base.Forms.Queue(procedure begin ExceptionNotice; end);
      end
      else if Event.S['reason'] = 'pause' then
        Shell.Log(SRes(@SDebugPaused));
      ExecutionLine := Event.I['line'];
      ExecutionFile := Event.S['file'];
      { the unit: the project's file of that name (the line table may hold another path) }
      var Found := ExecutionFile;
      for var Candidate in Shell.SearchFiles('*.pas;*.fpr;*.dpr', DebugFolder) do
        if SameText(ExtractFileName(Candidate), ExtractFileName(ExecutionFile)) then
          Found := Candidate;
      ExecutionFile := Found;
      if FileExists(Found) and (ExecutionLine > 0) then
      begin
        var Editor := Shell.OpenFile(Found);
        if Assigned(Editor) then
        begin
          Editor.TextPosition := GetPosition(1, ExecutionLine - 1);
          Editor.Invalidate;
        end;
      end;
      DebugSend('{"cmd":"stack"}');
      DebugSend('{"cmd":"locals"}');
      DebugSend('{"cmd":"cpu"}');
      RefreshWatches;
      Shell.Log(SRes(@SDebugStopped, [ExtractFileName(Found), ExecutionLine]));
    end
    else if Kind = 'cpu' then
      FillCpu(Event)
    else if Kind = 'stack' then
    begin
      CallStack.Items.Clear;
      CallStackPlaces := nil;
      var Frames := Event.A['frames'];
      for var Index := 0 to Frames.Count - 1 do
      begin
        var Frame := Frames.O[Index];
        var Place: TCodePlace;
        Place.FileName := Frame.S['file'];
        Place.Line := Frame.I['line'];
        Place.Column := 1;
        for var Candidate in Shell.SearchFiles('*.pas;*.fpr;*.dpr', DebugFolder) do
          if SameText(ExtractFileName(Candidate), ExtractFileName(Place.FileName)) then
            Place.FileName := Candidate;
        Place.FileName := PlatformFrameFile(Place.FileName);
        CallStackPlaces := CallStackPlaces + [Place];
        var Shown := if Frame.S['routine'] <> '' then Frame.S['routine']
          else if Frame.S['module'] <> '' then Frame.S['module'] + '+' + Frame.S['offset'] else Frame.S['address'];
        { the arguments' values (Delphi's Unit1.TForm1.Button1Click($2D51E80)) }
        if Frame.Contains('arguments') and (Frame.A['arguments'].Count > 0) then
        begin
          var Values: TArray<string> := nil;
          for var ArgumentIndex := 0 to Frame.A['arguments'].Count - 1 do
            Values := Values + [Frame.A['arguments'].O[ArgumentIndex].S['value']];
          Shown := Shown + '(' + string.Join(', ', Values) + ')';
        end;
        if Frame.B['known'] then
          Shown := Shown + Format('  %s(%d)', [ExtractFileName(Place.FileName), Place.Line]);
        CallStack.Items.Add(Shown);
      end;
      { stopped where the project has no source (an exception in the RTL, a pause): its first frame in the project }
      if DebugPaused and not FileExists(ExecutionFile) then
        for var Place in CallStackPlaces do
          if FileExists(Place.FileName) and SameText(Copy(Place.FileName, 1, Length(DebugFolder)), DebugFolder) and (Place.Line > 0) then
          begin
            ExecutionFile := Place.FileName;
            ExecutionLine := Place.Line;
            var Editor := Shell.OpenFile(Place.FileName);
            if Assigned(Editor) then
            begin
              Editor.TextPosition := GetPosition(1, Place.Line - 1);
              Editor.Invalidate;
            end;
            Break;
          end;
      Shell.ShowBottomPanel('callstack');
    end
    else if Kind = 'locals' then
    begin
      { the ones opened before open again (the same routine, the next stop) }
      var Opened := TStringList.Create;
      try
        Shell.KeepOpened(LocalVariables.RootNodes, Opened);
        LocalVariables.RootNodes.Clear;
        var Variables := Event.A['variables'];
        for var Index := 0 to Variables.Count - 1 do
        begin
          var Variable := Variables.O[Index];
          SetDebugNodeValue(TTreeNode(LocalVariables.RootNodes.Add), Variable.S['name'], Variable.S['name'], Variable.S['value'],
            Variable.Contains('expandable') and Variable.B['expandable'], Variable.S['type']);
        end;
        Shell.OpenAgain(LocalVariables.RootNodes, Opened);
      finally
        Opened.Free;
      end;
      LocalVariables.Invalidate;
    end
    else if (Kind = 'members') or (Kind = 'heap') then
      DebugValues.Add(Event.S['id'] + '=' + ALine)
    else if Kind = 'value' then
    begin
      var Id := Event.S['id'];
      var Text := if Event.B['ok'] then Event.S['value'] else Event.S['error'];
      if Id.StartsWith('watch:') then
      begin
        var Index := StrToIntDef(Copy(Id, 7, MaxInt), -1);
        var Row := -1;
        for var RowIndex := 0 to High(WatchRows) do
          if WatchRows[RowIndex] = Index then
            Row := RowIndex;
        if (Index >= 0) and (Index < WatchExpressions.Count) and (Row >= 0) and (Row < Watches.RootNodes.Count) and
          (DisabledWatches.IndexOf(WatchExpressions[Index]) < 0) then
        begin
          var Node := Watches.RootNodes[Row];
          SetDebugNodeValue(Node, WatchExpressions[Index], WatchExpressions[Index], Text,
            Event.B['ok'] and Event.Contains('expandable') and Event.B['expandable'], if Event.B['ok'] then Event.S['type'] else '');
          { an opened watch: its members again (they may have changed) }
          if Node.Expanded then
            LoadDebugMembers(Node, True);
          Watches.Invalidate;
        end;
      end
      else
        { the value tip's and Evaluate's: through the visualizers too }
        DebugValues.Add(Id + '=' + (if Event.B['ok'] then VisualizedValue(Event.S['type'], Text) else Text));
    end
    else if Kind = 'thread' then
    begin
      var Line := Event.S['id'];
      var At := -1;
      for var Index := 0 to ThreadList.Items.Count - 1 do
        if ThreadLineId(ThreadList.Items[Index].Caption) = Line then
          At := Index;
      if Event.S['state'] = 'exited' then
      begin
        if At >= 0 then
          ThreadList.Items.Delete(At);
        ThreadNames.Values[Line] := '';
      end
      else if At < 0 then
        ThreadList.Items.Add(ThreadLine(Line, False));
    end
    else if Kind = 'threadname' then
    begin
      { its name in its line (the current mark kept) }
      var Named := Event.S['id'];
      ThreadNames.Values[Named] := Event.S['name'];
      for var Index := 0 to ThreadList.Items.Count - 1 do
        if ThreadLineId(ThreadList.Items[Index].Caption) = Named then
          ThreadList.Items[Index].Caption := ThreadLine(Named, ThreadList.Items[Index].Caption.EndsWith('*'));
      ThreadList.Invalidate;
    end
    else if Kind = 'watch' then
    begin
      if Event.Contains('error') then
        Shell.Log(Event.S['expr'] + ': ' + Event.S['error']);
    end
    else if Kind = 'module' then
      ModuleList.Items.Add(Event.S['base'] + '   ' + Event.S['path'])
    else if Kind = 'output' then
      Shell.Log(TrimRight(Event.S['text']))
    else if Kind = 'exception' then
    begin
      LastExceptionClass := Event.S['class'];
      LastExceptionMessage := Event.S['message'];
      LastExceptionCode := Event.S['code'];
      Shell.DiagTools.AddEvent(SRes(@SDiagException, [Trim(LastExceptionClass + ' ' + LastExceptionMessage)]));
      if LastExceptionClass <> '' then
        Shell.Log(SRes(@SDebugLanguageException, [LastExceptionClass, LastExceptionMessage]))
      else
        Shell.Log(SRes(@SDebugException, [Event.S['code'], Event.S['address']]));
    end
    else if Kind = 'error' then
    begin
      Shell.Log(Event.S['message']);
      { a step or a run-to refused (no code on that line): the program stands where it did - at its start: it goes }
      if Event.B['stopped'] and not DebugPaused then
        if LeftFile = '' then
          DebugSend('{"cmd":"continue"}')
        else
        begin
          DebugPaused := True;
          ExecutionFile := LeftFile;
          ExecutionLine := LeftLine;
          for var Index := 0 to Shell.Tabs.PageCount - 1 do
            Shell.Tabs.Pages[Index].Invalidate;
        end;
      { Windows: the program needs elevation (740), or it runs elevated (5, attach) - asked when it has ended }
      if ((Event.I['code'] = 740) or (Event.I['code'] = 5)) and not LastDebugElevated and not IdeIsElevated then
        ElevationWanted := True;
    end
    else if Kind = 'profile' then
    begin
      Shell.Runner.ProfileEvents.Add(ALine);
      if Event.S['kind'] = 'total' then
        Shell.Runner.ShowProfile;
    end
    else if Kind = 'exited' then
    begin
      LastExitCode := Event.I['code'];
      if Event.B['detached'] and Assigned(Debugger) then
        Debugger.LeaveProgram;
      SessionOver(Event);
      if IsInTerminal and not Event.B['detached'] then
        Shell.Runner.TerminalEnded(LastExitCode);
      { let go of (Detach): it runs on, it has not ended }
      if Event.B['detached'] then
        Shell.Log(SRes(@SDebugDetached, [ExtractFileName(LastDebugProgram)]))
      else
        Shell.Log(SRes(@SLogRunEnded, [ExtractFileName(LastDebugProgram), Event.I['code']]));
      Shell.ShowLeaks;
    end;
  finally
    Event.Free;
  end;
end;

function TIdeDebugger.DebugEvaluate(const AExpression: string; ACalls: Boolean): string;
begin
  Result := '';
  if not DebugRunning or not DebugPaused or (Trim(AExpression) = '') then
    Exit;
  Inc(DebugSerial);
  var Id := 'eval:' + IntToStr(DebugSerial);
  Result := DebugAnswer('{"cmd":"eval","expr":' + JsonQuote(AExpression) + ',"frame":' + IntToStr(DebugFrame) + ',"id":"' + Id + '"' +
    (if ACalls then ',"calls":true' else '') + '}', Id);
end;

procedure TIdeDebugger.Settle;
begin
  DebugEvaluate('0');
  DebugTick(nil);
end;

function TIdeDebugger.DebugAssign(const AExpression, AValue: string): string;
begin
  Result := '';
  if not DebugRunning or not DebugPaused or (Trim(AExpression) = '') then
    Exit;
  Inc(DebugSerial);
  var Id := 'eval:' + IntToStr(DebugSerial);
  Result := DebugAnswer('{"cmd":"set","expr":' + JsonQuote(Trim(AExpression)) + ',"value":' + JsonQuote(Trim(AValue)) + ',"frame":' + IntToStr(DebugFrame) + ',"id":"' + Id + '"}', Id);
  DebugSend('{"cmd":"locals","frame":' + IntToStr(DebugFrame) + '}');
  RefreshWatches;
end;

{ a command whose answer is a "value" event with this id, waited for. The first one after a stop comes after the call
  stack, whose names have the packages' debug information read: half a second to over one, more on a busy machine }
function TIdeDebugger.DebugAnswer(const ACommand, AId: string; ATimeout: Integer): string;
begin
  Result := '';
  var Id := AId;
  DebugSend(ACommand);
  var Until_ := GetTickCount64 + UInt64(ATimeout);
  while (DebugValues.IndexOfName(Id) < 0) and DebugRunning and (GetTickCount64 < Until_) do
  begin
    Sleep(5);
    TakeAnswer(Id);
  end;
  if DebugValues.IndexOfName(Id) < 0 then
    TakeAnswer(Id);
  var Answer := DebugValues.IndexOfName(Id);
  if Answer >= 0 then
  begin
    Result := DebugValues.ValueFromIndex[Answer];
    DebugValues.Delete(Answer);
  end;
end;

function TIdeDebugger.CurrentWatchGroup: string;
begin
  Result := if (WatchTabs.TabIndex > 0) and (WatchTabs.TabIndex < WatchTabs.Items.Count) then
    WatchTabs.Items[WatchTabs.TabIndex].Caption else '';
end;

procedure TIdeDebugger.WatchTabChange(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
begin
  { the rows rebuilt once the tab is chosen }
  Vcl.Base.Forms.Queue(procedure begin RefreshWatches; end);
end;

procedure TIdeDebugger.MoveWatchToGroup(const AExpression, AGroup: string);
begin
  if WatchExpressions.IndexOf(AExpression) < 0 then
    Exit;
  WatchGroups.Values[AExpression] := Trim(AGroup);
  RefreshWatches;
end;

procedure TIdeDebugger.RefreshWatches;
begin
  { the groups' tabs: the first, then each group named (the chosen one kept) }
  var Chosen := CurrentWatchGroup;
  var Names: TArray<string> := [SRes(@SWatchGroupDefault)];
  for var Expression in WatchExpressions do
  begin
    var Group := WatchGroups.Values[Expression];
    if (Group <> '') and not IsListed(Group, Names) then
      Names := Names + [Group];
  end;
  var SameTabs := WatchTabs.Items.Count = Length(Names);
  if SameTabs then
    for var Index := 0 to High(Names) do
      SameTabs := SameTabs and (WatchTabs.Items[Index].Caption = Names[Index]);
  if not SameTabs then
  begin
    WatchTabs.Items.Clear;
    for var Name in Names do
      WatchTabs.Items.Add(Name);
    var Back := 0;
    for var Index := 1 to High(Names) do
      if SameText(Names[Index], Chosen) then
        Back := Index;
    WatchTabs.TabIndex := Back;
  end;
  Chosen := CurrentWatchGroup;
  WatchRows := nil;
  for var Index := 0 to WatchExpressions.Count - 1 do
    if SameText(WatchGroups.Values[WatchExpressions[Index]], Chosen) then
      WatchRows := WatchRows + [Index];
  for var Row := 0 to High(WatchRows) do
  begin
    var Index := WatchRows[Row];
    var Node := if Row < Watches.RootNodes.Count then Watches.RootNodes[Row] else TTreeNode(Watches.RootNodes.Add);
    { a new expression in this place: its old members go }
    if Node.Hint <> WatchExpressions[Index] then
    begin
      Node.Children.Clear;
      Node.Expanded := False;
    end;
    Node.Text := WatchExpressions[Index];
    Node.Hint := WatchExpressions[Index];
    if DisabledWatches.IndexOf(WatchExpressions[Index]) >= 0 then
    begin
      Node.Text := WatchExpressions[Index] + ' = ' + SRes(@SWatchDisabled);
      Node.Children.Clear;
    end
    else if DebugPaused then
      DebugSend('{"cmd":"eval","expr":' + JsonQuote(WatchExpressions[Index]) + ',"frame":' + IntToStr(DebugFrame) +
        ',"id":"watch:' + IntToStr(Index) + '"}')
    else
      Node.Children.Clear;
  end;
  while Watches.RootNodes.Count > Length(WatchRows) do
    Watches.RootNodes.Delete(Watches.RootNodes.Count - 1);
  { the groups of watches no longer listed }
  for var Index := WatchGroups.Count - 1 downto 0 do
    if WatchExpressions.IndexOf(WatchGroups.Names[Index]) < 0 then
      WatchGroups.Delete(Index);
  { the switched-off ones still listed }
  for var Index := DisabledWatches.Count - 1 downto 0 do
    if WatchExpressions.IndexOf(DisabledWatches[Index]) < 0 then
      DisabledWatches.Delete(Index);
  Watches.Invalidate;
  Shell.Desktops.SaveProjectDesktop;
end;

function TIdeDebugger.WatchIndexOf(ANode: TTreeNode): Integer;
begin
  Result := -1;
  if ANode = nil then
    Exit;
  while Assigned(ANode.Parent) do
    ANode := ANode.Parent;
  for var Index := 0 to Watches.RootNodes.Count - 1 do
    if (Watches.RootNodes[Index] = ANode) and (Index <= High(WatchRows)) then
      Exit(WatchRows[Index]);
end;

procedure TIdeDebugger.WatchNodeDblClick(ANode: TTreeNode);
begin
  { a watch itself (not one of its members): its expression }
  if Assigned(ANode) and (ANode.Parent = nil) then
    WatchDblClick(Watches, WatchIndexOf(ANode));
end;

procedure TIdeDebugger.SetDebugNodeValue(ANode: TTreeNode; const AName, AExpression, AValue: string; AExpandable: Boolean;
  const AType: string);
begin
  ANode.Text := AName + ' = ' + VisualizedValue(AType, AValue);
  ANode.Hint := AExpression;
  if not AExpandable then
    ANode.Children.Clear
  else if ANode.Children.Count = 0 then
    ANode.AddChild(DebugPlaceholder);
end;

function TIdeDebugger.DebugMembers(const AExpression: string): TJsonObject;
begin
  Result := nil;
  if not DebugRunning or not DebugPaused or (Trim(AExpression) = '') then
    Exit;
  Inc(DebugSerial);
  var Id := 'members:' + IntToStr(DebugSerial);
  var Answer := DebugAnswer('{"cmd":"members","expr":' + JsonQuote(AExpression) + ',"frame":' + IntToStr(DebugFrame) + ',"id":"' + Id + '"}', Id);
  var Doc := ParseJsonObject(Answer);
  if Doc = nil then
    Exit;
  if Doc.B['ok'] and Doc.Contains('items') then
    Result := Doc
  else
    Doc.Free;
end;

function TIdeDebugger.DebugStrings(const AExpression: string; out AStrings: TArray<string>): Boolean;
begin
  AStrings := nil;
  var Members := DebugMembers(AExpression);
  Result := Members <> nil;
  if not Result then
    Exit;
  try
    AStrings := VisualizedStrings(Members.ToJSON(False));
  finally
    Members.Free;
  end;
end;

procedure TIdeDebugger.ShowStringsVisualizer(const AExpression: string);
begin
  var Strings: TArray<string>;
  if not DebugStrings(AExpression, Strings) then
    Exit;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SStringsVisualizer)).Replace('...', '') + ': ' + AExpression, dsMedium);
  try
    Dialog.BorderStyle := bsSizeable;
    var Shown := TMemo.Create(Dialog);
    Shown.Parent := Dialog;
    Shown.ReadOnly := True;
    Shown.ScrollBars := ssBoth;
    Shown.WordWrap := False;
    Shown.Text := string.Join(sLineBreak, Strings);
    Shell.ArrangeDialog(Dialog, []);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeDebugger.FillInspector(ATree: TTreeView; const AExpression: string);
begin
  ATree.RootNodes.Clear;
  var Root := TTreeNode(ATree.RootNodes.Add);
  { expandable until the debugger says it has no members }
  SetDebugNodeValue(Root, AExpression, AExpression, DebugEvaluate(AExpression, True), True);
  LoadDebugMembers(Root, True);
  if (Root.Children.Count = 1) and (Root.Children[0].Text = DebugPlaceholder) then
    Root.Children.Clear;
  Root.Expanded := Root.Children.Count > 0;
  ATree.Invalidate;
end;

procedure TIdeDebugger.InspectorNodeDblClick(ANode: TTreeNode);
begin
  { a member: inspected on its own (the root is the inspector's already) }
  if Assigned(ANode) and (ANode.Parent <> nil) and (ANode.Hint <> '') then
    ShowInspector(ANode.Hint);
end;

procedure TIdeDebugger.ShowInspector(const AExpression: string);
begin
  if not DebugPaused or (Trim(AExpression) = '') then
    Exit;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdRunInspect)).Replace('...', '') + ': ' + Trim(AExpression), dsMedium);
  try
    Dialog.BorderStyle := bsSizeable;
    var Tree := TTreeView.Create(Dialog);
    Tree.ToggleOnNodeClick := False;
    Tree.Parent := Dialog;
    Tree.OnNodeExpand := DebugNodeExpand;
    Tree.OnNodeDblClick := InspectorNodeDblClick;
    FillInspector(Tree, Trim(AExpression));
    Shell.ArrangeDialog(Dialog, []);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeDebugger.ShowEvaluate(const AExpression: string);
begin
  if not DebugPaused then
    Exit;
  var Dialog := Shell.ModalDialog(DialogCaption(SRes(@SCmdRunEvaluate)), dsMedium);
  try
    var AddLabel := procedure(const ACaption: string; ABox: TWinControl)
      begin
        var Caption := TLabel.Create(Dialog);
        Caption.Parent := Dialog;
        Caption.Caption := ACaption;
        Caption.FocusControl := ABox;
        ABox.Parent := Dialog;
      end;
    var Expression := TEdit.Create(Dialog);
    AddLabel(SRes(@SEvaluateExpression), Expression);
    Expression.Text := Trim(AExpression);
    var Answer := TMemo.Create(Dialog);
    AddLabel(SRes(@SEvaluateResult), Answer);
    Answer.ReadOnly := True;
    Answer.ScrollBars := ssVertical;
    var NewValue := TEdit.Create(Dialog);
    AddLabel(SRes(@SEvaluateNewValue), NewValue);

    { "Name := value" typed in the expression changes it too }
    var Evaluate := procedure
      begin
        var Assignment := Pos(':=', Expression.Text);
        Answer.Text := if Assignment > 0 then DebugAssign(Copy(Expression.Text, 1, Assignment - 1),
          Copy(Expression.Text, Assignment + 2, MaxInt)) else DebugEvaluate(Trim(Expression.Text), True);
        Expression.SelectAll;
      end;
    var AddButton := function(const ACaption: string; const AAction: TProc): TButton
      begin
        Result := TButton.Create(Dialog);
        Result.Parent := Dialog;
        Result.Caption := ACaption;
        Result.OnClick := ToolButtonHandler(AAction);
      end;
    AddButton(SRes(@SEvaluateButton), Evaluate).Default := True;
    AddButton(SRes(@SEvaluateModify), procedure
      begin
        if (Trim(Expression.Text) <> '') and (Trim(NewValue.Text) <> '') then
          Answer.Text := DebugAssign(Expression.Text, NewValue.Text);
      end);
    AddButton(DialogCaption(SRes(@SCmdRunAddWatch)), procedure begin AddWatch(Trim(Expression.Text)); end);
    AddButton(PlainCaption(SRes(@SCmdRunInspect)), procedure begin ShowInspector(Trim(Expression.Text)); end);

    var Bar := Shell.DialogBar(Dialog);
    var CloseButton := TButton.Create(Dialog);
    CloseButton.Parent := Bar;
    CloseButton.Caption := SRes(@SDialogClose);
    CloseButton.ModalResult := mrCancel;
    CloseButton.Cancel := True;
    CloseButton.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    Shell.ArrangeDialog(Dialog, []);
    Dialog.ActiveControl := Expression;
    if Expression.Text <> '' then
      Evaluate();
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeDebugger.LoadDebugMembers(ANode: TTreeNode; AReload: Boolean);
begin
  { read already (no placeholder): only again when asked }
  var Placeholder := (ANode.Children.Count = 1) and (ANode.Children[0].Hint = '') and (ANode.Children[0].Text = DebugPlaceholder);
  if not Placeholder and not AReload then
    Exit;
  var Answer := DebugMembers(ANode.Hint);
  if Answer = nil then
    Exit;
  try
    var Items := Answer.A['items'];
    var Opened := TStringList.Create;
    try
      Shell.KeepOpened(ANode.Children, Opened);
      ANode.Children.Clear;
      for var Index := 0 to Items.Count - 1 do
      begin
        var Item := Items.O[Index];
        SetDebugNodeValue(ANode.AddChild(''), Item.S['name'], Item.S['expr'], Item.S['value'], Item.B['expandable'], Item.S['type']);
      end;
      Shell.OpenAgain(ANode.Children, Opened);
    finally
      Opened.Free;
    end;
  finally
    Answer.Free;
  end;
end;

procedure TIdeDebugger.DebugNodeExpand(ANode: TTreeNode);
begin
  LoadDebugMembers(ANode, False);
end;

procedure TIdeDebugger.AddWatch(const AExpression: string);
begin
  if Trim(AExpression) = '' then
    Exit;
  WatchExpressions.Add(Trim(AExpression));
  if CurrentWatchGroup <> '' then
    WatchGroups.Values[Trim(AExpression)] := CurrentWatchGroup;
  RefreshWatches;
  Shell.ShowBottomPanel('watches');
end;

{ a watch's expression changed (empty: the watch removed) }
procedure TIdeDebugger.WatchDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= WatchExpressions.Count) then
    Exit;
  var Expression := WatchExpressions[AIndex];
  if not InputQuery(DialogCaption(SRes(@SCmdRunAddWatch)), SRes(@SPromptExpression), Expression) then
    Exit;
  if Trim(Expression) = '' then
    WatchExpressions.Delete(AIndex)
  else
    WatchExpressions[AIndex] := Trim(Expression);
  RefreshWatches;
end;

{ the debugger's break command for "file|line" (with its condition) }
function TIdeDebugger.IsAddressKey(const AKey: string): Boolean;
begin
  Result := AKey.StartsWith('@');
end;

function TIdeDebugger.AddressKey(const AText: string): string;
begin
  var Address: UInt64;
  if not TryStrToUInt64(Trim(AText), Address) or (Address = 0) then
    Exit('');

  Result := '@$' + IntToHex(Address, 16) + '|0';
end;

function TIdeDebugger.ClearCommand(const AKey: string): string;
begin
  var Bar := Pos('|', AKey);
  if IsAddressKey(AKey) then
    Result := '{"cmd":"clearAddress","address":' + JsonQuote(Copy(AKey, 2, Bar - 2)) + '}'
  else
    Result := '{"cmd":"clear","file":' + JsonQuote(ExtractFileName(Copy(AKey, 1, Bar - 1))) + ',"line":' +
      Copy(AKey, Bar + 1, MaxInt) + '}';
end;

function TIdeDebugger.BreakpointCommand(const AKey: string): string;
begin
  var Bar := Pos('|', AKey);
  if IsAddressKey(AKey) then
    Result := '{"cmd":"breakAddress","address":' + JsonQuote(Copy(AKey, 2, Bar - 2))
  else
    Result := '{"cmd":"break","file":' + JsonQuote(ExtractFileName(Copy(AKey, 1, Bar - 1))) + ',"line":' +
      Copy(AKey, Bar + 1, MaxInt);
  var Condition := BreakpointConditions.Values[AKey];
  if Condition <> '' then
    Result := Result + ',"condition":' + JsonQuote(Condition);
  var Extra := BreakpointExtra(AKey);
  try
    if Extra.I['passCount'] > 0 then
      Result := Result + ',"passCount":' + IntToStr(Extra.I['passCount']);
    if Extra.Contains('break') and not Extra.B['break'] then
      Result := Result + ',"break":false';
    if Extra.S['log'] <> '' then
      Result := Result + ',"log":' + JsonQuote(Extra.S['log']);
    if Extra.S['eval'] <> '' then
      Result := Result + ',"eval":' + JsonQuote(Extra.S['eval']);
  finally
    Extra.Free;
  end;
  Result := Result + '}';
end;

function TIdeDebugger.BreakpointEnabled(const AKey: string): Boolean;
begin
  Result := DisabledBreakpoints.IndexOf(AKey) < 0;
end;

procedure TIdeDebugger.SetBreakpointEnabled(const AKey: string; AEnabled: Boolean);
begin
  if (DebugBreakpoints.IndexOf(AKey) < 0) or (BreakpointEnabled(AKey) = AEnabled) then
    Exit;
  if AEnabled then
    DisabledBreakpoints.Delete(DisabledBreakpoints.IndexOf(AKey))
  else
    DisabledBreakpoints.Add(AKey);
  if DebugRunning then
  begin
    if AEnabled then
      DebugSend(BreakpointCommand(AKey))
    else
      DebugSend(ClearCommand(AKey));
  end;
  RefreshBreakpointList;
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      Shell.Tabs.Pages[Index].Controls[0].Invalidate;
end;

procedure TIdeDebugger.BreakpointCheckClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < DebugBreakpoints.Count) then
    SetBreakpointEnabled(DebugBreakpoints[AIndex], BreakpointList.Items[AIndex].Checked);
end;

procedure TIdeDebugger.DeleteBreakpoints(const AKeys: TArray<string>);
begin
  for var Key in AKeys do
  begin
    var Index := DebugBreakpoints.IndexOf(Key);
    if Index < 0 then
      Continue;
    DebugBreakpoints.Delete(Index);
    if DisabledBreakpoints.IndexOf(Key) >= 0 then
      DisabledBreakpoints.Delete(DisabledBreakpoints.IndexOf(Key));
    BreakpointConditions.Values[Key] := '';
    BreakpointExtras.Values[Key] := '';
    if DebugRunning then
      DebugSend(ClearCommand(Key));
  end;
  RefreshBreakpointList;
  { the gutter marks }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      Shell.Tabs.Pages[Index].Controls[0].Invalidate;
end;

procedure TIdeDebugger.RefreshBreakpointList;
begin
  { the breakpoints on the editors' scroll bars }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      Shell.RefreshOverviewMarks(TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]), Shell.Tabs.Pages[Index].Hint);
  BreakpointList.Items.BeginUpdate;
  try
    BreakpointList.Items.Clear;
    for var Key in DebugBreakpoints do
    begin
      var Bar := Pos('|', Key);
      var Text := if IsAddressKey(Key) then SRes(@SBreakpointAddress) + ' ' + Copy(Key, 2, Bar - 2)
        else Format('%s(%s)', [ExtractFileName(Copy(Key, 1, Bar - 1)), Copy(Key, Bar + 1, MaxInt)]);
      var Condition := BreakpointConditions.Values[Key];
      if Condition <> '' then
        Text := Text + '   ' + Condition;
      var Extra := BreakpointExtra(Key);
      try
        if Extra.I['passCount'] > 0 then
          Text := Text + '   ' + SRes(@SBreakpointPassCount) + ' ' + IntToStr(Extra.I['passCount']);
        if Extra.S['group'] <> '' then
          Text := Text + '   [' + Extra.S['group'] + ']';
        if Extra.S['log'] <> '' then
          Text := Text + '   ' + SRes(@SBreakpointLogMessage) + ': ' + Extra.S['log'];
        if Extra.S['eval'] <> '' then
          Text := Text + '   ' + SRes(@SBreakpointEvalExpression) + ': ' + Extra.S['eval'];
        if Extra.Contains('break') and not Extra.B['break'] then
          Text := Text + '   (' + SRes(@SBreakpointBreak) + ' -)';
      finally
        Extra.Free;
      end;
      BreakpointList.Items.Add(Text).Checked := BreakpointEnabled(Key);
    end;
  finally
    BreakpointList.Items.EndUpdate;
  end;
  Shell.Desktops.SaveProjectDesktop;
end;

{ a breakpoint's condition (empty: none), sent again when the program runs }
procedure TIdeDebugger.BreakpointDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= DebugBreakpoints.Count) then
    Exit;
  var Key := DebugBreakpoints[AIndex];
  if not BreakpointPropertiesDialog(Key) then
    Exit;
  if DebugRunning then
  begin
    DebugSend(ClearCommand(Key));
    DebugSend(BreakpointCommand(Key));
  end;
  RefreshBreakpointList;
end;

function TIdeDebugger.BreakpointExtra(const AKey: string): TJsonObject;
begin
  Result := ParseJsonObject(BreakpointExtras.Values[AKey]);
  if Result = nil then
    Result := TJsonObject.Create;
end;

function TIdeDebugger.AddBreakpointDialog(AAddress: Boolean): Boolean;
begin
  { the caret's file and line to start from (an address: none) }
  var Key := '';
  if not AAddress and Assigned(Shell.ActiveEditor) and Assigned(Shell.Tabs.ActivePage) then
    { as the file is named (the dialog shows it; the key it makes is lower case) }
    Key := Shell.Tabs.ActivePage.Hint + '|' + IntToStr(Shell.ActiveEditor.TextPosition.Line + 1);
  Result := BreakpointPropertiesDialog(Key, if AAddress then bpAddress else bpSource);
  if not Result then
    Exit;

  if DebugRunning then
  begin
    DebugSend(ClearCommand(Key));
    DebugSend(BreakpointCommand(Key));
  end;
  RefreshBreakpointList;

  if not AAddress then
  begin
    var Editor := Shell.EditorForFile(Copy(Key, 1, Pos('|', Key) - 1));
    if Assigned(Editor) then
      Editor.Invalidate;
  end;
end;

function TIdeDebugger.BreakpointPropertiesDialog(var AKey: string; APlace: TBreakpointPlace): Boolean;
begin
  Result := False;
  var Extra := BreakpointExtra(AKey);
  var Dialog := Shell.ModalDialog(if APlace = bpShown then SRes(@SBreakpointProperties)
    else if APlace = bpSource then PlainCaption(SRes(@SCmdRunAddBreakpointSource))
    else PlainCaption(SRes(@SCmdRunAddBreakpointAddress)), dsSmall);
  try
    var Bar := Pos('|', AKey);
    var AddEdit := function(const ACaption, AText: string): TEdit
      begin
        var Caption := TLabel.Create(Dialog);
        Caption.Parent := Dialog;
        Caption.Caption := ACaption;
        Result := TEdit.Create(Dialog);
        Result.Parent := Dialog;
        Result.Text := AText;
      end;
    { the place: shown, or filled in (a file and a line; an address) }
    var FileBox: TEdit := nil;
    var LineBox: TSpinEdit := nil;
    var AddressBox: TEdit := nil;
    if APlace = bpShown then
    begin
      var Place := TLabel.Create(Dialog);
      Place.Parent := Dialog;
      Place.Caption := if IsAddressKey(AKey) then SRes(@SBreakpointAddress) + ' ' + Copy(AKey, 2, Bar - 2)
        else Format('%s(%s)', [ExtractFileName(Copy(AKey, 1, Bar - 1)), Copy(AKey, Bar + 1, MaxInt)]);
    end
    else
    begin
      if APlace = bpSource then
      begin
        FileBox := AddEdit(SRes(@SBreakpointFileName), Copy(AKey, 1, Bar - 1));
        var LineLabel := TLabel.Create(Dialog);
        LineLabel.Parent := Dialog;
        LineLabel.Caption := SRes(@SBreakpointLine);
        LineBox := TSpinEdit.Create(Dialog);
        LineBox.Parent := Dialog;
        LineBox.Min := 1;
        LineBox.Max := 10000000;
        LineBox.Value := Max(1, StrToIntDef(Copy(AKey, Bar + 1, MaxInt), 1));
      end
      else
        AddressBox := AddEdit(SRes(@SBreakpointAddress), '$');
    end;
    var ConditionBox := AddEdit(SRes(@SPromptCondition), BreakpointConditions.Values[AKey]);
    var PassLabel := TLabel.Create(Dialog);
    PassLabel.Parent := Dialog;
    PassLabel.Caption := SRes(@SBreakpointPassCount);
    var PassBox := TSpinEdit.Create(Dialog);
    PassBox.Parent := Dialog;
    PassBox.Min := 0;
    PassBox.Max := 1000000;
    PassBox.Value := Extra.I['passCount'];
    var GroupBox := AddEdit(SRes(@SBreakpointGroup), Extra.S['group']);
    var BreakBox := TCheckBox.Create(Dialog);
    BreakBox.Parent := Dialog;
    BreakBox.Caption := SRes(@SBreakpointBreak);
    BreakBox.Checked := not Extra.Contains('break') or Extra.B['break'];
    var LogBox := AddEdit(SRes(@SBreakpointLogMessage), Extra.S['log']);
    var EvalBox := AddEdit(SRes(@SBreakpointEvalExpression), Extra.S['eval']);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;

    { a new one: its key from the place filled in (nothing added when it is not a place) }
    if APlace <> bpShown then
    begin
      AKey := if APlace = bpSource then
        (if Trim(FileBox.Text) = '' then '' else LowerCase(Trim(FileBox.Text)) + '|' + IntToStr(Round(LineBox.Value)))
        else AddressKey(AddressBox.Text);
      if AKey = '' then
        Exit;
      if DebugBreakpoints.IndexOf(AKey) < 0 then
        DebugBreakpoints.Add(AKey);
    end;
    BreakpointConditions.Values[AKey] := Trim(ConditionBox.Text);
    var Changed := TJsonObject.Create;
    try
      if Round(PassBox.Value) > 0 then
        Changed.I['passCount'] := Round(PassBox.Value);
      if Trim(GroupBox.Text) <> '' then
        Changed.S['group'] := Trim(GroupBox.Text);
      if not BreakBox.Checked then
        Changed.B['break'] := False;
      if Trim(LogBox.Text) <> '' then
        Changed.S['log'] := Trim(LogBox.Text);
      if Trim(EvalBox.Text) <> '' then
        Changed.S['eval'] := Trim(EvalBox.Text);
      BreakpointExtras.Values[AKey] := if Changed.Count > 0 then Changed.ToJSON(True) else '';
    finally
      Changed.Free;
    end;
    Result := True;
  finally
    Dialog.Free;
    Extra.Free;
  end;
end;

procedure TIdeDebugger.SetWatchEnabled(const AExpression: string; AEnabled: Boolean);
begin
  var At := DisabledWatches.IndexOf(AExpression);
  if AEnabled and (At >= 0) then
    DisabledWatches.Delete(At)
  else if not AEnabled and (At < 0) and (WatchExpressions.IndexOf(AExpression) >= 0) then
    DisabledWatches.Add(AExpression);
  RefreshWatches;
end;

procedure TIdeDebugger.SetModuleBreakpoint(const AModule: string; AOn: Boolean);
begin
  var Module := ExtractFileName(Trim(AModule));
  if Module = '' then
    Exit;
  var At := ModuleBreakpoints.IndexOf(Module);
  if AOn and (At < 0) then
    ModuleBreakpoints.Add(Module)
  else if not AOn and (At >= 0) then
    ModuleBreakpoints.Delete(At);
  if DebugRunning then
    DebugSend('{"cmd":"modulebreak","name":' + JsonQuote(Module) + ',"on":' + LowerCase(BoolToStr(AOn, True)) + '}');
  Shell.Desktops.SaveProjectDesktop;
end;

procedure TIdeDebugger.SetBreakpointGroupEnabled(const AGroup: string; AEnabled: Boolean);
begin
  if AGroup = '' then
    Exit;
  for var Index := 0 to DebugBreakpoints.Count - 1 do
  begin
    var Extra := BreakpointExtra(DebugBreakpoints[Index]);
    try
      if SameText(Extra.S['group'], AGroup) then
        SetBreakpointEnabled(DebugBreakpoints[Index], AEnabled);
    finally
      Extra.Free;
    end;
  end;
end;

function PlatformFrameFile(const AFile: string): string;
begin
  Result := AFile;
  var Tail := AFile.Replace('/', '\');
  while Tail.StartsWith('..\') do
    Tail := Tail.Substring(3);
  var PlatformFile := ExpandFileName(ExtractFilePath(LumiExePath) + '..\' + Tail);
  if Tail.StartsWith('source\') and FileExists(PlatformFile) then
    Result := PlatformFile;
end;

procedure TIdeDebugger.CallStackDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex <= High(CallStackPlaces)) and FileExists(CallStackPlaces[AIndex].FileName) then
    Shell.GoToPlace(CallStackPlaces[AIndex]);
end;

procedure TIdeDebugger.ThreadSelect(ASender: TObject; AIndex: Integer);
begin
  if not DebugPaused or (AIndex < 0) or (AIndex >= ThreadList.Items.Count) then
    Exit;
  { the line: its id, then '  *' on the current one }
  var Id := StrToIntDef(ThreadLineId(ThreadList.Items[AIndex].Caption), 0);
  if Id = 0 then
    Exit;
  DebugFrame := 0;
  DebugSend('{"cmd":"thread","id":' + IntToStr(Id) + '}');
  DebugSend('{"cmd":"stack"}');
  DebugSend('{"cmd":"locals"}');
  RefreshWatches;
end;

function TIdeDebugger.ThreadLine(const AId: string; ACurrent: Boolean): string;
begin
  Result := AId;
  if ThreadNames.Values[AId] <> '' then
    Result := Result + '  ' + ThreadNames.Values[AId];
  if ACurrent then
    Result := Result + '  *';
end;

function TIdeDebugger.ThreadLineId(const ALine: string): string;
begin
  var At := Pos(' ', ALine);
  Result := if At > 0 then Copy(ALine, 1, At - 1) else Trim(ALine);
end;

procedure TIdeDebugger.MarkCurrentThread(AThread: Cardinal);
begin
  for var Index := 0 to ThreadList.Items.Count - 1 do
  begin
    var Id := ThreadLineId(ThreadList.Items[Index].Caption);
    var Wanted := ThreadLine(Id, Id = IntToStr(AThread));
    if ThreadList.Items[Index].Caption <> Wanted then
      ThreadList.Items[Index].Caption := Wanted;
  end;
  ThreadList.Invalidate;
end;

procedure TIdeDebugger.CallStackSelect(ASender: TObject; AIndex: Integer);
begin
  if DebugPaused and (AIndex >= 0) then
  begin
    DebugFrame := AIndex;
    DebugSend('{"cmd":"locals","frame":' + IntToStr(AIndex) + '}');
    RefreshWatches;
  end;
end;

procedure TIdeDebugger.ExceptionNotice;
begin
  if not DebugPaused or (LastExceptionClass = '') then
    Exit;

  var Dialog := Shell.ModalDialog(SRes(@SExceptionNoticeTitle), dsSmall);
  try
    var Said := TLabel.Create(Dialog);
    Said.Parent := Dialog;
    Said.WordWrap := True;
    Said.Caption := SRes(@SExceptionNoticeText, [ExtractFileName(ExcludeTrailingPathDelimiter(Shell.FFolder)),
      LastExceptionClass, LastExceptionMessage]);
    var IgnoreType := TCheckBox.Create(Dialog);
    IgnoreType.Parent := Dialog;
    IgnoreType.Caption := SRes(@SExceptionIgnoreType);
    var IgnoreMessage := TCheckBox.Create(Dialog);
    IgnoreMessage.Parent := Dialog;
    IgnoreMessage.Caption := SRes(@SExceptionIgnoreMessage);
    IgnoreMessage.Enabled := LastExceptionMessage <> '';
    var Bar := Shell.DialogBar(Dialog);
    var Continue_ := TButton.Create(Dialog);
    Continue_.Parent := Bar;
    Continue_.Caption := SRes(@SExceptionContinue);
    Continue_.ModalResult := mrRetry;
    Continue_.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    var Break_ := TButton.Create(Dialog);
    Break_.Parent := Bar;
    Break_.Caption := SRes(@SExceptionBreak);
    Break_.ModalResult := mrOk;
    Break_.Default := True;
    Break_.Cancel := True;
    Break_.SetBounds(Dialog.ClientWidth - 188, 8, 84, 28);
    Dialog.ActiveControl := Break_;

    Shell.ArrangeDialog(Dialog, []);
    var Answer := Dialog.ShowModal;

    { the rule: the type, or the type with this message (its text, as a pattern) }
    if IgnoreType.Checked or IgnoreMessage.Checked then
    begin
      var Rule: TExceptionRule;
      Rule.ClassName := LastExceptionClass;
      Rule.Message := if IgnoreMessage.Checked then '^' + TRegEx.Escape(LastExceptionMessage) + '$' else '';
      if Shell.FFolder <> '' then
        AddExceptionRule(Shell.FFolder, Rule)
      else
      if Rule.Message = '' then
        Shell.Options.IgnoredExceptions := Shell.Options.IgnoredExceptions + ';' + Rule.ClassName;
    end;

    if (Answer = mrRetry) and DebugPaused then
      DebugRun;
  finally
    Dialog.Free;
  end;
end;

end.
