unit Server.Worker;

{ The worker's end of the supervisor's questions: status, services, databases, stop. }

interface

{$REGION 'uses'}
uses
  System.Json,
  Server.Config,
  Server.Control,
  Server.Databases,
  Server.Pipeline;
{$ENDREGION}

type
  TWorkerControl = class
  strict private
    FConfig: TServerConfig;
    FDatabases: TDatabasePools;
    FPipe: TControlServer;
    FPipeline: TServicePipeline;
    FPort: Integer;
    FStarted: TDateTime;
    FWarnings: TArray<string>;
    procedure Answer(const ACommand: string; AAnswer: TJsonObject);
    procedure WriteStatus(AAnswer: TJsonObject);
  public
    { AConfigFile names the pipe, '': there is no supervisor to answer; the rest is the caller's and outlives this }
    constructor Create(const AConfigFile: string; AConfig: TServerConfig; APipeline: TServicePipeline;
      ADatabases: TDatabasePools; APort: Integer; const AWarnings: TArray<string>);
    destructor Destroy; override;
  end;

{ what this process could change of what is loaded at the next start: a fault in a service could, too }
function WritableFolders(const AFolders: array of string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  Winapi.Windows,
  Server.Report,
  Server.StopSignal,
  Server.WorkerProcess;
{$ENDREGION}

function WritableFolders(const AFolders: array of string): TArray<string>;
begin
  Result := nil;
  for var Folder in AFolders do
    if CanWriteTo(Folder) then
      Result := Result + [Format('the services may write to %s: what runs at the next start is not safe from them',
        [Folder])];
end;

constructor TWorkerControl.Create(const AConfigFile: string; AConfig: TServerConfig; APipeline: TServicePipeline;
  ADatabases: TDatabasePools; APort: Integer; const AWarnings: TArray<string>);
begin
  inherited Create;
  FConfig := AConfig;
  FPipeline := APipeline;
  FDatabases := ADatabases;
  FPort := APort;
  FWarnings := AWarnings;
  FStarted := Now;
  if AConfigFile = '' then
    Exit;
  FPipe := TControlServer.Create(WorkerPipe(AConfigFile, GetCurrentProcessId),
    procedure(const ACommand: string; AQuestion, AAnswer: TJsonObject)
    begin
      Answer(ACommand, AAnswer);
    end);
end;

destructor TWorkerControl.Destroy;
begin
  FPipe.Free;
  inherited Destroy;
end;

procedure TWorkerControl.WriteStatus(AAnswer: TJsonObject);
begin
  AAnswer.L['processId'] := GetCurrentProcessId;
  AAnswer.S['startedAt'] := DateToISO8601(FStarted, False);
  AAnswer.S['address'] := FConfig.Listen.address;
  AAnswer.I['port'] := FPort;
  AAnswer.B['ready'] := FPipeline.Ready;
  AAnswer.B['draining'] := FPipeline.Draining;
  AAnswer.I['activeRequests'] := FPipeline.ActiveRequests;
  AAnswer.S['configHash'] := FConfig.ContentHash;
  FPipeline.Counts.WriteTo(AAnswer.O['counts']);
  TServiceReport.AddTexts(AAnswer.A['warnings'], FWarnings);
end;

procedure TWorkerControl.Answer(const ACommand: string; AAnswer: TJsonObject);
begin
  if ACommand = 'status' then
    WriteStatus(AAnswer)
  else if ACommand = 'services' then
  begin
    TServiceReport.AddServices(FPipeline, AAnswer.A['services'], True);
    TServiceReport.AddTexts(AAnswer.A['disabled'], FConfig.DisabledServices);
  end
  else if ACommand = 'databases' then
    FDatabases.DescribePools(AAnswer.A['databases'])
  else if ACommand = 'stop' then
  begin
    AAnswer.I['drainSeconds'] := FConfig.Limits.drainSeconds;
    AskToStop;
  end
  else
    raise EArgumentException.CreateFmt('"%s" is no command of a worker', [ACommand]);
end;

end.
