unit Server.Supervisor;

{ The process that stays: it runs the server in a worker of its own, starts it again when it dies and stops it with its
  requests answered. None of the services' code is in here. It is asked over its pipe (Server.Control): status,
  services, databases, start, stop, restart, and check and describe for whoever changes the configuration. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Json,
  Server.Control,
  Server.WorkerProcess;
{$ENDREGION}

const
  { beside the configuration: "enabled": false leaves the console out, the rest is the console's own }
  ConsoleSettingsFile = 'console.json';

type
  { the administration's web pages, which are in a package of their own: a server without it has none }
  TSupervisorConsole = class
  public
    { AServicesFolder: the installation for a server with releases }
    constructor Create(const AConfigFile, AServicesFolder: string); virtual;
    { an address that lets AUser in, once and soon }
    function NewAddress(const AUser: string): string; virtual; abstract;
  end;
  TSupervisorConsoleClass = class of TSupervisorConsole;
  { loads that package; '' or what is wrong }
  TConsoleLoad = reference to function: string;

  TSupervisor = class
  strict private
    FConsole: TSupervisorConsole;
    { no worker is started any more }
    FIsEnding: Boolean;
    FConfigFile, FLogFolder, FServicesFolder: string;
    { the folder of the releases, '' for a server without; the one that was started last, its program }
    FInstallation, FRelease, FProgram: string;
    FControl: TControlServer;
    { what the pipe's threads and the loop share }
    FGuard: TCriticalSection;
    FChanged: TEvent;
    FIsWanted, FRestartAsked: Boolean;
    FStopping: Boolean;
    FWorkerId: Cardinal;
    FNextStart: UInt64;
    FHasEnded: Boolean;
    FLastExit, FRestarts: Integer;
    { the loop's alone }
    FFailures: Integer;
    FWorker: TWorkerProcess;
    FOnProgress: TProc;
    procedure Answer(const ACommand: string; AQuestion, AAnswer: TJsonObject);
    { the check of a configuration or a package that is to come, as the server would find it }
    procedure Inspect(const ACommand: string; AQuestion, AAnswer: TJsonObject);
    procedure WriteStatus(AAnswer: TJsonObject);
    { the worker's own answer into AAnswer; False when it gives none }
    function AskWorker(const ACommand: string; AAnswer: TJsonObject; ATimeoutMs: Cardinal = 1000): Boolean;
    { what current.txt names is what runs from here on; raises when that is not in order }
    procedure ChooseRelease;
    { its services folder; the pipe's threads ask while the loop chooses }
    function Services: string;
    procedure DelayStart(ASeconds: Integer);
    { what the pipe asked for }
    procedure ReadWishes(out AMustStop, AMayStart: Boolean);
    procedure StartWorker;
    procedure StopWorker;
    procedure WorkerEnded(AWasStopped: Boolean);
    procedure WaitForChange;
  public
    { AServicesFolder may be an installation with releases (Server.Releases): the services are the release's then. Raises
      when the configuration already has a supervisor }
    constructor Create(const AConfigFile, AServicesFolder, ALogFolder: string);
    destructor Destroy; override;
    { without a console the server runs all the same: the log says why }
    procedure OpenConsole(const ALoad: TConsoleLoad);
    { until Server.StopSignal asks for the stop; the worker is stopped then }
    procedure Run;
    { while a stop is under way, a few times a second }
    property OnProgress: TProc read FOnProgress write FOnProgress;
  end;

{ the log folder of a configuration, which may be broken: that is when the log is needed. ADefault: when it names none
  or cannot be read; both relative to the configuration, '' for none }
function LogFolderOf(const AConfigFile, ADefault: string): string;

{ the supervisor in a console window, until Ctrl+C. 0, or 1 when it did not start }
function RunSupervisor(const AConfigFile, AServicesFolder: string; const ALoadConsole: TConsoleLoad): Integer;

{ in the initialization of the console's package }
procedure RegisterConsole(AClass: TSupervisorConsoleClass);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Log,
  Winapi.Windows,
  Server.Inspection,
  Server.Log,
  Server.Releases,
  Server.Secrets,
  Server.StopSignal;
{$ENDREGION}

const
  LogTag = 'supervisor';
  { past the worker's own drainSeconds: its last answers leave, its services are freed }
  GraceSeconds = 15;
  StopAnswerMs = 10000;
  { a worker that lived as long starts at once when it dies }
  HealthySeconds = 60;
  LongestDelaySeconds = 60;

function LogFolderOf(const AConfigFile, ADefault: string): string;
begin
  Result := ADefault;
  try
    var Root := autofree TJsonBaseObject.Parse(TFile.ReadAllText(AConfigFile, TEncoding.UTF8));
    if (Root is TJsonObject) and TJsonObject(Root).Contains('log') then
    begin
      var Named := TJsonObject(Root).O['log'].S['folder'];
      if Named <> '' then
        Result := Named;
    end;
  except
    { the worker says what is wrong with it }
    on Exception do
      Result := ADefault;
  end;
  if Result <> '' then
    Result := TPath.Combine(ExtractFilePath(AConfigFile), Result);
end;

var
  ConsoleClass: TSupervisorConsoleClass = nil;

procedure RegisterConsole(AClass: TSupervisorConsoleClass);
begin
  ConsoleClass := AClass;
end;

constructor TSupervisorConsole.Create(const AConfigFile, AServicesFolder: string);
begin
  inherited Create;
end;

{ one that cannot be read turns nothing off: the console says what is wrong with it }
function IsConsoleWanted(const AConfigFile: string): Boolean;
begin
  Result := True;
  var FileName := ExtractFilePath(AConfigFile) + ConsoleSettingsFile;
  if FileExists(FileName) then
    try
      var Root := autofree TJsonBaseObject.Parse(TFile.ReadAllText(FileName, TEncoding.UTF8));
      Result := not (Root is TJsonObject) or not TJsonObject(Root).Contains('enabled') or
        TJsonObject(Root).B['enabled'];
    except
      on Exception do
        Result := True;
    end;
end;

constructor TSupervisor.Create(const AConfigFile, AServicesFolder, ALogFolder: string);
begin
  inherited Create;
  FConfigFile := AConfigFile;
  FServicesFolder := AServicesFolder;
  FProgram := ParamStr(0);
  if IsInstallation(AServicesFolder) then
  begin
    FInstallation := AServicesFolder;
    { one that is not in order is told when it is to start }
    FServicesFolder := TPath.Combine(ReleaseFolder(FInstallation, CurrentRelease(FInstallation)), ReleaseServices);
  end;
  FLogFolder := ALogFolder;
  FIsWanted := True;
  FGuard := TCriticalSection.Create;
  FChanged := TEvent.Create(nil, False, False, '');
  try
    FControl := TControlServer.Create(SupervisorPipe(FConfigFile),
      procedure(const ACommand: string; AQuestion, AAnswer: TJsonObject)
      begin
        Answer(ACommand, AQuestion, AAnswer);
      end);
  except
    on E: Exception do
      raise Exception.CreateFmt('%s has a supervisor already, or its pipe cannot be made: %s', [FConfigFile,
        E.Message]);
  end;
end;

destructor TSupervisor.Destroy;
begin
  { it asks over the pipe until its last change is through }
  FConsole.Free;
  FControl.Free;
  FWorker.Free;
  FChanged.Free;
  FGuard.Free;
  inherited Destroy;
end;

procedure TSupervisor.OpenConsole(const ALoad: TConsoleLoad);
begin
  if not Assigned(ALoad) or not IsConsoleWanted(FConfigFile) then
    Exit;
  try
    var Fault := ALoad();
    if Fault <> '' then
      raise Exception.Create(Fault);
    if ConsoleClass <> nil then
      FConsole := ConsoleClass.Create(FConfigFile, if FInstallation <> '' then FInstallation else Services);
  except
    on E: Exception do
      TLog.Instance.Error('there is no console: ' + E.Message, LogTag);
  end;
end;

{ the pipe }

function TSupervisor.AskWorker(const ACommand: string; AAnswer: TJsonObject; ATimeoutMs: Cardinal): Boolean;
begin
  Result := False;
  var WorkerId: Cardinal;
  FGuard.Enter;
  try
    WorkerId := FWorkerId;
  finally
    FGuard.Leave;
  end;
  if WorkerId = 0 then
    Exit;

  { one that is still starting has no pipe }
  var Given := autofree AskControl(WorkerPipe(FConfigFile, WorkerId), ACommand, ATimeoutMs);
  Result := (Given <> nil) and Given.B['ok'];
  if Result then
    AAnswer.Assign(Given);
end;

procedure TSupervisor.WriteStatus(AAnswer: TJsonObject);
begin
  var Worker := autofree TJsonObject.Create;
  var HasAnswer := AskWorker('status', Worker);

  FGuard.Enter;
  try
    AAnswer.S['state'] := if FStopping then 'stopping'
      else if FWorkerId = 0 then (if FIsWanted and not FIsEnding then 'waiting' else 'stopped')
      else if HasAnswer then 'running'
      else 'starting';
    AAnswer.L['processId'] := GetCurrentProcessId;
    AAnswer.S['config'] := FConfigFile;
    AAnswer.S['services'] := FServicesFolder;
    if FInstallation <> '' then
    begin
      AAnswer.S['installation'] := FInstallation;
      AAnswer.S['release'] := FRelease;
    end;
    AAnswer.S['log'] := FLogFolder;
    AAnswer.I['restarts'] := FRestarts;
    if FHasEnded then
      AAnswer.I['lastExitCode'] := FLastExit;
    if (FWorkerId = 0) and FIsWanted then
      AAnswer.L['nextStartMs'] := if FNextStart > GetTickCount64 then Int64(FNextStart - GetTickCount64) else 0;
  finally
    FGuard.Leave;
  end;
  if HasAnswer then
  begin
    Worker.Remove('ok');
    AAnswer.O['worker'].Assign(Worker);
  end;
end;

procedure TSupervisor.Inspect(const ACommand: string; AQuestion, AAnswer: TJsonObject);
begin
  { only what is beside its own files: a name, and the services folder that runs or the one to come }
  var FileName := AQuestion.S['file'];
  if (FileName = '') or (FileName <> ExtractFileName(FileName)) or FileName.Contains(':') then
    raise EArgumentException.Create('"file" must be a name without a path');
  var Folder := ExcludeTrailingPathDelimiter(Services) + (if AQuestion.B['next'] then NextFolder else '');
  var ProgramFile := '';
  if FInstallation <> '' then
  begin
    { a release is looked at by its own program }
    var Name := AQuestion.S['release'];
    var Release := ReleaseFolder(FInstallation, if Name <> '' then Name else CurrentRelease(FInstallation));
    ProgramFile := TPath.Combine(Release, ServerProgram);
    Folder := TPath.Combine(Release, ReleaseServices);
  end;

  var Report := autofree (if ACommand = 'describe' then
    InspectPackage(TPath.Combine(Folder, FileName), Folder, ProgramFile)
    else InspectConfig(TPath.Combine(ExtractFilePath(FConfigFile), FileName), Folder, AQuestion.B['databases'],
      ProgramFile));
  AAnswer.O['report'].Assign(Report);
end;

procedure TSupervisor.Answer(const ACommand: string; AQuestion, AAnswer: TJsonObject);
begin
  if ACommand = 'status' then
    WriteStatus(AAnswer)
  else if (ACommand = 'services') or (ACommand = 'databases') then
  begin
    if not AskWorker(ACommand, AAnswer) then
      raise Exception.Create('the server is not running');
  end
  else if (ACommand = 'check') or (ACommand = 'describe') then
    Inspect(ACommand, AQuestion, AAnswer)
  else if (ACommand = 'start') or (ACommand = 'stop') or (ACommand = 'restart') then
  begin
    TLog.Instance.Info(ACommand + ' asked for', LogTag);
    FGuard.Enter;
    try
      if FIsEnding and (ACommand <> 'stop') then
        raise Exception.Create('the supervisor is ending');
      FIsWanted := ACommand <> 'stop';
      FRestartAsked := ACommand = 'restart';
      { a person is there: no waiting for the next try }
      FNextStart := 0;
      FFailures := 0;
    finally
      FGuard.Leave;
    end;
    FChanged.SetEvent;
  end
  else if ACommand = 'console' then
  begin
    if FConsole = nil then
      raise Exception.Create('this server has no console');
    AAnswer.S['address'] := FConsole.NewAddress(AQuestion.S['user']);
  end
  else
    raise EArgumentException.CreateFmt('"%s" is no command of the supervisor', [ACommand]);
end;

{ the loop }

function TSupervisor.Services: string;
begin
  FGuard.Enter;
  try
    Result := FServicesFolder;
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.ChooseRelease;
begin
  var Name := CurrentRelease(FInstallation);
  var Folder := ReleaseFolder(FInstallation, Name);
  var Fault := FindReleaseFault(Folder);
  if Fault <> '' then
    raise Exception.CreateFmt('release %s: %s', [Name, Fault]);

  FGuard.Enter;
  try
    FRelease := Name;
    FServicesFolder := TPath.Combine(Folder, ReleaseServices);
  finally
    FGuard.Leave;
  end;
  { with a new release its base is new as well: this program stays the old one until it is started again }
  FProgram := TPath.Combine(Folder, ServerProgram);
  TLog.Instance.Info('release ' + Name, LogTag);
end;

procedure TSupervisor.StartWorker;
begin
  if FInstallation <> '' then
    ChooseRelease;
  var CommandLine := Format('"%s" worker "%s" --services "%s"', [FProgram, FConfigFile,
    ExcludeTrailingPathDelimiter(Services)]);
  if FLogFolder <> '' then
    CommandLine := CommandLine + Format(' --log "%s"', [ExcludeTrailingPathDelimiter(FLogFolder)]);
  FWorker := TWorkerProcess.Create(CommandLine, ExtractFilePath(FConfigFile));

  FGuard.Enter;
  try
    FWorkerId := FWorker.ProcessId;
    FRestartAsked := False;
  finally
    FGuard.Leave;
  end;
  TLog.Instance.Info(Format('worker %d started', [FWorker.ProcessId]), LogTag);
end;

procedure TSupervisor.WorkerEnded(AWasStopped: Boolean);
begin
  if AWasStopped or (FWorker.RunningSeconds >= HealthySeconds) then
    FFailures := 0;
  { at once, then after 1, 2, 4 ... seconds }
  var Delay := if FFailures = 0 then 0 else if FFailures > 6 then LongestDelaySeconds else 1 shl (FFailures - 1);
  var Text := Format('worker %d ended with %d', [FWorker.ProcessId, FWorker.ExitCode]);
  if AWasStopped then
    TLog.Instance.Info(Text, LogTag)
  else
  begin
    Inc(FFailures);
    TLog.Instance.Error(Text + (if Delay = 0 then ': starting another' else Format(': another in %d s', [Delay])),
      LogTag);
  end;

  FGuard.Enter;
  try
    FWorkerId := 0;
    FHasEnded := True;
    FLastExit := FWorker.ExitCode;
    FNextStart := GetTickCount64 + UInt64(Delay) * 1000;
    FStopping := False;
    if not AWasStopped then
      Inc(FRestarts);
  finally
    FGuard.Leave;
  end;
  FreeAndNil(FWorker);
end;

procedure TSupervisor.StopWorker;
begin
  var Asked := autofree TJsonObject.Create;
  { one that is starting answers once it serves; one that does not in all this time hangs }
  var Seconds := if AskWorker('stop', Asked, StopAnswerMs) then Asked.I['drainSeconds'] + GraceSeconds else 0;
  FGuard.Enter;
  try
    FStopping := True;
  finally
    FGuard.Leave;
  end;

  var Deadline := GetTickCount64 + UInt64(Seconds) * 1000;
  while not FWorker.HasEnded and (GetTickCount64 < Deadline) do
  begin
    WaitForSingleObject(FWorker.Handle, 200);
    if Assigned(FOnProgress) then
      FOnProgress();
  end;
  if not FWorker.HasEnded then
  begin
    TLog.Instance.Warn(Format('worker %d did not stop: ended by force', [FWorker.ProcessId]), LogTag);
    FWorker.Kill;
  end;
  WorkerEnded(True);
end;

procedure TSupervisor.WaitForChange;
begin
  var Handles: array[0..2] of THandle;
  Handles[0] := StopEvent.Handle;
  Handles[1] := FChanged.Handle;
  var Count := 2;
  if FWorker <> nil then
  begin
    Handles[2] := FWorker.Handle;
    Count := 3;
  end;

  var Timeout: Cardinal := INFINITE;
  FGuard.Enter;
  try
    var Moment := GetTickCount64;
    if FIsWanted and (FWorker = nil) then
      Timeout := if FNextStart > Moment then Cardinal(FNextStart - Moment) else 0;
  finally
    FGuard.Leave;
  end;
  WaitForMultipleObjects(Count, @Handles[0], False, Timeout);
end;

procedure TSupervisor.DelayStart(ASeconds: Integer);
begin
  FGuard.Enter;
  try
    FNextStart := GetTickCount64 + UInt64(ASeconds) * 1000;
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.ReadWishes(out AMustStop, AMayStart: Boolean);
begin
  FGuard.Enter;
  try
    AMustStop := FRestartAsked or not FIsWanted;
    AMayStart := FIsWanted and (GetTickCount64 >= FNextStart);
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.Run;
begin
  while StopEvent.WaitFor(0) <> wrSignaled do
  begin
    if (FWorker <> nil) and FWorker.HasEnded then
      WorkerEnded(False);

    var MustStop, MayStart: Boolean;
    ReadWishes(MustStop, MayStart);
    if (FWorker <> nil) and MustStop then
    begin
      StopWorker;
      { it took its time: another wish may have come }
      Continue;
    end;
    if (FWorker = nil) and MayStart then
      try
        StartWorker;
      except
        on E: Exception do
        begin
          TLog.Instance.Error('the worker cannot be started: ' + E.Message, LogTag);
          DelayStart(LongestDelaySeconds);
        end;
      end;
    WaitForChange;
  end;
  FGuard.Enter;
  try
    FIsEnding := True;
  finally
    FGuard.Leave;
  end;
  if FWorker <> nil then
    StopWorker;
end;

function RunSupervisor(const AConfigFile, AServicesFolder: string; const ALoadConsole: TConsoleLoad): Integer;
begin
  Result := 1;
  WatchConsole;
  try
    var LogFolder := LogFolderOf(AConfigFile, '');
    OpenServerLog(LogFolder, 'supervisor');
    try
      var Supervisor := autofree TSupervisor.Create(AConfigFile, AServicesFolder, LogFolder);
      Supervisor.OpenConsole(ALoadConsole);
      Supervisor.Run;
      Result := 0;
    except
      on E: Exception do
        TLog.Instance.Error(HideSecrets(E.Message), LogTag);
    end;
    CloseServerLog;
  finally
    EndWatching;
  end;
end;

end.
