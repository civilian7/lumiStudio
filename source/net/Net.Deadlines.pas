unit Net.Deadlines;

{ One wheel for all time limits of a pool: 25 ms ticks, one thread, and that thread sleeps without a limit while
  nothing is scheduled. A node lies inside the thing it belongs to and is linked into the slot of its tick; a limit
  further away than one turn stays in its slot for more turns. The wheel holds an address and a tag and tells its
  owner "this one is due" - what that means, and whether the tag is still current, is not its business.

  A fired node is unlinked before the call, and the call is made outside the lock. So a node may be scheduled again
  while its firing is still on the way: the receiver looks at the clock, not at the fact of being called. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Net.Threads;
{$ENDREGION}

type
  PDeadlineNode = ^TDeadlineNode;
  PPDeadlineNode = ^PDeadlineNode;
  TDeadlineNode = record
    NextNode: PDeadlineNode;
    /// <summary>Location of the pointer that points to this node. nil if it is not on the wheel.</summary>
    Linker: PPDeadlineNode;
    DueTick: Int64;
    Owner: Pointer;
    Tag: Int64;
  end;

  TDeadlineFired = procedure(AOwner: Pointer; ATag: Int64);

  TDeadlineWheel = class
  strict private
    const
      { rounding up to a tick, the clock's steps and the system's waking (16 ms each) add up, and 100 ms is promised }
      TickMs = 25;
      SlotCount = 1024;
    var
      FLock: TCriticalSection;
      FWake: TEvent;
      FThread: TNetThread;
      FFired: TDeadlineFired;
      FSlots: array[0..SlotCount - 1] of PDeadlineNode;
      FTick: Int64;
      FCount: Integer;
      FStopping: Boolean;
    procedure Unlink(ANode: PDeadlineNode);
    procedure Turn;
  private
    procedure RunLoop(AThread: TNetThread);
    procedure Wake;
  public
    /// <summary>Only for those of a wheel that exists until the process ends (TNetThread.Watch).</summary>
    procedure WatchLock;
    constructor Create(AFired: TDeadlineFired);
    destructor Destroy; override;
    /// <summary>The clock the wheel uses (milliseconds).</summary>
    class function Now: Int64; static;
    /// <summary>Puts a deadline on the wheel. Moves it if already on.</summary>
    procedure Schedule(ANode: PDeadlineNode; ADueAt, ATag: Int64);
    /// <summary>Takes it off. False means it was not on: the notification has already gone or is going.</summary>
    function Cancel(ANode: PDeadlineNode): Boolean;
  end;

implementation

type
  TWheelThread = class(TNetThread)
  strict private
    FWheel: TDeadlineWheel;
  protected
    procedure Work; override;
    procedure Rouse; override;
  public
    constructor Create(AWheel: TDeadlineWheel);
  end;

  TFiredNode = record
    Owner: Pointer;
    Tag: Int64;
  end;

constructor TWheelThread.Create(AWheel: TDeadlineWheel);
begin
  FWheel := AWheel;
  inherited Create;
end;

procedure TWheelThread.Work;
begin
  FWheel.RunLoop(Self);
end;

procedure TWheelThread.Rouse;
begin
  FWheel.Wake;
end;

{ TDeadlineWheel }

constructor TDeadlineWheel.Create(AFired: TDeadlineFired);
begin
  inherited Create;
  FFired := AFired;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FTick := Now div TickMs;
  { at the end of the program there is nothing left to wait for }
  if not TNetThread.IsEnding then
    FThread := TWheelThread.Create(Self);
end;

destructor TDeadlineWheel.Destroy;
begin
  { the thread is parked, or about to be, and does not come back to say so }
  if TNetThread.IsEnding then
  begin
    TNetThread.WaitStopped;
    Exit;
  end;
  if FThread <> nil then
  begin
    FStopping := True;
    FWake.SetEvent;
    if not TNetThread.TryFree(FThread) then
      Exit;
  end;
  FWake.Free;
  FLock.Free;
  inherited;
end;

class function TDeadlineWheel.Now: Int64;
begin
  Result := Int64(GetTickCount64);
end;

procedure TDeadlineWheel.Unlink(ANode: PDeadlineNode);
begin
  ANode.Linker^ := ANode.NextNode;
  if ANode.NextNode <> nil then
    ANode.NextNode.Linker := ANode.Linker;
  ANode.NextNode := nil;
  ANode.Linker := nil;
  Dec(FCount);
end;

procedure TDeadlineWheel.Schedule(ANode: PDeadlineNode; ADueAt, ATag: Int64);
begin
  FLock.Enter;
  try
    if ANode.Linker <> nil then
      Unlink(ANode);

    { rounded up: never early. A time already past goes into the next tick, or it would wait for a whole turn }
    var Tick := (ADueAt + TickMs - 1) div TickMs;
    if Tick <= FTick then
      Tick := FTick + 1;
    ANode.DueTick := Tick;
    ANode.Tag := ATag;

    var Head: PPDeadlineNode := @FSlots[Tick mod SlotCount];
    ANode.NextNode := Head^;
    ANode.Linker := Head;
    if Head^ <> nil then
      Head^.Linker := @ANode.NextNode;
    Head^ := ANode;

    Inc(FCount);
    if FCount = 1 then
      FWake.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TDeadlineWheel.Cancel(ANode: PDeadlineNode): Boolean;
begin
  FLock.Enter;
  try
    Result := ANode.Linker <> nil;
    if Result then
      Unlink(ANode);
  finally
    FLock.Leave;
  end;
end;

procedure TDeadlineWheel.Turn;
var
  Fired: TArray<TFiredNode>;
begin
  var FiredCount := 0;
  FLock.Enter;
  try
    var Target := Now div TickMs;
    var Tick := FTick + 1;
    { after a long sleep one turn visits every slot }
    if Target - Tick >= SlotCount then
      Tick := Target - SlotCount + 1;

    while Tick <= Target do
    begin
      var Node := FSlots[Tick mod SlotCount];
      while Node <> nil do
      begin
        var Following := Node.NextNode;
        if Node.DueTick <= Tick then
        begin
          if FiredCount = Length(Fired) then
            SetLength(Fired, FiredCount * 2 + 8);
          Fired[FiredCount].Owner := Node.Owner;
          Fired[FiredCount].Tag := Node.Tag;
          Inc(FiredCount);
          Unlink(Node);
        end;
        Node := Following;
      end;
      Inc(Tick);
    end;
    if Target > FTick then
      FTick := Target;
  finally
    FLock.Leave;
  end;

  for var I := 0 to FiredCount - 1 do
    FFired(Fired[I].Owner, Fired[I].Tag);
end;

procedure TDeadlineWheel.WatchLock;
begin
  TNetThread.Watch(FLock);
end;

procedure TDeadlineWheel.Wake;
begin
  FWake.SetEvent;
end;

procedure TDeadlineWheel.RunLoop(AThread: TNetThread);
begin
  while True do
  begin
    { a stale count costs one extra round or is followed by the event: Schedule sets it when the count leaves zero }
    if FCount = 0 then
      FWake.WaitFor(INFINITE)
    else
    begin
      { to the start of the next tick, not a tick's length from now: the system's own lateness (up to 16 ms) would
        otherwise come on top of a tick already begun }
      var Wait := (FTick + 1) * TickMs - Now;
      if Wait > 0 then
        FWake.WaitFor(Cardinal(Wait));
    end;

    if FStopping then
      Exit;
    if not AThread.MayGoOn then
      Exit;
    Turn;
  end;
end;

end.
