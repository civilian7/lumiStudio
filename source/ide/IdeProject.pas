unit IdeProject;

{ projects and project groups: their files, settings and details, configurations, dependencies and the build order, languages, resources, deployment, information, and building them - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TreeView, Vcl.Bar,
  Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe, LumiDeploy, LumiUpx, LumiTarget,
  IdeTypes;
{$ENDREGION}

type
  TIdeProject = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    DependencyTree: TTreeView;
    { the build running as a job (0: none), its Compiling window (a TBuildWatch) while it is open, and whether the
      last build was cancelled }
    BuildJob: Integer;
    RunningWatch: TComponent;
    { a build runs: the Compiling window's message loop lets commands and finished work in meanwhile (CheckNotBuilding) }
    IsBuilding: Boolean;
    { LastSuccessfulBuild's record as last read: the menus ask for it often, and it can be a megabyte }
    RecordRead, RecordOutput: string;
    RecordWarnings, RecordHints: Integer;
    BuildCancelled: Boolean;
    { the units the program NamedOf (its name, time and folders) names with a file, as last read: the tree asks for them
      every other second }
    NamedOf: string;
    NamedUnits: TArray<string>;
    { the project (its folder, no '\' at its end) Shell.LastBuildOk and LastOutput tell of }
    LastBuildFolder: string;
    { lumi's report of the last build as it came: the diagnostics' fixes too (verify.run) }
    LastReport: string;
    { the project group (Delphi's .groupproj): a .lumigroup file listing project folders (relative to it); '' none }
    GroupFile: string;
    { Delphi's Project Dependencies: project TAB a project it needs, built before it (the group file's) }
    GroupDependencies: TArray<string>;
    GroupProjects: TArray<string>;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    function DependenciesOf(const AProject: string): TArray<string>;
    { the projects with what they need before them, each once (a cycle broken where it closes) }
    function BuildOrder(const AProjects: TArray<string>): TArray<string>;
    procedure ProjectDependenciesDialog;
    { the project's (AConfig '') or a build configuration's (its keys over the project's) }
    function ReadProjectDetails(const AFolder: string; const AConfig: string = ''): TProjectDetails;
    { the project's, or a build configuration's: every key written (a configuration's false overrides the project's
      true) }
    procedure WriteProjectDetails(const AFolder: string; const ADetails: TProjectDetails; const AConfig: string = '');
    { Delphi's build configurations: .lumiproj "configurations", the active one "configuration" ('' none) }
    function ProjectConfigurations(const AFolder: string): TArray<string>;
    { the same, or the two made at the first choice (EnsureConfigurations) when it has none yet }
    function ConfigurationNames(const AFolder: string): TArray<string>;
    function ActiveConfiguration(const AFolder: string): string;
    { the active one set (Debug and Release made first when the project has none) }
    procedure SetActiveConfiguration(const AFolder, AName: string);
    { the system lumi build builds the project for: "target" of the active configuration, else the project's; Windows when
      neither says one }
    function ProjectTarget(const AFolder: string): TBuildTarget;
    { the systems the project can be built for, to choose from: Windows alone for one with a screen (its main file uses the
      visual library). A target the project file has all the same is among them, so that it can be seen and left }
    function ProjectTargets(const AFolder: string): TArray<TBuildTarget>;
    { written where it is read from: the active configuration when that has a target of its own, else the project }
    procedure SetProjectTarget(const AFolder: string; ATarget: TBuildTarget);
    { Delphi's Debug and Release made from the project's own when it has no build configuration }
    procedure EnsureConfigurations(const AFolder: string);
    { Project > Build Configuration > Build All Configurations: the project built in each configuration (stops at
      the first that fails), the active one kept }
    procedure BuildAllConfigurations;
    { the Build Configuration menu, made as it opens: the project's configurations (the active one checked), then
      the manager and Build All }
    { a new project's .lumiproj: the default options with its main file }
    function NewProjectSettings(const AMain: string): string;
    { a new project's icon, as Delphi gives one: default.ico beside the IDE (bin; replaced there, it is every new
      project's), or without it the one linked into the IDE (DEFAULTAPPICON, tools\icons\make_default_app_icon.py),
      as <AName>.ico in AFolder, named in its .lumiproj ("icon") }
    procedure AddDefaultIcon(const AFolder, AName: string);
    { a new application's style sheet, app.css, as the icon: default.css beside the IDE (replaced there, it is every new
      application's), or without it the one linked into the IDE (DEFAULTAPPCSS, res\default-app.css) }
    procedure AddDefaultStyle(const AFolder: string);
    { the active project after the ones it needs (Compile, Build) }
    { ACommand build (Delphi's Compile: skipped when nothing changed) or rebuild (Build: everything again) }
    procedure BuildWithDependencies(const ACommand: string = 'build');
    function RecentProjects: TArray<string>;
    { the project's units, and the units that have a form file (Ctrl+F12, Shift+F12) }
    function ProjectUnits: TArray<string>;
    function ProjectForms: TArray<string>;
    { AFolder's project's own folders of sources, full names without a last '\': the project's, its program's and the
      "paths" below it (those outside are libraries it uses) }
    function SourceFolders(const AFolder: string): TArray<string>;
    { the files in them and the units the program names with a file ("X in 'below\X.pas'", their forms with them),
      without the ones taken out of the project. Read from the disk: what another program added is in it }
    function SourceFiles(const AFolder: string): TArray<string>;
    { where the open project's new units go, and the files added from elsewhere: its program's folder, '\' last }
    function NewFileFolder: string;
    { the units below AFolder that its project does not have: in folders that are not on its unit path. Not looked into:
      build output, hidden folders and the ones of another project; not told: what was taken out of the project }
    function MissingUnits(const AFolder: string): TArray<string>;
    { some of the missing units into the open project: their folders on its unit path, the other units of those folders
      left out ("exclude"). How many came in }
    function AddMissingUnits(const AUnits: TArray<string>): Integer;
    { the open project's units nothing of it uses: no unit that is compiled with the program names them, or the program
      alone does and has nothing of theirs in its text. ADoubtful: the ones of these that may do something by being there
      (an initialization, a form another makes by its name) }
    function UnusedUnits(out ADoubtful: TArray<string>): TArray<string>;
    { Project > Remove Unused Units: out of the project (the program's uses with them); their files stay }
    procedure UnusedUnitsDialog;
    { Project > Library Interface: what the callers of the library's exports need, in the chosen languages, in out\sdk }
    procedure LibraryInterfaceDialog;
    { Project > Add Missing Units }
    procedure MissingUnitsDialog;
    { File > Save Project As: the project's files (not its build output, lib, .git) copied into AFolder, which
      is opened then; '' or why not }
    function SaveProjectAs(const AFolder: string): string;
    { how many of the project's files AFolder has already }
    function SaveProjectAsConflicts(const AFolder: string): Integer;
    { the REST data sets declared in the project's forms (Name: TRestDataSet, its URL and fields) }
    function ProjectDataSources: TArray<TDataSource>;
    { Project > Deployment: what a built program needs beside it - its folder's files (not the compiler's
      units), the packages it imports (and theirs) and the native libraries they load, from the IDE's bin }
    { ALoaded: the modules of bin the program loads while it runs (LoadPackage: the IDE's dcl*.fpl), followed as
      its imports are }
    function DeploymentFiles(const AProgram: string; const ALoaded: TArray<string> = nil): TArray<string>;
    { Project > Languages (Delphi's resource DLLs, here System.Lang's language files): the resource strings of the
      project's units' interfaces; the languages in data\lang\<code>; adding one writes its file (each string
      with the text compiled in, for the translator) and ProjectLanguages.pas, which registers the strings
      (the main file uses it); updating adds the strings new since, keeping what is translated }
    function ProjectResourceStrings: TArray<TProjectResString>;
    function ProjectLanguageCodes: TArray<string>;
    function ProjectLanguageFile(const ACode: string): string;
    procedure UpdateProjectLanguages;
    function AddProjectLanguage(const ACode: string): Boolean;
    function RemoveProjectLanguage(const ACode: string): Boolean;
    { a new project's parent folder: the open project's, else the one the user picks ('' none) }
    function NewProjectParent: string;
    { Project > Clean (AUnitsOnly: Clear Unit Cache): the project's build output (out\, its units out\dcu\) deleted }
    procedure CleanProject(AUnitsOnly: Boolean);
    procedure CleanBuildAndLeftovers;
    { the project file's main: the program file ('' without a project) }
    function ProjectMainFile: string;
    { what an opened project shows first: the form file of the first form its program creates; without one (a console
      program, a package) the program itself; '' when there is none }
    function MainFormFile: string;
    { Project Options > Forms (Delphi's): the project's forms with a variable to create them in; the ones the main
      program creates (Application.CreateForm, in its order: the first is the main form); the program's text with
      AForms created instead (their units added to its uses when missing) }
    function ProjectForms(const AFolder: string): TArray<TProjectForm>;
    function AutoCreatedForms(const AProgramText: string): TArray<TProjectForm>;
    function WithAutoCreatedForms(const AProgramText: string; const AForms: TArray<TProjectForm>): string;
    procedure SaveGroup;
    procedure OpenGroup(const AGroupFile: string);
    { a project folder (one with a .lumiproj) into the group - a group beside it made first when there is none }
    function AddProjectToGroup(const AFolder: string): Boolean;
    { a project out of the group (its files stay) }
    function RemoveProjectFromGroup(const AFolder: string): Boolean;
    { Project > Add to Project (Shift+F11). A file below the project's folder stays where it is: one taken out before
      comes back, one in a folder that is not on the unit path puts it there (.lumiproj "paths"). A file from elsewhere
      is copied into NewFileFolder }
    function AddFilesToProject(const AFiles: TArray<string>): Integer;
    { Project > Remove from Project for a file: kept on disk, listed in the project file's "exclude" - the project
      manager, the searches and Code Insight leave it out -, a unit (its form with it) out of the program's uses }
    function CanRemoveFile(const AFileName: string): Boolean;
    { the project's own installer script: .lumiproj package.script, else installer.iss (there or not yet) }
    function OwnInstallerScript: string;
    { installer.custom.iss goes into the installer: added to the generated script, or included by the project's own }
    function UsesCustomInstallerScript: Boolean;
    function RemoveFileFromProject(const AFileName: string): Boolean;
    { the files taken out of AFolder's project, full names (.lumiproj "exclude": names relative to the folder) }
    function ExcludedFiles(const AFolder: string): TArray<string>;
    procedure WriteExcludedFiles(const AFolder: string; const AFiles: TArray<string>);
    { Project | Options: the project file's program, unit paths and unit scopes (other keys kept) }
    function ReadProjectSetting(const AFolder, AName: string): string;
    procedure WriteProjectSettings(const AFolder, AMain, APaths, AScopes: string);
    { the compiler options in .lumiproj: "defines" (';'-separated here), "optimize", "debugInfo" }
    function ReadProjectFlag(const AFolder, AName: string): Boolean;
    { Project Options > Application and Version Info: read and written in .lumiproj (other keys kept) }
    function ReadProjectApplication(const AFolder: string): TProjectApplication;
    procedure WriteProjectApplication(const AFolder: string; const AApplication: TProjectApplication);
    procedure WriteCompilerOptions(const AFolder, ADefines: string; AOptimize, ADebugInfo: Boolean);
    { the last build that succeeded, from the record lumi build leaves (dcu\uptodate.json of its configuration): its output, its
      warnings and hints - known after a restart too; False without one, or when its output is gone }
    function LastSuccessfulBuild(out AOutput: string; out AWarnings, AHints: Integer): Boolean;
    { the open project's program (library, package) on disk: the last successful build's, else what this session built;
      '' when there is none - never another project's, as Shell.LastOutput may be }
    function ProjectOutput: string;
    { Shell.LastOutput made the open project's when the last build was another project's ('' when it has none) }
    procedure TakeOwnOutput;
    { the packages and libraries a program needs to run (LumiDeploy, with the project's package.loads), and Project >
      Runtime Dependencies: those of the project's program in a list }
    function RuntimeModules(const AProgram: string): TArray<TRuntimeModule>;
    procedure RuntimeDependenciesDialog;
    { Delphi's Project | Information: the project, its source, the last build's state and what it made (its PE
      headers' sizes, the packages it imports); as name=value lines under their sections' titles (lines without
      '='), for the dialog and for tests }
    function ProjectInformation: TArray<string>;
    procedure ProjectInformationDialog;
    function ReadResources(const AFolder: string): TArray<TProjectResource>;
    procedure WriteResources(const AFolder: string; const AResources: TArray<TProjectResource>);
    { a file as a resource: its name from the file's (upper case, letters and digits), its type from the extension }
    function ResourceFor(const AFolder, AFileName: string): TProjectResource;
    procedure ResourcesDialog;
    procedure RefreshDependencies;
    { the project's sources: (file, text), an open one's text as typed }
    function ProjectSources: TArray<TSourceText>;
    { lumi build, or lumi check (Syntax Check: compiled, not linked) }
    procedure BuildProject(const ACommand: string = 'build');
    procedure BuildProjectNow(const ACommand: string);
    { raises when a build runs: another one, or another project, has to wait for its end }
    procedure CheckNotBuilding;
    { the build as a job (Vcl.Jobs, ide.build wait=false): started on the UI thread's next turn, its number now }
    function StartBuildJob(const ACommand: string = 'build'): Integer;
    { the running build stopped (its Compiling window's Cancel): False when none is running that can be }
    function CancelRunningBuild: Boolean;
    { a project is open: the folder has a .lumiproj or a program (.fpr) }
    function HasProject: Boolean;
    { lumi's JSON report: the result, the diagnostics into the error list }
    procedure ApplyBuildReport(const AReport: string);
    { a run's diagnostics (lumi's JSON) in place of the last one's: the log, the error list, the editors' marks }
    procedure ShowDiagnostics(AList: TJsonArray);
  strict private
    procedure ReadDiagnostics(AList: TJsonArray);
    procedure MarkDiagnostics;
  end;

{ a target platform as the project manager, the status bar and the messages name it }
function TargetCaption(ATarget: TBuildTarget): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, System.UITypes, System.Generics.Collections, Vcl.Base.Dialogs, Vcl.Timers, Vcl.Buttons, Vcl.Labels,
  System.Lang, Vcl.ListBox, Vcl.InputDialog, Vcl.Commands, Vcl.PageControl, Vcl.Panel, Vcl.CheckControls, Vcl.RangeControls, Vcl.Jobs, Vcl.Divider, System.Process, Insight.Outline, Insight.Lexer, Insight.Syntax, Insight.UnitGraph, IdeShell, IdeStrings,
  IdeMenus, IdeFiles, IdePackageEditor, LumiPackageText, LumiLibraryApi, LumiProjectFile, LumiProjectPackages, IdeToolPaths, Vcl.ListView, LumiInstaller, IdeBuildView, IdeStatusLine, LumiNewProject, LumiClean;
{$ENDREGION}

type
  { Delphi's Compiling window: what the compiler does, as lumi --progress tells it (lines handed over from
    the build's thread, read on a timer) }
  TBuildWatch = class(TComponent)
  public
    Shell: TIdeShell;
    Dialog: Vcl.WinForms.TWinForm;
    View: TBuildView;
    Button: TButton;
    { the project's own units (its .pas files and the program): how far the build is }
    ExpectedUnits: Integer;
    Timer: Vcl.Timers.TTimer;
    Incoming: TThreadList;
    ProcessId: Cardinal;
    Started: TDateTime;
    UnitCount, HintCount, WarningCount, ErrorCount: Integer;
    TotalLines: string;
    Finished, Cancelled, Closing: Boolean;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { a line from the build's thread }
    procedure Add(const ALine: string);
    procedure Take(const ALine: string);
    procedure Take2(const ALine: string);
    procedure Tick(Sender: TObject);
    procedure ButtonClick(Sender: TObject);
    { Esc and the window's x while it builds: Cancel; the window goes when the build has ended }
    procedure CloseQuery(Sender: TObject; var ACanClose: Boolean);
    procedure CloseOnSuccessClick(Sender: TObject);
    procedure ShowCounts;
  end;

constructor TBuildWatch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Incoming := TThreadList.Create;
  Started := Now;
end;

destructor TBuildWatch.Destroy;
begin
  Incoming.Free;
  inherited Destroy;
end;

procedure TBuildWatch.Add(const ALine: string);
begin
  { a heap string of its own (NewStr gives nil for an empty line) }
  var Item: PString;
  New(Item);
  Item^ := ALine;
  var List := Incoming.LockList;
  try
    List.Add(Item);
  finally
    Incoming.UnlockList;
  end;
end;

{ "Compiling X", "N lines compiled, ...", "file(l,c) Error: ..." }
procedure TBuildWatch.Take(const ALine: string);
begin
  { -vq: a message number first, "(3104) Compiling X" }
  var Text := ALine;
  if Text.StartsWith('(') and (Pos(') ', Text) > 0) then
    Text := Copy(Text, Pos(') ', Text) + 2, MaxInt);
  Take2(Text);
end;

procedure TBuildWatch.Take2(const ALine: string);
begin
  if ALine.StartsWith('Linking ') then
  begin
    View.Phase := bpLink;
    View.Percent := 95;
    View.StateText := Format(SRes(@SBuildLinking), [ExtractFileName(Trim(Copy(ALine, 9, MaxInt)))]);
  end
  { "Compiling resource X" is no unit }
  else if ALine.StartsWith('Compiling ') and not ALine.StartsWith('Compiling resource ') then
  begin
    Inc(UnitCount);
    var UnitName := ExtractFileName(Trim(Copy(ALine, 11, MaxInt)));
    View.Phase := bpCompile;
    { below the end: linking and the forms' check follow the last unit }
    View.Percent := Min(90, (UnitCount * 90) div System.Math.Max(1, ExpectedUnits));
    View.StateText := Format(SRes(@SBuildCurrent), [UnitName]);
    if Shell.ProjectArea.BuildJob <> 0 then
      JobProgress(Shell.ProjectArea.BuildJob, UnitCount, ExpectedUnits, UnitName);
    Shell.StatusLine.BuildProgress(UnitName, UnitCount, ExpectedUnits);
    EmitEvent('build.progress', ['unit', UnitName, 'done', UnitCount, 'total', ExpectedUnits]);
  end
  else if Pos(' lines compiled', ALine) > 0 then
    TotalLines := Trim(Copy(ALine, 1, Pos(' lines compiled', ALine) - 1))
  else if (Pos(' Error: ', ALine) > 0) or (Pos(' Fatal: ', ALine) > 0) then
    Inc(ErrorCount)
  else if Pos(' Warning: ', ALine) > 0 then
    Inc(WarningCount)
  else if (Pos(' Hint: ', ALine) > 0) or (Pos(' Note: ', ALine) > 0) then
    Inc(HintCount);
end;

procedure TBuildWatch.ShowCounts;
begin
  View.Units := UnitCount;
  View.TotalLines := if TotalLines = '' then '' else FormatFloat('#,##0', StrToIntDef(TotalLines, 0));
  View.Elapsed := FormatFloat('0.0', (Now - Started) * SecsPerDay) + 's';
  View.Hints := HintCount;
  View.Warnings := WarningCount;
  View.Errors := ErrorCount;
  View.Invalidate;
end;

procedure TBuildWatch.Tick(Sender: TObject);
begin
  var Lines: TArray<string> := nil;
  var List := Incoming.LockList;
  try
    for var Index := 0 to List.Count - 1 do
    begin
      Lines := Lines + [PString(List[Index])^];
      Dispose(PString(List[Index]));
    end;
    List.Clear;
  finally
    Incoming.UnlockList;
  end;
  for var Line in Lines do
    Take(Line);
  if not Closing then
    ShowCounts;
  if Finished and not Closing then
  begin
    Closing := True;
    Timer.Enabled := False;
    var Ok := Shell.LastBuildOk;
    { the final counts: the report's, as the error list shows them }
    if not Cancelled then
    begin
      CountDiagnostics(Shell.FDiagnostics, ErrorCount, WarningCount, HintCount);
      ShowCounts;
    end;
    View.Phase := if Cancelled then bpCancelled else if Ok then bpDone else bpFailed;
    View.StateText := if Cancelled then SRes(@SBuildCancelled) else if Ok then SRes(@SBuildDone) else
      Format(SRes(@SBuildFailedCount), [ErrorCount]);
    Dialog.Caption := if Cancelled then SRes(@SBuildCancelled) else if Ok then SRes(@SBuildDone) else SRes(@SBuildFailed);
    Button.Caption := SRes(@SDialogOk);
    if Ok and not Cancelled then
      View.Percent := 100;
    { errors close it too, as in Delphi: the error list and the first error's line say the rest, and nothing
      waits on a window (a build an agent started over MCP, the next command) }
    if Cancelled or not Ok or Shell.Options.CloseOnSuccess then
      Dialog.ModalResult := mrOk;
  end;
end;

procedure TBuildWatch.ButtonClick(Sender: TObject);
begin
  if Finished then
  begin
    Dialog.ModalResult := mrOk;
    Exit;
  end;
  { cancel: lumi and the compiler under it }
  Cancelled := True;
  if ProcessId <> 0 then
    TProcess.KillTree(ProcessId);
end;

procedure TBuildWatch.CloseQuery(Sender: TObject; var ACanClose: Boolean);
begin
  ACanClose := Finished;
  if not Finished then
    ButtonClick(nil);
end;

procedure TBuildWatch.CloseOnSuccessClick(Sender: TObject);
begin
  Shell.Options.CloseOnSuccess := TCheckBox(Sender).Checked;
  Shell.Settings.SaveOptions;
end;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeProjectShell = class helper for TIdeProject
    function Shell: TIdeShell; inline;
  end;

function TIdeProjectShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeProject.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeProject.AddFilesToProject(const AFiles: TArray<string>): Integer;
begin
  Result := 0;
  if Shell.FFolder = '' then
    Exit;

  { the folder's own files taken out before: back in (a unit's form with it) }
  var Excluded := ExcludedFiles(Shell.FFolder);
  var Kept: TArray<string> := nil;
  for var FileName in Excluded do
  begin
    var Returning := False;
    for var Source in AFiles do
      Returning := Returning or SameText(ExpandFileName(Source), FileName) or
        SameText(ChangeFileExt(ExpandFileName(Source), '.form'), FileName);
    if Returning then
      Inc(Result)
    else
      Kept := Kept + [FileName];
  end;
  if Length(Kept) <> Length(Excluded) then
    WriteExcludedFiles(Shell.FFolder, Kept);

  var Root := IncludeTrailingPathDelimiter(ExpandFileName(Shell.FFolder));
  for var Source in AFiles do
  begin
    if FileExists(Source) and SameText(Copy(ExpandFileName(Source), 1, Length(Root)), Root) then
    begin
      if IsListed(ExtractFileDir(ExpandFileName(Source)), SourceFolders(Shell.FFolder)) or
        not SameText(ExtractFileExt(Source), '.pas') then
        Continue;
      var Paths := ReadProjectSetting(Shell.FFolder, 'paths');
      var Folder := ExtractFileDir(ExtractRelativePath(Root, ExpandFileName(Source))).Replace('\', '/');
      WriteProjectSettings(Shell.FFolder, ReadProjectSetting(Shell.FFolder, 'main'),
        if Paths = '' then Folder else Paths + ';' + Folder, ReadProjectSetting(Shell.FFolder, 'unitScopes'));
      Shell.Log(SRes(@SProjectFileAdded, [Source]));
      Inc(Result);
      Continue;
    end;

    var Target := NewFileFolder + ExtractFileName(Source);
    if not FileExists(Source) or SameText(ExpandFileName(Source), ExpandFileName(Target)) then
      Continue;
    if FileExists(Target) then
    begin
      Shell.Log(SRes(@SProjectFileExists, [ExtractFileName(Source)]), okWarning);
      Continue;
    end;
    TFile.Copy(Source, Target);
    Shell.Log(SRes(@SProjectFileAdded, [Target]));
    { a unit's form comes with it }
    var SourceForm := ChangeFileExt(Source, '.form');
    if SameText(ExtractFileExt(Source), '.pas') and FileExists(SourceForm) and
      not FileExists(ChangeFileExt(Target, '.form')) then
      TFile.Copy(SourceForm, ChangeFileExt(Target, '.form'));
    Inc(Result);
  end;
  if Result > 0 then
    Shell.OpenFolder(Shell.FFolder);
end;

function TIdeProject.ExcludedFiles(const AFolder: string): TArray<string>;
begin
  Result := nil;
  if (AFolder = '') or not HasProjectFile(AFolder) then
    Exit;

  for var Name in ReadProjectSetting(AFolder, 'exclude').Split([';'], TStringSplitOptions.ExcludeEmpty) do
    Result := Result + [ExpandFileName(TPath.Combine(AFolder, Trim(Name)))];
end;

procedure TIdeProject.WriteExcludedFiles(const AFolder: string; const AFiles: TArray<string>);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    if Length(AFiles) = 0 then
    begin
      if Doc.Contains('exclude') then
        Doc.Remove('exclude');
    end
    else
    begin
      var List := Doc.A['exclude'];
      List.Clear;
      for var FileName in AFiles do
        List.Add(ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), FileName));
    end;

    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

function TIdeProject.OwnInstallerScript: string;
begin
  Result := TPath.Combine(Shell.FFolder, OwnScriptName);
  var ProjectFile := ProjectFileFor(Shell.FFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if (Doc.Types['package'] = jdtObject) and Doc.O['package'].Contains('script') and
      (Doc.O['package'].S['script'] <> '') then
      Result := ExpandFileName(TPath.Combine(Shell.FFolder, Doc.O['package'].S['script']));
  finally
    Doc.Free;
  end;
end;

function TIdeProject.UsesCustomInstallerScript: Boolean;
begin
  var Script := OwnInstallerScript;
  Result := not FileExists(Script) or
    TFile.ReadAllText(Script, TEncoding.UTF8).Contains(CustomScriptName + '"');
end;

function CreatedFormClass(const ALine: string): string; forward;

{ the nearest folder above AFileName that holds a project file; '' none }
function ProjectFolderAbove(const AFileName: string): string;
begin
  Result := ExtractFileDir(ExpandFileName(AFileName));
  while not HasProjectFile(Result) do
  begin
    var Above := ExtractFileDir(Result);
    if (Above = '') or (Above = Result) then
      Exit('');
    Result := Above;
  end;
end;

function TIdeProject.CanRemoveFile(const AFileName: string): Boolean;
begin
  Result := (AFileName <> '') and FileExists(AFileName) and (ProjectFolderAbove(AFileName) <> '') and
    not IsProjectFileName(AFileName) and not SameText(AFileName, GroupFile);
end;

{ a program's text without the statement that creates the form of AFormClass }
function WithoutCreatedForm(const AText, AFormClass: string): string;
begin
  if AFormClass = '' then
    Exit(AText);
  var Kept: TArray<string> := nil;
  for var Line in AText.Split([#10]) do
  begin
    var Stop := Pos(';', Line);
    if (Stop = 0) or not SameText(CreatedFormClass(Line), AFormClass) then
    begin
      Kept := Kept + [Line];
      Continue;
    end;
    { what else is on the line stays }
    var Rest := Copy(Line, Stop + 1, MaxInt);
    if (Trim(Rest) <> '') and not Trim(Rest).StartsWith('//') and not Trim(Rest).StartsWith('{') then
      Kept := Kept + [Copy(Line, 1, Length(Line) - Length(TrimLeft(Line))) + TrimLeft(Rest)];
  end;
  Result := string.Join(#10, Kept);
end;

function TIdeProject.RemoveFileFromProject(const AFileName: string): Boolean;
begin
  Result := False;
  var FileName := ExpandFileName(AFileName);
  var Folder := ProjectFolderAbove(FileName);
  if not CanRemoveFile(FileName) then
    Exit;

  { a unit's form goes with it }
  var Leaving: TArray<string> := [FileName];
  var FormFile := ChangeFileExt(FileName, '.form');
  if SameText(ExtractFileExt(FileName), '.pas') and FileExists(FormFile) then
    Leaving := Leaving + [FormFile];

  { read while the unit is still one of the project's }
  var FormClass := '';
  for var Form in ProjectForms(Folder) do
    if SameText(Form.UnitFile, FileName) then
      FormClass := Form.FormClass;

  var Excluded := ExcludedFiles(Folder);
  for var Leaver in Leaving do
  begin
    var Listed := False;
    for var Item in Excluded do
      Listed := Listed or SameText(Item, Leaver);
    if not Listed then
      Excluded := Excluded + [Leaver];
  end;
  WriteExcludedFiles(Folder, Excluded);

  { the unit out of the program's uses (with the form it creates) or the package's contains: in its editor when it is open
    (undone there), else on disk }
  var Main := ReadProjectSetting(Folder, 'main');
  if SameText(ExtractFileExt(FileName), '.pas') and (Main <> '') then
  begin
    Main := ExpandFileName(TPath.Combine(Folder, Main));
    var UnitName := ChangeFileExt(ExtractFileName(FileName), '');
    var Before := Shell.UnitText(Main);
    var After := Before;
    if IsPackageFileName(Main) then
      After := WithoutPackageEntry(Before, PackageContains, UnitName)
    else
    begin
      var Rewritten := Shell.WithoutUsesUnits(Before, [UnitName]);
      if Rewritten <> '' then
        After := Rewritten;
      After := WithoutCreatedForm(After, FormClass);
    end;
    if After <> Before then
      Shell.SetUnitText(Main, After, False);
  end;

  Shell.FillProjectTree;
  Result := True;
end;

procedure TIdeProject.RefreshDependencies;
begin
  DependencyTree.RootNodes.Clear;
  if Shell.FFolder = '' then
    Exit;
  { the project's units and what each uses of them; the mark: the two use each other in a circle, straight or through
    others }
  const CycleMark = '   ' + #$2194;
  var Files := Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder);
  var Outlines: TArray<TOutline> := nil;
  for var FileName in Files do
    Outlines := Outlines + [Shell.CodeInsight.Outlines.Outline(FileName, Shell.UnitText(FileName))];
  var Graph := BuildUnitGraph(Outlines, Files);
  for var Item in Graph.Units do
  begin
    var Node := TTreeNode(DependencyTree.RootNodes.Add);
    Node.Text := Item.Name + (if Item.Group >= 0 then CycleMark else '');
    Node.Hint := Item.FileName;
    for var Use in Item.Used do
    begin
      if Use.Target < 0 then
        Continue;
      var Child := Node.AddChild(Graph.Units[Use.Target].Name + (if Use.InImplementation then ' (implementation)' else '') +
        (if Use.InCycle then CycleMark else ''));
      Child.Hint := Graph.Units[Use.Target].FileName;
    end;
  end;
end;

function TIdeProject.ProjectSources: TArray<TSourceText>;
begin
  Result := nil;
  if Shell.FFolder = '' then
    Exit;
  for var FileName in Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder) do
  begin
    var Source: TSourceText;
    Source.FileName := FileName;
    Source.Text := Shell.UnitText(FileName);
    Result := Result + [Source];
  end;
end;

function TIdeProject.RecentProjects: TArray<string>;
begin
  Result := nil;
  if FileExists(Shell.RecentFile) then
    for var Line in TFile.ReadAllLines(Shell.RecentFile, TEncoding.UTF8) do
      { a project's folder, or a group file }
      if (Trim(Line) <> '') and (DirectoryExists(Trim(Line)) or FileExists(Trim(Line))) and
        (Length(Result) < Max(1, Shell.Options.RecentCount)) then
        Result := Result + [Trim(Line)];
end;

function TIdeProject.HasProject: Boolean;
begin
  Result := (Shell.FFolder <> '') and DirectoryExists(Shell.FFolder) and (FileExists(ProjectFileFor(Shell.FFolder)) or
    (Length(TDirectory.GetFiles(Shell.FFolder, '*.fpr')) > 0) or
    (Length(TDirectory.GetFiles(Shell.FFolder, '*.dpr')) > 0));
end;

procedure TIdeProject.SaveGroup;
begin
  if GroupFile = '' then
    Exit;
  var Doc := TJsonObject.Create;
  try
    var List := Doc.A['projects'];
    for var Project in GroupProjects do
      List.Add(ExtractRelativePath(ExtractFilePath(GroupFile), IncludeTrailingPathDelimiter(Project)).TrimRight(['\']));
    if Length(GroupDependencies) > 0 then
    begin
      var Needs := Doc.O['dependencies'];
      for var Pair in GroupDependencies do
        Needs.A[ExtractRelativePath(ExtractFilePath(GroupFile), IncludeTrailingPathDelimiter(Copy(Pair, 1,
          Pos(#9, Pair) - 1))).TrimRight(['\'])].Add(ExtractRelativePath(ExtractFilePath(GroupFile),
          IncludeTrailingPathDelimiter(Copy(Pair, Pos(#9, Pair) + 1, MaxInt))).TrimRight(['\']));
    end;
    WriteJsonFile(GroupFile, Doc);
  finally
    Doc.Free;
  end;
end;

procedure TIdeProject.OpenGroup(const AGroupFile: string);
begin
  CheckNotBuilding;
  var Doc := ParseJsonObject(TFile.ReadAllText(AGroupFile, TEncoding.UTF8));
  if Doc = nil then
    Exit;
  try
    if Shell.FFolder <> '' then
    begin
      Shell.Debugging.EndSession;
      Shell.Testing.ProjectLeft;
    end;
    GroupFile := AGroupFile;
    GroupProjects := nil;
    var List := Doc.A['projects'];
    for var Index := 0 to List.Count - 1 do
      GroupProjects := GroupProjects + [ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(ExtractFilePath(AGroupFile),
        List.S[Index])))];
    GroupDependencies := nil;
    if Doc.Contains('dependencies') then
    begin
      var Needs := Doc.O['dependencies'];
      for var NameIndex := 0 to Needs.Count - 1 do
      begin
        var Project := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(ExtractFilePath(AGroupFile),
          Needs.Names[NameIndex])));
        var Items := Needs.A[Needs.Names[NameIndex]];
        for var ItemIndex := 0 to Items.Count - 1 do
          GroupDependencies := GroupDependencies + [Project + #9 + ExcludeTrailingPathDelimiter(ExpandFileName(
            TPath.Combine(ExtractFilePath(AGroupFile), Items.S[ItemIndex])))];
      end;
    end;
  finally
    Doc.Free;
  end;
  { the first project active }
  if Length(GroupProjects) > 0 then
    Shell.OpenFolder(GroupProjects[0])
  else
    Shell.FillProjectTree;
end;

function TIdeProject.DependenciesOf(const AProject: string): TArray<string>;
begin
  Result := nil;
  for var Pair in GroupDependencies do
    if SameText(Copy(Pair, 1, Pos(#9, Pair) - 1), AProject) then
      Result := Result + [Copy(Pair, Pos(#9, Pair) + 1, MaxInt)];
end;

function TIdeProject.BuildOrder(const AProjects: TArray<string>): TArray<string>;
begin
  var Order: TArray<string> := nil;
  var Visiting: TArray<string> := nil;
  var Listed := function(const AList: TArray<string>; const AProject: string): Boolean
    begin
      Result := False;
      for var Item in AList do
        if SameText(Item, AProject) then
          Exit(True);
    end;
  var Visit: TProc<string>;
  Visit := procedure(AProject: string)
    begin
      if Listed(Order, AProject) or Listed(Visiting, AProject) then
        Exit;
      Visiting := Visiting + [AProject];
      for var Needed in DependenciesOf(AProject) do
        Visit(Needed);
      Order := Order + [AProject];
    end;
  for var Project in AProjects do
    Visit(Project);
  Result := Order;
end;

procedure TIdeProject.BuildWithDependencies(const ACommand: string);
begin
  CheckNotBuilding;
  Shell.SaveAll;
  var Active := Shell.FFolder;
  try
    for var Project in BuildOrder([Shell.FFolder]) do
    begin
      Shell.FFolder := Project;
      BuildProject(ACommand);
      if not Shell.LastBuildOk then
        Break;
    end;
  finally
    Shell.FFolder := Active;
  end;
end;

procedure TIdeProject.ProjectDependenciesDialog;
begin
  { the group's other projects, checked: the active one needs it }
  if (GroupFile = '') or (Shell.FFolder = '') then
    Exit;
  var Others: TArray<string> := nil;
  for var Project in GroupProjects do
    if not SameText(Project, Shell.FFolder) then
      Others := Others + [Project];
  var Needed := DependenciesOf(Shell.FFolder);
  var Dialog := Shell.ModalDialog(DialogCaption(SRes(@SCmdProjectDependencies)) + ' - ' + ExtractFileName(Shell.FFolder), dsMedium);
  try
    var Boxes := TListBox.Create(Dialog);
    Boxes.Parent := Dialog;
    Boxes.ShowCheckBoxes := True;
    for var Index := 0 to High(Others) do
    begin
      Boxes.Items.Add(ExtractFileName(Others[Index]));
      for var Item in Needed do
        if SameText(Item, Others[Index]) then
          Boxes.Items[Index].Checked := True;
    end;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Kept: TArray<string> := nil;
    for var Pair in GroupDependencies do
      if not SameText(Copy(Pair, 1, Pos(#9, Pair) - 1), Shell.FFolder) then
        Kept := Kept + [Pair];
    for var Index := 0 to High(Others) do
      if Boxes.Items[Index].Checked then
        Kept := Kept + [Shell.FFolder + #9 + Others[Index]];
    GroupDependencies := Kept;
    SaveGroup;
  finally
    Dialog.Free;
  end;
end;

function TIdeProject.AddProjectToGroup(const AFolder: string): Boolean;
begin
  Result := False;
  var Folder := ExcludeTrailingPathDelimiter(AFolder);
  if not FileExists(ProjectFileFor(Folder)) then
    Exit;
  { no group yet: one beside the open project (its parent folder, named after it) holding the open project first }
  if GroupFile = '' then
  begin
    if Shell.FFolder = '' then
      Exit;
    var Parent := ExtractFileDir(Shell.FFolder);
    { a drive's root has no name; a file that is there is another group's }
    var Name := if ExtractFileName(Parent) <> '' then ExtractFileName(Parent) else ExtractFileName(Shell.FFolder);
    GroupFile := TPath.Combine(Parent, Name + '.lumigroup');
    var Number := 2;
    while FileExists(GroupFile) do
    begin
      GroupFile := TPath.Combine(Parent, Name + IntToStr(Number) + '.lumigroup');
      Inc(Number);
    end;
    GroupProjects := [Shell.FFolder];
  end;
  for var Project in GroupProjects do
    if SameText(Project, Folder) then
      Exit;
  GroupProjects := GroupProjects + [Folder];
  SaveGroup;
  Shell.FillProjectTree;
  Result := True;
end;

function TIdeProject.RemoveProjectFromGroup(const AFolder: string): Boolean;
begin
  Result := False;
  var Kept: TArray<string> := nil;
  for var Project in GroupProjects do
    if SameText(Project, ExcludeTrailingPathDelimiter(AFolder)) then
      Result := True
    else
      Kept := Kept + [Project];
  if not Result then
    Exit;
  GroupProjects := Kept;
  { what it needed and what needed it: gone with it, else the others would go on building it }
  var KeptDependencies: TArray<string> := nil;
  for var Pair in GroupDependencies do
  begin
    var Sides := Pair.Split([#9]);
    if not SameText(Sides[0], ExcludeTrailingPathDelimiter(AFolder)) and
      not SameText(Sides[High(Sides)], ExcludeTrailingPathDelimiter(AFolder)) then
      KeptDependencies := KeptDependencies + [Pair];
  end;
  GroupDependencies := KeptDependencies;
  SaveGroup;
  { the active one gone: the first left becomes it, none left: no project open (the empty group stays) }
  if SameText(ExcludeTrailingPathDelimiter(AFolder), Shell.FFolder) and (Length(GroupProjects) > 0) then
    Shell.OpenFolder(GroupProjects[0])
  else if SameText(ExcludeTrailingPathDelimiter(AFolder), Shell.FFolder) then
    Shell.CloseProject
  else
    Shell.FillProjectTree;
end;

{ a string value as it is, an array as its items joined with ';' }
function TIdeProject.ReadProjectSetting(const AFolder, AName: string): string;
begin
  Result := '';
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if not Doc.Contains(AName) then
      Exit;
    if Doc.Types[AName] = jdtArray then
    begin
      var Items := Doc.A[AName];
      for var Index := 0 to Items.Count - 1 do
        if not (Items.Types[Index] in [jdtArray, jdtObject]) then
          Result := Result + (if Result <> '' then ';' else '') + Items.S[Index];
    end
    else
      Result := PlainText(Doc, AName);
  finally
    Doc.Free;
  end;
end;

function TIdeProject.ProjectForms(const AFolder: string): TArray<TProjectForm>;
begin
  Result := nil;
  for var FormFile in Shell.SearchFiles('*.form', AFolder) do
  begin
    var UnitFile := ChangeFileExt(FormFile, '.pas');
    if not FileExists(UnitFile) then
      Continue;
    { the class: "form Form1: TForm1 {" }
    var FormClass := '';
    for var Line in TFile.ReadAllLines(FormFile, TEncoding.UTF8) do
    begin
      var Trimmed := Trim(Line);
      if Trimmed.StartsWith('form ') and (Pos(':', Trimmed) > 0) then
      begin
        FormClass := Trim(Copy(Trimmed, Pos(':', Trimmed) + 1, MaxInt));
        if Pos(' ', FormClass) > 0 then
          FormClass := Copy(FormClass, 1, Pos(' ', FormClass) - 1);
        Break;
      end;
    end;
    if FormClass = '' then
      Continue;
    { the unit's variable of that class ("Form1Instance: TForm1;"); none (a frame): not created at the start }
    var Variable := '';
    for var Line in Shell.UnitText(UnitFile).Split([#10]) do
    begin
      var Trimmed := Trim(Line);
      var Colon := Pos(':', Trimmed);
      if (Colon > 1) and SameText(Trim(Copy(Trimmed, Colon + 1, MaxInt)), FormClass + ';') and
        IsValidIdent(Trim(Copy(Trimmed, 1, Colon - 1))) then
      begin
        Variable := Trim(Copy(Trimmed, 1, Colon - 1));
        Break;
      end;
    end;
    if Variable = '' then
      Continue;
    var Form := Default(TProjectForm);
    Form.UnitName := ChangeFileExt(ExtractFileName(UnitFile), '');
    Form.UnitFile := UnitFile;
    Form.FormClass := FormClass;
    Form.Variable := Variable;
    Result := Result + [Form];
  end;
end;

{ ALine's Application.CreateForm(TClass, Variable): the class, or '' }
function CreatedFormClass(const ALine: string): string;
begin
  Result := '';
  var Trimmed := Trim(ALine);
  if not Trimmed.StartsWith('Application.CreateForm(', True) then
    Exit;
  var Inside := Copy(Trimmed, Length('Application.CreateForm(') + 1, MaxInt);
  if Pos(',', Inside) > 1 then
    Result := Trim(Copy(Inside, 1, Pos(',', Inside) - 1));
end;

function TIdeProject.MainFormFile: string;
begin
  Result := ExpandFileName(ProjectMainFile.Replace('/', '\'));
  if not FileExists(Result) then
    Exit('');
  var Forms := SourceFiles(Shell.FFolder);
  for var Created in AutoCreatedForms(Shell.UnitText(Result)) do
    for var FormFile in Forms do
      if SameText(ExtractFileExt(FormFile), '.form') then
        for var Line in TFile.ReadAllLines(FormFile, TEncoding.UTF8) do
        begin
          { "form Form1: TForm1 {" - or "TForm1 extends TBaseForm {" }
          var Trimmed := Trim(Line);
          if not Trimmed.StartsWith('form ') or (Pos(':', Trimmed) = 0) then
            Continue;
          var FormClass := Trim(Copy(Trimmed, Pos(':', Trimmed) + 1, MaxInt)).Split([' ', '{'])[0];
          if SameText(FormClass, Created.FormClass) then
            Exit(FormFile);
          Break;
        end;
end;

function TIdeProject.AutoCreatedForms(const AProgramText: string): TArray<TProjectForm>;
begin
  Result := nil;
  for var Line in AProgramText.Split([#10]) do
    if CreatedFormClass(Line) <> '' then
    begin
      { the class and the variable (no unit: the program's uses has it already) }
      var Form := Default(TProjectForm);
      Form.FormClass := CreatedFormClass(Line);
      var Inside := Trim(Line);
      Inside := Copy(Inside, Pos(',', Inside) + 1, MaxInt);
      Form.Variable := Trim(Copy(Inside, 1, Pos(')', Inside) - 1));
      Result := Result + [Form];
    end;
end;

function TIdeProject.WithAutoCreatedForms(const AProgramText: string; const AForms: TArray<TProjectForm>): string;
begin
  var Lines := TStringList.Create;
  try
    { the program's own line ends kept }
    Lines.LineBreak := if AProgramText.Contains(#13#10) then #13#10 else #10;
    Lines.Text := AProgramText;
    { the place: the first CreateForm line (they go), else before Application.Run's line, else before "end." }
    var At := -1;
    for var Index := Lines.Count - 1 downto 0 do
      if CreatedFormClass(Lines[Index]) <> '' then
      begin
        At := Index;
        Lines.Delete(Index);
      end;
    if At < 0 then
      for var Index := Lines.Count - 1 downto 0 do
        if Lines[Index].Contains('Application.Run') then
          At := Index;
    if At < 0 then
      for var Index := Lines.Count - 1 downto 0 do
        if SameText(Trim(Lines[Index]), 'end.') then
        begin
          At := Index;
          Break;
        end;
    if At < 0 then
      At := Lines.Count;
    for var Index := High(AForms) downto 0 do
      Lines.Insert(At, '  Application.CreateForm(' + AForms[Index].FormClass + ', ' + AForms[Index].Variable + ');');
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
  { the units in the program's uses }
  var Tokens := Tokenize(Result);
  var UsesAt := 0;
  while (UsesAt < High(Tokens)) and not Tokens[UsesAt].IsWord('uses') do
    Inc(UsesAt);
  var EndAt := UsesAt;
  var Listed := ',';
  while (EndAt < High(Tokens)) and not Tokens[EndAt].IsWord(';') do
  begin
    if (EndAt > UsesAt) and (Tokens[EndAt].Kind <> tkDirective) then
      Listed := Listed + LowerCase(Tokens[EndAt].Text);
    Inc(EndAt);
  end;
  if EndAt >= High(Tokens) then
    Exit;
  Listed := Listed + ',';
  var Added := '';
  for var Form in AForms do
    if (Form.UnitName <> '') and not Listed.Contains(',' + LowerCase(Form.UnitName) + ',') and
      not Listed.Contains(',' + LowerCase(Form.UnitName) + 'in''') then
    begin
      Added := Added + ', ' + Form.UnitName;
      Listed := Listed + LowerCase(Form.UnitName) + ',';
    end;
  if Added <> '' then
    Insert(Added, Result, Tokens[EndAt].Offset + 1);
end;

function TIdeProject.ReadProjectApplication(const AFolder: string): TProjectApplication;
begin
  Result := Default(TProjectApplication);
  Result.Manifest := 'auto';
  Result.ExecutionLevel := 'asInvoker';
  Result.Version := '1.0.0.0';
  Result.Language := 1042;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Result.Title := Doc.S['title'];
    Result.Icon := Doc.S['icon'];
    Result.OutputDir := Doc.S['outputDir'];
    if Doc.S['manifest'] <> '' then
      Result.Manifest := Doc.S['manifest'];
    if Doc.S['executionLevel'] <> '' then
      Result.ExecutionLevel := Doc.S['executionLevel'];
    Result.VersionIncluded := Doc.Types['versionInfo'] = jdtObject;
    if Result.VersionIncluded then
    begin
      var Info := Doc.O['versionInfo'];
      if Info.S['version'] <> '' then
        Result.Version := Info.S['version'];
      Result.AutoIncrementBuild := (Info.Types['autoIncrement'] = jdtBool) and Info.B['autoIncrement'];
      if Info.Contains('language') then
        Result.Language := Info.I['language'];
      if Info.Types['strings'] = jdtObject then
        for var Index := 0 to Info.O['strings'].Count - 1 do
          Result.VersionStrings := Result.VersionStrings + [Info.O['strings'].Names[Index] + '=' +
            Info.O['strings'].S[Info.O['strings'].Names[Index]]];
    end;
  finally
    Doc.Free;
  end;
end;

procedure TIdeProject.WriteProjectApplication(const AFolder: string; const AApplication: TProjectApplication);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    { a text: its key, or none when it is empty or the default }
    var SetText := procedure(const AName, AValue, ADefault: string)
      begin
        if (Trim(AValue) = '') or SameText(Trim(AValue), ADefault) then
        begin
          if Doc.Contains(AName) then
            Doc.Remove(AName);
        end
        else
          Doc.S[AName] := Trim(AValue);
      end;
    SetText('title', AApplication.Title, '');
    SetText('icon', AApplication.Icon, '');
    SetText('outputDir', AApplication.OutputDir, '');
    SetText('manifest', AApplication.Manifest, 'auto');
    SetText('executionLevel', AApplication.ExecutionLevel, 'asInvoker');
    if not AApplication.VersionIncluded then
    begin
      if Doc.Contains('versionInfo') then
        Doc.Remove('versionInfo');
    end
    else
    begin
      var Info := Doc.O['versionInfo'];
      Info.S['version'] := Trim(AApplication.Version);
      if AApplication.AutoIncrementBuild then
        Info.B['autoIncrement'] := True
      else if Info.Contains('autoIncrement') then
        Info.Remove('autoIncrement');
      Info.I['language'] := AApplication.Language;
      if Info.Contains('strings') then
        Info.Remove('strings');
      for var Pair in AApplication.VersionStrings do
      begin
        var Equals := Pos('=', Pair);
        if (Equals > 1) and (Trim(Copy(Pair, Equals + 1, MaxInt)) <> '') then
          Info.O['strings'].S[Copy(Pair, 1, Equals - 1)] := Trim(Copy(Pair, Equals + 1, MaxInt));
      end;
    end;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

procedure TIdeProject.WriteProjectSettings(const AFolder, AMain, APaths, AScopes: string);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    Doc.S['main'] := Trim(AMain);
    var Names: TArray<string> := ['paths', 'unitScopes'];
    var Texts: TArray<string> := [APaths, AScopes];
    for var Index := 0 to High(Names) do
    begin
      var Items := Texts[Index].Split([';'], TStringSplitOptions.ExcludeEmpty);
      if Length(Items) = 0 then
      begin
        if Doc.Contains(Names[Index]) then
          Doc.Remove(Names[Index]);
        Continue;
      end;
      var List := Doc.A[Names[Index]];
      List.Clear;
      for var Item in Items do
        List.Add(Trim(Item));
    end;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

function TIdeProject.ReadProjectFlag(const AFolder, AName: string): Boolean;
begin
  Result := False;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Result := Doc.Contains(AName) and Doc.B[AName];
  finally
    Doc.Free;
  end;
end;

{ "debugInfo" where the project file does not say it: as lumi build has it }
function DefaultDebugInfo(const AMain: string; AStripSymbols: Boolean): Boolean;
begin
  Result := not AStripSymbols and not SameText(ExtractFileExt(AMain), '.fpk');
end;

procedure TIdeProject.WriteCompilerOptions(const AFolder, ADefines: string; AOptimize, ADebugInfo: Boolean);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    var Items := ADefines.Split([';'], TStringSplitOptions.ExcludeEmpty);
    if Length(Items) = 0 then
    begin
      if Doc.Contains('defines') then
        Doc.Remove('defines');
    end
    else
    begin
      var List := Doc.A['defines'];
      List.Clear;
      for var Item in Items do
        List.Add(Trim(Item));
    end;
    { the defaults are left out }
    if AOptimize then Doc.B['optimize'] := True else if Doc.Contains('optimize') then Doc.Remove('optimize');
    var StripSymbols := Doc.Contains('stripSymbols') and Doc.B['stripSymbols'];
    if ADebugInfo <> DefaultDebugInfo(PlainText(Doc, 'main'), StripSymbols) then
      Doc.B['debugInfo'] := ADebugInfo
    else if Doc.Contains('debugInfo') then
      Doc.Remove('debugInfo');
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

function TIdeProject.ReadResources(const AFolder: string): TArray<TProjectResource>;
begin
  Result := nil;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if not Doc.Contains('resources') then
      Exit;
    var List := Doc.A['resources'];
    for var Index := 0 to List.Count - 1 do
    begin
      var Item: TProjectResource;
      Item.FileName := List.O[Index].S['file'];
      Item.Name := List.O[Index].S['name'];
      Item.Kind := List.O[Index].S['type'];
      Result := Result + [Item];
    end;
  finally
    Doc.Free;
  end;
end;

procedure TIdeProject.WriteResources(const AFolder: string; const AResources: TArray<TProjectResource>);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    if Length(AResources) = 0 then
    begin
      if Doc.Contains('resources') then
        Doc.Remove('resources');
    end
    else
    begin
      var List := Doc.A['resources'];
      List.Clear;
      for var Item in AResources do
        List.Add(JsonObjectOf(['file', Item.FileName, 'name', Item.Name, 'type', Item.Kind]));
    end;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

function TIdeProject.ResourceFor(const AFolder, AFileName: string): TProjectResource;
begin
  Result.FileName := ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), AFileName).Replace('\', '/');
  var Name := '';
  for var Ch in UpperCase(ChangeFileExt(ExtractFileName(AFileName), '')) do
    if CharInSet(Ch, ['A'..'Z', '0'..'9', '_']) then
      Name := Name + Ch;
  { a name of digits (what is left of a Korean one's) would be a number }
  Result.Name := if (Name = '') or CharInSet(Name[1], ['0'..'9']) then 'RESOURCE' + Name else Name;
  var Extension := LowerCase(ExtractFileExt(AFileName));
  Result.Kind := if Extension = '.ico' then 'ICON' else if Extension = '.cur' then 'CURSOR' else if Extension = '.bmp' then 'BITMAP'
    else 'RCDATA';
end;

{ Delphi's Project > Resources and Images: the project's resources, added from files, taken out }
procedure TIdeProject.ResourcesDialog;
begin
  if Shell.FFolder = '' then
    Exit;
  var Items := ReadResources(Shell.FFolder);
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectResources)), dsMedium);
  try
    var Tools := NewListTools(Dialog);
    var List := NewNameList(Dialog, Dialog, SRes(@SColumnName), 140);
    List.Columns.Add(SRes(@SColumnKind), 90);
    List.Columns.Add(SRes(@SColumnFile), 440);
    var Fill := procedure
      begin
        List.Items.Clear;
        for var Item in Items do
        begin
          var Row := List.Items.Add(Item.Name);
          Row.SubItems.Add(Item.Kind);
          Row.SubItems.Add(Item.FileName);
        end;
      end;
    Fill();
    AddListTool(Tools, 'add', SRes(@SToolAdd), procedure
      begin
        var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FileDialog.InitialDir := Shell.FFolder;
          if FileDialog.Execute(Dialog.Handle) then
          begin
            var Added := ResourceFor(Shell.FFolder, FileDialog.FileName);
            { two of a type may not have one name }
            var Name := Added.Name;
            var Number := 1;
            var Taken: Boolean;
            repeat
              Taken := False;
              for var Item in Items do
                Taken := Taken or SameText(Item.Name, Added.Name) and SameText(Item.Kind, Added.Kind);
              if Taken then
              begin
                Inc(Number);
                Added.Name := Name + IntToStr(Number);
              end;
            until not Taken;
            Items := Items + [Added];
            Fill();
          end;
        finally
          FileDialog.Free;
        end;
      end);
    AddListTool(Tools, 'trash', SRes(@SToolRemove), procedure
      begin
        var At := List.SelectedIndex;
        if (At >= 0) and (At <= High(Items)) then
        begin
          Delete(Items, At, 1);
          List.DeleteAndSelectNext;
        end;
      end);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal = mrOk then
      WriteResources(Shell.FFolder, Items);
  finally
    Dialog.Free;
  end;
end;

function TIdeProject.NewProjectSettings(const AMain: string): string;
begin
  var Defaults := ProjectFileFor(Shell.DefaultProjectFolder);
  Result := NewProjectSettingsText(AMain, if FileExists(Defaults) then TFile.ReadAllText(Defaults, TEncoding.UTF8) else '');
end;

procedure TIdeProject.AddDefaultIcon(const AFolder, AName: string);
begin
  var IconFile := AName + '.ico';
  var Chosen := ExtractFilePath(ParamStr(0)) + 'default.ico';
  { a file of that name is the project's own (a template's): kept }
  var Kept := FileExists(TPath.Combine(AFolder, IconFile));
  if not Kept and FileExists(Chosen) then
    TFile.Copy(Chosen, TPath.Combine(AFolder, IconFile), False)
  else if not Kept then
  begin
    if FindResource(MainInstance, 'DEFAULTAPPICON', RT_RCDATA) = 0 then
      Exit;

    var Resource := autofree TResourceStream.Create(MainInstance, 'DEFAULTAPPICON', RT_RCDATA);
    Resource.SaveToFile(TPath.Combine(AFolder, IconFile));
  end;

  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Doc.S['icon'] := IconFile;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

procedure TIdeProject.AddDefaultStyle(const AFolder: string);
begin
  var Target := TPath.Combine(AFolder, 'app.css');
  var Chosen := ExtractFilePath(ParamStr(0)) + 'default.css';
  if FileExists(Chosen) then
    TFile.Copy(Chosen, Target, True)
  else
  begin
    if FindResource(MainInstance, 'DEFAULTAPPCSS', RT_RCDATA) = 0 then
      Exit;

    var Resource := autofree TResourceStream.Create(MainInstance, 'DEFAULTAPPCSS', RT_RCDATA);
    Resource.SaveToFile(Target);
  end;
end;

function TIdeProject.ReadProjectDetails(const AFolder: string; const AConfig: string): TProjectDetails;
begin
  Result := Default(TProjectDetails);
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Root := ParseJsonObject(ReadProjectText(ProjectFile));
  if Root = nil then
    Exit;
  try
    { a configuration's keys over the project's: the lookups go to it first }
    var Config: TJsonObject := nil;
    if (AConfig <> '') and (Root.Types['configurations'] = jdtObject) and Root.O['configurations'].Contains(AConfig) then
      Config := Root.O['configurations'].O[AConfig];
    var Has := function(const AName: string): Boolean
      begin
        Result := (Assigned(Config) and Config.Contains(AName)) or Root.Contains(AName);
      end;
    var Doc := function(const AName: string): TJsonObject
      begin
        Result := if Assigned(Config) and Config.Contains(AName) then Config else Root;
      end;
    var Flag := function(const AName: string): Boolean
      begin
        Result := Has(AName) and Doc(AName).B[AName];
      end;
    { the defines: the project's, or only the configuration's own (they are added to the project's) }
    var DefinesFrom: TJsonObject := if AConfig = '' then Root else Config;
    if Assigned(DefinesFrom) and DefinesFrom.Contains('defines') then
    begin
      var Items := DefinesFrom.A['defines'];
      for var Index := 0 to Items.Count - 1 do
        Result.Defines := Result.Defines + (if Index > 0 then ';' else '') + Items.S[Index];
    end;
    Result.DebugInfo := if Has('debugInfo') then Flag('debugInfo') else
      DefaultDebugInfo(PlainText(Root, 'main'), Flag('stripSymbols'));
    Result.Optimization := if Has('optimization') then EnsureRange(Doc('optimization').I['optimization'], 0, 4)
      else if Flag('optimize') then 2 else 0;
    Result.RangeChecks := Flag('rangeChecks');
    Result.OverflowChecks := Flag('overflowChecks');
    Result.IOChecks := Flag('ioChecks');
    Result.StackChecks := Flag('stackChecks');
    Result.Assertions := Flag('assertions');
    Result.HideHints := Flag('hideHints');
    Result.HideWarnings := Flag('hideWarnings');
    if Has('disabledMessages') then
    begin
      var Items := Doc('disabledMessages').A['disabledMessages'];
      for var Index := 0 to Items.Count - 1 do
        Result.DisabledMessages := Result.DisabledMessages + (if Index > 0 then ';' else '') + Items.S[Index];
    end;
    if Has('warningsAsErrors') then
    begin
      var Items := Doc('warningsAsErrors').A['warningsAsErrors'];
      for var Index := 0 to Items.Count - 1 do
        Result.WarningsAsErrors := Result.WarningsAsErrors + (if Index > 0 then ';' else '') + Items.S[Index];
    end;
    Result.ConstantsReadOnly := Flag('constantsReadOnly');
    if Has('imageBase') then
      Result.ImageBase := Doc('imageBase').S['imageBase'];
    if Has('appType') then
      Result.AppType := LowerCase(Doc('appType').S['appType']);
    Result.MapFile := Flag('mapFile');
    Result.StripSymbols := Flag('stripSymbols');
    Result.DebugFile := Flag('debugFile');
    if Has('compressProgram') then
      Result.Compression := LowerCase(Trim(Doc('compressProgram').S['compressProgram']));
    Result.NoRtti := Flag('publishedRttiOnly');
    Result.ReportExceptions := Flag('reportExceptions');
    Result.RuntimePackages := Flag('runtimePackages');
    Result.StackSize := if Has('stackSize') then Max(0, Doc('stackSize').I['stackSize']) else 0;
    var Commands := function(const AName: string): string
      begin
        Result := '';
        if not Has(AName) or (Doc(AName).Types[AName] <> jdtArray) then
          Exit;
        var Items := Doc(AName).A[AName];
        for var Index := 0 to Items.Count - 1 do
          Result := Result + (if Index > 0 then #10 else '') + Items.S[Index];
      end;
    Result.PreBuild := Commands('preBuild');
    Result.PostBuild := Commands('postBuild');
    Result.PreBuildOff := Flag('preBuildDisabled');
    Result.PostBuildOff := Flag('postBuildDisabled');
  finally
    Root.Free;
  end;
end;

function TIdeProject.ProjectConfigurations(const AFolder: string): TArray<string>;
begin
  Result := nil;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Root := ParseJsonObject(ReadProjectText(ProjectFile));
  if Root = nil then
    Exit;
  try
    if Root.Types['configurations'] = jdtObject then
      for var Index := 0 to Root.O['configurations'].Count - 1 do
        Result := Result + [Root.O['configurations'].Names[Index]];
  finally
    Root.Free;
  end;
end;

function TIdeProject.ConfigurationNames(const AFolder: string): TArray<string>;
begin
  Result := ProjectConfigurations(AFolder);
  if Length(Result) = 0 then
    Result := ['Debug', 'Release'];
end;

function TIdeProject.ActiveConfiguration(const AFolder: string): string;
begin
  Result := ReadProjectSetting(AFolder, 'configuration');
end;

procedure TIdeProject.SetActiveConfiguration(const AFolder, AName: string);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  EnsureConfigurations(AFolder);
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Doc.S['configuration'] := AName;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
  Shell.Log(SRes(@SLogConfiguration, [AName]));
end;

function TargetCaption(ATarget: TBuildTarget): string;
begin
  Result := if ATarget = btLinux64 then SRes(@SProjectPlatformLinux64) else SRes(@SProjectPlatformWin64);
end;

{ the part of a project file its target is in: the active configuration when it says one, else the project }
function TargetHolder(ARoot: TJsonObject): TJsonObject;
begin
  Result := ARoot;
  var Active := PlainText(ARoot, 'configuration');
  if (Active = '') or (ARoot.Types['configurations'] <> jdtObject) then
    Exit;
  var All := ARoot.O['configurations'];
  if (All.Types[Active] = jdtObject) and All.O[Active].Contains(TargetKey) then
    Result := All.O[Active];
end;

function TIdeProject.ProjectTarget(const AFolder: string): TBuildTarget;
begin
  Result := btWin64;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Root := ParseJsonObject(ReadProjectText(ProjectFile));
  if Root = nil then
    Exit;
  try
    TryTarget(PlainText(TargetHolder(Root), TargetKey), Result);
  finally
    Root.Free;
  end;
end;

{ whether a program, library or package needs the visual library, which is for Windows: a unit Vcl.* (or Forms, Controls
  ... by its short name) in uses or contains, a package vcl... or appshell in requires - as a build for Linux reads the text }
function NeedsScreen(const AText: string): Boolean;
const
  ShortNames = '|forms|controls|dialogs|stdctrls|extctrls|comctrls|';
begin
  Result := False;
  var WasForLinux := Insight.Syntax.IsForLinux;
  Insight.Syntax.IsForLinux := True;
  var Tokens: TArray<TToken>;
  try
    Tokens := ActiveBranches(Tokenize(AText));
  finally
    Insight.Syntax.IsForLinux := WasForLinux;
  end;
  var InUnits := False;
  var InPackages := False;
  for var I := 0 to High(Tokens) do
  begin
    var Token := Tokens[I];
    if Token.IsWord('begin') then
      Exit;
    if Token.IsWord(';') then
    begin
      InUnits := False;
      InPackages := False;
    end
    else if Token.IsWord('uses') or Token.IsWord('contains') then
      InUnits := True
    else if Token.IsWord('requires') then
      InPackages := True
    else if (Token.Kind = tkIdentifier) and (I > 0) and not Tokens[I - 1].IsWord('.') then
    begin
      var IsDotted := (I < High(Tokens)) and Tokens[I + 1].IsWord('.');
      if InUnits and (if IsDotted then Token.IsWord('vcl') else ShortNames.Contains('|' + Token.Lower + '|')) then
        Exit(True);
      if InPackages and (Token.Lower.StartsWith('vcl') or Token.IsWord('appshell')) then
        Exit(True);
    end;
  end;
end;

function TIdeProject.ProjectTargets(const AFolder: string): TArray<TBuildTarget>;
begin
  var HasScreen := False;
  var Main := ReadProjectSetting(AFolder, 'main');
  if Main <> '' then
  begin
    Main := TPath.Combine(AFolder, Main);
    try
      HasScreen := FileExists(Main) and NeedsScreen(TFile.ReadAllText(Main));
    except
      { a file another program holds: every target stays }
      on EInOutError do
        HasScreen := False;
      on EStreamError do
        HasScreen := False;
    end;
  end;
  Result := nil;
  var Chosen := ProjectTarget(AFolder);
  for var Target := Low(TBuildTarget) to High(TBuildTarget) do
    if (Target = btWin64) or (Target = Chosen) or not HasScreen then
      Result := Result + [Target];
end;

procedure TIdeProject.SetProjectTarget(const AFolder: string; ATarget: TBuildTarget);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Root := ParseJsonObject(ReadProjectText(ProjectFile));
  if Root = nil then
    Exit;
  try
    var Holder := TargetHolder(Root);
    { Windows is what a project without the key is for }
    if (ATarget = btWin64) and (Holder = Root) then
    begin
      if Root.Contains(TargetKey) then
        Root.Remove(TargetKey);
    end
    else
      Holder.S[TargetKey] := TargetNames[ATarget];
    WriteJsonFile(ProjectFile, Root);
  finally
    Root.Free;
  end;
  Shell.Log(SRes(@SLogTarget, [TargetCaption(ATarget)]));
end;

procedure TIdeProject.EnsureConfigurations(const AFolder: string);
begin
  if not FileExists(ProjectFileFor(AFolder)) then
    Exit;
  { Delphi's two, made from the project's own: Debug (no optimization, debug information, assertions, DEBUG) and
    Release (optimized, RELEASE) }
  if Length(ProjectConfigurations(AFolder)) = 0 then
  begin
    var Base := ReadProjectDetails(AFolder);
    var Debug := Base;
    Debug.Defines := 'DEBUG';
    Debug.Optimization := 0;
    Debug.DebugInfo := True;
    Debug.Assertions := True;
    WriteProjectDetails(AFolder, Debug, 'Debug');
    var Release := Base;
    Release.Defines := 'RELEASE';
    Release.Optimization := 2;
    Release.DebugInfo := False;
    Release.Assertions := False;
    WriteProjectDetails(AFolder, Release, 'Release');
  end;
end;

procedure TIdeProject.BuildAllConfigurations;
begin
  if Shell.FFolder = '' then
    Exit;
  CheckNotBuilding;
  var Folder := Shell.FFolder;
  EnsureConfigurations(Folder);
  var Active := ActiveConfiguration(Folder);
  var Names := ProjectConfigurations(Folder);
  var Succeeded := 0;
  Shell.SaveAll;
  try
    for var Name in Names do
    begin
      SetActiveConfiguration(Folder, Name);
      BuildProject('build');
      { the first that fails stops it: its errors stay in the list }
      if BuildCancelled or not Shell.LastBuildOk then
        Break;
      Inc(Succeeded);
    end;
  finally
    SetActiveConfiguration(Folder, Active);
  end;
  Shell.Log(SRes(@SLogConfigsBuilt, [Length(Names), Succeeded]));
end;

procedure TIdeProject.WriteProjectDetails(const AFolder: string; const ADetails: TProjectDetails; const AConfig: string);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  { Delphi's inheritance: a build configuration keeps only what differs from the project's own values (Base, "all
    configurations"); the rest it takes from them, so a change there reaches every configuration that does not set
    the value itself. Before: a configuration had every key, and a change to the project's own did nothing to a
    build in Debug or Release (2026-12-08). The project's values written: first each configuration's keys that equal
    the values now (they were inherited) are taken out, so they follow the new ones }
  if AConfig = '' then
    for var Name in ProjectConfigurations(AFolder) do
      WriteProjectDetails(AFolder, ReadProjectDetails(AFolder, Name), Name);
  var Base := Default(TProjectDetails);
  if AConfig <> '' then
    Base := ReadProjectDetails(AFolder, '');
  var Root := ReadJsonFile(ProjectFile);
  try
    var Doc := if AConfig = '' then Root else Root.O['configurations'].O[AConfig];
    var Explicit := AConfig <> '';
    { the project's: false and 0 are the defaults, left out; a configuration's: a key only where it differs from the
      project's value (ASame: it does not - inherited, left out; its false or 0 is meant when it does) }
    var SetFlag := procedure(const AName: string; AValue, ASame: Boolean)
      begin
        if (Explicit and not ASame) or (not Explicit and AValue) then
          Doc.B[AName] := AValue
        else if Doc.Contains(AName) then
          Doc.Remove(AName);
      end;
    var SetNumber := procedure(const AName: string; AValue: Integer; ASame: Boolean)
      begin
        if (Explicit and not ASame) or (not Explicit and (AValue > 0)) then
          Doc.I[AName] := AValue
        else if Doc.Contains(AName) then
          Doc.Remove(AName);
      end;
    var SetText := procedure(const AName, AValue: string; ASame: Boolean)
      begin
        if (Explicit and not ASame) or (not Explicit and (Trim(AValue) <> '')) then
          Doc.S[AName] := Trim(AValue)
        else if Doc.Contains(AName) then
          Doc.Remove(AName);
      end;
    var SetItems := procedure(const AName: string; const AItems: TArray<string>; ASame: Boolean)
      begin
        if (Explicit and ASame) or (not Explicit and (Length(AItems) = 0)) then
        begin
          if Doc.Contains(AName) then
            Doc.Remove(AName);
          Exit;
        end;
        var List := Doc.A[AName];
        List.Clear;
        for var Item in AItems do
          if Trim(Item) <> '' then
            List.Add(Trim(Item));
      end;
    var ListOf := function(const AText: string): TArray<string>
      begin
        Result := AText.Split([';', ',', ' '], TStringSplitOptions.ExcludeEmpty);
      end;
    { the defines: a configuration's are its own, added to the project's (Delphi's) - none: no key }
    SetItems('defines', ListOf(ADetails.Defines), Explicit and (Trim(ADetails.Defines) = ''));
    { on unless the file says otherwise: the project's false is written, a configuration's differing value too }
    var DebugInfoIsKnown := if Explicit then ADetails.DebugInfo = Base.DebugInfo else
      ADetails.DebugInfo = DefaultDebugInfo(PlainText(Root, 'main'), ADetails.StripSymbols);
    if not DebugInfoIsKnown then
      Doc.B['debugInfo'] := ADetails.DebugInfo
    else if Doc.Contains('debugInfo') then
      Doc.Remove('debugInfo');
    SetNumber('optimization', ADetails.Optimization, ADetails.Optimization = Base.Optimization);
    { the old switch (-O2) follows: lumi build reads "optimization" first }
    SetFlag('optimize', ADetails.Optimization > 0, ADetails.Optimization = Base.Optimization);
    SetFlag('rangeChecks', ADetails.RangeChecks, ADetails.RangeChecks = Base.RangeChecks);
    SetFlag('overflowChecks', ADetails.OverflowChecks, ADetails.OverflowChecks = Base.OverflowChecks);
    SetFlag('ioChecks', ADetails.IOChecks, ADetails.IOChecks = Base.IOChecks);
    SetFlag('stackChecks', ADetails.StackChecks, ADetails.StackChecks = Base.StackChecks);
    SetFlag('assertions', ADetails.Assertions, ADetails.Assertions = Base.Assertions);
    SetFlag('hideHints', ADetails.HideHints, ADetails.HideHints = Base.HideHints);
    SetFlag('hideWarnings', ADetails.HideWarnings, ADetails.HideWarnings = Base.HideWarnings);
    SetItems('disabledMessages', ListOf(ADetails.DisabledMessages),
      SameText(string.Join(';', ListOf(ADetails.DisabledMessages)), string.Join(';', ListOf(Base.DisabledMessages))));
    SetItems('warningsAsErrors', ListOf(ADetails.WarningsAsErrors),
      SameText(string.Join(';', ListOf(ADetails.WarningsAsErrors)), string.Join(';', ListOf(Base.WarningsAsErrors))));
    SetFlag('constantsReadOnly', ADetails.ConstantsReadOnly, ADetails.ConstantsReadOnly = Base.ConstantsReadOnly);
    SetText('imageBase', ADetails.ImageBase, SameText(Trim(ADetails.ImageBase), Trim(Base.ImageBase)));
    SetText('appType', ADetails.AppType, SameText(ADetails.AppType, Base.AppType));
    SetFlag('mapFile', ADetails.MapFile, ADetails.MapFile = Base.MapFile);
    SetFlag('stripSymbols', ADetails.StripSymbols, ADetails.StripSymbols = Base.StripSymbols);
    SetFlag('debugFile', ADetails.DebugFile, ADetails.DebugFile = Base.DebugFile);
    SetText('compressProgram', ADetails.Compression, SameText(ADetails.Compression, Base.Compression));
    SetFlag('publishedRttiOnly', ADetails.NoRtti, ADetails.NoRtti = Base.NoRtti);
    SetFlag('reportExceptions', ADetails.ReportExceptions, ADetails.ReportExceptions = Base.ReportExceptions);
    SetFlag('runtimePackages', ADetails.RuntimePackages, ADetails.RuntimePackages = Base.RuntimePackages);
    SetNumber('stackSize', ADetails.StackSize, ADetails.StackSize = Base.StackSize);
    { the build events: a command a line (a command has spaces: not a list's split) }
    var CommandsOf := function(const AText: string): TArray<string>
      begin
        Result := AText.Replace(#13, '').Split([#10], TStringSplitOptions.ExcludeEmpty);
      end;
    SetItems('preBuild', CommandsOf(ADetails.PreBuild), ADetails.PreBuild.Replace(#13, '') = Base.PreBuild.Replace(#13, ''));
    SetItems('postBuild', CommandsOf(ADetails.PostBuild), ADetails.PostBuild.Replace(#13, '') = Base.PostBuild.Replace(#13, ''));
    SetFlag('preBuildDisabled', ADetails.PreBuildOff, ADetails.PreBuildOff = Base.PreBuildOff);
    SetFlag('postBuildDisabled', ADetails.PostBuildOff, ADetails.PostBuildOff = Base.PostBuildOff);
    WriteJsonFile(ProjectFile, Root);
  finally
    Root.Free;
  end;
end;

function TIdeProject.LastSuccessfulBuild(out AOutput: string; out AWarnings, AHints: Integer): Boolean;
begin
  Result := False;
  AOutput := '';
  AWarnings := 0;
  AHints := 0;
  { a debug build keeps its units, and its record, apart: the later of the two. Each target has its own folder }
  var RecordFile := '';
  var Below := 'out\' + BuildFolderOf(ActiveConfiguration(Shell.FFolder)) +
    (if ProjectTarget(Shell.FFolder) = btLinux64 then TargetNames[btLinux64] + '\' else '');
  for var Units in ['dcu', 'dcu-debug'] do
  begin
    var FileName := TPath.Combine(Shell.FFolder, Below + Units + '\uptodate.json');
    if FileExists(FileName) and
      ((RecordFile = '') or (TFile.GetLastWriteTime(FileName) > TFile.GetLastWriteTime(RecordFile))) then
      RecordFile := FileName;
  end;
  if RecordFile = '' then
    Exit;
  var Stamp := RecordFile + '|' + DateTimeToStr(TFile.GetLastWriteTime(RecordFile)) + '|' + IntToStr(TFile.GetSize(RecordFile));
  if Stamp = RecordRead then
  begin
    AOutput := RecordOutput;
    AWarnings := RecordWarnings;
    AHints := RecordHints;
    Exit(FileExists(AOutput));
  end;

  { lumi may be writing it now (a build here or on the command line): no record until it is done, and lumi is not
    kept from it }
  var Text := '';
  try
    var Source := TFileStream.Create(RecordFile, fmOpenRead or fmShareDenyNone);
    try
      var Bytes: TBytes := nil;
      SetLength(Bytes, Source.Size);
      if Length(Bytes) > 0 then
        Source.ReadBuffer(Bytes[0], Length(Bytes));
      Text := TEncoding.UTF8.GetString(Bytes);
    finally
      Source.Free;
    end;
  except
    on EStreamError do
      Exit;
  end;
  var Doc := ParseJsonObject(Text);
  if Doc = nil then
    Exit;
  try
    { "output": the file, then '|' and its stamp }
    AOutput := Doc.S['output'].Split(['|'])[0];
    var List := Doc.A['diagnostics'];
    for var I := 0 to List.Count - 1 do
      if SameText(List.O[I].S['severity'], 'warning') then
        Inc(AWarnings)
      else if SameText(List.O[I].S['severity'], 'hint') or SameText(List.O[I].S['severity'], 'note') then
        Inc(AHints);
  finally
    Doc.Free;
  end;
  if AOutput <> '' then
  begin
    RecordRead := Stamp;
    RecordOutput := AOutput;
    RecordWarnings := AWarnings;
    RecordHints := AHints;
  end;
  Result := (AOutput <> '') and FileExists(AOutput);
end;

function TIdeProject.ProjectOutput: string;
begin
  var Warnings, Hints: Integer;
  if LastSuccessfulBuild(Result, Warnings, Hints) then
    Exit;
  { a syntax check takes the record away, not the program }
  Result := if SameText(LastBuildFolder, ExcludeTrailingPathDelimiter(Shell.FFolder)) and FileExists(Shell.LastOutput) then
    Shell.LastOutput else '';
end;

procedure TIdeProject.TakeOwnOutput;
begin
  var Folder := ExcludeTrailingPathDelimiter(Shell.FFolder);
  if SameText(LastBuildFolder, Folder) then
    Exit;
  Shell.LastOutput := ProjectOutput;
  Shell.LastBuildOk := Shell.LastOutput <> '';
  LastBuildFolder := Folder;
end;

function TIdeProject.ProjectInformation: TArray<string>;
begin
  Result := nil;
  var Lines: TArray<string> := nil;
  var Add := procedure(const AName, AValue: string)
    begin
      Lines := Lines + [AName + '=' + AValue];
    end;
  var Bytes := function(ASize: Int64): string
    begin
      Result := FormatFloat('#,##0', ASize) + ' bytes';
      if ASize >= 1024 * 1024 then
        Result := FormatFloat('0.0', ASize / (1024 * 1024)) + ' MB (' + Result + ')'
      else if ASize >= 1024 then
        Result := FormatFloat('0.0', ASize / 1024) + ' KB (' + Result + ')';
    end;
  var Folder := ExcludeTrailingPathDelimiter(Shell.FFolder);

  Lines := Lines + [SRes(@SInfoSectionProject)];
  Add(SRes(@SInfoFolder), Folder);
  var MainFile := ProjectMainFile;
  var MainText := LowerCase(if MainFile = '' then '' else Shell.UnitText(MainFile));
  var AppType := ReadProjectDetails(Shell.FFolder, ActiveConfiguration(Shell.FFolder)).AppType;
  var Kind := if (AppType = 'console') or ((AppType = '') and MainText.Replace(' ', '').Contains('{$apptypeconsole}')) then
    SRes(@SInfoKindConsole) else SRes(@SInfoKindGui);
  for var Line in MainText.Split([#10]) do
    if Trim(Line).StartsWith('library ') then
    begin
      Kind := SRes(@SInfoKindLibrary);
      Break;
    end
    else if Trim(Line).StartsWith('package ') then
    begin
      Kind := SRes(@SInfoKindPackage);
      Break;
    end;
  Add(SRes(@SInfoKind), Kind);
  var Application_ := ReadProjectApplication(Shell.FFolder);
  if Application_.VersionIncluded and (Application_.Version <> '') then
    Add(SRes(@SInfoVersion), Application_.Version);
  { none chosen yet: Debug, as the project tree shows it }
  var Configuration := ActiveConfiguration(Shell.FFolder);
  Add(SRes(@SInfoConfiguration), if Configuration = '' then 'Debug' else Configuration);
  Add(SRes(@SProjectPlatformsNode), TargetCaption(ProjectTarget(Shell.FFolder)));

  Lines := Lines + [SRes(@SInfoSectionSource)];
  var Units := Shell.SearchFiles('*.pas;*.fpr;*.dpr;*.fpk', Shell.FFolder);
  var Forms := Shell.SearchFiles('*.form', Shell.FFolder);
  var LineCount := 0;
  for var FileName in Units do
  begin
    var Text := Shell.UnitText(FileName);
    { a last line's end is not one line more }
    if Text <> '' then
      Inc(LineCount, Length(Text.Split([#10])) - (if Text.EndsWith(#10) then 1 else 0));
  end;
  Add(SRes(@SInfoUnits), IntToStr(Length(Units)));
  Add(SRes(@SInfoForms), IntToStr(Length(Forms)));
  Add(SRes(@SInfoLines), FormatFloat('#,##0', LineCount));

  Lines := Lines + [SRes(@SInfoSectionProgram)];
  var Output := '';
  var Warnings := 0;
  var Hints := 0;
  var Recorded := LastSuccessfulBuild(Output, Warnings, Hints);
  if not Recorded then
    Output := ProjectOutput;
  { this session's own build of this project: it knows of a failure }
  var OwnBuild := SameText(LastBuildFolder, Folder);
  var State := SRes(@SInfoNotBuilt);
  if OwnBuild and not Shell.LastBuildOk then
    State := SRes(@SInfoFailed)
  else if Output <> '' then
  begin
    State := SRes(@SInfoSucceeded);
    var Built := TFile.GetLastWriteTime(Output);
    for var FileName in Units + Forms do
      if TFile.GetLastWriteTime(FileName) > Built then
        State := SRes(@SInfoOutdated);
  end;
  Add(SRes(@SInfoState), State);
  if Output <> '' then
  begin
    if Recorded then
      Add(SRes(@SInfoMessages), Format('%d / %d', [Warnings, Hints]));
    Add(SRes(@SInfoBuiltAt), FormatDateTime('yyyy-mm-dd hh:nn:ss', TFile.GetLastWriteTime(Output)));
    Add(SRes(@SInfoOutput), if Output.StartsWith(Folder + '\', True) then Copy(Output, Length(Folder) + 2, MaxInt) else Output);
    Add(SRes(@SInfoFileSize), Bytes(TFile.GetSize(Output)));
    var Sizes: TPeSizes;
    { of a packed program ("compressProgram") what it is unpacked }
    var IsCopy := False;
    var Readable := ReadableProgram(Output, ExtractFilePath(LumiExePath), IsCopy);
    try
      if ReadPeSizes(Readable, Sizes) then
      begin
        Add(SRes(@SInfoCodeSize), Bytes(Sizes.Code));
        Add(SRes(@SInfoDataSize), Bytes(Sizes.Data));
        if Sizes.Debug > 0 then
          Add(SRes(@SInfoDebugSize), Bytes(Sizes.Debug));
        { a library runs on its program's stack }
        if SameText(ExtractFileExt(Output), '.exe') then
          Add(SRes(@SInfoStackSize), Bytes(Sizes.Stack));
        var Packages: TArray<string> := nil;
        for var Import in ReadImports(Readable) do
          if SameText(ExtractFileExt(Import.Module), '.fpl') and not IsListed(Import.Module, Packages) then
            Packages := Packages + [Import.Module];
        Add(SRes(@SInfoPackages), if Packages = nil then SRes(@SInfoNoPackages) else string.Join(', ', Packages));
      end;
    finally
      if IsCopy then
        System.SysUtils.DeleteFile(Readable);
    end;
  end;
  Result := Lines;
end;

procedure TIdeProject.ProjectInformationDialog;
const
  NameWidth = 130;
  RowStep = 24;
begin
  if Shell.FFolder = '' then
    Exit;
  var Lines := ProjectInformation;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectInformation)) + ' - ' + ProjectNameOf(Shell.FFolder), dsMedium);
  try
    { the page area, as the Options dialog's }
    var Body := TPanel.Create(Dialog);
    Body.Parent := Dialog;
    Body.Align := alClient;
    var Wide := Dialog.ClientWidth - 32;
    var Top := 12;
    for var Line in Lines do
    begin
      var At := Pos('=', Line);
      { a line without a value: a section's title }
      if At = 0 then
      begin
        if Top > 12 then
          Inc(Top, 8);
        var Section := TDivider.Create(Dialog);
        Section.Parent := Body;
        Section.Caption := Line;
        Section.CaptionAlign := dcaLeft;
        Section.Font.Size := 12;
        Section.SetBounds(8, Top, Wide + 8, 28);
        Inc(Top, 32);
        Continue;
      end;
      var Name := TLabel.Create(Dialog);
      Name.Parent := Body;
      Name.Caption := Copy(Line, 1, At - 1);
      Name.SetBounds(16, Top, NameWidth, 20);
      { a long value (the packages) in lines of its own, cut between its items }
      var Rest := Copy(Line, At + 1, MaxInt);
      repeat
        var Part := Rest;
        var Cut := 0;
        if Length(Rest) > 56 then
          Cut := Copy(Rest, 1, 56).LastIndexOf(', ') + 1;
        if Cut > 0 then
          Part := Copy(Rest, 1, Cut);
        Rest := if Cut > 0 then Trim(Copy(Rest, Cut + 1, MaxInt)) else '';
        var Value := TLabel.Create(Dialog);
        Value.Parent := Body;
        Value.Caption := Part;
        Value.SetBounds(16 + NameWidth, Top, Wide - NameWidth, 20);
        Inc(Top, if Rest <> '' then 20 else RowStep);
      until Rest = '';
    end;
    var Bar := Shell.DialogBar(Dialog);
    var CloseButton := TButton.Create(Dialog);
    CloseButton.Parent := Bar;
    CloseButton.Caption := SRes(@SDialogClose);
    CloseButton.ModalResult := mrOk;
    CloseButton.Default := True;
    CloseButton.Cancel := True;
    CloseButton.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    Dialog.ClientHeight := Top + 12 + 44;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

function TIdeProject.RuntimeModules(const AProgram: string): TArray<TRuntimeModule>;
begin
  { the modules the project says it loads by name: .lumiproj package.loads }
  var Loaded: TArray<string> := nil;
  var ProjectFile := ProjectFileFor(Shell.FFolder);
  if FileExists(ProjectFile) then
  begin
    var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
    if Assigned(Doc) then
    try
      if (Doc.Types['package'] = jdtObject) and (Doc.O['package'].Types['loads'] = jdtArray) then
      begin
        var List := Doc.O['package'].A['loads'];
        for var Index := 0 to List.Count - 1 do
          Loaded := Loaded + [List.S[Index]];
      end;
    finally
      Doc.Free;
    end;
  end;
  Result := LumiDeploy.RuntimeModules(AProgram, ExtractFilePath(LumiExePath), Loaded);
end;

procedure TIdeProject.RuntimeDependenciesDialog;
const
  Side = 12;
begin
  var ProgramFile := ProjectOutput;
  if ProgramFile = '' then
    Exit;
  var Modules := RuntimeModules(ProgramFile);
  var SizeText := function(ASize: Int64): string
    begin
      Result := if ASize >= 1024 * 1024 then FormatFloat('0.0', ASize / (1024 * 1024)) + ' MB'
        else FormatFloat('#,##0', (ASize + 1023) div 1024) + ' KB';
    end;

  var PackageCount := 0;
  var NativeCount := 0;
  var ProblemCount := 0;
  var Total := TFile.GetSize(ProgramFile);
  for var Module in Modules do
  begin
    if Module.Kind = rmPackage then
      Inc(PackageCount)
    else if Module.Kind = rmNative then
      Inc(NativeCount);
    if not Module.Found or (Module.MissingNames > 0) or (WindowsProblem(Module) <> '') then
      Inc(ProblemCount);
    if Module.Found and (Module.Kind <> rmWindows) then
      Total := Total + TFile.GetSize(Module.FileName);
  end;

  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectRuntimeDependencies)).Replace('...', '') + ' - ' + ExtractFileName(ProgramFile), dsLarge);
  try
    var Body := TPanel.Create(Dialog);
    Body.Parent := Dialog;
    Body.Align := alClient;
    var Summary := TLabel.Create(Dialog);
    Summary.Parent := Body;
    Summary.Caption := SRes(@SRuntimeSummary, [SRes(if PackageCount > 0 then @SRuntimeWithPackages else @SRuntimeStatic),
      PackageCount, NativeCount, SizeText(Total), ProblemCount]);
    Summary.SetBounds(Side, Side, Dialog.ClientWidth - 2 * Side, 20);
    var List := TListView.Create(Dialog);
    List.Parent := Body;
    List.ViewStyle := lvsReport;
    List.Columns.Add(SRes(@SRuntimeModule), 170);
    List.Columns.Add(SRes(@SInfoKind), 80);
    List.Columns.Add(SRes(@SRuntimeStatus), 150);
    List.Columns.Add(SRes(@SRuntimeSize), 70);
    List.Columns.Add(SRes(@SRuntimeNeededBy), 220);
    List.Columns.Add(SRes(@SRuntimePlace), 360);
    List.SetBounds(Side, 40, Dialog.ClientWidth - 2 * Side, Dialog.ClientHeight - 44 - 40 - 36);

    { the problems first, then the packages, the libraries and Windows' own }
    var Fill := procedure(AWindows: Boolean)
      begin
        List.Items.Clear;
        for var Pass := 0 to 3 do
          for var Module in Modules do
          begin
            { Windows' own that not every Windows has: here the program runs }
            var IsOfSomeWindows := WindowsProblem(Module) <> '';
            var Problem := not Module.Found or (Module.MissingNames > 0) or IsOfSomeWindows;
            if Pass <> (if Problem then 0 else Ord(Module.Kind) + 1) then
              Continue;
            if (Pass = 3) and not AWindows then
              Continue;
            var Row := List.Items.Add(Module.Name);
            Row.SubItems.Add(if Module.Kind = rmPackage then SRes(@SInfoKindPackage)
              else if Module.Kind = rmNative then SRes(@SRuntimeKindNative) else 'Windows');
            Row.SubItems.Add(if not Module.Found then SRes(@SRuntimeNotFound)
              else if Module.MissingNames > 0 then SRes(@SRuntimeMismatch, [Module.MissingNames])
              else if IsOfSomeWindows then SRes(@SRuntimeSomeWindows)
              else if Module.OnDemand then SRes(@SRuntimeOnDemand) else SRes(@SRuntimeFound));
            Row.SubItems.Add(if Module.FileName = '' then '' else SizeText(TFile.GetSize(Module.FileName)));
            Row.SubItems.Add(string.Join(', ', Module.NeededBy));
            Row.SubItems.Add(ExtractFileDir(Module.FileName));
          end;
      end;
    Fill(False);

    var ShowWindows := TCheckBox.Create(Dialog);
    ShowWindows.Parent := Body;
    ShowWindows.Caption := SRes(@SRuntimeShowWindows);
    ShowWindows.SetBounds(Side, Dialog.ClientHeight - 44 - 30, 320, 24);
    ShowWindows.OnClick := ToolButtonHandler(procedure begin Fill(ShowWindows.Checked); end);

    var Bar := Shell.DialogBar(Dialog);
    var CloseButton := TButton.Create(Dialog);
    CloseButton.Parent := Bar;
    CloseButton.Caption := SRes(@SDialogClose);
    CloseButton.ModalResult := mrOk;
    CloseButton.Default := True;
    CloseButton.Cancel := True;
    CloseButton.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeProject.BuildProject(const ACommand: string);
begin
  CheckNotBuilding;
  IsBuilding := True;
  try
    { a package installed in the IDE that the build makes: unloaded while it is written (the designs that use it
      come back with the new build); a syntax check writes nothing }
    var TakenPackages := if ACommand = 'check' then nil else Shell.TakeOutProjectPackages;
    try
      BuildProjectNow(ACommand);
    finally
      Shell.BringBackPackages(TakenPackages);
    end;
  finally
    IsBuilding := False;
  end;
end;

procedure TIdeProject.CheckNotBuilding;
begin
  if IsBuilding then
    raise Exception.Create(SRes(@SBuildRunning));
end;

{ lumi's arguments for a build command and its options ('package --check'): the command, the project, the options }
function CommandArguments(const ACommand, AFolder: string): TArray<string>;
begin
  var Parts := ACommand.Split([' '], TStringSplitOptions.ExcludeEmpty);
  Result := [Parts[0], AFolder];
  for var I := 1 to High(Parts) do
    Result := Result + [Parts[I]];
end;

procedure TIdeProject.BuildProjectNow(const ACommand: string);
begin
  var Lumi := LumiExePath;
  Shell.Log(SRes(@SLogBuild, [ExtractFileName(Shell.FFolder)]));
  EmitEvent('build.starting', ['project', Shell.FFolder, 'command', ACommand]);
  Shell.StatusLine.BuildStarting;
  var Report := '';
  var Folder := Shell.FFolder;
  { Delphi's Show command line: what the compiler is started with }
  if Shell.Options.ShowCommandLine then
  begin
    var Shown := '"' + Lumi + '"';
    for var Argument in CommandArguments(ACommand, Folder) + ['--json'] do
      Shown := Shown + ' ' + (if Argument.Contains(' ') then '"' + Argument + '"' else Argument);
    if Shell.BuildForDebugging then
      Shown := Shown + ' --debug';
    Shell.Log(Shown);
  end;
  if Vcl.Base.Forms.Application.Unattended or not Shell.Options.ShowBuildProgress then
    RunToEnd(Lumi, if Shell.BuildForDebugging then CommandArguments(ACommand, Folder) + ['--json', '--debug'] else
      CommandArguments(ACommand, Folder) + ['--json'], Report)
  else
  begin
    { Delphi's Compiling window: the build runs beside it, telling each unit (lumi --progress) }
    var Dialog := Shell.ModalDialog(SRes(@SBuildCompiling), dsSmall);
    var Watch := TBuildWatch.Create(Dialog);
    RunningWatch := Watch;
    try
      Watch.Shell := Shell;
      Watch.Dialog := Dialog;
      { between Small and Medium: Small is tight for the ring, the steps and the counts }
      Dialog.ClientWidth := 500;
      var Wide := Dialog.ClientWidth - 32;
      Watch.ExpectedUnits := Length(Shell.SearchFiles('*.pas;*.fpr;*.dpr', Folder)) + 1;
      { the button row: the option at the left, the button at the right }
      var Bar := Shell.DialogBar(Dialog);
      var CloseOnSuccess := TCheckBox.Create(Dialog);
      CloseOnSuccess.Parent := Bar;
      CloseOnSuccess.Caption := SRes(@SBuildCloseOnSuccess);
      CloseOnSuccess.Checked := Shell.Options.CloseOnSuccess;
      CloseOnSuccess.SetBounds(16, 10, Wide - 100, 24);
      CloseOnSuccess.OnClick := Watch.CloseOnSuccessClick;
      Watch.Button := TButton.Create(Dialog);
      Watch.Button.Parent := Bar;
      Watch.Button.Caption := SRes(@SDialogCancel);
      Watch.Button.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
      { as high as the view and the bar }
      Dialog.ClientHeight := 272 + Bar.Height;
      Watch.View := TBuildView.Create(Dialog);
      Watch.View.Parent := Dialog;
      Watch.View.Align := alClient;
      Watch.View.ProjectName := ExtractFileName(ExcludeTrailingPathDelimiter(Folder));
      Watch.View.StateText := SRes(@SBuildCompiling) + '...';
      Watch.View.Links := ACommand <> 'check';
      Watch.ShowCounts;
      Watch.Button.OnClick := Watch.ButtonClick;
      Dialog.OnCloseQuery := Watch.CloseQuery;
      Dialog.ActiveControl := Watch.Button;
      Watch.Timer := Vcl.Timers.TTimer.Create(Dialog);
      Watch.Timer.Interval := 100;
      Watch.Timer.OnTimer := Watch.Tick;
      Watch.Timer.Enabled := True;
      { the result is taken once: by the queued call, or below when the window went first (then Watch may be gone) }
      var IsTaken := False;
      var Worker := TThread.CreateAnonymousThread(
        procedure
        begin
          var Collected := TStringBuilder.Create;
          try
            try
              var Arguments: TArray<string> := CommandArguments(ACommand, Folder) + ['--json', '--progress'];
              if Shell.BuildForDebugging then
                Arguments := Arguments + ['--debug'];
              var Options := TProcOptions.Create;
              Options.TimeoutMs := 0;
              Options.Encoding := peUtf8;
              var Process := TProcess.Create(Lumi, Arguments, Options);
              try
                Process.Start;
                Watch.ProcessId := Process.Pid;
                { cancelled before it had started }
                if Watch.Cancelled then
                  TProcess.KillTree(Process.Pid);

                { "progress: " lines to the window as they come, the rest is the report }
                var Line := '';
                while Process.ReadLine(Line, INFINITE) do
                  if Line.StartsWith('progress: ') then
                    Watch.Add(Copy(Line, 11, MaxInt))
                  else
                    Collected.Append(Line).Append(#10);
                Process.WaitFor;
                Collected.Append(Process.StdErrText);
              finally
                Process.Free;
              end;
            except
            end;
          finally
            Report := Collected.ToString;
            Collected.Free;
          end;
          Vcl.Base.Forms.Queue(
            procedure
            begin
              if IsTaken then
                Exit;
              IsTaken := True;
              { the result first, then the window says it }
              try
                ApplyBuildReport(Report);
              finally
                Watch.Finished := True;
                Shell.StatusLine.BuildFinished(Shell.LastBuildOk, Watch.Cancelled);
              end;
            end);
        end);
      Worker.FreeOnTerminate := False;
      Worker.Start;
      Dialog.ShowModal;
      Worker.WaitFor;
      Worker.Free;
      { the queued result may not have run while the window closed: once more }
      if not IsTaken then
      begin
        IsTaken := True;
        ApplyBuildReport(Report);
        Shell.StatusLine.BuildFinished(Shell.LastBuildOk, Watch.Cancelled);
      end;
      BuildCancelled := Watch.Cancelled;
      if Watch.Cancelled then
        Shell.Log(SRes(@SBuildCancelled), okWarning)
      else if not Shell.LastBuildOk then
        { the caret to the first error, as Delphi does }
        for var Index := 0 to High(Shell.MessageArea.ErrorRows) do
        begin
          var Severity := Shell.MessageArea.ErrorRows[Index].Severity;
          if SameText(Severity, 'error') or SameText(Severity, 'fatal') then
          begin
            Shell.GoToDiagnostic(Index);
            Break;
          end;
        end;
    finally
      RunningWatch := nil;
      Dialog.Free;
    end;
    Exit;
  end;
  ApplyBuildReport(Report);
  Shell.StatusLine.BuildFinished(Shell.LastBuildOk, False);
end;

function TIdeProject.StartBuildJob(const ACommand: string): Integer;
begin
  CheckNotBuilding;
  var Project := Self;
  var Job := StartJob('build', Shell.FFolder, procedure
    begin
      Project.CancelRunningBuild;
    end);
  Vcl.Base.Forms.Queue(procedure
    begin
      { another one began between the two }
      if Project.IsBuilding then
      begin
        Shell.Log(SRes(@SBuildRunning), okError);
        FinishJob(Job, False);
        Exit;
      end;
      Project.BuildJob := Job;
      Project.BuildCancelled := False;
      try
        Shell.SaveAll;
        Project.BuildProject(ACommand);
      finally
        Project.BuildJob := 0;
        var Outcome := JsonObjectOf(['ok', Shell.LastBuildOk, 'diagnostics', Shell.Diagnostics.DiagnosticsDoc]);
        try
          FinishJob(Job, Shell.LastBuildOk, Outcome.ToJSON(True), Project.BuildCancelled);
        finally
          Outcome.Free;
        end;
      end;
    end);
  Result := Job;
end;

function TIdeProject.CancelRunningBuild: Boolean;
begin
  var Watch := TBuildWatch(RunningWatch);
  Result := Assigned(Watch) and not Watch.Finished;
  if Result then
    Watch.ButtonClick(nil);
end;

{ the last run's go, AList's come (nil none): each in the log with its place }
procedure TIdeProject.ReadDiagnostics(AList: TJsonArray);
begin
  Shell.FDiagnostics := [];
  Shell.MessageArea.Errors.Items.Clear;
  if AList = nil then
    Exit;
  for var Index := 0 to AList.Count - 1 do
  begin
    var Item := AList.O[Index];
    var Diagnostic: TDiagnostic;
    Diagnostic.FileName := Item.S['file'];
    Diagnostic.Line := Item.I['line'];
    Diagnostic.Column := Item.I['column'];
    Diagnostic.Severity := Item.S['severity'];
    Diagnostic.Message := Item.S['message'];
    Diagnostic.Code := Item.S['code'];
    Shell.FDiagnostics := Shell.FDiagnostics + [Diagnostic];
    { the log has each with its place: a double click goes there }
    var Entry := TOutputEntry.Create;
    Entry.FileName := Diagnostic.FileName;
    Entry.Line := Diagnostic.Line;
    Entry.Column := Diagnostic.Column;
    Entry.Code := Diagnostic.Code;
    Shell.LogEntry(Diagnostic.Message, if SameText(Diagnostic.Severity, 'error') then okError
      else if SameText(Diagnostic.Severity, 'warning') then okWarning else okInfo, Entry);
  end;
end;

procedure TIdeProject.MarkDiagnostics;
begin
  Shell.Diagnostics.MarkDiagnostics(Shell.FDiagnostics);
  Shell.MessageArea.RefillErrors;
  { the error list's tab: its counts }
  var ErrorsHost := Shell.HostOfPanel('errors');
  if Assigned(ErrorsHost) then
    for var Index := 0 to ErrorsHost.Docking.PanelCount - 1 do
      if ErrorsHost.Docking.Panels[Index].PanelId = 'errors' then
        ErrorsHost.Docking.Panels[Index].Title := Shell.MessageArea.ErrorsTitle;
end;

procedure TIdeProject.ShowDiagnostics(AList: TJsonArray);
begin
  ReadDiagnostics(AList);
  MarkDiagnostics;
end;

procedure TIdeProject.ApplyBuildReport(const AReport: string);
begin
  var Report := AReport;
  LastReport := AReport;
  ReadDiagnostics(nil);
  Shell.LastBuildOk := False;
  LastBuildFolder := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var Start := Pos('{', Report);
  if Start = 0 then
  begin
    Shell.Log(SRes(@SLogBuildUnreadable, [Trim(Report)]), okError);
    Exit;
  end;
  { cut off (lumi ended in the middle): not read }
  var Root := ParseJsonObject(Copy(Report, Start, MaxInt));
  if Root = nil then
  begin
    Shell.Log(SRes(@SLogBuildUnreadable, [Trim(Report)]), okError);
    Exit;
  end;
  try
    Shell.LastBuildOk := Root.B['ok'];
    Shell.LastOutput := Root.S['output'];
    { lumi package's: the installer made, the script it compiled, the files it signed }
    Shell.LastInstaller := '';
    if Root.Types['package'] = jdtObject then
    begin
      var Made := Root.O['package'];
      Shell.LastInstaller := Made.S['installer'];
      if Made.S['installer'] <> '' then
        Shell.Log(SRes(@SLogPackageInstaller, [Made.S['installer']]));
      if Made.I['signed'] > 0 then
        Shell.Log(SRes(@SLogPackageSigned, [Made.I['signed']]));
    end;
    { the build events' commands and output (Delphi's Messages: Output) }
    if Root.Types['buildEvents'] = jdtArray then
      for var Index := 0 to Root.A['buildEvents'].Count - 1 do
        Shell.Log(Root.A['buildEvents'].S[Index]);
    ReadDiagnostics(Root.A['diagnostics']);
  finally
    Root.Free;
  end;
  if Shell.LastBuildOk then
    Shell.ServiceRoutes.Refresh;
  if Shell.LastBuildOk then
    Shell.Log(SRes(@SLogBuildOk))
  else
    Shell.Log(SRes(@SLogBuildFailed, [Length(Shell.FDiagnostics)]), okError);
  Shell.Notify(if Shell.LastBuildOk then SRes(@SLogBuildOk) else SRes(@SLogBuildFailed, [Length(Shell.FDiagnostics)]));
  MarkDiagnostics;
  { a failed build brings the error list forward (Delphi's Messages slide out), and a package made that some Windows
    does not start (LUMI0044): it is given to others, and nothing else says so }
  var IsForSomeWindows := False;
  for var Diagnostic in Shell.FDiagnostics do
    if Diagnostic.Code = 'LUMI0044' then
      IsForSomeWindows := True;
  if not Shell.LastBuildOk or IsForSomeWindows then
    Shell.ShowBottomPanel('errors');
  EmitEvent('build.finished', ['project', Shell.FFolder, 'ok', Shell.LastBuildOk, 'diagnostics', Length(Shell.FDiagnostics),
    'output', Shell.LastOutput]);
end;

{ the project's program (.lumiproj "main"): AUnitName in its uses, Vcl.FormFile too,
  and the form check at the start of its block (the build runs the program with
  --formcheck: it checks its forms and does nothing else) }
function TIdeProject.ProjectMainFile: string;
begin
  Result := '';
  var ProjectFile := ProjectFileFor(Shell.FFolder);
  if (Shell.FFolder = '') or not FileExists(ProjectFile) then
    Exit;
  { a damaged one: no main file }
  var Project := ParseJsonObject(ReadProjectText(ProjectFile));
  if Project = nil then
    Exit('');
  try
    Result := IncludeTrailingPathDelimiter(Shell.FFolder) + PlainText(Project, 'main');
  finally
    Project.Free;
  end;
end;

function TIdeProject.NewProjectParent: string;
begin
  Result := '';
  if Shell.FFolder <> '' then
    Exit(ExtractFileDir(ExcludeTrailingPathDelimiter(Shell.FFolder)));
  var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FolderDialog.Options := [fdoPickFolders];
    if FolderDialog.Execute(Shell.Handle) then
      Result := FolderDialog.FileName;
  finally
    FolderDialog.Free;
  end;
end;

procedure TIdeProject.CleanProject(AUnitsOnly: Boolean);
begin
  if Shell.FFolder = '' then
    Exit;
  { a program built into an output folder of its own (.lumiproj "outputDir"): only that file goes - the folder may
    hold other things }
  var OwnOutput := ReadProjectApplication(Shell.FFolder).OutputDir <> '';
  { (the last build may have been another project's) }
  var Built := if OwnOutput and not AUnitsOnly then ProjectOutput else '';
  if (Built <> '') and FileExists(Built) then
  begin
    DeleteFile(Built);
    Shell.Log(SRes(@SProjectCleaned, [Built]));
  end;
  { the units of a build with debug information are apart; the record of the last build is with them }
  if AUnitsOnly then
  begin
    var Output := TPath.Combine(Shell.FFolder, 'out');
    var Folders := UnitFoldersIn(Output);
    for var Folder in Folders do
      try
        TDirectory.Delete(Folder, True);
        Shell.Log(SRes(@SProjectCleaned, [Folder]));
      except
        { a locked file: said, not raised out of the menu }
        on E: Exception do
          Shell.Log(SRes(@SProjectCleanFailed, [Folder, E.Message]));
      end;
    if Length(Folders) = 0 then
      Shell.Log(SRes(@SProjectNothingToClean, [Output]));
    Exit;
  end;
  CleanBuildAndLeftovers;
end;

{ Clean: what lumi clean removes (LumiClean), the same rules in both }
procedure TIdeProject.CleanBuildAndLeftovers;
begin
  if not HasProjectFile(Shell.FFolder) then
  begin
    Shell.Log(SRes(@SProjectNothingToClean, [Shell.FFolder]));
    Exit;
  end;
  var Items := CleanPlan(Shell.FFolder, False);
  CleanRemove(Items);
  for var Item in Items do
    if Item.Error = '' then
      Shell.Log(SRes(@SProjectCleaned, [Item.Path]))
    else
      Shell.Log(SRes(@SProjectCleanFailed, [Item.Path, Item.Error]));
  if Length(Items) = 0 then
    Shell.Log(SRes(@SProjectNothingToClean, [Shell.FFolder]));
end;

{ what Save Project As takes along, relative to the project's folder: not what a build makes nor the repository }
function FilesToSaveAs(const ASource: string): TArray<string>;
begin
  Result := nil;
  for var FileName in TDirectory.GetFiles(ASource, '*', TSearchOption.soAllDirectories) do
  begin
    var Relative := Copy(FileName, Length(ASource) + 1, MaxInt);
    if not Relative.StartsWith('out\', True) and not Relative.StartsWith('lib\', True) and not Relative.StartsWith('.git\', True) then
      Result := Result + [Relative];
  end;
end;

function TIdeProject.SaveProjectAs(const AFolder: string): string;
begin
  Result := '';
  if Shell.FFolder = '' then
    Exit('no project');
  var Source := IncludeTrailingPathDelimiter(ExpandFileName(Shell.FFolder));
  var Target := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
  if SameText(Source, Target) or SameText(Copy(Target, 1, Length(Source)), Source) then
    Exit(SRes(@SSaveProjectInside, [ExcludeTrailingPathDelimiter(Target)]));
  Shell.SaveAll;
  try
    for var Relative in FilesToSaveAs(Source) do
    begin
      ForceDirectories(ExtractFilePath(Target + Relative));
      TFile.Copy(Source + Relative, Target + Relative, True);
    end;
  except
    on E: Exception do
      Exit(E.Message);
  end;
  Shell.OpenProject(ExcludeTrailingPathDelimiter(Target));
end;

function TIdeProject.SaveProjectAsConflicts(const AFolder: string): Integer;
begin
  Result := 0;
  for var Relative in FilesToSaveAs(IncludeTrailingPathDelimiter(ExpandFileName(Shell.FFolder))) do
    if FileExists(TPath.Combine(AFolder, Relative)) then
      Inc(Result);
end;

function TIdeProject.ProjectDataSources: TArray<TDataSource>;
begin
  Result := nil;
  if Shell.FFolder = '' then
    Exit;
  for var FileName in Shell.SearchFiles('*.form', Shell.FFolder) do
  begin
    var Lines: TArray<string>;
    try
      Lines := TFile.ReadAllLines(FileName, TEncoding.UTF8);
    except
      Continue;
    end;
    { a form's connections' base URLs by name, and its data sets with the connection they name; the URL is put
      together once the whole form is read (a connection may come after the data set) }
    var BaseUrls := TDictionary<string, string>.Create;
    var Connections: TArray<string> := nil;
    var Found: TArray<TDataSource> := nil;
    try
      var Index := 0;
      while Index <= High(Lines) do
      begin
        var Text := Trim(Lines[Index]);
        var Kind := '';
        if Text.EndsWith('{') and Text.Contains(': TRestConnection') then
          Kind := 'connection'
        else if Text.EndsWith('{') and Text.Contains(': TRestDataSet') then
          Kind := 'dataset';
        if Kind = '' then
        begin
          Inc(Index);
          Continue;
        end;
        var Name := Trim(Copy(Text, 1, Pos(':', Text) - 1));
        var Source := Default(TDataSource);
        Source.FileName := FileName;
        Source.Name := Name;
        var Connection := '';
        var Section := '';
        { its block: properties at depth 1; SelectEndpoint's and FieldDefs' items deeper }
        var Depth := 1;
        Inc(Index);
        while (Index <= High(Lines)) and (Depth > 0) do
        begin
          var Value := Trim(Lines[Index]);
          if Depth = 1 then
          begin
            if Value.StartsWith('BaseUrl ') or Value.StartsWith('BaseUrl=') then
              BaseUrls.AddOrSetValue(Name, FormValueText(Value))
            else if Value.StartsWith('Connection ') or Value.StartsWith('Connection=') then
              Connection := Trim(Copy(Value, Pos('=', Value) + 1, MaxInt))
            else if Value.StartsWith('SelectEndpoint ') then
              Section := 'select'
            else if Value.StartsWith('FieldDefs ') then
              Section := 'fields'
            else if Value.Contains('=') then
              Section := '';
          end
          else if (Section = 'select') and Value.StartsWith('Path ') then
            Source.Url := FormValueText(Value)
          else if (Section = 'fields') and Value.StartsWith('Name ') then
            Source.Fields := Source.Fields + [FormValueText(Value)];
          // a line opens and closes blocks: an opening brace or bracket counts, a closing one uncounts (no strings here hold one)
          for var Ch in Value do
            if CharInSet(Ch, ['{', '[']) then
              Inc(Depth)
            else if CharInSet(Ch, ['}', ']']) then
              Dec(Depth);
          Inc(Index);
        end;
        if Kind = 'dataset' then
        begin
          Found := Found + [Source];
          Connections := Connections + [Connection];
        end;
      end;
      for var I := 0 to High(Found) do
      begin
        var Base := '';
        if BaseUrls.TryGetValue(Connections[I], Base) and (Base <> '') then
          Found[I].Url := Base.TrimRight(['/']) + '/' + Found[I].Url.TrimLeft(['/']);
        Result := Result + [Found[I]];
      end;
    finally
      BaseUrls.Free;
    end;
  end;
end;

function TIdeProject.DeploymentFiles(const AProgram: string; const ALoaded: TArray<string>): TArray<string>;
begin
  { lumi package's dist is the same (tools\common\LumiDeploy): the platform's bin is lumi's }
  Result := LumiDeploy.DeploymentFiles(AProgram, ExtractFilePath(LumiExePath), ALoaded);
end;

function TIdeProject.ProjectResourceStrings: TArray<TProjectResString>;
const
  Ends: array[0..9] of string = ('const', 'type', 'var', 'threadvar', 'function', 'procedure', 'implementation', 'uses', 'class',
    'constructor');
begin
  Result := nil;
  if Shell.FFolder = '' then
    Exit;
  for var FileName in Shell.SearchFiles('*.pas', Shell.FFolder) do
  begin
    var UnitName := ChangeFileExt(ExtractFileName(FileName), '');
    if SameText(UnitName, 'ProjectLanguages') then
      Continue;
    var Lines: TArray<string>;
    try
      Lines := TFile.ReadAllLines(FileName, TEncoding.UTF8);
    except
      Continue;
    end;
    { the interface's resourcestring sections (an implementation's strings cannot be named from another unit) }
    var InSection := False;
    for var LineIndex := 0 to High(Lines) do
    begin
      var Text := Trim(Lines[LineIndex]);
      var Word := LowerCase(Text);
      if Word = 'implementation' then
        Break;
      if Word = 'resourcestring' then
      begin
        InSection := True;
        Continue;
      end;
      if not InSection or (Text = '') or Text.StartsWith('//') or Text.StartsWith('{') then
        Continue;
      var Ended := False;
      for var Keyword in Ends do
        if (Word = Keyword) or Word.StartsWith(Keyword + ' ') then
          Ended := True;
      if Ended then
      begin
        InSection := False;
        Continue;
      end;
      var Equal := Pos('=', Text);
      if (Equal > 1) and IsValidIdent(Trim(Copy(Text, 1, Equal - 1))) then
      begin
        { a value written on several lines: up to the line that ends it }
        var NextLine := LineIndex + 1;
        while not Text.EndsWith(';') and (NextLine <= High(Lines)) do
        begin
          Text := Text + ' ' + Trim(Lines[NextLine]);
          Inc(NextLine);
        end;
        var Item := Default(TProjectResString);
        Item.UnitName := UnitName;
        Item.Name := Trim(Copy(Text, 1, Equal - 1));
        Item.Text := PascalLiteralText(Copy(Text, Equal + 1, MaxInt));
        Result := Result + [Item];
      end;
    end;
  end;
end;

function TIdeProject.ProjectLanguageCodes: TArray<string>;
begin
  Result := nil;
  var Root := TPath.Combine(Shell.FFolder, 'data\lang');
  if (Shell.FFolder <> '') and DirectoryExists(Root) then
    for var Folder in TDirectory.GetDirectories(Root) do
      Result := Result + [ExtractFileName(Folder)];
end;

function TIdeProject.ProjectLanguageFile(const ACode: string): string;
begin
  var Main := ProjectMainFile;
  var Name := if Main <> '' then ChangeFileExt(ExtractFileName(Main), '') else ExtractFileName(ExcludeTrailingPathDelimiter(Shell.FFolder));
  Result := TPath.Combine(TPath.Combine(TPath.Combine(Shell.FFolder, 'data\lang'), ACode), Name + '.lang');
end;

procedure TIdeProject.UpdateProjectLanguages;
begin
  { no language: no file to write, and nothing for the program to register }
  if ProjectLanguageCodes = nil then
    Exit;
  var Strings := ProjectResourceStrings;
  { each language's file: what is in it stays as it is (comments, "@" lines, empty translations, strings the sources have
    no more), the strings new since come in with the text compiled in }
  for var Code in ProjectLanguageCodes do
  begin
    var LangFile := ProjectLanguageFile(Code);
    var Before := Shell.UnitText(LangFile).Replace(#13#10, #10);
    var Lines: TArray<string> := nil;
    if Trim(Before) <> '' then
      Lines := Before.TrimRight([#10]).Split([#10]);
    var Named := False;
    for var Line in Lines do
      Named := Named or Line.StartsWith('@lang=');
    if not Named then
      Lines := ['@lang=' + Code] + Lines;

    { the new ones after the string before them in the sources }
    var Added: TArray<string>;
    SetLength(Added, Length(Lines));
    var Known := TDictionary<string, Integer>.Create;
    try
      for var I := 0 to High(Lines) do
      begin
        var Line := Trim(Lines[I]);
        if (Pos('=', Line) > 1) and not CharInSet(Line[1], ['@', '#', ';']) then
          Known.AddOrSetValue(LowerCase(Trim(Copy(Line, 1, Pos('=', Line) - 1))), I);
      end;
      var Last := High(Lines);
      for var Item in Strings do
      begin
        var Key := Item.UnitName + '.' + Item.Name;
        var At: Integer;
        if Known.TryGetValue(LowerCase(Key), At) then
          Last := At
        else
          Added[Last] := Added[Last] + #10 + Key + '=' + Item.Text;
      end;
    finally
      Known.Free;
    end;
    var Text := '';
    for var I := 0 to High(Lines) do
      Text := Text + Lines[I] + Added[I] + #10;
    if Text <> Before then
    begin
      Shell.SetUnitText(LangFile, Text.Replace(#10, sLineBreak), True);
      var Open := Shell.EditorForFile(LangFile);
      if Assigned(Open) then
        Open.Modified := False;
    end;
  end;
  { ProjectLanguages.pas: the strings registered by unit (System.Lang finds them by Unit.Name in the files) }
  var Units: TArray<string> := nil;
  for var Item in Strings do
    if not IsListed(Item.UnitName, Units) then
      Units := Units + [Item.UnitName];
  var Code := TStringList.Create;
  try
    Code.Add('unit ProjectLanguages;');
    Code.Add('');
    Code.Add('{ Made by lumiStudio (Project > Languages, Update Language Files makes it again): the project''s resource');
    Code.Add('  strings registered with System.Lang, which reads them from data\lang\<code>\*.lang beside the program.');
    Code.Add('  SRes(@SName) is a string in the language chosen: TLang.Instance.Change(ResolveLanguage(''auto'')). }');
    Code.Add('');
    Code.Add('interface');
    Code.Add('');
    Code.Add('implementation');
    Code.Add('');
    Code.Add('uses');
    Code.Add('  ' + string.Join(', ', ['System.Lang'] + Units) + ';');
    for var UnitName in Units do
    begin
      var Entries: TArray<string> := nil;
      for var Item in Strings do
        if Item.UnitName = UnitName then
          Entries := Entries + [Format('    (Res: @%s.%s; Name: ''%s'')', [Item.UnitName, Item.Name, Item.Name])];
      Code.Add('');
      Code.Add('const');
      Code.Add(Format('  %sItems: array[0..%d] of TResStringItem = (', [UnitName.Replace('.', '_'), High(Entries)]));
      Code.Add(string.Join(',' + sLineBreak, Entries) + ');');
    end;
    Code.Add('');
    Code.Add('initialization');
    for var UnitName in Units do
      Code.Add(Format('  RegisterLangStrings(''%s'', %sItems);', [UnitName, UnitName.Replace('.', '_')]));
    Code.Add('end.');
    var UnitFile := TPath.Combine(Shell.FFolder, 'ProjectLanguages.pas');
    var Open := Shell.EditorForFile(UnitFile);
    if Assigned(Open) then
      Open.Text := Code.Text;
    TFile.WriteAllText(UnitFile, Code.Text, TEncoding.UTF8);
    Shell.FileSync.Written(UnitFile);
  finally
    Code.Free;
  end;
  { the main file uses it (linked in, its initialization run) }
  var Main := ProjectMainFile;
  if FileExists(Main) then
  begin
    var Editor := Shell.EditorForFile(Main);
    if Editor = nil then
      Editor := Shell.OpenFile(Main);
    if Assigned(Editor) and Shell.AddUsesUnit(Editor, 'ProjectLanguages') then
      Shell.SaveAll;
  end;
end;

function TIdeProject.AddProjectLanguage(const ACode: string): Boolean;
begin
  Result := False;
  var Code := Trim(ACode);
  if (Shell.FFolder = '') or (Code = '') or (Pos('\', Code) > 0) or (Pos('/', Code) > 0) or (Pos('.', Code) > 0) or
    IsListed(Code, ProjectLanguageCodes) then
    Exit;
  ForceDirectories(ExtractFilePath(ProjectLanguageFile(Code)));
  UpdateProjectLanguages;
  Result := FileExists(ProjectLanguageFile(Code));
end;

function TIdeProject.RemoveProjectLanguage(const ACode: string): Boolean;
begin
  Result := False;
  if (Shell.FFolder = '') or not IsListed(ACode, ProjectLanguageCodes) then
    Exit;
  var Folder := ExtractFilePath(ProjectLanguageFile(ACode));
  var Open := Shell.EditorForFile(ProjectLanguageFile(ACode));
  if Assigned(Open) then
  begin
    Open.Modified := False;
    Shell.Tabs.ActivePage := Open.Parent as TPageTabSheet;
    Shell.CloseActive;
  end;
  TDirectory.Delete(Folder, True);
  Result := not DirectoryExists(Folder);
end;

function TIdeProject.SourceFolders(const AFolder: string): TArray<string>;
begin
  Result := nil;
  if AFolder = '' then
    Exit;

  var Root := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  Result := [Root];
  var Main := ReadProjectSetting(Root, 'main');
  var Named: TArray<string> := [ExtractFileDir(Main.Replace('/', '\'))];
  for var Path in Named + ReadProjectSetting(Root, 'paths').Split([';'], TStringSplitOptions.ExcludeEmpty) do
  begin
    { $(LUMI): the platform's }
    if (Trim(Path) = '') or Path.Contains('$(') then
      Continue;
    var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(Root, Trim(Path).Replace('/', '\'))));
    if SameText(Copy(Folder, 1, Length(Root) + 1), Root + '\') and DirectoryExists(Folder) and not IsListed(Folder, Result) then
      Result := Result + [Folder];
  end;
end;

function TIdeProject.SourceFiles(const AFolder: string): TArray<string>;
begin
  Result := nil;
  var Folders := SourceFolders(AFolder);
  if (Folders = nil) or not DirectoryExists(Folders[0]) then
    Exit;

  var Excluded := ExcludedFiles(AFolder);
  for var Folder in Folders do
    for var FileName in TDirectory.GetFiles(Folder) do
      if not IsListed(FileName, Excluded) then
        Result := Result + [FileName];

  var Main := ReadProjectSetting(AFolder, 'main');
  if Main = '' then
    Exit;
  Main := ExpandFileName(TPath.Combine(Folders[0], Main.Replace('/', '\')));
  if not FileExists(Main) then
    Exit;
  var Stamp := Main + '|' + DateTimeToStr(TFile.GetLastWriteTime(Main)) + '|' + string.Join('|', Folders);
  if Stamp <> NamedOf then
  begin
    NamedUnits := NamedUnitFiles(Main, Folders);
    NamedOf := Stamp;
  end;
  for var UnitFile in NamedUnits do
    for var FileName in [ExpandFileName(UnitFile), ChangeFileExt(ExpandFileName(UnitFile), '.form')] do
      if SameText(Copy(FileName, 1, Length(Folders[0]) + 1), Folders[0] + '\') and FileExists(FileName) and
        not IsListed(FileName, Excluded) and not IsListed(FileName, Result) then
        Result := Result + [FileName];
end;

function TIdeProject.NewFileFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(Shell.FFolder);
  var Main := ProjectMainFile;
  if Main = '' then
    Exit;
  var Folder := ExtractFilePath(ExpandFileName(Main));
  if SameText(Copy(Folder, 1, Length(Result)), Result) and DirectoryExists(Folder) then
    Result := Folder;
end;

function TIdeProject.MissingUnits(const AFolder: string): TArray<string>;
begin
  Result := nil;
  if (AFolder = '') or not DirectoryExists(AFolder) then
    Exit;

  var Known := SourceFiles(AFolder) + ExcludedFiles(AFolder);
  var Folders: TArray<string> := [ExcludeTrailingPathDelimiter(ExpandFileName(AFolder))];
  var Next := 0;
  while Next < Length(Folders) do
  begin
    for var FileName in TDirectory.GetFiles(Folders[Next], '*.pas') do
      if not IsListed(FileName, Known) then
        Result := Result + [FileName];
    for var Below in TDirectory.GetDirectories(Folders[Next]) do
    begin
      var Name := ExtractFileName(Below);
      if Name.StartsWith('.') or Name.StartsWith('__') or IsListed(Name, ['out', 'lib', 'bin', 'node_modules']) or
        HasProjectFile(Below) then
        Continue;
      Folders := Folders + [Below];
    end;
    Inc(Next);
  end;
end;

function TIdeProject.AddMissingUnits(const AUnits: TArray<string>): Integer;
begin
  Result := 0;
  if Length(AUnits) = 0 then
    Exit;

  var Folders: TArray<string> := nil;
  for var FileName in AUnits do
    if not IsListed(ExtractFileDir(FileName), Folders) then
      Folders := Folders + [ExtractFileDir(FileName)];
  var Excluded := ExcludedFiles(Shell.FFolder);
  var Before := Length(Excluded);
  for var FileName in MissingUnits(Shell.FFolder) do
    if IsListed(ExtractFileDir(FileName), Folders) and not IsListed(FileName, AUnits) then
      Excluded := Excluded + [FileName];
  if Length(Excluded) > Before then
    WriteExcludedFiles(Shell.FFolder, Excluded);
  AddFilesToProject(AUnits);
  Result := Length(AUnits);
end;

procedure TIdeProject.MissingUnitsDialog;
begin
  var Missing := MissingUnits(Shell.FFolder);
  if Length(Missing) = 0 then
  begin
    Shell.Log(SRes(@SNoMissingUnits));
    Exit;
  end;

  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectAddMissing)), dsMedium);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    { a unit whose name the project has already, or the list, is not chosen: which of the two is compiled would depend on
      the order of the folders }
    var Names: TArray<string> := nil;
    for var FileName in ProjectUnits do
      Names := Names + [ExtractFileName(FileName)];
    for var FileName in Missing do
    begin
      List.Items.Add(ExtractRelativePath(IncludeTrailingPathDelimiter(Shell.FFolder), FileName)).Checked :=
        not IsListed(ExtractFileName(FileName), Names);
      Names := Names + [ExtractFileName(FileName)];
    end;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;

    var Chosen: TArray<string> := nil;
    for var I := 0 to High(Missing) do
      if List.Items[I].Checked then
        Chosen := Chosen + [Missing[I]];
    AddMissingUnits(Chosen);
  finally
    Dialog.Free;
  end;
end;

function TIdeProject.UnusedUnits(out ADoubtful: TArray<string>): TArray<string>;

  { the names AOutline declares, at any depth: a unit is also used by a method of a helper or a value of an enumeration }
  procedure Declared(ANode: TOutlineNode; ANames: TDictionary<string, Boolean>);
  const
    AttributeSuffix = 'attribute';
  begin
    for var I := 0 to ANode.Count - 1 do
    begin
      var Child := ANode[I];
      if Child.Kind = okUses then
        Continue;
      var Name := LowerCase(Child.Name);
      if Name <> '' then
      begin
        ANames.AddOrSetValue(Name, True);
        { [OleMember] is OleMemberAttribute }
        if Name.EndsWith(AttributeSuffix) then
          ANames.AddOrSetValue(Copy(Name, 1, Length(Name) - Length(AttributeSuffix)), True);
      end;
      Declared(Child, ANames);
    end;
  end;

begin
  Result := nil;
  ADoubtful := nil;
  var Main := ProjectMainFile;
  if (Main = '') or not FileExists(Main) then
    Exit;
  Main := ExpandFileName(Main);

  { the units there are to be used: the project's, and the ones on its paths and below its folder, through which one of the
    project's may be used }
  var Own := ProjectUnits;
  var Files: TArray<string> := [Main] + Own;
  for var FileName in MissingUnits(Shell.FFolder) do
    Files := Files + [FileName];
  for var Path in ReadProjectSetting(Shell.FFolder, 'paths').Split([';'], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Folder := ExpandFileName(TPath.Combine(Shell.FFolder, Trim(Path).Replace('/', '\')));
    if DirectoryExists(Folder) then
      for var FileName in TDirectory.GetFiles(Folder, '*.pas') do
        if not IsListed(FileName, Files) then
          Files := Files + [FileName];
  end;
  var Outlines: TArray<TOutline> := nil;
  for var FileName in Files do
    Outlines := Outlines + [Shell.CodeInsight.Outlines.Outline(FileName, Shell.UnitText(FileName))];
  var Graph := BuildUnitGraph(Outlines, Files);

  { the words of the program, and of the files it takes in as text: a unit named there is used }
  var Words := autofree TDictionary<string, Boolean>.Create;
  var ProgramWords := autofree TDictionary<string, Boolean>.Create;
  for var Token in Tokenize(Shell.UnitText(Main), True) do
    if Token.Kind = tkIdentifier then
      ProgramWords.AddOrSetValue(Token.Lower, True);
  for var FileName in Shell.SearchFiles('*.inc', Shell.FFolder) do
    for var Token in Tokenize(Shell.UnitText(FileName), True) do
      if Token.Kind = tkIdentifier then
        Words.AddOrSetValue(Token.Lower, True);

  var Count := Length(Files);
  var Reached: TArray<Boolean> := nil;
  SetLength(Reached, Count);
  var Queue: TArray<Integer> := nil;
  var Reach := procedure(AUnit: Integer)
    begin
      if (AUnit < 0) or Reached[AUnit] then
        Exit;
      Reached[AUnit] := True;
      Queue := Queue + [AUnit];
    end;

  { from the program: the units whose names it uses }
  var IsPackage := IsPackageFileName(Main);
  var Doubtful: TArray<string> := nil;
  Reached[0] := True;
  for var Use in Graph.Units[0].Used do
  begin
    if Use.Target < 0 then
      Continue;
    var Names := autofree TDictionary<string, Boolean>.Create;
    Declared(Outlines[Use.Target].Root, Names);
    var IsNamed := IsPackage;
    for var Name in Names.Keys do
      IsNamed := IsNamed or ProgramWords.ContainsKey(Name);
    if IsNamed then
    begin
      Reach(Use.Target);
      Continue;
    end;
    var HasEffect := FileExists(ChangeFileExt(Files[Use.Target], '.form'));
    var Previous := '';
    for var Token in Tokenize(Shell.UnitText(Files[Use.Target])) do
    begin
      if Token.Kind <> tkIdentifier then
        Continue;
      HasEffect := HasEffect or (Token.Lower = 'initialization') or (Token.Lower = 'finalization') or
        (Previous = 'class') and ((Token.Lower = 'constructor') or (Token.Lower = 'destructor'));
      Previous := Token.Lower;
    end;
    { what it uses is used while it is there }
    if HasEffect then
    begin
      Doubtful := Doubtful + [Files[Use.Target]];
      for var Below in Graph.Units[Use.Target].Used do
        Reach(Below.Target);
    end;
  end;
  { a package's own are in its "contains": every word of its text }
  for var I := 1 to Count - 1 do
  begin
    var Name := LowerCase(Graph.Units[I].Name);
    var Last := Copy(Name, LastDelimiter('.', Name) + 1, MaxInt);
    if Words.ContainsKey(Last) or IsPackage and ProgramWords.ContainsKey(Last) then
      Reach(I);
  end;

  var Next := 0;
  while Next < Length(Queue) do
  begin
    for var Use in Graph.Units[Queue[Next]].Used do
      Reach(Use.Target);
    Inc(Next);
  end;

  for var I := 1 to Length(Own) do
    if not Reached[I] and not SameText(Files[I], Main) then
    begin
      Result := Result + [Files[I]];
      if IsListed(Files[I], Doubtful) then
        ADoubtful := ADoubtful + [Files[I]];
    end;
end;

procedure TIdeProject.UnusedUnitsDialog;
begin
  var Doubtful: TArray<string>;
  var Unused := UnusedUnits(Doubtful);
  if Length(Unused) = 0 then
  begin
    Shell.Log(SRes(@SNoUnusedUnits));
    Exit;
  end;

  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectRemoveUnused)), dsMedium);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    for var FileName in Unused do
      List.Items.Add(ExtractRelativePath(IncludeTrailingPathDelimiter(Shell.FFolder), FileName)).Checked :=
        not IsListed(FileName, Doubtful);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;

    for var I := 0 to High(Unused) do
      if List.Items[I].Checked then
        RemoveFileFromProject(Unused[I]);
  finally
    Dialog.Free;
  end;
end;

procedure TIdeProject.LibraryInterfaceDialog;
begin
  var Main := ProjectMainFile;
  if (Main = '') or not FileExists(Main) or not IsLibrarySource(Shell.UnitText(Main)) then
  begin
    Shell.Log(SRes(@SNotALibrary), okWarning);
    Exit;
  end;
  var Units := ProjectUnits;
  var Texts: TArray<string> := nil;
  for var FileName in Units do
    Texts := Texts + [Shell.UnitText(FileName)];
  var Api := autofree TLibraryApi.Create(Main, Shell.UnitText(Main), Units, Texts, ChangeFileExt(ExtractFileName(Main), '.dll'));
  if Length(Api.Routines) = 0 then
  begin
    Shell.Log(SRes(@SNoLibraryExports), okWarning);
    Exit;
  end;

  var Languages: TApiLanguages := [];
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectLibraryInterface)), dsSmall);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    for var Title in [SRes(@SApiPascalUnit), SRes(@SApiCHeader), SRes(@SApiCSharpClass)] do
      List.Items.Add(Title).Checked := True;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    for var I := 0 to List.Items.Count - 1 do
      if List.Items[I].Checked then
        Include(Languages, TApiLanguage(I));
  finally
    Dialog.Free;
  end;

  var Folder := TPath.Combine(Shell.FFolder, 'out\sdk');
  ForceDirectories(Folder);
  for var Item in Api.Files(Languages) do
  begin
    var Target := TPath.Combine(Folder, Item.Name);
    TFile.WriteAllText(Target, Item.Text, TEncoding.UTF8);
    Shell.Log(Target);
    Shell.OpenFile(Target);
  end;
  for var Problem in Api.Problems do
    Shell.Log(Problem, okWarning);
end;

function TIdeProject.ProjectUnits: TArray<string>;
begin
  Result := nil;
  for var FileName in SourceFiles(Shell.FFolder) do
    if SameText(ExtractFileExt(FileName), '.pas') then
      Result := Result + [FileName];
end;

function TIdeProject.ProjectForms: TArray<string>;
begin
  Result := nil;
  for var FileName in SourceFiles(Shell.FFolder) do
    if SameText(ExtractFileExt(FileName), '.form') then
      Result := Result + [FileName];
end;

end.
