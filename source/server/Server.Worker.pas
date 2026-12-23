unit Server.Worker;

{ The worker's end of the supervisor's questions: status, services, databases, stop, and what lets one worker follow
  another without a request lost:

    status   "waiting": everything is loaded, only the sockets of "listen" are missing
    listen   gives them ("sockets") or says why there are none ("error")
    retire   another worker has them as well: takes no new connection, which is so when the answer comes, serves those
             there are and ends }

interface

{$REGION 'uses'}
uses
  System.SyncObjs,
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
    FIsWaiting: Boolean;
    FSockets: TArray<string>;
    FSocketFault: string;
    FSocketsGiven, FRetireAsked, FHasLeft: TEvent;
    FStarted: TDateTime;
    FWarnings: TArray<string>;
    procedure Answer(const ACommand: string; AQuestion, AAnswer: TJsonObject);
    procedure TakeSockets(AQuestion: TJsonObject);
    procedure WriteStatus(AAnswer: TJsonObject);
  public
    { AConfigFile names the pipe, '': there is no supervisor to answer; the rest is the caller's and outlives this }
    constructor Create(const AConfigFile: string; AConfig: TServerConfig; APipeline: TServicePipeline;
      ADatabases: TDatabasePools; const AWarnings: TArray<string>);
    destructor Destroy; override;
    { the supervisor's sockets; none when the stop came first. Raises when it has none }
    function WaitForSockets: TArray<string>;
    { until the stop is asked for, or to retire: True }
    function WaitForEnd: Boolean;
    { one that is to retire takes no more connections }
    procedure HasLeft;
    { 0 until it serves }
    property Port: Integer read FPort write FPort;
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

const
  { to stop accepting takes a moment, no more }
  LeaveMs = 3000;

function WritableFolders(const AFolders: array of string): TArray<string>;
begin
  Result := nil;
  for var Folder in AFolders do
    if CanWriteTo(Folder) then
      Result := Result + [Format('the services may write to %s: what runs at the next start is not safe from them',
        [Folder])];
end;

constructor TWorkerControl.Create(const AConfigFile: string; AConfig: TServerConfig; APipeline: TServicePipeline;
  ADatabases: TDatabasePools; const AWarnings: TArray<string>);
begin
  inherited Create;
  FConfig := AConfig;
  FPipeline := APipeline;
  FDatabases := ADatabases;
  FWarnings := AWarnings;
  FStarted := Now;
  FSocketsGiven := TEvent.Create(nil, True, False, '');
  FRetireAsked := TEvent.Create(nil, True, False, '');
  FHasLeft := TEvent.Create(nil, True, False, '');
  if AConfigFile = '' then
    Exit;
  FPipe := TControlServer.Create(WorkerPipe(AConfigFile, GetCurrentProcessId),
    procedure(const ACommand: string; AQuestion, AAnswer: TJsonObject)
    begin
      Answer(ACommand, AQuestion, AAnswer);
    end);
end;

destructor TWorkerControl.Destroy;
begin
  FPipe.Free;
  FSocketsGiven.Free;
  FRetireAsked.Free;
  FHasLeft.Free;
  inherited Destroy;
end;

{ True for the first of the two }
function IsFirstSet(AFirst, ASecond: TEvent): Boolean;
begin
  var Handles: array[0..1] of THandle;
  Handles[0] := AFirst.Handle;
  Handles[1] := ASecond.Handle;
  Result := WaitForMultipleObjects(2, @Handles[0], False, INFINITE) = WAIT_OBJECT_0;
end;

function TWorkerControl.WaitForSockets: TArray<string>;
begin
  FIsWaiting := True;
  if IsFirstSet(StopEvent, FSocketsGiven) then
    Exit(nil);
  FIsWaiting := False;
  if FSocketFault <> '' then
    raise EServerConfig.Create('listen: ' + FSocketFault);
  Result := FSockets;
end;

function TWorkerControl.WaitForEnd: Boolean;
begin
  Result := not IsFirstSet(StopEvent, FRetireAsked);
end;

procedure TWorkerControl.HasLeft;
begin
  FHasLeft.SetEvent;
end;

procedure TWorkerControl.TakeSockets(AQuestion: TJsonObject);
begin
  if not FIsWaiting then
    raise EArgumentException.Create('this worker waits for no sockets');
  FSocketFault := AQuestion.S['error'];
  for var I := 0 to AQuestion.A['sockets'].Count - 1 do
    FSockets := FSockets + [AQuestion.A['sockets'].S[I]];
  FSocketsGiven.SetEvent;
end;

procedure TWorkerControl.WriteStatus(AAnswer: TJsonObject);
begin
  AAnswer.L['processId'] := GetCurrentProcessId;
  AAnswer.S['startedAt'] := DateToISO8601(FStarted, False);
  AAnswer.S['address'] := FConfig.Listen.address;
  AAnswer.I['port'] := FPort;
  AAnswer.B['ready'] := FPipeline.Ready and (FPort > 0);
  AAnswer.B['hasKeys'] := FPipeline.HasKeys;
  AAnswer.B['waiting'] := FIsWaiting;
  if FIsWaiting then
  begin
    AAnswer.O['listen'].S['address'] := FConfig.Listen.address;
    AAnswer.O['listen'].I['port'] := FConfig.Listen.port;
  end;
  AAnswer.B['draining'] := FPipeline.Draining;
  AAnswer.I['activeRequests'] := FPipeline.ActiveRequests;
  AAnswer.S['configHash'] := FConfig.ContentHash;
  FPipeline.Counts.WriteTo(AAnswer.O['counts']);
  TServiceReport.AddTexts(AAnswer.A['warnings'], FWarnings);
end;

procedure TWorkerControl.Answer(const ACommand: string; AQuestion, AAnswer: TJsonObject);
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
  else if ACommand = 'listen' then
    TakeSockets(AQuestion)
  else if (ACommand = 'stop') or (ACommand = 'retire') then
  begin
    AAnswer.I['drainSeconds'] := FConfig.Limits.drainSeconds;
    if ACommand = 'stop' then
      AskToStop
    else
    begin
      FRetireAsked.SetEvent;
      FHasLeft.WaitFor(LeaveMs);
    end;
  end
  else
    raise EArgumentException.CreateFmt('"%s" is no command of a worker', [ACommand]);
end;

end.
