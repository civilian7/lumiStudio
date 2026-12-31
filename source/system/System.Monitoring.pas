/// <summary>
///   Common base of components that monitor the system: folder, service and event log monitoring stand on it.
/// </summary>
/// <remarks>
///   <para>One monitor is split into a component (<see cref="TSystemMonitor"/>) and a session that lives only while it
///   is on (<see cref="TMonitorSession"/>). The session has one thread and does opening, waiting on and closing what is
///   monitored all on that thread.</para>
///   <para>Thread events come on. The main thread by default (<c>etMain</c>). In console programs and services
///   whose main thread does not call <c>CheckSynchronize</c> events do not arrive, so set <c>etWorker</c>. Then they
///   come one at a time on the monitor's thread.</para>
///   <para>Turning off and freeing. <c>Active := False</c> and freeing wait for the running event to finish, and
///   after they return no events come. Turning off or freeing inside an event is allowed: it then does not wait for
///   itself.</para>
///   <para>Making a new monitor. Fill in the session's <c>Open</c>, <c>Run</c> and <c>Close</c>, and pass what
///   to report with <c>Post</c>. In a callback Windows calls, only <c>Post</c>: since the event does not run inside
///   that callback, turning off the monitor in an event does not stall with unregistering the callback waiting on
///   itself.</para>
/// </remarks>
unit System.Monitoring;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Winapi.Windows;
{$ENDREGION}

type
  TSystemMonitor = class;

  /// <summary>Thread events come on.</summary>
  TMonitorEventThread = (
    /// <summary>Main thread. Arrives only when a message loop or <c>CheckSynchronize</c> runs.</summary>
    etMain,
    /// <summary>The monitor's thread. Used in console programs and services. Do not touch the screen.</summary>
    etWorker
  );

  /// <summary>Event reporting that monitoring could not continue.</summary>
  /// <param name="AErrorCode">Windows error code. 0 if none.</param>
  TMonitorErrorEvent = procedure(Sender: TObject; AErrorCode: Cardinal; const AMessage: string) of object;

  /// <summary>Why <see cref="TMonitorSession.Wait"/> returned.</summary>
  TMonitorWait = (mwStopped, mwTimeout, mwSignaled);

  /// <summary>Session held by the component. Implemented by <see cref="TMonitorSession"/>.</summary>
  IMonitorSession = interface
    ['{6E0D7C55-3B0B-4E58-9C0C-6B7A1B5F2A41}']
    procedure Detach;
    function  Finished: Boolean;
    function  OnOwnThread: Boolean;
    procedure Start;
    procedure Stop;
  end;

  /// <summary>One monitoring while on: thread, stop signal, event delivery.</summary>
  /// <remarks>
  ///   <para>Warning: component properties are copied in the constructor. Use <c>Owner</c> only inside a procedure
  ///   passed to <c>Post</c>: elsewhere it may already be freed.</para>
  /// </remarks>
  TMonitorSession = class(TInterfacedObject, IMonitorSession)
  strict private
    FEventThread: TMonitorEventThread;
    { Held while an event runs. The one turning off acquires it to wait for the running event to end. The same thread can
      acquire it again, so turning off inside an event does not stall. }
    FGate: TCriticalSection;
    FOwner: TSystemMonitor;
    FPendingCount: Integer;
    { Events the session thread is to run for etWorker }
    FQueue: TQueue<TProc>;
    FQueueLock: TCriticalSection;
    FStopEvent: THandle;
    FStopping: Boolean;
    FThread: TThread;
    FWakeEvent: THandle;
    procedure Deliver(const AEvent: TProc);
    procedure DeliverQueued;
    procedure EnterGate;
  private
    procedure ThreadMain;
  protected
    /// <summary>Opens what is monitored. Runs on the session thread; exceptions arise where <c>Active := True</c> was called.</summary>
    procedure Open; virtual;
    /// <summary>Monitors until told to stop: exits when <see cref="Wait"/> returns <c>mwStopped</c>.</summary>
    procedure Run; virtual;
    /// <summary>Closes what was opened. Runs on the session thread; also called when <c>Open</c> failed midway.</summary>
    procedure Close; virtual;

    /// <summary>Passes one event to run on the set thread. Callable from any thread. Discarded after stop.</summary>
    procedure Post(const AEvent: TProc);
    /// <summary>Passes on running the component's <c>OnError</c>.</summary>
    procedure PostError(AErrorCode: Cardinal; const AMessage: string);
    /// <summary>Waits until a handle is signaled, time runs out or stop is requested. Call only on the session thread.</summary>
    /// <param name="AIndex">Number of the signaled handle (when <c>mwSignaled</c>).</param>
    function  Wait(const AHandles: array of THandle; ATimeoutMs: Cardinal; out AIndex: Integer): TMonitorWait;

    /// <summary>Component that receives events.</summary>
    property Owner: TSystemMonitor read FOwner;
    /// <summary>Number of events passed but not yet run. Shows whether the receiver is backed up.</summary>
    property PendingCount: Integer read FPendingCount;
    /// <summary>True while stopping.</summary>
    property Stopping: Boolean read FStopping;
  public
    constructor Create(AOwner: TSystemMonitor);
    destructor Destroy; override;

    { IMonitorSession: called by the component }
    procedure Detach;
    function  Finished: Boolean;
    function  OnOwnThread: Boolean;
    procedure Start;
    procedure Stop;
  end;

  /// <summary>Base of monitoring components.</summary>
  /// <remarks>
  ///   Does not monitor at design time. <c>Active = True</c> in a form file is turned on after the form is fully read.
  ///   If it cannot be turned on then, <c>OnError</c> reports it, and without one an exception is raised.
  /// </remarks>
  TSystemMonitor = class(TComponent)
  strict private
    FActive: Boolean;
    { Sessions turned off inside an event, not yet waited for to end }
    FEnding: TList<IMonitorSession>;
    FEventThread: TMonitorEventThread;
    FLock: TCriticalSection;
    FSession: IMonitorSession;

    FOnError: TMonitorErrorEvent;
    procedure SetActive(AValue: Boolean);
    procedure SetEventThread(AValue: TMonitorEventThread);
    procedure StartSession;
    procedure StopSessions(ADestroying: Boolean);
  protected
    /// <summary>Makes a session according to the current properties. Does not open yet.</summary>
    function  CreateSession: IMonitorSession; virtual; abstract;
    procedure DoError(AErrorCode: Cardinal; const AMessage: string);
    procedure Loaded; override;
    /// <summary>If on, turns off and on again. Called by properties that change what is monitored.</summary>
    procedure Restart;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BeforeDestruction; override;
  published
    /// <summary>Turns monitoring on and off. Raises an exception if what is monitored cannot be opened when turning on.</summary>
    property Active: Boolean read FActive write SetActive default False;
    /// <summary>Thread events come on.</summary>
    property EventThread: TMonitorEventThread read FEventThread write SetEventThread default etMain;

    /// <summary>When monitoring could not continue after being turned on.</summary>
    property OnError: TMonitorErrorEvent read FOnError write FOnError;
  end;

implementation

{$REGION 'uses'}
uses
  System.Log;
{$ENDREGION}

const
  LOG_TAG = 'Monitor';

type
  TMonitorThread = class(TThread)
  strict private
    FKeep: IMonitorSession;
    FOpened: TEvent;
    FOpenError: TObject;
    FSession: TMonitorSession;
  protected
    procedure Execute; override;
  public
    constructor Create(ASession: TMonitorSession);
    destructor Destroy; override;

    { 세션이 스레드보다 먼저 사라지지 않게 쥐고, 끝나면 스스로 해제한다. }
    procedure KeepUntilDone(const ASession: IMonitorSession);
    { Open 이 끝나기를 기다린다. 실패했으면 그 예외를 돌려준다. }
    function  WaitOpened: TObject;
  end;

{$REGION 'TMonitorThread'}
constructor TMonitorThread.Create(ASession: TMonitorSession);
begin
  FSession := ASession;
  FOpened := TEvent.Create(nil, True, False, '');
  inherited Create(True);
end;

destructor TMonitorThread.Destroy;
begin
  inherited;
  FOpened.Free;
  FKeep := nil;
end;

procedure TMonitorThread.Execute;
begin
  NameThreadForDebugging(string(FSession.ClassName));

  try
    FSession.Open;
  except
    FOpenError := TObject(AcquireExceptionObject);
  end;

  { 이 뒤로 WaitOpened 가 FOpenError 를 가져간다 }
  var Failed := FOpenError <> nil;
  FOpened.SetEvent;

  try
    if not Failed then
      FSession.ThreadMain;
  finally
    try
      FSession.Close;
    except
      on E: Exception do
        TLog.Instance.Error(FSession.ClassName + ': ' + E.Message, LOG_TAG);
    end;
  end;
end;

procedure TMonitorThread.KeepUntilDone(const ASession: IMonitorSession);
begin
  FKeep := ASession;
  FreeOnTerminate := True;
end;

function TMonitorThread.WaitOpened: TObject;
begin
  FOpened.WaitFor(INFINITE);
  Result := FOpenError;
  FOpenError := nil;
end;
{$ENDREGION}

{$REGION 'TMonitorSession'}
constructor TMonitorSession.Create(AOwner: TSystemMonitor);
begin
  inherited Create;
  FOwner := AOwner;
  FEventThread := AOwner.EventThread;
  FGate := TCriticalSection.Create;
  FQueueLock := TCriticalSection.Create;
  FQueue := TQueue<TProc>.Create;
  FStopEvent := CreateEvent(nil, True, False, nil);
  FWakeEvent := CreateEvent(nil, False, False, nil);

  if (FStopEvent = 0) or (FWakeEvent = 0) then
    RaiseLastOSError;
end;

destructor TMonitorSession.Destroy;
begin
  if FStopEvent <> 0 then
    CloseHandle(FStopEvent);
  if FWakeEvent <> 0 then
    CloseHandle(FWakeEvent);

  FQueue.Free;
  FQueueLock.Free;
  FGate.Free;
  inherited;
end;

procedure TMonitorSession.Close;
begin
end;

procedure TMonitorSession.Deliver(const AEvent: TProc);
begin
  FGate.Enter;
  try
    TInterlocked.Decrement(FPendingCount);

    if not FStopping then
      AEvent();
  finally
    FGate.Leave;
  end;
end;

procedure TMonitorSession.DeliverQueued;
begin
  while not FStopping do
  begin
    var Event: TProc := nil;
    FQueueLock.Enter;
    try
      if FQueue.Count > 0 then
        Event := FQueue.Dequeue;
    finally
      FQueueLock.Leave;
    end;

    if not Assigned(Event) then
      Exit;

    { 처리기의 예외가 감시를 멈추지 않게 한다. 이 스레드에는 받아 줄 곳이 없으므로 기록에 남긴다. }
    try
      Deliver(Event);
    except
      on E: Exception do
        TLog.Instance.Error(Format('%s: %s: %s', [ClassName, E.ClassName, E.Message]), LOG_TAG);
    end;
  end;
end;

procedure TMonitorSession.Detach;
begin
  var Thread := TMonitorThread(FThread);
  FThread := nil;
  Thread.KeepUntilDone(Self);
end;

procedure TMonitorSession.EnterGate;
begin
  if GetCurrentThreadId <> MainThreadID then
  begin
    FGate.Enter;
    Exit;
  end;

  { 감시의 스레드에서 도는 처리기가 Synchronize 로 메인 스레드를 기다리고 있을 수 있다 — 그 일을 해 주며 기다린다. }
  while not FGate.TryEnter do
  begin
    try
      CheckSynchronize(10);
    except
      if Assigned(ApplicationHandleException) then
        ApplicationHandleException(FOwner)
      else
        raise;
    end;
  end;
end;

function TMonitorSession.Finished: Boolean;
begin
  Result := (FThread = nil) or (WaitForSingleObject(FThread.Handle, 0) = WAIT_OBJECT_0);
end;

function TMonitorSession.OnOwnThread: Boolean;
begin
  Result := (FThread <> nil) and (GetCurrentThreadId = FThread.ThreadID);
end;

procedure TMonitorSession.Open;
begin
end;

procedure TMonitorSession.Post(const AEvent: TProc);
begin
  if FStopping then
    Exit;

  TInterlocked.Increment(FPendingCount);

  if FEventThread = etMain then
  begin
    { 이벤트에서 컴포넌트를 해제해도 세션은 Deliver 가 끝날 때까지 산다 }
    var Keep: IMonitorSession := Self;
    var Event := AEvent;
    TThread.ForceQueue(FThread,
      procedure
      begin
        if Keep <> nil then
          Deliver(Event);
      end);
    Exit;
  end;

  FQueueLock.Enter;
  try
    FQueue.Enqueue(AEvent);
  finally
    FQueueLock.Leave;
  end;
  SetEvent(FWakeEvent);
end;

procedure TMonitorSession.PostError(AErrorCode: Cardinal; const AMessage: string);
begin
  var Target := FOwner;
  var Code := AErrorCode;
  var Text := AMessage;
  Post(
    procedure
    begin
      Target.DoError(Code, Text);
    end);
end;

procedure TMonitorSession.Run;
begin
  var Ignored: Integer;
  while Wait([], INFINITE, Ignored) <> mwStopped do
    ;
end;

procedure TMonitorSession.Start;
begin
  var Thread := TMonitorThread.Create(Self);
  FThread := Thread;
  Thread.Start;

  var OpenError := Thread.WaitOpened;
  if OpenError = nil then
    Exit;

  Stop;
  raise OpenError;
end;

procedure TMonitorSession.Stop;
begin
  { 먼저 적는다: 밀린 이벤트가 이어 도는 스레드가 FGate 를 놓자마자 다시 얻어도 다음 것은 돌지 않는다 }
  FStopping := True;
  EnterGate;
  FGate.Leave;
  SetEvent(FStopEvent);

  if (FThread = nil) or OnOwnThread then
    Exit;

  { 끊긴 네트워크 드라이브를 여는 것 같은, 돌아오지 않는 호출을 풀어 준다 }
  while WaitForSingleObject(FThread.Handle, 100) = WAIT_TIMEOUT do
    CancelSynchronousIo(FThread.Handle);

  { 메인 스레드로 넘긴 채 남은 이벤트도 함께 버린다(TThread.Destroy 의 RemoveQueuedEvents) }
  FreeAndNil(FThread);
end;

procedure TMonitorSession.ThreadMain;
begin
  try
    Run;
  except
    on E: Exception do
    begin
      var Code: Cardinal := 0;
      if E is EOSError then
        Code := Cardinal(EOSError(E).ErrorCode);
      PostError(Code, E.Message);

      { 꺼질 때까지 남아 이 오류를 전한다 }
      var Ignored: Integer;
      while Wait([], INFINITE, Ignored) <> mwStopped do
        ;
    end;
  end;
end;

function TMonitorSession.Wait(const AHandles: array of THandle; ATimeoutMs: Cardinal; out AIndex: Integer): TMonitorWait;
begin
  AIndex := -1;

  var Handles: array[0..MAXIMUM_WAIT_OBJECTS - 1] of THandle;
  Handles[0] := FStopEvent;
  Handles[1] := FWakeEvent;
  for var I := 0 to High(AHandles) do
    Handles[I + 2] := AHandles[I];

  var Started := GetTickCount64;
  while True do
  begin
    DeliverQueued;
    if FStopping then
      Exit(mwStopped);

    var Remaining: Cardinal := INFINITE;
    if ATimeoutMs <> INFINITE then
    begin
      var Elapsed := GetTickCount64 - Started;
      Remaining := 0;
      if Elapsed < ATimeoutMs then
        Remaining := ATimeoutMs - Cardinal(Elapsed);
    end;

    var Code := WaitForMultipleObjects(Length(AHandles) + 2, @Handles[0], False, Remaining);
    if Code = WAIT_OBJECT_0 then
      Exit(mwStopped);
    if Code = WAIT_OBJECT_0 + 1 then
      Continue;
    if Code = WAIT_TIMEOUT then
      Exit(mwTimeout);
    if Code = WAIT_FAILED then
      RaiseLastOSError;

    AIndex := Integer(Code) - WAIT_OBJECT_0 - 2;
    Exit(mwSignaled);
  end;
end;
{$ENDREGION}

{$REGION 'TSystemMonitor'}
constructor TSystemMonitor.Create(AOwner: TComponent);
begin
  FLock := TCriticalSection.Create;
  FEnding := TList<IMonitorSession>.Create;
  inherited;
end;

destructor TSystemMonitor.Destroy;
begin
  inherited;
  FEnding.Free;
  FLock.Free;
end;

procedure TSystemMonitor.BeforeDestruction;
begin
  { 파생 클래스의 소멸자가 이벤트가 쓰는 것을 해제하기 전에 멈춘다 }
  StopSessions(True);
  inherited;
end;

procedure TSystemMonitor.DoError(AErrorCode: Cardinal; const AMessage: string);
begin
  if Assigned(FOnError) then
    FOnError(Self, AErrorCode, AMessage);
end;

procedure TSystemMonitor.Loaded;
begin
  inherited;

  if not FActive or (csDesigning in ComponentState) then
    Exit;

  FActive := False;
  try
    StartSession;
  except
    on E: Exception do
    begin
      if not Assigned(FOnError) then
        raise;

      var Code: Cardinal := 0;
      if E is EOSError then
        Code := Cardinal(EOSError(E).ErrorCode);
      DoError(Code, E.Message);
    end;
  end;
end;

procedure TSystemMonitor.Restart;
begin
  if not FActive or (ComponentState * [csLoading, csDesigning, csDestroying] <> []) then
    Exit;

  StopSessions(False);
  StartSession;
end;

procedure TSystemMonitor.SetActive(AValue: Boolean);
begin
  if ComponentState * [csLoading, csDesigning] <> [] then
  begin
    FActive := AValue;
    Exit;
  end;

  if AValue then
    StartSession
  else
    StopSessions(False);
end;

procedure TSystemMonitor.SetEventThread(AValue: TMonitorEventThread);
begin
  if FEventThread = AValue then
    Exit;

  FEventThread := AValue;
  Restart;
end;

procedure TSystemMonitor.StartSession;
begin
  FLock.Enter;
  try
    if FActive or (csDestroying in ComponentState) then
      Exit;

    for var I := FEnding.Count - 1 downto 0 do
    begin
      if FEnding[I].Finished then
      begin
        FEnding[I].Stop;
        FEnding.Delete(I);
      end;
    end;

    var Session := CreateSession;
    Session.Start;
    FSession := Session;
    FActive := True;
  finally
    FLock.Leave;
  end;
end;

procedure TSystemMonitor.StopSessions(ADestroying: Boolean);
begin
  if FLock = nil then
    Exit;

  var Sessions: TArray<IMonitorSession> := nil;
  FLock.Enter;
  try
    if not (csDesigning in ComponentState) then
      FActive := False;

    Sessions := FEnding.ToArray;
    FEnding.Clear;
    if FSession <> nil then
      Sessions := Sessions + [FSession];
    FSession := nil;
  finally
    FLock.Leave;
  end;

  { 기다리는 동안에는 잠그지 않는다 — 도는 이벤트가 이 컴포넌트를 부를 수 있다 }
  for var Session in Sessions do
  begin
    Session.Stop;

    if not Session.OnOwnThread then
      Continue;

    { 자기 이벤트 안이다: 끝나기를 기다릴 수 없다 }
    if ADestroying then
    begin
      Session.Detach;
      Continue;
    end;

    FLock.Enter;
    try
      FEnding.Add(Session);
    finally
      FLock.Leave;
    end;
  end;
end;
{$ENDREGION}

end.
