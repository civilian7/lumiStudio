/// <summary>
///   <c>Net.Http.Client</c> 위의 요청 빌더 — 헤더·본문을 이어 쓰고 동기·비동기·줄 스트리밍·파일 다운로드로 보낸다.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>THttpRequest.New</c> → <c>IHttpRequestBuilder</c>: <c>Method</c>·<c>Url</c>·<c>Header</c>·<c>Bearer</c>·<c>Json</c>… 를 이어 쓴다.</item>
///     <item><c>Send</c> 동기, <c>SendAsync</c> 비동기, <c>SendLines</c>/<c>SendEvents</c> 줄·SSE 스트리밍, <c>SendTo</c> 스트림으로,
///       <c>Download</c>/<c>DownloadResumable</c> 파일로(진행률·취소·이어받기).</item>
///     <item><c>IHttpReply</c> — 상태·헤더·본문(문자열/바이트/JSON). 연결 자체가 실패하면 <c>StatusCode = 0</c>, 사유는 <c>Error</c>.</item>
///   </list>
///   <para>클라이언트를 주지 않으면 <c>THttpRequest.SharedClient</c>(프로세스 공용)를 쓴다. 시간 제한은 요청마다 <c>TimeoutMs</c> 로
///   정한다. 프록시·인증서 검증·쿠키는 클라이언트 단위 설정이라, 다른 값이 필요하면 그 값으로 만든 <c>THttpClient</c> 를 넘긴다.</para>
///   <para>주의: 넘긴 클라이언트는 만든 쪽의 것이다 — 그것을 쓰는 빌더보다 오래 두고 만든 쪽이 <c>Free</c> 한다.
///   <c>Free</c> 는 진행 중인 요청을 취소하고 그 콜백이 끝난 뒤에 돌아온다(콜백 안에서는 <c>FreeLater</c>).</para>
///   <para>이 유닛을 쓰는 프로그램은 https 를 쓸 수 있다: <c>THttpClient.DefaultTlsFactory</c> 가 비어 있으면 OpenSSL 로 채운다.</para>
/// </remarks>
unit Net.HttpRequest;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,

  System.Json,
  Net.Types,
  Net.Http.Headers,
  Net.Http.Client,
  Net.HttpSse;
{$ENDREGION}

type
  /// <summary>요청을 꾸리거나 결과를 정리하다 실패했다(잘못된 인자, 받은 파일을 옮기지 못함 등).</summary>
  EHttpRequest = class(Exception);

  /// <summary>진행률. ATotal 을 모르면 -1. 이어받기면 AReceived 에 이미 받아 둔 크기가 들어 있다.</summary>
  THttpProgress = reference to procedure(AReceived, ATotal: Int64);

  /// <summary>
  ///   HTTP 응답.
  /// </summary>
  IHttpReply = interface
    ['{6C0E5D1A-2B7F-4E39-9A51-3C8D7F2E1B04}']
    function GetBody: string;
    function GetBodyBytes: TBytes;
    function GetContentType: string;
    function GetError: string;
    function GetFailure: TNetError;
    function GetHeaders: THttpHeaders;
    function GetIsSuccess: Boolean;
    function GetStatusCode: Integer;
    function GetStatusText: string;

    /// <summary>응답 헤더 값. 없으면 빈 문자열(이름은 대소문자를 가리지 않는다).</summary>
    function GetHeader(const AName: string): string;
    /// <summary>본문을 JSON 으로 읽는다. 실패하면 nil. 호출자가 <c>Free</c>.</summary>
    function AsJson: TJsonBaseObject;
    /// <summary>본문이 JSON 객체면 돌려준다. 아니면 nil. 호출자가 <c>Free</c>.</summary>
    function AsJsonObject: TJsonObject;
    /// <summary>본문이 JSON 배열이면 돌려준다. 아니면 nil. 호출자가 <c>Free</c>.</summary>
    function AsJsonArray: TJsonArray;
    /// <summary>본문 바이트를 파일로 쓴다.</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>본문 바이트를 스트림의 지금 위치에 쓴다.</summary>
    procedure SaveToStream(AStream: TStream);

    /// <summary>
    ///   본문 문자열. Content-Type 의 <c>charset</c> 을 따르고, 없으면 UTF-8.
    /// </summary>
    property Body: string read GetBody;
    /// <summary>본문 원시 바이트(압축은 풀린 것).</summary>
    property BodyBytes: TBytes read GetBodyBytes;
    /// <summary>Content-Type 헤더.</summary>
    property ContentType: string read GetContentType;
    /// <summary>
    ///   연결 자체가 실패했을 때의 사유(<c>StatusCode = 0</c>). 취소면 <c>Cancelled</c>, 시간 초과면 <c>408</c> 로 시작한다. 응답을 받았으면 빈 문자열.
    /// </summary>
    property Error: string read GetError;
    /// <summary>실패의 종류와 원래 번호(<c>nfTimeout</c>·<c>nfTls</c>…). 응답을 받았으면 <c>nfNone</c>.</summary>
    property Failure: TNetError read GetFailure;
    /// <summary>응답 헤더 전체(값). 하나씩 보려면 <c>for … in Headers.ToArray</c>.</summary>
    property Headers: THttpHeaders read GetHeaders;
    /// <summary>상태 코드가 2xx 면 True.</summary>
    property IsSuccess: Boolean read GetIsSuccess;
    /// <summary>HTTP 상태 코드. 연결·전송이 실패했거나 취소됐으면 0.</summary>
    property StatusCode: Integer read GetStatusCode;
    /// <summary>상태 줄의 사유 문구.</summary>
    property StatusText: string read GetStatusText;
  end;

  /// <summary>응답 콜백.</summary>
  THttpReplyProc = reference to procedure(const AReply: IHttpReply);

  /// <summary>
  ///   진행 중인 요청(스트리밍). 끊거나 끝나기를 기다린다.
  /// </summary>
  IHttpCall = interface
    ['{9B4A2F63-1D0C-4C7E-8E25-7A6F0D3B5C19}']
    function GetIsDone: Boolean;
    function GetReply: IHttpReply;

    /// <summary>
    ///   요청을 끊는다. 이후 줄·이벤트는 넘어오지 않고 완료 콜백이 <c>Error = 'Cancelled'</c> 로 한 번 온다.
    /// </summary>
    /// <remarks>줄 콜백 안(네트워크 스레드)에서 불러도 된다. 이미 끝났으면 아무 일도 하지 않는다.</remarks>
    procedure Cancel;
    /// <summary>끝날 때까지 기다린다. 끝났으면 True, 시간이 다 됐으면 False.</summary>
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;

    /// <summary>끝났으면 True.</summary>
    property IsDone: Boolean read GetIsDone;
    /// <summary>끝난 뒤의 응답. 끝나기 전이면 nil.</summary>
    property Reply: IHttpReply read GetReply;
  end;

  /// <summary>
  ///   HTTP 요청 빌더. 이어 쓰기(fluent)로 꾸리고 <c>Send*</c>/<c>Download*</c> 로 보낸다.
  /// </summary>
  /// <remarks>
  ///   주의: 빌더는 보낸 뒤에도 그대로 남는다 — 같은 빌더로 다시 보내면 같은 요청이 한 번 더 간다.
  /// </remarks>
  IHttpRequestBuilder = interface
    ['{3E7B9C14-5A2D-4F80-B6C3-0D1E8A4F7B62}']
    function GetMethod: string;
    function GetUrl: string;

    /// <summary>HTTP 메서드(<c>GET</c>·<c>POST</c>… 대문자). 기본 <c>GET</c>.</summary>
    function Method(const AValue: string): IHttpRequestBuilder;
    /// <summary>요청 URL.</summary>
    function Url(const AValue: string): IHttpRequestBuilder;
    /// <summary>헤더 하나. 같은 이름이 있으면 바꾼다. 값이 비면 그 헤더를 뺀다.</summary>
    function Header(const AName, AValue: string): IHttpRequestBuilder;
    /// <summary>
    ///   <c>'Name: Value'</c> 줄들(CRLF·LF 구분)을 하나씩 <see cref="Header"/> 로 넣는다. 빈 줄·콜론 없는 줄은 건너뛴다.
    /// </summary>
    /// <remarks>주의: 앞서 넣은 헤더를 지우지 않는다(같은 이름만 바뀐다).</remarks>
    function Headers(const ARaw: string): IHttpRequestBuilder;
    /// <summary>Content-Type.</summary>
    function ContentType(const AValue: string): IHttpRequestBuilder;
    /// <summary>Accept.</summary>
    function Accept(const AValue: string): IHttpRequestBuilder;
    /// <summary><c>Authorization: Bearer &lt;토큰&gt;</c>.</summary>
    function Bearer(const AToken: string): IHttpRequestBuilder;
    /// <summary><c>Authorization: Basic</c>(RFC 7617, UTF-8).</summary>
    function BasicAuth(const AUser, APassword: string): IHttpRequestBuilder;
    /// <summary>User-Agent. 주지 않으면 클라이언트의 <c>UserAgent</c>.</summary>
    function UserAgent(const AValue: string): IHttpRequestBuilder;
    /// <summary>
    ///   시간 제한(ms): 마지막 송수신 뒤 이만큼 조용하면 끝낸다. 접속도 이보다 오래 기다리지 않는다. 주지 않으면 클라이언트의
    ///   <c>QuietMs</c>·<c>ConnectMs</c>, 0 이면 조용한 시간을 재지 않는다.
    /// </summary>
    function TimeoutMs(AValue: Integer): IHttpRequestBuilder;
    /// <summary>문자열 본문(UTF-8).</summary>
    function Body(const AValue: string): IHttpRequestBuilder;
    /// <summary>바이트 본문.</summary>
    function BodyBytes(const AValue: TBytes): IHttpRequestBuilder;
    /// <summary>JSON 본문(UTF-8). Content-Type 이 없으면 <c>application/json</c>.</summary>
    function Json(const AValue: string): IHttpRequestBuilder;
    /// <summary>JSON 객체를 직렬화해 본문으로. 객체는 호출자가 그대로 가진다.</summary>
    function JsonObject(const AObj: TJsonObject): IHttpRequestBuilder;

    /// <summary>
    ///   동기 전송. 응답이 다 올 때까지(또는 <c>TimeoutMs</c>·클라이언트의 <c>TotalMs</c>) 기다린다.
    /// </summary>
    /// <remarks>다른 요청의 완료 콜백 안에서 불러도 된다. 줄·이벤트 콜백 안에서는 그 연결이 콜백을 기다리므로 다른 연결이 있어야 한다.</remarks>
    function Send: IHttpReply;
    /// <summary>비동기 전송.</summary>
    /// <param name="ACallback">완료 콜백. 한 번 온다.</param>
    /// <param name="AOnMainThread">True(기본)면 <c>TThread.Queue</c> 로 메인 스레드에서, False 면 네트워크 스레드에서 부른다.</param>
    procedure SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean = True);
    /// <summary>
    ///   응답 본문을 받는 대로 줄 단위로 넘긴다(NDJSON, SSE 를 줄 그대로 다룰 때).
    /// </summary>
    /// <param name="AOnLine">2xx 응답의 줄마다. 줄바꿈(LF·CRLF·CR)은 빠져 있다.</param>
    /// <param name="AOnDone">끝(성공·실패·취소)에 한 번. 2xx 가 아니면 <c>Body</c> 에 오류 본문이 있다.</param>
    /// <param name="AOnMainThread">True 면 두 콜백 모두 메인 스레드로 넘긴다. 기본 False(네트워크 스레드).</param>
    function SendLines(const AOnLine: THttpLineProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    /// <summary>
    ///   응답 본문을 Server-Sent Events 로 해석해 이벤트마다 넘긴다(<c>Accept: text/event-stream</c> 이 없으면 넣는다).
    /// </summary>
    /// <param name="AOnEvent">2xx 응답의 이벤트마다.</param>
    /// <param name="AOnDone">끝에 한 번.</param>
    /// <param name="AOnMainThread">True 면 두 콜백 모두 메인 스레드로 넘긴다. 기본 False(네트워크 스레드).</param>
    function SendEvents(const AOnEvent: TSseEventProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    /// <summary>
    ///   2xx 응답 본문을 AStream 에 바로 쓴다(메모리에 다시 담지 않는다). 2xx 가 아니면 쓰지 않고 응답 <c>Body</c> 에 둔다.
    /// </summary>
    /// <param name="AStream">본문을 받을 스트림. 지금 위치부터 쓴다.</param>
    /// <param name="AProgress">진행률(선택). <b>부른 스레드에서</b> 약 50ms 마다와 끝에 한 번.</param>
    /// <param name="ACancel">취소 플래그(선택). <c>ACancel^ &lt;&gt; 0</c> 이 되면 끊는다.</param>
    function SendTo(AStream: TStream; const AProgress: THttpProgress = nil; ACancel: PInteger = nil): IHttpReply;
    /// <summary>
    ///   파일로 받는다. <c>&lt;경로&gt;.part</c> 에 받고 2xx 로 끝나면 목적지로 옮긴다(있으면 바꾼다).
    /// </summary>
    /// <param name="ADestPath">목적지 파일.</param>
    /// <param name="AProgress">진행률(선택). 부른 스레드에서 약 50ms 마다와 끝에 한 번.</param>
    /// <param name="ACancel">취소 플래그(선택).</param>
    /// <returns>응답. 2xx 가 아니면 목적지에 아무것도 만들지 않고 오류 본문을 <c>Body</c> 에 둔다.</returns>
    /// <exception cref="EHttpRequest">받은 파일을 목적지로 옮기지 못했다.</exception>
    function Download(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;
    /// <summary>
    ///   이어받기 다운로드. 끊기거나 취소되면 <c>.part</c>·<c>.part.meta</c> 를 남겨 다음 호출이 이어 받는다.
    /// </summary>
    /// <remarks>
    ///   <para>RFC 9110 §14.2·§13.1.5: 남은 <c>.part</c> 가 있고 meta 의 URL 이 같으면 <c>Range: bytes=&lt;크기&gt;-</c> 와
    ///   <c>If-Range</c>(강한 ETag, 없으면 Last-Modified)를 보낸다. 206 이고 <c>Content-Range</c> 시작이 맞으면 이어 쓰고,
    ///   200 이면(서버가 Range 를 무시했거나 원격 파일이 바뀌었으면) 처음부터 다시 쓴다.
    ///   <c>Content-Range</c> 가 맞지 않거나 416 이면 조각을 버리고 처음부터 한 번 더 받는다.</para>
    ///   <para>주의: 약한 ETag(<c>W/</c>)는 <c>If-Range</c> 에 쓸 수 없다. 검증값이 없으면 이어받지 않고 처음부터 받는다 —
    ///   바뀐 파일 뒤에 옛 조각을 이어 붙이지 않기 위해서다.</para>
    /// </remarks>
    function DownloadResumable(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;

    /// <summary>지금 메서드.</summary>
    property MethodName: string read GetMethod;
    /// <summary>지금 URL.</summary>
    property RequestUrl: string read GetUrl;
  end;

  /// <summary>요청 빌더를 만든다.</summary>
  THttpRequest = class
  public
    /// <summary>빈 요청(GET). AClient 가 nil 이면 <see cref="SharedClient"/>.</summary>
    class function New(AClient: THttpClient = nil): IHttpRequestBuilder; overload; static;
    /// <summary>메서드·URL 을 채운 요청.</summary>
    class function New(const AMethod, AUrl: string; AClient: THttpClient = nil): IHttpRequestBuilder; overload; static;
    /// <summary>
    ///   프로세스가 나눠 쓰는 클라이언트. 처음 부를 때 만들고 프로그램이 끝날 때 없앤다(<c>Free</c> 하지 않는다). 프록시는 그때의
    ///   <c>THttpClient.DefaultProxy</c> 다. 설정을 바꾸면 모두에게 먹는다.
    /// </summary>
    class function SharedClient: THttpClient; static;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.IOUtils,
  Net.Http.Proxy,
  Net.Http.Client.Tls;
{$ENDREGION}

const
  CANCELLED_TEXT = 'Cancelled';
  POLL_MS = 50;
  ERROR_BODY_CAP = 1 * 1024 * 1024;

type
  THttpReply = class(TInterfacedObject, IHttpReply)
  strict private
    FBody: TBytes;
    FError: string;
    FFailure: TNetError;
    FHeaders: THttpHeaders;
    FStatusCode: Integer;
    FStatusText: string;
  public
    class function From(const AReply: TClientReply; const ABody: TBytes; const AErrorText: string = ''): IHttpReply; static;

    function GetBody: string;
    function GetBodyBytes: TBytes;
    function GetContentType: string;
    function GetError: string;
    function GetFailure: TNetError;
    function GetHeaders: THttpHeaders;
    function GetIsSuccess: Boolean;
    function GetStatusCode: Integer;
    function GetStatusText: string;
    function GetHeader(const AName: string): string;
    function AsJson: TJsonBaseObject;
    function AsJsonObject: TJsonObject;
    function AsJsonArray: TJsonArray;
    procedure SaveToFile(const AFileName: string);
    procedure SaveToStream(AStream: TStream);
  end;

  /// <summary>스트리밍 요청 하나의 상태 — 취소할 손잡이·완료 신호·응답. 본문을 받는 것을 가진다.</summary>
  TStreamCall = class(TInterfacedObject, IHttpCall)
  strict private
    FCall: THttpCall;
    FCancelled: Boolean;
    FDone: TEvent;
    FLock: TCriticalSection;
    FReply: IHttpReply;
    FSink: THttpLineSink;
  public
    constructor Create(ASink: THttpLineSink);
    destructor Destroy; override;
    procedure Attach(const ACall: THttpCall);
    procedure Complete(const AReply: IHttpReply);
    procedure Cancel;
    function GetIsDone: Boolean;
    function GetReply: IHttpReply;
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;
    property Sink: THttpLineSink read FSink;
  end;

  /// <summary>2xx 본문을 어딘가로 옮기고, 그 밖의 본문은 (1MB 까지) 모아 두는 것.</summary>
  TTransferSink = class abstract(THttpBodySink)
  strict private
    FBody: TBytesStream;
    function GetBody: TBytes;
  strict protected
    procedure Keep(AData: PByte; ACount: Integer);
  public
    Received: Int64;
    Total: Int64;
    /// <summary>받는 쪽이 쓰지 못한 까닭. 비면 문제없다.</summary>
    WriteError: string;
    constructor Create;
    destructor Destroy; override;
    property Body: TBytes read GetBody;
  end;

  /// <summary>2xx 본문을 남의 스트림으로 흘린다.</summary>
  TPassSink = class(TTransferSink)
  strict private
    FPasses: Boolean;
    FTarget: TStream;
  public
    constructor Create(ATarget: TStream);
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); override;
    procedure Receive(AData: PByte; ACount: Integer); override;
  end;

  /// <summary>2xx 본문을 파일로 쓴다(206 이면 이어 쓴다).</summary>
  TFileSink = class(TTransferSink)
  strict private
    FFile: TFileStream;
    FKeeps: Boolean;
    FMetaPath: string;
    FPath: string;
    FResumeFrom: Int64;
    FUrl: string;
  public
    RangeMismatch: Boolean;
    constructor Create(const APath: string; AResumeFrom: Int64; const AMetaPath, AUrl: string);
    destructor Destroy; override;
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); override;
    procedure Receive(AData: PByte; ACount: Integer); override;
    procedure CloseFile;
  end;

  THttpRequestBuilder = class(TInterfacedObject, IHttpRequestBuilder)
  strict private
    FBody: TBytes;
    FClient: THttpClient;
    FHeaders: THttpHeaders;
    FMethod: string;
    FTimeoutMs: Integer;
    FUrl: string;
    function MakeRequest: TClientRequest;
    function ReceiveInto(ASink: TTransferSink; const AExtra: array of string; const AProgress: THttpProgress;
      ACancel: PInteger): IHttpReply;
    function ReceivePart(const ADestPath: string; const AProgress: THttpProgress; ACancel: PInteger;
      AResumable: Boolean; out AStartOver: Boolean): IHttpReply;
    function DoDownload(const ADestPath: string; const AProgress: THttpProgress; ACancel: PInteger;
      AResumable: Boolean): IHttpReply;
    function StartStream(ASink: THttpLineSink; const AOnDone: THttpReplyProc; AOnMainThread: Boolean): IHttpCall;
  public
    constructor Create(AClient: THttpClient);

    function GetMethod: string;
    function GetUrl: string;
    function Method(const AValue: string): IHttpRequestBuilder;
    function Url(const AValue: string): IHttpRequestBuilder;
    function Header(const AName, AValue: string): IHttpRequestBuilder;
    function Headers(const ARaw: string): IHttpRequestBuilder;
    function ContentType(const AValue: string): IHttpRequestBuilder;
    function Accept(const AValue: string): IHttpRequestBuilder;
    function Bearer(const AToken: string): IHttpRequestBuilder;
    function BasicAuth(const AUser, APassword: string): IHttpRequestBuilder;
    function UserAgent(const AValue: string): IHttpRequestBuilder;
    function TimeoutMs(AValue: Integer): IHttpRequestBuilder;
    function Body(const AValue: string): IHttpRequestBuilder;
    function BodyBytes(const AValue: TBytes): IHttpRequestBuilder;
    function Json(const AValue: string): IHttpRequestBuilder;
    function JsonObject(const AObj: TJsonObject): IHttpRequestBuilder;
    function Send: IHttpReply;
    procedure SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean = True);
    function SendLines(const AOnLine: THttpLineProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    function SendEvents(const AOnEvent: TSseEventProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    function SendTo(AStream: TStream; const AProgress: THttpProgress = nil; ACancel: PInteger = nil): IHttpReply;
    function Download(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;
    function DownloadResumable(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;
  end;

{$REGION 'helpers'}

/// <summary>실패를 읽을 글로. 시간 초과는 앞머리 408 로 가리는 코드가 있어 그 모양을 지킨다.</summary>
function ErrorTextOf(const AFailure: TNetError): string;
begin
  case AFailure.Kind of
    nfNone:
      Result := '';
    nfCancelled:
      Result := CANCELLED_TEXT;
    nfTimeout:
      Result := '408 Timeout: ' + AFailure.Text;
  else
    Result := AFailure.Text;
  end;
end;

/// <summary>Content-Range 의 시작과 전체 크기(모르면 -1). 형식이 틀리면 False.</summary>
function ParseContentRange(const AValue: string; out AStart, ATotal: Int64): Boolean;
begin
  // bytes 100-199/1000  또는  bytes 100-199/*
  AStart := -1;
  ATotal := -1;
  var LValue := Trim(AValue);
  if not LValue.StartsWith('bytes ', True) then
  begin
    Exit(False);
  end;

  LValue := Trim(LValue.Substring(6));
  var LDash := Pos('-', LValue);
  var LSlash := Pos('/', LValue);
  if (LDash <= 1) or (LSlash <= LDash) then
  begin
    Exit(False);
  end;

  if not TryStrToInt64(Copy(LValue, 1, LDash - 1), AStart) then
  begin
    Exit(False);
  end;

  var LTotal := Copy(LValue, LSlash + 1, MaxInt);
  if (LTotal <> '*') and not TryStrToInt64(LTotal, ATotal) then
  begin
    ATotal := -1;
  end;

  Result := True;
end;

function ReadMeta(const AMetaPath, AUrl: string; out AEtag, ALastModified: string; out ATotal: Int64): Boolean;
begin
  AEtag := '';
  ALastModified := '';
  ATotal := -1;
  if not FileExists(AMetaPath) then
  begin
    Exit(False);
  end;

  try
    var LBase := TJsonObject.Parse(TFile.ReadAllText(AMetaPath, TEncoding.UTF8));
    try
      if not (LBase is TJsonObject) then
      begin
        Exit(False);
      end;

      var LObj := TJsonObject(LBase);
      if (LObj.S['url'] <> AUrl) then
      begin
        Exit(False);
      end;

      AEtag := LObj.S['etag'];
      ALastModified := LObj.S['lastModified'];
      ATotal := LObj.L['total'];
      Result := True;
    finally
      LBase.Free;
    end;
  except
    Result := False;
  end;
end;

procedure WriteMeta(const AMetaPath, AUrl, AEtag, ALastModified: string; ATotal: Int64);
begin
  var LObj := TJsonObject.Create;
  try
    LObj.S['url'] := AUrl;
    LObj.S['etag'] := AEtag;
    LObj.S['lastModified'] := ALastModified;
    LObj.L['total'] := ATotal;
    TFile.WriteAllText(AMetaPath, LObj.ToJSON(False), TEncoding.UTF8);
  finally
    LObj.Free;
  end;
end;

procedure DeleteIfExists(const APath: string);
begin
  if FileExists(APath) then
  begin
    System.SysUtils.DeleteFile(APath);
  end;
end;

{$ENDREGION}

{$REGION 'THttpReply'}

class function THttpReply.From(const AReply: TClientReply; const ABody: TBytes; const AErrorText: string): IHttpReply;
begin
  var Reply := THttpReply.Create;
  Result := Reply;
  Reply.FFailure := AReply.Failure;
  // 머리를 받은 뒤에 끊긴 응답도 실패다 — 상태 0 으로 알려 반쪽 본문을 온전한 것으로 읽지 않게 한다.
  if not AReply.Failure.Ok then
  begin
    Reply.FError := if AErrorText <> '' then AErrorText else ErrorTextOf(AReply.Failure);
    Exit;
  end;

  Reply.FStatusCode := AReply.StatusCode;
  Reply.FStatusText := AReply.Reason;
  Reply.FHeaders := AReply.Headers;
  Reply.FBody := ABody;
end;

function THttpReply.AsJson: TJsonBaseObject;
begin
  try
    Result := TJsonObject.Parse(GetBody);
  except
    Result := nil;
  end;
end;

function THttpReply.AsJsonArray: TJsonArray;
begin
  var LBase := AsJson;
  if (LBase is TJsonArray) then
  begin
    Exit(TJsonArray(LBase));
  end;

  LBase.Free;
  Result := nil;
end;

function THttpReply.AsJsonObject: TJsonObject;
begin
  var LBase := AsJson;
  if (LBase is TJsonObject) then
  begin
    Exit(TJsonObject(LBase));
  end;

  LBase.Free;
  Result := nil;
end;

function THttpReply.GetBody: string;
begin
  if (Length(FBody) = 0) then
  begin
    Exit('');
  end;

  var LCharset := '';
  for var LPart in GetContentType.Split([';']) do
  begin
    var LTrim := Trim(LPart);
    if LTrim.StartsWith('charset=', True) then
    begin
      LCharset := Trim(LTrim.Substring(8)).DeQuotedString('"');
    end;
  end;

  if (LCharset = '') or SameText(LCharset, 'utf-8') or SameText(LCharset, 'utf8') then
  begin
    Exit(TEncoding.UTF8.GetString(FBody));
  end;

  var LEncoding: TEncoding;
  try
    LEncoding := TEncoding.GetEncoding(LCharset);
  except
    LEncoding := nil;
  end;

  if (LEncoding = nil) then
  begin
    Exit(TEncoding.UTF8.GetString(FBody));
  end;

  try
    Result := LEncoding.GetString(FBody);
  finally
    if not TEncoding.IsStandardEncoding(LEncoding) then
    begin
      LEncoding.Free;
    end;
  end;
end;

function THttpReply.GetBodyBytes: TBytes;
begin
  Result := FBody;
end;

function THttpReply.GetContentType: string;
begin
  Result := FHeaders['Content-Type'];
end;

function THttpReply.GetError: string;
begin
  Result := FError;
end;

function THttpReply.GetHeader(const AName: string): string;
begin
  Result := FHeaders[AName];
end;

function THttpReply.GetFailure: TNetError;
begin
  Result := FFailure;
end;

function THttpReply.GetHeaders: THttpHeaders;
begin
  Result := FHeaders;
end;

function THttpReply.GetIsSuccess: Boolean;
begin
  Result := (FStatusCode >= 200) and (FStatusCode < 300);
end;

function THttpReply.GetStatusCode: Integer;
begin
  Result := FStatusCode;
end;

function THttpReply.GetStatusText: string;
begin
  Result := FStatusText;
end;

procedure THttpReply.SaveToFile(const AFileName: string);
begin
  TFile.WriteAllBytes(AFileName, FBody);
end;

procedure THttpReply.SaveToStream(AStream: TStream);
begin
  if (Length(FBody) > 0) then
  begin
    AStream.WriteBuffer(FBody[0], Length(FBody));
  end;
end;

{$ENDREGION}

{$REGION 'TStreamCall'}

constructor TStreamCall.Create(ASink: THttpLineSink);
begin
  inherited Create;
  FSink := ASink;
  FLock := TCriticalSection.Create;
  FDone := TEvent.Create(nil, True, False, '');
end;

destructor TStreamCall.Destroy;
begin
  FSink.Free;
  FDone.Free;
  FLock.Free;
  inherited;
end;

procedure TStreamCall.Attach(const ACall: THttpCall);
begin
  var IsLate: Boolean;
  FLock.Enter;
  try
    FCall := ACall;
    IsLate := FCancelled;
  finally
    FLock.Leave;
  end;

  // 손잡이를 받기 전에 줄 콜백이 끊었다
  if IsLate then
  begin
    ACall.Cancel;
  end;
end;

procedure TStreamCall.Cancel;
begin
  var Call: THttpCall;
  FLock.Enter;
  try
    if FCancelled or (FReply <> nil) then
    begin
      Exit;
    end;

    FCancelled := True;
    Call := FCall;
  finally
    FLock.Leave;
  end;

  FSink.Cancel;
  Call.Cancel;
end;

procedure TStreamCall.Complete(const AReply: IHttpReply);
begin
  FLock.Enter;
  try
    FReply := AReply;
  finally
    FLock.Leave;
  end;

  FDone.SetEvent;
end;

function TStreamCall.GetIsDone: Boolean;
begin
  Result := (FDone.WaitFor(0) = wrSignaled);
end;

function TStreamCall.GetReply: IHttpReply;
begin
  FLock.Enter;
  try
    Result := FReply;
  finally
    FLock.Leave;
  end;
end;

function TStreamCall.WaitFor(ATimeoutMs: Cardinal): Boolean;
begin
  Result := (FDone.WaitFor(ATimeoutMs) = wrSignaled);
end;

{$ENDREGION}

{$REGION 'TTransferSink'}

constructor TTransferSink.Create;
begin
  inherited Create;
  FBody := TBytesStream.Create;
  Total := -1;
end;

destructor TTransferSink.Destroy;
begin
  FBody.Free;
  inherited;
end;

function TTransferSink.GetBody: TBytes;
begin
  Result := Copy(FBody.Bytes, 0, FBody.Size);
end;

procedure TTransferSink.Keep(AData: PByte; ACount: Integer);
begin
  var Room := Int64(ERROR_BODY_CAP) - FBody.Size;
  if (Room > 0) then
  begin
    FBody.WriteBuffer(AData^, if ACount < Room then ACount else Integer(Room));
  end;
end;

{$ENDREGION}

{$REGION 'TPassSink'}

constructor TPassSink.Create(ATarget: TStream);
begin
  inherited Create;
  FTarget := ATarget;
end;

procedure TPassSink.ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders);
begin
  FPasses := (AStatusCode >= 200) and (AStatusCode < 300);
  Total := StrToInt64Def(AHeaders['Content-Length'], -1);
end;

procedure TPassSink.Receive(AData: PByte; ACount: Integer);
begin
  if not FPasses then
  begin
    Keep(AData, ACount);
    Exit;
  end;

  try
    FTarget.WriteBuffer(AData^, ACount);
  except
    // 더 받아도 쓸 곳이 없다 — 요청을 여기서 끝낸다
    on E: Exception do
    begin
      WriteError := E.Message;
      raise;
    end;
  end;
  Inc(Received, ACount);
end;

{$ENDREGION}

{$REGION 'TFileSink'}

constructor TFileSink.Create(const APath: string; AResumeFrom: Int64; const AMetaPath, AUrl: string);
begin
  inherited Create;
  FPath := APath;
  FResumeFrom := AResumeFrom;
  FMetaPath := AMetaPath;
  FUrl := AUrl;
end;

destructor TFileSink.Destroy;
begin
  CloseFile;
  inherited;
end;

procedure TFileSink.CloseFile;
begin
  FreeAndNil(FFile);
end;

procedure TFileSink.ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders);
begin
  FKeeps := (AStatusCode < 200) or (AStatusCode >= 300);
  if FKeeps then
  begin
    Exit;
  end;

  try
    if (AStatusCode = 206) then
    begin
      var RangeStart, RangeTotal: Int64;
      if (FResumeFrom <= 0) or not ParseContentRange(AHeaders['Content-Range'], RangeStart, RangeTotal)
        or (RangeStart <> FResumeFrom) then
      begin
        // 주의: 요청한 자리에서 시작하지 않는 조각을 이어 붙이면 파일이 조용히 깨진다 — 받지 않고 처음부터 다시 받게 한다.
        RangeMismatch := True;
        Exit;
      end;

      FFile := TFileStream.Create(FPath, fmOpenReadWrite or fmShareDenyWrite);
      FFile.Size := FResumeFrom;
      FFile.Seek(0, soEnd);
      Received := FResumeFrom;
      Total := RangeTotal;
    end
    else
    begin
      FFile := TFileStream.Create(FPath, fmCreate or fmShareDenyWrite);
      Total := StrToInt64Def(AHeaders['Content-Length'], -1);
    end;

    if (FMetaPath <> '') then
    begin
      WriteMeta(FMetaPath, FUrl, AHeaders['ETag'], AHeaders['Last-Modified'], Total);
    end;
  except
    on E: Exception do
    begin
      WriteError := E.Message;
      CloseFile;
      raise;
    end;
  end;
end;

procedure TFileSink.Receive(AData: PByte; ACount: Integer);
begin
  if FKeeps then
  begin
    Keep(AData, ACount);
  end;

  if (FFile = nil) then
  begin
    Exit;
  end;

  try
    FFile.WriteBuffer(AData^, ACount);
    Inc(Received, ACount);
  except
    // 더 받아도 쓸 곳이 없다 — 요청을 여기서 끝낸다
    on E: Exception do
    begin
      WriteError := E.Message;
      CloseFile;
      raise;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'THttpRequestBuilder'}

constructor THttpRequestBuilder.Create(AClient: THttpClient);
begin
  inherited Create;
  FClient := if AClient <> nil then AClient else THttpRequest.SharedClient;
  FMethod := 'GET';
  FTimeoutMs := -1;
end;

function THttpRequestBuilder.Accept(const AValue: string): IHttpRequestBuilder;
begin
  Result := Header('Accept', AValue);
end;

function THttpRequestBuilder.BasicAuth(const AUser, APassword: string): IHttpRequestBuilder;
begin
  Result := Header('Authorization', BasicAuthorization(AUser, APassword));
end;

function THttpRequestBuilder.Bearer(const AToken: string): IHttpRequestBuilder;
begin
  Result := Header('Authorization', 'Bearer ' + AToken);
end;

function THttpRequestBuilder.Body(const AValue: string): IHttpRequestBuilder;
begin
  FBody := TEncoding.UTF8.GetBytes(AValue);
  Result := Self;
end;

function THttpRequestBuilder.BodyBytes(const AValue: TBytes): IHttpRequestBuilder;
begin
  FBody := AValue;
  Result := Self;
end;

function THttpRequestBuilder.ContentType(const AValue: string): IHttpRequestBuilder;
begin
  Result := Header('Content-Type', AValue);
end;

function THttpRequestBuilder.GetMethod: string;
begin
  Result := FMethod;
end;

function THttpRequestBuilder.GetUrl: string;
begin
  Result := FUrl;
end;

function THttpRequestBuilder.Header(const AName, AValue: string): IHttpRequestBuilder;
begin
  if (AValue = '') then
  begin
    FHeaders.Remove(AName);
  end
  else
  begin
    FHeaders[AName] := AValue;
  end;

  Result := Self;
end;

function THttpRequestBuilder.Headers(const ARaw: string): IHttpRequestBuilder;
begin
  for var LLine in ARaw.Replace(#13#10, #10).Split([#10]) do
  begin
    var LColon := Pos(':', LLine);
    if (LColon <= 1) then
    begin
      Continue;
    end;

    Header(Trim(Copy(LLine, 1, LColon - 1)), Trim(Copy(LLine, LColon + 1, MaxInt)));
  end;

  Result := Self;
end;

function THttpRequestBuilder.Json(const AValue: string): IHttpRequestBuilder;
begin
  if (FHeaders['Content-Type'] = '') then
  begin
    FHeaders['Content-Type'] := 'application/json';
  end;

  Result := Body(AValue);
end;

function THttpRequestBuilder.JsonObject(const AObj: TJsonObject): IHttpRequestBuilder;
begin
  if (AObj = nil) then
  begin
    Result := Json('{}');
  end
  else
  begin
    Result := Json(AObj.ToJSON(True));
  end;
end;

function THttpRequestBuilder.Method(const AValue: string): IHttpRequestBuilder;
begin
  FMethod := UpperCase(Trim(AValue));
  if (FMethod = '') then
  begin
    FMethod := 'GET';
  end;

  Result := Self;
end;

function THttpRequestBuilder.Url(const AValue: string): IHttpRequestBuilder;
begin
  FUrl := AValue;
  Result := Self;
end;

function THttpRequestBuilder.TimeoutMs(AValue: Integer): IHttpRequestBuilder;
begin
  FTimeoutMs := AValue;
  Result := Self;
end;

function THttpRequestBuilder.UserAgent(const AValue: string): IHttpRequestBuilder;
begin
  Result := Header('User-Agent', AValue);
end;

function THttpRequestBuilder.MakeRequest: TClientRequest;
begin
  if (FUrl = '') then
  begin
    raise EHttpRequest.Create('URL is empty');
  end;

  Result := TClientRequest.Make(FMethod, FUrl);
  Result.Headers := FHeaders;
  if (Length(FBody) > 0) then
  begin
    Result.SetBytes(FBody);
  end;

  if (FTimeoutMs >= 0) then
  begin
    Result.QuietMs := FTimeoutMs;
    if (FTimeoutMs > 0) and ((FClient.ConnectMs = 0) or (FTimeoutMs < FClient.ConnectMs)) then
    begin
      Result.ConnectMs := FTimeoutMs;
    end;
  end;
end;

function THttpRequestBuilder.Send: IHttpReply;
begin
  var Reply := FClient.Send(MakeRequest);
  Result := THttpReply.From(Reply, Reply.Body);
end;

procedure THttpRequestBuilder.SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean);
begin
  FClient.Start(MakeRequest,
    procedure(const AReply: TClientReply)
    begin
      if not Assigned(ACallback) then
      begin
        Exit;
      end;

      var Reply := THttpReply.From(AReply, AReply.Body);
      if AOnMainThread then
      begin
        TThread.Queue(nil,
          procedure
          begin
            ACallback(Reply);
          end);
      end
      else
      begin
        ACallback(Reply);
      end;
    end);
end;

function THttpRequestBuilder.StartStream(ASink: THttpLineSink; const AOnDone: THttpReplyProc;
  AOnMainThread: Boolean): IHttpCall;
begin
  var Call := TStreamCall.Create(ASink);
  Result := Call;
  var Kept: IHttpCall := Call;   // 완료까지 상태 객체를 살려 둔다
  var Request := MakeRequest;
  ASink.Connect(Request);
  Call.Attach(FClient.Start(Request,
    procedure(const AReply: TClientReply)
    begin
      Call.Sink.ReplyEnded(AReply);
      Call.Sink.Finish;
      var Reply := THttpReply.From(AReply, Call.Sink.Body);
      Call.Complete(Reply);
      Kept := nil;
      if not Assigned(AOnDone) then
      begin
        Exit;
      end;

      if AOnMainThread then
      begin
        TThread.Queue(nil,
          procedure
          begin
            AOnDone(Reply);
          end);
      end
      else
      begin
        AOnDone(Reply);
      end;
    end));
end;

function THttpRequestBuilder.SendEvents(const AOnEvent: TSseEventProc; const AOnDone: THttpReplyProc;
  AOnMainThread: Boolean): IHttpCall;
begin
  if (FHeaders['Accept'] = '') then
  begin
    FHeaders['Accept'] := 'text/event-stream';
  end;

  var LOnEvent: TSseEventProc := AOnEvent;
  if AOnMainThread and Assigned(AOnEvent) then
  begin
    LOnEvent :=
      procedure(const AEvent: TSseEvent)
      begin
        var LEvent := AEvent;
        TThread.Queue(nil,
          procedure
          begin
            AOnEvent(LEvent);
          end);
      end;
  end;

  Result := StartStream(THttpSseSink.Create(LOnEvent), AOnDone, AOnMainThread);
end;

function THttpRequestBuilder.SendLines(const AOnLine: THttpLineProc; const AOnDone: THttpReplyProc;
  AOnMainThread: Boolean): IHttpCall;
begin
  var LOnLine: THttpLineProc := AOnLine;
  if AOnMainThread and Assigned(AOnLine) then
  begin
    LOnLine :=
      procedure(const ALine: string)
      begin
        var LLine := ALine;
        TThread.Queue(nil,
          procedure
          begin
            AOnLine(LLine);
          end);
      end;
  end;

  Result := StartStream(THttpLinesSink.Create(LOnLine), AOnDone, AOnMainThread);
end;

function THttpRequestBuilder.ReceiveInto(ASink: TTransferSink; const AExtra: array of string;
  const AProgress: THttpProgress; ACancel: PInteger): IHttpReply;
var
  Reply: TClientReply;
begin
  var Request := MakeRequest;
  var I := 0;
  while (I + 1 <= High(AExtra)) do
  begin
    Request.Headers[AExtra[I]] := AExtra[I + 1];
    Inc(I, 2);
  end;

  ASink.Connect(Request);
  if not Assigned(AProgress) and (ACancel = nil) then
  begin
    Reply := FClient.Send(Request);
  end
  else
  begin
    var Done := TEvent.Create(nil, True, False, '');
    try
      var Call := FClient.Start(Request,
        procedure(const AReply: TClientReply)
        begin
          Reply := AReply;
          Done.SetEvent;
        end);

      // 진행률은 부른 스레드에서 알린다. 콜백이 예외를 던져도 요청이 끝나기 전에 받는 쪽을 놓으면 안 된다.
      try
        while (Done.WaitFor(POLL_MS) <> wrSignaled) do
        begin
          if (ACancel <> nil) and (ACancel^ <> 0) then
          begin
            Call.Cancel;
          end;

          if Assigned(AProgress) then
          begin
            AProgress(ASink.Received, ASink.Total);
          end;
        end;
      except
        Call.Cancel;
        Done.WaitFor(INFINITE);
        raise;
      end;
    finally
      Done.Free;
    end;
  end;

  try
    ASink.ReplyEnded(Reply);
  except
    // 본문이 없는 응답의 파일을 만들지 못했다 — 부른 쪽이 WriteError 로 알린다
    if (ASink.WriteError = '') then
    begin
      raise;
    end;
  end;

  Result := THttpReply.From(Reply, ASink.Body, ASink.WriteError);
end;

function THttpRequestBuilder.SendTo(AStream: TStream; const AProgress: THttpProgress;
  ACancel: PInteger): IHttpReply;
begin
  if (AStream = nil) then
  begin
    raise EHttpRequest.Create('SendTo: stream is nil');
  end;

  var Sink := TPassSink.Create(AStream);
  try
    Result := ReceiveInto(Sink, [], AProgress, ACancel);
    if Assigned(AProgress) and Result.IsSuccess then
    begin
      AProgress(Sink.Received, Sink.Total);
    end;
  finally
    Sink.Free;
  end;
end;

/// <summary>한 번 받아 본다. AStartOver 면 남은 조각이 쓸모없어 지웠다 — 처음부터 다시 받아야 한다.</summary>
function THttpRequestBuilder.ReceivePart(const ADestPath: string; const AProgress: THttpProgress; ACancel: PInteger;
  AResumable: Boolean; out AStartOver: Boolean): IHttpReply;
begin
  AStartOver := False;
  var PartPath := ADestPath + '.part';
  var MetaPath := PartPath + '.meta';
  var Offset: Int64 := 0;
  var Validator := '';
  if AResumable and FileExists(PartPath) then
  begin
    var Etag, LastModified: string;
    var PartTotal: Int64;
    if ReadMeta(MetaPath, FUrl, Etag, LastModified, PartTotal) then
    begin
      // RFC 9110 §13.1.5: If-Range 에는 강한 ETag 나 Last-Modified 만 쓸 수 있다
      Validator := if (Etag <> '') and not Etag.StartsWith('W/') then Etag else LastModified;
      if (Validator <> '') then
      begin
        Offset := TFile.GetSize(PartPath);
      end;
    end;
  end;

  var Extra: TArray<string> := ['Accept-Encoding', 'identity'];
  if (Offset > 0) then
  begin
    Extra := Extra + ['Range', Format('bytes=%d-', [Offset]), 'If-Range', Validator];
  end;

  var Sink := TFileSink.Create(PartPath, Offset, if AResumable then MetaPath else '', FUrl);
  try
    Result := ReceiveInto(Sink, Extra, AProgress, ACancel);
    Sink.CloseFile;

    if (Sink.WriteError <> '') or (Result.StatusCode = 0) then
    begin
      // 끊겼으면 이어받기 조각을 남긴다(다음 호출이 이어 받는다)
      if not AResumable then
      begin
        DeleteIfExists(PartPath);
      end;

      if (Sink.WriteError <> '') then
      begin
        raise EHttpRequest.CreateFmt('Download: cannot write %s (%s)', [PartPath, Sink.WriteError]);
      end;

      Exit;
    end;

    if Sink.RangeMismatch or ((Result.StatusCode = 416) and (Offset > 0)) then
    begin
      DeleteIfExists(PartPath);
      DeleteIfExists(MetaPath);
      AStartOver := True;
      Exit;
    end;

    if not Result.IsSuccess then
    begin
      if not AResumable then
      begin
        DeleteIfExists(PartPath);
      end;

      Exit;
    end;

    if Assigned(AProgress) then
    begin
      AProgress(Sink.Received, Sink.Total);
    end;
  finally
    Sink.Free;
  end;

  DeleteIfExists(MetaPath);
  DeleteIfExists(ADestPath);
  if not RenameFile(PartPath, ADestPath) then
  begin
    raise EHttpRequest.CreateFmt('Download: cannot move %s to %s (%s)',
      [PartPath, ADestPath, SysErrorMessage(GetLastOSError)]);
  end;
end;

function THttpRequestBuilder.DoDownload(const ADestPath: string; const AProgress: THttpProgress;
  ACancel: PInteger; AResumable: Boolean): IHttpReply;
begin
  if (ADestPath = '') then
  begin
    raise EHttpRequest.Create('Download: destination path is empty');
  end;

  var DestFolder := ExtractFileDir(ADestPath);
  if (DestFolder <> '') then
  begin
    ForceDirectories(DestFolder);
  end;

  var StartOver: Boolean;
  Result := ReceivePart(ADestPath, AProgress, ACancel, AResumable, StartOver);
  if StartOver then
  begin
    Result := ReceivePart(ADestPath, AProgress, ACancel, AResumable, StartOver);
  end;
end;

function THttpRequestBuilder.Download(const ADestPath: string; const AProgress: THttpProgress;
  ACancel: PInteger): IHttpReply;
begin
  Result := DoDownload(ADestPath, AProgress, ACancel, False);
end;

function THttpRequestBuilder.DownloadResumable(const ADestPath: string; const AProgress: THttpProgress;
  ACancel: PInteger): IHttpReply;
begin
  Result := DoDownload(ADestPath, AProgress, ACancel, True);
end;

{$ENDREGION}

{$REGION 'THttpRequest'}

var
  Shared: THttpClient;

class function THttpRequest.SharedClient: THttpClient;
begin
  Result := Shared;
  if (Result <> nil) then
  begin
    Exit;
  end;

  Result := THttpClient.Create;
  if (AtomicCmpExchange(Pointer(Shared), Pointer(Result), nil) <> nil) then
  begin
    // 다른 스레드가 먼저 만들었다
    Result.Free;
    Result := Shared;
  end;
end;

class function THttpRequest.New(AClient: THttpClient): IHttpRequestBuilder;
begin
  Result := THttpRequestBuilder.Create(AClient);
end;

class function THttpRequest.New(const AMethod, AUrl: string; AClient: THttpClient): IHttpRequestBuilder;
begin
  Result := THttpRequestBuilder.Create(AClient).Method(AMethod).Url(AUrl);
end;

{$ENDREGION}

initialization
  if not Assigned(THttpClient.DefaultTlsFactory) then
  begin
    THttpClient.DefaultTlsFactory := OpenSslTls;
  end;

finalization
  // 도는 콜백이 끝나지 않아도 프로그램은 끝나야 한다: FreeLater 는 기다리지 않는다
  if (Shared <> nil) then
  begin
    Shared.FreeLater;
    Shared := nil;
  end;

end.
