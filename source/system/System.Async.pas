/// <summary>
///   Single entry point for asynchronous execution. Integrates main-thread marshaling, background (dedicated/pool),
///     parallelism, cancellation and progress in a UI-safe way (component lifetime/shutdown guards). See the guide comment below for details.
/// </summary>
{*******************************************************************************
  System.Async usage guide  (use this comment as the reference in later use)
================================================================================

[Core principles]
  - All callbacks (OnSuccess/OnError/OnFinally/OnCancel/OnDone/Post/Delay/Progress) run
    on the *main thread* and automatically get a ShuttingDown guard + exception logging.
  - work/body lambdas run in the *background* (not main): no UI/VCL access inside them.
  - Do not use TThread.Queue / Synchronize / ForceQueue / CreateAnonymousThread directly.
    Always go through TAsync (for consistent error handling, shutdown guards and policy control).

================================================================================
[1] What to use when (decision)
--------------------------------------------------------------------------------
  Run "a moment later" on main              → Post(proc) / Delay(ms, proc)
  Synchronous "right now" run on main       → Sync(proc)            (MCP/server etc.)
  Background + completion callback          → Run(work, done, onError [, exec])
  Receive a result and update UI (builder)  → Start<T>(func)....OnSuccess(...).Launch
  Get a result synchronously in background  → Await<T>(func)        (no calls from main!)
  Several tasks at once → all/one complete  → WhenAll / WhenAny
  Parallel collection/integer range         → ParallelForEach<T> / ParallelFor
  Progress reporting                        → NewProgress(proc) + IProgress.Report
  Cancellation                              → NewCancellationToken / CancelAfter /
                                               NewLinkedToken / token.ThrowIfCancelled

================================================================================
[2] Execution policy TAsyncExec  (aeDedicated vs aePooled)
--------------------------------------------------------------------------------
  aeDedicated (default): a dedicated OS thread per task. Safe for long/blocking tasks.
      → network/disk IO, Sleep/waits, external DLL calls, tasks of hundreds of ms or more.
  aePooled: reuses Delphi's TThreadPool.Default. Fast for short, frequent CPU tasks (saves thread creation cost).
      → CPU tasks within a few ms such as computation/parsing/conversion, high-frequency calls.
      ⚠️ No blocking (network/Sleep) on pool threads: pool starvation stalls everything.
  One-line judgment: "Does this task finish within a few ms on CPU only?" Yes→aePooled, no→aeDedicated.
  (The workers of ParallelForEach/ParallelFor are internally aePooled. They assume CPU parallelism.)

================================================================================
[3] API + examples
--------------------------------------------------------------------------------
  // Main delay / one-shot timer
  TAsync.Post(procedure begin FStatus.Caption := '완료'; end);
  TAsync.Delay(500, procedure begin FHint.Hide; end);

  // Background + completion (fire-and-forget)
  TAsync.Run(
    procedure begin Client.Connect; end,            // bg
    procedure begin FBtn.Enabled := True; end,       // main (done)
    procedure(E: Exception) begin Toast(E.Message); end);  // main (error)

  // Task with a result (UI builder): recommended pattern
  TAsync.Start<TQuote>(function: TQuote begin Result := FetchQuote(ASym); end)
    .Target(Self)                                    // skip callbacks when the form is destroyed
    .Cancelable(FToken)                              // connect cancellation
    .OnSuccess(procedure(const Q: TQuote) begin ShowQuote(Q); end)
    .OnError(procedure(E: Exception) begin ShowError(E); end)
    .OnFinally(procedure begin FLoading := False; end)
    .Pooled                                          // (optional) use the pool for short CPU work
    .Launch;

  // Background pipeline (sequential composition): Await goes inside Run
  TAsync.Run(procedure
  begin
    var raw  := TAsync.Await<string>(function: string begin Result := Http.Get(url); end);
    var data := Parse(raw);                          // continues in bg
    TAsync.Post(procedure begin Render(data); end);// result goes to main
  end);

  // Parallel barrier
  TAsync.WhenAll([
      procedure begin Step1; end,
      procedure begin Step2; end],
    procedure begin AllDone; end);                   // main, once when all finish

  // Parallel computation over many symbols
  TAsync.ParallelForEach<string>(Symbols,
    procedure(const ASym: string) begin ComputeIndicators(ASym); end, // bg, must be thread-safe
    procedure begin Grid.Refresh; end,               // main, on completion
    8);                                              // max concurrency (0=CPU count)

  // Progress
  var LProg := TAsync.NewProgress(procedure(N: Integer) begin Bar.Position := N; end);
  TAsync.Run(procedure
  begin
    for var I := 0 to 99 do begin DoChunk(I); LProg.Report(I + 1); end;  // Report→main
  end);

  // Cancellation
  FToken := TAsync.NewCancellationToken;
  FToken.CancelAfter(5000);                          // 5 second timeout
  // ... inside the worker loop:  FToken.ThrowIfCancelled;   or  if FToken.IsCancelled then Exit;
  // When passing to a DLL:        SomeDllCall(..., FToken.FlagPtr);
  // Combining two cancel sources: LLinked := TAsync.NewLinkedToken(FUserToken, FTimeoutToken);

================================================================================
[4] Traps (must know)
--------------------------------------------------------------------------------
  (1) OnFinally runs *unconditionally* regardless of Target being alive (OnSuccess/OnError/
      OnCancel are skipped when the Target is destroyed). Put UI restoration that touches form
      fields in OnSuccess/OnError, not OnFinally: otherwise AV from accessing a destroyed Self.
  (2) Target(comp) protects only the *callbacks*. The work/body lambda itself runs to the end.
      If work refers to an externally owned object that is Freed before work ends, it dangles.
      → guarantee object lifetime separately with a busy counter (+destructor wait) and a cancel token.
      If work captures the token interface, the token lifetime is guaranteed until work ends.
  (3) No Await on the main thread → EAsyncError. Always inside Run/a thread.
      (Await's worker is always aeDedicated, so calling it inside the pool cannot starve the pool.)
  (4) No blocking (network/Sleep/waits) in aePooled tasks: pool starvation.
  (5) Callbacks run on main, so in a console/service (no message loop)
      you must pump CheckSynchronize for OnDone/Post/Progress to run.
  (6) Declare variables captured by closures in a *var block* (capturing inline vars causes compile/behavior errors).
  (7) The body of ParallelForEach/ParallelFor must be thread-safe (shared state with
      TInterlocked/locks). No UI/VCL access inside body (not main).
  (8) Calling Progress.Report at very high frequency floods the main queue → throttle at the caller.

================================================================================
[5] Forbidden
--------------------------------------------------------------------------------
  Do not call TThread.Queue / TThread.Synchronize / TThread.ForceQueue /
  TThread.CreateAnonymousThread directly → replace all with TAsync.
  (Post=ForceQueue, Sync=Synchronize, Run/Start=CreateAnonymousThread+Queue replacement)
*******************************************************************************}

unit System.Async;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

resourcestring
  SOperationCancelled = '작업이 취소되었습니다.';
  SAwaitNotAllowedOnMainThread = 'Await 는 메인 스레드에서 호출할 수 없습니다(UI 프리즈).';

type
  /// <summary>
  ///   Misuse of async (e.g. calling Await on the main thread).
  /// </summary>
  EAsyncError = class(Exception);

  /// <summary>
  ///   Background execution policy.
  ///     aeDedicated = a dedicated OS thread per task (safe for long/blocking IO, default).
  ///     aePooled    = reuse of TThreadPool.Default (fast for short frequent CPU work, no blocking).
  /// </summary>
  TAsyncExec = (aeDedicated, aePooled);

  /// <summary>
  ///   Liveness marker that prevents UAF from callbacks that stay in the queue and run after the owner has died.
  /// </summary>
  /// <remarks>
  ///   Warning: anonymous methods put on the main queue cannot be cancelled. <see cref="TAsync.Post"/> is
  ///   <c>ForceQueue(nil, …)</c>, so it has neither key to remove it by (<c>FThread</c>, <c>FMethod</c>), and
  ///   <c>TThread.RemoveQueuedEvents(nil)</c> removes nothing: the RTL test is always false for
  ///   <c>nil</c>, so it is a no-op (the 1-argument version has the condition <c>AThread &lt;&gt; nil</c>, and the
  ///   method version falls to <c>(nil, nil)</c>).
  ///   So instead of making it "not run", make it touch nothing even if it runs.
  ///   <para>Warning: there are cases that can be removed: if queued as a <c>procedure of object</c>,
  ///   <c>RemoveQueuedEvents(that method)</c> really removes it. Only anonymous methods cannot be removed.</para>
  ///   <para>How to use: the control holds the token as a field, and the callback captures the token, not
  ///   <c>Self</c>. When the destructor sets <c>Alive := False</c>, the token is still alive by reference count,
  ///   so a callback that runs later reads it safely and just backs off.
  ///   <see cref="TAsync.PostAlive"/> does this check for you.</para>
  ///   <para>The worker reads and the main writes, so the value is handled with <c>TInterlocked</c>.</para>
  /// </remarks>
  IAliveToken = interface
    ['{9B3E7D14-58C2-4A6F-B0E5-1D74C9F2A836}']
    /// <summary>Getter of <c>Alive</c>.</summary>
    function  GetAlive: Boolean;
    /// <summary>Setter of <c>Alive</c>.</summary>
    procedure SetAlive(AValue: Boolean);
    /// <summary>Whether the owner is still alive. Set to <c>False</c> in the destructor.</summary>
    property Alive: Boolean read GetAlive write SetAlive;
  end;

  /// <summary>
  ///   Cooperative cancellation token. When the UI calls Cancel, the worker stops by checking IsCancelled and
  ///   the completion callback branches to OnCancel. Provides FlagPtr(PInteger) for passing to a DLL.
  /// </summary>
  ICancellationToken = interface
    ['{C8A7B6D1-5E4F-4A3B-9D2C-8F7E6B5A4D3C}']
    /// <summary>Sets the token's cancel flag to 1, requesting the task to stop.</summary>
    procedure Cancel;
    /// <summary>
    ///   Cancels automatically after AMs milliseconds (timeout). Harmless if completed earlier (only the flag is set).
    /// </summary>
    procedure CancelAfter(AMs: Cardinal);
    /// <summary>
    ///   Flag pointer to pass as the ACancelled: PInteger parameter of a DLL.
    ///   0 means continue, 1 means cancel. Changes to 1 when Cancel is called.
    /// </summary>
    function  FlagPtr: PInteger;
    /// <summary>Returns <c>True</c> if its own flag is set or any of the linked source tokens has been cancelled.</summary>
    function  IsCancelled: Boolean;
    /// <summary>
    ///   Raises EOperationCancelled if cancelled (for stopping worker loops).
    /// </summary>
    procedure ThrowIfCancelled;
  end;

  /// <summary>
  ///   Progress reporter. Marshals the value to the main thread when Report is called on a worker.
  /// </summary>
  IProgress = interface
    ['{1F2E3D4C-5B6A-4079-8C1D-2E3F4A5B6C7D}']
    /// <summary>Queues to the main thread to pass <c>AValue</c> to the registered progress callback.</summary>
    procedure Report(AValue: Integer);
  end;

  /// <summary>
  ///   Completion counter (internal). When all tasks are Done, calls OnDone once on main.
  /// </summary>
  ICounter = interface
    ['{6A5B4C3D-2E1F-4980-A7B6-C5D4E3F2A1B0}']
    /// <summary>Queues the callback once on the main thread when the remaining count reaches 0 (all complete) or at the first completion (one complete).</summary>
    procedure Done;
  end;

  /// <summary>
  ///   Fluent async task with a typed result. Created with TAsync.Start&lt;T&gt;.
  /// </summary>
  IAsyncTask<T> = interface
    ['{8B4F4E2C-4A89-4A7B-9E55-2C5C1F6D7A01}']
    /// <summary>
    ///   Connects a cancellation token. If the token is Cancelled at completion, skips OnSuccess/OnError and calls OnCancel.
    /// </summary>
    function  Cancelable(const AToken: ICancellationToken): IAsyncTask<T>;
    /// <summary>
    ///   Starts the task. The task continues even if the builder reference is released after the call.
    /// </summary>
    procedure Launch;
    /// <summary>
    ///   Called on the main thread on cancellation (for UI cleanup).
    /// </summary>
    function  OnCancel(const AProc: TProc): IAsyncTask<T>;
    /// <summary>
    ///   Receives and handles the exception on the main thread. If not given, only a log remains.
    /// </summary>
    function  OnError(const AProc: TProc<Exception>): IAsyncTask<T>;
    /// <summary>
    ///   Runs last on the main thread regardless of success/failure/cancellation. For UI restoration.
    /// </summary>
    function  OnFinally(const AProc: TProc): IAsyncTask<T>;
    /// <summary>
    ///   Receives and handles the result on the main thread.
    /// </summary>
    function  OnSuccess(const AProc: TProc<T>): IAsyncTask<T>;
    /// <summary>
    ///   Runs on TThreadPool.Default (the pool) (for short CPU work). The default is a dedicated thread.
    /// </summary>
    function  Pooled: IAsyncTask<T>;
    /// <summary>
    ///   Skips OnSuccess/OnError if the target component is destroyed (OnFinally still runs).
    /// </summary>
    function  Target(AComp: TComponent): IAsyncTask<T>;
  end;

  /// <summary>
  ///   Watches the target component of a task: on the notification that the target is being freed, lets go of it. Internal.
  /// </summary>
  /// <remarks>
  ///   Warning: holding only the target pointer and reading <c>ComponentState</c> at completion would read freed memory
  ///   if the form is freed while the task runs, and if that place was reused a callback would go to a dead form.
  /// </remarks>
  TAsyncTargetGuard = class(TComponent)
  private
    FTarget: TComponent;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor CreateFor(ATarget: TComponent);
    /// <summary>Frees it on the main thread (from another thread, hands it to the main thread).</summary>
    class procedure Release(AGuard: TAsyncTargetGuard); static;
    /// <summary>Whether the target is alive and can receive callbacks.</summary>
    function Alive: Boolean;
  end;

  /// <summary>
  ///   Internal implementation of IAsyncTask&lt;T&gt;. Do not create directly: use TAsync.Start&lt;T&gt;.
  /// </summary>
  TAsyncTask<T> = class(TInterfacedObject, IAsyncTask<T>)
  private
    FExec: TAsyncExec;
    FFunc: TFunc<T>;
    FResult: T;
    FTarget: TAsyncTargetGuard;
    FToken: ICancellationToken;

    FOnCancel: TProc;
    FOnError: TProc<Exception>;
    FOnFinally: TProc;
    FOnSuccess: TProc<T>;
  public
    constructor Create(const AFunc: TFunc<T>);
    destructor Destroy; override;

    /// <summary>Connects the cancellation token checked when choosing the completion callback on the main thread after the task ends.</summary>
    function  Cancelable(const AToken: ICancellationToken): IAsyncTask<T>;
    /// <summary>Starts the task with the configured execution policy and keeps the builder reference until completion callbacks are processed.</summary>
    procedure Launch;
    /// <summary>Registers the callback to run on the main thread if the token is cancelled at completion handling.</summary>
    function  OnCancel(const AProc: TProc): IAsyncTask<T>;
    /// <summary>Registers the callback that receives the exception on the main thread when a non-cancelled task raises.</summary>
    function  OnError(const AProc: TProc<Exception>): IAsyncTask<T>;
    /// <summary>Registers the callback to run on the main thread after success/failure/cancel callback handling.</summary>
    /// <remarks>Warning: it runs regardless of the target component's state, so accessing the target's fields in this callback may refer to an object being destroyed or destroyed.</remarks>
    function  OnFinally(const AProc: TProc): IAsyncTask<T>;
    /// <summary>Registers the callback that receives the result on the main thread when a non-cancelled task succeeds.</summary>
    function  OnSuccess(const AProc: TProc<T>): IAsyncTask<T>;
    /// <summary>Configures the task to run on <c>TThreadPool.Default</c>.</summary>
    function  Pooled: IAsyncTask<T>;
    /// <summary>Specifies the component to check for being destroyed or in design mode before running success/error/cancel callbacks.</summary>
    function  Target(AComp: TComponent): IAsyncTask<T>;
  end;

  /// <summary>
  ///   Async utility. The single entry point of all async calls.
  /// </summary>
  TAsync = class
  strict private
    class var FContextCapture: TFunc<string>;
    class var FContextRestore: TProc<string>;
  private
    /// <summary>
    ///   Runs AProc in the background according to the policy (dedicated thread or pool).
    /// </summary>
    class procedure RunOnBackground(AExec: TAsyncExec; const AProc: TProc); static;
    /// <summary>
    ///   Creates a completion counter (internal for WhenAll/parallel, non-generic).
    /// </summary>
    class function  NewCounter(ACount: Integer; const AOnDone: TProc): ICounter; static;
    /// <summary>
    ///   Runs one task in the background and does counter Done when it finishes (non-generic).
    /// </summary>
    class procedure SpawnCounted(AExec: TAsyncExec; const AWork: TProc; const ACounter: ICounter); static;
  public
    /// <summary>
    ///   Judges whether a VCL component captured by a worker lambda is still valid.
    ///     - False if nil
    ///     - False if csDestroying is in progress
    ///     - False if TAppInfo.ShuttingDown
    ///   Use inside lambdas by the convention `if not TAsync.Alive(LTab) then Exit;`.
    /// </summary>
    class function Alive(AComp: TComponent): Boolean; static;

    /// <summary>
    ///   Common error logger of TAsyncTask and internal async callbacks.
    /// </summary>
    class procedure LogError(E: Exception; const AContext: string); static;

    /// <summary>
    ///   Creates a new cancellation token. The UI side keeps it and calls Cancel.
    /// </summary>
    class function NewCancellationToken: ICancellationToken; static;

    /// <summary>Creates a new liveness token (in the <c>Alive = True</c> state).</summary>
    /// <remarks>Create in the control constructor and keep in a field; set <c>Alive := False</c> in the destructor.</remarks>
    /// <returns>A token in the alive state.</returns>
    class function NewAliveToken: IAliveToken; static;

    /// <summary>Runs on the main thread only while the token is still alive.</summary>
    /// <remarks>
    ///   Warning: it gathers <see cref="Post"/> + the liveness check in one place. Leaving the check to callers means
    ///   only the places that forgot it die silently: that defect appears only at shutdown and is hard to reproduce.
    /// </remarks>
    /// <param name="AToken">The owner's liveness token. If <c>nil</c>, runs without the check.</param>
    /// <param name="AProc">Code to run on the main thread.</param>
    class procedure PostAlive(const AToken: IAliveToken; const AProc: TProc); static;

    /// <summary>
    ///   Runs deferred on the main thread.
    ///   Replaces TThread.ForceQueue. Skipped automatically when ShuttingDown.
    ///   On exception, logs an error to the output panel + ODS output.
    /// </summary>
    class procedure Post(const AProc: TProc); static;

    /// <summary>
    ///   Runs AWork on a background thread and calls ADone on the main thread when done.
    ///   If AWork raises, calls AOnError on the main thread if given, otherwise logs to the output panel.
    ///   Replaces TThread.CreateAnonymousThread + TThread.Queue.
    /// </summary>
    class procedure Run(const AWork: TProc; const ADone: TProc = nil; const AOnError: TProc<Exception> = nil; AExec: TAsyncExec = aeDedicated); overload; static;

    /// <summary>
    ///   Runs AProc on the main thread after AMs milliseconds (one-shot UI timer). Skipped when ShuttingDown.
    /// </summary>
    class procedure Delay(AMs: Cardinal; const AProc: TProc); static;

    /// <summary>
    ///   Runs AFunc in the background and blocks the calling thread until the result is ready (returns the result).
    ///   Do not call from the main thread (UI freeze): raises EAsyncError, not EOperationCancelled.
    ///   Used in background pipelines/sequential composition (MCP etc.). Worker exceptions are re-raised in the calling thread.
    /// </summary>
    class function Await<T>(const AFunc: TFunc<T>): T; static;

    /// <summary>
    ///   Runs several tasks in parallel and calls AOnDone once on main when all finish.
    /// </summary>
    class procedure WhenAll(const AWorks: array of TProc; const AOnDone: TProc = nil; AExec: TAsyncExec = aePooled); static;
    /// <summary>
    ///   Calls AOnAny once on main as soon as any one of several tasks finishes (the others continue).
    /// </summary>
    class procedure WhenAny(const AWorks: array of TProc; const AOnAny: TProc = nil; AExec: TAsyncExec = aePooled); static;

    /// <summary>
    ///   Processes array items in parallel. AOnDone on main at completion. If AMaxConcurrency&lt;=0, the CPU count.
    /// </summary>
    class procedure ParallelForEach<T>(const AItems: TArray<T>; const ABody: TProc<T>; const AOnDone: TProc = nil; AMaxConcurrency: Integer = 0); static;
    /// <summary>
    ///   Parallel loop over the integer range [ALow..AHigh]. AOnDone on main at completion.
    /// </summary>
    class procedure ParallelFor(ALow, AHigh: Integer; const ABody: TProc<Integer>; const AOnDone: TProc = nil; AMaxConcurrency: Integer = 0); static;

    /// <summary>
    ///   Creates a progress reporter. AProc is called on the main thread.
    /// </summary>
    class function NewProgress(const AProc: TProc<Integer>): IProgress; static;
    /// <summary>
    ///   Linked token that appears cancelled if either of two tokens is cancelled.
    /// </summary>
    class function NewLinkedToken(const A, B: ICancellationToken): ICancellationToken; static;

    /// <summary>
    ///   Automatic context inheritance: propagates main thread ThreadVar values to workers.
    ///   Calls ACapture() on main at call time to capture the value and restores it with ARestore(value) on worker entry.
    ///   Current use: automatic inheritance of GThreadCurrentPlugin of SCPluginManifest (plugin permission checks).
    ///   nil can unregister. Callback registration so that core does not depend on app.
    /// </summary>
    /// <remarks>Register only once at startup. Replacing it at run time while a running Run/Await reads this handler
    ///   (unsynchronized class-var interface swap) has a theoretical UAF, so run-time replacement is forbidden.</remarks>
    class procedure SetContextHandlers(const ACapture: TFunc<string>; const ARestore: TProc<string>); static;

    /// <summary>Starts a typed async task. Returns a fluent chaining builder.
    /// <code>
    /// TAsync.Start&lt;string&gt;(function: string begin Result := DoWork; end)
    ///   .Target(Self)
    ///   .OnSuccess(procedure(const A: string) begin FEdit.Text := A; end)
    ///   .OnError(procedure(E: Exception) begin ShowMessage(E.Message); end)
    ///   .OnFinally(procedure begin FBtn.Enabled := True; end)
    ///   .Launch;
    /// </code>
    /// </summary>
    class function Start<T>(const AFunc: TFunc<T>): IAsyncTask<T>; static;

    /// <summary>
    ///   Blocks the current thread and runs AProc on the main thread.
    ///   Replaces TThread.Synchronize. Used in MCP servers etc.
    /// </summary>
    class procedure Sync(const AProc: TProc); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.Threading,
  System.AppInfo,
  System.Lang,
  System.Log,
  System.Utils;
{$ENDREGION}

type
  { 워커가 읽고 메인이 쓰므로 값은 Interlocked 로 다룬다. }
  TAliveToken = class(TInterfacedObject, IAliveToken)
  strict private
    FAlive: Integer;
    function  GetAlive: Boolean;
    procedure SetAlive(AValue: Boolean);
  public
    constructor Create;
  end;

  TCancellationToken = class(TInterfacedObject, ICancellationToken)
  strict private
    FFlag: Integer;
  public
    procedure Cancel;
    procedure CancelAfter(AMs: Cardinal);
    function  FlagPtr: PInteger;
    function  IsCancelled: Boolean;
    procedure ThrowIfCancelled;
  end;

  TLinkedToken = class(TInterfacedObject, ICancellationToken)
  strict private
    FFlag: Integer;
    FA: ICancellationToken;
    FB: ICancellationToken;
  public
    constructor Create(const A, B: ICancellationToken);

    procedure Cancel;
    procedure CancelAfter(AMs: Cardinal);
    function  FlagPtr: PInteger;
    function  IsCancelled: Boolean;
    procedure ThrowIfCancelled;
  end;

  TProgress = class(TInterfacedObject, IProgress)
  strict private
    FProc: TProc<Integer>;
  public
    constructor Create(const AProc: TProc<Integer>);

    procedure Report(AValue: Integer);
  end;

  TCounter = class(TInterfacedObject, ICounter)
  strict private
    FRemaining: Integer;
    FFired: Integer;

    FOnDone: TProc;
    FOnce: Boolean;
  public
    constructor Create(ACount: Integer; const AOnDone: TProc; AOnce: Boolean = False);

    procedure Done;
  end;

{$REGION 'TCancellationToken'}

{$REGION 'TAliveToken'}
constructor TAliveToken.Create;
begin
  inherited Create;

  FAlive := 1;
end;

function TAliveToken.GetAlive: Boolean;
begin
  Result := TInterlocked.CompareExchange(FAlive, 0, 0) <> 0;
end;

procedure TAliveToken.SetAlive(AValue: Boolean);
begin
  if AValue then
  begin
    TInterlocked.Exchange(FAlive, 1);
  end
  else
  begin
    TInterlocked.Exchange(FAlive, 0);
  end;
end;
{$ENDREGION}

procedure TCancellationToken.Cancel;
begin
  TInterlocked.Exchange(FFlag, 1);
end;

procedure TCancellationToken.CancelAfter(AMs: Cardinal);
var
  LSelf: ICancellationToken;
  LMs: Cardinal;
begin
  LSelf := Self; { 대기 동안 토큰 유지 }
  LMs := AMs;
  TThread.CreateAnonymousThread(
    procedure
    begin
      Sleep(LMs);
      LSelf.Cancel;
    end
  ).Start;
end;

function TCancellationToken.FlagPtr: PInteger;
begin
  Result := @FFlag;
end;

function TCancellationToken.IsCancelled: Boolean;
begin
  Result := TInterlocked.CompareExchange(FFlag, 0, 0) <> 0;
end;

procedure TCancellationToken.ThrowIfCancelled;
begin
  if IsCancelled then
    raise EOperationCancelled.Create(SRes(@SOperationCancelled));
end;

{$ENDREGION}

{$REGION 'TLinkedToken'}

constructor TLinkedToken.Create(const A, B: ICancellationToken);
begin
  inherited Create;

  FA := A;
  FB := B;
end;

procedure TLinkedToken.Cancel;
begin
  TInterlocked.Exchange(FFlag, 1);
end;

procedure TLinkedToken.CancelAfter(AMs: Cardinal);
var
  LSelf: ICancellationToken;
  LMs: Cardinal;
begin
  LSelf := Self;
  LMs := AMs;
  TThread.CreateAnonymousThread(
    procedure
    begin
      Sleep(LMs);
      LSelf.Cancel;
    end
  ).Start;
end;

function TLinkedToken.FlagPtr: PInteger;
begin
  Result := @FFlag; { 주의: 소스 토큰은 반영 안 함(자체 플래그만) — DLL 전달은 소스 토큰 사용 }
end;

function TLinkedToken.IsCancelled: Boolean;
begin
  Result := (TInterlocked.CompareExchange(FFlag, 0, 0) <> 0)
            or ((FA <> nil) and FA.IsCancelled)
            or ((FB <> nil) and FB.IsCancelled);
end;

procedure TLinkedToken.ThrowIfCancelled;
begin
  if IsCancelled then
    raise EOperationCancelled.Create(SRes(@SOperationCancelled));
end;

{$ENDREGION}

{$REGION 'TProgress'}

constructor TProgress.Create(const AProc: TProc<Integer>);
begin
  inherited Create;

  FProc := AProc;
end;

procedure TProgress.Report(AValue: Integer);
var
  LV: Integer;
  LP: TProc<Integer>;
begin
  LV := AValue;
  LP := FProc;
  TAsync.Post(
    procedure
    begin
      if Assigned(LP) then
        LP(LV);
    end);
end;

{$ENDREGION}

{$REGION 'TCounter'}

constructor TCounter.Create(ACount: Integer; const AOnDone: TProc; AOnce: Boolean);
begin
  inherited Create;

  FRemaining := ACount;
  FOnDone := AOnDone;
  FOnce := AOnce;
end;

procedure TCounter.Done;
var
  LFire: Boolean;
begin
  if FOnce then
    LFire := TInterlocked.CompareExchange(FFired, 1, 0) = 0
  else
    LFire := TInterlocked.Decrement(FRemaining) = 0;

  if LFire and Assigned(FOnDone) then
    TAsync.Post(FOnDone);
end;

{$ENDREGION}

{$REGION 'TAsyncTask<T>'}

constructor TAsyncTask<T>.Create(const AFunc: TFunc<T>);
begin
  inherited Create;

  FFunc := AFunc;
end;

destructor TAsyncTask<T>.Destroy;
begin
  TAsyncTargetGuard.Release(FTarget);
  FTarget := nil;

  inherited;
end;

function TAsyncTask<T>.Cancelable(const AToken: ICancellationToken): IAsyncTask<T>;
begin
  FToken := AToken;
  Result := Self;
end;

procedure TAsyncTask<T>.Launch;
var
  LSelf: IAsyncTask<T>;
begin
  LSelf := Self; { Launch 복귀 이후에도 Run 콜백이 끝날 때까지 객체 유지 }
  TAsync.Run(
    procedure
    begin
      FResult := FFunc();
    end,
    procedure
    var
      LCancelled: Boolean;
    begin
      LCancelled := (FToken <> nil) and FToken.IsCancelled;
      try
        if LCancelled then
        begin
          if Assigned(FOnCancel) and ((FTarget = nil) or FTarget.Alive) then
          begin
            try
              FOnCancel();
            except
              on E: Exception do
                TAsync.LogError(E, 'Task.Cancel');
            end;
          end;
        end
        else
        if Assigned(FOnSuccess) then
        begin
          if (FTarget = nil) or FTarget.Alive then
          begin
            try
              FOnSuccess(FResult);
            except
              on ES: Exception do
                TAsync.LogError(ES, 'Task.Success');
            end;
          end;
        end;
      finally
        if Assigned(FOnFinally) then
        begin
          try
            FOnFinally();
          except
            on EF: Exception do
              TAsync.LogError(EF, 'Task.Finally');
          end;
        end;
        LSelf := nil;
      end;
    end,
    procedure(E: Exception)
    var
      LCancelled: Boolean;
    begin
      LCancelled := (FToken <> nil) and FToken.IsCancelled;
      try
        if LCancelled then
        begin
          if Assigned(FOnCancel) and ((FTarget = nil) or FTarget.Alive) then
          begin
            try
              FOnCancel();
            except
              on EC: Exception do
                TAsync.LogError(EC, 'Task.Cancel');
            end;
          end;
        end
        else
        if Assigned(FOnError) then
        begin
          if (FTarget = nil) or FTarget.Alive then
          begin
            try
              FOnError(E);
            except
              on EE: Exception do
                TAsync.LogError(EE, 'Task.Error');
            end;
          end;
        end
        else
          TAsync.LogError(E, 'Task');
      finally
        if Assigned(FOnFinally) then
        begin
          try
            FOnFinally();
          except
            on EF: Exception do
              TAsync.LogError(EF, 'Task.Finally');
          end;
        end;
        LSelf := nil;
      end;
    end,
    FExec
  );
end;

function TAsyncTask<T>.OnCancel(const AProc: TProc): IAsyncTask<T>;
begin
  FOnCancel := AProc;
  Result := Self;
end;

function TAsyncTask<T>.OnError(const AProc: TProc<Exception>): IAsyncTask<T>;
begin
  FOnError := AProc;
  Result := Self;
end;

function TAsyncTask<T>.OnFinally(const AProc: TProc): IAsyncTask<T>;
begin
  FOnFinally := AProc;
  Result := Self;
end;

function TAsyncTask<T>.OnSuccess(const AProc: TProc<T>): IAsyncTask<T>;
begin
  FOnSuccess := AProc;
  Result := Self;
end;

function TAsyncTask<T>.Pooled: IAsyncTask<T>;
begin
  FExec := aePooled;
  Result := Self;
end;

function TAsyncTask<T>.Target(AComp: TComponent): IAsyncTask<T>;
begin
  TAsyncTargetGuard.Release(FTarget);
  FTarget := nil;
  if AComp <> nil then
    FTarget := TAsyncTargetGuard.CreateFor(AComp);
  Result := Self;
end;

{$ENDREGION}

{$REGION 'TAsyncTargetGuard'}

constructor TAsyncTargetGuard.CreateFor(ATarget: TComponent);
begin
  inherited Create(nil);

  FTarget := ATarget;
  FTarget.FreeNotification(Self);
end;

procedure TAsyncTargetGuard.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FTarget) then
    FTarget := nil;
end;

function TAsyncTargetGuard.Alive: Boolean;
begin
  Result := (FTarget <> nil) and TAsync.Alive(FTarget);
end;

class procedure TAsyncTargetGuard.Release(AGuard: TAsyncTargetGuard);
begin
  if AGuard = nil then
    Exit;

  { 통지 목록은 메인 스레드의 것이다 }
  if TThread.CurrentThread.ThreadID = MainThreadID then
    AGuard.Free
  else
    TThread.ForceQueue(nil,
      procedure
      begin
        AGuard.Free;
      end);
end;

{$ENDREGION}

{$REGION 'TAsync'}

class function TAsync.Alive(AComp: TComponent): Boolean;
begin
  Result := (not TAppInfo.ShuttingDown)
            and (AComp <> nil)
            and (not (csDestroying in AComp.ComponentState))
            and (not (csDesigning in AComp.ComponentState));
end;

class procedure TAsync.LogError(E: Exception; const AContext: string);
begin
  var LMsg := Format('[%s] %s: %s', [AContext, E.ClassName, E.Message]);
  ODS('[ASYNC] %s', [LMsg]);
  try
    TLog.Instance.Error(LMsg, 'ASYNC');
  except
    { 로그 실패 시 무시 — ODS는 이미 출력됨 }
  end;
end;

class function TAsync.NewCancellationToken: ICancellationToken;
begin
  Result := TCancellationToken.Create;
end;

class function TAsync.NewAliveToken: IAliveToken;
begin
  Result := TAliveToken.Create;
end;

class procedure TAsync.PostAlive(const AToken: IAliveToken; const AProc: TProc);
begin
  if not Assigned(AProc) then
  begin
    Exit;
  end;

  { 토큰을 <b>캡처</b>한다 — 참조 카운트로 살아 있으므로 소유자가 죽은 뒤에도 안전하게 읽는다. }
  var LToken := AToken;

  Post(
    procedure
    begin
      if Assigned(LToken) and not LToken.Alive then
      begin
        Exit;
      end;

      AProc();
    end);
end;

class procedure TAsync.Post(const AProc: TProc);
var
  LProc: TProc;
begin
  LProc := AProc;
  TThread.ForceQueue(nil,
    procedure
    begin
      if TAppInfo.ShuttingDown then
        Exit;

      try
        LProc();
      except
        on E: Exception do
          TAsync.LogError(E, 'Post');
      end;
    end);
end;

class procedure TAsync.RunOnBackground(AExec: TAsyncExec; const AProc: TProc);
begin
  { 주의: 풀은 델파이의 TThreadPool.Default 다(전에는 Windows 스레드 풀을 감싼 System.ThreadPoolExt — rtl 은
    OS 무관이라 2026-12-21 바꿨다). 작업에서 새어 나온 예외는 풀이 거둔다(ReportCallbackException). }
  if AExec = aePooled then
    TThreadPool.Default.QueueWorkItem(AProc)
  else
    TThread.CreateAnonymousThread(AProc).Start;
end;

class function TAsync.NewCounter(ACount: Integer; const AOnDone: TProc): ICounter;
begin
  Result := TCounter.Create(ACount, AOnDone);
end;

class procedure TAsync.Run(const AWork: TProc; const ADone: TProc; const AOnError: TProc<Exception>; AExec: TAsyncExec);
var
  { 클로저가 캡처하는 변수는 인라인이 아닌 var 블록 선언 필요 }
  LWork, LDone: TProc;
  LOnError: TProc<Exception>;
  LContext: string;
  LCapture: TFunc<string>;
  LRestore: TProc<string>;
begin
  LWork := AWork;
  LDone := ADone;
  LOnError := AOnError;

  { 메인 스레드 컨텍스트 캡처 — Capture/Restore 핸들러가 등록된 경우만.
    SCPluginManifest 가 plugin 컨텍스트 자동 상속용으로 등록한다. }
  LCapture := FContextCapture;
  LRestore := FContextRestore;
  if Assigned(LCapture) then
    LContext := LCapture()
  else
    LContext := '';

  RunOnBackground(AExec,
    procedure
    var
      LError: Exception;
    begin
      LError := nil;
      { 워커 진입 — 컨텍스트 복원. finally 로 종료 시 클리어. }
      if Assigned(LRestore) then
        LRestore(LContext);

      try
        try
          LWork();
        except
          on E: Exception do
            LError := Exception(AcquireExceptionObject);
        end;
      finally
        { 워커 종료 — ThreadVar 컨텍스트 빈 값으로 복원 (스레드 풀 재사용 대비). }
        if Assigned(LRestore) then
          LRestore('');
      end;

      TThread.Queue(nil,
        procedure
        begin
          if TAppInfo.ShuttingDown then
          begin
            LError.Free;
            Exit;
          end;

          if LError <> nil then
          begin
            try
              if Assigned(LOnError) then
                LOnError(LError)
              else
                TAsync.LogError(LError, 'Run');
            finally
              LError.Free;
            end;
          end
          else
          if Assigned(LDone) then
          begin
            try
              LDone();
            except
              on E: Exception do
                TAsync.LogError(E, 'Run.Done');
            end;
          end;
        end);
    end);
end;

class procedure TAsync.SetContextHandlers(const ACapture: TFunc<string>; const ARestore: TProc<string>);
begin
  FContextCapture := ACapture;
  FContextRestore := ARestore;
end;

class function TAsync.Start<T>(const AFunc: TFunc<T>): IAsyncTask<T>;
begin
  Result := TAsyncTask<T>.Create(AFunc);
end;

class procedure TAsync.SpawnCounted(AExec: TAsyncExec; const AWork: TProc; const ACounter: ICounter);
begin
  RunOnBackground(AExec,
    procedure
    begin
      try
        if Assigned(AWork) then
          AWork();
      except
        on E: Exception do
          TAsync.LogError(E, 'WhenAll/Any');
      end;

      ACounter.Done;
    end);
end;

class procedure TAsync.Delay(AMs: Cardinal; const AProc: TProc);
var
  LProc: TProc;
  LMs: Cardinal;
begin
  LProc := AProc;
  LMs := AMs;
  TThread.CreateAnonymousThread(
    procedure
    begin
      Sleep(LMs);
      TAsync.Post(LProc); { Post 가 ShuttingDown 가드 }
    end
  ).Start;
end;

class function TAsync.Await<T>(const AFunc: TFunc<T>): T;
var
  LEvent: TEvent;
  LResult: T;
  LError: Pointer;
  LFunc: TFunc<T>;
begin
  if TThread.Current.ThreadID = MainThreadID then
    raise EAsyncError.Create(SRes(@SAwaitNotAllowedOnMainThread));

  LFunc := AFunc;
  LError := nil;
  LEvent := TEvent.Create(nil, True, False, '');
  try
    RunOnBackground(aeDedicated,
      procedure
      begin
        try
          LResult := LFunc();
        except
          LError := TObject(AcquireExceptionObject);
        end;
        LEvent.SetEvent;
      end);
    LEvent.WaitFor(INFINITE);
  finally
    LEvent.Free;
  end;

  if LError <> nil then
    raise Exception(LError); { 호출 스레드로 재전파 }

  Result := LResult;
end;

class procedure TAsync.WhenAll(const AWorks: array of TProc; const AOnDone: TProc; AExec: TAsyncExec);
var
  LCounter: ICounter;
begin
  if Length(AWorks) = 0 then
  begin
    if Assigned(AOnDone) then
      TAsync.Post(AOnDone);

    Exit;
  end;

  LCounter := NewCounter(Length(AWorks), AOnDone);
  for var I := 0 to High(AWorks) do
    SpawnCounted(AExec, AWorks[I], LCounter);
end;

class procedure TAsync.WhenAny(const AWorks: array of TProc; const AOnAny: TProc; AExec: TAsyncExec);
var
  LCounter: ICounter;
begin
  if Length(AWorks) = 0 then
  begin
    if Assigned(AOnAny) then
      TAsync.Post(AOnAny);
    Exit;
  end;

  LCounter := TCounter.Create(Length(AWorks), AOnAny, True); { Once }
  for var I := 0 to High(AWorks) do
    SpawnCounted(AExec, AWorks[I], LCounter);
end;

class procedure TAsync.ParallelForEach<T>(const AItems: TArray<T>; const ABody: TProc<T>; const AOnDone: TProc; AMaxConcurrency: Integer);
var
  LN: Integer;
  LWorkers: Integer;
  LNextIndex: Integer;
  LCounter: ICounter;
  LItems: TArray<T>;
  LBody: TProc<T>;
begin
  LN := Length(AItems);
  if LN = 0 then
  begin
    if Assigned(AOnDone) then
      TAsync.Post(AOnDone);
    Exit;
  end;

  LWorkers := AMaxConcurrency;
  if LWorkers <= 0 then
    LWorkers := TThread.ProcessorCount;

  if LWorkers > LN then
    LWorkers := LN;

  LItems := AItems;
  LBody := ABody;
  LNextIndex := 0;
  LCounter := NewCounter(LWorkers, AOnDone);

  for var i := 1 to LWorkers do
    RunOnBackground(aePooled,
      procedure
      var
        LI: Integer;
      begin
        try
          repeat
            LI := TInterlocked.Increment(LNextIndex) - 1;
            if LI >= LN then
              Break;

            try
              LBody(LItems[LI]);
            except
              on E: Exception do
                TAsync.LogError(E, 'ParallelForEach');
            end;
          until False;
        finally
          LCounter.Done;
        end;
      end);
end;

class procedure TAsync.ParallelFor(ALow, AHigh: Integer; const ABody: TProc<Integer>; const AOnDone: TProc; AMaxConcurrency: Integer);
var
  LN: Integer;
  LWorkers: Integer;
  LNext: Integer;
  LHigh: Integer;
  LCounter: ICounter;
  LBody: TProc<Integer>;
begin
  if AHigh < ALow then
  begin
    if Assigned(AOnDone) then
      TAsync.Post(AOnDone);

    Exit;
  end;

  LN := AHigh - ALow + 1;
  LWorkers := AMaxConcurrency;
  if LWorkers <= 0 then
    LWorkers := TThread.ProcessorCount;

  if LWorkers > LN then
    LWorkers := LN;

  LHigh := AHigh;
  LBody := ABody;
  LNext := ALow;
  LCounter := NewCounter(LWorkers, AOnDone);
  for var i := 1 to LWorkers do
    RunOnBackground(aePooled,
      procedure
      var
        LI: Integer;
      begin
        try
          repeat
            LI := TInterlocked.Increment(LNext) - 1;
            if LI > LHigh then
              Break;

            try
              LBody(LI);
            except
              on E: Exception do
                TAsync.LogError(E, 'ParallelFor');
            end;
          until False;
        finally
          LCounter.Done;
        end;
      end
    );
end;

class function TAsync.NewProgress(const AProc: TProc<Integer>): IProgress;
begin
  Result := TProgress.Create(AProc);
end;

class function TAsync.NewLinkedToken(const A, B: ICancellationToken): ICancellationToken;
begin
  Result := TLinkedToken.Create(A, B);
end;

class procedure TAsync.Sync(const AProc: TProc);
var
  LProc: TProc;
begin
  LProc := AProc;

  if TThread.Current.ThreadID = MainThreadID then
  begin
    try
      LProc();
    except
      on E: Exception do
        TAsync.LogError(E, 'Sync');
    end;
  end
  else
    TThread.Synchronize(nil,
      procedure
      begin
        if TAppInfo.ShuttingDown then
          Exit;

        try
          LProc();
        except
          on E: Exception do
            TAsync.LogError(E, 'Sync');
        end;
      end);
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  AsyncResStrings: array[0..1] of TResStringItem;

initialization
  AsyncResStrings[0].Res := @SOperationCancelled; AsyncResStrings[0].Name := 'SOperationCancelled';
  AsyncResStrings[1].Res := @SAwaitNotAllowedOnMainThread; AsyncResStrings[1].Name := 'SAwaitNotAllowedOnMainThread';
  RegisterLangStrings('System.Async', AsyncResStrings);

finalization
  UnregisterLangStrings(AsyncResStrings);

end.
