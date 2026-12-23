unit Server.WindowsService;

{ The supervisor as a service of Windows. Registered once, by an administrator:

    sc create <name> binPath= "C:\lumi\lumiserver.exe service C:\erp\server.json" start= delayed-auto
      obj= "NT SERVICE\<name>"

  The service manager calls on threads of its own: those only set events and report the state, the supervisor runs on
  the main thread. }

interface

{$REGION 'uses'}
uses
  Server.Supervisor;
{$ENDREGION}

{ 0, or 1 when the service manager did not start this process or the supervisor failed }
function RunWindowsService(const AConfigFile, AServicesFolder: string; const ALoadConsole: TConsoleLoad): Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Log,
  Winapi.Windows,
  Winapi.WinSvc,
  Server.Log,
  Server.Secrets,
  Server.StopSignal;
{$ENDREGION}

const
  LogTag = 'service';
  { how long the service manager waits for the next word of this process }
  HintMs = 30000;

var
  Registered, Finished: TEvent;
  StatusHandle: SERVICE_STATUS_HANDLE;
  CheckPoint: Cardinal;

procedure Report(AState: Cardinal; AExitCode: Cardinal = NO_ERROR);
begin
  if StatusHandle = 0 then
    Exit;
  var Status := Default(SERVICE_STATUS);
  Status.dwServiceType := SERVICE_WIN32_OWN_PROCESS;
  Status.dwCurrentState := AState;
  Status.dwWin32ExitCode := AExitCode;
  if AState = SERVICE_RUNNING then
    Status.dwControlsAccepted := SERVICE_ACCEPT_STOP or SERVICE_ACCEPT_PRESHUTDOWN
  else if AState <> SERVICE_STOPPED then
  begin
    Inc(CheckPoint);
    Status.dwCheckPoint := CheckPoint;
    Status.dwWaitHint := HintMs;
  end;
  SetServiceStatus(StatusHandle, Status);
end;

function OnControl(AControl, AEventType: Cardinal; AEventData, AContext: Pointer): Cardinal; stdcall;
begin
  Result := NO_ERROR;
  case AControl of
    SERVICE_CONTROL_STOP, SERVICE_CONTROL_PRESHUTDOWN:
      begin
        Report(SERVICE_STOP_PENDING);
        AskToStop;
      end;
    SERVICE_CONTROL_INTERROGATE:
      ;
  else
    Result := ERROR_CALL_NOT_IMPLEMENTED;
  end;
end;

procedure ServiceMain(ACount: Cardinal; AArguments: PPWideChar); stdcall;
begin
  { a process with one service: the name is not looked at }
  StatusHandle := RegisterServiceCtrlHandlerEx('', @OnControl, nil);
  Report(SERVICE_START_PENDING);
  Registered.SetEvent;
  { the process may end as soon as this returns }
  Finished.WaitFor(INFINITE);
end;

type
  { StartServiceCtrlDispatcher keeps its thread until the service has stopped }
  TDispatcher = class(TThread)
  protected
    procedure Execute; override;
  public
    ErrorCode: Cardinal;
  end;

procedure TDispatcher.Execute;
begin
  var Name: array[0..0] of Char;
  Name[0] := #0;
  var Table: array[0..1] of SERVICE_TABLE_ENTRYW;
  FillChar(Table, SizeOf(Table), 0);
  Table[0].lpServiceName := @Name[0];
  Table[0].lpServiceProc := @ServiceMain;
  if not StartServiceCtrlDispatcher(@Table[0]) then
  begin
    ErrorCode := GetLastError;
    Registered.SetEvent;
  end;
end;

procedure RunAsService(const AConfigFile, AServicesFolder: string; const ALoadConsole: TConsoleLoad);
begin
  { a service has no console: without a log its faults would be nowhere }
  var LogFolder := LogFolderOf(AConfigFile, 'log');
  OpenServerLog(LogFolder, 'supervisor');
  try
    var Supervisor := autofree TSupervisor.Create(AConfigFile, AServicesFolder, LogFolder);
    Supervisor.OnProgress :=
      procedure
      begin
        if StopEvent.WaitFor(0) = wrSignaled then
          Report(SERVICE_STOP_PENDING);
      end;
    Supervisor.OpenConsole(ALoadConsole);
    Report(SERVICE_RUNNING);
    Supervisor.Run;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(HideSecrets(E.Message), LogTag);
      CloseServerLog;
      raise;
    end;
  end;
  CloseServerLog;
end;

function RunWindowsService(const AConfigFile, AServicesFolder: string; const ALoadConsole: TConsoleLoad): Integer;
begin
  Registered := TEvent.Create(nil, True, False, '');
  Finished := TEvent.Create(nil, True, False, '');
  var Dispatcher := TDispatcher.Create(False);
  try
    Registered.WaitFor(INFINITE);
    if Dispatcher.ErrorCode <> 0 then
    begin
      WriteOutput('service: only the service manager of Windows starts this (' + SysErrorMessage(Dispatcher.ErrorCode) +
        '); in a window use supervise');
      Exit(1);
    end;

    Result := 0;
    try
      RunAsService(AConfigFile, AServicesFolder, ALoadConsole);
      Report(SERVICE_STOPPED);
    except
      Result := 1;
      Report(SERVICE_STOPPED, ERROR_EXCEPTION_IN_SERVICE);
    end;
  finally
    Finished.SetEvent;
    Dispatcher.WaitFor;
    Dispatcher.Free;
    Registered.Free;
    Finished.Free;
  end;
end;

end.
