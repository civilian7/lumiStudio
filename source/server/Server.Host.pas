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

{ the configuration and the services looked at without serving: what is wrong, and the routes. AJson: as one JSON
  object. ExitStopped or ExitNotStarted }
function CheckServer(const AConfigFile: string; AJson: Boolean; const ALoad: TServiceLoader = nil): Integer;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.TypInfo,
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
  Server.Secrets;
{$ENDREGION}

const
  LogTag = 'server';
  { for the last answers to leave after their requests ended }
  SendSeconds = 5;

var
  { a console event comes on a thread of its own }
  StopAsked, HasStopped: TEvent;

procedure StopServer;
begin
  StopAsked.SetEvent;
end;

function OnConsoleEvent(AEvent: DWORD): BOOL; stdcall;
begin
  StopServer;
  { Windows ends the process when this returns, some 5 seconds at the latest }
  if AEvent in [CTRL_CLOSE_EVENT, CTRL_LOGOFF_EVENT, CTRL_SHUTDOWN_EVENT] then
    HasStopped.WaitFor(INFINITE);
  Result := True;
end;

function SourceOf(const ARegistration: TServiceRegistration): string;
begin
  Result := if ARegistration.PackageName = '' then 'the program' else ARegistration.PackageName;
end;

{ the services to serve, none started yet: those linked in, those of the packages the configuration names }
function ChooseServices(AConfig: TServerConfig; var AErrors, AWarnings: TArray<string>):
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
    if IsWanted then
      Result := Result + [Registration]
    else
      AWarnings := AWarnings + [Format('%s also has the service "%s", which the configuration does not name: not served',
        [Registration.PackageName, Registration.Name])];
  end;
  if (Length(Result) = 0) and (Length(AErrors) = 0) then
    AErrors := AErrors + ['there is no service to serve'];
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

  var Chosen := ChooseServices(AConfig, AErrors, AWarnings);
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

{ the listener's life; the caller owns the rest }
function Serve(AConfig: TServerConfig; APipeline: TServicePipeline): Integer;
begin
  var Listener := autofree THttpListener.Create(AConfig, APipeline);
  Listener.Open;
  APipeline.SetReady;
  TLog.Instance.Info(Format('listening on %s:%d', [AConfig.Listen.address, Listener.Port]), LogTag);

  StopAsked.WaitFor(INFINITE);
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

function RunConfigured(const AConfigFile: string; const ALoad: TServiceLoader): Integer;
begin
  Result := ExitNotStarted;
  OpenServerLog('');
  var Config := autofree TServerConfig.CreateFromFile(AConfigFile);
  if Config.Log.folder <> '' then
    OpenServerLog(TPath.Combine(Config.Folder, Config.Log.folder));

  var Databases := autofree TDatabasePools.Create(Config);
  var Tokens := autofree CreateTokenReader(Config.Auth, True);
  var Pipeline := autofree TServicePipeline.Create(Config, Databases, Tokens);

  var Errors: TArray<string> := nil;
  var Warnings: TArray<string> := nil;
  AddServices(Config, Pipeline, False, ALoad, Errors, Warnings);
  for var Warning in Config.Warnings + Warnings do
    TLog.Instance.Warn(Warning, LogTag);
  for var Fault in Errors do
    TLog.Instance.Error(HideSecrets(Fault), LogTag);
  if Length(Errors) > 0 then
    Exit;

  { a database that is down now may be up in a minute: told, not fatal }
  Databases.FindUnreachable;
  Result := Serve(Config, Pipeline);
  TLog.Instance.Info('stopped', LogTag);
end;

function RunServer(const AConfigFile: string; const ALoad: TServiceLoader): Integer;
begin
  StopAsked.ResetEvent;
  HasStopped.ResetEvent;
  SetConsoleCtrlHandler(@OnConsoleEvent, True);
  try
    try
      Result := RunConfigured(AConfigFile, ALoad);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(HideSecrets(E.Message), LogTag);
        Result := ExitNotStarted;
      end;
    end;
    CloseServerLog;
  finally
    SetConsoleCtrlHandler(@OnConsoleEvent, False);
    HasStopped.SetEvent;
  end;
end;

{ lumiserver check }

function TypeText(AType: PTypeInfo): string;
begin
  Result := if AType = nil then '' else string(AType^.Name);
end;

procedure AddTexts(AArray: TJsonArray; const ATexts: TArray<string>);
begin
  for var Text in ATexts do
    AArray.Add(HideSecrets(Text));
end;

procedure DescribeServices(APipeline: TServicePipeline; AReport: TJsonObject);
begin
  var Services := AReport.A['services'];
  var Current: TJsonObject := nil;
  for var Route in APipeline.Routes do
  begin
    if (Current = nil) or (Current.S['name'] <> Route.ServiceName) then
    begin
      Current := Services.AddObject;
      Current.S['name'] := Route.ServiceName;
      for var Registration in RegisteredServices do
        if Registration.Name = Route.ServiceName then
          Current.S['package'] := Registration.PackageName;
    end;

    var Entry := Current.A['routes'].AddObject;
    Entry.S['method'] := Route.Route.Method;
    Entry.S['path'] := Route.FullPath;
    Entry.S['input'] := TypeText(Route.Route.Input);
    Entry.S['answer'] := TypeText(Route.Route.Answer);
    Entry.I['status'] := Route.Route.Status;
    Entry.B['anonymous'] := Route.Route.Anonymous;
    AddTexts(Entry.A['roles'], Route.Roles);
  end;
end;

procedure WriteReport(AReport: TJsonObject);
begin
  for var I := 0 to AReport.A['services'].Count - 1 do
  begin
    var Service := AReport.A['services'].O[I];
    WriteOutput(Service.S['name'] + (if Service.S['package'] = '' then '' else ' (' + Service.S['package'] + ')'));
    for var J := 0 to Service.A['routes'].Count - 1 do
    begin
      var Route := Service.A['routes'].O[J];
      var Access := if Route.B['anonymous'] then 'anonymous' else 'token';
      for var K := 0 to Route.A['roles'].Count - 1 do
        Access := Access + (if K = 0 then ', role ' else ' and ') + Route.A['roles'].S[K];
      WriteOutput(Format('  %-6s %s  %s -> %s  [%s]', [Route.S['method'], Route.S['path'],
        if Route.S['input'] = '' then '-' else Route.S['input'],
        if Route.S['answer'] = '' then '-' else Route.S['answer'], Access]));
    end;
  end;
  for var I := 0 to AReport.A['warnings'].Count - 1 do
    WriteOutput('warning: ' + AReport.A['warnings'].S[I]);
  for var I := 0 to AReport.A['errors'].Count - 1 do
    WriteOutput('error: ' + AReport.A['errors'].S[I]);
  WriteOutput('check: ' + (if AReport.B['ok'] then 'ok' else 'FAILED'));
end;

function CheckServer(const AConfigFile: string; AJson: Boolean; const ALoad: TServiceLoader): Integer;
begin
  var Report := autofree TJsonObject.Create;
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
    DescribeServices(Pipeline, Report);
  except
    on E: Exception do
      Errors := Errors + [E.Message];
  end;

  Report.B['ok'] := Length(Errors) = 0;
  AddTexts(Report.A['errors'], Errors);
  AddTexts(Report.A['warnings'], Warnings);
  if AJson then
    WriteOutput(Report.ToJSON)
  else
    WriteReport(Report);
  Result := if Length(Errors) = 0 then ExitStopped else ExitNotStarted;
end;

initialization
  StopAsked := TEvent.Create(nil, True, False, '');
  HasStopped := TEvent.Create(nil, True, False, '');

finalization
  StopAsked.Free;
  HasStopped.Free;

end.
