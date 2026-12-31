unit Net.Threads;

{ The threads of the library, and what becomes of them when the program ends.

  The run-time library gives the heap back to the system when the last unit is finalized, and only then does the
  system stop the other threads. A thread that is still running in between, or that is woken by an event, touches
  memory that is no longer there. So nothing of ours may run any more when finalization goes past these units: every
  thread is brought to the bottom of its stack and stays there, in a wait for something that does not come.

  They are not made to end. A thread that ends runs code of the run-time library again, and it needs the loader's
  lock, which somebody who unloads a library holds while the units are finalized: waiting for it would never end.
  Only when a package is unloaded (its image is still there after the finalization, and nobody holds that lock) the
  waiting threads are let go and ended in the ordinary way.

  What cannot be brought down in a second - a handler of the user that does not return - is suspended where it is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.SyncObjs,
  { not used: it is here to be finalized after this unit. Its pool waits there for its workers, and one of them may
    be waiting for us }
  System.Threading,
  {$I Net.Backend.inc};
{$ENDREGION}

type
  TClosingBegin = function: Boolean;

  /// <summary>A thread of the library. Fill in Work instead of Execute: each time it wakes from waiting, ask MayGoOn before
  /// anything else, and if False return at once.</summary>
  TNetThread = class abstract(TThread)
  strict private
    FFollowing: TNetThread;
    FListed: Boolean;
    FBegun: Boolean;
    FRest: Integer;
    procedure Park(AHow: Integer);
    procedure Leave;
    class procedure FreezeOthers(ACodeGoes: Boolean); static;
    class function AllQuiet(APatient: Boolean; out AParked: Integer): Boolean; static;
    class procedure BeginRest(AHow: Integer); static;
    class procedure EndRest; static;
    class procedure StayIfMain; static;
  private
    class procedure LetGo; static;
  protected
    procedure Work; virtual; abstract;
    /// <summary>Wakes from waiting. Called by the ending thread; does not lock or wait.</summary>
    procedure Rouse; virtual; abstract;
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>At the bottom of the stack, after every wake. Does not return if the program is ending (returns False only when
/// a package is unloaded).</summary>
    function MayGoOn: Boolean;
    /// <summary>The program is ending: no new work is accepted. Existing work is ending by cancellation and threads may still
/// run.</summary>
    class function IsClosing: Boolean; static;
    /// <summary>Threads have started stopping: no new threads are made.</summary>
    class function IsEnding: Boolean; static;
    /// <summary>Since it has started ending, do not start a waiting call but answer at once with cancel.</summary>
    class function Refuses: Boolean; static;
    /// <summary>Waits for an event another thread of the library will set. False means the program is ending so it will not
    /// come: even then the library's threads may still be running, so shared things are not cleaned up. If the end comes
    /// while a thread of the library is waiting, it does not return.</summary>
    class function WaitOn(AEvent: TEvent): Boolean; static;
    /// <summary>Same, but False means all threads of the library have stopped: shared things may be cleaned up.</summary>
    class function WaitOnOrStopped(AEvent: TEvent): Boolean; static;
    /// <summary>Call only after ending has started. Waits until all stop.</summary>
    class procedure WaitStopped; static;
    /// <summary>Waits for a thread told to stop and frees it. False means the program started ending before that and the
    /// thread remains. On return all have stopped.</summary>
    class function TryFree(AThread: TNetThread): Boolean; static;
    /// <summary>Announces a lock that never goes away. A thread holding it is not suspended there when ending.</summary>
    class procedure Watch(ALock: TCriticalSection); static;
    /// <summary>Before and after an OS call that may block for long and does not touch our heap.</summary>
    class procedure BeginOutside; static;
    class procedure EndOutside; static;
    /// <summary>Time limit for waiting while ending (the TDeadlineWheel.Now clock). One second from the first time asked,
/// shared by all.</summary>
    class function EndLimit: Int64; static;
    /// <summary>Two steps that end everything that exists. ABegin starts ending and answers whether anything is left. When
    /// nothing is left, call ClosingDone.</summary>
    class procedure WhenClosing(ABegin: TClosingBegin); static;
    class procedure ClosingDone; static;
    /// <summary>Ends everything and stops. Called by the unit's finalization; calling it twice is fine.</summary>
    class procedure EndAll; static;
  end;

implementation

const
  EndMs = 1000;
  { even when others have used up the second: threads that only have to notice it. And in a library no longer than this
    for those that have not begun: its units are finalized under the loader's lock, and none begins }
  LeastMs = 100;
  { a thread that is stopped for good: how long the heap and the system may take to answer (a little longer each
    time: the PC may be busy, but many tries are what finds a good moment), and how long other moments are tried, for all threads together }
  TryoutMs = 4;
  TryoutGrowsMs = 2;
  FreezeMs = 1000;
  { one for the thread's own lists, for a shared one, for the system }
  TryoutSizes: array[0..4] of Integer = (24, 700, 9000, 200000, 3000000);

  { GuardState }
  GuardNone = 0;
  GuardReady = 1;
  GuardWatches = 2;
  GuardLetGo = 3;
  GuardDismissed = 4;

  { FRest: who may still touch the heap }
  RestNot = 0;
  { in WaitOn: the event will not come any more once all the others are quiet }
  RestWaiting = 1;
  { in a call of the system that comes back some time }
  RestOutside = 2;
  { at the bottom of its stack, for good }
  RestParked = 3;
  { for good as well, but with somebody's code further up }
  RestParkedInside = 4;
  RestFrozen = 5;

  { State }
  StateRuns = 0;
  { everything there is gets its end, and the threads still work for it }
  StateClosing = 1;
  { threads park at the bottom of their stacks }
  StateEnding = 2;
  { and wherever they come out of a rest }
  StateOver = 3;

threadvar
  { the thread that ends the program loses it }
  OwnThread: TNetThread;

var
  { for the list, and for State when it leaves StateRuns }
  Lock: TCriticalSection;
  First: TNetThread;
  State: Integer;
  Limit: Int64;
  { of the system alone: whoever waits there touches nothing else }
  Gate: TBackendGate;
  Quiet: TBackendGate;
  { for threads that are not ours: nothing new is begun, our threads begin to stop, and all of them stand still }
  CloseBegun: TBackendGate;
  EndBegun: TBackendGate;
  AllStopped: TBackendGate;
  AllClosed: TBackendGate;
  BeginClosing: TClosingBegin;
  { runs EndAll }
  EnderId: TThreadID;
  Ender: TNetThread;
  Watched: array[0..7] of TCriticalSection;
  WatchedCount: Integer;
  GuardCall: TBackendGate;
  TryoutDone: TBackendGate;
  GuardAnswer: TBackendGate;
  GuardState: Integer;
  Guarded: NativeUInt;
  GuardMs: Integer;

function Now: Int64;
begin
  Result := Int64(GetTickCount64);
end;

{ stopped in the middle of something it may hold a lock - of the heap, or of the system: a lookup loads libraries - and
  the end of the program would wait for that for ever. So both are tried at once, and if the answer does not come the
  guard lets the thread run a little further }
function Freeze(AThread: NativeUInt; AGiveUpAt: Int64): Boolean;
begin
  GuardMs := TryoutMs;
  repeat
    ThreadFreeze(AThread);
    { a thread that is only blocked holds nothing; without a guard this is what is hoped for }
    if TInterlocked.CompareExchange(GuardState, 0, 0) = GuardNone then
      Exit(True);

    Guarded := AThread;
    TInterlocked.Exchange(GuardState, GuardWatches);
    GateOpen(GuardCall);
    for var Size in TryoutSizes do
    begin
      var Block: Pointer;
      GetMem(Block, Size);
      FreeMem(Block);
    end;
    { others may still call us: a lock of ours that is held for ever would keep them }
    for var I := 0 to WatchedCount - 1 do
    begin
      Watched[I].Enter;
      Watched[I].Leave;
    end;
    { a library is finalized under the loader's lock: no other thread has it then }
    SystemTryout(not IsLibrary);
    if TInterlocked.CompareExchange(GuardState, GuardReady, GuardWatches) = GuardWatches then
    begin
      GateOpen(TryoutDone);
      GateWait(GuardAnswer, -1);
      Exit(True);
    end;
    { it was let go }
    GateWait(GuardAnswer, -1);
    TInterlocked.Exchange(GuardState, GuardReady);
    Inc(GuardMs, TryoutGrowsMs);
    Sleep(1);
  until Now >= AGiveUpAt;
  Result := False;
end;

{ the first thread that is parked waits here: no memory of ours in this routine }
procedure StandGuard;
begin
  GateOpenAndWait(Quiet, GuardCall);
  while True do
  begin
    if TInterlocked.CompareExchange(GuardState, 0, 0) = GuardDismissed then
      Exit;
    GateWait(TryoutDone, GuardMs);
    if TInterlocked.CompareExchange(GuardState, GuardLetGo, GuardWatches) = GuardWatches then
      ThreadThaw(Guarded)
    else
      { answered in time; the gate may have been opened only now }
      GateWait(TryoutDone, 0);
    GateOpenAndWait(GuardAnswer, GuardCall);
  end;
end;

{ TNetThread }

constructor TNetThread.Create;
begin
  { it runs only after the last constructor }
  inherited Create(False);
  Lock.Enter;
  FFollowing := First;
  First := Self;
  FListed := True;
  Lock.Leave;
end;

destructor TNetThread.Destroy;
begin
  { waits for its end }
  inherited;
  if FListed then
    Leave;
end;

procedure TNetThread.Leave;
begin
  Lock.Enter;
  if First = Self then
    First := FFollowing
  else
  begin
    var Before := First;
    while Before.FFollowing <> Self do
      Before := Before.FFollowing;
    Before.FFollowing := FFollowing;
  end;
  FListed := False;
  Lock.Leave;
end;

procedure TNetThread.Execute;
begin
  FBegun := True;
  OwnThread := Self;
  if MayGoOn then
    Work;
end;

procedure TNetThread.Park(AHow: Integer);
begin
  TInterlocked.Exchange(FRest, AHow);
  { from here on no memory of ours }
  if (AHow = RestParked) and (TInterlocked.CompareExchange(GuardState, GuardReady, GuardNone) = GuardNone) then
    StandGuard
  else
    GateOpenAndWait(Quiet, Gate);
end;

function TNetThread.MayGoOn: Boolean;
begin
  Result := State < StateEnding;
  if not Result then
    Park(RestParked);
end;

class function TNetThread.IsClosing: Boolean;
begin
  Result := State <> StateRuns;
end;

class function TNetThread.IsEnding: Boolean;
begin
  Result := State >= StateEnding;
end;

class procedure TNetThread.WhenClosing(ABegin: TClosingBegin);
begin
  BeginClosing := ABegin;
end;

class procedure TNetThread.ClosingDone;
begin
  GateOpen(AllClosed);
end;

class function TNetThread.Refuses: Boolean;
begin
  Result := State <> StateRuns;
  if Result then
    StayIfMain;
end;

{ Halt on another thread. The main one would go on to the end of the program and finalize the units a second time;
  nobody can wait for it, and the process ends }
class procedure TNetThread.StayIfMain;
begin
  if not IsLibrary and (GetCurrentThreadId = MainThreadID) and (EnderId <> MainThreadID) and (OwnThread = nil) then
    GateWait(Gate, -1);
end;

class procedure TNetThread.BeginRest(AHow: Integer);
begin
  var Thread := OwnThread;
  if Thread = nil then
    Exit;
  TInterlocked.Exchange(Thread.FRest, AHow);
end;

{ the exchange comes before the second look at State, and EndAll does it the other way round: one of the two sees the
  other }
class procedure TNetThread.EndRest;
begin
  { the heap, and with it the object and perhaps the variables of the thread, may be gone already. So nothing but State
    is looked at first. Only for threads of ours: any other would never come back }
  if State = StateOver then
    GateWait(Gate, -1);
  var Thread := OwnThread;
  if Thread = nil then
    Exit;
  TInterlocked.Exchange(Thread.FRest, RestNot);
  if State = StateOver then
    Thread.Park(RestParkedInside);
end;

class function TNetThread.WaitOn(AEvent: TEvent): Boolean;
begin
  if OwnThread = nil then
  begin
    { somebody may be waiting for this thread: a pool of tasks, or the program itself }
    Result := EventOrGate(AEvent, CloseBegun);
    { the event too may have been set by the end of the program: the end of the call follows the gate at once, and a
      thread that wakes late finds both }
    if not Result or (State <> StateRuns) then
      StayIfMain;
    Exit;
  end;
  BeginRest(RestWaiting);
  AEvent.WaitFor(INFINITE);
  EndRest;
  Result := True;
end;

class function TNetThread.WaitOnOrStopped(AEvent: TEvent): Boolean;
begin
  if OwnThread <> nil then
    Exit(WaitOn(AEvent));
  Result := EventOrGate(AEvent, AllStopped);
  if not Result or (State <> StateRuns) then
    StayIfMain;
end;

class procedure TNetThread.WaitStopped;
begin
  if OwnThread = nil then
  begin
    GateWait(AllStopped, -1);
    StayIfMain;
    Exit;
  end;
  BeginRest(RestWaiting);
  GateWait(AllStopped, -1);
  EndRest;
end;

class function TNetThread.TryFree(AThread: TNetThread): Boolean;
begin
  Result := ThreadOrGate(NativeUInt(AThread.Handle), EndBegun);
  if Result then
  begin
    { from the beginning of the end on EndAll goes through the list without the lock: nothing leaves it any more }
    Lock.Enter;
    Result := State < StateEnding;
    if Result then
      AThread.Free;
    Lock.Leave;
  end;
  if not Result then
    WaitStopped;
end;

class procedure TNetThread.Watch(ALock: TCriticalSection);
begin
  Lock.Enter;
  if WatchedCount <= High(Watched) then
  begin
    Watched[WatchedCount] := ALock;
    TInterlocked.Increment(WatchedCount);
  end;
  Lock.Leave;
end;

class procedure TNetThread.BeginOutside;
begin
  BeginRest(RestOutside);
end;

class procedure TNetThread.EndOutside;
begin
  EndRest;
end;

class function TNetThread.EndLimit: Int64;
begin
  if Limit = 0 then
    Limit := Now + EndMs;
  Result := Limit;
end;

{ under Lock }
class function TNetThread.AllQuiet(APatient: Boolean; out AParked: Integer): Boolean;
begin
  Result := False;
  AParked := 0;
  var Thread := First;
  while Thread <> nil do
  begin
    { the program may be ended by a handler; one that ends because its pool is freed is quiet when the system says so }
    var Rest := TInterlocked.CompareExchange(Thread.FRest, 0, 0);
    if (Rest = RestNot) and (Thread <> Ender) and (APatient or Thread.FBegun)
      and not ThreadGone(NativeUInt(Thread.Handle)) then
      Exit;
    if Rest in [RestParked, RestParkedInside] then
      Inc(AParked);
    Thread := Thread.FFollowing;
  end;
  Result := True;
end;

{ Those that did not come down. And if the image goes, those that rest further up as well: a call of the system comes
  back into it, and LetGo opens the gate. At the end of the program it stays, and they park when they come back }
class procedure TNetThread.FreezeOthers(ACodeGoes: Boolean);
begin
  var GiveUpAt := Now + FreezeMs;
  { without the lock: one that is stopped may be waiting for it with another of ours in its hands. New ones come in
    front, and none leaves }
  var Thread := First;
  while Thread <> nil do
  begin
    if (Thread <> Ender) and ((Thread.FRest = RestNot) or ACodeGoes
      and (Thread.FRest in [RestWaiting, RestOutside, RestParkedInside]))
      and not ThreadGone(NativeUInt(Thread.Handle)) then
      if Freeze(NativeUInt(Thread.Handle), GiveUpAt) then
        Thread.FRest := RestFrozen
      {$IFDEF LINUX}
      else
      begin
        { it cannot be stopped and it would run on into a heap that is gone: the process ends here and now, and what
          would still have been finalized is not }
        Flush(Output);
        ProcessEndNow(ExitCode);
      end
      {$ENDIF};
    Thread := Thread.FFollowing;
  end;
end;

class procedure TNetThread.EndAll;
begin
  if State = StateOver then
    Exit;
  Lock.Enter;
  try
    EnderId := GetCurrentThreadId;
    { Halt in a handler. What it still calls must not wait for the others }
    Ender := OwnThread;
    OwnThread := nil;
    TInterlocked.Exchange(State, StateClosing);
    GateOpen(CloseBegun);
  finally
    Lock.Leave;
  end;

  { with the threads still at work: whoever waits for the end of a call, or of a connection, hears it now. A handler
    that ends the program does not return; there may be more above it than the hook knows of }
  if Assigned(BeginClosing) and BeginClosing() then
    GateWait(AllClosed, Integer(if Ender <> nil then LeastMs else Max(EndLimit - Now, LeastMs)));

  Lock.Enter;
  try
    if First <> nil then
    begin
      Quiet := GateMake(bgCounting);
      GuardCall := GateMake(bgForOne);
      TryoutDone := GateMake(bgForOne);
      GuardAnswer := GateMake(bgForOne);
    end;
    TInterlocked.Exchange(State, StateEnding);
    GateOpen(EndBegun);
    var Thread := First;
    while Thread <> nil do
    begin
      Thread.Rouse;
      Thread := Thread.FFollowing;
    end;
  finally
    Lock.Leave;
  end;

  var Parked: Integer;
  var Arrived := 0;
  var GiveUpAt := Max(EndLimit, Now + LeastMs);
  var PatientUntil := if IsLibrary then Now + LeastMs else GiveUpAt;
  while True do
  begin
    Lock.Enter;
    var Done := AllQuiet(Now < PatientUntil, Parked);
    Lock.Leave;
    if Done and (Arrived >= Parked) then
    begin
      { looked at once more afterwards: one may just have come out of its rest }
      if TInterlocked.Exchange(State, StateOver) = StateOver then
        Break;
      Continue;
    end;
    var Left := GiveUpAt - Now;
    if Left <= 0 then
      Break;
    { one that ends in the ordinary way or goes to rest says nothing }
    if Left > 20 then
      Left := 20;
    if GateWait(Quiet, Integer(Left)) then
      Inc(Arrived);
  end;

  TInterlocked.Exchange(State, StateOver);
  FreezeOthers(IsLibrary);
  GateOpen(AllStopped);
end;

{ the image is unloaded next: nobody holds the loader's lock, and the run-time library is whole }
class procedure TNetThread.LetGo;
begin
  if (State <> StateOver) or (First = nil) then
    Exit;
  FreezeOthers(True);
  TInterlocked.Exchange(GuardState, GuardDismissed);
  GateOpen(GuardCall);
  GateOpen(Gate);
  var Thread := First;
  while Thread <> nil do
  begin
    var Following := Thread.FFollowing;
    if Thread.FRest = RestParked then
      Thread.Free;
    Thread := Following;
  end;
end;

{$IFDEF MSWINDOWS}
procedure ModuleLeaves(AModule: HMODULE);
begin
  if AModule <> FindClassHInstance(TNetThread) then
    Exit;
  RemoveModuleUnloadProc(ModuleLeaves);
  TNetThread.LetGo;
end;
{$ENDIF}

initialization
  Lock := TCriticalSection.Create;
  Gate := GateMake(bgForAll);
  CloseBegun := GateMake(bgForAll);
  AllClosed := GateMake(bgForAll);
  EndBegun := GateMake(bgForAll);
  AllStopped := GateMake(bgForAll);
  { a package can be initialized again }
  First := nil;
  State := StateRuns;
  Limit := 0;
  GuardState := GuardNone;
  EnderId := 0;
  Ender := nil;
  WatchedCount := 0;
  BeginClosing := nil;
  TNetThread.Watch(Lock);
  {$IFDEF MSWINDOWS}
  AddModuleUnloadProc(ModuleLeaves);
  {$ENDIF}

finalization
  { Net.Pool has done it already, if it is there }
  TNetThread.EndAll;

end.
