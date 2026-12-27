unit IdeTestRuns;

{ Test programs built and run beside the IDE: a job per project in a thread of its own, what it says handed over as it
  comes. The main thread takes it (TakeNews) from a timer; nothing here touches a control. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  { a test project built and its tests run (or listed) }
  TTestJob = class
  public
    Project: string;
    { Class.Method, Class or Class.Method[2], comma separated; '' all }
    Only: string;
    { the tests asked for (--list), none run }
    IsList: Boolean;
    { nobody asked for it (run on save): a build that fails is only marked }
    IsQuiet: Boolean;
    { not beside another project's }
    IsAlone: Boolean;
    { the state of the sources it runs with, see TIdeTests }
    Generation: Integer;
    { the folders whose sources count (SourcesDigest) }
    Roots: TArray<string>;
    { when its build began }
    Started: TDateTime;
    { the tests it told of, lower case }
    Told: TDictionary<string, Boolean>;
    { it told its own end }
    IsWhole: Boolean;
    IsBuildFailed: Boolean;
    IsCancelled: Boolean;
    constructor Create(const AProject, AOnly: string);
    destructor Destroy; override;
  end;

  TTestNewsKind = (tnSources, tnBuildFailed, tnEvent, tnEnded);

  TTestNews = record
    { nil: the sources looked at without a run }
    Job: TTestJob;
    Kind: TTestNewsKind;
    { the digest, the build's report, the event }
    Text: string;
  end;

  TTestRunner = class
  private
    FWaiting, FRunning: TObjectList<TTestJob>;
    { ended, its last news taken: freed at the next }
    FEnded: TObjectList<TTestJob>;
    FNews: TArray<TTestNews>;
    FLock: TObject;
    FThreads: Integer;
    procedure Post(AJob: TTestJob; AKind: TTestNewsKind; const AText: string);
    procedure Work(AJob: TTestJob);
    procedure StartThread(AJob: TTestJob);
    procedure StartNext;
  public
    constructor Create;
    { stops what runs and waits for it }
    destructor Destroy; override;
    { the job is this object's from here on }
    procedure Start(AJob: TTestJob);
    procedure Cancel;
    function IsBusy: Boolean;
    { what came since the last time; a job stays until the next call }
    function TakeNews: TArray<TTestNews>;
    { the sources looked at beside: news of tnSources without a job }
    procedure LookAtSources(const ARoots: TArray<string>);
  end;

{ what tells one state of the sources under ARoots from another: names, sizes and times of the files a build reads }
function SourcesDigest(const ARoots: TArray<string>): string;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Json, LumiRun, LumiTestRun, LumiTestSet, IdeToolPaths;
{$ENDREGION}

function SourcesDigest(const ARoots: TArray<string>): string;
const
  Sources = '|.pas|.inc|.pp|.fpr|.fpk|.dpr|.dpk|.lpr|.form|.lumiproj|';
begin
  var Sum: UInt64 := 0;
  var Folders := autofree TList<string>.Create;
  Folders.AddRange(ARoots);
  while Folders.Count > 0 do
  begin
    var Folder := IncludeTrailingPathDelimiter(Folders[Folders.Count - 1]);
    Folders.Delete(Folders.Count - 1);
    var Found: TSearchRec;
    if FindFirst(Folder + '*', faAnyFile, Found) <> 0 then
      Continue;
    try
      repeat
        if (Found.Attr and faDirectory) <> 0 then
        begin
          if not Found.Name.StartsWith('.') and not SameText(Found.Name, 'out') and not SameText(Found.Name, 'node_modules') then
            Folders.Add(Folder + Found.Name);
        end
        else if Sources.Contains('|' + ExtractFileExt(Found.Name).ToLower + '|') then
        begin
          { FNV-1a of the file's own, added up: the order does not count }
          var Hash: UInt64 := 14695981039346656037;
          for var Letter in (Folder + Found.Name).ToLower + '|' + IntToStr(Found.Size) + '|' + FloatToStr(Found.TimeStamp, TFormatSettings.Invariant) do
            Hash := (Hash xor Ord(Letter)) * 1099511628211;
          Sum := Sum + Hash;
        end;
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
  end;
  Result := UIntToStr(Sum);
end;

{ ---- a job ---- }

constructor TTestJob.Create(const AProject, AOnly: string);
begin
  inherited Create;
  Project := AProject;
  Only := AOnly;
  Told := TDictionary<string, Boolean>.Create;
end;

destructor TTestJob.Destroy;
begin
  Told.Free;
  inherited Destroy;
end;

{ ---- the runner ---- }

constructor TTestRunner.Create;
begin
  inherited Create;
  FLock := TObject.Create;
  FWaiting := TObjectList<TTestJob>.Create(True);
  FRunning := TObjectList<TTestJob>.Create(False);
  FEnded := TObjectList<TTestJob>.Create(True);
end;

destructor TTestRunner.Destroy;
begin
  Cancel;
  while AtomicCmpExchange(FThreads, 0, 0) > 0 do
    Sleep(10);
  FRunning.OwnsObjects := True;
  FRunning.Free;
  FWaiting.Free;
  FEnded.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TTestRunner.Post(AJob: TTestJob; AKind: TTestNewsKind; const AText: string);
begin
  var News: TTestNews;
  News.Job := AJob;
  News.Kind := AKind;
  News.Text := AText;
  TMonitor.Enter(FLock);
  try
    FNews := FNews + [News];
  finally
    TMonitor.Exit(FLock);
  end;
end;

function TTestRunner.TakeNews: TArray<TTestNews>;
begin
  FEnded.Clear;
  TMonitor.Enter(FLock);
  try
    Result := FNews;
    FNews := nil;
  finally
    TMonitor.Exit(FLock);
  end;
  for var News in Result do
    if (News.Kind = tnEnded) and Assigned(News.Job) then
    begin
      FRunning.Remove(News.Job);
      FEnded.Add(News.Job);
    end;
  StartNext;
end;

function TTestRunner.IsBusy: Boolean;
begin
  Result := (FRunning.Count > 0) or (FWaiting.Count > 0);
end;

procedure TTestRunner.Start(AJob: TTestJob);
begin
  { the same asked for again while it waits: once }
  for var I := FWaiting.Count - 1 downto 0 do
    if SameText(FWaiting[I].Project, AJob.Project) and SameText(FWaiting[I].Only, AJob.Only) and (FWaiting[I].IsList = AJob.IsList) then
      FWaiting.Delete(I);
  FWaiting.Add(AJob);
  StartNext;
end;

procedure TTestRunner.Cancel;
begin
  FWaiting.Clear;
  for var Job in FRunning do
    Job.IsCancelled := True;
end;

procedure TTestRunner.StartNext;
begin
  var Index := 0;
  while Index < FWaiting.Count do
  begin
    if FRunning.Count >= DefaultJobs then
      Exit;
    var Job := FWaiting[Index];
    { its program is one file: not twice at once }
    var CanStart := not Job.IsAlone or (FRunning.Count = 0);
    for var Other in FRunning do
      CanStart := CanStart and not Other.IsAlone and not SameText(Other.Project, Job.Project);
    if not CanStart then
    begin
      Inc(Index);
      Continue;
    end;
    FWaiting.Extract(Job);
    FRunning.Add(Job);
    StartThread(Job);
  end;
end;

procedure TTestRunner.StartThread(AJob: TTestJob);
begin
  AtomicIncrement(FThreads);
  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Work(AJob);
      finally
        AtomicDecrement(FThreads);
      end;
    end);
  Worker.FreeOnTerminate := True;
  Worker.Start;
end;

procedure TTestRunner.LookAtSources(const ARoots: TArray<string>);
begin
  var Roots := Copy(ARoots);
  AtomicIncrement(FThreads);
  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        try
          Post(nil, tnSources, SourcesDigest(Roots));
        except
          { a folder that went while it was read: the next look tells }
          on E: Exception do
            Post(nil, tnSources, '');
        end;
      finally
        AtomicDecrement(FThreads);
      end;
    end);
  Worker.FreeOnTerminate := True;
  Worker.Start;
end;

procedure TTestRunner.Work(AJob: TTestJob);
begin
  try
    try
      Post(AJob, tnSources, SourcesDigest(AJob.Roots));
      AJob.Started := Now;
      var Output: RawByteString;
      RunCapture(LumiExePath, ['build', AJob.Project, '--json'], '', False, nil, Output, 0, nil, '', @AJob.IsCancelled);
      if AJob.IsCancelled then
        Exit;
      var Report := UTF8Decode(Output);
      var Answer := autofree ParseJsonObject(Copy(Report, Max(1, Pos('{', Report)), MaxInt));
      if (Answer = nil) or not Answer.B['ok'] then
      begin
        Post(AJob, tnBuildFailed, Report);
        Exit;
      end;

      var Arguments: TArray<string> := nil;
      if AJob.IsList then
        Arguments := ['--list']
      else if AJob.Only <> '' then
        Arguments := ['--only=' + AJob.Only];
      var Timeout := TestTimeoutOf(AJob.Project);
      var Reader := autofree TTestReader.Create;
      var Stopped := False;
      var ExitCode := RunLines(Answer.S['output'], Arguments, '', Timeout,
        procedure(const ALine: string)
        begin
          var Event := Reader.Feed(ALine);
          if Event <> '' then
            Post(AJob, tnEvent, Event);
        end, Stopped, @AJob.IsCancelled);
      if not AJob.IsCancelled then
        for var Event in Reader.Finish(ExitCode, Stopped, Timeout) do
          Post(AJob, tnEvent, Event);
    except
      on E: Exception do
        Post(AJob, tnBuildFailed, E.Message);
    end;
  finally
    Post(AJob, tnEnded, '');
  end;
end;

end.
