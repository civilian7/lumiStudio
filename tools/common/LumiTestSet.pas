unit LumiTestSet;

{ lumi tests with several test projects: the ones in a folder, the ones a change reaches (--changed, --watch) and their
  runs side by side, each a lumi of its own.

  A change is followed by the units' names: from a test program through every uses clause to the files of the repository
  that have that name - more of them than the compiler would take, never fewer. What names cannot tell runs everything:
  a file that is no unit, one that is gone, sources outside the repository. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  TTestProject = record
    { whole, and as it is shown: from the folder asked for }
    Folder, Name: string;
    { not beside another: "parallel": false in its project file, or packages of its own that another may build too }
    IsAlone: Boolean;
    { why it runs; '' it was asked for }
    Why: string;
  end;

  { a file and what tells whether it changed: its size and time }
  TFileStamps = TDictionary<string, string>;

  TTestSetRun = record
    ExitCode: Integer;
    { the answer (lumi tests --json), else what the program said instead }
    Answer: string;
    Milliseconds: Int64;
  end;

  { a project's run has ended; called on the thread that called RunTestProjects }
  TTestSetDone = reference to procedure(const AProject: TTestProject; const ARun: TTestSetRun);

{ the test projects in AFolder and below }
function TestProjectsIn(const AFolder: string): TArray<TTestProject>;

{ the files of ARepository that differ from the commit ASince ('' the last one), new ones among them, whole names.
  AProblem: why git cannot tell }
function ChangedFiles(const ARepository, ASince: string; out AProblem: string): TArray<string>;

{ the files in ARepository a change of which counts: not build output (out), not what begins with a dot }
function StampsOf(const ARepository: string): TFileStamps;
function DifferentFiles(ABefore, AAfter: TFileStamps): TArray<string>;

{ the projects of AProjects that AChanged reaches, each with its reason. AEverything: why all of them run, '' they do not }
function ReachedProjects(const AProjects: TArray<TTestProject>; const ARepository, APlatformDir: string;
  const AChanged: TArray<string>; out AEverything: string): TArray<TTestProject>;

{ lumi tests <project> --json AOptions for each, up to AJobs at once, the ones that must be alone after the others }
procedure RunTestProjects(const AProjects: TArray<TTestProject>; const ALumi: string; const AOptions: TArray<string>;
  AJobs: Integer; const ADone: TTestSetDone);

{ how many at once when nobody says: half the processors, no more than four - each is a compiler too }
function DefaultJobs: Integer;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs, System.Json, Insight.Outline, LumiCi, LumiOrigin, LumiProjectFile, LumiTestScripts, LumiProjectPackages, LumiRun;
{$ENDREGION}

function ProjectJson(const AFolder: string): TJsonObject;
begin
  var Text := autofree TStringList.Create;
  Text.LoadFromFile(ProjectFileOf(AFolder), TEncoding.UTF8);
  Result := ParseJsonObject(Text.Text);
  if Result = nil then
    raise Exception.Create('not a JSON object: ' + ProjectFileOf(AFolder));
end;

function TestProjectsIn(const AFolder: string): TArray<TTestProject>;
begin
  Result := nil;
  var Root := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  for var Found in CiProjectsIn(Root, Root) do
  begin
    if Found.Kind <> cpTests then
      Continue;
    var Item := Default(TTestProject);
    Item.Folder := if Found.Folder = '.' then Root else Root + '\' + Found.Folder.Replace('/', '\');
    Item.Name := if Found.Folder = '.' then Found.Name else Found.Folder.Replace('/', '\');
    var Project := autofree ProjectJson(Item.Folder);
    Item.IsAlone := HasProjectPackages(Project) or ((Project.Types['parallel'] = jdtBool) and not Project.B['parallel']);
    Result := Result + [Item];
  end;
end;

{ ---- what changed ---- }

function ChangedFiles(const ARepository, ASince: string; out AProblem: string): TArray<string>;

  function Ask(const AArguments: TArray<string>; out AAnswer: string): Boolean;
  begin
    AAnswer := '';
    { no lock on the index: somebody may be committing }
    var Arguments: TArray<string> := ['--no-optional-locks', '-c', 'core.quotepath=false'] + AArguments;
    var Output: RawByteString;
    try
      { its warnings (the line ends of a file) are no names: heard only when it fails }
      Result := RunCapture('git', Arguments, ARepository, False, nil, Output) = 0;
      if not Result then
        RunCapture('git', Arguments, ARepository, True, nil, Output);
    except
      on E: EOSError do
      begin
        AAnswer := E.Message;
        Exit(False);
      end;
    end;
    AAnswer := UTF8Decode(Output);
  end;

begin
  Result := nil;
  AProblem := '';
  if GitFolderOf(ARepository) = '' then
  begin
    AProblem := 'there is no Git repository to ask what changed';
    Exit;
  end;

  { since a branch: since the commit this one left it at }
  var Base := 'HEAD';
  var Answer := '';
  if ASince <> '' then
  begin
    if not Ask(['merge-base', ASince, 'HEAD'], Answer) then
      raise Exception.CreateFmt('--changed: no such commit: %s', [ASince]);
    Base := Trim(Answer);
  end
  else if not Ask(['rev-parse', '--verify', '-q', 'HEAD'], Answer) then
  begin
    AProblem := 'the repository has no commit yet';
    Exit;
  end;

  { a file that was renamed is one gone and one new; names between zero bytes: nothing in them is quoted }
  var Names := '';
  if not Ask(['diff', '--name-only', '--no-renames', '-z', Base, '--'], Names) then
  begin
    AProblem := 'git diff: ' + Trim(Names);
    Exit;
  end;
  var New := '';
  if not Ask(['ls-files', '--others', '--exclude-standard', '-z'], New) then
  begin
    AProblem := 'git ls-files: ' + Trim(New);
    Exit;
  end;
  for var Name in (Names + New).Split([#0]) do
    if Name <> '' then
      Result := Result + [ARepository + '\' + Name.Replace('/', '\')];
end;

function StampsOf(const ARepository: string): TFileStamps;

  procedure Look(const AFolder: string; AStamps: TFileStamps);
  begin
    var Found: TSearchRec;
    if FindFirst(AFolder + '\*', faAnyFile, Found) <> 0 then
      Exit;
    try
      repeat
        if Found.Name.StartsWith('.') then
          Continue;
        if (Found.Attr and faDirectory) <> 0 then
        begin
          if not SameText(Found.Name, 'out') and not SameText(Found.Name, 'node_modules') then
            Look(AFolder + '\' + Found.Name, AStamps);
        end
        else
          AStamps.AddOrSetValue(AFolder + '\' + Found.Name, Format('%d %d', [Found.Size, Int64(Found.FindData.ftLastWriteTime)]));
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
  end;

begin
  Result := TFileStamps.Create;
  Look(ARepository, Result);
end;

function DifferentFiles(ABefore, AAfter: TFileStamps): TArray<string>;
begin
  Result := nil;
  for var Item in AAfter do
  begin
    var Stamp := '';
    if not ABefore.TryGetValue(Item.Key, Stamp) or (Stamp <> Item.Value) then
      Result := Result + [Item.Key];
  end;
  for var Name in ABefore.Keys do
    if not AAfter.ContainsKey(Name) then
      Result := Result + [Name];
end;

{ ---- what a change reaches ---- }

type
  { the units of a repository by their names, and what each uses (read when it is asked for, once) }
  TUnitFiles = class
  strict private
    FByName: TObjectDictionary<string, TStringList>;
    FUsed: TDictionary<string, TArray<string>>;
  public
    constructor Create(AFiles: TFileStamps);
    destructor Destroy; override;
    { the files a unit named AName may be: also with a scope before it (Forms: Vcl.Forms) }
    function FilesOf(const AName: string): TStringList;
    function UsedBy(const AFileName: string): TArray<string>;
  end;

function IsUnitFile(const AFileName: string): Boolean;
begin
  var Extension := ExtractFileExt(AFileName);
  Result := SameText(Extension, '.pas') or SameText(Extension, '.pp');
end;

constructor TUnitFiles.Create(AFiles: TFileStamps);
begin
  inherited Create;
  FByName := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  FUsed := TDictionary<string, TArray<string>>.Create;
  for var FileName in AFiles.Keys do
    if IsUnitFile(FileName) then
    begin
      { Vcl.Base.Forms: also as Base.Forms and as Forms }
      var Name := LowerCase(ChangeFileExt(ExtractFileName(FileName), ''));
      while Name <> '' do
      begin
        var Files: TStringList;
        if not FByName.TryGetValue(Name, Files) then
        begin
          Files := TStringList.Create;
          FByName.Add(Name, Files);
        end;
        Files.Add(FileName);
        var Dot := Pos('.', Name);
        Name := if Dot > 0 then Copy(Name, Dot + 1, MaxInt) else '';
      end;
    end;
end;

destructor TUnitFiles.Destroy;
begin
  FUsed.Free;
  FByName.Free;
  inherited Destroy;
end;

function TUnitFiles.FilesOf(const AName: string): TStringList;
begin
  if not FByName.TryGetValue(LowerCase(AName), Result) then
    Result := nil;
end;

function TUnitFiles.UsedBy(const AFileName: string): TArray<string>;
begin
  if FUsed.TryGetValue(LowerCase(AFileName), Result) then
    Exit;
  Result := nil;
  var Text := autofree TStringList.Create;
  Text.LoadFromFile(AFileName, TEncoding.UTF8);
  var Outline := autofree ParseOutline(Text.Text);
  Result := Outline.UsedUnits;
  FUsed.Add(LowerCase(AFileName), Result);
end;

function IsBelow(const AName, AFolder: string): Boolean;
begin
  Result := SameText(Copy(AName + '\', 1, Length(AFolder) + 1), AFolder + '\');
end;

function ReachedProjects(const AProjects: TArray<TTestProject>; const ARepository, APlatformDir: string;
  const AChanged: TArray<string>; out AEverything: string): TArray<TTestProject>;
begin
  Result := nil;
  AEverything := '';
  var Changed := autofree TDictionary<string, Boolean>.Create;
  { a project's script of tests is nobody else's }
  var Scripts := autofree TDictionary<string, string>.Create;
  for var Project in AProjects do
    for var FileName in ProjectTestScripts(Project.Folder) do
      for var ChangedFile in AChanged do
        if SameText(FileName, ChangedFile) then
          Scripts.AddOrSetValue(LowerCase(Project.Folder + '|' + FileName), ExtractFileName(FileName));
  var IsScript := function(const AFileName: string): Boolean
    begin
      Result := False;
      for var Key in Scripts.Keys do
        Result := Result or Key.EndsWith('|' + LowerCase(AFileName));
    end;
  for var FileName in AChanged do
  begin
    if IsScript(FileName) then
      Continue;
    var IsProgramFile := IsProgramFileName(FileName);
    if not IsUnitFile(FileName) and not IsProgramFile then
      AEverything := Format('%s changed: which tests it reaches is not known', [ExtractRelativePath(ARepository + '\', FileName)])
    else if not FileExists(FileName) then
      AEverything := Format('%s is gone: who used it is not known', [ExtractRelativePath(ARepository + '\', FileName)]);
    if AEverything <> '' then
      Exit(AProjects);
    Changed.AddOrSetValue(LowerCase(FileName), True);
  end;
  if Changed.Count + Scripts.Count = 0 then
    Exit;

  var Files := autofree StampsOf(ARepository);
  var Units := autofree TUnitFiles.Create(Files);
  for var Project in AProjects do
  begin
    var Json := autofree ProjectJson(Project.Folder);
    var Item := Project;
    for var Script in Scripts do
      if Script.Key.StartsWith(LowerCase(Project.Folder) + '|') then
        Item.Why := Script.Value + ' changed';

    { sources the repository does not have: nobody told whether they changed }
    if Json.Types['paths'] = jdtArray then
      for var I := 0 to Json.A['paths'].Count - 1 do
      begin
        var Path := ExcludeTrailingPathDelimiter(PathOfProject(Json.A['paths'].S[I], Project.Folder, APlatformDir));
        if not IsBelow(Path, ARepository) then
          Item.Why := 'it has sources outside the repository: ' + Path;
      end;

    { from the program outwards; Before: the file that leads to each }
    var Before := autofree TDictionary<string, string>.Create;
    var Queue := autofree TQueue<string>.Create;
    var Take := procedure(const AFileName, AFrom: string)
      begin
        if not Before.ContainsKey(LowerCase(AFileName)) then
        begin
          Before.Add(LowerCase(AFileName), AFrom);
          Queue.Enqueue(AFileName);
        end;
      end;
    var TakeUnit := procedure(const AName, AFrom: string)
      begin
        var Found := Units.FilesOf(AName);
        if Found <> nil then
          for var FileName in Found do
            Take(FileName, AFrom);
      end;
    var Main := ExpandFileName(Project.Folder + '\' + Json.S['main']);
    Take(Main, '');
    { the units every unit of the project uses }
    if Json.Types['uses'] = jdtArray then
      for var I := 0 to Json.A['uses'].Count - 1 do
        TakeUnit(Json.A['uses'].S[I], Main);
    while (Item.Why = '') and (Queue.Count > 0) do
    begin
      var FileName := Queue.Dequeue;
      if Changed.ContainsKey(LowerCase(FileName)) then
      begin
        { the way there, in units }
        var Way := ChangeFileExt(ExtractFileName(FileName), '');
        var From := Before[LowerCase(FileName)];
        while From <> '' do
        begin
          Way := ChangeFileExt(ExtractFileName(From), '') + ' > ' + Way;
          From := Before[LowerCase(From)];
        end;
        Item.Why := Way + ' changed';
      end
      else if FileExists(FileName) then
        for var Name in Units.UsedBy(FileName) do
          TakeUnit(Name, FileName);
    end;
    if Item.Why <> '' then
      Result := Result + [Item];
  end;
end;

{ ---- the runs ---- }

function DefaultJobs: Integer;
begin
  Result := CPUCount div 2;
  if Result > 4 then
    Result := 4;
  if Result < 1 then
    Result := 1;
end;

type
  TRunQueue = class
  strict private
    FLock: TCriticalSection;
    FNext, FActive: Integer;
    FProjects: TArray<TTestProject>;
    FEnded: TQueue<TPair<Integer, TTestSetRun>>;
  public
    Lumi: string;
    Options: TArray<string>;
    constructor Create(const AProjects: TArray<TTestProject>);
    destructor Destroy; override;
    { a worker: one project after another until there are none }
    procedure Work;
    procedure Start(ACount: Integer);
    { a run that ended; False: none is left }
    function WaitForNext(out AProject: TTestProject; out ARun: TTestSetRun): Boolean;
  end;

  TRunWorker = class(TThread)
  strict private
    FQueue: TRunQueue;
  protected
    procedure Execute; override;
  public
    constructor Create(AQueue: TRunQueue);
  end;

constructor TRunWorker.Create(AQueue: TRunQueue);
begin
  FQueue := AQueue;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TRunWorker.Execute;
begin
  FQueue.Work;
end;

constructor TRunQueue.Create(const AProjects: TArray<TTestProject>);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FEnded := TQueue<TPair<Integer, TTestSetRun>>.Create;
  FProjects := AProjects;
end;

destructor TRunQueue.Destroy;
begin
  FEnded.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TRunQueue.Start(ACount: Integer);
begin
  if ACount > Length(FProjects) then
    ACount := Length(FProjects);
  FActive := ACount;
  for var I := 1 to ACount do
    TRunWorker.Create(Self);
end;

procedure TRunQueue.Work;
begin
  repeat
    FLock.Enter;
    var Index := FNext;
    Inc(FNext);
    FLock.Leave;
    if Index > High(FProjects) then
      Break;

    var Item := Default(TTestSetRun);
    var Started := TThread.GetTickCount64;
    try
      var Arguments: TArray<string> := ['tests', FProjects[Index].Folder, '--json'] + Options;
      { a file that all of them would write: each its own }
      for var I := 0 to High(Arguments) do
        Arguments[I] := Arguments[I].Replace('<number>', IntToStr(Index), []);
      var Output: RawByteString;
      Item.ExitCode := Integer(RunCapture(Lumi, Arguments, '', True, nil, Output));
      Item.Answer := UTF8Decode(Output);
    except
      on E: Exception do
      begin
        Item.ExitCode := -1;
        Item.Answer := E.Message;
      end;
    end;
    Item.Milliseconds := TThread.GetTickCount64 - Started;
    FLock.Enter;
    FEnded.Enqueue(TPair<Integer, TTestSetRun>.Create(Index, Item));
    FLock.Leave;
  until False;
  { the last thing it does with the queue: whoever waits may free it now }
  InterlockedDecrement(FActive);
end;

function TRunQueue.WaitForNext(out AProject: TTestProject; out ARun: TTestSetRun): Boolean;
begin
  repeat
    { asked before the queue is looked at: a worker that has ended has put everything there }
    var IsWorking := FActive > 0;
    FLock.Enter;
    var HasOne := FEnded.Count > 0;
    if HasOne then
    begin
      var Ended := FEnded.Dequeue;
      AProject := FProjects[Ended.Key];
      ARun := Ended.Value;
    end;
    FLock.Leave;
    if HasOne then
      Exit(True);
    if not IsWorking then
      Exit(False);
    Sleep(20);
  until False;
end;

procedure RunTestProjects(const AProjects: TArray<TTestProject>; const ALumi: string; const AOptions: TArray<string>;
  AJobs: Integer; const ADone: TTestSetDone);
begin
  var Together: TArray<TTestProject> := nil;
  var Alone: TArray<TTestProject> := nil;
  for var Item in AProjects do
    if Item.IsAlone then
      Alone := Alone + [Item]
    else
      Together := Together + [Item];

  for var IsAlone in [False, True] do
  begin
    var Queue := autofree TRunQueue.Create(if IsAlone then Alone else Together);
    Queue.Lumi := ALumi;
    Queue.Options := AOptions;
    { the two rounds write files of their own as well }
    for var I := 0 to High(Queue.Options) do
      Queue.Options[I] := Queue.Options[I].Replace('<round>', if IsAlone then 'alone' else 'together', []);
    Queue.Start(if IsAlone or (AJobs < 1) then 1 else AJobs);
    var Project: TTestProject;
    var Ended: TTestSetRun;
    while Queue.WaitForNext(Project, Ended) do
      ADone(Project, Ended);
  end;
end;

end.
