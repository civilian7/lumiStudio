unit Server.Console.Api;

{ What the pages ask for. A change of the server takes its time (its requests end, it starts, it is waited for): it is
  a job of its own thread, and the pages see from the state how far it is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Json,
  Server.Admin,
  Server.Console.Draft;
{$ENDREGION}

type
  { a request that is not served: the status and the text go to the page }
  EApiError = class(Exception)
  public
    Status: Integer;
    constructor Create(AStatus: Integer; const AText: string);
  end;

  TJobWork = reference to procedure(AAdmin: TServerAdmin);

  TConsoleApi = class
  strict private type
    TJob = class(TThread)
    strict private
      FWork: TProc;
    protected
      procedure Execute; override;
    public
      constructor Create(const AWork: TProc);
    end;
    TRouteWork = procedure(const AUser: string; AInput, AAnswer: TJsonObject) of object;
    TRoute = record
      Address: string;
      Work: TRouteWork;
    end;
  strict private
    FConfigFile, FServicesFolder: string;
    FDraft: TConfigDraft;
    { the draft and the job }
    FGuard: TCriticalSection;
    FIsBusy: Boolean;
    FJob: TJob;
    FJobAction: string;
    { counts the jobs: a page tells a report it has shown from a new one }
    FJobNumber: Integer;
    FJobReport: TJsonObject;
    FRoutes: TArray<TRoute>;
    FTitle: string;
    procedure AddRoute(const AAddress: string; AWork: TRouteWork);
    function NewAdmin(const AUser: string): TServerAdmin;
    { the draft as the file is now, unless it has changes }
    procedure RefreshDraft;
    procedure RequireIdle;
    procedure StartJob(const AAction, AUser: string; const AWork: TJobWork);
    procedure RunJob(const AUser: string; const AWork: TJobWork);
    function IncomingFolder: string;
    function IncomingFile(const AName: string): string;

    procedure GetState(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetServices(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetDatabases(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetDraft(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetIncoming(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetLog(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetHistory(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostValues(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostSecret(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostHide(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostPackage(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostDiscard(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostCheck(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostApply(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure GetReleases(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostRelease(const AUser: string; AInput, AAnswer: TJsonObject);
    { a job that changes the configuration's file: not beside changes that wait }
    procedure RequireNoChanges;
    procedure PostRollback(const AUser: string; AInput, AAnswer: TJsonObject);
    procedure PostServer(const AUser: string; AInput, AAnswer: TJsonObject);
  public
    constructor Create(const AConfigFile, AServicesFolder, ATitle: string);
    { waits for the job under way: a change is through or taken back }
    destructor Destroy; override;
    { AInput: the body, or the values of the address after the ?. Raises EApiError }
    procedure Handle(const AMethod, APath, AUser: string; AInput, AAnswer: TJsonObject);
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.DateUtils,
  System.Log,
  Server.Admin.Files,
  Server.Admin.Log,
  Server.Config,
  Server.Releases,
  Server.Secrets;
{$ENDREGION}

const
  Prefix = '/api/';
  LogLines = 300;
  HistoryLines = 100;

constructor EApiError.Create(AStatus: Integer; const AText: string);
begin
  inherited Create(AText);
  Status := AStatus;
end;

constructor TConsoleApi.TJob.Create(const AWork: TProc);
begin
  FWork := AWork;
  inherited Create(False);
end;

procedure TConsoleApi.TJob.Execute;
begin
  FWork();
end;

constructor TConsoleApi.Create(const AConfigFile, AServicesFolder, ATitle: string);
begin
  inherited Create;
  FConfigFile := AConfigFile;
  FServicesFolder := AServicesFolder;
  FTitle := ATitle;
  FGuard := TCriticalSection.Create;
  FDraft := TConfigDraft.Create;
  FJobReport := TJsonObject.Create;

  AddRoute('GET state', GetState);
  AddRoute('GET services', GetServices);
  AddRoute('GET databases', GetDatabases);
  AddRoute('GET draft', GetDraft);
  AddRoute('GET incoming', GetIncoming);
  AddRoute('GET log', GetLog);
  AddRoute('GET history', GetHistory);
  AddRoute('POST draft/values', PostValues);
  AddRoute('POST draft/secret', PostSecret);
  AddRoute('POST draft/hide', PostHide);
  AddRoute('POST draft/package', PostPackage);
  AddRoute('POST draft/discard', PostDiscard);
  AddRoute('POST draft/check', PostCheck);
  AddRoute('POST draft/apply', PostApply);
  AddRoute('GET releases', GetReleases);
  AddRoute('POST release', PostRelease);
  AddRoute('POST rollback', PostRollback);
  AddRoute('POST server', PostServer);
end;

destructor TConsoleApi.Destroy;
begin
  if FJob <> nil then
    FJob.WaitFor;
  FJob.Free;
  FJobReport.Free;
  FDraft.Free;
  FGuard.Free;
  inherited Destroy;
end;

procedure TConsoleApi.AddRoute(const AAddress: string; AWork: TRouteWork);
begin
  var Route: TRoute;
  Route.Address := AAddress;
  Route.Work := AWork;
  FRoutes := FRoutes + [Route];
end;

procedure TConsoleApi.Handle(const AMethod, APath, AUser: string; AInput, AAnswer: TJsonObject);
begin
  if APath.StartsWith(Prefix) then
    for var Route in FRoutes do
      if Route.Address = AMethod + ' ' + APath.Substring(Length(Prefix)) then
        try
          Route.Work(AUser, AInput, AAnswer);
          Exit;
        except
          on E: EApiError do
            raise;
          on E: EDraftError do
            raise EApiError.Create(400, HideSecrets(E.Message));
          { whoever is here is the administrator: they get the reason }
          on E: Exception do
          begin
            TLog.Instance.Error(HideSecrets(Format('%s %s failed: %s: %s', [AMethod, APath, E.ClassName, E.Message])),
              'console');
            raise EApiError.Create(500, HideSecrets(E.Message));
          end;
        end;
  raise EApiError.Create(404, 'there is nothing at this address');
end;

function TConsoleApi.NewAdmin(const AUser: string): TServerAdmin;
begin
  Result := TServerAdmin.Create(FConfigFile, FServicesFolder);
  Result.UserName := AUser;
end;

{ the job }

procedure TConsoleApi.RequireIdle;
begin
  if FIsBusy then
    raise EApiError.Create(409, 'a change is under way');
end;

procedure TConsoleApi.StartJob(const AAction, AUser: string; const AWork: TJobWork);
begin
  FGuard.Enter;
  try
    RequireIdle;
    FIsBusy := True;
    FJobAction := AAction;
    Inc(FJobNumber);
    { the one before has said that it is over: this is short }
    if FJob <> nil then
      FJob.WaitFor;
    FreeAndNil(FJob);
    FJob := TJob.Create(
      procedure
      begin
        RunJob(AUser, AWork);
      end);
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.RunJob(const AUser: string; const AWork: TJobWork);
begin
  var Report := autofree TJsonObject.Create;
  try
    var Admin := autofree NewAdmin(AUser);
    AWork(Admin);
    Report.Assign(Admin.Report);
    if not Report.Contains('result') then
      Report.S['result'] := ResultDone;
  except
    on E: Exception do
    begin
      Report.Clear;
      Report.S['result'] := 'failed';
      Report.A['errors'].Add(HideSecrets(E.Message));
    end;
  end;

  FGuard.Enter;
  try
    FJobReport.Assign(Report);
    FIsBusy := False;
  finally
    FGuard.Leave;
  end;
end;

{ looking }

procedure TConsoleApi.GetState(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Admin := autofree NewAdmin(AUser);
  var Status := autofree Admin.Status;
  Status.Remove('ok');
  AAnswer.O['server'].Assign(Status);
  AAnswer.S['title'] := FTitle;
  AAnswer.S['user'] := AUser;

  FGuard.Enter;
  try
    var Job := AAnswer.O['job'];
    Job.I['number'] := FJobNumber;
    Job.S['action'] := FJobAction;
    Job.B['running'] := FIsBusy;
    if not FIsBusy and (FJobNumber > 0) then
      Job.O['report'].Assign(FJobReport);
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.GetServices(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Admin := autofree NewAdmin(AUser);
  var IsReady: Boolean;
  begin
    var Status := autofree Admin.Status;
    IsReady := Status.O['worker'].B['ready'];
  end;
  { of one that does not run the check knows the routes and the settings }
  var Found := autofree (if IsReady then Admin.RunningServices else Admin.CheckNow(False));
  AAnswer.B['running'] := IsReady;
  for var Key in ['services', 'errors'] do
    AAnswer.A[Key].Assign(Found.A[Key]);
end;

procedure TConsoleApi.GetDatabases(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Admin := autofree NewAdmin(AUser);
  var Found := autofree Admin.Databases;
  AAnswer.Assign(Found);
end;

procedure TConsoleApi.GetLog(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Query := Default(TLogQuery);
  Query.Text := AInput.S['text'];
  Query.Level := AInput.S['level'];
  Query.Count := LogLines;
  try
    if AInput.S['since'] <> '' then
      Query.Since := ParseSince(AInput.S['since']);
  except
    on E: EArgumentException do
      raise EApiError.Create(400, E.Message);
  end;

  var Admin := autofree NewAdmin(AUser);
  var Folder := if Admin.LogFolder = '' then '' else ExpandFileName(Admin.LogFolder);
  AAnswer.S['folder'] := Folder;
  AAnswer.A['lines'];
  if Folder <> '' then
    for var Line in ReadLog(Folder, Query) do
      AAnswer.A['lines'].Add(HideSecrets(Line));
end;

procedure TConsoleApi.GetHistory(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var History := THistory.Create(FConfigFile);
  History.ReadChanges(AAnswer.A['changes'], HistoryLines);
  { an older one than those kept cannot be gone back to }
  for var I := 0 to AAnswer.A['changes'].Count - 1 do
  begin
    var Entry := AAnswer.A['changes'].O[I];
    Entry.B['kept'] := History.Has(Entry.S['before']);
  end;
end;

{ the draft }

procedure TConsoleApi.RefreshDraft;
begin
  if not FDraft.HasChanges then
  begin
    var Admin := autofree NewAdmin('');
    FDraft.Load(Admin.ConfigText);
  end;
end;

procedure TConsoleApi.GetDraft(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RefreshDraft;
    FDraft.WriteTo(AAnswer);
    var Admin := autofree NewAdmin(AUser);
    AAnswer.B['outdated'] := Admin.ConfigText <> FDraft.Before;
  finally
    FGuard.Leave;
  end;

  var Limits := DefaultLimits;
  var Defaults := AAnswer.O['defaultLimits'];
  Defaults.L['bodyBytes'] := Limits.bodyBytes;
  Defaults.L['headerBytes'] := Limits.headerBytes;
  Defaults.I['concurrentRequests'] := Limits.concurrentRequests;
  Defaults.I['readSeconds'] := Limits.readSeconds;
  Defaults.I['commandSeconds'] := Limits.commandSeconds;
  Defaults.I['pageRows'] := Limits.pageRows;
  Defaults.I['drainSeconds'] := Limits.drainSeconds;
end;

function PathOf(AInput: TJsonObject): TArray<string>;
begin
  Result := nil;
  for var I := 0 to AInput.A['path'].Count - 1 do
    Result := Result + [AInput.A['path'].S[I]];
end;

procedure TConsoleApi.PostValues(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RequireIdle;
    RefreshDraft;
    for var I := 0 to AInput.A['values'].Count - 1 do
      FDraft.SetValue(PathOf(AInput.A['values'].O[I]), AInput.A['values'].O[I]);
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.PostSecret(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RequireIdle;
    RefreshDraft;
    FDraft.SetSecret(PathOf(AInput), AInput.S['value']);
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.PostHide(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RequireIdle;
    RefreshDraft;
    FDraft.HideSecret(PathOf(AInput));
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.PostDiscard(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RequireIdle;
    var Admin := autofree NewAdmin(AUser);
    FDraft.Load(Admin.ConfigText);
  finally
    FGuard.Leave;
  end;
end;

{ the folder beside the services, or in the installation, where an administrator lays new packages: a page cannot bring
  one }
function TConsoleApi.IncomingFolder: string;
begin
  Result := TPath.Combine(if IsInstallation(FServicesFolder) then FServicesFolder
    else ExtractFilePath(ExcludeTrailingPathDelimiter(FServicesFolder)), 'incoming');
end;

function TConsoleApi.IncomingFile(const AName: string): string;
begin
  if (AName = '') or (AName <> ExtractFileName(AName)) or AName.Contains(':') or
    not SameText(ExtractFileExt(AName), '.fpl') then
    raise EApiError.Create(400, 'the name of an .fpl file of the incoming folder is needed');
  Result := TPath.Combine(IncomingFolder, AName);
  if not FileExists(Result) then
    raise EApiError.Create(404, Format('%s is not in %s', [AName, IncomingFolder]));
end;

procedure TConsoleApi.GetIncoming(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  AAnswer.S['folder'] := IncomingFolder;
  AAnswer.A['files'];
  if DirectoryExists(IncomingFolder) then
    for var FileName in TDirectory.GetFiles(IncomingFolder, '*.fpl') do
    begin
      var Entry := AAnswer.A['files'].AddObject;
      Entry.S['name'] := ExtractFileName(FileName);
      Entry.L['size'] := TFile.GetSize(FileName);
      Entry.S['time'] := DateToISO8601(TFile.GetLastWriteTime(FileName), False);
    end;
end;

procedure TConsoleApi.PostPackage(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Files := [IncomingFile(AInput.S['file'])];
  for var I := 0 to AInput.A['shared'].Count - 1 do
    Files := Files + [IncomingFile(AInput.A['shared'].S[I])];

  FGuard.Enter;
  try
    RequireIdle;
    RefreshDraft;
    var Admin := autofree NewAdmin(AUser);
    Admin.LookAtPackage(Files[0], Copy(Files, 1, High(Files)));
    AAnswer.Assign(Admin.Report);
    if Admin.ExitCode = ChangeDone then
      FDraft.AddPackage(Files, Admin.Report.A['services']);
  finally
    FGuard.Leave;
  end;
end;

procedure TConsoleApi.PostCheck(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  FGuard.Enter;
  try
    RequireIdle;
    RefreshDraft;
    var Admin := autofree NewAdmin(AUser);
    Admin.CheckDraft(FDraft.Text, FDraft.PackageFiles, AInput.B['databases']);
    AAnswer.Assign(Admin.Report);
  finally
    FGuard.Leave;
  end;
end;

{ changing the server }

procedure TConsoleApi.PostApply(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Text, Before: string;
  var Packages: TArray<string>;
  FGuard.Enter;
  try
    RequireIdle;
    Text := FDraft.Text;
    Before := FDraft.Before;
    Packages := FDraft.PackageFiles;
  finally
    FGuard.Leave;
  end;

  StartJob('apply', AUser,
    procedure(AAdmin: TServerAdmin)
    begin
      AAdmin.ApplyDraft(Text, Before, Packages);
      if AAdmin.ExitCode <> ChangeDone then
        Exit;
      for var FileName in Packages do
        System.SysUtils.DeleteFile(FileName);
      FGuard.Enter;
      try
        FDraft.Load(AAdmin.ConfigText);
      finally
        FGuard.Leave;
      end;
    end);
end;

procedure TConsoleApi.RequireNoChanges;
begin
  FGuard.Enter;
  try
    RefreshDraft;
    if FDraft.HasChanges then
      raise EApiError.Create(409, 'there are changes that are not applied');
  finally
    FGuard.Leave;
  end;
end;

{ none for a server without }
procedure TConsoleApi.GetReleases(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  AAnswer.A['releases'];
  if not IsInstallation(FServicesFolder) then
    Exit;
  var Admin := autofree NewAdmin(AUser);
  var Found := autofree Admin.Releases;
  AAnswer.Assign(Found);
end;

procedure TConsoleApi.PostRelease(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  RequireNoChanges;
  var Name := AInput.S['name'];
  StartJob('release', AUser,
    procedure(AAdmin: TServerAdmin)
    begin
      AAdmin.UseRelease(Name);
    end);
end;

procedure TConsoleApi.PostRollback(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  RequireNoChanges;
  var Stamp := AInput.S['time'];
  StartJob('rollback', AUser,
    procedure(AAdmin: TServerAdmin)
    begin
      AAdmin.Rollback(Stamp);
    end);
end;

procedure TConsoleApi.PostServer(const AUser: string; AInput, AAnswer: TJsonObject);
begin
  var Action := AInput.S['action'];
  if (Action <> 'start') and (Action <> 'stop') and (Action <> 'restart') then
    raise EApiError.Create(400, '"action" is start, stop or restart');
  StartJob(Action, AUser,
    procedure(AAdmin: TServerAdmin)
    begin
      if Action = 'start' then
        AAdmin.Start
      else if Action = 'stop' then
        AAdmin.Stop
      else
        AAdmin.Restart;
    end);
end;

end.
