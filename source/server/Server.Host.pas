unit Server.Host;

{ The run of a server: configuration, services, listener, and the stop that lets the requests under way finish.
  lumiserver.exe loads its services from packages first (ALoad); a program with its services linked in has none to load:

    uses Orders.Service, Server.Host;
    begin
      ExitCode := RunServer('server.json');
    end. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.Config;
{$ENDREGION}

type
  { loads the packages the configuration names; their units register their services. Raises, or adds to AErrors }
  TServiceLoader = reference to procedure(AConfig: TServerConfig; var AErrors: TArray<string>);
  { loads the one package to describe; '' or what is wrong with it }
  TPackageLoad = reference to function: string;

const
  ExitStopped = 0;
  { nothing was started: the configuration or a service is wrong }
  ExitNotStarted = 1;
  { stopped with requests cut off: they took longer than limits.drainSeconds }
  ExitCutOff = 2;

{ runs until Ctrl+C, Ctrl+Break, the console's closing or StopServer }
function RunServer(const AConfigFile: string; const ALoad: TServiceLoader = nil): Integer;
{ asks the running server to stop; returns at once }
procedure StopServer;

{ the server as the supervisor starts it: asked over its pipe, stopped by it. ALogFolder: where the log goes until the
  configuration says }
function RunWorker(const AConfigFile, AServicesFolder, ALogFolder: string; const ALoad: TServiceLoader): Integer;

{ the configuration and the services looked at without serving: what is wrong, the services with their settings and
  routes. AWithDatabases: and whether each database answers. AJson: as one JSON object. ExitStopped or ExitNotStarted }
function CheckServer(const AConfigFile: string; AJson, AWithDatabases: Boolean;
  const ALoad: TServiceLoader = nil): Integer;
{ the services of a package, without a configuration. Runs the package's code }
function DescribePackage(const APackageFile: string; AJson: Boolean; const ALoad: TPackageLoad): Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.IOUtils,
  System.Json,
  System.Log,
  Server.Auth,
  Server.Contract,
  Server.Databases,
  Server.Http,
  Server.Log,
  Server.Pipeline,
  Server.Report,
  Server.Secrets,
  Server.StopSignal,
  Server.Worker;
{$ENDREGION}

const
  LogTag = 'server';
  NoService = 'there is no service to serve';
  { for the last answers to leave after their requests ended }
  SendSeconds = 5;

procedure StopServer;
begin
  AskToStop;
end;

function SourceOf(const ARegistration: TServiceRegistration): string;
begin
  Result := if ARegistration.PackageName = '' then 'the program' else ARegistration.PackageName;
end;

{ the services to serve, none started yet: those linked in, those of the packages the configuration names }
function ChooseServices(AConfig: TServerConfig; AChecking: Boolean; var AErrors, AWarnings: TArray<string>):
  TArray<TServiceRegistration>;
begin
  Result := nil;
  var All := RegisteredServices;
  for var I := 0 to High(All) do
    for var J := 0 to I - 1 do
      if SameText(All[I].Name, All[J].Name) then
        AErrors := AErrors + [Format('service "%s" is in %s and in %s', [All[I].Name, SourceOf(All[J]),
          SourceOf(All[I])])];

  for var Wanted in AConfig.ServiceNames do
  begin
    var IsThere := False;
    var Package := AConfig.ServicePackage(Wanted);
    for var Registration in All do
      IsThere := IsThere or ((Registration.Name = Wanted) and SameText(Registration.PackageName, Package));
    if not IsThere then
      AErrors := AErrors + [Format('services.%s: %s has no service of this name', [Wanted,
        if Package = '' then 'the program' else Package])];
  end;

  for var Registration in All do
  begin
    var IsWanted := Registration.PackageName = '';
    for var Wanted in AConfig.ServiceNames do
      IsWanted := IsWanted or (Wanted = Registration.Name);
    var IsDisabled := False;
    for var Disabled in AConfig.DisabledServices do
      IsDisabled := IsDisabled or (Disabled = Registration.Name);
    if IsDisabled then
      Continue;
    if IsWanted then
      Result := Result + [Registration]
    else
      AWarnings := AWarnings + [Format('%s also has the service "%s", which the configuration does not name: not served',
        [Registration.PackageName, Registration.Name])];
  end;
  { a configuration is written step by step, the databases first }
  if (Length(Result) = 0) and (Length(AErrors) = 0) then
    if AChecking then
      AWarnings := AWarnings + [NoService]
    else
      AErrors := AErrors + [NoService];
end;

procedure WarnAboutTokens(AConfig: TServerConfig; APipeline: TServicePipeline; var AWarnings: TArray<string>);
begin
  if AConfig.Auth.IsSet then
    Exit;
  for var Route in APipeline.Routes do
    if not Route.Route.Anonymous then
    begin
      AWarnings := AWarnings + ['the configuration has no auth: every route that is not anonymous is a 401'];
      Exit;
    end;
end;

{ loads and starts the services; what is wrong goes to AErrors, all of it }
procedure AddServices(AConfig: TServerConfig; APipeline: TServicePipeline; AChecking: Boolean;
  const ALoad: TServiceLoader; var AErrors, AWarnings: TArray<string>);
begin
  if Assigned(ALoad) then
    ALoad(AConfig, AErrors)
  else
    for var Wanted in AConfig.ServiceNames do
      if AConfig.ServicePackage(Wanted) <> '' then
        AErrors := AErrors + [Format('services.%s: this program loads no packages', [Wanted])];
  if Length(AErrors) > 0 then
    Exit;

  var Chosen := ChooseServices(AConfig, AChecking, AErrors, AWarnings);
  if Length(AErrors) > 0 then
    Exit;

  for var Registration in Chosen do
    try
      APipeline.AddService(Registration, AChecking);
    except
      on E: EServiceSetup do
        AErrors := AErrors + [E.Message];
    end;
  WarnAboutTokens(AConfig, APipeline, AWarnings);
end;

{ the listener's life; the caller owns the rest. AWorkerFile: the configuration file of a worker, which answers its
  supervisor while it serves; '' for a server by itself }
function Serve(AConfig: TServerConfig; APipeline: TServicePipeline; ADatabases: TDatabasePools;
  const AWorkerFile: string; const AWarnings: TArray<string>): Integer;
begin
  var Listener := autofree THttpListener.Create(AConfig, APipeline);
  Listener.Open;
  APipeline.SetReady;
  TLog.Instance.Info(Format('listening on %s:%d', [AConfig.Listen.address, Listener.Port]), LogTag);

  var Control := autofree TWorkerControl.Create(AWorkerFile, AConfig, APipeline, ADatabases, Listener.Port, AWarnings);
  StopEvent.WaitFor(INFINITE);
  TLog.Instance.Info(Format('stopping: %d requests under way', [APipeline.ActiveRequests]), LogTag);
  APipeline.BeginDrain;
  Listener.StopListening;

  if not APipeline.WaitUntilIdle(AConfig.Limits.drainSeconds) then
  begin
    { their threads use everything there is to free: end here and now }
    TLog.Instance.Error(Format('%d requests cut off after %d seconds', [APipeline.ActiveRequests,
      AConfig.Limits.drainSeconds]), LogTag);
    CloseServerLog;
    TerminateProcess(GetCurrentProcess, ExitCutOff);
  end;
  Listener.WaitUntilSent(SendSeconds);
  Listener.Close;
  Result := ExitStopped;
end;

type
  { how a server runs under a supervisor; empty for one by itself }
  TWorkerPlace = record
    ConfigFile, ServicesFolder, LogFolder: string;
  end;

function RunConfigured(const AConfigFile: string; const APlace: TWorkerPlace; const ALoad: TServiceLoader): Integer;
begin
  Result := ExitNotStarted;
  OpenServerLog(APlace.LogFolder);
  var Config := autofree TServerConfig.CreateFromFile(AConfigFile);
  if Config.Log.folder <> '' then
    OpenServerLog(TPath.Combine(Config.Folder, Config.Log.folder));

  var Databases := autofree TDatabasePools.Create(Config);
  var Tokens := autofree CreateTokenReader(Config.Auth, True);
  var Pipeline := autofree TServicePipeline.Create(Config, Databases, Tokens);

  var Errors: TArray<string> := nil;
  var Warnings := Config.Warnings;
  if APlace.ConfigFile <> '' then
    Warnings := Warnings + WritableFolders([APlace.ServicesFolder, Config.Folder]);
  AddServices(Config, Pipeline, False, ALoad, Errors, Warnings);
  for var Warning in Warnings do
    TLog.Instance.Warn(Warning, LogTag);
  for var Fault in Errors do
    TLog.Instance.Error(HideSecrets(Fault), LogTag);
  if Length(Errors) > 0 then
    Exit;

  { a database that is down now may be up in a minute: told, not fatal }
  Databases.FindUnreachable;
  Result := Serve(Config, Pipeline, Databases, APlace.ConfigFile, Warnings);
  TLog.Instance.Info('stopped', LogTag);
end;

function RunIn(const AConfigFile: string; const APlace: TWorkerPlace; const ALoad: TServiceLoader): Integer;
begin
  { the keys are the supervisor's: it asks over the pipe }
  WatchConsole(APlace.ConfigFile = '');
  try
    try
      Result := RunConfigured(AConfigFile, APlace, ALoad);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(HideSecrets(E.Message), LogTag);
        Result := ExitNotStarted;
      end;
    end;
    CloseServerLog;
  finally
    EndWatching;
  end;
end;

function RunServer(const AConfigFile: string; const ALoad: TServiceLoader): Integer;
begin
  Result := RunIn(AConfigFile, Default(TWorkerPlace), ALoad);
end;

function RunWorker(const AConfigFile, AServicesFolder, ALogFolder: string; const ALoad: TServiceLoader): Integer;
begin
  var Place: TWorkerPlace;
  Place.ConfigFile := AConfigFile;
  Place.ServicesFolder := AServicesFolder;
  Place.LogFolder := ALogFolder;
  Result := RunIn(AConfigFile, Place, ALoad);
end;

{ lumiserver check, lumiserver describe }

function FinishReport(AReport: TJsonObject; const AErrors, AWarnings: TArray<string>; AJson: Boolean;
  const ATitle: string): Integer;
begin
  AReport.B['ok'] := Length(AErrors) = 0;
  TServiceReport.AddTexts(AReport.A['errors'], AErrors);
  TServiceReport.AddTexts(AReport.A['warnings'], AWarnings);
  if AJson then
    WriteOutput(AReport.ToJSON)
  else
  begin
    TServiceReport.WriteLines(AReport);
    WriteOutput(ATitle + ': ' + (if AReport.B['ok'] then 'ok' else 'FAILED'));
  end;
  Result := if AReport.B['ok'] then ExitStopped else ExitNotStarted;
end;

function CheckServer(const AConfigFile: string; AJson, AWithDatabases: Boolean; const ALoad: TServiceLoader): Integer;
begin
  var Report := autofree TJsonObject.Create;
  { first in the text }
  Report.B['ok'] := False;
  Report.S['config'] := AConfigFile;
  var Errors: TArray<string> := nil;
  var Warnings: TArray<string> := nil;
  try
    var Config := autofree TServerConfig.CreateFromFile(AConfigFile);
    Warnings := Config.Warnings;
    var Databases := autofree TDatabasePools.Create(Config);
    var Pipeline := autofree TServicePipeline.Create(Config, Databases, nil);
    AddServices(Config, Pipeline, True, ALoad, Errors, Warnings);
    TServiceReport.AddServices(Pipeline, Report.A['services'], False);
    TServiceReport.AddTexts(Report.A['disabled'], Config.DisabledServices);
    if AWithDatabases then
      for var Name in TServiceReport.AddDatabases(Databases, Report.A['databases']) do
        Errors := Errors + [Format('databases.%s: does not answer', [Name])];
  except
    on E: Exception do
      Errors := Errors + [E.Message];
  end;
  Result := FinishReport(Report, Errors, Warnings, AJson, 'check');
end;

function DescribePackage(const APackageFile: string; AJson: Boolean; const ALoad: TPackageLoad): Integer;
begin
  var Report := autofree TJsonObject.Create;
  Report.B['ok'] := False;
  Report.S['package'] := ExtractFileName(APackageFile);
  var Errors: TArray<string> := nil;
  try
    var Fault := ALoad();
    if Fault <> '' then
      raise EServiceSetup.Create(Report.S['package'] + ': ' + Fault);

    var Config := autofree TServerConfig.Create('{}', GetCurrentDir);
    var Pipeline := autofree TServicePipeline.Create(Config, nil, nil, True);
    for var Registration in RegisteredServices do
      if SameText(Registration.PackageName, Report.S['package']) then
        Pipeline.AddService(Registration, True);
    if Pipeline.Services.Count = 0 then
      Errors := Errors + [Report.S['package'] + ' registers no service'];
    TServiceReport.AddServices(Pipeline, Report.A['services'], False);
  except
    on E: Exception do
      Errors := Errors + [E.Message];
  end;
  Result := FinishReport(Report, Errors, nil, AJson, 'describe');
end;

end.
