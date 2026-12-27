/// <summary>
///   프로세스 감시 컴포넌트. 프로세스마다 CPU, 메모리, 입출력을 재고, 시작한 것과 끝난 것을 알립니다.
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
///   <para><b>되풀이해 보는 방식이다.</b> <c>IntervalMs</c> 마다 목록을 견주므로, 그 사이에 시작했다가 끝난 프로세스는 알리지
///   않는다. 간격을 줄이면 놓치는 것이 줄고 이 PC 의 CPU 를 더 쓴다. 모든 시작을 빠짐없이 적어야 하면 Windows 의 감사 정책과
///   이벤트 기록을 쓴다.</para>
///   <para><b>권한.</b> 관리자가 아니면 Windows 가 만든 몇몇 프로세스(System, csrss 등)와 보호된 프로세스는 이름만 보인다. 그런
///   항목은 <c>AccessError</c> 가 0 이 아니고, CPU 와 메모리의 0 은 "모름"이다. 다른 사용자의 프로그램도 그럴 수 있다.</para>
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
  /// <summary>프로세스를 읽지 못했을 때의 예외. <c>ErrorCode</c> 는 Windows 오류 코드.</summary>
  EProcessMonitor = class(EOSError);

  /// <summary>한 순간의 프로세스 하나.</summary>
  TProcessSample = record
    Pid: Cardinal;
    ParentPid: Cardinal;
    SessionId: Cardinal;
    /// <summary>실행 파일의 이름(경로 없음).</summary>
    Name: string;
    /// <summary>실행 파일의 전체 경로. 권한이 없으면 비어 있다.</summary>
    Path: string;
    /// <summary>시작한 시각(이 PC 의 시각). 모르면 0.</summary>
    StartTime: TDateTime;

    /// <summary>PC 전체의 CPU 가운데 쓴 몫(0~100). 작업 관리자의 값과 같은 뜻이다.</summary>
    CpuPercent: Double;
    /// <summary>시작한 뒤로 쓴 CPU 시간(초). 코어마다 더한다.</summary>
    CpuSeconds: Double;
    /// <summary>이 프로세스만 쓰는 메모리(바이트). 새는 것은 이 값으로 본다.</summary>
    PrivateBytes: UInt64;
    /// <summary>지금 RAM 에 있는 메모리(바이트). 다른 프로세스와 함께 쓰는 것도 든다.</summary>
    WorkingSet: UInt64;
    HandleCount: Cardinal;

    /// <summary>시작한 뒤로 읽고 쓴 양(바이트). 파일만이 아니라 네트워크와 파이프도 든다.</summary>
    ReadBytes: UInt64;
    WriteBytes: UInt64;
    ReadPerSecond: Double;
    WritePerSecond: Double;

    /// <summary>False 면 처음 잰 것이라 <c>CpuPercent</c> 와 초마다의 양을 아직 모른다.</summary>
    RatesKnown: Boolean;
    /// <summary>자세한 것을 읽지 못한 까닭의 Windows 오류 코드. 5 는 권한이 없는 것이다.</summary>
    AccessError: Cardinal;
  end;

  /// <summary>끝난 프로세스.</summary>
  TProcessExit = record
    /// <summary>끝나기 전에 마지막으로 잰 것.</summary>
    Process: TProcessSample;
    ExitCode: Cardinal;
    /// <summary>False 면 권한이 없어 종료 코드와 끝난 시각을 모른다.</summary>
    CodeKnown: Boolean;
    ExitTime: TDateTime;
  end;

  /// <summary>프로세스를 재는 것. 스레드 하나에서 쓴다. 감시 컴포넌트 없이 직접 써도 된다.</summary>
  /// <remarks>프로세스의 핸들을 쥐고 있어서 잴 때마다 다시 열지 않는다. 핸들은 프로세스가 끝나는 것을 막지 않는다.</remarks>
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
    /// <param name="ANames">볼 실행 파일의 이름들(<c>a.exe;b*.exe</c>). 비우면 모두.</param>
    constructor Create(const ANames: string = '');
    destructor Destroy; override;

    /// <summary>다시 잰다. 처음 부를 때 이미 돌던 것은 <c>AStarted</c> 에 넣지 않는다.</summary>
    procedure Update(out AStarted: TArray<TProcessSample>; out AEnded: TArray<TProcessExit>);
    /// <summary>마지막으로 잰 것들. Pid 차례.</summary>
    function  Samples: TArray<TProcessSample>;
  end;

  TProcessSampleEvent = procedure(Sender: TObject; const AProcess: TProcessSample) of object;
  TProcessSamplesEvent = procedure(Sender: TObject; const AProcesses: TArray<TProcessSample>) of object;
  TProcessExitEvent = procedure(Sender: TObject; const AProcess: TProcessExit) of object;

  /// <summary>프로세스 감시.</summary>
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
    /// <summary>재는 간격(ms). 100 보다 작게 두면 100 이다.</summary>
    property IntervalMs: Cardinal read FIntervalMs write SetIntervalMs default 2000;
    /// <summary>볼 실행 파일의 이름들: <c>OrderServer.exe;Label*.exe</c>. 비우면 모두 본다.</summary>
    property Names: string read FNames write SetNames;

    /// <summary>끝났을 때.</summary>
    property OnExit: TProcessExitEvent read FOnExit write FOnExit;
    /// <summary>잴 때마다. 앞의 이벤트가 아직 끝나지 않았으면 그 차례는 건너뛴다. 첫 이벤트는 켜고 한 간격 뒤에 온다.</summary>
    property OnSample: TProcessSamplesEvent read FOnSample write FOnSample;
    /// <summary>시작했을 때. 켤 때 이미 돌던 것은 오지 않는다.</summary>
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
