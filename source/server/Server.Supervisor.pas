unit Server.Supervisor;

{ The process that stays: it runs the server in a worker of its own, starts it again when it dies and stops it with its
  requests answered. None of the services' code is in here. It is asked over its pipe (Server.Control): status,
  services, databases, start, stop, restart, exchange, and check and describe for whoever changes the configuration.

  A server that serves is exchanged, not stopped, for a restart: another worker is started beside it with the
  configuration and the release as they are now, and gets the listening sockets, which are the supervisor's, once
  everything of it is loaded. When it serves the old one takes no more connections, answers those it has and ends. When
  it does not come up the old one has never stopped. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  System.Json,
  Server.Control,
  Server.Sockets,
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
  strict private type
    { what a worker runs: '' as the release for a server without }
    TRunPlace = record
      ProgramFile, Release, Services: string;
    end;
  strict private
    FConsole: TSupervisorConsole;
    { no worker is started any more }
    FIsEnding: Boolean;
    FConfigFile, FLogFolder: string;
    { the folder of the releases, '' for a server without }
    FInstallation: string;
    { of the worker, and of the one that is to follow it }
    FPlace, FNextPlace: TRunPlace;
    FControl: TControlServer;
    { what the pipe's threads and the loop share }
    FGuard: TCriticalSection;
    FChanged: TEvent;
    FIsWanted, FRestartAsked: Boolean;
    { the worker has its sockets and serves }
    FIsServing, FStopping: Boolean;
    { the last exchange that was asked for: its number, whether it is over and what was wrong }
    FExchange: Integer;
    FExchangeIsOver: Boolean;
    FExchangeFault: string;
    FWorkerId: Cardinal;
    FNextStart: UInt64;
    FHasEnded: Boolean;
    FLastExit, FRestarts: Integer;
    { the loop's alone }
    FFailures: Integer;
    FWorker: TWorkerProcess;
    { the one that is to follow; those that still answer what they have }
    FNext: TWorkerProcess;
    FRetired: TObjectList<TWorkerProcess>;
    { nil while there is no server; those of a next worker that listens somewhere else }
    FSockets, FNextSockets: TListenSockets;
    FOnProgress: TProc;
    procedure Answer(const ACommand: string; AQuestion, AAnswer: TJsonObject);
    { the check of a configuration or a package that is to come, as the server would find it }
    procedure Inspect(const ACommand: string; AQuestion, AAnswer: TJsonObject);
    procedure WriteStatus(AAnswer: TJsonObject);
    { the worker's own answer into AAnswer; False when it gives none }
    function AskWorker(const ACommand: string; AAnswer: TJsonObject; ATimeoutMs: Cardinal = 1000): Boolean;
    function AskProcess(AProcessId: Cardinal; const ACommand: string; AAnswer: TJsonObject;
      ATimeoutMs: Cardinal): Boolean;
    { what the next worker is to run: of the release current.txt names; raises when that is not in order }
    function ChoosePlace: TRunPlace;
    function StartProcess(const APlace: TRunPlace): TWorkerProcess;
    { a worker that is starting gets its sockets as soon as it asks for them; True when it serves }
    function Advance(AWorker: TWorkerProcess): Boolean;
    { with the worker that serves on another address of the same port dismissed first: both cannot be taken at once }
    function OpenSockets(AWorker: TWorkerProcess; const AAddress: string; APort: Integer): TListenSockets;
    procedure GiveSockets(AWorker: TWorkerProcess; const AAddress: string; APort: Integer);
    procedure StartExchange;
    procedure AdvanceExchange;
    { what those on their way have come to }
    procedure AdvanceWorkers;
    procedure EndExchange(const AFault: string);
    procedure Retire(AWorker: TWorkerProcess);
    { asks a worker to end, now ('stop') or when it is through ('retire'), and sets the time it has }
    procedure Dismiss(AWorker: TWorkerProcess; const ACommand: string);
    procedure DropRetired;
    { the services folder; the pipe's threads ask while the loop chooses }
    function Services: string;
    procedure DelayStart(ASeconds: Integer);
    { what the pipe asked for }
    procedure ReadWishes(out AMustStop, AMustExchange, AMayStart: Boolean);
    procedure StartWorker;
    { the worker and those that retired }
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
  { for a worker to be ready, its services loaded and its sockets given }
  StartSeconds = 30;
  { how often one that is starting is asked, one that retired looked after }
  StartPollMs = 50;
  StatusMs = 250;
  { how long another address of the same port is tried for, once the server before has been told to leave its own }
  FreeSeconds = 3;
  RetiredPollMs = 500;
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
  FPlace.Services := AServicesFolder;
  FPlace.ProgramFile := ParamStr(0);
  FRetired := TObjectList<TWorkerProcess>.Create;
  FExchangeIsOver := True;
  if IsInstallation(AServicesFolder) then
  begin
    FInstallation := AServicesFolder;
    { one that is not in order is told when it is to start }
    FPlace.Services := TPath.Combine(ReleaseFolder(FInstallation, CurrentRelease(FInstallation)), ReleaseServices);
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
  FNext.Free;
  FWorker.Free;
  FRetired.Free;
  FNextSockets.Free;
  FSockets.Free;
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
  Result := (WorkerId <> 0) and AskProcess(WorkerId, ACommand, AAnswer, ATimeoutMs);
end;

function TSupervisor.AskProcess(AProcessId: Cardinal; const ACommand: string; AAnswer: TJsonObject;
  ATimeoutMs: Cardinal): Boolean;
begin
  { one that is still loading has no pipe }
  var Given := autofree AskControl(WorkerPipe(FConfigFile, AProcessId), ACommand, ATimeoutMs);
  Result := (Given <> nil) and Given.B['ok'];
  if Result then
    AAnswer.Assign(Given);
end;

procedure TSupervisor.WriteStatus(AAnswer: TJsonObject);
begin
  var Worker := autofree TJsonObject.Create;
  var HasAnswer := AskWorker('status', Worker);
  var IsServing: Boolean;

  FGuard.Enter;
  try
    IsServing := FIsServing;
    AAnswer.S['state'] := if FStopping then 'stopping'
      else if FWorkerId = 0 then (if FIsWanted and not FIsEnding then 'waiting' else 'stopped')
      else if HasAnswer and FIsServing then 'running'
      else 'starting';
    AAnswer.L['processId'] := GetCurrentProcessId;
    AAnswer.S['config'] := FConfigFile;
    AAnswer.S['services'] := FPlace.Services;
    if FInstallation <> '' then
    begin
      AAnswer.S['installation'] := FInstallation;
      AAnswer.S['release'] := FPlace.Release;
    end;
    if FExchange > 0 then
    begin
      AAnswer.O['exchange'].I['number'] := FExchange;
      AAnswer.O['exchange'].B['over'] := FExchangeIsOver;
      AAnswer.O['exchange'].S['error'] := FExchangeFault;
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
    { an exchange can be asked for as soon as it says so }
    if not IsServing then
      Worker.B['ready'] := False;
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
  else if (ACommand = 'start') or (ACommand = 'stop') or (ACommand = 'restart') or (ACommand = 'exchange') then
  begin
    TLog.Instance.Info(ACommand + ' asked for', LogTag);
    FGuard.Enter;
    try
      if FIsEnding and (ACommand <> 'stop') then
        raise Exception.Create('the supervisor is ending');
      if (ACommand = 'exchange') and not FIsServing then
        raise Exception.Create('there is no server that could go on meanwhile');
      FIsWanted := ACommand <> 'stop';
      FRestartAsked := (ACommand = 'restart') or (ACommand = 'exchange');
      if FRestartAsked and FIsServing then
      begin
        Inc(FExchange);
        FExchangeIsOver := False;
        FExchangeFault := '';
        AAnswer.I['exchange'] := FExchange;
      end;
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
    Result := FPlace.Services;
  finally
    FGuard.Leave;
  end;
end;

function TSupervisor.ChoosePlace: TRunPlace;
begin
  { the loop alone writes it }
  Result := FPlace;
  if FInstallation = '' then
    Exit;
  Result.Release := CurrentRelease(FInstallation);
  var Folder := ReleaseFolder(FInstallation, Result.Release);
  var Fault := FindReleaseFault(Folder);
  if Fault <> '' then
    raise Exception.CreateFmt('release %s: %s', [Result.Release, Fault]);
  Result.Services := TPath.Combine(Folder, ReleaseServices);
  { with a new release its base is new as well: this program stays the old one until it is started again }
  Result.ProgramFile := TPath.Combine(Folder, ServerProgram);
end;

function TSupervisor.StartProcess(const APlace: TRunPlace): TWorkerProcess;
begin
  var CommandLine := Format('"%s" worker "%s" --sockets --services "%s"', [APlace.ProgramFile, FConfigFile,
    ExcludeTrailingPathDelimiter(APlace.Services)]);
  if FLogFolder <> '' then
    CommandLine := CommandLine + Format(' --log "%s"', [ExcludeTrailingPathDelimiter(FLogFolder)]);
  Result := TWorkerProcess.Create(CommandLine, ExtractFilePath(FConfigFile));
  Result.Deadline := GetTickCount64 + StartSeconds * 1000;
  TLog.Instance.Info(Format('worker %d started', [Result.ProcessId]) + (if APlace.Release = '' then ''
    else ' of release ' + APlace.Release), LogTag);
end;

procedure TSupervisor.StartWorker;
begin
  var Place := ChoosePlace;
  FWorker := StartProcess(Place);
  FGuard.Enter;
  try
    FPlace := Place;
    FWorkerId := FWorker.ProcessId;
    FRestartAsked := False;
  finally
    FGuard.Leave;
  end;
  if not FExchangeIsOver then
    EndExchange('the server had ended');
end;

{ the exchange }

function TSupervisor.OpenSockets(AWorker: TWorkerProcess; const AAddress: string; APort: Integer): TListenSockets;
begin
  if (FSockets <> nil) and FSockets.AreOf(AAddress, APort) then
    Exit(FSockets);
  var Deadline: UInt64 := 0;
  if (AWorker = FNext) and (FWorker <> nil) and (FSockets <> nil) and (APort <> 0) and (FSockets.Port = APort) then
  begin
    FreeAndNil(FSockets);
    var Old := FWorker;
    FWorker := nil;
    FGuard.Enter;
    try
      FWorkerId := 0;
      FIsServing := False;
    finally
      FGuard.Leave;
    end;
    Retire(Old);
    Deadline := GetTickCount64 + FreeSeconds * 1000;
  end;

  if AWorker <> FNext then
    FreeAndNil(FSockets);
  repeat
    try
      Result := TListenSockets.Create(AAddress, APort);
      Break;
    except
      on EOSError do
        if GetTickCount64 >= Deadline then
          raise;
    end;
    Sleep(StartPollMs);
  until False;
  if AWorker = FNext then
    FNextSockets := Result
  else
    FSockets := Result;
end;

procedure TSupervisor.GiveSockets(AWorker: TWorkerProcess; const AAddress: string; APort: Integer);
begin
  var Question := autofree TJsonObject.Create;
  Question.S['command'] := 'listen';
  try
    for var Shared in OpenSockets(AWorker, AAddress, APort).ShareWith(AWorker.ProcessId) do
      Question.A['sockets'].Add(Shared);
  except
    { it writes that into its log and ends }
    on E: Exception do
      Question.S['error'] := E.Message;
  end;
  AWorker.HasSockets := True;
  AskControl(WorkerPipe(FConfigFile, AWorker.ProcessId), Question, StopAnswerMs).Free;
end;

function TSupervisor.Advance(AWorker: TWorkerProcess): Boolean;
begin
  Result := False;
  var Status := autofree TJsonObject.Create;
  if not AskProcess(AWorker.ProcessId, 'status', Status, StatusMs) then
    Exit;
  Result := Status.I['port'] > 0;
  { the first worker need not wait for the keys: there is nobody who could serve meanwhile }
  if Status.B['waiting'] and not AWorker.HasSockets and (Status.B['hasKeys'] or (AWorker <> FNext)) then
    GiveSockets(AWorker, Status.O['listen'].S['address'], Status.O['listen'].I['port']);
end;

procedure TSupervisor.StartExchange;
begin
  { another one was asked for meanwhile: of what is there now }
  FreeAndNil(FNext);
  FreeAndNil(FNextSockets);
  FGuard.Enter;
  try
    FRestartAsked := False;
  finally
    FGuard.Leave;
  end;
  try
    FNextPlace := ChoosePlace;
    FNext := StartProcess(FNextPlace);
  except
    on E: Exception do
      EndExchange(E.Message);
  end;
end;

procedure TSupervisor.EndExchange(const AFault: string);
begin
  if AFault <> '' then
    TLog.Instance.Error('the next worker does not come up: ' + AFault, LogTag);
  FreeAndNil(FNext);
  FreeAndNil(FNextSockets);
  FGuard.Enter;
  try
    { unless another one was asked for since }
    if not FRestartAsked then
    begin
      FExchangeIsOver := True;
      FExchangeFault := AFault;
    end;
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.AdvanceExchange;
begin
  if FNext.HasEnded then
    EndExchange(Format('it ended with %d', [FNext.ExitCode]))
  else if Advance(FNext) then
  begin
    var Old := FWorker;
    FWorker := FNext;
    FNext := nil;
    if FNextSockets <> nil then
    begin
      FSockets.Free;
      FSockets := FNextSockets;
      FNextSockets := nil;
    end;
    FFailures := 0;
    { who is told of the new one finds it at every new connection: the old one takes none from here on }
    if Old <> nil then
      Retire(Old);
    FGuard.Enter;
    try
      FPlace := FNextPlace;
      FWorkerId := FWorker.ProcessId;
      FIsServing := True;
    finally
      FGuard.Leave;
    end;
    TLog.Instance.Info(Format('worker %d serves', [FWorker.ProcessId]), LogTag);
    EndExchange('');
  end
  else if GetTickCount64 > FNext.Deadline then
    EndExchange(Format('it is not ready after %d seconds', [StartSeconds]));
end;

procedure TSupervisor.Dismiss(AWorker: TWorkerProcess; const ACommand: string);
begin
  { one that is loading answers once it has; one that does not in all this time hangs }
  var Asked := autofree TJsonObject.Create;
  var Seconds := if not AWorker.HasEnded and AskProcess(AWorker.ProcessId, ACommand, Asked, StopAnswerMs) then
    Asked.I['drainSeconds'] + GraceSeconds else 0;
  AWorker.Deadline := GetTickCount64 + UInt64(Seconds) * 1000;
end;

procedure TSupervisor.Retire(AWorker: TWorkerProcess);
begin
  Dismiss(AWorker, 'retire');
  FRetired.Add(AWorker);
end;

procedure TSupervisor.DropRetired;
begin
  for var I := FRetired.Count - 1 downto 0 do
  begin
    var Worker := FRetired[I];
    if not Worker.HasEnded and (GetTickCount64 < Worker.Deadline) then
      Continue;
    if not Worker.HasEnded then
    begin
      TLog.Instance.Warn(Format('worker %d did not stop: ended by force', [Worker.ProcessId]), LogTag);
      Worker.Kill;
    end;
    TLog.Instance.Info(Format('worker %d, which retired, ended with %d', [Worker.ProcessId, Worker.ExitCode]), LogTag);
    FRetired.Delete(I);
  end;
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

  { a start that follows at once finds who has come meanwhile waiting; nobody shall wait for a later one }
  if (AWasStopped or (Delay > 0)) and (FNext = nil) then
    FreeAndNil(FSockets);
  FGuard.Enter;
  try
    FWorkerId := 0;
    FIsServing := False;
    FHasEnded := True;
    FLastExit := FWorker.ExitCode;
    FNextStart := GetTickCount64 + UInt64(Delay) * 1000;
    if not AWasStopped then
      Inc(FRestarts);
  finally
    FGuard.Leave;
  end;
  FreeAndNil(FWorker);
end;

procedure TSupervisor.StopWorker;
begin
  FGuard.Enter;
  try
    FStopping := True;
  finally
    FGuard.Leave;
  end;
  if not FExchangeIsOver or (FNext <> nil) then
    EndExchange('the server was stopped');
  { those that retired have their time already }
  for var Worker in FRetired do
    AskControl(WorkerPipe(FConfigFile, Worker.ProcessId), 'stop', StatusMs).Free;
  if FWorker <> nil then
    Dismiss(FWorker, 'stop');
  FreeAndNil(FSockets);

  while (FWorker <> nil) or (FRetired.Count > 0) do
  begin
    var Worker := if FWorker <> nil then FWorker else FRetired[0];
    WaitForSingleObject(Worker.Handle, 200);
    if Assigned(FOnProgress) then
      FOnProgress();
    DropRetired;
    if (FWorker = nil) or (not FWorker.HasEnded and (GetTickCount64 < FWorker.Deadline)) then
      Continue;
    if not FWorker.HasEnded then
    begin
      TLog.Instance.Warn(Format('worker %d did not stop: ended by force', [FWorker.ProcessId]), LogTag);
      FWorker.Kill;
    end;
    WorkerEnded(True);
  end;
  FGuard.Enter;
  try
    FStopping := False;
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.WaitForChange;
begin
  var Handles: array[0..3] of THandle;
  Handles[0] := StopEvent.Handle;
  Handles[1] := FChanged.Handle;
  var Count := 2;
  for var Worker in [FWorker, FNext] do
    if Worker <> nil then
    begin
      Handles[Count] := Worker.Handle;
      Inc(Count);
    end;

  var Timeout: Cardinal := if (FNext <> nil) or ((FWorker <> nil) and not FIsServing) then StartPollMs
    else if FRetired.Count > 0 then RetiredPollMs
    else INFINITE;
  FGuard.Enter;
  try
    var Moment := GetTickCount64;
    if FIsWanted and (FWorker = nil) and (FNext = nil) then
    begin
      var UntilStart: Cardinal := if FNextStart > Moment then Cardinal(FNextStart - Moment) else 0;
      if UntilStart < Timeout then
        Timeout := UntilStart;
    end;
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

procedure TSupervisor.ReadWishes(out AMustStop, AMustExchange, AMayStart: Boolean);
begin
  FGuard.Enter;
  try
    AMustExchange := FRestartAsked and FIsServing;
    AMustStop := not FIsWanted or (FRestartAsked and not FIsServing);
    AMayStart := FIsWanted and (GetTickCount64 >= FNextStart);
  finally
    FGuard.Leave;
  end;
end;

procedure TSupervisor.AdvanceWorkers;
begin
  if FNext <> nil then
    AdvanceExchange;
  if (FWorker <> nil) and not FIsServing and Advance(FWorker) then
  begin
    FGuard.Enter;
    try
      FIsServing := True;
    finally
      FGuard.Leave;
    end;
    TLog.Instance.Info(Format('worker %d serves', [FWorker.ProcessId]), LogTag);
  end;
  DropRetired;
end;

procedure TSupervisor.Run;
begin
  while StopEvent.WaitFor(0) <> wrSignaled do
  begin
    if (FWorker <> nil) and FWorker.HasEnded then
      WorkerEnded(False);

    var MustStop, MustExchange, MayStart: Boolean;
    ReadWishes(MustStop, MustExchange, MayStart);
    if MustStop and ((FWorker <> nil) or (FNext <> nil) or (FRetired.Count > 0)) then
    begin
      StopWorker;
      { it took its time: another wish may have come }
      Continue;
    end;
    if MustExchange then
      StartExchange
    else if (FWorker = nil) and (FNext = nil) and MayStart then
      try
        StartWorker;
      except
        on E: Exception do
        begin
          TLog.Instance.Error('the worker cannot be started: ' + E.Message, LogTag);
          DelayStart(LongestDelaySeconds);
        end;
      end;
    AdvanceWorkers;
    WaitForChange;
  end;
  FGuard.Enter;
  try
    FIsEnding := True;
  finally
    FGuard.Leave;
  end;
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
