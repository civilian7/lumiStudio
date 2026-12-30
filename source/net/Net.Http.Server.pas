unit Net.Http.Server;

{ The HTTP/1.1 server: the protocol of a connection, and the object that owns listener, router and settings.

  The protocol reads requests with Net.Http.Wire and keeps the queue of those that are owed a reply. It runs no user
  code: requests go to the notice lane, and what comes back is an empty send whose code says which request it is about
  (WakeCode); the bytes are in the context by then. So replies leave in the order of the requests, whoever makes them
  and whenever.

  Only the first of the queue writes, at most one portion at a time; the next goes when the link says that the last
  has left (Flushed). That gives the back-pressure for bodies of any size, the time limit of a reader that does not
  read, and the moment at which a reply is over.

  A body that goes to a file is cut into pieces here, and the notice lane writes them: a piece on its way counts like
  any other notice, so a slow disk stops the reading, and the protocol never waits for it.

  One limit runs at a time, chosen by what the connection is waiting for (Phase); while a handler works none does. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Text,
  Net.Url,
  Net.Threads,
  Net.Deadlines,
  Net.Protocol,
  Net.Links,
  Net.Listener,
  {$I Net.Backend.inc},
  Net.Http.Headers,
  Net.Http.Wire,
  Net.Http.Exchange,
  Net.Http.BodyFiles,
  Net.Http.Router,
  Net.Http.Files;
{$ENDREGION}

type
  THttpNoticeKind = (hnOpened, hnJudge, hnRefused, hnRequest, hnPiece, hnDone, hnCut, hnEventsOver, hnSwitched,
    hnStore);

  { it holds its context (or, for hnOpened, the connection) until it has been handled }
  THttpNotice = class(TNetNotice)
  strict private
    FWhat: THttpNoticeKind;
    FContext: THttpContext;
    FConnection: THttpConnection;
  public
    constructor Create(AWhat: THttpNoticeKind; AContext: THttpContext; AConnection: THttpConnection = nil);
    destructor Destroy; override;
    property What: THttpNoticeKind read FWhat;
    property Context: THttpContext read FContext;
    property Connection: THttpConnection read FConnection;
  end;

  THttpServerProtocol = class(TNetProtocol)
  strict private
    type
      TPhase = (tpNone, tpIdle, tpHead, tpBody, tpDiscard, tpSend);
    const
      { a waiting reader's input, and what a peer may send after the last request that is read }
      MaxStash = 4 * 1024 * 1024;
      FeedBytes = 32 * 1024;
      PortionBytes = 64 * 1024;
      { a larger array goes out as it is, in one piece, up to here }
      WholeBytes = 128 * 1024;
      { bytes of heads and small bodies put together in one write }
      GatherBytes = 64 * 1024;
    var
      FConnection: THttpConnection;
      FOptions: PHttpServerOptions;
      { the server's: somebody wants to see heads before the bodies }
      FJudges: PBoolean;
      FRouter: THttpRouter;
      FReader: TWireReader;
      { owed a reply, in order }
      FFirst: THttpContext;
      FLast: THttpContext;
      { the first that was not handed on because too many are open }
      FNext: THttpContext;
      FAdmitted: Integer;
      FHeldBodies: Int64;
      FNumber: Integer;
      { its body is being received }
      FReading: THttpContext;
      FCollector: TBodyCollector;
      { arrived while the reader waits }
      FStash: TBytes;
      FStashUsed: Integer;
      FStashEnd: Integer;
      { how many at the front are written and wait for the last byte to leave }
      FWritten: Integer;
      FWriting: Boolean;
      { nothing after the last of the queue is read }
      FNoMore: Boolean;
      FDiscarded: Integer;
      { a body was refused, and its rest is thrown away whatever its size: by the reader (FDiscarding, the connection
        goes on after it), or after our end by the links (FRefused) }
      FDiscarding: Boolean;
      FRefused: Boolean;
      { when discarding ends at the latest; 0 until the refusal has left }
      FDiscardUntil: Int64;
      { when the body that is being read has to be there; 0: no limit, or its clock has not begun }
      FBodyUntil: Int64;
      { the limit that runs is that one, not the one of silence }
      FTotalRuns: Boolean;
      { a stop has come while a refused body was thrown away, and nobody else will close }
      FCloseWaits: Boolean;
      { the input can no longer be told apart }
      FBroken: Boolean;
      FPeerEnded: Boolean;
      FEndPassed: Boolean;
      { waiting events that are not written yet }
      FHeld: Integer;
      FPhase: TPhase;
      { something moved: the limit starts anew even if the phase is the same }
      FMoved: Boolean;
    function CanRead: Boolean;
    function IsWaiting: Boolean;
    procedure Append(AContext: THttpContext);
    function FindOwed(ANumber: Integer): THttpContext;
    procedure TakeEvents(var AOutput: TNetOutput);
    procedure NewRequest(const AHead: TWireHead);
    procedure RefuseLast(AContext: THttpContext; AStatus: Integer; const AText: string; var AOutput: TNetOutput;
      AMayGoOn: Boolean = True);
    procedure SkipRest(var AOutput: TNetOutput);
    procedure StopReading;
    function AdmitNext(var AOutput: TNetOutput): Boolean;
    procedure StartBody(AContext: THttpContext; var AOutput: TNetOutput);
    procedure EmitPiece(AContext: THttpContext; const APiece: TBytes; var AOutput: TNetOutput);
    procedure BodyEnded(var AOutput: TNetOutput);
    procedure Stash(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
    procedure GoOn(var AOutput: TNetOutput);
    procedure WriteFront(var AOutput: TNetOutput);
    function WritePortions(AContext: THttpContext; ARoom: Integer; var AOutput: TNetOutput): Integer;
    function WriteEvents(AContext: THttpContext; var AOutput: TNetOutput): Integer;
    procedure SwitchOver(AContext: THttpContext; var AOutput: TNetOutput);
    procedure PopFirst(var AOutput: TNetOutput);
    procedure FinishWritten(var AOutput: TNetOutput);
    procedure Settle(var AOutput: TNetOutput);
    procedure SetPhase(var AOutput: TNetOutput);
    procedure TellEnd(AContext: THttpContext; AWhat: THttpNoticeKind; var AOutput: TNetOutput);
  public
    /// <summary>ARouter and AJudges belong to the server and outlive the connections.</summary>
    constructor Create(ARules: THttpRules; ARouter: THttpRouter; AJudges: PBoolean);
    destructor Destroy; override;
    procedure Started(var AOutput: TNetOutput); override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
    function Held: Integer; override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
    procedure Flushed(var AOutput: TNetOutput); override;
    procedure Closing(var AOutput: TNetOutput); override;
    procedure Expired(var AOutput: TNetOutput); override;
    procedure Closed(const AError: TNetError); override;
  end;

  /// <summary>Check made before the body is received. If left unchanged, it passes.</summary>
  THttpJudgement = record
    /// <summary>Body limit of this request. The initial value is the route's (even if OnRequest is set), otherwise the
    /// server's. It may be lowered or raised. 0 is no limit. A body with no stated length (chunked) gets 413 the moment
    /// it exceeds it.</summary>
    MaxBodyBytes: Int64;
    /// <summary>Total time to receive the whole body of this request. The initial value is the server's, 0 is none.</summary>
    BodyTotalMs: Integer;
    /// <summary>0 means it passes.</summary>
    RefusedStatus: Integer;
    RefusedText: string;
    ToFile: Boolean;
    Folder: string;
    /// <summary>Rejects without receiving the body. Status 400 through 599. Answers and closes the connection. Write headers
/// to Context.Reply.</summary>
    procedure Refuse(AStatus: Integer; const AText: string = '');
    /// <summary>Writes the body to a file as it arrives instead of collecting it in memory. The handler looks at
    /// Request.BodyFile. AFolder must exist (500 if not); if empty, UploadFolder, and if that is empty too, under the
    /// temp folder. 507 if the disk is full. Forms are received as forms: large parts of multipart go to this folder,
    /// and a URL-encoded form is a form only up to UploadMemoryBytes; if larger or it has not a single value, it is a
    /// file (BodyKind becomes hbBytes).</summary>
    procedure BodyToFile(const AFolder: string = '');
  end;

  THttpJudgeEvent = reference to procedure(AContext: THttpContext; var AJudgement: THttpJudgement);
  THttpRefusedEvent = reference to procedure(AContext: THttpContext; const ARefusal: THttpRefusal);
  THttpFaultEvent = reference to procedure(AContext: THttpContext; AFault: Exception);
  THttpPeerEvent = reference to procedure(AConnectionId: Int64; const APeer: TNetAddress);
  THttpPeerEndEvent = reference to procedure(AConnectionId: Int64; const APeer: TNetAddress; const AError: TNetError);

  /// <summary>HTTP/1.1 server. The creator frees it. Free returns after running handlers finish and cannot be called
  /// inside its own handler (use Stop there). Set events and Options before starting. Handlers run one at a time per
  /// connection, and those of several connections concurrently.</summary>
  THttpServer = class
  strict private
    FListener: TTcpListener;
    FRouter: THttpRouter;
    FLock: TCriticalSection;
    FConnections: TDictionary<Int64, THttpConnection>;
    FRules: THttpRules;
    FJudges: Boolean;
    FStopping: Boolean;
    FOnJudge: THttpJudgeEvent;
    FOnRequest: THttpHandler;
    FOnRequestEnd: THttpDoneEvent;
    procedure MakeRules;
    function NewProtocol: TNetProtocol;
    function ConnectionOf(AId: Int64): THttpConnection;
    function CurrentConnections: TArray<THttpConnection>;
    procedure Noticed(ALink: TNetLink; ANotice: TNetNotice);
    procedure BytesCame(ALink: TNetLink; const AData: TBytes);
    procedure RoomAgain(ALink: TNetLink);
    procedure Opened(ALink: TNetLink; AConnection: THttpConnection);
    procedure LinkEnded(ALink: TNetLink; const AError: TNetError);
    procedure Judge(AContext: THttpContext);
    function OpenStore(AContext: THttpContext): Boolean;
    procedure Store(AContext: THttpContext; const APiece: TBytes);
    procedure StoreFailed(AContext: THttpContext; AFault: Exception);
    procedure Tell(AContext: THttpContext; AFault: Exception);
    procedure Refused(AContext: THttpContext);
    procedure Serve(AContext: THttpContext);
    procedure RequestEnded(AContext: THttpContext; ASent: Boolean);
    procedure Fault(AContext: THttpContext; AFault: Exception);
    function GetPort: Word;
    function GetListening: Boolean;
    function GetConnectionCount: Integer;
    function GetRefusedCount: Integer;
    function GetAddresses: TListenAddresses;
    function GetFailures: TArray<TNetError>;
  public
    /// <summary>Limits and time limits. Read by Start or the first Adopt.</summary>
    Options: THttpServerOptions;
    /// <summary>Creates the protocol to lay under HTTP for each accepted connection. Without it the connection is plain. For
    /// https, keep a TTlsAcceptor of Net.Tls.Link longer than the server and attach its NewProtocol. Change
    /// certificates while running with its Replace.</summary>
    OnLowerProtocol: TProtocolFactory;
    /// <summary>The head of a request with a body has arrived. Once per request, before 100 Continue. Requests without a
    ///   body (including Content-Length: 0) do not come. Requests whose length exceeds the limit come too: unless you
    ///   raise the limit here, they get 413. Raising an exception rejects.</summary>
    property OnJudge: THttpJudgeEvent read FOnJudge write FOnJudge;
    /// <summary>If set, this handler receives every complete request instead of the router. Still, if Router has a matching
    /// route, the body limit is that route's: the route limit is honored even if you call Router.Handle here.</summary>
    property OnRequest: THttpHandler read FOnRequest write FOnRequest;
    /// <summary>Exactly once per request: when the answer has gone out completely, or ended without going out. Rejected
    /// requests and requests cut off while being received come too. An event stream comes when it is opened.</summary>
    property OnRequestEnd: THttpDoneEvent read FOnRequestEnd write FOnRequestEnd;
  public
    /// <summary>A request that could not be parsed or was rejected. Called before the answer goes out, so headers can be
/// added.</summary>
    OnRefused: THttpRefusedEvent;
    /// <summary>A handler or hook raised an exception without a status. The peer only gets a 500, so log it here.</summary>
    OnFault: THttpFaultEvent;
    /// <summary>Creates the stream for a body received as a file instead. Used in tests to imitate a slow or full disk.
/// Without it, NewBodyStream.</summary>
    OnBodyStream: TBodyStreamMaker;
    OnConnectionOpened: THttpPeerEvent;
    /// <summary>After the end of every request has been reported. AError is how it ended (Ok if closed properly).</summary>
    OnConnectionClosed: THttpPeerEndEvent;
    /// <summary>Looks at the peer as soon as the socket is accepted and rejects it.</summary>
    OnAdmit: TLinkAdmitEvent;
    /// <summary>The protocol below did not become ready. For TLS nfTls with the reason, nfTimeout if the time limit
    /// (HandshakeMs) passed, nfCancelled if it was stopping. Such connections get neither OnConnectionOpened nor
    /// OnConnectionClosed.</summary>
    OnHandshakeFailed: TLinkEndEvent;
    /// <param name="AThreads">If 0, the thread pool the process shares. A server whose handlers block for long gives its
/// own pool.</param>
    constructor Create(AThreads: Integer = 0);
    procedure BeforeDestruction; override;
    destructor Destroy; override;
    /// <summary>Starts listening. The address is numeric or 'localhost'; empty text is all addresses. Port 0 picks one
    /// (Port). Returns the reason on failure. Restarting a stopped server waits for the earlier handlers to
    /// finish.</summary>
    function Start(const AHost: string; APort: Word): TNetError;
    /// <summary>Ends only listening. Existing connections keep answering.</summary>
    procedure StopListening;
    /// <summary>Stops. Ends listening, closes idle and handshaking connections at once, and closes connections that have
    /// something to answer after answering. After ALimitMs the rest are cut off. 0 cuts all at once and does not wait.
    /// Inside its own handler it cannot wait, so it is the same as 0. True if all ended by themselves.</summary>
    function Stop(ALimitMs: Integer = 0): Boolean;
    /// <summary>Takes over a socket accepted elsewhere. It need not be listening. The socket belongs to the server from the
/// moment of the call.</summary>
    function Adopt(ASocket: TBackendSocket): TNetError;
    /// <summary>Closes connections idling while waiting for a request (when swapping processes). Connections receiving a
    /// request or having something to answer are left, and newly made connections with no request yet are given 1
    /// second.</summary>
    procedure CloseIdle;
    property Router: THttpRouter read FRouter;
    property Port: Word read GetPort;
    property Listening: Boolean read GetListening;
    property Addresses: TListenAddresses read GetAddresses;
    property Failures: TArray<TNetError> read GetFailures;
    property ConnectionCount: Integer read GetConnectionCount;
    /// <summary>Number closed right after accepting because MaxConnections was exceeded.</summary>
    property RefusedConnections: Integer read GetRefusedCount;
  end;

implementation

const
  { a new connection without a request yet is not "idle" for CloseIdle }
  FreshMs = 1000;
  { what a judge's notice counts for: reading stops until it has been handled, so that the body of a request that is
    going to be refused does not come in meanwhile }
  JudgeCost = 64 * 1024 * 1024;

{ THttpNotice }

constructor THttpNotice.Create(AWhat: THttpNoticeKind; AContext: THttpContext; AConnection: THttpConnection);
begin
  inherited Create(nkProtocol);
  FWhat := AWhat;
  FContext := AContext;
  if FContext <> nil then
    FContext.Hold;
  FConnection := AConnection;
  if FConnection <> nil then
    FConnection.Hold;
end;

destructor THttpNotice.Destroy;
begin
  if FContext <> nil then
    FContext.Drop;
  if FConnection <> nil then
    FConnection.Drop;
  inherited;
end;

{ THttpServerProtocol }

constructor THttpServerProtocol.Create(ARules: THttpRules; ARouter: THttpRouter; AJudges: PBoolean);
begin
  inherited Create;
  FConnection := THttpConnection.Create(ARules);
  FOptions := @ARules.Options;
  FJudges := AJudges;
  FRouter := ARouter;
  var Limits := TWireLimits.Standard;
  Limits.MaxHeadBytes := FOptions.MaxHeadBytes;
  Limits.MaxHeaderLines := FOptions.MaxHeaderLines;
  Limits.MaxBodyBytes := FOptions.MaxBodyBytes;
  FReader := TWireReader.Create(wsRequests, Limits);
  FReader.PauseBeforeBody := True;
end;

destructor THttpServerProtocol.Destroy;
begin
  { empty after Closed; not when the connection was handed to another protocol or never opened }
  while FFirst <> nil do
  begin
    var Context := FFirst;
    FFirst := Context.NextOwed;
    Context.NextOwed := nil;
    Context.Drop;
  end;
  FCollector.Free;
  FReader.Free;
  if FConnection <> nil then
    FConnection.Drop;
  inherited;
end;

procedure THttpServerProtocol.Started(var AOutput: TNetOutput);
begin
  var Lower := Below;
  while (Lower <> nil) and (FConnection.Security = nil) do
  begin
    var Agreed: TNetSecurity;
    if Lower.DescribeSecurity(Agreed) then
      FConnection.Security := [Agreed];
    Lower := Lower.Below;
  end;
  AOutput.Emit(THttpNotice.Create(hnOpened, nil, FConnection));
  SetPhase(AOutput);
end;

function THttpServerProtocol.Held: Integer;
begin
  Result := FHeld;
end;

{ may the next bytes go into the reader }
function THttpServerProtocol.CanRead: Boolean;
begin
  Result := not FNoMore and (FNext = nil) and not FReader.Paused;
end;

{ nothing is owed and nothing of a next request has come }
function THttpServerProtocol.IsWaiting: Boolean;
begin
  Result := (FFirst = nil) and (FStashEnd = FStashUsed) and not FNoMore and FReader.Idle;
end;

procedure THttpServerProtocol.Append(AContext: THttpContext);
begin
  if FLast = nil then
    FFirst := AContext
  else
    FLast.NextOwed := AContext;
  FLast := AContext;
  Inc(FConnection.Owed);
  if FNext = nil then
    FNext := AContext;
end;

function THttpServerProtocol.FindOwed(ANumber: Integer): THttpContext;
begin
  Result := FFirst;
  while (Result <> nil) and (Result.Number <> ANumber) do
    Result := Result.NextOwed;
end;

{ nothing of what has come or will come is read as a request any more }
procedure THttpServerProtocol.StopReading;
begin
  FReader.Abandon;
  FNoMore := True;
  FReading := nil;
  FDiscarding := False;
  FStash := nil;
  FStashUsed := 0;
  FStashEnd := 0;
end;

{ may the connection go on after the body of this request has been thrown away. One who waits to be asked for its body
  may leave it out after a refusal, and only it knows (RFC 9110, 10.1.1); behind an offer to change the protocol the
  reader stops }
function SkipsBody(AContext: THttpContext): Boolean;
begin
  Result := not AContext.ContinueOwed and not AContext.Request.WantsUpgrade;
end;

{ this one is not handed to a handler. What is still to come of it is thrown away; where that cannot be told from the
  next request, nothing after it is read. Whoever calls this outside of TakeEvents calls SkipRest next }
procedure THttpServerProtocol.RefuseLast(AContext: THttpContext; AStatus: Integer; const AText: string;
  var AOutput: TNetOutput; AMayGoOn: Boolean);
var
  Refusal: THttpRefusal;
begin
  FBroken := not FReader.CanSkip;
  FreeAndNil(FCollector);
  AContext.BodySkips := AMayGoOn and not FBroken and SkipsBody(AContext);
  if AContext.BodySkips then
  begin
    FReading := nil;
    FDiscarding := AContext.Stage <> hsComplete;
  end
  else
  begin
    FRefused := not FBroken;
    StopReading;
  end;
  Refusal.Status := AStatus;
  Refusal.Text := AText;
  Refusal.ByApp := False;
  AContext.Refuse(Refusal);
  if AContext.Admitted then
    AOutput.Emit(THttpNotice.Create(hnRefused, AContext));
end;

procedure THttpServerProtocol.SkipRest(var AOutput: TNetOutput);
begin
  if not FDiscarding then
    Exit;
  FReader.SkipBody;
  TakeEvents(AOutput);
end;

function BodyKindOf(const AHead: TWireHead): THttpBodyKind;
begin
  if (AHead.Body = wbNone) or ((AHead.Body = wbSized) and (AHead.ContentLength = 0)) then
    Exit(hbNone);
  var Kind := HeaderMainValue(AHead.Headers['Content-Type']);
  if SameAsciiText(Kind, 'multipart/form-data') then
    Result := hbParts
  else if SameAsciiText(Kind, 'application/x-www-form-urlencoded') then
    Result := hbForm
  else
    Result := hbBytes;
end;

function UpperMethod(const AMethod: string): string;
begin
  for var Letter in AMethod do
    if (Letter >= 'a') and (Letter <= 'z') then
      Exit(AMethod.ToUpperInvariant);
  Result := AMethod;
end;

{ the path and query of a target; False: a path that must not be answered }
function ReadTarget(var ARequest: THttpRequest): Boolean;
begin
  var Target := ARequest.Target;
  if (Target = '*') or (ARequest.Method = 'CONNECT') then
  begin
    ARequest.Path := Target;
    Exit(True);
  end;
  if (Target = '') or (Target[1] <> '/') then
  begin
    { absolute form (RFC 9112 3.2.2) }
    var Authority := Pos('://', Target);
    if Authority = 0 then
      Exit(False);
    var Slash := Authority + 3;
    while (Slash <= Length(Target)) and not (Target[Slash] in ['/', '?']) do
      Inc(Slash);
    Target := Copy(Target, Slash);
    if (Target = '') or (Target[1] <> '/') then
      Target := '/' + Target;
    ARequest.Target := Target;
  end;

  var Path := Target;
  var Mark := Pos('?', Target);
  if Mark > 0 then
  begin
    ARequest.QueryText := Copy(Target, Mark + 1);
    SetLength(Path, Mark - 1);
  end;
  { most paths are plain: nothing to decode, nothing to put in order }
  var Plain := True;
  var Before := #0;
  for var Letter in Path do
  begin
    if not (Letter in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '/']) or ((Letter = '/') and (Before = '/')) then
    begin
      Plain := False;
      Break;
    end;
    Before := Letter;
  end;
  if Plain then
  begin
    ARequest.Path := Path;
    Exit(True);
  end;
  Result := TryNormalizePath(DecodeUrlText(Path, False), ARequest.Path);
end;

procedure THttpServerProtocol.NewRequest(const AHead: TWireHead);
begin
  FNumber := (FNumber + 1) and NumberMask;
  var Context := THttpContext.Create(FConnection, FNumber);
  Append(Context);
  var Request: ^THttpRequest := @Context.Request;
  Request.Method := UpperMethod(AHead.Method);
  Request.Target := AHead.Target;
  Request.MinorVersion := AHead.MinorVersion;
  Request.Headers := AHead.Headers;
  Request.KeepAlive := AHead.KeepAlive;
  Request.WantsUpgrade := AHead.Upgrade;
  Request.Chunked := AHead.Body = wbChunked;
  if AHead.Body = wbSized then
    Request.ContentLength := AHead.ContentLength
  else if (AHead.Body = wbNone) and AHead.Headers.Has('Content-Length') then
    Request.ContentLength := 0;
  Request.BodyKind := BodyKindOf(AHead);
  Context.ContinueOwed := AHead.ExpectsContinue and (AHead.MinorVersion > 0);
  Context.BodyLimit := FOptions.MaxBodyBytes;
  Context.BodyTotalMs := FOptions.BodyTotalMs;
end;

{ what the reader said last }
procedure THttpServerProtocol.TakeEvents(var AOutput: TNetOutput);
begin
  for var I := 0 to FReader.EventCount - 1 do
  begin
    var Event := FReader.Events[I];
    case Event.Kind of
      weHead:
        begin
          NewRequest(FReader.Heads[Event.HeadNo]);
          if not ReadTarget(FLast.Request) then
          begin
            RefuseLast(FLast, 400, 'the path leaves the root or has a character it must not have', AOutput, False);
            Exit;
          end;
        end;
      weBody:
        if FReading <> nil then
        begin
          { while a reply is on its way it is the reply's limit that runs }
          FMoved := FMoved or not FWriting;
          { it did not wait to be asked }
          FReading.ContinueOwed := False;
          if (FCollector <> nil) and not FCollector.Take(Event.Data, Event.Count) then
          begin
            RefuseLast(FReading, FCollector.FailStatus, 'the body cannot be read', AOutput);
            if FNoMore then
              Exit;
          end
          else if FCollector <> nil then
            EmitPiece(FReading, FCollector.TakePiece(False), AOutput);
        end;
      weEnd:
        if FReading <> nil then
        begin
          BodyEnded(AOutput);
          if FNoMore then
            Exit;
        end
        else
        begin
          { of a refused one the reply may be gone already }
          if FLast <> nil then
            FLast.Stage := hsComplete;
          if FDiscarding then
          begin
            FDiscarding := False;
            FDiscardUntil := 0;
            FCloseWaits := FConnection.Draining;
          end;
        end;
      weFailed:
        begin
          var Failure := FReader.Failure;
          if FDiscarding then
          begin
            if not FReader.CanSkip then
            begin
              { the refusal is the last word; it closes when that has left }
              FBroken := True;
              StopReading;
              if FFirst = nil then
                AOutput.Close;
              Exit;
            end;
            Break;
          end;
          if FReading = nil then
          begin
            { the head itself: there is no request to speak of }
            FNumber := (FNumber + 1) and NumberMask;
            Append(THttpContext.Create(FConnection, FNumber));
          end;
          RefuseLast(FLast, Failure.StatusCode, Failure.Text, AOutput);
          if FNoMore then
            Exit;
        end;
    end;
  end;
  if FDiscarding and not FReader.Skipping then
  begin
    SkipRest(AOutput);
    Exit;
  end;
  if FReader.Paused and (FLast <> nil) and (FLast.Stage = hsComplete) then
    FLast.Tunnel := True;
end;

procedure THttpServerProtocol.EmitPiece(AContext: THttpContext; const APiece: TBytes; var AOutput: TNetOutput);
begin
  if APiece = nil then
    Exit;
  TInterlocked.Increment(AContext.PiecesLeft);
  var Notice := THttpNotice.Create(hnStore, AContext);
  Notice.Data := APiece;
  Inc(Notice.Cost, Length(APiece));
  AOutput.Emit(Notice);
end;

procedure THttpServerProtocol.BodyEnded(var AOutput: TNetOutput);
begin
  var Context := FReading;
  if (FCollector <> nil) and not FCollector.Finish(Context) then
  begin
    Context.Stage := hsComplete;
    RefuseLast(Context, FCollector.FailStatus, 'the body cannot be read', AOutput);
    Exit;
  end;
  if FCollector <> nil then
    EmitPiece(Context, FCollector.TakePiece(True), AOutput);
  FreeAndNil(FCollector);
  FReading := nil;
  Context.Stage := hsComplete;
  Context.ContinueOwed := False;
  Context.HeldBytes := Length(Context.Request.Body);
  Inc(FHeldBodies, Context.HeldBytes);
  var Notice := THttpNotice.Create(hnRequest, Context);
  { a large body counts while it waits for its handler }
  Inc(Notice.Cost, Context.HeldBytes);
  AOutput.Emit(Notice);
end;

{ hands the next request on, if there is one and there is room }
function THttpServerProtocol.AdmitNext(var AOutput: TNetOutput): Boolean;
begin
  var Context := FNext;
  Result := (Context <> nil) and ((FOptions.MaxPipelined <= 0) or (FAdmitted < FOptions.MaxPipelined));
  if not Result then
    Exit;
  { the bodies of several requests together stay within the limit of one }
  if (Context.Stage <> hsComplete) and (FHeldBodies > 0) and (FOptions.MaxBodyBytes > 0)
    and (FHeldBodies + Context.Request.ContentLength > FOptions.MaxBodyBytes) then
    Exit(False);

  FNext := Context.NextOwed;
  Context.Admitted := True;
  Inc(FAdmitted);
  if Context.Unread then
    AOutput.Emit(THttpNotice.Create(hnRefused, Context))
  else if Context.Stage = hsComplete then
    AOutput.Emit(THttpNotice.Create(hnRequest, Context))
  else if (FJudges^ or FRouter.HasLimits) and (Context.Request.BodyKind <> hbNone) then
  begin
    Context.Stage := hsJudging;
    { if it is refused }
    Context.BodySkips := SkipsBody(Context);
    var Notice := THttpNotice.Create(hnJudge, Context);
    Notice.Cost := JudgeCost;
    AOutput.Emit(Notice);
  end
  else
    StartBody(Context, AOutput);
end;

procedure THttpServerProtocol.StartBody(AContext: THttpContext; var AOutput: TNetOutput);
begin
  if (AContext.BodyLimit > 0) and (AContext.Request.ContentLength > AContext.BodyLimit) then
  begin
    RefuseLast(AContext, 413, 'the body is over its limit', AOutput);
    SkipRest(AOutput);
    Exit;
  end;

  AContext.Stage := hsReading;
  FReading := AContext;
  FBodyUntil := 0;
  if AContext.Request.BodyKind <> hbNone then
  begin
    FCollector := NewBodyCollector(AContext);
    if FCollector = nil then
    begin
      RefuseLast(AContext, 400, 'multipart/form-data without a usable boundary', AOutput);
      SkipRest(AOutput);
      Exit;
    end;
  end;
  FReader.MaxBodyBytes := AContext.BodyLimit;
  FReader.Resume;
  TakeEvents(AOutput);
end;

procedure THttpServerProtocol.Stash(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  if FStashEnd - FStashUsed + ACount > MaxStash then
  begin
    AOutput.Fail(nfTooLarge, 'the peer keeps sending while its requests wait');
    Exit;
  end;

  if FStashUsed > 0 then
  begin
    if FStashEnd > FStashUsed then
      Move(FStash[FStashUsed], FStash[0], FStashEnd - FStashUsed);
    Dec(FStashEnd, FStashUsed);
    FStashUsed := 0;
  end;
  if FStashEnd + ACount > Length(FStash) then
    SetLength(FStash, (FStashEnd + ACount) * 3 div 2);
  Move(AData^, FStash[FStashEnd], ACount);
  Inc(FStashEnd, ACount);
end;

{ reads and hands on as far as it goes }
procedure THttpServerProtocol.GoOn(var AOutput: TNetOutput);
begin
  while (AOutput.Ending = oeNone) and (AOutput.Successor = nil) do
  begin
    if AdmitNext(AOutput) then
      Continue;
    if not CanRead or (FStashUsed = FStashEnd) then
      Break;

    { small pieces: the requests in one all become objects at once }
    var Count := FStashEnd - FStashUsed;
    if Count > FeedBytes then
      Count := FeedBytes;
    var Start := FStashUsed;
    Inc(FStashUsed, Count);
    FReader.Feed(@FStash[Start], Count);
    TakeEvents(AOutput);
  end;
  if (FStashUsed = FStashEnd) and (FStash <> nil) then
  begin
    FStash := nil;
    FStashUsed := 0;
    FStashEnd := 0;
  end;
end;

procedure THttpServerProtocol.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  if FNoMore then
  begin
    { a reply is still owed to one before; a connection that will close after that takes nothing more in }
    if not FRefused then
    begin
      Inc(FDiscarded, ACount);
      if FDiscarded > MaxStash then
        AOutput.Fail(nfTooLarge, 'the peer keeps sending after its last request');
    end;
    Exit;
  end;

  if (FStashUsed = FStashEnd) and CanRead then
  begin
    { the silence starts anew }
    FMoved := FMoved or FDiscarding;
    FReader.Feed(AData, ACount);
    TakeEvents(AOutput);
  end
  else
    Stash(AData, ACount, AOutput);
  Settle(AOutput);
end;

{ after everything that may have moved something }
procedure THttpServerProtocol.Settle(var AOutput: TNetOutput);
begin
  GoOn(AOutput);
  if FPeerEnded and (FReading <> nil) and (FStashUsed = FStashEnd) then
  begin
    { the rest of its body will not come. It was never handed on, but it was a request }
    FReader.Abandon;
    FNoMore := True;
    FReading := nil;
    var Cut := FLast;
    if FFirst = Cut then
      FFirst := nil
    else
    begin
      var Before := FFirst;
      while Before.NextOwed <> Cut do
        Before := Before.NextOwed;
      Before.NextOwed := nil;
      FLast := Before;
    end;
    if FFirst = nil then
      FLast := nil;
    Dec(FConnection.Owed);
    Dec(FAdmitted);
    AOutput.Emit(THttpNotice.Create(hnCut, Cut));
    Cut.Drop;
  end;

  if FPeerEnded and FDiscarding and (FStashUsed = FStashEnd) then
    { nothing more will come of it, nor after it }
    StopReading;

  if FPeerEnded and (FFirst <> nil) and FFirst.Ready and (FFirst.IsEventStream or (FFirst.Successor <> nil)) then
  begin
    { nobody listens to the events any more, and nothing else would ever end them; and a protocol that begins after
      the end of its input would never hear of it }
    AOutput.Fail(nfClosed, 'closed by the peer');
    Exit;
  end;
  WriteFront(AOutput);
  if FCloseWaits then
  begin
    FCloseWaits := False;
    if IsWaiting and not FPeerEnded then
      AOutput.Close;
  end;
  if FPeerEnded and (FFirst = nil) and (FStashUsed = FStashEnd) and not FEndPassed and (AOutput.Successor = nil) then
  begin
    FEndPassed := True;
    FNoMore := True;
    AOutput.PassEnd;
  end;
  SetPhase(AOutput);
end;

{ the bytes of a context that are there; answers how many it wrote, at most about ARoom unless one array is larger }
function THttpServerProtocol.WritePortions(AContext: THttpContext; ARoom: Integer; var AOutput: TNetOutput): Integer;
begin
  Result := 0;
  while (AContext.PortionNo <= High(AContext.Portions)) and (Result < ARoom) do
  begin
    var Size := Length(AContext.Portions[AContext.PortionNo]);
    if (AContext.PortionOffset = 0) and (Size <= WholeBytes) then
    begin
      if Size > 0 then
        AOutput.Send(AContext.Portions[AContext.PortionNo]);
      Inc(Result, Size);
      AContext.PortionOffset := Size;
    end
    else
    begin
      var Count := Size - AContext.PortionOffset;
      if Count > PortionBytes then
        Count := PortionBytes;
      AOutput.Send(@AContext.Portions[AContext.PortionNo][AContext.PortionOffset], Count);
      Inc(Result, Count);
      Inc(AContext.PortionOffset, Count);
    end;
    if AContext.PortionOffset >= Size then
    begin
      AContext.Portions[AContext.PortionNo] := nil;
      Inc(AContext.PortionNo);
      AContext.PortionOffset := 0;
    end;
  end;
end;

function THttpServerProtocol.WriteEvents(AContext: THttpContext; var AOutput: TNetOutput): Integer;
begin
  Result := 0;
  while Result < GatherBytes do
  begin
    var Event := AContext.NextEvent;
    if Event = nil then
      Break;
    AOutput.Send(Event);
    Inc(Result, Length(Event));
  end;
  Dec(FHeld, Result);
end;

{ the first of the queue goes on, and those behind it that are ready with it }
procedure THttpServerProtocol.WriteFront(var AOutput: TNetOutput);
begin
  if FWriting or (AOutput.Ending <> oeNone) then
    Exit;

  var Total := 0;
  var Context := FFirst;
  while (Context <> nil) and Context.Ready and (Total < GatherBytes) do
  begin
    if Context.Successor <> nil then
    begin
      { it has to be the first, and what was written before has to have left }
      if (Context = FFirst) and (Total = 0) then
      begin
        SwitchOver(Context, AOutput);
        Exit;
      end;
      Break;
    end;

    Inc(Total, WritePortions(Context, GatherBytes - Total, AOutput));
    if Context.PortionNo <= High(Context.Portions) then
      Break;
    if Context.HasSource then
      { the next piece is asked for when this has left }
      Break;
    if Context.IsEventStream then
    begin
      Inc(Total, WriteEvents(Context, AOutput));
      if not Context.EventsEnded or (Context.WaitingFirst < Context.WaitingEnd) then
        Break;
      if Context.IsChunked then
      begin
        AOutput.Send(BuildLastChunk);
        Inc(Total, 5);
      end;
    end;
    Inc(FWritten);
    if Context.CloseAfter then
      Break;
    Context := Context.NextOwed;
  end;

  if (Total = 0) and (FWritten = 0) then
  begin
    { its turn has come and its body has not: only now may it be asked for }
    if (FFirst <> nil) and FFirst.ContinueOwed and (FFirst = FReading) then
    begin
      FFirst.ContinueOwed := False;
      AOutput.Send(TBytes.Create(72, 84, 84, 80, 47, 49, 46, 49, 32, 49, 48, 48, 32, 67, 111, 110, 116, 105, 110, 117,
        101, 13, 10, 13, 10));
      FMoved := True;
    end;
    Exit;
  end;
  FWriting := True;
  FMoved := True;
  AOutput.AskFlushed;
end;

procedure THttpServerProtocol.SwitchOver(AContext: THttpContext; var AOutput: TNetOutput);
begin
  WritePortions(AContext, MaxInt, AOutput);
  var Rest := FReader.TakeRest;
  if FStashEnd > FStashUsed then
    Rest := Rest + Copy(FStash, FStashUsed, FStashEnd - FStashUsed);
  var Fresh := AContext.Successor;
  AContext.Successor := nil;
  { first who will hear of the new protocol's notices, then that the request is over }
  AOutput.Emit(THttpNotice.Create(hnSwitched, AContext));
  TellEnd(AContext, hnDone, AOutput);
  FFirst := nil;
  FLast := nil;
  AContext.Drop;
  AOutput.SetDeadline(0);
  AOutput.Become(Fresh, Pointer(Rest), Length(Rest));
end;

procedure THttpServerProtocol.TellEnd(AContext: THttpContext; AWhat: THttpNoticeKind; var AOutput: TNetOutput);
begin
  if not AContext.EndTold and AContext.HasDoneWork then
    AOutput.Emit(THttpNotice.Create(AWhat, AContext));
  AContext.EndTold := True;
end;

procedure THttpServerProtocol.PopFirst(var AOutput: TNetOutput);
begin
  var Context := FFirst;
  FFirst := Context.NextOwed;
  if FFirst = nil then
    FLast := nil;
  Context.NextOwed := nil;
  Dec(FConnection.Owed);
  Dec(FAdmitted);
  Dec(FHeldBodies, Context.HeldBytes);
  FConnection.Served := True;
  TellEnd(Context, hnDone, AOutput);
  if Context.IsEventStream then
    AOutput.Emit(THttpNotice.Create(hnEventsOver, Context));
  if Context.CloseAfter or (FBroken and (FFirst = nil)) or (FConnection.Draining and (FFirst = nil) and FReader.Idle
    and (FStashUsed = FStashEnd)) then
  begin
    { those behind it are not answered any more; the end of the connection tells of them }
    if FRefused then
      AOutput.CloseDiscarding(FOptions.LingerMs, FOptions.DiscardMs)
    else
      AOutput.Close;
  end
  else if Context.Tunnel then
  begin
    { it was answered like any other request, so what follows is the next one }
    FReader.Resume;
    TakeEvents(AOutput);
  end;
  Context.Drop;
end;

procedure THttpServerProtocol.FinishWritten(var AOutput: TNetOutput);
begin
  FWriting := False;
  FMoved := True;
  while (FWritten > 0) and (AOutput.Ending = oeNone) do
  begin
    Dec(FWritten);
    PopFirst(AOutput);
  end;
end;

procedure THttpServerProtocol.Flushed(var AOutput: TNetOutput);
begin
  FinishWritten(AOutput);
  if AOutput.Ending <> oeNone then
  begin
    FNoMore := True;
    AOutput.SetDeadline(0);
    Exit;
  end;

  var Context := FFirst;
  if (Context <> nil) and Context.Ready and (Context.PortionNo > High(Context.Portions)) then
  begin
    if Context.HasSource then
    begin
      AOutput.Emit(THttpNotice.Create(hnPiece, Context));
      { reading it is the user's code: no limit runs }
      SetPhase(AOutput);
      Exit;
    end;
    if Context.IsEventStream then
      { it is open now, and that is what is reported }
      TellEnd(Context, hnDone, AOutput);
  end;
  Settle(AOutput);
end;

{ asked for only by this protocol, and only when everything has left; so here everything has }
procedure THttpServerProtocol.Closing(var AOutput: TNetOutput);
begin
  if FWriting then
  begin
    FWriting := False;
    while FWritten > 0 do
    begin
      Dec(FWritten);
      PopFirst(AOutput);
    end;
    AOutput.Ending := oeNone;
  end;
end;

procedure THttpServerProtocol.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  if ACode >= 0 then
    Exit;
  var Context: THttpContext := nil;
  var Kind := -ACode and 15;
  if (Kind < wkCloseIdle) or (Kind >= wkStored) then
  begin
    Context := FindOwed(-ACode shr 4);
    if Context = nil then
      Exit;
  end;

  case Kind of
    wkReply:
      begin
        Context.Ready := True;
        if Context.CloseAfter then
        begin
          { what came behind it is not answered any more, so it is not begun either }
          FRefused := FRefused or (Context.Unread and (Context.Stage <> hsComplete) and not FBroken);
          FNext := nil;
          StopReading;
        end
        else if (Context.Stage = hsJudging) and not FDiscarding then
        begin
          { refused by its judge }
          FDiscarding := True;
          SkipRest(AOutput);
        end;
      end;
    wkPiece:
      begin
        var Piece := Context.Piece;
        Context.Piece := nil;
        Context.HasSource := not Context.PieceIsLast;
        Context.PortionNo := High(Context.Portions);
        Context.PortionOffset := 0;
        Context.Portions[Context.PortionNo] := Piece;
        { an empty last piece still has to end the reply }
      end;
    wkPieceFailed:
      begin
        AOutput.Fail(nfCancelled, 'the source of a reply failed');
        Exit;
      end;
    wkEvent:
      begin
        if Context.EventsEnded then
          Exit;
        { those that come while others are on their way go together when these have left }
        Inc(FHeld, Length(AData));
        Context.QueueEvent(AData);
      end;
    wkEventsEnd:
      Context.EventsEnded := True;
    wkJudged:
      StartBody(Context, AOutput);
    wkStored:
      { the peer was not heard while the disk was behind: its silence begins now }
      FMoved := FMoved or ((Context = FReading) and not FWriting);
    wkStoreFailed:
      { otherwise its request is on its way to the handler, which will not get it, or it was refused already }
      if Context = FReading then
      begin
        RefuseLast(Context, Context.StoreStatus, 'the body could not be stored', AOutput);
        SkipRest(AOutput);
      end;
    wkCloseIdle, wkCloseIdleServed, wkDrain:
      if IsWaiting and ((Kind <> wkCloseIdleServed) or FConnection.Served) then
      begin
        AOutput.Fail(nfCancelled, 'closed while it was idle');
        Exit;
      end;
  end;
  Settle(AOutput);
end;

procedure THttpServerProtocol.PeerFinished(var AOutput: TNetOutput);
begin
  FPeerEnded := True;
  Settle(AOutput);
end;

procedure THttpServerProtocol.SetPhase(var AOutput: TNetOutput);
begin
  if AOutput.Successor <> nil then
    Exit;
  var Wanted := tpNone;
  var LimitMs := 0;
  if AOutput.Ending <> oeNone then
    LimitMs := 0
  else if FWriting then
  begin
    Wanted := tpSend;
    LimitMs := FOptions.SendMs;
  end
  else if FDiscarding then
  begin
    { until the refusal has left it is our turn, not the peer's }
    if FFirst = nil then
    begin
      Wanted := tpDiscard;
      if FDiscardUntil = 0 then
        FDiscardUntil := TDeadlineWheel.Now + FOptions.DiscardMs;
      LimitMs := Integer(FDiscardUntil - TDeadlineWheel.Now);
      if LimitMs < 1 then
        LimitMs := 1;
      if (FOptions.LingerMs > 0) and (LimitMs > FOptions.LingerMs) then
        LimitMs := FOptions.LingerMs;
    end;
  end
  else if (FReading <> nil) and not FReader.Paused then
  begin
    Wanted := tpBody;
    { while the disk is behind it is not the peer who is silent }
    if TInterlocked.Add(FReading.PiecesLeft, 0) = 0 then
      LimitMs := FOptions.BodyMs;
    { nor can it send what it has not been asked for }
    if (FBodyUntil = 0) and (FReading.BodyTotalMs > 0) and not FReading.ContinueOwed then
      FBodyUntil := TDeadlineWheel.Now + FReading.BodyTotalMs;
    FTotalRuns := False;
    if FBodyUntil <> 0 then
    begin
      var Left := Integer(FBodyUntil - TDeadlineWheel.Now);
      if Left < 1 then
        Left := 1;
      FTotalRuns := (LimitMs <= 0) or (Left < LimitMs);
      if FTotalRuns then
        LimitMs := Left;
    end;
  end
  else if CanRead and not FReader.Idle then
  begin
    Wanted := tpHead;
    LimitMs := FOptions.HeadMs;
  end
  else if IsWaiting then
  begin
    Wanted := tpIdle;
    LimitMs := FOptions.IdleMs;
  end;

  if (Wanted = FPhase) and not FMoved then
    Exit;
  FMoved := False;
  FPhase := Wanted;
  AOutput.SetDeadline(LimitMs);
end;

procedure THttpServerProtocol.Expired(var AOutput: TNetOutput);
const
  What: array[TPhase] of string = ('', 'no request came in time', 'the head of a request took too long',
    'the body of a request stopped coming', 'the rest of a refused body did not come or did not end', 'the peer does not take the reply');
begin
  { nothing is said to the peer: whoever is late here is often not listening either }
  AOutput.Fail(nfTimeout, if (FPhase = tpBody) and FTotalRuns then 'the body of a request took too long' else What[FPhase]);
end;

procedure THttpServerProtocol.Closed(const AError: TNetError);
begin
  { the last notice of the link comes after this and takes them }
  FConnection.Lost := FFirst;
  FFirst := nil;
  FLast := nil;
  FNext := nil;
  FReading := nil;
end;

{ THttpJudgement }

procedure THttpJudgement.Refuse(AStatus: Integer; const AText: string);
begin
  if (AStatus < 400) or (AStatus > 599) then
    raise ENetError.CreateFmt('HTTP: %d does not refuse a request', [AStatus]);
  RefusedStatus := AStatus;
  RefusedText := AText;
end;

procedure THttpJudgement.BodyToFile(const AFolder: string);
begin
  ToFile := True;
  Folder := AFolder;
end;

{ THttpServer }

constructor THttpServer.Create(AThreads: Integer);
begin
  inherited Create;
  Options := THttpServerOptions.Default;
  FLock := TCriticalSection.Create;
  FConnections := TDictionary<Int64, THttpConnection>.Create;
  FRouter := THttpRouter.Create;
  FListener := TTcpListener.Create(AThreads);
  FListener.Links.OnProtocol := NewProtocol;
  FListener.Links.OnNotice := Noticed;
  FListener.Links.OnReceived := BytesCame;
  FListener.Links.OnWritable := RoomAgain;
  FListener.Links.OnDisconnected := LinkEnded;
end;

procedure THttpServer.BeforeDestruction;
begin
  if (FListener <> nil) and FListener.Links.InOwnNotice then
    raise ENetError.Create('a server cannot be freed inside one of its own handlers; call Stop there');
  inherited;
end;

destructor THttpServer.Destroy;
begin
  { returns when the last notice has been handled }
  FListener.Free;
  FRouter.Free;
  FConnections.Free;
  if FRules <> nil then
    FRules.Drop;
  FLock.Free;
  inherited;
end;

procedure THttpServer.MakeRules;
begin
  if Options.DiscardMs <= 0 then
    raise ENetError.Create('HTTP: DiscardMs has to be a limit');
  var Fresh := THttpRules.Create;
  Fresh.Options := Options;
  Fresh.MakesBodyStream := OnBodyStream;
  Fresh.TellsEnds := Assigned(FOnRequestEnd);
  FListener.Links.Options.ConnectMs := Options.HandshakeMs;
  FListener.Links.Options.CloseMs := Options.LingerMs;
  FListener.Links.Options.MaxLinks := Options.MaxConnections;
  FListener.Links.Options.MaxPendingSend := Options.MaxPendingSend;
  FListener.Links.OnAdmit := OnAdmit;
  FListener.Links.OnAcceptFailed := OnHandshakeFailed;
  FJudges := Assigned(FOnJudge);
  FLock.Enter;
  try
    var Old := FRules;
    FRules := Fresh;
    if Old <> nil then
      Old.Drop;
  finally
    FLock.Leave;
  end;
end;

function THttpServer.NewProtocol: TNetProtocol;
begin
  FLock.Enter;
  try
    Result := THttpServerProtocol.Create(FRules, FRouter, @FJudges);
  finally
    FLock.Leave;
  end;
  if Assigned(OnLowerProtocol) then
    try
      Result.Over(OnLowerProtocol());
    except
      Result.Free;
      raise;
    end;
end;

function THttpServer.ConnectionOf(AId: Int64): THttpConnection;
begin
  FLock.Enter;
  try
    if not FConnections.TryGetValue(AId, Result) then
      Result := nil;
  finally
    FLock.Leave;
  end;
end;

{ each held for the caller }
function THttpServer.CurrentConnections: TArray<THttpConnection>;
begin
  FLock.Enter;
  try
    Result := FConnections.Values.ToArray;
    for var Connection in Result do
      Connection.Hold;
  finally
    FLock.Leave;
  end;
end;

procedure THttpServer.Opened(ALink: TNetLink; AConnection: THttpConnection);
begin
  AConnection.Link := ALink;
  AConnection.Peer := ALink.Peer;
  AConnection.Hold;
  FLock.Enter;
  try
    FConnections.AddOrSetValue(ALink.Id, AConnection);
    AConnection.Draining := FStopping;
  finally
    FLock.Leave;
  end;
  { a stop that came between the accept and this has not seen it }
  if AConnection.Draining then
    ALink.Send(nil, WakeCode(0, wkDrain));
  if Assigned(OnConnectionOpened) then
    OnConnectionOpened(ALink.Id, AConnection.Peer);
end;

procedure THttpServer.LinkEnded(ALink: TNetLink; const AError: TNetError);
begin
  var Connection: THttpConnection := nil;
  FLock.Enter;
  try
    if FConnections.TryGetValue(ALink.Id, Connection) then
      FConnections.Remove(ALink.Id);
  finally
    FLock.Leave;
  end;
  if Connection = nil then
    Exit;

  try
    var Context := Connection.Lost;
    Connection.Lost := nil;
    while Context <> nil do
    begin
      var Following := Context.NextOwed;
      Context.NextOwed := nil;
      RequestEnded(Context, False);
      Context.FinishEvents;
      Context.Drop;
      Context := Following;
    end;
    if Connection.Taker <> nil then
      Connection.Taker.Disconnected(ALink, AError);
    if Assigned(OnConnectionClosed) then
      OnConnectionClosed(ALink.Id, Connection.Peer, AError);
  finally
    Connection.Drop;
  end;
end;

procedure THttpServer.Noticed(ALink: TNetLink; ANotice: TNetNotice);
begin
  if not (ANotice is THttpNotice) then
  begin
    { of a protocol that took a connection over }
    var Connection := ConnectionOf(ALink.Id);
    if (Connection <> nil) and (Connection.Taker <> nil) then
      Connection.Taker.Noticed(ALink, ANotice);
    Exit;
  end;

  var Notice := THttpNotice(ANotice);
  var Context := Notice.Context;
  case Notice.What of
    hnOpened:
      Opened(ALink, Notice.Connection);
    hnJudge:
      Judge(Context);
    hnRefused:
      Refused(Context);
    hnRequest:
      Serve(Context);
    hnPiece:
      Context.MakePiece;
    hnStore:
      Store(Context, Notice.Data);
    hnDone:
      RequestEnded(Context, True);
    hnCut:
      RequestEnded(Context, False);
    hnEventsOver:
      Context.FinishEvents;
    hnSwitched:
      begin
        var Taker := Context.Taker;
        Context.Taker := nil;
        if Taker <> nil then
          try
            Taker.Taken(ALink);
          finally
            { only now can Stop see it }
            TInterlocked.Exchange<TLinkTaker>(Context.Connection.Taker, Taker);
          end;
        if (Taker <> nil) and Context.Connection.Draining then
          Taker.Stopping(ALink);
      end;
  end;
end;

procedure THttpServer.BytesCame(ALink: TNetLink; const AData: TBytes);
begin
  var Connection := ConnectionOf(ALink.Id);
  if (Connection <> nil) and (Connection.Taker <> nil) then
    Connection.Taker.Received(ALink, AData);
end;

procedure THttpServer.RoomAgain(ALink: TNetLink);
begin
  var Connection := ConnectionOf(ALink.Id);
  if (Connection <> nil) and (Connection.Taker <> nil) then
    Connection.Taker.Writable(ALink);
end;

procedure THttpServer.Tell(AContext: THttpContext; AFault: Exception);
begin
  if Assigned(OnFault) then
    try
      OnFault(AContext, AFault);
    except
      { the hook's own fault must not cost the peer its 500 }
      on Exception do;
    end;
end;

procedure THttpServer.Fault(AContext: THttpContext; AFault: Exception);
begin
  if not (AFault is EHttpStatus) then
    Tell(AContext, AFault);
  AContext.FailWith(AFault);
end;

{ the disk's fault: for the log what it was, for the peer a status }
procedure THttpServer.StoreFailed(AContext: THttpContext; AFault: Exception);
begin
  AContext.StoreStatus := if (AFault is EBodyFile) and EBodyFile(AFault).IsFull then 507 else 500;
  AContext.DropBodyFile;
  Tell(AContext, AFault);
end;

{ before the body is asked for or read: a folder that is missing shows here }
function THttpServer.OpenStore(AContext: THttpContext): Boolean;
begin
  try
    var Rules := AContext.Connection.Rules;
    AContext.BodyStore := TBodyFile.Create(BodyFolder(AContext.BodyFolder, Rules.Options.UploadFolder),
      Rules.MakesBodyStream);
    { a form may stay in memory }
    if AContext.Request.BodyKind = hbBytes then
      AContext.BodyStore.Open;
    Result := True;
  except
    on E: Exception do
    begin
      StoreFailed(AContext, E);
      Result := False;
    end;
  end;
end;

procedure THttpServer.Store(AContext: THttpContext; const APiece: TBytes);
begin
  if AContext.StoreStatus = 0 then
    try
      AContext.BodyStore.Write(APiece);
    except
      on E: Exception do
      begin
        StoreFailed(AContext, E);
        AContext.Connection.Link.Send(nil, WakeCode(AContext.Number, wkStoreFailed));
      end;
    end;
  if TInterlocked.Decrement(AContext.PiecesLeft) = 0 then
    AContext.Connection.Link.Send(nil, WakeCode(AContext.Number, wkStored));
end;

procedure THttpServer.Judge(AContext: THttpContext);
var
  Judgement: THttpJudgement;
  Refusal: THttpRefusal;
begin
  var Connection := AContext.Connection;
  AContext.Request.Peer := Connection.Peer;
  AContext.Request.ConnectionId := Connection.Link.Id;
  AContext.Request.ServerPort := Port;
  Judgement.MaxBodyBytes := AContext.BodyLimit;
  Judgement.RefusedStatus := 0;
  Judgement.RefusedText := '';
  Judgement.BodyTotalMs := AContext.BodyTotalMs;
  Judgement.ToFile := False;
  Judgement.Folder := '';
  { also with OnRequest: it may hand the request to the router, and would believe that the limits of the routes hold }
  if FRouter.HasLimits then
  begin
    var Limit := FRouter.BodyLimitOf(AContext.Request);
    if Limit >= 0 then
      Judgement.MaxBodyBytes := Limit;
  end;

  { whatever is answered from here on is a refusal }
  AContext.Unread := True;
  var Length := AContext.Request.ContentLength;
  Refusal.ByApp := True;
  if Assigned(FOnJudge) then
    try
      FOnJudge(AContext, Judgement);
      if AContext.Reply.Sent then
        Exit;
    except
      on E: Exception do
      begin
        if E is EHttpStatus then
        begin
          Judgement.RefusedStatus := EHttpStatus(E).StatusCode;
          Judgement.RefusedText := E.Message;
        end
        else
        begin
          if Assigned(OnFault) then
            OnFault(AContext, E);
          Judgement.RefusedStatus := 500;
          Judgement.RefusedText := if Connection.Rules.Options.ExposeErrors then E.Message else '';
        end;
      end;
    end;

  if (Judgement.RefusedStatus = 0) and (Judgement.MaxBodyBytes > 0) and (Length > Judgement.MaxBodyBytes) then
  begin
    Judgement.RefusedStatus := 413;
    Refusal.ByApp := False;
  end;
  if (Judgement.RefusedStatus = 0) and Judgement.ToFile then
  begin
    AContext.BodyFolder := Judgement.Folder;
    if (AContext.Request.BodyKind <> hbParts) and not OpenStore(AContext) then
    begin
      Judgement.RefusedStatus := AContext.StoreStatus;
      Refusal.ByApp := False;
    end;
  end;
  if Judgement.RefusedStatus <> 0 then
  begin
    Refusal.Status := Judgement.RefusedStatus;
    Refusal.Text := if Judgement.RefusedText = '' then StatusPhrase(Refusal.Status) else Judgement.RefusedText;
    AContext.Refuse(Refusal);
    Refused(AContext);
    Exit;
  end;

  AContext.Unread := False;
  AContext.BodyLimit := Judgement.MaxBodyBytes;
  AContext.BodyTotalMs := Judgement.BodyTotalMs;
  Connection.Link.Send(nil, WakeCode(AContext.Number, wkJudged));
end;

procedure THttpServer.Refused(AContext: THttpContext);
begin
  AContext.Request.Peer := AContext.Connection.Peer;
  AContext.Request.ConnectionId := AContext.Connection.Link.Id;
  AContext.Request.ServerPort := Port;
  var Refusal := AContext.Refusal;
  { its place on the disk is not needed until the answer has left }
  AContext.DropBodyFile;
  try
    if Assigned(OnRefused) then
      OnRefused(AContext, Refusal);
    { what the reader found wrong is for the log, not for the peer }
    AContext.Reply.SendStatus(Refusal.Status, if Refusal.ByApp then Refusal.Text else '');
  except
    on E: Exception do
      Fault(AContext, E);
  end;
end;

procedure THttpServer.Serve(AContext: THttpContext);
begin
  if (AContext.BodyStore <> nil) and (AContext.Request.BodyKind = hbBytes) and (AContext.StoreStatus = 0) then
    try
      { nothing came of one that might have been a form }
      AContext.BodyStore.Open;
      AContext.BodyStore.Close;
      AContext.ShowBodyFile;
    except
      on E: Exception do
        StoreFailed(AContext, E);
    end;
  if AContext.StoreStatus <> 0 then
  begin
    { the last piece did it: the protocol had already sent the request on }
    AContext.Refusal.Status := AContext.StoreStatus;
    AContext.Refusal.Text := 'the body could not be stored';
    AContext.Refusal.ByApp := False;
    Refused(AContext);
    Exit;
  end;

  AContext.Request.Peer := AContext.Connection.Peer;
  AContext.Request.ConnectionId := AContext.Connection.Link.Id;
  AContext.Request.ServerPort := Port;
  try
    if Assigned(FOnRequest) then
      FOnRequest(AContext)
    else
      FRouter.Handle(AContext);
    if AContext.IsUnanswered then
      AContext.Reply.SendStatus(404);
  except
    on E: Exception do
      Fault(AContext, E);
  end;
end;

procedure THttpServer.RequestEnded(AContext: THttpContext; ASent: Boolean);
var
  Ended: THttpEnd;
begin
  if not AContext.Finish(ASent, Ended) then
    Exit;
  if not AContext.DropBodyFile then
  begin
    var Left := EBodyFile.Create(AContext.BodyStore.FileName + ': still open somewhere, so it could not be deleted');
    try
      Tell(AContext, Left);
    finally
      Left.Free;
    end;
  end;
  if Assigned(FOnRequestEnd) then
    try
      FOnRequestEnd(AContext, Ended);
    except
      on E: Exception do
        if Assigned(OnFault) then
          try
            OnFault(AContext, E);
          except
            on Exception do;
          end;
    end;
end;

function THttpServer.Start(const AHost: string; APort: Word): TNetError;
begin
  if FListener.Listening then
    Exit(TNetError.None);
  { the notices of the last run may still be on their way }
  if FStopping and not FListener.Links.InOwnNotice and not FListener.Links.WaitIdle then
    Exit(TNetError.Make(nfCancelled, 'the program is ending'));
  MakeRules;
  FStopping := False;
  Result := FListener.Start(AHost, APort);
end;

procedure THttpServer.StopListening;
begin
  FListener.StopListening;
end;

function THttpServer.Stop(ALimitMs: Integer): Boolean;
begin
  FListener.StopListening;
  FLock.Enter;
  try
    FStopping := True;
  finally
    FLock.Leave;
  end;
  Result := False;
  if (ALimitMs > 0) and not FListener.Links.InOwnNotice then
  begin
    for var Connection in CurrentConnections do
    begin
      { before the look at the taker; the switch does it the other way round, so one of the two tells it }
      Connection.Draining := True;
      if TInterlocked.CompareExchange<TLinkTaker>(Connection.Taker, nil, nil) <> nil then
        Connection.Taker.Stopping(Connection.Link)
      else
        Connection.Link.Send(nil, WakeCode(0, wkDrain));
      Connection.Drop;
    end;

    var Limit := TDeadlineWheel.Now + ALimitMs;
    var Turn := 0;
    while (FListener.Links.Count > 0) and (TDeadlineWheel.Now < Limit) and not TNetThread.IsClosing do
    begin
      { no request has come on one that is still shaking hands. Again now and then: one may have been accepted just
        before the listening ended }
      if Turn mod 20 = 0 then
        FListener.Links.AbortUnready;
      Inc(Turn);
      Sleep(5);
    end;
    Result := FListener.Links.Count = 0;
  end;
  FListener.Stop;
end;

function THttpServer.Adopt(ASocket: TBackendSocket): TNetError;
begin
  if FRules = nil then
    MakeRules;
  Result := FListener.Links.Adopt(ASocket);
end;

procedure THttpServer.CloseIdle;
begin
  var Time := TDeadlineWheel.Now;
  for var Connection in CurrentConnections do
  begin
    if Connection.Taker = nil then
      Connection.Link.Send(nil,
        WakeCode(0, if Time - Connection.Since < FreshMs then wkCloseIdleServed else wkCloseIdle));
    Connection.Drop;
  end;
end;

function THttpServer.GetPort: Word;
begin
  Result := FListener.Port;
end;

function THttpServer.GetListening: Boolean;
begin
  Result := FListener.Listening;
end;

function THttpServer.GetConnectionCount: Integer;
begin
  Result := FListener.Links.Count;
end;

function THttpServer.GetRefusedCount: Integer;
begin
  Result := FListener.Links.Refused;
end;

function THttpServer.GetAddresses: TListenAddresses;
begin
  Result := FListener.Addresses;
end;

function THttpServer.GetFailures: TArray<TNetError>;
begin
  Result := FListener.Failures;
end;

end.
