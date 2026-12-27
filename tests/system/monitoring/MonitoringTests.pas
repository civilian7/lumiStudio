unit MonitoringTests;

{ System.Monitoring, the ground of every monitor: the thread an event comes on, on and off, and letting go from inside
  an event. The monitor here is the smallest one: an event every millisecond, given by a callback of the system. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TTickMonitor = class(TSystemMonitor)
  private
    FFailOpen: Boolean;
    FFailRun: Boolean;
    FOnTick: TNotifyEvent;
  protected
    function CreateSession: IMonitorSession; override;
  public
    property FailOpen: Boolean read FFailOpen write FFailOpen;
    property FailRun: Boolean read FFailRun write FFailRun;
    property OnTick: TNotifyEvent read FOnTick write FOnTick;
  end;

  TMonitoringTests = class(TTestCase)
  private
    FErrors: Integer;
    FMonitor: TTickMonitor;
    FOff: Boolean;
    FThread: TThreadID;
    FTicks: Integer;
    procedure Count(ASender: TObject);
    procedure CountAndRaise(ASender: TObject);
    procedure CountSlowly(ASender: TObject);
    procedure Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
    procedure FreeItself(ASender: TObject);
    procedure OnlyMainMayCall(ASender: TObject);
    procedure TurnOff(ASender: TObject);
    procedure TurnOffAndOn(ASender: TObject);
    procedure Make(AThread: TMonitorEventThread; AHandler: TNotifyEvent);
    procedure RunsUntil(ATicks: Integer; APump: Boolean = True);
  protected
    procedure TearDown; override;
  published
    procedure Main_EventsComeOnTheMainThread;
    procedure Worker_NeedsNoMessageLoop;
    procedure OnAndOff_LeavesNoHandleOrThread;
    procedure AfterOff_NoEvent;
    procedure Off_WaitsForTheRunningEvent;
    procedure Off_WhileTheEventSynchronizes;
    procedure OffInsideTheEvent_Main;
    procedure OffInsideTheEvent_Worker;
    procedure OffAndOnInsideTheEvent_Worker;
    procedure FreeInsideTheEvent_Main;
    procedure FreeInsideTheEvent_Worker;
    procedure OpenFails_RaisesWhereItWasTurnedOn;
    procedure RunFails_TellsAndTurnsOff;
    procedure HandlerRaises_WorkerGoesOn;
    procedure Destroy_WithoutTurningOff;
  end;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  Winapi.Windows;
{$ENDREGION}

type
  TTickSession = class(TMonitorSession)
  strict private
    FMonitor: TTickMonitor;
    FTimer: THandle;
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TTickMonitor);
    procedure Tick;
  end;

procedure TimerCallback(AContext: Pointer; AFired: ByteBool); stdcall;
begin
  TTickSession(AContext).Tick;
end;

constructor TTickSession.Create(AMonitor: TTickMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
end;

procedure TTickSession.Close;
begin
  { waits for the callback that is running }
  if FTimer <> 0 then
    DeleteTimerQueueTimer(0, FTimer, INVALID_HANDLE_VALUE);
  FTimer := 0;
end;

procedure TTickSession.Open;
begin
  if FMonitor.FailOpen then
    raise EArgumentException.Create('cannot open');
  if not CreateTimerQueueTimer(FTimer, 0, @TimerCallback, Self, 1, 1, 0) then
    RaiseLastOSError;
end;

procedure TTickSession.Run;
begin
  if FMonitor.FailRun then
    raise EArgumentException.Create('cannot run');
  inherited;
end;

procedure TTickSession.Tick;
begin
  if PendingCount > 100 then
    Exit;

  var Monitor := FMonitor;
  Post(
    procedure
    begin
      if Assigned(Monitor.OnTick) then
        Monitor.OnTick(Monitor);
    end);
end;

function TTickMonitor.CreateSession: IMonitorSession;
begin
  Result := TTickSession.Create(Self);
end;

{$REGION 'TMonitoringTests'}
procedure TMonitoringTests.TearDown;
begin
  FreeAndNil(FMonitor);
  inherited;
end;

procedure TMonitoringTests.Make(AThread: TMonitorEventThread; AHandler: TNotifyEvent);
begin
  FMonitor := TTickMonitor.Create(nil);
  FMonitor.EventThread := AThread;
  FMonitor.OnTick := AHandler;
  FMonitor.OnError := Failed;
end;

procedure TMonitoringTests.RunsUntil(ATicks: Integer; APump: Boolean);
begin
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTicks >= ATicks;
    end, 5000, APump), 'ticks: ' + FTicks.ToString);
end;

procedure TMonitoringTests.Count(ASender: TObject);
begin
  FThread := GetCurrentThreadId;
  TInterlocked.Increment(FTicks);
end;

procedure TMonitoringTests.CountAndRaise(ASender: TObject);
begin
  Count(ASender);
  raise EArgumentException.Create('the handler of a test');
end;

procedure TMonitoringTests.CountSlowly(ASender: TObject);
begin
  Count(ASender);
  Sleep(200);
  FOff := True;
end;

procedure TMonitoringTests.Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
begin
  Inc(FErrors);
end;

procedure TMonitoringTests.FreeItself(ASender: TObject);
begin
  FMonitor := nil;
  ASender.Free;
  Count(nil);
end;

procedure TMonitoringTests.OnlyMainMayCall(ASender: TObject);
begin
  Count(ASender);
  Sleep(50);
  TThread.Synchronize(nil,
    procedure
    begin
      FOff := GetCurrentThreadId = MainThreadID;
    end);
end;

procedure TMonitoringTests.TurnOff(ASender: TObject);
begin
  FMonitor.Active := False;
  Count(ASender);
end;

procedure TMonitoringTests.TurnOffAndOn(ASender: TObject);
begin
  Count(ASender);
  FMonitor.Active := False;
  FMonitor.Active := True;
end;

procedure TMonitoringTests.Main_EventsComeOnTheMainThread;
begin
  Make(etMain, Count);
  FMonitor.Active := True;
  RunsUntil(20);
  Chk.IsTrue(FThread = MainThreadID);
end;

procedure TMonitoringTests.Worker_NeedsNoMessageLoop;
begin
  Make(etWorker, Count);
  FMonitor.Active := True;
  RunsUntil(20, False);
  Chk.IsTrue(FThread <> MainThreadID);
end;

procedure TMonitoringTests.OnAndOff_LeavesNoHandleOrThread;
begin
  for var EventThread in [etMain, etWorker] do
  begin
    Make(EventThread, Count);

    { the first time makes the system's timer threads and the runtime's own }
    var Handles := 0;
    var Threads := 0;
    for var I := 1 to 110 do
    begin
      FMonitor.Active := True;
      CheckSynchronize(1);
      FMonitor.Active := False;
      if I = 10 then
      begin
        Handles := HandleCount;
        Threads := ThreadCount;
      end;
    end;

    Chk.IsTrue(HandleCount <= Handles + 5, Format('handles %d, then %d', [Handles, HandleCount]));
    Chk.IsTrue(ThreadCount <= Threads + 3, Format('threads %d, then %d', [Threads, ThreadCount]));
    FreeAndNil(FMonitor);
  end;
end;

procedure TMonitoringTests.AfterOff_NoEvent;
begin
  for var EventThread in [etMain, etWorker] do
  begin
    Make(EventThread, Count);
    FMonitor.Active := True;
    { events wait in the main thread's queue }
    Sleep(50);
    FMonitor.Active := False;
    var Before := FTicks;
    Pause(50);
    Chk.AreEqual(Before, FTicks);
    FreeAndNil(FMonitor);
  end;
end;

procedure TMonitoringTests.Off_WaitsForTheRunningEvent;
begin
  Make(etWorker, CountSlowly);
  FMonitor.Active := True;
  RunsUntil(1, False);
  FMonitor.Active := False;
  Chk.IsTrue(FOff, 'the event had not ended');
  Chk.AreEqual(1, FTicks);
end;

procedure TMonitoringTests.Off_WhileTheEventSynchronizes;
begin
  Make(etWorker, OnlyMainMayCall);
  FMonitor.Active := True;
  RunsUntil(1, False);
  FMonitor.Active := False;
  Chk.IsTrue(FOff, 'the main thread did not run what the event asked');
end;

procedure TMonitoringTests.OffInsideTheEvent_Main;
begin
  Make(etMain, TurnOff);
  FMonitor.Active := True;
  RunsUntil(1);
  Pause(50);
  Chk.AreEqual(1, FTicks);
  Chk.IsFalse(FMonitor.Active);

  FMonitor.Active := True;
  RunsUntil(2);
end;

procedure TMonitoringTests.OffInsideTheEvent_Worker;
begin
  Make(etWorker, TurnOff);
  FMonitor.Active := True;
  RunsUntil(1, False);
  Sleep(50);
  Chk.AreEqual(1, FTicks);
  Chk.IsFalse(FMonitor.Active);

  FMonitor.Active := True;
  RunsUntil(2, False);
end;

procedure TMonitoringTests.OffAndOnInsideTheEvent_Worker;
begin
  Make(etWorker, TurnOffAndOn);
  var Before := ThreadCount;
  FMonitor.Active := True;
  RunsUntil(50, False);
  { the event may be between off and on just now }
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FMonitor.Active;
    end));
  FMonitor.Active := False;
  Chk.IsTrue(ThreadCount <= Before + 4, Format('threads %d, then %d', [Before, ThreadCount]));
end;

procedure TMonitoringTests.FreeInsideTheEvent_Main;
begin
  Make(etMain, FreeItself);
  FMonitor.Active := True;
  RunsUntil(1);
  Pause(50);
  Chk.AreEqual(1, FTicks);
end;

procedure TMonitoringTests.FreeInsideTheEvent_Worker;
begin
  var Before := ThreadCount;
  for var I := 1 to 20 do
  begin
    Make(etWorker, FreeItself);
    FMonitor.Active := True;
    RunsUntil(I, False);
  end;
  Chk.AreEqual(20, FTicks);

  { each thread ends by itself }
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := ThreadCount <= Before + 4;
    end), Format('threads %d, then %d', [Before, ThreadCount]));
end;

procedure TMonitoringTests.OpenFails_RaisesWhereItWasTurnedOn;
begin
  Make(etMain, Count);
  FMonitor.FailOpen := True;
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EArgumentException);
  Chk.IsFalse(FMonitor.Active);

  FMonitor.FailOpen := False;
  FMonitor.Active := True;
  RunsUntil(1);
end;

procedure TMonitoringTests.RunFails_TellsAndTurnsOff;
begin
  Make(etMain, Count);
  FMonitor.FailRun := True;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FErrors = 1;
    end));
  FMonitor.Active := False;
end;

procedure TMonitoringTests.HandlerRaises_WorkerGoesOn;
begin
  Make(etWorker, CountAndRaise);
  FMonitor.Active := True;
  RunsUntil(3, False);
end;

procedure TMonitoringTests.Destroy_WithoutTurningOff;
begin
  for var EventThread in [etMain, etWorker] do
  begin
    Make(EventThread, Count);
    FMonitor.Active := True;
    Sleep(20);
    FreeAndNil(FMonitor);
    var Before := FTicks;
    Pause(30);
    Chk.AreEqual(Before, FTicks);
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(TMonitoringTests);

end.
