/// <summary>
///   lumi-api execution: resolves the variables of a request (preparation), sends it and receives the response. OAuth2
///   tokens are kept and renewed before they expire.
/// </summary>
/// <remarks>
///   <para>A <c>traceparent</c> is attached to every request (an existing one is used as is). It is the same as the
///   trace id in the sc-host log, so a log viewer can filter the server log of just that request.</para>
///   <para>Warning: <c>Send</c> blocks. From a screen, call it on a worker thread and abort it from another thread with
///   <c>TApiCancel</c>. Pass copies of what the screen may change while sending, using <c>TApiContext</c> and
///   <c>ApiSnapshot</c>.</para>
/// </remarks>
unit Net.ApiClient.Runner;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Http.Client,
  Net.Http.Proxy,
  Net.Http.CookieJar,
  Net.ApiClient.Model,
  Net.ApiClient.Env;

type
  /// <summary>A request ready to send: all variables resolved and the authentication header attached.</summary>
  TApiPrepared = record
    Method: string;
    Url: string;
    Headers: TApiKeyValues;
    Body: TBytes;
    /// <summary>A multipart field. The value of a file field is the full path. If empty, <c>Body</c> or
/// <c>BodyFile</c>.</summary>
    Parts: TApiKeyValues;
    /// <summary>Full path of the file to send as is.</summary>
    BodyFile: string;
    /// <summary>Values to mask in history and logs.</summary>
    Secrets: TArray<string>;
    /// <summary>Variables whose value was not found; shown before sending.</summary>
    Missing: TArray<string>;
    TraceId: string;
    /// <summary>Header value by name. Empty if absent.</summary>
    function Header(const AName: string): string;
  end;

  /// <summary>The response.</summary>
  TApiResponse = class
  public
    Method: string;
    Url: string;
    StatusCode: Integer;
    StatusText: string;
    Headers: TApiKeyValues;
    Body: TBytes;
    ContentType: string;
    ElapsedMs: Int64;
    /// <summary>Time until the response body started arriving. Equals <c>ElapsedMs</c> if there is no body.</summary>
    FirstByteMs: Int64;
    /// <summary>Number of redirects followed.</summary>
    Hops: Integer;
    TraceId: string;
    /// <summary>Values to mask in history and logs.</summary>
    Secrets: TArray<string>;
    /// <summary>Why it could not be sent (connect failure, timeout, cancel). Empty means a response was received.</summary>
    Error: string;
    /// <summary>Body text, using the charset of <c>Content-Type</c>, or UTF-8 if none.</summary>
    function BodyText: string;
    /// <summary>Whether it is a JSON response (<c>application/json</c>, <c>+json</c>).</summary>
    function IsJson: Boolean;
    /// <summary>Whether it is an image response (<c>image/*</c>; SVG counts as text).</summary>
    function IsImage: Boolean;
    /// <summary>Whether it can be viewed as text: no 0 byte in the leading part.</summary>
    function IsText: Boolean;
    /// <summary>Indented text if JSON, otherwise <c>BodyText</c>.</summary>
    function PrettyBody: string;
    /// <summary>Extracts title and detail if it is problem+json (RFC 9457).</summary>
    function TryProblem(out ATitle, ADetail: string): Boolean;
    /// <summary>Header value by name.</summary>
    function Header(const AName: string): string;
  end;

  /// <summary>Handle that aborts one in-flight send from another thread.</summary>
  TApiCancel = class
  strict private
    FLock: TCriticalSection;
    FCall: THttpCall;
    FIsCancelled: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Cancel;
    /// <summary>The request being sent now (reported by the runner). If already cancelled, it is aborted right there.</summary>
    procedure Watch(const ACall: THttpCall);
    function IsCancelled: Boolean;
  end;

  /// <summary>Sends one request and waits for the answer.</summary>
  TApiExchange = reference to function(const ARequest: TClientRequest): TClientReply;

  /// <summary>OAuth2 token store: one per key (token URL, client, user, scope).</summary>
  TApiTokenCache = class
  strict private
    type
      TEntry = record
        Access: string;
        Refresh: string;
        ExpiresAt: TDateTime;
      end;
    var
      FLock: TCriticalSection;
      FTokens: TDictionary<string, TEntry>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>
    ///   The authentication header value (<c>Bearer …</c>, <c>Basic …</c>). If empty, none is attached. For OAuth2 it
    ///   obtains or renews a token when needed.
    /// </summary>
    /// <param name="AAuth">Authentication settings with variables resolved.</param>
    /// <param name="AClient">HTTP client used for the token request.</param>
    function AuthorizationOf(const AAuth: TApiAuth; const AExchange: TApiExchange): string;
    /// <summary>Discards all stored tokens.</summary>
    procedure Clear;
  end;

  /// <summary>A token could not be obtained.</summary>
  EApiAuth = class(Exception);

  /// <summary>The request runner.</summary>
  TApiRunner = class
  strict private
    FClient: THttpClient;
    FTokens: TApiTokenCache;
    FLock: TCriticalSection;
    FDefaultProxy: TProxySettings;
    FAuthorityFile: string;
    function Exchange(const ARequest: TClientRequest; ACancel: TApiCancel): TClientReply;
    function Build(const AItem: TApiItem; const AAuth: TApiAuth; const ALookup: TApiLookup;
      const AContext: TApiContext; AWithAuth: Boolean; ACancel: TApiCancel): TApiPrepared;
    procedure Apply(const AContext: TApiContext);
    function GetTimeoutSec: Integer;
    procedure SetTimeoutSec(AValue: Integer);
    function GetVerifyCert: Boolean;
    procedure SetVerifyCert(AValue: Boolean);
    function GetFollowRedirects: Boolean;
    procedure SetFollowRedirects(AValue: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>
    ///   Resolves variables and attaches the authentication header (obtaining a token here if needed). It does not send;
    ///   also used for curl export and preview.
    /// </summary>
    /// <param name="AWithAuth">If False, no authentication header is attached (no token is fetched).</param>
    function Prepare(const AItem: TApiItem; const ACollection: TApiCollection; const ALookup: TApiLookup;
      AWithAuth: Boolean = True): TApiPrepared; overload;
    /// <summary>Prepares a copy (<c>ApiSnapshot</c>) with the variables of that moment.</summary>
    function Prepare(const AItem: TApiItem; const AContext: TApiContext; AWithAuth: Boolean = True;
      ACancel: TApiCancel = nil): TApiPrepared; overload;
    /// <summary>Sends a prepared request. On failure it returns a response with <c>Error</c> filled in instead of raising.</summary>
    function SendPrepared(const APrepared: TApiPrepared; ACancel: TApiCancel = nil): TApiResponse;
    /// <summary>Prepares and sends.</summary>
    function Send(const AItem: TApiItem; const ACollection: TApiCollection;
      const ALookup: TApiLookup): TApiResponse; overload;
    /// <summary>Applies the collection's options, then prepares a copy and sends it.</summary>
    function Send(const AItem: TApiItem; const AContext: TApiContext; ACancel: TApiCancel = nil): TApiResponse;
      overload;
    /// <summary>Cookies sent when sending to this address.</summary>
    function CookiesFor(const AUrl: string): TArray<TStoredCookie>;
    procedure ClearCookies;
    /// <summary>Aborts all requests in progress (from another thread).</summary>
    procedure Cancel;
    property Tokens: TApiTokenCache read FTokens;
    /// <summary>Time limit (seconds). Default 30.</summary>
    property TimeoutSec: Integer read GetTimeoutSec write SetTimeoutSec;
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;
    property FollowRedirects: Boolean read GetFollowRedirects write SetFollowRedirects;
  end;

/// <summary>A copy of the request, with inherited authentication resolved into it so it can be sent without the
/// collection. The caller frees it.</summary>
function ApiSnapshot(const AItem: TApiItem; const ACollection: TApiCollection): TApiItem;

/// <summary>A new trace id (32 hex characters).</summary>
function ApiNewTraceId: string;

/// <summary>Extracts the trace id from a <c>traceparent</c> header value. Empty if it is not one.</summary>
function ApiTraceIdOf(const ATraceParent: string): string;

/// <summary>Percent encoding (query and form values).</summary>
function ApiUrlEncode(const AValue: string): string;

implementation

uses
  System.Lang,
  System.DateUtils,
  System.NetEncoding,
  System.Diagnostics,
  System.IOUtils,
  Net.Types,
  Net.Url,
  Net.Http.Multipart,
  Net.Http.Client.Tls,
  System.Json;

resourcestring
  SApiTokenFailed = '토큰을 받지 못했습니다(%d): %s';
  SApiTokenNoUrl = '토큰 주소(tokenUrl)가 비어 있습니다.';
  SApiTokenNoAccess = '토큰 응답에 access_token 이 없습니다: %s';
  SApiNoResponse = '응답이 없습니다';
  SApiCancelled = '취소했습니다';
  SApiNoFile = '파일이 없습니다: %s';
  SApiBadVariables = 'GraphQL 변수가 JSON 객체가 아닙니다';
  SApiBadProxy = '프록시 주소를 읽을 수 없습니다';

var
  GResStrings: array[0..7] of TResStringItem;

const
  /// <summary>만료 이만큼 전이면 미리 갱신한다(초).</summary>
  TOKEN_SKEW_SEC = 30;

{$REGION 'functions'}
function ApiNewTraceId: string;
begin
  Result := TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', '').ToLower;
end;

function ApiTraceIdOf(const ATraceParent: string): string;
begin
  var LParts := ATraceParent.Trim.Split(['-']);
  if (Length(LParts) = 4) and (Length(LParts[1]) = 32) then
  begin
    Exit(LowerCase(LParts[1]));
  end;

  Result := '';
end;

function ApiUrlEncode(const AValue: string): string;
begin
  Result := TNetEncoding.URL.EncodeForm(AValue);
end;

function FindValue(const APairs: TApiKeyValues; const AName: string): string;
begin
  for var LPair in APairs do
  begin
    if SameText(LPair.Name, AName) then
    begin
      Exit(LPair.Value);
    end;
  end;

  Result := '';
end;

function HasHeader(const APairs: TApiKeyValues; const AName: string): Boolean;
begin
  for var LPair in APairs do
  begin
    if SameText(LPair.Name, AName) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function FormEncode(const AFields: TApiKeyValues): string;
begin
  Result := '';
  for var LField in AFields do
  begin
    if not LField.Enabled then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + '&';
    end;

    Result := Result + ApiUrlEncode(LField.Name) + '=' + ApiUrlEncode(LField.Value);
  end;
end;
{$ENDREGION}

function ApiSnapshot(const AItem: TApiItem; const ACollection: TApiCollection): TApiItem;
begin
  var LAuth := if Assigned(ACollection) then ACollection.Auth else Default(TApiAuth);
  LAuth := AItem.EffectiveAuth(LAuth);
  if LAuth.Kind = aakInherit then
  begin
    LAuth.Kind := aakNone;
  end;

  Result := AItem.Clone;
  Result.Auth := LAuth;
end;

{$REGION 'TApiCancel'}
constructor TApiCancel.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TApiCancel.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TApiCancel.Cancel;
begin
  FLock.Enter;
  try
    FIsCancelled := True;
    FCall.Cancel;
  finally
    FLock.Leave;
  end;
end;

procedure TApiCancel.Watch(const ACall: THttpCall);
begin
  FLock.Enter;
  try
    FCall := ACall;
    if FIsCancelled then
    begin
      FCall.Cancel;
    end;
  finally
    FLock.Leave;
  end;
end;

function TApiCancel.IsCancelled: Boolean;
begin
  Result := FIsCancelled;
end;
{$ENDREGION}

{$REGION 'TApiPrepared'}
function TApiPrepared.Header(const AName: string): string;
begin
  Result := FindValue(Headers, AName);
end;
{$ENDREGION}

{$REGION 'TApiResponse'}
function TApiResponse.BodyText: string;
begin
  var LReply := Default(TClientReply);
  LReply.Headers.Add('Content-Type', ContentType);
  LReply.Body := Body;
  Result := LReply.Text;
end;

function TApiResponse.IsImage: Boolean;
begin
  var LType := LowerCase(ContentType);
  Result := LType.StartsWith('image/') and not LType.Contains('svg') and (Length(Body) > 0);
end;

function TApiResponse.IsText: Boolean;
begin
  for var I := 0 to High(Body) do
  begin
    if Body[I] = 0 then
    begin
      Exit(LowerCase(ContentType).Contains('charset=utf-16'));
    end;

    if I > 4096 then
    begin
      Break;
    end;
  end;

  Result := True;
end;

function TApiResponse.IsJson: Boolean;
begin
  var LType := LowerCase(ContentType);
  Result := LType.Contains('application/json') or LType.Contains('+json');
end;

function TApiResponse.PrettyBody: string;
begin
  Result := BodyText;
  if not IsJson or (Trim(Result) = '') then
  begin
    Exit;
  end;

  { what the server sent, only its spaces changed: broken JSON is what it said, and stays }
  Result := ApiIndentJson(Result);
end;

function TApiResponse.TryProblem(out ATitle, ADetail: string): Boolean;
begin
  ATitle := '';
  ADetail := '';
  Result := False;
  if not LowerCase(ContentType).Contains('problem+json') then
  begin
    Exit;
  end;

  try
    var LValue := TJsonBaseObject.Parse(BodyText);
    try
      if LValue is TJsonObject then
      begin
        ATitle := TJsonObject(LValue).S['title'];
        ADetail := TJsonObject(LValue).S['detail'];
        Result := (ATitle <> '') or (ADetail <> '');
      end;
    finally
      LValue.Free;
    end;
  except
    on E: EJsonException do
    begin
      Result := False;
    end;
  end;
end;

function TApiResponse.Header(const AName: string): string;
begin
  Result := FindValue(Headers, AName);
end;
{$ENDREGION}

{$REGION 'TApiTokenCache'}
constructor TApiTokenCache.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FTokens := TDictionary<string, TEntry>.Create;
end;

destructor TApiTokenCache.Destroy;
begin
  FTokens.Free;
  FLock.Free;
  inherited;
end;

procedure TApiTokenCache.Clear;
begin
  FLock.Enter;
  try
    FTokens.Clear;
  finally
    FLock.Leave;
  end;
end;

function TApiTokenCache.AuthorizationOf(const AAuth: TApiAuth; const AExchange: TApiExchange): string;

  function Grant(const AForm: string): TEntry;
  begin
    var LRequest := TClientRequest.Make('POST', AAuth.TokenUrl);
    LRequest.Headers['Accept'] := 'application/json';
    LRequest.SetBytes(TEncoding.UTF8.GetBytes(AForm), 'application/x-www-form-urlencoded');
    var LReply := AExchange(LRequest);
    var LText := if LReply.Failure.Ok then LReply.Text else LReply.Failure.Text;
    if (LReply.StatusCode <> 200) then
    begin
      raise EApiAuth.CreateFmt(SRes(@SApiTokenFailed), [LReply.StatusCode, LText]);
    end;

    var LValue := TJsonBaseObject.Parse(LText);
    try
      if not (LValue is TJsonObject) or (TJsonObject(LValue).S['access_token'] = '') then
      begin
        raise EApiAuth.CreateFmt(SRes(@SApiTokenNoAccess), [LText]);
      end;

      var LObj := TJsonObject(LValue);
      Result.Access := LObj.S['access_token'];
      Result.Refresh := LObj.S['refresh_token'];
      var LExpires := LObj.I['expires_in'];
      if LExpires <= 0 then
      begin
        LExpires := 300;
      end;

      Result.ExpiresAt := IncSecond(Now, LExpires);
    finally
      LValue.Free;
    end;
  end;

  function BaseForm: string;
  begin
    Result := 'client_id=' + ApiUrlEncode(AAuth.ClientId);
    if AAuth.ClientSecret <> '' then
    begin
      Result := Result + '&client_secret=' + ApiUrlEncode(AAuth.ClientSecret);
    end;

    if AAuth.Scope <> '' then
    begin
      Result := Result + '&scope=' + ApiUrlEncode(AAuth.Scope);
    end;
  end;

begin
  case AAuth.Kind of
    aakBearer:
    begin
      if AAuth.Token = '' then
      begin
        Exit('');
      end;

      Exit('Bearer ' + AAuth.Token);
    end;

    aakBasic:
    begin
      var LPair := TEncoding.UTF8.GetBytes(AAuth.Username + ':' + AAuth.Password);
      Exit('Basic ' + TNetEncoding.Base64String.EncodeBytesToString(LPair));
    end;

    aakOAuth2Password, aakOAuth2Client:
    begin
      if AAuth.TokenUrl = '' then
      begin
        raise EApiAuth.Create(SRes(@SApiTokenNoUrl));
      end;
    end;
  else
    Exit('');
  end;

  var LKey := string.Join(#1, [AAuth.TokenUrl, AAuth.ClientId, AAuth.Username, AAuth.Scope, Ord(AAuth.Kind).ToString]);
  var LEntry: TEntry;
  var LHave: Boolean;
  FLock.Enter;
  try
    LHave := FTokens.TryGetValue(LKey, LEntry);
  finally
    FLock.Leave;
  end;

  if LHave and (IncSecond(Now, TOKEN_SKEW_SEC) < LEntry.ExpiresAt) then
  begin
    Exit('Bearer ' + LEntry.Access);
  end;

  var LNew: TEntry;
  var LDone := False;
  if LHave and (LEntry.Refresh <> '') then
  begin
    // 주의: 갱신이 실패하면(토큰 회전·만료) 처음부터 다시 받는다 — 사용자가 손댈 일이 아니다.
    try
      LNew := Grant('grant_type=refresh_token&refresh_token=' + ApiUrlEncode(LEntry.Refresh) + '&' + BaseForm);
      LDone := True;
    except
      on E: EApiAuth do
      begin
        LDone := False;
      end;
    end;
  end;

  if not LDone then
  begin
    if AAuth.Kind = aakOAuth2Password then
    begin
      LNew := Grant('grant_type=password&username=' + ApiUrlEncode(AAuth.Username) + '&password=' +
        ApiUrlEncode(AAuth.Password) + '&' + BaseForm);
    end
    else
    begin
      LNew := Grant('grant_type=client_credentials&' + BaseForm);
    end;
  end;

  FLock.Enter;
  try
    FTokens.AddOrSetValue(LKey, LNew);
  finally
    FLock.Leave;
  end;

  Result := 'Bearer ' + LNew.Access;
end;
{$ENDREGION}

{$REGION 'TApiRunner'}
constructor TApiRunner.Create;
begin
  inherited Create;
  FClient := THttpClient.Create;
  FClient.TlsFactory := OpenSslTls;
  FClient.MaxPerHost := 16;
  SetTimeoutSec(API_TIMEOUT_SEC);
  FTokens := TApiTokenCache.Create;
  FLock := TCriticalSection.Create;
  FDefaultProxy := FClient.Proxy;
end;

destructor TApiRunner.Destroy;
begin
  { waits for what is still under way }
  FClient.Free;
  FTokens.Free;
  FLock.Free;
  inherited;
end;

function TApiRunner.GetTimeoutSec: Integer;
begin
  Result := FClient.QuietMs div 1000;
end;

procedure TApiRunner.SetTimeoutSec(AValue: Integer);
begin
  FClient.QuietMs := AValue * 1000;
  FClient.ConnectMs := AValue * 1000;
end;

function TApiRunner.GetVerifyCert: Boolean;
begin
  Result := (FClient.Tls.AcceptAnyPeerReason = '');
end;

procedure TApiRunner.SetVerifyCert(AValue: Boolean);
begin
  var LTls := FClient.Tls;
  LTls.AcceptAnyPeerReason := if AValue then '' else 'API client: certificate check turned off by the user';
  FClient.Tls := LTls;
end;

function TApiRunner.GetFollowRedirects: Boolean;
begin
  Result := FClient.FollowRedirects;
end;

procedure TApiRunner.SetFollowRedirects(AValue: Boolean);
begin
  FClient.FollowRedirects := AValue;
end;

procedure TApiRunner.Cancel;
begin
  FClient.CancelAll;
end;

function TApiRunner.Exchange(const ARequest: TClientRequest; ACancel: TApiCancel): TClientReply;
begin
  if ACancel = nil then
  begin
    Exit(FClient.Send(ARequest));
  end;

  if ACancel.IsCancelled then
  begin
    Result := Default(TClientReply);
    Result.Failure := TNetError.Make(nfCancelled, SRes(@SApiCancelled));
    Exit;
  end;

  var LReply := Default(TClientReply);
  var LDone := autofree TEvent.Create(nil, True, False, '');
  ACancel.Watch(FClient.Start(ARequest,
    procedure(const AReply: TClientReply)
    begin
      LReply := AReply;
      LDone.SetEvent;
    end));
  LDone.WaitFor(INFINITE);
  Result := LReply;
end;

procedure TApiRunner.Apply(const AContext: TApiContext);
begin
  var LOptions := AContext.Options;
  FLock.Enter;
  try
    SetTimeoutSec(if LOptions.TimeoutSec > 0 then LOptions.TimeoutSec else API_TIMEOUT_SEC);
    FClient.FollowRedirects := not LOptions.NoRedirects;
    FClient.UseCookies := not LOptions.NoCookies;

    { a change of these two closes the idle connections: only when it is one }
    var LProxy := FDefaultProxy;
    if LOptions.ProxyKind = apkNone then
    begin
      LProxy := TProxySettings.None;
    end;

    if (LOptions.ProxyKind = apkCustom) and not TProxySettings.TryParse(AContext.Expand(LOptions.Proxy), LProxy) then
    begin
      raise EApiAuth.Create(SRes(@SApiBadProxy));
    end;

    if not LProxy.IsSame(FClient.Proxy) then
    begin
      FClient.Proxy := LProxy;
    end;

    var LFile := AContext.FullPath(AContext.Expand(LOptions.AuthorityFile));
    if LFile <> FAuthorityFile then
    begin
      if (LFile <> '') and not TFile.Exists(LFile) then
      begin
        raise EApiAuth.CreateFmt(SRes(@SApiNoFile), [LFile]);
      end;

      var LTls := FClient.Tls;
      LTls.ExtraAuthorities := if LFile = '' then '' else TFile.ReadAllText(LFile);
      FClient.Tls := LTls;
      FAuthorityFile := LFile;
    end;
  finally
    FLock.Leave;
  end;
end;

function TApiRunner.CookiesFor(const AUrl: string): TArray<TStoredCookie>;
begin
  Result := nil;
  var LParts: TUrlParts;
  if TrySplitUrl(AUrl, LParts) then
  begin
    Result := FClient.Cookies.CookiesFor(LParts);
  end;
end;

procedure TApiRunner.ClearCookies;
begin
  FClient.Cookies.Clear;
end;

function TApiRunner.Prepare(const AItem: TApiItem; const ACollection: TApiCollection;
  const ALookup: TApiLookup; AWithAuth: Boolean): TApiPrepared;
begin
  var LAuth := if Assigned(ACollection) then ACollection.Auth else Default(TApiAuth);
  Result := Build(AItem, AItem.EffectiveAuth(LAuth), ALookup, nil, AWithAuth, nil);
end;

function TApiRunner.Prepare(const AItem: TApiItem; const AContext: TApiContext; AWithAuth: Boolean;
  ACancel: TApiCancel): TApiPrepared;
begin
  Result := Build(AItem, AItem.Auth, AContext.Lookup, AContext, AWithAuth, ACancel);
end;

function TApiRunner.Build(const AItem: TApiItem; const AAuth: TApiAuth; const ALookup: TApiLookup;
  const AContext: TApiContext; AWithAuth: Boolean; ACancel: TApiCancel): TApiPrepared;
var
  LMissing: TList<string>;

  function X(const AText: string): string;
  begin
    var LRes := ApiExpand(AText, ALookup);
    for var LName in LRes.Missing do
    begin
      if not LMissing.Contains(LName) then
      begin
        LMissing.Add(LName);
      end;
    end;

    Result := LRes.Text;
  end;

  function Fields: TApiKeyValues;
  begin
    Result := nil;
    for var LField in AItem.Body.Fields do
    begin
      if LField.Enabled and (LField.Name <> '') then
      begin
        var LPair := TApiKeyValue.Create(X(LField.Name), X(LField.Value));
        LPair.IsFile := LField.IsFile;
        if LPair.IsFile and Assigned(AContext) then
        begin
          LPair.Value := AContext.FullPath(LPair.Value);
        end;

        Result := Result + [LPair];
      end;
    end;
  end;

begin
  Result := Default(TApiPrepared);
  LMissing := TList<string>.Create;
  try
    Result.Method := ApiNormalizeMethod(AItem.Method);

    // URL + 쿼리
    var LUrl := X(Trim(AItem.Url));
    var LQuery := '';
    for var LPair in AItem.Query do
    begin
      if not LPair.Enabled then
      begin
        Continue;
      end;

      if LQuery <> '' then
      begin
        LQuery := LQuery + '&';
      end;

      LQuery := LQuery + ApiUrlEncode(X(LPair.Name)) + '=' + ApiUrlEncode(X(LPair.Value));
    end;

    if LQuery <> '' then
    begin
      if LUrl.Contains('?') then
      begin
        LUrl := LUrl + '&' + LQuery;
      end
      else
      begin
        LUrl := LUrl + '?' + LQuery;
      end;
    end;

    Result.Url := LUrl;

    // 헤더
    Result.Headers := nil;
    for var LPair in AItem.Headers do
    begin
      if LPair.Enabled and (Trim(LPair.Name) <> '') then
      begin
        Result.Headers := Result.Headers + [TApiKeyValue.Create(X(LPair.Name), X(LPair.Value))];
      end;
    end;

    // 본문
    Result.Body := nil;
    case AItem.Body.Kind of
      abkJson:
      begin
        Result.Body := TEncoding.UTF8.GetBytes(X(AItem.Body.Text));
        if not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', 'application/json')];
        end;
      end;

      abkForm:
      begin
        Result.Body := TEncoding.UTF8.GetBytes(FormEncode(Fields));
        if not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type',
            'application/x-www-form-urlencoded')];
        end;
      end;

      abkRaw:
      begin
        Result.Body := TEncoding.UTF8.GetBytes(X(AItem.Body.Text));
        if (AItem.Body.ContentType <> '') and not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', AItem.Body.ContentType)];
        end;
      end;

      abkMultipart:
        Result.Parts := Fields;

      abkBinary:
      begin
        Result.BodyFile := X(AItem.Body.FileName);
        if Assigned(AContext) then
        begin
          Result.BodyFile := AContext.FullPath(Result.BodyFile);
        end;

        if (AItem.Body.ContentType <> '') and not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', AItem.Body.ContentType)];
        end;
      end;

      abkGraphQL:
      begin
        var LObj := autofree TJsonObject.Create;
        LObj.S['query'] := X(AItem.Body.Text);
        var LVariables := Trim(X(AItem.Body.Variables));
        if LVariables <> '' then
        begin
          var LValue: TJsonBaseObject := nil;
          try
            LValue := TJsonBaseObject.Parse(LVariables);
          except
            on E: EJsonException do
            begin
              raise EApiAuth.Create(SRes(@SApiBadVariables));
            end;
          end;

          if not (LValue is TJsonObject) then
          begin
            LValue.Free;
            raise EApiAuth.Create(SRes(@SApiBadVariables));
          end;

          { LObj owns it from here }
          LObj.O['variables'] := TJsonObject(LValue);
        end;

        Result.Body := TEncoding.UTF8.GetBytes(LObj.ToJSON(True));
        if not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', 'application/json')];
        end;
      end;
    end;

    { what is hidden in the history: the secrets of the place, and the ones written into the request itself }
    if Assigned(AContext) then
    begin
      Result.Secrets := AContext.Secrets;
    end;

    for var LPair in Result.Headers do
    begin
      if ApiIsSecretHeader(LPair.Name) then
      begin
        { with its scheme, and what comes after it }
        Result.Secrets := Result.Secrets + [LPair.Value, Copy(LPair.Value, Pos(' ', LPair.Value) + 1, MaxInt)];
      end;
    end;

    // 추적 — 사용자가 넣은 traceparent 가 있으면 그것을 따른다.
    var LTraceParent := FindValue(Result.Headers, 'traceparent');
    Result.TraceId := ApiTraceIdOf(LTraceParent);
    if Result.TraceId = '' then
    begin
      Result.TraceId := ApiNewTraceId;
      var LSpan := Copy(ApiNewTraceId, 1, 16);
      Result.Headers := Result.Headers + [TApiKeyValue.Create('traceparent',
        '00-' + Result.TraceId + '-' + LSpan + '-01')];
    end;

    // 인증 — 사용자가 Authorization 을 직접 넣었으면 그것이 이긴다.
    var LAuth := AAuth;
    LAuth.Token := X(LAuth.Token);
    LAuth.Username := X(LAuth.Username);
    LAuth.Password := X(LAuth.Password);
    LAuth.TokenUrl := X(LAuth.TokenUrl);
    LAuth.ClientId := X(LAuth.ClientId);
    LAuth.ClientSecret := X(LAuth.ClientSecret);
    LAuth.Scope := X(LAuth.Scope);
    LAuth.KeyName := X(LAuth.KeyName);
    Result.Secrets := Result.Secrets + [LAuth.Token, LAuth.Password, LAuth.ClientSecret];
    if AWithAuth and (LAuth.Kind = aakApiKey) and (LAuth.KeyName <> '') then
    begin
      if LAuth.KeyInQuery then
      begin
        Result.Url := Result.Url + (if Result.Url.Contains('?') then '&' else '?') + ApiUrlEncode(LAuth.KeyName) + '=' +
          ApiUrlEncode(LAuth.Token);
      end
      else
      begin
        if not HasHeader(Result.Headers, LAuth.KeyName) then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create(LAuth.KeyName, LAuth.Token)];
        end;
      end;
    end;

    if AWithAuth and not HasHeader(Result.Headers, 'Authorization') then
    begin
      var LValue := FTokens.AuthorizationOf(LAuth,
        function(const ARequest: TClientRequest): TClientReply
        begin
          Result := Self.Exchange(ARequest, ACancel);
        end);
      if LValue <> '' then
      begin
        Result.Headers := Result.Headers + [TApiKeyValue.Create('Authorization', LValue)];
        Result.Secrets := Result.Secrets + [Copy(LValue, Pos(' ', LValue) + 1, MaxInt)];
      end;
    end;

    Result.Missing := LMissing.ToArray;
  finally
    LMissing.Free;
  end;
end;

function TApiRunner.SendPrepared(const APrepared: TApiPrepared; ACancel: TApiCancel): TApiResponse;
begin
  Result := TApiResponse.Create;
  Result.Method := APrepared.Method;
  Result.Url := APrepared.Url;
  Result.TraceId := APrepared.TraceId;
  Result.Secrets := APrepared.Secrets;
  var LRequest := TClientRequest.Make(APrepared.Method, APrepared.Url);
  for var LPair in APrepared.Headers do
  begin
    LRequest.Headers.Add(LPair.Name, LPair.Value);
  end;

  for var LPart in APrepared.Parts do
  begin
    if LPart.IsFile and not TFile.Exists(LPart.Value) then
    begin
      Result.Error := Format(SRes(@SApiNoFile), [LPart.Value]);
      Exit;
    end;
  end;

  if (APrepared.BodyFile <> '') and not TFile.Exists(APrepared.BodyFile) then
  begin
    Result.Error := Format(SRes(@SApiNoFile), [APrepared.BodyFile]);
    Exit;
  end;

  if Length(APrepared.Parts) > 0 then
  begin
    var LStream := TMultipartStream.Create;
    try
      for var LPart in APrepared.Parts do
      begin
        if LPart.IsFile then
        begin
          LStream.AddStream(LPart.Name, ExtractFileName(LPart.Value), '',
            TFileStream.Create(LPart.Value, fmOpenRead or fmShareDenyNone), True);
        end
        else
        begin
          LStream.AddField(LPart.Name, LPart.Value);
        end;
      end;
    except
      on E: Exception do
      begin
        LStream.Free;
        Result.Error := E.Message;
        Exit;
      end;
    end;

    LRequest.SetMultipart(LStream);
  end
  else
  begin
    if APrepared.BodyFile <> '' then
    begin
      LRequest.SetFile(APrepared.BodyFile);
    end
    else
    begin
      if Length(APrepared.Body) > 0 then
      begin
        LRequest.SetBytes(APrepared.Body);
      end;
    end;
  end;

  var LWatch := TStopwatch.StartNew;
  var LFirst: Int64 := -1;
  LRequest.OnHead :=
    procedure(const AHead: TClientReply; var AUse: TBodyUse; var AMaxBytes: Int64)
    begin
      LFirst := LWatch.ElapsedMilliseconds;
    end;
  var LReply := Exchange(LRequest, ACancel);
  Result.ElapsedMs := LWatch.ElapsedMilliseconds;
  Result.FirstByteMs := if LFirst >= 0 then LFirst else Result.ElapsedMs;
  if not LReply.Failure.Ok then
  begin
    if Assigned(ACancel) and ACancel.IsCancelled then
    begin
      Result.Error := SRes(@SApiCancelled);
    end
    else
    begin
      Result.Error := if LReply.Failure.Text <> '' then LReply.Failure.Text else SRes(@SApiNoResponse);
    end;

    Exit;
  end;

  Result.StatusCode := LReply.StatusCode;
  Result.StatusText := LReply.Reason;
  Result.Hops := LReply.Hops;
  if LReply.Url <> '' then
  begin
    Result.Url := LReply.Url;
  end;

  Result.ContentType := LReply.Header('Content-Type');
  for var LPair in LReply.Headers.ToArray do
  begin
    Result.Headers := Result.Headers + [TApiKeyValue.Create(LPair.Name, LPair.Value)];
  end;

  Result.Body := LReply.Body;
end;

function FailedResponse(const AItem: TApiItem; const AError: string): TApiResponse;
begin
  Result := TApiResponse.Create;
  Result.Method := AItem.Method;
  Result.Url := AItem.Url;
  Result.Error := AError;
end;

function TApiRunner.Send(const AItem: TApiItem; const ACollection: TApiCollection;
  const ALookup: TApiLookup): TApiResponse;
begin
  var LPrepared: TApiPrepared;
  try
    LPrepared := Prepare(AItem, ACollection, ALookup);
  except
    on E: Exception do
    begin
      Exit(FailedResponse(AItem, E.Message));
    end;
  end;

  Result := SendPrepared(LPrepared);
end;

function TApiRunner.Send(const AItem: TApiItem; const AContext: TApiContext; ACancel: TApiCancel): TApiResponse;
begin
  var LPrepared: TApiPrepared;
  try
    Apply(AContext);
    LPrepared := Prepare(AItem, AContext, True, ACancel);
  except
    on E: Exception do
    begin
      Result := FailedResponse(AItem, if Assigned(ACancel) and ACancel.IsCancelled then SRes(@SApiCancelled) else E.Message);
      { the server's answer to a refused token can hold what was sent to it }
      Result.Secrets := AContext.Secrets + [AItem.Auth.Token, AItem.Auth.Password, AItem.Auth.ClientSecret];
      Exit;
    end;
  end;

  Result := SendPrepared(LPrepared, ACancel);
end;
{$ENDREGION}

initialization
  GResStrings[0].Res := @SApiTokenFailed; GResStrings[0].Name := 'SApiTokenFailed';
  GResStrings[1].Res := @SApiTokenNoUrl; GResStrings[1].Name := 'SApiTokenNoUrl';
  GResStrings[2].Res := @SApiTokenNoAccess; GResStrings[2].Name := 'SApiTokenNoAccess';
  GResStrings[3].Res := @SApiNoResponse; GResStrings[3].Name := 'SApiNoResponse';
  GResStrings[4].Res := @SApiCancelled; GResStrings[4].Name := 'SApiCancelled';
  GResStrings[5].Res := @SApiNoFile; GResStrings[5].Name := 'SApiNoFile';
  GResStrings[6].Res := @SApiBadVariables; GResStrings[6].Name := 'SApiBadVariables';
  GResStrings[7].Res := @SApiBadProxy; GResStrings[7].Name := 'SApiBadProxy';
  RegisterLangStrings('Net.ApiClient.Runner', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
