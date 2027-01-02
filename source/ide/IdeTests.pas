unit IdeTests;

{ The tests of the project and its group (programs that use LumiTests): the Test Explorer, running them beside the IDE
  (IdeTestRuns), their marks and failures in the editor, going to a routine's test and making it, debugging, code
  coverage. What is where in a source: Insight.Tests.

  A result belongs to the sources it ran with. Every edit, in the IDE or outside, makes the next state of the sources
  (FGeneration); a result of an earlier one is shown dimmed until its test has run again. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.Json, System.Generics.Collections, Winapi.Windows, Vcl.WinForms, Vcl.WinControls,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Timers, Vcl.Menus, Vcl.Bar, Vcl.Edit, Vcl.Labels, Vcl.Panel, Vcl.TreeView, Vcl.Direct2D,
  Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe, Insight.Tests, IdeTestRuns;
{$ENDREGION}

type
  { a check that failed, an exception, or the value of a check that is not written yet }
  TTestFailure = record
    Message: string;
    { '' and 0: the program could not tell }
    UnitName: string;
    Line: Integer;
    { the file, when it is no unit (a script) }
    FileName: string;
    { the line as it was when it failed: where it is now is found by it }
    LineText: string;
    Expected, Actual: string;
    HasValues, IsText: Boolean;
  end;

  TTestEntry = class
  public
    Project, UnitName, TestClass, Method: string;
    { a test a script describes: its file and its line there; '' the unit's }
    FileName: string;
    Line: Integer;
    { the method without the row; the row, from 1 (0: none) }
    Base: string;
    Row: Integer;
    Title: string;
    { pass, fail, error, ignored; '' it has not run }
    Status: string;
    Milliseconds: Integer;
    Message: string;
    Failures: TArray<TTestFailure>;
    { ignored because its expected value is not there yet (ToDo): Failures[0] has the one it got }
    IsNotWritten: Boolean;
    IsRunning: Boolean;
    Generation: Integer;
    Node: TTreeNode;
    { Class.Method[2] }
    function FullName: string;
    function HasFailed: Boolean;
  end;

  TIdeTests = class
  private
    FEntries: TObjectList<TTestEntry>;
    FRunner: TTestRunner;
    { the state of the sources now, and what it looks like on disk ('' not known) }
    FGeneration: Integer;
    FDigest: string;
    FIsAged: Boolean;
    FChanges: TArray<THandle>;
    FWatched: string;
    FLookAt: UInt64;
    FIsLooking: Boolean;
    FDesignsChanged: Integer;
    { the tests in the open editors' texts }
    FPlaces: TDictionary<TCodeEditor, TArray<TTestPlace>>;
    FToScan: TList<TCodeEditor>;
    { jobs of an earlier generation are of a project that was left: their news are dropped }
    FOldest: Integer;
    { how many changes an editor's text had when it was looked at: some come without an event (a fix, a refactoring) }
    FChangeCounts: TDictionary<TCodeEditor, Integer>;
    FScanTimer, FNewsTimer: TTimer;
    { what ran last: project|names }
    FLastRun: TArray<string>;
    FProjects: TArray<string>;
    FProjectsKey: string;
    FUnitFiles: TDictionary<string, string>;
    FSummary: TLabel;
    FTools: TToolBar;
    FSearch: TEdit;
    FMustFill: Boolean;
    FFilled: UInt64;
    FCollapsed: TDictionary<string, Boolean>;
    FFailedOnly, FSlowestFirst: Boolean;
    { projects whose last build failed }
    FBroken: TDictionary<string, Boolean>;
    { run on save: the files saved, when to run }
    FRunsOnSave: Boolean;
    FSaved: TArray<string>;
    FSavedDue: UInt64;
    procedure NewsTick(ASender: TObject);
    procedure ScanTick(ASender: TObject);
    function EntryFor(const AProject: string; AEvent: TJsonObject): TTestEntry;
    procedure TakeEvent(AJob: TTestJob; const ALine: string);
    procedure TakeEnd(AJob: TTestJob);
    procedure TakeSources(AJob: TTestJob; const ADigest: string);
    procedure ShowResults;
    procedure SourcesChanged;
    procedure LookAtEditors;
    procedure WatchSources;
    procedure RunSaved;
    function Roots: TArray<string>;
    function IsTestProject(const AFolder: string): Boolean;
    function UnitFile(const AProject, AUnit: string): string;
    procedure RunEntries(const AEntries: TArray<TTestEntry>);
    procedure StartJobs(const ARequests: TArray<string>; AIsList, AIsQuiet: Boolean);
    { the editor's file; '' it has none }
    function FileOf(AEditor: TCodeEditor): string;
    function KnownClasses: TArray<string>;
    procedure Scan(AEditor: TCodeEditor);
    procedure ShowMarks(AEditor: TCodeEditor);
    procedure ShowAllMarks;
    function OpenEditors: TArray<TCodeEditor>;
    { the failures shown in an editor, a line each }
    function NotesOf(AEditor: TCodeEditor; out AEntries: TArray<TTestEntry>; out AFailures: TArray<TTestFailure>): TArray<TEditorLineNote>;
    function PlaceAt(AEditor: TCodeEditor; ALine0: Integer; out APlace: TTestPlace): Boolean;
    function ProjectOf(AEditor: TCodeEditor; const ATestClass: string): string;
    procedure RunMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
    procedure LineNoteClick(ASender: TObject; ALine: Integer);
    procedure FillTree;
    procedure UpdateNode(AEntry: TTestEntry);
    procedure ShowSummary;
    procedure DrawNodeText(ANode: TTreeNode; ACanvas: TD2DCanvas; const ARect: TRect; var ADone: Boolean);
    procedure KeepCollapsed(ANodes: TTreeNodes);
    procedure SearchChanged(ASender: TObject);
    procedure ToolUpdate(ASender: TObject);
    { the test that is there for a routine, its unit open; False: none }
    function OpenTestOf(const ARoutine: TTestedRoutine): Boolean;
    function MakeTestFor(const ARoutine: TTestedRoutine; AWithData: Boolean): Boolean;
    function OpenTested(const ATestClass, AMethod, ATestUnit: string): Boolean;
    procedure GoToLine(AEditor: TCodeEditor; ALine: Integer);
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    TestTree: TTreeView;
    { the last coverage run's lines: "file|line:h" (ran) or ":m" (did not), the file in lower case; sorted }
    CoverageLines: TStringList;
    { a test project alone, whatever the group has; '' the group's }
    TestFolder: string;
    { what the last coverage run said: 'build failed', else lumidbg's answer (a check that fails shows it) }
    LastCoverageAnswer: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the Test Explorer's panel: its buttons, a line with the counts, the search, the tests }
    function BuildPanel(AOwner: TComponent): TPanel;
    { the IDE's tick, twice a second or so }
    procedure Tick;

    { ---- the projects ---- }
    { the test projects of the group and in the project's folder }
    function TestProjects: TArray<string>;
    function TestProjectFolder: string;
    { File > New > Other: a test project beside the project (its units on the path), a test case for a unit (a test for
      each method of its first class - or routine of its interface - that is not written yet), put into the test
      program's uses; the new unit's file, or the one that is there }
    function NewTestProjectIn(const AParent, ATested: string): string;
    { a test project's files in AFolder (made), named AName, ATested's units on its path ('' none) }
    procedure WriteTestProject(const AFolder, AName, ATested: string);
    function NewTestCase(const AUnitFile, ATestFolder: string): string;
    procedure AddToTestProgram(const ATestFolder, ATestUnit: string);
    function BuildTestProgram(const AFolder: string; out AProgram: string; ADebug: Boolean = False): Boolean;

    { ---- running ---- }
    { all of them, or those named (Class.Method, Class, Class.Method[2], comma separated); back at once }
    procedure RunTests(const AOnly: string = '');
    { a project was made or has one file more: TestProjects looks again }
    procedure ProjectsChanged;
    procedure RefreshTests;
    procedure RunFailed;
    procedure RunAgain;
    procedure Stop;
    { the open project (or its group) is left: its tests, its results and what runs of it go }
    procedure ProjectLeft;
    function IsBusy: Boolean;
    function HasRun: Boolean;
    { until what runs has ended, the IDE alive meanwhile }
    procedure Wait;
    { events as if AFolder's program had written them }
    procedure ApplyEvents(const AFolder: string; const ALines: TArray<string>);
    { all tests under lumidbg cover: the results, and each line of the project's files that ran or did not (the
      editor's line colours, a summary per file in the log) }
    procedure RunTestsCovered;
    { the tests named (all: '') under the debugger: its breakpoints stop them }
    procedure DebugTest(const AOnly: string);

    { ---- results ---- }
    property Entries: TObjectList<TTestEntry> read FEntries;
    function EntryNamed(const AFullName: string): TTestEntry;
    { of a state of the sources that is gone }
    function IsOld(AEntry: TTestEntry): Boolean;
    function ResultsDoc: TJsonObject;
    procedure Clear;
    function FailedTestNames: string;
    function SelectedTestNames: string;
    procedure OpenTest(ANode: TTreeNode);
    property RunsOnSave: Boolean read FRunsOnSave write FRunsOnSave;
    property FailedOnly: Boolean read FFailedOnly write FFailedOnly;

    { ---- the editor ---- }
    procedure EditorOpened(AEditor: TCodeEditor);
    procedure EditorChanged(AEditor: TCodeEditor);
    procedure FileSaved(const AFileName: string);
    { the mark's menu, at a place of the editor; False: no mark there }
    function MarkMenu(AEditor: TCodeEditor; const APlace: TPoint): Boolean;
    { the test the caret is in: a row, a method (Class.Method), else its class; '' none }
    function TestAtCaret(AEditor: TCodeEditor): string;
    procedure RunAtCaret(AEditor: TCodeEditor);
    { the value the test got, in the place of the one it expects at a line (0-based); False: not to be told, or the
      result is of an earlier text }
    function ValueFix(AEditor: TCodeEditor; ALine0: Integer; out AFix: TEditorMarkerFix): Boolean;
    { Tab and Enter in a row of [TestData]; True: taken }
    function DataKey(AEditor: TCodeEditor; AKey: Word; AShift: TShiftState): Boolean;
    { from a routine to its test, from a test to what it tests; no test: made, what it expects selected.
      AData: 0 asks when both ways are possible, 1 a plain test, 2 rows of data. '' or why not }
    function GoToTest(AEditor: TCodeEditor; AData: Integer = 0): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.RegularExpressions, System.Math, System.Generics.Defaults, System.Lang, Vcl.Themes, Vcl.Buttons, Vcl.Controls, Vcl.TextEditor.DiffViewer, Vcl.Commands, Win32.Storage.FileSystem,
  Win32.System.Threading, Insight.Outline, LumiOrigin, LumiProjectFile, LumiProjectPackages, LumiTestRun, LumiTestScripts, LumiTestSet, IdeShell, IdeStrings, IdeMenus,
  IdeToolPaths, LumiNewProject;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeTestsShell = class helper for TIdeTests
    function Shell: TIdeShell; inline;
  end;

const
  { how long typing rests before the tests in a text are looked for again }
  ScanDelay = 400;
  { the tree is made again no more often while results come }
  FillInterval = 250;
  { a note at a line's end }
  NoteLength = 120;
  ValueLength = 48;

function TIdeTestsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ ---- an entry ---- }

function TTestEntry.FullName: string;
begin
  Result := TestClass + '.' + Method;
end;

function TTestEntry.HasFailed: Boolean;
begin
  Result := (Status = 'fail') or (Status = 'error');
end;

{ ---- the object ---- }

constructor TIdeTests.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  FEntries := TObjectList<TTestEntry>.Create(True);
  FRunner := TTestRunner.Create;
  FPlaces := TDictionary<TCodeEditor, TArray<TTestPlace>>.Create;
  FToScan := TList<TCodeEditor>.Create;
  FChangeCounts := TDictionary<TCodeEditor, Integer>.Create;
  FUnitFiles := TDictionary<string, string>.Create;
  FCollapsed := TDictionary<string, Boolean>.Create;
  FBroken := TDictionary<string, Boolean>.Create;
  CoverageLines := TStringList.Create;
  CoverageLines.Sorted := True;
  FGeneration := 1;
  FNewsTimer := TTimer.Create(nil);
  FNewsTimer.Enabled := False;
  FNewsTimer.Interval := 100;
  FNewsTimer.OnTimer := NewsTick;
  FScanTimer := TTimer.Create(nil);
  FScanTimer.Enabled := False;
  FScanTimer.Interval := ScanDelay;
  FScanTimer.OnTimer := ScanTick;
end;

destructor TIdeTests.Destroy;
begin
  FNewsTimer.Free;
  FScanTimer.Free;
  FRunner.Free;
  for var Change in FChanges do
    FindCloseChangeNotification(Change);
  FEntries.Free;
  FPlaces.Free;
  FToScan.Free;
  FChangeCounts.Free;
  FUnitFiles.Free;
  FCollapsed.Free;
  FBroken.Free;
  CoverageLines.Free;
  inherited Destroy;
end;

{ ---- the projects ---- }

function TIdeTests.IsTestProject(const AFolder: string): Boolean;
begin
  Result := False;
  if (AFolder = '') or not FileExists(ProjectFileFor(AFolder)) then
    Exit;
  var Config := autofree ParseJsonObject(ReadProjectText(ProjectFileFor(AFolder)));
  if (Config = nil) or (PlainText(Config, 'main') = '') then
    Exit;
  var Main := TPath.Combine(AFolder, PlainText(Config, 'main'));
  Result := FileExists(Main) and TFile.ReadAllText(Main).ToLower.Contains('lumitests');
end;

function TIdeTests.TestProjects: TArray<string>;
begin
  if (TestFolder <> '') and DirectoryExists(TestFolder) then
    Exit([ExcludeTrailingPathDelimiter(TestFolder)]);
  var Candidates := [Shell.FFolder] + Shell.ProjectArea.GroupProjects;
  var Key := string.Join('|', Candidates);
  if Key = FProjectsKey then
    Exit(FProjects);
  FProjectsKey := Key;
  FProjects := nil;
  { a tests folder of the project's own: two levels down, no further - this is asked while a menu opens }
  if (Shell.FFolder <> '') and DirectoryExists(Shell.FFolder) then
    for var Folder in TDirectory.GetDirectories(Shell.FFolder) do
    begin
      var Name := ExtractFileName(Folder);
      if Name.StartsWith('.') or SameText(Name, 'out') or SameText(Name, 'node_modules') then
        Continue;
      Candidates := Candidates + [Folder];
      for var Inner in TDirectory.GetDirectories(Folder) do
        Candidates := Candidates + [Inner];
    end;
  for var Folder in Candidates do
  begin
    var Name := ExcludeTrailingPathDelimiter(Folder);
    if IsTestProject(Name) and not IsListed(Name, FProjects) then
      FProjects := FProjects + [Name];
  end;
  Result := FProjects;
end;

function TIdeTests.TestProjectFolder: string;
begin
  var Projects := TestProjects;
  Result := if Length(Projects) > 0 then Projects[0] else '';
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
  FProjectsKey := '';
  var Settings := Shell.ProjectArea.NewProjectSettings(AName + ProgramFileExtension);
  var Source := TestProgramSource(AName);
  if ATested <> '' then
    Settings := WithTestedPaths(Settings, AFolder, ATested)
  else
  begin
    { a test project of its own starts with a sample test, as lumi new --kind=test }
    Source := Source.Replace('  LumiTests;', '  LumiTests,' + sLineBreak + '  SampleTests;');
    Shell.WriteSourceFile(TPath.Combine(AFolder, 'SampleTests.pas'), SampleTestSource);
  end;
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), Settings + sLineBreak, TEncoding.UTF8);
  Shell.WriteSourceFile(TPath.Combine(AFolder, AName + ProgramFileExtension), Source);
end;

procedure TIdeTests.AddToTestProgram(const ATestFolder, ATestUnit: string);
begin
  var Config := autofree ParseJsonObject(ReadProjectText(ProjectFileFor(ATestFolder)));
  if Config = nil then
    Exit;
  var Main := TPath.Combine(ATestFolder, PlainText(Config, 'main'));
  if not FileExists(Main) then
    Exit;
  var MainEditor := Shell.OpenFile(Main);
  if Assigned(MainEditor) and Shell.AddUsesUnit(MainEditor, ATestUnit) then
    MainEditor.SaveToFile(Main);
end;

function TIdeTests.NewTestCase(const AUnitFile, ATestFolder: string): string;
begin
  Result := '';
  if not FileExists(AUnitFile) or (ATestFolder = '') then
    Exit;
  var Outline := Shell.CodeInsight.Outlines.Outline(AUnitFile, TFile.ReadAllText(AUnitFile));
  if Outline.UnitKind <> 'unit' then
    Exit;
  var TestUnit := Outline.UnitName + 'Tests';
  { the tests written before stay: the caller opens them }
  var TestFile := TPath.Combine(ATestFolder, TestUnit + '.pas');
  if FileExists(TestFile) then
    Exit(TestFile);

  { the first class, else the routines of the interface }
  var Lines: TArray<Integer> := nil;
  for var TypeNode in Outline.Types do
    if (Lines = nil) and (TypeNode.Kind = okClass) then
      for var I := 0 to TypeNode.Count - 1 do
        if TypeNode[I].Kind = okMethod then
          Lines := Lines + [TypeNode[I].Line];
  if Lines = nil then
    for var I := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[I].Kind = okRoutine) and not Outline.Root[I].InImplementation then
        Lines := Lines + [Outline.Root[I].Line];
  var Text := TestUnitText(TestUnit).Replace('LumiTests;', 'LumiTests, ' + Outline.UnitName + ';').Replace(#13, '');
  for var Line in Lines do
  begin
    var Routine: TTestedRoutine;
    var IsHidden: Boolean;
    if TestedRoutineAt(Outline, Line, Routine, IsHidden) then
      Text := WithInserts(Text, NewTestFor(Text, Routine, False).Inserts);
  end;
  TFile.WriteAllText(TestFile, Text.Replace(#10, sLineBreak), TEncoding.UTF8);
  Result := TestFile;
  AddToTestProgram(ATestFolder, TestUnit);
end;

function TIdeTests.BuildTestProgram(const AFolder: string; out AProgram: string; ADebug: Boolean): Boolean;
begin
  AProgram := '';
  var Report := '';
  var Args: TArray<string> := ['build', AFolder, '--json'];
  if ADebug then
    Args := Args + ['--debug'];
  RunToEnd(LumiExePath, Args, Report);
  Result := False;
  var Start := Pos('{', Report);
  if Start > 0 then
  begin
    var Root := autofree ParseJsonObject(Copy(Report, Start, MaxInt));
    if Assigned(Root) then
    begin
      Result := Root.B['ok'];
      AProgram := Root.S['output'];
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

{ a test unit's (or any unit's) source: in its project, else in the project that is open }
function TIdeTests.UnitFile(const AProject, AUnit: string): string;
begin
  Result := '';
  if AUnit = '' then
    Exit;
  var Key := (AProject + '|' + AUnit).ToLower;
  if FUnitFiles.TryGetValue(Key, Result) and ((Result = '') or FileExists(Result)) then
    Exit;
  Result := '';
  for var Folder in [AProject, Shell.FFolder] do
    if (Result = '') and (Folder <> '') then
    begin
      var Files := Shell.SearchFiles(AUnit + '.pas', Folder);
      if Length(Files) > 0 then
        Result := ExpandFileName(Files[0]);
    end;
  FUnitFiles.AddOrSetValue(Key, Result);
end;

{ ---- the state of the sources ---- }

function TIdeTests.Roots: TArray<string>;
begin
  Result := nil;
  for var Folder in [Shell.FFolder] + TestProjects do
  begin
    if Folder = '' then
      Continue;
    var IsInside := False;
    for var Root in Result do
      IsInside := IsInside or IncludeTrailingPathDelimiter(Folder).ToLower.StartsWith(IncludeTrailingPathDelimiter(Root).ToLower);
    if not IsInside then
      Result := Result + [ExcludeTrailingPathDelimiter(Folder)];
  end;
end;

{ what the results are of is gone }
procedure TIdeTests.SourcesChanged;
begin
  Inc(FGeneration);
  { already shown as old, and nothing new came since }
  if FIsAged then
    Exit;
  FIsAged := True;
  for var Editor in OpenEditors do
    Editor.AgeRunMarks;
  if Assigned(TestTree) then
    TestTree.Invalidate;
  ShowSummary;
end;

procedure TIdeTests.LookAtEditors;
begin
  for var Editor in OpenEditors do
  begin
    var Seen := -1;
    if FChangeCounts.TryGetValue(Editor, Seen) and (Seen <> Editor.UndoList.ChangeCount) then
      EditorChanged(Editor);
    FChangeCounts.AddOrSetValue(Editor, Editor.UndoList.ChangeCount);
  end;
end;

{ files changed outside - by a tool, by git: told by Windows, then by what they look like }
procedure TIdeTests.WatchSources;
begin
  if FEntries.Count = 0 then
    Exit;
  var Folders := Roots;
  var Key := string.Join('|', Folders);
  if Key <> FWatched then
  begin
    FWatched := Key;
    for var Change in FChanges do
      FindCloseChangeNotification(Change);
    FChanges := nil;
    for var Folder in Folders do
    begin
      var Change := FindFirstChangeNotificationW(PChar(Folder), True, FILE_NOTIFY_CHANGE_FILE_NAME or FILE_NOTIFY_CHANGE_LAST_WRITE);
      if (Change <> 0) and (Change <> INVALID_HANDLE_VALUE) then
        FChanges := FChanges + [Change];
    end;
  end;
  for var Change in FChanges do
    if Cardinal(WaitForSingleObject(Change, 0)) = 0 then
    begin
      FindNextChangeNotification(Change);
      FLookAt := GetTickCount64 + 700;
    end;
  { a build writes much: looked at when it has ended }
  if (FLookAt <> 0) and (GetTickCount64 >= FLookAt) and not FRunner.IsBusy and not FIsLooking then
  begin
    FLookAt := 0;
    FIsLooking := True;
    FRunner.LookAtSources(Folders);
    FNewsTimer.Enabled := True;
  end;
end;

procedure TIdeTests.TakeSources(AJob: TTestJob; const ADigest: string);
begin
  if AJob = nil then
    FIsLooking := False;
  if ADigest = '' then
    Exit;
  var IsNew := (FDigest <> '') and (FDigest <> ADigest);
  FDigest := ADigest;
  if not IsNew then
    Exit;
  { a run whose text nobody edited since it was asked for has what is there now }
  var IsOfNow := Assigned(AJob) and (AJob.Generation = FGeneration);
  SourcesChanged;
  if IsOfNow then
    AJob.Generation := FGeneration;
end;

procedure TIdeTests.Tick;
begin
  { a form changed in the designer }
  var Changed := 0;
  for var Design in Shell.FormDesigner.Designs do
    if Design.Modified then
      Inc(Changed);
  if (Changed > FDesignsChanged) and (FEntries.Count > 0) then
    SourcesChanged;
  FDesignsChanged := Changed;
  LookAtEditors;
  WatchSources;
  RunSaved;
end;

function TIdeTests.IsOld(AEntry: TTestEntry): Boolean;
begin
  Result := (AEntry.Status <> '') and (AEntry.Generation <> FGeneration);
end;

{ ---- running ---- }

procedure TIdeTests.StartJobs(const ARequests: TArray<string>; AIsList, AIsQuiet: Boolean);
begin
  if ARequests = nil then
  begin
    if not AIsQuiet then
      Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  if not AIsQuiet then
    Shell.SaveAll;
  FDesignsChanged := 0;
  { what changed up to here is in this run }
  LookAtEditors;
  ScanTick(nil);
  if not AIsList then
    FLastRun := ARequests;
  var Folders := Roots;
  for var Request in ARequests do
  begin
    var Bar := Pos('|', Request);
    var Job := TTestJob.Create(Copy(Request, 1, Bar - 1), Copy(Request, Bar + 1, MaxInt));
    { more than a command line takes: all }
    if Length(Job.Only) > 30000 then
      Job.Only := '';
    Job.IsList := AIsList;
    Job.IsQuiet := AIsQuiet;
    Job.Generation := FGeneration;
    Job.Roots := Folders;
    var Config := autofree ParseJsonObject(ReadProjectText(ProjectFileFor(Job.Project)));
    Job.IsAlone := Assigned(Config) and (HasProjectPackages(Config) or ((Config.Types['parallel'] = jdtBool) and not Config.B['parallel']));
    if not AIsList then
      EmitEvent('test.started', ['project', Job.Project, 'only', Job.Only]);
    FRunner.Start(Job);
  end;
  FNewsTimer.Enabled := True;
  ShowSummary;
end;

procedure TIdeTests.RefreshTests;
begin
  FProjectsKey := '';
  FUnitFiles.Clear;
  var Requests: TArray<string> := nil;
  for var Project in TestProjects do
    Requests := Requests + [Project + '|'];
  if Requests = nil then
    Clear;
  StartJobs(Requests, True, False);
end;

procedure TIdeTests.ProjectsChanged;
begin
  FProjectsKey := '';
end;

procedure TIdeTests.RunTests(const AOnly: string);

  { the projects of a test nobody has told of yet: those that know its class, or have its script; else the first }
  function ProjectsOfNew(const AName: string): TArray<string>;
  begin
    Result := nil;
    var TestClass := AName.Split(['.'])[0];
    for var Entry in FEntries do
      if SameText(Entry.TestClass, TestClass) and not IsListed(Entry.Project, Result) then
        Result := Result + [Entry.Project];
    if Result <> nil then
      Exit;
    for var Project in TestProjects do
      for var Script in ProjectTestScripts(Project) do
        if SameText(ScriptTestClass(Script), TestClass) and not IsListed(Project, Result) then
          Result := Result + [Project];
    if (Result = nil) and (TestProjectFolder <> '') then
      Result := [TestProjectFolder];
  end;

begin
  if AOnly = '' then
  begin
    FProjectsKey := '';
    var Requests: TArray<string> := nil;
    for var Project in TestProjects do
      Requests := Requests + [Project + '|'];
    StartJobs(Requests, False, False);
    Exit;
  end;

  { each name to the projects that have it; one nobody knows yet to the first }
  var Names := autofree TDictionary<string, string>.Create;
  var Order: TArray<string> := nil;
  var AddName := procedure(const AProject, AName: string)
    begin
      var Known := '';
      if Names.TryGetValue(AProject, Known) then
        Names[AProject] := Known + ',' + AName
      else
      begin
        Names.Add(AProject, AName);
        Order := Order + [AProject];
      end;
    end;
  { a script's test may have commas in its name }
  var Asked := AOnly.Split([',']);
  for var Entry in FEntries do
    if SameText(Entry.FullName, AOnly) then
      Asked := [AOnly];
  for var Name in Asked do
  begin
    var Projects: TArray<string> := nil;
    for var Entry in FEntries do
      if (SameText(Entry.FullName, Name) or SameText(Entry.TestClass + '.' + Entry.Base, Name) or SameText(Entry.TestClass, Name)) and
        not IsListed(Entry.Project, Projects) then
        Projects := Projects + [Entry.Project];
    if Projects = nil then
      Projects := ProjectsOfNew(Name);
    for var Project in Projects do
      AddName(Project, Name);
  end;
  AddName := nil;
  var Requests: TArray<string> := nil;
  for var Project in Order do
    Requests := Requests + [Project + '|' + Names[Project]];
  StartJobs(Requests, False, False);
end;

procedure TIdeTests.RunEntries(const AEntries: TArray<TTestEntry>);
begin
  var Projects: TArray<string> := nil;
  for var Entry in AEntries do
    if not IsListed(Entry.Project, Projects) then
      Projects := Projects + [Entry.Project];
  var Requests: TArray<string> := nil;
  for var Project in Projects do
  begin
    var Names := '';
    for var Entry in AEntries do
      if Entry.Project = Project then
        Names := Names + (if Names <> '' then ',' else '') + Entry.FullName;
    Requests := Requests + [Project + '|' + Names];
  end;
  if Requests <> nil then
    StartJobs(Requests, False, False);
end;

procedure TIdeTests.RunFailed;
begin
  var Failed: TArray<TTestEntry> := nil;
  for var Entry in FEntries do
    if Entry.HasFailed then
      Failed := Failed + [Entry];
  RunEntries(Failed);
end;

function TIdeTests.HasRun: Boolean;
begin
  Result := FLastRun <> nil;
end;

procedure TIdeTests.RunAgain;
begin
  if HasRun then
    StartJobs(FLastRun, False, False);
end;

procedure TIdeTests.Stop;
begin
  FRunner.Cancel;
end;

procedure TIdeTests.ProjectLeft;
begin
  Stop;
  Inc(FGeneration);
  FOldest := FGeneration;
  FLastRun := nil;
  FSaved := nil;
  FProjectsKey := '';
  FUnitFiles.Clear;
  FBroken.Clear;
  FDigest := '';
  Clear;
end;

function TIdeTests.IsBusy: Boolean;
begin
  Result := FRunner.IsBusy;
end;

procedure TIdeTests.Wait;
begin
  while FRunner.IsBusy and not Vcl.Base.Forms.Application.Terminated do
  begin
    Vcl.Base.Forms.Application.ProcessMessages;
    NewsTick(nil);
    Sleep(10);
  end;
end;

procedure TIdeTests.NewsTick(ASender: TObject);
begin
  var News := FRunner.TakeNews;
  var HasResults := False;
  for var Item in News do
    if (Item.Job = nil) or (Item.Job.Generation >= FOldest) then
    case Item.Kind of
      tnSources:
        TakeSources(Item.Job, Item.Text);
      tnBuildFailed:
        begin
          Item.Job.IsBuildFailed := True;
          FBroken.AddOrSetValue(Item.Job.Project.ToLower, True);
          if not Item.Job.IsQuiet then
          begin
            var KeptOutput := Shell.LastOutput;
            Shell.ProjectArea.ApplyBuildReport(Item.Text);
            Shell.LastOutput := KeptOutput;
          end;
          HasResults := True;
        end;
      tnEvent:
        begin
          FBroken.Remove(Item.Job.Project.ToLower);
          TakeEvent(Item.Job, Item.Text);
          HasResults := True;
        end;
      tnEnded:
        begin
          TakeEnd(Item.Job);
          HasResults := True;
        end;
    end
    else if Item.Kind = tnEnded then
      { the summary says that nothing runs any more }
      HasResults := True;
  if HasResults then
    ShowResults
  else if FMustFill then
    FillTree;
  if not FRunner.IsBusy and not FIsLooking and not FMustFill then
    FNewsTimer.Enabled := False;
end;

{ the test an event is about; a new one is put after those of its class }
function TIdeTests.EntryFor(const AProject: string; AEvent: TJsonObject): TTestEntry;
begin
  var TestClass := AEvent.S['class'];
  var Method := AEvent.S['method'];
  var UnitName := AEvent.S['unit'];
  var After := -1;
  for var I := 0 to FEntries.Count - 1 do
  begin
    var Entry := FEntries[I];
    if not SameText(Entry.Project, AProject) or not SameText(Entry.TestClass, TestClass) or not SameText(Entry.UnitName, UnitName) then
      Continue;
    if SameText(Entry.Method, Method) then
      Exit(Entry);
    After := I;
  end;
  Result := TTestEntry.Create;
  Result.Project := AProject;
  Result.UnitName := UnitName;
  Result.TestClass := TestClass;
  Result.Method := Method;
  Result.FileName := AEvent.S['file'];
  if After >= 0 then
    FEntries.Insert(After + 1, Result)
  else
    FEntries.Add(Result);
  FMustFill := True;
end;

procedure TIdeTests.TakeEvent(AJob: TTestJob; const ALine: string);

  function FailureOf(AItem: TJsonObject): TTestFailure;
  begin
    Result := Default(TTestFailure);
    Result.Message := AItem.S['message'];
    Result.UnitName := AItem.S['unit'];
    Result.Line := AItem.I['line'];
    Result.FileName := AItem.S['file'];
    Result.HasValues := AItem.Contains('actual');
    Result.Expected := AItem.S['expected'];
    Result.Actual := AItem.S['actual'];
    Result.IsText := AItem.Contains('text') and AItem.B['text'];
    { its line as the program was built from: not when the file has been written since }
    if Result.Line = 0 then
      Exit;
    var FileName := if Result.FileName <> '' then Result.FileName else UnitFile(AJob.Project, Result.UnitName);
    if (FileName = '') or (TFile.GetLastWriteTime(FileName) > AJob.Started) then
      Exit;
    var Lines := autofree TStringList.Create;
    Lines.LoadFromFile(FileName, TEncoding.UTF8);
    if Result.Line <= Lines.Count then
      Result.LineText := Trim(Lines[Result.Line - 1]);
  end;

begin
  var Event := autofree ParseJsonObject(ALine);
  if Event = nil then
    Exit;
  var Kind := Event.S['event'];
  if Kind = 'done' then
  begin
    AJob.IsWhole := Event.S['message'] = '';
    if AJob.IsList then
      Exit;
    { hung or ended before its end: why }
    if not AJob.IsWhole then
      Shell.Log(Event.S['message'], okWarning);
    Shell.Log(SRes(@STestsSummary, [Event.I['run'], Event.I['failed'], Event.I['errors']]));
    EmitEvent('test.finished', ['run', Event.I['run'], 'failed', Event.I['failed'], 'errors', Event.I['errors']]);
    if not AJob.IsQuiet then
      Shell.Notify(SRes(@STestsSummary, [Event.I['run'], Event.I['failed'], Event.I['errors']]));
    Exit;
  end;
  { an exception while no test ran }
  if Kind = 'unhandled' then
  begin
    Shell.Log(Event.S['message'], okWarning);
    Exit;
  end;
  if (Kind <> 'found') and (Kind <> 'started') and (Kind <> 'test') then
    Exit;

  var Entry := EntryFor(AJob.Project, Event);
  AJob.Told.AddOrSetValue(Entry.FullName.ToLower, True);
  Entry.Base := if Event.Contains('base') then Event.S['base'] else Entry.Method;
  Entry.Row := Event.I['row'];
  Entry.Line := Event.I['fileLine'];
  if Entry.Title <> Event.S['title'] then
  begin
    Entry.Title := Event.S['title'];
    FMustFill := True;
  end;
  if Kind = 'started' then
    Entry.IsRunning := True
  else if Kind = 'test' then
  begin
    Entry.IsRunning := False;
    Entry.Status := Event.S['status'];
    Entry.Milliseconds := Event.I['ms'];
    Entry.Message := Event.S['message'];
    Entry.Generation := AJob.Generation;
    Entry.IsNotWritten := Event.Contains('notWritten');
    Entry.Failures := nil;
    if Entry.IsNotWritten then
      Entry.Failures := [FailureOf(Event.O['notWritten'])]
    else if Event.Contains('failures') then
      for var I := 0 to Event.A['failures'].Count - 1 do
        Entry.Failures := Entry.Failures + [FailureOf(Event.A['failures'].O[I])];
    EmitEvent('test.result', ['class', Entry.TestClass, 'method', Entry.Method, 'status', Entry.Status, 'ms', Entry.Milliseconds,
      'message', Entry.Message]);
    if FFailedOnly or FSlowestFirst then
      FMustFill := True;
  end;
  if AJob.Generation = FGeneration then
    FIsAged := False;
  UpdateNode(Entry);
end;

{ a test that is asked for and not told of is there no more }
procedure TIdeTests.TakeEnd(AJob: TTestJob);

  function IsAsked(AEntry: TTestEntry): Boolean;
  begin
    if AJob.Only = '' then
      Exit(True);
    Result := False;
    for var Name in AJob.Only.Split([',']) do
      if SameText(Name, AEntry.FullName) or SameText(Name, AEntry.TestClass + '.' + AEntry.Base) or SameText(Name, AEntry.TestClass) then
        Exit(True);
  end;

begin
  for var I := FEntries.Count - 1 downto 0 do
  begin
    var Entry := FEntries[I];
    if not SameText(Entry.Project, AJob.Project) then
      Continue;
    Entry.IsRunning := False;
    if AJob.IsWhole and not AJob.Told.ContainsKey(Entry.FullName.ToLower) and IsAsked(Entry) then
    begin
      FEntries.Delete(I);
      FMustFill := True;
    end;
  end;
end;

procedure TIdeTests.ApplyEvents(const AFolder: string; const ALines: TArray<string>);
begin
  var Job := autofree TTestJob.Create(ExcludeTrailingPathDelimiter(AFolder), '');
  Job.Generation := FGeneration;
  Job.Started := Now;
  for var Line in ALines do
    TakeEvent(Job, Line);
  TakeEnd(Job);
  FFilled := 0;
  ShowResults;
end;

procedure TIdeTests.ShowResults;
begin
  FillTree;
  ShowSummary;
  ShowAllMarks;
end;

procedure TIdeTests.Clear;
begin
  FEntries.Clear;
  FMustFill := True;
  FFilled := 0;
  ShowResults;
end;

function TIdeTests.EntryNamed(const AFullName: string): TTestEntry;
begin
  for Result in FEntries do
    if SameText(Result.FullName, AFullName) then
      Exit;
  Result := nil;
end;

procedure TIdeTests.RunTestsCovered;
begin
  Shell.SaveAll;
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
  ApplyEvents(Folder, TestEvents(Output, ExitedWith, Stopped, Timeout));
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    Shell.Tabs.Pages[Index].Invalidate;
end;

procedure TIdeTests.DebugTest(const AOnly: string);
begin
  if Shell.Debugging.DebugRunning then
    Exit;
  var Folder := TestProjectFolder;
  for var Entry in FEntries do
    if (AOnly <> '') and (SameText(Entry.FullName, AOnly.Split([','])[0]) or SameText(Entry.TestClass + '.' + Entry.Base, AOnly.Split([','])[0]) or
      SameText(Entry.TestClass, AOnly.Split([','])[0])) then
      Folder := Entry.Project;
  if Folder = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  Shell.SaveAll;
  { the program is one file: not written while it runs }
  Stop;
  Wait;
  var TestProgram: string;
  if not BuildTestProgram(Folder, TestProgram, True) then
    Exit;
  var Args: TArray<string> := ['run', TestProgram];
  if AOnly <> '' then
    Args := Args + ['--only=' + AOnly];
  Shell.Debugging.StartDebugger(Args, TestProgram);
end;

{ ---- run on save ---- }

procedure TIdeTests.FileSaved(const AFileName: string);
begin
  if not FRunsOnSave then
    Exit;
  FSaved := FSaved + [ExpandFileName(AFileName)];
  FSavedDue := GetTickCount64 + 300;
end;

procedure TIdeTests.RunSaved;
begin
  if (FSavedDue = 0) or (GetTickCount64 < FSavedDue) or FRunner.IsBusy then
    Exit;
  FSavedDue := 0;
  var Saved := FSaved;
  FSaved := nil;
  { a run asked for by hand saves first: what it saved has run }
  var Projects: TArray<TTestProject> := nil;
  for var Folder in TestProjects do
  begin
    var Item := Default(TTestProject);
    Item.Folder := Folder;
    Item.Name := Folder;
    Projects := Projects + [Item];
  end;
  if Projects = nil then
    Exit;
  var Repository := GitFolderOf(Shell.FFolder);
  if Repository = '' then
    Repository := Shell.FFolder;
  var Everything := '';
  var Requests: TArray<string> := nil;
  for var Item in ReachedProjects(Projects, Repository, ExtractFileDir(ExtractFileDir(LumiExePath)), Saved, Everything) do
    Requests := Requests + [Item.Folder + '|'];
  if Requests <> nil then
  begin
    var Asked := FLastRun;
    StartJobs(Requests, False, True);
    FLastRun := Asked;
  end;
end;

{ ---- the explorer ---- }

function TIdeTests.BuildPanel(AOwner: TComponent): TPanel;

  function Tool(const AIcon, AHint: string; ATag: Integer; const AAction: TProc): TToolItem;
  begin
    Result := FTools.AddButton(AIcon, AAction);
    Result.Hint := AHint;
    Result.Tag := ATag;
    Result.OnUpdate := ToolUpdate;
  end;

begin
  Result := TPanel.Create(AOwner);
  TestTree := TTreeView.Create(Result);
  TestTree.ToggleOnNodeClick := False;
  TestTree.Name := 'TestTree';
  TestTree.Parent := Result;
  TestTree.Align := alClient;
  TestTree.OnNodeDblClick := OpenTest;
  TestTree.OnDrawNodeText := DrawNodeText;

  FTools := TToolBar.Create(Result);
  FTools.Name := 'TestTools';
  FTools.Parent := Result;
  FTools.Height := MulDiv(30, Shell.CurrentPPI, 96);
  FTools.Align := alTop;
  FTools.ShowHint := True;
  Tool('play-all', PlainCaption(SRes(@STestsRunAll)), 1, procedure begin RunTests; end);
  Tool('play', PlainCaption(SRes(@STestsRunFailed)), 2, procedure begin RunFailed; end);
  Tool('stop', SRes(@STestsStop), 3, procedure begin Stop; end);
  FTools.AddSeparator;
  Tool('filter', SRes(@STestsFailedOnly), 4, procedure
    begin
      FFailedOnly := not FFailedOnly;
      FMustFill := True;
      FFilled := 0;
      FillTree;
    end);
  Tool('clock', SRes(@STestsSlowest), 5, procedure
    begin
      FSlowestFirst := not FSlowestFirst;
      FMustFill := True;
      FFilled := 0;
      FillTree;
    end);
  FTools.AddSeparator;
  Tool('file-save', SRes(@STestsRunOnSave), 6, procedure begin FRunsOnSave := not FRunsOnSave; end);

  FSummary := TLabel.Create(Result);
  FSummary.Name := 'TestSummary';
  FSummary.Parent := Result;
  FSummary.AutoSize := False;
  FSummary.Height := MulDiv(20, Shell.CurrentPPI, 96);
  FSummary.Align := alTop;
  FSummary.AlignWithMargins := True;
  FSummary.Margins.SetBounds(6, 2, 3, 0);

  FSearch := TEdit.Create(Result);
  FSearch.Name := 'TestSearch';
  FSearch.Parent := Result;
  FSearch.Align := alTop;
  FSearch.AlignWithMargins := True;
  FSearch.Margins.SetBounds(3, 3, 3, 3);
  FSearch.SearchIcon := True;
  FSearch.OnChange := SearchChanged;
end;

procedure TIdeTests.ToolUpdate(ASender: TObject);
begin
  var Item := TToolItem(ASender);
  case Item.Tag of
    2: Item.Enabled := FailedTestNames <> '';
    3: Item.Enabled := IsBusy;
    4: Item.Checked := FFailedOnly;
    5: Item.Checked := FSlowestFirst;
    6: Item.Checked := FRunsOnSave;
  end;
end;

procedure TIdeTests.SearchChanged(ASender: TObject);
begin
  FMustFill := True;
  FFilled := 0;
  FillTree;
end;

{ passed, failed, how long; dimmed when a result is of an earlier state }
procedure TIdeTests.ShowSummary;
begin
  if FSummary = nil then
    Exit;
  var Passed := 0;
  var Failed := 0;
  var Skipped := 0;
  var Milliseconds: Int64 := 0;
  var HasOld := False;
  for var Entry in FEntries do
  begin
    if Entry.Status = 'pass' then
      Inc(Passed)
    else if Entry.HasFailed then
      Inc(Failed)
    else if Entry.Status = 'ignored' then
      Inc(Skipped);
    Inc(Milliseconds, Entry.Milliseconds);
    HasOld := HasOld or IsOld(Entry);
  end;
  var Said := '';
  if Passed + Failed + Skipped > 0 then
  begin
    Said := Format('%s %d · %s %d', [SRes(@STestPassed), Passed, SRes(@STestFailed), Failed]);
    if Skipped > 0 then
      Said := Said + Format(' · %s %d', [SRes(@STestIgnored), Skipped]);
    Said := Said + ' · ' + (if Milliseconds < 1000 then IntToStr(Milliseconds) + ' ms' else FormatFloat('0.0', Milliseconds / 1000) + ' s');
  end;
  { a build that failed: the results below are not of these sources }
  if FBroken.Count > 0 then
  begin
    Said := SRes(@STestsBuildFailed) + (if Said <> '' then ' · ' + Said else '');
    HasOld := True;
  end;
  FSummary.Caption := Said;
  FSummary.Font.Color := Theme(if HasOld then 'text.secondary' else if Failed > 0 then 'status.danger' else 'text');
end;

function IconOf(const AStatus: string; AIsRunning: Boolean): string;
begin
  if AIsRunning then
    Exit('clock');
  Result := if AStatus = 'pass' then 'check' else if AStatus = 'fail' then 'close' else if AStatus = 'error' then 'msg-error'
    else if AStatus = 'ignored' then 'last' else '';
end;

function StatusText(AEntry: TTestEntry): string;
begin
  Result := if AEntry.Status = 'pass' then SRes(@STestPassed) else if AEntry.Status = 'fail' then SRes(@STestFailed)
    else if AEntry.Status = 'error' then SRes(@STestError) else if AEntry.IsNotWritten then SRes(@STestNotWritten)
    else if AEntry.Status = 'ignored' then SRes(@STestIgnored) else '';
end;

procedure TIdeTests.UpdateNode(AEntry: TTestEntry);
begin
  if (AEntry.Node = nil) or FMustFill then
    Exit;
  AEntry.Node.IconName := IconOf(AEntry.Status, AEntry.IsRunning);
  var Said := StatusText(AEntry);
  if Said <> '' then
  begin
    Said := Said + ' (' + IntToStr(AEntry.Milliseconds) + ' ms)';
    if (AEntry.Message <> '') and not AEntry.IsNotWritten then
      Said := Said + ' ' + AEntry.Message.Replace(#10, ' ');
  end;
  AEntry.Node.SubText := Said;
  { the class and the unit it is in stand out }
  if AEntry.HasFailed then
  begin
    var Above := AEntry.Node.Parent;
    while Assigned(Above) do
    begin
      Above.Bold := True;
      Above := Above.Parent;
    end;
  end;
end;

{ the nodes the user closed stay closed when the tree is made again }
procedure TIdeTests.KeepCollapsed(ANodes: TTreeNodes);
begin
  for var I := 0 to ANodes.Count - 1 do
  begin
    var Node := TTreeNode(ANodes[I]);
    if Node.Children.Count = 0 then
      Continue;
    FCollapsed.AddOrSetValue(Node.Hint + '|' + Node.Text, not Node.Expanded);
    KeepCollapsed(Node.Children);
  end;
end;

{ project (when there are several), unit, class, test; the slowest first: the tests alone }
procedure TIdeTests.FillTree;
begin
  if (TestTree = nil) or not FMustFill or ((FFilled <> 0) and (GetTickCount64 < FFilled + FillInterval)) then
  begin
    if Assigned(TestTree) then
      TestTree.Invalidate;
    Exit;
  end;
  FMustFill := False;
  FFilled := GetTickCount64;
  var Selected := if Assigned(TestTree.SelectedNode) then TestTree.SelectedNode.Hint else '';
  var Top := TestTree.ScrollTop;
  for var Entry in FEntries do
    Entry.Node := nil;
  KeepCollapsed(TestTree.RootNodes);
  TestTree.RootNodes.Clear;

  var Shown := autofree TList<TTestEntry>.Create;
  var Wanted := Trim(FSearch.Text).ToLower;
  var Projects: TArray<string> := nil;
  for var Entry in FEntries do
  begin
    if not IsListed(Entry.Project, Projects) then
      Projects := Projects + [Entry.Project];
    if (not FFailedOnly or Entry.HasFailed) and ((Wanted = '') or (Entry.UnitName + '.' + Entry.FullName + ' ' + Entry.Title).ToLower.Contains(Wanted)) then
      Shown.Add(Entry);
  end;

  var Nodes := autofree TDictionary<string, TTreeNode>.Create;
  var NodeOf := function(AParent: TTreeNode; const AKey, AText, AHint: string): TTreeNode
    begin
      if Nodes.TryGetValue(AKey.ToLower, Result) then
        Exit;
      Result := if AParent = nil then TTreeNode(TestTree.RootNodes.Add) else AParent.AddChild(AText);
      Result.Text := AText;
      Result.Hint := AHint;
      var IsCollapsed := False;
      Result.Expanded := not (FCollapsed.TryGetValue(AHint + '|' + AText, IsCollapsed) and IsCollapsed);
      Nodes.Add(AKey.ToLower, Result);
    end;
  if FSlowestFirst then
  begin
    Shown.Sort(TComparer<TTestEntry>.Construct(
      function(const A, B: TTestEntry): Integer
      begin
        Result := B.Milliseconds - A.Milliseconds;
        if Result = 0 then
          Result := CompareText(A.FullName, B.FullName);
      end));
    for var Entry in Shown do
    begin
      Entry.Node := TTreeNode(TestTree.RootNodes.Add);
      Entry.Node.Text := Entry.FullName;
    end;
  end
  else
    for var Entry in Shown do
    begin
      var Above: TTreeNode := nil;
      if Length(Projects) > 1 then
        Above := NodeOf(nil, Entry.Project, ExtractFileName(Entry.Project), '');
      Above := NodeOf(Above, Entry.Project + '|' + Entry.UnitName, Entry.UnitName, '');
      Above := NodeOf(Above, Entry.Project + '|' + Entry.UnitName + '|' + Entry.TestClass, Entry.TestClass, Entry.TestClass);
      Entry.Node := Above.AddChild(if Entry.Title <> '' then Entry.Title else Entry.Method);
    end;
  NodeOf := nil;
  for var Entry in Shown do
  begin
    Entry.Node.Hint := Entry.FullName;
    Entry.Node.Data := Entry;
    UpdateNode(Entry);
  end;
  TestTree.BuildFlatList;
  if Selected <> '' then
    for var Entry in Shown do
      if Entry.Node.Hint = Selected then
      begin
        TestTree.SelectNode(Entry.Node);
        Break;
      end;
  TestTree.ScrollTop := Top;
  TestTree.Invalidate;
end;

{ a result of an earlier state: dimmed }
procedure TIdeTests.DrawNodeText(ANode: TTreeNode; ACanvas: TD2DCanvas; const ARect: TRect; var ADone: Boolean);
begin
  if (ANode.Data is TTestEntry) and IsOld(TTestEntry(ANode.Data)) then
  begin
    ACanvas.DrawTextRect(ARect, ANode.Text, taLeftJustify, Theme('text.secondary'), 0.7, 0, True);
    ADone := True;
  end;
end;

function TIdeTests.FailedTestNames: string;
begin
  Result := '';
  for var Entry in FEntries do
    if Entry.HasFailed then
      Result := Result + (if Result = '' then '' else ',') + Entry.FullName;
end;

function TIdeTests.SelectedTestNames: string;
begin
  Result := '';
  var Node := TestTree.SelectedNode;
  if Node = nil then
    Exit;
  { a test or a class by its hint; a unit or a project: its classes }
  if Node.Hint <> '' then
    Exit(Node.Hint);
  for var I := 0 to Node.Children.Count - 1 do
    if Node.Children[I].Hint <> '' then
      Result := Result + (if Result = '' then '' else ',') + Node.Children[I].Hint
    else
      for var J := 0 to Node.Children[I].Children.Count - 1 do
        Result := Result + (if Result = '' then '' else ',') + Node.Children[I].Children[J].Hint;
end;

procedure TIdeTests.GoToLine(AEditor: TCodeEditor; ALine: Integer);
begin
  AEditor.TextPosition := GetPosition(1, ALine - 1);
  if AEditor.CanFocus then
    AEditor.SetFocus;
end;

{ a test's method (or a class's declaration) in its unit }
procedure TIdeTests.OpenTest(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') then
    Exit;
  var Entry: TTestEntry := nil;
  for var Item in FEntries do
    if (Entry = nil) and ((Item = ANode.Data) or ((ANode.Data = nil) and (Item.TestClass = ANode.Hint))) then
      Entry := Item;
  if Entry = nil then
    Exit;
  if Entry.FileName <> '' then
  begin
    var Script := Shell.OpenFile(Entry.FileName);
    if Assigned(Script) then
      GoToLine(Script, if ANode.Data = nil then 1 else Entry.Line);
    Exit;
  end;
  var FileName := UnitFile(Entry.Project, Entry.UnitName);
  if FileName = '' then
    Exit;
  var Editor := Shell.OpenFile(FileName);
  if Editor = nil then
    Exit;
  Scan(Editor);
  { a row at its values, a method at its body }
  var Best := 0;
  for var Place in FPlaces[Editor] do
    if SameText(Place.TestClass, Entry.TestClass) then
      if ANode.Data = nil then
      begin
        if Place.Kind = tpClass then
          Best := Place.Line;
      end
      else if SameText(Place.Method, Entry.Base) and ((Best = 0) or (if Entry.Row > 0 then Place.Row = Entry.Row else Place.IsBody)) then
        Best := Place.Line;
  if Best > 0 then
    GoToLine(Editor, Best);
end;

function TIdeTests.ResultsDoc: TJsonObject;
begin
  var Tests := TJsonArray.Create;
  for var Entry in FEntries do
  begin
    var Item := JsonObjectOf(['project', Entry.Project, 'unit', Entry.UnitName, 'class', Entry.TestClass, 'method', Entry.Method,
      'title', Entry.Title, 'status', Entry.Status, 'ms', Entry.Milliseconds, 'message', Entry.Message, 'old', IsOld(Entry),
      'notWritten', Entry.IsNotWritten, 'script', Entry.FileName]);
    if Length(Entry.Failures) > 0 then
    begin
      Item.S['file'] := if Entry.Failures[0].FileName <> '' then Entry.Failures[0].FileName else
        UnitFile(Entry.Project, Entry.Failures[0].UnitName);
      Item.I['line'] := Entry.Failures[0].Line;
      if Entry.Failures[0].HasValues then
      begin
        Item.S['expected'] := Entry.Failures[0].Expected;
        Item.S['actual'] := Entry.Failures[0].Actual;
      end;
    end;
    Tests.Add(Item);
  end;
  var Broken := TJsonArray.Create;
  for var Project in TestProjects do
    if FBroken.ContainsKey(Project.ToLower) then
      Broken.Add(Project);
  Result := JsonObjectOf(['project', TestProjectFolder, 'running', IsBusy, 'buildFailed', Broken, 'tests', Tests]);
end;

{ ---- the editor ---- }

function TIdeTests.OpenEditors: TArray<TCodeEditor>;
begin
  Result := nil;
  if Shell.Tabs = nil then
    Exit;
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[I].ControlCount > 0) and (Shell.Tabs.Pages[I].Controls[0] is TCodeEditor) then
      Result := Result + [TCodeEditor(Shell.Tabs.Pages[I].Controls[0])];
end;

function TIdeTests.FileOf(AEditor: TCodeEditor): string;
begin
  Result := '';
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[I].ControlCount > 0) and (Shell.Tabs.Pages[I].Controls[0] = AEditor) then
      Result := ExpandFileName(Shell.Tabs.Pages[I].Hint);
end;

{ classes the program told of: their text may not say that they are tests }
function TIdeTests.KnownClasses: TArray<string>;
begin
  Result := nil;
  for var Entry in FEntries do
    if (Length(Result) = 0) or (Result[High(Result)] <> Entry.TestClass) then
      Result := Result + [Entry.TestClass];
end;

procedure TIdeTests.EditorOpened(AEditor: TCodeEditor);
begin
  AEditor.OnRunMarkClick := RunMarkClick;
  AEditor.OnLineNoteClick := LineNoteClick;
  Scan(AEditor);
  ShowMarks(AEditor);
end;

procedure TIdeTests.EditorChanged(AEditor: TCodeEditor);
begin
  var Extension := ExtractFileExt(FileOf(AEditor)).ToLower;
  if not '|.pas|.inc|.fpr|.dpr|.lpr|.pp|.form|'.Contains('|' + Extension + '|') then
    Exit;
  FChangeCounts.AddOrSetValue(AEditor, AEditor.UndoList.ChangeCount);
  if FEntries.Count > 0 then
    SourcesChanged;
  if FToScan.IndexOf(AEditor) < 0 then
    FToScan.Add(AEditor);
  FScanTimer.Enabled := False;
  FScanTimer.Enabled := True;
end;

procedure TIdeTests.ScanTick(ASender: TObject);
begin
  FScanTimer.Enabled := False;
  { one that closed meanwhile is only compared }
  for var Editor in OpenEditors do
    if FToScan.IndexOf(Editor) >= 0 then
    begin
      Scan(Editor);
      ShowMarks(Editor);
    end;
  FToScan.Clear;
end;

procedure TIdeTests.Scan(AEditor: TCodeEditor);
begin
  { the editors that closed }
  var Open := OpenEditors;
  if FPlaces.Count > Length(Open) then
    for var Known in FPlaces.Keys.ToArray do
    begin
      var IsOpen := False;
      for var Editor in Open do
        IsOpen := IsOpen or (Editor = Known);
      if not IsOpen then
      begin
        FPlaces.Remove(Known);
        FChangeCounts.Remove(Known);
      end;
    end;
  var Extension := ExtractFileExt(FileOf(AEditor)).ToLower;
  FPlaces.AddOrSetValue(AEditor, if (Extension = '.pas') or (Extension = '') or IsProgramFileName('a' + Extension) then
    TestPlacesOf(AEditor.Text, KnownClasses) else nil);
end;

procedure TIdeTests.ShowAllMarks;
begin
  for var Editor in OpenEditors do
  begin
    { opened before the program told its classes }
    if not FPlaces.ContainsKey(Editor) then
      Scan(Editor);
    ShowMarks(Editor);
  end;
end;

type
  { the results under a mark }
  TMarkSum = record
    Count, Passed, Failed, Skipped, Running, Old: Integer;
    Milliseconds: Integer;
    Said: string;
    procedure Take(AEntry: TTestEntry; AIsOld: Boolean);
    function Kind: TEditorRunMarkKind;
  end;

procedure TMarkSum.Take(AEntry: TTestEntry; AIsOld: Boolean);
begin
  Inc(Count);
  Inc(Milliseconds, AEntry.Milliseconds);
  if AEntry.IsRunning then
    Inc(Running);
  if AIsOld then
    Inc(Old);
  if AEntry.Status = 'pass' then
    Inc(Passed)
  else if AEntry.HasFailed then
  begin
    Inc(Failed);
    if Said = '' then
      Said := AEntry.Message;
  end
  else if AEntry.Status <> '' then
    Inc(Skipped);
end;

{ passed: every one of them has }
function TMarkSum.Kind: TEditorRunMarkKind;
begin
  Result := if Running > 0 then rmRunning else if Failed > 0 then rmFailed else if (Count = 0) or (Passed + Skipped < Count) then rmNotRun
    else if Skipped > 0 then rmSkipped else rmPassed;
end;

procedure TIdeTests.ShowMarks(AEditor: TCodeEditor);
begin
  var Places: TArray<TTestPlace>;
  if not FPlaces.TryGetValue(AEditor, Places) or (Places = nil) then
  begin
    AEditor.RunMarks := nil;
    AEditor.LineNotes := nil;
    Exit;
  end;
  var UnitName := ChangeFileExt(ExtractFileName(FileOf(AEditor)), '');
  var Sums := autofree TDictionary<string, TMarkSum>.Create;
  for var Entry in FEntries do
    if (UnitName = '') or SameText(Entry.UnitName, UnitName) then
      for var Name in [Entry.TestClass, Entry.TestClass + '.' + Entry.Base, if Entry.Row > 0 then Entry.FullName else ''] do
        if Name <> '' then
        begin
          var Sum := Default(TMarkSum);
          Sums.TryGetValue(Name.ToLower, Sum);
          Sum.Take(Entry, IsOld(Entry));
          Sums.AddOrSetValue(Name.ToLower, Sum);
        end;

  { a mark a line: the method's over the row's and the class's }
  var Lines := autofree TDictionary<Integer, TTestPlace>.Create;
  for var Place in Places do
  begin
    var Known: TTestPlace;
    if not Lines.TryGetValue(Place.Line, Known) or (Place.Kind = tpMethod) then
      Lines.AddOrSetValue(Place.Line, Place);
  end;
  var Numbers := Lines.Keys.ToArray;
  TArray.Sort<Integer>(Numbers);
  var Marks: TArray<TEditorRunMark>;
  SetLength(Marks, Length(Numbers));
  for var I := 0 to High(Numbers) do
  begin
    var Place := Lines[Numbers[I]];
    var Sum := Default(TMarkSum);
    Sums.TryGetValue(Place.FullName.ToLower, Sum);
    Marks[I].Line := Place.Line - 1;
    Marks[I].Kind := Sum.Kind;
    Marks[I].IsOld := (Sum.Old > 0) and (Sum.Running = 0);
    Marks[I].Hint := Place.FullName;
    if Sum.Kind in [rmPassed, rmFailed] then
      Marks[I].Hint := Place.FullName + sLineBreak + (if Sum.Kind = rmPassed then SRes(@STestPassed) else SRes(@STestFailed)) +
        Format(' (%d ms)', [Sum.Milliseconds]) + (if Sum.Said <> '' then sLineBreak + Copy(Sum.Said, 1, 600) else '');
  end;
  AEditor.RunMarks := Marks;
  var Entries: TArray<TTestEntry>;
  var Failures: TArray<TTestFailure>;
  AEditor.LineNotes := NotesOf(AEditor, Entries, Failures);
end;

{ a value short enough for a line's end }
function ShortValue(const AFailure: TTestFailure; const AValue: string): string;
begin
  Result := AValue;
  if AFailure.IsText then
    Result := '"' + AValue.Replace(#13, '\r').Replace(#10, '\n').Replace(#9, '\t') + '"';
  if Length(Result) > ValueLength then
    Result := Copy(Result, 1, ValueLength - 3) + '...';
end;

function NoteText(AEntry: TTestEntry; const AFailure: TTestFailure): string;
begin
  if AEntry.IsNotWritten then
    Result := SRes(@STestNotWritten) + (if AFailure.HasValues then ': ' + ShortValue(AFailure, AFailure.Actual) else '')
  else if AFailure.HasValues then
    Result := SRes(@STestExpectedActual, [ShortValue(AFailure, AFailure.Expected), ShortValue(AFailure, AFailure.Actual)])
  else
  begin
    Result := AFailure.Message.Split([#10])[0];
    if Length(Result) > NoteLength then
      Result := Copy(Result, 1, NoteLength - 3) + '...';
  end;
end;

function TIdeTests.NotesOf(AEditor: TCodeEditor; out AEntries: TArray<TTestEntry>; out AFailures: TArray<TTestFailure>): TArray<TEditorLineNote>;
begin
  Result := nil;
  AEntries := nil;
  AFailures := nil;
  var UnitName := ChangeFileExt(ExtractFileName(FileOf(AEditor)), '');
  var Places: TArray<TTestPlace>;
  FPlaces.TryGetValue(AEditor, Places);
  var Notes := autofree TDictionary<Integer, TEditorLineNote>.Create;
  var Entries := autofree TDictionary<Integer, TTestEntry>.Create;
  var Failures := autofree TDictionary<Integer, TTestFailure>.Create;
  { the lines that failed, wherever they are now: the text gone through once }
  var Wanted := autofree TDictionary<string, TArray<Integer>>.Create;
  for var Entry in FEntries do
    for var Failure in Entry.Failures do
      if SameText(Failure.UnitName, UnitName) and (Failure.LineText <> '') then
        Wanted.AddOrSetValue(Failure.LineText, nil);
  if Wanted.Count > 0 then
    for var Line := 0 to AEditor.Lines.Count - 1 do
    begin
      var Text := Trim(AEditor.Lines[Line]);
      var Known: TArray<Integer>;
      if (Text <> '') and Wanted.TryGetValue(Text, Known) then
        Wanted[Text] := Known + [Line];
    end;
  for var Entry in FEntries do
    for var Failure in Entry.Failures do
    begin
      if not SameText(Failure.UnitName, UnitName) and not SameText(Entry.UnitName, UnitName) then
        Continue;
      var Note := Default(TEditorLineNote);
      Note.IsOld := IsOld(Entry);
      Note.Text := NoteText(Entry, Failure);
      { the line, where it is now: the nearest that reads the same. Not there: nothing is said of another }
      var Found := -1;
      if SameText(Failure.UnitName, UnitName) and (Failure.LineText <> '') then
        for var Line in Wanted[Failure.LineText] do
          if (Found < 0) or (Abs(Line - Failure.Line + 1) < Abs(Found - Failure.Line + 1)) then
            Found := Line;
      { a row: at its values too - the check is every row's }
      var RowLine := -1;
      if Entry.Row > 0 then
        for var Place in Places do
          if (Place.Kind = tpRow) and (Place.Row = Entry.Row) and SameText(Place.TestClass, Entry.TestClass) and SameText(Place.Method, Entry.Base) then
            RowLine := Place.Line - 1;
      for var Line in [Found, RowLine] do
        if (Line >= 0) and not Notes.ContainsKey(Line) then
        begin
          Note.Line := Line;
          Notes.Add(Line, Note);
          Entries.Add(Line, Entry);
          Failures.Add(Line, Failure);
        end;
    end;
  var Numbers := Notes.Keys.ToArray;
  TArray.Sort<Integer>(Numbers);
  for var Line in Numbers do
  begin
    Result := Result + [Notes[Line]];
    AEntries := AEntries + [Entries[Line]];
    AFailures := AFailures + [Failures[Line]];
  end;
end;

function TIdeTests.PlaceAt(AEditor: TCodeEditor; ALine0: Integer; out APlace: TTestPlace): Boolean;
begin
  Scan(AEditor);
  Result := False;
  for var Place in FPlaces[AEditor] do
    if (Place.Line = ALine0 + 1) and (not Result or (Place.Kind = tpMethod)) then
    begin
      APlace := Place;
      Result := True;
    end;
end;

{ the project the editor's tests are in: the one that told of them, the one whose folder they are in, the first }
function TIdeTests.ProjectOf(AEditor: TCodeEditor; const ATestClass: string): string;
begin
  var FileName := FileOf(AEditor);
  var UnitName := ChangeFileExt(ExtractFileName(FileName), '');
  for var Entry in FEntries do
    if SameText(Entry.TestClass, ATestClass) and SameText(Entry.UnitName, UnitName) then
      Exit(Entry.Project);
  Result := '';
  for var Project in TestProjects do
    if FileName.ToLower.StartsWith(IncludeTrailingPathDelimiter(Project).ToLower) and (Length(Project) > Length(Result)) then
      Result := Project;
  if Result = '' then
    Result := TestProjectFolder;
end;

procedure TIdeTests.RunMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
begin
  var Editor := TCodeEditor(ASender);
  var Place: TTestPlace;
  if not PlaceAt(Editor, ALine, Place) then
    Exit;
  var Project := ProjectOf(Editor, Place.TestClass);
  if Project = '' then
  begin
    Shell.Log(SRes(@STestsNoProject));
    Exit;
  end;
  var Request := Project + '|' + Place.FullName;
  { after the click: what is saved may be formatted }
  Vcl.Base.Forms.Queue(procedure begin StartJobs([Request], False, False); end);
end;

function TIdeTests.MarkMenu(AEditor: TCodeEditor; const APlace: TPoint): Boolean;
begin
  var Line := AEditor.RunMarkAt(APlace.X, APlace.Y);
  var Place: TTestPlace;
  Result := (Line >= 0) and PlaceAt(AEditor, Line, Place);
  if not Result then
    Exit;
  var Name := Place.FullName;
  var Popup := TPopupMenu.Create(Shell);
  Popup.AddItem(SRes(@STestRun), procedure(ASender: TObject) begin RunMarkClick(AEditor, Line, Point(0, 0)); end);
  Popup.AddItem(SRes(@STestDebug), procedure(ASender: TObject) begin DebugTest(Name); end).Enabled := not Shell.Debugging.DebugRunning;
  var At := AEditor.ClientToScreen(APlace);
  Popup.Popup(At.X, At.Y);
end;

{ the two values side by side }
procedure CompareValues(AShell: TIdeShell; const ATitle: string; const AFailure: TTestFailure);
begin
  var Dialog := autofree AShell.ModalDialog(ATitle, dsView);
  var Bottom := TPanel.Create(Dialog);
  Bottom.Parent := Dialog;
  Bottom.Align := alBottom;
  Bottom.Height := 44;
  var Close := TButton.Create(Bottom);
  Close.Parent := Bottom;
  Close.Caption := SRes(@SDialogClose);
  Close.ModalResult := mrCancel;
  Close.Cancel := True;
  Close.Default := True;
  Close.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
  Close.Anchors := [akRight, akTop];
  var Viewer := TDiffViewer.Create(Dialog);
  Viewer.Parent := Dialog;
  Viewer.Align := alClient;
  Viewer.LeftTitle := SRes(@STestExpected);
  Viewer.RightTitle := SRes(@STestActual);
  Viewer.SetTexts(AFailure.Expected, AFailure.Actual);
  Dialog.ShowModal;
end;

procedure TIdeTests.LineNoteClick(ASender: TObject; ALine: Integer);
begin
  var Editor := TCodeEditor(ASender);
  Scan(Editor);
  var Entries: TArray<TTestEntry>;
  var Failures: TArray<TTestFailure>;
  var Notes := NotesOf(Editor, Entries, Failures);
  for var I := 0 to High(Notes) do
    if Notes[I].Line = ALine then
    begin
      var Failure := Failures[I];
      var Name := Entries[I].FullName;
      var Popup := TPopupMenu.Create(Shell);
      var Fix: TEditorMarkerFix;
      if ValueFix(Editor, ALine, Fix) then
        Popup.AddItem(Fix.Title, procedure(ASender: TObject)
          begin
            Editor.ApplyMarkerFix(Fix);
            EditorChanged(Editor);
          end);
      if Failure.HasValues and not Entries[I].IsNotWritten then
        Popup.AddItem(SRes(@STestCompare), procedure(ASender: TObject) begin CompareValues(Shell, Name, Failure); end);
      Popup.AddItem(SRes(@STestRun), procedure(ASender: TObject) begin RunTests(Name); end);
      Popup.AddItem(SRes(@STestDebug), procedure(ASender: TObject) begin DebugTest(Name); end).Enabled := not Shell.Debugging.DebugRunning;
      Popup.Popup(Mouse.CursorPos.X, Mouse.CursorPos.Y);
      Exit;
    end;
end;

{ the same value, though written another way: 12.50 and 12.5, 'a' and "a" }
function IsWrittenValue(const AWritten: string; const AFailure: TTestFailure): Boolean;
begin
  if (AWritten = 'ToDo') or (AWritten = '''ToDo''') then
    Exit(True);
  var Expected := PascalValue(AFailure.Expected, AFailure.IsText);
  if Expected = '' then
    Exit(False);
  var A, B: Double;
  if TryStrToFloat(AWritten.Replace('_', ''), A, TFormatSettings.Invariant) and TryStrToFloat(Expected, B, TFormatSettings.Invariant) then
    Result := A = B
  else
    Result := if Expected.StartsWith('''') then AWritten = Expected else SameText(AWritten, Expected);
end;

function TIdeTests.ValueFix(AEditor: TCodeEditor; ALine0: Integer; out AFix: TEditorMarkerFix): Boolean;
begin
  Result := False;
  var Entries: TArray<TTestEntry>;
  var Failures: TArray<TTestFailure>;
  var Notes := NotesOf(AEditor, Entries, Failures);
  for var I := 0 to High(Notes) do
  begin
    if (Notes[I].Line <> ALine0) or Notes[I].IsOld or not Failures[I].HasValues then
      Continue;
    var Value := PascalValue(Failures[I].Actual, Failures[I].IsText);
    if Value = '' then
      Exit;
    { the value of a row, or the one written in the check }
    var Text := AEditor.Lines[ALine0];
    var First, After: Integer;
    var Cells := DataCellsOf(Text);
    if Cells <> nil then
    begin
      First := Cells[High(Cells)].First;
      After := Cells[High(Cells)].After;
    end
    else if not ExpectedIn(Text, First, After) then
      Exit;
    if not IsWrittenValue(Copy(Text, First, After - First), Failures[I]) then
      Exit;
    AFix := TextFix(SRes(@STestSetExpected, [ShortValue(Failures[I], Failures[I].Actual)]), ALine0, First, After, Value);
    Exit(True);
  end;
end;

function TIdeTests.TestAtCaret(AEditor: TCodeEditor): string;
begin
  Result := '';
  if AEditor = nil then
    Exit;
  var Caret := Min(AEditor.TextPosition.Line, AEditor.Lines.Count - 1);
  var Places := TestPlacesOf(AEditor.Text, KnownClasses);
  { on a declaration, a row or a class's line }
  for var Place in Places do
    if (Place.Line = Caret + 1) and ((Result = '') or (Place.Kind = tpMethod)) then
      Result := Place.FullName;
  if Result <> '' then
    Exit;

  { the routine the caret is in: the nearest "procedure TClass.Method" above it }
  var Heading := TRegEx.Create('^\s*(class\s+)?(procedure|function|constructor|destructor)\s+(\w+)\.(\w+)', [roIgnoreCase]);
  for var Line := Caret downto 0 do
  begin
    var Found := Heading.Match(AEditor.Lines[Line]);
    if not Found.Success then
      Continue;
    var TestClass := Found.Groups[3].Value;
    var Method := Found.Groups[4].Value;
    for var Place in Places do
      if SameText(Place.TestClass, TestClass) then
      begin
        if SameText(Place.Method, Method) then
          Exit(Place.TestClass + '.' + Place.Method);
        Result := Place.TestClass;
      end;
    for var Entry in FEntries do
      if SameText(Entry.TestClass, TestClass) then
      begin
        if SameText(Entry.Base, Method) then
          Exit(Entry.TestClass + '.' + Entry.Base);
        Result := Entry.TestClass;
      end;
    Exit;
  end;
end;

procedure TIdeTests.RunAtCaret(AEditor: TCodeEditor);
begin
  var Test := TestAtCaret(AEditor);
  if Test = '' then
    Exit;
  var Project := ProjectOf(AEditor, Test.Split(['.'])[0]);
  StartJobs(if Project <> '' then [Project + '|' + Test] else nil, False, False);
end;

function TIdeTests.DataKey(AEditor: TCodeEditor; AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if AEditor.ReadOnly or AEditor.CompletionProposal.Visible or
    not (((AKey = VK_TAB) and (AShift - [ssShift] = [])) or ((AKey = VK_RETURN) and (AShift = []))) then
    Exit;
  var Caret := AEditor.TextPosition;
  if (Caret.Line < 0) or (Caret.Line >= AEditor.Lines.Count) then
    Exit;
  var Cells := DataCellsOf(AEditor.Lines[Caret.Line]);
  { Enter at the line's end alone; Tab before the row indents as ever }
  if (Cells = nil) or ((AKey = VK_RETURN) and (Trim(Copy(AEditor.Lines[Caret.Line], Caret.Char, MaxInt)) <> '')) or
    ((AKey = VK_TAB) and (Caret.Char < Cells[0].First)) then
    Exit;

  var Current := 0;
  for var I := 0 to High(Cells) do
    if Caret.Char >= Cells[I].First then
      Current := I;
  { the rows one under another }
  var First := Caret.Line;
  while (First > 0) and (DataCellsOf(AEditor.Lines[First - 1]) <> nil) do
    Dec(First);
  var Last := Caret.Line;
  while (Last < AEditor.Lines.Count - 1) and (DataCellsOf(AEditor.Lines[Last + 1]) <> nil) do
    Inc(Last);
  var Rows: TArray<string> := nil;
  for var I := First to Last do
    Rows := Rows + [AEditor.Lines[I]];
  var Row := Caret.Line - First;
  if AKey = VK_RETURN then
  begin
    { the same values again, what they give to be written }
    var Added := Copy(Rows[Row], 1, Cells[High(Cells)].After - 1);
    if Length(Cells) > 1 then
      Added := Copy(Added, 1, Cells[High(Cells)].First - 1) + '''ToDo''';
    Insert(Added + ')]', Rows, Row + 1);
    Inc(Row);
    Current := 0;
  end
  else
  begin
    Current := Current + (if ssShift in AShift then -1 else 1);
    { past the last: the next row's first }
    if Current > High(Cells) then
    begin
      Current := 0;
      Row := if Row < High(Rows) then Row + 1 else 0;
    end
    else if Current < 0 then
    begin
      Row := if Row > 0 then Row - 1 else High(Rows);
      Current := High(DataCellsOf(Rows[Row]));
    end;
  end;

  var Aligned := AlignedRows(Rows);
  var Before := '';
  for var I := First to Last do
    Before := Before + (if I > First then #10 else '') + AEditor.Lines[I];
  if string.Join(#10, Aligned) <> Before then
    AEditor.TextBetween[GetPosition(1, First), GetPosition(Length(AEditor.Lines[Last]) + 1, Last)] := string.Join(sLineBreak, Aligned);
  Cells := DataCellsOf(AEditor.Lines[First + Row]);
  Current := EnsureRange(Current, 0, High(Cells));
  var From := GetPosition(Cells[Current].First, First + Row);
  var Till := GetPosition(Cells[Current].After, First + Row);
  AEditor.SetTextPositionAndSelection(Till, From, Till);
  Result := True;
end;

{ ---- to the test, to what it tests ---- }

function TIdeTests.OpenTestOf(const ARoutine: TTestedRoutine): Boolean;
begin
  Result := False;
  var Wanted := TestClassFor(ARoutine);
  { the units a test of it may be in: where one was told of, or named after its unit }
  var Files: TArray<string> := nil;
  for var Entry in FEntries do
    if SameText(Entry.TestClass, Wanted) or SameText(Entry.TestClass + 's', Wanted) then
    begin
      var FileName := UnitFile(Entry.Project, Entry.UnitName);
      if (FileName <> '') and not IsListed(FileName, Files) then
        Files := Files + [FileName];
    end;
  for var Project in TestProjects do
    for var FileName in Shell.SearchFiles(ARoutine.UnitName + 'Test*.pas', Project) do
      if not IsListed(ExpandFileName(FileName), Files) then
        Files := Files + [ExpandFileName(FileName)];

  var Names, Places: TArray<string>;
  for var FileName in Files do
  begin
    var Editor := Shell.EditorForFile(FileName);
    var Text := if Assigned(Editor) then Editor.Text else TFile.ReadAllText(FileName, TEncoding.UTF8);
    var Known := TestPlacesOf(Text, KnownClasses);
    for var Place in Known do
    begin
      if (Place.Kind <> tpMethod) or not Place.IsBody or
        not (SameText(Place.TestClass, Wanted) or SameText(Place.TestClass + 's', Wanted)) then
        Continue;
      var Name := Place.Method.ToLower;
      if Name.StartsWith('test') and not ARoutine.Name.ToLower.StartsWith('test') then
        Name := Name.Substring(4);
      { Discount, DiscountOfNothing; not of Dis }
      if not Name.StartsWith(ARoutine.Name.ToLower) then
        Continue;
      var Rest := Place.Method.Substring(Place.Method.Length - (Name.Length - ARoutine.Name.Length));
      if (Rest <> '') and CharInSet(Rest[1], ['a'..'z']) then
        Continue;
      Names := Names + [Place.TestClass + '.' + Place.Method];
      Places := Places + [IntToStr(Place.Line) + '|' + FileName];
    end;
  end;
  if Names = nil then
    Exit;
  var Index := if Length(Names) = 1 then 0 else Shell.ChooseFrom(PlainCaption(SRes(@SCmdRunGoToTest)), Names);
  Result := True;
  if Index < 0 then
    Exit;
  var Bar := Pos('|', Places[Index]);
  var Editor := Shell.OpenFile(Copy(Places[Index], Bar + 1, MaxInt));
  if Assigned(Editor) then
    GoToLine(Editor, StrToInt(Copy(Places[Index], 1, Bar - 1)));
end;

{ from a test to the routine: the class and the unit by their names }
function TIdeTests.OpenTested(const ATestClass, AMethod, ATestUnit: string): Boolean;
begin
  Result := False;
  var Plain := function(const AName: string): string
    begin
      Result := AName;
      if Result.ToLower.EndsWith('tests') then
        SetLength(Result, Length(Result) - 5)
      else if Result.ToLower.EndsWith('test') then
        SetLength(Result, Length(Result) - 4);
    end;
  var Files: TArray<string> := nil;
  for var Folder in [Shell.FFolder] + Shell.ProjectArea.GroupProjects + TestProjects do
    if Folder <> '' then
      for var FileName in Shell.SearchFiles(Plain(ATestUnit) + '.pas', Folder) do
        if not IsListed(ExpandFileName(FileName), Files) then
          Files := Files + [ExpandFileName(FileName)];
  var Method := AMethod.ToLower;
  if Method.StartsWith('test') then
    Method := Method.Substring(4);
  for var FileName in Files do
  begin
    var Editor := Shell.EditorForFile(FileName);
    var Outline := autofree ParseOutline(if Assigned(Editor) then Editor.Text else TFile.ReadAllText(FileName, TEncoding.UTF8));
    { the routine whose name the test's begins with, the longest }
    var Best: TOutlineNode := nil;
    var BestLength := 0;
    for var I := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[I];
      if Node.Kind <> okRoutine then
        Continue;
      var Dot := Node.Name.LastIndexOf('.');
      var Owner := if Dot > 0 then Node.Name.Substring(0, Dot) else '';
      if (Owner <> '') and not SameText(Owner, Plain(ATestClass)) and not SameText('T' + Owner, Plain(ATestClass)) then
        Continue;
      var Name := Node.Name.Substring(Dot + 1).ToLower;
      if Method.StartsWith(Name) and (Length(Name) >= BestLength) then
      begin
        Best := Node;
        BestLength := Length(Name);
      end;
    end;
    var Line := if Assigned(Best) then Best.Line else 0;
    if (Line = 0) and Assigned(Outline.FindType(Plain(ATestClass))) then
      Line := Outline.FindType(Plain(ATestClass)).Line;
    if Line > 0 then
    begin
      Editor := Shell.OpenFile(FileName);
      if Assigned(Editor) then
        GoToLine(Editor, Line);
      Exit(Assigned(Editor));
    end;
  end;
end;

{ the types a call of ARoutine names }
function TypesOf(const ARoutine: TTestedRoutine): TArray<string>;
begin
  Result := nil;
  for var Parameter in ARoutine.Parameters + ARoutine.MadeWith do
    if IsValidIdent(Parameter.TypeName) and not IsListed(Parameter.TypeName, Result) then
      Result := Result + [Parameter.TypeName];
  if IsValidIdent(ARoutine.ResultType) and not IsListed(ARoutine.ResultType, Result) then
    Result := Result + [ARoutine.ResultType];
end;

function TIdeTests.MakeTestFor(const ARoutine: TTestedRoutine; AWithData: Boolean): Boolean;
begin
  { its project: the first; none yet: made beside }
  var Tested := Shell.FFolder;
  var Folder := TestProjectFolder;
  if Folder = '' then
  begin
    Folder := NewTestProjectIn(ExtractFileDir(Tested), Tested);
    Shell.ProjectArea.AddProjectToGroup(Folder);
  end;
  { its unit: the one that is there, in whichever project }
  var TestUnit := ARoutine.UnitName + 'Tests';
  var FileName := '';
  for var Project in TestProjects + [Folder] do
    if FileName = '' then
      for var Found in Shell.SearchFiles(TestUnit + '.pas', Project) do
      begin
        FileName := Found;
        Folder := Project;
        Break;
      end;
  if FileName = '' then
  begin
    FileName := TPath.Combine(Folder, TestUnit + '.pas');
    TFile.WriteAllText(FileName, TestUnitText(TestUnit), TEncoding.UTF8);
    FUnitFiles.Clear;
    AddToTestProgram(Folder, TestUnit);
  end;
  var Editor := Shell.OpenFile(FileName);
  Result := Assigned(Editor);
  if not Result then
    Exit;

  { the units of what it takes and gives }
  if not SameText(ARoutine.UnitName, TestUnit) then
    Shell.AddUsesUnit(Editor, ARoutine.UnitName);
  for var TypeName in TypesOf(ARoutine) do
  begin
    var Units := Shell.CodeInsight.UnitsDeclaring(Editor, TypeName);
    if (Length(Units) = 1) and not SameText(Units[0], TestUnit) then
      Shell.AddUsesUnit(Editor, Units[0]);
  end;
  var Made := NewTestFor(Editor.Text, ARoutine, AWithData);
  for var Item in Made.Inserts do
    InsertLines(Editor, Item.Line - 1, Item.Text.Split([#10]));
  { what is to be written, chosen: the next key writes over it }
  if Made.Line > 0 then
  begin
    var From := GetPosition(Made.Column, Made.Line - 1);
    var Till := GetPosition(Made.Column + Made.Length, Made.Line - 1);
    Editor.SetTextPositionAndSelection(Till, From, Till);
    Editor.EnsureCursorPositionVisible;
  end;
  EditorChanged(Editor);
  if Editor.CanFocus then
    Editor.SetFocus;
end;

function TIdeTests.GoToTest(AEditor: TCodeEditor; AData: Integer): string;
begin
  Result := '';
  if AEditor = nil then
    Exit;
  var Test := TestAtCaret(AEditor);
  if Test <> '' then
  begin
    var Parts := Test.Split(['[', '.', ']']);
    if not OpenTested(Parts[0], if Length(Parts) > 1 then Parts[1] else '', ChangeFileExt(ExtractFileName(FileOf(AEditor)), '')) then
      Result := SRes(@STestNothingToTest);
    Exit;
  end;

  var Outline := autofree ParseOutline(AEditor.Text);
  var Routine: TTestedRoutine;
  var IsHidden: Boolean;
  if (Outline.UnitKind <> 'unit') or not TestedRoutineAt(Outline, AEditor.TextPosition.Line + 1, Routine, IsHidden) then
    Exit(SRes(@STestNothingToTest));
  if OpenTestOf(Routine) then
    Exit;
  var WithData := (AData = 2) and Routine.IsSimple;
  if (AData = 0) and Routine.IsSimple and not Vcl.Base.Forms.Application.Unattended then
  begin
    var Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SCmdRunGoToTest)), ['[Test]', '[TestData]']);
    if Chosen < 0 then
      Exit;
    WithData := Chosen = 1;
  end;
  MakeTestFor(Routine, WithData);
end;

end.
