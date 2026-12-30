/// <summary>
///   The connection of the REST data components: where a backend is (BaseUrl), how it is signed in to (Auth), what
///   every call carries (Headers), and how a failure is told (HTTP status, or an error code in the JSON). It sends one
///   call of any method and gives back the JSON the backend answered, an object or an array.
/// </summary>
/// <remarks>
///   Not published: the token, the API key, the password (a form file would keep them in plain text). They are set in code:
///   SetToken, SetApiKey, SetPassword.
/// </remarks>
unit Data.Rest.Connection;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json,
  Net.HttpRequest,
  Net.RestClient;
{$ENDREGION}

const
  /// <summary>
  ///   The time limit (ms) of a call made at design time, on the IDE's thread: a backend that does not answer stops the
  ///   IDE for that long, so it is far shorter than a program's.
  /// </summary>
  RESTDESIGN_TIMEOUT_MS = 5000;

type
  /// <summary>How the connection signs in: no header, Authorization: Bearer, a key in a header, or Basic.</summary>
  TRestAuthKind = (raNone, raBearer, raApiKey, raBasic);

  /// <summary>A failure the app may take over: AHandled True raises nothing.</summary>
  TRestErrorEvent = procedure(ASender: TObject; const ACode, AMessage: string; var AHandled: Boolean) of object;

  /// <summary>What a login made.</summary>
  TRestLoginResult = record
    Token: string;
    /// <summary>0: its end is not known.</summary>
    ExpiresAt: TDateTime;
    UserId: string;
  end;

  /// <summary>
  ///   The login window, given by the app (or the design-time package): the connection knows no way to log in (SSO,
  ///   certificate, OTP), only where the window is asked for.
  /// </summary>
  IRestLoginDialog = interface
    ['{7B3D9E21-5C48-4F6A-A1D0-62E8B4C9F315}']
    /// <returns>True when logged in, False when the user cancelled.</returns>
    function Execute(AConnection: TComponent; out AResult: TRestLoginResult): Boolean;
  end;

  /// <summary>A call failed: an HTTP failure, or the error code of the backend's answer.</summary>
  /// <remarks>
  ///   Net.RestClient gives an HTTP failure as a status, not an exception: this unit's CheckReply is the one place
  ///   that turns it into one.
  /// </remarks>
  ERestError = class(Exception)
  strict private
    FCode: string;
    FServerMessage: string;
  public
    constructor Create(const ACode, AServerMessage: string);
    /// <summary>The backend's error code, the HTTP status for an HTTP failure; empty when the backend was not reached.</summary>
    property Code: string read FCode;
    /// <summary>The backend's message; the body for an HTTP failure.</summary>
    property ServerMessage: string read FServerMessage;
  end;

  /// <summary>Connects to one REST backend: its address, the way to sign in (bearer, API key, basic) and common headers.</summary>
  [ComponentPlatforms(pfidWindows)]
  TRestConnection = class(TComponent)
  strict private
    FApiKey: string;
    FApiKeyHeader: string;
    FAuth: TRestAuthKind;
    FBaseUrl: string;
    FClient: IRestClient;
    FErrorCodePath: string;
    FErrorMessagePath: string;
    FHeaders: TStrings;
    FPassword: string;
    FSchemaDataPath: string;
    FSchemaGetPath: string;
    FSchemaListPath: string;
    FServiceCallPath: string;
    FSuccessValue: string;
    FTimeoutMs: Integer;
    FToken: string;
    FTokenExpiresAt: TDateTime;
    FUserName: string;
    FOnTokenExpired: TNotifyEvent;
    function CheckReply(const AReply: IHttpReply): TJsonBaseObject;
    function EnsureClient: IRestClient;
    procedure Reset;
    procedure SetApiKeyHeader(const AValue: string);
    procedure SetAuth(AValue: TRestAuthKind);
    procedure SetBaseUrl(const AValue: string);
    procedure SetHeaders(AValue: TStrings);
    procedure SetTimeoutMs(AValue: Integer);
    procedure SetUserName(const AValue: string);
    function UnwrapSchemaData(AEnvelope: TJsonObject): TJsonObject;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>The connection a data set uses when it names none: the app sets it once (nil: none).</summary>
    class function DefaultConnection: TRestConnection; static;
    class procedure SetDefaultConnection(AConnection: TRestConnection); static;

    /// <summary>The token the app got by logging in. Auth raBearer sends it on every call.</summary>
    procedure SetToken(const AToken: string; AExpiresAt: TDateTime);
    procedure SetApiKey(const AKey: string);
    procedure SetPassword(const APassword: string);
    /// <summary>A token that is there and has not run out (for Auth other than raBearer: True).</summary>
    function HasValidToken: Boolean;
    /// <summary>
    ///   For raBearer, a token there is none (or run out) asked of the registered login window, else of OnTokenExpired,
    ///   else an ERestError. Every call goes through it first.
    /// </summary>
    /// <returns>False when the user cancelled the login: a quiet failure, not an error.</returns>
    function EnsureToken: Boolean;

    /// <summary>
    ///   One call. AQuery is an encoded query string without '?', ABody is sent as JSON (its owner stays the caller).
    /// </summary>
    /// <param name="AResult">
    ///   What the backend answered: an object or an array, caller's. nil for an empty answer (204) and when the login was
    ///   cancelled (the result is then False).
    /// </param>
    /// <returns>False when the login was cancelled.</returns>
    /// <remarks>ErrorCodePath is looked at in an answer that is an object only.</remarks>
    /// <exception cref="ERestError">An HTTP failure, an error code of the backend, an answer that is no JSON.</exception>
    function Send(const AMethod, APath, AQuery: string; ABody: TJsonBaseObject; out AResult: TJsonBaseObject): Boolean;

    /// <summary>Service mode: the service called, POST to ServiceCallPath ({serviceId} replaced). nil: login cancelled.</summary>
    function CallService(const AServiceId: string; APayload: TJsonObject): TJsonObject;
    function GetServiceSchema(const AServiceId: string): TJsonObject;
    function ListServices(const AQuery, AGroup: string; APage, ASize: Integer): TJsonObject;
  published
    property ApiKeyHeader: string read FApiKeyHeader write SetApiKeyHeader;
    property Auth: TRestAuthKind read FAuth write SetAuth default raNone;
    /// <summary>The backend's base URL (https://api.example.com/v1); the paths follow it.</summary>
    property BaseUrl: string read FBaseUrl write SetBaseUrl;
    /// <summary>Where the error code is in the answer (a dotted path, resultCode). Empty: the HTTP status only.</summary>
    property ErrorCodePath: string read FErrorCodePath write FErrorCodePath;
    property ErrorMessagePath: string read FErrorMessagePath write FErrorMessagePath;
    /// <summary>What every call carries, one Name=Value a line.</summary>
    property Headers: TStrings read FHeaders write SetHeaders;
    /// <summary>Where the body is in a service list or schema answer (data); empty: the answer itself.</summary>
    property SchemaDataPath: string read FSchemaDataPath write FSchemaDataPath;
    property SchemaGetPath: string read FSchemaGetPath write FSchemaGetPath;
    property SchemaListPath: string read FSchemaListPath write FSchemaListPath;
    property ServiceCallPath: string read FServiceCallPath write FServiceCallPath;
    /// <summary>The error code that means success (0).</summary>
    property SuccessValue: string read FSuccessValue write FSuccessValue;
    property TimeoutMs: Integer read FTimeoutMs write SetTimeoutMs default 30000;
    /// <summary>The user of raBasic.</summary>
    property UserName: string read FUserName write SetUserName;
    /// <summary>A bearer token that is not there, or run out, with no login window: the handler must SetToken.</summary>
    property OnTokenExpired: TNotifyEvent read FOnTokenExpired write FOnTokenExpired;
  end;

/// <summary>The login window of the app; nil takes it away.</summary>
procedure RegisterRestLoginDialog(const ADialog: IRestLoginDialog);
function RestLoginDialog: IRestLoginDialog;

/// <summary>A value as one path segment: '/', '?', '#', '%' and the like are percent-encoded.</summary>
function EncodeRestSegment(const AValue: string): string;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  System.JsonHelpers;
{$ENDREGION}

var
  GLoginDialog: IRestLoginDialog;
  GDefault: TRestConnection;

procedure RegisterRestLoginDialog(const ADialog: IRestLoginDialog);
begin
  GLoginDialog := ADialog;
end;

function RestLoginDialog: IRestLoginDialog;
begin
  Result := GLoginDialog;
end;

{ '%' too: TURLEncoding.Encode lets a '%' and two hex digits through before it looks at the set, so a '%41' would go
  out as it is and the backend read an 'A' - only EncodePercent stops that }
function EncodeRestSegment(const AValue: string): string;
begin
  Result := TNetEncoding.URL.Encode(AValue,
    [Ord('/'), Ord('\'), Ord('?'), Ord('#'), Ord('"'), Ord('<'), Ord('>'), Ord('^'), Ord('`'), Ord('{'), Ord('}'),
     Ord('|')], [TURLEncoding.TEncodeOption.EncodePercent]);
end;

{ the body of an HTTP failure shortened for a message: what it carries is business data }
function ShortBody(const ABody: string): string;
const
  MaxBody = 300;
begin
  if Length(ABody) <= MaxBody then
    Exit(ABody);
  Result := Copy(ABody, 1, MaxBody) + '...';
end;

{$REGION 'ERestError'}
constructor ERestError.Create(const ACode, AServerMessage: string);
begin
  FCode := ACode;
  FServerMessage := AServerMessage;
  if ACode <> '' then
    inherited Create(Format('[%s] %s', [ACode, ShortBody(AServerMessage)]))
  else
    inherited Create(AServerMessage);
end;
{$ENDREGION}

{$REGION 'TRestConnection'}
constructor TRestConnection.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTimeoutMs := 30000;
  FHeaders := TStringList.Create;
end;

destructor TRestConnection.Destroy;
begin
  if GDefault = Self then
    GDefault := nil;
  FHeaders.Free;
  inherited;
end;

class function TRestConnection.DefaultConnection: TRestConnection;
begin
  Result := GDefault;
end;

class procedure TRestConnection.SetDefaultConnection(AConnection: TRestConnection);
begin
  GDefault := AConnection;
end;

{ the client again at the next call: its base, time limits, headers and sign-in are all fixed when it is made }
procedure TRestConnection.Reset;
begin
  FClient := nil;
end;

function TRestConnection.EnsureClient: IRestClient;
begin
  if FClient = nil then
  begin
    FClient := TRestClient.New(FBaseUrl);
    FClient.SetTimeouts(FTimeoutMs, FTimeoutMs, FTimeoutMs);
    for var I := 0 to FHeaders.Count - 1 do
      if FHeaders.Names[I] <> '' then
        FClient.SetDefaultHeader(FHeaders.Names[I], FHeaders.ValueFromIndex[I]);
    case FAuth of
      raBearer:
        { the token as it is at each call, not as it was when the client was made }
        FClient.SetAuth(RestBearerDynamic(
          function: string
          begin
            Result := FToken;
          end));
      raApiKey:
        if (FApiKeyHeader <> '') and (FApiKey <> '') then
          FClient.SetAuth(RestApiKey(FApiKeyHeader, FApiKey));
      raBasic:
        FClient.SetAuth(RestBasic(FUserName, FPassword));
    end;
  end;
  Result := FClient;
end;

procedure TRestConnection.SetApiKeyHeader(const AValue: string);
begin
  FApiKeyHeader := AValue;
  Reset;
end;

procedure TRestConnection.SetAuth(AValue: TRestAuthKind);
begin
  FAuth := AValue;
  Reset;
end;

procedure TRestConnection.SetBaseUrl(const AValue: string);
begin
  if FBaseUrl = AValue then
    Exit;
  FBaseUrl := AValue;
  Reset;
end;

procedure TRestConnection.SetHeaders(AValue: TStrings);
begin
  FHeaders.Assign(AValue);
  Reset;
end;

procedure TRestConnection.SetTimeoutMs(AValue: Integer);
begin
  if FTimeoutMs = AValue then
    Exit;
  FTimeoutMs := AValue;
  Reset;
end;

procedure TRestConnection.SetUserName(const AValue: string);
begin
  FUserName := AValue;
  Reset;
end;

procedure TRestConnection.SetToken(const AToken: string; AExpiresAt: TDateTime);
begin
  FToken := AToken;
  FTokenExpiresAt := AExpiresAt;
end;

procedure TRestConnection.SetApiKey(const AKey: string);
begin
  FApiKey := AKey;
  Reset;
end;

procedure TRestConnection.SetPassword(const APassword: string);
begin
  FPassword := APassword;
  Reset;
end;

function TRestConnection.HasValidToken: Boolean;
begin
  if FAuth <> raBearer then
    Exit(True);
  Result := (FToken <> '') and ((FTokenExpiresAt = 0) or (FTokenExpiresAt > Now));
end;

function TRestConnection.EnsureToken: Boolean;
begin
  if HasValidToken then
    Exit(True);
  { the login window belongs to the main thread: a call on a worker whose token ran out fails, it opens no window }
  if TThread.CurrentThread.ThreadID <> MainThreadID then
    raise ERestError.Create('', 'The token ran out during a background call.');
  var Dialog := RestLoginDialog;
  if Assigned(Dialog) then
  begin
    var Made := Default(TRestLoginResult);
    if Dialog.Execute(Self, Made) then
    begin
      SetToken(Made.Token, Made.ExpiresAt);
      Exit(True);
    end;
    { cancelled: a quiet failure }
    Exit(False);
  end;
  if Assigned(FOnTokenExpired) then
  begin
    FOnTokenExpired(Self);
    Exit(HasValidToken);
  end;
  raise ERestError.Create('', 'There is no token and no login window is registered.');
end;

function TRestConnection.CheckReply(const AReply: IHttpReply): TJsonBaseObject;
begin
  Result := nil;
  if not Assigned(AReply) or (AReply.StatusCode = 0) then
  begin
    var Reason := 'The backend was not reached: ' + FBaseUrl;
    if Assigned(AReply) and (AReply.Error <> '') then
      Reason := Reason + ' (' + AReply.Error + ')';
    raise ERestError.Create('', Reason);
  end;
  if not AReply.IsSuccess then
    raise ERestError.Create(IntToStr(AReply.StatusCode), AReply.Body);
  { an empty answer (204, a delete): no JSON, no error }
  if Trim(AReply.Body) = '' then
    Exit;
  Result := AReply.AsJson;
  if Result = nil then
    raise ERestError.Create('', 'The answer is not JSON.');
  if (FErrorCodePath = '') or not (Result is TJsonObject) then
    Exit;
  { a dotted path (result.code) or a plain key }
  var Code := TJsonObject(Result).PathStr(FErrorCodePath, '');
  if (Code <> '') and (Code <> FSuccessValue) then
  begin
    var Msg := TJsonObject(Result).PathStr(FErrorMessagePath, '');
    FreeAndNil(Result);
    raise ERestError.Create(Code, Msg);
  end;
end;

function TRestConnection.Send(const AMethod, APath, AQuery: string; ABody: TJsonBaseObject;
  out AResult: TJsonBaseObject): Boolean;
begin
  AResult := nil;
  if not EnsureToken then
    Exit(False);
  var Path := APath;
  if AQuery <> '' then
    Path := Path + '?' + AQuery;
  var Client := EnsureClient;
  var Body := '';
  if Assigned(ABody) then
    Body := ABody.ToJSON;
  var Method := UpperCase(AMethod);
  var Reply := Client.SendWithRetry(
    function: IHttpRequestBuilder
    begin
      Result := Client.NewRequest(Path).Method(Method);
      if Assigned(ABody) then
        Result.Json(Body);
    end);
  AResult := CheckReply(Reply);
  Result := True;
end;

{ the object an answer must be: a service answers an object }
function ObjectOf(var AAnswer: TJsonBaseObject): TJsonObject;
begin
  if (AAnswer <> nil) and not (AAnswer is TJsonObject) then
  begin
    FreeAndNil(AAnswer);
    raise ERestError.Create('', 'The answer is not a JSON object.');
  end;
  Result := TJsonObject(AAnswer);
end;

function TRestConnection.UnwrapSchemaData(AEnvelope: TJsonObject): TJsonObject;
begin
  Result := AEnvelope;
  if (FSchemaDataPath = '') or (AEnvelope = nil) then
    Exit;
  var Inner := AEnvelope.PathObj(FSchemaDataPath);
  if Inner = nil then
  begin
    { not quietly empty: a wrong path looks like a backend with no service }
    AEnvelope.Free;
    raise ERestError.Create('', Format('SchemaDataPath "%s" is not in the answer.', [FSchemaDataPath]));
  end;
  { a copy: the child belongs to the envelope }
  try
    Result := Inner.Clone as TJsonObject;
  finally
    AEnvelope.Free;
  end;
end;

function TRestConnection.CallService(const AServiceId: string; APayload: TJsonObject): TJsonObject;
begin
  var Answer: TJsonBaseObject;
  var Path := StringReplace(FServiceCallPath, '{serviceId}', EncodeRestSegment(AServiceId), [rfReplaceAll]);
  if not Send('POST', Path, '', APayload, Answer) then
    Exit(nil);
  Result := ObjectOf(Answer);
end;

function TRestConnection.GetServiceSchema(const AServiceId: string): TJsonObject;
begin
  var Answer: TJsonBaseObject;
  var Path := StringReplace(FSchemaGetPath, '{serviceId}', EncodeRestSegment(AServiceId), [rfReplaceAll]);
  if not Send('GET', Path, '', nil, Answer) then
    Exit(nil);
  Result := UnwrapSchemaData(ObjectOf(Answer));
end;

function TRestConnection.ListServices(const AQuery, AGroup: string; APage, ASize: Integer): TJsonObject;
begin
  var Answer: TJsonBaseObject;
  var Query := Format('q=%s&group=%s&page=%d&size=%d',
    [TNetEncoding.URL.Encode(AQuery), TNetEncoding.URL.Encode(AGroup), APage, ASize]);
  if not Send('GET', FSchemaListPath, Query, nil, Answer) then
    Exit(nil);
  Result := UnwrapSchemaData(ObjectOf(Answer));
end;
{$ENDREGION}

initialization

finalization
  GLoginDialog := nil;

end.
