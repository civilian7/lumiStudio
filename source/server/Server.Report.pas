unit Server.Report;

{ The services and the databases as JSON: what "lumiserver check" and "describe" print, and what a running worker
  answers its supervisor. }

interface

{$REGION 'uses'}
uses
  System.Json,
  Server.Databases,
  Server.Pipeline;
{$ENDREGION}

type
  TServiceReport = class
  public
    { each service with its package, the shape of its settings, the databases it says it uses and its routes;
      AWithCounts: and what the routes were asked }
    class procedure AddServices(APipeline: TServicePipeline; AEntries: TJsonArray; AWithCounts: Boolean); static;
    { asks every database at the same time; the names of those that do not answer }
    class function AddDatabases(ADatabases: TDatabasePools; AEntries: TJsonArray): TArray<string>; static;
    { ATexts without the secrets }
    class procedure AddTexts(AEntries: TJsonArray; const ATexts: TArray<string>); static;
    { AReport as lines for a person }
    class procedure WriteLines(AReport: TJsonObject); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  Server.Log,
  Server.Secrets,
  Server.Validation;
{$ENDREGION}

function TypeText(AType: PTypeInfo): string;
begin
  Result := if AType = nil then '' else string(AType^.Name);
end;

procedure AddRoute(ARoute: TPipelineRoute; AEntry: TJsonObject; AWithCounts: Boolean);
begin
  AEntry.S['method'] := ARoute.Route.Method;
  AEntry.S['path'] := ARoute.FullPath;
  AEntry.S['input'] := TypeText(ARoute.Route.Input);
  AEntry.S['answer'] := TypeText(ARoute.Route.Answer);
  AEntry.I['status'] := ARoute.Route.Status;
  AEntry.B['anonymous'] := ARoute.Route.Anonymous;
  TServiceReport.AddTexts(AEntry.A['roles'], ARoute.Roles);
  if AWithCounts then
    ARoute.Counts.WriteTo(AEntry.O['counts']);
end;

class procedure TServiceReport.AddServices(APipeline: TServicePipeline; AEntries: TJsonArray; AWithCounts: Boolean);
begin
  for var Service in APipeline.Services do
  begin
    var Entry := AEntries.AddObject;
    Entry.S['name'] := Service.Name;
    Entry.S['package'] := Service.PackageName;
    if Service.SettingsType <> nil then
      DescribeFields(Service.SettingsType, Entry.A['settings']);
    AddTexts(Entry.A['databases'], Service.Routes.Databases);

    var Routes := Entry.A['routes'];
    for var Route in APipeline.Routes do
      if Route.ServiceName = Service.Name then
        AddRoute(Route, Routes.AddObject, AWithCounts);
  end;
end;

type
  { one that is down takes its time to say so: they do not wait for each other }
  TDatabaseLook = class(TThread)
  strict private
    FDatabases: TDatabasePools;
  protected
    procedure Execute; override;
  public
    DatabaseName: string;
    Entry: TJsonObject;
    Answers: Boolean;
    constructor Create(ADatabases: TDatabasePools; const AName: string; AEntry: TJsonObject);
  end;

constructor TDatabaseLook.Create(ADatabases: TDatabasePools; const AName: string; AEntry: TJsonObject);
begin
  FDatabases := ADatabases;
  DatabaseName := AName;
  Entry := AEntry;
  inherited Create(False);
end;

procedure TDatabaseLook.Execute;
begin
  Answers := FDatabases.Look(DatabaseName, Entry);
end;

class function TServiceReport.AddDatabases(ADatabases: TDatabasePools; AEntries: TJsonArray): TArray<string>;
begin
  Result := nil;
  var Looks: TArray<TDatabaseLook> := nil;
  for var Name in ADatabases.Names do
    Looks := Looks + [TDatabaseLook.Create(ADatabases, Name, AEntries.AddObject)];
  for var Look in Looks do
  begin
    Look.WaitFor;
    if not Look.Answers then
      Result := Result + [Look.DatabaseName];
    Look.Free;
  end;
end;

class procedure TServiceReport.AddTexts(AEntries: TJsonArray; const ATexts: TArray<string>);
begin
  for var Text in ATexts do
    AEntries.Add(HideSecrets(Text));
end;

procedure WriteService(AService: TJsonObject);
begin
  WriteOutput(AService.S['name'] + (if AService.S['package'] = '' then '' else ' (' + AService.S['package'] + ')'));
  if AService.Contains('settings') then
    for var I := 0 to AService.A['settings'].Count - 1 do
    begin
      var Field := AService.A['settings'].O[I];
      WriteOutput(Format('  setting %s: %s%s', [Field.S['name'], Field.S['type'],
        if Field.B['required'] then ', required' else '']));
    end;
  for var I := 0 to AService.A['databases'].Count - 1 do
    WriteOutput('  database ' + AService.A['databases'].S[I]);

  for var I := 0 to AService.A['routes'].Count - 1 do
  begin
    var Route := AService.A['routes'].O[I];
    var Access := if Route.B['anonymous'] then 'anonymous' else 'token';
    for var J := 0 to Route.A['roles'].Count - 1 do
      Access := Access + (if J = 0 then ', role ' else ' and ') + Route.A['roles'].S[J];
    WriteOutput(Format('  %-6s %s  %s -> %s  [%s]', [Route.S['method'], Route.S['path'],
      if Route.S['input'] = '' then '-' else Route.S['input'],
      if Route.S['answer'] = '' then '-' else Route.S['answer'], Access]));
  end;
end;

class procedure TServiceReport.WriteLines(AReport: TJsonObject);
begin
  for var I := 0 to AReport.A['services'].Count - 1 do
    WriteService(AReport.A['services'].O[I]);
  if AReport.Contains('disabled') then
    for var I := 0 to AReport.A['disabled'].Count - 1 do
      WriteOutput(AReport.A['disabled'].S[I] + ': disabled');
  if AReport.Contains('databases') then
    for var I := 0 to AReport.A['databases'].Count - 1 do
    begin
      var Database := AReport.A['databases'].O[I];
      WriteOutput(Format('database %s (%s): %s', [Database.S['name'], Database.S['kind'],
        if not Database.B['ok'] then 'does not answer'
        else if Database.S['note'] <> '' then Database.S['note']
        else Format('answers in %d ms, version %s', [Database.L['milliseconds'], Database.S['version']])]));
    end;
  for var I := 0 to AReport.A['warnings'].Count - 1 do
    WriteOutput('warning: ' + AReport.A['warnings'].S[I]);
  for var I := 0 to AReport.A['errors'].Count - 1 do
    WriteOutput('error: ' + AReport.A['errors'].S[I]);
end;

end.
