/// <summary>
///   시스템을 감시하는 컴포넌트의 공통 바탕 — 폴더, 서비스, 이벤트 기록 감시가 이 위에 선다.
/// </summary>
/// <remarks>
///   <para>감시 하나는 컴포넌트(<see cref="TSystemMonitor"/>)와, 켜져 있는 동안만 사는 세션
///   (<see cref="TMonitorSession"/>)으로 나뉜다. 세션은 스레드를 하나 갖고, 감시할 것을 열고 기다리고 닫는 일을 모두
///   그 스레드에서 한다.</para>
///   <para><b>이벤트가 오는 스레드.</b> 기본은 메인 스레드다(<c>etMain</c>). 메인 스레드가 <c>CheckSynchronize</c> 를
///   부르지 않는 콘솔 프로그램과 서비스에서는 이벤트가 오지 않으므로 <c>etWorker</c> 로 둔다. 그때는 감시의 스레드에서
///   하나씩 온다.</para>
///   <para><b>끄기와 해제.</b> <c>Active := False</c> 와 해제는 도는 이벤트가 끝나기를 기다리고, 돌아온 뒤에는 이벤트가
///   오지 않는다. 이벤트 안에서 끄거나 해제해도 된다 — 그때는 자기 자신을 기다리지 않는다.</para>
///   <para><b>새 감시를 만들 때.</b> 세션의 <c>Open</c>, <c>Run</c>, <c>Close</c> 를 채우고, 알릴 것은 <c>Post</c> 로
///   넘긴다. Windows 가 부르는 콜백에서는 <c>Post</c> 만 한다: 이벤트가 그 콜백 안에서 돌지 않으므로 이벤트에서 감시를 꺼도
///   콜백 등록을 푸는 일이 자기를 기다려 멈추지 않는다.</para>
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

  /// <summary>이벤트가 오는 스레드.</summary>
  TMonitorEventThread = (
    /// <summary>메인 스레드. 메시지 루프나 <c>CheckSynchronize</c> 가 돌아야 온다.</summary>
    etMain,
    /// <summary>감시의 스레드. 콘솔 프로그램과 서비스에서 쓴다. 화면을 만지지 말 것.</summary>
    etWorker
  );

  /// <summary>감시를 이어 가지 못하게 된 일을 알리는 이벤트.</summary>
  /// <param name="AErrorCode">Windows 오류 코드. 없으면 0.</param>
  TMonitorErrorEvent = procedure(Sender: TObject; AErrorCode: Cardinal; const AMessage: string) of object;

  /// <summary><see cref="TMonitorSession.Wait"/> 이 돌아온 까닭.</summary>
  TMonitorWait = (mwStopped, mwTimeout, mwSignaled);

  /// <summary>컴포넌트가 쥐는 세션. <see cref="TMonitorSession"/> 이 구현한다.</summary>
  IMonitorSession = interface
    ['{6E0D7C55-3B0B-4E58-9C0C-6B7A1B5F2A41}']
    procedure Detach;
    function  Finished: Boolean;
    function  OnOwnThread: Boolean;
    procedure Start;
    procedure Stop;
  end;

  /// <summary>켜져 있는 동안의 감시 하나: 스레드, 멈춤 신호, 이벤트 전달.</summary>
  /// <remarks>
  ///   <para>주의: 컴포넌트의 속성은 생성자에서 복사해 둔다. <c>Owner</c> 는 <c>Post</c> 에 넘긴 프로시저 안에서만
  ///   쓴다 — 그 밖의 자리에서는 이미 해제됐을 수 있다.</para>
  /// </remarks>
  TMonitorSession = class(TInterfacedObject, IMonitorSession)
  strict private
    FEventThread: TMonitorEventThread;
    { 이벤트가 도는 동안 쥔다. 끄는 쪽은 이것을 얻어 도는 이벤트가 끝나기를 기다린다. 같은 스레드에서는 다시
      얻을 수 있어 이벤트 안에서 꺼도 멈추지 않는다. }
    FGate: TCriticalSection;
    FOwner: TSystemMonitor;
    FPendingCount: Integer;
    { etWorker 에서 세션의 스레드가 실행할 이벤트들 }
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
    /// <summary>감시할 것을 연다. 세션의 스레드에서 돌고, 예외는 <c>Active := True</c> 를 부른 쪽에서 난다.</summary>
    procedure Open; virtual;
    /// <summary>멈추라고 할 때까지 감시한다: <see cref="Wait"/> 이 <c>mwStopped</c> 를 돌려주면 나온다.</summary>
    procedure Run; virtual;
    /// <summary>연 것을 닫는다. 세션의 스레드에서 돌고, <c>Open</c> 이 중간에 실패했을 때도 부른다.</summary>
    procedure Close; virtual;

    /// <summary>이벤트 하나를 정해진 스레드에서 실행하게 넘긴다. 어느 스레드에서 불러도 된다. 멈춘 뒤의 것은 버린다.</summary>
    procedure Post(const AEvent: TProc);
    /// <summary>컴포넌트의 <c>OnError</c> 를 실행하게 넘긴다.</summary>
    procedure PostError(AErrorCode: Cardinal; const AMessage: string);
    /// <summary>핸들 가운데 하나가 신호를 받거나, 시간이 다 되거나, 멈추라고 할 때까지 기다린다. 세션의 스레드에서만 부른다.</summary>
    /// <param name="AIndex">신호를 받은 핸들의 번호(<c>mwSignaled</c> 일 때).</param>
    function  Wait(const AHandles: array of THandle; ATimeoutMs: Cardinal; out AIndex: Integer): TMonitorWait;

    /// <summary>이벤트를 받을 컴포넌트.</summary>
    property Owner: TSystemMonitor read FOwner;
    /// <summary>넘겼지만 아직 실행하지 않은 이벤트 수. 받는 쪽이 밀렸는지 본다.</summary>
    property PendingCount: Integer read FPendingCount;
    /// <summary>멈추는 중이면 True.</summary>
    property Stopping: Boolean read FStopping;
  public
    constructor Create(AOwner: TSystemMonitor);
    destructor Destroy; override;

    { IMonitorSession — 컴포넌트가 부른다 }
    procedure Detach;
    function  Finished: Boolean;
    function  OnOwnThread: Boolean;
    procedure Start;
    procedure Stop;
  end;

  /// <summary>감시 컴포넌트의 바탕.</summary>
  /// <remarks>
  ///   디자인 때는 감시하지 않는다. 폼 파일의 <c>Active = True</c> 는 폼을 다 읽은 뒤에 켜진다. 그때 켜지 못하면
  ///   <c>OnError</c> 로 알리고, 그것이 없으면 예외가 난다.
  /// </remarks>
  TSystemMonitor = class(TComponent)
  strict private
    FActive: Boolean;
    { 이벤트 안에서 꺼서 아직 끝나기를 기다리지 못한 세션 }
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
    /// <summary>지금 속성대로 세션을 만든다. 아직 열지 않는다.</summary>
    function  CreateSession: IMonitorSession; virtual; abstract;
    procedure DoError(AErrorCode: Cardinal; const AMessage: string);
    procedure Loaded; override;
    /// <summary>켜져 있으면 껐다가 다시 켠다. 감시 대상을 바꾸는 속성이 부른다.</summary>
    procedure Restart;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BeforeDestruction; override;
  published
    /// <summary>감시를 켜고 끈다. 켤 때 감시할 것을 열지 못하면 예외가 난다.</summary>
    property Active: Boolean read FActive write SetActive default False;
    /// <summary>이벤트가 오는 스레드.</summary>
    property EventThread: TMonitorEventThread read FEventThread write SetEventThread default etMain;

    /// <summary>켜진 뒤에 감시를 이어 가지 못하게 됐을 때.</summary>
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
