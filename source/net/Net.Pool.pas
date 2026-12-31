unit Net.Pool;

{ The threads that take events from the system's queue, and the wheel that goes with them. A pool does not know what
  it carries: an event names its owner, and the first field of every owner says whom to call.

  These threads are the only ones that run user code, and only from the bottom of their stack. Current tells which
  pool the calling thread belongs to. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Threads,
  Net.Deadlines,
  {$I Net.Backend.inc};
{$ENDREGION}

type
  TPoolEvent = procedure(AOwner: Pointer; const AEvent: TBackendEvent);

  /// <summary>The first field of what owns an event.</summary>
  PPoolTarget = ^TPoolTarget;
  TPoolTarget = record
    OnEvent: TPoolEvent;
  end;

  /// <summary>One name to resolve. The issuer does not hold on to it: the resolving side frees it.</summary>
  TNameRequest = class abstract
  strict private
    FHost: string;
    FPort: Word;
  public
    constructor Create(const AHost: string; APort: Word);
    /// <summary>If False, discard without resolving.</summary>
    function IsWanted: Boolean; virtual; abstract;
    /// <summary>Once on the resolving thread. AFailure is the OS error number; if 0 there is at least one address.</summary>
    procedure Answer(const AAddresses: TArray<TNetAddress>; AFailure: Integer); virtual; abstract;
    property Host: string read FHost;
    property Port: Word read FPort;
  end;

  TNetPool = class
  strict private
    FQueue: TBackendQueue;
    FWheel: TDeadlineWheel;
    FLock: TCriticalSection;
    FThreads: TList<TNetThread>;
    FWanted: Integer;
    FBlocked: Integer;
    FIdleThreads: Integer;
    class function GetCurrent: TNetPool; static;
    function GetHasIdleThread: Boolean;
  private
    procedure RunLoop(AThread: TNetThread);
    procedure RouseOne;
  public
    /// <param name="AThreads">If 0, twice the number of logical CPUs plus one.</param>
    constructor Create(AThreads: Integer = 0);
    /// <summary>Call after everything using this pool is gone. If the program is ending, nothing is collected.</summary>
    destructor Destroy; override;
    /// <summary>The pool the process shares. Created on the first call and kept until the process ends.</summary>
    class function Shared: TNetPool; static;
    /// <summary>Sends a bkPosted event to the owner. ACode is 1 or more.</summary>
    function Post(AOwner: Pointer; ACode: Integer): Boolean;
    /// <summary>A thread of this pool calls these just before and just after waiting for the pool's work to finish. If there
    /// are not enough threads to stand in while waiting, they are created. On a thread outside the pool nothing
    /// happens.</summary>
    class procedure BeginBlocking; static;
    class procedure EndBlocking; static;
    /// <summary>Resolves names on two dedicated threads. The caller does not wait. The two threads belong to the process, not
    /// to a pool: OS name resolution cannot be stopped, so whoever destroys a pool must not wait for it.</summary>
    class procedure Resolve(ARequest: TNameRequest); static;
    class property Current: TNetPool read GetCurrent;
    property Queue: TBackendQueue read FQueue;
    property Wheel: TDeadlineWheel read FWheel;
    /// <summary>Whether there is a thread waiting for work now. The answer at the moment of asking.</summary>
    property HasIdleThread: Boolean read GetHasIdleThread;
  end;

implementation

const
  { above the codes of the owners }
  QuitCode = 1000;
  { only so that MayGoOn is asked }
  WakeCode = 1001;
  ResolverThreads = 2;

type
  TPoolThread = class(TNetThread)
  strict private
    FPool: TNetPool;
  protected
    procedure Work; override;
    procedure Rouse; override;
  public
    constructor Create(APool: TNetPool);
  end;

  TResolverThread = class(TNetThread)
  protected
    procedure Work; override;
    procedure Rouse; override;
  end;

threadvar
  CurrentPool: TNetPool;

var
  SharedPool: TNetPool;
  NamesLock: TCriticalSection;
  NamesReady: TSemaphore;
  NamesWaiting: TQueue<TNameRequest>;
  NamesThreads: Integer;

{ TNameRequest }

constructor TNameRequest.Create(const AHost: string; APort: Word);
begin
  inherited Create;
  FHost := AHost;
  FPort := APort;
end;

procedure TResolverThread.Rouse;
begin
  NamesReady.Release;
end;

procedure TResolverThread.Work;
var
  Lookup: TBackendLookup;
  Addresses: TArray<TNetAddress>;
begin
  while True do
  begin
    NamesReady.WaitFor(INFINITE);
    if not MayGoOn then
      Exit;
    NamesLock.Enter;
    var Request := NamesWaiting.Dequeue;
    NamesLock.Leave;
    try
      try
        if Request.IsWanted then
        begin
          { the system may take many seconds, and nothing stops it: the end of the program does not wait for it }
          NameBegin(Lookup, Request.Host);
          BeginOutside;
          NameAsk(Lookup);
          EndOutside;
          var Failure := NameTake(Lookup, Request.Port, Addresses);
          Request.Answer(Addresses, Failure);
        end;
      finally
        Request.Free;
      end;
    except
      { out of memory at worst: the connect limit ends that one; the thread is needed for the others }
    end;
  end;
end;

constructor TPoolThread.Create(APool: TNetPool);
begin
  FPool := APool;
  inherited Create;
end;

procedure TPoolThread.Work;
begin
  CurrentPool := FPool;
  FPool.RunLoop(Self);
end;

procedure TPoolThread.Rouse;
begin
  FPool.RouseOne;
end;

procedure DeadlineFired(AOwner: Pointer; ATag: Int64);
var
  Event: TBackendEvent;
begin
  Event := Default(TBackendEvent);
  Event.Kind := bkDeadline;
  Event.Owner := AOwner;
  Event.Tag := ATag;
  try
    PPoolTarget(AOwner)^.OnEvent(AOwner, Event);
  except
    { the owners catch their own; the wheel must go on turning for all the others }
  end;
end;

{ TNetPool }

constructor TNetPool.Create(AThreads: Integer);
begin
  inherited Create;
  var Started := BackendStart;
  if not Started.Ok then
    raise ENetError.Create(Started.Text);

  FQueue := QueueOpen;
  if FQueue = 0 then
    raise ENetError.Create('cannot open the event queue');

  FLock := TCriticalSection.Create;
  FThreads := TList<TNetThread>.Create;
  FWheel := TDeadlineWheel.Create(DeadlineFired);
  FWanted := AThreads;
  if FWanted <= 0 then
    FWanted := Integer(TThread.ProcessorCount) * 2 + 1;
  { made at the end of the program it does nothing any more }
  if TNetThread.IsEnding then
    Exit;
  for var I := 1 to FWanted do
    FThreads.Add(TPoolThread.Create(Self));
end;

destructor TNetPool.Destroy;
begin
  { the threads are parked, or about to be, and do not come back to say so }
  if TNetThread.IsEnding then
  begin
    TNetThread.WaitStopped;
    Exit;
  end;
  { the wheel first: its thread posts into the queue }
  FWheel.Free;
  if FThreads <> nil then
  begin
    for var I := 1 to FThreads.Count do
      Post(nil, QuitCode);
    for var Thread in FThreads do
      if not TNetThread.TryFree(Thread) then
        Exit;
    FThreads.Free;
  end;
  if FQueue <> 0 then
    QueueClose(FQueue);
  FLock.Free;
  inherited;
end;

class function TNetPool.Shared: TNetPool;
begin
  { read with a full barrier; two threads that come first at once make two, and the later one gives way }
  Result := TNetPool(TInterlocked.CompareExchange(TObject(SharedPool), nil, nil));
  if Result <> nil then
    Exit;

  Result := TNetPool.Create;
  var Earlier := TInterlocked.CompareExchange(TObject(SharedPool), TObject(Result), nil);
  if Earlier <> nil then
  begin
    Result.Free;
    Result := TNetPool(Earlier);
  end
  else
  begin
    TNetThread.Watch(Result.FLock);
    Result.FWheel.WatchLock;
  end;
end;

class function TNetPool.GetCurrent: TNetPool;
begin
  Result := CurrentPool;
end;

function TNetPool.GetHasIdleThread: Boolean;
begin
  Result := FIdleThreads > 0;
end;

function TNetPool.Post(AOwner: Pointer; ACode: Integer): Boolean;
begin
  Result := QueuePost(FQueue, ACode, AOwner);
end;

class procedure TNetPool.Resolve(ARequest: TNameRequest);
begin
  NamesLock.Enter;
  try
    if NamesWaiting = nil then
    begin
      NamesWaiting := TQueue<TNameRequest>.Create;
      NamesReady := TSemaphore.Create(nil, 0, MaxInt, '');
    end;
    NamesWaiting.Enqueue(ARequest);
    if (NamesThreads < ResolverThreads) and not TNetThread.IsEnding then
    begin
      Inc(NamesThreads);
      TResolverThread.Create;
    end;
  finally
    NamesLock.Leave;
  end;
  NamesReady.Release;
end;

class procedure TNetPool.BeginBlocking;
begin
  var Pool := CurrentPool;
  if Pool = nil then
    Exit;

  Pool.FLock.Enter;
  try
    Inc(Pool.FBlocked);
    if (Pool.FThreads.Count - Pool.FBlocked < Pool.FWanted) and not TNetThread.IsEnding then
      Pool.FThreads.Add(TPoolThread.Create(Pool));
  finally
    Pool.FLock.Leave;
  end;
end;

class procedure TNetPool.EndBlocking;
begin
  var Pool := CurrentPool;
  if Pool = nil then
    Exit;

  Pool.FLock.Enter;
  Dec(Pool.FBlocked);
  Pool.FLock.Leave;
end;

procedure TNetPool.RouseOne;
begin
  Post(nil, WakeCode);
end;

procedure TNetPool.RunLoop(AThread: TNetThread);
var
  Event: TBackendEvent;
begin
  while True do
  begin
    TInterlocked.Increment(FIdleThreads);
    QueueWait(FQueue, Event);
    TInterlocked.Decrement(FIdleThreads);
    if (Event.Kind = bkPosted) and (Event.Code = QuitCode) then
      Exit;
    if not AThread.MayGoOn then
      Exit;

    try
      PPoolTarget(Event.Owner)^.OnEvent(Event.Owner, Event);
    except
      { user code is caught where it is called; whatever gets here must not take the thread with it }
    end;
  end;
end;

initialization
  NamesLock := TCriticalSection.Create;
  TNetThread.Watch(NamesLock);
  { a package can be initialized again }
  SharedPool := nil;
  NamesWaiting := nil;
  NamesThreads := 0;

finalization
  { everything that uses a pool is finalized by now, and what this unit rests on is still there. The pool itself, its
    queue and the slots stay }
  TNetThread.EndAll;

end.
