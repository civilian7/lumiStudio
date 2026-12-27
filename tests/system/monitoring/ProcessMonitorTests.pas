unit ProcessMonitorTests;

{ TProcessMonitor. The processes that start and end are copies of this test (TaskTool), started by it without a window. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Monitoring,
  System.ProcessMonitor,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TProcessMonitorTests = class(TTestCase)
  private
    FEnded: TProcessExit;
    FMonitor: TProcessMonitor;
    FSamples: Integer;
    FStarted: TProcessSample;
    FTrace: TEventTrace;
    function  RunTool(AExitCode, AMs: Integer): Cardinal;
    function  SampleOf(ASampler: TProcessSampler; APid: Cardinal): TProcessSample;
    procedure Ended(Sender: TObject; const AProcess: TProcessExit);
    procedure Sampled(Sender: TObject; const AProcesses: TArray<TProcessSample>);
    procedure Started(Sender: TObject; const AProcess: TProcessSample);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Sampler_Self;
    procedure Sampler_CpuAndWrites;
    procedure Sampler_Everything_SaysWhatIsUnknown;
    procedure Sampler_Names;
    procedure Sampler_ShortProcess_StartAndEnd;
    procedure StartAndExit_MainThread;
    procedure Samples_Worker;
    procedure OnAndOff_LeaveNothing;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Process,
  Winapi.Windows;
{$ENDREGION}

{$REGION 'TProcessMonitorTests'}
procedure TProcessMonitorTests.SetUp;
begin
  inherited;
  FSamples := 0;
  FTrace := TEventTrace.Create;
  FMonitor := TProcessMonitor.Create(nil);
  FMonitor.Names := ExtractFileName(ParamStr(0));
  FMonitor.IntervalMs := 100;
  FMonitor.OnStart := Started;
  FMonitor.OnExit := Ended;
  FMonitor.OnSample := Sampled;
end;

procedure TProcessMonitorTests.TearDown;
begin
  FreeAndNil(FMonitor);
  FreeAndNil(FTrace);
  inherited;
end;

function TProcessMonitorTests.RunTool(AExitCode, AMs: Integer): Cardinal;
begin
  Result := TProcess.Run(ParamStr(0), ['--task-tool', ScratchFolder + '\process.txt', 'x', AExitCode.ToString, AMs.ToString]);
  Chk.IsTrue(Result <> 0);
end;

function TProcessMonitorTests.SampleOf(ASampler: TProcessSampler; APid: Cardinal): TProcessSample;
begin
  for var Sample in ASampler.Samples do
  begin
    if Sample.Pid = APid then
      Exit(Sample);
  end;
  Fail('no process ' + APid.ToString);
  Result := Default(TProcessSample);
end;

procedure TProcessMonitorTests.Ended(Sender: TObject; const AProcess: TProcessExit);
begin
  { one that ran before the monitor was on (of an earlier test) may end while it is }
  if not FTrace.Has('+' + AProcess.Process.Pid.ToString) then
    Exit;
  FEnded := AProcess;
  FTrace.Add('-' + AProcess.Process.Pid.ToString);
end;

procedure TProcessMonitorTests.Sampled(Sender: TObject; const AProcesses: TArray<TProcessSample>);
begin
  Inc(FSamples);
end;

procedure TProcessMonitorTests.Started(Sender: TObject; const AProcess: TProcessSample);
begin
  { the same test running from another folder has the same name }
  if AProcess.ParentPid <> GetCurrentProcessId then
    Exit;

  FStarted := AProcess;
  FTrace.Add('+' + AProcess.Pid.ToString);
end;

procedure TProcessMonitorTests.Sampler_Self;
begin
  var Starts: TArray<TProcessSample>;
  var Ends: TArray<TProcessExit>;
  var Sampler := TProcessSampler.Create(ExtractFileName(ParamStr(0)));
  try
    Sampler.Update(Starts, Ends);
    Chk.AreEqual(0, Length(Starts));
    var Mine := SampleOf(Sampler, GetCurrentProcessId);
    Chk.AreEqual(0, Integer(Mine.AccessError));
    Chk.IsTrue(SameText(ParamStr(0), Mine.Path), Mine.Path);
    Chk.IsTrue(Mine.PrivateBytes > 1024 * 1024);
    Chk.IsTrue(Mine.WorkingSet > 1024 * 1024);
    Chk.IsTrue(Mine.HandleCount > 10);
    Chk.IsTrue((Mine.StartTime < Now) and (Mine.StartTime > Now - 1), DateTimeToStr(Mine.StartTime));
    Chk.IsFalse(Mine.RatesKnown);
  finally
    Sampler.Free;
  end;
end;

procedure TProcessMonitorTests.Sampler_CpuAndWrites;
begin
  var Starts: TArray<TProcessSample>;
  var Ends: TArray<TProcessExit>;
  var Sampler := TProcessSampler.Create(ExtractFileName(ParamStr(0)));
  try
    Sampler.Update(Starts, Ends);
    var Before := SampleOf(Sampler, GetCurrentProcessId);

    var Data: TBytes;
    SetLength(Data, 2000000);
    TFile.WriteAllBytes(ScratchFolder + '\written.bin', Data);
    var Since := GetTickCount64;
    while GetTickCount64 - Since < 400 do
      ;

    Sampler.Update(Starts, Ends);
    var After := SampleOf(Sampler, GetCurrentProcessId);
    Chk.IsTrue(After.RatesKnown);
    Chk.IsTrue(After.CpuSeconds - Before.CpuSeconds > 0.1, FloatToStr(After.CpuSeconds - Before.CpuSeconds));
    Chk.IsTrue((After.CpuPercent > 0) and (After.CpuPercent <= 100), FloatToStr(After.CpuPercent));
    Chk.IsTrue(After.WriteBytes - Before.WriteBytes >= 2000000, (After.WriteBytes - Before.WriteBytes).ToString);
    Chk.IsTrue(After.WritePerSecond > 0);
  finally
    Sampler.Free;
    TFile.Delete(ScratchFolder + '\written.bin');
  end;
end;

procedure TProcessMonitorTests.Sampler_Everything_SaysWhatIsUnknown;
begin
  var Starts: TArray<TProcessSample>;
  var Ends: TArray<TProcessExit>;
  var Sampler := TProcessSampler.Create;
  try
    Sampler.Update(Starts, Ends);
    var Items := Sampler.Samples;
    Chk.IsTrue(Length(Items) > 20, Length(Items).ToString);
    for var Item in Items do
    begin
      Chk.IsTrue(Item.Name <> '');
      { no zero without saying so }
      if Item.StartTime = 0 then
        Chk.IsTrue(Item.AccessError <> 0, Item.Name);
    end;
    for var I := 1 to High(Items) do
      Chk.IsTrue(Items[I - 1].Pid < Items[I].Pid);
  finally
    Sampler.Free;
  end;
end;

procedure TProcessMonitorTests.Sampler_Names;
begin
  var Starts: TArray<TProcessSample>;
  var Ends: TArray<TProcessExit>;
  var Sampler := TProcessSampler.Create('no such.exe; svch*.EXE');
  try
    Sampler.Update(Starts, Ends);
    var Items := Sampler.Samples;
    Chk.IsTrue(Length(Items) > 0);
    for var Item in Items do
      Chk.IsTrue(SameText('svchost.exe', Item.Name), Item.Name);
  finally
    Sampler.Free;
  end;
end;

procedure TProcessMonitorTests.Sampler_ShortProcess_StartAndEnd;
begin
  var Starts: TArray<TProcessSample>;
  var Ends: TArray<TProcessExit>;
  var Sampler := TProcessSampler.Create(ExtractFileName(ParamStr(0)));
  try
    Sampler.Update(Starts, Ends);
    var Pid := RunTool(3, 700);
    var Ended := Default(TProcessExit);
    Sampler.Update(Starts, Ends);
    { the same test running from another folder has the same name }
    var OwnStarts := 0;
    for var Item in Starts do
    begin
      if Item.ParentPid = GetCurrentProcessId then
      begin
        Inc(OwnStarts);
        Chk.AreEqual(Integer(Pid), Integer(Item.Pid));
      end;
    end;
    Chk.AreEqual(1, OwnStarts);

    Chk.IsTrue(WaitUntil(
      function: Boolean
      begin
        { a process of an earlier test may end meanwhile: it has the same name }
        Sampler.Update(Starts, Ends);
        for var Item in Ends do
        begin
          if Item.Process.Pid = Pid then
          begin
            Ended := Item;
            Exit(True);
          end;
        end;
        Result := False;
      end));
    Chk.IsTrue(Ended.CodeKnown);
    Chk.AreEqual(3, Integer(Ended.ExitCode));
    Chk.IsTrue(Abs(Ended.ExitTime - Now) < 1 / MinsPerDay);
  finally
    Sampler.Free;
  end;
end;

procedure TProcessMonitorTests.StartAndExit_MainThread;
begin
  FMonitor.Active := True;
  var Pid := RunTool(7, 600).ToString;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Has('-' + Pid);
    end), FTrace.Text);
  Chk.AreEqual('+' + Pid + '|-' + Pid, FTrace.Text);
  Chk.AreEqual(7, Integer(FEnded.ExitCode));
  Chk.AreEqual(ExtractFileName(ParamStr(0)), FStarted.Name);
end;

procedure TProcessMonitorTests.Samples_Worker;
begin
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FSamples >= 3;
    end, 5000, False));
end;

{ on and off again and again leaves no thread and no handle }
procedure TProcessMonitorTests.OnAndOff_LeaveNothing;
begin
  FMonitor.Active := True;
  FMonitor.Active := False;
  Sleep(200);
  var Handles := HandleCount;
  var Threads := ThreadCount;
  for var I := 1 to 20 do
  begin
    FMonitor.Active := True;
    FMonitor.Active := False;
  end;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := (HandleCount <= Handles + 6) and (ThreadCount <= Threads + 2);
    end), Format('handles %d, then %d; threads %d, then %d', [Handles, HandleCount, Threads, ThreadCount]));
end;
{$ENDREGION}

initialization
  RegisterTest(TProcessMonitorTests);

end.
