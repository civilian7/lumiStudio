unit Net.Http.Client;

{ An HTTP/1.1 client: requests from any thread, connections kept for each server, a line in front of them, time
  limits, redirects, cookies and proxies.

  Where code of the user runs:
  - the end of a call (TReplyEvent) as a job of its own on a thread of the pool, never inside Start or Cancel, and
    after the connection has been given back. Deliver sends it elsewhere, for instance to the main thread.
  - OnHead, OnData, OnProgress, OnSendProgress, the target stream and the source of the body in the notice lane of
    the connection: one at a time and in order, on threads of the pool. The beginning of a body (up to 64 KiB, or the
    first piece of a source) is read inside Start.
  Send may be called anywhere but in the thread Deliver sends to while that thread is waited for. Inside an event of
  the second kind it needs another connection, since that one waits for the event.

  Inside: FLock guards the lines, the connections and the states of the calls; nothing of the user's and no sending
  happens under it. What is to be done is written into a list of steps and done after the lock. A call on a connection
  belongs to the notice lane of that connection; others only mark it (Doom) and abort the connection, and the lane
  comes to the end of the call. Each step, call and timer that needs the client holds the group of links, and lets go
  of it as the last thing it does: Free waits for exactly that. }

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
  Net.Pool,
  Net.Protocol,
  Net.Links,
  Net.Http.Headers,
  Net.Http.Multipart,
  Net.Http.Body,
  Net.Http.Proxy,
  Net.Http.CookieJar,
  Net.Http.Client.Exchange,
  {$IFNDEF MSWINDOWS}
  Net.Charset.Linux,
  {$ENDIF}
  {$I Net.Backend.inc};
{$ENDREGION}

type
  THttpClient = class;

  /// <summary>The result of one request. It is a value, so it may outlive the client.</summary>
  TClientReply = record
    /// <summary>Status the server answered. 0 if no response was received, and the reason is in Failure.</summary>
    StatusCode: Integer;
    Reason: string;
    /// <summary>As received: even after decompression, Content-Encoding and Content-Length are what the server sent.</summary>
    Headers: THttpHeaders;
    /// <summary>Body collected in memory. Empty if it was received by stream or OnData.</summary>
    Body: TBytes;
    /// <summary>The address that answered (after following redirects).</summary>
    Url: string;
    /// <summary>Number of redirects followed.</summary>
    Hops: Integer;
    Failure: TNetError;
    /// <summary>Whether a response was received and the status is 2xx.</summary>
    function Ok: Boolean;
    /// <summary>First header value. Empty text if absent.</summary>
    function Header(const AName: string): string;
    /// <summary>The body as text: the charset of Content-Type, or UTF-8 if absent or unknown.</summary>
    function Text: string;
  end;

  /// <summary>End of the request. Exactly once per request. For a request started while the program is ending it may be
/// called inside Start.</summary>
  TReplyEvent = reference to procedure(const AReply: TClientReply);

  /// <summary>What to do with the body: to the chosen place (stream, OnData), to memory, or give up.</summary>
  TBodyUse = (buDeliver, buCollect, buStop);
  /// <summary>Once before the first body byte, only for the final response. Not called if there is no body. AMaxBytes is
  /// the limit of this body (0 is none) and can be changed.</summary>
  THeadEvent = reference to procedure(const AHead: TClientReply; var AUse: TBodyUse; var AMaxBytes: Int64);
  /// <summary>A body piece (decompressed). Set AStop to True to stop: the request ends with nfCancelled.</summary>
  TDataEvent = reference to procedure(AData: PByte; ACount: Integer; var AStop: Boolean);
  /// <summary>Bytes so far and the total (-1 if unknown). The total of a compressed response is the compressed size.</summary>
  TProgressEvent = reference to procedure(const ADone, ATotal: Int64; var AStop: Boolean);

  TBodyKind = (bkNothing, bkBytes, bkForm, bkStream, bkFile, bkPieces);

  /// <summary>One request. Create with Make, fill it and pass it. Changing this value after passing it does not change
/// the request that went out.</summary>
  TClientRequest = record
  private
    BodyKind: TBodyKind;
    BodyBytes: TBytes;
    BodyForm: TNameValues;
    BodyStream: TStream;
    BodyOwned: Boolean;
    BodySize: Int64;
    BodySource: TPieceSource;
    BodyFile: string;
    BodyType: string;
    { a type the caller cannot overrule: the boundary is in it }
    BodyTypeFixed: Boolean;
  public
    Method: string;
    Url: string;
    /// <summary>If Host, Connection, Accept-Encoding, User-Agent or Content-Type are here, those values are sent.
    /// Content-Length and Transfer-Encoding are always decided by the layer.</summary>
    Headers: THttpHeaders;
    /// <summary>Cookies sent only with this request. Values are sent percent-encoded.</summary>
    Cookies: TNameValues;
    /// <summary>Limit (milliseconds). Negative means the client's value, 0 means none.</summary>
    ConnectMs: Integer;
    QuietMs: Integer;
    TotalMs: Integer;
    /// <summary>Limit of the response body. Negative means the client's value when collecting in memory and none when
/// streaming. 0 is none.</summary>
    MaxBodyBytes: Int64;
    /// <summary>Stream to write the body to. It is emptied when the body starts, and its position is reset to 0 when it
/// ends. It must stay alive until the end.</summary>
    Target: TStream;
    OnHead: THeadEvent;
    OnData: TDataEvent;
    OnProgress: TProgressEvent;
    OnSendProgress: TProgressEvent;
    class function Make(const AMethod, AUrl: string): TClientRequest; static;
    procedure SetBytes(const ABytes: TBytes; const AContentType: string = '');
    /// <summary>Text as UTF-8.</summary>
    procedure SetText(const AText: string; const AContentType: string = 'text/plain; charset=utf-8');
    /// <summary>To the query for GET and HEAD, otherwise as an application/x-www-form-urlencoded body.</summary>
    procedure SetForm(const AFields: TNameValues);
    /// <summary>From the current position of the stream. To the end if ASize is negative. With AOwned it is freed when the
/// request ends.</summary>
    procedure SetStream(AStream: TStream; AOwned: Boolean = False; const AContentType: string = '';
      ASize: Int64 = -1);
    /// <summary>A file. Opened when the request is launched. If no type is given, it is decided by the extension.</summary>
    procedure SetFile(const AFileName: string; const AContentType: string = '');
    procedure SetMultipart(AStream: TMultipartStream; AOwned: Boolean = True);
    /// <summary>A body of unknown length: each piece goes out as one chunk. It cannot be resent.</summary>
    procedure SetPieces(const ASource: TPieceSource; const AContentType: string = '');
  end;

  /// <summary>Handle of a launched request. Copy it like a value. May be called even after the request ended or the
/// client is gone.</summary>
  THttpCall = record
  strict private
    FCell: Pointer;
    FGeneration: Int64;
  private
    class function Make(ACell: Pointer; AGeneration: Int64): THttpCall; static;
  public
    /// <summary>Gives up at any stage. The end arrives once with nfCancelled. False if it had already ended.</summary>
    function Cancel: Boolean;
    function IsActive: Boolean;
  end;

  /// <summary>Basis for trusting the server. The default is the OS store.</summary>
  TClientTlsSettings = record
    /// <summary>Additional certificate authorities to trust (PEM).</summary>
    ExtraAuthorities: string;
    /// <summary>If not empty, the peer is not verified. Write the reason here.</summary>
    AcceptAnyPeerReason: string;
  end;

  /// <summary>Called for each https connection: creates one protocol that does TLS with this host (without brackets) as
/// the peer.</summary>
  TTlsProtocolFactory = reference to function(const AHost: string; const ASettings: TClientTlsSettings): TNetProtocol;
  /// <summary>Hands the job of reporting the end to another thread. A job received must be done exactly once. It is not
  /// called when the program is ending, and jobs received but not yet done are taken back by the library and done on
  /// its own threads (if the receiver calls them later, nothing happens).</summary>
  TDeliverEvent = reference to procedure(const AWork: TProc);

  { what new connections are made with. Never changed once made, so that it can be read without a lock }
  TClientRoute = class
  public
    Number: Integer;
    Proxy: TProxySettings;
    Tls: TClientTlsSettings;
    TlsFactory: TTlsProtocolFactory;
  end;

  THttpClient = class
  strict private
    type
      { an event of the pool has to be a record that begins with the target }
      PTimer = ^TTimer;
      TTimer = record
        Target: TPoolTarget;
        Client: THttpClient;
        Node: TDeadlineNode;
      end;
      PFarewell = ^TFarewell;
      TFarewell = record
        Target: TPoolTarget;
        Client: THttpClient;
      end;
    class var
      FDefaultProxy: TProxySettings;
      FDefaultTlsFactory: TTlsProtocolFactory;
    var
      FLock: TCriticalSection;
      FLinks: TLinkGroup;
      FJar: TCookieJar;
      FRoutes: TObjectList<TClientRoute>;
      FRoute: TClientRoute;
      { by the id of the link, and by scheme, host, port and route }
      FConnections: TDictionary<Int64, TObject>;
      FOrigins: TObjectDictionary<string, TObject>;
      FFirstCall: TObject;
      FSerial: Int64;
      FTimer: TTimer;
      FTimerDue: Int64;
      FClosing: Boolean;
      FClosingReason: TNetError;
      FFarewell: TFarewell;
      FLeaving: Integer;
      FConnectMs: Integer;
      FQuietMs: Integer;
      FTotalMs: Integer;
      FIdleMs: Integer;
      FMaxPerHost: Integer;
      FMaxWaiting: Integer;
      FMaxBodyBytes: Int64;
      FFollowRedirects: Boolean;
      FMaxRedirects: Integer;
      FAllowInsecureRedirect: Boolean;
      FReuseConnections: Boolean;
      FUseCookies: Boolean;
      FUserAgent: string;
      FDeliver: TDeliverEvent;
      FFirstDelivery: TObject;
    class procedure TimerFired(AOwner: Pointer; const AEvent: TBackendEvent); static;
    class procedure JobPosted(AOwner: Pointer; const AEvent: TBackendEvent); static;
    class procedure RunDone(ACall: TObject); static;
    class procedure FarewellPosted(AOwner: Pointer; const AEvent: TBackendEvent); static;
    procedure Shut(const AReason: TNetError);
    procedure ProgramEnds;
    procedure ListDelivery(ADelivery: TObject);
    procedure UnlistDelivery(ADelivery: TObject);
    class procedure RunDelivery(ADelivery: TObject); static;
    class procedure RefusedPosted(AOwner: Pointer; const AEvent: TBackendEvent); static;
    procedure Refuse(const ADone: TReplyEvent);
    procedure ChangeRoute(const AProxy: TProxySettings; const ATls: TClientTlsSettings;
      const AFactory: TTlsProtocolFactory);
    function GetProxy: TProxySettings;
    procedure SetProxy(const AValue: TProxySettings);
    function GetTls: TClientTlsSettings;
    procedure SetTls(const AValue: TClientTlsSettings);
    function GetTlsFactory: TTlsProtocolFactory;
    procedure SetTlsFactory(const AValue: TTlsProtocolFactory);
    { with the lock held }
    procedure ArmTimer(ADueAt: Int64);
    procedure ServeWaiting(AOrigin: TObject; var ASteps);
    procedure StartDial(AOrigin: TObject; var ASteps);
    procedure Attach(ACall, AConnection: TObject; var ASteps);
    procedure Leave(AConnection: TObject; AGracefully: Boolean; var ASteps);
    procedure EndCall(ACall: TObject; const AFailure: TNetError; var ASteps);
    procedure Doom(ACall: TObject; const AReason: TNetError; var ASteps);
    procedure DoomAll(const AReason: TNetError; var ASteps);
    procedure DialFailed(AConnection: TObject; const AError: TNetError; var ASteps);
    procedure DropOrigin(AOrigin: TObject);
    { without it }
    procedure RunSteps(var ASteps);
    procedure Dial(AConnection: TObject);
    function BuildStack(AConnection: TObject): TNetProtocol;
    procedure Conclude(ACall: TObject);
    procedure Prepare(ACall: TObject);
    procedure Enqueue(ACall: TObject);
    procedure Sweep;
    function StartCall(const ARequest: TClientRequest; const ADone: TReplyEvent; AWaiter: TObject): THttpCall;
    { in the notice lane of a link }
    procedure LinkNotice(ALink: TNetLink; ANotice: TNetNotice);
    procedure LinkWritable(ALink: TNetLink);
    procedure LinkEnded(ALink: TNetLink; const AError: TNetError);
    procedure LinkFailed(ALink: TNetLink; const AError: TNetError);
    procedure ConnectionReady(AConnection: TObject);
    procedure TakeAnswer(AConnection: TObject; ANotice: TNetNotice);
    procedure FinishExchange(AConnection, ACall: TObject; AReusable: Boolean);
    procedure FailOnLink(AConnection, ACall: TObject; const AError: TNetError);
    procedure Pump(AConnection: TObject);
    procedure WentQuiet(AConnection: TObject; const AMadeAt: Int64);
    procedure IdleOver(AConnection: TObject);
  private
    procedure CancelCall(ACall: TObject);
    procedure PlanRedirect(ACall: TObject);
  public
    /// <param name="APool">If nil, the pool the process shares.</param>
    constructor Create(APool: TNetPool = nil);
    procedure BeforeDestruction; override;
    /// <summary>Cancels everything and returns after all end reports have run. Calling it inside code this client called
    /// raises (use FreeLater there). Inside another client's code it is fine.</summary>
    destructor Destroy; override;
    /// <summary>A Free that can be called anywhere, even inside code this client called. It accepts no new requests (Start
    /// raises), cancels everything and returns at once. It frees itself once all end reports have run. Do not use the
    /// object after calling. If you gave a separate pool, that pool must exist until then.</summary>
    procedure FreeLater;
    /// <summary>Number of clients (process-wide) not yet freed after FreeLater. When the program ends, they are waited for
    /// up to 1 second.</summary>
    class function LeavingCount: Integer; static;

    /// <summary>Launches a request and returns at once. A bad request also arrives as the Failure of ADone, not as an
/// exception.</summary>
    function Start(const ARequest: TClientRequest; const ADone: TReplyEvent = nil): THttpCall;
    /// <summary>Waits until the end. May be called inside end-report code. Inside events such as OnHead and OnData and
    /// inside code reading the body, that connection waits for the event, so another connection is needed: if all
    /// connections allowed to the same server (MaxPerHost) are waiting like that, it ends at once with nfBusy. Launching
    /// Start there and waiting on your own is not detected and lasts until the time limit.</summary>
    function Send(const ARequest: TClientRequest): TClientReply;
    function Get(const AUrl: string): TClientReply;
    function Post(const AUrl: string; const ABody: TBytes; const AContentType: string): TClientReply;
    /// <summary>Cancels all requests (including queued ones) and closes idle connections. Does not wait. It can still be
/// used afterwards.</summary>
    procedure CancelAll;
    /// <summary>Closes only idle connections.</summary>
    procedure CloseIdle;
    /// <summary>Number of connections at that moment (including connecting and idle ones).</summary>
    function ConnectionCount: Integer;

    /// <summary>Limit (milliseconds, 0 is none). Applies from the next request. ConnectMs covers name resolution through
/// TLS (default 15 seconds).</summary>
    property ConnectMs: Integer read FConnectMs write FConnectMs;
    /// <summary>Time with nothing exchanged (default 120 seconds). Also measured separately in the queue waiting for a
/// connection.</summary>
    property QuietMs: Integer read FQuietMs write FQuietMs;
    /// <summary>The whole request, including redirects (default none).</summary>
    property TotalMs: Integer read FTotalMs write FTotalMs;
    /// <summary>How long an idle connection is kept (default 10 seconds).</summary>
    property IdleMs: Integer read FIdleMs write FIdleMs;
    /// <summary>Connections per server (default 8, 0 is none) and queue length (default 1,000; beyond it nfBusy).</summary>
    property MaxPerHost: Integer read FMaxPerHost write FMaxPerHost;
    property MaxWaiting: Integer read FMaxWaiting write FMaxWaiting;
    /// <summary>Limit of a response body collected in memory, by decompressed size (default 256 MiB).</summary>
    property MaxBodyBytes: Int64 read FMaxBodyBytes write FMaxBodyBytes;
    property FollowRedirects: Boolean read FFollowRedirects write FFollowRedirects;
    /// <summary>Default 10. When used up, the last 3xx is passed on.</summary>
    property MaxRedirects: Integer read FMaxRedirects write FMaxRedirects;
    /// <summary>Whether redirects from https to http are followed (default no).</summary>
    property AllowInsecureRedirect: Boolean read FAllowInsecureRedirect write FAllowInsecureRedirect;
    property ReuseConnections: Boolean read FReuseConnections write FReuseConnections;
    /// <summary>Whether a cookie jar is used (default no).</summary>
    property UseCookies: Boolean read FUseCookies write FUseCookies;
    property Cookies: TCookieJar read FJar;
    /// <summary>Default of User-Agent. If empty, it is not sent.</summary>
    property UserAgent: string read FUserAgent write FUserAgent;
    /// <summary>Where the end is reported. If nil, the pool's threads. Set it before launching requests.</summary>
    property Deliver: TDeliverEvent read FDeliver write FDeliver;
    /// <summary>Changing the three below closes idle connections and uses new connections from the next request.</summary>
    property Proxy: TProxySettings read GetProxy write SetProxy;
    property Tls: TClientTlsSettings read GetTls write SetTls;
    property TlsFactory: TTlsProtocolFactory read GetTlsFactory write SetTlsFactory;

    /// <summary>Values inherited by newly created clients. Set them when the program starts.</summary>
    class property DefaultProxy: TProxySettings read FDefaultProxy write FDefaultProxy;
    class property DefaultTlsFactory: TTlsProtocolFactory read FDefaultTlsFactory write FDefaultTlsFactory;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Http.Wire,
  Net.Http.Coding,
  Net.Http.Follow;
{$ENDREGION}

const
  { a body up to this goes out together with the head }
  SmallBody = 64 * 1024;
  { what one turn of the lane sends of a body before other links get the thread }
  PumpTurn = 256 * 1024;
  { body of a followed redirect that is read to keep the connection }
  MaxDiscarded = 1024 * 1024;
  { a notice this much older than its handling says nothing about the peer: the handler was busy }
  StaleMs = 200;
  { what consumers look for at the beginning of the text }
  TimeoutText = '408 Request Timeout: ';
  EndingText = 'the program is ending';

type
  TOrigin = class;
  TConnection = class;
  TWaiter = class;
  TDelivery = class;

  { ends the call with this error from inside its handling }
  ECallFailure = class(Exception)
  public
    Error: TNetError;
    constructor CreateOf(AKind: TNetFailure; const AText: string);
  end;

  TCallState = (csPreparing, csWaiting, csOnLink, csDone);

  { a call from Start to its end, over all hops. Whoever moves its state owns it: the starting thread while it
    prepares, the line (FLock) while it waits, the lane of its connection while it is there }
  TCall = class
  public
    Job: record
      Target: TPoolTarget;
      Call: TCall;
    end;
    Client: THttpClient;
    Cell: Pointer;
    Request: TClientRequest;
    Done: TReplyEvent;
    Waiter: TWaiter;

    { guarded by the lock of the client }
    State: TCallState;
    Previous: TCall;
    Next: TCall;
    WaitPrevious: TCall;
    WaitNext: TCall;
    Origin: TOrigin;
    Connection: TConnection;
    WaitDue: Int64;
    TotalDue: Int64;
    Reason: TNetError;
    Doomed: Boolean;
    Serial: Int64;
    FreshOnly: Boolean;
    Repeated: Boolean;
    { a Send inside an event of this connection, and whether the line it is in counts it as such }
    Within: TConnection;
    Nested: Boolean;

    { this hop }
    Route: TClientRoute;
    Url: TUrlParts;
    Method: string;
    Headers: THttpHeaders;
    Cookies: TNameValues;
    Body: TRequestBody;
    HasBody: Boolean;
    FirstBytes: TBytes;
    WantsClose: Boolean;
    ViaProxy: Boolean;
    { the rest of the body: a piece that found no room, and whether anything is left }
    Piece: TBytes;
    Pumped: Boolean;
    PumpDone: Boolean;

    { the answer }
    Reply: TClientReply;
    Follows: Boolean;
    NextUrl: TUrlParts;
    NextMethod: string;
    KeepsBody: Boolean;
    Decoder: TContentDecoder;
    BodyUse: TBodyUse;
    MaxBytes: Int64;
    Total: Int64;
    Taken: Int64;
    Used: Integer;
    TargetTouched: Boolean;
    { the event of the user that is running, for the text of its exception }
    InEvent: string;
    constructor Create(AClient: THttpClient; const ARequest: TClientRequest);
    destructor Destroy; override;
    procedure MakeBody;
    procedure ForgetAnswer;
    procedure TakeHead(const AHead: TWireHead);
    procedure TakeData(const AData: TBytes);
    procedure Hand(AData: PByte; ACount: Integer; const AWhole: TBytes);
    procedure FinishBody;
    { an exception while the answer was taken, or a body sent }
    function Fault(AException: Exception; AKind: TNetFailure; const APrefix: string): TNetError;
    { to the address the answer named }
    procedure Hop;
  end;

  TConnectionState = (nsDialing, nsIdle, nsBusy, nsLeaving);

  TConnection = class(TExchangeLine)
  public
    Origin: TOrigin;
    Link: TNetLink;
    State: TConnectionState;
    Counted: Boolean;
    { it has been without a request, after an answer or because nobody wanted it when it was ready: the server may have
      closed it in the meantime }
    Rested: Boolean;
    Call: TCall;
    ConnectMs: Integer;
    { bytes on the way after the last sending }
    LastPending: Integer;
  end;

  { one server by one route }
  TOrigin = class
  public
    Key: string;
    Url: TUrlParts;
    Route: TClientRoute;
    ViaProxy: Boolean;
    FirstWaiting: TCall;
    LastWaiting: TCall;
    WaitCount: Integer;
    { of them those whose sender keeps a connection to this same server from going on }
    NestedCount: Integer;
    { the last one is taken first: the others can end by age }
    Idle: TList<TConnection>;
    { connections within the limit, those of them that are not ready, and all objects }
    Count: Integer;
    Dialing: Integer;
    Objects: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Append(ACall: TCall);
    procedure Prepend(ACall: TCall);
    procedure Remove(ACall: TCall);
    procedure Entered(ACall: TCall);
    function TakeIdle(AFreshOnly: Boolean): TConnection;
  end;

  { for a thread in Send. Never freed: the one that sets the event may still be inside it when the waiter goes on }
  { the end of a call that was given to Deliver. The thread it was meant for may run no more when the program ends: then
    the client takes it back. One of the two runs it }
  TDelivery = class
  strict private
    FTaken: Integer;
    FHolders: Integer;
  public
    Call: TCall;
    { guarded by the lock of the client }
    Listed: Boolean;
    Previous: TDelivery;
    Next: TDelivery;
    constructor Create(ACall: TCall);
    function Take: Boolean;
    procedure Drop;
  end;

  TWaiter = class
  public
    Event: TEvent;
    Reply: TClientReply;
    NextFree: TWaiter;
    class function Take: TWaiter; static;
    procedure GiveBack;
  end;

  { what a handle points to. Never freed }
  PCallCell = ^TCallCell;
  TCallCell = record
    Lock: TCriticalSection;
    Generation: Int64;
    Call: TCall;
    NextFree: PCallCell;
  end;

  TStepKind = (skSend, skClose, skAbort, skDial, skConclude);
  TStep = record
    Kind: TStepKind;
    Link: TNetLink;
    Bytes: TBytes;
    Code: Integer;
    Item: TObject;
  end;
  TSteps = TArray<TStep>;

  PCallbackFrame = ^TCallbackFrame;
  TCallbackFrame = record
    Client: THttpClient;
    Outer: PCallbackFrame;
  end;

var
  { cells and waiters that are not in use }
  SpareLock: TCriticalSection;
  SpareCells: PCallCell;
  SpareWaiters: TWaiter;
  LastGeneration: Int64;
  { clients after FreeLater that are still there }
  Leaving: Integer;

threadvar
  { the connection whose event runs on this thread }
  LaneConnection: TConnection;
  { the clients whose ends are being told on this thread }
  CallbackFrame: PCallbackFrame;

procedure AddStep(var ASteps; AKind: TStepKind; const ALink: TNetLink; AItem: TObject; const ABytes: TBytes = nil;
  ACode: Integer = 0);
var
  Steps: TSteps absolute ASteps;
begin
  var Place := Length(Steps);
  SetLength(Steps, Place + 1);
  Steps[Place].Kind := AKind;
  Steps[Place].Link := ALink;
  Steps[Place].Item := AItem;
  Steps[Place].Bytes := ABytes;
  Steps[Place].Code := ACode;
end;

function PlainHost(const AHost: string): string;
begin
  Result := AHost;
  if (Length(Result) > 2) and (Result[1] = '[') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

{ the reader gives one letter for each byte }
function HeaderText(const ARaw: string): string;
var
  Bytes: TBytes;
begin
  var Plain := True;
  for var I := 1 to Length(ARaw) do
    if Ord(ARaw[I]) > 127 then
    begin
      Plain := False;
      Break;
    end;
  if Plain then
    Exit(ARaw);

  SetLength(Bytes, Length(ARaw));
  for var I := 1 to Length(ARaw) do
    Bytes[I - 1] := Byte(Ord(ARaw[I]));
  Result := Utf8ToText(@Bytes[0], Length(Bytes));
  if Pos(#$FFFD, Result) > 0 then
    Result := ARaw;
end;

{ ECallFailure }

constructor ECallFailure.CreateOf(AKind: TNetFailure; const AText: string);
begin
  inherited Create(AText);
  Error := TNetError.Make(AKind, AText);
end;

{ an exception on the way of a call, as its failure }
function FailureOf(AException: Exception; AKind: TNetFailure; const APrefix: string): TNetError;
begin
  Result := if AException is ECallFailure then ECallFailure(AException).Error
    else TNetError.Make(AKind, APrefix + AException.Message);
end;

{ TClientReply }

function TClientReply.Ok: Boolean;
begin
  Result := Failure.Ok and (StatusCode div 100 = 2);
end;

function TClientReply.Header(const AName: string): string;
begin
  Result := Headers[AName];
end;

function TClientReply.Text: string;
var
  Name: string;
begin
  if Body = nil then
    Exit('');

  if TryGetParameter(Header('Content-Type'), 'charset', Name) and (Name <> '') and not SameAsciiText(Name, 'utf-8')
    and not SameAsciiText(Name, 'utf8') then
  begin
    if SameAsciiText(Name, 'iso-8859-1') or SameAsciiText(Name, 'us-ascii') then
      Exit(Latin1ToText(@Body[0], Length(Body)));
    {$IFDEF MSWINDOWS}
    try
      var Encoding := TEncoding.GetEncoding(Name);
      try
        Exit(Encoding.GetString(Body));
      finally
        if not TEncoding.IsStandardEncoding(Encoding) then
          Encoding.Free;
      end;
    except
      { a name nobody knows, or bytes it cannot read }
      on Exception do;
    end;
    {$ELSE}
    var Converted: string;
    if TryDecodeCharset(Name, Body, Converted) then
      Exit(Converted);
    {$ENDIF}
  end;

  var Start := 0;
  if (Length(Body) >= 3) and (Body[0] = $EF) and (Body[1] = $BB) and (Body[2] = $BF) then
    Start := 3;
  Result := if Length(Body) > Start then Utf8ToText(@Body[Start], Length(Body) - Start) else '';
end;

{ TClientRequest }

class function TClientRequest.Make(const AMethod, AUrl: string): TClientRequest;
begin
  Result := Default(TClientRequest);
  Result.Method := AMethod;
  Result.Url := AUrl;
  Result.ConnectMs := -1;
  Result.QuietMs := -1;
  Result.TotalMs := -1;
  Result.MaxBodyBytes := -1;
end;

procedure TClientRequest.SetBytes(const ABytes: TBytes; const AContentType: string);
begin
  BodyKind := bkBytes;
  BodyBytes := ABytes;
  BodyType := AContentType;
  BodyTypeFixed := False;
end;

procedure TClientRequest.SetText(const AText, AContentType: string);
begin
  SetBytes(TextToUtf8(AText), AContentType);
end;

procedure TClientRequest.SetForm(const AFields: TNameValues);
begin
  BodyKind := bkForm;
  BodyForm := AFields;
  BodyType := 'application/x-www-form-urlencoded';
  BodyTypeFixed := False;
end;

procedure TClientRequest.SetStream(AStream: TStream; AOwned: Boolean; const AContentType: string; ASize: Int64);
begin
  BodyKind := bkStream;
  BodyStream := AStream;
  BodyOwned := AOwned;
  BodySize := ASize;
  BodyType := AContentType;
  BodyTypeFixed := False;
end;

procedure TClientRequest.SetFile(const AFileName, AContentType: string);
begin
  BodyKind := bkFile;
  BodyFile := AFileName;
  BodyType := if AContentType <> '' then AContentType else MediaTypeOfFile(AFileName);
  BodyTypeFixed := False;
end;

procedure TClientRequest.SetMultipart(AStream: TMultipartStream; AOwned: Boolean);
begin
  SetStream(AStream, AOwned, AStream.ContentType);
  BodyTypeFixed := True;
end;

procedure TClientRequest.SetPieces(const ASource: TPieceSource; const AContentType: string);
begin
  BodyKind := bkPieces;
  BodySource := ASource;
  BodyType := AContentType;
  BodyTypeFixed := False;
end;

{ TDelivery }

constructor TDelivery.Create(ACall: TCall);
begin
  inherited Create;
  Call := ACall;
  { the work that was handed over, and the list of the client }
  FHolders := 2;
end;

function TDelivery.Take: Boolean;
begin
  Result := TInterlocked.Exchange(FTaken, 1) = 0;
end;

procedure TDelivery.Drop;
begin
  if TInterlocked.Decrement(FHolders) = 0 then
    Free;
end;

{ TWaiter }

class function TWaiter.Take: TWaiter;
begin
  SpareLock.Enter;
  Result := SpareWaiters;
  if Result <> nil then
    SpareWaiters := Result.NextFree;
  SpareLock.Leave;
  if Result = nil then
  begin
    Result := TWaiter.Create;
    Result.Event := TEvent.Create(nil, False, False, '');
  end;
end;

procedure TWaiter.GiveBack;
begin
  Reply := Default(TClientReply);
  SpareLock.Enter;
  NextFree := SpareWaiters;
  SpareWaiters := Self;
  SpareLock.Leave;
end;

{ cells }

function TakeCell(ACall: TCall): PCallCell;
begin
  SpareLock.Enter;
  Result := SpareCells;
  if Result <> nil then
    SpareCells := Result.NextFree;
  Inc(LastGeneration);
  var Generation := LastGeneration;
  SpareLock.Leave;
  if Result = nil then
  begin
    New(Result);
    Result^ := Default(TCallCell);
    Result.Lock := TCriticalSection.Create;
  end;

  Result.Lock.Enter;
  Result.Generation := Generation;
  Result.Call := ACall;
  Result.Lock.Leave;
end;

procedure GiveCellBack(ACell: PCallCell);
begin
  { waits for a Cancel that is looking at the call }
  ACell.Lock.Enter;
  ACell.Generation := 0;
  ACell.Call := nil;
  ACell.Lock.Leave;
  SpareLock.Enter;
  ACell.NextFree := SpareCells;
  SpareCells := ACell;
  SpareLock.Leave;
end;

{ THttpCall }

class function THttpCall.Make(ACell: Pointer; AGeneration: Int64): THttpCall;
begin
  Result.FCell := ACell;
  Result.FGeneration := AGeneration;
end;

function THttpCall.Cancel: Boolean;
begin
  Result := False;
  var Cell := PCallCell(FCell);
  if Cell = nil then
    Exit;
  Cell.Lock.Enter;
  try
    { the call cannot go away, nor its client, while the cell is held }
    Result := (Cell.Generation = FGeneration) and (Cell.Call <> nil);
    if Result then
      Cell.Call.Client.CancelCall(Cell.Call);
  finally
    Cell.Lock.Leave;
  end;
end;

function THttpCall.IsActive: Boolean;
begin
  Result := False;
  var Cell := PCallCell(FCell);
  if Cell = nil then
    Exit;
  Cell.Lock.Enter;
  Result := (Cell.Generation = FGeneration) and (Cell.Call <> nil);
  Cell.Lock.Leave;
end;

{ TOrigin }

constructor TOrigin.Create;
begin
  inherited Create;
  Idle := TList<TConnection>.Create;
end;

destructor TOrigin.Destroy;
begin
  Idle.Free;
  inherited;
end;

procedure TOrigin.Append(ACall: TCall);
begin
  ACall.WaitPrevious := LastWaiting;
  ACall.WaitNext := nil;
  if LastWaiting <> nil then
    LastWaiting.WaitNext := ACall
  else
    FirstWaiting := ACall;
  LastWaiting := ACall;
  Entered(ACall);
end;

procedure TOrigin.Entered(ACall: TCall);
begin
  Inc(WaitCount);
  ACall.State := csWaiting;
  ACall.Nested := (ACall.Within <> nil) and (ACall.Within.Origin = Self);
  if ACall.Nested then
    Inc(NestedCount);
end;

procedure TOrigin.Prepend(ACall: TCall);
begin
  ACall.WaitPrevious := nil;
  ACall.WaitNext := FirstWaiting;
  if FirstWaiting <> nil then
    FirstWaiting.WaitPrevious := ACall
  else
    LastWaiting := ACall;
  FirstWaiting := ACall;
  Entered(ACall);
end;

procedure TOrigin.Remove(ACall: TCall);
begin
  if ACall.WaitPrevious <> nil then
    ACall.WaitPrevious.WaitNext := ACall.WaitNext
  else
    FirstWaiting := ACall.WaitNext;
  if ACall.WaitNext <> nil then
    ACall.WaitNext.WaitPrevious := ACall.WaitPrevious
  else
    LastWaiting := ACall.WaitPrevious;
  ACall.WaitPrevious := nil;
  ACall.WaitNext := nil;
  ACall.WaitDue := 0;
  Dec(WaitCount);
  if ACall.Nested then
    Dec(NestedCount);
  ACall.Nested := False;
end;

function TOrigin.TakeIdle(AFreshOnly: Boolean): TConnection;
begin
  for var I := Idle.Count - 1 downto 0 do
    if not (AFreshOnly and Idle[I].Rested) then
    begin
      Result := Idle[I];
      Idle.Delete(I);
      Exit;
    end;
  Result := nil;
end;

{ TCall }

constructor TCall.Create(AClient: THttpClient; const ARequest: TClientRequest);
begin
  inherited Create;
  Client := AClient;
  Request := ARequest;
  Method := ARequest.Method;
  Headers := ARequest.Headers;
  Cookies := ARequest.Cookies;
  Job.Call := Self;
end;

destructor TCall.Destroy;
begin
  Decoder.Free;
  Body.Free;
  { a body that was never made of it }
  if Request.BodyOwned then
    Request.BodyStream.Free;
  inherited;
end;

procedure TCall.MakeBody;
begin
  case Request.BodyKind of
    bkBytes:
      if Request.BodyBytes <> nil then
        Body := TRequestBody.Create(Request.BodyBytes);
    bkForm:
      if Request.BodyForm.Count > 0 then
        if (Method = 'GET') or (Method = 'HEAD') then
        begin
          var Joint := '?';
          if Pos('?', Url.Target) > 0 then
            Joint := if CharInSet(Url.Target[Length(Url.Target)], ['?', '&']) then '' else '&';
          Url.Target := Url.Target + Joint + BuildQuery(Request.BodyForm);
        end
        else
          Body := TRequestBody.Create(TextToUtf8(BuildQuery(Request.BodyForm)));
    bkStream:
      begin
        var Owned := Request.BodyOwned;
        Request.BodyOwned := False;
        Body := TRequestBody.Create(Request.BodyStream, Owned, Request.BodySize);
      end;
    bkFile:
      Body := TRequestBody.Create(TFileStream.Create(Request.BodyFile, fmOpenRead or fmShareDenyWrite), True);
    bkPieces:
      Body := TRequestBody.Create(Request.BodySource);
  end;
  if (Body <> nil) and (Body.Size = 0) then
    FreeAndNil(Body);
end;

procedure TCall.ForgetAnswer;
begin
  Reply := Default(TClientReply);
  Follows := False;
  FreeAndNil(Decoder);
  Taken := 0;
  Used := 0;
end;

procedure TCall.TakeHead(const AHead: TWireHead);
var
  Fields: TArray<TNameValue>;
begin
  Reply.StatusCode := AHead.StatusCode;
  Reply.Reason := HeaderText(AHead.Reason);
  Fields := AHead.Headers.ToArray;
  for var I := 0 to High(Fields) do
    Fields[I].Value := HeaderText(Fields[I].Value);
  Reply.Headers := THttpHeaders.Wrap(Fields);
  Reply.Url := UrlText(Url);

  Client.PlanRedirect(Self);
  Total := if AHead.Body = wbSized then AHead.ContentLength else -1;
  if Follows or (AHead.Body = wbNone) or (Total = 0) then
    Exit;

  var Streamed := (Request.Target <> nil) or Assigned(Request.OnData);
  BodyUse := if Streamed then buDeliver else buCollect;
  MaxBytes := Request.MaxBodyBytes;
  if MaxBytes < 0 then
    MaxBytes := if Streamed then 0 else Client.MaxBodyBytes;
  if Assigned(Request.OnHead) then
  begin
    InEvent := 'OnHead';
    Request.OnHead(Reply, BodyUse, MaxBytes);
    InEvent := '';
  end;
  if BodyUse = buStop then
    raise ECallFailure.CreateOf(nfCancelled, 'stopped by the receiver');
  { sent to memory after all, and nobody set a limit }
  if Streamed and (BodyUse = buCollect) and (MaxBytes = 0) and (Request.MaxBodyBytes < 0) then
    MaxBytes := Client.MaxBodyBytes;

  var Coding := Reply.Header('Content-Encoding');
  if TContentDecoder.Supports(Coding) then
    Decoder := TContentDecoder.Create(Coding, MaxBytes)
  else if (MaxBytes > 0) and (Total > MaxBytes) then
    raise ECallFailure.CreateOf(nfTooLarge, Format('the body of the answer has %d bytes, more than the %d allowed',
      [Total, MaxBytes]));
end;

procedure TCall.TakeData(const AData: TBytes);
var
  Portion: PByte;
  Count: Integer;
begin
  if Follows then
  begin
    Inc(Taken, Length(AData));
    Exit;
  end;
  if Decoder = nil then
  begin
    if (MaxBytes > 0) and (Taken + Length(AData) > MaxBytes) then
      raise ECallFailure.CreateOf(nfTooLarge, Format('the body of the answer is larger than the %d bytes allowed',
        [MaxBytes]));
    Hand(@AData[0], Length(AData), AData);
    Exit;
  end;

  Decoder.Put(@AData[0], Length(AData));
  while Decoder.Next(Portion, Count) do
    Hand(Portion, Count, nil);
  if Decoder.Failed then
    raise ECallFailure.CreateOf(Decoder.Error.Kind, Decoder.Error.Text);
end;

{ AWhole, if given, is the array the bytes are in }
procedure TCall.Hand(AData: PByte; ACount: Integer; const AWhole: TBytes);
begin
  Inc(Taken, ACount);
  var Stopped := False;
  if (BodyUse = buDeliver) and ((Request.Target <> nil) or Assigned(Request.OnData)) then
  begin
    if Request.Target <> nil then
    begin
      if not TargetTouched then
      begin
        TargetTouched := True;
        if Request.Target.Size > 0 then
          Request.Target.Size := 0;
        Request.Target.Position := 0;
      end;
      Request.Target.WriteBuffer(AData^, ACount);
    end;
    if Assigned(Request.OnData) then
    begin
      InEvent := 'OnData';
      Request.OnData(AData, ACount, Stopped);
      InEvent := '';
    end;
  end
  else if (Used = 0) and (AWhole <> nil) then
  begin
    { most answers come in one piece }
    Reply.Body := AWhole;
    Used := ACount;
  end
  else
  begin
    if Int64(Used) + ACount > MaxInt - 65536 then
      raise ECallFailure.CreateOf(nfTooLarge, 'the body of the answer does not fit into an array');
    if Used + ACount > Length(Reply.Body) then
    begin
      var Room := Int64(Used) * 2;
      if Room < Used + ACount then
        Room := Used + ACount;
      { the length is only believed so far }
      if (Decoder = nil) and (Total > Room) then
        Room := if Total < 1024 * 1024 then Total else if Room < 1024 * 1024 then 1024 * 1024 else Room;
      if Room > MaxInt - 65536 then
        Room := MaxInt - 65536;
      SetLength(Reply.Body, Integer(Room));
    end;
    Move(AData^, Reply.Body[Used], ACount);
    Inc(Used, ACount);
  end;

  if Assigned(Request.OnProgress) and not Stopped then
  begin
    InEvent := 'OnProgress';
    Request.OnProgress(Taken, Total, Stopped);
    InEvent := '';
  end;
  if Stopped then
    raise ECallFailure.CreateOf(nfCancelled, 'stopped by the receiver');
end;

procedure TCall.FinishBody;
begin
  if (Decoder <> nil) and not Decoder.Finish then
    raise ECallFailure.CreateOf(if Decoder.Failed then Decoder.Error.Kind else nfProtocol,
      if Decoder.Failed then Decoder.Error.Text else 'the compressed body of the answer is cut off');
  if Length(Reply.Body) <> Used then
    SetLength(Reply.Body, Used);
end;

function TCall.Fault(AException: Exception; AKind: TNetFailure; const APrefix: string): TNetError;
begin
  if (InEvent <> '') and not (AException is ECallFailure) then
    Result := TNetError.Make(nfCancelled, InEvent + ' raised ' + AException.ClassName + ': ' + AException.Message)
  else
    Result := FailureOf(AException, AKind, APrefix);
end;

procedure TCall.Hop;
begin
  var SameOrigin := IsSameOrigin(Url, NextUrl);
  Headers := RedirectHeaders(Headers, SameOrigin, KeepsBody);
  if not SameOrigin then
    Cookies.Clear;
  if not KeepsBody then
    FreeAndNil(Body)
  else if (Body <> nil) and not Body.Rewind then
    raise ECallFailure.CreateOf(nfInvalid, 'the body cannot be sent again');
  Method := NextMethod;
  Url := NextUrl;
  var Hops := Reply.Hops + 1;
  ForgetAnswer;
  Reply.Hops := Hops;
  Repeated := False;
  FreshOnly := False;
end;

{ THttpClient }

constructor THttpClient.Create(APool: TNetPool);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FJar := TCookieJar.Create;
  FRoutes := TObjectList<TClientRoute>.Create(True);
  FConnections := TDictionary<Int64, TObject>.Create;
  FOrigins := TObjectDictionary<string, TObject>.Create([doOwnsValues]);
  FConnectMs := 15000;
  FQuietMs := 120000;
  FIdleMs := 10000;
  FMaxPerHost := 8;
  FMaxWaiting := 1000;
  FMaxBodyBytes := 256 * 1024 * 1024;
  FFollowRedirects := True;
  FMaxRedirects := 10;
  FReuseConnections := True;
  FUserAgent := 'lumi';
  FTimer.Target.OnEvent := TimerFired;
  FTimer.Client := Self;
  FTimer.Node.Owner := @FTimer;
  FFarewell.Target.OnEvent := FarewellPosted;
  FFarewell.Client := Self;

  FLinks := TLinkGroup.Create(if APool <> nil then APool else TNetPool.Shared);
  { the times of the protocol are used instead; a body is read from its source as it goes out }
  FLinks.Options.IdleMs := 0;
  FLinks.Options.CloseMs := 2000;
  FLinks.Options.MaxPendingSend := 256 * 1024;
  { a server that refuses a large body often answers and resets at once }
  FLinks.Options.EarlyBytes := 2048;
  FLinks.OnNotice := LinkNotice;
  FLinks.OnWritable := LinkWritable;
  FLinks.OnDisconnected := LinkEnded;
  FLinks.OnConnectFailed := LinkFailed;
  FLinks.OnProgramEnd := ProgramEnds;
  ChangeRoute(FDefaultProxy, Default(TClientTlsSettings), FDefaultTlsFactory);
end;

procedure THttpClient.BeforeDestruction;
begin
  { before anything is taken apart, so that the object stays usable }
  var Frame := CallbackFrame;
  while Frame <> nil do
  begin
    if Frame.Client = Self then
      raise ENetError.Create('cannot be freed inside one of its own callbacks; call FreeLater there');
    Frame := Frame.Outer;
  end;
  if (FLinks <> nil) and FLinks.InOwnNotice then
    raise ENetError.Create('cannot be freed inside one of its own events; call FreeLater there');
  inherited;
end;

{ no more requests, and an end for those there are }
procedure THttpClient.Shut(const AReason: TNetError);
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  FClosing := True;
  FClosingReason := AReason;
  DoomAll(AReason, Steps);
  var TimerWaits := FLinks.Pool.Wheel.Cancel(@FTimer.Node);
  FLock.Leave;
  if TimerWaits then
    FLinks.Release;
  RunSteps(Steps);
end;

procedure THttpClient.FreeLater;
begin
  if TInterlocked.Exchange(FLeaving, 1) = 1 then
    Exit;
  { with a hold: the last of these steps may be the last thing that keeps the object }
  var Links := FLinks;
  TInterlocked.Increment(Leaving);
  Links.Hold;
  Shut(TNetError.Make(nfCancelled, 'the client was freed'));
  Links.StopThen(@FFarewell);
  Links.Release;
end;

class function THttpClient.LeavingCount: Integer;
begin
  Result := TInterlocked.CompareExchange(Leaving, 0, 0);
end;

class procedure THttpClient.FarewellPosted(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  try
    PFarewell(AOwner).Client.Free;
  finally
    TInterlocked.Decrement(Leaving);
  end;
end;

destructor THttpClient.Destroy;
begin
  { nil when the constructor failed }
  if FLinks <> nil then
  begin
    Shut(TNetError.Make(nfCancelled, 'the client was freed'));
    FLinks.Stop;
    FLinks.WaitIdle;
    FLinks.Free;
  end;
  FOrigins.Free;
  FConnections.Free;
  FRoutes.Free;
  FJar.Free;
  FLock.Free;
  inherited;
end;

{ settings of the connections }

procedure THttpClient.ChangeRoute(const AProxy: TProxySettings; const ATls: TClientTlsSettings;
  const AFactory: TTlsProtocolFactory);
var
  Steps: TSteps;
begin
  Steps := nil;
  var Fresh := TClientRoute.Create;
  Fresh.Proxy := AProxy;
  Fresh.Tls := ATls;
  Fresh.TlsFactory := AFactory;
  FLock.Enter;
  try
    { the old ones stay: calls under way look at them }
    Fresh.Number := FRoutes.Add(Fresh);
    FRoute := Fresh;
    for var Item in FOrigins.Values do
      while TOrigin(Item).Idle.Count > 0 do
        Leave(TOrigin(Item).Idle[0], True, Steps);
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
end;

function THttpClient.GetProxy: TProxySettings;
begin
  Result := FRoute.Proxy;
end;

procedure THttpClient.SetProxy(const AValue: TProxySettings);
begin
  if not AValue.IsSame(FRoute.Proxy) then
    ChangeRoute(AValue, FRoute.Tls, FRoute.TlsFactory);
end;

function THttpClient.GetTls: TClientTlsSettings;
begin
  Result := FRoute.Tls;
end;

procedure THttpClient.SetTls(const AValue: TClientTlsSettings);
begin
  if (AValue.ExtraAuthorities <> FRoute.Tls.ExtraAuthorities)
    or (AValue.AcceptAnyPeerReason <> FRoute.Tls.AcceptAnyPeerReason) then
    ChangeRoute(FRoute.Proxy, AValue, FRoute.TlsFactory);
end;

function THttpClient.GetTlsFactory: TTlsProtocolFactory;
begin
  Result := FRoute.TlsFactory;
end;

procedure THttpClient.SetTlsFactory(const AValue: TTlsProtocolFactory);
begin
  ChangeRoute(FRoute.Proxy, FRoute.Tls, AValue);
end;

{ with the lock held }

procedure THttpClient.ArmTimer(ADueAt: Int64);
begin
  if FClosing or ((FTimerDue <> 0) and (FTimerDue <= ADueAt)) then
    Exit;
  { a node that is not on the wheel has either never been there or its event is on the way with a hold of its own }
  if not FLinks.Pool.Wheel.Cancel(@FTimer.Node) then
    FLinks.Hold;
  FTimerDue := ADueAt;
  FLinks.Pool.Wheel.Schedule(@FTimer.Node, ADueAt, 0);
end;

procedure THttpClient.DropOrigin(AOrigin: TObject);
begin
  var Origin := TOrigin(AOrigin);
  if (Origin.Objects = 0) and (Origin.WaitCount = 0) then
    FOrigins.Remove(Origin.Key);
end;

procedure THttpClient.Leave(AConnection: TObject; AGracefully: Boolean; var ASteps);
begin
  var Connection := TConnection(AConnection);
  if Connection.State = nsIdle then
    Connection.Origin.Idle.Remove(Connection);
  Connection.State := nsLeaving;
  if AGracefully and Connection.Counted then
  begin
    { nothing is under way on it: it must not keep others waiting until the peer has closed, too }
    Connection.Counted := False;
    Dec(Connection.Origin.Count);
  end;
  AddStep(ASteps, if AGracefully then skClose else skAbort, Connection.Link, nil);
end;

procedure THttpClient.Attach(ACall, AConnection: TObject; var ASteps);
begin
  var Call := TCall(ACall);
  var Connection := TConnection(AConnection);
  Inc(FSerial);
  Call.State := csOnLink;
  Call.Serial := FSerial;
  Call.Connection := Connection;
  Connection.State := nsBusy;
  Connection.Call := Call;
  Connection.Serial := FSerial;
  Connection.Method := Call.Method;
  Connection.QuietMs := if Call.Request.QuietMs >= 0 then Call.Request.QuietMs else FQuietMs;
  Connection.IdleMs := FIdleMs;
  Connection.LastPending := 0;
  AddStep(ASteps, skSend, Connection.Link, nil, Call.FirstBytes,
    if Call.PumpDone then SendBegins else SendBegins or SendAsksMore);
end;

procedure THttpClient.StartDial(AOrigin: TObject; var ASteps);
begin
  var Origin := TOrigin(AOrigin);
  var Connection := TConnection.Create;
  Connection.Origin := Origin;
  Connection.State := nsDialing;
  Connection.Counted := True;
  Connection.IdleMs := FIdleMs;
  var Limit := Origin.LastWaiting.Request.ConnectMs;
  Connection.ConnectMs := if Limit >= 0 then Limit else FConnectMs;
  Inc(Origin.Count);
  Inc(Origin.Dialing);
  Inc(Origin.Objects);
  { until the step is done }
  FLinks.Hold;
  AddStep(ASteps, skDial, Default(TNetLink), Connection);
end;

{ gives connections to those who wait, and makes new ones }
procedure THttpClient.ServeWaiting(AOrigin: TObject; var ASteps);
begin
  var Origin := TOrigin(AOrigin);
  if FClosing then
    Exit;

  var Call := Origin.FirstWaiting;
  while (Call <> nil) and (Origin.Idle.Count > 0) do
  begin
    var Following := Call.WaitNext;
    var Connection := Origin.TakeIdle(Call.FreshOnly);
    if Connection <> nil then
    begin
      Origin.Remove(Call);
      Attach(Call, Connection, ASteps);
    end;
    Call := Following;
  end;

  while Origin.WaitCount > Origin.Dialing do
    if (FMaxPerHost <= 0) or (Origin.Count < FMaxPerHost) then
      StartDial(Origin, ASteps)
    else if Origin.Idle.Count > 0 then
      { only those that want a fresh one are left }
      Leave(Origin.Idle[0], True, ASteps)
    else
      Break;

  if not FReuseConnections or (Origin.Route <> FRoute) then
    while Origin.Idle.Count > 0 do
      Leave(Origin.Idle[0], True, ASteps);
end;

{ out of all lists. The reply is told by the step }
procedure THttpClient.EndCall(ACall: TObject; const AFailure: TNetError; var ASteps);
begin
  var Call := TCall(ACall);
  Call.State := csDone;
  Call.Connection := nil;
  if Call.Previous <> nil then
    Call.Previous.Next := Call.Next
  else
    FFirstCall := Call.Next;
  if Call.Next <> nil then
    Call.Next.Previous := Call.Previous;
  if not AFailure.Ok then
  begin
    var Hops := Call.Reply.Hops;
    Call.Reply := Default(TClientReply);
    Call.Reply.Hops := Hops;
    Call.Reply.Url := UrlText(Call.Url);
    Call.Reply.Failure := AFailure;
    if (AFailure.Kind = nfTimeout) and (Pos(TimeoutText, AFailure.Text) <> 1) then
      Call.Reply.Failure.Text := TimeoutText + AFailure.Text;
  end;
  AddStep(ASteps, skConclude, Default(TNetLink), Call);
end;

{ ends a call from outside, wherever it is }
procedure THttpClient.Doom(ACall: TObject; const AReason: TNetError; var ASteps);
begin
  var Call := TCall(ACall);
  if Call.Doomed then
    Exit;
  Call.Reason := AReason;
  Call.Doomed := True;
  case Call.State of
    csWaiting:
      begin
        Call.Origin.Remove(Call);
        DropOrigin(Call.Origin);
        EndCall(Call, AReason, ASteps);
      end;
    csOnLink:
      { its lane ends it }
      AddStep(ASteps, skAbort, Call.Connection.Link, nil);
  end;
end;

procedure THttpClient.DoomAll(const AReason: TNetError; var ASteps);
begin
  var Call := TCall(FFirstCall);
  while Call <> nil do
  begin
    var Following := Call.Next;
    Doom(Call, AReason, ASteps);
    Call := Following;
  end;
  { a waiting call that is gone may have taken its origin along }
  for var Item in FOrigins.Values do
    while TOrigin(Item).Idle.Count > 0 do
      Leave(TOrigin(Item).Idle[0], True, ASteps);
end;

procedure THttpClient.DialFailed(AConnection: TObject; const AError: TNetError; var ASteps);
var
  Failure: TNetError;
begin
  var Connection := TConnection(AConnection);
  var Origin := Connection.Origin;
  if Connection.State = nsDialing then
    Dec(Origin.Dialing);
  if Connection.Counted then
    Dec(Origin.Count);
  Dec(Origin.Objects);
  Connection.Free;

  Failure := AError;
  if Origin.ViaProxy and (Failure.Kind in [nfDns, nfRefused, nfUnreachable]) then
  begin
    Failure.Kind := nfProxy;
    Failure.Text := 'the proxy: ' + Failure.Text;
  end;
  { with nothing open the server is taken to be away: the others learn it now, not one after another }
  repeat
    var Call := Origin.FirstWaiting;
    if Call = nil then
      Break;
    Origin.Remove(Call);
    EndCall(Call, Failure, ASteps);
  until Origin.Count > Origin.Dialing;
  ServeWaiting(Origin, ASteps);
  DropOrigin(Origin);
end;

{ without the lock }

procedure THttpClient.RunSteps(var ASteps);
var
  Steps: TSteps absolute ASteps;
begin
  { only a dial and an end touch the client, and each has a hold on it: nothing here may look at Self otherwise }
  for var I := 0 to High(Steps) do
    case Steps[I].Kind of
      skSend:
        { no room, because the request before is still on its way: ended, so that this one goes on a new connection }
        if Steps[I].Link.Send(Steps[I].Bytes, Steps[I].Code) = srFull then
          Steps[I].Link.Abort;
      skClose:
        Steps[I].Link.Close;
      skAbort:
        Steps[I].Link.Abort;
      skDial:
        Dial(Steps[I].Item);
      skConclude:
        Conclude(Steps[I].Item);
    end;
end;

function THttpClient.BuildStack(AConnection: TObject): TNetProtocol;
begin
  var Connection := TConnection(AConnection);
  var Origin := Connection.Origin;
  Result := TClientExchange.Create(Connection);
  if not Origin.Url.IsSecure then
    Exit;

  var Security: TNetProtocol := nil;
  try
    if not Assigned(Origin.Route.TlsFactory) then
      raise ECallFailure.CreateOf(nfTls, 'this program has no TLS: no factory for it is set');
    Security := Origin.Route.TlsFactory(PlainHost(Origin.Url.Host), Origin.Route.Tls);
    if Security = nil then
      raise ECallFailure.CreateOf(nfTls, 'the factory for TLS gave nothing');
  except
    Result.Free;
    raise;
  end;
  if Origin.ViaProxy then
    Security.Over(TConnectTunnel.Create(Origin.Url.Host + ':' + IntToStr(Origin.Url.Port),
      Origin.Route.Proxy.Authorization));
  Result.Over(Security);
end;

procedure THttpClient.Dial(AConnection: TObject);
var
  Steps: TSteps;
  Error: TNetError;
begin
  Steps := nil;
  var Connection := TConnection(AConnection);
  var Origin := Connection.Origin;
  var Stack: TNetProtocol := nil;
  Error := TNetError.None;
  try
    Stack := BuildStack(Connection);
  except
    on E: Exception do
      Error := FailureOf(E, nfTls, '');
  end;

  if Error.Ok then
  begin
    var Host := if Origin.ViaProxy then Origin.Route.Proxy.Host else Origin.Url.Host;
    var Port := if Origin.ViaProxy then Origin.Route.Proxy.Port else Origin.Url.Port;
    { once it is begun the connection may be over and gone before Connect returns }
    FLinks.Connect(PlainHost(Host), Port, Stack, Connection.ConnectMs,
      procedure(ALink: TNetLink)
      begin
        Connection.Link := ALink;
        FLock.Enter;
        FConnections.Add(ALink.Id, Connection);
        FLock.Leave;
      end, Error);
  end;
  if not Error.Ok then
  begin
    FLock.Enter;
    DialFailed(Connection, Error, Steps);
    FLock.Leave;
    RunSteps(Steps);
  end;
  FLinks.Release;
end;

procedure THttpClient.Conclude(ACall: TObject);
begin
  var Call := TCall(ACall);
  if Call.TargetTouched then
    try
      Call.Request.Target.Position := 0;
    except
      on Exception do;
    end;
  { an owned stream is gone before the end is told }
  FreeAndNil(Call.Body);
  FreeAndNil(Call.Decoder);
  GiveCellBack(Call.Cell);

  if Call.Waiter = nil then
  begin
    Call.Job.Target.OnEvent := JobPosted;
    { past the time for the end there is no thread to take it }
    if TNetThread.IsEnding or not FLinks.Pool.Post(@Call.Job, 1) then
      RunDone(Call);
    Exit;
  end;
  var Waiter := Call.Waiter;
  var Links := FLinks;
  Waiter.Reply := Call.Reply;
  Call.Free;
  Links.Release;
  Waiter.Event.SetEvent;
end;

class procedure THttpClient.JobPosted(AOwner: Pointer; const AEvent: TBackendEvent);
type
  PJob = ^TJob;
  TJob = record
    Target: TPoolTarget;
    Call: TCall;
  end;
begin
  var Call := PJob(AOwner).Call;
  var Deliver := Call.Client.FDeliver;
  { the thread that Deliver hands to is most often the one that ends the program }
  if not Assigned(Deliver) or TNetThread.IsClosing then
  begin
    RunDone(Call);
    Exit;
  end;

  var Client := Call.Client;
  { the client stays until this is through, whoever runs the end meanwhile }
  var Links := Client.FLinks;
  Links.Hold;
  var Delivery := TDelivery.Create(Call);
  Client.ListDelivery(Delivery);
  try
    Deliver(
      procedure
      begin
        RunDelivery(Delivery);
      end);
  except
    { it did not take the work }
    on Exception do
      RunDelivery(Delivery);
  end;
  { ProgramEnds may have looked before it was in the list }
  if TNetThread.IsClosing then
    Client.ProgramEnds;
  Links.Release;
end;

procedure THttpClient.ListDelivery(ADelivery: TObject);
begin
  var Delivery := TDelivery(ADelivery);
  FLock.Enter;
  Delivery.Listed := True;
  Delivery.Next := TDelivery(FFirstDelivery);
  if Delivery.Next <> nil then
    Delivery.Next.Previous := Delivery;
  FFirstDelivery := Delivery;
  FLock.Leave;
end;

procedure THttpClient.UnlistDelivery(ADelivery: TObject);
begin
  var Delivery := TDelivery(ADelivery);
  FLock.Enter;
  var Was := Delivery.Listed;
  Delivery.Listed := False;
  if Was then
  begin
    if Delivery.Previous <> nil then
      Delivery.Previous.Next := Delivery.Next
    else
      FFirstDelivery := Delivery.Next;
    if Delivery.Next <> nil then
      Delivery.Next.Previous := Delivery.Previous;
  end;
  FLock.Leave;
  if Was then
    Delivery.Drop;
end;

{ once it is taken by the other side the client may be gone }
class procedure THttpClient.RunDelivery(ADelivery: TObject);
begin
  var Delivery := TDelivery(ADelivery);
  if Delivery.Take then
  begin
    var Call := Delivery.Call;
    Call.Client.UnlistDelivery(Delivery);
    RunDone(Call);
  end;
  Delivery.Drop;
end;

{ on a thread of the pool, while the group of the links is held }
procedure THttpClient.ProgramEnds;
begin
  Shut(TNetError.Make(nfCancelled, EndingText));
  while True do
  begin
    FLock.Enter;
    var Delivery := TDelivery(FFirstDelivery);
    { of those that are taken by now the other side takes care: it needs the lock to go on }
    while (Delivery <> nil) and not Delivery.Take do
      Delivery := Delivery.Next;
    FLock.Leave;
    if Delivery = nil then
      Break;
    var Call := Delivery.Call;
    UnlistDelivery(Delivery);
    RunDone(Call);
  end;
end;

type
  { the end of a call that was never begun, because the program ends }
  PRefused = ^TRefused;
  TRefused = record
    Target: TPoolTarget;
    Done: TReplyEvent;
    Client: THttpClient;
    { nil: nobody waits for this one }
    Links: TLinkGroup;
    Depth: Integer;
    Next: PRefused;
  end;

const
  { A handler that begins a new call whenever one ends would never come to an end. So many the end of the program waits
    for, and so many are told at all where no thread of the pool does it }
  AwaitedRefusals = 8;
  MostRefusals = 100;

threadvar
  RefusalDepth: Integer;
  { on a thread of the user: ends that wait until the one that runs has returned, so that the stack does not grow }
  RefusalRuns: Boolean;
  FirstRefused: PRefused;
  LastRefused: PRefused;

procedure RunRefused(ARefused: PRefused);
var
  Frame: TCallbackFrame;
begin
  var Reply := Default(TClientReply);
  Reply.Failure := TNetError.Make(nfCancelled, EndingText);
  Frame.Client := ARefused.Client;
  Frame.Outer := CallbackFrame;
  CallbackFrame := @Frame;
  var Outer := RefusalDepth;
  RefusalDepth := ARefused.Depth;
  try
    ARefused.Done(Reply);
  except
    { there is nobody above to take it }
    on Exception do;
  end;
  RefusalDepth := Outer;
  CallbackFrame := Frame.Outer;
  var Links := ARefused.Links;
  Dispose(ARefused);
  if Links <> nil then
    Links.Release;
end;

class procedure THttpClient.RefusedPosted(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  RunRefused(PRefused(AOwner));
end;

{ A call that comes when the program is ending. On a thread of the pool its end comes as any other, on a thread of its
  own; anywhere else inside Start, since there may be no other thread any more }
procedure THttpClient.Refuse(const ADone: TReplyEvent);
var
  Refused: PRefused;
begin
  if not Assigned(ADone) or (RefusalDepth >= MostRefusals) and ((TNetPool.Current = nil) or TNetThread.IsEnding) then
    Exit;
  New(Refused);
  Refused.Target.OnEvent := RefusedPosted;
  Refused.Done := ADone;
  Refused.Client := Self;
  Refused.Links := nil;
  Refused.Depth := RefusalDepth + 1;
  Refused.Next := nil;

  if (TNetPool.Current <> nil) and not TNetThread.IsEnding then
  begin
    if Refused.Depth <= AwaitedRefusals then
    begin
      FLinks.Hold;
      Refused.Links := FLinks;
    end;
    if not FLinks.Pool.Post(Refused, 1) then
      RunRefused(Refused);
    Exit;
  end;

  FLinks.Hold;
  Refused.Links := FLinks;
  if FirstRefused = nil then
    FirstRefused := Refused
  else
    LastRefused.Next := Refused;
  LastRefused := Refused;
  if RefusalRuns then
    Exit;
  RefusalRuns := True;
  while FirstRefused <> nil do
  begin
    var Following := FirstRefused;
    FirstRefused := Following.Next;
    RunRefused(Following);
  end;
  RefusalRuns := False;
end;

class procedure THttpClient.RunDone(ACall: TObject);
var
  Frame: TCallbackFrame;
begin
  var Call := TCall(ACall);
  var Links := Call.Client.FLinks;
  Frame.Client := Call.Client;
  Frame.Outer := CallbackFrame;
  CallbackFrame := @Frame;
  var OuterGroup := Links.EnterCall;
  try
    if Assigned(Call.Done) then
      Call.Done(Call.Reply);
  except
    { there is nobody above to take it }
    on Exception do;
  end;
  { what the callback holds is let go while the client is still there }
  Call.Free;
  TLinkGroup.LeaveCall(OuterGroup);
  CallbackFrame := Frame.Outer;
  Links.Release;
end;

{ the bytes of the head, with the body if that is small }
procedure THttpClient.Prepare(ACall: TObject);
var
  Fields: THttpHeaders;
  Piece: TBytes;
begin
  var Call := TCall(ACall);
  Call.Route := FRoute;
  Call.ViaProxy := Call.Route.Proxy.AppliesTo(Call.Url.Host);
  var ByPlainProxy := Call.ViaProxy and not Call.Url.IsSecure;

  Fields.Clear;
  if not Call.Headers.Has('Host') then
    Fields.Add('Host', Call.Url.HostHeader);
  for var I := 0 to Call.Headers.Count - 1 do
  begin
    var Field := Call.Headers.Items[I];
    if not SameAsciiText(Field.Name, 'Content-Length') and not SameAsciiText(Field.Name, 'Transfer-Encoding') then
      Fields.Add(Field.Name, Field.Value);
  end;
  if not Fields.Has('Connection') then
    Fields.Add('Connection', if FReuseConnections then 'keep-alive' else 'close');
  Call.WantsClose := HasListToken(Fields['Connection'], 'close');
  if not Fields.Has('Accept-Encoding') then
    Fields.Add('Accept-Encoding', 'gzip, deflate');
  if (FUserAgent <> '') and not Fields.Has('User-Agent') then
    Fields.Add('User-Agent', FUserAgent);

  if Call.Body <> nil then
  begin
    if Call.Request.BodyTypeFixed then
      Fields['Content-Type'] := Call.Request.BodyType
    else if not Fields.Has('Content-Type') then
      Fields.Add('Content-Type', if Call.Request.BodyType <> '' then Call.Request.BodyType
        else 'application/octet-stream');
    if Call.Body.Size >= 0 then
      Fields.Add('Content-Length', IntToStr(Call.Body.Size))
    else
      Fields.Add('Transfer-Encoding', 'chunked');
  end
  else if (Call.Method = 'POST') or (Call.Method = 'PUT') or (Call.Method = 'PATCH') then
    Fields.Add('Content-Length', '0');

  var CookieText := if FUseCookies then FJar.HeaderFor(Call.Url) else '';
  for var I := 0 to Call.Cookies.Count - 1 do
  begin
    var Cookie := Call.Cookies.Items[I];
    if CookieText <> '' then
      CookieText := CookieText + '; ';
    CookieText := CookieText + Cookie.Name + '=' + EncodeUrlText(Cookie.Value);
  end;
  if CookieText <> '' then
    Fields['Cookie'] := CookieText;
  if ByPlainProxy and (Call.Route.Proxy.Authorization <> '') then
    Fields['Proxy-Authorization'] := Call.Route.Proxy.Authorization;

  Call.FirstBytes := BuildRequestHead(Call.Method, if ByPlainProxy then UrlText(Call.Url) else Call.Url.Target, Fields);
  Call.Piece := nil;
  Call.PumpDone := (Call.Body = nil) or ((Call.Body.Size >= 0) and (Call.Body.Size <= SmallBody));
  Call.Pumped := not Call.PumpDone;
  if (Call.Body <> nil) and Call.PumpDone then
    while Call.Body.Next(Piece) do
      Call.FirstBytes := Call.FirstBytes + Piece;
end;

{ puts a call into the line of its server, or on a connection at once }
procedure THttpClient.Enqueue(ACall: TObject);
var
  Steps: TSteps;
  Failure: TNetError;
  Found: TObject;
begin
  Steps := nil;
  var Call := TCall(ACall);
  Failure := TNetError.None;
  try
    Prepare(Call);
  except
    on E: Exception do
      Failure := FailureOf(E, nfInvalid, 'the request cannot be sent: ');
  end;

  var Key := '';
  if Failure.Ok then
    Key := IntToStr(Call.Route.Number) + '|' + Call.Url.Scheme + '://' + AsciiLower(Call.Url.Host) + ':'
      + IntToStr(Call.Url.Port);
  FLock.Enter;
  try
    if Call.Doomed then
      Failure := Call.Reason
    else if FClosing then
      Failure := FClosingReason;
    if not Failure.Ok then
      EndCall(Call, Failure, Steps)
    else
    begin
      if not FOrigins.TryGetValue(Key, Found) then
      begin
        var Fresh := TOrigin.Create;
        Fresh.Key := Key;
        Fresh.Url := Call.Url;
        Fresh.Route := Call.Route;
        Fresh.ViaProxy := Call.ViaProxy;
        FOrigins.Add(Key, Fresh);
        Found := Fresh;
      end;
      var Origin := TOrigin(Found);
      Call.Origin := Origin;
      Origin.Append(Call);
      ServeWaiting(Origin, Steps);

      if Call.State = csWaiting then
        if (FMaxWaiting > 0) and (Origin.WaitCount - Origin.Dialing > FMaxWaiting) then
        begin
          Origin.Remove(Call);
          EndCall(Call, TNetError.Make(nfBusy, Format('%d requests are already waiting for this server',
            [FMaxWaiting])), Steps);
        end
        else if Call.Nested and (FMaxPerHost > 0) and (Origin.Count >= FMaxPerHost)
          and (Origin.NestedCount >= Origin.Count) then
        begin
          { each of the connections waits for an event that waits in this line }
          Origin.Remove(Call);
          EndCall(Call, TNetError.Make(nfBusy, Format('sent from an event of a request to the same server, and all %d '
            + 'connections allowed to it (MaxPerHost) wait for such events to return', [Origin.Count])), Steps);
        end
        else
        begin
          var Limit := if Call.Request.QuietMs >= 0 then Call.Request.QuietMs else FQuietMs;
          { while a connection is being made for it, the limit of the connecting counts }
          if Origin.Dialing >= Origin.WaitCount then
          begin
            var Connecting := if Call.Request.ConnectMs >= 0 then Call.Request.ConnectMs else FConnectMs;
            Limit := if (Limit = 0) or (Connecting = 0) then 0 else Limit + Connecting;
          end;
          if Limit > 0 then
          begin
            Call.WaitDue := TDeadlineWheel.Now + Limit;
            ArmTimer(Call.WaitDue);
          end;
        end;
    end;
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
end;

function THttpClient.StartCall(const ARequest: TClientRequest; const ADone: TReplyEvent; AWaiter: TObject): THttpCall;
var
  Steps: TSteps;
  Failure: TNetError;
begin
  if (AWaiter = nil) and TNetThread.Refuses then
  begin
    Refuse(ADone);
    Exit(THttpCall.Make(nil, 0));
  end;

  Steps := nil;
  var Call := TCall.Create(Self, ARequest);
  Call.Done := ADone;
  Call.Waiter := TWaiter(AWaiter);
  { stays alive while its lane is in here }
  if AWaiter <> nil then
    Call.Within := LaneConnection;
  var Cell := TakeCell(Call);
  Call.Cell := Cell;
  { the call may be over, and the cell another's, before the end of this function }
  Result := THttpCall.Make(Cell, Cell.Generation);

  FLock.Enter;
  if FClosing then
  begin
    FLock.Leave;
    GiveCellBack(Cell);
    Call.Free;
    { ProgramEnds came between the question above and the lock }
    if TNetThread.IsClosing then
    begin
      Result := THttpCall.Make(nil, 0);
      if AWaiter = nil then
        Refuse(ADone)
      else
      begin
        TWaiter(AWaiter).Reply := Default(TClientReply);
        TWaiter(AWaiter).Reply.Failure := TNetError.Make(nfCancelled, EndingText);
        TWaiter(AWaiter).Event.SetEvent;
      end;
      Exit;
    end;
    raise ENetError.Create('the client is being freed');
  end;
  FLinks.Hold;
  Call.Next := TCall(FFirstCall);
  if Call.Next <> nil then
    Call.Next.Previous := Call;
  FFirstCall := Call;
  var Limit := if ARequest.TotalMs >= 0 then ARequest.TotalMs else FTotalMs;
  if Limit > 0 then
  begin
    Call.TotalDue := TDeadlineWheel.Now + Limit;
    ArmTimer(Call.TotalDue);
  end;
  FLock.Leave;

  Failure := TNetError.None;
  try
    if not TrySplitUrl(ARequest.Url, Call.Url) then
      { without the text: it may hold a password }
      raise ECallFailure.CreateOf(nfInvalid, 'invalid URL');
    if (Call.Url.Scheme <> 'http') and (Call.Url.Scheme <> 'https') then
      raise ECallFailure.CreateOf(nfInvalid, 'unsupported scheme: ' + Call.Url.Scheme);
    Call.Url.Target := EncodeRequestTarget(Call.Url.Target);
    Call.MakeBody;
  except
    on E: Exception do
      Failure := FailureOf(E, nfInvalid, 'the body of the request cannot be read: ');
  end;
  if Failure.Ok then
    Enqueue(Call)
  else
  begin
    FLock.Enter;
    EndCall(Call, Failure, Steps);
    FLock.Leave;
    RunSteps(Steps);
  end;
end;

function THttpClient.Start(const ARequest: TClientRequest; const ADone: TReplyEvent): THttpCall;
begin
  Result := StartCall(ARequest, ADone, nil);
end;

function THttpClient.Send(const ARequest: TClientRequest): TClientReply;
begin
  Result := Default(TClientReply);
  Result.Failure := TNetError.Make(nfCancelled, EndingText);
  if TNetThread.Refuses then
    Exit;

  var Waiter := TWaiter.Take;
  var Answered := True;
  try
    StartCall(ARequest, nil, Waiter);
    { this may be a thread of the pool that has to bring the answer }
    TNetPool.BeginBlocking;
    try
      Answered := TNetThread.WaitOn(Waiter.Event);
    finally
      TNetPool.EndBlocking;
    end;
    if Answered then
      Result := Waiter.Reply;
  finally
    { otherwise a call still points at it }
    if Answered then
      Waiter.GiveBack;
  end;
end;

function THttpClient.Get(const AUrl: string): TClientReply;
begin
  Result := Send(TClientRequest.Make('GET', AUrl));
end;

function THttpClient.Post(const AUrl: string; const ABody: TBytes; const AContentType: string): TClientReply;
begin
  var Request := TClientRequest.Make('POST', AUrl);
  Request.SetBytes(ABody, AContentType);
  Result := Send(Request);
end;

procedure THttpClient.CancelCall(ACall: TObject);
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  if TCall(ACall).State <> csDone then
    Doom(ACall, TNetError.Make(nfCancelled, 'cancelled'), Steps);
  FLock.Leave;
  RunSteps(Steps);
end;

procedure THttpClient.CancelAll;
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  DoomAll(TNetError.Make(nfCancelled, 'cancelled'), Steps);
  FLock.Leave;
  RunSteps(Steps);
end;

procedure THttpClient.CloseIdle;
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  for var Item in FOrigins.Values do
    while TOrigin(Item).Idle.Count > 0 do
      Leave(TOrigin(Item).Idle[0], True, Steps);
  FLock.Leave;
  RunSteps(Steps);
end;

function THttpClient.ConnectionCount: Integer;
begin
  Result := 0;
  FLock.Enter;
  for var Item in FOrigins.Values do
    Inc(Result, TOrigin(Item).Count);
  FLock.Leave;
end;

{ the timer: one for the client, at the earliest limit of any call }

class procedure THttpClient.TimerFired(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  var Client := PTimer(AOwner).Client;
  var Links := Client.FLinks;
  Client.Sweep;
  Links.Release;
end;

procedure THttpClient.Sweep;
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  try
    if FClosing then
      Exit;
    { set again while this event was on its way }
    if FLinks.Pool.Wheel.Cancel(@FTimer.Node) then
      FLinks.Release;
    FTimerDue := 0;

    var Time := TDeadlineWheel.Now;
    var Earliest := High(Int64);
    var Call := TCall(FFirstCall);
    while Call <> nil do
    begin
      var Following := Call.Next;
      if not Call.Doomed then
        if (Call.TotalDue > 0) and (Call.TotalDue <= Time) then
          Doom(Call, TNetError.Make(nfTimeout, 'the request timed out as a whole'), Steps)
        else if (Call.State = csWaiting) and (Call.WaitDue > 0) and (Call.WaitDue <= Time) then
          Doom(Call, TNetError.Make(nfTimeout, 'timed out while waiting for a free connection'), Steps)
        else
        begin
          if (Call.TotalDue > 0) and (Call.TotalDue < Earliest) then
            Earliest := Call.TotalDue;
          if (Call.State = csWaiting) and (Call.WaitDue > 0) and (Call.WaitDue < Earliest) then
            Earliest := Call.WaitDue;
        end;
      Call := Following;
    end;
    if Earliest <> High(Int64) then
      ArmTimer(Earliest);
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
end;

{ in the notice lane of a link }

procedure THttpClient.LinkNotice(ALink: TNetLink; ANotice: TNetNotice);
begin
  var Notice := ANotice as TExchangeNotice;
  var Connection := Notice.Line;
  LaneConnection := TConnection(Connection);
  try
    case Notice.Code of
      enReady:
        ConnectionReady(Connection);
      enAnswer:
        TakeAnswer(Connection, Notice);
      enMore:
        Pump(Connection);
      enQuiet:
        WentQuiet(Connection, Notice.MadeAt);
      enIdleOver:
        IdleOver(Connection);
    end;
  finally
    LaneConnection := nil;
  end;
end;

procedure THttpClient.LinkWritable(ALink: TNetLink);
var
  Found: TObject;
begin
  FLock.Enter;
  if not FConnections.TryGetValue(ALink.Id, Found) then
    Found := nil;
  FLock.Leave;
  if Found = nil then
    Exit;
  LaneConnection := TConnection(Found);
  try
    Pump(Found);
  finally
    LaneConnection := nil;
  end;
end;

procedure THttpClient.LinkFailed(ALink: TNetLink; const AError: TNetError);
var
  Steps: TSteps;
  Found: TObject;
begin
  Steps := nil;
  FLock.Enter;
  try
    if FConnections.TryGetValue(ALink.Id, Found) then
    begin
      FConnections.Remove(ALink.Id);
      DialFailed(Found, AError, Steps);
    end;
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
end;

procedure THttpClient.ConnectionReady(AConnection: TObject);
var
  Steps: TSteps;
begin
  Steps := nil;
  var Connection := TConnection(AConnection);
  FLock.Enter;
  try
    if Connection.State <> nsDialing then
      Exit;
    Dec(Connection.Origin.Dialing);
    Connection.State := nsIdle;
    Connection.Origin.Idle.Add(Connection);
    ServeWaiting(Connection.Origin, Steps);
    { whoever it was made for has taken another one }
    if Connection.State = nsIdle then
      Connection.Rested := True;
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
end;

procedure THttpClient.LinkEnded(ALink: TNetLink; const AError: TNetError);
var
  Steps: TSteps;
  Found: TObject;
begin
  Steps := nil;
  FLock.Enter;
  if not FConnections.TryGetValue(ALink.Id, Found) then
    Found := nil
  else
  begin
    FConnections.Remove(ALink.Id);
    { from here on nobody is to be put on it }
    case TConnection(Found).State of
      nsIdle:
        TConnection(Found).Origin.Idle.Remove(TConnection(Found));
      nsDialing:
        Dec(TConnection(Found).Origin.Dialing);
    end;
    TConnection(Found).State := nsLeaving;
  end;
  FLock.Leave;
  if Found = nil then
    Exit;

  var Connection := TConnection(Found);
  var Origin := Connection.Origin;
  var Call := Connection.Call;
  { RFC 9110, 9.2.2: again if nothing of it went out, or if it does no harm and the server had probably closed the
    connection before it came }
  var Again := False;
  if (Call <> nil) and not Call.Doomed and not Call.Repeated and (Connection.Answered <> Call.Serial)
    and ((Connection.Passed <> Call.Serial) or (Connection.Rested and IsIdempotentMethod(Call.Method))) then
    try
      { a small body lies in the first bytes, wherever it came from }
      Again := not Call.Pumped or Call.Body.Rewind;
    except
      on Exception do;
    end;

  FLock.Enter;
  try
    if Connection.Counted then
      Dec(Origin.Count);
    Dec(Origin.Objects);

    if Call <> nil then
    begin
      Call.Connection := nil;
      if Call.Doomed then
        EndCall(Call, Call.Reason, Steps)
      else if Again and not FClosing then
      begin
        Call.Repeated := True;
        Call.FreshOnly := True;
        Call.Piece := nil;
        Call.PumpDone := not Call.Pumped;
        Origin.Prepend(Call);
      end
      else
        EndCall(Call, if AError.Ok then TNetError.Make(nfClosed, 'the connection was closed') else AError, Steps);
    end;
    ServeWaiting(Origin, Steps);
    DropOrigin(Origin);
  finally
    FLock.Leave;
  end;
  Connection.Free;
  RunSteps(Steps);
end;

procedure THttpClient.FailOnLink(AConnection, ACall: TObject; const AError: TNetError);
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  Doom(ACall, AError, Steps);
  FLock.Leave;
  RunSteps(Steps);
end;

procedure THttpClient.TakeAnswer(AConnection: TObject; ANotice: TNetNotice);
begin
  var Connection := TConnection(AConnection);
  var Notice := ANotice as TAnswerNotice;
  var Call := Connection.Call;
  if (Call = nil) or (Call.Serial <> Notice.Serial) or Call.Doomed then
    Exit;

  try
    if Notice.HasHead then
      Call.TakeHead(Notice.Head);
    if Notice.Data <> nil then
      Call.TakeData(Notice.Data);
    if Notice.Ended and not Call.Follows then
      Call.FinishBody;
  except
    on E: Exception do
    begin
      FailOnLink(Connection, Call, Call.Fault(E, nfCancelled, 'the target of the answer failed: '));
      Exit;
    end;
  end;
  if Notice.Ended then
    FinishExchange(Connection, Call, Notice.Reusable)
  else if Call.Follows and (Call.Taken > MaxDiscarded) then
    { cheaper to connect again than to read all of it }
    FinishExchange(Connection, Call, False);
end;

{ decides whether the answer that has begun is followed }
procedure THttpClient.PlanRedirect(ACall: TObject);
begin
  var Call := TCall(ACall);
  Call.Follows := False;
  if not FFollowRedirects or not IsRedirectStatus(Call.Reply.StatusCode) or (Call.Reply.Hops >= FMaxRedirects)
    or not Call.Reply.Headers.Has('Location')
    or not TryResolveReference(Call.Url, Call.Reply.Header('Location'), Call.NextUrl) then
    Exit;

  Call.NextUrl.Target := EncodeRequestTarget(Call.NextUrl.Target);
  Call.NextMethod := RedirectMethod(Call.Reply.StatusCode, Call.Method, Call.KeepsBody);
  if Call.Url.IsSecure and not Call.NextUrl.IsSecure and not FAllowInsecureRedirect then
    Exit;
  { the same question would get the same answer }
  if IsSameOrigin(Call.Url, Call.NextUrl) and (Call.Url.Target = Call.NextUrl.Target)
    and (Call.Method = Call.NextMethod) then
    Exit;
  if Call.KeepsBody and (Call.Body <> nil) and not Call.Body.CanRewind then
    Exit;
  Call.Follows := True;
end;

procedure THttpClient.FinishExchange(AConnection, ACall: TObject; AReusable: Boolean);
var
  Steps: TSteps;
  Failure: TNetError;
begin
  Steps := nil;
  var Connection := TConnection(AConnection);
  var Call := TCall(ACall);
  if FUseCookies then
    for var Value in Call.Reply.Headers.ValuesOf('Set-Cookie') do
      FJar.Take(Call.Url, Value);

  { a small request that is still on its way goes on in order, and the next one after it. Of a larger body the server
    may have answered before it took it: then the connection is not used again (RFC 9112, 9.3) }
  var Sent := Connection.Link.IsOpen and Call.PumpDone and (not Call.Pumped or (Connection.Link.PendingBytes = 0));
  var Goes := False;
  FLock.Enter;
  try
    Connection.Call := nil;
    Call.Connection := nil;
    Connection.Rested := True;
    if AReusable and Sent and not Call.Doomed and not Call.WantsClose and not FClosing then
    begin
      Connection.State := nsIdle;
      Connection.Origin.Idle.Add(Connection);
    end
    else
      Leave(Connection, Sent and not Call.Doomed, Steps);

    if Call.Doomed then
      EndCall(Call, Call.Reason, Steps)
    else if Call.Follows then
    begin
      Call.State := csPreparing;
      Goes := True;
    end
    else
      EndCall(Call, TNetError.None, Steps);
    ServeWaiting(Connection.Origin, Steps);
  finally
    FLock.Leave;
  end;
  RunSteps(Steps);
  if not Goes then
    Exit;

  { nobody ends a call that prepares: it is only marked, and Enqueue looks }
  Failure := TNetError.None;
  try
    Call.Hop;
  except
    on E: Exception do
      Failure := FailureOf(E, nfInvalid, 'the body cannot be sent again: ');
  end;
  if not Failure.Ok then
  begin
    Steps := nil;
    FLock.Enter;
    Doom(Call, Failure, Steps);
    FLock.Leave;
  end;
  Enqueue(Call);
end;

{ sends the rest of a body, a turn at a time }
procedure THttpClient.Pump(AConnection: TObject);
begin
  var Connection := TConnection(AConnection);
  var Call := Connection.Call;
  if (Call = nil) or Call.Doomed or Call.PumpDone or (Connection.Passed <> Call.Serial) then
    Exit;

  try
    var Turn := 0;
    repeat
      if (Call.Piece = nil) and not Call.Body.Next(Call.Piece) then
      begin
        Call.PumpDone := True;
        Exit;
      end;
      case Connection.Link.Send(Call.Piece) of
        srFull:
          { goes on when there is room }
          Exit;
        srClosed:
          Exit;
      end;
      Inc(Turn, Length(Call.Piece));
      Call.Piece := nil;
      Connection.LastPending := Connection.Link.PendingBytes;
      if Assigned(Call.Request.OnSendProgress) then
      begin
        var Stopped := False;
        Call.InEvent := 'OnSendProgress';
        Call.Request.OnSendProgress(Call.Body.Given, Call.Body.Size, Stopped);
        Call.InEvent := '';
        if Stopped then
          raise ECallFailure.CreateOf(nfCancelled, 'stopped by the sender');
      end;
    until Turn >= PumpTurn;
    Connection.Link.Send(nil, SendAsksMore);
  except
    on E: Exception do
      FailOnLink(Connection, Call, Call.Fault(E, nfInvalid, 'the body of the request cannot be read: '));
  end;
end;

procedure THttpClient.WentQuiet(AConnection: TObject; const AMadeAt: Int64);
begin
  var Connection := TConnection(AConnection);
  var Call := Connection.Call;
  if (Call = nil) or Call.Doomed then
    Exit;

  { bytes that left count as something that happened }
  var Pending := Connection.Link.PendingBytes;
  if (Pending < Connection.LastPending) or (TDeadlineWheel.Now - AMadeAt > StaleMs) then
  begin
    Connection.LastPending := Pending;
    Connection.Link.Send(nil, SendRestartsQuiet);
  end
  else
    FailOnLink(Connection, Call, TNetError.Make(nfTimeout, Format('timed out, nothing came for %d ms',
      [Connection.QuietMs])));
end;

procedure THttpClient.IdleOver(AConnection: TObject);
var
  Steps: TSteps;
begin
  Steps := nil;
  FLock.Enter;
  if TConnection(AConnection).State = nsIdle then
    Leave(AConnection, True, Steps);
  FLock.Leave;
  RunSteps(Steps);
end;

initialization
  SpareLock := TCriticalSection.Create;
  TNetThread.Watch(SpareLock);

finalization
  { clients that were told to go when they can: their calls are cancelled, so this is a matter of milliseconds. One
    whose callback does not return must not keep the program }
  while (THttpClient.LeavingCount > 0) and (TDeadlineWheel.Now < TNetThread.EndLimit) do
    Sleep(1);
  { the cells are left alone: a thread of the pool may still give one back }

end.
