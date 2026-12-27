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
  /// <summary>처리기가 던지면 그 상태와 글로 답하는 예외. 다른 예외는 글 없는 500 이 된다.</summary>
  EHttpStatus = class(ENetError)
  strict private
    FStatusCode: Integer;
  public
    constructor Create(const AText: string; AStatusCode: Integer = 400);
    property StatusCode: Integer read FStatusCode;
  end;

  /// <summary>서버의 한도와 시한. 시작하기 전에 정한다. 0 은 꺼짐이다.</summary>
  THttpServerOptions = record
    /// <summary>요청 줄부터 빈 줄까지. 넘으면 431.</summary>
    MaxHeadBytes: Integer;
    MaxHeaderLines: Integer;
    /// <summary>요청 본문. 넘으면 413. 라우트나 머리 판정이 요청마다 바꿀 수 있다.</summary>
    MaxBodyBytes: Int64;
    /// <summary>한 연결에서 아직 답하지 않은 요청의 수. 넘으면 다음 요청을 처리기에 넘기지 않는다.</summary>
    MaxPipelined: Integer;
    MaxConnections: Integer;
    /// <summary>머리의 첫 바이트부터 끝까지.</summary>
    HeadMs: Integer;
    /// <summary>본문이 이만큼 조용하면 끊는다.</summary>
    BodyMs: Integer;
    /// <summary>본문 하나를 다 받는 시간의 합. 본문을 읽기 시작한 때부터(판정이나 100 Continue 를 기다리게 한 시간은 빼고) 센다.
    ///   넘으면 BodyMs 처럼 끊는다. 머리 판정이 요청마다 바꿀 수 있다. 0(기본)은 없음.</summary>
    BodyTotalMs: Integer;
    /// <summary>다음 요청을 기다리는 시간.</summary>
    IdleMs: Integer;
    /// <summary>답 한 조각(64 KiB)이 나가는 데 드는 시간.</summary>
    SendMs: Integer;
    /// <summary>답하고 닫은 뒤 상대가 닫기를 기다리는 시간. 거절한 요청의 나머지 본문을 버리는 동안에는, 아무것도 오지 않아도
    ///   참는 시간이다.</summary>
    LingerMs: Integer;
    /// <summary>거절한 요청의 나머지 본문을 버리는 시간의 합. 양은 묶지 않는다. 0 은 안 된다.</summary>
    DiscardMs: Integer;
    /// <summary>업그레이드한 연결에서 맡긴 채 나가지 않은 바이트. 넘으면 srFull. HTTP 응답은 스스로 조각을 나눈다.</summary>
    MaxPendingSend: Integer;
    /// <summary>아래 프로토콜(TLS)이 준비될 때까지.</summary>
    HandshakeMs: Integer;
    Compress: Boolean;
    CompressMinBytes: Integer;
    CompressMaxBytes: Int64;
    /// <summary>스트림과 파일은 이 크기까지만 메모리에 읽어 압축한다.</summary>
    CompressMaxStreamBytes: Int64;
    /// <summary>Server 헤더의 값. 비면 내지 않는다.</summary>
    ServerName: string;
    /// <summary>처리기의 예외 글을 500 의 본문에 싣는다. 개발할 때만.</summary>
    ExposeErrors: Boolean;
    /// <summary>큰 파트와, 파일로 받기로 한 본문을 두는 폴더. 없으면 만든다. 비면 시스템의 임시 폴더 아래.</summary>
    UploadFolder: string;
    /// <summary>파트가 이보다 크면 파일로 받는다.</summary>
    UploadMemoryBytes: Integer;
    /// <summary>참이면 요청이 끝나도 파트의 임시 파일을 지우지 않는다. 파일로 받은 본문(Request.BodyFile)은 이것과 상관없이
    ///   지워진다. 그것은 KeepBodyFile 로 옮긴다.</summary>
    KeepUploads: Boolean;
    class function Default: THttpServerOptions; static;
  end;
  PHttpServerOptions = ^THttpServerOptions;

  /// <summary>본문의 종류. hbForm: URL 인코딩 폼. hbParts: multipart 폼.</summary>
  THttpBodyKind = (hbNone, hbBytes, hbForm, hbParts);

  /// <summary>multipart 폼의 파트 하나. 큰 것은 파일에 있고, 그 파일은 요청이 끝나면 지워진다.</summary>
  THttpPart = record
    Name: string;
    /// <summary>보낸 쪽이 적은 파일 이름(경로 없이). 디스크 경로로 쓰지 않는다.</summary>
    FileName: string;
    ContentType: string;
    IsFile: Boolean;
    Size: Int64;
    Headers: THttpHeaders;
    /// <summary>메모리에 있는 내용. TempFile 이 있으면 비어 있다.</summary>
    Data: TBytes;
    /// <summary>내용이 있는 임시 파일.</summary>
    TempFile: string;
    /// <summary>내용 전체. 파일에 있으면 읽는다.</summary>
    function Bytes: TBytes;
    function Text: string;
    /// <summary>파일로 남긴다. 있던 파일은 덮어쓴다.</summary>
    procedure SaveTo(const AFileName: string);
  end;

  /// <summary>요청. 값이라 처리기 밖으로 꺼내 가도 된다(임시 파일만은 요청이 끝나면 없어진다).</summary>
  THttpRequest = record
  private
    { empty, or one: every request of a connection holds the same }
    FSecurity: TArray<TNetSecurity>;
    { of BodyFile }
    FFileSize: Int64;
  public
    /// <summary>대문자.</summary>
    Method: string;
    /// <summary>받은 그대로의 요청 대상. 절대 주소로 왔으면 경로부터.</summary>
    Target: string;
    /// <summary>풀고 정규화한 경로. 라우터, 미들웨어, 정적 폴더가 모두 이것을 본다.</summary>
    Path: string;
    /// <summary>물음표 뒤, 풀지 않은 글.</summary>
    QueryText: string;
    /// <summary>HTTP/1.x 의 x.</summary>
    MinorVersion: Integer;
    Headers: THttpHeaders;
    /// <summary>상대가 연결을 계속 쓰겠다고 했는가.</summary>
    KeepAlive: Boolean;
    /// <summary>다른 프로토콜로 바꾸기를 청하는가.</summary>
    WantsUpgrade: Boolean;
    Chunked: Boolean;
    /// <summary>모르면(없거나 chunked) -1.</summary>
    ContentLength: Int64;
    BodyKind: THttpBodyKind;
    /// <summary>받은 바이트 그대로. multipart 이거나 파일로 받았으면 비어 있다.</summary>
    Body: TBytes;
    /// <summary>본문이 있는 파일. 머리 판정이 BodyToFile 을 불렀을 때만 있고, 아니면 빈 글이다. 받은 그대로라 Content-Encoding 도
    ///   풀지 않았다. 크기는 BodySize. 요청이 끝나면 지워지므로 남기려면 Context.KeepBodyFile 로 옮긴다.</summary>
    BodyFile: string;
    Parts: TArray<THttpPart>;
    Peer: TNetAddress;
    /// <summary>연결의 번호. 프로세스에서 겹치지 않는다.</summary>
    ConnectionId: Int64;
    /// <summary>TLS 로 왔는가. 쿠키의 Secure 를 정할 때도 쓴다.</summary>
    Secure: Boolean;
    /// <summary>서버가 듣는 포트.</summary>
    ServerPort: Word;
    /// <summary>TLS 가 맺은 것: 판, 암호, ALPN, 접속한 이름, 클라이언트 인증서. 평문이면 모두 비어 있다.</summary>
    function Security: TNetSecurity;
    /// <summary>HTTP/1.0 이나 HTTP/1.1.</summary>
    function Version: string;
    function Header(const AName: string): string;
    /// <summary>매개변수를 뗀 미디어 타입.</summary>
    function ContentType: string;
    function Query: TNameValues;
    function Cookies: TNameValues;
    /// <summary>폼의 값들: URL 인코딩 폼이거나, multipart 의 파일이 아닌 파트.</summary>
    function Form: TNameValues;
    /// <summary>본문을 UTF-8 글로. 폼이어도 받은 그대로다. multipart 면 빈 글. 파일로 받았으면 예외다: 다 읽어
    ///   들이지 않으려고 파일로 받은 것이다.</summary>
    function BodyText: string;
    /// <summary>본문의 크기. 파일로 받은 본문도 센다. multipart 면 파트의 합.</summary>
    function BodySize: Int64;
    function FindPart(const AName: string; out APart: THttpPart): Boolean;
    /// <summary>Host 헤더의 이름(IPv6 은 대괄호째).</summary>
    function HostName: string;
    /// <summary>Host 헤더의 포트. 적지 않았으면 서버의 포트, 숫자가 아니면 0.</summary>
    function HostPort: Word;
  end;

  /// <summary>세는 객체. 만든 쪽이 하나를 쥐고 시작한다.</summary>
  TCountedObject = class
  strict private
    FHolders: Integer;
  public
    constructor Create;
    procedure Hold;
    procedure Drop;
  end;

  THttpContext = class;

  /// <summary>본문을 받는 것. 프로토콜 줄에서 불리므로 사용자 코드를 부르지 않는다. 거짓을 돌려주면 400 이다.</summary>
  TBodyCollector = class abstract
  public
    /// <summary>한 조각. 바이트는 이 호출 동안만 있다.</summary>
    function Take(AData: PByte; ACount: Integer): Boolean; virtual; abstract;
    /// <summary>본문이 끝났다. 받은 것을 요청에 넣는다.</summary>
    function Finish(AContext: THttpContext): Boolean; virtual; abstract;
    /// <summary>거짓 뒤에 답할 상태. 보낸 쪽의 잘못이면 400.</summary>
    function FailStatus: Integer; virtual;
    /// <summary>파일로 갈 다음 조각. nil 이면 아직 없다. ALast 는 Finish 뒤에: 남은 것 모두.</summary>
    function TakePiece(ALast: Boolean): TBytes; virtual;
  end;

  /// <summary>업그레이드한 연결을 맡는 쪽. 모두 그 연결의 통지로 불린다. 연결이 끝나면 라이브러리가 해제한다.</summary>
  TLinkTaker = class abstract
  public
    /// <summary>101 을 보냈다. 이 뒤로는 새 프로토콜의 연결이다.</summary>
    procedure Taken(ALink: TNetLink); virtual;
    /// <summary>새 프로토콜이 낸 사건.</summary>
    procedure Noticed(ALink: TNetLink; ANotice: TNetNotice); virtual;
    /// <summary>새 프로토콜이 위로 올린 바이트.</summary>
    procedure Received(ALink: TNetLink; const AData: TBytes); virtual;
    procedure Writable(ALink: TNetLink); virtual;
    procedure Disconnected(ALink: TNetLink; const AError: TNetError); virtual;
    /// <summary>서버가 멈추려 한다. 맡은 것이 다 나간 뒤 끝나게 한다. 기본은 닫기다. 다른 것과 달리 Stop 을 부른 스레드에서, Taken
    ///   뒤에 온다. 두 번 불릴 수 있다. 시한이 지나면 서버가 끊는다.</summary>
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

  /// <summary>서버가 보낸 사건의 흐름(SSE). 값처럼 복사하고 아무 스레드에서나 쓴다. 마지막 사본이 없어지면 흐름을 닫는다.</summary>
  TEventStream = record
  strict private
    FHold: IInterface;
  private
    class function Make(const AHold: IInterface): TEventStream; static;
  public
    /// <summary>줄마다 data 줄 하나. srFull 이면 상대가 느려 버렸고, srClosed 면 끝난 흐름이다.</summary>
    function SendData(const AData: string): TSendResult;
    /// <summary>AEventId 는 id 줄이 된다. 줄바꿈은 이름과 id 에서 뺀다.</summary>
    function SendEvent(const AEvent, AData: string; const AEventId: string = ''): TSendResult;
    function SendComment(const AText: string): TSendResult;
    /// <summary>끝 표시를 보내고 연결을 닫는다.</summary>
    procedure Close;
    function IsOpen: Boolean;
    /// <summary>흐름이 끝나면 한 번 불린다: 닫았든, 상대가 떠났든, 서버가 멈췄든. 이미 끝났으면 이 호출 안에서 불린다.</summary>
    procedure OnClosed(const AProc: TProc);
  end;

  /// <summary>응답. 보내기는 하나만 통한다: 둘째부터는 아무것도 하지 않고 거짓이다. 참은 «맡았다»이지 «갔다»가 아니다. 간
  ///   것은 OnDone 이 알린다.</summary>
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
    /// <summary>200 부터 599.</summary>
    property Status: Integer read GetStatus write SetStatus;
    /// <summary>상태 줄의 문구. 비면 표준 문구.</summary>
    property Reason: string read GetReason write SetReason;
    property ContentType: string read GetContentType write SetContentType;
    /// <summary>쓰면 같은 이름을 모두 바꾸고, 빈 글이면 지운다. 길이와 전송 부호화는 서버가 정하므로 적어도 버린다.</summary>
    property Headers[const AName: string]: string read GetHeader write SetHeader;
    /// <summary>같은 이름이 있어도 한 줄 더.</summary>
    procedure AddHeader(const AName, AValue: string);
    /// <summary>Vary 에 이름을 더한다.</summary>
    procedure AddVary(const AName: string);
    /// <summary>같은 이름의 쿠키를 다시 주면 바뀐다.</summary>
    procedure SetCookie(const ACookie: TReplyCookie); overload;
    procedure SetCookie(const AName, AValue: string); overload;
    function Text(const AText: string): Boolean;
    /// <summary>이미 만든 JSON 글.</summary>
    function Json(const AText: string): Boolean;
    /// <summary>배열은 붙잡을 뿐 복사하지 않는다.</summary>
    function Bytes(const ABytes: TBytes; const AContentType: string = ''): Boolean;
    /// <summary>스트림의 지금 자리부터 읽어 가며 보낸다. 읽기는 이 연결의 통지에서 돌므로 막혀도 된다. 길이를 주지 않으면 끝까지,
    ///   UnknownLength 면 크기를 묻지 않고 다 읽을 때까지다. AOwned 면 결과가 무엇이든 끝나고 해제한다. 아니면 OnDone 까지
    ///   살아 있어야 한다.</summary>
    function Stream(AStream: TStream; AOwned: Boolean = True; ALength: Int64 = -1): Boolean;
    /// <summary>상태와 글. 글이 비면 표준 문구.</summary>
    function SendStatus(AStatus: Integer; const AText: string = ''): Boolean;
    function Redirect(const AUrl: string; AStatus: Integer = 302): Boolean;
    /// <summary>사건의 흐름을 연다. 이 연결은 그것으로 끝까지 쓴다. 이미 답했으면 끝난 흐름이다.</summary>
    function EventStream: TEventStream;
    /// <summary>101 을 보내고 연결을 다른 프로토콜에 넘긴다. 둘 다 받는 순간부터 라이브러리의 것이다. 요청이 업그레이드를 청하지
    ///   않았으면 예외다(WantsUpgrade). Upgrade 헤더는 부르는 쪽이 적는다.</summary>
    function Upgrade(AProtocol: TNetProtocol; ATaker: TLinkTaker): Boolean;
    /// <summary>이 응답이 답하는 요청.</summary>
    function Request: THttpRequest;
    /// <summary>이미 답했는가.</summary>
    function Sent: Boolean;
    /// <summary>OnHead 에서: 메모리에 있는 본문. 스트림이면 빈 배열.</summary>
    function Body: TBytes;
    /// <summary>OnHead 에서: 본문 없이 보낸다.</summary>
    procedure DropBody;
  end;

  /// <summary>나중에 답할 표 한 장. 값처럼 복사하고 아무 스레드에서나 쓴다. 답하지 않은 채 마지막 사본이 없어지면 500 이 나간다.
  ///   연결이나 서버가 없어진 뒤에 답해도 된다: 거짓을 돌려줄 뿐이다.</summary>
  TDeferredReply = record
  strict private
    FTicket: IInterface;
    FContext: THttpContext;
  private
    class function Make(AContext: THttpContext): TDeferredReply; static;
  public
    function Send(AStatus: Integer; const AText: string = ''): Boolean;
    /// <summary>헤더와 다른 보내기. 표가 있는 동안만 쓴다.</summary>
    function Reply: THttpReply;
    /// <summary>표가 있고 아직 답하지 않았는가.</summary>
    function IsOpen: Boolean;
    /// <summary>이 사본을 버린다.</summary>
    procedure Clear;
  end;

  /// <summary>요청 하나가 끝난 모습.</summary>
  THttpEnd = record
    /// <summary>0 이면 아무도 답하지 않은 채 끝났다.</summary>
    Status: Integer;
    /// <summary>나간 본문 바이트(전송 부호화 전, 압축 뒤). 사건의 흐름은 세지 않는다.</summary>
    BodyBytes: Int64;
    /// <summary>마지막 바이트까지 시스템에 넘겼는가. 상대가 다 읽자마자 연결을 끊으면(TLS 는 종료 알림 없이) 거짓일 수도
    /// 있다. 참이면 언제나 넘긴 것이다.</summary>
    Sent: Boolean;
  end;

  /// <summary>거절한 요청: 해석하지 못했거나, 한도를 넘었거나, 앱의 판정이 거절했다.</summary>
  THttpRefusal = record
    Status: Integer;
    Text: string;
    /// <summary>앱이 거절했는가. 거짓이면 서버의 해석기나 한도.</summary>
    ByApp: Boolean;
  end;

  THttpHandler = reference to procedure(AContext: THttpContext);
  THttpDoneEvent = reference to procedure(AContext: THttpContext; const AEnd: THttpEnd);

  THttpContextStage = (hsWaiting, hsJudging, hsReading, hsComplete);

  /// <summary>요청 하나. 처리기가 도는 동안만 쓴다. 뒤에 답하려면 Defer, 값이 필요하면 Request 를 복사해 간다.</summary>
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
    /// <summary>경로 매개변수.</summary>
    Path: TNameValues;
    /// <summary>맞은 라우트의 패턴.</summary>
    RoutePattern: string;
    constructor Create(AConnection: THttpConnection; ANumber: Integer);
    destructor Destroy; override;
    /// <summary>파일로 받은 본문을 ATarget 으로 옮긴다. 같은 볼륨이면 이름만 바꾸고, 아니면 복사한다. 참이면 옮겼고 이제 부른 쪽의
    ///   것이다(Request.BodyFile 도 새 자리). 거짓이면 그대로다: 파일로 받지 않았거나, ATarget 이 이미 있거나(덮어쓰지 않는다),
    ///   폴더가 없거나, 요청이 이미 끝났다. 처리기, OnDone, 나중에 답하는 스레드에서 부른다.</summary>
    function KeepBodyFile(const ATarget: string): Boolean;
    /// <summary>처리기가 돌아간 뒤에 답하겠다. 이미 답했으면 닫힌 표다.</summary>
    function Defer: TDeferredReply;
    /// <summary>머리가 나가기 직전에. 건 순서의 거꾸로 불린다. 응답의 상태와 헤더를 고칠 수 있다. 답하는 스레드에서 돈다.</summary>
    procedure OnHead(const AProc: THttpHandler);
    /// <summary>응답이 끝난 뒤 정확히 한 번, 끊긴 연결에서도.</summary>
    procedure OnDone(const AProc: THttpDoneEvent);
    property Reply: THttpReply read GetReply;
    /// <summary>답했거나 나중에 답하기로 했는가.</summary>
    function Handled: Boolean;
    /// <summary>이 요청 동안의 값. 없으면 빈 값이다.</summary>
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
