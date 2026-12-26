unit IdeTests;

{ the project's tests (DUnitX-like test projects): the Test Insight panel, running and debugging them, code coverage - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TreeView,
  Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe;
{$ENDREGION}

type
  TIdeTests = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    TestTree: TTreeView;
    { the tests found ("unit|class|method"), their results ("Class.Method=status|ms|message"), the test project
      (empty: the group's first program that uses LumiTests) }
    TestsFound: TArray<string>;
    TestResults: TStringList;
    { the last coverage run's lines: "file|line:h" (ran) or ":m" (did not), the file in lower case; sorted }
    CoverageLines: TStringList;
    TestFolder: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the Test Explorer (d7studio's; Delphi has TestInsight): the tests of the test project - a program of the group
      that uses LumiTests (the testing package: fpcunit's TTestCase) - by unit and class, their last results; built
      and asked (--list) to refresh, run all, the failed ones or the chosen ones (--only) }
    function TestProjectFolder: string;
    { File > New > Other: a test project beside the project (its units on the path), a test case for a unit (a
      test a public method of its first class - or a routine of its interface - SetUp making the object), put into
      the test program's uses; the new unit's file }
    function NewTestProjectIn(const AParent, ATested: string): string;
    { a test project's files in AFolder (made), named AName, ATested's units on its path ('' none) }
    procedure WriteTestProject(const AFolder, AName, ATested: string);
    function NewTestCase(const AUnitFile, ATestFolder: string): string;
    function BuildTestProgram(const AFolder: string; out AProgram: string; ADebug: Boolean = False): Boolean;
    function TestProgramLines(const AProgram: string; const AArgs: TArray<string>): TArray<string>;
    procedure RefreshTests;
    procedure RunTests(const AOnly: string);
    { the test program's JSON lines: the results in the tree, the summary in the log }
    procedure ApplyTestOutput(const ALines: TArray<string>);
    { all tests under lumidbg cover: the results, and each line of the project's files that ran or did not (the
      editor's line colours, a summary per file in the log) }
    procedure RunTestsCovered;
  public
    { what the last coverage run said: 'build failed', else lumidbg's answer (a check that fails shows it) }
    LastCoverageAnswer: string;
  public
    { the tests named (all: '') under the debugger: its breakpoints stop them }
    procedure DebugTest(const AOnly: string);
    { d7studio's Run / Debug Test at the caret: the test method (Class.Method) whose implementation the caret is in,
      else its class - one the test project has; '' none }
    function TestAtCaret(AEditor: TCodeEditor): string;
    procedure FillTestTree;
    procedure OpenTest(ANode: TTreeNode);
    function FailedTestNames: string;
    function SelectedTestNames: string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.RegularExpressions, System.Math, System.Json, Insight.Outline, System.Lang, IdeShell, IdeStrings, LumiProjectFile, LumiTestRun, IdeToolPaths;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeTestsShell = class helper for TIdeTests
    function Shell: TIdeShell; inline;
  end;

function TIdeTestsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeTests.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeTests.TestProjectFolder: string;
begin
  if (TestFolder <> '') and DirectoryExists(TestFolder) then
    Exit(TestFolder);
  Result := '';
  var Projects := [Shell.FFolder] + Shell.ProjectArea.GroupProjects;
  for var Project in Projects do
  begin
    if (Project = '') or not FileExists(ProjectFileFor(Project)) then
      Continue;
    var Config := ParseJsonObject(TFile.ReadAllText(ProjectFileFor(Project), TEncoding.UTF8));
    if Config = nil then
      Continue;
    try
      var Main := TPath.Combine(Project, Config.S['main']);
      if (Config.S['main'] <> '') and FileExists(Main) and TFile.ReadAllText(Main).ToLower.Contains('lumitests') then
        Exit(Project);
    finally
      Config.Free;
    end;
  end;
end;

function TIdeTests.NewTestProjectIn(const AParent, ATested: string): string;
begin
  var Number := 1;
  while DirectoryExists(TPath.Combine(AParent, 'TestProject' + IntToStr(Number))) do
    Inc(Number);
  var Name := 'TestProject' + IntToStr(Number);
  Result := TPath.Combine(AParent, Name);
  WriteTestProject(Result, Name, ATested);
end;

procedure TIdeTests.WriteTestProject(const AFolder, AName, ATested: string);
begin
  ForceDirectories(AFolder);
  var Name := AName;
  var Paths := '"."';
  if ATested <> '' then
    Paths := Paths + ', ' + JsonQuote(ExcludeTrailingPathDelimiter(ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder),
      IncludeTrailingPathDelimiter(ATested))));
  TFile.WriteAllText(NewProjectFileOf(AFolder, Name), '{ "main": "' + Name + ProgramFileExtension + '", "paths": [' + Paths + '] }' + sLineBreak,
    TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(AFolder, Name + ProgramFileExtension), 'program ' + Name + ';' + sLineBreak + sLineBreak + '{$APPTYPE CONSOLE}' +
    sLineBreak + sLineBreak + 'uses' + sLineBreak + '  LumiTests;' + sLineBreak + sLineBreak + 'begin' + sLineBreak + '  RunTests;' +
    sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
end;

function TIdeTests.NewTestCase(const AUnitFile, ATestFolder: string): string;
begin
  Result := '';
  if not FileExists(AUnitFile) or (ATestFolder = '') then
    Exit;
  var Outline := Shell.CodeInsight.Outlines.Outline(AUnitFile, TFile.ReadAllText(AUnitFile));
  if Outline.UnitKind <> 'unit' then
    Exit;
  var TestedUnit := ChangeFileExt(ExtractFileName(AUnitFile), '');
  var TestUnit := TestedUnit + 'Tests';
  { the tests written before stay: the caller opens them }
  var TestFile := TPath.Combine(ATestFolder, TestUnit + '.pas');
  if FileExists(TestFile) then
    Exit(TestFile);
  { the first class, its public methods (not the constructors and destructors) }
  var Tested := '';
  var Methods: TArray<string> := nil;
  for var TypeNode in Outline.Types do
    if (Tested = '') and (TypeNode.Kind = okClass) then
    begin
      Tested := TypeNode.Name;
      for var Index := 0 to TypeNode.Count - 1 do
        if (TypeNode[Index].Kind = okMethod) and (TypeNode[Index].Visibility in [vNone, vPublic, vPublished]) and
          not SameText(TypeNode[Index].Name, 'Create') and not SameText(TypeNode[Index].Name, 'Destroy') and
          not IsListed(TypeNode[Index].Name, Methods) then
          Methods := Methods + [TypeNode[Index].Name];
    end;
  { no class: the routines of its interface }
  if Tested = '' then
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and not Outline.Root[Index].InImplementation and
        not IsListed(Outline.Root[Index].Name, Methods) then
        Methods := Methods + [Outline.Root[Index].Name];
  var TestClass := 'T' + (if Tested <> '' then Copy(Tested, 2, MaxInt) else TestedUnit) + 'Tests';
  var Text := TStringBuilder.Create;
  try
    Text.AppendLine('unit ' + TestUnit + ';').AppendLine.AppendLine('interface').AppendLine.AppendLine('uses');
    Text.AppendLine('  SysUtils, fpcunit, testregistry, ' + TestedUnit + ';').AppendLine.AppendLine('type');
    Text.AppendLine('  ' + TestClass + ' = class(TTestCase)');
    if Tested <> '' then
    begin
      Text.AppendLine('  private').AppendLine('    FTested: ' + Tested + ';').AppendLine('  protected');
      Text.AppendLine('    procedure SetUp; override;').AppendLine('    procedure TearDown; override;');
    end;
    Text.AppendLine('  published');
    for var Method in Methods do
      Text.AppendLine('    procedure Test' + Method + ';');
    Text.AppendLine('  end;').AppendLine.AppendLine('implementation').AppendLine;
    if Tested <> '' then
    begin
      Text.AppendLine('procedure ' + TestClass + '.SetUp;').AppendLine('begin').AppendLine('  FTested := ' + Tested + '.Create;');
      Text.AppendLine('end;').AppendLine.AppendLine('procedure ' + TestClass + '.TearDown;').AppendLine('begin');
      Text.AppendLine('  FTested.Free;').AppendLine('end;').AppendLine;
    end;
    for var Method in Methods do
      Text.AppendLine('procedure ' + TestClass + '.Test' + Method + ';').AppendLine('begin').AppendLine('end;').AppendLine;
    Text.AppendLine('initialization').AppendLine('  RegisterTest(' + TestClass + ');').AppendLine('end.');
    TFile.WriteAllText(TestFile, Text.ToString, TEncoding.UTF8);
    Result := TestFile;
  finally
    Text.Free;
  end;
  { into the test program's uses }
  var Config := ParseJsonObject(TFile.ReadAllText(ProjectFileFor(ATestFolder), TEncoding.UTF8));
  if Config = nil then
    Exit;
  try
    var Main := TPath.Combine(ATestFolder, Config.S['main']);
    if FileExists(Main) then
    begin
      var MainEditor := Shell.OpenFile(Main);
      if Assigned(MainEditor) and Shell.AddUsesUnit(MainEditor, TestUnit) then
        MainEditor.SaveToFile(Main);
    end;
  finally
    Config.Free;
  end;
end;

function TIdeTests.BuildTestProgram(const AFolder: string; out AProgram: string; ADebug: Boolean): Boolean;
begin
  AProgram := '';
  var Lumi := LumiExePath;
  var Report := '';
  var Args: TArray<string> := ['build', AFolder, '--json'];
  if ADebug then
    Args := Args + ['--debug'];
  RunToEnd(Lumi, Args, Report);
  Result := False;
  var Start := Pos('{', Report);
  if Start > 0 then
  begin
    var Root := ParseJsonObject(Copy(Report, Start, MaxInt));
    if Assigned(Root) then
      try
        Result := Root.B['ok'];
        AProgram := Root.S['output'];
      finally
        Root.Free;
      end;
  end;
  { a build that failed: its errors in the error list, as a build's }
  if not Result then
  begin
    var KeptOutput := Shell.LastOutput;
    Shell.ProjectArea.ApplyBuildReport(Report);
    Shell.LastOutput := KeptOutput;
  end;
end;

function TIdeTests.TestProgramLines(const AProgram: string; const AArgs: TArray<string>): TArray<string>;
begin
  var Output: string;
  var Stopped: Boolean;
  var Timeout := TestTimeoutOf(TestProjectFolder);
  var ExitedWith := RunLimited(AProgram, AArgs, '', Timeout, Output, Stopped);
  Result := TestEvents(Output, ExitedWith, Stopped, Timeout);
end;

procedure TIdeTests.RefreshTests;
begin
  var Folder := TestProjectFolder;
  if Folder = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    TestsFound := nil;
    FillTestTree;
    Exit;
  end;
  var TestProgram: string;
  if not BuildTestProgram(Folder, TestProgram) then
    Exit;
  TestsFound := nil;
  for var Line in TestProgramLines(TestProgram, ['--list']) do
  begin
    var Event := ParseJsonObject(Line);
    if Event = nil then
      Continue;
    try
      if Event.S['event'] = 'found' then
        TestsFound := TestsFound + [Event.S['unit'] + '|' + Event.S['class'] + '|' + Event.S['method']];
    finally
      Event.Free;
    end;
  end;
  FillTestTree;
end;

procedure TIdeTests.RunTests(const AOnly: string);
begin
  var Folder := TestProjectFolder;
  if Folder = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  var TestProgram: string;
  if not BuildTestProgram(Folder, TestProgram) then
    Exit;
  var Args: TArray<string> := nil;
  if AOnly <> '' then
    Args := ['--only=' + AOnly];
  EmitEvent('test.started', ['project', Folder, 'only', AOnly]);
  ApplyTestOutput(TestProgramLines(TestProgram, Args));
end;

procedure TIdeTests.ApplyTestOutput(const ALines: TArray<string>);
begin
  var Found: TArray<string> := nil;
  for var Line in ALines do
  begin
    var Event := ParseJsonObject(Line);
    if Event = nil then
      Continue;
    try
      if Event.S['event'] = 'test' then
      begin
        var Name := Event.S['class'] + '.' + Event.S['method'];
        TestResults.Values[Name] := Event.S['status'] + '|' + IntToStr(Event.I['ms']) + '|' + Event.S['message'].Replace(#10, ' ');
        Found := Found + [Event.S['unit'] + '|' + Event.S['class'] + '|' + Event.S['method']];
        EmitEvent('test.result', ['class', Event.S['class'], 'method', Event.S['method'], 'status', Event.S['status'],
          'ms', Event.I['ms'], 'message', Event.S['message']]);
      end
      else if Event.S['event'] = 'done' then
      begin
        { hung or ended before its end: why }
        if Event.S['message'] <> '' then
          Shell.Log(Event.S['message'], okWarning);
        Shell.Log(SRes(@STestsSummary, [Event.I['run'], Event.I['failed'], Event.I['errors']]));
        EmitEvent('test.finished', ['run', Event.I['run'], 'failed', Event.I['failed'], 'errors', Event.I['errors']]);
        Shell.Notify(SRes(@STestsSummary, [Event.I['run'], Event.I['failed'], Event.I['errors']]));
      end;
    finally
      Event.Free;
    end;
  end;
  { the tests it ran are there even before a refresh }
  for var Test in Found do
    if not IsListed(Test, TestsFound) then
      TestsFound := TestsFound + [Test];
  FillTestTree;
end;

procedure TIdeTests.RunTestsCovered;
begin
  var Folder := TestProjectFolder;
  if Folder = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  var TestProgram: string;
  LastCoverageAnswer := 'build failed';
  if not BuildTestProgram(Folder, TestProgram, True) then
    Exit;
  { measured: the project's folders and the test project's }
  var Folders: TArray<string> := nil;
  for var Candidate in [Shell.FFolder] + Shell.ProjectArea.GroupProjects + [Folder] do
    if (Candidate <> '') and not IsListed(Candidate, Folders) then
      Folders := Folders + [Candidate];
  var Lumi := LumiExePath;
  var Answer: string;
  var Stopped: Boolean;
  var Timeout := TestTimeoutOf(Folder);
  RunLimited(ExtractFilePath(Lumi) + 'lumidbg.exe', ['cover', string.Join(';', Folders), TestProgram], '', Timeout, Answer, Stopped);
  var ExitedWith := 0;
  LastCoverageAnswer := Answer;
  var Output := '';
  CoverageLines.Clear;
  for var Line in Answer.Split([#10]) do
  begin
    var Event := ParseJsonObject(Trim(Line));
    if Event = nil then
      Continue;
    try
      if Event.S['event'] = 'output' then
        Output := Output + Event.S['text']
      else if Event.S['event'] = 'exited' then
        ExitedWith := Event.I['code']
      else if Event.S['event'] = 'coverage' then
      begin
        var FileName := LowerCase(Event.S['file']);
        var Ran := ',';
        for var Index := 0 to Event.A['hit'].Count - 1 do
          Ran := Ran + IntToStr(Event.A['hit'].I[Index]) + ',';
        var Total := Event.A['lines'].Count;
        var Hits := 0;
        for var Index := 0 to Total - 1 do
        begin
          var Number := IntToStr(Event.A['lines'].I[Index]);
          var Hit := Ran.Contains(',' + Number + ',');
          if Hit then
            Inc(Hits);
          CoverageLines.Add(FileName + '|' + Number + (if Hit then ':h' else ':m'));
        end;
        if Total > 0 then
          Shell.Log(SRes(@SCoverageFile, [ExtractFileName(Event.S['file']), Hits, Total, Hits * 100 div Total]));
      end;
    finally
      Event.Free;
    end;
  end;
  ApplyTestOutput(TestEvents(Output, ExitedWith, Stopped, Timeout));
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    Shell.Tabs.Pages[Index].Invalidate;
end;

procedure TIdeTests.DebugTest(const AOnly: string);
begin
  if Shell.Debugging.DebugRunning then
    Exit;
  var Folder := TestProjectFolder;
  if Folder = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  Shell.SaveAll;
  var TestProgram: string;
  if not BuildTestProgram(Folder, TestProgram, True) then
    Exit;
  var Args: TArray<string> := ['run', TestProgram];
  if AOnly <> '' then
    Args := Args + ['--only=' + AOnly];
  Shell.Debugging.StartDebugger(Args, TestProgram);
end;

procedure TIdeTests.FillTestTree;
begin
  TestTree.RootNodes.Clear;
  var Units := TStringList.Create;
  try
    for var Test in TestsFound do
    begin
      var Parts := Test.Split(['|']);
      if Length(Parts) <> 3 then
        Continue;
      var UnitIndex := Units.IndexOf(Parts[0]);
      var UnitNode: TTreeNode;
      if UnitIndex >= 0 then
        UnitNode := TTreeNode(Units.Objects[UnitIndex])
      else
      begin
        UnitNode := TTreeNode(TestTree.RootNodes.Add);
        UnitNode.Text := Parts[0];
        UnitNode.Expanded := True;
        Units.AddObject(Parts[0], UnitNode);
      end;
      var ClassNode: TTreeNode := nil;
      for var Index := 0 to UnitNode.Children.Count - 1 do
        if UnitNode.Children[Index].Hint = Parts[1] then
          ClassNode := UnitNode.Children[Index];
      if ClassNode = nil then
      begin
        ClassNode := UnitNode.AddChild(Parts[1]);
        ClassNode.Hint := Parts[1];
        ClassNode.Expanded := True;
      end;
      var MethodNode := ClassNode.AddChild(Parts[2]);
      MethodNode.Hint := Parts[1] + '.' + Parts[2];
      { its last result: passed (ms), or what failed }
      var Result_ := TestResults.Values[MethodNode.Hint];
      if Result_ <> '' then
      begin
        var Fields := Result_.Split(['|'], 3);
        var Status := Fields[0];
        var Said := if Status = 'pass' then SRes(@STestPassed) else if Status = 'fail' then SRes(@STestFailed)
          else if Status = 'error' then SRes(@STestError) else SRes(@STestIgnored);
        Said := Said + ' (' + Fields[1] + ' ms)';
        if (Length(Fields) > 2) and (Fields[2] <> '') then
          Said := Said + ' ' + Fields[2];
        MethodNode.SubText := Said;
        if (Status = 'fail') or (Status = 'error') then
        begin
          ClassNode.Bold := True;
          UnitNode.Bold := True;
        end;
      end;
    end;
  finally
    Units.Free;
  end;
  TestTree.BuildFlatList;
  TestTree.Invalidate;
end;

function TIdeTests.FailedTestNames: string;
begin
  Result := '';
  for var Index := 0 to TestResults.Count - 1 do
    if TestResults.ValueFromIndex[Index].StartsWith('fail|') or TestResults.ValueFromIndex[Index].StartsWith('error|') then
      Result := Result + (if Result = '' then '' else ',') + TestResults.Names[Index];
end;

function TIdeTests.TestAtCaret(AEditor: TCodeEditor): string;
begin
  Result := '';
  if AEditor = nil then
    Exit;
  { the routine the caret is in: the nearest "procedure TClass.Method" above it }
  var Heading := TRegEx.Create('^\s*(class\s+)?procedure\s+(\w+)\.(\w+)', [roIgnoreCase]);
  for var Line := Min(AEditor.TextPosition.Line, AEditor.Lines.Count - 1) downto 0 do
  begin
    var Found := Heading.Match(AEditor.Lines[Line]);
    if Found.Success then
    begin
      var ClassName_ := Found.Groups[2].Value;
      var Method := Found.Groups[3].Value;
      for var Test in TestsFound do
      begin
        var Parts := Test.Split(['|']);
        if (Length(Parts) = 3) and SameText(Parts[1], ClassName_) then
        begin
          if SameText(Parts[2], Method) then
            Exit(Parts[1] + '.' + Parts[2]);
          Result := Parts[1];
        end;
      end;
      Exit;
    end;
  end;
end;

function TIdeTests.SelectedTestNames: string;
begin
  Result := '';
  var Node := TestTree.SelectedNode;
  if Node = nil then
    Exit;
  { a test or a class by its hint; a unit: its classes }
  if Node.Hint <> '' then
    Exit(Node.Hint);
  for var Index := 0 to Node.Children.Count - 1 do
    Result := Result + (if Result = '' then '' else ',') + Node.Children[Index].Hint;
end;

{ a test's method (or a class's declaration) in its unit }
procedure TIdeTests.OpenTest(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') then
    Exit;
  var UnitNode := ANode;
  while Assigned(UnitNode.Parent) do
    UnitNode := UnitNode.Parent;
  var Folder := TestProjectFolder;
  if Folder = '' then
    Exit;
  var Files := Shell.SearchFiles(UnitNode.Text + '.pas', Folder);
  if Length(Files) = 0 then
    Exit;
  var Editor := Shell.OpenFile(Files[0]);
  if Editor = nil then
    Exit;
  var Outline := Shell.CodeInsight.Outlines.Outline(Files[0], Editor.Text);
  var Line := 0;
  for var Index := 0 to Outline.Root.Count - 1 do
    if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, ANode.Hint) then
      Line := Outline.Root[Index].Line;
  if Line = 0 then
    for var TypeNode in Outline.Types do
      if SameText(TypeNode.Name, ANode.Hint) then
        Line := TypeNode.Line;
  if Line > 0 then
  begin
    Editor.TextPosition := GetPosition(1, Line - 1);
    Editor.SetFocus;
  end;
end;

end.
