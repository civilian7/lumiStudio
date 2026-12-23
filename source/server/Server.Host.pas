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
  Server.Config,
  Server.Pipeline;
{$ENDREGION}

type
  { writes the OpenAPI document of the services; Server.OpenApi's TOpenApi.Text is one }
  TOpenApiText = reference to function(APipeline: TServicePipeline; const ATitle, AVersion: string): string;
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

{ from here on the server can show the document of its services ("openapi" of the configuration), check and describe can
  write it. Without a call it has none: the package serveropenapi is not the server's own }
procedure UseOpenApi(const AText: TOpenApiText);

{ runs until Ctrl+C, Ctrl+Break, the console's closing or StopServer. ADeveloper: a request without a token is the
  developer's, who has every role - for trying a service out, and only on an address of this machine }
function RunServer(const AConfigFile: string; const ALoad: TServiceLoader = nil; ADeveloper: Boolean = False): Integer;
{ asks the running server to stop; returns at once }
procedure StopServer;

{ the server as the supervisor starts it: asked over its pipe, stopped by it. ALogFolder: where the log goes until the
  configuration says. ATakesSockets: the supervisor listens and gives it the sockets (Server.Sockets) }
function RunWorker(const AConfigFile, AServicesFolder, ALogFolder: string; const ALoad: TServiceLoader;
  ATakesSockets: Boolean = False): Integer;

{ the configuration and the services looked at without serving: what is wrong, the services with their settings and
  routes. AWithDatabases: and whether each database answers. AJson: as one JSON object. AOpenApiFile: the file the OpenAPI
  document goes to when nothing is wrong. ExitStopped or ExitNotStarted }
function CheckServer(const AConfigFile: string; AJson, AWithDatabases: Boolean; const ALoad: TServiceLoader = nil;
  const AOpenApiFile: string = ''): Integer;
{ the services of a package, without a configuration. Runs the package's code }
function DescribePackage(const APackageFile: string; AJson: Boolean; const ALoad: TPackageLoad;
  const AOpenApiFile: string = ''): Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SyncObjs,
  System.Diagnostics,
  System.IOUtils,
  System.Json,
  System.Log,
  Server.Auth,
  Server.Contract,
  Server.Databases,
  Server.Http,
  Server.Log,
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
  { a worker that retires: a client that asks this often is told with an answer that its connection closes, and never
    finds it closed as it asks. Half of limits.drainSeconds at the most }
  QuietSeconds = 10;
  { what was accepted last is a connection by then }
  SettleMs = 1000;

var
  OpenApiText: TOpenApiText;

procedure StopServer;
begin
  AskToStop;
end;

procedure UseOpenApi(const AText: TOpenApiText);
begin
  OpenApiText := AText;
end;

function OpenApiOf(APipeline: TServicePipeline; const ATitle, AVersion: string): string;
begin
  if not Assigned(OpenApiText) then
    raise EServerConfig.Create('openapi: this program does not write one');
  Result := OpenApiText(APipeline, ATitle, AVersion);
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

type
  { how a server runs under a supervisor; empty for one by itself }
  TWorkerPlace = record
    ConfigFile, ServicesFolder, LogFolder: string;
    IsDeveloper, TakesSockets: Boolean;
  end;

{ the time a worker has beside the one that follows it: until its connections are gone, drainSeconds at the most. The
  seconds left of them }
function Retire(AConfig: TServerConfig; APipeline: TServicePipeline; AListener: THttpListener;
  AControl: TWorkerControl): Integer;
begin
  TLog.Instance.Info(Format('another worker takes over: %d connections, %d requests under way', [AListener.Connections,
    APipeline.ActiveRequests]), LogTag);
  APipeline.BeginRetire;
  AListener.StopListening;
  AControl.HasLeft;

  var Longest := AConfig.Limits.drainSeconds;
  var Quiet := if Longest < 2 * QuietSeconds then Longest div 2 else QuietSeconds;
  var Watch := TStopwatch.StartNew;
  repeat
    var Elapsed := Watch.ElapsedMilliseconds;
    var Count := if Elapsed >= Quiet * 1000 then AListener.CloseIdle else AListener.Connections;
    if (Count = 0) and (Elapsed >= SettleMs) then
      Break;
  until (StopEvent.WaitFor(50) = wrSignaled) or (Watch.ElapsedMilliseconds >= Int64(Longest) * 1000);
  var Left := Longest - Integer(Watch.ElapsedMilliseconds div 1000);
  Result := if Left > 0 then Left else 0;
end;

{ the listener's life; the caller owns the rest }
function Serve(AConfig: TServerConfig; APipeline: TServicePipeline; ADatabases: TDatabasePools;
  const APlace: TWorkerPlace; const AWarnings: TArray<string>): Integer;
begin
  var Listener := autofree THttpListener.Create(AConfig, APipeline);
  var Control := autofree TWorkerControl.Create(APlace.ConfigFile, AConfig, APipeline, ADatabases, AWarnings);
  if APlace.TakesSockets then
  begin
    var Sockets := Control.WaitForSockets;
    if Sockets = nil then
      Exit(ExitStopped);
    APipeline.SetReady;
    Listener.Accept(Sockets);
  end
  else
  begin
    Listener.Open;
    APipeline.SetReady;
  end;
  Control.Port := Listener.Port;
  TLog.Instance.Info(Format('listening on %s:%d', [AConfig.Listen.address, Listener.Port]), LogTag);

  var DrainSeconds := if Control.WaitForEnd then Retire(AConfig, APipeline, Listener, Control) else
    AConfig.Limits.drainSeconds;
  TLog.Instance.Info(Format('stopping: %d requests under way', [APipeline.ActiveRequests]), LogTag);
  APipeline.BeginDrain;
  Listener.StopListening;

  if not APipeline.WaitUntilIdle(DrainSeconds) then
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
  { who comes without a token is the developer }
  TDeveloperPipeline = class(TServicePipeline)
  protected
    function Authenticate(ARequest: TServerRequest): TServiceUser; override;
  end;

  TServicePipelineClass = class of TServicePipeline;

function IsLocalAddress(const AAddress: string): Boolean;
begin
  Result := (AAddress = '127.0.0.1') or (AAddress = '::1') or SameText(AAddress, 'localhost');
end;

function TDeveloperPipeline.Authenticate(ARequest: TServerRequest): TServiceUser;
begin
  Result := inherited Authenticate(ARequest);
  if Result <> nil then
    Exit;

  { a page of another site can make its own name lead to this machine: the browser then sends that name }
  var Host := ARequest.Header('Host');
  var Port := Host.LastIndexOf(':');
  if (Port >= 0) and not Host.EndsWith(']') then
    Host := Host.Substring(0, Port);
  if not IsLocalAddress(Host.Replace('[', '').Replace(']', '')) then
    Exit;

  var Roles: TArray<string> := nil;
  for var Route in Routes do
    for var Asked in Route.Roles do
      Roles := Roles + Asked.Split(['|']);
  Result := TServiceUser.Create('developer', Roles);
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
  if APlace.IsDeveloper and not IsLocalAddress(Config.Listen.address) then
    raise EServerConfig.CreateFmt('listen.address: %s can be reached from outside; for a developer it must be 127.0.0.1',
      [Config.Listen.address]);
  var PipelineClass: TServicePipelineClass := TServicePipeline;
  if APlace.IsDeveloper then
    PipelineClass := TDeveloperPipeline;
  var Pipeline := autofree PipelineClass.Create(Config, Databases, Tokens);

  var Errors: TArray<string> := nil;
  var Warnings := Config.Warnings;
  if APlace.IsDeveloper then
    Warnings := Warnings + ['for a developer: a request without a token may do everything'];
  if APlace.ConfigFile <> '' then
    Warnings := Warnings + WritableFolders([APlace.ServicesFolder, Config.Folder]);
  AddServices(Config, Pipeline, False, ALoad, Errors, Warnings);
  for var Warning in Warnings do
    TLog.Instance.Warn(Warning, LogTag);
  for var Fault in Errors do
    TLog.Instance.Error(HideSecrets(Fault), LogTag);
  if Length(Errors) > 0 then
    Exit;

  if Config.OpenApi.serve then
    Pipeline.OpenApi := OpenApiOf(Pipeline, Config.OpenApi.title, Config.OpenApi.version);
  { a database that is down now may be up in a minute: told, not fatal }
  Databases.FindUnreachable;
  Result := Serve(Config, Pipeline, Databases, APlace, Warnings);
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

function RunServer(const AConfigFile: string; const ALoad: TServiceLoader; ADeveloper: Boolean): Integer;
begin
  var Place := Default(TWorkerPlace);
  Place.IsDeveloper := ADeveloper;
  Result := RunIn(AConfigFile, Place, ALoad);
end;

function RunWorker(const AConfigFile, AServicesFolder, ALogFolder: string; const ALoad: TServiceLoader;
  ATakesSockets: Boolean): Integer;
begin
  var Place := Default(TWorkerPlace);
  Place.TakesSockets := ATakesSockets;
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

function CheckServer(const AConfigFile: string; AJson, AWithDatabases: Boolean; const ALoad: TServiceLoader;
  const AOpenApiFile: string): Integer;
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
    if (Length(Errors) = 0) and ((AOpenApiFile <> '') or Config.OpenApi.serve) then
    begin
      var Text := OpenApiOf(Pipeline, Config.OpenApi.title, Config.OpenApi.version);
      if AOpenApiFile <> '' then
        TFile.WriteAllBytes(AOpenApiFile, TEncoding.UTF8.GetBytes(Text));
    end;
  except
    on E: Exception do
      Errors := Errors + [E.Message];
  end;
  Result := FinishReport(Report, Errors, Warnings, AJson, 'check');
end;

function DescribePackage(const APackageFile: string; AJson: Boolean; const ALoad: TPackageLoad;
  const AOpenApiFile: string): Integer;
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
      Errors := Errors + [Report.S['package'] + ' registers no service']
    else if AOpenApiFile <> '' then
      TFile.WriteAllBytes(AOpenApiFile, TEncoding.UTF8.GetBytes(OpenApiOf(Pipeline,
        ChangeFileExt(Report.S['package'], ''), '')));
    TServiceReport.AddServices(Pipeline, Report.A['services'], False);
  except
    on E: Exception do
      Errors := Errors + [E.Message];
  end;
  Result := FinishReport(Report, Errors, nil, AJson, 'describe');
end;

end.
