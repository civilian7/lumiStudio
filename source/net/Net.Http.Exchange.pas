unit Net.Http.Exchange;

{ One request and its reply, as those who answer see them: the request (a value), the context a handler gets, the
  reply, the ticket for answering later and the handle of an event stream.

  A context is one object per request, held by whoever still needs it: the connection's protocol while the reply is
  owed, a notice on its way to the handler, a ticket. It is counted by hand and never handed out as an interface; what
  a handler keeps is a ticket or the request's value.

  Three parties touch it, never two at the same time: the protocol lane until the request is handed over, then the one
  who answers (whoever wins Claim), then - after the code that says "ready" - the protocol lane again. The notice lane
  has the hooks and the end. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Rtti,
  Net.Types,
  Net.Text,
  Net.Url,
  Net.Deadlines,
  Net.Protocol,
  Net.Links,
  Net.Http.Headers,
  Net.Http.Cookies,
  Net.Http.Coding,
  Net.Http.BodyFiles,
  Net.Http.Wire;
{$ENDREGION}

type
  /// <summary>An exception that, when thrown by a handler, answers with that status and text. Other exceptions become a
/// 500 with no text.</summary>
  EHttpStatus = class(ENetError)
  strict private
    FStatusCode: Integer;
  public
    constructor Create(const AText: string; AStatusCode: Integer = 400);
    property StatusCode: Integer read FStatusCode;
  end;

  /// <summary>Limits and time limits of the server. Set before starting. 0 means off.</summary>
  THttpServerOptions = record
    /// <summary>From the request line to the blank line. Beyond it 431.</summary>
    MaxHeadBytes: Integer;
    MaxHeaderLines: Integer;
    /// <summary>Request body. Beyond it 413. A route or the head check can change it per request.</summary>
    MaxBodyBytes: Int64;
    /// <summary>Number of requests not yet answered on one connection. Beyond it the next request is not handed to the
/// handler.</summary>
    MaxPipelined: Integer;
    MaxConnections: Integer;
    /// <summary>From the first byte of the head to its end.</summary>
    HeadMs: Integer;
    /// <summary>Disconnects if the body is quiet this long.</summary>
    BodyMs: Integer;
    /// <summary>Total time to receive one whole body. Counted from when reading the body starts (excluding the time the
    ///   check or the 100 Continue made it wait). Beyond it, disconnects as with BodyMs. The head check can change it per
    ///   request. 0 (default) is none.</summary>
    BodyTotalMs: Integer;
    /// <summary>Time to wait for the next request.</summary>
    IdleMs: Integer;
    /// <summary>Time for one piece (64 KiB) of an answer to go out.</summary>
    SendMs: Integer;
    /// <summary>Time to wait for the peer to close after answering and closing. While discarding the rest of the body of a
    /// rejected request, it is also the time tolerated with nothing arriving.</summary>
    LingerMs: Integer;
    /// <summary>Total time spent discarding the rest of the body of a rejected request. The amount is not capped. 0 is not
/// allowed.</summary>
    DiscardMs: Integer;
    /// <summary>Bytes handed over but not yet sent on an upgraded connection. Beyond it srFull. HTTP responses split
/// themselves into pieces.</summary>
    MaxPendingSend: Integer;
    /// <summary>Until the protocol below (TLS) is ready.</summary>
    HandshakeMs: Integer;
    Compress: Boolean;
    CompressMinBytes: Integer;
    CompressMaxBytes: Int64;
    /// <summary>Streams and files are read into memory and compressed only up to this size.</summary>
    CompressMaxStreamBytes: Int64;
    /// <summary>Value of the Server header. Not sent if empty.</summary>
    ServerName: string;
    /// <summary>Puts the handler's exception text in the body of the 500. Only during development.</summary>
    ExposeErrors: Boolean;
    /// <summary>Folder for large parts and bodies chosen to be received as files. Created if missing. If empty, under the
/// system temp folder.</summary>
    UploadFolder: string;
    /// <summary>A part larger than this is received as a file.</summary>
    UploadMemoryBytes: Integer;
    /// <summary>If True, the temp files of parts are not deleted when the request ends. A body received as a file
    ///   (Request.BodyFile) is deleted regardless. Move that one with KeepBodyFile.</summary>
    KeepUploads: Boolean;
    class function Default: THttpServerOptions; static;
  end;
  PHttpServerOptions = ^THttpServerOptions;

  /// <summary>Kind of body. hbForm: URL-encoded form. hbParts: multipart form.</summary>
  THttpBodyKind = (hbNone, hbBytes, hbForm, hbParts);

  /// <summary>One part of a multipart form. Large ones are in a file, and that file is deleted when the request ends.</summary>
  THttpPart = record
    Name: string;
    /// <summary>File name the sender wrote (without path). Do not use it as a disk path.</summary>
    FileName: string;
    ContentType: string;
    IsFile: Boolean;
    Size: Int64;
    Headers: THttpHeaders;
    /// <summary>Content in memory. Empty if there is a TempFile.</summary>
    Data: TBytes;
    /// <summary>The temp file holding the content.</summary>
    TempFile: string;
    /// <summary>The whole content. Read if it is in a file.</summary>
    function Bytes: TBytes;
    function Text: string;
    /// <summary>Keeps it as a file. An existing file is overwritten.</summary>
    procedure SaveTo(const AFileName: string);
  end;

  /// <summary>The request. It is a value, so it may be taken out of the handler (only the temp files disappear when the
/// request ends).</summary>
  THttpRequest = record
  private
    { empty, or one: every request of a connection holds the same }
    FSecurity: TArray<TNetSecurity>;
    { of BodyFile }
    FFileSize: Int64;
  public
    /// <summary>Upper case.</summary>
    Method: string;
    /// <summary>The request target as received. If it came as an absolute address, from the path.</summary>
    Target: string;
    /// <summary>The decoded and normalized path. The router, middleware and static folders all look at this.</summary>
    Path: string;
    /// <summary>The undecoded text after the question mark.</summary>
    QueryText: string;
    /// <summary>The x of HTTP/1.x.</summary>
    MinorVersion: Integer;
    Headers: THttpHeaders;
    /// <summary>Whether the peer said it will keep using the connection.</summary>
    KeepAlive: Boolean;
    /// <summary>Whether it asks to switch to another protocol.</summary>
    WantsUpgrade: Boolean;
    Chunked: Boolean;
    /// <summary>-1 if unknown (absent or chunked).</summary>
    ContentLength: Int64;
    BodyKind: THttpBodyKind;
    /// <summary>The bytes as received. Empty if multipart or received as a file.</summary>
    Body: TBytes;
    /// <summary>File holding the body. Present only when the head check called BodyToFile, otherwise empty text. It is as
    /// received, so Content-Encoding is not decoded either. The size is BodySize. It is deleted when the request ends, so
    /// to keep it move it with Context.KeepBodyFile.</summary>
    BodyFile: string;
    Parts: TArray<THttpPart>;
    Peer: TNetAddress;
    /// <summary>Number of the connection. Unique within the process.</summary>
    ConnectionId: Int64;
    /// <summary>Whether it came over TLS. Also used to decide a cookie's Secure.</summary>
    Secure: Boolean;
    /// <summary>The port the server listens on.</summary>
    ServerPort: Word;
    /// <summary>What TLS established: version, cipher, ALPN, name connected to, client certificate. All empty if plain.</summary>
    function Security: TNetSecurity;
    /// <summary>HTTP/1.0 or HTTP/1.1.</summary>
    function Version: string;
    function Header(const AName: string): string;
    /// <summary>Media type without parameters.</summary>
    function ContentType: string;
    function Query: TNameValues;
    function Cookies: TNameValues;
    /// <summary>Form values: of a URL-encoded form, or the non-file parts of multipart.</summary>
    function Form: TNameValues;
    /// <summary>The body as UTF-8 text. As received even for a form. Empty text if multipart. Raises if received as a file:
    ///   it was received as a file precisely so it would not all be read in.</summary>
    function BodyText: string;
    /// <summary>Size of the body. Counts bodies received as files too. For multipart the sum of the parts.</summary>
    function BodySize: Int64;
    function FindPart(const AName: string; out APart: THttpPart): Boolean;
    /// <summary>Name in the Host header (IPv6 with brackets).</summary>
    function HostName: string;
    /// <summary>Port of the Host header. The server's port if not written, 0 if not a number.</summary>
    function HostPort: Word;
  end;

  /// <summary>A reference-counted object. The creator starts out holding one.</summary>
  TCountedObject = class
  strict private
    FHolders: Integer;
  public
    constructor Create;
    procedure Hold;
    procedure Drop;
  end;

  THttpContext = class;

  /// <summary>Receiver of a body. Called on the protocol queue, so it does not call user code. Returning False gives 400.</summary>
  TBodyCollector = class abstract
  public
    /// <summary>One piece. The bytes exist only during this call.</summary>
    function Take(AData: PByte; ACount: Integer): Boolean; virtual; abstract;
    /// <summary>The body has ended. Puts what was received into the request.</summary>
    function Finish(AContext: THttpContext): Boolean; virtual; abstract;
    /// <summary>Status to answer after False. 400 if it is the sender's fault.</summary>
    function FailStatus: Integer; virtual;
    /// <summary>The next piece to go to the file. nil if none yet. ALast, after Finish: everything left.</summary>
    function TakePiece(ALast: Boolean): TBytes; virtual;
  end;

  /// <summary>Takes charge of an upgraded connection. All are called from that connection's notifications. The library
/// frees it when the connection ends.</summary>
  TLinkTaker = class abstract
  public
    /// <summary>101 has been sent. From here on it is a connection of the new protocol.</summary>
    procedure Taken(ALink: TNetLink); virtual;
    /// <summary>An event raised by the new protocol.</summary>
    procedure Noticed(ALink: TNetLink; ANotice: TNetNotice); virtual;
    /// <summary>Bytes the new protocol passed up.</summary>
    procedure Received(ALink: TNetLink; const AData: TBytes); virtual;
    procedure Writable(ALink: TNetLink); virtual;
    procedure Disconnected(ALink: TNetLink; const AError: TNetError); virtual;
    /// <summary>The server is about to stop. Finish after what has been taken on has gone out. The default is to close.
    /// Unlike the others, it comes on the thread that called Stop, after Taken. It may be called twice. When the time
    /// limit passes the server disconnects.</summary>
    procedure Stopping(ALink: TNetLink); virtual;
  end;

  { what a connection's protocol, its contexts and the server share }
  THttpRules = class(TCountedObject)
  public
    Options: THttpServerOptions;
    ServerPort: Word;
    { nil: ordinary files }
    MakesBodyStream: TBodyStreamMaker;
    { somebody wants to hear of the end of every request }
    TellsEnds: Boolean;
  end;

  THttpConnection = class(TCountedObject)
  public
    Rules: THttpRules;
    Link: TNetLink;
    Peer: TNetAddress;
    { what a layer below has agreed; empty for plain text }
    Security: TArray<TNetSecurity>;
    Since: Int64;
    { a request was answered }
    Served: Boolean;
    { no more requests after those that are here }
    Draining: Boolean;
    { how many are owed a reply; the protocol counts, others may look }
    Owed: Integer;
    { those owed a reply when the connection ended: written in the protocol's last call, read in the last notice }
    Lost: THttpContext;
    Taker: TLinkTaker;
    constructor Create(ARules: THttpRules);
    destructor Destroy; override;
  end;

  /// <summary>A stream of server-sent events (SSE). Copy it like a value and use it from any thread. The stream closes when
/// the last copy is gone.</summary>
  TEventStream = record
  strict private
    FHold: IInterface;
  private
    class function Make(const AHold: IInterface): TEventStream; static;
  public
    /// <summary>One data line per line. srFull means the peer was too slow and it was dropped; srClosed means the stream has
/// ended.</summary>
    function SendData(const AData: string): TSendResult;
    /// <summary>AEventId becomes the id line. Line breaks are removed from the name and the id.</summary>
    function SendEvent(const AEvent, AData: string; const AEventId: string = ''): TSendResult;
    function SendComment(const AText: string): TSendResult;
    /// <summary>Sends the end mark and closes the connection.</summary>
    procedure Close;
    function IsOpen: Boolean;
    /// <summary>Called once when the stream ends: whether you closed it, the peer left or the server stopped. If it has
/// already ended, it is called inside this call.</summary>
    procedure OnClosed(const AProc: TProc);
  end;

  /// <summary>The response. Only one send works: from the second on nothing happens and it returns False. True means
  /// "taken", not "gone". OnDone reports what went out.</summary>
  THttpReply = record
  strict private
    FContext: THttpContext;
    function GetStatus: Integer;
    procedure SetStatus(AValue: Integer);
    function GetReason: string;
    procedure SetReason(const AValue: string);
    function GetContentType: string;
    procedure SetContentType(const AValue: string);
    function GetHeader(const AName: string): string;
    procedure SetHeader(const AName, AValue: string);
  private
    class function Make(AContext: THttpContext): THttpReply; static;
  public
    const UnknownLength = Int64(-2);
    /// <summary>200 through 599.</summary>
    property Status: Integer read GetStatus write SetStatus;
    /// <summary>Reason phrase of the status line. If empty, the standard phrase.</summary>
    property Reason: string read GetReason write SetReason;
    property ContentType: string read GetContentType write SetContentType;
    /// <summary>Writing replaces all with the same name; empty text removes them. Length and transfer coding are decided by
/// the server, so they are discarded even if written.</summary>
    property Headers[const AName: string]: string read GetHeader write SetHeader;
    /// <summary>Adds one more line even if the same name exists.</summary>
    procedure AddHeader(const AName, AValue: string);
    /// <summary>Adds a name to Vary.</summary>
    procedure AddVary(const AName: string);
    /// <summary>Giving a cookie with the same name again replaces it.</summary>
    procedure SetCookie(const ACookie: TReplyCookie); overload;
    procedure SetCookie(const AName, AValue: string); overload;
    function Text(const AText: string): Boolean;
    /// <summary>Already built JSON text.</summary>
    function Json(const AText: string): Boolean;
    /// <summary>Only holds on to the array; does not copy it.</summary>
    function Bytes(const ABytes: TBytes; const AContentType: string = ''): Boolean;
    /// <summary>Reads from the current position of the stream and sends as it goes. Reading runs in this connection's
    ///   notifications, so it may block. With no length it goes to the end; with UnknownLength the size is not queried
    ///   and it reads until done. With AOwned it is freed when finished, whatever the result. Otherwise it must stay
    ///   alive until OnDone.</summary>
    function Stream(AStream: TStream; AOwned: Boolean = True; ALength: Int64 = -1): Boolean;
    /// <summary>Status and text. If the text is empty, the standard phrase.</summary>
    function SendStatus(AStatus: Integer; const AText: string = ''): Boolean;
    function Redirect(const AUrl: string; AStatus: Integer = 302): Boolean;
    /// <summary>Opens a stream of events. This connection is used for it to the end. If already answered, it is an ended
/// stream.</summary>
    function EventStream: TEventStream;
    /// <summary>Sends 101 and hands the connection to another protocol. Both belong to the library from the moment it
    ///   receives them. Raises if the request did not ask for an upgrade (WantsUpgrade). The caller writes the Upgrade
    ///   header.</summary>
    function Upgrade(AProtocol: TNetProtocol; ATaker: TLinkTaker): Boolean;
    /// <summary>The request this response answers.</summary>
    function Request: THttpRequest;
    /// <summary>Whether it has been answered.</summary>
    function Sent: Boolean;
    /// <summary>In OnHead: the body in memory. An empty array for a stream.</summary>
    function Body: TBytes;
    /// <summary>In OnHead: send without a body.</summary>
    procedure DropBody;
  end;

  /// <summary>A ticket for answering later. Copy it like a value and use it from any thread. If the last copy is gone
  /// without an answer, a 500 goes out. You may answer after the connection or server is gone: it just returns
  /// False.</summary>
  TDeferredReply = record
  strict private
    FTicket: IInterface;
    FContext: THttpContext;
  private
    class function Make(AContext: THttpContext): TDeferredReply; static;
  public
    function Send(AStatus: Integer; const AText: string = ''): Boolean;
    /// <summary>Headers and other sends. Use only while the ticket exists.</summary>
    function Reply: THttpReply;
    /// <summary>Whether there is a ticket and it has not been answered yet.</summary>
    function IsOpen: Boolean;
    /// <summary>Discards this copy.</summary>
    procedure Clear;
  end;

  /// <summary>How one request ended.</summary>
  THttpEnd = record
    /// <summary>0 means it ended without anyone answering.</summary>
    Status: Integer;
    /// <summary>Body bytes sent (before transfer coding, after compression). Event streams are not counted.</summary>
    BodyBytes: Int64;
    /// <summary>Whether it was handed to the system up to the last byte. It can be False if the peer disconnected as soon
    /// as it had read everything (for TLS without a close notification). True always means handed over.</summary>
    Sent: Boolean;
  end;

  /// <summary>A rejected request: could not be parsed, exceeded a limit, or the app's check rejected it.</summary>
  THttpRefusal = record
    Status: Integer;
    Text: string;
    /// <summary>Whether the app rejected it. If False, the server's parser or limits.</summary>
    ByApp: Boolean;
  end;

  THttpHandler = reference to procedure(AContext: THttpContext);
  THttpDoneEvent = reference to procedure(AContext: THttpContext; const AEnd: THttpEnd);

  THttpContextStage = (hsWaiting, hsJudging, hsReading, hsComplete);

  /// <summary>One request. Use only while the handler runs. To answer later use Defer; if you need a value, copy
/// Request.</summary>
  THttpContext = class(TCountedObject)
  private
    type
      TItem = record
        Name: string;
        Value: TValue;
      end;
    var
      FAnswered: Integer;
      FDeferred: Boolean;
      FItems: TArray<TItem>;
      FHeadHooks: TArray<THttpHandler>;
      FDoneHooks: TArray<THttpDoneEvent>;
      FStatus: Integer;
      FReason: string;
      FContentType: string;
      FHeaders: THttpHeaders;
      FCookies: TNameValues;
      FBody: TBytes;
      FSource: TStream;
      FSourceOwned: Boolean;
      { what is still to be read; negative: unknown }
      FSourceLeft: Int64;
      FBodyDropped: Boolean;
      FEvents: IInterface;
      { the length is not known although nothing is read: HEAD of an event stream }
      FLengthHidden: Boolean;
      FPublished: Boolean;
      FEnded: Boolean;
    function Claim: Boolean;
    function Publish: Boolean;
    procedure RunHeadHooks;
    procedure SettleSource;
    procedure TakeFault(AFault: Exception);
    procedure Frame;
    procedure ReleaseSource;
    function GetReply: THttpReply;
    function GetItem(const AName: string): TValue;
    procedure SetItem(const AName: string; const AValue: TValue);
    function AnswerWith(const ABody: TBytes; const AContentType: string): Boolean;
    function AnswerStatus(AStatus: Integer; const AText: string): Boolean;
    function AnswerStream(AStream: TStream; AOwned: Boolean; ALength: Int64): Boolean;
    function AnswerEvents: TEventStream;
    function AnswerUpgrade(AProtocol: TNetProtocol; ATaker: TLinkTaker): Boolean;
  public
    { the protocol's business }
    Connection: THttpConnection;
    Number: Integer;
    NextOwed: THttpContext;
    Stage: THttpContextStage;
    Admitted: Boolean;
    { the reader waits behind it: Upgrade or CONNECT }
    Tunnel: Boolean;
    ContinueOwed: Boolean;
    Refusal: THttpRefusal;
    { what the judge allowed }
    BodyLimit: Int64;
    BodyTotalMs: Integer;
    { the folder it named, also for the parts of a form }
    BodyFolder: string;
    { where the body goes if it goes to a file; nil: to memory }
    BodyStore: TBodyFile;
    { pieces that the notice lane has not written yet; both lanes count }
    PiecesLeft: Integer;
    { other than 0: the disk failed, and this is the answer }
    StoreStatus: Integer;
    HeldBytes: Int64;
    { ready: set in the protocol lane when the code of the reply came }
    Ready: Boolean;
    CloseAfter: Boolean;
    { must close, whatever the reply says: the request was not read to its end }
    Unread: Boolean;
    { and the rest of its body can be thrown away, after which the connection goes on }
    BodySkips: Boolean;
    { what goes out, in order }
    Portions: array[0..2] of TBytes;
    PortionNo: Integer;
    PortionOffset: Integer;
    { more comes, a piece at a time }
    HasSource: Boolean;
    IsChunked: Boolean;
    Piece: TBytes;
    PieceIsLast: Boolean;
    IsEventStream: Boolean;
    EventsEnded: Boolean;
    EndTold: Boolean;
    { a queue: events that could not be written yet }
    WaitingEvents: TArray<TBytes>;
    WaitingFirst: Integer;
    WaitingEnd: Integer;
    Successor: TNetProtocol;
    Taker: TLinkTaker;
    BodySent: Int64;
    TempFiles: TArray<string>;
    { the server's }
    procedure Refuse(const ARefusal: THttpRefusal);
    { the whole body is in its file: the request says so }
    procedure ShowBodyFile;
    { False: the file could not be deleted }
    function DropBodyFile: Boolean;
    { nobody answered and nobody will }
    function IsUnanswered: Boolean;
    procedure FailWith(AFault: Exception);
    procedure MakePiece;
    procedure QueueEvent(const AData: TBytes);
    function NextEvent: TBytes;
    { the last call, in the notice lane }
    function Finish(ASent: Boolean; out AEnd: THttpEnd): Boolean;
    procedure FinishEvents;
    function HasDoneWork: Boolean;
    property Raw: THttpHeaders read FHeaders;
  public
    Request: THttpRequest;
    /// <summary>A path parameter.</summary>
    Path: TNameValues;
    /// <summary>Pattern of the matched route.</summary>
    RoutePattern: string;
    constructor Create(AConnection: THttpConnection; ANumber: Integer);
    destructor Destroy; override;
    /// <summary>Moves a body received as a file to ATarget. On the same volume it only renames, otherwise it copies. True
    ///   means moved, and it now belongs to the caller (Request.BodyFile is the new location too). False means unchanged:
    ///   it was not received as a file, ATarget already exists (not overwritten), the folder does not exist, or the
    ///   request has already ended. Call it from a handler, OnDone, or a thread that answers later.</summary>
    function KeepBodyFile(const ATarget: string): Boolean;
    /// <summary>Will answer after the handler returns. If already answered, it is a closed ticket.</summary>
    function Defer: TDeferredReply;
    /// <summary>Just before the head goes out. Called in the reverse of the order added. It can change the response's status
/// and headers. Runs on the answering thread.</summary>
    procedure OnHead(const AProc: THttpHandler);
    /// <summary>Exactly once after the response ends, also on a broken connection.</summary>
    procedure OnDone(const AProc: THttpDoneEvent);
    property Reply: THttpReply read GetReply;
    /// <summary>Whether it has been answered or deferred to be answered later.</summary>
    function Handled: Boolean;
    /// <summary>A value for the duration of this request. Empty if absent.</summary>
    property Items[const AName: string]: TValue read GetItem write SetItem;
  end;

const
  { codes of the empty sends that wake the protocol: -(number * 16 + kind). They are negative so that a protocol that
    took over the connection can tell them from its own and pass over them }
  wkReply = 1;
  wkPiece = 2;
  wkPieceFailed = 3;
  wkEvent = 4;
  wkEventsEnd = 5;
  wkJudged = 6;
  wkCloseIdle = 7;
  wkCloseIdleServed = 8;
  wkDrain = 9;
  { the disk has caught up }
  wkStored = 10;
  wkStoreFailed = 11;
  NumberMask = $7FFFFFF;

function WakeCode(ANumber, AKind: Integer): Integer; inline;

implementation

const
  PieceBytes = 64 * 1024;
  { a reply up to this size goes out as one array }
  JoinBytes = 64 * 1024;
  { how old the text of the Date header may be }
  DateAgeMs = 250;

type
  { what the handles of an event stream share }
  TEventSource = class(TInterfacedObject)
  strict private
    FLock: TCriticalSection;
    FLink: TNetLink;
    FNumber: Integer;
    FChunked: Boolean;
    FClosed: Boolean;
    FEnded: Boolean;
    FCallbacks: TArray<TProc>;
  public
    constructor Create(AContext: THttpContext);
    destructor Destroy; override;
    function Push(const AText: string): TSendResult;
    procedure Close;
    function IsOpen: Boolean;
    procedure AddCallback(const AProc: TProc);
    procedure Ended;
  end;

  { one per handle family: when the last copy goes, the stream is closed }
  IEventHold = interface
    ['{6C1B6E0F-5D0C-4E63-9F7B-3B7C1D2A9E41}']
    function Source: TEventSource;
  end;

  TEventHold = class(TInterfacedObject, IEventHold)
  strict private
    FSource: TEventSource;
    FKeeper: IInterface;
  public
    constructor Create(ASource: TEventSource);
    destructor Destroy; override;
    function Source: TEventSource;
  end;

  TReplyTicket = class(TInterfacedObject)
  strict private
    FContext: THttpContext;
  public
    constructor Create(AContext: THttpContext);
    destructor Destroy; override;
  end;

  { bytes of a head: on the stack as long as they fit }
  THeadText = record
  strict private
    FFixed: array[0..1535] of Byte;
    FMore: TBytes;
    FRoom: Integer;
    FData: PByte;
    procedure Grow(ANeeded: Integer);
  public
    Used: Integer;
    procedure Reset;
    procedure Put(const AText: string);
    procedure PutBytes(AData: PByte; ACount: Integer);
    { without what would end the line }
    procedure PutSafe(const AText: string);
    procedure PutNumber(AValue: Int64);
    property Data: PByte read FData;
  end;

  TDateCache = record
    Since: Int64;
    Filled: Boolean;
    Text: array[0..28] of Byte;
  end;

threadvar
  DateCache: TDateCache;

function WakeCode(ANumber, AKind: Integer): Integer;
begin
  Result := -(ANumber * 16 + AKind);
end;

{ EHttpStatus }

constructor EHttpStatus.Create(const AText: string; AStatusCode: Integer);
begin
  inherited Create(AText);
  { anything else could not be an answer to a request that failed }
  FStatusCode := if (AStatusCode >= 300) and (AStatusCode <= 599) then AStatusCode else 500;
end;

{ THttpServerOptions }

class function THttpServerOptions.Default: THttpServerOptions;
begin
  Result.MaxHeadBytes := 64 * 1024;
  Result.MaxHeaderLines := 100;
  Result.MaxBodyBytes := 64 * 1024 * 1024;
  Result.MaxPipelined := 16;
  Result.MaxConnections := 10000;
  Result.HeadMs := 30000;
  Result.BodyMs := 30000;
  Result.BodyTotalMs := 0;
  Result.IdleMs := 60000;
  Result.SendMs := 60000;
  Result.LingerMs := 5000;
  Result.DiscardMs := 30000;
  Result.MaxPendingSend := TLinkOptions.Default.MaxPendingSend;
  Result.HandshakeMs := 15000;
  Result.Compress := True;
  Result.CompressMinBytes := 512;
  Result.CompressMaxBytes := 64 * 1024 * 1024;
  Result.CompressMaxStreamBytes := 1024 * 1024;
  Result.ServerName := 'lumi';
  Result.ExposeErrors := False;
  Result.UploadFolder := '';
  Result.UploadMemoryBytes := 1024 * 1024;
  Result.KeepUploads := False;
end;

{ THttpPart }

function THttpPart.Bytes: TBytes;
begin
  if TempFile = '' then
    Exit(Data);

  var Stored := TFileStream.Create(TempFile, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, Stored.Size);
    if Length(Result) > 0 then
      Stored.ReadBuffer(Result[0], Length(Result));
  finally
    Stored.Free;
  end;
end;

function THttpPart.Text: string;
begin
  var Content := Bytes;
  Result := Utf8ToText(PByte(Pointer(Content)), Length(Content));
end;

procedure THttpPart.SaveTo(const AFileName: string);
begin
  var Target := TFileStream.Create(AFileName, fmCreate);
  try
    if TempFile = '' then
    begin
      if Length(Data) > 0 then
        Target.WriteBuffer(Data[0], Length(Data));
      Exit;
    end;
    var Stored := TFileStream.Create(TempFile, fmOpenRead or fmShareDenyNone);
    try
      Target.CopyFrom(Stored, 0);
    finally
      Stored.Free;
    end;
  finally
    Target.Free;
  end;
end;

{ THttpRequest }

function THttpRequest.Security: TNetSecurity;
begin
  Result := if FSecurity = nil then Default(TNetSecurity) else FSecurity[0];
end;

function THttpRequest.Version: string;
begin
  Result := if MinorVersion = 0 then 'HTTP/1.0' else 'HTTP/1.1';
end;

function THttpRequest.Header(const AName: string): string;
begin
  Result := Headers[AName];
end;

function THttpRequest.ContentType: string;
begin
  Result := HeaderMainValue(Headers['Content-Type']);
end;

function THttpRequest.Query: TNameValues;
begin
  Result := ParseQuery(QueryText);
end;

function THttpRequest.Cookies: TNameValues;
begin
  Result := ParseCookieHeader(Headers['Cookie']);
end;

function THttpRequest.Form: TNameValues;
begin
  Result := Default(TNameValues);
  if BodyKind = hbForm then
    Result := ParseQuery(BodyText)
  else
    for var Part in Parts do
      if not Part.IsFile then
        Result.Add(Part.Name, Part.Text);
end;

function THttpRequest.BodyText: string;
begin
  if BodyFile <> '' then
    raise ENetError.Create('HTTP: the body is in a file (Request.BodyFile)');
  Result := Utf8ToText(PByte(Pointer(Body)), Length(Body));
end;

function THttpRequest.BodySize: Int64;
begin
  Result := Length(Body) + FFileSize;
  for var Part in Parts do
    Inc(Result, Part.Size);
end;

function THttpRequest.FindPart(const AName: string; out APart: THttpPart): Boolean;
begin
  for var Part in Parts do
    if Part.Name = AName then
    begin
      APart := Part;
      Exit(True);
    end;
  APart := Default(THttpPart);
  Result := False;
end;

{ where the port's colon is, or 0: not one of those inside an IPv6 literal }
function PortColon(const AHost: string): Integer;
begin
  Result := 0;
  for var I := Length(AHost) downto 1 do
    if AHost[I] = ']' then
      Exit
    else if AHost[I] = ':' then
      Exit(I);
end;

function THttpRequest.HostName: string;
begin
  Result := Headers['Host'];
  var Colon := PortColon(Result);
  if Colon > 0 then
    SetLength(Result, Colon - 1);
end;

function THttpRequest.HostPort: Word;
begin
  var Host := Headers['Host'];
  var Colon := PortColon(Host);
  if Colon = 0 then
    Exit(ServerPort);

  var Value := 0;
  for var I := Colon + 1 to Length(Host) do
  begin
    if not (Host[I] in ['0'..'9']) then
      Exit(0);
    Value := Value * 10 + Ord(Host[I]) - Ord('0');
    if Value > 65535 then
      Exit(0);
  end;
  Result := Word(Value);
end;

{ TCountedObject }

constructor TCountedObject.Create;
begin
  inherited Create;
  FHolders := 1;
end;

procedure TCountedObject.Hold;
begin
  TInterlocked.Increment(FHolders);
end;

procedure TCountedObject.Drop;
begin
  if TInterlocked.Decrement(FHolders) = 0 then
    Free;
end;

{ TBodyCollector }

function TBodyCollector.FailStatus: Integer;
begin
  Result := 400;
end;

function TBodyCollector.TakePiece(ALast: Boolean): TBytes;
begin
  Result := nil;
end;

{ TLinkTaker }

procedure TLinkTaker.Taken(ALink: TNetLink);
begin
end;

procedure TLinkTaker.Noticed(ALink: TNetLink; ANotice: TNetNotice);
begin
end;

procedure TLinkTaker.Received(ALink: TNetLink; const AData: TBytes);
begin
end;

procedure TLinkTaker.Writable(ALink: TNetLink);
begin
end;

procedure TLinkTaker.Disconnected(ALink: TNetLink; const AError: TNetError);
begin
end;

procedure TLinkTaker.Stopping(ALink: TNetLink);
begin
  ALink.Close;
end;

{ THttpConnection }

constructor THttpConnection.Create(ARules: THttpRules);
begin
  inherited Create;
  Rules := ARules;
  Rules.Hold;
  Since := TDeadlineWheel.Now;
end;

destructor THttpConnection.Destroy;
begin
  Taker.Free;
  Rules.Drop;
  inherited;
end;

{ TEventSource }

constructor TEventSource.Create(AContext: THttpContext);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FLink := AContext.Connection.Link;
  FNumber := AContext.Number;
  FChunked := AContext.IsChunked;
end;

destructor TEventSource.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TEventSource.Push(const AText: string): TSendResult;
begin
  if FClosed or FEnded then
    Exit(srClosed);
  var Data := TextToUtf8(AText);
  if FChunked then
    Data := BuildChunk(@Data[0], Length(Data));
  Result := FLink.Send(Data, WakeCode(FNumber, wkEvent));
end;

procedure TEventSource.Close;
begin
  FLock.Enter;
  try
    if FClosed or FEnded then
      Exit;
    FClosed := True;
  finally
    FLock.Leave;
  end;
  FLink.Send(nil, WakeCode(FNumber, wkEventsEnd));
end;

function TEventSource.IsOpen: Boolean;
begin
  Result := not FClosed and not FEnded and FLink.IsOpen;
end;

procedure TEventSource.AddCallback(const AProc: TProc);
begin
  if not Assigned(AProc) then
    Exit;
  FLock.Enter;
  try
    if not FEnded then
    begin
      FCallbacks := FCallbacks + [AProc];
      Exit;
    end;
  finally
    FLock.Leave;
  end;
  AProc();
end;

procedure TEventSource.Ended;
begin
  var Calls: TArray<TProc> := nil;
  FLock.Enter;
  try
    FEnded := True;
    Calls := FCallbacks;
    { a callback may hold the stream itself }
    FCallbacks := nil;
  finally
    FLock.Leave;
  end;
  for var Call in Calls do
    try
      Call();
    except
      { the others still have to hear of it }
      on Exception do;
    end;
end;

{ TEventHold }

constructor TEventHold.Create(ASource: TEventSource);
begin
  inherited Create;
  FSource := ASource;
  FKeeper := ASource;
end;

destructor TEventHold.Destroy;
begin
  if FSource <> nil then
    FSource.Close;
  inherited;
end;

function TEventHold.Source: TEventSource;
begin
  Result := FSource;
end;

{ TEventStream }

class function TEventStream.Make(const AHold: IInterface): TEventStream;
begin
  Result.FHold := AHold;
end;

function DataLines(const AData: string): string;
begin
  { a line break of any kind would end the field: each line is one of its own }
  Result := 'data: ' + AData.Replace(#13#10, #10).Replace(#13, #10).Replace(#10, #10'data: ') + #10;
end;

function TEventStream.SendData(const AData: string): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  Result := (FHold as IEventHold).Source.Push(DataLines(AData) + #10);
end;

function TEventStream.SendEvent(const AEvent, AData, AEventId: string): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  var Text := '';
  if AEventId <> '' then
    Text := 'id: ' + StripLineBreaks(AEventId) + #10;
  if AEvent <> '' then
    Text := Text + 'event: ' + StripLineBreaks(AEvent) + #10;
  Result := (FHold as IEventHold).Source.Push(Text + DataLines(AData) + #10);
end;

function TEventStream.SendComment(const AText: string): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  Result := (FHold as IEventHold).Source.Push(': ' + StripLineBreaks(AText) + #10);
end;

procedure TEventStream.Close;
begin
  if FHold <> nil then
    (FHold as IEventHold).Source.Close;
end;

function TEventStream.IsOpen: Boolean;
begin
  Result := (FHold <> nil) and (FHold as IEventHold).Source.IsOpen;
end;

procedure TEventStream.OnClosed(const AProc: TProc);
begin
  if FHold <> nil then
    (FHold as IEventHold).Source.AddCallback(AProc)
  else if Assigned(AProc) then
    AProc();
end;

{ TReplyTicket }

constructor TReplyTicket.Create(AContext: THttpContext);
begin
  inherited Create;
  FContext := AContext;
  FContext.Hold;
end;

destructor TReplyTicket.Destroy;
begin
  if FContext <> nil then
  begin
    FContext.Reply.SendStatus(500);
    FContext.Drop;
  end;
  inherited;
end;

{ TDeferredReply }

class function TDeferredReply.Make(AContext: THttpContext): TDeferredReply;
begin
  Result.FContext := AContext;
  Result.FTicket := TReplyTicket.Create(AContext);
end;

function TDeferredReply.Send(AStatus: Integer; const AText: string): Boolean;
begin
  Result := (FTicket <> nil) and FContext.Reply.SendStatus(AStatus, AText);
end;

function TDeferredReply.Reply: THttpReply;
begin
  if FTicket = nil then
    raise ENetError.Create('HTTP: an empty ticket has no reply');
  Result := FContext.Reply;
end;

function TDeferredReply.IsOpen: Boolean;
begin
  Result := (FTicket <> nil) and not FContext.Reply.Sent;
end;

procedure TDeferredReply.Clear;
begin
  FTicket := nil;
end;

{ THeadText }

procedure THeadText.Reset;
begin
  FMore := nil;
  FData := @FFixed[0];
  FRoom := SizeOf(FFixed);
  Used := 0;
end;

procedure THeadText.Grow(ANeeded: Integer);
begin
  var Fresh: TBytes;
  SetLength(Fresh, (Used + ANeeded) * 2);
  Move(FData^, Fresh[0], Used);
  FMore := Fresh;
  FData := @FMore[0];
  FRoom := Length(FMore);
end;

procedure THeadText.Put(const AText: string);
begin
  var Count := Length(AText);
  { three bytes a letter at most, if it has to be UTF-8 }
  if Used + Count * 3 > FRoom then
    Grow(Count * 3);

  var Target := FData + Used;
  var Letter := PChar(Pointer(AText));
  for var I := 1 to Count do
  begin
    if Ord(Letter^) > 255 then
    begin
      { as Net.Http.Wire writes: Latin-1 when it is, UTF-8 when it is not }
      var Position := 1;
      while Position <= Count do
        Inc(Used, PutUtf8(NextCodePoint(AText, Position), FData + Used));
      Exit;
    end;
    Target^ := Byte(Ord(Letter^));
    Inc(Target);
    Inc(Letter);
  end;
  Inc(Used, Count);
end;

procedure THeadText.PutSafe(const AText: string);
begin
  if IsLineSafe(AText) then
    Put(AText)
  else
    Put(StripLineBreaks(AText));
end;

procedure THeadText.PutBytes(AData: PByte; ACount: Integer);
begin
  if ACount <= 0 then
    Exit;
  if Used + ACount > FRoom then
    Grow(ACount);
  Move(AData^, FData[Used], ACount);
  Inc(Used, ACount);
end;

procedure THeadText.PutNumber(AValue: Int64);
var
  Digits: array[0..19] of Byte;
begin
  var First := 20;
  repeat
    Dec(First);
    Digits[First] := Byte(Ord('0') + AValue mod 10);
    AValue := AValue div 10;
  until AValue = 0;
  PutBytes(@Digits[First], 20 - First);
end;

procedure PutDate(var AHead: THeadText);
begin
  var Cache: ^TDateCache := @DateCache;
  var Time := TDeadlineWheel.Now;
  if not Cache.Filled or (Time - Cache.Since >= DateAgeMs) then
  begin
    var Text := HttpDateText(NowUTC);
    for var I := 0 to High(Cache.Text) do
      Cache.Text[I] := Byte(Ord(Text[I + 1]));
    Cache.Since := Time;
    Cache.Filled := True;
  end;
  AHead.PutBytes(@Cache.Text[0], Length(Cache.Text));
end;

{ THttpContext }

constructor THttpContext.Create(AConnection: THttpConnection; ANumber: Integer);
begin
  inherited Create;
  Connection := AConnection;
  Connection.Hold;
  Number := ANumber;
  FStatus := 200;
  Request.ContentLength := -1;
  Request.ServerPort := AConnection.Rules.ServerPort;
  Request.Secure := AConnection.Security <> nil;
  Request.FSecurity := AConnection.Security;
end;

destructor THttpContext.Destroy;
begin
  ReleaseSource;
  BodyStore.Free;
  Successor.Free;
  Taker.Free;
  Connection.Drop;
  inherited;
end;

procedure THttpContext.ReleaseSource;
begin
  { the one who answers and the end of the connection may both come here }
  var Source := TStream(TInterlocked.Exchange(Pointer(FSource), nil));
  if FSourceOwned and (Source <> nil) then
    try
      Source.Free;
    except
      { a user's destructor; nobody is left to tell }
      on Exception do;
    end;
end;

function THttpContext.Claim: Boolean;
begin
  Result := TInterlocked.Exchange(FAnswered, 1) = 0;
end;

function THttpContext.GetReply: THttpReply;
begin
  Result := THttpReply.Make(Self);
end;

function THttpContext.Handled: Boolean;
begin
  Result := FDeferred or (FAnswered <> 0);
end;

function THttpContext.IsUnanswered: Boolean;
begin
  Result := not FDeferred and (FAnswered = 0);
end;

function THttpContext.Defer: TDeferredReply;
begin
  if Stage = hsJudging then
    raise ENetError.Create('HTTP: a request is judged at once, not later');
  FDeferred := True;
  Result := TDeferredReply.Make(Self);
end;

procedure THttpContext.OnHead(const AProc: THttpHandler);
begin
  FHeadHooks := FHeadHooks + [AProc];
end;

procedure THttpContext.OnDone(const AProc: THttpDoneEvent);
begin
  FDoneHooks := FDoneHooks + [AProc];
end;

function THttpContext.HasDoneWork: Boolean;
begin
  Result := Connection.Rules.TellsEnds or (FDoneHooks <> nil) or (FSource <> nil) or (TempFiles <> nil)
    or (BodyStore <> nil);
end;

procedure THttpContext.ShowBodyFile;
begin
  Request.BodyFile := BodyStore.FileName;
  Request.FFileSize := BodyStore.Size;
end;

function THttpContext.DropBodyFile: Boolean;
begin
  Result := (BodyStore = nil) or BodyStore.Drop;
end;

function THttpContext.KeepBodyFile(const ATarget: string): Boolean;
begin
  Result := (Request.BodyFile <> '') and BodyStore.MoveTo(ATarget);
  if Result then
    Request.BodyFile := ATarget;
end;

function THttpContext.GetItem(const AName: string): TValue;
begin
  for var Item in FItems do
    if Item.Name = AName then
      Exit(Item.Value);
  Result := TValue.Empty;
end;

procedure THttpContext.SetItem(const AName: string; const AValue: TValue);
var
  Fresh: TItem;
begin
  for var I := 0 to High(FItems) do
    if FItems[I].Name = AName then
    begin
      FItems[I].Value := AValue;
      Exit;
    end;
  Fresh.Name := AName;
  Fresh.Value := AValue;
  FItems := FItems + [Fresh];
end;

{ after Claim: whatever happens, something is sent }
function THttpContext.Publish: Boolean;
begin
  try
    try
      RunHeadHooks;
      SettleSource;
      Frame;
    except
      on E: Exception do
      begin
        TakeFault(E);
        Frame;
      end;
    end;
  except
    { no memory even for a 500: a connection that waits for ever would be worse }
    on Exception do
    begin
      Connection.Link.Abort;
      Exit(False);
    end;
  end;

  FPublished := True;
  Result := Connection.Link.Send(nil, WakeCode(Number, wkReply)) <> srClosed;
  if not Result then
    { nobody will ask for it any more }
    ReleaseSource;
end;

procedure THttpContext.RunHeadHooks;
begin
  var Hooks := FHeadHooks;
  FHeadHooks := nil;
  for var I := High(Hooks) downto 0 do
    Hooks[I](Self);
  if FBodyDropped then
  begin
    FBody := nil;
    IsEventStream := False;
    ReleaseSource;
  end;
end;

{ the reply becomes one about the fault. Headers that others put in stay (a page must be able to read the error of
  another origin), those that describe a body go with it }
procedure THttpContext.TakeFault(AFault: Exception);
begin
  ReleaseSource;
  FreeAndNil(Successor);
  FreeAndNil(Taker);
  IsEventStream := False;
  FLengthHidden := False;
  FReason := '';
  for var Name in ['Content-Encoding', 'Content-Disposition', 'Content-Range', 'Accept-Ranges', 'ETag', 'Last-Modified',
    'Cache-Control'] do
    FHeaders.Remove(Name);
  FHeaders['X-Content-Type-Options'] := 'nosniff';
  FContentType := 'text/plain; charset=utf-8';
  if AFault is EHttpStatus then
  begin
    FStatus := EHttpStatus(AFault).StatusCode;
    FBody := TextToUtf8(AFault.Message);
  end
  else
  begin
    FStatus := 500;
    FBody := TextToUtf8(if Connection.Rules.Options.ExposeErrors then AFault.Message else StatusPhrase(500));
  end;
end;

function IsCompressible(const AContentType: string): Boolean;
begin
  var Kind := AsciiLower(HeaderMainValue(AContentType));
  Result := Kind.StartsWith('text/') or (Kind = 'application/json') or Kind.EndsWith('+json')
    or Kind.Contains('javascript') or Kind.Contains('xml');
end;

{ a source that is small, or small enough to be compressed, is read here and now and becomes a body }
procedure THttpContext.SettleSource;
begin
  if FSource = nil then
    Exit;

  var Options: PHttpServerOptions := @Connection.Rules.Options;
  var IsHead := Request.Method = 'HEAD';
  if (FStatus = 204) or (FStatus = 304) then
  begin
    ReleaseSource;
    Exit;
  end;
  if IsHead or (FSourceLeft < 0) then
    Exit;

  var Wanted := FSourceLeft <= PieceBytes;
  if not Wanted and Options.Compress
    and ((Options.CompressMaxStreamBytes <= 0) or (FSourceLeft <= Options.CompressMaxStreamBytes))
    { one array can hold it }
    and (FSourceLeft <= MaxInt div 2) then
    Wanted := IsCompressible(FContentType) and not FHeaders.Has('Content-Encoding') and (FStatus <> 206)
      and (ChooseContentCoding(Request.Headers['Accept-Encoding']) <> '');
  if not Wanted then
    Exit;

  SetLength(FBody, FSourceLeft);
  if FSourceLeft > 0 then
    FSource.ReadBuffer(FBody[0], Length(FBody));
  FSourceLeft := 0;
  ReleaseSource;
end;

{ everything about the wire form is decided here, once, for every kind of reply }
procedure THttpContext.Frame;
var
  Head: THeadText;
begin
  var Options: PHttpServerOptions := @Connection.Rules.Options;
  var IsHead := Request.Method = 'HEAD';
  var IsSwitch := Successor <> nil;
  var NoBody := IsSwitch or (FStatus = 204) or (FStatus = 304);
  if NoBody then
  begin
    FBody := nil;
    IsEventStream := False;
  end;
  var Modern := Request.MinorVersion > 0;

  { how long, and in what form }
  var Size: Int64 := Length(FBody);
  if FSource <> nil then
    Size := FSourceLeft
  else if FLengthHidden then
    Size := -1;
  IsChunked := False;
  var Coding := '';
  if not NoBody and not IsEventStream and Options.Compress and (Size > 0) and (Size >= Options.CompressMinBytes)
    and (FStatus <> 206) and IsCompressible(FContentType)
    and not FHeaders.Has('Content-Encoding') and not FHeaders.Has('Content-Range') then
  begin
    { a source that is still one was too large, or this is HEAD, where the same limit decides }
    var Limit := if FSource = nil then Options.CompressMaxBytes else Options.CompressMaxStreamBytes;
    if (Limit <= 0) or (Size <= Limit) then
      Coding := ChooseContentCoding(Request.Headers['Accept-Encoding']);
  end;
  if Coding <> '' then
  begin
    if not IsHead then
    begin
      FBody := EncodeContent(FBody, Coding);
      Size := Length(FBody);
    end;
    IsChunked := Modern;
    { RFC 9110 8.8.3.3: another coding is another representation, so the strong tag is not its own }
    var Tag := FHeaders['ETag'];
    if (Tag <> '') and not Tag.StartsWith('W/') then
      FHeaders['ETag'] := 'W/' + Tag;
    FHeaders['Content-Encoding'] := Coding;
    Reply.AddVary('Accept-Encoding');
  end
  else if IsEventStream or (Size < 0) then
    IsChunked := Modern;

  { what follows }
  var Unbounded := not NoBody and (IsEventStream or (Size < 0)) and not Modern;
  CloseAfter := not IsSwitch and ((Unread and not BodySkips) or (FStatus >= 500) or not Request.KeepAlive or Unbounded or IsEventStream
    or (Connection.Draining and (Connection.Owed <= 1)) or HasListToken(FHeaders['Connection'], 'close'));
  var SaysClose := CloseAfter and (not IsEventStream or not Modern);

  Head.Reset;
  if (FStatus = 200) and (FReason = '') then
    Head.Put('HTTP/1.1 200 OK'#13#10)
  else
  begin
    Head.Put('HTTP/1.1 ');
    Head.PutNumber(FStatus);
    Head.Put(' ');
    Head.PutSafe(if FReason = '' then StatusPhrase(FStatus) else FReason);
    Head.Put(#13#10);
  end;
  for var I := 0 to FCookies.Count - 1 do
  begin
    Head.Put('Set-Cookie: ');
    Head.PutSafe(FCookies.Items[I].Value);
    Head.Put(#13#10);
  end;
  if (FContentType <> '') and not NoBody then
  begin
    Head.Put('Content-Type: ');
    Head.PutSafe(FContentType);
    Head.Put(#13#10);
  end;
  for var I := 0 to FHeaders.Count - 1 do
  begin
    var Field := FHeaders.Items[I];
    { these are not the handler's to write: a wrong length is where the next reply is misread }
    if SameAsciiText(Field.Name, 'Content-Length') or SameAsciiText(Field.Name, 'Transfer-Encoding')
      or (SameAsciiText(Field.Name, 'Connection') and not IsSwitch) then
      Continue;
    var Name := StripLineBreaks(Field.Name);
    if not IsToken(Name) then
      Continue;
    Head.Put(Name);
    Head.Put(': ');
    Head.PutSafe(Field.Value);
    Head.Put(#13#10);
  end;

  if not IsSwitch then
  begin
    Head.Put('Connection: ');
    { RFC 9110, 7.8: an offer to change the protocol is for the next hop only, and has to say so }
    if FHeaders['Upgrade'] <> '' then
      Head.Put('Upgrade, ');
    if SaysClose then
      Head.Put('close'#13#10)
    else
      Head.Put('keep-alive'#13#10);
  end;
  if not NoBody then
    if IsChunked then
      Head.Put('Transfer-Encoding: chunked'#13#10)
    { compressed for GET, and the length is not known without doing it }
    else if not Unbounded and not (IsHead and (Coding <> '')) then
    begin
      Head.Put('Content-Length: ');
      Head.PutNumber(Size);
      Head.Put(#13#10);
    end;
  if not FHeaders.Has('Date') then
  begin
    Head.Put('Date: ');
    PutDate(Head);
    Head.Put(#13#10);
  end;
  if (Options.ServerName <> '') and not FHeaders.Has('Server') then
  begin
    Head.Put('Server: ');
    Head.PutSafe(Options.ServerName);
    Head.Put(#13#10);
  end;
  Head.Put(#13#10);

  if IsHead or NoBody then
  begin
    FBody := nil;
    ReleaseSource;
  end;
  HasSource := FSource <> nil;
  Portions[1] := nil;
  Portions[2] := nil;
  PortionNo := 0;
  PortionOffset := 0;

  var Count := Length(FBody);
  if IsChunked and (Count > 0) then
  begin
    { one chunk: "size CRLF" in front, "CRLF 0 CRLF CRLF" behind }
    Head.Put(IntToHex(Count, 1));
    Head.Put(#13#10);
  end;
  BodySent := Count;
  if Head.Used + Count <= JoinBytes then
  begin
    Head.PutBytes(Pointer(FBody), Count);
    if IsChunked and (Count > 0) then
      Head.Put(#13#10'0'#13#10#13#10)
    else if IsChunked and not HasSource and not IsEventStream and not IsHead then
      Head.Put('0'#13#10#13#10);
    SetLength(Portions[0], Head.Used);
    Move(Head.Data^, Portions[0][0], Head.Used);
  end
  else
  begin
    SetLength(Portions[0], Head.Used);
    Move(Head.Data^, Portions[0][0], Head.Used);
    Portions[1] := FBody;
    if IsChunked then
      Portions[2] := [13, 10, Ord('0'), 13, 10, 13, 10];
  end;
  FBody := nil;
end;

{ reads on; in the notice lane, one call at a time }
procedure THttpContext.MakePiece;
begin
  var Code := wkPiece;
  try
    var Wanted: Int64 := PieceBytes;
    if (FSourceLeft >= 0) and (FSourceLeft < Wanted) then
      Wanted := FSourceLeft;
    var Data: TBytes;
    SetLength(Data, Wanted);
    var Count := 0;
    while Count < Wanted do
    begin
      var Got := FSource.Read(Data[Count], Wanted - Count);
      if Got <= 0 then
        Break;
      Inc(Count, Got);
    end;

    if FSourceLeft >= 0 then
    begin
      if Count < Wanted then
        raise ENetError.Create('HTTP: the stream ended before the length that was promised');
      Dec(FSourceLeft, Count);
      PieceIsLast := FSourceLeft = 0;
    end
    else
      PieceIsLast := Count < Wanted;
    SetLength(Data, Count);
    Inc(BodySent, Count);
    if IsChunked then
    begin
      Data := BuildChunk(Pointer(Data), Count);
      if PieceIsLast then
        Data := Data + BuildLastChunk;
    end;
    Piece := Data;
  except
    { the head has gone, so the only way left to say it is to cut the connection }
    on Exception do
      Code := wkPieceFailed;
  end;
  Connection.Link.Send(nil, WakeCode(Number, Code));
end;

function THttpContext.AnswerWith(const ABody: TBytes; const AContentType: string): Boolean;
begin
  Result := Claim;
  if not Result then
    Exit;
  FBody := ABody;
  if FContentType = '' then
    FContentType := AContentType;
  Result := Publish;
end;

function THttpContext.AnswerStatus(AStatus: Integer; const AText: string): Boolean;
begin
  Result := Claim;
  if not Result then
    Exit;
  FStatus := AStatus;
  FBody := TextToUtf8(if AText = '' then StatusPhrase(AStatus) else AText);
  FContentType := 'text/plain; charset=utf-8';
  if not FHeaders.Has('X-Content-Type-Options') then
    FHeaders.Add('X-Content-Type-Options', 'nosniff');
  Result := Publish;
end;

function THttpContext.AnswerStream(AStream: TStream; AOwned: Boolean; ALength: Int64): Boolean;
begin
  Result := Claim;
  if not Result then
  begin
    if AOwned then
      AStream.Free;
    Exit;
  end;
  FSource := AStream;
  FSourceOwned := AOwned;
  if FContentType = '' then
    FContentType := 'application/octet-stream';
  try
    if ALength = -1 then
    begin
      ALength := AStream.Size - AStream.Position;
      if ALength < 0 then
        ALength := 0;
    end;
    FSourceLeft := ALength;
  except
    on E: Exception do
      TakeFault(E);
  end;
  Result := Publish;
end;

function THttpContext.AnswerEvents: TEventStream;
begin
  if not Claim then
    Exit(TEventStream.Make(nil));

  FContentType := 'text/event-stream';
  FHeaders['Cache-Control'] := 'no-cache';
  IsEventStream := Request.Method <> 'HEAD';
  FLengthHidden := not IsEventStream;
  IsChunked := Request.MinorVersion > 0;
  var Source := TEventSource.Create(Self);
  FEvents := Source;
  Result := TEventStream.Make(TEventHold.Create(Source));
  Publish;
  { a hook made something else of it, or it is HEAD }
  if not IsEventStream then
    Source.Ended;
end;

function THttpContext.AnswerUpgrade(AProtocol: TNetProtocol; ATaker: TLinkTaker): Boolean;
begin
  if not Tunnel or not Request.WantsUpgrade then
  begin
    AProtocol.Free;
    ATaker.Free;
    raise ENetError.Create('HTTP: the request does not ask for another protocol');
  end;
  Result := Claim;
  if not Result then
  begin
    AProtocol.Free;
    ATaker.Free;
    Exit;
  end;
  FStatus := 101;
  FBody := nil;
  if not HasListToken(FHeaders['Connection'], 'upgrade') then
    FHeaders['Connection'] := 'Upgrade';
  Successor := AProtocol;
  Taker := ATaker;
  Result := Publish;
end;

procedure THttpContext.Refuse(const ARefusal: THttpRefusal);
begin
  Refusal := ARefusal;
  Unread := True;
end;

procedure THttpContext.FailWith(AFault: Exception);
begin
  if not Claim then
    Exit;
  TakeFault(AFault);
  Publish;
end;

function THttpContext.Finish(ASent: Boolean; out AEnd: THttpEnd): Boolean;
begin
  Result := not FEnded;
  if not Result then
    Exit;
  FEnded := True;
  { otherwise somebody is just now making the reply; the link will refuse it, and they release the source }
  if FPublished then
    ReleaseSource;
  AEnd.Status := if FPublished then FStatus else 0;
  AEnd.BodyBytes := if FPublished then BodySent else 0;
  AEnd.Sent := ASent;
  var Hooks := FDoneHooks;
  FDoneHooks := nil;
  for var Hook in Hooks do
    try
      Hook(Self, AEnd);
    except
      { the reply is over; there is nobody this could be told to }
      on Exception do;
    end;
  { files of the uploads }
  var Files := TempFiles;
  TempFiles := nil;
  if not Connection.Rules.Options.KeepUploads then
    for var FileName in Files do
      System.SysUtils.DeleteFile(FileName);
end;

procedure THttpContext.QueueEvent(const AData: TBytes);
begin
  if WaitingFirst = WaitingEnd then
  begin
    WaitingFirst := 0;
    WaitingEnd := 0;
  end;
  if WaitingEnd = Length(WaitingEvents) then
    SetLength(WaitingEvents, WaitingEnd * 2 + 8);
  WaitingEvents[WaitingEnd] := AData;
  Inc(WaitingEnd);
end;

{ nil: none is left }
function THttpContext.NextEvent: TBytes;
begin
  if WaitingFirst = WaitingEnd then
    Exit(nil);
  Result := WaitingEvents[WaitingFirst];
  WaitingEvents[WaitingFirst] := nil;
  Inc(WaitingFirst);
end;

procedure THttpContext.FinishEvents;
begin
  if FEvents <> nil then
    (FEvents as TEventSource).Ended;
end;

{ THttpReply }

class function THttpReply.Make(AContext: THttpContext): THttpReply;
begin
  Result.FContext := AContext;
end;

function THttpReply.GetStatus: Integer;
begin
  Result := FContext.FStatus;
end;

procedure THttpReply.SetStatus(AValue: Integer);
begin
  if (AValue < 200) or (AValue > 599) then
    raise ENetError.CreateFmt('HTTP: %d is not the status of a reply', [AValue]);
  FContext.FStatus := AValue;
end;

function THttpReply.GetReason: string;
begin
  Result := FContext.FReason;
end;

procedure THttpReply.SetReason(const AValue: string);
begin
  FContext.FReason := AValue;
end;

function THttpReply.GetContentType: string;
begin
  Result := FContext.FContentType;
end;

procedure THttpReply.SetContentType(const AValue: string);
begin
  FContext.FContentType := AValue;
end;

function THttpReply.GetHeader(const AName: string): string;
begin
  Result := if SameAsciiText(AName, 'Content-Type') then FContext.FContentType else FContext.FHeaders[AName];
end;

procedure THttpReply.SetHeader(const AName, AValue: string);
begin
  if SameAsciiText(AName, 'Content-Type') then
    FContext.FContentType := AValue
  else if AValue = '' then
    FContext.FHeaders.Remove(AName)
  else
    FContext.FHeaders[AName] := AValue;
end;

procedure THttpReply.AddHeader(const AName, AValue: string);
begin
  if SameAsciiText(AName, 'Content-Type') then
    FContext.FContentType := AValue
  else
    FContext.FHeaders.Add(AName, AValue);
end;

procedure THttpReply.AddVary(const AName: string);
begin
  var Known := FContext.FHeaders['Vary'];
  if Known = '' then
    FContext.FHeaders['Vary'] := AName
  else if not HasListToken(Known, AName) and (Known <> '*') then
    FContext.FHeaders['Vary'] := Known + ', ' + AName;
end;

procedure THttpReply.SetCookie(const ACookie: TReplyCookie);
begin
  FContext.FCookies[ACookie.Name] := BuildSetCookie(ACookie);
end;

procedure THttpReply.SetCookie(const AName, AValue: string);
begin
  SetCookie(TReplyCookie.Make(AName, AValue));
end;

function THttpReply.Text(const AText: string): Boolean;
begin
  Result := FContext.AnswerWith(TextToUtf8(AText), 'text/html; charset=utf-8');
end;

function THttpReply.Json(const AText: string): Boolean;
begin
  if not Sent then
    FContext.FContentType := '';
  Result := FContext.AnswerWith(TextToUtf8(AText), 'application/json; charset=utf-8');
end;

function THttpReply.Bytes(const ABytes: TBytes; const AContentType: string): Boolean;
begin
  if (AContentType <> '') and not Sent then
    FContext.FContentType := AContentType;
  Result := FContext.AnswerWith(ABytes, 'application/octet-stream');
end;

function THttpReply.Stream(AStream: TStream; AOwned: Boolean; ALength: Int64): Boolean;
begin
  if AStream = nil then
    Exit(Bytes(nil));
  Result := FContext.AnswerStream(AStream, AOwned, ALength);
end;

function THttpReply.SendStatus(AStatus: Integer; const AText: string): Boolean;
begin
  if (AStatus < 200) or (AStatus > 599) then
    raise ENetError.CreateFmt('HTTP: %d is not the status of a reply', [AStatus]);
  Result := FContext.AnswerStatus(AStatus, AText);
end;

function THttpReply.Redirect(const AUrl: string; AStatus: Integer): Boolean;
begin
  if (AStatus < 300) or (AStatus > 399) then
    raise ENetError.CreateFmt('HTTP: %d is not a redirect', [AStatus]);
  if not Sent then
  begin
    Status := AStatus;
    FContext.FHeaders['Location'] := AUrl;
  end;
  Result := FContext.AnswerWith(nil, 'text/plain; charset=utf-8');
end;

function THttpReply.EventStream: TEventStream;
begin
  Result := FContext.AnswerEvents;
end;

function THttpReply.Upgrade(AProtocol: TNetProtocol; ATaker: TLinkTaker): Boolean;
begin
  Result := FContext.AnswerUpgrade(AProtocol, ATaker);
end;

function THttpReply.Request: THttpRequest;
begin
  Result := FContext.Request;
end;

function THttpReply.Sent: Boolean;
begin
  Result := FContext.FAnswered <> 0;
end;

function THttpReply.Body: TBytes;
begin
  Result := FContext.FBody;
end;

procedure THttpReply.DropBody;
begin
  FContext.FBodyDropped := True;
end;

end.
