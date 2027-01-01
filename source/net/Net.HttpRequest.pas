/// <summary>
///   Request builder over <c>Net.Http.Client</c>: chain headers and body, then send synchronously, asynchronously, by
///   line streaming or as a file download.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>THttpRequest.New</c> → <c>IHttpRequestBuilder</c>: chain <c>Method</c>, <c>Url</c>, <c>Header</c>, <c>Bearer</c>, <c>Json</c>….</item>
///     <item><c>Send</c> synchronous, <c>SendAsync</c> asynchronous, <c>SendLines</c>/<c>SendEvents</c> line/SSE streaming, <c>SendTo</c> to a stream,
///       <c>Download</c>/<c>DownloadResumable</c> to a file (progress, cancel, resume).</item>
///     <item><c>IHttpReply</c>: status, headers, body (string/bytes/JSON). If the connection itself fails, <c>StatusCode = 0</c> and the reason is in <c>Error</c>.</item>
///   </list>
///   <para>If no client is given, <c>THttpRequest.SharedClient</c> (process-wide) is used. The time limit is set per
///   request with <c>TimeoutMs</c>. Proxy, certificate verification and cookies are settings per client, so if you need
///   other values, pass a <c>THttpClient</c> created with them.</para>
///   <para>Warning: a client you pass belongs to its creator: keep it longer than the builder that uses it, and the
///   creator calls <c>Free</c>. <c>Free</c> cancels requests in progress and returns after their callbacks finish
///   (inside a callback use <c>FreeLater</c>).</para>
///   <para>A program using this unit can use https: if <c>THttpClient.DefaultTlsFactory</c> is empty, it is filled with
///   OpenSSL.</para>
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
  /// <summary>Failed while building a request or handling the result (bad argument, could not move the received file
/// etc.).</summary>
  EHttpRequest = class(Exception);

  /// <summary>Progress. -1 if ATotal is unknown. For a resume, AReceived includes the size already received.</summary>
  THttpProgress = reference to procedure(AReceived, ATotal: Int64);

  /// <summary>
  ///   An HTTP response.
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

    /// <summary>A response header value. Empty string if absent (names are case-insensitive).</summary>
    function GetHeader(const AName: string): string;
    /// <summary>Reads the body as JSON. nil on failure. The caller calls <c>Free</c>.</summary>
    function AsJson: TJsonBaseObject;
    /// <summary>Returns the body if it is a JSON object, otherwise nil. The caller calls <c>Free</c>.</summary>
    function AsJsonObject: TJsonObject;
    /// <summary>Returns the body if it is a JSON array, otherwise nil. The caller calls <c>Free</c>.</summary>
    function AsJsonArray: TJsonArray;
    /// <summary>Writes the body bytes to a file.</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Writes the body bytes at the current position of a stream.</summary>
    procedure SaveToStream(AStream: TStream);

    /// <summary>
    ///   The body string. Follows the <c>charset</c> of Content-Type, or UTF-8 if absent.
    /// </summary>
    property Body: string read GetBody;
    /// <summary>Raw body bytes (decompressed).</summary>
    property BodyBytes: TBytes read GetBodyBytes;
    /// <summary>The Content-Type header.</summary>
    property ContentType: string read GetContentType;
    /// <summary>
    ///   The reason when the connection itself failed (<c>StatusCode = 0</c>). Starts with <c>Cancelled</c> on cancel and
    ///   <c>408</c> on timeout. Empty string if a response was received.
    /// </summary>
    property Error: string read GetError;
    /// <summary>Kind of failure and the original number (<c>nfTimeout</c>, <c>nfTls</c>…). <c>nfNone</c> if a response was
/// received.</summary>
    property Failure: TNetError read GetFailure;
    /// <summary>All response headers (values). To look at them one by one, <c>for … in Headers.ToArray</c>.</summary>
    property Headers: THttpHeaders read GetHeaders;
    /// <summary>True if the status code is 2xx.</summary>
    property IsSuccess: Boolean read GetIsSuccess;
    /// <summary>HTTP status code. 0 if connecting or sending failed or was cancelled.</summary>
    property StatusCode: Integer read GetStatusCode;
    /// <summary>Reason phrase of the status line.</summary>
    property StatusText: string read GetStatusText;
  end;

  /// <summary>Response callback.</summary>
  THttpReplyProc = reference to procedure(const AReply: IHttpReply);

  /// <summary>
  ///   A request in progress (streaming). Abort it or wait for it to end.
  /// </summary>
  IHttpCall = interface
    ['{9B4A2F63-1D0C-4C7E-8E25-7A6F0D3B5C19}']
    function GetIsDone: Boolean;
    function GetReply: IHttpReply;

    /// <summary>
    ///   Aborts the request. No more lines or events arrive, and the completion callback comes once with
    ///   <c>Error = 'Cancelled'</c>.
    /// </summary>
    /// <remarks>May be called inside a line callback (network thread). Does nothing if already ended.</remarks>
    procedure Cancel;
    /// <summary>Waits until it ends. True if it ended, False if time ran out.</summary>
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;

    /// <summary>True if ended.</summary>
    property IsDone: Boolean read GetIsDone;
    /// <summary>The response after it ended. nil before the end.</summary>
    property Reply: IHttpReply read GetReply;
  end;

  /// <summary>
  ///   HTTP request builder. Build it fluently and send with <c>Send*</c>/<c>Download*</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: the builder stays as it is after sending: sending again with the same builder sends the same request
  ///   once more.
  /// </remarks>
  IHttpRequestBuilder = interface
    ['{3E7B9C14-5A2D-4F80-B6C3-0D1E8A4F7B62}']
    function GetMethod: string;
    function GetUrl: string;

    /// <summary>HTTP method (<c>GET</c>, <c>POST</c>… upper case). Default <c>GET</c>.</summary>
    function Method(const AValue: string): IHttpRequestBuilder;
    /// <summary>Request URL.</summary>
    function Url(const AValue: string): IHttpRequestBuilder;
    /// <summary>One header. Replaces one with the same name. An empty value removes the header.</summary>
    function Header(const AName, AValue: string): IHttpRequestBuilder;
    /// <summary>
    ///   Puts <c>'Name: Value'</c> lines (separated by CRLF or LF) in one by one with <see cref="Header"/>. Blank lines
    ///   and lines without a colon are skipped.
    /// </summary>
    /// <remarks>Warning: does not clear headers put in earlier (only the same names are replaced).</remarks>
    function Headers(const ARaw: string): IHttpRequestBuilder;
    /// <summary>Content-Type.</summary>
    function ContentType(const AValue: string): IHttpRequestBuilder;
    /// <summary>Accept.</summary>
    function Accept(const AValue: string): IHttpRequestBuilder;
    /// <summary><c>Authorization: Bearer &lt;token&gt;</c>.</summary>
    function Bearer(const AToken: string): IHttpRequestBuilder;
    /// <summary><c>Authorization: Basic</c>(RFC 7617, UTF-8).</summary>
    function BasicAuth(const AUser, APassword: string): IHttpRequestBuilder;
    /// <summary>User-Agent. If not given, the client's <c>UserAgent</c>.</summary>
    function UserAgent(const AValue: string): IHttpRequestBuilder;
    /// <summary>
    ///   Time limit (ms): ends it after this much quiet since the last send or receive. Connecting does not wait longer
    ///   than this either. If not given, the client's <c>QuietMs</c> and <c>ConnectMs</c>; if 0, quiet time is not
    ///   measured.
    /// </summary>
    function TimeoutMs(AValue: Integer): IHttpRequestBuilder;
    /// <summary>String body (UTF-8).</summary>
    function Body(const AValue: string): IHttpRequestBuilder;
    /// <summary>Byte body.</summary>
    function BodyBytes(const AValue: TBytes): IHttpRequestBuilder;
    /// <summary>JSON body (UTF-8). <c>application/json</c> if there is no Content-Type.</summary>
    function Json(const AValue: string): IHttpRequestBuilder;
    /// <summary>Serializes a JSON object as the body. The caller keeps the object.</summary>
    function JsonObject(const AObj: TJsonObject): IHttpRequestBuilder;

    /// <summary>
    ///   Synchronous send. Waits until the whole response arrives (or <c>TimeoutMs</c> / the client's <c>TotalMs</c>).
    /// </summary>
    /// <remarks>May be called inside another request's completion callback. Inside a line or event callback that connection waits for the callback, so another connection is needed.</remarks>
    function Send: IHttpReply;
    /// <summary>Asynchronous send.</summary>
    /// <param name="ACallback">Completion callback. Comes once.</param>
    /// <param name="AOnMainThread">If True (default), called on the main thread by <c>TThread.Queue</c>; if False, on the network thread.</param>
    procedure SendAsync(const ACallback: THttpReplyProc; AOnMainThread: Boolean = True);
    /// <summary>
    ///   Passes the response body line by line as it arrives (for handling NDJSON or SSE lines as they are).
    /// </summary>
    /// <param name="AOnLine">For each line of a 2xx response. The line break (LF, CRLF, CR) is removed.</param>
    /// <param name="AOnDone">Once at the end (success, failure, cancel). If not 2xx, the error body is in <c>Body</c>.</param>
    /// <param name="AOnMainThread">If True, both callbacks are passed to the main thread. Default False (network thread).</param>
    function SendLines(const AOnLine: THttpLineProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    /// <summary>
    ///   Interprets the response body as Server-Sent Events and passes each event (adds <c>Accept: text/event-stream</c>
    ///   if absent).
    /// </summary>
    /// <param name="AOnEvent">For each event of a 2xx response.</param>
    /// <param name="AOnDone">Once at the end.</param>
    /// <param name="AOnMainThread">If True, both callbacks are passed to the main thread. Default False (network thread).</param>
    function SendEvents(const AOnEvent: TSseEventProc; const AOnDone: THttpReplyProc = nil;
      AOnMainThread: Boolean = False): IHttpCall;
    /// <summary>
    ///   Writes a 2xx response body directly into AStream (not held in memory again). If not 2xx, nothing is written and
    ///   it is left in the response <c>Body</c>.
    /// </summary>
    /// <param name="AStream">Stream to receive the body. Written from the current position.</param>
    /// <param name="AProgress">Progress (optional). On the calling thread, about every 50ms and once at the end.</param>
    /// <param name="ACancel">Cancel flag (optional). Aborts when <c>ACancel^ &lt;&gt; 0</c>.</param>
    function SendTo(AStream: TStream; const AProgress: THttpProgress = nil; ACancel: PInteger = nil): IHttpReply;
    /// <summary>
    ///   Downloads to a file. Receives into <c>&lt;path&gt;.part</c> and, when it ends with 2xx, moves it to the
    ///   destination (replacing an existing one).
    /// </summary>
    /// <param name="ADestPath">Destination file.</param>
    /// <param name="AProgress">Progress (optional). On the calling thread, about every 50ms and once at the end.</param>
    /// <param name="ACancel">Cancel flag (optional).</param>
    /// <returns>The response. If not 2xx, nothing is created at the destination and the error body is left in <c>Body</c>.</returns>
    /// <exception cref="EHttpRequest">The received file could not be moved to the destination.</exception>
    function Download(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;
    /// <summary>
    ///   Resumable download. If broken or cancelled, it leaves <c>.part</c> and <c>.part.meta</c> so the next call
    ///   continues.
    /// </summary>
    /// <remarks>
    ///   <para>RFC 9110 §14.2, §13.1.5: if a <c>.part</c> remains and the URL in meta is the same, it sends
    ///   <c>Range: bytes=&lt;size&gt;-</c> and <c>If-Range</c> (a strong ETag, or Last-Modified if none). On 206 with a
    ///   matching <c>Content-Range</c> start it appends; on 200 (the server ignored Range or the remote file changed) it
    ///   rewrites from the start. If <c>Content-Range</c> does not match or on 416, the piece is discarded and it
    ///   downloads from the start once more.</para>
    ///   <para>Warning: a weak ETag (<c>W/</c>) cannot be used in <c>If-Range</c>. Without a validator it does not resume
    ///   and downloads from the start, so that an old piece is not joined to the back of a changed file.</para>
    /// </remarks>
    function DownloadResumable(const ADestPath: string; const AProgress: THttpProgress = nil;
      ACancel: PInteger = nil): IHttpReply;

    /// <summary>The current method.</summary>
    property MethodName: string read GetMethod;
    /// <summary>The current URL.</summary>
    property RequestUrl: string read GetUrl;
  end;

  /// <summary>Creates a request builder.</summary>
  THttpRequest = class
  public
    /// <summary>An empty request (GET). <see cref="SharedClient"/> if AClient is nil.</summary>
    class function New(AClient: THttpClient = nil): IHttpRequestBuilder; overload; static;
    /// <summary>A request with method and URL filled in.</summary>
    class function New(const AMethod, AUrl: string; AClient: THttpClient = nil): IHttpRequestBuilder; overload; static;
    /// <summary>
    ///   The client the process shares. Created on the first call and destroyed when the program ends (do not
    ///   <c>Free</c> it). Its proxy is the <c>THttpClient.DefaultProxy</c> of that time. Changing its settings affects
    ///   everyone.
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

var
  OwnTls: TTlsProtocolFactory;

{ The function object put into DefaultTlsFactory is made in this unit: when the package is unloaded, its code goes while
  Net.Http.Client, in a package below, stays. }
procedure TakeBackTls;
begin
  var Current := THttpClient.DefaultTlsFactory;
  if PPointer(@Current)^ = PPointer(@OwnTls)^ then
  begin
    THttpClient.DefaultTlsFactory := nil;
  end;
  Current := nil;
  OwnTls := nil;
end;

initialization
  if not Assigned(THttpClient.DefaultTlsFactory) then
  begin
    OwnTls := OpenSslTls;
    THttpClient.DefaultTlsFactory := OwnTls;
  end;

finalization
  // 도는 콜백이 끝나지 않아도 프로그램은 끝나야 한다: FreeLater 는 기다리지 않는다
  if (Shared <> nil) then
  begin
    Shared.FreeLater;
    Shared := nil;
    { its connections hold the same function. It goes in milliseconds, unless a callback does not return }
    var GiveUpAt := GetTickCount64 + 1000;
    while (THttpClient.LeavingCount > 0) and (GetTickCount64 < GiveUpAt) do
      Sleep(1);
  end;
  TakeBackTls;

end.
