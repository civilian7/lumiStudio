unit LumiCiRun;

(* lumi ci run: one commit of a repository built, tested and packaged without anybody there - by the Task Scheduler, a
  build server or by hand. The commit is cloned into a folder of its own, so what is being worked on in the repository
  is neither built nor touched. Each step is a command a user can type (lumi build, tests, package), in a process of its
  own: one that fails or hangs is told in the result, and the others go on.

    <out>\<date>-<time>-<commit>\
      result.json    what was built and how each step went
      logs\          what each step wrote
      artifacts\     the installers, a service's release, the tests' results (JUnit)

  The clone is deleted at the end. What cannot be - a program of a test still runs - is a warning, and the next run
  deletes it, as it does with what a run that was cut off left.

  Building runs what is in the repository (build events, tests): only what one trusts. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { the run cannot begin: no repository, no such commit, no project }
  ECiRun = class(Exception);

  TCiStep = record
    { the project's folder in the repository; build, tests or package }
    Project, Kind: string;
    Ok: Boolean;
    { it said nothing for the time it was given }
    Stopped: Boolean;
    Seconds: Integer;
    Errors, Warnings: Integer;
    { the first error; '' none }
    Message: string;
    { from the run's folder }
    Log: string;
  end;

  TCiRunOptions = record
    { in the repository; the projects in it and below are built }
    Folder: string;
    { a commit, a tag, a branch; '' the one checked out. With Fetch a branch is the server's }
    Commit: string;
    { git fetch first; Commit '' is then what the current branch follows }
    Fetch: Boolean;
    { nothing is done when the commit has a run that went well }
    OnlyNew: Boolean;
    { package the projects whose installer is signed too: the certificate has to be usable with nobody there }
    Sign: Boolean;
    { where the runs go; '' out\ci in Folder }
    OutFolder: string;
    { runs kept, this one among them; 0 all }
    Keep: Integer;
    { how long a step may say nothing }
    TimeoutMinutes: Integer;
    { the lumi that builds, and its version for the result }
    LumiFile, LumiVersion: string;
    { a service can be built here }
    HasServer: Boolean;
    OnSay: TProc<string>;
  end;

  TCiRunResult = record
    Ok: Boolean;
    { OnlyNew, and the commit was built before: RunFolder is that run's }
    IsOld: Boolean;
    Commit, Subject: string;
    RunFolder: string;
    Steps: TArray<TCiStep>;
    { from the run's folder }
    Artifacts: TArray<string>;
    { what could not be deleted }
    Warnings: TArray<string>;
  end;

function RunCi(const AOptions: TCiRunOptions): TCiRunResult;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.DateUtils, System.IOUtils, System.Json, Winapi.Windows, LumiCi, LumiOrigin, LumiRun;
{$ENDREGION}

const
  ResultFile = 'result.json';
  { open while the run is at work, so that another knows one that was cut off }
  RunningFile = 'running';

type
  TCiRunner = class
  strict private
    FOptions: TCiRunOptions;
    FRepository: string;
    FResult: TCiRunResult;
    FStarted: TDateTime;
    FSource: string;
    FRunning: TFileStream;
    procedure AddArtifacts(const AProject: TCiProject);
    procedure BuildProject(const AProject: TCiProject);
    procedure Clone;
    procedure DeleteLeftovers;
    procedure DeleteOldRuns;
    function FindCommit: string;
    function FindRunOf(const ACommit: string): string;
    function Git(const AFolder: string; const AArguments: array of string): string;
    procedure MakeRunFolder;
    function RunStep(const AProject: TCiProject; const AKind: string; const AArguments: array of string): Boolean;
    procedure Say(const AText: string);
    procedure TryDelete(const AFolder: string);
    procedure WriteResult;
  public
    constructor Create(const AOptions: TCiRunOptions);
    function Run: TCiRunResult;
  end;

function UtcNow: TDateTime;
begin
  Result := TTimeZone.Local.ToUniversalTime(Now);
end;

{ git's files are read-only: made writable, or they stay }
procedure DeleteFolder(const AFolder: string);
begin
  for var FileName in TDirectory.GetFiles(AFolder, '*', TSearchOption.soAllDirectories) do
    SetFileAttributes(PChar(FileName), FILE_ATTRIBUTE_NORMAL);
  TDirectory.Delete(AFolder, True);
end;

constructor TCiRunner.Create(const AOptions: TCiRunOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FOptions.Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AOptions.Folder));
  if FOptions.OutFolder = '' then
    FOptions.OutFolder := FOptions.Folder + '\out\ci';
  FOptions.OutFolder := IncludeTrailingPathDelimiter(ExpandFileName(FOptions.OutFolder));
end;

{ a scanner or a program that is just ending may have a file open: tried for five seconds. What stays is told, not
  passed over: a clone each night fills a disk }
procedure TCiRunner.TryDelete(const AFolder: string);
begin
  for var I := 1 to 10 do
    try
      if DirectoryExists(AFolder) then
        DeleteFolder(AFolder);
      Exit;
    except
      on E: Exception do
        if I = 10 then
          FResult.Warnings := FResult.Warnings + [Format('not deleted, the next run tries again: %s (%s)', [AFolder, E.Message])]
        else
          Sleep(500);
    end;
end;

{ clones that could not be deleted, and runs that were cut off (the computer went down): these have no result, and
  nobody has their file open }
procedure TCiRunner.DeleteLeftovers;
begin
  if not DirectoryExists(FOptions.OutFolder) then
    Exit;
  for var Folder in TDirectory.GetDirectories(FOptions.OutFolder, '????????-??????-????????') do
    if FileExists(Folder + '\' + ResultFile) then
      TryDelete(Folder + '\source')
    else if FileExists(Folder + '\' + RunningFile) and System.SysUtils.DeleteFile(Folder + '\' + RunningFile) then
      TryDelete(Folder);
end;

procedure TCiRunner.Say(const AText: string);
begin
  if Assigned(FOptions.OnSay) then
    FOptions.OnSay(AText);
end;

function TCiRunner.Git(const AFolder: string; const AArguments: array of string): string;
begin
  var Arguments: TArray<string> := ['-c', 'core.quotepath=false', '-c', 'core.longpaths=true'];
  for var Argument in AArguments do
    Arguments := Arguments + [Argument];
  var Output: RawByteString;
  var Stopped := False;
  var Code := RunCapture('git', Arguments, AFolder, True, nil, Output, Cardinal(FOptions.TimeoutMinutes) * 60000, @Stopped);
  SetCodePage(Output, CP_UTF8, False);
  Result := UTF8ToString(Output).Trim;
  if Stopped then
    raise ECiRun.CreateFmt('git %s said nothing for %d minutes', [AArguments[0], FOptions.TimeoutMinutes]);
  if Code <> 0 then
    raise ECiRun.CreateFmt('git %s: %s', [AArguments[0], Result]);
end;

function TCiRunner.FindCommit: string;
begin
  var Wanted := FOptions.Commit;
  if FOptions.Fetch then
  begin
    Say('  fetch');
    Git(FRepository, ['fetch', '--quiet', '--tags']);
    if Wanted = '' then
      Wanted := '@{upstream}'
    else
    begin
      { a branch as the server has it, not as it was here }
      var Remote := 'refs/remotes/origin/' + Wanted;
      if Git(FRepository, ['for-each-ref', '--format=%(refname)', Remote]) = Remote then
        Wanted := Remote;
    end;
  end;
  if Wanted = '' then
    Wanted := 'HEAD';
  { a name that begins with - would be an option }
  Result := Git(FRepository, ['rev-parse', '--verify', '--quiet', '--end-of-options', Wanted + '^{commit}']);
end;

{ the newest run of the commit that went well; '' none }
function TCiRunner.FindRunOf(const ACommit: string): string;
begin
  Result := '';
  if not DirectoryExists(FOptions.OutFolder) then
    Exit;
  for var Folder in TDirectory.GetDirectories(FOptions.OutFolder) do
  begin
    var FileName := Folder + '\' + ResultFile;
    if not FileExists(FileName) or not Folder.EndsWith('-' + Copy(ACommit, 1, 8)) then
      Continue;
    var Saved := autofree ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
    if Assigned(Saved) and (Saved.S['commit'] = ACommit) and Saved.B['ok'] and (CompareText(Folder, Result) > 0) then
      Result := Folder;
  end;
end;

procedure TCiRunner.MakeRunFolder;
begin
  var Name := FOptions.OutFolder + FormatDateTime('yyyymmdd"-"hhnnss', FStarted) + '-' + Copy(FResult.Commit, 1, 8);
  if DirectoryExists(Name) then
    raise ECiRun.Create('a run of this commit began in this second: ' + Name);
  ForceDirectories(Name);
  FRunning := TFileStream.Create(Name + '\' + RunningFile, fmCreate or fmShareExclusive);
  ForceDirectories(Name + '\logs');
  ForceDirectories(Name + '\artifacts');
  FResult.RunFolder := Name;
end;

procedure TCiRunner.Clone;
begin
  { the objects stay in the repository (--shared): only the files are written }
  Git(FRepository, ['clone', '--quiet', '--shared', '--no-checkout', '--', FRepository, FSource]);
  Git(FSource, ['checkout', '--quiet', '--detach', FResult.Commit]);
  if FileExists(FSource + '\.gitmodules') then
    raise ECiRun.Create('the repository has submodules: lumi ci run does not fetch them');
end;

function TCiRunner.RunStep(const AProject: TCiProject; const AKind: string; const AArguments: array of string): Boolean;
begin
  var Step := Default(TCiStep);
  Step.Project := AProject.Folder;
  Step.Kind := AKind;
  Step.Log := Format('logs\%.2d-%s-%s.log', [Length(FResult.Steps) + 1, AKind, AProject.Name]);
  Say(Format('  %-8s %s', [AKind, AProject.Folder]));

  var Arguments: TArray<string> := [AKind, IncludeTrailingPathDelimiter(FSource) + AProject.Folder.Replace('/', '\'), '--json'];
  for var Argument in AArguments do
    Arguments := Arguments + [Argument];
  var Began := GetTickCount64;
  var Output: RawByteString := '';
  try
    Step.Ok := RunCapture(FOptions.LumiFile, Arguments, FSource, True, nil, Output, Cardinal(FOptions.TimeoutMinutes) * 60000,
      @Step.Stopped) = 0;
  except
    on E: EOSError do
      Step.Message := E.Message;
  end;
  Step.Seconds := (GetTickCount64 - Began) div 1000;
  if Step.Stopped then
  begin
    Step.Ok := False;
    Step.Message := Format('stopped: it said nothing for %d minutes', [FOptions.TimeoutMinutes]);
  end;
  SetCodePage(Output, CP_UTF8, False);
  var Text := UTF8ToString(Output);
  TFile.WriteAllBytes(FResult.RunFolder + '\' + Step.Log, TEncoding.UTF8.GetBytes(Text));

  { the last line is lumi's answer }
  var Lines := Text.Trim.Split([#10]);
  var Answer := autofree ParseJsonObject(if Length(Lines) > 0 then Lines[High(Lines)].Trim else '');
  if Assigned(Answer) and (Answer.Types['diagnostics'] = jdtArray) then
    for var I := 0 to Answer.A['diagnostics'].Count - 1 do
    begin
      var Diagnostic := Answer.A['diagnostics'].O[I];
      if Diagnostic.S['severity'] = 'warning' then
        Inc(Step.Warnings)
      else if Diagnostic.S['severity'] = 'error' then
      begin
        Inc(Step.Errors);
        if Step.Message = '' then
          Step.Message := Format('%s(%d,%d) %s: %s', [Diagnostic.S['file'].Replace(FSource + '\', '', [rfIgnoreCase]), Diagnostic.I['line'],
            Diagnostic.I['column'], Diagnostic.S['code'], Diagnostic.S['message']]);
      end;
    end;
  if not Step.Ok and (Step.Message = '') then
    Step.Message := 'failed: see its log';
  if not Step.Ok then
    Say('           FAILED ' + Step.Message);
  FResult.Steps := FResult.Steps + [Step];
  Result := Step.Ok;
end;

{ what lumi package made }
procedure TCiRunner.AddArtifacts(const AProject: TCiProject);

  procedure Take(const AFile, AName: string);
  begin
    var Target := FResult.RunFolder + '\' + AName;
    ForceDirectories(ExtractFilePath(Target));
    TFile.Copy(AFile, Target, True);
  end;

begin
  var Folder := IncludeTrailingPathDelimiter(FSource) + AProject.Folder.Replace('/', '\') + '\out\';
  { two projects may have one name }
  var Name := 'artifacts\' + (if AProject.Folder = '.' then AProject.Name else AProject.Folder.Replace('/', '-'));
  if AProject.Kind = cpService then
  begin
    for var FileName in TDirectory.GetFiles(Folder + 'dist', '*', TSearchOption.soAllDirectories) do
      Take(FileName, Name + FileName.Substring(Length(Folder + 'dist')));
    FResult.Artifacts := FResult.Artifacts + [Name];
  end
  else
    for var FileName in TDirectory.GetFiles(Folder + 'installer', '*.exe') do
    begin
      Take(FileName, Name + '\' + ExtractFileName(FileName));
      FResult.Artifacts := FResult.Artifacts + [Name + '\' + ExtractFileName(FileName)];
    end;
end;

procedure TCiRunner.BuildProject(const AProject: TCiProject);
begin
  if AProject.Kind = cpTests then
  begin
    var Report := Format('artifacts\tests\%s.xml', [if AProject.Folder = '.' then AProject.Name else AProject.Folder.Replace('/', '-')]);
    ForceDirectories(FResult.RunFolder + '\artifacts\tests');
    RunStep(AProject, 'tests', ['--junit=' + FResult.RunFolder + '\' + Report]);
    if FileExists(FResult.RunFolder + '\' + Report) then
      FResult.Artifacts := FResult.Artifacts + [Report];
    Exit;
  end;

  if (AProject.Kind = cpService) and not FOptions.HasServer then
  begin
    Say('  left out ' + AProject.Folder + ': a service needs lumiServer, which is not in this platform');
    Exit;
  end;
  if not RunStep(AProject, 'build', []) then
    Exit;
  if (AProject.Kind = cpProgram) and not AProject.Installable then
    Exit;
  if AProject.Signs and not FOptions.Sign then
  begin
    Say('  not packaged ' + AProject.Folder + ': its installer is signed (--sign)');
    Exit;
  end;
  if RunStep(AProject, 'package', []) then
    AddArtifacts(AProject);
end;

procedure TCiRunner.WriteResult;
begin
  var Document := autofree JsonObjectOf(['ok', FResult.Ok, 'commit', FResult.Commit, 'subject', FResult.Subject,
    'repository', FRepository, 'started', DateToISO8601(FStarted, True), 'finished', DateToISO8601(UtcNow, True),
    'lumi', FOptions.LumiVersion]);
  var Steps := Document.A['steps'];
  for var Step in FResult.Steps do
    Steps.Add(JsonObjectOf(['project', Step.Project, 'step', Step.Kind, 'ok', Step.Ok, 'stopped', Step.Stopped, 'seconds', Step.Seconds,
      'errors', Step.Errors, 'warnings', Step.Warnings, 'message', Step.Message, 'log', Step.Log.Replace('\', '/')]));
  var Artifacts := Document.A['artifacts'];
  for var Artifact in FResult.Artifacts do
    Artifacts.Add(Artifact.Replace('\', '/'));
  var Warnings := Document.A['warnings'];
  for var Warning in FResult.Warnings do
    Warnings.Add(Warning);
  { whole or not at all: another run looks for it }
  var FileName := FResult.RunFolder + '\' + ResultFile;
  TFile.WriteAllBytes(FileName + '.new', TEncoding.UTF8.GetBytes(Document.ToJSON(False)));
  TFile.Move(FileName + '.new', FileName);
end;

{ the oldest finished runs go, this one (which has no result yet) counted; one that has none may be at work }
procedure TCiRunner.DeleteOldRuns;
begin
  if FOptions.Keep <= 0 then
    Exit;
  var Runs := autofree TStringList.Create;
  for var Folder in TDirectory.GetDirectories(FOptions.OutFolder, '????????-??????-????????') do
    if FileExists(Folder + '\' + ResultFile) then
      Runs.Add(Folder);
  Runs.Sort;
  for var I := 0 to Runs.Count - FOptions.Keep do
    TryDelete(Runs[I]);
end;

function TCiRunner.Run: TCiRunResult;
begin
  FResult := Default(TCiRunResult);
  FRepository := GitFolderOf(FOptions.Folder);
  if FRepository = '' then
    raise ECiRun.Create('not in a git repository: ' + FOptions.Folder);
  { nobody is there to answer }
  SetEnvironmentVariable('GIT_TERMINAL_PROMPT', '0');
  SetEnvironmentVariable('GCM_INTERACTIVE', 'never');

  FResult.Commit := FindCommit;
  FResult.Subject := Git(FRepository, ['log', '-1', '--format=%s', FResult.Commit]);
  Say('  commit ' + Copy(FResult.Commit, 1, 8) + ' ' + FResult.Subject);
  if FOptions.OnlyNew then
  begin
    var Earlier := FindRunOf(FResult.Commit);
    if Earlier <> '' then
    begin
      FResult.Ok := True;
      FResult.IsOld := True;
      FResult.RunFolder := Earlier;
      Exit(FResult);
    end;
  end;

  FStarted := UtcNow;
  DeleteLeftovers;
  MakeRunFolder;
  FSource := FResult.RunFolder + '\source';
  try
    Clone;
    var Below := FOptions.Folder.Substring(Length(FRepository));
    if not DirectoryExists(FSource + Below) then
      raise ECiRun.CreateFmt('the commit has no folder %s', [Below.TrimLeft(['\'])]);
    for var Project in CiProjectsIn(FSource + Below, FSource) do
      BuildProject(Project);
    if Length(FResult.Steps) = 0 then
      raise ECiRun.Create('the commit has no project to build in ' + FOptions.Folder);
    FResult.Ok := True;
    for var Step in FResult.Steps do
      FResult.Ok := FResult.Ok and Step.Ok;
    TryDelete(FSource);
    DeleteOldRuns;
    { last: the warnings of the two are in it }
    WriteResult;
  finally
    FreeAndNil(FRunning);
    if FileExists(FResult.RunFolder + '\' + ResultFile) then
      System.SysUtils.DeleteFile(FResult.RunFolder + '\' + RunningFile)
    else
      { it did not begin: nothing to keep }
      TryDelete(FResult.RunFolder);
  end;
  Result := FResult;
end;

function RunCi(const AOptions: TCiRunOptions): TCiRunResult;
begin
  var Runner := autofree TCiRunner.Create(AOptions);
  Result := Runner.Run;
end;

end.
