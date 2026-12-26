/// <summary>
///   Windows 서비스를 나열하고, 상태를 보고, 시작하고 정지합니다. 상태가 바뀌는 것을 알리는 컴포넌트가 함께 있습니다.
/// </summary>
/// <remarks>
///   <code>
///   var Info: TServiceInfo;
///   if TServices.Find('MSSQLSERVER', Info) and (Info.State = svStopped) then
///     TServices.Start('MSSQLSERVER');
///   </code>
///   <para>목록과 상태는 관리자가 아니어도 볼 수 있다. 시작과 정지는 대개 관리자 권한이 필요하고, 없으면
///   <see cref="EServiceError"/> 가 난다(<c>ErrorCode</c> 5).</para>
///   <para>서비스 이름은 표시 이름이 아니라 짧은 이름(<c>EventLog</c>)이고, 대소문자를 가리지 않는다.</para>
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
  /// <summary>시작과 정지가 끝나기를 기다리는 기본 시간(ms).</summary>
  SERVICE_DEFAULT_TIMEOUT = 30000;

type
  /// <summary>서비스를 다루지 못했을 때의 예외. <c>ErrorCode</c> 는 Windows 오류 코드.</summary>
  EServiceError = class(EOSError);
  /// <summary>정한 시간 안에 시작이나 정지가 끝나지 않았다. 서비스는 계속하고 있을 수 있다.</summary>
  EServiceTimeout = class(EServiceError);

  /// <summary>서비스의 상태. <c>svUnknown</c> 은 얻지 못했다는 뜻이다.</summary>
  TServiceState = (svUnknown, svStopped, svStartPending, svStopPending, svRunning, svContinuePending, svPausePending,
    svPaused);

  /// <summary>시작 유형. <c>ssUnknown</c> 은 얻지 못했다는 뜻이다(<see cref="TServiceInfo.ConfigError"/>).</summary>
  TServiceStart = (ssUnknown, ssAutomatic, ssAutomaticDelayed, ssManual, ssDisabled, ssBoot, ssSystem);

  /// <summary>지금 상태.</summary>
  TServiceStatus = record
    State: TServiceState;
    /// <summary>서비스가 도는 프로세스. 정지했으면 0. 여러 서비스가 한 프로세스를 함께 쓸 수 있다.</summary>
    ProcessId: Cardinal;
    /// <summary>정지한 까닭의 Windows 오류 코드. 1066 이면 <c>ServiceExitCode</c> 에 서비스가 정한 값이 있다.</summary>
    ExitCode: Cardinal;
    ServiceExitCode: Cardinal;
    CanStop: Boolean;
    CanPause: Boolean;
    /// <summary>시작이나 정지가 나아갈 때마다 늘어나는 값과, 다음 소식까지 걸린다고 알린 시간(ms).</summary>
    CheckPoint: Cardinal;
    WaitHint: Cardinal;
  end;

  /// <summary>서비스 하나.</summary>
  TServiceInfo = record
    ServiceName: string;
    DisplayName: string;
    Status: TServiceStatus;

    /// <summary>
    ///   아래의 설정을 얻지 못한 까닭의 Windows 오류 코드. 0 이면 얻었다. 0 이 아니면 아래는 비어 있고, 그것은
    ///   "없음"이 아니라 "모름"이다.
    /// </summary>
    ConfigError: Cardinal;
    StartType: TServiceStart;
    /// <summary>실행 계정(<c>LocalSystem</c>, <c>NT AUTHORITY\NetworkService</c> …).</summary>
    Account: string;
    /// <summary>실행 파일과 인자.</summary>
    CommandLine: string;
    /// <summary>설명. 설명은 서비스의 자원 파일에서 오므로 다른 설정을 얻었어도 못 얻을 수 있다(<c>DescriptionError</c>).</summary>
    Description: string;
    /// <summary>설명을 얻지 못한 까닭의 Windows 오류 코드. 0 인데 비었으면 설명이 없는 서비스다.</summary>
    DescriptionError: Cardinal;
    /// <summary>먼저 돌고 있어야 하는 서비스들.</summary>
    Dependencies: TArray<string>;
    /// <summary>먼저 돌고 있어야 하는 서비스 묶음들.</summary>
    DependencyGroups: TArray<string>;

    function State: TServiceState;
    function IsRunning: Boolean;
    /// <summary>설정을 얻었는지.</summary>
    function ConfigKnown: Boolean;
  end;

  /// <summary>시작이나 정지를 얼마나 더 기다릴지 정한다.</summary>
  /// <remarks>
  ///   정한 시간이 지나면 그만두지만, 서비스가 나아가고 있다고 알리면(<c>CheckPoint</c> 가 바뀌면) 그때부터 서비스가 말한
  ///   시간(<c>WaitHint</c>)만큼은 더 기다린다. 그래도 정한 시간의 10배를 넘기지 않는다.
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
    /// <summary>더 기다릴지. 상태를 물을 때마다 부른다.</summary>
    function Continues(ACheckPoint, AWaitHint: Cardinal; ATick: UInt64): Boolean;
    /// <summary>다음에 상태를 물을 때까지 쉴 시간(ms).</summary>
    class function PauseMs(AWaitHint: Cardinal): Cardinal; static;
  end;

  /// <summary>서비스 조회와 시작, 정지.</summary>
  TServices = class
  public
    /// <summary>서비스 모두.</summary>
    /// <param name="AWithConfig">시작 유형, 계정, 설명, 의존 관계도 읽는다. False 면 이름과 상태만 읽어 빠르고, <c>ConfigError</c> 는 -1(묻지 않음)이다.</param>
    /// <param name="ADrivers">장치 드라이버도 넣는다.</param>
    class function List(AWithConfig: Boolean = True; ADrivers: Boolean = False): TArray<TServiceInfo>; static;
    /// <summary>서비스 하나를 찾는다. 없으면 False, 볼 수 없으면 예외.</summary>
    class function Find(const AService: string; out AInfo: TServiceInfo): Boolean; static;
    /// <summary>그 서비스가 있는지.</summary>
    class function Exists(const AService: string): Boolean; static;
    /// <summary>지금 상태. 그런 서비스가 없으면 예외.</summary>
    class function Status(const AService: string): TServiceStatus; static;
    /// <summary>이 서비스가 돌아야 도는 서비스들. 정지할 차례대로.</summary>
    /// <param name="AActiveOnly">지금 돌고 있는 것만.</param>
    class function Dependents(const AService: string; AActiveOnly: Boolean = False): TArray<string>; static;

    /// <summary>시작하고, 돌 때까지 기다린다. 이미 돌고 있으면 그대로 돌아온다. 의존하는 서비스는 Windows 가 먼저 시작한다.</summary>
    /// <param name="ATimeoutMs">기다릴 시간. 0 이면 시작하라고만 하고 기다리지 않는다. <see cref="TServiceWait"/> 참조.</param>
    /// <exception cref="EServiceError">권한이 없거나, 사용 안 함이거나, 시작하다가 정지한 경우</exception>
    /// <exception cref="EServiceTimeout">시간 안에 시작이 끝나지 않은 경우</exception>
    class procedure Start(const AService: string; const AArguments: TArray<string> = nil;
      ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT); static;
    /// <summary>정지하고, 정지할 때까지 기다린다. 이미 정지했으면 그대로 돌아온다.</summary>
    /// <param name="AWithDependents">이 서비스에 의존해 돌고 있는 서비스도 먼저 정지한다. False 인데 그런 서비스가 있으면 아무것도 정지하지 않고 예외가 난다.</param>
    /// <param name="ATimeoutMs">서비스마다 기다릴 시간. 0 이면 정지하라고만 하고 기다리지 않는다. <c>AWithDependents</c> 와 함께 쓰면 의존 서비스는 기본 시간을 기다린다.</param>
    /// <returns>함께 정지한 서비스들, 정지한 차례대로. 다시 시작할 때는 거꾸로 한다.</returns>
    /// <remarks>권한은 하나도 정지하기 전에 모두 확인한다.</remarks>
    class function Stop(const AService: string; AWithDependents: Boolean = False;
      ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT): TArray<string>; static;
    /// <summary>정지했다가 시작한다. 함께 정지한 의존 서비스도 다시 시작한다.</summary>
    class procedure Restart(const AService: string; ATimeoutMs: Cardinal = SERVICE_DEFAULT_TIMEOUT); static;
    /// <summary>그 상태가 될 때까지 기다린다. 시간 안에 되면 True.</summary>
    class function WaitFor(const AService: string; AState: TServiceState; ATimeoutMs: Cardinal): Boolean; static;
  end;

  /// <summary>서비스의 상태가 바뀐 일 하나.</summary>
  TServiceChange = record
    ServiceName: string;
    /// <summary>바뀌기 전의 상태. 없던 서비스가 생겼으면 <c>svUnknown</c>.</summary>
    OldState: TServiceState;
    State: TServiceState;
    /// <summary>알린 순간에 읽은 상태. 그 사이에 또 바뀌었으면 <c>State</c> 와 다를 수 있다.</summary>
    Status: TServiceStatus;
  end;

  TServiceChangeEvent = procedure(Sender: TObject; const AChange: TServiceChange) of object;

  /// <summary>서비스들의 상태가 바뀌는 것을 알린다. 관리자가 아니어도 된다.</summary>
  /// <remarks>
  ///   켤 때 없는 서비스가 있으면 예외가 난다. 켠 뒤에 서비스가 삭제되면 <c>OnError</c> 로 알리고, 다시 설치되면
  ///   <c>OnChange</c> 가 온다(<c>OldState = svUnknown</c>).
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
    /// <summary>감시할 서비스의 이름, 한 줄에 하나.</summary>
    property Services: TStrings read FServices write SetServices;

    /// <summary>상태가 바뀌었을 때. 켤 때의 상태는 알리지 않는다.</summary>
    property OnChange: TServiceChangeEvent read FOnChange write FOnChange;
  end;

const
  /// <summary><see cref="TServices.List"/> 가 설정을 묻지 않았을 때의 <c>ConfigError</c>.</summary>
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
