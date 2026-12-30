/// <summary>
///   Lists Windows services, shows their state, starts and stops them. Comes with a component that reports state
///   changes.
/// </summary>
/// <remarks>
///   <code>
///   var Info: TServiceInfo;
///   if TServices.Find('MSSQLSERVER', Info) and (Info.State = svStopped) then
///     TServices.Start('MSSQLSERVER');
///   </code>
///   <para>Lists and states are visible without administrator rights. Starting and stopping usually need administrator
///   rights; without them <see cref="EServiceError"/> is raised (<c>ErrorCode</c> 5).</para>
///   <para>A service name is the short name (<c>EventLog</c>), not the display name, and is case-insensitive.</para>
/// </remarks>
unit System.Services;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring;
{$ENDREGION}

const
  /// <summary>Default time (ms) to wait for start and stop to finish.</summary>
  SERVICE_DEFAULT_TIMEOUT = 30000;

type
  /// <summary>Exception when a service cannot be handled. <c>ErrorCode</c> is the Windows error code.</summary>
  EServiceError = class(EOSError);
  /// <summary>Start or stop did not finish within the given time. The service may still be at it.</summary>
  EServiceTimeout = class(EServiceError);

  /// <summary>State of a service. <c>svUnknown</c> means it could not be obtained.</summary>
  TServiceState = (svUnknown, svStopped, svStartPending, svStopPending, svRunning, svContinuePending, svPausePending,
    svPaused);

  /// <summary>Start type. <c>ssUnknown</c> means it could not be obtained (<see cref="TServiceInfo.ConfigError"/>).</summary>
  TServiceStart = (ssUnknown, ssAutomatic, ssAutomaticDelayed, ssManual, ssDisabled, ssBoot, ssSystem);

  /// <summary>Current state.</summary>
  TServiceStatus = record
    State: TServiceState;
    /// <summary>Process the service runs in. 0 if stopped. Several services may share one process.</summary>
    ProcessId: Cardinal;
    /// <summary>Windows error code for why it stopped. If 1066, <c>ServiceExitCode</c> holds the value the service set.</summary>
    ExitCode: Cardinal;
    ServiceExitCode: Cardinal;
    CanStop: Boolean;
    CanPause: Boolean;
    /// <summary>A value that increases as start or stop progresses, and the announced time until the next news (ms).</summary>
    CheckPoint: Cardinal;
    WaitHint: Cardinal;
  end;

  /// <summary>One service.</summary>
  TServiceInfo = record
    ServiceName: string;
    DisplayName: string;
    Status: TServiceStatus;

    /// <summary>
    ///   Windows error code for why the settings below could not be obtained. 0 if obtained. If non-zero the ones below
    ///   are empty, meaning "unknown", not "none".
    /// </summary>
    ConfigError: Cardinal;
    StartType: TServiceStart;
    /// <summary>Run account (<c>LocalSystem</c>, <c>NT AUTHORITY\NetworkService</c> …).</summary>
    Account: string;
    /// <summary>Executable and arguments.</summary>
    CommandLine: string;
    /// <summary>Description. It comes from the service's resource file, so it may fail even when other settings were obtained (<c>DescriptionError</c>).</summary>
    Description: string;
    /// <summary>Windows error code for why the description could not be obtained. 0 and empty means the service has none.</summary>
    DescriptionError: Cardinal;
    /// <summary>Services that must be running first.</summary>
    Dependencies: TArray<string>;
    /// <summary>Service groups that must be running first.</summary>
    DependencyGroups: TArray<string>;

    function State: TServiceState;
    function IsRunning: Boolean;
    /// <summary>Whether the settings were obtained.</summary>
    function ConfigKnown: Boolean;
  end;

  /// <summary>Decides how much longer to wait for start or stop.</summary>
  /// <remarks>
  ///   Gives up after the given time, but if the service reports progress (<c>CheckPoint</c> changes), waits at least
  ///   the time the service said (<c>WaitHint</c>) from then. Still never beyond 10 times the given time.
  /// </remarks>
  TServiceWait = record
  strict private
    FCap: UInt64;
    FDeadline: UInt64;
    FEndless: Boolean;
    FLastCheckPoint: Cardinal;
    FSeen: Boolean;
  public
    class function Start(ATimeoutMs: Cardinal; ATick: UInt64): TServiceWait; static;
    /// <summary>Whether to wait more. Call each time the state is asked.</summary>
    function Continues(ACheckPoint, AWaitHint: Cardinal; ATick: UInt64): Boolean;
    /// <summary>Time (ms) to rest before asking the state again.</summary>
    class function PauseMs(AWaitHint: Cardinal): Cardinal; static;
  end;

  /// <summary>Service query, start and stop.</summary>
  TServices = class
  public
    /// <summary>All services.</summary>
    /// <param name="AWithConfig">Reads start type, account, description and dependencies too. If False only name and state are read, which is fast, and <c>ConfigError</c> is -1 (not asked).</param>
    /// <param name="ADrivers">Includes device drivers.</param>
    class function List(AWithConfig: Boolean = True; ADrivers: Boolean = False): TArray<TServiceInfo>; static;
    /// <summary>Finds one service. False if none, exception if it cannot be viewed.</summary>
    class function Find(const AService: string; out AInfo: TServiceInfo): Boolean; static;
    /// <summary>Whether the service exists.</summary>
    class function Exists(const AService: string): Boolean; static;
    /// <summary>Current state. Exception if there is no such service.</summary>
    class function Status(const AService: string): TServiceStatus; static;
    /// <summary>Services that run only if this one runs, in the order to stop them.</summary>
    /// <param name="AActiveOnly">Only those running now.</param>
    class function Dependents(const AService: string; AActiveOnly: Boolean = False): TArray<string>; static;

    /// <summary>Starts and waits until running. Returns as is if already running. Windows starts dependencies first.</summary>
    /// <param name="ATimeoutMs">Time to wait. If 0, only asks to start without waiting. See <see cref="TServiceWait"/>.</param>
    /// <exception cref="EServiceError">No rights, disabled, or it stopped while starting</exception>
    /// <exception cref="EServiceTimeout">Start did not finish in time</exception>
    class procedure Start(const AService: string; const AArguments: TArray<string> = nil;
      ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT); static;
    /// <summary>Stops and waits until stopped. Returns as is if already stopped.</summary>
    /// <param name="AWithDependents">Stops the running services depending on this one first. If False and there are such services, nothing is stopped and an exception is raised.</param>
    /// <param name="ATimeoutMs">Time to wait per service. If 0, only asks to stop without waiting. Used with <c>AWithDependents</c>, dependent services wait the default time.</param>
    /// <returns>Services stopped along with it, in stop order. Restart them in reverse.</returns>
    /// <remarks>Rights are all checked before stopping even one.</remarks>
    class function Stop(const AService: string; AWithDependents: Boolean = False;
      ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT): TArray<string>; static;
    /// <summary>Stops and then starts. Dependent services stopped with it are started again too.</summary>
    class procedure Restart(const AService: string; ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT); static;
    /// <summary>Waits until that state is reached. True if reached in time.</summary>
    class function WaitFor(const AService: string; AState: TServiceState; ATimeoutMs: Cardinal): Boolean; static;
  end;

  /// <summary>One change of a service state.</summary>
  TServiceChange = record
    ServiceName: string;
    /// <summary>State before the change. <c>svUnknown</c> if a new service appeared.</summary>
    OldState: TServiceState;
    State: TServiceState;
    /// <summary>State read at the moment of notification. May differ from <c>State</c> if it changed again meanwhile.</summary>
    Status: TServiceStatus;
  end;

  TServiceChangeEvent = procedure(Sender: TObject; const AChange: TServiceChange) of object;

  /// <summary>Reports state changes of services. Administrator rights not needed.</summary>
  /// <remarks>
  ///   Raises an exception if a service does not exist when turning on. If a service is deleted after turning on,
  ///   <c>OnError</c> reports it, and when it is installed again <c>OnChange</c> comes (<c>OldState = svUnknown</c>).
  /// </remarks>
  TServiceMonitor = class(TSystemMonitor)
  strict private
    FServices: TStrings;

    FOnChange: TServiceChangeEvent;
    procedure ServicesChanged(Sender: TObject);
    procedure SetServices(AValue: TStrings);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoChange(const AChange: TServiceChange);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>Names of services to watch, one per line.</summary>
    property Services: TStrings read FServices write SetServices;

    /// <summary>When a state changed. The state at turn-on is not reported.</summary>
    property OnChange: TServiceChangeEvent read FOnChange write FOnChange;
  end;

const
  /// <summary><c>ConfigError</c> when <see cref="TServices.List"/> did not ask for settings.</summary>
  SERVICE_CONFIG_NOT_ASKED = Cardinal(-1);

resourcestring
  SServicesFailed = '서비스 "%s": %s';
  SServicesDenied = '서비스 "%s": 권한이 없습니다. 관리자로 실행해야 할 수 있습니다.';
  SServicesListFailed = '서비스 목록을 읽지 못했습니다: %s';
  SServicesHasDependents = '서비스 "%s": 이 서비스에 의존하는 서비스가 돌고 있어 정지하지 않았습니다: %s';
  SServicesStoppedOnStart = '서비스 "%s": 시작하다가 정지했습니다: %s';
  SServicesExitCode = '서비스가 알린 오류 %d';
  SServicesPaused = '서비스 "%s": 일시 중지된 상태입니다.';
  SServicesStartTimeout = '서비스 "%s": 제한 시간 안에 시작이 끝나지 않았습니다.';
  SServicesStopTimeout = '서비스 "%s": 제한 시간 안에 정지가 끝나지 않았습니다.';
  SServicesNothingToWatch = '감시할 서비스를 정하지 않았습니다.';
  SServicesDeleted = '감시하던 서비스가 삭제됐습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  System.SyncObjs,
  Winapi.Windows,
  Win32.System.Services;
{$ENDREGION}

const
  { 삭제된 서비스가 다시 생겼는지 보는 간격 }
  REOPEN_MS = 5000;

  DELETED_NOTICES = SERVICE_NOTIFY_DELETED or SERVICE_NOTIFY_DELETE_PENDING;

type
  PEnumServices = ^ENUM_SERVICE_STATUS_PROCESSW;
  PEnumDependents = ^ENUM_SERVICE_STATUSW;

  { 감시하는 서비스 하나 }
  TWatchedService = class
  public
    Handle: SC_HANDLE;
    LastState: TServiceState;
    Lost: Boolean;
    Notices: TQueue<Cardinal>;
    ServiceName: string;
    Signal: THandle;
    Subscription: PSC_NOTIFICATION_REGISTRATION;
    constructor Create(const AService: string; ASignal: THandle);
    destructor Destroy; override;
    procedure Close;
    { Windows 오류 코드. 0 이면 됐다. }
    function  Open: Cardinal;
    function  TakeNotice(out ANotice: Cardinal): Boolean;
  end;

  TServiceSession = class(TMonitorSession)
  strict private
    FItems: TObjectList<TWatchedService>;
    FMonitor: TServiceMonitor;
    FNextReopen: UInt64;
    FSignal: THandle;
    procedure Changed(AItem: TWatchedService; AState: TServiceState);
    procedure HandleNotices(AItem: TWatchedService);
    procedure Reopen(AItem: TWatchedService);
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TServiceMonitor);
    destructor Destroy; override;
  end;

procedure RaiseService(const AService: string; ACode: Cardinal);
begin
  var Text: string;
  if ACode = ERROR_ACCESS_DENIED then
    Text := SRes(@SServicesDenied, [AService])
  else
    Text := SRes(@SServicesFailed, [AService, SysErrorMessage(ACode)]);

  var Error := EServiceError.Create(Text);
  Error.ErrorCode := ACode;
  raise Error;
end;

{ 0 이면 AError 에 까닭이 있다 }
function TryOpenService(const AService: string; AAccess: Cardinal; out AError: Cardinal): SC_HANDLE;
begin
  Result := 0;
  AError := 0;

  var Manager := OpenSCManagerW(nil, nil, SC_MANAGER_CONNECT);
  if Manager = 0 then
  begin
    AError := GetLastError;
    Exit;
  end;

  Result := OpenServiceW(Manager, PWideChar(AService), AAccess);
  if Result = 0 then
    AError := GetLastError;
  { 서비스의 핸들은 관리자의 것을 닫아도 산다 }
  CloseServiceHandle(Manager);
end;

function OpenServiceOrRaise(const AService: string; AAccess: Cardinal): SC_HANDLE;
begin
  var Code: Cardinal;
  Result := TryOpenService(AService, AAccess, Code);
  if Result = 0 then
    RaiseService(AService, Code);
end;

function StateOf(ANative: Cardinal): TServiceState;
begin
  { SERVICE_STOPPED(1) 부터 SERVICE_PAUSED(7) 까지 차례가 같다 }
  Result := svUnknown;
  if ANative <= Cardinal(Ord(High(TServiceState))) then
    Result := TServiceState(ANative);
end;

function StatusOf(const ANative: SERVICE_STATUS_PROCESS): TServiceStatus;
begin
  Result.State := StateOf(ANative.dwCurrentState);
  Result.ProcessId := ANative.dwProcessId;
  Result.ExitCode := ANative.dwWin32ExitCode;
  Result.ServiceExitCode := ANative.dwServiceSpecificExitCode;
  Result.CanStop := ANative.dwControlsAccepted and SERVICE_ACCEPT_STOP <> 0;
  Result.CanPause := ANative.dwControlsAccepted and SERVICE_ACCEPT_PAUSE_CONTINUE <> 0;
  Result.CheckPoint := ANative.dwCheckPoint;
  Result.WaitHint := ANative.dwWaitHint;
end;

function TryQueryStatus(AHandle: SC_HANDLE; out AStatus: TServiceStatus): Boolean;
begin
  AStatus := Default(TServiceStatus);
  var Native := Default(SERVICE_STATUS_PROCESS);
  var Needed: Cardinal;
  Result := QueryServiceStatusEx(AHandle, SC_STATUS_PROCESS_INFO, @Native, SizeOf(Native), Needed);
  if Result then
    AStatus := StatusOf(Native);
end;

function QueryStatus(const AService: string; AHandle: SC_HANDLE): TServiceStatus;
begin
  if not TryQueryStatus(AHandle, Result) then
    RaiseService(AService, GetLastError);
end;

{ #0 으로 나뉘고 빈 것으로 끝나는 목록 }
procedure SplitDependencies(AList: PWideChar; var AInfo: TServiceInfo);
begin
  if AList = nil then
    Exit;

  while AList^ <> #0 do
  begin
    var Entry := string(AList);
    Inc(AList, Entry.Length + 1);
    { + 로 시작하면 묶음의 이름이다(SC_GROUP_IDENTIFIER) }
    if Entry.StartsWith('+') then
      AInfo.DependencyGroups := AInfo.DependencyGroups + [Entry.Substring(1)]
    else
      AInfo.Dependencies := AInfo.Dependencies + [Entry];
  end;
end;

function StartTypeOf(ANative: Cardinal): TServiceStart;
begin
  case ANative of
    SERVICE_AUTO_START: Result := ssAutomatic;
    SERVICE_DEMAND_START: Result := ssManual;
    SERVICE_DISABLED: Result := ssDisabled;
    SERVICE_BOOT_START: Result := ssBoot;
    SERVICE_SYSTEM_START: Result := ssSystem;
  else
    Result := ssUnknown;
  end;
end;

procedure ReadDescription(AHandle: SC_HANDLE; var AInfo: TServiceInfo);
begin
  { 설명은 8KB 까지다 }
  var Needed: Cardinal := 0;
  var Buffer: TBytes;
  SetLength(Buffer, 8192);
  if not QueryServiceConfig2W(AHandle, SERVICE_CONFIG_DESCRIPTION, @Buffer[0], Length(Buffer), Needed) then
  begin
    AInfo.DescriptionError := GetLastError;
    Exit;
  end;

  var Description: ^SERVICE_DESCRIPTIONW := @Buffer[0];
  AInfo.Description := string(Description.lpDescription);
end;

function TryReadConfig(AHandle: SC_HANDLE; var AInfo: TServiceInfo): Boolean;
begin
  var Needed: Cardinal := 0;
  var Buffer: TBytes;
  SetLength(Buffer, 2048);

  var Config: PQUERY_SERVICE_CONFIGW := @Buffer[0];
  if not QueryServiceConfigW(AHandle, Config, Length(Buffer), Needed) then
  begin
    if GetLastError <> ERROR_INSUFFICIENT_BUFFER then
      Exit(False);

    SetLength(Buffer, Needed);
    Config := @Buffer[0];
    if not QueryServiceConfigW(AHandle, Config, Length(Buffer), Needed) then
      Exit(False);
  end;

  AInfo.StartType := StartTypeOf(Config.dwStartType);
  AInfo.Account := string(Config.lpServiceStartName);
  AInfo.CommandLine := string(Config.lpBinaryPathName);
  if AInfo.DisplayName = '' then
    AInfo.DisplayName := string(Config.lpDisplayName);
  SplitDependencies(Config.lpDependencies, AInfo);

  if AInfo.StartType = ssAutomatic then
  begin
    var Delayed := Default(SERVICE_DELAYED_AUTO_START_INFO);
    if not QueryServiceConfig2W(AHandle, SERVICE_CONFIG_DELAYED_AUTO_START_INFO, @Delayed, SizeOf(Delayed), Needed) then
      Exit(False);
    if Delayed.fDelayedAutostart then
      AInfo.StartType := ssAutomaticDelayed;
  end;

  ReadDescription(AHandle, AInfo);
  Result := True;
end;

procedure ReadConfig(var AInfo: TServiceInfo);
begin
  var Code: Cardinal;
  var Handle := TryOpenService(AInfo.ServiceName, SERVICE_QUERY_CONFIG, Code);
  AInfo.ConfigError := Code;
  if Handle = 0 then
    Exit;

  try
    if TryReadConfig(Handle, AInfo) then
      Exit;

    { 반만 채운 것을 남기지 않는다 }
    Code := GetLastError;
    var Known := AInfo;
    AInfo := Default(TServiceInfo);
    AInfo.ServiceName := Known.ServiceName;
    AInfo.DisplayName := Known.DisplayName;
    AInfo.Status := Known.Status;
    AInfo.ConfigError := Code;
  finally
    CloseServiceHandle(Handle);
  end;
end;

function DependentsOf(const AService: string; AHandle: SC_HANDLE; AActiveOnly: Boolean): TArray<string>;
begin
  Result := nil;
  var Wanted: Cardinal := SERVICE_STATE_ALL;
  if AActiveOnly then
    Wanted := SERVICE_ACTIVE;

  var Buffer: TBytes;
  SetLength(Buffer, 8192);
  var Needed: Cardinal := 0;
  var Count: Cardinal := 0;
  while not EnumDependentServicesW(AHandle, Wanted, @Buffer[0], Length(Buffer), Needed, Count) do
  begin
    var Code := GetLastError;
    if Code <> ERROR_MORE_DATA then
      RaiseService(AService, Code);
    SetLength(Buffer, Cardinal(Length(Buffer)) + Needed);
  end;

  var Entry: PEnumDependents := @Buffer[0];
  for var I := 1 to Integer(Count) do
  begin
    Result := Result + [string(Entry.lpServiceName)];
    Inc(Entry);
  end;
end;

procedure RaiseTimeout(const AService: string; AStarting: Boolean);
begin
  var Text := SRes(if AStarting then @SServicesStartTimeout else @SServicesStopTimeout, [AService]);
  var Error := EServiceTimeout.Create(Text);
  Error.ErrorCode := ERROR_SERVICE_REQUEST_TIMEOUT;
  raise Error;
end;

procedure RaiseStoppedOnStart(const AService: string; const AStatus: TServiceStatus);
begin
  var Reason := SysErrorMessage(AStatus.ExitCode);
  if AStatus.ExitCode = ERROR_SERVICE_SPECIFIC_ERROR then
    Reason := SRes(@SServicesExitCode, [AStatus.ServiceExitCode]);

  var Error := EServiceError.Create(SRes(@SServicesStoppedOnStart, [AService, Reason]));
  Error.ErrorCode := AStatus.ExitCode;
  raise Error;
end;

procedure WaitStarted(const AService: string; AHandle: SC_HANDLE; ATimeoutMs: Cardinal);
begin
  var Waiting := TServiceWait.Start(ATimeoutMs, GetTickCount64);
  while True do
  begin
    var Current := QueryStatus(AService, AHandle);
    if Current.State = svRunning then
      Exit;
    if Current.State = svStopped then
      RaiseStoppedOnStart(AService, Current);
    if Current.State = svPaused then
      raise EServiceError.Create(SRes(@SServicesPaused, [AService]));

    if not Waiting.Continues(Current.CheckPoint, Current.WaitHint, GetTickCount64) then
      RaiseTimeout(AService, True);
    Sleep(TServiceWait.PauseMs(Current.WaitHint));
  end;
end;

{ 정지하라고 하고 정지할 때까지 기다린다. ATimeoutMs 가 0 이면 기다리지 않는다. }
procedure StopAndWait(const AService: string; AHandle: SC_HANDLE; ATimeoutMs: Cardinal);
begin
  var Waiting := TServiceWait.Start(ATimeoutMs, GetTickCount64);
  var Asked := False;
  while True do
  begin
    var Current := QueryStatus(AService, AHandle);
    if Current.State = svStopped then
      Exit;

    if not Asked and (Current.State <> svStopPending) then
    begin
      var Ignored: SERVICE_STATUS;
      if ControlService(AHandle, SERVICE_CONTROL_STOP, Ignored) then
        Asked := True
      else
      begin
        var Code := GetLastError;
        if Code = ERROR_SERVICE_NOT_ACTIVE then
          Exit;
        { 시작하는 중에는 정지를 받지 않는다: 시작이 끝나면 다시 말한다 }
        if (Code <> ERROR_SERVICE_CANNOT_ACCEPT_CTRL) or (Current.State in [svRunning, svPaused]) then
          RaiseService(AService, Code);
      end;
    end;

    if (ATimeoutMs = 0) and (Asked or (Current.State = svStopPending)) then
      Exit;
    if not Waiting.Continues(Current.CheckPoint, Current.WaitHint, GetTickCount64) then
      RaiseTimeout(AService, False);
    Sleep(TServiceWait.PauseMs(Current.WaitHint));
  end;
end;

{$REGION 'TServiceInfo'}
function TServiceInfo.ConfigKnown: Boolean;
begin
  Result := ConfigError = 0;
end;

function TServiceInfo.IsRunning: Boolean;
begin
  Result := Status.State = svRunning;
end;

function TServiceInfo.State: TServiceState;
begin
  Result := Status.State;
end;
{$ENDREGION}

{$REGION 'TServiceWait'}
function TServiceWait.Continues(ACheckPoint, AWaitHint: Cardinal; ATick: UInt64): Boolean;
begin
  if FEndless then
    Exit(True);

  if not FSeen or (ACheckPoint <> FLastCheckPoint) then
  begin
    FSeen := True;
    FLastCheckPoint := ACheckPoint;
    if ATick + AWaitHint > FDeadline then
      FDeadline := ATick + AWaitHint;
    if FDeadline > FCap then
      FDeadline := FCap;
  end;
  Result := ATick < FDeadline;
end;

class function TServiceWait.PauseMs(AWaitHint: Cardinal): Cardinal;
begin
  { Microsoft 는 WaitHint 의 10분의 1을 권한다. 빨리 끝난 것을 늦게 알지 않게 1초를 넘기지 않는다. }
  Result := AWaitHint div 10;
  if Result < 100 then
    Result := 100;
  if Result > 1000 then
    Result := 1000;
end;

class function TServiceWait.Start(ATimeoutMs: Cardinal; ATick: UInt64): TServiceWait;
begin
  Result := Default(TServiceWait);
  Result.FEndless := ATimeoutMs = INFINITE;
  Result.FDeadline := ATick + ATimeoutMs;
  Result.FCap := ATick + UInt64(ATimeoutMs) * 10;
end;
{$ENDREGION}

{$REGION 'TServices'}
class function TServices.Dependents(const AService: string; AActiveOnly: Boolean): TArray<string>;
begin
  var Handle := OpenServiceOrRaise(AService, SERVICE_ENUMERATE_DEPENDENTS);
  try
    Result := DependentsOf(AService, Handle, AActiveOnly);
  finally
    CloseServiceHandle(Handle);
  end;
end;

class function TServices.Exists(const AService: string): Boolean;
begin
  var Code: Cardinal;
  var Handle := TryOpenService(AService, SERVICE_QUERY_STATUS, Code);
  if Handle <> 0 then
  begin
    CloseServiceHandle(Handle);
    Exit(True);
  end;

  { 볼 수 없는 것도 있는 것이다 }
  if Code = ERROR_ACCESS_DENIED then
    Exit(True);
  if (Code <> ERROR_SERVICE_DOES_NOT_EXIST) and (Code <> ERROR_INVALID_NAME) then
    RaiseService(AService, Code);
  Result := False;
end;

class function TServices.Find(const AService: string; out AInfo: TServiceInfo): Boolean;
begin
  AInfo := Default(TServiceInfo);

  var Code: Cardinal;
  var Handle := TryOpenService(AService, SERVICE_QUERY_STATUS, Code);
  if Handle = 0 then
  begin
    if (Code <> ERROR_SERVICE_DOES_NOT_EXIST) and (Code <> ERROR_INVALID_NAME) then
      RaiseService(AService, Code);
    Exit(False);
  end;

  try
    AInfo.ServiceName := AService;
    AInfo.Status := QueryStatus(AService, Handle);
  finally
    CloseServiceHandle(Handle);
  end;
  ReadConfig(AInfo);
  Result := True;
end;

class function TServices.List(AWithConfig, ADrivers: Boolean): TArray<TServiceInfo>;
begin
  Result := nil;
  var Kinds: Cardinal := SERVICE_WIN32;
  if ADrivers then
    Kinds := Kinds or SERVICE_DRIVER;

  var Code: Cardinal := 0;
  var Manager := OpenSCManagerW(nil, nil, SC_MANAGER_CONNECT or SC_MANAGER_ENUMERATE_SERVICE);
  if Manager = 0 then
    Code := GetLastError;

  if Manager <> 0 then
  try
    var Buffer: TBytes;
    SetLength(Buffer, 256 * 1024);
    var Resume: Cardinal := 0;
    var Count := 0;

    { 한 번에 다 담기지 않으면 이어서 읽는다 }
    repeat
      var Needed: Cardinal := 0;
      var Returned: Cardinal := 0;
      Code := 0;
      if not EnumServicesStatusExW(Manager, SC_ENUM_PROCESS_INFO, Kinds, SERVICE_STATE_ALL, @Buffer[0],
        Length(Buffer), Needed, Returned, @Resume, nil) then
        Code := GetLastError;
      if (Code <> 0) and (Code <> ERROR_MORE_DATA) then
        Break;

      SetLength(Result, Count + Integer(Returned));
      var Entry: PEnumServices := @Buffer[0];
      for var I := 1 to Integer(Returned) do
      begin
        Result[Count].ServiceName := string(Entry.lpServiceName);
        Result[Count].DisplayName := string(Entry.lpDisplayName);
        Result[Count].Status := StatusOf(Entry.ServiceStatusProcess);
        Result[Count].ConfigError := SERVICE_CONFIG_NOT_ASKED;
        Inc(Count);
        Inc(Entry);
      end;
    until Code = 0;
  finally
    CloseServiceHandle(Manager);
  end;

  if Code <> 0 then
  begin
    var Error := EServiceError.Create(SRes(@SServicesListFailed, [SysErrorMessage(Code)]));
    Error.ErrorCode := Code;
    raise Error;
  end;

  if not AWithConfig then
    Exit;
  for var I := 0 to High(Result) do
    ReadConfig(Result[I]);
end;

class procedure TServices.Restart(const AService: string; ATimeoutMs: Cardinal);
begin
  { 정지가 끝나야 시작할 수 있다 }
  if ATimeoutMs = 0 then
    ATimeoutMs := SERVICE_DEFAULT_TIMEOUT;

  { 시작할 권한도 정지하기 전에 확인한다 }
  CloseServiceHandle(OpenServiceOrRaise(AService, SERVICE_START));
  for var Dependent in Dependents(AService, True) do
    CloseServiceHandle(OpenServiceOrRaise(Dependent, SERVICE_START));

  var Stopped := Stop(AService, True, ATimeoutMs);
  Start(AService, nil, ATimeoutMs);
  for var I := High(Stopped) downto 0 do
    Start(Stopped[I], nil, ATimeoutMs);
end;

class procedure TServices.Start(const AService: string; const AArguments: TArray<string>; ATimeoutMs: Cardinal);
begin
  var Handle := OpenServiceOrRaise(AService, SERVICE_START or SERVICE_QUERY_STATUS);
  try
    { 받는 쪽의 첫 인자는 서비스 이름이다 }
    var Arguments: TArray<PWideChar> := nil;
    if AArguments <> nil then
    begin
      Arguments := [PWideChar(AService)];
      for var I := 0 to High(AArguments) do
        Arguments := Arguments + [PWideChar(AArguments[I])];
    end;

    var First: Pointer := nil;
    if Arguments <> nil then
      First := @Arguments[0];
    if not StartServiceW(Handle, Length(Arguments), First) then
    begin
      var Code := GetLastError;
      if Code <> ERROR_SERVICE_ALREADY_RUNNING then
        RaiseService(AService, Code);
    end;

    if ATimeoutMs <> 0 then
      WaitStarted(AService, Handle, ATimeoutMs);
  finally
    CloseServiceHandle(Handle);
  end;
end;

class function TServices.Status(const AService: string): TServiceStatus;
begin
  var Handle := OpenServiceOrRaise(AService, SERVICE_QUERY_STATUS);
  try
    Result := QueryStatus(AService, Handle);
  finally
    CloseServiceHandle(Handle);
  end;
end;

class function TServices.Stop(const AService: string; AWithDependents: Boolean; ATimeoutMs: Cardinal): TArray<string>;
begin
  Result := nil;
  var Handles: TArray<SC_HANDLE> := nil;
  var Handle := OpenServiceOrRaise(AService, SERVICE_STOP or SERVICE_QUERY_STATUS or SERVICE_ENUMERATE_DEPENDENTS);
  try
    if QueryStatus(AService, Handle).State = svStopped then
      Exit;

    var Running := DependentsOf(AService, Handle, True);
    if (Running <> nil) and not AWithDependents then
    begin
      var Error := EServiceError.Create(SRes(@SServicesHasDependents, [AService, string.Join(', ', Running)]));
      Error.ErrorCode := ERROR_DEPENDENT_SERVICES_RUNNING;
      raise Error;
    end;

    for var Dependent in Running do
      Handles := Handles + [OpenServiceOrRaise(Dependent, SERVICE_STOP or SERVICE_QUERY_STATUS)];

    var DependentTimeout := ATimeoutMs;
    if DependentTimeout = 0 then
      DependentTimeout := SERVICE_DEFAULT_TIMEOUT;
    for var I := 0 to High(Running) do
    begin
      StopAndWait(Running[I], Handles[I], DependentTimeout);
      Result := Result + [Running[I]];
    end;

    StopAndWait(AService, Handle, ATimeoutMs);
  finally
    for var Dependent in Handles do
      CloseServiceHandle(Dependent);
    CloseServiceHandle(Handle);
  end;
end;

class function TServices.WaitFor(const AService: string; AState: TServiceState; ATimeoutMs: Cardinal): Boolean;
begin
  var Handle := OpenServiceOrRaise(AService, SERVICE_QUERY_STATUS);
  try
    var Started := GetTickCount64;
    while QueryStatus(AService, Handle).State <> AState do
    begin
      if (ATimeoutMs <> INFINITE) and (GetTickCount64 - Started >= ATimeoutMs) then
        Exit(False);
      Sleep(100);
    end;
    Result := True;
  finally
    CloseServiceHandle(Handle);
  end;
end;
{$ENDREGION}

{ Windows 의 스레드에서 온다: 적어 두고 세션을 깨우기만 한다 }
procedure ServiceNotice(ANotice: Cardinal; AContext: Pointer); stdcall;
begin
  var Item := TWatchedService(AContext);
  TMonitor.Enter(Item);
  try
    Item.Notices.Enqueue(ANotice);
  finally
    TMonitor.Exit(Item);
  end;
  SetEvent(Item.Signal);
end;

{$REGION 'TWatchedService'}
constructor TWatchedService.Create(const AService: string; ASignal: THandle);
begin
  inherited Create;
  ServiceName := AService;
  Signal := ASignal;
  Notices := TQueue<Cardinal>.Create;
end;

destructor TWatchedService.Destroy;
begin
  Close;
  Notices.Free;
  inherited;
end;

procedure TWatchedService.Close;
begin
  { 도는 콜백이 끝날 때까지 기다린다. 콜백은 잠깐 적어 두기만 한다. }
  if Subscription <> 0 then
    UnsubscribeServiceChangeNotifications(Subscription);
  Subscription := 0;

  { 쥐고 있으면 서비스의 삭제가 끝나지 않는다 }
  if Handle <> 0 then
    CloseServiceHandle(Handle);
  Handle := 0;
end;

function TWatchedService.Open: Cardinal;
begin
  Handle := TryOpenService(ServiceName, SERVICE_QUERY_STATUS, Result);
  if Handle = 0 then
    Exit;

  { 등록하기 전에 읽는다: 그 사이에 바뀌면 알림의 상태가 이것과 달라 놓치지 않는다 }
  var Current: TServiceStatus;
  if not TryQueryStatus(Handle, Current) then
    Result := GetLastError
  else
    Result := SubscribeServiceChangeNotifications(Handle, SC_EVENT_STATUS_CHANGE, @ServiceNotice, Self, Subscription);

  if Result <> 0 then
  begin
    Subscription := 0;
    Close;
    Exit;
  end;
  LastState := Current.State;

  { 등록하는 사이에 바뀐 것은 알림이 오지 않았을 수 있다 }
  if TryQueryStatus(Handle, Current) and (Current.State <> LastState) then
    ServiceNotice(1 shl (Ord(Current.State) - 1), Self);
end;

function TWatchedService.TakeNotice(out ANotice: Cardinal): Boolean;
begin
  ANotice := 0;
  TMonitor.Enter(Self);
  try
    Result := Notices.Count > 0;
    if Result then
      ANotice := Notices.Dequeue;
  finally
    TMonitor.Exit(Self);
  end;
end;
{$ENDREGION}

{$REGION 'TServiceSession'}
constructor TServiceSession.Create(AMonitor: TServiceMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FItems := TObjectList<TWatchedService>.Create(True);
  FSignal := CreateEvent(nil, False, False, nil);
  if FSignal = 0 then
    RaiseLastOSError;

  for var Line in AMonitor.Services do
  begin
    if Line.Trim <> '' then
      FItems.Add(TWatchedService.Create(Line.Trim, FSignal));
  end;
end;

destructor TServiceSession.Destroy;
begin
  FItems.Free;
  if FSignal <> 0 then
    CloseHandle(FSignal);
  inherited;
end;

procedure TServiceSession.Changed(AItem: TWatchedService; AState: TServiceState);
begin
  if (AState = AItem.LastState) or (AState = svUnknown) then
    Exit;

  var Change: TServiceChange;
  Change.ServiceName := AItem.ServiceName;
  Change.OldState := AItem.LastState;
  Change.State := AState;
  TryQueryStatus(AItem.Handle, Change.Status);
  AItem.LastState := AState;

  var Monitor := FMonitor;
  Post(
    procedure
    begin
      Monitor.DoChange(Change);
    end);
end;

procedure TServiceSession.Close;
begin
  for var Item in FItems do
    Item.Close;
end;

procedure TServiceSession.HandleNotices(AItem: TWatchedService);
begin
  var Notice: Cardinal;
  while AItem.TakeNotice(Notice) do
  begin
    if AItem.Lost then
      Continue;

    { 알림의 비트는 SERVICE_STOPPED 부터의 차례와 같다 }
    for var State := svStopped to High(TServiceState) do
    begin
      if Notice and (Cardinal(1) shl (Ord(State) - 1)) <> 0 then
        Changed(AItem, State);
    end;

    if Notice and DELETED_NOTICES = 0 then
      Continue;

    AItem.Close;
    AItem.Lost := True;
    FNextReopen := GetTickCount64 + REOPEN_MS;
    PostError(ERROR_SERVICE_DOES_NOT_EXIST, SRes(@SServicesDeleted, [AItem.ServiceName]));
  end;
end;

procedure TServiceSession.Open;
begin
  if FItems.Count = 0 then
    raise EServiceError.Create(SRes(@SServicesNothingToWatch));

  for var Item in FItems do
  begin
    var Code := Item.Open;
    if Code <> 0 then
      RaiseService(Item.ServiceName, Code);
  end;
end;

procedure TServiceSession.Reopen(AItem: TWatchedService);
begin
  if not AItem.Lost or (AItem.Open <> 0) then
    Exit;

  AItem.Lost := False;
  var Current := AItem.LastState;
  AItem.LastState := svUnknown;
  Changed(AItem, Current);
end;

procedure TServiceSession.Run;
begin
  while True do
  begin
    var Timeout: Cardinal := INFINITE;
    for var Item in FItems do
    begin
      if Item.Lost then
        Timeout := REOPEN_MS;
    end;

    var Ignored: Integer;
    if Wait([FSignal], Timeout, Ignored) = mwStopped then
      Exit;

    for var Item in FItems do
      HandleNotices(Item);

    if (Timeout = INFINITE) or (GetTickCount64 < FNextReopen) then
      Continue;
    FNextReopen := GetTickCount64 + REOPEN_MS;
    for var Item in FItems do
      Reopen(Item);
  end;
end;
{$ENDREGION}

{$REGION 'TServiceMonitor'}
constructor TServiceMonitor.Create(AOwner: TComponent);
begin
  inherited;
  var Names := TStringList.Create;
  Names.OnChange := ServicesChanged;
  FServices := Names;
end;

destructor TServiceMonitor.Destroy;
begin
  FServices.Free;
  inherited;
end;

function TServiceMonitor.CreateSession: IMonitorSession;
begin
  Result := TServiceSession.Create(Self);
end;

procedure TServiceMonitor.DoChange(const AChange: TServiceChange);
begin
  if Assigned(FOnChange) then
    FOnChange(Self, AChange);
end;

procedure TServiceMonitor.ServicesChanged(Sender: TObject);
begin
  Restart;
end;

procedure TServiceMonitor.SetServices(AValue: TStrings);
begin
  FServices.Assign(AValue);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ServicesResStrings: array[0..10] of TResStringItem;

initialization
  ServicesResStrings[0].Res := @SServicesFailed; ServicesResStrings[0].Name := 'SServicesFailed';
  ServicesResStrings[1].Res := @SServicesDenied; ServicesResStrings[1].Name := 'SServicesDenied';
  ServicesResStrings[2].Res := @SServicesListFailed; ServicesResStrings[2].Name := 'SServicesListFailed';
  ServicesResStrings[3].Res := @SServicesHasDependents; ServicesResStrings[3].Name := 'SServicesHasDependents';
  ServicesResStrings[4].Res := @SServicesStoppedOnStart; ServicesResStrings[4].Name := 'SServicesStoppedOnStart';
  ServicesResStrings[5].Res := @SServicesExitCode; ServicesResStrings[5].Name := 'SServicesExitCode';
  ServicesResStrings[6].Res := @SServicesPaused; ServicesResStrings[6].Name := 'SServicesPaused';
  ServicesResStrings[7].Res := @SServicesStartTimeout; ServicesResStrings[7].Name := 'SServicesStartTimeout';
  ServicesResStrings[8].Res := @SServicesStopTimeout; ServicesResStrings[8].Name := 'SServicesStopTimeout';
  ServicesResStrings[9].Res := @SServicesNothingToWatch; ServicesResStrings[9].Name := 'SServicesNothingToWatch';
  ServicesResStrings[10].Res := @SServicesDeleted; ServicesResStrings[10].Name := 'SServicesDeleted';
  RegisterLangStrings('System.Services', ServicesResStrings);

finalization
  UnregisterLangStrings(ServicesResStrings);

end.
