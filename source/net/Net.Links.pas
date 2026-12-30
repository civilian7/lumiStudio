unit Net.Links;

{ Connections: a handle, a slot, two lanes.

  A handle (TNetLink) is the address of a slot and a generation. Slots are never freed and are used again with a new
  generation, so a handle can always be looked at, and one that is out of date does nothing and says so.

  protocol lane  everything that changes a connection: socket, protocol, bytes waiting to go, closing. No user code.
                 Whoever brings work drains the lane, whatever thread that is.
  notice lane    user code only, on the pool's threads only, from the bottom of their stack. The library holds nothing
                 meanwhile, so a handler may send, close, stop, or wait for another connection.

  A connection's life ends in steps: the socket is closed and "disconnected" goes into the notice lane as the last
  notice; when that has been handled and the system has given back every operation, the slot leaves its group and is
  free. So a slot found free has nothing left over from before.

  Locks: one for the whole unit (Registry: free slots and the groups' lists), taken on connect and close only, and
  the wheel's own. Neither is held while anything else is called. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.SyncObjs,
  Net.Types,
  {$IFDEF NETFAULTS}
  Net.Faults,
  {$ENDIF}
  Net.Lanes,
  Net.Threads,
  Net.Deadlines,
  Net.Pool,
  Net.Protocol,
  {$I Net.Backend.inc};
{$ENDREGION}

type
  /// <summary>Handle of a connection. Copy it like a value. It holds nothing, and may be called after disconnection.</summary>
  TNetLink = record
  private
    FSlot: Pointer;
    FGeneration: Int64;
    procedure BringSend(const AData: TBytes; ACode: Integer);
  private
    class function Make(ASlot: Pointer; AGeneration: Int64): TNetLink; static;
    procedure AbortUnready;
  public
    /// <summary>Sends in order. It only holds the array without copying, so do not change its content after passing it.
    /// ACode is the number the top protocol receives in Sending; if not 0, an empty array is delivered too.</summary>
    function Send(const AData: TBytes; ACode: Integer = 0): TSendResult;
    /// <summary>Takes it even beyond the limit. Use only for what the user side of a protocol must send (close, the rest of
    /// a blocked message), and the caller bounds the amount. False means closed.</summary>
    function SendOverLimit(const AData: TBytes; ACode: Integer): Boolean;
    /// <summary>Ends only the sending side after sending what was handed over. Receiving continues. False if already
/// closed.</summary>
    function FinishSending: Boolean;
    /// <summary>Closes after sending what was handed over. False if there is no such connection.</summary>
    function Close: Boolean;
    /// <summary>Disconnects at once. The backlog is discarded. False if there is no such connection.</summary>
    function Abort: Boolean;
    /// <summary>The answer at that moment. It may already be wrong on the next line.</summary>
    function IsOpen: Boolean;
    /// <summary>Family is nfaNone before the connection is made.</summary>
    function Peer: TNetAddress;
    /// <summary>Bytes Send took that have not yet gone out. Counted by the size the caller gave.</summary>
    function PendingBytes: Integer;
    /// <summary>Unique within the process and never reused. 0 is an empty handle.</summary>
    property Id: Int64 read FGeneration;
  end;

  TLinkEvent = reference to procedure(ALink: TNetLink);
  TLinkDataEvent = reference to procedure(ALink: TNetLink; const AData: TBytes);
  TLinkEndEvent = reference to procedure(ALink: TNetLink; const AError: TNetError);
  TLinkNoticeEvent = reference to procedure(ALink: TNetLink; ANotice: TNetNotice);
  /// <summary>Decides whether to accept.</summary>
  TLinkAdmitEvent = reference to function(const APeer: TNetAddress): Boolean;
  /// <summary>Creates one protocol or a layered stack (the top one) per connection. Set by the library's layers, and
  /// called outside the connection's queue.</summary>
  TProtocolFactory = reference to function: TNetProtocol;

  /// <summary>Limits. 0 is off.</summary>
  TLinkOptions = record
    IdleMs: Integer;
    /// <summary>From name resolution until all protocols are ready. For an accepted connection, until ready.</summary>
    ConnectMs: Integer;
    /// <summary>After Close, time to wait for the backlog to go out and the peer to close. Also when reading the rest of what
    /// has arrived after a send failed: disconnects if nothing is read for this long.</summary>
    CloseMs: Integer;
    MaxPendingSend: Integer;
    MaxNoticeBytes: Integer;
    MaxLinks: Integer;
    KeepAliveMs: Integer;
    NoDelay: Boolean;
    /// <summary>Receive buffer an outgoing connection holds while waiting (default 0). Even if the peer answers briefly and
    /// disconnects right away while you are sending a lot, the answer is not missed: Windows discards what has not yet
    /// been taken out when a reset arrives. 32 KiB or less.</summary>
    EarlyBytes: Integer;
    class function Default: TLinkOptions; static;
  end;

  /// <summary>Connections with the same owner: limits, handlers, list. The creator frees it. Set handlers and limits
  /// before connections exist.</summary>
  TLinkGroup = class
  strict private
    type
      TClosingTarget = record
        Target: TPoolTarget;
        Group: TLinkGroup;
      end;
  strict private
    FPool: TNetPool;
    FIdle: TEvent;
    FFirst: Pointer;
    FCount: Integer;
    FHolds: Integer;
    FRefused: Integer;
    FStopping: Boolean;
    { stopping, and every link has been told: there is nothing left to do for another Stop }
    FAllTold: Boolean;
    FWhenIdle: Pointer;
    { freed after the threads were stopped: slots still point here }
    FLeftBehind: Boolean;
    { all groups of the process }
    FNextGroup: TLinkGroup;
    FPreviousGroup: TLinkGroup;
    FClosingTarget: TClosingTarget;
    { the end of the program waits for it }
    FAwaited: Boolean;
    class procedure ClosingPosted(AOwner: Pointer; const AEvent: TBackendEvent); static;
    procedure Abort(const AReason: TNetError);
    procedure ShowIdle;
    function TakeWhenIdle: Pointer;
    procedure TellIdle(ATarget: Pointer);
    function NewProtocol: TNetProtocol;
  private
    class function BeginClosing: Boolean; static;
    function Acquire(out AError: TNetError): Pointer;
    function StartOut(const AHost: string; const AAddresses: TArray<TNetAddress>; APort: Word; AProtocol: TNetProtocol;
      AConnectMs: Integer; const ABegun: TLinkEvent; out AError: TNetError): TNetLink;
    function TakeSocket(ASocket: TBackendSocket; AOnPoolFloor: Boolean): TNetError;
    function Recycle(ASlot: Pointer): Boolean;
  public
    Options: TLinkOptions;
    OnProtocol: TProtocolFactory;
    OnConnected: TLinkEvent;
    /// <summary>Bytes of a connection without a protocol.</summary>
    OnReceived: TLinkDataEvent;
    /// <summary>An event raised by the protocol. The library frees it after the call.</summary>
    OnNotice: TLinkNoticeEvent;
    /// <summary>Room became available after srFull was received.</summary>
    OnWritable: TLinkEvent;
    OnConnectFailed: TLinkEndEvent;
    /// <summary>Can look at the peer of an accepted socket and reject it. It is before the connection exists, so there is no
/// notification when rejected.</summary>
    OnAdmit: TLinkAdmitEvent;
    /// <summary>An accepted connection ended before OnConnected (handshake failure, unusable socket).</summary>
    OnAcceptFailed: TLinkEndEvent;
    /// <summary>Exactly once per OnConnected, as the last notification of that connection.</summary>
    OnDisconnected: TLinkEndEvent;
    /// <summary>Once on the thread pool before the connections are cut when the program ends. Not called if there are no
/// connections or holds.</summary>
    OnProgramEnd: TThreadMethod;
    constructor Create(APool: TNetPool);
    procedure BeforeDestruction; override;
    procedure FreeInstance; override;
    /// <summary>Cuts everything and waits for notifications to finish. Raises if called inside a notification of this
/// pool.</summary>
    destructor Destroy; override;
    /// <summary>Connects to a numeric address. The result arrives as one of OnConnected or OnConnectFailed. If it cannot even
    /// start, AError has the reason and the handle is empty.</summary>
    function Connect(const AAddress: TNetAddress; out AError: TNetError): TNetLink; overload;
    /// <summary>Connects to a name or numeric address. A name is resolved on another thread, and the resulting addresses are
    /// tried in turn within ConnectMs. If all fail, the most informative failure arrives (in the order refused, timeout,
    /// no route).</summary>
    function Connect(const AHost: string; APort: Word; out AError: TNetError): TNetLink; overload;
    /// <summary>For when the protocol stack and time limit differ per connection. AStack is the top one (nil if none) and is
    /// taken over whatever the result. OnProtocol is not asked. If AConnectMs is negative, the value of Options; 0 is
    /// none.</summary>
    /// <param name="ABegun">Once, on the calling thread, when the handle is set and nothing has happened to this
    /// connection yet. This is where the owner adds the connection to its list: it always precedes the first
    /// notification. Not called if it cannot start (AError).</param>
    function Connect(const AHost: string; APort: Word; AStack: TNetProtocol; AConnectMs: Integer;
      const ABegun: TLinkEvent; out AError: TNetError): TNetLink; overload;
    /// <summary>Takes over a connected socket made elsewhere. Whatever the result, the socket belongs to this pool from the
    /// moment of the call: if it cannot take it, it closes it and returns the reason. A failure after taking it arrives
    /// as OnAcceptFailed.</summary>
    function Adopt(ASocket: TBackendSocket): TNetError;
    /// <summary>A socket accepted by a listening endpoint. Call only from the base of a pool thread.</summary>
    procedure Accept(ASocket: TBackendSocket);
    /// <summary>The connections existing at that moment.</summary>
    function CurrentLinks: TArray<TNetLink>;
    /// <summary>Cuts everything and accepts no new connections. It does not wait, so it can be called inside a notification.</summary>
    procedure Stop;
    /// <summary>Calls Stop, and once there are no connections or holds, sends a bkPosted event once to ATarget (whose first
    /// field is TPoolTarget). Does not wait. That event is outside notifications, so the pool may be freed there. The
    /// pool must exist until then.</summary>
    procedure StopThen(ATarget: Pointer);
    /// <summary>Cuts only connections not yet ready (connecting or handshaking). Does not wait.</summary>
    procedure AbortUnready;
    /// <summary>Accepts again. False if there are connections not yet ended.</summary>
    function Resume: Boolean;
    /// <summary>Waits until there are no connections or holds. Raises if called inside a notification of this pool. False
    /// means the program is ending so that cannot happen: what the connections hold is not freed.</summary>
    function WaitIdle: Boolean;
    /// <summary>Holds WaitIdle until something that is not a connection but needs this pool (a listening endpoint) is
/// done.</summary>
    procedure Hold;
    /// <summary>Before and after calling user code while holding this pool somewhere other than a notification. If the
    /// program is ended inside it (Halt), this pool is not waited for.</summary>
    function EnterCall: TLinkGroup;
    class procedure LeaveCall(AOuter: TLinkGroup); static;
    procedure Release;
    /// <summary>Whether the calling thread is processing a notification of this pool.</summary>
    function InOwnNotice: Boolean;
    property Pool: TNetPool read FPool;
    property Count: Integer read FCount;
    /// <summary>Number closed right after accepting because MaxLinks was exceeded.</summary>
    property Refused: Integer read FRefused;
  end;

/// <summary>Number of slots made so far (the peak number of connections rounded up to 32).</summary>
function LinkSlotCount: Integer;

implementation

const
  ReadSize = 32768;
  { one connection reads this many pieces before the others get their turn }
  {$IFDEF NETFAULTS}
  { every hand-over and every partly done write as often as possible }
  ReadRounds = 1;
  WriteSize = 1000;
  LaneRounds = 1;
  {$ELSE}
  ReadRounds = 8;
  WriteSize = 65536;
  LaneRounds = 64;
  {$ENDIF}
  SlotsPerBlock = 32;
  { sends up to this size are copied together into one of at most WriteSize; copying more costs more than it saves }
  JoinSize = 16 * 1024;
  { a turn of Flushed counts as so many items of the lane: it encodes and writes a slice, not one small message }
  FlushWeight = 4;
  { reading waits while the peer leaves more than this of the protocols' own bytes untaken }
  OwnLimit = 256 * 1024;
  { bytes thrown away after Close before the connection is cut; not for one closed with CloseDiscarding }
  DiscardLimit = 1024 * 1024;

  { codes of posted events }
  PostedWork = 1;
  PostedNotices = 2;
  PostedRead = 3;

  { SendState: what Send has to decide at once, in one word, so that a decision and the generation it was made for
    cannot come apart. Bits 0..30 bytes not yet gone, 31 somebody was told srFull, 32 no more sends, 33..63 the low
    bits of the generation. }
  PendingMask = Int64($7FFFFFFF);
  WantedBit = Int64($80000000);
  ShutBit = Int64($100000000);
  GenerationShift = 33;

type
  TLinkState = (lsFree, lsConnecting, lsOpen,
    { Close was asked for: what is waiting still goes }
    lsDraining,
    { all gone and FIN sent: waiting for the peer's }
    lsFinishing,
    { socket closed; waiting for the last notice and the system's operations }
    lsEnded);

  { what the protocols say before FIN }
  TFarewell = (fsNone, fsSaying, fsSaid);

  TOpKind = (okStart, okConnect, okNames, okSend, okFinishSending, okClose, okAbort, okAbortUnready, okResumeRead, okNoticesOver, okExpired, okEvent);

  TLinkOp = class(TLaneItem)
  public
    Kind: TOpKind;
    Generation: Int64;
    constructor Create(AKind: TOpKind; AGeneration: Int64);
  end;

  TSendOp = class(TLinkOp)
  public
    Data: TBytes;
    Code: Integer;
  end;

  { bytes waiting for the socket, and what is no longer pending when the last of them has gone }
  TOutItem = class(TLaneItem)
  public
    Data: TBytes;
    Size: Integer;
    Offset: Integer;
    Credit: TSendCredit;
  end;

  TStartOp = class(TLinkOp)
  public
    Socket: TBackendSocket;
    Host: string;
    Port: Word;
    Addresses: TArray<TNetAddress>;
    Protocol: TNetProtocol;
    ConnectMs: Integer;
    destructor Destroy; override;
  end;

  TNamesOp = class(TLinkOp)
  public
    Addresses: TArray<TNetAddress>;
    Failure: Integer;
  end;

  TAbortOp = class(TLinkOp)
  public
    Error: TNetError;
  end;

  TEventOp = class(TLinkOp)
  public
    Event: TBackendEvent;
  end;

  PLinkSlot = ^TLinkSlot;
  TLinkSlot = record
    { first: the pool finds the slot's routine here }
    Target: TPoolTarget;
    Work: TLane;
    Notices: TLane;
    { read by anyone; changed in the protocol lane when the slot is given back }
    Generation: Int64;
    SendState: Int64;
    { The connection (its generation) that was asked this last. Once is enough: whoever asks without pause would bring
      work faster than it is done, and the last notice waits for an empty lane }
    AbortAskedOf: Int64;
    CloseAskedOf: Int64;
    UnreadyAskedOf: Int64;
    SendLimit: Integer;
    { bytes the notice lane holds, and whether reading waits for it }
    NoticeBytes: Integer;
    ReadPaused: Integer;

    { under Registry }
    NextSlot: PLinkSlot;
    PreviousSlot: PLinkSlot;
    Group: TLinkGroup;

    { the protocol lane's }
    State: TLinkState;
    Outgoing: Boolean;
    { "connected" went out, so "disconnected" has to }
    Announced: Boolean;
    PeerEnded: Boolean;
    ClosedByPeer: Boolean;
    { the last notice has been handled }
    NoticesOver: Boolean;
    { the first notice of a batch made this lane's owner the owner of the notice lane as well }
    OwesNotices: Boolean;
    { a posted event will go on reading }
    ReadPosted: Boolean;
    { stopped before it was started }
    Doomed: Boolean;
    { FinishSending was called }
    FinishAsked: Boolean;
    FinSent: Boolean;
    { sending failed: nothing goes out any more, but what the peer said before is still read }
    SendBroken: Boolean;
    SendError: TNetError;
    { DrainWork is to start reading }
    ReadAgain: Boolean;
    { one of the protocols has asked to be told when its bytes have gone }
    FlushAsked: Boolean;
    { and not on the thread of whoever sends }
    FlushOnPool: Boolean;
    Farewell: TFarewell;
    { PeerAddress is written }
    PeerKnown: Boolean;
    Discarded: Integer;
    { bytes the protocols sent of themselves and the peer has not taken }
    OwnPending: Integer;
    Top: TNetProtocol;
    Bottom: TNetProtocol;
    { replaced or ended, to be freed when nobody on the stack can hold them; linked by Above }
    Buried: TNetProtocol;
    { sent by the user before the connection was there }
    FirstEarly: TSendOp;
    LastEarly: TSendOp;
    FirstOut: TOutItem;
    LastOut: TOutItem;
    { another send is already in the owner's hands: bytes for the socket wait for its bytes }
    Holding: Boolean;
    LastActive: Int64;
    LimitAt: Int64;
    { after our FIN: how long the peer's may take, 0 as long as LimitAt says }
    EndMs: Integer;
    { closed with CloseDiscarding: how long it may be silent (0 any), and all in all; the time that ends at }
    QuietMs: Integer;
    TotalMs: Integer;
    TotalAt: Int64;
    { connecting: when the next address gets its turn }
    AttemptAt: Int64;
    HostName: string;
    Addresses: TArray<TNetAddress>;
    AddressesTried: Integer;
    { this attempt was given up and its operation is still to come back }
    AttemptError: TNetError;
    { the most telling failure so far }
    ConnectError: TNetError;
    { when the wheel will call, 0 if it will not }
    WheelDueAt: Int64;
    PeerAddress: TNetAddress;
    Deadline: TDeadlineNode;
    Link: TBackendLink;
  end;

  { a name on its way through the resolver. It holds nothing: the answer is an item with a generation like any other }
  TNamesRequest = class(TNameRequest)
  strict private
    FSlot: PLinkSlot;
    FGeneration: Int64;
  public
    constructor Create(ASlot: PLinkSlot; const AHost: string; APort: Word);
    function IsWanted: Boolean; override;
    procedure Answer(const AAddresses: TArray<TNetAddress>; AFailure: Integer); override;
  end;

threadvar
  NoticeGroup: TLinkGroup;
  { the connection whose notices this thread is working through, while there are more of them in its hands }
  NoticesFollowOf: PLinkSlot;
  CallingGroup: TLinkGroup;

var
  Registry: TCriticalSection;
  FirstGroup: TLinkGroup;
  { those the end of the program waits for }
  AwaitedGroups: Integer;
  FreeSlots: PLinkSlot;
  SlotCount: Integer;
  LastGeneration: Int64;

procedure SlotEvent(AOwner: Pointer; const AEvent: TBackendEvent); forward;
procedure DrainWork(ASlot: PLinkSlot; AOnPoolFloor: Boolean); forward;
procedure Finish(ASlot: PLinkSlot; const AError: TNetError); forward;
procedure PumpRead(ASlot: PLinkSlot; AReadable: Boolean); forward;
procedure SendHeld(ASlot: PLinkSlot); forward;
procedure FailLink(ASlot: PLinkSlot; AFault: Exception); forward;
procedure Apply(ASlot: PLinkSlot; AFrom: TNetProtocol; var AOutput: TNetOutput); forward;
procedure BeginChanged(ASlot: PLinkSlot; ALowest, AHighest: TNetProtocol; const ARest: TBytes); forward;

function LinkSlotCount: Integer;
begin
  Result := SlotCount;
end;

procedure FreeStack(ATop: TNetProtocol);
begin
  while ATop <> nil do
  begin
    var Following := ATop.Below;
    ATop.Free;
    ATop := Following;
  end;
end;

constructor TLinkOp.Create(AKind: TOpKind; AGeneration: Int64);
begin
  Kind := AKind;
  Generation := AGeneration;
end;

destructor TStartOp.Destroy;
begin
  { one that was never used }
  FreeStack(Protocol);
  inherited;
end;

function AbortOp(AGeneration: Int64; const AError: TNetError): TAbortOp;
begin
  Result := TAbortOp.Create(okAbort, AGeneration);
  Result.Error := AError;
end;

procedure BringWork(ASlot: PLinkSlot; AItem: TLinkOp; AOnPoolFloor: Boolean);
begin
  if ASlot.Work.Push(AItem) then
    DrainWork(ASlot, AOnPoolFloor);
end;

{ from any thread. An old handle may take the mark from the connection that is there now: then that one is asked twice }
procedure AskOnce(ASlot: PLinkSlot; var AAskedOf: Int64; AKind: TOpKind; AGeneration: Int64; const AReason: TNetError);
begin
  if (AAskedOf = AGeneration) or (ASlot.Generation <> AGeneration) then
    Exit;
  { before the mark: with no memory for it, nothing has been asked }
  var Item: TLinkOp;
  if AKind = okAbort then
    Item := AbortOp(AGeneration, AReason)
  else
    Item := TLinkOp.Create(AKind, AGeneration);
  if TInterlocked.Exchange(AAskedOf, AGeneration) = AGeneration then
    Item.Free
  else
    BringWork(ASlot, Item, False);
end;

{ TNamesRequest }

constructor TNamesRequest.Create(ASlot: PLinkSlot; const AHost: string; APort: Word);
begin
  inherited Create(AHost, APort);
  FSlot := ASlot;
  FGeneration := ASlot.Generation;
end;

function TNamesRequest.IsWanted: Boolean;
begin
  Result := FSlot.Generation = FGeneration;
end;

procedure TNamesRequest.Answer(const AAddresses: TArray<TNetAddress>; AFailure: Integer);
begin
  var Item := TNamesOp.Create(okNames, FGeneration);
  Item.Addresses := AAddresses;
  Item.Failure := AFailure;
  BringWork(FSlot, Item, False);
end;

{ the word of the send state: from any thread }

function ShiftedGeneration(AGeneration: Int64): Int64; inline;
begin
  Result := (AGeneration and PendingMask) shl GenerationShift;
end;

function SameGeneration(AState, AGeneration: Int64): Boolean; inline;
begin
  Result := (AState shr GenerationShift) = (AGeneration and PendingMask);
end;

function ReserveSend(ASlot: PLinkSlot; AGeneration: Int64; ACount: Integer; AOverLimit: Boolean): TSendResult;
begin
  while True do
  begin
    var Seen := ASlot.SendState;
    if not SameGeneration(Seen, AGeneration) or (Seen and ShutBit <> 0) then
      Exit(srClosed);
    { a code alone takes no room, however full it is }
    if ACount = 0 then
      Exit(srQueued);

    { one message larger than the limit goes when nothing is waiting; otherwise it could never be sent }
    var Pending := Seen and PendingMask;
    if (not AOverLimit and (Pending > 0) and (Pending + ACount > ASlot.SendLimit))
      or (Pending + ACount > PendingMask) then
    begin
      if (Seen and WantedBit <> 0)
        or (TInterlocked.CompareExchange(ASlot.SendState, Seen or WantedBit, Seen) = Seen) then
        Exit(srFull);
    end
    else if TInterlocked.CompareExchange(ASlot.SendState, Seen + ACount, Seen) = Seen then
      Exit(srQueued);
  end;
end;

function ShutSends(ASlot: PLinkSlot; AGeneration: Int64): Boolean;
begin
  while True do
  begin
    var Seen := ASlot.SendState;
    if not SameGeneration(Seen, AGeneration) or (Seen and ShutBit <> 0) then
      Exit(False);
    if TInterlocked.CompareExchange(ASlot.SendState, Seen or ShutBit, Seen) = Seen then
      Exit(True);
  end;
end;

{ from here to SlotEvent: only the owner of the protocol lane }

{ after anything that may have ended the connection: True = leave the slot alone, its group may be gone }
function Over(ASlot: PLinkSlot): Boolean; inline;
begin
  Result := ASlot.State in [lsFree, lsEnded];
end;

procedure Emit(ASlot: PLinkSlot; ANotice: TNetNotice);
begin
  TInterlocked.Add(ASlot.NoticeBytes, ANotice.Cost);
  if ASlot.Notices.Push(ANotice) then
    ASlot.OwesNotices := True;
end;

procedure ReleaseCredit(ASlot: PLinkSlot; const ACredit: TSendCredit);
begin
  Dec(ASlot.OwnPending, ACredit.Own);
  if ACredit.Plain = 0 then
    Exit;

  while True do
  begin
    var Seen := ASlot.SendState;
    var Fresh := Seen - ACredit.Plain;
    var Tell := (Seen and WantedBit <> 0) and (Fresh and PendingMask <= ASlot.SendLimit div 2);
    if Tell then
      Fresh := Fresh and not WantedBit;
    if TInterlocked.CompareExchange(ASlot.SendState, Fresh, Seen) = Seen then
    begin
      if Tell and (Fresh and ShutBit = 0) then
        Emit(ASlot, TNetNotice.Create(nkWritable));
      Exit;
    end;
  end;
end;

{ a protocol that has left may still be in the hands of a routine further down the stack; DrainWork frees it }
procedure Bury(ASlot: PLinkSlot; AProtocol: TNetProtocol);
begin
  AProtocol.Gone := True;
  AProtocol.Below := nil;
  AProtocol.Above := ASlot.Buried;
  ASlot.Buried := AProtocol;
end;

procedure FreeBuried(ASlot: PLinkSlot);
begin
  while ASlot.Buried <> nil do
  begin
    var Protocol := ASlot.Buried;
    ASlot.Buried := Protocol.Above;
    try
      Protocol.Free;
    except
      { its own fault; the connection is not to pay for it }
    end;
  end;
end;

{ Whoever waits for the group goes on as soon as this is done, so nothing of this connection may still be in the hands
  of the thread that does it: DrainWork calls it with every item freed, and nobody else does }
procedure TryRecycle(ASlot: PLinkSlot);
begin
  if (ASlot.State <> lsEnded) or not ASlot.NoticesOver or ASlot.ReadPosted or not LinkIdle(ASlot.Link) then
    Exit;

  { bytes that were with the system when the socket was closed }
  while ASlot.FirstOut <> nil do
  begin
    var Item := ASlot.FirstOut;
    ASlot.FirstOut := TOutItem(Item.NextItem);
    Item.Free;
  end;
  ASlot.LastOut := nil;
  if ASlot.Link.Early <> nil then
  begin
    FreeMem(ASlot.Link.Early);
    ASlot.Link.Early := nil;
    ASlot.Link.EarlySize := 0;
  end;

  ASlot.State := lsFree;
  ASlot.Outgoing := False;
  ASlot.Announced := False;
  ASlot.PeerEnded := False;
  ASlot.ClosedByPeer := False;
  ASlot.NoticesOver := False;
  ASlot.Doomed := False;
  ASlot.FinishAsked := False;
  ASlot.FinSent := False;
  ASlot.SendBroken := False;
  ASlot.SendError := TNetError.None;
  ASlot.ReadAgain := False;
  ASlot.FlushAsked := False;
  ASlot.FlushOnPool := False;
  ASlot.Farewell := fsNone;
  ASlot.PeerKnown := False;
  ASlot.Discarded := 0;
  ASlot.OwnPending := 0;
  ASlot.LimitAt := 0;
  ASlot.EndMs := 0;
  ASlot.QuietMs := 0;
  ASlot.TotalMs := 0;
  ASlot.TotalAt := 0;
  ASlot.AttemptAt := 0;
  ASlot.WheelDueAt := 0;
  ASlot.ReadPaused := 0;
  ASlot.HostName := '';
  ASlot.Addresses := nil;
  ASlot.AddressesTried := 0;
  ASlot.AttemptError := TNetError.None;
  ASlot.ConnectError := TNetError.None;
  if not ASlot.Group.Recycle(ASlot) then
  begin
    { DrainWork comes back here }
    ASlot.State := lsEnded;
    ASlot.NoticesOver := True;
    Exit;
  end;
  {$IFDEF NETFAULTS}
  PauseAfterRecycle;
  {$ENDIF}
end;

procedure FreeSends(var AFirst, ALast: TSendOp);
begin
  while AFirst <> nil do
  begin
    var Item := AFirst;
    AFirst := TSendOp(Item.NextItem);
    Item.Free;
  end;
  ALast := nil;
end;

procedure Finish(ASlot: PLinkSlot; const AError: TNetError);
begin
  if Over(ASlot) then
    Exit;

  { AError may live in what is cleared below }
  var Error := AError;
  if ASlot.Holding then
    SendHeld(ASlot);
  ASlot.State := lsEnded;
  ShutSends(ASlot, ASlot.Generation);
  LinkClose(ASlot.Link);
  { always, whatever WheelDueAt says: a node left behind would lie in the wheel of a pool this slot may outlive }
  ASlot.Group.Pool.Wheel.Cancel(@ASlot.Deadline);
  ASlot.WheelDueAt := 0;

  FreeSends(ASlot.FirstEarly, ASlot.LastEarly);
  { the first piece may still be with the system; it goes when the operation has come back }
  var Item := ASlot.FirstOut;
  if (Item <> nil) and LinkWriting(ASlot.Link) then
  begin
    var Kept := Item;
    Item := TOutItem(Item.NextItem);
    Kept.NextItem := nil;
    ASlot.LastOut := Kept;
  end
  else
  begin
    ASlot.FirstOut := nil;
    ASlot.LastOut := nil;
  end;
  while Item <> nil do
  begin
    var Following := TOutItem(Item.NextItem);
    Item.Free;
    Item := Following;
  end;

  var Protocol := ASlot.Top;
  ASlot.Top := nil;
  ASlot.Bottom := nil;
  while Protocol <> nil do
  begin
    var Following := Protocol.Below;
    try
      Protocol.Closed(Error);
    except
      { the others and the user still have to hear of the end }
    end;
    Bury(ASlot, Protocol);
    Protocol := Following;
  end;

  if ASlot.Announced then
    Emit(ASlot, TEndNotice.Create(nkDisconnected, Error))
  else
  begin
    { never announced, so there is no "disconnected" either; whose it was decides who is told }
    if Error.Ok then
      Error := TNetError.Make(nfCancelled, 'closed before it was connected');
    Emit(ASlot, TEndNotice.Create(nkConnectFailed, Error));
  end;
end;

procedure Sooner(var ADue: Int64; ATime: Int64); inline;
begin
  if (ATime > 0) and ((ADue = 0) or (ATime < ADue)) then
    ADue := ATime;
end;

procedure UpdateDeadline(ASlot: PLinkSlot);
begin
  if Over(ASlot) then
    Exit;

  var Due := ASlot.LimitAt;
  if ASlot.State = lsConnecting then
    Sooner(Due, ASlot.AttemptAt)
  else if ASlot.State = lsOpen then
  begin
    if ASlot.Group.Options.IdleMs > 0 then
      Sooner(Due, ASlot.LastActive + ASlot.Group.Options.IdleMs);
    var Protocol := ASlot.Bottom;
    while Protocol <> nil do
    begin
      Sooner(Due, Protocol.DueAt);
      Protocol := Protocol.Above;
    end;
  end;

  { a limit that only moved further away is left alone: when the wheel calls too early, it is set again then.
    So traffic never touches the wheel }
  if (Due = 0) or ((ASlot.WheelDueAt > 0) and (ASlot.WheelDueAt <= Due)) then
    Exit;
  ASlot.WheelDueAt := Due;
  ASlot.Group.Pool.Wheel.Schedule(@ASlot.Deadline, Due, ASlot.Generation);
end;

{ closed with CloseDiscarding: every byte starts the silence anew, the whole is fixed }
procedure MoveQuietLimit(ASlot: PLinkSlot);
begin
  ASlot.LimitAt := ASlot.TotalAt;
  if ASlot.QuietMs > 0 then
    Sooner(ASlot.LimitAt, TDeadlineWheel.Now + ASlot.QuietMs);
end;

function EndOfClose(ASlot: PLinkSlot): TNetError;
begin
  if ASlot.SendBroken then
    Result := ASlot.SendError
  else if ASlot.ClosedByPeer then
    Result := TNetError.Make(nfClosed, 'closed by the peer')
  else
    Result := TNetError.None;
end;

{ the end of reading: with sending broken before, that is what went wrong }
procedure FinishReading(ASlot: PLinkSlot; const AWhat: string);
begin
  if ASlot.SendBroken then
    Finish(ASlot, ASlot.SendError)
  else
    Finish(ASlot, BackendError(ASlot.Link.LastError, AWhat));
end;

{ The peer may have said why before it stopped taking (an answer that refuses a large body), so an open connection is
  read to its end first; then it ends with this error. The bytes that did not go stay counted: they never went.
  Reading goes on by itself where it waits, for the system or for a handler; only where it waits for the peer to take
  our own bytes has it to be started again, and DrainWork does that. }
procedure BreakSending(ASlot: PLinkSlot);
begin
  var Error := BackendError(ASlot.Link.LastError, 'send');
  if (ASlot.State <> lsOpen) or ASlot.PeerEnded then
  begin
    Finish(ASlot, Error);
    Exit;
  end;

  ASlot.SendBroken := True;
  ASlot.SendError := Error;
  ShutSends(ASlot, ASlot.Generation);
  while ASlot.FirstOut <> nil do
  begin
    var Item := ASlot.FirstOut;
    ASlot.FirstOut := TOutItem(Item.NextItem);
    Item.Free;
  end;
  ASlot.LastOut := nil;
  if ASlot.Group.Options.CloseMs > 0 then
    Sooner(ASlot.LimitAt, TDeadlineWheel.Now + ASlot.Group.Options.CloseMs);
  UpdateDeadline(ASlot);
  ASlot.ReadAgain := True;
end;

{ the count, not only the list: a send that was accepted before Close may still be on its way into this lane, or
  inside a protocol }
function Drained(ASlot: PLinkSlot): Boolean;
begin
  Result := (ASlot.SendState and PendingMask = 0) and (ASlot.OwnPending = 0) and (ASlot.FirstOut = nil);
end;

{ after Close or FinishSending: when everything that was accepted has gone, the protocols say goodbye, then FIN }
procedure FinishWhenDrained(ASlot: PLinkSlot);
var
  Output: TNetOutput;
begin
  if not ((ASlot.State = lsDraining) or ((ASlot.State = lsOpen) and ASlot.FinishAsked)) then
    Exit;

  if not ASlot.FinSent then
  begin
    if (ASlot.Farewell = fsSaying) or not Drained(ASlot) then
      Exit;
    if ASlot.Farewell = fsNone then
    begin
      { from the top: what an upper one says still has to pass the lower ones }
      ASlot.Farewell := fsSaying;
      var Protocol := ASlot.Top;
      while Protocol <> nil do
      begin
        if Protocol.Begun then
        begin
          Output.Reset;
          try
            Protocol.Closing(Output);
            Apply(ASlot, Protocol, Output);
          except
            Output.Discard;
            raise;
          end;
          if Over(ASlot) then
            Exit;
        end;
        Protocol := Protocol.Below;
      end;
      ASlot.Farewell := fsSaid;
      if not Drained(ASlot) then
        Exit;
    end;
    ASlot.FinSent := True;
    LinkFinish(ASlot.Link);
  end;

  if ASlot.State = lsDraining then
    if ASlot.PeerEnded then
      Finish(ASlot, EndOfClose(ASlot))
    else
    begin
      ASlot.State := lsFinishing;
      if ASlot.TotalMs > 0 then
      begin
        ASlot.TotalAt := TDeadlineWheel.Now + ASlot.TotalMs;
        MoveQuietLimit(ASlot);
        UpdateDeadline(ASlot);
      end
      else if ASlot.EndMs > 0 then
      begin
        Sooner(ASlot.LimitAt, TDeadlineWheel.Now + ASlot.EndMs);
        UpdateDeadline(ASlot);
      end;
    end;
end;

procedure BeginClose(ASlot: PLinkSlot);
begin
  if (ASlot.State = lsConnecting) or ((ASlot.State = lsOpen) and not ASlot.Announced) then
    Finish(ASlot, TNetError.Make(nfCancelled, 'closed before it was connected'))
  else if ASlot.SendBroken and (ASlot.State = lsOpen) then
    Finish(ASlot, ASlot.SendError)
  else if ASlot.State = lsOpen then
  begin
    ASlot.State := lsDraining;
    var CloseMs := ASlot.Group.Options.CloseMs;
    if CloseMs > 0 then
      ASlot.LimitAt := TDeadlineWheel.Now + CloseMs;
    UpdateDeadline(ASlot);
    FinishWhenDrained(ASlot);
    { from now on input is thrown away, but it has to be read to see the peer's end }
    ASlot.ReadPaused := 0;
    PumpRead(ASlot, False);
  end;
end;

{ True: the bytes are out of the program or the system takes no more now; False: nothing goes any more }
function WriteSome(ASlot: PLinkSlot; const AData: TBytes; ASize: Integer; var AOffset: Integer): Boolean;
var
  Count: Integer;
begin
  while AOffset < ASize do
  begin
    var Piece := ASize - AOffset;
    if Piece > WriteSize then
      Piece := WriteSize;

    case LinkWrite(ASlot.Link, @AData[AOffset], Piece, Count) of
      boDone:
        Inc(AOffset, Count);
      boWait:
        Exit(True);
    else
      BreakSending(ASlot);
      Exit(False);
    end;
  end;
  ASlot.LastActive := TDeadlineWheel.Now;
  Result := True;
end;

procedure FlushOut(ASlot: PLinkSlot);
begin
  while (ASlot.FirstOut <> nil) and not LinkWriting(ASlot.Link) do
  begin
    var Item := ASlot.FirstOut;
    if not WriteSome(ASlot, Item.Data, Item.Size, Item.Offset) then
      Exit;

    if Item.Offset < Item.Size then
    begin
      var Piece := Item.Size - Item.Offset;
      if Piece > WriteSize then
        Piece := WriteSize;
      case LinkWaitWrite(ASlot.Link, @Item.Data[Item.Offset], Piece) of
        boWait:
          Exit;
        boDone:
          Inc(Item.Offset, Piece);
      else
        BreakSending(ASlot);
        Exit;
      end;
    end;

    if Item.Offset >= Item.Size then
    begin
      ASlot.FirstOut := TOutItem(Item.NextItem);
      if ASlot.FirstOut = nil then
        ASlot.LastOut := nil;
      var Credit := Item.Credit;
      Item.Free;
      ReleaseCredit(ASlot, Credit);
    end;
  end;
  FinishWhenDrained(ASlot);
end;

{ the connection ends while bytes are held back (a close frame, an alert): what the system takes at once still goes }
procedure SendHeld(ASlot: PLinkSlot);
var
  Count: Integer;
begin
  ASlot.Holding := False;
  while (ASlot.FirstOut <> nil) and not LinkWriting(ASlot.Link) do
  begin
    var Item := ASlot.FirstOut;
    while Item.Offset < Item.Size do
    begin
      var Piece := Item.Size - Item.Offset;
      if Piece > WriteSize then
        Piece := WriteSize;
      if LinkWrite(ASlot.Link, @Item.Data[Item.Offset], Piece, Count) <> boDone then
        Exit;
      Inc(Item.Offset, Count);
    end;
    ASlot.FirstOut := TOutItem(Item.NextItem);
    if ASlot.FirstOut = nil then
      ASlot.LastOut := nil;
    Item.Free;
  end;
end;

{ puts the bytes behind those of the last item, if that one is small and the system has not seen it }
function JoinToLast(ASlot: PLinkSlot; const AData: TBytes; ASize: Integer; const ACredit: TSendCredit): Boolean;
begin
  var Last := ASlot.LastOut;
  Result := (Last <> nil) and (ASize <= JoinSize) and (Last.Size + ASize <= WriteSize)
    and ((Last <> ASlot.FirstOut) or ((Last.Offset = 0) and not LinkWriting(ASlot.Link)));
  if not Result then
    Exit;

  var Needed := Last.Size + ASize;
  if Needed > Length(Last.Data) then
    SetLength(Last.Data, Max(Needed, Min(2 * Needed, WriteSize)));
  Move(AData[0], Last.Data[Last.Size], ASize);
  Last.Size := Needed;
  Inc(Last.Credit.Plain, ACredit.Plain);
  Inc(Last.Credit.Own, ACredit.Own);
end;

{ below all protocols }
procedure WriteOut(ASlot: PLinkSlot; const AData: TBytes; ASize: Integer; const ACredit: TSendCredit);
begin
  if ASlot.SendBroken then
    Exit;
  if ASlot.FinSent then
  begin
    { a protocol that answers after our end (a pong): nothing can go out any more }
    ReleaseCredit(ASlot, ACredit);
    Exit;
  end;

  var Offset := 0;
  if (ASlot.FirstOut = nil) and not ASlot.Holding then
  begin
    if not WriteSome(ASlot, AData, ASize, Offset) then
      Exit;
    if Offset >= ASize then
    begin
      ReleaseCredit(ASlot, ACredit);
      FinishWhenDrained(ASlot);
      Exit;
    end;
  end;

  if (Offset = 0) and JoinToLast(ASlot, AData, ASize, ACredit) then
  begin
    if not ASlot.Holding then
      FlushOut(ASlot);
    Exit;
  end;

  var Item := TOutItem.Create;
  Item.Data := AData;
  Item.Size := ASize;
  Item.Offset := Offset;
  Item.Credit := ACredit;
  if ASlot.LastOut = nil then
    ASlot.FirstOut := Item
  else
    ASlot.LastOut.NextItem := Item;
  ASlot.LastOut := Item;
  if not ASlot.Holding then
    FlushOut(ASlot);
end;

{ bytes on their way to the socket, from above AInto (nil: below all protocols) }
procedure SendDown(ASlot: PLinkSlot; AInto: TNetProtocol; var AData: TBytes; ASize, ACode: Integer;
  const ACredit: TSendCredit);
var
  Output: TNetOutput;
begin
  if AInto = nil then
  begin
    WriteOut(ASlot, AData, ASize, ACredit);
    Exit;
  end;

  if Length(AData) <> ASize then
    SetLength(AData, ASize);
  AInto.EnterCredit(ASize, ACredit);
  Output.Reset;
  try
    AInto.Sending(AData, ACode, Output);
    Apply(ASlot, AInto, Output);
  except
    Output.Discard;
    raise;
  end;
end;

procedure AcceptSend(ASlot: PLinkSlot; const AData: TBytes; ACode: Integer);
var
  Credit: TSendCredit;
begin
  Credit.Plain := Length(AData);
  Credit.Own := 0;
  var Data := AData;
  SendDown(ASlot, ASlot.Top, Data, Length(Data), ACode, Credit);
  { a code without bytes leaves nothing behind that would come back here }
  if not Over(ASlot) then
    FinishWhenDrained(ASlot);
end;

{ what a user sends before the connection is there waits here, so that no protocol sees it before its start }
procedure TakeSend(ASlot: PLinkSlot; const AData: TBytes; ACode: Integer);
begin
  if ASlot.Announced and (ASlot.State in [lsOpen, lsDraining]) then
    AcceptSend(ASlot, AData, ACode)
  else if not ASlot.Announced and not (ASlot.State in [lsEnded]) then
  begin
    var Item := TSendOp.Create(okSend, ASlot.Generation);
    Item.Data := AData;
    Item.Code := ACode;
    if ASlot.LastEarly = nil then
      ASlot.FirstEarly := Item
    else
      ASlot.LastEarly.NextItem := Item;
    ASlot.LastEarly := Item;
  end;
end;

{ starts the protocols from the lowest up, each when those below it are ready, and says "connected" when all are }
procedure Advance(ASlot: PLinkSlot);
var
  Output: TNetOutput;
begin
  var Protocol := ASlot.Bottom;
  while (Protocol <> nil) and not ASlot.Announced do
  begin
    if not Protocol.Begun then
    begin
      Protocol.Begun := True;
      Output.Reset;
      try
        Protocol.Started(Output);
        { Apply comes back here for the ones above }
        Apply(ASlot, Protocol, Output);
      except
        Output.Discard;
        raise;
      end;
      Exit;
    end;
    if not Protocol.IsReady then
      Exit;
    Protocol := Protocol.Above;
  end;
  if ASlot.Announced then
    Exit;

  ASlot.Announced := True;
  if not ASlot.SendBroken then
    ASlot.LimitAt := 0;
  Emit(ASlot, TNetNotice.Create(nkConnected));
  while (ASlot.FirstEarly <> nil) and not Over(ASlot) do
  begin
    var Item := ASlot.FirstEarly;
    ASlot.FirstEarly := TSendOp(Item.NextItem);
    if ASlot.FirstEarly = nil then
      ASlot.LastEarly := nil;
    try
      AcceptSend(ASlot, Item.Data, Item.Code);
    finally
      Item.Free;
    end;
  end;
end;

{ one that comes in after the connection was announced: only itself has to be started }
procedure StartLate(ASlot: PLinkSlot; AProtocol: TNetProtocol);
var
  Output: TNetOutput;
begin
  AProtocol.Begun := True;
  AProtocol.CameLate := True;
  Output.Reset;
  try
    AProtocol.Started(Output);
    Apply(ASlot, AProtocol, Output);
  except
    Output.Discard;
    raise;
  end;
end;

procedure Feed(ASlot: PLinkSlot; AProtocol: TNetProtocol; AData: PByte; ACount: Integer);
var
  Output: TNetOutput;
begin
  Output.Reset;
  try
    AProtocol.Received(AData, ACount, Output);
    Apply(ASlot, AProtocol, Output);
  except
    Output.Discard;
    raise;
  end;
end;

{ the receiving side has ended below AProtocol (nil: below the notices) }
procedure PassPeerEnd(ASlot: PLinkSlot; AProtocol: TNetProtocol);
var
  Output: TNetOutput;
begin
  if (AProtocol = nil) and ASlot.Announced then
    { a peer that asks and then ends its side still gets its answer: closing begins when the handlers of all it sent
      have run }
    Emit(ASlot, TNetNotice.Create(nkPeerFinished))
  else if (AProtocol = nil) or not AProtocol.Begun then
    Finish(ASlot, TNetError.Make(nfClosed, 'closed by the peer before the connection was ready'))
  else
  begin
    Output.Reset;
    try
      AProtocol.PeerFinished(Output);
      Apply(ASlot, AProtocol, Output);
    except
      Output.Discard;
      raise;
    end;
  end;
end;

{ puts ANew (a protocol or a stack of them, given by its top) between two neighbours; answers its lowest }
function PutBetween(ASlot: PLinkSlot; ANew, AAbove, ABelow: TNetProtocol): TNetProtocol;
begin
  Result := ANew;
  while Result.Below <> nil do
    Result := Result.Below;
  ANew.Above := AAbove;
  Result.Below := ABelow;
  if AAbove = nil then
    ASlot.Top := ANew
  else
    AAbove.Below := ANew;
  if ABelow = nil then
    ASlot.Bottom := Result
  else
    ABelow.Above := Result;
end;

{ what AFrom wrote down, in the order TNetOutput promises; empties the output. After every step that hands something
  on, the connection may be over or AFrom replaced }
procedure Apply(ASlot: PLinkSlot; AFrom: TNetProtocol; var AOutput: TNetOutput);

  procedure EmitAll;
  begin
    while AOutput.FirstNotice <> nil do
    begin
      var Notice := AOutput.FirstNotice;
      AOutput.FirstNotice := TNetNotice(Notice.NextItem);
      Emit(ASlot, Notice);
    end;
    AOutput.LastNotice := nil;
  end;

  function Stopped: Boolean;
  begin
    Result := Over(ASlot) or AFrom.Gone;
    if Result then
      AOutput.Discard;
  end;

begin
  if Stopped then
    Exit;
  if ASlot.Announced then
    EmitAll;
  if AOutput.FlushAsked then
  begin
    AFrom.AwaitsFlush := True;
    ASlot.FlushAsked := True;
    ASlot.FlushOnPool := ASlot.FlushOnPool or AOutput.FlushOnPool;
  end;

  if AOutput.DeadlineMs >= 0 then
  begin
    AFrom.DueAt := 0;
    if AOutput.DeadlineMs > 0 then
      AFrom.DueAt := TDeadlineWheel.Now + AOutput.DeadlineMs;
    UpdateDeadline(ASlot);
  end;

  var Credit := AFrom.LeaveCredit;
  if AOutput.ByteCount > 0 then
  begin
    { a protocol's own bytes (a handshake, a pong, a refusal) are never refused, but they count: reading waits while
      the peer does not take them }
    if (Credit.Plain = 0) and (Credit.Own = 0) then
    begin
      Credit.Own := AOutput.ByteCount;
      Inc(ASlot.OwnPending, Credit.Own);
    end;
    var Bytes := AOutput.Bytes;
    AOutput.Bytes := nil;
    SendDown(ASlot, AFrom.Below, Bytes, AOutput.ByteCount, 0, Credit);
    if Stopped then
      Exit;
  end
  else if (Credit.Plain > 0) or (Credit.Own > 0) then
    ReleaseCredit(ASlot, Credit);

  if not ASlot.Announced then
  begin
    { a failure must not be announced as a connection first }
    if AOutput.Ending <> oeFail then
      Advance(ASlot);
    if Stopped then
      Exit;
    if AOutput.FirstNotice <> nil then
      if ASlot.Announced then
        EmitAll
      else
        raise ENetError.Create('a protocol reported something before all were ready');
  end;

  if AOutput.UpCount > 0 then
  begin
    var Up := AOutput.UpBytes;
    AOutput.UpBytes := nil;
    if AFrom.Above = nil then
    begin
      if not ASlot.Announced then
        raise ENetError.Create('a protocol passed bytes up before all were ready');
      if Length(Up) <> AOutput.UpCount then
        SetLength(Up, AOutput.UpCount);
      Emit(ASlot, TNetNotice.Create(nkReceived, Up));
    end
    else if not AFrom.Above.Begun then
      raise ENetError.Create('a protocol passed bytes up before it was ready')
    else
      Feed(ASlot, AFrom.Above, @Up[0], AOutput.UpCount);
    if Stopped then
      Exit;
  end;

  if AOutput.UpEnded then
  begin
    PassPeerEnd(ASlot, AFrom.Above);
    if Stopped then
      Exit;
  end;

  if AOutput.Successor <> nil then
  begin
    var Fresh := AOutput.Successor;
    AOutput.Successor := nil;
    var Rest := AOutput.Rest;
    ReleaseCredit(ASlot, AFrom.DropCredit);
    var Lowest := PutBetween(ASlot, Fresh, AFrom.Above, AFrom.Below);
    Bury(ASlot, AFrom);
    BeginChanged(ASlot, Lowest, Fresh, Rest);
  end
  else if AOutput.Lower <> nil then
  begin
    var Fresh := AOutput.Lower;
    AOutput.Lower := nil;
    var Lowest := PutBetween(ASlot, Fresh, AFrom, AFrom.Below);
    BeginChanged(ASlot, Lowest, Fresh, AOutput.Rest);
  end;
  if Over(ASlot) then
    Exit;

  case AOutput.Ending of
    oeFail:
      Finish(ASlot, AOutput.Error);
    oeClose:
      begin
        ShutSends(ASlot, ASlot.Generation);
        ASlot.EndMs := AOutput.EndMs;
        ASlot.QuietMs := AOutput.QuietMs;
        ASlot.TotalMs := AOutput.TotalMs;
        BeginClose(ASlot);
      end;
  end;
end;

{ new ones from ALowest to AHighest are in their place: start them, then give them what was left }
procedure BeginChanged(ASlot: PLinkSlot; ALowest, AHighest: TNetProtocol; const ARest: TBytes);
begin
  if ASlot.Announced then
  begin
    var Protocol := ALowest;
    while True do
    begin
      StartLate(ASlot, Protocol);
      if Over(ASlot) or Protocol.Gone or (Protocol = AHighest) then
        Break;
      Protocol := Protocol.Above;
    end;
  end
  else
    Advance(ASlot);
  if (Length(ARest) > 0) and not Over(ASlot) and not ALowest.Gone then
    Feed(ASlot, ALowest, @ARest[0], Length(ARest));
end;

procedure Deliver(ASlot: PLinkSlot; AData: PByte; ACount: Integer);
begin
  if ASlot.Bottom <> nil then
  begin
    Feed(ASlot, ASlot.Bottom, AData, ACount);
    Exit;
  end;

  var Copied: TBytes;
  SetLength(Copied, ACount);
  Move(AData^, Copied[0], ACount);
  Emit(ASlot, TNetNotice.Create(nkReceived, Copied));
end;

procedure PeerDone(ASlot: PLinkSlot);
begin
  ASlot.PeerEnded := True;
  if ASlot.State = lsOpen then
  begin
    ASlot.ClosedByPeer := True;
    PassPeerEnd(ASlot, ASlot.Bottom);
  end
  else if ASlot.State = lsFinishing then
    Finish(ASlot, EndOfClose(ASlot));
end;

{ True: reading stops here and the notice lane will start it again }
function PauseRead(ASlot: PLinkSlot): Boolean;
begin
  if ASlot.State <> lsOpen then
    Exit(False);
  var Limit := ASlot.Group.Options.MaxNoticeBytes;
  if (Limit <= 0) or (ASlot.NoticeBytes < Limit) then
    Exit(False);

  { say it first, then look again: the other side counts down first and then looks at the mark. Whoever takes the
    mark away goes on reading }
  TInterlocked.Exchange(ASlot.ReadPaused, 1);
  Result := (TInterlocked.Add(ASlot.NoticeBytes, 0) > Limit div 2)
    or (TInterlocked.Exchange(ASlot.ReadPaused, 0) = 0);
end;

{ AReadable: there is probably something, so read before asking to be told }
procedure PumpRead(ASlot: PLinkSlot; AReadable: Boolean);
var
  Buffer: array[0..ReadSize - 1] of Byte;
  Count: Integer;
begin
  var Rounds := 0;
  while (ASlot.State in [lsOpen, lsDraining, lsFinishing]) and not ASlot.PeerEnded and not ASlot.ReadPosted
    and not LinkReading(ASlot.Link) and (ASlot.ReadPaused = 0)
    { the peer asks and does not take the answers: the end of a write goes on from here }
    and ((ASlot.OwnPending <= OwnLimit) or (ASlot.State <> lsOpen) or ASlot.SendBroken) do
  begin
    if Rounds >= ReadRounds then
    begin
      ASlot.ReadPosted := ASlot.Group.Pool.Post(ASlot, PostedRead);
      Rounds := 0;
      Continue;
    end;
    Inc(Rounds);

    if not AReadable then
      case LinkWaitRead(ASlot.Link) of
        boWait:
          Exit;
        boFailed:
          begin
            FinishReading(ASlot, 'receive');
            Exit;
          end;
      end;

    AReadable := False;
    case LinkRead(ASlot.Link, @Buffer[0], ReadSize, Count) of
      boDone:
        begin
          { a full buffer means there is more; asking the system again would cost a call for the same answer }
          AReadable := Count = ReadSize;
          ASlot.LastActive := TDeadlineWheel.Now;
          if ASlot.SendBroken and ASlot.Announced and (ASlot.Group.Options.CloseMs > 0) then
            { one who takes it slowly gets all of it }
            ASlot.LimitAt := ASlot.LastActive + ASlot.Group.Options.CloseMs;
          if ASlot.State = lsOpen then
          begin
            Deliver(ASlot, @Buffer[0], Count);
            if PauseRead(ASlot) then
              Exit;
          end
          else if ASlot.TotalAt > 0 then
            MoveQuietLimit(ASlot)
          else if ASlot.TotalMs = 0 then
          begin
            Inc(ASlot.Discarded, Count);
            if ASlot.Discarded > DiscardLimit then
              Finish(ASlot, TNetError.Make(nfTooLarge, 'the peer kept sending after the close'));
          end;
        end;
      boEnd:
        PeerDone(ASlot);
      boFailed:
        FinishReading(ASlot, 'receive');
    end;
  end;
end;

{ the socket has taken everything: those who asked are told, from the lowest up, each at most once, until the socket is
  full again. One above a protocol that still holds bytes waits, for its own may be among them. Called between the
  items of the lane only, so never from inside a protocol. False: nobody was told }
function TellFlushed(ASlot: PLinkSlot): Boolean;
var
  Output: TNetOutput;
begin
  Result := False;
  ASlot.FlushAsked := False;
  var OnPool := ASlot.FlushOnPool;
  ASlot.FlushOnPool := False;
  { the last words have been said, or nothing can go out any more }
  if Over(ASlot) or (ASlot.Farewell <> fsNone) or ASlot.SendBroken then
    Exit;

  var Waiting := False;
  var HeldBelow := False;
  try
    var Protocol := ASlot.Bottom;
    while Protocol <> nil do
    begin
      if Protocol.AwaitsFlush then
        if HeldBelow then
          Waiting := True
        { once closing has begun, Closing stands in for it unless there are bytes to bring out }
        else if (ASlot.State = lsOpen) or Protocol.OwesCredit then
        begin
          Result := True;
          Protocol.AwaitsFlush := False;
          Output.Reset;
          try
            Protocol.Flushed(Output);
            Apply(ASlot, Protocol, Output);
          except
            Output.Discard;
            raise;
          end;
          if Over(ASlot) then
            Exit;
          if Protocol.Gone or (ASlot.FirstOut <> nil) then
          begin
            { the others get their turn when this has gone }
            Waiting := True;
            Break;
          end;
        end;
      HeldBelow := HeldBelow or Protocol.OwesCredit;
      Protocol := Protocol.Above;
    end;
  except
    on E: Exception do
      FailLink(ASlot, E);
  end;
  if Over(ASlot) then
    Exit;

  if Waiting then
  begin
    ASlot.FlushAsked := True;
    ASlot.FlushOnPool := ASlot.FlushOnPool or OnPool;
  end;
  if Result then
  begin
    { what was let go without a byte written }
    FinishWhenDrained(ASlot);
    { reading may have stopped because of the protocols' own bytes among those held }
    PumpRead(ASlot, False);
  end;
end;

procedure Open(ASlot: PLinkSlot);
begin
  ASlot.PeerAddress := LinkPeer(ASlot.Link);
  if ASlot.PeerAddress.Family = nfaNone then
  begin
    Finish(ASlot, TNetError.Make(nfClosed, 'the peer was gone at once'));
    Exit;
  end;
  ASlot.PeerKnown := True;
  ASlot.State := lsOpen;
  ASlot.AttemptAt := 0;
  ASlot.LastActive := TDeadlineWheel.Now;
  Advance(ASlot);
  UpdateDeadline(ASlot);
  PumpRead(ASlot, False);
end;

{ which of two failures says more: that this PC has no port left (nothing was asked then), an answer of the host,
  silence, no way there }
function Weight(AKind: TNetFailure): Integer;
begin
  case AKind of
    nfNone:
      Result := 0;
    nfBusy:
      Result := 5;
    nfRefused:
      Result := 4;
    nfTimeout:
      Result := 3;
    nfUnreachable:
      Result := 2;
  else
    Result := 1;
  end;
end;

procedure NoteFailure(ASlot: PLinkSlot; const AError: TNetError);
begin
  if Weight(AError.Kind) >= Weight(ASlot.ConnectError.Kind) then
    ASlot.ConnectError := AError;
end;

function ConnectText(ASlot: PLinkSlot): string;
begin
  Result := 'connect to ' + ASlot.HostName;
  if ASlot.AddressesTried > 0 then
  begin
    var Address := ASlot.Addresses[ASlot.AddressesTried - 1];
    if Address.HostText <> ASlot.HostName then
      Result := Result + ' (' + Address.HostText + ')';
    Result := Result + ' port ' + IntToStr(Address.Port);
  end;
end;

{ the next address, or the end. No operation of the attempt before is left }
procedure TryNext(ASlot: PLinkSlot);
begin
  var Options := ASlot.Group.Options;
  while ASlot.AddressesTried < Length(ASlot.Addresses) do
  begin
    ASlot.AttemptError := TNetError.None;
    ASlot.AttemptAt := 0;
    var Left := Length(ASlot.Addresses) - ASlot.AddressesTried;
    { a silent address must not use up the time of those behind it }
    if (ASlot.LimitAt > 0) and (Left > 1) then
    begin
      var Time := TDeadlineWheel.Now;
      ASlot.AttemptAt := Time + Max(1, (ASlot.LimitAt - Time) div Left);
    end;
    UpdateDeadline(ASlot);

    var Address := ASlot.Addresses[ASlot.AddressesTried];
    Inc(ASlot.AddressesTried);
    var Failure := 0;
    case LinkConnect(ASlot.Link, Address, ASlot.Group.Pool.Queue, Options.NoDelay, Options.KeepAliveMs) of
      boWait:
        Exit;
      boDone:
        Failure := LinkConnectDone(ASlot.Link);
    else
      Failure := ASlot.Link.LastError;
    end;
    if Failure = 0 then
    begin
      Open(ASlot);
      Exit;
    end;
    NoteFailure(ASlot, BackendError(Failure, ConnectText(ASlot)));
    LinkClose(ASlot.Link);
  end;
  Finish(ASlot, ASlot.ConnectError);
end;

procedure ConnectEnded(ASlot: PLinkSlot; AFailure: Integer);
begin
  if ASlot.State <> lsConnecting then
    Exit;

  if ASlot.AttemptError.Ok then
  begin
    if AFailure = 0 then
    begin
      Open(ASlot);
      Exit;
    end;
    NoteFailure(ASlot, BackendError(AFailure, ConnectText(ASlot)));
    LinkClose(ASlot.Link);
  end;
  TryNext(ASlot);
end;

{ one family after the other, beginning with the one the system put first (RFC 8305, section 4): when a whole family
  has no way out, the second try is already of the other }
function Alternated(const AAddresses: TArray<TNetAddress>): TArray<TNetAddress>;
begin
  SetLength(Result, Length(AAddresses));
  if Length(AAddresses) = 0 then
    Exit;

  var Used := 0;
  var Same := 0;
  var Different := 0;
  var First := AAddresses[0].Family;
  while Used < Length(Result) do
  begin
    while (Same < Length(AAddresses)) and (AAddresses[Same].Family <> First) do
      Inc(Same);
    if Same < Length(AAddresses) then
    begin
      Result[Used] := AAddresses[Same];
      Inc(Used);
      Inc(Same);
    end;
    while (Different < Length(AAddresses)) and (AAddresses[Different].Family = First) do
      Inc(Different);
    if Different < Length(AAddresses) then
    begin
      Result[Used] := AAddresses[Different];
      Inc(Used);
      Inc(Different);
    end;
  end;
end;

procedure NamesCame(ASlot: PLinkSlot; AOp: TNamesOp);
begin
  if (ASlot.State <> lsConnecting) or (ASlot.Addresses <> nil) then
    Exit;
  if AOp.Failure <> 0 then
  begin
    var Error := BackendError(AOp.Failure, 'look up ' + ASlot.HostName);
    Error.Kind := nfDns;
    Finish(ASlot, Error);
    Exit;
  end;
  ASlot.Addresses := Alternated(AOp.Addresses);
  TryNext(ASlot);
end;

procedure Start(ASlot: PLinkSlot; AOp: TStartOp);
begin
  ASlot.Top := AOp.Protocol;
  AOp.Protocol := nil;
  ASlot.Bottom := ASlot.Top;
  while (ASlot.Bottom <> nil) and (ASlot.Bottom.Below <> nil) do
    ASlot.Bottom := ASlot.Bottom.Below;
  var Options := ASlot.Group.Options;
  ASlot.State := lsConnecting;
  ASlot.Outgoing := AOp.Kind = okConnect;
  { until everything is ready: names, addresses, and what the protocols have to settle first }
  if AOp.ConnectMs > 0 then
    ASlot.LimitAt := TDeadlineWheel.Now + AOp.ConnectMs;

  if not ASlot.Outgoing then
  begin
    var Failure := LinkAttach(ASlot.Link, AOp.Socket, ASlot.Group.Pool.Queue, Options.NoDelay, Options.KeepAliveMs);
    if ASlot.Doomed then
      Finish(ASlot, TNetError.Make(nfCancelled, 'stopped'))
    else if Failure <> 0 then
      Finish(ASlot, BackendError(Failure, 'accept'))
    else
      Open(ASlot);
    Exit;
  end;

  if Options.EarlyBytes > 0 then
  begin
    ASlot.Link.EarlySize := Min(Options.EarlyBytes, ReadSize);
    GetMem(ASlot.Link.Early, ASlot.Link.EarlySize);
  end;
  ASlot.HostName := AOp.Host;
  ASlot.Addresses := AOp.Addresses;
  if ASlot.Doomed then
    Finish(ASlot, TNetError.Make(nfCancelled, 'stopped'))
  else if ASlot.Addresses <> nil then
    TryNext(ASlot)
  else
  begin
    UpdateDeadline(ASlot);
    TNetPool.Resolve(TNamesRequest.Create(ASlot, AOp.Host, AOp.Port));
  end;
end;

procedure Expired(ASlot: PLinkSlot);
var
  Output: TNetOutput;
begin
  ASlot.WheelDueAt := 0;
  var Time := TDeadlineWheel.Now;
  var LimitReached := (ASlot.LimitAt > 0) and (Time >= ASlot.LimitAt);
  case ASlot.State of
    lsConnecting:
      if LimitReached then
      begin
        if ASlot.Addresses = nil then
          NoteFailure(ASlot, TNetError.Make(nfTimeout, 'look up ' + ASlot.HostName + ': timed out'))
        else if ASlot.AttemptError.Ok then
          NoteFailure(ASlot, TNetError.Make(nfTimeout, ConnectText(ASlot) + ': timed out'));
        Finish(ASlot, ASlot.ConnectError);
      end
      else if (ASlot.AttemptAt > 0) and (Time >= ASlot.AttemptAt) then
      begin
        ASlot.AttemptAt := 0;
        ASlot.AttemptError := TNetError.Make(nfTimeout, ConnectText(ASlot) + ': timed out');
        NoteFailure(ASlot, ASlot.AttemptError);
        LinkClose(ASlot.Link);
        { otherwise the operation comes back first, as a connect that was cancelled }
        if LinkIdle(ASlot.Link) then
          TryNext(ASlot);
      end;
    lsDraining, lsFinishing:
      if LimitReached then
        Finish(ASlot, TNetError.Make(nfTimeout, 'close: timed out'));
    lsOpen:
      begin
        var IdleMs := ASlot.Group.Options.IdleMs;
        if LimitReached and ASlot.SendBroken then
          Finish(ASlot, ASlot.SendError)
        else if LimitReached then
        begin
          { the one everybody waits for can say best what did not happen }
          var Waited := ASlot.Bottom;
          while (Waited <> nil) and Waited.Begun and Waited.IsReady do
            Waited := Waited.Above;
          if (Waited <> nil) and Waited.Begun then
          begin
            Output.Reset;
            try
              Waited.Expired(Output);
              Apply(ASlot, Waited, Output);
            except
              Output.Discard;
              raise;
            end;
          end;
          Finish(ASlot, TNetError.Make(nfTimeout, 'the connection was not ready in time'));
        end
        else if (IdleMs > 0) and (Time >= ASlot.LastActive + IdleMs) then
          Finish(ASlot, TNetError.Make(nfTimeout, 'idle: timed out'))
        else
        begin
          { from the bottom again after each: the call may have changed the stack. One that was called has no limit
            now, or one after Time, so this ends }
          var Protocol := ASlot.Bottom;
          while Protocol <> nil do
            if (Protocol.DueAt > 0) and (Time >= Protocol.DueAt) then
            begin
              Protocol.DueAt := 0;
              Output.Reset;
              try
                Protocol.Expired(Output);
                Apply(ASlot, Protocol, Output);
              except
                Output.Discard;
                raise;
              end;
              if ASlot.State <> lsOpen then
                Break;
              Protocol := ASlot.Bottom;
            end
            else
              Protocol := Protocol.Above;
        end;
      end;
  end;
  UpdateDeadline(ASlot);
end;

procedure HandleEvent(ASlot: PLinkSlot; const AEvent: TBackendEvent);
begin
  { of a socket this slot had before }
  if LinkLate(ASlot.Link, AEvent) then
    Exit;

  case AEvent.Kind of
    bkReadable:
      begin
        LinkReadDone(ASlot.Link, AEvent);
        PumpRead(ASlot, True);
      end;
    bkWritten:
      begin
        var Count := LinkWriteDone(ASlot.Link, AEvent);
        if ASlot.State in [lsOpen, lsDraining] then
        begin
          if Count < 0 then
            BreakSending(ASlot)
          else if ASlot.FirstOut <> nil then
          begin
            Inc(ASlot.FirstOut.Offset, Count);
            FlushOut(ASlot);
            PumpRead(ASlot, False);
          end;
        end;
      end;
    bkConnected:
      ConnectEnded(ASlot, LinkConnectDone(ASlot.Link));
    bkPosted:
      if AEvent.Code = PostedRead then
      begin
        ASlot.ReadPosted := False;
        PumpRead(ASlot, True);
      end;
  end;
end;

{ an exception in the protocol lane is a fault of the library or a lack of memory: that connection ends }
procedure FailLink(ASlot: PLinkSlot; AFault: Exception);
begin
  try
    Finish(ASlot, TNetError.Make(nfProtocol, AFault.ClassName + ': ' + AFault.Message));
  except
  end;
end;

procedure Perform(ASlot: PLinkSlot; AItem: TLinkOp);
begin
  try
    try
      if AItem.Kind = okEvent then
        HandleEvent(ASlot, TEventOp(AItem).Event)
      { the one place where a handle is held against its slot: nothing can come between this and the use }
      else if AItem.Generation = ASlot.Generation then
        case AItem.Kind of
          okStart, okConnect:
            Start(ASlot, TStartOp(AItem));
          okNames:
            NamesCame(ASlot, TNamesOp(AItem));
          okSend:
            TakeSend(ASlot, TSendOp(AItem).Data, TSendOp(AItem).Code);
          okClose:
            { not begun yet: closed all the same, as nobody asks again }
            if ASlot.State = lsFree then
              ASlot.Doomed := True
            else
              BeginClose(ASlot);
          okFinishSending:
            if (ASlot.State = lsOpen) and ASlot.Announced then
            begin
              ASlot.FinishAsked := True;
              FinishWhenDrained(ASlot);
            end;
          okAbort:
            if ASlot.State = lsFree then
              ASlot.Doomed := True
            else
              Finish(ASlot, TAbortOp(AItem).Error);
          okAbortUnready:
            if ASlot.State = lsFree then
              ASlot.Doomed := True
            else if not ASlot.Announced then
              Finish(ASlot, TNetError.Make(nfCancelled, 'stopped'));
          okResumeRead:
            PumpRead(ASlot, False);
          okNoticesOver:
            ASlot.NoticesOver := True;
          okExpired:
            Expired(ASlot);
        end;
    except
      on E: Exception do
        FailLink(ASlot, E);
    end;
  finally
    AItem.Free;
  end;
end;

{ the notice lane: user code, only at the bottom of a pool thread's stack }

procedure Handle(ASlot: PLinkSlot; ANotice: TNetNotice);
begin
  var Group := ASlot.Group;
  var Link := TNetLink.Make(ASlot, ASlot.Generation);
  NoticeGroup := Group;
  try
    try
      case ANotice.Kind of
        nkConnected:
          if Assigned(Group.OnConnected) then
            Group.OnConnected(Link);
        nkReceived:
          if Assigned(Group.OnReceived) then
            Group.OnReceived(Link, ANotice.Data);
        nkProtocol:
          if Assigned(Group.OnNotice) then
            Group.OnNotice(Link, ANotice);
        nkWritable:
          if Assigned(Group.OnWritable) then
            Group.OnWritable(Link);
        nkConnectFailed:
          if ASlot.Outgoing then
          begin
            if Assigned(Group.OnConnectFailed) then
              Group.OnConnectFailed(Link, TEndNotice(ANotice).Error);
          end
          else if Assigned(Group.OnAcceptFailed) then
            Group.OnAcceptFailed(Link, TEndNotice(ANotice).Error);
        nkDisconnected:
          if Assigned(Group.OnDisconnected) then
            Group.OnDisconnected(Link, TEndNotice(ANotice).Error);
      end;
    finally
      NoticeGroup := nil;
    end;
  except
    on E: Exception do
      BringWork(ASlot, AbortOp(Link.Id,
        TNetError.Make(nfCancelled, 'handler raised ' + E.ClassName + ': ' + E.Message)), False);
  end;

  if ANotice.Kind = nkPeerFinished then
    Link.Close;
end;

procedure DrainNotices(ASlot: PLinkSlot);
begin
  var Generation := ASlot.Generation;
  var Over := False;
  var Rounds := 0;
  while True do
  begin
    var Item := TNetNotice(ASlot.Notices.Take);
    if Item = nil then
      Break;

    while Item <> nil do
    begin
      var Following := TNetNotice(Item.NextItem);
      if Following <> nil then
        NoticesFollowOf := ASlot;
      Handle(ASlot, Item);
      NoticesFollowOf := nil;
      Over := Over or (Item.Kind in [nkDisconnected, nkConnectFailed]);
      var Left := TInterlocked.Add(ASlot.NoticeBytes, -Item.Cost);
      Item.Free;
      Item := Following;

      if (ASlot.ReadPaused <> 0) and not Over and (Left <= ASlot.Group.Options.MaxNoticeBytes div 2)
        and (TInterlocked.Exchange(ASlot.ReadPaused, 0) = 1) then
        BringWork(ASlot, TLinkOp.Create(okResumeRead, Generation), False);
    end;

    { a connection that never runs dry must not keep this thread; the lane stays owned on its way }
    Inc(Rounds);
    if (Rounds >= LaneRounds) and not Over and ASlot.Group.Pool.Post(ASlot, PostedNotices) then
      Exit;
  end;

  { said only now that the lane is given up: nothing follows the last notice, and once this is said the slot may
    belong to another group }
  if Over then
    BringWork(ASlot, TLinkOp.Create(okNoticesOver, Generation), True);
end;

{ the last of the sends brought no bytes of its own }
procedure FlushHeld(ASlot: PLinkSlot);
begin
  if Over(ASlot) or (ASlot.FirstOut = nil) then
    Exit;
  try
    FlushOut(ASlot);
  except
    on E: Exception do
      FailLink(ASlot, E);
  end;
end;

{ the owner of the protocol lane empties it. AOnPoolFloor: the caller is a pool's thread with nothing of the user's
  below it, so notices may be handled right here }
procedure DrainWork(ASlot: PLinkSlot; AOnPoolFloor: Boolean);
begin
  var OwedTo: TNetPool := nil;
  var HasHeld := False;
  var Rounds := 0;
  while True do
  begin
    { a slot that owes a notice cannot be given back, so its group is there until the notice is handled }
    if ASlot.Buried <> nil then
      FreeBuried(ASlot);
    if ASlot.OwesNotices then
    begin
      ASlot.OwesNotices := False;
      OwedTo := ASlot.Group.Pool;
    end;

    { others keep bringing work: hand the lane over instead of working for them without end }
    if ((Rounds >= LaneRounds)
      or (ASlot.FlushOnPool and ASlot.FlushAsked and (ASlot.FirstOut = nil) and not AOnPoolFloor))
      and not (ASlot.State in [lsFree, lsEnded]) and ASlot.Group.Pool.Post(ASlot, PostedWork) then
      Break;

    if ASlot.ReadAgain then
    begin
      ASlot.ReadAgain := False;
      try
        PumpRead(ASlot, False);
      except
        on E: Exception do
          FailLink(ASlot, E);
      end;
      { it may owe notices }
      Continue;
    end;
    if ASlot.FlushAsked and (ASlot.FirstOut = nil) and TellFlushed(ASlot) then
    begin
      Inc(Rounds, FlushWeight);
      { those who wait come between two turns. With nobody waiting, round again: taking from the empty lane would give
        it up, with notices owed or another turn due }
      if not ASlot.Work.HasItems then
        Continue;
    end;

    if ASlot.State = lsEnded then
      TryRecycle(ASlot);
    var Item := TLinkOp(ASlot.Work.Take);
    if Item = nil then
      Break;
    while Item <> nil do
    begin
      var Following := TLinkOp(Item.NextItem);
      { the bytes of sends that lie here together leave together. Nothing but protocol code runs between them, so none
        waits for anything that takes time }
      ASlot.Holding := (Following <> nil) and (Following.Kind = okSend) and (Item.Kind = okSend);
      Perform(ASlot, Item);
      if ASlot.Holding then
      begin
        ASlot.Holding := False;
        HasHeld := True;
      end
      else if HasHeld then
      begin
        HasHeld := False;
        FlushHeld(ASlot);
      end;
      Item := Following;
    end;
    Inc(Rounds);
  end;

  if OwedTo = nil then
    Exit;
  if AOnPoolFloor and (TNetPool.Current = OwedTo) then
    DrainNotices(ASlot)
  else if not OwedTo.Post(ASlot, PostedNotices) then
    { the system is out of memory; better on the wrong thread than never }
    DrainNotices(ASlot);
end;

procedure SlotEvent(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  var Slot := PLinkSlot(AOwner);
  if AEvent.Kind = bkDeadline then
  begin
    BringWork(Slot, TLinkOp.Create(okExpired, AEvent.Tag), False);
    Exit;
  end;
  if (AEvent.Kind = bkPosted) and (AEvent.Code = PostedNotices) then
  begin
    DrainNotices(Slot);
    Exit;
  end;
  if (AEvent.Kind = bkPosted) and (AEvent.Code = PostedWork) then
  begin
    DrainWork(Slot, True);
    Exit;
  end;

  if Slot.Work.TryEnter then
  begin
    try
      HandleEvent(Slot, AEvent);
    except
      on E: Exception do
        FailLink(Slot, E);
    end;
    DrainWork(Slot, True);
  end
  else
  begin
    var Item := TEventOp.Create(okEvent, 0);
    Item.Event := AEvent;
    BringWork(Slot, Item, True);
  end;
end;

{ TNetLink }

class function TNetLink.Make(ASlot: Pointer; AGeneration: Int64): TNetLink;
begin
  Result.FSlot := ASlot;
  Result.FGeneration := AGeneration;
end;

function TNetLink.Send(const AData: TBytes; ACode: Integer): TSendResult;
begin
  var Slot := PLinkSlot(FSlot);
  if Slot = nil then
    Exit(srClosed);

  Result := ReserveSend(Slot, FGeneration, Length(AData), False);
  if (Result = srQueued) and ((Length(AData) > 0) or (ACode <> 0)) then
    BringSend(AData, ACode);
end;

function TNetLink.SendOverLimit(const AData: TBytes; ACode: Integer): Boolean;
begin
  Result := (FSlot <> nil) and (ReserveSend(PLinkSlot(FSlot), FGeneration, Length(AData), True) = srQueued);
  if Result then
    BringSend(AData, ACode);
end;

{ after the reservation }
procedure TNetLink.BringSend(const AData: TBytes; ACode: Integer);
begin
  var Slot := PLinkSlot(FSlot);
  { more notices of this connection follow, and each may be answered as this one: another thread sends what is there
    when it comes to it, while this one goes on. Only with a thread that waits for work, for what the next handler does
    may take long, and this message must not wait for it }
  if (NoticesFollowOf = Slot) and Slot.Group.Pool.HasIdleThread then
  begin
    var Item := TSendOp.Create(okSend, FGeneration);
    Item.Data := AData;
    Item.Code := ACode;
    if Slot.Work.Push(Item) and not Slot.Group.Pool.Post(Slot, PostedWork) then
      DrainWork(Slot, False);
  end
  else if Slot.Work.TryEnter then
  begin
    { the usual case: nobody else is at it, and the bytes go to the system without an item being made }
    if Slot.Generation = FGeneration then
      try
        TakeSend(Slot, AData, ACode);
      except
        on E: Exception do
          FailLink(Slot, E);
      end;
    DrainWork(Slot, False);
  end
  else
  begin
    var Item := TSendOp.Create(okSend, FGeneration);
    Item.Data := AData;
    Item.Code := ACode;
    BringWork(Slot, Item, False);
  end;
end;

function TNetLink.FinishSending: Boolean;
begin
  var Slot := PLinkSlot(FSlot);
  Result := (Slot <> nil) and ShutSends(Slot, FGeneration);
  if Result then
    BringWork(Slot, TLinkOp.Create(okFinishSending, FGeneration), False);
end;

function TNetLink.Close: Boolean;
begin
  var Slot := PLinkSlot(FSlot);
  { shut already is no reason to stop here: that may have been FinishSending }
  Result := (Slot <> nil) and (ShutSends(Slot, FGeneration) or (Slot.Generation = FGeneration));
  if Result then
    AskOnce(Slot, Slot.CloseAskedOf, okClose, FGeneration, TNetError.None);
end;

function TNetLink.Abort: Boolean;
begin
  var Slot := PLinkSlot(FSlot);
  Result := (Slot <> nil) and (Slot.Generation = FGeneration);
  if Result then
    AskOnce(Slot, Slot.AbortAskedOf, okAbort, FGeneration, TNetError.None);
end;

procedure TNetLink.AbortUnready;
begin
  var Slot := PLinkSlot(FSlot);
  AskOnce(Slot, Slot.UnreadyAskedOf, okAbortUnready, FGeneration, TNetError.None);
end;

function TNetLink.IsOpen: Boolean;
begin
  Result := False;
  if FSlot <> nil then
  begin
    var Seen := PLinkSlot(FSlot).SendState;
    Result := SameGeneration(Seen, FGeneration) and (Seen and ShutBit = 0);
  end;
end;

function TNetLink.PendingBytes: Integer;
begin
  Result := 0;
  if FSlot <> nil then
  begin
    var Seen := PLinkSlot(FSlot).SendState;
    if SameGeneration(Seen, FGeneration) then
      Result := Integer(Seen and PendingMask);
  end;
end;

function TNetLink.Peer: TNetAddress;
begin
  { written once in a generation, and PeerKnown after it; if the generation is still the same after the copy, the copy
    is of this connection }
  if (FSlot <> nil) and PLinkSlot(FSlot).PeerKnown then
  begin
    Result := PLinkSlot(FSlot).PeerAddress;
    if PLinkSlot(FSlot).Generation = FGeneration then
      Exit;
  end;
  Result := TNetAddress.Any(nfaNone, 0);
end;

{ TLinkOptions }

class function TLinkOptions.Default: TLinkOptions;
begin
  Result.IdleMs := 0;
  Result.ConnectMs := 15000;
  Result.CloseMs := 5000;
  Result.MaxPendingSend := 16 * 1024 * 1024;
  Result.MaxNoticeBytes := 1024 * 1024;
  Result.MaxLinks := 10000;
  Result.KeepAliveMs := 30000;
  Result.NoDelay := True;
  Result.EarlyBytes := 0;
end;

{ TLinkGroup }

constructor TLinkGroup.Create(APool: TNetPool);
begin
  inherited Create;
  FPool := APool;
  FIdle := TEvent.Create(nil, True, True, '');
  Options := TLinkOptions.Default;
  FClosingTarget.Target.OnEvent := ClosingPosted;
  FClosingTarget.Group := Self;
  Registry.Enter;
  FNextGroup := FirstGroup;
  if FirstGroup <> nil then
    FirstGroup.FPreviousGroup := Self;
  FirstGroup := Self;
  { BeginClosing has gone through the list, or finds this one }
  FStopping := TNetThread.IsClosing;
  Registry.Leave;
end;

{ Nothing new from here on, and an end for what there is: on the threads of each group's pool, where its events run
  anyway. A handler that does not return cannot hold up more than its own }
class function TLinkGroup.BeginClosing: Boolean;
var
  Waiting: TArray<TLinkGroup>;
begin
  Waiting := nil;
  Result := False;
  Registry.Enter;
  try
    var Group := FirstGroup;
    while Group <> nil do
    begin
      Group.FStopping := True;
      if Group.FCount + Group.FHolds > 0 then
      begin
        { it cannot be freed before it is told }
        Inc(Group.FHolds);
        { what runs on this very thread does not return any more }
        Group.FAwaited := (Group <> NoticeGroup) and (Group <> CallingGroup);
        if Group.FAwaited then
          Inc(AwaitedGroups);
        Result := Result or Group.FAwaited;
        Waiting := Waiting + [Group];
      end;
      Group := Group.FNextGroup;
    end;
  finally
    Registry.Leave;
  end;
  for var Group in Waiting do
    if not Group.FPool.Post(@Group.FClosingTarget, 1) then
      Group.Release;
end;

class procedure TLinkGroup.ClosingPosted(AOwner: Pointer; const AEvent: TBackendEvent);
type
  PClosingTarget = ^TClosingTarget;
begin
  var Group := PClosingTarget(AOwner)^.Group;
  try
    if Assigned(Group.OnProgramEnd) then
      Group.OnProgramEnd();
    Group.Abort(TNetError.Make(nfCancelled, 'the program is ending'));
  finally
    Group.Release;
  end;
end;

procedure TLinkGroup.BeforeDestruction;
begin
  { before anything is taken apart, so that the object stays usable }
  if InOwnNotice then
    raise ENetError.Create('cannot be freed inside one of its own notices; call Stop there');
  inherited;
end;

destructor TLinkGroup.Destroy;
begin
  if FIdle <> nil then
  begin
    Stop;
    FLeftBehind := not WaitIdle;
    if not FLeftBehind then
    begin
      Registry.Enter;
      if FPreviousGroup <> nil then
        FPreviousGroup.FNextGroup := FNextGroup
      else
        FirstGroup := FNextGroup;
      if FNextGroup <> nil then
        FNextGroup.FPreviousGroup := FPreviousGroup;
      Registry.Leave;
      FIdle.Free;
    end;
  end;
  inherited;
end;

procedure TLinkGroup.FreeInstance;
begin
  if not FLeftBehind then
    inherited;
end;

function TLinkGroup.InOwnNotice: Boolean;
begin
  Result := NoticeGroup = Self;
end;

{ under Registry. The event is set inside the lock, and whoever waits passes through the lock afterwards: then the
  setter is done with this object }
procedure TLinkGroup.ShowIdle;
begin
  if (FCount = 0) and (FHolds = 0) then
  begin
    FIdle.SetEvent;
    if FAwaited then
    begin
      FAwaited := False;
      Dec(AwaitedGroups);
      if AwaitedGroups = 0 then
        TNetThread.ClosingDone;
    end;
  end
  else if FCount + FHolds = 1 then
    FIdle.ResetEvent;
end;

{ under Registry: whom to tell now, once. Then this object stays until TellIdle has told }
function TLinkGroup.TakeWhenIdle: Pointer;
begin
  Result := nil;
  if (FCount = 0) and (FHolds = 0) then
  begin
    Result := FWhenIdle;
    FWhenIdle := nil;
  end;
end;

{ outside of it }
procedure TLinkGroup.TellIdle(ATarget: Pointer);
var
  Event: TBackendEvent;
begin
  if FPool.Post(ATarget, 1) then
    Exit;
  { the system is out of memory; better on this thread than never }
  Event := Default(TBackendEvent);
  Event.Kind := bkPosted;
  Event.Code := 1;
  Event.Owner := ATarget;
  PPoolTarget(ATarget)^.OnEvent(ATarget, Event);
end;

function TLinkGroup.Acquire(out AError: TNetError): Pointer;
begin
  Result := nil;
  AError := TNetError.None;
  Registry.Enter;
  try
    if FStopping then
    begin
      AError := TNetError.Make(nfCancelled, 'stopped');
      Exit;
    end;
    if (Options.MaxLinks > 0) and (FCount >= Options.MaxLinks) then
    begin
      Inc(FRefused);
      AError := TNetError.Make(nfBusy, 'too many connections');
      Exit;
    end;

    if FreeSlots = nil then
    begin
      { never freed: a handle may be looked at as long as the process lives }
      var Block := PLinkSlot(AllocMem(SizeOf(TLinkSlot) * SlotsPerBlock));
      for var I := 0 to SlotsPerBlock - 1 do
      begin
        var Fresh := Block + I;
        Fresh.Target.OnEvent := SlotEvent;
        Fresh.Generation := TInterlocked.Increment(LastGeneration);
        Fresh.SendState := ShiftedGeneration(Fresh.Generation) or ShutBit;
        Fresh.Deadline.Owner := Fresh;
        LinkInit(Fresh.Link, Fresh);
        Fresh.NextSlot := FreeSlots;
        FreeSlots := Fresh;
      end;
      Inc(SlotCount, SlotsPerBlock);
    end;

    var Slot := FreeSlots;
    FreeSlots := Slot.NextSlot;
    Slot.Group := Self;
    Slot.PreviousSlot := nil;
    Slot.NextSlot := PLinkSlot(FFirst);
    if FFirst <> nil then
      PLinkSlot(FFirst).PreviousSlot := Slot;
    FFirst := Slot;
    Slot.SendLimit := Options.MaxPendingSend;
    if Slot.SendLimit <= 0 then
      Slot.SendLimit := MaxInt;
    TInterlocked.Exchange(Slot.SendState, ShiftedGeneration(Slot.Generation));
    Inc(FCount);
    ShowIdle;
    Result := Slot;
  finally
    Registry.Leave;
  end;
end;

{ False: something came into its lane meanwhile, and that has to be done first }
function TLinkGroup.Recycle(ASlot: Pointer): Boolean;
begin
  var Slot := PLinkSlot(ASlot);
  var Waiting: Pointer := nil;
  Registry.Enter;
  try
    Result := not Slot.Work.HasItems;
    if not Result then
      Exit;
    { from here on every handle of the old connection is out of date. In one step with leaving the list: a Stop that
      found the slot with its new generation would cut the connection that gets it next }
    var Fresh := TInterlocked.Increment(LastGeneration);
    Slot.Generation := Fresh;
    TInterlocked.Exchange(Slot.SendState, ShiftedGeneration(Fresh) or ShutBit);

    if Slot.PreviousSlot = nil then
      FFirst := Slot.NextSlot
    else
      Slot.PreviousSlot.NextSlot := Slot.NextSlot;
    if Slot.NextSlot <> nil then
      Slot.NextSlot.PreviousSlot := Slot.PreviousSlot;

    Slot.Group := nil;
    Slot.PreviousSlot := nil;
    Slot.NextSlot := FreeSlots;
    FreeSlots := Slot;
    Dec(FCount);
    ShowIdle;
    Waiting := TakeWhenIdle;
  finally
    Registry.Leave;
  end;
  if Waiting <> nil then
    TellIdle(Waiting);
end;

function TLinkGroup.EnterCall: TLinkGroup;
begin
  Result := CallingGroup;
  CallingGroup := Self;
end;

class procedure TLinkGroup.LeaveCall(AOuter: TLinkGroup);
begin
  CallingGroup := AOuter;
end;

procedure TLinkGroup.Hold;
begin
  Registry.Enter;
  Inc(FHolds);
  ShowIdle;
  Registry.Leave;
end;

procedure TLinkGroup.Release;
begin
  Registry.Enter;
  Dec(FHolds);
  ShowIdle;
  var Waiting := TakeWhenIdle;
  Registry.Leave;
  if Waiting <> nil then
    TellIdle(Waiting);
end;

{ made before a slot is taken: if this raises, nothing is left half done }
function TLinkGroup.NewProtocol: TNetProtocol;
begin
  Result := nil;
  if Assigned(OnProtocol) then
    Result := OnProtocol();
end;

{ without addresses AHost is a name or a numeric address; AProtocol is taken over }
function TLinkGroup.StartOut(const AHost: string; const AAddresses: TArray<TNetAddress>; APort: Word;
  AProtocol: TNetProtocol; AConnectMs: Integer; const ABegun: TLinkEvent; out AError: TNetError): TNetLink;
var
  Address: TNetAddress;
begin
  Result := TNetLink.Make(nil, 0);
  var Slot: PLinkSlot := nil;
  if AHost = '' then
    { the system takes an empty name for this machine }
    AError := TNetError.Make(nfDns, 'no host name')
  else
    Slot := PLinkSlot(Acquire(AError));
  if Slot = nil then
  begin
    FreeStack(AProtocol);
    Exit;
  end;

  Result := TNetLink.Make(Slot, Slot.Generation);
  var Item := TStartOp.Create(okConnect, Slot.Generation);
  Item.Host := AHost;
  Item.Port := APort;
  Item.Addresses := AAddresses;
  if (AAddresses = nil) and TNetAddress.TryParse(AHost, APort, Address) then
    Item.Addresses := [Address];
  Item.Protocol := AProtocol;
  Item.ConnectMs := if AConnectMs >= 0 then AConnectMs else Options.ConnectMs;
  if Assigned(ABegun) then
    try
      ABegun(Result);
    except
      { the slot is taken: only a start that ends at once gives it back }
      Result.Abort;
      BringWork(Slot, Item, False);
      raise;
    end;
  BringWork(Slot, Item, False);
end;

function TLinkGroup.Connect(const AAddress: TNetAddress; out AError: TNetError): TNetLink;
begin
  Result := StartOut(AAddress.HostText, [AAddress], AAddress.Port, NewProtocol, -1, nil, AError);
end;

function TLinkGroup.Connect(const AHost: string; APort: Word; out AError: TNetError): TNetLink;
begin
  Result := StartOut(AHost, nil, APort, NewProtocol, -1, nil, AError);
end;

function TLinkGroup.Connect(const AHost: string; APort: Word; AStack: TNetProtocol; AConnectMs: Integer;
  const ABegun: TLinkEvent; out AError: TNetError): TNetLink;
begin
  Result := StartOut(AHost, nil, APort, AStack, AConnectMs, ABegun, AError);
end;

function TLinkGroup.TakeSocket(ASocket: TBackendSocket; AOnPoolFloor: Boolean): TNetError;
begin
  var Slot: PLinkSlot := nil;
  var Protocol: TNetProtocol := nil;
  try
    Protocol := NewProtocol;
    Slot := PLinkSlot(Acquire(Result));
  finally
    { refused, or the factory raised }
    if Slot = nil then
    begin
      FreeStack(Protocol);
      SocketClose(ASocket);
    end;
  end;
  if Slot = nil then
    Exit;

  var Item := TStartOp.Create(okStart, Slot.Generation);
  Item.Socket := ASocket;
  Item.ConnectMs := Options.ConnectMs;
  Item.Protocol := Protocol;
  BringWork(Slot, Item, AOnPoolFloor);
end;

function TLinkGroup.Adopt(ASocket: TBackendSocket): TNetError;
var
  Address: TNetAddress;
begin
  var Failure := SocketPeer(ASocket, Address);
  if Failure = 0 then
    Exit(TakeSocket(ASocket, False));
  SocketClose(ASocket);
  Result := BackendError(Failure, 'adopt');
end;

procedure TLinkGroup.Accept(ASocket: TBackendSocket);
var
  Address: TNetAddress;
begin
  if Assigned(OnAdmit) then
  begin
    var Admitted := False;
    if SocketPeer(ASocket, Address) = 0 then
    begin
      NoticeGroup := Self;
      try
        Admitted := OnAdmit(Address);
      except
        { a check that fails lets nobody in }
      end;
      NoticeGroup := nil;
    end;
    if not Admitted then
    begin
      SocketClose(ASocket);
      Exit;
    end;
  end;
  TakeSocket(ASocket, True);
end;

function TLinkGroup.CurrentLinks: TArray<TNetLink>;
begin
  Registry.Enter;
  try
    SetLength(Result, FCount);
    var Slot := PLinkSlot(FFirst);
    for var I := 0 to High(Result) do
    begin
      Result[I] := TNetLink.Make(Slot, Slot.Generation);
      Slot := Slot.NextSlot;
    end;
  finally
    Registry.Leave;
  end;
end;

procedure TLinkGroup.Stop;
begin
  { without the lock: those who call this over and over must not keep it from the links that give their slots back }
  if FAllTold then
    Exit;
  Registry.Enter;
  FStopping := True;
  Registry.Leave;
  Abort(TNetError.None);
end;

procedure TLinkGroup.Abort(const AReason: TNetError);
var
  Owned: TArray<PLinkSlot>;
begin
  Owned := nil;
  var OwnedCount := 0;
  try
    { Under the lock all of them: a slot is not given back while its lane holds something (Recycle). So whoever waits
      for the end after this finds none of these items left }
    Registry.Enter;
    try
      SetLength(Owned, FCount);
      var Slot := PLinkSlot(FFirst);
      while Slot <> nil do
      begin
        if Slot.AbortAskedOf <> Slot.Generation then
        begin
          var Item := AbortOp(Slot.Generation, AReason);
          TInterlocked.Exchange(Slot.AbortAskedOf, Slot.Generation);
          if Slot.Work.Push(Item) then
          begin
            Owned[OwnedCount] := Slot;
            Inc(OwnedCount);
          end;
        end;
        Slot := Slot.NextSlot;
      end;
      { nothing is added any more }
      FAllTold := FStopping;
    finally
      Registry.Leave;
    end;
  finally
    { an owner has to empty his lanes, whatever happened }
    for var I := 0 to OwnedCount - 1 do
      DrainWork(Owned[I], False);
  end;
end;

procedure TLinkGroup.StopThen(ATarget: Pointer);
begin
  { the hold keeps the news back until everything here is done }
  Hold;
  Registry.Enter;
  FWhenIdle := ATarget;
  Registry.Leave;
  Stop;
  Release;
end;

procedure TLinkGroup.AbortUnready;
begin
  for var Link in CurrentLinks do
    Link.AbortUnready;
end;

function TLinkGroup.Resume: Boolean;
begin
  Registry.Enter;
  Result := (FCount = 0) and (FHolds = 0) and not TNetThread.IsClosing;
  if Result then
  begin
    FStopping := False;
    FAllTold := False;
  end;
  Registry.Leave;
end;

function TLinkGroup.WaitIdle: Boolean;
begin
  if InOwnNotice then
    raise ENetError.Create('cannot wait for the end of the notices inside one of them');

  { this may be a thread of the pool whose events it waits for }
  TNetPool.BeginBlocking;
  try
    while True do
    begin
      var CanChange := TNetThread.WaitOnOrStopped(FIdle);
      Registry.Enter;
      Result := (FCount = 0) and (FHolds = 0);
      Registry.Leave;
      if Result or not CanChange then
        Exit;
    end;
  finally
    TNetPool.EndBlocking;
  end;
end;

initialization
  Registry := TCriticalSection.Create;
  TNetThread.Watch(Registry);
  { a package can be initialized again }
  FirstGroup := nil;
  AwaitedGroups := 0;
  TNetThread.WhenClosing(TLinkGroup.BeginClosing);

{ Registry stays: slots, and threads that look at them, may outlive this unit's finalization }

end.
