unit IdeAgentApi;

{ The open API's answers for an agent (the claude CLI through lumi mcp): what otherwise takes a dozen calls, in one -

    verify.run    the project's forms, its build with the code inspections (SQL too) and the tests that what changed
                  reaches: every problem with its place, the line there and what to do about it
    run.capture   the program run under the debugger for some seconds: each stop with its stack and its variables, the
                  log, the leaks
    app.*         a program this IDE started: its windows, their controls, a picture, a click, a text (IdeProgramDriver)
    api.lookup    a type of the platform or the project: its members with their comments, and where it is used

  Commands (api\verify.json, run.json, app.json, api.json), the most used ones MCP tools of their own (IdeShell). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.Generics.Collections, Vcl.WinForms, Vcl.Commands, Insight.Outline,
  Insight.ApiLookup, IdeProgramDriver;
{$ENDREGION}

type

  TIdeAgentApi = class
  private
    { one verify.run or run.capture at a time: they let the IDE's messages through while they wait }
    FBusy: string;
    { api.lookup, made on first use }
    FLookup: TApiLookup;
    procedure Begin_(const AWhat: string);

    { ---- verify.run ---- }
    procedure CheckForms(AStages, AProblems: TJsonArray);
    { the forms' screens and style sheets (lumi form layout), when there are forms }
    procedure CheckLayout(AStages, AProblems: TJsonArray);
    procedure CheckBuild(const ACommand: string; AStages, AProblems: TJsonArray);
    procedure RunTests(const AWhich: string; AStages, AProblems: TJsonArray);
    procedure AddProblems(AProblems: TJsonArray; const AStage: string; AReport: TJsonObject);
    procedure Verify(ACall: TCommandCall);

    { ---- run.capture ---- }
    function StopDoc: TJsonObject;
    function LeaksDoc: TJsonArray;
    procedure Capture(ACall: TCommandCall);

    { ---- app.* ---- }
    function StartedPrograms: TArray<Cardinal>;
    function TargetProgram(ACall: TCommandCall): Cardinal;
    function TargetWindow(ACall: TCommandCall): TProgramWindow;
    function WindowsDoc(AProgram: Cardinal): TJsonArray;

    { ---- api.lookup ---- }
    function Finder: TApiLookup;
    function Search(ACall: TCommandCall): TJsonObject;
    function Lookup(ACall: TCommandCall): TJsonObject;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.StrUtils, System.IOUtils, System.DateUtils, Winapi.Windows, Vcl.Base.Forms, Vcl.Events, IdeTypes, IdeToolPaths,
  IdeProject, IdeShell;
{$ENDREGION}

const
  { how long a program may take to answer }
  AnswerWait = 20000;
  { the stops of one run.capture }
  MaxStops = 20;
  LongestCapture = 300;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeAgentApiShell = class helper for TIdeAgentApi
    function Shell: TIdeShell; inline;
  end;

  TAdvice = record
    Code, Text: string;
  end;

const
  { what to do about a problem that carries no fix of its own }
  Advices: array of TAdvice = [
    (Code: 'LUMI4000'; Text: 'Remove the // lumi:ignore comment.'),
    (Code: 'LUMI4001'; Text: 'Name the object in each statement instead of with.'),
    (Code: 'LUMI4002'; Text: 'Handle the exception, let it pass, or say in a comment why it is dropped.'),
    (Code: 'LUMI4003'; Text: 'Move Exit out of the finally block: there it swallows the exception.'),
    (Code: 'LUMI4004'; Text: 'Call Free: it is safe for nil.'),
    (Code: 'LUMI4005'; Text: 'Use the Boolean itself, or not.'),
    (Code: 'LUMI4006'; Text: 'Assign what was meant: a field and a parameter may have the same name (Self.X := X).'),
    (Code: 'LUMI4007'; Text: 'Remove the ; after then, do or else: the statement below does not belong to it.'),
    (Code: 'LUMI4008'; Text: 'Create the exception: raise EError.Create(...).'),
    (Code: 'LUMI4009'; Text: 'Give Format one argument for each place, of its type: %d integer, %s string, %f floating point.'),
    (Code: 'LUMI4010'; Text: 'Set Result on every way through the function.'),
    (Code: 'LUMI4011'; Text: 'Call inherited (last in Destroy, first in Loaded).'),
    (Code: 'LUMI4012'; Text: 'Make the anonymous method in a routine that takes the value as a parameter.'),
    (Code: 'LUMI4013'; Text: 'Correct the condition: this branch never runs.'),
    (Code: 'LUMI4014'; Text: 'Correct one of the branches, or drop the if.'),
    (Code: 'LUMI4015'; Text: 'Put raise before the exception.'),
    (Code: 'LUMI4016'; Text: 'Write raise alone: raise E frees the exception twice.'),
    (Code: 'LUMI4017'; Text: 'Release the lock in a finally block.'),
    (Code: 'LUMI4018'; Text: 'Free the object after its last use.'),
    (Code: 'LUMI4019'; Text: 'Remove the statement, or put it before the one that leaves.'),
    (Code: 'LUMI4020'; Text: 'Use JosaFormat: it picks the particle for the value.'),
    (Code: 'LUMI4021'; Text: 'Register the test class, make the method public or give it [Test].'),
    (Code: 'LUMI4022'; Text: 'Give [TestData] one value for each parameter, of its type.'),
    (Code: 'LUMI4023'; Text: 'End the loop at Count - 1 (High of an array); the characters of a string count from 1.'),
    (Code: 'LUMI4024'; Text: 'Go downwards (downto 0) when deleting, or change the list after the loop.'),
    (Code: 'LUMI4025'; Text: 'Create the object before the try.'),
    (Code: 'LUMI4026'; Text: 'Use the field (FName) in the getter and the setter.'),
    (Code: 'LUMI4027'; Text: 'Correct the name, or add it to the SQL.'),
    (Code: 'LUMI4028'; Text: 'Free it in a finally block, or declare it with autofree.'),
    (Code: 'LUMI1101'; Text: 'Make the control wider or higher, or its text shorter.'),
    (Code: 'LUMI1102'; Text: 'Move it inside its parent, or make the parent larger.'),
    (Code: 'LUMI1103'; Text: 'Move one of the two, unless only one of them is shown at a time.'),
    (Code: 'LUMI1104'; Text: 'Give the two edges the same position.'),
    (Code: 'LUMI1105'; Text: 'Write the size it is shown at into Bounds, and see that it covers nothing.'),
    (Code: 'LUMI0097'; Text: 'Check something in the test.')];

function TIdeAgentApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeAgentApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

destructor TIdeAgentApi.Destroy;
begin
  FLookup.Free;
  inherited;
end;

procedure TIdeAgentApi.Begin_(const AWhat: string);
begin
  if FBusy <> '' then
    raise Exception.Create(FBusy + ' is still running');
  FBusy := AWhat;
end;

{ AWork on a thread of its own, the IDE's messages let through meanwhile. False: not done in time - it is left to end by
  itself. What it raises is raised here }
function RunAside(const AWork: TProc; ATimeout: Cardinal): Boolean;
begin
  var IsDone := False;
  var Failure := '';
  TThread.CreateAnonymousThread(procedure
    begin
      try
        AWork();
      except
        on E: Exception do
          Failure := E.Message;
      end;
      MemoryBarrier;
      IsDone := True;
    end).Start;
  var Start := GetTickCount64;
  while not IsDone and ((ATimeout = 0) or (GetTickCount64 - Start < ATimeout)) and not Vcl.Base.Forms.Application.Terminated do
  begin
    Vcl.Base.Forms.Application.ProcessMessages;
    Sleep(5);
  end;
  Result := IsDone;
  if Result and (Failure <> '') then
    raise Exception.Create(Failure);
end;

{ lumi with these arguments: its report, nil when it gave none (AOutput: what it said). The caller frees it }
function LumiReport(const AArguments: TArray<string>; out AOutput: string): TJsonObject;
begin
  var Said := '';
  RunAside(procedure begin RunToEnd(LumiExePath, AArguments, Said, '', True); end, 0);
  AOutput := Said;
  var Start := Pos('{', Said);
  Result := nil;
  if Start > 0 then
    Result := ParseJsonObject(Copy(Said, Start, LastDelimiter('}', Said) - Start + 1));
end;

function StageDoc(const AName, AState: string; AStarted: UInt64; const ANote: string = ''): TJsonObject;
begin
  Result := JsonObjectOf(['name', AName, 'state', AState, 'ms', Int64(GetTickCount64 - AStarted)]);
  if ANote <> '' then
    Result.S['note'] := ANote;
end;

{ ---- verify.run ---- }

function FixText(AItem: TJsonObject): string;
begin
  Result := '';
  if AItem.Types['fix'] = jdtObject then
  begin
    var Fix := AItem.O['fix'];
    if Fix.S['addUses'] <> '' then
      Exit('Add ' + Fix.S['addUses'] + ' to uses.');
    if Fix.S['removeUses'] <> '' then
      Exit('Remove ' + Fix.S['removeUses'] + ' from uses.');
    if Fix.S['addField'] <> '' then
      Exit(Format('Declare the field %s: %s in %s (unit %s).', [Fix.S['addField'], Fix.S['type'], Fix.S['class'], Fix.S['unit']]));
    if Fix.S['renameKey'] <> '' then
      Exit('Name it ' + Fix.S['renameKey'] + '.');
  end;
  for var Advice in Advices do
    if Advice.Code = AItem.S['code'] then
      Exit(Advice.Text);
end;

procedure TIdeAgentApi.AddProblems(AProblems: TJsonArray; const AStage: string; AReport: TJsonObject);
begin
  if AReport.Types['diagnostics'] <> jdtArray then
    Exit;
  var Items := AReport.A['diagnostics'];
  for var I := 0 to Items.Count - 1 do
  begin
    var Item := Items.O[I];
    var IsInspection := Item.S['code'].StartsWith('LUMI40');
    var Problem := JsonObjectOf(['stage', if IsInspection then 'inspections' else AStage, 'severity', Item.S['severity'], 'file', Item.S['file'],
      'line', Item.I['line'], 'column', Item.I['column'], 'code', Item.S['code'], 'message', Item.S['message']]);
    AProblems.Add(Problem);
    if (Item.I['line'] > 0) and FileExists(Item.S['file']) then
    begin
      var Lines := Shell.UnitText(Item.S['file']).Replace(#13#10, #10).Split([#10]);
      if Item.I['line'] <= Length(Lines) then
        Problem.S['source'] := Trim(Lines[Item.I['line'] - 1]);
    end;
    var Fix := FixText(Item);
    if Fix <> '' then
      Problem.S['howToFix'] := Fix;
    if Item.Types['candidates'] = jdtArray then
      Problem.A['candidates'] := Item.A['candidates'].Clone;
  end;
end;

procedure TIdeAgentApi.CheckForms(AStages, AProblems: TJsonArray);
begin
  var Started := GetTickCount64;
  var Files := Shell.SearchFiles('*.form', Shell.FFolder);
  if Files = nil then
  begin
    AStages.Add(StageDoc('forms', 'skipped', Started, 'the project has no form'));
    Exit;
  end;
  var Said: string;
  var Report := autofree LumiReport(['form', 'check'] + Files + ['--json'], Said);
  if Report = nil then
  begin
    AStages.Add(StageDoc('forms', 'failed', Started, Trim(Said)));
    Exit;
  end;
  AddProblems(AProblems, 'forms', Report);
  AStages.Add(StageDoc('forms', if Report.B['ok'] then 'ok' else 'failed', Started));
end;

procedure TIdeAgentApi.CheckLayout(AStages, AProblems: TJsonArray);
begin
  var Started := GetTickCount64;
  var Files := Shell.SearchFiles('*.form', Shell.FFolder);
  if Files = nil then
    Exit;
  { a form that does not read cannot be shown }
  if AStages.O[AStages.Count - 1].S['state'] = 'failed' then
  begin
    AStages.Add(StageDoc('layout', 'skipped', Started, 'the form check failed'));
    Exit;
  end;
  var Said: string;
  var Report := autofree LumiReport(['form', 'layout'] + Files + ['--json'], Said);
  if (Report = nil) or (Report.Types['forms'] <> jdtArray) then
  begin
    AStages.Add(StageDoc('layout', 'failed', Started, Trim(Said)));
    Exit;
  end;
  { as the diagnostics of the other stages: a finding without a file is its form's }
  var Found := autofree TJsonObject.Create;
  var Items := Found.A['diagnostics'];
  var Forms := Report.A['forms'];
  for var I := 0 to Forms.Count - 1 do
    for var J := 0 to Forms.O[I].A['findings'].Count - 1 do
    begin
      var Finding := Forms.O[I].A['findings'].O[J];
      var Item := Items.AddObject;
      Item.S['code'] := Finding.S['code'];
      Item.S['severity'] := Finding.S['severity'];
      Item.S['file'] := if Finding.Contains('file') then Finding.S['file'] else Forms.O[I].S['file'];
      Item.I['line'] := Finding.I['line'];
      Item.I['column'] := Finding.I['column'];
      Item.S['message'] := if Finding.Contains('component') then Finding.S['component'] + ': ' + Finding.S['message']
        else Finding.S['message'];
    end;
  AddProblems(AProblems, 'layout', Found);
  AStages.Add(StageDoc('layout', if Report.B['ok'] then 'ok' else 'failed', Started));
end;

procedure TIdeAgentApi.CheckBuild(const ACommand: string; AStages, AProblems: TJsonArray);
begin
  var Started := GetTickCount64;
  Shell.ProjectArea.LastReport := '';
  Shell.ProjectArea.BuildProject(ACommand);
  var Said := Shell.ProjectArea.LastReport;
  var Start := Pos('{', Said);
  var Report := autofree ParseJsonObject(Copy(Said, Max(1, Start), MaxInt));
  if Report = nil then
  begin
    AStages.Add(StageDoc('build', 'failed', Started, if Said = '' then 'the build did not end' else Trim(Said)));
    Exit;
  end;
  AddProblems(AProblems, 'build', Report);
  AStages.Add(StageDoc('build', if Report.B['ok'] then 'ok' else 'failed', Started,
    if Report.B['ok'] then '' else 'the code inspections wait for code that compiles'));
end;

procedure TIdeAgentApi.RunTests(const AWhich: string; AStages, AProblems: TJsonArray);
begin
  var Started := GetTickCount64;
  if AWhich = 'none' then
  begin
    AStages.Add(StageDoc('tests', 'skipped', Started, 'not asked for'));
    Exit;
  end;
  if not Shell.LastBuildOk then
  begin
    AStages.Add(StageDoc('tests', 'skipped', Started, 'the build failed'));
    Exit;
  end;
  var Projects := Shell.Testing.TestProjects;
  if Projects = nil then
  begin
    AStages.Add(StageDoc('tests', 'skipped', Started, 'the project has no test project'));
    Exit;
  end;

  var IsOk := True;
  var Note := '';
  var Counts: array[0..3] of Integer := [0, 0, 0, 0];
  for var Project in Projects do
  begin
    var Said: string;
    var Arguments: TArray<string> := ['tests', Project, '--hidden', '--json'];
    if AWhich = 'related' then
      Arguments := Arguments + ['--changed'];
    var Report := autofree LumiReport(Arguments, Said);
    if Report = nil then
    begin
      IsOk := False;
      Note := Trim(Said);
      Continue;
    end;
    AddProblems(AProblems, 'tests', Report);
    if Report.Types['tests'] = jdtObject then
    begin
      var Tests := Report.O['tests'];
      Inc(Counts[0], Tests.I['run']);
      Inc(Counts[1], Tests.I['failed']);
      Inc(Counts[2], Tests.I['errors']);
      Inc(Counts[3], Tests.I['ignored']);
    end;
    IsOk := IsOk and Report.B['ok'];
  end;
  IsOk := IsOk and (Counts[1] + Counts[2] = 0);
  if (Note = '') and IsOk and (Counts[0] = 0) then
    Note := 'no test uses what changed since the last commit (tests: all runs them all)';
  var Stage := StageDoc('tests', if IsOk then 'ok' else 'failed', Started, Note);
  Stage.I['run'] := Counts[0];
  Stage.I['failed'] := Counts[1];
  Stage.I['errors'] := Counts[2];
  Stage.I['ignored'] := Counts[3];
  AStages.Add(Stage);
end;

procedure TIdeAgentApi.Verify(ACall: TCommandCall);
begin
  if Shell.FFolder = '' then
    raise Exception.Create('no project open: ide.openFolder first');
  var Tests := ACall.ArgText('tests', 'related');
  if not MatchStr(Tests, ['related', 'all', 'none']) then
    raise Exception.Create('tests: related, all or none');
  Shell.ProjectArea.CheckNotBuilding;
  Begin_('verify.run');
  try
    Shell.SaveAll;
    var Stages := TJsonArray.Create;
    var Problems := TJsonArray.Create;
    var Doc := JsonObjectOf(['ok', False, 'project', Shell.FFolder, 'stages', Stages, 'problems', Problems]);
    ACall.ResultDoc := Doc;
    CheckForms(Stages, Problems);
    CheckLayout(Stages, Problems);
    CheckBuild(if ACall.ArgText('rebuild', 'false') = 'true' then 'rebuild' else 'build', Stages, Problems);
    RunTests(Tests, Stages, Problems);

    var IsOk := True;
    for var I := 0 to Stages.Count - 1 do
      IsOk := IsOk and (Stages.O[I].S['state'] <> 'failed');
    Doc.B['ok'] := IsOk;
    Doc.S['program'] := Shell.LastOutput;
  finally
    FBusy := '';
  end;
end;

{ ---- run.capture ---- }

{ the program stands: why, the stack, the variables of the first routine that is the project's }
function TIdeAgentApi.StopDoc: TJsonObject;
begin
  var Debugger := Shell.Debugging;
  Debugger.Settle;
  Result := JsonObjectOf(['reason', Debugger.StopReason]);
  if Debugger.StopReason = 'exception' then
  begin
    Result.S['class'] := Debugger.LastExceptionClass;
    Result.S['message'] := Debugger.LastExceptionMessage;
    if Debugger.LastExceptionClass = '' then
      Result.S['code'] := Debugger.LastExceptionCode;
  end;

  var Folder := IncludeTrailingPathDelimiter(Shell.FFolder).ToLower;
  var Own := -1;
  var Frames := Result.A['stack'];
  for var I := 0 to Min(Debugger.CallStack.Items.Count - 1, 29) do
  begin
    var Place := Default(TCodePlace);
    if I <= High(Debugger.CallStackPlaces) then
      Place := Debugger.CallStackPlaces[I];
    Frames.Add(JsonObjectOf(['routine', Debugger.CallStack.Items[I].Caption, 'file', Place.FileName, 'line', Place.Line]));
    if (Own < 0) and (Place.Line > 0) and Place.FileName.ToLower.StartsWith(Folder) then
      Own := I;
  end;
  if Own < 0 then
    Exit;

  var Place := Debugger.CallStackPlaces[Own];
  Result.S['file'] := Place.FileName;
  Result.I['line'] := Place.Line;
  var Lines := Shell.UnitText(Place.FileName).Replace(#13#10, #10).Split([#10]);
  if Place.Line <= Length(Lines) then
    Result.S['source'] := Trim(Lines[Place.Line - 1]);
  if Own > 0 then
  begin
    Debugger.CallStackSelect(nil, Own);
    Shell.Debugging.Settle;
  end;
  var Variables := Result.A['variables'];
  for var I := 0 to Debugger.LocalVariables.RootNodes.Count - 1 do
  begin
    var Text := Debugger.LocalVariables.RootNodes[I].Text;
    var Equals := Pos(' = ', Text);
    if Equals > 0 then
      Variables.Add(JsonObjectOf(['name', Copy(Text, 1, Equals - 1), 'value', Copy(Text, Equals + 3, 500)]));
  end;
end;

{ what the leak panel was filled with at the program's end }
function TIdeAgentApi.LeaksDoc: TJsonArray;
begin
  Result := TJsonArray.Create;
  for var I := 0 to Shell.LeakTree.RootNodes.Count - 1 do
  begin
    var Group := Shell.LeakTree.RootNodes[I];
    var Item := JsonObjectOf(['what', Group.Text]);
    if Group.SubText <> '' then
      Item.S['sample'] := Group.SubText;
    var Stack := Item.A['stack'];
    for var J := 0 to Group.Children.Count - 1 do
    begin
      var Parts := Group.Children[J].Hint.Split(['|']);
      if Length(Parts) = 2 then
        Stack.Add(JsonObjectOf(['file', Parts[0], 'line', StrToIntDef(Parts[1], 0), 'source', Group.Children[J].SubText]));
    end;
    Result.Add(Item);
  end;
end;

procedure TIdeAgentApi.Capture(ACall: TCommandCall);
begin
  if Shell.FFolder = '' then
    raise Exception.Create('no project open: ide.openFolder first');
  var Debugger := Shell.Debugging;
  if Debugger.DebugRunning or (Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running) then
    raise Exception.Create('a program is running already: run.terminate or debug.stop first');
  Shell.Runner.CheckRunsHere;
  var Seconds := EnsureRange(ACall.ArgInt('seconds', 10), 1, LongestCapture);
  var IsKept := ACall.ArgText('keep', 'false') = 'true';
  Begin_('run.capture');
  Debugger.IsQuiet := True;
  try
    Shell.SaveAll;
    Shell.LeakTree.RootNodes.Clear;
    Shell.ProgramLog.TakePending;
    var FirstEvent := LastEventSeq;
    var LeaksReported := Shell.LeakReportWanted(Shell.FFolder);
    Shell.ProjectArea.LastReport := '';
    Debugger.DebugRun;
    if not Shell.LastBuildOk then
    begin
      var Problems := TJsonArray.Create;
      ACall.ResultDoc := JsonObjectOf(['ok', False, 'ended', 'not built', 'problems', Problems]);
      var Report := autofree ParseJsonObject(Copy(Shell.ProjectArea.LastReport, Max(1, Pos('{', Shell.ProjectArea.LastReport)), MaxInt));
      if Assigned(Report) then
        AddProblems(Problems, 'build', Report);
      Exit;
    end;
    if not Debugger.InSession then
      raise Exception.Create('the program was not started: messages.list says why');

    var Stops := TJsonArray.Create;
    var Doc := JsonObjectOf(['ok', False, 'program', Shell.LastOutput, 'stops', Stops]);
    ACall.ResultDoc := Doc;
    var Started := GetTickCount64;
    var EndsAt := Started + UInt64(Seconds) * 1000;
    var Ended := '';
    var IsClosing := False;
    while Debugger.InSession and not Vcl.Base.Forms.Application.Terminated do
    begin
      Vcl.Base.Forms.Application.ProcessMessages;
      if Debugger.InSession and Debugger.DebugPaused then
      begin
        if Stops.Count >= MaxStops then
        begin
          Ended := 'too many stops';
          Break;
        end;
        Stops.Add(StopDoc);
        Debugger.LetGo('{"cmd":"continue"}');
      end;
      if GetTickCount64 >= EndsAt then
      begin
        if IsKept or IsClosing then
          Break;
        { closed as its user would: its leaks are told only when it ends by itself }
        IsClosing := True;
        CloseProgramWindows(Debugger.ProgramId);
        EndsAt := GetTickCount64 + 4000;
      end;
      Sleep(5);
    end;

    if Debugger.InSession and not IsKept then
    begin
      if Ended = '' then
        Ended := 'terminated';
      Debugger.EndSession;
    end
    else if Debugger.InSession then
      Ended := 'still running'
    else if Ended = '' then
      Ended := if IsClosing then 'closed' else 'by itself';

    Doc.S['ended'] := Ended;
    Doc.L['ms'] := Int64(GetTickCount64 - Started);
    if Ended = 'still running' then
      Doc.I['pid'] := Debugger.ProgramId
    else if (Ended = 'by itself') or (Ended = 'closed') then
      Doc.I['exitCode'] := Debugger.LastExitCode;

    { its log, and what it wrote with OutputDebugString }
    Shell.ProgramLog.TakePending;
    var Log := Doc.A['log'];
    var Entries := Shell.ProgramLog.Entries;
    for var I := Max(0, Entries.Count - 200) to Entries.Count - 1 do
      Log.Add(JsonObjectOf(['time', DateToISO8601(Entries[I].Timestamp, False), 'level', Ord(Entries[I].Level), 'tag', Entries[I].Tag,
        'text', Entries[I].Text]));
    var Output := Doc.A['output'];
    var Events := autofree ParseJsonObject(EventsSince(FirstEvent, 'debug.output'));
    if Assigned(Events) then
      for var I := 0 to Events.A['events'].Count - 1 do
        Output.Add(TrimRight(Events.A['events'].O[I].O['data'].S['text']));

    var HasLeaks := LeaksReported and ((Ended = 'by itself') or (Ended = 'closed'));
    if HasLeaks then
      Doc.A['leaks'] := LeaksDoc
    else
      Doc.S['leaksNote'] := if LeaksReported then 'not known: only a program that ends by itself tells them'
        else 'not known: the project option for the leak report is off';
    var HasException := False;
    for var I := 0 to Stops.Count - 1 do
      HasException := HasException or (Stops.O[I].S['reason'] = 'exception');
    Doc.B['ok'] := not HasException and (not HasLeaks or (Doc.A['leaks'].Count = 0)) and
      ((Ended = 'closed') or (Ended = 'still running') or ((Ended = 'by itself') and (Debugger.LastExitCode = 0)));
  finally
    Debugger.IsQuiet := False;
    FBusy := '';
  end;
end;

{ ---- app.* ---- }

function TIdeAgentApi.StartedPrograms: TArray<Cardinal>;
begin
  Result := nil;
  var Debugger := Shell.Debugging;
  { not one the debugger was attached to: that one is somebody else's }
  if Debugger.InSession and (Debugger.ProgramId <> 0) and (Length(Debugger.LastDebugArguments) > 0) and
    (Debugger.LastDebugArguments[0] <> 'attach') then
    Result := [Debugger.ProgramId];
  { wsl.exe is not the program: it has no windows of its own }
  if Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running and not Shell.Runner.IsForLinux then
    Result := Result + [Shell.Runner.Running.ProcessID];
end;

function TIdeAgentApi.TargetProgram(ACall: TCommandCall): Cardinal;
begin
  var Programs := StartedPrograms;
  if Programs = nil then
    raise Exception.Create('no program that this IDE started is running: run.start, or run.capture with keep');
  Result := Programs[0];
  if ACall.HasArg('pid') then
  begin
    var Wanted := Cardinal(ACall.ArgInt('pid', 0));
    var IsOwn := False;
    for var Id in Programs do
      IsOwn := IsOwn or (Id = Wanted);
    if not IsOwn then
      raise Exception.Create('not a program this IDE started');
    Result := Wanted;
  end;
  if Shell.Debugging.DebugPaused and (Result = Shell.Debugging.ProgramId) then
    raise Exception.Create('the program stands in the debugger and does not answer: debug.continue first');
end;

function TIdeAgentApi.TargetWindow(ACall: TCommandCall): TProgramWindow;
begin
  var Windows := ProgramWindows(TargetProgram(ACall));
  if Windows = nil then
    raise Exception.Create('the program shows no window');
  var Wanted := StrToUInt64Def(ACall.ArgText('window', '0'), 0);
  var Found := -1;
  for var I := 0 to High(Windows) do
    if ((Wanted <> 0) and (UInt64(Windows[I].Handle) = Wanted)) or
      ((Wanted = 0) and Windows[I].IsEnabled and (Windows[I].Title <> '')) then
    begin
      Found := I;
      Break;
    end;
  if (Found < 0) and (Wanted <> 0) then
    raise Exception.Create('not a window of the program: app.windows lists them');
  Result := Windows[Max(Found, 0)];
  if IsWindowHung(Result.Handle) then
    raise Exception.Create('the program does not answer: it is busy or hung');
end;

function TIdeAgentApi.WindowsDoc(AProgram: Cardinal): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Window in ProgramWindows(AProgram) do
    Result.Add(JsonObjectOf(['window', UIntToStr(UInt64(Window.Handle)), 'title', Window.Title, 'class', Window.WindowClass, 'enabled',
      Window.IsEnabled, 'left', Window.Left, 'top', Window.Top, 'width', Window.Width, 'height', Window.Height]));
end;

function WantedControl(ACall: TCommandCall): TWantedControl;
begin
  Result.Reference := ACall.ArgText('ref');
  Result.Name := ACall.ArgText('control');
  Result.ControlType := ACall.ArgText('type');
  if (Result.Reference = '') and (Result.Name = '') then
    raise Exception.Create('which control: control (its id or its name) or ref');
end;

{ ---- api.lookup ---- }

type
  { the IDE's insight as the lookup's host: open files as they are in their editors }
  TIdeApiLookup = class(TApiLookup)
  private
    FShell: TIdeShell;
  protected
    function UnitsDeclaring(const AName: string): TArray<string>; override;
    function FileOutline(const AFileName: string): TOutline; override;
    function CommentAt(const AFileName: string; ALine: Integer): string; override;
    function UnitText(const AFileName: string): string; override;
    function SearchFiles(const AMask, AFolder: string): TArray<string>; override;
    function ProjectFolder: string; override;
    function CurrentUnit: string; override;
  end;

function TIdeApiLookup.UnitsDeclaring(const AName: string): TArray<string>;
begin
  Result := FShell.CodeInsight.UnitsDeclaring(FShell.ActiveEditor, AName);
end;

function TIdeApiLookup.FileOutline(const AFileName: string): TOutline;
begin
  Result := FShell.CodeInsight.FileOutline(AFileName);
end;

function TIdeApiLookup.CommentAt(const AFileName: string; ALine: Integer): string;
begin
  Result := FShell.CommentAt(AFileName, ALine);
end;

function TIdeApiLookup.UnitText(const AFileName: string): string;
begin
  Result := FShell.UnitText(AFileName);
end;

function TIdeApiLookup.SearchFiles(const AMask, AFolder: string): TArray<string>;
begin
  Result := FShell.SearchFiles(AMask, AFolder);
end;

function TIdeApiLookup.ProjectFolder: string;
begin
  Result := FShell.FFolder;
end;

function TIdeApiLookup.CurrentUnit: string;
begin
  Result := if Assigned(FShell.ActiveEditor) then
    ChangeFileExt(ExtractFileName(FShell.ModuleApi.PathOf(FShell.ActiveEditor)), '') else '';
end;

function TIdeAgentApi.Finder: TApiLookup;
begin
  if FLookup = nil then
  begin
    var Host := TIdeApiLookup.Create(ExpandFileName(ExtractFilePath(LumiExePath) + '..\'));
    Host.FShell := Shell;
    FLookup := Host;
  end;
  Result := FLookup;
end;

function TIdeAgentApi.Search(ACall: TCommandCall): TJsonObject;
begin
  Result := Finder.Search(ACall.ArgText('words').Split([' '], TStringSplitOptions.ExcludeEmpty));
end;

function TIdeAgentApi.Lookup(ACall: TCommandCall): TJsonObject;
begin
  Result := Finder.Lookup(ACall.ArgText('name'), ACall.ArgText('member'), ACall.ArgInt('examples', 3));
end;

{ ---- the commands ---- }

procedure TIdeAgentApi.RegisterCommands;
begin
  var Shell := Self.Shell;

  RegisterCommand('verify.run', function: string begin Result := 'Check the project: forms, their layout, build, inspections, tests'; end,
    procedure(ACall: TCommandCall) begin Verify(ACall); end, 'project', '', '', '', Shell);
  RegisterCommand('run.capture', function: string begin Result := 'Run the program and report what happened'; end,
    procedure(ACall: TCommandCall) begin Capture(ACall); end, 'run', '', '', '', Shell);
  RegisterCommand('api.lookup', function: string begin Result := 'Look up a type, a member or a routine'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := Lookup(ACall); end, 'help', '', '', '', Shell);
  RegisterCommand('api.search', function: string begin Result := 'Find declarations by words'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := Search(ACall); end, 'help', '', '', '', Shell);

  { what the program shows after it was pressed or written to: a dialog may have opened }
  var After := procedure(AProgram: Cardinal; ADoc: TJsonObject)
    begin
      var Until_ := GetTickCount64 + 300;
      while GetTickCount64 < Until_ do
      begin
        Vcl.Base.Forms.Application.ProcessMessages;
        Sleep(10);
      end;
      var IsRunning := False;
      for var Id in StartedPrograms do
        IsRunning := IsRunning or (Id = AProgram);
      ADoc.B['running'] := IsRunning;
      ADoc.B['stopped'] := Self.Shell.Debugging.DebugPaused;
      ADoc.A['windows'] := WindowsDoc(AProgram);
    end;
  RegisterCommand('app.windows', function: string begin Result := 'The running program''s windows'; end,
    procedure(ACall: TCommandCall)
    begin
      var Target := TargetProgram(ACall);
      ACall.ResultDoc := JsonObjectOf(['pid', Integer(Target), 'windows', WindowsDoc(Target)]);
    end, 'run', '', '', '', Shell);
  RegisterCommand('app.controls', function: string begin Result := 'The controls of the running program''s window'; end,
    procedure(ACall: TCommandCall)
    begin
      var Window := TargetWindow(ACall);
      var Contains := ACall.ArgText('contains');
      var Limit := EnsureRange(ACall.ArgInt('limit', 200), 1, 2000);
      var Doc: TJsonObject := nil;
      if not RunAside(procedure begin Doc := ListControls(Window.Handle, Contains, Limit); end, AnswerWait) then
        raise Exception.Create('the program does not answer');
      Doc.S['window'] := UIntToStr(UInt64(Window.Handle));
      Doc.S['title'] := Window.Title;
      ACall.ResultDoc := Doc;
    end, 'run', '', '', '', Shell);
  RegisterCommand('app.capture', function: string begin Result := 'A picture of the running program''s window'; end,
    procedure(ACall: TCommandCall)
    begin
      var Window := TargetWindow(ACall);
      { always the same few files: the picture is for now }
      var Folder := TPath.Combine(TPath.GetTempPath, 'lumiStudio');
      ForceDirectories(Folder);
      var FileName := TPath.Combine(Folder, Format('app-%d.png', [GetCurrentProcessId]));
      var Width, Height: Integer;
      CaptureWindow(Window.Handle, FileName, Width, Height);
      ACall.ResultDoc := JsonObjectOf(['file', FileName, 'window', UIntToStr(UInt64(Window.Handle)), 'title', Window.Title, 'width', Width,
        'height', Height]);
    end, 'run', '', '', '', Shell);
  RegisterCommand('app.click', function: string begin Result := 'Press a control of the running program'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wanted := WantedControl(ACall);
      var Target := TargetProgram(ACall);
      var Window := TargetWindow(ACall);
      var How := '';
      { a program that opens a dialog in its handler may answer only when that is closed }
      var IsAnswered := RunAside(procedure begin How := PressControl(Window.Handle, Wanted); end, AnswerWait);
      var Doc := JsonObjectOf(['how', if IsAnswered then How else 'not answered yet']);
      ACall.ResultDoc := Doc;
      After(Target, Doc);
    end, 'run', '', '', '', Shell);
  RegisterCommand('app.type', function: string begin Result := 'Give a control of the running program a text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wanted := WantedControl(ACall);
      var Text := ACall.ArgText('text');
      var Target := TargetProgram(ACall);
      var Window := TargetWindow(ACall);
      var Value := '';
      if not RunAside(procedure begin Value := SetControlText(Window.Handle, Wanted, Text); end, AnswerWait) then
        raise Exception.Create('the program does not answer');
      var Doc := JsonObjectOf(['value', Value]);
      ACall.ResultDoc := Doc;
      After(Target, Doc);
    end, 'run', '', '', '', Shell);
end;

end.
