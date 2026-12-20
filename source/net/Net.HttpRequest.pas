/// <summary>
///   <c>Net.HttpClient</c> 위의 요청 빌더 — 헤더·본문을 이어 쓰고 동기·비동기·줄 스트리밍·파일 다운로드로 보낸다.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>THttpRequest.New</c> → <c>IHttpRequestBuilder</c>: <c>Method</c>·<c>Url</c>·<c>Header</c>·<c>Bearer</c>·<c>Json</c>… 를 이어 쓴다.</item>
///     <item><c>Send</c> 동기, <c>SendAsync</c> 비동기, <c>SendLines</c>/<c>SendEvents</c> 줄·SSE 스트리밍, <c>SendTo</c> 스트림으로,
///       <c>Download</c>/<c>DownloadResumable</c> 파일로(진행률·취소·이어받기).</item>
///     <item><c>IHttpReply</c> — 상태·헤더·본문(문자열/바이트/JSON). 연결 자체가 실패하면 <c>StatusCode = 0</c>, 사유는 <c>Error</c>.</item>
///   </list>
///   <para>클라이언트를 주지 않으면 <c>THttpClient.Default</c>(프로세스 공용)를 쓴다. 시간 제한·프록시·인증서 검증은
///   클라이언트 단위 설정이라, 다른 값이 필요하면 그 값으로 만든 <c>IHttpClient</c> 를 오래 들고 쓰며 넘긴다.</para>
///   <para>주의: 클라이언트를 요청마다 새로 만들지 않는다 — 클라이언트 하나가 IO 스레드를 띄운다.</para>
/// </remarks>
unit Net.HttpRequest;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,

  System.Json,
  Net.HttpParams,
  Net.HttpClient,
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
    function GetHeaders: THttpHeader;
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
    ///   연결 자체가 실패했을 때의 사유(<c>StatusCode = 0</c>). 취소면 <c>Cancelled</c>. 응답을 받았으면 빈 문자열.
    /// </summary>
    property Error: string read GetError;
    /// <summary>응답 헤더 전체. 응답 객체가 가진다(Free 하지 않는다).</summary>
    property Headers: THttpHeader read GetHeaders;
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
    /// <remarks>줄 콜백 안(IO 스레드)에서 불러도 된다. 이미 끝났으면 아무 일도 하지 않는다.</remarks>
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
    /// <summary>User-Agent. 주지 않으면 <c>SC_HTTP_CLIENT_NAME</c>.</summary>
    function UserAgent(const AValue: string): IHttpRequestBuilder;
    /// <summary>문자열 본문(UTF-8).</summary>
    function Body(const AValue: string): IHttpRequestBuilder;
    /// <summary>바이트 본문.</summary>
    function BodyBytes(const AValue: TBytes): IHttpRequestBuilder;
    /// <summary>JSON 본문(UTF-8). Content-Type 이 없으면 <c>application/json</c>.</summary>
    function Json(const AValue: string): IHttpRequestBuilder;
    /// <summary>JSON 객체를 직렬화해 본문으로. 객체는 호출자가 그대로 가진다.</summary>
    function JsonObject(const AObj: TJsonObject): IHttpRequestBuilder;

    /// <summary>
    ///   동기 전송. 응답이 다 올 때까지(또는 클라이언트 <c>TimeoutMs</c>·<c>DeadlineMs</c>) 기다린다.
    /// </summary>
    /// <remarks>주의: IO 스레드(다른 요청의 콜백) 안에서 부르면 교착한다.</remarks>
    function Send: IHttpReply;
    /// <summary>비동기 전송.</summary>
    /// <param name="ACallback">완료 콜백. 한 번 온다.</param>
    /// <param name="AOnMainThread">True(기본)면 <c>TThread.Queue</c> 로 메인 스레드에서, False 면 IO 스레드에서 부른다.</param>
    procedure SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean = True);
    /// <summary>
    ///   응답 본문을 받는 대로 줄 단위로 넘긴다(NDJSON, SSE 를 줄 그대로 다룰 때).
    /// </summary>
    /// <param name="AOnLine">2xx 응답의 줄마다. 줄바꿈(LF·CRLF·CR)은 빠져 있다.</param>
    /// <param name="AOnDone">끝(성공·실패·취소)에 한 번. 2xx 가 아니면 <c>Body</c> 에 오류 본문이 있다.</param>
    /// <param name="AOnMainThread">True 면 두 콜백 모두 메인 스레드로 넘긴다. 기본 False(IO 스레드).</param>
    function SendLines(const AOnLine: THttpLineProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    /// <summary>
    ///   응답 본문을 Server-Sent Events 로 해석해 이벤트마다 넘긴다(<c>Accept: text/event-stream</c> 이 없으면 넣는다).
    /// </summary>
    /// <param name="AOnEvent">2xx 응답의 이벤트마다.</param>
    /// <param name="AOnDone">끝에 한 번.</param>
    /// <param name="AOnMainThread">True 면 두 콜백 모두 메인 스레드로 넘긴다. 기본 False(IO 스레드).</param>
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
    /// <summary>빈 요청(GET). AClient 가 nil 이면 <c>THttpClient.Default</c>.</summary>
    class function New(const AClient: IHttpClient = nil): IHttpRequestBuilder; overload; static;
    /// <summary>메서드·URL 을 채운 요청.</summary>
    class function New(const AMethod, AUrl: string; const AClient: IHttpClient = nil): IHttpRequestBuilder; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.NetEncoding,
  System.IOUtils;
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
    FHeaders: THttpHeader;
    FStatusCode: Integer;
    FStatusText: string;
  public
    constructor Create;
    destructor Destroy; override;
    class function From(const AResp: IHttpClientResponse; const ABody: TBytes; ABodyFromResponse: Boolean;
      ACancelled: Boolean): IHttpReply; static;
    class function Failed(const AError: string): IHttpReply; static;

    function GetBody: string;
    function GetBodyBytes: TBytes;
    function GetContentType: string;
    function GetError: string;
    function GetHeaders: THttpHeader;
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

  /// <summary>요청 하나의 상태 — 연결(취소용)·완료 신호·응답. 스트리밍 응답 스트림을 가진다.</summary>
  THttpCall = class(TInterfacedObject, IHttpCall)
  strict private
    FCancelled: Integer;
    FConnection: IHttpClientConnection;
    FDone: TEvent;
    FLock: TCriticalSection;
    FReply: IHttpReply;
    FSink: TStream;
  public
    constructor Create(ASink: TStream);
    destructor Destroy; override;
    procedure Attach(const AConnection: IHttpClientConnection);
    procedure Complete(const AReply: IHttpReply);
    function IsCancelled: Boolean;
    procedure Cancel;
    function GetIsDone: Boolean;
    function GetReply: IHttpReply;
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;
    property Sink: TStream read FSink;
  end;

  /// <summary>2xx 본문을 남의 스트림으로 흘리고, 그 밖의 본문은 모아 둔다.</summary>
  THttpPassSink = class(THttpResponseSink)
  strict private
    FBody: TBytesStream;
    FCall: THttpCall;
    FPass: Boolean;
    FStartPos: Int64;
    FTarget: TStream;
  protected
    procedure SetSize(const NewSize: Int64); override;
  public
    Received: Int64;
    Total: Int64;
    StatusCode: Integer;
    constructor Create(ATarget: TStream);
    destructor Destroy; override;
    procedure ResponseStarted(const AStatusCode: Integer; const AHeader: THttpHeader); override;
    function MaxBodySize: Int64; override;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Body: TBytes;
    property Call: THttpCall read FCall write FCall;
  end;

  /// <summary>2xx 본문을 파일로 쓴다(206 이면 이어 쓴다). 그 밖의 본문은 모아 둔다.</summary>
  THttpFileSink = class(THttpResponseSink)
  strict private
    FBody: TBytesStream;
    FFile: TFileStream;
    FMetaPath: string;
    FPath: string;
    FResumeFrom: Int64;
    FUrl: string;
    procedure CloseFile;
  protected
    procedure SetSize(const NewSize: Int64); override;
  public
    Appended: Boolean;
    FileError: string;
    RangeMismatch: Boolean;
    Received: Int64;
    StatusCode: Integer;
    Total: Int64;
    Wrote: Boolean;
    constructor Create(const APath: string; AResumeFrom: Int64; const AMetaPath, AUrl: string);
    destructor Destroy; override;
    procedure ResponseStarted(const AStatusCode: Integer; const AHeader: THttpHeader); override;
    function MaxBodySize: Int64; override;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    procedure Finish;
    function Body: TBytes;
  end;

  THttpRequestBuilder = class(TInterfacedObject, IHttpRequestBuilder)
  strict private
    FBody: TBytes;
    FClient: IHttpClient;
    FHeaders: THttpHeader;
    FMethod: string;
    FUrl: string;
    function CopyHeaders(const AExtra: array of string): THttpHeader;
    function DoDownload(const ADestPath: string; const AProgress: THttpProgress; ACancel: PInteger;
      AResumable: Boolean): IHttpReply;
    procedure Start(const ACall: THttpCall; const AExtra: array of string; const AOnDone: THttpResponseProc);
    function RunSync(const ACall: THttpCall; const AExtra: array of string; const APoll: TProc;
      ACancel: PInteger): IHttpClientResponse;
    function StartStream(const ASink: THttpLineSink; const AOnDone: THttpReplyProc;
      AOnMainThread: Boolean): IHttpCall;
  public
    constructor Create(const AClient: IHttpClient);
    destructor Destroy; override;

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

function StreamBytes(const AStream: TStream): TBytes;
begin
  Result := nil;
  if (AStream = nil) or (AStream.Size <= 0) then
  begin
    Exit;
  end;

  SetLength(Result, AStream.Size);
  AStream.Position := 0;
  AStream.ReadBuffer(Result[0], Length(Result));
end;

function IsTransportFailure(const AResp: IHttpClientResponse): Boolean;
begin
  // 주의: 클라이언트는 연결·전송 실패도 상태 코드(400·408)를 단 응답으로 알린다. 연결이 없는 응답이 그것이다.
  Result := (AResp = nil) or (AResp.Connection = nil);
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

constructor THttpReply.Create;
begin
  inherited Create;
  FHeaders := THttpHeader.Create;
end;

destructor THttpReply.Destroy;
begin
  FHeaders.Free;
  inherited;
end;

class function THttpReply.Failed(const AError: string): IHttpReply;
begin
  var LReply := THttpReply.Create;
  LReply.FError := AError;
  Result := LReply;
end;

class function THttpReply.From(const AResp: IHttpClientResponse; const ABody: TBytes;
  ABodyFromResponse: Boolean; ACancelled: Boolean): IHttpReply;
begin
  var LReply := THttpReply.Create;
  Result := LReply;

  if ACancelled then
  begin
    LReply.FError := CANCELLED_TEXT;
    Exit;
  end;

  if IsTransportFailure(AResp) then
  begin
    if (AResp = nil) then
    begin
      LReply.FError := 'No response';
    end
    else
    begin
      LReply.FError := Format('%d %s', [AResp.StatusCode, AResp.StatusText]).Trim;
    end;

    Exit;
  end;

  LReply.FStatusCode := AResp.StatusCode;
  LReply.FStatusText := AResp.StatusText;
  LReply.FHeaders.Assign(AResp.Header);
  if ABodyFromResponse then
  begin
    LReply.FBody := StreamBytes(AResp.Content);
  end
  else
  begin
    LReply.FBody := ABody;
  end;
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

function THttpReply.GetHeaders: THttpHeader;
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

{$REGION 'THttpCall'}

constructor THttpCall.Create(ASink: TStream);
begin
  inherited Create;
  FSink := ASink;
  FLock := TCriticalSection.Create;
  FDone := TEvent.Create(nil, True, False, '');
end;

destructor THttpCall.Destroy;
begin
  FConnection := nil;
  FSink.Free;
  FDone.Free;
  FLock.Free;
  inherited;
end;

procedure THttpCall.Attach(const AConnection: IHttpClientConnection);
begin
  var LClose: Boolean;
  FLock.Enter;
  try
    FConnection := AConnection;
    LClose := (FCancelled <> 0);
  finally
    FLock.Leave;
  end;

  if LClose and (AConnection <> nil) then
  begin
    AConnection.Close;
  end;
end;

procedure THttpCall.Cancel;
begin
  var LConnection: IHttpClientConnection := nil;
  FLock.Enter;
  try
    if (FCancelled <> 0) or (FReply <> nil) then
    begin
      Exit;
    end;

    FCancelled := 1;
    LConnection := FConnection;
  finally
    FLock.Leave;
  end;

  if (FSink is THttpLineSink) then
  begin
    THttpLineSink(FSink).Cancel;
  end;

  if (LConnection <> nil) then
  begin
    LConnection.Close;
  end;
end;

procedure THttpCall.Complete(const AReply: IHttpReply);
begin
  FLock.Enter;
  try
    FReply := AReply;
    FConnection := nil;
  finally
    FLock.Leave;
  end;

  FDone.SetEvent;
end;

function THttpCall.GetIsDone: Boolean;
begin
  Result := (FDone.WaitFor(0) = wrSignaled);
end;

function THttpCall.GetReply: IHttpReply;
begin
  FLock.Enter;
  try
    Result := FReply;
  finally
    FLock.Leave;
  end;
end;

function THttpCall.IsCancelled: Boolean;
begin
  FLock.Enter;
  try
    Result := (FCancelled <> 0);
  finally
    FLock.Leave;
  end;
end;

function THttpCall.WaitFor(ATimeoutMs: Cardinal): Boolean;
begin
  Result := (FDone.WaitFor(ATimeoutMs) = wrSignaled);
end;

{$ENDREGION}

{$REGION 'THttpPassSink'}

constructor THttpPassSink.Create(ATarget: TStream);
begin
  inherited Create;
  FTarget := ATarget;
  FStartPos := ATarget.Position;
  FBody := TBytesStream.Create;
  Total := -1;
end;

destructor THttpPassSink.Destroy;
begin
  FBody.Free;
  inherited;
end;

function THttpPassSink.Body: TBytes;
begin
  Result := Copy(FBody.Bytes, 0, FBody.Size);
end;

function THttpPassSink.MaxBodySize: Int64;
begin
  Result := 0;
end;

function THttpPassSink.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
end;

procedure THttpPassSink.ResponseStarted(const AStatusCode: Integer; const AHeader: THttpHeader);
begin
  StatusCode := AStatusCode;
  Received := 0;
  FBody.Size := 0;
  FPass := (AStatusCode >= 200) and (AStatusCode < 300);
  Total := StrToInt64Def(AHeader['Content-Length'], -1);
end;

function THttpPassSink.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := 0;
end;

procedure THttpPassSink.SetSize(const NewSize: Int64);
begin
  if (NewSize = 0) then
  begin
    Received := 0;
    FBody.Size := 0;
    FPass := False;
    FTarget.Position := FStartPos;
  end;
end;

function THttpPassSink.Write(const Buffer; Count: Longint): Longint;
begin
  Result := Count;
  if (Count <= 0) or ((FCall <> nil) and FCall.IsCancelled) then
  begin
    Exit;
  end;

  if FPass then
  begin
    FTarget.WriteBuffer(Buffer, Count);
    Inc(Received, Count);
    Exit;
  end;

  var LRoom := Int64(ERROR_BODY_CAP) - FBody.Size;
  if (LRoom > 0) then
  begin
    if (Count < LRoom) then
    begin
      LRoom := Count;
    end;

    FBody.WriteBuffer(Buffer, LRoom);
  end;
end;

{$ENDREGION}

{$REGION 'THttpFileSink'}

constructor THttpFileSink.Create(const APath: string; AResumeFrom: Int64; const AMetaPath, AUrl: string);
begin
  inherited Create;
  FPath := APath;
  FResumeFrom := AResumeFrom;
  FMetaPath := AMetaPath;
  FUrl := AUrl;
  FBody := TBytesStream.Create;
  Total := -1;
end;

destructor THttpFileSink.Destroy;
begin
  CloseFile;
  FBody.Free;
  inherited;
end;

function THttpFileSink.Body: TBytes;
begin
  Result := Copy(FBody.Bytes, 0, FBody.Size);
end;

procedure THttpFileSink.CloseFile;
begin
  FreeAndNil(FFile);
end;

procedure THttpFileSink.Finish;
begin
  CloseFile;
end;

function THttpFileSink.MaxBodySize: Int64;
begin
  // 디스크로 흘리므로 메모리 상한이 필요 없다
  Result := 0;
end;

function THttpFileSink.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
end;

procedure THttpFileSink.ResponseStarted(const AStatusCode: Integer; const AHeader: THttpHeader);
begin
  CloseFile;
  StatusCode := AStatusCode;
  Received := 0;
  FBody.Size := 0;
  Appended := False;
  RangeMismatch := False;

  if (AStatusCode < 200) or (AStatusCode >= 300) then
  begin
    Exit;
  end;

  try
    if (AStatusCode = 206) then
    begin
      var LStart, LTotal: Int64;
      if (FResumeFrom <= 0) or not ParseContentRange(AHeader['Content-Range'], LStart, LTotal)
        or (LStart <> FResumeFrom) then
      begin
        // 주의: 요청한 자리에서 시작하지 않는 조각을 이어 붙이면 파일이 조용히 깨진다 — 받지 않고 처음부터 다시 받게 한다.
        RangeMismatch := True;
        Exit;
      end;

      FFile := TFileStream.Create(FPath, fmOpenReadWrite or fmShareDenyWrite);
      FFile.Size := FResumeFrom;
      FFile.Seek(0, soEnd);
      Received := FResumeFrom;
      Total := LTotal;
      Appended := True;
    end
    else
    begin
      FFile := TFileStream.Create(FPath, fmCreate or fmShareDenyWrite);
      Total := StrToInt64Def(AHeader['Content-Length'], -1);
    end;

    Wrote := True;
    if (FMetaPath <> '') then
    begin
      WriteMeta(FMetaPath, FUrl, AHeader['ETag'], AHeader['Last-Modified'], Total);
    end;
  except
    on E: Exception do
    begin
      FileError := E.Message;
      CloseFile;
    end;
  end;
end;

function THttpFileSink.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := 0;
end;

procedure THttpFileSink.SetSize(const NewSize: Int64);
begin
  if (NewSize = 0) then
  begin
    CloseFile;
    Received := 0;
    FBody.Size := 0;
  end;
end;

function THttpFileSink.Write(const Buffer; Count: Longint): Longint;
begin
  Result := Count;
  if (Count <= 0) then
  begin
    Exit;
  end;

  if (FFile <> nil) then
  begin
    try
      FFile.WriteBuffer(Buffer, Count);
      Inc(Received, Count);
    except
      on E: Exception do
      begin
        FileError := E.Message;
        CloseFile;
      end;
    end;

    Exit;
  end;

  if (StatusCode >= 200) and (StatusCode < 300) then
  begin
    Exit;
  end;

  var LRoom := Int64(ERROR_BODY_CAP) - FBody.Size;
  if (LRoom > 0) then
  begin
    if (Count < LRoom) then
    begin
      LRoom := Count;
    end;

    FBody.WriteBuffer(Buffer, LRoom);
  end;
end;

{$ENDREGION}

{$REGION 'THttpRequestBuilder'}

constructor THttpRequestBuilder.Create(const AClient: IHttpClient);
begin
  inherited Create;
  FClient := AClient;
  if (FClient = nil) then
  begin
    FClient := THttpClient.Default;
  end;

  FHeaders := THttpHeader.Create;
  FMethod := 'GET';
end;

destructor THttpRequestBuilder.Destroy;
begin
  FHeaders.Free;
  inherited;
end;

function THttpRequestBuilder.Accept(const AValue: string): IHttpRequestBuilder;
begin
  Result := Header('Accept', AValue);
end;

function THttpRequestBuilder.BasicAuth(const AUser, APassword: string): IHttpRequestBuilder;
begin
  var LToken := TNetEncoding.Base64String.EncodeBytesToString(TEncoding.UTF8.GetBytes(AUser + ':' + APassword));
  Result := Header('Authorization', 'Basic ' + LToken);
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

function THttpRequestBuilder.CopyHeaders(const AExtra: array of string): THttpHeader;
begin
  Result := THttpHeader.Create;
  Result.Assign(FHeaders);
  if (Result['User-Agent'] = '') then
  begin
    Result['User-Agent'] := SC_HTTP_CLIENT_NAME;
  end;

  var I := 0;
  while (I + 1 <= High(AExtra)) do
  begin
    Result[AExtra[I]] := AExtra[I + 1];
    Inc(I, 2);
  end;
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

function THttpRequestBuilder.UserAgent(const AValue: string): IHttpRequestBuilder;
begin
  Result := Header('User-Agent', AValue);
end;

procedure THttpRequestBuilder.Start(const ACall: THttpCall; const AExtra: array of string;
  const AOnDone: THttpResponseProc);
begin
  if (FUrl = '') then
  begin
    raise EHttpRequest.Create('URL is empty');
  end;

  var LHeaders := CopyHeaders(AExtra);
  var LCallRef: IHttpCall := ACall;   // 완료까지 상태 객체를 살려 둔다
  try
    FClient.DoRequest(FMethod, FUrl, LHeaders, FBody, ACall.Sink,
      procedure(const ARequest: IHttpClientRequest)
      begin
        ACall.Attach(ARequest.Connection);
      end,
      procedure(const AResp: IHttpClientResponse)
      begin
        LHeaders.Free;
        try
          AOnDone(AResp);
        finally
          LCallRef := nil;
        end;
      end);
  except
    // 주의: 요청을 띄우지도 못했으면 콜백이 오지 않는다 — 헤더를 여기서 놓고 실패를 그대로 알린다.
    LHeaders.Free;
    raise;
  end;
end;

function THttpRequestBuilder.RunSync(const ACall: THttpCall; const AExtra: array of string;
  const APoll: TProc; ACancel: PInteger): IHttpClientResponse;
var
  LResp: IHttpClientResponse;
begin
  var LEvent := TEvent.Create(nil, True, False, '');
  try
    Start(ACall, AExtra,
      procedure(const AResp: IHttpClientResponse)
      begin
        LResp := AResp;
        LEvent.SetEvent;
      end);

    // 클라이언트 DeadlineMs — 리다이렉트까지 합친 전체 시간. 지나면 취소와 같이 끊는다.
    var LDeadlineMs := FClient.DeadlineMs;
    var LStartTick := TThread.GetTickCount64;
    while (LEvent.WaitFor(POLL_MS) <> wrSignaled) do
    begin
      if (ACancel <> nil) and (ACancel^ <> 0) then
      begin
        ACall.Cancel;
      end;

      if (LDeadlineMs > 0) and (TThread.GetTickCount64 - LStartTick >= UInt64(LDeadlineMs)) then
      begin
        ACall.Cancel;
      end;

      if Assigned(APoll) then
      begin
        APoll();
      end;
    end;

    Result := LResp;
  finally
    LEvent.Free;
  end;
end;

function THttpRequestBuilder.Send: IHttpReply;
begin
  var LCall := THttpCall.Create(nil);
  var LRef: IHttpCall := LCall;
  var LResp := RunSync(LCall, [], nil, nil);
  Result := THttpReply.From(LResp, nil, True, False);
end;

procedure THttpRequestBuilder.SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean);
begin
  var LCall := THttpCall.Create(nil);
  Start(LCall, [],
    procedure(const AResp: IHttpClientResponse)
    begin
      var LReply := THttpReply.From(AResp, nil, True, False);
      LCall.Complete(LReply);
      if not Assigned(ACallback) then
      begin
        Exit;
      end;

      if AOnMainThread then
      begin
        TThread.Queue(nil,
          procedure
          begin
            ACallback(LReply);
          end);
      end
      else
      begin
        ACallback(LReply);
      end;
    end);
end;

function THttpRequestBuilder.StartStream(const ASink: THttpLineSink; const AOnDone: THttpReplyProc;
  AOnMainThread: Boolean): IHttpCall;
begin
  var LCall := THttpCall.Create(ASink);
  Result := LCall;
  Start(LCall, [],
    procedure(const AResp: IHttpClientResponse)
    begin
      ASink.Finish;
      var LReply := THttpReply.From(AResp, ASink.Body, False, LCall.IsCancelled);
      LCall.Complete(LReply);
      if not Assigned(AOnDone) then
      begin
        Exit;
      end;

      if AOnMainThread then
      begin
        TThread.Queue(nil,
          procedure
          begin
            AOnDone(LReply);
          end);
      end
      else
      begin
        try
          AOnDone(LReply);
        except
          // 주의: IO 스레드로 예외를 올리지 않는다
        end;
      end;
    end);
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

function THttpRequestBuilder.SendTo(AStream: TStream; const AProgress: THttpProgress;
  ACancel: PInteger): IHttpReply;
begin
  if (AStream = nil) then
  begin
    raise EHttpRequest.Create('SendTo: stream is nil');
  end;

  var LSink := THttpPassSink.Create(AStream);
  var LCall := THttpCall.Create(LSink);
  var LRef: IHttpCall := LCall;
  LSink.Call := LCall;

  var LPoll: TProc := nil;
  if Assigned(AProgress) then
  begin
    LPoll :=
      procedure
      begin
        AProgress(LSink.Received, LSink.Total);
      end;
  end;

  var LResp := RunSync(LCall, [], LPoll, ACancel);
  Result := THttpReply.From(LResp, LSink.Body, False, LCall.IsCancelled);
  if Assigned(AProgress) and Result.IsSuccess then
  begin
    AProgress(LSink.Received, LSink.Total);
  end;
end;

function THttpRequestBuilder.DoDownload(const ADestPath: string; const AProgress: THttpProgress;
  ACancel: PInteger; AResumable: Boolean): IHttpReply;
begin
  if (ADestPath = '') then
  begin
    raise EHttpRequest.Create('Download: destination path is empty');
  end;

  var LDir := ExtractFileDir(ADestPath);
  if (LDir <> '') then
  begin
    ForceDirectories(LDir);
  end;

  var LPart := ADestPath + '.part';
  var LMeta := LPart + '.meta';
  var LMetaArg := '';
  if AResumable then
  begin
    LMetaArg := LMeta;
  end;

  Result := nil;
  for var LAttempt := 0 to 1 do
  begin
    var LOffset: Int64 := 0;
    var LValidator := '';
    if AResumable and FileExists(LPart) then
    begin
      var LEtag, LLastModified: string;
      var LTotal: Int64;
      if ReadMeta(LMeta, FUrl, LEtag, LLastModified, LTotal) then
      begin
        // RFC 9110 §13.1.5: If-Range 에는 강한 ETag 나 Last-Modified 만 쓸 수 있다
        if (LEtag <> '') and not LEtag.StartsWith('W/') then
        begin
          LValidator := LEtag;
        end
        else
        begin
          LValidator := LLastModified;
        end;

        if (LValidator <> '') then
        begin
          LOffset := TFile.GetSize(LPart);
        end;
      end;
    end;

    var LExtra: TArray<string> := ['Accept-Encoding', 'identity'];
    if (LOffset > 0) then
    begin
      LExtra := LExtra + ['Range', Format('bytes=%d-', [LOffset]), 'If-Range', LValidator];
    end;

    var LSink := THttpFileSink.Create(LPart, LOffset, LMetaArg, FUrl);
    var LCall := THttpCall.Create(LSink);
    var LRef: IHttpCall := LCall;

    var LPoll: TProc := nil;
    if Assigned(AProgress) then
    begin
      LPoll :=
        procedure
        begin
          AProgress(LSink.Received, LSink.Total);
        end;
    end;

    var LResp := RunSync(LCall, LExtra, LPoll, ACancel);
    LSink.Finish;
    var LCancelled := LCall.IsCancelled;
    Result := THttpReply.From(LResp, LSink.Body, False, LCancelled);

    if LCancelled or (Result.StatusCode = 0) or (LSink.FileError <> '') then
    begin
      // 끊겼으면 이어받기 조각을 남긴다(다음 호출이 이어 받는다)
      if not AResumable then
      begin
        DeleteIfExists(LPart);
      end;

      if (LSink.FileError <> '') and not LCancelled and (Result.StatusCode <> 0) then
      begin
        raise EHttpRequest.CreateFmt('Download: cannot write %s (%s)', [LPart, LSink.FileError]);
      end;

      Exit;
    end;

    if LSink.RangeMismatch or ((Result.StatusCode = 416) and (LOffset > 0)) then
    begin
      DeleteIfExists(LPart);
      DeleteIfExists(LMeta);
      Continue;
    end;

    if not Result.IsSuccess then
    begin
      if not AResumable then
      begin
        DeleteIfExists(LPart);
      end;

      Exit;
    end;

    // 본문 없는 2xx(204 등)도 빈 파일로 남긴다
    if not FileExists(LPart) then
    begin
      TFile.WriteAllBytes(LPart, nil);
    end;

    if Assigned(AProgress) then
    begin
      AProgress(LSink.Received, LSink.Total);
    end;

    DeleteIfExists(LMeta);
    DeleteIfExists(ADestPath);
    if not RenameFile(LPart, ADestPath) then
    begin
      raise EHttpRequest.CreateFmt('Download: cannot move %s to %s (%s)',
        [LPart, ADestPath, SysErrorMessage(GetLastError)]);
    end;

    Exit;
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

class function THttpRequest.New(const AClient: IHttpClient): IHttpRequestBuilder;
begin
  Result := THttpRequestBuilder.Create(AClient);
end;

class function THttpRequest.New(const AMethod, AUrl: string; const AClient: IHttpClient): IHttpRequestBuilder;
begin
  Result := THttpRequestBuilder.Create(AClient).Method(AMethod).Url(AUrl);
end;

{$ENDREGION}

end.
