/// <summary>
///   REST 클라이언트 — 기준 URL + 기본 헤더 + 인증 전략 + 재시도. <c>Net.HttpRequest</c> 위의 얇은 층.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>NewRequest(경로)</c> — 기준 URL 을 붙이고 기본 헤더·인증을 넣은 빌더. 이어서 <c>Header</c>·<c>Json</c>… 후 <c>Send</c>.</item>
///     <item>단축 verb(<c>Get</c>·<c>Post</c>·<c>PostJson</c>·<c>PostForm</c>…)는 재시도 정책(기본 429·503 지수 백오프, 3회)을 따른다.</item>
///     <item>인증 전략: <c>RestBearer</c>·<c>RestBearerDynamic</c>·<c>RestApiKey</c>·<c>RestBasic</c> — 매 요청 직전에 불린다.</item>
///   </list>
///   <para>주의: 재시도 대기는 부른 스레드에서 <c>Sleep</c> 한다 — 메인 스레드에서 부르면 그동안 화면이 멈춘다.</para>
///   <para>주의: 클라이언트를 주지 않으면 <c>THttpClient.Default</c> 를 쓰고, <c>SetTimeouts</c> 를 부르면 그때 이 인스턴스 전용
///   클라이언트를 만든다(공용 클라이언트의 시간 제한을 바꾸지 않기 위해서다). 클라이언트를 주었으면 그것을 그대로 쓴다.</para>
/// </remarks>
unit Net.RestClient;

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  System.Json,
  Net.HttpClient,
  Net.HttpRequest;
{$ENDREGION}

type
  /// <summary>매 요청 직전에 불려 인증 헤더 등을 넣는다.</summary>
  TRestAuthProc = reference to procedure(const ARequest: IHttpRequestBuilder);

  /// <summary>
  ///   재시도 정책 — 상태 코드·시도 횟수(0부터)·<c>Retry-After</c>(초, 없으면 0)를 받아 기다릴 ms 를 돌려준다. 0 이면 그만둔다.
  /// </summary>
  TRestRetryProc = reference to function(AStatus, AAttempt, ARetryAfterSec: Integer): Integer;

  /// <summary>폼 필드 하나(<c>PostForm</c> 용).</summary>
  TFormPair = record
    Name: string;
    Value: string;
    /// <summary>이름과 값으로 만든다.</summary>
    class function Pair(const AName, AValue: string): TFormPair; static;
  end;

  /// <summary>REST 클라이언트.</summary>
  IRestClient = interface
    ['{5A1F7C2E-8B3D-4E6A-9C10-2D7E4B8F1A35}']
    /// <summary>기준 URL. 요청 경로가 이 뒤에 붙는다(사이의 <c>/</c> 는 하나로 맞춘다).</summary>
    procedure SetBaseUrl(const AUrl: string);
    /// <summary>인증 전략. nil 이면 인증 없이 보낸다.</summary>
    procedure SetAuth(const AProc: TRestAuthProc);
    /// <summary>모든 요청에 넣을 헤더(같은 이름이면 바꾼다, 값이 비면 뺀다).</summary>
    procedure SetDefaultHeader(const AName, AValue: string);
    /// <summary>
    ///   시간 제한(ms). <c>TimeoutMs</c> 를 셋 중 가장 큰 값으로 정한다. 0 은 무시한다. 만들 때 클라이언트를 주었으면
    ///   그 클라이언트에 정하고, 주지 않았으면(공용 Default) 이 인스턴스 전용 클라이언트를 만들어 정한다.
    /// </summary>
    /// <remarks>
    ///   주의: 네이티브 클라이언트의 시간 제한은 하나다 — 「마지막 송수신 뒤 이만큼 조용하면 끝」(연결 대기 포함).
    /// </remarks>
    procedure SetTimeouts(AConnectMs, ASendMs, ARecvMs: Integer);
    /// <summary>User-Agent.</summary>
    procedure SetUserAgent(const AValue: string);
    /// <summary>재시도 정책. nil 이면 재시도하지 않는다.</summary>
    procedure SetRetryPolicy(const AProc: TRestRetryProc);
    /// <summary><c>NewRequest</c> 의 기본 메서드(기본 <c>GET</c>). 모든 호출이 POST 인 RPC 형 API 에서 <c>POST</c>.</summary>
    procedure SetDefaultMethod(const AValue: string);
    /// <summary>
    ///   멱등이 아닌 메서드(POST·PATCH)도 429 밖의 상태(503 등)에서 재시도할지. 기본 False — 429 만 재시도한다.
    /// </summary>
    /// <remarks>주의: 켜려면 서버가 같은 요청을 두 번 받아도 한 번만 반영하는지(멱등 키 등) 먼저 확인한다.</remarks>
    procedure SetRetryUnsafeMethods(AValue: Boolean);

    /// <summary>기준 URL·기본 헤더·인증을 넣은 빌더.</summary>
    function NewRequest(const APath: string): IHttpRequestBuilder;
    /// <summary>
    ///   <c>ABuild</c> 가 만든 요청을 재시도 정책에 따라 보낸다. 시도마다 <c>ABuild</c> 를 다시 불러 새 요청을 만든다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>ABuild</c> 는 <c>NewRequest</c> 로 시작한다 — 그래야 재시도에도 기본 헤더·User-Agent·인증(토큰 갱신 포함)이
    ///   들어간다. 이미 만든 빌더 하나를 돌려주면 같은 빌더를 두 번 보낸다.
    /// </remarks>
    function SendWithRetry(const ABuild: TFunc<IHttpRequestBuilder>): IHttpReply;
    /// <summary>GET.</summary>
    function Get(const APath: string): IHttpReply;
    /// <summary>POST(문자열 본문 그대로).</summary>
    function Post(const APath, ABody: string): IHttpReply;
    /// <summary>PUT(문자열 본문 그대로).</summary>
    function Put(const APath, ABody: string): IHttpReply;
    /// <summary>PATCH(문자열 본문 그대로).</summary>
    function Patch(const APath, ABody: string): IHttpReply;
    /// <summary>DELETE.</summary>
    function Delete(const APath: string): IHttpReply;
    /// <summary>POST, <c>application/json</c>.</summary>
    function PostJson(const APath, ABody: string): IHttpReply;
    /// <summary>PUT, <c>application/json</c>.</summary>
    function PutJson(const APath, ABody: string): IHttpReply;
    /// <summary>POST, JSON 객체를 직렬화해서. 객체는 호출자가 가진다.</summary>
    function PostJsonObject(const APath: string; const AObj: TJsonObject): IHttpReply;
    /// <summary>POST, <c>application/x-www-form-urlencoded</c>(이름·값을 퍼센트 인코딩한다).</summary>
    function PostForm(const APath: string; const AFields: TArray<TFormPair>): IHttpReply;
    /// <summary>파일로 받는다(기준 URL·헤더·인증 적용, 재시도 없음). 결과는 <c>IHttpRequestBuilder.Download</c> 와 같다.</summary>
    function Download(const APath, ADestPath: string; const AProgress: THttpProgress = nil): IHttpReply;
  end;

  /// <summary>REST 클라이언트 구현. <c>TRestClient.New</c> 로 만든다.</summary>
  TRestClient = class(TInterfacedObject, IRestClient)
  strict private
    FAuth: TRestAuthProc;
    FBaseUrl: string;
    FDefaultMethod: string;
    FDefaults: TArray<TFormPair>;
    FHttp: IHttpClient;
    FOwnsHttp: Boolean;
    FRetry: TRestRetryProc;
    FRetryUnsafeMethods: Boolean;
    FUserAgent: string;
  public
    constructor Create(const ABaseUrl: string; const AClient: IHttpClient = nil);
    /// <summary>새 인스턴스. AClient 가 nil 이면 <c>THttpClient.Default</c>.</summary>
    class function New(const ABaseUrl: string = ''; const AClient: IHttpClient = nil): IRestClient; static;
    /// <summary>기준 URL 과 경로를 잇는다 — 사이의 <c>/</c> 를 하나로 맞춘다.</summary>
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
  /// <summary>기본 재시도 정책이 따르는 <c>Retry-After</c> 의 상한(초). 이보다 길면 기다리지 않고 응답을 돌려준다.</summary>
  REST_MAX_RETRY_AFTER_SEC = 60;

/// <summary>
///   기본 재시도 — 429·503 만, 최대 3회. <c>Retry-After</c> 가 있으면 그만큼(<c>REST_MAX_RETRY_AFTER_SEC</c> 를 넘으면
///   재시도하지 않는다), 없으면 1·2·4초. 503 재시도는 멱등 메서드만(<c>SetRetryUnsafeMethods</c>).
/// </summary>
function DefaultRetryPolicy: TRestRetryProc;

/// <summary>고정 토큰 — <c>Authorization: Bearer &lt;토큰&gt;</c>.</summary>
function RestBearer(const AToken: string): TRestAuthProc;
/// <summary>매 요청마다 ATokenGetter 로 토큰을 읽는다(갱신은 부른 쪽의 몫). 빈 값이면 헤더를 넣지 않는다.</summary>
function RestBearerDynamic(const ATokenGetter: TFunc<string>): TRestAuthProc;
/// <summary>API 키를 헤더로(예: <c>RestApiKey('X-API-Key', '...')</c>).</summary>
function RestApiKey(const AHeaderName, AKey: string): TRestAuthProc;
/// <summary>HTTP Basic.</summary>
function RestBasic(const AUser, APassword: string): TRestAuthProc;

implementation

{$REGION 'uses'}
uses
  System.Math,

  Net.HttpUtils;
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

constructor TRestClient.Create(const ABaseUrl: string; const AClient: IHttpClient);
begin
  inherited Create;
  FBaseUrl := ABaseUrl;
  FHttp := AClient;
  FDefaultMethod := 'GET';
  FRetry := DefaultRetryPolicy();
end;

class function TRestClient.New(const ABaseUrl: string; const AClient: IHttpClient): IRestClient;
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

  // 주의: 호출자가 준 클라이언트는 갈아 끼우지 않는다 — 그 클라이언트의 설정(프록시·인증서·쿠키)이 사라진다.
  //   공용 Default 를 쓰고 있을 때만 이 인스턴스 전용을 만든다(공용의 시간 제한을 바꾸지 않기 위해서다).
  if (FHttp = nil) then
  begin
    FHttp := THttpClient.Create(2);
    FOwnsHttp := True;
  end;

  FHttp.TimeoutMs := LMs;
end;

procedure TRestClient.SetUserAgent(const AValue: string);
begin
  FUserAgent := AValue;
end;

function TRestClient.NewRequest(const APath: string): IHttpRequestBuilder;
begin
  Result := THttpRequest.New(FDefaultMethod, JoinUrl(FBaseUrl, APath), FHttp);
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

function _IsIdempotentMethod(const AMethod: string): Boolean;
begin
  // RFC 9110 §9.2.2
  Result := SameText(AMethod, 'GET') or SameText(AMethod, 'HEAD') or SameText(AMethod, 'PUT')
    or SameText(AMethod, 'DELETE') or SameText(AMethod, 'OPTIONS') or SameText(AMethod, 'TRACE');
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

    // 주의: 503 은 서버가 요청을 처리하다 멈췄을 수도 있다 — POST·PATCH 를 다시 보내면 두 번 반영될 수 있다.
    //   429 는 「처리하지 않고 거절했다」이므로 메서드와 상관없이 다시 보낸다.
    if (Result.StatusCode <> 429) and not FRetryUnsafeMethods
      and not _IsIdempotentMethod(LRequest.MethodName) then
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

      LBody.Append(THttpUtils.UrlEncode(AFields[I].Name));
      LBody.Append('=');
      LBody.Append(THttpUtils.UrlEncode(AFields[I].Value));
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
