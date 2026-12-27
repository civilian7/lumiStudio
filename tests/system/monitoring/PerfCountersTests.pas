unit PerfCountersTests;

{ TPerfCounters: counters every Windows has, by their English names. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Monitoring,
  System.PerfCounters,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TPerfCountersTests = class(TTestCase)
  private
    FMonitor: TPerfCounters;
    FRounds: Integer;
    FSamples: TArray<TPerfSample>;
    procedure Sampled(Sender: TObject; const ASamples: TArray<TPerfSample>);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure EnglishNames;
    procedure AllInstances;
    procedure SameNames_AreNumbered;
    procedure FirstCollect_RateIsUnknown;
    procedure UnknownCounter_Raises;
    procedure MissingInstance_IsUnknown;
    procedure Monitor_Samples;
    procedure Monitor_CountersChangeWhileOn;
    procedure Monitor_NothingToMeasure_Raises;
    procedure OnAndOff_LeaveNothing;
  end;

implementation

{$REGION 'uses'}
uses
  System.Process;
{$ENDREGION}

const
  CPU = '\Processor(_Total)\% Processor Time';
  FREE_MEMORY = '\Memory\Available MBytes';

{$REGION 'TPerfCountersTests'}
procedure TPerfCountersTests.SetUp;
begin
  inherited;
  FRounds := 0;
  FSamples := nil;
  FMonitor := TPerfCounters.Create(nil);
  FMonitor.IntervalMs := 100;
  FMonitor.Counters.Add(CPU);
  FMonitor.OnSample := Sampled;
end;

procedure TPerfCountersTests.TearDown;
begin
  FreeAndNil(FMonitor);
  inherited;
end;

procedure TPerfCountersTests.Sampled(Sender: TObject; const ASamples: TArray<TPerfSample>);
begin
  FSamples := ASamples;
  Inc(FRounds);
end;

procedure TPerfCountersTests.EnglishNames;
begin
  var Samples := TPerfCounters.Measure([CPU, FREE_MEMORY, '\System\Processes'], 200);
  Chk.AreEqual(3, Length(Samples));
  for var Sample in Samples do
    Chk.IsTrue(Sample.Known, Sample.Counter + ': ' + Sample.ErrorText);
  Chk.AreEqual('_Total', Samples[0].Instance);
  Chk.IsTrue((Samples[0].Value >= 0) and (Samples[0].Value <= 100), FloatToStr(Samples[0].Value));
  Chk.AreEqual('', Samples[1].Instance);
  Chk.IsTrue(Samples[1].Value > 10);
  Chk.IsTrue(Abs(Samples[2].Value - Length(TProcess.ListBasic)) < 50, FloatToStr(Samples[2].Value));
end;

procedure TPerfCountersTests.AllInstances;
begin
  var Samples := TPerfCounters.Measure(['\LogicalDisk(*)\% Free Space'], 0);
  var Found := False;
  for var Sample in Samples do
    Found := Found or (SameText(Sample.Instance, GetEnvironmentVariable('SystemDrive')) and Sample.Known and (Sample.Value > 0));
  Chk.IsTrue(Found, Length(Samples).ToString);
end;

procedure TPerfCountersTests.SameNames_AreNumbered;
begin
  var First := 0;
  var Second := 0;
  for var Sample in TPerfCounters.Measure(['\Process(*)\ID Process'], 0) do
  begin
    if SameText(Sample.Instance, 'svchost') then
      Inc(First);
    if SameText(Sample.Instance, 'svchost#1') then
      Inc(Second);
  end;
  Chk.AreEqual(1, First);
  Chk.AreEqual(1, Second);
end;

procedure TPerfCountersTests.FirstCollect_RateIsUnknown;
begin
  var Query := TPerfQuery.Create;
  try
    Query.Add(CPU);
    Query.Collect;
    var Sample := Query.Samples[0];
    Chk.IsFalse(Sample.Known);
    Chk.IsTrue(Sample.ErrorCode <> 0);
    Chk.IsTrue(Sample.ErrorText <> '');
  finally
    Query.Free;
  end;
end;

procedure TPerfCountersTests.UnknownCounter_Raises;
begin
  for var Path in ['\No Such Object\No Counter', '\Memory\No Such Counter', 'nonsense', ''] do
  begin
    try
      TPerfCounters.Measure([Path], 0);
      Fail('no exception: ' + Path);
    except
      on E: EPerfCounters do
        Chk.IsTrue(E.ErrorCode <> 0, Path);
    end;
  end;
end;

procedure TPerfCountersTests.MissingInstance_IsUnknown;
begin
  var Samples := TPerfCounters.Measure(['\Process(no such program)\Handle Count', FREE_MEMORY], 0);
  Chk.IsFalse(Samples[0].Known);
  Chk.AreEqual('no such program', Samples[0].Instance);
  Chk.IsTrue(Samples[0].ErrorText <> '');
  Chk.IsTrue(Samples[1].Known);

  { and alone }
  Chk.IsFalse(TPerfCounters.Measure(['\Process(no such program)\Handle Count'], 0)[0].Known);
end;

procedure TPerfCountersTests.Monitor_Samples;
begin
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FRounds >= 3;
    end));
  Chk.AreEqual(1, Length(FSamples));
  Chk.IsTrue(FSamples[0].Known, FSamples[0].ErrorText);
  Chk.AreEqual(CPU, FSamples[0].Counter);
end;

procedure TPerfCountersTests.Monitor_CountersChangeWhileOn;
begin
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;
  FMonitor.Counters.Add(FREE_MEMORY);
  Chk.IsTrue(FMonitor.Active);
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := Length(FSamples) = 2;
    end, 5000, False));
end;

procedure TPerfCountersTests.Monitor_NothingToMeasure_Raises;
begin
  FMonitor.Counters.Clear;
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EPerfCounters);
end;

{ on and off again and again leaves no thread and no handle }
procedure TPerfCountersTests.OnAndOff_LeaveNothing;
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
  RegisterTest(TPerfCountersTests);

end.
