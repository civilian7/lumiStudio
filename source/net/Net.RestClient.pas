/// <summary>
///   REST client: base URL + default headers + authentication strategy + retry. A thin layer on <c>Net.HttpRequest</c>.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>NewRequest(path)</c>: a builder with the base URL attached and default headers and authentication. Then <c>Header</c>, <c>Json</c>… and <c>Send</c>.</item>
///     <item>The shortcut verbs (<c>Get</c>, <c>Post</c>, <c>PostJson</c>, <c>PostForm</c>…) follow the retry policy (by default exponential backoff on 429 and 503, 3 times).</item>
///     <item>Authentication strategies: <c>RestBearer</c>, <c>RestBearerDynamic</c>, <c>RestApiKey</c>, <c>RestBasic</c>, called just before each request.</item>
///   </list>
///   <para>Warning: retry waits <c>Sleep</c> on the calling thread: if called on the main thread, the screen freezes
///   meanwhile.</para>
///   <para>If no client is given, <c>THttpRequest.SharedClient</c> is used and <c>SetTimeouts</c> applies only to this
///   instance's requests. If a client is given, it is used as is: its creator keeps it longer than this instance and its
///   requests, then <c>Free</c>s it.</para>
/// </remarks>
unit Net.RestClient;

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  System.Json,
  Net.Http.Client,
  Net.HttpRequest;
{$ENDREGION}

type
  /// <summary>Called just before each request to add authentication headers and the like.</summary>
  TRestAuthProc = reference to procedure(const ARequest: IHttpRequestBuilder);

  /// <summary>
  ///   Retry policy: receives the status code, attempt count (from 0) and <c>Retry-After</c> (seconds, 0 if absent) and
  ///   returns the ms to wait. 0 gives up.
  /// </summary>
  TRestRetryProc = reference to function(AStatus, AAttempt, ARetryAfterSec: Integer): Integer;

  /// <summary>One form field (for <c>PostForm</c>).</summary>
  TFormPair = record
    Name: string;
    Value: string;
    /// <summary>Creates from a name and value.</summary>
    class function Pair(const AName, AValue: string): TFormPair; static;
  end;

  /// <summary>REST client.</summary>
  IRestClient = interface
    ['{5A1F7C2E-8B3D-4E6A-9C10-2D7E4B8F1A35}']
    /// <summary>Base URL. The request path is appended to it (the <c>/</c> between is normalized to one).</summary>
    procedure SetBaseUrl(const AUrl: string);
    /// <summary>Authentication strategy. nil sends without authentication.</summary>
    procedure SetAuth(const AProc: TRestAuthProc);
    /// <summary>A header to put in every request (replaces the same name, removed if the value is empty).</summary>
    procedure SetDefaultHeader(const AName, AValue: string);
    /// <summary>
    ///   Time limit (ms). The largest of the three becomes the <c>TimeoutMs</c> of requests this instance makes. 0 is
    ///   ignored.
    /// </summary>
    /// <remarks>
    ///   Warning: there is only one time limit: "end after this much quiet since the last send or receive" (including
    ///   the wait to connect).
    /// </remarks>
    procedure SetTimeouts(AConnectMs, ASendMs, ARecvMs: Integer);
    /// <summary>User-Agent.</summary>
    procedure SetUserAgent(const AValue: string);
    /// <summary>Retry policy. nil does not retry.</summary>
    procedure SetRetryPolicy(const AProc: TRestRetryProc);
    /// <summary>Default method of <c>NewRequest</c> (default <c>GET</c>). <c>POST</c> for RPC-style APIs where every call is a POST.</summary>
    procedure SetDefaultMethod(const AValue: string);
    /// <summary>
    ///   Whether non-idempotent methods (POST, PATCH) are also retried on statuses other than 429 (503 etc.). Default
    ///   False: only 429 is retried.
    /// </summary>
    /// <remarks>Warning: before turning this on, check that the server applies the same request only once when received twice (idempotency key etc.).</remarks>
    procedure SetRetryUnsafeMethods(AValue: Boolean);

    /// <summary>A builder with the base URL, default headers and authentication.</summary>
    function NewRequest(const APath: string): IHttpRequestBuilder;
    /// <summary>
    ///   Sends the request <c>ABuild</c> makes, following the retry policy. <c>ABuild</c> is called again for each
    ///   attempt to make a new request.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>ABuild</c> starts with <c>NewRequest</c>, so that default headers, User-Agent and authentication
    ///   (including token renewal) are included on retries too. Returning one already built builder sends the same
    ///   builder twice.
    /// </remarks>
    function SendWithRetry(const ABuild: TFunc<IHttpRequestBuilder>): IHttpReply;
    /// <summary>GET.</summary>
    function Get(const APath: string): IHttpReply;
    /// <summary>POST (string body as is).</summary>
    function Post(const APath, ABody: string): IHttpReply;
    /// <summary>PUT (string body as is).</summary>
    function Put(const APath, ABody: string): IHttpReply;
    /// <summary>PATCH (string body as is).</summary>
    function Patch(const APath, ABody: string): IHttpReply;
    /// <summary>DELETE.</summary>
    function Delete(const APath: string): IHttpReply;
    /// <summary>POST, <c>application/json</c>.</summary>
    function PostJson(const APath, ABody: string): IHttpReply;
    /// <summary>PUT, <c>application/json</c>.</summary>
    function PutJson(const APath, ABody: string): IHttpReply;
    /// <summary>POST, serializing a JSON object. The caller keeps the object.</summary>
    function PostJsonObject(const APath: string; const AObj: TJsonObject): IHttpReply;
    /// <summary>POST, <c>application/x-www-form-urlencoded</c> (names and values percent-encoded).</summary>
    function PostForm(const APath: string; const AFields: TArray<TFormPair>): IHttpReply;
    /// <summary>Downloads to a file (base URL, headers and authentication applied, no retry). The result is the same as <c>IHttpRequestBuilder.Download</c>.</summary>
    function Download(const APath, ADestPath: string; const AProgress: THttpProgress = nil): IHttpReply;
  end;

  /// <summary>REST client implementation. Create with <c>TRestClient.New</c>.</summary>
  TRestClient = class(TInterfacedObject, IRestClient)
  strict private
    FAuth: TRestAuthProc;
    FBaseUrl: string;
    FDefaultMethod: string;
    FDefaults: TArray<TFormPair>;
    FHttp: THttpClient;
    FRetry: TRestRetryProc;
    FRetryUnsafeMethods: Boolean;
    FTimeoutMs: Integer;
    FUserAgent: string;
  public
    constructor Create(const ABaseUrl: string; AClient: THttpClient = nil);
    /// <summary>New instance. <c>THttpRequest.SharedClient</c> if AClient is nil.</summary>
    class function New(const ABaseUrl: string = ''; AClient: THttpClient = nil): IRestClient; static;
    /// <summary>Joins the base URL and path, normalizing the <c>/</c> between to one.</summary>
    class function JoinUrl(const ABaseUrl, APath: string): string; static;

    procedure SetBaseUrl(const AUrl: string);
    procedure SetAuth(const AProc: TRestAuthProc);
    procedure SetDefaultHeader(const AName, AValue: string);
    procedure SetTimeouts(AConnectMs, ASendMs, ARecvMs: Integer);
    procedure SetUserAgent(const AValue: string);
    procedure SetRetryPolicy(const AProc: TRestRetryProc);
    procedure SetDefaultMethod(const AValue: string);
    procedure SetRetryUnsafeMethods(AValue: Boolean);
    function NewRequest(const APath: string): IHttpRequestBuilder;
    function SendWithRetry(const ABuild: TFunc<IHttpRequestBuilder>): IHttpReply;
    function Get(const APath: string): IHttpReply;
    function Post(const APath, ABody: string): IHttpReply;
    function Put(const APath, ABody: string): IHttpReply;
    function Patch(const APath, ABody: string): IHttpReply;
    function Delete(const APath: string): IHttpReply;
    function PostJson(const APath, ABody: string): IHttpReply;
    function PutJson(const APath, ABody: string): IHttpReply;
    function PostJsonObject(const APath: string; const AObj: TJsonObject): IHttpReply;
    function PostForm(const APath: string; const AFields: TArray<TFormPair>): IHttpReply;
    function Download(const APath, ADestPath: string; const AProgress: THttpProgress = nil): IHttpReply;
  end;

const
  /// <summary>Upper limit (seconds) of <c>Retry-After</c> that the default retry policy follows. If longer, it does not wait and returns the response.</summary>
  REST_MAX_RETRY_AFTER_SEC = 60;

/// <summary>
///   Default retry: only 429 and 503, at most 3 times. With <c>Retry-After</c>, that long (no retry if it exceeds
///   <c>REST_MAX_RETRY_AFTER_SEC</c>), otherwise 1, 2, 4 seconds. 503 retry is only for idempotent methods
///   (<c>SetRetryUnsafeMethods</c>).
/// </summary>
function DefaultRetryPolicy: TRestRetryProc;

/// <summary>Fixed token: <c>Authorization: Bearer &lt;token&gt;</c>.</summary>
function RestBearer(const AToken: string): TRestAuthProc;
/// <summary>Reads the token with ATokenGetter for each request (renewal is up to the caller). No header if empty.</summary>
function RestBearerDynamic(const ATokenGetter: TFunc<string>): TRestAuthProc;
/// <summary>API key as a header (e.g. <c>RestApiKey('X-API-Key', '...')</c>).</summary>
function RestApiKey(const AHeaderName, AKey: string): TRestAuthProc;
/// <summary>HTTP Basic.</summary>
function RestBasic(const AUser, APassword: string): TRestAuthProc;

implementation

{$REGION 'uses'}
uses
  System.Math,

  Net.Http.Follow,
  Net.Url;
{$ENDREGION}

{$REGION 'TFormPair'}

class function TFormPair.Pair(const AName, AValue: string): TFormPair;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

{$ENDREGION}

{$REGION 'policies'}

function DefaultRetryPolicy: TRestRetryProc;
begin
  Result :=
    function(AStatus, AAttempt, ARetryAfterSec: Integer): Integer
    begin
      if (AStatus <> 429) and (AStatus <> 503) then
      begin
        Exit(0);
      end;

      if (AAttempt >= 3) then
      begin
        Exit(0);
      end;

      // 주의: 서버가 정한 대기를 그대로 믿지 않는다 — 한 시간을 말하면 부른 스레드가 한 시간 잔다.
      //   상한보다 길면 기다리지 않고 그 응답을 돌려준다.
      if (ARetryAfterSec > REST_MAX_RETRY_AFTER_SEC) then
      begin
        Exit(0);
      end;

      if (ARetryAfterSec > 0) then
      begin
        Result := ARetryAfterSec * 1000;
      end
      else
      begin
        Result := (1 shl AAttempt) * 1000;
      end;
    end;
end;

function RestBearer(const AToken: string): TRestAuthProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequestBuilder)
    begin
      ARequest.Bearer(AToken);
    end;
end;

function RestBearerDynamic(const ATokenGetter: TFunc<string>): TRestAuthProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequestBuilder)
    begin
      var LToken := ATokenGetter();
      if (LToken <> '') then
      begin
        ARequest.Bearer(LToken);
      end;
    end;
end;

function RestApiKey(const AHeaderName, AKey: string): TRestAuthProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequestBuilder)
    begin
      ARequest.Header(AHeaderName, AKey);
    end;
end;

function RestBasic(const AUser, APassword: string): TRestAuthProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequestBuilder)
    begin
      ARequest.BasicAuth(AUser, APassword);
    end;
end;

{$ENDREGION}

{$REGION 'TRestClient'}

constructor TRestClient.Create(const ABaseUrl: string; AClient: THttpClient);
begin
  inherited Create;
  FBaseUrl := ABaseUrl;
  FHttp := AClient;
  FDefaultMethod := 'GET';
  FRetry := DefaultRetryPolicy();
end;

class function TRestClient.New(const ABaseUrl: string; AClient: THttpClient): IRestClient;
begin
  Result := TRestClient.Create(ABaseUrl, AClient);
end;

class function TRestClient.JoinUrl(const ABaseUrl, APath: string): string;
begin
  if (APath = '') then
  begin
    Exit(ABaseUrl);
  end;

  if (ABaseUrl = '') then
  begin
    Exit(APath);
  end;

  var LBaseSlash := ABaseUrl.EndsWith('/');
  var LPathSlash := APath.StartsWith('/');
  if LBaseSlash and LPathSlash then
  begin
    Result := ABaseUrl + APath.Substring(1);
  end
  else
  if not LBaseSlash and not LPathSlash and not APath.StartsWith('?') then
  begin
    Result := ABaseUrl + '/' + APath;
  end
  else
  begin
    Result := ABaseUrl + APath;
  end;
end;

procedure TRestClient.SetAuth(const AProc: TRestAuthProc);
begin
  FAuth := AProc;
end;

procedure TRestClient.SetBaseUrl(const AUrl: string);
begin
  FBaseUrl := AUrl;
end;

procedure TRestClient.SetDefaultHeader(const AName, AValue: string);
begin
  for var I := 0 to High(FDefaults) do
  begin
    if SameText(FDefaults[I].Name, AName) then
    begin
      FDefaults[I].Value := AValue;
      Exit;
    end;
  end;

  FDefaults := FDefaults + [TFormPair.Pair(AName, AValue)];
end;

procedure TRestClient.SetDefaultMethod(const AValue: string);
begin
  FDefaultMethod := UpperCase(Trim(AValue));
  if (FDefaultMethod = '') then
  begin
    FDefaultMethod := 'GET';
  end;
end;

procedure TRestClient.SetRetryPolicy(const AProc: TRestRetryProc);
begin
  FRetry := AProc;
end;

procedure TRestClient.SetRetryUnsafeMethods(AValue: Boolean);
begin
  FRetryUnsafeMethods := AValue;
end;

procedure TRestClient.SetTimeouts(AConnectMs, ASendMs, ARecvMs: Integer);
begin
  var LMs := Max(AConnectMs, Max(ASendMs, ARecvMs));
  if (LMs <= 0) then
  begin
    Exit;
  end;

  FTimeoutMs := LMs;
end;

procedure TRestClient.SetUserAgent(const AValue: string);
begin
  FUserAgent := AValue;
end;

function TRestClient.NewRequest(const APath: string): IHttpRequestBuilder;
begin
  Result := THttpRequest.New(FDefaultMethod, JoinUrl(FBaseUrl, APath), FHttp);
  if (FTimeoutMs > 0) then
  begin
    Result.TimeoutMs(FTimeoutMs);
  end;

  if (FUserAgent <> '') then
  begin
    Result.UserAgent(FUserAgent);
  end;

  for var LPair in FDefaults do
  begin
    Result.Header(LPair.Name, LPair.Value);
  end;

  // 매 요청 직전 — 토큰 갱신 같은 일이 여기서 일어난다
  if Assigned(FAuth) then
  begin
    FAuth(Result);
  end;
end;

function TRestClient.SendWithRetry(const ABuild: TFunc<IHttpRequestBuilder>): IHttpReply;
begin
  var LAttempt := 0;
  while True do
  begin
    var LRequest := ABuild();
    Result := LRequest.Send;
    if not Assigned(FRetry) then
    begin
      Exit;
    end;

    // 프로그램이 끝나는 중이다(여기서는 취소할 다른 길이 없다) — 다시 보내면 끝나는 것만 늦어진다
    if (Result.StatusCode = 0) and (Result.Error = 'Cancelled') then
    begin
      Exit;
    end;

    // 주의: 503 은 서버가 요청을 처리하다 멈췄을 수도 있다 — POST·PATCH 를 다시 보내면 두 번 반영될 수 있다.
    //   429 는 「처리하지 않고 거절했다」이므로 메서드와 상관없이 다시 보낸다.
    if (Result.StatusCode <> 429) and not FRetryUnsafeMethods
      and not IsIdempotentMethod(UpperCase(LRequest.MethodName)) then
    begin
      Exit;
    end;

    // 주의: Int64 로 읽어 자른다 — 큰 값을 Integer 로 읽어 정책이 *1000 하면 넘쳐 음수·엉뚱한 대기가 된다.
    var LRetryAfter64 := StrToInt64Def(Result.GetHeader('Retry-After').Trim, 0);
    var LRetryAfter := Integer(Max(Int64(0), Min(LRetryAfter64, Int64(MaxInt div 1000))));
    var LWaitMs := FRetry(Result.StatusCode, LAttempt, LRetryAfter);
    if (LWaitMs <= 0) then
    begin
      Exit;
    end;

    Sleep(LWaitMs);
    Inc(LAttempt);
  end;
end;

function TRestClient.Get(const APath: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('GET');
    end);
end;

function TRestClient.Post(const APath, ABody: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('POST').Body(ABody);
    end);
end;

function TRestClient.Put(const APath, ABody: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('PUT').Body(ABody);
    end);
end;

function TRestClient.Patch(const APath, ABody: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('PATCH').Body(ABody);
    end);
end;

function TRestClient.Delete(const APath: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('DELETE');
    end);
end;

function TRestClient.PostJson(const APath, ABody: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('POST').Json(ABody);
    end);
end;

function TRestClient.PutJson(const APath, ABody: string): IHttpReply;
begin
  Result := SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := NewRequest(APath).Method('PUT').Json(ABody);
    end);
end;

function TRestClient.PostJsonObject(const APath: string; const AObj: TJsonObject): IHttpReply;
begin
  // 주의: 직렬화는 한 번만 — 재시도 사이에 호출자가 객체를 풀어도 같은 본문을 보낸다.
  var LJson := '{}';
  if (AObj <> nil) then
  begin
    LJson := AObj.ToJSON(True);
  end;

  Result := PostJson(APath, LJson);
end;

function TRestClient.PostForm(const APath: string; const AFields: TArray<TFormPair>): IHttpReply;
begin
  var LBody := TStringBuilder.Create;
  try
    for var I := 0 to High(AFields) do
    begin
      if (I > 0) then
      begin
        LBody.Append('&');
      end;

      LBody.Append(EncodeUrlText(AFields[I].Name));
      LBody.Append('=');
      LBody.Append(EncodeUrlText(AFields[I].Value));
    end;

    var LText := LBody.ToString;
    Result := SendWithRetry(
      function: IHttpRequestBuilder
      begin
        Result := NewRequest(APath).Method('POST')
          .ContentType('application/x-www-form-urlencoded')
          .Body(LText);
      end);
  finally
    LBody.Free;
  end;
end;

function TRestClient.Download(const APath, ADestPath: string; const AProgress: THttpProgress): IHttpReply;
begin
  Result := NewRequest(APath).Method('GET').Download(ADestPath, AProgress);
end;

{$ENDREGION}

end.
