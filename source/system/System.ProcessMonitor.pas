/// <summary>
///   Process monitoring component. Measures CPU, memory and I/O per process and reports starts and exits.
/// </summary>
/// <remarks>
///   <code>
///   ProcessMonitor1.Names := 'OrderServer.exe';
///   ProcessMonitor1.Active := True;
///
///   procedure TMainForm.ProcessMonitor1Exit(Sender: TObject; const AProcess: TProcessExit);
///   begin
///     if AProcess.CodeKnown and (AProcess.ExitCode &lt;&gt; 0) then
///       ShowWarning(Format('%s: %d', [AProcess.Process.Name, AProcess.ExitCode]));
///   end;
///   </code>
///
///   <para>It looks repeatedly. Lists are compared every <c>IntervalMs</c>, so processes that start and end in
///   between are not reported. A shorter interval misses fewer and uses more CPU of this PC. To record every start
///   without loss, use Windows audit policy and the event log.</para>
///   <para>Rights. Without administrator rights some processes made by Windows (System, csrss etc.) and
///   protected processes show only their name. Such items have non-zero <c>AccessError</c>, and their 0 for CPU and
///   memory means "unknown". Programs of other users may be like that too.</para>
/// </remarks>
unit System.ProcessMonitor;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when processes cannot be read. <c>ErrorCode</c> is the Windows error code.</summary>
  EProcessMonitor = class(EOSError);

  /// <summary>One process at one moment.</summary>
  TProcessSample = record
    Pid: Cardinal;
    ParentPid: Cardinal;
    SessionId: Cardinal;
    /// <summary>Executable name (no path).</summary>
    Name: string;
    /// <summary>Full path of the executable. Empty without rights.</summary>
    Path: string;
    /// <summary>Start time (this PC's time). 0 if unknown.</summary>
    StartTime: TDateTime;

    /// <summary>Share of the whole PC's CPU used (0~100). Means the same as the Task Manager value.</summary>
    CpuPercent: Double;
    /// <summary>CPU time used since start (seconds). Summed over cores.</summary>
    CpuSeconds: Double;
    /// <summary>Memory used only by this process (bytes). Watch leaks with this value.</summary>
    PrivateBytes: UInt64;
    /// <summary>Memory in RAM now (bytes). Includes what is shared with other processes.</summary>
    WorkingSet: UInt64;
    HandleCount: Cardinal;

    /// <summary>Amount read and written since start (bytes). Includes network and pipes, not only files.</summary>
    ReadBytes: UInt64;
    WriteBytes: UInt64;
    ReadPerSecond: Double;
    WritePerSecond: Double;

    /// <summary>If False it was measured for the first time, so <c>CpuPercent</c> and per-second amounts are unknown yet.</summary>
    RatesKnown: Boolean;
    /// <summary>Windows error code for why details could not be read. 5 means no rights.</summary>
    AccessError: Cardinal;
  end;

  /// <summary>A process that ended.</summary>
  TProcessExit = record
    /// <summary>Last measurement before it ended.</summary>
    Process: TProcessSample;
    ExitCode: Cardinal;
    /// <summary>If False, exit code and exit time are unknown for lack of rights.</summary>
    CodeKnown: Boolean;
    ExitTime: TDateTime;
  end;

  /// <summary>Measures processes. Used on one thread. May be used directly without the monitoring component.</summary>
  /// <remarks>Holds process handles, so it does not reopen at every measurement. A handle does not keep a process from
  /// ending.</remarks>
  TProcessSampler = class
  strict private
    type
      TWatched = class
      public
        CanWait: Boolean;
        Cpu: UInt64;
        Handle: THandle;
        Sample: TProcessSample;
        Seen: Boolean;
        Tick: Int64;
        destructor Destroy; override;
      end;
    var
      FMasks: TArray<string>;
      FProcessors: Cardinal;
      FStarted: Boolean;
      FWatched: TObjectDictionary<Cardinal, TWatched>;
    function  EndOf(AItem: TWatched): TProcessExit;
    function  Matches(const AName: string): Boolean;
    procedure Measure(AItem: TWatched);
    function  Open(const APid, AParentPid: Cardinal; const AName: string): TWatched;
  public
    /// <param name="ANames">Executable names to watch (<c>a.exe;b*.exe</c>). All if empty.</param>
    constructor Create(const ANames: string = '');
    destructor Destroy; override;

    /// <summary>Measures again. Processes already running at the first call are not put into <c>AStarted</c>.</summary>
    procedure Update(out AStarted: TArray<TProcessSample>; out AEnded: TArray<TProcessExit>);
    /// <summary>Last measurements, ordered by Pid.</summary>
    function  Samples: TArray<TProcessSample>;
  end;

  TProcessSampleEvent = procedure(Sender: TObject; const AProcess: TProcessSample) of object;
  TProcessSamplesEvent = procedure(Sender: TObject; const AProcesses: TArray<TProcessSample>) of object;
  TProcessExitEvent = procedure(Sender: TObject; const AProcess: TProcessExit) of object;

  /// <summary>Process monitoring.</summary>
  TProcessMonitor = class(TSystemMonitor)
  strict private
    FIntervalMs: Cardinal;
    FNames: string;

    FOnExit: TProcessExitEvent;
    FOnSample: TProcessSamplesEvent;
    FOnStart: TProcessSampleEvent;
    procedure SetIntervalMs(AValue: Cardinal);
    procedure SetNames(const AValue: string);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoExit(const AProcess: TProcessExit);
    procedure DoSample(const AProcesses: TArray<TProcessSample>);
    procedure DoStart(const AProcess: TProcessSample);
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Measurement interval (ms). Below 100 is taken as 100.</summary>
    property IntervalMs: Cardinal read FIntervalMs write SetIntervalMs default 2000;
    /// <summary>Executable names to watch: <c>OrderServer.exe;Label*.exe</c>. Watches all if empty.</summary>
    property Names: string read FNames write SetNames;

    /// <summary>When one ended.</summary>
    property OnExit: TProcessExitEvent read FOnExit write FOnExit;
    /// <summary>At each measurement. Skips that turn if the previous event has not finished. First event one interval after turning on.</summary>
    property OnSample: TProcessSamplesEvent read FOnSample write FOnSample;
    /// <summary>When one started. Those already running at turn-on do not arrive.</summary>
    property OnStart: TProcessSampleEvent read FOnStart write FOnStart;
  end;

resourcestring
  SProcessesListFailed = '프로세스 목록을 읽지 못했습니다.';

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Lang,
  System.Masks,
  System.Process,
  Winapi.Windows,
  Win32.Foundation,
  Win32.System.ProcessStatus,
  Win32.System.Threading;
{$ENDREGION}

const
  DEFAULT_INTERVAL_MS = 2000;
  MIN_INTERVAL_MS = 100;
  { FILETIME 의 눈금: 100ns }
  TICKS_PER_SECOND = 10000000;

type
  TProcessSession = class(TMonitorSession)
  strict private
    FIntervalMs: Cardinal;
    FMonitor: TProcessMonitor;
    FNames: string;
    FSampler: TProcessSampler;
    procedure PostExit(const AProcess: TProcessExit);
    procedure PostSamples;
    procedure PostStart(const AProcess: TProcessSample);
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TProcessMonitor);
  end;

function TicksOf(const ATime: TFileTime): UInt64;
begin
  Result := (UInt64(ATime.dwHighDateTime) shl 32) or ATime.dwLowDateTime;
end;

function LocalTime(const ATime: TFileTime): TDateTime;
begin
  Result := 0;
  var Universal, Here: TSystemTime;
  if (TicksOf(ATime) <> 0) and FileTimeToSystemTime(ATime, Universal) and SystemTimeToTzSpecificLocalTime(nil, Universal, Here) then
    Result := SystemTimeToDateTime(Here);
end;

{$REGION 'TProcessSampler'}
destructor TProcessSampler.TWatched.Destroy;
begin
  if Handle <> 0 then
    CloseHandle(Handle);
  inherited;
end;

constructor TProcessSampler.Create(const ANames: string);
begin
  inherited Create;
  FWatched := TObjectDictionary<Cardinal, TWatched>.Create([doOwnsValues]);
  FProcessors := GetActiveProcessorCount(ALL_PROCESSOR_GROUPS);
  if FProcessors = 0 then
    FProcessors := 1;
  for var Mask in ANames.Split([';']) do
  begin
    if Mask.Trim <> '' then
      FMasks := FMasks + [Mask.Trim];
  end;
end;

destructor TProcessSampler.Destroy;
begin
  FWatched.Free;
  inherited;
end;

function TProcessSampler.EndOf(AItem: TWatched): TProcessExit;
begin
  Result := Default(TProcessExit);
  Result.Process := AItem.Sample;
  if AItem.Handle = 0 then
    Exit;

  var Created, Exited, Kernel, User: TFileTime;
  Result.CodeKnown := GetExitCodeProcess(AItem.Handle, Result.ExitCode);
  if GetProcessTimes(AItem.Handle, Created, Exited, Kernel, User) then
    Result.ExitTime := LocalTime(Exited);
end;

function TProcessSampler.Matches(const AName: string): Boolean;
begin
  Result := FMasks = nil;
  for var Mask in FMasks do
  begin
    if MatchesMask(AName, Mask) then
      Exit(True);
  end;
end;

procedure TProcessSampler.Measure(AItem: TWatched);
begin
  if AItem.Handle = 0 then
    Exit;

  var Tick, Frequency: Int64;
  QueryPerformanceCounter(Tick);
  QueryPerformanceFrequency(Frequency);
  AItem.Sample.AccessError := 0;

  var Created, Exited, Kernel, User: TFileTime;
  if not GetProcessTimes(AItem.Handle, Created, Exited, Kernel, User) then
  begin
    AItem.Sample.AccessError := GetLastError;
    Exit;
  end;
  AItem.Sample.StartTime := LocalTime(Created);

  var Counters := Default(IO_COUNTERS);
  if not Win32.System.Threading.GetProcessIoCounters(AItem.Handle, Counters) then
    AItem.Sample.AccessError := GetLastError;

  var Cpu := TicksOf(Kernel) + TicksOf(User);
  var Seconds := (Tick - AItem.Tick) / Frequency;
  AItem.Sample.RatesKnown := (AItem.Tick <> 0) and (Seconds > 0);
  if AItem.Sample.RatesKnown then
  begin
    AItem.Sample.CpuPercent := (Cpu - AItem.Cpu) / TICKS_PER_SECOND / Seconds / FProcessors * 100;
    { 시계의 눈금이 서로 달라 조금 넘을 수 있다 }
    if AItem.Sample.CpuPercent > 100 then
      AItem.Sample.CpuPercent := 100;
    if AItem.Sample.AccessError = 0 then
    begin
      AItem.Sample.ReadPerSecond := (Counters.ReadTransferCount - AItem.Sample.ReadBytes) / Seconds;
      AItem.Sample.WritePerSecond := (Counters.WriteTransferCount - AItem.Sample.WriteBytes) / Seconds;
    end;
  end;
  if AItem.Sample.AccessError = 0 then
  begin
    AItem.Sample.ReadBytes := Counters.ReadTransferCount;
    AItem.Sample.WriteBytes := Counters.WriteTransferCount;
  end;
  AItem.Sample.CpuSeconds := Cpu / TICKS_PER_SECOND;
  AItem.Cpu := Cpu;
  AItem.Tick := Tick;

  var Memory := Default(PROCESS_MEMORY_COUNTERS_EX);
  Memory.cb := SizeOf(Memory);
  if K32GetProcessMemoryInfo(AItem.Handle, PPROCESS_MEMORY_COUNTERS(@Memory), SizeOf(Memory)) then
  begin
    AItem.Sample.PrivateBytes := Memory.PrivateUsage;
    AItem.Sample.WorkingSet := Memory.WorkingSetSize;
  end
  else
    AItem.Sample.AccessError := GetLastError;

  if not Win32.System.Threading.GetProcessHandleCount(AItem.Handle, AItem.Sample.HandleCount) then
    AItem.Sample.AccessError := GetLastError;
end;

function TProcessSampler.Open(const APid, AParentPid: Cardinal; const AName: string): TWatched;
begin
  Result := TWatched.Create;
  Result.Sample.Pid := APid;
  Result.Sample.ParentPid := AParentPid;
  Result.Sample.Name := AName;
  ProcessIdToSessionId(APid, Result.Sample.SessionId);

  Result.Handle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION or SYNCHRONIZE, False, APid);
  Result.CanWait := Result.Handle <> 0;
  if Result.Handle = 0 then
    Result.Handle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, APid);
  if Result.Handle = 0 then
  begin
    Result.Sample.AccessError := GetLastError;
    Exit;
  end;

  var Buffer: array[0..2047] of WideChar;
  var Size: Cardinal := Length(Buffer);
  if QueryFullProcessImageNameW(Result.Handle, 0, @Buffer[0], Size) then
    SetString(Result.Sample.Path, PWideChar(@Buffer[0]), Size);
end;

function TProcessSampler.Samples: TArray<TProcessSample>;
begin
  SetLength(Result, FWatched.Count);
  var Count := 0;
  for var Item in FWatched.Values do
  begin
    Result[Count] := Item.Sample;
    Inc(Count);
  end;
  TArray.Sort<TProcessSample>(Result, TComparer<TProcessSample>.Construct(
    function(const ALeft, ARight: TProcessSample): Integer
    begin
      Result := Ord(ALeft.Pid > ARight.Pid) - Ord(ALeft.Pid < ARight.Pid);
    end));
end;

procedure TProcessSampler.Update(out AStarted: TArray<TProcessSample>; out AEnded: TArray<TProcessExit>);
begin
  AStarted := nil;
  AEnded := nil;

  { 이 프로그램이라도 들어 있다: 비었으면 읽지 못한 것이다 }
  var Listed := TProcess.ListBasic;
  if Listed = nil then
    raise EProcessMonitor.Create(SRes(@SProcessesListFailed));

  for var Item in FWatched.Values do
    Item.Seen := False;

  for var Info in Listed do
  begin
    { 0 은 쉬는 CPU 를 나타내는 자리다 }
    if (Info.Pid = 0) or not Matches(Info.Name) then
      Continue;

    var Item: TWatched;
    if FWatched.TryGetValue(Info.Pid, Item) then
    begin
      { 핸들을 쥔 동안에는 번호를 다시 쓰지 않는다. 핸들이 없으면 다른 프로세스가 그 번호를 쓰는지 본다. }
      if (Item.Handle <> 0) or (SameText(Item.Sample.Name, Info.Name) and (Item.Sample.ParentPid = Info.ParentPid)) then
      begin
        Item.Seen := True;
        Continue;
      end;
      AEnded := AEnded + [EndOf(Item)];
      FWatched.Remove(Info.Pid);
    end;

    Item := Open(Info.Pid, Info.ParentPid, Info.Name);
    { 끝났지만 다른 프로그램이 핸들을 쥐고 있어 목록에 남은 것 }
    if Item.CanWait and (WaitForSingleObject(Item.Handle, 0) = WAIT_OBJECT_0) then
    begin
      Item.Free;
      Continue;
    end;
    Item.Seen := True;
    FWatched.Add(Info.Pid, Item);
    if FStarted then
    begin
      Measure(Item);
      AStarted := AStarted + [Item.Sample];
    end;
  end;

  for var Pid in FWatched.Keys.ToArray do
  begin
    var Item := FWatched[Pid];
    var Ended := not Item.Seen;
    if Item.CanWait then
      Ended := WaitForSingleObject(Item.Handle, 0) = WAIT_OBJECT_0;
    if not Ended then
    begin
      Measure(Item);
      Continue;
    end;
    AEnded := AEnded + [EndOf(Item)];
    FWatched.Remove(Pid);
  end;
  FStarted := True;
end;
{$ENDREGION}

{$REGION 'TProcessSession'}
constructor TProcessSession.Create(AMonitor: TProcessMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FNames := AMonitor.Names;
  FIntervalMs := AMonitor.IntervalMs;
  if FIntervalMs < MIN_INTERVAL_MS then
    FIntervalMs := MIN_INTERVAL_MS;
end;

procedure TProcessSession.Close;
begin
  FreeAndNil(FSampler);
end;

procedure TProcessSession.Open;
begin
  FSampler := TProcessSampler.Create(FNames);
  var Started: TArray<TProcessSample>;
  var Ended: TArray<TProcessExit>;
  FSampler.Update(Started, Ended);
end;

procedure TProcessSession.PostExit(const AProcess: TProcessExit);
begin
  var Monitor := FMonitor;
  var Process := AProcess;
  Post(
    procedure
    begin
      Monitor.DoExit(Process);
    end);
end;

procedure TProcessSession.PostSamples;
begin
  var Monitor := FMonitor;
  var Processes := FSampler.Samples;
  Post(
    procedure
    begin
      Monitor.DoSample(Processes);
    end);
end;

procedure TProcessSession.PostStart(const AProcess: TProcessSample);
begin
  var Monitor := FMonitor;
  var Process := AProcess;
  Post(
    procedure
    begin
      Monitor.DoStart(Process);
    end);
end;

procedure TProcessSession.Run;
begin
  var Failed := False;
  var Ignored: Integer;
  while Wait([], FIntervalMs, Ignored) <> mwStopped do
  begin
    var Started: TArray<TProcessSample>;
    var Ended: TArray<TProcessExit>;
    try
      FSampler.Update(Started, Ended);
      Failed := False;
    except
      { 다음 차례에 다시 해 본다. 잇단 실패는 한 번만 알린다. }
      on E: Exception do
      begin
        if not Failed then
          PostError(0, E.Message);
        Failed := True;
        Continue;
      end;
    end;

    { 받는 쪽이 밀렸으면 표본은 건너뛴다. 시작과 끝은 빠뜨리지 않는다. }
    var Behind := PendingCount > 0;
    for var Process in Ended do
      PostExit(Process);
    for var Process in Started do
      PostStart(Process);
    if not Behind then
      PostSamples;
  end;
end;
{$ENDREGION}

{$REGION 'TProcessMonitor'}
constructor TProcessMonitor.Create(AOwner: TComponent);
begin
  inherited;
  FIntervalMs := DEFAULT_INTERVAL_MS;
end;

function TProcessMonitor.CreateSession: IMonitorSession;
begin
  Result := TProcessSession.Create(Self);
end;

procedure TProcessMonitor.DoExit(const AProcess: TProcessExit);
begin
  if Assigned(FOnExit) then
    FOnExit(Self, AProcess);
end;

procedure TProcessMonitor.DoSample(const AProcesses: TArray<TProcessSample>);
begin
  if Assigned(FOnSample) then
    FOnSample(Self, AProcesses);
end;

procedure TProcessMonitor.DoStart(const AProcess: TProcessSample);
begin
  if Assigned(FOnStart) then
    FOnStart(Self, AProcess);
end;

procedure TProcessMonitor.SetIntervalMs(AValue: Cardinal);
begin
  if FIntervalMs = AValue then
    Exit;

  FIntervalMs := AValue;
  Restart;
end;

procedure TProcessMonitor.SetNames(const AValue: string);
begin
  if FNames = AValue then
    Exit;

  FNames := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ProcessMonitorResStrings: array[0..0] of TResStringItem;

initialization
  ProcessMonitorResStrings[0].Res := @SProcessesListFailed; ProcessMonitorResStrings[0].Name := 'SProcessesListFailed';
  RegisterLangStrings('System.ProcessMonitor', ProcessMonitorResStrings);

finalization
  UnregisterLangStrings(ProcessMonitorResStrings);

end.
